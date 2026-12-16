# engine.py – Baukasten für die Story-Missionen (Kampagnen EuroCorp + Church, Nutzer 2026-10-27).
# Eine Mission ist eine Python-Funktion in story_eurocorp.py / story_church.py, die mit diesem Baukasten eine freie Karte
# (Straßen, Häuser), Figuren, Zonen, Ziele, Regeln, Zwischensequenzen und das Briefing beschreibt. Alle gesprochenen Zeilen
# laufen über Mission.say() – daraus entstehen die Missions-JSON UND die Sprechtexte-Markdown (eine Quelle, nie zwei).
#
# AUDIO: Jede Zeile hat einen festen Dateinamen (briefing.mp3, intro_01.mp3, radio_02.mp3 …) im Ordner
# missions/audio/<missionsschlüssel>/. Die Mission verweist NUR dann auf die Datei, wenn sie dort liegt – fehlende Dateien
# wären in der Missionsprüfung ein Fehler. Also: Audios ablegen, Generator noch einmal laufen lassen (oder nur --audio).
import json
import math
import os
import random

import deco
import layout

FRONT = 10.5        # Abstand Straßenmitte -> Hausfront (Fahrbahn 4,5 + Gehweg 5,5 + 0,5)
WALK = 7.0          # Straßenmitte -> Gehwegmitte
FLOOR_H = 3.0
RIM_DEPTH = 14.0    # Tiefe der Häuser am Stadtrand (fill: Reihe außen an den Randstraßen)
AUDIO_EXT = ".mp3"

WORDS_PER_SEC = 2.5
## Wurzel der Missions-Audios (missions/audio) – build.py setzt sie vor dem Bau
AUDIO_ROOT = ""
MUSIC = "res://audio/music/swars_audio_track_03_mq.mp3"
MUSIC_TENSE = "res://audio/music/swars_audio_track_04_mq.mp3"
SFX_DOOR = "res://audio/sfx/building_door.wav"
SFX_SIREN = "res://audio/sfx/police_1.wav"
SFX_HORN = "res://audio/sfx/horn.wav"


def hold_for(text):
	return round(max(2.5, len(text.split()) / WORDS_PER_SEC + 1.2), 1)


