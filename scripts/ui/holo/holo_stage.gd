extends Control
## holo_stage.gd – DIE BÜHNE DES HOLO-PROJEKTORMENÜS (Nutzerwunsch 2026-10-05: „das Menü ist grafisch wie ein
## PROJEKTOR aufgebaut“). Füllt ihr Elternteil und trägt, von hinten nach vorn:
##   1. den HINTERGRUND: EuroCorp = das 3D-Büro (office_backdrop.gd, Projektor auf dem Schreibtisch), Kirche = der
##      3D-Tempel (temple_backdrop.gd, schwebende Kristallpyramide); lädt ein 3D-Raum nicht, das Original-Bild
##      (S-PROJ bzw. Z-PROJ). Beide Räume leben, solange die Bühne steht (siehe RAUMWECHSEL); gezeigt und gerendert
##      wird nur einer, beim Wechsel blenden beide kurz übereinander. 4:3-Bilder ganz gezeigt, Pixel scharf (nearest)
##      wie im Spiel – die Balken daneben füllt eine dunkle, weichgezeichnete, waagrecht gezogene Kopie (Polish
##      2026-10-05: der Übergang Bild/Schwarz stand als harte Kante bei x ≈ 240 von 1920). Solange eine Seite steht,
##      tritt der Hintergrund zurück (dunkler, weich, Lampe gestaucht – HoloStyle.FOCUS_*), damit die Schrift in den
##      Kästen lesbar bleibt; die Lichtschicht (4.) bleibt hell;
##   2. ZEIT und DATUM oben links in zwei kleinen Holo-Kästen wie im Original (hh:mm AM/PM, dd:mm:yy GC);
##   3. content – hier hängen die SEITEN (Profilwahl, Hauptmenü, Kampagne, Briefing, Waffenkammer, Cyber Lab …);
##   4. die LICHTSCHICHT: Strahlen, Lichtfächer und Funken ALLER Holo-Rahmen in EINEM _draw, additiv, über allem –
##      das Licht kommt vom Projektor und fällt über fremde Kästen, so wie im Original alles in einer Liste stand.
## Dazu der Tonknoten (holo_sounds.gd) mit der Umgebungsschleife, solange die Bühne steht.
##
## DER PROJEKTOR: Im Original liegt der Ursprung bei (319, 269) von 640 x 480 (proj_origin, bflib_vidraw.c) – die
## Oberseite des Geräts auf dem Schreibtisch; bei der Kirche die leuchtende Stelle der Pyramide (318, 192, gemessen auf
## Z-PROJ). In den 3D-Räumen projiziert der Hintergrund die Linse jedes Bild neu (lens_point), die Strahlen wandern
## mit der Kamera – im Tempel auch mit der schwebenden Pyramide.
##
## SEITENWECHSEL: show_page(neue_seite) lässt die Rahmen der alten Seite schnell zusammenklappen und baut die neue
## gestaffelt auf (appear_all). Wer selbst wechselt: vanish_all(alte) → nach der gelieferten Zeit entfernen →
## appear_all(neue, start). Holo-Rahmen bauen sich ohne Aufruf auch von selbst auf (alle zugleich).
##
## RAUMWECHSEL (Nutzerwunsch 2026-10-05: „alles muss super smooth ineinander laufen“ – der Wechsel zum Tempel stand
## 1,26 s und schnitt hart): Sobald der erste Raum steht, lädt die Bühne den ANDEREN im Hintergrund (Thread-Lader bzw.
## GLTF auf einem Arbeitsthread, office_backdrop.request_scene), baut ihn ein Bild später versteckt auf dem Hauptthread
## und rendert ihn noch ein Bild später EINMAL unsichtbar (warm_up: Shader und Pipelines übersetzt). power_up schließt
## all das sofort ab, solange der Vorhang noch deckt. Ein Fraktionswechsel blendet dann in CROSSFADE über (neuer Raum
## oben, alter darunter rendert mit, danach geparkt: versteckt, ohne Rendern, ohne _process). Wechsel zurück mitten in
## der Überblendung setzt am gezeigten Mischbild an – kein Sprung. Ist der Zielraum noch nicht fertig, bleibt der alte
## stehen, bis er es ist. Synchron und ohne Überblendung wird gebaut und getauscht, solange niemand hinsieht (Vorhang
## unten, erstes Bild der Bühne, Anfang des Einschaltens).
##
## EINSCHALTEN (power_up, das Menü ruft es beim Heben des Vorhangs): Der Raum blendet aus Schwarz auf, seine Lichter
## gehen nacheinander an (office_backdrop.set_power), bei OfficeBackdrop.POWER_LENS_AT zündet die Linse – im Raum ein
## Aufflammen, auf der Lichtschicht ein kurzer Lichtstern –, danach baut sich die Uhr aus dem Projektor auf. Ein
## Bild-Hintergrund blendet nur auf. Ohne Aufruf steht alles sofort voll da (Bühnen der Seiten-Vorschauen).
##
## ÖFFENTLICH
##   HoloStage.new()
##   signal faction_changed(key: String)
##   var content: Control                       Seiten hier hinein (oder show_page benutzen)
##   var sounds: Node                           der HoloSounds-Knoten der Bühne
##   var faction: String                        "eurocorp" (Vorgabe) | "church" | "unguided" (→ EuroCorp-Büro)
##   var use_office := true                     3D-Räume (EuroCorp Büro, Kirche Tempel); false: 2D-Bilder
##   var preload_rooms := true                  den jeweils anderen 3D-Raum im Hintergrund vorladen (RAUMWECHSEL)
##   func power_up(seconds := 1.4) -> float     Projektor einschalten (EINSCHALTEN); Rückgabe: Sekunden bis die Linse
##                                              zündet
##   var show_clock := true, var ambient := true (Umgebungsschleife), var backdrop_dim := 0.0 (0..1 Abdunklung)
##   var backdrop_focus := true                 Hintergrund hinter Seiten zurücknehmen (false = immer volles Bild)
##   func set_faction(key: String) -> void
##   func set_image_backdrop(path: String, origin := ORIGIN_EUROCORP) -> void   beliebiges 640x480-Bild (title.png …)
##   func projector_origin() -> Vector2         Projektor in Bühnenkoordinaten
##   func backdrop_rect() -> Rect2              Lage des 4:3-Bilds (3D-Raum: ganze Fläche)
##   func clock_area() -> Rect2                 wo die Uhr steht (Seitenköpfe weichen aus oder show_clock = false)
##   func show_page(page: Control, vanish_old := true) -> float   Rückgabe: Zeit bis die neue Seite steht
##   func current_page() -> Control
##   func appear_all(root: Node = null, start := 0.0, step := HoloStyle.STAGGER) -> float
##   func vanish_all(root: Node = null) -> float
##   func retract_all(seconds := RETRACT_TIME, step := RETRACT_STEP) -> float   ALLE Rahmen (Seite + Uhr) rückwärts in
##                                              den Projektor ziehen, zuletzt gebaute zuerst (Missionsstart); Rückgabe:
##                                              Zeit, bis der letzte eingezogen ist
##   func office_backdrop() -> Control          der 3D-Raum (Büro ODER Tempel – beide office_backdrop.gd), wenn er
##                                              gerade der Hintergrund ist (sonst null)
##   func set_backdrop_zoom(zoom: float, pivot: Vector2)   Hintergrund um pivot vergrößern (Sturz ins Hologramm über
##                                              einem Bild-Hintergrund; 1 = normal)
##   static func find(node: Node) -> Control    nächste Bühne über node (sonst die erste im Baum)
##   intern (Duck-Typing der Rahmen): holo_register(frame) / holo_unregister(frame)

