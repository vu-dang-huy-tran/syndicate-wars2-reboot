extends RefCounted
## clone_fx.gd – Clone Shield: das Umschalten zwischen dem eigenen Körper des Agenten und dem geklonten.
## Beide Körper hängen am Agenten (agent.wear_clone), einer davon unsichtbar. Der Übergang (DURATION = 1,1 s):
##   0,00        Bodenring und ein kurzes mintgrünes Licht an den Füßen.
##   0,00–0,70   FLACKERN: Das Bild springt in kurzen Schnitten (SLOT) zwischen altem und neuem Körper, der neue
##               wird immer häufiger – wie ein Hologramm, das sich einrastet. Darüber schimmern Rasterzeilen, und
##               eine grelle Abtastlinie läuft über die Figur (Klonen: vom Kopf zu den Füßen, Auffliegen: hinauf).
##   0,70        Der neue Körper steht; ein zweiter, kleiner Ring „eingerastet“.
##   0,70–1,10   Der Schimmer klingt aus. Danach ist nichts mehr an der Figur (kein Dauer-Leuchten).
##
## Aufrufer: agent.wear_clone (alter Körper -> Kopie) und agent._restore_own_body (Kopie -> eigener Körper, die Kopie
## wird am Ende freigegeben). finish() schließt einen laufenden Übergang sofort ab – vor jedem neuen und beim Tod.
##
## Das Rig tauscht der Agent SOFORT beim Start (Bewegung, Waffe, Treffer gehören gleich dem neuen Körper); der alte
## Körper steht während der Schnitte in seiner letzten Haltung. Bei 0,7 s und stehendem Agenten (er hat gerade gescannt)
## sieht man davon nichts, im Laufen liest es sich als Bildstörung – gewollt.
##
## Wie conversion_fx: EIN eigenes ShaderMaterial je Übergang als material_overlay (die Figuren-Materialien sind geteilt),
## der Tween hängt am Agenten und stirbt mit ihm, jeder Schritt prüft Gültigkeit.

const Fx = preload("res://scripts/combat/fx.gd")
const FigureMeshes = preload("res://scripts/characters/figure_meshes.gd")
const SHADER := preload("res://shaders/clone_holo.gdshader")

const DURATION := 1.1
const FLICKER_TIME := 0.7     # bis hierhin springt das Bild zwischen den Körpern
const SLOT := 0.055           # so lange steht ein einzelner Schnitt (3–4 Bilder bei 60 FPS)
const BAND_TIME := 0.8        # so lange braucht die Abtastlinie über die ganze Figur
const FADE_AT := 0.75         # ab hier klingt der Schimmer aus
const COLOR := Color(0.3, 1.0, 0.7)
const META := "clone_fx"      # am Agenten: laufender Übergang (Dictionary, siehe transition)
const PROBE_POS := Vector3(0.0, -80.0, 0.0)


## Übergang von from_roots nach to_roots (je die direkten Körperteile unter dem Agenten). free_from: die alten Teile am
## Ende freigeben (eine abgelegte Kopie), sonst nur unsichtbar lassen (der eigene Körper wartet). down: Abtastlinie
## vom Kopf zu den Füßen (Klonen) oder hinauf (Auffliegen). host: Knoten für die Begleiteffekte (combat), darf null sein.
static func transition(host: Node, agent: Node3D, from_roots: Array, to_roots: Array, free_from: bool, down: bool) -> void:
	if agent == null or not is_instance_valid(agent):
		return
	finish(agent)
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	mat.set_shader_parameter("tint", Vector3(COLOR.r, COLOR.g, COLOR.b))
	var meshes: Array = []
	for root in from_roots + to_roots:
		if is_instance_valid(root):
			_collect(root, meshes)
	for item in meshes:
		var mesh := item as MeshInstance3D
		# Liegt schon ein Overlay darauf (Wärme-Markierung im Röntgen-/Infrarotmodus), bleibt es.
		if mesh.material_overlay == null:
			mesh.material_overlay = mat
	var state := {"from": from_roots, "to": to_roots, "free_from": free_from, "down": down, "mat": mat,
		"meshes": meshes, "seed": randf() * 100.0, "tween": null}
	agent.set_meta(META, state)
	_step(0.0, agent, state)
	var tween := agent.create_tween().set_parallel(true)
	tween.tween_method(func(t: float) -> void: _step(t, agent, state), 0.0, DURATION, DURATION)
	tween.tween_callback(func() -> void: _locked(host, agent)).set_delay(FLICKER_TIME)
	tween.chain().tween_callback(func() -> void: finish(agent))
	state["tween"] = tween
	var place := _host(host, agent)
	if place != null:
		var feet := agent.global_position
		Fx.ring(place, feet + Vector3.UP * 0.05, 0.3, 1.5, COLOR, 0.55, 0.08)
		# schwach: stärker flutete es den Boden mintgrün (gemessen im Testbild), die Figur soll schimmern, nicht die Straße
		Fx.flash(place, feet + Vector3.UP * 1.0, COLOR, 1.1, 3.0, DURATION)


