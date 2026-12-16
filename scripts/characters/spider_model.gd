extends RefCounted
## spider_model.gd – Modell der MILIZ-SPINNE: gepanzerter Läufer mit acht langen Sichelbeinen, Vorbild ist die
## Spinne aus Syndicate Wars (Sprite-Blatt sheet.png). Hier stehen nur Bau und Pose, kein Spielzustand: Laufen,
## Zielen und Sterben macht spiders.gd, das die Maße unten über den Preload liest.
##
## AUFBAU (ein Mesh je bewegtem Teil, alle Kleinteile eingebacken – Draw Calls sind der Engpass, siehe
## figure_meshes.gd):
##   root  – Ursprung = Panzermitte, vorn = -Z. Die Fortbewegung schiebt und kippt NUR diesen Knoten.
##     Body – der Rumpf: Panzerplatten mit Sensorturm (ein Mesh), dunkles Fahrgestell mit Hüftnaben, Gesichtsmaske,
##            Klauen und Bauchgerippe (ein Mesh), glühende Rückenschlitze (ein Mesh), grünes und rotes Auge (je ein
##            Mesh), das rote Bauchlicht und die vier Laserkanzeln (Gehäuse + glühende Mündung).
##     Femur0..7 / Tibia0..7 – Oberschenkel und Sichel, DIREKTE Kinder von root. Das Mesh reicht vom Drehpunkt
##            entlang -Z bis -FEMUR_LEN bzw. -TIBIA_LEN; +Y ist der Rücken des Glieds, dorthin wölbt sich die
##            Sichel. Am Knie sitzt eine schwarze Gelenknabe (Kind der Tibia, Achse = lokales X = Kniescharnier).
## Zusammen 37 Draw Calls (5 Rumpf, 8 Laser, 24 Bein); Schatten werfen nur der Panzer und die Oberschenkel.
##
## WARUM SO:
##   - Die Panzerplatten liegen wie Schindeln: Jede endet mit einem gerundeten Wulst über der nächsten, kleineren.
##     Aus der 40-Grad-Kamera liest sich das als überlappende Panzerung statt als glattes Ei. Die Beine tragen
##     dieselbe Staffelung (sägezahnförmiger Radius), damit sie nicht wie Röhren aussehen.
##   - Schwarz sind nur Gelenke und Unterbau, wie im Original-Sprite. character() hält beides nachts lesbar.
##   - Der RÜCKEN ist die Schwachstelle (seit 2026-10-05): ein glühender Schlitzring um den Sensorturm, von oben gut zu
##     sehen. Unter dem Bauch hängt weiter ein rotes Licht – von oben ein Lichtfleck auf der Straße, wo sie steht.
##   - Eigener Mesh-Cache mit release() (combat._exit_tree) statt dem von figure_meshes, der nie geleert wird.
##   - Alle Teile setzen ihre Sichtweite selbst: level_of_detail.gd läuft vor dem ersten Spawn und kürzt sonst nichts,
##     ohne eigene Weite fielen sie aber in Godots Vorgabe 0 = unbegrenzt, und das soll der Riese nicht kosten.

const FM = preload("res://scripts/characters/figure_meshes.gd")

# --- Maße (spiders.gd und der Editor lesen sie über den Preload) ---
## GRÖSSE (Nutzer 2026-10-05: „die Spinne etwas kleiner“): Alle Meshes werden in MESH-Maßen gebaut (die Zahlen in den
## Querschnitten unten) und in _mesh um SCALE geschrumpft; Anbaupunkte (Hüften, Kanzeln, Bauchlicht, Mündung) wachsen
## über _s mit. Nach außen gelten nur die skalierten Welt-Maße – spiders.gd rechnet in Metern der Welt.
const SCALE := 0.8
## BEINLÄNGE (Nutzer 2026-10-05: „die Beine sind immer noch viel zu lang“): erst 11 + 14, dann 11 + 17, dann 6 + 8,5.
## Nutzer 2026-10-06: „die Spinne soll doch etwas längere Beine haben, das muss gut aussehen, wenn sie die Wand runter
## klettert“ – da 7,5 + 11 (Welt 6,0 + 8,8 = 14,8 m). Nutzer 06.10. abends: „mach die Beine kürzer“ – jetzt 6,5 + 9,5
## (Welt 5,2 + 7,6 = 12,8 m), zwischen den 11,6 und den 14,8 m. Der Rumpf bleibt gleich groß: Die Knie stehen ~3,4 m
## über dem Rücken (Spinnen-Silhouette), an der Fassade reichen die Beine ~6,5 m über und unter den Rumpf.
const FEMUR_MESH := 6.5                    # Oberschenkel im Mesh-Maß
const TIBIA_MESH := 9.5                    # Sichel im Mesh-Maß
const BODY_MESH := Vector3(2.4, 1.1, 3.2)  # Panzer-Ellipsoid im Mesh-Maß
const FEMUR_LEN := FEMUR_MESH * SCALE      # Oberschenkel: Hüfte -> Knie (Welt, 5,2 m)
const TIBIA_LEN := TIBIA_MESH * SCALE      # Sichel: Knie -> Spitze (Welt, 7,6 m)
const LEG_REACH := FEMUR_LEN + TIBIA_LEN   # größter Abstand Hüfte -> Fuß (Welt, 12,8 m)
const BODY_HALF := BODY_MESH * SCALE       # Halbachsen des Panzer-Ellipsoids (Welt; x Breite, y Höhe, z Länge)
const VIEW_RANGE := 260.0                  # Sichtweite aller Teile
const VIEW_MARGIN := 10.0

## Fußkreis der Ruhestellung, waagrecht ab Rumpfmitte (Welt 7,8 m = spiders.FOOT_RING): Hüfte–Fuß ist wie bei den
## 14,8-m-Beinen rund die halbe Beinlänge (6,0–6,5 m) – die Sichel steht ~25° schräg nach außen, die Knie ~4,3 m über
## der Hüfte, kein Tisch aus senkrechten Stelzen (Python-Nachbau 06.10.).
const REST_RADIUS := 9.75 * SCALE
const REST_DROP := 3.25 * SCALE     # Fußtiefe der Grundstellung direkt nach build() (Welt 2,6 m = Rumpfhöhe auf der Straße)
const POLE_OUT := 0.6         # Kniestange der Ruhestellung: Rumpf-Oben × 1 + nach außen × 0,6
const FEMUR_BULGE := 0.22     # Wölbung des Oberschenkels nach +Y (m) – wächst mit der Länge (0,25 bei 7,5, 0,2 bei 6 m)
const TIBIA_BULGE := 0.6      # Wölbung der Sichel nach +Y (m), Scheitel bei 58 % der Länge (0,7 bei 11, 0,55 bei 8,5 m)

