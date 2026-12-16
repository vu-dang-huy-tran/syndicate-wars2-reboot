# drop_yard.py – ONSLAUGHT-KARTE DROP YARD (ONSLAUGHT (2026-11-24)) → missions/mp/drop_yard.json.
# Karte: tools/mp_maps/drop_yard_map.py (handgebaut, nur feste Werte). Hier nur die Missionshülle wie star_plaza.py: keine Figuren,
# Zwischensequenzen, Ziele, Regeln oder Einheiten; keine Niederlage, keine Strafsätze, kein Lohn (der Modus zahlt selbst). Stadt OFF
# (VERTRAG ONSLAUGHT E10): keine Passanten, kein Verkehr, keine Polizei, keine bewaffneten Straßenrollen, keine Zentralen – die Wellen
# sind die einzigen Gegner. Der Trupp der Datei steht als 2×2-Block (1,6 m) um den rally, Blick Nord, mit dem Modus-Kit
# Long Range Rifle + Medikit (im Spiel kommt das Kit aus START).
# JAGD+LEBEN (2026-11-24), Auftrag „mehr Leben“ (3) (Nutzer: „Ja, mehr Leben“): HAFENLEUTE beleben Hof und Kai zwischen den Wellen –
# Passanten über die Kartendaten (world.civilians/crowd), weiter OHNE Polizei, Verkehr, bewaffnete Rollen und Fahndung (Modus). Alle
# Straßenleute sind Zivilisten (street_roles doctor 0); world.street_people (crowd_spawner.gd): 70 % in Arbeitskleidung (Look
# "technician"), JEDER trägt die Meta "dock_worker" (daran erkennt der Wellenmodus sie – Fliehen bei Wellenbeginn baut Trupp JAGD),
# geboren wird niemand in den Toren, am Boss-Einstieg und auf den Landeplätzen der Wellen (avoid). Dazu Szenen in drop_yard_map.SCENES
# (Feuerfass, Nudelstand). mp.defaults.city bleibt "off" (Regelstufe: keine Stadtpolizei; ONSLAUGHT hat keine CITY-Wahl).
# Danach die mp-Ebene v2 NUR nach VERTRAG 15 S1: players 1–4, modes ["onslaught"], 4 Basen = Trupp-Plätze + main.NET_COOP_OFFSETS[i]
# (nur Format/Skizze – die Sitzung setzt Koop-Trupps über die Offsets), seating {}, ffa false, ai.marks, und der Block "onslaught"
# (rally, Tore mit from_wave, Boss-Einstieg, Anflugzentren der Gegner-Shuttles, Kistenpunkte). KEINE markers/entries/tier.
# Alle Punkte auf y = Geländehöhe + 0,1 (lifted wie engine._lift). Prüfung + Planbild 02: scratchpad onslaught/karte/bau/check.py.
# Aufruf vom Projektordner: python -I -B tools/mp_maps/drop_yard.py  (-B: kein tools/mp_maps/__pycache__)
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "tools", "campaign"))   # engine, layout (Baukasten der Story-Missionen)
sys.path.insert(0, HERE)

import engine
import layout
import drop_yard_map

KEY = "drop_yard"
TITLE = "DROP YARD"
BRIEFING = ("A night-shift cargo port on the canal. Hold the control yard while they come – by dropship onto the pads, through the "
	"freight gate, up the neon strip and across the bridge. Supply crates land where it hurts.")
KIT = ["long_range_rifle", "medikit"]   # Modus-Kit (VERTRAG E5) – nur Rückfall der Datei, im Spiel aus START
OUT = os.path.join(ROOT, "missions", "mp", KEY + ".json")
Y0 = 0.1                     # wie engine.agents / Mission.points: 0,1 über dem Boden
LIFE_SEED = 241124           # fest (gleiche Hafenleute bei jedem Start; JAGD+LEBEN 2026-11-24: jetzt mit Passanten)

