extends RefCounted
## audio_loader.gd – Lädt Audiodateien für Musik und Soundeffekte.
## Normalfall: die vom Editor importierte Datei (funktioniert auch im Export).
## Fallback: Rohdaten direkt aus der Datei lesen – falls der Editor sie noch nicht importiert hat
## oder die Import-Daten in .godot/ fehlen (z. B. nach frischem Git-Clone, .godot/ ist ignoriert).
##
## MISSIONSAUDIO (Zwischensequenzen, Regel-Aktionen SOUND/MUSIC): Missionen speichern einen virtuellen Pfad, etwa
## "res://missions/audio/gate_alarm.ogg" oder "res://audio/sfx/horn.wav". resolve_path findet die Datei auch dann, wenn
## sie im exportierten Spiel unter user://missions/audio/ liegt (res:// ist dort nur lesbar – import_file legt neue
## Dateien darum dort ab). list_audio_files liefert die Auswahl für den Editor, import_file holt eine Datei von der
## Platte in den Missionsordner. Diese Datei lädt mission_data.gd NICHT (mission_data lädt sie – kein Zyklus);
## Missionsordner und Dateinamen-Slug stehen deshalb hier noch einmal.

const AUDIO_EXTS := ["ogg", "wav", "mp3"]

## Missionsaudio: im Editor-Lauf offen im Projekt (wird importiert und gepackt), im Export unter user://.
const RES_AUDIO_DIR := "res://missions/audio/"
const USER_AUDIO_DIR := "user://missions/audio/"
## Spielbibliothek, Unterordner bestimmen die Gruppe in der Auswahl (list_audio_files)
const LIBRARY_DIR := "res://audio/"

const GROUP_MISSION := "MISSION AUDIO"
const GROUP_SFX := "SFX"
const GROUP_WEAPONS := "WEAPONS"
const GROUP_COMBAT := "COMBAT"
const GROUP_MUSIC := "MUSIC"
const GROUP_AMBIENCE := "AMBIENCE"
## Reihenfolge der Gruppen in der Auswahl: das Eigene zuerst, dann die Bibliothek
const AUDIO_GROUPS := [GROUP_MISSION, GROUP_SFX, GROUP_WEAPONS, GROUP_COMBAT, GROUP_MUSIC, GROUP_AMBIENCE]
## Ordner unter res://audio/ -> Gruppe (der tiefste passende gewinnt; Unbekanntes landet bei SFX)
const LIBRARY_GROUPS := {
	"sfx/weapons": GROUP_WEAPONS,
	"sfx/combat": GROUP_COMBAT,
	"sfx": GROUP_SFX,
	"music": GROUP_MUSIC,
	"ambience": GROUP_AMBIENCE,
}
const LIST_DEPTH := 6   # Rekursionsgrenze beim Durchsuchen der Bibliothek (Schutz gegen verirrte Verknüpfungen)


static func load_stream(path: String) -> AudioStream:
	var real := resolve_path(path)
	if real == "":
		return null
	if can_load_imported(real):
		var imported := load(real) as AudioStream
		if imported != null:
			return imported
	if not FileAccess.file_exists(real):
		return null
	match real.get_extension().to_lower():
		"mp3":
			var mp3 := AudioStreamMP3.new()
			mp3.data = FileAccess.get_file_as_bytes(real)
			return mp3
		"wav":
			return AudioStreamWAV.load_from_file(real)
		"ogg":
			# Ohne Import (frisch nach res:// kopiert, oder user:// im Export) – sonst käme hier null zurück
			return AudioStreamOggVorbis.load_from_file(real)
	return null


## Wo liegt die Datei wirklich? "" = nirgends. Reihenfolge: der Pfad wie angegeben (importiert ODER roh), dann
## user://missions/audio/<datei> (im exportierten Spiel importierte Dateien), dann res://missions/audio/<datei>
## (mitgelieferte). So bleibt eine Mission spielbar, egal in welchem der beiden Missionsordner ihr Ton gelandet ist.
static func resolve_path(path: String) -> String:
	path = path.strip_edges()
	if path == "":
		return ""
	if _exists(path):
		return path
	var file := path.get_file()
	if file == "" or not AUDIO_EXTS.has(file.get_extension().to_lower()):
		return ""
	for dir: String in [USER_AUDIO_DIR, RES_AUDIO_DIR]:
		var candidate := dir + file
		if candidate != path and _exists(candidate):
			return candidate
	return ""


## Vorhanden – importiert (im Export liegt nur die .import-Umleitung, FileAccess sieht die Quelle dort NICHT) oder roh.
static func _exists(path: String) -> bool:
	if not (path.begins_with("res://") or path.begins_with("user://")):
		return false   # nur virtuelle Pfade – ein Missionsfeld soll nie auf beliebige Stellen der Platte zeigen
	return ResourceLoader.exists(path) or FileAccess.file_exists(path)


