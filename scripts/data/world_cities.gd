extends RefCounted
## world_cities.gd – WO AUF DER WELTKUGEL EINE MISSION SPIELT (Nutzerwunsch 2026-10-05: „wenn beim 'initiating drone
## connection' da eine Weltkugel anzeigen … die Missionsstadt wird reingezoomt, danach kann die Kamera dann übergeben
## werden“). Die Ladekugel braucht einen Punkt, auf den sie zufliegt, und das Briefing soll denselben Ort nennen.
##
## Reine Daten, keine Oberfläche, kein Szenenzugriff. Eine Stadt ist {key, name, region, lat, lon}: key klein mit
## Unterstrich ("new_york" – so steht sie in der Mission), name in Großbuchstaben auf Englisch (Spieltexte nur EN),
## region = Kontinent (Gruppen der Auswahlliste im Editor, Unterzeile auf der Kugel), lat/lon in Grad (Nord und Ost
## positiv) – dieselbe Zählung wie die Karten in assets/ui/globe (Blue Marble, Natural Earth).
##
## Mission: Feld "world_city" (mission_data.gd). "" = AUTOMATISCH: eine feste Stadt aus dem Missionstitel (auto_city) –
## bewusst aus dem TITEL und nicht aus dem Dateinamen, weil das Briefing (briefing_data.summary) und das Hauptmenü nur
## die Daten sehen, nie den Pfad; sonst nennte das Briefing TOKYO und die Kugel flöge nach SYDNEY. for_mission nimmt
## den Pfad darum nur entgegen und wertet ihn nicht aus. Freies Spiel ohne Mission: free_roam_city().

const AUTO := ""
## Freies Spiel und Rückfall für alles, was keine Stadt findet: London – dort begann Syndicate
const DEFAULT_KEY := "london"

## Reihenfolge = Reihenfolge der Auswahlliste im Editor (nach Kontinent, darin grob West -> Ost). Die Liste deckt alle
## bewohnten Kontinente ab, damit die automatische Wahl die Kampagnen über die ganze Welt streut. Hinten anfügen ändert
## die automatische Wahl bestehender Missionen (Index = Hash modulo Anzahl) – neue Städte darum nur bewusst.
const CITIES := [
	{"key": "london", "name": "LONDON", "region": "EUROPE", "lat": 51.5074, "lon": -0.1278},
	{"key": "paris", "name": "PARIS", "region": "EUROPE", "lat": 48.8566, "lon": 2.3522},
	{"key": "rome", "name": "ROME", "region": "EUROPE", "lat": 41.9028, "lon": 12.4964},
	{"key": "berlin", "name": "BERLIN", "region": "EUROPE", "lat": 52.5200, "lon": 13.4050},
	{"key": "moscow", "name": "MOSCOW", "region": "EUROPE", "lat": 55.7558, "lon": 37.6173},
	{"key": "reykjavik", "name": "REYKJAVIK", "region": "EUROPE", "lat": 64.1466, "lon": -21.9426},
	{"key": "lagos", "name": "LAGOS", "region": "AFRICA", "lat": 6.5244, "lon": 3.3792},
	{"key": "cairo", "name": "CAIRO", "region": "AFRICA", "lat": 30.0444, "lon": 31.2357},
	{"key": "johannesburg", "name": "JOHANNESBURG", "region": "AFRICA", "lat": -26.2041, "lon": 28.0473},
	{"key": "nairobi", "name": "NAIROBI", "region": "AFRICA", "lat": -1.2921, "lon": 36.8219},
	{"key": "dubai", "name": "DUBAI", "region": "ASIA", "lat": 25.2048, "lon": 55.2708},
	{"key": "mumbai", "name": "MUMBAI", "region": "ASIA", "lat": 19.0760, "lon": 72.8777},
	{"key": "singapore", "name": "SINGAPORE", "region": "ASIA", "lat": 1.3521, "lon": 103.8198},
	{"key": "hong_kong", "name": "HONG KONG", "region": "ASIA", "lat": 22.3193, "lon": 114.1694},
	{"key": "beijing", "name": "BEIJING", "region": "ASIA", "lat": 39.9042, "lon": 116.4074},
	{"key": "seoul", "name": "SEOUL", "region": "ASIA", "lat": 37.5665, "lon": 126.9780},
	{"key": "tokyo", "name": "TOKYO", "region": "ASIA", "lat": 35.6762, "lon": 139.6503},
	{"key": "sydney", "name": "SYDNEY", "region": "OCEANIA", "lat": -33.8688, "lon": 151.2093},
	{"key": "anchorage", "name": "ANCHORAGE", "region": "NORTH AMERICA", "lat": 61.2181, "lon": -149.9003},
	{"key": "los_angeles", "name": "LOS ANGELES", "region": "NORTH AMERICA", "lat": 34.0522, "lon": -118.2437},
	{"key": "mexico_city", "name": "MEXICO CITY", "region": "NORTH AMERICA", "lat": 19.4326, "lon": -99.1332},
	{"key": "chicago", "name": "CHICAGO", "region": "NORTH AMERICA", "lat": 41.8781, "lon": -87.6298},
	{"key": "toronto", "name": "TORONTO", "region": "NORTH AMERICA", "lat": 43.6532, "lon": -79.3832},
	{"key": "new_york", "name": "NEW YORK", "region": "NORTH AMERICA", "lat": 40.7128, "lon": -74.0060},
	{"key": "rio_de_janeiro", "name": "RIO DE JANEIRO", "region": "SOUTH AMERICA", "lat": -22.9068, "lon": -43.1729},
	{"key": "buenos_aires", "name": "BUENOS AIRES", "region": "SOUTH AMERICA", "lat": -34.6037, "lon": -58.3816},
]


