@tool
extends EditorPlugin
## These directories deliberately have .gdignore. The runtime opens their source
## files with FileAccess / GLTFDocument, so the PCK needs the original files.

class RuntimeFiles extends EditorExportPlugin:
	var count := 0

	func _get_name() -> String:
		return "SW2RuntimeFiles"

	func _include_dir(path: String) -> void:
		for file in DirAccess.get_files_at(path):
			if file != "scan.json" and file.get_extension() in ["glb", "png", "json"]:
				var resource := path.path_join(file)
				add_file(resource, FileAccess.get_file_as_bytes(resource), false)
				count += 1

	func _export_begin(_features: PackedStringArray, _is_debug: bool, _path: String, _flags: int) -> void:
		count = 0
		for dir in ["assets/models/bodies", "assets/models/heads", "assets/holo_dancer",
				"assets/swars_objects", "assets/swars_objects/models",
				"assets/swars_objects/atlas", "assets/swars_objects/thumbs"]:
			_include_dir("res://" + dir)
		print("SW2_RAW_FILES ",count)

var exporter := RuntimeFiles.new()

func _enter_tree() -> void:
	add_export_plugin(exporter)

func _exit_tree() -> void:
	remove_export_plugin(exporter)
