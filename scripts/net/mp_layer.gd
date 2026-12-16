extends RefCounted
## mp_layer.gd – DIE MP-EBENE IM MISSIONSFORMAT LESEN (Versus 0.9 (E1) (2026-11-22); Vertrag scratchpad e1/VERTRAG.md 6.2).
## Eine Versus-Karte (missions/mp/*.json, Format sw2-mission) trägt neben der Stadt den Schlüssel "mp":
##   {"v": 1, "players": {"min": 2, "max": 2},
##    "slots": [{"id": 1, "team": "A", "start": [{"pos": [x, y, z], "yaw": Grad, "level": 0} × 4], "pads": [[x, y, z] …]}, …],
##    "modes": ["elimination"], "defaults": {"mode", "time", "city"}, "markers": {"zone", "case", "north", "drop"}}
## level ist ÖFFENTLICH (0 = Straße/Erdgeschoss, -1/-2 Keller) und wird hier über Levels.from_public intern. pads und markers
## werden in E1 nur mitgelesen (E3/E4). MissionData.normalize übernimmt "mp" unverändert (mission_data.gd bleibt unberührt).
##
## PARTEIEN + GEFUEHL (E2) (2026-11-23): FORMAT v2 (Vertrag scratchpad e2/VERTRAG.md 3.1/3.2, KONZEPT 8.1) – v1 bleibt lesbar:
##   {"v": 2, "players": {"min", "max"}, "bases": [{"id", "start": [4 × {"pos", "yaw", "level"}], "pads": [[x, y, z] …]}],
##    "seating": {"1v1": [b0, b1], "2v2": […], "2v2_adj", "2v2_diag", "1v2", "1v3", "ffa3", "ffa4", "1v1v2", "rotate": true},
##    "ffa": bool, "modes", "defaults", "markers", "ai": {"marks", "prefs", "baked"}}
## Eine BASIS hat keine Teamzuordnung mehr: welches Team auf welcher Basis beginnt, rechnet die Sitzung (seating + Basendrehung).
## seating-Werte = Basis-Indizes in Team-Reihenfolge; fehlende Schlüssel → die ersten n Basen. players zählt belegte Plätze
## (Menschen + CPU). v1 wird gelesen als: bases = slots, players wie angegeben (Vorgabe 2–2), seating leer, ffa false, ai {}.
##
## Nur statisch, kein Knoten, kein class_name. Geladen NUR per load() und nur in Versus-Zweigen (A22); net_maps.gd darf es
## seit E2 per load() lesen (Basenzahl, ffa, supports). Ohne Sitzung und im Koop lädt es niemand (Invariante E1).
##
## E4a (2026-11-23), Vertrag scratchpad e4/VERTRAG.md 5.2/5.3/5.6/7.6: requires(mission) (mp.requires, z. B. ["factions_neutral"] auf
## SANCTUM ISLAND) und ai_marks(mission) (mp.ai.marks, Format 5.2) – NUR für Lobby und Prüfung; map_reader liest mp.ai selbst aus dem
## Missions-Dictionary. Reihenfolge der Aufteilungen wie die Kartenzeile 5.6: Zwei-Team-Aufteilungen, dann FFA3 · FFA4 · 1V1V2.

const Levels = preload("res://scripts/world/levels.gd")

const KEY := "mp"
const VERSION := 2                   # liest 1 und 2
const AGENTS := 4                    # Startpunkte je Basis (ein Trupp)
const PLAYERS_DEFAULT := Vector2i(2, 2)
const MAX_SEATS := 4                 # Plätze der Lobby (v2-Vorgabe players.max = min(4, 2 × Basen))
## Aufteilungen in fester Reihenfolge (supports) mit Platzzahlen je Team aufsteigend (split_key). E4a (2026-11-23): 1v1v2 zuletzt
## (Kartenzeile 5.6 „… · FFA3 · FFA4 · 1V1V2“) – split_key sucht nur nach Inhalt, die Reihenfolge ändert dort nichts
const SPLITS := ["1v1", "2v2", "1v2", "1v3", "ffa3", "ffa4", "1v1v2"]
## E4a (2026-11-23): Grenzen für requires/ai_marks (nur Lobby und Prüfung – kaputte Teile fallen weg)
const REQUIRES_MAX := 8              # Einträge in mp.requires
const REQUIRE_LEN := 32              # Zeichen je Eintrag
const MARKS_MAX := 64                # Marken in mp.ai.marks
const SPLIT_SIZES := {
	"1v1": [1, 1], "2v2": [2, 2], "1v2": [1, 2], "1v3": [1, 3],
	"1v1v2": [1, 1, 2], "ffa3": [1, 1, 1], "ffa4": [1, 1, 1, 1],
}


