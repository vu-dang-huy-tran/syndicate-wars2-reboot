extends SceneTree
## nav_stress.gd – Stresstest der Wegsuche auf der Weltkarte einer echten Karte (headless), vorher/nachher vergleichbar.
## Anlass (09.11.2026): "Invalid navigation index or connection pointers" (nav_mesh_queries_3d.cpp:404) aus walker.gd
## _try_hop/_start_detour und die Warnungen "... edge error(s) ... More than 2 edges tried to occupy the same map
## rasterization space" beim Laden. Ursachen und Fix: walker.gd jam_path(), city_navigation.gd _build_lookup.
## Aufruf (ein Godot, nie zwei gleichzeitig):
##   Godot_console --headless --path <Projekt> --audio-driver Dummy --script res://tools/nav/nav_stress.gd
## Umgebung:
##   NS_MODE    free | mission
##   NS_MISSION res://missions/<datei>.json (nur bei mission)
##   NS_N       Abfragen je Art und Grundmaske (Vorgabe 1000; 4 Arten x 4 Masken -> 16 x NS_N Abfragen)
##   NS_SEED    Zufall der Abfragen (Vorgabe 1)
##   NS_CP      Stichproben für closest_point Index gegen Weltkarte (Vorgabe 20000)
##   NS_WALK    optional "x,z>x,z;x,z>x,z;..." = Laufwege der Agenten (je bis zu 4 gleichzeitig, NS_WALK_S Sekunden)
##   NS_OUT     Ausgabeordner (absolut, Vorwärts-Schrägstriche)   NS_TAG  Name des Laufs (Dateipräfix)
##   NS_LIMIT   Sekunden bis Notabbruch (Vorgabe 900)
## Ablauf: Stadt bauen, spielbar abwarten, Baum anhalten (die Figuren fragen dann nicht selbst), Polygone aller Regionen der
## Weltkarte einsammeln, feste Abfragen ziehen (eigener Zufall), je Abfrage A = map_get_path (Stand vor dem Fix) und, falls
## walker.gd jam_path() hat, N = jam_path (Stand nach dem Fix). Ein Logger ordnet jede Meldung der laufenden Abfrage zu
## (beide rechnen synchron im Hauptthread) und zählt die Kantenwarnungen beim Laden.
## Ausgabe: <tag>_summary.txt (Kennzahlen), <tag>_res.txt (jede Abfrage: Fehler, Punkte, Länge, Ende->Ziel, Prüfsumme des
## Wegs je Variante), <tag>_cp.txt (closest_point je Stichprobe), <tag>_abfragen.txt, <tag>_kanten*.txt.

const WALKWAY := 1
const ROAD := 2
const INTERIOR := 4
const OBJECTS := 0xFFFFFFF8
const JAM_DETOURS := [1.6, 2.6, 4.0, 4.0]
const JAM_BACK := 0.6
const REACH := 0.5        # ein Weg "kommt an", wenn sein Ende so nah am Ziel liegt (3D)
const WALK_ARRIVE := 1.5  # Laufweg angekommen: waagerecht so nah am Ziel


class Fang extends Logger:
	var mutex := Mutex.new()
	var hits := 0            # Meldungen aus _query_task_build_path_corridor
	var warn_region := 0     # "Navigation region synchronization had N edge error(s)" (Anzahl Meldungen)
	var warn_region_sum := 0 # Summe der N
	var warn_map := 0        # "Navigation map synchronization had N edge error(s)"
	var warn_map_sum := 0
	var other := {}          # "funktion:zeile" -> Anzahl (alles andere)
	var own_error := false   # Skriptfehler in diesem Testskript: _process beendet den Lauf (sonst hinge er bis NS_LIMIT)

	func _log_error(function: String, file: String, line: int, code: String, rationale: String, editor_notify: bool, error_type: int, script_backtraces: Array[ScriptBacktrace]) -> void:
		var msg := rationale if rationale != "" else code
		mutex.lock()
		if error_type == ERROR_TYPE_SCRIPT and file.get_file().contains("stress"):
			own_error = true
		if function == "_query_task_build_path_corridor":
			hits += 1
		elif msg.begins_with("Navigation region synchronization had "):
			warn_region += 1
			warn_region_sum += msg.get_slice(" ", 4).to_int()
		elif msg.begins_with("Navigation map synchronization had "):
			warn_map += 1
			warn_map_sum += msg.get_slice(" ", 4).to_int()
		else:
			var k := "%s:%d [%s] %s" % [function, line, file.get_file(), msg.substr(0, 70).replace("\n", " ")]
			other[k] = int(other.get(k, 0)) + 1
		mutex.unlock()

	func _log_message(message: String, error: bool) -> void:
		pass


