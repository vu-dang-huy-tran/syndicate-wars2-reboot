extends Node
## underground_view.gd – DIE UNTERGRUND-ANSICHT (Plan „Keller, Kellereingänge, Tunnel und Brücken“, 2026-10-19): treibt den
## Schnitt in den Boden über gezeigten Kellern und Tunneln. Bis zu Config.UNDERGROUND_MAX_CUTS gedrehte Schnittvolumen als
## Shader-Globals (sw2_cut_eye, sw2_cut0..3_c/_h, project.godot), ausgewertet von shaders/underground_cut.gdshaderinc in
## allen Bodenshadern, dazu die Holo-Glaskante (shaders/underground_glass.gdshader).
##   - Je Bild nur das Auge (sw2_cut_eye = Kameraposition, w = 1 sobald ein Platz offen ist) und die Glas-Quads; die
##     Volumen neu, wenn building_interiors.underground_changed feuert (oder floor_built eine wartende Ebene fertig meldet).
##   - Ein Volumen wird erst aktiv, wenn seine Geometrie steht (Etage samt Hülle gebaut) – sonst blitzte Leere auf.
##   - VOLUMEN eines Kellers: Grundriss + UndergroundKit.OUTER_GROW (genau die Außenflächen der Hülle), unten Fußboden -
##     UndergroundKit.SLAB, oben die Bodenhöhe + CUT_TOP_PAD. Das Polster gilt NUR für den Verwerfen-Test (Gehwegplatten,
##     Bordsteine liegen sicher drin); die Hülle endet an der echten Bodenhöhe. B2 deckt B1 mit ab – je Haus ist ohnehin nur
##     ein Etagenknoten sichtbar.
##   - Plätze nach "focus" (0 = Raum des ersten Ausgewählten, 1 = damit verbunden, 2 = Rest), dann nach Abstand zur Kamera.
##     Was keinen Platz bekommt, wird trotzdem gezeichnet, nur nicht aufgeschnitten.
##   - AUFDECKEN: Ein neuer Platz öffnet sich in REVEAL_TIME von der Mitte aus (h.w 0 -> 1, wächst in x/z).
##   - is_cut(p) ist das CPU-Abbild derselben Rechnung: combat._aim_trace und weapon_drops überspringen damit Bodentreffer,
##     die im Schnitt liegen (dort ist kein Boden zu sehen, also auch keiner zu treffen).
##   - LICHTLACHEN (Gruppe light_pools, flache Additiv-Quads auf dem Boden) schweben über einer offenen Grube: Sie werden
##     über layers = 0 ausgeblendet und mit ihren alten Ebenen zurückgeholt – NICHT über visible (das schaltet das
##     Grafik-Panel). Lampen und Möbel werden NICHT angefasst: light_culler schreibt visible je Takt neu, und eine Laterne
##     beleuchtet den Untergrund ohnehin nicht (SURFACE_LIGHT_MASK). Figuren und Wagen über der Grube stehen „auf Glas“.
##   - BLICKFÜHRUNG (Nutzer 2026-10-19 zum ersten Kellerbild: „sehr schwer zu erkennen“): Mit dim_above (setzt nur main.gd)
##     blendet sw2_ug_focus in Config.UNDERGROUND_DIM_FADE auf 1, solange ein Platz offen ist – der Umriss-Post-Process
##     (outline_dither) dunkelt dann alles außerhalb der Grube ab. Zu = sofort 0 (die Grube ist im selben Bild weg).
##     JEDES offene Volumen zählt als „drin“ (sw2_pit prüft alle vier Plätze) – Keller wie Tunnelfenster.
##   - TUNNEL (Etappe 2): Ein Tunnelraum (kind "tunnel", eine Annex-Hälfte) wird nicht ganz aufgeschnitten, sondern in einem
##     FENSTER von TUNNEL_WINDOW (30 m) längs der Röhre um focus_point. Die beiden Hälften derselben Röhre (gleiches
##     "passage", gleiche Achse) werden vorher zu EINEM Volumen verschmolzen – ein Platz statt zwei, damit Keller A, Tunnel
##     und Keller B zusammen nur drei der vier Plätze brauchen. Die Fenstermitte folgt dem Fokus weich (WINDOW_SPEED, alle
##     WINDOW_TICK neu erfragt), die Globals ändern sich dabei je Bild nur für den wandernden Platz. Die Box ist quer die
##     halbe lichte Breite + UndergroundKit.TUNNEL_WALL (= Außenfläche der Röhre), in der Höhe wie beim Keller. Ein Tunnel
##     wird erst aufgeschnitten, wenn passages.ensure_visual(passage) seine Röhre gebaut hat (sonst Leere).
##   - LANGE TUNNEL (Etappe 3, bis ~120 m, bis zu 2 Knicke): Eine Röhre kommt in mehreren Stücken (je Hälfte und Schenkel ein
##     Annex). Alle geraden Nachbarstücke derselben Röhre werden zu einem Raum verschmolzen (nicht nur ein Paar), jeder
##     Schenkel bleibt ein Raum. Das Fenster eines Schenkels, auf dem die Figur NICHT steht, schrumpft um ihren seitlichen
##     Abstand zu seiner Achse (Weg um den Knick, nicht Luftlinie): Ein Schenkel 40 m weiter öffnet sich nicht, nur weil die
##     Figur auf seine Verlängerung projiziert. Endet ein Fenster mitten in der Röhre, steht dort eine Schnittfläche
##     (UndergroundKit.window_cap: Straßenplatte über dem Raum, Wandstärken, Boden) – der Blick läuft nicht kantenlos unter
##     die Straße.
##   - KIOSKTREPPE (Etappe 3b, Nutzer: „treppe benutzen aniamtion, nicht beamen“): Solange jemand die echte Treppe unter einem
##     Kiosk geht, liefert passages.stair_spaces() einen Raum kind "stair" (UndergroundKit.kiosk_stair_space: Box = Außenflächen
##     der Schachthülle, ohne OUTER_GROW) und meldet Änderungen mit stairs_changed. Er läuft mit den Räumen des Kerns durch
##     dieselbe Verteilung; bei gleichem Fokus vor allen anderen (die Treppe des Ausgewählten zuerst). Der Platz öffnet Gehweg
##     und Kioskgrund um den Schacht; trägt der Raum seinen Kiosk ("kiosk"), öffnet/schließt die Ansicht ihn mit dem Platz
##     (UndergroundKit.kiosk_set_open: Schacht bauen und zeigen, Dach ausrastern, gemalte Treppe weg). Auf der GPU steht h.y
##     eines Treppenplatzes NEGATIV: underground_cut.gdshaderinc schneidet mit |h.y|, hebt aber für die Blickführung (sw2_pit)
##     die Box über die Straße – Figur und Kiosk an der Tür bleiben hell. Das CPU-Abbild (_volumes) bleibt positiv.
## main.gd legt den Knoten an (setup mit der Spielkamera), der Editor eine eigene Instanz mit der Editorkamera (ohne dim_above:
## keine Abdunklung). release() setzt die Globals zurück – auch beim Verlassen des Baums, damit die nächste Szene nie mit
## einem Loch startet.

const Config = preload("res://scripts/config.gd")
const UndergroundKit = preload("res://scripts/world/underground/underground_kit.gd")
const GLASS_SHADER := preload("res://shaders/underground_glass.gdshader")