## Schließt einen laufenden Übergang sofort ab: neuer Körper sichtbar, alter unsichtbar bzw. freigegeben, Schimmer
## weg. Jederzeit sicher (kein Übergang, doppelt, aus dem eigenen Tween heraus, freigegebene Teile).
static func finish(agent: Node3D) -> void:
	if agent == null or not is_instance_valid(agent) or not agent.has_meta(META):
		return
	var state: Dictionary = agent.get_meta(META)
	agent.remove_meta(META)
	var tween = state.get("tween")
	if tween is Tween and (tween as Tween).is_valid():
		(tween as Tween).kill()
	for root in state["to"]:
		if is_instance_valid(root):
			(root as Node3D).visible = true
	for root in state["from"]:
		if not is_instance_valid(root):
			continue
		if state["free_from"]:
			root.queue_free()
		else:
			(root as Node3D).visible = false
	var mat: Material = state["mat"]
	for item in state["meshes"]:
		if is_instance_valid(item) and (item as MeshInstance3D).material_overlay == mat:
			(item as MeshInstance3D).material_overlay = null


## Übersetzt den Shader beim Start, sonst ruckelt das erste Klonen eines Spiels (wie conversion_fx.prewarm).
static func prewarm(parent: Node) -> void:
	if parent == null or not is_instance_valid(parent):
		return
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	mat.set_shader_parameter("level", 1.0)
	var probe := MeshInstance3D.new()
	probe.name = "CloneFxProbe"
	probe.mesh = FigureMeshes.head()
	probe.material_override = mat
	probe.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	probe.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	probe.top_level = true
	probe.position = PROBE_POS
	parent.add_child(probe)
	var tween := probe.create_tween()
	tween.tween_interval(0.5)
	tween.tween_callback(probe.queue_free)


# ==============================================================================
#  ABLAUF
# ==============================================================================

static func _step(t: float, agent: Node3D, state: Dictionary) -> void:
	if not is_instance_valid(agent):
		return
	var dead = agent.get("is_dead")
	if dead is bool and dead:
		finish(agent)   # Ragdoll: sofort der Endzustand, kein Flackern auf einer Leiche
		return
	# Schnitte: je SLOT ein fester Würfelwurf, der Anteil des neuen Körpers wächst mit der Zeit
	var show_new := true
	if t < FLICKER_TIME:
		var slot := floorf(t / SLOT)
		var coin := fposmod(sin(slot * 12.9898 + float(state["seed"])) * 43758.5453, 1.0)
		var share := smoothstep(0.0, 1.0, t / FLICKER_TIME) * 1.15 - 0.1
		show_new = coin < share
	for root in state["to"]:
		if is_instance_valid(root):
			(root as Node3D).visible = show_new
	for root in state["from"]:
		if is_instance_valid(root):
			(root as Node3D).visible = not show_new
	var h := _height(agent)
	var u := clampf(t / BAND_TIME, 0.0, 1.0)
	u = u * u * (3.0 - 2.0 * u)
	var feet_y := agent.global_position.y
	var band := feet_y + h * (1.08 - 1.16 * u) if state["down"] else feet_y + h * (-0.08 + 1.16 * u)
	var level := 1.0 - smoothstep(FADE_AT, DURATION, t)
	var mat: ShaderMaterial = state["mat"]
	mat.set_shader_parameter("band_y", band)
	mat.set_shader_parameter("level", level)


## Eingerastet: kleiner Ring an den Füßen.
static func _locked(host: Node, agent: Node3D) -> void:
	if not is_instance_valid(agent) or not agent.is_inside_tree():
		return
	var place := _host(host, agent)
	if place != null:
		Fx.ring(place, agent.global_position + Vector3.UP * 0.05, 0.2, 0.9, COLOR, 0.35, 0.1)


## Alle schattenwerfenden Meshes unter node, ohne Waffe – unabhängig von der Sichtbarkeit (die schalten wir ja).
## Leuchtteile ohne Schatten (Visier, Augen, Handy) bleiben wie sie sind.
static func _collect(node: Node, out: Array) -> void:
	if node is MeshInstance3D and (node as MeshInstance3D).cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
		out.append(node)
	for child in node.get_children():
		if String(child.name).begins_with("Weapon_"):
			continue
		_collect(child, out)


static func _height(agent: Node3D) -> float:
	var value = agent.get("body_height")
	if value is float and value > 0.1:
		return value
	return 1.8


static func _host(parent: Node, agent: Node3D) -> Node3D:
	if parent != null and is_instance_valid(parent) and parent is Node3D and (parent as Node3D).is_inside_tree():
		return parent as Node3D
	if agent.is_inside_tree():
		return agent.get_parent() as Node3D
	return null