# S1 – feste Werte (x, z). x nach Osten, z nach SÜDEN (Norden = −z).
RALLY = (0.0, 0.0)           # THE HOLD: Mitte des Leitstand-Hofs
# Trupp: 2×2-Block 1,6 m um den rally, yaw 0 = Blick Nord (rotation.y in Grad, vorn = −Z)
SQUAD = [(-0.8, -0.8), (0.8, -0.8), (-0.8, 0.8), (0.8, 0.8)]
SQUAD_YAW = 0.0
COOP_OFFSETS = [(0.0, 0.0), (3.2, 0.0), (-3.2, 0.0), (0.0, 3.2)]   # = main.NET_COOP_OFFSETS (x, z)
# Tore der Fußtrupps (Gehweg/Boden mit NavMesh, ≥ 55 m vom rally, nie Fahrbahnmitte), from_wave = erste Welle mit diesem Tor
GATES = [
	{"id": "N1", "pos": (-44.0, -90.0), "from_wave": 1},    # Hangarlücke West (zwischen hangar_w und terminal)
	{"id": "N2", "pos": (44.0, -90.0), "from_wave": 1},     # Hangarlücke Ost (zwischen freight und hangar_e)
	{"id": "E", "pos": (94.0, 6.0), "from_wave": 1},        # Aufmarschhof vor dem Frachttor (Weg durchs Tor und die Schlucht)
	{"id": "S", "pos": (6.5, 95.0), "from_wave": 2},        # Südende der Neonmeile, Gehweg am Wendehammer (nicht Fahrbahnmitte)
	{"id": "W", "pos": (-108.3, -6.0), "from_wave": 3},     # Kai West, Gehweg gegenüber der Brückeneinmündung (über die Brücke)
	{"id": "M", "pos": (-46.0, 54.0), "from_wave": 5},      # vor dem Mund der Metro-Röhre (Flanke, Überraschung ab Welle 5)
]
# Spinnen-Einstieg: Vorfeld des Landefelds, ≥ 10 m frei rundum (Shuttle-Nase z −88,4 -> 14,4 m; Poller nach z −62 versetzt)
BOSS_GATES = [{"id": "N", "pos": (0.0, -74.0)}]
# Anflugzentren der Gegner-Shuttles (Beampunkt auf dem Ring 9–17 m), 30–80 m vom rally
PADS = [
	(-40.0, -68.0),   # PAD A (Landeplatte West)
	(40.0, -68.0),    # PAD B (Landeplatte Ost)
	(48.0, 18.0),     # PAD C – Tanklager-Hof südlich der Schluchtmündung (51 m, Ring 94 % frei)
	(-40.0, 40.0),    # PAD D – Metro-Platz Nord (57 m, Ring 96 % frei)
]
# Kistenpunkte (Anflugzentren, Ring 9–17 m frei, Punkt selbst begehbar), 25–45 m vom rally, je in einem anderen Sektor
CRATES = [
	{"id": "C1", "pos": (0.0, -42.0)},    # N  – Nordarm zwischen den Strahlwänden
	{"id": "C2", "pos": (28.0, 4.0)},     # E  – Ostarm vor der Schluchtmündung
	{"id": "C3", "pos": (6.0, 26.0)},     # S  – Südarm vor den Bäumen
	{"id": "C4", "pos": (-38.0, 8.0)},    # W  – Westarm vor der Kantine
	{"id": "C5", "pos": (-24.0, 37.0)},   # SW – zwischen Kantine und Neonmeile, Richtung Metro
]
# Freiwillige Marken für die spätere CPU-Methode WELLE (Format e4 5.2): Turmdach 4 Etagen = 12 m (VERTRAG 18.1)
AI_MARKS = [
	("OVERWATCH", (-20.0, 12.1, -20.0)), ("OVERWATCH", (22.0, 6.1, -22.0)),
	("CHOKE", (-89.0, None, -6.0)), ("CHOKE", (82.0, None, 6.0)), ("CHOKE", (60.0, None, 6.0)), ("CHOKE", (0.0, None, 50.0)),
	("HOLD", (0.0, None, 0.0)), ("AVOID", (-89.0, None, -60.0)),
]


# JAGD+LEBEN (2026-11-24) – HAFENLEUTE (crowd_spawner.street_people): Anteil Arbeitskleidung, Meta, Kreise ohne Geburt (x, z, r) um
# die Tore der Fußtrupps (20 m; Metro 18 m), den Boss-Einstieg (16 m) und die Anflugzentren der Gegner-Shuttles (17 m = Beamring).
CIVILIANS = 1.0
CROWD = 1.0
WORKER_LOOK = "technician"   # HumanoidBuilder.LOOK_TECHNICIAN – „Line Tech“-Arbeitskleidung (vorhandenes Mittel, kein neues Modell)
WORKER_SHARE = 0.7
WORKER_TAG = "dock_worker"
AVOID_GATE_M = 20.0
AVOID_METRO_M = 18.0
AVOID_BOSS_M = 16.0
AVOID_PAD_M = 17.0


