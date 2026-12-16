extends Node
## net_session.gd – DIE NETZ-SITZUNG (Multiplayer Stufe 1, 2026-11-17). Knoten /root/NetSession, KEIN Autoload: Die Seite
## MULTIPLAYER legt ihn bei Bedarf an (ensure). Direkt unter /root überlebt er jeden Szenenwechsel, und der feste Pfad sorgt
## dafür, dass @rpc auf beiden Rechnern denselben Knoten trifft. Ohne Sitzung gibt es diesen Knoten nicht, und das Skript wird
## nicht einmal geladen (nur load(PATH) an den Netz-Stellen, nie preload außerhalb scripts/net) – der Einzelspieler bleibt wie
## er ist.
##
## Netz über ENetMultiplayerPeer: Host = Spieler 1 (Listen-Server), Mitspieler = Spieler 2..4. Spielernummern sind GLOBAL
## (auf allen Rechnern gleich): beim Mitspieler ist main.squad der Trupp von Spieler 2, Squads.LOCAL_PLAYER = 2.
## Zustände: IDLE → HOSTING/JOINING → LOBBY → STARTING (START, Weltbau, Bereit-Schranke) → IN_GAME (nach GO).
## Ablauf und Nachrichten: scratchpad mp1/VERTRAG.md 2.1. Kurz:
## - Handshake: HELLO (Protokoll, Spielstand-Stempel, Name, Fraktion) → WELCOME oder REJECT.
## - Lobby: Liste mit Fraktion/Team/READY/Ping (Host schickt sie bei jeder Änderung und 1 Hz), der Host startet.
## - START → beide bauen über den normalen Weg (main) → WORLD READY → GO hebt auf allen Rechnern zugleich die Feuerpause auf.
## - Spiel: Befehle des Mitspielers gehen zum Host, dort Commands.execute; AIM 20 Hz unzuverlässig.
## - Multiplayer Stufe 2 (2026-11-18), Abgleich: Der Mitspieler führt Befehle nur noch VORWÄRTS aus (Commands.set_forward:
##   Vorschau lokal, Handler nur beim Host; ECHO-Verben laufen weiter auf beiden Seiten). Der Host schickt Schnappschüsse
##   (send_bytes, Kanal CHANNEL_SNAP, unzuverlässig-geordnet) und zuverlässig SPAWN/DESPAWN/STATE/MANIFEST; der Mitspieler
##   schickt VIEW (Kanal 1) und NEED. Alles geht an den Replikator-Knoten unter main (attach_replicator; replication_host.gd
##   bzw. replication_client.gd), bis dahin gepuffert (≤ REPL_BUFFER). Vertrag: scratchpad mp2/VERTRAG.md.
## - Multiplayer Stufe 3 (2026-11-18), Gefechte: EREIGNIS-Bündel (net_events.gd) je Takt – unzuverlässig über send_bytes auf
##   CHANNEL_SNAP mit Kennbyte 0x45 (Schnappschüsse 0x53), zuverlässig über _rpc_ev auf Kanal 0 (Reihenfolge zu SPAWN/DESPAWN
##   bleibt). Der Host sendet mit send_events, der Mitspieler reicht beides an replicator.on_events. Vertrag: scratchpad
##   mp3/VERTRAG.md 2.1.
## - Multiplayer Stufe 4 (2026-11-18), SPIELMODI, KARTEN, GELD JE SPIELER (Vertrag scratchpad mp4/VERTRAG.md 2, 7):
##   · HELLO prüft nur noch Protokoll und Stempel. Die KARTE wählt der Host in der Lobby (set_map, Einträge aus net_maps.gd:
##     FREE ROAM, freigeschaltete Kampagnenmissionen des Hosts, Einzelmissionen); jeder Mitspieler prüft sie selbst (gleicher
##     Pfad, gleiche MD5) und meldet MAP OK bzw. den Grund (_rpc_map_ok) – START geht erst, wenn alle sie haben.
##   · In der Lobby kommen dazu: Optionen (VERSUS: Zeitlimit, Ausrüstung equal/own), die Ausrüstung je Spieler (set_gear: vier
##     Listen wie das Briefing) und die WALLET (set_wallet: Profil-Auszug für Mods/Haltung und die Prüfungen der Wirtschaft).
##     START trägt match_id, kind, options und je Spieler loadout/mods/stance; bei einer Mission spielen alle ihre Fraktion.
##   · Partie-Kanal: send_match (Host → Mitspieler) / send_match_up (Mitspieler → Host), Signale match_message / match_up –
##     Dicts ohne Objekte, ≤ 16 KB, Tiefe ≤ MATCH_DEPTH. Beim Mitspieler kommen sie GEORDNET an, frühestens MATCH_HOLD_FRAMES
##     Bilder nach GO (Puffer, damit die Empfänger, die main bei GO anlegt, nichts verpassen).
##   · Ende: match_over (IN_GAME → RESULTS), return_to_lobby (Host: alle zurück in die Lobby DIESER Sitzung, Signal to_lobby),
##     request_lobby (Mitspieler bittet darum, Signal want_lobby beim Host), lobby_shown (Lobbyseite steht wieder → normale
##     ENet-Zeitgrenzen, verzögert um LOBBY_SETTLE_MS, damit die langsamere Seite ihren Szenenwechsel noch schafft).
## - Chat + Cheats (2026-11-22), CHAT (Vertrag scratchpad chat/VERTRAG.md 2.6): send_chat (beide Rollen) → Mitspieler
##   _rpc_chat_up → Host prüft (Länge, Takt CHAT_BURST je CHAT_WINDOW_MS und Spieler) und schickt die Zeile per _rpc_chat an jeden
##   Begrüßten (rpc_id, nie rpc()) und sich selbst. Systemzeilen PLAYER n JOINED/LEFT, Neuankömmlinge bekommen die letzten
##   CHAT_BACKLOG Zeilen. Verlauf chat_log (≤ CHAT_LOG_MAX) überlebt Lobby → Spiel → Lobby und endet mit der Sitzung.
## - Versus 0.9 (E1) (2026-11-22), Vertrag scratchpad e1/VERTRAG.md 6.3/6.4, A7/A8/A9/A10/A13/A14/A18: VERSUS = ELIMINATION · SERIES
##   (best of 3, nur 1 gegen 1). Karten: Versus-Karten (kind "mp", missions/mp/) und FREE ROAM als OPEN CITY; ModeVersus auf einer
##   Koop-Mission wählt TYCHO DUEL (sonst FREE ROAM), set_map auf eine Versus-Karte stellt VERSUS ein. START trägt im Versus
##   options.time_limit (MpTuning.elim_times), options.open_city, mode_rule, ranked, series und je Agent das Kit STANDARD (EQUAL) bzw.
##   die eigenen Listen ohne gesperrte Geräte (OWN). Serie: series_result (Host, MatchVersus vor dem Ende), rematch (Endschirm nach
##   REMATCH_DELAY_S: zurück in die Lobby, Auto-START, sobald beide Lobbyseiten stehen), abort_series. SELL/UPGRADE/HQ/JOB sind im
##   Versus gesperrt. mp_tuning.gd und mp_layer.gd lädt die Sitzung nur per load() und nur in Versus-Zweigen (A22).
## - EIN REGELWERK (E-R) (2026-11-23), Vertrag scratchpad er/VERTRAG.md 2.5/3.4/7: Kit und Gerätefilter des Versus aus modes.gd
##   (Modes.kit / Modes.filter_loadout(ELIMINATION, …), per preload); die Sperre der Verben setzt main in JEDEM Spiel (beide Rollen,
##   Modes.deny_verbs, Text „THIS MODE USES MATCH CREDITS“) – hier nicht mehr. Neue Lobby-Option police_checks (RANDOM/ON_CAUSE), nur
##   im Koop auf einer freien Karte (sonst fest: Mission RANDOM, Versus ON_CAUSE); START trägt sie in options.
## - PARTEIEN + GEFUEHL (E2) (2026-11-23), Vertrag scratchpad e2/VERTRAG.md 2, 3.4, 10: VIER PLÄTZE (Platz = Spielernummer 1..4,
##   Platz 1 = Host). Gespeichert wird je Platz nur _seat_cfg (open/cpu/closed, Team A–D, bei CPU Stufe/Stil/Fraktion/Name); „human“
##   wird aus players abgeleitet (Eintrag ohne "bot"), seats ist die abgeleitete Sicht (_refresh_seats). CPU-Plätze stehen als Einträge
##   mit "bot" in players (immer READY, ping −2, kein Peer, keine Wallet). Host-Aufrufe cycle_seat/set_seat/set_team/set_cpu_faction/
##   set_preset/set_option("team_size"), Startregel start_problem (ersetzt „genau 2“, A18), Zusammenfassung summary, START über das
##   seiteneffektfreie build_start (Felder split/sides/ffa/team_size/practice/session_seed, je Spieler seat/team/agents/base/starts/
##   bot), Basendrehung über _base_turn, Serie je Team (Ziel 2 Siege, max_games je Seitenzahl), READY FOR NEXT (ready_next) und
##   SHUFFLE (shuffle_rematch). LOKALE SITZUNG VS PC (host_local): ohne ENet-Peer, Host immer READY, kein Chat/Ping/HELLO – dieselbe
##   START-Rechnung wie online (Gleichheitsprobe). Mensch/CPU steht hier nur in der Lobby-Bedienung, nie in einer Spielregel.
## - E4a (2026-11-23), Vertrag scratchpad e4/VERTRAG.md 3.2/3.4/4/5.3/5.4/7.2/7.6: JEDER GEGEN JEDEN, HANDICAP, FACTIONS, CITY.
##   · AGENTS: ab 3 Teams Agenten je TEAM = options.agents (MpTuning.AGENTS_CHOICES 4/3/2; fehlt = MpTuning.FFA_AGENTS je Seitenzahl),
##     innerhalb des Teams gleichmäßig, Rest nach Platznummer; FULL SQUADS 4 je Platz.
##   · HANDICAP für JEDEN Platz bzw. JEDES Team (Mensch und CPU gleich, W7): set_handicap(seat, health) (75/100/125/150 %, gemerkt in
##     _seat_cfg[seat].health), set_team_handicap(team, agents) (0/1/2/4, Option team_hcp {"<team>": k}) – _lineup verteilt die
##     Zusatzagenten reihum nach Platznummer, höchstens HANDICAP_SEAT_MAX je Platz; geht es nicht auf: start_problem TXT_HCP_SLOTS.
##     seats[i].handicap / players[i].handicap = {health, agents} (Mitspieler prüft beides), START je Spieler "handicap" nur ≠ {100, 0},
##     ranked = false bei jedem HANDICAP. „IMPOSSIBLE+“ ist KEINE Stufe: gespeichert bleibt "impossible" + 125 % (cycle_seat-Kreis
##     … → IMPOSSIBLE → IMPOSSIBLE+ → CLOSED; set_cpu_levels("impossible+")); jeder Wechsel weg davon setzt 100 %.
##   · FACTIONS: options.factions "neutral" (Vorgabe) | "aligned" (UNRANKED); mp.requires ["factions_neutral"] + aligned →
##     start_problem „<KARTE> NEEDS FACTIONS: NEUTRAL“.
##   · CITY: options.city = Wahl (≤ Kartenvorgabe über MpTuning.city_choices; OPEN CITY nur FULL), city_effective() = Wahl nach der
##     SEITENZAHL (4 Seiten + FULL → CALM, Zeile TXT_CITY_CALM_4); START.options.city = city_effective(). Menschenzahl nur für den
##     Hinweis TXT_CITY_HINT_4 der Leistungsampel – sie schaltet NIE einen Wert um (I18).
##   · summary(): handicap_line, city_line, factions_line, pay_line (eigener Faktor MpTuning.handicap_pay – der Mitspieler rechnet seinen
##     selbst), ranked/perf mit HANDICAP, FACTIONS und wirksamer CITY.
##   · Chat: note_side_out(team) (MatchVersus, Host) – im FFA (START.sides ≥ 3) gehen Zeilen Ausgeschiedener bis zum Ende der Partie nur
##     an Spieler ausgeschiedener Teams; Systemzeilen an alle.
## - MENUE-MIX (2026-11-24), Bauplan scratchpad menue_bau/PLAN.md 4: PLAY AGAIN – setup_snapshot (Aufstellung als einfache Werte) und
##   apply_setup (über die öffentlichen Setter wieder herstellen); jedes erfolgreiche start_game merkt die Aufstellung im Profil
##   (Profiles.remember_match "vspc" lokal bzw. "mp" online, nur der Host).
## - ONSLAUGHT (2026-11-24), Vertrag scratchpad onslaught/VERTRAG.md 8/S5/11: WELLENMODUS. Die Karte bringt den Modus mit (Eintrag
##   "rule": "onslaught", net_maps.gd): set_map auf eine solche Karte stellt CO-OP ein – auch in der LOKALEN Sitzung (Menü-Chip PLAY
##   ONSLAUGHT: host_local + set_map(onslaught_entry())); Plätze lokal P1 Mensch, P2–P4 geschlossen, online P2..players_max offen; nie
##   CPU; keine Lobby-Optionen. start_problem: EIN Mensch genügt, sonst MAP OK/READY wie im Koop. Zurück auf eine Versus-Karte = die
##   alten Vorgaben (lokal VS PC 1v1). build_start (derselbe Weg lokal und online, Gleichheitsprobe bis auf match_id/host_unix_ms/
##   ons.seed): je Spieler 4 × Modes.kit("onslaught"), keine Mods, Haltung aus der Wallet wie im CO-OP-Zweig; dazu "rule", "split_line"
##   („SOLO“ / „CO-OP · n PLAYERS“) und "ons" {"seed"} – mode bleibt "coop", kind "mp". rematch()/ready_next() gelten auch hier
##   (Auto-START wie die Serie), setup_snapshot/apply_setup tragen "rule" (+ Skizze "ons"); eine lokale Partie merkt die VS-PC-Aufstellung
##   davor als "vspc_prev" (Profiles.LAST_KINDS hat kein eigenes Fach). Regeln nur nach MODUS und SPIELERZAHL (W7), nie Mensch/Netz.
## Keine Knoten in static var (Exit-139-Falle), kein print je Bild ([NET]-Zeilen nur bei Zustandswechseln), kein preload von UI
## oder session.gd. Alle Werte übers Netz sind einfache Typen (allow_object_decoding bleibt aus).

const Squads = preload("res://scripts/net/squads.gd")
const Commands = preload("res://scripts/net/commands.gd")
const Command = preload("res://scripts/net/command.gd")
const NetIds = preload("res://scripts/net/net_ids.gd")
const PlayerAim = preload("res://scripts/net/player_aim.gd")
const NetCodec = preload("res://scripts/net/net_codec.gd")
const MissionData = preload("res://scripts/mission/mission_data.gd")
const Profiles = preload("res://scripts/mission/profiles.gd")
const PlayerFaction = preload("res://scripts/data/player_faction.gd")
const LifeSeed = preload("res://scripts/world/life_seed.gd")
const Weapons = preload("res://scripts/data/weapons.gd")   # Multiplayer Stufe 4: Ausrüstungslisten prüfen
const Shop = preload("res://scripts/data/shop.gd")         # Multiplayer Stufe 4: Mod-Teile (Shop.PARTS) für START
const Modes = preload("res://scripts/data/modes.gd")       # EIN REGELWERK (E-R) (2026-11-23): Kit/Filter des Versus, Polizei-Werte
const Names = preload("res://scripts/data/names.gd")       # PARTEIEN + GEFUEHL (E2) (2026-11-23): CPU-Name "CPU " + Hex-Kennung
const Levels = preload("res://scripts/world/levels.gd")    # PARTEIEN + GEFUEHL (E2): Startpunkte mit öffentlicher Ebene im START

const NODE_NAME := "NetSession"
const PATH := "res://scripts/net/net_session.gd"
## Multiplayer Stufe 4 (2026-11-18): Kartenkatalog – nur per load() (Vertrag 2.6)
const NET_MAPS_PATH := "res://scripts/net/net_maps.gd"
## Multiplayer Stufe 2: 1 → 2 (Abgleich-Nachrichten); Stufe 3: 2 → 3 (Ereignisbus); Multiplayer Stufe 3b (2026-11-18): 3 → 4
## (Schnappschuss Version 2 mit OBJ-Abschnitt, Ereignistypen 50–83); Multiplayer Stufe 4 (2026-11-18): 4 → 5 (Karte/Gear/
## Wallet in der Lobby, Partie-Kanal, RESULTS, Rückkehr in die Lobby); Chat + Cheats (2026-11-22): 5 → 6 (neue RPCs _rpc_chat/
## _rpc_chat_up – sie sortieren hinter _h…, HELLO trifft weiter _h0_hello); Versus 0.9 (E1) (2026-11-22): 6 → 7 (Ereignistypen 86–89,
## Partie-Kanal v_kill/v_hit/v_ping/act, START mit series/ranked/mode_rule, neuer RPC _rpc_lobby_up – sortiert ebenfalls hinter _h…);
## EIN REGELWERK (E-R) (2026-11-23): 7 → 8 (der Koop-Host sendet jetzt VS_LOCK 86 / VS_WARN 87, ein TOAST mit dem Tonschlüssel
## "#recap" ist die Rückblick-Zeile, START trägt options.police_checks); PARTEIEN + GEFUEHL (E2) (2026-11-23): 8 → 9 (START mit
## Plätzen/Teams/Agenten/Basen/Startpunkten, Lobby mit seats/summary/local, neue RPCs _rpc_next_up/_rpc_next – hinter _h…)
## MP-PRÜFUNG (2026-11-30): 9 → 10 (NetCodec: Eingangsverweis {"$e": Index, "$at": Lage} statt {"$e": Index})
## 10 → 11: MAP OK und READY gehören zur konkreten Kartenwahl, auch beim Wechsel A → B → A.
## 11 → 12: städtische Armoury, Befehl BUY und Buchung beim Truppbesitzer.
const PROTOCOL := 12
const DEFAULT_PORT := 7777
const MAX_PLAYERS := 4
const CHANNELS := 3                 # ENet-Kanäle (create_server/create_client): 0 = Steuerung + Befehle (zuverlässig),
const CHANNEL_AIM := 1              #   1 = AIM + VIEW (unzuverlässig-geordnet), 2 = Schnappschüsse (send_bytes, Stufe 2)
const CHANNEL_SNAP := 2
const AIM_HZ := 20.0
const MISSION_KEY := "free_roam"
const ST_IDLE := 0
const ST_HOSTING := 1               # Host öffnet den Port (kurz; Fehler → IDLE + failed)
const ST_JOINING := 2               # Client verbindet + Handshake (Fehler/Ablehnung → IDLE + failed)
const ST_LOBBY := 3                 # beide Rollen in der Lobby
const ST_STARTING := 4              # START verschickt/erhalten, Welten werden gebaut, Bereit-Schranke
const ST_IN_GAME := 5               # nach GO
const ST_RESULTS := 6               # Multiplayer Stufe 4: Partie vorbei, Endschirm (HELLO wird mit running abgelehnt)
const MODE_COOP := "coop"
const MODE_VERSUS := "versus"
const KIND_FREE := "free"           # Multiplayer Stufe 4: START.kind / map.kind
const KIND_MISSION := "mission"
const KIND_MP := "mp"               # Versus 0.9 (E1) (2026-11-22): Versus-Karte (missions/mp/, net_maps.gd)
const GEAR_EQUAL := "equal"         # Multiplayer Stufe 4: Option gear (VERSUS, A4)
const GEAR_OWN := "own"
const TIME_LIMITS := [0, 600, 900, 1200]   # Option time_limit in s (0 = aus, A12)
const CHARGES_TAG := "charges:"     # Spiegel von briefing_data.gd CHARGES_TAG (Marken der Ausrüstungslisten)
# Texte (englisch, Ton des Menüs)
const TXT_VERSION := "VERSION MISMATCH – BOTH PLAYERS NEED THE SAME GAME BUILD"
const TXT_MAP := "MAP FILE DIFFERS – BOTH PLAYERS NEED THE SAME GAME BUILD"
const TXT_MAP_MISSING := "MAP MISSING ON PLAYER %d"
const TXT_FULL := "GAME IS FULL"
const TXT_RUNNING := "GAME ALREADY RUNNING"
const TXT_NO_HOST := "NO HOST FOUND AT %s : %d – CHECK ADDRESS, PORT AND FIREWALL"
const TXT_PORT := "PORT %d IS ALREADY IN USE"
const TXT_HOST_CLOSED := "HOST CLOSED THE GAME"
const TXT_LOST := "CONNECTION LOST"

# --- Zeiten (ms) ---
const JOIN_TIMEOUT_MS := 8000       # Client: so lange auf WELCOME warten
const HELLO_TIMEOUT_MS := 5000      # Host: so lange nach peer_connected auf HELLO warten
const REJECT_KICK_MS := 2000        # Host: Abgelehnte nach dieser Zeit selbst trennen (der Client schließt normalerweise vorher)
const BARRIER_TIMEOUT_MS := 120000  # Host: Bereit-Schranke, ab dem eigenen world_ready
const LOBBY_PING_MS := 1000         # Host: Lobbyliste mit Ping 1 Hz
const AIM_KEEPALIVE_MS := 500       # Client: AIM auch ohne Änderung spätestens so oft
## ENet-Zeitgrenzen (set_timeout: Faktor, min ms, max ms). LANG ab START: Der Stadtbau blockiert den Hauptfaden mehrere Sekunden
## am Stück (Stufe „city“ ~7 s), in der Zeit pollt Godot kein ENet – mit den Vorgaben (min ~5 s) würfe die Gegenseite den
## Bauenden hinaus. NORMAL nach GO.
const TIMEOUT_LONG := [32, 90000, 120000]
const TIMEOUT_NORMAL := [32, 5000, 15000]
## Multiplayer Stufe 4: nach der Rückkehr in die Lobby bleiben die langen Zeitgrenzen, bis die eigene Lobbyseite steht
## (lobby_shown) und dann noch so lange – die andere Seite baut ihre Welt vielleicht noch ab (Hauptfaden blockiert)
const LOBBY_SETTLE_MS := 10000
const MAP_RESEND_MS := 1500         # Mitspieler: MAP OK höchstens so oft erneut, wenn die Lobby des Hosts anderes zeigt
const ENV_BIND := "SW2_NET_BIND"    # Test: Bind-Adresse des Hosts (127.0.0.1 → keine Firewall-Frage)
const ENV_STAMP := "SW2_NET_STAMP"  # Test: Spielstand-Stempel erzwingen
const NAME_MAX := 16
const REMOTE_RING := 32             # Host: so viele Fremdbefehle merkt last_remote
# --- Multiplayer Stufe 2 (2026-11-18): Abgleich ---
const REPL_BUFFER := 256            # zuverlässige Nachrichten, bis der Replikator angemeldet ist (ältere fallen heraus)
const SPAWN_MAX := 64               # Einträge je SPAWN/DESPAWN/STATE (Host schickt ≤ 32)
const NEED_MAX := 64                # IDs je NEED
const VIEW_POLY_MAX := 8            # Ecken je VIEW
const VIEW_ZOOM_MAX := 1000.0
## MP-PRÜFUNG (2026-11-30): echter Höchstzoom des Spiels für die Sicht eines Mitspielers – Config.ZOOM_MAX (70), während der
## Atompilz-Kamerafahrt camera_rig.NUKE_VIEW_ZOOM (125). Ein größerer (gültiger) Wert wird darauf gedeckelt statt verworfen
## (Zwischensequenzen dürfen weiter hinaus) – so zieht kein Mitspieler mit Zoom 1000 die ganze Stadt in seine Sicht.
const VIEW_ZOOM_CAP := 125.0
## MP-PRÜFUNG (2026-11-30): TAKTGRENZEN je Mitspieler (Token-Eimer [Rate/s, Spitze], nur gegen bösartige Clients – Überschuss wird
## still verworfen). Befehle: normale Eingabe liegt weit darunter (Klicks, Abzug drücken/loslassen, Tasten – alles ereignisgetrieben;
## Zielen geht über _rpc_aim mit 20 Hz und zählt hier nicht). STANCE kostet nur RATE_STANCE_COST (Reglerziehen schickt je
## Mausbewegung einen Befehl, bis zur Bildrate). FIRE_RELEASE/CANCEL_TRIGGER werden nie verworfen (sie beenden nur – ein
## verlorenes Loslassen ließe den Trupp sonst weiterfeuern). NEED: der Replikator fragt höchstens alle 500 ms. WALLET: nach jeder
## Buchung – Überschuss wird nicht verworfen, sondern die JÜNGSTE Wallet zurückgehalten und nachgereicht (_wallet_late).
const RATE_CMD := [60.0, 120.0]
const RATE_STANCE_COST := 0.25
const RATE_NEED := [4.0, 8.0]
const RATE_WALLET := [1.0, 3.0]
# --- Multiplayer Stufe 3 (2026-11-18): Ereignisbus ---
const EV_MAGIC := 0x45              # Kennbyte der Ereignis-Bündel (net_events.gd MAGIC; Schnappschüsse 0x53)
const EV_MAX_BYTES := 16384         # zuverlässiges Bündel je RPC höchstens so groß (der Host teilt bei 15000)
# --- Multiplayer Stufe 4 (2026-11-18): Lobby-Daten und Partie-Kanal ---
const MATCH_MAX_BYTES := 16384      # ein _rpc_match/_rpc_match_up höchstens so groß (var_to_bytes)
## Verschachtelung (Dict UND Array zählen je eine Ebene): 8 statt der 6 aus dem Vertrag – eine Ergebnis-Buchung
## {k, b: {facts: {agents: [{kit: {weapons: […]}}]}}} hat schon 7 Ebenen und darf nicht abgewiesen werden
const MATCH_DEPTH := 8
const WALLET_MAX_BYTES := 32768     # eine Wallet höchstens so groß
const WALLET_DEPTH := 8
const GEAR_MAX := 32                # Einträge je Ausrüstungsliste
const GEAR_ID_MAX := 48             # Zeichen je Eintrag
const MAP_TEXT_MAX := 160           # Zeichen je Textfeld eines Karteneintrags (desc, title …)
const MATCH_QUEUE_MAX := 512        # Mitspieler: gepufferte Partie-Nachrichten bis zur Zustellung (älteste fallen heraus)
const MATCH_HOLD_FRAMES := 2        # Mitspieler: Partie-Nachrichten frühestens so viele Bilder nach GO zustellen
# --- Chat + Cheats (2026-11-22): Chat (Vertrag scratchpad chat/VERTRAG.md 2.6) ---
const CHAT_MAX := 120               # Zeichen je Zeile
const CHAT_BURST := 5               # Taktgrenze: höchstens 5 Zeilen …
const CHAT_WINDOW_MS := 5000        # … je 5 s und Spieler (Host prüft; der Mitspieler prüft vorab genauso)
const CHAT_LOG_MAX := 60            # Verlauf (beide Rollen)
const CHAT_BACKLOG := 10            # Neuankömmling bekommt die letzten 10 Zeilen
const CHAT_FACTION_MAX := 24        # Zeichen des Fraktionsschlüssels einer Zeile
const TXT_CHAT_SLOW := "SLOW DOWN – 5 LINES PER 5 SECONDS"
const TXT_CHAT_OFFLINE := "NOT CONNECTED"
const TXT_JOINED := "PLAYER %d JOINED"
const TXT_LEFT := "PLAYER %d LEFT"
# --- Versus 0.9 (E1) (2026-11-22): Stellschrauben nur per load() im Versus-Zweig (A22), Texte des Vertrags wörtlich ---
const MP_TUNING_PATH := "res://scripts/net/mp_tuning.gd"
const MP_LAYER_PATH := "res://scripts/net/mp_layer.gd"
const MODE_RULE_ELIMINATION := "elimination"
const VERSUS_TIME_MAX := 3600       # _clean_options im Versus: Zeitlimit (aus MpTuning, START) nur auf 0..1 h prüfen – kein Spielwert
const REMATCH_WAIT_MS := 30000      # Auto-START der Serie wartet so lange auf die Lobbyseite des Mitspielers, dann Abbruch der Serie
# PARTEIEN + GEFUEHL (E2) (2026-11-23): TXT_VERSUS_1V1 („VERSUS: 1 VS 1 ONLY“, A18) entfällt – start_problem nennt den Grund
const TXT_LEFT_FORFEIT := "PLAYER %d LEFT – FORFEIT"
const TXT_HOST_FORFEIT := "HOST LEFT – FORFEIT · NO PAYOUT"
const TXT_MATCH_CREDITS := "THIS MODE USES MATCH CREDITS"   # EIN REGELWERK (E-R) (2026-11-23): = Modes.TXT_CREDITS (main setzt die Sperre)
# --- PARTEIEN + GEFUEHL (E2) (2026-11-23): Plätze, Teams, Startregel (Vertrag scratchpad e2/VERTRAG.md 2.1–2.7) ---
const SEAT_HUMAN := "human"         # abgeleitet (Eintrag ohne "bot" in players) – nie gespeichert
const SEAT_OPEN := "open"
const SEAT_CPU := "cpu"
const SEAT_CLOSED := "closed"
const STYLE_AUTO := "auto"          # E2: Stil der CPU fest AUTO (Anzeige nur Text)
const TEAM_SIZE_EQUAL := "equal"    # Option team_size: EQUAL TEAMS (jedes Team MpTuning.TEAM_AGENTS Agenten, RANKED-fähig)
const TEAM_SIZE_FULL := "full"      #   FULL SQUADS (jeder Platz MpTuning.SQUAD_AGENTS, UNRANKED)
## Spiegel der Stufen (MpTuning.LEVELS) nur als Rückfall, falls mp_tuning.gd fehlt – die Reihenfolge ist die von cycle_seat
const LEVELS_FALLBACK := ["easy", "medium", "hard", "impossible"]
const TXT_WAIT_SECOND := "WAITING FOR A SECOND PLAYER"
const TXT_WAIT_MAP := "WAITING FOR P%d: %s"
const TXT_WAIT_READY := "WAITING FOR P%d TO GET READY"
const TXT_WAIT_JOIN := "WAITING FOR P%d TO JOIN – OR CLOSE THE SLOT"
const TXT_ONE_TEAM := "ONE TEAM ONLY – PUT A SLOT INTO ANOTHER TEAM"
const TXT_SIDES := "%s HOLDS %d SIDES – FREE FOR ALL NEEDS A 3- OR 4-SIDE MAP"
const TXT_SQUADS_MAX := "%s HOLDS UP TO %d SQUADS"
const TXT_CPU_VERSUS := "CPU SLOTS: VERSUS MAPS ONLY"
const TXT_LOWER_CITY := "LOWER CITY FOR 60 FPS"
# --- E4a (2026-11-23): Optionen, HANDICAP, „IMPOSSIBLE+“ (Vertrag e4 3.2/4/5.3/5.4). Werte aus mp_tuning.gd (load, _tconst); die Spiegel
# unten prüfen nur Lobbydaten (statisches _clean_options) bzw. tragen, wenn mp_tuning.gd fehlt ---
const OPT_CITY := "city"
const OPT_FACTIONS := "factions"
const OPT_AGENTS := "agents"
const OPT_TEAM_HCP := "team_hcp"
const FACTIONS_NEUTRAL := "neutral"
const FACTIONS_ALIGNED := "aligned"
const REQ_NEUTRAL := "factions_neutral"       # mp.requires-Eintrag (SANCTUM ISLAND)
const CITY_OPEN := "full"                     # OPEN CITY (FREE ROAM als Versus) bleibt FULL – keine Wahl
const CITY_FALLBACK := ["off", "calm", "full"]          # Spiegel MpTuning.CITY_LEVELS
const AGENTS_FALLBACK := [4, 3, 2]                      # Spiegel MpTuning.AGENTS_CHOICES
const HCP_HEALTH_FALLBACK := [75, 100, 125, 150]        # Spiegel MpTuning.HANDICAP_HEALTH
const HCP_AGENTS_FALLBACK := [0, 1, 2, 4]               # Spiegel MpTuning.HANDICAP_AGENTS
const HCP_HEALTH_NONE := 100
const SEAT_AGENTS_MAX := 4                              # Spiegel MpTuning.HANDICAP_SEAT_MAX
const LEVEL_PLUS_FALLBACK := "impossible+"              # Spiegel MpTuning.LEVEL_PLUS (nur Kreis-/Anzeigeschlüssel)
const PLUS_LEVEL_FALLBACK := "impossible"               # Spiegel MpTuning.IMPOSSIBLE_PLUS.level
const PLUS_HEALTH_FALLBACK := 125                       # Spiegel MpTuning.IMPOSSIBLE_PLUS.health
const TXT_HCP_SLOTS_FALLBACK := "TEAM %s HANDICAP NEEDS 2 SLOTS"
const TXT_NEEDS_NEUTRAL_FALLBACK := "%s NEEDS FACTIONS: NEUTRAL"
const TXT_CITY_CALM_4_FALLBACK := "CITY SET TO CALM FOR 4 SIDES"
const TXT_CITY_HINT_4_FALLBACK := "4 PLAYERS: CITY OFF RECOMMENDED"
const TXT_PAY_FALLBACK := "PAY ×%.2f"
# --- ONSLAUGHT (2026-11-24): Wellenmodus (Vertrag scratchpad onslaught/VERTRAG.md 8, S5) ---
const ONS_RULE := "onslaught"                  # Eintrag/START "rule" (Text wie modes.gd START_RULE_ONSLAUGHT – Modes.ONSLAUGHT nur bei PARTIE)
const ONS_REMATCH_SETTLE_MS := 1500            # Spiegel MpTuning.REMATCH_SETTLE_MS – ohne Versus lädt die Sitzung kein mp_tuning.gd (A22)
const ONS_SKETCH_MAX := 16                     # Mitspieler: Tore/Kistenpunkte je Liste der Skizze höchstens (net_maps ONS_SKETCH_MAX)
const TXT_ONS_SOLO := "SOLO"
const TXT_ONS_COOP := "CO-OP · %d PLAYERS"

