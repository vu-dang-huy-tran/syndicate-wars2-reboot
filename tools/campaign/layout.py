# layout.py – INDIVIDUELLE STADTGRUNDRISSE und GELÄNDE für die Story-Missionen (Nutzer 2026-10-27: „warum sind Maps so
# gleich aufgebaut, immer quadratisch, jede Map muss individuell und nicht generisch sein!“ – „Hügel und Täler kannst du
# auch“).
#
# Die Mission beschreibt ihre Stadt weiter über ein LOGISCHES Gitter (node(i, j), block_center(bi, bj), special …) – so
# bleiben alle Bezüge der Geschichte gültig. Hier wird daraus am Ende (Mission.to_json, wenn alle Figuren, Zonen und
# Objekte stehen) eine eigene Stadt:
#   - Blöcke verschieden breit (grid: Spaltenbreiten/Zeilenhöhen je Mission gewürfelt)
#   - Straßen mit Versatz (S-Schwenk), Bogen oder gerade; zusammengelegte Großblöcke (Straße entfällt); Ausfallstraßen
#     und Sackgassen über den Rand hinaus
#   - Häuser entlang JEDES Straßenstücks (beide Seiten, auch außen = Stadtrand), achsparallel (house_builder baut nur
#     90°-Stufen) mit Abstand zu allen Straßen; Plätze bleiben frei, manche als Park (Rasen), manche Höfe begrünt
#   - Gelände: Hügel, Tal, Kamm oder Hang (Terrain-Format der Mission, 6-m-Raster, ±498 m), Mond: Krater
# Was die Mission gesetzt hat, bleibt unangetastet: Eine Straßenform, die eine Figur, Zone oder ein Sonderhaus stören würde,
# wird verworfen (_shape_ok); ein Haus, das im Weg stünde, entfällt.
import base64
import math
import random
import zlib

ROAD_HALF = 10.0      # Straßenmitte -> Hinterkante Gehweg (Fahrbahn 4,5 + Gehweg 5,5)
FRONT = 10.5          # Straßenmitte -> Hausfront
ON_ROAD = 14.0        # so nah an der geraden Straße gilt ein Ding als „an der Straße“ (muss nach dem Formen dranbleiben)
KEEP_ON = 4.0         # ... und darf dann höchstens so weit von der geformten Straße liegen

STYLES = {
	# jog/arc: Anteil der Straßen mit Versatz/Bogen; merges: entfallende Innenstraßen; spurs: Ausfallstraßen;
	# grow: Spannweite der Blockbreiten (Faktor auf spacing); park: Anteil der Plätze als Park; garden: begrünte Höfe
	"altstadt": {"jog": 0.40, "arc": 0.25, "merges": 1, "spurs": (2, 3), "grow": (1.0, 1.2), "park": 0.3, "garden": 0.15, "notches": (0, 1), "annexes": (1, 2), "alleys": 0.35},
	"raster": {"jog": 0.15, "arc": 0.10, "merges": 1, "spurs": (3, 5), "grow": (1.0, 1.35), "park": 0.4, "garden": 0.1, "notches": (1, 2), "annexes": (0, 1)},
	"wildwuchs": {"jog": 0.35, "arc": 0.35, "merges": 2, "spurs": (2, 4), "grow": (1.0, 1.45), "park": 0.5, "garden": 0.3, "notches": (1, 2), "annexes": (1, 2), "alleys": 0.25},
	"industrie": {"jog": 0.10, "arc": 0.20, "merges": 2, "spurs": (3, 5), "grow": (1.1, 1.5), "park": 0.1, "garden": 0.05, "notches": (0, 1), "annexes": (1, 3)},
	"boulevard": {"jog": 0.05, "arc": 0.45, "merges": 1, "spurs": (2, 4), "grow": (1.0, 1.3), "park": 0.6, "garden": 0.2, "notches": (1, 2), "annexes": (0, 2)},
}
# Querschnitte (city_model: Fahrbahn 3..30 m, 0..4 Spuren je Richtung, Gehweg 2..8 m)
CROSS = {
	"street": {"w": 9.0, "lanes": (1, 1), "walk": (5.5, 5.5), "lamps": 30.0},
	"avenue": {"w": 16.0, "lanes": (2, 2), "walk": (7.0, 7.0), "lamps": 22.0},
	"alley": {"w": 6.0, "lanes": (1, 0), "walk": (2.5, 2.5), "lamps": 40.0},
	"promenade": {"w": 8.0, "lanes": (1, 1), "walk": (5.0, 5.0), "lamps": 18.0},   # ungleiche Gehwege lassen den Straßenbau hängen (Spielfehler)
	"lane": {"w": 7.0, "lanes": (1, 1), "walk": (3.5, 3.5), "lamps": 30.0},
}


def half_of(kind):
	"""Straßenmitte -> Hinterkante Gehweg."""
	cs = CROSS[kind]
	return cs["w"] / 2.0 + cs["walk"][0]


# Häuser je Viertel: Breite entlang der Front, Tiefe, Etagen – Türme, Hallen, Hütten statt überall derselben Kiste
PROFILES = {
	"finanz": {"w": (12.0, 22.0), "d": (12.0, 20.0), "floors": (8, 20)},
	"zentrum": {"w": (10.0, 20.0), "d": (11.0, 16.0), "floors": (4, 11)},
	"regierung": {"w": (16.0, 28.0), "d": (14.0, 20.0), "floors": (3, 7)},
	"industrie": {"w": (18.0, 34.0), "d": (16.0, 24.0), "floors": (1, 3)},
	"slums": {"w": (6.0, 10.0), "d": (7.0, 11.0), "floors": (1, 3)},
	"wohnen": {"w": (9.0, 15.0), "d": (10.0, 13.0), "floors": (3, 7)},
	"vergnuegen": {"w": (8.0, 14.0), "d": (10.0, 14.0), "floors": (2, 6)},
	"tempel": {"w": (12.0, 18.0), "d": (12.0, 16.0), "floors": (2, 4)},
	"sport": {"w": (20.0, 30.0), "d": (18.0, 26.0), "floors": (1, 2)},
}