signal faction_changed(key: String)

const HoloStyle = preload("res://scripts/ui/holo/holo_style.gd")
const HoloSounds = preload("res://scripts/ui/holo/holo_sounds.gd")
const HoloBox = preload("res://scripts/ui/holo/holo_box.gd")
const HoloFrame = preload("res://scripts/ui/holo/holo_frame.gd")
const HoloLabel = preload("res://scripts/ui/holo/holo_label.gd")
const OfficeBackdrop = preload("res://scripts/ui/holo/office_backdrop.gd")
const TempleBackdrop = preload("res://scripts/ui/holo/temple_backdrop.gd")
const TextureLoader = preload("res://scripts/util/texture_loader.gd")
const TransitionCurtain = preload("res://scripts/ui/transition_curtain.gd")

const IMAGE_EUROCORP := "res://assets/ui/menu/projector_eurocorp.png"
const IMAGE_CHURCH := "res://assets/ui/menu/projector_church.png"
const IMAGE_TITLE := "res://assets/ui/menu/title.png"
const IMAGE_OUTRO := {"eurocorp": "res://assets/ui/menu/outro_eurocorp.png", "church": "res://assets/ui/menu/outro_church.png"}
const IMAGE_SIZE := Vector2(640.0, 480.0)
const ORIGIN_EUROCORP := Vector2(319.0, 269.0)   # proj_origin = ((640>>1)-1, ((480+60)>>1)-1)
const ORIGIN_CHURCH := Vector2(318.0, 192.0)     # leuchtende Stelle der Pyramide, gemessen auf Z-PROJ
const CLOCK_MARGIN := Vector2(14.0, 10.0)
const CLOCK_FONT_SIZE := 13
const BACKDROP_FADE := 0.35
const GROUP := "holo_stage"
## Einziehen beim Missionsstart: Dauer je Rahmen und Staffelung (zuletzt gebaute zuerst, höchstens RETRACT_SPREAD) –
## zusammen ≈ 0,5 s, bis alles im Projektor verschwunden ist
const RETRACT_TIME := 0.34
const RETRACT_STEP := 0.008
const RETRACT_SPREAD := 0.14
## Raumwechsel: Dauer der Überblendung (s)
const CROSSFADE := 0.6
## Einschalten: Vorgabedauer; Lichtstern der zündenden Linse – Anstieg und Abklingzeit (s); die Uhr beginnt so lange
## nach dem Zünden (Kasten für Kasten CLOCK_STEP später)
const POWER_TIME := 1.4
const POWER_FLASH_RISE := 0.05
const POWER_FLASH_DECAY := 0.28
const POWER_CLOCK_LEAD := 0.1
const CLOCK_STEP := 0.12

var content: Control
var sounds: Node
## Setter: Schlüssel säubern, Hintergrund tauschen (ein mit set_image_backdrop gesetztes Bild weicht)
var faction := "eurocorp":
	set(value):
		var key := value.strip_edges().to_lower()
		if key == "":
			key = "eurocorp"
		var changed := key != faction
		faction = key
		_image_path = ""
		if is_node_ready():
			_apply_backdrop()
		if changed:
			faction_changed.emit(key)
var use_office := true:
	set(value):
		use_office = value
		if is_node_ready():
			_apply_backdrop()
var show_clock := true:
	set(value):
		show_clock = value
		if _clock_row != null:
			_clock_row.visible = value
var ambient := true:
	set(value):
		ambient = value
		if is_inside_tree():
			_update_ambient.call_deferred()
var backdrop_dim := 0.0:
	set(value):
		backdrop_dim = clampf(value, 0.0, 1.0)
		if _dim != null:
			_dim.color = Color(0.0, 0.0, 0.0, backdrop_dim)
var backdrop_focus := true
var preload_rooms := true