## Geprüfte mp-Ebene (Kopie, v1 ODER v2) oder {}: Dictionary mit mindestens zwei Basen (v1: Plätzen), jede mit mindestens
## einem Startpunkt samt Lage [x, y, z]. Kaputte Teile machen die ganze Ebene ungültig – dann nimmt main die Startformel
## ohne mp-Ebene.
static func of(mission: Dictionary) -> Dictionary:
	var raw: Variant = mission.get(KEY)
	if not (raw is Dictionary):
		return {}
	var mp: Dictionary = raw
	var ver := _version_of(mp)
	if ver == 0:
		return {}
	var list: Variant = mp.get("bases" if ver >= 2 else "slots")
	if not (list is Array) or (list as Array).size() < 2:
		return {}
	for base: Variant in (list as Array):
		if not (base is Dictionary) or _starts_of(base as Dictionary).is_empty():
			return {}
	return mp.duplicate(true)


## PARTEIEN + GEFUEHL (E2): Fassung der gültigen mp-Ebene (1 oder 2); 0 ohne bzw. ungültig
static func version(mission: Dictionary) -> int:
	var mp := of(mission)
	return _version_of(mp) if not mp.is_empty() else 0


## Modi der Karte (["elimination"] …), [] ohne mp-Ebene
static func modes(mission: Dictionary) -> Array:
	var mp := of(mission)
	var out: Array = []
	var raw: Variant = mp.get("modes", [])
	if raw is Array:
		for m: Variant in (raw as Array):
			if (m is String or m is StringName) and not out.has(str(m)):
				out.append(str(m))
	return out


## Spielerzahl (min, max) der Karte = belegte Plätze (Menschen + CPU); ohne mp-Ebene oder kaputt (2, 2). v1 ohne Angabe 2–2,
## v2 ohne Angabe (2, min(4, 2 × Basen)).
static func players(mission: Dictionary) -> Vector2i:
	var mp := of(mission)
	if mp.is_empty():
		return PLAYERS_DEFAULT
	var fallback := PLAYERS_DEFAULT
	if _version_of(mp) >= 2:
		fallback = Vector2i(2, mini(MAX_SEATS, 2 * _bases_of(mp).size()))
	var raw: Variant = mp.get("players")
	if not (raw is Dictionary):
		return fallback
	var lo: Variant = (raw as Dictionary).get("min", fallback.x)
	var hi: Variant = (raw as Dictionary).get("max", fallback.y)
	if not (lo is int or lo is float) or not (hi is int or hi is float):
		return fallback
	var a := maxi(int(lo), 1)
	var b := maxi(int(hi), a)
	return Vector2i(a, b)


## PARTEIEN + GEFUEHL (E2): Zahl der Basen (v1: Plätze); 0 ohne mp-Ebene
static func base_count(mission: Dictionary) -> int:
	return _bases_of(of(mission)).size()


## PARTEIEN + GEFUEHL (E2): Startpunkte einer Basis (0 = erste Basis): [{"pos": Vector3, "yaw": float (Grad), "level": int intern}],
## höchstens AGENTS in der Reihenfolge der Datei; [] ohne mp-Ebene oder ohne diese Basis
static func base_starts(mission: Dictionary, base: int) -> Array:
	var list := _bases_of(of(mission))
	if base < 0 or base >= list.size():
		return []
	return _starts_of(list[base] as Dictionary)


## Startpunkte eines Platzes (E1-Name, = base_starts): Platz 0 = erste Basis
static func slot_starts(mission: Dictionary, slot: int) -> Array:
	return base_starts(mission, slot)


