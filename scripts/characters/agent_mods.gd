extends RefCounted
## agent_mods.gd – KÖRPER-MODIFIKATIONEN der Agenten (CYBER LAB; Nutzerwunsch 2026-10-05: „das Spiel merkt sich je
## Benutzer … die Modifikationen meiner Agenten“). VIER Körperteile, je Stufe 0..3 (0 = Original, gekauft mit
## Shop.MOD_COST, gespeichert im Spielerprofil je Agent: profile.agents[slot].mods = {"chest": 1, "legs": 2, …}).
##
## SEIT 2026-10-12 (Nutzer: „Teile: Brust, Arm, Kopf, Beine. Die Brust ist immer Pflicht, sonst kann man nichts
## anbringen“): aus sechs Teilen wurden vier. HEAD = die früheren EYES + BRAIN, CHEST = die frühere CHEST + HEART und
## dazu das INVENTAR-RASTER (inventory.gd GRID_BY_CHEST: 8x4 / 8x6 / 10x6 / 10x8 – „Waffen sollen mehr Platz einnehmen
## und weniger Inventarplatz, es sei denn, du hast ein Chest-Upgrade“). Ohne Brust-Stufe 1 wird nichts anderes NEU
## eingebaut (Profiles.mod_problem: INSTALL A CHEST FIRST); was ein alter Spielstand schon hat, bleibt (migrate).
##
## WIRKUNG (Zahlen in den Tabellen unten, Fundstellen in agent.gd / walker.gd / agent_scanner.gd):
##   CHEST  ankommender Schaden            – agent.apply_damage (und der Autounfall in take_hit, nicht doppelt)
##          Ausdauer-Verbrauch und -Erholung (walker), Selbstheilung mit Pause nach jedem Treffer (agent._vitals_refresh)
##          Inventar-Raster                – agent.grid_size() liest die Brust-Stufe aus agent.mods (Inventory.grid_for)
##   ARMS   Nachladezeit, Hitze je Schuss  – agent.reload_mult / heat_mult; combat.gd liest sie beim Schützen
##   HEAD   Streuung (agent.aim_spread), Reichweite und Dauer des automatischen Scans (agent_scanner.gd), Dauer von
##          Betäubung und Psycho (agent.stun / go_psycho); Stufe 3: der einfache Persuadertron bekehrt POLIZEI
##          (combat.persuade_check fragt agent.persuades_police())
##   LEGS   Renntempo                      – ins GRUNDTEMPO (agent.setup), nie in speed_factor: das gehört der
##                                            Marschkolonne und dem Gefolge, die es überschreiben bzw. zurückschreiben
##
## WER RUFT WAS: squad.spawn holt die Stufen (Profiles.agent_mods(i) – leer ohne Profil und im Editor-Test) und baut den
## Agenten mit
##     agent.setup(Config.AGENT_SPEED * AgentMods.speed_mult(mods), …)
##     agent.setup_agent(…)
##     AgentMods.apply(agent, mods)
## Im Einsatz kauft das Inventar im CYBER LAB (cyber_labs.gd) und der Agent baut nach der OP mit install_mod ein. Die
## Anzeigen nehmen PARTS, MAX_LEVEL, title(), describe(), details(), hint().
##
## NEUTRAL OHNE PROFIL: Jedes Feld am Agenten ist mit dem Wert der Stufe 0 vorbelegt (1.0 bzw. 0.0, Scanradius =
## Config.SCAN_AUTO_RANGE). Eine Multiplikation mit 1.0 ist in Gleitkomma exakt, und hier wird nie gewürfelt – Passanten,
## Gegner und Spiele ohne Benutzer laufen Bit für Bit wie vorher.

const Config = preload("res://scripts/config.gd")
const Shop = preload("res://scripts/data/shop.gd")
const Inventory = preload("res://scripts/data/inventory.gd")

## Die Körperteile in der Reihenfolge des CYBER LAB – DIESELBE Liste wie im Profil (Shop.PARTS), nicht abgeschrieben:
## Ein Teil, das nur hier stünde, würde nie gespeichert; eines, das nur dort stünde, wirkte nie.
const PARTS: Array = Shop.PARTS
## Höchste Stufe je Körperteil (Shop.MOD_MAX)
const MAX_LEVEL: int = Shop.MOD_MAX
## Ohne dieses Teil (Stufe >= 1) baut das Labor nichts anderes ein (Shop.PART_REQUIRED)
const REQUIRED: String = Shop.PART_REQUIRED

