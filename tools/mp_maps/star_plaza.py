# star_plaza.py – VERSUS-KARTE STAR PLAZA (K9, Kartenstrang E4, 2026-11-23) → missions/mp/star_plaza.json.
# Karte: tools/mp_maps/star_plaza_map.py (handgebaut aus ec09, nur feste Werte, D4-symmetrisch). Hier nur die Missionshülle
# für das Versus (wie tycho_duel.py): keine Figuren, Zwischensequenzen, Ziele oder Regeln; keine Niederlage, keine Strafsätze,
# kein Lohn (das Versus zahlt über net_wallets); der Trupp der Datei steht auf Basis 0 (NW, Kit STANDARD – das Kit kommt im
# Netz aus START). KEINE bewaffneten Passanten außer der Polizei (world.street_roles wie ec01 – sonst wären Punks/Miliz/Church/fremde
# Agenten eine ungleiche dritte Partei an den Nähten). JAGD+LEBEN (2026-11-24), Auftrag „mehr Leben“ (Nutzer: „Ja, mehr Leben“): sonst
# volle Stadt – Vorgabe FULL (mp.defaults.city "full"; CALM/OFF in MORE OPTIONS): Passanten 1,0, Verkehr 1,0 (die freie Karte fährt
# über den Spurgraph, graph_traffic.gd), Polizei an. Dichte world.crowd bleibt 1,0: Mit 4 Seiten wird FULL sichtbar zu CALM
# (TXT_CITY_CALM_4), und CALM halbiert nur civilians/traffic – eine Dichte > 1 machte das FFA4 dichter als bisher (p95 dort 17,2 ms).
# Vorher: CALM als Vorgabe, Passanten 0,5, Verkehr 0.
# Danach die mp-Ebene v2 (mp_layer.gd): 4 Basen in den Ecken, Sitzpläne, Marken – Höhen wie engine._lift auf das Gelände.
# Aufruf vom Projektordner: python -B tools/mp_maps/star_plaza.py  (-B: kein tools/mp_maps/__pycache__)
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "tools", "campaign"))   # engine, layout (Baukasten der Story-Missionen)
sys.path.insert(0, HERE)

import engine
import layout
import star_plaza_map

KEY = "star_plaza"
TITLE = "STAR PLAZA"
BRIEFING = ("Four streets, one ring, four syndicates. The quarters only meet on the plaza – unless you wade through the "
	"garden ponds or take the tunnels.")
STANDARD_KIT = ["uzi", "molecular_dissolver", "medikit"]   # wie VersusRules.STANDARD_KIT (nur Rückfall der Datei)
OUT = os.path.join(ROOT, "missions", "mp", KEY + ".json")
Y0 = 0.1                     # wie engine.agents / Mission.points: 0,1 über dem Boden

# mp-EBENE – feste Werte (x, z). Basen im Uhrzeigersinn (Index 0..3 = NW, NE, SE, SW); Agent i jeder Basis ist das um 90°
# gedrehte Bild von Agent i der Basis 0 (Reihe 1,6 m quer zum Blick, Mitte (±126|±126)). yaw = rotation.y in Grad, vorn = −Z:
# −135 schaut von NW zur Mitte. Pads: 9 m hinter der Startmitte, ±5 m quer.
BASES = [
	{"id": 1, "side": "NW", "yaw": -135.0,
		"start": [(-127.7, -124.3), (-126.57, -125.43), (-125.43, -126.57), (-124.3, -127.7)],
		"pads": [(-128.83, -135.9), (-135.9, -128.83)], "drop": (-118.0, -118.0)},
	{"id": 2, "side": "NE", "yaw": 135.0,
		"start": [(124.3, -127.7), (125.43, -126.57), (126.57, -125.43), (127.7, -124.3)],
		"pads": [(135.9, -128.83), (128.83, -135.9)], "drop": (118.0, -118.0)},
	{"id": 3, "side": "SE", "yaw": 45.0,
		"start": [(127.7, 124.3), (126.57, 125.43), (125.43, 126.57), (124.3, 127.7)],
		"pads": [(128.83, 135.9), (135.9, 128.83)], "drop": (118.0, 118.0)},
	{"id": 4, "side": "SW", "yaw": -45.0,
		"start": [(-124.3, 127.7), (-125.43, 126.57), (-126.57, 125.43), (-127.7, 124.3)],
		"pads": [(-135.9, 128.83), (-128.83, 135.9)], "drop": (-118.0, 118.0)},
]
# Sitzpläne (Basis-Indizes in Team-Reihenfolge; net_session dreht beim REMATCH um _base_turn weiter):
# 1v1/2v2/1v2/1v3 diagonal NW gegen SE (Punktspiegel, exakt) · FFA4 alle vier Ecken (D4, exakt) · FFA3 NW/NE/SE und 1v1v2
# NW/SE/NE: Falle „Platz zwischen zwei Feuern“ (NE) – Ausgleich nur über die Drehung der Serie; eine Serie endet bei 2 Siegen,
# „jeder spielt jeden Sitz“ gilt dann nicht sicher (für E4: feste 3 Spiele oder Ausgleich, BERICHT.md). Kein KEEP.
SEATING = {"1v1": [0, 2], "2v2": [0, 2], "1v2": [0, 2], "1v3": [0, 2], "1v1v2": [0, 2, 1], "ffa3": [0, 1, 2],
	"ffa4": [0, 1, 2, 3], "rotate": True}
