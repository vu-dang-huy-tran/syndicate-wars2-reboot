extends RefCounted
## conversion_fx.gd – "Neural Override": der Bekehrungs-Effekt des Persuadertrons.
## Der Chip übernimmt das Gehirn, und Licht flutet den Körper von innen. Ablauf (DURATION = 1,8 s):
##   0,00–0,25  AUFSCHALTEN: knisternder blauweißer Bogen vom Emitter an die Schläfe (zwei kurze Blitze statt einem –
##              ein einzelner liest sich als Schuss, zwei hintereinander als Knistern), an der Schläfe fällt eine
##              kleine Leuchtkugel in sich zusammen: der Chip wird "injiziert".
##   0,18–0,45  ZÜNDEN: ein weißglühender Punkt in der Brust, der durch den Körper scheint; ein weiches blaues Licht
##              in der Brust brennt die ganze Show über und beleuchtet Boden und Agent.
##   0,45–1,25  AUSBREITEN: eine dünne weiße Front läuft von der Brust nach außen bis in Hände, Füße und Kopf.
##              Dahinter tiefblau mit pulsierenden Adern, davor noch die normale Figur. CUBIC/EASE_IN: erst lange
##              in der Brust sammeln, dann nach außen schnappen (Gedächtnis look-lighting-pipeline: die Kurve macht
##              die Animation – mit EASE_OUT wäre die Front sofort draußen und läge den Rest nur herum).
##   ~1,25      HÖHEPUNKT: der ganze Körper kurz blauweiß; Bodenring, aufsteigende Funken, Energieschale,
##              Lichtblitz und eine leichte Druckwellen-Linse.
##   1,25–1,80  ABKLINGEN: das Weiß vergeht, das Blau zieht sich von Händen und Füßen in die Brust zurück und
##              verlischt dort. Danach sieht die Figur aus wie vorher: Das Leuchten gibt es NUR einmal beim Bekehren
##              (Wunsch des Spielers – eine Dauer-Markierung auf Rumpf und Kopf war zuerst drin und flog wieder raus).
##
## Aufrufer: combat.persuade_now() (start, parent = combat wie bei jedem Fx-Aufruf), pedestrian.persuade(null) und
## der Tod der Figur (clear), main.gd (prewarm). Den Stillstand der Figur während HOLD_TIME regelt pedestrian.gd
## über convert_time – hier wird nur gezeichnet.
##
## WARUM EIN material_overlay UND EIN EIGENES MATERIAL JE FIGUR: Die Figuren-Materialien sind geteilt und gecacht,
## jede Änderung daran ließe alle Figuren derselben Farbe mitleuchten (siehe Kopf von convert_glow.gdshader).
## Je Bekehrung entsteht EIN ShaderMaterial mit schlichten Uniforms, das alle Teile der Figur teilen; am Ende der
## Show nimmt clear() es wieder ab.
##
## KOSTEN: Ein Overlay ist je Mesh ein zweiter Draw Call – nur während der 1,8 s, auf den ~24 sichtbaren Teilen.
## Danach kostet ein Gefolgsmann nichts mehr zusätzlich.
##
## ROBUSTHEIT: Der Tween hängt an der Figur (stirbt mit ihr), clear() ist jederzeit ein sicherer Leerlauf, jeder
## Schritt prüft Gültigkeit und Tod (stirbt die Figur mitten in der Show und niemand ruft clear(), räumt der
## nächste Schritt selbst ab – keine leuchtende Leiche und keine leuchtenden Gibs).
## Sichtmodi (vision_modes.gd) legen ihre Wärme-Markierung ebenfalls als Overlay auf und setzen sie beim
## Zurückschalten auf null. Schaltet der Spieler MITTEN in der Show hin und her, soll das Leuchten weiterlaufen:
## Darum trägt jedes Mesh, das ein Overlay von hier bekommt, die Meta META_BASE; vision_modes stellt genau dieses
## Material wieder her, und clear() nimmt die Meta am Ende wieder ab.

const Fx = preload("res://scripts/combat/fx.gd")
const FigureMeshes = preload("res://scripts/characters/figure_meshes.gd")
const SHADER := preload("res://shaders/convert_glow.gdshader")

const DURATION := 1.8     # Länge der ganzen Show in Sekunden
const HOLD_TIME := 1.4    # so lange steht die Figur mit erhobenen Armen still (pedestrian.convert_time)

