extends RefCounted
## weapon_stats.gd – Kampfwerte, Verhalten und Sounds jeder Waffe (Rechtsklick in die Welt).
##   kind:      Verhalten in combat.gd (bullet, laser, lance, graviton, mace, flame, rocket, grenade,
##              explosive, mine, wire, persuade, disrupt, heal, timebubble, disguise, turret, satellite, stasis, displace,
##              dissolve, remote – Haftbombe mit Fernzünder, remote_bombs.gd)
##   concealed: true = der Polizei-SCANNER findet sie nicht, weder gezogen noch weggesteckt (bystanders.scan_betrays).
##              GEZOGEN sieht man sie trotzdem (Panik, Warnung). Nur der Molecular Dissolver.
##   auto:      true = feuert bei gehaltener Taste weiter, false = eine Aktion pro Klick
##   interval:  Sekunden zwischen zwei Schüssen/Aktionen
##   damage:    Schaden pro Treffer (bei lance/flame: pro Sekunde)
##   range:     Reichweite in Metern (Grundwert auf gleicher Höhe – wer höher steht, schießt weiter,
##              siehe range_with_height unten). Beim Persuadertron die Griffweite im Nahkontakt.
##   spread:    Streuung in Grad
##   radius:    Wirkungsradius (Explosionen, Wolken, Felder)
##   muzzle:    Abstand der Mündung vom Griff (Modell-Einheiten, siehe weapon_model.gd)
##   flash:     Länge des Mündungsfeuers in Metern (nur kind "bullet", Fx.muzzle_flash; Standard 0,5)
##   precision: true = Präzisionswaffe. In der Hand eines AGENTEN entscheidet die TREFFERZONE:
##              Kopf = sofort tot, Brust = halber Schaden, Unterkörper = ein Viertel. Gezielt wird mit der
##              Maus – der Kamerastrahl wird gegen die Körperachse geschnitten, die Höhe unter dem Zeiger
##              ist also die Trefferhöhe (combat._aim_for). Näher zoomen macht das Zielen leichter.
##              Für NPC gilt die Regel nicht – mit ihrer Streuung (npc_combat.AIM_ERROR, auf 20 m rund 70 cm)
##              träfen sie nie einen Kopf und die Scharfschützen auf den Dächern wären harmlos.
##   pierce:    DURCHSCHLAG (Wunsch 2026-10-04: „die Kugel wird nicht gestoppt, sondern trifft bis zu 3 Personen in einer Reihe“):
##              Eine Kugel (kind "bullet") geht durch bis zu so viele FIGUREN hindurch, jede mit vollem Schaden und eigener
##              Trefferzone; Wände, Autos, Objekte und Drohnen stoppen sie. Das Laservisier markiert die Getroffenen (combat.pierce_preview).
##   wake:      MATRIX-SPUR (Wunsch 2026-10-04): Die Flugbahn der Kugel verformt die Luft, also das Bild – fx.bullet_wake, Faktor
##              auf die Stärke (nur Gewehr). combat._bullet zeichnet sie von der Mündung bis zum letzten Treffer.
##   sight:     true = Laservisier (laser_sight.gd): Laserpunkt und Linie am Zielpunkt, bei "pierce" mit den Marken der Getroffenen
##   silent:    true = der Schuss löst KEINEN Alarm aus (combat._update_firing: kein Fluchtradius, kein shots_fired) – Repulsor Rifle
##   shove:     kind "shove": {speed, up, car, disarm}, siehe den Eintrag der Waffe
##   (RÖNTGENBLICK – Wunsch 2026-10-04: „mit jeder Waffe soll das gehen, nicht nur mit Sniper“ – ist KEIN Waffenmerkmal: Wer irgendeine Waffe
##   gezogen hat, sieht das Haus unter dem Zeiger, sofern es in ihrer Reichweite liegt, als Strichzeichnung samt den Leuten auf seinen Etagen,
##   siehe combat._update_hover. Nur zum Sehen: Schüsse bleiben physisch, Fenster offen, Wände und Möbel als Deckung.)
##   car_factor:Zusatzfaktor auf den Schaden an FAHRZEUGEN (Standard 1.0). Ein Scharfschützengewehr macht
##              gegen Blech fast nichts – seine Stärke ist Präzision, nicht Durchschlag.
##   sounds:    zufällig einer pro Schuss (Dateien in audio/sfx/combat/)
##   charge:    AUFLADEN (Wunsch 2026-10-04): Wer die rechte Taste HÄLT, lädt die Waffe auf; geschossen wird erst beim LOSLASSEN
##              (combat._update_charge; NPCs, Gefolge und Polizeidrohnen entscheiden je Feuerstoß selbst: Schnellfeuer oder Laden,
##              combat.choose_charge, Stellschrauben Config.NPC_CHARGE_*). Ein kurzer Klick
##              ist ein Schuss ohne Ladung. {"time": Sekunden bis voll, "damage": Schadensfaktor bei voller Ladung, "beam": Faktor auf
##              Strahlbreite bei voller Ladung, "heat": Faktor auf die Hitze des Schusses}; dazwischen linear (combat._fire_charged).
##              Ton: weapon_power_up beim Laden (steigende Tonhöhe), weapon_charged, sobald voll.