# Marken: CENTER und DATA-HEIST-Kern frei auf (0|0) (die Säule der Mitte ist weg, 8 Statuen stehen r 9 darum); Torplätze r 75
# (150 m auseinander, KONZEPT 8.1); Abgabe je Basis (Index = Basis).
MARK_CENTER = (0.0, 0.0)
MARK_GATES = [(0.0, -75.0), (75.0, 0.0), (0.0, 75.0), (-75.0, 0.0)]

# Gleicher Haus-seed je Spiegelgruppe (8 Häuser): Der Würfel des Hauses (house_builder: CityModel.rng_for(seed)) zieht Aufbau,
# Werbetafel und Fassadendetails – mit demselben seed fallen zumindest Aufbau und Aufbaumaß je Gruppe gleich (Zug nach Höhe
# und Fassade); was danach je Front gezogen wird, hängt an der Lage der Fronten zur Kamera (VISIBLE_SIDES) und kann trotzdem
# abweichen – Ladelauf 23.11.: Werbetafel/Dach bei SP2 und RH je Bild verschieden (BERICHT.md 5.3, für E4). Schlüssel = Hausmitte
# im Achtel NNW.
GROUP_SEEDS = {
	(-6.95, -97.0): 40961,    # SP1 Torhaus
	(-6.95, -114.0): 52733,   # SP2 Nahtturm
	(-23.0, -80.0): 31307,    # RH Ringwarte
	(-48.0, -82.0): 77141,    # GT Torturm
	(-36.0, -104.0): 18919,   # T Tunnelhaus
	(-76.0, -108.0): 63527,   # MT Mittelturm
	(-88.0, -134.0): 24593,   # EH1 Rahmenhaus
	(-58.0, -131.5): 85213,   # EH2 Randhaus
}


def octant_key(x, z):
	"""Hausmitte über D4 ins Achtel NNW (z ≤ x ≤ 0) abbilden – liefert den Schlüssel von GROUP_SEEDS."""
	for mirror in (False, True):
		px, pz = (z, x) if mirror else (x, z)
		for _ in range(4):
			if pz <= px + 1e-6 and px <= 1e-6:
				key = (round(px, 2), round(pz, 2))
				if key in GROUP_SEEDS:
					return key
			px, pz = pz, -px          # Drehung zurück (−90°)
	return None


def build():
	m = engine.Mission(KEY, "", 0, TITLE)
	m.handmade(star_plaza_map.data())
	# JAGD+LEBEN (2026-11-24): volle Stadt (vorher CALM: Passanten 0,5, Verkehr 0), Polizei an, bewaffnete Rollen 0. keep_life: eigene
	# Werte behalten (engine._lively_world fasst sie dann nicht an)
	m.keep_life = True
	# JAGD+LEBEN (2026-11-24), Integration (Trupp TEST, Fensterlauf): FFA4 (Regel CALM) Bildzeit p95 17,65 ms > 16,7. Benannter Hebel:
	# world.traffic 1,0 -> 0,5 (FULL 0,5, CALM 0,25). Schon ohne Verkehr lag das FFA4 bei 17,2 ms (PRUEFUNG BTS) – der Rest kommt aus den
	# späten Gefechten, nicht aus der Stadt.
	m.world.update({"civilians": 1.0, "traffic": 0.5, "police": True,
		"street_roles": {"punk": 0.0, "soldier": 0.0, "zealot": 0.0, "priest": 0.0, "rival_agent": 0.0},
		"street_arms": "light"})
	for h in m.houses:
		key = octant_key(h["p"][0], h["p"][1])
		if key is None:
			raise SystemExit("Haus ohne Spiegelgruppe: %s" % (h["p"],))
		h["seed"] = GROUP_SEEDS[key]
	b0 = BASES[0]
	m.squad = [{"pos": [x, Y0, z], "level": 0, "yaw": b0["yaw"], "weapons": list(STANDARD_KIT), "disguise": "",
		"disguise_unit": "", "disguise_seconds": 0.0} for x, z in b0["start"]]
	m.camera["pivot"] = [-126.0, 0.0, -126.0]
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
	return [e["pos"] for e in probe["squad"]]


def mp_layer(m):
	def base(b):
		return {"id": b["id"], "side": b["side"],
			"start": [{"pos": p, "yaw": b["yaw"], "level": 0} for p in lifted(m, b["start"])],
			"pads": lifted(m, b["pads"])}
	return {"v": 2,
		"players": {"min": 2, "max": 4},
		"bases": [base(b) for b in BASES],
		"seating": SEATING,
		"ffa": True,
		"modes": ["elimination"],   # TERRITORY/DATA HEIST anhängen, sobald E7/E9 sie bauen (Zonen in BERICHT.md)
		"defaults": {"mode": "elimination", "time": 360, "city": "full"},   # JAGD+LEBEN (2026-11-24): vorher "calm"
		"markers": {"zone": lifted(m, [MARK_CENTER]), "case": lifted(m, [MARK_CENTER]), "gates": lifted(m, MARK_GATES),
			"drop": lifted(m, [b["drop"] for b in BASES])},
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