TERRAINS = ["flach", "huegel", "tal", "kamm", "hang", "huegel", "tal"]

# REZEPT JE KARTE (Nutzer 2026-10-27: "jede Map muss individuell sein", "gib dir maximal Mühe bei jeder Map"): Stil,
# Gelände, Schlucht mit Brücken ("row"/"col"/"auto"), Boulevard, Gassenanteil, Viertel jenseits der Schlucht – nach dem Ort
# der Geschichte. Fehlt eine Mission, würfelt grid() Stil und Gelände.
RECIPES = {
	"ec01_welcome_to_eurocorp": {"style": "raster", "terrain": "flach", "avenue": "col"},
	"ec02_the_unguided": {"style": "wildwuchs", "terrain": "hang", "alleys": 0.45},
	"ec03_harbinger": {"style": "industrie", "terrain": "tal", "gorge": "auto", "across": "slums"},
	"ec04_the_perfect_accident": {"style": "boulevard", "terrain": "flach", "gorge": "col", "avenue": "row", "across": "zentrum"},
	"ec05_containment": {"style": "raster", "terrain": "huegel"},
	"ec06_false_flag": {"style": "industrie", "terrain": "flach"},
	"ec07_the_protected": {"style": "altstadt", "terrain": "flach", "alleys": 0.4},
	"ec08_the_hostage": {"style": "altstadt", "terrain": "huegel", "alleys": 0.3},
	"ec09_the_nine": {"style": "raster", "terrain": "tal", "avenue": "auto"},
	"ec10_start_a_war": {"style": "wildwuchs", "terrain": "kamm", "alleys": 0.5},
	"ec11_the_wrong_man": {"style": "raster", "terrain": "flach", "gorge": "auto", "avenue": "auto", "across": "industrie"},
	"ec12_the_mole": {"style": "altstadt", "terrain": "flach", "alleys": 0.55},
	"ec13_blackout": {"style": "raster", "terrain": "hang", "gorge": "auto", "across": "wohnen"},
	"ec14_c3": {"style": "wildwuchs", "terrain": "huegel"},
	"ec15_the_last_witness": {"style": "boulevard", "terrain": "hang"},
	"ec16_the_cure": {"style": "altstadt", "terrain": "tal", "alleys": 0.6},
	"ec17_subject_117": {"style": "altstadt", "terrain": "hang", "alleys": 0.4},
	"ec18_the_prisoner_exchange": {"style": "boulevard", "terrain": "flach", "gorge": "auto", "across": "slums"},
	"ec19_the_codex": {"style": "boulevard", "terrain": "kamm", "avenue": "auto"},
	"ec20_orbital": {"style": "wildwuchs", "terrain": "krater"},
	"ch01_the_awakened": {"style": "wildwuchs", "terrain": "tal", "alleys": 0.4},
	"ch04_the_man_who_knew_too_much": {"style": "altstadt", "terrain": "huegel", "gorge": "auto", "alleys": 0.3, "across": "zentrum"},
	"ch05_the_extraction": {"style": "raster", "terrain": "huegel"},
	"ch06_the_false_enemy": {"style": "industrie", "terrain": "flach", "gorge": "auto", "across": "slums"},
	"ch07_the_protected": {"style": "altstadt", "terrain": "hang", "alleys": 0.5},
	"ch08_the_hostage": {"style": "raster", "terrain": "flach", "avenue": "auto"},
	"ch09_the_nine": {"style": "boulevard", "terrain": "tal"},
	"ch10_the_war": {"style": "wildwuchs", "terrain": "hang", "alleys": 0.45},
	"ch11_the_wrong_man": {"style": "industrie", "terrain": "flach", "gorge": "auto", "across": "wohnen"},
	"ch12_the_heretic": {"style": "altstadt", "terrain": "huegel", "alleys": 0.35},
	"ch13_the_blackout": {"style": "raster", "terrain": "kamm", "gorge": "auto", "across": "slums"},
	"ch14_the_c3_archive": {"style": "wildwuchs", "terrain": "kamm"},
	"ch15_weiss": {"style": "boulevard", "terrain": "flach"},
	"ch16_the_cure": {"style": "industrie", "terrain": "tal"},
	"ch17_subject_117": {"style": "boulevard", "terrain": "hang", "avenue": "auto"},
	"ch18_the_prisoner_exchange": {"style": "altstadt", "terrain": "flach", "gorge": "auto", "alleys": 0.3, "across": "zentrum"},
	"ch19_the_codex": {"style": "industrie", "terrain": "flach"},
	"ch20_the_last_transmission": {"style": "wildwuchs", "terrain": "krater"},
}

T_CELL = 6.0
T_HALF = 498.0
T_SIZE = 167


# ======================================================================================================================
#  Geometrie
# ======================================================================================================================

def _seg_dist(p, a, b):
	ax, az = a
	bx, bz = b
	dx, dz = bx - ax, bz - az
	ll = dx * dx + dz * dz
	t = 0.0 if ll < 1e-9 else max(0.0, min(1.0, ((p[0] - ax) * dx + (p[1] - az) * dz) / ll))
	qx, qz = ax + dx * t, az + dz * t
	return math.hypot(p[0] - qx, p[1] - qz)


def _poly_dist(p, pts):
	return min(_seg_dist(p, pts[k], pts[k + 1]) for k in range(len(pts) - 1))


def _rect_point_dist(r, p):
	dx = max(r[0] - p[0], 0.0, p[0] - r[2])
	dz = max(r[1] - p[1], 0.0, p[1] - r[3])
	return math.hypot(dx, dz)


def _seg_hits_rect(a, b, r):
	# Liang-Barsky
	x0, z0 = a
	dx, dz = b[0] - a[0], b[1] - a[1]
	t0, t1 = 0.0, 1.0
	for pp, qq in ((-dx, x0 - r[0]), (dx, r[2] - x0), (-dz, z0 - r[1]), (dz, r[3] - z0)):
		if abs(pp) < 1e-12:
			if qq < 0:
				return False
			continue
		t = qq / pp
		if pp < 0:
			t0 = max(t0, t)
		else:
			t1 = min(t1, t)
		if t0 > t1:
			return False
	return True


