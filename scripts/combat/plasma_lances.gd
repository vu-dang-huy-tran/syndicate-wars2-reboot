extends Node
## plasma_lances.gd – DER STRAHL DER PLASMALANZE (Neubau 2026-10-19, Nutzerwunsch: „überarbeite die plasma lance, die sieht so aus
## wie auf dem bild“ – Vorlage: eine Szene aus dem Original-Syndicate-Wars). Vorher zeichnete combat._lance JEDES BILD einen neuen
## dünnen magentafarbenen Fx.beam (queue_free + neu, 0,22 m). In der Vorlage ist es etwas ganz anderes:
##
##   SCHLAUCH  ein DICKER, fast weißer, milchiger Plasmaschlauch (im Bild ~0,6 Figurenhöhen dick: stats "width" 0,75 m), kühler
##             Blau-/Lavendelstich, oben heller wie ein beleuchtetes Rohr, runder heller Abschluss. Gebaut als echtes Rohr mit
##             Halbkugel-Kappen (EIN geteiltes Mesh, Länge und Radius als instance uniforms, shaders/plasma_lance.gdshader): längs
##             fließendes Plasma, wandernde Knoten, leichtes Pulsieren, schmaler heißer Kern, weicher Rand. Je Abschnitt des
##             Schusswegs ein Stück – der Strahl knickt an Schwarzen Löchern und Schutzkuppeln wie jeder Schuss (hit["path"]).
##   KUGEL     an der Mündung eine große, weich leuchtende Kugel (ORB_SIZE × Strahlbreite), weiß mit grünlichem Schimmer, wabernd,
##             knisternd, mit grauem Saum (shaders/plasma_orb.gdshader). Dazu EIN Licht ohne Schatten; an sind höchstens
##             MAX_LIGHTS Lanzen-Lichter (die der Kamera nächsten) – Priester feuern oft zu mehreren.
##   BLITZE    weiße, gezackte, verästelte Linien, die sich vom vorderen Strahlende auffächern und am Ziel und daneben enden, dazu
##             Bögen um die getroffene Figur. EIN ImmediateMesh je Lanze, alle ARC_TICK Sekunden neu gewürfelt und im Rahmen des
##             letzten Abschnitts gebaut: Er folgt dem Strahl jedes Bild, ohne neu gebaut zu werden. Material fx_additive.gdshader –
##             FALLE (Cerberus-Umbau): ImmediateMesh-Vertexfarben werden auf 0..1 beschnitten, die Helligkeit kommt über "tint".
##             Fx.lightning taugt hier nicht: ein Knoten mit eigenem Material und Tween je Aufruf, 15-mal je Sekunde und Lanze.
##   ZIEL      eine getroffene Figur steht in einer blau-weißen elektrischen Aura (plasma_glow.gdshader kind 1); auf Wand, Boden, Auto
##             oder Objekt ein heller Glutfleck (kind 0) und wenige Funkenstriche aus dem Einschlag-Pool (impacts.sparks – NICHT
##             Fx.sparks: deren Glühwürfel blühen aus der Nähe zu Leuchtkugeln auf).
## Schaden, Anzünden, Rußfleck, Glas, Alarm und Ton bleiben in combat._lance.
##
## LEBENSLAUF: combat._lance ruft update() jedes Bild, solange gefeuert wird (Agenten, Passanten, Gefolge – alle über
## combat._update_firing); gun.lance zeigt auf den Wurzelknoten des Aufbaus. Beim Abdrücken schießt der Schlauch mit EXTEND_SPEED
## aus der aufblähenden Kugel. Aufhören (combat._stop_firing -> release) lässt ihn in FADE_TIME zur Achse zusammenfallen; danach
## geht der Aufbau in einen kleinen Vorrat (POOL), statt freigegeben zu werden (Priester feuern in Stößen).
## SICHERHEITSNETZ: Ruft niemand mehr update() (Schütze tot, eingeschlafen, freigegeben, Waffe gewechselt), erlischt der Strahl
## nach STALE_TICKS Bildern von selbst. npc_combat._free_gun_fx darf den Wurzelknoten direkt freigeben – hier wird jedes Bild
## geprüft, ob er noch lebt. Szenenende: alles hängt unter diesem Knoten, _exit_tree löst nur die Verweise.
##
## LEISTUNG: je Lanze 4 Draw Calls (Schlauch, Kugel, Blitze, Fleck ODER Aura; jeder Knick +1), alle Lanzen teilen Mesh und
## Materialien. Je Bild nur Transformationen und instance uniforms; die Blitze kosten ~1000 ImmediateMesh-Aufrufe je Neubau (rund
## 15 Neubauten je Sekunde), weiter als ARC_FAR von der Kamera gar keine.

const Fx = preload("res://scripts/combat/fx.gd")
const TUBE_SHADER := preload("res://shaders/plasma_lance.gdshader")
const ORB_SHADER := preload("res://shaders/plasma_orb.gdshader")
const GLOW_SHADER := preload("res://shaders/plasma_glow.gdshader")
const ARC_SHADER := preload("res://shaders/fx_additive.gdshader")

# --- Schlauch ---------------------------------------------------------------------------------------------------------------
const PIPE_SIDES := 18          # Ecken des Querschnitts
const PIPE_RINGS := 28          # Ringe längs (für das Atmen des Halbmessers im Shader)
const CAP_RINGS := 4            # Ringe je Halbkugel-Kappe
const PIPE_MAX_LENGTH := 64.0   # Culling-Box des geteilten Meshs (die Länge kommt erst im Shader dazu)
const DEFAULT_WIDTH := 0.75     # falls stats "width" fehlt
const DEFAULT_COLOR := Color(0.85, 0.92, 1.0)
const END_INSET := 0.5          # der Schlauch endet so viele Radien VOR dem Treffpunkt: die runde Kappe liegt auf der Fläche
const EXTEND_SPEED := 240.0     # m/s: so schnell schießt der Strahl beim Abdrücken aus der Kugel
const FADE_TIME := 0.16         # Loslassen: der Schlauch fällt zur Achse zusammen und verblasst
const STALE_TICKS := 3          # so viele Bilder ohne update(): der Schütze ist weg – der Strahl erlischt
const POOL := 6                 # so viele erloschene Aufbauten bleiben für den nächsten Stoß liegen

