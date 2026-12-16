# story_eurocorp.py – KAMPAGNE I: EUROCORP (20 Missionen). Jede Funktion baut eine Mission.
# Mechaniken je Mission stehen im Kommentar darüber (die Abdeckung zählt build.py nach).
from engine import Mission, C, A, O, MUSIC, MUSIC_TENSE, SFX_SIREN, SFX_DOOR, SFX_HORN
from common import *
import maps.ec01
import maps.ec02
import maps.ec03
import maps.ec04
import maps.ec05
import maps.ec06
import maps.ec07
import maps.ec08
import maps.ec09
import maps.ec10
import maps.ec11
import maps.ec12
import maps.ec13
import maps.ec14
import maps.ec15
import maps.ec16
import maps.ec17
import maps.ec18
import maps.ec19
import maps.ec20

EC = "eurocorp"


def new(key, order, title, city, location, codename, time):
	m = Mission(key, EC, order, title, city, location, codename, "EUROCORP COMMAND", time)
	return m


# ======================================================================================================================
#  ACT I — ORDER
# ======================================================================================================================

# 01: EINSTIEG I (Nutzer 2026-10-27: „die ersten Missionen sind zum Reinkommen, um die Spielmechaniken kennenzulernen,
#     also nicht zu kompliziert“) – Laufen/Rennen/Kamera, Schießen, Persuadertron (ODER: Unfall), Koffer aufheben und
#     abliefern. Alles im Erdgeschoss, eine kleine Wache, Tipps der Analystin über Funk.
def ec01():
	m = new("ec01_welcome_to_eurocorp", 1, "WELCOME TO EUROCORP", "new_york", "NEW YORK · SECTOR 17",
		"OPERATION FIRST LIGHT", "23:40 LOCAL")
	m.handmade(maps.ec01.data())   # handgebaute Karte: tools/campaign/maps/ec01.py
	# EINSTIEG (Nutzer 2026-10-28: „viel zu viel Polizei, viel zu viel harte Waffen, habe auch nur Uzi“): ein Drittel der
	# Streifen, keine Miliz/fremden Agenten/Church auf der Straße, Unguided nur mit Uzi, Polizeieinsatz höchstens Streife
	m.world.update({"street_roles": {"police": 0.35, "punk": 0.6, "soldier": 0.0, "rival_agent": 0.0, "zealot": 0.0,
		"priest": 0.0}, "street_arms": "light", "police_max_stage": 1})
	# kleinere Stadt, mehr Menschen (Nutzer 2026-10-28): Passanten und freie Bürger im Bild × 1,8 (main._world_crowd; seit die
	# freie Karte Türpunkte hat, holt der Nachschub Leute aus den Türen ins Bild – 2,2 drückte die Kreuzung auf 52–68 FPS)
	m.world["crowd"] = 1.8
	m.agents(m.p("start"), KIT_EXTRACT, yaw=180.0)
	# Voss hinten im Erdgeschoss seines Unterschlupfs, der Datenkern auf dem Tisch an der Seitenwand
	voss = m.unit("doctor", m.inside("safe", 4, 3, 0), team="neutral", uid="7C41", access=m.access("safe"), breaks=False,
		health=3.0, yaw=270.0)   # Einstieg: ein Querschläger soll die Mission nicht kosten
	core = m.item("data_core", m.inside("safe", 2, -6, 0))
	# drei Unguided vor der Tür, Blick in die Ash Lane
	for dz, yaw in ((-3.0, 250.0), (0.0, 270.0), (3.0, 290.0)):
		m.unit("punk", m.door("safe", 3.0, dz), "uzi", access=m.access("safe"), alert=20, yaw=yaw)
	# Leben am Kai: zwei Nachtschwärmer auf den Bänken
	m.unit("civilian", m.p("quay_a"), team="civilian", yaw=90.0, breaks=False)
	m.unit("civilian", m.p("quay_b"), team="civilian", yaw=90.0, breaks=False)
	z_safe = m.zone("VOSS SAFEHOUSE", m.door("safe", 3.0), 9)
	z_ext = m.zone("EXTRACT", m.p("extract"), 8)

	brief(m, "DIRECTOR", "Agent. Welcome to EuroCorp. Tonight you stop being a citizen and start being a solution. "
		"Sector 17, New York. Doctor Elias Voss, senior neural architect, walked out of our laboratories with classified "
		"research and went to ground behind Unguided street muscle. Find him. Recover the research. Bring him back alive – "
		"his mind is company property. Your extraction point is marked. EuroCorp is watching. Make us proud.")
	m.page("UTOPIA", "Every EuroCorp citizen carries a UTOPIA implant behind the left ear. It guides mood, attention and "
		"obedience through relay masts. A damaged relay leaves a whole district unguided – and unguided people ask questions.")
	m.page("FIELD BASICS", "Left-click to walk, double-click to run. Q and E turn the camera, the mouse wheel zooms. "
		"Right-click an enemy to fire – hold it and the whole squad attacks. Left-click an item to pick it up.")
	m.dossier(voss, "DR. ELIAS VOSS", "Senior neural architect, UTOPIA division. Left his post nine hours ago with a "
		"shielded data core. Not armed. Do not let him reach a public channel.")
	m.dossier(core, "STOLEN RESEARCH", "Shielded data core taken from EuroCorp labs. Its contents are classified above your clearance.")
	m.armoury(max_=3)

	m.intro([
		sh(m.p("square"), "ANALYST", "Drone link is up. Sector 17, twenty-three forty. Light rain, heavy traffic.", zoom=120, yaw=20),
		# Pivot im Haus zwischen Tür und Voss: Wachen und Voss im Bild, das Haus steht als Gitter (Zielperson drin)
		sh(m.inside("safe", -3.5, 1.5), "ANALYST", "Thermal puts Voss on the ground floor of this house on Ash Lane. Three Unguided "
			"guards at the door.", zoom=40, yaw=300),
		sh(m.p("extract"), "ANALYST", "Your extraction point is the pier on the East River.", zoom=45, yaw=60),
		sh(m.p("start"), "DIRECTOR", "Remember: alive. Unless I say otherwise.", zoom=26),
	])
	m.objective("REACH VOSS'S SAFEHOUSE", C.in_zone("any_agent", z_safe))
	m.objective("DEAL WITH THE GUARDS", C.all_dead())
	m.objective("PERSUADE VOSS – OR MAKE IT AN ACCIDENT", C.persuaded(voss), C.dead(voss), mode="any")
	m.objective("RECOVER THE STOLEN RESEARCH", C.taken(core))
	o5 = m.objective("BRING THE RESEARCH TO EXTRACT", C.delivered(core, z_ext))
	m.rule("TIP MOVE", [m.after_intro()], radio(m, "ANALYST", "Left-click the street to walk, double-click to run. "
		"Q and E turn the camera, the mouse wheel zooms."))
	m.rule("TIP FIRE", [C.in_zone("any_agent", z_safe), C.alarm()], radio(m, "ANALYST", "Guards! Right-click one to "
		"open fire. Hold the button and your whole squad joins in."), mode="any")
	m.rule("TIP PERSUADE", [C.all_dead()], radio(m, "DR. ELIAS VOSS", "Stay back! I didn't steal anything. I took back "
		"what they made me build. Ask your Director what Harbinger is.") + [A.wait(4)] +
		radio(m, "ANALYST", "Agent one carries the Persuadertron. Select him, draw it and right-click Voss.") + [A.wait(4)] +
		radio(m, "DIRECTOR", "And if he refuses to come, he does not leave that building. "
			"Make it look like an accident. Nobody mourns a heart attack."))
	m.rule("VOSS PERSUADED", [C.persuaded(voss)], radio(m, "DR. ELIAS VOSS",
		"Fine. I'll walk. But you'll remember this night when they come for you too.") + [A.flag("voss_alive")])
	m.rule("VOSS DEAD", [C.dead(voss)], [A.flag("voss_dead")] + radio(m, "ANALYST",
		"Voss is down. The coroner will write cardiac arrest."))
	m.rule("TIP PICKUP", [C.persuaded(voss), C.dead(voss)], radio(m, "ANALYST",
		"The data core is on the desk inside. Left-click it to pick it up."), mode="any")
	m.rule("RESEARCH TAKEN", [C.taken(core)], radio(m, "ANALYST",
		"Research secured. The core is warm – somebody has been copying it. Get it to the extraction point."))
	m.outro_and_win([
		sh(z_pos(m, z_ext), "DIRECTOR", "Good work. The research is home. As for Doctor Voss – history will say "
		"whatever we write. Welcome to EuroCorp, Agent.", zoom=30),
	], [C.obj(o5)])
	return m


def z_pos(m, zid):
	for z in m.zones:
		if z["id"] == zid:
			return z["pos"]
	return [0.0, 0.0, 0.0]


# 02: EINSTIEG II – Relais berühren (touched + Zähler), Waffenwahl gegen Gruppen, alle Feinde, Anführerin überzeugen und
#     abliefern, Verstärkung mit Blitz (spawn), Musikwechsel (music). Kleinere Trupps als vorher, kein Radar.
def ec02():
	m = new("ec02_the_unguided", 2, "THE UNGUIDED", "new_york", "NEW YORK · SECTOR 42", "OPERATION SILENT CHOIR",
		"04:20 LOCAL")
	m.handmade(maps.ec02.data())   # handgebaute Karte: tools/campaign/maps/ec02.py
	# unzerstörbar: ein zerschossener Mast machte das Ziel unerfüllbar (Durchspieltest)
	relays = [m.obj(ASSET_RELAY, m.p(k), indestructible=True) for k in ("relay_market", "relay_pump", "relay_scrap")]
	m.agents(m.p("start"), KIT_EXTRACT, yaw=180.0)
	# die Anführerin drinnen im Erdgeschoss ihres Verstecks, unbewaffnet (draußen geriet sie ins Kreuzfeuer – Durchspieltest)
	leader = m.unit("punk", m.inside("hideout", 2, 0, 0), "", "neutral", uid="4D2E", behavior="guard", health=3.0,
		access=m.access("hideout"), yaw=270.0, breaks=False)
	# je zwei Unguided an jedem Relais – sie halten die Masten besetzt
	for k, yaw in (("guard_market", 160.0), ("guard_pump", 200.0), ("guard_scrap", 20.0)):
		g = m.p(k)
		m.unit("punk", g, "uzi", behavior="wander", yaw=yaw)
		m.unit("punk", [g[0] + 3.0, g[1], g[2] + 2.0], "flamer", behavior="wander", yaw=yaw + 40.0)
	reinf = []
	for k in range(3):
		reinf.append(m.unit("punk", m.p("reinforce", dz=k * 2.5 - 2.5), ["uzi", "flamer", "uzi"][k], spawn="script",
			yaw=270.0))
	# das Viertel lebt: Händler am Markt, ein Arbeiter am Pumpenhof, Leute am Kanal
	for k, yaw in (("market_a", 0.0), ("market_b", 90.0), ("market_c", 180.0)):
		m.unit("civilian", m.p(k), team="civilian", yaw=yaw, breaks=False)
	m.unit("civilian", m.p("pump_a"), team="civilian", yaw=270.0, breaks=False)
	m.unit("civilian", m.p("bank_a"), team="civilian", yaw=90.0, breaks=False)
	m.unit("civilian", m.p("bank_b"), team="civilian", yaw=270.0, breaks=False)
	z_ext = m.zone("PRISONER TRANSPORT", m.p("transport"), 8)
	z_hq = m.zone("UNGUIDED HIDEOUT", m.door("hideout", 3.0), 10)
	z_pump = m.zone("PUMP YARD", m.p("relay_pump", dz=6), 9)   # die Verstärkung will den Mast am Pumpenhof zurück

	brief(m, "DIRECTOR", "At oh-four-hundred this morning, twenty-three thousand citizens in Sector 42 dropped off UTOPIA. "
		"No guidance. No curfew. No fear. We call them the Unguided. They call themselves free. Three relay masts in the "
		"district have been cut – stand next to each one and the link will handshake again. Armed rioters hold the streets: "
		"secure the district. Their leader is a woman tagged ID 4D2E. Bring her to the transport in one piece. "
		"We want to know how they cut the signal.")
	m.page("THE UNGUIDED", "Citizens without a working implant. Most are harmless and confused. The armed ones are not.")
	m.page("WEAPONS", "Ctrl+1 to Ctrl+0 hands a weapon to every selected agent; the weapon menu in each agent's tile does "
		"the same. Miniguns and flamers shred groups, the rifle reaches far.")
	m.dossier(leader, "ID 4D2E – UNGUIDED LEADER", "Organiser of the Sector 42 riots. Unarmed. Wanted alive.")
	m.intro([
		sh(m.p("relay_market"), "ANALYST", "Sector 42. Three relay masts dark, twenty-three thousand implants silent.",
			zoom=70, yaw=30),
		sh(m.door("hideout", 4), "ANALYST", "Their leader moves around the hideout. Unarmed – and wanted alive.", zoom=45,
			yaw=300),
		sh(m.p("transport"), "ANALYST", "The prisoner transport waits at the end of Bowery Alley.", zoom=40, yaw=10),
	])
	o1 = m.objective("RESTORE ALL THREE UTOPIA RELAYS", C.counter("relays", 3))
	m.objective("SECURE THE DISTRICT", C.all_dead())
	o3 = m.objective("CAPTURE ID 4D2E", C.persuaded(leader))
	o4 = m.objective("PUT HER ON THE PRISONER TRANSPORT", C.in_zone(leader, z_ext))
	m.rule("TIP RELAY", [m.after_intro()], radio(m, "ANALYST", "Walk an agent up to a relay mast and stand beside it – "
		"the link handshakes by itself."))
	lines = ["Relay one is back. Four thousand people just remembered they have jobs. Tip: Ctrl and a number "
		"hands that weapon to every selected agent – the minigun is made for crowds.",
		"Relay two handshaking. The crowds are getting... quieter.", ""]
	for i, r in enumerate(relays):
		acts = [A.counter("relays")]
		if lines[i]:
			acts += radio(m, "ANALYST", lines[i])
		m.rule("RELAY %d" % (i + 1), [C.touched(r, reach=3.0)], acts)
	m.rule("ALL RELAYS", [C.obj(o1)], radio(m, "DIRECTOR", "The district is listening again. "
		"Now silence the ones still shouting.") + [A.music(MUSIC_TENSE)])
	m.rule("REINFORCEMENTS", [C.counter("relays", 2)], [A.spawn(units=reinf, flash=True)] +
		[A.move(u, z_pump) for u in reinf] + radio(m, "ANALYST", "Movement from the east – they are heading for the pump yard "
			"to take the mast back."))
	m.rule("LEADER DEAD", [C.dead(leader)], [A.fail("ID 4D2E IS DEAD – WE NEEDED HER ALIVE")])
	m.rule("LEADER TAKEN", [C.obj(o3)], radio(m, "ID 4D2E", "You can drag me anywhere. The signal is already out. "
		"Once you have heard the silence, you never want the noise back."))
	m.outro_and_win([sh(z_pos(m, z_ext), "DIRECTOR", "Sector 42 is guided again. Interrogate her gently – "
		"I want the method, not a martyr.", zoom=32)], [C.obj(o4)])
	return m


