extends RefCounted
## tac_graph.gd – TAKTISCHER GRAPH DES KARTENLESERS. PARTEIEN + GEFUEHL (E2) (2026-11-23), Vertrag scratchpad e2/VERTRAG.md 7.1/7.2,
## KONZEPT mp_ki 3.2/3.7. NUR DATEN (Packed-Arrays, Dictionaries aus einfachen Typen) und Abfragen – kein Knoten, kein class_name,
## keine Zufallszahl, kein Zugriff auf Figuren oder Feinde. Gebaut von map_reader.gd (S1–S6), im Cache als var_to_bytes (ohne Objekte).
## Geladen NUR per load() (Vertrag 1.4, auch innerhalb scripts/ai/) – from_bytes holt dieses Skript selbst über load(SELF_PATH).
##
## Aufbau:
##   Laufraster (S1)  Zellen CELL m, je Zelle eine Schichtliste (cell_first → lay_next …): Höhe lay_y, Bits lay_flags (WALK/WATER/STEEP),
##                    Komponente lay_comp, Ort lay_place (−1 = keiner)
##   Knoten           0 .. place_count−1 = Orte draußen (S2), danach Haus-Ebenen (GF/UP/ROOF/B1/B2, S3) und Decks; Lage node_pos
##                    (Anker auf begehbarer Fläche), Art node_kind, Sektor node_sector (0..24 = A1..E5, nur Orte)
##   Kanten           edge_a/edge_b ungerichtet, edge_t Zeit gerannt (s, Wasser × 0,5), edge_len Weglänge (m), edge_kind (K_*),
##                    edge_w Übergangsbreite (m, nur K_WALK), edge_cond Regel-Index (−1 = immer), edge_open (1 = jetzt begehbar)
##   S6 je Basis      bases[i] = {"index", "starts", "sources", "arrival" (Zeit je Knoten), "routes" {Ziel: [Haupt, Flanke, Flanke]},
##                    "shares" {Ziel: [Anteil Flanke 1, Flanke 2]}}; fronts/intercepts {"a:b": Orte}
## Abfragen: place_at(pos) → Knoten, path_time(a, b) → s, arrival(base, place) → s; search() ist der EINE Dijkstra (auch für S6).
##
## VS PC 1.0 (E3) (2026-11-23), Vertrag scratchpad e3/VERTRAG.md 9.1 (Trupp KARTE) – FORMAT 2, Stufe 2 (level 2, sight_step des Lesers):
##   Engstellen neu  choke_pts/choke_w/choke_place (Hals-Zellen ≤ 2 Zellen, je Stück ≤ 12 m die schmalste), chokes = Ortskanten mit
##                   Übergang ≤ 6 m (Kanten-Indizes), choke_portals (Indizes in portals: DOOR/KIOSK/TUNNEL/BRIDGE/GATE) – schon level 1
##   S7 Sicht        vis_start/vis_list (CSR, gerichtet, je Zeile aufsteigend: a sieht b), fan (Knoten × FAN_DIRS freie Meter ≤ 255,
##                   Richtung k = Winkel k · 22,5° gegen +x über +z, d. h. atan2(z, x)), expo (Einsehbarkeit 0..1), reach (Sichtweite m)
##   S8 Deckung      cover_pos/cover_mask (8 Sektoren, Sektor s = Winkel s · 45°)/cover_h/cover_kind (C_PROP/C_WALL/C_CORNER)/cover_place/
##                   cover_hides (1 = verdeckt auch die Sicht)/cover_dir (Richtung zum Schutz, atan2(z, x))/cover_ang (halber
##                   Schutzwinkel)/cover_start + cover_list (CSR je Knoten)
##   Zeittafel tt    n × n Sekunden gerannt über die beim Laden offenen Kanten (INF = kein Weg), nur bei n ≤ tt_nodes_max; tt_n = n
##   Punkte          tp_kind (TP_*), tp_pos, tp_node, tp_base (−1 = keine), tp_ref (Gegenbasis / Front / Anmarschpunkt / Haus), tp_val,
##                   tp_pub (HIDE im Haus: 1 = öffentliches Haus, sonst 0)
##   s78_failed/why  Stufe 2 aufgegeben (Rechenzeit > sight_cap_ms): bleibt level 1, nur in dieser Partie (MP-PRÜFUNG 2026-11-30: nicht mehr im Cache, nächster Start rechnet neu)
## Abfragen NEU: sees, visible_from, exposure, fan_dist, covers_near, cover_protects, route, time_between, neighbors, portal_of_edge,
## house_level, level_floor, base_place, nearest_place, points, point_pos, point_node; search(…, max_t). Ohne Stufe-2-Daten liefern
## sie leere bzw. neutrale Werte (false, leer, 0, INF) – nie einen Fehler. Alles nur Daten, keine Figur.
##
## E4a (2026-11-23), Vertrag scratchpad e4/VERTRAG.md 5.1 und 2 (7) (Trupp KARTE) – FORMAT 3:
##   node_water   Wasseranteil je Knoten 0..1 (Orte aus dem Laufraster, Haus-Ebenen/Decks 0) – schon level 1
##   S11          node_public (Öffentlichkeit 0..1) und node_danger (statische Gefahr 0..1: Wasser, Schützengasse, Einbruch in ein
##                Privathaus) – level 2, im Cache. Die Stadtstufe der Partie rechnet bot_sense dazu (5.5), nicht der Graph.
##   Zentralen    add_hq_zones(marks) setzt die Gefahr der Knoten im Kreis HQ_ZONE_M (1,0) + HQ_HALO_M Auslauf (HQ_HALO_DANGER) –
##                NUR im Speicher (_hq_zones/_hq_danger, nie im Cache): main ruft es bei GO, der Leser beim Lesen, wenn es schon
##                Zentralen gibt. Jeder Aufruf ersetzt die vorigen Zonen (gleiche Marken → gleiches Ergebnis).
##   THIRD        tp_kind TP_THIRD (5): Orte ≤ 40 m um ENCOUNTER(a, b), die eine dritte Basis c bis zum Treffen + 10 s erreicht;
##                tp_base = c, tp_ref = Paar-Schlüssel min(a, b) · 8 + max(a, b), ≤ 4 je Paar
## Abfragen NEU (Namen genau so, Vertrag 5.1): public_of, danger_of (statisch + Zentralen), is_water, hq_zones, third_points,
## encounter_of, bases_count, point_public, add_hq_zones; dazu danger_static_of (ohne Zentralen – für die ALIGNED-Gewichtung 5.5).

