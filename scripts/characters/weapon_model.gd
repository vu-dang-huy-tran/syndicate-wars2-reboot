extends RefCounted
## weapon_model.gd – Eigenes 3D-Modell für jede der 28 Waffen/Ausrüstungen, angelehnt an die Original-Symbole
## (assets/ui/weapons/). Gebaut aus Boxen und Zylindern mit leuchtenden Akzenten.
## Ursprung = Griff (Hand), Lauf zeigt nach -Z, oben = +Y. Maße in Metern für eine 1,8 m große Figur,
## insgesamt leicht vergrößert (MODEL_SCALE), damit sie aus der Vogelperspektive erkennbar bleiben.
##
## Trageweise (holster_slot):
##   "back":  lange Waffen – im Anschlag getragen, beide Hände am Gerät
##   "hip":   Pistolen-Formen – im Anschlag getragen
##   "belt":  Ausrüstung (Granaten, Minen, Medikits …) – locker in der Hand
## WEGGESTECKT IST EINE WAFFE UNSICHTBAR (Wunsch des Spielers, 2026-09-25): Sie hing vorher schräg auf dem Rücken,
## im Hüftholster oder am Gürtel. Das Modell bleibt an seinem Platz am Oberkörper (place_holstered) und wird nur
## ausgeblendet – Ziehen blendet es in der Hand wieder ein (mount).

const MaterialLibrary = preload("res://scripts/util/material_library.gd")
const MeshFactory = preload("res://scripts/util/mesh_factory.gd")
const Cargo = preload("res://scripts/data/cargo.gd")
const FigureSkin = preload("res://scripts/characters/figure_skin.gd")

const MODEL_SCALE := 1.3

## MISSIONSGEGENSTAND IN DER LINKEN HAND (Koffer, Nutzer 2026-10-12; mount_cargo): Der Arm hängt fast gerade und schwingt
## kaum – ein Koffer pendelt nicht wie eine leere Hand. Etwas abgespreizt (Ruhelage −0,05), damit der Koffer am Bein
## vorbeigeht. Die Werte gehen über left_arm_pose > 0 in walker._animate (Zweig „Waffe stützen“: dort schwingt der Arm
## nur mit 0,1 mit); 0,02 ist darum bewusst nicht 0.
const CARGO_ARM_POSE := 0.02
const CARGO_ELBOW_POSE := 0.08
const CARGO_ARM_OUT := -0.12
## Griff in der Hand: Ende des Unterarms (wie die Waffe in mount, Hand ~0,31 unter dem Ellbogen), leicht nach außen
const CARGO_GRIP := Vector3(-0.012, -0.315, 0.0)
## Linke Hüfte in Figur-Koordinaten (Füße = 0): Dort hängt der Koffer, solange eine Zweihandwaffe beide Hände braucht
const CARGO_HIP := Vector3(-0.3, 0.93, 0.03)

## Armhaltung mit gezogener Waffe (Radiant, siehe walker.gd)
const AIM_ARM_POSE := 1.05     # Anschlag: Oberarm schräg nach vorn ...
const AIM_ELBOW_POSE := 0.52   # ... Unterarm mit Waffe waagerecht nach vorn
const CARRY_ARM_POSE := 0.2    # kleine Ausrüstung locker in der Hand
const CARRY_ELBOW_POSE := 0.6
const SUPPORT_ARM_POSE := 0.95  # große Waffen: linke Hand stützt den Lauf
const SUPPORT_ELBOW_POSE := 0.9
const SUPPORT_INWARD := 0.6
## ZWEIHÄNDER MIT ECHTEN HÄNDEN (Nutzer 2026-10-26: „… die Stützhand am Vorderschaft nachziehen“): Im Pistolen-Anschlag (AIM_*)
## liegt die Waffe mit gestrecktem rechtem Arm 0,6 m vor der rechten Schulter – der linke Arm (≈ 0,61 m bis zur Faustmitte) reicht
## nicht einmal bis zur Abzugshand (gemessen 0,70 m). Langwaffen werden darum eingezogen gehalten: Oberarm flacher, Ellbogen
## stärker gebeugt (Summe = π/2 wie AIM: Unterarm waagerecht) und zur Körpermitte gedreht. Die WAFFE selbst zeigt dabei unverändert
## gerade nach vorn (rifle_seat dreht sie im Ellbogenraum zurück), die Zielneigung kommt wie bisher über beide Schultern.
const RIFLE_ARM_POSE := 0.55   # > 0,5: walker zählt das weiter als „im Anschlag“ (Hocke, Treffer-Reaktion)
const RIFLE_ELBOW_POSE := 1.02
const RIFLE_INWARD := -0.6

const SLOTS := {
	"minigun": "back", "flamer": "back", "long_range_rifle": "back", "repulsor_rifle": "back", "pulse_laser": "back",
	"plasma_lance": "back", "graviton_gun": "back",
	"uzi": "hip", "launcher": "hip", "electron_mace": "hip", "persuadertron": "hip", "persuadertron_2": "hip",
	"disrupter": "hip", "chromotap": "hip", "stasis_field": "hip", "displacertron": "hip",
	"clone_shield": "belt", "cerberus_iff": "belt", "satelite_rain": "belt", "knockout_gas": "belt",
	"psycho_gas": "belt", "nuclear_grenade": "belt", "medikit": "belt", "auto_medikit": "belt",
	"high_explosive": "belt", "ion_mine": "belt", "razor_wire": "belt", "trigger_wire": "belt",
	"remote_explosive": "belt",   # Zünder locker in der Hand (2026-10-19, remote_bombs.gd)
	# Klinge locker tief in der Hand (CARRY), nicht im Anschlag wie eine Pistole
	"molecular_dissolver": "belt",
}

const GUNMETAL := Color(0.12, 0.12, 0.15)
const STEEL := Color(0.45, 0.46, 0.5)
const CYAN := Color(0.2, 0.9, 1.0)
const ORANGE := Color(1.0, 0.45, 0.05)
const RED := Color(1.0, 0.12, 0.15)
const MAGENTA := Color(1.0, 0.25, 0.85)
const PURPLE := Color(0.6, 0.3, 1.0)
const GREEN := Color(0.3, 1.0, 0.45)
const YELLOW := Color(1.0, 0.85, 0.15)
const AMBER := Color(1.0, 0.68, 0.26)   # Chromotap-Zeitblase (time_bubbles.gd COLOR)
const PLASMA := Color(0.62, 0.9, 1.0)   # Plasmalanze: kühles Weiß-Blau des Strahls (gesättigter als stats "color", sonst glüht es nur weiß)
const BLUE := Color(0.3, 0.55, 1.0)
## Eisblau des Persuadertrons: dieselbe Farbfamilie wie die Bekehrung (effects/conversion_fx.gd), damit Emitter,
## Bogen und das Licht im Körper des Bekehrten als EIN Effekt gelesen werden. Blau bleibt der stärkste Kanal –
## ein blasseres Eisblau kippt durch den Teal/Orange-LUT ins Grau.
const ICE := Color(0.45, 0.78, 1.0)

var _m: MaterialLibrary
var _root: Node3D
var _dark: StandardMaterial3D
var _steel: StandardMaterial3D


static func holster_slot(weapon_id: String) -> String:
	return SLOTS.get(weapon_id, "back")


## Ausrüstung wird locker tief in der Hand gehalten statt im Anschlag.
static func is_carried_low(weapon_id: String) -> bool:
	return holster_slot(weapon_id) == "belt"