var fang := Fang.new()
var main = null
var frame := 0
var started := false
var ready_frame := -1
var out_dir := ""
var tag := ""
var t_start := 0
var limit_s := 900

var map := RID()
var regions: Array[Dictionary] = []          # rid, layers, name, polys (Array[PackedVector3Array]), enabled
var polys: Array[PackedVector3Array] = []     # alle Polygone (Welt) der aktiven Regionen
var poly_layers := PackedInt64Array()
var rng := RandomNumberGenerator.new()
var summary := PackedStringArray()
var walker_script: GDScript = null
var has_jam_path := false


func _initialize() -> void:
	OS.add_logger(fang)
	t_start = Time.get_ticks_msec()
	out_dir = OS.get_environment("NS_OUT")
	tag = OS.get_environment("NS_TAG")
	if OS.get_environment("NS_LIMIT") != "":
		limit_s = int(OS.get_environment("NS_LIMIT"))
	seed(4711)
	if OS.get_environment("NS_MODE") == "free":
		Engine.set_meta("sw2_session", {"mode": "free"})
	else:
		Engine.set_meta("sw2_session", {"mode": "mission", "path": OS.get_environment("NS_MISSION"), "from_editor": true})
	change_scene_to_file("res://node_3d.tscn")


func _process(_d: float) -> bool:
	frame += 1
	if Time.get_ticks_msec() - t_start > limit_s * 1000 or fang.own_error:
		print("NS WATCHDOG: %s, Abbruch" % ["Skriptfehler im Test" if fang.own_error else "Zeit um"])
		_write("summary", summary)
		return true
	if started:
		return false
	main = current_scene
	if main == null or main.get("navigation") == null:
		return false
	var nav = main.navigation
	if nav == null or not nav.is_ready():
		return false
	var ok := false
	if OS.get_environment("NS_MODE") == "free":
		ok = main.get_node_or_null("HUD") != null and main._intro == null
	else:
		var r = main.get("mission_runner")
		ok = r != null and r.started and main._intro == null
	if not ok and frame < 4000:
		return false
	if ready_frame < 0:
		ready_frame = frame
		print("NS spielbar bei Bild %d, %d ms" % [frame, Time.get_ticks_msec() - t_start])
	if frame - ready_frame < 120:
		return false
	started = true
	paused = true
	_run.call_deferred()
	return false


func _line(s: String) -> void:
	print("NS " + s)
	summary.append(s)


func _write(name: String, lines: PackedStringArray) -> void:
	var f := FileAccess.open("%s/%s_%s.txt" % [out_dir, tag, name], FileAccess.WRITE)
	if f == null:
		print("NS FEHLER: kann nicht schreiben ", out_dir)
		return
	for l in lines:
		f.store_line(l)
	f.close()


static func v3(p: Vector3) -> String:
	return "%.4f %.4f %.4f" % [p.x, p.y, p.z]


# ------------------------------------------------------------------ Netz einsammeln