var _backdrop: Control            # Ebene 1: alles Hintergrundartige
var _black: ColorRect
var _image: TextureRect
var _image_mat: ShaderMaterial    # HoloStyle.BACKDROP_SHADER: Balkenfüllung + Zurücknehmen
var _side_source: Texture2D       # aus diesem Bild ist die Balkenfüllung gebaut
var _focus := 0.0                 # 0 = volles Bild, 1 = hinter einer Seite zurückgenommen (linear; gezeigt geglättet)
var _page_time := 0.0             # so lange steht schon eine Seite
var _office: OfficeBackdrop       # der gezeigte 3D-Raum (Büro oder Tempel)
var _office_kind := ""            # "office" | "temple"
var _faded_id := 0                # diesen 3D-Raum hat _fade_in schon eingeblendet
var _rooms := {}                  # Art -> OfficeBackdrop: gebaut (gezeigt oder geparkt), siehe RAUMWECHSEL
var _loads := {}                  # Art -> Ladeauftrag (OfficeBackdrop.request_scene), noch nicht abgeholt
var _born := {}                   # Art -> Bildnummer des Baus (aufgewärmt wird frühestens im nächsten Bild)
var _want := ""                   # diese Art soll gezeigt werden, ihr Raum lädt noch
var _outgoing: OfficeBackdrop     # blendet gerade unter dem neuen aus
var _xfade: Tween
var _power_t := -1.0              # Einschalten: Sekunden seit power_up (< 0 = läuft nicht)
var _power_len := POWER_TIME
var _power_flash := 0.0           # Lichtstern der zündenden Linse 0..1
var _dim: ColorRect
var _clock_row: HBoxContainer
var _time_label: HoloLabel
var _date_label: HoloLabel
var _fx: Control                  # Lichtschicht (additiv)
var _blocker: Control             # schluckt Klicks während eines Seitenwechsels
var _frames: Array[Control] = []
var _page: Control
var _mode := ""                   # "3d" | "image"
var _image_path := ""
var _image_origin := ORIGIN_EUROCORP
var _time := 0.0
var _clock_next := 0.0
var _block_left := 0.0


func _init() -> void:
	name = "HoloStage"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_to_group(GROUP)
	theme = HoloStyle.theme()

	_backdrop = _layer("Backdrop", Control.MOUSE_FILTER_STOP)   # leere Fläche schluckt Klicks
	_black = ColorRect.new()
	_black.name = "Black"
	_black.color = Color.BLACK
	_black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_backdrop.add_child(_black)
	_image = TextureRect.new()
	_image.name = "Picture"
	_image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_image.stretch_mode = TextureRect.STRETCH_SCALE
	_image.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST   # Pixelbild wie im Spiel
	_image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_image.visible = false
	_image_mat = HoloStyle.backdrop_material()
	_image.material = _image_mat
	_backdrop.add_child(_image)
	_dim = ColorRect.new()
	_dim.name = "Dim"
	_dim.color = Color(0, 0, 0, backdrop_dim)
	_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_backdrop.add_child(_dim)

	_build_clock()
	content = _layer("Content", Control.MOUSE_FILTER_IGNORE)
	_blocker = _layer("Blocker", Control.MOUSE_FILTER_STOP)
	_blocker.visible = false
	_fx = _layer("Light", Control.MOUSE_FILTER_IGNORE)
	var additive := CanvasItemMaterial.new()
	additive.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_fx.material = additive
	_fx.draw.connect(_draw_fx)

	sounds = HoloSounds.new()
	add_child(sounds)
	child_entered_tree.connect(_on_child_entered)


func _layer(layer_name: String, filter: Control.MouseFilter) -> Control:
	var layer := Control.new()
	layer.name = layer_name
	layer.mouse_filter = filter
	layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(layer)
	return layer


func _ready() -> void:
	resized.connect(_layout_image)
	_apply_backdrop()
	_preload_other()
	_update_clock()
	_update_ambient()
	# Uhr wie ein normaler Kasten aufbauen, kurz nach dem Start
	var t := 0.15
	for box: Node in _clock_row.get_children():
		if box.has_method("holo_appear"):
			box.call("holo_appear", t)
			t += 0.12


func _enter_tree() -> void:
	if is_node_ready():
		_update_ambient.call_deferred()


func _exit_tree() -> void:
	_frames.clear()


## Vorladen, das niemand mehr abholt (das Menü geht vor dem Stadtbau): abwarten und freigeben – nichts bleibt im Lader
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for kind: String in _loads.keys():
			OfficeBackdrop.release_scene(_loads[kind])
		_loads.clear()


# ==============================================================================
#  HINTERGRUND
# ==============================================================================

func set_faction(key: String) -> void:
	faction = key


## Beliebiges 640x480-Bild als Hintergrund (title.png, Abspann …); origin = Projektor auf diesem Bild
func set_image_backdrop(path: String, origin := ORIGIN_EUROCORP) -> void:
	_image_path = path
	_image_origin = origin
	if is_node_ready():
		_show_image(path, origin)


## set_faction kommt bei jedem Seitenwechsel – gewechselt wird nur, wenn sich die Art ändert. Ein Raum, der nicht lädt,
## bleibt (geparkt) stehen, damit er nicht bei jedem Seitenwechsel neu versucht wird – die Bühne zeigt dann das Bild.
func _apply_backdrop() -> void:
	if _image_path != "":
		_want = ""
		_show_image(_image_path, _image_origin)
		return
	var kind := _room_kind()
	if use_office:
		var room := _room(kind, _may_block())
		if room != null:
			_want = ""
			if room.is_loaded():
				_show_3d(room, kind)
				_preload_other()
				return
		else:
			# Lädt noch im Hintergrund: der gezeigte Raum bleibt, bis der neue steht (_poll_rooms); ohne 3D-Raum
			# einstweilen das Bild
			_want = kind
			if _mode == "3d" and _office != null and is_instance_valid(_office):
				return
	else:
		_want = ""
	if kind == "temple":
		_show_image(IMAGE_CHURCH, ORIGIN_CHURCH)
	else:
		_show_image(IMAGE_EUROCORP, ORIGIN_EUROCORP)


func _room_kind() -> String:
	return "temple" if faction == "church" else "office"


static func _scene_path(kind: String) -> String:
	return TempleBackdrop.TEMPLE_PATH if kind == "temple" else OfficeBackdrop.SCENE_PATH


