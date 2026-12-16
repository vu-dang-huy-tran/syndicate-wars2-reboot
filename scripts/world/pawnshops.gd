extends RefCounted
## pawnshops.gd – DIE PFANDHÄUSER DER STADT: Waffen aus dem Inventar verkaufen. Nutzer 2026-10-12/13: „führe kleine Gebäude wie
## ein Nudelrestaurant und ein PFANDHAUS ein – dort kann ich Waffen aus meinem Inventar VERKAUFEN“ (zuerst „Schwarzmarkt“, dann
## „vergiss den Schwarzmarkt, nenn es Pfandhaus“). Das Inventarfenster (weapon_picker.gd) zeigt im Pfandhaus statt der Mod-Zeilen
## ein Verkaufsfeld und verkauft NUR über dieses Skript – wie es Mods nur über cyber_labs.gd kauft.
##
## WAS EIN PFANDHAUS IST: der kleine Straßentyp "pfandhaus" (building_types.gd SMALL, Anzeige PAWNSHOP; Leuchtschrift "PAWNSHOP"
## über der Traufe und drei goldene Kugeln aus building_builder.gd, eine goldene Münze auf der Minikarte). In der Rasterstadt
## würfelt ihn der Stadtbau wie bisher (Viertel mit "pfandhaus" in small_types); dazu Blockvorgaben {"small": "pfandhaus"} des
## Editors (der erste Laden des Blocks wird zum Pfandhaus, nach allen Würfen – free_roam.json legt so eins neben den Start) und
## freie Häuser mit diesem Typ (house_builder.gd). Erkannt wird es zur Laufzeit an Entry.type_key der Gebäudeeinträge
## (building_interiors.gd), genau wie das Cyber Lab. Nur ein BEGEHBARES Haus hat einen Eintrag – in ein Pfandhaus ohne Tür kommt
## auch niemand hinein.
##
## WANN GEHT EIN VERKAUF (sell_problem, in dieser Reihenfolge): der Agent lebt und steht (AGENT DOWN), liegt nicht unter dem Messer
## (SURGERY IN PROGRESS), ein Profil wirkt (NO PROFILE – nie im Editor-Testlauf, wie beim Labor), die Mission ist nicht vorbei
## (MISSION OVER), das Stück ist eine verkäufliche Waffe – kein Koffer und keine Missionswaffe mit Tag (CAN'T SELL MISSION ITEMS),
## kein Gürtelstück (CAN'T SELL BELT ITEMS), nicht das Katalog-Kit (CAN'T SELL LOANED GEAR, siehe unten), nicht die ausgegebene
## Startausrüstung (CAN'T SELL ISSUED GEAR, siehe unten) –, er STEHT IN einem Pfandhaus (jede Etage, nicht das Dach: NOT IN A
## PAWNSHOP) und nicht im Aufzug, Sog oder Fahrzeug (AGENT BUSY).
## PREIS: SELL_SHARE (die Hälfte) von Shop.price, auf 10 CR gerundet (sell_price) – die Waffenkammer im Menü bleibt der teurere Weg.
## WAS VERKAUFT WIRD: GENAU DAS STÜCK unter dem Schlüssel des Inventarfensters – eine Waffe im Raster (auch die in der Hand: dann
## ist die Hand leer und weggesteckt wie nach dem Ablegen, weapon_drops.drop_from; trägt er ein Zweitstück der Art, rückt es nach)
## oder ein Zweitstück "spare:<i>" (agent.spares). Die Munition darin geht mit.
## GELD: in einer Mission mit Ergebnis (CyberLabs.mission_open) VORLÄUFIG im Kassenbuch des Cyber Labs (CyberLabs.add_sale): Das
## Guthaben im Fenster zeigt den Erlös gleich, ausgezahlt wird er beim SIEG (Profiles.commit_mods – derselbe Aufruf, mit dem
## mission_runner die Implantate bucht). Eine Niederlage lässt ihn verfallen wie die Implantate („SALES LOST – MISSION FAILED“) –
## die Waffe ist trotzdem weg. FREIES SPIEL: sofort ins Profil (Profiles.sell_weapon, gespeichert), es hat keinen Sieg.
## KATALOG-KIT (agent.catalog_kit): Ein Agent einer Mission ohne Ausrüstungsliste trägt den halben Katalog geliehen – mission_runner
## lässt davon am Ende nichts in den Besitz wandern („behalten“). Verkaufen darf er es aus demselben Grund nicht, sonst wäre jede
## solche Mission ein Waffenlager zum halben Preis.
## AUSGEGEBENE AUSRÜSTUNG (Integration 2026-10-13 – zwei Geld-Schleifen): Das Pfandhaus kauft nur, was die Agenten IM EINSATZ
## aufgehoben haben, nicht was der Einsatz ihnen mitgab. Sonst: Freies Spiel neu starten, die vier ausgegebenen MD-9 verkaufen
## (16.000 CR, sofort gebucht), wieder neu starten …; und in Missionen ist Besitz eine LIZENZ (profile.owned ohne Stückzahl) – eine
## eigene Waffe ließe sich in jeder gewonnenen Mission erneut verkaufen und bliebe trotzdem im Besitz. Ausgegeben = was der Trupp
## beim Start bekam: die Listen squad[i].weapons der Mission (main._apply_loadout schreibt die Briefing-Wahl dort hinein, das freie
## Spiel steht in free_roam.json), ohne Runner (free_roam_goal.gd als Rückfall) je Agent ein FreeRoamGoal.KNIFE. Gezählt wird über
## den GANZEN Trupp und nach Art (issued_count / carried_count), denn die Stücke selbst tragen keine Herkunft (agent.gd, weapon_drops.gd
## sind fremde Dateien): Verkäuflich ist eine Art erst, wenn die lebenden Agenten MEHR ungetaggte Stücke davon tragen, als ausgegeben
## wurden. Ein ausgegebenes Stück, das ein Kamerad aufhebt, bleibt so ausgegeben; Beute derselben Art macht genau ein Stück frei.
## BANNER: „MINIGUN SOLD · +600 CR“ im Meldungsband des HUD (weapon_drops.post_banner, wie das Ende einer Operation).
##
## Kein Knoten, kein Zustand außer dem Zwischenspeicher der Pfandhäuser: Die Gebäude kommen über cyber_labs.gd (Walker.interiors).