func _collect() -> void:
	map = (main.navigation as Node3D).get_world_3d().navigation_map
	var rids: Array[RID] = NavigationServer3D.map_get_regions(map)
	for rid: RID in rids:
		var d := {"rid": rid, "layers": NavigationServer3D.region_get_navigation_layers(rid),
			"enabled": NavigationServer3D.region_get_enabled(rid), "name": "?", "polys": []}
		var oid: int = NavigationServer3D.region_get_owner_id(rid)
		var owner: Object = instance_from_id(oid) if oid != 0 else null
		var mesh: NavigationMesh = null
		if owner is NavigationRegion3D:
			mesh = (owner as NavigationRegion3D).navigation_mesh
			d["name"] = str((owner as Node).get_path()).replace("/root/", "")
		if mesh != null:
			var xf: Transform3D = NavigationServer3D.region_get_transform(rid)
			var verts := mesh.get_vertices()
			for i in mesh.get_polygon_count():
				var idx := mesh.get_polygon(i)
				var pv := PackedVector3Array()
				for k in idx:
					pv.append(xf * verts[k])
				(d["polys"] as Array).append(pv)
		regions.append(d)
	# feste Reihenfolge (RIDs sind je Lauf anders): nach Name, dann erster Ecke
	regions.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ka: String = str(a["name"]) + ("" if (a["polys"] as Array).is_empty() else v3((a["polys"] as Array)[0][0]))
		var kb: String = str(b["name"]) + ("" if (b["polys"] as Array).is_empty() else v3((b["polys"] as Array)[0][0]))
		return ka < kb)
	var groups := {}
	var hc := HashingContext.new()
	hc.start(HashingContext.HASH_SHA256)
	for ri in regions.size():
		var d: Dictionary = regions[ri]
		var gname := _group(str(d["name"]))
		var g: Array = groups.get(gname, [0, 0, 0])
		g[0] += 1
		g[1] += (d["polys"] as Array).size()
		g[2] |= int(d["layers"])
		groups[gname] = g
		hc.update(("%d|%d|" % [int(d["layers"]), int(bool(d["enabled"]))]).to_utf8_buffer())
		for pv: PackedVector3Array in d["polys"]:
			hc.update(pv.to_byte_array())
		if not bool(d["enabled"]):
			continue
		for pv: PackedVector3Array in d["polys"]:
			polys.append(pv)
			poly_layers.append(int(d["layers"]))
	_line("Karte: %d Regionen, %d Polygone aktiv, %d Links, Zelle %.3f/%.3f, Merge-Skala %.3f, Kantenabstand %.2f" % [
		regions.size(), polys.size(), NavigationServer3D.map_get_links(map).size(),
		NavigationServer3D.map_get_cell_size(map), NavigationServer3D.map_get_cell_height(map),
		NavigationServer3D.map_get_merge_rasterizer_cell_scale(map), NavigationServer3D.map_get_edge_connection_margin(map)])
	_line("Weltnetz-Prüfsumme: %s" % [hc.finish().hex_encode().substr(0, 24)])
	for gname: String in groups.keys():
		var g: Array = groups[gname]
		_line("  Gruppe %-34s Regionen %5d  Polygone %6d  Layer 0x%X" % [gname, g[0], g[1], g[2]])
	var nav = main.navigation
	_line("Bits: live 0x%X, dead 0x%X, Durchgänge %d (zu: 0x%X), Decks %d" % [int(nav.live_object_bits), int(nav.dead_object_bits),
		nav.passage_count(), _closed_bits(), nav.deck_count()])


## Regionsname -> Gruppe (Zahlen und Block-Indizes weg)
static func _group(n: String) -> String:
	var parts := n.split("/")
	var last := parts[parts.size() - 1]
	var re := RegEx.create_from_string("[0-9_@\\-\\(\\), ]+")
	last = re.sub(last, "#", true)
	var parent := parts[parts.size() - 2] if parts.size() >= 2 else ""
	parent = re.sub(parent, "#", true)
	return (parent + "/" + last).right(34)


func _closed_bits() -> int:
	var nav = main.navigation
	var bits := 0
	for i in nav.passage_count():
		if not nav.is_passage_open(i):
			bits |= int(nav.passage_bit(i))
	return bits


# ------------------------------------------------------------------ Kanten-Prüfung (wie nav_region_builder_3d / nav_map_builder_3d)

## Zählt Kantenschlüssel mit mehr als zwei Kanten je Region (Regionsfehler) und unter den freien Kanten aller Regionen
## (Kartenfehler), wie die Engine es beim Abgleich tut. groups: Array von [Name, Array[PackedVector3Array]].
func _count_edges(groups: Array, cell: Vector3, lines: PackedStringArray) -> Array:
	var region_errors := 0
	var bad := 0
	var external := {}
	for gi in groups.size():
		var plist: Array = groups[gi][1]
		var keys := {}
		for pi in plist.size():
			var pv: PackedVector3Array = plist[pi]
			for e in pv.size():
				var a := _pkey(pv[e], cell)
				var b := _pkey(pv[(e + 1) % pv.size()], cell)
				var ek := ("%s|%s" % [a, b]) if a < b else ("%s|%s" % [b, a])
				if not keys.has(ek):
					keys[ek] = []
				(keys[ek] as Array).append([pi, e])
		var errs := 0
		for ek: String in keys.keys():
			var lst: Array = keys[ek]
			if lst.size() > 2:
				errs += lst.size() - 2
				lines.append("REGION %s: Schlüssel %s von %d Kanten belegt" % [groups[gi][0], ek, lst.size()])
				for pe: Array in lst:
					var pv2: PackedVector3Array = plist[pe[0]]
					lines.append("   Polygon %d Kante %d: %s -> %s" % [pe[0], pe[1], v3(pv2[pe[1]]), v3(pv2[(pe[1] + 1) % pv2.size()])])
			elif lst.size() == 1:
				if not external.has(ek):
					external[ek] = []
				(external[ek] as Array).append([gi, lst[0][0], lst[0][1]])
		if errs > 0:
			bad += 1
			region_errors += errs
	var map_errors := 0
	for ek: String in external.keys():
		var lst: Array = external[ek]
		if lst.size() > 2:
			map_errors += lst.size() - 2
			lines.append("KARTE: Schlüssel %s von %d freien Kanten belegt" % [ek, lst.size()])
			for e: Array in lst:
				var pv3: PackedVector3Array = (groups[e[0]][1] as Array)[e[1]]
				lines.append("   %s Polygon %d Kante %d: %s -> %s" % [groups[e[0]][0], e[1], e[2], v3(pv3[e[2]]), v3(pv3[(e[2] + 1) % pv3.size()])])
	return [region_errors, bad, map_errors]


