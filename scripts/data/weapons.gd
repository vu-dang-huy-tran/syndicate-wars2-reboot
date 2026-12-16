extends RefCounted
## weapons.gd – Katalog aller Waffen und Ausrüstung aus Syndicate Wars.
## Symbole: assets/ui/weapons/<id>.png (181x42, Stil der Original-Leiste).
## Auswahl-Sounds: audio/sfx/weapons/select_<id>.wav (Nuclear Grenade nutzt die "Cataclysm"-Ansage).
## Beschreibungen sinngemäß zusammengefasst nach http://syndicate.lubiki.pl/swars/html/swars_weapons.php
##   kind:  "waffe" oder "ausrüstung"
##   phase: in welchem Spielabschnitt sie verfügbar wird ("früh", "mitte", "spät")
##   weight: Gewicht in kg (grob, wie das Gerät in der Hand liegt). Danach ordnet sich die Waffenauswahl von leicht nach
##           schwer (Wunsch 2026-09-26), und Strg+1 … Strg+0 wählen die ersten zehn davon (main.gd, wieldable()).
##   item:   true = GÜRTELAUSRÜSTUNG (Medikit, Auto Medikit): nie in der Hand, nicht im Waffenmenü, nicht bei Strg+Zahl. Sie
##           liegt als Vorrat am Agenten (agent.ammo) und wird über den Knopf in seiner Kachel benutzt (Wunsch 2026-10-04,
##           combat.use_medikit). Im Missionseditor und als Fundstück am Boden bleibt sie ein ganz normaler Eintrag.

const ICON_DIR := "res://assets/ui/weapons/"
## Die kleinen Sinnbilder aus der Original-Ausrüstungsleiste (30 x 9 px). Sie stehen dort, wo wenig
## Platz ist: über einer Waffe, die am Boden liegt (target_info.gd).
const SMALL_ICON_DIR := "res://assets/ui/weapons/small/"
const SOUND_DIR := "res://audio/sfx/weapons/"
const WeaponStats = preload("res://scripts/combat/weapon_stats.gd")
## MISSIONSGEGENSTÄNDE (Koffer & Co., Nutzer 2026-10-12) stehen bewusst NICHT in WEAPONS (siehe cargo.gd, Kopf). Nur die
## Namen und Texte fallen auf cargo.gd zurück: Fundstück-Tafel, Banner und Editor zeigen dann „Briefcase“ statt der Kennung.
const Cargo = preload("res://scripts/data/cargo.gd")

## Nachladezeit einer Waffe in Sekunden – für den Fortschrittsbalken im HUD (agent_panel.gd). Die
## Kampfwerte liegen in weapon_stats.gd; die Anzeige holt sich hier nur die eine Zahl, die sie braucht,
## statt die ganze Kampftabelle zu laden.
static func reload_time(weapon_id: String) -> float:
	return float(WeaponStats.STATS.get(weapon_id, {}).get("reload", 2.0))


