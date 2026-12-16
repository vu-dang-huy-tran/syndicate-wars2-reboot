extends Node3D
## scope_occluders.gd – ZIELFERNROHR (2026-11-25): VERDECKUNG NUR IM VISIER (Vertrag S/zielfernrohr/VERTRAG.md §5.4, Befund 1;
## Trupp AUGENHOEHE). Auf Augenhöhe blickt die Kamera eine Straßenflucht entlang: hinter den ersten Häusern stehen hunderte
## Objekte, die Godot ohne Verdeckung alle zeichnet (Frustum allein reicht nicht). In Iso half Occlusion Culling nicht (Notiz
## big-city-performance) – deshalb NUR im Visier:
##   * AUFBAU beim ersten Visier ab Flugbeginn (ScopeState.phase != OFF), SCOPE_BUILD_PER_FRAME Häuser je Bild, aus der Häuserliste
##     von main.combat.destruction (get("_buildings"): base, size, roof_y, body, collapsed, collapsing). Je Haus mit Hauptkörper
##     >= SCOPE_MIN_HEIGHT m eine OccluderInstance3D mit BoxOccluder3D: Mitte base + oben·(roof_y − base.y)/2, Größe
##     (SCOPE_SHRINK_XZ·size.x, SCOPE_SHRINK_Y·(roof_y − base.y), SCOPE_SHRINK_XZ·size.z), Gierwinkel des Körpers. Aufbau, Krone,
##     Antennen gehören nicht dazu (nur der Hauptkörper). Die Verdecker bleiben danach im Baum: kein Neuaufbau je Eintritt.
##   * main._render_viewport.use_occlusion_culling = true auf der Flanke ScopeState.world false -> true (im Schwarz der Iris),
##     zurück auf den gemerkten Wert (false) auf der Flanke true -> false. Ohne Visier wirken die Verdecker also nicht.
##   * KEIN VERDECKER (visible = false; geprüft beim Umschalten und danach in Scheiben über SCOPE_CHECK_MS) für: das Haus des
##     Schützen (interiors.building_of), aufgeschnittene Häuser (interiors.entries mit fade > SCOPE_FADE_OPEN, samt verbundenen
##     Teilen), Häuser mit collapsing/collapsed oder freigegebenem Körper.
##   * EINSTURZ: destruction.building_collapsed(pos) nimmt den Verdecker dieses Hauses sofort weg (Schlüssel aus base·10). Eine Ruine
##     darf nie Figuren dahinter verstecken (im Versus unfair). Beim Mitspieler meldet destruction nichts – dort greift die Prüfung
##     von collapsing/collapsed und des Körpers.
## project.godot bleibt unberührt. Wirkt der Viewport-Schalter allein nicht (Messung: Objekte im Bild an/aus gleich), meldet es der
## Test; Abhilfe wäre rendering/occlusion_culling/use_occlusion_culling=true, nur nach Freigabe.
## Messhinweis (Test): stats(); für den Vergleich an/aus den Viewport-Schalter direkt setzen (main._render_viewport).

const ScopeState = preload("res://scripts/camera/scope_state.gd")

const SCOPE_BUILD_PER_FRAME := 200    # Verdecker je Bild beim Aufbau
const SCOPE_MIN_HEIGHT := 6.0         # m, Hauptkörper mindestens so hoch
const SCOPE_SHRINK_XZ := 0.85         # Grundfläche des Verdeckers (Anteil): Kanten und Vorsprünge bleiben sichtbar
const SCOPE_SHRINK_Y := 0.95          # Höhe (Anteil des Hauptkörpers)
const SCOPE_CHECK_MS := 250           # Ausnahmen (Schütze, aufgeschnitten, Einsturz) so oft neu
const SCOPE_CHECK_SLICES := 8         # ... verteilt auf so viele Bilder
const SCOPE_FADE_OPEN := 0.01         # Haus gilt ab dieser Durchsichtigkeit als aufgeschnitten

var _main: Node
var _rig: Node3D
var _viewport: Viewport
var _destruction: Object
var _interiors: Object
var _list: Array = []                       # Häuser von destruction (Momentaufnahme beim Aufbau; RefCounted, keine Knoten)
var _occ: Array[OccluderInstance3D] = []    # je Haus sein Verdecker (null = keiner)
var _body_ids := PackedInt64Array()         # je Haus die Instanz-ID des Hauptkörpers
var _by_key := {}                           # int (aus base·10) -> Index
var _next := -1                             # Aufbau: nächster Index; -1 = noch nicht begonnen
var _built := 0
var _on := false
var _saved_occlusion := false
var _skip := {}                             # int (Instanz-ID eines Körpers) -> true: ohne Verdecker
var _skip_ms := 0
var _cursor := 0                            # Scheibenprüfung: nächster Index
var _hidden := 0
var _removed := 0


