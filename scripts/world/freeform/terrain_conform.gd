extends RefCounted
## terrain_conform.gd – FREIE KARTE, GELÄNDE AN STRASSEN UND HÄUSER ANGLEICHEN. Arbeitet auf einer KOPIE der rohen
## Höhen (Terrain-Raster, 6 m, 167 x 167 Punkte); die rohe Karte aus der Mission bleibt unberührt, damit jede Änderung
## im Editor wieder vom Original ausgeht.
##   STRASSEN    Längsprofil je Strich: Stützstellen alle 3 m, über 24 m geglättet, Steigung auf 12 % begrenzt. Quer
##               eben: jeder Rasterpunkt im Kern (halbe Breite + Gehweg + 2 m) bekommt die Profilhöhe der nächsten
##               Stützstelle, dahinter 12 m weicher Übergang ins Gelände.
##   KREUZUNGEN  exakt eben: Scheibe Radius + Gehweg auf einer Höhe; die Arme bleiben bis Mündung + Zebrastreifen auf
##               dieser Höhe, erst dahinter beginnt die Rampe.
##   HÄUSER      Flächen aus dem MODELL (pads_of – kein Bauschritt muss sie vorher kennen): Grundriss + 3 m Rand + eine
##               Rasterzelle eben auf "Gehweg an der Tür − 0,1". Überlappen sich die Rasterbereiche zweier Häuser, bilden
##               sie eine Terrasse (gleiche Gruppe, je eigene Höhe – am Hang sieht man die Stufe).
## Vorrang je Rasterpunkt: Kreuzungsscheibe > Straßenkern > Hausfläche > weiche Übergänge (größtes Gewicht).
##
## height_tri: Höhe auf der DREIECKSFLÄCHE mit derselben Diagonale wie terrain_builder (Viereck (ix, iz) geteilt von
## (ix+1, iz) nach (ix, iz+1)). Netze, Kollider und GroundIndex.ground_at benutzen sie – Netz = Kollider = Abfrage.

const Terrain = preload("res://scripts/world/terrain.gd")
const Config = preload("res://scripts/config.gd")
const RoadGeometry = preload("res://scripts/world/freeform/road_geometry.gd")

const PROFILE_STEP := 3.0
const SMOOTH_RADIUS := 12.0          # 24-m-Fenster
const MAX_GRADE := 0.12
const CORE_EXTRA := 2.0              # Straßenkern: halbe Breite + Gehweg + 2 m exakt auf dem Profil
const BLEND := 12.0                  # weicher Übergang dahinter
const PLATEAU_BLEND := 6.0           # Kreuzungsscheibe: weicher Rand
const PAD_APRON := 3.0               # Hausfläche = Grundriss + 3 m (dazu eine Rasterzelle über die berührten Zellen)
const DOOR_REACH := 25.0             # Gehweghöhe an der Tür von einer Straße bis zu dieser Entfernung
const CROSS_KEEP := 4.5              # Arm bleibt bis Mündung + 4,5 m auf Scheibenhöhe (Zebrastreifen 1..4 m)

const PRIO_BLEND := 0
const PRIO_PAD := 1
const PRIO_ROAD := 2
const PRIO_PLATEAU := 3


## Hausflächen aus dem Modell: [{id, poly (Grundriss + 3 m, CCW), top (Gehweg-Oberkante an der Tür = Unterkante des
## Hauses), terrace (Gruppe, −1 = allein), rect: Rect2 (Grundriss + 3 m), cells: Rect2i (berührte Rasterpunkte),
## facade: Vector2}]. raw: rohe Höhen – leer = Terrain.heights, sonst flach (top = 0,1). conform() rechnet top mit den
## Straßenprofilen neu und schreibt ihn in dieselben Wörterbücher zurück.
static func pads_of(model, geo, raw := PackedFloat32Array()) -> Array:
	var out: Array = []
	var src := raw
	if src.size() != Terrain.SIZE * Terrain.SIZE and Terrain.active and Terrain.heights.size() == Terrain.SIZE * Terrain.SIZE:
		src = Terrain.heights
	var prof := profiles(src, geo) if src.size() == Terrain.SIZE * Terrain.SIZE else {}
	var houses: Variant = RoadGeometry._mget(model, "houses", {})
	if not (houses is Dictionary):
		return out
	for id: Variant in RoadGeometry._sorted_keys(houses):
		var h: Variant = houses[id]
		if not (h is Dictionary):
			continue
		var hr := RoadGeometry.house_rect(h)
		var r: Rect2 = (hr["rect"] as Rect2).grow(PAD_APRON)
		var pad := {"id": str(id), "poly": _rect_poly(r), "top": Config.SIDEWALK_HEIGHT, "terrace": -1, "rect": r,
			"cells": _cell_range(r), "facade": hr["facade"], "house_rect": hr["rect"]}
		if not prof.is_empty():
			pad["top"] = _pad_top(src, geo, prof, pad)
		out.append(pad)
	_terraces(out)
	return out