# 03: EINSTIEG III – LEICHE VERSTECKEN (Nutzer 2026-10-27: „in einer Mission muss ich eine Leiche verstecken, dass niemand
#     Alarm schlägt“): Wächter leise ausschalten, Leiche wegschleifen, bevor die Streife (NPC-Befehle) vorbeikommt –
#     gefunden (body_found) = Niederlage. Dann Beweis ablegen (delivered metal_case), drei Serverblöcke sprengen (destroyed),
#     Beschädigung alarmiert die Hofwache (damaged + alarm-Aktion), Rückzug.
def ec03():
	m = new("ec03_harbinger", 3, "HARBINGER", "london", "LONDON · UTOPIA NETWORK HUB", "OPERATION GLASS SAINT",
		"02:10 LOCAL")
	m.handmade(maps.ec03.data())   # handgebaute Karte: tools/campaign/maps/ec03.py
	servers = [m.obj(ASSET_SERVER, m.p(k), yaw=0) for k in ("server_a", "server_b", "server_c")]
	m.agents(m.p("start"), [["long_range_rifle", "uzi"], ["uzi", "medikit"], ["launcher", "uzi"], ["minigun", "medikit"]],
		yaw=180.0)
	relic = m.item("metal_case", m.p("relic"))
	gate = m.p("gate")
	# der Wachmann steht innen am Westtor und schaut hinaus auf die Wharf Lane
	watch = m.unit("soldier", gate, "uzi", uid="5A1C", yaw=270, alert=14, breaks=False)
	z_post = m.zone("WATCHMAN'S POST", gate, 5)
	z_far = m.zone("YARD EAST END", m.p("yard_east"), 5)
	z_hide = m.zone("THE SHADOWS", m.p("shadows"), 5)
	patrol = []
	for k in range(2):
		patrol.append(m.unit("soldier", m.p("patrol_start", dz=k * 1.5), "uzi", alert=16, breaks=False, yaw=90,
			orders=O.plan([O.go(zone=z_post), O.wait(3), O.go(zone=z_far)], start="script", then="stay",
				name="YARD ROUND")))
	# Hofwache bei den Servern, zwei Mann am Tor des Hubs
	g = m.p("guards")
	guards = [m.unit("soldier", g, "uzi", alert=18, yaw=0), m.unit("soldier", [g[0] + 3, g[1], g[2]], "minigun", alert=18, yaw=0)]
	for dx in (-3.0, 3.0):
		m.unit("soldier", m.door("hub", 3, dx), "uzi", access=m.access("hub"), alert=16, yaw=0)
	# zwei Nachtschwärmer am Uferweg – Zeugen, wenn man unvorsichtig ist
	m.unit("civilian", [-90, 0.1, 105], team="civilian", yaw=180, breaks=False)
	m.unit("civilian", [70, 0.1, 105], team="civilian", yaw=180, breaks=False)
	z_ev = m.zone("HUB FLOOR", m.inside("hub", 0, 0, 0), 6)
	z_ext = m.zone("EXTRACT", m.p("extract"), 8)
	# Nachts im Werksviertel: wenige Passanten – jeder, der die Leiche sieht, meldet sie (bewusst still, keep_life)
	m.world.update({"civilians": 0.15, "traffic": 0.6})
	m.keep_life = True

	brief(m, "DIRECTOR", "Interrogation gave us a name: Harbinger. Not a riot – a virus. It rides UTOPIA's own traffic "
		"and cuts the guidance link from the inside. Its source is the London Network Hub. The hub's security has been "
		"infected; they no longer answer to us. Treat them as hostile – but quietly. A watchman stands at the yard gate. "
		"Take him down without a sound and make sure nobody finds him. Then burn the three infected server blocks in the "
		"yard. One more thing. The Church of the New Epoch has been preaching about 'awakening' for months. Carry this "
		"relic case into the hub and leave it there. When the inspectors arrive, they will find exactly what they expect to find.")
	m.page("HARBINGER", "Unknown neural virus. Severs UTOPIA links. Spreads through relay traffic. Origin: unknown.")
	m.page("BODIES", "Anyone who sees a body walks over, checks it and raises the alarm. Left-click a body to drag it, "
		"right-click to throw it. Out of sight is out of mind – water hides it for good.")
	m.dossier(watch, "WATCHMAN 5A1C", "Infected hub security. Stands at the yard gate. Alone – for now.")
	m.dossier(relic, "CHURCH RELIC CASE", "A sealed reliquary bearing the sigil of the New Epoch. Leave it on the hub floor.")
	m.marker("HIDE THE BODY HERE", z_pos(m, z_hide), "yellow")
	m.intro([
		sh(m.p("server_b"), "ANALYST", "London hub. The yard servers are running hot – that is Harbinger, copying itself.",
			zoom=70, yaw=20),
		sh(gate, "ANALYST", "One watchman at the west gate. A two-man patrol walks the yard every few minutes.", zoom=30,
			yaw=60),
		sh(m.p("shadows"), "ANALYST", "Those crates by the south fence throw a deep shadow. Remember it.", zoom=30, yaw=40),
		sh(m.p("start"), "DIRECTOR", "The relic case is beside you. Carry it with care. It is the most important weapon you have "
			"tonight.", zoom=24),
	])
	m.objective("SILENCE THE WATCHMAN", C.dead(watch))
	# Ziel nicht allein an der Runde der Streife: gerät sie ins Gefecht oder fällt, liefe sie nie zu Ende (Durchspieltest)
	m.objective("HIDE THE BODY BEFORE THE PATROL COMES ROUND", C.orders_done(patrol[0]), C.timer("patrol"), mode="any")
	m.objective("PLANT THE RELIC CASE ON THE HUB FLOOR", C.delivered(relic, z_ev))
	m.objective("DESTROY THE THREE INFECTED SERVER BLOCKS", *[C.destroyed(s) for s in servers])
	o5 = m.objective("REACH EXTRACT", C.in_zone("any_agent", z_ext))
	m.rule("TIP SNEAK", [m.after_intro()], radio(m, "ANALYST", "Agent one has the rifle. One clean shot from the shadows – "
		"walk, don't run, running draws eyes."))
	m.rule("WATCHMAN DOWN", [C.dead(watch)], radio(m, "ANALYST", "He's down. The patrol comes round in forty seconds. "
		"Left-click the body and drag it into the shadows behind the crates at the south fence. Right-click throws it.") +
		[A.timer("patrol", 100, "PATROL PASSES IN")] + [A.wait(40)] +
		[A.orders(u) for u in patrol] + radio(m, "ANALYST", "Patrol is moving. Stay out of their sight."))
	body_rule = m.rule("BODY FOUND", [C.body_found(watch)], [A.fail("THE BODY WAS FOUND – THE WHOLE HUB IS ON ALERT")])
	m.rule("PATROL PASSED", [C.orders_done(patrol[0]), C.timer("patrol")], mode="any", do=[A.rule(body_rule, False)] +
		radio(m, "ANALYST", "Patrol passed. Nobody saw a thing. Now the hub floor."))
	m.rule("RELIC PLACED", [C.delivered(relic, z_ev)], radio(m, "DIRECTOR",
		"Perfect. Tomorrow every feed will say the Church set the world on fire.") +
		radio(m, "ANALYST", "Agent three's launcher will do for the servers. Right-click a server block to fire."))
	m.rule("SERVER HIT", [C.damaged(servers[0]), C.damaged(servers[1]), C.damaged(servers[2])],
		[A.alarm(guards)] + radio(m, "ANALYST", "The yard guards heard that. Here they come."), mode="any")
	m.outro_and_win([wide(m, "DIRECTOR", "Harbinger has a face now, and it wears a cassock. That is what the people "
		"will believe. And belief, Agent, is a kind of order.")], [C.obj(o5)])
	return m


# 04: Eskorte + inszenierter Unfall – NPC-Befehle (go/wait/face), orders_step, Hinterhalt (spawn), Waffe geben
#     (give), Ziel „noch nicht erfüllt“ (objective NOT), Fahndung der Polizei = Niederlage (cover_blown police),
#     Streifenwagen mit Besatzung auf Streife (police_vehicle patrol), Befehle stoppen (orders_stop)
def ec04():
	m = new("ec04_the_perfect_accident", 4, "THE PERFECT ACCIDENT", "paris", "PARIS · RIVE GAUCHE",
		"OPERATION WHITE LILY", "21:15 LOCAL")
	m.handmade(maps.ec04.data())   # handgebaute Karte: tools/campaign/maps/ec04.py
	# in Zivil getarnt: „offiziell seid ihr seine Begleitung – schaut gelangweilt“; die Polizei scannt Getarnte nicht
	m.agents(m.p("start"), KIT_STEALTH, yaw=270.0, disguise="civilian")
	z1 = m.zone("CAFE CORNER", m.p("cafe"), 6)
	z2 = m.zone("BOULEVARD", m.p("boulevard"), 6)
	z_bridge = m.zone("THE BRIDGE", m.p("bridge"), 15)   # die ganze Brückenbreite samt Gehwegen
	vale = m.unit("civilian", m.p("vale"), team="neutral", uid="A0E1", breaks=False, yaw=270.0,
		orders=O.plan([O.go(zone=z1), O.wait(4), O.face(90), O.go(zone=z2), O.wait(3), O.go(zone=z_bridge)],
			start="script", then="stay", name="WALK TO THE BRIDGE"))
	# die Kirchenleute kommen beim Hinterhalt vom Quai herunter
	amb = [m.unit("zealot", m.p("ambush", dx=k * 2.5), w, spawn="script", yaw=0.0)
		for k, w in enumerate(["uzi", "uzi", "flamer", "uzi"])]
	m.police_car(m.p("police_a"), "car", 2, behavior="patrol", team="neutral")
	m.police_car(m.p("police_b"), "car", 2, behavior="patrol", team="neutral")
	# Abendleben: Gäste auf der Café-Terrasse, ein Paar am Brunnen
	m.unit("civilian", [-82, 0.1, -30], team="civilian", yaw=180.0, breaks=False)
	m.unit("civilian", [-88, 0.1, -30], team="civilian", yaw=180.0, breaks=False)
	m.unit("civilian", m.p("fountain", dz=-12), team="civilian", yaw=0.0, breaks=False)
	m.unit("civilian", m.p("fountain", dx=1.2, dz=-12), team="civilian", yaw=0.0, breaks=False)

	brief(m, "DIRECTOR", "Adrian Vale runs communications for our European board. Tonight he is crossing the Rive "
		"Gauche to a press meeting he did not clear with us. Officially, you are his escort. Walk with him to the bridge "
		"and keep him alive until he gets there – the Church wants him too. When he reaches the bridge, I will give you "
		"the second half of your orders. Paris police patrol this district. They are not ours. Do not give them a reason "
		"to look at you.")
	m.dossier(vale, "ADRIAN VALE", "Head of EuroCorp communications, Europe. Charming. Talkative. Too talkative.")
	m.intro([
		sh(m.p("bridge"), "ANALYST", "Rive Gauche, twenty-one fifteen. The sun is going down over the Seine. "
			"That bridge is where his walk ends.", zoom=80, yaw=200),
		sh(m.p("vale"), "ADRIAN VALE", "You're my escort? Good. Walk close and look bored. "
			"Tonight I'm going to tell the truth, and the truth deserves an audience.", zoom=22, follow=vale),
	])
	m.rule("VALE STARTS", [m.after_intro(1.0)], [A.orders(vale)])   # erst nach der Sequenz – sonst ist er schon weg
	o1 = m.objective("ESCORT VALE TO THE BRIDGE", C.in_zone(vale, z_bridge))
	o2 = m.objective("VALE MUST DIE IN AN ACCIDENT", C.dead(vale))
	m.rule("AMBUSH", [C.orders_step(vale, 4)], [A.spawn(units=amb, flash=True)] + [A.move(u, z2) for u in amb] +
		radio(m, "ANALYST", "Church gunmen, north side! Keep Vale breathing – for now."))
	m.rule("AT THE BRIDGE", [C.obj(o1)], radio(m, "DIRECTOR", "Vale has been talking to journalists about something "
		"called C3. Here is the second half: Adrian Vale dies tonight, on that bridge, in an accident. "
		"No police witnesses. No bullets in the news.") + [A.give("remote_explosive")] +
		radio(m, "ANALYST", "A remote charge is in your kit. Accidents happen to cars all the time."))
	m.rule("TOO EARLY", [C.dead(vale), C.objective_not(o1)], [A.fail("VALE DIED BEFORE THE BRIDGE – THE CHURCH GOT HIM")])
	# „Keine Polizeizeugen“ gilt für den Unfall selbst: verloren, wenn Vale stirbt, während die Polizei den Trupp jagt
	# (vorher sofort beim ersten Blick einer Streife verloren – im Durchspieltest nach 17 s, noch in der Eröffnungssequenz)
	m.rule("WITNESSES", [C.dead(vale), C.cover_blown("police")], [A.fail("THE POLICE SAW EVERYTHING – THAT WAS NO ACCIDENT")])
	m.outro_and_win([
		sh(z_pos(m, z_bridge), "ANALYST", "Vehicle fire on the bridge. One fatality, identified by implant as Adrian Vale.", zoom=28),
		sh(z_pos(m, z_bridge), "DIRECTOR", "A tragedy. Draft the condolences. Use the word 'beloved'.", zoom=60, yaw=200),
	], [C.obj(o2)])
	return m