## Lange Waffen: gezogen stützt die LINKE Hand den Lauf (SUPPORT_*). Ein getragener Koffer muss dann an die Hüfte.
static func is_two_handed(weapon_id: String) -> bool:
	return holster_slot(weapon_id) == "back"


## Weggesteckte Waffe am Körper platzieren (s = Größe / 1,8). Die Lagen sind in FIGUR-Koordinaten (Füße = 0)
## angegeben; origin ist die Ruhelage des Elternknotens darin (holster: der Oberkörper-Pivot).
##   lange Waffen schräg auf dem Rücken, Pistolen im Hüftholster rechts, Ausrüstung links am Gürtel.
static func place_holstered(node: Node3D, weapon_id: String, s: float, origin := Vector3.ZERO) -> void:
	match holster_slot(weapon_id):
		"belt":
			node.transform = Transform3D(Basis.IDENTITY, Vector3(-0.24, 0.95, 0.06) * s - origin)
		"hip":
			# Griff oben, Lauf zeigt nach unten
			node.transform = Transform3D(Basis(Vector3.RIGHT, -PI / 2.0), Vector3(0.28, 0.98, 0.02) * s - origin)
		_:
			# Lauf zeigt nach oben über die Schulter
			node.transform = Transform3D(Basis(Vector3.FORWARD, 0.5) * Basis(Vector3.RIGHT, PI / 2.0),
				Vector3(0.12, 1.0, 0.22) * s - origin)
	node.scale = Vector3.ONE * s
	node.visible = false   # weggesteckt = nicht zu sehen (siehe Kopf)


## WEGGESTECKTE WAFFEN HÄNGEN AM OBERKÖRPER (rig.upper), nicht am Wurzelknoten der Figur. Am Wurzelknoten
## blieben sie auf Stehhöhe, während die Figur in die Hocke ging (walker._pose_squat) – eine Minigun stand dann
## senkrecht in der Luft neben dem hockenden Agenten (2026-09-25). Am Oberkörper gehen sie mit Hocke,
## Vorlehnen, Atmen und Ragdoll mit. Figuren ohne Rig: Wurzelknoten wie bisher.
static func holster_parent(walker: Node3D) -> Node3D:
	var rig = walker.get("rig")
	if rig is Dictionary and (rig as Dictionary).get("upper") != null:
		return rig["upper"]
	return walker


## Ruhelage des Halteknotens in Figur-Koordinaten × s (der Oberkörper-Pivot sitzt auf Hüfthöhe, siehe
## humanoid_builder._pivot, Meta "figure_origin").
static func _holster_origin(parent: Node3D, walker: Node3D, s: float) -> Vector3:
	if parent == walker or not parent.has_meta("figure_origin"):
		return Vector3.ZERO
	return (parent.get_meta("figure_origin") as Vector3) * s


## Waffe weggesteckt an eine Figur hängen (Spawner: Waffen, die Passanten von Anfang an tragen).
static func holster(walker: Node3D, node: Node3D, weapon_id: String, s: float) -> void:
	var parent := holster_parent(walker)
	if node.get_parent() != parent:
		if node.get_parent() != null:
			node.get_parent().remove_child(node)
		parent.add_child(node)
	place_holstered(node, weapon_id, s, _holster_origin(parent, walker, s))


## Waffe an einer Figur (Agent oder Passant) anbringen, s = Größe / 1,8:
##   gezogen:     in der rechten Hand am Ende des Unterarms, Arme im Anschlag (Ausrüstung locker tief gehalten,
##                große Waffen mit beiden Händen)
##   weggesteckt: am Körper (place_holstered) und unsichtbar, Arme schwingen frei
static func mount(walker: Node3D, node: Node3D, weapon_id: String, drawn: bool, s: float) -> void:
	var rig: Dictionary = walker.rig
	var parent: Node3D = holster_parent(walker)
	if drawn:
		parent = rig["elbows"][1] if rig.has("elbows") else rig["arms"][1]
	if node.get_parent() != parent:
		if node.get_parent() != null:
			node.get_parent().remove_child(node)
		parent.add_child(node)
	if drawn:
		# Lauf zeigt entlang des Unterarms (Richtung -Y), Griff in der Faust (hand_grip)
		node.transform = Transform3D(Basis(Vector3.RIGHT, -PI / 2.0), gun_seat(rig, weapon_id) * s)
		node.scale = Vector3.ONE * s
		node.visible = true
		set_hand(rig, 1, true)
		set_hand(rig, 0, is_two_handed(weapon_id))   # Stützhand am Vorderschaft greift mit
		var low := is_carried_low(weapon_id)
		walker.right_arm_pose = CARRY_ARM_POSE if low else AIM_ARM_POSE
		walker.right_elbow_pose = CARRY_ELBOW_POSE if low else AIM_ELBOW_POSE
		walker.right_arm_swing = 0.6 if low else 0.15
		var two_handed := is_two_handed(weapon_id)
		walker.left_arm_pose = SUPPORT_ARM_POSE if two_handed else 0.0
		walker.left_elbow_pose = SUPPORT_ELBOW_POSE if two_handed else 0.2
		walker.left_arm_inward = SUPPORT_INWARD if two_handed else 0.0
		walker.set("right_arm_inward", 0.0)
		if two_handed and rifle_hold(rig, weapon_id):
			# Echte Hände: Langwaffe eingezogen (RIFLE_*), Stützarm per Zwei-Gelenk-Rechnung an den Vorderschaft (einmal beim Ziehen)
			var seat := rifle_seat(rig, weapon_id)
			node.transform = Transform3D(seat.basis, seat.origin * s)
			node.scale = Vector3.ONE * s
			walker.right_arm_pose = RIFLE_ARM_POSE
			walker.right_elbow_pose = RIFLE_ELBOW_POSE
			walker.set("right_arm_inward", RIFLE_INWARD)
			var sp := support_pose(rig, weapon_id)
			if sp != Vector3.ZERO:
				walker.left_arm_pose = sp.x
				walker.left_elbow_pose = sp.y
				walker.left_arm_inward = sp.z
	else:
		place_holstered(node, weapon_id, s, _holster_origin(parent, walker, s))
		set_hand(rig, 1, false)
		set_hand(rig, 0, false)
		walker.set("right_arm_inward", 0.0)
		walker.right_arm_pose = 0.0
		walker.right_elbow_pose = 0.2
		walker.right_arm_swing = 1.0
		walker.left_arm_pose = 0.0
		walker.left_elbow_pose = 0.2
		walker.left_arm_inward = 0.0


## MISSIONSGEGENSTAND (Koffer, cargo.gd) an eine Figur hängen, s = Größe / 1,8. NACH mount aufrufen – es überschreibt
## nur den linken Arm, und nur, wenn die Hand frei ist:
##   in der Hand: am linken Unterarm (rig.elbows[0], dort hängt auch der Arztkoffer, humanoid_builder._add_equipment),
##                Modell ungedreht – Länge entlang Z (Gehrichtung), breite Seite zum Bein; Arm fast gerade (CARGO_*)
##   at_hip:      gezogene Zweihandwaffe braucht die linke Hand (SUPPORT_*) – der Koffer hängt solange an der linken
##                Hüfte am Oberkörper (holster_parent: geht mit Hocke, Vorlehnen und Atmen mit), der Stützarm bleibt.
static func mount_cargo(walker: Node3D, node: Node3D, at_hip: bool, s: float) -> void:
	var rig: Dictionary = walker.rig
	var parent: Node3D = holster_parent(walker)
	if not at_hip:
		parent = rig["elbows"][0] if rig.has("elbows") else rig["arms"][0]
	if node.get_parent() != parent:
		if node.get_parent() != null:
			node.get_parent().remove_child(node)
		parent.add_child(node)
	if at_hip:
		node.transform = Transform3D(Basis.IDENTITY, CARGO_HIP * s - _holster_origin(parent, walker, s))
	else:
		var grip := CARGO_GRIP if rig.has("elbows") else Vector3(CARGO_GRIP.x, -0.6, 0.0)
		if rig.has("grip"):
			grip = hand_grip(rig, 0)   # echte Faust: Griff des Koffers in der linken Faust
		set_hand(rig, 0, true)
		node.transform = Transform3D(Basis.IDENTITY, grip * s)
		walker.left_arm_pose = CARGO_ARM_POSE
		walker.left_elbow_pose = CARGO_ELBOW_POSE
		walker.left_arm_inward = CARGO_ARM_OUT
	node.scale = Vector3.ONE * s
	node.visible = true


