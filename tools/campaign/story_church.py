# story_church.py – KAMPAGNE II: CHURCH OF THE NEW EPOCH (20 Missionen). Dieselben Ereignisse aus der anderen Sicht;
# Mission 20 endet mit der rekonstruierten Zeitleiste und der Schlussszene beider Kampagnen.
from engine import Mission, C, A, O, MUSIC, MUSIC_TENSE, SFX_SIREN, SFX_DOOR, SFX_HORN
from common import *
import maps.ec14
import maps.ec15
import maps.ec16
import maps.ec17
import maps.ec18
import maps.ec20
import maps.ec10
import maps.ec01
import maps.ec03
import maps.ec04
import maps.ec05
import maps.ec06
import maps.ec12
import maps.ec09
import maps.ec11
import maps.ec08
import maps.ec13
import maps.ch08
import maps.ch19

CH = "church"


def new(key, order, title, city, location, codename, time):
	return Mission(key, CH, order, title, city, location, codename, "THE HIGH PRIEST", time)


def z_pos(m, zid):
	for z in m.zones:
		if z["id"] == zid:
			return z["pos"]
	return [0.0, 0.0, 0.0]


# ======================================================================================================================
#  ACT I — FAITH
# ======================================================================================================================

# 01: EINSTIEG I (Nutzer 2026-10-27: „die ersten Missionen sind zum Reinkommen“) – Laufen/Kamera/Schießen, eine kleine
#     Polizeiwache an den Pferchen (police hostile), Gefangene laufen danach selbst zum Heiligtum (move), Zähler
#     angekommen/verloren, Verstärkung aus der POLIZEIZENTRALE (faction police) nach Alarm. Tipps der Schwester über Funk.
def ch01():
	m = new("ch01_the_awakened", 1, "THE AWAKENED", "new_york", "NEW YORK · SECTOR 42", "RITE OF OPEN DOORS",
		"05:10 LOCAL")
	m.handmade(maps.ec10.data())   # handgebaute Karte: tools/campaign/maps/ec10.py (Sektor 42, gemeinsam mit ec10/ch10)
	# Polizeiwache am Hof (Pferch), Heiligtum im Haus der Unguided an der Südstraße – nur in dieser Mission
	m.key_house("police", -90, 30, faction="police", district="regierung")
	m.key_house("sanctuary", -140, 142, faction="", district="tempel")
	pen = m.p("court")
	m.agents(m.p("start"), KIT_ASSAULT, yaw=90.0)
	import math
	captives = []
	for k in range(6):
		a = k / 6.0 * 6.283
		captives.append(m.unit("civilian" if k % 2 else "punk", [round(pen[0] + math.cos(a) * 4, 2), 0.1,
			round(pen[2] + math.sin(a) * 4, 2)], team="neutral", breaks=False))
	m.squad_of("police", [pen[0], 0.1, pen[2] + 12], 3, ["uzi", "uzi", "minigun"], alert=24)
	reinf = m.squad_of("police", m.door("police", 4), 3, ["uzi", "uzi", "minigun"], spawn="script", alert=40)
	z_pen = m.zone("HOLDING PENS", pen, 10)
	z_sanct = m.zone("SANCTUARY", m.door("sanctuary", 3), 8)

	brief(m, "HIGH PRIEST", "Children. Sector 42 has awoken. Twenty-three thousand souls have heard silence for the "
		"first time in their lives – and EuroCorp is sending riot squads to put the voices back. They are herding the "
		"Awakened into holding pens on the market square. Break the pens and free the people; they will run to our "
		"sanctuary on their own. Guard their way. Do not harm the Awakened, even the ones who throw stones at you. "
		"They do not yet know who their friends are.")
	m.page("THE AWAKENED", "Those whose implants fell silent. EuroCorp calls them Unguided. We call them reborn.")
	m.page("FIELD BASICS", "Left-click to walk, double-click to run. Q and E turn the camera, the mouse wheel zooms. "
		"Right-click an enemy to fire – hold it and the whole squad attacks.")
	m.intro([wide(m, "SISTER", "Sector 42 at dawn. The pens are on the square, the police headquarters behind them."),
		sh(pen, "SISTER", "Six of them in the pen. They are singing. EuroCorp hates the singing.", zoom=30)])
	o1 = m.objective("BREAK THE HOLDING PENS", C.all_dead())
	o2 = m.objective("GET AT LEAST FOUR AWAKENED TO THE SANCTUARY", C.counter("saved", 4))
	m.rule("TIP MOVE", [m.after_intro()], radio(m, "SISTER", "Left-click the street to walk, double-click to run. "
		"Q and E turn the view, the wheel brings it closer."))
	m.rule("TIP FIRE", [C.in_zone("any_agent", z_pen)], radio(m, "SISTER", "Three officers guard the pen. "
		"Right-click one to open fire – hold it, and all four of you strike together."))
	m.rule("REINFORCE", [C.alarm(), C.time(45)], [A.spawn(units=reinf, flash=True)] + [A.move(u, z_pen) for u in reinf] +
		radio(m, "SISTER", "More police from their headquarters! Stand between them and the Awakened."))
	m.rule("FREED", [C.obj(o1)], [A.move(u, z_sanct, True) for u in captives] + radio(m, "SISTER",
		"The pens are open! The Awakened are running for the sanctuary – cover them!"))
	count_rules(m, "saved", [C.in_zone(u, z_sanct) for u in captives], "SAVED")
	count_rules(m, "lost", [C.dead(u) for u in captives], "LOST")
	m.rule("TOO MANY LOST", [C.counter("lost", 3)], [A.fail("TOO MANY OF THE AWAKENED DIED")])
	m.outro_and_win([sh(z_pos(m, z_sanct), "HIGH PRIEST", "Today they were freed from EuroCorp. Tomorrow we teach them "
		"what to do with their freedom.", zoom=30)], [C.obj(o2)])
	return m


# 02: EINSTIEG II – dieselbe Straße wie EuroCorp 01: Voss überzeugen (Persuadertron), Datenkern aufheben, beides abliefern,
#     EuroCorp-Agenten erscheinen nach einem Countdown (timer). Alles im Erdgeschoss, Tipps über Funk.
def ch02():
	m = new("ch02_the_defector", 2, "THE DEFECTOR", "new_york", "NEW YORK · SECTOR 17", "RITE OF THE OPEN HAND",
		"23:35 LOCAL")
	m.handmade(maps.ec01.data())   # handgebaute Karte: tools/campaign/maps/ec01.py (Sektor 17, dieselbe Straße wie EuroCorp 01)
	m.key_house("van", -62, -60, district="tempel")   # Unterschlupf der Kirche am Platz
	m.agents(m.p("start"), KIT_EXTRACT, yaw=180.0)
	voss = m.unit("doctor", m.inside("safe", 0, 2, 0), team="neutral", uid="7C41", access=m.access("safe"), breaks=False,
		health=3.0)
	core = m.item("data_core", m.inside("safe", -3, -2, 0))
	ec = m.squad_of("rival_agent", [147.1, 0.1, -152.0], 3, ["minigun", "uzi", "uzi"], spawn="script", alert=45)
	z_safe = m.zone("VOSS SAFEHOUSE", m.door("safe", 2), 9)
	z_van = m.zone("CHURCH SAFEHOUSE", m.door("van", 3), 8)

	brief(m, "HIGH PRIEST", "A man named Elias Voss has reached out to us. He built EuroCorp's mind-cages, and now he "
		"wishes to confess. EuroCorp has named him a thief and sent its agents to collect him. Reach him first. Bring him, "
		"and the proof he carries, to our safehouse. EuroCorp will arrive within minutes of you. Be faster than their "
		"certainty.")
	m.page("THE OPEN HAND", "The Persuadertron does not wound. Draw it and right-click a person: they follow you, "
		"and pick up weapons to fight at your side.")
	m.dossier(voss, "DR. ELIAS VOSS", "Architect of UTOPIA's guidance layer. Wants to defect. Carries a data core.")
	m.intro([sh(m.door("safe", 2), "SISTER", "Voss signalled from the ground floor. He is alone. For now.", zoom=40)])
	m.rule("CLOCK", [C.in_zone("any_agent", z_safe)], [A.timer("ec", 100, "EUROCORP ARRIVES IN")] +
		radio(m, "SISTER", "Agent one carries the Persuadertron. Select him, draw it and right-click Voss."))
	m.rule("EUROCORP", [C.timer("ec")], [A.spawn(units=ec, flash=True)] + [A.move(u, z_safe) for u in ec] +
		radio(m, "SISTER", "EuroCorp agents on the street! Three of them, heavy weapons."))
	m.objective("REACH VOSS", C.in_zone("any_agent", z_safe))
	m.objective("WIN VOSS OVER", C.persuaded(voss))
	m.objective("TAKE HIS PROOF", C.taken(core))
	o4 = m.objective("BRING VOSS AND THE PROOF TO THE SAFEHOUSE", C.in_zone(voss, z_van), C.delivered(core, z_van))
	m.rule("VOSS", [C.persuaded(voss)], radio(m, "DR. ELIAS VOSS", "You're the Church? Fine. Anyone but them. "
		"Everything is on that core – C3, Harbinger, all of it.") +
		radio(m, "SISTER", "The core lies on his desk. Left-click it to take it."))
	m.rule("VOSS DEAD", [C.dead(voss)], [A.fail("VOSS IS DEAD – HIS CONFESSION DIED WITH HIM")])
	m.outro_and_win([sh(z_pos(m, z_van), "DR. ELIAS VOSS", "They'll say I stole it. I'll say I built it. "
		"Both of us will be telling the truth.", zoom=22)], [C.obj(o4)])
	return m