# 05: Eindämmung – Cyber-Lab-Gebäude, drei Wissenschaftler (Zähler gerettet/verloren), Konsolen berühren -> Tore
#     fahren zu (move_object), alle Infizierten, Forschung abliefern, Erschütterung (shake), Lohnwaffe (reward)
def ec05():
	m = new("ec05_containment", 5, "CONTAINMENT", "berlin", "BERLIN · EUROCORP MEDICAL LABORATORY",
		"OPERATION WHITE ROOM", "03:05 LOCAL")
	m.handmade(maps.ec05.data())   # handgebaute Karte: tools/campaign/maps/ec05.py
	m.agents(m.p("start"), KIT_EXTRACT, yaw=180.0)
	acc = m.access("lab")
	# die drei Sauberen sitzen oben im Labor; die Forschung liegt unten
	sci = [m.unit("doctor", m.inside("lab", dx, -4, 1), team="neutral", uid=u, access=acc, breaks=False)
		for dx, u in ((-8, "3B07"), (0, "3B08"), (8, "3B09"))]
	core = m.item("data_core", m.inside("lab", 6, 5, 0))
	# Infizierte: Laborpersonal im Erdgeschoss, einer oben, der Werkschutz vor der Tür und an den Schleusen
	for dx in (-9, -3, 3, 9):
		m.unit("doctor", m.inside("lab", dx, 3, 0), "uzi", access=acc, alert=18, breaks=False)
	m.unit("doctor", m.inside("lab", 0, 6, 1), "electron_mace", access=acc, breaks=False)
	m.unit("police", m.door("lab", 6), "minigun", alert=24, breaks=False)
	m.unit("police", m.p("lock_w", dz=-16), "uzi", alert=20, yaw=0.0, breaks=False)
	m.unit("police", m.p("lock_e", dz=-16), "uzi", alert=20, yaw=0.0, breaks=False)
	m.unit("doctor", m.door("ward", 3), "uzi", alert=18, breaks=False)          # vor der Isolierstation
	m.unit("doctor", m.p("dome", dz=4), "", alert=14, breaks=False)              # Nachtpfleger am Gewächshaus, unbewaffnet
	# Schleusentore stehen offen neben den Öffnungen; die Konsolen draußen auf dem Vorplatz
	cons_a = m.obj(ASSET_CONSOLE, m.p("cons_a"), indestructible=True)
	cons_b = m.obj(ASSET_CONSOLE, m.p("cons_b"), indestructible=True)
	gate_a = m.obj(ASSET_WALL, m.p("gate_a"), yaw=0, indestructible=True)
	gate_b = m.obj(ASSET_WALL, m.p("gate_b"), yaw=0, indestructible=True)
	z_lw = m.zone("WEST LOCK", m.p("lock_w", dz=10), 8)
	z_le = m.zone("EAST LOCK", m.p("lock_e", dz=10), 8)
	z_ext = m.zone("S-BAHN", m.p("extract"), 9)
	# Nachtleben unten: Wartende am S-Bahnhof, Kiosk, Laubenpieper (keine Extra-Streife: bekehrte Forscher
	# heben Waffen auf und wären beim Polizeiscan GESUCHT – im Testlauf erschoss die Streife 3B07 an der Allee)
	m.unit("civilian", m.p("start", dx=-8, dz=14), team="civilian", yaw=90.0, breaks=False)
	m.unit("civilian", m.p("start", dx=-7, dz=16), team="civilian", yaw=270.0, breaks=False)
	m.unit("civilian", m.p("start", dx=-30, dz=-2), team="civilian", yaw=0.0)
	m.unit("civilian", m.p("colony", dx=-6, dz=10), team="civilian", yaw=180.0, breaks=False)
	m.unit("civilian", m.p("colony", dx=-4, dz=10), team="civilian", yaw=180.0, breaks=False)
	m.unit("civilian", m.p("park", dx=-14, dz=-6), team="civilian", yaw=90.0, breaks=False)
	m.reward["weapons"] = ["auto_medikit"]

	brief(m, "DIRECTOR", "Harbinger has reached one of our own. The Berlin medical laboratory went dark forty minutes ago. "
		"Three scientists on the upper floor are still clean – the ones walking the halls with guns are not. Persuade the "
		"survivors to follow you and walk them out; we need at least two. Seal the facility at both pressure-lock consoles "
		"outside. Anyone infected does not leave. And recover the research core from the ground floor. Harbinger must not "
		"get a copy.")
	m.page("INFECTED", "Infected staff keep their memories but lose their guidance. They react to anyone uninfected as a threat.")
	m.page("PRESSURE LOCKS", "Two locks in the south wall are the only way in or out. The consoles on the forecourt arm "
		"them – but only once the clean staff are outside.")
	for u in sci:
		m.dossier(u, "SCIENTIST " + u, "Uninfected. Upper floor. Will follow anyone who promises a way out.")
	m.intro([
		sh(m.p("start"), "ANALYST", "Berlin, oh-three-oh-five. Last train has gone. The laboratory sits on the hill above "
			"the Allee.", zoom=60, yaw=200),
		sh(m.p("yard"), "ANALYST", "One steel wall, two pressure locks. Cameras show three clean heat signatures upstairs. "
			"Everything else is moving wrong.", zoom=70, yaw=20),
		sh(m.door("lab", 2), "SCIENTIST 3B07", "Is someone there? Please. They were fine yesterday. They just... stopped "
			"hearing the voice.", zoom=30),
	])
	m.rule("TIP WAY UP", [m.after_intro()], radio(m, "ANALYST", "Three ways up the hill: the Waldweg through the woods, "
		"the switchback road, the garden lane on the east side. The locks are in the south wall."))
	m.rule("TIP PERSUADE", [m.after_intro(40.0)],
		radio(m, "ANALYST", "The scientists will not walk past the infected on their own. Your Persuadertron will convince them."))
	o1 = m.objective("BRING AT LEAST TWO SCIENTISTS TO THE S-BAHN", C.counter("rescued", 2))
	o2 = m.objective("SEAL THE FACILITY AT BOTH CONSOLES", C.flag("seal_a"), C.flag("seal_b"))
	m.objective("OPTIONAL: ELIMINATE THE INFECTED", C.all_dead())
	o4 = m.objective("RECOVER THE RESEARCH CORE", C.delivered(core, z_ext))
	count_rules(m, "rescued", [C.in_zone(u, z_ext) for u in sci], "RESCUED")
	count_rules(m, "lost", [C.dead(u) for u in sci], "LOST")
	# draußen = durch eine der Schleusen auf den Vorplatz gekommen
	for i, u in enumerate(sci):
		m.rule("OUTSIDE %d" % (i + 1), [C.in_zone(u, z_lw), C.in_zone(u, z_le)], [A.counter("outside")], mode="any")
	m.rule("CLEAN STAFF OUT", [C.counter("outside", 2)], radio(m, "ANALYST", "Two clean scientists on the forecourt. "
		"The locks are armed – use the consoles."))
	m.rule("TOO MANY LOST", [C.counter("lost", 2)], [A.fail("TOO MANY SCIENTISTS LOST")])
	m.rule("SEAL A", [C.touched(cons_a), C.counter("outside", 2)], [A.flag("seal_a"),
		A.move_object(gate_a, (10, 0, 0), seconds=3)] + radio(m, "ANALYST", "West lock sealed."))
	m.rule("SEAL B", [C.touched(cons_b), C.counter("outside", 2)], [A.flag("seal_b"),
		A.move_object(gate_b, (-10, 0, 0), seconds=3)] +
		radio(m, "ANALYST", "East lock sealed. Nothing gets out now. Including you, if you are slow."))
	m.rule("SEALED", [C.obj(o2)], [A.shake(0.6, 1.5), A.sound(SFX_DOOR)])
	m.outro_and_win([sh(z_pos(m, z_ext), "DIRECTOR", "Containment holds. The research survived. The scientists will be "
		"debriefed. Thoroughly.", zoom=30)], [C.obj(o1), C.obj(o2), C.obj(o4)])
	return m


# ======================================================================================================================
#  ACT II — THE ENEMY
# ======================================================================================================================

