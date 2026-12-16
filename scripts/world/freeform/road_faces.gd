extends RefCounted
## road_faces.gd – FREIE KARTE, PFLASTER-AUFTEILUNG. Die Bordsteine (Strichränder zwischen den Mündungen + Bordstein-
## ketten der Kreuzungen) bilden geschlossene Schleifen – eine Halbkanten-Umrundung des ebenen Bordsteingraphen. Jede
## Schleife begrenzt eine Fläche:
##   UMSCHLOSSEN (positive Fläche): ein Block. Standard GEPFLASTERT wie heute – Band (Gehweg) zwischen Bordstein und
##     S = offset_polygon(Schleife, −Gehweg), dazu das Innere S mit Weltraster (WORLD). Faltet oder zerfällt S (sehr
##     schmaler Block), wird die ganze Fläche ein schmaler Platz. Füllung per Modell (faces[].at/fill): paved | ground
##     | grass – ohne Pflaster bleibt nur das Band, innen offener Boden.
##   AUSSEN (negative Fläche, eine je zusammenhängendem Netzteil): das Band außen herum, dazu Hausflächen (PAD) und
##     Vorplätze (APRON, Trapez von der Hausfront bis zur Gehweg-Hinterkante) für Häuser auf offenem Boden.
##
## Das Band entsteht als REISSVERSCHLUSS: jede Bordsteinecke wird auf S projiziert (Punkte in S eingefügt), zwischen zwei
## Ecken liegt ein Stück aus Bordsteinsegment und S-Kette. Dadurch ist die Aufteilung WASSERDICHT (jede innere Kante
## gehört genau zwei Stücken, mit identischen Punkten – auch zu Fahrbahnband und Kreuzungspolygon) und ÜBERLAPPUNGSFREI.
## UV (Vertex-Vertrag von paving_surface): CURB = (Abstand vom Bordstein d, Lauf s ab Mitte des Bordsteinlaufs) – exakt
## affin je Stück (gerade Läufe als ein Stück, Kurven als Dreiecke mit eigenem Rahmen); LOCAL = Raster entlang der Ecke
## (Ecken, Wendehammer, enge Kurven: sonst Sonnenstrahl-Moiré); WORLD = Weltraster (Inneres, Hausflächen).
##
## Konventionen wie road_geometry.gd: Vector2(x, z), "CCW" = positive Fläche, Inneres auf der rn-Seite (rechts).
##   faces[i].loop  Bordsteinschleife, Fläche auf der rn-Seite (umschlossen: CCW; außen: CW)
##   paving[i].poly CCW; frame bildet Welt -> UV ab (uv = frame * p); uv je Punkt liegt zusätzlich bei
##   curbs         Bordsteinschleifen als Polylinien (geschlossen: erster Punkt am Ende wiederholt), Gehweg rechts (rn)
##   back_edges    Grenzen Pflaster/offener Boden als Polylinien, Pflaster rechts (rn), offener Boden links
##   paved_union   Befestigte Fläche (Fahrbahn + Pflaster) nach NONZERO: positive Polygone zählen +1, negative −1
##   inner_edges   Grenzen Band/Inneres gepflasterter Blöcke (für die MIXED-Zellen des Rasters)
##
## JE FLÄCHE ZWISCHENGESPEICHERT (Aufgabe A „Straßen zeichnen ohne Ruckeln“): Versatz, Reißverschluss und Beschnitt
## einer Fläche hängen nur an ihrer Bordsteinschleife (Punkte, Gruppen samt Rahmen/Art/Besitzer, Gehwegbreiten, Lauf-s),
## ihrer Füllung, den Konturen, gegen die sie beschnitten wird (Löcher bzw. ältere Geschwister) und der Viertelkarte
## (Farbton der Stücke). Mit genau diesem Schlüssel merkt sich build() das Ergebnis je Fläche (_face_cache) – ein Strich
## rechnet danach nur die Flächen neu, deren Schleife er berührt. Bitgleich (derselbe Code rechnet jede Fläche); nur die
## Flächennummer ("face", Besitzer "face:<n>" der Innenflächen) wird beim Wiederverwenden neu gestempelt.
## GEMESSEN vorher: 20 von 26 ms je Aufbau (14 Striche) in dieser Schleife.
##
## HÄUSER ALLEIN GEÄNDERT (Editor): Hausflächen und Vorplätze hängen am Straßennetz, das Straßennetz aber nie an ihnen.
## build() merkt sich deshalb, wo in paving/paved_union/back_edges der Straßenteil endet (road_*), und je Haus seine
## Stücke (house_parts). update_houses() rechnet danach NUR die Häuser neu, deren Grundriss oder Tür sich geändert hat,
## samt der Nachbarn in Reichweite (Vorplätze werden gegen die Stücke früherer Häuser beschnitten) – und nennt in
## house_dirty das Rechteck, dessen Pflaster sich wirklich geändert hat. Gleiches Ergebnis wie build(), Stück für Stück.

const RoadGeometry = preload("res://scripts/world/freeform/road_geometry.gd")
const Districts = preload("res://scripts/data/districts.gd")

const BAND := 0
const CORNER := 1
const INTERIOR := 2
const APRON := 3
const PAD := 4

const CURB := 0
const LOCAL := 1
const WORLD := 2

const PAD_MARGIN := 1.0          # Pflaster unter dem Haus reicht so weit über die Wände
const APRON_REACH := 25.0        # Vorplatz nur, wenn die Straße so nah ist (wie das Einrasten der Häuser)
const TIGHT_RADIUS := 10.0       # Bordsteinradius auf der Innenseite darunter: LOCAL statt CURB
const MIN_INTERIOR := 1.0        # m² – kleineres S gilt als zerfallen
const AFFINE_EPS := 0.01         # m: so genau muss ein zusammengefasstes gerades Stück affin sein
const PROJ_WINDOW := 24          # Suchfenster der Projektion (S-Segmente)
## Clipper rundet auf ein Ganzzahlraster: seine Ecken liegen bis ~1e-5 m neben den eigenen Projektionen. Alles unter
## 5 mm gilt als DERSELBE Punkt (sonst entstehen entartete Dreiecke und gerade Läufe zerfallen in Splitter).
const SNAP := 5e-3
const HOLE_CUT_DEPTH := 6
## So weit um den Grundriss reichen die Stücke eines Hauses (Hausfläche + Vorplatz bis über die Fahrbahnmitte) und
## die Suche nach Stücken, gegen die sie beschnitten werden (PAD_MARGIN + APRON_REACH + halbe Fahrbahn + Luft)
const HOUSE_REACH := PAD_MARGIN + APRON_REACH + 12.0
const HALF_MAP := 495.0          # halbe Kartenkante (update_houses ohne Vorstand: ganze Karte schmutzig)

## Ergebnisse je Fläche des letzten build() (Schlüssel -> Eintrag, siehe Kopf) – nur Packed-Arrays, Wörterbücher und
## Zahlen, nichts, was beim Beenden als Objekt übrig bliebe. Jeder build() behält nur, was er selbst benutzt hat.
static var _face_cache: Dictionary = {}