const WEAPONS := {
	# --- Früh ---------------------------------------------------------------------------
	"uzi": {"name": "Uzi", "kind": "waffe", "phase": "früh", "weight": 3.5,
		"text": "Light, cheap submachine gun that feeds its shots from the agent's energy cell. Outdated, but a usable backup."},
	"minigun": {"name": "Minigun", "kind": "waffe", "phase": "früh", "weight": 15.0,
		"text": "Plasma-driven rotary chain cannon. Loud and bulky, but with long range and heavy punch – several together can even crack vehicles."},
	"persuadertron": {"name": "Persuadertron", "kind": "ausrüstung", "phase": "früh", "weight": 1.2,
		"text": "Takes over the higher brain functions of citizens with a CHIP – the agent has to get close to the target. The persuaded follow the agent who persuaded them, pick up loose weapons and fight for him on their own. Police, Militia, Church and rival agents resist."},
	"razor_wire": {"name": "Razor Wire", "kind": "ausrüstung", "phase": "früh", "weight": 1.5,
		"text": "Razor-sharp coil of barbed wire. Right-click a spot: the agent walks there and pays out the wire behind him. Anyone crossing it is slowed and cut – but every cut wears the wire out at that spot, until it snaps."},
	"knockout_gas": {"name": "Knockout Gas", "kind": "waffe", "phase": "früh", "weight": 0.5,
		"text": "Nerve gas grenade: everyone in the cloud is knocked out for a while."},
	"psycho_gas": {"name": "Psycho Gas", "kind": "waffe", "phase": "früh", "weight": 0.5,
		"text": "Hallucinogenic fungal spores drive everyone in the cloud into a frenzy. Sows chaos and riots among civilians – with unpredictable results."},
	"medikit": {"name": "Medikit", "kind": "ausrüstung", "phase": "früh", "weight": 0.8, "item": true,
		"text": "Single-use healing pack with skin patches and surgical nanobots. Heals combat wounds fast."},
	"high_explosive": {"name": "High Explosive", "kind": "waffe", "phase": "früh", "weight": 1.5,
		"text": "Time-fused demolition charge: the warning beep gets faster and faster, after ten seconds it goes off – or at once if someone shoots it. Large blast radius, destroys vehicles and damages buildings."},
	"disrupter": {"name": "Disrupter", "kind": "ausrüstung", "phase": "früh", "weight": 1.8,
		"text": "Short-range ion wave that sets persuaded people free again – most effective against a Persuadertron carrier and his followers."},
	"flamer": {"name": "Flamer", "kind": "waffe", "phase": "früh", "weight": 9.0,
		"text": "Hand-held flamethrower with a napalm jet. Short range, but devastating against crowds and terrifying."},
	# --- Mitte --------------------------------------------------------------------------
	"long_range_rifle": {"name": "Long Range Rifle", "kind": "waffe", "phase": "mitte", "weight": 7.0,
		"text": "Sniper rifle: accelerates uranium rounds to Mach 5. Slow rate of fire, but unmatched precision and range. The round is not stopped by a body: it passes through up to three people in a row (the laser sight marks them)."},
	"repulsor_rifle": {"name": "Repulsor Rifle", "kind": "waffe", "phase": "mitte", "weight": 6.5,
		"text": "Sniper-style rifle that fires a compressed pressure wave instead of a bullet: the push itself does no damage, but it throws a person, a car, a flying car, a patrol drone or loose rubbish (crates, bins, sacks) far away and knocks the weapon out of a drawn hand. Whatever is thrown and hits something else hurts it badly: a flung crate or car can kill, a drone smashes a flying car. The shot is silent – it raises no alarm. Made for pushing guards off a rooftop. Laser sight fitted."},
	"electron_mace": {"name": "Electron Mace", "kind": "waffe", "phase": "mitte", "weight": 4.0,
		"text": "Lightning whip: a weaker weapon with group damage. The bolt jumps from the target to nearby people, up to three times, and anyone standing in the same water is shocked too. Hold the fire button to overcharge it and release to strike: a fuller charge makes a thicker, harder-hitting bolt. Longer range than projectile weapons."},
	"pulse_laser": {"name": "Pulse Laser", "kind": "waffe", "phase": "mitte", "weight": 5.0,
		"text": "Gas laser that overcharges while the fire button is held and shoots when it is released: the longer the charge, the thicker and deadlier the beam. A fully charged shot can disintegrate a target at short range."},
	"ion_mine": {"name": "Ion Mine", "kind": "waffe", "phase": "mitte", "weight": 1.2,
		"text": "Time-fused ion bomb: the warning beep gets faster and faster, after ten seconds or when shot it releases an electromagnetic pulse. Disables machines, burns bodies and cyborgs and can free the persuaded."},
	# REMOTE EXPLOSIVE (Nutzer 2026-10-19, remote_bombs.gd): Haftbombe mit Fernzünder – anheften, zweiter Rechtsklick zündet
	"remote_explosive": {"name": "Remote Explosive", "kind": "waffe", "phase": "mitte", "weight": 1.0,
		"text": "Magnetic charge with a radio detonator. Right-click a spot: the agent walks there and sticks it to a wall, a vehicle, an object or the ground – on a car it rides along wherever the car goes. Right-click again with the detonator in hand to set it off, from any distance. A shot, a blast or a flame also sets it off. Anyone can carefully remove it again – even armed – it just takes time. Placed low or at the back of a car it is hard to spot."},
	"launcher": {"name": "Launcher", "kind": "waffe", "phase": "mitte", "weight": 8.0,
		"text": "Rocket launcher with a homing warhead that scatters cluster bombs on impact. Long range, but slow to reload."},
	"clone_shield": {"name": "Clone Shield", "kind": "ausrüstung", "phase": "mitte", "weight": 0.35,
		"text": "Close-range body scanner: the agent walks up to a person, scans them and takes on their exact appearance – even police scanners are fooled. The disguise lasts until an enemy hit lands – firing does not give the agent away. Carried openly it counts as a weapon. Ideal for infiltration."},
	"cerberus_iff": {"name": "Cerberus IFF", "kind": "ausrüstung", "phase": "mitte", "weight": 6.0,
		"text": "Deployable tripod sentry with a twin pulse laser. Its IFF never targets your agents, your followers or unarmed bystanders – it engages whoever attacks your squad first, then armed hostiles. Runs for 40 seconds; explosions and enemy fire can destroy it."},
	"nuclear_grenade": {"name": "Nuclear Grenade", "kind": "waffe", "phase": "mitte", "weight": 1.0,
		"text": "Hand grenade with a contained nuclear blast. Massive destruction to groups and buildings – keep your distance."},
	# --- Spät ---------------------------------------------------------------------------
	"plasma_lance": {"name": "Plasma Lance", "kind": "waffe", "phase": "spät", "weight": 9.5,
		"text": "Beam weapon that turns the air into plasma and vaporizes matter. Can be overcharged for dense targets, devastating at long range."},
	"satelite_rain": {"name": "Satellite Rain", "kind": "waffe", "phase": "spät", "weight": 1.0,
		"text": "Calls in a satellite strike: glowing tungsten-uranium rods rain down on the target zone. Tremendous destruction, but extremely expensive."},
	"persuadertron_2": {"name": "Persuadertron 2", "kind": "ausrüstung", "phase": "spät", "weight": 1.4,
		"text": "Improved Persuadertron: at close range it also persuades police officers, militia, church fanatics and rival agents. As with its predecessor, the persuaded follow their agent, arm themselves and join the fight."},
	"trigger_wire": {"name": "Trigger Wire", "kind": "waffe", "phase": "spät", "weight": 1.0,
		"text": "Hair-thin, barely visible wire. When touched it explodes at many points along its length."},
	"auto_medikit": {"name": "Auto Medikit", "kind": "ausrüstung", "phase": "spät", "weight": 0.85, "item": true,
		"text": "Body-worn medikit that activates itself on critical injuries – after a short delay."},
	"chromotap": {"name": "Chromotap", "kind": "ausrüstung", "phase": "spät", "weight": 0.4,
		"text": "Time bubble projector. A pulse fired at the target point inflates a large amber bubble of slowed time. For twelve seconds everyone inside moves, turns and fires in slow motion – civilians, police, enemies and your own agents alike. Vehicles crawl, rockets and grenades drift through it."},
	"stasis_field": {"name": "Stasis Field", "kind": "ausrüstung", "phase": "spät", "weight": 2.1,
		"text": "Creates a dome in which time almost stands still. Everything inside becomes extremely slow and easy to attack. Costs a lot of energy."},
	"displacertron": {"name": "Displacertron", "kind": "ausrüstung", "phase": "spät", "weight": 2.0,
		"text": "Projects a hemispherical energy dome where the round lands. For ten seconds nothing gets in: bullets, beams, rockets and grenades are reflected away and blasts from outside are held back. Everyone inside is safe and can still fire out freely."},
	"graviton_gun": {"name": "Graviton Gun", "kind": "waffe", "phase": "spät", "weight": 10.0,
		"text": "Fires a ball of compressed gravity. At the target it becomes a black hole: it sucks in people, cars, weapons and trash, spins them around itself and bends the light – until it collapses in an explosion."},
	# "short": kürzerer Name für die Kachel der Waffenauswahl (Schrift 10 px, Kachel 150 px breit)
	"molecular_dissolver": {"name": "Molecular Dissolver (MD-9)", "short": "Molecular Dissolver", "kind": "waffe", "phase": "spät", "weight": 0.3,
		"text": "Close-combat blade whose edge breaks molecular bonds: the agent walks up to the target and stabs. From behind it is lethal – the victim dissolves into glowing dust; from the front it only wounds, so the agent keeps stabbing. The MD-9 carries no detectable signature: police scanners never find it, drawn or holstered – but a drawn blade still makes people panic."},
}