# --- Zeitplan (Sekunden ab start) ------------------------------------------------------------------------
const ARC_REPEAT_AT := 0.11   # zweiter, kürzerer Bogen: aus einem Blitz wird ein Knistern
const IGNITE_AT := 0.18       # Glutpunkt in der Brust beginnt ...
const IGNITE_FULL := 0.45     # ... und ist voll da
const SPREAD_AT := 0.45       # Front beginnt zu laufen
const PEAK_AT := 1.25         # Front ist durch, Höhepunkt
const FLARE_RISE := 0.08      # so schnell wird der Körper am Höhepunkt blauweiß (kurz vorher – der Knall sitzt AUF dem Weiß)
const FLARE_FALL := 0.3       # ... und so lange klingt es ab (quadratisch: erst schnell, dann auslaufend)
const IGNITE_FADE := 0.35     # so lange verlischt der Glutpunkt nach dem Höhepunkt
const EDGE_OUT := 0.08        # die weiße Front verlischt nach dem Höhepunkt (beim Zurückweichen gibt es keine Front)
const RECEDE_AT := 1.3        # das Blau zieht sich in die Brust zurück ...
const RECEDE_TO := 0.25       # ... bis auf diesen Anteil des Wegs (etwa der Rumpf)
const FADE_AT := 1.4          # ab hier blendet das Leuchten ganz aus (bei DURATION ist es weg)

# --- Körpermaße als Anteil von body_height -----------------------------------------------------------------
const CORE_HEIGHT := 0.62     # Brustbein: von hier breitet sich das Licht aus (1,12 m bei 1,8 m)
const TEMPLE_HEIGHT := 0.925  # Schläfe: Ziel des Bogens (Kopfmitte liegt bei 1,67 m)
## Weg der Front: von der Brust bis zur fernsten Stelle. Fußspitzen liegen ~1,1 m unter dem Brustbein, die
## erhobenen Hände (hands_up, Schulter 2,7 rad) ~1,0 m darüber – 0,64 Körperhöhen deckt beides.
const REACH := 0.64

# --- Farben der Begleiteffekte (fx.gd: Bänder werden x6, Ringe x4, Funken x6–8 hochgezogen) ---------------
const ARC_COLOR := Color(0.32, 0.58, 1.0)      # Bogen: Blau dominiert, der Kern brennt durch die x6 weiß aus
const INJECT_COLOR := Color(0.5, 0.8, 1.0)     # implodierende Kugel und Knisterfunken an der Schläfe
const LIGHT_COLOR := Color(0.35, 0.6, 1.0)     # Licht in der Brust
const BURST_COLOR := Color(0.55, 0.8, 1.0)     # Höhepunkt: Blitz, Schale, aufsteigende Funken
const RING_COLOR := Color(0.3, 0.6, 1.0)       # Bodenring

## Licht in der Brust: klein halten (Gedächtnis: ein großes Einschlaglicht brennt einen weißen Teller auf den
## nassen Asphalt, in dem der Effekt verschwindet). Es soll Boden und Agent anfärben, nicht die Szene.
const LIGHT_ENERGY := 2.2
const LIGHT_RANGE := 4.5
const BURST_ENERGY := 5.0
const BURST_RANGE := 6.5

# --- Meta-Schlüssel ---------------------------------------------------------------------------------------
const META_MESHES := "convert_meshes"   # an der Figur: alle Meshes, die ein Overlay von hier bekommen haben
const META_MATS := "convert_mat"        # an der Figur: [Material der Show]
const META_TWEEN := "convert_tween"     # an der Figur: laufende Show
const META_BASE := "base_overlay"       # am Mesh: Overlay, das vision_modes.gd nach Röntgen/Infrarot wiederherstellt

const PROBE_POS := Vector3(0.0, -80.0, 0.0)   # Aufwärmen unter der Stadt wie fx.prewarm / destruction._prewarm


