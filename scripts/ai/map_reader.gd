extends RefCounted
## map_reader.gd – KARTENLESER S1–S6. PARTEIEN + GEFUEHL (E2) (2026-11-23), Vertrag scratchpad e2/VERTRAG.md 7.1/7.2, KONZEPT mp_ki
## 3.2/3.7. Einmal beim Laden (main._run_map_reader, nur wo Regeln gerechnet werden: Host/Einzelspieler, nur mit CPU-Platz oder zum
## Messen SW2_MAP_READER=1), direkt nach dem NavMesh-Abgleich, SYNCHRON: Rohdaten der Karte → taktischer Graph (tac_graph.gd).
##   S1  Laufraster 2 m je NavMesh-Polygon (nur Regionen unter der Navigation mit enabled und ROAD-Bit = Gehweg + Fahrbahn samt
##       freiem Boden), Zellmitte im Dreieck → begehbar mit Höhe aus der Ebene, je Zelle eine Schichtliste (neue Schicht ab |Δy| > 2 m,
##       sonst gilt die höhere Ebene), Hang > 25° sperrt, Wasser aus ground_surface (Tempo × 0,5), Komponenten per Flutung.
##   S2  Orte (16-m-Saat je Komponente, Nachbarn verschmelzen bis 32 × 32 m), Engstellen (Übergang ≤ 3 m), Sektoren A–E × 1–5.
##   S3–S5 Häuser senkrecht (GF/UP/ROOF/B1/B2, ≤ 60, nur aus vorhandenen Daten von main.interiors – NIE eine Etage bauen), Portale
##       DOOR, LIFT, KIOSK, TUNNEL, BRIDGE, DECK, GATE (+ VEHICLE, FLYER als Punkte), Missionsregeln als bedingte Kanten.
##   S6  je Basis der mp-Ebene (IMMER alle): Ankunftsfeld gerannt, Hauptweg + 2 Flanken zu jeder anderen Basis und zur Mitte,
##       Front (|t_A − t_B| ≤ 5 s), Abfangpunkte (t_ich + 3 s ≤ t_Gegner), ~50 Eichproben Walker.jam_path direkt (Ladebild, kein
##       Spielbild läuft – ohne claim_nav_query) → calib.
## Stufe (KONZEPT 3.7): level 1 nach Erfolg, 0 bei Fehler oder > 3 s; ohne mp-Ebene nichts lesen: {"level": 0, "why": "NO MP LAYER"}.
## Cache: Profiles.root/ai_cache/<md5(Kartenpfad + Karten-md5 + VERSION + Außen-NavMesh-Zahlen)>.bin (Kopf + md5 + var_to_bytes ohne
## Objekte); eine kaputte Datei wird neu gerechnet. Die Zeile „[AI] map_reader …“ druckt main (stats()["line"] liegt bereit).
## EHRLICHKEIT (Vorgriff auf tools/bot_check.py, E3): liest nur Grundriss, NavMesh, Häuser, Durchgänge, Missionsregeln, Starts – keine
## Feindabfragen, keine Figur wird bewegt oder gesetzt, keine Zufallszahl, keine Wegsuche außer Walker.jam_path. Skripte aus scripts/ai/
## nur per load() (Vertrag 1.4); walker.gd hat kein class_name, daher die preload-Konstante.
##
## VS PC 1.0 (E3) (2026-11-23), Vertrag scratchpad e3/VERTRAG.md 9.1 (Trupp KARTE) – VERSION 2 (alte Caches werden neu gerechnet):
## - run() bleibt S1–S6 synchron (level 1), dazu ENGSTELLEN NEU (E2-Rest d): Hals-Zellen (_necks: Lauf in x ODER z ≤ NECK_CELLS
##   Zellen auf derselben Schicht, quer ≥ NECK_CROSS; 8-verbundene Komponenten, < 2 Zellen bzw. nur eine Zelle tief verworfen, Stücke
##   ≤ NECK_PIECE_M, je Stück die schmalste Zelle, ≤ NECK_MAX), Ortskanten mit Übergang ≤ CHOKE_M 6 m (chokes), Portale
##   DOOR/KIOSK/TUNNEL/BRIDGE/GATE (choke_portals). Nachbarn derselben Schicht über _nb wie die Kanten des Laufrasters (Stufe +
##   Hang) – mit nur 0,6 m Stufe zählte jede Rampe als Hals.
## - NEU sight_step(budget_us) in Scheiben (main ruft es nach run() je Bild, ≤ reader_wall_ms Wanduhr): S7 Sicht (Regel des Spiels:
##   Augen + VISION_EYE, Ziel + VISION_AIM, Strahl gegen LAYER_BUILDINGS, Reichweite 32 m × Vision.height_factor, Haus-Ebenen
##   GF/UP/B1/B2 nur ≤ INDOOR_SIGHT, Dächer wie draußen; EIN Strahl je Paar für beide Richtungen), Fächer 16 Richtungen bis zur
##   Sichtweite, Einsehbarkeit; S8 Deckung (props.cover_near je 16-m-Quadrat, Hauswände und -ecken aus
##   building_interiors.footprints_near; ≤ COVER_MAX Plätze, 8 Sektoren); Zeittafel tt (eine search je Knoten, nur n ≤ tt_nodes_max);
##   taktische Punkte ENCOUNTER/REGROUP/FALLBACK/HIDE/OVERWATCH (keine Dächer). Strahlen nur im Hauptfaden
##   (main.get_world_3d().direct_space_state). Fertig → level 2, Cache neu. Mehr als sight_cap_ms Rechenzeit → aufgegeben:
##   s78_failed + why im Graphen (level 1). MP-PRÜFUNG (2026-11-30): nicht mehr im Cache – das nächste Laden rechnet Stufe 2 neu,
##   auch ein alter Cache mit Vermerk. Abbruch nur wegen der Wanduhr (main hört auf zu rufen): kein Vermerk, das nächste Laden
##   rechnet neu.
## - stats() zusätzlich s7_ms, s8_ms, tt_ms, tp_ms, rays, covers, chokes_walk/neck/portal, tp_encounter/regroup/fallback/hide/
##   overwatch, tt_nodes, s78_cpu_ms, s78_wall_ms, s78_failed.
##
## E4a (2026-11-23), Vertrag scratchpad e4/VERTRAG.md 5.1 und 2 (7) (Trupp KARTE) – VERSION 3 (alte Caches werden neu gerechnet):
## - S7 _reaches: Nebelregel des Spiels (Vision.in_reach) mit der Grenze SIGHT_M + ORT_SLACK_M – Ort ≠ Punkt (TYCHO: Nachbarorte lagen
##   genau auf der 32-m-Schwelle und galten als unsichtbar).
## - REGROUP: Deckung schon ab Summe ≥ 2 (Hauswand/Ecke 2, Objekt 1); fehlt sie, füllt der Rückfall auf (Ort 20–45 m vor dem
##   Anmarschpunkt mit der kleinsten Einsehbarkeit). FALLBACK: fehlt Deckung mit Schutz zur Front, füllt „Sicht brechen“ auf (Ort hinter
##   der Front mit der kleinsten Sicht zur Front). Je Basis und Front ≥ 1. Stats regroup_n/fallback_n je Basis (+ _weak = aus dem Rückfall).
## - S6 rechnet IMMER alle Basispaare der mp-Ebene + Mitte (K9: 6 Paare): Stat s6_pairs.
## - Wasseranteil je Knoten (tac_graph.node_water, level 1).
## - Stufe 2 bekommt S11 (Phase 6, in Scheiben): Öffentlichkeit je Knoten (Boden des Orts: Gehweg/Pflaster 0,6 · Rasen/Erde 0,3 ·
##   Hinterhof/offener Boden 0,1 · Wasser 0,05; + 0,3 ≤ 12 m an Türen öffentlicher Häuser und an Straßenszenen der Karte; drinnen
##   öffentlich 0,4, privat 0; Mittel mit den Nachbarorten; ohne Stadt der Karte (mp.defaults.city "off") alles 0) und statische Gefahr
##   (Wasser 0,3 × Anteil · Schützengasse 0,2 · Einbruch ins Privathaus 0,5). Zentralen (faction_squads.hq_marks) setzt
##   tac_graph.add_hq_zones – nur im Speicher; main ruft es bei GO noch einmal (K11: Gründung nach der Bereitmeldung).
## - THIRD-Punkte (Phase 7 nach den anderen Punkten): je ungeordnetem Basispaar ≤ 4 Orte ≤ 40 m um ENCOUNTER, die eine dritte Basis
##   bis zum Treffen + 10 s erreicht.
## - Stats s11_ms, public_mean, hq_zones, s6_pairs, tp_third, third_ms, regroup_n, fallback_n, marks_n (0 – Marken liest erst E4b,
##   8.7) und hints "AUTO"; Zeile „… · AI: AUTO · 0 HINTS“ (stats().line, dazu line_e4a für die [AI]-Zeile von main).

const Walker = preload("res://scripts/characters/walker.gd")
const Vision = preload("res://scripts/characters/vision.gd")   # VS PC 1.0 (E3) (2026-11-23): S7 nach der Sehregel des Spiels
const Config = preload("res://scripts/config.gd")
const Profiles = preload("res://scripts/mission/profiles.gd")
const GroundSurface = preload("res://scripts/world/ground_surface.gd")
const SurfacePaint = preload("res://scripts/world/surface_paint.gd")
const Levels = preload("res://scripts/world/levels.gd")
const FreeformRuntime = preload("res://scripts/world/freeform/freeform_runtime.gd")   # E4a (2026-11-23): S11 Flächenklasse (freie Karte)

const TAC_GRAPH_PATH := "res://scripts/ai/tac_graph.gd"
const MP_LAYER_PATH := "res://scripts/net/mp_layer.gd"
const CACHE_DIR := "ai_cache"
const CACHE_MAGIC := "SW2T"
const CACHE_HEAD := 28               # Magie 4 + Fassung 4 + Länge 4 + md5 16

const VERSION := 3                   # VS PC 1.0 (E3) (2026-11-23): 2 = Engstellen neu + Stufe 2 (S7/S8/tt/Punkte); E4a (2026-11-23): 3 = S7-Ort, S11, THIRD
const CELL := 2.0                    # Laufraster (m)
const LAYER_GAP := 2.0               # neue Schicht ab |Δy| > 2 m (Brücken über Straßen)
const STEP_MAX := 0.6                # Höhensprung zwischen Nachbarzellen (zusätzlich zum Hang, siehe _link_layers)
const SEED_CELLS := 8                # 16-m-Saat (Zellen je Quadrat)
const PLACE_SQUARES := 2             # Orte höchstens 2 × 2 Quadrate = 32 × 32 m
const CHOKE_M := 6.0                 # Ortskante als Engstelle: Übergang höchstens so breit (VS PC 1.0 (E3): 6 statt 3 m)
# VS PC 1.0 (E3) (2026-11-23), 9.1 (d): Hals-Engstellen
const NECK_CELLS := 2                # Hals: Lauf höchstens so viele Zellen (≤ 4 m)
const NECK_CROSS := 3                # ... quer dazu mindestens so viele (Durchgang, keine Sackgasse)
const NECK_MIN_CELLS := 2            # kleinere Komponenten verworfen
const NECK_MIN_DEPTH := 2            # ... ebenso nur eine Zelle tiefe (Lücke zwischen zwei Pfosten, kein Durchgang)
const NECK_PIECE_M := 12.0           # lange Komponenten in Stücke höchstens so lang (entlang des Durchgangs)
const NECK_MAX := 80
const CHOKE_PORTAL_KINDS := ["DOOR", "KIOSK", "TUNNEL", "BRIDGE", "GATE"]
# VS PC 1.0 (E3) (2026-11-23), 9.1: Stufe 2 (sight_step)
const SIGHT_M := 32.0                # Sichtweite am Boden (= MatchVersus.FOG_RANGE)
## E4a (2026-11-23), Vertrag 2 (7): Ort ≠ Punkt – ein Ort ist bis 32 × 32 m groß, verglichen werden nur seine Anker; S7 rechnet
## die Nebelregel darum mit SIGHT_M + ORT_SLACK_M (Nachbarorte genau auf der Schwelle, 32,04 m, galten sonst als unsichtbar)
const ORT_SLACK_M := 3.0
const FAN_DIRS := 16                 # = TacGraph.FAN_DIRS
const SQ_REACH := 11.32              # Deckungssuche je 16-m-Quadrat: halbe Diagonale
const COVER_MIN_H := 1.25            # hohe Deckung (npc_tactics); lose Kisten 0,8 m zählen nicht
const COVER_GAP := 0.55              # Platz so weit vor der Deckung (Körper + Rand)
const COVER_MAX := 400
const WALL_STEP := 8.0               # Wandplätze alle so viele Meter
const WALL_ANG_DEG := 85.0           # Wand: Halbebene (knapp unter 90°, parallel zur Wand schützt sie nicht)
const WALL_H := 3.0                  # Höhe einer Hauswand als Deckung (mindestens eine Etage)
const COVER_DEDUP_M := 1.5           # Plätze näher beieinander zählen einmal
const COVER_WALK_DY := 1.5           # Platz: begehbare Schicht höchstens so weit über/unter der Deckung
const SIGHT_CAP_MS := 600            # Rückfall ohne mp_tuning (BOT_PERF.sight_cap_ms)
const TT_NODES_MAX := 400            # Rückfall ohne mp_tuning (BOT_PERF.tt_nodes_max)
const ENCOUNTER_M := 32.0
const REGROUP_MIN_M := 25.0
const REGROUP_MAX_M := 40.0
const REGROUP_COVER_M := 6.0         # Deckung für 4 Agenten: Summe der Plätze so nah (PROP 1, WALL/CORNER 2)
const REGROUP_COVER_SUM := 2         # E4a (2026-11-23), Vertrag 2 (7): ≥ 2 genügt (vorher 4 – TYCHO hatte 0 REGROUP)
const REGROUP_PER_POINT := 2
const REGROUP_FB_MIN_M := 20.0       # E4a (2026-11-23): Rückfall „kleinste Einsehbarkeit“ 20–45 m vor dem Anmarschpunkt
const REGROUP_FB_MAX_M := 45.0
const REGROUP_RELAX_M := 60.0        # ... hat die Basis danach noch keinen Punkt: jeder frühere Ort so nah
const FALLBACK_BACK_S := 3.0         # FALLBACK: so viel früher erreichbar als die Front
const FALLBACK_COVER_M := 8.0
const FALLBACK_PER_FRONT := 2
const FALLBACK_NEAR_M := 60.0        # ... höchstens so weit von der Front
const FALLBACK_RELAX_M := 90.0       # E4a (2026-11-23): ohne Ort mit 3 s Vorsprung jeder frühere Ort so nah („je Front ≥ 1“)
const WEAK_PENALTY := 1.0            # E4a (2026-11-23): Wert der Rückfall-Punkte liegt so viel unter dem der Deckungspunkte
# E4a (2026-11-23), Vertrag 5.1: THIRD (Drittpartei) je ungeordnetem Basispaar
const TP_THIRD := 5                  # = TacGraph.TP_THIRD
const THIRD_RADIUS_M := 40.0         # Orte so nah am ENCOUNTER (= BOT_FIXED.third_radius_m)
const THIRD_LATE_S := 10.0           # dritte Basis dort höchstens so viel nach dem Treffen
const THIRD_PER_PAIR := 4
const THIRD_COVER_M := 6.0           # Deckung um den Ort (Wert: Deckung − Einsehbarkeit)
# E4a (2026-11-23), Vertrag 5.1: S11 Öffentlichkeit und Gefahr (statisch)
const S11_STRIDE := 3                # Probe jede 3. Zelle in x und z (6 m) – die Rechenzeit bleibt ≤ 15 ms
const PUB_PAVED := 0.6               # Gehweg, Pflaster, Fahrbahn, Steg/Brücke über anderem Boden
const PUB_OPEN := 0.3                # Rasen, Erde (Park, offen)
const PUB_YARD := 0.1                # offener Boden der freien Karte zwischen den Häusern (Hinterhof, Gasse – Passanten meiden ihn)
const PUB_WATER := 0.05
const PUB_NEAR := 0.3                # dazu ≤ PUB_NEAR_M an Türen öffentlicher Häuser/Läden und an Straßenszenen
const PUB_NEAR_M := 12.0
const PUB_IN_PUBLIC := 0.4           # Haus-Ebene eines öffentlichen Hauses
const PUB_IN_PRIVATE := 0.0          # ... eines Privathauses (hinein = Einbruch → Gefahr)
const PUB_DECK := 0.3                # Deck (begehbares Objekt)
const DANGER_WATER := 0.3            # × Wasseranteil (langsam, offen)
const DANGER_LANE := 0.2             # Schützengasse
const DANGER_BREAKIN := 0.5          # Haus-Ebene eines Privathauses
const LANE_M := 64.0                 # Schützengasse: Fächer eines Aussichtspunkts (Turmdach) mindestens so lang
const CLASS_OPEN := 0                # = GroundIndex.OPEN (freie Karte)
const MARKS_N := 0                   # E4a: Marken (mp.ai) liest erst E4b (8.7) – Zeile „AI: AUTO · 0 HINTS“
const HIDE_EXPO := 0.2               # Deckungsplatz mit cover_hides und so wenig Einsehbarkeit
const HIDE_GF_EXPO := 0.3            # Erdgeschoss ≤ INDOOR_SIGHT hinter einer Tür, Einsehbarkeit höchstens
const HIDE_MAX := 40
const OVERWATCH_FAN_M := 25.0
const OVERWATCH_ROUTES := 2
const OVERWATCH_MAX := 20
const TP_ENCOUNTER := 0              # = TacGraph.TP_*
const TP_REGROUP := 1
const TP_FALLBACK := 2
const TP_HIDE := 3
const TP_OVERWATCH := 4
const C_PROP := 0                    # = TacGraph.C_*
const C_WALL := 1
const C_CORNER := 2
const MP_TUNING_PATH := "res://scripts/net/mp_tuning.gd"
const RUN_SPEED := Config.AGENT_SPEED   # gerannt 6,0 m/s
const WATER_PACE := 0.5              # Spiegel von GroundSurface.PACE[WATER]
const HOUSES_MAX := 60
const HOUSE_LEVEL_BONUS := 30.0      # Rangfolge: je senkrechter Eigenschaft (Etagen, Dach, Keller) so viele Meter näher
const DOOR_OUT := 1.5                # Türpunkt so weit vor die Fassade, dort liegt der Ort draußen
const KIOSK_S := 4.0                 # Treppe des Kiosks hinunter/hinauf (s, *geschätzt*)
const FRONT_S := 5.0
const INTERCEPT_S := 3.0
const FLANK_SHARE := 0.30            # Flanken teilen höchstens so viel mit dem Hauptweg
const FLANK_PENALTY := 4.0           # Kanten schon gefundener Wege so viel teurer
const PROBES_MAX := 50
const PROBE_SNAP := 3.0              # NavMesh-Weg muss so nah an Start und Ziel beginnen/enden
const POINTS_MAX := 64               # VEHICLE/FLYER höchstens so viele Punkte
const ABORT_US := 3000000            # > 3 s → Stufe 0
const GRID_MAX := 4000000            # Zellen höchstens (2000 × 2000 = 4 km Kante)

# Spiegel der Konstanten von tac_graph.gd (per load() geladen – dessen Konstanten gibt es beim Parsen hier nicht)
const F_WALK := 1
const F_WATER := 2
const F_STEEP := 4
const N_PLACE := 0
const N_LEVEL := 1
const N_DECK := 2
const K_WALK := 0
const K_DOOR := 1
const K_LIFT := 2
const K_KIOSK := 3
const K_TUNNEL := 4
const K_BRIDGE := 5
const K_DECK := 6
const K_GATE := 7
const K_VEHICLE := 9
const K_FLYER := 10
const KIND_WORDS := ["WALK", "DOOR", "LIFT", "KIOSK", "TUNNEL", "BRIDGE", "DECK", "GATE", "SWITCH", "VEHICLE", "FLYER"]
const RULE_SKIP_DO := ["sound", "message", "music", "wait", "timer", "flag", "cutscene", "win", "fail", "objective"]