static var _ordered: Array[String] = []
static var _wieldable: Array[String] = []
static var _items: Array[String] = []


## Gürtelausrüstung (Medikit, Auto Medikit) – siehe "item" oben.
static func is_item(weapon_id: String) -> bool:
	return bool(WEAPONS.get(weapon_id, {}).get("item", false))


## Alles, was man in die Hand nehmen kann: ordered() ohne die Gürtelausrüstung. DIE Liste des Waffenmenüs
## (weapon_picker.gd) und der Schnellwahl Strg+1 … Strg+0 (main.gd).
static func wieldable() -> Array[String]:
	if _wieldable.is_empty():
		for weapon_id: String in ordered():
			if not is_item(weapon_id):
				_wieldable.append(weapon_id)
	return _wieldable


## Die Gürtelausrüstung in der Reihenfolge des Katalogs (Medikit vor Auto Medikit) – die Knöpfe der Agentenkachel.
static func items() -> Array[String]:
	if _items.is_empty():
		for weapon_id: String in WEAPONS:
			if is_item(weapon_id):
				_items.append(weapon_id)
	return _items


## Alle IDs von leicht nach schwer ("weight"); gleich schwere in der Reihenfolge des Katalogs. Vollständig – auch die
## Gürtelausrüstung (Missionseditor). Fürs Waffenmenü und die Schnellwahl: wieldable().
static func ordered() -> Array[String]:
	if _ordered.is_empty():
		var ids: Array[String] = []
		for weapon_id: String in WEAPONS:
			ids.append(weapon_id)
		var rank := {}
		for i in ids.size():
			rank[ids[i]] = i
		ids.sort_custom(func(a: String, b: String) -> bool:
			var wa := float(WEAPONS[a].get("weight", 99.0))
			var wb := float(WEAPONS[b].get("weight", 99.0))
			return wa < wb if wa != wb else int(rank[a]) < int(rank[b]))
		_ordered = ids
	return _ordered


