extends RefCounted
## onslaught_plan.gd – ONSLAUGHT (2026-11-24): WELLENPLAN, KISTEN, WERTUNG des Wellenmodus (Vertrag scratchpad onslaught/VERTRAG.md
## 2.–5., Schnittstelle S2). Nur statisch: Konstanten und statische Funktionen, KEIN Zustand, kein Zufall außer dem übergebenen
## RandomNumberGenerator (crate_items), kein print. Andere Dateien laden es per load() (Vertrag 14: nie preload einer Datei eines
## anderen Trupps).
## - wave(n, players): Wellen 1–10 wörtlich aus der Tafel (Vertrag 3), ab 11 ein Kreis über die Vorlagen 6–10 mit Stufe t
##   (Zahl × (1 + TIER_COUNT·t), LP × (1 + TIER_HP·t), Waffen statt Masse, zusätzliche Rivalen-Shuttles in den Vorlagen 8 und 10,
##   Spinnen min(2 + t, 3)). Spielerzahl p: Zahl × SCALE[p] (kaufmännisch, ≥ 1), LP × HP_P[p] (Spinne eingeschlossen),
##   Spinnen +1 ab p ≥ 3 (höchstens 3 im Plan; gleichzeitig höchstens SPIDERS_MAX – das regelt der WaveDirector).
## - crate_items/crate_label: Inhalt und Ansage einer Nachschub-Kiste (Vertrag 4).
## - payout: Auszahlung je Spieler (Vertrag 5). rule_lines: die fünf Sätze der Regelkarte (Vertrag 1).
## - sites_of: liest mission.mp.onslaught (Kartenblock S1) und liefert Vector3 – {} wenn unbrauchbar.
## Regeln nur nach MODUS (diese Datei gilt nur in ONSLAUGHT), SPIELERZAHL der Partie und FIGURENART (Vertrag 11).

const Weapons = preload("res://scripts/data/weapons.gd")   # Anzeigenamen für crate_label
const Config = preload("res://scripts/config.gd")          # SPIDER_HEALTH (Grundwert der Spinne, Faktor in spiders.spawn)

# --- Ablauf (Vertrag 2) ---------------------------------------------------------------------------------------------------
const PREP_S := 15.0            # GO bis Welle 1
const BREAK_S := 20.0           # Pause nach einer Welle
const BOSS_BREAK_S := 25.0      # ... vor einer Bosswelle
const END_DELAY_S := 3.0        # Entscheidung bis Abrechnung
const CRATE_MID_S := 90.0       # Mittwellen-Kiste, wenn die Welle so lange läuft (einmal je Welle)

