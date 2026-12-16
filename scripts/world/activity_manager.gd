extends Node
## activity_manager.gd – Ruhezonen für die große Stadt. Passanten und Autos weit weg vom Kamera-Pivot und von allen
## Agenten ruhen: keine Physik, kein Ausweichen, keine Verkehrslogik, keine Kampf-KI. Kommt die Kamera oder ein Agent
## näher, wachen sie auf. So bleibt die Simulation so teuer wie in einer kleinen Stadt, egal wie groß die Karte ist.
##   Wach-Radius um den Pivot wächst mit dem Zoom (bei Zoom max ist der Bildausschnitt größer), um jeden Agenten
##   gilt ein fester Radius, der alle Spielregeln abdeckt (Sichtweite der Kämpfer, Zeugen, Polizeikontrollen).
##   Hysterese: einschlafen erst deutlich außerhalb des Wach-Radius, damit an der Grenze nichts flackert.
##   Wer gerade etwas tut (Kampf, Polizeikontrolle, Gefolgsmann, brennt, liegt am Boden, Trupp einer Zentrale),
##   schläft nie; wer angeschossen, angerempelt oder alarmiert wird, bleibt eine Weile wach (wake).
## Die Wach-Listen crowd.awake und traffic.awake sind das, worüber die heißen Schleifen (Verkehr, Kampf, Polizei,
## Zeugen, Mauszeiger) laufen.
##
## WACHBEREICH NACH BILDAUSSCHNITT (Plan „Lebendige Stadt“, AP1, 2026-10-20 – Nutzer: „aktiver alle bürger“). Der Kamerakreis
## (r 58,8 m bei Zoom 36, 10.860 m²) war fast viermal so groß wie das, was man sieht (Boden-Ausschnitt ~2.860 m²: 14 m vor bis
## 36 m hinter dem Pivot) – rund drei Viertel der wachen Passanten kosteten je 0,26 ms, ohne dass sie jemand sah. Für PASSANTEN gilt
## jetzt statt des Kreises der BILDAUSSCHNITT AUF DEM BODEN (view_poly: vier Eckstrahlen der Kamera auf die Ebene unter dem Pivot,
## am Horizont und weit draußen auf VIEW_MAX um den Pivot begrenzt) plus VIEW_MARGIN, eingeschlafen wird erst jenseits von
## VIEW_MARGIN + VIEW_HYST. Unverändert bleiben: ACTIVE_RADIUS_AGENT um jeden lebenden Agenten (alle Spielregeln dort), die Autos
## (Kamerakreis wie bisher) und camera_radius() (police_drones, breaks lesen ihn). Dazu ANKER: Punkte mit Radius und Ablaufzeit
## (add_anchor), von selbst je nicht gemeldete Leiche jünger als CORPSE_ANCHOR_MS (CORPSE_ANCHOR_RADIUS) – dort bleiben Leute wach,
## damit jemand den Toten findet, auch fern von Agenten und Kamera.
##   Neu eingeordnet wird alle ACTIVITY_TICK und zusätzlich SOFORT, wenn sich die Kamera merklich bewegt (RECLASSIFY_*: 4 m, 6°,
##   10 % Zoom), höchstens jedes RECLASSIFY_FRAMES-te Bild – bei einem Schwenk wacht der Rand auf, bevor er ins Bild kommt (VIEW_MARGIN).
##   Der Ausschnitt selbst wird in jedem Bild nachgeführt, in dem sich die Kamera bewegt hat (in_view fragen andere: Stadtleben,
##   Pausen, Autos).
##   Wache Figuren AUSSERHALB des Bilds (weiter als OFFSCREEN_MARGIN) posieren nur jedes OFFSCREEN_STRIDE-te Bild
##   (walker.anim_stride_self); man sieht sie nicht, die ~30 Gelenke je Figur kosten aber jedes Bild.
##   SW2_FRUSTUM=0 schaltet zurück auf den alten Kamerakreis und volle Animation (A/B-Messung); der Ausschnitt wird trotzdem
##   gebaut (Statistik people_in_view).
## Kosten: vier Strahlen je bewegtem Bild; je Einordnung eine Schleife über alle Passanten mit vier Kantenabständen und den Ankern.
##
## MEHRERE SICHTEN (Multiplayer Stufe 0, 2026-11-17): Neben der lokalen Kamera gibt es Zusatzsichten (views.gd: Testtreiber,
## später die Kameras der Mitspieler). Die lokale Rechnung bleibt Zeichen für Zeichen; nur wenn Views.extra_count() > 0 ist,
## kommt je Stelle ein Zusatzterm dazu: Passanten wachen auch im Ausschnitt einer Zusatzsicht (+ VIEW_MARGIN, Hysterese VIEW_HYST),
## Autos um jeden Zusatz-Pivot (Radius wie camera_radius, Zoom gedeckelt), neu eingeordnet wird auch, wenn sich eine Zusatzsicht
## merklich bewegt. Agenten-Anker und lod_population kommen aus ALLEN Trupps (Squads.all_agents – mit einem Trupp dieselben Elemente
## in derselben Reihenfolge wie squad.agents). Lokal bleiben: Animationstakt, people_in_view, focus/view_poly/focus_speed und die
## statischen in_view/view_distance. Die Methode in_view_i heißt jetzt „in IRGENDEINER Sicht“; nur die lokale fragt in_local_view_i.
## _view_edges schreibt jede Stelle zugleich nach Views.local_edges (Views.in_any_view rechnet damit).
##
## SCHATTENWACHE H2 (E4a (2026-11-23), Vertrag scratchpad e4/VERTRAG.md 5.8, KONZEPT 10.3): Die Modus-Spalte "shadow_wake" (Zahl,
## Meter; CAMPAIGN/FREE ROAM 0.0 = aus, ELIMINATION 32.0) gibt den Weckradius eines Agenten, der in KEINER Sicht steht (lokaler
## Bildausschnitt + Zusatzsichten der Mitspieler, Views.in_any_view mit VIEW_MARGIN) – statt ACTIVE_RADIUS_AGENT (45 m). Gilt für
## JEDEN Agenten gleich (Regel nach Sicht, nie nach Platzart, W7). Zeugen 16 m (Höhe 32 m), Fußstreife 14 m / Rennende 22 m,
## Schusspanik 16 m und Explosionspanik 24 m bleiben unter 32 m gedeckt. Spalte 0.0 (Einzelspieler): jeder Anker wie bisher
## (Zeichen für Zeichen derselbe Radius). Gelesen einmal je Welt in setup (Modes.current); keine mp_tuning-Konstante.