## Ruhe-Gierwinkel der Beine (rad, 0 = vorn -Z, positiv nach +X; Ruherichtung = (sin, 0, -cos)).
## i = 0..3 links (-X) von vorn nach hinten, 4..7 rechts, gespiegelt.
const LEG_ANGLES := [-0.55, -1.25, -1.95, -2.55, 0.55, 1.25, 1.95, 2.55]
const HIP_Z := [-2.05, -0.72, 0.62, 1.95]  # Hüften entlang des Panzerrands, vorn -> hinten
const HIP_Y := -0.2                        # knapp unter dem Äquator
const HIP_INSET := 0.92                    # Anteil des Randellipsen-Radius (die Nabe ragt seitlich heraus)

## Laserkanzeln: vorn links, vorn rechts, hinten links, hinten rechts. Sie hängen unter dem Panzerrand, damit sie
## steil in die Straße hinunter zielen können, ohne durch den eigenen Panzer zu schießen.
const POD_MOUNTS := [Vector3(-1.15, -0.78, -2.7), Vector3(1.15, -0.78, -2.7), Vector3(-1.2, -0.78, 2.6),
	Vector3(1.2, -0.78, 2.6)]
const POD_MUZZLE := 1.46      # Mündung vor dem Kanzel-Drehpunkt (-Z)

const TURRET_Z := -0.15                  # Sensorturm auf dem Brustpanzer
const VENT_RING := Vector2(1.0, 1.42)    # Bauchschlitze: Ellipse (x, z) um die Bauchmitte
const BELLY_Y := -0.985                  # Unterkante des Fahrgestells (Bauchebene)
const TOP_VENT_RING := Vector2(1.08, 0.95) # glühende Rückenschlitze (Schwachstelle): Ellipse (x, z) um den Sensorturm
const TOP_VENT_Y := 1.14                 # ... knapp über der Kuppel des Brustpanzers

# Farben (sRGB aus dem Original-GIF; character() hellt auf und gibt Eigenleuchten dazu)
const PLATE_COLOR := Color(0.31, 0.30, 0.30)
const JOINT_COLOR := Color(0.07, 0.07, 0.07)
const EYE_GREEN := Color(0.15, 1.0, 0.35)
const EYE_RED := Color(1.0, 0.1, 0.06)
const VENT_COLOR := Color(1.0, 0.28, 0.06)
const BELLY_LIGHT_COLOR := Color(1.0, 0.3, 0.1)

## Loft-Achse drehen: FM.sheet loftet entlang +Y. Diese Drehung (+90° um X) legt Loft-Y auf +Z und die
## Loft-Vorderseite (-Z, Bogenwinkel 0) nach oben (+Y). Exakte Spalten statt sin/cos, also keine Rundungsreste.
const Z_LOFT := Transform3D(Basis(Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(0, -1, 0)), Vector3.ZERO)
## Loft-Y auf +X (Naben, deren Achse das Kniescharnier ist).
const X_LOFT := Transform3D(Basis(Vector3(0, -1, 0), Vector3(1, 0, 0), Vector3(0, 0, 1)), Vector3.ZERO)

static var _cache := {}


## Statische Meshes freigeben (combat._exit_tree), sonst meldet Godot beim Beenden Lecks.
static func release() -> void:
	_cache.clear()


# ==============================================================================
#  BAU
# ==============================================================================

## Baut eine Spinne. mats = MaterialLibrary (die gelieferten Materialien werden nie verändert).
## root_node: optional ein fertiger Knoten (z. B. mit spider_body.gd), der zum root wird; sonst ein neuer Node3D.
## Rückgabe siehe Vertrag im Kopf von spiders.gd: root, body, legs, pods, eyes, belly, belly_light, meshes
## (dazu knee_hubs, carapace, chassis). Die Beine stehen danach in der Ruhestellung (REST_DROP).
static func build(mats, root_node: Node3D = null) -> Dictionary:
	var plate_mat: Material = mats.character(PLATE_COLOR, 0.45, 0.6)
	var joint_mat: Material = mats.character(JOINT_COLOR, 0.5, 0.6)
	var green_mat: Material = mats.emissive(EYE_GREEN, 3.5)
	var red_mat: Material = mats.emissive(EYE_RED, 3.0)
	var vent_mat: Material = mats.emissive(VENT_COLOR, 2.2)

	var root: Node3D = root_node
	if root == null:
		root = Node3D.new()
		root.name = "Spider"
	var meshes: Array[MeshInstance3D] = []

	# RUMPF: alles, was sich gegenüber dem Panzer nicht bewegt, hängt an body (spiders.gd darf ihn wippen lassen)
	var body := Node3D.new()
	body.name = "Body"
	root.add_child(body)
	var carapace := _part(body, _carapace_mesh(), plate_mat, true, meshes, "Carapace")
	var chassis := _part(body, _chassis_mesh(), joint_mat, false, meshes, "Chassis")
	var belly := _part(body, _belly_mesh(), vent_mat, false, meshes, "Belly")
	var eyes: Array[MeshInstance3D] = [_part(body, _eye_mesh(true), green_mat, false, meshes, "EyeGreen"),
		_part(body, _eye_mesh(false), red_mat, false, meshes, "EyeRed")]

	# Bauchlicht: hängt UNTER dem Bauch und wirft einen roten Fleck auf den Asphalt, wo sie steht. Seit der Rumpf
	# geduckt geht (Bauch ~1,7 m über der Straße, Nutzer 05.10.) reichen 8 m – 16 m waren für 12 m Kampfhöhe und färbten
	# jetzt die halbe Straße rot. Flacher Abfall (Dämpfung 0,8). Kein Schatten; Nebelenergie mäßig.
	var light := OmniLight3D.new()
	light.name = "BellyLight"
	light.light_color = BELLY_LIGHT_COLOR
	light.light_energy = 1.2
	light.omni_range = 8.0
	light.omni_attenuation = 0.8
	light.shadow_enabled = false
	light.light_volumetric_fog_energy = 1.0
	light.distance_fade_enabled = true
	light.distance_fade_begin = VIEW_RANGE - 80.0
	light.distance_fade_length = 40.0
	light.position = _s(Vector3(0.0, BELLY_Y - 0.7, 0.0))
	body.add_child(light)

	# LASERKANZELN: Drehpunkt = Kardanmitte am Rumpf, -Z = Lauf. Ruhelage leicht nach außen und unten
	# (vordere Kanzeln nach vorn, hintere nach hinten) – spiders.gd richtet sie mit look_at aus.
	var pods := []
	var pod_mesh := _pod_mesh()
	var tip_mesh := _pod_tip_mesh()
	for k in POD_MOUNTS.size():
		var mount: Vector3 = _s(POD_MOUNTS[k])
		var pivot := _part(body, pod_mesh, plate_mat, false, meshes, "Pod%d" % k)
		pivot.position = mount
		var ahead := -1.0 if mount.z < 0.0 else 1.0
		pivot.basis = _frame(Vector3(signf(mount.x) * 0.35, -0.3, ahead), Vector3.UP)
		_part(pivot, tip_mesh, red_mat, false, meshes, "Tip")
		var muzzle := Node3D.new()
		muzzle.name = "Muzzle"
		muzzle.position = _s(Vector3(0.0, 0.0, -POD_MUZZLE))
		pivot.add_child(muzzle)
		pods.append({"mount": mount, "pivot": pivot, "muzzle": muzzle})

	# BEINE: Femur- und Tibia-Mesh je EINMAL gebaut und von allen acht geteilt
	var legs := []
	var knee_hubs: Array[MeshInstance3D] = []
	var femur_mesh := _femur_mesh()
	var tibia_mesh := _tibia_mesh()
	var hub_mesh := _knee_hub_mesh()
	for i in 8:
		var femur := _part(root, femur_mesh, plate_mat, true, meshes, "Femur%d" % i)
		var tibia := _part(root, tibia_mesh, plate_mat, false, meshes, "Tibia%d" % i)
		var hub := _part(tibia, hub_mesh, joint_mat, false, meshes, "KneeHub")
		knee_hubs.append(hub)
		legs.append({"hip": _hip(i), "angle": float(LEG_ANGLES[i]), "side": -1 if i < 4 else 1,
			"femur": femur, "tibia": tibia, "hub": hub})

	var model := {"root": root, "body": body, "legs": legs, "pods": pods, "eyes": eyes, "belly": belly,
		"belly_light": light, "meshes": meshes, "knee_hubs": knee_hubs, "carapace": carapace, "chassis": chassis}
	rest_pose(model, REST_DROP)
	return model