const Weapons = preload("res://scripts/data/weapons.gd")
const Shop = preload("res://scripts/data/shop.gd")
const Inventory = preload("res://scripts/data/inventory.gd")
const Profiles = preload("res://scripts/mission/profiles.gd")
const BuildingTypes = preload("res://scripts/data/building_types.gd")
## Gebäudeverwaltung, Kennung, Türpunkt, Profil-Platz, Operation, Kassenbuch – alles schon für das Cyber Lab da
const CyberLabs = preload("res://scripts/world/cyber_labs.gd")
## EIN REGELWERK (E-R) (2026-11-23), M3: Verkauf ins Profil ist eine Modusregel (Modes "pawnshop", Text Modes.TXT_CREDITS)
const Modes = preload("res://scripts/data/modes.gd")
## TAG_META (Tag einer Missionswaffe am Träger) und _leave_loadout (Waffe verlässt die Ausrüstung, ein Zweitstück rückt samt Tag
## nach) – dieselben Wege wie beim Ablegen, damit Verkaufen und Ablegen nie auseinanderlaufen
const WeaponDrops = preload("res://scripts/combat/weapon_drops.gd")

## Bautyp der Pfandhäuser (building_types.gd SMALL; dieselbe Zeichenkette steht als PAWN_TYPE in building_builder.gd)
const TYPE_KEY := "pfandhaus"
## Anzeigename (dieselbe Schrift wie über der Tür und im Editor)
const TITLE := "PAWNSHOP"
## Anteil des Ladenpreises (Shop.price), den das Pfandhaus zahlt
const SELL_SHARE := 0.5
## Gerundet auf so viele Credits (sell_price)
const SELL_ROUND := 10
## Farbe von Schrift, Münze auf der Minikarte, Verkaufsfeld und Banner
const TINT: Color = BuildingTypes.PAWN_TINT