## GRIFFPUNKT der Hand an Unterarm i (0 links, 1 rechts) im Raum des Ellbogens, 1,8-m-Figur (× s beim Setzen). Echte Körper
## (humanoid_builder REAL_GRIP_*, rig "grip"): Mitte der Faust, links gespiegelt; sonst wie bisher die Fäustlings-Hand.
## gun = true: Lage für eine Schusswaffe ohne bekannten Griff (siehe gun_seat) – ihr Ursprung ist die OBERKANTE des Griffs,
## die Faust soll den Griff darunter umschließen: Waffe um GUN_SEAT angehoben und 3,5 cm zum Ellbogen gerückt.
const GUN_SEAT := Vector3(0.0, 0.035, -0.065)

## GRIFFE JE MODELL (Nutzer 2026-10-26: „Griff bei Launcher und Flammenwerfer und die Stützhand am Vorderschaft nachziehen.“),
## abgelesen aus den _model_*-Funktionen unten, Modell-Einheiten VOR MODEL_SCALE: [Mitte, Länge, Neigung um X] des Griffstücks
## (_box mit rot.x – die Unterkante zeigt bei positiver Neigung nach vorn, -Z). Die Faust umschließt den Griff 5 cm unter seiner
## Oberkante (GRIP_DEPTH). Ändert sich ein Griff im Modell, hier mitziehen. Minigun: kein Pistolengriff – die Hand liegt hinten
## am Munitionskasten. Waffen ohne Eintrag (Ausrüstung, Messer) sitzen mit ihrem Ursprung in der Faust.
const GRIPS := {
	"uzi": [Vector3(0.0, -0.07, -0.02), 0.16, 0.0],
	"launcher": [Vector3(0.0, -0.04, 0.06), 0.17, 0.7],
	"electron_mace": [Vector3(0.0, -0.06, 0.02), 0.14, 0.35],
	"persuadertron": [Vector3(0.0, -0.07, 0.0), 0.15, 0.0],
	"persuadertron_2": [Vector3(0.0, -0.07, 0.0), 0.15, 0.0],
	"disrupter": [Vector3(0.0, -0.06, 0.02), 0.12, 0.2],
	"chromotap": [Vector3(0.0, -0.07, 0.02), 0.15, 0.35],
	"stasis_field": [Vector3(0.0, -0.06, 0.0), 0.14, 0.3],
	"displacertron": [Vector3(0.0, -0.06, 0.0), 0.14, 0.3],
	"flamer": [Vector3(0.0, -0.05, 0.04), 0.13, 0.25],
	"long_range_rifle": [Vector3(0.0, -0.06, 0.02), 0.12, 0.3],
	"repulsor_rifle": [Vector3(0.0, -0.06, 0.02), 0.12, 0.3],
	"pulse_laser": [Vector3(0.0, -0.07, 0.02), 0.14, 0.35],
	"plasma_lance": [Vector3(0.0, -0.05, 0.0), 0.13, 0.3],
	"graviton_gun": [Vector3(0.0, -0.06, 0.02), 0.14, 0.3],
	"minigun": [Vector3(0.0, -0.035, 0.135), 0.1, 0.0],
}
const GRIP_DEPTH := 0.05
## STÜTZHAND je Zweihandwaffe: Mitte der linken Faust am Vorderschaft/Handschutz (Modell-Einheiten, aus den Modellen): knapp unter
## dem Lauf bzw. dem Gehäuse, beim Graviton am vorderen Griff, bei der Minigun unter dem vorderen Klemmring.
const FOREGRIPS := {
	"minigun": Vector3(0.0, -0.035, -0.34),          # Klemmring r 0,07 um y 0,06 bei z -0,34
	"flamer": Vector3(0.0, -0.01, -0.34),            # Düse r 0,026 um y 0,05 ab z -0,28 (vor dem Gehäuse)
	"long_range_rifle": Vector3(0.0, 0.005, -0.37),  # Lauf r 0,013 um y 0,05 vor dem Gehäuse (bis z -0,28)
	"repulsor_rifle": Vector3(0.0, -0.005, -0.36),   # Lauf r 0,028 um y 0,05 vor dem Gehäuse (bis z -0,25)
	"pulse_laser": Vector3(0.0, -0.045, -0.29),      # unter dem Gehäuse (Unterkante y -0,02) vor der Energiezelle
	"plasma_lance": Vector3(0.0, -0.025, -0.3),      # Rohr r 0,055 um y 0,06
	"graviton_gun": Vector3(0.0, -0.03, -0.335),     # vorderer Griff (Mitte y -0,05, z -0,34, Neigung -0,3)
}


static func hand_grip(rig: Dictionary, i: int, gun := false) -> Vector3:
	if rig.has("grip"):
		var g: Vector3 = rig["grip"]
		var p := g if i == 1 else Vector3(-g.x, g.y, g.z)
		return p + GUN_SEAT if gun else p
	return Vector3(0.0, -0.31, -0.03) if rig.has("elbows") else Vector3(0.0, -0.6, -0.03)


## SITZ EINER WAFFE in der rechten Faust (Ellbogenraum, 1,8-m-Figur, × s beim Setzen): Der Griff des Modells (GRIPS) läuft durch
## die Mitte der Faust (rig "grip"), die Waffe bleibt entlang des Unterarms ausgerichtet wie bisher. Ohne echte Hand: wie bisher.
static func gun_seat(rig: Dictionary, weapon_id: String) -> Vector3:
	if not rig.has("grip"):
		return hand_grip(rig, 1)
	if not GRIPS.has(weapon_id):
		return hand_grip(rig, 1, not is_carried_low(weapon_id))
	var g: Array = GRIPS[weapon_id]
	var tilt := float(g[2])
	var down := Vector3(0.0, -cos(tilt), -sin(tilt))   # Griffachse nach unten (Modell)
	var point: Vector3 = (g[0] as Vector3) + down * (-float(g[1]) * 0.5 + GRIP_DEPTH)
	return hand_grip(rig, 1) - Basis(Vector3.RIGHT, -PI / 2.0) * (point * MODEL_SCALE)


## Langwaffe mit echten Händen eingezogen halten (RIFLE_*)? Nur Zweihänder mit bekanntem Griff an Figuren mit Faust (rig "grip").
static func rifle_hold(rig: Dictionary, weapon_id: String) -> bool:
	return rig.has("grip") and is_two_handed(weapon_id) and GRIPS.has(weapon_id) and FOREGRIPS.has(weapon_id)