static func _part(parent: Node3D, mesh: Mesh, mat: Material, shadow: bool, meshes: Array[MeshInstance3D],
		part_name: String) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.name = part_name
	part.mesh = mesh
	part.material_override = mat
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Bewegte Teile gehören nicht in die globale Beleuchtung (SDFGI würde jede Bewegung nachrechnen)
	part.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	part.visibility_range_end = VIEW_RANGE
	part.visibility_range_end_margin = VIEW_MARGIN
	parent.add_child(part)
	meshes.append(part)
	return part


## Hüftgelenk von Bein i (root-lokal, Welt-Maß): auf der Randellipse des Panzers, leicht nach innen gesetzt.
static func _hip(i: int) -> Vector3:
	var side := -1.0 if i < 4 else 1.0
	var z: float = HIP_Z[i % 4]
	var across := sqrt(maxf(1.0 - (z / BODY_MESH.z) * (z / BODY_MESH.z), 0.0))
	return _s(Vector3(side * HIP_INSET * BODY_MESH.x * across, HIP_Y, z))


## Anbaupunkt aus Mesh-Maß in Welt-Maß (SCALE).
static func _s(v: Vector3) -> Vector3:
	return v * SCALE


## Waagrechte Ruherichtung von Bein i (root-lokal).
static func _rest_dir(i: int) -> Vector3:
	var angle: float = LEG_ANGLES[i]
	return Vector3(sin(angle), 0.0, -cos(angle))


# ==============================================================================
#  POSE
# ==============================================================================

## Glied ausrichten: Ursprung = from, -Z zeigt von from nach to, +Y so nah an up_hint wie möglich (welt).
## Die Weltgröße des Elternknotens bleibt erhalten (skalierte Vorschau-Spinnen bleiben stimmig).
static func pose_segment(pivot: Node3D, from: Vector3, to: Vector3, up_hint: Vector3) -> void:
	var dir := to - from
	if dir.length_squared() < 1e-10:
		var keep := pivot.global_transform
		keep.origin = from
		pivot.global_transform = keep
		return
	var scale := 1.0
	var parent := pivot.get_parent_node_3d()
	if parent != null:
		var sc := parent.global_transform.basis.get_scale()
		scale = (absf(sc.x) + absf(sc.y) + absf(sc.z)) / 3.0
	pivot.global_transform = Transform3D(_frame(dir, up_hint).scaled(Vector3.ONE * scale), from)


## Zwei-Glied-IK (FEMUR_LEN, TIBIA_LEN): Knie für Hüfte und Fuß (welt). pole ist eine RICHTUNG (kein Punkt):
## Das Knie liegt in der Ebene aus Hüft-Fuß-Achse und pole, auf der Seite von pole. Der Abstand Hüfte-Fuß wird
## auf [|a-b| + 0,05, a+b - 0,05] geklemmt; beide Gliedlängen bleiben exakt erhalten.
static func knee(hip: Vector3, foot: Vector3, pole: Vector3) -> Vector3:
	return _solve(hip, foot, pole, FEMUR_LEN, TIBIA_LEN)[0]


## Bein i auf den Fuß (welt) stellen: Hüfte aus root, Knie per IK, Oberschenkel Hüfte -> Knie (Rücken zur
## Kniestange), Sichel Knie -> Fuß (Rücken nach außen, weg von der Hüfte: die Sichel wölbt sich nach außen/oben).
## Liegt der Fuß außer Reichweite, zeigt die gestreckte Sichel auf ihn; ihre Spitze endet am erreichbaren Punkt.
static func pose_leg(model: Dictionary, i: int, foot: Vector3, pole: Vector3) -> void:
	var root: Node3D = model["root"]
	var leg: Dictionary = model["legs"][i]
	var xform := root.global_transform
	var sc := xform.basis.get_scale()
	var scale := (absf(sc.x) + absf(sc.y) + absf(sc.z)) / 3.0
	var hip: Vector3 = xform * (leg["hip"] as Vector3)
	var solved := _solve(hip, foot, pole, FEMUR_LEN * scale, TIBIA_LEN * scale)
	var knee_at: Vector3 = solved[0]
	var reach: Vector3 = solved[1]
	pose_segment(leg["femur"], hip, knee_at, pole)
	pose_segment(leg["tibia"], knee_at, reach, _tibia_up(hip, knee_at, reach, pole))


## Feste Ruhestellung (Editor-Marker, Vorschau): jeder Fuß REST_RADIUS waagrecht vor der Rumpfmitte in seiner
## Ruherichtung und drop Meter darunter, Kniestange = oben + nach außen. Rechnet im root-Raum, root muss dafür
## noch nicht im Baum hängen (ein schon eingehängter root darf beliebig stehen – die Pose kippt mit ihm).
static func rest_pose(model: Dictionary, drop: float) -> void:
	var legs: Array = model["legs"]
	for i in legs.size():
		var leg: Dictionary = legs[i]
		var angle: float = leg["angle"]
		var hip: Vector3 = leg["hip"]
		var foot := Vector3(sin(angle) * REST_RADIUS, -drop, -cos(angle) * REST_RADIUS)
		var outward := Vector3(hip.x, 0.0, hip.z).normalized()
		var pole := Vector3.UP + outward * POLE_OUT
		var solved := _solve(hip, foot, pole, FEMUR_LEN, TIBIA_LEN)
		var knee_at: Vector3 = solved[0]
		var reach: Vector3 = solved[1]
		(leg["femur"] as Node3D).transform = Transform3D(_frame(knee_at - hip, pole), hip)
		(leg["tibia"] as Node3D).transform = Transform3D(_frame(reach - knee_at, _tibia_up(hip, knee_at, reach, pole)),
			knee_at)