func _edge_check() -> void:
	var cs: float = NavigationServer3D.map_get_cell_size(map)
	var ch: float = NavigationServer3D.map_get_cell_height(map)
	var sc: float = NavigationServer3D.map_get_merge_rasterizer_cell_scale(map)
	var cell := Vector3(cs * sc, ch * sc, cs * sc)
	var groups: Array = []
	var degenerate := 0
	for d: Dictionary in regions:
		if not bool(d["enabled"]):
			continue
		groups.append([d["name"], d["polys"]])
		for pv: PackedVector3Array in d["polys"]:
			var area := 0.0
			for j in range(2, pv.size()):
				area += (pv[j - 1] - pv[0]).cross(pv[j] - pv[0]).length() * 0.5
			if area < 1e-6:
				degenerate += 1
	var lines := PackedStringArray()
	lines.append("Merge-Zelle %s" % [cell])
	var r := _count_edges(groups, cell, lines)
	_line("Kantenprüfung Weltkarte (Zelle %.3f): Regionsfehler %d in %d Regionen, Kartenfehler %d, entartete Polygone %d" % [
		cell.x, r[0], r[1], r[2], degenerate])
	_write("kanten", lines)


## Nachbau des Einrast-Index (city_navigation._build_lookup): dieselben Polygone, in Eimern je LOOKUP_CELL und Quellregion;
## gezählt in zwei Rastern: 0,25 m (Stand vor dem Fix: map_create-Karte behielt ihr Anfangsraster) und dem Raster der
## Weltkarte (nach dem Fix).
func _lookup_edge_check() -> void:
	var nav = main.navigation
	var lk_cell: float = nav.LOOKUP_CELL
	var buckets := {}    # Vector3i -> [Name, Array[PackedVector3Array]]
	var src := 0
	for child in (nav as Node).get_children():
		var region := child as NavigationRegion3D
		if region == null or region.navigation_mesh == null or region.get_navigation_map() != map:
			continue
		var mesh := region.navigation_mesh
		if mesh.get_polygon_count() == 0:
			continue
		var xf := region.global_transform
		var verts := mesh.vertices
		if xf != Transform3D.IDENTITY:
			verts = xf * verts
		for i in mesh.get_polygon_count():
			var poly := mesh.get_polygon(i)
			var pts := PackedVector3Array()
			var mid := Vector3.ZERO
			for index in poly:
				pts.append(verts[index])
				mid += verts[index]
			mid /= float(poly.size())
			var key := Vector3i(floori(mid.x / lk_cell), floori(mid.z / lk_cell), src)
			if not buckets.has(key):
				buckets[key] = ["%s %s" % [region.name, key], []]
			(buckets[key][1] as Array).append(pts)
		src += 1
	var groups: Array = buckets.values()
	var cs: float = NavigationServer3D.map_get_cell_size(map)
	var sc: float = NavigationServer3D.map_get_merge_rasterizer_cell_scale(map)
	var lines := PackedStringArray()
	lines.append("== Raster 0,25 (vor dem Fix)")
	var r_old := _count_edges(groups, Vector3(0.25, 0.25, 0.25), lines)
	lines.append("== Raster der Weltkarte %.3f (nach dem Fix)" % [cs * sc])
	var r_new := _count_edges(groups, Vector3(cs * sc, NavigationServer3D.map_get_cell_height(map) * sc, cs * sc), lines)
	# (c) je Quellregion eine eigene Karte (Stand nach dem Fix): Kanten treffen nur auf Kanten derselben Quelle
	lines.append("== je Quellregion eine Karte, Raster %.3f (nach dem Fix)" % [cs * sc])
	var per_src := {}
	for key: Vector3i in buckets.keys():
		if not per_src.has(key.z):
			per_src[key.z] = []
		(per_src[key.z] as Array).append(buckets[key])
	var r_src := [0, 0, 0]
	for sk in per_src.keys():
		var rs := _count_edges(per_src[sk], Vector3(cs * sc, NavigationServer3D.map_get_cell_height(map) * sc, cs * sc), lines)
		for j in 3:
			r_src[j] += rs[j]
	_line("Nachbau Einrast-Index: %d Eimer (echt %d); Raster 0,25: Regionsfehler %d in %d Eimern, Kartenfehler %d; Raster %.3f: Regionsfehler %d in %d Eimern, Kartenfehler %d; je Quelle eine Karte (%d): Regionsfehler %d, Kartenfehler %d" % [
		buckets.size(), (nav._lk_rids as Array).size(), r_old[0], r_old[1], r_old[2], cs * sc, r_new[0], r_new[1], r_new[2],
		per_src.size(), r_src[0], r_src[2]])
	if nav.get("_lk_maps") != null:
		_line("Echte Index-Karten: %d" % [(nav._lk_maps as Array).size()])
	_write("kanten_index", lines)