## PARTEIEN + GEFUEHL (E2): Basis je Team (Team-Reihenfolge aufsteigend) für eine Aufteilung: seating[split] der Karte, wenn
## die Liste gültig ist (Länge = sides, verschiedene ganze Indizes 0 ≤ i < Basen) – sonst [0 .. sides − 1]
static func seating(mission: Dictionary, split: String, sides: int) -> Array:
	var n := maxi(sides, 0)
	var out: Array = []
	for i in n:
		out.append(i)
	var mp := of(mission)
	var bases := _bases_of(mp).size()
	var table: Variant = mp.get("seating")
	if not (table is Dictionary):
		return out
	var raw: Variant = (table as Dictionary).get(split)
	if not (raw is Array) or (raw as Array).size() != n:
		return out
	var got: Array = []
	for v: Variant in (raw as Array):
		if not (v is int or v is float):
			return out
		var idx := int(v)
		if float(idx) != float(v) or idx < 0 or idx >= bases or got.has(idx):
			return out
		got.append(idx)
	return got


## PARTEIEN + GEFUEHL (E2): Basen drehen sich beim REMATCH (seating.rotate, Vorgabe true; v1 immer true)
static func rotate(mission: Dictionary) -> bool:
	var mp := of(mission)
	var table: Variant = mp.get("seating")
	if table is Dictionary:
		var r: Variant = (table as Dictionary).get("rotate", true)
		if r is bool:
			return r
	return true


## PARTEIEN + GEFUEHL (E2): Jeder gegen jeden möglich = v2 mit "ffa": true und mindestens drei Basen
static func ffa(mission: Dictionary) -> bool:
	var mp := of(mission)
	if mp.is_empty() or _version_of(mp) < 2:
		return false
	return mp.get("ffa") == true and _bases_of(mp).size() >= 3


## PARTEIEN + GEFUEHL (E2): Aufteilungen, die die Karte trägt, in fester Reihenfolge 1v1, 2v2, 1v2, 1v3, ffa3, ffa4, 1v1v2 (E4a):
## Zwei-Team-Aufteilungen ab zwei Basen, soweit players.max die Plätze trägt; mit ffa dazu 1v1v2 (≥ 3 Basen), ffa3 (≥ 3),
## ffa4 (4 Basen) – je Team eine Basis, Plätze ≤ players.max. [] ohne mp-Ebene.
static func supports(mission: Dictionary) -> Array:
	var out: Array = []
	var mp := of(mission)
	if mp.is_empty():
		return out
	var bases := _bases_of(mp).size()
	var most := players(mission).y
	var multi := ffa(mission)
	for key: String in SPLITS:
		var sizes: Array = SPLIT_SIZES[key]
		var seats := 0
		for s: Variant in sizes:
			seats += int(s)
		if sizes.size() > bases or seats > most:
			continue
		if sizes.size() > 2 and not multi:
			continue
		out.append(key)
	return out


## PARTEIEN + GEFUEHL (E2): Schlüssel einer Aufteilung aus den Platzzahlen je Team (Teams ohne belegten Platz zählen nicht):
## aufsteigend [1,1] 1v1 · [2,2] 2v2 · [1,2] 1v2 · [1,3] 1v3 · [1,1,1] ffa3 · [1,1,2] 1v1v2 · [1,1,1,1] ffa4 · ein Team "solo" ·
## sonst "custom"
static func split_key(sizes: Array) -> String:
	var got: Array = []
	for s: Variant in sizes:
		if (s is int or s is float) and int(s) > 0:
			got.append(int(s))
	if got.size() <= 1:
		return "solo"
	got.sort()
	for key: String in SPLITS:
		if SPLIT_SIZES[key] == got:
			return key
	return "custom"


## PARTEIEN + GEFUEHL (E2): Anzeigewort einer Aufteilung ("1v3" → "1V3", "ffa3" → "FFA3")
static func split_word(key: String) -> String:
	return key.to_upper()


## PARTEIEN + GEFUEHL (E2): KI-Teil der Karte (v2 "ai": marks, prefs, baked) als Kopie; {} ohne bzw. in v1
static func ai(mission: Dictionary) -> Dictionary:
	var mp := of(mission)
	if _version_of(mp) < 2:
		return {}
	var raw: Variant = mp.get("ai")
	return (raw as Dictionary).duplicate(true) if raw is Dictionary else {}