## Schlüssel des Inventarfensters (weapon_picker.gd, agent.gd): Koffer bzw. Zweitstück
const CARGO_PREFIX := "cargo:"
const SPARE_PREFIX := "spare:"

## Gründe, warum gerade nichts verkauft werden kann (Anzeige im Inventar, Englisch). Wo das Labor denselben Grund kennt, derselbe Text.
const ERR_NOT_IN_SHOP := "NOT IN A PAWNSHOP"
const ERR_DOWN: String = CyberLabs.ERR_DOWN                  # "AGENT DOWN"
const ERR_SURGERY: String = CyberLabs.ERR_SURGERY            # "SURGERY IN PROGRESS"
const ERR_NO_PROFILE: String = CyberLabs.ERR_NO_PROFILE      # "NO PROFILE"
const ERR_MISSION_OVER: String = CyberLabs.ERR_MISSION_OVER  # "MISSION OVER"
const ERR_BUSY: String = CyberLabs.ERR_BUSY                  # "AGENT BUSY"
const ERR_AGENT: String = CyberLabs.ERR_AGENT                # kein Platz 0..3
const ERR_MISSION_ITEM := "CAN'T SELL MISSION ITEMS"
const ERR_BELT := "CAN'T SELL BELT ITEMS"
const ERR_LOANED := "CAN'T SELL LOANED GEAR"
const ERR_ISSUED := "CAN'T SELL ISSUED GEAR"
const ERR_NOTHING := "NOTHING TO SELL"
const ERR_SAVE: String = Profiles.ERR_SAVE                   # "SAVE FAILED"


## Ist dieser Gebäudeeintrag ein Pfandhaus (und steht er noch)?
static func is_shop(entry: Variant) -> bool:
	# is_instance_valid ZUERST: "is" auf einem schon freigegebenen Objekt ist ein Laufzeitfehler, und ein Eintrag kann seinen
	# Körper überleben (destruction._collapse meldet nur ab, solange der Körper noch lebt – Review 2026-10-13)
	if not is_instance_valid(entry) or not ("type_key" in entry):
		return false
	if str((entry as Object).get("type_key")) != TYPE_KEY:
		return false
	var body: Variant = (entry as Object).get("body")
	return is_instance_valid(body) and body is Node3D


## ZWISCHENSPEICHER wie CyberLabs.labs_in (Begründung dort): Das offene Inventar fragt viermal je Sekunde nach dem nächsten
## Pfandhaus, die Minikarte alle zwei Sekunden – neu gesucht wird nur bei neuer Verwaltung, geänderter Zahl der Einträge oder
## spätestens nach SHOPS_RESCAN_MS. Gemerkt werden nur instance_ids.
const SHOPS_RESCAN_MS := 5000
static var _shop_ids: Array[int] = []
static var _shops_owner := 0
static var _shops_count := -1
static var _shops_at := 0


## Alle Pfandhäuser der Stadt (Gebäudeeinträge, Reihenfolge des Stadtbaus); [] ohne Stadt.
static func shops() -> Array:
	var inside: Variant = CyberLabs.interiors()
	if inside == null:
		_shop_ids.clear()
		_shops_owner = 0
		_shops_count = -1
		return []
	return shops_in(inside)


## Die Pfandhäuser einer bestimmten Gebäudeverwaltung (die Minikarte hat ihre eigene Referenz)
static func shops_in(inside: Object) -> Array:
	var out: Array = []
	if inside == null or not is_instance_valid(inside) or not ("entries" in inside):
		return out
	var entries: Array = inside.get("entries")
	var now := Time.get_ticks_msec()
	if inside.get_instance_id() != _shops_owner or entries.size() != _shops_count or now - _shops_at >= SHOPS_RESCAN_MS:
		_shops_owner = inside.get_instance_id()
		_shops_count = entries.size()
		_shops_at = now
		_shop_ids.clear()
		for entry: Variant in entries:
			if is_shop(entry):
				_shop_ids.append((entry as Object).get_instance_id())
	for id: int in _shop_ids:
		var entry: Object = instance_from_id(id)
		if entry != null and is_shop(entry):
			out.append(entry)
	return out