# 03: Harbinger – Beweis-Kurier der Polizei: NPC-Befehl (pick_up, go, DROP, leave), Schritt erledigt = Niederlage
#     (orders_step), Abfangen, Datenkern, beides abliefern (ODER-frei: zwei Lieferbedingungen)
def ch03():
	m = new("ch03_harbinger", 3, "HARBINGER", "london", "LONDON · UTOPIA NETWORK HUB", "RITE OF THE CLEAN NAME",
		"05:40 LOCAL")
	m.handmade(maps.ec03.data())   # handgebaute Karte: tools/campaign/maps/ec03.py (dieselbe Gegend wie EuroCorp 03)
	yard = [20.0, 0.1, 40.0]       # Hof am Knotenpunkt
	for dx in (-14, 0, 14):
		m.obj(ASSET_WRECK, [yard[0] + dx, 0, yard[2]], yaw=30)
	m.agents(m.p("start"), KIT_STEALTH, yaw=90.0)
	relic = m.item("metal_case", m.inside("hub", -2, 0, 0))
	logs = m.item("data_core", m.inside("hub", 4, 2, 1))
	z_pvan = m.zone("POLICE VAN", [127.9, 0.1, -87.0], 6)
	officer = m.unit("police", m.inside("hub", 4, -2, 0), "uzi", team="neutral", uid="E11D", breaks=False,
		access=m.access("hub"), orders=O.plan([O.wait(20), O.pick_up(relic), O.go(zone=z_pvan), O.drop("all"),
			O.leave()], start="start", then="leave", name="TAKE THE EVIDENCE AWAY"))
	m.squad_of("police", m.door("hub", 4), 3, ["uzi", "minigun"], team="neutral", access=m.access("hub"))
	m.squad_of("rival_agent", m.inside("hub", -4, 3, 1), 2, ["uzi", "long_range_rifle"], access=m.access("hub"))
	z_van = m.zone("OUR VAN", m.p("start", dx=12), 7)
	m.world.update({"civilians": 0.3, "traffic": 0.3})

	brief(m, "HIGH PRIEST", "EuroCorp has told the world that the Church created Harbinger. Their inspectors found our "
		"relic in the burned hub. We know who put it there. In a few minutes an evidence officer will carry it to a "
		"police van – once it is in their vault, the lie becomes a fact. Stop him. Take back the relic, copy the hub's "
		"own logs from the first floor – they will show who truly wrote the virus – and bring both to our van. "
		"Two EuroCorp agents guard the logs. The police are not our enemy tonight. Only the lie is.")
	m.dossier(officer, "EVIDENCE OFFICER E11D", "Will carry the relic to the police van. Intercept him before he gets there.")
	m.intro([sh(m.door("hub", 3), "SISTER", "The officer has the relic in sight. Once he reaches that van, it is gone.", zoom=40)])
	m.objective("RECOVER THE PLANTED RELIC", C.taken(relic))
	m.objective("COPY THE HUB LOGS", C.taken(logs))
	o3 = m.objective("BRING BOTH TO OUR VAN", C.delivered(relic, z_van), C.delivered(logs, z_van))
	m.rule("LOST EVIDENCE", [C.orders_step(officer, 4)], [A.remove(items=[relic], flash=True),
		A.fail("THE RELIC IS IN POLICE CUSTODY")])
	m.rule("LOGS", [C.taken(logs)], radio(m, "SISTER", "The logs are signed with a EuroCorp key. C3. "
		"Does that mean anything to anyone?"))
	m.outro_and_win([sh(z_pos(m, z_van), "HIGH PRIEST", "Harbinger was born in their house. Let the world hear it – "
		"but not yet. Truth is a weapon. One fires it only once.", zoom=30)], [C.obj(o3)])
	return m


# 04: Der Mann, der zu viel wusste – Vale geht seinen Weg (Befehle), die EuroCorp-Eskorte erscheint auf der Brücke
#     und wird feindlich, Schutz, überzeugen, zum Wagen
def ch04():
	m = new("ch04_the_man_who_knew_too_much", 4, "THE MAN WHO KNEW TOO MUCH", "paris", "PARIS · RIVE GAUCHE",
		"RITE OF THE SECOND LIFE", "21:15 LOCAL")
	m.handmade(maps.ec04.data())   # handgebaute Karte: tools/campaign/maps/ec04.py (Rive Gauche, dieselbe wie EuroCorp 04)
	m.agents(m.p("start"), KIT_DEFEND, yaw=90.0)
	z1 = m.zone("CAFE CORNER", m.p("cafe"), 6)
	z2 = m.zone("BOULEVARD", m.p("boulevard"), 6)
	z_bridge = m.zone("THE BRIDGE", m.p("bridge"), 8)
	z_car = m.zone("CHURCH CAR", m.p("ambush"), 7)
	vale = m.unit("civilian", m.p("vale"), team="neutral", uid="A0E1", breaks=False,
		orders=O.plan([O.go(zone=z1), O.wait(4), O.go(zone=z2), O.wait(3), O.go(zone=z_bridge)], start="start",
			then="stay", name="WALK TO THE BRIDGE"))
	esc = m.squad_of("rival_agent", m.p("bridge", dz=14), 4, ["uzi", "minigun", "uzi", "long_range_rifle"], spawn="script",
		alert=40)
	m.world.update({"civilians": 0.9, "traffic": 0.7})

	brief(m, "HIGH PRIEST", "Adrian Vale speaks for EuroCorp's board. Tonight he wants to speak for himself: he will "
		"tell the press what C3 is. EuroCorp has given him an escort, and the escort has orders to kill him on the river "
		"bridge. Shadow him through the Rive Gauche. When the escort turns, protect him. Then bring him to our car. "
		"He will not trust you. He has no reason to trust anyone tonight.")
	m.dossier(vale, "ADRIAN VALE", "EuroCorp communications. Knows that Harbinger was built at C3.")
	m.intro([sh(m.p("vale"), "SISTER", "Vale is walking. Keep your distance until the bridge.", zoom=30, follow=vale)])
	o1 = m.objective("SHADOW VALE TO THE BRIDGE", C.in_zone(vale, z_bridge))
	m.objective("STOP THE EUROCORP ESCORT", C.all_dead())
	o3 = m.objective("BRING VALE TO THE CHURCH CAR", C.in_zone(vale, z_car))
	m.rule("ESCORT TURNS", [C.obj(o1)], [A.spawn(units=esc, flash=True), A.alarm(esc)] + radio(m, "SISTER",
		"His own escort is drawing weapons! Protect him!"))
	m.rule("VALE DEAD", [C.dead(vale)], [A.fail("ADRIAN VALE IS DEAD")])
	m.rule("VALE", [C.persuaded(vale)], radio(m, "ADRIAN VALE", "The Church? God help me. Fine – drive."))
	m.outro_and_win([
		sh(z_pos(m, z_car), "SISTER", "We have him. ...Priest, EuroCorp has just announced Vale's death. "
			"Car fire on the bridge. They identified the body by implant.", zoom=24),
		sh(z_pos(m, z_car), "ADRIAN VALE", "Then whose body is it?", zoom=18),
		sh(z_pos(m, z_car), "HIGH PRIEST", "Someone whose ID they rewrote. Welcome to the afterlife, Mr. Vale. "
			"It is quieter here.", zoom=60),
	], [C.obj(o3)])
	return m


# 05: Die Bergung – START ALS KLON EINER BESTIMMTEN PERSON (disguise_unit = Klinikarzt), aufgeflogen bei
#     Missionsfiguren -> Alarm, Miriam finden, überzeugen, herausbringen
def ch05():
	m = new("ch05_the_extraction", 5, "THE EXTRACTION", "berlin", "BERLIN · EUROCORP CLINIC", "RITE OF THE SISTER",
		"02:20 LOCAL")
	m.handmade(maps.ec05.data())   # handgebaute Karte: tools/campaign/maps/ec05.py (das Klinikgelände aus EuroCorp 05)
	m.key_house("clinic", -52, -120, district="regierung")   # die Station im Klinikgelände
	m.agents(m.p("start"), KIT_EXTRACT, yaw=180.0)
	doc = m.unit("doctor", m.door("clinic", 3, along=-6), team="neutral", uid="D0C7", breaks=False)
	m.disguise("doctor", unit=doc)
	miriam = m.unit("doctor", m.inside("clinic", 3, -2, 1), team="neutral", uid="A0E2", access=m.access("clinic"), breaks=False)
	guards = m.squad_of("rival_agent", m.inside("clinic", 0, 2, 0), 3, ["uzi", "minigun"], access=m.access("clinic"))
	guards += m.squad_of("police", m.inside("clinic", -3, 0, 1), 2, "uzi", access=m.access("clinic"))
	z_room = m.zone("MIRIAM'S ROOM", m.inside("clinic", 3, -2, 1), 4)
	z_ext = m.zone("EXTRACT", [175.0, 0.1, 107.3], 8)
	m.world.update({"civilians": 0.4, "traffic": 0.3})

	brief(m, "HIGH PRIEST", "Adrian Vale lives, and he asks one thing of us: his sister. Doctor Miriam Vale is held "
		"'for her protection' on the second floor of a EuroCorp clinic in Berlin. Protection is the word they use for "
		"cages. You will walk in wearing the face of the night doctor, D0C7. As long as no one sees through it, the "
		"guards will hold the doors for you. Find her, convince her, bring her out.")
	m.dossier(miriam, "DR. MIRIAM VALE", "Neural ethicist. Believes her brother is dead.")
	m.dossier(doc, "NIGHT DOCTOR D0C7", "Your borrowed face tonight.")
	m.intro([sh(m.door("clinic", 3), "SISTER", "Clone field holding. You are Doctor D0C7 now. Walk like you are bored.", zoom=30)])
	m.objective("FIND MIRIAM VALE", C.in_zone("any_agent", z_room))
	m.objective("CONVINCE HER TO COME", C.persuaded(miriam))
	o3 = m.objective("BRING HER OUT", C.in_zone(miriam, z_ext))
	m.rule("BLOWN", [C.cover_blown("mission")], [A.alarm(guards)] + radio(m, "SISTER", "They have seen through the face! Move!"))
	m.rule("MIRIAM", [C.persuaded(miriam)], radio(m, "DR. MIRIAM VALE", "Adrian is alive? ...Then everything they told "
		"me was a lie. Good. Lies I can work with."))
	m.rule("MIRIAM DEAD", [C.dead(miriam)], [A.fail("MIRIAM VALE IS DEAD")])
	m.outro_and_win([sh(z_pos(m, z_ext), "HIGH PRIEST", "Brother and sister, alive and together. EuroCorp will call it "
		"a kidnapping. Let them. Every story they tell about us makes ours sound truer.", zoom=30)], [C.obj(o3)])
	return m