var _st := {}
var _t0 := 0
var _tac: GDScript = null
var _g: Object = null                # TacGraph im Bau
# Quellen
var _nav: Node = null
var _regions: Array = []             # NavigationRegion3D draußen (enabled + ROAD)
var _obj_regions := {}               # Objekt-Bit -> NavigationRegion3D (Decks, Tore)
var _deck_links: Array = []          # NavigationLink3D "DeckLink_*"
var _nav_numbers := ""
# S1: Raster und Schichten (Felder statt Parameter – Packed-Arrays kämen sonst als Kopie in die Hilfen)
var _ox := 0.0
var _oz := 0.0
var _gw := 0
var _gh := 0
var _cf := PackedInt32Array()        # Zelle -> erste Schicht
var _ly := PackedFloat32Array()      # Schicht -> Höhe
var _ln := PackedInt32Array()        # Schicht -> nächste Schicht derselben Zelle
var _lc := PackedInt32Array()        # Schicht -> Zelle
var _lfl := PackedByteArray()        # Schicht -> Bits
var _lgr := PackedFloat32Array()     # Schicht -> Steigung (tan) der Ebene
var _nb := PackedInt32Array()        # Schicht × 4 (+x, −x, +z, −z) -> Nachbarschicht
var _lcomp := PackedInt32Array()
var _lplace := PackedInt32Array()
# S2: Orte
var _place_n := PackedInt32Array()
var _place_water := PackedInt32Array()
var _place_sum := PackedVector3Array()
var _place_anchor := PackedVector3Array()
var _place_comp := PackedInt32Array()
# Graph im Bau
var _np := PackedVector3Array()
var _nk := PackedByteArray()
var _ns := PackedInt32Array()
var _nc := PackedInt32Array()
var _nh := PackedInt32Array()
var _ea := PackedInt32Array()
var _eb := PackedInt32Array()
var _et := PackedFloat32Array()
var _el := PackedFloat32Array()
var _ek := PackedByteArray()
var _ew := PackedFloat32Array()
var _ec := PackedInt32Array()
var _eo := PackedByteArray()
var _houses: Array = []
var _portals: Array = []
var _rules: Array = []
var _house_of := {}                  # Entry -> Haus-Index (nur gelesene Häuser)
# --- VS PC 1.0 (E3) (2026-11-23), 9.1: Stufe 2 (sight_step) ---
var _main: Node = null
var _cache_file := ""
var _fin := false                    # sight_step fertig (level 2), aufgegeben oder nichts zu tun
var _ph := 0                         # 0 Beginn, 1 S7 Paare, 2 S7 Fächer, 3 S8 Objekte/Häuser, 4 S8 Plätze, 5 Zeittafel, 6 Punkte, 7 Abschluss
var _pi := 0                         # Laufindex der Phase
var _cpu_us := 0                     # Rechenzeit aller Scheiben
var _w0 := 0                         # Wanduhr: Beginn der ersten Scheibe (usec)
var _cap_us := SIGHT_CAP_MS * 1000
var _tt_max := TT_NODES_MAX
var _space: PhysicsDirectSpaceState3D = null
var _ray: PhysicsRayQueryParameters3D = null
var _props: Object = null
var _interiors: Object = null
var _rays := 0
# Daten des Graphen (Kopien der Felder, auch beim Cache-Treffer)
var _n2 := 0
var _wp := PackedVector3Array()      # Knotenlagen
var _wk := PackedByteArray()         # Knotenarten
var _eye := PackedVector3Array()
var _lift := PackedFloat32Array()
var _fac := PackedFloat32Array()
var _indoor := PackedByteArray()     # 1 = Haus-Ebene GF/UP/B1/B2 (Sicht nur nah)
var _rcf := PackedInt32Array()       # Laufraster des Graphen (für die Deckungsplätze)
var _rly := PackedFloat32Array()
var _rln := PackedInt32Array()
var _rlf := PackedByteArray()
var _rox := 0.0
var _roz := 0.0
var _rgw := 0
var _rgh := 0
# S7
var _va := PackedInt32Array()        # gerichtete Sichtpaare a → b (in Bearbeitungsfolge, je Zeile aufsteigend)
var _vb := PackedInt32Array()
var _cand := PackedInt32Array()      # je Knoten: so viele Knoten erreichen ihn mit ihrer Sichtweite
var _seenby := PackedInt32Array()    # ... und sehen ihn wirklich
var _fan := PackedByteArray()
var _reach := PackedFloat32Array()
var _expo := PackedFloat32Array()
# S8
var _sqp := PackedVector3Array()     # Abfragepunkte je 16-m-Quadrat
var _tmp: Array = []
var _prop_seen := {}                 # Objekt-ID -> true
var _pr_pos := PackedVector3Array()  # gefundene Deckungsobjekte: Fußpunkt, Radius, Höhe
var _pr_r := PackedFloat32Array()
var _pr_h := PackedFloat32Array()
var _house_seen := {}                # Schlüssel der Grundrissmitte -> true
var _fp: Array = []                  # gefundene Grundrisse [Mitte, halbe Maße, Gier]
# Zeittafel
var _tt := PackedFloat32Array()
# E4a (2026-11-23), 5.1: S11
var _map_city := ""                  # mp.defaults.city der Karte ("off" = ohne Stadt → Öffentlichkeit 0)
var _rlp := PackedInt32Array()       # lay_place des Graphen
var _s11_on := false
var _pub_sum := PackedFloat32Array() # je Knoten: Summe der Proben
var _pub_cnt := PackedInt32Array()   # ... Zahl der Proben
var _near := PackedByteArray()       # je Zelle: 1 = ≤ PUB_NEAR_M an einer öffentlichen Tür/Straßenszene (nur Probezellen)
var _spots := PackedVector2Array()   # öffentliche Türen und Straßenszenen (x, z)
var _gi: Variant = null              # GroundIndex der freien Karte (null = Rasterstadt)
var _hq_read := false
var _weak_r := 0                     # REGROUP aus dem Rückfall
var _weak_f := 0                     # FALLBACK aus „Sicht brechen“


# ==============================================================================
#  SCHNITTSTELLE
# ==============================================================================

## Liest die Karte (S1–S6 oder Cache) und liefert den TacGraph – null ohne mp-Ebene, bei Fehler oder > 3 s (stats().level 0).
## opts: {"cache": false} schaltet den Cache ab.
func run(main: Node, opts := {}) -> Object:
	_t0 = Time.get_ticks_usec()
	_st = {"version": VERSION, "cache": "off", "key": "", "s1_ms": 0.0, "s2_ms": 0.0, "s35_ms": 0.0, "s6_ms": 0.0, "total_ms": 0.0,
		"cells": 0, "layers": 0, "walkable": 0, "components": 0, "places": 0, "chokes": 0, "houses": 0, "portals": 0, "paths": 0,
		"probes": 0, "calib": 1.0, "level": 0, "error": "", "why": "", "fallback": false, "bases": 0, "line": "",
		# VS PC 1.0 (E3) (2026-11-23), 9.1: Engstellen neu und Stufe 2
		"chokes_walk": 0, "chokes_neck": 0, "chokes_portal": 0, "s7_ms": 0.0, "s8_ms": 0.0, "tt_ms": 0.0, "tp_ms": 0.0,
		"rays": 0, "covers": 0, "tt_nodes": 0, "tp_encounter": 0, "tp_regroup": 0, "tp_fallback": 0, "tp_hide": 0,
		"tp_overwatch": 0, "s78_cpu_ms": 0.0, "s78_wall_ms": 0.0, "s78_failed": false,
		"s78_retry": false,   # MP-PRÜFUNG (2026-11-30): alter Cache-Vermerk s78_failed wird neu gerechnet
		# E4a (2026-11-23), Vertrag 5.1 / 7.6
		"s6_pairs": 0, "s11_ms": 0.0, "public_mean": 0.0, "hq_zones": 0, "tp_third": 0, "third_ms": 0.0, "regroup_n": [],
		"fallback_n": [], "regroup_weak": 0, "fallback_weak": 0, "s11_lanes": 0, "s11_spots": 0, "marks_n": MARKS_N,
		"marks_warn": [], "hints": "AUTO", "map_city": "", "line_e4a": ""}
	_main = main
	if main == null or not is_instance_valid(main):
		return _fail("NO MAIN")
	var mission: Variant = main.get("mission")
	var mp_script: Variant = load(MP_LAYER_PATH) if ResourceLoader.exists(MP_LAYER_PATH) else null
	var mp: Variant = (mp_script as Script).call("of", mission) if mp_script is Script and mission is Dictionary else {}
	if not (mp is Dictionary) or (mp as Dictionary).is_empty():
		_st["why"] = "NO MP LAYER"
		return _finish(null)
	# E4a (2026-11-23), 5.1: Stadtstufe der KARTE (nicht der Partie) – ohne Stadt ist die Öffentlichkeit 0
	var dfl: Variant = (mp as Dictionary).get("defaults")
	_map_city = str((dfl as Dictionary).get("city", "")) if dfl is Dictionary else ""
	_st["map_city"] = _map_city
	var tac: Variant = load(TAC_GRAPH_PATH) if ResourceLoader.exists(TAC_GRAPH_PATH) else null
	if not (tac is GDScript):
		return _fail("NO TAC GRAPH SCRIPT")
	_tac = tac
	_nav = main.get("navigation") as Node
	if _nav == null or not is_instance_valid(_nav):
		return _fail("NO NAVIGATION")
	_collect_nav()
	if _regions.is_empty():
		return _fail("NO OUTDOOR NAVMESH")
	var path := str(main.get("mission_path"))
	var map_md5 := FileAccess.get_md5(path) if path != "" and FileAccess.file_exists(path) else ""
	var key := (path + "|" + map_md5 + "|" + str(VERSION) + "|" + _nav_numbers).md5_text()
	_st["key"] = key
	var cache_file := ""
	if bool(opts.get("cache", true)) and str(Profiles.root) != "":
		cache_file = str(Profiles.root).path_join(CACHE_DIR).path_join(key + ".bin")
		_cache_file = cache_file   # VS PC 1.0 (E3) (2026-11-23): sight_step schreibt den Cache nach Stufe 2 neu
		var hit := _cache_load(cache_file, key)
		if hit != null:
			_st["cache"] = "hit"
			_g = hit   # VS PC 1.0 (E3): Stufe 2 arbeitet auf dem Treffer weiter (level 1 ohne Vermerk)
			_count(hit)
			return _finish(hit)
		_st["cache"] = "miss" if str(_st["cache"]) == "off" else str(_st["cache"])
	_g = _tac.new()
	_g.set("key", key)
	var t := Time.get_ticks_usec()
	var err := _s1()
	_st["s1_ms"] = (Time.get_ticks_usec() - t) / 1000.0
	if err != "":
		return _fail(err)
	if _late():
		return _fail("TIMEOUT S1")
	t = Time.get_ticks_usec()
	err = _s2()
	_st["s2_ms"] = (Time.get_ticks_usec() - t) / 1000.0
	if err != "":
		return _fail(err)
	if _late():
		return _fail("TIMEOUT S2")
	t = Time.get_ticks_usec()
	_s35(main, mission as Dictionary)
	_commit_graph()
	_portal_chokes()   # VS PC 1.0 (E3) (2026-11-23), 9.1 (d) (3)
	_st["s35_ms"] = (Time.get_ticks_usec() - t) / 1000.0
	if _late():
		return _fail("TIMEOUT S3-S5")
	t = Time.get_ticks_usec()
	_s6(main, mission as Dictionary, mp as Dictionary, mp_script as Script)
	_st["s6_ms"] = (Time.get_ticks_usec() - t) / 1000.0
	if _late():
		return _fail("TIMEOUT S6")
	_g.set("level", 1)
	_count(_g)
	if cache_file != "" and not _cache_save(cache_file, _g):
		_st["cache"] = "error"
	return _finish(_g)


func stats() -> Dictionary:
	return _st.duplicate(true)


## VS PC 1.0 (E3) (2026-11-23), 9.1 – STUFE 2 in Scheiben (main: je Bild ein Aufruf mit BOT_PERF.slice_us, dazwischen ein Bild warten,
## höchstens reader_wall_ms Wanduhr). Rechnet S7, S8, Zeittafel und taktische Punkte auf dem Graphen aus run() (auch dem Cache-Treffer).
## true = fertig (level 2, Cache neu) oder aufgegeben (level bleibt 1, why gesetzt) oder nichts zu tun (kein Graph, Treffer mit
## level 2); false = weiter im nächsten Bild. Rechenzeit > sight_cap_ms → aufgegeben (s78_failed nur im Graphen; MP-PRÜFUNG
## (2026-11-30): kein Cache-Vermerk mehr, ein Treffer mit altem Vermerk rechnet neu).
func sight_step(budget_us: int) -> bool:
	if _fin:
		return true
	var t0 := Time.get_ticks_usec()
	if _w0 == 0:
		_w0 = t0
	if _ph == 0:
		if not _s78_begin():
			_fin = true
			_read_hq_zones()   # E4a (2026-11-23): Zentralen auch beim Treffer mit level 2 (nur Speicher)
			_finish_line()
			return true
		_ph = 1
	var budget := maxi(budget_us, 500)
	while not _fin and Time.get_ticks_usec() - t0 < budget:
		var ph := _ph
		var u0 := Time.get_ticks_usec()
		match _ph:
			1:
				_s7_pairs(t0, budget)
			2:
				_s7_fans(t0, budget)
			3:
				_s8_collect(t0, budget)
			4:
				_s8_places()
			5:
				_tt_rows(t0, budget)
			6:
				_s11_step(t0, budget)   # E4a (2026-11-23), 5.1: S11 in Scheiben
			7:
				_tp_all()
			_:
				_s78_commit()
		var key := "s7_ms" if ph <= 2 else ("s8_ms" if ph <= 4 else ("tt_ms" if ph == 5 else ("s11_ms" if ph == 6 else "tp_ms")))
		_st[key] = float(_st[key]) + (Time.get_ticks_usec() - u0) / 1000.0
	_cpu_us += Time.get_ticks_usec() - t0
	_st["s78_cpu_ms"] = snappedf(_cpu_us / 1000.0, 0.01)
	_st["s78_wall_ms"] = snappedf((Time.get_ticks_usec() - _w0) / 1000.0, 0.1)
	if not _fin and _cpu_us > _cap_us:
		_s78_give_up("S7-S8 OVER %d MS" % (_cap_us / 1000))
	if _fin:
		_read_hq_zones()   # E4a (2026-11-23): auch nach Aufgabe – die Gefahr der Zentralen braucht nur die Knoten
		_finish_line()
	return _fin


# ==============================================================================
#  QUELLEN
# ==============================================================================

## Ein Durchgang über die Kinder der Navigation: Außenregionen (enabled + ROAD-Bit, Polygon- und Eckenzahl für den Cache-Schlüssel –
## kein Durchlauf über Ecken), Objekt-Regionen (Decks, Tore) und die Deck-Zugänge. Innenraum-Regionen zählen nicht (ihre Polygone
## wechseln beim ersten Betreten, city_navigation.gd:176-190).
func _collect_nav() -> void:
	var parts: Array = []
	for c in _nav.get_children():
		if c is NavigationRegion3D:
			var r := c as NavigationRegion3D
			if r.navigation_mesh == null:
				continue
			if r.enabled and (r.navigation_layers & Config.NAV_LAYER_ROAD) != 0:
				_regions.append(r)
				parts.append("%s:%d:%d" % [r.name, r.navigation_mesh.get_polygon_count(), r.navigation_mesh.get_vertices().size()])
			elif (r.navigation_layers & Config.NAV_LAYER_OBJECTS) != 0:
				_obj_regions[r.navigation_layers] = r
		elif c is NavigationLink3D and String(c.name).begins_with("DeckLink_"):
			_deck_links.append(c)
	_nav_numbers = ",".join(parts)


# ==============================================================================
#  S1 LAUFRASTER
# ==============================================================================

func _s1() -> String:
	var world: Array = []
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for r in _regions:
		var region := r as NavigationRegion3D
		var xf := region.global_transform
		var v := region.navigation_mesh.get_vertices()
		var w := PackedVector3Array()
		w.resize(v.size())
		for i in v.size():
			var p: Vector3 = xf * v[i]
			w[i] = p
			lo.x = minf(lo.x, p.x)
			lo.y = minf(lo.y, p.z)
			hi.x = maxf(hi.x, p.x)
			hi.y = maxf(hi.y, p.z)
		world.append(w)
	if lo.x > hi.x:
		return "EMPTY NAVMESH"
	_ox = floorf(lo.x / CELL) * CELL - CELL
	_oz = floorf(lo.y / CELL) * CELL - CELL
	_gw = int(ceilf((hi.x - _ox) / CELL)) + 2
	_gh = int(ceilf((hi.y - _oz) / CELL)) + 2
	if _gw * _gh > GRID_MAX:
		return "MAP TOO LARGE"
	_cf.resize(_gw * _gh)
	_cf.fill(-1)
	for ri in _regions.size():
		var nm := (_regions[ri] as NavigationRegion3D).navigation_mesh
		var w: PackedVector3Array = world[ri]
		for pi in nm.get_polygon_count():
			var poly := nm.get_polygon(pi)
			for k in range(1, poly.size() - 1):
				_raster_tri(w[poly[0]], w[poly[k]], w[poly[k + 1]])
	var n := _ly.size()
	if n == 0:
		return "NO WALKABLE CELLS"
	# Begehbar = nicht zu steil; Wasser nur für die unterste Schicht einer Zelle. Wasser kommt in ground_surface nur aus der Bemalung
	# (SurfacePaint) – ohne bemaltes Wasser keine Abfrage je Zelle.
	var water := SurfacePaint.has_water
	var walkable := 0
	var used := 0
	for ci in _cf.size():
		var l := _cf[ci]
		if l < 0:
			continue
		used += 1
		var low := l
		while l >= 0:
			if (_lfl[l] & F_STEEP) == 0:
				_lfl[l] |= F_WALK
				walkable += 1
			if _ly[l] < _ly[low]:
				low = l
			l = _ln[l]
		if water and (_lfl[low] & F_WALK) != 0:
			var x := _ox + (float(ci % _gw) + 0.5) * CELL
			var z := _oz + (float(ci / _gw) + 0.5) * CELL
			if GroundSurface.kind_at(x, z) == GroundSurface.WATER:
				_lfl[low] |= F_WATER
	_st["cells"] = used
	_st["layers"] = n
	_st["walkable"] = walkable
	_g.set("counts", {"cells": used, "layers": n, "walkable": walkable})
	_link_layers()
	_st["components"] = _flood_components()
	return ""


## Ein Dreieck in Zeilen rastern: je Zellzeile das x-Intervall auf der Zeilenmitte, je Zellmitte darin eine Probe mit der Höhe der Ebene
func _raster_tri(a: Vector3, b: Vector3, c: Vector3) -> void:
	var n := (b - a).cross(c - a)
	if absf(n.y) < 1.0e-6:
		return
	var ny := absf(n.y) / n.length()
	var steep := ny < Config.WALK_MIN_NORMAL_Y
	var gx := -n.x / n.y
	var gz := -n.z / n.y
	var grade := sqrt(gx * gx + gz * gz)
	var zmin := minf(a.z, minf(b.z, c.z))
	var zmax := maxf(a.z, maxf(b.z, c.z))
	var j0 := maxi(int(ceilf((zmin - _oz) / CELL - 0.5)), 0)
	var j1 := mini(int(floorf((zmax - _oz) / CELL - 0.5)), _gh - 1)
	for j in range(j0, j1 + 1):
		var zc := _oz + (float(j) + 0.5) * CELL
		var x_lo := INF
		var x_hi := -INF
		for e in 3:
			var p := a if e == 0 else (b if e == 1 else c)
			var q := b if e == 0 else (c if e == 1 else a)
			var dz := q.z - p.z
			if absf(dz) < 1.0e-6:
				if absf(p.z - zc) < 1.0e-6:
					x_lo = minf(x_lo, minf(p.x, q.x))
					x_hi = maxf(x_hi, maxf(p.x, q.x))
				continue
			var tt := (zc - p.z) / dz
			if tt < 0.0 or tt > 1.0:
				continue
			var x := p.x + tt * (q.x - p.x)
			x_lo = minf(x_lo, x)
			x_hi = maxf(x_hi, x)
		if x_lo > x_hi:
			continue
		var i0 := maxi(int(ceilf((x_lo - _ox) / CELL - 0.5)), 0)
		var i1 := mini(int(floorf((x_hi - _ox) / CELL - 0.5)), _gw - 1)
		var row := j * _gw
		for i in range(i0, i1 + 1):
			var xc := _ox + (float(i) + 0.5) * CELL
			_sample(row + i, a.y + gx * (xc - a.x) + gz * (zc - a.z), steep, grade)


## Probe in die Schichtliste der Zelle: Schicht mit |Δy| ≤ LAYER_GAP → die höhere Ebene gilt, sonst neue Schicht
func _sample(ci: int, y: float, steep: bool, grade: float) -> void:
	var l := _cf[ci]
	while l >= 0:
		if absf(_ly[l] - y) <= LAYER_GAP:
			if y > _ly[l]:
				_ly[l] = y
				_lfl[l] = F_STEEP if steep else 0
				_lgr[l] = grade
			return
		l = _ln[l]
	_ly.append(y)
	_ln.append(_cf[ci])
	_lc.append(ci)
	_lfl.append(F_STEEP if steep else 0)
	_lgr.append(grade)
	_cf[ci] = _ly.size() - 1


