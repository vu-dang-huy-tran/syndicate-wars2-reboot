extends RefCounted
## texture_loader.gd – Lädt Bilder für die Oberfläche.
## Normalfall: die vom Editor importierte Textur. Fallback: PNG direkt aus der Datei lesen,
## falls der Editor sie noch nicht importiert hat (wie audio_loader.gd).
##
## MISSIONSBILDER (Briefing: INTEL-Seiten, Dossiers, Fotos aus dem Editor): Missionen speichern einen virtuellen Pfad,
## etwa "res://missions/images/gate_cam.png". Dieselbe Ordnerlogik wie das Missionsaudio (audio_loader.gd): im
## Editor-Lauf offen im Projekt (wird importiert und mitgepackt), im exportierten Spiel unter user://missions/images/
## (res:// ist dort nur lesbar – save/import legen neue Bilder darum dort ab). resolve_image findet ein Bild in beiden
## Ordnern, egal wo es gelandet ist. Diese Datei lädt mission_data.gd NICHT (mission_data lädt sie für die Prüfung
## "Datei gefunden?" – kein Zyklus); Ordner und Dateinamen-Slug stehen deshalb hier noch einmal.

const AudioLoader = preload("res://scripts/audio/audio_loader.gd")

const IMAGE_EXTS := ["png", "jpg", "jpeg", "webp"]
const RES_IMAGE_DIR := "res://missions/images/"
const USER_IMAGE_DIR := "user://missions/images/"
## Zwischenspeicher der Missionsbilder, gedeckelt: ein 1280x720-Foto mit Mipmaps sind rund 5 MB, und die Bildauswahl
## des Editors blättert durch alle. Fehlschläge werden NICHT gemerkt – ein eben aufgenommenes oder importiertes Bild
## soll beim nächsten Blick da sein (load_texture merkt sich auch null, für Symbole ist das richtig).
const MISSION_CACHE_MAX := 24

static var _cache := {}
static var _mission_cache := {}
static var _mission_order: Array[String] = []


static func load_texture(path: String) -> Texture2D:
	if _cache.has(path):
		return _cache[path]
	var texture := _read(path)
	_cache[path] = texture
	return texture


## Ohne Zwischenspeicher: die importierte Textur, sonst roh aus der Datei – null, wenn beides nicht geht.
static func _read(path: String) -> Texture2D:
	var texture: Texture2D = null
	# user:// wird nie importiert (AudioLoader.can_load_imported) – dort gleich roh lesen
	if AudioLoader.can_load_imported(path):
		texture = load(path) as Texture2D
	if texture == null and FileAccess.file_exists(path):
		# Über den absoluten Pfad laden: im Editor-Lauf ohne Import-Daten, ohne Export-Warnung
		var image := Image.load_from_file(ProjectSettings.globalize_path(path))
		if image != null and not image.is_empty():
			# Ohne Mipmaps flimmert ein Plakat bei 1,5–3 Texeln je Bildpunkt (die importierte Textur hat welche)
			image.generate_mipmaps()
			texture = ImageTexture.create_from_image(image)
	return texture


# ==============================================================================
#  MISSIONSBILDER: Ordner, Auflösen, Laden, Speichern, Import, Auswahl
# ==============================================================================

## Wohin save_mission_image / import_image neue Bilder legen – derselbe Wechsel wie MissionData.missions_dir().
static func mission_image_dir() -> String:
	return RES_IMAGE_DIR if OS.has_feature("editor") else USER_IMAGE_DIR


## Wo liegt das Bild wirklich? "" = nirgends. Reihenfolge wie AudioLoader.resolve_path: der Pfad wie angegeben
## (importiert ODER roh), dann user://missions/images/<datei> (im exportierten Spiel aufgenommen/importiert), dann
## res://missions/images/<datei> (mitgeliefert). So bleibt ein Briefing vollständig, egal in welchem der beiden
## Missionsordner sein Bild gelandet ist.
static func resolve_image(path: String) -> String:
	path = path.strip_edges()
	if path == "":
		return ""
	if _image_exists(path):
		return path
	var file := path.get_file()
	if file == "" or not IMAGE_EXTS.has(file.get_extension().to_lower()):
		return ""
	for dir: String in [USER_IMAGE_DIR, RES_IMAGE_DIR]:
		var candidate := dir + file
		if candidate != path and _image_exists(candidate):
			return candidate
	return ""


## Vorhanden – importiert (im Export liegt nur die .import-Umleitung, FileAccess sieht die Quelle dort NICHT) oder roh.
## Nur virtuelle Pfade: ein Missionsfeld soll nie auf beliebige Stellen der Platte zeigen (die Datei wanderte nicht mit).
static func _image_exists(path: String) -> bool:
	if not (path.begins_with("res://") or path.begins_with("user://")):
		return false
	return ResourceLoader.exists(path) or FileAccess.file_exists(path)


## Bild eines Missionsfelds als Textur (auflösen + laden, roh als Rückfall) – null, wenn es fehlt oder unlesbar ist.
static func load_mission_image(path: String) -> Texture2D:
	var real := resolve_image(path)
	if real == "":
		return null
	if _mission_cache.has(real):
		return _mission_cache[real]
	var texture := _read(real)
	if texture == null:
		return null
	_mission_cache[real] = texture
	_mission_order.append(real)
	while _mission_order.size() > MISSION_CACHE_MAX:
		_mission_cache.erase(_mission_order.pop_front())
	return texture


