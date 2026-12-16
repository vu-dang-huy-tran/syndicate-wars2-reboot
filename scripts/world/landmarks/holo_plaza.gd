extends RefCounted
## holo_plaza.gd – HOLO-PLAZA, der Blickfang des Vergnügungsviertels: über einem flachen Spiegelbecken tanzt eine
## haushohe Hologramm-Frau (22 m): die 3D-Holo-Tänzerin aus effects/holo_dancer.gd (gehäutete Figur, tanzt per
## AnimationPlayer), die sich zusätzlich langsam um sich selbst dreht. Rückfall ohne Modell: die alte Figur aus dem
## HumanoidBuilder unter additivem Hologramm-Material (Endlos-Tweens, kein _process).
## Rund ums Becken stehen Projektor-Säulen, deren Strahlen auf sie zielen, in den Ecken vier kleine Bars mit
## Rotlicht-Reklame. Der Platz bleibt begehbar – wer durchs Becken läuft, schlägt Wellen unter dem Hologramm.

const Config = preload("res://scripts/config.gd")
const MeshFactory = preload("res://scripts/util/mesh_factory.gd")
const LandmarkKit = preload("res://scripts/world/landmarks/landmark_kit.gd")
const HumanoidBuilder = preload("res://scripts/characters/humanoid_builder.gd")
const Water = preload("res://scripts/effects/water.gd")
const HoloDancer = preload("res://scripts/effects/holo_dancer.gd")

const FIGURE_HEIGHT := 22.0
const HOLO_COLOR := Color(1.0, 0.25, 0.75)
const HOLO_COLOR_2 := Color(0.45, 0.85, 1.0)


