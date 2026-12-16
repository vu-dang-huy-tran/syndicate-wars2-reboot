extends RefCounted
## inventory.gd – das INVENTAR-RASTER der Agenten (Nutzerwunsch 2026-10-12: „Items so machen wie bei Diablo 2: ich habe ein
## Rechteck, das ist mein Inventar. Waffen haben eine gewisse Größe. Links ist der Körper, rechts das Inventar.“ – dazu:
## „statt Geld unten wie im Bild zeige das Gewicht an“ und „die Schnellauswahl mit Strg+1 bis 9 bleibt, dabei das Inventar
## von links nach rechts, Zeile für Zeile“).
##
## Nur Daten und Rechnen, kein Zustand: Wo ein Stück liegt, merkt sich der Agent (agent.gd: inv_at für Waffen, "at" im
## Koffer-Eintrag). Das Fenster (weapon_picker.gd) zeichnet, die Fundstücke (weapon_drops.gd) fragen vor dem Aufheben nach
## Platz, die Waffenkammer des Briefings prüft, ob eine Ausrüstung hineinpasst.
##
## BELEGUNG = Dictionary  Schlüssel -> {"at": Vector2i (linkes oberes Feld), "size": Vector2i (Breite x Höhe)}
##   Schlüssel: die Waffen-Kennung ("uzi") bzw. "cargo:<Index in agent.cargo>" für Koffer.
## Gürtelausrüstung (Medikit, Auto Medikit – Weapons.is_item) liegt NIE im Raster, sondern im Gürtel am Körper.
## Die Waffe in der Hand liegt WEITER im Raster (dort abgedunkelt): Ein Waffenwechsel mitten im Gefecht (Strg+Zahl) kann so
## nie an fehlendem Platz scheitern, und carried_weapons() liefert weiter alle mitgeführten Waffen (Polizei-Scans).
##
## GRÖSSE HÄNGT AN DER BRUST (Nutzer 2026-10-12: „Waffen sollen mehr Platz einnehmen und weniger Inventarplatz – es sei denn, du
## hast ein Chest-Upgrade“): GRID_BY_CHEST, grid_for(Stufe). Ohne Brust-Mod 8 x 4, mit Stufe 3 das volle 10 x 8 (COLS/ROWS = das
## größte Raster; das Fenster zeichnet immer 10 x 8 und sperrt, was die Brust noch nicht freigibt). Die Raster wachsen in BEIDEN
## Richtungen und nie zurück – ein Brust-Ausbau lässt jedes Stück, wo es liegt.
## Alle Rechnungen nehmen deshalb als letzten Parameter grid (Spalten x Zeilen); ohne Angabe das volle Raster.

const Weapons = preload("res://scripts/data/weapons.gd")
const Cargo = preload("res://scripts/data/cargo.gd")

const COLS := 10
const ROWS := 8
const NONE := Vector2i(-1, -1)
const FULL := Vector2i(COLS, ROWS)
## Raster je Brust-Stufe 0..3 (agent.mods["chest"], Shop.MOD_MAX = 3).
const GRID_BY_CHEST := [Vector2i(8, 4), Vector2i(8, 6), Vector2i(10, 6), Vector2i(10, 8)]


## Raster eines Agenten mit dieser Brust-Stufe.
static func grid_for(chest_level: int) -> Vector2i:
	return GRID_BY_CHEST[clampi(chest_level, 0, GRID_BY_CHEST.size() - 1)]

