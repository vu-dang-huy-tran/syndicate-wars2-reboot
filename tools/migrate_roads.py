"""migrate_roads.py – Missionen auf die BREITEREN STRASSEN umrechnen (Plan „Breitere Fahrbahnen und Gehwege“, Variante B).

Nutzer 2026-10-21: „straßen und gehwege werden breiter, städte und maps anpassen. editor anpassen. häuser bleiben gleich groß“.
Fahrbahn 6 -> 9 m, Gehweg 3,5 -> 5,5 m, Grundstück bleibt 53 m (Rasterstadt: BLOCK_SPACING 66 -> 73, SIDEWALK_SIZE 60 -> 64).

RASTERMISSIONEN (city.base fehlt oder "grid"): je Achse stückweise linear um die nächste Blockmitte g·B (wie
roads/migrate_grid.py aus der Probe):
    |u| <= 26,5 (Grundstück)        -> unverändert (Häuser, Dächer, Etagen bleiben genau getroffen)
    26,5 .. 30   (alter Gehweg)     -> 26,5 .. 32    (neuer Gehweg)
    30 .. 33     (alte halbe Fahrbahn) -> 32 .. 36,5 (neue halbe Fahrbahn)
  Felder wie CitySize._convert (Trupp, Figuren, Streifenpunkte, Zutritt, Gegenstände, Zonen, Zwischensequenzen, Briefing-
  Marken + Kartenmitte, city.props/objects/removed, Untergrund-Schlüssel/Enden/pts/p, Editorkamera) plus
  units[].orders[].steps[].to.pos. y bleibt. Blockschlüssel ("1,-1") und Straßenabschnitte ("x:i:j") zählen Blöcke und
  bleiben. city.terrain liegt auf festem 6-m-Weltraster und wird NICHT verschoben (Bericht nennt es). Marke: city.grid = 73.

FREIE KARTEN (city.base == "freeform"): jede Straße w 6 -> 9, walk 3,5 -> 5,5 (andere Werte: w + 3, walk + 2, begrenzt wie
im Editor). Die Geometrie rechnet das ECHTE Spiel (Godot headless, eingebettetes Skript unten): CityModel -> RoadGeometry
-> GroundIndex, alt und neu. Häuser behalten ihre Größe:
  - Häuser MIT Anker (an einer Straße eingerastet): HouseBuilder.snap_to_anchor auf der neuen Geometrie – genau das, was
    der Editor nach update_road(w, walk) in _resnap tut (gleiche Stelle s, gleiche Seite, Front auf die neue Gehweg-
    Hinterkante, zurückrücken in 0,25-m-Schritten, bis nichts mehr Fahrbahn/Gehweg berührt). ABER nur, wenn das Haus
    heute schon am Einrastpunkt steht (Kontrolle auf der alten Geometrie, 0,3 m), das Einrasten nicht weiter als
    3,5 + 2 m springt, nicht dreht und frei ist – sonst (Kreuzungsnähe, Kringel am Ringknoten, von Hand gerückt) wie ein
    Haus ohne Anker; der Anker bekommt dann den Lotfußpunkt der neuen Hausmitte (wie _place_at_road).
    ANKER-KONTROLLE am Ende: snap_to_anchor muss mit dem neuen Anker die neue Lage (bis snap_trust, gleiche Drehung)
    wiederherstellen; sonst HouseBuilder.anchor_for (Lotfußpunkte aller Straßen in Reichweite), sonst wird das Haus frei
    (anchor {}). Grund: ein Anker auf dem falschen Schenkel einer L-Straße drehte das Haus beim nächsten Straßen-Edit.
  - Häuser OHNE Anker: nur wenn sie jetzt Fahrbahn oder Gehweg berühren, entlang der Türnormale (von der Straße weg)
    zurückschieben, bis der alte Abstand zur Gehweg-Hinterkante wieder da ist (höchstens 3 m). Geht das geradeaus nicht
    bis 12 m (Eckhaus an einer Kreuzung), gewinnt der kürzeste schräge/seitliche Weg.
  - Überlappen danach zwei Häuser, rückt EINES der beiden achsparallel um das kürzeste Stück, das es frei von Straße,
    Gehweg und allen anderen Häusern lässt (Wand an Wand bleibt erlaubt). Was so nicht geht, steht im Bericht
    (Hex-Kennungen).
  Punkte: alles in einem Haus (jede Etage, Dach, Keller) wandert mit dem Haus. Sonst nach der nächsten Straße (alte
  Mittellinie): auf der Fahrbahn gestreckt (0..3 -> 0..4,5), auf dem Gehweg gestreckt (3..6,5 -> 4,5..10), dahinter
  um 3,5 m nach außen, auslaufend bis 10,5 m hinter der alten Gehwegkante (keine Faltung: Abstände werden dort höchstens
  um ein Drittel kürzer). Wendehämmer wie Straßen um den Endknoten (Radius halbe Breite + 3). Landet ein Punkt danach in
  einem Haus, nimmt er die Verschiebung dieses Hauses. Brücken-/Tunnel-pts an ihren End-Häusern bzw. -Eingängen
  wandern starr mit; Kellerkiosks (entrances kind cellar) starr mit ihrem Haus. Marke: city.layout.road_v = 2.

NIE ZWEIMAL: Rastermissionen mit city.grid == 73 und freie Karten mit layout.road_v >= 2 (oder deren Straßen alle schon
w >= 9 haben) werden übersprungen.

AUFRUF (vorher Zip-Sicherung der Missionen – kein Git!):
    python -I tools/migrate_roads.py [--dry-run] [--report-dir DIR] [--godot EXE | --godot-cmd "PRÄFIX"] missions/*.json
  --godot-cmd: Befehlspräfix statt der Godot-Datei, z. B. ein Sperr-Läufer:
    --godot-cmd "python -I C:/.../godot_run.py --timeout 900 --"
  Angehängt werden: --headless --path <Projekt> --script <temporäres Skript>. Freie Karten brauchen Godot; ohne Godot
  werden nur Rastermissionen umgerechnet. Schreibt in place (LF, Tab-Einzug wie MissionData.save_file).
  --selftest prüft die Achsenabbildung.
"""
import argparse
import json
import math
import os
import shutil
import shlex
import subprocess
import sys
import tempfile

# ------------------------------------------------------------------------------------------------------------------
#  ZIELMASSE (Vertrag = roads_plan Variante B)
# ------------------------------------------------------------------------------------------------------------------
OLD_GRID = dict(B=66.0, SW=60.0, S=3.5)
NEW_GRID = dict(B=73.0, SW=64.0, S=5.5)
GRID_MARK_KEY = "grid"          # city.grid = BLOCK_SPACING, für das die Koordinaten gelten (fehlt = 66)
FF_MARK_KEY = "road_v"          # city.layout.road_v = Straßenstandard (fehlt = 1: 6/3,5)
FF_MARK = 2
OLD_W, NEW_W = 6.0, 9.0
OLD_WALK, NEW_WALK = 3.5, 5.5
W_MAX = 30.0                    # city_model.update_road: w 3..30
WALK_MIN, WALK_MAX = 2.0, 8.0   # city_model.WALK_MIN/WALK_MAX
BULB_EXTRA = 3.0                # road_geometry.BULB_EXTRA: Wendehammer = halbe Breite + 3 m
DECAY_FACTOR = 3.0              # hinter der Gehwegkante läuft die Verschiebung über 3 · Δ aus
HOUSE_TOUCH = 0.05              # Punkt gilt als im Haus (Grundriss + so viel)
NEW_HOUSE_TOUCH = 0.3           # nach dem Umrechnen: so nah an einer Wand -> mit dem Haus
PASSAGE_END_REACH = 1.0         # Brücken-/Tunnel-Endpunkt so nah am End-Haus -> starr mit dem Haus
KIOSK_REACH = 6.0               # Kellerkiosk so nah an seinem Haus -> starr mit dem Haus
SNAP_TRUST = 0.3                # Anker-Haus steht heute höchstens so weit vom Einrastpunkt -> Editor-Einrasten benutzen
SNAP_LIMIT = (NEW_W - OLD_W) / 2 + (NEW_WALK - OLD_WALK) + 2.0   # weiter springt ein eingerastetes Haus nicht (3,5 + 2 m)
DEFAULT_GODOT = shutil.which("godot") or "godot"


def r2(v, nd=2):
    return round(float(v) + 0.0, nd) + 0.0