## Ergebnis: siehe Kopf. Trägt sich zusätzlich in geo.faces ein und setzt geo.stats.paved_m2. Setzt danach die Laternen
## überall, wo Wege sind (geo.place_walk_lamps, ~5 ms auf missions/dead_end.json) – defer_lamps: das übernimmt der
## Aufrufer später (FreeformBuilder im gestaffelten Neubau: erst im Bild der Ausstattung, nicht im Flächen-Bild).
static func build(geo, model, defer_lamps := false) -> Dictionary:
	var out := {"faces": [], "paving": [], "curbs": [], "back_edges": [], "paved_union": [], "inner_edges": [],
		"outlines": {}, "stats": {}}
	if geo == null:
		return out
	var traced := _trace_loops(geo)
	var loops: Array = traced["loops"]
	var groups: Array = traced["groups"]
	var comp := _components(geo)
	# Flächen: umschlossene zuerst (feste Reihenfolge), dann die äußeren
	var faces: Array = []
	var face_of_loop := {}
	for pass_outer in [false, true]:
		for li in loops.size():
			var lp: Dictionary = loops[li]
			var area := RoadGeometry.signed_area(lp["pts"])
			if absf(area) < 0.01 or (area < 0.0) != pass_outer:
				continue
			var first_stroke := int(lp["stroke"])
			face_of_loop[li] = faces.size()
			faces.append({"loop": lp["pts"], "outer": pass_outer, "fill": "ground" if pass_outer else "paved",
				"key": _key_point(lp["pts"]), "area": absf(area), "component": int(comp.get(first_stroke, first_stroke)),
				"holes": PackedInt32Array(), "parent": -1, "plaza": false, "loop_index": li})
	# Äußere Schleifen, die in einem Block eines ANDEREN Netzteils liegen: Loch dieses Blocks
	for fi in faces.size():
		var f: Dictionary = faces[fi]
		if not bool(f["outer"]):
			continue
		var probe: Vector2 = (f["loop"] as PackedVector2Array)[0]
		var best := -1
		var best_area := INF
		for gi in faces.size():
			var g: Dictionary = faces[gi]
			if bool(g["outer"]) or int(g["component"]) == int(f["component"]) or float(g["area"]) >= best_area:
				continue
			if Geometry2D.is_point_in_polygon(probe, g["loop"]):
				best = gi
				best_area = float(g["area"])
		f["parent"] = best
		if best >= 0:
			var holes: PackedInt32Array = faces[best]["holes"]
			holes.append(fi)
			faces[best]["holes"] = holes
	out["faces"] = faces
	# Füllungen aus dem Modell
	var overrides: Variant = RoadGeometry._mget(model, "faces", [])
	if overrides is Array:
		for entry: Variant in overrides:
			if not (entry is Dictionary):
				continue
			var at := RoadGeometry._v2((entry as Dictionary).get("at", null), Vector2.INF)
			var fill := str((entry as Dictionary).get("fill", "paved"))
			if at == Vector2.INF or not (fill in ["paved", "ground", "grass"]):
				continue
			var idx := face_at(faces, at)
			if idx >= 0:
				faces[idx]["fill"] = fill
	var paving: Array = []
	var curbs: Array = []
	var back: Array = []
	var inner_edges: Array = []
	var union: Array = []
	var outlines := {}          # Netzteil -> Außenkontur samt Band (CCW)
	var interiors := {}         # Fläche -> S (Inneres, CCW) – für Häuser in ungepflasterten Blöcken
	var clipped := 0
	# äußere Schleifen zuerst: ihre Konturen brauchen Blöcke (Löcher) und Häuser
	var order: Array = []
	for fi in faces.size():
		if bool(faces[fi]["outer"]):
			order.append(fi)
	for fi in faces.size():
		if not bool(faces[fi]["outer"]):
			order.append(fi)
	var districts_key := _districts_key(model)
	var next_cache := {}
	for fi: int in order:
		var f: Dictionary = faces[fi]
		var lp: Dictionary = loops[int(f["loop_index"])]
		var L: PackedVector2Array = lp["pts"]
		curbs.append(_closed(L))
		# Gleiche Eingaben wie ein früherer Aufbau? Dann dessen Ergebnis (siehe Kopf JE FLÄCHE ZWISCHENGESPEICHERT)
		var cut_by: Array = []
		if bool(f["outer"]):
			for gi: int in order:
				if gi == fi:
					break
				var g: Dictionary = faces[gi]
				if bool(g["outer"]) and int(g["parent"]) == int(f["parent"]) and outlines.has(int(g["component"])):
					cut_by.append(outlines[int(g["component"])])
		else:
			for h: int in f["holes"]:
				var hc := int(faces[h]["component"])
				if outlines.has(hc):
					cut_by.append(outlines[hc])
		var key := _face_key(lp, groups, f, cut_by, districts_key)
		var known: Variant = _face_cache.get(key)
		if known is Dictionary:
			next_cache[key] = known
			clipped += int(known["clipped"])
			var again := _stamp(known, fi)
			if bool(f["outer"]):
				if known["o"] == null:
					continue
				var o_known: PackedVector2Array = known["o"]
				outlines[int(f["component"])] = o_known
				paving.append_array(again)
				union.append(o_known)
				back.append(_closed(o_known))
				continue
			if bool(known["plaza"]):
				f["plaza"] = true
			elif str(f["fill"]) == "paved":
				inner_edges.append(known["s_ins"])
			else:
				interiors[fi] = known["s_ins"]
				union.append(_reversed(known["s_ins"]))
				back.append(_closed(_reversed(known["s_ins"])))
			paving.append_array(again)
			continue
		var entry := {"fi": fi, "o": null, "pieces": [], "clipped": 0, "plaza": false, "s_ins": PackedVector2Array()}
		next_cache[key] = entry
		if bool(f["outer"]):
			var rev := _reversed(L)
			var wrev := _reversed_segment_walk(lp["wa"])
			var o_list := _offset_var(rev, wrev, true)
			if o_list.is_empty():
				continue
			var o := _largest(o_list)
			entry["o"] = o
			outlines[int(f["component"])] = o
			var pieces: Array = []
			var z := _zipper(lp, _reversed(o), groups, pieces)
			if not bool(z["ok"]):
				pieces = _ring_fallback(o, rev, str(lp["owner"]))
			# Band gegen ältere Geschwister-Netzteile im selben Umfeld beschneiden (überlappungsfrei)
			var before: Array = []
			for gi: int in order:
				if gi == fi:
					break
				var g: Dictionary = faces[gi]
				if bool(g["outer"]) and int(g["parent"]) == int(f["parent"]) and outlines.has(int(g["component"])):
					before.append(outlines[int(g["component"])])
			if not before.is_empty():
				pieces = _clip_pieces(pieces, before)
				for piece: Dictionary in pieces:
					if piece.has("clipped"):
						clipped += 1
						entry["clipped"] = int(entry["clipped"]) + 1
			for piece: Dictionary in pieces:
				piece["face"] = fi
				paving.append(piece)
			entry["pieces"] = pieces
			union.append(o)
			back.append(_closed(o))
			continue
		# umschlossener Block
		var hole_outlines: Array = []
		for h: int in f["holes"]:
			var hc := int(faces[h]["component"])
			if outlines.has(hc):
				hole_outlines.append(outlines[hc])
		var s_list := _offset_var(L, lp["wa"], false)
		var pieces: Array = []
		var s_ins := PackedVector2Array()
		var ok := s_list.size() == 1 and RoadGeometry.signed_area(s_list[0]) >= MIN_INTERIOR
		if ok:
			var z := _zipper(lp, s_list[0], groups, pieces)
			ok = bool(z["ok"])
			if ok:
				s_ins = z["s_ins"]
		if not ok:
			# schmaler Platz: die ganze Fläche
			f["plaza"] = true
			entry["plaza"] = true
			pieces.clear()
			for poly: PackedVector2Array in _subtract_all([L], hole_outlines):
				pieces.append(_piece(poly, INTERIOR, WORLD, Transform2D.IDENTITY, "face:%d" % fi))
		else:
			if not hole_outlines.is_empty():
				pieces = _clip_pieces(pieces, hole_outlines)
				for piece: Dictionary in pieces:
					if piece.has("clipped"):
						clipped += 1
						entry["clipped"] = int(entry["clipped"]) + 1
			entry["s_ins"] = s_ins
			if str(f["fill"]) == "paved":
				for poly: PackedVector2Array in _subtract_all([s_ins], hole_outlines):
					pieces.append(_piece(poly, INTERIOR, WORLD, Transform2D.IDENTITY, "face:%d" % fi))
				inner_edges.append(s_ins)
			else:
				interiors[fi] = s_ins
				union.append(_reversed(s_ins))      # Loch in der befestigten Fläche (NONZERO: −1)
				back.append(_closed(_reversed(s_ins)))
		for piece: Dictionary in pieces:
			piece["face"] = fi
			paving.append(piece)
		entry["pieces"] = pieces
	_face_cache = next_cache
	# Häuser auf offenem Boden: Hausfläche + Vorplatz. Bis hierher hängt alles NUR am Straßennetz – die Grenzen
	# merken, damit update_houses nach einer reinen Hausänderung den Straßenteil unverändert übernimmt.
	out["road_paving"] = paving.size()
	out["road_union"] = union.size()
	out["road_back"] = back.size()
	out["interiors"] = interiors
	out["house_parts"] = _all_house_pieces(geo, faces, outlines, interiors, model, paving, union, back, {})
	var stats := _stats(paving, faces.size(), clipped)
	out["paving"] = paving
	out["curbs"] = curbs
	out["back_edges"] = back
	out["paved_union"] = union
	out["inner_edges"] = inner_edges
	out["outlines"] = outlines
	out["stats"] = stats
	out["lamp_lines"] = _lamp_lines(geo, loops, groups)
	if geo is Object:
		geo.faces = out
		if "stats" in geo and geo.stats is Dictionary:
			geo.stats["paved_m2"] = stats["paved_m2"]
		# Laternen überall, wo Wege sind (Lücken der Bordsteinschleifen, Plätze) – braucht Schleifen und Pflaster
		if not defer_lamps and (geo as Object).has_method("place_walk_lamps"):
			geo.place_walk_lamps(out, model)
	return out