## Stadt zu einem Schlüssel als KOPIE ({key, name, region, lat, lon}); {} = gibt es nicht. Toleriert, was ein Mensch von
## Hand in die JSON schreibt: "Tokyo", "NEW YORK", "new-york" (siehe sanitize).
static func find(key: String) -> Dictionary:
	var clean := sanitize(key)
	if clean == AUTO:
		return {}
	for city: Dictionary in CITIES:
		if str(city["key"]) == clean:
			return city.duplicate()
	return {}


## Wert des Missionsfelds "world_city" zurechtrücken: bekannter Schlüssel (auch als Name, in beliebiger Schreibweise)
## -> Schlüssel, alles andere -> "" (automatisch). So landet nie ein Ort in der Mission, den die Kugel nicht kennt.
static func sanitize(value: Variant) -> String:
	if not (value is String or value is StringName):
		return AUTO
	var wanted := _norm(str(value))
	if wanted == "":
		return AUTO
	for city: Dictionary in CITIES:
		if str(city["key"]) == wanted or _norm(str(city["name"])) == wanted:
			return str(city["key"])
	return AUTO


## Die Stadt einer Mission, nie leer: der Eintrag "world_city", sonst die automatische Wahl (auto_city). Zusätzliches
## Feld "auto" = true, wenn automatisch gewählt. _path (Missionsdatei) wird bewusst NICHT ausgewertet – das Briefing
## kennt ihn nicht, und beide müssen dieselbe Stadt nennen (siehe Kopf).
static func for_mission(data: Dictionary, _path := "") -> Dictionary:
	var city := find(str(data.get("world_city", AUTO)))
	if city.is_empty():
		city = auto_city(data)
		city["auto"] = true
	else:
		city["auto"] = false
	return city


## Automatische Wahl: Hash (FNV-1a, 32 Bit – eigene Formel statt String.hash, damit ein Engine-Update die Städte
## bestehender Missionen nicht umwürfelt) über den Titel in Kleinbuchstaben, nur Buchstaben und Ziffern. Derselbe Titel
## gibt immer dieselbe Stadt, im Menü, im Briefing, im Editor und auf der Kugel. Leerer Titel: London.
static func auto_city(data: Dictionary) -> Dictionary:
	var seed_text := _norm(str(data.get("title", "")))
	if seed_text == "":
		return free_roam_city()
	var h := 2166136261
	for b: int in seed_text.to_utf8_buffer():
		h = ((h ^ b) * 16777619) & 0xFFFFFFFF
	return (CITIES[h % CITIES.size()] as Dictionary).duplicate()


## Freies Spiel (keine Mission): immer dieselbe Stadt
static func free_roam_city() -> Dictionary:
	return find(DEFAULT_KEY)


## Richtung vom Kugelmittelpunkt zum Ort (Einheitsvektor, Y = Norden). Passt zu Godots SphereMesh mit einer
## equirektangulären Karte OHNE Drehung: dessen UV u = 0 liegt bei +Z und läuft über +X, die Karte beginnt bei −180°
## (u = (lon + 180) / 360) – also lon 0 (Greenwich) bei −Z, lon +90 bei −X, lon −90 bei +X; v = 0 oben = Nordpol.
static func direction(lat: float, lon: float) -> Vector3:
	var phi := deg_to_rad(lat)
	var lam := deg_to_rad(lon)
	return Vector3(-sin(lam) * cos(phi), sin(phi), -cos(lam) * cos(phi))


## direction() einer Stadt aus find/for_mission
static func city_direction(city: Dictionary) -> Vector3:
	return direction(float(city.get("lat", 0.0)), float(city.get("lon", 0.0)))


## Vergleichsform: Kleinbuchstaben, Buchstaben/Ziffern, alles andere als EIN Unterstrich ("New-York " -> "new_york")
static func _norm(text: String) -> String:
	var out := ""
	for c in text.to_lower().strip_edges():
		if (c >= "a" and c <= "z") or (c >= "0" and c <= "9"):
			out += c
		elif not out.ends_with("_"):
			out += "_"
	return out.trim_prefix("_").trim_suffix("_")