# --- Kugel und Licht --------------------------------------------------------------------------------------------------------
const ORB_SIZE := 1.45          # Durchmesser der Mündungskugel als Vielfaches der Strahlbreite (Vorlage: ~1,7; bei Strahl 0,9 m
                                # sonst über 1,4 m – aus der Nähe verschwand der Schütze ganz dahinter)
const ORB_AHEAD := 0.3          # so weit vor der Mündung liegt ihre Mitte
const ORB_EDGE := 0.74          # Kugelradius im Quad (plasma_orb.gdshader "edge"), der Rest ist Saum
const ORB_POP := 0.14           # s: die Kugel bläht sich beim Abdrücken mit kleinem Überschwingen auf
const MAX_LIGHTS := 3           # gleichzeitig leuchtende Lanzen-Lichter (die der Kamera nächsten)
const LIGHT_ENERGY := 1.8       # klein halten: Boden und Schützen anfärben, nicht die Szene (ein großes Licht brennt Teller)
const LIGHT_RANGE := 6.5
const LIGHT_SPECULAR := 0.3     # sonst glänzt nasser Asphalt als weißer Fleck
const LIGHT_FOG := 0.5

# --- Blitze -----------------------------------------------------------------------------------------------------------------
const ARC_TICK := Vector2(0.05, 0.08)   # s: so oft wird neu gewürfelt
const ARC_REBUILD_JUMP := 1.5   # m: springt das Strahlende weiter, wird sofort neu gebaut
const ARC_FAR := 90.0           # m von der Kamera: weiter weg keine Blitze
const ARC_WIDTH := 0.07         # m: Hauptast (dünne Linien brauchen Helligkeit, nicht Dicke)
const ARC_MIN_PER_M := 0.0012   # Mindestbreite je Meter Kameraabstand (~1,5 Bildpunkte bei 1080 Zeilen)
const ARC_TINT := Vector3(1.45, 1.5, 1.7)   # Helligkeit (fx_additive: Kern ×2,8 -> ~4 wie scan_laser)
const ARC_COLOR := Color(0.92, 0.96, 1.0, 0.0)   # Vertexfarbe (0..1!), Alpha 0 = Strahlprofil in fx_additive
const ARC_FLICKER := 0.35
const FAN_BOLTS := 8            # Fächer: so viele Entladungen vom vorderen Strahlende (5 wirkte gegen die Vorlage zu licht)
const FAN_ZONE := 6.0           # m: aus diesem vorderen Stück des Strahls springen sie ab (höchstens 55 % seiner Länge)
const FAN_SPREAD := 2.2         # m: so weit seitlich des Strahlendes enden sie (3 m: Äste landeten neben dem Ziel am Boden)
const WEB_LINKS := 0.7          # Anteil benachbarter Astenden, die quer verbunden werden (Netz wie im Original)
const FAN_DROP := 2.0           # m: höchstens so tief unter dem Strahlende (sonst der Boden)
const FAN_ON_BODY := 2          # so viele Fächeräste enden höchstens am getroffenen Körper
const WRAP_ARCS := 3            # Bögen um die getroffene Figur

# --- Ziel -------------------------------------------------------------------------------------------------------------------
const AURA_WIDTH := 1.35        # m: Breite der Aura-Scheibe um eine stehende Figur
const AURA_HEIGHT := 1.25       # × Körperhöhe
const AURA_PULL := 0.45         # m zur Kamera vorgezogen: liegt über dem Körper, nicht in ihm
const AURA_RISE := 0.08         # s bis voll
const AURA_FALL := 0.3          # s bis aus (der Strahl ist weitergewandert)
const SPOT_SIZE := 2.2          # Glutfleck: Kantenlänge der Scheibe als Vielfaches der Strahlbreite
const SPOT_PULL := 0.3
const SPOT_VISIBLE := 0.9       # Anteil des Scheibenhalbmessers, den der Hof sichtbar füllt (für _spot_lift)
const SPOT_LIFT_MAX := 1.2      # m: höchstens so weit zusätzlich zur Kamera vorgezogen (streifende Flächen)
const SPOT_RISE := 0.08
const SPOT_FALL := 0.2
const SPARK_TICK := 0.09        # s: so oft ein paar Funken am Einschlag
const SPARK_COUNT := Vector2i(1, 3)
const SPARK_FAR := 70.0         # m von der Kamera: weiter weg keine Funken
const SPARK_TINT := Color(0.92, 0.96, 1.0)