## Spielt die ganze Bekehrung ab. parent: Knoten für die Begleiteffekte (combat); target: die Figur;
## source: Weltposition des Emitters (Mündung des Agenten).
static func start(parent: Node, target: Node3D, source: Vector3) -> void:
	if target == null or not is_instance_valid(target) or not target.is_inside_tree() or _is_dead(target):
		return
	clear(target)   # erneute Bekehrung derselben Figur: den alten Zustand sauber abräumen, nicht stapeln
	var h := _height(target)
	var host := _host(parent, target)

	# 1) AUFSCHALTEN – sofort. Der Bogen ist die Ursache, alles am Körper die Wirkung.
	if host != null:
		var temple := target.global_position + Vector3.UP * h * TEMPLE_HEIGHT
		Fx.lightning(host, source, temple, ARC_COLOR, 0.24, 2, 0.06)
		# Implosion: 0,34 m -> 3 cm in einem Drittel der Zeit (EXPO/EASE_OUT in fx.sphere – schnappt zu), danach
		# glimmt der winzige Rest aus. Hoher Kernanteil, damit es ein Lichtpunkt wird und keine Seifenblase.
		Fx.sphere(host, temple, 0.34, 0.03, INJECT_COLOR, 0.32, 2.4, 0.9)
		Fx.sparks(host, temple, INJECT_COLOR, 6, 1.6)

	# 2) Körper vorbereiten: Overlays auf alle sichtbaren, schattenwerfenden Teile (ohne Waffe).
	var all: Array = []
	_collect(target, all)
	var mat := _material(h)
	for item in all:
		var mesh := item as MeshInstance3D
		mesh.set_meta(META_BASE, mat)
		# Liegt schon ein fremdes Overlay darauf (Wärme-Markierung im Röntgen-/Infrarotmodus), bleibt es: Die
		# Figur soll dort als Wärme erscheinen. vision_modes legt beim Zurückschalten META_BASE auf.
		if mesh.material_overlay == null:
			mesh.material_overlay = mat
	target.set_meta(META_MESHES, all)
	target.set_meta(META_MATS, [mat])
	_step(0.0, target, mat, h)

	# 3) Zeitplan. Ein Tween AN DER FIGUR: wird sie freigegeben, stirbt die Show mit (kein Zugriff auf Freigegebenes).
	# Ein einziger linearer tween_method für die Uniforms – die Kurven rechnet _step selbst, damit alle Spuren
	# (Glut, Front, Weiß, Abklingen) an einer Uhr hängen und nicht auseinanderlaufen können.
	var tween := target.create_tween().set_parallel(true)
	tween.tween_method(func(t: float) -> void: _step(t, target, mat, h), 0.0, DURATION, DURATION)
	tween.tween_callback(func() -> void: _arc_again(host, source, target, h)).set_delay(ARC_REPEAT_AT)
	tween.tween_callback(func() -> void: _ignite(host, target, h)).set_delay(IGNITE_AT)
	tween.tween_callback(func() -> void: _burst(host, target, h)).set_delay(PEAK_AT)
	# Ende der Show: Das Leuchten ist bei DURATION auf 0 (level) – jetzt die Overlays ganz abnehmen, sonst kostete
	# jeder Gefolgsmann weiter ~24 unsichtbare Draw Calls.
	tween.chain().tween_callback(func() -> void: clear(target))
	target.set_meta(META_TWEEN, tween)


## Nimmt das Leuchten von der Figur und hält die Show an. Jederzeit sicher: auf einer nie bekehrten Figur,
## doppelt, mitten in der Show, am Ende der Show, mit schon freigegebenen Teilen (Gibs, Ragdoll).
static func clear(walker: Node3D) -> void:
	if walker == null or not is_instance_valid(walker):
		return
	if walker.has_meta(META_TWEEN):
		var running = walker.get_meta(META_TWEEN)
		if running is Tween and (running as Tween).is_valid():
			(running as Tween).kill()
		walker.remove_meta(META_TWEEN)
	var mats: Array = []
	if walker.has_meta(META_MATS):
		var stored_mats = walker.get_meta(META_MATS)
		if stored_mats is Array:
			mats = stored_mats
		walker.remove_meta(META_MATS)
	if walker.has_meta(META_MESHES):
		var stored_meshes = walker.get_meta(META_MESHES)
		if stored_meshes is Array:
			for item in stored_meshes:
				if not is_instance_valid(item) or not (item is MeshInstance3D):
					continue
				var mesh := item as MeshInstance3D
				# Nur UNSERE Overlays entfernen: Liegt gerade die Wärme-Markierung eines Sichtmodus darauf, bleibt
				# sie; ohne META_BASE setzt vision_modes sie beim Zurückschalten auf null.
				if mesh.has_meta(META_BASE) and mats.has(mesh.get_meta(META_BASE)):
					mesh.remove_meta(META_BASE)
				if mesh.material_overlay != null and mats.has(mesh.material_overlay):
					mesh.material_overlay = null
		walker.remove_meta(META_MESHES)