class Mission:
	def __init__(self, key, campaign, order, title, world_city="", location="", codename="", sender="", time="",
			faction=None, threat="auto"):
		self.key = key
		self.campaign = campaign
		self.order = order
		self.title = title
		self._id = 0x2000
		self.lines = []               # [{file, kind, speaker, direction, text}] – für die Markdown
		self._counts = {}
		self.audio_dir = os.path.join(AUDIO_ROOT, key) if AUDIO_ROOT else ""
		self.nodes, self.roads, self.houses = [], [], []
		self.hkey = {}                # Schlüssel der Geschichte -> Haus
		self.units, self.items, self.zones = [], [], []
		self.objects, self.props = [], []
		self.gen_ids = set()   # erzeugte Häuser (layout.build) – nicht Sonderhäuser; _houses_out darf sie weglassen
		self.lattice = {}          # (i, j) -> Knotenkennung des logischen Gitters (grid)
		self.fill_params = None    # Wünsche von fill() – gebaut wird in layout.build (to_json)
		self.faces = []            # Flächenfüllungen (Park, Garten) – layout.build
		self.style = None          # Grundriss-Stil (layout.STYLES) – None = gewürfelt
		self.terrain = None        # Gelände (layout.TERRAINS, "krater") – None = gewürfelt
		self.layout_seed = key     # gleicher Wert = gleicher Grundriss (Church 02 spielt in der Straße von EuroCorp 01)
		self._built = False
		self.gone_blocks = set()   # ausgesparte Eckblöcke (layout.build) – dort ist Stadtrand
		self.annex_rects = []      # angebaute Blöcke (layout.build)
		self.recipe = {}           # Rezept der Karte (layout.RECIPES)
		self.void_rects = []       # Schlucht: dort keine Häuser, keine Deko
		self.block_district = {}   # (bi, bj) -> Viertel (fill) – für die Deko
		self.plazas = set()        # Blöcke ohne Häuser (fill skip) – Plätze für Denkmal und Videowände
		self.deco = True           # Original-Deko verteilen (decorate); False = nur das, was die Mission selbst setzt
		self._decorated = False
		self.cutscenes, self.objectives, self.fail, self.rules = [], [], [{"if": "agents_dead", "not": False}], []
		self.squad = []
		self.world = {"civilians": 0.6, "traffic": 0.4, "police": True, "life_seed": random.Random(key).randint(1, 999999)}
		self.ground = "concrete"
		self.map_size = 700.0
		self.brief = {"codename": codename, "sender": sender, "location": location, "time": time, "threat": threat,
			"music": "", "music_volume": 0.0, "voice": "", "voice_volume": 0.0,
			"show": {k: True for k in ["objectives", "defeat", "enemies", "squad", "map", "targets"]},
			"pages": [], "dossiers": [], "markers": [], "map": {"auto": True, "center": [0.0, 0.0], "size": 240.0},
			"armoury": {"choose": True, "weapons": [], "max": 4}}
		self.briefing_text = ""
		self.world_city = world_city
		self.faction = faction or campaign
		self.reward = {"credits": -1, "replay_percent": 25, "weapons": [], "penalties":
			{"civilian_killed": 250, "civilian_hurt": 50, "building": 600, "property": 100}}
		self.rng = random.Random("map:" + key)
		self.camera = {"pivot": [0.0, 0.0, 0.0], "yaw": 0.0, "pitch": 55.0, "distance": 170.0}

	# ---------------------------------------------------------------- Kennungen
	def nid(self):
		self._id += 1
		return "%04X" % self._id

	# ---------------------------------------------------------------- Sprache
	def _file(self, kind):
		n = self._counts.get(kind, 0) + 1
		self._counts[kind] = n
		return "%s%s" % (kind, AUDIO_EXT) if kind == "briefing" else "%s_%02d%s" % (kind, n, AUDIO_EXT)

	def say(self, kind, speaker, text, direction=""):
		"""Eine gesprochene Zeile. kind: briefing | intro | radio | outro | final. Gibt den virtuellen Pfad zurück, wenn die
		Datei schon im Audio-Ordner liegt, sonst "" (dann bleibt die Mission stumm, aber fehlerfrei)."""
		name = self._file(kind)
		self.lines.append({"file": name, "kind": kind, "speaker": speaker, "direction": direction, "text": text})
		return self.audio(name)

	def audio(self, name):
		if self.audio_dir and os.path.isfile(os.path.join(self.audio_dir, name)):
			return "res://missions/audio/%s/%s" % (self.key, name)
		return ""

	def text_only(self, kind, text):
		"""Nur Bildschirmtext (Zeitleiste, Titel) – steht in der Markdown, wird nicht vertont."""
		self.lines.append({"file": "", "kind": kind, "speaker": "", "direction": "", "text": text})

	# ---------------------------------------------------------------- Karte
	def grid(self, cols, rows, spacing=73.0, style=None):
		"""Logisches Straßengitter cols x rows Blöcke um den Ursprung (node, block_center, special beziehen sich darauf).
		Blockbreiten werden je Mission gewürfelt (nie schmaler als spacing); die echten Straßen – Versatz, Bogen, entfallene
		Innenstraßen, Ausfallstraßen – und die Häuser baut layout.build am Ende (to_json), wenn alles andere steht."""
		self.spacing = spacing
		self.cols, self.rows = cols, rows
		pick = random.Random("style:" + self.layout_seed)
		self.recipe = dict(layout.RECIPES.get(self.layout_seed, {}))
		self.style = self.style or self.recipe.get("style")
		self.terrain = self.terrain or self.recipe.get("terrain")
		if style:
			self.style = style
		if not self.style:
			self.style = pick.choice(sorted(layout.STYLES))
		if not self.terrain:
			self.terrain = pick.choice(layout.TERRAINS)
		self.xs, self.zs = layout.grid_lines(cols, rows, spacing, random.Random("grid:" + self.layout_seed), self.style)
		for i, x in enumerate(self.xs):
			for j, z in enumerate(self.zs):
				nid = self.nid()
				self.lattice[(i, j)] = nid
				self.nodes.append({"id": nid, "p": [round(x, 2), round(z, 2)]})

	def fill(self, district="zentrum", floors=(2, 7), skip=(), dense=1.0, types=None, rim=True):
		"""Häuser entlang aller Straßen (layout.build, am Ende) – außer auf Blöcken in skip (Plätze, Parks); rim = auch außen
		an den Randstraßen und Ausfallstraßen. district: Schlüssel oder Funktion (bi, bj) -> Schlüssel."""
		for bi in range(self.cols):
			for bj in range(self.rows):
				self.block_district[(bi, bj)] = district(bi, bj) if callable(district) else district
				if (bi, bj) in skip:
					self.plazas.add((bi, bj))
		self.fill_params = {"district": district, "floors": floors, "dense": dense, "types": types, "rim": rim}

	def block(self, bi, bj):
		return (self.xs[bi], self.xs[bi + 1], self.zs[bj], self.zs[bj + 1])

	def block_center(self, bi, bj, y=0.1):
		x0, x1, z0, z1 = self.block(bi, bj)
		return [round((x0 + x1) / 2, 2), y, round((z0 + z1) / 2, 2)]

	def node(self, i, j, dx=0.0, dz=0.0, y=0.1):
		return [round(self.xs[i] + dx, 2), y, round(self.zs[j] + dz, 2)]

	def walk(self, i, j, side, along=0.0):
		"""Gehwegpunkt nahe Knoten (i,j): side 'n' 's' 'e' 'w' = an welcher Straße der Kreuzung, along = Meter weiter."""
		x, z = self.xs[i], self.zs[j]
		d = 13.0 + along
		if side == "n":
			return [round(x + WALK, 2), 0.1, round(z - d, 2)]
		if side == "s":
			return [round(x - WALK, 2), 0.1, round(z + d, 2)]
		if side == "e":
			return [round(x + d, 2), 0.1, round(z + WALK, 2)]
		return [round(x - d, 2), 0.1, round(z - WALK, 2)]

	def special(self, key, bi, bj, edge, at=0.5, front=16.0, depth=14.0, floors=3, faction="", type_="", district="",
			roof="walkable", basement=None):
		"""Sonderhaus der Geschichte am Blockrand edge ('zlo' | 'zhi' | 'xlo' | 'xhi'), at = Lage entlang der Kante 0..1."""
		x0, x1, z0, z1 = self.block(bi, bj)
		if edge in ("zlo", "zhi"):
			span0, span1 = x0 + FRONT, x1 - FRONT
			c = span0 + (span1 - span0) * at
			c = min(max(c, span0 + front / 2), span1 - front / 2)
			if edge == "zlo":
				p, side = [c, z0 + FRONT + depth / 2], 2
			else:
				p, side = [c, z1 - FRONT - depth / 2], 0
		else:
			span0, span1 = z0 + FRONT, z1 - FRONT
			c = span0 + (span1 - span0) * at
			c = min(max(c, span0 + front / 2), span1 - front / 2)
			if edge == "xlo":
				p, side = [x0 + FRONT + depth / 2, c], 3
			else:
				p, side = [x1 - FRONT - depth / 2, c], 1
		h = self._house(p, side, front, depth, floors, faction, type_, district or "zentrum", roof)
		if basement is not None:
			h["basement"] = int(basement)
		self.hkey[key] = h
		return h

	def _house(self, p, side, front, depth, floors, faction="", type_="", district="zentrum", roof="auto"):
		h = {"id": self.nid(), "p": [round(p[0], 2), round(p[1], 2)], "yaw": 0.0,
			"size": [round(front, 1), float(floors * FLOOR_H), round(depth, 1)], "type": type_,
			"door": {"side": side, "off": 0.0}, "roof": roof, "faction": faction, "district": district,
			"seed": self.rng.randint(1000, 99999), "anchor": {}}
		self.houses.append(h)
		return h

	@staticmethod
	def _rect(h):
		w, d = h["size"][0], h["size"][2]
		if h["door"]["side"] % 2 == 1:
			w, d = d, w
		return (h["p"][0] - w / 2, h["p"][1] - d / 2, h["p"][0] + w / 2, h["p"][1] + d / 2)

	def _free(self, r):
		for h in self.houses:
			a = self._rect(h)
			if r[0] < a[2] + 1.0 and r[2] > a[0] - 1.0 and r[1] < a[3] + 1.0 and r[3] > a[1] - 1.0:
				return False
		return True

	def _clear_of_things(self, r):
		"""Steht in/bei Rechteck r eine Figur, Zone, ein Objekt, Gegenstand oder der Trupp?"""
		for x, z, rad in layout._things(self):
			if layout._rect_point_dist(r, (x, z)) < rad:
				return False
		return True

	def _clear_of_roads(self, r):
		if any(layout._overlap(r, v, 0.0) for v in getattr(self, "void_rects", [])):
			return False
		return all(layout._rect_poly_dist(r, pl["pts"]) >= pl["half"] + 0.5 for pl in getattr(self, "polylines", []))

	def _houses_out(self):
		"""Häuser für die Datei: erzeugte Häuser, die nachträglich gesetzten Dingen im Weg stehen, fallen weg."""
		return [h for h in self.houses if h["id"] not in self.gen_ids or self._clear_of_things(self._rect(h))]

	# ---------------------------------------------------------------- HANDGEBAUTE KARTE
	def handmade(self, data):
		"""Eine von Hand gebaute Karte (tools/campaign/maps/<mission>.py, Nutzer 2026-10-27: „jede Map baust du neu, nicht
		generisch – nichts übernimmt der Code, du machst alles“). data enthält jede Straße, jedes Haus, jedes Objekt, jede
		Requisite, jedes Wasser und jeden Geländezug mit festen Werten – hier wird nur ins Missionsformat übertragen.
		Häuser mit Schlüssel (erstes Feld) sind für die Mission ansprechbar (door, inside, access)."""
		self.handmade_data = data
		# Zentralen nur dort, wo die Karte eine Fraktionsfahne gesetzt hat (world.auto_hq, faction_squads)
		self.world["auto_hq"] = bool(data.get("auto_hq", False))
		self.world["dusk"] = float(data.get("dusk", 0.0))   # Tageszeit: 0 tiefe Nacht … 1 Sonnenuntergang
		self.map_size = float(data["size"])
		self.ground = data.get("ground", "concrete")
		ids = {}
		for name, (x, z) in data["nodes"].items():
			ids[name] = self.nid()
			self.nodes.append({"id": ids[name], "p": [float(x), float(z)]})
		for k, rd in enumerate(data["roads"]):
			a, b, kind, pts = rd[:4]
			opt = rd[4] if len(rd) > 4 else {}   # je Straße: "cross" [Anfang, Ende] Zebrastreifen, "lamps", "marks"
			cs = layout.CROSS[kind]
			self.roads.append({"id": self.nid(), "a": ids[a], "b": ids[b], "pts": [[float(p[0]), float(p[1])] for p in pts],
				"sharp": [], "preset": "street", "w": cs["w"], "lanes": list(cs["lanes"]), "walk": list(cs["walk"]),
				"lamps": float(opt.get("lamps", cs["lamps"])), "cross": list(opt.get("cross", [1, 1])),
				"marks": bool(opt.get("marks", kind != "promenade")), "seed": 2000 + k})
		for hd in data["houses"]:
			key, x, z, w, d, floors, side, dist, typ, fac = hd[:10]
			extra = hd[10] if len(hd) > 10 else {}
			h = self._house([float(x), float(z)], side, float(w), float(d), int(floors), fac, typ, dist,
				extra.get("roof", "auto"))
			if "basement" in extra:
				h["basement"] = int(extra["basement"])
			if key:
				self.hkey[key] = h
		self.faces = [{"id": self.nid(), "at": [float(x), float(z)], "fill": fill} for x, z, fill in data.get("faces", [])]
		for o in data.get("objects", []):
			asset, x, z, yaw = o[:4]
			y = float(o[5]) if len(o) > 5 else 0.0   # 6. Feld: Höhe (Hochbahn-Gleise auf den Pfeilern)
			self.obj(asset, [x, 0.0, z], yaw=yaw, indestructible=bool(o[4]) if len(o) > 4 else False, height=y)
		for kind, x, z, yaw in data.get("props", []):
			self.prop(kind, [x, 0.0, z], yaw)
		# STRASSENSZENEN (Nutzer 2026-10-28: „Stadt nicht lebendig genug“): (Art, x, z, Blickrichtung in Grad) – Feuerfass,
		# Kofferradio, Prediger, Nudelstand, Streit; die Leute holt sich das Spiel aus den Passanten (street_scenes.gd)
		scenes = [{"kind": kind, "pos": [float(x), float(z)], "yaw": float(yaw)} for kind, x, z, yaw in data.get("scenes", [])]
		if scenes:
			self.world["scenes"] = scenes
		self.points = {k: [float(v[0]), 0.1, float(v[1])] for k, v in data.get("points", {}).items()}
		self._underground(data.get("underground", []))

	def _house_at(self, x, z):
		return min(self.houses, key=lambda hh: (hh["p"][0] - x) ** 2 + (hh["p"][1] - z) ** 2)

	def _underground(self, entries):
		"""KELLER, TUNNEL, KIOSKS, HAUSBRÜCKEN einer handgebauten Karte (Nutzer 2026-10-28: „warum hast du nirgends Keller, Tunnel
		und Hausbrücken gebaut?“). Einträge mit festen Werten, Häuser über ihre Grundrissmitte (das nächste Haus):
		("tunnel", (x, z), (x, z))            – Kellergang B1 ↔ B1, beide Häuser bekommen einen Keller
		("kiosk", (x, z), yaw°, (hx, hz))     – Treppe auf dem Gehweg bei (x, z) hinunter in den Keller des Hauses (hx, hz)
		("bridge", (x, z), (x, z), etage)     – geschlossene Brücke zwischen zwei Häusern auf dieser Etage
		("cellar", (x, z), n)                 – nur ein Keller (1 oder 2 Ebenen), ohne Durchgang
		Format im Spiel: layout.tunnels/bridges/entrances (scripts/world/freeform/city_model.gd)."""
		self.ug = {"tunnels": [], "bridges": [], "entrances": []}
		for e in entries:
			kind = e[0]
			if kind == "cellar":
				h = self._house_at(*e[1])
				h["basement"] = max(int(h.get("basement", 0)), int(e[2]))
			elif kind == "tunnel":
				a, b = self._house_at(*e[1]), self._house_at(*e[2])
				for h in (a, b):
					h["basement"] = max(int(h.get("basement", 0)), 1)
				self.ug["tunnels"].append({"id": self.nid(), "a": {"house": a["id"], "level": -1},
					"b": {"house": b["id"], "level": -1}, "pts": []})
			elif kind == "kiosk":
				h = self._house_at(*e[3])
				h["basement"] = max(int(h.get("basement", 0)), 1)
				self.ug["entrances"].append({"id": self.nid(), "kind": "cellar", "p": [float(e[1][0]), float(e[1][1])],
					"yaw": round(math.radians(float(e[2])), 4), "to": {"house": h["id"], "level": -1}})
			elif kind == "bridge":
				a, b = self._house_at(*e[1]), self._house_at(*e[2])
				self.ug["bridges"].append({"id": self.nid(), "a": {"house": a["id"], "level": int(e[3])},
					"b": {"house": b["id"], "level": int(e[3])}, "pts": []})

	def key_house(self, key, x, z, faction=None, type_=None, district=None, floors=None):
		"""Handgebaute Karte, die mehrere Missionen teilen: das Haus, dessen Mitte (x, z) am nächsten liegt, NUR in dieser
		Mission unter key ansprechbar machen und ggf. Fraktion/Typ/Viertel/Etagen setzen (die Kartendatei bleibt unberührt)."""
		h = min(self.houses, key=lambda hh: (hh["p"][0] - x) ** 2 + (hh["p"][1] - z) ** 2)
		if faction is not None:
			h["faction"] = faction
		if type_ is not None:
			h["type"] = type_
		if district is not None:
			h["district"] = district
		if floors is not None:
			h["size"][1] = float(floors * FLOOR_H)
		self.hkey[key] = h
		return h

	def p(self, name, dx=0.0, dz=0.0, y=0.1):
		"""Benannte Stelle der handgebauten Karte (+ Versatz)."""
		q = self.points[name]
		return [round(q[0] + dx, 2), y, round(q[2] + dz, 2)]

	# ---------------------------------------------------------------- Orte
	def h(self, key):
		return self.hkey[key]

	def inside(self, key, dx=0.0, dz=0.0, level=0):
		h = self.hkey[key]
		return [round(h["p"][0] + dx, 2), round(level * FLOOR_H + 0.1, 2), round(h["p"][1] + dz, 2)]

	def door(self, key, out=3.0, along=0.0):
		"""Punkt auf dem Gehweg vor der Tür (out Meter vor der Front), along = seitlich."""
		h = self.hkey[key]
		side = h["door"]["side"]
		w, d = h["size"][0], h["size"][2]
		nx, nz = [(0, 1), (1, 0), (0, -1), (-1, 0)][side]
		tx, tz = -nz, nx
		return [round(h["p"][0] + nx * (d / 2 + out) + tx * along, 2), 0.1, round(h["p"][1] + nz * (d / 2 + out) + tz * along, 2)]

	def access(self, key):
		h = self.hkey[key]
		return [{"house": h["id"], "at": h["p"]}]

	# ---------------------------------------------------------------- Dinge
	def agents(self, at, weapons, spread=1.6, yaw=0.0, disguise=""):
		self.squad = []
		for i in range(4):
			pos = [round(at[0] + (i - 1.5) * spread, 2), 0.1, round(at[2], 2)]
			self.squad.append({"pos": pos, "level": 0, "yaw": yaw, "weapons": list(weapons[i % len(weapons)]),
				"disguise": disguise, "disguise_unit": "", "disguise_seconds": 0.0})
		self.camera["pivot"] = [at[0], 0.0, at[2]]

	def unit(self, role, at, weapon="", team="hostile", behavior="guard", level=None, yaw=0.0, spawn="start",
			alert=22.0, health=1.0, route=None, run=False, access=None, uid=None, orders=None, breaks=None):
		uid = uid or self.nid()
		lvl = level if level is not None else int(round((at[1] - 0.1) / FLOOR_H))
		u = {"id": uid, "kind": "person", "role": role, "weapon": weapon, "pos": [float(v) for v in at], "level": lvl,
			"yaw": float(yaw), "team": team, "behavior": behavior, "alert": float(alert), "health": float(health),
			"spawn": spawn, "patrol": {"mode": "loop", "run": run, "points": []}, "access": access or []}
		if route:
			u["behavior"] = "patrol"
			u["patrol"]["points"] = [{"pos": [float(v) for v in p], "level": 0} for p in route]
		if orders:
			u["orders"] = orders
		if breaks is not None:
			u["breaks"] = breaks
		self.units.append(u)
		return uid

	def squad_of(self, role, at, n, weapon="uzi", team="hostile", spawn="start", spread=2.2, alert=24.0,
			behavior="guard", access=None, health=1.0):
		out = []
		for k in range(n):
			a = (k / max(n, 1)) * 6.283
			import math
			p = [round(at[0] + math.cos(a) * spread * (1 if n > 1 else 0), 2), at[1],
				round(at[2] + math.sin(a) * spread * (1 if n > 1 else 0), 2)]
			w = weapon[k % len(weapon)] if isinstance(weapon, list) else weapon
			out.append(self.unit(role, p, w, team, behavior, spawn=spawn, alert=alert, access=access, health=health,
				yaw=self.rng.uniform(0, 360)))
		return out

	def spider(self, at, route=None, spawn="start", alert=45.0):
		uid = self.unit("soldier", at, "pulse_laser", "hostile", "guard", level=0, spawn=spawn, alert=alert)
		u = self.units[-1]
		u["kind"] = "spider"
		if route:
			u["behavior"] = "patrol"
			u["patrol"]["points"] = [{"pos": [float(v) for v in p], "level": 0} for p in route]
		return uid

	def disguise(self, role, unit="", seconds=0.0, slots=(0, 1, 2, 3)):
		"""Start als Klon: Rolle (oder Körper einer Missionsfigur) für die Agenten in slots."""
		for i in slots:
			self.squad[i]["disguise"] = role
			self.squad[i]["disguise_unit"] = unit
			self.squad[i]["disguise_seconds"] = float(seconds)

	def police_car(self, at, vehicle="car", crew=2, behavior="respond", team="hostile", spawn="start"):
		uid = self.nid()
		self.units.append({"id": uid, "kind": "police_vehicle", "vehicle": vehicle, "crew": crew, "role": "police",
			"weapon": "", "pos": [float(v) for v in at], "level": 0, "yaw": 0.0, "team": team, "behavior": behavior,
			"alert": 30.0, "health": 1.0, "spawn": spawn, "patrol": {"mode": "loop", "run": False, "points": []},
			"access": []})
		return uid

	def item(self, weapon, at, spawn="start"):
		iid = self.nid()
		lvl = int(round((at[1] - 0.1) / FLOOR_H))
		self.items.append({"id": iid, "weapon": weapon, "pos": [float(v) for v in at], "level": lvl, "spawn": spawn})
		return iid

	def zone(self, name, at, radius=6.0):
		zid = self.nid()
		lvl = int(round((at[1] - 0.1) / FLOOR_H))
		self.zones.append({"id": zid, "name": name, "pos": [float(v) for v in at], "level": lvl, "radius": float(radius)})
		return zid

	def obj(self, asset, at, yaw=0.0, indestructible=False, spawn="start", scale=1.0, height=0.0):
		oid = self.nid()
		self.objects.append({"id": oid, "asset": asset, "pos": [float(at[0]), float(height), float(at[2])],
			"yaw": float(yaw), "scale": scale, "indestructible": indestructible, "physics": "static", "spawn": spawn})
		return oid

	def prop(self, kind, at, yaw=0.0):
		pid = self.nid()
		self.props.append({"id": pid, "kind": kind, "pos": [float(at[0]), 0.0, float(at[2])], "yaw": float(yaw),
			"spawn": "start"})
		return pid

	# ---------------------------------------------------------------- Skript
	def objective(self, text, *when, mode="all"):
		oid = self.nid()
		self.objectives.append({"id": oid, "text": text, "mode": mode, "when": list(when)})
		return oid

	def rule(self, name, when, do, once=True, mode="all", enabled=True):
		rid = self.nid()
		self.rules.append({"id": rid, "name": name, "once": once, "mode": mode, "enabled": enabled, "when": list(when),
			"do": list(do)})
		return rid

	def radio(self, speaker, text, direction=""):
		"""Funkspruch im Einsatz: Meldung + (falls vertont) Ton überall. Liefert die Aktionen für eine Regel."""
		path = self.say("radio", speaker, text, direction)
		acts = [{"do": "message", "text": "%s: %s" % (speaker, text)}]
		if path:
			acts.append({"do": "sound", "file": path, "where": "everywhere", "zone": "", "object": "", "volume": 0.0,
				"wait": False})
		return acts

	def cutscene(self, name, shots, kind):
		"""shots: [(pos, zoom, yaw, pitch, speaker, text, direction, follow)] – speaker None = nur Bild/Text ohne Ton."""
		cid = self.nid()
		out = []
		for s in shots:
			pos, zoom, yaw, pitch, speaker, text, direction = s[:7]
			follow = s[7] if len(s) > 7 else ""
			audio = ""
			if speaker:
				audio = self.say(kind, speaker, text, direction)
				caption = "%s: %s" % (speaker, text)
			else:
				caption = text
				if text:
					self.text_only(kind, text)
			out.append({"pos": [float(v) for v in pos], "zoom": float(zoom), "yaw": float(yaw), "pitch": float(pitch),
				"move": 2.0, "hold": hold_for(text) if text else 2.0, "text": caption, "follow": follow,
				"audio": audio, "audio_volume": 0.0, "audio_wait": bool(audio)})
		self.cutscenes.append({"id": cid, "name": name, "letterbox": True, "music": "", "music_volume": 0.0, "shots": out})
		return cid

	def intro(self, shots):
		cid = self.cutscene("INTRO", shots, "intro")
		self.rule("INTRO", [C.start()], [{"do": "cutscene", "cutscene": cid}])
		return cid

	def after_intro(self, delay=2.0):
		"""Bedingung „Eröffnungssequenz vorbei (+ delay s)“ – für Funk-Tipps, die sonst unter der Sequenz liefen (die
		Missionsuhr läuft während der Sequenz mit). Setzt den Merker erst, wenn ihn jemand braucht."""
		for r in self.rules:
			if r["name"] == "INTRO" and not any(a.get("flag") == "intro_done" for a in r["do"]):
				r["do"] += [{"do": "wait", "seconds": float(delay)}, {"do": "flag", "flag": "intro_done"}]
		return C.flag("intro_done")

	def outro_and_win(self, shots, when, text="MISSION COMPLETE", mode="all"):
		cid = self.cutscene("OUTRO", shots, "outro")
		self.rule("VICTORY", when, [{"do": "cutscene", "cutscene": cid}, {"do": "win", "text": text}], mode=mode)
		return cid

	# ---------------------------------------------------------------- Briefing
	def briefing(self, speaker, text, direction=""):
		self.briefing_text = text
		self.brief["voice"] = self.say("briefing", speaker, text, direction)
		if not self.brief["sender"]:
			self.brief["sender"] = speaker

	def page(self, title, text):
		self.brief["pages"].append({"id": self.nid(), "title": title, "text": text, "image": "", "audio": "",
			"audio_volume": 0.0})

	def dossier(self, thing, title, text):
		self.brief["dossiers"].append({"id": self.nid(), "thing": thing, "title": title, "text": text, "image": ""})

	def marker(self, label, at, color="cyan", thing=""):
		self.brief["markers"].append({"id": self.nid(), "thing": thing, "pos": [float(at[0]), 0.0, float(at[2])],
			"label": label, "color": color})

	def armoury(self, weapons=None, choose=True, max_=4):
		self.brief["armoury"] = {"choose": choose, "weapons": weapons or [], "max": max_}

	# ---------------------------------------------------------------- Ausgabe
	def _lively_world(self):
		"""STADTLEBEN (Nutzer 2026-10-27: „warum sind die Städte leer, da sind ja keine Autos oder Zivilisten“): Jede Stadt
		mit Leben bekommt volle Passanten und vollen Verkehr. Ganz leer (Mond, Sperrgebiet) bleibt leer; keep_life = die
		Mission braucht ihre leise Stadt (Leiche verstecken bei Nacht)."""
		w = dict(self.world)
		if getattr(self, "keep_life", False) or (w.get("civilians", 1.0) <= 0.0 and w.get("traffic", 1.0) <= 0.0):
			return w
		w["civilians"] = 1.0
		w["traffic"] = 1.0
		return w

	def decorate(self):
		"""ORIGINAL-DEKO (Nutzer 2026-10-27: „nutze Deko aus Syndicate Wars Original, findest du im Editor“): Denkmal und
		Videowände auf Plätzen, je Innenhof Stücke nach Viertel (DECO_* in deco.py). Läuft einmal, NACH allem anderen
		(to_json) – so weicht die Deko jeder Figur, Zone, jedem Objekt und Haus aus (_deco_free)."""
		if self._decorated or not self.deco or not self.block_district:
			return
		self._decorated = True

		rng = random.Random(self.key + "/deco")
		self._deco_boxes = []
		for (bi, bj), dist in sorted(self.block_district.items()):
			cx, _, cz = self.block_center(bi, bj, 0.0)
			x0, x1, z0, z1 = self.block(bi, bj)
			if (bi, bj) in self.plazas:
				self._deco_place(rng, rng.choice(deco.MONUMENTS), cx, cz, rng.uniform(0, 360))
				inset = FRONT + 5.0
				for ex, ez, yaw in ((cx, z0 + inset, 0.0), (cx, z1 - inset, 180.0), (x0 + inset, cz, 90.0), (x1 - inset, cz, 270.0)):
					if rng.random() < 0.75:
						self._deco_place(rng, rng.choice(deco.BILLBOARDS), ex, ez, yaw)
				for _ in range(3):
					self._deco_place(rng, rng.choice(deco.SMALL), cx + rng.uniform(-14, 14), cz + rng.uniform(-14, 14),
						rng.uniform(0, 360))
				continue
			theme = deco.BY_DISTRICT.get(dist, deco.BY_DISTRICT["zentrum"])
			for _ in range(rng.randint(1, 3)):
				self._deco_place(rng, rng.choice(theme), cx + rng.uniform(-7, 7), cz + rng.uniform(-7, 7),
					rng.choice((0.0, 90.0, 180.0, 270.0)))

	def _deco_place(self, rng, asset, x, z, yaw):
		size = deco.size_of(asset)
		half = max(size[0], size[1]) / 2.0 + 0.8
		r = (x - half, z - half, x + half, z + half)
		if not self._free(r) or not self._clear_of_things(r) or not self._clear_of_roads(r):
			return False
		for b in self._deco_boxes:
			if r[0] < b[2] and r[2] > b[0] and r[1] < b[3] and r[3] > b[1]:
				return False
		self._deco_boxes.append(r)
		self.obj(asset, [round(x, 2), 0.0, round(z, 2)], yaw=yaw)
		return True

	def build_city(self):
		"""Einmal: Straßen und Häuser (layout.build), dann die Deko. Danach ändert sich die Stadt nicht mehr."""
		if self._built:
			return
		self._built = True
		if getattr(self, "handmade_data", None):
			return   # alles steht schon da – von Hand
		if self.lattice:
			layout.build(self)
			# BRÜCKEN über die Schlucht (Original-Straßenbrücke, unzerstörbar – sonst wäre der Stadtteil abgeschnitten); die
			# Höhe setzt to_json, wenn das Gelände feststeht
			self.bridge_objs = []
			for spot in getattr(self, "bridge_spots", []):
				oid = self.obj(layout.BRIDGE_ASSET, [spot["pos"][0], 0.0, spot["pos"][1]], yaw=spot["yaw"], indestructible=True)
				self.bridge_objs.append(oid)
		self.decorate()

	def to_json(self):
		import copy
		self.build_city()
		hm = getattr(self, "handmade_data", None)
		heights = layout.heights_from(hm.get("terrain", [])) if hm else (layout.heights(self) if self.lattice else None)
		surface = layout.surface_from(hm) if hm else {}
		out = copy.deepcopy({
			"format": "sw2-mission", "version": 2, "title": self.title, "briefing": self.briefing_text,
			"player_faction": self.faction, "campaign": self.campaign, "campaign_order": self.order,
			"world_city": self.world_city,
			"city": {"blocks": {}, "props": self.props, "removed": [], "objects": self.objects, "streets": {},
				"terrain": layout.encode(heights) if heights else {}, "surface": surface, "base": "freeform",
				"layout": {"v": 1, "map": {"size": float(self.map_size), "ground": self.ground}, "nodes": self.nodes,
					"roads": self.roads, "houses": self._houses_out(), "faces": self.faces, "lots": [], "landmarks": [],
					"plazas": [], "skywalks": [], "tunnels": getattr(self, "ug", {}).get("tunnels", []),
					"bridges": getattr(self, "ug", {}).get("bridges", []), "entrances": getattr(self, "ug", {}).get("entrances", []),
					"districts": {"cell": 11, "size": 90, "encoding": "u8-deflate-b64",
					"keys": ["zentrum", "finanz", "vergnuegen", "regierung", "industrie", "sport", "slums", "tempel", "wohnen"],
					"data": ""}, "road_v": 2}},
			"world": self._lively_world(), "squad": self.squad, "units": self.units, "items": self.items, "zones": self.zones,
			"cutscenes": self.cutscenes, "objectives": self.objectives, "fail": self.fail, "rules": self.rules,
			"brief": self.brief, "reward": self.reward, "editor": {"camera": self.camera},
		})
		if heights:
			self._lift(out, heights)
			gz = getattr(self, "gorge", None)
			for o in out["city"]["objects"]:
				if o["id"] in getattr(self, "bridge_objs", []) and gz:
					x, z = o["pos"][0], o["pos"][2]
					rim = layout.sample(heights, x, gz["line"]) if gz["axis"] == "row" else layout.sample(heights, gz["line"], z)
					o["pos"][1] = round(rim + 0.1 - layout.BRIDGE_DECK + 0.03, 3)
		import balance
		return balance.apply(self.key[:4], out)

	def _lift(self, d, heights):
		"""GELÄNDE: Höhen der Mission auf den Boden heben – im Sonderhaus auf dessen ebene Fläche (höchster Punkt unter dem
		Grundriss, wie terrain/house_builder), sonst auf das Gelände an der Stelle. Die Mission rechnet überall mit Boden 0."""
		pads = []
		for h in self.hkey.values():
			r = self._rect(h)
			top = max(layout.sample(heights, x, z) for x in (r[0], (r[0] + r[2]) / 2, r[2]) for z in (r[1], (r[1] + r[3]) / 2, r[3]))
			pads.append((r, top))

		def ground(x, z):
			for r, top in pads:
				if r[0] <= x <= r[2] and r[1] <= z <= r[3]:
					return top
			return layout.sample(heights, x, z)

		def lift(p):
			p[1] = round(float(p[1]) + ground(p[0], p[2]), 2)

		for u in d["units"]:
			lift(u["pos"])
			for pt in u.get("patrol", {}).get("points", []):
				lift(pt["pos"])
			for o in u.get("orders", []):
				for st in o.get("steps", []):
					if "pos" in st.get("to", {}):
						lift(st["to"]["pos"])
		for key in ("zones", "items", "squad"):
			for e in d[key]:
				lift(e["pos"])
		for c in d["cutscenes"]:
			for sh in c["shots"]:
				lift(sh["pos"])
		# Objekte und Requisiten auf den Boden: Das Spiel hebt nur an, was UNTER dem Boden steht (city_edits._grounded_object);
		# auf y = 0 über einer Senke am Hang schwebte ein Relaismast 2,8 m in der Luft (Durchspieltest ec02)
		for key in ("objects", "props"):
			for e in d["city"][key]:
				e["pos"][1] = round(ground(e["pos"][0], e["pos"][2]), 2)
		lift(d["editor"]["camera"]["pivot"])