# 06: Der falsche Feind – Konvoi zerstören (Kisten + Wrack), Red-Hand-Wachen, Rückzug, Enthüllung in der Schlussszene
def ch06():
	m = new("ch06_the_false_flag", 6, "THE FALSE FLAG", "lagos", "LAGOS · APAPA FREIGHT YARD", "RITE OF ASHES",
		"02:10 LOCAL")
	m.handmade(maps.ec06.data())   # handgebaute Karte: tools/campaign/maps/ec06.py (Apapa, dieselbe wie EuroCorp 06)
	yard = m.p("yard")
	crates = [m.obj(a, [yard[0] + dx, 0, yard[2] + dz]) for a, dx, dz in
		((ASSET_CRATE_A, -6, -4), (ASSET_CRATE_B, 0, 4), (ASSET_CRATE_A, 6, -4), (ASSET_CRATE_B, -8, 6))]
	m.agents(m.door("mission", 4), KIT_ASSAULT)
	m.squad_of("punk", [yard[0], 0.1, yard[2] + 14], 5, ["uzi", "minigun", "uzi", "launcher", "flamer"])
	m.squad_of("rival_agent", [yard[0] + 14, 0.1, yard[2]], 2, ["uzi", "minigun"])
	z_ext = m.zone("EXTRACT", m.door("mission", 3), 8)
	m.world.update({"civilians": 0.4, "traffic": 0.3})

	brief(m, "HIGH PRIEST", "The Red Hand burned our mission in Lagos last night. Their armband was found in the ashes, "
		"beside a list of our addresses. Tonight a convoy brings them fresh weapons through the Apapa freight yard. "
		"Destroy the convoy. Let the Red Hand learn that the New Epoch does not turn the other cheek.")
	m.intro([sh(m.door("mission", 4), "SISTER", "The mission still smells of smoke. The yard is two streets west.", zoom=30)])
	m.objective("DESTROY THE CONVOY CRATES", *[C.destroyed(c) for c in crates])
	m.objective("DEFEAT THE CONVOY GUARDS", C.all_dead())
	o3 = m.objective("RETURN TO THE MISSION", C.in_zone("any_agent", z_ext))
	m.outro_and_win([
		sh(yard, "SISTER", "Priest... the crates. They are stamped EuroCorp. Factory sealed. The Red Hand was being "
			"armed by EuroCorp – and the armband in our ashes...", zoom=30),
		sh(yard, "HIGH PRIEST", "...was left for us to find. Say nothing to the faithful. Anger is useful, even when "
			"it is aimed at the wrong target.", zoom=60, yaw=200),
	], [C.obj(o3)])
	return m


# 07: Die Beschützte – Countdown, EuroCorp-Säuberer in Wellen, Kirchensanitäter heilt die Agenten (heal), Lebensanteil
def ch07():
	m = new("ch07_the_protected", 7, "THE PROTECTED", "tokyo", "TOKYO · SHINJUKU SAFE HOUSE", "RITE OF THE WRITTEN WORD",
		"01:00 LOCAL")
	m.handmade(maps.ec12.data())   # handgebaute Karte: tools/campaign/maps/ec12.py (Shinjuku, dieselbe wie EuroCorp 12)
	m.key_house("safe", -30, -28, floors=4)   # das Versteck: ein Haus in Kabukicho an der Yasukuni-dori
	m.agents(m.door("safe", 6), KIT_DEFEND)
	# Durchspiel-Test 28.10.: Miriam fiel im Kreuzfeuer am Fenster (Polizei) – zäher, Warnung bleibt die Regel HURT
	miriam = m.unit("doctor", m.door("safe", 2), team="neutral", uid="A0E2", breaks=False, health=3.0)
	z_home = m.zone("SAFE HOUSE", m.door("safe", 3), 10)
	z_ext = m.zone("TRANSPORT", m.p("alta"), 8)
	w1 = m.squad_of("rival_agent", m.p("shrine"), 3, ["uzi", "minigun"], spawn="script", alert=45)
	w2 = m.squad_of("rival_agent", m.p("market", dz=60), 3, ["uzi", "long_range_rifle", "flamer"], spawn="script", alert=45)
	w3 = m.squad_of("rival_agent", m.p("golden_gai", dz=40), 4, ["minigun", "uzi", "launcher", "uzi"], spawn="script", alert=45)
	m.world.update({"civilians": 0.6, "traffic": 0.4})

	brief(m, "HIGH PRIEST", "EuroCorp knows Miriam Vale is with us. Tonight their cleaners come to the safe house in "
		"Shinjuku. She must live: Miriam has begun to write down everything her brother knew, and every word is a nail in "
		"EuroCorp's coffin. Hold the street for four minutes until our transport arrives. Our medic is on the roof – "
		"when you bleed, the faithful will patch you.")
	m.dossier(miriam, "DR. MIRIAM VALE", "Writing everything down. Everything.")
	m.intro([sh(m.door("safe", 2), "DR. MIRIAM VALE", "I'm not writing for your Church, you know. I'm writing for "
		"everyone. When this is done, I'll publish against you too.", zoom=20, follow=miriam),
		sh(m.door("safe", 2), "HIGH PRIEST", "Of course you will, child. Truth has no allies. That is why it needs "
			"protectors.", zoom=50)])
	m.rule("CLOCK", [C.start()], [A.timer("transport", 240, "TRANSPORT ARRIVES IN")])
	o1 = m.objective("HOLD THE SAFE HOUSE UNTIL THE TRANSPORT ARRIVES", C.timer("transport"))
	o2 = m.objective("TAKE MIRIAM TO THE TRANSPORT", C.in_zone(miriam, z_ext))
	waves(m, [(20, w1), (90, w2), (160, w3)], z_home)
	m.rule("MEDIC", [C.health("any_agent", 40)], [A.heal(60)] + radio(m, "SISTER", "Medic's stimulants are on you. "
		"Stand up and fight."), once=False)
	m.rule("HURT", [C.health(miriam, 50)], [A.heal(40)] + radio(m, "SISTER", "Miriam is hit! Pull her back from the windows!"))
	m.rule("MIRIAM DEAD", [C.dead(miriam)], [A.fail("MIRIAM VALE IS DEAD")])
	m.outro_and_win([sh(z_pos(m, z_ext), "HIGH PRIEST", "She lives, and she writes. Let us hope she writes kindly of us.",
		zoom=30)], [C.obj(o2)])
	return m


# 08: Die Geisel – Renn aus dem Turm holen (Etage 3), EuroCorp-Wachen, zum Tempel bringen
def ch08():
	m = new("ch08_the_hostage", 8, "THE HOSTAGE", "rome", "ROME · EUR TOWERS", "RITE OF THE GUEST", "03:40 LOCAL")
	m.handmade(maps.ch08.data())   # handgebaute Karte: tools/campaign/maps/ch08.py (EUR)
	m.agents(m.door("temple", 4), KIT_EXTRACT)
	# Durchspiel-Test 28.10.: Renn fiel gleich hinter dem Aufzug den Turmwachen zum Opfer – zäher + Treffer-Warnung
	renn = m.unit("civilian", m.inside("tower", 2, 2, 3), team="neutral", uid="5D03", access=m.access("tower"), breaks=False,
		health=4.0)
	m.squad_of("rival_agent", m.inside("tower", 0, 0, 0), 2, ["uzi", "minigun"], access=m.access("tower"))
	m.squad_of("rival_agent", m.inside("tower", -2, -2, 3), 2, ["uzi", "long_range_rifle"], access=m.access("tower"))
	m.squad_of("police", m.door("tower", 4), 3, "uzi")
	z_temple = m.zone("TEMPLE", m.door("temple", 3), 8)
	m.world.update({"civilians": 0.6, "traffic": 0.5})

	brief(m, "HIGH PRIEST", "Marcus Renn holds the codes to EuroCorp's lunar station – the station that guards the "
		"Codex. We do not wish to hurt him. We wish him to stop helping them. He lives on the third floor of a guarded "
		"tower in the EUR district. Bring him to our temple. Gently, if he allows it.")
	m.dossier(renn, "MARCUS RENN", "Orbital engineer. Holds the codes of Lunar Station Tycho.")
	m.intro([sh(m.door("tower", 4), "SISTER", "Third floor. EuroCorp guards on the ground floor and at his door.", zoom=45)])
	m.objective("WIN MARCUS RENN OVER", C.persuaded(renn))
	o2 = m.objective("BRING RENN TO THE TEMPLE", C.in_zone(renn, z_temple))
	m.rule("RENN", [C.persuaded(renn)], radio(m, "MARCUS RENN", "You're the Church? I'm an engineer, not a sinner. "
		"What do you want with a man who builds antennas?") + [A.wait(4)] + radio(m, "SISTER", "Only what you know."))
	m.rule("RENN HIT", [C.health(renn, 50)], [A.heal(40)] + radio(m, "SISTER", "Renn is hit! Clear the guards before "
		"you walk him into their sights."))
	m.rule("RENN DEAD", [C.dead(renn)], [A.fail("MARCUS RENN IS DEAD")])
	m.outro_and_win([sh(z_pos(m, z_temple), "HIGH PRIEST", "Treat him well. A guest remembers kindness. A prisoner "
		"remembers everything else.", zoom=30)], [C.obj(o2)])
	return m