const TITLES := {"chest": "CHEST", "arms": "ARMS", "head": "HEAD", "legs": "LEGS"}

## Ein Satz je Körperteil (Erklärung unter der Zeile, Satzschreibung). Die Brust nennt die Regel – sonst wüsste der
## Spieler nicht, warum ARMS/HEAD/LEGS gesperrt sind.
const HINTS := {
	"chest": "Armour, a boosted heart and a bigger inventory. Required for every other implant.",
	"arms": "Reinforced arms: faster reloads, weapons heat up more slowly.",
	"head": "Targeting eyes and brain chip: better aim, wider and quicker scans, gas wears off sooner. Level 3 converts police.",
	"legs": "Synthetic leg muscles: your agent sprints faster.",
}

# --- Stufentabellen: Index = Stufe 0..3. Stufe 0 MUSS der Grundwert am Agenten sein (siehe Kopf) ----------------------
## CHEST: Anteil des Schadens, der ankommt (eine NPC-Uzi: 2,1 → 1,47 auf Stufe 3). max_health bleibt 100 – die
## Medikit-Schwellen (AUTO_MEDIKIT_BELOW, Heilung 60) sind absolute Werte und passten sonst nicht mehr.
const CHEST_DAMAGE := [1.0, 0.9, 0.8, 0.7]
## CHEST (früher HEART): Ausdauer-Verbrauch beim Rennen (30 s Dauerlauf → ~35 / 43 / 55 s), Erholung, Selbstheilung HP/s
const CHEST_DRAIN := [1.0, 0.85, 0.70, 0.55]
const CHEST_RECOVER := [1.0, 1.25, 1.5, 1.75]
const CHEST_HEAL := [0.0, 0.3, 0.6, 1.0]
## Sekunden ohne Treffer, bevor die Selbstheilung (wieder) einsetzt – im Gefecht heilt niemand
const CHEST_HEAL_PAUSE := 5.0
## ARMS: Nachladezeit und Hitze je Schuss
const ARMS_RELOAD := [1.0, 0.9, 0.8, 0.7]
const ARMS_HEAT := [1.0, 0.9, 0.8, 0.7]
## HEAD (früher EYES): Streuung (Uzi im Stehen 4,0° → 2,8°), Zuschlag auf den Scanradius (Config.SCAN_AUTO_RANGE + 0 /
## 2 / 4 / 6 m – nie den Radius fest hinschreiben, immer _scan_range), Scandauer
const HEAD_SPREAD := [1.0, 0.9, 0.8, 0.7]
const HEAD_RANGE_ADD := [0.0, 2.0, 4.0, 6.0]
const HEAD_SCAN_TIME := [1.0, 0.85, 0.7, 0.55]
## HEAD (früher BRAIN): Dauer von Betäubung und Psycho. Die Gaswolke frischt beides alle 0,2 s auf – kürzer wird die
## Zeit NACH ihr.
const HEAD_STATUS := [1.0, 0.85, 0.7, 0.55]
## Ab dieser Stufe bekehrt der einfache Persuadertron auch Polizei (Miliz, Church, fremde Agenten bleiben dem
## Persuadertron 2 vorbehalten)
const HEAD_POLICE_LEVEL := 3
## LEGS: Renntempo 6,0 / 6,3 / 6,6 / 6,9 m/s. Gehen bleibt 3 m/s (agent.walk_gait rechnet WALK_SPEED / speed).
const LEGS_SPEED := [1.0, 1.05, 1.10, 1.15]


## Stufe eines Körperteils, 0..MAX_LEVEL. Nachsichtig mit dem, was aus JSON kommt (Zahlen als float, Text). Alte
## Schlüssel (heart/eyes/brain) zählen für ihr neues Teil mit – so wirkt auch ein Dictionary, das noch keiner
## umgestellt hat.
static func level(mods: Dictionary, part: String) -> int:
	var n := Shop.mod_value(mods.get(part, 0))
	for old: String in Shop.PART_MIGRATION:
		if str(Shop.PART_MIGRATION[old]) == part and mods.has(old):
			n = maxi(n, Shop.mod_value(mods[old]))
	return n


