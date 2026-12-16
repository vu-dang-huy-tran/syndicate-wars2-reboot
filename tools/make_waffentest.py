# Baut missions/waffentest.json: kleine freie Karte, alle Waffen am Boden vor dem Trupp, Ziele dahinter.
# Aufruf: python tools/make_waffentest.py missions/waffentest.json
#
# 2026-10-19 (Remote-Explosive-Probelauf, Autobombe – Nutzer: „so könnte ich eine trigger explossive hinter einem auto
# verstecken, sobald ein npc einsteigt könnte ich den dann in die luft jagen“):
#   - LEERES INVENTAR: squad.weapons [] heißt im Missionsformat „alles wie im freien Spiel“ – agent.set_loadout ruft dann
#     ensure_inventory, und das füllt das Raster mit dem KATALOG-KIT (leicht nach schwer, was passt; catalog_kit). Darum waren
#     die Agenten voll und jedes Aufheben scheiterte mit NO ROOM IN INVENTORY. Eine ausdrücklich leere Ausrüstung kennt das
#     Format nicht; jeder Agent bekommt deshalb nur ein Medikit (Gürtel, belegt kein Rasterfeld) – Hand und Raster sind leer.
#   - AUTOS: Die alte 140-m-Straße (Sackgasse hinter den Zielen) gab mit world.traffic 1,0 nur 1 fahrenden + 1 abgestellten
#     Wagen (RoadGraph.scaled_counts: fahrend Spur-km · 4,8, abgestellt Parkreihen-km · 3,3, nur in der größten Komponente).
#     Jetzt eine RINGSTRASSE um das ganze Gelände (220 x 105 m, Ecken auf den Mindestradius ausgerundet) mit zwei T-Kreuzungen
#     und je einer Stichstraße nach außen – die Kreuzungen verbinden beide Fahrtrichtungen zu EINER Komponente (ein reiner Ring
#     ohne Kreuzung zerfiele in zwei, dann gäbe es nur eine Fahrtrichtung und eine Parkreihe). Nachgerechnet mit RoadGeometry +
#     RoadGraph (headless, nur Daten): 1,28 Spur-km, 1,22 Parkreihen-km, eine Komponente -> 6 fahrende, 4 abgestellte Wagen.
#     Nordseite 37 m hinter dem Trupp, Südseite 34 m hinter der Miliz, Osten/Westen ~70 m neben Miliz und Häusern: Querschläger
#     auf die Ziele treffen keine Wagen. Laternen alle 40 m (statt 24: weniger Lichter auf dem Ring). Die Editor-Ampel meldet an
#     den beiden Südecken GELB „TIGHT CURVE (R 9 M)“ (die Nordecken mit demselben Radius nicht) – nur ein Hinweis.
# 2026-10-21 (Straßenumbau): Ring jetzt 9 m Fahrbahn / 5,5 m Gehweg (vorher 6 / 3,5) und layout.road_v = 2, wie
#   tools/migrate_roads.py die alte Datei umgerechnet hat. Der Ring liegt weit genug von Trupp, Zielen und Häusern.
import json
import sys

out = sys.argv[1]

ROWS = [
    # früh
    ["uzi", "minigun", "flamer", "knockout_gas", "psycho_gas", "high_explosive", "persuadertron", "razor_wire",
     "disrupter", "medikit"],
    # mitte (remote_explosive 2026-10-19 neben der Ion Mine: Haftbombe mit Fernzünder – 11 Stück, x -8,5 … 8,5, frei von den
    # Laternen bei ±9,5 / ±4,5)
    ["long_range_rifle", "repulsor_rifle", "electron_mace", "pulse_laser", "launcher", "ion_mine", "remote_explosive",
     "nuclear_grenade", "clone_shield", "cerberus_iff", "molecular_dissolver"],
    # spät
    ["plasma_lance", "graviton_gun", "satelite_rain", "trigger_wire", "persuadertron_2", "chromotap", "stasis_field",
     "displacertron", "auto_medikit"],
]

SPACING = 1.7
ROW_Z = [5.2, 3.2, 1.2]

items = []
n = 0
for r, row in enumerate(ROWS):
    x0 = -SPACING * (len(row) - 1) / 2.0
    for i, weapon in enumerate(row):
        n += 1
        items.append({"id": "W%03d" % n, "weapon": weapon, "pos": [round(x0 + i * SPACING, 2), 0.1, ROW_Z[r]],
                      "level": 0, "spawn": "start"})


def unit(uid, role, team, weapon, x, z, yaw, behavior="guard", health=1.0, alert=22.0):
    return {"id": uid, "kind": "person", "role": role, "weapon": weapon, "pos": [x, 0.1, z], "level": 0, "yaw": yaw,
            "team": team, "behavior": behavior, "alert": alert, "health": health, "spawn": "start",
            "patrol": {"mode": "loop", "run": False, "points": []}, "access": [], "breaks": False}


units = []
# Zielreihe 1: Zivilisten (Persuadertron, Clone Shield, MD-9, Chromotap, Gas)
for k, x in enumerate([-9.0, -4.5, 0.0, 4.5, 9.0]):
    units.append(unit("C%03d" % (k + 1), "civilian", "civilian", "", x, -14.0, 0.0))
# Zielreihe 2: unbewaffnete Soldaten (schießen nicht zurück)
for k, x in enumerate([-7.0, 0.0, 7.0]):
    units.append(unit("S%03d" % (k + 1), "soldier", "hostile", "", x, -22.0, 0.0, health=2.0, alert=6.0))
# Gefecht im Osten: bewaffnete Miliz (Cerberus IFF, Schießereien), 40 m entfernt
for k, (x, z) in enumerate([(38.0, -18.0), (42.0, -22.0), (36.0, -26.0)]):
    units.append(unit("M%03d" % (k + 1), "soldier", "hostile", "uzi", x, z, 270.0, health=1.5))