## Arbeitskopie: rohe Höhen mit Straßenprofilen, ebenen Kreuzungen und Hausflächen
static func conform(raw: PackedFloat32Array, model, geo, pads: Array) -> PackedFloat32Array:
	var values := raw.duplicate()
	if raw.size() != Terrain.SIZE * Terrain.SIZE:
		return values
	var prof := profiles(raw, geo)
	for pad: Dictionary in pads:
		pad["top"] = _pad_top(raw, geo, prof, pad)
	_apply(values, raw, geo, prof, pads, Rect2i(0, 0, Terrain.SIZE, Terrain.SIZE))
	return values


## Nur ein Rechteck neu angleichen (Editor nach einer Straßen-, Haus- oder Geländeänderung): Rechteck um den weitesten
## Einfluss vergrößern, dort auf roh zurücksetzen und neu anwenden. values wird IN-PLACE geändert. Liefert das
## tatsächlich berührte Rechteck (Weltmeter).
static func conform_rect(values: PackedFloat32Array, raw: PackedFloat32Array, model, geo, pads: Array,
		rect: Rect2) -> Rect2:
	var n := Terrain.SIZE * Terrain.SIZE
	if values.size() != n or raw.size() != n:
		return Rect2()
	var prof := profiles(raw, geo)
	for pad: Dictionary in pads:
		pad["top"] = _pad_top(raw, geo, prof, pad)
	var grow := _max_reach(geo) + Terrain.CELL
	var r := rect.grow(grow)
	var ix0 := clampi(floori((r.position.x + Terrain.HALF_EXTENT) / Terrain.CELL), 0, Terrain.SIZE - 1)
	var iz0 := clampi(floori((r.position.y + Terrain.HALF_EXTENT) / Terrain.CELL), 0, Terrain.SIZE - 1)
	var ix1 := clampi(ceili((r.end.x + Terrain.HALF_EXTENT) / Terrain.CELL), 0, Terrain.SIZE - 1)
	var iz1 := clampi(ceili((r.end.y + Terrain.HALF_EXTENT) / Terrain.CELL), 0, Terrain.SIZE - 1)
	var irect := Rect2i(ix0, iz0, ix1 - ix0 + 1, iz1 - iz0 + 1)
	for iz in range(iz0, iz1 + 1):
		for ix in range(ix0, ix1 + 1):
			var i := iz * Terrain.SIZE + ix
			values[i] = raw[i]
	_apply(values, raw, geo, prof, pads, irect)
	return Rect2(-Terrain.HALF_EXTENT + ix0 * Terrain.CELL, -Terrain.HALF_EXTENT + iz0 * Terrain.CELL,
		(ix1 - ix0) * Terrain.CELL, (iz1 - iz0) * Terrain.CELL)