class Lance:
	var root: Node3D               # gun.lance zeigt hierauf
	var tubes: Array[MeshInstance3D] = []
	var orb: MeshInstance3D
	var arcs: MeshInstance3D
	var arc_mesh: ImmediateMesh
	var arc_open := false          # Fläche des ImmediateMesh gerade begonnen (_strip)
	var aura: MeshInstance3D
	var spot: MeshInstance3D
	var light: OmniLight3D
	var gun = null                 # combat.Gun, null sobald erloschen
	var stamp := 0                 # Bild des letzten update()
	var age := 0.0
	var fading := false
	var fade_t := 0.0
	var seed := 0.0
	var width := DEFAULT_WIDTH
	var color := DEFAULT_COLOR
	# Schussweg dieses Bildes
	var points := PackedVector3Array()
	var total := 0.0
	var reached := false           # der Schlauch ist bis ans Ende ausgefahren
	var end_point := Vector3.ZERO
	var end_dir := Vector3.FORWARD
	var normal := Vector3.UP
	var struck := false            # etwas getroffen (nicht ins Leere, nicht ins Schwarze Loch)
	var swallowed := false         # endet in einem Schwarzen Loch
	var target = null              # getroffene Figur in diesem Bild
	var ground_y := 0.0            # Bodenhöhe für die Blitze (Füße des Schützen)
	# Ziel-Effekte
	var aura_target = null         # Figur, der die Aura folgt (auch beim Ausblenden)
	var aura_level := 0.0
	var aura_pos := Vector3.ZERO
	var aura_size := Vector2(AURA_WIDTH, 2.2)
	var spot_level := 0.0
	var arc_timer := 0.0
	var arc_len := 0.0
	var spark_timer := 0.0


var _combat
var _lances: Array[Lance] = []
var _pool: Array[Lance] = []
var _tick := 0
var _tube_mesh: ArrayMesh
var _quad: QuadMesh
var _tube_mat: ShaderMaterial
var _orb_mat: ShaderMaterial
var _aura_mat: ShaderMaterial
var _spot_mat: ShaderMaterial
var _arc_mat: ShaderMaterial


func setup(combat) -> void:
	_combat = combat
	name = "PlasmaLances"


## Shader beim Start übersetzen (wie sentries.prewarm / time_bubbles.prewarm, gerufen aus combat.setup): ein vollständiger Aufbau mit
## Knick, Blitzen, Aura, Fleck und Licht 80 m unter der Stadt, 0,3 s lang. Nicht im Register – kein update, kein Ton, kein Schaden.
func prewarm() -> void:
	if _combat == null:
		return
	_ensure()
	var l := _new_rig()
	var pos := Vector3(0.0, -80.0, 0.0)
	l.seed = 0.5
	l.points = PackedVector3Array([pos, pos + Vector3(6.0, 0.0, 0.0), pos + Vector3(9.0, 0.0, 3.0)])
	l.end_point = l.points[2]
	l.end_dir = (l.points[2] - l.points[1]).normalized()
	l.normal = -l.end_dir
	l.struck = true
	l.age = 1.0
	l.ground_y = pos.y - 1.0
	_dress(l)
	_pose(l)
	_build_arcs(l, pos + Vector3(0.0, 30.0, 20.0))
	l.arcs.visible = true
	l.aura.global_transform = Transform3D(Basis.from_scale(Vector3(AURA_WIDTH, 2.2, 1.0)), l.end_point)
	l.aura.visible = true
	l.spot.global_transform = Transform3D(Basis.from_scale(Vector3.ONE * DEFAULT_WIDTH * SPOT_SIZE), l.end_point)
	l.spot.visible = true
	l.light.global_position = pos
	l.light.visible = true
	var tween := l.root.create_tween()
	tween.tween_interval(0.3)   # kurz wirklich zeichnen, sonst wird nichts übersetzt
	tween.tween_callback(l.root.queue_free)


## Laufende Strahlen (für Tests)
func count() -> int:
	return _lances.size()


## Aus combat._lance, jedes Bild, solange gun feuert: Strahl von muzzle entlang des Schusswegs (hit, wie _shot_hit ihn liefert).
func update(gun, muzzle: Vector3, hit: Dictionary, stats: Dictionary) -> void:
	_ensure()
	var l := _lance_of(gun)
	if l == null:
		l = _take(gun, stats)
	l.stamp = _tick
	var pts := PackedVector3Array()
	if hit.has("path"):
		pts = (hit["path"] as PackedVector3Array).duplicate()
	if pts.size() < 2:
		pts = PackedVector3Array([muzzle, hit["point"]])
	l.points = pts
	l.end_point = pts[pts.size() - 1]
	var last := pts[pts.size() - 1] - pts[pts.size() - 2]
	l.end_dir = last.normalized() if last.length_squared() > 0.000001 else (l.end_dir if l.end_dir.is_normalized() else Vector3.FORWARD)
	l.normal = hit.get("normal", -l.end_dir)
	l.swallowed = hit.has("swallowed")
	l.struck = bool(hit.get("hit", false)) and not l.swallowed
	l.target = hit.get("walker")
	if gun.agent != null and is_instance_valid(gun.agent):
		l.ground_y = (gun.agent as Node3D).global_position.y
	_pose(l)


## Aus combat._stop_firing: der Strahl fällt in FADE_TIME zusammen. gun.lance ist danach null.
func release(gun) -> void:
	if gun == null or gun.lance == null:
		return
	var l := _lance_of(gun)
	if l != null:
		_begin_fade(l)
	elif is_instance_valid(gun.lance) and not gun.lance.is_queued_for_deletion():
		gun.lance.queue_free()   # fremder Knoten (darf nicht vorkommen): wenigstens nicht stehen lassen
	gun.lance = null


func _process(delta: float) -> void:
	_tick += 1
	if _lances.is_empty():
		return
	var eye := _eye()
	for i in range(_lances.size() - 1, -1, -1):
		var l: Lance = _lances[i]
		if not is_instance_valid(l.root) or l.root.is_queued_for_deletion():
			_lances.remove_at(i)   # von außen freigegeben (npc_combat._free_gun_fx)
			continue
		# Sicherheitsnetz: keine Waffe mehr, die Waffe hat einen anderen Strahl, oder seit STALE_TICKS Bildern kein update()
		if not l.fading and (l.gun == null or l.gun.lance != l.root or _tick - l.stamp > STALE_TICKS):
			_begin_fade(l)
		l.age += delta
		if l.fading:
			l.fade_t += delta
			if l.fade_t >= FADE_TIME:
				_lances.remove_at(i)
				_park(l)
				continue
			_pose(l)
		_animate(l, delta, eye)
	_assign_lights(eye)