# 06: False Flag – Fracht zerstören, Beweis ablegen (secure_case), Red-Hand-Bombenleger mit NPC-Befehl (place_bomb
#     remote_explosive), BOMB IS ARMED -> Zündung per Regel (detonate), Explosion (explode), Vergeltung (spawn + move)
def ec06():
	m = new("ec06_false_flag", 6, "FALSE FLAG", "lagos", "LAGOS · APAPA FREIGHT YARD", "OPERATION RED MIRROR",
		"01:30 LOCAL")
	m.handmade(maps.ec06.data())   # handgebaute Karte: tools/campaign/maps/ec06.py
	m.agents(m.p("start"), KIT_ASSAULT, yaw=180.0)
	ev = m.item("secure_case", m.p("case"))
	# die Lieferung: vier Kisten mitten im Güterhof, zwischen den Lagerhallen
	crates = [m.obj(a, m.p("yard", dx, dz)) for a, dx, dz in
		((ASSET_CRATE_A, -6, -4), (ASSET_CRATE_B, 0, 4), (ASSET_CRATE_A, 6, -4), (ASSET_CRATE_B, 8, 6))]
	# Red Hand: Wache an der Lieferung, zwei am Kontrolltor (innen), einer am Kai unter dem Kran
	m.squad_of("punk", m.p("yard", dz=14), 4, ["uzi", "minigun", "uzi", "launcher"])
	m.unit("punk", m.p("gate", dx=-4, dz=16), "uzi", yaw=0.0)
	m.unit("punk", m.p("gate", dx=4, dz=16), "uzi", yaw=0.0)
	m.unit("punk", m.p("quay", dz=-6), "flamer", yaw=90.0)
	z_mission = m.zone("CHURCH MISSION", m.door("mission", 3), 6)
	# der Kurier der Red Hand wartet unter den Marktdächern – bezahlt von uns, ohne es zu wissen
	bomber = m.unit("punk", m.p("courier"), "uzi", team="neutral", uid="9E1D", breaks=False, yaw=90.0,
		orders=O.plan([O.go(zone=z_mission), O.bomb("remote_explosive"), O.go(pos=m.p("courier")), O.leave()],
			start="script", then="leave", name="PLANT A BOMB AT THE MISSION"))
	zeal = m.squad_of("zealot", m.door("mission", 4), 5, ["uzi", "flamer"], spawn="script", access=m.access("mission"))
	z_ext = m.zone("BOAT JETTY", m.p("extract"), 8)
	# Nachtleben: Gläubige vor der Mission, Händler am Markt und am Fischmarkt, Fahrer am Busbahnhof
	m.unit("civilian", m.p("church_square", dx=-6), team="civilian", yaw=180.0, breaks=False)
	m.unit("civilian", m.p("church_square", dx=4), team="civilian", yaw=180.0, breaks=False)
	m.unit("civilian", m.p("market", dz=-20), team="civilian", yaw=90.0, breaks=False)
	m.unit("civilian", m.p("market", dz=24), team="civilian", yaw=90.0, breaks=False)
	m.unit("civilian", m.p("fishmarket", dx=-8), team="civilian", yaw=0.0, breaks=False)
	m.unit("civilian", m.p("fishmarket", dx=6, dz=12), team="civilian", yaw=270.0, breaks=False)
	m.unit("civilian", m.p("buspark", dx=-8, dz=0), team="civilian", yaw=90.0, breaks=False)
	m.unit("civilian", m.p("buspark", dx=10, dz=-2), team="civilian", yaw=270.0)

	brief(m, "DIRECTOR", "The Red Hand – the armed wing of the Unguided – takes delivery of a weapons shipment at the "
		"Apapa freight yard tonight. Destroy every crate. Then carry this case to the Church mission across the yard and "
		"leave it at the door. Inside: a Red Hand armband, a burned prayer book and a list of Church addresses. Frightened "
		"churches hire guards. Guards need guns. Guns need EuroCorp. Once the case is there, our friend from the Red Hand "
		"will add a little punctuation. Then pull out and let them do the rest.")
	m.dossier(bomber, "ID 9E1D – RED HAND COURIER", "Paid by us. Does not know it. Waits under the market awnings on "
		"Marine Road. Will plant a charge at the Church mission.")
	m.page("APAPA", "Freight yard behind mesh fence: one checkpoint gate on Apapa Road, narrow gaps along the quay. "
		"The Church mission stands on Marine Road, beside the street market. Boats leave from the fish-market jetty.")
	m.intro([
		sh(m.p("yard"), "ANALYST", "Apapa, oh-one-thirty. Four crates between the warehouses, Red Hand guards on the "
			"crane deck.", zoom=55, yaw=200),
		sh(m.p("mission"), "ANALYST", "The Church mission is two streets east. The faithful sleep inside.", zoom=40, yaw=230),
		sh(m.p("courier"), "ANALYST", "Our courier is waiting under the awnings for the signal.", zoom=26, follow=bomber),
	])
	m.rule("TIP GATE", [m.after_intro()], radio(m, "ANALYST", "The yard gate is on Apapa Road. If you would rather not "
		"knock, the fence ends at the quay."))
	o1 = m.objective("DESTROY THE RED HAND WEAPONS SHIPMENT", *[C.destroyed(c) for c in crates])
	o2 = m.objective("LEAVE THE RED HAND EVIDENCE AT THE CHURCH MISSION", C.delivered(ev, z_mission))
	o3 = m.objective("TRIGGER THE RETALIATION", C.flag("retaliation"))
	o4 = m.objective("WITHDRAW TO THE BOAT JETTY", C.in_zone("any_agent", z_ext))
	m.rule("COURIER GO", [C.obj(o2)], [A.orders(bomber)] + radio(m, "ANALYST",
		"Evidence placed. The courier is on his way. Step back from the mission."))
	m.rule("BOMB SET", [C.bomb_armed(bomber)], [A.wait(8), A.detonate(bomber), A.explode(zone=z_mission, radius=6,
		damage=60, crater=True), A.shake(1.2, 1.5), A.flag("retaliation"), A.spawn(units=zeal, flash=False)] +
		[A.move(u, z_ext) for u in zeal] +
		radio(m, "ANALYST", "The mission is burning. Church faithful are pouring out – and they are angry at the right people. "
			"Well. At our people. Get to the jetty."))
	m.outro_and_win([sh(m.p("mission"), "DIRECTOR", "War is just a market that has stopped pretending. "
		"Tomorrow both sides will be our customers.", zoom=60, yaw=200)], [C.obj(o1), C.obj(o2), C.obj(o3), C.obj(o4)])
	return m


# 07: Personenschutz – Countdown, Wellen (spawn + move), Lebensanteil der Schutzperson (health) -> Warnung, danach
#     überzeugen und zum Transport bringen
def ec07():
	m = new("ec07_the_protected", 7, "THE PROTECTED", "berlin", "BERLIN · MITTE APARTMENTS", "OPERATION GLASS VEIL",
		"22:40 LOCAL")
	m.handmade(maps.ec07.data())   # handgebaute Karte: tools/campaign/maps/ec07.py
	m.agents(m.door("flat", 6), KIT_DEFEND, yaw=270.0)
	# Miriam wartet im Erdgeschoss hinter ihrer Haustür – die Agenten halten die Straße davor (Testlauf: auf dem
	# Gehweg stand sie mitten im Sammelpunkt der Angreifer und fiel der zweiten Welle zum Opfer)
	miriam = m.unit("doctor", m.inside("flat", 2, 0, 0), team="neutral", uid="A0E2", breaks=False, yaw=270.0,
		access=m.access("flat"))
	z_home = m.zone("VALE APARTMENT", m.door("flat", 3), 10)
	z_ext = m.zone("AIR TRANSPORT", m.p("extract"), 9)
	# die Red Hand kommt aus drei Richtungen: Oranienburger West, Oranienburger Ost, Rosenthaler Nord
	w1 = m.squad_of("punk", m.p("west"), 3, ["uzi", "flamer"], spawn="script", alert=40)
	w2 = m.squad_of("punk", m.p("east"), 4, ["uzi", "minigun", "uzi", "launcher"], spawn="script", alert=40)
	w3 = m.squad_of("punk", m.p("north"), 4, ["uzi", "flamer", "minigun", "uzi"], spawn="script", alert=40)
	# Berliner Nacht: Biergarten unter den Bögen, Tramhaltestelle, Koppenplatz, Kirchhof
	for dx in (-6, -2, 3):
		m.unit("civilian", m.p("arches", dx=dx, dz=10), team="civilian", yaw=180.0, breaks=False)
	m.unit("civilian", m.p("market", dx=-18), team="civilian", yaw=0.0, breaks=False)
	m.unit("civilian", m.p("market", dx=20), team="civilian", yaw=0.0, breaks=False)
	m.unit("civilian", m.p("koppenplatz", dx=2), team="civilian", yaw=90.0, breaks=False)
	m.unit("civilian", m.p("church", dx=-6), team="civilian", yaw=180.0, breaks=False)

	brief(m, "DIRECTOR", "Doctor Miriam Vale – Adrian Vale's sister – sits on the ethics panel that signs every UTOPIA "
		"update. Since the accident she has been asking questions. Questions we would rather answer ourselves. Tonight the "
		"Red Hand has put a price on her head. She is to be protected. A grieving sister killed by terrorists would be a "
		"second tragedy, and we have used up our allowance. Hold the street outside her apartment for four minutes until "
		"the air transport arrives, then take her to it.")
	m.dossier(miriam, "DR. MIRIAM VALE", "Neural ethicist. Sister of the late Adrian Vale. Lives in the front house of the "
		"Hackesche Hoefe on Rosenthaler Strasse. Asks too many questions. Keep her alive.")
	m.page("MITTE", "Old tenement blocks around courtyards. Oranienburger Strasse runs east–west past her door, "
		"Rosenthaler Strasse north–south. The transport lands in Monbijou Park by the Spree.")
	m.intro([
		sh(m.p("street"), "ANALYST", "Rosenthaler Strasse, twenty-two forty. Three ways into this street. "
			"The Red Hand knows all of them.", zoom=60, yaw=200),
		sh(m.door("flat", 1), "DR. MIRIAM VALE", "EuroCorp sent bodyguards. How thoughtful. "
			"Where were you when my brother's car caught fire?", zoom=20, follow=miriam),
	])
	m.rule("CLOCK", [m.after_intro()], [A.timer("transport", 240, "TRANSPORT ARRIVES IN")])
	m.rule("TIP COVER", [m.after_intro(2.0)], radio(m, "ANALYST", "Parked cars on Rosenthaler Strasse make decent cover. "
		"Keep her behind you – they will come along Oranienburger and from the north."))
	o1 = m.objective("PROTECT MIRIAM VALE UNTIL THE TRANSPORT ARRIVES", C.timer("transport"))
	o2 = m.objective("TAKE HER TO THE AIR TRANSPORT IN MONBIJOU PARK", C.in_zone(miriam, z_ext))
	waves(m, [(25, w1), (95, w2), (165, w3)], z_home, start_cond=m.after_intro())
	m.rule("WOUNDED", [C.health(miriam, 50)], radio(m, "ANALYST", "She is hit! Get her out of the line of fire!"))
	m.rule("MIRIAM DEAD", [C.dead(miriam)], [A.fail("MIRIAM VALE IS DEAD")])
	m.rule("TRANSPORT", [C.obj(o1)], radio(m, "ANALYST", "Transport on the pad. Persuade her to come along – she will not like it."))
	m.rule("SHE COMES", [C.persuaded(miriam)], radio(m, "DR. MIRIAM VALE", "My brother didn't die in an accident, did he? "
		"Don't answer. Your face already did."))
	m.outro_and_win([sh(z_pos(m, z_ext), "DIRECTOR", "She is safe. Keep her that way. Safe people are easy to find.",
		zoom=30)], [C.obj(o1), C.obj(o2)])
	return m


# 08: Geiselbefreiung – Tempel mit Kirchenzentrale (faction church), Alarmbedingung (alarm) -> Verstärkung, Geisel
#     finden (Zone auf Etage), überzeugen, herausbringen
def ec08():
	m = new("ec08_the_hostage", 8, "THE HOSTAGE", "rome", "ROME · VIA NOVA", "OPERATION OPEN DOOR", "05:50 LOCAL")
	m.handmade(maps.ec08.data())   # handgebaute Karte: tools/campaign/maps/ec08.py
	m.agents(m.p("start"), KIT_EXTRACT, yaw=180.0)
	acc = m.access("temple")
	renn = m.unit("civilian", m.inside("temple", 4, -3, 2), team="neutral", uid="5D03", access=acc, breaks=False)
	# Tempel: Wache im Erdgeschoss, zwei oben bei Renn, der Priester auf der ersten Etage, zwei am Portal
	m.squad_of("zealot", m.inside("temple", 0, 0, 0), 3, ["uzi", "flamer", "uzi"], access=acc)
	m.squad_of("zealot", m.inside("temple", -4, 2, 2), 2, ["uzi", "minigun"], access=acc)
	m.unit("priest", m.inside("temple", 0, 4, 1), "uzi", access=acc)
	m.squad_of("zealot", m.door("temple", 4), 2, "uzi")
	# Piazza: zwei Zeloten an der Kultstatue, einer oben an der Cordonata, einer an der Rampe
	m.unit("zealot", m.p("piazza", dx=-5, dz=6), "uzi", yaw=0.0)
	m.unit("zealot", m.p("piazza", dx=5, dz=6), "uzi", yaw=0.0)
	m.unit("zealot", m.p("piazza", dx=20, dz=2), "uzi", yaw=0.0)
	m.unit("zealot", m.p("piazza", dx=-42, dz=-2), "flamer", yaw=270.0)
	# Verstärkung kommt beim Alarm vom Quirinal herunter und will das Tor abriegeln
	reinf = m.squad_of("zealot", m.p("reinf"), 4, ["uzi", "flamer", "launcher", "uzi"], spawn="script")
	z_cell = m.zone("RENN'S CELL", m.inside("temple", 4, -3, 2), 5)
	z_ext = m.zone("PORTA – EXTRACT", m.p("extract"), 8)
	# Morgengrauen: Bäcker an der Piazzetta, Frühpendler an der Via Nova, Gärtner im Forum
	m.unit("civilian", m.p("piazzetta", dx=-8, dz=-6), team="civilian", yaw=90.0, breaks=False)
	m.unit("civilian", m.p("piazzetta", dx=9, dz=6), team="civilian", yaw=270.0, breaks=False)
	m.unit("civilian", m.p("forum", dx=-10, dz=10), team="civilian", yaw=0.0, breaks=False)
	m.unit("civilian", [-60.0, 0.1, 40.0], team="civilian", yaw=0.0)
	m.unit("civilian", [70.0, 0.1, 40.0], team="civilian", yaw=180.0)

	brief(m, "DIRECTOR", "Marcus Renn designed the uplink of our lunar station. Twelve hours ago the Church took him from "
		"his apartment in Rome. They are holding him on the second floor of the Temple of the New Epoch on the Via Nova. "
		"Go in, find Renn, walk him out alive. The Church calls its zealots martyrs. Oblige them – but not near Renn. "
		"Once they raise the alarm, expect every zealot in the quarter to come running.")
	m.dossier(renn, "MARCUS RENN", "Orbital engineer. Holds the access codes of Lunar Station Tycho. Priority asset.")
	m.page("THE HILL", "The temple stands on the hill above the Via Nova. Two ways up: the switchback ramp on the west "
		"side, and the straight stair path (cordonata) from the Via Nova. The city gate in the Aurelian wall is due south.")
	m.intro([
		sh(m.p("piazza"), "ANALYST", "The temple. Renn's implant pings from the second floor.", zoom=55, yaw=200),
		sh(m.p("gate"), "ANALYST", "The car waits outside the Porta. Bring him through the gate.", zoom=40, yaw=20),
	])
	m.objective("FIND MARCUS RENN", C.in_zone("any_agent", z_cell))
	m.objective("FREE RENN", C.persuaded(renn))
	o3 = m.objective("BRING RENN THROUGH THE CITY GATE", C.in_zone(renn, z_ext))
	m.rule("ALARM", [C.alarm()], [A.spawn(units=reinf, flash=True)] + [A.move(u, z_ext) for u in reinf] +
		radio(m, "ANALYST", "The temple bells are ringing. Reinforcements moving to cut off your exit."))
	m.rule("RENN FREED", [C.persuaded(renn)], radio(m, "MARCUS RENN", "EuroCorp? Thank God. They kept asking about the "
		"station keys. I told them nothing. I think."))
	m.rule("RENN DEAD", [C.dead(renn)], [A.fail("MARCUS RENN IS DEAD")])
	m.outro_and_win([sh(z_pos(m, z_ext), "DIRECTOR", "Renn is home. Have medical check his memory – and what he "
		"might have told them.", zoom=30)], [C.obj(o3)])
	return m