static func build(ctx, buildings, parent: Node3D, center: Vector3, lot: float) -> Dictionary:
	var mats = ctx.materials
	var pool := lot - 7.0

	# Spiegelbecken mit dunklem Rand und leuchtender Innenkante
	Water.add_surface(parent, center, Vector2(pool, pool))
	var rim_mat: Material = mats.make(Color(0.12, 0.1, 0.14), 0.6, 0.2)
	var glow_mat: Material = mats.emissive(HOLO_COLOR, 3.5)
	var half := pool / 2.0
	for along_x: bool in [true, false]:
		var rim_size := Vector3(pool + 0.7, 0.1, 0.35) if along_x else Vector3(0.35, 0.1, pool + 0.7)
		var glow_size := Vector3(pool, 0.03, 0.07) if along_x else Vector3(0.07, 0.03, pool)
		for s: float in [-1.0, 1.0]:
			var offset := Vector3(0.0, 0.0, s * (half + 0.17)) if along_x else Vector3(s * (half + 0.17), 0.0, 0.0)
			var inner := Vector3(0.0, 0.0, s * (half - 0.06)) if along_x else Vector3(s * (half - 0.06), 0.0, 0.0)
			LandmarkKit.deco(parent, MeshFactory.box(rim_size), rim_mat, center + offset + Vector3(0.0, 0.05, 0.0), false)
			LandmarkKit.deco(parent, MeshFactory.box(glow_size), glow_mat, center + inner + Vector3(0.0, 0.09, 0.0), false)

	# Projektor-Säulen rund ums Becken: leuchtender Kopf, dünner Strahl zur Figur
	var pillar_mat: Material = mats.make(Color(0.08, 0.08, 0.1), 0.4, 0.7)
	var ring := half - 1.2
	# Projektor der Figur (Meta "holo_base", props._holo_base_off): Wird die Tänzerin zerschossen, gehen Säulenköpfe, Strahlen und
	# ihr Schein aufs Becken mit aus – sonst strahlten acht Säulen weiter ins Leere (Nutzer 2026-10-20: Holo-Tänzer zerstörbar)
	var projector: Array = []
	for i in 8:
		var angle := TAU * i / 8.0 + PI / 8.0
		var pos := center + Vector3(cos(angle) * ring, 0.0, sin(angle) * ring)
		var color := HOLO_COLOR if i % 2 == 0 else HOLO_COLOR_2
		LandmarkKit.deco(parent, MeshFactory.cylinder(0.16, 1.5), pillar_mat, pos + Vector3(0.0, 0.75, 0.0))
		# Kopf 1,3 statt 6,0: Die acht Kugeln blühten als weiße Blendflecken rund um die Tänzerin
		projector.append(LandmarkKit.deco(parent, MeshFactory.sphere(0.24, 0.48), mats.emissive(color, 1.3), pos + Vector3(0.0, 1.6, 0.0),
			false))
		var beam := LandmarkKit.sky_beam(parent, color, pos + Vector3(0.0, 1.6, 0.0), 13.0, 0.08, 1.1, 0.35)
		# Strahl zur Figurenmitte neigen (der Zylinder steht senkrecht, sein Fuß bleibt an der Säule)
		var to_center := (center + Vector3(0.0, 11.0, 0.0)) - (pos + Vector3(0.0, 1.6, 0.0))
		var pivot := Node3D.new()
		pivot.position = pos + Vector3(0.0, 1.6, 0.0)
		parent.add_child(pivot)
		beam.reparent(pivot)
		beam.position = Vector3(0.0, 6.5, 0.0)
		pivot.basis = Basis(Quaternion(Vector3.UP, to_center.normalized()))
		projector.append(pivot)

	# Die Hologramm-Frau: seit 2026-10-14 die echte 3D-Tänzerin (effects/holo_dancer.gd; Nutzer: „das Hologramm im
	# Vergnügungsviertel ist noch echt hässlich, das muss sexy sein“) – vorher die Kugel-und-Röhren-Puppe aus
	# humanoid_builder unter additivem Material. Die alte bleibt als Rückfall, falls das Modell fehlt.
	var figure := Node3D.new()
	figure.name = "HoloDancer"
	figure.position = center + Vector3(0.0, 0.4, 0.0)
	parent.add_child(figure)
	var phase: float = ctx.rng.randf() * 10.0
	var dancer := HoloDancer.create(figure, FIGURE_HEIGHT, 0, phase, 1.0)
	if dancer != null:
		for mesh in dancer.find_children("*", "MeshInstance3D", true, false):
			mesh.set_meta("keep_visible", true)   # Blickfang des Viertels: auch von weitem sichtbar
		var spin := figure.create_tween().set_loops()
		spin.tween_property(figure, "rotation:y", TAU, 48.0).from(0.0)
	else:
		var humanoids := HumanoidBuilder.new(ctx)
		var rig: Dictionary = humanoids.build(figure, FIGURE_HEIGHT, Config.ROLE_HOSTESS, true)
		# zurückhaltende Helligkeit: Die Körperteile überlagern sich additiv, zu hell wird die Figur zum weißen Klecks
		var holo: Material = mats.hologram(HOLO_COLOR, 0.58, 0.0, 0.0, phase)
		var holo_hair: Material = mats.hologram(HOLO_COLOR_2, 0.62, 0.0, 0.0, ctx.rng.randf() * 10.0)
		_holofy(figure, holo, holo_hair, rig.get("head"))
		_pose(figure, rig)

	# Magenta-Schein auf Becken und Umgebung
	projector.append(LandmarkKit.omni(parent, HOLO_COLOR, 2.6, 16.0, center + Vector3(0.0, 5.0, 0.0)))
	projector.append(LandmarkKit.omni(parent, HOLO_COLOR_2, 2.0, 12.0, center + Vector3(0.0, 15.0, 0.0)))
	if dancer != null:
		figure.set_meta("holo_base", projector)

	# Vier kleine Bars in den Ecken (bekommen die Reklame des Viertels), Schaufenster zur Platzmitte
	var corner := lot / 2.0 - 2.2
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var bar_at := center + Vector3(sx * corner, 0.0, sz * corner)
			var bar: Node3D = buildings.build(parent, "Building_HoloBar_%d_%d" % [int(sx), int(sz)], bar_at,
				Vector3(4.2, 4.2, 4.2), [Vector3(-sx, 0.0, 0.0), Vector3(0.0, 0.0, -sz)])
			# GO-GO AUF DEM DACH (Nutzer 2026-10-14: Holo-Tänzerinnen im Vergnügungsviertel): Die Würfelbars haben ein leeres
			# Dach (Seite < 5 m: keine Klimakästen, kein Dachkram, keine Tafel; Höhe < 2 Etagen: kein Zugang, also auch keine
			# Flugwagen-Landung). Kind des Körpers (Ursprung = Würfelmitte): blendet mit Schnittansicht und Mouse-over aus und
			# geht mit dem Haus. Das Textschild sitzt an der Fassade auf 3,6–4,0 m, die Figur steht 2,1 m von jeder Kante.
			# KEIN Zug aus ctx.rng: Takt aus phase (oben schon gezogen) und dem Ortshash. Kein Licht, keine Kollision.
			if bar != null and HoloDancer.available():
				var deck := 4.2 / 2.0 + 0.25   # halbe Würfelhöhe + Rooftop.DECK_HEIGHT (Oberkante der Dachplatte)
				LandmarkKit.deco(bar, MeshFactory.cylinder(0.5, 0.1), mats.metal, Vector3(0.0, deck + 0.05, 0.0), false)
				var key: int = hash(Vector3(bar_at.x, 4.0, bar_at.z))
				var girl := HoloDancer.create(bar, 2.6, posmod(key, HoloDancer.PALETTES.size()),
					fposmod(phase + float(posmod(key, 97)) * 0.1, HoloDancer.LOOP), 0.9)
				if girl != null:
					girl.position = Vector3(0.0, deck + 0.1, 0.0)
					girl.rotation.y = PI / 4.0   # zur Kamera (+X/+Z)
	return {"hq_body": null, "label_height": FIGURE_HEIGHT + 1.5}