## Nachbarschichten (+x/−x/+z/−z): begehbar und Höhenunterschied ≤ STEP_MAX + Hang (2 m Zelle × Steigung der steileren Ebene,
## höchstens 25°) – ein 25°-Hang hat auf 2 m schon 0,93 m Höhenunterschied ohne Sprung. Je Paar die nächste Höhe.
func _link_layers() -> void:
	var n := _ly.size()
	_nb.resize(n * 4)
	_nb.fill(-1)
	for l in n:
		if (_lfl[l] & F_WALK) == 0:
			continue
		var ci := _lc[l]
		var i := ci % _gw
		var j := ci / _gw
		for d in 2:
			var cn := -1
			if d == 0 and i + 1 < _gw:
				cn = ci + 1
			elif d == 1 and j + 1 < _gh:
				cn = ci + _gw
			if cn < 0:
				continue
			var best := -1
			var best_dy := INF
			var m := _cf[cn]
			while m >= 0:
				if (_lfl[m] & F_WALK) != 0:
					var dy := absf(_ly[m] - _ly[l])
					var allow := STEP_MAX + CELL * minf(maxf(_lgr[l], _lgr[m]), Config.WALK_MAX_GRADE)
					if dy <= allow and dy < best_dy:
						best_dy = dy
						best = m
				m = _ln[m]
			if best < 0:
				continue
			var fwd := 0 if d == 0 else 2
			var back := fwd + 1
			_nb[l * 4 + fwd] = best
			var old := _nb[best * 4 + back]
			if old < 0 or absf(_ly[old] - _ly[best]) > best_dy:
				_nb[best * 4 + back] = l


## Komponenten per Flutung über die Nachbarschichten; Rückgabe = Zahl der Komponenten
func _flood_components() -> int:
	var n := _ly.size()
	_lcomp.resize(n)
	_lcomp.fill(-1)
	var q := PackedInt32Array()
	q.resize(n)
	var comps := 0
	for s in n:
		if (_lfl[s] & F_WALK) == 0 or _lcomp[s] >= 0:
			continue
		var head := 0
		var tail := 0
		q[tail] = s
		tail += 1
		_lcomp[s] = comps
		while head < tail:
			var l := q[head]
			head += 1
			for d in 4:
				var m := _nb[l * 4 + d]
				if m >= 0 and _lcomp[m] < 0:
					_lcomp[m] = comps
					q[tail] = m
					tail += 1
		comps += 1
	return comps


# ==============================================================================
#  S2 ORTE UND ENGSTELLEN
# ==============================================================================

func _s2() -> String:
	var n := _ly.size()
	var sqw := (_gw + SEED_CELLS - 1) / SEED_CELLS
	# 1. Saat: Flutung je 16-m-Quadrat und Komponente (Zellen zeilenweise, damit die Saaten räumlich geordnet entstehen)
	var lseed := PackedInt32Array()
	lseed.resize(n)
	lseed.fill(-1)
	var seed_sq := PackedInt32Array()
	var seed_comp := PackedInt32Array()
	var q := PackedInt32Array()
	q.resize(n)
	for ci in _cf.size():
		var s := _cf[ci]
		while s >= 0:
			if (_lfl[s] & F_WALK) != 0 and lseed[s] < 0:
				var sid := seed_sq.size()
				var sq := (ci % _gw) / SEED_CELLS + ((ci / _gw) / SEED_CELLS) * sqw
				seed_sq.append(sq)
				seed_comp.append(_lcomp[s])
				var head := 0
				var tail := 1
				q[0] = s
				lseed[s] = sid
				while head < tail:
					var l := q[head]
					head += 1
					for d in 4:
						var m := _nb[l * 4 + d]
						if m < 0 or lseed[m] >= 0:
							continue
						var cm := _lc[m]
						if (cm % _gw) / SEED_CELLS + ((cm / _gw) / SEED_CELLS) * sqw != sq:
							continue
						lseed[m] = sid
						q[tail] = m
						tail += 1
			s = _ln[s]
	var seeds := seed_sq.size()
	if seeds == 0:
		return "NO SEEDS"
	# 2. Nachbarschaft der Saaten
	var seed_nb: Array = []
	seed_nb.resize(seeds)
	for i in seeds:
		seed_nb[i] = []
	var seen := {}
	for l in n:
		var sl := lseed[l]
		if sl < 0:
			continue
		for dd in 2:
			var m := _nb[l * 4 + dd * 2]
			if m < 0 or lseed[m] == sl:
				continue
			var sm := lseed[m]
			var k := mini(sl, sm) * 1048576 + maxi(sl, sm)
			if seen.has(k):
				continue
			seen[k] = true
			(seed_nb[sl] as Array).append(sm)
			(seed_nb[sm] as Array).append(sl)
	for i in seeds:
		(seed_nb[i] as Array).sort()
	# 3. Verschmelzen bis 2 × 2 Quadrate (32 m), nur innerhalb einer Komponente
	var seed_place := PackedInt32Array()
	seed_place.resize(seeds)
	seed_place.fill(-1)
	var places := 0
	for s in seeds:
		if seed_place[s] >= 0:
			continue
		var p := places
		places += 1
		seed_place[s] = p
		var x0 := seed_sq[s] % sqw
		var x1 := x0
		var z0 := seed_sq[s] / sqw
		var z1 := z0
		var open := PackedInt32Array([s])
		var oi := 0
		while oi < open.size():
			var t := open[oi]
			oi += 1
			for cv in (seed_nb[t] as Array):
				var c := int(cv)
				if seed_place[c] >= 0 or seed_comp[c] != seed_comp[s]:
					continue
				var cx := seed_sq[c] % sqw
				var cz := seed_sq[c] / sqw
				if maxi(x1, cx) - mini(x0, cx) + 1 > PLACE_SQUARES or maxi(z1, cz) - mini(z0, cz) + 1 > PLACE_SQUARES:
					continue
				x0 = mini(x0, cx)
				x1 = maxi(x1, cx)
				z0 = mini(z0, cz)
				z1 = maxi(z1, cz)
				seed_place[c] = p
				open.append(c)
	if places < 2 and seeds >= 2:
		# Rückfall: das 16-m-Sektorraster mit Flutfüllung (jede Saat ein Ort)
		_st["fallback"] = true
		for s in seeds:
			seed_place[s] = s
		places = seeds
	# 4. Orte: Zellen, Schwerpunkt, Wasser, Anker (Zelle am nächsten zum Schwerpunkt)
	_lplace.resize(n)
	_lplace.fill(-1)
	_place_n.resize(places)
	_place_n.fill(0)
	_place_water.resize(places)
	_place_water.fill(0)
	_place_sum.resize(places)
	_place_sum.fill(Vector3.ZERO)
	_place_comp.resize(places)
	_place_comp.fill(-1)
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for l in n:
		if lseed[l] < 0:
			continue
		var p := seed_place[lseed[l]]
		_lplace[l] = p
		var ci := _lc[l]
		var pos := Vector3(_ox + (float(ci % _gw) + 0.5) * CELL, _ly[l], _oz + (float(ci / _gw) + 0.5) * CELL)
		_place_n[p] += 1
		_place_sum[p] += pos
		_place_comp[p] = _lcomp[l]
		if (_lfl[l] & F_WATER) != 0:
			_place_water[p] += 1
		lo.x = minf(lo.x, pos.x)
		lo.y = minf(lo.y, pos.z)
		hi.x = maxf(hi.x, pos.x)
		hi.y = maxf(hi.y, pos.z)
	_place_anchor.resize(places)
	var best_d := PackedFloat32Array()
	best_d.resize(places)
	best_d.fill(INF)
	for l in n:
		var p := _lplace[l]
		if p < 0:
			continue
		var ci := _lc[l]
		var pos := Vector3(_ox + (float(ci % _gw) + 0.5) * CELL, _ly[l], _oz + (float(ci / _gw) + 0.5) * CELL)
		var c: Vector3 = _place_sum[p] / float(maxi(_place_n[p], 1))
		var d := Vector2(pos.x - c.x, pos.z - c.z).length_squared()
		if d < best_d[p]:
			best_d[p] = d
			_place_anchor[p] = pos
	var bounds := Rect2(lo, hi - lo)
	_g.set("bounds", bounds)
	for p in places:
		_np.append(_place_anchor[p])
		_nk.append(N_PLACE)
		_ns.append(_sector_of(_place_anchor[p], bounds))
		_nc.append(_place_n[p])
		_nh.append(-1)
	# 5. Kanten zwischen Orten (Übergänge zählen) und Engstellen
	var cross := {}
	for l in n:
		var pa := _lplace[l]
		if pa < 0:
			continue
		for dd in 2:
			var m := _nb[l * 4 + dd * 2]
			if m < 0:
				continue
			var pb := _lplace[m]
			if pb < 0 or pb == pa:
				continue
			var k := mini(pa, pb) * 1048576 + maxi(pa, pb)
			cross[k] = int(cross.get(k, 0)) + 1
	var chokes := PackedInt32Array()
	for k in cross.keys():
		var a := int(k) / 1048576
		var b := int(k) % 1048576
		var width := float(int(cross[k])) * CELL
		var meters := (_place_anchor[a] as Vector3).distance_to(_place_anchor[b])
		var pace := (_pace_of(a) + _pace_of(b)) * 0.5
		var e := _edge(a, b, meters / (RUN_SPEED * pace), meters, K_WALK, width)
		if width <= CHOKE_M:
			chokes.append(e)
	_g.set("chokes", chokes)
	_g.set("place_count", places)
	_st["places"] = places
	_st["chokes"] = chokes.size()
	_st["chokes_walk"] = chokes.size()   # VS PC 1.0 (E3) (2026-11-23): Ortskanten ≤ 6 m
	_necks()                              # VS PC 1.0 (E3) (2026-11-23), 9.1 (d) (1): Hals-Engstellen
	return ""


func _pace_of(p: int) -> float:
	var share := float(_place_water[p]) / float(maxi(_place_n[p], 1))
	return 1.0 - (1.0 - WATER_PACE) * share


## Sektor A–E (x, West → Ost) × 1–5 (z, Nord → Süd) als 0..24 (Buchstabe × 5 + Zahl − 1)
static func _sector_of(p: Vector3, b: Rect2) -> int:
	var sx := clampi(int(floorf((p.x - b.position.x) / maxf(b.size.x / 5.0, 0.001))), 0, 4)
	var sz := clampi(int(floorf((p.z - b.position.y) / maxf(b.size.y / 5.0, 0.001))), 0, 4)
	return sx * 5 + sz


## VS PC 1.0 (E3) (2026-11-23), 9.1 (d) (1) – HALS-ENGSTELLEN. Ursache E2: Engstelle war nur die Grenze zweier Orte mit genau EINEM
## Zellpaar (Artefakt der 16-m-Saat; enge Gassen innerhalb eines Orts zählten nie). Neu je begehbarer Schicht der Lauf in x und in z
## (Zellen derselben Schicht hintereinander, Nachbarn über _nb wie die Rasterkanten; Ende = nicht begehbar oder zu hoher Sprung):
## Hals = Lauf in einer Achse ≤ NECK_CELLS, quer dazu ≥ NECK_CROSS. 8-verbundene Hals-Schichten = Komponente; verworfen: < NECK_MIN_CELLS
## Zellen oder entlang des Durchgangs (Mehrheit der Zellen) nur < NECK_MIN_DEPTH Zellen tief. Längere Komponenten in gleich lange
## Stücke ≤ NECK_PIECE_M; je Stück die schmalste Zelle (bei Gleichstand die nächste an der Stückmitte, dann kleinster Zellindex) →
## choke_pts (Zellmitte, Schichthöhe), choke_w (Lauf × CELL), choke_place; die schmalsten zuerst, höchstens NECK_MAX.
## Zwei Durchgänge über die Schichten in Zellfolge (zeilenweise): −x/−z-Nachbarn liegen davor, +x/+z danach – O(Schichten).
func _necks() -> void:
	var n := _ly.size()
	var ord := PackedInt32Array()
	for ci in _cf.size():
		var l := _cf[ci]
		while l >= 0:
			if (_lfl[l] & F_WALK) != 0:
				ord.append(l)
			l = _ln[l]
	var lx := PackedInt32Array()
	lx.resize(n)
	lx.fill(0)
	var lz := lx.duplicate()
	var rx := lx.duplicate()
	var rz := lx.duplicate()
	for k in ord.size():
		var l := ord[k]
		var m := _nb[l * 4 + 1]
		if m >= 0:
			lx[l] = lx[m] + 1
		m = _nb[l * 4 + 3]
		if m >= 0:
			lz[l] = lz[m] + 1
	for k in range(ord.size() - 1, -1, -1):
		var l := ord[k]
		var m := _nb[l * 4]
		if m >= 0:
			rx[l] = rx[m] + 1
		m = _nb[l * 4 + 2]
		if m >= 0:
			rz[l] = rz[m] + 1
	var wid := PackedByteArray()      # 0 = keine Hals-Zelle, sonst kleinster Lauf (Zellen)
	wid.resize(n)
	wid.fill(0)
	var axis := PackedByteArray()     # Durchgang entlang 0 = x, 1 = z
	axis.resize(n)
	axis.fill(0)
	for l in ord:
		var run_x := lx[l] + rx[l] + 1
		var run_z := lz[l] + rz[l] + 1
		if run_x <= NECK_CELLS and run_z >= NECK_CROSS:
			wid[l] = run_x
			axis[l] = 1
		elif run_z <= NECK_CELLS and run_x >= NECK_CROSS:
			wid[l] = run_z
			axis[l] = 0
	var comp := PackedInt32Array()
	comp.resize(n)
	comp.fill(-1)
	var pieces: Array = []            # [Breite in Zellen, Zellindex, Schicht]
	var q := PackedInt32Array()
	var nc := 0
	for l0 in ord:
		if wid[l0] == 0 or comp[l0] >= 0:
			continue
		q.clear()
		q.append(l0)
		comp[l0] = nc
		var head := 0
		while head < q.size():
			var l := q[head]
			head += 1
			for d in 4:
				var m := _nb[l * 4 + d]
				if m < 0:
					continue
				if wid[m] != 0 and comp[m] < 0:
					comp[m] = nc
					q.append(m)
				if d < 2:   # Diagonalen: von ±x aus nach ±z
					for e in range(2, 4):
						var dm := _nb[m * 4 + e]
						if dm >= 0 and wid[dm] != 0 and comp[dm] < 0:
							comp[dm] = nc
							q.append(dm)
		_neck_pieces(q, wid, axis, pieces)
		nc += 1
	pieces.sort_custom(func(a: Array, b: Array) -> bool: return int(a[0]) < int(b[0]) or (int(a[0]) == int(b[0]) and int(a[1]) < int(b[1])))
	var pts := PackedVector3Array()
	var ws := PackedFloat32Array()
	var pl := PackedInt32Array()
	for pc in pieces:
		if pts.size() >= NECK_MAX:
			break
		var l := int(pc[2])
		var ci := _lc[l]
		pts.append(Vector3(_ox + (float(ci % _gw) + 0.5) * CELL, _ly[l], _oz + (float(ci / _gw) + 0.5) * CELL))
		ws.append(float(int(pc[0])) * CELL)
		pl.append(_lplace[l] if l < _lplace.size() else -1)
	_g.set("choke_pts", pts)
	_g.set("choke_w", ws)
	_g.set("choke_place", pl)
	_st["chokes_neck"] = pts.size()


## Stücke einer Hals-Komponente (cells = ihre Schichten) → pieces (siehe _necks)
func _neck_pieces(cells: PackedInt32Array, wid: PackedByteArray, axis: PackedByteArray, pieces: Array) -> void:
	if cells.size() < NECK_MIN_CELLS:
		return
	var on_z := 0
	for l in cells:
		on_z += int(axis[l])
	var along_z := on_z * 2 >= cells.size()
	var lo := 1 << 30
	var hi := -(1 << 30)
	for l in cells:
		var ci := _lc[l]
		var c := ci / _gw if along_z else ci % _gw
		lo = mini(lo, c)
		hi = maxi(hi, c)
	var depth := hi - lo + 1
	if depth < NECK_MIN_DEPTH:
		return
	var per := maxi(1, int(NECK_PIECE_M / CELL))
	var count := (depth + per - 1) / per
	var step := float(depth) / float(count)
	for s in count:
		var a0 := float(lo) + step * float(s)
		var a1 := float(lo) + step * float(s + 1)
		var mid := (a0 + a1 - 1.0) * 0.5
		var best := -1
		var best_w := 1 << 30
		var best_d := INF
		for l in cells:
			var ci := _lc[l]
			var c := float(ci / _gw if along_z else ci % _gw)
			if c < a0 or c >= a1:
				continue
			var w := int(wid[l])
			var dd := absf(c - mid)
			if w < best_w or (w == best_w and (dd < best_d or (dd == best_d and ci < _lc[best]))):
				best = l
				best_w = w
				best_d = dd
		if best >= 0:
			pieces.append([best_w, _lc[best], best])


## VS PC 1.0 (E3) (2026-11-23), 9.1 (d) (3): Portale DOOR/KIOSK/TUNNEL/BRIDGE/GATE als Engstellen (Indizes in portals)
func _portal_chokes() -> void:
	var cp := PackedInt32Array()
	for i in _portals.size():
		var pd: Variant = _portals[i]
		if pd is Dictionary and CHOKE_PORTAL_KINDS.has(str((pd as Dictionary).get("kind", ""))):
			cp.append(i)
	_g.set("choke_portals", cp)
	_st["chokes_portal"] = cp.size()


# ==============================================================================
#  S3–S5 HÄUSER, PORTALE, REGELN (nur vorhandene Daten – nie eine Etage bauen)
# ==============================================================================

func _s35(main: Node, mission: Dictionary) -> void:
	_commit_graph()   # place_at braucht lay_place und die Orte
	var interiors: Object = main.get("interiors") as Object
	var passages: Object = main.get("passages") as Object
	if passages != null and not is_instance_valid(passages):
		passages = null
	var keys := _key_points(main, mission)
	if interiors != null and is_instance_valid(interiors):
		_read_houses(interiors, passages, keys)
	if passages != null:
		_read_passages(passages)
	_read_decks()
	var gate_of := _read_gates(main)
	_read_rules(mission, gate_of)
	_read_points(main)
	_st["houses"] = _houses.size()
	_st["portals"] = _portals.size()


## Bezugspunkte für die Rangfolge der Häuser: erste Startpunkte aller Basen und die Mitte (markers.zone)
func _key_points(main: Node, mission: Dictionary) -> Array:
	var out: Array = []
	var mp_script: Variant = load(MP_LAYER_PATH)
	if mp_script is Script:
		var nb := int((mp_script as Script).call("base_count", mission))
		for b in nb:
			var starts: Variant = (mp_script as Script).call("base_starts", mission, b)
			if starts is Array and not (starts as Array).is_empty():
				out.append(((starts as Array)[0] as Dictionary).get("pos", Vector3.ZERO))
	var z := _zone_of(mission)
	if z.is_finite():
		out.append(z)
	return out


func _read_houses(interiors: Object, passages: Object, keys: Array) -> void:
	var entries: Variant = interiors.get("entries")
	if not (entries is Array):
		return
	var forced := {}
	if passages != null:
		for id in _ids(passages, "passage_ids"):
			var info: Variant = passages.call("info", id)
			if info is Dictionary:
				for end in ((info as Dictionary).get("ends", []) as Array):
					if end is Dictionary and (end as Dictionary).get("entry") != null:
						forced[(end as Dictionary)["entry"]] = true
		for id in _ids(passages, "entrance_ids"):
			var info: Variant = passages.call("entrance_info", id)
			if info is Dictionary and (info as Dictionary).get("entry") != null:
				forced[(info as Dictionary)["entry"]] = true
	var cands: Array = []
	var list: Array = entries
	for idx in list.size():
		var e: Object = list[idx]
		if e == null:
			continue
		var body: Variant = e.get("body")
		if not (body is Node3D) or not is_instance_valid(body) or not bool(interiors.call("has_way_in", e)):
			continue
		var pos: Vector3 = (body as Node3D).global_position
		var d := 1.0e6
		for kp in keys:
			d = minf(d, Vector2(pos.x - (kp as Vector3).x, pos.z - (kp as Vector3).z).length())
		var extra := (1 if int(e.get("floor_count")) >= 2 else 0) + (1 if bool(e.get("rooftop")) else 0) \
				+ (1 if int(e.get("basement_count")) > 0 else 0)
		var score := d - HOUSE_LEVEL_BONUS * float(extra)
		if forced.has(e):
			score -= 1.0e7
		cands.append([score, idx])
	cands.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]) or (float(a[0]) == float(b[0]) and int(a[1]) < int(b[1])))
	for c in cands:
		if _houses.size() >= HOUSES_MAX:
			break
		_add_house(interiors, list[int(c[1])], int(c[1]))


