# tycho_duel.py – VERSUS-KARTE TYCHO DUEL (Versus 0.9 (E1) (2026-11-22)) → missions/mp/tycho_duel.json.
# Karte: tools/mp_maps/tycho_duel_map.py (handgebaute Kopie von ec20, nur feste Werte). Hier nur die Missionshülle für das
# Versus (VERTRAG E1 Abschnitt 10, A24): keine Figuren, Türme, Zwischensequenzen, Ziele oder Regeln; luftlos, ohne Passanten,
# Verkehr und Polizei; keine Niederlage, keine Strafsätze, kein Lohn (das Versus zahlt über net_wallets); der Trupp der Datei
# steht auf den Startplätzen von Platz 1 (das Kit kommt im Netz aus START). Danach die mp-Ebene (VERTRAG 6.2) mit festen
# Werten, Höhen wie engine._lift auf das Gelände. PARTEIEN + GEFUEHL (E2) (2026-11-23): mp-Ebene v2 (mp_layer unten).
# Aufruf vom Projektordner: python -B tools/mp_maps/tycho_duel.py  (-B: kein tools/mp_maps/__pycache__)
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "tools", "campaign"))   # engine, layout, deco (Baukasten der Story-Missionen)
sys.path.insert(0, HERE)

import engine
import layout
import tycho_duel_map

KEY = "tycho_duel"
TITLE = "TYCHO DUEL"
BRIEFING = "Two syndicates, one lunar station. No police, no witnesses – only the squad that walks out."
STANDARD_KIT = ["uzi", "molecular_dissolver", "medikit"]   # wie VersusRules.STANDARD_KIT (nur Rückfall der Datei)
OUT = os.path.join(ROOT, "missions", "mp", KEY + ".json")

# mp-EBENE – feste Werte (x, z). Aufstellung wie engine.agents (Abstand 1,6 m entlang x, Blick zur Mitte). Platz 2 ist Agent
# für Agent das Spiegelbild von Platz 1 (x → −x, gleiche Reihenfolge) – so steht der erste Agent beider Seiten gleich weit
# hinten.
SLOT_1_START = [(-152.4, 62.0), (-150.8, 62.0), (-149.2, 62.0), (-147.6, 62.0)]   # pad_w (−150|62)
SLOT_2_START = [(152.4, 62.0), (150.8, 62.0), (149.2, 62.0), (147.6, 62.0)]       # pad_e (150|62)
# Versus 0.9 (E1) (2026-11-22, Integration): Blick zur Mitte. yaw = rotation.y in Grad (mission_runner._place_squad und
# main._place_net_versus_squads: deg_to_rad(yaw)); vorn ist −Z, also schaut yaw −90 nach +x. Vorher 90/−90 = von der Mitte weg.
SLOT_1_YAW = -90.0   # pad_w (x −150) schaut nach +x
SLOT_2_YAW = 90.0    # pad_e (x +150) schaut nach −x
# Pads (E3): je Seite 2 Punkte hinter dem Start, auf dem Landeplatz
SLOT_1_PADS = [(-160.0, 56.0), (-160.0, 68.0)]
SLOT_2_PADS = [(160.0, 56.0), (160.0, 68.0)]
MARK_ZONE = (0.0, 16.0)      # plaza
MARK_CASE = (0.0, -30.0)     # chamber
MARK_NORTH = (0.0, -140.0)   # nur Marke, nie Ziel (der Nordarm ist gestrichen)
Y0 = 0.1                     # wie engine.agents / Mission.points: 0,1 über dem Boden


def build():
	m = engine.Mission(KEY, "", 0, TITLE)
	m.handmade(tycho_duel_map.data())
	m.world.update({"civilians": 0.0, "traffic": 0.0, "police": False, "airless": True})   # Mond: niemand außer den Trupps
	m.agents(m.p("pad_w"), [STANDARD_KIT], yaw=SLOT_1_YAW)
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


# PARTEIEN + GEFUEHL (E2) (2026-11-23): mp-Ebene v2 (VERTRAG E2 3.1/3.3) – die beiden Plätze werden Basen (gleiche Punkte,
# Blick, Pads; ohne Team: welches Team wo beginnt, rechnet die Sitzung aus seating + Basendrehung), players 2–4 (belegte
# Plätze, Menschen + CPU), seating für alle Zwei-Team-Aufteilungen [0, 1], kein FREE FOR ALL (zwei Basen), ai leer.
def mp_layer(m):
	def base(bid, starts, yaw, pads):
		return {"id": bid,
			"start": [{"pos": p, "yaw": yaw, "level": 0} for p in lifted(m, starts)],
			"pads": lifted(m, pads)}
	return {"v": 2,
		"players": {"min": 2, "max": 4},
		"bases": [base(1, SLOT_1_START, SLOT_1_YAW, SLOT_1_PADS), base(2, SLOT_2_START, SLOT_2_YAW, SLOT_2_PADS)],
		"seating": {"1v1": [0, 1], "2v2": [0, 1], "1v2": [0, 1], "1v3": [0, 1], "rotate": True},
		"ffa": False,
		"modes": ["elimination"],
		"defaults": {"mode": "elimination", "time": 360, "city": "off"},
		"markers": {"zone": lifted(m, [MARK_ZONE]), "case": lifted(m, [MARK_CASE]), "north": lifted(m, [MARK_NORTH]),
			"drop": []},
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