const Config = preload("res://scripts/config.gd")
const Walker = preload("res://scripts/characters/walker.gd")
const Squads = preload("res://scripts/net/squads.gd")   # Multiplayer Stufe 0: Agenten aller Trupps
const Views = preload("res://scripts/net/views.gd")     # Multiplayer Stufe 0: Zusatzsichten
const Modes = preload("res://scripts/data/modes.gd")    # E4a (2026-11-23), H2: Spalte shadow_wake (main lädt modes.gd ohnehin)

const VIEW_MARGIN := 12.0       # so weit (m) außerhalb des Bildausschnitts wacht man schon auf
const VIEW_HYST := 14.0         # ... und schläft erst so viel weiter draußen wieder ein
const VIEW_MAX := 86.0          # Ausschnitt höchstens so weit (m) um den Pivot (Horizont, Spinnen-Zoom) = alter Kreis bei ZOOM_MAX
const OFFSCREEN_STRIDE := 4     # wache Figuren außerhalb des Bilds: Animation nur jedes so vielte Bild
const OFFSCREEN_MARGIN := 4.0   # ... ab so weit (m) außerhalb des Ausschnitts (wer hineinläuft, ist vorher schon flüssig)
const RECLASSIFY_MOVE := 4.0    # Pivot so weit (m) bewegt ...
const RECLASSIFY_TURN_DEG := 6.0   # ... oder so weit gedreht ...
const RECLASSIFY_ZOOM := 0.1    # ... oder Zoom um diesen Anteil geändert: sofort neu einordnen
const RECLASSIFY_FRAMES := 2    # aber höchstens jedes so vielte Bild
## GEH-ANIMATION NACH ZOOM (walker.animation_stride): Bis 2026-10-29 posierten alle Figuren schon ab Zoom 36 (= ZOOM_DEFAULT) nur jedes
## 2., ab 58 jedes 3. Bild – Nutzer: „LOD ist zu stark eingestellt, wenn ich etwas rauszoome, sehen Bewegungen ganz ruckelig aus“.
## Gemessen (ec01, volle Kreuzung, Zoom 52, ~20 Figuren im Bild, drei Paare): jedes Bild kostet im Mittel nur ~0,5 ms mehr
## (+1,2 / −0,8 / +1,2 ms). Jetzt im ganzen Spiel-Zoom (bis ZOOM_MAX 70) flüssig; gröber erst in weiten Totalen (Zwischensequenzen,
## Spinnen-Zoom bis +100 m), wo eine Figur nur noch wenige Pixel misst.
const ANIM_STRIDE2_ZOOM := 100.0
const ANIM_STRIDE3_ZOOM := 140.0
const CORPSE_ANCHOR_MS := 120000   # nicht gemeldete Leichen so lange (ms nach dem Tod) als Anker ...
const CORPSE_ANCHOR_RADIUS := 18.0 # ... mit diesem Wach-Radius (m)
const CORPSE_ANCHOR_MAX := 8       # höchstens so viele Leichen-Anker (die jüngsten)
const ANCHOR_MAX := 24             # höchstens so viele Anker von add_anchor (die ältesten fallen heraus)

