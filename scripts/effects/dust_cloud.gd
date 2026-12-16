extends MultiMeshInstance3D
## dust_cloud.gd – STAUBWOLKE eines Gebäudeeinsturzes: bis zu Config.COLLAPSE_DUST_MAX Ballen in EINEM
## MultiMesh, mit EINEM Material, angetrieben von EINER Schleife.
##
## WARUM DAS SO SEIN MUSS (gemessen 2026-09-23 an einer Atombombe auf ein Haus):
## Vorher war jeder Ballen ein eigener MeshInstance3D mit einem EIGENEN ShaderMaterial (fx._puff) und einem
## EIGENEN Tween aus sechs parallelen Tweenern, zwei davon tween_method-Lambdas, die jeden Frame
## set_shader_parameter riefen. Bei 260 Ballen je Einsturz und elf Einstürzen einer Kettenreaktion waren das
## 2860 Materialien, rund 17.000 Tweener und 5720 Lambda-Aufrufe je Bild – dazu 2860 eigene Zeichenaufrufe.
## Gegenprobe mit COLLAPSE_DUST_MAX = 0: Frames über 33 ms fielen von 393 auf 37, die Dauerlast von 43,3 auf
## 22,0 ms je Bild (= Grundlinie), die Zeichenaufrufe von 2536 zurück auf 1443. Der Staub WAR die Ursache
## des Ruckelns, nicht die Einsturzlogik.
##
## Jetzt: ein MultiMesh (ein Zeichenaufruf je Wolke), ein Material, und die Animation läuft in _process über
## ein paar gepackte Felder. Die Ballen bekommen ihre Streuung über INSTANCE_CUSTOM (Wurf, Deckkraft,
## Auflösung) statt über eigene Materialien – siehe shaders/gas_puff.gdshader, Schalter from_instance.
##
## WAS DAFÜR AUFGEGEBEN WIRD: Innerhalb eines MultiMesh gibt es keine Tiefensortierung mehr. Bei Staub fällt
## das nicht auf (flau, stark überlappend, kein harter Umriss) – bei Gaswolken mit Leuchtrand würde es das,
## deshalb läuft gas_cloud weiter über fx._puff mit eigenen Knoten.

const Config = preload("res://scripts/config.gd")
const MeshLod = preload("res://scripts/util/mesh_lod.gd")

## Bewegung eines Ballens. Bewusst parallele Felder statt eines Arrays aus Dictionaries: Ein Dictionary je
## Ballen wären 260 Hash-Zugriffe je Feld und Bild.
var _from := PackedVector3Array()
var _spot := PackedVector3Array()
var _drift := PackedVector3Array()
var _full := PackedVector3Array()
var _delay := PackedFloat32Array()
var _linger := PackedFloat32Array()
var _fade := PackedFloat32Array()      # Zeitpunkt, ab dem sich der Ballen auflöst
var _opacity := PackedFloat32Array()   # höchste Deckkraft dieses Ballens
var _seed := PackedFloat32Array()
var _time := 0.0
var _end := 0.0                        # wann der letzte Ballen verschwunden ist
var _count := 0

## Dieselben Zeiten wie die früheren Tweens, damit die Wolke sich unverändert bewegt.
const GROW_MOVE := 1.2       # Sekunden: from -> spot
const GROW_SCALE := 1.4      # Sekunden: 0 -> volle Größe
const FADE_IN := 0.5         # Sekunden: Deckkraft 0 -> max
const DISSOLVE_TIME := 2.2   # Sekunden: Auflösung 0 -> 1,05
const DRIFT_GROWTH := 1.3    # so viel größer wird der Ballen beim Treiben
const START_SCALE := 0.05

## Zeiten JE WOLKE (Vorgabe = die Konstanten oben, also der Einsturzstaub wie bisher). Die Rauchgranate
## (fx.smoke_grenade) rollt langsamer heraus und quillt ohne Überschwingen – Rauch federt nicht.
var grow_move := GROW_MOVE
var grow_scale := GROW_SCALE
var overshoot := true
var drift_growth := DRIFT_GROWTH
## Bewegliche QUELLE (Rauchgranate, die weggeschossen oder weggesprengt wird): Ein Ballen, der erst später
## startet, quillt dort heraus, wo die Quelle GERADE ist – Ursprung und Ziel wandern um denselben Versatz.
## Schon ausgestoßener Rauch bleibt, wo er ist.
var source: Node3D = null
var _started := PackedByteArray()
## Aktueller Stand jedes Ballens (Mitte im Wolkenraum, Größe, Auflösung) – für touches().
var _cur_pos := PackedVector3Array()
var _cur_scale := PackedVector3Array()
var _cur_dissolve := PackedFloat32Array()


func _init() -> void:
	name = "DustCloud"


## Einen Ballen anmelden. Erst commit() baut daraus das MultiMesh.
func add_puff(from: Vector3, spot: Vector3, full: Vector3, drift: Vector3, delay: float, fade_at: float,
		max_opacity: float) -> void:
	_from.append(from)
	_spot.append(spot)
	_full.append(full)
	_drift.append(drift)
	_delay.append(delay)
	_linger.append(maxf(0.5, fade_at - delay + 1.0))
	_fade.append(maxf(fade_at, delay + 1.5) + randf() * 0.5)
	_opacity.append(max_opacity)
	_seed.append(randf())
	_count += 1
	_end = maxf(_end, _fade[_fade.size() - 1] + DISSOLVE_TIME + 0.2)