const CUT_TOP_PAD := 0.25          # Oberkante der Schnittbox über dem Boden (nur Verwerfen-Test)
const REVEAL_TIME := 0.3           # so lange öffnet sich ein neuer Schnitt von der Mitte aus
const GLASS_LIFT := 0.03           # Glasquad so hoch über dem Boden
const GLASS_MARGIN := 0.3          # Glasquad so viel größer als die projizierte Öffnung
const POOL_TICK := 0.1             # Lichtlachen so oft neu prüfen (die Öffnung wandert mit der Kamera)
const TUNNEL_WINDOW := 400.0       # Schnittfenster längs eines Tunnels (m) – so lang, dass jeder Schenkel ganz offen steht (Nutzer 2026-10-25: kein Auf-/Abbau beim Gehen; vorher 30)
const WINDOW_TICK := 0.1           # so oft wird der Fokus der Tunnelfenster neu erfragt
const WINDOW_SPEED := 14.0         # m/s: so schnell rückt eine Fenstermitte dem Fokus nach (weich, kein Springen)
const WINDOW_MIN := 0.6            # kürzer als das: Fenster zu (Fokus weit weg in der anderen Hälfte)
const WINDOW_EPS := 0.005          # Fensteränderung darunter: keine neuen Globals
const MERGE_LATERAL := 0.3         # zwei Tunnelhälften gelten als eine Röhre: Achsen so nah beieinander …
const MERGE_GAP := 0.8             # … und höchstens so weit auseinander (Annexe überlappen sonst ohnehin 0,6 m)
const CAP_INSIDE := 0.4            # Fensterende so weit innerhalb der Röhre: dort eine Schnittfläche (window_cap)
const DEFAULT_ACCENT := Color(0.35, 0.95, 1.0)
const GLOBAL_EYE := "sw2_cut_eye"
const GLOBAL_FOCUS := "sw2_ug_focus"
const GLOBAL_C: Array[StringName] = [&"sw2_cut0_c", &"sw2_cut1_c", &"sw2_cut2_c", &"sw2_cut3_c"]
const GLOBAL_H: Array[StringName] = [&"sw2_cut0_h", &"sw2_cut1_h", &"sw2_cut2_h", &"sw2_cut3_h"]

## Aktive Schnittvolumen als CPU-Abbild der Globals, je {"c": Vector4, "h": Vector4} (Bedeutung wie sw2_cutN_c/_h, h.w =
## aktueller Aufdeck-Anteil). Statisch, damit is_cut ohne Verweis auf den Knoten fragt; release() leert es.
static var _volumes: Array = []
static var _eye := Vector3.ZERO      # Auge, mit dem die Globals zuletzt gesetzt wurden
static var _open := false            # sw2_cut_eye.w = 1

var _camera: Camera3D
var _interiors = null   # BuildingInteriors
var _passages = null    # Passages (Etappe 2), darf null sein
## je Platz {"key", "kind", "c": Vector4, "h": Vector4 (w = Ziel 1), "reveal", "top_y", "accent"}; Tunnel zusätzlich
## "base" (Vector3 Mitte der ganzen Röhre, y = Boxmitte), "yaw", "axis_x" (längs = lokales x), "half_len", "across",
## "hy", "focus_t"/"win_t" (Ziel/aktuelle Fenstermitte längs, m ab base), "open" (Fenster schneidet etwas)
var _slots: Array[Dictionary] = []
## Tunnelräume, deren Fenster beim letzten Neuaufbau nichts schnitt (Schlüssel) – _refresh_windows prüft, ob eins aufgeht
var _closed_tunnels: Array[String] = []
var _window_clock := 0.0
var _dirty := true
var _glass: Array[MeshInstance3D] = []
## je Platz [Schnittfläche am unteren, am oberen Fensterende] (nur Tunnelplätze; null sonst), Kinder dieses Knotens
var _caps: Array = []
var _glass_mesh: PlaneMesh
var _glass_material: ShaderMaterial
var _pool_candidates: Array[Dictionary] = []   # {"node": GeometryInstance3D, "slot": int}
var _hidden_pools := {}   # Instanz-ID -> {"node", "layers"}
var _pool_clock := 0.0
var _globals_clean := true   # Globals stehen auf „nichts offen“
## Alles außerhalb der Grube abdunkeln (sw2_ug_focus, outline_dither)? Nur die Spielansicht (main.gd) – der Editor nicht.
var dim_above := false
var _focus := 0.0            # zuletzt gesetztes sw2_ug_focus
## Kiosks, die diese Ansicht für einen Treppenplatz geöffnet hat (Instanz-ID -> Knoten) – schließen, wenn der Platz geht
var _opened_kiosks := {}


func _init() -> void:
	name = "UndergroundView"
	process_priority = 1000   # nach Kamera-Rig und Zwischensequenz: das Auge dieses Bildes


## Kamera, Gebäuderegister und (ab Etappe 2) Durchgangsregister übergeben. Spiel (main.gd) und Editor (EDIT-A, eigene
## Instanz mit der Editorkamera) gleich; passages darf null sein.
func setup(camera: Camera3D, interiors, passages = null) -> void:
	_camera = camera
	if _passages != passages:
		_disconnect_passages()
		_passages = passages
		if _passages != null and is_instance_valid(_passages) and _passages.has_signal("stairs_changed"):
			_passages.connect("stairs_changed", _on_changed)
	if _interiors != interiors:
		_disconnect_interiors()
		_interiors = interiors
		if _interiors != null:
			if _interiors.has_signal("underground_changed"):
				_interiors.connect("underground_changed", _on_changed)
			if _interiors.has_signal("floor_built"):
				_interiors.connect("floor_built", _on_floor_built)
	_dirty = true


## Kamera tauschen (Zwischensequenz, Editor).
func set_camera(c: Camera3D) -> void:
	_camera = c


## Liegt der Weltpunkt p in einem aktiven Schnitt (der Boden darüber ist für die Spielkamera ausgeblendet)? Dieselbe
## Regel wie sw2_cut_ground: Der Strahl Auge -> p trifft eine aktive Box, die hinter p liegt oder p enthält.
static func is_cut(p: Vector3) -> bool:
	if not _open:
		return false
	var d := p - _eye
	for v: Dictionary in _volumes:
		if _cut_box(_eye, d, v["c"], v["h"]):
			return true
	return false


## Alles abgeben: Globals auf „kein Schnitt“, Lichtlachen zurück, statische Volumen leeren, Verweise lösen. Läuft auch
## beim Verlassen des Baums.
func release() -> void:
	_restore_pools()
	_pool_candidates.clear()
	_slots.clear()
	_reset_globals()
	for g in _glass:
		if is_instance_valid(g):
			g.queue_free()   # Kinder dieses Knotens: kein remove_child mitten im Austritt aus dem Baum
	_glass.clear()
	_free_caps()
	_close_kiosks({})
	_disconnect_interiors()
	_disconnect_passages()
	_camera = null
	_interiors = null
	_passages = null


func _exit_tree() -> void:
	release()


func _on_changed() -> void:
	_dirty = true


func _on_floor_built(_entry, _level: int) -> void:
	_dirty = true