## Kamera-Pivot (Boden-Punkt) des letzten Takts: Mittelpunkt der Rangbildung für die weichen Passanten-Capes
## (soft_coat.gd). INF = noch kein Takt gelaufen.
static var focus := Vector3.INF
## Boden-Ausschnitt der Kamera (x, z): vier Ecken, auf VIEW_MAX um den Pivot begrenzt. Leer = keine Kamera (noch kein Takt).
static var view_poly := PackedVector2Array()
## Wachbereich der Passanten nach Bildausschnitt (aus = alter Kamerakreis). Umgebung SW2_FRUSTUM=0 schaltet ab.
static var frustum_wake := OS.get_environment("SW2_FRUSTUM") != "0"
## Tempo des Kamera-Pivots (m/s, waagerecht, geglättet über ~0,1 s echte Zeit) – soft_coat setzt Neuaufbauten aus, solange
## schnell geschwenkt wird (Config.COAT_PACING).
static var focus_speed := 0.0
static var _fs_pos := Vector3.INF
static var _fs_us := 0
## Je Kante des Ausschnitts: Außennormale (nx, nz) und Abstand c – Abstand eines Punkts zur Kante = nx·x + nz·z − c.
static var _view_edges := PackedFloat32Array()

var _camera_rig
var _squad
var _crowd
var _traffic
var _tick := 0.0
var _view_xform := Transform3D()      # Kameralage, für die der Ausschnitt gilt (unverändert = nichts neu rechnen)
var _view_size := Vector2.ZERO
var _class_frame := -1000             # Bild der letzten Einordnung
var _class_pivot := Vector3.INF       # Pivot, Drehung und Zoom bei der letzten Einordnung (RECLASSIFY_*)
var _class_yaw := 0.0
var _class_zoom := 0.0
var _anchor_pts := PackedVector3Array()   # (x, z, Radius) je Anker aus add_anchor
var _anchor_until := PackedInt64Array()   # Ablaufzeit (Time.get_ticks_msec) je Anker
var _class_extra := PackedFloat32Array()  # Multiplayer Stufe 0: Zusatzsichten bei der letzten Einordnung (je Sicht x, z, Zoom, Drehung)
var _shadow_r := 0.0                      # E4a (2026-11-23), H2: Weckradius außerhalb jeder Sicht (Modus-Spalte shadow_wake; 0 = aus)
var stats := {"people_awake": 0, "cars_awake": 0, "people_in_view": 0, "offscreen_awake": 0, "path_tokens": 0,
	"anchors": 0, "reclassified": 0, "shadow_agents": 0}


func _init() -> void:
	name = "Activity"


func _exit_tree() -> void:
	Walker.lod_population = []   # keine Verweise auf freigegebene Figuren über das Spielende hinaus


func setup(camera_rig, squad, crowd, traffic) -> void:
	_camera_rig = camera_rig
	Views.set_local_rig(camera_rig)   # Multiplayer Stufe 0: lokale Sicht für Views (local_pivot/local_zoom)
	_squad = squad
	_crowd = crowd
	_traffic = traffic
	_shadow_r = _shadow_wake()   # E4a (2026-11-23), H2: VOR der ersten Einordnung (main setzt game_mode am Anfang von _build_world)
	update_now()


## E4a (2026-11-23), H2: Modus-Spalte shadow_wake als ZAHL (Meter); fehlt sie oder ist sie kein Zahlwert → 0.0 (aus)
func _shadow_wake() -> float:
	var tree: SceneTree = get_tree() if is_inside_tree() else (Engine.get_main_loop() as SceneTree)
	var v: Variant = Modes.row(Modes.current(tree)).get("shadow_wake", 0.0)
	if v is float or v is int:
		return maxf(float(v), 0.0)
	return 0.0


func _process(delta: float) -> void:
	_track_focus_speed()
	_tick -= delta
	if _tick <= 0.0:
		_tick = Config.ACTIVITY_TICK
		update_now()
		return
	# Kamera bewegt: Ausschnitt nachführen (andere fragen in_view), bei merklicher Bewegung gleich neu einordnen.
	# Multiplayer Stufe 0: ebenso, wenn sich eine Zusatzsicht merklich bewegt hat oder dazukam/wegfiel (_extras_moved)
	if (_camera_moved() or _extras_moved()) and Engine.get_process_frames() - _class_frame >= RECLASSIFY_FRAMES:
		stats["reclassified"] = int(stats["reclassified"]) + 1
		update_now()
	else:
		_rebuild_view()


