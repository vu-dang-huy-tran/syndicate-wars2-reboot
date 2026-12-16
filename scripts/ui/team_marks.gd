extends Node
## team_marks.gd – BODENRING DER VERBÜNDETEN. PARTEIEN + GEFUEHL (E2) (2026-11-23), Vertrag scratchpad e2/VERTRAG.md 6.4 (G12).
## Knoten „TeamMarks“ unter main, nur im VERSUS und in beiden Rollen: main._net_make_match_nodes legt ihn per load() an (nie preload,
## kein class_name) und ruft setup(main, net). Im Einzelspieler und im Koop wird die Datei nie geladen.
## RING   Jeder Agent eines FREMDEN Trupps im EIGENEN Team (Teamkamerad, Mensch oder Computer – gleich) bekommt einen dünnen Ring in der
##        Teamfarbe als KIND (innen RING_INNER, außen RING_OUTER, RING_Y über dem Boden, kein Schatten, keine Nummer); bei START.ffa
##        auch jeder feindliche Agent in SEINER Teamfarbe. Der eigene Trupp hat seinen Auswahlring (agent.gd) und bekommt keinen.
##        Bau wie der Auswahlring agent.gd:245-253: MeshLod.lod_copy(TorusMesh) und materials.emissive(Teamfarbe, RING_ENERGY) aus der
##        Materialbibliothek von main – dieselbe Shader-Art wie der vorhandene Ring, also keine neue Pipeline im GO-Bild (nicht
##        unshaded: unshaded verwirft EMISSION). Ein Netz für alle Ringe, ein Material je Team.
## NEBEL  Sichtbar wird ein Ring NIE, solange sein Agent die Meta net_fog trägt (walker.set_fog_hidden blendet sichtbare Kinder selbst
##        aus und wieder ein). Takt TICK_MS (2 Hz): toter Agent → Ring aus; lebend ohne net_fog → Ring an.
## Teams und Farben aus START (main.net_start) und mp_tuning (TEAM_COLORS, per load()), lokaler Spieler aus net.local_player. Keine
## Zufallszahl, keine ID, kein print je Bild. stats() {"rings", "us_total", "us_max", "frames"}.
## FARBEN RELATIV ZUM BETRACHTER (E4a (2026-11-23), Vertrag scratchpad e4/VERTRAG.md 6 und 2 (13)): Ein Teamkamerad trägt den Ring in
##        MpTuning.ALLY_COLOR (grün, einfacher Ring) statt in der Teamfarbe – Verbündete in Team B wirkten sonst rot wie Feinde.
##        Feindringe gibt es weiter NUR im FFA (START.ffa): Teamfarbe innen plus ein AUSSENRING in MpTuning.ENEMY_RING, so breit wie der
##        Innenring (RING_OUTER .. RING_OUTER + Breite), als zweiter Torus mit derselben emissiven Materialart (materials.emissive) –
##        als Kind des Innenrings, damit Nebel, Tod und Sichtbarkeit ihn mitnehmen. Teamfarben bleiben in Lobby, Wertung, KILL FEED.

const Squads = preload("res://scripts/net/squads.gd")
const MeshLod = preload("res://scripts/util/mesh_lod.gd")
const MP_TUNING_PATH := "res://scripts/net/mp_tuning.gd"
const RING_INNER := 0.46
const RING_OUTER := 0.52
const RING_Y := 0.04
const RING_ENERGY := 0.8
const TICK_MS := 500
const RING_NAME := "TeamRing"
const FOG := &"net_fog"
const GREY := Color(0.55, 0.58, 0.62)
## E4a (2026-11-23): Rückfall ohne mp_tuning (Spiegel von MpTuning.ALLY_COLOR / ENEMY_RING, reine Anzeige)
const ALLY_FALLBACK := Color(0.55, 1.0, 0.62)
const ENEMY_RING_FALLBACK := Color(0.55, 0.02, 0.04)
const OUTER_NAME := "TeamRingOuter"

var _main: Node = null
var _local := 0
var _ffa := false
var _colors: Array = []          # mp_tuning.TEAM_COLORS
var _grey := GREY
var _ally := ALLY_FALLBACK            # E4a (2026-11-23): Ring der Teamkameraden
var _enemy_ring := ENEMY_RING_FALLBACK   # E4a (2026-11-23): Außenring der Feinde (nur FFA)
var _mesh: Mesh = null
var _mesh_out: Mesh = null            # E4a (2026-11-23): Außenring (gleiche Breite wie der Innenring)
var _rings: Array = []           # [{"agent": Agent, "node": MeshInstance3D, "id": Instanz-ID des Agenten}]
var _squad_count := -1
var _next_tick := 0
var _us_total := 0
var _us_max := 0
var _frames := 0
var _st := {"built": 0, "turned_on": 0, "turned_off": 0, "skipped_fog": 0, "ally": 0, "enemy": 0, "outer": 0}


func _init() -> void:
	name = "TeamMarks"