## Darf JETZT gebaut und hart getauscht werden (der Hauptthread steht dabei kurz)? Solange niemand hinsieht: noch kein
## Raum, erstes Bild der Bühne, Vorhang unten (Menüstart, Szenenwechsel)
func _may_block() -> bool:
	if _office == null or _time <= 0.0 or not is_inside_tree():
		return true
	return TransitionCurtain.is_down(get_tree())


## Tausch ohne Überblendung: deckender Vorhang, erstes Bild, oder ganz am Anfang des Einschaltens (das Bild ist schwarz)
func _hidden_now() -> bool:
	if _time <= 0.0 or not is_inside_tree():
		return true
	if _power_t >= 0.0 and _power_phase() < 0.05:
		return true
	return TransitionCurtain.is_covered(get_tree())


## Der Raum dieser Art: schon gebaut → er. Sonst block = jetzt bauen (ein laufendes Vorladen wird abgewartet und
## abgeholt), nicht block = Vorladen anstoßen und null, bis es fertig gelesen ist.
func _room(kind: String, block: bool) -> OfficeBackdrop:
	if _rooms.has(kind):
		var stored: Variant = _rooms[kind]
		if is_instance_valid(stored):
			return stored as OfficeBackdrop
		_rooms.erase(kind)
	if not block:
		_request(kind)
		if _loads.has(kind) and not OfficeBackdrop.scene_ready(_loads[kind]):
			return null
	return _make_room(kind)


func _request(kind: String) -> void:
	if _loads.has(kind) or _rooms.has(kind):
		return
	_loads[kind] = OfficeBackdrop.request_scene(_scene_path(kind))


## Den jeweils anderen Raum vorladen (siehe RAUMWECHSEL) – einmal; danach leben beide
func _preload_other() -> void:
	if preload_rooms and use_office:
		_request("office" if _room_kind() == "temple" else "temple")


## Raum bauen (Hauptthread): mit der vorgeladenen Szene, sonst lädt er selbst. Versteckt und ohne Rendern eingehängt –
## zeigen tut ihn _show_3d.
func _make_room(kind: String) -> OfficeBackdrop:
	var room: OfficeBackdrop = TempleBackdrop.new() if kind == "temple" else OfficeBackdrop.new()
	if _loads.has(kind):
		room.preloaded = OfficeBackdrop.take_scene(_loads[kind])
		_loads.erase(kind)
	room.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	room.visible = false
	room.set_active(false)
	_backdrop.add_child(room)
	_raise_room(room)
	_rooms[kind] = room
	_born[kind] = Engine.get_process_frames()
	room.set_power(_power_phase())
	return room


## Ganz nach oben unter den Räumen – Bild und Abdunklung bleiben darüber
func _raise_room(room: OfficeBackdrop) -> void:
	_backdrop.move_child(room, -1)
	_backdrop.move_child(_image, -1)
	_backdrop.move_child(_dim, -1)


## Versteckt, ohne Rendern und ohne _process – bleibt für den nächsten Wechsel bereit
static func _park(room: OfficeBackdrop) -> void:
	if room == null or not is_instance_valid(room):
		return
	room.visible = false
	room.set_active(false)
	room.modulate = Color.WHITE


## Je Bild höchstens EIN Schritt: fertig gelesenes Vorladen bauen, sonst einen frisch gebauten Raum unsichtbar rendern,
## sonst einen wartenden Wechsel ausführen
func _poll_rooms() -> void:
	for kind: String in _loads.keys():
		if OfficeBackdrop.scene_ready(_loads[kind]):
			_make_room(kind)
			return
	var frame := Engine.get_process_frames()
	for kind: String in _rooms.keys():
		var stored: Variant = _rooms[kind]
		if not is_instance_valid(stored):
			continue
		var room := stored as OfficeBackdrop
		if not room.visible and room.is_loaded() and not room.is_warm() and int(_born.get(kind, 0)) < frame:
			room.warm_up()
			return
	if _want != "" and _rooms.has(_want):
		_apply_backdrop()


## Vorladen abschließen, solange niemand hinsieht (power_up – der Vorhang beginnt sich gerade erst zu heben): offene
## Aufträge abholen und bauen, ungewärmte Räume einmal rendern. Das lange Bild fällt so unter den Vorhang statt in den
## ersten Fraktionswechsel.
func _settle_rooms() -> void:
	for kind: String in _loads.keys():
		_make_room(kind)
	for kind: String in _rooms.keys():
		var stored: Variant = _rooms[kind]
		if is_instance_valid(stored):
			var room := stored as OfficeBackdrop
			if not room.visible and not room.is_warm():
				room.warm_up()


func _show_3d(room: OfficeBackdrop, kind: String) -> void:
	room.set_power(_power_phase())
	if _mode == "3d" and room == _office:
		# steht schon (oder blendet gerade ein): nichts neu anfangen
		room.visible = true
		room.set_active(true)
		_apply_focus()
		return
	var old: OfficeBackdrop = null
	if _mode == "3d" and _office != null and is_instance_valid(_office):
		old = _office
	var from_image := _mode == "image" and _image.visible and _image.texture != null
	_mode = "3d"
	_office = room
	_office_kind = kind
	room.visible = true
	room.set_active(true)
	if _hidden_now() or (old == null and not from_image):
		# Niemand sieht hin, oder es gibt nichts zum Überblenden: hart tauschen; ein Raum zum ersten Mal aus Schwarz
		_kill_xfade()
		_outgoing = null
		for other: Variant in _rooms.values():
			if other != room:
				_park(other as OfficeBackdrop if is_instance_valid(other) else null)
		_image.visible = false
		_image.modulate = Color.WHITE
		room.modulate = Color.WHITE
		if _faded_id != room.get_instance_id():
			_faded_id = room.get_instance_id()
			if not _hidden_now():
				_fade_in(room)
		_apply_focus()
		return
	_faded_id = room.get_instance_id()
	if old != null:
		_crossfade_rooms(room, old)
	else:
		_crossfade_from_image(room)
	_apply_focus()