## Höhe auf der Dreiecksfläche des Rasters (Diagonale wie terrain_builder). 0 ohne passende Karte.
static func height_tri(values: PackedFloat32Array, x: float, z: float) -> float:
	var size := Terrain.SIZE
	if values.size() != size * size:
		return 0.0
	var fx := clampf((x + Terrain.HALF_EXTENT) / Terrain.CELL, 0.0, float(size - 1))
	var fz := clampf((z + Terrain.HALF_EXTENT) / Terrain.CELL, 0.0, float(size - 1))
	var ix := mini(int(fx), size - 2)
	var iz := mini(int(fz), size - 2)
	var tx := fx - float(ix)
	var tz := fz - float(iz)
	var i := iz * size + ix
	var a := values[i]
	var b := values[i + 1]
	var c := values[i + size]
	var d := values[i + size + 1]
	if tx + tz <= 1.0:
		return a + (b - a) * tx + (c - a) * tz
	return d + (c - d) * (1.0 - tx) + (b - d) * (1.0 - tz)


# ==============================================================================
#  PROFILE
# ==============================================================================

## {strokes: Array[PackedFloat32Array] (Höhe je Stützstelle), steps: PackedFloat32Array (Abstand je Strich),
##  plateaus: Knoten-id -> {h, core, pos}}
static func profiles(raw: PackedFloat32Array, geo) -> Dictionary:
	var out := {"strokes": [], "steps": PackedFloat32Array(), "plateaus": {}}
	if geo == null or raw.size() != Terrain.SIZE * Terrain.SIZE:
		return out
	var plateaus := {}
	for nid: String in geo.junctions:
		var j: Dictionary = geo.junctions[nid]
		var pos: Vector2 = j["pos"]
		var sum := Terrain.sample(raw, pos.x, pos.y)
		var count := 1
		var wmax := 0.0
		for arm: Dictionary in j["arms"]:
			var m: PackedVector2Array = arm["mouth"]
			if m.size() == 5:
				sum += Terrain.sample(raw, m[2].x, m[2].y)
				count += 1
			wmax = maxf(wmax, maxf(float(arm["walk_ccw"]), float(arm["walk_cw"])))
		plateaus[nid] = {"h": sum / float(count), "core": float(j["radius"]) + wmax, "pos": pos}
	out["plateaus"] = plateaus
	var steps := PackedFloat32Array()
	var list: Array = []
	for s: Dictionary in geo.strokes:
		var total: float = s["length"]
		var count := maxi(2, ceili(total / PROFILE_STEP) + 1)
		var step := total / float(count - 1)
		var h := PackedFloat32Array()
		h.resize(count)
		for k in count:
			var p := RoadGeometry.stroke_point(s, step * k)
			h[k] = Terrain.sample(raw, p.x, p.y)
		var closed: bool = s["closed"]
		h = _smooth(h, maxi(1, roundi(SMOOTH_RADIUS / maxf(step, 0.01))), closed)
		# feste Enden: Scheibenhöhe bis Mündung + Zebrastreifen
		var fixed := PackedByteArray()
		fixed.resize(count)
		if not closed:
			var mv: Vector2 = s["mouth_v"]
			var pa: Dictionary = plateaus.get(s["node_a"], {})
			var pb: Dictionary = plateaus.get(s["node_b"], {})
			for k in count:
				var v := step * k
				if not pa.is_empty() and v <= mv.x + CROSS_KEEP:
					h[k] = float(pa["h"])
					fixed[k] = 1
				elif not pb.is_empty() and v >= mv.y - CROSS_KEEP:
					h[k] = float(pb["h"])
					fixed[k] = 1
		_clamp_grade(h, fixed, step)
		list.append(h)
		steps.append(step)
	out["strokes"] = list
	out["steps"] = steps
	return out


## Gleitender Mittelwert über ±r Stützstellen (Präfixsummen; Ring: zyklisch)
static func _smooth(h: PackedFloat32Array, r: int, closed: bool) -> PackedFloat32Array:
	var n := h.size()
	var out := PackedFloat32Array()
	out.resize(n)
	if n < 3:
		return h.duplicate()
	if closed:
		var m := n - 1   # letzter Punkt = erster
		for k in m:
			var sum := 0.0
			for d in range(-r, r + 1):
				sum += h[posmod(k + d, m)]
			out[k] = sum / float(2 * r + 1)
		out[n - 1] = out[0]
		return out
	var pre := PackedFloat64Array()
	pre.resize(n + 1)
	for k in n:
		pre[k + 1] = pre[k] + h[k]
	for k in n:
		var a := maxi(0, k - r)
		var b := mini(n - 1, k + r)
		out[k] = (pre[b + 1] - pre[a]) / float(b - a + 1)
	return out


