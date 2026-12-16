extends Node
## building_collapse.gd – Einsturz eines GROSSEN Hauses als Folge von Etagenpaketen statt eines starren Blocks
## (Nutzer 2026-10-08: „der Einsturz von großen Gebäuden ist sehr starr, mehr Realismus“ – „Mix je nach Haus“).
##
## WAS GESCHIEHT: Beim Einsturz wird der Fassadenquader in PAKETE geschnitten (je zwei Etagen, 3 bis 7 Stück). Jedes Paket ist ein eigener
## Knoten mit eigenem Mesh; die Anbauten des Hauses (Balkone, Klimakästen, Reklame, Lichter, Aufbau) wandern nach ihrer Höhe in das
## Paket, zu dem sie gehören. Der Fassaden-Shader rechnet im Stückmodus (piece_mode, facade.gdshader): Die Fenster hängen am Paket
## und bewegen sich mit – sonst bliebe die Textur im Raum stehen, und die Wand glitte durch sie hindurch (das war der starre Eindruck).
##
## ZWEI ARTEN, je nach Haus (suchen sich selbst aus, was passt):
##   PANCAKE  Breite und mittelhohe Häuser. Die Pakete versagen von unten nach oben, jedes immer schneller: Das Paket staucht, beult
##            nach außen aus und knickt in seinem Gelenk; was darüber steht, sackt nach und verwirft sich (Schieflage, Versatz). Jedes
##            Versagen endet in einem harten Schlag – Staubstoß an der Bruchstelle, Kamerabeben, Brocken von der Kante. Am Ende
##            liegt alles flach zusammengedrückt in der Höhe des Schutthaufens.
##   KIPPEN   Hohe, schlanke Häuser mit freier Fallbahn. Der Unterbau staucht wie beim Pancake; der obere Block bricht in halber Höhe
##            ab, dreht sich über die Bruchkante nach außen (erst träge, dann schneller wie ein fallender Baum), löst sich bei etwa 40°
##            und schlägt auf der Straße auf, wo er in seine Pakete zerfällt, die weiterrutschen und liegen bleiben.
##
## ERZWUNGENE RICHTUNG (Tragpfeiler im Keller gesprengt, destruction.topple_building – Nutzer 2026-10-20): forced_dir = Seite des
## Pfeilers. Kein Würfel mehr über die Art, sondern die Bahn entscheidet:
##   KIPPEN   wenn der obere Block (so viele Pakete, wie 90 % der freien Bahn und 65 % der Höhe hergeben) mindestens zwei Pakete
##            umfasst und mindestens so hoch ist wie das Haus in Fallrichtung dick (TOPPLE_ASPECT_MIN). Das ersetzt die Regel „nur
##            über die schmale Achse“: Nach der Vierteldrehung wird die Dicke zur Höhe – ist der Block mindestens so lang wie dick,
##            liegt er danach flach und stellt sich nicht auf die breite Kante. Bricht schneller los (0,3 s statt 0,9 s).
##   NEIGEN   sonst (Bahn zu kurz, Haus zu gedrungen): Pancake, aber jedes Paket knickt zur Fallseite und rückt dorthin, das
##            unterste versagt schneller, der Staub quillt auf der Fallseite heraus. Ist die Bahn kurz, bleibt der Versatz klein –
##            die Nachbarn bekommen stattdessen schweren Schaden über die Fallzone (destruction._crush_fall_zone).
## Das Beben ist kurz (PILLAR_SHAKE_TIME): Das Haus hat schon 1,5 s geknarzt (destruction._creak).
##
## ALLES SKRIPT, KEINE PHYSIK-KÖRPER: Jolt hätte große, gestapelte Quader schwingen lassen (und gekostet); hier ist jede Bewegung eine
## einfache Rechnung je Bild, vorhersagbar und billig. Die Kollision des alten Körpers wird beim Losbrechen abgeschaltet (destruction._crush).
##
## ZUSAMMENSPIEL MIT destruction.gd: Das Skript bleibt bei Beben (Kamera), Staubwolke, Panik und Schutthaufen – hier laufen nur Bewegung,
## Staubstöße an den Bruchstellen, Brocken, Schläge und das Auflösen. Am Ende ruft es destruction._finish_collapse (Schutthaufen, Körper frei).

signal finished

const Config = preload("res://scripts/config.gd")
const Fx = preload("res://scripts/combat/fx.gd")