func _init() -> void:
	name = "ScopeOccluders"
	process_priority = 10
	process_mode = Node.PROCESS_MODE_ALWAYS


## Einmal nach world_ready (SniperScope).
func setup(main: Node, rig: Node3D) -> void:
	_main = main
	_rig = rig
	_viewport = _field(main, "_render_viewport") as Viewport
	_destruction = _field(_field(main, "combat"), "destruction")
	_interiors = _field(main, "interiors")
	if _destruction != null and _destruction.has_signal("building_collapsed") \
			and not _destruction.is_connected("building_collapsed", _on_collapsed):
		_destruction.connect("building_collapsed", _on_collapsed)


func _process(_delta: float) -> void:
	if _next < 0:
		if ScopeState.phase != ScopeState.OFF:
			_begin_build()
	elif _next < _list.size():
		_build_step()
	var now_on := ScopeState.world and ScopeState.phase != ScopeState.OFF
	if now_on != _on:
		_on = now_on
		if now_on:
			_enter()
		else:
			_leave()
	elif _on:
		_check_slice()


## Werte für den Testtreiber.
func stats() -> Dictionary:
	return {"active": _on, "houses": _list.size(), "built": _built, "building": _next >= 0 and _next < _list.size(),
		"hidden": _hidden, "removed": _removed,
		"occlusion": _viewport.use_occlusion_culling if _viewport != null and is_instance_valid(_viewport) else false}


# ------------------------------------------------------------------------------
#  Aufbau
# ------------------------------------------------------------------------------

func _begin_build() -> void:
	if _destruction == null or not is_instance_valid(_destruction):
		return   # noch kein setup (oder keine Zerstörung auf dieser Karte): nichts zu bauen, nächstes Bild noch einmal fragen
	_next = 0
	# SniperScope legt die Module unsichtbar an. Die Verdecker wirken ohnehin nur bei use_occlusion_culling (nur im Visier) –
	# also einmal sichtbar und dann nie mehr umschalten (das baute die Verdeckungsszene jedes Mal neu).
	visible = true
	_list = []
	var houses: Variant = _destruction.get("_buildings")
	if houses is Array:
		_list = (houses as Array).duplicate()   # destruction nimmt Eingestürzte aus seiner Liste – Indizes bleiben so fest
	_occ.resize(_list.size())
	_body_ids.resize(_list.size())


func _build_step() -> void:
	var stop := mini(_next + SCOPE_BUILD_PER_FRAME, _list.size())
	while _next < stop:
		var i := _next
		_next += 1
		var house: Variant = _list[i]
		if typeof(house) != TYPE_OBJECT or not is_instance_valid(house):
			continue
		var b := house as Object
		var body: Variant = b.get("body")
		if not is_instance_valid(body) or not (body is Node3D) or not (body as Node3D).is_inside_tree():
			continue
		if bool(b.get("collapsed")) or bool(b.get("collapsing")):
			continue
		var base: Vector3 = b.get("base")
		var size: Vector3 = b.get("size")
		var height := float(b.get("roof_y")) - base.y
		if height < SCOPE_MIN_HEIGHT:
			continue
		var box := BoxOccluder3D.new()
		box.size = Vector3(size.x * SCOPE_SHRINK_XZ, height * SCOPE_SHRINK_Y, size.z * SCOPE_SHRINK_XZ)
		var occ := OccluderInstance3D.new()
		occ.occluder = box
		add_child(occ)
		occ.global_transform = Transform3D(Basis(Vector3.UP, (body as Node3D).global_rotation.y), base + Vector3.UP * (height * 0.5))
		_occ[i] = occ
		_body_ids[i] = (body as Object).get_instance_id()
		_by_key[_key(base)] = i
		_built += 1
		if _on:
			_apply(i)   # Aufbau läuft noch, das Visier ist schon offen: Ausnahmen gleich beachten


## Schlüssel eines Hauses: Vector2i(roundi(x·10), roundi(z·10)) aus base, als int gepackt (Vertrag §0.2: int-Schlüssel).
static func _key(base: Vector3) -> int:
	var cell := Vector2i(roundi(base.x * 10.0), roundi(base.z * 10.0))
	return (cell.x + 1048576) * 2097152 + (cell.y + 1048576)


