extends RefCounted
## level_of_detail.gd – Sichtweiten für die große Stadt: Kleinkram (Kisten, Schilder, Laternenköpfe, Körperteile,
## Leuchtröhren) wird ab einem Abstand zur Kamera nicht mehr gezeichnet, den man aus der Vogelperspektive ohnehin
## nicht mehr erkennt. Große Dinge (Gebäude, Gehwege, Boden) bleiben immer sichtbar. Das halbiert die Draw Calls,
## an denen der Frame hängt, und lässt Bildschirmtexte und Lichter sanft ausblenden.
## Einmal über die fertige Stadt laufen (apply). Figuren und Autos sind ausgenommen: Sie bestehen aus lauter
## kleinen Teilen und würden bei Zoom max in der oberen Bildhälfte verschwinden – um sie kümmert sich die
## Ruhezonen-Verwaltung (activity_manager.gd).

## Derselbe Durchgang hängt jedem Mesh Detailstufen an (mesh_lod.gd) – außer in Figuren: Die haben eigene Stufen
## (figure_meshes.gd), das gemalte Gesicht bewusst keine. Eine Figur erkennt man an ihrem Rumpf-Pivot "Upper"
## (humanoid_builder._pivot); das gilt auch für Figuren außerhalb eines CharacterBody3D (OP-Röhre, Tanks, Fließband).

const Config = preload("res://scripts/config.gd")
const MeshLod = preload("res://scripts/util/mesh_lod.gd")

## ZIELFERNROHR (2026-11-25), Vertrag §5.3 (Befund 6): REGISTER der hier begrenzten Sichtweiten. Im Fernrohr hebt
## scripts/world/scope_detail.gd sie im Blickkeil am Ziel an (sonst fehlen bei 10x auf 100 m Kisten, Schilder und Laternenköpfe)
## und stellt sie danach zurück. NUR ZAHLEN, NIE KNOTEN: je Eintrag die Instanz-ID (aufgelöst mit instance_from_id) und die
## Grund-Sichtweite. Ein statischer Knotenverweis überlebte den Szenenabbau (Absturz Exit 139, siehe Fx.release).
## apply() leert das Register (neue Stadt); apply_to() aus Etagenbau, Editor und Posten hängt nur an. Ohne Fernrohr liest es niemand.
static var reg_ids := PackedInt64Array()
static var reg_range := PackedFloat32Array()


## Ganzen Teilbaum durchgehen und Sichtweiten setzen. Liefert die Zahl der begrenzten Meshes.
static func apply_to(node: Node, lods := true) -> int:
	var count := 0
	if node is CharacterBody3D or node.name == "Traffic":
		return 0  # bewegliche Akteure behalten volle Sichtweite
	if lods and node.get_node_or_null(^"Upper") != null:
		lods = false  # Figur: Stufen macht figure_meshes.gd selbst
	if node is MeshInstance3D:
		if lods:
			MeshLod.apply_node(node)
		if _limit_mesh(node):
			count += 1
	elif node is MultiMeshInstance3D:
		if lods:
			MeshLod.apply_node(node)
	elif node is Label3D:
		if not node.has_meta("keep_visible"):
			node.visibility_range_end = Config.LABEL_RANGE
			node.visibility_range_end_margin = 4.0
			_register(node, Config.LABEL_RANGE)   # ZIELFERNROHR (2026-11-25)
	elif node is OmniLight3D or node is SpotLight3D:
		fade_light(node)
	for child in node.get_children():
		count += apply_to(child, lods)
	return count


static func apply(root: Node) -> int:
	reg_ids.clear()     # ZIELFERNROHR (2026-11-25): neue Stadt, neues Register
	reg_range.clear()
	return apply_to(root)


## ZIELFERNROHR (2026-11-25): Instanz-ID und Grund-Sichtweite ins Register (siehe reg_ids).
static func _register(node: Node, end: float) -> void:
	reg_ids.append(node.get_instance_id())
	reg_range.append(end)


## Sichtweite nach der längsten Kante des Meshes (in Weltmaßen). Gebäude, Boden und Gehwege bleiben unbegrenzt.
static func _limit_mesh(mesh: MeshInstance3D) -> bool:
	if mesh.mesh == null or mesh.visibility_range_end > 0.0 or mesh.has_meta("keep_visible"):
		return false
	var size: Vector3 = mesh.get_aabb().size * mesh.global_transform.basis.get_scale().abs()
	var longest := maxf(size.x, maxf(size.y, size.z))
	var end := 0.0
	if longest < 1.0:
		end = Config.DETAIL_RANGE_TINY
	elif longest < 2.5:
		end = Config.DETAIL_RANGE_SMALL
	elif longest < 6.0:
		end = Config.DETAIL_RANGE_MEDIUM
	if end <= 0.0:
		return false
	mesh.visibility_range_end = end
	mesh.visibility_range_end_margin = 4.0  # Hysterese gegen Flackern an der Grenze
	_register(mesh, end)   # ZIELFERNROHR (2026-11-25)
	return true


## Abstand, ab dem ein Licht nicht mehr gebraucht wird: kleine Lichter (Neon an Fassaden) früh, Laternen und
## Werbe-Beleuchtung spät. Die Sichtweite selbst schaltet light_culler.gd; hier nur das sanfte Ausblenden davor.
static func light_visible_distance(light: Light3D) -> float:
	var reach := 6.0
	if light is OmniLight3D:
		reach = light.omni_range
	elif light is SpotLight3D:
		reach = light.spot_range
	return clampf(reach * Config.LIGHT_RANGE_FACTOR, Config.LIGHT_RANGE_MIN, Config.LIGHT_RANGE_MAX)


static func fade_light(light: Light3D) -> void:
	var end := light_visible_distance(light)
	light.distance_fade_enabled = true
	light.distance_fade_begin = end - Config.LIGHT_FADE
	light.distance_fade_length = Config.LIGHT_FADE
	light.distance_fade_shadow = light.distance_fade_begin