# --- Wellen (Vertrag 3) ---------------------------------------------------------------------------------------------------
const SCALE := [1.0, 1.6, 2.2, 2.8]        # Zahl je Gruppe nach Spielerzahl 1..4
const HP_P := [1.0, 1.15, 1.3, 1.45]       # Lebenspunkte nach Spielerzahl 1..4 (Spinne eingeschlossen)
const CAP := [12, 15, 18, 20]              # gleichzeitig lebende Gegner nach Spielerzahl 1..4
const SPIDER_SLOTS := 3                    # Plätze, die eine Spinne im Deckel belegt
const SPIDERS_MAX := 2                     # Spinnen gleichzeitig
const SPIDERS_PLAN_MAX := 3                # Spinnen je Bosswelle im Plan (min(2 + t, 3), Vertrag 3)
const TIER_COUNT := 0.15                   # Stufe t: Zahl × (1 + TIER_COUNT·t)
const TIER_HP := 0.15                      # Stufe t: LP × (1 + TIER_HP·t)
const SPAWN_GAP_S := 0.35                  # höchstens eine Figur je so viele Sekunden (und nie zwei im selben Bild)
const GROUP_MAX := 5                       # Figuren je Gruppe aus EINEM Tor
const GROUP_GAP_S := 3.0                   # zwischen zwei Gruppen
const GATE_MIN_M := 40.0                   # Tor/Pad nur so weit von jedem lebenden Agenten
const ALERT_M := 70.0                      # Alarmweite der Wellenfiguren (Meta mission_hostile)
const SPIDER_ALERT_M := 80.0               # Alarmweite der Spinne (Vertrag 3: alert 80)
const HUNT_REPATH_S := 1.5                 # Jagd: je Figur so oft neu bewerten
const HUNT_PER_FRAME := 4                  # ... höchstens so viele Neubewertungen je Bild (Vertrag 12)
## JAGD+LEBEN (2026-11-24), K11 (Nutzer: „die welle soll mich jagen … sie kommen zu mir“): immer im Lauf (vorher erst ab 25 m, 1,5),
## 1,8 × 2,2 m/s = 3,96 m/s – der weiteste Torweg (W, 110,8 m) in ~28 s; festgefahren schon nach 6 s (vorher 20 s)
const RUN_FAR_M := 0.0                     # weiter weg: rennen (0 = immer; die Jagd rennt seit K9 ohnehin immer)
const RUN_FACTOR := 1.8                    # Tempo beim Rennen (Spiegel: npc_tactics.HORDE_SPEED; Story: mission_runner.RUN_FACTOR 1,5)
const PROVOKE_S := 6.0                     # npc_combat.provoke je Figur so oft
const STRAGGLER_N := 3                     # Nachzügler: höchstens so viele am Leben ...
const STRAGGLER_S := 25.0                  # ... seit so vielen Sekunden (Warteschlange leer)
const STRAGGLER_MARK_S := 5.0              # Marken auf der Minikarte so oft
const STUCK_M := 2.0                       # festgefahren: weniger als so viel Weg ...
const STUCK_S := 6.0                       # ... in so vielen Sekunden
const STORM_COST_M := 20.0                 # Zielwahl: ein Ziel in einem anderen Haus / auf einer anderen Etage kostet so viel mehr Weg
const STORM_FAILS := 2                     # Sturm so oft festgefahren -> Rückfall Belagerung vor der Tür
const STUCK_SIDESTEP_M := 6.0              # sichtbar festgefahren: so weit daneben ausweichen (Vertrag 3)
const STUCK_VIEW_MARGIN := 4.0             # activity.in_view_i-Rand: so weit außerhalb des Bildes zählt noch als „in Sicht“
const REQUEUE_SWITCH := 2                  # nach so vielen Wiederholungen ein anderes Tor als zuletzt
const SIEGE_DOOR_M := 2.5                  # Belagerung: so weit vor der Tür
const SHUTTLE_RETRY_S := 2.0               # abgelehnter Shuttle-Auftrag: so oft neu versuchen ...
const SHUTTLE_FALLBACK_S := 10.0           # ... und nach so langer Zeit aus einem Tor
const SHUTTLE_DEADLINE_S := 50.0           # angenommen, aber kein Rückruf bis dahin: Flug verfallen (dropship.gd Frist)
const SPIDER_WAKE_S := 600.0               # wake_spider direkt nach spawn ...
const SPIDER_REWAKE_S := 60.0              # ... und so oft erneuert
const ONS_TEAM := "hostile"                # EINE Missionsseite für Fußfiguren und Spinnen (E13)

# --- Passanten / Hafenarbeiter (JAGD+LEBEN 2026-11-24, Auftrag „mehr Leben“ – WaveDirector._civ_*) ------------------------------
## Bei Wellenbeginn fliehen alle Passanten der Karte (ohne mission_team/ons_wave) weg von den Toren der Welle (pedestrian.panic), in
## der Welle bleiben sie, wo sie hinkamen (hold_for) und rennen erneut, sobald eine Wellenfigur nah kommt; in der Pause gehen sie
## zurück an ihren Platz. Keine Ziele der Welle, nie ein Abschuss (unit_died nur für eigene Figuren), keine Fahndung (heat_off).
const CIV_META := "dock_worker"            # Kennung des Trupps LEBEN (fehlt sie, gilt jeder Passant ohne mission_team/ons_wave)
const CIV_SCAN_S := 2.0                    # neue Passanten so oft suchen
const CIV_FLEE_S := 5.0                    # bestellte Panik bei Wellenbeginn (pedestrian streut × 0,75–1,3)
const CIV_REFLEE_S := 3.5                  # ... erneut, wenn eine Wellenfigur näher als CIV_NEAR_M kommt
const CIV_NEAR_M := 14.0
const CIV_PUSH_MIN_M := 10.0               # Fluchtrichtung: Abstoßung je Tor ~ 1/max(Abstand, das)
const CIV_HIDE_S := 30.0                   # in der Welle so lange stehen, wo die Flucht endete (dann erneut)
const CIV_HOME_M := 3.0                    # in der Pause zurück, wenn weiter weg als das