signal state_changed(state: int)
signal lobby_changed                              # Spielerliste/Modus/Ping neu (auch 1-Hz-Ping)
signal failed(text: String)                       # HOSTING/JOINING gescheitert oder abgelehnt; Zustand ist danach IDLE
signal notice(text: String)                       # kurze Lobby-Zeile: "PLAYER 2 JOINED", "PLAYER 2 LEFT"
signal start_received                             # START da (Host: eigener Start) – das Menü geht ins Spiel
signal start_resolved(ok: bool, reason: String)   # true = GO; false = Sitzung vor GO verloren (reason = TXT_*)
signal player_left(player: int, reason: String)   # nur Host: ein Mitspieler ist weg (Lobby, STARTING, IN_GAME)
signal session_ended(reason: String)              # nur Client: Verbindung weg/Host hat geschlossen (LOBBY/STARTING/IN_GAME)
# --- Multiplayer Stufe 4 (2026-11-18), Vertrag 2.4 ---
signal match_message(d: Dictionary)               # Client: Nachricht des Hosts (d.k = Art) – IN_GAME/RESULTS
signal match_up(player: int, d: Dictionary)       # Host: Nachricht eines Mitspielers – IN_GAME/RESULTS
signal to_lobby                                   # beide Rollen: zurück in die Lobby (main wechselt die Szene)
signal want_lobby(player: int)                    # Host: Mitspieler will zurück
## Chat + Cheats (2026-11-22): neue Chatzeile (beide Rollen; auch die eigene, auch System) – {p, n, t, s, f}, siehe send_chat
signal chat_line(line: Dictionary)
## PARTEIEN + GEFUEHL (E2) (2026-11-23): READY FOR NEXT im Endschirm – Spielernummern, die bereit sind (beide Rollen)
signal next_changed(ready: Array)

static var stamp_override := ""                   # TEST: erzwingt den Spielstand-Stempel (Versionsfehler-Fall); "" = echt
static var last_notice := ""                      # letzter Trennungstext für die Seite MULTIPLAYER (liest + leert sie)
static var _stamp := ""                           # berechneter Stempel (einmal je Prozess)

var state := ST_IDLE
var is_host := false
var mode := MODE_COOP
var local_player := 0               # 1 = Host; Client: aus WELCOME
var port := DEFAULT_PORT
var address := ""
var players: Array = []             # Lobbyliste (2.1.4), aufsteigend nach player – NUR LESEN
var start: Dictionary = {}          # START (2.1.5) – NUR LESEN
var resolved := false               # Schranke entschieden (GO oder verloren)
var resolved_ok := false
var last_failure := ""              # Text des letzten failed/session_ended
var aim_received := 0               # Host: empfangene AIM-Pakete (Test)
var lobby: Dictionary = {}          # ZUSATZ zum Vertrag: Titel und Größe der gewählten Karte ({title, size}) – NUR LESEN
# --- Multiplayer Stufe 4 (2026-11-18), Vertrag 2.4 ---
var map: Dictionary = {}                                   # gewählte Karte (Eintrag wie net_maps.gd), NUR LESEN
var options: Dictionary = {"time_limit": 0, "gear": GEAR_EQUAL}
var match_id := 0                                          # aus START (Host: (unix_ms ^ life_seed) & 0x7FFFFFFF, nie 0)
var wallets: Dictionary = {}                               # Host: player -> Wallet (Rohdaten, P1 = eigene); Client: nur
                                                           #   die eigene unter local_player – NUR LESEN
var rounds := 0                                            # ZUSATZ: Partien dieser Sitzung (START gezählt) – die Lobby
                                                           #   stellt die gemerkte Karte nur vor der ersten wieder her

var _peer: ENetMultiplayerPeer = null
var _dead_peers: Array = []         # zu schließende Peers (verzögert: nie mitten im Poll von SceneMultiplayer schließen)
var _flush_queued := false
var _closing := false               # leave() lief: Knoten wird freigegeben
var _my_faction := PlayerFaction.DEFAULT
var _peer_to_player := {}           # Host: Peer-ID -> Spielernummer (nur Begrüßte)
var _pending := {}                  # Host: Peer-ID -> ticks ms des Verbindens (noch kein HELLO)
var _kick_at := {}                  # Host: Peer-ID -> ticks ms, ab der ein Abgelehnter getrennt wird
var _join_deadline := 0             # Client: ticks ms, bis WELCOME da sein muss
var _next_ping := 0                 # Host: nächste 1-Hz-Lobbyliste
var _world_ready := {}              # Host: Spielernummer -> true (WORLD READY)
var _barrier_deadline := 0          # Host: ticks ms; 0 = eigenes world_ready noch nicht
var _remote: Array = []             # Host: letzte Fremdbefehle (last_remote)
var _aim_in := {}                   # Host: Spielernummer -> PlayerAim (wiederverwendet für AIM)
var _aim_next := 0                  # Client: nächster AIM-Takt (ticks ms)
var _aim_last: Variant = null       # Client: zuletzt gesendeter Eingabe-Block
var _aim_last_ms := 0
var _main_ref: WeakRef = null
var _drop_log_ms := 0               # Host: verworfene Nachrichten höchstens 1 Logzeile je Sekunde
var _replicator: WeakRef = null     # Multiplayer Stufe 2: ReplicationHost/-Client unter main
var _repl_buf: Array = []           # [Methode, Argumente] bis attach_replicator
var snap_bytes_sent := 0            # Host: Schnappschuss-Bytes (alle Mitspieler) – Test
var snap_bytes_rx := 0              # Client: empfangene Schnappschuss-Bytes – Test
var ev_bytes_sent := 0              # Multiplayer Stufe 3: Host, Ereignis-Bytes (beide Wege, alle Mitspieler) – Test
var ev_bytes_rx := 0                # Client: empfangene Ereignis-Bytes – Test
var _forward_ok := -1               # Commands.set_forward vorhanden? (-1 = noch nicht geprüft)
# --- Multiplayer Stufe 4 (2026-11-18) ---
var _maps_script: Script = null     # net_maps.gd (einmal geladen)
var _gear := {}                     # Host: Spielernummer -> [[ids] × 4] (set_gear/_rpc_set_gear; fehlt = Kartenvorgabe)
var _map_revision := 0
var _map_tag := ""                  # Mitspieler: Revision, Kennung, Prüfsumme und Pfad
var _map_state: Array = [false, ""] # Mitspieler: eigenes Ergebnis [ok, why] für _map_tag
var _map_sent_ms := -100000         # Mitspieler: wann MAP OK zuletzt gesendet
var _map_sent := false              # Mitspieler: für _map_tag schon gesendet
var _match_q: Array = []            # Mitspieler: Partie-Nachrichten bis zur Zustellung
var _go_frames := 0                 # Mitspieler: Bilder seit GO (bis MATCH_HOLD_FRAMES)
var _returning := false             # nach to_lobby bis lobby_shown: lange Zeitgrenzen
var _normal_at := 0                 # ticks ms: dann normale Zeitgrenzen (0 = nichts geplant)
var match_bytes_sent := 0           # Partie-Kanal (Test): Host gesendet / Mitspieler empfangen
var match_bytes_rx := 0
# --- Chat + Cheats (2026-11-22) ---
var chat_log: Array = []            # beide Rollen, NUR LESEN: Zeilen {p, n, t, s, f}, älteste zuerst, ≤ CHAT_LOG_MAX
var _chat_times := {}               # Spieler -> [ticks ms] gesendeter Zeilen im Fenster (Host: alle; Mitspieler: eigene Vorprüfung)
var _chat_slow_at := {}             # MP-PRÜFUNG (2026-11-30): Host – Spieler -> ticks ms der letzten TXT_CHAT_SLOW-Antwort
var _buckets := {}                  # MP-PRÜFUNG (2026-11-30): Host – "art:spieler" -> [Füllstand, ticks ms] (Taktgrenzen)
var _wallet_late := {}              # MP-PRÜFUNG (2026-11-30): Host – Spieler -> zurückgehaltene jüngste Wallet (über RATE_WALLET)
# --- Versus 0.9 (E1) (2026-11-22): Serie (Vertrag e1 6.4) ---
## {"best_of": 3, "game": 1, "wins": {"1": 0, "2": 0}, "draws": 0, "swap": false, "over": false, "winner": 0} – leer außerhalb einer
## Versus-Serie; neu bei START ohne laufende Serie. Host: maßgeblich; Mitspieler: aus START bzw. der Lobby (nur Anzeige). NUR LESEN.
var series: Dictionary = {}
var _series_next := false           # Host: das nächste START setzt die Serie fort (series_result ohne Serienende)
var _series_scored := 0             # Host: match_id des zuletzt gewerteten Spiels (zweimal werten = dieselbe Antwort)
var _series_last: Dictionary = {}
var _rematch := false               # Host: rematch() lief – Auto-START steht aus; Mitspieler: aus der Lobby (Anzeige)
var _rematch_at := 0                # Host: ticks ms, ab dann darf der Auto-START (lobby_shown + REMATCH_SETTLE_MS); 0 = wartet
var _rematch_deadline := 0          # Host: ticks ms, bis dahin müssen alle Mitspieler ihre Lobbyseite melden
var _rematch_up := {}               # Host: Spieler -> true, dessen Lobbyseite steht (_rpc_lobby_up)
var _tuning_script: Script = null   # mp_tuning.gd (einmal per load im Versus-Zweig)
var _tuning_consts: Dictionary = {} # PARTEIEN + GEFUEHL (E2) (2026-11-23): Konstanten von mp_tuning.gd (einmal gelesen)
# --- PARTEIEN + GEFUEHL (E2) (2026-11-23): Plätze, lokale Sitzung, Basendrehung (Vertrag e2 2.1, 2.10–2.12) ---
var local := false                  # NUR LESEN: lokale Sitzung VS PC (host_local) – kein Peer, Host immer READY
## NUR LESEN: abgeleitete Sicht der 4 Plätze [{"kind": human|open|cpu|closed, "team", "level", "style", "faction", "name"}] –
## Host aus _seat_cfg + players (_refresh_seats), Mitspieler aus der Lobby des Hosts
var seats: Array = []
var next_ready: Array = []          # NUR LESEN: READY FOR NEXT im Endschirm (Spielernummern aufsteigend); leer ab START
## Host: gespeicherte Art je Platz 1..4 {"kind": open|cpu|closed, "team": 1..4, "level", "style", "faction", "name"} – „human“
## wird nie gespeichert (ein Mensch sitzt auf einem Platz der Art open; geht er, gilt wieder open, das Team bleibt)
var _seat_cfg: Dictionary = {}
var _session_seed := 0              # Host: Saat der CPU-Namen (host()/host_local(), bleibt für die ganze Sitzung)
var _base_turn := 0                 # Host: Basendrehung (Spiel _base_turn + 1 der Aufstellung), 2.10
var _layer_script: Script = null    # mp_layer.gd (einmal per load im Versus-Zweig)
# --- VS PC 1.0 (E3) (2026-11-23): Übernahme-Merker und VS-PC-Trend (Vertrag scratchpad e3/VERTRAG.md 10.7) ---
var _takeover: Dictionary = {}      # beide Rollen: Spieler -> true, sein Platz spielt als Computer weiter (bis zum nächsten START)
## Host, nur lokal gehalten (nie übers Netz): Siege/Niederlagen IN FOLGE des Teams von Platz 1 gegen Computer-Gegner und deren
## stärkste Stufe im letzten START – in series_result fortgeschrieben, überlebt REMATCH, CHANGE SETUP und Serienabbruch
var _vspc: Dictionary = {"wins": 0, "losses": 0, "level": ""}
var _vspc_scored := 0               # match_id der zuletzt in den Trend gezählten Partie (zweimal werten = einmal)
# --- E4a (2026-11-23): Chat der Ausgeschiedenen (Vertrag e4 3.4) ---
var _sides_out: Dictionary = {}     # Host: Team -> true, ausgeschieden in der laufenden Partie (note_side_out); leer ab START


func _init() -> void:
	name = NODE_NAME
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	set_process(state != ST_IDLE)
	var mp := multiplayer
	mp.peer_connected.connect(_on_peer_connected)
	mp.peer_disconnected.connect(_on_peer_disconnected)
	mp.connected_to_server.connect(_on_connected_to_server)
	mp.connection_failed.connect(_on_connection_failed)
	mp.server_disconnected.connect(_on_server_disconnected)
	var smp := mp as SceneMultiplayer
	if smp != null:
		smp.peer_packet.connect(_on_peer_packet)   # Multiplayer Stufe 2: Schnappschüsse (send_bytes)


func _exit_tree() -> void:
	# Ohne leave() aus dem Baum (Spiel beendet): Peer sofort schließen, damit die Gegenseite die Trennung gleich sieht
	if _peer != null:
		_peer.close()
		_peer = null
	for p in _dead_peers:
		(p as ENetMultiplayerPeer).close()
	_dead_peers.clear()
	_untap()


# ==============================================================================
#  STATISCH
# ==============================================================================

## Die Sitzung /root/NetSession oder null
static func current() -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return null
	var node := tree.root.get_node_or_null(NODE_NAME)
	if node == null or node.is_queued_for_deletion():
		return null
	return node


## Sitzung anlegen (IDLE), falls es keine gibt; sonst die vorhandene
static func ensure(tree: SceneTree) -> Node:
	if tree == null or tree.root == null:
		return null
	var found := tree.root.get_node_or_null(NODE_NAME)
	if found != null and not found.is_queued_for_deletion():
		return found
	var node: Node = new()
	tree.root.add_child(node)
	return node


## Spielstand-Stempel: MD5 über res://main.gd und alle res://scripts/**/*.gd (sortierte Pfade, je Pfad + Dateibytes), erste
## 12 Hexzeichen groß. Einmal je Prozess (~0,1 s beim Öffnen der Seite MULTIPLAYER). Vorrang: stamp_override (Test), dann die
## Umgebung SW2_NET_STAMP. Fehlt eine Datei als .gd (exportierte Fassung: .gd.remap/.gdc), fließt nur ihr Pfad ein.
static func build_stamp() -> String:
	if stamp_override != "":
		return stamp_override
	var env := OS.get_environment(ENV_STAMP).strip_edges()
	if env != "":
		return env
	if _stamp == "":
		var paths: Array = ["res://main.gd"]
		_collect_scripts("res://scripts", paths)
		paths.sort()
		var ctx := HashingContext.new()
		ctx.start(HashingContext.HASH_MD5)
		var last := ""
		for p in paths:
			if p == last:
				continue
			last = p
			ctx.update(String(p).to_utf8_buffer())
			if FileAccess.file_exists(p):
				var bytes := FileAccess.get_file_as_bytes(p)
				if not bytes.is_empty():
					ctx.update(bytes)
		_stamp = ctx.finish().hex_encode().substr(0, 12).to_upper()
	return _stamp


static func _collect_scripts(dir_path: String, out: Array) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var f := dir.get_next()
	while f != "":
		if dir.current_is_dir():
			if not f.begins_with("."):
				_collect_scripts(dir_path.path_join(f), out)
		elif f.ends_with(".gd"):
			out.append(dir_path.path_join(f))
		elif f.ends_with(".gd.remap"):
			out.append(dir_path.path_join(f.trim_suffix(".remap")))
		elif f.ends_with(".gdc"):
			out.append(dir_path.path_join(f.trim_suffix(".gdc") + ".gd"))
		f = dir.get_next()
	dir.list_dir_end()


## MD5 der Missionsdatei (Vorgabe: FREE ROAM); "" = fehlt
static func mission_sum(path := "") -> String:
	var p := path if path != "" else MissionData.FREE_ROAM_PATH
	if not FileAccess.file_exists(p):
		return ""
	return FileAccess.get_md5(p)


## Multiplayer Stufe 4 (2026-11-18): Darf ein Kartenpfad vom Host überhaupt geprüft werden? Nur Missionsdateien in
## res://missions/ oder user://missions/ (kein „..“) – der Mitspieler liest sonst keine Datei, die ihm der Host nennt.
static func safe_map_path(path: String) -> bool:
	if path.contains("..") or not path.ends_with(".json"):
		return false
	return path.begins_with(MissionData.RES_DIR) or path.begins_with(MissionData.USER_DIR)


## Eigene IPv4-Adressen ohne 127.* und 169.254.* (Anzeige „YOUR ADDRESS“), 192.168.* zuerst
static func local_addresses() -> PackedStringArray:
	var lan: Array = []
	var other: Array = []
	for a in IP.get_local_addresses():
		var s := String(a)
		if s.contains(":") or s.count(".") != 3 or s.begins_with("127.") or s.begins_with("169.254."):
			continue
		if s.begins_with("192.168."):
			lan.append(s)
		else:
			other.append(s)
	lan.sort()
	other.sort()
	return PackedStringArray(lan + other)


static func _unix_ms() -> int:
	return int(Time.get_unix_time_from_system() * 1000.0)


# ==============================================================================
#  LOBBY (Seiten MULTIPLAYER/LOBBY)
# ==============================================================================

## Spiel eröffnen: HOSTING → LOBBY (true) bzw. failed + IDLE (false)
func host(p_port: int, p_mode: String, faction: String) -> bool:
	if state != ST_IDLE or _closing or not is_inside_tree():
		push_warning("NetSession.host: Sitzung ist nicht frei (Zustand %d) oder nicht im Baum" % state)
		return false
	_reset_session()
	is_host = true
	port = p_port
	mode = _sanitize_mode(p_mode)
	_my_faction = PlayerFaction.sanitize(faction)
	_set_state(ST_HOSTING)
	var peer := ENetMultiplayerPeer.new()
	var bind := OS.get_environment(ENV_BIND).strip_edges()
	if bind != "":
		peer.set_bind_ip(bind)
	# MP-PRÜFUNG (2026-11-30): zwei Verbindungen Luft über den Plätzen – sonst nimmt ENet einen Überzähligen gar nicht erst an und er
	# hängt stumm bis zur Zeitgrenze; so kommt sein HELLO an und wird mit TXT_FULL („GAME IS FULL“) abgelehnt (_h0_hello)
	var err := peer.create_server(port, MAX_PLAYERS - 1 + 2, CHANNELS)
	if err != OK:
		print("[NET] host failed: port %d (error %d)" % [port, err])
		_fail(TXT_PORT % port)
		return false
	_peer = peer
	multiplayer.multiplayer_peer = peer
	local_player = 1
	_session_seed = _unix_ms() & 0x7FFFFFFF   # PARTEIEN + GEFUEHL (E2) (2026-11-23): Saat der CPU-Namen dieser Sitzung
	# Multiplayer Stufe 4: erste Karte FREE ROAM (die Lobbyseite stellt danach die gemerkte wieder her)
	map = _map_entry(MissionData.free_roam_path())
	if map.is_empty():
		map = _free_fallback()
	if mode == MODE_VERSUS and not _map_modes().has(MODE_VERSUS):
		mode = MODE_COOP
	_sync_lobby_info()
	players = [_new_entry(1, _own_name(1), _my_faction, true)]
	# PARTEIEN + GEFUEHL (E2): Plätze nach Modus (COOP 2–4 offen; VERSUS heutiges 1v1: P2 offen B, P3/P4 geschlossen A/B)
	_seat_cfg = _seats_for_mode()
	if mode == MODE_VERSUS:
		options = _clean_options(options, true, _free_map())   # team_size EQUAL als Vorgabe
	_refresh_seats()
	_next_ping = Time.get_ticks_msec() + LOBBY_PING_MS
	_set_state(ST_LOBBY)
	print("[NET] host port %d mode %s bind %s stamp %s" % [port, mode, bind if bind != "" else "*", build_stamp()])
	_lobby_update()   # PARTEIEN + GEFUEHL (E2): wie lobby_changed, dazu lobby.summary
	return true


## PARTEIEN + GEFUEHL (E2) (2026-11-23): LOKALE SITZUNG VS PC (Vertrag e2 2.12, KONZEPT 7.2) – wie host(), aber OHNE ENet-Peer
## (multiplayer bleibt unberührt), local = true, Modus VERSUS, Karte = Versus-Vorgabe (TYCHO DUEL, sonst FREE ROAM als OPEN CITY),
## Plätze 1 Mensch A · 2 CPU EASY B · 3/4 geschlossen (A/B), LOBBY. Der Host-Eintrag entsteht READY und bleibt es. Netzsendungen
## laufen über _peer_to_player (leer) – kein Chat, kein Ping, kein HELLO. START baut dieselbe Funktion wie online (build_start).
func host_local(faction: String) -> bool:
	if state != ST_IDLE or _closing or not is_inside_tree():
		push_warning("NetSession.host_local: Sitzung ist nicht frei (Zustand %d) oder nicht im Baum" % state)
		return false
	_reset_session()
	is_host = true
	local = true
	port = 0
	mode = MODE_VERSUS
	_my_faction = PlayerFaction.sanitize(faction)
	local_player = 1
	_session_seed = _unix_ms() & 0x7FFFFFFF
	map = _versus_map()
	if map.is_empty():
		map = _free_fallback()
	_sync_lobby_info()
	options = _clean_options(options, true, _free_map())
	var me := _new_entry(1, _own_name(1), _my_faction, true)
	me["ready"] = true
	players = [me]
	_seat_cfg = _seats_local()
	_refresh_seats()
	_set_state(ST_LOBBY)
	print("[NET] local session (VS PC) map %s (%s) stamp %s" % [str(map.get("key", "")), str(map.get("kind", "")), build_stamp()])
	_lobby_update()
	return true


## Beitreten: JOINING → LOBBY (state_changed) bzw. failed + IDLE
func join(p_address: String, p_port: int, faction: String) -> void:
	if state != ST_IDLE or _closing or not is_inside_tree():
		push_warning("NetSession.join: Sitzung ist nicht frei (Zustand %d) oder nicht im Baum" % state)
		return
	_reset_session()
	is_host = false
	address = p_address.strip_edges()
	port = p_port
	_my_faction = PlayerFaction.sanitize(faction)
	_set_state(ST_JOINING)
	var peer := ENetMultiplayerPeer.new()
	var err := ERR_INVALID_PARAMETER if address == "" else peer.create_client(address, port, CHANNELS)
	if err != OK:
		print("[NET] join failed: %s:%d (error %d)" % [address, port, err])
		_fail(TXT_NO_HOST % [address, port])
		return
	_peer = peer
	multiplayer.multiplayer_peer = peer
	_join_deadline = Time.get_ticks_msec() + JOIN_TIMEOUT_MS
	print("[NET] join %s:%d stamp %s" % [address, port, build_stamp()])


## Sauber trennen (peer.close), Abgriff/Sperrliste weg, IDLE, last_notice = reason, dann freigeben. Mehrfach harmlos.
## Setzt Squads.LOCAL_PLAYER NICHT zurück (das macht main._ready). resolved/last_failure bleiben lesbar.
func leave(reason := "") -> void:
	if _closing:
		return
	_closing = true
	last_notice = reason
	if state != ST_IDLE:
		print("[NET] leave (state %d)%s" % [state, (" – " + reason) if reason != "" else ""])
	local = false   # PARTEIEN + GEFUEHL (E2) (2026-11-23): ein späteres HOST ist wieder eine Netz-Sitzung
	_untap()
	_drop_peer()
	_set_state(ST_IDLE)
	# Namen sofort freigeben: Eine neue Sitzung im selben Bild muss wieder /root/NetSession heißen (sonst träfe @rpc daneben)
	name = "NetSessionClosed"
	_queue_flush()


## Eigene Fraktion. PARTEIEN + GEFUEHL (E2) (2026-11-23): READY bleibt stehen (G9, Vertrag e2 2.6)
func set_faction(key: String) -> void:
	if state != ST_LOBBY:
		return
	_my_faction = PlayerFaction.sanitize(key)
	var e := player_entry(local_player)
	if not e.is_empty():
		e["faction"] = _my_faction
	if is_host:
		_lobby_update()
	else:
		rpc_id(1, "_rpc_set_faction", _my_faction)
		lobby_changed.emit()


func set_ready(on: bool) -> void:
	if state != ST_LOBBY:
		return
	var e := player_entry(local_player)
	if not e.is_empty():
		e["ready"] = on or local   # PARTEIEN + GEFUEHL (E2): lokal bleibt der Host immer READY (2.12)
	if is_host:
		_lobby_update()
	else:
		rpc_id(1, "_rpc_set_ready", on, _map_revision)
		lobby_changed.emit()


## Nur Host: Modus COOP/VERSUS; setzt ALLE READY zurück. Multiplayer Stufe 4: VERSUS nur, wenn die Karte es kann
## ("versus" in map.modes). Versus 0.9 (E1) (2026-11-22): VERSUS auf einer reinen Koop-Mission wählt selbst die Versus-Vorgabe
## TYCHO DUEL (net_maps.versus_default), fehlt sie, FREE ROAM (= OPEN CITY); auf FREE ROAM bleibt die Karte. Jeder Wechsel bricht
## eine Serie ab, die Optionen werden für den neuen Modus geprüft (Koop wie vor E1).
## PARTEIEN + GEFUEHL (E2) (2026-11-23): READY bleibt, außer die Karte wechselt (_take_map); die Plätze bekommen die Vorgabe des
## Modus (COOP: CPU/geschlossen → offen, alle Team 1; VERSUS: heutiges 1v1), Basendrehung auf 0. Lokal (VS PC) bleibt VERSUS fest.
func set_mode(p_mode: String) -> void:
	if not is_host or state != ST_LOBBY:
		return
	var m := _sanitize_mode(p_mode)
	if m == mode:
		return
	if local and m != MODE_VERSUS:
		return   # PARTEIEN + GEFUEHL (E2): VS PC kennt nur VERSUS
	if m == MODE_COOP and str(map.get("kind", "")) == KIND_MP:
		return   # Versus 0.9 (E1): eine Versus-Karte kann kein CO-OP – erst eine andere Karte wählen
	if m == MODE_VERSUS and not _map_modes().has(MODE_VERSUS):
		var pick := _versus_map()
		if pick.is_empty():
			return
		_take_map(pick)
		print("[NET] map %s (%s) – VERSUS" % [str(map.get("key", "")), str(map.get("kind", ""))])
	mode = m
	_seat_cfg = _seats_default()   # ONSLAUGHT (2026-11-24): lokal VERSUS = VS-PC-Vorgabe (von DROP YARD zurück), sonst wie bisher
	_base_turn = 0
	options = _clean_options(options, mode == MODE_VERSUS, _free_map())
	abort_series()
	_lobby_update()


## Multiplayer Stufe 4 (2026-11-18): Host, LOBBY – Karte wählen (entry aus NetMaps.list_for_host; die Sitzung liest die Datei
## über NetMaps.entry_for selbst neu: Größe und frische Prüfsumme). Neue Karte: alle READY aus, die Mitspieler prüfen neu
## (MAP OK), die Ausrüstung aller gilt nicht mehr (die Lobbyseiten schicken sie neu), VERSUS → CO-OP, wenn die Karte es nicht kann.
func set_map(entry: Dictionary) -> void:
	if not is_host or state != ST_LOBBY:
		return
	var path := str(entry.get("path", ""))
	var fresh := _map_entry(path)
	if fresh.is_empty():
		push_warning("NetSession.set_map: Karte %s fehlt oder ist kaputt" % path)
		return
	if str(fresh.get("path", "")) == str(map.get("path", "")) and str(fresh.get("sum", "")) == str(map.get("sum", "")):
		return
	var fresh_modes: Variant = fresh.get("modes", [])
	# PARTEIEN + GEFUEHL (E2) (2026-11-23): VS PC nur auf Versus-Karten und FREE ROAM (OPEN CITY). ONSLAUGHT (2026-11-24), Vertrag 8:
	# dazu die Onslaught-Karten (solo = lokale Sitzung)
	if local and not _is_ons_entry(fresh) and not (fresh_modes is Array and (fresh_modes as Array).has(MODE_VERSUS)):
		return
	var was := mode
	var was_ons := onslaught_map()
	_take_map(fresh)
	var ons := onslaught_map()
	# Versus 0.9 (E1) (2026-11-22): eine Versus-Karte stellt VERSUS ein, eine Mission (nur Koop) CO-OP; FREE ROAM behält den Modus.
	# ONSLAUGHT (2026-11-24): eine Onslaught-Karte stellt CO-OP ein (Koop gegen die Wellen, auch lokal); die lokale Sitzung kehrt von ihr
	# auf jeder anderen Karte zu VERSUS zurück (VS PC kennt sonst nur VERSUS)
	if ons:
		mode = MODE_COOP
	elif str(map.get("kind", "")) == KIND_MP:
		mode = MODE_VERSUS
	elif local:
		mode = MODE_VERSUS
	elif mode == MODE_VERSUS and not _map_modes().has(MODE_VERSUS):
		mode = MODE_COOP
	if mode != was or ons != was_ons:
		_seat_cfg = _seats_default()   # PARTEIEN + GEFUEHL (E2): Platzvorgabe des neuen Modus (ONSLAUGHT: bzw. der Karte)
	if ons:
		options = _clean_options({}, false, false)   # ONSLAUGHT (2026-11-24): keine Lobby-Optionen – Kit, Stadt und Regeln bringt der Modus
	elif mode != was or was_ons or options.has("police_checks"):   # EIN REGELWERK (E-R): police_checks nur auf einer freien Karte
		options = _clean_options(options, mode == MODE_VERSUS, _free_map())
	abort_series()   # Versus 0.9 (E1): neue Karte = neue Serie
	print("[NET] map %s (%s)%s" % [str(map.get("key", "")), str(map.get("kind", "")), " – ONSLAUGHT" if ons else ""])
	_lobby_update()


## Karte übernehmen (Host, LOBBY): Kopfzeile, Ausrüstung aller ungültig, READY aus, die Mitspieler prüfen neu (MAP OK). Aus
## set_map herausgezogen (Versus 0.9 (E1) (2026-11-22): set_mode wählt im Versus selbst eine Karte)
## PARTEIEN + GEFUEHL (E2) (2026-11-23): der Kartenwechsel ist die EINE Stelle, die READY löscht (lokal bleibt der Host READY);
## CPU-Einträge bleiben unberührt (immer READY, MAP OK); Basendrehung auf 0 (2.10)
func _take_map(fresh: Dictionary) -> void:
	_map_revision += 1
	map = fresh
	_sync_lobby_info()
	_gear.clear()
	_base_turn = 0
	for e in players:
		if (e as Dictionary).has("bot"):
			continue
		var own := int(e.get("player", 0)) == local_player
		e["ready"] = local and own
		e["gear_set"] = false
		e["map_ok"] = own
		e["map_why"] = ""


## Multiplayer Stufe 4: Host, LOBBY – Option setzen (time_limit 0/600/900/1200, gear equal/own). PARTEIEN + GEFUEHL (E2)
## (2026-11-23): dazu team_size equal/full (nur VERSUS); READY bleibt stehen (2.6), die Serie bricht wie bisher ab
func set_option(key: String, value) -> void:
	if not is_host or state != ST_LOBBY:
		return
	if onslaught_map():
		return   # ONSLAUGHT (2026-11-24), Vertrag 8: der Wellenmodus hat keine Lobby-Optionen
	var next := options.duplicate()
	next[key] = value
	next = _clean_options(next, mode == MODE_VERSUS, _free_map())
	if next == options:
		return
	options = next
	abort_series()   # Versus 0.9 (E1) (2026-11-22): andere Option = neue Serie
	_lobby_update()


## Multiplayer Stufe 4: eigene Ausrüstung, vier Listen (Format wie das Briefing, Marken charges:<id>:<n> erlaubt). Host: in den
## eigenen Eintrag; Mitspieler: _rpc_set_gear. Nur LOBBY. Kaputte Listen werden nicht gesetzt.
func set_gear(lists: Array) -> void:
	if state != ST_LOBBY or not _linked():   # PARTEIEN + GEFUEHL (E2): auch in der lokalen Sitzung
		return
	var clean := _clean_gear(lists)
	if clean.is_empty():
		push_warning("NetSession.set_gear: Listen ungültig – nicht gesetzt")
		return
	if is_host:
		var e := player_entry(local_player)
		if _gear.get(local_player) == clean and not e.is_empty() and bool(e.get("gear_set", false)):
			return
		_gear[local_player] = clean
		if not e.is_empty():
			e["gear_set"] = true
		_lobby_update()
	else:
		rpc_id(1, "_rpc_set_gear", clean)


## Multiplayer Stufe 4: Host – gesetzte Listen eines Spielers oder [] (= Kartenvorgabe)
func gear_of(player: int) -> Array:
	var g: Variant = _gear.get(player)
	return (g as Array).duplicate(true) if g is Array and (g as Array).size() == 4 else []


## Multiplayer Stufe 4: eigene Wallet (Profiles.wallet_of). Host: wallets[1]; Mitspieler: zusätzlich an den Host
## (_rpc_set_wallet). Ab LOBBY – in der Lobby bei Bedarf, im Spiel nach jeder Buchung.
func set_wallet(w: Dictionary) -> void:
	if not _linked() or state < ST_LOBBY:   # PARTEIEN + GEFUEHL (E2): auch in der lokalen Sitzung
		return
	if not _wallet_ok(w):
		push_warning("NetSession.set_wallet: Wallet zu groß oder ungültig – nicht gesetzt")
		return
	wallets[local_player] = w.duplicate(true)
	if not is_host:
		rpc_id(1, "_rpc_set_wallet", w)


## Host: Zustand LOBBY und start_problem() == "" (PARTEIEN + GEFUEHL (E2) (2026-11-23): ersetzt „≥ 2 Spieler, alle READY“ und A18
## „genau 2“ – beides steckt jetzt in start_problem, Vertrag e2 2.5)
func can_start() -> bool:
	if not is_host or state != ST_LOBBY:
		return false
	return start_problem() == ""


## Versus 0.9 (E1) (2026-11-22): Name bleibt (net_lobby ruft ihn). PARTEIEN + GEFUEHL (E2) (2026-11-23): = start_problem()
func versus_problem() -> String:
	return start_problem()


## PARTEIEN + GEFUEHL (E2) (2026-11-23): STARTREGEL (Vertrag e2 2.5) – "" = startbar, sonst der Grund (Texte des Vertrags). Beide
## Rollen rechnen sie aus den Lobbydaten (Mitspieler: seats/players/map aus der Lobby des Hosts). Reihenfolge:
## 1 COOP wie bisher · 2 offener Platz · 3 weniger als 2 Teams · 4 mehr Teams als Basen (bzw. ≥ 3 Teams ohne ffa) ·
## 5 mehr belegte Plätze als mp.players.max · 6 CPU auf einer Koop-Mission · 7 Mensch nicht READY / ohne MAP OK.
## Mensch/CPU unterscheidet hier nur die Lobby-Bedienung (CPU ist immer bereit), keine Spielregel.
func start_problem() -> String:
	if is_host:
		_refresh_seats()
	if onslaught_map():
		return _ons_problem()   # ONSLAUGHT (2026-11-24), Vertrag 8: ein Mensch genügt
	if mode != MODE_VERSUS:
		return _coop_problem()
	for i in seats.size():
		if str((seats[i] as Dictionary).get("kind", "")) == SEAT_OPEN:
			return TXT_WAIT_JOIN % (i + 1)
	var line := _lineup()
	var teams: Array = line["teams"]
	if teams.size() < 2:
		return TXT_ONE_TEAM
	var title := str(map.get("title", "THIS MAP"))
	var bases := _map_int("sides", 2)
	if teams.size() > bases or (teams.size() >= 3 and map.get("ffa") != true):
		return TXT_SIDES % [title, bases]
	var most := _map_int("players_max", MAX_PLAYERS)
	if int(line["occupied"]) > most:
		return TXT_SQUADS_MAX % [title, most]
	if str(map.get("kind", "")) == KIND_MISSION and int(line["cpu"]) > 0:
		return TXT_CPU_VERSUS
	# E4a (2026-11-23), Vertrag e4 5.3: Anforderung der Karte (mp.requires) – SANCTUM ISLAND verlangt FACTIONS: NEUTRAL
	if _map_requires().has(REQ_NEUTRAL) and _factions() == FACTIONS_ALIGNED:
		return _tstr("TXT_NEEDS_NEUTRAL", TXT_NEEDS_NEUTRAL_FALLBACK) % title.to_upper()
	# E4a (2026-11-23), Vertrag e4 4: HANDICAP AGENTS einer Seite passt nicht auf ihre Plätze (≤ 4 Agenten je Platz) – dieselbe Regel für
	# jedes Team, ob Menschen oder CPU darin sitzen (W7)
	var fail: Array = line.get("hcp_fail", [])
	if not fail.is_empty():
		return _tstr("TXT_HCP_SLOTS", TXT_HCP_SLOTS_FALLBACK) % _letter(int(fail[0]))
	return _human_problem()