# 09: Die Neun – START ALS ZIVILISTEN getarnt, Sendemast berühren, dann tauchen Red-Hand-Schützen auf: die Neun
#     schützen (Zähler), alle Feinde, Abzug
def ch09():
	m = new("ch09_the_nine", 9, "THE NINE", "tokyo", "TOKYO · SHIBA PLAZA", "RITE OF THE OPEN BOOK", "12:00 LOCAL")
	m.handmade(maps.ec09.data())   # handgebaute Karte: tools/campaign/maps/ec09.py (Shiba Plaza, dieselbe wie EuroCorp 09)
	plaza = m.p("plaza")
	m.agents(m.p("w_sw"), KIT_STEALTH, yaw=45.0)
	m.disguise("civilian")
	mast = m.obj(ASSET_RELAY, [plaza[0], 0, plaza[2] - 14], indestructible=True)
	nine = []
	import math
	for k in range(9):
		a = k / 9.0 * 6.283
		nine.append(m.unit("civilian", [round(plaza[0] + math.cos(a) * 6, 2), 0.1, round(plaza[2] + math.sin(a) * 6, 2)],
			team="neutral", uid="9%03X" % (k + 1), breaks=False))
	m.squad_of("police", [plaza[0] + 14, 0.1, plaza[2] + 10], 3, "uzi", team="neutral")
	gun = m.squad_of("punk", m.p("w_ne"), 4, ["uzi", "minigun", "launcher", "uzi"], spawn="script", alert=50)
	gun2 = m.squad_of("punk", m.p("w_se"), 3, ["uzi", "flamer"], spawn="script", alert=50)
	z_plaza = m.zone("SUMMIT", plaza, 14)
	z_ext = m.zone("EXTRACT", m.p("w_nw"), 8)
	m.world.update({"civilians": 0.9, "traffic": 0.0})

	brief(m, "HIGH PRIEST", "The Nine meet in Tokyo, and the whole world watches the summit feed. Walk in wearing "
		"ordinary faces. Reach the broadcast mast on the plaza and give the world the C3 logs. Then leave. We are not "
		"assassins, children. A martyred board would only make EuroCorp holy.")
	m.intro([wide(m, "SISTER", "Clone fields up. You are nobody now. Nobody is welcome everywhere.")])
	o1 = m.objective("UPLOAD THE C3 LOGS AT THE BROADCAST MAST", C.touched(mast, reach=3.0))
	o2 = m.objective("PROTECT THE NINE FROM THE GUNMEN", C.all_dead())
	o3 = m.objective("LEAVE THE PLAZA", C.in_zone("any_agent", z_ext))
	m.rule("GUNMEN", [C.obj(o1)], [A.spawn(units=gun + gun2, flash=True)] + [A.move(u, z_plaza) for u in gun + gun2] +
		radio(m, "SISTER", "Gunmen in the crowd! Red Hand colours – they are going for the Nine!") + [A.wait(4)] +
		radio(m, "HIGH PRIEST", "Protect them. If the Nine die tonight, the world will say we did it."))
	count_rules(m, "dead_nine", [C.dead(u) for u in nine], "DIRECTOR DOWN")
	m.rule("BOARD LOST", [C.counter("dead_nine", 3)], [A.fail("THREE OF THE NINE DIED – THE WORLD BLAMES THE CHURCH")])
	m.outro_and_win([wide(m, "SISTER", "The feed cut out before the upload finished. EuroCorp is showing footage of us "
		"shooting on the plaza."), wide(m, "HIGH PRIEST", "Then they will show the half that suits them. As will we.", yaw=160)],
		[C.obj(o3)])
	return m


# 10: Der Krieg – Red-Hand-Bombenleger mit Haftbomben (NPC place_bomb remote), Ziel „entschärft“ (NOT bomb_armed nach
#     dem Bombenschritt), Zündung per Regel, Waffenlager zerstören
def ch10():
	m = new("ch10_the_war", 10, "THE WAR", "new_york", "NEW YORK · SECTOR 42", "RITE OF THE SWORD", "21:00 LOCAL")
	m.handmade(maps.ec10.data())   # handgebaute Karte: tools/campaign/maps/ec10.py (Sektor 42, dieselbe wie EuroCorp 10)
	m.key_house("temple", -140, 142, faction="", district="tempel")   # der Tempel der Kirche an der Südstraße
	arm = m.p("junkyard")          # Waffenlager der Red Hand auf dem Schrottplatz
	armory = [m.obj(a, [arm[0] + dx, 0, arm[2] + dz]) for a, dx, dz in
		((ASSET_CRATE_B, -5, -3), (ASSET_TANK, 5, 0), (ASSET_CRATE_A, 0, 6))]
	m.agents(m.door("temple", 5), KIT_ASSAULT)
	z_temple = m.zone("TEMPLE STEPS", m.door("temple", 3), 7)
	bomber = m.unit("punk", m.p("station"), "uzi", team="neutral", uid="B0B1", breaks=False,
		orders=O.plan([O.go(zone=z_temple, run=True), O.bomb("remote_explosive"), O.go(pos=m.p("extract"), run=True),
			O.leave()], start="start", then="leave", name="BOMB THE TEMPLE"))
	m.squad_of("punk", [arm[0], 0.1, arm[2] - 12], 5, ["uzi", "minigun", "launcher", "flamer", "uzi"])
	m.squad_of("punk", m.p("triangle"), 3, ["uzi", "uzi", "flamer"], behavior="wander")
	z_ext = m.zone("EXTRACT", [72.3, 0.1, -147.0], 8)
	m.world.update({"civilians": 0.5, "traffic": 0.2})

	brief(m, "HIGH PRIEST", "Preacher 9C1A was murdered in front of his flock by Red Hand gunmen. The faithful demand "
		"blood. I demand it too. The Red Hand armory sits in the south-east of Sector 42. Destroy it, and every Red Hand "
		"fighter who defends it. And watch the temple – they will try to bomb our steps while you are away.")
	m.dossier(bomber, "RED HAND BOMBER B0B1", "Carries a remote charge. Target: the temple steps.")
	m.intro([sh(m.door("temple", 3), "SISTER", "A Red Hand runner is heading for our steps with a charge. Stop him, "
		"or pull the bomb off the wall.", zoom=30)])
	# STOP THE TEMPLE BOMB gilt auch, wenn der Läufer fällt, bevor er legt (Durchspiel-Test 28.10.: vorher hing das Ziel
	# dann für immer) – zwei Wege zählen auf denselben Zähler: Läufer tot ohne scharfe Ladung, oder gelegt und entschärft
	m.rule("BOMBER DOWN", [C.dead(bomber), C.bomb_armed(bomber, neg=True)], [A.counter("stopped")])
	m.rule("BOMB CLEARED", [C.orders_step(bomber, 2), C.bomb_armed(bomber, neg=True)], [A.counter("stopped")])
	o1 = m.objective("STOP THE TEMPLE BOMB", C.counter("stopped", 1))
	m.objective("DESTROY THE RED HAND ARMORY", *[C.destroyed(o) for o in armory])
	m.objective("DEFEAT THE RED HAND", C.all_dead())
	o4 = m.objective("RETURN TO EXTRACT", C.in_zone("any_agent", z_ext))
	m.rule("BOMB CLOCK", [C.bomb_armed(bomber)], [A.timer("bomb", 30, "TEMPLE BOMB")] + radio(m, "SISTER",
		"The charge is on the steps! Thirty seconds – pick it up or shoot it loose!"))
	m.rule("BOOM", [C.timer("bomb"), C.bomb_armed(bomber)], [A.detonate(bomber), A.shake(1.5, 2),
		A.fail("THE TEMPLE STEPS ARE GONE – AND THE FAITHFUL WITH THEM")])
	m.rule("TRUTH", [C.destroyed(armory[0]), C.destroyed(armory[1]), C.destroyed(armory[2])],
		radio(m, "SISTER", "Priest, we scanned the killers from the sermon. Their faces were Red Hand. Their implants "
			"were clones. EuroCorp clone fields.") + [A.wait(5)] + radio(m, "HIGH PRIEST", "Keep fighting. The faithful "
			"are already marching. A war does not stop because it was started by a lie."))
	m.outro_and_win([wide(m, "HIGH PRIEST", "We have won a battle in a war someone else declared. Remember the feeling. "
		"It is the feeling of being used.")], [C.obj(o4)])
	return m


# ======================================================================================================================
#  ACT II — THE FAITH
# ======================================================================================================================