# 09: Die Neun – neun Schutzpersonen (Zähler der Toten), Gipfel-Countdown, Wellen aus drei Richtungen, MILIZ-SPINNE
#     über die Dächer, Sirene (sound)
def ec09():
	m = new("ec09_the_nine", 9, "THE NINE", "tokyo", "TOKYO · SHIBA PLAZA", "OPERATION NINE CROWNS", "12:00 LOCAL")
	m.handmade(maps.ec09.data())   # handgebaute Karte: tools/campaign/maps/ec09.py
	plaza = m.p("plaza")
	m.agents(m.p("agents"), KIT_DEFEND, yaw=180.0)
	nine = []
	import math
	for k in range(9):
		a = k / 9.0 * 6.283
		nine.append(m.unit("civilian", [round(plaza[0] + math.cos(a) * 7, 2), 0.1, round(plaza[2] + math.sin(a) * 7, 2)],
			team="neutral", uid="9%03X" % (k + 1), breaks=False, yaw=math.degrees(a) + 180))
	z_plaza = m.zone("SUMMIT", plaza, 16)
	# vier Angriffe über die Diagonalen: Kirche aus Nordwest, Red Hand aus Nordost, fremde Agenten aus Südost (über die
	# Scramble-Kreuzung), noch einmal Kirche aus Südwest (durch den Park)
	w1 = m.squad_of("zealot", m.p("w_nw"), 4, ["uzi", "flamer"], spawn="script", alert=45)
	w2 = m.squad_of("punk", m.p("w_ne"), 4, ["uzi", "launcher", "minigun", "uzi"], spawn="script", alert=45)
	w3 = m.squad_of("rival_agent", m.p("w_se"), 3, ["minigun", "uzi", "long_range_rifle"], spawn="script", alert=50)
	w4 = m.squad_of("zealot", m.p("w_sw"), 4, ["uzi", "uzi", "flamer", "minigun"], spawn="script", alert=45)
	spider = m.spider(m.p("spider_a"), route=[m.p("spider_a"), m.p("spider_b"), m.p("spider_c")], spawn="script")
	# Mittag in Shiba: Schaulustige am Ring, Mönche am Tempel, Leute im Park und an der Scramble-Kreuzung
	for dx, dz in ((-36, -10), (36, 12), (-12, 38), (14, -38)):
		m.unit("civilian", m.p("plaza", dx=dx, dz=dz), team="civilian", yaw=0.0)
	m.unit("civilian", m.p("temple", dx=-6), team="civilian", yaw=180.0, breaks=False)
	m.unit("civilian", m.p("temple", dx=6), team="civilian", yaw=180.0, breaks=False)
	m.unit("civilian", m.p("park", dx=10, dz=-10), team="civilian", yaw=45.0)
	m.unit("civilian", m.p("scramble", dx=-8, dz=-8), team="civilian", yaw=45.0)
	m.world.update({"police": True})

	brief(m, "DIRECTOR", "Once a year the Nine – the board that owns EuroCorp – meet in person. This year: Tokyo, the "
		"Shiba plaza. Nine people, one plaza, and every enemy we have ever made. You are their shadow. The summit runs five "
		"minutes. If more than two of the Nine die, there will be a new board – and the first thing it will do is replace "
		"you. Intelligence also reports a militia walker in the district. Militia contracts are not ours this month.")
	m.page("THE NINE", "Nine directors. Nine votes. No names on any public record – only implant IDs 9001 to 9009.")
	m.page("SHIBA PLAZA", "An octagonal ring with eight avenues running out like spokes. Every spoke is a way in. "
		"The temple lies to the north, the old broadcast tower to the north-west, the park to the south-west.")
	m.intro([sh(plaza, "ANALYST", "Summit is live. Nine heartbeats on the plaza, all elevated.", zoom=80, yaw=20),
		sh(plaza, "DIRECTOR", "Smile for the cameras, Agent. You are part of the furniture today.", zoom=30)])
	m.rule("CLOCK", [m.after_intro()], [A.timer("summit", 300, "SUMMIT ENDS IN")])
	o1 = m.objective("PROTECT THE NINE UNTIL THE SUMMIT ENDS", C.timer("summit"))
	waves(m, [(30, w1), (90, w2), (150, w3), (210, w4)], z_plaza, start_cond=m.after_intro())
	m.rule("SPIDER", [C.time(120)], [A.spawn(units=[spider], flash=True), A.sound(SFX_SIREN)] +
		radio(m, "ANALYST", "Militia spider on the rooftops! Its weak spot is on its back – get above it!"))
	m.rule("DOUBT", [C.time(160)], radio(m, "ANALYST", "Strange. The rifle team wears Church colours, but their "
		"implants answer to a EuroCorp key."))
	count_rules(m, "dead_nine", [C.dead(u) for u in nine], "DIRECTOR DOWN")
	m.rule("BOARD LOST", [C.counter("dead_nine", 3)], [A.fail("THREE OF THE NINE ARE DEAD")])
	m.outro_and_win([sh(plaza, "DIRECTOR", "The Nine are unharmed. Officially, anyway. The attackers are dead. "
		"Officially, they were Church.", zoom=40)], [C.obj(o1)])
	return m


# 10: Krieg anzetteln – START ALS KLON (Rolle punk), Tarnung aufgeflogen vor dem Ziel = Niederlage (cover_blown +
#     objective NOT), Prediger töten, danach Jagd (spawn + alarm), Flucht
def ec10():
	m = new("ec10_start_a_war", 10, "START A WAR", "new_york", "NEW YORK · SECTOR 42", "OPERATION TWO WOLVES",
		"19:00 LOCAL")
	m.handmade(maps.ec10.data())   # handgebaute Karte: tools/campaign/maps/ec10.py
	m.agents(m.p("start"), KIT_STEALTH, yaw=90.0)
	m.disguise("punk")
	# 9C1A predigt vor der Bühne im Dreieck, die Gemeinde steht im Halbkreis zur 42nd Street hin
	pulpit = m.p("preacher")
	preacher = m.unit("priest", pulpit, team="neutral", uid="9C1A", breaks=False, yaw=180.0)
	import math
	flock = []
	for k in range(8):
		a = math.radians(-160 + k * 20)
		flock.append(m.unit("zealot" if k % 3 == 0 else "civilian", [round(pulpit[0] + math.cos(a) * 8, 2), 0.1,
			round(pulpit[2] + math.sin(a) * 8, 2)], "uzi" if k % 3 == 0 else "", team="neutral",
			yaw=math.degrees(a) + 180, breaks=False))
	# Jäger: Zeloten aus dem Zug an der Hochbahn-Haltestelle und von der Südostecke des Broadway
	hunters = m.squad_of("zealot", m.p("station", dx=-4, dz=8), 3, ["uzi", "flamer", "uzi"], spawn="script", alert=40)
	hunters += m.squad_of("zealot", m.p("hunters"), 3, ["minigun", "uzi", "flamer"], spawn="script", alert=40)
	z_ext = m.zone("EXTRACT", m.p("extract"), 8)
	# Sector 42 am Abend: Unguided am Basketballkäfig und am Schrottplatz, Pendler an der Hochbahn, Neugierige am Platz
	for dx, dz, y in ((-6, -4, 40.0), (5, 3, 220.0), (0, 8, 180.0)):
		m.unit("punk", m.p("court", dx=dx, dz=dz), team="neutral", yaw=y)
	m.unit("punk", m.p("junkyard", dx=4), team="neutral", yaw=270.0)
	m.unit("punk", m.p("junkyard", dx=-3, dz=5), team="neutral", yaw=90.0, breaks=False)
	m.unit("civilian", m.p("station", dx=-6, dz=6), team="civilian", yaw=90.0)
	m.unit("civilian", m.p("station", dx=4, dz=7), team="civilian", yaw=270.0)
	m.unit("civilian", m.p("triangle", dx=-20, dz=2), team="civilian", yaw=90.0)
	m.unit("civilian", m.p("triangle", dx=22, dz=3), team="civilian", yaw=270.0)
	m.world.update({"civilians": 0.8, "traffic": 0.2})

	brief(m, "DIRECTOR", "The Church and the Unguided have one thing in common: they both hate us. Tonight we fix that. "
		"Preacher 9C1A of the New Epoch holds an open-air sermon on the Sector 42 square. You will be wearing Red Hand "
		"faces – the clone fields are already running. Kill the preacher in front of his flock, let them see the Red Hand "
		"do it, and walk away. If your disguise slips before he is dead, the whole world sees EuroCorp, and you will "
		"wish the Church had found you first.")
	m.dossier(preacher, "PREACHER 9C1A", "Popular street preacher of the New Epoch. Unarmed. Beloved.")
	m.page("SECTOR 42", "Broadway cuts the grid on the diagonal and leaves a triangle between 42nd Street and the "
		"elevated line – that is where 9C1A preaches. Unguided turf: their headquarters sits two blocks south-west. "
		"Extraction waits in a backyard behind the El, through the gap in the 42nd Street row.")
	m.intro([sh(pulpit, "PREACHER 9C1A", "Brothers, sisters – EuroCorp put a voice in your heads and called it peace. "
		"The New Epoch gives you silence and calls it God!", zoom=34, yaw=200),
		sh(m.p("start"), "AGENT", "Red Hand faces. Funny. They feel lighter than mine.", zoom=20)])
	o1 = m.objective("KILL PREACHER 9C1A WHILE DISGUISED", C.dead(preacher))
	o2 = m.objective("ESCAPE TO EXTRACT", C.in_zone("any_agent", z_ext))
	m.rule("BLOWN", [C.cover_blown("any"), C.objective_not(o1)], [A.fail("THEY SAW EUROCORP – NOT THE RED HAND")])
	m.rule("HUNT", [C.obj(o1)], [A.spawn(units=hunters, flash=True), A.alarm(hunters + flock[::3])] +
		radio(m, "ANALYST", "Preacher down. The flock saw Red Hand faces. Get out before they see anything else."))
	m.outro_and_win([wide(m, "ANALYST", "Church temples in six cities are mobilising. Red Hand cells are arming. It has started."),
		wide(m, "DIRECTOR", "Two enemies busy killing each other are worth more than any weapon we could sell them.", yaw=160)],
		[C.obj(o2)])
	return m


# ======================================================================================================================
#  ACT III — DOUBT
# ======================================================================================================================