## Steigung höchstens MAX_GRADE: vorwärts, dann rückwärts; feste Stützstellen bleiben
static func _clamp_grade(h: PackedFloat32Array, fixed: PackedByteArray, step: float) -> void:
	var n := h.size()
	var dh := MAX_GRADE * step
	for k in range(1, n):
		if fixed[k] == 0:
			h[k] = clampf(h[k], h[k - 1] - dh, h[k - 1] + dh)
	for k in range(n - 2, -1, -1):
		if fixed[k] == 0:
			h[k] = clampf(h[k], h[k + 1] - dh, h[k + 1] + dh)


static func _profile_at(prof: Dictionary, si: int, v: float) -> float:
	var list: Array = prof["strokes"]
	if si < 0 or si >= list.size():
		return 0.0
	var h: PackedFloat32Array = list[si]
	var step: float = (prof["steps"] as PackedFloat32Array)[si]
	var f := clampf(v / maxf(step, 1e-6), 0.0, float(h.size() - 1))
	var k := mini(int(f), h.size() - 2)
	return lerpf(h[k], h[k + 1], f - float(k))


## Gehweg-Oberkante an der Tür: Straßenprofil an der nächsten Stelle (+0,1); ohne Straße in Reichweite die höchste
## rohe Höhe unter dem Grundriss (+0,1) – wie die Sockel der Rasterstadt.
static func _pad_top(raw: PackedFloat32Array, geo, prof: Dictionary, pad: Dictionary) -> float:
	if raw.size() != Terrain.SIZE * Terrain.SIZE:
		return Config.SIDEWALK_HEIGHT
	var facade: Vector2 = pad["facade"]
	if geo != null and not (prof["strokes"] as Array).is_empty():
		var hit: Dictionary = geo.stroke_at(facade, DOOR_REACH)
		if not hit.is_empty():
			var si := int(hit["stroke"])
			var s: Dictionary = geo.strokes[si]
			var h := _profile_at(prof, si, float(hit["v"]))
			# nahe an einer Kreuzung liegt der Gehweg auf der Scheibe
			for key: String in ["node_a", "node_b"]:
				var pl: Dictionary = (prof["plateaus"] as Dictionary).get(s[key], {})
				if not pl.is_empty() and facade.distance_to(pl["pos"]) <= float(pl["core"]):
					h = float(pl["h"])
			return h + Config.SIDEWALK_HEIGHT
	var r: Rect2 = pad.get("house_rect", pad["rect"])
	var hi := -INF
	for p: Vector2 in [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y), r.get_center()]:
		hi = maxf(hi, Terrain.sample(raw, p.x, p.y))
	var cells := _cell_range(r)
	for iz in range(cells.position.y, cells.end.y):
		for ix in range(cells.position.x, cells.end.x):
			var p := Terrain.point(ix, iz)
			if r.has_point(Vector2(p.x, p.z)):
				hi = maxf(hi, raw[iz * Terrain.SIZE + ix])
	return hi + Config.SIDEWALK_HEIGHT


## Häuser, deren Rasterbereiche sich überlappen: gemeinsame Terrassen-Gruppe
static func _terraces(pads: Array) -> void:
	var parent := PackedInt32Array()
	parent.resize(pads.size())
	for i in pads.size():
		parent[i] = i
	for a in pads.size():
		var ra: Rect2i = pads[a]["cells"]
		for b in range(a + 1, pads.size()):
			if ra.intersects(pads[b]["cells"]):
				var x := _find(parent, a)
				var y := _find(parent, b)
				if x != y:
					parent[maxi(x, y)] = mini(x, y)
	var size := {}
	for i in pads.size():
		var root := _find(parent, i)
		size[root] = int(size.get(root, 0)) + 1
	var number := {}
	for i in pads.size():
		var root := _find(parent, i)
		if int(size[root]) < 2:
			pads[i]["terrace"] = -1
			continue
		if not number.has(root):
			number[root] = number.size()
		pads[i]["terrace"] = number[root]