func _disconnect_passages() -> void:
	if _passages == null or not is_instance_valid(_passages) or not _passages.has_signal("stairs_changed"):
		return
	if _passages.is_connected("stairs_changed", _on_changed):
		_passages.disconnect("stairs_changed", _on_changed)


func _disconnect_interiors() -> void:
	if _interiors == null or not is_instance_valid(_interiors):
		return
	if _interiors.has_signal("underground_changed") and _interiors.is_connected("underground_changed", _on_changed):
		_interiors.disconnect("underground_changed", _on_changed)
	if _interiors.has_signal("floor_built") and _interiors.is_connected("floor_built", _on_floor_built):
		_interiors.disconnect("floor_built", _on_floor_built)


func _process(delta: float) -> void:
	if _dirty:
		_dirty = false
		_rebuild()
	if _slots.is_empty():
		if not _globals_clean:
			_reset_globals()
		return
	if _camera == null or not is_instance_valid(_camera) or not _camera.is_inside_tree():
		_close()   # ohne Kamera kein Auge: nichts schneidet, die Plätze bleiben für später
		return
	# Aufdecken: neue Plätze wachsen von der Mitte aus auf
	for i in _slots.size():
		var slot: Dictionary = _slots[i]
		var r: float = slot["reveal"]
		if r < 1.0:
			r = minf(1.0, r + delta / REVEAL_TIME) if REVEAL_TIME > 0.0 else 1.0
			slot["reveal"] = r
			_apply_slot(i, false)
	_step_windows(delta)
	var eye := _camera.global_position
	if not _open or not eye.is_equal_approx(_eye):
		_eye = eye
		RenderingServer.global_shader_parameter_set(GLOBAL_EYE, Vector4(eye.x, eye.y, eye.z, 1.0))
	_open = true
	_globals_clean = false
	_update_glass(eye)
	_update_caps()
	_fade_focus(delta)
	_pool_clock -= delta
	if _pool_clock <= 0.0:
		_pool_clock = POOL_TICK
		_update_pools()


## Volumen neu aus building_interiors.underground_spaces(): sortieren, auf die Plätze verteilen, Globals setzen.
## Plätze, deren Raum gleich bleibt, behalten ihren Aufdeck-Anteil (kein erneutes Aufgehen beim Umsortieren).
func _rebuild() -> void:
	var spaces: Array = []
	if _interiors != null and is_instance_valid(_interiors) and _interiors.has_method("underground_spaces"):
		spaces = _interiors.underground_spaces()
	# Kiosktreppen in Benutzung (Etappe 3b, passages.stair_spaces) – dieselbe Verteilung wie die Räume des Kerns
	if _passages != null and is_instance_valid(_passages) and _passages.has_method("stair_spaces"):
		var stairs: Variant = _passages.stair_spaces()
		if stairs is Array and not (stairs as Array).is_empty():
			var merged: Array = []   # untypisiert: der Kern liefert evtl. Array[Dictionary]
			merged.append_array(spaces)
			merged.append_array(stairs as Array)
			spaces = merged
	var eye := _camera.global_position if _camera != null and is_instance_valid(_camera) and _camera.is_inside_tree() \
		else Vector3.ZERO
	var usable := _prepare(spaces, true)
	usable.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var fa := int(a.get("focus", 2))
		var fb := int(b.get("focus", 2))
		if fa != fb:
			return fa < fb
		var sa := String(a.get("kind", "")) == "stair"
		var sb := String(b.get("kind", "")) == "stair"
		if sa != sb:
			return sa   # bei gleichem Fokus die Treppe zuerst: Dort ist die Figur gerade zu sehen
		return _space_center(a).distance_squared_to(eye) < _space_center(b).distance_squared_to(eye))
	var old := {}
	# Tunnel: Fenstermitte (Welt) behalten – ein Fokuswechsel oder ein mitwanderndes Stück von CORE schiebt das Fenster
	# weich, statt es springen zu lassen. In Welt gemerkt, weil sich die Mitte des Raums ("base") dabei verschiebt.
	var old_win := {}
	for slot: Dictionary in _slots:
		old[slot["key"]] = slot["reveal"]
		if slot.has("win_t"):
			var base: Vector3 = slot["base"]
			old_win[slot["key"]] = base + _along_dir(float(slot["yaw"]), bool(slot["axis_x"])) * float(slot["win_t"])
	_restore_pools()
	_slots.clear()
	_volumes.clear()
	_closed_tunnels.clear()
	for s: Dictionary in usable:
		if _slots.size() >= mini(Config.UNDERGROUND_MAX_CUTS, GLOBAL_C.size()):
			break
		var slot := _slot_of(s)
		if slot.is_empty():
			if String(s.get("kind", "")) == "tunnel":
				_closed_tunnels.append(str(s.get("key", "")))
			continue
		slot["reveal"] = float(old.get(slot["key"], 0.0 if REVEAL_TIME > 0.0 else 1.0))
		if old_win.has(slot["key"]):
			slot["win_t"] = _along_of(slot, old_win[slot["key"]])
			_tunnel_box(slot)
			if not bool(slot["open"]):
				slot["win_t"] = slot["focus_t"]   # das alte Fenster liegt außerhalb des neuen Stücks: direkt zum Fokus
				_tunnel_box(slot)
		_slots.append(slot)
	for i in GLOBAL_C.size():
		if i < _slots.size():
			_volumes.append({"c": Vector4.ZERO, "h": Vector4.ZERO})
			_apply_slot(i, true)
		else:
			RenderingServer.global_shader_parameter_set(GLOBAL_C[i], Vector4.ZERO)
			RenderingServer.global_shader_parameter_set(GLOBAL_H[i], Vector4.ZERO)
	if _slots.is_empty():
		_reset_globals()
	_sync_kiosks()
	_sync_glass()
	_sync_caps()
	_collect_pools()
	_pool_clock = 0.0
	_window_clock = WINDOW_TICK


## Globals eines Platzes aus dem Slot setzen (with_c: auch die Mitte). h.w = Aufdeck-Anteil, 0 bei einem Tunnelfenster,
## das gerade nichts schneidet. Hält das CPU-Abbild _volumes gleich.
func _apply_slot(i: int, with_c: bool) -> void:
	var slot: Dictionary = _slots[i]
	var h: Vector4 = slot["h"]
	var w := float(slot["reveal"]) if bool(slot.get("open", true)) else 0.0
	var hw := Vector4(h.x, h.y, h.z, w)
	var vol: Dictionary = _volumes[i]
	if with_c:
		RenderingServer.global_shader_parameter_set(GLOBAL_C[i], slot["c"])
		vol["c"] = slot["c"]
	# Kiosktreppe: h.y auf der GPU negativ (Kopf) – das CPU-Abbild bleibt positiv
	var gpu := Vector4(hw.x, -hw.y, hw.z, hw.w) if String(slot.get("kind", "")) == "stair" else hw
	RenderingServer.global_shader_parameter_set(GLOBAL_H[i], gpu)
	vol["h"] = hw