def _rect_seg_dist(r, a, b):
	if _seg_hits_rect(a, b, r):
		return 0.0
	corners = [(r[0], r[1]), (r[2], r[1]), (r[2], r[3]), (r[0], r[3])]
	return min(min(_seg_dist(c, a, b) for c in corners), _rect_point_dist(r, a), _rect_point_dist(r, b))


def _rect_poly_dist(r, pts):
	return min(_rect_seg_dist(r, pts[k], pts[k + 1]) for k in range(len(pts) - 1))


def _overlap(a, b, gap=1.0):
	return a[0] < b[2] + gap and a[2] > b[0] - gap and a[1] < b[3] + gap and a[3] > b[1] - gap


def _rect_of(p, side, w, d):
	if side % 2 == 1:
		w, d = d, w
	return (p[0] - w / 2, p[1] - d / 2, p[0] + w / 2, p[1] + d / 2)


# ======================================================================================================================
#  Aufbau
# ======================================================================================================================

def grid_lines(cols, rows, spacing, rng, style):
	"""Spalten-/Zeilenlinien mit verschieden breiten Blöcken, um den Ursprung zentriert."""
	lo, hi = STYLES[style]["grow"]
	ws = [spacing * rng.uniform(lo, hi) for _ in range(cols)]
	hs = [spacing * rng.uniform(lo, hi) for _ in range(rows)]
	xs, zs = [0.0], [0.0]
	for w in ws:
		xs.append(xs[-1] + w)
	for h in hs:
		zs.append(zs[-1] + h)
	ox, oz = xs[-1] / 2.0, zs[-1] / 2.0
	return [round(x - ox, 2) for x in xs], [round(z - oz, 2) for z in zs]


def _things(m):
	"""Alles, was die Mission gesetzt hat: [(x, z, Radius)]."""
	out = []
	for u in m.units:
		out.append((u["pos"][0], u["pos"][2], 2.0))
		for pt in u.get("patrol", {}).get("points", []):
			out.append((pt["pos"][0], pt["pos"][2], 2.0))
		for o in u.get("orders", []):
			for st in o.get("steps", []):
				to = st.get("to", {})
				if "pos" in to:
					out.append((to["pos"][0], to["pos"][2], 2.0))
	for z in m.zones:
		out.append((z["pos"][0], z["pos"][2], min(float(z.get("radius", 6.0)), 8.0)))
	for o in m.objects:
		out.append((o["pos"][0], o["pos"][2], 4.0))
	for s in m.squad:
		out.append((s["pos"][0], s["pos"][2], 2.0))
	for i in m.items:
		out.append((i["pos"][0], i["pos"][2], 2.0))
	return out


def _special_rects(m):
	return [m._rect(h) for h in m.hkey.values()]


def _shape_ok(pts, straight, things, specials, half):
	"""Darf die Straße diese Form haben? Dinge an der geraden Straße bleiben an ihr, Sonderhäuser behalten Abstand."""
	for x, z, rad in things:
		d0 = _poly_dist((x, z), straight)
		d1 = _poly_dist((x, z), pts)
		if d0 < ON_ROAD and d1 > KEEP_ON + rad * 0.3:
			return False
		if d0 >= ON_ROAD and d1 < half + rad * 0.5:
			return False
	for r in specials:
		if _rect_poly_dist(r, pts) < half + 0.3:
			return False
	return True


def _shaped(a, b, kind, amount):
	"""Zwischenpunkte einer Straße von a nach b: Versatz (S-Schwenk) oder Bogen."""
	dx, dz = b[0] - a[0], b[1] - a[1]
	ln = math.hypot(dx, dz)
	nx, nz = -dz / ln, dx / ln
	if kind == "jog":
		pts = []
		for t, off in ((0.30, 0.0), (0.45, amount), (0.55, amount), (0.70, 0.0)):
			pts.append((a[0] + dx * t + nx * off, a[1] + dz * t + nz * off))
		return pts
	pts = []
	for t in (0.2, 0.4, 0.6, 0.8):
		off = amount * math.sin(math.pi * t)
		pts.append((a[0] + dx * t + nx * off, a[1] + dz * t + nz * off))
	return pts


# ======================================================================================================================
#  SCHLUCHT (Nutzer 2026-10-27: „gibt Stadtteile, die sind nur über Brücken zu erreichen – dazwischen eine Schlucht“)
# ======================================================================================================================

def _make_gorge(m, rng, axis):
	"""Eine Gitterlinie wird zur Schlucht: alles jenseits der Linie rückt um GORGE_GAP weg, die Linie wird zur Straße am
	Nordrand (bzw. Westrand), eine neue Straße läuft am anderen Rand. Gekreuzt wird nur über Brücken (Original-Objekte).
	axis "row" (Schlucht in x-Richtung, Linie zs[k]) oder "col". None, wenn keine Linie frei ist."""
	lines = list(range(1, (m.rows if axis == "row" else m.cols)))
	rng.shuffle(lines)
	things = _things(m)
	specials = _special_rects(m)
	for k in lines:
		line = m.zs[k] if axis == "row" else m.xs[k]

		def coord(x, z):
			return z if axis == "row" else x
		ok = True
		for x, z, rad in things:
			d = coord(x, z) - line
			if -1.0 < d < 4.5:   # auf der Randstraße selbst: bleibt am Nordrand
				continue
			if abs(d) < 15.0 + rad:
				ok = False
				break
		if ok:
			for r in specials:
				lo, hi = (r[1], r[3]) if axis == "row" else (r[0], r[2])
				if lo < line + 24.0 and hi > line - 24.0:
					ok = False
					break
		if not ok:
			continue
		# alles jenseits der Linie verschieben
		g = GORGE_GAP

		def shift(p, yi=None):
			# p: [x, y, z] oder [x, z]
			if len(p) == 3:
				c = p[2] if axis == "row" else p[0]
				if c > line + 4.5:
					if axis == "row":
						p[2] = round(p[2] + g, 2)
					else:
						p[0] = round(p[0] + g, 2)
			else:
				c = p[1] if axis == "row" else p[0]
				if c > line + 4.5:
					if axis == "row":
						p[1] = round(p[1] + g, 2)
					else:
						p[0] = round(p[0] + g, 2)
		for u in m.units:
			shift(u["pos"])
			for pt in u.get("patrol", {}).get("points", []):
				shift(pt["pos"])
			for o in u.get("orders", []):
				for st in o.get("steps", []):
					if "pos" in st.get("to", {}):
						shift(st["to"]["pos"])
			for acc in u.get("access", []):
				shift(acc["at"])
		for coll in (m.zones, m.items, m.squad, m.objects, m.props):
			for e in coll:
				shift(e["pos"])
		for h in m.houses:
			shift(h["p"])
		for c in m.cutscenes:
			for sh in c["shots"]:
				shift(sh["pos"])
		shift(m.camera["pivot"])
		for mk in m.brief.get("markers", []):
			if isinstance(mk.get("pos"), list):
				shift(mk["pos"])
		if axis == "row":
			m.zs = [z + g if j > k else z for j, z in enumerate(m.zs)]
		else:
			m.xs = [x + g if i > k else x for i, x in enumerate(m.xs)]
		for (i, j), nid in m.lattice.items():
			for nd in m.nodes:
				if nd["id"] == nid:
					nd["p"] = [m.xs[i], m.zs[j]]
		return {"axis": axis, "k": k, "line": line, "gap": g}
	return None