## Das Pfandhaus, in dem der Agent gerade steht (jede Etage, nicht das Dach draußen) – sonst null
static func shop_of(agent) -> Variant:
	if agent == null or not is_instance_valid(agent) or not (agent is Node3D):
		return null
	var inside: Variant = CyberLabs.interiors()
	if inside == null:
		return null
	var entry: Variant = inside.building_of(agent)
	if not is_shop(entry):
		return null
	if inside.has_method("is_rooftop") and bool(inside.is_rooftop(agent)):
		return null
	return entry


## Das nächste Pfandhaus zu pos (waagerechter Abstand zur Haupttür): {"entry", "distance", "door", "code" ("3F9A")};
## {} = es gibt keins.
static func nearest(pos: Vector3) -> Dictionary:
	var best: Dictionary = {}
	var best_distance := INF
	for entry: Variant in shops():
		var door := CyberLabs.door_of(entry)
		var distance := Vector2(door.x - pos.x, door.z - pos.z).length()
		if distance < best_distance:
			best_distance = distance
			best = {"entry": entry, "distance": distance, "door": door}
	if not best.is_empty():
		best["code"] = CyberLabs.code_of(best["entry"])
	return best


## Was das Pfandhaus für eine Waffe dieser Art zahlt: SELL_SHARE des Ladenpreises, auf SELL_ROUND gerundet (mindestens SELL_ROUND);
## 0 = nicht verkäuflich (Gürtelstück, unbekannte Kennung).
static func sell_price(weapon_id: String) -> int:
	if not Weapons.has(weapon_id) or Weapons.is_item(weapon_id) or not Inventory.in_grid(weapon_id):
		return 0
	var price := Shop.price(weapon_id)
	if price <= 0:
		return 0
	return maxi(roundi(float(price) * SELL_SHARE / float(SELL_ROUND)) * SELL_ROUND, SELL_ROUND)


## Erlös als Text für Banner und Fenster: "+3,750 CR"
static func amount_text(credits: int) -> String:
	var digits := str(absi(credits))
	var out := ""
	while digits.length() > 3:
		out = "," + digits.right(3) + out
		digits = digits.left(digits.length() - 3)
	return ("+" if credits >= 0 else "-") + digits + out + " CR"


## Das Stück hinter einem Schlüssel des Inventarfensters: {"kind": "weapon" | "spare" | "cargo" | "belt" | "", "id", "index" (Zweitstück/
## Koffer, sonst -1), "tag" (Missionsgegenstand, "" = keiner), "hand" (die Waffe in der Hand)}. kind "" = er trägt es nicht (mehr).
static func piece(agent, key: String) -> Dictionary:
	var out := {"kind": "", "id": "", "index": -1, "tag": "", "hand": false}
	if agent == null or not is_instance_valid(agent) or key == "":
		return out
	if key.begins_with(CARGO_PREFIX):
		var cargo: Variant = agent.get("cargo")
		var index := key.trim_prefix(CARGO_PREFIX).to_int() if key.trim_prefix(CARGO_PREFIX).is_valid_int() else -1
		if cargo is Array and index >= 0 and index < (cargo as Array).size():
			var entry: Dictionary = (cargo as Array)[index]
			out["kind"] = "cargo"
			out["id"] = str(entry.get("id", ""))
			out["index"] = index
			out["tag"] = str(entry.get("tag", ""))
		return out
	if key.begins_with(SPARE_PREFIX):
		var spares: Variant = agent.get("spares")
		var index := key.trim_prefix(SPARE_PREFIX).to_int() if key.trim_prefix(SPARE_PREFIX).is_valid_int() else -1
		if spares is Array and index >= 0 and index < (spares as Array).size():
			var entry: Dictionary = (spares as Array)[index]
			out["kind"] = "spare"
			out["id"] = str(entry.get("id", ""))
			out["index"] = index
			out["tag"] = str(entry.get("tag", ""))
		return out
	if not Weapons.has(key):
		return out
	out["id"] = key
	if Weapons.is_item(key) or not Inventory.in_grid(key):
		out["kind"] = "belt"
		return out
	var hand := str(agent.get("weapon_name")) == key
	var loadout: Variant = agent.get("loadout")
	if not hand and not (loadout is Array and (loadout as Array).has(key)):
		return out
	out["kind"] = "weapon"
	out["hand"] = hand
	if agent.has_meta(WeaponDrops.TAG_META):
		var tags: Variant = agent.get_meta(WeaponDrops.TAG_META)
		if tags is Dictionary:
			out["tag"] = str((tags as Dictionary).get(key, ""))
	return out