def street_people():
	avoid = []
	for g in GATES:
		r = AVOID_METRO_M if g["id"] == "M" else AVOID_GATE_M
		avoid.append([g["pos"][0], g["pos"][1], r])
	for g in BOSS_GATES:
		avoid.append([g["pos"][0], g["pos"][1], AVOID_BOSS_M])
	for x, z in PADS:
		avoid.append([x, z, AVOID_PAD_M])
	return {"look": WORKER_LOOK, "share": WORKER_SHARE, "tag": WORKER_TAG, "avoid": avoid}


def squad_points():
	return [(RALLY[0] + x, RALLY[1] + z) for x, z in SQUAD]


def build():
	m = engine.Mission(KEY, "", 0, TITLE)
	m.handmade(drop_yard_map.data())
	# Stadt ohne Polizei/Verkehr/Bewaffnete, aber mit Hafenleuten (JAGD+LEBEN 2026-11-24; vorher civilians 0). keep_life: sonst setzt
	# engine._lively_world Passanten und Verkehr auf 1,0 (wie STAR PLAZA)
	m.keep_life = True
	m.world.update({"civilians": CIVILIANS, "crowd": CROWD, "traffic": 0.0, "police": False, "auto_hq": False, "life_seed": LIFE_SEED,
		"street_roles": {"punk": 0.0, "soldier": 0.0, "zealot": 0.0, "priest": 0.0, "rival_agent": 0.0, "doctor": 0.0},
		"street_people": street_people()})
	m.squad = [{"pos": p, "level": 0, "yaw": SQUAD_YAW, "weapons": list(KIT), "disguise": "", "disguise_unit": "",
		"disguise_seconds": 0.0} for p in lifted(m, squad_points())]
	m.camera["pivot"] = [RALLY[0], 0.0, RALLY[1]]
	m.fail = []
	m.reward["credits"] = 0
	for k in list(m.reward["penalties"].keys()):
		m.reward["penalties"][k] = 0
	m.briefing_text = BRIEFING
	return m


def lifted(m, pts):
	"""Punkte (x, z) → [x, y, z] mit y = Y0 + Boden, genau wie engine._lift (Hausfläche der Schlüsselhäuser, sonst Gelände)."""
	heights = layout.heights_from(m.handmade_data.get("terrain", []))
	probe = {"units": [], "zones": [], "items": [], "squad": [{"pos": [float(x), Y0, float(z)]} for x, z in pts],
		"cutscenes": [], "city": {"objects": [], "props": []}, "editor": {"camera": {"pivot": [0.0, 0.0, 0.0]}}}
	if heights:
		m._lift(probe, heights)
	return [[round(e["pos"][0], 3), round(e["pos"][1], 3), round(e["pos"][2], 3)] for e in probe["squad"]]


def mp_layer(m):
	sq = squad_points()
	bases = []
	for i, (ox, oz) in enumerate(COOP_OFFSETS):
		bases.append({"id": i + 1, "side": "HOLD",
			"start": [{"pos": p, "yaw": SQUAD_YAW, "level": 0} for p in lifted(m, [(x + ox, z + oz) for x, z in sq])],
			"pads": []})
	marks = []
	for kind, (x, y, z) in AI_MARKS:
		pos = lifted(m, [(x, z)])[0] if y is None else [x, y, z]
		marks.append({"kind": kind, "pos": pos})
	return {"v": 2,
		"players": {"min": 1, "max": 4},
		"bases": bases,
		"seating": {},
		"ffa": False,
		"modes": ["onslaught"],
		"defaults": {"mode": "onslaught", "time": 0, "city": "off"},
		"ai": {"marks": marks},
		"onslaught": {"v": 1,
			"rally": lifted(m, [RALLY])[0],
			"gates": [{"id": g["id"], "pos": lifted(m, [g["pos"]])[0], "from_wave": g["from_wave"]} for g in GATES],
			"boss_gates": [{"id": g["id"], "pos": lifted(m, [g["pos"]])[0]} for g in BOSS_GATES],
			"pads": lifted(m, PADS),
			"crates": [{"id": c["id"], "pos": lifted(m, [c["pos"]])[0]} for c in CRATES]}}


def main():
	m = build()
	out = m.to_json()
	out["mp"] = mp_layer(m)
	os.makedirs(os.path.dirname(OUT), exist_ok=True)
	with open(OUT, "w", encoding="utf-8", newline="\n") as f:   # wie engine.write_mission
		json.dump(out, f, ensure_ascii=False, indent="\t")
	print(OUT)


if __name__ == "__main__":
	main()
