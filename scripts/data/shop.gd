extends RefCounted
## shop.gd – PREISE der Waffenkammer (ARMOURY im Menü) und des Cyber-Labors (CYBER LAB), dazu das Startgeld eines neuen
## Spielerprofils (Nutzerwunsch 2026-10-05: „Mit Geld kauft man im Menü Waffen und Ausrüstung“).
##
## Reine Daten, keine Oberfläche, kein Szenenzugriff: Das Profil (scripts/mission/profiles.gd) bucht damit, das Menü
## zeigt damit an. EINE Tabelle für alle – sonst stünde im Laden ein anderer Preis als der, der abgebucht wird.
##
## Staffelung nach der Spielphase aus weapons.gd ("phase") und danach, was die Waffe im Kampf leistet (Werte aus
## scripts/combat/weapon_stats.gd): früh 400–1.500, mitte 2.000–6.000, spät 7.000–20.000. Innerhalb einer Phase ist das
## teurer, was mehr Lagen allein entscheidet (Fernkampf mit Durchschlag, Flächenschaden, Bekehren von Polizei). Die
## Gürtelausrüstung (Medikit, Auto Medikit) hat feste Preise außerhalb dieser Bänder: ein Medikit ist Verbrauchsgut.

const Weapons = preload("res://scripts/data/weapons.gd")

## Guthaben eines neuen Profils: reicht für ein, zwei frühe Käufe, aber für keine Waffe der Mittelphase außer der
## billigsten – die erste Mission soll sich lohnen.
const START_CREDITS := 3000

## Körperteile der Agenten-Modifikationen (CYBER LAB) – DIE Liste, die auch agent_mods.gd (PARTS) verwendet. Hier, weil
## das Profil sie beim Laden prüft und das Profil nichts aus scripts/characters laden soll (es wird im Menü gebraucht,
## lange bevor es Agenten gibt).
## SEIT 2026-10-12 VIER TEILE (Nutzer: „Teile: Brust, Arm, Kopf, Beine. Die Brust ist immer Pflicht, sonst kann man
## nichts anbringen“): CHEST zuerst – ohne Brust-Stufe 1 lässt sich nichts anderes NEU einbauen (Profiles.mod_problem).
## HEAD vereint die früheren EYES und BRAIN, CHEST das frühere HEART (alte Spielstände: migrate_mods).
const PARTS := ["chest", "arms", "head", "legs"]
## Teil, ohne das kein anderes eingebaut werden kann
const PART_REQUIRED := "chest"
## Alte Körperteile (bis 2026-10-12: sechs) -> das Teil, in dem sie aufgegangen sind. Die Stufe des neuen Teils ist das
## MAXIMUM aus allen, die darauf fallen – niemand verliert beim Laden eine Stufe, die er bezahlt hat (die Doppelkäufe
## schenkt das Spiel ihm; eine Erstattung gäbe es nur gegen eine Rechnung, die es nie gab).
const PART_MIGRATION := {"heart": "chest", "eyes": "head", "brain": "head"}
## Höchste Stufe je Körperteil (0 = Original, 3 = voll ausgebaut)
const MOD_MAX := 3
## Kosten, um Stufe 1 / 2 / 3 zu ERREICHEN (Index = Zielstufe; Stufe 0 kostet nichts). Je Körperteil und je Agent – vier
## Agenten voll auszubauen kostet 4 x 4 x 14.500 = 232.000 und ist damit ein Ziel für eine ganze Kampagne.
const MOD_COST := [0, 1500, 4000, 9000]

## Schlüssel der Spielphasen in weapons.gd (deutsch, wie dort) -> englische Schlüssel für Menü und Gruppierung
const PHASE_KEYS := {"früh": "early", "mitte": "mid", "spät": "late"}
const PHASES := ["early", "mid", "late"]
const PHASE_TITLES := {"early": "EARLY", "mid": "MID", "late": "LATE"}

