extends LineEdit
## holo_entry.gd – TEXTEINGABE IM HOLO-LOOK (Benutzername bei + NEW USER): ein LineEdit mit durchscheinendem Feld,
## Fliederrand (Fokus: Cyan), Cyan-Schreibmarke, wahlweise nur Großbuchstaben, und den Tasttönen des Originals:
## letter_enter.wav für jedes neue Zeichen, letter_delete.wav beim Löschen (gedrosselt, auch bei gehaltener Taste).
## Eine ungültige Eingabe markiert set_invalid(true) rot – die Prüfregeln selbst kennt die Seite.
##
## ÖFFENTLICH
##   HoloEntry.new(placeholder := "", max_chars := 16)
##   var force_uppercase := true     Eingabe sofort in Großbuchstaben (Schreibmarke bleibt stehen)
##   var letter_sounds := true
##   func set_invalid(on: bool)      roter Rand
##   (sonst alles von LineEdit: text, text_changed, text_submitted, max_length, …)

const HoloStyle = preload("res://scripts/ui/holo/holo_style.gd")
const HoloSounds = preload("res://scripts/ui/holo/holo_sounds.gd")

var force_uppercase := true
var letter_sounds := true
var _last_length := 0
var _invalid := false


func _init(placeholder := "", max_chars := 16) -> void:
	placeholder_text = placeholder
	max_length = max_chars
	caret_blink = true
	context_menu_enabled = false
	add_theme_font_override("font", HoloStyle.font("title"))
	add_theme_font_size_override("font_size", 18)
	add_theme_color_override("font_color", HoloStyle.COL_WHITE)
	add_theme_color_override("caret_color", HoloStyle.COL_CYAN)
	add_theme_color_override("selection_color", Color(HoloStyle.COL_BUTTON_FILL, 0.8))
	add_theme_color_override("font_placeholder_color", HoloStyle.COL_TEXT_DIM)
	add_theme_constant_override("caret_width", 2)
	_restyle()
	text_changed.connect(_on_text_changed)


func _ready() -> void:
	_last_length = text.length()


func set_invalid(on: bool) -> void:
	if on == _invalid:
		return
	_invalid = on
	_restyle()


func _restyle() -> void:
	var normal := HoloStyle.field_box(false)
	var focus := HoloStyle.field_box(true)
	if _invalid:
		normal.border_color = HoloStyle.COL_RED
		focus.border_color = HoloStyle.COL_RED
	add_theme_stylebox_override("normal", normal)
	add_theme_stylebox_override("focus", focus)
	add_theme_stylebox_override("read_only", normal)


func _on_text_changed(new_text: String) -> void:
	if force_uppercase and new_text != new_text.to_upper():
		var caret := caret_column
		text = new_text.to_upper()   # setzt text_changed nicht erneut ab
		caret_column = caret
	var length := text.length()
	if letter_sounds:
		if length > _last_length:
			HoloSounds.play(HoloSounds.LETTER_ENTER)
		elif length < _last_length:
			HoloSounds.play(HoloSounds.LETTER_DELETE)
	_last_length = length