## Kennung der Waffe hinter einem Schlüssel ("" = keine verkäufliche Art) – für Preis und Anzeige
static func piece_id(agent, key: String) -> String:
	return str(piece(agent, key).get("id", ""))


## Warum dieses Stück gerade nicht verkauft werden kann – "" = es geht (Reihenfolge im Kopf). Erst was am Agenten und am Spiel liegt,
## dann was am STÜCK liegt (gilt überall – das Fenster zeigt es auch beim Überfahren), zuletzt der Ort.
static func sell_problem(agent, key: String) -> String:
	if CyberLabs.mode_denies("pawnshop"):
		return Modes.TXT_CREDITS   # EIN REGELWERK (E-R) (2026-11-23), M3 (vorher Versus A14): kein Verkauf ins Profil in diesem Modus
	if agent == null or not is_instance_valid(agent) or agent.get("is_dead") == true \
			or (agent.has_method("is_alive") and not agent.is_alive()):
		return ERR_DOWN
	var surgery := CyberLabs.in_surgery(agent)
	if agent.get("is_down") == true and not surgery:
		return ERR_DOWN
	if surgery:
		return ERR_SURGERY
	if not CyberLabs.has_profile(agent):
		return ERR_NO_PROFILE
	if CyberLabs.mission_over():
		return ERR_MISSION_OVER
	if CyberLabs.profile_slot(agent) < 0:
		return ERR_AGENT
	var item := piece(agent, key)
	match str(item["kind"]):
		"cargo":
			return ERR_MISSION_ITEM
		"belt":
			return ERR_BELT
		"weapon", "spare":
			pass
		_:
			return ERR_NOTHING
	if str(item["tag"]) != "":
		return ERR_MISSION_ITEM
	if bool(agent.get("catalog_kit")):
		return ERR_LOANED
	if carried_count(agent, str(item["id"])) <= issued_count(agent, str(item["id"])):
		return ERR_ISSUED
	if sell_price(str(item["id"])) <= 0:
		return ERR_NOTHING
	if shop_of(agent) == null:
		return ERR_NOT_IN_SHOP
	# im Pfandhaus, aber gerade im Aufzug/Sog/Fahrzeug – draußen sagt NOT IN A PAWNSHOP mehr
	if agent.get("displaced") == true or agent.get("in_vehicle") != null:
		return ERR_BUSY
	return ""


## VERKAUFEN: "" = verkauft – das Stück ist aus dem Inventar, der Erlös gebucht (Mission: vorläufig im Kassenbuch, freies Spiel:
## im Profil) und das Banner gemeldet; sonst der Grund (sell_problem oder SAVE FAILED – dann ist nichts verkauft und nichts weg).
static func sell(agent, key: String) -> String:
	var why := sell_problem(agent, key)
	if why != "":
		return why
	var item := piece(agent, key)
	var weapon_id := str(item["id"])
	var credit := sell_price(weapon_id)
	var slot := CyberLabs.profile_slot(agent)
	# Erst buchen, dann herausnehmen: Scheitert das Speichern (freies Spiel), bleibt die Waffe, wo sie war
	if CyberLabs.mission_open():
		# Multiplayer Stufe 4 (2026-11-18): Eintrag mit "player" = Besitzer (owner_of ist 0 im Einzelspieler – wie bisher)
		if not CyberLabs.add_sale(slot, weapon_id, credit, CyberLabs.owner_of(agent)):
			return ERR_MISSION_OVER
	elif CyberLabs.net_wallets() != null:
		why = _net_sell(agent, weapon_id, credit)   # Multiplayer Stufe 4: Buchung "sale" beim Besitzer (Dateiende)
		if why != "":
			return why
	else:
		why = Profiles.sell_weapon(Profiles.active(), weapon_id, credit)
		if why != "":
			return why
	if str(item["kind"]) == "spare":
		agent.remove_spare_at(int(item["index"]))
	else:
		# Wie weapon_drops.drop_from: Munition weg, die Waffe verlässt die Ausrüstung (ein Zweitstück rückt samt Tag nach),
		# und war sie in der Hand, ist die Hand danach leer und weggesteckt
		var ammo: Variant = agent.get("ammo")
		if ammo is Dictionary:
			(ammo as Dictionary).erase(weapon_id)
		WeaponDrops._leave_loadout(agent, weapon_id)
		if bool(item["hand"]):
			agent.weapon_name = ""
			agent.weapon_drawn = false
	_banner(agent, "%s SOLD  ·  %s" % [Weapons.display_name(weapon_id).to_upper(), amount_text(credit)])
	return ""