static func _pkey(p: Vector3, cell: Vector3) -> String:
	return "%d,%d,%d" % [floori(p.x / cell.x), floori(p.y / cell.y), floori(p.z / cell.z)]


# ------------------------------------------------------------------ Eckhöhen (nav-low-collider-bump: Pendel-Stellen)

## Gehweg-Ecken im Rechteck: Anzahl, höchste, wie viele über 0,75 m (0,5 + Zellhöhe = Verdacht auf Buckel)
func _corner_heights(label: String, lo: Vector2, hi: Vector2) -> void:
	var n := 0
	var high := 0
	var top := -INF
	var hist := {}
	for i in polys.size():
		if (poly_layers[i] & WALKWAY) == 0:
			continue
		for p in polys[i]:
			if p.x < lo.x or p.x > hi.x or p.z < lo.y or p.z > hi.y:
				continue
			n += 1
			top = maxf(top, p.y)
			if p.y > 0.75:
				high += 1
			var b := snappedf(p.y, 0.05)
			hist[b] = int(hist.get(b, 0)) + 1
	var keys: Array = hist.keys()
	keys.sort()
	var hs := PackedStringArray()
	for k in keys:
		hs.append("%.2f:%d" % [k, hist[k]])
	_line("Eckhöhen %s (%.0f..%.0f, %.0f..%.0f): %d Ecken, höchste %.3f, über 0,75 m: %d | %s" % [label, lo.x, hi.x, lo.y, hi.y,
		n, top, high, " ".join(hs)])


func _areas() -> void:
	var squads = main.get("faction_squads")
	if squads != null and squads.has_method("headquarters_of"):
		var hq = squads.headquarters_of("militia")
		if hq != null and hq.entry != null and hq.entry.body != null and is_instance_valid(hq.entry.body):
			var c: Vector3 = (hq.entry.body as Node3D).global_position
			_line("Miliz-Kaserne bei (%.1f | %.1f)" % [c.x, c.z])
			_corner_heights("Kaserne", Vector2(c.x - 32.0, c.z - 32.0), Vector2(c.x + 32.0, c.z + 32.0))
	var mis := OS.get_environment("NS_MISSION")
	if mis.contains("ec01") or mis.contains("ch02"):
		_corner_heights("Rector Park", Vector2(33.0, -7.0), Vector2(77.0, 57.0))


# ------------------------------------------------------------------ Punkte ziehen

func _point_in(pv: PackedVector3Array, g: RandomNumberGenerator) -> Vector3:
	var j := g.randi_range(2, pv.size() - 1)
	var a := pv[0]
	var b := pv[j - 1]
	var c := pv[j]
	var r1 := g.randf()
	var r2 := g.randf()
	if r1 + r2 > 1.0:
		r1 = 1.0 - r1
		r2 = 1.0 - r2
	return a + (b - a) * r1 + (c - a) * r2


## Punkt auf einem beliebigen Polygon (mask 0) oder auf einem, das die Maske benutzen darf
func _pick(mask: int) -> Vector3:
	for _t in 2000:
		var i := rng.randi_range(0, polys.size() - 1)
		if mask == 0 or (poly_layers[i] & mask) != 0:
			return _point_in(polys[i], rng)
	return _point_in(polys[0], rng)


# ------------------------------------------------------------------ Abfragen

## Rückgabe [Fehlerzahl, Pfad, µs]
func _ask(variant: int, from: Vector3, to: Vector3, mask: int) -> Array:
	var h0 := fang.hits
	var t0 := Time.get_ticks_usec()
	var path: PackedVector3Array
	if variant == 0:
		path = NavigationServer3D.map_get_path(map, from, to, true, mask)
	else:
		path = walker_script.call("jam_path", map, from, to, mask)
	var dt := Time.get_ticks_usec() - t0
	return [fang.hits - h0, path, dt]


static func _plen(p: PackedVector3Array) -> float:
	var s := 0.0
	for i in range(1, p.size()):
		s += p[i].distance_to(p[i - 1])
	return s