## Laternenlinien je Bordsteinschleife (Index = Schleife wie faces[].loop_index, Gehweg rechts): Punkte und je Segment
## der Laternenabstand (lamps der Straße; Ecke: der kleinere eingeschaltete ihrer beiden Arme), die Gehwegbreite und
## die Straße (Würfel der Farbe). RoadGeometry.place_walk_lamps geht sie ab.
static func _lamp_lines(geo, loops: Array, groups: Array) -> Array:
	var out: Array = []
	if not (geo is Object):
		return out
	var strokes: Array = geo.strokes
	var road_stroke: Dictionary = geo.road_stroke
	for lp: Dictionary in loops:
		var grp: PackedInt32Array = lp["grp"]
		var wa: PackedFloat32Array = lp["wa"]
		var wb: PackedFloat32Array = lp["wb"]
		var sp := PackedFloat32Array()
		var walk := PackedFloat32Array()
		var road := PackedStringArray()
		for i in grp.size():
			var g: Dictionary = groups[grp[i]]
			var lamp := 0.0
			var rid := ""
			if int(g["kind"]) == CORNER:
				for si: int in g.get("arm_strokes", PackedInt32Array()):
					var x := float(strokes[si]["lamps"])
					if x > 0.0 and (lamp <= 0.0 or x < lamp):
						lamp = x
				rid = str(g.get("arm_road", ""))
			else:
				rid = str(g["owner"])
				var si := int(road_stroke.get(rid, -1))
				if si >= 0:
					lamp = float(strokes[si]["lamps"])
			sp.append(lamp)
			walk.append(minf(wa[i], wb[i]))
			road.append(rid)
		out.append({"pts": lp["pts"], "sp": sp, "walk": walk, "road": road})
	return out


## Nur die Häuser neu (Editor: Haus gesetzt, verschoben, gelöscht – Straßen und Blockfüllungen UNVERÄNDERT, geo ist
## dasselbe Netz wie bei prev). Übernimmt den Straßenteil von prev, rechnet geänderte Häuser und ihre Nachbarn in
## Reichweite neu und liefert ein neues Ergebnis wie build() – plus "house_dirty": Rechteck der Stücke, die sich
## wirklich geändert haben (Rect2() = keins; ein Haus im gepflasterten Block hat gar keine eigenen Stücke).
## Trägt sich wie build() in geo.faces ein. Fehlt prev der Straßenteil (älterer Stand), rechnet es alles neu.
static func update_houses(prev: Dictionary, geo, model) -> Dictionary:
	if geo == null or not prev.has("road_paving") or not prev.has("house_parts") or not prev.has("interiors"):
		var full := build(geo, model)
		full["house_dirty"] = Rect2(-HALF_MAP, -HALF_MAP, HALF_MAP * 2.0, HALF_MAP * 2.0)
		return full
	var out := prev.duplicate()   # flach: faces, curbs, outlines, inner_edges bleiben dieselben Objekte
	var paving: Array = (prev["paving"] as Array).slice(0, int(prev["road_paving"]))
	var union: Array = (prev["paved_union"] as Array).slice(0, int(prev["road_union"]))
	var back: Array = (prev["back_edges"] as Array).slice(0, int(prev["road_back"]))
	var old_parts: Dictionary = prev["house_parts"]
	var faces: Array = prev["faces"]
	var parts := _all_house_pieces(geo, faces, prev["outlines"], prev["interiors"], model, paving, union, back, old_parts)
	# Was sich am Boden wirklich ändert: Stücke neu gerechneter Häuser, die anders aussehen als vorher (alt UND neu –
	# das alte Pflaster muss auch weg)
	var dirty := Rect2()
	var has := false
	var ids := {}
	for id: Variant in old_parts:
		ids[id] = true
	for id: Variant in parts:
		ids[id] = true
	for id: Variant in ids:
		var a: Dictionary = old_parts.get(id, {})
		var b: Dictionary = parts.get(id, {})
		if is_same(a, b) or _same_pieces(a, b):
			continue
		for part: Dictionary in [a, b]:
			for piece: Dictionary in part.get("paving", []):
				var box := RoadGeometry._bbox(piece["poly"])
				dirty = box if not has else dirty.merge(box)
				has = true
	var stats := _stats(paving, faces.size(), int((prev.get("stats", {}) as Dictionary).get("clipped", 0)))
	out["paving"] = paving
	out["paved_union"] = union
	out["back_edges"] = back
	out["house_parts"] = parts
	out["stats"] = stats
	if geo is Object:
		geo.faces = out
		if "stats" in geo and geo.stats is Dictionary:
			geo.stats["paved_m2"] = stats["paved_m2"]
		# Laternen meiden Häuser und Türen: neu setzen und, wo sich etwas geändert hat, das Rechteck mit melden – sonst
		# bliebe z. B. eine Platzlaterne im neu gesetzten Haus stehen (der Editor baut nur house_dirty neu, und
		# FreeformBuilder.stage_visuals nimmt die Laternen mit, sobald die Ausstattung abweicht)
		if (geo as Object).has_method("place_walk_lamps") and out.has("lamp_lines"):
			var before: Array = (geo.lamps as Array).duplicate()
			geo.place_walk_lamps(out, model)
			var moved := _lamp_change(before, geo.lamps)
			if moved.has_area():
				dirty = moved if not has else dirty.merge(moved)
	out["house_dirty"] = dirty
	return out


## Rechteck um alle Laternen, die es nur vorher oder nur nachher gibt (Rect2() = keine Änderung)
static func _lamp_change(before: Array, after: Array) -> Rect2:
	var old := {}
	for lamp: Dictionary in before:
		old[lamp["p"]] = true
	var now := {}
	for lamp: Dictionary in after:
		now[lamp["p"]] = true
	var gone: Array[Vector2] = []
	for p: Vector2 in old:
		if not now.has(p):
			gone.append(p)
	for p: Vector2 in now:
		if not old.has(p):
			gone.append(p)
	var box := Rect2()
	for i in gone.size():
		var r := Rect2(gone[i], Vector2.ZERO).grow(1.0)
		box = r if i == 0 else box.merge(r)
	return box


## Schlüssel des Ergebnisses einer Fläche: alles, was Versatz, Reißverschluss und Beschnitt lesen. Die Gruppen der
## Schleife werden auf ihren Inhalt abgebildet (ihre Nummern im groups-Feld wechseln mit jedem Aufbau).
static func _face_key(lp: Dictionary, groups: Array, f: Dictionary, cut_by: Array, districts_key: Array) -> Array:
	var remap := {}
	var local := PackedInt32Array()
	var infos: Array = []
	for g: int in lp["grp"]:
		if not remap.has(g):
			remap[g] = infos.size()
			var info: Dictionary = groups[g]
			infos.append([info["mode"], info["kind"], info["frame"], info["owner"]])
		local.append(int(remap[g]))
	return [bool(f["outer"]), str(f["fill"]), lp["pts"], local, infos, lp["wa"], lp["wb"], lp["sa"], lp["sb"],
		str(lp["owner"]), cut_by, districts_key]


## Viertelkarte des Modells (Farbton der Stücke hängt daran)
static func _districts_key(model) -> Array:
	var dm: Variant = RoadGeometry._mget(model, "districts", null)
	if dm is Object and "cells" in dm and "keys" in dm:
		return [hash((dm as Object).get("cells")), (dm as Object).get("keys")]
	return []


## Stücke eines gemerkten Ergebnisses für Fläche fi: dieselben, wenn es damals auch fi war, sonst Kopien mit neuer
## Flächennummer (Innenflächen tragen sie auch im Besitzer)
static func _stamp(known: Dictionary, fi: int) -> Array:
	var pieces: Array = known["pieces"]
	var was := int(known["fi"])
	if was == fi:
		return pieces
	var own := "face:%d" % was
	var out: Array = []
	for piece: Dictionary in pieces:
		var copy := piece.duplicate()
		copy["face"] = fi
		if str(copy.get("owner", "")) == own:
			copy["owner"] = "face:%d" % fi
		out.append(copy)
	return out


## Kennzahlen der Aufteilung (Flächen je Art in m²)
static func _stats(paving: Array, face_count: int, clipped: int) -> Dictionary:
	var stats := {"paved_m2": 0.0, "band_m2": 0.0, "interior_m2": 0.0, "pad_m2": 0.0, "pieces": paving.size(),
		"faces": face_count, "clipped": clipped}
	for piece: Dictionary in paving:
		var a := RoadGeometry.signed_area(piece["poly"])
		stats["paved_m2"] = float(stats["paved_m2"]) + a
		match int(piece["kind"]):
			BAND, CORNER:
				stats["band_m2"] = float(stats["band_m2"]) + a
			INTERIOR:
				stats["interior_m2"] = float(stats["interior_m2"]) + a
			_:
				stats["pad_m2"] = float(stats["pad_m2"]) + a
	return stats


