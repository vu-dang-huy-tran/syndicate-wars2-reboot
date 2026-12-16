extends RefCounted
## city_size.gd – STADTGRÖSSE JE MISSION (Nutzer 2026-10-13: „Mach die Free-Roam-Map etwas kleiner. Es ruckelt auf meiner
## Kiste.“). city.size_blocks = 5, 7 oder 9 baut eine kleinere Rasterstadt; fehlt das Feld (oder steht 11 darin), bleibt alles
## wie bisher. Freie Karten kennen es nicht. Das Spiel (main._load_mission) und der Editor (_build_world) setzen die Größe
## VOR dem Stadtbau (apply -> Config.set_city_half); Wahrzeichen und Viertel rücken dann nach innen (districts.gd), die
## stadtweiten Stückzahlen schrumpfen mit der Fläche (Config.scaled).
##
## KOORDINATEN: Die DATEI hält alle Orte in Koordinaten der vollen 11x11-Stadt. Beim Laden (MissionData.load_file) wandert,
## was auf dem Platz eines verschobenen Wahrzeichens steht, mit ihm (to_city); beim Speichern geht es zurück (to_file). So
## reicht für das freie Spiel EIN Feld in der Datei – Wachen und Sperrzonen bleiben am Kasernentor –, und wer die Größe im
## Editor hin und her stellt, verliert nichts. Gesperrte Straßenabschnitte ("x:i:j") zählen ihre Kreuzungen vom Stadtrand
## aus und werden deshalb um den Randversatz umnummeriert; was außerhalb liegt, bekommt einen ungültigen Index (StreetLayout
## übergeht ihn) und kommt beim Speichern unverändert zurück. Was außerhalb der kleineren Stadt steht und auf keinem
## Wahrzeichen, bleibt, wo es ist (der Editor zeigt es dort, das Spiel stellt es hin). Was auf einem gewöhnlichen Block
## stand, den jetzt ein umgezogenes Wahrzeichen belegt, tauscht mit ihm den Platz (Districts.follow_shift) – nur so kommt
## beim Speichern genau die Datei zurück.
## UNTERGRUND (Plan „Keller, Kellereingänge, Tunnel und Brücken“, Etappe 4): city.underground wandert mit – die Häuser-Schlüssel
## von houses und sealed ("x,z" = Grundrissmitte), die Haus-Enden der Tunnel und Brücken ("x,z" oder [x, z]), ihre Wegpunkte
## pts und die Türschwellen p der Kellereingänge, jeder Punkt für sich wie alles andere. Die Kennungen der Automatik in removed
## (auto_tunnel_<Hash> …) hängen an der gebauten Stadt und bleiben, wie sie sind.

const Config = preload("res://scripts/config.gd")
const Districts = preload("res://scripts/data/districts.gd")

const KEY := "size_blocks"
## Wählbare Kantenlängen in Blöcken (Editor CITY › SIZE). Ungerade, damit der Startblock (0, 0) in der Mitte bleibt.
const SIZES: Array[int] = [5, 7, 9, 11]


## Kantenlänge laut Mission in Blöcken (5, 7, 9 oder 11). data = ganze Mission oder ihr Abschnitt "city". Fehlt das Feld,
## ist es kaputt oder ist es eine freie Karte: die volle Stadt. Gerade Zahlen (von Hand) rutschen auf die nächstkleinere.
static func blocks_of(data: Dictionary) -> int:
	var city: Dictionary = data["city"] if data.get("city") is Dictionary else data
	var full := 2 * Config.full_half() + 1
	if str(city.get("base", "")) == "freeform":
		return full
	var raw: Variant = city.get(KEY)
	if not (raw is int or raw is float):
		return full
	var n := clampi(int(raw), SIZES[0], full)
	if n % 2 == 0:
		n -= 1
	return n


## Blöcke von der Mitte bis zum Rand (9 x 9 -> 4)
static func half_of(data: Dictionary) -> int:
	return floori((blocks_of(data) - 1) / 2.0)


## Kantenlänge der gebauten Stadt in Metern für diese Mission (Briefing-Karte und Ladeschirm, die im Menü schon vor dem
## Stadtbau zeichnen und deshalb nicht Config.city_size fragen können). Volle Größe = FLOOR_SIZE wie bisher.
static func edge_of(data: Dictionary) -> float:
	if Config._env_half() >= 0:
		return Config.city_size()   # Testkarte (SW2_CITY_HALF) hat Vorrang – gebaut wird sie, nicht die Größe der Mission
	var half := half_of(data)
	if half >= Config.full_half():
		return Config.FLOOR_SIZE
	return (2.0 * float(half) + 1.0) * Config.BLOCK_SPACING