## Nur für die drei Stellschrauben der Höhen-Reichweite (siehe range_with_height). config.gd lädt nichts
## nach, darum ist diese Richtung zyklenfrei – und die Werte stehen dort, wo alle anderen auch stehen.
const Config = preload("res://scripts/config.gd")

const SOUND_DIR := "res://audio/sfx/combat/"

## MAGAZIN UND HITZE
## "mag"    – Schuss bis zum Nachladen (bei Dauerwaffen: Feuertakte). Ist es leer, legt die Waffe
##            "reload" Sekunden Pause ein und füllt aus dem Vorrat nach. Der VORRAT ist "ammo".
## "reload" – Nachladezeit in Sekunden.
## "heat"   – Hitze je Schuss. Bei 1,0 ist die Waffe überhitzt und sperrt, bis sie wieder unter
##            Config.WEAPON_HEAT_READY abgekühlt ist. Waffen ohne Eintrag überhitzen nie: Ein Raketenwerfer
##            mit einer Rakete im Rohr hat nichts, was heißlaufen könnte, eine Minigun sehr wohl.
##
## MUNITION ("ammo"): Wie oft die Waffe auslöst, bis sie leer ist. Bei Dauerwaffen (Flammenwerfer,
## Plasmalanze) löst sie je "interval" aus, die Zahl ist dort also Brenndauer mal Feuerrate: Der Flammenwerfer
## hält mit 120 rund 18 Sekunden durch. Gezählt wird an genau EINER Stelle (combat._update_firing, dort wo
## gun.cooldown gesetzt wird) - jede Waffe, jeder Schütze, Agent wie Passant.
const STATS := {
	"uzi": {"kind": "bullet", "ammo": 180, "mag": 50, "reload": 1.6, "heat": 0.014, "auto": true, "interval": 0.11, "damage": 7.0, "range": 22.0, "spread": 4.0,
		"muzzle": 0.31, "color": Color(1.0, 0.85, 0.3), "width": 0.035, "flash": 0.5,
		"sounds": ["weapon_uzi_1", "weapon_uzi_2", "weapon_uzi_3", "weapon_uzi_4"]},
	"minigun": {"kind": "bullet", "ammo": 300, "mag": 75, "reload": 3.0, "heat": 0.015, "auto": true, "interval": 0.06, "damage": 6.0, "range": 26.0, "spread": 5.0,
		"muzzle": 0.75, "color": Color(1.0, 0.55, 0.15), "width": 0.05, "flash": 0.75,
		"sounds": ["minigun_shoot_1", "minigun_shoot_2", "minigun_shoot_3", "minigun_shoot_4"],
		"stop_sounds": ["minigun_wind_down_1", "minigun_wind_down_2", "minigun_wind_down_3", "minigun_wind_down_4"]},
	"long_range_rifle": {"kind": "bullet", "ammo": 14, "mag": 4, "reload": 2.4, "auto": true, "interval": 1.6, "damage": 95.0, "range": 70.0, "spread": 0.2,
		"muzzle": 1.0, "color": Color(0.9, 0.95, 1.0), "width": 0.04, "trail": 0.5, "knock": true, "flash": 0.95,
		"precision": true, "car_factor": 0.02, "pierce": 3, "wake": 1.0, "sight": true,
		"sounds": ["weapon_rifle"]},
	# REPULSOR RIFLE (kind "shove", Wunsch 2026-10-04): wie das Scharfschützengewehr ein Strahl entlang der Ziellinie (mit Laservisier und
	# Matrix-Spur), aber OHNE Schaden: Die erste Figur oder der erste Wagen auf der Linie wird weit weggestoßen. "shove": speed = Tempo
	# der Figur in m/s (klingt mit Config.STAGGER_DECAY ab: 15 m/s = rund 19 m), up = Hüpfer nach oben (genug, um den 28–30-cm-Sockel einer
	# Brüstung oder Fensterbank zu überfliegen und abzustürzen – der Sturzschaden ist der normale), car = Tempo des Wagens, air = Tempo einer Drohne oder eines Flugwagens in der Luft, trash = Tempo von losem Müll (Kiste, Tonne, Sack; up gilt auch für ihn), disarm = die gezogene Waffe fällt
	# aus der Hand. "silent": kein Alarm (kein Fluchtradius, keine Fahndungsmeldung). "sight": Laservisier.
	"repulsor_rifle": {"kind": "shove", "ammo": 10, "mag": 2, "reload": 2.6, "auto": false, "interval": 1.5, "damage": 0.0, "range": 45.0, "spread": 0.2,
		"muzzle": 1.0, "color": Color(0.55, 0.9, 1.0), "width": 0.05, "trail": 0.3, "flash": 0.6, "wake": 1.0, "sight": true, "silent": true,
		"shove": {"speed": 15.0, "up": 3.5, "car": 14.0, "air": 12.0, "trash": 18.0, "disarm": true},
		"sounds": ["weapon_repulsor"]},
	"pulse_laser": {"kind": "laser", "ammo": 70, "mag": 20, "reload": 2.0, "heat": 0.052, "auto": true, "interval": 0.35, "damage": 28.0, "range": 35.0, "spread": 0.5,
		"muzzle": 0.59, "color": Color(1.0, 0.12, 0.08), "width": 0.12, "sounds": ["weapon_laser"],
		"charge": {"time": 1.4, "damage": 4.0, "beam": 4.0, "heat": 2.0}},
	# Plasmalanze (Bild seit 2026-10-19 nach dem Original, plasma_lances.gd): width = Durchmesser des Plasmaschlauchs (Vorlage: gut
	# halb so dick wie eine Figur hoch ist), color = sein kühles Weiß-Blau (auch Licht und Funken). Vorher Magenta, 0,22 m.
	# 0,9 statt 0,75: im Probelauf maß der Strahl 0,50 Figurenhöhen, die Vorlage ~0,6.
	"plasma_lance": {"kind": "lance", "ammo": 24, "mag": 8, "reload": 2.6, "heat": 0.13, "auto": true, "interval": 1.0, "damage": 60.0, "range": 30.0,
		"muzzle": 0.83, "color": Color(0.85, 0.92, 1.0), "width": 0.9, "sounds": ["weapon_plasma_lance"]},
	# Schwarzes Loch (combat/black_holes.gd): damage = Kernschaden-Grundwert (je Sekunde × CORE_DPS) und Maß der
	# Explosion am Ende (× EXPLOSION_SHARE = 110 wie der Raketenwerfer), radius = Sprengradius wie der Raketenwerfer,
	# pull = Reichweite des Sogs, life = Lebenszeit in Sekunden, speed = Flugtempo der Kugel.
	"graviton_gun": {"kind": "graviton", "ammo": 12, "mag": 3, "reload": 2.8, "auto": true, "interval": 2.2, "damage": 90.0, "range": 32.0, "radius": 4.5,
		"pull": 18.0, "life": 6.0, "speed": 12.0,
		"muzzle": 0.75, "color": Color(0.65, 0.35, 1.0), "width": 0.3, "sounds": ["weapon_charged"]},
	# ELECTRON MACE = GRUPPENWAFFE (Nutzer 2026-10-04: „etwas schwächer, aber Gruppenschaden“): Der Blitz springt von der Person am
	# Zielpunkt bis zu "chain" mal auf die nächste noch ungetroffene in "chain_range" Metern, jeder Sprung mit "chain_falloff" mal dem
	# Schaden des vorigen (24 -> 19 -> 15 -> 12). Endet er im Wasser (oder steht sein Ziel darin), trifft er ALLE, die im selben
	# Wasser stehen ("water_radius" m, höchstens "water_max", je "water_factor" mal Schaden) – siehe combat._mace / _mace_water.
	"electron_mace": {"kind": "mace", "ammo": 50, "mag": 15, "reload": 1.8, "heat": 0.07, "auto": true, "interval": 0.45, "damage": 24.0, "range": 12.0,
		"chain": 3, "chain_range": 5.0, "chain_falloff": 0.8, "water_radius": 20.0, "water_factor": 0.8, "water_max": 10,
		"muzzle": 0.38, "color": Color(0.45, 0.7, 1.0), "sounds": ["weapon_electron_mace"],
		"charge": {"time": 1.2, "damage": 3.0, "beam": 4.0, "heat": 2.0}},
	"flamer": {"kind": "flame", "ammo": 120, "mag": 40, "reload": 2.8, "heat": 0.026, "auto": true, "interval": 0.15, "damage": 55.0, "range": 8.0, "spread": 18.0,
		"muzzle": 0.57, "color": Color(1.0, 0.5, 0.1), "sounds": ["flamer_shot"],
		"start_sounds": ["flamer_open"], "stop_sounds": ["flamer_close"]},
	"launcher": {"kind": "rocket", "ammo": 8, "mag": 1, "reload": 2.6, "auto": true, "interval": 1.8, "damage": 110.0, "range": 50.0, "radius": 4.5,
		"speed": 28.0, "muzzle": 0.34, "color": Color(1.0, 0.45, 0.15), "sounds": ["weapon_rocket"]},
	# cloud = so lange steht die Wolke und betäubt jeden, der hineingerät (combat._update_gas); duration = so lange
	# bleibt jemand nach dem letzten Kontakt betäubt (vorher 9 s – "etwas zu lange, nachdem die Wolke weg ist")
	"knockout_gas": {"kind": "grenade", "ammo": 6, "mag": 1, "reload": 1.4, "payload": "knockout", "auto": false, "interval": 1.2, "range": 18.0,
		"radius": 5.0, "duration": 4.0, "cloud": 30.0, "muzzle": 0.1, "color": Color(0.4, 1.0, 0.5), "sounds": []},
	# Dieselbe Rauchgranate wie das Betäubungsgas, nur lila (Wunsch 2026-09-25): cloud = Standzeit der Wolke,
	# duration = so lange bleibt jemand nach dem letzten Kontakt "Psycho" (walker.go_psycho)
	"psycho_gas": {"kind": "grenade", "ammo": 6, "mag": 1, "reload": 1.4, "payload": "psycho", "auto": false, "interval": 1.2, "range": 18.0,
		"radius": 5.0, "duration": 6.0, "cloud": 30.0, "muzzle": 0.1, "color": Color(1.0, 0.35, 0.85), "sounds": []},
	"nuclear_grenade": {"kind": "grenade", "ammo": 2, "mag": 1, "reload": 3.5, "payload": "nuke", "auto": false, "interval": 4.0, "range": 20.0,
		"radius": 16.0, "damage": 400.0, "fuse": 1.5, "muzzle": 0.1, "color": Color(1.0, 0.9, 0.4),
		"sounds": [], "blast_sounds": ["weapon_atomic_nuke"]},
	"high_explosive": {"kind": "explosive", "ammo": 4, "mag": 1, "reload": 1.6, "auto": false, "interval": 1.0, "radius": 7.0, "damage": 160.0,
		"fuse": 10.0, "muzzle": 0.1, "color": Color(1.0, 0.5, 0.15), "sounds": []},
	# Zeitbombe wie die Ladung (combat._place_charge): fuse = Zünder, duration = so lange stehen getroffene Autos
	"ion_mine": {"kind": "mine", "ammo": 4, "mag": 1, "reload": 1.6, "auto": false, "interval": 1.0, "radius": 6.0, "damage": 50.0, "fuse": 10.0,
		"duration": 8.0, "muzzle": 0.1, "color": Color(0.35, 0.6, 1.0), "sounds": []},  # Ablegegeräusch: combat._place_charge
	# REMOTE EXPLOSIVE (kind "remote", Nutzer 2026-10-19, combat/remote_bombs.gd): Haftbombe ohne Zeitzünder. Rechtsklick = hingehen und
	# anheften (Wand, Auto, Objekt, Boden), der nächste Rechtsklick zündet (Zünder in der Hand). radius/damage knapp unter High
	# Explosive, Krater nur am Boden, tödlicher Kern wie combat.CHARGE_KILL_RADIUS. Kein "range": Der Agent geht hin wie bei der Ladung.
	"remote_explosive": {"kind": "remote", "ammo": 3, "mag": 1, "reload": 1.6, "auto": false, "interval": 1.0, "radius": 6.5, "damage": 150.0,
		"muzzle": 0.1, "color": Color(1.0, 0.12, 0.08), "sounds": []},
	# Razor Wire (razor_wires.gd): range = so weit darf der Zeiger entfernt sein, length = Draht je Rolle (m), damage = je Verletzung (alle 0,6 s am
	# Draht), durability = Verletzungen, die ein Stück aushält, bevor es verbraucht ist
	"razor_wire": {"kind": "wire", "ammo": 3, "mag": 1, "reload": 1.6, "payload": "razor", "auto": false, "interval": 1.0, "range": 20.0, "damage": 18.0,
		"length": 24.0, "durability": 10, "muzzle": 0.1, "color": Color(0.85, 0.9, 1.0), "sounds": ["laying_wire"]},
	"trigger_wire": {"kind": "wire", "ammo": 3, "mag": 1, "reload": 1.6, "payload": "trigger", "auto": false, "interval": 1.0, "range": 10.0,
		"damage": 120.0, "radius": 3.5, "muzzle": 0.1, "color": Color(1.0, 0.55, 0.1), "sounds": ["laying_wire"]},
	# PERSUADERTRON: Bekehrt wird im NAHKONTAKT, nicht per Strahl (combat.persuade_now, der Weg dorthin in
	# persuade_orders.gd). "range" ist deshalb die Griffweite von rund zwei Metern – die Zielanzeige rechnet
	# damit, und ein Wert von 12 m versprach dort einen Fernschuss, den es nicht mehr gibt. Die Farbe ist das
	# Eisblau-Weiß der Verwandlung (conversion_fx.gd); der Persuadertron 2 ist heller, fast weiß.
	# "police": true – der Persuadertron 2 bekehrt auch Config.HARD_ROLES (Polizei, Miliz, Church, fremde Agenten).
	"persuadertron": {"kind": "persuade", "ammo": 30, "mag": 10, "reload": 1.4, "auto": false, "interval": 0.8, "range": 2.0, "police": false,
		"muzzle": 0.26, "color": Color(0.45, 0.75, 1.0), "sounds": ["persuarer"]},
	"persuadertron_2": {"kind": "persuade", "ammo": 30, "mag": 10, "reload": 1.4, "auto": false, "interval": 0.8, "range": 2.0, "police": true,
		"muzzle": 0.29, "color": Color(0.75, 0.85, 1.0), "sounds": ["persuarer"]},
	"disrupter": {"kind": "disrupt", "ammo": 6, "mag": 2, "reload": 2.0, "auto": false, "interval": 1.5, "range": 10.0, "radius": 6.0,
		"muzzle": 0.23, "color": Color(1.0, 0.9, 0.3), "sounds": ["weapon_charged"]},
	# MEDIKIT UND AUTO MEDIKIT sind GÜRTELAUSRÜSTUNG (weapons.gd "item"), keine Waffen in der Hand: benutzt über den Knopf der
	# Agentenkachel (combat.use_medikit). "ammo" = Ladungen, "damage" = geheilte Lebenspunkte je Ladung, "interval" = Pause bis zur
	# nächsten Ladung desselben Geräts (Medikit: kurz, nur gegen Doppelklick-Verschwendung; Auto Medikit: sein Zündabstand).
	# "mag"/"reload" gelten nur für den (nie benutzten) Weg über die Hand, wenn ein Passant eines trägt.
	"medikit": {"kind": "heal", "ammo": 3, "mag": 1, "reload": 2.0, "auto": false, "interval": 1.5, "damage": 60.0, "muzzle": 0.1,
		"color": Color(0.3, 1.0, 0.5), "sounds": ["weapon_power_up"]},
	"auto_medikit": {"kind": "heal", "ammo": 3, "mag": 1, "reload": 2.0, "auto": false, "interval": 10.0, "damage": 60.0, "passive": true, "muzzle": 0.1,
		"color": Color(0.3, 0.95, 1.0), "sounds": ["weapon_power_up"]},
	# CHROMOTAP = ZEITBLASE (Neubau 2026-10-19, time_bubbles.gd; vorher kind "drain", Lebensenergie absaugen): Projektor-Puls bis "range",
	# am Auftreffpunkt eine schwebende Kugel mit "radius" m für "duration" s – alle Figuren und Wagen darin in Zeitlupe (Faktor
	# TimeBubbles.SLOW 0,25), auch die eigenen Agenten. "ammo" = Ladungen je Einsatz, "interval" = Pause zwischen zwei Blasen.
	"chromotap": {"kind": "timebubble", "ammo": 3, "mag": 3, "reload": 2.0, "auto": false, "interval": 3.0, "range": 30.0,
		"radius": 11.0, "duration": 12.0, "muzzle": 0.26, "color": Color(1.0, 0.68, 0.26), "sounds": ["weapon_charged"]},
	# CLONE SHIELD: ein SCANNER im Nahkontakt wie der Persuadertron (clone_orders.gd). Der Agent geht zu einer Person,
	# tastet sie ab und trägt danach ihren Körper (agent.wear_clone, Effekt clone_fx.gd). "duration" = so lange hält
	# die Tarnung in Sekunden; 0.0 = bis zum feindlichen Treffer (seit 2026-10-06, combat.clone_duration ->
	# agent.DISGUISE_UNTIL_HIT). Eigene Schüsse verraten den Klon nicht mehr. "range" = Griffweite wie beim
	# Persuadertron (Zielanzeige), "ammo" = so oft lässt sich klonen.
	# Mintgrün: vom eisblauen Persuadertron und vom hellblauen Polizei-Scanner zu unterscheiden.
	"clone_shield": {"kind": "disguise", "ammo": 3, "mag": 1, "reload": 2.5, "auto": false, "interval": 1.0, "duration": 0.0, "range": 2.0,
		"muzzle": 0.1, "color": Color(0.3, 1.0, 0.7), "sounds": ["time_machine"]},
	# MOLECULAR DISSOLVER (MD-9): Nahkampfklinge. Rechtsklick auf eine Person -> ein Agent geht hin (dissolve_orders.gd)
	# und stößt zu (combat.dissolve_now). "range" ist die Griffweite für die Zielanzeige, "muzzle" die Klingenspitze in
	# Modell-Einheiten (weapon_model._model_molecular_dissolver). Keine Munition (ammo fehlt = unbegrenzt), "interval" =
	# Pause bis zum nächsten Stoß (dissolve_orders._cooling – seit 2026-10-11 wirklich gelesen). "concealed": siehe oben.
	# VORN SCHWACH, HINTEN TÖDLICH (Nutzerwunsch 2026-10-11: „von vorn ... stark reduziert, von hinten ... sehr stark“),
	# gemessen am KÖRPER des Opfers beim Ausholen (Vision.front_dot: +1 Agent genau vorn, -1 genau hinten):
	#   front_dot <= "back_cos" (-0,34: mehr als ~110° neben der Nase) -> tödlich, Zerfall zu Staub (effects/dissolve_fx.gd)
	#   front_dot >= "front_cos" (0,5: innerhalb ±60° vor der Nase)    -> "front_damage"
	#   dazwischen linear von "flank_damage" (gleich vor dem Rückenbogen) bis "front_damage" (combat.stab_damage)
	#   Reicht der Schaden für den Rest der Lebenspunkte, zerfällt das Opfer auch von vorn. Ein Passant (40) braucht von vorn
	#   fünf Stiche (8), genau von der Seite (90°: 16,3) drei, erst kurz vor dem Rückenbogen (ab ~103°: 20+) zwei, von
	#   hinten einen.
	"molecular_dissolver": {"kind": "dissolve", "auto": false, "interval": 0.6, "range": 1.3, "concealed": true,
		"front_damage": 8.0, "flank_damage": 22.0, "back_cos": -0.34, "front_cos": 0.5,
		"muzzle": 0.3, "color": Color(0.3, 0.85, 1.0), "sounds": ["zapped_into_dust"]},
	# Wachturm (sentries.gd, Neubau 2026-10-19): damage je Schuss, "burst" Schuss je Feuerstoß im Abstand "burst_gap", "pause"
	# zwischen zwei Stößen, "lock" Sekunden Zielstrahl vor dem ersten Stoß, "duration" Laufzeit der Ladung, "health" Panzer
	"cerberus_iff": {"kind": "turret", "ammo": 2, "mag": 1, "reload": 3.0, "auto": false, "interval": 8.0, "damage": 20.0, "range": 18.0,
		"duration": 40.0, "burst": 3, "burst_gap": 0.11, "pause": 0.8, "lock": 0.3, "health": 150.0,
		"muzzle": 0.1, "color": Color(1.0, 0.2, 0.25), "sounds": ["iff_go"]},
	"satelite_rain": {"kind": "satellite", "ammo": 1, "mag": 1, "reload": 4.0, "auto": false, "interval": 12.0, "damage": 70.0, "range": 90.0,
		"radius": 9.0, "strikes": 40, "targeting": 10.0, "barrage": 3.4, "muzzle": 0.1,
		"color": Color(1.0, 0.95, 0.6), "sounds": ["satelite_go"], "blast_sounds": ["satelite_strike"]},
	"stasis_field": {"kind": "stasis", "ammo": 4, "mag": 1, "reload": 2.2, "auto": false, "interval": 6.0, "range": 20.0, "radius": 6.0, "duration": 8.0,
		"muzzle": 0.19, "color": Color(0.35, 0.6, 1.0), "sounds": ["time_machine"]},
	# Schutzkuppel (combat._displace, domes.gd): radius = Halbkugel in m, duration = Standzeit in s
	"displacertron": {"kind": "displace", "ammo": 6, "mag": 3, "reload": 1.8, "auto": false, "interval": 2.5, "range": 24.0,
		"radius": 5.5, "duration": 10.0, "muzzle": 0.28, "color": Color(0.25, 0.55, 1.0), "sounds": []},
}

