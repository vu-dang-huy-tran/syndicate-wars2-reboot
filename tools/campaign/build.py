# build.py – baut beide Kampagnen: Missions-JSON nach missions/, je Mission einen Audio-Ordner in missions/audio/,
# die Sprechtexte als Markdown (docs/SPRECHTEXTE.md) und eine Abdeckungsliste der Editor-Mechaniken.
#
#   python tools/campaign/build.py            alles neu bauen (ÜBERSCHREIBT die Story-Missionen – Editor-Änderungen weg!)
#   python tools/campaign/build.py --audio    NUR Audio-Verweise in den vorhandenen Missionen nachtragen (Editor-Änderungen
#                                             bleiben): liegt missions/audio/<mission>/<datei> da, wird sie eingetragen
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
sys.path.insert(0, HERE)

import engine  # noqa: E402

engine.AUDIO_ROOT = os.path.join(ROOT, "missions", "audio")

import story_eurocorp  # noqa: E402
import story_church  # noqa: E402
from common import VOICES  # noqa: E402

MISSIONS_DIR = os.path.join(ROOT, "missions")
DOC = os.path.join(ROOT, "docs", "SPRECHTEXTE.md")

COND_KINDS = ["start", "time", "dead", "all_dead", "in_zone", "persuaded", "taken", "flag", "objective", "agents_dead",
	"alarm", "touched", "destroyed", "damaged", "counter", "timer", "health", "cover_blown", "hq_down", "delivered",
	"orders_done", "orders_step", "bomb_armed", "body_found"]
ACT_KINDS = ["message", "cutscene", "wait", "flag", "alarm", "spawn", "move", "win", "fail", "remove", "destroy",
	"move_object", "sound", "music", "explode", "shake", "kill", "heal", "give", "counter", "timer", "rule", "orders",
	"orders_stop", "detonate"]
STEP_KINDS = ["go", "wait", "place_bomb", "pick_up", "drop", "power_off", "face", "leave"]
EXTRA = ["unit:person", "unit:spider", "vehicle:car", "vehicle:van", "vehicle:flyer", "team:hostile", "team:neutral",
	"team:civilian", "behavior:guard", "behavior:patrol", "behavior:wander", "spawn:script", "disguise", "disguise_unit",
	"basement", "house:cyberlab", "hq:church", "hq:unguided", "hq:police", "hq:militia", "cargo:briefcase",
	"cargo:metal_case", "cargo:secure_case", "cargo:data_core", "objective:any", "rule:disabled", "reward:weapons",
	"cutscene:follow", "armoury:limit", "world:no_life"]

KIND_TITLES = {"briefing": "BRIEFING (vor dem Einsatz)", "intro": "ZWISCHENSEQUENZ ZU BEGINN", "radio": "FUNK IM EINSATZ",
	"outro": "ZWISCHENSEQUENZ ZUM SIEG", "final": "FINALE"}


def all_missions():
	return [f() for f in story_eurocorp.MISSIONS] + [f() for f in story_church.MISSIONS]


def coverage(missions):
	seen = set()

	def conds(lst):
		for c in lst:
			seen.add("if:" + c["if"])

	for m in missions:
		d = m.to_json()
		for o in d["objectives"]:
			conds(o["when"])
			if o["mode"] == "any":
				seen.add("objective:any")
		conds(d["fail"])
		for r in d["rules"]:
			conds(r["when"])
			if not r["enabled"]:
				seen.add("rule:disabled")
			for a in r["do"]:
				seen.add("do:" + a["do"])
		for u in d["units"]:
			seen.add("unit:" + u["kind"]) if u["kind"] != "police_vehicle" else seen.add("vehicle:" + u["vehicle"])
			seen.add("team:" + u["team"])
			seen.add("behavior:" + u["behavior"])
			if u["spawn"] == "script":
				seen.add("spawn:script")
			for o in u.get("orders", []):
				for st in o["steps"]:
					seen.add("step:" + st["do"])
		for s in d["squad"]:
			if s["disguise"]:
				seen.add("disguise")
			if s["disguise_unit"]:
				seen.add("disguise_unit")
		for h in d["city"]["layout"]["houses"]:
			if "basement" in h:
				seen.add("basement")
			if h["type"] == "cyberlab":
				seen.add("house:cyberlab")
			if h["faction"]:
				seen.add("hq:" + h["faction"])
		for it in d["items"]:
			seen.add("cargo:" + it["weapon"])
		for c in d["cutscenes"]:
			for s in c["shots"]:
				if s["follow"]:
					seen.add("cutscene:follow")
		if d["reward"]["weapons"]:
			seen.add("reward:weapons")
		if d["brief"]["armoury"]["max"] < 4:
			seen.add("armoury:limit")
		if d["world"]["civilians"] == 0 and d["world"]["traffic"] == 0:
			seen.add("world:no_life")
	want = ["if:" + k for k in COND_KINDS] + ["do:" + k for k in ACT_KINDS] + ["step:" + k for k in STEP_KINDS] + EXTRA
	missing = [w for w in want if w not in seen]
	return len(want) - len(missing), len(want), missing