## MULTIPLAYER STUFE 2 (2026-11-18): EIGENE ANSICHT DES MITSPIELERS. Dort ist der Manager ab GO aus (main._net_client_world) – wer
## wach ist, entscheidet der Host über seine Schnappschüsse, die Wachliste crowd.awake führt der Replikator. Was die lokale Optik
## liest, muss aber weiterlaufen: Fokus und Pivot-Tempo (weicher Stoff), Bildausschnitt (view_poly, Views.local_edges, in_view –
## Animationstakt, Sicht an den Host) und der Geh-Takt nach Zoom (Walker.animation_stride wie in update_now). Der Replikator ruft das
## je Bild VOR dem Darstellen. Kein Einordnen, kein Schlafen/Wecken, keine Wachlisten.
func puppet_view_step() -> void:
	if _camera_rig == null or not is_instance_valid(_camera_rig):
		return
	_track_focus_speed()
	var zoom: float = _camera_rig.distance
	focus = _camera_rig.position
	Walker.animation_stride = 3 if zoom > ANIM_STRIDE3_ZOOM else (2 if zoom > ANIM_STRIDE2_ZOOM else 1)
	_rebuild_view()


## Pivot-Tempo nachführen (siehe focus_speed): echte Zeit, nicht das gedeckelte delta
func _track_focus_speed() -> void:
	if _camera_rig == null:
		return
	var p: Vector3 = _camera_rig.position
	var now := Time.get_ticks_usec()
	if _fs_pos.is_finite() and now > _fs_us:
		var dt := (now - _fs_us) / 1000000.0
		var v := Vector2(p.x - _fs_pos.x, p.z - _fs_pos.z).length() / maxf(dt, 0.001)
		focus_speed = lerpf(focus_speed, v, clampf(dt * 10.0, 0.0, 1.0))
	_fs_pos = p
	_fs_us = now


## Wach-Radius um den Kamera-Pivot (deckt den sichtbaren Bildausschnitt ab).
## Jenseits von ZOOM_MAX (Dach, Spinnen-Zoom bis ~170) wächst der Radius nicht weiter: Figuren sind dort 2–3 Pixel
## groß, ruhende bleiben sichtbar stehen – ein 166-m-Radius weckte in der großen Stadt ein Vielfaches an Passanten.
## Gilt seit dem Bildausschnitt (siehe Kopf) nur noch für die Autos, SW2_FRUSTUM=0 und die Leser draußen (police_drones, breaks).
func camera_radius() -> float:
	return Config.ACTIVE_RADIUS_CAMERA_BASE + Config.ACTIVE_RADIUS_PER_ZOOM * minf(_camera_rig.distance, Config.ZOOM_MAX)


## Vorzeichenrichtiger Abstand (m, waagerecht) von pos zum Bildausschnitt: < 0 innen (Abstand zur nächsten Kante), > 0 außen.
## Außen nahe einer Ecke etwas zu klein (größter Kantenabstand statt Eckabstand) – nach außen hin großzügig. INF = kein Ausschnitt.
static func view_distance(pos: Vector3) -> float:
	var e := _view_edges
	if e.size() < 12:
		return INF
	return maxf(maxf(e[0] * pos.x + e[1] * pos.z - e[2], e[3] * pos.x + e[4] * pos.z - e[5]),
		maxf(e[6] * pos.x + e[7] * pos.z - e[8], e[9] * pos.x + e[10] * pos.z - e[11]))


## Liegt pos im Bildausschnitt, erweitert um margin (m)? margin < 0 = mindestens so tief im Bild (Übergänge, die man sehen soll).
static func in_view(pos: Vector3, margin := 0.0) -> bool:
	return view_distance(pos) <= margin


## Dasselbe als Methode – für Aufrufer, die den Manager nur dynamisch kennen (main.activity.call / has_method).
## Multiplayer Stufe 0 (2026-11-17): in IRGENDEINER Sicht – lokaler Ausschnitt wie bisher, dahinter die Zusatzsichten (ohne
## Zusatzsicht genau das alte Ergebnis). Wer nur die lokale Kamera meint (Töne, Banner, Zählung fürs lokale Bild): in_local_view_i.
func in_view_i(pos: Vector3, margin := 0.0) -> bool:
	if view_distance(pos) <= margin:
		return true
	return Views.extra_count() > 0 and Views.in_extra_view(pos, margin)