const GRAVITY := 9.81
const BAND_HEIGHT := 6.5             # Zielhöhe eines Pakets (zwei Etagen)
const MIN_BANDS := 3
const MAX_BANDS := 7
const MIN_HEIGHT := 12.0             # darunter bleibt es beim alten Absacken (zu wenig, um es zu zerlegen)
const SHAKE_TIME := 1.2              # wie destruction.COLLAPSE_SHAKE_TIME: erst bebt das Haus, dann bricht es los
const FLATTEN := 0.86                # so weit sind die Pakete am Ende zusammengedrückt (Anteil der Höhe)
const FIRST_FAIL := 0.95             # Dauer, in der das unterste Paket versagt; jedes weitere ist schneller (FAIL_ACCEL)
const FAIL_ACCEL := 0.80
const FAIL_GAP := 0.08               # Pause zwischen zwei Versagen
const FAIL_CRUSH := 0.62             # so weit staucht ein Paket bei seinem Versagen (der Rest kommt beim Zusammensacken)
const SETTLE_TIME := 1.1             # Zusammensacken nach dem letzten Schlag
const SLENDER_FROM := 1.9            # Höhe / schmalere Kante ab hier kommt KIPPEN in Frage
const TOPPLE_MAX_CHANCE := 0.85
const TOPPLE_DETACH := 0.70          # Winkel (rad), ab dem sich der obere Block löst
const TOPPLE_ACCEL := 2.1            # rad/s² · sin(Winkel): Fallbeschleunigung des Blocks
const TOPPLE_MAX_TILT := 1.62        # ein Block dreht sich beim Kippen höchstens etwa eine Vierteldrehung (rad ≈ 93°) aus der Senkrechten
const SPIN_DRAG := 0.8               # Dämpfung der Drehung im freien Flug (1/s)
const SPIN_DRAG_LIMIT := 7.0         # ... und über der Vierteldrehung hinaus (1/s)
const FLAT_RATE := 4.5               # so schnell legt sich ein aufliegendes Paket flach (1/s)
# --- erzwungene Richtung (Tragpfeiler) ---
const PILLAR_SHAKE_TIME := 0.5       # Beben vor dem Losbrechen – das Knarzen lief schon (destruction.PILLAR_CREAK_TIME)
const TOPPLE_ASPECT_MIN := 1.0       # KIPPEN nur, wenn der obere Block mindestens so hoch ist wie das Haus in Fallrichtung dick
const TOPPLE_START := 0.9            # so lange nach dem ersten Versagen beginnt der obere Block zu kippen (s) ...
const FORCED_TOPPLE_START := 0.3     # ... und so schnell, wenn ein Pfeiler fehlt
const FORCED_HINGE := Vector2(3.5, 6.0)   # Knick je Paket zur Fallseite (Grad)
const LEAN_SHIFT := Vector2(0.8, 1.4)     # NEIGEN: Versatz je Paket zur Fallseite (m, bei freier Bahn)
const FORCED_TOPPLE_SHIFT := Vector2(0.2, 0.6)   # KIPPEN mit Pfeiler: der Unterbau sackt etwas zur Fallseite
const LEAN_FIRST_FAIL := 0.8         # NEIGEN: das unterste Paket versagt 20 % schneller (ihm fehlt der Pfeiler)
const LEAN_DUST_SIDE := 0.85         # Anteil der Staubstöße auf der Fallseite
const RUNWAY_UNKNOWN := -1.0

class Piece:
	var pivot: Node3D                # Mitte des Pakets (Kinder: Fassadenmesh und Anbauten)
	var mesh: MeshInstance3D
	var size := Vector3.ONE          # Breite, Höhe (ungestaucht), Tiefe
	var index := 0
	var crush := 0.0                 # 0..FLATTEN
	var bulge := 1.0                 # Ausbeulen in x/z
	var hinge := 0.0                 # Knick in Radiant, Achse hinge_axis
	var hinge_axis := Vector3.RIGHT
	var shift := Vector2.ZERO        # Zittern im Beben (lokal x/z)
	var shift_plan := Vector2.ZERO   # Versatz gegen das Paket darunter, wächst mit dem Versagen
	var fail_start := 0.0
	var fail_dur := 1.0
	var fail_target := FAIL_CRUSH
	var failed := false
	var upper := false               # gehört zum oberen Block (KIPPEN)
	var free := false                # fliegt frei (nach dem Lösen)
	var landed := false
	var pos := Vector3.ZERO          # Mitte, Weltkoordinaten
	var basis := Basis.IDENTITY
	var vel := Vector3.ZERO
	var spin := Vector3.ZERO         # Drehrate je Achse (rad/s)
	var rest_age := 0.0
	var bounces := 0

var _d                               # destruction.gd
var _b                               # Building
var _ground := 0.0
var _origin := Vector3.ZERO          # Mitte der Grundfläche am Boden (x, Boden, z)
var _pieces: Array[Piece] = []
var _size := Vector3.ONE             # Breite, Gesamthöhe, Tiefe (ohne Stauchung)
var _main_h := 0.0                   # Höhe des Hauptkörpers (ohne Aufbau)
var _t := -1.0                       # Zeit seit begin(); <0 = noch nicht gestartet
var _mode := "pancake"
var _lean := Vector3.RIGHT           # Richtung der Schieflage / des Kippens (waagerecht)
var _lean_axis := Vector3.FORWARD    # Gelenkachse: quer zur Schieflage
var _crushed := false                # _crush(b) ist schon gerufen
var _rumble := [0]
var _gain := 1.0
var _weight := 1.0
var _finished_called := false
var _cut := 0                        # KIPPEN: erstes Paket des oberen Blocks
var _theta := 0.0                    # KIPPEN: Winkel des oberen Blocks über die Bruchkante
var _damage0 := 0.0                  # Schadenswert der Fassade beim Losbrechen
var _theta_rate := 0.0
var _hinge_local := Vector3.ZERO     # KIPPEN: Lage der Bruchkante gegen die Unterkante des Pakets _cut (lokal)
var _detached := false
var _impact_done := false
var _settle_start := -1.0
var _end_time := 0.0                 # voraussichtliches Ende (für die Staubwolke)
# Multiplayer Stufe 3 (2026-11-18): destruction.net_collapse setzt force_mode/force_dir für die Dauer eines Aufrufs aus dem
# Ereignis COLLAPSE ("block" = keine Pakete, siehe setup); mode_name unten ist die gewählte Art, die der Host meldet.
static var force_mode := ""            # nur für Tests: "pancake" | "topple" erzwingt die Art (topple nur mit freier Bahn)
static var force_dir := Vector3.ZERO     # nur für Tests: bevorzugte Fallrichtung beim Kippen (wenn die Bahn frei ist)
var duration := 5.0                  # voraussichtliche Dauer bis zum Ende (destruction reicht sie an die Staubwolke)
var mode_name := "pancake"           # "pancake" | "topple" | "lean"
var persistent := false              # KIPPEN: die oberen Pakete bleiben als Schutt liegen (der Knoten lebt weiter)
var forced_dir := Vector3.ZERO       # erzwungene Fallrichtung (b.topple_dir); ZERO = Art und Richtung nach Haus und Zufall
var shake_time := SHAKE_TIME         # Beben vor dem Losbrechen (erzwungen: PILLAR_SHAKE_TIME)
var fall_reach := 0.0                # wie weit es zur Fallseite herauskommt (destruction rückt die Staubwolke um die Hälfte)
var _runway_m := RUNWAY_UNKNOWN      # freie Bahn in Fallrichtung (m), nur bei erzwungener Richtung gemessen
var _up := 0                         # erzwungenes KIPPEN: so viele Pakete hat der obere Block
var _topple_start := TOPPLE_START
var _zone_done := false              # NEIGEN: Fallzone schon getroffen