## Räume des Vertrags aufbereiten: nur Dictionaries, deren Geometrie steht (check_ready), Tunnel auf eine feste Form
## gebracht (_canonical) und die zwei Hälften derselben Röhre zu einem Raum verschmolzen (_merge_tunnel).
func _prepare(spaces: Array, check_ready: bool) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var tunnels := {}   # passage -> Array (kanonische Tunnelräume)
	for v: Variant in spaces:
		if not (v is Dictionary):
			continue
		var s: Dictionary = v
		if check_ready and not _geometry_ready(s):
			continue
		var c := _canonical(s)
		if c.is_empty():
			continue
		var passage := String(c.get("passage", ""))
		if String(c.get("kind", "basement")) == "tunnel" and passage != "":
			if not tunnels.has(passage):
				tunnels[passage] = []
			(tunnels[passage] as Array).append(c)
		else:
			out.append(c)
	for passage: String in tunnels:
		# alle geraden Nachbarstücke verschmelzen, bis nichts mehr passt (lange Röhre: je Schenkel ein Raum)
		var group: Array = tunnels[passage]
		var merged_any := group.size() > 1
		while merged_any:
			merged_any = false
			for i in group.size():
				for j in range(i + 1, group.size()):
					var merged := _merge_tunnel(group[i], group[j])
					if not merged.is_empty():
						group[i] = merged
						group.remove_at(j)
						merged_any = true
						break
				if merged_any:
					break
		for c: Dictionary in group:
			out.append(c)
	return out


## Tunnelraum in feste Form (Keller unverändert): "center" (x/z Mitte, y Boxmitte), "yaw", "axis_x" (längs = lokales x
## von Basis(UP, yaw)), "half_len" (halbe Länge), "across" (halbe lichte Breite + Wandstärke), "hy" (halbe Boxhöhe),
## "floor_y", "top_y", "focus_point". Welche Achse quer liegt, sagt "width" (lichte Breite), falls CORE sie mitgibt – sonst
## die kürzere. {} bei unbrauchbaren Maßen.
static func _canonical(s: Dictionary) -> Dictionary:
	if String(s.get("kind", "basement")) != "tunnel":
		return s
	var center := _space_center(s)
	var half := _half_of(s)
	if half.x <= 0.0 or half.z <= 0.0:
		return {}
	var floor_y := float(s.get("floor_y", center.y - half.y))
	var top_y := float(s.get("top_y", center.y + half.y))
	if top_y <= floor_y:
		return {}
	# Querachse: die Seite, deren halbe Länge der halben lichten Breite am nächsten liegt – aus dem Annex (CORE gibt ihn
	# mit, "_wid" = halbe lichte Breite) oder aus "width"; sonst die kürzere Seite (falsch nur bei Stummeln < Breite)
	var across_is_x := half.x <= half.z
	var w2 := -1.0
	var annex_v: Variant = s.get("annex")
	if annex_v is Dictionary and (annex_v as Dictionary).has("_wid"):
		w2 = float((annex_v as Dictionary)["_wid"])
	var width_v: Variant = s.get("width")
	if w2 < 0.0 and (width_v is float or width_v is int):
		w2 = float(width_v) / 2.0
	if w2 > 0.0:
		across_is_x = absf(half.x - w2) <= absf(half.z - w2)
	var lo := floor_y - UndergroundKit.SLAB
	var hi := top_y + CUT_TOP_PAD
	var out := s.duplicate()
	out["center"] = Vector3(center.x, (lo + hi) / 2.0, center.z)
	out["yaw"] = float(s.get("yaw", 0.0))
	out["axis_x"] = not across_is_x
	out["half_len"] = half.z if across_is_x else half.x
	out["across"] = (half.x if across_is_x else half.z) + UndergroundKit.TUNNEL_WALL
	out["hy"] = (hi - lo) / 2.0
	out["floor_y"] = floor_y
	out["top_y"] = top_y
	if not (s.get("focus_point") is Vector3):
		out["focus_point"] = center
	# Ganze Röhre dieses Stücks längs (m ab der Mitte): CORE schneidet lange Hälften schon selbst auf ein Fenster zu – die
	# Schnittflächen (window_cap) gehören nur an Fensterenden, hinter denen die Röhre wirklich weitergeht
	var half_len := float(out["half_len"])
	var t_lo := -half_len
	var t_hi := half_len
	if annex_v is Dictionary and (annex_v as Dictionary).get("center") is Vector2 and (annex_v as Dictionary).has("_len"):
		var ac: Vector2 = (annex_v as Dictionary)["center"]
		var along := _along_dir(float(out["yaw"]), bool(out["axis_x"]))
		var tc := Vector3(ac.x - center.x, 0.0, ac.y - center.z).dot(along)
		var full := float((annex_v as Dictionary)["_len"])
		t_lo = minf(t_lo, tc - full)
		t_hi = maxf(t_hi, tc + full)
	out["tube_lo"] = t_lo
	out["tube_hi"] = t_hi
	return out


## Zwei Hälften derselben Röhre zu einem Raum (gleiche Achse, Abstand der Achsen <= MERGE_LATERAL, Lücke <= MERGE_GAP);
## {} wenn sie nicht zusammenpassen (Knick am Teilungspunkt) – dann bekommt jede Hälfte ihren eigenen Platz.
static func _merge_tunnel(a: Dictionary, b: Dictionary) -> Dictionary:
	var da := _along_dir(float(a["yaw"]), bool(a["axis_x"]))
	var db := _along_dir(float(b["yaw"]), bool(b["axis_x"]))
	if absf(da.cross(db).y) > 0.05:
		return {}
	var ca: Vector3 = a["center"]
	var cb: Vector3 = b["center"]
	var rel := Vector3(cb.x - ca.x, 0.0, cb.z - ca.z)
	var tb := rel.dot(da)
	if (rel - da * tb).length() > MERGE_LATERAL:
		return {}
	var la := float(a["half_len"])
	var lb := float(b["half_len"])
	if absf(tb) - la - lb > MERGE_GAP:
		return {}
	var lo := minf(-la, tb - lb)
	var hi := maxf(la, tb + lb)
	# ganze Röhre (tube_lo/hi) beider Stücke im Rahmen von a; b kann entgegengesetzt liegen
	var sign_b := 1.0 if da.dot(db) >= 0.0 else -1.0
	var b_lo := float(b.get("tube_lo", -lb))
	var b_hi := float(b.get("tube_hi", lb))
	var tube_lo := minf(float(a.get("tube_lo", -la)), tb + (b_lo if sign_b > 0.0 else -b_hi))
	var tube_hi := maxf(float(a.get("tube_hi", la)), tb + (b_hi if sign_b > 0.0 else -b_lo))
	var floor_y := minf(float(a["floor_y"]), float(b["floor_y"]))
	var top_y := maxf(float(a["top_y"]), float(b["top_y"]))
	var y_lo := floor_y - UndergroundKit.SLAB
	var y_hi := top_y + CUT_TOP_PAD
	var mid := ca + da * ((lo + hi) / 2.0)
	var out := a.duplicate()
	out["center"] = Vector3(mid.x, (y_lo + y_hi) / 2.0, mid.z)
	out["half_len"] = (hi - lo) / 2.0
	out["tube_lo"] = tube_lo - (lo + hi) / 2.0
	out["tube_hi"] = tube_hi - (lo + hi) / 2.0
	out["across"] = maxf(float(a["across"]), float(b["across"]))
	out["hy"] = (y_hi - y_lo) / 2.0
	out["floor_y"] = floor_y
	out["top_y"] = top_y
	var fa := int(a.get("focus", 2))
	var fb := int(b.get("focus", 2))
	out["focus"] = mini(fa, fb)
	if fb < fa:
		out["focus_point"] = b["focus_point"]
	# Schlüssel aus den Stücken (stabil, solange dieselben Stücke verschmelzen; eine Röhre mit Knick hat mehrere Räume)
	var members: Array = []
	for part: Dictionary in [a, b]:
		var m: Variant = part.get("members")
		if m is Array:
			members.append_array(m)
		else:
			members.append(str(part.get("key", "")))
	members.sort()
	out["members"] = members
	out["key"] = "tunnel:%s|%s" % [String(a.get("passage", "")), ",".join(PackedStringArray(members))]
	return out