## Nur die LOKALE Sicht (der Inhalt von in_view_i vor Multiplayer Stufe 0) – für Schmuck: Töne, Banner, lokale Zählungen.
func in_local_view_i(pos: Vector3, margin := 0.0) -> bool:
	return view_distance(pos) <= margin


## Wach-Anker: Um pos (Radius radius, waagerecht) bleiben Passanten bis until_ms (Time.get_ticks_msec) wach – wie um einen
## Agenten, mit derselben Hysterese. Für Ereignisse fern von Kamera und Agenten, die Zeugen brauchen. Wirkt ab der nächsten
## Einordnung (spätestens ACTIVITY_TICK).
func add_anchor(pos: Vector3, radius: float, until_ms: int) -> void:
	if radius <= 0.0 or until_ms <= Time.get_ticks_msec():
		return
	if _anchor_pts.size() >= ANCHOR_MAX:
		_anchor_pts.remove_at(0)
		_anchor_until.remove_at(0)
	_anchor_pts.append(Vector3(pos.x, pos.z, radius))
	_anchor_until.append(until_ms)


## Hat sich die Kamera seit der letzten Einordnung merklich bewegt (RECLASSIFY_*)?
func _camera_moved() -> bool:
	if _camera_rig == null or not _class_pivot.is_finite():
		return false
	var p: Vector3 = _camera_rig.position
	if Vector2(p.x - _class_pivot.x, p.z - _class_pivot.z).length_squared() > RECLASSIFY_MOVE * RECLASSIFY_MOVE:
		return true
	if absf(angle_difference(float(_camera_rig.rotation.y), _class_yaw)) > deg_to_rad(RECLASSIFY_TURN_DEG):
		return true
	var zoom: float = _camera_rig.distance
	return absf(zoom - _class_zoom) > RECLASSIFY_ZOOM * maxf(_class_zoom, 1.0)


## Multiplayer Stufe 0: Hat sich seit der letzten Einordnung eine Zusatzsicht merklich bewegt (RECLASSIFY_*), oder kam eine dazu /
## fiel eine weg? Ohne Zusatzsicht (jetzt und bei der letzten Einordnung) sofort false – keine Schleife.
func _extras_moved() -> bool:
	var n := Views.extra_count()
	if n == 0 and _class_extra.is_empty():
		return false
	if _class_extra.size() != n * 4:
		return true
	var list: Array = Views.extras()
	for i in n:
		var v = list[i]
		var p: Vector3 = v.pivot
		var k := i * 4
		if Vector2(p.x - _class_extra[k], p.z - _class_extra[k + 1]).length_squared() > RECLASSIFY_MOVE * RECLASSIFY_MOVE:
			return true
		var z: float = v.zoom
		if absf(z - _class_extra[k + 2]) > RECLASSIFY_ZOOM * maxf(_class_extra[k + 2], 1.0):
			return true
		if absf(angle_difference(float(v.yaw), _class_extra[k + 3])) > deg_to_rad(RECLASSIFY_TURN_DEG):
			return true
	return false


## Bildausschnitt auf dem Boden neu rechnen (nur wenn sich Kamera oder Bildgröße geändert haben). Vier Eckstrahlen auf die Ebene
## unter dem Pivot (camera_rig.ground_y, wie die Minikarte); ein Strahl über dem Horizont oder ein Treffer weiter als VIEW_MAX vom
## Pivot wird auf VIEW_MAX begrenzt (in Strahlrichtung). false = keine brauchbare Kamera (dann gilt der alte Kreis).
func _rebuild_view() -> bool:
	var camera: Camera3D = _camera_rig.get("camera") if _camera_rig != null else null
	if camera == null or not is_instance_valid(camera) or not camera.is_inside_tree():
		_clear_view()
		return false
	var viewport := camera.get_viewport()
	if viewport == null:
		_clear_view()
		return false
	var size := viewport.get_visible_rect().size
	if size.x < 1.0 or size.y < 1.0:
		_clear_view()
		return false
	var xform := camera.global_transform
	if xform == _view_xform and size == _view_size and _view_edges.size() == 12:
		return true
	_view_xform = xform
	_view_size = size
	var plane_y := float(_camera_rig.get("ground_y")) if _camera_rig.get("ground_y") != null else 0.0
	var rig_pos: Vector3 = _camera_rig.position
	var pivot := Vector2(rig_pos.x, rig_pos.z)
	var poly := PackedVector2Array()
	for corner: Vector2 in [Vector2.ZERO, Vector2(size.x, 0.0), size, Vector2(0.0, size.y)]:
		var origin := camera.project_ray_origin(corner)
		var dir := camera.project_ray_normal(corner)
		var off := Vector2(INF, INF)
		if dir.y < -0.001:
			var t := (plane_y - origin.y) / dir.y
			if t > 0.0:
				var hit := origin + dir * t
				off = Vector2(hit.x - pivot.x, hit.z - pivot.y)
		if not off.is_finite():
			var flat := Vector2(dir.x, dir.z)
			off = flat.normalized() * VIEW_MAX if flat.length_squared() > 0.000001 else Vector2.ZERO
		elif off.length() > VIEW_MAX:
			off = off.normalized() * VIEW_MAX
		poly.append(pivot + off)
	# Umlaufsinn bestimmen, Außennormalen je Kante
	var area := 0.0
	for i in 4:
		var a := poly[i]
		var b := poly[(i + 1) % 4]
		area += a.x * b.y - b.x * a.y
	if absf(area) < 1.0:
		_clear_view()
		return false
	var sgn := 1.0 if area > 0.0 else -1.0
	var edges := PackedFloat32Array()
	for i in 4:
		var a := poly[i]
		var b := poly[(i + 1) % 4]
		var n := Vector2(b.y - a.y, -(b.x - a.x)) * sgn
		if n.length_squared() < 0.000001:
			n = (a - pivot).normalized()   # zusammengefallene Ecke: nach außen vom Pivot weg
		else:
			n = n.normalized()
		edges.append(n.x)
		edges.append(n.y)
		edges.append(n.dot(a))
	view_poly = poly
	_view_edges = edges
	Views.local_edges = _view_edges   # Multiplayer Stufe 0: dieselben Kanten für Views.in_any_view
	return true