## Alte Mods (sechs Teile, bis 2026-10-12) in die vier von heute: head = max(eyes, brain), chest = max(chest, heart),
## alte Schlüssel fallen weg. Immer ein neues Dictionary (Shop.migrate_mods – dieselbe Regel wie im Profil).
static func migrate(mods: Dictionary) -> Dictionary:
	return Shop.migrate_mods(mods)


## Alle vier Körperteile mit ihrer Stufe (fehlende = 0, alte Schlüssel umgestellt)
static func normalize(mods: Dictionary) -> Dictionary:
	return migrate(mods)


## Irgendein Körperteil über Stufe 0?
static func has_any(mods: Dictionary) -> bool:
	for part: String in PARTS:
		if level(mods, part) > 0:
			return true
	return false


## Inventar-Raster bei diesen Mods (Spalten x Zeilen) – folgt der Brust-Stufe (Inventory.grid_for)
static func grid_of(mods: Dictionary) -> Vector2i:
	return Inventory.grid_for(level(mods, "chest"))


## LEGS: Faktor für das Grundtempo in agent.setup (squad.spawn) – 1.0 ohne Modifikation
static func speed_mult(mods: Dictionary) -> float:
	return float(LEGS_SPEED[level(mods, "legs")])



## Alle übrigen Wirkungen an einen frisch gebauten Agenten schreiben (nach setup und setup_agent). Das Tempo nicht –
## das steckt schon in setup (die Navigation rechnet dort einmal max_speed = speed × 3). Leere mods setzen genau die
## Grundwerte, die der Agent ohnehin hat. Für alles, was kein Spieler-Agent ist, tut es nichts. Das Raster liest der
## Agent selbst aus mods (grid_size) – darum steht es hier nicht.
static func apply(agent, mods: Dictionary) -> void:
	if agent == null or not is_instance_valid(agent) or not ("damage_taken_mult" in agent):
		return
	var chest := level(mods, "chest")
	var arms := level(mods, "arms")
	var head := level(mods, "head")
	agent.mods = normalize(mods) if has_any(mods) else {}
	agent.damage_taken_mult = float(CHEST_DAMAGE[chest])
	agent.stamina_drain_mult = float(CHEST_DRAIN[chest])
	agent.stamina_regen_mult = float(CHEST_RECOVER[chest])
	agent.health_regen = float(CHEST_HEAL[chest])
	agent.health_regen_pause = CHEST_HEAL_PAUSE
	agent.reload_mult = float(ARMS_RELOAD[arms])
	agent.heat_mult = float(ARMS_HEAT[arms])
	agent.aim_mult = float(HEAD_SPREAD[head])
	agent.scan_range = Config.SCAN_AUTO_RANGE + float(HEAD_RANGE_ADD[head])
	agent.scan_time_mult = float(HEAD_SCAN_TIME[head])
	agent.status_time_mult = float(HEAD_STATUS[head])
	agent.police_persuasion = head >= HEAD_POLICE_LEVEL


# ==============================================================================
#  TEXTE (Inventar / CYBER LAB, Briefing, Endbildschirm)
# ==============================================================================

## Name des Körperteils ("LEGS"); unbekannt = in Großbuchstaben, wie es ist
static func title(part: String) -> String:
	return str(TITLES.get(part, part.to_upper()))


## Ein erklärender Satz zum Körperteil ("" = unbekannt)
static func hint(part: String) -> String:
	return str(HINTS.get(part, ""))