## Längsrichtung (Welt, waagrecht) einer Box mit Drehung yaw: lokales x oder z von Basis(UP, yaw) – wie der Shader.
static func _along_dir(yaw: float, axis_x: bool) -> Vector3:
	return Basis(Vector3.UP, yaw) * (Vector3.RIGHT if axis_x else Vector3.BACK)


## Halbe Maße eines Raums als Vector3 (Vector2 = x/z).
static func _half_of(s: Dictionary) -> Vector3:
	var half_v: Variant = s.get("half", Vector3.ZERO)
	if half_v is Vector3:
		return half_v
	if half_v is Vector2:
		return Vector3((half_v as Vector2).x, 0.0, (half_v as Vector2).y)
	return Vector3.ZERO


## Platz eines Tunnelraums (kanonisch): Fenster um den Fokus. {} wenn das Fenster nichts von dieser Röhre schneidet.
func _tunnel_slot(s: Dictionary) -> Dictionary:
	var accent_v: Variant = s.get("accent", DEFAULT_ACCENT)
	var slot := {
		"key": str(s.get("key", "tunnel@%s" % str(s["center"]))),
		"kind": "tunnel",
		"base": s["center"],
		"yaw": float(s["yaw"]),
		"axis_x": bool(s["axis_x"]),
		"half_len": float(s["half_len"]),
		"across": float(s["across"]),
		"hy": float(s["hy"]),
		"top_y": float(s["top_y"]),
		"accent": accent_v if accent_v is Color else DEFAULT_ACCENT,
		"open": true,
		"tube_lo": float(s.get("tube_lo", -float(s["half_len"]))),
		"tube_hi": float(s.get("tube_hi", float(s["half_len"]))),
	}
	var t := _along_of(slot, s["focus_point"])
	slot["focus_t"] = t
	slot["win_t"] = t
	slot["focus_lat"] = _lateral_of(slot, s["focus_point"])
	_tunnel_box(slot)
	if not bool(slot["open"]):
		return {}
	return slot


## Lage eines Punkts längs der Röhre (m ab der Mitte, ungeklemmt).
static func _along_of(slot: Dictionary, p: Variant) -> float:
	if not (p is Vector3):
		return 0.0
	var base: Vector3 = slot["base"]
	var q: Vector3 = p
	return Vector3(q.x - base.x, 0.0, q.z - base.z).dot(_along_dir(float(slot["yaw"]), bool(slot["axis_x"])))


## Seitlicher Abstand eines Punkts von der Röhre (m außerhalb ihrer Außenfläche, 0 = drin oder darüber). Für Schenkel mit
## Knick: So weit muss die Figur noch um die Ecke gehen, ehe sie auf diesem Schenkel steht.
static func _lateral_of(slot: Dictionary, p: Variant) -> float:
	if not (p is Vector3):
		return 0.0
	var base: Vector3 = slot["base"]
	var q: Vector3 = p
	var along := _along_dir(float(slot["yaw"]), bool(slot["axis_x"]))
	var rel := Vector3(q.x - base.x, 0.0, q.z - base.z)
	var side := (rel - along * rel.dot(along)).length()
	return maxf(side - float(slot["across"]), 0.0)


## Box des Tunnelfensters aus win_t: [t - r, t + r] geschnitten mit der Röhre, r = TUNNEL_WINDOW/2 minus dem seitlichen
## Abstand des Fokus (focus_lat, Weg um einen Knick); "open" = false, wenn kürzer als WINDOW_MIN.
static func _tunnel_box(slot: Dictionary) -> void:
	var half_len := float(slot["half_len"])
	var t := float(slot["win_t"])
	var reach := TUNNEL_WINDOW / 2.0 - float(slot.get("focus_lat", 0.0))
	var lo := maxf(-half_len, t - reach)
	var hi := minf(half_len, t + reach)
	slot["open"] = reach > 0.0 and hi - lo >= WINDOW_MIN
	slot["lo"] = lo
	slot["hi"] = hi
	if not bool(slot["open"]):
		hi = lo + WINDOW_MIN
	var base: Vector3 = slot["base"]
	var yaw := float(slot["yaw"])
	var c := base + _along_dir(yaw, bool(slot["axis_x"])) * ((lo + hi) / 2.0)
	var half_along := (hi - lo) / 2.0
	var across := float(slot["across"])
	var hy := float(slot["hy"])
	slot["c"] = Vector4(c.x, base.y, c.z, yaw)
	slot["h"] = Vector4(half_along, hy, across, 1.0) if bool(slot["axis_x"]) else Vector4(across, hy, half_along, 1.0)


## Tunnelfenster weiterschieben: alle WINDOW_TICK den Fokus neu erfragen, je Bild die Mitte weich nachziehen und nur bei
## einer Änderung die Globals des Platzes setzen. Ohne Tunnelplatz kostet das eine Schleife über höchstens vier Plätze.
func _step_windows(delta: float) -> void:
	var any := not _closed_tunnels.is_empty()
	for slot: Dictionary in _slots:
		if String(slot.get("kind", "")) == "tunnel":
			any = true
			break
	if not any:
		return
	_window_clock -= delta
	if _window_clock <= 0.0:
		_window_clock = WINDOW_TICK
		_refresh_windows()
	for i in _slots.size():
		var slot: Dictionary = _slots[i]
		if String(slot.get("kind", "")) != "tunnel":
			continue
		var cur := float(slot["win_t"])
		var goal := float(slot["focus_t"])
		if absf(goal - cur) <= WINDOW_EPS:
			continue
		slot["win_t"] = move_toward(cur, goal, WINDOW_SPEED * delta)
		_tunnel_box(slot)
		_apply_slot(i, true)


## Fokus der Tunnelfenster neu aus underground_spaces (ohne Geometrie-Prüfung: die Röhre steht ja schon). Verschwundene
## Räume bleiben, bis underground_changed neu sortieren lässt.
func _refresh_windows() -> void:
	if _interiors == null or not is_instance_valid(_interiors) or not _interiors.has_method("underground_spaces"):
		return
	var by_key := {}
	for s: Dictionary in _prepare(_interiors.underground_spaces(), false):
		by_key[str(s.get("key", ""))] = s
	for i in _slots.size():
		var slot: Dictionary = _slots[i]
		if String(slot.get("kind", "")) != "tunnel":
			continue
		var s: Variant = by_key.get(slot["key"])
		if s is Dictionary:
			slot["focus_t"] = _along_of(slot, (s as Dictionary).get("focus_point"))
			# seitlicher Abstand geändert (Figur geht auf einem anderen Schenkel): Fensterlänge sofort neu
			var lat := _lateral_of(slot, (s as Dictionary).get("focus_point"))
			if absf(lat - float(slot.get("focus_lat", 0.0))) > WINDOW_EPS:
				slot["focus_lat"] = lat
				_tunnel_box(slot)
				_apply_slot(i, true)
	# Schenkel, deren Fenster beim letzten Neuaufbau zu war (Figur weit weg um einen Knick): geht eins auf, neu verteilen –
	# underground_changed feuert dafür nicht (der Raum selbst ändert sich nicht)
	if _slots.size() < mini(Config.UNDERGROUND_MAX_CUTS, GLOBAL_C.size()):
		for key: String in _closed_tunnels:
			var s: Variant = by_key.get(key)
			if s is Dictionary and not _tunnel_slot(s as Dictionary).is_empty():
				_dirty = true
				break