func _clear_view() -> void:
	view_poly = PackedVector2Array()
	_view_edges = PackedFloat32Array()
	Views.local_edges = _view_edges   # Multiplayer Stufe 0: mit leeren
	_view_xform = Transform3D()


## Alle Passanten und Autos einmal einordnen und die Wach-Listen neu aufbauen.
func update_now() -> void:
	# Geh-Animation: im Spiel-Zoom jeden Tick, erst in weiten Totalen jeden zweiten bzw. dritten (ANIM_STRIDE*_ZOOM)
	var zoom: float = _camera_rig.distance
	var rig_pos: Vector3 = _camera_rig.position
	focus = rig_pos
	Walker.animation_stride = 3 if zoom > ANIM_STRIDE3_ZOOM else (2 if zoom > ANIM_STRIDE2_ZOOM else 1)
	_class_frame = Engine.get_process_frames()
	_class_pivot = rig_pos
	_class_yaw = float(_camera_rig.rotation.y)
	_class_zoom = zoom
	var have_view := _rebuild_view()
	var use_view := frustum_wake and have_view
	var now := Time.get_ticks_msec()
	# Multiplayer Stufe 0: Zusatzsichten (ohne sie bleibt alles hier wie bisher)
	var extra_n := Views.extra_count()
	var extra_view := frustum_wake and extra_n > 0   # Passanten: Ausschnitt jeder Zusatzsicht (sonst ihr Kamerakreis als Anker)
	_note_extras(extra_n)

	# Anker (x, z, Radius): Kamerakreis (für die Autos immer, für Passanten nur ohne Ausschnitt), Agenten, Ereignisse
	var camera_anchor := Vector3(rig_pos.x, rig_pos.z, camera_radius())
	var anchors := PackedVector3Array()
	# E4a (2026-11-23), H2: Schattenwache nur mit Spalte > 0 und einer bekannten Sicht (sonst jeder Agent wie bisher)
	var shadow := _shadow_r > 0.0 and (have_view or extra_n > 0)
	var shadow_n := 0
	for agent in Squads.all_agents():   # Multiplayer Stufe 0: Agenten aller Trupps (ein Trupp: wie squad.agents)
		if agent.is_alive():
			var agent_r: float = Config.ACTIVE_RADIUS_AGENT
			if shadow and not Views.in_any_view(agent.global_position, VIEW_MARGIN):
				agent_r = minf(agent_r, _shadow_r)   # in keiner Sicht: kleiner Weckradius (für jeden Agenten gleich)
				shadow_n += 1
			anchors.append(Vector3(agent.global_position.x, agent.global_position.z, agent_r))
	stats["shadow_agents"] = shadow_n
	var car_anchors := anchors.duplicate()
	car_anchors.append(camera_anchor)
	if not use_view:
		anchors.append(camera_anchor)
	if extra_n > 0:
		# Multiplayer Stufe 0: je Zusatzsicht ein Kamera-Anker (Radius wie camera_radius, Zoom gedeckelt) – für die Autos immer,
		# für Passanten nur ohne Ausschnitt-Wachbereich (SW2_FRUSTUM=0)
		for v in Views.extras():
			var vp: Vector3 = v.pivot
			var extra_anchor := Vector3(vp.x, vp.z, Config.ACTIVE_RADIUS_CAMERA_BASE
				+ Config.ACTIVE_RADIUS_PER_ZOOM * minf(float(v.zoom), Config.ZOOM_MAX))
			car_anchors.append(extra_anchor)
			if not extra_view:
				anchors.append(extra_anchor)
	_collect_anchors(anchors, now)
	stats["anchors"] = anchors.size()

	var e := _view_edges if have_view else PackedFloat32Array([0, 0, -INF, 0, 0, -INF, 0, 0, -INF, 0, 0, -INF])
	var e0x := e[0]
	var e0z := e[1]
	var e0c := e[2]
	var e1x := e[3]
	var e1z := e[4]
	var e1c := e[5]
	var e2x := e[6]
	var e2z := e[7]
	var e2c := e[8]
	var e3x := e[9]
	var e3z := e[10]
	var e3c := e[11]
	var hyst: float = Config.ACTIVE_HYSTERESIS
	var awake_people: Array = []
	var in_view_count := 0
	var offscreen := 0
	for person in _crowd.pedestrians:
		var pos: Vector3 = person.global_position
		var x := pos.x
		var z := pos.z
		# Abstand zum Ausschnitt (< 0 innen); ohne Ausschnitt INF (e mit c = -INF)
		var vd := maxf(maxf(e0x * x + e0z * z - e0c, e1x * x + e1z * z - e1c), maxf(e2x * x + e2z * z - e2c, e3x * x + e3z * z - e3c))
		# m_in < 0: in einem Wachbereich; m_out > 0: außerhalb aller Wachbereiche plus Hysterese
		var m_in := INF
		var m_out := INF
		if use_view:
			var view_m := maxf(vd - VIEW_MARGIN, Vector2(x - rig_pos.x, z - rig_pos.z).length() - VIEW_MAX)
			m_in = view_m
			m_out = view_m - VIEW_HYST
		if extra_view:
			# Multiplayer Stufe 0: Ausschnitt der Zusatzsichten (nur für Wachen/Schlafen; vd bleibt lokal – Animationstakt, Zählung)
			var extra_m := Views.extra_view_distance(pos) - VIEW_MARGIN
			if extra_m < m_in:
				m_in = extra_m
			if extra_m - VIEW_HYST < m_out:
				m_out = extra_m - VIEW_HYST
		if m_in >= 0.0:
			for a: Vector3 in anchors:
				# Weiter als Radius + Hysterese (schon je Achse): ändert am Ergebnis nichts – ohne Wurzel überspringen
				var reach := a.z + hyst
				if absf(x - a.x) > reach or absf(z - a.y) > reach:
					continue
				var m := Vector2(x - a.x, z - a.y).length() - a.z
				if m < 0.0:
					m_in = m
					break   # wach: mehr muss man nicht wissen
				if m - hyst < m_out:
					m_out = m - hyst
		var zone := 1 if m_in < 0.0 else (-1 if m_out > 0.0 else 0)
		if person.asleep:
			# Ein Gefolgsmann schläft nie (_may_sleep). Ist er es doch – etwa weil er im Augenblick seiner
			# Bekehrung schon ruhte –, weckt ihn dieser Takt sofort: Nur wache Figuren stehen in crowd.awake,
			# und nur über diese Liste folgt, kämpft und zielt er (npc_combat, Gefolge).
			if zone == 1 or person.wake_until_ms > now or person.persuaded_by != null:
				person.set_asleep(false)
		elif zone == -1 and _may_sleep(person, now):
			person.set_asleep(true)
		if not person.asleep:
			awake_people.append(person)
			# Animationstakt: außerhalb des Bilds gröber (nur mit Ausschnitt-Wachbereich, sonst wie bisher überall voll)
			var off := have_view and vd > OFFSCREEN_MARGIN
			if off:
				offscreen += 1
			var stride := OFFSCREEN_STRIDE if off and use_view else 1
			if person.anim_stride_self != stride:
				person.anim_stride_self = stride
		if vd <= 0.0 and not person.is_dead:
			in_view_count += 1
	_crowd.awake = awake_people
	# RVO-LOD (walker._nobody_near): wer wach ist, zählt als möglicher Nachbar – Passanten und Agenten
	var population: Array = awake_people.duplicate()
	population.append_array(Squads.all_agents())   # Multiplayer Stufe 0: Agenten aller Trupps
	Walker.lod_population = population

	var awake_cars: Array = []
	for car in _traffic.cars:
		var zone := _zone(car.node.global_position, car_anchors)
		if car.asleep:
			if zone == 1 or car.wake_until_ms > now:
				_traffic.set_car_asleep(car, false)
		elif zone == -1 and car.wake_until_ms <= now:
			_traffic.set_car_asleep(car, true)  # lehnt ab, wenn das Auto gerade eine Kreuzung reserviert hat
		if not car.asleep:
			awake_cars.append(car)
	_traffic.awake = awake_cars
	stats["people_awake"] = awake_people.size()
	stats["cars_awake"] = awake_cars.size()
	stats["people_in_view"] = in_view_count
	stats["offscreen_awake"] = offscreen
	stats["path_tokens"] = Walker.path_tokens_used