## main._net_make_match_nodes (beide Rollen, nur Versus)
func setup(main: Node, net) -> void:
	_main = main
	var lp: Variant = (net as Object).get("local_player") if net != null and is_instance_valid(net) else null
	if lp != null and int(lp) > 0:
		_local = int(lp)
	else:
		var sq: Variant = main.get("squad") if main != null else null
		_local = int(sq.player) if sq != null and is_instance_valid(sq) else 1
	var start: Variant = main.get("net_start") if main != null else null
	_ffa = start is Dictionary and bool((start as Dictionary).get("ffa", false))
	if ResourceLoader.exists(MP_TUNING_PATH):
		var tune: Variant = load(MP_TUNING_PATH)
		if tune is Script:
			var consts: Dictionary = (tune as Script).get_script_constant_map()
			var cols: Variant = consts.get("TEAM_COLORS", [])
			if cols is Array:
				_colors = (cols as Array).duplicate()
			if consts.get("TEAM_GREY") is Color:
				_grey = consts["TEAM_GREY"]
			if consts.get("ALLY_COLOR") is Color:
				_ally = consts["ALLY_COLOR"]           # E4a (2026-11-23)
			if consts.get("ENEMY_RING") is Color:
				_enemy_ring = consts["ENEMY_RING"]     # E4a (2026-11-23)
	var torus := TorusMesh.new()
	torus.inner_radius = RING_INNER
	torus.outer_radius = RING_OUTER
	_mesh = MeshLod.lod_copy(torus)
	if _ffa:
		# E4a (2026-11-23): Außenring der Feinde, so breit wie der Innenring (nur im FFA gebraucht)
		var outer := TorusMesh.new()
		outer.inner_radius = RING_OUTER
		outer.outer_radius = RING_OUTER + (RING_OUTER - RING_INNER)
		_mesh_out = MeshLod.lod_copy(outer)
	_build()
	_next_tick = Time.get_ticks_msec() + TICK_MS


func _exit_tree() -> void:
	for e: Dictionary in _rings:
		var node: Variant = e["node"]
		if node != null and is_instance_valid(node):
			(node as Node).queue_free()
	_rings.clear()


## Zähler (Test, Vertrag e2 6.4/11)
func stats() -> Dictionary:
	var out := _st.duplicate()
	var on := 0
	for e: Dictionary in _rings:
		var node: Variant = e["node"]
		if node != null and is_instance_valid(node) and (node as Node3D).visible:
			on += 1
	out["rings"] = _rings.size()
	out["rings_on"] = on
	out["ffa"] = _ffa
	out["us_total"] = _us_total
	out["us_max"] = _us_max
	out["frames"] = _frames
	return out


func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec()
	if now < _next_tick:
		return
	var t0 := Time.get_ticks_usec()
	_next_tick = now + TICK_MS
	if Squads.count() != _squad_count:
		_build()
	_tick()
	var us := Time.get_ticks_usec() - t0
	_frames += 1
	_us_total += us
	if us > _us_max:
		_us_max = us


## Ringe für alle Teamkameraden (FFA: auch Feinde) anlegen – einmal je Agent; Lage aus dem Register
## E4a (2026-11-23): Teamkameraden ALLY_COLOR (einfacher Ring); Feinde (nur FFA) Teamfarbe + Außenring ENEMY_RING (Kind des Rings)
func _build() -> void:
	_squad_count = Squads.count()
	var lib: Variant = _main.get("materials") if _main != null and is_instance_valid(_main) else null
	if _mesh == null or lib == null or not (lib as Object).has_method("emissive"):
		return
	var own_sq: Variant = Squads.squad_of_player(_local)
	var own_team := int(own_sq.team) if own_sq != null else 0
	var have := {}
	for e: Dictionary in _rings:
		have[int(e["id"])] = true   # Instanz-IDs als Schlüssel (nie Knoten, Notiz dict-freed-keys-hang)
	for sq in Squads.squads():
		if sq == own_sq or not is_instance_valid(sq):
			continue
		var team := int(sq.team)
		if team != own_team and not _ffa:
			continue
		var ally := team == own_team
		var mat: Variant = (lib as Object).call("emissive", _ally if ally else _team_color(team), RING_ENERGY)
		var mat_out: Variant = null
		if not ally and _mesh_out != null:
			mat_out = (lib as Object).call("emissive", _enemy_ring, RING_ENERGY)
		for a in sq.agents:
			if not is_instance_valid(a) or have.has((a as Object).get_instance_id()):
				continue
			var ring := MeshInstance3D.new()
			ring.name = RING_NAME
			ring.mesh = _mesh
			ring.material_override = mat
			ring.position = Vector3(0.0, RING_Y, 0.0)
			ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			ring.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
			# Nebel: nie sichtbar anlegen, solange der Agent verdeckt ist (sonst verriete der Ring ihn)
			ring.visible = _wanted(a)
			if (a as Node).has_meta(FOG):
				_st["skipped_fog"] += 1
			if mat_out != null:
				# E4a (2026-11-23): Außenring als Kind des Rings – sichtbar genau dann, wenn der Ring es ist
				var rim := MeshInstance3D.new()
				rim.name = OUTER_NAME
				rim.mesh = _mesh_out
				rim.material_override = mat_out
				rim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				rim.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
				ring.add_child(rim)
				_st["outer"] += 1
			(a as Node).add_child(ring)
			_rings.append({"agent": a, "node": ring, "id": (a as Object).get_instance_id()})
			_st["built"] += 1
			_st["ally" if ally else "enemy"] += 1


## 2 Hz: tot → aus; lebend und ohne net_fog → an; im Nebel nichts anfassen (set_fog_hidden blendet selbst)
func _tick() -> void:
	for i in range(_rings.size() - 1, -1, -1):
		var e: Dictionary = _rings[i]
		var a: Variant = e["agent"]
		var node: Variant = e["node"]
		if a == null or not is_instance_valid(a) or node == null or not is_instance_valid(node):
			_rings.remove_at(i)
			continue
		var ring := node as Node3D
		if bool(a.get("is_dead")):
			if ring.visible:
				ring.visible = false
				_st["turned_off"] += 1
			continue
		if (a as Node).has_meta(FOG):
			continue
		if not ring.visible:
			ring.visible = true
			_st["turned_on"] += 1


static func _wanted(a) -> bool:
	return not bool(a.get("is_dead")) and not (a as Node).has_meta(FOG)


func _team_color(t: int) -> Color:
	if t < 1 or t > _colors.size() or not (_colors[t - 1] is Color):
		return _grey
	return _colors[t - 1]