GORGE_GAP = 42.0       # Randstraße bis Randstraße (Mitte zu Mitte): 2 × 10 m Straße mit Gehweg + 22 m Schlucht
GORGE_DEPTH = 15.0
BRIDGE_ASSET = "swo_0003"   # Original: Straßenbrücke 23,7 x 9,1 m, Lauffläche 2,06 m über dem Fuß
BRIDGE_DECK = 2.064


# ======================================================================================================================
#  Aufbau
# ======================================================================================================================

def build(m):
	"""Straßen, Häuser, Flächen und Spielfeldgröße der Mission m (nach allem anderen)."""
	rng = random.Random("layout:" + m.layout_seed)
	st = STYLES[m.style]
	rec = m.recipe
	# ---- Schlucht zuerst: sie verschiebt Dinge, die alles Weitere sehen muss
	m.gorge = None
	if rec.get("gorge"):
		axes = [rec["gorge"]] if rec["gorge"] in ("row", "col") else (["row", "col"] if rng.random() < 0.5 else ["col", "row"])
		for ax in axes:
			m.gorge = _make_gorge(m, rng, ax)
			if m.gorge:
				break
	things = _things(m)
	specials = _special_rects(m)
	pos = {}
	for key, nid in m.lattice.items():
		pos[key] = (m.xs[key[0]], m.zs[key[1]])
	ids = dict(m.lattice)
	gz = m.gorge
	# ---- Kanten: (Schlüssel a, Schlüssel b, Linie) – Linie ("row", j) / ("col", i) für Boulevard und Gassen
	edges = []
	for i in range(m.cols + 1):
		for j in range(m.rows + 1):
			if (i + 1, j) in m.lattice:
				edges.append(((i, j), (i + 1, j), ("row", j)))
			if (i, j + 1) in m.lattice:
				edges.append(((i, j), (i, j + 1), ("col", i)))
	bridges = []
	if gz:
		k = gz["k"]
		ax = gz["axis"]
		rim = {}
		n = m.cols if ax == "row" else m.rows
		for t in range(n + 1):
			key = ("rim", t)
			lk = (t, k) if ax == "row" else (k, t)
			pos[key] = (pos[lk][0], pos[lk][1] + gz["gap"]) if ax == "row" else (pos[lk][0] + gz["gap"], pos[lk][1])
			nid = m.nid()
			ids[key] = nid
			m.nodes.append({"id": nid, "p": [round(pos[key][0], 2), round(pos[key][1], 2)]})
			rim[t] = key
		new_edges = []
		for a, b, ln in edges:
			if ax == "row" and ln == ("row", k):
				new_edges.append((a, b, ln))
				new_edges.append((rim[a[0]], rim[b[0]], ("rim", 0)))
			elif ax == "col" and ln == ("col", k):
				new_edges.append((a, b, ln))
				new_edges.append((rim[a[1]], rim[b[1]], ("rim", 0)))
			elif ax == "row" and ln[0] == "col" and a[1] == k:
				new_edges.append((rim[a[0]], b, ln))   # senkrechte Straße südlich der Schlucht beginnt am Südrand
				bridges.append(a[0])
			elif ax == "col" and ln[0] == "row" and a[0] == k:
				new_edges.append((rim[a[1]], b, ln))
				bridges.append(a[1])
			else:
				new_edges.append((a, b, ln))
		edges = new_edges
		# Brücken: eine bis drei der Querungen, nie an der Außenkante allein
		rng.shuffle(bridges)
		inner_b = [t for t in bridges if 0 < t < n] or bridges
		bridges = sorted(inner_b[:max(1, min(len(inner_b), rng.randint(1, 2)))])
	m.bridge_spots = []
	if gz:
		for t in bridges:
			lk = (t, gz["k"]) if gz["axis"] == "row" else (gz["k"], t)
			a = pos[lk]
			if gz["axis"] == "row":
				c = (a[0], a[1] + gz["gap"] / 2)
			else:
				c = (a[0] + gz["gap"] / 2, a[1])
			m.bridge_spots.append({"pos": c, "yaw": 90.0 if gz["axis"] == "row" else 0.0})
	# ---- zusammengelegte Großblöcke: Innenstraßen entfallen
	deg = {}
	for a, b, _ in edges:
		deg[a] = deg.get(a, 0) + 1
		deg[b] = deg.get(b, 0) + 1
	inner = [e for e in edges if e[2][0] in ("row", "col") and 0 < e[2][1] < (m.rows if e[2][0] == "row" else m.cols)
		and all(isinstance(x, tuple) and x[0] != "rim" for x in e[:2])
		and not (gz and e[2] == ((gz["axis"]), gz["k"]))]
	rng.shuffle(inner)
	removed = set()
	for e in inner:
		if len(removed) >= st["merges"]:
			break
		a, b = pos[e[0]], pos[e[1]]
		line = [a, b]
		if any(_poly_dist((x, z), line) < ON_ROAD + rad for x, z, rad in things):
			continue
		if any(_rect_poly_dist(r, line) < FRONT + 3.0 for r in specials):
			continue
		if deg[e[0]] <= 2 or deg[e[1]] <= 2:
			continue
		removed.add(e)
		deg[e[0]] -= 1
		deg[e[1]] -= 1
	edges = [e for e in edges if e not in removed]
	# ---- UMRISS: ausgesparte Eckblöcke (L-/T-Form)
	gone = set()
	corners = [((0, 0), (0, 0)), ((m.cols - 1, 0), (m.cols, 0)), ((0, m.rows - 1), (0, m.rows)),
		((m.cols - 1, m.rows - 1), (m.cols, m.rows))]
	rng.shuffle(corners)
	n_notch = rng.randint(*st["notches"]) if m.cols >= 2 and m.rows >= 2 else 0
	for blk, ck in corners:
		if n_notch <= 0:
			break
		if blk in m.plazas:
			continue
		x0, x1, z0, z1 = m.block(*blk)
		area = (x0 - 12.0, z0 - 12.0, x1 + 12.0, z1 + 12.0)
		if any(_rect_point_dist(area, (x, z)) < rad for x, z, rad in things):
			continue
		if any(_overlap(r, area, 0.0) for r in specials):
			continue
		mine = [e for e in edges if ck in e[:2]]
		if len(mine) != 2:
			continue
		others = [e[0] if e[1] == ck else e[1] for e in mine]
		if any(sum(1 for e in edges if o in e[:2]) <= 2 for o in others):
			continue
		edges = [e for e in edges if ck not in e[:2]]
		gone.add(ids[ck])
		m.block_district.pop(blk, None)
		m.gone_blocks.add(blk)
		n_notch -= 1
	m.nodes = [nd for nd in m.nodes if nd["id"] not in gone]
	# ---- angebaute Blöcke an einer Randstraße
	boundary = []
	for a, b, ln in edges:
		if not (isinstance(a, tuple) and isinstance(b, tuple)) or a[0] == "rim" or b[0] == "rim":
			continue
		if ln[0] == "row" and ln[1] in (0, m.rows):
			boundary.append((a, b, (0.0, -1.0 if ln[1] == 0 else 1.0)))
		elif ln[0] == "col" and ln[1] in (0, m.cols):
			boundary.append((a, b, (-1.0 if ln[1] == 0 else 1.0, 0.0)))
	rng.shuffle(boundary)
	n_annex = rng.randint(*st["annexes"])
	for a_k, b_k, (ox, oz) in boundary:
		if n_annex <= 0:
			break
		if ids[a_k] in gone or ids[b_k] in gone:
			continue
		depth = rng.uniform(50.0, 78.0)
		a, b = pos[a_k], pos[b_k]
		a2 = (round(a[0] + ox * depth, 2), round(a[1] + oz * depth, 2))
		b2 = (round(b[0] + ox * depth, 2), round(b[1] + oz * depth, 2))
		area = (min(a[0], b[0], a2[0], b2[0]) - 12.0, min(a[1], b[1], a2[1], b2[1]) - 12.0,
			max(a[0], b[0], a2[0], b2[0]) + 12.0, max(a[1], b[1], a2[1], b2[1]) + 12.0)
		if any(_rect_point_dist(area, (x, z)) < rad and _poly_dist((x, z), [a, b]) > 3.0 for x, z, rad in things):
			continue
		if any(_overlap(area, r, 0.0) for r in m.annex_rects):
			continue
		ka, kb = ("annex", len(m.annex_rects), 0), ("annex", len(m.annex_rects), 1)
		for key, p in ((ka, a2), (kb, b2)):
			pos[key] = p
			ids[key] = m.nid()
			m.nodes.append({"id": ids[key], "p": [p[0], p[1]]})
		edges += [(a_k, ka, ("annex", 0)), (ka, kb, ("annex", 0)), (kb, b_k, ("annex", 0))]
		m.annex_rects.append(area)
		n_annex -= 1
	# ---- Querschnitte: ein Boulevard, enge Gassen
	kinds = {}
	if rec.get("avenue"):
		cands = [("row", j) for j in range(1, m.rows)] + [("col", i) for i in range(1, m.cols)]
		if rec["avenue"] in ("row", "col"):
			cands = [c for c in cands if c[0] == rec["avenue"]]
		rng.shuffle(cands)
		ah = half_of("avenue")
		for ln in cands:
			if gz and ln == (gz["axis"], gz["k"]):
				continue
			segs = [[pos[a], pos[b]] for a, b, l in edges if l == ln]
			if not segs:
				continue
			bad = False
			for x, z, rad in things:
				dmin = min(_poly_dist((x, z), sg) for sg in segs)
				if 4.0 < dmin < ah + rad + 1.0:
					bad = True
					break
			if not bad and any(min(_rect_poly_dist(r, sg) for sg in segs) < ah + 0.3 for r in specials):
				bad = True
			if not bad:
				for a, b, l in edges:
					if l == ln:
						kinds[(a, b)] = "avenue"
				break
	alley_share = rec.get("alleys", st.get("alleys", 0.0))
	for a, b, l in edges:
		if (a, b) in kinds or l[0] not in ("row", "col"):
			continue
		if 0 < l[1] < (m.rows if l[0] == "row" else m.cols) and rng.random() < alley_share:
			kinds[(a, b)] = "alley"
	# ---- Straßen mit Form
	m.roads = []
	polylines = []
	seed = 1000
	for a_k, b_k, ln in edges:
		a, b = pos[a_k], pos[b_k]
		kind_x = kinds.get((a_k, b_k), "street")
		half = half_of(kind_x)
		straight = [a, b]
		pts = []
		roll = rng.random()
		kind = "" if kind_x == "avenue" else "jog" if roll < st["jog"] else "arc" if roll < st["jog"] + st["arc"] else ""
		if kind:
			for _ in range(3):
				amount = rng.choice((-1, 1)) * (rng.uniform(6.0, 10.0) if kind == "jog" else rng.uniform(6.0, 11.0))
				cand = _shaped(a, b, kind, amount)
				if _shape_ok([a] + cand + [b], straight, things, specials, half):
					pts = cand
					break
		seed += 1
		cs = CROSS[kind_x]
		m.roads.append({"id": m.nid(), "a": ids[a_k], "b": ids[b_k], "pts": [[round(p[0], 2), round(p[1], 2)] for p in pts],
			"sharp": [], "preset": "street", "w": cs["w"], "lanes": list(cs["lanes"]), "walk": list(cs["walk"]),
			"lamps": cs["lamps"], "cross": [1, 1], "marks": True, "seed": seed})
		polylines.append({"pts": [a] + pts + [b], "half": half})
	# ---- Ausfallstraßen über den Rand (Sackgassen in die Ferne)
	outer = [k for k in m.lattice if (k[0] in (0, m.cols) or k[1] in (0, m.rows)) and ids[k] not in gone]
	rng.shuffle(outer)
	n_spurs = rng.randint(*st["spurs"])
	made = 0
	for k in outer:
		if made >= n_spurs:
			break
		i, j = k
		dirs = []
		if i == 0:
			dirs.append((-1, 0))
		if i == m.cols:
			dirs.append((1, 0))
		if j == 0:
			dirs.append((0, -1))
		if j == m.rows:
			dirs.append((0, 1))
		d = rng.choice(dirs)
		a = pos[k]
		length = rng.uniform(45.0, 75.0)
		b = (round(a[0] + d[0] * length, 2), round(a[1] + d[1] * length, 2))
		line = [a, b]
		if any(_poly_dist((x, z), line) < ROAD_HALF + rad + 2.0 for x, z, rad in things):
			continue
		if any(_seg_hits_rect(a, b, (r[0] + 6, r[1] + 6, r[2] - 6, r[3] - 6)) for r in m.annex_rects):
			continue
		if any(min(_seg_dist(q, a, b) for q in pl["pts"]) < 4.0 and pl["pts"][0] != a and pl["pts"][-1] != a for pl in polylines):
			continue
		if any(_rect_poly_dist(r, line) < ROAD_HALF + 1.0 for r in specials):
			continue
		if gz and _seg_hits_rect(a, b, _gorge_rect(m, gz)):
			continue
		nid = m.nid()
		m.nodes.append({"id": nid, "p": [b[0], b[1]]})
		seed += 1
		cs = CROSS["street"]
		m.roads.append({"id": m.nid(), "a": ids[k], "b": nid, "pts": [], "sharp": [], "preset": "street", "w": cs["w"],
			"lanes": list(cs["lanes"]), "walk": list(cs["walk"]), "lamps": cs["lamps"], "cross": [1, 1], "marks": True,
			"seed": seed})
		polylines.append({"pts": line, "half": ROAD_HALF})
		made += 1
	m.polylines = polylines
	m.void_rects = [_gorge_rect(m, gz)] if gz else []
	# ---- Häuser an jedem Straßenstück
	if m.fill_params is not None:
		_houses_along(m, rng, polylines, things, m.fill_params)
	# ---- Flächen: Parks und Gärten
	m.faces = []
	for (bi, bj) in sorted(m.block_district):
		c = m.block_center(bi, bj, 0.0)
		near = any(math.hypot(x - c[0], z - c[2]) < 12.0 for x, z, _ in things)
		if (bi, bj) in m.plazas:
			if rng.random() < st["park"] and not near:
				m.faces.append({"id": m.nid(), "at": [c[0], c[2]], "fill": "grass"})
		elif rng.random() < st["garden"]:
			m.faces.append({"id": m.nid(), "at": [c[0], c[2]], "fill": "grass"})
	# ---- Spielfeld: alles, was gebaut ist, plus Rand
	ext = 0.0
	for pl in polylines:
		for p in pl["pts"]:
			ext = max(ext, abs(p[0]), abs(p[1]))
	for h in m.houses:
		r = m._rect(h)
		ext = max(ext, abs(r[0]), abs(r[1]), abs(r[2]), abs(r[3]))
	m.map_size = round(min(2 * (ext + 24.0), 2 * T_HALF - 12.0), 1)