# 11: Der falsche Mann – Beweis IN der Wohnung ablegen (Zone auf Etage), Kameraschleife berühren, Countdown nach dem
#     Ablegen, Polizei-Bulli und Flugstreife rücken an (police_vehicle respond, gespawnt), Sirene
def ec11():
	m = new("ec11_the_wrong_man", 11, "THE WRONG MAN", "chicago", "CHICAGO · NEAR NORTH", "OPERATION CLEAN HANDS",
		"02:45 LOCAL")
	m.handmade(maps.ec11.data())   # handgebaute Karte: tools/campaign/maps/ec11.py
	m.agents(m.p("start"), KIT_STEALTH, yaw=90.0)
	spike = m.item("briefcase", m.p("case"))
	# Mercer wohnt im zweiten Stock des Eckhauses an der Elm Street; die Kamera hängt neben der Haustür
	mercer = m.unit("civilian", m.inside("flat", -3, 2, 2), team="neutral", uid="DA4C", access=m.access("flat"), behavior="wander")
	cam = m.obj(ASSET_CONSOLE, m.door("flat", 4, along=8))
	z_flat = m.zone("MERCER'S APARTMENT", m.inside("flat", 4, -1, 2), 4)
	z_ext = m.zone("EXTRACT", m.p("extract"), 8)
	# die Razzia kommt über den Lake Shore Drive, die Flugstreife vom Fluss
	van = m.police_car(m.p("van"), "van", 6, behavior="respond", team="hostile", spawn="script")
	fly = m.police_car(m.p("flyer"), "flyer", 2, behavior="respond", team="hostile", spawn="script")
	# Nachtleben um 02:45: ein Paar auf der Bank am Washington Square, Penner am Wasserturm, Türsteher in River North
	m.unit("civilian", m.p("square", dx=-12, dz=-8), team="civilian", yaw=0.0, breaks=False)
	m.unit("civilian", m.p("square", dx=-10, dz=-8), team="civilian", yaw=0.0, breaks=False)
	m.unit("punk", m.p("tower", dx=-6, dz=14), team="neutral", yaw=180.0, breaks=False)
	m.unit("civilian", m.p("square", dx=-30, dz=76), team="civilian", yaw=180.0)
	m.unit("civilian", m.p("square", dx=-20, dz=76), team="civilian", yaw=180.0)
	m.unit("civilian", m.p("bridge", dx=-10, dz=-2), team="civilian", yaw=90.0)
	m.world.update({"civilians": 0.4, "traffic": 0.4})

	brief(m, "DIRECTOR", "Someone inside EuroCorp is feeding the Church. Internal Security cannot find the leak, and the "
		"Nine want a name by morning. Daniel Mercer is a name. Mid-level security officer, no family, three complaints on "
		"file. Tonight he becomes our mole. Carry the briefcase with the forged transfers into his apartment on the second "
		"floor and leave it there. Wipe the building's camera loop at the console outside. The police raid is already "
		"scheduled – three minutes after the case is in place. He will deny it. Guilty men always do.")
	m.dossier(mercer, "DANIEL MERCER", "EuroCorp security officer. Eleven years of service. Innocent – but that is not the point.")
	m.page("NEAR NORTH", "Gold Coast townhouses on Elm Street, the old water tower on Chicago Avenue, the lake behind Lake "
		"Shore Drive. Mercer lives in the five-storey corner house on Elm. The raid will come down Lake Shore Drive – leave "
		"across the Michigan Avenue bridge to the south bank.")
	m.intro([sh(m.door("flat", 2), "ANALYST", "Mercer is home and awake. Second floor, east windows.", zoom=40)])
	o1 = m.objective("PLANT THE BRIEFCASE IN MERCER'S APARTMENT", C.delivered(spike, z_flat))
	m.objective("WIPE THE CAMERA LOOP", C.touched(cam))
	o3 = m.objective("GET OUT BEFORE THE RAID", C.in_zone("any_agent", z_ext))
	m.rule("RAID CLOCK", [C.obj(o1)], [A.timer("raid", 180, "RAID IN")] + radio(m, "ANALYST",
		"Case in place. Raid in three minutes. Do not be here."))
	m.rule("RAID", [C.timer("raid")], [A.spawn(units=[van, fly], flash=False), A.sound(SFX_SIREN),
		A.timer("escape", 30, "POLICE ON SITE")])
	m.rule("CAUGHT", [C.timer("escape"), C.objective_not(o3)], [A.fail("THE RAID FOUND YOU INSTEAD OF HIM")])
	m.rule("MERCER DEAD", [C.dead(mercer)], [A.fail("MERCER IS DEAD – A DEAD MOLE CANNOT CONFESS")])
	m.outro_and_win([
		sh(m.door("flat", 3), "DANIEL MERCER", "I've served EuroCorp for eleven years! Check the logs – check anything!", zoom=24),
		sh(m.door("flat", 3), "DIRECTOR", "We did. The logs say what we told them to say.", zoom=60, yaw=180),
		sh(z_pos(m, z_ext), "AGENT", "He didn't do it.", zoom=18),
		sh(z_pos(m, z_ext), "DIRECTOR", "Nobody asked you, Agent.", zoom=40),
	], [C.obj(o3)])
	return m


# 12: Der Maulwurf – drei Kuriere aufsuchen (in_zone + Zähler), Maulwurf erscheint, nimmt per NPC-Befehl den Koffer
#     (pick_up) und flieht (go + leave), FINISHED ORDERS = Niederlage, Ziel: überzeugt ODER tot
def ec12():
	m = new("ec12_the_mole", 12, "THE MOLE", "tokyo", "TOKYO · SHINJUKU MARKET", "OPERATION PAPER LANTERN",
		"20:30 LOCAL")
	m.handmade(maps.ec12.data())   # handgebaute Karte: tools/campaign/maps/ec12.py
	m.agents(m.p("start"), KIT_EXTRACT, yaw=0.0)
	# Die drei Kuriere: an einer Garküche in der Omoide Yokocho, an der Ichibangai unter dem Leuchtbogen, in der Marktgasse
	cpos = [("c1", "3A11", 270.0), ("c2", "3A12", 90.0), ("c3", "3A13", 90.0)]
	couriers = [m.unit("civilian", m.p(p), team="neutral", uid=u, yaw=y, breaks=False) for p, u, y in cpos]
	zones = [m.zone("COURIER " + u, m.p(p), 5) for p, u, y in cpos]
	# Der Koffer des Maulwurfs liegt in der mittleren Gasse der Golden Gai; er flieht damit zum Seibu-Shinjuku-Bahnhof
	stash = m.item("secure_case", m.p("stash"))
	mole = m.unit("civilian", m.p("mole"), "uzi", team="neutral", uid="7E05", spawn="script", breaks=False,
		orders=O.plan([O.pick_up(stash, run=True), O.go(pos=m.door("seibu"), run=True), O.leave()], then="leave",
			name="GRAB THE FILES AND RUN"))
	# Zwei Agenten der Konkurrenz halten ihm den Bahnhof frei
	m.squad_of("rival_agent", m.p("rivals"), 2, ["uzi", "minigun"], alert=30)
	# Abend in Shinjuku: Hostessen unter dem Kabukicho-Tor, Bar-Gäste am Eingang der Golden Gai, ein Paar am Schrein
	m.unit("hostess", m.p("kinoplatz", dx=7, dz=40), team="civilian", yaw=90.0, breaks=False)
	m.unit("hostess", m.p("kinoplatz", dx=-7.5, dz=36), team="civilian", yaw=270.0, breaks=False)
	m.unit("civilian", m.p("golden_gai", dx=-29, dz=30), team="civilian", yaw=270.0, breaks=False)
	m.unit("civilian", m.p("golden_gai", dx=-29, dz=33), team="civilian", yaw=270.0, breaks=False)
	m.unit("civilian", m.p("shrine", dx=-4, dz=12), team="civilian", yaw=0.0, breaks=False)
	m.unit("civilian", m.p("shrine", dx=-2, dz=12), team="civilian", yaw=0.0, breaks=False)
	m.world.update({"civilians": 1.0, "traffic": 0.5})

	brief(m, "DIRECTOR", "Mercer's arrest did not stop the leak. Data is still flowing to the Church – so the mole is "
		"real, and still inside. Analysis traced three couriers in the Shinjuku market who carried packets this week: "
		"3A11, 3A12 and 3A13. Get close enough to each of them for the scanner to read their implant logs. The logs will "
		"point to the mole. When they do, the mole will run. Bring him in alive if you can. If you cannot, bring him in.")
	for u in couriers:
		m.dossier(u, "COURIER " + u, "Carried encrypted packets through the market this week. Unaware of what they carried.")
	m.page("SHINJUKU", "Omoide Yokocho runs along the tracks, Kabukicho lies north of Yasukuni-dori, the Golden Gai bars east "
		"of it, the market south of it. Seibu-Shinjuku station on Hanamichi-dori is the nearest way out of the district.")
	m.intro([sh(m.p("kinoplatz"), "ANALYST", "Three couriers, three logs. Walk close – the scanner needs five metres.",
		zoom=70, yaw=200)])
	o1 = m.objective("SCAN THE THREE COURIERS", C.counter("scanned", 3))
	o2 = m.objective("STOP THE MOLE – ALIVE OR DEAD", C.persuaded(mole), C.dead(mole), mode="any")
	scan_lines = ["Courier one: packets routed through the medical ethics office.",
		"Courier two: the ethics office forwards to a EuroCorp analyst workstation.",
		"Courier three: the workstation belongs to ID 7E05 – and he has just seen us coming. He is running for his files!"]
	for i, z in enumerate(zones):
		m.rule("SCAN %d" % (i + 1), [C.in_zone("any_agent", z)], [A.counter("scanned")] + radio(m, "ANALYST", scan_lines[i]))
	m.rule("MOLE RUNS", [C.obj(o1)], [A.spawn(units=[mole]), A.orders(mole)])
	m.rule("MOLE ESCAPED", [C.orders_done(mole)], [A.fail("THE MOLE ESCAPED WITH THE FILES")])
	m.rule("MOLE TALKS", [C.persuaded(mole)], [A.orders_stop(mole)] + radio(m, "MOLE 7E05", "Doctor Vale knew you would come. She said the "
		"truth would survive me. Mercer was innocent, you know. You put an innocent man in a cell."))
	m.outro_and_win([
		wide(m, "DIRECTOR", "Miriam Vale. Of course. Grief makes people honest – it is a terrible condition."),
		wide(m, "AGENT", "Mercer is still in a cell.", yaw=120),
		wide(m, "DIRECTOR", "And he will stay there. Admitting a mistake is more expensive than making one.", yaw=200),
	], [C.obj(o2)])
	return m


# 13: Blackout – moralische Wahl: eines von zwei Umspannwerken zerstören (Ziel mit ODER), Merker je Wahl, Countdown,
#     beschädigt ab 50 % (damaged percent) -> Warnung, Milizspinnen als Wächter
def ec13():
	m = new("ec13_blackout", 13, "BLACKOUT", "seoul", "SEOUL · HANBIT GRID", "OPERATION DARK MERCY", "04:00 LOCAL")
	m.handmade(maps.ec13.data())   # handgebaute Karte: tools/campaign/maps/ec13.py
	# Die beiden Umspannwerke hinter ihren Zäunen: NORD neben dem Krankenhaus, SÜD im Relaisviertel
	north = m.obj(ASSET_SERVER, m.p("north"))
	south = m.obj(ASSET_SERVER, m.p("south"))
	m.agents(m.p("start"), KIT_ASSAULT, yaw=0.0)
	m.squad_of("soldier", m.p("guard_n"), 3, ["uzi", "minigun"])
	m.squad_of("soldier", m.p("guard_s"), 3, ["uzi", "flamer"])
	# Milizspinnen: im Norden auf der Ringstraße um den Krankenhaushügel, im Süden auf der Gasse am Relaisviertel
	m.spider(m.p("north", dx=33, dz=10), route=[m.p("north", dx=33, dz=10), m.p("north", dx=33, dz=50)])
	m.spider(m.p("south", dx=24, dz=-30), route=[m.p("south", dx=24, dz=-30), m.p("south", dx=24, dz=30)])
	# Nachtschicht: zwei Ärzte rauchen vor dem Krankenhaus, ein Wachmann am Relaishof
	m.unit("doctor", m.p("hospital", dx=-4, dz=2), team="civilian", yaw=180.0, breaks=False)
	m.unit("doctor", m.p("hospital", dx=-2, dz=3), team="civilian", yaw=270.0, breaks=False)
	m.unit("civilian", m.p("relays", dx=0, dz=-14), team="civilian", yaw=0.0, breaks=False)
	m.world.update({"civilians": 0.4, "traffic": 0.3})

	brief(m, "DIRECTOR", "Harbinger is in the power grid of Seoul. It jumps from substation to substation and takes "
		"UTOPIA with it. In six minutes it reaches the core. Engineering says one of two substations must die to stop it. "
		"Substation North feeds Hanbit General Hospital – four hundred patients on life support. Substation South feeds "
		"the UTOPIA relay district – a hundred thousand people would lose their guidance. EuroCorp's position is clear: "
		"guidance is life. But you are the one standing there. Destroy one. The grid will forgive you. People may not.")
	m.page("THE CHOICE", "NORTH: the hospital goes dark. SOUTH: a hundred thousand implants go silent. Harbinger stops either way.")
	m.page("HANBIT GRID", "You start at the Cheonggyecheon, between both. North: the substation behind the fence next to Hanbit "
		"General on its hill. South: the substation beside the relay courtyard of the apartment blocks.")
	m.marker("SUBSTATION NORTH – HOSPITAL", m.p("north"), "red")
	m.marker("SUBSTATION SOUTH – RELAYS", m.p("south"), "red")
	m.intro([wide(m, "ANALYST", "Harbinger's front is moving east to west. Six minutes. Choose quickly."),
		sh(m.p("north"), "ANALYST", "Infected militia walkers on both substations.", zoom=50)])
	m.rule("CLOCK", [C.start()], [A.timer("core", 360, "HARBINGER REACHES THE CORE IN")])
	o1 = m.objective("DESTROY ONE SUBSTATION – NORTH OR SOUTH", C.destroyed(north), C.destroyed(south), mode="any")
	m.rule("TOO LATE", [C.timer("core"), C.objective_not(o1)], [A.fail("HARBINGER REACHED THE CORE")])
	m.rule("HALF", [C.damaged(north, 50), C.damaged(south, 50)], radio(m, "ANALYST", "Substation failing. "
		"One more push and there is no going back."), mode="any")
	m.rule("CHOSE NORTH", [C.destroyed(north)], [A.flag("chose_hospital"), A.timer("core", 0, op="stop")] +
		radio(m, "ANALYST", "North is down. The hospital is on batteries. The batteries will not last."))
	m.rule("CHOSE SOUTH", [C.destroyed(south)], [A.flag("chose_relays"), A.timer("core", 0, op="stop")] +
		radio(m, "DIRECTOR", "You chose the sick over the guided. Noted. In your file."))
	m.outro_and_win([wide(m, "ANALYST", "Harbinger stalled at the cut. The core is safe."),
		wide(m, "DIRECTOR", "Every system needs someone who chooses whom it fails. Tonight that was you. Get used to it.", yaw=150)],
		[C.obj(o1)])
	return m