## Zerlegt das Haus in Pakete. false = nicht möglich (dann läuft der alte Einsturz). Ändert bis dahin NICHTS am Haus.
func setup(d, b, ground: float) -> bool:
	if force_mode == "block":
		return false   # Multiplayer Stufe 3 (2026-11-18): der Host fiel als Block (destruction.net_collapse, Art 0)
	_d = d
	_b = b
	_ground = ground
	if not is_instance_valid(b.body):
		return false
	var box: MeshInstance3D = d._box_of(b.body)
	if box == null or not (box.mesh is BoxMesh) or not (_solid_material(box) is ShaderMaterial):
		return false
	var mat := _solid_material(box) as ShaderMaterial
	if mat.shader == null or not mat.shader.code.contains("piece_mode"):
		return false   # Fassaden-Shader ohne Stückmodus (z. B. fremdes Material): lieber der alte Einsturz
	var box_size: Vector3 = (box.mesh as BoxMesh).size
	if box_size.y < MIN_HEIGHT or minf(box_size.x, box_size.z) < 4.0:
		return false
	_main_h = box_size.y
	var topple: Variant = b.get("topple_dir")
	if topple is Vector3 and (topple as Vector3) != Vector3.ZERO:
		forced_dir = topple
		shake_time = PILLAR_SHAKE_TIME
	_size = Vector3(box_size.x, b.size.y, box_size.z)
	_weight = d.collapse_weight(b.size)
	_gain = d.collapse_gain(_weight)
	_origin = Vector3(b.base.x, ground, b.base.z)
	var n := clampi(roundi(box_size.y / BAND_HEIGHT), MIN_BANDS, MAX_BANDS)
	if box_size.y / minf(box_size.x, box_size.z) >= SLENDER_FROM:
		n = maxi(n, 4)   # schlanke Häuser brauchen genug Pakete, um oben abzuscheren
	var band_h := box_size.y / float(n)
	var body: StaticBody3D = b.body
	var body_xf: Transform3D = body.global_transform

	# --- Pakete anlegen (noch unsichtbar im Haus: Ruhelage deckt sich mit dem Fassadenquader) ---
	for i in n:
		var p := Piece.new()
		p.index = i
		p.size = Vector3(box_size.x, band_h, box_size.z)
		var local_y := -box_size.y / 2.0 + (float(i) + 0.5) * band_h
		var xf := body_xf * Transform3D(Basis.IDENTITY, Vector3(0.0, local_y, 0.0))
		p.pivot = Node3D.new()
		p.pivot.name = "CollapsePiece_%d" % i
		add_child(p.pivot)
		p.pivot.global_transform = xf
		p.mesh = MeshInstance3D.new()
		p.mesh.mesh = BoxMesh.new()
		(p.mesh.mesh as BoxMesh).size = p.size
		p.mesh.material_override = _piece_material(mat, xf, Vector2(body_xf.origin.y - box_size.y / 2.0, box_size.y))
		p.mesh.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		p.pivot.add_child(p.mesh)
		_copy_instance_params(box, p.mesh)
		_damage0 = float(p.mesh.get_instance_shader_parameter("damage")) if p.mesh.get_instance_shader_parameter("damage") != null else 0.0
		p.pos = xf.origin
		p.basis = xf.basis
		_pieces.append(p)

	# --- Anbauten in die Pakete ---
	var top := _pieces.size() - 1
	for child in body.get_children():
		if child == box or child is CollisionShape3D or child is NavigationObstacle3D or not (child is Node3D):
			continue
		var node := child as Node3D
		var local_node_y: float = node.position.y
		var idx := clampi(int(floor((local_node_y + box_size.y / 2.0) / band_h)), 0, top)
		if String(node.name).ends_with("_Tier"):
			idx = top
			if node is CollisionObject3D:
				(node as CollisionObject3D).collision_layer = 0
		node.reparent(_pieces[idx].pivot, true)
	# Fassadenmeshes, die als Anbau mitgewandert sind (Aufbau, Typ-Fassaden): auf Stückmodus umstellen
	for mesh in b.geometry:
		if not is_instance_valid(mesh) or mesh == box:
			continue
		var solid := _solid_material(mesh)
		if solid is ShaderMaterial:
			mesh.material_override = _piece_material(solid as ShaderMaterial, mesh.global_transform)
			# Die geparkte Fassade ist jetzt im Paket – building_interiors darf sie beim Abmelden (Strichzeichnung aus) nicht
			# zurücksetzen, sonst verlöre das Paket seinen Stückmodus und die Fenster glitten über die fallende Wand
			mesh.remove_meta("cut_material")
			mesh.remove_meta("material")
	for p in _pieces:
		d._set_gi_off(p.pivot)   # bewegte Geometrie würde die Globalbeleuchtung ständig neu berechnen lassen
	box.visible = false          # der alte Quader ist ersetzt – das Haus sieht im selben Bild genauso aus

	_choose_mode()
	_plan()
	if OS.get_environment("SW2_COLLAPSE_LOG") != "":
		print("COLLAPSE: %s, %d Pakete à %.1f m, Haus %.1f x %.1f x %.1f, Dauer %.1f s, Richtung %s" % [_mode, _pieces.size(), band_h, _size.x, _main_h, _size.z, duration, _lean])
	return true