## SITZ EINER LANGWAFFE im eingezogenen Anschlag (Ellbogenraum, 1,8-m-Figur; Ursprung × s beim Setzen): gedreht, dass sie im Raum
## des Oberkörpers gerade nach vorn zeigt (Lauf -Z, oben +Y – wie im Pistolen-Anschlag), Griff durch die Mitte der rechten Faust.
static func rifle_seat(rig: Dictionary, weapon_id: String) -> Transform3D:
	var zr: float = rig["arm_z"][1] if rig.has("arm_z") else 0.05
	var br := Basis.from_euler(Vector3(RIFLE_ARM_POSE, 0.0, zr + RIFLE_INWARD))
	var be := br * Basis(Vector3.RIGHT, RIFLE_ELBOW_POSE)
	var bl := be.inverse()
	var g: Array = GRIPS.get(weapon_id, [Vector3.ZERO, 0.1, 0.0])
	var tilt := float(g[2])
	var down := Vector3(0.0, -cos(tilt), -sin(tilt))
	var point: Vector3 = (g[0] as Vector3) + down * (-float(g[1]) * 0.5 + GRIP_DEPTH)
	return Transform3D(bl, hand_grip(rig, 1) - bl * (point * MODEL_SCALE))


## STÜTZARM-HALTUNG für eine Zweihandwaffe (echte Hände): Schulter-Neigung, Ellbogen, Einwärts-Drehung des linken Arms, damit die
## Mitte der linken Faust am Vorderschaft (FOREGRIPS) liegt – gerechnet in der Ruhehaltung des Anschlags (AIM_*, Zielneigung 0;
## walker legt dieselbe Zielneigung auf beide Schultern, der Griff bleibt dabei erhalten). Vector3.ZERO = keine Lösung/keine echte
## Hand (dann die festen SUPPORT_*). Zwei-Gelenk-Rechnung: Ellbogen aus der Entfernung (Halbierung), dann die Schulter.
static func support_pose(rig: Dictionary, weapon_id: String) -> Vector3:
	if not rig.has("grip") or not FOREGRIPS.has(weapon_id):
		return Vector3.ZERO
	var arms: Variant = rig.get("arms")
	var elbows: Variant = rig.get("elbows")
	if not (arms is Array) or not (elbows is Array) or (arms as Array).size() < 2 or (elbows as Array).size() < 2:
		return Vector3.ZERO
	var sh_l := (arms as Array)[0] as Node3D
	var sh_r := (arms as Array)[1] as Node3D
	var el_l := (elbows as Array)[0] as Node3D
	var el_r := (elbows as Array)[1] as Node3D
	var s := absf(el_r.position.y) / 0.28 if absf(el_r.position.y) > 0.001 else 1.0   # Figurenmaß (Oberarm 0,28 × s)
	var zr: float = rig["arm_z"][1] if rig.has("arm_z") else 0.05
	# Vorderschaft im Raum des Oberkörpers (rechter Arm im eingezogenen Langwaffen-Anschlag, RIFLE_*)
	var br := Basis.from_euler(Vector3(RIFLE_ARM_POSE, 0.0, zr + RIFLE_INWARD))
	var be := br * Basis(Vector3.RIGHT, RIFLE_ELBOW_POSE)
	var seat := rifle_seat(rig, weapon_id)
	var origin := sh_r.position + br * el_r.position + be * (seat.origin * s)
	var gun_basis := be * seat.basis
	var a := el_l.position
	var g := hand_grip(rig, 0) * s
	# Der Anschlag hält die Waffe mit gestrecktem rechtem Arm vor der rechten Schulter – der Vorderschaft liegt meist außer
	# Reichweite des linken Arms (Oberarm + Unterarm bis zur Faust ≈ 0,63 m). Darum greift die Stützhand so weit VORN wie
	# erreichbar auf derselben Linie unter Gehäuse/Lauf: vom Platz direkt vor der Abzugshand bis zum Vorderschaft.
	var fg: Vector3 = FOREGRIPS[weapon_id]
	var near := Vector3(0.0, fg.y, float((GRIPS[weapon_id][0] as Vector3).z) - 0.06) if GRIPS.has(weapon_id) else fg
	var reach := (a + g).length() * 0.97
	var target := origin + gun_basis * (near * MODEL_SCALE * s)
	var lo_t := 0.0
	var hi_t := 1.0
	for _j in 20:
		var mid_t := (lo_t + hi_t) * 0.5
		var p := origin + gun_basis * (near.lerp(fg, mid_t) * MODEL_SCALE * s)
		if (p - sh_l.position).length() <= reach:
			lo_t = mid_t
			target = p
		else:
			hi_t = mid_t
	var d := target - sh_l.position
	# Ellbogen: |a + Rx(e) g| = |d| (gestreckt am längsten, gebeugt kürzer)
	var want := d.length()
	var lo := 0.0
	var hi := 2.6
	if (a + g).length() < want:
		hi = 0.0
	for _i in 24:
		var mid := (lo + hi) * 0.5
		if (a + Basis(Vector3.RIGHT, mid) * g).length() > want:
			lo = mid
		else:
			hi = mid
	var e := (lo + hi) * 0.5
	var v := a + Basis(Vector3.RIGHT, e) * g
	# Schulter: Basis.from_euler(x, 0, z) = Rx(x) · Rz(z) – erst z so, dass die x-Komponente stimmt, dann x in der yz-Ebene
	var amp := Vector2(v.x, v.y).length()
	if amp < 0.0001:
		return Vector3.ZERO
	var phi := atan2(v.y, v.x)
	var c := acos(clampf(d.x / amp, -1.0, 1.0))
	var z1 := wrapf(c - phi, -PI, PI)
	var z2 := wrapf(-c - phi, -PI, PI)
	var z := z1 if absf(z1 - SUPPORT_INWARD) < absf(z2 - SUPPORT_INWARD) else z2
	var vz := Basis(Vector3.BACK, z) * v
	var x := atan2(d.z, d.y) - atan2(vz.z, vz.y)
	x = wrapf(x, -PI, PI)
	if x <= 0.01:
		return Vector3.ZERO   # walker stützt nur bei positiver Schulterneigung
	return Vector3(x, e, z)


## HANDHALTUNG der echten Körper: Unterarm-Teil i bekommt die Faust (grip = true) oder die lockere Hand. Nur Teile mit beiden
## Fassungen (Metas hand_grip/hand_relaxed, humanoid_builder) – Fäustlinge, Handschuhe und Loft-Hände bleiben, wie sie sind.
static func set_hand(rig: Dictionary, i: int, grip: bool) -> void:
	var elbows: Variant = rig.get("elbows")
	if not (elbows is Array) or i >= (elbows as Array).size():
		return
	var elbow: Variant = (elbows as Array)[i]
	if not (elbow is Node3D) or not is_instance_valid(elbow):
		return
	for child in (elbow as Node3D).get_children():
		if child is MeshInstance3D and child.has_meta("hand_grip"):
			var want: Mesh = child.get_meta("hand_grip") if grip else child.get_meta("hand_relaxed")
			if (child as MeshInstance3D).mesh != want:
				(child as MeshInstance3D).mesh = want
	FigureSkin.hand_changed(elbow, i, grip)   # gehäuteter Körperkern: beide Fassungen im Mesh, der Shader wählt


## Wo Schüsse starten: Mündung der gezogenen Waffe (muzzle in Modell-Einheiten, siehe weapon_stats.gd),
## sonst vor der Brust.
static func muzzle_position(walker: Node3D, node: Node3D, drawn: bool, muzzle: float) -> Vector3:
	if node != null and drawn and node.is_inside_tree():
		return node.to_global(Vector3(0.0, 0.06, -muzzle) * MODEL_SCALE)
	return walker.global_position + Vector3.UP * walker.body_height * 0.75 - walker.global_transform.basis.z * 0.4