# 14: C3 Reykjavík – Start als TECHNIKER getarnt, zwei Terminals berühren, Kern im KELLER, schlafende Regel wird scharf
#     (rule enabled false + ACT_RULE), Schott fährt auf (move_object), Abliefern
def ec14():
	m = new("ec14_c3", 14, "C3", "reykjavik", "REYKJAVÍK · COGNITIVE CONTROL CORE", "OPERATION COLD ARCHIVE",
		"16:10 LOCAL")
	m.handmade(maps.ec14.data())   # handgebaute Karte: tools/campaign/maps/ec14.py (gemeinsam mit ch14)
	m.agents(m.p("start"), KIT_STEALTH, yaw=90.0)
	m.disguise("technician")
	t_a = m.obj(ASSET_CONSOLE, m.door("c3", 4, along=-10))
	t_b = m.obj(ASSET_CONSOLE, m.door("c3", 4, along=10))
	door = m.obj(ASSET_WALL, m.door("c3", 9), indestructible=True)
	core = m.item("data_core", m.inside("c3", 0, 0, -1))
	m.squad_of("zealot", m.inside("c3", 0, 3, 0), 3, ["uzi", "flamer"], access=m.access("c3"))
	m.squad_of("zealot", m.inside("c3", 0, -3, 1), 2, ["uzi", "minigun"], access=m.access("c3"))
	sec = m.squad_of("police", m.p("security"), 4, ["minigun", "uzi"], spawn="script", alert=40)
	z_ext = m.zone("EXTRACT", m.p("extract"), 8)
	# Abend am Stadtrand: zwei Fischer vor der Fabrik am Hafen, ein Wachmann am C3-Tor
	m.unit("civilian", m.p("town", dx=48, dz=-140), team="civilian", yaw=0.0, breaks=False)
	m.unit("civilian", m.p("town", dx=50, dz=-139), team="civilian", yaw=270.0, breaks=False)
	m.unit("police", m.p("gate", dx=-8, dz=2), "uzi", team="neutral", yaw=180.0, breaks=False)
	m.world.update({"civilians": 0.1, "traffic": 0.1})

	brief(m, "DIRECTOR", "C3 – the Cognitive Control Core – sits outside Reykjavík, under the ice. It is where UTOPIA was "
		"born, and the Church has learned its name. Their raiders are already inside. The Nine want the C3 archive erased "
		"before anyone reads it. You go in as maintenance technicians. Wipe the two archive terminals at the entrance – "
		"the blast door will open. Then take the master core from the basement. The only copy will be ours. "
		"If anyone asks what you are doing, you are EuroCorp. That should end the conversation.")
	m.page("C3", "Cognitive Control Core. Founded 95 years ago. Every UTOPIA protocol was compiled here first.")
	m.intro([wide(m, "ANALYST", "Snow, minus nineteen. C3's lights are on but nobody from EuroCorp answers."),
		sh(m.door("c3", 4), "ANALYST", "Two terminals, one blast door. The core is below ground.", zoom=36)])
	lock = m.rule("LOCKDOWN", [C.taken(core)], [A.spawn(units=sec, flash=True), A.sound(SFX_SIREN)] + [A.move(u, z_ext) for u in sec] +
		radio(m, "ANALYST", "C3 lockdown! Automated security is treating you as intruders – it does not know whose you are."),
		enabled=False)
	m.objective("WIPE ARCHIVE TERMINAL ALPHA", C.touched(t_a))
	o2 = m.objective("WIPE ARCHIVE TERMINAL BETA", C.touched(t_b))
	m.objective("TAKE THE MASTER CORE FROM THE BASEMENT", C.taken(core))
	o4 = m.objective("BRING THE CORE TO EXTRACT", C.delivered(core, z_ext))
	m.rule("DOOR", [C.obj(o2)], [A.move_object(door, (0, -4.5, 0), seconds=3), A.rule(lock)] +
		radio(m, "ANALYST", "Blast door open. The lockdown system just woke up as well."))
	m.rule("READ", [C.taken(core)], [A.wait(4)] + radio(m, "AGENT", "Analyst... these files. Harbinger build logs. "
		"Project lead: C3. Signed off by the Nine.") + [A.wait(4)] +
		radio(m, "ANALYST", "I didn't see that. Neither did you. Bring the core home."))
	m.outro_and_win([sh(z_pos(m, z_ext), "DIRECTOR", "The archive is gone. Whatever you think you read, Agent, it was "
		"corrupted. That is an order, and a diagnosis.", zoom=30)], [C.obj(o4)])
	return m


# 15: Der letzte Zeuge – Schutz eines 91-Jährigen: Lebensanteil (health) -> Heilung der Agenten + Funk, Wellen,
#     dann Eskorte zum Transport
def ec15():
	m = new("ec15_the_last_witness", 15, "THE LAST WITNESS", "toronto", "TORONTO · LAKESHORE CARE HOME",
		"OPERATION OLD GLASS", "23:55 LOCAL")
	m.handmade(maps.ec15.data())   # handgebaute Karte: tools/campaign/maps/ec15.py (gemeinsam mit ch15)
	m.agents(m.door("home", 5), KIT_DEFEND)
	weiss = m.unit("doctor", m.inside("home", 0, 3, 0), team="neutral", access=m.access("home"), uid="0A17", breaks=False, health=0.6)
	z_home = m.zone("CARE HOME", m.door("home", 3), 10)
	z_ext = m.zone("TRANSPORT", m.p("transport"), 8)
	w1 = m.squad_of("zealot", m.p("nw"), 4, ["uzi", "flamer"], spawn="script", alert=40)
	w2 = m.squad_of("zealot", m.p("ne"), 4, ["uzi", "minigun", "launcher"], spawn="script", alert=40)
	w3 = m.squad_of("rival_agent", m.p("sw"), 3, ["uzi", "long_range_rifle"], spawn="script", alert=45)
	m.world.update({"civilians": 0.4, "traffic": 0.4})

	brief(m, "DIRECTOR", "Doctor Anton Weiss is ninety-one years old. He helped write the Codex – the founding protocol "
		"that sits on our lunar station and decides who may command UTOPIA. Every other author is dead. The Church found "
		"him in a care home in Toronto and they are coming for him tonight. He is the last man alive who can open the "
		"Codex. Protect him until the streets are clear, then bring him to the transport. If they get him... no. "
		"They will not get him.")
	m.page("THE CODEX", "A founding protocol written 95 years ago. Stored on Lunar Station Tycho. "
		"It decides who holds the master keys of every neural network on Earth.")
	m.dossier(weiss, "DR. ANTON WEISS", "Co-author of the Codex. 91. Frail. The last living founder.")
	m.intro([sh(m.door("home", 2), "DR. ANTON WEISS", "So EuroCorp sends children with guns to save an old man. Do you even "
		"know what the Codex is? It is a question. We wrote it so nobody would ever have to answer it.", zoom=18, follow=weiss)])
	waves(m, [(20, w1), (80, w2), (140, w3)], z_home)
	o1 = m.objective("PROTECT WEISS UNTIL THE ATTACK IS BROKEN", C.time(150), C.all_dead())
	o2 = m.objective("ESCORT WEISS TO THE TRANSPORT", C.in_zone(weiss, z_ext))
	m.rule("WEISS WOUNDED", [C.health(weiss, 35)], [A.heal(40)] + radio(m, "ANALYST", "His heart is failing. "
		"Medics are sending you stimulants – keep yourselves standing, he cannot take much more."))
	m.rule("WEISS DEAD", [C.dead(weiss)], [A.fail("DR. ANTON WEISS IS DEAD – THE CODEX IS LOST")])
	m.outro_and_win([sh(z_pos(m, z_ext), "DR. ANTON WEISS", "You saved my life. That does not mean I will open your door.", zoom=20),
		sh(z_pos(m, z_ext), "DIRECTOR", "He will. Everyone does, eventually.", zoom=50)], [C.obj(o2)])
	return m


# 16: Das Heilmittel – Probenkoffer (metal_case), drei Synthesetanks zerstören, Kettenexplosion (destroy-Aktion),
#     abliefern
def ec16():
	m = new("ec16_the_cure", 16, "THE CURE", "mumbai", "MUMBAI · DHARAVI CLINIC", "OPERATION SECOND VOICE",
		"03:30 LOCAL")
	m.handmade(maps.ec16.data())   # handgebaute Karte: tools/campaign/maps/ec16.py (gemeinsam mit ch16)
	yard = m.p("yard_clinic")
	tanks = [m.obj(ASSET_TANK, [yard[0] + dx, 0, yard[2] + dz]) for dx, dz in ((-8, -6), (8, -6), (0, 8))]
	m.agents(m.p("sw"), KIT_ASSAULT, yaw=90.0)
	case = m.item("metal_case", m.inside("clinic", 0, 0, 1))
	m.squad_of("zealot", m.inside("clinic", 0, 2, 0), 3, ["uzi", "flamer"], access=m.access("clinic"))
	m.unit("priest", m.inside("clinic", -4, 0, 1), "uzi", access=m.access("clinic"))
	m.squad_of("zealot", [yard[0], 0.1, yard[2]], 4, ["uzi", "minigun"])
	z_ext = m.zone("EXTRACT", m.p("nw"), 8)
	# Nacht in Dharavi: Gläubige vor der Klinik, ein Händler an der 60 Feet Road
	m.unit("civilian", m.p("yard_clinic", dx=-20, dz=40), team="civilian", yaw=90.0, breaks=False)
	m.unit("civilian", m.p("yard_clinic", dx=-20, dz=42), team="civilian", yaw=90.0, breaks=False)
	m.unit("priest", m.p("market", dx=6, dz=26), team="neutral", yaw=180.0, breaks=False)
	m.world.update({"civilians": 0.9, "traffic": 0.2})

	brief(m, "DIRECTOR", "We are no longer the only ones studying Harbinger. The Church has synthesised a cure in a "
		"clinic in Dharavi – reconnecting the Awakened, they claim, to 'God's frequency'. If they can reconnect people, "
		"they can own them. Steal the sample case from the clinic's first floor. Destroy the three synthesis tanks in the "
		"yard behind it. A cure belongs to whoever sells it.")
	m.intro([sh(yard, "ANALYST", "Three synthesis tanks. Pressurised. Do not stand next to them when they go.", zoom=40)])
	m.objective("TAKE THE CURE SAMPLES", C.taken(case))
	o2 = m.objective("DESTROY THE SYNTHESIS TANKS", *[C.destroyed(t) for t in tanks])
	o3 = m.objective("BRING THE SAMPLES TO EXTRACT", C.delivered(case, z_ext))
	m.rule("CHAIN", [C.destroyed(tanks[0]), C.destroyed(tanks[1]), C.destroyed(tanks[2])],
		[A.wait(1.5), A.destroy(tanks), A.shake(1.0, 1.2)], mode="any")
	m.rule("SAMPLES", [C.taken(case)], radio(m, "ANALYST", "Sample analysis... this is not a cure. It is a patch. "
		"It writes a new voice over the old silence.") + [A.wait(3)] + radio(m, "AGENT", "Like UTOPIA does.") +
		[A.wait(2)] + radio(m, "ANALYST", "I will log that as interference."))
	m.outro_and_win([sh(z_pos(m, z_ext), "DIRECTOR", "Good. Now only one voice gets to fill the silence. Ours.", zoom=30)],
		[C.obj(o3)])
	return m


# 17: Subject 117 – Suche in der Menge (viele Personen mit Hex-IDs), überzeugen, Jäger erscheinen, Schutz bis Extract
def ec17():
	m = new("ec17_subject_117", 17, "SUBJECT 117", "hong_kong", "HONG KONG · TEMPLE STREET NIGHT MARKET",
		"OPERATION QUIET KEY", "00:20 LOCAL")
	m.handmade(maps.ec17.data())   # handgebaute Karte: tools/campaign/maps/ec17.py (gemeinsam mit ch17)
	m.agents(m.p("sw"), KIT_EXTRACT, yaw=0.0)
	market = [m.p("market_n"), m.p("market_s")]
	rng = m.rng
	for k in range(18):
		c = market[k % 2]
		# auf der Temple Street (Fußgängermarkt, 8 m Fahrbahn + Gehwege): quer schmal, längs weit
		m.unit("civilian", [round(c[0] + rng.uniform(-6, 6), 2), 0.1, round(c[2] + rng.uniform(-22, 22), 2)],
			team="civilian" if k % 4 else "neutral", behavior="wander")
	# Durchspieltest 28.10.: Bekehrte laufen mitten durchs Feuer – mit 1-fachen Lebenspunkten starb 0117 auf dem Weg.
	# Zähere Schutzperson + Warnfunk bei halber Kraft (wie Weiss in ec15)
	s117 = m.unit("civilian", [market[1][0] + 4, 0.1, market[1][2] - 12], team="neutral", uid="0117", behavior="wander", breaks=False,
		health=2.5)
	hunters = m.squad_of("zealot", m.p("ne"), 5, ["uzi", "flamer", "minigun"], spawn="script", alert=45)
	hunters2 = m.squad_of("zealot", m.p("nw"), 4, ["uzi", "launcher"], spawn="script", alert=45)
	z_ext = m.zone("EXTRACT", [30.0, 0.1, 129.0], 8)   # Waterloo Road, südlich des Markts
	# Die Jäger laufen zum MARKT (wie der Funk sagt), nicht zum Abholpunkt – sonst wartet dort ein Hinterhalt auf sie
	z_mkt = m.zone("MARKET", [market[1][0], 0.1, market[1][2]], 10)
	m.world.update({"civilians": 1.0, "traffic": 0.3})

	brief(m, "DIRECTOR", "The cure has a source. Both cures do. Every sample traces back to one person: Subject 117 of the "
		"C3 trials, the only human brain that ever rejected both UTOPIA and Harbinger. She escaped the programme years ago "
		"and lives under an ID nobody bothered to check: zero-one-one-seven. She is somewhere in the Temple Street night "
		"market. So is the Church. Find her, persuade her, and keep her breathing until extraction. She is not a person "
		"any more, Agent. She is a key.")
	m.dossier(s117, "SUBJECT 117 – ID 0117", "Only known subject immune to UTOPIA and Harbinger. Unarmed. Will run from violence.")
	m.intro([wide(m, "ANALYST", "Two thousand implants in that market. One of them is silent. Find the silence."),
		sh(market[1], "SUBJECT 117", "Everyone wants what's in my head. Nobody ever asked me what I want.", zoom=30)])
	o1 = m.objective("FIND AND PERSUADE ID 0117", C.persuaded(s117))
	o2 = m.objective("PROTECT HER UNTIL EXTRACTION", C.in_zone(s117, z_ext))
	m.rule("HUNT", [C.obj(o1)], [A.spawn(units=hunters, flash=True)] + [A.move(u, z_mkt) for u in hunters] +
		radio(m, "ANALYST", "Church hunters converging on the market. They want her as much as we do."))
	m.rule("HUNT 2", [C.obj(o1), C.time(60)], [A.spawn(units=hunters2, flash=True)] + [A.move(u, z_mkt) for u in hunters2])
	m.rule("SHE IS HIT", [C.health(s117, 50)], [A.heal(40)] + radio(m, "ANALYST", "She is hit! Medics are pushing "
		"stimulants to your implants – get between her and the guns."))
	m.rule("SHE DIED", [C.dead(s117)], [A.fail("SUBJECT 117 IS DEAD – THE KEY IS BROKEN")])
	m.outro_and_win([
		sh(z_pos(m, z_ext), "SUBJECT 117", "You could let me go. Right here. Nobody would know.", zoom=18),
		sh(z_pos(m, z_ext), "AGENT", "...I would know.", zoom=22, yaw=200),
		sh(z_pos(m, z_ext), "DIRECTOR", "Load her up.", zoom=50),
	], [C.obj(o2)])
	return m


