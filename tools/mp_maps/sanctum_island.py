# sanctum_island.py – VERSUS-KARTE K11 SANCTUM ISLAND (Kartenstrang E4, 2026-11-23) → missions/mp/sanctum_island.json.
# Karte: tools/mp_maps/sanctum_island_map.py (handgebaut aus der Idee von ec19, nur feste Werte). Hier nur die Missionshülle für das
# Versus wie tycho_duel.py: keine Figuren, Zwischensequenzen, Ziele oder Regeln; keine Niederlage, keine Strafsätze, kein Lohn (das
# Versus zahlt über net_wallets); der Trupp der Datei steht auf den Startplätzen von Basis 0 (Nord). JAGD+LEBEN (2026-11-24), Auftrag
# „mehr Leben“ (Nutzer: „Ja, mehr Leben“): Stadt FULL als Vorgabe (mp.defaults.city "full"; CALM/OFF in MORE OPTIONS) – Passanten 1,0
# mit Dichte world.crowd 1,25 (Vorrat und Leute im Bild; CALM halbiert nur civilians/traffic), VERKEHR 1,0 (die freie Karte fährt über
# den Spurgraph, graph_traffic.gd – vorher 0 nach Prüferbefund 5: ~2 ms im Gefecht), Polizei an (ELIMINATION: kommt nur nach eigener
# Tat, Ruhekreise an den Basen). keep_life bleibt: die Werte stehen hier, engine._lively_world fasst sie nicht an.
# Die Kirche ist Zentrale über die Fraktionsfahne der Kathedrale
# (world.auto_hq aus). Danach die mp-Ebene v2 (wie tycho_duel.py, Format scripts/net/mp_layer.gd) mit festen Werten.
# VORBEDINGUNG (für E4, Prüferbefund 2): K11 erst freigeben, wenn FACTIONS: NEUTRAL gebaut ist – bis dahin behandelt die Kirche jede
# Seite nach ihrer Lobby-Fraktion. Die Datei trägt das als mp.requires ["factions_neutral"] (liest heute noch niemand).
# Aufruf vom Projektordner: python -B tools/mp_maps/sanctum_island.py  (-B: kein tools/mp_maps/__pycache__)
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "tools", "campaign"))   # engine, layout (Baukasten der Story-Missionen)
sys.path.insert(0, HERE)

import engine
import layout
import sanctum_island_map

KEY = "sanctum_island"
TITLE = "SANCTUM ISLAND"
BRIEFING = ("Two syndicates, one river and a cathedral in the middle. The Church does not take sides – until you give it a reason. "
	"Cross by the footbridges past the sanctuary, wade the shallows or take the long way over the outer bridges.")
STANDARD_KIT = ["uzi", "molecular_dissolver", "medikit"]   # wie das Kit STANDARD (nur Rückfall der Datei)
OUT = os.path.join(ROOT, "missions", "mp", KEY + ".json")

# mp-EBENE – feste Werte (x, z). Basis 0 = Nordufer, Basis 1 = Südufer (Spiegel z). Aufstellung wie engine.agents (1,6 m entlang x);
# Agent i der Südbasis ist das Spiegelbild von Agent i der Nordbasis. Blick zum Fluss: yaw = rotation.y in Grad, vorn ist −Z –
# also schaut yaw 180 nach +Z (Süden) und yaw 0 nach −Z (Norden).
BASE_N_START = [(-2.4, -162.0), (-0.8, -162.0), (0.8, -162.0), (2.4, -162.0)]
BASE_S_START = [(-2.4, 162.0), (-0.8, 162.0), (0.8, 162.0), (2.4, 162.0)]
BASE_N_YAW = 180.0
BASE_S_YAW = 0.0
BASE_N_PADS = [(-18.0, -167.0), (18.0, -167.0)]   # Startplatz hinter den Starts, neben dem Denkmal
BASE_S_PADS = [(-18.0, 167.0), (18.0, 167.0)]
# Marken. zone[0] ist die MITTE für den Kartenleser (map_reader._zone_of) – darum die Kathedralenstufen zuerst, dann die beiden
# Kaizonen am Westkai (TERRITORY A/C ab E9; Reihenfolge der Buchstaben legt E9 fest).
MARK_ZONES = [(36.0, 0.0), (-40.0, -74.0), (-40.0, 74.0)]
MARK_NORTH = (0.0, -32.0)                              # Nordufer der Insel (nur Marke)
MARK_DROPS = [(-35.0, 0.0), (75.5, 0.0), (-120.5, 0.0)]   # SUPPLY DROP D1 Kreuzgang, D2 Kapellenstufen, D3 innerer Gehweg Westbrücke
MARK_EVENTS = [(-120.5, 0.0), (-76.0, 0.0), (-35.0, 0.0), (75.5, 0.0), (120.5, 0.0)]   # CITY CONTRACTS EV1–EV5 (alle auf z = 0)
MARK_RADAR = (19.0, 0.0)                               # Hauptportal Ost der Kirchenzentrale (Aufzug zum Radar daneben)
SECTORS = {"origin": [-168.0, -186.0], "cell": [67.2, 74.4], "cols": "ABCDE", "rows": 5}   # Feld 336 × 372 m
Y0 = 0.1                     # wie engine.agents / Mission.points: 0,1 über dem Boden