func _add_house(interiors: Object, e: Object, idx: int) -> void:
	var body: Node3D = e.get("body")
	var hi := _houses.size()
	var center := body.global_position
	var floors := int(e.get("floor_count"))
	var rooftop := bool(e.get("rooftop"))
	var basements := int(e.get("basement_count"))
	var lift: Variant = e.get("lift")
	var has_lift := lift is Dictionary and not (lift as Dictionary).is_empty()
	var nodes := {}
	var gf := Vector3(center.x, float(interiors.call("floor_world_y", e, 0)), center.z)
	nodes["GF"] = _node(gf, N_LEVEL, hi)
	if has_lift:
		var levels: Array = []
		if floors >= 2:
			levels.append(["UP", floors - 1])
		if rooftop:
			levels.append(["ROOF", floors])
		for d in mini(basements, Levels.MAX_BASEMENTS):
			levels.append(["B%d" % (d + 1), Levels.basement(d + 1)])
		for pair in levels:
			var lc: Variant = interiors.call("lift_center", e, int(pair[1]))
			var at: Vector3 = lc if lc is Vector3 and (lc as Vector3).is_finite() else Vector3(center.x, float(interiors.call("floor_world_y", e, int(pair[1]))), center.z)
			nodes[pair[0]] = _node(at, N_LEVEL, hi)
		# Aufzug: Haltestellen von unten nach oben, Fahrzeit nach config.gd (Tür + Etagen, ab 8 Etagen Express)
		var order: Array = []
		for w in ["B2", "B1", "GF", "UP", "ROOF"]:
			if nodes.has(w):
				order.append(w)
		var rank := {"B2": -2, "B1": -1, "GF": 0, "UP": floors - 1, "ROOF": floors}
		var lift_gf: Variant = interiors.call("lift_center", e, 0)
		var walk_in := 0.0
		if lift_gf is Vector3 and (lift_gf as Vector3).is_finite():
			walk_in = Vector2((lift_gf as Vector3).x - center.x, (lift_gf as Vector3).z - center.z).length()
		for k in range(order.size() - 1):
			var a := str(order[k])
			var b := str(order[k + 1])
			var floors_n := absi(int(rank[b]) - int(rank[a]))
			var walk := walk_in if (a == "GF" or b == "GF") else 0.0
			var t := _lift_time(floors_n) + walk / RUN_SPEED
			var ed := _edge(int(nodes[a]), int(nodes[b]), t, walk + floors_n * Config.FLOOR_HEIGHT, K_LIFT, 0.0)
			_portals.append({"kind": "LIFT", "edge": ed, "a": int(nodes[a]), "b": int(nodes[b]), "pos": _np[int(nodes[b])], "house": hi})
	_house_of[e] = hi
	_houses.append({"code": str(interiors.call("building_code", e)), "entry": idx, "center": center, "size": e.get("size"),
		"floors": floors, "rooftop": rooftop, "basements": basements, "lift": has_lift, "public": bool(e.get("public")),
		"faction": str(e.get("faction")), "nodes": nodes})
	# Türen: offene Straßentüren → Ort draußen vor der Fassade
	var doors: Variant = interiors.call("door_list", e)
	if doors is Array:
		for dd in (doors as Array):
			var door: Dictionary = dd
			if bool(door.get("sealed", false)):
				continue
			var p: Vector3 = door.get("point", Vector3.INF)
			var nrm: Vector3 = door.get("normal", Vector3.ZERO)
			var out := p + nrm * DOOR_OUT
			var place := _place_at(out)
			if place < 0:
				continue
			var meters := Vector2(out.x - (_np[place] as Vector3).x, out.z - (_np[place] as Vector3).z).length() \
					+ Vector2(p.x - center.x, p.z - center.z).length()
			var ed := _edge(place, int(nodes["GF"]), meters / RUN_SPEED, meters, K_DOOR, 0.0)
			_portals.append({"kind": "DOOR", "edge": ed, "a": place, "b": int(nodes["GF"]), "pos": p, "house": hi})


## Aufzugzeit für n Etagen: Tür + 0,25 s je Etage, ab der 9. Etage 0,08 s (config.gd:1818-1825)
static func _lift_time(n: int) -> float:
	return Config.LIFT_DOOR_TIME + Config.LIFT_TIME_PER_FLOOR * float(mini(n, Config.LIFT_EXPRESS_FROM)) \
			+ Config.LIFT_EXPRESS_TIME * float(maxi(0, n - Config.LIFT_EXPRESS_FROM))


## Knoten der Haus-Ebene level (intern) eines gelesenen Hauses; Zwischenetagen zählen als UP (−1 = nicht gelesen)
func _level_node(entry: Variant, level: int) -> int:
	if entry == null or not _house_of.has(entry):
		return -1
	var h: Dictionary = _houses[int(_house_of[entry])]
	var nodes: Dictionary = h["nodes"]
	var w := "GF"
	if Levels.is_basement(level):
		w = "B1" if level == Levels.basement(1) else "B2"
	elif level >= int(h["floors"]) and bool(h["rooftop"]):
		w = "ROOF"
	elif level >= 1:
		w = "UP"
	return int(nodes.get(w, -1))


## Tunnel und Brücken aus dem Register (abgelehnte stehen dort nicht), Kiosks (CELLAR → B1, PLAZA → Tunnel zum Haus)
func _read_passages(passages: Object) -> void:
	var tunnel_len := {}
	var tunnel_end := {}
	for id in _ids(passages, "passage_ids"):
		var raw: Variant = passages.call("info", id)
		if not (raw is Dictionary):
			continue
		var info: Dictionary = raw
		if bool(info.get("destroyed", false)):
			continue
		var pts: Variant = info.get("pts")
		var meters := 0.0
		if pts is PackedVector3Array:
			for i in range(1, (pts as PackedVector3Array).size()):
				meters += (pts as PackedVector3Array)[i - 1].distance_to((pts as PackedVector3Array)[i])
		var ends: Array = info.get("ends", [])
		tunnel_len[id] = meters
		if not ends.is_empty() and ends[0] is Dictionary:
			tunnel_end[id] = ends[0]
		if str(info.get("entrance", "")) != "" or ends.size() < 2:
			continue
		var a := _level_node((ends[0] as Dictionary).get("entry"), int((ends[0] as Dictionary).get("level", 0)))
		var b := _level_node((ends[1] as Dictionary).get("entry"), int((ends[1] as Dictionary).get("level", 0)))
		if a < 0 or b < 0 or a == b:
			continue
		var bridge := str(info.get("kind", "")) == "bridge"
		var ed := _edge(a, b, meters / RUN_SPEED, meters, K_BRIDGE if bridge else K_TUNNEL, 0.0)
		_portals.append({"kind": "BRIDGE" if bridge else "TUNNEL", "edge": ed, "a": a, "b": b, "pos": _np[a], "id": str(id)})
	for id in _ids(passages, "entrance_ids"):
		var raw: Variant = passages.call("entrance_info", id)
		if not (raw is Dictionary) or not bool((raw as Dictionary).get("usable", true)):
			continue
		var info: Dictionary = raw
		var door: Variant = info.get("door")
		if not (door is Vector3):
			continue
		var place := _place_at(door)
		var tid := str(info.get("tunnel", ""))
		var node := -1
		var meters := 0.0
		if tid != "" and tunnel_end.has(tid):
			node = _level_node((tunnel_end[tid] as Dictionary).get("entry"), int((tunnel_end[tid] as Dictionary).get("level", 0)))
			meters = float(tunnel_len.get(tid, 0.0))
		else:
			node = _level_node(info.get("entry"), int(info.get("level", Levels.basement(1))))
		if place < 0 or node < 0:
			continue
		var ed := _edge(place, node, KIOSK_S + meters / RUN_SPEED, meters, K_KIOSK, 0.0)
		_portals.append({"kind": "KIOSK", "edge": ed, "a": place, "b": node, "pos": door, "id": str(id)})


## Decks: je Objekt-Bit ein Knoten (Mitte der Deckpunkte seiner Zugänge), je Zugang (NavigationLink3D Boden → Deck) eine Kante
func _read_decks() -> void:
	var by_bit := {}
	for lk in _deck_links:
		var link := lk as NavigationLink3D
		if link == null or not is_instance_valid(link):
			continue
		var bit := link.navigation_layers
		var dead: Variant = _nav.get("dead_object_bits")
		if dead != null and (int(dead) & bit) != 0:
			continue
		if not by_bit.has(bit):
			by_bit[bit] = []
		(by_bit[bit] as Array).append([link.global_transform * link.start_position, link.global_transform * link.end_position])
	for bit in by_bit.keys():
		var feet: Array = by_bit[bit]
		var c := Vector3.ZERO
		for f in feet:
			c += f[1] as Vector3
		c /= float(feet.size())
		var dn := _node(c, N_DECK, -1)
		for f in feet:
			var ground: Vector3 = f[0]
			var top: Vector3 = f[1]
			var place := _place_at(ground)
			if place < 0:
				continue
			var meters := ground.distance_to(top) + top.distance_to(c) + Vector2(ground.x - (_np[place] as Vector3).x, ground.z - (_np[place] as Vector3).z).length()
			var ed := _edge(place, dn, meters / RUN_SPEED, meters, K_DECK, 0.0)
			_portals.append({"kind": "DECK", "edge": ed, "a": place, "b": dn, "pos": ground, "bit": int(bit)})


## Tore (Durchgänge beweglicher Missionsobjekte, city_navigation.add_passage): Kanten zwischen den Orten rund um das Polygon,
## begehbar nach dem Zustand beim Laden; Rückgabe Objekt-ID der Mission -> Kanten (für die Regeln)
func _read_gates(main: Node) -> Dictionary:
	var gate_of := {}
	if not _nav.has_method("passage_count"):
		return gate_of
	var obj_of := {}
	var built: Variant = main.get("mission_objects")
	if built is Dictionary:
		for id in (built as Dictionary).keys():
			var item: Variant = (built as Dictionary)[id]
			if item is Dictionary and (item as Dictionary).get("swo") is Dictionary:
				var pi: Variant = ((item as Dictionary)["swo"] as Dictionary).get("passage")
				if pi != null:
					obj_of[int(pi)] = str(id)
	for i in int(_nav.call("passage_count")):
		var bit := int(_nav.call("passage_bit", i))
		var region: NavigationRegion3D = _obj_regions.get(bit)
		if region == null or not is_instance_valid(region) or region.navigation_mesh == null:
			continue
		var v := region.navigation_mesh.get_vertices()
		if v.is_empty():
			continue
		var lo := Vector2(INF, INF)
		var hi := Vector2(-INF, -INF)
		var c := Vector3.ZERO
		for p in v:
			var w: Vector3 = region.global_transform * p
			c += w
			lo = Vector2(minf(lo.x, w.x), minf(lo.y, w.z))
			hi = Vector2(maxf(hi.x, w.x), maxf(hi.y, w.z))
		c /= float(v.size())
		var near := _places_in(lo - Vector2(CELL * 1.5, CELL * 1.5), hi + Vector2(CELL * 1.5, CELL * 1.5), c.y)
		var open := 1 if bool(_nav.call("is_passage_open", i)) else 0
		var oid := str(obj_of.get(i, ""))
		for a in near.size():
			for b in range(a + 1, near.size()):
				var pa := near[a]
				var pb := near[b]
				var meters := (_np[pa] as Vector3).distance_to(_np[pb])
				var ed := _edge(pa, pb, meters / RUN_SPEED, meters, K_GATE, 0.0)
				_eo[ed] = open
				_portals.append({"kind": "GATE", "edge": ed, "a": pa, "b": pb, "pos": c, "id": oid, "open": open == 1})
				if oid != "":
					if not gate_of.has(oid):
						gate_of[oid] = []
					(gate_of[oid] as Array).append(ed)
	return gate_of


## Missionsregeln als bedingte Kanten: Regeln, deren Aktionen Objekte betreffen (spawn/remove/… mit "objects"/"object"); die Art
## kommt aus den Bedingungen (touched/in_zone = SWITCH, time = MATCH_TIME, destroyed = BREACH, sonst RULE). Betrifft die Regel ein Tor,
## trägt dessen Kante den Regel-Index (edge_cond).
func _read_rules(mission: Dictionary, gate_of: Dictionary) -> void:
	var raw: Variant = mission.get("rules", [])
	if not (raw is Array):
		return
	for r in (raw as Array):
		if not (r is Dictionary):
			continue
		var rule: Dictionary = r
		var objs: Array = []
		var dos: Variant = rule.get("do", [])
		if dos is Array:
			for a in (dos as Array):
				if not (a is Dictionary) or RULE_SKIP_DO.has(str((a as Dictionary).get("do", ""))):
					continue
				var list: Variant = (a as Dictionary).get("objects", [])
				if list is Array:
					for o in (list as Array):
						if str(o) != "" and not objs.has(str(o)):
							objs.append(str(o))
				var one := str((a as Dictionary).get("object", ""))
				if one != "" and not objs.has(one):
					objs.append(one)
		if objs.is_empty():
			continue
		var ifs: Array = []
		var whens: Variant = rule.get("when", [])
		if whens is Array:
			for w in (whens as Array):
				if w is Dictionary:
					ifs.append(str((w as Dictionary).get("if", "")))
		var kind := "RULE"
		if ifs.has("touched") or ifs.has("in_zone"):
			kind = "SWITCH"
		elif ifs.has("time"):
			kind = "MATCH_TIME"
		elif ifs.has("destroyed"):
			kind = "BREACH"
		var ri := _rules.size()
		var edges: Array = []
		for o in objs:
			for ed in (gate_of.get(o, []) as Array):
				_ec[int(ed)] = ri
				edges.append(int(ed))
		_rules.append({"id": str(rule.get("id", "")), "name": str(rule.get("name", "")), "kind": kind, "if": ifs, "objects": objs,
			"edges": edges})


## VEHICLE (stehende, geparkte Wagen) und FLYER (Landebuchten) als Punkte mit ihrem Ort – keine Kante (Wagenwahl ab E3)
func _read_points(main: Node) -> void:
	var traffic: Variant = main.get("traffic")
	if traffic is Object and is_instance_valid(traffic):
		var cars: Variant = (traffic as Object).get("cars")
		if cars is Array:
			var n := 0
			for car in (cars as Array):
				if n >= POINTS_MAX:
					break
				if car == null or (car as Object).get("parked") != true:
					continue
				var node: Variant = (car as Object).get("node")
				if node is Node3D and is_instance_valid(node):
					var p: Vector3 = (node as Node3D).global_position
					_portals.append({"kind": "VEHICLE", "edge": -1, "a": _place_at(p), "b": -1, "pos": p})
					n += 1
	var sky: Variant = main.get("sky_cars")
	if sky is Object and is_instance_valid(sky):
		var pads: Variant = (sky as Object).get("pads")
		if pads is Array:
			var n := 0
			for pad in (pads as Array):
				if n >= POINTS_MAX:
					break
				if pad is Dictionary and (pad as Dictionary).get("pos") is Vector3:
					var p: Vector3 = (pad as Dictionary)["pos"]
					_portals.append({"kind": "FLYER", "edge": -1, "a": _place_at(p), "b": -1, "pos": p})
					n += 1


# ==============================================================================
#  S6 SCHLÜSSELWEGE (je Basis der mp-Ebene, IMMER alle Basen)
# ==============================================================================

func _s6(main: Node, mission: Dictionary, _mp: Dictionary, mp_script: Script) -> void:
	var g := _g
	var nb := int(mp_script.call("base_count", mission))
	var center := _zone_of(mission)
	var bounds: Rect2 = g.get("bounds")
	if not center.is_finite():
		var bc := bounds.get_center()
		center = Vector3(bc.x, 0.0, bc.y)
	g.set("center", center)
	var center_place := int(g.call("place_at", center))
	g.set("center_place", center_place)
	var bases: Array = []
	for b in nb:
		var starts := PackedVector3Array()
		var sources := PackedInt32Array()
		var raw: Variant = mp_script.call("base_starts", mission, b)
		if raw is Array:
			for s in (raw as Array):
				var p: Vector3 = (s as Dictionary).get("pos", Vector3.INF)
				starts.append(p)
				var pl := int(g.call("place_at", p))
				if pl >= 0 and not sources.has(pl):
					sources.append(pl)
		var arrival := PackedFloat32Array()
		if not sources.is_empty():
			var res: Array = g.call("search", sources)
			arrival = res[0]
		bases.append({"index": b, "starts": starts, "sources": sources, "arrival": arrival, "routes": {}, "shares": {}})
	var paths := 0
	for b in nb:
		var base: Dictionary = bases[b]
		var sources: PackedInt32Array = base["sources"]
		if sources.is_empty():
			continue
		var targets := {}
		for o in nb:
			if o != b and not ((bases[o] as Dictionary)["sources"] as PackedInt32Array).is_empty():
				targets["base:%d" % o] = ((bases[o] as Dictionary)["sources"] as PackedInt32Array)[0]
		if center_place >= 0:
			targets["center"] = center_place
		for tk in targets.keys():
			var r := _routes(sources, int(targets[tk]))
			(base["routes"] as Dictionary)[tk] = r[0]
			(base["shares"] as Dictionary)[tk] = r[1]
			for p in (r[0] as Array):
				if not (p as PackedInt32Array).is_empty():
					paths += 1
	# Front und Abfangpunkte
	var fronts := {}
	var intercepts := {}
	var places := int(g.get("place_count"))
	for a in nb:
		var ta: PackedFloat32Array = (bases[a] as Dictionary)["arrival"]
		if ta.is_empty():
			continue
		for o in nb:
			if o == a:
				continue
			var tb: PackedFloat32Array = (bases[o] as Dictionary)["arrival"]
			if tb.is_empty():
				continue
			if a < o:
				var front := PackedInt32Array()
				for p in places:
					if ta[p] < INF and tb[p] < INF and absf(ta[p] - tb[p]) <= FRONT_S:
						front.append(p)
				fronts["%d:%d" % [a, o]] = front
			var hit := {}
			for tk in ((bases[o] as Dictionary)["routes"] as Dictionary).keys():
				for path in (((bases[o] as Dictionary)["routes"] as Dictionary)[tk] as Array):
					for p in (path as PackedInt32Array):
						if p < places and ta[p] + INTERCEPT_S <= tb[p]:
							hit[p] = true
			var list := PackedInt32Array(hit.keys())
			list.sort()
			intercepts["%d:%d" % [a, o]] = list
	g.set("bases", bases)
	g.set("fronts", fronts)
	g.set("intercepts", intercepts)
	_st["bases"] = nb
	_st["paths"] = paths
	_calibrate(main, bases)


## Hauptweg + 2 Flanken von den Quellen zum Ziel: Kanten gefundener Wege FLANK_PENALTY-fach teurer; teilt eine Flanke dann noch mehr
## als FLANK_SHARE mit dem Hauptweg, werden die inneren Knoten der bisherigen Wege gesperrt. Rückgabe [[Haupt, F1, F2], [Anteil F1, F2]].
func _routes(sources: PackedInt32Array, target: int) -> Array:
	var g := _g
	var res: Array = g.call("search", sources, target)
	var dist: PackedFloat32Array = res[0]
	if target < 0 or dist[target] == INF:
		return [[PackedInt32Array(), PackedInt32Array(), PackedInt32Array()], [1.0, 1.0]]
	var main_path: PackedInt32Array = g.call("path_from", res[1], target)
	var paths: Array = [main_path]
	var shares: Array = []
	var ne := _ea.size()
	var mul := PackedFloat32Array()
	mul.resize(ne)
	mul.fill(1.0)
	var blocked := PackedByteArray()
	blocked.resize(_np.size())
	for k in 2:
		var last: PackedInt32Array = paths[paths.size() - 1]
		for i in range(1, last.size()):
			var e := _edge_between(last[i - 1], last[i])
			if e >= 0:
				mul[e] *= FLANK_PENALTY
		var r2: Array = g.call("search", sources, target, mul)
		var fp: PackedInt32Array = g.call("path_from", r2[1], target) if (r2[0] as PackedFloat32Array)[target] < INF else PackedInt32Array()
		var share := _share(fp, main_path)
		if share > FLANK_SHARE:
			for p in paths:
				var pp: PackedInt32Array = p
				for i in range(1, pp.size() - 1):
					blocked[pp[i]] = 1
			var r3: Array = g.call("search", sources, target, mul, blocked)
			if (r3[0] as PackedFloat32Array)[target] < INF:
				fp = g.call("path_from", r3[1], target)
				share = _share(fp, main_path)
		paths.append(fp)
		shares.append(share)
	return [paths, shares]