# ==============================================================================
#  HÖHENVORTEIL
# ==============================================================================
## Wer höher steht als sein Ziel, schießt weiter. Ohne diesen Zuschlag wäre Höhe sogar ein NACHTEIL: Eine
## Etage sind Config.FLOOR_HEIGHT = 3 m, ein Dach im 8. Stock liegt rund 24 m über der Straße – der schräge
## Weg nach unten frisst die ganze Reichweite auf (eine Uzi mit 22 m käme von dort gar nicht mehr bis zum
## Gehweg). Der Zuschlag wächst mit dem Höhenunterschied und ist auf einen Anteil der Grundreichweite
## gedeckelt, damit aus einer Uzi kein Scharfschützengewehr wird. Was dabei herauskommt (schräge Reichweite,
## in Klammern die waagerechte, die davon auf der Straße ankommt):
##   Uzi 22 m:        +12 m Höhe -> 29,9 m (27,4 m)   +24 m Höhe -> 35,2 m (25,8 m, Deckel greift)
##   Pulslaser 35 m:  +12 m Höhe -> 42,9 m (41,2 m)   +24 m Höhe -> 51,9 m (46,0 m)
##   Gewehr 70 m:     +24 m Höhe -> 86,9 m (83,5 m)   – der Deckel greift erst ab 57,5 m Höhenunterschied
## Die drei Stellschrauben stehen in config.gd (Config.HEIGHT_RANGE_FACTOR / _CAP / _MIN), zusammen mit der
## Brüstungshöhe, gegen die sie gerechnet sind – beides zu trennen wäre eine Falle.