## Neuer Raum oben blendet über den alten (der rendert darunter mit, bis er ganz verdeckt ist). War der neue gerade der
## ausblendende einer laufenden Überblendung, beginnt er bei seinem sichtbaren Anteil: Mischbild davor = danach.
func _crossfade_rooms(room: OfficeBackdrop, old: OfficeBackdrop) -> void:
	var start := 0.0
	if room == _outgoing:
		start = clampf(1.0 - old.modulate.a, 0.0, 1.0)
	_kill_xfade()
	for other: Variant in _rooms.values():
		if other != room and other != old:
			_park(other as OfficeBackdrop if is_instance_valid(other) else null)
	_outgoing = old
	old.modulate = Color.WHITE
	_raise_room(room)
	room.modulate = Color(1.0, 1.0, 1.0, start)
	_image.visible = false
	_xfade = create_tween()
	_xfade.tween_property(room, "modulate:a", 1.0, CROSSFADE * (1.0 - start)) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_xfade.tween_callback(_end_crossfade)


## Vom 2D-Bild in einen Raum: der Raum steht deckend darunter, das Bild (liegt über den Räumen) blendet aus
func _crossfade_from_image(room: OfficeBackdrop) -> void:
	_kill_xfade()
	for other: Variant in _rooms.values():
		if other != room:
			_park(other as OfficeBackdrop if is_instance_valid(other) else null)
	_outgoing = null
	room.modulate = Color.WHITE
	_xfade = create_tween()
	_xfade.tween_property(_image, "modulate:a", 0.0, CROSSFADE * _image.modulate.a) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_xfade.tween_callback(func() -> void:
		_image.visible = _mode == "image"
		_image.modulate = Color.WHITE)


func _end_crossfade() -> void:
	if _outgoing != null and is_instance_valid(_outgoing) and _outgoing != _office:
		_park(_outgoing)
	_outgoing = null
	_xfade = null


func _kill_xfade() -> void:
	if _xfade != null and _xfade.is_valid():
		_xfade.kill()
	_xfade = null


func _show_image(path: String, origin: Vector2) -> void:
	var texture := TextureLoader.load_texture(path)
	_image_origin = origin
	var was_path := _image.texture
	_image.texture = texture
	_image.visible = texture != null
	_mode = "image"
	_kill_xfade()
	_outgoing = null
	_image.modulate = Color.WHITE
	for room: Variant in _rooms.values():
		_park(room as OfficeBackdrop if is_instance_valid(room) else null)
	# Balkenfüllung nur neu bauen, wenn das Bild wechselt: set_faction kommt bei jedem Seitenwechsel, und get_image()
	# liest die Textur von der Grafikkarte zurück
	if texture != _side_source:
		_side_source = texture
		var sides: Texture2D = _side_texture(texture) if texture != null else null
		_image_mat.set_shader_parameter("sides", sides)
		_image_mat.set_shader_parameter("has_sides", 1.0 if sides != null else 0.0)
	_layout_image()
	_apply_focus()
	if texture != null and was_path != texture:
		_fade_in(_image)


## Balkenfüllung: das Bild über Halbierungen auf ~SIDE_COLUMNS Spalten verkleinert (jede Stufe mittelt 2 x 2 – ein
## direkter Sprung ließe Bildpunkte aus), linear gefiltert = stark weichgezeichnet. Der Shader klemmt die Koordinate am
## Bildrand, so zieht sich die äußerste (gemittelte) Spalte waagrecht über den Balken und schließt nahtlos an.
static func _side_texture(texture: Texture2D) -> Texture2D:
	var image := texture.get_image()
	if image == null or image.is_empty():
		return null
	image = image.duplicate() as Image   # nie das Bild der Textur selbst verkleinern (kann ein Zwischenspeicher sein)
	if image.is_compressed() and image.decompress() != OK:
		return null
	image.clear_mipmaps()
	image.convert(Image.FORMAT_RGBA8)
	var w := image.get_width()
	var h := image.get_height()
	while w > HoloStyle.SIDE_COLUMNS and h > 2:
		w = int(w / 2.0)
		h = int(h / 2.0)
		image.resize(w, h, Image.INTERPOLATE_BILINEAR)
	return ImageTexture.create_from_image(image)


func _fade_in(item: CanvasItem) -> void:
	item.modulate = Color(1, 1, 1, 0)
	var tween := create_tween()
	tween.tween_property(item, "modulate", Color.WHITE, BACKDROP_FADE)


## 4:3 ganz zeigen, mittig, Balken daneben (nicht füllen: beim Füllen fielen Schreibtisch und Lampe heraus – derselbe
## Befund wie beim Verbindungsschirm, intro_screen.gd)
func backdrop_rect() -> Rect2:
	if _mode == "3d":
		return Rect2(Vector2.ZERO, size)
	var scale := minf(size.x / IMAGE_SIZE.x, size.y / IMAGE_SIZE.y)
	var shown := IMAGE_SIZE * scale
	return Rect2(((size - shown) * 0.5).round(), shown.round())


## Das Bild-Rechteck füllt die ganze Bühne; wo das 4:3-Bild darin liegt, sagt der Shader (inner). So zeichnet EIN
## Rechteck Bild und Balkenfüllung, und der Übergang dazwischen ist ein Verlauf statt einer Kante.
func _layout_image() -> void:
	var r := backdrop_rect()
	_image.position = Vector2.ZERO
	_image.size = size
	if size.x >= 1.0 and size.y >= 1.0:
		_image_mat.set_shader_parameter("inner", Vector4(r.position.x / size.x, r.position.y / size.y,
			r.size.x / size.x, r.size.y / size.y))
		_image_mat.set_shader_parameter("aspect", size.y / size.x)


func projector_origin() -> Vector2:
	if _mode == "3d" and _office != null and is_instance_valid(_office) and _office.is_loaded():
		return _office.position + _office.projector_screen_point()
	var r := backdrop_rect()
	return r.position + _image_origin / IMAGE_SIZE * r.size


func office_backdrop() -> Control:
	if _mode == "3d" and _office != null and is_instance_valid(_office) and _office.is_loaded():
		return _office
	return null