## Anteil der inneren Knoten von f, die auch im Hauptweg m liegen (0 = ganz eigener Weg)
static func _share(f: PackedInt32Array, m: PackedInt32Array) -> float:
	if f.size() <= 2:
		return 1.0 if f == m else 0.0
	var inner := 0
	var shared := 0
	for i in range(1, f.size() - 1):
		inner += 1
		if m.has(f[i]):
			shared += 1
	return float(shared) / float(maxi(inner, 1))


func _edge_between(u: int, v: int) -> int:
	var adj_start: PackedInt32Array = _g.get("adj_start")
	var adj_edge: PackedInt32Array = _g.get("adj_edge")
	if u < 0 or u + 1 >= adj_start.size():
		return -1
	var best := -1
	for k in range(adj_start[u], adj_start[u + 1]):
		var e := adj_edge[k]
		if (_ea[e] == u and _eb[e] == v) or (_eb[e] == u and _ea[e] == v):
			if best < 0 or _et[e] < _et[best]:
				best = e
	return best


## ~50 Eichproben: Ortspaare (Abstand 2 und 4 Orte) entlang der Hauptwege, je Paar Walker.jam_path auf der Weltkarte (ohne
## claim_nav_query – im Ladebild läuft kein Spielbild); calib = Median von Graphweg / NavMesh-Weg
func _calibrate(main: Node, bases: Array) -> void:
	var map := RID()
	if main is Node3D and (main as Node3D).get_world_3d() != null:
		map = (main as Node3D).get_world_3d().navigation_map
	if not map.is_valid():
		return
	var places := int(_g.get("place_count"))
	var pairs: Array = []
	var seen := {}
	for base in bases:
		for tk in ((base as Dictionary)["routes"] as Dictionary).keys():
			var routes: Array = ((base as Dictionary)["routes"] as Dictionary)[tk]
			if routes.is_empty():
				continue
			var mp: PackedInt32Array = routes[0]
			var idx := PackedInt32Array()
			for i in mp.size():
				if mp[i] < places:
					idx.append(i)
			for step in [2, 4]:
				for k in range(0, idx.size() - step):
					var ia := idx[k]
					var ib := idx[k + step]
					var a := mp[ia]
					var b := mp[ib]
					var key := mini(a, b) * 1048576 + maxi(a, b)
					if seen.has(key):
						continue
					seen[key] = true
					var glen := 0.0
					for i in range(ia + 1, ib + 1):
						var e := _edge_between(mp[i - 1], mp[i])
						if e >= 0:
							glen += _el[e]
					pairs.append([a, b, glen])
	var pick: Array = []
	if pairs.size() <= PROBES_MAX:
		pick = pairs
	else:
		for i in PROBES_MAX:
			pick.append(pairs[i * pairs.size() / PROBES_MAX])
	var ratios: Array = []
	for pr in pick:
		var pa: Vector3 = _np[int(pr[0])]
		var pb: Vector3 = _np[int(pr[1])]
		var way := Walker.jam_path(map, pa, pb, Config.NAV_LAYERS_FREE)
		if way.size() < 2 or way[0].distance_to(pa) > PROBE_SNAP or way[way.size() - 1].distance_to(pb) > PROBE_SNAP:
			continue
		var nl := 0.0
		for i in range(1, way.size()):
			nl += way[i - 1].distance_to(way[i])
		if nl > 0.5 and float(pr[2]) > 0.0:
			ratios.append(float(pr[2]) / nl)
	_st["probes"] = pick.size()
	_g.set("probes", pick.size())
	if ratios.is_empty():
		return
	ratios.sort()
	var calib := float(ratios[ratios.size() / 2])
	_g.set("calib", calib)
	_st["calib"] = snappedf(calib, 0.001)


# ==============================================================================
#  STUFE 2: S7 SICHT, S8 DECKUNG, ZEITTAFEL, TAKTISCHE PUNKTE (VS PC 1.0 (E3) (2026-11-23), Vertrag e3 9.1)
# ==============================================================================

## Vorbereitung der Stufe 2 auf dem Graphen _g (Bau oder Cache-Treffer); false = nichts zu tun (kein Graph, schon level 2, keine
## Welt für Strahlen). MP-PRÜFUNG (2026-11-30): Vermerk s78_failed aus einem alten Cache → neu versuchen
func _s78_begin() -> bool:
	if _g == null or int(_g.get("level")) < 1:
		return false   # kein Graph oder run() gescheitert (Stufe 0)
	if int(_g.get("level")) >= 2:
		_count2(_g)
		return false
	if _g.get("s78_failed") == true:
		# MP-PRÜFUNG (2026-11-30) (Befund: ein einziger Ruckler über sight_cap_ms – z. B. Shader-Kompilierung – setzte die Karte bis zur
		# nächsten Karten-/VERSION-/NavMesh-Änderung dauerhaft auf level 1): ein alter Vermerk im Cache wird NICHT mehr übernommen,
		# Stufe 2 rechnet neu (Erfolg schreibt den Cache mit level 2, erneute Aufgabe schreibt nichts)
		_g.set("s78_failed", false)
		_g.set("why", "")
		_st["s78_retry"] = true
	if _main == null or not is_instance_valid(_main) or not (_main is Node3D) or (_main as Node3D).get_world_3d() == null:
		_st["why"] = "S7-S8 NO WORLD"
		return false
	_space = (_main as Node3D).get_world_3d().direct_space_state
	if _space == null:
		_st["why"] = "S7-S8 NO SPACE"
		return false
	_ray = PhysicsRayQueryParameters3D.new()
	_ray.collision_mask = Config.LAYER_BUILDINGS
	var perf := _perf()
	_cap_us = int(perf.get("sight_cap_ms", SIGHT_CAP_MS)) * 1000
	_tt_max = int(perf.get("tt_nodes_max", TT_NODES_MAX))
	_props = _props_of(_main)
	var it: Variant = _main.get("interiors")
	_interiors = it as Object if it is Object and is_instance_valid(it) else null
	_wp = _g.get("node_pos")
	_wk = _g.get("node_kind")
	_n2 = _wp.size()
	_rcf = _g.get("cell_first")
	_rly = _g.get("lay_y")
	_rln = _g.get("lay_next")
	_rlf = _g.get("lay_flags")
	_rlp = _g.get("lay_place")   # E4a (2026-11-23): S11
	var org: Vector2 = _g.get("origin")
	_rox = org.x
	_roz = org.y
	_rgw = int(_g.get("gw"))
	_rgh = int(_g.get("gh"))
	_eye.resize(_n2)
	_lift.resize(_n2)
	_fac.resize(_n2)
	_reach.resize(_n2)
	_indoor.resize(_n2)
	_indoor.fill(0)
	for a in _n2:
		var p := _wp[a]
		_eye[a] = p + Vector3.UP * Config.VISION_EYE
		_lift[a] = Vision.lift_of(p)
		_fac[a] = Vision.factor_for_lift(_lift[a])
		_reach[a] = SIGHT_M * _fac[a]
	for h in (_g.get("houses") as Array):
		if not (h is Dictionary):
			continue
		var nodes: Variant = (h as Dictionary).get("nodes")
		if not (nodes is Dictionary):
			continue
		for w in (nodes as Dictionary).keys():
			var nd := int((nodes as Dictionary)[w])
			if str(w) != "ROOF" and nd >= 0 and nd < _n2:
				_indoor[nd] = 1   # GF/UP/B1/B2: Sicht nur nah (Dächer wie draußen)
	_cand.resize(_n2)
	_cand.fill(0)
	_seenby.resize(_n2)
	_seenby.fill(0)
	_fan.resize(_n2 * FAN_DIRS)
	_fan.fill(0)
	_expo.resize(_n2)
	_expo.fill(0.0)
	_va.clear()
	_vb.clear()
	_rays = 0
	_pi = 0
	return true


## S7 Paare: je Knotenpaar (waagerecht ≤ 32 m × Höchstfaktor) die Reichweitenregel je Richtung; erreicht wenigstens eine Richtung,
## EIN Strahl (Augen → Ziel + VISION_AIM gegen LAYER_BUILDINGS), sein Ergebnis gilt für beide erreichenden Richtungen
func _s7_pairs(t0: int, budget: int) -> void:
	var far := (SIGHT_M + ORT_SLACK_M) * Vision.max_height_factor()   # E4a (2026-11-23): Vorsieb mit derselben Grenze wie _reaches
	var far2 := far * far
	var aim := Vector3.UP * Config.VISION_AIM
	while _pi < _n2:
		if Time.get_ticks_usec() - t0 >= budget:
			return
		var a := _pi
		var pa := _wp[a]
		for b in range(a + 1, _n2):
			var pb := _wp[b]
			var dx := pb.x - pa.x
			var dz := pb.z - pa.z
			if dx * dx + dz * dz > far2:
				continue
			var ab := _reaches(a, b)
			var ba := _reaches(b, a)
			if not ab and not ba:
				continue
			if ab:
				_cand[b] += 1
			if ba:
				_cand[a] += 1
			var free := _ray_free(_eye[a], pb + aim) if ab else _ray_free(_eye[b], pa + aim)
			if not free:
				continue
			if ab:
				_va.append(a)
				_vb.append(b)
				_seenby[b] += 1
			if ba:
				_va.append(b)
				_vb.append(a)
				_seenby[a] += 1
		_pi += 1
	_pi = 0
	_ph = 2


## Reichweitenregel des Spiels (Vision.in_reach mit vorgerechneter Höhe) von Knoten a zu Knoten b; Haus-Ebenen nur ≤ INDOOR_SIGHT.
## E4a (2026-11-23), Vertrag 2 (7): dieselbe Nebelregel (3D Auge → Füße, über der Straße mit Höhenfaktor und seen_distance), aber die
## Grenze ist SIGHT_M + ORT_SLACK_M – Ort ≠ Punkt: ein Ort reicht bis 16 m um seinen Anker, die Nachbarorte lagen genau auf der Schwelle.
func _reaches(a: int, b: int) -> bool:
	var eye := _eye[a]
	var p := _wp[b]
	var d2 := eye.distance_squared_to(p)
	if _indoor[a] == 1 or _indoor[b] == 1:
		return d2 <= Config.INDOOR_SIGHT * Config.INDOOR_SIGHT
	var reach := SIGHT_M + ORT_SLACK_M
	if d2 <= reach * reach:
		return true
	if _fac[a] <= 1.0:
		return false
	return Vision.seen_distance(_lift[a], eye, p) <= reach * _fac[a]


func _ray_free(from: Vector3, to: Vector3) -> bool:
	_ray.from = from
	_ray.to = to
	_rays += 1
	return _space.intersect_ray(_ray).is_empty()


## S7 Fächer: 16 waagerechte Strahlen je Knoten in Augenhöhe bis zur Sichtweite (Haus-Ebenen: INDOOR_SIGHT ohne Strahl), dann die
## Einsehbarkeit (halb Anteil der Knoten, die ihn erreichen UND frei sehen, halb freie Sicht im Fächer) und die Sicht-CSR in den Graphen
func _s7_fans(t0: int, budget: int) -> void:
	while _pi < _n2:
		if Time.get_ticks_usec() - t0 >= budget:
			return
		var a := _pi
		var r := _reach[a]
		if _indoor[a] == 1:
			var v := clampi(int(minf(Config.INDOOR_SIGHT, r)), 0, 255)
			for k in FAN_DIRS:
				_fan[a * FAN_DIRS + k] = v
		else:
			var eye := _eye[a]
			for k in FAN_DIRS:
				var ang := TAU * float(k) / float(FAN_DIRS)
				_ray.from = eye
				_ray.to = eye + Vector3(cos(ang), 0.0, sin(ang)) * r
				_rays += 1
				var hit := _space.intersect_ray(_ray)
				var free := r
				if not hit.is_empty():
					var hp: Vector3 = hit["position"]
					free = eye.distance_to(hp)
				_fan[a * FAN_DIRS + k] = clampi(int(free), 0, 255)
		_pi += 1
	for a in _n2:
		var r := maxf(_reach[a], 0.001)
		var open := 0.0
		for k in FAN_DIRS:
			open += minf(float(_fan[a * FAN_DIRS + k]), r)
		open /= float(FAN_DIRS) * r
		var ratio := float(_seenby[a]) / float(_cand[a]) if _cand[a] > 0 else open
		_expo[a] = clampf(0.5 * ratio + 0.5 * open, 0.0, 1.0)
	# CSR: stabile Zählsortierung der Bearbeitungsfolge – jede Zeile ist damit schon aufsteigend
	var vs := PackedInt32Array()
	vs.resize(_n2 + 1)
	vs.fill(0)
	for i in _va.size():
		vs[_va[i] + 1] += 1
	for i in _n2:
		vs[i + 1] += vs[i]
	var vl := PackedInt32Array()
	vl.resize(_va.size())
	var fill := vs.duplicate()
	for i in _va.size():
		vl[fill[_va[i]]] = _vb[i]
		fill[_va[i]] += 1
	_g.set("vis_start", vs)
	_g.set("vis_list", vl)
	_g.set("fan", _fan)
	_g.set("expo", _expo)
	_g.set("reach", _reach)
	_pi = 0
	_ph = 3


## S8 Sammeln: je 16-m-Quadrat (Abfragepunkt je Schichthöhe der Quadratmitte) props.cover_near (hohe Deckung ≥ 1,25 m – lose
## Kisten, rollender Müll, Wagen zählen dort nicht) und building_interiors.footprints_near; jedes Objekt/Haus einmal
func _s8_collect(t0: int, budget: int) -> void:
	if _pi == 0 and _sqp.is_empty():
		_s8_query_points()
	var props_ok := _props != null and is_instance_valid(_props) and _props.has_method("cover_near")
	var fp_ok := _interiors != null and is_instance_valid(_interiors) and _interiors.has_method("footprints_near")
	while _pi < _sqp.size():
		if Time.get_ticks_usec() - t0 >= budget:
			return
		var p := _sqp[_pi]
		_pi += 1
		if props_ok:
			_props.call("cover_near", p, SQ_REACH, COVER_MIN_H, _tmp)
			for pr in _tmp:
				if pr == null or not (pr is Object):
					continue
				var id := (pr as Object).get_instance_id()
				if _prop_seen.has(id):
					continue
				_prop_seen[id] = true
				var pp: Variant = (pr as Object).get("position")
				if not (pp is Vector3):
					continue
				var rr := float((pr as Object).get("radius"))
				if str((pr as Object).get("kind")) == "furniture":
					var rc: Variant = (pr as Object).get("rect")
					if rc is Rect2:
						rr = maxf(rr, maxf((rc as Rect2).size.x, (rc as Rect2).size.y) * 0.5)
				_pr_pos.append(pp)
				_pr_r.append(rr)
				_pr_h.append(float((pr as Object).get("height")))
		if fp_ok:
			_tmp.clear()
			_interiors.call("footprints_near", p, _tmp, SQ_REACH)
			for f in _tmp:
				if not (f is Array) or (f as Array).size() < 3 or not ((f as Array)[0] is Vector3) or not ((f as Array)[1] is Vector2):
					continue
				var c: Vector3 = (f as Array)[0]
				var key := "%d:%d" % [roundi(c.x * 10.0), roundi(c.z * 10.0)]
				if _house_seen.has(key):
					continue
				_house_seen[key] = true
				_fp.append([c, (f as Array)[1], float((f as Array)[2])])
	_tmp.clear()
	_pi = 0
	_ph = 4


## Abfragepunkte je 16-m-Quadrat: Mitte des Quadrats in jeder Schichthöhe der Mittelzelle (leer: der ersten Zelle mit Schicht)
func _s8_query_points() -> void:
	for j0 in range(0, _rgh, SEED_CELLS):
		for i0 in range(0, _rgw, SEED_CELLS):
			var ys: Array = []
			var cj := mini(j0 + SEED_CELLS / 2, _rgh - 1)
			var ci := mini(i0 + SEED_CELLS / 2, _rgw - 1)
			_layer_heights(cj * _rgw + ci, ys)
			if ys.is_empty():
				for j in range(j0, mini(j0 + SEED_CELLS, _rgh)):
					for i in range(i0, mini(i0 + SEED_CELLS, _rgw)):
						_layer_heights(j * _rgw + i, ys)
						if not ys.is_empty():
							break
					if not ys.is_empty():
						break
			var cx := _rox + (float(i0) + float(SEED_CELLS) * 0.5) * CELL
			var cz := _roz + (float(j0) + float(SEED_CELLS) * 0.5) * CELL
			for y in ys:
				_sqp.append(Vector3(cx, float(y), cz))


## Höhen der begehbaren Schichten einer Zelle in ys (Array: wird ergänzt; Höhen näher als LAYER_GAP zählen einmal)
func _layer_heights(ci: int, ys: Array) -> void:
	if ci < 0 or ci >= _rcf.size():
		return
	var l := _rcf[ci]
	while l >= 0:
		if (_rlf[l] & F_WALK) != 0:
			var dup := false
			for y in ys:
				if absf(float(y) - _rly[l]) <= LAYER_GAP:
					dup = true
					break
			if not dup:
				ys.append(_rly[l])
		l = _rln[l]


## S8 Plätze: je Deckungsobjekt bis 4 Plätze (±x/±z, r + 0,55 m vor der Mitte, Schutzwinkel ±asin(r/(r + 0,55))), je Haus 4 Ecken
## (0,55 m diagonal außen, ±45° Richtung Haus) und Wandplätze alle WALL_STEP (0,55 m vor der Wand, Halbebene); nur auf begehbaren
## Zellen mit Ort. Rangfolge Ecke > Objekt > Wand, + Weg- und Front-Orte; entdoppelt (≤ COVER_DEDUP_M), höchstens COVER_MAX.
func _s8_places() -> void:
	var on_route := _route_nodes()
	var on_front := _front_nodes()
	var cand: Array = []   # [Rang, Folge, Lage, Richtung, Winkel, Höhe, Art, verdeckt, Ort]
	var order := 0
	for i in _pr_pos.size():
		var pp := _pr_pos[i]
		var r := maxf(_pr_r[i], 0.05)
		var ang := asin(clampf(r / (r + COVER_GAP), 0.0, 1.0))
		for k in 4:
			var a := PI * 0.5 * float(k)
			var dir := Vector3(cos(a), 0.0, sin(a))
			var spot := pp + dir * (r + COVER_GAP)
			var y := _walk_y(spot, pp.y)
			if y == INF:
				continue
			spot.y = y
			cand.append([0.0, order, spot, atan2(-dir.z, -dir.x), ang, _pr_h[i], C_PROP, 0, -1])
			order += 1
	for f in _fp:
		var c: Vector3 = f[0]
		var half: Vector2 = f[1]
		var yaw := float(f[2])
		for sx in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				var diag := Vector3(float(sx), 0.0, float(sz)).normalized()
				var spot := c + (Vector3(float(sx) * half.x, 0.0, float(sz) * half.y) + diag * COVER_GAP).rotated(Vector3.UP, yaw)
				var y := _walk_y(spot, c.y)
				if y == INF:
					continue
				spot.y = y
				var inward := (-diag).rotated(Vector3.UP, yaw)
				cand.append([0.0, order, spot, atan2(inward.z, inward.x), PI * 0.25, WALL_H, C_CORNER, 1, -1])
				order += 1
		for face in 4:
			var nrm := Vector3.RIGHT
			if face == 1:
				nrm = Vector3.LEFT
			elif face == 2:
				nrm = Vector3.BACK
			elif face == 3:
				nrm = Vector3.FORWARD
			var length := 2.0 * (half.y if face < 2 else half.x)
			var cnt := maxi(1, int(length / WALL_STEP))
			for s in cnt:
				var t := -length * 0.5 + (float(s) + 0.5) * length / float(cnt)
				var local := Vector3(half.x * nrm.x, 0.0, t) if face < 2 else Vector3(t, 0.0, half.y * nrm.z)
				var spot := c + (local + nrm * COVER_GAP).rotated(Vector3.UP, yaw)
				var y := _walk_y(spot, c.y)
				if y == INF:
					continue
				spot.y = y
				var inward := (-nrm).rotated(Vector3.UP, yaw)
				cand.append([0.0, order, spot, atan2(inward.z, inward.x), deg_to_rad(WALL_ANG_DEG), WALL_H, C_WALL, 1, -1])
				order += 1
	for cd in cand:
		var place := int(_g.call("place_at", cd[2]))
		cd[8] = place
		var kind := int(cd[6])
		var sc := 3.0 if kind == C_CORNER else (2.0 if kind == C_PROP else 1.0)
		if on_route.has(place):
			sc += 2.0
		if on_front.has(place):
			sc += 1.0
		cd[0] = sc if place >= 0 else -1000.0
	cand.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) > float(b[0]) or (float(a[0]) == float(b[0]) and int(a[1]) < int(b[1])))
	var taken := {}
	var pos := PackedVector3Array()
	var mask := PackedByteArray()
	var hgt := PackedFloat32Array()
	var kinds := PackedByteArray()
	var pl := PackedInt32Array()
	var hides := PackedByteArray()
	var dirs := PackedFloat32Array()
	var angs := PackedFloat32Array()
	for cd in cand:
		if pos.size() >= COVER_MAX:
			break
		if int(cd[8]) < 0:
			continue
		var p: Vector3 = cd[2]
		if _taken_near(taken, p):
			continue
		_take(taken, p, pos.size())
		var dir := float(cd[3])
		var ang := float(cd[4])
		var m := 0
		for s in 8:
			if absf(wrapf(PI * 0.25 * float(s) - dir, -PI, PI)) <= ang:
				m |= 1 << s
		if m == 0:
			m = 1 << posmod(roundi(dir / (PI * 0.25)), 8)
		pos.append(p)
		mask.append(m)
		hgt.append(float(cd[5]))
		kinds.append(int(cd[6]))
		hides.append(int(cd[7]))
		pl.append(int(cd[8]))
		dirs.append(dir)
		angs.append(ang)
	# CSR je Knoten
	var cs := PackedInt32Array()
	cs.resize(_n2 + 1)
	cs.fill(0)
	for i in pl.size():
		if pl[i] >= 0 and pl[i] < _n2:
			cs[pl[i] + 1] += 1
	for i in _n2:
		cs[i + 1] += cs[i]
	var cl := PackedInt32Array()
	cl.resize(cs[_n2])
	var fill := cs.duplicate()
	for i in pl.size():
		if pl[i] >= 0 and pl[i] < _n2:
			cl[fill[pl[i]]] = i
			fill[pl[i]] += 1
	_g.set("cover_pos", pos)
	_g.set("cover_mask", mask)
	_g.set("cover_h", hgt)
	_g.set("cover_kind", kinds)
	_g.set("cover_place", pl)
	_g.set("cover_hides", hides)
	_g.set("cover_dir", dirs)
	_g.set("cover_ang", angs)
	_g.set("cover_start", cs)
	_g.set("cover_list", cl)
	_g.set("_cgrid_n", -1)
	_st["covers"] = pos.size()
	_pi = 0
	_ph = 5