## Bild (z. B. die Aufnahme "FROM VIEW" des Editors) als PNG in den Missionsordner schreiben. Name = Slug von base_name,
## bei Kollision _2, _3 … – ein vorhandenes Bild wird nie überschrieben (eine andere Mission könnte es zeigen).
## Rückgabe: der neue virtuelle Pfad, "" bei Fehler. Im Editor-Lauf importiert Godot die Datei erst beim nächsten
## Fokus/Scan – bis dahin liest load_mission_image sie roh.
static func save_mission_image(image: Image, base_name: String) -> String:
	if image == null or image.is_empty():
		return ""
	var dir := mission_image_dir()
	if not _ensure_dir(dir):
		return ""
	var base := _slug(base_name)
	var target := ""
	for n in range(1, 1000):
		var candidate := dir + (base if n == 1 else "%s_%d" % [base, n]) + ".png"
		# ResourceLoader.exists: im Export ein mitgeliefertes Bild gleichen Namens (nur als Import sichtbar) – nicht verdecken
		if not FileAccess.file_exists(candidate) and not ResourceLoader.exists(candidate):
			target = candidate
			break
	if target == "":
		return ""
	var source := image
	if image.is_compressed():
		# save_png kann keine komprimierten Formate (VRAM-Textur aus get_image) – eine Kopie entpacken, das Original bleibt
		source = image.duplicate() as Image
		if source == null or source.decompress() != OK:
			push_warning("Bild speichern: %s lässt sich nicht entpacken" % target)
			return ""
	var err := source.save_png(ProjectSettings.globalize_path(target))
	if err != OK:
		push_warning("Bild speichern: %s fehlgeschlagen (%s)" % [target, error_string(err)])
		return ""
	return target


## Datei von der Platte (absoluter Pfad, z. B. aus dem Windows-Dateidialog) in den Missionsordner kopieren.
## Rückgabe: der neue virtuelle Pfad ("res://missions/images/gate_cam.png"), "" bei Fehler. Wie AudioLoader.import_file:
## Slug des Dateinamens, bei Kollision _2, _3 …, nie überschreiben; liegt dieselbe Datei (gleicher Inhalt) schon dort,
## kommt deren Pfad zurück statt einer zweiten Kopie.
static func import_image(source_abs_path: String) -> String:
	var source := source_abs_path.strip_edges()
	var ext := source.get_extension().to_lower()
	if source == "" or not IMAGE_EXTS.has(ext) or not FileAccess.file_exists(source):
		push_warning("Bild-Import: Datei fehlt oder Format nicht unterstützt (%s)" % source)
		return ""
	# Erst prüfen, ob es wirklich ein lesbares Bild ist – eine umbenannte oder kaputte Datei läge sonst als Leiche im
	# Missionsordner, und das Briefing zeigte an ihrer Stelle nichts
	var probe := Image.load_from_file(source)
	if probe == null or probe.is_empty():
		push_warning("Bild-Import: %s ist kein lesbares Bild" % source)
		return ""
	var dir := mission_image_dir()
	if not _ensure_dir(dir):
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
			continue
		target = candidate
		break
	if target == "":
		return ""
	var err := DirAccess.copy_absolute(ProjectSettings.globalize_path(source), ProjectSettings.globalize_path(target))
	if err != OK:
		push_warning("Bild-Import: Kopieren nach %s fehlgeschlagen (%s)" % [target, error_string(err)])
		return ""
	return target


## Alle Missionsbilder beider Ordner: [{path, name}], nach Namen sortiert. res:// über ResourceLoader.list_directory
## (im Export liegen dort nur .import-Umleitungen; list_directory liefert den Originalnamen), im Editor-Lauf zusätzlich
## die Rohdateien – list_directory zeigt nur, was schon importiert ist, eine eben aufgenommene Datei fehlte sonst.
## user:// über DirAccess (dort gibt es nur Rohdateien). Gleicher Name in beiden Ordnern: beide Einträge (verschiedene Pfade).
static func list_mission_images() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var seen := {}
	if DirAccess.dir_exists_absolute(RES_IMAGE_DIR):
		var entries := Array(ResourceLoader.list_directory(RES_IMAGE_DIR))
		if OS.has_feature("editor"):
			entries.append_array(Array(DirAccess.get_files_at(RES_IMAGE_DIR)))
		for entry: String in entries:
			_add_image(RES_IMAGE_DIR, entry, out, seen)
	if DirAccess.dir_exists_absolute(USER_IMAGE_DIR):
		for entry: String in DirAccess.get_files_at(USER_IMAGE_DIR):
			_add_image(USER_IMAGE_DIR, entry, out, seen)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return str(a["name"]).naturalnocasecmp_to(str(b["name"])) < 0)
	return out


static func _add_image(dir: String, entry: String, out: Array[Dictionary], seen: Dictionary) -> void:
	if entry.ends_with("/"):
		return   # Unterordner zählen nicht – die Bilder einer Mission liegen flach in einem Ordner
	var file := entry.trim_suffix(".import").trim_suffix(".remap")
	if not IMAGE_EXTS.has(file.get_extension().to_lower()):
		return
	var path := dir + file
	if seen.has(path):
		return
	seen[path] = true
	out.append({"path": path, "name": file})


static func _ensure_dir(dir: String) -> bool:
	if DirAccess.dir_exists_absolute(dir):
		return true
	var made := DirAccess.make_dir_recursive_absolute(dir)
	if made != OK:
		push_warning("Missionsbilder: Ordner %s nicht anlegbar (%s)" % [dir, error_string(made)])
		return false
	return true


## Dateiname -> Slug (wie MissionData.slug / AudioLoader._slug): "Gate Cam (v2)" -> "gate_cam_v2"
static func _slug(text: String) -> String:
	var out := ""
	for c in text.to_lower().strip_edges():
		if (c >= "a" and c <= "z") or (c >= "0" and c <= "9"):
			out += c
		elif not out.ends_with("_"):
			out += "_"
	out = out.trim_prefix("_").trim_suffix("_")
	return out if out != "" else "image"
