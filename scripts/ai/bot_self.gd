extends RefCounted
## bot_self.gd – EIGENER ZUSTAND eines Computer-Agenten (VS PC 1.0 (E3) (2026-11-23), Vertrag scratchpad e3/VERTRAG.md 4).
## Die EINZIGE Datei unter scripts/ai/, die Lebenspunkte, Ausdauer, Munition und Ausrüstung eines Agenten liest (Wächter B1b) –
## und sie bekommt nur EIGENE Agenten: bot_sense.own(player) ruft sie je lebendem Agenten des eigenen Platzes. Was ein Mensch über
## seine eigenen Agenten auf der Kachel sieht (LP-Balken, Ausdauer, Medikit-Knopf, Waffe, Strg+Zahl-Reihe), mehr nicht.
## Rein statisch, kein Knoten, keine Zufallszahl; die Schlüssel der Zeile tragen bewusst keine der B1b-Wörter.
## Die Etage ("floor") setzt bot_sense (building_interiors.floor_of) – hier bleibt sie -1 (draußen).

const NetIds = preload("res://scripts/net/net_ids.gd")
const WeaponStats = preload("res://scripts/combat/weapon_stats.gd")

const KIT_ID := "medikit"


## Zeile eines EIGENEN Agenten: {"node", "id", "pos", "lp", "lp_max", "stam", "kits", "weapon", "slots" (Waffen-Ids in der
## Reihenfolge von QUICK_WEAPON), "drawn", "speed", "alive", "floor"}. Ungültiger Knoten: {} (der Aufrufer überspringt ihn).
static func state(agent) -> Dictionary:
	if agent == null or not is_instance_valid(agent) or not (agent is Node3D):
		return {}
	var slots: Array = []
	if agent.has_method("carried_weapons"):
		for w in agent.carried_weapons():
			slots.append(str(w))
	var alive := bool(agent.is_alive()) if agent.has_method("is_alive") else not bool(agent.get("is_dead"))
	var speed := float(agent.aim_speed()) if agent.has_method("aim_speed") else 0.0
	return {"node": agent, "id": NetIds.of(agent), "pos": (agent as Node3D).global_position,
			"lp": float(agent.health), "lp_max": maxf(float(agent.max_health), 1.0), "stam": float(agent.stamina),
			"kits": medikits(agent), "weapon": str(agent.weapon_name), "slots": slots, "drawn": bool(agent.weapon_drawn),
			"speed": speed, "alive": alive, "floor": -1}


## Ladungen Medikit, die der Agent trägt (wie combat.item_count: nur wenn er es dabeihat; fehlt der Zähler, die volle Ladung)
static func medikits(agent) -> int:
	if agent == null or not is_instance_valid(agent) or not agent.has_method("carries"):
		return 0
	if not bool(agent.carries(KIT_ID)):
		return 0
	var store: Variant = agent.get("ammo")
	if store is Dictionary:
		return int((store as Dictionary).get(KIT_ID, WeaponStats.full_ammo(KIT_ID)))
	return int(WeaponStats.full_ammo(KIT_ID))
