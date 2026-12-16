"""Nach dem Stadtbau auf das fertige Szenario anwenden.

Selektoren nach Rolle, Regelname, Lage und Ziel statt nach laufenden Generator-IDs.
Damit lassen sich dieselben Änderungen auf die redaktionell bearbeiteten Karten anwenden.
"""
from copy import deepcopy
from math import dist
import re

from engine import A, C


def _next_id(d):
    occupied = {i.upper() for i in re.findall(r"'id': '([0-9A-Fa-f]{4})'", str(d))}
    return next(f"{i:04X}" for i in range(0xF100, 0xFFFF) if f"{i:04X}" not in occupied)


def _rule(d, name, when, actions, mode="all"):
    uid = _next_id(d)
    row = dict(id=uid, name=name, when=when, do=actions, enabled=True, mode=mode, once=True)
    d["rules"].append(row)
    return row


def _exclusive(rows, gate=None):
    """Erste gültige Wahl gewinnt, auch bei mehreren Ereignissen im gleichen Tick."""
    for r in rows:
        if gate:
            r["when"].insert(0, C.obj(gate))
        r["when"].append(C.flag("choice_locked", neg=True))
        r["do"].insert(0, A.flag("choice_locked"))


def _shop(d):
    # Keine zusätzlichen Gebäude, keine Änderungen an Etagen, Koordinaten oder Quest-Häusern.
    layout = d["city"]["layout"]
    start = d["squad"][0]["pos"][::2]
    used = {link[side].get("house") for kind in ("bridges", "tunnels")
            for link in layout[kind] for side in ("a", "b")}
    choices = [h for h in layout["houses"] if h["type"] in ("arkade", "nudelbar")
               and not h.get("faction") and h["id"] not in used]
    if choices:
        min(choices, key=lambda h: dist(start, h["p"]))["type"] = "armoury"


def _courier(d, goals, rules):
    # Auf dem Weg neben den Marktständen. Die alte Position lag im Stand.
    courier = next(u for u in d["units"] if u["id"] == "9E1D")
    courier["pos"] = [-20.0, 0.1, 51.0]
    courier["orders"][0]["steps"][2]["to"]["pos"] = courier["pos"][:]
    placed = goals[1]["id"]
    zone = goals[1]["when"][0]["zone"]
    goals[2]["text"] = "COVER THE COURIER · IF LOST, RETURN TO THE CHURCH"
    go = rules["COURIER GO"]
    go["do"].insert(0, A.timer("contact", 50, "COURIER CHECK-IN", show=False))
    go["when"] += [C.dead("9E1D", neg=True), C.flag("manual", neg=True)]
    normal = rules["BOMB SET"]
    normal["when"] += [C.obj(placed), C.flag("manual", neg=True), C.in_zone("9E1D", zone)]
    normal["do"][:0] = [A.flag("confirmed"), A.timer("contact", 0, op="stop")]
    # Eine zweite Chance kostet den Rückweg zur Kirche. Die Gegenwelle bleibt bestehen.
    _rule(d, "CONTACT LOST", [C.dead("9E1D"), C.timer("contact")],
          [A.flag("contact_lost")], "any")
    _rule(d, "CHANGE OF PLAN", [C.obj(placed), C.flag("contact_lost"), C.flag("confirmed", neg=True)],
          [A.flag("manual"), A.orders_stop("9E1D"), A.timer("contact", 0, op="stop"),
           A.msg("COURIER OFFLINE · Return to the church to send the evidence yourself.")])
    wave = [deepcopy(a) for a in normal["do"] if a["do"] in ("spawn", "move")]
    _rule(d, "SEND EVIDENCE", [C.flag("manual"), C.in_zone("any_agent", zone)],
          [A.flag("retaliation"), A.msg("EVIDENCE SENT · The Church is mobilising. Get to the jetty!")] + wave)