## True, wenn load() über den Import gehen kann. user:// wird nie importiert – dort immer roh lesen.
static func can_load_imported(path: String) -> bool:
	return not path.begins_with("user://") and _import_data_available(path)


## Stream als nahtlose Endlosschleife einstellen (WAV: Schleife über die ganze Länge, MP3/OGG: loop).
## VERÄNDERT DEN STREAM: Bei importierten Dateien ist das die geteilte Ressource – wer sie nicht für alle schleifen
## will, nimmt looped_copy.
static func looped(stream: AudioStream) -> AudioStream:
	if stream is AudioStreamWAV:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_begin = 0
		stream.loop_end = int(stream.get_length() * stream.mix_rate)
	elif stream is AudioStreamMP3:
		stream.loop = true
	elif stream is AudioStreamOggVorbis:
		stream.loop = true
	return stream


## Schleifende KOPIE: load() liefert importierte Dateien als geteilte Ressource aus dem Zwischenspeicher – looped()
## darauf schleifte jeden anderen Spieler derselben Datei mit (siehe spiders._motor_stream_get).
static func looped_copy(stream: AudioStream) -> AudioStream:
	if stream == null:
		return null
	var copy := stream.duplicate() as AudioStream
	return looped(copy if copy != null else stream)


## Einmal abspielbare Fassung: der Stream selbst, wenn er nicht schleift – sonst eine Kopie ohne Schleife. Ein
## Missionsgeräusch oder eine Sprachzeile, die (Importoption, oder looped() auf der geteilten Ressource) endlos liefe,
## hörte nie auf und meldete nie finished.
static func once(stream: AudioStream) -> AudioStream:
	if stream == null or not is_looping(stream):
		return stream
	var copy := stream.duplicate() as AudioStream
	if copy == null:
		return stream
	if copy is AudioStreamWAV:
		copy.loop_mode = AudioStreamWAV.LOOP_DISABLED
	elif copy is AudioStreamMP3:
		copy.loop = false
	elif copy is AudioStreamOggVorbis:
		copy.loop = false
	return copy


static func is_looping(stream: AudioStream) -> bool:
	if stream is AudioStreamWAV:
		return stream.loop_mode != AudioStreamWAV.LOOP_DISABLED
	if stream is AudioStreamMP3 or stream is AudioStreamOggVorbis:
		return bool(stream.loop)
	return false


# ==============================================================================
#  MISSIONSAUDIO: Ordner, Auswahl, Import
# ==============================================================================

## Wohin import_file neue Dateien legt – derselbe Wechsel wie MissionData.missions_dir().
static func mission_audio_dir() -> String:
	return RES_AUDIO_DIR if OS.has_feature("editor") else USER_AUDIO_DIR


## Alle wählbaren Audiodateien: [{path, name, group}], nach AUDIO_GROUPS und Namen sortiert. res:// über
## ResourceLoader.list_directory – im Export liegen dort nur .import-Umleitungen, die DirAccess als "x.wav.import"
## zeigte (list_directory liefert den Originalnamen); user:// über DirAccess (dort gibt es nur Rohdateien).
static func list_audio_files() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var seen := {}
	_collect_res(RES_AUDIO_DIR, GROUP_MISSION, "", 0, out, seen)
	_collect_user(USER_AUDIO_DIR, out, seen)
	_collect_res(LIBRARY_DIR, "", "", 0, out, seen)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ga := AUDIO_GROUPS.find(a["group"])
		var gb := AUDIO_GROUPS.find(b["group"])
		if ga != gb:
			return ga < gb
		return str(a["name"]).naturalnocasecmp_to(str(b["name"])) < 0)
	return out


## group "" = aus dem Unterordner unter res://audio/ ableiten (LIBRARY_GROUPS); rel = Pfad unterhalb des Startordners.
## Im Editor-Lauf zusätzlich die Rohdateien: list_directory zeigt nur, was schon importiert ist (gemessen: eine eben
## mit import_file kopierte Datei und audio/sfx/spider_leg.wav ohne .import fehlten) – load_stream spielt sie aber roh.
static func _collect_res(dir: String, group: String, rel: String, depth: int, out: Array[Dictionary], seen: Dictionary) -> void:
	if depth > LIST_DEPTH or not DirAccess.dir_exists_absolute(dir):
		return
	var entries := Array(ResourceLoader.list_directory(dir))
	if OS.has_feature("editor"):
		entries.append_array(Array(DirAccess.get_files_at(dir)))
	for entry: String in entries:
		if entry.ends_with("/"):
			_collect_res(dir + entry, group, rel + entry, depth + 1, out, seen)
			continue
		var file := entry.trim_suffix(".import").trim_suffix(".remap")
		if not AUDIO_EXTS.has(file.get_extension().to_lower()):
			continue
		var path := dir + file
		if seen.has(path):
			continue
		seen[path] = true
		out.append({"path": path, "name": file, "group": group if group != "" else _library_group(rel)})


