@tool
extends EditorPlugin
## plugin.gd – meldet beim Editor den Export-Schritt an, der ffmpeg neben die exportierte Spiel-EXE legt
## (ffmpeg_export.gd). Ohne ffmpeg meldet F12 auf fremden Rechnern nur „RECORDING FAILED – ffmpeg not found“:
## Die Aufnahme (scripts/util/screen_recorder.gd) sucht ffmpeg unter anderem NEBEN der EXE.

const FfmpegExport = preload("res://addons/sw2_ffmpeg_export/ffmpeg_export.gd")

var _exporter: EditorExportPlugin


func _enter_tree() -> void:
	_exporter = FfmpegExport.new()
	add_export_plugin(_exporter)


func _exit_tree() -> void:
	if _exporter != null:
		remove_export_plugin(_exporter)
		_exporter = null