# --- Kisten (Vertrag 4) ---------------------------------------------------------------------------------------------------
const CRATE_MIN_M := 15.0                  # Kistenpunkt so weit vom Mittel der lebenden Agenten ...
const CRATE_MAX_M := 45.0                  # ... höchstens so weit
const CRATE_AREA_M := 17.0                 # Bereichsring auf der Minikarte (dropship beamt 9–17 m daneben)
const CRATE_LIFE_S := 75.0                 # so lange steht die Bake
## Sonderwaffen nach geschafften Wellen (nur, was keine Welle trägt); je Kiste p Stück ohne Doppel, nach einer Bosswelle +1 aus der
## höchsten freigeschalteten Reihe
## ONSLAUGHT (2026-11-24), Integration (Testlauf 22:07, Befund B1): Nur Stücke, die NEBEN der Start-Rifle ins Raster eines Agenten
## OHNE Brust-Mod passen (inventory.gd GRID_BY_CHEST[0] 8 x 4, Rifle 6 x 2 → frei bleiben 2 x 2 und 8 x 2, also höchstens 2 Zeilen
## hoch). Launcher, Cerberus IFF (5 x 3) und Graviton Gun (7 x 3) meldeten beim Aufheben NO ROOM IN INVENTORY – im Wellenmodus
## gibt es keine Mods. Ersatz: Remote Explosive, Ion Mine (je 2 x 2), Repulsor Rifle (6 x 2, oberste Reihe).
const CRATE_TABLE := [
	{"from": 1, "weapons": ["high_explosive", "remote_explosive"]},
	{"from": 3, "weapons": ["displacertron", "ion_mine"]},
	{"from": 6, "weapons": ["chromotap"]},
	{"from": 10, "weapons": ["repulsor_rifle"]},
]
const CRATE_MEDIKIT := "medikit"
const CRATE_RIFLE := "long_range_rifle"    # volle Rifle = Munitionsquelle (Strg+Klick), in der Ansage RIFLE AMMO
const AMMO_FULL := -1                      # Munition „voll“ (weapon_drops.place)

# --- Wertung (Vertrag 5) --------------------------------------------------------------------------------------------------
const MULTI_WINDOW_MS := 150               # DOUBLE/TRIPLE KILL: Abschüsse desselben Schützen in diesem Fenster
const PAY_KILL := 15
const PAY_WAVE := 60
const PAY_CAP := 2500

