# check_gear.py – AUSRÜSTUNGSPRÜFUNG aller Missionen, ohne Godot (Menü-Prüfung 2026-11-16).
#
# Anlass: ch11 verlangte „persuaded DA4C“, aber kein Agent trug einen Persuadertron; ch12 verlangte einen Priester (harte
# Rolle), gab aber nur den einfachen Persuadertron. Beides fiel erst beim Durchlesen auf – dieses Skript findet es sofort.
#
#   python tools/campaign/check_gear.py              alle missions/*.json prüfen (eine Zeile je Mission, Funde darunter)
#   python tools/campaign/check_gear.py --funde      nur Missionen mit Fund zeigen
#   python tools/campaign/check_gear.py <ordner>     anderen Missionsordner prüfen (z. B. eine entpackte Sicherung)
#   Rückgabe: 0 = kein Fehler, 1 = mindestens ein FEHLER, 2 = Spieldaten nicht lesbar
#
# Geprüft wird je Mission die AUSGEGEBENE Ausrüstung (squad[i].weapons = MISSION LOADOUT im Briefing):
#   1. Verlangt ein Ziel oder eine Regel „persuaded <uid>“ -> trägt der Trupp einen Persuadertron?
#   2. Ist die Zielfigur eine harte Rolle (Config.HARD_ROLES: Polizei, Miliz, fremde Agenten, Zeloten, Priester)
#      -> trägt der Trupp einen Persuadertron 2 (weapon_stats "police": true)?
#   3. Passt die Ausrüstung JEDES Agenten zusammen ins Startraster (Inventory.grid_for(0), ohne Brust-Mod)? Was nicht
#      passt, lässt agent.set_loadout still liegen (Inventory.fit_in_order) – der Agent startet dann ohne das Stück.
# Für 1 und 2 zählt nur, was nach dem Einräumen wirklich im Raster liegt (ein Persuadertron neben der Minigun zählt nicht).
#
# Nichts ist hier doppelt gepflegt: Größen, Raster, Gürtelausrüstung, Bekehr-Geräte und harte Rollen werden aus den
# Spieldateien gelesen (scripts/data/inventory.gd, scripts/data/weapons.gd, scripts/combat/weapon_stats.gd, scripts/config.gd).
# pack / fit_in_order sind dieselbe Rechnung wie in inventory.gd – ändert sich die dort, hier nachziehen.
#
# Was das Skript NICHT sieht: das mitgebrachte Kit (OWN LOADOUT) und Brust-Mods des Profils, die BRAIN-Mod Stufe 3 (einfacher
# Persuadertron bekehrt Polizei) – die Mission muss mit ihrer eigenen Vorgabe und ohne Mods lösbar sein.
import glob
import json
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))


class DataError(Exception):
	pass


def _read(rel):
	path = os.path.join(ROOT, *rel.split("/"))
	try:
		with open(path, encoding="utf-8") as f:
			return f.read()
	except OSError as e:
		raise DataError("%s nicht lesbar: %s" % (rel, e))


def _block(text, start_pat, rel):
	"""Der Text eines 'const NAME := { … }'-Blocks (bis zur schließenden Klammer in Spalte 0)."""
	m = re.search(start_pat, text, re.M)
	if not m:
		raise DataError("%s: Block %s nicht gefunden" % (rel, start_pat))
	end = text.find("\n}", m.end())
	if end < 0:
		raise DataError("%s: Ende von %s nicht gefunden" % (rel, start_pat))
	return text[m.end():end]


def _entries(block, first_key):
	"""Einträge '\t"id": {"<first_key>": …' eines Blocks -> {id: Text bis zum nächsten Eintrag}."""
	hits = list(re.finditer(r'^\t"(\w+)":\s*\{"%s"' % first_key, block, re.M))
	out = {}
	for i, h in enumerate(hits):
		out[h.group(1)] = block[h.start():hits[i + 1].start() if i + 1 < len(hits) else len(block)]
	return out


