extends RefCounted
## player_faction.gd – WER DER SPIELER IST, und die beiden KAMPAGNEN (Nutzerwünsche 2026-10-05: „Im Editor kann ich
## einstellen, dass ich nicht nur EuroCorp spiele, sondern auch die anderen FRAKTIONEN“ und „Ich spiele eine KAMPAGNE:
## EuroCorp oder die Church of the New Epoch, die Missionen darin sind LINEAR“).
##
## Reine Daten, keine Oberfläche, kein Szenenzugriff. Spielerfraktion ∈ "eurocorp" (VORGABE = genau das bisherige Spiel),
## "church", "unguided". Die Schlüssel der Kirche und der Unguided sind dieselben wie die STADTFRAKTIONEN
## (Config.FACTION_OF_ROLE: zealot/priest -> "church", punk -> "unguided") – ally() gibt sie zurück, damit die Kampflogik
## die eigenen Leute ohne Übersetzungstabelle erkennt. EuroCorp ist in der Stadt der Schlüssel "syndicate" (die fremden
## Agenten, Config.ROLE_RIVAL_AGENT) – deshalb heißt der Spieler-Schlüssel "eurocorp" und nie "syndicate".
##
## current: die Fraktion des laufenden Spiels. Statisch, weil die Kampflogik sie aus statischen Funktionen braucht
## (npc_combat._faction_of); main.gd setzt sie VOR dem Bau der Stadt aus der Mission bzw. der Wahl im Menü,
## Session.reset() setzt sie zurück – so wandert eine Kirchen-Mission nie ins nächste freie Spiel.
## Wer neue Fraktionslogik schreibt: alles nur, wenn current != EUROCORP (is_default()) – der Standardweg bleibt
## bitgleich (keine neuen Zufallszahlen, dieselbe Reihenfolge der Prüfungen).

const Config = preload("res://scripts/config.gd")

const EUROCORP := "eurocorp"
const CHURCH := "church"
const UNGUIDED := "unguided"
const DEFAULT := EUROCORP
const KEYS := [EUROCORP, CHURCH, UNGUIDED]

## Auswahl im Editor (Form.option: [Wert, Anzeige, Tooltip]) – MISSION-Tab, Zeile PLAY AS
const ITEMS := [
	[EUROCORP, "EUROCORP", "The ruling syndicate – the classic game. Rival agents are a RIVAL SYNDICATE."],
	[CHURCH, "CHURCH", "Church of the New Epoch – zealots and priests are on your side, EuroCorp and the Unguided hunt you."],
	[UNGUIDED, "UNGUIDED", "The Unguided – punks are on your side, EuroCorp, the Church and the Militia hunt you."],
]

## Kurzname (Abzeichen, Info-Karte der eigenen Agenten) und voller Name (Briefing-Kopf, Kampagnenkarte)
const SHORT_NAMES := {EUROCORP: "EUROCORP", CHURCH: "CHURCH", UNGUIDED: "UNGUIDED"}
const FULL_NAMES := {EUROCORP: "EUROCORP", CHURCH: "CHURCH OF THE NEW EPOCH", UNGUIDED: "THE UNGUIDED"}
## Absender des Briefings, wenn der Autor keinen eingetragen hat (brief.sender "")
const SENDERS := {EUROCORP: "EUROCORP COMMAND", CHURCH: "THE HIGH PRIEST", UNGUIDED: "UNGUIDED CELL"}
## Akzentfarbe: EuroCorp = das Cyan der eigenen Agenten (minimap.gd COL_AGENT), Kirche gold und Unguided violett wie ihre
## Kästen im Kampfmodus und ihre Punkte auf der Minikarte – der Spieler erkennt seine Seite an derselben Farbe wieder.
const COLORS := {EUROCORP: Color(0.3, 0.95, 1.0), CHURCH: Color(1.0, 0.82, 0.3), UNGUIDED: Color(0.85, 0.3, 1.0)}
## Verbündete Stadtfraktion (Schlüssel aus Config.FACTION_OF_ROLE): "" = keine – EuroCorp hat in der Stadt keine eigenen
## Leute, die fremden Agenten ("syndicate") sind die RIVALEN.
const ALLIES := {EUROCORP: "", CHURCH: "church", UNGUIDED: "unguided"}
## Stadtfraktionen, die den Trupp dieser Seite angreifen wie heute die Punks (sobald nah). EuroCorp: keine Sonderregel –
## dort entscheidet allein die bisherige Logik (Rolle, Fahndungsstufe).
const ENEMIES := {EUROCORP: [], CHURCH: ["syndicate", "unguided"], UNGUIDED: ["syndicate", "church", "militia"]}
## Körper der vier Agenten (humanoid_builder-Rolle): EuroCorp im Agentenmantel, die Kirche als Zeloten, Unguided als Punks
const LOOK_ROLES := {EUROCORP: Config.ROLE_AGENT, CHURCH: Config.ROLE_ZEALOT, UNGUIDED: Config.ROLE_PUNK}