const SELF_PATH := "res://scripts/ai/tac_graph.gd"
const Levels = preload("res://scripts/world/levels.gd")   # VS PC 1.0 (E3) (2026-11-23): level_floor (B1/B2)
## Fassung des Datenblatts (to_bytes); map_reader.VERSION steckt zusätzlich im Cache-Schlüssel.
## VS PC 1.0 (E3) (2026-11-23): 2 = mit Engstellen neu, S7/S8, Zeittafel und taktischen Punkten
## E4a (2026-11-23): 3 = dazu Wasseranteil, S11 (Öffentlichkeit/Gefahr) und THIRD-Punkte
const FORMAT := 3

const F_WALK := 1                    # lay_flags: begehbar
const F_WATER := 2                   # ... Wasser (Tempo × 0,5)
const F_STEEP := 4                   # ... Hang > 25° (gesperrt)

const N_PLACE := 0                   # node_kind: Ort draußen
const N_LEVEL := 1                   # ... Haus-Ebene (GF/UP/ROOF/B1/B2)
const N_DECK := 2                    # ... begehbares Original-Objekt (Deck, Brücke)

const K_WALK := 0                    # edge_kind: Nachbarorte zu Fuß
const K_DOOR := 1
const K_LIFT := 2
const K_KIOSK := 3
const K_TUNNEL := 4
const K_BRIDGE := 5
const K_DECK := 6
const K_GATE := 7
const K_SWITCH := 8
const K_VEHICLE := 9
const K_FLYER := 10
const KIND_WORDS := ["WALK", "DOOR", "LIFT", "KIOSK", "TUNNEL", "BRIDGE", "DECK", "GATE", "SWITCH", "VEHICLE", "FLYER"]
const LEVEL_WORDS := ["GF", "UP", "ROOF", "B1", "B2"]
const SECTOR_LETTERS := "ABCDE"
const PICK_DY := 2.5                 # place_at: Schicht höchstens so weit über/unter der Abfragehöhe
# VS PC 1.0 (E3) (2026-11-23), 9.1: Stufe 2
const FAN_DIRS := 16                 # Fächer: Richtungen je Knoten (k · 22,5°)
const COVER_SECTORS := 8             # Deckung: Sektoren je Platz (s · 45°)
const C_PROP := 0                    # cover_kind: Objekt (nur Kugelschutz)
const C_WALL := 1                    # ... Hauswand (verdeckt auch die Sicht)
const C_CORNER := 2                  # ... Hausecke
const COVER_KIND_WORDS := ["PROP", "WALL", "CORNER"]
const TP_ENCOUNTER := 0              # tp_kind
const TP_REGROUP := 1
const TP_FALLBACK := 2
const TP_HIDE := 3
const TP_OVERWATCH := 4
const TP_THIRD := 5                  # E4a (2026-11-23), 5.1: Drittpartei-Orte je Basispaar
const TP_WORDS := ["ENCOUNTER", "REGROUP", "FALLBACK", "HIDE", "OVERWATCH", "THIRD"]
# E4a (2026-11-23), 5.1: Zentralen (S11) und Wasser
const HQ_ZONE_M := 24.0              # Kreis um die Zentrale: Gefahr 1,0
const HQ_HALO_M := 12.0              # ... Auslauf dahinter: Gefahr HQ_HALO_DANGER
const HQ_HALO_DANGER := 0.5
const WATER_NODE := 0.5              # is_water: so viel Wasseranteil mindestens
const NEAREST_M := 12.0              # nearest_place: Rückfall auf den nächsten Knoten höchstens so weit (waagerecht) …
const NEAREST_DY := 4.0              # … und so weit darüber/darunter
const COVER_DY := 2.5                # covers_near: Deckungsplätze höchstens so weit über/unter der Abfragehöhe
const COVER_CELL := 8.0              # covers_near: Rasterweite des Suchgitters (nur im Speicher, nicht im Cache)