class Game:
	"""Was die Prüfung aus den Spieldateien braucht."""

	def __init__(self):
		inv = _read("scripts/data/inventory.gd")
		self.sizes = {k: (int(w), int(h)) for k, w, h in re.findall(r'"(\w+)":\s*Vector2i\((\d+),\s*(\d+)\)',
			_block(inv, r"^const SIZES := \{", "inventory.gd"))}
		m = re.search(r"^const GRID_BY_CHEST := \[\s*Vector2i\((\d+),\s*(\d+)\)", inv, re.M)
		if not m or not self.sizes:
			raise DataError("inventory.gd: SIZES oder GRID_BY_CHEST nicht gefunden")
		self.grid = (int(m.group(1)), int(m.group(2)))   # Raster ohne Brust-Mod (grid_for(0))
		m = re.search(r"return SIZES\.get\(id,\s*Vector2i\((\d+),\s*(\d+)\)\)", inv)
		self.default_size = (int(m.group(1)), int(m.group(2))) if m else (2, 1)

		weapons = _entries(_block(_read("scripts/data/weapons.gd"), r"^const WEAPONS := \{", "weapons.gd"), "name")
		if not weapons:
			raise DataError("weapons.gd: keine Waffen gefunden")
		self.weapons = set(weapons.keys())
		self.belt = {k for k, v in weapons.items() if re.search(r'"item":\s*true', v)}   # Gürtel: nie im Raster
		self.names = {k: re.search(r'"name":\s*"([^"]*)"', v).group(1).upper() for k, v in weapons.items()}

		stats = _entries(_block(_read("scripts/combat/weapon_stats.gd"), r"^const STATS := \{", "weapon_stats.gd"), "kind")
		self.persuaders = {k for k, v in stats.items() if re.search(r'"kind":\s*"persuade"', v)}
		self.hard_persuaders = {k for k in self.persuaders if re.search(r'"police":\s*true', stats[k])}
		if not self.persuaders or not self.hard_persuaders:
			raise DataError("weapon_stats.gd: Bekehr-Geräte (kind persuade / police true) nicht gefunden")

		cfg = _read("scripts/config.gd")
		roles = dict(re.findall(r'^const (ROLE_\w+) := "(\w+)"', cfg, re.M))
		m = re.search(r"^const HARD_ROLES := \[([^\]]*)\]", cfg, re.M)
		if not m:
			raise DataError("config.gd: HARD_ROLES nicht gefunden")
		try:
			self.hard_roles = [roles[n.strip()] for n in m.group(1).split(",") if n.strip()]
		except KeyError as e:
			raise DataError("config.gd: Rolle %s aus HARD_ROLES hat keine Konstante" % e)

	# ------------------------------------------------------------ dieselbe Rechnung wie scripts/data/inventory.gd
	def in_grid(self, wid):
		return wid in self.weapons and wid not in self.belt

	def size_of(self, wid):
		return self.sizes.get(wid, self.default_size)

	def _fits(self, cells, size, at):
		if at[0] + size[0] > self.grid[0] or at[1] + size[1] > self.grid[1]:
			return False
		for (ox, oy), (ow, oh) in cells.values():
			if at[0] < ox + ow and ox < at[0] + size[0] and at[1] < oy + oh and oy < at[1] + size[1]:
				return False
		return True

	def find_spot(self, cells, size):
		"""Erster freier Platz in Lesereihenfolge (Zeile für Zeile), None = passt nirgends."""
		for y in range(self.grid[1] - size[1] + 1):
			for x in range(self.grid[0] - size[0] + 1):
				if self._fits(cells, size, (x, y)):
					return (x, y)
		return None

	def pack(self, ids):
		"""Neu einräumen, große zuerst (bei gleicher Fläche in Listenreihenfolge) -> (cells, overflow)."""
		order = []
		for wid in ids:
			if self.in_grid(wid) and wid not in order:
				order.append(wid)
		rank = {wid: i for i, wid in enumerate(order)}
		order.sort(key=lambda w: (-self.size_of(w)[0] * self.size_of(w)[1], rank[w]))
		cells, overflow = {}, []
		for wid in order:
			at = self.find_spot(cells, self.size_of(wid))
			if at is None:
				overflow.append(wid)
			else:
				cells[wid] = (at, self.size_of(wid))
		return cells, overflow

	def fit_in_order(self, ids):
		"""Wie Inventory.fit_in_order: Liste in ihrer Reihenfolge aufs Raster stutzen -> (kept, dropped)."""
		unique = []
		for wid in ids:
			if wid not in unique:
				unique.append(wid)
		if not self.pack(unique)[1]:
			return unique, []
		kept, dropped, in_grid_ids, cells = [], [], [], {}
		smallest = 1 << 30
		for wid in unique:
			if self.in_grid(wid):
				size = self.size_of(wid)
				if size[0] * size[1] <= smallest:
					at = self.find_spot(cells, size)
					if at is None:
						dropped.append(wid)
						continue
					cells[wid] = (at, size)
				else:
					packed, overflow = self.pack(in_grid_ids + [wid])
					if overflow:
						dropped.append(wid)
						continue
					cells = packed
				smallest = min(smallest, size[0] * size[1])
				in_grid_ids.append(wid)
			kept.append(wid)
		return kept, dropped

	def name(self, wid):
		return self.names.get(wid, wid.upper())