## IK-Kern: [Knie, erreichbarer Fuß]. Der Fuß rückt auf der Hüft-Fuß-Achse in den erreichbaren Bereich;
## Kosinussatz: Fußpunkt des Knies auf der Achse bei along = (a² - b² + d²) / 2d, Abstand height daneben.
## Dann gilt |Knie - Hüfte| = a und |Fuß - Knie| = b exakt.
static func _solve(hip: Vector3, foot: Vector3, pole: Vector3, a: float, b: float) -> Array:
	var to_foot := foot - hip
	var dist := to_foot.length()
	var axis: Vector3 = to_foot / dist if dist > 1e-5 else Vector3.DOWN
	var d := clampf(dist, absf(a - b) + 0.05, a + b - 0.05)
	var along := (a * a - b * b + d * d) / (2.0 * d)
	var height := sqrt(maxf(a * a - along * along, 0.0))
	var hint := pole.normalized()
	var bend := hint - axis * hint.dot(axis)
	if bend.length_squared() < 1e-8:
		# Stange genau auf der Achse: irgendeine Senkrechte, bevorzugt nach oben
		var alt := Vector3.UP if absf(axis.y) < 0.9 else Vector3.FORWARD
		bend = alt - axis * alt.dot(axis)
	bend = bend.normalized()
	return [hip + axis * along + bend * height, hip + axis * d]


## Rücken der Sichel: senkrecht zur Sichel, weg von der Hüfte (= der Teil des Oberschenkels, der quer zur Sichel
## steht). Damit liegen Ober- und Unterglied in derselben Ebene, beide Scharnierachsen (lokales X) fallen zusammen,
## und die Wölbung zeigt immer nach außen. Fast gestreckt bleibt sie bei der Kniestange.
static func _tibia_up(hip: Vector3, knee_at: Vector3, foot: Vector3, pole: Vector3) -> Vector3:
	var along := foot - knee_at
	if along.length_squared() < 1e-10:
		return pole
	var d := along.normalized()
	var thigh := knee_at - hip
	var up := thigh - d * thigh.dot(d)
	if up.length_squared() < 1e-4 * maxf(thigh.length_squared(), 1e-6):
		return pole
	return up


## Orthonormale Basis: -Z entlang dir, +Y so nah an up_hint wie möglich (X = Y × Z, rechtshändig).
static func _frame(dir: Vector3, up_hint: Vector3) -> Basis:
	var back := -dir.normalized()
	if back.length_squared() < 0.5:
		back = Vector3.BACK
	var hint := up_hint.normalized()
	var up := hint - back * hint.dot(back)
	if up.length_squared() < 1e-6:
		var alt := Vector3.UP if absf(back.y) < 0.9 else Vector3.FORWARD
		up = alt - back * alt.dot(back)
	up = up.normalized()
	return Basis(up.cross(back), up, back)


# ==============================================================================
#  MESHES
# ==============================================================================

## Mehrere Flächen (FM.sheet / FM.transformed) zu EINEM Mesh mit einer Fläche (material_override fürs Wrack)
## und Detailstufen, im eigenen Cache (release()).
static func _mesh(key: String, sheets: Array) -> ArrayMesh:
	if _cache.has(key):
		return _cache[key]
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	for part: Dictionary in sheets:
		var offset := vertices.size()
		vertices.append_array(part["v"])
		normals.append_array(part["n"])
		var part_indices: PackedInt32Array = part["i"]
		if offset == 0:
			indices.append_array(part_indices)
		else:
			for index in part_indices:
				indices.append(index + offset)
	# Mesh-Maß -> Welt-Maß (SCALE, gleichmäßig: die Normalen bleiben gültig)
	for k in vertices.size():
		vertices[k] = vertices[k] * SCALE
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var importer := ImporterMesh.new()
	importer.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays)
	importer.generate_lods(25.0, 60.0, [])
	var mesh := importer.get_mesh()
	_cache[key] = mesh
	return mesh


## Loft entlang der Z-Achse: Querschnitte [z, halbe Breite (X), halbe Höhe (Y), Mitte Y, Eckigkeit] (die letzten
## beiden dürfen fehlen). Bogenwinkel 0 = oben. Ergibt eine geschlossene Form wie FM.sheet, nur liegend.
static func _zloft(rings: Array) -> Dictionary:
	var loft := []
	for ring: Array in rings:
		var entry := [ring[0], ring[1], ring[2], -float(ring[3]) if ring.size() > 3 else 0.0]
		if ring.size() > 4:
			entry.append(ring[4])
		loft.append(entry)
	return FM.transformed(FM.sheet(loft), Z_LOFT)


## Fläche mit lokalem -Z entlang dir und +Y möglichst nach up an die Stelle at legen (scale vorher, lokal).
static func _placed(part: Dictionary, at: Vector3, dir: Vector3, up: Vector3, scale := Vector3.ONE) -> Dictionary:
	return FM.transformed(part, Transform3D(_frame(dir, up) * Basis.from_scale(scale), at))


## Querschnitt eines Glieds bei Abstand s (entlang -Z): Radius r, Breite r·wide, Tiefe r·deep, Wölbung lift.
static func _limb_ring(s: float, r: float, wide: float, deep: float, lift: float, sq: float) -> Array:
	if r <= 0.0025:
		return [-s, 0.002, 0.002, lift]
	return [-s, r * wide, r * deep, lift, sq]


## Gestaffelte Panzerringe zwischen den Schnitten: Jede Platte beginnt eingezogen unter dem Wulst der vorigen
## (0,86) und weitet sich zum Ende hin (1,08) – die Ränder fangen Licht und Umrisslinie.
static func _plate_stations(stations: Array, cuts: Array) -> void:
	for k in cuts.size() - 1:
		var a: float = cuts[k]
		var b: float = cuts[k + 1]
		stations.append([a + 0.05, 0.86])
		stations.append([a + 0.4, 0.97])
		stations.append([lerpf(a, b, 0.55), 1.01])
		stations.append([b - 0.16, 1.06])
		stations.append([b - 0.04, 1.08])


static func _femur_radius(s: float) -> float:
	return lerpf(0.45, 0.3, clampf(s / FEMUR_MESH, 0.0, 1.0))


static func _femur_bend(s: float) -> float:
	return FEMUR_BULGE * sin(PI * clampf(s / FEMUR_MESH, 0.0, 1.0))