## Multiplayer Stufe 0: Zusatzsichten dieser Einordnung merken (für _extras_moved). Ohne Zusatzsicht nur ein Größenvergleich.
func _note_extras(n: int) -> void:
	if n == 0:
		if not _class_extra.is_empty():
			_class_extra = PackedFloat32Array()
		return
	_class_extra.resize(n * 4)
	var list: Array = Views.extras()
	for i in n:
		var v = list[i]
		var p: Vector3 = v.pivot
		_class_extra[i * 4] = p.x
		_class_extra[i * 4 + 1] = p.z
		_class_extra[i * 4 + 2] = float(v.zoom)
		_class_extra[i * 4 + 3] = float(v.yaw)


## Ereignis-Anker dazunehmen: abgelaufene aus add_anchor streichen, dazu die jüngsten nicht gemeldeten Leichen (crowd.corpses
## ist nach Todeszeit geordnet – von hinten, bis eine zu alt ist). Ohne Kenntnis der Leichen (Meta died_ms) kein Anker.
func _collect_anchors(anchors: PackedVector3Array, now: int) -> void:
	var i := 0
	while i < _anchor_until.size():
		if _anchor_until[i] <= now:
			_anchor_pts.remove_at(i)
			_anchor_until.remove_at(i)
		else:
			anchors.append(_anchor_pts[i])
			i += 1
	var corpses: Variant = _crowd.get("corpses")
	if not (corpses is Array):
		return
	var list: Array = corpses
	var count := 0
	var k := list.size() - 1
	while k >= 0 and count < CORPSE_ANCHOR_MAX:
		var body = list[k]
		k -= 1
		if body == null or not is_instance_valid(body) or not body.has_meta("died_ms"):
			continue
		if now - int(body.get_meta("died_ms", 0)) > CORPSE_ANCHOR_MS:
			break   # ab hier sind alle älter
		if body.has_meta("body_reported") or body.has_meta("sunk") or body.has_meta("dissolving"):
			continue
		var at: Vector3 = (body as Node3D).global_position
		anchors.append(Vector3(at.x, at.z, CORPSE_ANCHOR_RADIUS))
		count += 1