## Der Hintergrund (3D-Raum oder Bild) wächst um pivot – der Sturz ins Hologramm über einem Bild-Hintergrund
func set_backdrop_zoom(zoom: float, pivot: Vector2) -> void:
	_backdrop.pivot_offset = pivot
	_backdrop.scale = Vector2.ONE * maxf(zoom, 0.01)


# ==============================================================================
#  UHR (oben links, wie im Original)
# ==============================================================================

func _build_clock() -> void:
	_clock_row = HBoxContainer.new()
	_clock_row.name = "Clock"
	_clock_row.position = CLOCK_MARGIN
	_clock_row.add_theme_constant_override("separation", 6)
	_clock_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_clock_row)
	_time_label = _clock_box("--:-- --")
	_date_label = _clock_box("--:--:-- GC")


func _clock_box(placeholder: String) -> HoloLabel:
	var box := HoloBox.new(8.0, 3.0)
	box.big = 0
	box.auto_appear = false
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_clock_row.add_child(box)
	var label := HoloLabel.new(placeholder, CLOCK_FONT_SIZE, HoloStyle.COL_CYAN_PALE, "tracked")
	label.typing_sound = false
	box.add_child(label)
	return label


func clock_area() -> Rect2:
	if _clock_row == null or not show_clock:
		return Rect2()
	return Rect2(_clock_row.position, _clock_row.get_combined_minimum_size())


func _update_clock() -> void:
	var now := Time.get_datetime_dict_from_system()
	var hour := int(now["hour"])
	var hour12 := hour % 12
	if hour12 == 0:
		hour12 = 12
	_time_label.text = "%02d:%02d %s" % [hour12, int(now["minute"]), "PM" if hour >= 12 else "AM"]
	_date_label.text = "%02d:%02d:%02d GC" % [int(now["day"]), int(now["month"]), int(now["year"]) % 100]


func _update_ambient() -> void:
	if not is_inside_tree():
		return
	sounds.call("background", ambient)


# ==============================================================================
#  SEITEN
# ==============================================================================

func current_page() -> Control:
	return _page if _page != null and is_instance_valid(_page) else null


## Neue Seite zeigen. Die alte klappt zusammen (vanish_all) und wird danach entfernt (queue_free); solange schluckt eine
## unsichtbare Fläche Klicks. Die neue Seite füllt content und baut sich gestaffelt auf.
func show_page(page: Control, vanish_old := true) -> float:
	var start := 0.0
	var old := current_page()
	_page = page
	if old != null and old != page:
		if vanish_old:
			start = vanish_all(old)
		_retire(old, start)
		_block(start)
	if page.get_parent() != content:
		if page.get_parent() != null:
			page.get_parent().remove_child(page)
		content.add_child(page)
	page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return appear_all(page, start)


func _retire(old: Control, after: float) -> void:
	if after <= 0.0:
		content.remove_child(old)
		old.queue_free()
		return
	get_tree().create_timer(after).timeout.connect(func() -> void:
		if is_instance_valid(old):
			if old.get_parent() != null:
				old.get_parent().remove_child(old)
			old.queue_free())


func _block(seconds: float) -> void:
	_block_left = maxf(_block_left, seconds)
	_blocker.visible = _block_left > 0.0


## Alle Holo-Rahmen (und Beschriftungen ohne Rahmen) unter root gestaffelt aufbauen, in Baumreihenfolge. Geschwister
## folgen einander im Abstand step; ein Rahmen IN einem Rahmen beginnt erst, wenn der äußere steht – vorher wäre er
## unsichtbar (der Inhalt eines Kastens blendet erst nach dem Füllen ein) –, und seine Geschwister staffeln sich ab
## dort. So warten die Kästen einer Ebene nicht auf die Knöpfe in einem Nachbarkasten.
## Rückgabe: Zeit, bis das letzte Element steht.
func appear_all(root: Node = null, start := 0.0, step := HoloStyle.STAGGER) -> float:
	if root == null:
		root = content
	# SCHNELLER LASER (2026-11-25): Sofort-Seite (Lobby) baut sich mit Strahlen auf, aber eng gestaffelt; das Fenster für
	# HoloStyle.fast_build beginnt jetzt
	if HoloStyle.is_instant(root):
		HoloStyle.mark_build(root)
		step = minf(step, HoloStyle.FAST_STAGGER)
	var items: Array[Node] = []
	_collect(root, items, false)
	var delays := {}
	var next_slot := {}               # Ebene (umgebender Rahmen, oder root) -> nächster freier Startzeitpunkt
	var end := start
	for node: Node in items:
		var parent := _frame_ancestor(node, delays)
		var level: Node = parent if parent != null else root
		if not next_slot.has(level):
			var first := start
			if parent != null:
				var frame: HoloFrame = parent.call("holo_frame")
				first = float(delays[parent]) + frame.duration()
			next_slot[level] = first
		var d: float = next_slot[level]
		node.call("holo_appear", d)
		delays[node] = d
		next_slot[level] = d + step
		end = maxf(end, d + float(node.call("holo_duration")))
	return end


## Alle sichtbaren Holo-Rahmen unter root zusammenklappen. Rückgabe: wie lange das dauert (0 = nichts zu sehen).
func vanish_all(root: Node = null) -> float:
	if root == null:
		root = content
	var items: Array[Node] = []
	_collect(root, items, false)
	var any := false
	for node: Node in items:
		if node.has_method("holo_frame"):
			var frame: HoloFrame = node.call("holo_frame")
			if frame.state != HoloFrame.State.IDLE and frame.state != HoloFrame.State.HIDDEN:
				any = true   # sonst war nichts zu sehen
			node.call("vanish")
		elif node.has_method("clear_typing"):
			node.call("clear_typing")
	return HoloStyle.VANISH_TIME if any else 0.0