## Sichel: bis zur Mitte kräftig, im letzten Drittel zur scharfen Spitze.
static func _tibia_radius(s: float) -> float:
	var t := clampf(s / TIBIA_MESH, 0.0, 1.0)
	return 0.36 * pow(maxf(1.0 - pow(t, 2.2), 0.0), 0.6)


## Sichelbogen t^1,4·(1 - t): Scheitel hinter der Mitte, die Spitze hakt zur Sehne zurück (wie eine Sense).
## Beide Enden liegen exakt auf der Sehne – Knie und Fußpunkt der IK stimmen.
static func _tibia_bend(s: float) -> float:
	const PEAK := 1.4 / 2.4
	var t := clampf(s / TIBIA_MESH, 0.0, 1.0)
	return TIBIA_BULGE * pow(t, 1.4) * (1.0 - t) / (pow(PEAK, 1.4) * (1.0 - PEAK))


## PANZER: Kopfplatte, Brustpanzer, drei Hinterleibs-Schindeln, Rückenkämme und Sensorturm (ein Mesh).
static func _carapace_mesh() -> ArrayMesh:
	const KEY := "spider_carapace"
	if _cache.has(KEY):
		return _cache[KEY]
	var parts := []
	# Kopfplatte: flache Kuppel, vorn eine gerundete Stirn über der Gesichtsmaske, hinten unter den Brustpanzer
	# geschoben (dessen Vorderwulst liegt darauf)
	parts.append(_zloft([[-3.32, 0.002, 0.002, 0.1], [-3.28, 0.5, 0.2, 0.12, 2.4], [-3.17, 0.9, 0.37, 0.15, 2.5],
		[-2.95, 1.22, 0.52, 0.19, 2.6], [-2.55, 1.46, 0.62, 0.22, 2.6], [-2.1, 1.58, 0.66, 0.24, 2.6],
		[-1.75, 1.58, 0.65, 0.24, 2.6], [-1.6, 1.3, 0.52, 0.24, 2.4], [-1.52, 0.002, 0.002, 0.24]]))
	# Brustpanzer: die höchste, breiteste Platte, Wülste vorn und hinten
	parts.append(_zloft([[-2.02, 0.002, 0.002, 0.42], [-1.97, 1.2, 0.5, 0.42, 2.5], [-1.82, 1.9, 0.7, 0.39, 2.6],
		[-1.4, 2.2, 0.79, 0.36, 2.6], [-0.5, 2.3, 0.8, 0.36, 2.6], [0.4, 2.22, 0.78, 0.35, 2.6],
		[0.82, 1.98, 0.7, 0.36, 2.6], [0.98, 1.4, 0.52, 0.38, 2.5], [1.03, 0.002, 0.002, 0.4]]))
	# Hinterleib: drei Schindeln, jede tiefer und schmaler, Vorderkante unter dem Wulst der vorigen
	parts.append(_zloft([[0.62, 0.002, 0.002, 0.3], [0.68, 1.3, 0.45, 0.3, 2.5], [0.86, 1.9, 0.64, 0.3, 2.6],
		[1.35, 2.02, 0.68, 0.29, 2.6], [1.85, 1.88, 0.63, 0.28, 2.6], [2.02, 1.35, 0.46, 0.28, 2.5],
		[2.08, 0.002, 0.002, 0.28]]))
	parts.append(_zloft([[1.82, 0.002, 0.002, 0.22], [1.87, 1.05, 0.36, 0.22, 2.5], [2.02, 1.55, 0.52, 0.22, 2.6],
		[2.4, 1.62, 0.55, 0.21, 2.6], [2.75, 1.42, 0.48, 0.2, 2.6], [2.9, 0.98, 0.33, 0.2, 2.5],
		[2.95, 0.002, 0.002, 0.2]]))
	parts.append(_zloft([[2.72, 0.002, 0.002, 0.14], [2.77, 0.75, 0.26, 0.14, 2.4], [2.92, 1.05, 0.38, 0.14, 2.5],
		[3.15, 0.95, 0.36, 0.12, 2.4], [3.3, 0.62, 0.24, 0.1, 2.2], [3.38, 0.002, 0.002, 0.08]]))
	# Rückenkämme: eine unterbrochene Mittelrippe, von oben die Längsachse (wohin die Spinne schaut)
	parts.append(_zloft([[-1.78, 0.002, 0.002, 1.0], [-1.68, 0.2, 0.1, 1.05, 3.0], [-1.3, 0.3, 0.15, 1.12, 3.2],
		[-0.85, 0.32, 0.16, 1.13, 3.2], [-0.6, 0.3, 0.14, 1.12, 3.0], [-0.5, 0.002, 0.002, 1.1]]))
	parts.append(_zloft([[0.9, 0.002, 0.002, 0.86], [1.0, 0.18, 0.08, 0.9, 3.0], [1.3, 0.26, 0.12, 0.93, 3.2],
		[1.75, 0.24, 0.11, 0.9, 3.0], [1.95, 0.002, 0.002, 0.86]]))
	parts.append(_zloft([[2.08, 0.002, 0.002, 0.68], [2.16, 0.15, 0.07, 0.71, 3.0], [2.45, 0.21, 0.1, 0.73, 3.2],
		[2.78, 0.18, 0.08, 0.7, 3.0], [2.88, 0.002, 0.002, 0.67]]))
	# Sensorturm (~1,1 m über dem Panzer): Flansch, schlanker Hals, flacher Sensorkopf mit Kuppel; das grüne
	# Sichtband davor steckt im Augen-Mesh (gleiches Material, kein zusätzlicher Draw Call)
	var turret := FM.sheet([[1.02, 0.74, 0.82, 0.0, 2.4], [1.18, 0.72, 0.8, 0.0, 2.4], [1.24, 0.56, 0.63, 0.0, 2.3],
		[1.3, 0.36, 0.4, 0.0, 2.0], [1.58, 0.3, 0.33], [1.7, 0.34, 0.37], [1.77, 0.5, 0.58, -0.04, 2.6],
		[1.94, 0.56, 0.66, -0.06, 2.8], [2.1, 0.55, 0.64, -0.06, 2.8], [2.19, 0.42, 0.5, -0.05, 2.5],
		[2.25, 0.2, 0.25, -0.04, 2.2], [2.27, 0.002, 0.002, -0.04]], 0.0, 360.0, false, true)
	parts.append(FM.transformed(turret, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, TURRET_Z))))
	# Seitliche Sensorkapseln am Turmkopf
	var ear := _zloft([[-0.28, 0.002, 0.002, 0.0], [-0.24, 0.07, 0.08, 0.0, 2.4], [0.12, 0.09, 0.1, 0.0, 2.6],
		[0.2, 0.002, 0.002, 0.0]])
	for side: float in [-1.0, 1.0]:
		parts.append(FM.transformed(ear, Transform3D(Basis.IDENTITY, Vector3(side * 0.6, 1.98, TURRET_Z - 0.05))))
	return _mesh(KEY, parts)