func _exit_tree() -> void:
	for l: Lance in _lances:
		if l.gun != null and l.gun.lance == l.root:
			l.gun.lance = null
		l.gun = null
		l.target = null
		l.aura_target = null
	_lances.clear()
	_pool.clear()


# ==============================================================================
#  AUFBAU
# ==============================================================================

func _ensure() -> void:
	if _tube_mat != null:
		return
	_tube_mesh = _build_tube_mesh()
	_quad = QuadMesh.new()
	_quad.size = Vector2.ONE
	_tube_mat = ShaderMaterial.new()
	_tube_mat.shader = TUBE_SHADER
	_orb_mat = ShaderMaterial.new()
	_orb_mat.shader = ORB_SHADER
	_orb_mat.set_shader_parameter("edge", ORB_EDGE)
	_orb_mat.render_priority = 1    # über dem Schlauchanfang
	_aura_mat = ShaderMaterial.new()
	_aura_mat.shader = GLOW_SHADER
	_aura_mat.set_shader_parameter("kind", 1)
	_aura_mat.set_shader_parameter("pull", AURA_PULL)
	_aura_mat.render_priority = 1
	_spot_mat = ShaderMaterial.new()
	_spot_mat.shader = GLOW_SHADER
	_spot_mat.set_shader_parameter("kind", 0)
	_spot_mat.set_shader_parameter("pull", SPOT_PULL)
	_spot_mat.render_priority = 1
	_arc_mat = ShaderMaterial.new()
	_arc_mat.shader = ARC_SHADER
	_arc_mat.set_shader_parameter("tint", ARC_TINT)
	_arc_mat.set_shader_parameter("flicker", ARC_FLICKER)
	_arc_mat.set_shader_parameter("fade", 1.0)
	_arc_mat.render_priority = 2    # Blitze liegen über Schlauch und Kugel


