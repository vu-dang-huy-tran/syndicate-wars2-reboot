extends MultiMeshInstance3D
## scope_glint.gd – ZIELFERNROHR (2026-11-25): Linsenglanz für andere (Vertrag S/zielfernrohr/VERTRAG.md §4.7, Befund 4).
## Ein Agent, durch dessen Fernrohr ein Spieler schaut, trägt die Meta sw2_scope (combat pflegt sie beim Host/Einzelspieler, die
## Mitspieler lesen sie aus dem Netzbit 256). Für alle ANDEREN blitzt am Kopf ein Linsenreflex auf, wenn das Fernrohr auf sie zeigt:
##   * Ort: Kopf-Pivot + vorn 0,1 m, 0,25 m zur Betrachterkamera versetzt; tiefengeprüft (nie durch Wände)
##   * nur bei agent.is_visible_in_tree() – im Teamnebel verborgen heißt auch kein Glanz
##   * sichtbar, wenn der waagerechte Winkel zwischen seiner Blickrichtung und der Richtung zum PIVOT des Betrachters < 14° ist
##     und der Abstand < 450 m; Stärke = smoothstep(14°, 4°, Winkel) · (0,7 + 0,3·sin 9t)
##   * nie am eigenen Visier-Schützen in der eigenen Sicht
## Im Einzelspieler gilt dieselbe Regel (EIN Regelwerk) – dort schaut niemand sonst, also ist nichts zu sehen.
## EIN MultiMesh mit 16 Plätzen (Squads.all_agents() ≤ 16), Stärke in INSTANCE_CUSTOM.x; der Durchlauf geht jedes Bild, kostet ohne
## Meta nur eine has_meta-Abfrage je Agent. Netz und Material entstehen in _ready (pipeline_warmup).
## Modul-Schnittstelle §2.3: setup(main, rig) nach world_ready; Geschwister des Kamera-Pivots.

const ScopeState = preload("res://scripts/camera/scope_state.gd")
const Squads = preload("res://scripts/net/squads.gd")
const SHADER := preload("res://shaders/scope_glint.gdshader")

const SLOTS := 16
const MAX_ANGLE := 14.0        # Grad: darüber kein Glanz
const FULL_ANGLE := 4.0        # Grad: darunter volle Stärke
const MAX_DIST := 450.0
const FORWARD := 0.1           # vor dem Kopf (Objektiv)
const TOWARD_VIEWER := 0.25    # zur Kamera des Betrachters versetzt (sonst steckt der Reflex im Kopf)
const PULSE_HZ := 9.0          # rad/s im sin (0,7 + 0,3·sin 9t)

var _rig: Node3D = null
var _cam: Camera3D = null
var _hidden := Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO)
var _shown := 0


func _init() -> void:
	name = "ScopeGlint"
	process_priority = 10
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.use_colors = false
	mm.mesh = quad
	mm.instance_count = SLOTS
	for i in SLOTS:
		mm.set_instance_transform(i, _hidden)
		mm.set_instance_custom_data(i, Color(0.0, 0.0, 0.0, 0.0))
	mm.custom_aabb = AABB(Vector3(-100000.0, -2000.0, -100000.0), Vector3(200000.0, 4000.0, 200000.0))
	mm.visible_instance_count = 0
	multimesh = mm
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	mat.render_priority = 20   # nach Regen und Partikeln: ein Reflex liegt obenauf
	material_override = mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	extra_cull_margin = 16384.0
	top_level = true
	visible = false


## §2.3: einmal nach world_ready
func setup(_main: Node, rig: Node3D) -> void:
	_rig = rig
	if rig != null:
		_cam = rig.get("camera") as Camera3D


func _process(_delta: float) -> void:
	var n := 0
	if _rig != null and is_instance_valid(_rig) and _cam != null and is_instance_valid(_cam):
		var own := ScopeState.agent_id if ScopeState.phase != ScopeState.OFF else 0
		var pivot := _rig.global_position
		var cam_pos := _cam.global_position
		var pulse := 0.7 + 0.3 * sin(PULSE_HZ * float(Time.get_ticks_msec()) / 1000.0)
		var mm := multimesh
		var agents: Array = Squads.all_agents()   # ungetypt lesen: ein freigegebener Eintrag darf hier keinen Typfehler werfen
		for i in agents.size():
			if n >= SLOTS:
				break
			var a = agents[i]
			if not is_instance_valid(a) or not (a is Node3D):
				continue
			var node := a as Node3D
			if not node.has_meta(&"sw2_scope") or not bool(node.get_meta(&"sw2_scope")):
				continue
			if own != 0 and node.get_instance_id() == own:
				continue   # der eigene Visier-Schütze in der eigenen Sicht
			if not node.is_visible_in_tree():
				continue   # verborgen (Teamnebel) = kein Glanz
			var to_pivot: Vector3 = pivot - node.global_position
			to_pivot.y = 0.0
			var dist := to_pivot.length()
			if dist > MAX_DIST or dist < 0.01:
				continue
			var face: Vector3 = -node.global_transform.basis.z
			face.y = 0.0
			if face.length_squared() < 0.0001:
				continue
			face = face.normalized()
			var ang := rad_to_deg(face.angle_to(to_pivot / dist))
			if ang >= MAX_ANGLE:
				continue
			var strength := (1.0 - smoothstep(FULL_ANGLE, MAX_ANGLE, ang)) * pulse
			var bh = node.get("body_height")
			var head_pos: Vector3 = node.global_position + Vector3.UP * (float(bh) if bh != null else 1.8) * 0.93
			var rig_d = node.get("rig")
			var head = (rig_d as Dictionary).get("head") if rig_d is Dictionary else null
			if head is Node3D and is_instance_valid(head):
				head_pos = (head as Node3D).global_position
			var spot := head_pos + face * FORWARD
			var to_cam := cam_pos - spot
			if to_cam.length_squared() > 0.0001:
				spot += to_cam.normalized() * TOWARD_VIEWER
			mm.set_instance_transform(n, Transform3D(Basis.IDENTITY, spot))
			mm.set_instance_custom_data(n, Color(strength, 0.0, 0.0, 0.0))
			n += 1
	if n == 0 and _shown == 0:
		if visible:
			visible = false
		return
	var m := multimesh
	for i in range(n, _shown):
		m.set_instance_transform(i, _hidden)
	_shown = n
	m.visible_instance_count = n
	visible = n > 0