## Index der umschlossenen Fläche, in der p liegt (die kleinste; Löcher – eingeschlossene Netzteile – zählen nicht
## dazu). −1 = außen, auf einer Straße oder in einem Loch.
static func face_at(faces: Array, p: Vector2) -> int:
	var best := -1
	var best_area := INF
	for i in faces.size():
		var f: Dictionary = faces[i]
		if bool(f.get("outer", false)) or float(f.get("area", 0.0)) >= best_area:
			continue
		if not Geometry2D.is_point_in_polygon(p, f["loop"]):
			continue
		var in_hole := false
		for h: int in f.get("holes", PackedInt32Array()):
			var hl: PackedVector2Array = faces[h]["loop"]
			if Geometry2D.is_point_in_polygon(p, _reversed(hl)):
				in_hole = true
				break
		if in_hole:
			continue
		best = i
		best_area = float(f["area"])
	return best


# ==============================================================================
#  SCHLEIFEN
# ==============================================================================

## Halbkanten: rechter Rand eines Strichs läuft a->b, linker b->a (Gehweg jeweils rn). An der Ankunftsmündung (CW-Ecke
## des Arms) geht es rückwärts über die Bordsteinkette zum vorigen Arm (CCW-Ecke) und dort dessen Rand weiter.
## Je Punkt: pts, und je SEGMENT (Punkt i -> i+1): Gruppe, Gehwegbreite und Lauf-s an beiden Enden.
static func _trace_loops(geo) -> Dictionary:
	var loops: Array = []
	var groups: Array = []
	var used := {}
	var strokes: Array = geo.strokes
	for s: Dictionary in strokes:
		for right: bool in [true, false]:
			var key := Vector2i(int(s["id"]), 1 if right else 0)
			if used.has(key):
				continue
			var lp := _new_loop(int(s["id"]))
			if bool(s["closed"]):
				used[key] = true
				_append_side(lp, s, right, groups, true)
			else:
				_walk(geo, lp, s, right, used, groups)
			if (lp["pts"] as PackedVector2Array).size() >= 3:
				loops.append(lp)
	return {"loops": loops, "groups": groups}


static func _new_loop(stroke: int) -> Dictionary:
	return {"pts": PackedVector2Array(), "grp": PackedInt32Array(), "wa": PackedFloat32Array(),
		"wb": PackedFloat32Array(), "sa": PackedFloat32Array(), "sb": PackedFloat32Array(), "stroke": stroke,
		"owner": ""}


static func _walk(geo, lp: Dictionary, s0: Dictionary, right0: bool, used: Dictionary, groups: Array) -> void:
	var s := s0
	var right := right0
	var guard := 0
	while guard < 100000:
		guard += 1
		var key := Vector2i(int(s["id"]), 1 if right else 0)
		if used.has(key):
			break
		used[key] = true
		if str(lp["owner"]) == "":
			lp["owner"] = (s["roads"] as PackedStringArray)[0]
		_append_side(lp, s, right, groups, false)
		var nid: String = s["node_b"] if right else s["node_a"]
		var j: Dictionary = geo.junctions.get(nid, {})
		if j.is_empty():
			break
		var arms: Array = j["arms"]
		var n := arms.size()
		var k := -1
		for i in n:
			var arm: Dictionary = arms[i]
			if int(arm["stroke"]) == int(s["id"]) and bool(arm["at_start"]) == (not right):
				k = i
				break
		if k < 0:
			break
		var prev := (k - 1 + n) % n
		var chain: PackedVector2Array = (j["curb_chains"] as Array)[prev]
		var arm_k: Dictionary = arms[k]
		var arm_p: Dictionary = arms[prev]
		_append_chain(lp, chain, float(arm_k["walk_cw"]), float(arm_p["walk_ccw"]), j, prev, groups)
		s = geo.strokes[int(arm_p["stroke"])]
		right = bool(arm_p["at_start"])


## Rand eines Strichs (ohne seinen letzten Punkt – mit ihm beginnt die folgende Kette). closed: ganzer Ring.
static func _append_side(lp: Dictionary, s: Dictionary, right: bool, groups: Array, closed: bool) -> void:
	var c: PackedVector2Array = s["center"]
	var nor: PackedVector2Array = s["normals"]
	var kap: PackedFloat32Array = s["kappa"]
	var hw: float = s["hw"]
	var walk: Vector2 = s["walk"]
	var w := walk.y if right else walk.x
	var u := hw if right else -hw
	var ka: int = s["k_a"]
	var kb: int = s["k_b"]
	if closed:
		ka = 0
		kb = c.size() - 1
	var idx: Array[int] = []
	if right:
		for k in range(ka, kb + 1):
			idx.append(k)
	else:
		for k in range(kb, ka - 1, -1):
			idx.append(k)
	var pts := PackedVector2Array()
	for k in idx:
		pts.append(c[k] + nor[k] * u)
	# Lauf-s: Bogenlänge am Bordstein ab der Laufmitte
	var cum := PackedFloat32Array()
	cum.resize(pts.size())
	for i in range(1, pts.size()):
		cum[i] = cum[i - 1] + pts[i - 1].distance_to(pts[i])
	var half := cum[cum.size() - 1] * 0.5 if not cum.is_empty() else 0.0
	# Gruppen: gerade/weite Stücke CURB, enge Innenkurven LOCAL (je zusammenhängendem Stück ein Rahmen)
	var band_group := groups.size()
	groups.append({"mode": CURB, "kind": BAND, "frame": Transform2D.IDENTITY,
		"owner": RoadGeometry.road_at_v(s, (float((s["mouth_v"] as Vector2).x) + float((s["mouth_v"] as Vector2).y)) * 0.5)})
	var tight := PackedByteArray()
	tight.resize(idx.size())
	var sign := 1.0 if right else -1.0
	for i in idx.size():
		var kk: float = kap[idx[i]]
		var inner := kk * sign > 0.0
		tight[i] = 1 if inner and absf(kk) > 1e-4 and (1.0 / absf(kk) - hw) < TIGHT_RADIUS else 0
	var last := idx.size() - 1
	var cur_tight := -1
	var out_pts: PackedVector2Array = lp["pts"]   # typisierte Variable: Anhängen wirkt im Wörterbuch (ein "as"-Cast kopiert)
	for i in last:
		var seg_tight := tight[i] == 1 or tight[i + 1] == 1
		var g := band_group
		if seg_tight:
			if cur_tight < 0:
				cur_tight = _local_group(groups, pts, i, tight, BAND, str(groups[band_group]["owner"]))
			g = cur_tight
		else:
			cur_tight = -1
		out_pts.append(pts[i])
		_push_seg(lp, g, w, w, cum[i] - half, cum[i + 1] - half)
	lp["pts"] = out_pts
	# ohne Ring: der letzte Punkt folgt als Anfang der Kette


static func _push_seg(lp: Dictionary, g: int, wa: float, wb: float, sa: float, sb: float) -> void:
	var grp: PackedInt32Array = lp["grp"]
	grp.append(g)
	lp["grp"] = grp
	var a: PackedFloat32Array = lp["wa"]
	a.append(wa)
	lp["wa"] = a
	var b: PackedFloat32Array = lp["wb"]
	b.append(wb)
	lp["wb"] = b
	var x: PackedFloat32Array = lp["sa"]
	x.append(sa)
	lp["sa"] = x
	var y: PackedFloat32Array = lp["sb"]
	y.append(sb)
	lp["sb"] = y


## Enge Kurve ab Punkt i: LOCAL-Gruppe, Rahmen entlang der Sehne des engen Stücks
static func _local_group(groups: Array, pts: PackedVector2Array, i: int, tight: PackedByteArray, kind: int,
		owner: String) -> int:
	var j := i + 1
	while j < pts.size() - 1 and (tight[j] == 1 or tight[j + 1] == 1):
		j += 1
	var axis := (pts[j] - pts[i])
	if axis.length() < 0.5:
		axis = pts[mini(i + 1, pts.size() - 1)] - pts[i]
	groups.append({"mode": LOCAL, "kind": kind, "frame": _local_frame(pts[i], axis), "owner": owner})
	return groups.size() - 1