def _gorge_rect(m, gz):
	"""Die Schlucht samt Randstreifen (keine Häuser, keine Deko): zwischen den Gehweg-Hinterkanten der Randstraßen."""
	lo, hi = gz["line"] + ROAD_HALF, gz["line"] + gz["gap"] - ROAD_HALF
	big = 2000.0
	return (-big, lo, big, hi) if gz["axis"] == "row" else (lo, -big, hi, big)


def _block_of(m, x, z):
	"""(bi, bj) des Gitterblocks unter (x, z), None außerhalb des Gitters."""
	if not (m.xs[0] < x < m.xs[-1] and m.zs[0] < z < m.zs[-1]):
		return None
	bi = max(k for k in range(m.cols) if m.xs[k] <= x)
	bj = max(k for k in range(m.rows) if m.zs[k] <= z)
	return (bi, bj)


def _nearest_block(m, x, z):
	bi = min(max(int(sum(1 for v in m.xs[1:-1] if v <= x)), 0), m.cols - 1)
	bj = min(max(int(sum(1 for v in m.zs[1:-1] if v <= z)), 0), m.rows - 1)
	return (bi, bj)


def _beyond_gorge(m, x, z):
	gz = m.gorge
	if not gz:
		return False
	c = z if gz["axis"] == "row" else x
	return c > gz["line"] + gz["gap"] / 2