# --- Wellentafel (Vertrag 3, solo, wörtlich) -----------------------------------------------------------------------------
## Lebenspunkte je Rolle – SPIEGEL von mission_runner.ROLE_HEALTH (dieselben Werte wie die Zentralen, faction_squads); bei einer
## Änderung dort hier mitziehen.
const ROLE_HEALTH := {"punk": 50.0, "police": 70.0, "soldier": 80.0, "zealot": 55.0, "priest": 55.0, "rival_agent": 100.0}
const ROLE_SPIDER := "spider"
const VIA_GATE := "gate"
const VIA_SHUTTLE := "shuttle"
const VIA_BOSS := "boss"
const VOICE_WAVE := "ons_wave"
const VOICE_BOSS := "ons_boss"
const VOICE_RIVALS := "ons_rivals"
## Gruppen je Welle: [Rolle, Waffe, Zahl solo, Weg]
const WAVES := [
	{"label": "PUNKS", "groups": [["punk", "uzi", 6, "gate"]]},
	{"label": "PUNKS", "groups": [["punk", "uzi", 6, "gate"], ["punk", "flamer", 2, "gate"]]},
	{"label": "POLICE + PUNKS", "groups": [["police", "uzi", 6, "gate"], ["punk", "uzi", 4, "gate"]]},
	{"label": "POLICE + MILITIA", "groups": [["police", "uzi", 6, "gate"], ["soldier", "minigun", 3, "gate"],
		["punk", "flamer", 3, "gate"]]},
	{"label": "MILITIA SPIDER INBOUND", "groups": [["spider", "", 1, "boss"], ["soldier", "minigun", 6, "gate"]]},
	{"label": "CHURCH + PUNKS", "groups": [["zealot", "electron_mace", 6, "gate"], ["priest", "plasma_lance", 1, "gate"],
		["punk", "flamer", 4, "gate"]]},
	{"label": "MILITIA", "groups": [["soldier", "pulse_laser", 5, "gate"], ["soldier", "minigun", 5, "gate"],
		["police", "uzi", 4, "gate"]]},
	{"label": "RIVAL AGENTS INBOUND", "groups": [["rival_agent", "minigun", 2, "shuttle"], ["rival_agent", "launcher", 1, "shuttle"],
		["police", "uzi", 8, "gate"], ["punk", "uzi", 4, "gate"]]},
	{"label": "MILITIA + CHURCH", "groups": [["soldier", "minigun", 8, "gate"], ["zealot", "electron_mace", 6, "gate"],
		["priest", "plasma_lance", 2, "gate"]]},
	{"label": "TWO SPIDERS INBOUND", "groups": [["spider", "", 2, "boss"], ["rival_agent", "launcher", 2, "shuttle"],
		["soldier", "pulse_laser", 6, "gate"]]},
]
## Stufe t ≥ 1: Waffen statt Masse (Rolle/alte Waffe -> neue Waffe)
const TIER_SWAP := {"punk/uzi": "minigun", "police/uzi": "pulse_laser"}
## Vorlagen mit je t zusätzlichen Gruppen rival_agent/launcher ×1 (Shuttle)
const TIER_RIVAL_WAVES := [8, 10]
## Bosswelle: Ansage nach der Spinnenzahl (die Vorlage nennt 1 bzw. 2 – ab Stufe 1 oder p ≥ 3 sind es mehr)
const SPIDER_LABELS := ["MILITIA SPIDER INBOUND", "TWO SPIDERS INBOUND", "THREE SPIDERS INBOUND"]

# --- Regelkarte (Vertrag 1) -----------------------------------------------------------------------------------------------
const RULE_LINES := [
	"HOLD OUT AGAINST ENDLESS WAVES – EVERY KILL COUNTS.",
	"EVERY AGENT STARTS WITH A LONG RANGE RIFLE AND A MEDIKIT.",
	"NO AMMO REFILLS – LOOT FALLEN ENEMIES AND SUPPLY DROPS.",   # Nutzer 2026-11-25: Munition nur aus Beute und Kisten
	"EVERY FIFTH WAVE IS A BOSS WAVE.",
	"IT ENDS WHEN YOUR LAST AGENT FALLS – OR WHEN YOU END THE RUN.",
]


## Index 0..3 der Spielerzahl-Tafeln (1..4 Spieler; außerhalb geklemmt)
static func _p_index(players: int) -> int:
	return clampi(players, 1, 4) - 1


## Kaufmännisch gerundet, mindestens 1 (kleiner Zuschlag gegen Gleitkomma-Reste wie 2,4999999)
static func _round_count(x: float) -> int:
	return maxi(1, int(floor(x + 0.5 + 0.000001)))