# 18: Gefangenenaustausch – Gefangenen begleiten, er geht ab (remove), Weiss erscheint, überzeugen, Hinterhalt durch
#     einen „gesteuerten“ Passanten (kill-Aktion), Flucht
def ec18():
	m = new("ec18_the_prisoner_exchange", 18, "THE PRISONER EXCHANGE", "cairo", "CAIRO · QASR AL-NIL PLAZA",
		"OPERATION FAIR TRADE", "06:00 LOCAL")
	m.handmade(maps.ec18.data())   # handgebaute Karte: tools/campaign/maps/ec18.py (gemeinsam mit ch18)
	plaza = m.p("plaza")
	m.agents(m.p("sw"), [["minigun", "medikit"], ["pulse_laser", "medikit"], ["long_range_rifle", "uzi"], ["persuadertron_2", "uzi", "medikit"]], yaw=180.0)   # Diakon = Priester: nur Persuadertron 2
	# Schutzpersonen zäher (Durchspieltest 28.10.: unterwegs erschossen)
	deacon = m.unit("priest", m.p("sw", dx=3, dz=-6), team="neutral", uid="6B2F", breaks=False, health=2.5)
	weiss = m.unit("doctor", [plaza[0] + 8, 0.1, plaza[2] - 4], team="neutral", uid="0A17", spawn="script", breaks=False, health=2.5)
	escort = m.squad_of("zealot", [plaza[0] + 10, 0.1, plaza[2] - 6], 3, "uzi", team="neutral", spawn="script")
	bystander = m.unit("civilian", [plaza[0] - 6, 0.1, plaza[2] + 6], "uzi", team="neutral", uid="B5A1", breaks=False)
	amb = m.squad_of("zealot", m.p("ne"), 4, ["uzi", "minigun", "flamer"], spawn="script", alert=45)
	amb2 = m.squad_of("punk", m.p("se"), 4, ["uzi", "launcher"], spawn="script", alert=45)
	z_ex = m.zone("EXCHANGE POINT", plaza, 7)
	z_ext = m.zone("EXTRACT", m.p("nw"), 8)
	m.world.update({"civilians": 0.6, "traffic": 0.0})

	brief(m, "DIRECTOR", "The Church has Doctor Weiss. Yes – while you were busy with Subject 117, they took him from our "
		"clinic. They offer an exchange: Weiss for Deacon 6B2F, the High Priest's own nephew, whom we have been keeping. "
		"Walk the deacon to the exchange point on the plaza – he will follow you if you ask nicely. When the deacon is on "
		"the plaza, they release Weiss. Persuade Weiss to come with you and walk him out. Expect the Church to cheat. "
		"We certainly would.")
	m.dossier(deacon, "DEACON 6B2F", "Nephew of the High Priest. Our prisoner for 31 days.")
	m.intro([sh(plaza, "ANALYST", "Plaza is quiet. Too quiet. Their snipers are up – ours too.", zoom=40)])
	o1 = m.objective("BRING DEACON 6B2F TO THE EXCHANGE POINT", C.in_zone(deacon, z_ex))
	o2 = m.objective("TAKE DR. WEISS", C.persuaded(weiss))
	o3 = m.objective("GET WEISS TO EXTRACT", C.in_zone(weiss, z_ext))
	m.rule("EXCHANGE", [C.obj(o1)], [A.spawn(units=[weiss] + escort), A.wait(3), A.remove(units=[deacon] + escort, flash=True)] +
		radio(m, "DEACON 6B2F", "Tell your Director that God keeps better records than EuroCorp."))
	m.rule("FIRST SHOT", [C.obj(o2)], [A.wait(3), A.kill([bystander]), A.spawn(units=amb + amb2, flash=True)] +
		[A.move(u, z_ext) for u in amb + amb2] +
		radio(m, "ANALYST", "Shots fired! Not ours! The first shot came from a bystander – UTOPIA-guided. His implant "
			"received a command from an automated threat model. Nobody signed it."))
	m.rule("WEISS DEAD", [C.dead(weiss)], [A.fail("DR. WEISS IS DEAD")])
	m.outro_and_win([sh(z_pos(m, z_ext), "DR. ANTON WEISS", "Your machine fired that shot, young man. Nobody pulled the "
		"trigger. That is what we built. That is what the Codex was meant to stop.", zoom=20)], [C.obj(o3)])
	return m


# 19: Der Codex – Kathedrale mit Kirchenzentrale: Radar zerstören (hq_down radar_destroyed), Siegel (secure_case)
#     aus dem Gewölbe, Abliefern am Startplatz, Feindfunk des Hohepriesters
def ec19():
	m = new("ec19_the_codex", 19, "THE CODEX", "moscow", "MOSCOW · CATHEDRAL OF THE NEW EPOCH",
		"OPERATION LAST KEY", "03:00 LOCAL")
	m.handmade(maps.ec19.data())   # handgebaute Karte: tools/campaign/maps/ec19.py
	m.agents(m.p("start"), KIT_ASSAULT, yaw=90.0)
	seal = m.item("secure_case", m.inside("cathedral", 0, 0, -1))
	m.squad_of("zealot", m.inside("cathedral", 0, 2, 0), 4, ["uzi", "flamer", "minigun"], access=m.access("cathedral"))
	m.squad_of("priest", m.inside("cathedral", 0, -2, 1), 2, "uzi", access=m.access("cathedral"))
	m.squad_of("zealot", m.inside("cathedral", 3, 0, -1), 2, ["minigun", "uzi"], access=m.access("cathedral"))
	m.squad_of("zealot", m.door("cathedral", 5), 4, ["uzi", "launcher"])
	z_vault = m.zone("CATHEDRAL DOORS", m.door("cathedral", 3), 9)
	z_pad = m.zone("LAUNCH PAD", m.p("pad"), 9)
	m.obj(ASSET_SHUTTLE, m.p("shuttle"), yaw=90)
	m.world.update({"civilians": 0.3, "traffic": 0.2})

	brief(m, "DIRECTOR", "Weiss has given us the last thing we needed: the Codex key is not code. It is a physical seal, "
		"kept by the Church in the vault beneath their Moscow cathedral since the founding. Take it. The cathedral runs "
		"its own radar – destroy it, and the Church cannot call for help. With Renn's codes, Weiss's knowledge and "
		"Subject 117's mind, the seal opens the Codex – and the Codex opens humanity. This is the last time you will need "
		"to break into a church. After tonight, they will be ours too.")
	m.intro([wide(m, "ANALYST", "Cathedral radar is live on the roof. The vault is one floor below the nave."),
		sh(m.door("cathedral", 4), "HIGH PRIEST", "EuroCorp. You come into a house of God for a key you do not "
			"understand. The Codex is not a throne. It is a judgement – and it will judge you.", zoom=50)])
	m.objective("BREACH THE CATHEDRAL", C.in_zone("any_agent", z_vault))
	m.objective("DESTROY THE CATHEDRAL RADAR", C.hq_down("church", "radar_destroyed"))
	m.objective("TAKE THE CODEX SEAL FROM THE VAULT", C.taken(seal))
	o4 = m.objective("BRING THE SEAL TO THE LAUNCH PAD", C.delivered(seal, z_pad))
	m.rule("SEAL", [C.taken(seal)], radio(m, "ANALYST", "Seal secured. It is warm. It should not be warm."))
	m.outro_and_win([sh(z_pos(m, z_pad), "DIRECTOR", "The shuttle is fuelled. Next stop: the Moon.", zoom=34)], [C.obj(o4)])
	return m


# 20: Orbital – Mond: kein Stadtleben, Geschütztürme zerstören, Mondspinnen, alle Feinde, ALLE Agenten in die
#     Kammer (in_zone all_agents), Musik, großes Finale mit Codex-Stimme
def ec20():
	m = new("ec20_orbital", 20, "ORBITAL", "", "THE MOON · LUNAR STATION TYCHO", "OPERATION LAST LINE", "STATION TIME 00:00")
	m.handmade(maps.ec20.data())   # handgebaute Karte: tools/campaign/maps/ec20.py (Mond, gemeinsam mit ch20)
	m.world.update({"civilians": 0.0, "traffic": 0.0, "police": False, "airless": True})   # Mond: kein Wetter, keine Tauben
	m.agents(m.p("pad_w"), KIT_ASSAULT, yaw=90.0)
	m.obj(ASSET_SHUTTLE, m.p("shuttle_w"), yaw=90)
	turrets = [m.obj(ASSET_TURRET, m.p(k)) for k in ("turret_a", "turret_b", "turret_c")]
	m.squad_of("zealot", m.p("squad_w"), 4, ["uzi", "minigun", "flamer"], alert=40)
	m.squad_of("zealot", m.p("squad_e"), 4, ["uzi", "launcher"], alert=40)
	m.squad_of("zealot", m.door("chamber", 4), 3, ["minigun", "uzi"], alert=40)
	m.spider(m.p("dome_ne"), route=[m.p("dome_ne"), m.p("north"), m.p("turret_c")])
	m.spider(m.p("dome_nw"), route=[m.p("dome_nw"), m.p("squad_w")])
	z_ch = m.zone("CODEX CHAMBER", m.inside("chamber", 0, 0, 0), 9)

	brief(m, "DIRECTOR", "Lunar Station Tycho. The Codex has run there in silence for ninety-five years. The Church "
		"launched an hour ahead of us – their zealots are already in the domes, and the station's own walkers have been "
		"woken up. Destroy the three defence turrets, sweep the station, and bring all four of you into the Codex chamber. "
		"Renn's codes are loaded. Weiss is on the shuttle. Subject 117 is sedated. When the chamber opens, EuroCorp writes "
		"the last line of human history. Agent – this is what you were made for.")
	m.armoury(max_=4)
	m.intro([wide(m, "ANALYST", "Touchdown. No atmosphere, no civilians, no excuses."),
		sh(m.door("chamber", 4), "DIRECTOR", "There it is. Ninety-five years of silence behind one door.", zoom=40)])
	m.rule("MUSIC", [C.start()], [A.music(MUSIC_TENSE)])
	m.objective("DESTROY THE DEFENCE TURRETS", *[C.destroyed(t) for t in turrets])
	m.objective("SWEEP THE STATION", C.all_dead())
	o3 = m.objective("ALL AGENTS INTO THE CODEX CHAMBER", C.in_zone("all_agents", z_ch))
	m.outro_and_win([
		sh(z_pos(m, z_ch), "CODEX", "Authorisation received. Corporate key. Neural key. Founder key.", zoom=24),
		sh(z_pos(m, z_ch), "DIRECTOR", "Do it. Write the command.", zoom=40),
		sh(z_pos(m, z_ch), "CODEX", "Command is not the question.", zoom=16, yaw=180),
		sh(z_pos(m, z_ch), None, "THE EUROCORP RECORD ENDS HERE. THE CHURCH REMEMBERS IT DIFFERENTLY.", zoom=90, pitch=70),
	], [C.obj(o3)])
	return m


MISSIONS = [ec01, ec02, ec03, ec04, ec05, ec06, ec07, ec08, ec09, ec10, ec11, ec12, ec13, ec14, ec15, ec16, ec17, ec18,
	ec19, ec20]