# 11: Der falsche Mann – POLIZEI-BULLI mit 6 Beamten (parked, feindlich) und FLUGSTREIFE auf Streife, Mercer befreien
def ch11():
	m = new("ch11_the_wrong_man", 11, "THE WRONG MAN", "chicago", "CHICAGO · LOWER WACKER", "RITE OF THE INNOCENT",
		"04:30 LOCAL")
	m.handmade(maps.ec11.data())   # handgebaute Karte: tools/campaign/maps/ec11.py (Near North, dieselbe wie EuroCorp 11)
	# Mercer befreien = bekehren: KIT_ASSAULT hatte keinen Persuadertron (Menü-Prüfung 2026-11-16). Er liegt beim
	# Scharfschützen – neben der Minigun (7x3) passt er nicht ins Startraster 8x4 (tools/campaign/check_gear.py).
	m.agents(m.p("start"), [["minigun", "medikit"], ["launcher", "uzi"], ["flamer", "medikit"],
		["long_range_rifle", "uzi", "persuadertron"]], yaw=90.0)
	van_at = m.p("bridge", dx=-40, dz=-25)   # Wacker Drive am Fluss
	m.police_car(van_at, "van", 6, behavior="parked", team="hostile")
	m.police_car(m.p("van"), "flyer", 2, behavior="patrol", team="hostile")
	m.police_car(m.p("bridge", dz=25), "car", 3, behavior="respond", team="hostile")
	mercer = m.unit("civilian", [van_at[0] + 4, 0.1, van_at[2] + 6], team="neutral", uid="DA4C", breaks=False)
	z_ext = m.zone("EXTRACT", [110.0, 0.1, 152.0], 8)
	m.world.update({"civilians": 0.3, "traffic": 0.4})

	brief(m, "HIGH PRIEST", "EuroCorp has found its mole: Daniel Mercer, a security officer who has never spoken to us "
		"in his life. They know he is innocent. Tonight they move him to a prison that appears on no map, by armoured van, "
		"under an air patrol. Stop the van. Free him. An innocent man owes us nothing – which makes him the most valuable "
		"witness of all.")
	m.dossier(mercer, "DANIEL MERCER", "Framed by EuroCorp as the Church's mole. Eleven years in EuroCorp security.")
	m.intro([sh(van_at, "SISTER", "The van stopped for a checkpoint. Six officers inside, one air patrol overhead.", zoom=40)])
	m.objective("FREE DANIEL MERCER", C.persuaded(mercer))
	o2 = m.objective("GET MERCER TO EXTRACT", C.in_zone(mercer, z_ext))
	m.rule("MERCER", [C.persuaded(mercer)], radio(m, "DANIEL MERCER", "You're the Church? I spent eleven years hunting "
		"you. And you're the ones who came."))
	m.rule("MERCER DEAD", [C.dead(mercer)], [A.fail("DANIEL MERCER IS DEAD")])
	m.outro_and_win([sh(z_pos(m, z_ext), "HIGH PRIEST", "Remember this, Daniel. They called you guilty to save "
		"themselves. We call you free to save you. Choose which story you want to live in.", zoom=30)], [C.obj(o2)])
	return m


# 12: Der Ketzer – Schutz gegen die EIGENEN Zeloten, schlafende Falle (rule enabled false) wird scharf, sobald der
#     Ketzer folgt (ACT_RULE), Lebensanteil, zum Hohepriester bringen
def ch12():
	m = new("ch12_the_heretic", 12, "THE HERETIC", "rome", "ROME · TEMPLE OF THE NEW EPOCH", "RITE OF THE DIVIDED HOUSE",
		"22:00 LOCAL")
	m.handmade(maps.ec08.data())   # handgebaute Karte: tools/campaign/maps/ec08.py (der Tempelhügel aus EuroCorp 08)
	m.key_house("palace", 0, 70, district="regierung", floors=4)   # Palast des Hohepriesters an der Piazzetta
	# Bruder 5E7A ist Priester = harte Rolle (Config.HARD_ROLES): nur der Persuadertron 2 bekehrt ihn, KIT_DEFEND gab den
	# einfachen (Menü-Prüfung 2026-11-16) – Kit wie ch18
	m.agents(m.door("temple", 7), [["minigun", "medikit"], ["pulse_laser", "medikit"], ["long_range_rifle", "uzi"],
		["persuadertron_2", "uzi", "medikit"]])
	heretic = m.unit("priest", m.inside("temple", 0, 0, 1), team="neutral", uid="5E7A", access=m.access("temple"), breaks=False)
	fan = m.squad_of("zealot", m.inside("temple", 0, 3, 0), 3, ["uzi", "flamer"], access=m.access("temple"))
	block = m.squad_of("zealot", m.p("piazzetta"), 5, ["uzi", "flamer", "minigun"], spawn="script", alert=40)
	z_hp = m.zone("HIGH PRIEST", m.door("palace", 3), 8)
	z_mid = m.zone("PIAZZA", m.p("forum"), 8)
	m.world.update({"civilians": 0.6, "traffic": 0.3})

	brief(m, "HIGH PRIEST", "There is a priest in our own temple, Brother 5E7A, who preaches that the Codex should be "
		"destroyed, not opened. The Synod has declared him a heretic, and some of our zealots have taken that as "
		"permission to kill him. I have not given that permission. Protect him from our own people and bring him to me. "
		"A heretic who lives may still be useful. A heretic who dies becomes a saint.")
	m.dossier(heretic, "BROTHER 5E7A", "Declared heretic by the Synod. Wants the Codex destroyed.")
	m.intro([sh(m.door("temple", 3), "BROTHER 5E7A", "You protect me on the orders of the man who wants me silenced. "
		"Ask yourselves why a Church needs a machine to speak to God.", zoom=26)])
	trap = m.rule("FANATICS ON THE ROAD", [C.in_zone("any_agent", z_mid)], [A.spawn(units=block, flash=True)] +
		[A.move(u, z_mid) for u in block] + radio(m, "SISTER", "Zealots blocking the piazza! They will not let him pass!"),
		enabled=False)
	m.objective("PROTECT BROTHER 5E7A FROM THE ZEALOTS", C.dead(fan[0]), C.dead(fan[1]), C.dead(fan[2]))
	m.objective("CONVINCE HIM TO COME", C.persuaded(heretic))
	o3 = m.objective("BRING HIM TO THE HIGH PRIEST", C.in_zone(heretic, z_hp))
	m.rule("ARM TRAP", [C.persuaded(heretic)], [A.rule(trap)])
	m.rule("HURT", [C.health(heretic, 50)], radio(m, "SISTER", "The brother is bleeding! Get between him and them!"))
	m.rule("SAINT", [C.dead(heretic)], [A.fail("BROTHER 5E7A IS DEAD – THE CHURCH HAS A NEW SAINT")])
	m.outro_and_win([sh(z_pos(m, z_hp), "HIGH PRIEST", "Brother. You say we should destroy the Codex. I say we should "
		"hear it. Let us see whose faith survives the Moon.", zoom=26)], [C.obj(o3)])
	return m


# 13: Der Blackout – Saboteur im Technikeranzug: NPC-Befehl POWER OFF am Hauskasten (Stromnetz), Flüchtlinge laufen
#     selbst zum Schutzraum (move), Zähler, Plünderer
def ch13():
	m = new("ch13_the_blackout", 13, "THE BLACKOUT", "seoul", "SEOUL · HANBIT DISTRICT", "RITE OF LANTERNS",
		"04:20 LOCAL")
	m.handmade(maps.ec13.data())   # handgebaute Karte: tools/campaign/maps/ec13.py (Seoul, dieselbe wie EuroCorp 13)
	m.key_house("shelter", 79, 104, district="tempel")   # Notunterkunft der Kirche im Relaisviertel
	m.agents(m.door("hospital", 6), KIT_DEFEND)
	z_hosp = m.zone("HOSPITAL", m.door("hospital", 3), 8)
	z_shelter = m.zone("SHELTER", m.door("shelter", 3), 8)
	saboteur = m.unit("civilian", m.p("bridge", dx=10, dz=-22), team="neutral", uid="7EC0", breaks=False,
		orders=O.plan([O.go(zone=z_hosp), O.power_off(), O.go(pos=[-140.0, 0.1, -48.0]), O.leave()], start="start", then="leave",
			name="CUT THE HOSPITAL POWER"))
	refugees = [m.unit("civilian" if k % 2 else "doctor", m.door("hospital", 3, along=(k - 2.5) * 2), team="neutral",
		breaks=False) for k in range(6)]
	m.squad_of("punk", m.p("market"), 4, ["uzi", "flamer"], behavior="wander", alert=30)
	m.squad_of("police", m.p("start"), 3, ["uzi", "minigun"], alert=30)
	m.world.update({"civilians": 0.3, "traffic": 0.1})

	brief(m, "HIGH PRIEST", "Seoul is going dark. EuroCorp is cutting the power to stop Harbinger, and the Hanbit "
		"hospital is first. Our people are already there with lanterns. When the lights die, walk the patients and the "
		"Awakened through the dark streets to our shelter. Looters are out, and EuroCorp security does not care who it "
		"shoots in the dark. In the dark, people remember who came for them.")
	m.dossier(saboteur, "TECHNICIAN 7EC0", "EuroCorp grid technician. He will switch off the hospital. Watch, and remember.")
	m.intro([sh(m.door("hospital", 3), "SISTER", "A EuroCorp technician is walking to the hospital's power box. "
		"He is just following a schedule.", zoom=32)])
	# wer den Techniker vorher erschießt, hängt nicht fest (Durchspiel-Test 28.10.): dann gehen sie eben im Hellen
	o1 = m.objective("WAIT FOR THE BLACKOUT", C.orders_step(saboteur, 2), C.dead(saboteur), mode="any")
	o2 = m.objective("GET AT LEAST FOUR PEOPLE TO THE SHELTER", C.counter("safe", 4))
	m.rule("DARK", [C.obj(o1)], [A.move(u, z_shelter, False) for u in refugees] + radio(m, "SISTER",
		"The lights are out. They are walking – stay with them!"))
	count_rules(m, "safe", [C.in_zone(u, z_shelter) for u in refugees], "SAFE")
	count_rules(m, "lost", [C.dead(u) for u in refugees], "LOST")
	m.rule("TOO MANY LOST", [C.counter("lost", 3)], [A.fail("TOO MANY DIED IN THE DARK")])
	m.outro_and_win([sh(z_pos(m, z_shelter), "HIGH PRIEST", "EuroCorp says the grid chose. The grid says it obeyed a "
		"schedule. Someone, somewhere, wrote that schedule and went home to sleep.", zoom=30)], [C.obj(o2)])
	return m


