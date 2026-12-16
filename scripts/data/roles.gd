extends RefCounted
## roles.gd – DIE Namen der Rollen, die eine Person in einer Mission haben kann. Eine Stelle für alle Anzeigen:
## Inspektor (volle Namen in der Auswahlliste), 3D-Beschriftung und Mauszeiger (Kurzform), Objektliste.
##
## Warum eine eigene Datei: Vorher stand an jeder Stelle ein anderes Wort für dieselbe Person ("DOCTOR" im 3D-Bild,
## "SCIENTIST" in der Liste, "SOLDIER" hier, "MILITIA SOLDIER" dort). Die Kurzform ist immer ein Wort AUS dem
## vollen Namen (MILITIA SOLDIER -> MILITIA), damit man beide sofort als dasselbe erkennt.
##
## Bewusst ohne Abhängigkeiten (auch nicht vom Inspektor): editor_markers.gd braucht die Namen, und der
## Inspektor lädt die Marker vor – ein preload in die Gegenrichtung wäre ein Kreis.

## Schlüssel (wie in der Missionsdatei) -> voller Name; gleiche Reihenfolge und Wörter wie Inspector.ROLES
const ITEMS := [
	["soldier", "MILITIA SOLDIER"], ["police", "POLICE OFFICER"], ["punk", "UNGUIDED PUNK"],
	["zealot", "CHURCH ZEALOT"], ["priest", "CHURCH PRIEST"], ["rival_agent", "RIVAL AGENT"],
	["civilian", "CIVILIAN"], ["doctor", "SCIENTIST"], ["hostess", "HOSTESS"],
]

## Kurzform für enge Stellen (3D-Beschriftung, Zeiger)
const SHORT := {
	"soldier": "MILITIA", "police": "POLICE", "punk": "PUNK", "zealot": "ZEALOT", "priest": "PRIEST",
	"rival_agent": "RIVAL AGENT", "civilian": "CIVILIAN", "doctor": "SCIENTIST", "hostess": "HOSTESS",
}


## Voller Name ("MILITIA SOLDIER"); unbekannte Schlüssel lesbar gemacht statt leer
static func full_name(role: String) -> String:
	for item: Array in ITEMS:
		if String(item[0]) == role:
			return String(item[1])
	return role.to_upper().replace("_", " ")


## Kurzform ("MILITIA")
static func short_name(role: String) -> String:
	return String(SHORT.get(role, role.to_upper().replace("_", " ")))