## Missionsgegenstände (Koffer, cargo.gd) kommen von dort – in Originalgröße, ohne MODEL_SCALE: Ein Koffer ist auch von
## oben groß genug. So zeigen liegende Drops, Editor-Marker und Holo-Modelle den Koffer, ohne davon zu wissen.
static func build(weapon_id: String, materials: MaterialLibrary) -> Node3D:
	if Cargo.has(weapon_id):
		return Cargo.build(weapon_id, materials)
	var builder = load("res://scripts/characters/weapon_model.gd").new()
	return builder._build(weapon_id, materials)


func _build(weapon_id: String, materials: MaterialLibrary) -> Node3D:
	_m = materials
	_dark = materials.make(GUNMETAL, 0.45, 0.7)
	_steel = materials.make(STEEL, 0.35, 0.8)
	_root = Node3D.new()
	_root.name = "Weapon_" + weapon_id
	var method := "_model_" + weapon_id
	if has_method(method):
		call(method)
	else:
		_model_uzi()
	# Modell in einem Zwischenknoten skalieren, damit der Aufrufer _root frei positionieren/skalieren kann
	var holder := Node3D.new()
	holder.name = "Model"
	holder.scale = Vector3.ONE * MODEL_SCALE
	for child in _root.get_children():
		_root.remove_child(child)
		holder.add_child(child)
	_root.add_child(holder)
	return _root


# ==============================================================================
#  WAFFEN (lang, auf dem Rücken)
# ==============================================================================

## Kettenkanone: sechs Läufe im Kreis, Klemmringe, Motorgehäuse, Tragegriff, Munitionskasten
func _model_minigun() -> void:
	for k in 6:
		var a := TAU * k / 6.0
		_cyl(0.016, 0.5, _steel, Vector3(cos(a) * 0.045, 0.06 + sin(a) * 0.045, -0.5))
	for z: float in [-0.34, -0.7]:
		_cyl(0.07, 0.03, _dark, Vector3(0.0, 0.06, z))
	_cyl(0.08, 0.24, _dark, Vector3(0.0, 0.06, -0.14))
	_box(Vector3(0.03, 0.08, 0.14), _steel, Vector3(0.0, 0.17, -0.14))
	_box(Vector3(0.13, 0.15, 0.17), _mat(Color(0.3, 0.28, 0.18)), Vector3(0.0, -0.09, 0.02))
	_glow(Vector3(0.1, 0.02, 0.02), ORANGE, 4.0, Vector3(0.0, 0.14, -0.14))
	_cyl(0.083, 0.02, _emit(ORANGE, 3.0), Vector3(0.0, 0.06, -0.27), false)


## Flammenwerfer: Gehäuse, lange Düse mit breiter Mündung, runder Tank darunter, Zündflamme
func _model_flamer() -> void:
	_box(Vector3(0.07, 0.1, 0.34), _dark, Vector3(0.0, 0.04, -0.12))
	_cyl(0.026, 0.24, _steel, Vector3(0.0, 0.05, -0.4))
	_cyl(0.042, 0.05, _steel, Vector3(0.0, 0.05, -0.54))
	_cyl(0.055, 0.15, _mat(Color(0.6, 0.28, 0.06)), Vector3(0.0, -0.1, -0.2), true, Vector3.UP)
	_box(Vector3(0.04, 0.13, 0.05), _dark, Vector3(0.0, -0.05, 0.04), Vector3(0.25, 0.0, 0.0))
	_glow(Vector3(0.03, 0.03, 0.03), ORANGE, 10.0, Vector3(0.0, 0.0, -0.57))
	_glow(Vector3(0.075, 0.02, 0.16), ORANGE, 3.0, Vector3(0.0, 0.1, -0.12))


## Scharfschützengewehr: offener Kolben, Verschluss, sehr langer dünner Lauf mit Dämpfer, Zielfernrohr
func _model_long_range_rifle() -> void:
	_box(Vector3(0.045, 0.12, 0.05), _dark, Vector3(0.0, -0.01, 0.3))
	_box(Vector3(0.045, 0.03, 0.26), _dark, Vector3(0.0, 0.04, 0.18))
	_box(Vector3(0.045, 0.03, 0.2), _dark, Vector3(0.0, -0.05, 0.2))
	_box(Vector3(0.06, 0.09, 0.36), _dark, Vector3(0.0, 0.03, -0.1))
	_cyl(0.013, 0.62, _steel, Vector3(0.0, 0.05, -0.59))
	_cyl(0.024, 0.14, _dark, Vector3(0.0, 0.05, -0.93))
	_cyl(0.024, 0.22, _steel, Vector3(0.0, 0.12, -0.08))
	_box(Vector3(0.04, 0.12, 0.05), _dark, Vector3(0.0, -0.06, 0.02), Vector3(0.3, 0.0, 0.0))
	_cyl(0.02, 0.01, _emit(RED, 6.0), Vector3(0.0, 0.12, -0.2), false)
	# Laservisier unter dem Lauf: Gehäuse und Linse. Den Strahl selbst zeichnet laser_sight.gd – er muss
	# wissen, wo der Schuss WIRKLICH landet, und das kann nur die Kampf-Logik ausrechnen, nicht das Modell.
	_box(Vector3(0.035, 0.035, 0.14), _dark, Vector3(0.0, 0.005, -0.52))
	_cyl(0.014, 0.012, _emit(RED, 7.0), Vector3(0.0, 0.005, -0.6), false)


## Repulsor Rifle: Gewehr mit Druckflasche im Kolben, Zielfernrohr mit zwei Anzeigen, dickem Lauf und Mündungsverdichter (Ringe),
## Anzeigefeld am Gehäuse und Laservisier unter dem Lauf (den Strahl zeichnet laser_sight.gd)
func _model_repulsor_rifle() -> void:
	_box(Vector3(0.06, 0.13, 0.28), _dark, Vector3(0.0, 0.0, 0.32))
	_cyl(0.042, 0.17, _emit(CYAN, 2.2), Vector3(0.0, 0.01, 0.34))
	_box(Vector3(0.07, 0.09, 0.34), _dark, Vector3(0.0, 0.03, -0.08))
	_cyl(0.028, 0.62, _steel, Vector3(0.0, 0.05, -0.6))
	_cyl(0.048, 0.22, _dark, Vector3(0.0, 0.05, -0.98))
	for z: float in [-0.9, -0.98, -1.06]:
		_cyl(0.054, 0.018, _emit(CYAN, 4.0), Vector3(0.0, 0.05, z), false)
	_cyl(0.022, 0.2, _steel, Vector3(0.0, 0.12, -0.08))
	for x: float in [-0.035, 0.035]:
		_cyl(0.024, 0.01, _emit(CYAN, 3.0), Vector3(x, 0.165, -0.12), false)
	_box(Vector3(0.04, 0.12, 0.05), _dark, Vector3(0.0, -0.06, 0.02), Vector3(0.3, 0.0, 0.0))
	_glow(Vector3(0.055, 0.04, 0.09), CYAN, 3.0, Vector3(0.0, 0.0, -0.02))
	_box(Vector3(0.035, 0.035, 0.14), _dark, Vector3(0.0, 0.005, -0.52))
	_cyl(0.014, 0.012, _emit(RED, 7.0), Vector3(0.0, 0.005, -0.6), false)