## Begehbare Schichthöhe der Zelle unter p, ≤ COVER_WALK_DY von y0 (die nächste); INF = keine
func _walk_y(p: Vector3, y0: float) -> float:
	var i := int(floorf((p.x - _rox) / CELL))
	var j := int(floorf((p.z - _roz) / CELL))
	if i < 0 or j < 0 or i >= _rgw or j >= _rgh:
		return INF
	var l := _rcf[j * _rgw + i]
	var best := INF
	var best_d := COVER_WALK_DY
	while l >= 0:
		if (_rlf[l] & F_WALK) != 0:
			var d := absf(_rly[l] - y0)
			if d <= best_d:
				best_d = d
				best = _rly[l]
		l = _rln[l]
	return best


## Entdoppeln der Deckungsplätze: 2-m-Raster (int-Schlüssel) mit den Lagen der genommenen Plätze
func _taken_near(taken: Dictionary, p: Vector3) -> bool:
	var cx := floori(p.x / 2.0)
	var cz := floori(p.z / 2.0)
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var cell: Variant = taken.get(_grid_key(cx + dx, cz + dz))
			if cell == null:
				continue
			for q in (cell as Array):
				var v: Vector3 = q
				if absf(v.y - p.y) <= LAYER_GAP and Vector2(v.x - p.x, v.z - p.z).length() < COVER_DEDUP_M:
					return true
	return false


func _take(taken: Dictionary, p: Vector3, _i: int) -> void:
	var key := _grid_key(floori(p.x / 2.0), floori(p.z / 2.0))
	if not taken.has(key):
		taken[key] = []
	(taken[key] as Array).append(p)


static func _grid_key(cx: int, cz: int) -> int:
	return (cx + 1048576) * 2097152 + (cz + 1048576)


## Knoten auf den Wegen (Haupt + Flanken) aller Basen bzw. in den Fronten (Rangfolge der Deckungsplätze)
func _route_nodes() -> Dictionary:
	var out := {}
	for b in (_g.get("bases") as Array):
		if not (b is Dictionary):
			continue
		var routes: Dictionary = (b as Dictionary).get("routes", {})
		for tk in routes.keys():
			for path in (routes[tk] as Array):
				for v in (path as PackedInt32Array):
					out[v] = true
	return out


func _front_nodes() -> Dictionary:
	var out := {}
	var fronts: Dictionary = _g.get("fronts")
	for k in fronts.keys():
		for v in (fronts[k] as PackedInt32Array):
			out[v] = true
	return out


## Zeittafel: eine search je Knoten (Kanten beim Laden), Zeile für Zeile angehängt; nur bei n ≤ tt_nodes_max
func _tt_rows(t0: int, budget: int) -> void:
	if _n2 == 0 or _n2 > _tt_max:
		_pi = 0
		_ph = 6
		return
	while _pi < _n2:
		if Time.get_ticks_usec() - t0 >= budget:
			return
		var res: Array = _g.call("search", PackedInt32Array([_pi]))
		_tt.append_array(res[0])
		_pi += 1
	_g.set("tt", _tt)
	_g.set("tt_n", _n2)
	_st["tt_nodes"] = _n2
	_pi = 0
	_ph = 6


# ==============================================================================
#  S11 ÖFFENTLICHKEIT UND GEFAHR (E4a (2026-11-23), Vertrag e4 5.1) – statisch, Teil von sight_step, in Scheiben
# ==============================================================================

## S11 in Scheiben: Beginn (öffentliche Türen, Straßenszenen, Nähe-Raster), dann je Zeile der Probezellen (jede S11_STRIDE-te Zelle)
## die Bodenart je begehbarer Schicht mit Ort; am Ende je Knoten Mittel, Nachbarmittel, Gefahr → Graph (node_public, node_danger).
func _s11_step(t0: int, budget: int) -> void:
	if not _s11_on:
		_s11_begin()
	var s := S11_STRIDE
	var o := s / 2
	while o + _pi * s < _rgh:
		if Time.get_ticks_usec() - t0 >= budget:
			return
		var j := o + _pi * s
		var z := _roz + (float(j) + 0.5) * CELL
		for i in range(o, _rgw, s):
			var ci := j * _rgw + i
			var l := _rcf[ci]
			if l < 0:
				continue
			var low := -1
			var m := l
			while m >= 0:
				if (_rlf[m] & F_WALK) != 0 and (low < 0 or _rly[m] < _rly[low]):
					low = m
				m = _rln[m]
			if low < 0:
				continue
			var x := _rox + (float(i) + 0.5) * CELL
			m = l
			while m >= 0:
				var p := _rlp[m] if m < _rlp.size() else -1
				if p >= 0 and p < _n2 and (_rlf[m] & F_WALK) != 0:
					var v := _pub_cell(x, z, m, low)
					if m == low and _near[ci] == 1:
						v += PUB_NEAR
					_pub_sum[p] += minf(v, 1.0)
					_pub_cnt[p] += 1
				m = _rln[m]
		_pi += 1
	_s11_finish()
	_pi = 0
	_ph = 7


## S11 Beginn: Türen öffentlicher Häuser (offene Türen aus building_interiors.door_list) und Straßenszenen der Karte
## (mission.world.scenes) als Punkte; jede Probezelle ≤ PUB_NEAR_M davon bekommt _near = 1 (nur die unterste Schicht zählt)
func _s11_begin() -> void:
	_s11_on = true
	_pub_sum = PackedFloat32Array()
	_pub_sum.resize(_n2)
	_pub_sum.fill(0.0)
	_pub_cnt = PackedInt32Array()
	_pub_cnt.resize(_n2)
	_pub_cnt.fill(0)
	_near = PackedByteArray()
	_near.resize(_rgw * _rgh)
	_near.fill(0)
	_spots = PackedVector2Array()
	_gi = FreeformRuntime.ground_index()
	if _interiors != null and is_instance_valid(_interiors) and _interiors.has_method("door_list"):
		var entries: Variant = _interiors.get("entries")
		if entries is Array:
			for e in (entries as Array):
				if e == null or not (e is Object) or not bool((e as Object).get("public")):
					continue
				var doors: Variant = _interiors.call("door_list", e)
				if not (doors is Array):
					continue
				for dd in (doors as Array):
					if dd is Dictionary and not bool((dd as Dictionary).get("sealed", false)):
						var dp: Variant = (dd as Dictionary).get("point")
						if dp is Vector3 and (dp as Vector3).is_finite():
							_spots.append(Vector2((dp as Vector3).x, (dp as Vector3).z))
	var mission: Variant = _main.get("mission") if _main != null and is_instance_valid(_main) else null
	if mission is Dictionary:
		var world: Variant = (mission as Dictionary).get("world")
		var scenes: Variant = (world as Dictionary).get("scenes") if world is Dictionary else null
		if scenes is Array:
			for sc in (scenes as Array):
				if sc is Dictionary and (sc as Dictionary).get("pos") is Array and ((sc as Dictionary)["pos"] as Array).size() >= 2:
					var sp: Array = (sc as Dictionary)["pos"]
					_spots.append(Vector2(float(sp[0]), float(sp[sp.size() - 1])))
	_st["s11_spots"] = _spots.size()
	var s := S11_STRIDE
	var o := s / 2
	var reach := int(ceilf(PUB_NEAR_M / CELL))
	for sp in _spots:
		var ci0 := int(floorf((sp.x - _rox) / CELL)) - reach
		var ci1 := int(floorf((sp.x - _rox) / CELL)) + reach
		var cj0 := int(floorf((sp.y - _roz) / CELL)) - reach
		var cj1 := int(floorf((sp.y - _roz) / CELL)) + reach
		var kj := maxi(0, ceili(float(cj0 - o) / float(s)))
		while o + kj * s <= cj1:
			var j := o + kj * s
			kj += 1
			if j < 0 or j >= _rgh:
				continue
			var z := _roz + (float(j) + 0.5) * CELL
			var ki := maxi(0, ceili(float(ci0 - o) / float(s)))
			while o + ki * s <= ci1:
				var i := o + ki * s
				ki += 1
				if i < 0 or i >= _rgw:
					continue
				var x := _rox + (float(i) + 0.5) * CELL
				if (x - sp.x) * (x - sp.x) + (z - sp.y) * (z - sp.y) <= PUB_NEAR_M * PUB_NEAR_M:
					_near[j * _rgw + i] = 1


## Bodenart einer Probe (Schicht m, unterste begehbare Schicht der Zelle low): höhere Schicht = Steg/Brücke (Gehweg); Wasser; Rasen/Erde;
## auf der freien Karte offener Boden (Hinterhof, Gasse – Passanten meiden ihn) oder Gehweg/Pflaster/Fahrbahn; Rasterstadt = Gehweg
func _pub_cell(x: float, z: float, m: int, low: int) -> float:
	if m != low:
		return PUB_PAVED
	if (_rlf[m] & F_WATER) != 0:
		return PUB_WATER
	var k := GroundSurface.kind_at(x, z)
	if k == GroundSurface.WATER:
		return PUB_WATER
	if k == GroundSurface.GRASS or k == GroundSurface.DIRT:
		return PUB_OPEN
	if _gi == null or not (_gi is Object) or not is_instance_valid(_gi):
		return PUB_PAVED
	if (int((_gi as Object).call("class_at", x, z)) & 127) == CLASS_OPEN:
		return PUB_YARD
	return PUB_PAVED


## Ort ohne Probezelle (kleiner als das Probenraster): Wert an seinem Anker
func _s11_anchor(p: int) -> float:
	var a := _wp[p]
	var i := int(floorf((a.x - _rox) / CELL))
	var j := int(floorf((a.z - _roz) / CELL))
	if i < 0 or j < 0 or i >= _rgw or j >= _rgh:
		return PUB_YARD
	var l := _rcf[j * _rgw + i]
	var low := -1
	var hit := -1
	while l >= 0:
		if (_rlf[l] & F_WALK) != 0:
			if low < 0 or _rly[l] < _rly[low]:
				low = l
			if l < _rlp.size() and _rlp[l] == p and (hit < 0 or absf(_rly[l] - a.y) < absf(_rly[hit] - a.y)):
				hit = l
		l = _rln[l]
	if hit < 0:
		return PUB_YARD
	var v := _pub_cell(a.x, a.z, hit, low)
	if hit == low:
		for sp in _spots:
			if (a.x - sp.x) * (a.x - sp.x) + (a.z - sp.y) * (a.z - sp.y) <= PUB_NEAR_M * PUB_NEAR_M:
				v += PUB_NEAR
				break
	return minf(v, 1.0)


## S11 Ende: Öffentlichkeit je Knoten (Orte: Mittel der Proben, dann Mittel mit den Nachbarorten über Kanten zu Fuß; Haus-Ebenen
## öffentlich 0,4 / privat 0; Decks 0,3; ohne Stadt der Karte alles 0) und statische Gefahr (Wasser × 0,3, Schützengasse 0,2, Privathaus
## 0,5) → Graph; Stats public_mean (Mittel über die Orte), s11_lanes
func _s11_finish() -> void:
	var places := mini(int(_g.get("place_count")), _n2)
	var water: PackedFloat32Array = _g.get("node_water")
	var nh: PackedInt32Array = _g.get("node_house")
	var houses: Array = _g.get("houses")
	var raw := PackedFloat32Array()
	raw.resize(_n2)
	raw.fill(0.0)
	var priv := PackedByteArray()   # 1 = Haus-Ebene eines Privathauses (hinein = Einbruch)
	priv.resize(_n2)
	priv.fill(0)
	for p in _n2:
		if p < places:
			raw[p] = _pub_sum[p] / float(_pub_cnt[p]) if _pub_cnt[p] > 0 else _s11_anchor(p)
		elif p < nh.size() and nh[p] >= 0:
			var hd: Variant = houses[nh[p]] if nh[p] < houses.size() else null
			var is_pub := hd is Dictionary and bool((hd as Dictionary).get("public", false))
			raw[p] = PUB_IN_PUBLIC if is_pub else PUB_IN_PRIVATE
			priv[p] = 0 if is_pub else 1
		else:
			raw[p] = PUB_DECK
	var pub := raw.duplicate()
	var ast: PackedInt32Array = _g.get("adj_start")
	var aed: PackedInt32Array = _g.get("adj_edge")
	var ea: PackedInt32Array = _g.get("edge_a")
	var eb: PackedInt32Array = _g.get("edge_b")
	var ek: PackedByteArray = _g.get("edge_kind")
	if ast.size() == _n2 + 1:
		for p in places:
			var sum := raw[p]
			var cnt := 1
			for k in range(ast[p], ast[p + 1]):
				var e := aed[k]
				if int(ek[e]) != K_WALK:
					continue
				var v := eb[e] if ea[e] == p else ea[e]
				if v >= 0 and v < places:
					sum += raw[v]
					cnt += 1
			pub[p] = sum / float(cnt)
	if _map_city == "off":
		pub.fill(0.0)
	var lane := _s11_lanes(places)
	var dng := PackedFloat32Array()
	dng.resize(_n2)
	dng.fill(0.0)
	var lanes := 0
	var mean := 0.0
	for p in _n2:
		var v := 0.0
		if p < places:
			v += DANGER_WATER * (water[p] if p < water.size() else 0.0)
			if lane[p] == 1:
				v += DANGER_LANE
				lanes += 1
			mean += pub[p]
		elif priv[p] == 1:
			v += DANGER_BREAKIN
		dng[p] = clampf(v, 0.0, 1.0)
	_g.set("node_public", pub)
	_g.set("node_danger", dng)
	_st["public_mean"] = snappedf(mean / float(maxi(places, 1)), 0.001)
	_st["s11_lanes"] = lanes
	_near = PackedByteArray()   # nur fürs Rechnen
	_pub_sum = PackedFloat32Array()
	_pub_cnt = PackedInt32Array()


## Schützengasse (a_karten 2.7): Orte auf einem Weg (Haupt/Flanke), die ein Aussichtspunkt mit Fächer ≥ LANE_M (Turmdach – nur dort
## reicht die Sicht des Spiels 64 m) laut S7 sieht
func _s11_lanes(places: int) -> PackedByteArray:
	var lane := PackedByteArray()
	lane.resize(_n2)
	lane.fill(0)
	var vs: PackedInt32Array = _g.get("vis_start")
	var vl: PackedInt32Array = _g.get("vis_list")
	if vs.size() != _n2 + 1 or _fan.size() != _n2 * FAN_DIRS:
		return lane
	var on_route := _route_nodes()
	for p in _n2:
		var top := 0
		for k in FAN_DIRS:
			top = maxi(top, int(_fan[p * FAN_DIRS + k]))
		if float(top) < LANE_M - 0.5:
			continue
		for i in range(vs[p], vs[p + 1]):
			var q := vl[i]
			if q >= 0 and q < places and on_route.has(q):
				lane[q] = 1
	return lane


## Zentralen der Stadt (faction_squads.hq_marks, has_method) → tac_graph.add_hq_zones – nur im Speicher, einmal je Lesen; stats hq_zones.
## Fehlen sie (K11: Gründung nach der Bereitmeldung), setzt main sie bei GO.
func _read_hq_zones() -> void:
	if _hq_read or _g == null or not _g.has_method("add_hq_zones"):
		return
	_hq_read = true
	var marks: Array = []
	var fs: Variant = _main.get("faction_squads") if _main != null and is_instance_valid(_main) else null
	if fs is Object and is_instance_valid(fs) and (fs as Object).has_method("hq_marks"):
		var mk: Variant = (fs as Object).call("hq_marks")
		if mk is Array:
			marks = mk
	_g.call("add_hq_zones", marks)
	var zs: Variant = _g.call("hq_zones")
	_st["hq_zones"] = (zs as Array).size() if zs is Array else 0


## Taktische Punkte (KONZEPT 3.3, Vertrag 9.1) aus S6/S7/S8/tt in einem Schritt – keine Dächer, INTERCEPT bleibt S6
func _tp_all() -> void:
	var bases: Array = _g.get("bases")
	var places := mini(int(_g.get("place_count")), _n2)
	var fronts: Dictionary = _g.get("fronts")
	var tk := PackedByteArray()
	var out := {"kind": tk, "pos": PackedVector3Array(), "node": PackedInt32Array(), "base": PackedInt32Array(),
			"ref": PackedInt32Array(), "val": PackedFloat32Array(), "pub": PackedByteArray()}
	_tp_encounter(bases, out)
	_weak_r = 0
	_weak_f = 0
	_tp_regroup(bases, fronts, places, out)
	_tp_fallback(bases, fronts, places, out)
	_tp_hide(out)
	_tp_overwatch(bases, places, out)
	var t3 := Time.get_ticks_usec()
	_tp_third(bases, places, out)   # E4a (2026-11-23), 5.1: nach den taktischen Punkten
	_st["third_ms"] = snappedf((Time.get_ticks_usec() - t3) / 1000.0, 0.01)
	_st["regroup_weak"] = _weak_r
	_st["fallback_weak"] = _weak_f
	_g.set("tp_kind", out["kind"])
	_g.set("tp_pos", out["pos"])
	_g.set("tp_node", out["node"])
	_g.set("tp_base", out["base"])
	_g.set("tp_ref", out["ref"])
	_g.set("tp_val", out["val"])
	_g.set("tp_pub", out["pub"])
	_count_points(out["kind"], out["base"], bases.size())
	_pi = 0
	_ph = 8


## Einen Punkt anhängen (out hält die Packed-Arrays; zurückschreiben, weil Packed-Arrays Werte sind)
static func _tp_add(out: Dictionary, kind: int, pos: Vector3, node: int, base: int, ref: int, val: float, pub: int) -> void:
	var k: PackedByteArray = out["kind"]
	k.append(kind)
	out["kind"] = k
	var p: PackedVector3Array = out["pos"]
	p.append(pos)
	out["pos"] = p
	var n: PackedInt32Array = out["node"]
	n.append(node)
	out["node"] = n
	var b: PackedInt32Array = out["base"]
	b.append(base)
	out["base"] = b
	var r: PackedInt32Array = out["ref"]
	r.append(ref)
	out["ref"] = r
	var v: PackedFloat32Array = out["val"]
	v.append(val)
	out["val"] = v
	var u: PackedByteArray = out["pub"]
	u.append(pub)
	out["pub"] = u