## Host: START bauen (build_start), Fortschreiben, an alle, selbst STARTING + start_received. Multiplayer Stufe 4 (2026-11-18): Karte
## aus der Lobby (map) – hat sich die Datei seit der Wahl verändert, bestätigen alle sie neu (wie bisher). PARTEIEN + GEFUEHL (E2)
## (2026-11-23): Serie, _series_next, _series_last, _rematch*, _base_turn + 1 (VERSUS) und next_ready werden ERST nach dem
## erfolgreichen Bau fortgeschrieben – build_start selbst hat keine Seiteneffekte.
func start_game() -> bool:
	if not can_start():
		return false
	var path := str(map.get("path", MissionData.FREE_ROAM_PATH))
	var sum := mission_sum(path)
	if sum == "" or sum != str(map.get("sum", "")):
		# Datei seit der Wahl verändert (oder weg): neu einlesen, alle prüfen neu – kein Start mit zwei verschiedenen Dateien
		push_warning("NetSession.start_game: Karte %s hat sich verändert – bitte neu bestätigen" % path)
		var again := map.duplicate()
		map = {}
		set_map(again)
		if map.is_empty():
			map = again
		return false
	var s := build_start()
	if s.is_empty():
		push_warning("NetSession.start_game: START ließ sich nicht bauen (Karte %s)" % path)
		return false
	LifeSeed.set_value(int(s.get("life_seed", 0)))   # wie bisher LifeSeed.choose in start_game (main setzt sie aus START erneut)
	if mode == MODE_VERSUS and s.get("series") is Dictionary:
		# Fortschreiben der Serie (Versus 0.9 (E1) _versus_start, zweiter Teil)
		series = (s["series"] as Dictionary).duplicate(true)
		_series_next = false
		_series_last = {}
		_rematch = false
		_rematch_at = 0
		_rematch_deadline = 0
		_rematch_up.clear()
		_base_turn += 1
	elif onslaught_map():
		# ONSLAUGHT (2026-11-24), Vertrag 8: PLAY AGAIN / READY FOR NEXT – der Auto-START ist erledigt (sonst startete die nächste
		# Rückkehr in die Lobby von selbst)
		_rematch = false
		_rematch_at = 0
		_rematch_deadline = 0
		_rematch_up.clear()
	next_ready = []
	for pid in _peer_to_player.keys():
		rpc_id(int(pid), "_rpc_start", s)
	# MENUE-MIX (2026-11-24), Bauplan menue_bau/PLAN.md 4: Aufstellung für PLAY AGAIN – der Schnappschuss VOR _on_start (START überschreibt
	# options mit den wirksamen Werten), gemerkt danach, einmal je START (auch Auto-START der Serie). Seats sind frisch (can_start).
	var again := _setup_snapshot(false)
	if local and not again.is_empty() and onslaught_map():
		again["vspc_prev"] = _vspc_prev()   # ONSLAUGHT (2026-11-24): die VS-PC-Aufstellung davor bleibt für die Kachel VS PC
	_on_start(s)
	if not again.is_empty():
		Profiles.remember_match("vspc" if local else "mp", again)
	return true


## PARTEIEN + GEFUEHL (E2) (2026-11-23): START bauen OHNE Seiteneffekte (Vertrag e2 2.8) – {} solange start_problem() != "", die
## Kartendatei sich geändert hat (start_game bestätigt dann neu) oder ein Versus-Skript fehlt. Liest Serie und _base_turn nur und
## legt eine Kopie mit dem NÄCHSTEN Spiel ins START; zweimal gerufen = gleiches Ergebnis bis auf match_id/host_unix_ms. Lokale und
## Netz-Sitzung bauen mit DIESER Funktion (Gleichheitsprobe VS PC = online). Multiplayer Stufe 4 (2026-11-18): Karte, match_id,
## kind, options; je Spieler loadout (gesetzte Ausrüstung bzw. Kartenvorgabe; VERSUS equal: Kit des Modus), mods und stance aus
## seiner Wallet (VERSUS equal: keine Mods, Haltung 0); bei einer Mission für alle ihre Fraktion (A2). VERSUS dazu: Plätze (Mensch
## und CPU aufsteigend) mit seat/team/agents/base/starts, CPU mit bot, loadout = Kit des Modus, mods leer, stance 0.
func build_start() -> Dictionary:
	if not is_host or state != ST_LOBBY:
		return {}
	if start_problem() != "":
		return {}
	var path := str(map.get("path", MissionData.FREE_ROAM_PATH))
	var sum := mission_sum(path)
	if sum == "" or sum != str(map.get("sum", "")):
		return {}
	var mission := MissionData.load_file(path)
	if mission.is_empty():
		push_error("NetSession.build_start: Mission %s fehlt" % path)
		return {}
	var kind := KIND_MISSION if str(map.get("kind", "")) == KIND_MISSION else KIND_FREE
	if str(map.get("kind", "")) == KIND_MP:
		kind = KIND_MP   # Versus 0.9 (E1) (2026-11-22): Versus-Karte
	var defaults := _map_loadout(mission)
	var equal := mode == MODE_VERSUS and str(options.get("gear", GEAR_EQUAL)) == GEAR_EQUAL
	# Versus 0.9 (E1) (2026-11-22): Stellschrauben (mp_tuning) nur hier, nur im Versus per load(); EIN REGELWERK (E-R) (2026-11-23):
	# Kit und Gerätefilter aus modes.gd (preload)
	var versus := mode == MODE_VERSUS
	var tuning: Script = _tuning() if versus else null
	if versus and tuning == null:
		push_warning("NetSession.build_start: %s fehlt oder lädt nicht – kein VERSUS-Start" % MP_TUNING_PATH)
		return {}
	var line: Dictionary = _lineup() if versus else {}
	var agents: Dictionary = line.get("agents", {})
	var map_faction := str(map.get("faction", ""))
	var ons := onslaught_map()   # ONSLAUGHT (2026-11-24), Vertrag 8: Wellenmodus (Koop-Zweig mit dem Kit des Modus)
	var list: Array = []
	for e in players:
		if bool(e.get("left", false)):
			continue
		var cpu := (e as Dictionary).has("bot")
		if cpu and not versus:
			continue   # Sicherheitsnetz: COOP kennt keine CPU-Plätze
		var p := int(e["player"])
		var loadout: Array = defaults.duplicate(true)
		var mods: Array = []
		var stance: Array = []
		if cpu:
			loadout = _versus_loadout([], true)   # CPU: das Kit des Modus je Agent, keine Mods, Haltung 0
			for i in 4:
				mods.append({})
				stance.append(0.0)
		elif ons:
			# ONSLAUGHT (2026-11-24), Vertrag 8/E5: je Agent das Kit des Modus (Long Range Rifle + Medikit, EQUAL), keine Mods, Haltung aus
			# der Wallet WIE DER CO-OP-ZWEIG (der Regler gehört dem Spieler)
			loadout = _ons_loadout()
			var w_ons: Variant = wallets.get(p)
			for i in 4:
				mods.append({})
				stance.append(_stance_of(w_ons, i))
		else:
			if not equal:
				var g := gear_of(p)
				if g.size() == 4:
					loadout = g
			if versus:
				loadout = _versus_loadout(loadout, equal)   # Versus 0.9 (E1): EQUAL Kit STANDARD, OWN ohne gesperrte Geräte (E-R: Modes)
			var w: Variant = wallets.get(p)
			for i in 4:
				mods.append({} if equal else _mods_of(w, i))
				stance.append(0.0 if equal else _stance_of(w, i))
		var faction := str(e["faction"])
		if kind == KIND_MISSION and map_faction != "":
			faction = PlayerFaction.sanitize(map_faction)
		var entry := {"player": p, "name": str(e["name"]), "faction": faction, "team": int(e["team"]), "loadout": loadout,
				"mods": mods, "stance": stance}
		if versus:
			entry["seat"] = SEAT_CPU if cpu else SEAT_HUMAN
			entry["agents"] = int(agents.get(p, 4))
			# E4a (2026-11-23), Vertrag e4 4: HANDICAP des Platzes (Gesundheit %, Zusatzagenten) nur, wenn ≠ {100, 0} – Mensch und CPU gleich
			var hcp := _seat_handicap(p, line)
			if int(hcp["health"]) != HCP_HEALTH_NONE or int(hcp["agents"]) != 0:
				entry["handicap"] = hcp
			if cpu:
				var bot: Variant = (e as Dictionary).get("bot")
				var level := str((bot as Dictionary).get("level", "easy")) if bot is Dictionary else "easy"
				entry["bot"] = {"level": level, "style": STYLE_AUTO}
		list.append(entry)
	var life := _life_value(MissionData.life_seed_of(mission, path))
	var mid := (_unix_ms() ^ life) & 0x7FFFFFFF
	if mid == 0:
		mid = 1
	var s := {"proto": PROTOCOL, "match_id": mid, "kind": kind, "mission_key": str(map.get("key", MISSION_KEY)),
			"mission_path": path, "mission_sum": sum, "life_seed": life, "mode": mode, "options": options.duplicate(),
			"host_unix_ms": _unix_ms(), "players": list}
	if versus:
		_versus_start(s, mission, kind == KIND_FREE, tuning, line)   # Zeit, OPEN CITY, Regel, RANKED, Plätze, Basen, Serie (rein)
	elif ons:
		_ons_start(s, list.size(), mid)   # ONSLAUGHT (2026-11-24): rule, Ladebild-Zeile, Saat der Wellen-Regie (rein)
	return s


## ONSLAUGHT (2026-11-24), Vertrag 8: START-Felder des Wellenmodus (rein wie _versus_start) – "rule", "split_line" (Ladebild: „SOLO“ /
## „CO-OP · n PLAYERS“, n = Trupps der Partie) und "ons" {"seed"}: Saat der Wellen-Regie, ≠ 0, aus match_id (nie der Stadtwürfel). mode
## bleibt "coop", kind "mp"; lokal und online derselbe Weg (Gleichheitsprobe: Unterschied nur match_id, host_unix_ms, ons.seed)
static func _ons_start(s: Dictionary, squads: int, mid: int) -> void:
	s["rule"] = ONS_RULE
	s["split_line"] = TXT_ONS_SOLO if squads <= 1 else TXT_ONS_COOP % squads
	var ons_seed := int((mid * 2654435761) & 0x7FFFFFFF)
	s["ons"] = {"seed": ons_seed if ons_seed != 0 else 1}


## ONSLAUGHT (2026-11-24), Vertrag 8/E5: vier Listen = je Agent das Kit des Modus (Modes.kit("onslaught"): Long Range Rifle + Medikit)
static func _ons_loadout() -> Array:
	var out: Array = []
	for i in 4:
		var picked: Array = []
		for v: Variant in Modes.kit(ONS_RULE):
			picked.append(str(v))
		out.append(picked)
	return out


## Lebenssaat wie LifeSeed.choose, aber OHNE sie zu setzen (build_start bleibt seiteneffektfrei): SW2_LIFE_SEED vor der Karte
static func _life_value(map_value: int) -> int:
	var env := OS.get_environment(LifeSeed.ENV_KEY).strip_edges()
	return env.to_int() if env.is_valid_int() else map_value


## Eintrag der Lobbyliste oder {}
func player_entry(player: int) -> Dictionary:
	for e in players:
		if int(e.get("player", 0)) == player:
			return e
	return {}


## Eigene Fraktion. Multiplayer Stufe 4: ab START die aus START (bei einer Mission deren Fraktion), sonst die der Lobby
func local_faction() -> String:
	if state >= ST_STARTING and start.get("players") is Array:
		for s in (start["players"] as Array):
			if s is Dictionary and int((s as Dictionary).get("player", 0)) == local_player:
				return PlayerFaction.sanitize((s as Dictionary).get("faction", _my_faction))
	var e := player_entry(local_player)
	return PlayerFaction.sanitize(e["faction"]) if not e.is_empty() else _my_faction


func team_of_player(player: int) -> int:
	var e := player_entry(player)
	if not e.is_empty():
		return int(e.get("team", 1))
	return 1 if mode == MODE_COOP else player


# ==============================================================================
#  VERSUS 0.9 (E1) (2026-11-22): ELIMINATION · SERIES (Vertrag scratchpad e1/VERTRAG.md 4.1, 6.3, 6.4, A7–A10, A13, A18)
#  Alles hier läuft nur im Versus; mp_tuning/mp_layer/versus_rules nur per load() (A22).
# ==============================================================================

## Host: Spiel der Serie werten (A10). PARTEIEN + GEFUEHL (E2) (2026-11-23): Serie je TEAM (Vertrag e2 2.11) – der Sieg zählt dem
## Team winner_team (0 = DRAW, zählt für niemanden); zuerst series.target (MpTuning.SERIES_WINS, 2) Siege; nach series.max_games
## (MpTuning.series_max_games(Seiten), 2 Seiten = 3) ohne Ziel die meisten Siege, sonst SERIES DRAW (winner 0). Ohne Serienende
## setzt das nächste START die Serie fort. "swap" (E1-Feld) = Basendrehung ungerade für das nächste Spiel. Rückgabe: Kopie der Serie
## mit "game" = das gerade gewertete Spiel, dazu "next_in" (REMATCH_DELAY_S, 0 beim Serienende) – MatchVersus legt sie in
## over.series. Zweimal für dasselbe Spiel: dieselbe Antwort. {} = keine Serie (Koop, abgebrochen, Mitspieler).
func series_result(winner_team: int) -> Dictionary:
	if is_host and mode == MODE_VERSUS and match_id != 0 and _vspc_scored != match_id:
		_vspc_scored = match_id
		_vspc_note(winner_team)   # VS PC 1.0 (E3) (2026-11-23): Trend gegen Computer (auch ohne laufende Serie, einmal je Partie)
	if not is_host or mode != MODE_VERSUS or series.is_empty():
		return {}
	if match_id != 0 and _series_scored == match_id and not _series_last.is_empty():
		return _series_last.duplicate(true)
	var wins: Dictionary = (series["wins"] as Dictionary).duplicate() if series.get("wins") is Dictionary else {}
	if winner_team > 0:
		wins[str(winner_team)] = int(wins.get(str(winner_team), 0)) + 1
	else:
		series["draws"] = int(series.get("draws", 0)) + 1
	series["wins"] = wins
	var game := maxi(int(series.get("game", 1)), 1)
	var target := maxi(int(series.get("target", 2)), 1)
	var max_games := maxi(int(series.get("max_games", series.get("best_of", 3))), 1)
	var over := false
	var champ := 0
	var keys: Array = wins.keys()
	keys.sort_custom(func(a, b): return int(str(a)) < int(str(b)))
	for k in keys:
		if int(wins[k]) >= target:
			over = true
			champ = int(str(k))
			break
	if not over and game >= max_games:
		over = true
		var best := -1
		for k in keys:
			var w := int(wins[k])
			if w > best:
				best = w
				champ = int(str(k))
			elif w == best:
				champ = 0   # Gleichstand an der Spitze = SERIES DRAW
	series["over"] = over
	series["winner"] = champ
	series["swap"] = _base_turn % 2 == 1   # start_game hat _base_turn schon für das nächste Spiel erhöht
	_series_next = not over
	var out := series.duplicate(true)
	var delay: Variant = _tconst("REMATCH_DELAY_S")
	out["next_in"] = float(delay) if not over and (delay is float or delay is int) else 0.0
	_series_scored = match_id
	_series_last = out.duplicate(true)
	# VS PC 1.0 (E3) Nacharbeit (2026-11-23), K14: kein print im Abrechnungsbild – die Serie steht kurz in der Schlusszeile von
	# MatchVersus (Schritt 3) und im MatchLog („end“.series)
	return out


## Host im Endschirm (RESULTS), VERSUS: zurück in die Lobby (return_to_lobby) mit Merker – sobald die eigene Lobbyseite
## REMATCH_SETTLE_MS steht und jeder Mitspieler seine gemeldet hat, setzt die Sitzung alle READY und startet das nächste Spiel selbst
## (gleiche Karte, Modus, Optionen, Aufstellung). PARTEIEN + GEFUEHL (E2) (2026-11-23): läuft die Serie, ist es ihr nächstes Spiel;
## ist sie vorbei oder gibt es keine, beginnt eine NEUE Serie mit derselben Aufstellung – die Basen drehen sich über _base_turn
## weiter (2.10/2.11). Lokale Sitzung: ohne Warten auf Mitspieler-Lobbyseiten (es gibt keine). false = geht nicht.
func rematch() -> bool:
	# ONSLAUGHT (2026-11-24), Vertrag 8: auch im Wellenmodus – PLAY AGAIN (lokal) bzw. READY FOR NEXT (online) startet denselben Lauf neu
	var ons := onslaught_map()
	if not is_host or state != ST_RESULTS or (mode != MODE_VERSUS and not ons):
		return false
	if not ons and _tuning() == null:
		return false
	_rematch = true
	_rematch_at = 0
	_rematch_deadline = 0
	_rematch_up.clear()
	if not return_to_lobby():
		_rematch = false
		return false
	if ons:
		print("[NET] rematch – onslaught")
	elif _series_next and not series.is_empty():
		print("[NET] rematch – game %d follows" % (int(series.get("game", 1)) + 1))
	else:
		print("[NET] rematch – new series (base turn %d)" % _base_turn)
	return true


## Steht ein Auto-START der Serie aus (rematch lief, das nächste Spiel hat noch nicht begonnen)? Mitspieler: laut Lobby des Hosts
func rematch_pending() -> bool:
	return _rematch


## Host: Serie abbrechen – BACK TO LOBBY am Endschirm, Wechsel von Karte/Modus/Option, ein Spieler geht. Das nächste START beginnt
## eine neue Serie. Mehrfach harmlos. PARTEIEN + GEFUEHL (E2): auch jede echte Platz-/Teamänderung (_seats_changed)
func abort_series() -> void:
	if not is_host:
		return
	if not series.is_empty() or _rematch:
		print("[NET] series aborted")
	series = {}
	_series_next = false
	_series_last = {}
	_rematch = false
	_rematch_at = 0
	_rematch_deadline = 0
	_rematch_up.clear()


## PARTEIEN + GEFUEHL (E2) (2026-11-23): READY FOR NEXT im Endschirm (beide Rollen, RESULTS, VERSUS) – Mitspieler melden es dem Host
## (_rpc_next_up); der Host merkt es in next_ready, schickt die Liste an alle (_rpc_next) und meldet next_changed. Sind alle nicht
## gegangenen Menschen drin, ruft der Host sofort rematch() (der Countdown entfällt).
func ready_next() -> void:
	if state != ST_RESULTS or (mode != MODE_VERSUS and not onslaught_map()):   # ONSLAUGHT (2026-11-24): auch im Wellenmodus
		return
	if is_host:
		_next_add(local_player)
	elif _peer != null:
		rpc_id(1, "_rpc_next_up")


## PARTEIEN + GEFUEHL (E2) (2026-11-23): SHUFFLE TEAMS (Host, RESULTS, Serie vorbei) – die Teams der Plätze 2–4 drehen sich
## [t1, t2, t3, t4] → [t1, t4, t2, t3] (2v2: drei Paarungen im Kreis), dann rematch() als neue Serie. Die Basendrehung zählt weiter.
## false = nichts geändert (z. B. 1v3), Serie läuft noch oder kein Endschirm.
func shuffle_rematch() -> bool:
	if not is_host or state != ST_RESULTS or mode != MODE_VERSUS:
		return false
	if not series.is_empty() and not bool(series.get("over", false)):
		return false
	var t: Array = []
	for s in range(1, MAX_PLAYERS + 1):
		t.append(_cfg_team(s))
	var turned: Array = [t[0], t[3], t[1], t[2]]
	if turned == t:
		return false
	for s in range(2, MAX_PLAYERS + 1):
		(_seat_cfg[s] as Dictionary)["team"] = int(turned[s - 1])
	_recompute_teams()
	print("[NET] shuffle teams %s → %s" % [str(t), str(turned)])
	return rematch()


## PARTEIEN + GEFUEHL (E2): Host – Spieler p ist bereit für das nächste Spiel
func _next_add(player: int) -> void:
	if not next_ready.has(player):
		next_ready.append(player)
		next_ready.sort()
		for pid in _peer_to_player.keys():
			rpc_id(int(pid), "_rpc_next", next_ready.duplicate())
		next_changed.emit(next_ready.duplicate())
	for e in players:
		if (e as Dictionary).has("bot") or bool(e.get("left", false)):
			continue
		if not next_ready.has(int(e.get("player", 0))):
			return
	rematch()


# ==============================================================================
#  VS PC 1.0 (E3) (2026-11-23): SITZART FÜR ANZEIGEN, ÜBERNAHME, STUFENWECHSEL, VS-PC-TREND (Vertrag scratchpad e3/VERTRAG.md 10.7)
#  Nur Anzeige und Lobby-Bedienung – keine Spielregel fragt hier (Grundsatz W7).
# ==============================================================================
const CPU_TAG := "CPU"


## Wort für Anzeigen (Endschirm, Rückblick, Elo-Zeile): "CPU" für Computer-Plätze (ab START laut START, davor laut seats) UND für
## Plätze, die ein Computer übernommen hat (note_takeover); sonst "". Die EINE Quelle dieses Worts außerhalb der Lobbydateien (1.2).
func seat_tag(p: int) -> String:
	if _takeover.has(p):
		return CPU_TAG
	var list: Variant = start.get("players")
	if state >= ST_STARTING and list is Array and not (list as Array).is_empty():
		for e: Variant in (list as Array):
			if e is Dictionary and int((e as Dictionary).get("player", 0)) == p:
				return CPU_TAG if (e as Dictionary).has("bot") else ""
		return ""
	if p >= 1 and p <= seats.size() and seats[p - 1] is Dictionary:
		return CPU_TAG if str((seats[p - 1] as Dictionary).get("kind", "")) == SEAT_CPU else ""
	return ""


## MatchVersus (beide Rollen): ein Computer spielt Platz p weiter (Übernahme bei Abgang, KONZEPT 6.6) – nur der Merker für seat_tag;
## gelöscht bei _reset_session und beim nächsten START
func note_takeover(p: int) -> void:
	if p >= 1 and p <= MAX_PLAYERS and not _takeover.has(p):
		_takeover[p] = true
		print("[NET] takeover P%d" % p)


## Host (LOBBY oder Endschirm, VERSUS): alle Computer-Plätze der GEGNER des lokalen Spielers (Platz 1) auf diese Stufe – TRY <STUFE>?
## des Endschirms. Bricht die Serie ab (das nächste Spiel beginnt eine neue), _base_turn bleibt, der VS-PC-Trend beginnt von vorn.
## Die CPU-Einträge in players baut _refresh_seats beim nächsten Lobby-Abgleich bzw. START neu. false = nichts geändert (kein Host,
## unbekannte Stufe, kein Computer-Gegner).
func set_cpu_levels(level: String) -> bool:
	if not is_host or mode != MODE_VERSUS or (state != ST_LOBBY and state != ST_RESULTS):
		return false
	var lv := level.strip_edges().to_lower()
	# E4a (2026-11-23), Vertrag e4 4: "impossible+" = Stufe "impossible" + 125 % Gesundheit am Platz (die Stufe bleibt IMMER "impossible");
	# jeder andere Wert setzt einen IMPOSSIBLE+-Platz auf 100 % zurück
	var plus := lv == _level_plus()
	if not plus and not _levels().has(lv):
		return false
	var me := local_player if local_player >= 1 else 1
	var mine := _cfg_team(me)
	var hit := false
	for s in range(2, MAX_PLAYERS + 1):
		var cfg: Variant = _seat_cfg.get(s)
		if not (cfg is Dictionary) or _human_at(s) or str((cfg as Dictionary).get("kind", "")) != SEAT_CPU:
			continue
		if _cfg_team(s) == mine:
			continue
		var was_plus := _cfg_plus(cfg as Dictionary)
		(cfg as Dictionary)["level"] = _plus_level() if plus else lv
		if plus:
			(cfg as Dictionary)["health"] = _plus_health()
		elif was_plus:
			(cfg as Dictionary)["health"] = HCP_HEALTH_NONE
		hit = true
	if not hit:
		return false
	abort_series()
	# E4a (2026-11-23): der Trend führt die GESPEICHERTE Stufe ("impossible" auch für IMPOSSIBLE+) – ob die Gegner schon „+“ spielen, liest
	# der Endschirm aus START (mission_hud._vs_foes_plus)
	_vspc = {"wins": 0, "losses": 0, "level": _plus_level() if plus else lv}
	print("[NET] cpu levels of the opponents -> %s" % lv)
	if state == ST_LOBBY:
		_lobby_update()
	return true


## VS-PC-Trend (Host, nur lokal gehalten): {"wins", "losses", "level"} – Kopie
func vspc_trend() -> Dictionary:
	return _vspc.duplicate()


## series_result (Host, einmal je Partie): Trend des Teams von Platz 1 gegen Computer – Sieg → wins + 1, losses 0; Niederlage →
## losses + 1, wins 0; DRAW → beide 0; level = stärkste Computer-Stufe der Gegner im START. Ohne Computer-Gegner bleibt er stehen.
func _vspc_note(winner_team: int) -> void:
	var list: Variant = start.get("players")
	if not (list is Array):
		return
	var me := local_player if local_player >= 1 else 1
	var mine := -1
	for e: Variant in (list as Array):
		if e is Dictionary and int((e as Dictionary).get("player", 0)) == me:
			mine = int((e as Dictionary).get("team", me))
	if mine < 0:
		return
	var levels := _levels()
	var best := ""
	var rank := -1
	for e: Variant in (list as Array):
		if not (e is Dictionary) or not (e as Dictionary).has("bot") or int((e as Dictionary).get("team", 0)) == mine:
			continue
		var info: Variant = (e as Dictionary)["bot"]
		var lv := str((info as Dictionary).get("level", "")) if info is Dictionary else ""
		var r := levels.find(lv)
		if r > rank:
			rank = r
			best = lv
	if best == "":
		return
	var wins := int(_vspc.get("wins", 0))
	var losses := int(_vspc.get("losses", 0))
	if winner_team == 0:
		wins = 0
		losses = 0
	elif winner_team == mine:
		wins += 1
		losses = 0
	else:
		losses += 1
		wins = 0
	_vspc = {"wins": wins, "losses": losses, "level": best}
	# VS PC 1.0 (E3) Nacharbeit (2026-11-23), K14: kein print im Abrechnungsbild – der Trend steht in der Schlusszeile von MatchVersus
	# (vspc_trend, Schritt 3)


## START im Versus ergänzen (A13, 4.1, 6.4) – PARTEIEN + GEFUEHL (E2) (2026-11-23): der REINE Teil (nur Felder ins START, Serie/
## _base_turn nur gelesen; das Fortschreiben macht start_game). options = Zeitlimit des Modus (Handkarte/OPEN CITY), Ausrüstungsart,
## open_city, team_size; mode_rule; ranked = MpTuning.ranked mit vier Werten; split/split_line/sides/ffa/team_size/practice/
## session_seed; je Spieler base und (mit mp-Ebene) starts; series = Kopie mit dem NÄCHSTEN Spiel.
func _versus_start(s: Dictionary, mission: Dictionary, open_city: bool, tuning: Script, line: Dictionary) -> void:
	var gear := GEAR_OWN if str(options.get("gear", GEAR_EQUAL)) == GEAR_OWN else GEAR_EQUAL
	var team_size := TEAM_SIZE_FULL if bool(line.get("full", false)) else TEAM_SIZE_EQUAL
	# E4a (2026-11-23), Vertrag e4 3.1: Zeiten nach SEITENZAHL (≥ 3 Seiten auf einer Handkarte: ELIM_FFA) – fehlt elim_times_for: wie bisher
	var side_n := (line["teams"] as Array).size()
	var times: Variant = tuning.call("elim_times_for", open_city, side_n) if _has_method(tuning, "elim_times_for") \
			else tuning.call("elim_times", open_city)
	var limit := int((times as Dictionary).get("time", 0)) if times is Dictionary else 0
	s["options"] = {"time_limit": limit, "gear": gear, "open_city": open_city, "team_size": team_size}
	# E4a (2026-11-23), Vertrag e4 5.3/5.4/3.2/7.6: wirksame CITY (nach der Seitenregel, nie nach Menschenzahl), FACTIONS, Agenten je Team
	# (Vorgabe bzw. Wahl), HANDICAP je Team (nur wenn gesetzt)
	s["options"][OPT_CITY] = _city_for(line)
	s["options"][OPT_FACTIONS] = _factions()
	s["options"][OPT_AGENTS] = int(line.get("team_agents", 4))
	var team_hcp := _team_hcp()
	if not team_hcp.is_empty():
		s["options"][OPT_TEAM_HCP] = team_hcp
	s["mode_rule"] = MODE_RULE_ELIMINATION
	var list: Array = s["players"]
	s["ranked"] = _ranked(line, tuning, gear, open_city, team_size)   # E4a: dazu HANDICAP und FACTIONS ALIGNED → UNRANKED
	var teams: Array = line["teams"]
	var by_team: Dictionary = line["by_team"]
	var agents: Dictionary = line["agents"]
	s["split"] = str(line["split"])
	s["split_line"] = _split_line(line)
	s["sides"] = teams.size()
	s["ffa"] = teams.size() >= 3
	s["team_size"] = team_size
	s["practice"] = _practice(line)
	s["session_seed"] = _session_seed
	# Basendrehung (2.10): Teams aufsteigend k = 0..n−1, Basis von Team k = seating[(k + _base_turn) mod n]
	var n := teams.size()
	var layer := _layer()
	var with_layer := layer != null and not open_city and not (layer.call("of", mission) as Dictionary).is_empty()
	var order: Array = []
	for k in n:
		order.append(k)
	if with_layer:
		var got: Variant = layer.call("seating", mission, str(line["split"]), n)
		if got is Array and (got as Array).size() == n:
			order = got
	var turn := _base_turn
	if with_layer and layer.call("rotate", mission) != true:
		turn = 0
	var row_v: Variant = _tconst("START_ROW_M")
	var row := float(row_v) if (row_v is float or row_v is int) else 1.6
	for k in n:
		var t := int(teams[k])
		var base := int(order[(k + turn) % n]) if n > 0 else 0
		var points: Array = []
		if with_layer:
			var got_points: Variant = layer.call("base_starts", mission, base)
			points = got_points if got_points is Array else []
		var i := 0   # Agenten des Teams in Platzreihenfolge durchnummeriert
		for seat: Variant in (by_team[t] as Array):
			var entry := _start_entry(list, int(seat))
			if entry.is_empty():
				continue
			entry["base"] = base
			if not points.is_empty():
				var starts: Array = []
				for a in int(agents.get(int(seat), 4)):
					starts.append(_start_point(points, i, row))
					i += 1
				entry["starts"] = starts
	s["series"] = _next_series(teams, tuning, turn)


## Spielereintrag des START (players) für eine Spielernummer oder {}
static func _start_entry(list: Array, player: int) -> Dictionary:
	for e: Variant in list:
		if e is Dictionary and int((e as Dictionary).get("player", 0)) == player:
			return e
	return {}


## PARTEIEN + GEFUEHL (E2): Startpunkt i eines Teams auf einer Basis mit n Punkten – i < n: Punkt i; sonst j = i − n: Punkt j mod n,
## (1 + j div n) · START_ROW_M HINTER der Basis (vorn(yaw) = (−sin, 0, −cos), walker: vorn = −Z), Blick und Ebene des Punkts
static func _start_point(points: Array, i: int, row: float) -> Dictionary:
	var n := points.size()
	var pt: Dictionary = points[i] if i < n else points[(i - n) % n]
	var pos: Vector3 = pt["pos"]
	var yaw := float(pt.get("yaw", 0.0))
	if i >= n:
		var j := i - n
		var r := deg_to_rad(yaw)
		var fwd := Vector3(-sin(r), 0.0, -cos(r))
		pos -= fwd * row * float(1 + floori(float(j) / float(n)))
	return {"pos": [pos.x, pos.y, pos.z], "yaw": yaw, "level": Levels.to_public(int(pt.get("level", 0)))}


## PARTEIEN + GEFUEHL (E2): Serie für das NÄCHSTE START (nur gelesen) – läuft sie, game + 1; sonst neu: Ziel SERIES_WINS, max_games
## je Seitenzahl, Siege je Team (Teamnummern als Text), best_of = max_games (E1-Anzeige), swap = Basendrehung ungerade (E1-Feld)
func _next_series(teams: Array, tuning: Script, turn: int) -> Dictionary:
	if _series_next and not series.is_empty() and not bool(series.get("over", false)):
		var next := series.duplicate(true)
		next["game"] = int(series.get("game", 1)) + 1
		next["swap"] = turn % 2 == 1
		return next
	var target_v: Variant = _tconst("SERIES_WINS")
	var target := int(target_v) if (target_v is int or target_v is float) else 2
	var max_games := teams.size() * (target - 1) + 1
	if tuning != null and _has_method(tuning, "series_max_games"):
		max_games = int(tuning.call("series_max_games", teams.size()))
	var wins := {}
	for t: Variant in teams:
		wins[str(int(t))] = 0
	return {"target": target, "max_games": max_games, "best_of": max_games, "game": 1, "wins": wins, "draws": 0,
			"swap": turn % 2 == 1, "over": false, "winner": 0}