## Das eigentliche Fassadenmaterial eines Meshes: Steht das Haus gerade AUFGESCHNITTEN da (jemand ist drin – beim Pfeilereinsturz der
## Normalfall), trägt der Quader den Kanten-Shader der Strichzeichnung, und building_interiors hat die Fassade unter der Meta
## "cut_material" geparkt (_set_wireframe); in der Röntgen-Ansicht unter "material" (_apply_xray_cell). Ohne diesen Blick dorthin fiel
## jedes besetzte Haus als starrer Block statt in Paketen (gemessen 2026-10-20, Pfeilertest: Haus A mit vier Insassen).
static func _solid_material(mesh: MeshInstance3D) -> Material:
	for key: String in ["cut_material", "material"]:
		if mesh.has_meta(key):
			var parked: Variant = mesh.get_meta(key)
			if parked is Material:
				return parked
	return mesh.material_override


## Kopie des Fassadenmaterials im Stückmodus: piece_rest = Weltlage des Meshes VOR dem Einsturz.
## house (x = Welthöhe des Hausfußes, y = Höhe des Baukörpers): nur für die PAKETE des Fassadenquaders. Ein Paket ist ein
## Höhenband von 4 bis 21 m – der Fassaden-Shader läse aus seinem Quader ein eigenes (meist niedriges) Haus, und der
## Straßenschein am Turmfuß (facade.gdshader, fb_house / piece_house) spränge im ersten Bild des Einsturzes. Mitgewanderte
## Fassaden (Aufbau) geben nichts mit: Sie sind ganze Quader, der Shader liest ihre Maße aus piece_rest.
func _piece_material(src: ShaderMaterial, rest: Transform3D, house := Vector2.ZERO) -> ShaderMaterial:
	var mat := src.duplicate() as ShaderMaterial
	mat.set_shader_parameter("piece_mode", 1.0)
	mat.set_shader_parameter("piece_rest", rest)
	if house.y > 0.0:
		mat.set_shader_parameter("piece_house", house)
	return mat


func _copy_instance_params(from: MeshInstance3D, to: MeshInstance3D) -> void:
	for key: String in ["variation", "signature", "damage"]:
		var value: Variant = from.get_instance_shader_parameter(key)
		if value != null:
			to.set_instance_shader_parameter(key, value)
	for i in 12:
		var broken: Variant = from.get_instance_shader_parameter("broken_%d" % i)
		if broken != null:
			to.set_instance_shader_parameter("broken_%d" % i, broken)
	var shown: Variant = from.get_instance_shader_parameter("damage")
	var start := float(shown) if shown != null else 0.0
	to.set_instance_shader_parameter("damage", start)


## Fenster und Lichtband der Pakete aus (wie destruction._power_set "facade"). Nach dem Knarzen ist der Strom schon weg, die
## Pakete haben den Fensterkreis aber vom alten Quader kopiert – womöglich mitten in einem Aufflackern.
func windows_off() -> void:
	for p in _pieces:
		if not is_instance_valid(p.mesh):
			continue
		var sig: Variant = p.mesh.get_instance_shader_parameter("signature")
		if sig is Vector4:
			var on := sig as Vector4
			p.mesh.set_instance_shader_parameter("signature", Vector4(0.0, on.y, 0.0, on.w))


# ==============================================================================
#  ART UND ABLAUF PLANEN
# ==============================================================================

func _choose_mode() -> void:
	if forced_dir != Vector3.ZERO:
		_choose_forced()
		return
	# Schieflage in eine zufällige waagerechte Achse; beim Kippen die mit der freiesten Bahn
	var dirs := [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]
	dirs.shuffle()
	_lean = dirs[0]
	var slender := _main_h / minf(_size.x, _size.z)
	var chance := clampf((slender - SLENDER_FROM) / 0.9, 0.0, 1.0) * TOPPLE_MAX_CHANCE
	_mode = "pancake"
	if force_mode == "topple":
		chance = 1.0
	if (randf() < chance and _pieces.size() >= 4) and force_mode != "pancake":
		var best := -1.0
		var best_dir := Vector3.ZERO
		var upper_h := _main_h * 0.5
		if force_dir != Vector3.ZERO:
			dirs.erase(force_dir)
			dirs.push_front(force_dir)
		for dir: Vector3 in dirs:
			# Gekippt wird über die SCHMALE Seite des Grundrisses (nur dort legt sich ein Block hin, statt sich auf die breite Kante
			# zu stellen): entlang X nur, wenn X nicht deutlich breiter ist als Z, und umgekehrt
			var extent_along := absf(dir.x) * _size.x + absf(dir.z) * _size.z
			var extent_across := absf(dir.z) * _size.x + absf(dir.x) * _size.z
			if extent_along > extent_across * 1.15:
				continue
			var room := _runway(dir, upper_h)
			if room > best:
				best = room
				best_dir = dir
		if best >= 1.0:   # 1.0 = die ganze Fallbahn ist frei
			_mode = "topple"
			_lean = best_dir
	_lean_axis = _lean.cross(Vector3.UP).normalized()
	mode_name = _mode


## ERZWUNGENE RICHTUNG: KIPPEN, wenn die Bahn einen oberen Block aus mindestens zwei Paketen hergibt, der mindestens so hoch
## ist wie das Haus in Fallrichtung dick – sonst NEIGEN. Kein Würfel: Wer den Pfeiler sprengt, soll vorhersagen können, was
## passiert.
func _choose_forced() -> void:
	_lean = forced_dir
	_lean_axis = _lean.cross(Vector3.UP).normalized()
	var band := _pieces[0].size.y
	var along := absf(_lean.x) * _size.x + absf(_lean.z) * _size.z
	_runway_m = _d._runway_length(_b, _lean)
	var up := mini(floori(minf(_runway_m * 0.9, _main_h * 0.65) / band), _pieces.size() - 1)
	_mode = "lean"
	if force_mode != "pancake" and up >= 2 and float(up) * band >= TOPPLE_ASPECT_MIN * along:
		_mode = "topple"
		_up = up
	mode_name = _mode