## AUSGEGEBEN (Kopf, AUSGEGEBENE AUSRÜSTUNG): wie viele Stücke dieser Art der Trupp beim Start bekam – die Listen squad[i].weapons
## des Runners (so viele Plätze, wie _place_squad besetzt), ohne Runner je Agent das Messer des freien Spiels; 0 ohne Spiel.
static func issued_count(agent, weapon_id: String) -> int:
	var host := _host(agent)
	if host == null or weapon_id == "":
		return 0
	var agents := _squad_agents(agent)
	if CyberLabs.net_wallets() != null:
		var net_n := _net_issued(host, agent, weapon_id, agents.size())   # Multiplayer Stufe 4: Ausrüstung je Trupp aus START
		if net_n >= 0:
			return net_n
	var runner: Variant = host.get("mission_runner")
	if runner is Object and is_instance_valid(runner):
		var data: Variant = (runner as Object).get("data")
		var slots: Variant = (data as Dictionary).get("squad", []) if data is Dictionary else []
		var n := 0
		if slots is Array:
			for i in mini((slots as Array).size(), agents.size()):
				var slot: Variant = (slots as Array)[i]
				var weapons: Variant = (slot as Dictionary).get("weapons", []) if slot is Dictionary else []
				if weapons is Array:
					for value: Variant in weapons:
						if str(value) == weapon_id:
							n += 1
		return n
	var goal: Variant = host.get("free_goal")
	if goal is Object and is_instance_valid(goal) and (goal as Object).get_script() != null:
		var knife: Variant = ((goal as Object).get_script() as Script).get_script_constant_map().get("KNIFE", "")
		if str(knife) == weapon_id:
			return agents.size()
	return 0


## GETRAGEN: ungetaggte Stücke dieser Art bei den LEBENDEN Agenten des Trupps (Hand bzw. Raster je Agent eins, dazu seine Zweitstücke).
## Missionswaffen mit Tag zählen nicht – sie machen kein ausgegebenes Stück frei.
static func carried_count(agent, weapon_id: String) -> int:
	var n := 0
	for other: Variant in _squad_agents(agent):
		if other == null or not is_instance_valid(other) or other.get("is_dead") == true:
			continue
		var tags: Dictionary = {}
		if (other as Object).has_meta(WeaponDrops.TAG_META) and (other as Object).get_meta(WeaponDrops.TAG_META) is Dictionary:
			tags = (other as Object).get_meta(WeaponDrops.TAG_META)
		var loadout: Variant = other.get("loadout")
		if (str(other.get("weapon_name")) == weapon_id or (loadout is Array and (loadout as Array).has(weapon_id))) \
				and str(tags.get(weapon_id, "")) == "":
			n += 1
		var spares: Variant = other.get("spares")
		if spares is Array:
			for entry: Variant in spares:
				if entry is Dictionary and str((entry as Dictionary).get("id", "")) == weapon_id \
						and str((entry as Dictionary).get("tag", "")) == "":
					n += 1
	return n