## Alle Körperteile mit dem Hologramm-Material überziehen (Haare in der zweiten Farbe), ohne Schatten.
static func _holofy(node: Node, body_mat: Material, hair_mat: Material, head) -> void:
	for child in node.get_children():
		if child is MeshInstance3D:
			var on_head: bool = head != null and (head == child.get_parent() or (head as Node).is_ancestor_of(child))
			child.material_override = hair_mat if on_head else body_mat
			child.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			child.set_meta("keep_visible", true)
		_holofy(child, body_mat, hair_mat, head)


## Tanzpose und Bewegung: ein Arm erhoben, der andere an der Hüfte; die Figur dreht sich langsam, Oberkörper und
## Hüfte wiegen gegeneinander, das Spielbein wippt. Endlos-Tweens laufen ohne Skript weiter.
static func _pose(figure: Node3D, rig: Dictionary) -> void:
	var arms: Array = rig.get("arms", [])
	var elbows: Array = rig.get("elbows", [])
	var legs: Array = rig.get("legs", [])
	var knees: Array = rig.get("knees", [])
	var upper: Node3D = rig.get("upper")
	if arms.size() == 2:
		arms[0].rotation = Vector3(2.7, 0.0, 0.25)    # linker Arm nach oben
		arms[1].rotation = Vector3(0.5, 0.0, -0.75)   # rechter Arm zur Hüfte
	if elbows.size() == 2:
		elbows[0].rotation.x = 0.7
		elbows[1].rotation.x = 1.5
	if legs.size() == 2 and knees.size() == 2:
		legs[1].rotation = Vector3(0.35, 0.0, -0.1)   # Spielbein leicht vor
		knees[1].rotation.x = -0.55

	var spin := figure.create_tween().set_loops()
	spin.tween_property(figure, "rotation:y", TAU, 36.0).from(0.0)
	if upper != null:
		var sway := figure.create_tween().set_loops()
		sway.tween_property(upper, "rotation:z", 0.13, 1.7).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		sway.tween_property(upper, "rotation:z", -0.13, 1.7).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	if arms.size() == 2:
		var wave := figure.create_tween().set_loops()
		wave.tween_property(arms[0], "rotation:z", 0.55, 2.3).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		wave.tween_property(arms[0], "rotation:z", 0.05, 2.3).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	if knees.size() == 2:
		var bounce := figure.create_tween().set_loops()
		bounce.tween_property(knees[1], "rotation:x", -0.85, 0.85).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		bounce.tween_property(knees[1], "rotation:x", -0.4, 0.85).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