## Übersetzt den Shader beim Start, sonst ruckelt die erste Bekehrung eines Spiels. Die Sonde ist ein echtes
## Figuren-Mesh (Kopf): dasselbe Vertex-Format (nur Position + Normale) wie später an der Figur.
## Dazu die Druckwellen-Linse des Höhepunkts – die wärmt sonst niemand vor (fx.prewarm lässt sie aus).
static func prewarm(parent: Node) -> void:
	if parent == null or not is_instance_valid(parent):
		return
	var mat := _material(1.8)
	_apply(mat, PROBE_POS + Vector3.UP, 0.5, 1.0, 1.0, 0.5, 1.0)
	var probe := MeshInstance3D.new()
	probe.name = "ConversionFxProbe"
	probe.mesh = FigureMeshes.head()
	probe.material_override = mat
	probe.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	probe.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	probe.top_level = true   # Position gilt in Weltkoordinaten, auch wenn parent kein Node3D ist
	probe.position = PROBE_POS
	parent.add_child(probe)
	var tween := probe.create_tween()
	tween.tween_interval(0.5)
	tween.tween_callback(probe.queue_free)
	if parent is Node3D and parent.is_inside_tree():
		Fx.shock_lens(parent as Node3D, PROBE_POS, 1.0, 0.25, 0.0)


# ==============================================================================
#  ABLAUF
# ==============================================================================

## Ein Schritt der Uhr t (Sekunden): alle Kurven an einer Stelle. Läuft je Bild, solange die Show läuft.
static func _step(t: float, target: Node3D, mat: ShaderMaterial, h: float) -> void:
	if not is_instance_valid(target):
		return
	if _is_dead(target):
		clear(target)   # Selbstschutz, falls der Tod nicht über clear() lief
		return
	# Glutpunkt: zündet schnell (Smoothstep), hält bis zum Höhepunkt, verlischt danach.
	var ignite := _smooth01((t - IGNITE_AT) / (IGNITE_FULL - IGNITE_AT))
	ignite *= 1.0 - _smooth01((t - PEAK_AT) / IGNITE_FADE)
	# Front: CUBIC/EASE_IN – lange in der Brust sammeln, dann nach außen schnappen. Beim Abklingen zieht sich das
	# Blau zur Brust zurück, Hände und Füße werden zuerst wieder normal, der Rumpf zuletzt.
	var progress := 0.0
	if t >= SPREAD_AT:
		var u := clampf((t - SPREAD_AT) / (PEAK_AT - SPREAD_AT), 0.0, 1.0)
		progress = u * u * u
	progress -= (1.0 - RECEDE_TO) * _smooth01((t - RECEDE_AT) / (DURATION - RECEDE_AT))
	# Weiße Front: kurz vor dem Loslaufen einblenden, nach dem Höhepunkt aus.
	var edge := _smooth01((t - (SPREAD_AT - 0.05)) / 0.1) * (1.0 - _smooth01((t - PEAK_AT) / EDGE_OUT))
	# Weiß am Höhepunkt: kurzer Anstieg, quadratischer Abfall (erst schnell, dann auslaufend).
	var flare := 0.0
	if t < PEAK_AT:
		flare = _smooth01((t - (PEAK_AT - FLARE_RISE)) / FLARE_RISE)
	else:
		var fall := 1.0 - clampf((t - PEAK_AT) / FLARE_FALL, 0.0, 1.0)
		flare = fall * fall
	var level := 1.0 - _smooth01((t - FADE_AT) / (DURATION - FADE_AT))
	# Brustmitte JEDEN Schritt neu: Die Figur kann sich bewegen (Stoß, Rückstoß, sie läuft nach HOLD_TIME los).
	var core := target.global_position + Vector3.UP * h * CORE_HEIGHT
	_apply(mat, core, progress, ignite, edge, flare, level)


static func _apply(mat: ShaderMaterial, core: Vector3, progress: float, ignite: float, edge: float, flare: float,
		level: float) -> void:
	mat.set_shader_parameter("core", core)
	mat.set_shader_parameter("progress", progress)
	mat.set_shader_parameter("ignite", ignite)
	mat.set_shader_parameter("edge_gain", edge)
	mat.set_shader_parameter("flare", flare)
	mat.set_shader_parameter("level", level)