## FAHRGESTELL (dunkel): Rumpfkern, acht Hüftnaben, Gesichtsmaske, zwei Klauen, Heckstutzen, Bauchgerippe um die
## glühenden Schlitze und die Lagerstutzen der Laserkanzeln (ein Mesh).
static func _chassis_mesh() -> ArrayMesh:
	const KEY := "spider_chassis"
	if _cache.has(KEY):
		return _cache[KEY]
	var parts := []
	# Rumpfkern, unten fast flach (die Bauchebene), füllt den Panzer von innen – Fugen zwischen den Platten sind
	# dadurch schwarz statt durchsichtig
	parts.append(FM.sheet([[BELLY_Y - 0.015, 0.002, 0.002, 0.1], [BELLY_Y, 0.9, 1.3, 0.1, 2.2],
		[-0.95, 1.5, 2.2, 0.1, 2.4], [-0.72, 1.95, 2.75, 0.1, 2.5], [-0.3, 2.12, 2.95, 0.05, 2.5],
		[0.15, 2.0, 2.85, 0.05, 2.4], [0.55, 1.55, 2.3, 0.05, 2.2], [0.75, 0.7, 1.2, 0.05, 2.0],
		[0.8, 0.002, 0.002, 0.05]]))
	# Hüftnaben: gedrungene Trommeln mit Kragen, Achse in der Ruherichtung des Beins
	var hub := _zloft([[-0.5, 0.002, 0.002, 0.0], [-0.47, 0.3, 0.3, 0.0, 2.2], [-0.42, 0.48, 0.48, 0.0, 2.4],
		[-0.34, 0.6, 0.6, 0.0, 2.6], [-0.29, 0.7, 0.7, 0.0, 2.6], [-0.2, 0.7, 0.7, 0.0, 2.6],
		[-0.15, 0.62, 0.62, 0.0, 2.6], [0.2, 0.64, 0.64, 0.0, 2.4], [0.45, 0.48, 0.48, 0.0, 2.2],
		[0.55, 0.002, 0.002, 0.0]])
	for i in 8:
		parts.append(_placed(hub, _hip(i), _rest_dir(i), Vector3.UP))
	# Gesichtsmaske unter der Stirn: dunkler Grund für die beiden Augen
	var mask := FM.sheet([[-0.72, 0.002, 0.002], [-0.68, 0.4, 0.22, 0.0, 2.6], [-0.58, 0.78, 0.34, 0.0, 2.8],
		[-0.38, 0.95, 0.4, 0.0, 2.8], [-0.14, 0.92, 0.38, 0.0, 2.8], [0.04, 0.72, 0.3, 0.0, 2.6],
		[0.1, 0.002, 0.002]])
	parts.append(FM.transformed(mask, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, -2.92))))
	# Klauen unter dem Gesicht, nach vorn unten, die Spitzen haken nach hinten
	var fang := _zloft([[-0.95, 0.002, 0.002, -0.06], [-0.86, 0.05, 0.06, -0.05, 2.2], [-0.55, 0.1, 0.12, -0.01, 2.4],
		[-0.2, 0.14, 0.16, 0.01, 2.4], [0.0, 0.15, 0.17, 0.0, 2.4], [0.08, 0.002, 0.002, 0.0]])
	for side: float in [-1.0, 1.0]:
		parts.append(_placed(fang, Vector3(side * 0.42, -0.55, -3.0), Vector3(side * 0.1, -0.78, -0.62),
			Vector3.FORWARD))
	# Heckstutzen unter der letzten Schindel
	parts.append(_zloft([[2.85, 0.002, 0.002, -0.25], [2.9, 0.36, 0.28, -0.25, 2.4], [3.25, 0.42, 0.3, -0.25, 2.4],
		[3.45, 0.3, 0.22, -0.22, 2.2], [3.52, 0.002, 0.002, -0.2]]))
	# Bauchgerippe: Kragen um den Kern, Außenring um die Schlitze, acht Stege zwischen den Schlitzen
	parts.append(FM.sheet([[-1.045, 0.56, 0.72, 0.0, 2.2], [-1.01, 0.64, 0.82, 0.0, 2.2], [-0.94, 0.64, 0.82, 0.0, 2.2]]))
	parts.append(FM.sheet([[-1.02, 1.4, 1.95, 0.0, 2.4], [-0.99, 1.48, 2.06, 0.0, 2.4], [-0.93, 1.48, 2.06, 0.0, 2.4]]))
	var rib := _zloft([[-0.42, 0.002, 0.002, 0.0], [-0.38, 0.05, 0.07, 0.0, 2.6], [0.38, 0.05, 0.07, 0.0, 2.6],
		[0.42, 0.002, 0.002, 0.0]])
	for k in 8:
		var a := TAU * float(k) / 8.0
		var radial := Vector3(cos(a) * VENT_RING.x, 0.0, sin(a) * VENT_RING.y)
		parts.append(_placed(rib, Vector3(radial.x, BELLY_Y, radial.z), radial, Vector3.UP))
	# Lagerstutzen der Laserkanzeln: vom Rumpf hinaus zum Kardan
	var collar := _zloft([[-0.25, 0.002, 0.002, 0.0], [-0.21, 0.2, 0.2, 0.0, 2.2], [0.0, 0.24, 0.24, 0.0, 2.4],
		[0.6, 0.26, 0.26, 0.0, 2.4], [0.72, 0.002, 0.002, 0.0]])
	for mount: Vector3 in POD_MOUNTS:
		parts.append(_placed(collar, mount, Vector3(mount.x, 0.0, mount.z * 0.35), Vector3.UP))
	return _mesh(KEY, parts)


## RÜCKEN (glühend) – die Schwachstelle (Nutzer 2026-10-05: „der Schwachpunkt ist, wenn man sie von OBEN erwischt,
## nicht am Bauch“): acht Kühlschlitze im Ring um den Fuß des Sensorturms, wo der Brustpanzer aufklafft. Aus der
## Draufsicht der Spielkamera sieht man so sofort, wo man treffen muss. Der Schlüssel heißt im Vertrag weiter "belly".
## Die Schlitze liegen knapp über der Panzerkuppel (dort ~1,13–1,16 m hoch, flach genug für gerade Schlitze).
static func _belly_mesh() -> ArrayMesh:
	const KEY := "spider_vents_top"
	if _cache.has(KEY):
		return _cache[KEY]
	var parts := []
	var vent := _zloft([[-0.3, 0.002, 0.002, 0.0], [-0.26, 0.085, 0.05, 0.0, 3.0], [0.26, 0.095, 0.055, 0.0, 3.0],
		[0.3, 0.002, 0.002, 0.0]])
	for k in 8:
		var a := TAU * (float(k) + 0.5) / 8.0
		var radial := Vector3(cos(a) * TOP_VENT_RING.x, 0.0, sin(a) * TOP_VENT_RING.y)
		parts.append(_placed(vent, Vector3(radial.x, TOP_VENT_Y, TURRET_Z + radial.z), radial, Vector3.UP))
	return _mesh(KEY, parts)


