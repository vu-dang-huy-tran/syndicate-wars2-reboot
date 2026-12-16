extends RefCounted
## cargo.gd – MISSIONSGEGENSTÄNDE: Dinge, die ein Agent aufhebt, in der linken Hand trägt und irgendwo hinbringt
## (Nutzerwunsch 2026-10-12: „in einer Mission muss ich einen Koffer aus einer Zentrale stehlen und zu einem Punkt bringen“).
##
## KEINE WAFFEN: Sie stehen bewusst NICHT in weapons.gd – sonst tauchten sie im Laden, in der Waffenkammer des Briefings,
## im Waffenmenü, bei Strg+Zahl, in den Lagern der Zentralen und im Inventar der Gefallenen auf. Sie teilen sich mit den
## Waffen nur den Weg in der Welt: Im Missionsformat stehen sie in items[] (Feld "weapon" = Kennung von hier), am Boden
## liegen sie als weapon_drops.Drop (cargo = true) und werden mit derselben Maus aufgehoben.
##   Weapons.display_name / description fallen für diese Kennungen auf hier zurück, WeaponModel.build baut ihr Modell
##   über build() – so zeigen Editor, Fundstück-Tafel und Briefing den Koffer, ohne dass jede Stelle davon wissen muss.
##
## MODELL-KONVENTION (build): Ursprung = Griff (die Hand), der Koffer hängt darunter (−Y). Dicke entlang X, Höhe entlang Y,
## Länge entlang Z – so hängt er neben dem Bein wie ein Aktenkoffer, die breite Seite zum Körper. weapon_drops legt ihn wie
## eine Waffe um Z gedreht ab (X → Y): dann liegt er flach auf der breiten Seite.
##
## Felder je Eintrag:
##   name / short  Anzeigename (englisch, wie alle Spieltexte) / kurz für enge Stellen (Kachel)
##   text          Beschreibung für Editor und Fundstück-Tafel
##   size          Außenmaß des Körpers (Dicke X, Höhe Y, Länge Z) in Metern, ohne Griff
##   body / trim   Farbe des Körpers / der Kanten und Schlösser
##   glow          Leuchtfarbe (Statusdiode, Leuchtstreifen); a = 0 → keine
##   handle        true = Tragegriff oben (Koffer); false = wird am Körper gehalten (Datenkern)
##   grid          Felder im Inventar-Raster (Breite x Höhe, inventory.gd – Nutzer 2026-10-12: „wie bei Diablo 2“)
##   weight        Gewicht in kg (zählt unten im Inventar mit, wie die Waffen in weapons.gd)

const MeshFactory = preload("res://scripts/util/mesh_factory.gd")

const CARGO := {
	"briefcase": {"name": "Briefcase", "short": "Briefcase",
		"text": "Locked executive briefcase. Whatever is inside, someone wants it back – carry it in hand and bring it where the mission says.",
		"size": Vector3(0.1, 0.32, 0.44), "body": Color(0.07, 0.065, 0.06), "trim": Color(0.62, 0.6, 0.55),
		"glow": Color(0.2, 0.9, 1.0), "handle": true, "grid": Vector2i(4, 3), "weight": 3.5},
	"metal_case": {"name": "Metal Case", "short": "Metal Case",
		"text": "Ribbed aluminium transport case with combination locks. Heavy-duty, the kind used for cash, samples or prototype parts.",
		"size": Vector3(0.14, 0.36, 0.5), "body": Color(0.62, 0.64, 0.68), "trim": Color(0.28, 0.29, 0.32),
		"glow": Color(1.0, 0.85, 0.15, 0.0), "handle": true, "grid": Vector2i(4, 3), "weight": 7.0},
	"secure_case": {"name": "Secure Case", "short": "Secure Case",
		"text": "Corporate security case with a glowing seal strip and biometric lock. Its tracker blinks – the owner will know it has moved.",
		"size": Vector3(0.12, 0.34, 0.46), "body": Color(0.12, 0.13, 0.17), "trim": Color(0.45, 0.46, 0.5),
		"glow": Color(1.0, 0.12, 0.15), "handle": true, "grid": Vector2i(4, 3), "weight": 5.0},
	"data_core": {"name": "Data Core", "short": "Data Core",
		"text": "Shielded data core – a glowing cylinder of encrypted storage pulled from a server rack. Small, but it is what the mission is about.",
		"size": Vector3(0.12, 0.26, 0.12), "body": Color(0.16, 0.17, 0.2), "trim": Color(0.5, 0.52, 0.58),
		"glow": Color(0.3, 1.0, 0.45), "handle": false, "grid": Vector2i(2, 3), "weight": 1.5},
}

## Höhe des Tragegriffs über dem Körper (build) – auch für hang_depth
const HANDLE_H := 0.05

static var _ids: Array[String] = []


static func has(cargo_id: String) -> bool:
	return CARGO.has(cargo_id)


## Alle Kennungen in Katalog-Reihenfolge (Editor-Listen).
static func ids() -> Array[String]:
	if _ids.is_empty():
		for cargo_id: String in CARGO:
			_ids.append(cargo_id)
	return _ids


static func display_name(cargo_id: String) -> String:
	return String(CARGO[cargo_id]["name"]) if CARGO.has(cargo_id) else cargo_id