def _persuade_conds(d):
	"""Alle 'persuaded <uid>', die ein Ziel oder eine Regel VERLANGT (ohne 'not') -> [(wo, uid)]."""
	out = []
	for kind, key in (("Ziel", "objectives"), ("Regel", "rules")):
		for e in d.get(key, []) or []:
			label = e.get("text") if kind == "Ziel" else e.get("name")
			for c in e.get("when", []) or []:
				if isinstance(c, dict) and c.get("if") == "persuaded" and not c.get("not", False):
					out.append(('%s "%s"' % (kind, label or e.get("id", "?")), str(c.get("unit", ""))))
	return out


def check_mission(d, game):
	"""Eine Mission prüfen -> (Kurztext für die Zeile, [FEHLER …], [HINWEIS …])."""
	errors, hints, grid_txt = [], [], []
	squad = [s for s in d.get("squad", []) or [] if isinstance(s, dict)]
	area = game.grid[0] * game.grid[1]
	carried = []   # je Agent: was nach dem Einräumen wirklich mit in den Einsatz geht
	catalog = False
	for i, slot in enumerate(squad):
		weapons = [str(w) for w in slot.get("weapons", []) or []]
		if not weapons:
			catalog = True   # leere Liste = „alles wie im freien Spiel“ (Katalog-Kit, nimmt was passt) – so gewollt
			carried.append([])
			grid_txt.append("Katalog")
			continue
		for w in weapons:
			if w not in game.weapons:
				errors.append("Agent %d: unbekannte Waffen-Kennung '%s' (steht nicht in weapons.gd)." % (i + 1, w))
		kept, dropped = game.fit_in_order(weapons)
		carried.append(kept)
		used = sum(game.size_of(w)[0] * game.size_of(w)[1] for w in kept if game.in_grid(w))
		grid_txt.append("%d/%d" % (used, area))
		if dropped:
			errors.append("Agent %d: %s passt nicht ins Startraster %dx%d – bleibt liegen: %s." % (i + 1,
				" + ".join("%s %dx%d" % ((game.name(w),) + game.size_of(w)) for w in weapons if game.in_grid(w)),
				game.grid[0], game.grid[1], ", ".join(game.name(w) for w in dropped)))

	def carriers(devices):
		return ["Agent %d" % (i + 1) for i, kit in enumerate(carried) if any(w in devices for w in kit)]

	# Geräte, die nicht im Kit stecken, aber im Einsatz zu haben sind (Fundstück auf der Karte, Aktion GIVE)
	extra = {}
	for it in d.get("items", []) or []:
		if isinstance(it, dict) and it.get("weapon") in game.persuaders:
			extra.setdefault(str(it["weapon"]), "liegt als Fundstück auf der Karte")
	for r in d.get("rules", []) or []:
		for a in r.get("do", []) or []:
			if isinstance(a, dict) and a.get("do") == "give" and a.get("weapon") in game.persuaders:
				extra.setdefault(str(a["weapon"]), 'kommt per GIVE (Regel "%s")' % r.get("name", r.get("id", "?")))

	units = {str(u.get("id", "")): u for u in d.get("units", []) or [] if isinstance(u, dict)}
	conds = _persuade_conds(d)
	targets = []
	seen = set()
	for where, uid in conds:
		u = units.get(uid)
		if u is None:
			errors.append("%s: Bekehr-Ziel '%s' gibt es unter den Figuren der Mission nicht." % (where, uid))
			continue
		role = str(u.get("role", ""))
		kind = str(u.get("kind", "person"))
		if kind != "person":
			hints.append("%s: %s ist keine Person (%s) – lässt sich nie bekehren." % (where, uid, kind))
			continue
		hard = role in game.hard_roles
		if uid not in seen:
			seen.add(uid)
			targets.append("%s (%s%s)" % (uid, role, ", hart" if hard else ""))
		need = game.hard_persuaders if hard else game.persuaders
		need_txt = " oder ".join(sorted(game.name(w) for w in need))
		if carriers(need) or catalog:
			continue
		got = [w for w in sorted(extra.keys()) if w in need]
		if got:
			hints.append("%s: %s (%s) – %s steckt in keinem Kit, %s." % (where, uid, role, game.name(got[0]), extra[got[0]]))
		elif hard and carriers(game.persuaders):
			errors.append("%s: %s ist eine harte Rolle (%s) – braucht %s, der Trupp trägt nur den einfachen (%s)." % (
				where, uid, role, need_txt, ", ".join(carriers(game.persuaders))))
		else:
			errors.append("%s: verlangt persuaded %s (%s), aber kein Agent trägt %s." % (where, uid, role, need_txt))

	# Manche Begleitziele prüfen allein die Ankunft in der Zone. Der Starttrupp
	# muss auch dafür ohne Profilkäufe und ohne Rasterausbau ausreichen.
	escort = d.get("brief", {}).get("armoury", {}).get("escort_gear", "")
	if escort:
		targets.append("Begleitung")
		if escort not in game.persuaders:
			errors.append("Unbekanntes Begleitgerät %s." % escort)
		elif not catalog and not carriers(game.hard_persuaders if escort in game.hard_persuaders else game.persuaders):
			errors.append("Begleitung verlangt %s, aber kein Agent trägt ein passendes Gerät." % game.name(escort))
	if not conds and not escort:
		summary = "kein Bekehr-Ziel"
	else:
		have = ["Agent %d %s" % (i + 1, "+".join(game.name(w) for w in kit if w in game.persuaders))
			for i, kit in enumerate(carried) if any(w in game.persuaders for w in kit)]
		summary = "bekehren: %s · Gerät: %s" % (", ".join(targets) or "?",
			", ".join(have) or ("Katalog-Kit" if catalog else "KEINS"))
	return "%s · Raster %s" % (summary, " ".join(grid_txt) or "–"), errors, hints