## E4a (2026-11-23), Vertrag e4 5.3: Anforderungen der Karte (mp.requires, z. B. ["factions_neutral"]) – Kopie, nur Texte (klein, ohne
## Doppel, ≤ REQUIRES_MAX × REQUIRE_LEN); fehlend, kaputt oder ohne gültige mp-Ebene = []. Nur Lobby und Prüfung (start_problem).
static func requires(mission: Dictionary) -> Array:
	var out: Array = []
	var raw: Variant = of(mission).get("requires")
	if not (raw is Array):
		return out
	for v: Variant in (raw as Array):
		if out.size() >= REQUIRES_MAX:
			break
		if not (v is String or v is StringName):
			continue
		var key := str(v).strip_edges().to_lower()
		if key != "" and key.length() <= REQUIRE_LEN and not out.has(key):
			out.append(key)
	return out


## E4a (2026-11-23), Vertrag e4 5.2: Marken der Karte (mp.ai.marks, Format 5.2 „v“: 1) als Kopie – nur Dictionaries mit "kind" (Text)
## und "pos" ([x, y, z] aus Zahlen), höchstens MARKS_MAX; fehlend/kaputt = []. Nur Lobby und Prüfung (Zeile „AI: AUTO · 0 HINTS“,
## marks_n) – der Kartenleser (map_reader) liest mp.ai selbst und prüft die Felder genau.
static func ai_marks(mission: Dictionary) -> Array:
	var out: Array = []
	var raw: Variant = ai(mission).get("marks")
	if not (raw is Array):
		return out
	for m: Variant in (raw as Array):
		if out.size() >= MARKS_MAX:
			break
		if not (m is Dictionary):
			continue
		var d: Dictionary = m
		var kind: Variant = d.get("kind")
		var pos: Variant = d.get("pos")
		if not (kind is String or kind is StringName) or not (pos is Array) or (pos as Array).size() < 3:
			continue
		var ok := true
		for i in 3:
			ok = ok and ((pos as Array)[i] is int or (pos as Array)[i] is float)
		if ok:
			out.append(d.duplicate(true))
	return out


# ==============================================================================
#  INTERN
# ==============================================================================

## Fassung einer rohen Ebene: "v" 1 oder 2; ohne "v" gilt 1 (E1-Dateien), mit "bases" 2; sonst 0 (unbekannt)
static func _version_of(mp: Dictionary) -> int:
	if mp.is_empty():
		return 0
	var v: Variant = mp.get("v")
	if v == null:
		return 2 if mp.has("bases") else 1
	if not (v is int or v is float):
		return 0
	var ver := int(v)
	return ver if ver >= 1 and ver <= VERSION else 0


## Basenliste einer (geprüften) Ebene: v2 "bases", v1 "slots"; [] ohne
static func _bases_of(mp: Dictionary) -> Array:
	var ver := _version_of(mp)
	if ver == 0:
		return []
	var list: Variant = mp.get("bases" if ver >= 2 else "slots")
	return list if list is Array else []


static func _starts_of(slot: Dictionary) -> Array:
	var out: Array = []
	var raw: Variant = slot.get("start", [])
	if not (raw is Array):
		return out
	for e: Variant in (raw as Array):
		if out.size() >= AGENTS:
			break
		if not (e is Dictionary):
			continue
		var d: Dictionary = e
		var p: Variant = d.get("pos")
		if not (p is Array) or (p as Array).size() < 3:
			continue
		var ok := true
		for i in 3:
			ok = ok and ((p as Array)[i] is int or (p as Array)[i] is float)
		if not ok:
			continue
		var pos := Vector3(float(p[0]), float(p[1]), float(p[2]))
		if not pos.is_finite():
			continue
		var yaw_v: Variant = d.get("yaw", 0.0)
		var level_v: Variant = d.get("level", 0)
		var yaw := float(yaw_v) if (yaw_v is int or yaw_v is float) else 0.0
		var level := int(level_v) if (level_v is int or level_v is float) else 0
		out.append({"pos": pos, "yaw": yaw if is_finite(yaw) else 0.0, "level": Levels.from_public(level)})
	return out