## Steht (x, z) jenseits des Rands der kleineren Stadt dieser Mission? Dort gibt es weder Boden noch NavMesh – meist Inhalt,
## der für die volle Stadt gesetzt wurde (Missionsprüfung im Editor). Volle Stadt, Testkarte und freie Karten: nie.
static func outside(data: Dictionary, x: float, z: float) -> bool:
	if Config._env_half() >= 0 or half_of(data) >= Config.full_half():
		return false
	var limit := edge_of(data) * 0.5
	return absf(x) > limit or absf(z) > limit


## Vor dem Stadtbau: Größe der Mission in Kraft setzen (Spiel und Editor; Session.reset nimmt sie zurück)
static func apply(data: Dictionary) -> void:
	Config.set_city_half(half_of(data))


## Datei -> Stadt: Orte auf dem Platz verschobener Wahrzeichen mitnehmen, Straßenabschnitte umnummerieren (siehe Kopf).
## Ändert data selbst. Volle Größe: nichts.
static func to_city(data: Dictionary) -> void:
	_convert(data, false)


## Stadt -> Datei (Speichern): Gegenstück zu to_city. Ändert data selbst – MissionData.save_file gibt ihm eine Kopie.
static func to_file(data: Dictionary) -> void:
	_convert(data, true)


## Brauchen die Orte dieser Mission überhaupt eine Umrechnung? (nur bei kleinerer Stadt)
static func converts(data: Dictionary) -> bool:
	return _layout_of(data) < Config.full_half()


## Rasterhälfte, nach der die Orte umgerechnet werden: half_of – nur auf der Testkarte (SW2_CITY_HALF) die volle Stadt. Die
## Testkarte hat Vorrang und lässt die Wahrzeichen am alten Platz (Config.layout_half); rechnete das Laden trotzdem um,
## stünden die Wachen des freien Spiels dort einen Block neben der Kaserne – und Testläufe sähen anders aus als vorher.
static func _layout_of(data: Dictionary) -> int:
	if Config._env_half() >= 0:
		return Config.full_half()
	return half_of(data)


## Rasterhälfte, nach der Wahrzeichen und Viertel-Saatpunkte dieser Mission liegen (wie Config.layout_half, aber schon vor
## dem Stadtbau): das Briefing nennt im Menü den Viertelnamen, und auf der Testkarte stehen die Viertel am alten Platz.
static func layout_half_of(data: Dictionary) -> int:
	return _layout_of(data)


static func _convert(data: Dictionary, back: bool) -> void:
	var half := _layout_of(data)
	if half >= Config.full_half():
		return
	for key: String in ["squad", "units", "items", "zones"]:
		for entry: Variant in _list(data.get(key)):
			if entry is Dictionary:
				_move3(entry, "pos", half, back)
	for unit: Variant in _list(data.get("units")):
		if not (unit is Dictionary):
			continue
		var patrol: Variant = (unit as Dictionary).get("patrol")
		if patrol is Dictionary:
			for point: Variant in _list((patrol as Dictionary).get("points")):
				if point is Dictionary:
					_move3(point, "pos", half, back)
		# Zutritt zu Häusern: [x, z] oder {house, at: [x, z]} – ein Haus der Kaserne steht nach dem Umzug woanders
		var access: Variant = (unit as Dictionary).get("access")
		if access is Array:
			for i in (access as Array).size():
				var entry: Variant = access[i]
				if entry is Array:
					access[i] = _moved2(entry, half, back)
				elif entry is Dictionary and (entry as Dictionary).get("at") is Array:
					(entry as Dictionary)["at"] = _moved2((entry as Dictionary)["at"], half, back)
	for scene: Variant in _list(data.get("cutscenes")):
		if scene is Dictionary:
			for shot: Variant in _list((scene as Dictionary).get("shots")):
				if shot is Dictionary:
					_move3(shot, "pos", half, back)
	var brief: Variant = data.get("brief")
	if brief is Dictionary:
		for marker: Variant in _list((brief as Dictionary).get("markers")):
			if marker is Dictionary:
				_move3(marker, "pos", half, back)
		var map: Variant = (brief as Dictionary).get("map")
		if map is Dictionary and (map as Dictionary).get("center") is Array:
			(map as Dictionary)["center"] = _moved2((map as Dictionary)["center"], half, back)
	var city: Variant = data.get("city")
	if city is Dictionary:
		for key: String in ["props", "objects", "removed"]:
			for entry: Variant in _list((city as Dictionary).get(key)):
				if entry is Dictionary:
					_move3(entry, "pos", half, back)
		var streets: Variant = (city as Dictionary).get("streets")
		if streets is Dictionary and (streets as Dictionary).get("removed") is Array:
			var shift := (Config.full_half() - half) * (1 if back else -1)
			var renamed: Array = []
			for segment: Variant in (streets as Dictionary)["removed"]:
				renamed.append(_renumber(segment, shift))
			(streets as Dictionary)["removed"] = renamed
		var underground: Variant = (city as Dictionary).get("underground")
		if underground is Dictionary:
			_convert_underground(underground, half, back)
	var editor: Variant = data.get("editor")
	if editor is Dictionary and (editor as Dictionary).get("camera") is Dictionary:
		_move3((editor as Dictionary)["camera"], "pivot", half, back)