## Die Agenten des Trupps, zu dem dieser Agent gehört (squad.gd: Eltern-Knoten mit agents); nur er selbst ohne Trupp
static func _squad_agents(agent) -> Array:
	if agent == null or not is_instance_valid(agent) or not (agent is Node):
		return []
	var squad: Node = (agent as Node).get_parent()
	if squad != null:
		var list: Variant = squad.get("agents")
		if list is Array:
			return list as Array
	return [agent]


## main.gd über die Eltern-Kette Agent → Trupp → main (wie agent._post_banner); null ohne
static func _host(agent) -> Node:
	if agent == null or not is_instance_valid(agent) or not (agent is Node):
		return null
	var squad: Node = (agent as Node).get_parent()
	return squad.get_parent() if squad != null else null


## Meldung im Banner des HUD über weapon_drops.post_banner (Eltern-Kette Agent → Trupp → main, wie agent._post_banner). Ohne
## (Testszene) bleibt es still.
static func _banner(agent, text: String) -> void:
	if agent == null or not is_instance_valid(agent) or not (agent is Node):
		return
	var squad: Node = (agent as Node).get_parent()
	var host: Node = squad.get_parent() if squad != null else null
	if host == null:
		return
	var drops: Variant = host.get("weapon_drops")
	if drops is Object and is_instance_valid(drops) and (drops as Object).has_method("post_banner"):
		if CyberLabs.net_wallets() != null:
			(drops as Object).call("post_banner", text, TINT, agent)   # Multiplayer Stufe 4: nur beim Besitzer (post_for/TOAST)
			return
		(drops as Object).call("post_banner", text, TINT)


# ==============================================================================
#  MEHRSPIELER (Multiplayer Stufe 4, 2026-11-18 – VERTRAG mp4 Abschnitt 6)
# ==============================================================================
## Besitzer = owner_player des Agenten. FREIES SPIEL: Buchung "sale" über main.net_wallets.book(Besitzer, …) – gebucht wird auf
## dem Rechner des Besitzers in SEIN Profil (der Host prüft gegen die Kopie seiner Wallet, CyberLabs.has_profile). In einer Mission
## steht der Verkauf im Kassenbuch mit "player" (CyberLabs.add_sale). AUSGEGEBEN zählt je Trupp die Startausrüstung aus START
## (main.net_start.players[i].loadout) – die Listen der Missionsdatei gelten nur für Spieler 1 im Einzelspieler. Ohne net_wallets
## (Einzelspieler) läuft oben der alte Code wörtlich.

## Verkauf im freien Spiel beim Besitzer buchen: "" = gebucht (beim Mitspieler: geschickt – er bucht in sein Profil)
static func _net_sell(agent, weapon_id: String, credit: int) -> String:
	var w: Object = CyberLabs.net_wallets()
	if w == null or not w.has_method("book"):
		return ERR_NO_PROFILE
	var owner := CyberLabs.owner_of(agent)
	var res: Variant = w.call("book", owner if owner > 0 else 1, {"k": "sale", "weapon": weapon_id, "credit": credit})
	if res is Dictionary and not bool((res as Dictionary).get("ok", false)):
		var why := str((res as Dictionary).get("why", ""))
		return why if why != "" else ERR_SAVE
	return ""


## Ausgegebene Stücke dieser Art für den Trupp des Agenten laut START (players[i].loadout, 4 Listen); -1 = unbekannt (alter Weg)
static func _net_issued(host: Node, agent, weapon_id: String, agent_count: int) -> int:
	var start: Variant = host.get("net_start")
	if not (start is Dictionary):
		return -1
	var owner: Variant = agent.get("owner_player")
	var players: Variant = (start as Dictionary).get("players", [])
	if owner == null or not (players is Array):
		return -1
	for entry: Variant in players:
		if not (entry is Dictionary) or int((entry as Dictionary).get("player", 0)) != int(owner):
			continue
		var lists: Variant = (entry as Dictionary).get("loadout", [])
		if not (lists is Array) or (lists as Array).is_empty():
			return -1
		var n := 0
		for i in mini((lists as Array).size(), agent_count):
			var list: Variant = (lists as Array)[i]
			if list is Array:
				for value: Variant in list:
					if str(value) == weapon_id:
						n += 1
		return n
	return -1