static func has(weapon_id: String) -> bool:
	return WEAPONS.has(weapon_id)


## Ein Missionsgegenstand (cargo.gd), keine Waffe – liegt am Boden wie eine, wird aber in der linken Hand getragen.
static func is_cargo(weapon_id: String) -> bool:
	return Cargo.has(weapon_id)


static func display_name(weapon_id: String) -> String:
	if WEAPONS.has(weapon_id):
		return WEAPONS[weapon_id]["name"]
	return Cargo.display_name(weapon_id)   # Missionsgegenstand – oder die Kennung selbst, wenn es beides nicht ist


## Name für enge Stellen (Kachel der Waffenauswahl): "short", sonst der volle Name.
static func short_name(weapon_id: String) -> String:
	if not WEAPONS.has(weapon_id):
		return Cargo.short_name(weapon_id)
	return String(WEAPONS[weapon_id].get("short", WEAPONS[weapon_id]["name"]))


static func description(weapon_id: String) -> String:
	if WEAPONS.has(weapon_id):
		return WEAPONS[weapon_id]["text"]
	return Cargo.description(weapon_id)


static func icon_path(weapon_id: String) -> String:
	return ICON_DIR + weapon_id + ".png"


static func select_sound_path(weapon_id: String) -> String:
	return SOUND_DIR + "select_" + weapon_id + ".wav"