def write_doc(missions):
	out = ["# Sprechtexte – SYNDICATE WARS: THE NEW EPOCH", "",
		"Alle gesprochenen Zeilen beider Kampagnen. Erzeugt von `tools/campaign/build.py` – Texte bitte dort ändern, "
		"nicht hier (sonst überschreibt der nächste Lauf die Änderung).", "",
		"## So kommen die Audios ins Spiel", "",
		"1. Je Mission gibt es einen Ordner `missions/audio/<mission>/` (steht unten bei jeder Mission).",
		"2. Jede Zeile hat einen festen **Dateinamen** (`briefing.mp3`, `intro_01.mp3`, `radio_03.mp3`, `outro_01.mp3` …). "
		"Die Aufnahme genau so benennen und in den Ordner legen. Andere Endungen (.ogg, .wav) gehen auch – dann im Skript "
		"`AUDIO_EXT` anpassen oder mir Bescheid geben.",
		"3. Danach `python tools/campaign/build.py --audio` – das trägt jede vorhandene Datei in die Mission ein, ohne "
		"Editor-Änderungen anzufassen. Fehlende Dateien bleiben einfach stumm (Text erscheint trotzdem).", "",
		"Zeilen ohne Dateinamen (Zeitleiste, Abspann) sind reiner Bildschirmtext und werden nicht vertont.", "",
		"## Stimmen", ""]
	for k, v in VOICES.items():
		out.append("- **%s** – %s" % (k, v.split(" – ", 1)[1] if " – " in v else v))
	out.append("")
	camp = None
	for m in missions:
		if m.campaign != camp:
			camp = m.campaign
			out += ["---", "", "## KAMPAGNE I – EUROCORP" if camp == "eurocorp" else "## KAMPAGNE II – CHURCH OF THE NEW EPOCH", ""]
		out += ["### %02d · %s" % (m.order, m.title), "",
			"Ort: %s · Ordner: `missions/audio/%s/` · Missionsdatei: `missions/%s.json`" % (m.brief["location"], m.key, m.key), ""]
		kind = None
		for ln in m.lines:
			if ln["kind"] != kind:
				kind = ln["kind"]
				out += ["", "**%s**" % KIND_TITLES.get(kind, kind.upper()), ""]
			if ln["file"]:
				out.append("- `%s` · **%s**  " % (ln["file"], ln["speaker"]))
				out.append("  %s" % ln["text"])
			else:
				out.append("- *(Bildschirmtext)* %s" % ln["text"])
		out.append("")
	os.makedirs(os.path.dirname(DOC), exist_ok=True)
	with open(DOC, "w", encoding="utf-8", newline="\n") as f:
		f.write("\n".join(out))


def patch_audio(missions):
	"""--audio: nur die Audio-Felder der vorhandenen Dateien setzen (Briefing-Stimme, Einstellungen, Funk-Töne)."""
	changed = 0
	for m in missions:
		path = os.path.join(MISSIONS_DIR, m.key + ".json")
		if not os.path.isfile(path):
			continue
		with open(path, encoding="utf-8") as f:
			d = json.load(f)
		fresh = m.to_json()
		before = json.dumps(d, sort_keys=True)
		d["brief"]["voice"] = fresh["brief"]["voice"]
		by_name = {c["name"]: c for c in fresh["cutscenes"]}
		for c in d.get("cutscenes", []):
			src = by_name.get(c.get("name"))
			if not src:
				continue
			for s, t in zip(c.get("shots", []), src["shots"]):
				if t["audio"]:
					s["audio"] = t["audio"]
					s["audio_wait"] = True
		by_rule = {r["name"]: r for r in fresh["rules"]}
		for r in d.get("rules", []):
			src = by_rule.get(r.get("name"))
			if not src:
				continue
			have = {a.get("file") for a in r["do"] if a.get("do") == "sound"}
			new_do = []
			for a in r["do"]:
				new_do.append(a)
				if a.get("do") == "message":
					for b in src["do"]:
						if b.get("do") == "sound" and b.get("file", "").startswith("res://missions/audio/") \
								and b["file"] not in have and _follows(src["do"], b, a.get("text")):
							new_do.append(b)
							have.add(b["file"])
			r["do"] = new_do
		if json.dumps(d, sort_keys=True) != before:
			with open(path, "w", encoding="utf-8", newline="\n") as f:
				json.dump(d, f, ensure_ascii=False, indent="\t")
			changed += 1
	print("Audio eingetragen in %d Missionen" % changed)


def _follows(actions, sound, text):
	"""Steht dieser Ton direkt hinter der Meldung mit diesem Text?"""
	for i, a in enumerate(actions):
		if a is sound and i > 0 and actions[i - 1].get("text") == text:
			return True
	return False


def main():
	missions = all_missions()
	if "--audio" in sys.argv:
		patch_audio(missions)
		return
	keys = set()
	for m in missions:
		assert m.key not in keys, m.key
		keys.add(m.key)
		engine.write_mission(m, MISSIONS_DIR)
		os.makedirs(os.path.join(MISSIONS_DIR, "audio", m.key), exist_ok=True)
	write_doc(missions)
	have, total, missing = coverage(missions)
	lines = sum(1 for m in missions for ln in m.lines if ln["file"])
	print("%d Missionen geschrieben, %d Sprechzeilen, Mechaniken abgedeckt: %d/%d" % (len(missions), lines, have, total))
	if missing:
		print("FEHLT:", ", ".join(missing))


if __name__ == "__main__":
	main()