var format := FORMAT
var key := ""
var level := 0
# --- Laufraster (S1) ---
var cell := 2.0
var origin := Vector2.ZERO           # Weltlage (x, z) der Ecke von Zelle (0, 0)
var gw := 0
var gh := 0
var cell_first := PackedInt32Array()
var lay_y := PackedFloat32Array()
var lay_next := PackedInt32Array()
var lay_flags := PackedByteArray()
var lay_comp := PackedInt32Array()
var lay_place := PackedInt32Array()
var components := 0
var bounds := Rect2()                # begehbare Fläche (x, z) – Sektoren A..E × 1..5
# --- Knoten und Kanten ---
var place_count := 0
var node_pos := PackedVector3Array()
var node_kind := PackedByteArray()
var node_sector := PackedInt32Array()
var node_cells := PackedInt32Array()
var node_house := PackedInt32Array()
var edge_a := PackedInt32Array()
var edge_b := PackedInt32Array()
var edge_t := PackedFloat32Array()
var edge_len := PackedFloat32Array()
var edge_kind := PackedByteArray()
var edge_w := PackedFloat32Array()
var edge_cond := PackedInt32Array()
var edge_open := PackedByteArray()
var adj_start := PackedInt32Array()  # CSR: Kanten des Knotens n = adj_edge[adj_start[n] .. adj_start[n + 1] − 1]
var adj_edge := PackedInt32Array()
var chokes := PackedInt32Array()     # Kanten-Indizes der Engstellen (Übergang ≤ 3 m)
# --- Häuser, Portale, Regeln (S3–S5) ---
var houses: Array = []               # {"code", "entry", "center", "size", "floors", "rooftop", "basements", "lift", "public", "faction", "nodes": {"GF": n …}}
var portals: Array = []              # {"kind", "edge", "a", "b", "pos", "house", "id", "cond"}
var rules: Array = []                # {"id", "name", "kind", "if": [...], "objects": [...], "edges": [...]}
# --- S6 ---
var bases: Array = []
var center := Vector3.ZERO
var center_place := -1
var fronts := {}
var intercepts := {}
var calib := 1.0                     # Eichfaktor Graphweg / NavMesh-Weg (Median der Proben)
var probes := 0
var counts := {}                     # Zählwerte des Baus ({"cells", "layers", "walkable"}) – der Cache-Treffer zählt nicht neu
# --- VS PC 1.0 (E3) (2026-11-23), 9.1: Engstellen neu (schon level 1) ---
var choke_pts := PackedVector3Array()    # Hals-Engstellen: Lage der schmalsten Zelle je Stück (die schmalsten zuerst, ≤ 80)
var choke_w := PackedFloat32Array()      # ... Breite (m) = kleinster Lauf × Zellweite
var choke_place := PackedInt32Array()    # ... Ort der Zelle (−1 = keiner)
var choke_portals := PackedInt32Array()  # Indizes in portals (DOOR/KIOSK/TUNNEL/BRIDGE/GATE)
# --- S7 Sicht ---
var vis_start := PackedInt32Array()      # CSR: Knoten a sieht vis_list[vis_start[a] .. vis_start[a + 1] − 1] (aufsteigend)
var vis_list := PackedInt32Array()
var fan := PackedByteArray()             # Knoten × FAN_DIRS: freie Meter je Richtung (≤ 255, höchstens die Sichtweite)
var expo := PackedFloat32Array()         # Einsehbarkeit 0..1 je Knoten
var reach := PackedFloat32Array()        # Sichtweite je Knoten (32 m × Höhenfaktor)
# --- S8 Deckung ---
var cover_pos := PackedVector3Array()
var cover_mask := PackedByteArray()      # Bit s = Sektor s (Richtung s · 45°) geschützt
var cover_h := PackedFloat32Array()
var cover_kind := PackedByteArray()
var cover_place := PackedInt32Array()
var cover_hides := PackedByteArray()
var cover_dir := PackedFloat32Array()    # Richtung vom Platz zum Schutz (Bogenmaß, atan2(z, x))
var cover_ang := PackedFloat32Array()    # halber Schutzwinkel (Bogenmaß)
var cover_start := PackedInt32Array()    # CSR je Knoten: Deckungsplätze cover_list[cover_start[n] .. cover_start[n + 1] − 1]
var cover_list := PackedInt32Array()
# --- Zeittafel ---
var tt := PackedFloat32Array()           # tt_n × tt_n, Zeile a = Zeiten ab a
var tt_n := 0
# --- Taktische Punkte ---
var tp_kind := PackedByteArray()
var tp_pos := PackedVector3Array()
var tp_node := PackedInt32Array()
var tp_base := PackedInt32Array()
var tp_ref := PackedInt32Array()
var tp_val := PackedFloat32Array()
var tp_pub := PackedByteArray()
# --- Stufe 2 aufgegeben (Rechenzeit) ---
var s78_failed := false
var why := ""
# --- E4a (2026-11-23), 5.1: Wasser (level 1), S11 (level 2) ---
var node_water := PackedFloat32Array()   # Wasseranteil je Knoten 0..1
var node_public := PackedFloat32Array()  # Öffentlichkeit je Knoten 0..1 (leer = noch keine S11-Daten → 0)
var node_danger := PackedFloat32Array()  # statische Gefahr je Knoten 0..1 (ohne Zentralen)
# Zentralen – NUR im Speicher (nie im Cache, Vertrag 5.1): [{"pos", "r", "halo", "faction", "state"}] und die Gefahr je Knoten daraus
var _hq_zones: Array = []
var _hq_danger := PackedFloat32Array()

# Halde für search() (Felder statt Parameter: Packed-Arrays kämen als Kopie in Hilfsfunktionen an)
var _hn := PackedInt32Array()
var _hk := PackedFloat32Array()
# VS PC 1.0 (E3) (2026-11-23): Suchhilfen nur im Speicher (nicht im Cache, beim ersten Gebrauch gebaut)
var _cgrid := {}                         # Rasterschlüssel (int) -> PackedInt32Array der Deckungsplätze
var _cgrid_n := -1                       # Zahl der Plätze beim Bau des Rasters (−1 = noch nicht gebaut)
var _portal_edge := {}                   # Kante -> Index in portals
var _portal_n := -1


# ==============================================================================
#  ABFRAGEN
# ==============================================================================

## Knoten an einer Weltlage: Ort der Schicht, die der Höhe am nächsten liegt (≤ PICK_DY), sonst eine Nachbarzelle; im Grundriss eines
## gelesenen Hauses ohne passende Schicht die Haus-Ebene mit der nächsten Höhe. −1 = unbekannt.
func place_at(pos: Vector3) -> int:
	if gw <= 0 or gh <= 0 or not pos.is_finite():
		return -1
	var ci := int(floorf((pos.x - origin.x) / cell))
	var cj := int(floorf((pos.z - origin.y) / cell))
	var best := -1
	var best_d := PICK_DY
	for ring in 2:
		for dj in range(-ring, ring + 1):
			for di in range(-ring, ring + 1):
				if ring == 1 and absi(di) != 1 and absi(dj) != 1:
					continue
				var i := ci + di
				var j := cj + dj
				if i < 0 or j < 0 or i >= gw or j >= gh:
					continue
				var l := cell_first[j * gw + i]
				while l >= 0:
					var d := absf(lay_y[l] - pos.y)
					if lay_place[l] >= 0 and d < best_d:
						best_d = d
						best = lay_place[l]
					l = lay_next[l]
		if best >= 0:
			return best
	return _house_level_at(pos)


## Kürzeste Zeit (s, gerannt, Wasser × 0,5, Portale mit ihrer Zeit) zwischen zwei Knoten über die jetzt offenen Kanten; INF = kein Weg.
## Graphzeit ohne Eichung (calib steht daneben).
func path_time(a: int, b: int) -> float:
	var n := node_pos.size()
	if a < 0 or b < 0 or a >= n or b >= n:
		return INF
	if a == b:
		return 0.0
	var res := search(PackedInt32Array([a]), b)
	var dist: PackedFloat32Array = res[0]
	return dist[b]


## Ankunftsfeld der Basis base (Index der mp-Ebene): Zeit bis zum Knoten place, INF = unbekannt/unerreichbar
func arrival(base: int, place: int) -> float:
	if base < 0 or base >= bases.size() or place < 0:
		return INF
	var arr: Variant = (bases[base] as Dictionary).get("arrival")
	if not (arr is PackedFloat32Array) or place >= (arr as PackedFloat32Array).size():
		return INF
	return (arr as PackedFloat32Array)[place]