## Die KAMPAGNEN (Hauptmenü CAMPAIGN): key = Kampagnen-Schlüssel der Mission (Feld "campaign") UND die Spielerfraktion
## ihrer Missionen. Unguided gibt es nur als Fraktion einzelner Missionen.
const CAMPAIGNS := [
	{"key": EUROCORP, "faction": EUROCORP, "title": "EUROCORP",
		"tagline": "The world runs on EuroCorp. Keep it that way – crush the cults, the gangs and every rival.",
		"color": Color(0.3, 0.95, 1.0)},
	{"key": CHURCH, "faction": CHURCH, "title": "CHURCH OF THE NEW EPOCH",
		"tagline": "The New Epoch has dawned. Break EuroCorp's grip on the world, one city at a time.",
		"color": Color(1.0, 0.82, 0.3)},
]
const CAMPAIGN_KEYS := [EUROCORP, CHURCH]
## Auswahl im Editor (MISSION-Tab, Zeile CAMPAIGN): "" = einzelne Mission
const CAMPAIGN_ITEMS := [
	["", "NONE", "A single mission – listed under SINGLE MISSIONS, always playable."],
	[EUROCORP, "EUROCORP", "Part of the EuroCorp campaign – you play EuroCorp, missions unlock one after another."],
	[CHURCH, "CHURCH", "Part of the Church campaign – you play the Church of the New Epoch, missions unlock one after another."],
]

## Fraktion des laufenden Spiels (siehe Kopf). Nur main.gd setzt sie; Session.reset() stellt DEFAULT wieder her.
## current = Fraktion des LOKALEN Spielers (Multiplayer Stufe 0, 2026-11-17). Regeln, die für einen bestimmten Agenten gelten,
## fragen Squads.faction_of(agent) – für Spieler 1 liefert das wörtlich current, andere Trupps tragen ihre eigene (squad.faction).
static var current := DEFAULT
## E4a (2026-11-23), Vertrag scratchpad e4/VERTRAG.md 5.3 – FACTIONS: NEUTRAL: so sieht die STADT jede Spielerseite ("" = aus, dann
## gilt die echte Fraktion). main setzt ihn in _build_world direkt nach game_mode (Modes-Spalte city_factions "neutral" und START
## options.factions nicht "aligned" → EUROCORP) und löscht ihn in _load_mission, neben Session.reset() und in _exit_tree.
## Aussehen, Absender, Teamfarbe bleiben die gewählte Fraktion (current / squad.faction); die Stadtentscheider fragen city_key().
## Einzelspieler: immer "" → alles wie bisher.
static var city_override := ""


## Fraktion des lokalen Spielers (= current; Multiplayer Stufe 0)
static func local_key() -> String:
	return current


## E4a (2026-11-23), 5.3: Fraktion, mit der die Stadtlogik rechnet – city_override, wenn gesetzt, sonst current
static func city_key() -> String:
	return city_override if city_override != "" else current