## Missionsstart: jeder Rahmen der Seite und der Uhr baut sich RÜCKWÄRTS ab (holo_frame.retract) – zuletzt gebaute
## zuerst, eng gestaffelt, alle Strahlen laufen in die Linse zurück. Beschriftungen ohne Rahmen blenden aus. Rahmen
## ohne holo_retract (fremde Bausteine) klappen wie beim Seitenwechsel zusammen.
func retract_all(seconds := RETRACT_TIME, step := RETRACT_STEP) -> float:
	var items: Array[Node] = []
	_collect(content, items, false)
	_collect(_clock_row, items, false)
	var end := 0.0
	var delay := 0.0
	for i in range(items.size() - 1, -1, -1):
		var node := items[i]
		if node.has_method("holo_retract"):
			node.call("holo_retract", delay, seconds)
			end = maxf(end, delay + seconds)
			delay = minf(delay + step, RETRACT_SPREAD)
		elif node.has_method("holo_frame") and node.has_method("vanish"):
			node.call("vanish")
			end = maxf(end, HoloStyle.VANISH_TIME)
		elif node is CanvasItem:
			var label := node as CanvasItem
			create_tween().tween_property(label, "modulate:a", 0.0, seconds * 0.5)
	_fx.queue_redraw()
	return end


func _collect(node: Node, out: Array[Node], inside_frame: bool) -> void:
	if node is CanvasItem and not (node as CanvasItem).visible:
		return
	var is_frame := node.has_method("holo_frame")
	if is_frame:
		out.append(node)
	elif node.has_method("holo_framed") and not inside_frame:
		out.append(node)
	for child: Node in node.get_children():
		_collect(child, out, inside_frame or is_frame)


static func _frame_ancestor(node: Node, known: Dictionary) -> Node:
	var parent := node.get_parent()
	while parent != null:
		if known.has(parent):
			return parent
		parent = parent.get_parent()
	return null


static func find(node: Node) -> Control:
	var walk := node
	while walk != null:
		if walk.is_in_group(GROUP):
			return walk as Control
		walk = walk.get_parent()
	if node != null and node.is_inside_tree():
		return node.get_tree().get_first_node_in_group(GROUP) as Control
	return null


# ==============================================================================
#  LICHTSCHICHT
# ==============================================================================

func holo_register(frame: Control) -> void:
	if not _frames.has(frame):
		_frames.append(frame)
	_fx.queue_redraw()


func holo_unregister(frame: Control) -> void:
	_frames.erase(frame)
	_fx.queue_redraw()


func _process(delta: float) -> void:
	_time += delta
	if _power_t >= 0.0:
		# gedeckelt: das lange Bild unter dem Vorhang (power_up schließt das Vorladen ab) soll nichts überspringen
		_power_t += minf(delta, 0.05)
		_apply_power()
	if not _loads.is_empty() or _want != "" or _has_cold_room():
		_poll_rooms()
	if _block_left > 0.0:
		_block_left -= delta
		if _block_left <= 0.0:
			_blocker.visible = false
	_clock_next -= delta
	if _clock_next <= 0.0:
		_clock_next = 1.0
		_update_clock()
	_update_focus(delta)
	if not _frames.is_empty():
		_fx.queue_redraw()


## Solange eine Seite steht, tritt der Hintergrund zurück: erst nach FOCUS_DELAY (die Strahlen der ersten Kästen
## schießen noch übers volle Büro), dann weich über FOCUS_FADE. Ohne Seite kommt das volle Bild zurück. Nach Zeit statt
## nach „erster Kasten steht“: Seiten, die mit show_now() sofort dastehen, melden sich bei der Bühne gar nicht an.
func _update_focus(delta: float) -> void:
	var has_page := backdrop_focus and _has_page()
	_page_time = _page_time + delta if has_page else 0.0
	var target := 1.0 if has_page and _page_time >= HoloStyle.FOCUS_DELAY else 0.0
	if is_equal_approx(_focus, target):
		return
	_focus = move_toward(_focus, target, delta / HoloStyle.FOCUS_FADE)
	_apply_focus()


## Eine Seite = ein sichtbares Kind in content – oder direkt an der Bühne (erlaubt, siehe _on_child_entered), sofern
## es keine der eigenen Ebenen ist
func _has_page() -> bool:
	for child: Node in content.get_children():
		if child is CanvasItem and (child as CanvasItem).visible:
			return true
	for child: Node in get_children():
		if child == _backdrop or child == _clock_row or child == content or child == _blocker or child == _fx:
			continue
		if child is CanvasItem and (child as CanvasItem).visible:
			return true
	return false


func _apply_focus() -> void:
	var eased := smoothstep(0.0, 1.0, _focus)
	_image_mat.set_shader_parameter("amount", eased)
	if _office != null and is_instance_valid(_office):
		_office.set_focus(eased)
	if _outgoing != null and is_instance_valid(_outgoing):
		_outgoing.set_focus(eased)


func _has_cold_room() -> bool:
	for stored: Variant in _rooms.values():
		if is_instance_valid(stored) and (stored as OfficeBackdrop).is_loaded() and not (stored as OfficeBackdrop).is_warm():
			return true
	return false


# ==============================================================================
#  EINSCHALTEN (siehe Kopf)
# ==============================================================================

## Projektor einschalten: Raum aus Schwarz, Lichter nacheinander, die Linse zündet, danach baut sich die Uhr aus dem
## Projektor auf. Vorher wird das Vorladen abgeschlossen (siehe RAUMWECHSEL) – das Menü ruft power_up im selben Bild, in
## dem es den Vorhang zu heben beginnt, da deckt er noch. Rückgabe: Sekunden bis die Linse zündet (ab dann tragen ihre
## Strahlen Kästen).
func power_up(seconds := POWER_TIME) -> float:
	_settle_rooms()
	_power_len = maxf(seconds, 0.2)
	_power_t = 0.0
	if _want != "":
		_apply_backdrop()   # der Zielraum steht jetzt – tauschen, solange das Bild noch schwarz ist
	_apply_power()
	var lens_at := OfficeBackdrop.POWER_LENS_AT * _power_len
	var t := lens_at + POWER_CLOCK_LEAD
	for box: Node in _clock_row.get_children():
		if box.has_method("holo_appear"):
			box.call("holo_appear", t)   # nochmal = neu aufbauen
			t += CLOCK_STEP
	return lens_at