## Sektor eines Orts als Text ("C3"), "" ohne Sektor
func sector_name(node: int) -> String:
	if node < 0 or node >= node_sector.size() or node_sector[node] < 0:
		return ""
	var s := node_sector[node]
	return SECTOR_LETTERS[s / 5] + str(s % 5 + 1)


# ==============================================================================
#  ABFRAGEN STUFE 2 (VS PC 1.0 (E3) (2026-11-23), Vertrag e3 9.1) – nur Daten; ohne Stufe-2-Daten neutrale Werte
# ==============================================================================

## S7: sieht Knoten a den Knoten b (gerichtet, Regel des Spiels: Reichweite mit Höhe, Haus nur nah, Strahl gegen Häuser)?
func sees(a: int, b: int) -> bool:
	if a < 0 or b < 0 or a + 1 >= vis_start.size():
		return false
	var lo := vis_start[a]
	var hi := vis_start[a + 1] - 1
	while lo <= hi:
		var mid := (lo + hi) >> 1
		var v := vis_list[mid]
		if v == b:
			return true
		if v < b:
			lo = mid + 1
		else:
			hi = mid - 1
	return false


## S7: alle Knoten, die a sieht (aufsteigend; Kopie)
func visible_from(a: int) -> PackedInt32Array:
	if a < 0 or a + 1 >= vis_start.size():
		return PackedInt32Array()
	return vis_list.slice(vis_start[a], vis_start[a + 1])


## S7: Einsehbarkeit 0..1 des Knotens n (0 ohne Daten)
func exposure(n: int) -> float:
	if n < 0 or n >= expo.size():
		return 0.0
	return expo[n]


## S7: freie Sicht (m) vom Knoten p in Richtung dir (nächste der FAN_DIRS Richtungen); 0 ohne Daten
func fan_dist(p: int, dir: Vector3) -> float:
	if p < 0 or (p + 1) * FAN_DIRS > fan.size():
		return 0.0
	if dir.x * dir.x + dir.z * dir.z < 1.0e-8:
		return 0.0
	var k := posmod(roundi(atan2(dir.z, dir.x) / (TAU / FAN_DIRS)), FAN_DIRS)
	return float(fan[p * FAN_DIRS + k])


## S8: Deckungsplätze ≤ radius (waagerecht, ≤ COVER_DY Höhe) um pos, nach Abstand aufsteigend in out (vorher geleert). threat
## endlich → nur Plätze, die gegen threat schützen (cover_protects); threat = INF → alle.
func covers_near(pos: Vector3, radius: float, threat: Vector3, out: Array) -> void:
	out.clear()
	var n := cover_pos.size()
	if n == 0 or radius <= 0.0 or not (is_finite(pos.x) and is_finite(pos.y) and is_finite(pos.z)):
		return
	if _cgrid_n != n:
		_build_cover_grid()
	var use_threat := is_finite(threat.x) and is_finite(threat.y) and is_finite(threat.z)
	var r2 := radius * radius
	var found: Array = []
	var cx0 := floori((pos.x - radius) / COVER_CELL)
	var cx1 := floori((pos.x + radius) / COVER_CELL)
	var cz0 := floori((pos.z - radius) / COVER_CELL)
	var cz1 := floori((pos.z + radius) / COVER_CELL)
	for cx in range(cx0, cx1 + 1):
		for cz in range(cz0, cz1 + 1):
			var cell: Variant = _cgrid.get(_cover_key(cx, cz))
			if cell == null:
				continue
			for c in (cell as PackedInt32Array):
				var q := cover_pos[c]
				if absf(q.y - pos.y) > COVER_DY:
					continue
				var d2 := (q.x - pos.x) * (q.x - pos.x) + (q.z - pos.z) * (q.z - pos.z)
				if d2 > r2:
					continue
				if use_threat and not cover_protects(c, threat):
					continue
				found.append([d2, c])
	found.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]) or (float(a[0]) == float(b[0]) and int(a[1]) < int(b[1])))
	for f in found:
		out.append(int(f[1]))


## S8: schützt Deckungsplatz c gegen einen Schützen bei from? (Richtung from liegt im Schutzwinkel um cover_dir)
func cover_protects(c: int, from: Vector3) -> bool:
	if c < 0 or c >= cover_pos.size() or c >= cover_dir.size() or not (is_finite(from.x) and is_finite(from.z)):
		return false
	var p := cover_pos[c]
	var dx := from.x - p.x
	var dz := from.z - p.z
	if dx * dx + dz * dz < 0.01:
		return false
	return absf(wrapf(atan2(dz, dx) - cover_dir[c], -PI, PI)) <= cover_ang[c]


## Weg src → goal über die offenen Kanten (search + path_from; mul je Kante wie search); leer = kein Weg. Nur nach claim_search()
## des Directors rufen (Vertrag 2.3) – hier nur Daten.
func route(src: int, goal: int, mul := PackedFloat32Array()) -> PackedInt32Array:
	var n := node_pos.size()
	if src < 0 or goal < 0 or src >= n or goal >= n:
		return PackedInt32Array()
	if src == goal:
		return PackedInt32Array([src])
	var res := search(PackedInt32Array([src]), goal, mul)
	var dist: PackedFloat32Array = res[0]
	if dist[goal] == INF:
		return PackedInt32Array()
	return path_from(res[1], goal)


## Zeittafel: Sekunden gerannt von a nach b (Kanten beim Laden); INF ohne Zeittafel oder ohne Weg
func time_between(a: int, b: int) -> float:
	if tt_n <= 0 or a < 0 or b < 0 or a >= tt_n or b >= tt_n or tt.size() != tt_n * tt_n:
		return INF
	return tt[a * tt_n + b]