## Bordsteinkette rückwärts (vom Ankunftsarm zum vorigen Arm), ohne ihren letzten Punkt. Eine Gruppe je Kette.
static func _append_chain(lp: Dictionary, chain: PackedVector2Array, w_from: float, w_to: float, j: Dictionary,
		chain_index: int, groups: Array) -> void:
	var n := chain.size()
	if n < 2:
		return
	var rev := _reversed(chain)
	var total := RoadGeometry._length(rev)
	var pos: Vector2 = j["pos"]
	var axis := rev[n - 1] - rev[0]
	if int(j["kind"]) == RoadGeometry.END:
		var arm: Dictionary = (j["arms"] as Array)[0]
		axis = arm["dir"]
	elif axis.length() < 0.5:
		axis = Vector2.RIGHT
	# arm_strokes/arm_road: Laternen der Ecke (RoadGeometry.place_walk_lamps) – nicht Teil des Flächenschlüssels
	var arms: Array = j["arms"]
	var arm_i: Dictionary = arms[chain_index % arms.size()]
	var arm_j: Dictionary = arms[(chain_index + 1) % arms.size()]
	groups.append({"mode": LOCAL, "kind": CORNER, "frame": _local_frame(pos, axis), "owner": str(j.get("node", "")),
		"arm_strokes": PackedInt32Array([int(arm_i["stroke"]), int(arm_j["stroke"])]), "arm_road": str(arm_i["road"])})
	var g := groups.size() - 1
	var acc := 0.0
	var out_pts: PackedVector2Array = lp["pts"]
	for i in n - 1:
		var seg := rev[i].distance_to(rev[i + 1])
		var wa := lerpf(w_from, w_to, acc / maxf(total, 1e-6))
		var wb := lerpf(w_from, w_to, (acc + seg) / maxf(total, 1e-6))
		acc += seg
		out_pts.append(rev[i])
		_push_seg(lp, g, wa, wb, 0.0, 0.0)
	lp["pts"] = out_pts


## Welt -> lokales Raster: Ursprung o, x-Achse entlang axis
static func _local_frame(o: Vector2, axis: Vector2) -> Transform2D:
	var bx := axis.normalized() if axis.length_squared() > 1e-8 else Vector2.RIGHT
	var by := Vector2(-bx.y, bx.x)
	return Transform2D(Vector2(bx.x, by.x), Vector2(bx.y, by.y), Vector2(-o.dot(bx), -o.dot(by)))


## Zusammenhängende Netzteile (Striche über gemeinsame Knoten) – Nummer = kleinste Strich-id
static func _components(geo) -> Dictionary:
	var parent := {}
	for s: Dictionary in geo.strokes:
		parent[int(s["id"])] = int(s["id"])
	for j: Dictionary in geo.junctions.values():
		var arms: Array = j["arms"]
		for i in range(1, arms.size()):
			var a := _find(parent, int((arms[0] as Dictionary)["stroke"]))
			var b := _find(parent, int((arms[i] as Dictionary)["stroke"]))
			if a != b:
				parent[maxi(a, b)] = mini(a, b)
	var out := {}
	for id: int in parent:
		out[id] = _find(parent, id)
	return out


static func _find(parent: Dictionary, x: int) -> int:
	while int(parent[x]) != x:
		parent[x] = parent[parent[x]]
		x = int(parent[x])
	return x


## Punkt sicher in der Fläche: 0,5 m neben der Mitte des ersten Bordsteinsegments (auf dem Gehweg)
static func _key_point(L: PackedVector2Array) -> Vector2:
	var best := 0
	var best_len := 0.0
	for i in mini(L.size(), 64):
		var l := L[i].distance_to(L[(i + 1) % L.size()])
		if l > best_len:
			best_len = l
			best = i
	var a := L[best]
	var b := L[(best + 1) % L.size()]
	var t := (b - a).normalized()
	return (a + b) * 0.5 + Vector2(-t.y, t.x) * 0.5


# ==============================================================================
#  REISSVERSCHLUSS: Band zwischen Bordsteinschleife und S
# ==============================================================================

## S hat dieselbe Orientierung wie die Schleife. Hängt die Stücke an pieces; liefert {ok, s_ins} (S mit allen
## eingefügten Punkten, in S-Reihenfolge – das Innere teilt genau diese Punkte).
static func _zipper(lp: Dictionary, S: PackedVector2Array, groups: Array, pieces: Array) -> Dictionary:
	var L: PackedVector2Array = lp["pts"]
	var grp: PackedInt32Array = lp["grp"]
	var wa: PackedFloat32Array = lp["wa"]
	var wb: PackedFloat32Array = lp["wb"]
	var sa: PackedFloat32Array = lp["sa"]
	var sb: PackedFloat32Array = lp["sb"]
	var n := L.size()
	var m := S.size()
	var fail := {"ok": false}
	if n < 3 or m < 3 or grp.size() != n:
		return fail
	var scum := PackedFloat64Array()
	scum.resize(m + 1)
	for j in m:
		scum[j + 1] = scum[j] + S[j].distance_to(S[(j + 1) % m])
	var per := scum[m]
	if per < 0.1:
		return fail
	# 1. Projektion jeder Bordsteinecke auf S (Fenster ab der vorigen, sonst global)
	var t := PackedFloat64Array()
	t.resize(n)
	var j_prev := -1
	for i in n:
		var best := INF
		var best_t := 0.0
		var best_j := 0
		var reach := maxf(wa[i], wb[(i - 1 + n) % n]) * 1.6 + 1.0
		if j_prev >= 0:
			for dj in range(-2, PROJ_WINDOW + 1):
				var jj := posmod(j_prev + dj, m)
				var q := Geometry2D.get_closest_point_to_segment(L[i], S[jj], S[(jj + 1) % m])
				var d := q.distance_squared_to(L[i])
				if d < best:
					best = d
					best_j = jj
					best_t = scum[jj] + S[jj].distance_to(q)
		if j_prev < 0 or sqrt(best) > reach:
			for jj in m:
				var q := Geometry2D.get_closest_point_to_segment(L[i], S[jj], S[(jj + 1) % m])
				var d := q.distance_squared_to(L[i])
				if d < best:
					best = d
					best_j = jj
					best_t = scum[jj] + S[jj].distance_to(q)
		t[i] = best_t
		j_prev = best_j
	# 2. Abwickeln: nie rückwärts, genau eine Runde
	var pos := PackedFloat64Array()
	pos.resize(n + 1)
	pos[0] = t[0]
	for i in range(1, n):
		var cand := t[i] + per * roundf((pos[i - 1] - t[i]) / per)
		pos[i] = maxf(cand, pos[i - 1])
	pos[n] = pos[0] + per
	if pos[n - 1] > pos[n] + 1e-6:
		return fail
	var sp := PackedVector2Array()
	sp.resize(n + 1)
	for i in n:
		sp[i] = _s_at(S, scum, per, pos[i])
	sp[n] = sp[0]
	# 3. Stücke je Gruppe
	var s_ins := PackedVector2Array()
	var region_s: Array = []   # je Region: eigene S-Punkte (absteigend)
	for i in n:
		var own := _own_between(S, scum, per, pos[i], pos[i + 1])
		region_s.append(own)
		if s_ins.is_empty() or s_ins[s_ins.size() - 1].distance_to(sp[i]) > SNAP:
			s_ins.append(sp[i])
		for k in own.size():
			if s_ins[s_ins.size() - 1].distance_to(own[k]) > SNAP:
				s_ins.append(own[k])
		# Fläche der Region prüfen (verdrehte Projektion = Abbruch)
		var reg := _region(L[i], L[(i + 1) % n], sp[i + 1], own, sp[i])
		if RoadGeometry.signed_area(reg) < -1e-4:
			return fail
	if s_ins.size() > 1 and s_ins[0].distance_to(s_ins[s_ins.size() - 1]) <= SNAP:
		s_ins.remove_at(s_ins.size() - 1)
	var i0 := 0
	while i0 < n:
		var g := grp[i0]
		var i1 := i0
		while i1 + 1 < n and grp[i1 + 1] == g:
			i1 += 1
		var info: Dictionary = groups[g]
		if int(info["mode"]) == LOCAL:
			_emit_strip(L, sp, region_s, i0, i1, info, pieces)
		else:
			_emit_curb(L, sp, region_s, i0, i1, info, wa, wb, sa, sb, pieces)
		i0 = i1 + 1
	return {"ok": true, "s_ins": s_ins}


static func _s_at(S: PackedVector2Array, scum: PackedFloat64Array, per: float, x: float) -> Vector2:
	var m := S.size()
	var y := fposmod(x, per)
	var j := clampi(scum.bsearch(y, true) - 1, 0, m - 1)
	if absf(scum[j] - y) < SNAP:
		return S[j]
	if absf(scum[j + 1] - y) < SNAP:
		return S[(j + 1) % m]
	var seg := scum[j + 1] - scum[j]
	return S[j].lerp(S[(j + 1) % m], clampf((y - scum[j]) / maxf(seg, 1e-12), 0.0, 1.0))


