@tool
extends EditorExportPlugin
## ffmpeg_export.gd – Export-Schritt: Nach einem WINDOWS-Export liegt ffmpeg.exe neben der Spiel-EXE, dazu eine kurze
## Lizenz-Notiz. Die F12-Aufnahme (scripts/util/screen_recorder.gd, _find_ffmpeg) prüft „neben der EXE“ als zweite
## Stelle – damit nimmt das Spiel auf jedem Rechner auf, auch ohne installiertes ffmpeg.
##
## WOHER: dieselbe Suchreihenfolge wie die Aufnahme (SW2_FFMPEG, PATH, WinGet, pip-Paket imageio_ffmpeg, C:/ffmpeg,
## Programme/ffmpeg). Absichtlich KEINE Kopie im Projekt (87 MB): Sie landete sonst im .pck und in jeder Sicherung.
## Fehlt ffmpeg auf dem Bau-Rechner, bricht der Export NICHT ab – es gibt nur eine Warnung im Ausgabefenster.

const LICENSE_NOTE := """ffmpeg.exe is a build of FFmpeg (https://ffmpeg.org).
It is used only by the F12 screen recorder of the game to encode videos.
FFmpeg is licensed under the GNU LGPL v2.1 or later; builds that include libx264 (like this one, if it lists
'--enable-gpl' in 'ffmpeg -version') are licensed under the GNU GPL v3. The FFmpeg source code is available at
https://ffmpeg.org/download.html. Deleting ffmpeg.exe only disables F12 recording.
"""

var _target_dir := ""


func _get_name() -> String:
	return "SW2FfmpegExport"


func _export_begin(features: PackedStringArray, _is_debug: bool, path: String, _flags: int) -> void:
	_target_dir = ""
	if not features.has("windows"):
		return
	# path kann relativ zum Projekt sein (export_presets.cfg: "../main.exe") oder res://…
	var absolute := path
	if path.begins_with("res://") or path.begins_with("user://"):
		absolute = ProjectSettings.globalize_path(path)
	elif not path.is_absolute_path():
		absolute = ProjectSettings.globalize_path("res://").path_join(path)
	_target_dir = absolute.simplify_path().get_base_dir()


func _export_end() -> void:
	if _target_dir == "":
		return
	var dir := _target_dir
	_target_dir = ""
	var source := find_ffmpeg()
	if source == "":
		push_warning("SW2-Export: ffmpeg nicht gefunden – F12-Aufnahme funktioniert auf fremden Rechnern nicht. "
			+ "SW2_FFMPEG setzen oder ffmpeg installieren (z. B. pip install imageio-ffmpeg).")
		return
	var target := dir.path_join("ffmpeg.exe")
	if source.simplify_path() == target.simplify_path():
		return
	# Gleich große Datei schon da: nicht bei jedem Export 87 MB neu schreiben
	if FileAccess.file_exists(target) and _size(target) == _size(source):
		print("SW2-Export: ffmpeg.exe liegt schon neben der EXE (%s)" % target)
	else:
		var err := DirAccess.copy_absolute(source, target)
		if err != OK:
			push_warning("SW2-Export: ffmpeg.exe konnte nicht kopiert werden (%s → %s): %s" % [source, target,
				error_string(err)])
			return
		print("SW2-Export: ffmpeg.exe neben die EXE gelegt (%s, %.0f MB)" % [target, _size(target) / 1048576.0])
	var note := FileAccess.open(dir.path_join("ffmpeg_LICENSE.txt"), FileAccess.WRITE)
	if note != null:
		note.store_string(LICENSE_NOTE)
		note.close()


static func _size(path: String) -> int:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return -1
	var length := file.get_length()
	file.close()
	return length


## Suche wie screen_recorder.gd _find_ffmpeg – hier eigens, weil Editor-Skripte (@tool) keine Spielskripte laden sollen
static func find_ffmpeg() -> String:
	var candidates := PackedStringArray()
	candidates.append(OS.get_environment("SW2_FFMPEG"))
	for dir: String in OS.get_environment("PATH").split(";", false):
		candidates.append(dir.strip_edges().trim_prefix("\"").trim_suffix("\"").path_join("ffmpeg.exe"))
	var local := OS.get_environment("LOCALAPPDATA").replace("\\", "/")
	var roaming := OS.get_environment("APPDATA").replace("\\", "/")
	candidates.append(local.path_join("Microsoft/WinGet/Links/ffmpeg.exe"))
	for root: String in [local.path_join("Programs/Python"), roaming.path_join("Python")]:
		if not DirAccess.dir_exists_absolute(root):
			continue
		for version: String in DirAccess.get_directories_at(root):
			for site: String in ["Lib/site-packages", "site-packages"]:
				var bin := root.path_join(version).path_join(site).path_join("imageio_ffmpeg/binaries")
				if not DirAccess.dir_exists_absolute(bin):
					continue
				for file: String in DirAccess.get_files_at(bin):
					if file.begins_with("ffmpeg") and file.ends_with(".exe"):
						candidates.append(bin.path_join(file))
	candidates.append("C:/ffmpeg/bin/ffmpeg.exe")
	candidates.append(OS.get_environment("ProgramFiles").replace("\\", "/").path_join("ffmpeg/bin/ffmpeg.exe"))
	for candidate: String in candidates:
		var path := candidate.strip_edges().replace("\\", "/")
		if not path.is_absolute_path():
			continue
		if DirAccess.dir_exists_absolute(path):
			path = path.path_join("ffmpeg.exe")
		if FileAccess.file_exists(path):
			return path
	return ""