## Wie viel der Fallbahn in Richtung dir ist frei (0..1)? Nachbarn ab 7 m Höhe versperren sie; niedrige Anbauten und Sockel nicht.
## Über das Raster (destruction._runway_length) statt über alle Häuser der Stadt.
func _runway(dir: Vector3, upper_h: float) -> float:
	var reach := upper_h * 0.95
	return 1.0 if _d._runway_length(_b, dir, reach) >= reach else 0.0


func _plan() -> void:
	var n := _pieces.size()
	# Reihenfolge des Versagens: von unten nach oben, jedes schneller
	var t := 0.0
	var dur := FIRST_FAIL
	var last_lower := n - 1
	var forced := forced_dir != Vector3.ZERO
	var band := _pieces[0].size.y
	if _mode == "topple":
		if forced:
			_cut = clampi(n - _up, 1, n - 1)   # fest aus der Bahn (_choose_forced), kein Würfel
			_topple_start = FORCED_TOPPLE_START
		else:
			_cut = clampi(roundi(float(n) * randf_range(0.42, 0.62)), 2, n - 1)
		last_lower = _cut - 1
		for i in range(_cut, n):
			_pieces[i].upper = true
		fall_reach = float(n - _cut) * band * 0.95
	# NEIGEN bei kurzer Bahn: Der Stapel rückt nur so weit, wie Platz ist (+2 m Schutt), der Rest ist Schaden in der Fallzone
	var shift_scale := 1.0
	if _mode == "lean":
		shift_scale = clampf((_runway_m + 2.0) / (float(n) * 1.1), 0.25, 1.0)
		fall_reach = _lean_reach()
	var lean_flat := Vector2(_lean.x, _lean.z)
	for i in range(0, last_lower + 1):
		var p := _pieces[i]
		p.fail_start = t
		p.fail_dur = dur * (LEAN_FIRST_FAIL if _mode == "lean" and i == 0 else 1.0)
		p.fail_target = FAIL_CRUSH * randf_range(0.9, 1.1)
		# Knick quer zur Schieflage: jedes versagende Paket neigt das darüber ein wenig weiter
		p.hinge_axis = _lean_axis
		if forced:
			# Pfeiler weg: ALLE Knicke zur Fallseite (negativer Winkel um lean × UP neigt die Oberseite zu _lean)
			p.hinge = -deg_to_rad(randf_range(FORCED_HINGE.x, FORCED_HINGE.y))
			if _mode == "lean":
				p.shift_plan = lean_flat * randf_range(LEAN_SHIFT.x, LEAN_SHIFT.y) * shift_scale
			else:
				p.shift_plan = lean_flat * randf_range(FORCED_TOPPLE_SHIFT.x, FORCED_TOPPLE_SHIFT.y)
		else:
			p.hinge = deg_to_rad(randf_range(1.5, 3.2)) * (1.0 if randf() < 0.8 else -1.0)
			p.shift_plan = Vector2(randf_range(-0.5, 0.5), randf_range(-0.5, 0.5)) * 1.6
		t += p.fail_dur + FAIL_GAP
		dur *= FAIL_ACCEL
	var fail_end := t
	if _mode == "topple":
		# oberer Block: Gelenk an der Bruchkante (Seite der Schieflage), Winkelbeschleunigung wie ein fallender Baum
		var piece_cut: Piece = _pieces[_cut]
		_hinge_local = _to_local_dir(_lean) * (absf(_lean.x) * _size.x / 2.0 + absf(_lean.z) * _size.z / 2.0)
		_theta = deg_to_rad(1.5)
		_theta_rate = 0.0
		# Der Block beginnt sich erst zu lösen, wenn der Unterbau schon sackt
		_settle_start = -1.0
		duration = shake_time + maxf(fail_end, 3.4) + 2.4 + SETTLE_TIME
		persistent = true
	else:
		duration = shake_time + fail_end + SETTLE_TIME + 0.4
	_end_time = duration


func _to_local_dir(world_dir: Vector3) -> Vector3:
	# Die Pakete stehen anfangs achsparallel (Häuser sind nie gedreht): lokal = Welt
	return world_dir


# ==============================================================================
#  ABLAUF
# ==============================================================================

func begin() -> void:
	_t = 0.0


func _process(delta: float) -> void:
	if _t < 0.0 or _finished_called:
		return
	_t += delta
	if _t < shake_time:
		_shake_phase(delta)
	else:
		if not _crushed:
			_crushed = true
			_d._crush(_b)
			if is_instance_valid(_b.body):
				(_b.body as CollisionObject3D).collision_layer = 0
		_fall_phase(delta)
	_darken()
	_pose()
	_rumble_tick()
	if _t >= _end_time:
		_end()


## Beben: das Haus zittert, das unterste Paket sackt schon ein wenig, an der Fassade platzt Staub ab.
func _shake_phase(delta: float) -> void:
	var k := clampf(_t / shake_time, 0.0, 1.0)
	var low := _pieces[0]
	low.crush = 0.07 * k * k
	low.bulge = 1.0 + 0.012 * k
	for p in _pieces:
		var jitter := Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * 0.10 * k
		p.shift = jitter if p.index > 0 else Vector2.ZERO
	# zwei, drei Risse im Putz
	if _crack_due(0.3) or _crack_due(0.7):
		_dust_burst(randi() % maxi(1, _pieces.size() / 2 + 1), 0.55, false)


var _cracks := {}


func _crack_due(at: float) -> bool:
	var key := int(at * 100.0)
	if _cracks.has(key) or _t < at * shake_time:
		return false
	_cracks[key] = true
	return true