class C:
	"""Bedingungen der Regelsprache (mission_data.gd COND_*)."""
	@staticmethod
	def start():
		return {"if": "start", "not": False}

	@staticmethod
	def time(s):
		return {"if": "time", "not": False, "seconds": float(s)}

	@staticmethod
	def dead(u, neg=False):
		return {"if": "dead", "not": neg, "unit": u}

	@staticmethod
	def all_dead():
		return {"if": "all_dead", "not": False}

	@staticmethod
	def in_zone(who, z, neg=False):
		return {"if": "in_zone", "not": neg, "who": who, "zone": z}

	@staticmethod
	def persuaded(u):
		return {"if": "persuaded", "not": False, "unit": u}

	@staticmethod
	def taken(i):
		return {"if": "taken", "not": False, "item": i}

	@staticmethod
	def delivered(i, z):
		return {"if": "delivered", "not": False, "item": i, "zone": z}

	@staticmethod
	def flag(f, neg=False):
		return {"if": "flag", "not": neg, "flag": f}

	@staticmethod
	def obj(o):
		return {"if": "objective", "not": False, "objective": o}

	@staticmethod
	def alarm():
		return {"if": "alarm", "not": False}

	@staticmethod
	def touched(o, who="any_agent", reach=2.0):
		return {"if": "touched", "not": False, "object": o, "who": who, "reach": float(reach)}

	@staticmethod
	def destroyed(o, neg=False):
		return {"if": "destroyed", "not": neg, "object": o}

	@staticmethod
	def counter(c, value, op="at_least"):
		return {"if": "counter", "not": False, "counter": c, "op": op, "value": float(value)}

	@staticmethod
	def timer(t):
		return {"if": "timer", "not": False, "timer": t}

	@staticmethod
	def cover_blown(by="any", who="any_agent", neg=False):
		return {"if": "cover_blown", "not": neg, "who": who, "by": by}

	@staticmethod
	def hq_down(faction, what="radar_down"):
		return {"if": "hq_down", "not": False, "faction": faction, "what": what}

	@staticmethod
	def health(who, percent):
		return {"if": "health", "not": False, "who": who, "percent": float(percent)}

	@staticmethod
	def damaged(o, percent=0.0):
		return {"if": "damaged", "not": False, "object": o, "percent": float(percent)}

	@staticmethod
	def agents_dead():
		return {"if": "agents_dead", "not": False}

	@staticmethod
	def orders_done(u, o="A"):
		return {"if": "orders_done", "not": False, "unit": u, "orders": o}

	@staticmethod
	def orders_step(u, step, o="A"):
		return {"if": "orders_step", "not": False, "unit": u, "orders": o, "step": int(step)}

	@staticmethod
	def bomb_armed(u="", neg=False):
		return {"if": "bomb_armed", "not": neg, "unit": u}

	@staticmethod
	def body_found(u=""):
		return {"if": "body_found", "not": False, "unit": u}

	@staticmethod
	def objective_not(o):
		return {"if": "objective", "not": True, "objective": o}