## Eine Welle für n (≥ 1) und die Spielerzahl der Partie. health ist schon × Stufe × HP_P (Spinne: Config.SPIDER_HEALTH × …;
## spiders.spawn nimmt einen FAKTOR – der WaveDirector teilt durch Config.SPIDER_HEALTH).
static func wave(n: int, players: int) -> Dictionary:
	var wn := maxi(n, 1)
	var px := _p_index(players)
	var template := wn
	var tier := 0
	if wn > WAVES.size():
		template = 6 + (wn - 11) % 5
		tier = 1 + int(floor(float(wn - 11) / 5.0))
	var row: Dictionary = WAVES[template - 1]
	var count_factor := (1.0 + TIER_COUNT * float(tier)) * float(SCALE[px])
	var hp_factor := (1.0 + TIER_HP * float(tier)) * float(HP_P[px])
	var base_groups: Array = []
	for g: Variant in row["groups"]:
		base_groups.append((g as Array).duplicate())
	if tier >= 1 and TIER_RIVAL_WAVES.has(template):
		for i in tier:
			base_groups.append(["rival_agent", "launcher", 1, VIA_SHUTTLE])
	var groups: Array = []
	var total := 0
	var spiders := 0
	var shuttle := 0
	for g: Variant in base_groups:
		var role := str(g[0])
		var weapon := str(g[1])
		var base := int(g[2])
		var via := str(g[3])
		if via == VIA_BOSS:
			var plan := base
			if tier >= 1:
				plan = mini(2 + tier, SPIDERS_PLAN_MAX)
			if px >= 2:
				plan += 1   # Spinnen +1 ab p ≥ 3
			plan = clampi(plan, 1, SPIDERS_PLAN_MAX)
			spiders += plan
			total += plan
			groups.append({"role": ROLE_SPIDER, "weapon": "", "count": plan, "health": Config.SPIDER_HEALTH * hp_factor, "via": VIA_BOSS})
			continue
		if tier >= 1:
			var key := "%s/%s" % [role, weapon]
			if TIER_SWAP.has(key):
				weapon = str(TIER_SWAP[key])
		var count := _round_count(float(base) * count_factor)
		var health := float(ROLE_HEALTH.get(role, 50.0)) * hp_factor
		total += count
		if via == VIA_SHUTTLE:
			shuttle += count
		groups.append({"role": role, "weapon": weapon, "count": count, "health": health, "via": via})
	var boss := spiders > 0
	var label := str(row["label"])
	if boss:
		label = str(SPIDER_LABELS[clampi(spiders, 1, SPIDER_LABELS.size()) - 1])
	var voice := VOICE_WAVE
	if boss:
		voice = VOICE_BOSS
	elif shuttle > 0:
		voice = VOICE_RIVALS
	return {
		"n": wn,
		"boss": boss,
		"tier": tier,
		"template": template,
		"label": label,
		"voice": voice,
		"cap": int(CAP[px]),
		"total": total,
		"groups": groups,
	}


## Inhalt einer Nachschub-Kiste: [[id, ammo], …] (ammo AMMO_FULL = voll). Medikit ×(1 + p) mit je 1 Ladung · p Waffen ohne Doppel
## aus CRATE_TABLE nach geschafften Wellen (cleared) · nach einer Bosswelle +1 aus der höchsten freigeschalteten Reihe (noch nicht
## gezogen; sonst die nächst niedrigere) · 1 Long Range Rifle (voll). Zufall NUR aus rng (Partie-RNG des Aufrufers).
static func crate_items(cleared: int, players: int, boss: bool, rng: RandomNumberGenerator) -> Array:
	var p := _p_index(players) + 1
	var items: Array = []
	for i in 1 + p:
		items.append([CRATE_MEDIKIT, 1])
	var rows: Array = []
	var pool: Array = []
	for row: Variant in CRATE_TABLE:
		if cleared >= int((row as Dictionary)["from"]):
			rows.append(row)
			for w: Variant in (row as Dictionary)["weapons"]:
				pool.append(str(w))
	var chosen: Array = []
	for i in p:
		if pool.is_empty():
			break
		var k := 0
		if rng != null:
			k = rng.randi_range(0, pool.size() - 1)
		chosen.append(pool[k])
		pool.remove_at(k)
	if boss:
		for r in range(rows.size() - 1, -1, -1):
			var left: Array = []
			for w: Variant in (rows[r] as Dictionary)["weapons"]:
				if not chosen.has(str(w)):
					left.append(str(w))
			if left.is_empty():
				continue
			var k2 := 0
			if rng != null:
				k2 = rng.randi_range(0, left.size() - 1)
			chosen.append(left[k2])
			break
	for w: Variant in chosen:
		items.append([str(w), AMMO_FULL])
	items.append([CRATE_RIFLE, AMMO_FULL])
	return items


## Ansage einer Kiste: „2 MEDIKITS · DISPLACERTRON · RIFLE AMMO“ – Medikits gezählt, Waffen mit ihrem Namen aus weapons.gd in
## Großbuchstaben. Die volle Rifle heißt RIFLE AMMO: Seit 2026-11-25 füllt das Wellenende nichts mehr auf (Nutzer: „ich muss sammeln
## was meine gegner fallen lassen oder kisten mir geben“), die Kiste ist neben der Beute die einzige Rifle-Munition.
static func crate_label(items: Array) -> String:
	var medikits := 0
	var rifle := false
	var parts := PackedStringArray()
	var names := PackedStringArray()
	for it: Variant in items:
		if not (it is Array) or (it as Array).is_empty():
			continue
		var id := str((it as Array)[0])
		if id == CRATE_MEDIKIT:
			medikits += 1
		elif id == CRATE_RIFLE:
			rifle = true
		else:
			names.append(Weapons.display_name(id).to_upper())
	if medikits > 0:
		parts.append("%d MEDIKIT%s" % [medikits, "" if medikits == 1 else "S"])
	parts.append_array(names)
	if rifle:
		parts.append("RIFLE AMMO")
	if parts.is_empty():
		return "AMMO"
	return " · ".join(parts)


