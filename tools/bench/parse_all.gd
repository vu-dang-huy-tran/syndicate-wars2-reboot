extends SceneTree
## parse_all.gd – lädt JEDES GDScript des Projekts einmal (ein Prozess statt eines --check-only je Datei) und meldet, welche
## sich nicht übersetzen lassen. Aufruf:
##   godot --headless --path . --script res://tools/bench/parse_all.gd
## Ausgabe: "PARSEALL ok N" bzw. je kaputter Datei "PARSEFAIL <pfad>" (die Fehlerzeilen davor druckt Godot selbst). Exitcode 1 bei Fehlern.

const SKIP := ["res://.godot", "res://backups", "res://addons", "res://tools/bench/parse_all.gd", "res://tools/bench/perfplay.gd"]


func _initialize() -> void:
	var paths: Array[String] = []
	_collect("res://", paths)
	var bad := 0
	for p in paths:
		var s = ResourceLoader.load(p, "", ResourceLoader.CACHE_MODE_IGNORE)
		if s == null or not (s is GDScript) or not (s as GDScript).can_instantiate() and not _is_abstract_ok(s):
			bad += 1
			print("PARSEFAIL ", p)
	print("PARSEALL %s %d Dateien, %d kaputt" % ["ok" if bad == 0 else "FEHLER", paths.size(), bad])
	quit(1 if bad > 0 else 0)


func _is_abstract_ok(s) -> bool:
	# Skripte ohne Instanz (nur static) lassen sich trotzdem instanzieren – can_instantiate false heißt hier: nicht übersetzt
	return false


func _collect(dir: String, out: Array[String]) -> void:
	for skip in SKIP:
		if dir.begins_with(skip):
			return
	var d := DirAccess.open(dir)
	if d == null:
		return
	for f in d.get_files():
		var p := dir.path_join(f)
		if f.ends_with(".gd") and not SKIP.has(p):
			out.append(p)
	for sub in d.get_directories():
		_collect(dir.path_join(sub), out)