## Pulslaser: dicker Schalldämpfer-Emitter, Gehäuse mit Schiene, schräger Griff, leuchtende Energiezelle
func _model_pulse_laser() -> void:
	_cyl(0.035, 0.26, _steel, Vector3(0.0, 0.05, -0.46))
	_box(Vector3(0.08, 0.12, 0.32), _dark, Vector3(0.0, 0.04, -0.16))
	_box(Vector3(0.03, 0.03, 0.26), _steel, Vector3(0.0, 0.115, -0.16))
	_box(Vector3(0.045, 0.14, 0.05), _dark, Vector3(0.0, -0.07, 0.02), Vector3(0.35, 0.0, 0.0))
	_box(Vector3(0.05, 0.07, 0.07), _dark, Vector3(0.0, -0.05, -0.16))
	_glow(Vector3(0.052, 0.04, 0.05), RED, 5.0, Vector3(0.0, -0.06, -0.16))
	_cyl(0.04, 0.04, _emit(RED, 5.0), Vector3(0.0, 0.05, -0.33), false)


## Plasmalanze: schweres Rohr mit breitem Kopfstück, zwei Magnetringe, hinterer Haltegriff. Ringe und Mündung leuchten seit
## 2026-10-19 im Weiß-Blau des neuen Strahls (plasma_lances.gd, vorher Magenta).
func _model_plasma_lance() -> void:
	_cyl(0.055, 0.72, _dark, Vector3(0.0, 0.06, -0.24))
	_box(Vector3(0.14, 0.13, 0.2), _steel, Vector3(0.0, 0.06, -0.66))
	_cyl(0.035, 0.06, _steel, Vector3(0.0, 0.06, -0.8))
	for z: float in [-0.36, -0.46]:
		_cyl(0.068, 0.03, _emit(PLASMA, 5.0), Vector3(0.0, 0.06, z), false)
	_box(Vector3(0.04, 0.13, 0.05), _dark, Vector3(0.0, -0.05, 0.0), Vector3(0.3, 0.0, 0.0))
	_box(Vector3(0.03, 0.12, 0.03), _dark, Vector3(0.0, -0.02, 0.14))
	_glow(Vector3(0.1, 0.1, 0.01), PLASMA, 6.0, Vector3(0.0, 0.06, -0.765))


## Graviton-Kanone: langer kantiger Körper, spitzes Vorderteil, zwei Kapseln oben, zwei Griffe
func _model_graviton_gun() -> void:
	_box(Vector3(0.12, 0.12, 0.62), _dark, Vector3(0.0, 0.06, -0.22))
	_box(Vector3(0.09, 0.09, 0.14), _steel, Vector3(0.0, 0.06, -0.6))
	_box(Vector3(0.05, 0.05, 0.08), _steel, Vector3(0.0, 0.06, -0.71))
	for z: float in [-0.1, -0.2]:
		_cyl(0.028, 0.1, _emit(PURPLE, 5.0), Vector3(0.0, 0.16, z), false, Vector3.UP)
	_box(Vector3(0.04, 0.14, 0.05), _dark, Vector3(0.0, -0.06, 0.02), Vector3(0.3, 0.0, 0.0))
	_box(Vector3(0.04, 0.12, 0.05), _dark, Vector3(0.0, -0.05, -0.34), Vector3(-0.3, 0.0, 0.0))
	_glow(Vector3(0.125, 0.03, 0.4), PURPLE, 4.0, Vector3(0.0, 0.03, -0.24))


# ==============================================================================
#  PISTOLEN-FORMEN (an der Hüfte)
# ==============================================================================

## Uzi: kompakter Verschluss, kurzer Lauf, Griff mit Magazin, Klappschaft
func _model_uzi() -> void:
	_box(Vector3(0.06, 0.1, 0.26), _dark, Vector3(0.0, 0.04, -0.08))
	_cyl(0.017, 0.1, _steel, Vector3(0.0, 0.05, -0.26))
	_box(Vector3(0.045, 0.16, 0.05), _dark, Vector3(0.0, -0.07, -0.02))
	_box(Vector3(0.036, 0.08, 0.04), _steel, Vector3(0.0, -0.18, -0.02))
	_box(Vector3(0.015, 0.015, 0.16), _steel, Vector3(0.0, 0.07, 0.12))
	_glow(Vector3(0.062, 0.015, 0.1), CYAN, 4.0, Vector3(0.0, 0.095, -0.1))


## Launcher: kurzer dicker Lauf mit Mündung, Trommel, stark abgewinkelter Griff (wie im Symbol)
func _model_launcher() -> void:
	_box(Vector3(0.1, 0.1, 0.26), _mat(Color(0.25, 0.27, 0.22)), Vector3(0.0, 0.06, -0.16))
	_cyl(0.052, 0.05, _steel, Vector3(0.0, 0.06, -0.31))
	_cyl(0.05, 0.08, _dark, Vector3(0.0, 0.06, 0.0))
	_box(Vector3(0.05, 0.17, 0.06), _dark, Vector3(0.0, -0.04, 0.06), Vector3(0.7, 0.0, 0.0))
	_cyl(0.04, 0.01, _emit(RED, 6.0), Vector3(0.0, 0.06, -0.34), false)


## Electron Mace: zwei übereinanderliegende Rohre mit Klammer, Pistolengriff, blaue Entladespitzen
func _model_electron_mace() -> void:
	for y: float in [0.03, 0.11]:
		_cyl(0.028, 0.34, _steel, Vector3(0.0, y, -0.2))
		_cyl(0.022, 0.03, _emit(BLUE, 7.0), Vector3(0.0, y, -0.38), false)
	_box(Vector3(0.07, 0.15, 0.05), _dark, Vector3(0.0, 0.07, -0.1))
	_box(Vector3(0.07, 0.15, 0.05), _dark, Vector3(0.0, 0.07, -0.28))
	_box(Vector3(0.045, 0.14, 0.05), _dark, Vector3(0.0, -0.06, 0.02), Vector3(0.35, 0.0, 0.0))
	_glow(Vector3(0.01, 0.07, 0.01), BLUE, 8.0, Vector3(0.0, 0.07, -0.39))


## Molecular Dissolver (MD-9): Kampfmesser nach dem Symbol – Griff mit Leuchtfenster, Knauf, Parierstück, schmale
## Klinge mit leuchtender Molekularschneide unten und abgeschrägter Spitze. Ursprung = Griff, Klinge nach -Z.
func _model_molecular_dissolver() -> void:
	_box(Vector3(0.034, 0.042, 0.12), _dark, Vector3(0.0, 0.0, 0.05))
	_glow(Vector3(0.036, 0.014, 0.065), CYAN, 3.0, Vector3(0.0, 0.0, 0.05))
	_box(Vector3(0.03, 0.05, 0.03), _steel, Vector3(0.0, 0.0, 0.125))
	_box(Vector3(0.078, 0.024, 0.018), _steel, Vector3(0.0, 0.008, -0.02))
	_box(Vector3(0.009, 0.04, 0.23), _steel, Vector3(0.0, 0.012, -0.145))
	_glow(Vector3(0.012, 0.009, 0.22), CYAN, 6.0, Vector3(0.0, -0.01, -0.145))
	_box(Vector3(0.009, 0.03, 0.06), _steel, Vector3(0.0, 0.006, -0.27), Vector3(-0.45, 0.0, 0.0))