## Felder je Waffe (Breite x Höhe). Die Breite folgt der Strichzeichnung des Original-Symbols (assets/ui/weapons, 181x42 –
## die Waffe liegt waagerecht), die Höhe dem Gewicht. Seit 2026-10-12 GRÖSSER (Nutzer: „Waffen sollen mehr Platz einnehmen“):
## kleine Geräte 2 x 2, Handwaffen 3 x 2, Gewehre 6 x 2, schweres Gerät 5 x 3, die ganz großen 7 x 3. Ohne Brust-Mod (8 x 4)
## passt neben einer Minigun nichts mehr – genau das macht die Brust wertvoll.
const SIZES := {
	"uzi": Vector2i(3, 2),
	"minigun": Vector2i(7, 3),
	"persuadertron": Vector2i(2, 2),
	"razor_wire": Vector2i(3, 2),
	"knockout_gas": Vector2i(2, 2),
	"psycho_gas": Vector2i(2, 2),
	"medikit": Vector2i(2, 2),
	"high_explosive": Vector2i(2, 2),
	"disrupter": Vector2i(3, 2),
	"flamer": Vector2i(5, 3),
	"long_range_rifle": Vector2i(6, 2),
	"repulsor_rifle": Vector2i(6, 2),
	"electron_mace": Vector2i(3, 2),
	"pulse_laser": Vector2i(5, 3),
	"ion_mine": Vector2i(2, 2),
	"remote_explosive": Vector2i(2, 2),   # Haftbombe mit Zünder (2026-10-19) – wie die anderen Ladungen
	"launcher": Vector2i(5, 3),
	"clone_shield": Vector2i(2, 2),
	"cerberus_iff": Vector2i(5, 3),
	"nuclear_grenade": Vector2i(2, 2),
	"plasma_lance": Vector2i(7, 3),
	"satelite_rain": Vector2i(2, 2),
	"persuadertron_2": Vector2i(2, 2),
	"trigger_wire": Vector2i(3, 2),
	"auto_medikit": Vector2i(2, 2),
	"chromotap": Vector2i(2, 2),
	"stasis_field": Vector2i(2, 2),
	"displacertron": Vector2i(2, 2),
	"graviton_gun": Vector2i(7, 3),
	"molecular_dissolver": Vector2i(3, 2),
}


## Felder eines Stücks (Waffe oder Koffer).
static func size_of(id: String) -> Vector2i:
	if Cargo.has(id):
		return Cargo.grid_of(id)
	return SIZES.get(id, Vector2i(2, 1))


## Gewicht in kg (Waffe aus weapons.gd, Koffer aus cargo.gd).
static func weight_of(id: String) -> float:
	if Cargo.has(id):
		return Cargo.weight_of(id)
	return float(Weapons.WEAPONS.get(id, {}).get("weight", 0.0))


## Gehört das Stück ins Raster? Gürtelausrüstung nicht (siehe Kopf).
static func in_grid(id: String) -> bool:
	return Cargo.has(id) or (Weapons.has(id) and not Weapons.is_item(id))


## Passt ein Stück der Größe size mit der linken oberen Ecke auf at? ignore_key = das Stück selbst (beim Verschieben).
static func fits(cells: Dictionary, size: Vector2i, at: Vector2i, ignore_key := "", grid := FULL) -> bool:
	if at.x < 0 or at.y < 0 or at.x + size.x > grid.x or at.y + size.y > grid.y:
		return false
	var mine := Rect2i(at, size)
	for key: String in cells:
		if key == ignore_key:
			continue
		var other: Dictionary = cells[key]
		if mine.intersects(Rect2i(other["at"], other["size"])):
			return false
	return true


## Erster freier Platz in Lesereihenfolge (Zeile für Zeile, links nach rechts) – wie Diablo 2 ein aufgehobenes Stück
## ablegt. NONE, wenn es nirgends passt.
static func find_spot(cells: Dictionary, size: Vector2i, ignore_key := "", grid := FULL) -> Vector2i:
	for y in grid.y - size.y + 1:
		for x in grid.x - size.x + 1:
			var at := Vector2i(x, y)
			if fits(cells, size, at, ignore_key, grid):
				return at
	return NONE


## Ausrüstung neu einräumen: ids in dieser Reihenfolge, die großen zuerst (sonst zerstückeln kleine Teile die Zeilen und die
## Minigun findet keinen Platz mehr). Ergebnis {"placed": {id: Vector2i}, "overflow": [ids, die nicht passen]}.
## Gürtelausrüstung und Unbekanntes werden übergangen (stehen in keiner der beiden Listen).
static func pack(ids: Array, grid := FULL) -> Dictionary:
	var order: Array[String] = []
	for value: Variant in ids:
		var id := str(value)
		if in_grid(id) and not order.has(id):
			order.append(id)
	var rank := {}
	for i in order.size():
		rank[order[i]] = i
	order.sort_custom(func(a: String, b: String) -> bool:
		var sa := size_of(a)
		var sb := size_of(b)
		if sa.x * sa.y != sb.x * sb.y:
			return sa.x * sa.y > sb.x * sb.y
		return int(rank[a]) < int(rank[b]))
	var cells := {}
	var placed := {}
	var overflow: Array[String] = []
	for id: String in order:
		var size := size_of(id)
		var at := find_spot(cells, size, "", grid)
		if at == NONE:
			overflow.append(id)
			continue
		cells[id] = {"at": at, "size": size}
		placed[id] = at
	return {"placed": placed, "overflow": overflow}