## Nur was wirklich zum Ziel fliegt oder strahlt, gewinnt durch Höhe. Flammenstrahl, Blitzbogen, Sauger,
## Persuadertron, Medikit und alles, was am Boden abgelegt wird (Mine, Draht, Geschützturm), haben ihre
## Reichweite von der Bauart – die wird oben auf dem Dach nicht länger.
const HEIGHT_RANGE_KINDS := ["bullet", "shove", "laser", "lance", "graviton", "rocket", "grenade", "explosive",
	"disrupt", "satellite", "stasis", "displace", "timebubble"]

## GERÄTE FÜR DEN NAHKONTAKT: Sie feuern nie (combat._update_firing lässt sie aus). Ein Rechtsklick auf eine Person
## schickt den Agenten zu ihr hin – Persuadertron (persuade_orders.gd) und Clone Shield (clone_orders.gd).
const TOUCH_KINDS := ["persuade", "disguise", "dissolve"]


static func is_touch(weapon_id: String) -> bool:
	return weapon_id != "" and String(of(weapon_id).get("kind", "")) in TOUCH_KINDS


## Findet der Polizei-Scanner diese Waffe nicht (Molecular Dissolver)? Unbekannte IDs wären die Uzi – also nein.
static func is_concealed(weapon_id: String) -> bool:
	return bool(STATS.get(weapon_id, {}).get("concealed", false))


