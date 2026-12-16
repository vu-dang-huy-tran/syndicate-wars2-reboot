extends RefCounted
## Der Kauf gilt sofort fürs Profil. Vorläufige Einnahmen sind noch kein Guthaben.
## Nur der Käufer bekommt zusätzlich ein Exemplar, wenn sein Raster Platz hat.
const Labs = preload("res://scripts/world/cyber_labs.gd")
const Profiles = preload("res://scripts/mission/profiles.gd")
const Shop = preload("res://scripts/data/shop.gd")
const Config = preload("res://scripts/config.gd")
const Weapons = preload("res://scripts/data/weapons.gd")
const Stats = preload("res://scripts/combat/weapon_stats.gd")
const NetIds = preload("res://scripts/net/net_ids.gd")
const TYPE := "armoury"
const TINT := Color(0.15, 0.96, 1.0)


static func is_store(entry) -> bool:
	return is_instance_valid(entry) and entry.type_key == TYPE and is_instance_valid(entry.body) and not entry.body.is_queued_for_deletion()


static func inside(agent) -> bool:
	if not is_instance_valid(agent) or not agent.is_alive() or agent.is_down or Labs.in_surgery(agent):
		return false
	var city = Labs.interiors()
	return city != null and is_store(city.building_of(agent)) and not city.is_rooftop(agent)


static func available(agent) -> bool:
	return inside(agent) and not Labs.mode_denies(TYPE) and not Labs.mission_over() and Labs.has_profile(agent)


static func credits(agent) -> int:
	var owner := Labs.owner_of(agent)
	var balance := int(Labs.profile_for(owner).get("credits", 0))
	return maxi(0, balance - maxi(0, Labs.pending_cost(owner) - Labs.pending_sales(owner)))


static func problem(agent, item: String) -> String:
	if not available(agent):
		return "ARMOURY UNAVAILABLE"
	var why := Profiles.weapon_problem(Labs.profile_for(Labs.owner_of(agent)), item)
	if why != "":
		return why
	return Profiles.ERR_CREDITS if credits(agent) < Shop.price(item) else ""


static func fits(agent, item: String) -> bool:
	return is_instance_valid(agent) and agent.is_alive() and not agent.carries(item) and agent.can_take(item)


static func issue(agent, item: String) -> bool:
	if not fits(agent, item) or not agent.add_to_loadout(item):
		return false
	agent.ammo[item] = Stats.full_ammo(item)
	if Weapons.is_item(item):
		agent.ammo[item] = mini(int(agent.ammo[item]), Config.MEDIKIT_CARRY_MAX)
	elif String(agent.weapon_name) == "":
		agent.weapon_name = item
		return true
	agent.weapon_changed.emit()
	return true


static func buy(agent, item: String) -> Dictionary:
	var why := problem(agent, item)
	if why != "":
		return {"ok": false, "why": why}
	var wallets := Labs.net_wallets()
	if wallets != null:
		var booking := {"k": Profiles.BOOK_BUY, "weapon": item, "agent": NetIds.of(agent)}
		var reply: Dictionary = wallets.call("book", Labs.owner_of(agent), booking)
		if reply.has("sent"):
			return reply
		if not reply.get("ok", false):
			return reply
	else:
		why = Profiles.buy_weapon(Profiles.active(), item)
		if why != "":
			return {"ok": false, "why": why}
	return {"ok": true, "issued": issue(agent, item)}