## city.underground (Kopf, UNTERGRUND): Schlüssel "x,z", Haus-Enden, Wegpunkte und Türschwellen versetzen
static func _convert_underground(ug: Dictionary, half: int, back: bool) -> void:
	for table_key: String in ["houses", "sealed"]:
		var table: Variant = ug.get(table_key)
		if not (table is Dictionary):
			continue
		var moved := {}
		for key: Variant in table:
			moved[_moved_key(str(key), half, back)] = (table as Dictionary)[key]
		ug[table_key] = moved
	for list_key: String in ["tunnels", "bridges", "entrances"]:
		for entry: Variant in _list(ug.get(list_key)):
			if not (entry is Dictionary):
				continue
			var d: Dictionary = entry
			for end_key: String in ["a", "b", "to"]:
				var end: Variant = d.get(end_key)
				if end is Dictionary and (end as Dictionary).has("house"):
					var house: Variant = (end as Dictionary)["house"]
					(end as Dictionary)["house"] = _moved_key(house, half, back) if house is String else _moved2(house, half, back)
			if d.get("pts") is Array:
				var pts: Array = []
				for p: Variant in d["pts"]:
					pts.append(_moved2(p, half, back))
				d["pts"] = pts
			if d.get("p") is Array:
				d["p"] = _moved2(d["p"], half, back)


## "x,z" (Grundrissmitte auf 0,1 m wie UndergroundPlan.house_key) versetzt; Unlesbares bleibt
static func _moved_key(key: String, half: int, back: bool) -> String:
	var parts := key.split(",")
	if parts.size() != 2 or not parts[0].strip_edges().is_valid_float() or not parts[1].strip_edges().is_valid_float():
		return key
	var x := parts[0].strip_edges().to_float()
	var z := parts[1].strip_edges().to_float()
	var shift := Districts.follow_shift(x, z, half, back)
	if shift == Vector2i.ZERO:
		return key
	return "%.1f,%.1f" % [snappedf(x + shift.x * Config.BLOCK_SPACING, 0.1) + 0.0, snappedf(z + shift.y * Config.BLOCK_SPACING, 0.1) + 0.0]


static func _list(value: Variant) -> Array:
	return value if value is Array else []


## entry[key] = [x, y, z] mit dem Wahrzeichen versetzen (y bleibt)
static func _move3(entry: Dictionary, key: String, half: int, back: bool) -> void:
	var at: Variant = entry.get(key)
	if not (at is Array) or (at as Array).size() < 3:
		return
	var shift := Districts.follow_shift(float(at[0]), float(at[2]), half, back)
	if shift != Vector2i.ZERO:
		entry[key] = [float(at[0]) + shift.x * Config.BLOCK_SPACING, float(at[1]), float(at[2]) + shift.y * Config.BLOCK_SPACING]


## [x, z] versetzt (neue Liste, Rest unverändert)
static func _moved2(at: Variant, half: int, back: bool) -> Variant:
	if not (at is Array) or (at as Array).size() < 2:
		return at
	var shift := Districts.follow_shift(float(at[0]), float(at[1]), half, back)
	if shift == Vector2i.ZERO:
		return at
	return [float(at[0]) + shift.x * Config.BLOCK_SPACING, float(at[1]) + shift.y * Config.BLOCK_SPACING]


## "x:i:j" -> "x:(i+shift):(j+shift)"; Unbekanntes bleibt, wie es ist
static func _renumber(segment: Variant, shift: int) -> Variant:
	if not (segment is String):
		return segment
	var parts := (segment as String).split(":")
	if parts.size() != 3 or not parts[1].is_valid_int() or not parts[2].is_valid_int():
		return segment
	return "%s:%d:%d" % [parts[0], int(parts[1]) + shift, int(parts[2]) + shift]