## Passt diese Ausrüstung ganz hinein? (Waffenkammer des Briefings.)
static func fits_all(ids: Array, grid := FULL) -> bool:
	return (pack(ids, grid)["overflow"] as Array).is_empty()


## Eine Liste in IHRER Reihenfolge auf das Raster stutzen: Stück für Stück – was sich mit den schon behaltenen nicht mehr
## einräumen lässt (wie fits_all), bleibt draußen. So fällt immer ein HINTERES Stück weg, nie die Waffe in der Hand (die erste);
## pack allein räumt die großen zuerst ein und ließ bei zu vollen Listen gerade die kleine Handwaffe übrig (uzi + 9 große:
## die Uzi blieb liegen). EINE Rechnung für agent.set_loadout, die Waffenkammer (briefing_data.fit_to_grid, kit_info) und die
## Prüfung im Editor (mission_data) – sonst meldet die Prüfung andere Stücke, als im Einsatz fehlen.
## Ergebnis {"kept": [ids in Reihenfolge, jede einmal – Gürtel und Unbekanntes bleiben, sie brauchen kein Feld],
## "dropped": [Rasterstücke ohne Platz]}. pack(kept) räumt danach garantiert alles ein.
## Passt die ganze Liste (der Normalfall), bleibt sie ganz – genau die Prüfung der Waffenkammer (fits_all).
## Abkürzung mit GLEICHEM Ergebnis: pack ordnet nach Fläche (groß zuerst), bei gleicher nach der Reihenfolge der Liste. Ist das
## neue Stück nicht größer als jedes schon behaltene, käme es in pack als letztes dran – die übrigen lägen genau wie vorher, es
## reicht find_spot im bisherigen Raster. Nur ein größeres Stück verlangt neues Einräumen.
static func fit_in_order(ids: Array, grid := FULL) -> Dictionary:
	var unique: Array[String] = []
	for value: Variant in ids:
		var id := str(value)
		if not unique.has(id):
			unique.append(id)
	var dropped: Array[String] = []
	if fits_all(unique, grid):
		return {"kept": unique, "dropped": dropped}
	var kept: Array[String] = []
	var in_grid_ids: Array[String] = []
	var cells := {}
	var smallest := 1 << 30
	for id: String in unique:
		if in_grid(id):
			var size := size_of(id)
			if size.x * size.y <= smallest:
				var at := find_spot(cells, size, "", grid)
				if at == NONE:
					dropped.append(id)
					continue
				cells[id] = {"at": at, "size": size}
			else:
				var packed := pack(in_grid_ids + [id], grid)
				if not (packed["overflow"] as Array).is_empty():
					dropped.append(id)
					continue
				cells.clear()
				var placed: Dictionary = packed["placed"]
				for key: String in placed:
					cells[key] = {"at": placed[key], "size": size_of(key)}
			smallest = mini(smallest, size.x * size.y)
			in_grid_ids.append(id)
		kept.append(id)
	return {"kept": kept, "dropped": dropped}


## „DER GANZE KATALOG“ (freies Spiel, leere Missionsliste) im Raster – 29 Waffen passen nie hinein: leicht nach schwer
## (Weapons.wieldable), jede auf den ersten freien Platz in Lesereihenfolge; was nicht mehr passt, bleibt weg, kleinere danach
## dürfen noch in Lücken (Strg+1 … Strg+9 bleiben so dieselben leichten Stücke wie vor dem Raster). Die Waffe in der Hand MUSS
## mit: Findet sie so keinen Platz (Minigun, Flammenwerfer – schwer, also zuletzt dran), liegt sie zuerst auf dem letzten
## freien Platz (unten rechts) und der Rest wird drumherum gefüllt. start = schon belegte Felder (Koffer, die er trägt).
## Ergebnis {Waffen-ID: Feld}. EINE Rechnung für agent.ensure_inventory und die Briefing-/Editor-Anzeige (briefing_data.free_kit)
## – zwei Fassungen liefen auseinander (Minigun-Platz: Spiel 71 Felder, Anzeige 76 mit Repulsor Rifle).
## KOFFERPLATZ: reserve_for(grid) (unten links, so groß wie ein Koffer) bleibt dabei frei – siehe dort.
static func catalog_fill(hand := "", start := {}, grid := FULL) -> Dictionary:
	var base := _with_reserve(start, grid)
	var placed := _fill_light_first(base, "", grid)
	if hand == "" or not Weapons.has(hand) or Weapons.is_item(hand) or placed.has(hand):
		return placed
	var size := size_of(hand)
	var spot := _last_spot(base, size, grid)
	if spot == NONE:
		spot = _last_spot(start, size, grid)   # die Hand geht vor: notfalls auf den Kofferplatz
	if spot == NONE:
		return placed   # nicht einmal allein frei (Koffer im Weg) – dann ohne sie, wie bisher
	var reserved := base.duplicate()
	reserved[hand] = {"at": spot, "size": size}
	placed = _fill_light_first(reserved, hand, grid)
	placed[hand] = spot
	return placed