## MultiMesh aufbauen und loslaufen lassen. mesh und material teilen sich ALLE Wolken.
func commit(puff_mesh: Mesh, material: Material, reach: float) -> void:
	if _count == 0:
		queue_free()
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	# Detailstufen (mesh_lod.gd): Kopie der Ballen-Kugel, einmal je Grundform gecacht – die Wolken entstehen zur Laufzeit
	# und kommen nie am Sichtweiten-Durchgang vorbei
	mm.mesh = MeshLod.lod_copy(puff_mesh) if puff_mesh is PrimitiveMesh else puff_mesh
	mm.instance_count = _count
	multimesh = mm
	_started.resize(_count)
	_started.fill(0)
	_cur_pos.resize(_count)
	_cur_scale.resize(_count)
	_cur_dissolve.resize(_count)
	material_override = material
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	# EIGENE HÜLLE. Godot berechnet die Hülle eines MultiMesh aus den Instanz-Transformationen beim Setzen –
	# unsere wandern danach noch weit hinaus (die Bodenwalze rollt die Straße hinunter). Ohne feste Hülle
	# verschwindet die halbe Wolke, sobald ihre Mitte aus dem Bild läuft.
	custom_aabb = AABB(Vector3(-reach, -4.0, -reach), Vector3(reach * 2.0, reach + 8.0, reach * 2.0))
	_apply(0.0)
	set_process(true)


func _process(delta: float) -> void:
	_time += delta
	if _time > _end:
		queue_free()
		return
	_apply(_time)


## Alle Ballen auf den Stand t setzen. Das ist die gesamte Arbeit der Wolke je Bild: eine Schleife über
## _count Einträge mit ein paar Rechenschritten – statt 260 Tweens mit je sechs Tweenern.
func _apply(t: float) -> void:
	var mm := multimesh
	for i in _count:
		var u := t - _delay[i]
		if u > 0.0 and source != null and i < _started.size() and _started[i] == 0:
			_started[i] = 1
			if is_instance_valid(source):
				var shift: Vector3 = to_local(source.global_position) + Vector3.UP * 0.15 - _from[i]
				_from[i] += shift
				_spot[i] += shift
		if u <= 0.0:
			# Noch nicht dran: auf null skalieren statt die Instanz zu entfernen (das ginge nur mit einem
			# neuen MultiMesh). Eine Instanz der Größe null kostet keine Bildpunkte.
			mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ZERO), _from[i]))
			if i < _cur_scale.size():
				_cur_scale[i] = Vector3.ZERO
			continue
		# 1. Ort: erst aufquellen zum Zielpunkt, dann weiter treiben
		var pos: Vector3
		if u < grow_move:
			pos = _from[i].lerp(_spot[i], _ease_out_cubic(u / grow_move))
		else:
			pos = _spot[i].lerp(_spot[i] + _drift[i], clampf((u - grow_move) / _linger[i], 0.0, 1.0))
		# 2. Größe: mit Überschwingen aufquellen, danach langsam weiterwachsen
		var scale_now: Vector3
		if u < grow_scale:
			var k := _ease_out_back(u / grow_scale) if overshoot else _ease_out_cubic(u / grow_scale)
			scale_now = (Vector3.ONE * START_SCALE).lerp(_full[i], k)
		else:
			scale_now = _full[i].lerp(_full[i] * drift_growth, clampf((u - grow_scale) / _linger[i], 0.0, 1.0))
		mm.set_instance_transform(i, Transform3D(Basis().scaled(scale_now), pos))
		# 3. Deckkraft und Auflösung als Instanzdaten (der Shader liest sie aus INSTANCE_CUSTOM)
		var alpha := _opacity[i] * clampf(u / FADE_IN, 0.0, 1.0)
		var dissolve := clampf((t - _fade[i]) / DISSOLVE_TIME, 0.0, 1.0) * 1.05
		mm.set_instance_custom_data(i, Color(_seed[i], alpha, dissolve, 0.0))
		if i < _cur_pos.size():
			_cur_pos[i] = pos
			_cur_scale[i] = scale_now
			_cur_dissolve[i] = dissolve


## Liegt world_point in einem sichtbaren Ballen? Jeder Ballen ist eine Kugel (Mesh-Radius 0,5) mit seiner
## aktuellen Größe; gezählt wird der GANZE Ballen plus pad – auch der weiche Rand ist Rauch (mit nur dem dichten
## Kern blieb ein Agent 6,5 m vom Wurfpunkt wach, obwohl er sichtbar im Rauch stand). Ballen, die noch nicht gestartet
## oder schon weitgehend aufgelöst sind, zählen nicht. So betäubt die Rauchgranate genau dort, wo man Rauch
## sieht (combat._gas_contact) – ein fester Kreis war kleiner als die Wolke.
func touches(world_point: Vector3, pad := 0.0) -> bool:
	if _cur_pos.is_empty():
		return false
	var p := to_local(world_point)
	for i in _count:
		var s: Vector3 = _cur_scale[i]
		if s.x < 0.2 or _cur_dissolve[i] > 0.6:
			continue
		var d: Vector3 = p - _cur_pos[i]
		var rx := s.x * 0.5 + pad
		var ry := s.y * 0.5 + pad
		if (d.x * d.x + d.z * d.z) / (rx * rx) + (d.y * d.y) / (ry * ry) <= 1.0:
			return true
	return false


static func _ease_out_cubic(x: float) -> float:
	var inv := 1.0 - clampf(x, 0.0, 1.0)
	return 1.0 - inv * inv * inv


## Dasselbe Überschwingen wie Tween.TRANS_BACK mit EASE_OUT (Godots Vorgabe 1,70158).
static func _ease_out_back(x: float) -> float:
	const C1 := 1.70158
	var p := clampf(x, 0.0, 1.0) - 1.0
	return 1.0 + (C1 + 1.0) * p * p * p + C1 * p * p
