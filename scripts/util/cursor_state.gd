extends RefCounted
## cursor_state.gd – MERKT SICH DEN EIGENEN MAUSZEIGER (Nutzerwunsch 2026-10-05: „warum wird der Mauszeiger nicht mit
## aufgenommen?“). Godot zeigt eigene Zeiger als HARDWARE-Zeiger des Betriebssystems: Sie stehen nie im gerenderten
## Bild und damit auch nie in der F12-Aufnahme (screen_recorder.gd liest die Wurzeltextur). Wer einen Zeiger setzt, geht
## deshalb hierüber: set_cursor reicht unverändert an Input.set_custom_mouse_cursor weiter (auf dem Schirm ändert sich
## nichts) UND merkt sich Quelle und Angelpunkt je Form. Der Rekorder fragt current() je aufgenommenem Bild ab und
## mischt den Zeiger selbst ins Video.
##
## Das Image entsteht erst bei der ersten Abfrage – also nur während einer Aufnahme – und bleibt je Quelle gemerkt:
## ImageTexture.get_image() liest von der Grafikkarte zurück, das soll weder bei jedem Zeigerwechsel noch ohne Aufnahme
## passieren. Die animierten Zeiger (target_info.gd, 6 Einzelbilder je Art) kosten so je Einzelbild genau einmal.
##
## ÖFFENTLICH (statisch)
##   set_cursor(image: Resource, shape := Input.CURSOR_ARROW, hotspot := Vector2.ZERO) -> void
##                                 wie Input.set_custom_mouse_cursor (Texture2D, Image oder null = Systemzeiger)
##   current() -> Dictionary       {image: Image (RGBA8), hotspot: Vector2} der gerade gezeigten Form; {} = Systemzeiger
##   release() -> void             Merkliste leeren (Rekorder beim Spielende – keine Bilder in statischen Variablen)

## Mehr Bilder werden nie gemerkt (jede Mission baut ihre Zeiger neu); darüber wird die Merkliste geleert
const MAX_IMAGES := 256

## Form (Input.CursorShape) -> {"source": Resource, "hotspot": Vector2}
static var _shapes := {}
## Instanz-ID der Quelle -> Image in RGBA8. Über die ID statt der Quelle selbst: Die Liste hält so keine Texturen
## alter Missionen am Leben.
static var _images := {}


static func set_cursor(image: Resource, shape: Input.CursorShape = Input.CURSOR_ARROW,
		hotspot := Vector2.ZERO) -> void:
	Input.set_custom_mouse_cursor(image, shape, hotspot)
	if image == null:
		_shapes.erase(shape)
	else:
		_shapes[shape] = {"source": image, "hotspot": hotspot}


static func current() -> Dictionary:
	var entry: Dictionary = _shapes.get(Input.get_current_cursor_shape(), {})
	if entry.is_empty():
		return {}
	var source: Resource = entry["source"]
	if source == null:
		return {}
	var image := _image_of(source)
	if image == null:
		return {}
	return {"image": image, "hotspot": entry["hotspot"]}


static func release() -> void:
	_shapes.clear()
	_images.clear()


static func _image_of(source: Resource) -> Image:
	var id := source.get_instance_id()
	if _images.has(id):
		return _images[id]
	var image: Image = null
	if source is Image:
		image = (source as Image).duplicate() as Image   # nie das Bild des Aufrufers umwandeln
	elif source is Texture2D:
		image = (source as Texture2D).get_image()        # ist schon eine Kopie
	if image == null or image.is_empty():
		return null
	if image.is_compressed():
		image.decompress()
	if image.get_format() != Image.FORMAT_RGBA8:
		image.convert(Image.FORMAT_RGBA8)
	if _images.size() >= MAX_IMAGES:
		_images.clear()
	_images[id] = image
	return image