## KOFFERPLATZ im Katalog-Kit (catalog_fill): Ohne ihn belegte das Kit das Raster bis auf Splitter und ließ nie eine Kofferlücke –
## ein Koffer (briefcase, metal_case, secure_case: cargo.gd, 4 x 3) ließ sich mit leerer Missionsliste erst aufheben, nachdem man
## eine Waffe abgelegt hatte. Die Fläche bleibt beim Füllen gesperrt und danach frei; Strg+1 … Strg+9 (obere Zeilen) ändert das
## nicht. Nur in Rastern ab 8 x 6 – im kleinsten (8 x 4, ohne Brust-Mod) fräße ein 4 x 3-Platz mehr als ein Drittel.
const RESERVE_SIZE := Vector2i(4, 3)
const RESERVE_MIN_GRID := Vector2i(8, 6)
const _RESERVE_KEY := "_reserve"


## Kofferplatz im Raster grid (unten links) – Rect2i() ohne Fläche, wenn das Raster zu klein ist.
static func reserve_for(grid := FULL) -> Rect2i:
	if grid.x < RESERVE_MIN_GRID.x or grid.y < RESERVE_MIN_GRID.y:
		return Rect2i()
	return Rect2i(Vector2i(0, grid.y - RESERVE_SIZE.y), RESERVE_SIZE)


## start plus der gesperrte Kofferplatz – nur wenn er frei ist (trägt er schon einen Koffer dort, bleibt es dabei).
static func _with_reserve(start: Dictionary, grid := FULL) -> Dictionary:
	var cells := start.duplicate()
	var reserve := reserve_for(grid)
	if reserve.has_area() and fits(start, reserve.size, reserve.position, "", grid):
		cells[_RESERVE_KEY] = {"at": reserve.position, "size": reserve.size}
	return cells


## Katalog leicht -> schwer einräumen (catalog_fill); skip = schon eingeräumt (die Waffe in der Hand).
static func _fill_light_first(start: Dictionary, skip := "", grid := FULL) -> Dictionary:
	var cells := start.duplicate()
	var placed := {}
	for weapon_id: String in Weapons.wieldable():
		if weapon_id == skip:
			continue
		var size := size_of(weapon_id)
		var at := find_spot(cells, size, "", grid)
		if at == NONE:
			continue
		cells[weapon_id] = {"at": at, "size": size}
		placed[weapon_id] = at
	return placed


## Letzter freier Platz in Lesereihenfolge (unten rechts zuerst) – für die Waffe in der Hand (catalog_fill).
static func _last_spot(cells: Dictionary, size: Vector2i, grid := FULL) -> Vector2i:
	for y in range(grid.y - size.y, -1, -1):
		for x in range(grid.x - size.x, -1, -1):
			var at := Vector2i(x, y)
			if fits(cells, size, at, "", grid):
				return at
	return NONE


## Schlüssel in Lesereihenfolge: nach Zeile des linken oberen Felds, dann nach Spalte (Nutzer: „von links nach rechts, Zeile für
## Zeile“ – die Schnellwahl Strg+1 … Strg+9 folgt genau dieser Reihenfolge).
static func reading_order(cells: Dictionary) -> Array[String]:
	var keys: Array[String] = []
	for key: String in cells:
		keys.append(key)
	keys.sort_custom(func(a: String, b: String) -> bool:
		var pa: Vector2i = cells[a]["at"]
		var pb: Vector2i = cells[b]["at"]
		return pa.y < pb.y if pa.y != pb.y else pa.x < pb.x)
	return keys


## Belegte Felder (für die Anzeige „34 / 80“).
static func used_cells(cells: Dictionary) -> int:
	var total := 0
	for key: String in cells:
		var size: Vector2i = cells[key]["size"]
		total += size.x * size.y
	return total