## Steht die Geometrie des Raums? Ein Keller erst, wenn seine Etage gebaut ist (entry.floors hat die Ebene) – CORE meldet
## ohnehin nur gezeigte Räume, das hier ist die Sicherung gegen ein Volumen über einer noch leeren Grube. Ein Tunnel erst,
## wenn passages.ensure_visual seine Röhre gebaut hat (baut sie bei Bedarf, ~1 ms); ohne Passages-Register oder ohne
## "passage" im Raum gilt er als bereit.
func _geometry_ready(s: Dictionary) -> bool:
	var kind := String(s.get("kind", "basement"))
	if kind == "stair":
		# Kiosktreppe: den Schacht jetzt bauen (einmal, ~1 ms), sonst schnitte die Box ins Leere; ohne Kiosk gilt sie als bereit
		var kiosk: Variant = s.get("kiosk")
		if kiosk is Node and is_instance_valid(kiosk) and (kiosk as Node).has_meta("stair_plan"):
			return UndergroundKit.kiosk_ensure_stair(kiosk as Node)
		return true
	if kind == "tunnel":
		var passage := String(s.get("passage", ""))
		if passage == "" or _passages == null or not is_instance_valid(_passages) or not _passages.has_method("ensure_visual"):
			return true
		return bool(_passages.ensure_visual(passage))
	if kind != "basement":
		return true
	var entry: Variant = s.get("entry")
	if entry == null or not (entry is Object):
		return true
	var floors: Variant = (entry as Object).get("floors")
	if floors is Dictionary:
		return (floors as Dictionary).has(int(s.get("level", -1)))
	return true


## Weltmitte eines Raums (nur zum Sortieren).
static func _space_center(s: Dictionary) -> Vector3:
	var c: Variant = s.get("center", Vector3.ZERO)
	if c is Vector3:
		return c
	if c is Vector2:
		return Vector3((c as Vector2).x, 0.0, (c as Vector2).y)
	return Vector3.ZERO


## Platz aus einem Raum des Vertrags (building_interiors.underground_spaces):
##   center (x/z = Grundrissmitte), half (x/z = HALBER GRUNDRISS, ohne Wand), yaw, floor_y (Welt-Fußboden der gezeigten
##   Ebene), top_y (Bodenhöhe darüber, Unterkante des Hauses). Box: x/z = half + OUTER_GROW, y = floor_y - SLAB bis
##   top_y + CUT_TOP_PAD. Fehlen floor_y/top_y, gilt center.y ± half.y.
func _slot_of(s: Dictionary) -> Dictionary:
	if String(s.get("kind", "basement")) == "tunnel":
		return _tunnel_slot(s)
	if String(s.get("kind", "basement")) == "stair":
		return _stair_slot(s)
	var center := _space_center(s)
	var half_v: Variant = s.get("half", Vector3.ZERO)
	var half := Vector3.ZERO
	if half_v is Vector3:
		half = half_v
	elif half_v is Vector2:
		half = Vector3((half_v as Vector2).x, 0.0, (half_v as Vector2).y)
	if half.x <= 0.0 or half.z <= 0.0:
		return {}
	var floor_y := float(s.get("floor_y", center.y - half.y))
	var top_y := float(s.get("top_y", center.y + half.y))
	if top_y <= floor_y:
		return {}
	var lo := floor_y - UndergroundKit.SLAB
	var hi := top_y + CUT_TOP_PAD
	var yaw := float(s.get("yaw", 0.0))
	var accent_v: Variant = s.get("accent", DEFAULT_ACCENT)
	var accent: Color = accent_v if accent_v is Color else DEFAULT_ACCENT
	return {
		"key": str(s.get("key", "%s@%s" % [str(s.get("kind", "")), str(center)])),
		"kind": "basement",
		"c": Vector4(center.x, (lo + hi) / 2.0, center.z, yaw),
		"h": Vector4(half.x + UndergroundKit.OUTER_GROW, (hi - lo) / 2.0, half.z + UndergroundKit.OUTER_GROW, 1.0),
		"top_y": top_y,
		"accent": accent,
	}


## Platz einer Kiosktreppe (Kopf): Box = center ± half (die halben AUSSENMASSE der Schachthülle, kein OUTER_GROW), in der Höhe
## floor_y - SLAB bis top_y + CUT_TOP_PAD wie beim Keller, gedreht um yaw. "kiosk" (falls mitgegeben) öffnet _sync_kiosks.
func _stair_slot(s: Dictionary) -> Dictionary:
	var center := _space_center(s)
	var half := _half_of(s)
	if half.x <= 0.0 or half.z <= 0.0:
		return {}
	var floor_y := float(s.get("floor_y", center.y - half.y))
	var top_y := float(s.get("top_y", center.y + half.y))
	if top_y <= floor_y:
		return {}
	var lo := floor_y - UndergroundKit.SLAB
	var hi := top_y + CUT_TOP_PAD
	var accent_v: Variant = s.get("accent", DEFAULT_ACCENT)
	var slot := {
		"key": str(s.get("key", "stair@%s" % str(center))),
		"kind": "stair",
		"c": Vector4(center.x, (lo + hi) / 2.0, center.z, float(s.get("yaw", 0.0))),
		"h": Vector4(half.x, (hi - lo) / 2.0, half.z, 1.0),
		"top_y": top_y,
		"accent": accent_v if accent_v is Color else DEFAULT_ACCENT,
	}
	var kiosk: Variant = s.get("kiosk")
	if kiosk is Node and is_instance_valid(kiosk):
		slot["kiosk"] = kiosk
	return slot


## Kiosks der Treppenplätze öffnen, alle anderen, die diese Ansicht geöffnet hatte, schließen.
func _sync_kiosks() -> void:
	var keep := {}
	for slot: Dictionary in _slots:
		var kiosk: Variant = slot.get("kiosk")
		if kiosk is Node and is_instance_valid(kiosk):
			var id := (kiosk as Node).get_instance_id()
			keep[id] = kiosk
			if not _opened_kiosks.has(id):
				UndergroundKit.kiosk_set_open(kiosk as Node, 1.0)
	_close_kiosks(keep)
	_opened_kiosks = keep


## Geöffnete Kiosks schließen, außer denen in keep (Instanz-ID -> Knoten).
func _close_kiosks(keep: Dictionary) -> void:
	for id: int in _opened_kiosks:
		if keep.has(id):
			continue
		var kiosk: Variant = _opened_kiosks[id]
		if is_instance_valid(kiosk):
			UndergroundKit.kiosk_set_open(kiosk as Node, 0.0)
	if keep.is_empty():
		_opened_kiosks.clear()