## Persuadertron: kleines Gehäuse, langes Emitterrohr oben, Säulengriff, eisblauer Emitter (früher grün – passt
## jetzt zum blauweißen Bekehrungs-Effekt)
func _model_persuadertron() -> void:
	_cyl(0.024, 0.24, _steel, Vector3(0.0, 0.1, -0.13))
	_box(Vector3(0.05, 0.07, 0.18), _dark, Vector3(0.0, 0.03, -0.06))
	_box(Vector3(0.045, 0.15, 0.045), _dark, Vector3(0.0, -0.07, 0.0))
	_cyl(0.03, 0.02, _emit(ICE, 6.0), Vector3(0.0, 0.1, -0.26), false)
	_glow(Vector3(0.052, 0.015, 0.08), ICE, 3.0, Vector3(0.0, 0.07, -0.02))


## Persuadertron 2: wie Persuadertron, aber doppelter Emitterring, Kühlrippen und magenta
func _model_persuadertron_2() -> void:
	_cyl(0.028, 0.28, _steel, Vector3(0.0, 0.1, -0.14))
	_box(Vector3(0.055, 0.08, 0.2), _dark, Vector3(0.0, 0.03, -0.06))
	for z: float in [-0.04, 0.0, 0.04]:
		_box(Vector3(0.08, 0.012, 0.012), _steel, Vector3(0.0, 0.1, z))
	_box(Vector3(0.045, 0.15, 0.045), _dark, Vector3(0.0, -0.07, 0.0))
	for z: float in [-0.25, -0.29]:
		_cyl(0.036, 0.015, _emit(MAGENTA, 6.0), Vector3(0.0, 0.1, z), false)


## Disrupter: rundlicher Körper, zwei kleine Emitter vorn, gelbes Anzeigefeld
func _model_disrupter() -> void:
	_cyl(0.05, 0.22, _dark, Vector3(0.0, 0.04, -0.08))
	_box(Vector3(0.08, 0.06, 0.12), _dark, Vector3(0.0, 0.04, 0.02))
	for x: float in [-0.02, 0.02]:
		_cyl(0.012, 0.05, _steel, Vector3(x, 0.04, -0.21))
	_box(Vector3(0.04, 0.12, 0.045), _dark, Vector3(0.0, -0.06, 0.02), Vector3(0.2, 0.0, 0.0))
	_glow(Vector3(0.03, 0.025, 0.05), YELLOW, 5.0, Vector3(0.042, 0.05, -0.06))


## Chromotap: Pistolenkörper mit drei Greifklauen vorn, dazwischen ein Kern in BERNSTEIN wie die Zeitblase (seit 2026-10-19,
## vorher rot für den Lebenssauger) und ein feiner Zeitring hinter den Klauen
func _model_chromotap() -> void:
	_box(Vector3(0.06, 0.09, 0.2), _dark, Vector3(0.0, 0.04, -0.06))
	for a: float in [0.0, TAU / 3.0, TAU * 2.0 / 3.0]:
		var claw := _box(Vector3(0.015, 0.015, 0.12), _steel, Vector3(cos(a) * 0.035, 0.04 + sin(a) * 0.035, -0.2))
		claw.rotation = Vector3(-sin(a) * 0.35, cos(a) * 0.35, 0.0)
	_box(Vector3(0.045, 0.15, 0.05), _dark, Vector3(0.0, -0.07, 0.02), Vector3(0.35, 0.0, 0.0))
	_cyl(0.045, 0.012, _emit(AMBER, 3.0), Vector3(0.0, 0.04, -0.165), false)
	_glow(Vector3(0.03, 0.03, 0.03), AMBER, 6.0, Vector3(0.0, 0.04, -0.18))


## Stasis Field: kastenförmiger Projektor mit breiter blauer Frontplatte und Griff
func _model_stasis_field() -> void:
	_box(Vector3(0.1, 0.1, 0.16), _dark, Vector3(0.0, 0.05, -0.08))
	_box(Vector3(0.12, 0.12, 0.02), _steel, Vector3(0.0, 0.05, -0.17))
	_glow(Vector3(0.09, 0.09, 0.01), BLUE, 5.0, Vector3(0.0, 0.05, -0.185))
	_box(Vector3(0.045, 0.14, 0.05), _dark, Vector3(0.0, -0.06, 0.0), Vector3(0.3, 0.0, 0.0))


## Displacertron: Projektor mit zwei Spulenringen und violettem Zeitkern
func _model_displacertron() -> void:
	_box(Vector3(0.09, 0.09, 0.18), _dark, Vector3(0.0, 0.05, -0.08))
	for z: float in [-0.18, -0.24]:
		_cyl(0.05, 0.02, _emit(PURPLE, 5.0), Vector3(0.0, 0.05, z), false)
	_cyl(0.018, 0.12, _steel, Vector3(0.0, 0.05, -0.22))
	_box(Vector3(0.045, 0.14, 0.05), _dark, Vector3(0.0, -0.06, 0.0), Vector3(0.3, 0.0, 0.0))


# ==============================================================================
#  AUSRÜSTUNG (am Gürtel)
# ==============================================================================

## Clone Shield: flaches Kartengerät mit Bildschirm
func _model_clone_shield() -> void:
	_box(Vector3(0.1, 0.02, 0.15), _mat(Color(0.3, 0.32, 0.36)), Vector3(0.0, 0.0, -0.04))
	_glow(Vector3(0.05, 0.005, 0.07), CYAN, 4.0, Vector3(0.015, 0.012, -0.06))
	_glow(Vector3(0.02, 0.005, 0.02), GREEN, 4.0, Vector3(-0.03, 0.012, 0.0))


## Cerberus IFF: zusammengeklappter Wachturm – Geschützkopf mit Lauf auf drei Standbeinen
func _model_cerberus_iff() -> void:
	_box(Vector3(0.1, 0.06, 0.1), _dark, Vector3(0.0, 0.06, 0.0))
	_cyl(0.012, 0.1, _steel, Vector3(0.0, 0.07, -0.09))
	_glow(Vector3(0.05, 0.015, 0.01), RED, 6.0, Vector3(0.0, 0.08, -0.051))
	for a: float in [0.0, TAU / 3.0, TAU * 2.0 / 3.0]:
		var leg := _box(Vector3(0.012, 0.1, 0.012), _steel, Vector3(cos(a) * 0.03, -0.01, sin(a) * 0.03))
		leg.rotation = Vector3(sin(a) * 0.4, 0.0, -cos(a) * 0.4)


## Satelite Rain: Aktivator mit kleiner Satellitenschüssel und Antennenstäben
func _model_satelite_rain() -> void:
	_box(Vector3(0.04, 0.12, 0.04), _dark, Vector3(0.0, -0.02, 0.0))
	var dish := _cyl(0.06, 0.015, _steel, Vector3(0.0, 0.07, -0.02), true, Vector3.UP)
	dish.rotation = Vector3(-0.6, 0.0, 0.0)
	_cyl(0.006, 0.18, _steel, Vector3(0.0, 0.07, -0.02), true, Vector3.RIGHT)
	_glow(Vector3(0.02, 0.02, 0.02), YELLOW, 6.0, Vector3(0.0, 0.1, -0.05))


## Knockout Gas: Kapsel mit Endkappen und grünem Band
func _model_knockout_gas() -> void:
	_gas_capsule(_mat(Color(0.35, 0.38, 0.3)), GREEN)


## Psycho Gas: Kapsel mit Wabenfenster in Pink
func _model_psycho_gas() -> void:
	_gas_capsule(_mat(Color(0.35, 0.28, 0.35)), MAGENTA)
	for x: float in [-0.02, 0.02]:
		_glow(Vector3(0.015, 0.015, 0.015), MAGENTA, 6.0, Vector3(x, 0.045, -0.02))