def _defence(d):
    # Aus den tatsächlichen Anmarschrichtungen der Karte, bezogen auf das Schutzobjekt.
    centre = d["zones"][0]["pos"]
    waves = [r for r in d["rules"] if r["name"].startswith("WAVE AT ")]
    for i, wave in enumerate(waves, 1):
        ids = next(a["units"] for a in wave["do"] if a["do"] == "spawn")
        point = next(u["pos"] for u in d["units"] if u["id"] == ids[0])
        x, z = point[0] - centre[0], point[2] - centre[2]
        side = ("NORTH" if z < 0 else "SOUTH") if abs(z) > abs(x)*0.45 else ""
        if abs(x) > abs(z)*0.45:
            side += "WEST" if x < 0 else "EAST"
        conditions = deepcopy(wave["when"])
        next(c for c in conditions if c["if"] == "time")["seconds"] -= 9
        _rule(d, f"APPROACH {i}", conditions, [A.msg(f"INCOMING {i}/{len(waves)} · {side} APPROACH")])
    timer = next((a for r in d["rules"] for a in r["do"] if a["do"] == "timer" and a["op"] == "start"), None)
    if timer:
        _rule(d, "LAST STRETCH", [C.time(timer["seconds"] - 30)],
              [A.msg("TRANSPORT IN 30s · Get Miriam ready to move." if timer["timer"] == "transport"
                     else "SUMMIT · 30 seconds left. Keep the board alive.")])


def _adjust_story(key, d):
    goals = d["objectives"]
    rules = {r["name"]: r for r in d["rules"]}
    # Pflichtinteraktionen bleiben auch bei Kollateralschäden erreichbar.
    switches = {c["object"] for g in goals+d["rules"] for c in g["when"] if c["if"] == "touched"}
    for obj in d["city"]["objects"]:
        if obj["id"] in switches:
            obj["indestructible"] = True

    if key in ("ec07", "ch07", "ec09", "ec15"):
        _defence(d)
    if key in ("ec05", "ec07", "ec15", "ch04", "ch07", "ec18", "ch20"):
        d["brief"]["armoury"]["escort_gear"] = "persuadertron_2" if key == "ec18" else "persuadertron"
    if key == "ec04":
        goals[1]["text"] = "VALE MUST DIE · KEEP THE POLICE OFF YOUR TRAIL"
    elif key == "ec05":
        # Der Runner prüft alle Ziele strikt nacheinander. Bonus nur als Regel.
        extra = goals.pop(2)
        assert extra["when"] == [C.all_dead()]
        _rule(d, "LAB SECURED", extra["when"],
              [A.heal(25), A.msg("LAB SECURED · Bonus medical aid restored up to 25% health.")])
        rescue, locks, delivery = goals
        core = delivery["when"][0]["item"]
        station = delivery["when"][0]["zone"]
        pickup = dict(id=extra["id"], text="COLLECT THE RESEARCH CORE ON THE GROUND FLOOR",
                      mode="all", when=[C.taken(core)])
        exit_lab = dict(id=_next_id(d), text="ESCORT TWO SCIENTISTS THROUGH EITHER EXIT",
                        mode="all", when=[C.counter("outside", 2)])
        locks["text"] = "ARM BOTH LOCKS ON THE FORECOURT"
        delivery["text"] = "BRING THE RESEARCH CORE TO THE S-BAHN"
        goals[:] = [pickup, exit_lab, locks, rescue, delivery]
        # Auch wer seitlich an den Schleusenzonen vorbeikommt, zählt genau einmal.
        for i in range(1, 4):
            outside = rules[f"OUTSIDE {i}"]
            outside["when"].append(C.in_zone(outside["when"][0]["who"], station))
        # Die Türen erst bei der Übergabe schließen. Ein verlorener Kern bleibt erreichbar.
        for side, label in (("A", "West"), ("B", "East")):
            r = rules["SEAL " + side]
            move = next(a for a in r["do"] if a["do"] == "move_object")
            rules["VICTORY"]["do"].insert(0, move)
            r["do"] = [r["do"][0], A.msg(label + " lock armed. Doors close on delivery.")]
        rules["SEALED"]["do"] = [A.msg("Both locks armed. Bring two scientists and the core to the S-Bahn.")]
        _rule(d, "LAB BONUS", [C.time(8)], [A.msg("Optional · Clear the lab for medical aid.")])
        d["brief"]["pages"][1]["text"] = ("Collect the core on the ground floor. Escort two scientists through either "
            "south exit, arm both consoles outside and continue to the S-Bahn. The locks close on delivery.")
    elif key == "ec06":
        _courier(d, goals, rules)
    elif key == "ec10":
        goals[0]["text"] = "STAY UNDERCOVER UNTIL PREACHER 9C1A IS DOWN"
    elif key == "ec13":
        _exclusive([rules["CHOSE NORTH"], rules["CHOSE SOUTH"]])
    elif key == "ec18":
        _rule(d, "DEACON LOST", [C.dead("6B2F"), C.objective_not(goals[0]["id"])],
              [A.fail("THE DEACON DIED BEFORE THE EXCHANGE · KEEP HIM SAFE UNTIL THE PLAZA")])
    elif key == "ch13":
        goals[0]["text"] = "WAIT FOR BLACKOUT OR RECRUIT TECHNICIAN 7EC0"
        goals[0]["when"].append(C.persuaded("7EC0"))
        dark = rules["DARK"]
        # Ohne vollendeten Auftrag bleibt der Strom an. Evakuierung trotzdem beginnen.
        moves = [a for a in dark["do"] if a["do"] == "move"]
        dark["when"].append(goals[0]["when"][0].copy())
        dark["when"].append(C.flag("early_evac", neg=True))
        _rule(d, "EARLY EVACUATION", [C.obj(goals[0]["id"]), dict(goals[0]["when"][0], **{"not":True})],
              [A.flag("early_evac"), A.msg("EVACUATE NOW · Escort four people to the shelter.")] + deepcopy(moves))
    elif key == "ch20":
        d["squad"][2]["weapons"].append("persuadertron")
        d["briefing"] = d["briefing"].replace("who walks beside you and says nothing at all",
                                               "who waits for you at the landing pad")
        d["brief"]["pages"][0]["text"] = ("Choose in the chamber. TRANSMIT at the uplink, DESTROY the core, "
            "or LISTEN by persuading Weiss at the landing pad and bringing him to the core. The first choice is final.")
        d["brief"]["dossiers"][0]["text"] = "Waiting at the landing pad. Persuade him to join you for the LISTEN ending."
        _rule(d, "WEISS AT PAD", [C.time(6), C.dead("0A17", neg=True)],
              [A.msg("LISTEN option · Persuade Weiss at the landing pad and escort him to the core.")])
        _exclusive([rules["CHOICE: "+s] for s in ("DESTROY", "LISTEN", "TRANSMIT")], goals[1]["id"])