## PARTEIEN + GEFUEHL (E2): Übung = JEDER Mensch hat nur Gegner mit Auszahlungsfaktor 0 (MpTuning.seat_pay; E2: jede CPU-Stufe 0) –
## dieselbe Faktorformel wie MatchVersus.settle (5.6): f = Σ(agents × seat_pay) / Σ agents über die Plätze aller anderen Teams
func _practice(line: Dictionary) -> bool:
	var tuning := _tuning()
	var by_seat: Dictionary = line.get("seat_level", {})
	var team_of: Dictionary = line.get("team_of", {})
	var agents: Dictionary = line.get("agents", {})
	for p: Variant in by_seat.keys():
		if str(by_seat[p]) != "":
			continue   # nur Menschen bekommen eine Auszahlung
		var num := 0.0
		var den := 0.0
		for q: Variant in by_seat.keys():
			if int(team_of[q]) == int(team_of[p]):
				continue
			var level := str(by_seat[q])
			var pay := 1.0 if level == "" else 0.0
			if tuning != null:
				pay = float(tuning.call("seat_pay", level))
			num += float(agents.get(q, 0)) * pay
			den += float(agents.get(q, 0))
		if den > 0.0 and num / den > 0.0:
			return false
	return true


# ==============================================================================
#  PARTEIEN + GEFUEHL (E2) (2026-11-23): PLÄTZE – Host-Aufrufe (nur Host, nur LOBBY; Vertrag e2 2.2/2.3). Jede Änderung →
#  _lobby_update(); READY bleibt stehen (2.6). Ändert ein Aufruf eine Art oder ein Team wirklich: _base_turn = 0 und die Serie
#  bricht ab (_seats_changed); Stufe, Fraktion und Option nicht.
# ==============================================================================

## Platz 2–4 ohne Menschen weiterschalten: OPEN → CPU EASY → MEDIUM → HARD → IMPOSSIBLE → IMPOSSIBLE+ → CLOSED → OPEN (back =
## rückwärts); lokal ohne OPEN; COOP nur OPEN ↔ CLOSED (keine CPU auf Koop-Missionen bzw. im Koop).
## E4a (2026-11-23), Vertrag e4 4: IMPOSSIBLE+ ist eine Kreisstelle, keine Stufe – "cpu:impossible+" = Stufe "impossible" + 125 %
## Gesundheit (_apply_seat); jeder Wechsel weg davon setzt die Gesundheit auf 100 %. Die Stelle „jetzt“ fragt nur Stufe + Gesundheit des
## Platzes (Zusatzagenten der Seite ändern sie nicht – sonst bliebe der Kreis bei HANDICAP AGENTS hängen).
func cycle_seat(seat: int, back := false) -> void:
	if not is_host or state != ST_LOBBY or seat < 2 or seat > MAX_PLAYERS or _human_at(seat):
		return
	var order: Array = []
	if mode == MODE_VERSUS and not local:
		order.append(SEAT_OPEN)
	if mode == MODE_VERSUS and str(map.get("kind", "")) != KIND_MISSION:
		for lv: Variant in _levels():
			order.append(SEAT_CPU + ":" + str(lv))
		order.append(SEAT_CPU + ":" + _level_plus())   # E4a: IMPOSSIBLE+ nach IMPOSSIBLE
	if mode == MODE_COOP and not local:   # ONSLAUGHT (2026-11-24): lokal (Wellenmodus solo) gibt es keinen offenen Platz
		order.append(SEAT_OPEN)
	order.append(SEAT_CLOSED)
	var cfg: Dictionary = _seat_cfg[seat]
	var now := str(cfg.get("kind", SEAT_OPEN))
	if now == SEAT_CPU:
		now += ":" + (_level_plus() if _cfg_plus(cfg) else str(cfg.get("level", "easy")))
	var at := order.find(now)
	var step := -1 if back else 1
	var pick := str(order[(at + step + order.size()) % order.size()]) if at >= 0 else str(order[0 if not back else order.size() - 1])
	var parts := pick.split(":")
	_apply_seat(seat, parts[0], parts[1] if parts.size() > 1 else "")


## Platz direkt setzen (Treiber, Schnellwahl): kind open/cpu/closed, level für CPU ("" = bisherige Stufe bzw. EASY). Platz 1 und
## Menschenplätze bleiben; COOP ohne CPU; lokal ohne OPEN.
func set_seat(seat: int, kind: String, level := "") -> void:
	if not is_host or state != ST_LOBBY or seat < 2 or seat > MAX_PLAYERS or _human_at(seat):
		return
	if kind != SEAT_OPEN and kind != SEAT_CPU and kind != SEAT_CLOSED:
		return
	if kind == SEAT_CPU and (mode != MODE_VERSUS or str(map.get("kind", "")) == KIND_MISSION):
		return
	if kind == SEAT_OPEN and local:
		return
	_apply_seat(seat, kind, level)


## Team eines Platzes 1..4 (auch Menschen) – nur VERSUS
func set_team(seat: int, team: int) -> void:
	if not is_host or state != ST_LOBBY or mode != MODE_VERSUS or seat < 1 or seat > MAX_PLAYERS:
		return
	if team < 1 or team > MAX_PLAYERS or _cfg_team(seat) == team:
		return
	(_seat_cfg[seat] as Dictionary)["team"] = team
	_seats_changed()
	_lobby_update()


## Fraktion eines CPU-Platzes (PlayerFaction.sanitize) – keine Art-/Teamänderung
func set_cpu_faction(seat: int, faction: String) -> void:
	if not is_host or state != ST_LOBBY or seat < 2 or seat > MAX_PLAYERS or _human_at(seat):
		return
	var cfg: Dictionary = _seat_cfg[seat]
	if str(cfg.get("kind", "")) != SEAT_CPU:
		return
	var f := PlayerFaction.sanitize(faction)
	if str(cfg.get("faction", "")) == f:
		return
	cfg["faction"] = f
	_lobby_update()


## Schnellwahl (2.3, nur VERSUS): "1v1", "2v2", "1v3", "ffa" – setzt Teams, belegt fehlende Plätze (CLOSED → CPU EASY; 1v1 schließt
## die Plätze 3/4), ändert keinen Menschenplatz außer dessen Team. ffa nur auf einer Karte mit ffa (sonst der Grund aus 2.5 Punkt 4).
func set_preset(key: String) -> void:
	if not is_host or state != ST_LOBBY or mode != MODE_VERSUS:
		return
	var before := _seat_shape()
	match key:
		"1v1":
			_preset_team(1, 1)
			_preset_fill(2, "easy")
			_preset_team(2, 2)
			for s in [3, 4]:
				if _human_at(s):
					_preset_team(s, 1 if s == 3 else 2)
				else:
					_set_kind(s, SEAT_CLOSED, "")
					_preset_team(s, 1 if s == 3 else 2)
		"2v2":
			var level := "easy"
			for s in range(2, MAX_PLAYERS + 1):
				if not _human_at(s) and str((_seat_cfg[s] as Dictionary).get("kind", "")) == SEAT_CPU:
					level = str((_seat_cfg[s] as Dictionary).get("level", "easy"))
					break
			for s in range(2, MAX_PLAYERS + 1):
				_preset_fill(s, level)
				if not _human_at(s) and str((_seat_cfg[s] as Dictionary).get("kind", "")) == SEAT_CPU:
					var was_plus := _cfg_plus(_seat_cfg[s] as Dictionary)
					(_seat_cfg[s] as Dictionary)["level"] = level
					if was_plus and not _cfg_plus(_seat_cfg[s] as Dictionary):
						(_seat_cfg[s] as Dictionary)["health"] = HCP_HEALTH_NONE   # E4a (2026-11-23): weg von IMPOSSIBLE+ → 100 %
			# Menschen (und offene Plätze, auf die einer kommt) abwechselnd A, B, A, B nach Platznummer, CPU füllen die Lücken
			# nach Platznummer (erst A, dann B) – Lobby-Bedienung, keine Spielregel
			var count := {1: 0, 2: 0}
			var flip := 1
			var cpus: Array = []
			for s in range(1, MAX_PLAYERS + 1):
				if _human_at(s) or str((_seat_cfg[s] as Dictionary).get("kind", "")) == SEAT_OPEN:
					_preset_team(s, flip)
					count[flip] = int(count[flip]) + 1
					flip = 2 if flip == 1 else 1
				else:
					cpus.append(s)
			var gaps: Array = []
			for t in [1, 2]:
				for g in maxi(0, 2 - int(count[t])):
					gaps.append(t)
			for k in cpus.size():
				_preset_team(int(cpus[k]), int(gaps[k]) if k < gaps.size() else 2)
		"1v3":
			for s in range(2, MAX_PLAYERS + 1):
				_preset_fill(s, "easy")
			_preset_team(1, 1)
			for s in range(2, MAX_PLAYERS + 1):
				_preset_team(s, 2)
		"ffa":
			if map.get("ffa") != true:
				var why := TXT_SIDES % [str(map.get("title", "THIS MAP")), _map_int("sides", 2)]
				notice.emit(why)
				return
			for s in range(1, MAX_PLAYERS + 1):
				_preset_fill(s, "easy")
				_preset_team(s, s)
		_:
			return
	if _seat_shape() != before:
		_seats_changed()
	_lobby_update()


## PARTEIEN + GEFUEHL (E2) (2026-11-23): ZUSAMMENFASSUNG der Aufstellung (G17, Vertrag e2 2.7) – beide Rollen (Mitspieler: die
## Zusammenfassung aus der Lobby des Hosts, damit beide dieselben Zeilen zeigen). Nur Anzeige: FORCES und PERFORMANCE sind keine Regel.
func summary() -> Dictionary:
	if not is_host:
		var got: Variant = lobby.get("summary")
		var out: Dictionary = (got as Dictionary).duplicate(true) if got is Dictionary and not (got as Dictionary).is_empty() \
				else _empty_summary()
		# E4a (2026-11-23), Vertrag e4 3.3/4: die PAY-Zeile nennt den EIGENEN Faktor – der Mitspieler rechnet seinen aus den Lobbydaten
		if mode == MODE_VERSUS and str(out.get("pay_line", "")) != "":
			out["pay_line"] = _pay_line(_lineup(), local_player)
		return out
	_refresh_seats()
	return _build_summary()


## Ausrüstung eines Spielers im Versus (vier Listen): EQUAL je Agent das Kit des Modus; OWN die Listen ohne die Geräte, die der Modus
## nicht im Zugang hat. Bliebe eine Liste ohne Waffe, hieße sie „alles wie im freien Spiel“ (Katalog, samt gesperrter Geräte) – sie
## bekommt dann ebenfalls das Kit. EIN REGELWERK (E-R) (2026-11-23): Kit und Filter aus Modes (ELIMINATION) statt versus_rules.gd.
static func _versus_loadout(loadout: Array, equal: bool) -> Array:
	var kit := Modes.kit(Modes.ELIMINATION)
	var out: Array = []
	for i in 4:
		var picked: Array = []
		if not equal and i < loadout.size() and loadout[i] is Array:
			for v: Variant in Modes.filter_loadout(Modes.ELIMINATION, loadout[i]):
				picked.append(str(v))
		if not _has_weapon(picked):
			picked = []
			for v: Variant in kit:
				picked.append(str(v))
		out.append(picked)
	return out


static func _has_weapon(list: Array) -> bool:
	for v: Variant in list:
		if Weapons.has(str(v)):
			return true
	return false


## ModeVersus auf einer reinen Koop-Mission: die Versus-Vorgabe (TYCHO DUEL) frisch gelesen, sonst FREE ROAM; {} = keine
func _versus_map() -> Dictionary:
	var pick: Dictionary = {}
	if _maps_script == null:
		_map_entry(MissionData.FREE_ROAM_PATH)   # lädt net_maps.gd einmal
	if _maps_script != null and _has_method(_maps_script, "versus_default"):
		var e: Variant = _maps_script.call("versus_default")
		if e is Dictionary and not (e as Dictionary).is_empty():
			pick = _map_entry(str((e as Dictionary).get("path", "")))
	if pick.is_empty():
		pick = _map_entry(MissionData.free_roam_path())
	return pick


static func _has_method(script: Script, method: String) -> bool:
	for m: Dictionary in script.get_script_method_list():
		if str(m.get("name", "")) == method:
			return true
	return false


## mp_tuning.gd (einmal per load) oder null
func _tuning() -> Script:
	if _tuning_script == null:
		_tuning_script = _versus_script(MP_TUNING_PATH)
	return _tuning_script


## Wert einer Stellschraube aus mp_tuning.gd (Konstante) oder null
func _tconst(key: String) -> Variant:
	var t := _tuning()
	if t == null:
		return null
	if _tuning_consts.is_empty():
		_tuning_consts = t.get_script_constant_map()   # PARTEIEN + GEFUEHL (E2): einmal je Sitzung (summary liest viele Werte)
	return _tuning_consts.get(key)


## Skript per load() (nur Versus-Zweige) oder null, wenn es fehlt oder nicht lädt
static func _versus_script(path: String) -> Script:
	if not ResourceLoader.exists(path):
		return null
	var s: Variant = load(path)
	return s if s is Script and (s as Script).can_instantiate() else null


## Host, LOBBY nach rematch(): der Auto-START (A8). Wartet, bis jeder Mitspieler seine Lobbyseite gemeldet hat (_rpc_lobby_up –
## käme START vorher, fände sein Menü die Sitzung nicht mehr in der Lobby), höchstens REMATCH_WAIT_MS; dann alle READY und
## start_game. Geht das nicht (Spieler weg, Karte fehlt, Zeit um): Serie abbrechen, READY aus, die Lobby bleibt bedienbar.
func _rematch_tick(now: int) -> void:
	for p in remote_players():
		if not _rematch_up.has(int(p)):
			if now >= _rematch_deadline:
				print("[NET] rematch: no lobby from P%d – series aborted" % int(p))
				abort_series()
				_lobby_update()
			return
	for e in players:
		if not bool(e.get("left", false)):
			e["ready"] = true
	# PARTEIEN + GEFUEHL (E2) (2026-11-23): geht die Aufstellung nach der Rückkehr nicht mehr (ein Mensch ging, Platz offen …),
	# bricht der Auto-START mit dem Grund ab (Systemzeile + notice), die Lobby bleibt bedienbar (2.11)
	var why := start_problem()
	if why == "" and can_start() and start_game():
		return
	if why == "":
		why = "REMATCH FAILED"
	print("[NET] rematch: %s – series aborted" % why)
	abort_series()
	if state == ST_LOBBY:
		for e in players:
			if not (e as Dictionary).has("bot"):
				e["ready"] = local and int(e.get("player", 0)) == local_player
		_chat_system(why)
		notice.emit(why)
		_lobby_update()


## Mitspieler: Serie aus der Lobby bzw. START prüfen (nur bekannte Felder, ganze Zahlen/Wahrheitswerte). PARTEIEN + GEFUEHL (E2)
## (2026-11-23): Siege je Team "1" bis "4" (nur vorhandene), dazu target und max_games
static func _clean_series(v: Variant) -> Dictionary:
	if not (v is Dictionary) or (v as Dictionary).is_empty():
		return {}
	var d: Dictionary = v
	var wins: Variant = d.get("wins", {})
	var clean_wins := {}
	if wins is Dictionary:
		for key: String in ["1", "2", "3", "4"]:
			var x: Variant = (wins as Dictionary).get(key)
			if typeof(x) in [TYPE_INT, TYPE_FLOAT]:
				clean_wins[key] = clampi(int(x), 0, 99)
	var out := {"wins": clean_wins}
	for key: String in ["best_of", "game", "draws", "winner", "target", "max_games"]:
		var x: Variant = d.get(key, 0)
		out[key] = clampi(int(x), 0, 99) if typeof(x) in [TYPE_INT, TYPE_FLOAT] else 0
	for key: String in ["swap", "over"]:
		out[key] = d.get(key) == true
	return out


# ==============================================================================
#  SPIELBEGINN (main.gd)
# ==============================================================================

## main als WeakRef (interiors für den Codec, _world_ready); Aufruf in main._enter_net_game
func attach_game(main: Node) -> void:
	_main_ref = weakref(main) if main != null else null


## main: eigene Welt steht, Aufdecken fertig. Host zählt sich selbst, Client meldet es dem Host.
func world_ready() -> void:
	if state != ST_STARTING or resolved:
		return
	print("[NET] world_ready P%d (local) %d" % [local_player, _unix_ms()])
	if is_host:
		_world_ready[local_player] = true
		_barrier_deadline = Time.get_ticks_msec() + BARRIER_TIMEOUT_MS
		_check_barrier()
	else:
		rpc_id(1, "_rpc_world_ready")


## Spielernummern ohne WORLD READY (Anzeige „WAITING FOR PLAYER 2 …“). Client: alle anderen bis GO (er kennt den Stand des
## Hosts nicht).
func waiting_for() -> Array:
	var out: Array = []
	if state != ST_STARTING or resolved:
		return out
	for e in start.get("players", []):
		var p := int(e.get("player", 0))
		if _is_left(p) or (e as Dictionary).has("bot"):
			continue   # PARTEIEN + GEFUEHL (E2) (2026-11-23): CPU-Plätze sind sofort bereit
		if is_host:
			if not _world_ready.has(p):
				out.append(p)
		elif p != local_player:
			out.append(p)
	return out


# ==============================================================================
#  PARTIE-KANAL UND ENDE (Multiplayer Stufe 4, 2026-11-18; Vertrag 2.3, 2.4, 7)
# ==============================================================================

## Host: eine Partie-Nachricht an einen Mitspieler (player 0 = alle nicht gegangenen Mitspieler; der Host selbst nie –
## seine eigenen Empfänger rufen ihn direkt). Nur IN_GAME/RESULTS, d.k Text, keine Objekte, ≤ MATCH_MAX_BYTES.
func send_match(player: int, d: Dictionary) -> void:
	if not is_host or not _linked() or not _in_match():   # PARTEIEN + GEFUEHL (E2): lokal harmlos (keine Mitspieler)
		return
	var size := _match_size(d)
	if size < 0:
		_drop("match: ungültig oder zu groß (k=%s)" % str(d.get("k", "?")))
		return
	if player == 0:
		for p in remote_players():
			var pid := _peer_of_player(int(p))
			if pid != 0:
				rpc_id(pid, "_rpc_match", d)
				match_bytes_sent += size
		return
	if player == local_player or _is_left(player):
		return
	var pid := _peer_of_player(player)
	if pid != 0:
		rpc_id(pid, "_rpc_match", d)
		match_bytes_sent += size


## Mitspieler → Host (Quittungen der Buchungen usw.). Nur IN_GAME/RESULTS.
func send_match_up(d: Dictionary) -> void:
	if is_host or _peer == null or not _in_match():
		return
	if _match_size(d) < 0:
		_drop("match_up: ungültig oder zu groß (k=%s)" % str(d.get("k", "?")))
		return
	rpc_id(1, "_rpc_match_up", d)


## Host: Partie vorbei – IN_GAME → RESULTS (eigener Zustand + _rpc_results an alle)
func match_over() -> void:
	if not is_host or state != ST_IN_GAME:
		return
	for pid in _peer_to_player.keys():
		rpc_id(int(pid), "_rpc_results")
		# MP-PRÜFUNG (2026-11-30): Abzug der Mitspieler lösen wie bei _player_gone – ihr FIRE_RELEASE vom Endschirm käme erst in
		# RESULTS an und würde verworfen, ihr Trupp feuerte hinter dem Endschirm ewig weiter
		var pl := int(_peer_to_player[pid])
		Commands.execute(Command.make(pl, Command.CANCEL_TRIGGER))
		Commands.execute(Command.make(pl, Command.FIRE_RELEASE))
	print("[NET] results %d" % _unix_ms())
	_set_state(ST_RESULTS)


## Host: IN_GAME/RESULTS → LOBBY für alle (BACK TO LOBBY, RESTART). Gegangene fallen aus der Liste, READY aus, START/Schranke
## geleert, lange Zeitgrenzen bis lobby_shown; Karte, Optionen, Ausrüstung und Wallets bleiben. Signal to_lobby (main wechselt
## die Szene). false = nicht in einer Partie.
func return_to_lobby() -> bool:
	if not is_host or not _linked() or _closing:   # PARTEIEN + GEFUEHL (E2): auch in der lokalen Sitzung (REMATCH, CHANGE SETUP)
		return false
	if state != ST_IN_GAME and state != ST_RESULTS:
		return false
	if not _rematch:
		abort_series()   # Versus 0.9 (E1) (2026-11-22), A8: jede Rückkehr außer rematch() bricht die Serie ab
	_back_to_lobby_state()
	var d := _lobby_dict()
	for pid in _peer_to_player.keys():
		rpc_id(int(pid), "_rpc_to_lobby", d)
	print("[NET] back to lobby %d" % _unix_ms())
	lobby["summary"] = d.get("summary", {})   # PARTEIEN + GEFUEHL (E2): lobby.summary wie in _lobby_update
	lobby["local"] = local
	to_lobby.emit()
	lobby_changed.emit()
	return true


## Mitspieler im Endschirm: BACK TO LOBBY gedrückt – der Host entscheidet (want_lobby)
func request_lobby() -> void:
	if is_host or _peer == null or not _in_match():
		return
	rpc_id(1, "_rpc_want_lobby")


## Die Lobbyseite steht (nach einer Rückkehr): nach LOBBY_SETTLE_MS normale Zeitgrenzen; der Host schickt die Lobby frisch.
## Versus 0.9 (E1) (2026-11-22), A8: Host nach rematch() – der Auto-START darf ab jetzt + REMATCH_SETTLE_MS (_rematch_tick);
## Mitspieler im Versus – meldet dem Host, dass seine Lobbyseite steht (_rpc_lobby_up)
func lobby_shown() -> void:
	if state != ST_LOBBY:
		return
	if _returning:
		_returning = false
		_normal_at = Time.get_ticks_msec() + LOBBY_SETTLE_MS
	if is_host:
		if _rematch and _rematch_at == 0:
			# ONSLAUGHT (2026-11-24): ohne Versus lädt die Sitzung kein mp_tuning.gd (A22) – Spiegel der Wartezeit
			var settle: Variant = _tconst("REMATCH_SETTLE_MS") if mode == MODE_VERSUS else ONS_REMATCH_SETTLE_MS
			var now := Time.get_ticks_msec()
			_rematch_at = now + (int(settle) if (settle is int or settle is float) else 0)
			_rematch_deadline = now + REMATCH_WAIT_MS
		_lobby_update()
	elif (mode == MODE_VERSUS or onslaught_map()) and _peer != null:   # ONSLAUGHT (2026-11-24): der Auto-START wartet auch hier darauf
		rpc_id(1, "_rpc_lobby_up")


# ==============================================================================
#  CHAT (Chat + Cheats, 2026-11-22; Vertrag scratchpad chat/VERTRAG.md 2.6)
#  Zeile = {"p": Spieler 0..4 (0 = System), "n": Name ≤ NAME_MAX, "t": Text ≤ CHAT_MAX, "s": 0 Spieler / 1 System / 2 nur an
#  dich, "f": Fraktionsschlüssel ≤ CHAT_FACTION_MAX} – nur einfache Typen. Nichts je Bild, kein print je Zeile.
# ==============================================================================

## Beide Rollen, ab LOBBY: eine Zeile schicken. "" = unterwegs (sie erscheint, wenn sie vom Host zurückkommt – eine Reihenfolge
## für alle), sonst der Grund (TXT_CHAT_SLOW, TXT_CHAT_OFFLINE) für eine lokale Hinweiszeile.
func send_chat(text: String) -> String:
	if state < ST_LOBBY or _peer == null or _closing:
		return TXT_CHAT_OFFLINE
	var clean := _chat_clean(text)
	if clean == "":
		return ""
	if is_host:
		return "" if _chat_in(local_player, clean) else TXT_CHAT_SLOW
	if not _chat_take(local_player):
		return TXT_CHAT_SLOW
	rpc_id(1, "_rpc_chat_up", clean)
	return ""


## Host: Zeile eines Spielers annehmen – säubern, Takt je Spieler, Name/Fraktion aus der Lobbyliste, an alle. false =
## Taktgrenze: ein Mitspieler bekommt TXT_CHAT_SLOW NUR für sich (s = 2), der Host als Rückgabe von send_chat.
func _chat_in(player: int, raw: Variant) -> bool:
	var text := _chat_clean(raw)
	if text == "":
		return true
	if not _chat_take(player):
		# MP-PRÜFUNG (2026-11-30): die SLOW-Antwort höchstens einmal je CHAT_WINDOW_MS – sonst bekäme ein Flut-Client je verworfener
		# Zeile eine Antwort zurück
		var now := Time.get_ticks_msec()
		if player != local_player and now - int(_chat_slow_at.get(player, -CHAT_WINDOW_MS)) >= CHAT_WINDOW_MS:
			_chat_slow_at[player] = now
			var pid := _peer_of_player(player)
			if pid != 0:
				rpc_id(pid, "_rpc_chat", {"p": 0, "n": "", "t": TXT_CHAT_SLOW, "s": 2, "f": ""})
		return false
	var e := player_entry(player)
	var who := _clean_name(e.get("name", "")) if not e.is_empty() else ""
	var line := {"p": player, "n": who, "t": text, "s": 0, "f": _chat_faction(player)}
	# E4a (2026-11-23), Vertrag e4 3.4: im FFA schreibt ein Ausgeschiedener nur an Spieler ausgeschiedener Teams (bis zum Ende der Partie)
	var only := _chat_out_only(player)
	if only.is_empty():
		_chat_out(line)
	else:
		_chat_out_to(line, only)
	return true


## E4a (2026-11-23), Vertrag e4 3.4: MatchVersus (Host) meldet eine ausgeschiedene Seite (side_out). Nur ein Merker für den Chat – im FFA
## (START.sides ≥ 3) gehen Zeilen ihrer Spieler bis zum Ende der Partie nur an Spieler ausgeschiedener Teams. Gelöscht bei START, Rückkehr
## in die Lobby und neuer Sitzung.
func note_side_out(team: int) -> void:
	if team >= 1 and team <= MAX_PLAYERS and not _sides_out.has(team):
		_sides_out[team] = true


## E4a (2026-11-23): Empfänger einer Spielerzeile – [] = alle (Regelfall); im FFA (IN_GAME, START.sides ≥ 3), wenn das Team des Absenders
## aus ist: die Spielernummern aller Menschen ausgeschiedener Teams (der Absender ist darunter)
func _chat_out_only(player: int) -> Array:
	var out: Array = []
	if state != ST_IN_GAME or int(start.get("sides", 0)) < 3 or not _sides_out.has(team_of_player(player)):
		return out
	for e in players:
		if (e as Dictionary).has("bot"):
			continue
		var q := int(e.get("player", 0))
		if q >= 1 and _sides_out.has(team_of_player(q)) and not out.has(q):
			out.append(q)
	return out


## E4a (2026-11-23): Host – Zeile nur an diese Spieler (rpc_id wie _chat_out), selbst nur, wenn der Host darunter ist
func _chat_out_to(line: Dictionary, receivers: Array) -> void:
	for pid in _peer_to_player.keys():
		if receivers.has(int(_peer_to_player[pid])):
			rpc_id(int(pid), "_rpc_chat", line)
	if receivers.has(local_player):
		_chat_add(line)


## Host: an jeden Begrüßten (rpc_id – ein Peer mit anderer Fassung hätte andere RPC-IDs), dann selbst
func _chat_out(line: Dictionary) -> void:
	for pid in _peer_to_player.keys():
		rpc_id(int(pid), "_rpc_chat", line)
	_chat_add(line)


## Host: Systemzeile an alle (PLAYER n JOINED/LEFT)
func _chat_system(text: String) -> void:
	if not is_host or _peer == null:
		return
	_chat_out({"p": 0, "n": "", "t": text.substr(0, CHAT_MAX), "s": 1, "f": ""})


## Beide Rollen: in den Verlauf (älteste fallen heraus) und melden
func _chat_add(line: Dictionary) -> void:
	chat_log.append(line)
	while chat_log.size() > CHAT_LOG_MAX:
		chat_log.pop_front()
	chat_line.emit(line)


## Takt: true = darf (und zählt die Zeile), false = schon CHAT_BURST Zeilen in den letzten CHAT_WINDOW_MS
func _chat_take(player: int) -> bool:
	var now := Time.get_ticks_msec()
	var times: Array = _chat_times.get(player, [])
	while not times.is_empty() and now - int(times[0]) >= CHAT_WINDOW_MS:
		times.pop_front()
	if times.size() >= CHAT_BURST:
		_chat_times[player] = times
		return false
	times.append(now)
	_chat_times[player] = times
	return true


## Farbe einer Zeile: ab START die Fraktion aus START (bei einer Mission die der Mission), in der Lobby die gezeigte (Mission:
## deren Fraktion, sonst die gewählte)
func _chat_faction(player: int) -> String:
	if state >= ST_STARTING and start.get("players") is Array:
		for s in (start["players"] as Array):
			if s is Dictionary and int((s as Dictionary).get("player", 0)) == player:
				return PlayerFaction.sanitize((s as Dictionary).get("faction", PlayerFaction.DEFAULT))
	if str(map.get("kind", "")) == KIND_MISSION and str(map.get("faction", "")) != "":
		return PlayerFaction.sanitize(map.get("faction", PlayerFaction.DEFAULT))
	var e := player_entry(player)
	return PlayerFaction.sanitize(e.get("faction", PlayerFaction.DEFAULT)) if not e.is_empty() else PlayerFaction.DEFAULT


## Text säubern: nur Zeichenketten, Steuerzeichen raus (unter 32, 127, C1, Zeilen-/Absatztrenner), Ränder weg, ≤ CHAT_MAX
static func _chat_clean(raw: Variant) -> String:
	if typeof(raw) != TYPE_STRING:
		return ""
	var s := str(raw).substr(0, CHAT_MAX * 4)
	var out := ""
	for i in s.length():
		var c := s.unicode_at(i)
		if c >= 32 and c != 127 and (c < 0x80 or c > 0x9F) and c != 0x2028 and c != 0x2029:
			out += s[i]
	return out.strip_edges().substr(0, CHAT_MAX)


## Mitspieler: Zeile vom Host prüfen (Typen, Bereiche, Längen) – saubere Kopie oder {} (verwerfen)
static func _chat_check(v: Variant) -> Dictionary:
	if not (v is Dictionary):
		return {}
	var d: Dictionary = v
	if typeof(d.get("p")) != TYPE_INT or typeof(d.get("s")) != TYPE_INT:
		return {}
	if typeof(d.get("n")) != TYPE_STRING or typeof(d.get("t")) != TYPE_STRING or typeof(d.get("f")) != TYPE_STRING:
		return {}
	var p := int(d["p"])
	var s := int(d["s"])
	var n := str(d["n"])
	var t := str(d["t"])
	var f := str(d["f"])
	if p < 0 or p > MAX_PLAYERS or s < 0 or s > 2:
		return {}
	if n.length() > NAME_MAX or t.length() > CHAT_MAX or f.length() > CHAT_FACTION_MAX:
		return {}
	return {"p": p, "n": n, "t": _chat_clean(t), "s": s, "f": f}


# ==============================================================================
#  ABGLEICH (Multiplayer Stufe 2, 2026-11-18) – Replikator anmelden, senden
# ==============================================================================

## main: Replikator-Knoten (ReplicationHost/-Client) anmelden; gepufferte zuverlässige Nachrichten sofort weiterreichen
func attach_replicator(node: Node) -> void:
	_replicator = weakref(node) if node != null else null
	if node == null:
		return
	var buf := _repl_buf
	_repl_buf = []
	for e in buf:
		if is_instance_valid(node):
			node.callv(str(e[0]), e[1])


## Host: Spielernummern der verbundenen Mitspieler (ohne sich selbst, ohne Gegangene), aufsteigend
func remote_players() -> Array:
	var out: Array = []
	if not is_host or _peer == null:
		return out
	for pid in _peer_to_player.keys():
		var p := int(_peer_to_player[pid])
		if p != local_player and not _is_left(p):
			out.append(p)
	out.sort()
	return out


## Host: ein Schnappschuss-Paket an einen Mitspieler (unzuverlässig-geordnet, Kanal CHANNEL_SNAP). Multiplayer Stufe 4: auch
## im Endschirm (RESULTS) – die Welt hinter dem Endschirm läuft bei beiden weiter
func send_snapshot(player: int, bytes: PackedByteArray) -> void:
	if not is_host or _peer == null or not _in_match():
		return
	var pid := _peer_of_player(player)
	if pid == 0:
		return
	var smp := multiplayer as SceneMultiplayer
	if smp == null:
		return
	smp.send_bytes(bytes, pid, MultiplayerPeer.TRANSFER_MODE_UNRELIABLE_ORDERED, CHANNEL_SNAP)
	snap_bytes_sent += bytes.size()


## Multiplayer Stufe 3 (2026-11-18): Host → Mitspieler, ein Ereignis-Bündel. reliable = RPC _rpc_ev (Kanal 0), sonst
## send_bytes unzuverlässig-geordnet auf CHANNEL_SNAP (Kennbyte 0x45 – _on_peer_packet trennt es von den Schnappschüssen)
func send_events(player: int, bytes: PackedByteArray, reliable: bool) -> void:
	if not is_host or _peer == null or not _in_match() or bytes.is_empty():
		return
	var pid := _peer_of_player(player)
	if pid == 0:
		return
	if reliable:
		if bytes.size() > EV_MAX_BYTES:
			_drop("ev: Bündel zu groß (%d B)" % bytes.size())
			return
		rpc_id(pid, "_rpc_ev", bytes)
	else:
		var smp := multiplayer as SceneMultiplayer
		if smp == null:
			return
		smp.send_bytes(bytes, pid, MultiplayerPeer.TRANSFER_MODE_UNRELIABLE_ORDERED, CHANNEL_SNAP)
	ev_bytes_sent += bytes.size()


## Host → Mitspieler (zuverlässig, Kanal 0)
func send_spawn(player: int, list: Array) -> void:
	_send_to(player, "_rpc_spawn", list)


func send_despawn(player: int, list: Array) -> void:
	_send_to(player, "_rpc_despawn", list)


func send_state(player: int, list: Array) -> void:
	_send_to(player, "_rpc_state", list)


func send_manifest(player: int, d: Dictionary) -> void:
	_send_to(player, "_rpc_manifest", d)


## Mitspieler → Host: Sicht (unzuverlässig-geordnet, Kanal 1)
func send_view(d: Dictionary) -> void:
	if is_host or _peer == null or not _in_match():
		return
	rpc_id(1, "_rpc_view", d)


## Mitspieler → Host: unbekannte IDs (zuverlässig)
func send_need(ids: Array) -> void:
	if is_host or _peer == null or not _in_match() or ids.is_empty():
		return
	rpc_id(1, "_rpc_need", ids.slice(0, NEED_MAX))


func _send_to(player: int, method: String, payload) -> void:
	if not is_host or _peer == null or not _in_match():
		return
	var pid := _peer_of_player(player)
	if pid != 0:
		rpc_id(pid, method, payload)


func _replicator_node() -> Node:
	if _replicator == null:
		return null
	var r: Variant = _replicator.get_ref()
	return r if r != null and is_instance_valid(r) and not (r as Node).is_queued_for_deletion() else null