## Nuclear Grenade: Kapsel mit leuchtender gelber Kugel in der Mitte
func _model_nuclear_grenade() -> void:
	_cyl(0.022, 0.2, _steel, Vector3(0.0, 0.0, 0.0))
	for z: float in [-0.1, 0.1]:
		_cyl(0.03, 0.03, _dark, Vector3(0.0, 0.0, z))
	var core := MeshFactory.instance(MeshFactory.sphere(0.05, 0.1), _emit(YELLOW, 5.0), Vector3.ZERO, false)
	_root.add_child(core)


## Medikit: weißer Koffer mit rotem Kreuz
func _model_medikit() -> void:
	_box(Vector3(0.07, 0.14, 0.2), _mat(Color(0.88, 0.88, 0.92)), Vector3(0.0, 0.0, -0.02))
	_glow(Vector3(0.075, 0.08, 0.025), RED, 5.0, Vector3(0.0, 0.0, -0.02))
	_glow(Vector3(0.075, 0.025, 0.08), RED, 5.0, Vector3(0.0, 0.0, -0.02))


## Auto Medikit: Koffer mit seitlichen Klammern zum Umschnallen und hellem Kreuz
func _model_auto_medikit() -> void:
	_box(Vector3(0.07, 0.13, 0.19), _mat(Color(0.8, 0.82, 0.88)), Vector3(0.0, 0.0, -0.02))
	for z: float in [-0.13, 0.09]:
		_box(Vector3(0.08, 0.15, 0.02), _steel, Vector3(0.0, 0.0, z))
	_glow(Vector3(0.075, 0.07, 0.02), CYAN, 5.0, Vector3(0.0, 0.0, -0.02))
	_glow(Vector3(0.075, 0.02, 0.07), CYAN, 5.0, Vector3(0.0, 0.0, -0.02))


## High Explosive: runde Sprengladung mit Zünderblock und rotem Timer
func _model_high_explosive() -> void:
	_cyl(0.07, 0.06, _mat(Color(0.3, 0.3, 0.25)), Vector3(0.0, 0.0, 0.0), true, Vector3.UP)
	_box(Vector3(0.06, 0.03, 0.05), _dark, Vector3(0.0, 0.045, 0.0))
	_glow(Vector3(0.03, 0.01, 0.02), RED, 8.0, Vector3(0.0, 0.065, 0.0))


## Ion Mine: zahnradförmige Scheibe mit blauem Kern
func _model_ion_mine() -> void:
	_cyl(0.06, 0.03, _dark, Vector3.ZERO, true, Vector3.UP)
	for k in 8:
		var a := TAU * k / 8.0
		var tooth := _box(Vector3(0.025, 0.028, 0.03), _steel, Vector3(cos(a) * 0.07, 0.0, sin(a) * 0.07))
		tooth.rotation.y = -a
	_cyl(0.025, 0.035, _emit(BLUE, 6.0), Vector3.ZERO, false, Vector3.UP)


## REMOTE EXPLOSIVE (Nutzer 2026-10-19: „ich habe eine neue waffe sie heißt: Remote Explosive …“): Das Handmodell ist der ZÜNDER –
## schmales Kästchen mit Tastenfeld, rotem Auslöseknopf unter aufgeklappter Schutzkappe, Antenne nach vorn und einer LED. Die LED
## heißt "DetonatorLed": remote_bombs.gd lässt sie rot blinken, solange eine Bombe des Agenten scharf haftet (sonst glimmt sie
## nur). Das angeheftete Paket (Sprengstoffblock, Elektronik, Magnetklammern, Antenne) baut remote_bombs.gd selbst.
func _model_remote_explosive() -> void:
	_box(Vector3(0.055, 0.03, 0.12), _dark, Vector3(0.0, 0.0, -0.03))
	_box(Vector3(0.045, 0.006, 0.05), _steel, Vector3(0.0, 0.017, -0.05))
	_cyl(0.011, 0.01, _emit(RED, 2.5), Vector3(0.0, 0.019, -0.002), false, Vector3.UP)
	_box(Vector3(0.03, 0.004, 0.03), _steel, Vector3(0.0, 0.032, 0.02), Vector3(-0.85, 0.0, 0.0))
	var led := _cyl(0.006, 0.006, _emit(Color(0.4, 0.04, 0.04), 0.6), Vector3(0.016, 0.019, -0.082), false, Vector3.UP)
	led.name = "DetonatorLed"
	_cyl(0.004, 0.13, _steel, Vector3(0.016, 0.006, -0.155))
	_cyl(0.007, 0.012, _dark, Vector3(0.016, 0.006, -0.222))


## Razor Wire: Drahtrolle mit Stacheln
func _model_razor_wire() -> void:
	_cyl(0.045, 0.08, _steel, Vector3.ZERO, true, Vector3.RIGHT)
	for k in 6:
		var a := TAU * k / 6.0
		_box(Vector3(0.09, 0.012, 0.012), _steel, Vector3(0.0, sin(a) * 0.055, cos(a) * 0.055))
	_cyl(0.015, 0.09, _emit(Color(0.85, 0.9, 1.0), 3.0), Vector3.ZERO, false, Vector3.RIGHT)


## Trigger Wire: schmale Spule mit abgesetzten Leuchtsegmenten
func _model_trigger_wire() -> void:
	_cyl(0.035, 0.05, _dark, Vector3.ZERO, true, Vector3.RIGHT)
	for k in 4:
		_glow(Vector3(0.012, 0.012, 0.025), ORANGE, 6.0, Vector3(0.0, 0.04, -0.045 + k * 0.03))
	_box(Vector3(0.01, 0.01, 0.16), _steel, Vector3(0.0, 0.04, 0.0))


# ==============================================================================
#  BAUSTEINE
# ==============================================================================

func _gas_capsule(body: Material, glow: Color) -> void:
	_cyl(0.04, 0.15, body, Vector3.ZERO)
	for z: float in [-0.085, 0.085]:
		_cyl(0.045, 0.02, _steel, Vector3(0.0, 0.0, z))
	_cyl(0.042, 0.03, _emit(glow, 4.0), Vector3.ZERO, false)


func _mat(color: Color) -> StandardMaterial3D:
	return _m.make(color, 0.5, 0.4)


func _emit(color: Color, energy: float) -> Material:
	return _m.emissive(color, energy)


func _box(size: Vector3, mat: Material, pos: Vector3, rot := Vector3.ZERO) -> MeshInstance3D:
	var part := MeshFactory.instance(MeshFactory.box(size), mat, pos)
	part.rotation = rot
	_root.add_child(part)
	return part


## Leuchtteil (Box) ohne Schatten
func _glow(size: Vector3, color: Color, energy: float, pos: Vector3) -> MeshInstance3D:
	var part := MeshFactory.instance(MeshFactory.box(size), _emit(color, energy), pos, false)
	_root.add_child(part)
	return part


## Zylinder entlang axis (Standard: Laufrichtung Z)
func _cyl(radius: float, length: float, mat: Material, pos: Vector3, casts_shadow := true, axis := Vector3.BACK) -> MeshInstance3D:
	var part := MeshFactory.instance(MeshFactory.cylinder(radius, length), mat, pos, casts_shadow)
	if axis == Vector3.BACK:
		part.rotation.x = PI / 2.0
	elif axis == Vector3.RIGHT:
		part.rotation.z = PI / 2.0
	_root.add_child(part)
	return part