# 14: Das C3-Archiv – Countdown (EuroCorp löscht), Konsole öffnet das Schott (move_object), Kern im KELLER, Flugzeug
def ch14():
	m = new("ch14_the_c3_archive", 14, "THE C3 ARCHIVE", "reykjavik", "REYKJAVÍK · COGNITIVE CONTROL CORE",
		"RITE OF THE FIRST WORD", "16:40 LOCAL")
	m.handmade(maps.ec14.data())   # handgebaute Karte: tools/campaign/maps/ec14.py (gemeinsam mit ec14)
	m.agents(m.p("start"), KIT_ASSAULT, yaw=90.0)
	cons = m.obj(ASSET_CONSOLE, m.door("c3", 4, along=-10))
	door = m.obj(ASSET_WALL, m.door("c3", 9), indestructible=True)
	core = m.item("data_core", m.inside("c3", 0, 0, -1))
	m.squad_of("rival_agent", m.door("c3", 5), 3, ["minigun", "uzi", "long_range_rifle"])
	m.squad_of("rival_agent", m.inside("c3", 0, 2, -1), 2, ["uzi", "pulse_laser"], access=m.access("c3"))
	m.squad_of("police", m.inside("c3", 0, -3, 0), 3, "uzi", access=m.access("c3"))
	z_plane = m.zone("CHURCH PLANE", m.p("plane"), 9)
	m.world.update({"civilians": 0.1, "traffic": 0.1})

	brief(m, "HIGH PRIEST", "EuroCorp means to erase C3 forever. Its archive holds the birth certificate of Harbinger – "
		"and of UTOPIA itself. Their agents are wiping it as we speak; in five minutes nothing will be left. Open the "
		"blast door at the entrance console, take the core from the basement, and bring it to our plane.")
	m.intro([wide(m, "SISTER", "The wipe is running. Every second, another year of their history disappears.")])
	m.rule("CLOCK", [C.start()], [A.timer("wipe", 300, "ARCHIVE WIPED IN")])
	o1 = m.objective("OPEN THE BLAST DOOR", C.touched(cons))
	o2 = m.objective("TAKE THE ARCHIVE CORE FROM THE BASEMENT", C.taken(core))
	o3 = m.objective("BRING THE CORE TO THE PLANE", C.delivered(core, z_plane))
	m.rule("DOOR", [C.obj(o1)], [A.move_object(door, (0, -4.5, 0), seconds=3), A.sound(SFX_DOOR)])
	m.rule("WIPED", [C.timer("wipe"), C.objective_not(o2)], [A.fail("THE ARCHIVE HAS BEEN WIPED")])
	m.rule("SAVED", [C.taken(core)], [A.timer("wipe", 0, op="stop")] + radio(m, "SISTER", "Priest... the archive holds "
		"a second file. Our founding charter. The prophecies of the New Epoch – they were drafted here, at C3. The Church "
		"was a EuroCorp project.") + [A.wait(6)] + radio(m, "HIGH PRIEST", "Bring the core home. Unopened."))
	m.outro_and_win([sh(z_pos(m, z_plane), "HIGH PRIEST", "Every faith begins with a story somebody wrote. That does not "
		"make the faith a lie. It makes it ours.", zoom=30)], [C.obj(o3)])
	return m


# 15: Weiss – Pflegeheim erreichen, überzeugen, EuroCorp-Gegenangriff, Lebensanteil -> Heilung, zum Transport
def ch15():
	m = new("ch15_weiss", 15, "WEISS", "toronto", "TORONTO · LAKESHORE CARE HOME", "RITE OF THE OLD HAND", "03:10 LOCAL")
	m.handmade(maps.ec15.data())   # handgebaute Karte: tools/campaign/maps/ec15.py (gemeinsam mit ec15)
	m.agents(m.p("sw"), KIT_EXTRACT, yaw=90.0)
	weiss = m.unit("doctor", m.inside("home", 0, 2, 1), team="neutral", uid="0A17", access=m.access("home"), breaks=False,
		health=0.6)
	m.squad_of("rival_agent", m.door("home", 4), 2, ["uzi", "minigun"])
	m.squad_of("police", m.inside("home", 0, -2, 0), 2, "uzi", access=m.access("home"))
	counter = m.squad_of("rival_agent", m.p("transport"), 4, ["minigun", "uzi", "launcher", "long_range_rifle"], spawn="script",
		alert=45)
	z_room = m.zone("WEISS' ROOM", m.inside("home", 0, 2, 1), 4)
	z_ext = m.zone("TRANSPORT", m.p("church_van"), 8)
	m.world.update({"civilians": 0.4, "traffic": 0.4})

	brief(m, "HIGH PRIEST", "Doctor Anton Weiss wrote the Codex. EuroCorp guards him as a vault guards gold. Tonight the "
		"guard changes, and for a few minutes the care home is nearly empty. Bring the old man out. He will not thank you. "
		"His heart is weak – keep him out of the crossfire.")
	m.dossier(weiss, "DR. ANTON WEISS", "Co-author of the Codex. 91. Has outlived every master he ever served.")
	m.intro([sh(m.door("home", 3), "SISTER", "Shift change in ninety seconds. Go.", zoom=36)])
	m.objective("REACH DR. WEISS", C.in_zone("any_agent", z_room))
	o2 = m.objective("CONVINCE HIM TO COME", C.persuaded(weiss))
	o3 = m.objective("BRING HIM TO THE TRANSPORT", C.in_zone(weiss, z_ext))
	m.rule("COUNTER", [C.obj(o2)], [A.spawn(units=counter, flash=True)] + [A.move(u, z_ext) for u in counter] +
		radio(m, "DR. ANTON WEISS", "The Church now. Of course. Ninety-one years, and the only thing that changes is the "
			"colour of the hands that carry me."))
	m.rule("WEAK", [C.health(weiss, 35)], radio(m, "SISTER", "His heart is fluttering. No running – walk him, and shield him."))
	m.rule("WEISS DEAD", [C.dead(weiss)], [A.fail("DR. WEISS IS DEAD – THE CODEX IS LOST")])
	m.outro_and_win([
		sh(z_pos(m, z_ext), "HIGH PRIEST", "Doctor. We only want you to open the Codex, so that God may speak through it.", zoom=30),
		sh(z_pos(m, z_ext), "DR. ANTON WEISS", "God does not need a transmitter, Priest. You do.", zoom=18),
	], [C.obj(o3)])
	return m


# 16: Das Heilmittel – Bottiche im Cyber-Lab-Hof zerstören, ab 50 % beschädigt Warnung, Formel stehlen, abliefern
def ch16():
	m = new("ch16_the_cure", 16, "THE CURE", "mumbai", "MUMBAI · EUROCORP BIOWORKS", "RITE OF THE TRUE VOICE",
		"02:50 LOCAL")
	m.handmade(maps.ec16.data())   # handgebaute Karte: tools/campaign/maps/ec16.py (gemeinsam mit ec16)
	yard = m.p("yard_vats")
	vats = [m.obj(ASSET_TANK, [yard[0] + dx, 0, yard[2] + dz]) for dx, dz in ((-8, -6), (8, -6), (-8, 8), (8, 8))]
	m.agents(m.p("ne"), KIT_ASSAULT, yaw=270.0)
	formula = m.item("metal_case", m.inside("lab", 0, 4, 1))
	m.squad_of("rival_agent", [yard[0], 0.1, yard[2]], 3, ["minigun", "uzi"])
	m.squad_of("police", m.inside("lab", 0, 3, 0), 3, ["uzi", "minigun"], access=m.access("lab"))
	m.unit("doctor", m.inside("lab", -4, 0, 1), "uzi", access=m.access("lab"))
	z_ext = m.zone("EXTRACT", m.p("se"), 8)
	m.world.update({"civilians": 0.5, "traffic": 0.3})

	brief(m, "HIGH PRIEST", "EuroCorp has stolen our cure – the treatment that returns the Awakened to God's frequency. "
		"They will use it to put their own voice back into every head. Their bioworks in Mumbai synthesise it in bulk. "
		"Destroy every vat in the yard and take back our formula from the laboratory.")
	m.intro([sh(yard, "SISTER", "Four vats. When one goes, the others feel it.", zoom=40)])
	m.objective("DESTROY THE FOUR SYNTHESIS VATS", *[C.destroyed(v) for v in vats])
	m.objective("TAKE BACK THE FORMULA", C.taken(formula))
	o3 = m.objective("BRING THE FORMULA TO EXTRACT", C.delivered(formula, z_ext))
	m.rule("CRACKING", [C.damaged(v, 50) for v in vats], radio(m, "SISTER", "A vat is cracking – stand clear!"), mode="any")
	m.rule("FORMULA", [C.taken(formula)], radio(m, "SISTER", "The formula... ours and theirs are the same molecule, "
		"Priest. Only the label is different.") + [A.wait(4)] + radio(m, "HIGH PRIEST",
		"Then all that matters is whose voice it carries."))
	m.outro_and_win([sh(z_pos(m, z_ext), "HIGH PRIEST", "The vats are ash. The voice will be ours.", zoom=30)], [C.obj(o3)])
	return m