def _houses_along(m, rng, polylines, things, fp):
	district, dense, types, rim = fp["district"], fp["dense"], fp["types"], fp["rim"]
	low = fp["floors"][1] <= 3   # die Mission will flach bauen (Mond, Station): ihre Etagen statt des Viertel-Profils
	across = m.recipe.get("across")
	rects = [m._rect(h) for h in m.houses]
	order = list(range(len(polylines)))
	rng.shuffle(order)
	for idx in order:
		pl = polylines[idx]["pts"]
		front = polylines[idx]["half"] + 0.5
		for k in range(len(pl) - 1):
			a, b = pl[k], pl[k + 1]
			dx, dz = b[0] - a[0], b[1] - a[1]
			ln = math.hypot(dx, dz)
			if ln < 9.0:
				continue
			tx, tz = dx / ln, dz / ln
			for sgn in (1, -1):
				nx, nz = -tz * sgn, tx * sgn
				if abs(nx) >= abs(nz):
					ax, az = (1.0 if nx > 0 else -1.0), 0.0
				else:
					ax, az = 0.0, (1.0 if nz > 0 else -1.0)
				side = {(0.0, 1.0): 2, (1.0, 0.0): 3, (0.0, -1.0): 0, (-1.0, 0.0): 1}[(ax, az)]
				s = 0.0
				while s < ln - 6.0:
					mx0, mz0 = a[0] + tx * s, a[1] + tz * s
					blk0 = _block_of(m, mx0 + ax * 15, mz0 + az * 15)
					bb0 = blk0 if blk0 is not None else _nearest_block(m, mx0, mz0)
					dist = district(*bb0) if callable(district) else district
					if across and _beyond_gorge(m, mx0 + ax * 15, mz0 + az * 15):
						dist = across
					prof = PROFILES.get(dist, PROFILES["zentrum"])
					w = min(rng.uniform(*prof["w"]), ln - s)
					if w < 6.0:
						break
					d = rng.uniform(*prof["d"])
					mx, mz = a[0] + tx * (s + w / 2), a[1] + tz * (s + w / 2)
					placed = False
					for push in (0.0, 1.5, 3.0, 5.0):
						cx = mx + ax * (front + d / 2 + push)
						cz = mz + az * (front + d / 2 + push)
						r = _rect_of((cx, cz), side, w, d)
						blk = _block_of(m, cx, cz)
						if blk is None and not rim:
							break
						if blk is not None and blk in m.plazas:
							break
						if any(_overlap(r, v, 0.0) for v in m.void_rects):
							break
						if any(_rect_poly_dist(r, pp["pts"]) < pp["half"] + 0.2 for pp in polylines):
							continue
						if any(_overlap(r, o) for o in rects):
							break
						if any(_rect_point_dist(r, (x, z)) < rad + 1.0 for x, z, rad in things):
							break
						if rng.random() > max(dense, 0.6 if blk is None else dense):
							break
						fl = rng.randint(*fp["floors"]) if low else rng.randint(*prof["floors"])
						t = rng.choice(types) if types and rng.random() < 0.15 else ""
						h = m._house([round(cx, 2), round(cz, 2)], side, round(w, 1), round(d, 1), fl, "", t, dist)
						m.gen_ids.add(h["id"])
						rects.append(r)
						placed = True
						break
					s += (w + rng.uniform(0.5, 3.0)) if placed else 4.0