## Eigene Ecken von S mit Parameter echt zwischen a und b (aufsteigend)
static func _own_between(S: PackedVector2Array, scum: PackedFloat64Array, per: float, a: float, b: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	if b - a < 1e-6:
		return out
	var m := S.size()
	var lap := floorf(a / per)
	var base := lap * per
	var j := clampi(scum.bsearch(a - base + 1e-6, false), 0, m)
	var guard := 0
	while guard < m + 2:
		guard += 1
		if j >= m:
			j = 0
			base += per
		var x := base + scum[j]
		if x >= b - SNAP:
			break
		if x > a + SNAP:
			out.append(S[j])
		j += 1
	return out


## Region zwischen Bordsteinsegment (la -> lb) und S (von sb zurück über own absteigend nach sa)
static func _region(la: Vector2, lb: Vector2, sb_pt: Vector2, own: PackedVector2Array, sa_pt: Vector2) -> PackedVector2Array:
	var reg := PackedVector2Array([la, lb])
	_push_unique(reg, sb_pt)
	for k in range(own.size() - 1, -1, -1):
		_push_unique(reg, own[k])
	_push_unique(reg, sa_pt)
	if reg.size() > 2 and reg[reg.size() - 1].distance_to(reg[0]) <= SNAP:
		reg.remove_at(reg.size() - 1)
	return reg


static func _push_unique(poly: PackedVector2Array, p: Vector2) -> void:
	if poly.is_empty() or poly[poly.size() - 1].distance_to(p) > SNAP:
		poly.append(p)


## LOCAL: alle Regionen der Gruppe als EIN Streifen (Bordstein vorwärts, S rückwärts)
static func _emit_strip(L: PackedVector2Array, sp: PackedVector2Array, region_s: Array, i0: int, i1: int,
		info: Dictionary, pieces: Array) -> void:
	var n := L.size()
	var poly := PackedVector2Array()
	for i in range(i0, i1 + 2):
		_push_unique(poly, L[i % n])
	for i in range(i1, i0 - 1, -1):
		_push_unique(poly, sp[i + 1])
		var own: PackedVector2Array = region_s[i]
		for k in range(own.size() - 1, -1, -1):
			_push_unique(poly, own[k])
	_push_unique(poly, sp[i0])
	if poly.size() > 2 and poly[poly.size() - 1].distance_to(poly[0]) <= SNAP:
		poly.remove_at(poly.size() - 1)
	if poly.size() < 3 or RoadGeometry.signed_area(poly) <= 1e-6:
		return
	pieces.append(_piece(poly, int(info["kind"]), LOCAL, info["frame"], str(info["owner"])))


## CURB: gerade Läufe als ein Stück (ein affiner Rahmen ist dort exakt), sonst Dreiecke mit eigenem Rahmen
static func _emit_curb(L: PackedVector2Array, sp: PackedVector2Array, region_s: Array, i0: int, i1: int,
		info: Dictionary, wa: PackedFloat32Array, wb: PackedFloat32Array, sa: PackedFloat32Array,
		sb: PackedFloat32Array, pieces: Array) -> void:
	var n := L.size()
	var owner := str(info["owner"])
	var cur_l := PackedVector2Array()
	var cur_s := PackedVector2Array()     # S-Seite, neueste zuerst
	var cur_uv_l := PackedVector2Array()
	var cur_uv_s := PackedVector2Array()
	var frame := Transform2D.IDENTITY
	for i in range(i0, i1 + 1):
		var la := L[i]
		var lb := L[(i + 1) % n]
		var ua := Vector2(0.0, sa[i])
		var ub := Vector2(0.0, sb[i])
		var own: PackedVector2Array = region_s[i]
		var usa := Vector2(wa[i], sa[i])
		var usb := Vector2(wb[i], sb[i])
		var clean := own.is_empty() and sp[i].distance_to(sp[i + 1]) > SNAP
		if clean and not cur_l.is_empty() and cur_l[cur_l.size() - 1].distance_to(la) < SNAP:
			if (frame * lb).distance_to(ub) < AFFINE_EPS and (frame * sp[i + 1]).distance_to(usb) < AFFINE_EPS:
				cur_l.append(lb)
				cur_uv_l.append(ub)
				cur_s.insert(0, sp[i + 1])
				cur_uv_s.insert(0, usb)
				continue
		_flush_curb(cur_l, cur_s, cur_uv_l, cur_uv_s, frame, owner, pieces)
		cur_l = PackedVector2Array()
		cur_s = PackedVector2Array()
		cur_uv_l = PackedVector2Array()
		cur_uv_s = PackedVector2Array()
		if clean:
			var f := _affine(la, lb, sp[i], ua, ub, usa)
			if (f * sp[i + 1]).distance_to(usb) < AFFINE_EPS:
				frame = f
				cur_l = PackedVector2Array([la, lb])
				cur_uv_l = PackedVector2Array([ua, ub])
				cur_s = PackedVector2Array([sp[i + 1], sp[i]])
				cur_uv_s = PackedVector2Array([usb, usa])
				continue
		# gekrümmt oder mit eigenen S-Ecken: Fächer aus Dreiecken ab la
		var chain := PackedVector2Array([sp[i + 1]])
		var chain_uv := PackedVector2Array([usb])
		var span := maxf(sp[i].distance_to(sp[i + 1]), 1e-6)
		for k in range(own.size() - 1, -1, -1):
			chain.append(own[k])
			var f2 := clampf(own[k].distance_to(sp[i]) / span, 0.0, 1.0)
			chain_uv.append(usa.lerp(usb, f2))
		if sp[i].distance_to(chain[chain.size() - 1]) > SNAP:
			chain.append(sp[i])
			chain_uv.append(usa)
		_tri(la, lb, chain[0], ua, ub, chain_uv[0], owner, pieces)
		for k in chain.size() - 1:
			_tri(la, chain[k], chain[k + 1], ua, chain_uv[k], chain_uv[k + 1], owner, pieces)
	_flush_curb(cur_l, cur_s, cur_uv_l, cur_uv_s, frame, owner, pieces)


static func _flush_curb(cur_l: PackedVector2Array, cur_s: PackedVector2Array, uv_l: PackedVector2Array,
		uv_s: PackedVector2Array, frame: Transform2D, owner: String, pieces: Array) -> void:
	if cur_l.size() < 2:
		return
	var poly := cur_l.duplicate()
	poly.append_array(cur_s)
	var uv := uv_l.duplicate()
	uv.append_array(uv_s)
	if RoadGeometry.signed_area(poly) <= 1e-6:
		return
	var piece := _piece(poly, BAND, CURB, frame, owner)
	piece["uv"] = uv
	pieces.append(piece)


static func _tri(a: Vector2, b: Vector2, c: Vector2, ua: Vector2, ub: Vector2, uc: Vector2, owner: String,
		pieces: Array) -> void:
	if (b - a).cross(c - a) <= 1e-5 or a.distance_to(b) < SNAP or b.distance_to(c) < SNAP or c.distance_to(a) < SNAP:
		return
	var piece := _piece(PackedVector2Array([a, b, c]), BAND, CURB, _affine(a, b, c, ua, ub, uc), owner)
	piece["uv"] = PackedVector2Array([ua, ub, uc])
	pieces.append(piece)


## Affine Abbildung p0->u0, p1->u1, p2->u2 (Welt -> UV)
static func _affine(p0: Vector2, p1: Vector2, p2: Vector2, u0: Vector2, u1: Vector2, u2: Vector2) -> Transform2D:
	var e1 := p1 - p0
	var e2 := p2 - p0
	if absf(e1.cross(e2)) < 1e-9:
		return Transform2D(Vector2.RIGHT, Vector2.DOWN, Vector2.ZERO)
	var e := Transform2D(e1, e2, Vector2.ZERO)
	var f := Transform2D(u1 - u0, u2 - u0, Vector2.ZERO)
	var m := f * e.affine_inverse()
	m.origin = u0 - m.basis_xform(p0)
	return m


## Rückfall für ein äußeres Band ohne sauberen Reißverschluss: Ring = Kontur minus Netz, in lochfreie Stücke geteilt
static func _ring_fallback(o: PackedVector2Array, inner_pos: PackedVector2Array, owner: String) -> Array:
	var out: Array = []
	for poly: PackedVector2Array in _subtract_all([o], [inner_pos]):
		out.append(_piece(poly, BAND, WORLD, Transform2D.IDENTITY, owner))
	return out


# ==============================================================================
#  HÄUSER AUF OFFENEM BODEN
# ==============================================================================

## Stücke aller Häuser in id-Reihenfolge an paving/union/back hängen. old_parts (update_houses): Stücke des vorigen
## Stands je Haus – unveränderte Häuser, die kein geändertes in Reichweite haben, übernehmen sie unverändert.
## Liefert id -> {key, reach, paving, union, back, placed}.
static func _all_house_pieces(geo, faces: Array, outlines: Dictionary, interiors: Dictionary, model, paving: Array,
		union: Array, back: Array, old_parts: Dictionary) -> Dictionary:
	var parts := {}
	var houses: Variant = RoadGeometry._mget(model, "houses", {})
	if not (houses is Dictionary):
		return parts
	var ids: Array = RoadGeometry._sorted_keys(houses)
	var keys := {}
	var reach := {}
	# Reichweiten geänderter, neuer und verschwundener Häuser (alt UND neu): Wer damit überlappt, rechnet neu – seine
	# Vorplätze wurden gegen deren Stücke beschnitten bzw. beschneiden sie
	var changed: Array[Rect2] = []
	for hid: Variant in ids:
		var h: Variant = houses[hid]
		if not (h is Dictionary):
			continue
		var id := str(hid)
		var hr := RoadGeometry.house_rect(h)
		keys[id] = [hr["rect"], hr["door"], hr["door_dir"], hr["facade"]]
		reach[id] = (hr["rect"] as Rect2).grow(HOUSE_REACH)
		var old: Dictionary = old_parts.get(id, {})
		if old.is_empty() or old["key"] != keys[id]:
			changed.append(reach[id])
			if not old.is_empty():
				changed.append(old["reach"])
	for id: Variant in old_parts:
		if not keys.has(str(id)):
			changed.append((old_parts[id] as Dictionary)["reach"])
	var placed: Array = []
	for hid: Variant in ids:
		var id := str(hid)
		if not keys.has(id):
			continue
		var part: Dictionary = old_parts.get(id, {})
		if part.is_empty() or part["key"] != keys[id] or _touches_any(reach[id], changed):
			part = {"key": keys[id], "reach": reach[id], "paving": [], "union": [], "back": [], "placed": []}
			_house_pieces(geo, faces, outlines, interiors, id, houses[hid], placed, part)
		paving.append_array(part["paving"])
		union.append_array(part["union"])
		back.append_array(part["back"])
		placed.append_array(part["placed"])
		parts[id] = part
	return parts


static func _touches_any(r: Rect2, list: Array[Rect2]) -> bool:
	for other in list:
		if other.intersects(r):
			return true
	return false


## Dieselben Stücke (Umriss und Art)? Dann ändert sich am Boden nichts, auch wenn neu gerechnet wurde.
static func _same_pieces(a: Dictionary, b: Dictionary) -> bool:
	var pa: Array = a.get("paving", [])
	var pb: Array = b.get("paving", [])
	if pa.size() != pb.size():
		return false
	for i in pa.size():
		if int(pa[i]["kind"]) != int(pb[i]["kind"]) or pa[i]["poly"] != pb[i]["poly"]:
			return false
	return true


## Hausfläche und Vorplatz EINES Hauses in out_part (paving, union, back, placed). placed: Stücke früherer Häuser (nur
## gelesen – gegen sie wird beschnitten).
static func _house_pieces(geo, faces: Array, outlines: Dictionary, interiors: Dictionary, hid: String, h: Dictionary,
		placed: Array, out_part: Dictionary) -> void:
	var paving: Array = out_part["paving"]
	var union: Array = out_part["union"]
	var back: Array = out_part["back"]
	var own_placed: Array = out_part["placed"]
	var hr := RoadGeometry.house_rect(h)
	var rect: Rect2 = hr["rect"]
	var center: Vector2 = hr["center"]
	var fi := face_at(faces, center)
	if fi >= 0 and (str(faces[fi]["fill"]) == "paved" or bool(faces[fi]["plaza"])):
		return   # steht auf dem Inneren eines gepflasterten Blocks
	var pad_rect := rect.grow(PAD_MARGIN)
	var shapes: Array = [[_rect_poly(pad_rect), PAD]]
	# Vorplatz: von der Hausfront bis über die Gehweg-Hinterkante (danach beschnitten)
	var n: Vector2 = hr["door_dir"]
	var door: Vector2 = hr["door"]
	var hit: Dictionary = geo.stroke_at(door, APRON_REACH) if geo is Object else {}
	if not hit.is_empty():
		var to_road: Vector2 = (hit["point"] as Vector2) - door
		if to_road.dot(n) > 0.3 * to_road.length():
			var s: Dictionary = geo.strokes[int(hit["stroke"])]
			var reach := to_road.length() + float(s["hw"])
			var side := Vector2(-n.y, n.x)
			var half := (rect.size.x if absf(n.y) > 0.5 else rect.size.y) * 0.5 + PAD_MARGIN
			var front: Vector2 = (hr["facade"] as Vector2) + n * PAD_MARGIN
			var apron := PackedVector2Array([front - side * half, front + side * half,
				front + side * half + n * reach, front - side * half + n * reach])
			if RoadGeometry.signed_area(apron) < 0.0:
				apron.reverse()
			shapes.append([apron, APRON])
	# Außen: gegen die Konturen der Netzteile (Fahrbahn + Band + Blöcke). In einem ungepflasterten Block begrenzt
	# dessen Inneres S (unten) – die Kontur des eigenen Netzteils enthält den Block selbst und würde alles löschen.
	var clip_with: Array = []
	var in_block := fi >= 0 and interiors.has(fi)
	if not in_block:
		for c: int in outlines:
			var o: PackedVector2Array = outlines[c]
			if RoadGeometry._bbox(o).intersects(pad_rect.grow(APRON_REACH + 10.0)):
				clip_with.append(o)
	for pl: Array in placed:
		if (pl[1] as Rect2).intersects(pad_rect.grow(APRON_REACH + 10.0)):
			clip_with.append(pl[0])
	for sh: Array in shapes:
		var polys: Array = [sh[0]]
		if in_block:
			# ungepflasterter Block: nur innerhalb seines Inneren S
			var inside: Array = []
			for poly: PackedVector2Array in polys:
				for part: PackedVector2Array in Geometry2D.intersect_polygons(poly, interiors[fi]):
					if RoadGeometry.signed_area(part) > 1e-4:
						inside.append(part)
			polys = inside
		polys = _subtract_all(polys, clip_with)
		for poly: PackedVector2Array in polys:
			if RoadGeometry.signed_area(poly) < 0.05:
				continue
			var piece := _piece(poly, int(sh[1]), WORLD, Transform2D.IDENTITY, hid)
			piece["face"] = fi
			paving.append(piece)
			union.append(poly)
			own_placed.append([poly, RoadGeometry._bbox(poly)])
			# Hinterkante: nur, wo das Stück an offenen Boden grenzt (nicht am Band)
			var loop := _closed(poly)
			var free_parts: Array = [loop]
			if in_block:
				free_parts = Geometry2D.intersect_polyline_with_polygon(loop, _grown(interiors[fi], -0.02))
			for o: PackedVector2Array in clip_with:
				var next: Array = []
				for part: PackedVector2Array in free_parts:
					for cut: PackedVector2Array in Geometry2D.clip_polyline_with_polygon(part, _grown(o, 0.02)):
						if cut.size() >= 2:
							next.append(cut)
				free_parts = next
			for part: PackedVector2Array in free_parts:
				back.append(part)


static func _rect_poly(r: Rect2) -> PackedVector2Array:
	return PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])