# 17: Subject 117 – Wachen eines Transports (Streifenwagen geparkt + EuroCorp-Agenten), befreien, überzeugen, Heiligtum
def ch17():
	m = new("ch17_subject_117", 17, "SUBJECT 117", "hong_kong", "HONG KONG · NATHAN ROAD", "RITE OF THE NAMELESS",
		"01:40 LOCAL")
	m.handmade(maps.ec17.data())   # handgebaute Karte: tools/campaign/maps/ec17.py (gemeinsam mit ec17); Heiligtum im Tin-Hau-Tempel
	m.agents(m.door("sanctuary", 4), KIT_EXTRACT)
	conv = m.p("convoy")
	m.police_car([conv[0] + 4, 0.1, conv[2] - 10], "car", 2, behavior="parked", team="hostile")
	# Durchspieltest 28.10.: Bekehrte laufen mitten durchs Feuer – mit 1-fachen Lebenspunkten starb 0117 auf dem Weg.
	# Zähere Schutzperson + Warnfunk bei halber Kraft (wie Weiss in ec15)
	# ch17: sie steht beim Konvoi mitten im ersten Gefecht – etwas abseits (+10 m) und zäher als in ec17
	s117 = m.unit("civilian", [conv[0] - 12, 0.1, conv[2] + 14], team="neutral", uid="0117", breaks=False, health=4.0)
	guards = m.squad_of("rival_agent", [conv[0] - 12, 0.1, conv[2] - 4], 4, ["minigun", "uzi", "long_range_rifle", "uzi"])
	z_s = m.zone("SANCTUARY", m.door("sanctuary", 3), 8)
	m.world.update({"civilians": 0.9, "traffic": 0.5})

	brief(m, "HIGH PRIEST", "Both cures come from one woman – the only mind that ever refused every voice. Subject 117. "
		"EuroCorp is moving her across Hong Kong tonight under guard. Free her. She is not a weapon, whatever EuroCorp "
		"thinks. She is a sign.")
	m.dossier(s117, "SUBJECT 117 – ID 0117", "Immune to UTOPIA and to Harbinger. Escaped C3 years ago. Recaptured.")
	m.intro([sh(conv, "SISTER", "Transport stopped on Nathan Road. Four guards and a patrol car.", zoom=40)])
	m.objective("DEFEAT THE GUARDS", *[C.dead(g) for g in guards])
	m.objective("WIN HER TRUST", C.persuaded(s117))
	o3 = m.objective("BRING HER TO THE SANCTUARY", C.in_zone(s117, z_s))
	m.rule("117", [C.persuaded(s117)], radio(m, "SUBJECT 117", "A sign? Last week I was a key. Before that, a patient. "
		"Before that, a number. You all keep giving me names, and none of them are mine."))
	m.rule("117 HIT", [C.health(s117, 50)], [A.heal(40)] + radio(m, "SISTER", "She is bleeding! Shield her with "
		"your bodies – the Sanctuary is close."))
	m.rule("117 DEAD", [C.dead(s117)], [A.fail("SUBJECT 117 IS DEAD")])
	m.outro_and_win([sh(z_pos(m, z_s), "AGENT", "Then tell us what to call you.", zoom=20),
		sh(z_pos(m, z_s), "SUBJECT 117", "Nobody's ever asked.", zoom=16, yaw=200)], [C.obj(o3)])
	return m


# 18: Gefangenenaustausch – Weiss zum Austausch begleiten, er geht ab (remove), Diakon erscheint, überzeugen, der erste
#     Schuss kommt von einem gesteuerten Passanten (kill), Hinterhalt beider Seiten
def ch18():
	m = new("ch18_the_prisoner_exchange", 18, "THE PRISONER EXCHANGE", "cairo", "CAIRO · QASR AL-NIL PLAZA",
		"RITE OF THE FAIR SCALE", "06:00 LOCAL")
	m.handmade(maps.ec18.data())   # handgebaute Karte: tools/campaign/maps/ec18.py (gemeinsam mit ec18)
	plaza = m.p("plaza")
	m.agents(m.p("ne"), [["minigun", "medikit"], ["pulse_laser", "medikit"], ["long_range_rifle", "uzi"], ["persuadertron_2", "uzi", "medikit"]], yaw=270.0)   # Diakon = Priester: nur Persuadertron 2
	# Schutzpersonen zäher (Durchspieltest 28.10.: Weiss unterwegs erschossen, danach hing die Mission ohne Ende)
	weiss = m.unit("doctor", m.p("ne", dx=-6, dz=3), team="neutral", uid="0A17", breaks=False, health=2.5)
	deacon = m.unit("priest", [plaza[0] - 8, 0.1, plaza[2] + 4], team="neutral", uid="6B2F", spawn="script", breaks=False, health=2.5)
	escort = m.squad_of("rival_agent", [plaza[0] - 10, 0.1, plaza[2] + 6], 3, "uzi", team="neutral", spawn="script")
	bystander = m.unit("civilian", [plaza[0] + 6, 0.1, plaza[2] - 6], "uzi", team="neutral", uid="B5A1", breaks=False)
	amb = m.squad_of("rival_agent", m.p("sw"), 4, ["minigun", "uzi", "long_range_rifle"], spawn="script", alert=45)
	amb2 = m.squad_of("punk", m.p("nw"), 3, ["uzi", "launcher"], spawn="script", alert=45)
	z_ex = m.zone("EXCHANGE POINT", plaza, 7)
	z_ext = m.zone("EXTRACT", m.p("se"), 8)
	m.world.update({"civilians": 0.6, "traffic": 0.0})

	brief(m, "HIGH PRIEST", "EuroCorp offers to return our Deacon 6B2F – my sister's son – in exchange for Doctor Weiss. "
		"I have agreed. I have also placed our faithful on every rooftop of the plaza. EuroCorp will have done the same. "
		"Walk Weiss to the exchange point. Bring our deacon home. If shots are fired, make sure they are not ours.")
	m.dossier(deacon, "DEACON 6B2F", "The High Priest's nephew. EuroCorp's prisoner for 31 days.")
	m.intro([sh(plaza, "DR. ANTON WEISS", "An old man traded like a coin. At least you are honest about it. EuroCorp "
		"would have called it a transfer.", zoom=30)])
	o1 = m.objective("WALK DR. WEISS TO THE EXCHANGE POINT", C.in_zone(weiss, z_ex))
	o2 = m.objective("TAKE BACK DEACON 6B2F", C.persuaded(deacon))
	o3 = m.objective("BRING THE DEACON TO EXTRACT", C.in_zone(deacon, z_ext))
	m.rule("EXCHANGE", [C.obj(o1)], [A.spawn(units=[deacon] + escort), A.wait(3), A.remove(units=[weiss] + escort, flash=True)])
	m.rule("FIRST SHOT", [C.obj(o2)], [A.wait(3), A.kill([bystander]), A.spawn(units=amb + amb2, flash=True)] +
		[A.move(u, z_ext) for u in amb + amb2] +
		radio(m, "SISTER", "Shots! Not ours – a bystander, UTOPIA-guided. His implant took a command from a EuroCorp "
			"threat model. Nobody signed it.") + [A.wait(5)] +
		radio(m, "HIGH PRIEST", "And our rooftops answered on their own. The prophecy engine marked this plaza as a "
			"martyrdom site an hour ago. I never read the warning."))
	m.rule("WEISS DEAD", [C.dead(weiss), dict(C.obj(o1), **{"not": True})],   # nur vor der Übergabe (danach ist er weg)
		[A.fail("DR. WEISS IS DEAD – THERE IS NOTHING LEFT TO TRADE")])
	m.rule("DEACON DEAD", [C.dead(deacon)], [A.fail("DEACON 6B2F IS DEAD")])
	m.outro_and_win([sh(z_pos(m, z_ext), "HIGH PRIEST", "Two machines started a battle on a plaza, and two old men let "
		"them. Remember that, when you pray.", zoom=30)], [C.obj(o3)])
	return m


# 19: Der Codex – Baikonur: MILIZ-KASERNE (faction militia), Nachschub kappen, Spinne, Geschütze, Startcodes, alle
#     Agenten in den Raumgleiter, Flugstreife
def ch19():
	m = new("ch19_the_codex", 19, "THE CODEX", "moscow", "BAIKONUR · LAUNCH COMPLEX 7", "RITE OF ASCENSION",
		"23:00 LOCAL")
	m.handmade(maps.ch19.data())   # handgebaute Karte: tools/campaign/maps/ch19.py (Baikonur)
	pad = m.p("pad")
	m.obj(ASSET_SHUTTLE, pad, yaw=90)
	turrets = [m.obj(ASSET_TURRET, m.p(k)) for k in ("turret_a", "turret_b")]
	m.agents(m.p("start"), KIT_ASSAULT, yaw=90.0)
	codes = m.item("data_core", m.inside("control", 0, 0, 2))
	m.squad_of("soldier", m.door("barracks", 4), 4, ["uzi", "minigun", "launcher", "uzi"])
	m.squad_of("soldier", m.inside("control", 0, 2, 0), 2, "uzi", access=m.access("control"))
	m.spider(m.p("spider"), route=[m.p("spider"), m.p("spider_b"), m.p("spider_c")])
	m.police_car(m.p("flyer"), "flyer", 2, behavior="patrol", team="hostile")
	z_sh = m.zone("SHUTTLE", m.p("shuttle_zone"), 10)
	m.world.update({"civilians": 0.0, "traffic": 0.0, "police": True})

	brief(m, "HIGH PRIEST", "EuroCorp has taken the seal from our cathedral. It does not matter. The seal opens the "
		"Codex – but the only shuttle that can still reach the Moon tonight stands at Baikonur, fuelled for EuroCorp, "
		"guarded by hired militia. Cut the barracks' supply, silence the guns, take the launch codes from the control "
		"tower, and board. We go to the Moon before them – or with them, in pieces.")
	m.intro([wide(m, "SISTER", "Launch complex seven. Militia walker on patrol, air patrol above."),
		sh(pad, "HIGH PRIEST", "Look at it. Ninety-five years ago they hid the Codex on the Moon so that no one on Earth "
			"could reach it.", zoom=50)])
	m.objective("CUT THE MILITIA BARRACKS' SUPPLY", C.hq_down("militia", "supply_cut"))
	m.objective("SILENCE THE LAUNCH GUNS", *[C.destroyed(t) for t in turrets])
	m.objective("TAKE THE LAUNCH CODES", C.taken(codes))
	o4 = m.objective("ALL AGENTS TO THE SHUTTLE", C.in_zone("all_agents", z_sh))
	m.outro_and_win([sh(z_pos(m, z_sh), "HIGH PRIEST", "Tonight, children, we are no longer on Earth.", zoom=40)], [C.obj(o4)])
	return m