func _fall_phase(delta: float) -> void:
	var t := _t - shake_time   # Zeit seit dem Losbrechen
	for p in _pieces:
		p.shift = p.shift * 0.0
	var any_pending := false
	# Unterbau (und beim Pancake alles): Versagen nacheinander
	for p in _pieces:
		if p.upper:
			continue
		var f := clampf((t - p.fail_start) / p.fail_dur, 0.0, 1.0)
		if f > 0.0 and not p.failed:
			# beschleunigt zusammenbrechen, dann abrupt stehen: der harte Schlag
			p.crush = maxf(p.crush, p.fail_target * f * f)
			p.bulge = 1.0 + 0.09 * f
			if f >= 1.0:
				p.failed = true
				_hit(p)
		elif not p.failed:
			any_pending = true
	if _mode == "topple":
		_topple(delta, t)
	# Zusammensacken: nach dem letzten Schlag werden alle Pakete flach gedrückt
	var all_failed := true
	for p in _pieces:
		if not p.upper and not p.failed:
			all_failed = false
	if all_failed and (_mode != "topple" or _impact_done):
		if _settle_start < 0.0:
			_settle_start = t
			_dust_burst(_pieces.size() / 2, 1.2, true)
			if Fx.shake_callback.is_valid():
				Fx.shake_callback.call(0.9 * Config.COLLAPSE_SHAKE * _gain, _origin)
		var s := clampf((t - _settle_start) / SETTLE_TIME, 0.0, 1.0)
		s = 1.0 - pow(1.0 - s, 2.0)
		for p in _pieces:
			if p.upper:
				continue
			p.crush = lerpf(p.fail_target, FLATTEN, s)
			p.bulge = lerpf(1.09, 1.12, s)


## Schlag am Ende eines Versagens: Staubstoß, Beben, Brocken, Krachen.
## NEIGEN: Der erste Schlag (unterstes Paket) wirft das Haus zur Fallseite – dann trifft es die Fallzone davor.
func _hit(p: Piece) -> void:
	_dust_burst(p.index, 1.0, true)
	if Fx.shake_callback.is_valid():
		Fx.shake_callback.call(0.45 * Config.COLLAPSE_SHAKE * _gain, _origin)
	var top_y := _stack_top_y(p.index)
	var side := forced_dir   # erzwungen: die Brocken kommen meist von der Fallseite
	for i in randi_range(3, 5):
		_d._break_off_chunk_at(_b.base, _b.size, _b.facade, top_y + randf_range(0.0, 1.5), _ground,
			side if side != Vector3.ZERO and randf() < LEAN_DUST_SIDE else Vector3.ZERO)
	_d._collapse_impact_sfx(_origin + Vector3.UP * top_y, _weight, -9.0)
	if _mode == "lean" and p.index == 0 and not _zone_done:
		_zone_done = true
		_d._crush_fall_zone(_b, _lean, _lean_reach())


## NEIGEN: so weit kommt das Haus zur Fallseite heraus – 45 % der Höhe, mindestens 4 m, höchstens bis 1 m hinter den Nachbarn.
func _lean_reach() -> float:
	return clampf(_main_h * 0.45, 4.0, maxf(_runway_m + 1.0, 4.0))


## Staub an der Bruchstelle des Pakets index: an einer der Fassaden, auf Höhe seiner Mitte.
func _dust_burst(index: int, scale: float, big: bool) -> void:
	if index < 0 or index >= _pieces.size():
		return
	var p := _pieces[index]
	var normal: Vector3 = [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD].pick_random()
	if forced_dir != Vector3.ZERO:
		if randf() < LEAN_DUST_SIDE:
			normal = _lean   # erzwungen: der Staub quillt dort heraus, wohin das Haus fällt
	elif big and randf() < 0.6:
		normal = _lean
	var half := absf(normal.x) * _size.x / 2.0 + absf(normal.z) * _size.z / 2.0
	var tangent := normal.cross(Vector3.UP)
	var along := (absf(tangent.x) * _size.x + absf(tangent.z) * _size.z) / 2.0
	var at := p.pos + normal * (half * p.bulge + 0.2) + tangent * randf_range(-along, along) * 0.8
	var size := clampf(minf(_size.x, _size.z) / 9.0, 0.9, 2.0) * scale
	Fx.wall_impact(_d, at, normal, size)


## Oberkante des Stapels bis einschließlich Paket index (Weltkoordinate y).
func _stack_top_y(index: int) -> float:
	var y := _ground
	for i in range(0, index + 1):
		y += _pieces[i].size.y * (1.0 - _pieces[i].crush)
	return y


# ==============================================================================
#  KIPPEN: der obere Block
# ==============================================================================

func _topple(delta: float, t: float) -> void:
	var upper := _upper_pieces()
	if upper.is_empty():
		return
	if not _detached:
		# Der Block bleibt zunächst ruhig, bis der Unterbau etwa zur Hälfte versagt hat
		var started := t > _pieces[0].fail_start + _topple_start
		if started:
			_theta_rate += TOPPLE_ACCEL * (sin(_theta) + 0.05) * delta
			_theta += _theta_rate * delta
			if _theta >= TOPPLE_DETACH:
				_detach(delta)
	else:
		for p in upper:
			_fly(p, delta)


func _upper_pieces() -> Array[Piece]:
	var result: Array[Piece] = []
	for p in _pieces:
		if p.upper:
			result.append(p)
	return result