## Blickführung einblenden (siehe Kopf): sw2_ug_focus läuft in UNDERGROUND_DIM_FADE auf 1 (ohne dim_above auf 0).
func _fade_focus(delta: float) -> void:
	var want := 1.0 if dim_above else 0.0
	if is_equal_approx(_focus, want):
		return
	var fade := maxf(Config.UNDERGROUND_DIM_FADE, 0.01)
	_focus = move_toward(_focus, want, delta / fade)
	RenderingServer.global_shader_parameter_set(GLOBAL_FOCUS, _focus)


func _clear_focus() -> void:
	_focus = 0.0
	RenderingServer.global_shader_parameter_set(GLOBAL_FOCUS, 0.0)


## Alle Plätze zu und leer (kein Raum gezeigt, release). Nur mit leerem _slots aufrufen – _volumes folgt _slots.
func _reset_globals() -> void:
	RenderingServer.global_shader_parameter_set(GLOBAL_EYE, Vector4.ZERO)
	_clear_focus()
	for i in GLOBAL_C.size():
		RenderingServer.global_shader_parameter_set(GLOBAL_C[i], Vector4.ZERO)
		RenderingServer.global_shader_parameter_set(GLOBAL_H[i], Vector4.ZERO)
	_volumes.clear()
	_open = false
	_globals_clean = true
	_hide_glass()


## Nur das Auge zu (Kamera weg): nichts schneidet, Plätze und Volumen bleiben stehen; _process öffnet wieder.
func _close() -> void:
	if _open:
		RenderingServer.global_shader_parameter_set(GLOBAL_EYE, Vector4.ZERO)
		_clear_focus()
	_open = false
	_hide_glass()


func _hide_glass() -> void:
	for g in _glass:
		if is_instance_valid(g):
			g.visible = false
	_hide_caps()


# ------------------------------------------------------------------------------------------------------------------
#  Schnittflächen an den Enden eines Tunnelfensters (UndergroundKit.window_cap)
# ------------------------------------------------------------------------------------------------------------------

## Je Tunnelplatz zwei Schnittflächen bereitstellen (Maße aus dem Platz; ein Mesh wird nur neu gebaut, wenn sich Breite
## oder Höhe ändern – underground_changed kommt bei langen Hälften jeden Meter). Andere Plätze: keine.
func _sync_caps() -> void:
	while _caps.size() < _slots.size():
		_caps.append(null)
	for i in _caps.size():
		var pair: Variant = _caps[i]
		var slot: Dictionary = _slots[i] if i < _slots.size() else {}
		if slot.is_empty() or String(slot.get("kind", "")) != "tunnel":
			if pair is Array:
				for cap: Variant in pair:
					if is_instance_valid(cap):
						(cap as Node3D).visible = false
			continue
		var w2 := maxf(float(slot["across"]) - UndergroundKit.TUNNEL_WALL, 0.6)
		var base: Vector3 = slot["base"]
		var floor_y := base.y - float(slot["hy"]) + UndergroundKit.SLAB
		var height := float(slot["top_y"]) - floor_y
		var dims := Vector3(w2, height, 0.0)
		var accent: Color = slot.get("accent", DEFAULT_ACCENT)
		if pair is Array and (pair as Array).size() == 2 and is_instance_valid((pair as Array)[0]) \
				and is_instance_valid((pair as Array)[1]):
			var old: Node3D = (pair as Array)[0]
			var old_dims: Variant = old.get_meta("dims", Vector3.ZERO)
			if old_dims is Vector3 and (old_dims as Vector3).is_equal_approx(dims):
				for cap: Node3D in pair:
					(cap as GeometryInstance3D).set_instance_shader_parameter("accent", accent)
				continue
			for cap: Node3D in pair:
				cap.queue_free()
		var made: Array = []
		for e in 2:
			var cap := UndergroundKit.window_cap(w2 * 2.0, height, accent)
			cap.name = "WindowCap_%d_%d" % [i, e]
			cap.top_level = true
			cap.visible = false
			cap.set_meta("dims", dims)
			add_child(cap)
			made.append(cap)
		_caps[i] = made


## Schnittflächen an die Fensterenden legen (je Bild, nur Transform): ein Ende, das mindestens CAP_INSIDE innerhalb der
## Röhre liegt, bekommt seine Fläche; ein Ende an der Röhre selbst (Fassade, Knick) nicht – dort ist echte Wand.
func _update_caps() -> void:
	for i in _caps.size():
		var pair: Variant = _caps[i]
		if not (pair is Array) or (pair as Array).size() != 2:
			continue
		var slot: Dictionary = _slots[i] if i < _slots.size() else {}
		var show := not slot.is_empty() and String(slot.get("kind", "")) == "tunnel" and bool(slot.get("open", false))
		var tube_lo := float(slot.get("tube_lo", -float(slot.get("half_len", 0.0))))
		var tube_hi := float(slot.get("tube_hi", float(slot.get("half_len", 0.0))))
		var lo := float(slot.get("lo", 0.0))
		var hi := float(slot.get("hi", 0.0))
		var r := float(slot.get("reveal", 1.0))
		var mid := (lo + hi) / 2.0
		var half := (hi - lo) / 2.0 * r
		for e in 2:
			var cap := (pair as Array)[e] as Node3D
			if cap == null or not is_instance_valid(cap):
				continue
			var t := mid - half if e == 0 else mid + half
			var inside := t > tube_lo + CAP_INSIDE if e == 0 else t < tube_hi - CAP_INSIDE
			if not show or not inside or half < 0.3:
				cap.visible = false
				continue
			var base: Vector3 = slot["base"]
			var along := _along_dir(float(slot["yaw"]), bool(slot["axis_x"]))
			var floor_y := base.y - float(slot["hy"]) + UndergroundKit.SLAB
			var at := Vector3(base.x, floor_y, base.z) + along * t
			cap.global_transform = Transform3D(Basis(Vector3.UP.cross(along).normalized(), Vector3.UP, along), at)
			cap.visible = true


func _hide_caps() -> void:
	for pair: Variant in _caps:
		if pair is Array:
			for cap: Variant in pair:
				if is_instance_valid(cap):
					(cap as Node3D).visible = false


func _free_caps() -> void:
	for pair: Variant in _caps:
		if pair is Array:
			for cap: Variant in pair:
				if is_instance_valid(cap):
					(cap as Node).queue_free()
	_caps.clear()


# ------------------------------------------------------------------------------------------------------------------
#  Rechnung (CPU-Abbild von underground_cut.gdshaderinc – wer dort etwas ändert, ändert es hier mit)
# ------------------------------------------------------------------------------------------------------------------