## Zuverlässige Abgleich-Nachricht an den Replikator; fehlt er noch: puffern (≤ REPL_BUFFER, älteste fallen heraus)
func _to_replicator(method: String, args: Array) -> void:
	var r := _replicator_node()
	if r != null:
		r.callv(method, args)
		return
	_repl_buf.append([method, args])
	if _repl_buf.size() > REPL_BUFFER:
		_repl_buf.pop_front()
		_drop("Abgleich-Puffer voll (%d) – älteste Nachricht verworfen" % REPL_BUFFER)


## SceneMultiplayer.peer_packet: Schnappschuss vom Host (nur Mitspieler, nur IN_GAME/RESULTS, nur Absender 1)
func _on_peer_packet(id: int, packet: PackedByteArray) -> void:
	if is_host or not _in_match() or id != 1:
		return
	var r := _replicator_node()
	# Multiplayer Stufe 3 (2026-11-18): Ereignis-Bündel (Kennbyte 0x45) an on_events, alles andere wie bisher
	if packet.size() > 0 and packet[0] == EV_MAGIC:
		ev_bytes_rx += packet.size()
		if r != null:
			r.call("on_events", packet, false)
		return
	snap_bytes_rx += packet.size()
	if r != null:
		r.call("on_snapshot", packet)


## Commands.set_forward (CLIENT-WELT, statisch) – dynamisch, damit der Parse nicht am Stand der anderen Datei hängt
func _set_forward(on: bool) -> void:
	var sc := Commands as Script
	if _forward_ok < 0:
		_forward_ok = 0
		for m in sc.get_script_method_list():
			if str((m as Dictionary).get("name", "")) == "set_forward":
				_forward_ok = 1
				break
	if _forward_ok == 1:
		sc.call("set_forward", on)


# ==============================================================================
#  SPIEL
# ==============================================================================

## Client: RTT zum Host. Host: RTT zu player (0 = schlechtester Mitspieler, 1 = er selbst = 0). -1 = unbekannt/weg.
func ping_ms(player := 0) -> int:
	if _peer == null or state < ST_LOBBY:
		return -1
	if not is_host:
		return _rtt(1)
	if player == 1:
		return 0
	if player != 0:
		return _rtt(_peer_of_player(player))
	var worst := -1
	for pid in _peer_to_player.keys():
		worst = maxi(worst, _rtt(int(pid)))
	return worst


## Host: letzte ausgeführte Fremdbefehle ohne AIM, älteste zuerst:
## [{player, verb, ok, why, unix_ms, agents:[ids], point}]
func last_remote(n := 16) -> Array:
	var take := mini(maxi(n, 0), _remote.size())
	return _remote.slice(_remote.size() - take)


## Abgriff aus Commands (nach jedem lokal gültigen Befehl). Nur Client im IN_GAME: eigene Befehle außer AIM an den Host.
## Seit Multiplayer Stufe 2 lief lokal nur die Vorschau (Vorwärts-Modus) bzw. ein ECHO-Verb – ausgeführt wird beim Host.
func on_local_command(cmd, _result: Dictionary) -> void:
	if is_host or state != ST_IN_GAME or _peer == null or cmd == null:
		return
	if int(cmd.player) != local_player or int(cmd.verb) == Command.AIM:
		return
	rpc_id(1, "_rpc_cmd", NetCodec.encode_command(cmd, _interiors()))


func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec()
	# Multiplayer Stufe 4: nach der Rückkehr in die Lobby zurück auf normale Zeitgrenzen (lobby_shown + LOBBY_SETTLE_MS)
	if _normal_at > 0 and now >= _normal_at:
		_normal_at = 0
		if state == ST_LOBBY:
			_set_timeouts(TIMEOUT_NORMAL)
	if is_host:
		if not _pending.is_empty() or not _kick_at.is_empty():
			_check_pending(now)
		if state == ST_LOBBY and now >= _next_ping:
			_next_ping = now + LOBBY_PING_MS
			if not _peer_to_player.is_empty():
				_refresh_pings()
				_lobby_update()
		elif state == ST_STARTING and _barrier_deadline > 0 and now >= _barrier_deadline:
			_barrier_timeout()
		if _rematch and _rematch_at > 0 and state == ST_LOBBY and now >= _rematch_at:
			_rematch_tick(now)   # Versus 0.9 (E1) (2026-11-22), A8: Auto-START des nächsten Spiels der Serie
		if not _wallet_late.is_empty():
			_flush_wallets()   # MP-PRÜFUNG (2026-11-30): zurückgehaltene Wallets (Taktgrenze) nachreichen
		return
	if state == ST_JOINING:
		if _join_deadline > 0 and now >= _join_deadline:
			print("[NET] join timeout %s:%d" % [address, port])
			_fail(TXT_NO_HOST % [address, port])
	elif state == ST_IN_GAME or state == ST_RESULTS:
		# Multiplayer Stufe 4: Partie-Nachrichten frühestens MATCH_HOLD_FRAMES Bilder nach GO, dann sofort und geordnet
		if _go_frames < MATCH_HOLD_FRAMES:
			_go_frames += 1
		elif not _match_q.is_empty():
			_flush_match_q()
		if state == ST_IN_GAME and now >= _aim_next:
			_aim_next = now + int(1000.0 / AIM_HZ)
			_send_aim(now)


# ==============================================================================
#  RPC – Reihenfolge: Godot vergibt die RPC-IDs nach sortiertem Methodennamen. Der Handshake heißt _h0_…_h2_ und steht so immer
#  zuerst – auch bei abweichender Fassung trifft HELLO dann _h0_hello, und die Ablehnung kommt sauber an. Neue RPCs NIE vor _h….
# ==============================================================================

## C→H: Handshake. Multiplayer Stufe 4: nur noch Protokoll und Stempel – die Karte prüft jeder Mitspieler in der Lobby
@rpc("any_peer", "call_remote", "reliable", 0)
func _h0_hello(info) -> void:
	if not is_host or _peer == null:
		return
	var sender := multiplayer.get_remote_sender_id()
	if _peer_to_player.has(sender) or _kick_at.has(sender):
		return
	_pending.erase(sender)
	if not (info is Dictionary):
		_reject(sender, "version", TXT_VERSION)
		return
	var d: Dictionary = info
	if typeof(d.get("proto")) != TYPE_INT or int(d["proto"]) != PROTOCOL or str(d.get("build", "")) != build_stamp():
		_reject(sender, "version", TXT_VERSION)
		return
	if _human_count() >= MAX_PLAYERS:
		_reject(sender, "full", TXT_FULL)
		return
	if state != ST_LOBBY:
		_reject(sender, "running", TXT_RUNNING)
		return
	# PARTEIEN + GEFUEHL (E2) (2026-11-23): nur auf den ersten Platz mit gespeicherter Art OPEN ohne Menschen (aufsteigend) –
	# CPU- und geschlossene Plätze nehmen niemanden auf; keiner frei → GAME IS FULL. Mitspielernummer = Platz.
	var player := 0
	for p in range(2, MAX_PLAYERS + 1):
		if not _human_at(p) and str((_seat_cfg.get(p, {}) as Dictionary).get("kind", SEAT_OPEN)) == SEAT_OPEN:
			player = p
			break
	if player == 0:
		_reject(sender, "full", TXT_FULL)
		return
	_peer_to_player[sender] = player
	var given := _clean_name(d.get("name", ""))
	players.append(_new_entry(player, given if given != "" else "PLAYER %d" % player,
			PlayerFaction.sanitize(d.get("faction", PlayerFaction.DEFAULT)), false))
	players.sort_custom(func(a, b): return int(a["player"]) < int(b["player"]))
	_refresh_seats()
	print("[NET] joined P%d (peer %d)" % [player, sender])
	rpc_id(sender, "_h1_welcome", player, _lobby_dict())
	# Chat + Cheats (2026-11-22): der Neue bekommt die letzten Zeilen (nach WELCOME – Kanal 0 hält die Reihenfolge), dann sehen alle
	# die Systemzeile
	for i in range(maxi(0, chat_log.size() - CHAT_BACKLOG), chat_log.size()):
		rpc_id(sender, "_rpc_chat", chat_log[i])
	_chat_system(TXT_JOINED % player)
	notice.emit(TXT_JOINED % player)
	_lobby_update()


## H→C: eigene Spielernummer + Lobbyzustand
@rpc("authority", "call_remote", "reliable", 0)
func _h1_welcome(player, p_lobby) -> void:
	if is_host or state != ST_JOINING or typeof(player) != TYPE_INT or not (p_lobby is Dictionary):
		return
	local_player = int(player)
	_join_deadline = 0
	_set_state(ST_LOBBY)   # Multiplayer Stufe 4: vor _apply_lobby – die Kartenprüfung (MAP OK) gilt nur in der Lobby
	_apply_lobby(p_lobby)
	print("[NET] welcome P%d" % local_player)
	lobby_changed.emit()


## H→C: Ablehnung (code version/full/running/timeout). Der Client schließt selbst.
@rpc("authority", "call_remote", "reliable", 0)
func _h2_reject(code, text) -> void:
	if is_host or state != ST_JOINING:
		return
	print("[NET] reject %s" % str(code))
	_fail(str(text))


## H→alle: Lobbyzustand (bei jeder Änderung + 1 Hz)
@rpc("authority", "call_remote", "reliable", 0)
func _rpc_lobby(p_lobby) -> void:
	if is_host or state != ST_LOBBY or not (p_lobby is Dictionary):
		return
	_apply_lobby(p_lobby)
	lobby_changed.emit()


@rpc("any_peer", "call_remote", "reliable", 0)
func _rpc_set_faction(key) -> void:
	var player := _sender_player()
	if player == 0 or state != ST_LOBBY or typeof(key) != TYPE_STRING:
		return
	var e := player_entry(player)
	if e.is_empty():
		return
	e["faction"] = PlayerFaction.sanitize(key)   # PARTEIEN + GEFUEHL (E2) (2026-11-23): READY bleibt stehen (2.6)
	_lobby_update()


@rpc("any_peer", "call_remote", "reliable", 0)
func _rpc_set_ready(on, revision) -> void:
	if typeof(revision) != TYPE_INT or revision != _map_revision:
		return
	var player := _sender_player()
	if player == 0 or state != ST_LOBBY or typeof(on) != TYPE_BOOL:
		return
	var e := player_entry(player)
	if e.is_empty():
		return
	# MP-PRÜFUNG (2026-11-30): ein READY, das vor dem Kartenwechsel unterwegs war, setzt nach _take_map (ready/map_ok false) nicht
	# wieder READY – erst gilt MAP OK des Mitspielers (gleicher Kanal, also vor einem neuen READY beim Host)
	if bool(on) and not bool(e.get("map_ok", false)):
		return
	e["ready"] = bool(on)
	_lobby_update()


## H→alle: START. Multiplayer Stufe 4: Der Mitspieler prüft die Karte erneut (Pfad, MD5) – weicht sie ab, verlässt er die
## Sitzung mit TXT_MAP (die Seite MULTIPLAYER zeigt es), statt mit einer anderen Welt zu starten.
@rpc("authority", "call_remote", "reliable", 0)
func _rpc_start(s) -> void:
	if is_host or state != ST_LOBBY or not (s is Dictionary):
		return
	var d: Dictionary = s
	if typeof(d.get("proto")) != TYPE_INT or int(d["proto"]) != PROTOCOL or not (d.get("players") is Array):
		return
	var path := str(d.get("mission_path", ""))
	var sum := mission_sum(path) if safe_map_path(path) else ""
	if sum == "" or sum != str(d.get("mission_sum", "")):
		print("[NET] start: map differs (%s)" % path)
		last_failure = TXT_MAP
		leave(TXT_MAP)
		session_ended.emit(TXT_MAP)
		return
	_on_start(d)


## C→H: Welt des Mitspielers steht
@rpc("any_peer", "call_remote", "reliable", 0)
func _rpc_world_ready() -> void:
	var player := _sender_player()
	if player == 0 or state != ST_STARTING or resolved:
		return
	_world_ready[player] = true
	print("[NET] world_ready P%d %d" % [player, _unix_ms()])
	_check_barrier()


## H→alle: Feuerpause aufheben
@rpc("authority", "call_remote", "reliable", 0)
func _rpc_go() -> void:
	if is_host or state != ST_STARTING:
		return
	_on_go()


## C→H: Befehl des Mitspielers (NetCodec)
@rpc("any_peer", "call_remote", "reliable", 0)
func _rpc_cmd(d) -> void:
	var player := _sender_player()
	if player == 0 or state != ST_IN_GAME:
		return
	if not (d is Dictionary) or typeof(d.get("p")) != TYPE_INT or int(d["p"]) != player:
		_drop("cmd: Spielernummer passt nicht (P%d)" % player)
		return
	if not _cmd_rate_ok(player, int(d["v"]) if typeof(d.get("v")) == TYPE_INT else 0):
		return   # MP-PRÜFUNG (2026-11-30): Taktgrenze – still verworfen
	var main := _main()
	if main == null or main.get("_world_ready") != true:
		return
	var cmd = NetCodec.decode_command(d, _interiors())
	if cmd == null:
		_drop("cmd: kaputt (P%d)" % player)
		return
	if int(cmd.verb) == Command.AIM:
		return   # Zielen kommt über _rpc_aim
	var out := Commands.execute(cmd)
	var ids: Array = []
	for a in cmd.agents:
		ids.append(NetIds.of(a))
	_remote.append({"player": player, "verb": int(cmd.verb), "ok": bool(out.get("ok", false)),
			"why": str(out.get("why", "")), "unix_ms": _unix_ms(), "agents": ids, "point": cmd.point})
	if _remote.size() > REMOTE_RING:
		_remote.pop_front()


## C→H: Zielzustand ~20 Hz (unzuverlässig-geordnet, Kanal 1)
@rpc("any_peer", "call_remote", "unreliable_ordered", 1)
func _rpc_aim(d) -> void:
	var player := _sender_player()
	if player == 0 or state != ST_IN_GAME:
		return
	if not (d is Dictionary):
		return
	var main := _main()
	if main == null or main.get("_world_ready") != true:
		return
	aim_received += 1
	var pa: PlayerAim = _aim_in.get(player)
	if pa == null:
		pa = PlayerAim.new()
		pa.player = player
		_aim_in[player] = pa
	NetCodec.decode_aim(d, _interiors(), pa)
	var cmd = Command.make(player, Command.AIM)
	cmd.aim = pa
	Commands.execute(cmd)


## H→C: SPAWN-Dicts (Multiplayer Stufe 2)
@rpc("authority", "call_remote", "reliable", 0)
func _rpc_spawn(list) -> void:
	if is_host or not _in_match() or not (list is Array) or (list as Array).size() > SPAWN_MAX:
		return
	_to_replicator("on_spawn", [list])


## H→C: DESPAWN [{"id", "w"}]
@rpc("authority", "call_remote", "reliable", 0)
func _rpc_despawn(list) -> void:
	if is_host or not _in_match() or not (list is Array) or (list as Array).size() > SPAWN_MAX:
		return
	_to_replicator("on_despawn", [list])


## H→C: AGENT-STATE-Dicts
@rpc("authority", "call_remote", "reliable", 0)
func _rpc_state(list) -> void:
	if is_host or not _in_match() or not (list is Array) or (list as Array).size() > SPAWN_MAX:
		return
	_to_replicator("on_state", [list])


## H→C: lebende Aufbau-IDs bei GO {"ped", "dead", "car"}
@rpc("authority", "call_remote", "reliable", 0)
func _rpc_manifest(d) -> void:
	if is_host or not _in_match() or not (d is Dictionary):
		return
	_to_replicator("on_manifest", [d])


## H→C: zuverlässiges Ereignis-Bündel (Multiplayer Stufe 3, 2026-11-18) – gepuffert wie SPAWN, bis der Replikator da ist
@rpc("authority", "call_remote", "reliable", 0)
func _rpc_ev(bytes) -> void:
	if is_host or not _in_match() or typeof(bytes) != TYPE_PACKED_BYTE_ARRAY:
		return
	var b: PackedByteArray = bytes
	if b.size() > EV_MAX_BYTES or b.size() < 8 or b[0] != EV_MAGIC:
		return
	ev_bytes_rx += b.size()
	_to_replicator("on_events", [b, true])


## C→H: unbekannte IDs (≤ NEED_MAX ganze Zahlen)
@rpc("any_peer", "call_remote", "reliable", 0)
func _rpc_need(ids) -> void:
	var player := _sender_player()
	if player == 0 or not _in_match():
		return
	if not (ids is Array) or (ids as Array).size() > NEED_MAX:
		_drop("need: kaputt (P%d)" % player)
		return
	if not _rate_take("need", player, RATE_NEED):
		return   # MP-PRÜFUNG (2026-11-30): Taktgrenze – still verworfen
	for v in ids:
		if typeof(v) != TYPE_INT:
			_drop("need: keine ID (P%d)" % player)
			return
	_to_replicator("on_need", [player, ids])


## C→H: Sicht des Mitspielers (unzuverlässig-geordnet, Kanal 1) – nicht gepuffert (die nächste kommt gleich)
@rpc("any_peer", "call_remote", "unreliable_ordered", 1)
func _rpc_view(d) -> void:
	var player := _sender_player()
	if player == 0 or not _in_match() or not (d is Dictionary):
		return
	var v: Dictionary = d
	if typeof(v.get("p")) != TYPE_INT or int(v["p"]) != player:
		_drop("view: Spielernummer passt nicht (P%d)" % player)
		return
	var pv: Variant = v.get("pv")
	var z: Variant = v.get("z")
	var yw: Variant = v.get("yw")
	var poly: Variant = v.get("poly", PackedVector2Array())
	var ok := typeof(pv) == TYPE_VECTOR3 and (pv as Vector3).is_finite()
	ok = ok and (typeof(z) == TYPE_FLOAT or typeof(z) == TYPE_INT) and is_finite(float(z)) and float(z) >= 0.0
	ok = ok and float(z) <= VIEW_ZOOM_MAX and typeof(yw) == TYPE_FLOAT and is_finite(float(yw))
	ok = ok and typeof(poly) == TYPE_PACKED_VECTOR2_ARRAY and (poly as PackedVector2Array).size() <= VIEW_POLY_MAX
	if not ok:
		_drop("view: kaputt (P%d)" % player)
		return
	if float(z) > VIEW_ZOOM_CAP:
		v = v.duplicate()
		v["z"] = VIEW_ZOOM_CAP   # MP-PRÜFUNG (2026-11-30): auf den echten Höchstzoom gedeckelt (VIEW_ZOOM_CAP)
	var r := _replicator_node()
	if r != null:
		r.call("on_view", player, v)


# --- Multiplayer Stufe 4 (2026-11-18): Lobby-Daten, Partie-Kanal, Ende (Vertrag 2.3) ---

## C→H: Mitspieler hat die Karte (gleicher Pfad, gleiche MD5) bzw. nicht – why = TXT_MAP / "MAP MISSING ON PLAYER n"
@rpc("any_peer", "call_remote", "reliable", 0)
func _rpc_map_ok(ok, why, revision) -> void:
	if typeof(revision) != TYPE_INT or revision != _map_revision:
		return
	var player := _sender_player()
	if player == 0 or state != ST_LOBBY or typeof(ok) != TYPE_BOOL or typeof(why) != TYPE_STRING:
		return
	var e := player_entry(player)
	if e.is_empty():
		return
	var text := "" if bool(ok) else str(why).strip_edges().substr(0, 80)
	if not bool(ok) and text == "":
		text = TXT_MAP
	if bool(e.get("map_ok", false)) == bool(ok) and str(e.get("map_why", "")) == text:
		return
	e["map_ok"] = bool(ok)
	e["map_why"] = text
	if not bool(ok):
		e["ready"] = false
	print("[NET] map P%d %s%s" % [player, "ok" if bool(ok) else "FAIL", "" if bool(ok) else " – " + text])
	_lobby_update()


## C→H: Ausrüstung des Mitspielers (4 Listen ≤ GEAR_MAX Kennungen)
@rpc("any_peer", "call_remote", "reliable", 0)
func _rpc_set_gear(lists) -> void:
	var player := _sender_player()
	if player == 0 or state != ST_LOBBY:
		return
	var clean := _clean_gear(lists)
	if clean.is_empty():
		_drop("gear: kaputt (P%d)" % player)
		return
	var e := player_entry(player)
	if e.is_empty():
		return
	if _gear.get(player) == clean and bool(e.get("gear_set", false)):
		return
	_gear[player] = clean
	e["gear_set"] = true
	_lobby_update()


## C→H: Wallet des Mitspielers (beim Beitritt, in der Lobby, im Spiel nach jeder Buchung)
@rpc("any_peer", "call_remote", "reliable", 0)
func _rpc_set_wallet(w) -> void:
	var player := _sender_player()
	if player == 0 or state < ST_LOBBY or not (w is Dictionary):
		return
	if not _wallet_ok(w):
		_drop("wallet: zu groß oder ungültig (P%d)" % player)
		return
	# MP-PRÜFUNG (2026-11-30): Taktgrenze – über RATE_WALLET wird die jüngste Wallet zurückgehalten und in _process nachgereicht
	# (die letzte Buchung geht so nie verloren, eine Flut kostet aber höchstens eine Kopie je Sekunde)
	if not _rate_take("wallet", player, RATE_WALLET):
		_wallet_late[player] = (w as Dictionary).duplicate(true)
		return
	_wallet_late.erase(player)
	wallets[player] = (w as Dictionary).duplicate(true)


## MP-PRÜFUNG (2026-11-30): Host – zurückgehaltene Wallets nachreichen, sobald der Eimer des Spielers wieder einen Platz hat
func _flush_wallets() -> void:
	for p: Variant in _wallet_late.keys():
		var player := int(p)
		if _peer_of_player(player) == 0:
			_wallet_late.erase(player)
		elif _rate_take("wallet", player, RATE_WALLET):
			wallets[player] = _wallet_late[player]
			_wallet_late.erase(player)


## MP-PRÜFUNG (2026-11-30): Token-Eimer je Art und Spieler – rate = [Nachfüllen je s, Spitze]. true = darf (cost abgezogen).
func _rate_take(kind: String, player: int, rate: Array, cost := 1.0) -> bool:
	var key := "%s:%d" % [kind, player]
	var now := Time.get_ticks_msec()
	var top := float(rate[1])
	var b: Variant = _buckets.get(key)
	var level := top
	if b is Array and (b as Array).size() == 2:
		level = minf(top, float(b[0]) + float(now - int(b[1])) * 0.001 * float(rate[0]))
	if level < cost:
		_buckets[key] = [level, now]
		return false
	_buckets[key] = [level - cost, now]
	return true


## MP-PRÜFUNG (2026-11-30): Taktgrenze der Befehle eines Mitspielers (RATE_CMD; Regeln bei den Konstanten)
func _cmd_rate_ok(player: int, verb: int) -> bool:
	if verb == Command.FIRE_RELEASE or verb == Command.CANCEL_TRIGGER:
		return true
	return _rate_take("cmd", player, RATE_CMD, RATE_STANCE_COST if verb == Command.STANCE else 1.0)


## H→C: Partie-Kanal (Tabelle 7) – geordnet in die Warteschlange, zugestellt über match_message (siehe _process)
@rpc("authority", "call_remote", "reliable", 0)
func _rpc_match(d) -> void:
	if is_host or not _in_match() or not (d is Dictionary):
		return
	var size := _match_size(d)
	if size < 0:
		return
	match_bytes_rx += size
	if _go_frames >= MATCH_HOLD_FRAMES and _match_q.is_empty():
		match_message.emit(d)
		return
	_match_q.append(d)
	if _match_q.size() > MATCH_QUEUE_MAX:
		_match_q.pop_front()
		_drop("match: Warteschlange voll – älteste Nachricht verworfen")


## C→H: Partie-Kanal Mitspieler → Host
@rpc("any_peer", "call_remote", "reliable", 0)
func _rpc_match_up(d) -> void:
	var player := _sender_player()
	if player == 0 or not _in_match() or not (d is Dictionary):
		return
	if _match_size(d) < 0:
		_drop("match_up: ungültig oder zu groß (P%d)" % player)
		return
	match_up.emit(player, d)


## H→C: Partie vorbei (IN_GAME → RESULTS)
@rpc("authority", "call_remote", "reliable", 0)
func _rpc_results() -> void:
	if is_host or state != ST_IN_GAME:
		return
	if not _match_q.is_empty():
		_flush_match_q()   # was vor dem Ende kam, zuerst (over, book …)
	print("[NET] results %d" % _unix_ms())
	_set_state(ST_RESULTS)


## H→C: zurück in die Lobby dieser Sitzung (BACK TO LOBBY, RESTART)
@rpc("authority", "call_remote", "reliable", 0)
func _rpc_to_lobby(p_lobby) -> void:
	if is_host or not (p_lobby is Dictionary):
		return
	if state != ST_STARTING and state != ST_IN_GAME and state != ST_RESULTS:
		return
	_back_to_lobby_state()
	_apply_lobby(p_lobby)
	print("[NET] back to lobby %d" % _unix_ms())
	to_lobby.emit()
	lobby_changed.emit()


## C→H: Mitspieler hat im Endschirm BACK TO LOBBY gedrückt
@rpc("any_peer", "call_remote", "reliable", 0)
func _rpc_want_lobby() -> void:
	var player := _sender_player()
	if player == 0 or not _in_match():
		return
	print("[NET] P%d wants the lobby" % player)
	want_lobby.emit(player)


## Versus 0.9 (E1) (2026-11-22): C→H – die Lobbyseite des Mitspielers steht (lobby_shown im Versus). Nur der Auto-START einer Serie
## wartet darauf (_rematch_tick); sonst ohne Wirkung.
@rpc("any_peer", "call_remote", "reliable", 0)
func _rpc_lobby_up() -> void:
	var player := _sender_player()
	if player == 0 or state != ST_LOBBY:
		return
	if _rematch:
		_rematch_up[player] = true


## PARTEIEN + GEFUEHL (E2) (2026-11-23): C→H – READY FOR NEXT des Mitspielers im Endschirm (Vertrag e2 2.11, 10)
@rpc("any_peer", "call_remote", "reliable", 0)
func _rpc_next_up() -> void:
	var player := _sender_player()
	if player == 0 or state != ST_RESULTS or (mode != MODE_VERSUS and not onslaught_map()):   # ONSLAUGHT (2026-11-24): auch hier
		return
	_next_add(player)


## PARTEIEN + GEFUEHL (E2) (2026-11-23): H→C – wer bereit für das nächste Spiel ist (≤ MAX_PLAYERS Spielernummern 1..4)
@rpc("authority", "call_remote", "reliable", 0)
func _rpc_next(list) -> void:
	if is_host or not _in_match() or not (list is Array) or (list as Array).size() > MAX_PLAYERS:
		return
	var clean: Array = []
	for v: Variant in (list as Array):
		if typeof(v) != TYPE_INT or int(v) < 1 or int(v) > MAX_PLAYERS:
			return
		if not clean.has(int(v)):
			clean.append(int(v))
	clean.sort()
	next_ready = clean
	next_changed.emit(next_ready.duplicate())


## Chat + Cheats (2026-11-22): C→H – eine Chatzeile des Mitspielers (der Host prüft und verteilt, _chat_in)
@rpc("any_peer", "call_remote", "reliable", 0)
func _rpc_chat_up(text) -> void:
	var player := _sender_player()
	if player == 0 or state < ST_LOBBY:
		return
	if typeof(text) != TYPE_STRING or str(text).length() > CHAT_MAX * 4:
		_drop("chat: ungültig (P%d)" % player)
		return
	_chat_in(player, text)


## Chat + Cheats (2026-11-22): H→C – eine Zeile für den Verlauf (Spieler, System oder nur an dich)
@rpc("authority", "call_remote", "reliable", 0)
func _rpc_chat(line) -> void:
	if is_host or state < ST_LOBBY:
		return
	var clean := _chat_check(line)
	if clean.is_empty():
		_drop("chat: Zeile ungültig")
		return
	_chat_add(clean)


# ==============================================================================
#  SIGNALE VON SCENEMULTIPLAYER
# ==============================================================================

func _on_peer_connected(id: int) -> void:
	if not is_host or _peer == null:
		return
	_pending[id] = Time.get_ticks_msec()


func _on_peer_disconnected(id: int) -> void:
	if not is_host or _peer == null:
		return
	_pending.erase(id)
	_kick_at.erase(id)
	_player_gone(id, "left")


## Client: Handshake. Multiplayer Stufe 4: ohne Missionsschlüssel/-summe (die Karte prüft die Lobby, _rpc_map_ok)
func _on_connected_to_server() -> void:
	if is_host or _peer == null or state != ST_JOINING:
		return
	print("[NET] connected, hello")
	var e := Profiles.active()
	rpc_id(1, "_h0_hello", {"proto": PROTOCOL, "build": build_stamp(), "name": _clean_name(e.get("display", "")),
			"faction": _my_faction})


func _on_connection_failed() -> void:
	if is_host or _peer == null or state != ST_JOINING:
		return
	print("[NET] connection failed %s:%d" % [address, port])
	_fail(TXT_NO_HOST % [address, port])


## Client: Verbindung zum Host weg. Zuerst leave (der Text bleibt so in last_notice, auch wenn die Lobby-Seite danach
## selbst leave("") ruft), dann die Signale; resolved/last_failure bleiben für main lesbar.
func _on_server_disconnected() -> void:
	if is_host or _peer == null:
		return
	if state == ST_JOINING:
		print("[NET] connection closed while joining")
		_fail(TXT_NO_HOST % [address, port])
		return
	var was := state
	# Multiplayer Stufe 4: im Endschirm hat der Host bewusst geschlossen (MAIN MENU) – wie in der Lobby
	var text := TXT_HOST_CLOSED if was == ST_LOBBY or was == ST_RESULTS else TXT_LOST
	if was == ST_IN_GAME and mode == MODE_VERSUS:
		text = TXT_HOST_FORFEIT   # Versus 0.9 (E1) (2026-11-22), A7: Host weg nach GO – niemand wird bezahlt
	last_failure = text
	print("[NET] lost (state %d): %s" % [was, text])
	if was == ST_STARTING and not resolved:
		resolved = true
		resolved_ok = false
	leave(text)
	session_ended.emit(text)
	if was == ST_STARTING:
		start_resolved.emit(false, text)


# ==============================================================================
#  INTERN
# ==============================================================================

func _set_state(s: int) -> void:
	if state == s:
		return
	state = s
	set_process(s != ST_IDLE)
	state_changed.emit(s)


func _reset_session() -> void:
	is_host = false
	local_player = 0
	mode = MODE_COOP
	players = []
	start = {}
	lobby = {}
	resolved = false
	resolved_ok = false
	last_failure = ""
	aim_received = 0
	_peer_to_player.clear()
	_pending.clear()
	_kick_at.clear()
	_world_ready.clear()
	_barrier_deadline = 0
	_join_deadline = 0
	_remote.clear()
	_aim_in.clear()
	_aim_last = null
	_replicator = null
	_repl_buf.clear()
	snap_bytes_sent = 0
	snap_bytes_rx = 0
	# Multiplayer Stufe 4
	map = {}
	options = {"time_limit": 0, "gear": GEAR_EQUAL}
	match_id = 0
	wallets = {}
	rounds = 0
	_gear.clear()
	_map_tag = ""
	_map_state = [false, ""]
	_map_sent = false
	_map_sent_ms = -100000
	_match_q.clear()
	_go_frames = 0
	_returning = false
	_normal_at = 0
	ev_bytes_sent = 0
	ev_bytes_rx = 0
	match_bytes_sent = 0
	match_bytes_rx = 0
	# Chat + Cheats (2026-11-22): neuer Verlauf je Sitzung (_back_to_lobby_state lässt ihn stehen)
	chat_log.clear()
	_chat_times.clear()
	_chat_slow_at.clear()   # MP-PRÜFUNG (2026-11-30)
	_buckets.clear()
	_wallet_late.clear()
	# Versus 0.9 (E1) (2026-11-22): keine Serie, kein Auto-START, Kartengrenze neu lesen
	series = {}
	_series_next = false
	_series_scored = 0
	_series_last = {}
	_rematch = false
	_rematch_at = 0
	_rematch_deadline = 0
	_rematch_up.clear()
	# PARTEIEN + GEFUEHL (E2) (2026-11-23): Netz-Sitzung, Plätze nach Vorgabe (COOP), keine READY-FOR-NEXT-Liste, Basendrehung 0
	# (_session_seed ziehen host()/host_local() neu)
	local = false
	_seat_cfg = _seats_for_mode()
	seats = []
	next_ready = []
	_base_turn = 0
	# VS PC 1.0 (E3) (2026-11-23): Übernahme-Merker und VS-PC-Trend gehören zur Sitzung
	_takeover.clear()
	_vspc = {"wins": 0, "losses": 0, "level": ""}
	_vspc_scored = 0
	_sides_out.clear()   # E4a (2026-11-23)


## HOSTING/JOINING gescheitert: Peer schließen, IDLE, failed. Der Knoten bleibt (neuer Versuch auf derselben Sitzung).
func _fail(text: String) -> void:
	last_failure = text
	_drop_peer()
	_join_deadline = 0
	_set_state(ST_IDLE)
	failed.emit(text)


## Peer verzögert schließen: nie mitten im Poll von SceneMultiplayer (Signale und RPCs kommen aus dessen Poll).
func _drop_peer() -> void:
	if _peer == null:
		return
	_dead_peers.append(_peer)
	_peer = null
	_queue_flush()


func _queue_flush() -> void:
	if not _flush_queued:
		_flush_queued = true
		_flush_dead.call_deferred()


## Am Bildende: Peers schließen (close() schickt jedem verbundenen Peer die Trennung), SceneMultiplayer die Trennung sehen
## lassen (poll → Signale + clear(): Pfad-Cache weg, sonst träfe ein neuer Beitritt mit alten Pfad-IDs ins Leere), dann der
## leere Offline-Peer wie ohne Netz. Nach leave() danach freigeben.
func _flush_dead() -> void:
	_flush_queued = false
	for p in _dead_peers:
		var peer: ENetMultiplayerPeer = p
		peer.close()
		if is_inside_tree() and multiplayer.multiplayer_peer == peer:
			multiplayer.poll()
			if multiplayer.multiplayer_peer == peer:
				multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	_dead_peers.clear()
	if _closing:
		queue_free()


func _untap() -> void:
	Commands.set_tap(null)
	Commands.set_denied([])
	_set_forward(false)   # Multiplayer Stufe 2: Vorwärts-Modus aus


func _sanitize_mode(m) -> String:
	return MODE_VERSUS if str(m) == MODE_VERSUS else MODE_COOP


func _clean_name(v) -> String:
	return str(v).strip_edges().substr(0, NAME_MAX) if typeof(v) == TYPE_STRING else ""


func _own_name(player: int) -> String:
	var n := _clean_name(Profiles.active().get("display", ""))
	return n if n != "" else "PLAYER %d" % player