## AUGEN: grün = kleine runde Linse rechts im Gesicht (+X) plus Sichtband am Sensorturm; rot = größere, eckigere
## Linse links daneben (so stehen sie im Original-Sprite von vorn gesehen).
static func _eye_mesh(green: bool) -> ArrayMesh:
	var key := "spider_eye_green" if green else "spider_eye_red"
	if _cache.has(key):
		return _cache[key]
	var parts := []
	if green:
		var lens := _zloft([[-0.18, 0.002, 0.002, 0.0], [-0.17, 0.06, 0.06, 0.0], [-0.14, 0.11, 0.11, 0.0],
			[-0.08, 0.13, 0.13, 0.0], [0.0, 0.12, 0.12, 0.0], [0.03, 0.002, 0.002, 0.0]])
		parts.append(FM.transformed(lens, Transform3D(Basis.IDENTITY, Vector3(0.3, -0.38, -3.2))))
		var band := FM.sheet([[1.9, 0.575, 0.675, -0.06, 2.8], [2.03, 0.575, 0.675, -0.06, 2.8]], -48.0, 48.0)
		parts.append(FM.transformed(band, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, TURRET_Z))))
	else:
		var lens := _zloft([[-0.2, 0.002, 0.002, 0.0], [-0.19, 0.1, 0.085, 0.0, 3.0], [-0.15, 0.17, 0.145, 0.0, 3.2],
			[-0.08, 0.2, 0.17, 0.0, 3.2], [0.0, 0.19, 0.16, 0.0, 3.2], [0.03, 0.002, 0.002, 0.0]])
		parts.append(FM.transformed(lens, Transform3D(Basis.IDENTITY, Vector3(-0.2, -0.38, -3.2))))
	return _mesh(key, parts)


## LASERKANZEL (Panzerfarbe): gepanzertes Gehäuse um den Kardan, Lauf nach -Z mit Mündungsbremse, Rückenfinne.
static func _pod_mesh() -> ArrayMesh:
	const KEY := "spider_pod"
	if _cache.has(KEY):
		return _cache[KEY]
	var housing := _zloft([[-1.36, 0.002, 0.002, 0.0], [-1.34, 0.07, 0.07, 0.0], [-1.3, 0.115, 0.115, 0.0],
		[-1.2, 0.13, 0.13, 0.0], [-1.1, 0.13, 0.13, 0.0], [-1.04, 0.1, 0.1, 0.0], [-0.78, 0.095, 0.095, 0.0],
		[-0.66, 0.14, 0.14, 0.0], [-0.5, 0.19, 0.18, 0.0, 2.4], [-0.4, 0.25, 0.23, 0.0, 2.6],
		[-0.2, 0.28, 0.26, 0.0, 2.8], [0.22, 0.28, 0.26, 0.0, 2.8], [0.42, 0.23, 0.2, 0.0, 2.6],
		[0.52, 0.11, 0.09, 0.0, 2.2], [0.55, 0.002, 0.002, 0.0]])
	var fin := _zloft([[-0.38, 0.002, 0.002, 0.26], [-0.3, 0.06, 0.07, 0.27, 3.0], [0.3, 0.07, 0.08, 0.28, 3.0],
		[0.42, 0.002, 0.002, 0.26]])
	return _mesh(KEY, [housing, fin])


## Glühende Mündung der Kanzel (Pulslaser-Rot), sitzt im Laufende.
static func _pod_tip_mesh() -> ArrayMesh:
	const KEY := "spider_pod_tip"
	if _cache.has(KEY):
		return _cache[KEY]
	return _mesh(KEY, [_zloft([[-1.42, 0.002, 0.002, 0.0], [-1.41, 0.05, 0.05, 0.0], [-1.38, 0.085, 0.085, 0.0],
		[-1.34, 0.08, 0.08, 0.0], [-1.31, 0.002, 0.002, 0.0]])])


## OBERSCHENKEL (Panzerfarbe, ein Mesh für alle acht): vierfach gestaffelte Panzerröhre, leicht nach +Y gewölbt,
## Rückenkamm, Hydraulikzylinder unten, zwei Schulterplatten über der Hüftnabe, Gelenktrommel am Ursprung.
static func _femur_mesh() -> ArrayMesh:
	const KEY := "spider_femur"
	if _cache.has(KEY):
		return _cache[KEY]
	# Stationen für einen 11-m-Oberschenkel gesetzt, sie schrumpfen mit FEMUR_MESH (KF); Gelenkteile bleiben gleich
	const KF := FEMUR_MESH / 11.0
	const L := FEMUR_MESH
	var stations := [[-0.32, 0.0], [-0.26, 0.45], [-0.1, 0.75], [0.15, 0.86]]
	_plate_stations(stations, [0.45 * KF, 3.0 * KF, 5.55 * KF, 8.1 * KF, L - 0.55])   # letzte Platte endet vor dem Kniewulst
	stations.append_array([[L - 0.38, 0.9], [L - 0.05, 0.86], [L + 0.22, 0.72], [L + 0.4, 0.42], [L + 0.47, 0.0]])
	var shell := []
	for st: Array in stations:
		var s: float = st[0]
		shell.append(_limb_ring(s, _femur_radius(s) * float(st[1]), 1.0, 1.18, _femur_bend(s), 2.7))
	var parts := [_zloft(shell)]
	# Rückenkamm über die ganze Länge
	var keel := []
	for st: Array in [[0.62, 0.0], [0.8, 0.6], [2.0 * KF, 1.0], [4.0 * KF, 1.0], [6.0 * KF, 1.0], [8.0 * KF, 1.0],
			[9.6 * KF, 0.9], [10.15 * KF, 0.5], [10.3 * KF, 0.0]]:
		var s: float = st[0]
		var h: float = st[1]
		var lift := _femur_bend(s) + _femur_radius(s) * 1.1
		keel.append([-s, 0.002, 0.002, lift] if h <= 0.0 else [-s, 0.075, 0.14 * h, lift, 3.0])
	parts.append(_zloft(keel))
	# Hydraulik unten: dicker Zylinder, dünne Kolbenstange, zwei Laschen zum Panzer
	var piston := []
	for st: Array in [[0.92, 0.0], [0.97, 0.1], [1.1, 0.135], [4.45 * KF, 0.135], [4.58 * KF, 0.1], [4.64 * KF, 0.075],
			[8.3 * KF, 0.075], [8.42 * KF, 0.1], [8.5 * KF, 0.0]]:
		var s: float = st[0]
		var r: float = st[1]
		var lift := _femur_bend(s) - _femur_radius(s) * 1.18 - 0.16
		piston.append([-s, 0.002, 0.002, lift] if r <= 0.0 else [-s, r, r, lift])
	parts.append(_zloft(piston))
	for s: float in [1.0, 8.42 * KF]:
		var low := _femur_bend(s) - _femur_radius(s) * 1.18 - 0.16
		var high := _femur_bend(s) - _femur_radius(s) * 0.85
		parts.append(FM.transformed(FM.sheet([[low, 0.07, 0.09, 0.0, 2.6], [high, 0.07, 0.09, 0.0, 2.6]], 0.0, 360.0,
			true, true), Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, -s))))
	# Schulterplatten: zwei Schindeln auf dem Beinansatz, die hintere liegt auf der vorderen – sie bewegen sich mit
	# dem Bein und schneiden darum nie hindurch (feste Platten am Rumpf täten das beim Anheben)
	parts.append(_zloft([[0.35, 0.002, 0.002, 0.5], [0.28, 0.42, 0.12, 0.55, 2.6], [0.0, 0.62, 0.2, 0.62, 2.8],
		[-0.6, 0.64, 0.2, 0.62, 2.8], [-1.0, 0.56, 0.17, 0.58, 2.8], [-1.12, 0.38, 0.11, 0.54, 2.6],
		[-1.17, 0.002, 0.002, 0.52]]))
	parts.append(_zloft([[-0.85, 0.002, 0.002, 0.5], [-0.92, 0.36, 0.1, 0.54, 2.6], [-1.2, 0.52, 0.16, 0.56, 2.8],
		[-1.8, 0.5, 0.15, 0.54, 2.8], [-2.05, 0.34, 0.1, 0.5, 2.6], [-2.12, 0.002, 0.002, 0.48]]))
	# Gelenktrommel an der Hüfte (Achse X = Scharnier), steckt in der schwarzen Hüftnabe
	parts.append(FM.transformed(FM.sheet([[-0.44, 0.002, 0.002], [-0.42, 0.3, 0.3], [-0.36, 0.46, 0.46, 0.0, 2.3],
		[0.36, 0.46, 0.46, 0.0, 2.3], [0.42, 0.3, 0.3], [0.44, 0.002, 0.002]]), X_LOFT))
	return _mesh(KEY, parts)