## Zweiter, kürzerer Bogen mit neuem Zacken-Verlauf (fx.lightning würfelt jedes Mal neu): das Knistern.
static func _arc_again(host: Node3D, source: Vector3, target: Node3D, h: float) -> void:
	if not _usable(host) or not _alive(target):
		return
	Fx.lightning(host, source, target.global_position + Vector3.UP * h * TEMPLE_HEIGHT, ARC_COLOR, 0.16, 1, 0.05)


## Zünden: weiches blaues Licht in der Brust, das bis zum Ende der Show brennt. fx.flash blendet mit EASE_IN aus,
## hält also lange und fällt erst am Ende – das passt zum Ablauf. Über dem Lichterbudget (10) tut flash still
## nichts; den Effekt trägt dann allein der Körper-Shader, und genau dafür ist er gebaut.
static func _ignite(host: Node3D, target: Node3D, h: float) -> void:
	if not _usable(host) or not _alive(target):
		return
	var chest := target.global_position + Vector3.UP * h * CORE_HEIGHT
	Fx.flash(host, chest, LIGHT_COLOR, LIGHT_ENERGY, LIGHT_RANGE, DURATION - IGNITE_AT - 0.2)


## Höhepunkt: Licht, Bodenring, Energieschale, Druckwellen-Linse, aufsteigende Funken.
## Additives wird mit wachsender Fläche SCHWÄCHER (Gedächtnis): der Ring ist schmal (8 % des Radius), die Schale
## hat keinen Kern (nur Fresnel-Rand, Stärke 1,0), damit die Figur darin sichtbar bleibt.
static func _burst(host: Node3D, target: Node3D, h: float) -> void:
	if not _usable(host) or not _alive(target):
		return
	var feet := target.global_position
	var chest := feet + Vector3.UP * h * CORE_HEIGHT
	Fx.flash(host, chest, BURST_COLOR, BURST_ENERGY, BURST_RANGE, 0.5)
	Fx.ring(host, feet, 0.3, 2.2, RING_COLOR, 0.6, 0.08)
	Fx.sphere(host, chest, 0.4, 1.3, BURST_COLOR, 0.45, 1.0, 0.0)
	Fx.shock_lens(host, chest, 3.2, 0.45, 0.07)
	Fx.heal_particles(target, BURST_COLOR)   # hängt an der Figur: die Funken steigen mit ihr, sterben mit ihr


# ==============================================================================
#  BAUSTEINE
# ==============================================================================

static func _material(h: float) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	mat.set_shader_parameter("reach", h * REACH)
	return mat


## Alle sichtbaren, schattenwerfenden Meshes unter node – wie vision_modes._mark. Ausgelassen werden:
##   - die Waffe ("Weapon_<id>" aus weapon_model.gd, gezogen hängt sie IM Unterarm): Sie bleibt Metall, und eine
##     später aufgehobene Waffe wäre ohnehin nicht in der Liste;
##   - Leuchtteile ohne Schatten (Augen, Visier, Leuchtstreifen, Handy) – die leuchten schon selbst;
##   - Unsichtbares samt Unterbaum (ausgeblendete Mantelschöße, verstecktes Handy): kostete nur Draw Calls.
static func _collect(node: Node, out: Array) -> void:
	for child in node.get_children():
		if String(child.name).begins_with("Weapon_"):
			continue
		if child is Node3D and not (child as Node3D).visible:
			continue
		if child is MeshInstance3D:
			var mesh := child as MeshInstance3D
			if mesh.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
				out.append(mesh)
		_collect(child, out)


static func _height(target: Node3D) -> float:
	var value = target.get("body_height")
	if value is float and value > 0.1:
		return value
	return 1.8


static func _is_dead(target: Node3D) -> bool:
	var value = target.get("is_dead")
	return value is bool and value


static func _alive(target: Node3D) -> bool:
	return is_instance_valid(target) and target.is_inside_tree() and not _is_dead(target)


static func _usable(host: Node3D) -> bool:
	return host != null and is_instance_valid(host) and host.is_inside_tree()


## Knoten für die Begleiteffekte: der übergebene parent (combat), sonst der Elternknoten der Figur. Alle fx-Teile
## stehen top_level in Weltkoordinaten, der Elternknoten bestimmt nur, wer sie besitzt.
static func _host(parent: Node, target: Node3D) -> Node3D:
	if parent != null and is_instance_valid(parent) and parent is Node3D:
		return parent as Node3D
	return target.get_parent() as Node3D


static func _smooth01(x: float) -> float:
	return smoothstep(0.0, 1.0, x)