## Multiplayer Stufe 4: dazu map_ok/map_why (Kartenprüfung; der Host selbst hat seine Karte immer) und gear_set
## PARTEIEN + GEFUEHL (E2) (2026-11-23): dazu "seat": "human" (Menschen; CPU-Einträge baut _refresh_seats mit "seat": "cpu")
func _new_entry(player: int, p_name: String, faction: String, host_flag: bool) -> Dictionary:
	return {"player": player, "name": p_name, "faction": faction, "team": 1, "ready": false, "ping": 0,
			"host": host_flag, "left": false, "map_ok": host_flag, "map_why": "", "gear_set": false, "seat": SEAT_HUMAN}


## Team nach Modus: COOP alle Team 1. PARTEIEN + GEFUEHL (E2) (2026-11-23): VERSUS Team aus der Platzbelegung (_seat_cfg) –
## setzt nur der Host, auch für Menschen
func _recompute_teams() -> void:
	for e in players:
		e["team"] = 1 if mode == MODE_COOP else _cfg_team(int(e["player"]))


## Multiplayer Stufe 4: Titel und Größe der gewählten Karte für die Kopfzeile (lobby, ZUSATZ)
func _sync_lobby_info() -> void:
	lobby = {"title": str(map.get("title", "FREE ROAM")), "size": str(map.get("size", ""))}


## Multiplayer Stufe 4 (Vertrag 2.2): Modus, Karte, Optionen, Spieler. PARTEIEN + GEFUEHL (E2) (2026-11-23): dazu "seats" (abgeleitete
## Plätze), "summary" (damit der Mitspieler dieselben Zeilen zeigt) und "local" (nur Anzeige)
func _lobby_dict() -> Dictionary:
	_refresh_seats()
	var list: Array = []
	for e in players:
		list.append((e as Dictionary).duplicate(true))
	var d := {"mode": mode, "map": map.duplicate(true), "map_revision": _map_revision, "options": options.duplicate(), "players": list}
	if mode == MODE_VERSUS:
		d["series"] = series.duplicate(true)   # Versus 0.9 (E1) (2026-11-22): Serienstand und Auto-START für die Lobby des Mitspielers
		d["rematch"] = _rematch
	elif onslaught_map():
		d["rematch"] = _rematch   # ONSLAUGHT (2026-11-24): Auto-START nach READY FOR NEXT (Anzeige beim Mitspieler)
	d["seats"] = seats.duplicate(true)
	d["summary"] = _build_summary()
	d["local"] = local
	return d


## Host: Plätze/Teams neu, lobby_changed, Liste an alle Begrüßten. PARTEIEN + GEFUEHL (E2): die Zusammenfassung steht danach auch
## in lobby.summary (beide Rollen lesen sie dort)
func _lobby_update() -> void:
	_refresh_seats()
	lobby["summary"] = _build_summary()
	lobby["local"] = local
	lobby_changed.emit()
	if state != ST_LOBBY:
		return
	var d := _lobby_dict()
	for pid in _peer_to_player.keys():
		rpc_id(int(pid), "_rpc_lobby", d)


## Client: Lobbyzustand übernehmen (geprüft). Multiplayer Stufe 4: Karte und Optionen dazu, danach die eigene Kartenprüfung
func _apply_lobby(d: Dictionary) -> void:
	mode = _sanitize_mode(d.get("mode", MODE_COOP))
	var list: Array = []
	var raw: Variant = d.get("players", [])
	if raw is Array and (raw as Array).size() <= MAX_PLAYERS:
		for e in raw:
			var clean := _clean_entry(e)   # PARTEIEN + GEFUEHL (E2) (2026-11-23): Felder geprüft (auch CPU-Einträge)
			if not clean.is_empty():
				list.append(clean)
	players = list
	var m: Variant = d.get("map")
	if m is Dictionary:
		map = _clean_map(m)
		_map_revision = int(d["map_revision"]) if typeof(d.get("map_revision")) == TYPE_INT else -1
	var o: Variant = d.get("options")
	if o is Dictionary:
		options = _clean_options(o, mode == MODE_VERSUS, _free_map())
	# Versus 0.9 (E1) (2026-11-22): Serienstand des Hosts (nur Anzeige)
	series = _clean_series(d.get("series")) if mode == MODE_VERSUS else {}
	_rematch = (mode == MODE_VERSUS or onslaught_map()) and d.get("rematch") == true   # ONSLAUGHT (2026-11-24): auch im Wellenmodus
	seats = _clean_seats(d.get("seats"))   # PARTEIEN + GEFUEHL (E2): Plätze des Hosts (start_problem rechnet daraus)
	_sync_lobby_info()
	lobby["summary"] = _clean_summary(d.get("summary"))
	lobby["local"] = d.get("local") == true   # nur Anzeige – der Mitspieler selbst ist nie lokal
	_check_map_local()


## Mitspieler: gewählte Karte selbst prüfen (gleicher Pfad, gleiche MD5) und dem Host melden – bei jeder neuen Karte und
## erneut (höchstens alle MAP_RESEND_MS), solange die Lobby des Hosts für uns etwas anderes zeigt
func _check_map_local() -> void:
	if is_host or _peer == null or state != ST_LOBBY or map.is_empty():
		return
	var path := str(map.get("path", ""))
	var tag := "%d|%s|%s|%s" % [_map_revision, str(map.get("key", "")), str(map.get("sum", "")), path]
	if tag != _map_tag:
		_map_tag = tag
		var here := mission_sum(path) if path != "" and safe_map_path(path) else ""   # E2: Name „local“ ist jetzt das Feld
		var ok := here != "" and here == str(map.get("sum", ""))
		var why := ""
		if not ok:
			why = (TXT_MAP_MISSING % local_player) if here == "" else TXT_MAP
		_map_state = [ok, why]
		_map_sent = false
	var e := player_entry(local_player)
	var shown_ok: bool = not e.is_empty() and bool(e.get("map_ok", false))
	var shown_why: String = str(e.get("map_why", "")) if not e.is_empty() else ""
	var same := shown_ok == bool(_map_state[0]) and (shown_ok or shown_why == str(_map_state[1]))
	var now := Time.get_ticks_msec()
	if _map_sent and (same or now - _map_sent_ms < MAP_RESEND_MS):
		return
	_map_sent = true
	_map_sent_ms = now
	rpc_id(1, "_rpc_map_ok", bool(_map_state[0]), str(_map_state[1]), _map_revision)


## Mitspieler: Karteneintrag des Hosts säubern (nur bekannte Felder, einfache Typen, begrenzte Länge)
func _clean_map(m: Dictionary) -> Dictionary:
	var modes: Array = []
	var raw_modes: Variant = m.get("modes", [])
	if raw_modes is Array:
		for v in (raw_modes as Array):
			var s := str(v)
			if (s == MODE_COOP or s == MODE_VERSUS) and not modes.has(s):
				modes.append(s)
	if modes.is_empty():
		modes = [MODE_COOP]
	var order: Variant = m.get("order", 0)
	var kind := str(m.get("kind", ""))
	var out := {"key": _short(m.get("key", ""), 64), "path": _short(m.get("path", ""), 200),
			"kind": kind if kind == KIND_MISSION or kind == KIND_MP else KIND_FREE,   # Versus 0.9 (E1): auch "mp"
			"title": _short(m.get("title", ""), MAP_TEXT_MAX), "size": _short(m.get("size", ""), 16),
			"faction": _short(m.get("faction", ""), 32), "campaign": _short(m.get("campaign", ""), 32),
			"order": int(order) if typeof(order) == TYPE_INT or typeof(order) == TYPE_FLOAT else 0,
			"desc": _short(m.get("desc", ""), MAP_TEXT_MAX), "sum": _short(m.get("sum", ""), 64), "modes": modes}
	# PARTEIEN + GEFUEHL (E2) (2026-11-23): Seiten (Basen), ffa, unterstützte Aufteilungen, Plätze höchstens, Stadtstufe (net_maps 3.4)
	var sides: Variant = m.get("sides", 2)
	out["sides"] = clampi(int(sides), 0, 8) if typeof(sides) == TYPE_INT or typeof(sides) == TYPE_FLOAT else 2
	out["ffa"] = m.get("ffa") == true
	var supports: Array = []
	var raw_sup: Variant = m.get("supports", [])
	if raw_sup is Array and (raw_sup as Array).size() <= 8:
		for v in (raw_sup as Array):
			var key := str(v)
			if key in ["1v1", "2v2", "1v2", "1v3", "1v1v2", "ffa3", "ffa4"] and not supports.has(key):
				supports.append(key)
	out["supports"] = supports
	var most: Variant = m.get("players_max", MAX_PLAYERS)
	out["players_max"] = clampi(int(most), 1, MAX_PLAYERS) if typeof(most) == TYPE_INT or typeof(most) == TYPE_FLOAT else MAX_PLAYERS
	out["city"] = _short(m.get("city", "full"), 16)
	# E4a (2026-11-23), Vertrag e4 5.3: Anforderungen der Karte (net_maps "requires") – nur kurze Texte, höchstens 8
	var req: Array = []
	var raw_req: Variant = m.get("requires", [])
	if raw_req is Array and (raw_req as Array).size() <= 8:
		for v in (raw_req as Array):
			if typeof(v) == TYPE_STRING and str(v).length() <= 32 and not req.has(str(v)):
				req.append(str(v))
	out["requires"] = req
	# ONSLAUGHT (2026-11-24), Vertrag S5: Regel der Karte und Skizzendaten (rally, Tore, Kistenpunkte als Welt-x/z)
	if str(m.get("rule", "")) == ONS_RULE:
		out["rule"] = ONS_RULE
		out["ons"] = _clean_ons_sketch(m.get("ons"))
	return out


## ONSLAUGHT (2026-11-24): Skizzendaten des Hosts prüfen – {"rally": [x, z], "gates": [[x, z] …], "crates": [[x, z] …]}, endliche Zahlen
## (±10 km), höchstens ONS_SKETCH_MAX Punkte je Liste; Kaputtes fällt weg
static func _clean_ons_sketch(v: Variant) -> Dictionary:
	var out := {"rally": [0.0, 0.0], "gates": [], "crates": []}
	if not (v is Dictionary):
		return out
	var d: Dictionary = v
	var rally := _clean_xz(d.get("rally"))
	if not rally.is_empty():
		out["rally"] = rally
	for key: String in ["gates", "crates"]:
		var raw: Variant = d.get(key)
		if not (raw is Array):
			continue
		var points: Array = out[key]
		for p: Variant in (raw as Array):
			if points.size() >= ONS_SKETCH_MAX:
				break
			var xz := _clean_xz(p)
			if not xz.is_empty():
				points.append(xz)
	return out


## ONSLAUGHT (2026-11-24): ein Punkt [x, z] aus Lobbydaten oder []
static func _clean_xz(v: Variant) -> Array:
	if not (v is Array) or (v as Array).size() != 2:
		return []
	var out: Array = []
	for x: Variant in (v as Array):
		if not (typeof(x) in [TYPE_INT, TYPE_FLOAT]) or not is_finite(float(x)):
			return []
		out.append(clampf(float(x), -10000.0, 10000.0))
	return out


static func _short(v: Variant, n: int) -> String:
	return str(v).substr(0, n) if v != null else ""


## Optionen auf erlaubte Werte (time_limit aus TIME_LIMITS, gear equal/own). Versus 0.9 (E1) (2026-11-22): im Versus bleibt das
## Zeitlimit des Modus stehen (MpTuning.elim_times: 360 Handkarte, 600 OPEN CITY – geprüft nur auf 0..VERSUS_TIME_MAX) und dazu
## open_city; im Koop die beiden Felder. EIN REGELWERK (E-R) (2026-11-23): police_checks (Modes.POLICE_RANDOM/POLICE_ON_CAUSE) bleibt
## NUR im Koop auf einer freien Karte (free_map) – dort ist die Polizei wählbar (Modes FREE_ROAM police_pick); sonst fällt es weg
## (Mission RANDOM, Versus ON_CAUSE – fest, Modes.police_checks).
static func _clean_options(o: Dictionary, versus := false, free_map := false) -> Dictionary:
	var t := 0
	var raw: Variant = o.get("time_limit", 0)
	if typeof(raw) == TYPE_INT or typeof(raw) == TYPE_FLOAT:
		t = int(raw)
	if versus:
		var out := {"time_limit": clampi(t, 0, VERSUS_TIME_MAX),
				"gear": GEAR_OWN if str(o.get("gear", GEAR_EQUAL)) == GEAR_OWN else GEAR_EQUAL,
				# PARTEIEN + GEFUEHL (E2) (2026-11-23): TEAM SIZE (MORE) – EQUAL TEAMS Vorgabe, FULL SQUADS = UNRANKED
				"team_size": TEAM_SIZE_FULL if str(o.get("team_size", TEAM_SIZE_EQUAL)) == TEAM_SIZE_FULL else TEAM_SIZE_EQUAL}
		if o.has("open_city"):
			out["open_city"] = o.get("open_city") == true
		# E4a (2026-11-23), Vertrag e4 3.2/4/5.3/5.4 (MORE): CITY (Wahl; die Kartengrenze rechnet _city_pick), FACTIONS (Vorgabe NEUTRAL),
		# AGENTS je Team ab 3 Teams (fehlt = Vorgabe je Seitenzahl), HANDICAP je Team (team_hcp, nur Werte > 0)
		var city := str(o.get(OPT_CITY, "")) if typeof(o.get(OPT_CITY)) == TYPE_STRING else ""
		if CITY_FALLBACK.has(city):
			out[OPT_CITY] = city
		out[OPT_FACTIONS] = FACTIONS_ALIGNED if str(o.get(OPT_FACTIONS, "")) == FACTIONS_ALIGNED else FACTIONS_NEUTRAL
		var ag: Variant = o.get(OPT_AGENTS)
		if typeof(ag) in [TYPE_INT, TYPE_FLOAT] and AGENTS_FALLBACK.has(int(ag)):
			out[OPT_AGENTS] = int(ag)
		var hcp := _clean_team_hcp(o.get(OPT_TEAM_HCP))
		if not hcp.is_empty():
			out[OPT_TEAM_HCP] = hcp
		return out
	if not TIME_LIMITS.has(t):
		t = 0
	var coop := {"time_limit": t, "gear": GEAR_OWN if str(o.get("gear", GEAR_EQUAL)) == GEAR_OWN else GEAR_EQUAL}
	var pc := str(o.get("police_checks", ""))
	if free_map and (pc == Modes.POLICE_RANDOM or pc == Modes.POLICE_ON_CAUSE):
		coop["police_checks"] = pc
	return coop


## E4a (2026-11-23): HANDICAP je Team aus Lobbydaten – {"1".."4": 1|2|4} (Schlüssel als Text, auch ganze Zahl angenommen; 0 fällt weg)
static func _clean_team_hcp(v: Variant) -> Dictionary:
	var out := {}
	if not (v is Dictionary) or (v as Dictionary).size() > MAX_PLAYERS:
		return out
	for k: Variant in (v as Dictionary).keys():
		var key := str(int(k)) if typeof(k) in [TYPE_INT, TYPE_FLOAT] else str(k)
		if not key.is_valid_int() or int(key) < 1 or int(key) > MAX_PLAYERS:
			continue
		var n: Variant = (v as Dictionary)[k]
		if typeof(n) in [TYPE_INT, TYPE_FLOAT] and int(n) > 0 and HCP_AGENTS_FALLBACK.has(int(n)):
			out[str(int(key))] = int(n)
	return out


## EIN REGELWERK (E-R) (2026-11-23): Ist die gewählte Karte eine freie Karte (FREE ROAM; keine Mission, keine Versus-Karte)? Wie
## start_game: ohne Karte gilt FREE ROAM.
func _free_map() -> bool:
	var k := str(map.get("kind", ""))
	return k != KIND_MISSION and k != KIND_MP


## Karteneintrag über net_maps.gd (per load); {} = fehlt/kaputt
func _map_entry(path: String) -> Dictionary:
	if _maps_script == null and ResourceLoader.exists(NET_MAPS_PATH):
		var s: Variant = load(NET_MAPS_PATH)
		if s is Script:
			_maps_script = s
	if _maps_script == null:
		return {}
	var e: Variant = _maps_script.call("entry_for", path)
	return e if e is Dictionary else {}


## FREE ROAM, falls net_maps.gd fehlt (Sicherheitsnetz – die Lobby bleibt bedienbar)
func _free_fallback() -> Dictionary:
	return {"key": MISSION_KEY, "path": MissionData.FREE_ROAM_PATH, "kind": KIND_FREE, "title": "FREE ROAM", "size": "",
			"faction": "", "campaign": "", "order": 0, "desc": "", "sum": mission_sum(), "modes": [MODE_COOP, MODE_VERSUS],
			# PARTEIEN + GEFUEHL (E2) (2026-11-23): Felder wie net_maps (3.4) – FREE ROAM als OPEN CITY, zwei Seiten
			"sides": 2, "ffa": false, "supports": ["1v1", "2v2", "1v2", "1v3"], "players_max": MAX_PLAYERS, "city": "full"}


func _map_modes() -> Array:
	var m: Variant = map.get("modes", [MODE_COOP])
	return m if m is Array else [MODE_COOP]


## Kartenvorgabe der Ausrüstung: je Platz die Liste der Mission (squad[i].weapons, roh; leer = alles wie im freien Spiel)
static func _map_loadout(mission: Dictionary) -> Array:
	var loadout: Array = []
	var slots: Variant = mission.get("squad", [])
	for i in 4:
		var weapons: Array = []
		if slots is Array and i < (slots as Array).size() and (slots as Array)[i] is Dictionary:
			var w: Variant = ((slots as Array)[i] as Dictionary).get("weapons", [])
			if w is Array:
				for id in w:
					weapons.append(str(id))
		loadout.append(weapons)
	return loadout


## Ausrüstungslisten prüfen: genau 4 Arrays, je ≤ GEAR_MAX Texte (bekannte Waffen-Kennungen oder Marken charges:<id>:<n>);
## unbekannte Kennungen fallen weg. [] = ungültig.
static func _clean_gear(lists: Variant) -> Array:
	if not (lists is Array) or (lists as Array).size() != 4:
		return []
	var out: Array = []
	for l in (lists as Array):
		if not (l is Array) or (l as Array).size() > GEAR_MAX:
			return []
		var ids: Array = []
		for v in (l as Array):
			if typeof(v) != TYPE_STRING and typeof(v) != TYPE_STRING_NAME:
				return []
			var s := str(v)
			if s.length() > GEAR_ID_MAX:
				return []
			if (s.begins_with(CHARGES_TAG) or Weapons.has(s)) and not ids.has(s):
				ids.append(s)
		out.append(ids)
	return out


## Mods eines Platzes aus einer Wallet ({Teil: Stufe}; {} = keine, wie Profiles.agent_mods)
static func _mods_of(w: Variant, slot: int) -> Dictionary:
	if not (w is Dictionary):
		return {}
	var out := {}
	var any := false
	for part: String in Shop.PARTS:
		var level := clampi(Profiles.mod_level(w as Dictionary, slot, part), 0, 3)
		out[part] = level
		any = any or level > 0
	return out if any else {}


## Haltung eines Platzes aus einer Wallet (-1..+1, 0 = Mitte; wie Profiles.agent_stance)
static func _stance_of(w: Variant, slot: int) -> float:
	if not (w is Dictionary):
		return 0.0
	var agents: Variant = (w as Dictionary).get("agents")
	if not (agents is Array) or slot < 0 or slot >= (agents as Array).size() or not ((agents as Array)[slot] is Dictionary):
		return 0.0
	var v: Variant = ((agents as Array)[slot] as Dictionary).get("stance", 0.0)
	if typeof(v) == TYPE_FLOAT or typeof(v) == TYPE_INT:
		var f := float(v)
		return clampf(f, -1.0, 1.0) if is_finite(f) else 0.0
	return 0.0


## Wallet prüfen: Dict ohne Objekte, Tiefe ≤ WALLET_DEPTH, ≤ WALLET_MAX_BYTES
static func _wallet_ok(w: Variant) -> bool:
	if not (w is Dictionary) or not _plain(w, WALLET_DEPTH):
		return false
	return var_to_bytes(w).size() <= WALLET_MAX_BYTES


## Größe einer Partie-Nachricht in Bytes; -1 = ungültig (kein Text in d.k, Objekte, zu tief, zu groß)
static func _match_size(d: Dictionary) -> int:
	if typeof(d.get("k")) != TYPE_STRING or not _plain(d, MATCH_DEPTH):
		return -1
	var n := var_to_bytes(d).size()
	return n if n <= MATCH_MAX_BYTES else -1


## Nur einfache Werte (keine Objekte, Callables, Signale, RIDs), Verschachtelung ≤ left Ebenen (Dict und Array je eine)
static func _plain(v: Variant, left: int) -> bool:
	match typeof(v):
		TYPE_OBJECT, TYPE_CALLABLE, TYPE_SIGNAL, TYPE_RID:
			return false
		TYPE_DICTIONARY:
			if left <= 0:
				return false
			var dd: Dictionary = v
			for k in dd.keys():
				if not _plain(k, left - 1) or not _plain(dd[k], left - 1):
					return false
			return true
		TYPE_ARRAY:
			if left <= 0:
				return false
			for x in (v as Array):
				if not _plain(x, left - 1):
					return false
			return true
	return true


## IN_GAME oder RESULTS (Partie läuft bzw. Endschirm)
func _in_match() -> bool:
	return state == ST_IN_GAME or state == ST_RESULTS


## Mitspieler: gepufferte Partie-Nachrichten in Reihenfolge zustellen (hört mitten drin die Partie auf: Rest verwerfen)
func _flush_match_q() -> void:
	var q := _match_q
	_match_q = []
	for d in q:
		if not _in_match():
			break
		match_message.emit(d)


## Beide Rollen: Partie → Lobby (return_to_lobby / _rpc_to_lobby). Gegangene fallen aus der Liste (Host), READY aus,
## START/Schranke/Replikator/Warteschlange geleert, Abgriff und Vorwärts-Modus aus, lange Zeitgrenzen bis lobby_shown.
## Karte, Optionen, Ausrüstung, Wallets, Spielernummern und Peers bleiben.
func _back_to_lobby_state() -> void:
	_untap()
	start = {}
	resolved = false
	resolved_ok = false
	match_id = 0
	_world_ready.clear()
	_barrier_deadline = 0
	_remote.clear()
	_aim_in.clear()
	_aim_last = null
	_replicator = null
	_repl_buf.clear()
	_match_q.clear()
	_go_frames = 0
	_main_ref = null
	next_ready = []   # PARTEIEN + GEFUEHL (E2) (2026-11-23)
	_sides_out.clear()   # E4a (2026-11-23): Chat der Ausgeschiedenen gilt nur in der Partie
	if is_host:
		for i in range(players.size() - 1, -1, -1):
			if bool((players[i] as Dictionary).get("left", false)):
				var gone := int((players[i] as Dictionary).get("player", 0))
				_gear.erase(gone)
				wallets.erase(gone)
				players.remove_at(i)
		# PARTEIEN + GEFUEHL (E2): Gegangene sind weg – ihr Platz gilt wieder als OPEN (gespeicherte Art), das Team bleibt; lokal
		# bleibt der Host READY, CPU-Einträge baut _refresh_seats neu (immer READY)
		for e in players:
			if not (e as Dictionary).has("bot"):
				e["ready"] = local and int(e.get("player", 0)) == local_player
		_refresh_seats()
	_returning = true
	_normal_at = 0
	_set_timeouts(TIMEOUT_LONG)
	_next_ping = Time.get_ticks_msec() + LOBBY_PING_MS
	_set_state(ST_LOBBY)


## PARTEIEN + GEFUEHL (E2) (2026-11-23): Einträge ohne Peer (CPU, ping −2) überspringen – keine rote „NO SIGNAL“-Zeile
func _refresh_pings() -> void:
	for e in players:
		var p := int(e["player"])
		if p == 1:
			e["ping"] = 0
			continue
		var pid := _peer_of_player(p)
		if pid == 0:
			continue
		e["ping"] = _rtt(pid)


## RTT in ms zu einem Peer (ENet-Statistik); -1 = unbekannt/weg
func _rtt(peer_id: int) -> int:
	if _peer == null or peer_id == 0 or not multiplayer.get_peers().has(peer_id):
		return -1
	var pp := _peer.get_peer(peer_id)
	if pp == null:
		return -1
	return int(pp.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME))


func _peer_of_player(player: int) -> int:
	for pid in _peer_to_player.keys():
		if int(_peer_to_player[pid]) == player:
			return int(pid)
	return 0


## Spielernummer des Absenders (nur Host, nur Begrüßte); 0 = unbekannt
func _sender_player() -> int:
	if not is_host or _peer == null:
		return 0
	var sender := multiplayer.get_remote_sender_id()
	var p := int(_peer_to_player.get(sender, 0))
	if p == 0:
		_drop("Nachricht von unbekanntem Peer %d" % sender)
	return p


func _drop(why: String) -> void:
	var now := Time.get_ticks_msec()
	if now - _drop_log_ms >= 1000:
		_drop_log_ms = now
		print("[NET] verworfen: %s" % why)


## PARTEIEN + GEFUEHL (E2) (2026-11-23): Menschen (Einträge ohne "bot"), die nicht gegangen sind – ersetzt _active_count (die
## Liste enthält jetzt auch CPU-Plätze)
func _human_count() -> int:
	var n := 0
	for e in players:
		if not bool(e.get("left", false)) and not (e as Dictionary).has("bot"):
			n += 1
	return n


func _is_left(player: int) -> bool:
	var e := player_entry(player)
	return not e.is_empty() and bool(e.get("left", false))


## Host: Ablehnung schicken; nach REJECT_KICK_MS selbst trennen, falls der Client nicht vorher schließt
func _reject(peer_id: int, code: String, text: String) -> void:
	print("[NET] reject %s (peer %d)" % [code, peer_id])
	rpc_id(peer_id, "_h2_reject", code, text)
	_kick_at[peer_id] = Time.get_ticks_msec() + REJECT_KICK_MS


## Host: HELLO-Frist und Abgelehnte
func _check_pending(now: int) -> void:
	for pid in _pending.keys():
		if now - int(_pending[pid]) >= HELLO_TIMEOUT_MS:
			_pending.erase(pid)
			print("[NET] no hello from peer %d – disconnect" % int(pid))
			_disconnect(int(pid))
	for pid in _kick_at.keys():
		if now >= int(_kick_at[pid]):
			_kick_at.erase(pid)
			_disconnect(int(pid))


func _disconnect(peer_id: int) -> void:
	if _peer != null and multiplayer.get_peers().has(peer_id):
		multiplayer.disconnect_peer(peer_id)


## Host: ein begrüßter Mitspieler ist weg. LOBBY: Eintrag weg; STARTING/IN_GAME/RESULTS: als left markiert, der Trupp bleibt.
## IN_GAME: sein Abzug wird gelöst (CANCEL_TRIGGER + FIRE_RELEASE) – sonst feuerte sein Trupp ewig weiter.
func _player_gone(peer_id: int, reason: String) -> void:
	if not _peer_to_player.has(peer_id):
		return
	var player := int(_peer_to_player[peer_id])
	_peer_to_player.erase(peer_id)
	# Versus 0.9 (E1) (2026-11-22), A7: im Versus nach GO ist Gehen Aufgeben (FORFEIT entscheidet MatchVersus über player_left);
	# jeder Abgang bricht eine Serie ab (vor player_left – MatchVersus wertet danach nichts mehr in die Serie).
	# PARTEIEN + GEFUEHL (E2) (2026-11-23): FORFEIT-Zeile nur, wenn sein Team keinen anderen nicht gegangenen Platz hat (Mensch oder
	# CPU) – sonst bleibt sein Trupp stehen und die Zeile heißt „PLAYER n LEFT“ (2.12)
	var forfeit := mode == MODE_VERSUS and state == ST_IN_GAME
	# MP-PRÜFUNG (2026-11-30): gleiche Regel wie MatchVersus._on_player_left – ab 3 Seiten übernimmt der Computer immer (auch einen
	# allein gespielten Trupp), also kein FORFEIT, sondern die normale LEFT-Zeile
	if forfeit and int(start.get("sides", 0)) >= 3:
		forfeit = false
	if forfeit:
		var team := team_of_player(player)
		for e in players:
			var q := int(e.get("player", 0))
			if q != player and int(e.get("team", 0)) == team and not bool(e.get("left", false)):
				forfeit = false
				break
	abort_series()
	if state == ST_LOBBY:
		for i in range(players.size() - 1, -1, -1):
			if int(players[i]["player"]) == player:
				players.remove_at(i)
		_gear.erase(player)       # Multiplayer Stufe 4
		wallets.erase(player)
	else:
		var e := player_entry(player)
		if not e.is_empty():
			e["left"] = true
			e["ready"] = false
			e["ping"] = -1
	print("[NET] left P%d (%s)" % [player, reason])
	if state == ST_IN_GAME or state == ST_RESULTS:   # MP-PRÜFUNG (2026-11-30): auch hinter dem Endschirm läuft die Welt weiter
		Commands.execute(Command.make(player, Command.CANCEL_TRIGGER))
		Commands.execute(Command.make(player, Command.FIRE_RELEASE))
		var r := _replicator_node()
		if r != null and r.has_method("on_player_left"):
			r.call("on_player_left", player)   # Multiplayer Stufe 2: Sicht und Merklisten weg
	# Chat + Cheats (2026-11-22): Takt des Gegangenen vergessen, Systemzeile für alle Verbliebenen. Versus 0.9 (E1): nach GO
	# „PLAYER n LEFT – FORFEIT“ (A7)
	_chat_times.erase(player)
	_chat_slow_at.erase(player)   # MP-PRÜFUNG (2026-11-30): Taktgrenzen des Gegangenen vergessen
	_wallet_late.erase(player)
	for kind: String in ["cmd", "need", "wallet"]:
		_buckets.erase("%s:%d" % [kind, player])
	var line := (TXT_LEFT_FORFEIT if forfeit else TXT_LEFT) % player
	_chat_system(line)
	notice.emit(line)
	player_left.emit(player, reason)
	_lobby_update()
	if state == ST_STARTING:
		_check_barrier()


## Beide Rollen bei START: lange Zeitgrenzen, STARTING, start_received. Multiplayer Stufe 4: match_id/options aus START;
## KEINE Sperrliste mehr (SELL/UPGRADE im Mehrspieler frei – die Wirtschaft bucht beim Besitzer, Vertrag 6). Versus 0.9 (E1)
## (2026-11-22), A14: der Mitspieler übernimmt series. EIN REGELWERK (E-R) (2026-11-23): die Sperre SELL/UPGRADE/HQ/JOB setzt main
## in jedem Spiel aus Modes.deny_verbs (beide Rollen) – hier nicht mehr; police_checks bleibt nur auf einer freien Karte (START kind)
func _on_start(s: Dictionary) -> void:
	start = s
	mode = _sanitize_mode(s.get("mode", mode))
	match_id = int(s["match_id"]) if typeof(s.get("match_id")) == TYPE_INT else 0
	var o: Variant = s.get("options")
	if o is Dictionary:
		var chosen := options.duplicate(true)   # E4a (2026-11-23): Lobby-Wahl des Hosts (START trägt die WIRKSAMEN Werte)
		options = _clean_options(o, mode == MODE_VERSUS, str(s.get("kind", KIND_FREE)) == KIND_FREE)
		if is_host and mode == MODE_VERSUS:
			# E4a: CITY (Wahl statt Seitenregel), AGENTS (Vorgabe bleibt Vorgabe) und HANDICAP je Team bleiben, wie der Host sie gewählt hat –
			# zurück in der Lobby (REMATCH, CHANGE SETUP) steht dieselbe Wahl
			for key: String in [OPT_CITY, OPT_AGENTS, OPT_TEAM_HCP]:
				if chosen.has(key):
					options[key] = chosen[key]
				else:
					options.erase(key)
	_sides_out.clear()   # E4a (2026-11-23): neue Partie – niemand ist ausgeschieden
	if mode == MODE_VERSUS and not is_host:
		series = _clean_series(s.get("series"))
	next_ready = []   # PARTEIEN + GEFUEHL (E2) (2026-11-23): READY FOR NEXT leert sich bei START (beide Rollen)
	_takeover.clear()   # VS PC 1.0 (E3) (2026-11-23): Übernahmen gelten nur für die Partie, in der sie geschahen
	rounds += 1
	resolved = false
	resolved_ok = false
	_world_ready.clear()
	_barrier_deadline = 0
	_returning = false
	_normal_at = 0
	_match_q.clear()
	_go_frames = 0
	_set_timeouts(TIMEOUT_LONG)
	_set_state(ST_STARTING)
	print("[NET] start seed %d mode %s kind %s map %s match %d players %d %d" % [int(s.get("life_seed", 0)), mode,
			str(s.get("kind", KIND_FREE)), str(s.get("mission_key", "")), match_id, (s.get("players", []) as Array).size(),
			_unix_ms()])
	start_received.emit()


## Host: Sind alle nicht gegangenen Spieler bereit (er selbst eingeschlossen)? Dann GO an alle und im selben Aufruf selbst.
func _check_barrier() -> void:
	if not is_host or state != ST_STARTING or resolved or not _world_ready.has(local_player):
		return
	for e in start.get("players", []):
		var p := int(e.get("player", 0))
		if (e as Dictionary).has("bot"):
			continue   # PARTEIEN + GEFUEHL (E2) (2026-11-23): CPU-Plätze sind sofort bereit (lokal → GO sofort)
		if not _is_left(p) and not _world_ready.has(p):
			return
	for pid in _peer_to_player.keys():
		rpc_id(int(pid), "_rpc_go")
	_on_go()


## Host: Schranke abgelaufen – wer fehlt, wird getrennt (gilt als left), dann GO für den Rest
func _barrier_timeout() -> void:
	_barrier_deadline = 0
	print("[NET] barrier timeout")
	for pid in _peer_to_player.keys():
		var p := int(_peer_to_player[pid])
		if not _world_ready.has(p):
			_disconnect(int(pid))
			_player_gone(int(pid), "timeout")
	_check_barrier()


## GO auf jeder Rolle: IN_GAME, normale Zeitgrenzen; Client: Abgriff + Vorwärts-Modus + AIM-Sender an
func _on_go() -> void:
	resolved = true
	resolved_ok = true
	_barrier_deadline = 0
	_go_frames = 0
	_set_timeouts(TIMEOUT_NORMAL)
	_set_state(ST_IN_GAME)
	if not is_host:
		Commands.set_tap(self)
		_set_forward(true)   # Multiplayer Stufe 2: Befehle nur noch vorwärts (Handler beim Host)
		_aim_next = 0
		_aim_last = null
		_aim_last_ms = 0
	print("[NET] GO %d" % _unix_ms())
	start_resolved.emit(true, "")