## SICHEL (Panzerfarbe, ein Mesh für alle acht): vier gestaffelte Panzerringe, dann eine glatte Klinge zur scharfen
## Spitze; Bogen nach +Y (Sense), schmaler Rückenkamm, ein Dorn am Klingenansatz, Kniekappe über der Gelenknabe.
static func _tibia_mesh() -> ArrayMesh:
	const KEY := "spider_tibia"
	if _cache.has(KEY):
		return _cache[KEY]
	# Die Stationen sind für eine 14-m-Sichel gesetzt und wachsen mit TIBIA_MESH mit (K), die Gelenkteile nicht
	const K := TIBIA_MESH / 14.0
	var stations := [[-0.36, 0.0], [-0.3, 0.5], [-0.12, 0.8], [0.18, 0.9]]
	_plate_stations(stations, [0.45 * K, 2.65 * K, 4.85 * K, 7.05 * K, 9.2 * K])
	stations.append_array([[9.36 * K, 0.92], [9.62 * K, 0.98]])
	var s_blade := 10.1 * K
	while s_blade < 13.65 * K:
		stations.append([s_blade, 1.0])
		s_blade += 0.5
	stations.append_array([[TIBIA_MESH - 0.15, 1.0], [TIBIA_MESH, 0.0]])
	var shell := []
	for st: Array in stations:
		var s: float = st[0]
		shell.append(_limb_ring(s, _tibia_radius(s) * float(st[1]), 0.8, 1.3, _tibia_bend(s), 2.4))
	var parts := [_zloft(shell)]
	# Rückenkamm, läuft mit der Klinge aus
	var keel := []
	for st: Array in [[0.55, 0.0], [0.7, 0.6], [2.0 * K, 1.0], [4.0 * K, 1.0], [6.0 * K, 1.0], [8.0 * K, 1.0],
			[10.0 * K, 0.9], [11.2 * K, 0.6], [11.9 * K, 0.0]]:
		var s: float = st[0]
		var h: float = st[1]
		var r := _tibia_radius(s)
		var lift := _tibia_bend(s) + r * 1.2
		keel.append([-s, 0.002, 0.002, lift] if h <= 0.0 else [-s, 0.05, 0.12 * h * maxf(r / 0.36, 0.4), lift, 3.0])
	parts.append(_zloft(keel))
	# Dorn am Klingenansatz, zeigt zur Spitze und nach außen
	var spur := _zloft([[-0.5, 0.002, 0.002, 0.0], [-0.38, 0.035, 0.035, 0.0], [-0.1, 0.07, 0.08, 0.0, 2.2],
		[0.06, 0.08, 0.09, 0.0, 2.2], [0.12, 0.002, 0.002, 0.0]])
	parts.append(_placed(spur, Vector3(0.0, _tibia_bend(9.0 * K) + _tibia_radius(9.0 * K) * 1.15, -9.0 * K),
		Vector3(0.0, 0.55, -1.0), Vector3.UP))
	# Kniekappe außen über der schwarzen Gelenknabe
	parts.append(_zloft([[0.6, 0.002, 0.002, 0.4], [0.52, 0.32, 0.13, 0.44, 2.6], [0.2, 0.46, 0.2, 0.5, 2.8],
		[-0.25, 0.46, 0.2, 0.5, 2.8], [-0.55, 0.34, 0.15, 0.44, 2.6], [-0.65, 0.002, 0.002, 0.4]]))
	# Gelenktrommel am Knie (Achse X), steckt in der Gelenknabe
	parts.append(FM.transformed(FM.sheet([[-0.42, 0.002, 0.002], [-0.4, 0.28, 0.28], [-0.34, 0.42, 0.42, 0.0, 2.3],
		[0.34, 0.42, 0.42, 0.0, 2.3], [0.4, 0.28, 0.28], [0.42, 0.002, 0.002]]), X_LOFT))
	return _mesh(KEY, parts)


## Schwarze Gelenknabe am Knie: Trommel um das Scharnier (lokales X der Sichel) mit Achszapfen an beiden Seiten.
static func _knee_hub_mesh() -> ArrayMesh:
	const KEY := "spider_knee_hub"
	if _cache.has(KEY):
		return _cache[KEY]
	return _mesh(KEY, [FM.transformed(FM.sheet([[-0.57, 0.002, 0.002], [-0.555, 0.16, 0.16], [-0.53, 0.2, 0.2],
		[-0.5, 0.42, 0.42, 0.0, 2.2], [-0.45, 0.56, 0.56, 0.0, 2.3], [0.45, 0.56, 0.56, 0.0, 2.3],
		[0.5, 0.42, 0.42, 0.0, 2.2], [0.53, 0.2, 0.2], [0.555, 0.16, 0.16], [0.57, 0.002, 0.002]]), X_LOFT)])