static func _collect_user(dir: String, out: Array[Dictionary], seen: Dictionary) -> void:
	if not DirAccess.dir_exists_absolute(dir):
		return
	for file: String in DirAccess.get_files_at(dir):
		if not AUDIO_EXTS.has(file.get_extension().to_lower()):
			continue
		var path := dir + file
		if seen.has(path):
			continue
		seen[path] = true
		out.append({"path": path, "name": file, "group": GROUP_MISSION})


static func _library_group(rel: String) -> String:
	var folder := rel.trim_suffix("/").to_lower()
	var best := ""
	for key: String in LIBRARY_GROUPS:
		if (folder == key or folder.begins_with(key + "/")) and key.length() > best.length():
			best = key
	return LIBRARY_GROUPS[best] if best != "" else GROUP_SFX


## Datei von der Platte (absoluter Pfad, z. B. aus dem Windows-Dateidialog) in den Missionsordner kopieren.
## Rückgabe: der neue virtuelle Pfad ("res://missions/audio/gate_alarm.ogg"), "" bei Fehler. Der Name ist der Slug
## des Dateinamens, bei Kollision mit _2, _3 … – eine schon vorhandene Datei wird nie überschrieben (eine andere
## Mission könnte sie benutzen). Liegt dieselbe Datei (gleicher Inhalt) schon dort, kommt deren Pfad zurück, statt
## eine zweite Kopie anzulegen. Im Editor-Lauf importiert Godot die Kopie erst beim nächsten Fokus/Scan – bis dahin
## liest load_stream sie roh (wav/mp3/ogg).
static func import_file(source_abs_path: String) -> String:
	var source := source_abs_path.strip_edges()
	var ext := source.get_extension().to_lower()
	if source == "" or not AUDIO_EXTS.has(ext) or not FileAccess.file_exists(source):
		push_warning("Audio-Import: Datei fehlt oder Format nicht unterstützt (%s)" % source)
		return ""
	var dir := mission_audio_dir()
	if not DirAccess.dir_exists_absolute(dir):
		var made := DirAccess.make_dir_recursive_absolute(dir)
		if made != OK:
			push_warning("Audio-Import: Ordner %s nicht anlegbar (%s)" % [dir, error_string(made)])
			return ""
	var base := _slug(source.get_file().get_basename())
	var source_md5 := FileAccess.get_md5(source)
	var target := ""
	for n in range(1, 1000):
		var candidate := dir + (base if n == 1 else "%s_%d" % [base, n]) + "." + ext
		if FileAccess.file_exists(candidate):
			if source_md5 != "" and FileAccess.get_md5(candidate) == source_md5:
				return candidate   # schon da (dieselbe Datei noch einmal gewählt)
			continue
		if ResourceLoader.exists(candidate):
			continue   # Export: mitgelieferte Datei gleichen Namens (nur als Import sichtbar) – nicht verdecken
		target = candidate
		break
	if target == "":
		return ""
	var err := DirAccess.copy_absolute(ProjectSettings.globalize_path(source), ProjectSettings.globalize_path(target))
	if err != OK:
		push_warning("Audio-Import: Kopieren nach %s fehlgeschlagen (%s)" % [target, error_string(err)])
		return ""
	return target


## Dateiname -> Slug (wie MissionData.slug): "Gate Alarm (v2)" -> "gate_alarm_v2"
static func _slug(text: String) -> String:
	var out := ""
	for c in text.to_lower().strip_edges():
		if (c >= "a" and c <= "z") or (c >= "0" and c <= "9"):
			out += c
		elif not out.ends_with("_"):
			out += "_"
	out = out.trim_prefix("_").trim_suffix("_")
	return out if out != "" else "sound"


## True, wenn load() gelingen wird: Die .import-Datei existiert UND die Daten, auf die sie
## verweist, liegen wirklich in .godot/imported. Vermeidet Fehler-Spam im Fallback-Fall.
static func _import_data_available(path: String) -> bool:
	if not ResourceLoader.exists(path):
		return false
	var import_cfg := ConfigFile.new()
	if import_cfg.load(path + ".import") != OK:
		return true  # keine .import-Datei (z. B. im Export) -> Ressourcen-Lader entscheidet
	var imported_path: String = import_cfg.get_value("remap", "path", "")
	return imported_path.is_empty() or FileAccess.file_exists(imported_path)