## Anteil der Einschaltzeit 0..1 (1 = steht, auch wenn power_up nie kam)
func _power_phase() -> float:
	if _power_t < 0.0:
		return 1.0
	return clampf(_power_t / _power_len, 0.0, 1.0)


## Einschaltzustand an Raum, Bild und Lichtstern geben. Übernimmt die Startfahrt die Kamera, steht sofort alles.
func _apply_power() -> void:
	var p := _power_phase()
	if _office != null and is_instance_valid(_office) and _office.cinematic:
		p = 1.0
	for room: Variant in [_office, _outgoing]:
		if room != null and is_instance_valid(room):
			(room as OfficeBackdrop).set_power(p)
	var k := smoothstep(0.0, OfficeBackdrop.POWER_FADE, p)
	_image.self_modulate = Color(k, k, k)
	var since := _power_t - OfficeBackdrop.POWER_LENS_AT * _power_len
	_power_flash = 0.0
	if since >= 0.0 and p < 1.0:
		_power_flash = smoothstep(0.0, POWER_FLASH_RISE, since) \
			* exp(-maxf(since - POWER_FLASH_RISE, 0.0) / POWER_FLASH_DECAY)
	if p >= 1.0:
		_power_t = -1.0
		_power_flash = 0.0
		_image.self_modulate = Color.WHITE
	_fx.queue_redraw()


func _draw_fx() -> void:
	var origin := _fx.get_global_transform_with_canvas().affine_inverse() * \
		(get_global_transform_with_canvas() * projector_origin())
	var to_fx := _fx.get_global_transform_with_canvas().affine_inverse()
	var lit := 0
	for i in range(_frames.size() - 1, -1, -1):
		# nicht erst in eine typisierte Variable holen: ein freigegebener Knoten löste dort einen Fehler aus
		if not is_instance_valid(_frames[i]) or not _frames[i].is_inside_tree():
			_frames.remove_at(i)
	for frame_owner: Control in _frames:
		if not _fx_visible(frame_owner):
			continue
		var frame: HoloFrame = frame_owner.call("holo_frame")
		var xform := to_fx * frame_owner.get_global_transform_with_canvas()
		frame.draw_fx(_fx, xform, origin, _time)
		if frame.beaming():
			lit += 1
	if lit > 0:
		# Die Linse glimmt, solange sie projiziert
		var pulse := 0.8 + 0.2 * sin(_time * 21.0)
		_fx.draw_circle(origin, 9.0, Color(HoloStyle.COL_PANEL_LINE, 0.10 * pulse))
		_fx.draw_circle(origin, 4.5, Color(HoloStyle.COL_CYAN_PALE, 0.25 * pulse))
		_fx.draw_circle(origin, 1.8, Color(HoloStyle.COL_WHITE, 0.8))
	if _power_flash > 0.001:
		_draw_ignition(origin, _power_flash)


## Die Linse zündet (Einschalten): weicher Hof, waagrechter Lichtstreif, kurzer senkrechter Strahl, heller Kern – derselbe
## Lichtstern wie beim Missionsstart (launch_sequence), nur kleiner und kühl
func _draw_ignition(p: Vector2, k: float) -> void:
	var col := HoloStyle.COL_CYAN_PALE
	for i in 5:
		var radius := (5.0 + float(i * i) * 4.5) * (0.7 + 0.3 * k)
		_fx.draw_circle(p, radius, Color(HoloStyle.COL_PANEL_LINE, 0.14 * k / (1.0 + float(i) * 0.6)))
	_streak(p, 240.0 * k, 1.5 + 1.5 * k, Color(col, 0.6 * minf(k, 1.0)))
	_streak(p, 2.0 + k, 34.0 * k, Color(col, 0.3 * minf(k, 1.0)))
	_fx.draw_circle(p, 2.0 + 3.0 * k, Color(1.0, 1.0, 1.0, 0.9 * minf(k, 1.0)))


## Raute mit hellen Mittelecken und durchsichtigen Spitzen – ein Lichtstreif, der zu den Enden ausläuft
func _streak(p: Vector2, half_w: float, half_h: float, color: Color) -> void:
	if half_w < 0.5 or half_h < 0.1:
		return
	var clear := Color(color, 0.0)
	_fx.draw_polygon(
		PackedVector2Array([p + Vector2(-half_w, 0.0), p + Vector2(0.0, -half_h), p + Vector2(half_w, 0.0),
			p + Vector2(0.0, half_h)]),
		PackedColorArray([clear, color, clear, color]))


## Licht nur für Rahmen, die man sieht: sichtbar im Baum, nicht ganz aus einer Bildlauffläche gerollt, und kein Rahmen
## darüber, dessen Inhalt noch unsichtbar ist (sonst zeigte das Licht auf einen Kasten, den es noch nicht gibt).
func _fx_visible(frame_owner: Control) -> bool:
	if not frame_owner.is_visible_in_tree():
		return false
	var rect := frame_owner.get_global_rect()
	var parent := frame_owner.get_parent()
	while parent != null and parent != self:
		if parent is Control:
			var c := parent as Control
			if c.clip_contents and not c.get_global_rect().intersects(rect):
				return false
			if c.has_method("holo_frame"):
				var outer: HoloFrame = c.call("holo_frame")
				if outer.content_alpha() < 0.05:
					return false
		parent = parent.get_parent()
	return true


## Die Lichtschicht bleibt das oberste Kind – auch wenn eine Seite direkt an die Bühne gehängt wird
func _on_child_entered(child: Node) -> void:
	if child != _fx and _fx != null and child != sounds:
		_raise_fx.call_deferred()


func _raise_fx() -> void:
	if _fx != null and _fx.get_parent() == self:
		move_child(_fx, -1)