static func _grown(poly: PackedVector2Array, d: float) -> PackedVector2Array:
	var got := Geometry2D.offset_polygon(poly, d, Geometry2D.JOIN_MITER)
	return got[0] if got.size() == 1 else poly


# ==============================================================================
#  VERSATZ, BESCHNITT, LÖCHER
# ==============================================================================

## Versatz einer CCW-Schleife um die Gehwegbreite (je Segment w[i]): nach innen (Block) oder außen (Netzkontur).
## Gleiche Breite überall: ein Clipper-Aufruf. Breitere Läufe: Streifen dazu (außen) bzw. abziehen (innen).
static func _offset_var(poly: PackedVector2Array, w: PackedFloat32Array, outward: bool) -> Array:
	var wmin := INF
	var wmax := 0.0
	for x in w:
		wmin = minf(wmin, x)
		wmax = maxf(wmax, x)
	if w.is_empty():
		return []
	var got: Array = Geometry2D.offset_polygon(poly, wmin if outward else -wmin, Geometry2D.JOIN_MITER)
	if wmax - wmin < 0.01:
		return got
	var n := poly.size()
	var i := 0
	while i < n:
		if w[i] <= wmin + 0.01:
			i += 1
			continue
		var run := PackedVector2Array([poly[i]])
		var width := w[i]
		while i < n and absf(w[i] - width) < 0.01:
			run.append(poly[(i + 1) % n])
			i += 1
		# NUR AUSSENKONTUREN WEITERREICHEN (Fix 2026-10-27, ungleiche Gehwege links/rechts froren den Aufbau ein):
		# merge/clip liefern bei einer umschlossenen Lücke zusätzlich ein Loch (signed_area < 0). Blieb es in got,
		# verschmolz jeder weitere Streifen mit Kontur UND Loch – der Streifen kam doppelt zurück, got wuchs je Lauf
		# (1685 Ecken: > 60 000 Teile, Aufwand quadratisch). Löcher verwirft der Schluss ohnehin; außen wird der Streifen
		# deshalb mit allen Konturen, die er berührt, zu EINER vereinigt. Mit einer Kontur (gleiche Breiten) wie bisher.
		for strip: PackedVector2Array in Geometry2D.offset_polyline(run, width, Geometry2D.JOIN_MITER, Geometry2D.END_BUTT):
			var next: Array = []
			if outward:
				var acc := strip
				for part: PackedVector2Array in got:
					var outer: Array = []
					for m: PackedVector2Array in Geometry2D.merge_polygons(part, acc):
						if RoadGeometry.signed_area(m) > 0.0:
							outer.append(m)
					if outer.size() == 1:
						acc = outer[0]
					else:
						next.append(part)
				next.append(acc)
			else:
				for part: PackedVector2Array in got:
					for m: PackedVector2Array in Geometry2D.clip_polygons(part, strip):
						if RoadGeometry.signed_area(m) > 0.0:
							next.append(m)
			got = next
	var clean: Array = []
	for part: PackedVector2Array in got:
		if RoadGeometry.signed_area(part) > 0.0:
			clean.append(part)
	return clean