## E4a (2026-11-23), 5.3: Stadtsicht setzen ("" = aus; sonst ein gültiger Schlüssel, Unbekanntes = EUROCORP wie sanitize)
static func set_city_override(key: String) -> void:
	city_override = "" if key.strip_edges() == "" else sanitize(key)


## Gültiger Schlüssel aus einem Feld, das von Hand auch Unsinn sein kann; Unbekanntes = EuroCorp (das bisherige Spiel)
static func sanitize(value: Variant) -> String:
	var key := ("" if value == null else str(value)).strip_edges().to_lower()
	return key if KEYS.has(key) else DEFAULT


## Spielt der Spieler das bisherige Spiel (EuroCorp)? key "" = die laufende Fraktion (current)
static func is_default(key := "") -> bool:
	return (current if key == "" else key) == EUROCORP


## Kurzname in Großbuchstaben ("EUROCORP", "CHURCH", "UNGUIDED")
static func display(key: String) -> String:
	return str(SHORT_NAMES.get(sanitize(key), SHORT_NAMES[DEFAULT]))


## Voller Name ("CHURCH OF THE NEW EPOCH")
static func full_name(key: String) -> String:
	return str(FULL_NAMES.get(sanitize(key), FULL_NAMES[DEFAULT]))


## Verbündete Stadtfraktion ("" | "church" | "unguided")
static func ally(key: String) -> String:
	return str(ALLIES.get(sanitize(key), ""))


## Stadtfraktionen, die diese Seite angreifen. NUR LESEN – die Liste ist eine Konstante (ein append wäre ein Fehler);
## sie wird in der Kampflogik je Figur gefragt und deshalb nicht kopiert.
static func enemies(key: String) -> Array:
	return ENEMIES.get(sanitize(key), ENEMIES[DEFAULT])


## Rolle, deren Körper die Agenten tragen (Config.ROLE_AGENT / ROLE_ZEALOT / ROLE_PUNK)
static func look_role(key: String) -> String:
	return str(LOOK_ROLES.get(sanitize(key), Config.ROLE_AGENT))


## Absender des Briefings ohne eigenen Eintrag
static func sender(key: String) -> String:
	return str(SENDERS.get(sanitize(key), SENDERS[DEFAULT]))


## Akzentfarbe der Seite (Menü, Briefing, Abzeichen)
static func color(key: String) -> Color:
	return COLORS.get(sanitize(key), COLORS[DEFAULT])


## Wie die fremden Agenten (Config.ROLE_RIVAL_AGENT, Stadtfraktion "syndicate") heißen: Wer selbst EuroCorp ist, trifft
## auf ein RIVALISIERENDES Syndikat; für die Kirche und die Unguided SIND sie EuroCorp.
static func rival_label(key: String) -> String:
	return "RIVAL SYNDICATE" if sanitize(key) == EUROCORP else "EUROCORP"


# ==============================================================================
#  KAMPAGNEN
# ==============================================================================

## Gültiger Kampagnen-Schlüssel; Unbekanntes und "" = keine Kampagne ("")
static func sanitize_campaign(value: Variant) -> String:
	var key := ("" if value == null else str(value)).strip_edges().to_lower()
	return key if CAMPAIGN_KEYS.has(key) else ""


## Eintrag aus CAMPAIGNS ({key, faction, title, tagline, color}); {} = keine Kampagne
static func campaign(key: String) -> Dictionary:
	for entry: Dictionary in CAMPAIGNS:
		if str(entry["key"]) == key:
			return entry
	return {}


## Spielerfraktion einer Kampagne; "" = keine Kampagne (die Mission bestimmt ihre Fraktion selbst)
static func campaign_faction(key: String) -> String:
	var entry := campaign(key)
	return str(entry["faction"]) if not entry.is_empty() else ""


## Titel einer Kampagne ("CHURCH OF THE NEW EPOCH"); "" = keine Kampagne
static func campaign_title(key: String) -> String:
	var entry := campaign(key)
	return str(entry["title"]) if not entry.is_empty() else ""