## Preis in Credits je Waffen-/Ausrüstungs-Kennung aus weapons.gd – alle 29, in der Reihenfolge des Katalogs.
const PRICES := {
	# --- Früh: Straßenausrüstung ---------------------------------------------------------
	"uzi": 400,               # leicht, schwach – die Reservewaffe
	"minigun": 1200,          # schwer, weit, knackt zu mehreren sogar Autos
	"persuadertron": 1100,    # das Werkzeug des Syndikats: Gefolge statt Munition
	"razor_wire": 800,        # Sperre für einen Eingang
	"knockout_gas": 500,      # nur betäuben
	"psycho_gas": 700,        # Chaos stiften – unberechenbar
	"medikit": 300,           # Verbrauchsgut (Gürtel)
	"high_explosive": 1500,   # 160 Schaden auf 7 m, beschädigt Häuser
	"disrupter": 900,         # Gegenmittel gegen fremde Persuadertrons
	"flamer": 1000,           # kurz, aber verheerend gegen Gruppen
	# --- Mitte -------------------------------------------------------------------------
	"long_range_rifle": 4000, # 95 Schaden auf 70 m, schießt durch drei Personen
	"repulsor_rifle": 2000,   # kein Schaden – stößt und entwaffnet
	"electron_mace": 2500,    # schwächer, dafür Kettenblitz
	"pulse_laser": 3000,      # aufladbar, voll geladen tödlich
	"ion_mine": 3000,         # EMP: hält Autos an, befreit Bekehrte
	"remote_explosive": 1800, # Haftbombe mit Fernzünder (2026-10-19): Wand, Auto, Objekt – zündet auf Klick
	"launcher": 5000,        # zielsuchende Rakete mit Streubomben
	"clone_shield": 3500,     # Tarnung, die selbst Polizeiscanner täuscht
	"cerberus_iff": 4500,     # eigenständiger Geschützturm
	"nuclear_grenade": 6000,  # 400 Schaden auf 16 m
	# --- Spät --------------------------------------------------------------------------
	"plasma_lance": 14000,    # Dauerstrahl, 60 Schaden je Sekunde
	"satelite_rain": 20000,   # Orbitalschlag – die teuerste Zerstörung
	"persuadertron_2": 11000, # bekehrt auch Polizei, Miliz, Kirche, fremde Agenten
	"trigger_wire": 7000,     # explodierender Draht
	"auto_medikit": 4000,     # Gürtel: heilt von selbst bei schwerer Verletzung
	"chromotap": 9000,        # Zeitblase: alle darin in Zeitlupe (seit 2026-10-19, vorher Lebensenergie absaugen)
	"stasis_field": 12000,    # Zeitlupen-Kuppel
	"displacertron": 10000,   # Schutzkuppel (Halbkugel), die alles von außen reflektiert
	"graviton_gun": 17000,    # Schwarzes Loch
	"molecular_dissolver": 8000, # MD-9: lautlos, für Scanner unsichtbar
}


## Preis in Credits; -1 = keine Ware dieses Ladens (unbekannte Kennung). Nie 0 für Unbekanntes – sonst sähe ein Tippfehler
## wie ein Geschenk aus.
static func price(weapon_id: String) -> int:
	return int(PRICES.get(weapon_id, -1))


## Kosten, um die Stufe level (1..MOD_MAX) zu erreichen; 0 für Stufe 0 oder darunter, -1 über MOD_MAX (gibt es nicht)
static func mod_cost(level: int) -> int:
	if level <= 0:
		return 0
	if level > MOD_MAX:
		return -1
	return int(MOD_COST[level])


## Eine Mod-Stufe aus dem, was JSON oder ein Aufrufer liefert (int, float, Text), auf 0..MOD_MAX begrenzt; alles andere 0
static func mod_value(value: Variant) -> int:
	var n := 0
	if value is int:
		n = value
	elif value is float:
		n = int(value) if is_finite(value) else 0
	elif value is String and (value as String).strip_edges().is_valid_int():
		n = (value as String).strip_edges().to_int()
	return clampi(n, 0, MOD_MAX)


## Mods in die vier Teile von heute überführen: {chest, arms, head, legs} mit Stufen 0..MOD_MAX. Alte Schlüssel
## (heart/eyes/brain, PART_MIGRATION) gehen im neuen Teil auf (Maximum), alles Unbekannte fällt weg. Gibt IMMER ein
## neues Dictionary zurück – auch für schon umgestellte Mods (dann nur zurechtgerückt), also beliebig oft anwendbar.
static func migrate_mods(raw: Dictionary) -> Dictionary:
	var out := {}
	for part: String in PARTS:
		out[part] = mod_value(raw.get(part, 0))
	for old: String in PART_MIGRATION:
		if raw.has(old):
			var into := str(PART_MIGRATION[old])
			out[into] = maxi(int(out[into]), mod_value(raw[old]))
	return out


## Spielphase einer Kennung als englischer Schlüssel ("early" | "mid" | "late"); unbekannt = "early"
static func phase(weapon_id: String) -> String:
	var raw := str(Weapons.WEAPONS.get(weapon_id, {}).get("phase", "früh"))
	return str(PHASE_KEYS.get(raw, "early"))


## Reihenfolge der Waffenkammer: erst die Waffen (alles, was man in die Hand nimmt) nach Phase und darin nach Preis,
## dann die Gürtelausrüstung nach Preis. Gleich teure in der Reihenfolge des Katalogs (stabil – das Raster springt nicht).
static func catalogue() -> Array[String]:
	var ids: Array[String] = []
	for weapon_id: String in Weapons.WEAPONS:
		ids.append(weapon_id)
	var rank := {}
	for i in ids.size():
		rank[ids[i]] = i
	ids.sort_custom(func(a: String, b: String) -> bool:
		var ka := [1 if Weapons.is_item(a) else 0, PHASES.find(phase(a)), price(a), int(rank[a])]
		var kb := [1 if Weapons.is_item(b) else 0, PHASES.find(phase(b)), price(b), int(rank[b])]
		for i in ka.size():
			if int(ka[i]) != int(kb[i]):
				return int(ka[i]) < int(kb[i])
		return false)
	return ids