## Gehwegbreite je Segment für die umgedrehte Schleife
static func _reversed_segment_walk(w: PackedFloat32Array) -> PackedFloat32Array:
	var n := w.size()
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		# Segment i der umgedrehten Schleife = Segment n-2-i der alten (zyklisch)
		out[i] = w[posmod(n - 2 - i, n)]
	return out


static func _largest(polys: Array) -> PackedVector2Array:
	var best := PackedVector2Array()
	var best_a := -INF
	for p: PackedVector2Array in polys:
		var a := RoadGeometry.signed_area(p)
		if a > best_a:
			best_a = a
			best = p
	return best


## Stücke gegen Polygone beschneiden (Rahmen/UV-Modus bleiben – der Rahmen gilt für jeden Punkt des Stücks)
static func _clip_pieces(pieces: Array, cutters: Array) -> Array:
	var out: Array = []
	for piece: Dictionary in pieces:
		var box := RoadGeometry._bbox(piece["poly"])
		var hits: Array = []
		for c: PackedVector2Array in cutters:
			if RoadGeometry._bbox(c).intersects(box):
				hits.append(c)
		if hits.is_empty():
			out.append(piece)
			continue
		var src: PackedVector2Array = piece["poly"]
		var parts := _subtract_all([src], hits)
		if parts.size() == 1 and parts[0] == src:
			out.append(piece)   # kein echter Überlapp: Stück samt exakten UV unverändert
			continue
		for poly: PackedVector2Array in parts:
			if RoadGeometry.signed_area(poly) < 1e-4:
				continue
			var p2 := _piece(poly, int(piece["kind"]), int(piece["uv_mode"]), piece["frame"], str(piece["owner"]))
			p2["clipped"] = true
			out.append(p2)
	return out


## polys minus cutters, Ergebnis lochfrei (Löcher werden durch senkrechte Schnitte aufgelöst). Beschnittene Stücke
## bekommen die Ecken ihres Ausgangspolygons zurück, die auf ihren Kanten liegen (_restore).
static func _subtract_all(polys: Array, cutters: Array) -> Array:
	var current: Array = []
	var source := PackedVector2Array()
	for p: PackedVector2Array in polys:
		current.append(p)
		source.append_array(p)
	for c: PackedVector2Array in cutters:
		var cb := RoadGeometry._bbox(c)
		var next: Array = []
		for p: PackedVector2Array in current:
			if not RoadGeometry._bbox(p).intersects(cb) or Geometry2D.intersect_polygons(p, c).is_empty():
				next.append(p)
				continue
			next.append_array(_hole_free(Geometry2D.clip_polygons(p, c), 0))
		current = next
	var out: Array = []
	for p: PackedVector2Array in current:
		if RoadGeometry.signed_area(p) > 1e-6:
			out.append(p if polys.has(p) else _restore(p, source))
	return out


## Clipper lässt Punkte auf geraden Kanten fallen. Die Ecken des Ausgangspolygons, die auf einer Kante des Ergebnisses
## liegen, kommen wieder hinein – sonst entstünden T-Stöße mit den Nachbarstücken (Fahrbahnband, Band, Inneres).
static func _restore(poly: PackedVector2Array, src: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := poly.size()
	for i in n:
		var a := poly[i]
		var b := poly[(i + 1) % n]
		out.append(a)
		var ab := b - a
		var len2 := ab.length_squared()
		if len2 < 1e-10:
			continue
		var inv := 1.0 / sqrt(len2)
		var ins: Array = []
		for q in src:
			var t := (q - a).dot(ab) / len2
			if t <= 1e-6 or t >= 1.0 - 1e-6:
				continue
			if absf((q - a).cross(ab)) * inv > 1e-4:
				continue
			ins.append([t, q])
		if ins.is_empty():
			continue
		ins.sort_custom(func(x: Array, y: Array) -> bool: return float(x[0]) < float(y[0]))
		for e: Array in ins:
			var q: Vector2 = e[1]
			if out[out.size() - 1].distance_to(q) > SNAP and q.distance_to(b) > SNAP:
				out.append(q)
	return out


## Clipper-Ergebnis (Außen CCW, Löcher CW) in lochfreie Stücke: jedes Außenpolygon mit Loch wird an der Lochmitte
## senkrecht geteilt, beide Hälften einzeln beschnitten.
static func _hole_free(result: Array, depth: int) -> Array:
	var outers: Array = []
	var holes: Array = []
	for p: PackedVector2Array in result:
		if RoadGeometry.signed_area(p) >= 0.0:
			outers.append(p)
		else:
			holes.append(p)
	if holes.is_empty():
		return outers
	if depth > HOLE_CUT_DEPTH:
		return outers
	var out: Array = []
	for o: PackedVector2Array in outers:
		var mine: Array = []
		for h: PackedVector2Array in holes:
			if Geometry2D.is_point_in_polygon(h[0], o):
				mine.append(h)
		if mine.is_empty():
			out.append(o)
			continue
		var hb := RoadGeometry._bbox(mine[0])
		var cx := hb.get_center().x
		var ob := RoadGeometry._bbox(o).grow(1.0)
		var left := PackedVector2Array([ob.position, Vector2(cx, ob.position.y), Vector2(cx, ob.end.y), Vector2(ob.position.x, ob.end.y)])
		var right := PackedVector2Array([Vector2(cx, ob.position.y), Vector2(ob.end.x, ob.position.y), ob.end, Vector2(cx, ob.end.y)])
		for half: PackedVector2Array in [left, right]:
			var parts: Array = []
			for piece: PackedVector2Array in Geometry2D.intersect_polygons(o, half):
				parts.append(piece)
			for h: PackedVector2Array in mine:
				var next: Array = []
				for piece: PackedVector2Array in parts:
					var hp := _reversed(h)   # Loch als CCW-Polygon abziehen
					next.append_array(_hole_free(Geometry2D.clip_polygons(piece, hp), depth + 1))
				parts = next
			out.append_array(parts)
	return out


# ==============================================================================
#  HILFEN
# ==============================================================================

static func _piece(poly: PackedVector2Array, kind: int, mode: int, frame: Transform2D, owner: String) -> Dictionary:
	var uv := PackedVector2Array()
	uv.resize(poly.size())
	for i in poly.size():
		uv[i] = frame * poly[i] if mode != WORLD else poly[i]
	var c := Vector2.ZERO
	for p in poly:
		c += p
	c /= maxf(float(poly.size()), 1.0)
	return {"poly": poly, "kind": kind, "uv_mode": mode, "frame": frame if mode != WORLD else Transform2D.IDENTITY,
		"tint_key": Districts.at_position(Vector3(c.x, 0.0, c.y)), "owner": owner, "uv": uv, "face": -1}


static func _closed(poly: PackedVector2Array) -> PackedVector2Array:
	var out := poly.duplicate()
	if not out.is_empty():
		out.append(out[0])
	return out


static func _reversed(poly: PackedVector2Array) -> PackedVector2Array:
	var out := poly.duplicate()
	out.reverse()
	return out