## Volle Munition einer Waffe. 0 heißt unbegrenzt – so bleibt die Tabelle die eine Wahrheit, und eine
## Waffe ohne Eintrag (oder eine unbekannte ID) feuert weiter wie bisher, statt still leer zu sein.
static func full_ammo(weapon_id: String) -> int:
	return int(STATS.get(weapon_id, {}).get("ammo", 0))


## Werte einer Waffe (unbekannte IDs verhalten sich wie die Uzi).
static func of(weapon_id: String) -> Dictionary:
	return STATS.get(weapon_id, STATS["uzi"])


## Wirksame Reichweite eines Schusses von der Mündung "from" auf den Zielpunkt "to" – die EINE Formel, die
## Agenten (combat.gd) und NPC (npc_combat.gd) benutzen. Der Zuschlag gilt nur nach unten: Wer von der
## Straße hinaufschießt, bekommt nichts dazu und muss näher heran. Genau das macht Höhe wertvoll.
static func range_with_height(stats: Dictionary, from: Vector3, to: Vector3) -> float:
	var base: float = float(stats.get("range", 0.0))
	if base <= 0.0 or not (stats.get("kind", "") in HEIGHT_RANGE_KINDS):
		return base
	var drop: float = from.y - to.y - Config.HEIGHT_RANGE_MIN
	if drop <= 0.0:
		return base
	return base + minf(drop * Config.HEIGHT_RANGE_FACTOR, base * Config.HEIGHT_RANGE_CAP)


static func sound_path(sound_name: String) -> String:
	return SOUND_DIR + sound_name + ".wav"