static func short_name(cargo_id: String) -> String:
	if not CARGO.has(cargo_id):
		return cargo_id
	return String(CARGO[cargo_id].get("short", CARGO[cargo_id]["name"]))


static func description(cargo_id: String) -> String:
	return String(CARGO[cargo_id]["text"]) if CARGO.has(cargo_id) else ""


## Felder im Inventar-Raster (Breite x Höhe).
static func grid_of(cargo_id: String) -> Vector2i:
	return CARGO[cargo_id].get("grid", Vector2i(4, 3)) if CARGO.has(cargo_id) else Vector2i(4, 3)


## Gewicht in kg.
static func weight_of(cargo_id: String) -> float:
	return float(CARGO[cargo_id].get("weight", 3.0)) if CARGO.has(cargo_id) else 0.0


## Außenmaß ohne Griff (Dicke X, Höhe Y, Länge Z).
static func size_of(cargo_id: String) -> Vector3:
	return CARGO[cargo_id]["size"] if CARGO.has(cargo_id) else Vector3(0.1, 0.3, 0.4)


## Wie weit der Gegenstand unter den Griff reicht (Unterkante, Meter, Figur 1,8 m): Koffer = Griff + Körper, der Datenkern
## hängt zu drei Vierteln unter der Hand (build). agent._hang_cargo hält damit die Unterkante über dem Boden.
static func hang_depth(cargo_id: String) -> float:
	var spec: Dictionary = CARGO.get(cargo_id, CARGO["briefcase"])
	var size: Vector3 = spec["size"]
	if not bool(spec.get("handle", true)):
		return size.y * 0.75
	return HANDLE_H + size.y


## Das Modell (siehe MODEL-KONVENTION oben). materials = MaterialLibrary (make / emissive).
static func build(cargo_id: String, materials) -> Node3D:
	var spec: Dictionary = CARGO.get(cargo_id, CARGO["briefcase"])
	var root := Node3D.new()
	root.name = "Cargo_" + cargo_id
	var size: Vector3 = spec["size"]
	var body_mat: Material = materials.make(spec["body"], 0.45, 0.35)
	var trim_mat: Material = materials.make(spec["trim"], 0.35, 0.8)
	var glow: Color = spec["glow"]
	if not bool(spec.get("handle", true)):
		# Datenkern: aufrechter Zylinder, die Hand umfasst seine Mitte; Leuchtring und Kappen
		var core := MeshFactory.instance(MeshFactory.cylinder(size.x * 0.5, size.y), body_mat, Vector3(0.0, -size.y * 0.25, 0.0))
		root.add_child(core)
		for y: float in [size.y * 0.25 - 0.012, -size.y * 0.75 + 0.012]:
			root.add_child(MeshFactory.instance(MeshFactory.cylinder(size.x * 0.56, 0.024), trim_mat, Vector3(0.0, y, 0.0)))
		if glow.a > 0.0:
			root.add_child(MeshFactory.instance(MeshFactory.cylinder(size.x * 0.52, size.y * 0.5), materials.emissive(glow, 3.0),
				Vector3(0.0, -size.y * 0.25, 0.0), false))
		return root
	# Koffer: Körper hängt unter dem Griff, Griff als flacher Bügel oben, Kanten und Schlösser im Kantenmaterial
	var handle_h := HANDLE_H
	var center := Vector3(0.0, -handle_h - size.y * 0.5, 0.0)
	root.add_child(MeshFactory.instance(MeshFactory.box(size), body_mat, center))
	# Kantenleisten oben und unten (etwas breiter als der Körper – von oben gesehen die Kontur)
	for y: float in [center.y + size.y * 0.5 - 0.012, center.y - size.y * 0.5 + 0.012]:
		root.add_child(MeshFactory.instance(MeshFactory.box(Vector3(size.x + 0.012, 0.024, size.z + 0.012)), trim_mat,
			Vector3(0.0, y, 0.0)))
	# Griff: zwei Stege und der Bügel
	for z: float in [-0.06, 0.06]:
		root.add_child(MeshFactory.instance(MeshFactory.box(Vector3(0.025, handle_h, 0.02)), trim_mat,
			Vector3(0.0, -handle_h * 0.5, z), false))
	root.add_child(MeshFactory.instance(MeshFactory.box(Vector3(0.03, 0.022, 0.15)), body_mat, Vector3(0.0, -0.011, 0.0), false))
	# Schlösser auf beiden breiten Seiten
	for side: float in [-1.0, 1.0]:
		for z: float in [-size.z * 0.3, size.z * 0.3]:
			root.add_child(MeshFactory.instance(MeshFactory.box(Vector3(0.012, 0.03, 0.04)), trim_mat,
				Vector3(side * (size.x * 0.5 + 0.004), center.y + size.y * 0.5 - 0.045, z), false))
	if glow.a > 0.0:
		# Statusdiode bzw. Siegelstreifen: auf beiden breiten Seiten, damit man ihn von oben in jeder Lage sieht
		for side: float in [-1.0, 1.0]:
			root.add_child(MeshFactory.instance(MeshFactory.box(Vector3(0.008, 0.018, size.z * 0.55)),
				materials.emissive(glow, 4.0), Vector3(side * (size.x * 0.5 + 0.005), center.y - size.y * 0.15, 0.0), false))
	return root