## ENet-Zeitgrenzen für alle Peers (Host: jeder Mitspieler, Client: der Host)
func _set_timeouts(t: Array) -> void:
	if _peer == null:
		return
	var ids: Array = _peer_to_player.keys() if is_host else [1]
	var connected := multiplayer.get_peers()
	for pid in ids:
		if not connected.has(int(pid)):
			continue
		var pp := _peer.get_peer(int(pid))
		if pp != null:
			pp.set_timeout(int(t[0]), int(t[1]), int(t[2]))


## Client: Eingabe-Block des eigenen Zielzustands an den Host – bei Änderung, sonst spätestens alle AIM_KEEPALIVE_MS
func _send_aim(now: int) -> void:
	var pa = Squads.aim_of(local_player)
	if pa == null:
		return
	var d := NetCodec.encode_aim(pa, _interiors())
	if _aim_last != null and d == _aim_last and now - _aim_last_ms < AIM_KEEPALIVE_MS:
		return
	_aim_last = d
	_aim_last_ms = now
	rpc_id(1, "_rpc_aim", d)


func _main() -> Node:
	if _main_ref == null:
		return null
	var m: Variant = _main_ref.get_ref()
	return m if m != null and is_instance_valid(m) else null


func _interiors() -> Object:
	var m := _main()
	if m == null:
		return null
	var i: Variant = m.get("interiors")
	return i if i is Object and is_instance_valid(i) else null


# ==============================================================================
#  PARTEIEN + GEFUEHL (E2) (2026-11-23): PLÄTZE INTERN (Vertrag scratchpad e2/VERTRAG.md 2.1–2.7, 2.12, 2.13)
#  Mensch/CPU unterscheidet hier nur die Lobby-Bedienung (wer bereit ist, wer beitreten kann, wie die Zeilen heißen) – die Regeln
#  der Partie (Agenten je Team, Basen, Serie) rechnen nach Platznummer und Team.
# ==============================================================================

## Host-Wächter, die auch in der lokalen Sitzung (VS PC) laufen müssen: verbunden ODER lokal
func _linked() -> bool:
	return _peer != null or local


## mp_layer.gd (einmal per load) oder null – nur in Versus-Zweigen (A22)
func _layer() -> Script:
	if _layer_script == null:
		_layer_script = _versus_script(MP_LAYER_PATH)
	return _layer_script


## Stufen der CPU (MpTuning.LEVELS; fehlt mp_tuning.gd: der Spiegel LEVELS_FALLBACK)
func _levels() -> Array:
	var got: Variant = _tconst("LEVELS")
	return got if got is Array and not (got as Array).is_empty() else LEVELS_FALLBACK


## Ganzzahlige Stellschraube aus mp_tuning.gd oder fallback
func _tint(key: String, fallback: int) -> int:
	var v: Variant = _tconst(key)
	return int(v) if (v is int or v is float) else fallback


## Zahl aus der Stellschraube oder fallback
func _tfloat(key: String, fallback: float) -> float:
	var v: Variant = _tconst(key)
	return float(v) if (v is int or v is float) else fallback


## Ganze Zahl aus dem Karteneintrag (sides, players_max) oder fallback
func _map_int(key: String, fallback: int) -> int:
	var v: Variant = map.get(key)
	return int(v) if (v is int or v is float) else fallback


## E4a (2026-11-23): dazu "health" (HANDICAP je Platz in %, 100 = keins – für Menschen- und CPU-Plätze gleich)
static func _seat_blank(kind: String, team: int) -> Dictionary:
	return {"kind": kind, "team": team, "level": "", "style": "", "faction": "", "name": "", "health": HCP_HEALTH_NONE}


## Vorgabe der Plätze für den Modus (2.1): COOP alle offen, Team 1. VERSUS = heutiges 1v1: P1 A, P2 offen B, P3/P4 offen, wenn
## dort ein Mensch sitzt, sonst geschlossen (3 → A, 4 → B). Ein Menschenplatz ist immer „offen“ gespeichert.
func _seats_for_mode() -> Dictionary:
	var out := {}
	for s in range(1, MAX_PLAYERS + 1):
		if mode != MODE_VERSUS:
			out[s] = _seat_blank(SEAT_OPEN, 1)
		elif s <= 2:
			out[s] = _seat_blank(SEAT_OPEN, s)
		else:
			out[s] = _seat_blank(SEAT_OPEN if _human_at(s) else SEAT_CLOSED, 1 if s == 3 else 2)
	return out


## Vorgabe der lokalen Sitzung (VS PC): 1 Mensch A, 2 CPU EASY B, 3/4 geschlossen (A/B)
func _seats_local() -> Dictionary:
	var out := {1: _seat_blank(SEAT_OPEN, 1), 2: _seat_blank(SEAT_CLOSED, 2), 3: _seat_blank(SEAT_CLOSED, 1),
			4: _seat_blank(SEAT_CLOSED, 2)}
	_make_cpu(out[2], 2, "easy")
	return out


# ==============================================================================
#  ONSLAUGHT (2026-11-24): WELLENMODUS IN DER LOBBY (Vertrag scratchpad onslaught/VERTRAG.md 8, S5, 11) – nur Lobby-Bedienung: welche
#  Karte, welche Plätze, wann startbar. Die Regeln des Laufs (Wellen, Kisten, Wertung) stehen in match_onslaught.gd/onslaught_plan.gd.
# ==============================================================================

## Ist die gewählte Karte eine Onslaught-Karte (Eintrag "rule": "onslaught")? Beide Rollen (der Mitspieler aus der Lobby des Hosts)
func onslaught_map() -> bool:
	return _is_ons_entry(map)


static func _is_ons_entry(e: Dictionary) -> bool:
	return str(e.get("rule", "")) == ONS_RULE


## Eintrag der Vorgabe-Karte des Wellenmodus (NetMaps.onslaught_default, frisch über entry_for gelesen) oder {} – für den Menü-Chip PLAY
## ONSLAUGHT (host_local + set_map) und apply_setup, wenn die gemerkte Karte fehlt
func onslaught_entry() -> Dictionary:
	if _maps_script == null:
		_map_entry("")   # lädt net_maps.gd (entry_for("") gibt sofort {})
	if _maps_script == null or not _has_method(_maps_script, "onslaught_default"):
		return {}
	var e: Variant = _maps_script.call("onslaught_default")
	if not (e is Dictionary) or (e as Dictionary).is_empty():
		return {}
	return _map_entry(str((e as Dictionary).get("path", "")))


## Platzvorgabe nach Karte und Modus: Onslaught-Karte → _seats_onslaught; lokal sonst VS PC (1 Mensch A · CPU EASY B); online wie bisher
func _seats_default() -> Dictionary:
	if onslaught_map():
		return _seats_onslaught()
	if local:
		return _seats_local()
	return _seats_for_mode()


## Plätze im Wellenmodus: alle Team 1; Platz 1 und jeder Platz mit einem Menschen offen; lokal sonst geschlossen (solo), online offen bis
## players_max der Karte, darüber geschlossen. Nie CPU (E11).
func _seats_onslaught() -> Dictionary:
	var most := clampi(_map_int("players_max", MAX_PLAYERS), 1, MAX_PLAYERS)
	var out := {}
	for s in range(1, MAX_PLAYERS + 1):
		var open := s == 1 or _human_at(s) or (not local and s <= most)
		out[s] = _seat_blank(SEAT_OPEN if open else SEAT_CLOSED, 1)
	return out


## Startregel des Wellenmodus: ein Mensch genügt (solo); mehr Menschen als die Karte Trupps hält → Grund; sonst MAP OK und READY wie im Koop
func _ons_problem() -> String:
	var humans := _human_count()
	if humans < 1:
		return TXT_WAIT_SECOND
	var most := _map_int("players_max", MAX_PLAYERS)
	if humans > most:
		return TXT_SQUADS_MAX % [str(map.get("title", "THIS MAP")), most]
	return _human_problem()


## VS-PC-Aufstellung vor einer lokalen ONSLAUGHT-Partie: beide liegen im Fach "vspc" von Profiles.last_match (Profiles.LAST_KINDS kennt
## kein eigenes) – die Kachel VS PC des Hauptmenüs stellt "vspc_prev" wieder her. {} = keine.
static func _vspc_prev() -> Dictionary:
	var old: Variant = Profiles.last_match().get("vspc")
	if not (old is Dictionary):
		return {}
	var d: Dictionary = old
	if str(d.get("rule", "")) == ONS_RULE:
		var prev: Variant = d.get("vspc_prev")
		return (prev as Dictionary).duplicate(true) if prev is Dictionary else {}
	var out := d.duplicate(true)
	out.erase("at")
	return out


## Sitzt auf dem Platz ein Mensch (Eintrag ohne "bot", auch gegangen bis zur Rückkehr in die Lobby)?
func _human_at(seat: int) -> bool:
	for e in players:
		if int(e.get("player", 0)) == seat and not (e as Dictionary).has("bot"):
			return true
	return false


## Team eines Platzes aus der Platzbelegung (1..4); ohne Eintrag COOP 1, sonst die Platznummer
func _cfg_team(seat: int) -> int:
	var cfg: Variant = _seat_cfg.get(seat)
	if cfg is Dictionary:
		return clampi(int((cfg as Dictionary).get("team", 1)), 1, MAX_PLAYERS)
	return 1 if mode == MODE_COOP else clampi(seat, 1, MAX_PLAYERS)


## CPU-Felder eines Platzes: Stufe (gegeben, sonst die bisherige, sonst EASY), Stil AUTO, Fraktion (Vorgabe reihum nach Platz:
## 2 EUROCORP, 3 CHURCH, 4 UNGUIDED – doppelt erlaubt), Name "CPU " + Hex-Kennung aus der Sitzungssaat (keine Zufallszahl)
func _make_cpu(cfg: Dictionary, seat: int, level: String) -> void:
	var levels := _levels()
	var keep := str(cfg.get("level", "")) if str(cfg.get("kind", "")) == SEAT_CPU else ""
	var lv := level
	if not levels.has(lv):
		lv = keep if levels.has(keep) else str(levels[0])
	cfg["kind"] = SEAT_CPU
	cfg["level"] = lv
	cfg["style"] = STYLE_AUTO
	if str(cfg.get("faction", "")) == "":
		cfg["faction"] = str(PlayerFaction.KEYS[(maxi(seat, 2) - 2) % PlayerFaction.KEYS.size()])
	cfg["name"] = "CPU " + Names.person_id(_session_seed + seat)


## Gespeicherte Art eines Platzes setzen (roh, ohne Lobby-Update)
func _set_kind(seat: int, kind: String, level: String) -> void:
	var cfg: Dictionary = _seat_cfg[seat]
	if kind == SEAT_CPU:
		_make_cpu(cfg, seat, level)
		return
	cfg["kind"] = kind
	cfg["level"] = ""
	cfg["style"] = ""
	cfg["faction"] = ""
	cfg["name"] = ""
	cfg["health"] = HCP_HEALTH_NONE   # E4a (2026-11-23): ein geschlossener/offener Platz trägt kein HANDICAP


## cycle_seat/set_seat: Art setzen; echte Art-/Teamänderung → _seats_changed; jede Änderung → _lobby_update
func _apply_seat(seat: int, kind: String, level: String) -> void:
	var before := _seat_shape()
	var snap: Dictionary = (_seat_cfg[seat] as Dictionary).duplicate()
	# E4a (2026-11-23), Vertrag e4 4: Kreisstelle IMPOSSIBLE+ = Stufe "impossible" + 125 %; weg davon (oder auf das schlichte IMPOSSIBLE
	# mit 125 %) → 100 % – so sind IMPOSSIBLE und IMPOSSIBLE+ im Kreis immer zwei Stellen
	var was_plus := _cfg_plus(_seat_cfg[seat] as Dictionary)
	var plus := kind == SEAT_CPU and level == _level_plus()
	_set_kind(seat, kind, _plus_level() if plus else level)
	var cfg: Dictionary = _seat_cfg[seat]
	if plus:
		cfg["health"] = _plus_health()
	elif was_plus or (kind == SEAT_CPU and _cfg_plus(cfg)):
		cfg["health"] = HCP_HEALTH_NONE
	if _seat_shape() != before:
		_seats_changed()
	if (_seat_cfg[seat] as Dictionary) != snap:
		_lobby_update()


## Schnellwahl: geschlossenen Platz mit CPU belegen (offene Plätze und Menschen bleiben)
func _preset_fill(seat: int, level: String) -> void:
	if seat < 2 or _human_at(seat):
		return
	if str((_seat_cfg[seat] as Dictionary).get("kind", "")) == SEAT_CLOSED:
		_set_kind(seat, SEAT_CPU, level)


func _preset_team(seat: int, team: int) -> void:
	(_seat_cfg[seat] as Dictionary)["team"] = clampi(team, 1, MAX_PLAYERS)


## Art und Team je Platz (Vergleich vor/nach einem Host-Aufruf)
func _seat_shape() -> Array:
	var out: Array = []
	for s in range(1, MAX_PLAYERS + 1):
		var cfg: Dictionary = _seat_cfg.get(s, {})
		out.append([SEAT_HUMAN if _human_at(s) else str(cfg.get("kind", "")), int(cfg.get("team", 1))])
	return out


## Eine Art oder ein Team hat sich wirklich geändert: Basendrehung von vorn, die Serie bricht ab (2.2, 2.10, 2.11)
func _seats_changed() -> void:
	_base_turn = 0
	abort_series()


## Host: abgeleitete Sicht seats und CPU-Einträge in players neu (2.1). Menschen: Einträge ohne "bot" (Team aus der Platzbelegung,
## "seat": "human"); CPU: aus _seat_cfg (kind cpu, kein Mensch auf dem Platz) – immer READY, MAP OK, ping −2, kein Peer.
## Aufgerufen von _lobby_update, _lobby_dict, _back_to_lobby_state, start_problem, build_start (über start_problem) und summary.
func _refresh_seats() -> void:
	if not is_host:
		return
	if _seat_cfg.size() < MAX_PLAYERS:
		_seat_cfg = _seats_for_mode()
	var kept: Array = []
	var humans := {}
	for e in players:
		var d: Dictionary = e
		if d.has("bot"):
			continue
		var p := int(d.get("player", 0))
		d["seat"] = SEAT_HUMAN
		d["team"] = 1 if mode == MODE_COOP else _cfg_team(p)
		humans[p] = d
		kept.append(d)
	var view: Array = []
	for s in range(1, MAX_PLAYERS + 1):
		if humans.has(s):
			var h: Dictionary = humans[s]
			view.append({"kind": SEAT_HUMAN, "team": int(h["team"]), "level": "", "style": "",
					"faction": str(h.get("faction", "")), "name": str(h.get("name", "")),
					"handicap": {"health": _cfg_health(s), "agents": 0}})   # E4a: Agenten setzt der Abgleich unten
			continue
		var cfg: Dictionary = _seat_cfg[s]
		var kind := str(cfg.get("kind", SEAT_OPEN))
		if kind == SEAT_CPU and mode != MODE_VERSUS:
			kind = SEAT_OPEN   # Sicherheitsnetz: COOP kennt keine CPU-Plätze
		var team := 1 if mode == MODE_COOP else _cfg_team(s)
		var cpu := kind == SEAT_CPU
		view.append({"kind": kind, "team": team, "level": str(cfg.get("level", "")) if cpu else "",
				"style": STYLE_AUTO if cpu else "", "faction": str(cfg.get("faction", "")) if cpu else "",
				"name": str(cfg.get("name", "")) if cpu else "",
				"handicap": {"health": _cfg_health(s) if cpu else HCP_HEALTH_NONE, "agents": 0}})
		if cpu:
			kept.append(_cpu_entry(s, cfg, team))
	kept.sort_custom(func(a, b): return int(a["player"]) < int(b["player"]))
	players = kept
	seats = view
	# E4a (2026-11-23), Vertrag e4 4 (Datenweg): HANDICAP je Platz in seats UND in den Lobbyeinträgen – Gesundheit aus _seat_cfg,
	# Zusatzagenten aus der Verteilung der Seite (_lineup); der Mitspieler übernimmt beides geprüft (_clean_seats/_clean_entry)
	var extra: Dictionary = _lineup().get("extra", {}) if mode == MODE_VERSUS else {}
	for i in seats.size():
		var hv: Dictionary = (seats[i] as Dictionary)["handicap"]
		hv["agents"] = int(extra.get(i + 1, 0))
	for e in players:
		var q := int((e as Dictionary).get("player", 0))
		if q >= 1 and q <= seats.size():
			(e as Dictionary)["handicap"] = ((seats[q - 1] as Dictionary)["handicap"] as Dictionary).duplicate()


## Lobby-Eintrag eines CPU-Platzes (2.1) – keine Wallet, kein Peer (remote_players zählt ihn nicht, Netzkosten 0)
func _cpu_entry(seat: int, cfg: Dictionary, team: int) -> Dictionary:
	var level := str(cfg.get("level", "easy"))
	return {"player": seat, "name": str(cfg.get("name", "")), "faction": PlayerFaction.sanitize(cfg.get("faction", PlayerFaction.DEFAULT)),
			"team": team, "ready": true, "ping": -2, "host": false, "left": false, "map_ok": true, "map_why": "", "gear_set": true,
			"seat": SEAT_CPU, "bot": {"level": level, "style": STYLE_AUTO}, "level": level, "style": STYLE_AUTO,
			"handicap": {"health": _cfg_health(seat), "agents": 0}}   # E4a (2026-11-23): Agenten setzt _refresh_seats danach


## Aufstellung aus seats (beide Rollen, nur VERSUS): belegte Plätze (Mensch/CPU) je Team aufsteigend, Agenten je Platz (2.4: EQUAL
## je Team TEAM_AGENTS, n Plätze → je 4 div n, der Rest +1 an die ersten Plätze nach Platznummer – Mensch oder CPU gleich (W7);
## FULL je Platz SQUAD_AGENTS), Stufe je Platz ("" = Mensch), Aufteilung (MpLayer.split_key)
func _lineup() -> Dictionary:
	var by_team := {}
	var team_of := {}
	var seat_level := {}
	var cpu := 0
	var humans := 0
	for i in seats.size():
		var st: Dictionary = seats[i]
		var kind := str(st.get("kind", ""))
		if kind != SEAT_HUMAN and kind != SEAT_CPU:
			continue
		var seat := i + 1
		var t := clampi(int(st.get("team", 1)), 1, MAX_PLAYERS)
		if not by_team.has(t):
			by_team[t] = []
		(by_team[t] as Array).append(seat)
		team_of[seat] = t
		if kind == SEAT_CPU:
			seat_level[seat] = str(st.get("level", "easy"))
			cpu += 1
		else:
			seat_level[seat] = ""
			humans += 1
	var teams: Array = by_team.keys()
	teams.sort()
	var full := str(options.get("team_size", TEAM_SIZE_EQUAL)) == TEAM_SIZE_FULL
	var per_team := _tint("TEAM_AGENTS", 4)
	if teams.size() >= 3:
		per_team = _ffa_agents(teams.size())   # E4a (2026-11-23), Vertrag e4 3.2: ab 3 Teams Agenten je TEAM nach AGENTS
	var per_squad := _tint("SQUAD_AGENTS", 4)
	var agents := {}
	var sizes: Array = []
	for t: Variant in teams:
		var list: Array = by_team[t]
		var n := list.size()
		sizes.append(n)
		for k in n:
			var a := per_squad if full else floori(float(per_team) / float(n)) + (1 if k < per_team % n else 0)
			a = clampi(a, 1, 4)
			agents[int(list[k])] = a
	# E4a (2026-11-23), Vertrag e4 4: HANDICAP AGENTS je SEITE (für jedes Team gleich, W7) – reihum nach Platznummer (niedrigste zuerst)
	# auf die Plätze des Teams, höchstens HANDICAP_SEAT_MAX Agenten je Platz; geht es nicht ganz auf, bekommt das Team nichts davon und
	# steht in hcp_fail (start_problem TXT_HCP_SLOTS). base = Agenten ohne HANDICAP (Auszahlungsfaktor n), extra = Zusatz je Platz (k).
	var base := agents.duplicate()
	var extra := {}
	var hcp_fail: Array = []
	var team_hcp := _team_hcp()
	var seat_max := _tint("HANDICAP_SEAT_MAX", SEAT_AGENTS_MAX)
	for t: Variant in teams:
		var want := int(team_hcp.get(str(int(t)), 0))
		if want <= 0:
			continue
		var add := {}
		var left := want
		var moved := true
		while left > 0 and moved:
			moved = false
			for seat: Variant in (by_team[t] as Array):
				var sn := int(seat)
				if left > 0 and int(agents[sn]) + int(add.get(sn, 0)) < seat_max:
					add[sn] = int(add.get(sn, 0)) + 1
					left -= 1
					moved = true
		if left > 0:
			hcp_fail.append(int(t))
			continue
		for sn: Variant in add.keys():
			extra[int(sn)] = int(add[sn])
			agents[int(sn)] = int(agents[sn]) + int(add[sn])
	var cpu_agents := 0
	for sn: Variant in agents.keys():
		if str(seat_level.get(int(sn), "")) != "":
			cpu_agents += int(agents[sn])
	return {"teams": teams, "by_team": by_team, "team_of": team_of, "seat_level": seat_level, "agents": agents, "full": full,
			"cpu": cpu, "humans": humans, "occupied": cpu + humans, "cpu_agents": cpu_agents, "sizes": sizes,
			"split": _split_key(sizes), "base": base, "extra": extra, "hcp_fail": hcp_fail,
			"team_agents": per_squad if full else per_team}


## MpLayer.split_key (Rückfall ohne mp_layer.gd: dieselbe Tabelle)
func _split_key(sizes: Array) -> String:
	var layer := _layer()
	if layer != null:
		return str(layer.call("split_key", sizes))
	var got: Array = []
	for v: Variant in sizes:
		if int(v) > 0:
			got.append(int(v))
	if got.size() <= 1:
		return "solo"
	got.sort()
	var table := {"1,1": "1v1", "2,2": "2v2", "1,2": "1v2", "1,3": "1v3", "1,1,1": "ffa3", "1,1,2": "1v1v2", "1,1,1,1": "ffa4"}
	var tag := ",".join(PackedStringArray(got.map(func(x): return str(x))))
	return str(table.get(tag, "custom"))


## Startregel 1 (COOP, wie bisher): mindestens zwei Menschen, dann Punkt 7
func _coop_problem() -> String:
	if _human_count() < 2:
		return TXT_WAIT_SECOND
	return _human_problem()


## Startregel 7: ein Mensch ohne MAP OK bzw. nicht READY (CPU sind immer bereit; lokal gilt der Host immer als READY)
func _human_problem() -> String:
	for e in players:
		if (e as Dictionary).has("bot") or bool(e.get("left", false)):
			continue
		if not bool(e.get("map_ok", false)):
			return TXT_WAIT_MAP % [int(e.get("player", 0)), _map_word(e)]
	for e in players:
		if (e as Dictionary).has("bot") or bool(e.get("left", false)):
			continue
		var p := int(e.get("player", 0))
		if local and p == local_player:
			continue
		if not bool(e.get("ready", false)):
			return TXT_WAIT_READY % p
	return ""


## Kartenzustand eines Eintrags wie die Lobby: CHECKING MAP (noch keine Antwort), MAP MISSING, MAP FILE DIFFERS
static func _map_word(e: Dictionary) -> String:
	var why := str(e.get("map_why", "")).strip_edges()
	if why == "":
		return "CHECKING MAP"
	if why.begins_with("MAP MISSING"):
		return "MAP MISSING"
	return "MAP FILE DIFFERS"


## Kopf der Aufstellung: "1 VS 3", "FREE FOR ALL", "ONE TEAM"
static func _split_head(line: Dictionary) -> String:
	var teams: Array = line["teams"]
	var by_team: Dictionary = line["by_team"]
	if teams.size() == 2:
		return "%d VS %d" % [(by_team[teams[0]] as Array).size(), (by_team[teams[1]] as Array).size()]
	if teams.size() >= 3:
		return "FREE FOR ALL"
	return "ONE TEAM" if teams.size() == 1 else ""


## Agenten der Plätze eines Teams: "4" bzw. "2 + 1 + 1"
static func _agents_join(list: Array, agents: Dictionary) -> String:
	var parts := PackedStringArray()
	for seat: Variant in list:
		parts.append(str(int(agents.get(int(seat), 0))))
	return " + ".join(parts)


## Agenten eines Teams zusammen
static func _team_total(list: Array, agents: Dictionary) -> int:
	var n := 0
	for seat: Variant in list:
		n += int(agents.get(int(seat), 0))
	return n


## split_line (2.7): "1 VS 1" · "2 VS 2 · 2 AGENTS EACH" · "1 VS 3 · 4 AGAINST 2 + 1 + 1" · "FREE FOR ALL · 3 SIDES · 4 AGENTS EACH"
static func _split_line(line: Dictionary) -> String:
	var teams: Array = line["teams"]
	var by_team: Dictionary = line["by_team"]
	var agents: Dictionary = line["agents"]
	if teams.size() == 2:
		var a: Array = by_team[teams[0]]
		var b: Array = by_team[teams[1]]
		if a.size() == 1 and b.size() == 1:
			return "1 VS 1"
		var head := "%d VS %d" % [a.size(), b.size()]
		if a.size() == b.size():
			return "%s · %d AGENTS EACH" % [head, int(agents.get(int(a[0]), 0))]
		return "%s · %s AGAINST %s" % [head, _agents_join(a, agents), _agents_join(b, agents)]
	if teams.size() >= 3:
		var totals := PackedStringArray()
		var same := true
		var first := -1
		for t: Variant in teams:
			var n := _team_total(by_team[t], agents)
			totals.append(str(n))
			if first < 0:
				first = n
			elif n != first:
				same = false
		if same:
			return "FREE FOR ALL · %d SIDES · %d AGENTS EACH" % [teams.size(), first]
		return "FREE FOR ALL · %d SIDES · %s AGENTS" % [teams.size(), " / ".join(totals)]
	return ""


## E4a (2026-11-23), Vertrag e4 7.6: dazu handicap_line, city_line, factions_line, pay_line (Texte, "" = keine Zeile) und city (wirksam)
static func _empty_summary() -> Dictionary:
	return {"split": "", "sides": 0, "map_sides": 0, "ffa": false, "line": "", "forces": "",
			"perf": {"grade": "", "ms": 0.0, "line": "", "hint": ""}, "supports": "", "warn": "", "ranked": false, "agents": {},
			"split_line": "", "handicap_line": "", "city_line": "", "factions_line": "", "pay_line": "", "city": ""}


## Host: Zusammenfassung rechnen (2.7). COOP: nur Kartenzeile (die Koop-Lobby zeigt keine Aufstellung; lädt kein mp-Skript).
func _build_summary() -> Dictionary:
	var out := _empty_summary()
	var map_sides := _map_int("sides", 2)
	out["map_sides"] = map_sides
	var words := PackedStringArray()
	var sup: Variant = map.get("supports", [])
	if sup is Array:
		for k: Variant in (sup as Array):
			words.append(str(k).to_upper())
	out["supports"] = ("%d SIDES · MAP SUPPORTS: %s" % [map_sides, " · ".join(words)]) if not words.is_empty() \
			else "%d SIDES" % map_sides
	if mode != MODE_VERSUS:
		out["split"] = MODE_COOP
		return out
	var tuning := _tuning()
	if tuning == null:
		return out
	var line := _lineup()
	var teams: Array = line["teams"]
	var by_team: Dictionary = line["by_team"]
	var agents: Dictionary = line["agents"]
	var levels_seat: Dictionary = line["seat_level"]
	var split := str(line["split"])
	out["split"] = split
	out["sides"] = teams.size()
	out["ffa"] = teams.size() >= 3
	out["agents"] = agents.duplicate()
	out["split_line"] = _split_line(line)
	# Zeile: "1 VS 3 · TEAM A: P1 (4 AGENTS) · TEAM B: CPU 7C21 HARD + CPU 4E10 MEDIUM + CPU 9B02 EASY (2+1+1)"
	var words_of: Variant = _tconst("LEVEL_WORDS")
	var level_words: Dictionary = words_of if words_of is Dictionary else {}
	var parts := PackedStringArray()
	for t: Variant in teams:
		var members := PackedStringArray()
		var counts := PackedStringArray()
		for seat: Variant in (by_team[t] as Array):
			var sn := int(seat)
			var lv := str(levels_seat.get(sn, ""))
			if lv == "":
				members.append("P%d" % sn)
			else:
				var nm := str((seats[sn - 1] as Dictionary).get("name", "CPU")) if sn - 1 < seats.size() else "CPU"
				var word := str(level_words.get(lv, lv.to_upper()))
				if _seat_plus(sn, line):
					word = _tstr("LEVEL_PLUS_WORD", "IMPOSSIBLE+")   # E4a (2026-11-23): Anzeigewort, keine Stufe
				members.append("%s %s" % [nm, word])
			counts.append(str(int(agents.get(sn, 0))))
		var letter := str(tuning.call("team_letter", int(t)))
		if members.size() == 1:
			var a := int(counts[0])
			parts.append("TEAM %s: %s (%d %s)" % [letter, members[0], a, "AGENT" if a == 1 else "AGENTS"])
		else:
			parts.append("TEAM %s: %s (%s)" % [letter, " + ".join(members), "+".join(counts)])
	var head := _split_head(line)
	out["line"] = (head + " · " + " · ".join(parts)) if not parts.is_empty() else head
	# FORCES (nur Anzeige): Stärke je Team = (Σ Agenten)² × (Σ Agenten_s × f_s / Σ Agenten_s); s = (max / Σ) × n / 2
	var force_v: Variant = _tconst("LEVEL_FORCE")
	var level_force: Dictionary = force_v if force_v is Dictionary else {}
	var human_force := _tfloat("HUMAN_FORCE", 1.0)
	var total := 0.0
	var best := -1.0
	var best_t := 0
	for t: Variant in teams:
		var n_agents := 0.0
		var weighted := 0.0
		for seat: Variant in (by_team[t] as Array):
			var a := float(agents.get(int(seat), 0))
			var lv := str(levels_seat.get(int(seat), ""))
			var f := human_force if lv == "" else float(level_force.get(lv, 1.0))
			f *= float(_seat_health(int(seat))) / float(HCP_HEALTH_NONE)   # E4a (2026-11-23): HANDICAP-Gesundheit rechnet mit (Anzeige)
			n_agents += a
			weighted += a * f
		var st := n_agents * n_agents * (weighted / n_agents if n_agents > 0.0 else 0.0)
		total += st
		if st > best:
			best = st
			best_t = int(t)
	if teams.size() >= 2 and total > 0.0:
		var share := best / total * float(teams.size()) / 2.0
		var letter := str(tuning.call("team_letter", best_t))
		if share <= _tfloat("FORCES_EVEN", 0.55):
			out["forces"] = "FORCES: EVEN"
		elif share <= _tfloat("FORCES_STRONG", 0.70):
			out["forces"] = "FORCES: TEAM %s STRONGER" % letter
		else:
			out["forces"] = "FORCES: TEAM %s MUCH STRONGER" % letter
	# PERFORMANCE (Anhang A, nur Anzeige): Menschenplätze und CPU-Agenten sind Daten der Ampel, keine Regel
	var full := bool(line["full"])
	var open_city := str(map.get("kind", "")) == KIND_FREE
	# E4a (2026-11-23), Vertrag e4 5.4: die Ampel rechnet mit der WIRKSAMEN Stadt (Wahl nach der Seitenregel) statt der Kartenvorgabe
	var city := _city_for(line)
	var ms := float(tuning.call("perf_ms", split, int(line["humans"]), city, int(line["cpu_agents"]), full, open_city))
	var grade := "SMOOTH"
	if ms > _tfloat("PERF_OK", 17.0):
		grade = "HEAVY"
	elif ms > _tfloat("PERF_SMOOTH", 14.0):
		grade = "OK"
	var hint := TXT_LOWER_CITY if grade == "HEAVY" else ""
	# E4a (2026-11-23), Vertrag e4 5.4 (I18): 4 Menschen auf einer Karte mit Passanten → NUR ein Hinweis (der Host wählt CITY OFF selbst);
	# die Menschenzahl schaltet keinen Wert um
	if hint == "" and int(line["humans"]) >= 4 and city != "off":
		hint = _tstr("TXT_CITY_HINT_4", TXT_CITY_HINT_4_FALLBACK)
	out["perf"] = {"grade": grade, "ms": snappedf(ms, 0.1), "line": "PERFORMANCE: " + grade, "hint": hint}
	# E4a (2026-11-23), Vertrag e4 5.3/5.4/4/3.3: CITY-, FACTIONS-, HANDICAP- und PAY-Zeile
	out["city"] = city
	var chosen := _city_pick()
	if city != chosen and teams.size() >= 4:
		out["city_line"] = _tstr("TXT_CITY_CALM_4", TXT_CITY_CALM_4_FALLBACK)
	else:
		out["city_line"] = "CITY: " + city.to_upper()
	out["factions_line"] = "FACTIONS: ALIGNED – UNRANKED" if _factions() == FACTIONS_ALIGNED else "FACTIONS: NEUTRAL"
	out["handicap_line"] = _handicap_line(line, tuning)
	out["pay_line"] = _pay_line(line, local_player if local_player >= 1 else 1) if _hcp_any(line) else ""
	# FULL SQUADS: Warnzeile mit echten Zahlen
	if full and teams.size() == 2:
		var a_list: Array = by_team[teams[0]]
		var b_list: Array = by_team[teams[1]]
		out["warn"] = "%d VS %d WITH FULL SQUADS = %d AGENTS AGAINST %d" % [a_list.size(), b_list.size(),
				_team_total(a_list, agents), _team_total(b_list, agents)]
	elif full and teams.size() >= 3:
		var totals := PackedStringArray()
		for t: Variant in teams:
			totals.append(str(_team_total(by_team[t], agents)))
		out["warn"] = "FREE FOR ALL WITH FULL SQUADS = %s AGENTS" % " / ".join(totals)
	var gear := GEAR_OWN if str(options.get("gear", GEAR_EQUAL)) == GEAR_OWN else GEAR_EQUAL
	out["ranked"] = _ranked(line, tuning, gear, open_city, TEAM_SIZE_FULL if full else TEAM_SIZE_EQUAL)   # E4a: HANDICAP/ALIGNED
	return out


