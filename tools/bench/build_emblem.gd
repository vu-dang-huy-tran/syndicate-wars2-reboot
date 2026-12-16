extends SceneTree
## Godot --headless --path . --script res://tools/bench/build_emblem.gd
## Fenstertextur und Windows-Icon aus demselben transparenten Original.

const BASE := "res://assets/ui/"
const SIZES := [16, 20, 24, 32, 40, 48, 64, 96, 128, 256]

func _initialize() -> void:
	var original := Image.load_from_file(ProjectSettings.globalize_path(BASE + "syndicate_emblem.png"))
	if original == null or original.get_width() != original.get_height() or original.detect_alpha() == Image.ALPHA_NONE:
		push_error("Das Emblem braucht ein quadratisches PNG mit Alphakanal.")
		quit(1)
		return
	var frames: Array[PackedByteArray] = []
	for pixels: int in SIZES:
		var icon := original.duplicate() as Image
		icon.resize(pixels, pixels, Image.INTERPOLATE_LANCZOS)
		var frame := icon.save_png_to_buffer()
		if frame.is_empty() or (pixels == 256 and icon.save_png(BASE + "syndicate_icon.png") != OK):
			quit(1)
			return
		frames.append(frame)
	var file := FileAccess.open(BASE + "syndicate.ico", FileAccess.WRITE)
	if file == null:
		quit(1)
		return
	file.store_16(0)
	file.store_16(1)
	file.store_16(frames.size())
	var offset := 6 + frames.size() * 16
	for i in frames.size():
		for dimension in 2:
			file.store_8(SIZES[i] % 256)
		file.store_16(0)
		file.store_16(1)
		file.store_16(32)
		file.store_32(frames[i].size())
		file.store_32(offset)
		offset += frames[i].size()
	for frame in frames:
		file.store_buffer(frame)
	file.close()
	print("Emblem exportiert ", SIZES)
	quit()