## Der Block löst sich: Jedes Paket fliegt mit seiner augenblicklichen Geschwindigkeit weiter, etwas auseinandergezogen.
func _detach(delta: float) -> void:
	_detached = true
	var upper := _upper_pieces()
	# Drehung des Blocks um die Bruchkante: Achse = _lean_axis, Rate = _theta_rate; Gelenkpunkt im Weltraum
	var hinge_point := _hinge_world()
	var omega := _lean_axis * (-_theta_rate)   # Drehsinn so, dass die Oberseite nach _lean kippt (siehe _pose_upper)
	for p in upper:
		var arm := p.pos - hinge_point
		p.vel = omega.cross(arm)
		# EINE gemeinsame Drehung (die des Blocks) plus ein Hauch Gieren – kein Taumeln: Ein Stockwerk kippt nicht um 180°
		p.spin = omega * randf_range(0.92, 1.08) + Vector3(0.0, randf_range(-0.12, 0.12), 0.0)
		p.free = true
		# oben gelegene Pakete lösen sich ein wenig stärker nach außen: reißt den Block in seine Teile
		p.vel += _lean * float(p.index - _cut) * 0.7


func _hinge_world() -> Vector3:
	# Bruchkante: Oberkante des Unterbaus an der Seite der Schieflage
	var y := _stack_top_y(_cut - 1)
	var half := absf(_lean.x) * _size.x / 2.0 + absf(_lean.z) * _size.z / 2.0
	return Vector3(_origin.x, y, _origin.z) + _lean * half


## Freier Flug und Aufprall eines Pakets des oberen Blocks.
func _fly(p: Piece, delta: float) -> void:
	if p.landed:
		p.rest_age += delta
		return
	p.vel.y -= GRAVITY * delta
	p.pos += p.vel * delta
	# Drehung: gedämpft, und über eine Vierteldrehung hinaus fast ganz angehalten
	var tilt := acos(clampf((p.basis * Vector3.UP).dot(Vector3.UP), -1.0, 1.0))
	p.spin *= exp(-(SPIN_DRAG_LIMIT if tilt > TOPPLE_MAX_TILT else SPIN_DRAG) * delta)
	var angle := p.spin.length() * delta
	if angle > 0.00001:
		p.basis = (Basis(p.spin.normalized(), angle) * p.basis).orthonormalized()
	# tiefster Eckpunkt
	var he := p.size.y * (1.0 - p.crush) * 0.5
	var low := p.pos.y
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				var corner: Vector3 = p.pos + p.basis * Vector3(sx * p.size.x * 0.5, sy * he, sz * p.size.z * 0.5)
				low = minf(low, corner.y)
	if low < _ground + 0.05:
		p.pos.y += (_ground + 0.05) - low
		var speed := absf(p.vel.y)
		if not _impact_done:
			_impact_done = true
			_land_impact(p)
		if speed > 3.0 and p.bounces < 2:
			p.bounces += 1
			p.vel.y = speed * 0.18
			p.vel.x *= 0.7
			p.vel.z *= 0.7
			p.spin *= 0.4
			_dust_at(p.pos, minf(speed * 0.12, 1.4))
			if Fx.shake_callback.is_valid():
				Fx.shake_callback.call(minf(speed * 0.05, 0.6) * Config.COLLAPSE_SHAKE * _gain, p.pos)
		else:
			p.vel.y = 0.0
			p.vel.x *= exp(-1.6 * delta)
			p.vel.z *= exp(-1.6 * delta)
			p.spin *= exp(-3.0 * delta)
			# aufliegend legt sich das Paket sanft flach (statt zu springen): auf die Seite, die am weitesten nach unten zeigt
			var flat := _flat_basis(p)
			p.basis = p.basis.slerp(flat, 1.0 - exp(-FLAT_RATE * delta)).orthonormalized()
			if p.vel.length() < 0.6 and p.basis.get_rotation_quaternion().angle_to(flat.get_rotation_quaternion()) < 0.03:
				p.landed = true
				p.free = false
				_lay_flat(p)


## Erster Aufschlag des Blocks: Beben, Staubwalze, Verschüttete.
func _land_impact(p: Piece) -> void:
	_dust_at(p.pos, 2.0)
	if Fx.shake_callback.is_valid():
		Fx.shake_callback.call(1.1 * Config.COLLAPSE_SHAKE * _gain, p.pos)
	_d._collapse_impact_sfx(p.pos, _weight, 2.0)
	# Wer unter der Fallbahn steht: Platz = Fläche vom Haus bis zur Aufschlagstelle. Figuren, Autos, Straßenobjekte, Häuser
	# und Strukturen darin über destruction._crush_fall_zone (meldet beim Pfeiler-Einsturz auch building_collapsed).
	var half_along := absf(_lean.x) * _size.x / 2.0 + absf(_lean.z) * _size.z / 2.0
	var reach := maxf(absf(p.pos.x - _origin.x) * absf(_lean.x) + absf(p.pos.z - _origin.z) * absf(_lean.z) - half_along, 4.0) + 6.0
	_d._crush_fall_zone(_b, _lean, reach)
	for i in randi_range(5, 8):
		_d._break_off_chunk_at(Vector3(p.pos.x, _ground, p.pos.z), Vector3(8.0, 8.0, 8.0), _b.facade, _ground + randf_range(1.0, 4.0), _ground)


func _dust_at(at: Vector3, scale: float) -> void:
	Fx.wall_impact(_d, Vector3(at.x, _ground + 0.4, at.z), Vector3.UP, scale)


## Die Drehung, in der das Paket flach liegt: die Seite, die am weitesten nach unten zeigt, wird zur Unterseite.
func _flat_basis(p: Piece) -> Basis:
	var best_axis := Vector3.UP
	var best_dot := -2.0
	for axis: Vector3 in [Vector3.RIGHT, Vector3.UP, Vector3.BACK]:
		for sgn in [-1.0, 1.0]:
			var world_axis: Vector3 = p.basis * (axis * sgn)
			var dot := world_axis.dot(Vector3.DOWN)
			if dot > best_dot:
				best_dot = dot
				best_axis = world_axis
	return (Basis(Quaternion(best_axis, Vector3.DOWN)) * p.basis).orthonormalized()