## Nachbarknoten über die jetzt offenen Kanten (je Nachbar einmal)
func neighbors(n: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	if n < 0 or n >= node_pos.size():
		return out
	if adj_start.size() != node_pos.size() + 1:
		build_adjacency()
	for k in range(adj_start[n], adj_start[n + 1]):
		var e := adj_edge[k]
		if edge_open[e] == 0:
			continue
		var v := edge_b[e] if edge_a[e] == n else edge_a[e]
		if not out.has(v):
			out.append(v)
	return out


## Portal einer Kante ({} = keines; NUR LESEN): {"kind", "edge", "a", "b", "pos", "house", "id", …}
func portal_of_edge(e: int) -> Dictionary:
	if e < 0:
		return {}
	if _portal_n != portals.size():
		_portal_edge = {}
		for i in portals.size():
			var pd: Variant = portals[i]
			if pd is Dictionary and int((pd as Dictionary).get("edge", -1)) >= 0 and not _portal_edge.has(int((pd as Dictionary)["edge"])):
				_portal_edge[int((pd as Dictionary)["edge"])] = i
		_portal_n = portals.size()
	var idx: Variant = _portal_edge.get(e)
	if idx == null:
		return {}
	return portals[int(idx)]


## Knoten der Ebene word ("GF", "UP", "ROOF", "B1", "B2") des gelesenen Hauses house; −1 = keine
func house_level(house: int, word: String) -> int:
	if house < 0 or house >= houses.size() or not (houses[house] is Dictionary):
		return -1
	var nodes: Variant = (houses[house] as Dictionary).get("nodes")
	if not (nodes is Dictionary):
		return -1
	return int((nodes as Dictionary).get(word, -1))


## Etage (intern, wie RIDE_LIFT sie erwartet) der Ebene word des Hauses: UP → floors − 1, ROOF → floors, B1/B2 → Levels.basement(1/2),
## GF → 0; unbekanntes Haus oder Wort → −1
func level_floor(house: int, word: String) -> int:
	if house < 0 or house >= houses.size() or not (houses[house] is Dictionary):
		return -1
	var floors := int((houses[house] as Dictionary).get("floors", 1))
	match word:
		"GF":
			return 0
		"UP":
			return floors - 1
		"ROOF":
			return floors
		"B1":
			return Levels.basement(1)
		"B2":
			return Levels.basement(2)
	return -1


## Ort der Basis base (erste Quelle des Ankunftsfelds); −1 = unbekannt
func base_place(base: int) -> int:
	if base < 0 or base >= bases.size() or not (bases[base] is Dictionary):
		return -1
	var s: Variant = (bases[base] as Dictionary).get("sources")
	if s is PackedInt32Array and not (s as PackedInt32Array).is_empty():
		return (s as PackedInt32Array)[0]
	return -1


## Knoten an pos (place_at), sonst der nächste Knoten ≤ NEAREST_M waagerecht (≤ NEAREST_DY Höhe); −1 = keiner
func nearest_place(pos: Vector3) -> int:
	var p := place_at(pos)
	if p >= 0:
		return p
	if not (is_finite(pos.x) and is_finite(pos.y) and is_finite(pos.z)):
		return -1
	var best := -1
	var best_d := NEAREST_M * NEAREST_M
	for i in node_pos.size():
		var q := node_pos[i]
		if absf(q.y - pos.y) > NEAREST_DY:
			continue
		var d := (q.x - pos.x) * (q.x - pos.x) + (q.z - pos.z) * (q.z - pos.z)
		if d < best_d:
			best_d = d
			best = i
	return best


## Taktische Punkte der Art kind (TP_*): base < 0 → alle; sonst die der Basis base und die ohne Basis (HIDE)
func points(kind: int, base := -1) -> PackedInt32Array:
	var out := PackedInt32Array()
	for i in tp_kind.size():
		if int(tp_kind[i]) != kind:
			continue
		if base >= 0 and tp_base[i] != base and tp_base[i] != -1:
			continue
		out.append(i)
	return out


func point_pos(i: int) -> Vector3:
	if i < 0 or i >= tp_pos.size():
		return Vector3.INF
	return tp_pos[i]


func point_node(i: int) -> int:
	if i < 0 or i >= tp_node.size():
		return -1
	return tp_node[i]


# ==============================================================================
#  ABFRAGEN E4a (2026-11-23), Vertrag e4 5.1 – nur Daten; ohne S11-Daten neutrale Werte (0, false, leer)
# ==============================================================================

## S11: Öffentlichkeit des Knotens n (0..1, statisch aus der Karte; 0 ohne Daten oder ohne Stadt der Karte). Die Stadtstufe der
## Partie (CITY OFF/CALM/FULL) rechnet bot_sense dazu (Vertrag 5.5).
func public_of(n: int) -> float:
	if n < 0 or n >= node_public.size():
		return 0.0
	return node_public[n]


## S11: Gefahr des Knotens n (0..1) = statisch (Wasser, Schützengasse, Einbruch) + Zentralen (add_hq_zones), gekappt
func danger_of(n: int) -> float:
	if n < 0 or n >= node_pos.size():
		return 0.0
	var v := node_danger[n] if n < node_danger.size() else 0.0
	if n < _hq_danger.size():
		v += _hq_danger[n]
	return clampf(v, 0.0, 1.0)


## S11: nur die statische Gefahr (ohne Zentralen) – die ALIGNED-Gewichtung je Platz (influence, 5.5) rechnet die Zonen selbst
func danger_static_of(n: int) -> float:
	if n < 0 or n >= node_danger.size():
		return 0.0
	return node_danger[n]


## Wasser: mindestens WATER_NODE des Orts ist Wasser (Tempo × 0,5, offen); Haus-Ebenen und Decks nie
func is_water(n: int) -> bool:
	if n < 0 or n >= node_water.size():
		return false
	return node_water[n] >= WATER_NODE


## Zentralen als Zonen (Kopie): [{"pos": Vector3, "r": HQ_ZONE_M, "halo": HQ_HALO_M, "faction": Schlüssel der Fraktion, "state"}]
func hq_zones() -> Array:
	return _hq_zones.duplicate(true)


## Zentralen setzen (main bei GO, der Leser beim Lesen): marks = faction_squads.hq_marks() ({key, pos, state, …}); zerstörte Zentralen
## zählen nicht. Ersetzt die vorigen Zonen und rechnet die Gefahr der Knoten im Kreis neu (≤ 2 ms: Knoten × Zonen, reine Daten).
## Nie im Cache (die Zentralen entstehen erst nach dem Laden, K11).
func add_hq_zones(marks: Array) -> void:
	_hq_zones = []
	var n := node_pos.size()
	_hq_danger = PackedFloat32Array()
	_hq_danger.resize(n)
	_hq_danger.fill(0.0)
	for m in marks:
		if not (m is Dictionary):
			continue
		var md: Dictionary = m
		var state := str(md.get("state", ""))
		if state == "destroyed":
			continue
		var pv: Variant = md.get("pos")
		if not (pv is Vector3) or not (pv as Vector3).is_finite():
			continue
		var c: Vector3 = pv
		_hq_zones.append({"pos": c, "r": HQ_ZONE_M, "halo": HQ_HALO_M, "faction": str(md.get("key", "")), "state": state})
		var outer := HQ_ZONE_M + HQ_HALO_M
		for i in n:
			var q := node_pos[i]
			var d2 := (q.x - c.x) * (q.x - c.x) + (q.z - c.z) * (q.z - c.z)
			if d2 > outer * outer:
				continue
			var v := 1.0 if d2 <= HQ_ZONE_M * HQ_ZONE_M else HQ_HALO_DANGER
			if v > _hq_danger[i]:
				_hq_danger[i] = v


## THIRD-Punkte des ungeordneten Basispaars (a, b) (Indizes für point_pos/point_node; tp_base = die dritte Basis, für die der Ort
## rechtzeitig liegt); leer ohne
func third_points(a: int, b: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	if a < 0 or b < 0 or a == b:
		return out
	var key := mini(a, b) * 8 + maxi(a, b)
	for i in tp_kind.size():
		if int(tp_kind[i]) == TP_THIRD and tp_ref[i] == key:
			out.append(i)
	return out


## ENCOUNTER-Punkt des geordneten Basispaars (a rennt zu b): Index für point_pos/point_node, −1 = keiner
func encounter_of(a: int, b: int) -> int:
	for i in tp_kind.size():
		if int(tp_kind[i]) == TP_ENCOUNTER and tp_base[i] == a and tp_ref[i] == b:
			return i
	return -1


## Zahl der Basen der mp-Ebene (S6 rechnet IMMER alle)
func bases_count() -> int:
	return bases.size()


## Punkt i liegt öffentlich: in einem öffentlichen Haus oder draußen (Ort/Deck) – false nur in einem Privathaus (dort hineingehen ist
## ein Einbruch). Für HIDE (Vertrag 5.5: GESUCHT → HIDE nur öffentlich); ob draußen Gedränge ist, sagt public_of(point_node(i)).
func point_public(i: int) -> bool:
	if i < 0 or i >= tp_kind.size():
		return false
	if int(tp_kind[i]) == TP_HIDE and i < tp_pub.size() and tp_pub[i] == 1:
		return true
	var nd := tp_node[i]
	if nd < 0 or nd >= node_house.size() or node_house[nd] < 0:
		return true
	var h := node_house[nd]
	if h >= houses.size() or not (houses[h] is Dictionary):
		return false
	return bool((houses[h] as Dictionary).get("public", false))


## DER Dijkstra (Halde): Quellen → Zeit je Knoten und Vorgänger-Kante. target ≥ 0 bricht dort ab. mul (je Kante, sonst leer) multipliziert
## die Zeiten (Flanken), blocked (je Knoten 1 = gesperrt, sonst leer) sperrt Knoten außer dem Ziel. Nur offene Kanten (edge_open).
## VS PC 1.0 (E3) (2026-11-23): max_t – Knoten mit Zeit > max_t werden nicht mehr ausgedehnt (ihre Zeit steht, dahinter INF).
## Rückgabe [dist: PackedFloat32Array, prev: PackedInt32Array].
func search(sources: PackedInt32Array, target := -1, mul := PackedFloat32Array(), blocked := PackedByteArray(), max_t := INF) -> Array:
	var n := node_pos.size()
	var dist := PackedFloat32Array()
	dist.resize(n)
	dist.fill(INF)
	var prev := PackedInt32Array()
	prev.resize(n)
	prev.fill(-1)
	if adj_start.size() != n + 1:
		build_adjacency()
	var done := PackedByteArray()
	done.resize(n)
	_hn.clear()
	_hk.clear()
	for s in sources:
		if s >= 0 and s < n and dist[s] > 0.0:
			dist[s] = 0.0
			_heap_push(s, 0.0)
	var use_mul := mul.size() == edge_t.size()
	var use_block := blocked.size() == n
	while not _hn.is_empty():
		var u := _hn[0]
		var du := _hk[0]
		_heap_pop()
		if done[u] == 1 or du > dist[u]:
			continue
		done[u] = 1
		if u == target:
			break
		if du > max_t:
			continue   # VS PC 1.0 (E3) (2026-11-23): jenseits max_t nicht weiter ausdehnen
		for k in range(adj_start[u], adj_start[u + 1]):
			var e := adj_edge[k]
			if edge_open[e] == 0:
				continue
			var v := edge_b[e] if edge_a[e] == u else edge_a[e]
			if done[v] == 1 or (use_block and blocked[v] == 1 and v != target):
				continue
			var dv := du + edge_t[e] * (mul[e] if use_mul else 1.0)
			if dv < dist[v]:
				dist[v] = dv
				prev[v] = e
				_heap_push(v, dv)
	return [dist, prev]


## Knotenfolge von einer Quelle bis target aus der Vorgänger-Kante von search() (leer = kein Weg)
func path_from(prev: PackedInt32Array, target: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	if target < 0 or target >= prev.size():
		return out
	var v := target
	var guard := prev.size() + 1
	out.append(v)
	while prev[v] >= 0 and guard > 0:
		var e := prev[v]
		v = edge_b[e] if edge_a[e] == v else edge_a[e]
		out.append(v)
		guard -= 1
	out.reverse()
	return out


## CSR-Nachbarliste aus den Kanten (nach dem Bau und nach from_bytes)
func build_adjacency() -> void:
	var n := node_pos.size()
	adj_start = PackedInt32Array()
	adj_start.resize(n + 1)
	adj_start.fill(0)
	for e in edge_a.size():
		adj_start[edge_a[e] + 1] += 1
		adj_start[edge_b[e] + 1] += 1
	for i in n:
		adj_start[i + 1] += adj_start[i]
	adj_edge = PackedInt32Array()
	adj_edge.resize(adj_start[n])
	var fill := adj_start.duplicate()
	for e in edge_a.size():
		adj_edge[fill[edge_a[e]]] = e
		fill[edge_a[e]] += 1
		adj_edge[fill[edge_b[e]]] = e
		fill[edge_b[e]] += 1


# ==============================================================================
#  CACHE (var_to_bytes ohne Objekte)
# ==============================================================================

func to_bytes() -> PackedByteArray:
	return var_to_bytes(_to_dict())


## Graph aus to_bytes() – null bei falscher Fassung oder kaputtem Inhalt
static func from_bytes(b: PackedByteArray) -> Object:
	if b.size() < 8:
		return null
	var v: Variant = bytes_to_var(b)
	if not (v is Dictionary) or int((v as Dictionary).get("format", -1)) != FORMAT:
		return null
	var script: Variant = load(SELF_PATH)
	if not (script is GDScript):
		return null
	var g: Object = (script as GDScript).new()
	if not bool(g.call("_from_dict", v)):
		return null
	return g


func _to_dict() -> Dictionary:
	return {"format": format, "key": key, "level": level, "cell": cell, "origin": origin, "gw": gw, "gh": gh,
		"cell_first": cell_first, "lay_y": lay_y, "lay_next": lay_next, "lay_flags": lay_flags, "lay_comp": lay_comp,
		"lay_place": lay_place, "components": components, "bounds": bounds, "place_count": place_count, "node_pos": node_pos,
		"node_kind": node_kind, "node_sector": node_sector, "node_cells": node_cells, "node_house": node_house,
		"edge_a": edge_a, "edge_b": edge_b, "edge_t": edge_t, "edge_len": edge_len, "edge_kind": edge_kind, "edge_w": edge_w,
		"edge_cond": edge_cond, "edge_open": edge_open, "chokes": chokes, "houses": houses, "portals": portals, "rules": rules,
		"bases": bases, "center": center, "center_place": center_place, "fronts": fronts, "intercepts": intercepts,
		"calib": calib, "probes": probes, "counts": counts,
		# VS PC 1.0 (E3) (2026-11-23), 9.1: Engstellen neu, S7, S8, Zeittafel, Punkte, Stufe-2-Abbruch
		"choke_pts": choke_pts, "choke_w": choke_w, "choke_place": choke_place, "choke_portals": choke_portals,
		"vis_start": vis_start, "vis_list": vis_list, "fan": fan, "expo": expo, "reach": reach,
		"cover_pos": cover_pos, "cover_mask": cover_mask, "cover_h": cover_h, "cover_kind": cover_kind,
		"cover_place": cover_place, "cover_hides": cover_hides, "cover_dir": cover_dir, "cover_ang": cover_ang,
		"cover_start": cover_start, "cover_list": cover_list, "tt": tt, "tt_n": tt_n,
		"tp_kind": tp_kind, "tp_pos": tp_pos, "tp_node": tp_node, "tp_base": tp_base, "tp_ref": tp_ref, "tp_val": tp_val,
		"tp_pub": tp_pub, "s78_failed": s78_failed, "why": why,
		# E4a (2026-11-23), 5.1: Wasser und S11 (die Zentralen NICHT – nur im Speicher)
		"node_water": node_water, "node_public": node_public, "node_danger": node_danger}


## Felder aus einem Datenblatt übernehmen (Typen geprüft); false = kaputt
func _from_dict(d: Dictionary) -> bool:
	var packed := {"cell_first": TYPE_PACKED_INT32_ARRAY, "lay_y": TYPE_PACKED_FLOAT32_ARRAY, "lay_next": TYPE_PACKED_INT32_ARRAY,
		"lay_flags": TYPE_PACKED_BYTE_ARRAY, "lay_comp": TYPE_PACKED_INT32_ARRAY, "lay_place": TYPE_PACKED_INT32_ARRAY,
		"node_pos": TYPE_PACKED_VECTOR3_ARRAY, "node_kind": TYPE_PACKED_BYTE_ARRAY, "node_sector": TYPE_PACKED_INT32_ARRAY,
		"node_cells": TYPE_PACKED_INT32_ARRAY, "node_house": TYPE_PACKED_INT32_ARRAY, "edge_a": TYPE_PACKED_INT32_ARRAY,
		"edge_b": TYPE_PACKED_INT32_ARRAY, "edge_t": TYPE_PACKED_FLOAT32_ARRAY, "edge_len": TYPE_PACKED_FLOAT32_ARRAY,
		"edge_kind": TYPE_PACKED_BYTE_ARRAY, "edge_w": TYPE_PACKED_FLOAT32_ARRAY, "edge_cond": TYPE_PACKED_INT32_ARRAY,
		"edge_open": TYPE_PACKED_BYTE_ARRAY, "chokes": TYPE_PACKED_INT32_ARRAY,
		# VS PC 1.0 (E3) (2026-11-23), 9.1
		"choke_pts": TYPE_PACKED_VECTOR3_ARRAY, "choke_w": TYPE_PACKED_FLOAT32_ARRAY, "choke_place": TYPE_PACKED_INT32_ARRAY,
		"choke_portals": TYPE_PACKED_INT32_ARRAY, "vis_start": TYPE_PACKED_INT32_ARRAY, "vis_list": TYPE_PACKED_INT32_ARRAY,
		"fan": TYPE_PACKED_BYTE_ARRAY, "expo": TYPE_PACKED_FLOAT32_ARRAY, "reach": TYPE_PACKED_FLOAT32_ARRAY,
		"cover_pos": TYPE_PACKED_VECTOR3_ARRAY, "cover_mask": TYPE_PACKED_BYTE_ARRAY, "cover_h": TYPE_PACKED_FLOAT32_ARRAY,
		"cover_kind": TYPE_PACKED_BYTE_ARRAY, "cover_place": TYPE_PACKED_INT32_ARRAY, "cover_hides": TYPE_PACKED_BYTE_ARRAY,
		"cover_dir": TYPE_PACKED_FLOAT32_ARRAY, "cover_ang": TYPE_PACKED_FLOAT32_ARRAY, "cover_start": TYPE_PACKED_INT32_ARRAY,
		"cover_list": TYPE_PACKED_INT32_ARRAY, "tt": TYPE_PACKED_FLOAT32_ARRAY, "tp_kind": TYPE_PACKED_BYTE_ARRAY,
		"tp_pos": TYPE_PACKED_VECTOR3_ARRAY, "tp_node": TYPE_PACKED_INT32_ARRAY, "tp_base": TYPE_PACKED_INT32_ARRAY,
		"tp_ref": TYPE_PACKED_INT32_ARRAY, "tp_val": TYPE_PACKED_FLOAT32_ARRAY, "tp_pub": TYPE_PACKED_BYTE_ARRAY,
		# E4a (2026-11-23), 5.1
		"node_water": TYPE_PACKED_FLOAT32_ARRAY, "node_public": TYPE_PACKED_FLOAT32_ARRAY, "node_danger": TYPE_PACKED_FLOAT32_ARRAY}
	for k in packed.keys():
		if typeof(d.get(k)) != int(packed[k]):
			return false
	for k in ["houses", "portals", "rules", "bases"]:
		if not (d.get(k) is Array):
			return false
	for k in ["fronts", "intercepts"]:
		if not (d.get(k) is Dictionary):
			return false
	if not (d.get("origin") is Vector2) or not (d.get("center") is Vector3) or not (d.get("bounds") is Rect2):
		return false
	for k in packed.keys():
		set(k, d[k])
	for k in ["houses", "portals", "rules", "bases", "fronts", "intercepts", "origin", "center", "bounds"]:
		set(k, d[k])
	key = str(d.get("key", ""))
	level = int(d.get("level", 0))
	cell = float(d.get("cell", 2.0))
	gw = int(d.get("gw", 0))
	gh = int(d.get("gh", 0))
	components = int(d.get("components", 0))
	place_count = int(d.get("place_count", 0))
	center_place = int(d.get("center_place", -1))
	calib = float(d.get("calib", 1.0))
	probes = int(d.get("probes", 0))
	counts = d["counts"] if d.get("counts") is Dictionary else {}
	tt_n = int(d.get("tt_n", 0))                     # VS PC 1.0 (E3) (2026-11-23)
	s78_failed = d.get("s78_failed") == true
	why = str(d.get("why", ""))
	var n := node_pos.size()
	var m := edge_a.size()
	if cell_first.size() != gw * gh or lay_next.size() != lay_y.size() or lay_place.size() != lay_y.size() \
			or node_kind.size() != n or edge_b.size() != m or edge_t.size() != m or edge_open.size() != m:
		return false
	for e in m:
		if edge_a[e] < 0 or edge_a[e] >= n or edge_b[e] < 0 or edge_b[e] >= n:
			return false
	# VS PC 1.0 (E3) (2026-11-23): Stufe-2-Felder passen zueinander (leer ist erlaubt, halb gefüllt nicht)
	if choke_w.size() != choke_pts.size() or choke_place.size() != choke_pts.size():
		return false
	if not vis_start.is_empty() and (vis_start.size() != n + 1 or vis_start[n] != vis_list.size()):
		return false
	if not fan.is_empty() and fan.size() != n * FAN_DIRS:
		return false
	if (not expo.is_empty() and expo.size() != n) or (not reach.is_empty() and reach.size() != n):
		return false
	var nc := cover_pos.size()
	if cover_mask.size() != nc or cover_kind.size() != nc or cover_hides.size() != nc or cover_h.size() != nc \
			or cover_dir.size() != nc or cover_ang.size() != nc:
		return false
	if cover_place.size() != nc or (not cover_start.is_empty() and (cover_start.size() != n + 1 or cover_start[n] != cover_list.size())):
		return false
	if tt_n < 0 or tt.size() != tt_n * tt_n or (tt_n != 0 and tt_n != n):
		return false
	var np := tp_kind.size()
	if tp_pos.size() != np or tp_node.size() != np or tp_base.size() != np or tp_ref.size() != np or tp_val.size() != np \
			or tp_pub.size() != np:
		return false
	# E4a (2026-11-23), 5.1: Wasser/S11 je Knoten (leer ist erlaubt, halb gefüllt nicht)
	if (not node_water.is_empty() and node_water.size() != n) or (not node_public.is_empty() and node_public.size() != n) \
			or (not node_danger.is_empty() and node_danger.size() != n):
		return false
	_hq_zones = []
	_hq_danger = PackedFloat32Array()
	_cgrid_n = -1
	_portal_n = -1
	build_adjacency()
	return true


# ==============================================================================
#  INTERN
# ==============================================================================

## VS PC 1.0 (E3) (2026-11-23): Suchgitter der Deckungsplätze (COVER_CELL) – nur im Speicher
func _build_cover_grid() -> void:
	_cgrid = {}
	for c in cover_pos.size():
		var q := cover_pos[c]
		var key := _cover_key(floori(q.x / COVER_CELL), floori(q.z / COVER_CELL))
		var cell: PackedInt32Array = _cgrid.get(key, PackedInt32Array())
		cell.append(c)
		_cgrid[key] = cell   # Packed-Array ist eine Kopie: zurückschreiben
	_cgrid_n = cover_pos.size()


static func _cover_key(cx: int, cz: int) -> int:
	return (cx + 1048576) * 2097152 + (cz + 1048576)


func _house_level_at(pos: Vector3) -> int:
	var best := -1
	var best_d := INF
	for h in houses:
		var hd: Dictionary = h
		var c: Vector3 = hd.get("center", Vector3.INF)
		var s: Vector3 = hd.get("size", Vector3.ZERO)
		if absf(pos.x - c.x) > s.x * 0.5 or absf(pos.z - c.z) > s.z * 0.5:
			continue
		var nodes: Dictionary = hd.get("nodes", {})
		for w in nodes.keys():
			var nd := int(nodes[w])
			if nd < 0 or nd >= node_pos.size():
				continue
			var d := absf(node_pos[nd].y - pos.y)
			if d < best_d:
				best_d = d
				best = nd
	return best


func _heap_push(node: int, k: float) -> void:
	_hn.append(node)
	_hk.append(k)
	var i := _hn.size() - 1
	while i > 0:
		var p := (i - 1) >> 1
		if _hk[p] <= k:
			break
		_hn[i] = _hn[p]
		_hk[i] = _hk[p]
		i = p
	_hn[i] = node
	_hk[i] = k


func _heap_pop() -> void:
	var last := _hn.size() - 1
	if last <= 0:
		_hn.clear()
		_hk.clear()
		return
	var node := _hn[last]
	var k := _hk[last]
	_hn.resize(last)
	_hk.resize(last)
	var i := 0
	while true:
		var c := 2 * i + 1
		if c >= last:
			break
		if c + 1 < last and _hk[c + 1] < _hk[c]:
			c += 1
		if _hk[c] >= k:
			break
		_hn[i] = _hn[c]
		_hk[i] = _hk[c]
		i = c
	_hn[i] = node
	_hk[i] = k
