extends RefCounted

static var n := 0
static var f := -1


static func t(w: String) -> void:
	var g := Engine.get_process_frames()
	if g != f:
		f = g
		n = 0
	n += 1
	if n % 3000000 == 0:
		push_warning("HANGGUARD %s n=%d" % [w, n])