static func _pct(v: Array, q: float) -> int:
	if v.is_empty():
		return 0
	var s := v.duplicate()
	s.sort()
	return s[mini(s.size() - 1, int(q * s.size()))]


func _run() -> void:
	var nav = main.navigation
	walker_script = load("res://scripts/characters/walker.gd")
	for m: Dictionary in walker_script.get_script_method_list():
		if str(m["name"]) == "jam_path":
			has_jam_path = true
	_line("Stand: walker.jam_path %s" % ["vorhanden (Fix)" if has_jam_path else "fehlt (vor dem Fix)"])
	fang.mutex.lock()
	_line("Kantenwarnungen beim Laden: Region %d Meldungen (Summe %d), Karte %d Meldungen (Summe %d)" % [
		fang.warn_region, fang.warn_region_sum, fang.warn_map, fang.warn_map_sum])
	fang.mutex.unlock()
	_line("Einrast-Index: Zustand %d, %d Regionen" % [int(nav._lk_state), (nav._lk_rids as Array).size()])
	_collect()
	_edge_check()
	_lookup_edge_check()
	_areas()
	_line("Fremdmeldungen bis Teststart: %s" % [_other_str()])
	rng.seed = int(OS.get_environment("NS_SEED")) if OS.get_environment("NS_SEED") != "" else 1
	var queries: Array = []   # [art, basis, mask, from, to]
	var n := int(OS.get_environment("NS_N")) if OS.get_environment("NS_N") != "" else 1000
	var live: int = nav.live_object_bits
	var dead: int = nav.dead_object_bits
	var closed := _closed_bits()
	for base: int in [WALKWAY, WALKWAY | INTERIOR, WALKWAY | ROAD | INTERIOR, WALKWAY | ROAD]:
		var nav_layers := (base & ~OBJECTS) | live
		var hop_mask := (nav_layers | closed) & ~(dead & ~closed)
		var det_mask := nav_layers & ~INTERIOR & ~dead
		for _i in n:
			# _try_hop: vom Ziel (irgendwo) zur Figur (auf eigenem Netz)
			var goal := _pick(0)
			var fig := _pick(nav_layers)
			queries.append(["hop", base, hop_mask, goal, fig])
			# Gegenrichtung: Figur -> Ziel (wie der eigene Weg des NavigationAgent)
			queries.append(["hop_rev", base, nav_layers, fig, goal])
			# _start_detour: Figur -> Punkt seitlich und etwas zurück
			var fig2 := _pick(nav_layers)
			var ang := rng.randf() * TAU
			var ahead := Vector3(cos(ang), 0.0, sin(ang))
			var side := ahead.cross(Vector3.UP)
			var di: int = rng.randi_range(0, 3)
			var sgn := 1.0 if di % 2 == 0 else -1.0
			var spot := fig2 + side * float(JAM_DETOURS[di]) * sgn - ahead * JAM_BACK
			queries.append(["detour", base, det_mask, fig2, spot])
			# rohe Ebenen ohne Objekt-Bits, zufällige Paare
			queries.append(["raw", base, base, _pick(0), _pick(0)])
	var qlines := PackedStringArray()
	var hq := HashingContext.new()
	hq.start(HashingContext.HASH_SHA256)
	for i in queries.size():
		var q: Array = queries[i]
		var ql := "%d %s %d %d %s %s" % [i, q[0], q[1], q[2], v3(q[3]), v3(q[4])]
		qlines.append(ql)
		hq.update(ql.to_utf8_buffer())
	_write("abfragen", qlines)
	_line("Abfragen: %d, Prüfsumme %s" % [queries.size(), hq.finish().hex_encode().substr(0, 24)])

	# --- je Abfrage A (map_get_path) und N (jam_path)
	var variants: Array[int] = [0]
	if has_jam_path:
		variants.append(1)
	var stats := {}     # "art/basis" -> Dictionary
	var res_lines := PackedStringArray()
	var budget := Time.get_ticks_usec()
	var fails := [0, 0]
	for i in queries.size():
		var q: Array = queries[i]
		var to: Vector3 = q[4]
		var key := "%s/%d" % [q[0], q[1]]
		if not stats.has(key):
			stats[key] = {"n": 0, "err": [0, 0], "reach": [0, 0], "empty": [0, 0], "dist": [0.0, 0.0], "len": [0.0, 0.0],
				"us": [[], []], "same": 0, "closer": 0, "farther": 0}
		var s: Dictionary = stats[key]
		s["n"] += 1
		var parts := PackedStringArray([str(i)])
		var hashes := [0, 0]
		var dists := [0.0, 0.0]
		for v in variants:
			var r := _ask(v, q[3], q[4], q[2])
			var path: PackedVector3Array = r[1]
			var d := INF
			if not path.is_empty():
				d = path[path.size() - 1].distance_to(to)
			var ln := _plen(path)
			s["err"][v] += r[0]
			if r[0] > 0:
				fails[v] += 1
			if path.is_empty():
				s["empty"][v] += 1
			elif d <= REACH:
				s["reach"][v] += 1
			if d < INF:
				s["dist"][v] += d
			s["len"][v] += ln
			(s["us"][v] as Array).append(r[2])
			hashes[v] = hash(path)
			dists[v] = d
			parts.append("%d %d %.3f %.3f %d" % [r[0], path.size(), ln, minf(d, 99999.0), hashes[v]])
		if has_jam_path:
			if hashes[0] == hashes[1]:
				s["same"] += 1
			elif dists[1] < dists[0] - 0.01:
				s["closer"] += 1
			elif dists[1] > dists[0] + 0.01:
				s["farther"] += 1
		res_lines.append(" | ".join(parts))
		if Time.get_ticks_usec() - budget > 40000:
			await process_frame
			budget = Time.get_ticks_usec()
	_write("res", res_lines)
	_line("Fehlabfragen: A (map_get_path) %d, N (jam_path) %s" % [fails[0], str(fails[1]) if has_jam_path else "-"])
	_line("Art/Basis       Abfr | A: Fehl erreicht leer  Ende->Ziel  Länge  µs mittel/p99/max | N: Fehl erreicht leer  Ende->Ziel  Länge  µs mittel/p99/max | gleich näher weiter")
	var keys: Array = stats.keys()
	keys.sort()
	for key: String in keys:
		var s: Dictionary = stats[key]
		var cnt: int = s["n"]
		var txt := "%-14s %6d" % [key, cnt]
		for v in variants:
			var us: Array = s["us"][v]
			var tot := 0
			for x in us:
				tot += x
			var ok_n: int = cnt - int(s["empty"][v])
			txt += " | %5d %8d %5d %10.2f %7.2f %6d/%d/%d" % [s["err"][v], s["reach"][v], s["empty"][v],
				float(s["dist"][v]) / maxf(1.0, ok_n), float(s["len"][v]) / maxf(1.0, cnt), tot / maxi(1, cnt), _pct(us, 0.99), _pct(us, 1.0)]
		if has_jam_path:
			txt += " | %6d %5d %6d" % [s["same"], s["closer"], s["farther"]]
		_line(txt)

	# --- closest_point: Index (city_navigation.closest_point) gegen Weltkarte, feste Stichproben
	var cp_n := int(OS.get_environment("NS_CP")) if OS.get_environment("NS_CP") != "" else 20000
	var g2 := RandomNumberGenerator.new()
	g2.seed = 99
	var cp_lines := PackedStringArray()
	var mism := 0
	var worst := 0.0
	var hits0: int = nav.lookup_hits
	var miss0: int = nav.lookup_misses
	for k in cp_n:
		var p := _point_in(polys[g2.randi_range(0, polys.size() - 1)], g2) + Vector3(g2.randf_range(-3.0, 3.0), g2.randf_range(-1.0, 2.0), g2.randf_range(-3.0, 3.0))
		var a: Vector3 = nav.closest_point(p)
		var b := NavigationServer3D.map_get_closest_point(map, p)
		var gap := a.distance_to(b)
		if gap > 0.001:
			mism += 1
			worst = maxf(worst, gap)
		cp_lines.append("%d %s %s" % [k, v3(a), v3(b)])
		if Time.get_ticks_usec() - budget > 40000:
			await process_frame
			budget = Time.get_ticks_usec()
	_write("cp", cp_lines)
	_line("closest_point: %d Stichproben, Index %d Treffer / %d Rückfälle, Index != Weltkarte (> 1 mm) %d, größte Abweichung %.3f m" % [
		cp_n, int(nav.lookup_hits) - hits0, int(nav.lookup_misses) - miss0, mism, worst])

	await _walk()
	_line("Fremdmeldungen gesamt: %s" % [_other_str()])
	fang.mutex.lock()
	_line("Kantenwarnungen gesamt: Region %d Meldungen (Summe %d), Karte %d Meldungen (Summe %d)" % [
		fang.warn_region, fang.warn_region_sum, fang.warn_map, fang.warn_map_sum])
	fang.mutex.unlock()
	_line("Ende nach %d s" % [(Time.get_ticks_msec() - t_start) / 1000])
	_write("summary", summary)
	print("NS FERTIG")
	quit()