static func _find(parent: PackedInt32Array, x: int) -> int:
	while parent[x] != x:
		parent[x] = parent[parent[x]]
		x = parent[x]
	return x


# ==============================================================================
#  ANWENDEN
# ==============================================================================

static func _apply(values: PackedFloat32Array, raw: PackedFloat32Array, geo, prof: Dictionary, pads: Array,
		irect: Rect2i) -> void:
	var size := Terrain.SIZE
	var w := irect.size.x
	var hgt := irect.size.y
	if w <= 0 or hgt <= 0:
		return
	var count := w * hgt
	var prio := PackedByteArray()
	prio.resize(count)
	prio.fill(255)                    # 255 = nichts
	var weight := PackedFloat32Array()
	weight.resize(count)
	var target := PackedFloat32Array()
	target.resize(count)
	var dist := PackedFloat32Array()
	dist.resize(count)
	dist.fill(INF)
	var world := Rect2(-Terrain.HALF_EXTENT + irect.position.x * Terrain.CELL, -Terrain.HALF_EXTENT + irect.position.y * Terrain.CELL,
		(w - 1) * Terrain.CELL, (hgt - 1) * Terrain.CELL)
	# 1. Straßenkorridore (Stützstellen des Profils)
	if geo != null:
		var list: Array = prof.get("strokes", [])
		for si in mini(list.size(), geo.strokes.size()):
			var s: Dictionary = geo.strokes[si]
			var walk: Vector2 = s["walk"]
			var core := float(s["hw"]) + maxf(walk.x, walk.y) + CORE_EXTRA
			var reach := core + BLEND
			if not (s["bbox"] as Rect2).grow(reach).intersects(world):
				continue
			var h: PackedFloat32Array = list[si]
			var step: float = (prof["steps"] as PackedFloat32Array)[si]
			for k in h.size():
				var p := RoadGeometry.stroke_point(s, step * k)
				var box := _box(p, reach, irect)
				for iz in range(box.position.y, box.end.y):
					var z := -Terrain.HALF_EXTENT + iz * Terrain.CELL
					for ix in range(box.position.x, box.end.x):
						var d := Vector2(-Terrain.HALF_EXTENT + ix * Terrain.CELL, z).distance_to(p)
						if d > reach:
							continue
						var i := (iz - irect.position.y) * w + (ix - irect.position.x)
						if d <= core:
							_offer(prio, weight, target, dist, i, PRIO_ROAD, 1.0, h[k], d)
						else:
							_offer(prio, weight, target, dist, i, PRIO_BLEND, 1.0 - smoothstep(core, reach, d), h[k], d)
		# 2. Kreuzungsscheiben
		var plateaus: Dictionary = prof.get("plateaus", {})
		for nid: String in plateaus:
			var pl: Dictionary = plateaus[nid]
			var core := float(pl["core"])
			var reach := core + PLATEAU_BLEND
			var ph := float(pl["h"])
			var at: Vector2 = pl["pos"]
			var box := _box(at, reach, irect)
			for iz in range(box.position.y, box.end.y):
				var z := -Terrain.HALF_EXTENT + iz * Terrain.CELL
				for ix in range(box.position.x, box.end.x):
					var d := Vector2(-Terrain.HALF_EXTENT + ix * Terrain.CELL, z).distance_to(at)
					if d > reach:
						continue
					var i := (iz - irect.position.y) * w + (ix - irect.position.x)
					if d <= core:
						_offer(prio, weight, target, dist, i, PRIO_PLATEAU, 1.0, ph, d)
					else:
						_offer(prio, weight, target, dist, i, PRIO_BLEND, 1.0 - smoothstep(core, reach, d), ph, d)
	# 3. Hausflächen (alle Rasterpunkte der berührten Zellen)
	for pad: Dictionary in pads:
		var cells: Rect2i = pad["cells"]
		var inter := cells.intersection(irect)
		if inter.size.x <= 0 or inter.size.y <= 0:
			continue
		var level := float(pad["top"]) - Config.SIDEWALK_HEIGHT
		for iz in range(inter.position.y, inter.end.y):
			for ix in range(inter.position.x, inter.end.x):
				var i := (iz - irect.position.y) * w + (ix - irect.position.x)
				var cur := int(prio[i])
				if cur != 255 and cur > PRIO_PAD:
					continue
				if cur == PRIO_PAD:
					target[i] = maxf(target[i], level)
				else:
					prio[i] = PRIO_PAD
					weight[i] = 1.0
					target[i] = level
	# 4. Schreiben
	for iz in range(irect.position.y, irect.end.y):
		for ix in range(irect.position.x, irect.end.x):
			var i := (iz - irect.position.y) * w + (ix - irect.position.x)
			var p := int(prio[i])
			if p == 255:
				continue
			var gi := iz * size + ix
			if p >= PRIO_PAD:
				values[gi] = target[i]
			else:
				values[gi] = lerpf(raw[gi], target[i], clampf(weight[i], 0.0, 1.0))