## Hauptweg von Basis a zum Ziel tk ("base:<b>" | "center"); leer ohne
static func _main_route(bases: Array, a: int, tk: String) -> PackedInt32Array:
	if a < 0 or a >= bases.size() or not (bases[a] is Dictionary):
		return PackedInt32Array()
	var routes: Variant = (bases[a] as Dictionary).get("routes")
	if not (routes is Dictionary) or not (routes as Dictionary).has(tk):
		return PackedInt32Array()
	var list: Array = (routes as Dictionary)[tk]
	return list[0] if not list.is_empty() and list[0] is PackedInt32Array else PackedInt32Array()


static func _arrival_of(bases: Array, a: int) -> PackedFloat32Array:
	if a < 0 or a >= bases.size() or not (bases[a] is Dictionary):
		return PackedFloat32Array()
	var arr: Variant = (bases[a] as Dictionary).get("arrival")
	return arr if arr is PackedFloat32Array else PackedFloat32Array()


## ENCOUNTER je geordnetem Basispaar (a, b): beide rennen ab GO ihren Hauptweg zur anderen Basis – der Knoten u auf dem Weg von a, an
## dem sich die beiden zuerst (kleinstes max(t_a(u), t_b(v))) auf ≤ 32 m nahekommen und u den Knoten v des Wegs von b sieht (S7)
func _tp_encounter(bases: Array, out: Dictionary) -> void:
	var nb := bases.size()
	for a in nb:
		var ta := _arrival_of(bases, a)
		for b in nb:
			if b == a:
				continue
			var ra := _main_route(bases, a, "base:%d" % b)
			var rb := _main_route(bases, b, "base:%d" % a)
			var tb := _arrival_of(bases, b)
			if ra.is_empty() or rb.is_empty() or ta.size() < _n2 or tb.size() < _n2:
				continue
			var best_t := INF
			var best_u := -1
			for u in ra:
				if u < 0 or u >= _n2 or int(_wk[u]) == N_LEVEL or ta[u] >= best_t:
					continue   # keine Haus-Ebene (kein Dach in E3)
				for v in rb:
					if v < 0 or v >= _n2:
						continue
					var t := maxf(ta[u], tb[v])
					if t >= best_t:
						continue
					var d := _wp[u] - _wp[v]
					if d.x * d.x + d.z * d.z > ENCOUNTER_M * ENCOUNTER_M:
						continue
					if u != v and not bool(_g.call("sees", u, v)):
						continue
					best_t = t
					best_u = u
			if best_u >= 0:
				_tp_add(out, TP_ENCOUNTER, _wp[best_u], best_u, a, b, best_t, 0)


## Anmarschpunkte einer Basis: Front-Orte (gegen jede andere Basis) auf ihren Wegen (Haupt + Flanken), aufsteigend
static func _approach_points(bases: Array, fronts: Dictionary, a: int) -> PackedInt32Array:
	var on := {}
	var routes: Variant = (bases[a] as Dictionary).get("routes")
	if routes is Dictionary:
		for tk in (routes as Dictionary).keys():
			for path in ((routes as Dictionary)[tk] as Array):
				for v in (path as PackedInt32Array):
					on[v] = true
	var hit := {}
	for o in bases.size():
		if o == a:
			continue
		var key := "%d:%d" % [mini(a, o), maxi(a, o)]
		if not fronts.has(key):
			continue
		for v in (fronts[key] as PackedInt32Array):
			if on.has(v):
				hit[v] = true
	var outp := PackedInt32Array(hit.keys())
	outp.sort()
	return outp


## REGROUP je Basis und Anmarschpunkt q: Orte 25–40 m vor q auf der eigenen Seite (t_Basis(Ort) < t_Basis(q)), von q nicht einsehbar
## (keine Richtung), Deckung für 4 Agenten (Summe der Plätze ≤ 6 m: PROP 1, WALL/CORNER 2); ≤ 2 je q, beste nach Deckung −
## Einsehbarkeit, je Basis jeder Ort einmal.
## E4a (2026-11-23), Vertrag 2 (7): Summe ≥ 2 genügt (Hauswand/Ecke zählt 2); fehlen solche Orte, füllt der Rückfall bis 2 auf: Orte
## 20–45 m vor q auf der eigenen Seite mit der kleinsten Einsehbarkeit (expo; von q aus gesehen zählt + 1), Wert um WEAK_PENALTY
## tiefer. Hat eine Basis keine Anmarschpunkte, gilt der Ort ihres Hauptwegs mit der kleinsten |t_a − t_o| als q; bleibt sie danach
## ohne Punkt, nimmt sie den am wenigsten einsehbaren früheren Ort ≤ REGROUP_RELAX_M vor q (je Basis ≥ 1).
func _tp_regroup(bases: Array, fronts: Dictionary, places: int, out: Dictionary) -> void:
	var kinds: PackedByteArray = _g.get("cover_kind")
	var tmp: Array = []
	for a in bases.size():
		var ta := _arrival_of(bases, a)
		if ta.size() < places:
			continue
		var used := {}
		var qs := _approach_points(bases, fronts, a)
		if qs.is_empty():
			var q0 := _front_guess(bases, a)
			if q0 >= 0:
				qs = PackedInt32Array([q0])
		var made := 0
		for q in qs:
			if q < 0 or q >= _n2:
				continue
			var good: Array = []
			var weak: Array = []
			for k in places:
				if used.has(k) or ta[k] == INF or ta[k] >= ta[q]:
					continue
				var d := Vector2(_wp[k].x - _wp[q].x, _wp[k].z - _wp[q].z).length()
				if d < REGROUP_FB_MIN_M or d > REGROUP_FB_MAX_M:
					continue
				var seen := bool(_g.call("sees", q, k)) or bool(_g.call("sees", k, q))
				if not seen and d >= REGROUP_MIN_M and d <= REGROUP_MAX_M:
					_g.call("covers_near", _wp[k], REGROUP_COVER_M, Vector3.INF, tmp)
					var sum := 0
					for c in tmp:
						sum += 1 if int(kinds[int(c)]) == C_PROP else 2
					if sum >= REGROUP_COVER_SUM:
						good.append([float(mini(sum, 12)) * 0.25 - _expo[k], k])
						continue
				weak.append([-_expo[k] - (1.0 if seen else 0.0) - WEAK_PENALTY, k])
			made += _take_points(out, TP_REGROUP, good, weak, REGROUP_PER_POINT, used, a, q)
		if made == 0 and not qs.is_empty():
			# je Basis ≥ 1: jeder frühere Ort ≤ REGROUP_RELAX_M vor dem ersten Anmarschpunkt, der am wenigsten einsehbare
			var q1 := qs[0]
			var relax: Array = []
			for k in places:
				if k == q1 or ta[k] == INF or ta[k] >= ta[q1]:
					continue
				if Vector2(_wp[k].x - _wp[q1].x, _wp[k].z - _wp[q1].z).length() > REGROUP_RELAX_M:
					continue
				relax.append([-_expo[k] - WEAK_PENALTY * 2.0, k])
			_take_points(out, TP_REGROUP, [], relax, 1, used, a, q1)


## E4a (2026-11-23): die besten aus good (Deckungsregel), dann aus weak (Rückfall) bis per; je Ort einmal (used); Rückgabe = Zahl.
## Lage = Knoten; tp_ref = Bezug (Anmarschpunkt/Front-Ort).
func _take_points(out: Dictionary, kind: int, good: Array, weak: Array, per: int, used: Dictionary, base: int, ref: int) -> int:
	var by_val := func(x: Array, y: Array) -> bool: return float(x[0]) > float(y[0]) or (float(x[0]) == float(y[0]) and int(x[1]) < int(y[1]))
	good.sort_custom(by_val)
	weak.sort_custom(by_val)
	var n := 0
	for list_i in 2:
		var list: Array = good if list_i == 0 else weak
		for cd in list:
			if n >= per:
				return n
			var k := int(cd[1])
			if used.has(k):
				continue
			used[k] = true
			_tp_add(out, kind, _wp[k], k, base, ref, float(cd[0]), 0)
			n += 1
			if list_i == 1:
				if kind == TP_REGROUP:
					_weak_r += 1
				else:
					_weak_f += 1
	return n


## E4a (2026-11-23): Ersatz-Anmarschpunkt einer Basis ohne Front-Orte auf ihren Wegen – der Ort ihres Hauptwegs zu einer anderen
## Basis mit der kleinsten |t_a − t_o| (−1 = keiner)
func _front_guess(bases: Array, a: int) -> int:
	var ta := _arrival_of(bases, a)
	var best := -1
	var best_v := INF
	for o in bases.size():
		if o == a:
			continue
		var to := _arrival_of(bases, o)
		for v in _main_route(bases, a, "base:%d" % o):
			if v < 0 or v >= ta.size() or v >= to.size() or ta[v] == INF or to[v] == INF:
				continue
			var dv := absf(ta[v] - to[v])
			if dv < best_v:
				best_v = dv
				best = v
	return best


## FALLBACK je Front einer Basis (gegen jede andere Basis): Bezug f = Front-Ort auf dem Hauptweg dorthin (sonst der früheste der Front);
## 2 Orte ≤ 60 m von f, die die Basis ≥ 3 s früher erreicht als f, mit Deckung, die zu f schützt (cover_protects); Lage = der nächste
## schützende Platz
func _tp_fallback(bases: Array, fronts: Dictionary, places: int, out: Dictionary) -> void:
	var cpos: PackedVector3Array = _g.get("cover_pos")
	var tmp: Array = []
	for a in bases.size():
		var ta := _arrival_of(bases, a)
		if ta.size() < places:
			continue
		for o in bases.size():
			if o == a:
				continue
			var key := "%d:%d" % [mini(a, o), maxi(a, o)]
			if not fronts.has(key) or (fronts[key] as PackedInt32Array).is_empty():
				continue
			var front: PackedInt32Array = fronts[key]
			var f := -1
			for v in _main_route(bases, a, "base:%d" % o):
				if front.has(v):
					f = v
					break
			if f < 0:
				for v in front:
					if v < places and (f < 0 or ta[v] < ta[f]):
						f = v
			if f < 0 or f >= _n2 or ta[f] == INF:
				continue
			var limit := ta[f] - FALLBACK_BACK_S
			var cands: Array = []
			var weak: Array = []   # E4a (2026-11-23), Vertrag 2 (7): „Sicht brechen“ – [Wert, Knoten]
			for k in places:
				if ta[k] == INF or ta[k] > limit:
					continue
				if Vector2(_wp[k].x - _wp[f].x, _wp[k].z - _wp[f].z).length() > FALLBACK_NEAR_M:
					continue
				_g.call("covers_near", _wp[k], FALLBACK_COVER_M, _wp[f], tmp)
				if tmp.is_empty():
					weak.append([_break_value(k, f, front) - 0.05 * absf(limit - ta[k]), k])
					continue
				var val := float(mini(tmp.size(), 6)) * 0.5 - _expo[k] - 0.05 * absf(limit - ta[k])
				cands.append([val, k, int(tmp[0])])
			cands.sort_custom(func(x: Array, y: Array) -> bool: return float(x[0]) > float(y[0]) or (float(x[0]) == float(y[0]) and int(x[1]) < int(y[1])))
			var n := 0
			for i in mini(FALLBACK_PER_FRONT, cands.size()):
				var cd: Array = cands[i]
				_tp_add(out, TP_FALLBACK, cpos[int(cd[2])], int(cd[1]), a, f, float(cd[0]), 0)
				n += 1
			if n >= FALLBACK_PER_FRONT:
				continue
			# E4a (2026-11-23): fehlt Deckung mit Schutz zur Front – der Ort hinter der Front mit der kleinsten Sicht zur Front;
			# ohne Ort mit 3 s Vorsprung jeder frühere Ort ≤ FALLBACK_RELAX_M, zuletzt der Ort der Basis (je Basis und Front ≥ 1)
			if weak.is_empty():
				for k in places:
					if k == f or ta[k] == INF or ta[k] >= ta[f]:
						continue
					if Vector2(_wp[k].x - _wp[f].x, _wp[k].z - _wp[f].z).length() > FALLBACK_RELAX_M:
						continue
					weak.append([_break_value(k, f, front) - WEAK_PENALTY, k])
			if weak.is_empty() and n == 0:
				var bp := int(_g.call("base_place", a))
				if bp >= 0 and bp < _n2 and bp != f:
					weak.append([-WEAK_PENALTY * 3.0, bp])
			var used := {}
			for i in mini(FALLBACK_PER_FRONT, cands.size()):
				used[int((cands[i] as Array)[1])] = true
			_take_points(out, TP_FALLBACK, [], weak, FALLBACK_PER_FRONT - n, used, a, f)


## E4a (2026-11-23), Vertrag 2 (7): Wert „Sicht brechen“ des Orts k gegen die Front (Bezug f): je Front-Ort, der k sieht, −1 (f selbst
## −2), dazu − Einsehbarkeit und − WEAK_PENALTY – kleinste Sicht zur Front zuerst
func _break_value(k: int, f: int, front: PackedInt32Array) -> float:
	var seen := 0.0
	for v in front:
		if v != k and v >= 0 and v < _n2 and bool(_g.call("sees", v, k)):
			seen += 2.0 if v == f else 1.0
	if f != k and not front.has(f) and bool(_g.call("sees", f, k)):
		seen += 2.0
	return -seen - _expo[k] - WEAK_PENALTY


## HIDE: Deckungsplätze mit cover_hides und Einsehbarkeit ihres Orts ≤ 0,2 sowie je Haus ein Punkt im Erdgeschoss ≤ INDOOR_SIGHT hinter
## seiner ersten Tür (Einsehbarkeit des GF-Knotens ≤ 0,3; tp_ref = Haus, tp_pub = öffentliches Haus); höchstens 2 je Knoten, ≤ 40,
## die am wenigsten einsehbaren zuerst. Keine Basis (tp_base −1).
func _tp_hide(out: Dictionary) -> void:
	var cands: Array = []   # [Wert, Folge, Lage, Knoten, Bezug, öffentlich]
	var cpos: PackedVector3Array = _g.get("cover_pos")
	var chid: PackedByteArray = _g.get("cover_hides")
	var cplace: PackedInt32Array = _g.get("cover_place")
	var order := 0
	for c in cpos.size():
		var nd := cplace[c]
		if chid[c] == 0 or nd < 0 or nd >= _n2 or _expo[nd] > HIDE_EXPO:
			continue
		cands.append([1.0 - _expo[nd], order, cpos[c], nd, -1, 0])
		order += 1
	var houses: Array = _g.get("houses")
	var door_of := {}
	for pd in (_g.get("portals") as Array):
		if pd is Dictionary and str((pd as Dictionary).get("kind", "")) == "DOOR" and not door_of.has(int((pd as Dictionary).get("house", -1))):
			door_of[int((pd as Dictionary).get("house", -1))] = (pd as Dictionary).get("pos", Vector3.INF)
	for hi in houses.size():
		var hd: Variant = houses[hi]
		if not (hd is Dictionary):
			continue
		var gf := int(((hd as Dictionary).get("nodes", {}) as Dictionary).get("GF", -1))
		if gf < 0 or gf >= _n2 or _expo[gf] > HIDE_GF_EXPO or not door_of.has(hi):
			continue
		var door: Variant = door_of[hi]
		if not (door is Vector3) or not (door as Vector3).is_finite():
			continue
		var g := _wp[gf]
		var flat := Vector3(g.x - (door as Vector3).x, 0.0, g.z - (door as Vector3).z)
		var dist := flat.length()
		var at := g
		if dist > 0.01:
			at = (door as Vector3) + flat / dist * minf(Config.INDOOR_SIGHT, dist)
			at.y = g.y
		cands.append([1.0 - _expo[gf], order, at, gf, hi, 1 if bool((hd as Dictionary).get("public", false)) else 0])
		order += 1
	cands.sort_custom(func(x: Array, y: Array) -> bool: return float(x[0]) > float(y[0]) or (float(x[0]) == float(y[0]) and int(x[1]) < int(y[1])))
	var per := {}
	var n := 0
	for cd in cands:
		if n >= HIDE_MAX:
			break
		var nd := int(cd[3])
		if int(per.get(nd, 0)) >= 2:
			continue
		per[nd] = int(per.get(nd, 0)) + 1
		_tp_add(out, TP_HIDE, cd[2], nd, -1, int(cd[4]), float(cd[0]), int(cd[5]))
		n += 1


## OVERWATCH: Orte draußen (N_PLACE – keine Dächer in E3) mit langem Fächer (größter Wert ≥ 25 m), die Knoten von ≥ 2 verschiedenen
## Wegen (Haupt/Flanken je Ziel) ANDERER Basen sehen; je Basis nach Wert (Wege + Fächer/100), reihum über die Basen, ≤ 20 gesamt.
## tp_ref = die Gegenbasis mit den meisten gesehenen Wegen.
func _tp_overwatch(bases: Array, places: int, out: Dictionary) -> void:
	var nb := bases.size()
	if nb < 2:
		return
	var vs: PackedInt32Array = _g.get("vis_start")
	var vl: PackedInt32Array = _g.get("vis_list")
	if vs.size() != _n2 + 1:
		return
	var bits := PackedInt64Array()
	bits.resize(_n2)
	bits.fill(0)
	var route_base := PackedInt32Array()
	for b in nb:
		var routes: Variant = (bases[b] as Dictionary).get("routes") if bases[b] is Dictionary else null
		if not (routes is Dictionary):
			continue
		var keys: Array = (routes as Dictionary).keys()
		keys.sort()
		for tk in keys:
			for path in ((routes as Dictionary)[tk] as Array):
				var pp: PackedInt32Array = path
				if pp.is_empty() or route_base.size() >= 62:
					continue
				var rid := route_base.size()
				route_base.append(b)
				for v in pp:
					if v >= 0 and v < _n2:
						bits[v] = bits[v] | (1 << rid)
	var per_base: Array = []
	for b in nb:
		per_base.append([])
	for p in places:
		if p >= _n2 or int(_wk[p]) != N_PLACE:
			continue
		var top := 0
		for k in FAN_DIRS:
			top = maxi(top, int(_fan[p * FAN_DIRS + k]))
		if float(top) < OVERWATCH_FAN_M:
			continue
		var seen := 0
		for i in range(vs[p], vs[p + 1]):
			seen = seen | bits[vl[i]]
		if seen == 0:
			continue
		for a in nb:
			var count := 0
			var by := {}
			for rid in route_base.size():
				if route_base[rid] == a or (seen & (1 << rid)) == 0:
					continue
				count += 1
				by[route_base[rid]] = int(by.get(route_base[rid], 0)) + 1
			if count < OVERWATCH_ROUTES:
				continue
			var ref := -1
			for o in by.keys():
				if ref < 0 or int(by[o]) > int(by[ref]) or (int(by[o]) == int(by[ref]) and int(o) < ref):
					ref = int(o)
			(per_base[a] as Array).append([float(count) + float(top) / 100.0, p, ref])
	for a in nb:
		(per_base[a] as Array).sort_custom(func(x: Array, y: Array) -> bool: return float(x[0]) > float(y[0]) or (float(x[0]) == float(y[0]) and int(x[1]) < int(y[1])))
	var n := 0
	var round_i := 0
	var more := true
	while n < OVERWATCH_MAX and more:
		more = false
		for a in nb:
			var list: Array = per_base[a]
			if round_i < list.size() and n < OVERWATCH_MAX:
				var cd: Array = list[round_i]
				_tp_add(out, TP_OVERWATCH, _wp[int(cd[1])], int(cd[1]), a, int(cd[2]), float(cd[0]), 0)
				n += 1
				more = true
		round_i += 1