# ------------------------------------------------------------------------------------------------------------------
#  RASTERMISSIONEN
# ------------------------------------------------------------------------------------------------------------------
def axis(v):
    """Alte Weltkoordinate (eine Achse) -> neue: stückweise linear um die nächste Blockmitte."""
    g = round(v / OLD_GRID["B"])
    u = v - g * OLD_GRID["B"]
    a = abs(u)
    lot0 = OLD_GRID["SW"] / 2 - OLD_GRID["S"]
    lot1 = NEW_GRID["SW"] / 2 - NEW_GRID["S"]
    if a <= lot0 + 1e-9:
        a1 = a
    elif a <= OLD_GRID["SW"] / 2:
        a1 = lot1 + (a - lot0) * NEW_GRID["S"] / OLD_GRID["S"]
    else:
        r0 = (OLD_GRID["B"] - OLD_GRID["SW"]) / 2
        r1 = (NEW_GRID["B"] - NEW_GRID["SW"]) / 2
        a1 = NEW_GRID["SW"] / 2 + (a - OLD_GRID["SW"] / 2) * r1 / r0
    return round(g * NEW_GRID["B"] + math.copysign(a1, u), 3) + 0.0


def lst(v):
    return v if isinstance(v, list) else []


def is_num_list(v, n):
    return isinstance(v, list) and len(v) >= n and all(isinstance(x, (int, float)) for x in v[:n])


class GridConverter:
    def __init__(self, data, rep):
        self.d = data
        self.rep = rep
        self.n = 0
        self.moved = []

    def p3(self, e, key, label):
        v = e.get(key)
        if is_num_list(v, 3):
            new = [axis(float(v[0])), v[1], axis(float(v[2]))] + v[3:]
            self._note(label, (v[0], v[2]), (new[0], new[2]))
            e[key] = new

    def p2(self, v, label):
        if is_num_list(v, 2):
            new = [axis(float(v[0])), axis(float(v[1]))] + v[2:]
            self._note(label, (v[0], v[1]), (new[0], new[1]))
            return new
        return v

    def key2(self, k, label):
        parts = str(k).split(",")
        try:
            x, z = float(parts[0]), float(parts[1])
        except (ValueError, IndexError):
            return k
        self._note(label, (x, z), (axis(x), axis(z)))
        return "%.1f,%.1f" % (axis(x), axis(z))

    def _note(self, label, a, b):
        self.n += 1
        self.moved.append((label, (float(a[0]), float(a[1])), (float(b[0]), float(b[1]))))

    def run(self):
        d = self.d
        for k in ("squad", "units", "items", "zones"):
            for i, e in enumerate(lst(d.get(k))):
                if isinstance(e, dict):
                    self.p3(e, "pos", "%s %s" % (k, e.get("id", i)))
        for u in lst(d.get("units")):
            if not isinstance(u, dict):
                continue
            uid = u.get("id", "?")
            pat = u.get("patrol")
            if isinstance(pat, dict):
                for i, pt in enumerate(lst(pat.get("points"))):
                    if isinstance(pt, dict):
                        self.p3(pt, "pos", "patrol %s#%d" % (uid, i))
            acc = u.get("access")
            if isinstance(acc, list):
                for i, e in enumerate(acc):
                    if isinstance(e, list):
                        acc[i] = self.p2(e, "access %s#%d" % (uid, i))
                    elif isinstance(e, dict) and isinstance(e.get("at"), list):
                        e["at"] = self.p2(e["at"], "access %s#%d" % (uid, i))
            for oi, order in enumerate(lst(u.get("orders"))):
                if not isinstance(order, dict):
                    continue
                for si, step in enumerate(lst(order.get("steps"))):
                    if isinstance(step, dict) and isinstance(step.get("to"), dict):
                        self.p3(step["to"], "pos", "order %s#%d.%d" % (uid, oi, si))
        for ci, sc in enumerate(lst(d.get("cutscenes"))):
            if isinstance(sc, dict):
                for si, sh in enumerate(lst(sc.get("shots"))):
                    if isinstance(sh, dict):
                        self.p3(sh, "pos", "shot %s#%d" % (sc.get("id", ci), si))
        br = d.get("brief")
        if isinstance(br, dict):
            for i, m in enumerate(lst(br.get("markers"))):
                if isinstance(m, dict):
                    self.p3(m, "pos", "brief marker %s" % m.get("id", i))
            mp = br.get("map")
            if isinstance(mp, dict) and isinstance(mp.get("center"), list):
                mp["center"] = self.p2(mp["center"], "brief map center")
        city = d.get("city")
        if isinstance(city, dict):
            for k in ("props", "objects", "removed"):
                for i, e in enumerate(lst(city.get(k))):
                    if isinstance(e, dict):
                        self.p3(e, "pos", "city.%s %s" % (k, e.get("id", i)))
            ug = city.get("underground")
            if isinstance(ug, dict):
                for tk in ("houses", "sealed"):
                    t = ug.get(tk)
                    if isinstance(t, dict):
                        ug[tk] = {self.key2(k, "underground.%s %s" % (tk, k)): v for k, v in t.items()}
                for lk in ("tunnels", "bridges", "entrances"):
                    for i, e in enumerate(lst(ug.get(lk))):
                        if not isinstance(e, dict):
                            continue
                        eid = e.get("id", i)
                        for ek in ("a", "b", "to"):
                            end = e.get(ek)
                            if isinstance(end, dict) and "house" in end:
                                h = end["house"]
                                end["house"] = self.key2(h, "%s %s.%s" % (lk, eid, ek)) if isinstance(h, str) \
                                    else self.p2(h, "%s %s.%s" % (lk, eid, ek))
                        if isinstance(e.get("pts"), list):
                            e["pts"] = [self.p2(p, "%s %s pts" % (lk, eid)) for p in e["pts"]]
                        if isinstance(e.get("p"), list):
                            e["p"] = self.p2(e["p"], "%s %s p" % (lk, eid))
        ed = d.get("editor")
        if isinstance(ed, dict) and isinstance(ed.get("camera"), dict):
            self.p3(ed["camera"], "pivot", "editor camera")
        return self.n


def convert_grid(d, rep):
    city = d.setdefault("city", {})
    rep.append("Art: Rasterstadt. Blockraster %g -> %g m (Grundstück bleibt 53 m, Gehweg 3,5 -> 5,5 m, Fahrbahn 6 -> 9 m)."
               % (OLD_GRID["B"], NEW_GRID["B"]))
    if city.get("size_blocks"):
        rep.append("Stadtgröße %s x %s Blöcke; die Datei hält Koordinaten der VOLLEN Stadt (CitySize) – umgerechnet "
                   "wird je Block, das verträgt sich mit dem Wahrzeichen-Umzug." % (city["size_blocks"], city["size_blocks"]))
    conv = GridConverter(d, rep)
    n = conv.run()
    city[GRID_MARK_KEY] = NEW_GRID["B"]
    rep.append("Marke: city.%s = %g (nie zweimal umrechnen)." % (GRID_MARK_KEY, NEW_GRID["B"]))
    rep.append("Punkte umgerechnet: %d (Lage im Grundstück bleibt, Gehweg/Fahrbahn gestreckt)." % n)
    big = [(lab, a, b) for lab, a, b in conv.moved if math.hypot(b[0] - a[0], b[1] - a[1]) > 0.005]
    if big:
        rep.append("")
        rep.append("Verschoben (alt -> neu, x|z in m):")
        lot = OLD_GRID["SW"] / 2 - OLD_GRID["S"]
        for lab, a, b in big:
            inside = all(abs(v - round(v / OLD_GRID["B"]) * OLD_GRID["B"]) <= lot + 1e-9 for v in a)
            rep.append("  - %-28s (%8.2f|%8.2f) -> (%8.2f|%8.2f)  Δ %5.2f m  %s" % (
                lab, a[0], a[1], b[0], b[1], math.hypot(b[0] - a[0], b[1] - a[1]),
                "im Grundstück: zur Blockmitte gleich" if inside else "Gehweg/Fahrbahn: gestreckt"))
    terr = city.get("terrain")
    if isinstance(terr, dict) and terr.get("data"):
        rep.append("")
        rep.append("HINWEIS Gelände (city.terrain): liegt auf festem 6-m-Weltraster und wurde NICHT verschoben "
                   "(Plan). Hügel stehen jetzt relativ zu den Blöcken um bis zu g·7 m versetzt.")
        rep.append("  " + terrain_note(terr))
    surf = city.get("surface")
    if isinstance(surf, dict) and surf.get("data"):
        rep.append("WARNUNG city.surface (gemalte Flächen) ist belegt und wurde NICHT umgerechnet – surface_paint.SIZE "
                   "hängt an FLOOR_SIZE (726 -> 803); bitte im Editor neu malen.")
    return n