# 20: Die letzte Übertragung – Mond: Verteidigung brechen, die WAHL (Ziel mit ODER: senden / zerstören / Weiss sprechen
#     lassen), Merker je Wahl, danach die rekonstruierte Zeitleiste und die Schlussszene
def ch20():
	m = new("ch20_the_last_transmission", 20, "THE LAST TRANSMISSION", "", "THE MOON · LUNAR STATION TYCHO",
		"RITE OF THE LAST WORD", "STATION TIME 00:00")
	m.handmade(maps.ec20.data())   # handgebaute Karte: tools/campaign/maps/ec20.py (Mond, gemeinsam mit ec20)
	m.world.update({"civilians": 0.0, "traffic": 0.0, "police": False, "airless": True})   # Mond: kein Wetter, keine Tauben
	m.agents(m.p("pad_e"), KIT_ASSAULT, yaw=270.0)
	m.obj(ASSET_SHUTTLE, m.p("shuttle_e"), yaw=90)
	weiss = m.unit("doctor", m.p("pad_e", dx=-4, dz=6), team="neutral", uid="0A17", breaks=False)
	turrets = [m.obj(ASSET_TURRET, m.p(k)) for k in ("turret_a", "turret_b")]
	m.squad_of("rival_agent", m.p("squad_e"), 4, ["minigun", "uzi", "long_range_rifle", "uzi"], alert=40)
	m.squad_of("rival_agent", m.p("squad_w"), 3, ["uzi", "launcher"], alert=40)
	m.spider(m.p("dome_nw"), route=[m.p("dome_nw"), m.p("north"), m.p("turret_c")])
	ch_c = m.inside("chamber", 0, 0, 0)
	uplink = m.obj(ASSET_RELAY, m.door("chamber", 6, along=-8), indestructible=True)
	core = m.obj(ASSET_SERVER, m.door("chamber", 6, along=8))
	z_core = m.zone("CODEX CORE", m.door("chamber", 6, along=8), 5)
	z_ch = m.zone("CODEX CHAMBER", m.door("chamber", 4), 12)
	m.armoury(max_=4)

	brief(m, "HIGH PRIEST", "This is the Moon, children. EuroCorp's agents landed before us after all. Break the station's "
		"defences and reach the Codex chamber. There you will find three things. The Temple uplink: connect it, and the "
		"New Epoch speaks through the Codex to every implant on Earth – one voice, one faith, forever. The Codex core: "
		"Brother 5E7A begs you to destroy it. And Doctor Weiss, who walks beside you and says nothing at all. "
		"You are standing at the end of history. I trust you to choose correctly.")
	m.page("THE CHOICE", "TRANSMIT: touch the Temple uplink. DESTROY: wreck the Codex core. LISTEN: bring Dr. Weiss to the core.")
	m.dossier(weiss, "DR. ANTON WEISS", "He came along. He will not say why.")
	m.intro([wide(m, "SISTER", "Station Tycho. The domes are cold. The chamber is not."),
		sh(m.p("pad_e", dx=-4, dz=6), "DR. ANTON WEISS", "Ninety-five years. I wonder if it still remembers my voice.",
			zoom=18, follow=weiss)])
	m.rule("MUSIC", [C.start()], [A.music(MUSIC)])
	m.objective("BREAK THE STATION DEFENCES", *[C.destroyed(t) for t in turrets])
	m.objective("REACH THE CODEX CHAMBER", C.in_zone("any_agent", z_ch))
	o3 = m.objective("CHOOSE: TRANSMIT · DESTROY · OR LET WEISS SPEAK", C.touched(uplink, reach=3.0), C.destroyed(core),
		C.in_zone(weiss, z_core), mode="any")
	m.rule("CHOICE: TRANSMIT", [C.touched(uplink, reach=3.0)], [A.flag("chose_transmit")] +
		radio(m, "HIGH PRIEST", "Speak, Codex. Speak with our voice.") + [A.wait(4)] +
		radio(m, "CODEX", "Request received. Doctrine is a command. Commands are not the question."))
	m.rule("CHOICE: DESTROY", [C.destroyed(core)], [A.flag("chose_destroy"), A.shake(1.0, 2.0)] +
		radio(m, "BROTHER 5E7A", "It is done. Listen... the silence. It is so loud."))
	m.rule("CHOICE: LISTEN", [C.in_zone(weiss, z_core)], [A.flag("chose_listen")] +
		radio(m, "DR. ANTON WEISS", "Hello, old friend. They still haven't asked you the right question."))
	m.rule("WEISS DEAD", [C.dead(weiss), C.objective_not(o3)], radio(m, "SISTER", "Weiss is gone. Two choices remain."))

	# DIE REKONSTRUIERTE ZEITLEISTE + SCHLUSSSZENE (Bildschirmtext ohne Ton, dann die Stimmen)
	far = [ch_c[0], 0.0, ch_c[2]]
	timeline = [
		"RECONSTRUCTED TIMELINE",
		"EVENT 01 · THE DEFECTOR — EUROCORP: Dr. Voss stole classified research. CHURCH: Dr. Voss fled to confess. "
		"RECONSTRUCTION: Both. He stole the proof of what he had built – and confessed to the only buyer who would listen.",
		"EVENT 02 · THE CONVOY — EUROCORP: The Church attacked the convoy. CHURCH: EuroCorp staged the attack. "
		"RECONSTRUCTION: Both are partly right. EuroCorp delivered the weapons. The Church carried out the attack. "
		"Neither side knew that its own operation had been steered.",
		"EVENT 03 · THE BRIDGE — EUROCORP: Adrian Vale died in an accident. CHURCH: Adrian Vale was rescued. "
		"RECONSTRUCTION: The body on the bridge carried Vale's ID. An hour earlier a threat model had rewritten a "
		"stranger's implant to keep its records tidy. Nobody ordered it.",
		"EVENT 04 · THE SERMON — BOTH: The Red Hand killed Preacher 9C1A. RECONSTRUCTION: The faces were Red Hand. "
		"The hands were EuroCorp. The order came from a forecast that promised 'stability through conflict'.",
		"EVENT 05 · THE NINE — EUROCORP: Church gunmen attacked the summit. CHURCH: Church agents defended the Nine. "
		"RECONSTRUCTION: Both sides fought the same gunmen – and filed opposite reports.",
		"EVENT 06 · THE BLACKOUT — EUROCORP: The agent chose which district went dark. CHURCH: EuroCorp darkened the "
		"hospital. RECONSTRUCTION: Both reports were written before the choice was made. The grid had already scheduled it.",
		"EVENT 07 · C3 — EUROCORP: Harbinger was a Church weapon. CHURCH: The New Epoch was born to free mankind. "
		"RECONSTRUCTION: C3 wrote Harbinger. C3 also wrote the first prophecies. One building designed the cage and the "
		"key – and sold each to a different buyer.",
		"EVENT 08 · THE EXCHANGE — EUROCORP: The Church fired first. CHURCH: EuroCorp fired first. RECONSTRUCTION: A "
		"guided bystander fired first. A threat model gave his order. A prophecy engine gave the answer. No human decided.",
		"NOT A SECRET THIRD POWER. ONLY PEOPLE WHO BUILT SYSTEMS TO MAKE THEIR DECISIONS FOR THEM – AND CALLED IT SALVATION.",
		"EUROCORP: CONTROL THE MIND.   CHURCH: CONTROL THE SOUL.   BOTH: 'WE ARE DOING THIS FOR HUMANITY.'",
	]
	shots = [sh(far, None, t, zoom=140, yaw=20 + k * 25, pitch=72) for k, t in enumerate(timeline)]
	finale = [
		("DIRECTOR", "People need guidance."),
		("HIGH PRIEST", "People need faith."),
		("DR. MIRIAM VALE", "People need truth."),
		("DR. ANTON WEISS", "No."),
		("DR. ANTON WEISS", "People need the right to choose."),
		("AGENT", "And if they choose wrong?"),
		("DR. ANTON WEISS", "Then it's their life."),
		("CODEX", "For ninety-five years..."),
		("CODEX", "...you have asked the wrong question."),
		("CODEX", "Who should control humanity?"),
		("CODEX", "You should have asked..."),
		("CODEX", "WHO GAVE THEM THE RIGHT?"),
	]
	for k, (spk, text) in enumerate(finale):
		shots.append(sh(far, spk, text, zoom=260 + k * 20, yaw=200 + k * 4, pitch=88))
	shots.append(sh(far, None, "THE NEW EPOCH", zoom=600, yaw=260, pitch=89))
	shots.append(sh(far, None, "NO SYSTEM. NO DOCTRINE. NO MASTER.", zoom=600, yaw=262, pitch=89))
	shots.append(sh(far, "WHISPER", "Choose.", zoom=620, yaw=264, pitch=89))
	cid = m.cutscene("FINALE", shots, "final")
	m.rule("VICTORY", [C.obj(o3)], [A.wait(6), A.music(""), {"do": "cutscene", "cutscene": cid},
		A.win("END")])
	return m


MISSIONS = [ch01, ch02, ch03, ch04, ch05, ch06, ch07, ch08, ch09, ch10, ch11, ch12, ch13, ch14, ch15, ch16, ch17, ch18,
	ch19, ch20]