# ======================================================================================================================
#  Gelände
# ======================================================================================================================

def heights(m):
	"""Höhenfeld (167 x 167, Zeilen entlang x) für die Mission oder None für flach."""
	rng = random.Random("terrain:" + m.layout_seed)
	kind = m.terrain
	feats = []
	span = max(abs(m.xs[0]), abs(m.xs[-1]), abs(m.zs[0]), abs(m.zs[-1]))
	if kind == "huegel":
		for _ in range(rng.randint(3, 5)):
			feats.append(("g", rng.uniform(-span, span), rng.uniform(-span, span), rng.uniform(4.0, 9.0) *
				rng.choice((1, 1, -0.6)), rng.uniform(70.0, 130.0)))
	elif kind == "tal":
		ang = rng.uniform(0, math.pi)
		feats.append(("valley", math.cos(ang), math.sin(ang), rng.uniform(6.0, 10.0), rng.uniform(80.0, 140.0)))
		feats.append(("g", rng.uniform(-span, span), rng.uniform(-span, span), rng.uniform(3.0, 5.0), 90.0))
	elif kind == "kamm":
		ang = rng.uniform(0, math.pi)
		feats.append(("valley", math.cos(ang), math.sin(ang), -rng.uniform(5.0, 9.0), rng.uniform(70.0, 120.0)))
	elif kind == "hang":
		ang = rng.uniform(0, 2 * math.pi)
		feats.append(("slope", math.cos(ang), math.sin(ang), rng.uniform(0.04, 0.07), span))
		feats.append(("g", rng.uniform(-span, span), rng.uniform(-span, span), rng.uniform(3.0, 5.0), 100.0))
	elif kind == "krater":
		for _ in range(rng.randint(4, 7)):
			feats.append(("crater", rng.uniform(-span * 1.2, span * 1.2), rng.uniform(-span * 1.2, span * 1.2),
				rng.uniform(2.0, 4.0), rng.uniform(25.0, 60.0)))

	def h_at(x, z):
		v = 0.0
		for f in feats:
			if f[0] == "g":
				_, fx, fz, amp, rad = f
				v += amp * math.exp(-((x - fx) ** 2 + (z - fz) ** 2) / (rad * rad))
			elif f[0] == "valley":
				_, ux, uz, depth, width = f
				dist = abs(-uz * x + ux * z)   # Abstand zur Talachse durch den Ursprung
				v -= depth * math.exp(-(dist * dist) / (width * width))
			elif f[0] == "slope":
				_, ux, uz, grad, sp = f
				v += grad * max(min(ux * x + uz * z, sp * 1.3), -sp * 1.3)
			elif f[0] == "crater":
				_, fx, fz, depth, rad = f
				r = math.hypot(x - fx, z - fz) / rad
				v += -depth * math.exp(-(r * r) * 2.5) + depth * 0.45 * math.exp(-((r - 1.0) ** 2) * 12.0)
		return v

	gz = getattr(m, "gorge", None)

	def carved(x, z):
		v = h_at(x, z)
		if not gz:
			return v
		row = gz["axis"] == "row"
		c = z if row else x
		lo, hi = gz["line"] + ROAD_HALF + 0.5, gz["line"] + gz["gap"] - ROAD_HALF - 0.5
		mid = h_at(x, gz["line"] + gz["gap"] / 2) if row else h_at(gz["line"] + gz["gap"] / 2, z)
		if lo < c < hi:
			return mid - GORGE_DEPTH
		dist = max(lo - c, c - hi, 0.0)
		wt = 1.0 if dist < 14.0 else max(0.0, 1.0 - (dist - 14.0) / 22.0)
		return v + (mid - v) * wt   # beide Ränder auf derselben Höhe: die Brücke liegt eben

	if not feats and not gz:
		return None
	vals = []
	for iz in range(T_SIZE):
		z = -T_HALF + iz * T_CELL
		for ix in range(T_SIZE):
			x = -T_HALF + ix * T_CELL
			vals.append(carved(x, z))
	base = sample(vals, 0.0, 0.0)
	vals = [v - base for v in vals]   # Stadtmitte auf Höhe 0
	return vals