def main(argv):
	try:
		sys.stdout.reconfigure(encoding="utf-8", errors="replace")
	except (AttributeError, ValueError):
		pass
	only_hits = "--funde" in argv
	dirs = [a for a in argv if not a.startswith("--")]
	missions_dir = os.path.abspath(dirs[0]) if dirs else os.path.join(ROOT, "missions")
	try:
		game = Game()
	except DataError as e:
		print("check_gear: Spieldaten nicht lesbar – %s" % e)
		return 2
	paths = sorted(glob.glob(os.path.join(missions_dir, "*.json")))
	print("check_gear: %d Missionen in %s" % (len(paths), missions_dir))
	print("Startraster %dx%d · Bekehr-Geräte: %s · für harte Rollen (%s): %s" % (game.grid[0], game.grid[1],
		", ".join(sorted(game.persuaders)), ", ".join(game.hard_roles), ", ".join(sorted(game.hard_persuaders))))
	n_err = n_hint = bad = 0
	for path in paths:
		key = os.path.splitext(os.path.basename(path))[0]
		try:
			with open(path, encoding="utf-8") as f:
				d = json.load(f)
		except (OSError, ValueError) as e:
			print("FEHLER   %s: kein gültiges JSON – %s" % (key, e))
			n_err += 1
			bad += 1
			continue
		summary, errors, hints = check_mission(d, game)
		n_err += len(errors)
		n_hint += len(hints)
		bad += 1 if errors else 0
		if only_hits and not errors and not hints:
			continue
		print("%-8s %-32s %s" % ("FEHLER" if errors else ("HINWEIS" if hints else "ok"), key, summary))
		for line in errors:
			print("         FEHLER:  %s" % line)
		for line in hints:
			print("         HINWEIS: %s" % line)
	print("Ergebnis: %d Missionen geprüft, %d mit Fehler (%d Fehler, %d Hinweise)" % (len(paths), bad, n_err, n_hint))
	return 1 if n_err else 0


if __name__ == "__main__":
	sys.exit(main(sys.argv[1:]))