squad = []
for x in [-2.4, -0.8, 0.8, 2.4]:
    # ["medikit"] statt []: leeres Raster, leere Hand (siehe Kopf – [] wäre das volle Katalog-Kit)
    squad.append({"pos": [x, 0.1, 8.5], "level": 0, "yaw": 0.0, "weapons": ["medikit"], "disguise": "", "disguise_unit": "",
                  "disguise_seconds": 0.0})


def road(rid, a, b, pts, sharp=(), seed=212366948):
    return {"id": rid, "a": a, "b": b, "pts": pts, "sharp": list(sharp), "preset": "street", "w": 9.0, "lanes": [1, 1],
            "walk": [5.5, 5.5], "lamps": 40.0, "cross": [1, 1], "marks": True, "seed": seed}


# RINGSTRASSE (siehe Kopf): Kreuzung N001 im Norden, N002 im Süden, Stichstraßen nach außen zu N003 / N004.
RING_X = 110.0
RING_N = 45.0
RING_S = -60.0
NODES = [{"id": "N001", "p": [0.0, RING_N]}, {"id": "N002", "p": [0.0, RING_S]},
         {"id": "N003", "p": [0.0, RING_N + 40.0]}, {"id": "N004", "p": [0.0, RING_S - 35.0]}]
ROADS = [
    road("R001", "N001", "N002", [[-RING_X, RING_N], [-RING_X, RING_S]], sharp=[0, 1], seed=212366948),   # West
    road("R002", "N002", "N001", [[RING_X, RING_S], [RING_X, RING_N]], sharp=[0, 1], seed=1093450117),    # Ost
    road("R003", "N001", "N003", [], seed=588143021),     # Stich nach Norden
    road("R004", "N002", "N004", [], seed=1720946983),    # Stich nach Süden
]


def house(hid, x, z, yaw, w, d, seed):
    return {"id": hid, "p": [x, z], "yaw": yaw, "size": [w, 0.0, d], "type": "", "door": {"side": 0, "off": 0.0},
            "roof": "auto", "faction": "", "district": "", "seed": seed, "anchor": {}}


# Licht: Laternen an der Waffenablage und bei den Zielen (die Karte ist Nacht), dazu loser Müll und Möbel als Ziele für
# Repulsor, Graviton und Explosionen
PROP_SPOTS = [
    ("street_light", -4.5, -0.8), ("street_light", 4.5, -0.8), ("street_light", -9.5, 6.5), ("street_light", 9.5, 6.5),
    ("street_light", 0.0, 11.0), ("street_light", 0.0, -16.5),
    ("street_light", -13.0, -18.0), ("street_light", 13.0, -18.0),
    ("crate", -4.5, -27.0), ("crate", -3.6, -27.4), ("bin", 3.8, -27.0), ("bin", 4.6, -26.4), ("bag", 15.0, -12.0),
    ("bag", 15.8, -11.2), ("crate", -16.0, -12.0), ("bench", -15.0, -6.0), ("vending", 16.5, -6.0), ("ad_column", -18.0, -20.0),
]
props = []
for k, (kind, x, z) in enumerate(PROP_SPOTS):
    props.append({"id": "P%03d" % (k + 1), "kind": kind, "pos": [x, 0.0, z], "yaw": 0.0, "spawn": "start"})

mission = {
    "format": "sw2-mission",
    "version": 2,
    "title": "WEAPON TEST RANGE",
    "briefing": "Every weapon and gadget lies on the ground in front of the squad - click one to pick it up. "
                "Targets: a row of civilians, unarmed soldiers behind them and a live militia squad to the east. "
                "Two buildings to the west can be blown apart. Cars drive on the ring road around the range, "
                "a few are parked at the curb.",
    "player_faction": "eurocorp",
    "campaign": "",
    "campaign_order": 1,
    "world_city": "",
    "city": {
        "blocks": {}, "props": props, "removed": [], "objects": [], "streets": {}, "terrain": {}, "surface": {},
        "base": "freeform",
        "layout": {
            "v": 1,
            # Straßenstand 2 (CityModel.ROAD_V, Straßenumbau 2026-10-21): 9 m Fahrbahn / 5,5 m Gehweg wie oben – ohne Marke
            # hielte tools/migrate_roads.py die Karte für alt
            "road_v": 2,
            "map": {"size": 990.0, "ground": "concrete"},
            "nodes": NODES,
            "roads": ROADS,
            "houses": [house("H001", -34.0, -12.0, 0.0, 10.0, 12.0, 41711), house("H002", -34.0, 10.0, 0.0, 9.0, 9.0, 90233)],
            "faces": [], "lots": [], "landmarks": [], "plazas": [], "skywalks": [],
            "districts": {"cell": 11, "size": 90, "encoding": "u8-deflate-b64",
                          "keys": ["zentrum", "finanz", "vergnuegen", "regierung", "industrie", "sport", "slums", "tempel",
                                   "wohnen"], "data": ""},
        },
    },
    "world": {"civilians": 0.0, "traffic": 1.0, "police": False},
    "squad": squad,
    "units": units,
    "items": items,
    "zones": [],
    "cutscenes": [],
    "objectives": [],
    "fail": [{"if": "agents_dead", "not": False}],
    "rules": [],
    "editor": {"camera": {"pivot": [0.0, 0.1, -6.0], "yaw": 0.0, "pitch": 60.0, "distance": 70.0}},
}

with open(out, "w", encoding="utf-8", newline="\n") as f:
    f.write(json.dumps(mission, indent="\t", ensure_ascii=False) + "\n")
print(len(items), "Waffen,", len(units), "Figuren")