def terrain_note(terr):
    import base64
    import struct
    import zlib
    try:
        raw = zlib.decompress(base64.b64decode(terr["data"]))
        v = struct.unpack("<%dh" % (len(raw) // 2), raw)
        size = int(terr.get("size", 167))
        cell = float(terr.get("cell", 6.0))
        half = (size - 1) * cell / 2
        nz = [(i % size, i // size, h) for i, h in enumerate(v) if h]
        if not nz:
            return "Gelände ist flach."
        xs = [-half + c[0] * cell for c in nz]
        zs = [-half + c[1] * cell for c in nz]
        return "Gelände: %d Stützpunkte ungleich 0 in x %.0f..%.0f, z %.0f..%.0f, höchstens %.2f m." % (
            len(nz), min(xs), max(xs), min(zs), max(zs), max(abs(c[2]) for c in nz) / 100.0)
    except Exception as exc:  # noqa: BLE001 – Bericht, keine Umrechnung
        return "Gelände nicht lesbar (%s)." % exc


# ------------------------------------------------------------------------------------------------------------------
#  FREIE KARTEN – Godot-Teil (echte Geometrie). Wird in eine temporäre Datei geschrieben und headless ausgeführt.
# ------------------------------------------------------------------------------------------------------------------
GODOT_SCRIPT = r'''extends SceneTree
## migrate_roads.py (eingebettet): misst freie Karten mit der echten Geometrie des Spiels und legt die Häuser neu. Auftrag/
## Ergebnis als JSON-Datei (Umgebung MIGRATE_ROADS_JOB). Schreibt NICHTS an den Missionen – das macht migrate_roads.py.
## Ablauf je Karte: ALT (Mittellinien, Abstände, Einrast-Kontrolle) -> NEU (Straßen breiter) -> Häuser einrasten bzw.
## zurückschieben -> Überlappungen auflösen -> Nachher-Messung.

const CityModel = preload("res://scripts/world/freeform/city_model.gd")
const RoadGeometry = preload("res://scripts/world/freeform/road_geometry.gd")
const GroundIndex = preload("res://scripts/world/freeform/ground_index.gd")
const HouseBuilder = preload("res://scripts/world/freeform/house_builder.gd")

const PUSH_STEP := 0.05
const PUSH_MAX := 30.0
const PUSH_STRAIGHT := 12.0     # so weit geradeaus (gegen die Türnormale) ohne Schrägsuche
const GAP_MAX := 3.0
const OVERLAP_EPS := 0.02       # Wand an Wand (Reihenhaus) ist erlaubt
const RESOLVE_ROUNDS := 24


func _initialize() -> void:
	var job_path := OS.get_environment("MIGRATE_ROADS_JOB")
	var job: Variant = JSON.parse_string(FileAccess.get_file_as_string(job_path))
	if not (job is Dictionary):
		print("MIGRATE_ROADS_GODOT FAIL job %s" % job_path)
		quit(1)
		return
	var out := {}
	for m: Variant in (job as Dictionary).get("missions", []):
		if m is Dictionary:
			out[str(m["key"])] = _measure(m)
	var f := FileAccess.open(str(job["out"]), FileAccess.WRITE)
	f.store_string(JSON.stringify(out))
	f.close()
	print("MIGRATE_ROADS_GODOT DONE %d" % out.size())
	quit()


func _v(p: Vector2) -> Array:
	return [snappedf(p.x, 0.001), snappedf(p.y, 0.001)]


func _pts(line: PackedVector2Array) -> Array:
	var out: Array = []
	for p in line:
		out.append(_v(p))
	return out


func _blocked(idx, p: Vector2) -> bool:
	if idx.is_road(p.x, p.y):
		return true
	return (int(idx.class_at(p.x, p.y)) & 127) == GroundIndex.SIDEWALK


func _perimeter(r: Rect2, step: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var c := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
	for i in 4:
		var a: Vector2 = c[i]
		var b: Vector2 = c[(i + 1) % 4]
		var n := maxi(1, ceili(a.distance_to(b) / step))
		for k in n:
			out.append(a.lerp(b, float(k) / float(n)))
	return out


## [Treffer im Grundriss (Kanten alle 0,25 m knapp innen wie house_builder.EDGE_INSET, Fläche im 1-m-Raster), Abstand der
## Hauskante zum nächsten gesperrten Punkt in 0,05-m-Schritten bis max_gap (-1 = berührt)]
func _clear(idx, r: Rect2, max_gap := GAP_MAX) -> Array:
	var inner := r.grow(-HouseBuilder.EDGE_INSET)
	var hits := 0
	for p in _perimeter(inner, 0.25):
		if _blocked(idx, p):
			hits += 1
	var x := inner.position.x + 0.5
	while x < inner.end.x:
		var z := inner.position.y + 0.5
		while z < inner.end.y:
			if _blocked(idx, Vector2(x, z)):
				hits += 1
			z += 1.0
		x += 1.0
	if hits > 0:
		return [hits, -1.0]
	var k := 0
	while k * 0.05 <= max_gap + 1e-6:
		for p in _perimeter(r.grow(k * 0.05), 0.25):
			if _blocked(idx, p):
				return [0, snappedf(k * 0.05, 0.01)]
		k += 1
	return [0, max_gap]


func _free_at(idx, h: Dictionary, p: Vector2, target: float) -> bool:
	var probe := h.duplicate()
	probe["p"] = p
	var c := _clear(idx, HouseBuilder.rect_of(probe), target + 0.05)
	return int(c[0]) == 0 and float(c[1]) >= target - 0.001


## Kleinster Weg (grob 0,25 m, fein 0,05 m) in Richtung dir, bis das Haus frei ist: [gefunden, Weg]
func _push_dir(idx, h: Dictionary, target: float, dir: Vector2, limit: float) -> Array:
	var p0: Vector2 = h["p"]
	var t := 0.0
	while t < limit - 1e-6:
		t = minf(t + 0.25, limit)
		if _free_at(idx, h, p0 + dir * t, target):
			var fine := maxf(t - 0.25, 0.0)
			while fine < t - 1e-6:
				fine += PUSH_STEP
				if _free_at(idx, h, p0 + dir * fine, target):
					return [true, fine]
			return [true, t]
	return [false, limit]


## Haus von der Straße weg: zuerst gerade gegen die Türnormale (bis PUSH_STRAIGHT). Geht das nicht (Eckhaus an einer
## Kreuzung, Kringel): schräg/seitlich, kürzester Weg gewinnt. [gefunden, Verschiebung, Art]
func _push(idx, h: Dictionary, target: float) -> Array:
	var n3: Vector3 = HouseBuilder.door_normal(h)
	var d0 := Vector2(-n3.x, -n3.z)
	var r0 := _push_dir(idx, h, target, d0, PUSH_MAX)
	if bool(r0[0]) and float(r0[1]) <= PUSH_STRAIGHT:
		return [true, d0 * float(r0[1]), "straight"]
	var best_len := float(r0[1]) if bool(r0[0]) else INF
	var best := d0 * float(r0[1]) if bool(r0[0]) else Vector2.ZERO
	var kind := "straight"
	var s := Vector2(-d0.y, d0.x)
	for dir: Vector2 in [d0 + s, d0 - s, d0 * 2.0 + s, d0 * 2.0 - s, d0 + s * 2.0, d0 - s * 2.0, s, -s]:
		var dn := dir.normalized()
		var r := _push_dir(idx, h, target, dn, minf(best_len, PUSH_MAX))
		if bool(r[0]) and float(r[1]) < best_len - 1e-6:
			best_len = float(r[1])
			best = dn * best_len
			kind = "diagonal"
	return [best_len < INF, best, kind]


func _overlap(a: Rect2, b: Rect2) -> Vector2:
	var ox := minf(a.end.x, b.end.x) - maxf(a.position.x, b.position.x)
	var oz := minf(a.end.y, b.end.y) - maxf(a.position.y, b.position.y)
	return Vector2(ox, oz) if ox > OVERLAP_EPS and oz > OVERLAP_EPS else Vector2.ZERO


func _overlaps_any(model, ids: Array, skip: String, r: Rect2) -> bool:
	for id: String in ids:
		if id != skip and _overlap(r, HouseBuilder.rect_of(model.houses[id])) != Vector2.ZERO:
			return true
	return false


## Überlappende Häuser trennen: je Paar die kürzeste achsparallele Verschiebung EINES der beiden Häuser, die es frei von
## Fahrbahn/Gehweg und allen anderen Häusern lässt. Was nicht geht, landet in der Liste (Bericht).
func _resolve_overlaps(idx, model, ids: Array, res: Dictionary) -> Array:
	var unresolved: Array = []
	var skip := {}
	for round in RESOLVE_ROUNDS:
		var pair: Array = []
		for i in ids.size():
			for j in range(i + 1, ids.size()):
				var key := "%s/%s" % [ids[i], ids[j]]
				if skip.has(key):
					continue
				if _overlap(HouseBuilder.rect_of(model.houses[ids[i]]), HouseBuilder.rect_of(model.houses[ids[j]])) != Vector2.ZERO:
					pair = [ids[i], ids[j], key]
					break
			if not pair.is_empty():
				break
		if pair.is_empty():
			break
		var best_cost := INF
		var best_id := ""
		var best_vec := Vector2.ZERO
		for order: Array in [[pair[0], pair[1]], [pair[1], pair[0]]]:
			var mover: String = order[0]
			var hm: Dictionary = model.houses[mover]
			var rm := HouseBuilder.rect_of(hm)
			var ro := HouseBuilder.rect_of(model.houses[order[1]])
			for v: Vector2 in [Vector2(ro.end.x - rm.position.x + OVERLAP_EPS, 0.0), Vector2(ro.position.x - rm.end.x - OVERLAP_EPS, 0.0),
					Vector2(0.0, ro.end.y - rm.position.y + OVERLAP_EPS), Vector2(0.0, ro.position.y - rm.end.y - OVERLAP_EPS)]:
				var cost := v.length()
				if cost >= best_cost:
					continue
				var probe := hm.duplicate()
				probe["p"] = (hm["p"] as Vector2) + v
				var pr := HouseBuilder.rect_of(probe)
				if int(_clear(idx, pr, 0.0)[0]) > 0 or _overlaps_any(model, ids, mover, pr):
					continue
				best_cost = cost
				best_id = mover
				best_vec = v
		if best_id == "":
			skip[pair[2]] = true
			unresolved.append([pair[0], pair[1]])
			continue
		var h: Dictionary = model.houses[best_id]
		h["p"] = (h["p"] as Vector2) + best_vec
		var e: Dictionary = res["houses"][best_id]
		e["p1"] = _v(h["p"])
		(e.get_or_add("resolved", []) as Array).append([pair[1] if best_id == pair[0] else pair[0], _v(best_vec)])
		if str(e.get("method", "none")) == "none":
			e["method"] = "shift"
		_reanchor(model, h, e)
	return unresolved


## Anker wie house_builder._place_at_road: Lotfußpunkt der HAUSMITTE auf seiner Straße, Seite bleibt
func _reanchor(model, h: Dictionary, e: Dictionary) -> void:
	var an0: Dictionary = h["anchor"]
	if an0.is_empty() or not model.roads.has(str(an0.get("road", ""))):
		return
	var pr: Dictionary = model.line_of(str(an0["road"])).project(h["p"])
	e["anchor1"] = {"road": str(an0["road"]), "s": snappedf(float(pr["s"]), 0.01), "side": int(an0.get("side", 1))}


func _measure(m: Dictionary) -> Dictionary:
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(str(m["path"])))
	if not (raw is Dictionary):
		return {"error": "kein JSON"}
	var city: Dictionary = (raw as Dictionary).get("city", {})
	if not CityModel.is_freeform(city):
		return {"error": "keine freie Karte"}
	var hb = HouseBuilder.new(null, null)
	var res := {"roads": {}, "houses": {}, "nodes": {}}
	# ALT
	var m0 = CityModel.from_city(city)
	var geo0 = RoadGeometry.build(m0)
	RoadGeometry.active = geo0
	var idx0 = GroundIndex.build(geo0, m0)
	GroundIndex.active = idx0
	for id: String in m0.roads:
		res["roads"][id] = {"old": _pts(m0.centerline(id)), "a": str(m0.roads[id]["a"]), "b": str(m0.roads[id]["b"])}
	for id: String in m0.nodes:
		res["nodes"][id] = {"p": _v(m0.nodes[id]["p"]), "degree": m0.degree(id)}
	for id: String in m0.houses:
		var h: Dictionary = m0.houses[id]
		var c := _clear(idx0, HouseBuilder.rect_of(h))
		var e := {"p0": _v(h["p"]), "yaw0": float(h["yaw"]), "hits0": c[0], "gap0": c[1],
			"anchored": not (h["anchor"] as Dictionary).is_empty()}
		if bool(e["anchored"]):
			var s0: Dictionary = hb.snap_to_anchor(m0, geo0, h)
			if s0.has("p"):
				e["resnap0"] = _v(s0["p"])
		res["houses"][id] = e
	# NEU: breitere Straßen
	var m1 = CityModel.from_city(city)
	var widths: Dictionary = m.get("widths", {})
	for id: String in m1.roads:
		var wd: Variant = widths.get(id)
		if wd is Array:
			m1.roads[id]["w"] = float(wd[0])
			m1.roads[id]["walk"] = Vector2(float(wd[1]), float(wd[2]))
	m1.touch()
	var geo1 = RoadGeometry.build(m1)
	RoadGeometry.active = geo1
	var idx1 = GroundIndex.build(geo1, m1)
	GroundIndex.active = idx1
	for id: String in m1.roads:
		if res["roads"].has(id):
			res["roads"][id]["new"] = _pts(m1.centerline(id))
	var ids: Array = m1.houses.keys()
	ids.sort()
	for id: String in ids:
		var h: Dictionary = m1.houses[id]
		var e: Dictionary = res["houses"].get(id, {})
		var c := _clear(idx1, HouseBuilder.rect_of(h))
		e["hits_new"] = c[0]
		e["gap_new"] = c[1]
		var p0: Vector2 = h["p"]
		var snap_ok := false
		if bool(e.get("anchored", false)):
			# Editor-Regel (_resnap -> snap_to_anchor) – aber nur, wenn das Haus heute schon dort steht, wo der Editor es
			# hinrasten würde (sonst wanderte es entlang der Straße), kein Sprung über snap_limit, keine neue Drehung
			# (Kreuzungsnähe, Kringel am Ringknoten). Sonst wie ein Haus ohne Anker zurückschieben.
			var s: Dictionary = hb.snap_to_anchor(m1, geo1, h)
			var why := ""
			if not s.has("p"):
				why = "Anker-Straße fehlt"
			elif not e.has("resnap0") or Vector2(float(e["resnap0"][0]), float(e["resnap0"][1])).distance_to(p0) > float(m.get("snap_trust", 0.3)):
				why = "steht heute nicht am Einrastpunkt"
			elif (s["p"] as Vector2).distance_to(p0) > float(m.get("snap_limit", 5.5)):
				why = "Einrasten spränge %.1f m" % (s["p"] as Vector2).distance_to(p0)
			elif not is_equal_approx(float(s.get("yaw", h["yaw"])), float(h["yaw"])):
				why = "Einrasten drehte das Haus"
			elif not _free_at(idx1, h, s["p"], 0.0):
				why = "Einrastpunkt berührt den Gehweg"
			if why == "":
				snap_ok = true
				e["method"] = "snap"
				e["p1"] = _v(s["p"])
				var an: Variant = s.get("anchor")
				if an is Dictionary and not (an as Dictionary).is_empty():
					e["anchor1"] = {"road": str(an["road"]), "s": float(an["s"]), "side": int(an["side"])}
				e["reason"] = str(s.get("reason", ""))
				h["p"] = s["p"]
			else:
				e["no_snap"] = why
		if not snap_ok:
			if int(c[0]) > 0:
				var target := clampf(float(e.get("gap0", 0.0)), 0.0, GAP_MAX)
				var pushed := _push(idx1, h, target)
				var anchored := bool(e.get("anchored", false))
				e["method"] = ("push_anchor" if anchored else "push") if bool(pushed[0]) else "push_failed"
				e["push"] = snappedf((pushed[1] as Vector2).length(), 0.01)
				e["push_kind"] = str(pushed[2])
				if bool(pushed[0]):
					h["p"] = p0 + (pushed[1] as Vector2)
					e["p1"] = _v(h["p"])
					_reanchor(m1, h, e)
			else:
				e["method"] = "none"
		res["houses"][id] = e
	res["unresolved"] = _resolve_overlaps(idx1, m1, ids, res)
	# ANKER-KONTROLLE (Fixer 2026-10-21): Jedes angelehnte Haus muss mit seinem Anker genau dorthin einrasten, wo es jetzt
	# steht – sonst rückt oder dreht es der Editor beim nächsten Straßen-Edit in der Nähe (_resnap -> snap_to_anchor; dead_end
	# A690 sprang auf den anderen Schenkel der L-Straße, new_mission 8831/F051 drehten sich). Passt der Anker nicht:
	# HouseBuilder.anchor_for (Lotfußpunkte aller Straßen in Reichweite, gleiche Drehung, bis snap_trust), sonst {} = frei.
	var trust := float(m.get("snap_trust", 0.3))
	for id: String in ids:
		var e: Dictionary = res["houses"][id]
		if not bool(e.get("anchored", false)):
			continue
		var probe: Dictionary = (m1.houses[id] as Dictionary).duplicate(true)
		var an1: Variant = e.get("anchor1")
		if an1 is Dictionary and not (an1 as Dictionary).is_empty():
			probe["anchor"] = {"road": str(an1["road"]), "s": float(an1["s"]), "side": int(an1["side"])}
		var got: Dictionary = hb.snap_to_anchor(m1, geo1, probe)
		var fits := got.has("p") and (got["p"] as Vector2).distance_to(probe["p"]) <= trust \
			and absf(angle_difference(deg_to_rad(float(got.get("yaw", 0.0))), deg_to_rad(float(probe["yaw"])))) <= 0.01
		if fits:
			continue
		var fit: Dictionary = hb.anchor_for(m1, geo1, probe, trust)
		e["anchor1"] = {} if fit.is_empty() else {"road": str(fit["road"]), "s": float(fit["s"]), "side": int(fit["side"])}
		e["anchor_fit"] = "free" if fit.is_empty() else "refit"
	for id: String in ids:
		var c := _clear(idx1, HouseBuilder.rect_of(m1.houses[id]))
		res["houses"][id]["hits_after"] = c[0]
		res["houses"][id]["gap_after"] = c[1]
	GroundIndex.active = null
	RoadGeometry.active = null
	return res
'''


def run_godot(jobs, args):
    """jobs: [{key, path, widths}] -> {key: Ergebnis}. Godot über --godot-cmd (Präfix) oder --godot (Datei)."""
    project = os.path.abspath(args.project)
    tmp = tempfile.mkdtemp(prefix="migrate_roads_")
    gd = os.path.join(tmp, "migrate_roads_measure.gd").replace("\\", "/")
    job_path = os.path.join(tmp, "job.json")
    out_path = os.path.join(tmp, "out.json").replace("\\", "/")
    with open(gd, "w", encoding="utf-8", newline="\n") as f:
        f.write(GODOT_SCRIPT)
    with open(job_path, "w", encoding="utf-8") as f:
        json.dump({"missions": jobs, "out": out_path}, f)
    if args.godot_cmd:
        cmd = shlex.split(args.godot_cmd.replace("\\", "/"), posix=True)   # Windows-Pfade: / statt \ (shlex)
    else:
        exe = args.godot or os.environ.get("SW2_GODOT") or DEFAULT_GODOT
        if not os.path.exists(exe):
            raise SystemExit("Godot nicht gefunden (%s) – --godot oder --godot-cmd angeben" % exe)
        cmd = [exe]
    cmd += ["--headless", "--path", project.replace("\\", "/"), "--script", gd]
    env = dict(os.environ)
    env["MIGRATE_ROADS_JOB"] = job_path.replace("\\", "/")
    print("Godot misst %d freie Karte(n) …" % len(jobs), flush=True)
    proc = subprocess.run(cmd, env=env, capture_output=True, text=True, encoding="utf-8", errors="replace")
    errors = [ln for ln in (proc.stdout + proc.stderr).splitlines() if "SCRIPT ERROR" in ln or "Parse Error" in ln]
    if not os.path.exists(out_path):
        tail = "\n".join((proc.stdout + proc.stderr).splitlines()[-40:])
        raise SystemExit("Godot lieferte kein Ergebnis (exit %s):\n%s" % (proc.returncode, tail))
    with open(out_path, encoding="utf-8") as f:
        result = json.load(f)
    if errors:
        print("WARNUNG Godot meldete Fehler:\n  " + "\n  ".join(errors[:10]))
    return result


# ------------------------------------------------------------------------------------------------------------------
#  FREIE KARTEN – Python-Teil (Anwenden + Bericht)
# ------------------------------------------------------------------------------------------------------------------
def v2(a):
    return (float(a[0]), float(a[1]))


def sub(a, b):
    return (a[0] - b[0], a[1] - b[1])


def add(a, b):
    return (a[0] + b[0], a[1] + b[1])


def mul(a, k):
    return (a[0] * k, a[1] * k)


def dot(a, b):
    return a[0] * b[0] + a[1] * b[1]


def ln(a):
    return math.hypot(a[0], a[1])


def new_width(w):
    w = float(w)
    if abs(w - OLD_W) < 0.01:
        return NEW_W
    return min(w + (NEW_W - OLD_W), W_MAX)


def new_walk(walk):
    walk = float(walk)
    if walk <= 0.0:
        return walk
    if abs(walk - OLD_WALK) < 0.01:
        return NEW_WALK
    return min(max(walk + (NEW_WALK - OLD_WALK), WALK_MIN), WALK_MAX)


SIDE_NORMALS = [(0.0, 1.0), (1.0, 0.0), (0.0, -1.0), (-1.0, 0.0)]


def house_rect(h, p=None):
    """Wie HouseBuilder.rect_of / CityModel.house_box: Türwand trägt size.x; (x0, z0, x1, z1)"""
    p = v2(p if p is not None else h["p"])
    size = h.get("size", [8.0, 0.0, 12.0])
    front = min(max(float(size[0]), 3.4), 200.0)
    depth = min(max(float(size[2]), 2.6), 200.0)
    door = h.get("door") if isinstance(h.get("door"), dict) else {}
    side = (int(float(door.get("side", 0))) + int(round(float(h.get("yaw", 0.0)) / 90.0))) % 4
    ex = (front, depth) if side % 2 == 0 else (depth, front)
    return (p[0] - ex[0] / 2, p[1] - ex[1] / 2, p[0] + ex[0] / 2, p[1] + ex[1] / 2)


def rect_has(r, p, grow=0.0):
    return r[0] - grow <= p[0] <= r[2] + grow and r[1] - grow <= p[1] <= r[3] + grow


def rect_dist(r, p):
    dx = max(r[0] - p[0], 0.0, p[0] - r[2])
    dz = max(r[1] - p[1], 0.0, p[1] - r[3])
    return math.hypot(dx, dz)


def rect_overlap(a, b, eps=0.02):
    ox = min(a[2], b[2]) - max(a[0], b[0])
    oz = min(a[3], b[3]) - max(a[1], b[1])
    if ox > eps and oz > eps:
        return (ox, oz)
    return None


class Line:
    def __init__(self, pts):
        self.pts = [v2(p) for p in pts]
        self.cum = [0.0]
        for i in range(1, len(self.pts)):
            self.cum.append(self.cum[-1] + ln(sub(self.pts[i], self.pts[i - 1])))
        self.length = self.cum[-1] if self.cum else 0.0

    def project(self, p):
        best = (1e18, 0.0, self.pts[0], (1.0, 0.0))
        for k in range(len(self.pts) - 1):
            a, b = self.pts[k], self.pts[k + 1]
            ab = sub(b, a)
            l2 = dot(ab, ab)
            t = 0.0 if l2 < 1e-12 else max(0.0, min(1.0, dot(sub(p, a), ab) / l2))
            q = add(a, mul(ab, t))
            d2 = dot(sub(p, q), sub(p, q))
            if d2 < best[0]:
                tl = math.sqrt(l2) if l2 > 0 else 1.0
                best = (d2, self.cum[k] + tl * t, q, (ab[0] / tl, ab[1] / tl) if l2 > 0 else (1.0, 0.0))
        return math.sqrt(best[0]), best[1], best[2], best[3]

    def point_at(self, s):
        if len(self.pts) < 2:
            return self.pts[0]
        s = max(0.0, min(self.length, s))
        for k in range(len(self.pts) - 1):
            if self.cum[k + 1] >= s:
                seg = self.cum[k + 1] - self.cum[k]
                f = 0.0 if seg < 1e-9 else (s - self.cum[k]) / seg
                return add(self.pts[k], mul(sub(self.pts[k + 1], self.pts[k]), f))
        return self.pts[-1]


class FreeformConverter:
    def __init__(self, d, measure, rep):
        self.d = d
        self.city = d["city"]
        self.lay = self.city["layout"]
        self.m = measure
        self.rep = rep
        self.roads = {}
        self.houses = {r["id"]: r for r in lst(self.lay.get("houses")) if isinstance(r, dict)}
        self.delta = {}       # Haus -> (dx, dz)
        self.old_rect = {}
        self.new_rect = {}
        self.points = []      # (Bezeichnung, alt, neu, Regel)
        self.warn = []

    # -------- Straßen
    def widen_roads(self):
        rows = []
        for r in lst(self.lay.get("roads")):
            if not isinstance(r, dict):
                continue
            w0 = float(r.get("w", OLD_W))
            walk0 = r.get("walk", [OLD_WALK, OLD_WALK])
            walk0 = [float(walk0[0]), float(walk0[1])] if is_num_list(walk0, 2) else [OLD_WALK, OLD_WALK]
            w1 = new_width(w0)
            walk1 = [new_walk(walk0[0]), new_walk(walk0[1])]
            r["w"] = w1
            r["walk"] = walk1
            rows.append((r["id"], w0, walk0, w1, walk1))
        return rows

    def build_lines(self, rows):
        mroads = self.m.get("roads", {})
        nodes = self.m.get("nodes", {})
        for rid, w0, walk0, w1, walk1 in rows:
            mr = mroads.get(rid)
            if not mr or not mr.get("old") or not mr.get("new"):
                self.warn.append("Straße %s fehlt in der Godot-Messung – Punkte an ihr nicht umgerechnet" % rid)
                continue
            self.roads[rid] = {
                "old": Line(mr["old"]), "new": Line(mr["new"]), "w0": w0, "walk0": walk0, "w1": w1, "walk1": walk1,
                "deg_a": int(nodes.get(mr.get("a"), {}).get("degree", 2)),
                "deg_b": int(nodes.get(mr.get("b"), {}).get("degree", 2)),
            }

    # -------- Feld für Bodenpunkte außerhalb von Häusern
    def field(self, p):
        best = None
        for rid, r in self.roads.items():
            d, s, q, t = r["old"].project(p)
            if best is None or d < best[0]:
                best = (d, s, q, t, r)
        if best is None:
            return p, "keine Straße"
        d, s, q, t, r = best
        left = (t[1], -t[0])
        side = 1 if dot(sub(p, q), left) >= 0 else -1
        hw0, hw1 = r["w0"] / 2, r["w1"] / 2
        wk0 = r["walk0"][0 if side > 0 else 1]
        wk1 = r["walk1"][0 if side > 0 else 1]
        L0 = r["old"].length
        bulb = (s <= 1e-3 and r["deg_a"] == 1) or (s >= L0 - 1e-3 and r["deg_b"] == 1)
        if bulb:
            hw0 += BULB_EXTRA
            hw1 += BULB_EXTRA
        o0, o1 = hw0 + wk0, hw1 + wk1
        delta = o1 - o0
        if d <= hw0:
            d1 = d * hw1 / hw0 if hw0 > 0 else d
            rule, wgt = "Fahrbahn gestreckt", 1.0
        elif d <= o0:
            d1 = hw1 + (d - hw0) * (wk1 / wk0 if wk0 > 0 else 1.0)
            rule, wgt = "Gehweg gestreckt", 1.0
        else:
            reach = DECAY_FACTOR * delta if delta > 0 else 0.0
            wgt = max(0.0, 1.0 - (d - o0) / reach) if reach > 0 else 0.0
            d1 = d + delta * wgt
            rule = "hinter dem Gehweg nach außen" if wgt > 0 else "weit weg, bleibt"
        if wgt <= 0.0:
            return p, rule
        u = mul(sub(p, q), 1.0 / d) if d > 1e-6 else mul(left, side)
        L1 = r["new"].length
        q1 = r["new"].point_at(s * L1 / L0 if L0 > 1e-9 else 0.0)
        shift = mul(sub(q1, q), wgt)
        new = add(add(q, shift), mul(u, d1))
        return new, rule + (" (Wendehammer)" if bulb else "")

    # -------- Häuser
    def move_houses(self):
        mh = self.m.get("houses", {})
        moved_rows = []
        for hid, h in self.houses.items():
            self.old_rect[hid] = house_rect(h)
            e = mh.get(hid)
            if e is None:
                self.warn.append("Haus %s fehlt in der Godot-Messung – bleibt stehen" % hid)
                self.delta[hid] = (0.0, 0.0)
                continue
            p0 = v2(h["p"])
            method = e.get("method", "none")
            if method in ("snap", "push", "push_anchor", "shift") and e.get("p1"):
                p1 = v2(e["p1"])
            else:
                p1 = p0
            if method == "push_failed":
                self.warn.append("Haus %s: Zurückschieben fand keinen freien Platz (bis 30 m) – bleibt stehen" % hid)
                p1 = p0
            if method == "anchor_lost":
                self.warn.append("Haus %s: Anker-Straße fehlt – bleibt stehen" % hid)
            h["p"] = [r2(p1[0]), r2(p1[1])]
            p1 = v2(h["p"])
            if method in ("snap", "push_anchor", "shift"):
                if e.get("yaw1") is not None and abs(float(e["yaw1"]) - float(h.get("yaw", 0.0))) > 0.01:
                    self.warn.append("Haus %s: Drehung %s -> %s beim Einrasten (Innenpunkte NICHT gedreht)" % (
                        hid, h.get("yaw"), e["yaw1"]))
                    h["yaw"] = float(e["yaw1"])
            # anchor1 {} = frei (Anker-Kontrolle fand keinen, der die Lage wiederherstellt); die Kontrolle gilt auch für
            # Häuser, die nicht bewegt wurden (anchor_fit)
            if isinstance(e.get("anchor1"), dict) and (method in ("snap", "push_anchor", "shift") or e.get("anchor_fit")):
                a1 = e["anchor1"]
                h["anchor"] = {"road": a1["road"], "s": r2(a1["s"]), "side": int(a1["side"])} if a1 else {}
            self.delta[hid] = sub(p1, p0)
            moved_rows.append((hid, method, p0, p1, e))
        cascade = []
        for hid, e in sorted(mh.items()):
            for other, vec in e.get("resolved", []):
                cascade.append((hid, ln(v2(vec)), other))
        for hid, h in self.houses.items():
            self.new_rect[hid] = house_rect(h)
        overlaps = []
        ids = sorted(self.new_rect)
        for i in range(len(ids)):
            for j in range(i + 1, len(ids)):
                ov = rect_overlap(self.new_rect[ids[i]], self.new_rect[ids[j]])
                if ov:
                    overlaps.append((ids[i], ids[j], ov))
        return moved_rows, cascade, overlaps

    def house_of(self, p, rects, grow):
        for hid in sorted(rects):
            if rect_has(rects[hid], p, grow):
                return hid
        return ""

    # -------- Punkte
    def map_point(self, p, label, level=0, house_hint=None):
        p = v2(p)
        if house_hint and house_hint in self.delta:
            new = add(p, self.delta[house_hint])
            rule = "starr mit Haus %s" % house_hint
        else:
            hid = self.house_of(p, self.old_rect, HOUSE_TOUCH)
            if hid:
                new = add(p, self.delta[hid])
                rule = "im Haus %s" % hid
            else:
                new, rule = self.field(p)
                hid2 = self.house_of(new, self.new_rect, NEW_HOUSE_TOUCH)
                if hid2:
                    alt = add(p, self.delta[hid2])
                    if not rect_has(self.new_rect[hid2], alt, 0.0) or rect_has(self.old_rect[hid2], p, NEW_HOUSE_TOUCH):
                        new = alt
                        rule = "neben Haus %s, rückt mit" % hid2
                    else:
                        rule += " – WARNUNG liegt jetzt in Haus %s" % hid2
                        self.warn.append("%s liegt nach dem Umrechnen in Haus %s" % (label, hid2))
        new = (r2(new[0]), r2(new[1]))
        self.points.append((label, p, new, rule, level))
        return new

    def p3(self, e, key, label, house_hint=None):
        v = e.get(key)
        if is_num_list(v, 3):
            level = e.get("level", 0)
            n = self.map_point((v[0], v[2]), label, level, house_hint)
            e[key] = [n[0], v[1], n[1]] + v[3:]
            return n
        return None

    def p2(self, v, label, house_hint=None):
        if is_num_list(v, 2):
            n = self.map_point(v, label, 0, house_hint)
            return [n[0], n[1]] + v[2:]
        return v

    def map_all(self):
        d = self.d
        for k in ("squad", "units", "items", "zones"):
            for i, e in enumerate(lst(d.get(k))):
                if isinstance(e, dict):
                    self.p3(e, "pos", "%s %s" % (k, e.get("id", i)))
        for u in lst(d.get("units")):
            if not isinstance(u, dict):
                continue
            uid = u.get("id", "?")
            pat = u.get("patrol")
            if isinstance(pat, dict):
                for i, pt in enumerate(lst(pat.get("points"))):
                    if isinstance(pt, dict):
                        self.p3(pt, "pos", "patrol %s#%d" % (uid, i))
            acc = u.get("access")
            if isinstance(acc, list):
                for i, e in enumerate(acc):
                    if isinstance(e, list):
                        acc[i] = self.p2(e, "access %s#%d" % (uid, i))
                    elif isinstance(e, dict) and isinstance(e.get("at"), list):
                        hint = e.get("house") if e.get("house") in self.delta else None
                        e["at"] = self.p2(e["at"], "access %s#%d" % (uid, i), hint)
            for oi, order in enumerate(lst(u.get("orders"))):
                if not isinstance(order, dict):
                    continue
                for si, step in enumerate(lst(order.get("steps"))):
                    if isinstance(step, dict) and isinstance(step.get("to"), dict):
                        hint = step["to"].get("house") if step["to"].get("house") in self.delta else None
                        self.p3(step["to"], "pos", "order %s#%d.%d" % (uid, oi, si), hint)
        for ci, sc in enumerate(lst(d.get("cutscenes"))):
            if isinstance(sc, dict):
                for si, sh in enumerate(lst(sc.get("shots"))):
                    if isinstance(sh, dict):
                        self.p3(sh, "pos", "shot %s#%d" % (sc.get("id", ci), si))
        br = d.get("brief")
        if isinstance(br, dict):
            for i, m in enumerate(lst(br.get("markers"))):
                if isinstance(m, dict):
                    self.p3(m, "pos", "brief marker %s" % m.get("id", i))
            mp = br.get("map")
            if isinstance(mp, dict) and isinstance(mp.get("center"), list):
                mp["center"] = self.p2(mp["center"], "brief map center")
        for k in ("props", "objects", "removed"):
            for i, e in enumerate(lst(self.city.get(k))):
                if isinstance(e, dict):
                    self.p3(e, "pos", "city.%s %s" % (k, e.get("id", i)))
        lay = self.lay
        for f in lst(lay.get("faces")):
            if isinstance(f, dict) and is_num_list(f.get("at"), 2):
                f["at"] = self.p2(f["at"], "face %s" % f.get("id", "?"))
        for k in ("lots", "landmarks", "plazas", "skywalks"):
            for e in lst(lay.get(k)):
                if not isinstance(e, dict):
                    continue
                for pk in ("p", "at"):
                    if is_num_list(e.get(pk), 2):
                        e[pk] = self.p2(e[pk], "%s %s %s" % (k, e.get("id", "?"), pk))
                for pk in ("pts", "poly"):
                    if isinstance(e.get(pk), list):
                        e[pk] = [self.p2(p, "%s %s %s" % (k, e.get("id", "?"), pk)) for p in e[pk]]
        # Eingänge vor den Tunneln (Tunnelende am Eingang wandert starr mit dem Eingang)
        ent_delta = {}
        for e in lst(lay.get("entrances")):
            if not isinstance(e, dict) or not is_num_list(e.get("p"), 2):
                continue
            old = v2(e["p"])
            to = e.get("to") if isinstance(e.get("to"), dict) else {}
            hint = None
            h = to.get("house")
            if str(e.get("kind", "")) == "cellar" and h in self.old_rect and rect_dist(self.old_rect[h], old) <= KIOSK_REACH:
                hint = h
            e["p"] = self.p2(e["p"], "entrance %s (%s)" % (e.get("id", "?"), e.get("kind", "")), hint)
            ent_delta[str(e.get("id", ""))] = sub(v2(e["p"]), old)
        for k in ("tunnels", "bridges"):
            for e in lst(lay.get(k)):
                if not isinstance(e, dict) or not isinstance(e.get("pts"), list):
                    continue
                pts = e["pts"]
                ends = [e.get("a") if isinstance(e.get("a"), dict) else {}, e.get("b") if isinstance(e.get("b"), dict) else {}]
                out = []
                for i, p in enumerate(pts):
                    if not is_num_list(p, 2):
                        out.append(p)
                        continue
                    label = "%s %s pts[%d]" % (k[:-1], e.get("id", "?"), i)
                    end = ends[0] if i == 0 else (ends[1] if i == len(pts) - 1 else {})
                    hint = None
                    h = end.get("house")
                    if h in self.old_rect and rect_dist(self.old_rect[h], v2(p)) <= PASSAGE_END_REACH:
                        hint = h
                    ent = end.get("entrance")
                    if ent is not None and str(ent) in ent_delta:
                        dlt = ent_delta[str(ent)]
                        n = (r2(p[0] + dlt[0]), r2(p[1] + dlt[1]))
                        self.points.append((label, v2(p), n, "starr mit Eingang %s" % ent, 0))
                        out.append([n[0], n[1]] + p[2:])
                        continue
                    out.append(self.p2(p, label, hint))
                e["pts"] = out

    # -------- Ablauf + Bericht
    def run(self):
        rep = self.rep
        rows = self.widen_roads()
        self.build_lines(rows)
        moved_rows, cascade, overlaps = self.move_houses()
        self.map_all()
        self.lay[FF_MARK_KEY] = FF_MARK
        rep.append("Art: freie Karte. Straßen: %d, Häuser: %d (mit Anker %d)." % (
            len(rows), len(self.houses), sum(1 for h in self.houses.values() if h.get("anchor"))))
        for rid, w0, walk0, w1, walk1 in rows:
            rep.append("  Straße %s: Fahrbahn %g -> %g m, Gehweg %g/%g -> %g/%g m" % (
                rid, w0, w1, walk0[0], walk0[1], walk1[0], walk1[1]))
        # Häuser
        mh = self.m.get("houses", {})
        mv = [r for r in moved_rows if ln(sub(r[3], r[2])) > 0.005]
        rep.append("")
        rep.append("Häuser verschoben: %d von %d (Größe unverändert)." % (len(mv), len(self.houses)))
        for hid, method, p0, p1, e in sorted(moved_rows, key=lambda r: r[0]):
            dd = sub(p1, p0)
            if ln(dd) <= 0.005:
                continue
            a1 = e.get("anchor1") or {}
            if method == "snap":
                how = "neu eingerastet wie im Editor (Anker %s, s %.2f, Seite %+d)" % (
                    a1.get("road", "?"), float(a1.get("s", 0.0)), int(a1.get("side", 0)))
            elif method in ("push", "push_anchor"):
                how = "%s zurückgeschoben (%.2f m), Ziel-Abstand %.2f m" % (
                    "SCHRÄG (Eckhaus: gerade ging nicht)" if e.get("push_kind") == "diagonal" else "entlang der Türnormale",
                    float(e.get("push", 0.0)), max(0.0, float(e.get("gap0", 0.0))))
                if method == "push_anchor":
                    how += ", Anker %s s %.2f (nicht eingerastet: %s)" % (
                        a1.get("road", "?"), float(a1.get("s", 0.0)), e.get("no_snap", "?"))
            elif method == "shift":
                how = "nur seitlich gerückt (Überlappung)"
            else:
                how = method
            for other, vec in e.get("resolved", []):
                how += "; danach %.2f m seitlich (%+.2f|%+.2f) wegen Überlappung mit %s" % (
                    ln(v2(vec)), float(vec[0]), float(vec[1]), other)
            rep.append("  - %s: (%7.2f|%7.2f) -> (%7.2f|%7.2f), %.2f m · %s · Abstand zum Gehweg vorher %s, nachher %s%s" % (
                hid, p0[0], p0[1], p1[0], p1[1], ln(dd), how, fmt_gap(e.get("gap0")), fmt_gap(e.get("gap_after")),
                (" · Editor: " + e["reason"]) if e.get("reason") else ""))
        fit = sorted((hid, e["anchor_fit"], e.get("anchor1") or {}) for hid, e in mh.items() if e.get("anchor_fit"))
        rep.append("Anker-Kontrolle (Einrasten muss die neue Lage wiederherstellen): %s" % (
            "; ".join(("%s frei (kein passender Anker)" % hid) if kind == "free" else
                      ("%s neu: %s s %.2f Seite %+d" % (hid, a.get("road", "?"), float(a.get("s", 0.0)), int(a.get("side", 0))))
                      for hid, kind, a in fit) if fit else "alle passen"))
        still = [hid for hid, e in mh.items() if int(e.get("hits_after", 0)) > 0]
        rep.append("Häuser auf Fahrbahn/Gehweg nach dem Umrechnen (Godot-Messung): %s" % (", ".join(still) if still else "keine"))
        rep.append("Überlappungen nach dem Zurückschieben aufgelöst: %s" % (
            "; ".join("%s rückt %.2f m (wegen %s)" % c for c in cascade) if cascade else "keine nötig"))
        rep.append("Überlappende Häuser (übrig): %s" % ("; ".join("%s/%s (%.2f x %.2f m)" % (a, b, o[0], o[1]) for a, b, o in overlaps)
                                                       if overlaps else "keine"))
        res0 = [(hid, ln(sub(v2(e["resnap0"]), v2(e["p0"])))) for hid, e in mh.items() if e.get("resnap0")]
        off = [(hid, x) for hid, x in res0 if x > 0.3]
        if res0:
            rep.append("Kontrolle Einrasten auf der ALTEN Geometrie: %d Anker-Häuser, %d weichen > 0,3 m ab%s" % (
                len(res0), len(off), (" (" + ", ".join("%s %.2f m" % o for o in off) + ")") if off else ""))
        # Punkte
        moved_pts = [p for p in self.points if ln(sub(p[2], p[1])) > 0.005]
        rep.append("")
        rep.append("Punkte geprüft: %d, verschoben: %d." % (len(self.points), len(moved_pts)))
        for label, a, b, rule, level in moved_pts:
            rep.append("  - %-30s (%8.2f|%8.2f) -> (%8.2f|%8.2f)  Δ %5.2f m  %s%s" % (
                label, a[0], a[1], b[0], b[1], ln(sub(b, a)), rule, ("  [Ebene %s]" % level) if level not in (0, 0.0) else ""))
        if self.warn:
            rep.append("")
            rep.extend("WARNUNG " + w for w in self.warn)
        return {"houses_moved": len(mv), "cascade": len(cascade), "overlaps": overlaps, "points": len(moved_pts),
                "touching_after": still, "warnings": len(self.warn)}


def fmt_gap(g):
    if g is None:
        return "?"
    g = float(g)
    if g < 0:
        return "berührt"
    if g >= 3.0:
        return "≥ 3 m"
    return "%.2f m" % g


# ------------------------------------------------------------------------------------------------------------------
#  DATEIEN
# ------------------------------------------------------------------------------------------------------------------
def read_json(path):
    with open(path, "rb") as f:
        raw = f.read()
    return json.loads(raw.decode("utf-8-sig")), raw.endswith(b"\n")


def write_json(path, data, trailing_nl):
    text = json.dumps(data, indent="\t", ensure_ascii=False)
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        f.write(text + ("\n" if trailing_nl else ""))


def is_freeform(d):
    c = d.get("city")
    return isinstance(c, dict) and c.get("base") == "freeform"


def already_done(d):
    city = d.get("city") if isinstance(d.get("city"), dict) else {}
    if is_freeform(d):
        lay = city.get("layout") if isinstance(city.get("layout"), dict) else {}
        if int(float(lay.get(FF_MARK_KEY, 1))) >= FF_MARK:
            return "layout.%s = %s" % (FF_MARK_KEY, lay.get(FF_MARK_KEY))
        roads = [r for r in lst(lay.get("roads")) if isinstance(r, dict)]
        if roads and all(float(r.get("w", OLD_W)) >= NEW_W - 0.01 for r in roads):
            return "alle Straßen schon >= %g m" % NEW_W
        return ""
    g = city.get(GRID_MARK_KEY)
    if g is not None and abs(float(g) - NEW_GRID["B"]) < 0.01:
        return "city.%s = %s" % (GRID_MARK_KEY, g)
    return ""


def main():
    ap = argparse.ArgumentParser(description="Missionen auf Fahrbahn 9 m / Gehweg 5,5 m umrechnen (Variante B)")
    ap.add_argument("files", nargs="*")
    ap.add_argument("--dry-run", action="store_true", help="nichts schreiben, nur Bericht")
    ap.add_argument("--report-dir", default="", help="je Mission <name>.txt (deutsch) hierhin")
    ap.add_argument("--godot", default="", help="Godot-Datei (Vorgabe: SW2_GODOT oder %s)" % DEFAULT_GODOT)
    ap.add_argument("--godot-cmd", default="", help="Befehlspräfix statt --godot (z. B. ein Sperr-Läufer)")
    ap.add_argument("--project", default=os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
    ap.add_argument("--selftest", action="store_true")
    args = ap.parse_args()
    if args.selftest:
        for v in (0.0, 20.5, 26.5, 28.0, 30.0, 31.5, 33.0, 350.5, 108.0, 152.5, -0.74, -33.0, 66.0 * 5 + 26.5):
            print("%8.3f -> %8.3f" % (v, axis(v)))
        return
    sys.stdout.reconfigure(encoding="utf-8")
    todo, ff_jobs, reports, summary = [], [], {}, []
    for path in args.files:
        d, nl = read_json(path)
        name = os.path.basename(path)
        done = already_done(d)
        if done:
            print("übersprungen (schon umgerechnet: %s): %s" % (done, name))
            summary.append((name, "übersprungen", done))
            continue
        todo.append((path, name, d, nl))
        if is_freeform(d):
            widths = {}
            for r in lst(d["city"]["layout"].get("roads")):
                if isinstance(r, dict):
                    walk = r.get("walk", [OLD_WALK, OLD_WALK])
                    walk = walk if is_num_list(walk, 2) else [OLD_WALK, OLD_WALK]
                    widths[str(r.get("id"))] = [new_width(r.get("w", OLD_W)), new_walk(walk[0]), new_walk(walk[1])]
            ff_jobs.append({"key": name, "path": os.path.abspath(path).replace("\\", "/"), "widths": widths,
                            "snap_limit": SNAP_LIMIT, "snap_trust": SNAP_TRUST})
    measures = run_godot(ff_jobs, args) if ff_jobs else {}
    for path, name, d, nl in todo:
        rep = ["UMRECHNUNG %s – breitere Straßen (Fahrbahn 9 m, Gehweg 5,5 m, Häuser gleich groß)" % name, ""]
        if is_freeform(d):
            m = measures.get(name)
            if not m or m.get("error"):
                print("FEHLER %s: keine Godot-Messung (%s) – nicht umgerechnet" % (name, (m or {}).get("error", "fehlt")))
                summary.append((name, "FEHLER", "keine Messung"))
                continue
            stats = FreeformConverter(d, m, rep).run()
            summary.append((name, "frei", "%d Häuser verschoben (%d davon seitlich wegen Überlappung), %d Punkte, Überlappungen %s, auf Gehweg %s, "
                            "Warnungen %d" % (stats["houses_moved"], stats["cascade"], stats["points"],
                                              ["%s/%s" % (a, b) for a, b, _ in stats["overlaps"]] or "keine",
                                              stats["touching_after"] or "keine", stats["warnings"])))
        else:
            n = convert_grid(d, rep)
            summary.append((name, "Raster", "%d Punkte" % n))
        reports[name] = "\n".join(rep) + "\n"
        if not args.dry_run:
            write_json(path, d, nl)
        if args.report_dir:
            os.makedirs(args.report_dir, exist_ok=True)
            with open(os.path.join(args.report_dir, os.path.splitext(name)[0] + ".txt"), "w", encoding="utf-8") as f:
                f.write(reports[name])
    print()
    for name, kind, text in summary:
        print("%-28s %-12s %s" % (name, kind, text))
    if args.dry_run:
        print("(Probelauf – nichts geschrieben)")


if __name__ == "__main__":
    main()