# ------------------------------------------------------------------------------
#  Umschalten und Ausnahmen
# ------------------------------------------------------------------------------

func _enter() -> void:
	if not visible:
		visible = true   # falls jemand den Knoten wieder versteckt hat (sonst wirkte kein Verdecker)
	_refresh_skip()
	_hidden = 0
	for i in _occ.size():
		_apply(i)
	_cursor = _occ.size()   # ganzer Durchgang erledigt: die Scheiben beginnen nach SCOPE_CHECK_MS
	if _viewport != null and is_instance_valid(_viewport):
		_saved_occlusion = _viewport.use_occlusion_culling
		_viewport.use_occlusion_culling = true


func _leave() -> void:
	if _viewport != null and is_instance_valid(_viewport):
		_viewport.use_occlusion_culling = _saved_occlusion


## Ausnahmen in Scheiben: alle SCOPE_CHECK_MS die Körper-Ausnahmen neu, je Bild 1/SCOPE_CHECK_SLICES der Häuser.
func _check_slice() -> void:
	var n := _occ.size()
	if n == 0:
		return
	if _cursor >= n:
		if Time.get_ticks_msec() - _skip_ms < SCOPE_CHECK_MS:
			return
		_refresh_skip()
		_cursor = 0
		_hidden = 0
	var stop := mini(n, _cursor + ceili(float(n) / SCOPE_CHECK_SLICES))
	while _cursor < stop:
		_apply(_cursor)
		_cursor += 1


## Körper ohne Verdecker: Haus des Schützen und aufgeschnittene Häuser (je samt verbundenen Teilen).
func _refresh_skip() -> void:
	_skip_ms = Time.get_ticks_msec()
	_skip.clear()
	if _interiors == null or not is_instance_valid(_interiors):
		return
	if ScopeState.agent_id != 0 and _interiors.has_method("building_of"):
		var agent := instance_from_id(ScopeState.agent_id) as Node3D
		if agent != null:
			var entry: Variant = _interiors.call("building_of", agent)
			if typeof(entry) == TYPE_OBJECT and is_instance_valid(entry):
				_skip_entry(entry)
	var entries: Variant = _interiors.get("entries")
	if entries is Array:
		for entry: Variant in entries:
			if typeof(entry) == TYPE_OBJECT and is_instance_valid(entry) and float((entry as Object).get("fade")) > SCOPE_FADE_OPEN:
				_skip_entry(entry)


func _skip_entry(entry: Object) -> void:
	var body: Variant = entry.get("body")
	if typeof(body) == TYPE_OBJECT and is_instance_valid(body):
		_skip[(body as Object).get_instance_id()] = true
	var linked: Variant = entry.get("linked")
	if linked is Array:
		for other: Variant in linked:
			if typeof(other) == TYPE_OBJECT and is_instance_valid(other):
				_skip[(other as Object).get_instance_id()] = true


## Verdecker i ein- oder ausblenden (nur bei Änderung: jedes Umschalten erneuert die Verdeckungsszene).
func _apply(i: int) -> void:
	var occ := _occ[i]
	if occ == null:
		return
	if not is_instance_valid(occ):
		_occ[i] = null
		return
	var off := _skip.has(_body_ids[i]) or instance_from_id(_body_ids[i]) == null
	if not off:
		var house: Variant = _list[i]
		off = typeof(house) != TYPE_OBJECT or not is_instance_valid(house) \
			or bool((house as Object).get("collapsed")) or bool((house as Object).get("collapsing"))
	if off:
		_hidden += 1
	if occ.visible == off:
		occ.visible = not off


## destruction meldet einen Einsturz: Verdecker dieses Hauses sofort weg.
func _on_collapsed(at: Vector3) -> void:
	var key := _key(at)
	if not _by_key.has(key):
		return
	var i: int = _by_key[key]
	_by_key.erase(key)
	var occ := _occ[i]
	_occ[i] = null
	if occ != null and is_instance_valid(occ):
		occ.visible = false
		occ.queue_free()
		_removed += 1


## Feld eines fremden Objekts als lebendes Objekt, sonst null.
static func _field(owner: Object, key: String) -> Object:
	if owner == null or not is_instance_valid(owner):
		return null
	var value: Variant = owner.get(key)
	if typeof(value) != TYPE_OBJECT or not is_instance_valid(value):
		return null
	return value