class A:
	"""Aktionen der Regelsprache (mission_data.gd ACT_*)."""
	@staticmethod
	def msg(text):
		return {"do": "message", "text": text}

	@staticmethod
	def wait(s):
		return {"do": "wait", "seconds": float(s)}

	@staticmethod
	def flag(f):
		return {"do": "flag", "flag": f}

	@staticmethod
	def alarm(units=None):
		return {"do": "alarm", "units": units or []}

	@staticmethod
	def spawn(units=(), objects=(), items=(), flash=False):
		return {"do": "spawn", "units": list(units), "objects": list(objects), "items": list(items),
			"effect": "flash" if flash else "none"}

	@staticmethod
	def remove(units=(), objects=(), items=(), flash=False):
		return {"do": "remove", "units": list(units), "objects": list(objects), "items": list(items),
			"effect": "flash" if flash else "none"}

	@staticmethod
	def move(u, z, run=True):
		return {"do": "move", "unit": u, "zone": z, "run": run}

	@staticmethod
	def win(text="MISSION COMPLETE"):
		return {"do": "win", "text": text}

	@staticmethod
	def fail(text):
		return {"do": "fail", "text": text}

	@staticmethod
	def explode(zone="", obj="", radius=8.0, damage=150.0, crater=True):
		return {"do": "explode", "where": "object" if obj else "zone", "zone": zone, "object": obj,
			"radius": float(radius), "damage": float(damage), "crater": crater}

	@staticmethod
	def destroy(objs):
		return {"do": "destroy", "objects": list(objs)}

	@staticmethod
	def shake(strength=1.0, s=1.0):
		return {"do": "shake", "strength": float(strength), "seconds": float(s)}

	@staticmethod
	def kill(units):
		return {"do": "kill", "units": list(units)}

	@staticmethod
	def heal(amount=50.0):
		return {"do": "heal", "amount": float(amount)}

	@staticmethod
	def give(weapon):
		return {"do": "give", "weapon": weapon}

	@staticmethod
	def counter(c, value=1.0, op="add"):
		return {"do": "counter", "counter": c, "op": op, "value": float(value)}

	@staticmethod
	def timer(t, seconds, text="TIME LEFT", show=True, op="start"):
		return {"do": "timer", "timer": t, "op": op, "seconds": float(seconds), "show": show, "text": text}

	@staticmethod
	def rule(r, on=True):
		return {"do": "rule", "rule": r, "on": on}

	@staticmethod
	def orders(u, o="A"):
		return {"do": "orders", "unit": u, "orders": o}

	@staticmethod
	def orders_stop(u):
		return {"do": "orders_stop", "unit": u}

	@staticmethod
	def detonate(u=""):
		return {"do": "detonate", "unit": u}

	@staticmethod
	def move_object(o, offset=(0.0, -3.0, 0.0), turn=0.0, seconds=2.0, back=False, wait=False):
		return {"do": "move_object", "object": o, "offset": [float(v) for v in offset], "turn": float(turn),
			"seconds": float(seconds), "ease": "smooth", "back": back, "wait": wait}

	@staticmethod
	def sound(file, where="everywhere", zone="", obj="", volume=0.0, wait=False):
		return {"do": "sound", "file": file, "where": where, "zone": zone, "object": obj, "volume": float(volume),
			"wait": wait}

	@staticmethod
	def music(file, fade=1.5, loop=True):
		return {"do": "music", "file": file, "fade": float(fade), "loop": loop}