## E4a (2026-11-23), Vertrag 5.1 – THIRD je ungeordnetem Basispaar (a, b) (nur mit ≥ 3 Basen): Bezug sind die ENCOUNTER-Punkte beider
## Richtungen (Knoten u auf dem Weg von a bzw. b, Treffzeit = Ankunft dieser Basis an u). Kandidat = Ort draußen ≤ THIRD_RADIUS_M um
## einen davon, den eine dritte Basis c bis Treffzeit + THIRD_LATE_S erreicht; Wert = Deckung (Summe ≤ 6 m: PROP 1, WALL/CORNER 2,
## höchstens 12) × 0,25 − Einsehbarkeit. Reihum über die dritten Basen, je Ort einmal, ≤ THIRD_PER_PAIR je Paar; tp_base = c,
## tp_ref = a · 8 + b (a < b). Nur Daten – die CPU prüft Ankunft und Lage beim Gebrauch selbst (Vertrag 3.5).
func _tp_third(bases: Array, places: int, out: Dictionary) -> void:
	var nb := bases.size()
	if nb < 3:
		return
	var kinds: PackedByteArray = _g.get("cover_kind")
	var ok: PackedByteArray = (out["kind"] as PackedByteArray).duplicate()
	var on: PackedInt32Array = (out["node"] as PackedInt32Array).duplicate()
	var ob: PackedInt32Array = (out["base"] as PackedInt32Array).duplicate()
	var orf: PackedInt32Array = (out["ref"] as PackedInt32Array).duplicate()
	var tmp: Array = []
	for a in nb:
		for b in range(a + 1, nb):
			var encs: Array = []   # [Knoten, Grenze s]
			for i in ok.size():
				if int(ok[i]) != TP_ENCOUNTER:
					continue
				if not ((ob[i] == a and orf[i] == b) or (ob[i] == b and orf[i] == a)):
					continue
				var tsrc := _arrival_of(bases, ob[i])
				var u := on[i]
				if u >= 0 and u < tsrc.size() and tsrc[u] < INF:
					encs.append([u, tsrc[u] + THIRD_LATE_S])
			if encs.is_empty():
				continue
			var lists: Array = []
			for c in nb:
				if c == a or c == b:
					continue
				var tc := _arrival_of(bases, c)
				if tc.size() < places:
					continue
				var cands: Array = []
				for k in places:
					if tc[k] == INF or int(_wk[k]) != N_PLACE:
						continue
					var near := false
					for e in encs:
						var ep := _wp[int(e[0])]
						if tc[k] <= float(e[1]) and Vector2(_wp[k].x - ep.x, _wp[k].z - ep.z).length() <= THIRD_RADIUS_M:
							near = true
							break
					if not near:
						continue
					_g.call("covers_near", _wp[k], THIRD_COVER_M, Vector3.INF, tmp)
					var sum := 0
					for cc in tmp:
						sum += 1 if int(kinds[int(cc)]) == C_PROP else 2
					cands.append([float(mini(sum, 12)) * 0.25 - _expo[k], k, c])
				cands.sort_custom(func(x: Array, y: Array) -> bool: return float(x[0]) > float(y[0]) or (float(x[0]) == float(y[0]) and int(x[1]) < int(y[1])))
				lists.append(cands)
			var used := {}
			var n := 0
			var idx := 0
			var more := true
			while n < THIRD_PER_PAIR and more:
				more = false
				for li in lists.size():
					var list: Array = lists[li]
					var j := idx
					while j < list.size() and used.has(int((list[j] as Array)[1])):
						j += 1
					if j >= list.size():
						continue
					more = true
					if n >= THIRD_PER_PAIR:
						break
					var cd: Array = list[j]
					used[int(cd[1])] = true
					_tp_add(out, TP_THIRD, _wp[int(cd[1])], int(cd[1]), int(cd[2]), a * 8 + b, float(cd[0]), 0)
					n += 1
				idx += 1


func _count_points(kinds: PackedByteArray, tbase := PackedInt32Array(), nb := 0) -> void:
	var c := [0, 0, 0, 0, 0, 0]
	for k in kinds:
		if int(k) >= 0 and int(k) < 6:
			c[int(k)] += 1
	_st["tp_encounter"] = c[TP_ENCOUNTER]
	_st["tp_regroup"] = c[TP_REGROUP]
	_st["tp_fallback"] = c[TP_FALLBACK]
	_st["tp_hide"] = c[TP_HIDE]
	_st["tp_overwatch"] = c[TP_OVERWATCH]
	_st["tp_third"] = c[TP_THIRD]   # E4a (2026-11-23)
	# E4a (2026-11-23), 7.6: REGROUP/FALLBACK je Basis
	var rn: Array = []
	var fn: Array = []
	for b in nb:
		rn.append(0)
		fn.append(0)
	if tbase.size() == kinds.size():
		for i in kinds.size():
			var b := tbase[i]
			if b < 0 or b >= nb:
				continue
			if int(kinds[i]) == TP_REGROUP:
				rn[b] = int(rn[b]) + 1
			elif int(kinds[i]) == TP_FALLBACK:
				fn[b] = int(fn[b]) + 1
	_st["regroup_n"] = rn
	_st["fallback_n"] = fn


## Stufe 2 fertig: level 2, Zählwerte in counts["s78"] (für den Cache-Treffer), Cache neu schreiben
func _s78_commit() -> void:
	_g.set("level", 2)
	_g.set("s78_failed", false)
	_g.set("why", "")
	var cnt: Variant = _g.get("counts")
	var cd: Dictionary = cnt if cnt is Dictionary else {}
	cd["s78"] = {"rays": _rays, "s7_ms": snappedf(float(_st["s7_ms"]), 0.01), "s8_ms": snappedf(float(_st["s8_ms"]), 0.01),
		"tt_ms": snappedf(float(_st["tt_ms"]), 0.01), "tp_ms": snappedf(float(_st["tp_ms"]), 0.01),
		# E4a (2026-11-23): S11/THIRD/Rückfälle (für den Cache-Treffer)
		"s11_ms": snappedf(float(_st["s11_ms"]), 0.01), "third_ms": float(_st["third_ms"]), "s11_lanes": int(_st["s11_lanes"]),
		"s11_spots": int(_st["s11_spots"]), "regroup_weak": int(_st["regroup_weak"]), "fallback_weak": int(_st["fallback_weak"])}
	_g.set("counts", cd)
	_st["level"] = 2
	_st["rays"] = _rays
	if _cache_file != "" and not _cache_save(_cache_file, _g):
		_st["cache"] = "error"
	_fin = true


## Stufe 2 aufgegeben (Rechenzeit): level bleibt 1, Vermerk nur im Graphen dieser Partie
## MP-PRÜFUNG (2026-11-30): KEIN Cache-Schreiben mehr – die Aufgabe ist oft ein einzelner Ruckler (Shader-Kompilierung, Laden), der
## nächste Partiestart versucht Stufe 2 neu (der Cache wird nur bei Erfolg in _s78_commit geschrieben)
func _s78_give_up(why_text: String) -> void:
	if _g != null:
		_g.set("s78_failed", true)
		_g.set("why", why_text)
	_st["s78_failed"] = true
	_st["why"] = why_text
	_st["rays"] = _rays
	_fin = true


## Zählwerte der Stufe 2 aus einem fertigen Graphen (Cache-Treffer: level 2 oder Vermerk)
func _count2(g: Object) -> void:
	var cp: PackedVector3Array = g.get("cover_pos")
	_st["covers"] = cp.size()
	_st["tt_nodes"] = int(g.get("tt_n"))
	_count_points(g.get("tp_kind"), g.get("tp_base"), (g.get("bases") as Array).size())   # E4a (2026-11-23): je Basis
	var cnt: Variant = g.get("counts")
	if cnt is Dictionary and (cnt as Dictionary).get("s78") is Dictionary:
		var s78: Dictionary = (cnt as Dictionary)["s78"]
		_st["rays"] = int(s78.get("rays", 0))
		# E4a (2026-11-23): Zählwerte des Baus (Zeiten bleiben 0 – beim Treffer lief nichts)
		for k in ["s11_lanes", "s11_spots", "regroup_weak", "fallback_weak"]:
			_st[k] = int(s78.get(k, 0))
	# E4a (2026-11-23): Öffentlichkeit aus dem Graphen
	var pub: PackedFloat32Array = g.get("node_public")
	var places := mini(int(g.get("place_count")), pub.size())
	var sum := 0.0
	for p in places:
		sum += pub[p]
	_st["public_mean"] = snappedf(sum / float(maxi(places, 1)), 0.001) if places > 0 else 0.0
	_st["level"] = int(g.get("level"))


func _finish_line() -> void:
	for k in ["s7_ms", "s8_ms", "tt_ms", "tp_ms", "s11_ms"]:
		_st[k] = snappedf(float(_st[k]), 0.01)
	_st["line"] = str(_st["line"]) + " · S7 %.1f ms · S8 %.1f · TT %.1f · TP %.1f · rays %d · covers %d · tt %d · level %d%s" % [
		float(_st["s7_ms"]), float(_st["s8_ms"]), float(_st["tt_ms"]), float(_st["tp_ms"]), int(_st["rays"]), int(_st["covers"]),
		int(_st["tt_nodes"]), int(_st["level"]), " · S7-S8 FAILED" if bool(_st["s78_failed"]) else ""]
	_st["line_e4a"] = _line_e4a()
	_st["line"] = str(_st["line"]) + _line_e4a()


## E4a (2026-11-23), 5.1: Zusatz der [AI]-Zeile – S11, Paare, THIRD, REGROUP/FALLBACK je Basis, Öffentlichkeit, Zentralen, Marken
func _line_e4a() -> String:
	return " · S11 %.1f ms · pairs %d · third %d (%.1f ms) · regroup %s · fallback %s · public %.2f · hq %d · AI: %s · %d HINTS" % [
		float(_st["s11_ms"]), int(_st["s6_pairs"]), int(_st["tp_third"]), float(_st["third_ms"]), str(_st["regroup_n"]),
		str(_st["fallback_n"]), float(_st["public_mean"]), int(_st["hq_zones"]), str(_st["hints"]), int(_st["marks_n"])]


## BOT_PERF aus mp_tuning (per load(); {} ohne)
static func _perf() -> Dictionary:
	var t: Variant = load(MP_TUNING_PATH) if ResourceLoader.exists(MP_TUNING_PATH) else null
	if t is Script:
		var p: Variant = (t as Script).get_script_constant_map().get("BOT_PERF")
		if p is Dictionary:
			return p
	return {}


## Deckungsobjekte der Stadt (interiors.props, sonst combat.destruction.props); null ohne
static func _props_of(main: Node) -> Object:
	var it: Variant = main.get("interiors")
	if it is Object and is_instance_valid(it):
		var pv: Variant = (it as Object).get("props")
		if pv is Object and is_instance_valid(pv):
			return pv
	var cb: Variant = main.get("combat")
	if cb is Object and is_instance_valid(cb):
		var d: Variant = (cb as Object).get("destruction")
		if d is Object and is_instance_valid(d):
			var pv2: Variant = (d as Object).get("props")
			if pv2 is Object and is_instance_valid(pv2):
				return pv2
	return null


# ==============================================================================
#  HILFEN
# ==============================================================================

func _node(pos: Vector3, kind: int, house: int) -> int:
	_np.append(pos)
	_nk.append(kind)
	_ns.append(-1)
	_nc.append(0)
	_nh.append(house)
	return _np.size() - 1


func _edge(a: int, b: int, t: float, meters: float, kind: int, width: float) -> int:
	_ea.append(a)
	_eb.append(b)
	_et.append(maxf(t, 0.01))
	_el.append(meters)
	_ek.append(kind)
	_ew.append(width)
	_ec.append(-1)
	_eo.append(1)
	return _ea.size() - 1


## Baustand in den TacGraph schreiben (Raster, Knoten, Kanten, Häuser, Portale, Regeln) und die Nachbarliste bauen
func _commit_graph() -> void:
	var g := _g
	g.set("cell", CELL)
	g.set("origin", Vector2(_ox, _oz))
	g.set("gw", _gw)
	g.set("gh", _gh)
	g.set("cell_first", _cf)
	g.set("lay_y", _ly)
	g.set("lay_next", _ln)
	g.set("lay_flags", _lfl)
	g.set("lay_comp", _lcomp)
	g.set("lay_place", _lplace)
	g.set("components", int(_st["components"]))
	g.set("node_pos", _np)
	g.set("node_kind", _nk)
	g.set("node_sector", _ns)
	g.set("node_cells", _nc)
	g.set("node_house", _nh)
	g.set("edge_a", _ea)
	g.set("edge_b", _eb)
	g.set("edge_t", _et)
	g.set("edge_len", _el)
	g.set("edge_kind", _ek)
	g.set("edge_w", _ew)
	g.set("edge_cond", _ec)
	g.set("edge_open", _eo)
	g.set("houses", _houses)
	g.set("portals", _portals)
	g.set("rules", _rules)
	# E4a (2026-11-23), 5.1: Wasseranteil je Knoten (Orte aus S2, Haus-Ebenen und Decks 0) – is_water schon auf level 1
	var wat := PackedFloat32Array()
	wat.resize(_np.size())
	wat.fill(0.0)
	for p in mini(_place_n.size(), _np.size()):
		if _place_n[p] > 0:
			wat[p] = float(_place_water[p]) / float(_place_n[p])
	g.set("node_water", wat)
	g.call("build_adjacency")


func _place_at(p: Vector3) -> int:
	return int(_g.call("place_at", p)) if p.is_finite() else -1


## Orte der Schichten in einem Rechteck (x/z) mit einer Höhe nahe y, aufsteigend
func _places_in(lo: Vector2, hi: Vector2, y: float) -> PackedInt32Array:
	var found := {}
	var i0 := maxi(int(floorf((lo.x - _ox) / CELL)), 0)
	var i1 := mini(int(floorf((hi.x - _ox) / CELL)), _gw - 1)
	var j0 := maxi(int(floorf((lo.y - _oz) / CELL)), 0)
	var j1 := mini(int(floorf((hi.y - _oz) / CELL)), _gh - 1)
	for j in range(j0, j1 + 1):
		for i in range(i0, i1 + 1):
			var l := _cf[j * _gw + i]
			while l >= 0:
				if _lplace[l] >= 0 and absf(_ly[l] - y) <= LAYER_GAP:
					found[_lplace[l]] = true
				l = _ln[l]
	var out := PackedInt32Array(found.keys())
	out.sort()
	return out


## Mitte der Karte: erster Punkt von markers.zone der mp-Ebene (INF ohne)
func _zone_of(mission: Dictionary) -> Vector3:
	var mp: Variant = mission.get("mp")
	if not (mp is Dictionary):
		return Vector3.INF
	var markers: Variant = (mp as Dictionary).get("markers")
	if not (markers is Dictionary):
		return Vector3.INF
	var zone: Variant = (markers as Dictionary).get("zone")
	if not (zone is Array) or (zone as Array).is_empty() or not ((zone as Array)[0] is Array):
		return Vector3.INF
	var z: Array = (zone as Array)[0]
	if z.size() < 3:
		return Vector3.INF
	return Vector3(float(z[0]), float(z[1]), float(z[2]))


static func _ids(o: Object, method: String) -> Array:
	if o == null or not o.has_method(method):
		return []
	var v: Variant = o.call(method)
	var out: Array = []
	if v is Array:
		for id in (v as Array):
			out.append(str(id))
	return out


func _late() -> bool:
	return Time.get_ticks_usec() - _t0 > ABORT_US


func _fail(why: String) -> Object:
	_st["error"] = why
	_st["level"] = 0
	return _finish(null)


func _finish(g: Object) -> Object:
	_st["total_ms"] = snappedf((Time.get_ticks_usec() - _t0) / 1000.0, 0.01)
	for k in ["s1_ms", "s2_ms", "s35_ms", "s6_ms"]:
		_st[k] = snappedf(float(_st[k]), 0.01)
	if g != null:
		_st["level"] = int(g.get("level"))
	_st["line"] = "[AI] map_reader S1 %.1f ms · S2 %.1f · S3–S5 %.1f · S6 %.1f · total %.1f · cache %s · level %d%s" % [
		float(_st["s1_ms"]), float(_st["s2_ms"]), float(_st["s35_ms"]), float(_st["s6_ms"]), float(_st["total_ms"]),
		str(_st["cache"]), int(_st["level"]), (" · " + str(_st["error"]) if str(_st["error"]) != "" else
		(" · " + str(_st["why"]) if str(_st["why"]) != "" else ""))]
	# VS PC 1.0 (E3) (2026-11-23): Engstellen neu (Kanten / Hälse / Portale)
	_st["line"] = str(_st["line"]) + " · chokes %d/%d/%d" % [int(_st["chokes_walk"]), int(_st["chokes_neck"]), int(_st["chokes_portal"])]
	# E4a (2026-11-23), 5.1: Paare und Marken schon auf level 1 (Marken liest erst E4b – AUTO)
	_st["line"] = str(_st["line"]) + " · pairs %d · AI: %s · %d HINTS" % [int(_st["s6_pairs"]), str(_st["hints"]), int(_st["marks_n"])]
	return g


## Zählwerte für stats() aus einem fertigen Graphen (auch Cache-Treffer)
func _count(g: Object) -> void:
	var counts: Variant = g.get("counts")
	var lf: PackedByteArray = g.get("lay_flags")
	var walk := 0
	var used := 0
	if counts is Dictionary and (counts as Dictionary).has("walkable"):
		walk = int((counts as Dictionary)["walkable"])
		used = int((counts as Dictionary).get("cells", 0))
	else:
		var cf: PackedInt32Array = g.get("cell_first")
		for f in lf:
			if (f & F_WALK) != 0:
				walk += 1
		for c in cf:
			if c >= 0:
				used += 1
	var paths := 0
	for b in (g.get("bases") as Array):
		for tk in ((b as Dictionary)["routes"] as Dictionary).keys():
			for p in (((b as Dictionary)["routes"] as Dictionary)[tk] as Array):
				if not (p as PackedInt32Array).is_empty():
					paths += 1
	_st["cells"] = used
	_st["layers"] = lf.size()
	_st["walkable"] = walk
	_st["components"] = int(g.get("components"))
	_st["places"] = int(g.get("place_count"))
	_st["chokes"] = (g.get("chokes") as PackedInt32Array).size()
	_st["chokes_walk"] = int(_st["chokes"])   # VS PC 1.0 (E3) (2026-11-23): Engstellen neu
	_st["chokes_neck"] = (g.get("choke_pts") as PackedVector3Array).size()
	_st["chokes_portal"] = (g.get("choke_portals") as PackedInt32Array).size()
	_st["houses"] = (g.get("houses") as Array).size()
	_st["portals"] = (g.get("portals") as Array).size()
	_st["paths"] = paths
	_st["bases"] = (g.get("bases") as Array).size()
	_st["probes"] = int(g.get("probes"))
	_st["calib"] = snappedf(float(g.get("calib")), 0.001)
	# E4a (2026-11-23), 5.1: ungeordnete Basispaare mit Hauptweg (beide Richtungen) – K9 mit 4 Basen: 6
	var bl: Array = g.get("bases")
	var pairs := 0
	for a in bl.size():
		for b in range(a + 1, bl.size()):
			if not _main_route(bl, a, "base:%d" % b).is_empty() and not _main_route(bl, b, "base:%d" % a).is_empty():
				pairs += 1
	_st["s6_pairs"] = pairs


# ==============================================================================
#  CACHE
# ==============================================================================

## Datei: "SW2T" + VERSION (u32) + Länge (u32) + md5 des Inhalts (16) + to_bytes(). Kaputt/fremd → null (neu rechnen, cache "error").
func _cache_load(file: String, key: String) -> Object:
	if not FileAccess.file_exists(file):
		return null
	var f := FileAccess.open(file, FileAccess.READ)
	if f == null:
		_st["cache"] = "error"
		return null
	var size_all := f.get_length()
	if size_all < CACHE_HEAD:
		_st["cache"] = "error"
		return null
	var magic := f.get_buffer(4).get_string_from_ascii()
	var ver := f.get_32()
	var size := f.get_32()
	var sum := f.get_buffer(16)
	if magic != CACHE_MAGIC or ver != VERSION or size != size_all - CACHE_HEAD:
		_st["cache"] = "error"
		return null
	var payload := f.get_buffer(size)
	f.close()
	if payload.size() != size or _md5(payload) != sum:
		_st["cache"] = "error"
		return null
	var g: Variant = _tac.call("from_bytes", payload)
	if not (g is Object) or str((g as Object).get("key")) != key or int((g as Object).get("level")) < 1:
		_st["cache"] = "error"
		return null
	return g


func _cache_save(file: String, g: Object) -> bool:
	var dir := file.get_base_dir()
	if not DirAccess.dir_exists_absolute(dir) and DirAccess.make_dir_recursive_absolute(dir) != OK:
		return false
	var payload: PackedByteArray = g.call("to_bytes")
	var f := FileAccess.open(file, FileAccess.WRITE)
	if f == null:
		return false
	f.store_buffer(CACHE_MAGIC.to_ascii_buffer())
	f.store_32(VERSION)
	f.store_32(payload.size())
	f.store_buffer(_md5(payload))
	f.store_buffer(payload)
	f.close()
	return true


static func _md5(b: PackedByteArray) -> PackedByteArray:
	var hc := HashingContext.new()
	hc.start(HashingContext.HASH_MD5)
	hc.update(b)
	return hc.finish()