## Mitspieler: Zusammenfassung des Hosts prüfen (nur bekannte Felder, einfache Typen, begrenzte Längen)
static func _clean_summary(v: Variant) -> Dictionary:
	var out := _empty_summary()
	if not (v is Dictionary):
		return out
	var d: Dictionary = v
	# E4a (2026-11-23): dazu die Zeilen HANDICAP/CITY/FACTIONS/PAY und die wirksame Stadt
	for key: String in ["split", "line", "forces", "supports", "warn", "split_line", "handicap_line", "city_line", "factions_line",
			"pay_line", "city"]:
		out[key] = _short(d.get(key, ""), 240) if typeof(d.get(key)) == TYPE_STRING else ""
	for key: String in ["sides", "map_sides"]:
		var x: Variant = d.get(key)
		out[key] = clampi(int(x), 0, 8) if typeof(x) in [TYPE_INT, TYPE_FLOAT] else 0
	out["ffa"] = d.get("ffa") == true
	out["ranked"] = d.get("ranked") == true
	var perf: Variant = d.get("perf")
	if perf is Dictionary:
		var pd: Dictionary = perf
		var ms: Variant = pd.get("ms", 0.0)
		out["perf"] = {"grade": _short(pd.get("grade", ""), 16) if typeof(pd.get("grade")) == TYPE_STRING else "",
				"ms": float(ms) if typeof(ms) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(ms)) else 0.0,
				"line": _short(pd.get("line", ""), 80) if typeof(pd.get("line")) == TYPE_STRING else "",
				"hint": _short(pd.get("hint", ""), 80) if typeof(pd.get("hint")) == TYPE_STRING else ""}
	var ag: Variant = d.get("agents")
	if ag is Dictionary and (ag as Dictionary).size() <= MAX_PLAYERS:
		var clean := {}
		for k: Variant in (ag as Dictionary).keys():
			var n: Variant = (ag as Dictionary)[k]
			if typeof(k) in [TYPE_INT, TYPE_FLOAT] and typeof(n) in [TYPE_INT, TYPE_FLOAT]:
				var seat := int(k)
				if seat >= 1 and seat <= MAX_PLAYERS:
					clean[seat] = clampi(int(n), 1, 4)
		out["agents"] = clean
	return out


## Mitspieler: Plätze des Hosts prüfen – genau 4 Dicts mit erlaubter Art, Team 1..4, Stufe aus MpTuning.LEVELS, Name ≤ 16
func _clean_seats(v: Variant) -> Array:
	var out: Array = []
	if not (v is Array) or (v as Array).size() != MAX_PLAYERS:
		return out
	for x: Variant in (v as Array):
		if not (x is Dictionary):
			return []
		var d: Dictionary = x
		var kind := str(d.get("kind", ""))
		if kind != SEAT_HUMAN and kind != SEAT_OPEN and kind != SEAT_CPU and kind != SEAT_CLOSED:
			return []
		var team: Variant = d.get("team", 1)
		var level := str(d.get("level", "")) if typeof(d.get("level")) == TYPE_STRING else ""
		if kind == SEAT_CPU:
			if not _levels().has(level):
				level = str(_levels()[0])
		else:
			level = ""
		var faction := ""
		if typeof(d.get("faction")) == TYPE_STRING and str(d.get("faction")) != "":
			faction = PlayerFaction.sanitize(d.get("faction"))
		out.append({"kind": kind, "team": clampi(int(team), 1, MAX_PLAYERS) if typeof(team) in [TYPE_INT, TYPE_FLOAT] else 1,
				"level": level, "style": STYLE_AUTO if kind == SEAT_CPU else "", "faction": faction,
				"name": _clean_name(d.get("name", "")),
				"handicap": _clean_handicap(d.get("handicap"))})   # E4a (2026-11-23): Platzzeile/_lineup/IMPOSSIBLE+ wie beim Host
	return out


## E4a (2026-11-23), Vertrag e4 4: HANDICAP eines Platzes aus Lobbydaten – {"health": HANDICAP_HEALTH (sonst 100), "agents": 0..4}
func _clean_handicap(v: Variant) -> Dictionary:
	var out := {"health": HCP_HEALTH_NONE, "agents": 0}
	if not (v is Dictionary):
		return out
	var h: Variant = (v as Dictionary).get("health")
	if typeof(h) in [TYPE_INT, TYPE_FLOAT] and _hcp_health_list().has(int(h)):
		out["health"] = int(h)
	var k: Variant = (v as Dictionary).get("agents")
	if typeof(k) in [TYPE_INT, TYPE_FLOAT]:
		out["agents"] = clampi(int(k), 0, SEAT_AGENTS_MAX)
	return out


## Mitspieler: Eintrag der Lobbyliste prüfen (bekannte Felder, einfache Typen; CPU mit "bot" und Stufe aus MpTuning.LEVELS)
func _clean_entry(e: Variant) -> Dictionary:
	if not (e is Dictionary):
		return {}
	var d: Dictionary = e
	if typeof(d.get("player")) != TYPE_INT:
		return {}
	var p := int(d["player"])
	if p < 1 or p > MAX_PLAYERS:
		return {}
	var team: Variant = d.get("team", 1)
	var ping: Variant = d.get("ping", -1)
	var out := {"player": p, "name": _clean_name(d.get("name", "")),
			"faction": PlayerFaction.sanitize(d.get("faction", PlayerFaction.DEFAULT)),
			"team": clampi(int(team), 1, MAX_PLAYERS) if typeof(team) in [TYPE_INT, TYPE_FLOAT] else 1,
			"ready": d.get("ready") == true, "ping": int(ping) if typeof(ping) in [TYPE_INT, TYPE_FLOAT] else -1,
			"host": d.get("host") == true, "left": d.get("left") == true, "map_ok": d.get("map_ok") == true,
			"map_why": _short(d.get("map_why", ""), 80) if typeof(d.get("map_why")) == TYPE_STRING else "",
			"gear_set": d.get("gear_set") == true, "seat": SEAT_HUMAN}
	var bot: Variant = d.get("bot")
	if bot is Dictionary:
		var level := str((bot as Dictionary).get("level", ""))
		if not _levels().has(level):
			level = str(_levels()[0])
		out["bot"] = {"level": level, "style": STYLE_AUTO}
		out["level"] = level
		out["style"] = STYLE_AUTO
		out["seat"] = SEAT_CPU
	if d.has("handicap"):
		out["handicap"] = _clean_handicap(d.get("handicap"))   # E4a (2026-11-23): wie seats (Mensch und CPU)
	return out


# ==============================================================================
#  E4a (2026-11-23): JEDER GEGEN JEDEN, HANDICAP / „IMPOSSIBLE+“, FACTIONS, CITY (Vertrag scratchpad e4/VERTRAG.md 3.2, 4, 5.3, 5.4,
#  7.2, 7.6). Host-Aufrufe nur in der LOBBY und nur VERSUS; alles hier gilt für Menschen- und CPU-Plätze gleich (W7). Lobby-Bedienung und
#  Anzeige – die Wirkung (Gesundheit, Zusatzagenten, Stadt) baut main aus START.
# ==============================================================================

## Host: Gesundheit eines Platzes 1..4 in % (MpTuning.HANDICAP_HEALTH: 75/100/125/150) – für JEDEN Platz, Mensch oder CPU (W7). Eine
## Änderung bricht die Serie ab wie eine Option. Auf IMPOSSIBLE + 125 % heißt der Platz „IMPOSSIBLE+“ (nur abgeleitet).
func set_handicap(seat: int, health: int) -> void:
	if not is_host or state != ST_LOBBY or mode != MODE_VERSUS or seat < 1 or seat > MAX_PLAYERS:
		return
	if not _hcp_health_list().has(health):
		return
	var cfg: Variant = _seat_cfg.get(seat)
	if not (cfg is Dictionary) or _cfg_health(seat) == health:
		return
	if not _human_at(seat) and str((cfg as Dictionary).get("kind", "")) != SEAT_CPU:
		return   # geschlossene/offene Plätze ohne Spieler tragen kein HANDICAP
	(cfg as Dictionary)["health"] = health
	abort_series()
	_lobby_update()


## Host: HANDICAP AGENTS einer SEITE 1..4 (MpTuning.HANDICAP_AGENTS: 0/1/2/4) – für jedes Team gleich, ob Menschen oder CPU darin sitzen;
## _lineup verteilt sie (start_problem TXT_HCP_SLOTS, wenn sie nicht auf die Plätze passen). Option team_hcp, bricht die Serie ab.
func set_team_handicap(team: int, agents: int) -> void:
	if not is_host or state != ST_LOBBY or mode != MODE_VERSUS or team < 1 or team > MAX_PLAYERS:
		return
	if not _hcp_agents_list().has(agents):
		return
	var hcp := _team_hcp()
	if int(hcp.get(str(team), 0)) == agents:
		return
	if agents <= 0:
		hcp.erase(str(team))
	else:
		hcp[str(team)] = agents
	var next := options.duplicate(true)
	if hcp.is_empty():
		next.erase(OPT_TEAM_HCP)
	else:
		next[OPT_TEAM_HCP] = hcp
	next = _clean_options(next, true, _free_map())
	if next == options:
		return
	options = next
	abort_series()
	_lobby_update()


## HANDICAP eines Platzes (beide Rollen): {"health": %, "agents": Zusatzagenten aus der Verteilung der Seite}; ohne VERSUS {100, 0}
func handicap_of(seat: int) -> Dictionary:
	if mode != MODE_VERSUS or seat < 1 or seat > MAX_PLAYERS:
		return {"health": HCP_HEALTH_NONE, "agents": 0}
	if is_host and state == ST_LOBBY:
		_refresh_seats()   # nur in der Lobby neu – in der Partie gilt START (players[i].handicap)
	return _seat_handicap(seat, _lineup())


## HANDICAP AGENTS einer Seite (beide Rollen, aus den Optionen): 0/1/2/4
func team_handicap(team: int) -> int:
	return int(_team_hcp().get(str(team), 0))


## Wirksame CITY (beide Rollen): Wahl der Lobby (≤ Kartenvorgabe; OPEN CITY = FULL) nach der SEITENZAHL – 4 Seiten und FULL → CALM.
## Nie nach Menschenzahl (I18). START.options.city = dieser Wert.
func city_effective() -> String:
	if mode != MODE_VERSUS:
		return _city_pick()
	if is_host and state == ST_LOBBY:
		_refresh_seats()   # nur in der Lobby neu – in der Partie gilt START.options.city
	return _city_for(_lineup())


## CITY-Stufen, die die Lobby für diese Karte anbietet (beide Rollen): MpTuning.city_choices(Kartenvorgabe) – OPEN CITY nur FULL
func city_choices() -> Array:
	if _free_map():
		return [CITY_OPEN]
	var map_city := str(map.get("city", CITY_OPEN))
	var t := _tuning()
	if t != null and _has_method(t, "city_choices"):
		var got: Variant = t.call("city_choices", map_city)
		if got is Array and not (got as Array).is_empty():
			return (got as Array).duplicate()
	var top := CITY_FALLBACK.find(map_city)
	return CITY_FALLBACK.slice(0, (top if top >= 0 else CITY_FALLBACK.size() - 1) + 1)


## Gewählte CITY: options.city, wenn die Karte sie anbietet, sonst die Kartenvorgabe (höchste angebotene Stufe)
func _city_pick() -> String:
	var choices := city_choices()
	var c := str(options.get(OPT_CITY, ""))
	if choices.has(c):
		return c
	return str(choices[choices.size() - 1]) if not choices.is_empty() else CITY_OPEN


## Wirksame CITY zu einer Aufstellung (Seitenregel MpTuning.city_for_sides; Rückfall: 4 Seiten + FULL → CALM)
func _city_for(line: Dictionary) -> String:
	var c := _city_pick()
	var sides := (line.get("teams", []) as Array).size()
	var t := _tuning()
	if t != null and _has_method(t, "city_for_sides"):
		return str(t.call("city_for_sides", c, sides))
	return "calm" if sides >= 4 and c == "full" else c


## FACTIONS der Lobby: "neutral" (Vorgabe) | "aligned"
func _factions() -> String:
	return FACTIONS_ALIGNED if str(options.get(OPT_FACTIONS, "")) == FACTIONS_ALIGNED else FACTIONS_NEUTRAL


## Anforderungen der gewählten Karte (net_maps "requires", z. B. ["factions_neutral"])
func _map_requires() -> Array:
	var req: Variant = map.get("requires", [])
	return req if req is Array else []


## Agenten je TEAM ab 3 Teams: options.agents (MpTuning.AGENTS_CHOICES), sonst MpTuning.FFA_AGENTS je Seitenzahl (3 → 4, 4 → 3)
func _ffa_agents(sides: int) -> int:
	var pick: Variant = options.get(OPT_AGENTS)
	if typeof(pick) in [TYPE_INT, TYPE_FLOAT] and _agents_choices().has(int(pick)):
		return int(pick)
	var table: Variant = _tconst("FFA_AGENTS")
	if table is Dictionary and (table as Dictionary).has(sides):
		return int((table as Dictionary)[sides])
	return 4 if sides <= 3 else 3


## Wahl AGENTS der Lobby (MpTuning.AGENTS_CHOICES, sonst der Spiegel)
func _agents_choices() -> Array:
	var got: Variant = _tconst("AGENTS_CHOICES")
	return got if got is Array and not (got as Array).is_empty() else AGENTS_FALLBACK


## HANDICAP je Team aus den Optionen (Kopie; Schlüssel "1".."4", nur Werte > 0)
func _team_hcp() -> Dictionary:
	return _clean_team_hcp(options.get(OPT_TEAM_HCP))


func _hcp_health_list() -> Array:
	var got: Variant = _tconst("HANDICAP_HEALTH")
	return got if got is Array and not (got as Array).is_empty() else HCP_HEALTH_FALLBACK


func _hcp_agents_list() -> Array:
	var got: Variant = _tconst("HANDICAP_AGENTS")
	return got if got is Array and not (got as Array).is_empty() else HCP_AGENTS_FALLBACK


## Gesundheit eines Platzes in %: Host aus _seat_cfg, Mitspieler aus seats (Lobby des Hosts); ohne Angabe 100
func _seat_health(seat: int) -> int:
	if is_host:
		return _cfg_health(seat)
	if seat >= 1 and seat <= seats.size() and seats[seat - 1] is Dictionary:
		var hv: Variant = (seats[seat - 1] as Dictionary).get("handicap")
		if hv is Dictionary:
			return int((hv as Dictionary).get("health", HCP_HEALTH_NONE))
	return HCP_HEALTH_NONE


## Host: gespeicherte Gesundheit eines Platzes (100 ohne Angabe)
func _cfg_health(seat: int) -> int:
	var cfg: Variant = _seat_cfg.get(seat)
	if cfg is Dictionary:
		var h: Variant = (cfg as Dictionary).get("health", HCP_HEALTH_NONE)
		return int(h) if typeof(h) in [TYPE_INT, TYPE_FLOAT] else HCP_HEALTH_NONE
	return HCP_HEALTH_NONE


## HANDICAP eines Platzes in einer Aufstellung: {"health", "agents" (Zusatz der Seite auf diesem Platz)}
func _seat_handicap(seat: int, line: Dictionary) -> Dictionary:
	var extra: Dictionary = line.get("extra", {})
	return {"health": _seat_health(seat), "agents": int(extra.get(seat, 0))}


## Trägt die Aufstellung irgendein HANDICAP (Gesundheit ≠ 100 an einem belegten Platz oder Zusatzagenten einer Seite)?
func _hcp_any(line: Dictionary) -> bool:
	if not (line.get("extra", {}) as Dictionary).is_empty() or not (line.get("hcp_fail", []) as Array).is_empty():
		return true
	for seat: Variant in (line.get("seat_level", {}) as Dictionary).keys():
		if _seat_health(int(seat)) != HCP_HEALTH_NONE:
			return true
	return false


## RANKED (START, Lobby, Endschirm – EINE Rechnung): MpTuning.ranked mit vier Werten und dazu kein HANDICAP und FACTIONS NEUTRAL
func _ranked(line: Dictionary, tuning: Script, gear: String, open_city: bool, team_size: String) -> bool:
	if tuning == null or _hcp_any(line) or _factions() == FACTIONS_ALIGNED:
		return false
	return bool(tuning.call("ranked", gear, open_city, team_size, int(line.get("cpu", 0)) > 0))


## Zeile „HANDICAP: P2 125 % HEALTH · TEAM B +2 AGENTS · UNRANKED“ ("" ohne HANDICAP)
func _handicap_line(line: Dictionary, tuning: Script) -> String:
	var parts := PackedStringArray()
	var level_of: Dictionary = line.get("seat_level", {})
	var seat_keys: Array = level_of.keys()
	seat_keys.sort()
	for seat: Variant in seat_keys:
		var h := _seat_health(int(seat))
		if h != HCP_HEALTH_NONE:
			parts.append("P%d %d %% HEALTH" % [int(seat), h])
	var team_hcp := _team_hcp()
	for t: Variant in (line.get("teams", []) as Array):
		var k := int(team_hcp.get(str(int(t)), 0))
		if k > 0:
			var letter := str(tuning.call("team_letter", int(t))) if tuning != null else _letter(int(t))
			parts.append("TEAM %s +%d %s" % [letter, k, "AGENT" if k == 1 else "AGENTS"])
	if parts.is_empty():
		return ""
	return "HANDICAP: " + " · ".join(parts) + " · UNRANKED"


## Auszahlungsfaktor eines Platzes (MpTuning.handicap_pay(h, n, k), 3.3 – eigenes HANDICAP senkt das Geld, fremdes hebt es nie)
func _pay_factor(seat: int, line: Dictionary) -> float:
	var h := _seat_health(seat)
	var base: Dictionary = line.get("base", {})
	var extra: Dictionary = line.get("extra", {})
	var n := int(base.get(seat, 4))
	var k := int(extra.get(seat, 0))
	var t := _tuning()
	# E4a (2026-11-23), Integration: wie match_versus.settle – geschwächte Gegner (Gesundheit < 100 %) senken den Faktor, gewichtet mit
	# ihren Grundagenten (ohne HANDICAP-Zusatz); Gegner über 100 % heben ihn nie
	var team_of: Dictionary = line.get("team_of", {})
	var own_t := int(team_of.get(seat, 0))
	var g_num := 0.0
	var g_den := 0.0
	for s: Variant in team_of.keys():
		if int(team_of[s]) == own_t:
			continue
		var n_o := float(maxi(1, int(base.get(int(s), 4))))
		g_den += n_o
		g_num += n_o * minf(1.0, float(_seat_health(int(s))) / 100.0)
	var g := g_num / g_den if g_den > 0.0 else 1.0
	g *= _overmatch_factor(own_t, line)   # MP-PRÜFUNG (2026-11-30): Übermacht der eigenen Seite senkt den Faktor
	if t != null and _has_method(t, "handicap_pay"):
		return float(t.call("handicap_pay", h, n, k)) * g
	return minf(1.0, 100.0 / float(maxi(h, 1))) * (float(n) / float(n + k) if n + k > 0 else 1.0) * g


## MP-PRÜFUNG (2026-11-30): Übermachtfaktor r = min(1, mittlere Grundagenten je gegnerischer Seite / Grundagenten der eigenen Seite) –
## gleich match_versus (Abrechnung). Grundagenten = line.base (ohne HANDICAP-Zusatzagenten), summiert über alle Plätze eines Teams
## (Menschen und CPU-Mitspieler); bei JEDER GEGEN JEDEN das Mittel über alle anderen Seiten. Ohne Gegner bzw. eigene Agenten 1.
func _overmatch_factor(own_team: int, line: Dictionary) -> float:
	var base: Dictionary = line.get("base", {})
	var team_of: Dictionary = line.get("team_of", {})
	var per_team := {}
	for s: Variant in team_of.keys():
		var tt := int(team_of[s])
		per_team[tt] = int(per_team.get(tt, 0)) + maxi(0, int(base.get(int(s), 0)))
	var own := float(int(per_team.get(own_team, 0)))
	var foe_sum := 0.0
	var foes := 0
	for tt: Variant in per_team.keys():
		if int(tt) == own_team:
			continue
		foe_sum += float(int(per_team[tt]))
		foes += 1
	if own <= 0.0 or foes == 0:
		return 1.0
	return minf(1.0, (foe_sum / float(foes)) / own)


## „PAY ×0.67“ – Faktor des Platzes seat (Lobby: der eigene)
func _pay_line(line: Dictionary, seat: int) -> String:
	return _tstr("TXT_PAY", TXT_PAY_FALLBACK) % _pay_factor(seat, line)


## Kreis-/Anzeigeschlüssel „impossible+“ (MpTuning.LEVEL_PLUS) und die gespeicherten Werte dahinter (IMPOSSIBLE_PLUS)
func _level_plus() -> String:
	return _tstr("LEVEL_PLUS", LEVEL_PLUS_FALLBACK)


func _plus_level() -> String:
	var d: Variant = _tconst("IMPOSSIBLE_PLUS")
	return str((d as Dictionary).get("level", PLUS_LEVEL_FALLBACK)) if d is Dictionary else PLUS_LEVEL_FALLBACK


func _plus_health() -> int:
	var d: Variant = _tconst("IMPOSSIBLE_PLUS")
	return int((d as Dictionary).get("health", PLUS_HEALTH_FALLBACK)) if d is Dictionary else PLUS_HEALTH_FALLBACK


## „IMPOSSIBLE+“ abgeleitet (MpTuning.is_plus): Stufe "impossible", 125 %, keine Zusatzagenten am Platz
func _is_plus(level: String, health: int, agents: int) -> bool:
	var t := _tuning()
	if t != null and _has_method(t, "is_plus"):
		return t.call("is_plus", level, health, agents) == true
	return level == _plus_level() and health == _plus_health() and agents == 0


## Kreisstelle eines gespeicherten CPU-Platzes: Stufe "impossible" + 125 % (Zusatzagenten der Seite zählen hier nicht, siehe cycle_seat)
func _cfg_plus(cfg: Dictionary) -> bool:
	if str(cfg.get("kind", "")) != SEAT_CPU or str(cfg.get("level", "")) != _plus_level():
		return false
	var h: Variant = cfg.get("health", HCP_HEALTH_NONE)
	return typeof(h) in [TYPE_INT, TYPE_FLOAT] and int(h) == _plus_health()


## Anzeige „IMPOSSIBLE+“ eines Platzes in einer Aufstellung (beide Rollen; CPU-Plätze)
func _seat_plus(seat: int, line: Dictionary) -> bool:
	var lv := str((line.get("seat_level", {}) as Dictionary).get(seat, ""))
	if lv == "":
		return false
	var hcp := _seat_handicap(seat, line)
	return _is_plus(lv, int(hcp["health"]), int(hcp["agents"]))


## Text einer Stellschraube aus mp_tuning.gd oder fallback
func _tstr(key: String, fallback: String) -> String:
	var v: Variant = _tconst(key)
	return str(v) if v is String else fallback


## Buchstabe eines Teams 1..4 (MpTuning.team_letter; Rückfall A–D)
func _letter(team: int) -> String:
	var t := _tuning()
	if t != null:
		return str(t.call("team_letter", team))
	return str(["A", "B", "C", "D"][clampi(team - 1, 0, 3)])


# ==============================================================================
#  MENUE-MIX (2026-11-24): PLAY AGAIN – AUFSTELLUNG MERKEN UND WIEDER HERSTELLEN (Bauplan scratchpad menue_bau/PLAN.md 4)
#  Nur Lobby-Bedienung: setup_snapshot nennt, was der Host eingestellt hat; apply_setup stellt es über die ÖFFENTLICHEN Setter wieder
#  her (set_mode, set_map, set_option, set_seat, set_team, set_cpu_faction, set_handicap, set_team_handicap, set_faction) – dieselben
#  Regeln wie beim Klicken. Keine Spielregel fragt hier. Einmal je START bzw. PLAY AGAIN, nie je Bild.
# ==============================================================================
const SETUP_VERSION := 1
const SETUP_OPTION_KEYS := ["gear", "team_size", OPT_CITY, OPT_FACTIONS, OPT_AGENTS, "police_checks"]
const SETUP_COOP_SHAPE := "CO-OP"


## Host (LOBBY/STARTING): die Aufstellung als einfache Werte (Profiles.remember_match, Menü PLAY AGAIN):
## {"v": 1, "mode", "local", "port" (online; lokal 0), "map" (Schlüssel), "path", "title", "map_kind", "map_sides", "faction" (eigene),
##  "options" {gear, team_size, city, factions, agents, team_hcp, police_checks – nur gesetzte},
##  "seats" [{"seat" 1..4, "kind" human|open|cpu|closed, "team", "level", "plus", "faction", "health"}] (fremde Menschen → open),
##  "teams" [{"team", "letter", "seats" [Plätze], "label" "P1 · P3"}] (belegte Plätze samt fremder Menschen), "sides" (Zahl der Teams;
##  Koop 1), "shape" ("1 VS 3", "2 VS 2", "FREE FOR ALL", "1 VS 1 VS 2"; Koop "CO-OP"), "top_level" (stärkste Stufe der CPU-Gegner,
##  "impossible+" bei IMPOSSIBLE+, "" ohne)}. {} = kein Host oder anderer Zustand.
func setup_snapshot() -> Dictionary:
	return _setup_snapshot(state == ST_LOBBY)


func _setup_snapshot(refresh: bool) -> Dictionary:
	if not is_host or (state != ST_LOBBY and state != ST_STARTING):
		return {}
	if refresh:
		_refresh_seats()
	var me := local_player if local_player >= 1 else 1
	var versus := mode == MODE_VERSUS
	var rows: Array = []
	for s in range(1, MAX_PLAYERS + 1):
		var got: Variant = _seat_cfg.get(s)
		var cfg: Dictionary = got if got is Dictionary else {}
		var kind := str(cfg.get("kind", SEAT_CLOSED))
		var human := _human_at(s)
		if human:
			kind = SEAT_HUMAN if s == me else SEAT_OPEN
		elif kind == SEAT_CPU and not versus:
			kind = SEAT_OPEN
		var cpu := kind == SEAT_CPU
		rows.append({"seat": s, "kind": kind, "team": _cfg_team(s) if versus else 1,
				"level": str(cfg.get("level", "")) if cpu else "", "plus": _cfg_plus(cfg) if cpu else false,
				"faction": str(cfg.get("faction", "")) if cpu else (_my_faction if kind == SEAT_HUMAN else ""),
				"health": _cfg_health(s) if (cpu or kind == SEAT_HUMAN) and versus else HCP_HEALTH_NONE})
	var opts := {}
	for key: String in SETUP_OPTION_KEYS:
		if options.has(key):
			opts[key] = options[key]
	var hcp := _team_hcp()
	if not hcp.is_empty():
		opts[OPT_TEAM_HCP] = hcp
	var teams: Array = []
	var shape := SETUP_COOP_SHAPE
	var top := ""
	if versus:
		var line := _lineup()
		var by_team: Dictionary = line["by_team"]
		for t: Variant in (line["teams"] as Array):
			var list: Array = (by_team[t] as Array).duplicate()
			var tags := PackedStringArray()
			for seat: Variant in list:
				tags.append("P%d" % int(seat))
			teams.append({"team": int(t), "letter": _letter(int(t)), "seats": list, "label": " · ".join(tags)})
		shape = _setup_shape(line)
		top = _setup_top(rows, _cfg_team(me))
	else:
		var list: Array = []
		var tags := PackedStringArray()
		for e in players:
			if not (e as Dictionary).has("bot"):
				list.append(int(e.get("player", 0)))
				tags.append("P%d" % int(e.get("player", 0)))
		teams.append({"team": 1, "letter": _letter(1), "seats": list, "label": " · ".join(tags)})
	var out := {"v": SETUP_VERSION, "mode": mode, "local": local, "port": 0 if local else port, "map": str(map.get("key", "")),
			"path": str(map.get("path", "")), "title": str(map.get("title", "")), "map_kind": str(map.get("kind", "")),
			"map_sides": _map_int("sides", 2), "faction": _my_faction, "options": opts.duplicate(true), "seats": rows, "teams": teams,
			"sides": teams.size() if versus else 1, "shape": shape, "top_level": top}
	if onslaught_map():
		# ONSLAUGHT (2026-11-24), Vertrag 8: Regel und Skizze für das Band LAST MATCH (Titel ONSLAUGHT · <KARTE>, SOLO/CO-OP n) und PLAY AGAIN
		out["rule"] = ONS_RULE
		out["shape"] = "ONSLAUGHT"
		var sketch: Variant = map.get("ons")
		if sketch is Dictionary:
			out["ons"] = (sketch as Dictionary).duplicate(true)
	return out


## Host (nur LOBBY): eine gemerkte Aufstellung (setup_snapshot) über die öffentlichen Setter wieder herstellen – Modus (nur online),
## Karte über den Schlüssel (Pfad zuerst, sonst die Kartenliste des Hosts), Optionen, Plätze (Art/Stufe, Team, CPU-Fraktion,
## Gesundheit), HANDICAP je Team, eigene Fraktion. true = Karte gefunden und gesetzt (der Rest folgt den Regeln wie beim Klicken: was
## nicht geht, bleibt Vorgabe); false = kein Host/keine Lobby/fremde Fassung/Karte fehlt – dann bleibt alles bei der Vorgabe.
## Danach ruft die Lobby wie immer _refresh/_send_wallet/_send_gear (set_map löscht READY und Ausrüstung).
func apply_setup(d: Dictionary) -> bool:
	if not is_host or state != ST_LOBBY or d.is_empty():
		return false
	var v: Variant = d.get("v", SETUP_VERSION)
	if not (typeof(v) in [TYPE_INT, TYPE_FLOAT]) or int(v) != SETUP_VERSION:
		return false
	var entry := _setup_map(str(d.get("map", "")), str(d.get("path", "")))
	if entry.is_empty() and str(d.get("rule", "")) == ONS_RULE:
		entry = onslaught_entry()   # ONSLAUGHT (2026-11-24): gemerkte Karte fehlt – die Vorgabe des Wellenmodus (DROP YARD)
	if entry.is_empty():
		push_warning("NetSession.apply_setup: Karte %s fehlt – Vorgabe bleibt" % str(d.get("map", "")))
		return false
	var want := _sanitize_mode(d.get("mode", mode))
	if not local:
		set_mode(want)
	set_map(entry)
	if str(map.get("path", "")) != str(entry.get("path", "")):
		return false   # die Sitzung hat die Karte abgelehnt (VS PC nur Versus-Karten und FREE ROAM)
	if not local and mode != want:
		set_mode(want)
	var got: Variant = d.get("options")
	var opts: Dictionary = got if got is Dictionary else {}
	for key: String in SETUP_OPTION_KEYS:
		set_option(key, opts.get(key))
	var rows: Array = []
	var raw: Variant = d.get("seats")
	if raw is Array:
		for r: Variant in (raw as Array):
			if r is Dictionary and typeof((r as Dictionary).get("seat")) in [TYPE_INT, TYPE_FLOAT]:
				rows.append(r)
	# Art und Stufe (Platz 1 = Host bleibt); fremde Menschen stehen als open im Schnappschuss
	for row: Dictionary in rows:
		var s := int(row["seat"])
		var kind := str(row.get("kind", ""))
		if s < 2 or s > MAX_PLAYERS:
			continue
		if kind == SEAT_CPU:
			set_seat(s, SEAT_CPU, _level_plus() if row.get("plus") == true else str(row.get("level", "")))
		elif kind == SEAT_CLOSED or (kind == SEAT_OPEN and not local):
			set_seat(s, kind)
	# Teams (auch geschlossene Plätze – „+ ADD CPU“ füllt dort), CPU-Fraktion, Gesundheit (Mensch und CPU gleich, W7)
	for row: Dictionary in rows:
		var s := int(row["seat"])
		if s < 1 or s > MAX_PLAYERS:
			continue
		var t: Variant = row.get("team")
		if typeof(t) in [TYPE_INT, TYPE_FLOAT]:
			set_team(s, int(t))
		var kind := str(row.get("kind", ""))
		if kind == SEAT_CPU:
			set_cpu_faction(s, str(row.get("faction", "")))
		var h: Variant = row.get("health")
		if (kind == SEAT_CPU or kind == SEAT_HUMAN) and typeof(h) in [TYPE_INT, TYPE_FLOAT]:
			set_handicap(s, int(h))
	if mode == MODE_VERSUS:
		var hcp := _clean_team_hcp(opts.get(OPT_TEAM_HCP))
		for t in range(1, MAX_PLAYERS + 1):
			set_team_handicap(t, int(hcp.get(str(t), 0)))
	var faction := PlayerFaction.sanitize(d.get("faction", _my_faction))
	if faction != _my_faction:
		set_faction(faction)
	print("[NET] setup applied: map %s mode %s" % [str(map.get("key", "")), mode])
	return true


## Karteneintrag zu Schlüssel/Pfad eines Schnappschusses: erst der Pfad (wenn sein Schlüssel passt), sonst die Kartenliste des Hosts
## (net_maps.list_for_host mit dem aktiven Profil) nach dem Schlüssel; {} = fehlt
func _setup_map(key: String, path: String) -> Dictionary:
	if path != "" and safe_map_path(path):
		var e := _map_entry(path)
		if not e.is_empty() and (key == "" or str(e.get("key", "")) == key):
			return e
	if _maps_script == null:
		_map_entry("")   # lädt net_maps.gd (entry_for("") gibt sofort {})
	if key == "" or _maps_script == null or not _has_method(_maps_script, "list_for_host"):
		return {}
	var list: Variant = _maps_script.call("list_for_host", Profiles.active())
	if not (list is Array):
		return {}
	for e: Variant in (list as Array):
		if e is Dictionary and str((e as Dictionary).get("key", "")) == key:
			return _map_entry(str((e as Dictionary).get("path", "")))
	return {}


## Form der Aufstellung: "1 VS 3" (zwei Teams, Größe in Teamreihenfolge), "FREE FOR ALL" (≥ 3 Teams zu je einem Platz), sonst
## "1 VS 1 VS 2"; ein Team "ONE TEAM"
static func _setup_shape(line: Dictionary) -> String:
	var teams: Array = line["teams"]
	var by_team: Dictionary = line["by_team"]
	if teams.size() <= 1:
		return "ONE TEAM" if teams.size() == 1 else ""
	var sizes := PackedStringArray()
	var solo := true
	for t: Variant in teams:
		var n := (by_team[t] as Array).size()
		sizes.append(str(n))
		if n != 1:
			solo = false
	if teams.size() >= 3 and solo:
		return "FREE FOR ALL"
	return " VS ".join(sizes)


## Stärkste Stufe der CPU-Gegner (Plätze anderer Teams als mine): Schlüssel aus _levels, "impossible+" bei IMPOSSIBLE+, "" ohne
func _setup_top(rows: Array, mine: int) -> String:
	var levels := _levels()
	var best := ""
	var rank := -1
	for r: Variant in rows:
		var row: Dictionary = r
		if str(row.get("kind", "")) != SEAT_CPU or int(row.get("team", 0)) == mine:
			continue
		var lv := str(row.get("level", ""))
		var k := levels.size() if row.get("plus") == true else levels.find(lv)
		if k > rank:
			rank = k
			best = _level_plus() if row.get("plus") == true else lv
	return best