## Wirkung einer Stufe in EINER kurzen Zeile, z. B. "RUN SPEED +10 %" – sie steht in einer schmalen Zeile des Inventars,
## darum knapp und mit einfachem „ · “. Stufe 0: "NO UPGRADE"; unbekanntes Teil: "". Für die Vorschau einer Aufrüstung
## describe(part, level + 1).
static func describe(part: String, p_level: int) -> String:
	if not TITLES.has(part):
		return ""
	var lv := clampi(p_level, 0, MAX_LEVEL)
	if lv == 0:
		return "NO UPGRADE"
	match part:
		"chest":
			# Das Raster gleich an zweiter Stelle: Wird die Zeile zu schmal und hinten abgeschnitten, bleibt es lesbar
			return "DMG %s · GRID %s · STAMINA %s · HEAL %s/S" % [_percent(CHEST_DAMAGE[lv]), _grid_text(lv),
				_percent(CHEST_DRAIN[lv]), _rate(CHEST_HEAL[lv])]
		"arms":
			return "RELOAD %s · HEAT %s" % [_percent(ARMS_RELOAD[lv]), _percent(ARMS_HEAT[lv])]
		"head":
			var line := "AIM %s · SCAN %d M · STUN %s" % [_percent(HEAD_SPREAD[lv]), _scan_range(lv),
				_percent(HEAD_STATUS[lv])]
			if lv >= HEAD_POLICE_LEVEL:
				line += " · CONVERTS POLICE"
			return line
		"legs":
			return "RUN SPEED " + _percent(LEGS_SPEED[lv])
	return ""


## Jede Wirkung einer Stufe als eigene Zeile (Detailtafel / Tooltip). Stufe 0 oder unbekannt: leer.
static func details(part: String, p_level: int) -> Array[String]:
	var out: Array[String] = []
	var lv := clampi(p_level, 0, MAX_LEVEL)
	if lv == 0 or not TITLES.has(part):
		return out
	match part:
		"chest":
			out.append("DAMAGE TAKEN " + _percent(CHEST_DAMAGE[lv]))
			out.append("STAMINA DRAIN " + _percent(CHEST_DRAIN[lv]))
			out.append("STAMINA RECOVERY " + _percent(CHEST_RECOVER[lv]))
			out.append("HEALS %s HP/S, %d S AFTER THE LAST HIT" % [_rate(CHEST_HEAL[lv]), int(CHEST_HEAL_PAUSE)])
			out.append("INVENTORY GRID %s" % _grid_text(lv))
		"arms":
			out.append("RELOAD TIME " + _percent(ARMS_RELOAD[lv]))
			out.append("WEAPON HEAT PER SHOT " + _percent(ARMS_HEAT[lv]))
		"head":
			out.append("AIM SPREAD " + _percent(HEAD_SPREAD[lv]))
			out.append("AUTO-SCAN RANGE %d M" % _scan_range(lv))
			out.append("AUTO-SCAN TIME " + _percent(HEAD_SCAN_TIME[lv]))
			out.append("STUN / PSYCHO TIME " + _percent(HEAD_STATUS[lv]))
			if lv >= HEAD_POLICE_LEVEL:
				out.append("PERSUADERTRON CONVERTS POLICE")
		"legs":
			out.append("RUN SPEED %s (%.1f M/S)" % [_percent(LEGS_SPEED[lv]), Config.AGENT_SPEED * float(LEGS_SPEED[lv])])
	return out


## Alle aktiven Modifikationen eines Agenten, eine Zeile je aufgerüstetem Körperteil in der Reihenfolge von PARTS,
## z. B. "LEGS 2/3  ·  RUN SPEED +10 %". Ohne Modifikation leer (die Anzeige entscheidet, was sie dann zeigt).
static func effect_lines(mods: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for part: String in PARTS:
		var lv := level(mods, part)
		if lv > 0:
			out.append("%s %d/%d  ·  %s" % [title(part), lv, MAX_LEVEL, describe(part, lv)])
	return out


## Faktor als Prozent mit Vorzeichen: 1.10 → "+10 %", 0.85 → "-15 %" (ASCII-Minus: jede Schrift des Spiels hat es)
static func _percent(mult: float) -> String:
	var p := roundi((mult - 1.0) * 100.0)
	return ("+" if p > 0 else "") + str(p) + " %"


## HP/s mit einer Nachkommastelle ("0.3", "1.0")
static func _rate(value: float) -> String:
	return "%.1f" % value


## Scanradius einer Kopf-Stufe in ganzen Metern – immer aus Config.SCAN_AUTO_RANGE gerechnet, nie fest hingeschrieben
static func _scan_range(lv: int) -> int:
	return roundi(Config.SCAN_AUTO_RANGE + float(HEAD_RANGE_ADD[clampi(lv, 0, MAX_LEVEL)]))


## Inventar-Raster einer Brust-Stufe als Text ("8x6")
static func _grid_text(lv: int) -> String:
	var grid := Inventory.grid_for(lv)
	return "%dx%d" % [grid.x, grid.y]