# ------------------------------------------------------------------ Laufwege der Agenten (NS_WALK)

func _walk() -> void:
	var spec := OS.get_environment("NS_WALK")
	if spec == "":
		return
	var walk_s := float(OS.get_environment("NS_WALK_S")) if OS.get_environment("NS_WALK_S") != "" else 40.0
	var nav = main.navigation
	var agents: Array = main.squad.agents
	paused = false
	# Zwischensequenz überspringen und abwarten (sonst hält die Regie den Trupp)
	var r = main.get("mission_runner")
	var f_wait := Engine.get_physics_frames()
	while Engine.get_physics_frames() - f_wait < 1800:
		if r != null and r.cutscenes != null and r.cutscenes.playing:
			r.cutscenes.stop()
		if not main.camera_rig.cinematic and not main.input_locked and Engine.get_physics_frames() - f_wait > 30:
			break
		await physics_frame
	# Missionsfiguren anhalten: kein Gefecht, keine Regel, die den Trupp stört
	var held := 0
	if r != null:
		for u in (r.units as Dictionary).values():
			if u.person != null and is_instance_valid(u.person) and u.person is Node:
				(u.person as Node).process_mode = Node.PROCESS_MODE_DISABLED
				held += 1
	var hops0: int = walker_script.get("hops_started")
	var walks := spec.split(";", false)
	var k := 0
	var arrived := 0
	var lines := PackedStringArray()
	while k < walks.size():
		var batch: Array = []
		for ai in agents.size():
			if k >= walks.size():
				break
			var w := walks[k].split(">")
			var a := w[0].split(",")
			var b := w[1].split(",")
			var from: Vector3 = nav.closest_point(Vector3(float(a[0]), 0.5, float(a[1])))
			var to: Vector3 = nav.closest_point(Vector3(float(b[0]), 0.5, float(b[1])))
			var ag = agents[ai]
			ag.global_position = from + Vector3(0.0, 0.05, 0.0)
			ag.velocity = Vector3.ZERO
			ag.move_to(to)
			batch.append({"k": k, "ag": ag, "from": from, "to": to, "t": -1.0, "walked": 0.0, "last": from, "back": 0, "best": INF})
			k += 1
		var f0 := Engine.get_physics_frames()
		var next := 15
		while Engine.get_physics_frames() - f0 < int(walk_s * 60.0):
			await physics_frame
			var dt := Engine.get_physics_frames() - f0
			if dt < next:
				continue
			next += 15
			for e: Dictionary in batch:
				if float(e["t"]) >= 0.0:
					continue
				var ag = e["ag"]
				var pos: Vector3 = ag.global_position
				var last: Vector3 = e["last"]
				e["walked"] = float(e["walked"]) + Vector2(pos.x - last.x, pos.z - last.z).length()
				e["last"] = pos
				var to2: Vector3 = e["to"]
				var gap := Vector2(pos.x - to2.x, pos.z - to2.z).length()
				# Pendeln: Abstand zum Ziel wächst wieder um mehr als 1 m über das bisherige Minimum
				if gap > float(e["best"]) + 1.0:
					e["back"] = int(e["back"]) + 1
					e["best"] = gap
				e["best"] = minf(float(e["best"]), gap)
				if gap <= WALK_ARRIVE:
					e["t"] = float(dt) / 60.0
		for e: Dictionary in batch:
			var ag = e["ag"]
			var pos: Vector3 = ag.global_position
			var to3: Vector3 = e["to"]
			var from3: Vector3 = e["from"]
			var gap2 := Vector2(pos.x - to3.x, pos.z - to3.z).length()
			if float(e["t"]) >= 0.0:
				arrived += 1
			var line := "Laufweg %d: %s -> %s (Luftlinie %.1f m): %s, gelaufen %.1f m, Rückschritte %d, Rest %.1f m" % [e["k"],
				v3(from3), v3(to3), Vector2(to3.x - from3.x, to3.z - from3.z).length(),
				("angekommen nach %.1f s" % [e["t"]]) if float(e["t"]) >= 0.0 else "NICHT angekommen", e["walked"], e["back"], gap2]
			lines.append(line)
			_line(line)
	paused = true
	_line("Laufwege: %d von %d angekommen (je %.0f s), Missionsfiguren angehalten %d, Inselsprünge %d" % [arrived, walks.size(),
		walk_s, held, int(walker_script.get("hops_started")) - hops0])
	_write("walk", lines)


func _other_str() -> String:
	fang.mutex.lock()
	var s := PackedStringArray()
	for k: String in fang.other.keys():
		s.append("%dx %s" % [fang.other[k], k])
	fang.mutex.unlock()
	return "keine" if s.is_empty() else " || ".join(s)