## Rasterpunkte (Indexbereich, end exklusiv) im Quadrat ±reach um p, auf irect beschnitten
static func _box(p: Vector2, reach: float, irect: Rect2i) -> Rect2i:
	var ix0 := maxi(ceili((p.x - reach + Terrain.HALF_EXTENT) / Terrain.CELL), irect.position.x)
	var ix1 := mini(floori((p.x + reach + Terrain.HALF_EXTENT) / Terrain.CELL), irect.end.x - 1)
	var iz0 := maxi(ceili((p.y - reach + Terrain.HALF_EXTENT) / Terrain.CELL), irect.position.y)
	var iz1 := mini(floori((p.y + reach + Terrain.HALF_EXTENT) / Terrain.CELL), irect.end.y - 1)
	return Rect2i(ix0, iz0, maxi(ix1 - ix0 + 1, 0), maxi(iz1 - iz0 + 1, 0))


## Kandidat für einen Rasterpunkt: höherer Vorrang gewinnt; bei gleichem Vorrang der nähere (Kerne) bzw. das größere
## Gewicht (Übergänge)
static func _offer(prio: PackedByteArray, weight: PackedFloat32Array, target: PackedFloat32Array,
		dist: PackedFloat32Array, i: int, pr: int, wgt: float, h: float, d: float) -> void:
	var cur := int(prio[i])
	if cur != 255 and cur > pr:
		return
	if cur == pr:
		if pr == PRIO_BLEND:
			if wgt <= weight[i]:
				return
		elif d >= dist[i]:
			return
	prio[i] = pr
	weight[i] = wgt
	target[i] = h
	dist[i] = d


static func _max_reach(geo) -> float:
	var reach := PAD_APRON + Terrain.CELL
	if geo == null:
		return reach
	for s: Dictionary in geo.strokes:
		var walk: Vector2 = s["walk"]
		reach = maxf(reach, float(s["hw"]) + maxf(walk.x, walk.y) + CORE_EXTRA + BLEND)
	for j: Dictionary in geo.junctions.values():
		reach = maxf(reach, float(j["radius"]) + 8.0 + PLATEAU_BLEND)
	return reach


## Rasterpunkte, deren Zellen das Rechteck berühren (halb offen: end exklusiv)
static func _cell_range(r: Rect2) -> Rect2i:
	var ix0 := clampi(floori((r.position.x + Terrain.HALF_EXTENT) / Terrain.CELL), 0, Terrain.SIZE - 1)
	var iz0 := clampi(floori((r.position.y + Terrain.HALF_EXTENT) / Terrain.CELL), 0, Terrain.SIZE - 1)
	var ix1 := clampi(ceili((r.end.x + Terrain.HALF_EXTENT) / Terrain.CELL), 0, Terrain.SIZE - 1)
	var iz1 := clampi(ceili((r.end.y + Terrain.HALF_EXTENT) / Terrain.CELL), 0, Terrain.SIZE - 1)
	return Rect2i(ix0, iz0, ix1 - ix0 + 1, iz1 - iz0 + 1)


static func _rect_poly(r: Rect2) -> PackedVector2Array:
	return PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])