def build():
	m = engine.Mission(KEY, "", 0, TITLE)
	m.handmade(sanctum_island_map.data())
	m.keep_life = True   # eigene Stadtwerte behalten (engine._lively_world)
	# JAGD+LEBEN (2026-11-24): volle Stadt – vorher {"civilians": 0.5, "traffic": 0.0} (CALM als Vorgabe)
	# JAGD+LEBEN (2026-11-24), Integration (Trupp TEST, Fensterlauf): FULL 1v1 hatte Bildzeit p95 66 ms (Host-Fenster p95 im Median 29,9; Stadtkrieg der bewaffneten
	# Straßenrollen ab GO+10 s an Basis 2). Benannter Hebel: Dichte world.crowd 1,25 -> 1,0 (vorher 154 Passanten). Reicht vermutlich nicht –
	# die Entscheidung über world.street_roles (wie STAR PLAZA auf 0) oder CALM als Vorgabe liegt bei den Nutzern (PRUEFUNG jagd_leben).
	# Orchestrator 2026-11-25 (Entscheidung nach PRUEFUNG jagd_leben): bewaffnete Strassenrollen wie STAR PLAZA auf 0 – Passanten und
	# Verkehr bleiben voll, aber kein Stadtkrieg ab GO+10 s mehr (der kostete Host-p95 29,9 ms und verhinderte jeden Agentenkontakt).
	m.world.update({"civilians": 1.0, "traffic": 1.0, "crowd": 1.0, "police": True,
		"street_roles": {"punk": 0.0, "soldier": 0.0, "zealot": 0.0, "priest": 0.0, "rival_agent": 0.0},
		"street_arms": "light"})
	m.agents(m.p("start_n"), [STANDARD_KIT], yaw=BASE_N_YAW)
	m.fail = []
	m.reward["credits"] = 0
	for k in list(m.reward["penalties"].keys()):
		m.reward["penalties"][k] = 0
	m.briefing_text = BRIEFING
	return m


def lifted(m, pts):
	"""Punkte (x, z) → [x, y, z] mit y = Y0 + Boden, genau wie engine._lift (die Karte hat kein Gelände: y = 0,1)."""
	heights = layout.heights_from(m.handmade_data.get("terrain", []))
	probe = {"units": [], "zones": [], "items": [], "squad": [{"pos": [float(x), Y0, float(z)]} for x, z in pts],
		"cutscenes": [], "city": {"objects": [], "props": []}, "editor": {"camera": {"pivot": [0.0, 0.0, 0.0]}}}
	if heights:
		m._lift(probe, heights)
	return [e["pos"] for e in probe["squad"]]


def mp_layer(m):
	def base(bid, starts, yaw, pads):
		return {"id": bid,
			"start": [{"pos": p, "yaw": yaw, "level": 0} for p in lifted(m, starts)],
			"pads": lifted(m, pads)}
	return {"v": 2,
		"players": {"min": 2, "max": 4},
		"bases": [base(1, BASE_N_START, BASE_N_YAW, BASE_N_PADS), base(2, BASE_S_START, BASE_S_YAW, BASE_S_PADS)],
		# 2v2 nur TOGETHER (2 Basen), 1v2/1v3 EQUAL: Trio zusammen auf der Gegenbasis (kein KEEP, kein FFA)
		"seating": {"1v1": [0, 1], "2v2": [0, 1], "1v2": [0, 1], "1v3": [0, 1], "rotate": True},
		"ffa": False,
		"modes": ["elimination"],   # E7: + "syndicate_war" (dann Vorgabe), E9: + "territory"
		"defaults": {"mode": "elimination", "time": 480, "city": "full"},   # JAGD+LEBEN (2026-11-24): vorher "calm"
		"markers": {"zone": lifted(m, MARK_ZONES), "case": [], "north": lifted(m, [MARK_NORTH]), "drop": lifted(m, MARK_DROPS),
			"events": lifted(m, MARK_EVENTS), "radar": lifted(m, [MARK_RADAR]), "sectors": SECTORS},
		"requires": ["factions_neutral"],
		"ai": {}}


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