## Rohr mit Halbkugel-Kappen entlang +Z, Kodierung siehe Kopf von plasma_lance.gdshader: VERTEX.xy Querschnitt, UV2.x Anteil der
## Länge, UV2.y Kappenversatz in Radien. Die Reihenfolge der Dreiecke ist gleichgültig (der Shader prüft die Rückseite selbst).
static func _build_tube_mesh() -> ArrayMesh:
	var rings: Array[Vector3] = []   # (Anteil der Länge, Kappenversatz, Querschnitt-Faktor)
	for i in CAP_RINGS + 1:          # Anfangskappe: Pol -> Äquator
		var phi := PI * 0.5 * (1.0 - float(i) / CAP_RINGS)
		rings.append(Vector3(0.0, -sin(phi), cos(phi)))
	for k in range(1, PIPE_RINGS):   # Körper (Anfangs- und Endring sind die Äquatoren der Kappen)
		rings.append(Vector3(float(k) / PIPE_RINGS, 0.0, 1.0))
	for i in CAP_RINGS + 1:          # Endkappe: Äquator -> Pol
		var phi := PI * 0.5 * float(i) / CAP_RINGS
		rings.append(Vector3(1.0, sin(phi), cos(phi)))
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uv2 := PackedVector2Array()
	var indices := PackedInt32Array()
	for ring: Vector3 in rings:
		for s in PIPE_SIDES + 1:
			var th := TAU * float(s) / PIPE_SIDES
			var c := Vector2(cos(th), sin(th))
			verts.append(Vector3(c.x * ring.z, c.y * ring.z, 0.0))
			normals.append(Vector3(c.x * ring.z, c.y * ring.z, ring.y).normalized())
			uv2.append(Vector2(ring.x, ring.y))
	var row := PIPE_SIDES + 1
	for r in rings.size() - 1:
		for s in PIPE_SIDES:
			var a := r * row + s
			var b := a + 1
			var c := a + row
			var d := c + 1
			indices.append_array(PackedInt32Array([a, c, b, b, c, d]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV2] = uv2
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	# Die echte Länge kommt erst im Vertex-Shader dazu: Culling-Box über die längste mögliche Strecke
	mesh.custom_aabb = AABB(Vector3(-2.0, -2.0, -2.0), Vector3(4.0, 4.0, PIPE_MAX_LENGTH + 4.0))
	return mesh


func _new_rig() -> Lance:
	var l := Lance.new()
	l.root = Node3D.new()
	l.root.name = "PlasmaLance"
	l.root.top_level = true
	add_child(l.root)
	l.orb = _quad_instance(_orb_mat)
	l.root.add_child(l.orb)
	l.aura = _quad_instance(_aura_mat)
	l.root.add_child(l.aura)
	l.spot = _quad_instance(_spot_mat)
	l.root.add_child(l.spot)
	l.arc_mesh = ImmediateMesh.new()
	l.arcs = MeshInstance3D.new()
	l.arcs.mesh = l.arc_mesh
	l.arcs.material_override = _arc_mat
	l.arcs.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	l.arcs.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	l.arcs.extra_cull_margin = 1.0
	l.arcs.top_level = true
	l.root.add_child(l.arcs)
	l.light = OmniLight3D.new()
	l.light.shadow_enabled = false
	l.light.omni_range = LIGHT_RANGE
	l.light.light_specular = LIGHT_SPECULAR
	l.light.light_volumetric_fog_energy = LIGHT_FOG
	l.light.top_level = true
	l.light.visible = false
	l.root.add_child(l.light)
	return l


func _quad_instance(mat: ShaderMaterial) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = _quad
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	mi.extra_cull_margin = 1.5   # die Scheibe dreht sich erst im Shader zur Kamera: die flache Box reicht fürs Culling nicht
	mi.top_level = true
	mi.visible = false
	return mi


## Schlauchstück k eines Aufbaus (mehr als eins nur bei Knicken).
func _tube(l: Lance, k: int) -> MeshInstance3D:
	while l.tubes.size() <= k:
		var mi := MeshInstance3D.new()
		mi.mesh = _tube_mesh
		mi.material_override = _tube_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		mi.top_level = true
		l.root.add_child(mi)
		mi.set_instance_shader_parameter("seed", l.seed)
		mi.set_instance_shader_parameter("tint", Vector3(l.color.r, l.color.g, l.color.b))
		l.tubes.append(mi)
	return l.tubes[k]


## Einen Aufbau für gun holen (aus dem Vorrat oder neu) und anmelden.
func _take(gun, stats: Dictionary) -> Lance:
	var l: Lance = _pool.pop_back() if not _pool.is_empty() else _new_rig()
	l.gun = gun
	l.stamp = _tick
	l.age = 0.0
	l.fading = false
	l.fade_t = 0.0
	l.seed = randf()
	l.width = float(stats.get("width", DEFAULT_WIDTH))
	l.color = stats.get("color", DEFAULT_COLOR)
	l.reached = false
	l.target = null
	l.aura_target = null
	l.aura_level = 0.0
	l.spot_level = 0.0
	l.arc_timer = 0.0
	l.arc_len = 0.0
	l.spark_timer = randf() * SPARK_TICK
	_dress(l)
	l.root.visible = true
	l.arcs.visible = false
	l.aura.visible = false
	l.spot.visible = false
	gun.lance = l.root
	_lances.append(l)
	return l


## Je Lanze feste Werte an die Teile (Phase, Farbe).
func _dress(l: Lance) -> void:
	for tube: MeshInstance3D in l.tubes:
		tube.set_instance_shader_parameter("seed", l.seed)
		tube.set_instance_shader_parameter("tint", Vector3(l.color.r, l.color.g, l.color.b))
	l.orb.set_instance_shader_parameter("seed", l.seed)
	l.orb.set_instance_shader_parameter("fade", 1.0)
	l.orb.visible = true
	l.aura.set_instance_shader_parameter("seed", l.seed)
	l.spot.set_instance_shader_parameter("seed", l.seed)
	l.light.light_color = l.color


func _lance_of(gun) -> Lance:
	var root = gun.lance
	if root == null or not is_instance_valid(root) or (root as Node).is_queued_for_deletion():
		return null
	for l: Lance in _lances:
		if l.root == root and not l.fading:
			return l
	return null


func _begin_fade(l: Lance) -> void:
	if l.fading:
		return
	l.fading = true
	l.fade_t = 0.0
	if l.gun != null and l.gun.lance == l.root:
		l.gun.lance = null
	l.gun = null
	l.target = null
	l.arcs.visible = false   # Blitze reißen sofort ab


## Erloschen: unsichtbar in den Vorrat (oder frei, wenn er voll ist).
func _park(l: Lance) -> void:
	l.gun = null
	l.target = null
	l.aura_target = null
	if l.arc_mesh != null:
		l.arc_mesh.clear_surfaces()
	if _pool.size() >= POOL:
		l.root.queue_free()
		return
	l.root.visible = false
	l.light.visible = false
	_pool.append(l)


# ==============================================================================
#  JE BILD
# ==============================================================================

## Schlauch, Kugel und Licht auf den Schussweg legen (aus update und während des Erlöschens).
func _pose(l: Lance) -> void:
	var pts := l.points
	var n := pts.size() - 1
	if n < 1:
		return
	var k_fade := clampf(l.fade_t / FADE_TIME, 0.0, 1.0) if l.fading else 0.0
	var shrink := 1.0 - k_fade * k_fade
	var radius := l.width * 0.5 * maxf(shrink, 0.02)
	var total := 0.0
	for k in n:
		total += pts[k].distance_to(pts[k + 1])
	l.total = total
	var shown := total if l.fading else minf(total, l.age * EXTEND_SPEED)
	l.reached = shown >= total - 0.001
	var offset := 0.0
	var used := 0
	for k in n:
		var a := pts[k]
		var b := pts[k + 1]
		var seg := a.distance_to(b)
		if seg < 0.001 or offset >= shown:
			offset += seg
			continue
		var vis := minf(seg, shown - offset)
		if k == n - 1 and l.struck and l.reached:
			vis = maxf(vis - END_INSET * radius, 0.02)   # die runde Kappe liegt auf der Fläche, nicht in ihr
		var tube := _tube(l, used)
		tube.global_transform = Transform3D(_frame((b - a) / seg), a)
		tube.set_instance_shader_parameter("seg_length", vis)
		tube.set_instance_shader_parameter("seg_offset", offset)
		tube.set_instance_shader_parameter("radius", radius)
		tube.set_instance_shader_parameter("fade", 1.0 - k_fade)
		tube.visible = true
		used += 1
		offset += seg
	for k in range(used, l.tubes.size()):
		l.tubes[k].visible = false
	# Kugel an der Mündung: bläht sich beim Abdrücken mit kleinem Überschwingen auf, fällt beim Loslassen mit dem Schlauch
	var first := pts[1] - pts[0]
	var d0 := first.normalized() if first.length_squared() > 0.000001 else l.end_dir
	var p := clampf(l.age / ORB_POP, 0.0, 1.0)
	var pop := smoothstep(0.0, 1.0, p) + 0.2 * sin(p * PI)
	var orb_d := l.width * ORB_SIZE * pop * shrink
	var center := pts[0] + d0 * ORB_AHEAD
	l.orb.global_transform = Transform3D(Basis.from_scale(Vector3.ONE * maxf(orb_d / ORB_EDGE, 0.01)), center)
	l.orb.set_instance_shader_parameter("fade", 1.0 - k_fade)
	l.light.global_position = center
	# Die Blitze hängen am letzten Abschnitt und drehen mit ihm
	if l.arcs.visible:
		l.arcs.global_transform = _arc_frame(l)


## Ziel-Effekte, Blitze und Funken (aus _process, einmal je Bild).
func _animate(l: Lance, delta: float, eye: Vector3) -> void:
	var live := not l.fading and l.reached
	# AURA um die getroffene Figur: folgt ihr, auch beim Ausblenden
	var on_walker: bool = live and l.target != null and is_instance_valid(l.target)
	if on_walker:
		l.aura_target = l.target
	l.aura_level = move_toward(l.aura_level, 1.0 if on_walker else 0.0, delta / (AURA_RISE if on_walker else AURA_FALL))
	if l.aura_level > 0.001:
		var w = l.aura_target
		if w != null and is_instance_valid(w) and (w as Node).is_inside_tree():
			var height: float = float(w.get("body_height")) if w.get("body_height") != null else 1.8
			var lying: bool = w.get("is_down") == true or w.get("is_dead") == true
			var feet: Vector3 = (w as Node3D).global_position
			l.aura_pos = feet + Vector3.UP * (0.35 if lying else height * 0.52)
			l.aura_size = Vector2(AURA_WIDTH * 1.35, 0.95) if lying else Vector2(AURA_WIDTH, height * AURA_HEIGHT)
		l.aura.global_transform = Transform3D(Basis.from_scale(Vector3(l.aura_size.x, l.aura_size.y, 1.0)), l.aura_pos)
		l.aura.set_instance_shader_parameter("level", l.aura_level)
		l.aura.visible = true
	else:
		l.aura.visible = false
		l.aura_target = null
	# GLUTFLECK auf Wand, Boden, Auto, Objekt
	var on_surface := live and l.struck and l.target == null
	l.spot_level = move_toward(l.spot_level, 1.0 if on_surface else 0.0, delta / (SPOT_RISE if on_surface else SPOT_FALL))
	if l.spot_level > 0.001:
		if on_surface:
			var size := l.width * SPOT_SIZE
			l.spot.global_transform = Transform3D(Basis.from_scale(Vector3(size, size, 1.0)),
				l.end_point + l.normal * 0.06 + _spot_lift(l, eye, size))
		l.spot.set_instance_shader_parameter("level", l.spot_level * (1.0 - (clampf(l.fade_t / FADE_TIME, 0.0, 1.0) if l.fading else 0.0)))
		l.spot.visible = true
	else:
		l.spot.visible = false
	# FUNKEN aus dem Einschlag-Pool
	var near := eye.distance_squared_to(l.end_point)
	if live and l.struck and near < SPARK_FAR * SPARK_FAR and _combat != null and _combat.impacts != null:
		l.spark_timer -= delta
		if l.spark_timer <= 0.0:
			l.spark_timer = SPARK_TICK * randf_range(0.7, 1.3)
			var count := randi_range(SPARK_COUNT.x, SPARK_COUNT.y)
			if l.target != null:
				count = maxi(count - 1, 1)   # an einer Figur knistert es mehr, als dass es spritzt
			var out: Vector3 = l.normal if l.target == null else -l.end_dir
			_combat.impacts.sparks(l.end_point, out, count, SPARK_TINT)
	# BLITZE: alle ARC_TICK neu, sofort, wenn das Strahlende springt
	if live and not l.swallowed and near < ARC_FAR * ARC_FAR and l.total > 0.5:
		l.arc_timer -= delta
		var length := l.end_point.distance_to(l.points[l.points.size() - 2])
		if l.arc_timer <= 0.0 or absf(length - l.arc_len) > ARC_REBUILD_JUMP:
			l.arc_timer = randf_range(ARC_TICK.x, ARC_TICK.y)
			_build_arcs(l, eye)
		l.arcs.global_transform = _arc_frame(l)
		l.arcs.visible = true
	else:
		l.arcs.visible = false


## Der Glutfleck ist eine zur Kamera gedrehte Scheibe. Auf dem Boden (oder einer Wand) ragte ihre untere Hälfte in die Fläche, und der
## Tiefentest schnitt den Hof mit einer harten waagerechten Kante ab (Probelauf im Fenster 2026-10-19, Boden bei 40° Neigung). Darum
## so weit zur Kamera vorziehen, dass der sichtbare Hof (SPOT_VISIBLE des Halbmessers) ganz vor der Fläche liegt – entlang der
## Sichtlinie, also ohne dass der Fleck auf dem Bild wandert. Der Shader zieht schon SPOT_PULL vor; hier nur der Rest.
## Rechnung: Die Scheibe steht senkrecht zur Kamera-Achse k (plasma_glow.gdshader: INV_VIEW_MATRIX[2]) und reicht um
## R·sqrt(1 − (k·n)²) unter ihre Mitte; ihre Mitte liegt 0,06 + SPOT_PULL·(k·n) + Zug·(e·n) vor der Fläche (e = Richtung zum Auge).
func _spot_lift(l: Lance, eye: Vector3, size: float) -> Vector3:
	var to_eye := eye - l.end_point
	if to_eye.length_squared() < 0.0001 or l.normal.length_squared() < 0.0001:
		return Vector3.ZERO
	to_eye = to_eye.normalized()
	var n := l.normal.normalized()
	var en := to_eye.dot(n)
	if en <= 0.05:
		return Vector3.ZERO   # Fläche von der Kamera abgewandt: der Fleck ist ohnehin verdeckt
	var axis := to_eye
	var cam: Camera3D = _combat._camera if _combat != null else null
	if cam != null and is_instance_valid(cam) and cam.is_inside_tree():
		axis = cam.global_transform.basis.z.normalized()
	var kn := axis.dot(n)
	var reach := size * 0.5 * SPOT_VISIBLE * sqrt(maxf(1.0 - kn * kn, 0.0))
	var need := (reach - 0.06 - SPOT_PULL * maxf(kn, 0.0)) / maxf(en, 0.3)
	return to_eye * clampf(need, 0.0, SPOT_LIFT_MAX)


## Licht nur für die MAX_LIGHTS Lanzen, die der Kamera am nächsten sind.
func _assign_lights(eye: Vector3) -> void:
	var order: Array = []
	for l: Lance in _lances:
		if l.points.size() > 0:
			order.append([l.points[0].distance_squared_to(eye), l])
	order.sort_custom(func(x: Array, y: Array) -> bool: return float(x[0]) < float(y[0]))
	for i in order.size():
		var l: Lance = order[i][1]
		var on := i < MAX_LIGHTS
		l.light.visible = on
		if on:
			var k_fade := clampf(l.fade_t / FADE_TIME, 0.0, 1.0) if l.fading else 0.0
			var p := clampf(l.age / ORB_POP, 0.0, 1.0)
			var flicker := 1.0 + 0.08 * sin(l.age * 31.0 + l.seed * 9.0) + 0.05 * sin(l.age * 73.0)
			l.light.light_energy = LIGHT_ENERGY * flicker * p * (1.0 - k_fade)


# ==============================================================================
#  BLITZE
# ==============================================================================

## Fächer und Ziel-Bögen neu würfeln. Gebaut in Weltkoordinaten, gespeichert im Rahmen des letzten Abschnitts (_arc_frame) –
## so folgen sie dem Strahl bis zum nächsten Neubau.
func _build_arcs(l: Lance, eye: Vector3) -> void:
	var m := l.arc_mesh
	m.clear_surfaces()
	l.arc_open = false
	var n := l.points.size() - 1
	if n < 1:
		return
	var a := l.points[n - 1]
	var b := l.end_point
	var length := a.distance_to(b)
	l.arc_len = length
	if length < 0.4:
		return
	var frame := _arc_frame(l)
	var inv := frame.affine_inverse()
	var eye_l := inv * eye
	var d := frame.basis.z
	var side := frame.basis.x
	var up := frame.basis.y
	var r := l.width * 0.5
	# Bodenhöhe der Fächeräste: der Boden am Einschlag, sonst die Füße des Schützen, nie tiefer als FAN_DROP unter dem Strahlende
	var floor_y := b.y - FAN_DROP
	if l.struck and l.target == null and l.normal.y > 0.7:
		floor_y = b.y
	elif l.ground_y < b.y - 0.05 and l.ground_y > floor_y:
		floor_y = l.ground_y
	var body: bool = l.target != null and is_instance_valid(l.target) and l.aura_level > 0.0
	var wall: bool = l.struck and l.target == null   # Fläche getroffen: die Äste enden VOR ihr, nicht in ihr
	# Aus der Ferne nicht dünner als ARC_MIN_PER_M je Meter Abstand (sonst zerfällt die Linie im Dithering zu Punkten)
	var width := maxf(ARC_WIDTH, eye.distance_to(b) * ARC_MIN_PER_M)
	# FÄCHER: vom vorderen Strahlstück (meist von unten/seitlich des Schlauchs) zu Punkten um das Strahlende
	var zone := minf(length * 0.55, FAN_ZONE)
	var on_body := 0
	var goals: Array[Vector3] = []
	for i in FAN_BOLTS:
		var s := length - randf() * zone
		var ang := randf_range(-PI * 0.92, PI * 0.25)
		var start := a + d * s + (side * cos(ang) + up * sin(ang)) * r * 0.85
		var goal: Vector3
		if body and on_body < FAN_ON_BODY and randf() < 0.5:
			goal = l.aura_pos + side * randf_range(-0.3, 0.3) + Vector3.UP * randf_range(-0.6, 0.5) * l.aura_size.y * 0.5
			on_body += 1
		else:
			goal = b + d * randf_range(-1.6 if wall else -0.8, 0.0 if wall else 1.2) + side * randf_range(-FAN_SPREAD, FAN_SPREAD)
			goal.y = lerpf(floor_y + 0.04, b.y + 0.3, pow(randf(), 1.6))
			if wall:
				goal = _in_front(goal, b, l.normal)
		var path := _zigzag(start, goal, 0.18 + 0.07 * start.distance_to(goal))
		_strip(l, path, width, inv, eye_l)
		goals.append(goal)
		if randf() < 0.8 and path.size() > 3:
			var node := 1 + randi() % (path.size() - 2)
			var tip: Vector3 = path[node] + _flat_dir() * randf_range(0.5, 1.4) + (goal - start) * 0.15
			tip.y = maxf(tip.y - randf_range(0.0, 0.6), floor_y + 0.04)
			if wall:
				tip = _in_front(tip, b, l.normal)
			_strip(l, _zigzag(path[node], tip, 0.15), width * 0.65, inv, eye_l)
	# NETZ (Nutzer-Vorlage 2026-10-19: im Original spannt sich zwischen Strahlende und Ziel ein dichtes Geflecht aus Zickzacklinien,
	# keine Einzelblitze): benachbarte Astenden querverbinden, die Linien kreuzen sich
	for i in goals.size() - 1:
		if randf() < WEB_LINKS:
			_strip(l, _zigzag(goals[i], goals[i + 1], 0.2), width * 0.6, inv, eye_l)
	# BÖGEN um die getroffene Figur, zur Kamera hin versetzt (sonst lägen sie hinter dem Körper)
	if body:
		var to_eye := eye - l.aura_pos
		to_eye.y = 0.0
		to_eye = to_eye.normalized() if to_eye.length_squared() > 0.0001 else Vector3.BACK
		var across := Vector3.UP.cross(to_eye).normalized()
		for i in WRAP_ARCS:
			var th := randf() * TAU
			var around := l.aura_pos + across * cos(th) * l.aura_size.x * 0.38 \
				+ Vector3.UP * sin(th) * l.aura_size.y * 0.38 + to_eye * 0.25
			_strip(l, _zigzag(b, around, 0.14), width * 0.8, inv, eye_l)
	if l.arc_open:
		m.surface_end()
		l.arc_open = false


## Rahmen des letzten Abschnitts: Ursprung an seinem Anfang, +Z entlang des Strahls.
func _arc_frame(l: Lance) -> Transform3D:
	var n := l.points.size() - 1
	return Transform3D(_frame(l.end_dir), l.points[maxi(n - 1, 0)])


## Zickzack-Pfad: wenige Stützpunkte, jeder deutlich quer versetzt (wie fx._bolt_path, nur kürzer und dichter); der Ausschlag läuft
## zu beiden Enden aus, damit Anfang und Ziel genau sitzen.
static func _zigzag(from: Vector3, to: Vector3, kink: float) -> PackedVector3Array:
	var path := PackedVector3Array([from])
	var along := to - from
	var length := along.length()
	if length < 0.05:
		path.append(to)
		return path
	var axis := along / length
	var side := axis.cross(Vector3.UP)
	if side.length_squared() < 0.01:
		side = axis.cross(Vector3.RIGHT)
	side = side.normalized()
	var other := axis.cross(side).normalized()
	var steps := clampi(int(length / 0.55), 3, 9)
	for i in range(1, steps):
		var t := (float(i) + randf_range(-0.3, 0.3)) / float(steps)
		var taper := sin(t * PI) * (1.0 - 0.3 * t) + 0.15
		var offset := side * randf_range(-1.0, 1.0) + other * randf_range(-0.6, 0.6)
		path.append(from + along * t + offset * kink * taper)
	path.append(to)
	return path


## Punkt p vor die getroffene Fläche (Ebene durch point mit normal) schieben: Ein Ast, der in der Wand endet, wäre unsichtbar.
static func _in_front(p: Vector3, point: Vector3, normal: Vector3) -> Vector3:
	if normal.length_squared() < 0.0001:
		return p
	var n := normal.normalized()
	var depth := (p - point).dot(n)
	return p + n * (0.05 - depth) if depth < 0.05 else p


static func _flat_dir() -> Vector3:
	var a := randf() * TAU
	return Vector3(cos(a), 0.0, sin(a))


## Einen Pfad als zur Kamera gedrehte Bänder ins ImmediateMesh (Punkte in Welt, gespeichert im Rahmen inv). Die Fläche beginnt
## erst mit dem ersten Band – ein ImmediateMesh ohne Eckpunkte meldet beim surface_end einen Fehler.
func _strip(l: Lance, path: PackedVector3Array, width: float, inv: Transform3D, eye_l: Vector3) -> void:
	var m := l.arc_mesh
	for i in path.size() - 1:
		var a: Vector3 = inv * path[i]
		var b: Vector3 = inv * path[i + 1]
		var along := b - a
		if along.length_squared() < 0.000001:
			continue
		var across := along.cross(eye_l - (a + b) * 0.5)
		if across.length_squared() < 1e-10:
			continue
		across = across.normalized() * width * 0.5
		if not l.arc_open:
			m.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
			m.surface_set_color(ARC_COLOR)   # gilt für alle folgenden Eckpunkte
			l.arc_open = true
		m.surface_set_uv(Vector2(0.0, 0.0))
		m.surface_add_vertex(a - across)
		m.surface_set_uv(Vector2(0.0, 1.0))
		m.surface_add_vertex(b - across)
		m.surface_set_uv(Vector2(1.0, 1.0))
		m.surface_add_vertex(b + across)
		m.surface_set_uv(Vector2(0.0, 0.0))
		m.surface_add_vertex(a - across)
		m.surface_set_uv(Vector2(1.0, 1.0))
		m.surface_add_vertex(b + across)
		m.surface_set_uv(Vector2(1.0, 0.0))
		m.surface_add_vertex(a + across)


# ==============================================================================
#  HILFEN
# ==============================================================================

## Rechtshändige Basis mit +Z entlang dir und +Y möglichst nach oben (x = oben × z, y = z × x).
static func _frame(dir: Vector3) -> Basis:
	var z := dir.normalized() if dir.length_squared() > 0.000001 else Vector3.FORWARD
	var x := Vector3.UP.cross(z)
	if x.length_squared() < 0.0001:
		x = Vector3.BACK.cross(z)   # senkrechter Strahl: UP taugt nicht als Bezug
	x = x.normalized()
	var y := z.cross(x)
	return Basis(x, y, z)


## Kamerastelle: die echte Kamera aus combat (steckt im SubViewport – get_viewport().get_camera_3d() ist hier null), sonst die von
## fire_director gemeldete.
func _eye() -> Vector3:
	var cam: Camera3D = _combat._camera if _combat != null else null
	if cam != null and is_instance_valid(cam) and cam.is_inside_tree():
		return cam.global_position
	if Fx.eye_position.is_finite():
		return Fx.eye_position
	return Vector3(0.0, 60.0, 40.0)