class O:
	"""Schritte der NPC-Befehle (orders_data.gd)."""
	@staticmethod
	def go(zone=None, pos=None, item=None, unit=None, obj=None, run=False):
		to = {"zone": zone} if zone else {"item": item} if item else {"unit": unit} if unit else 			{"object": obj} if obj else {"pos": [float(v) for v in pos], "level": 0}
		return {"do": "go", "to": to, "gait": "run" if run else "walk"}

	@staticmethod
	def wait(s):
		return {"do": "wait", "seconds": float(s)}

	@staticmethod
	def bomb(weapon="remote_explosive", fuse=10.0):
		return {"do": "place_bomb", "weapon": weapon, "fuse": float(fuse)}

	@staticmethod
	def pick_up(item, run=False):
		return {"do": "pick_up", "item": item, "gait": "run" if run else "walk"}

	@staticmethod
	def drop(item="all"):
		return {"do": "drop", "item": item}

	@staticmethod
	def power_off():
		return {"do": "power_off"}

	@staticmethod
	def face(yaw):
		return {"do": "face", "yaw": float(yaw)}

	@staticmethod
	def leave():
		return {"do": "leave"}

	@staticmethod
	def plan(steps, start="script", then="stay", loop=False, oid="A", name="PLAN"):
		return [{"id": oid, "name": name, "start": start, "loop": loop, "then": then, "steps": list(steps)}]


def walk_orders(zones, then="stay", start="script", gait="walk", oid="A", name="ROUTE"):
	"""Befehlssatz: nacheinander zu den Zonen gehen."""
	return [{"id": oid, "name": name, "start": start, "loop": False, "then": then,
		"steps": [{"do": "go", "to": {"zone": z}, "gait": gait} for z in zones]}]


def write_mission(m, missions_dir):
	path = os.path.join(missions_dir, m.key + ".json")
	with open(path, "w", encoding="utf-8", newline="\n") as f:
		json.dump(m.to_json(), f, ensure_ascii=False, indent="\t")
	return path