def heights_from(feats):
	"""Gelände einer HANDGEBAUTEN Karte: jede Erhebung und Senke steht in der Kartendatei. Arten:
	("hill", x, z, Höhe, Radius) – Kuppe (negative Höhe = Mulde); ("ridge", x0, z0, x1, z1, Höhe, Breite) – Kamm/Tal entlang einer
	Strecke; ("slope", ux, uz, Steigung, bis) – schiefe Ebene; ("cut", x0, z0, x1, z1, Tiefe) – Schlucht mit senkrechten
	Wänden im Rechteck; ("crater", x, z, Tiefe, Radius). Leere Liste = flach."""
	if not feats:
		return None

	def h_at(x, z):
		v = 0.0
		for f in feats:
			k = f[0]
			if k == "hill":
				_, fx, fz, amp, rad = f
				v += amp * math.exp(-((x - fx) ** 2 + (z - fz) ** 2) / (rad * rad))
			elif k == "ridge":
				_, x0, z0, x1, z1, amp, width = f
				d = _seg_dist((x, z), (x0, z0), (x1, z1))
				v += amp * math.exp(-(d * d) / (width * width))
			elif k == "slope":
				_, ux, uz, grad, lim = f
				v += grad * max(min(ux * x + uz * z, lim), -lim)
			elif k == "crater":
				_, fx, fz, depth, rad = f
				r = math.hypot(x - fx, z - fz) / rad
				v += -depth * math.exp(-(r * r) * 2.5) + depth * 0.45 * math.exp(-((r - 1.0) ** 2) * 12.0)
		for f in feats:
			if f[0] == "cut":
				_, x0, z0, x1, z1, depth = f
				if x0 < x < x1 and z0 < z < z1:
					v -= depth
		return v

	vals = []
	for iz in range(T_SIZE):
		z = -T_HALF + iz * T_CELL
		for ix in range(T_SIZE):
			x = -T_HALF + ix * T_CELL
			vals.append(h_at(x, z))
	return vals


S_CELL = 2.0
S_HALF = 401.5
S_SIZE = 402


def _in_poly(x, z, poly):
	inside = False
	n = len(poly)
	for i in range(n):
		x0, z0 = poly[i]
		x1, z1 = poly[(i + 1) % n]
		if (z0 > z) != (z1 > z) and x < (x1 - x0) * (z - z0) / (z1 - z0) + x0:
			inside = not inside
	return inside


def surface_from(data):
	"""Gemalte Flächen (surface_paint: 2-m-Raster, 0 nichts, 1 Rasen, 2 Wasser) aus den Vielecken der Kartendatei."""
	polys = [(1, p) for p in data.get("grass", [])] + [(2, p) for p in data.get("water", [])]
	if not polys:
		return {}
	cells = bytearray(S_SIZE * S_SIZE)
	for val, poly in polys:
		xs = [p[0] for p in poly]
		zs = [p[1] for p in poly]
		i0 = max(int((min(xs) + S_HALF) // S_CELL), 0)
		i1 = min(int((max(xs) + S_HALF) // S_CELL), S_SIZE - 1)
		j0 = max(int((min(zs) + S_HALF) // S_CELL), 0)
		j1 = min(int((max(zs) + S_HALF) // S_CELL), S_SIZE - 1)
		for j in range(j0, j1 + 1):
			z = -S_HALF + (j + 0.5) * S_CELL
			for i in range(i0, i1 + 1):
				x = -S_HALF + (i + 0.5) * S_CELL
				if _in_poly(x, z, poly):
					cells[j * S_SIZE + i] = val
	return {"cell": S_CELL, "size": S_SIZE, "encoding": "u8-deflate-b64",
		"data": base64.b64encode(zlib.compress(bytes(cells), 9)).decode("ascii")}


def sample(vals, x, z):
	if vals is None:
		return 0.0
	fx = (x + T_HALF) / T_CELL
	fz = (z + T_HALF) / T_CELL
	ix = min(max(int(math.floor(fx)), 0), T_SIZE - 2)
	iz = min(max(int(math.floor(fz)), 0), T_SIZE - 2)
	u, v = min(max(fx - ix, 0.0), 1.0), min(max(fz - iz, 0.0), 1.0)
	a = vals[iz * T_SIZE + ix]
	b = vals[iz * T_SIZE + ix + 1]
	c = vals[(iz + 1) * T_SIZE + ix]
	d = vals[(iz + 1) * T_SIZE + ix + 1]
	return (a * (1 - u) + b * u) * (1 - v) + (c * (1 - u) + d * u) * v


def encode(vals):
	raw = bytearray()
	for v in vals:
		cm = max(-32000, min(32000, int(round(v * 100.0))))
		raw += int(cm).to_bytes(2, "little", signed=True)
	packed = zlib.compress(bytes(raw), 9)
	return {"encoding": "s16cm-deflate-b64", "cell": T_CELL, "size": T_SIZE, "data": base64.b64encode(packed).decode("ascii")}
