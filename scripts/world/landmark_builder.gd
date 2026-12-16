extends RefCounted
## landmark_builder.gd – Baut die Wahrzeichen aus districts.gd. Jedes Wahrzeichen hat ein eigenes Skript
## scripts/world/landmarks/<key>.gd mit
##   static func build(ctx, buildings, parent: Node3D, center: Vector3, lot: float) -> Dictionary
##     ctx        BuildContext (rng, materials, lights, interiors, pick, pick_neon)
##     buildings  BuildingBuilder: build(parent, name, base, size, fronts, street_level) liefert ein normales Gebäude
##                (mit begehbarem Erdgeschoss, wenn street_level) – Zentralen brauchen so einen Kern als "hq_body"
##     parent     Gehweg-Navigation (Weltkoordinaten); center = Platzmitte auf Gehweghöhe; lot = bebaubare Kantenlänge
##   Rückgabe: {"hq_body": StaticBody3D oder null, "label_height": Höhe für den Namenszug}
## Fehlt das Skript, steht dort ein schlichter Platzhalter (damit die Stadt und die Zentralen trotzdem funktionieren).

const Config = preload("res://scripts/config.gd")
const BuildContext = preload("res://scripts/util/build_context.gd")
const BuildingBuilder = preload("res://scripts/world/building_builder.gd")

var _ctx: BuildContext
var _buildings: BuildingBuilder


func _init(ctx: BuildContext, buildings: BuildingBuilder) -> void:
	_ctx = ctx
	_buildings = buildings


func build(landmark: Dictionary, parent: Node3D, center: Vector3, lot: float) -> Dictionary:
	var path := "res://scripts/world/landmarks/%s.gd" % landmark["key"]
	if ResourceLoader.exists(path):
		var script: GDScript = load(path)
		# can_instantiate() ist falsch, wenn das Skript Fehler hat -> lieber Platzhalter als gar keine Stadt
		if script != null and script.can_instantiate():
			var result = script.build(_ctx, _buildings, parent, center, lot)
			if result is Dictionary:
				return result
		push_warning("Wahrzeichen '%s' konnte nicht gebaut werden – Platzhalter" % landmark["key"])
	return _placeholder(landmark, parent, center, lot)


func _placeholder(landmark: Dictionary, parent: Node3D, center: Vector3, lot: float) -> Dictionary:
	var side := minf(lot, 18.0)
	var height := 14.0
	var body := _buildings.build(parent, "Landmark_%s" % landmark["key"], center, Vector3(side, height, side),
		[Vector3.RIGHT, Vector3.BACK, Vector3.LEFT, Vector3.FORWARD])
	return {"hq_body": body, "label_height": height + 3.0}