## 1 = innerhalb eines Wach-Radius, -1 = außerhalb aller Radien plus Hysterese, 0 = dazwischen (Zustand behalten). (Autos)
static func _zone(pos: Vector3, anchors: PackedVector3Array) -> int:
	var margin := INF
	for a: Vector3 in anchors:
		margin = minf(margin, Vector2(pos.x - a.x, pos.z - a.y).length() - a.z)
	if margin < 0.0:
		return 1
	if margin > Config.ACTIVE_HYSTERESIS:
		return -1
	return 0


## Darf dieser Passant ruhen? Nicht mitten in einer Handlung – und Tote erst, wenn sie liegen.
static func _may_sleep(person, now: int) -> bool:
	if person.wake_until_ms > now or person.displaced or person.in_combat or person.persuaded_by != null:
		return false
	if person.controlled or person.hold_still or person.hands_up or person.has_meta("no_respawn"):
		return false
	if person.psycho_time > 0.0:
		# Psychogas: Der Anfall zählt in Spielzeit (walker._physics_process), wake() in Echtzeit – bei ruckelnden
		# Bildern lief das Wachfenster zuerst ab, der Schlafende blieb für immer Psycho (gemessen: 30 s, Rest 3,9 s)
		return false
	if person.has_meta("burning"):
		return false
	if person.has_meta("ragdoll") or person.has_meta("gib") or person.has_meta("hauled_by"):   # geschleifte Leiche (corpse_haul)
		return false  # Ragdoll oder fliegende Teile laufen noch (gore.gd)
	if person.is_down and not person.is_dead:
		return false  # Umfall-Animation läuft noch
	if person.is_on_script_path():
		return false  # Skriptbahn (Kiosktreppe, Tür des Stadtlebens): erst zu Ende gehen – sie endet in wenigen Sekunden
	return true