## Auszahlung je Spieler (CR): eigene Abschüsse und geschaffte Wellen, gedeckelt – solo und online gleich, OVERRUN und END RUN gleich.
static func payout(own_kills: int, cleared: int) -> int:
	return mini(PAY_CAP, PAY_KILL * maxi(own_kills, 0) + PAY_WAVE * maxi(cleared, 0))


## Die fünf Sätze der Regelkarte (Ladebild, Lobby-Tooltip)
static func rule_lines() -> Array:
	return RULE_LINES.duplicate()


## Punkt aus der Karte: [x, y, z] (Zahlen, endlich) oder Vector3; sonst Vector3.INF (= kaputt)
static func _vec(value: Variant) -> Vector3:
	if value is Vector3:
		return value if (value as Vector3).is_finite() else Vector3.INF
	if not (value is Array) or (value as Array).size() < 3:
		return Vector3.INF
	var a: Array = value
	for i in 3:
		if not (a[i] is float or a[i] is int):
			return Vector3.INF
	var v := Vector3(float(a[0]), float(a[1]), float(a[2]))
	return v if v.is_finite() else Vector3.INF


## Liste von {"id", "pos"} (Tore, Boss-Tore, Kisten) lesen; null = kaputt. with_wave: from_wave mitlesen (Vorgabe 1)
static func _points(value: Variant, prefix: String, with_wave: bool) -> Variant:
	if value == null:
		return []
	if not (value is Array):
		return null
	var out: Array = []
	for e: Variant in value:
		if not (e is Dictionary):
			return null
		var d: Dictionary = e
		var pos := _vec(d.get("pos"))
		if not pos.is_finite():
			return null
		var entry := {"id": str(d.get("id", "%s%d" % [prefix, out.size() + 1])), "pos": pos}
		if with_wave:
			var from := 1
			if d.has("from_wave"):
				var f: Variant = d["from_wave"]
				if not (f is float or f is int) or not is_finite(float(f)):
					return null
				from = maxi(1, int(f))
			entry["from_wave"] = from
		out.append(entry)
	return out


## Kartenblock S1 lesen (mission.mp.onslaught) – {"rally": Vector3, "gates": [{"id", "pos", "from_wave"}], "boss_gates": [{"id", "pos"}],
## "pads": [Vector3], "crates": [{"id", "pos"}]}; {} wenn er fehlt, kein rally, < 1 Tor, < 1 Kiste oder eine Zahl kaputt ist.
static func sites_of(mission: Dictionary) -> Dictionary:
	var mp_v: Variant = mission.get("mp")
	if not (mp_v is Dictionary):
		return {}
	var ons_v: Variant = (mp_v as Dictionary).get("onslaught")
	if not (ons_v is Dictionary):
		return {}
	var ons: Dictionary = ons_v
	var rally := _vec(ons.get("rally"))
	if not rally.is_finite():
		return {}
	var gates: Variant = _points(ons.get("gates"), "G", true)
	var boss_gates: Variant = _points(ons.get("boss_gates"), "B", false)
	var crates: Variant = _points(ons.get("crates"), "C", false)
	if gates == null or boss_gates == null or crates == null:
		return {}
	if (gates as Array).is_empty() or (crates as Array).is_empty():
		return {}
	var pads: Array = []
	var pads_v: Variant = ons.get("pads")
	if pads_v != null:
		if not (pads_v is Array):
			return {}
		for e: Variant in pads_v:
			var v := _vec(e)
			if not v.is_finite():
				return {}
			pads.append(v)
	return {"rally": rally, "gates": gates, "boss_gates": boss_gates, "pads": pads, "crates": crates}