## Strahl o + t * d gegen die gedrehte Box (c, hh). Liefert (t_near, t_far).
static func _box_ray(o: Vector3, d: Vector3, c: Vector4, hh: Vector3) -> Vector2:
	var cs := cos(c.w)
	var sn := sin(c.w)
	var lo := o - Vector3(c.x, c.y, c.z)
	lo = Vector3(cs * lo.x - sn * lo.z, lo.y, sn * lo.x + cs * lo.z)
	var ld := Vector3(cs * d.x - sn * d.z, d.y, sn * d.x + cs * d.z)
	ld = Vector3(_nonzero(ld.x), _nonzero(ld.y), _nonzero(ld.z))
	var t0 := Vector3((-hh.x - lo.x) / ld.x, (-hh.y - lo.y) / ld.y, (-hh.z - lo.z) / ld.z)
	var t1 := Vector3((hh.x - lo.x) / ld.x, (hh.y - lo.y) / ld.y, (hh.z - lo.z) / ld.z)
	var a := Vector3(minf(t0.x, t1.x), minf(t0.y, t1.y), minf(t0.z, t1.z))
	var b := Vector3(maxf(t0.x, t1.x), maxf(t0.y, t1.y), maxf(t0.z, t1.z))
	return Vector2(maxf(maxf(a.x, a.y), a.z), minf(minf(b.x, b.y), b.z))


static func _nonzero(v: float) -> float:
	return (-1.0 if v < 0.0 else 1.0) * maxf(absf(v), 1e-5)


static func _cut_box(eye: Vector3, d: Vector3, c: Vector4, h: Vector4) -> bool:
	if h.w <= 0.0:
		return false
	var t := _box_ray(eye, d, c, Vector3(h.x * h.w, h.y, h.z * h.w))
	return t.x <= t.y and t.y >= 1.0


# ------------------------------------------------------------------------------------------------------------------
#  Holo-Glaskante: je Platz ein additives Quad über der projizierten Öffnung
# ------------------------------------------------------------------------------------------------------------------

func _sync_glass() -> void:
	if _glass_mesh == null:
		_glass_mesh = PlaneMesh.new()   # waagrecht (FACE_Y), 1 × 1 m – das Transform skaliert auf die Öffnung
		_glass_mesh.size = Vector2.ONE
		_glass_material = ShaderMaterial.new()
		_glass_material.shader = GLASS_SHADER
		UndergroundKit.tune_glass(_glass_material)   # Kantenstärke aus Config (UNDERGROUND_RIM_*, Nutzer: „viel zu stark am leuchten“)
	while _glass.size() < _slots.size():
		var g := MeshInstance3D.new()
		g.name = "CutGlass_%d" % _glass.size()
		g.mesh = _glass_mesh
		g.material_override = _glass_material
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		g.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		g.top_level = true
		g.visible = false
		add_child(g)
		_glass.append(g)
	for i in _glass.size():
		var g := _glass[i]
		if i < _slots.size():
			g.set_instance_shader_parameter("slot", i)
			g.set_instance_shader_parameter("accent", _slots[i]["accent"])
		else:
			g.visible = false


## Glasquads auf die Fläche legen, die der Schnitt vom Auge aus öffnet: die 8 Boxecken vom Auge aus auf die Ebene
## Boden + GLASS_LIFT projiziert, deren x/z-Hülle + GLASS_MARGIN. Ecken über dem Auge gibt es bei der Draufsicht nicht.
func _update_glass(eye: Vector3) -> void:
	for i in _slots.size():
		if i >= _glass.size():
			break
		var slot: Dictionary = _slots[i]
		var g := _glass[i]
		if not bool(slot.get("open", true)):
			g.visible = false   # Tunnelfenster schneidet gerade nichts
			continue
		var c: Vector4 = slot["c"]
		var h: Vector4 = slot["h"]
		var r: float = slot["reveal"]
		var plane_y: float = float(slot["top_y"]) + GLASS_LIFT
		var basis := Basis(Vector3.UP, c.w)
		var lo := Vector2(INF, INF)
		var hi := Vector2(-INF, -INF)
		for k in 8:
			var corner := Vector3(h.x * r * (1.0 if (k & 1) != 0 else -1.0), h.y * (1.0 if (k & 2) != 0 else -1.0),
				h.z * r * (1.0 if (k & 4) != 0 else -1.0))
			var w := Vector3(c.x, c.y, c.z) + basis * corner
			var p := Vector2(w.x, w.z)
			if eye.y - w.y > 0.01:
				var s := (eye.y - plane_y) / (eye.y - w.y)
				p = Vector2(eye.x + (w.x - eye.x) * s, eye.z + (w.z - eye.z) * s)
			lo = Vector2(minf(lo.x, p.x), minf(lo.y, p.y))
			hi = Vector2(maxf(hi.x, p.x), maxf(hi.y, p.y))
		var size := hi - lo + Vector2.ONE * GLASS_MARGIN * 2.0
		var mid := (lo + hi) / 2.0
		g.global_transform = Transform3D(Basis.from_scale(Vector3(size.x, 1.0, size.y)), Vector3(mid.x, plane_y, mid.y))
		g.visible = true


# ------------------------------------------------------------------------------------------------------------------
#  Lichtlachen über der Grube (Gruppe light_pools)
# ------------------------------------------------------------------------------------------------------------------

## Kandidaten einmal je Volumenwechsel sammeln: Lachen auf Bodenhöhe im Umkreis eines Platzes (Box + der nahe Streifen,
## den der Schnitt vor der Grube mit öffnet). Lachen IM Keller (unter der Bodenhöhe) bleiben unberührt.
func _collect_pools() -> void:
	_pool_candidates.clear()
	if _slots.is_empty() or not is_inside_tree():
		return
	for node: Node in get_tree().get_nodes_in_group("light_pools"):
		if not (node is GeometryInstance3D) or not (node as Node3D).is_inside_tree():
			continue
		var pos := (node as Node3D).global_position
		for i in _slots.size():
			var slot: Dictionary = _slots[i]
			var c: Vector4 = slot["c"]
			var h: Vector4 = slot["h"]
			if pos.y < float(slot["top_y"]) - 0.6:
				continue
			var reach := Vector2(h.x, h.z).length() + h.y * 2.0 * 1.5 + 2.0
			if String(slot.get("kind", "")) == "tunnel":
				# das Fenster wandert: Kandidaten längs der ganzen Röhre, is_cut entscheidet je Takt
				var base: Vector3 = slot["base"]
				c = Vector4(base.x, base.y, base.z, 0.0)
				reach = Vector2(float(slot["half_len"]), float(slot["across"])).length() + float(slot["hy"]) * 3.0 + 2.0
			if Vector2(pos.x - c.x, pos.z - c.z).length() <= reach:
				_pool_candidates.append({"node": node, "slot": i})
				break


func _update_pools() -> void:
	for cand: Dictionary in _pool_candidates:
		var node: Variant = cand["node"]
		if not is_instance_valid(node):
			continue
		var gi := node as GeometryInstance3D
		var id := gi.get_instance_id()
		var cut := gi.is_inside_tree() and is_cut(gi.global_position)
		if cut and not _hidden_pools.has(id):
			_hidden_pools[id] = {"node": gi, "layers": gi.layers}
			gi.layers = 0
		elif not cut and _hidden_pools.has(id):
			gi.layers = int(_hidden_pools[id]["layers"])
			_hidden_pools.erase(id)


func _restore_pools() -> void:
	for id: int in _hidden_pools:
		var rec: Dictionary = _hidden_pools[id]
		var node: Variant = rec["node"]
		if is_instance_valid(node):
			(node as GeometryInstance3D).layers = int(rec["layers"])
	_hidden_pools.clear()