## Das Paket liegt flach: Drehung einrasten und mit der Unterkante auf den Boden setzen.
func _lay_flat(p: Piece) -> void:
	p.basis = _flat_basis(p)
	# Auflage: Hälfte der Ausdehnung entlang der neuen Unterseite
	var ext := Vector3(p.size.x, p.size.y * (1.0 - p.crush), p.size.z) * 0.5
	var low := p.pos.y
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				low = minf(low, (p.pos + p.basis * Vector3(sx * ext.x, sy * ext.y, sz * ext.z)).y)
	p.pos.y += (_ground + 0.02) - low


# ==============================================================================
#  POSE
# ==============================================================================

func _pose() -> void:
	# Unterbau (beim Pancake die ganze Kette) als gelenkiger Stapel von unten nach oben
	var frame_pos := _origin
	var frame_basis := Basis.IDENTITY
	for p in _pieces:
		if p.free or p.landed:
			_apply(p, p.pos, p.basis)
			continue
		if p.upper and _mode == "topple":
			continue   # den oberen Block stellt _pose_upper
		var he := p.size.y * (1.0 - p.crush)
		var kink := Basis(p.hinge_axis, p.hinge * clampf(p.crush / maxf(p.fail_target, 0.01), 0.0, 1.0))
		frame_basis = frame_basis * kink
		var progress := clampf(p.crush / maxf(p.fail_target, 0.01), 0.0, 1.0)
		var offset := Vector3(p.shift.x + p.shift_plan.x * progress, 0.0, p.shift.y + p.shift_plan.y * progress)
		var bottom := frame_pos + frame_basis * offset
		p.pos = bottom + frame_basis * Vector3(0.0, he * 0.5, 0.0)
		p.basis = frame_basis
		_apply(p, p.pos, p.basis)
		frame_pos = bottom + frame_basis * Vector3(0.0, he, 0.0)
	if _mode == "topple" and not _detached:
		_pose_upper(frame_pos, frame_basis)


## Der obere Block vor dem Lösen: starr, um die Bruchkante gedreht. frame_pos = Oberkante des Unterbaus (Mitte).
func _pose_upper(frame_pos: Vector3, frame_basis: Basis) -> void:
	var hinge_point := frame_pos + frame_basis * _hinge_local
	# Drehung: Oberseite nach _lean – Achse ist _lean_axis = lean × UP; positive Drehung um sie neigt die Spitze zur Seite -lean
	var rot := Basis(_lean_axis, -_theta)
	var y := 0.0
	for p in _pieces:
		if not p.upper:
			continue
		var he := p.size.y
		var local_center := _hinge_local * -1.0 + Vector3(0.0, y + he * 0.5, 0.0)   # Mitte des Pakets gegen den Gelenkpunkt
		p.pos = hinge_point + frame_basis * (rot * local_center)
		p.basis = frame_basis * rot
		_apply(p, p.pos, p.basis)
		y += he


func _apply(p: Piece, pos: Vector3, basis: Basis) -> void:
	if not is_instance_valid(p.pivot):
		return
	var scale := Vector3(p.bulge, 1.0 - p.crush, p.bulge)
	p.pivot.global_transform = Transform3D(basis * Basis.from_scale(scale), pos)


## Die Fassade verrußt beim Einsturz bis zum vollen Schaden (wie vorher _show_damage am Quader, der jetzt verborgen ist).
func _darken() -> void:
	var k := clampf(_t / 2.2, 0.0, 1.0)
	for p in _pieces:
		if is_instance_valid(p.mesh):
			p.mesh.set_instance_shader_parameter("damage", lerpf(_damage0, 1.0, k))


func _rumble_tick() -> void:
	var k := clampf(_t / maxf(_end_time, 0.1), 0.0, 1.0)
	var strength: float
	if _t < shake_time:
		strength = lerpf(Config.COLLAPSE_SHAKE_TREMBLE.x, Config.COLLAPSE_SHAKE_TREMBLE.y, _t / shake_time)
	else:
		strength = lerpf(Config.COLLAPSE_SHAKE_FALL.x, Config.COLLAPSE_SHAKE_FALL.y, minf(k * 1.2, 1.0))
		if k > 0.85:
			strength *= (1.0 - k) / 0.15
	_d._rumble(_b.base, strength * _gain, _rumble)


# ==============================================================================
#  ENDE
# ==============================================================================

func _end() -> void:
	if _finished_called:
		return
	_finished_called = true
	set_process(false)
	# NEIGEN: Der Schutthaufen liegt dort, wo der Stapel zusammengesackt ist – zur Fallseite versetzt, aber nie über die freie
	# Bahn hinaus und nie über den Rand eines noch stehenden Sockels.
	if _mode == "lean" and not _pieces.is_empty():
		var offset := 0.0
		for p in _pieces:
			offset += (p.pos - _origin).dot(_lean)
		offset /= float(_pieces.size())
		var standing_podium: bool = _b.podium != null and not _b.podium.collapsed
		var shift := 0.0 if standing_podium else clampf(offset * 0.6, 0.0, maxf(_runway_m * 0.5, 0.0))
		_b.rubble_shift = _lean * shift
	# Unterbau-Pakete (und beim Pancake alle) lösen sich auf; der obere Block bleibt als Schutt liegen
	for p in _pieces:
		if not is_instance_valid(p.pivot):
			continue
		if p.upper and _mode == "topple":
			_settle_slab(p)
		else:
			p.pivot.queue_free()
	finished.emit()
	if not persistent:
		queue_free()


## Ein liegen gebliebenes Paket: starr, ohne Lichter, ohne Spiel – nur noch Schutt.
func _settle_slab(p: Piece) -> void:
	if not p.landed:
		p.landed = true
		_lay_flat(p)
		_apply(p, p.pos, p.basis)
	_strip_lights(p.pivot)


func _strip_lights(node: Node) -> void:
	for child in node.get_children():
		if child is Light3D:
			child.queue_free()
		else:
			_strip_lights(child)