def apply(key, data):
    """Einmal auf frisch erzeugte oder noch nicht angepasste Daten anwenden."""
    _adjust_story(key, data)
    if key in ("ec08", "ch12"):
        for row in data["units"] + data["zones"]:
            x, y, z = row["pos"]
            if -70 <= x <= -50 and -90 <= z <= -75 and y in (11.05, 14.05, 17.05):
                row["level"] = round((y - 8.05) / 3)
    _routes(key, data["city"]["layout"])
    _shop(data)
    return data


def _routes(key, layout):
    # Die tatsächlichen Höhen stammen aus dem Godot-Kartenbau. Ein Durchgang
    # darf maximal 30 cm Höhenversatz haben und braucht an beiden Enden Halt.
    houses = {h["id"]: h for h in layout["houses"]}
    by_pos = {tuple(h["p"]): h for h in houses.values()}
    for link in layout["bridges"] + layout["tunnels"]:
        if any(link[end].get("house") not in houses for end in ("a", "b")):
            continue
        a, b = [houses[link[end]["house"]] for end in ("a", "b")]
        points = {tuple(a["p"]), tuple(b["p"])}
        if key == "ch07" and points == {(-44.5, -42.5), (-15.5, -42.5)}:
            link["a"]["level"] = link["b"]["level"] = 3
        if key in ("ec20", "ch20") and abs(a["p"][0]) == 112 and abs(b["p"][0]) == 150:
            # Waagerecht in die Fassade einmünden, damit die Öffnung nicht die Ecke schneidet.
            sign = 1 if b["p"][0] > 0 else -1
            link["pts"] = [[sign*121, 0], [sign*126, 0], [sign*135, 20], [sign*140, 20]]
        if key in ("ec13", "ch13") and points == {(-36, -40), (-3, -40)}:
            link["a"]["house"] = by_pos[(-62.5, -30)]["id"]
            link["b"]["house"] = by_pos[(-36, -30)]["id"]
        if key == "ch08" and points == {(107, -15), (134, -15)}:
            link["a"]["house"] = by_pos[(108, 15)]["id"]
            link["b"]["house"] = by_pos[(137, 15)]["id"]
        if key == "ec02" and points == {(72, -76.5), (72.5, -43)}:
            west = by_pos[(37.5, -43)]
            west["basement"] = 1
            link["a"]["house"] = west["id"]
            link["b"]["house"] = by_pos[(72.5, -43)]["id"]
