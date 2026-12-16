extends Control
## subtitle_view.gd – Untertitel der Zwischensequenz (cutscene_player): zeichnet subtitle_style.gd über das ganze Bild
## und treibt dessen Animation mit einer eigenen Uhr (_t: Sekunden seit der neuen Zeile). line = "SPRECHER: Satz";
## Ein-/Ausblenden über modulate:a macht der cutscene_player. bar_height > 0: mittig im unteren Balken (Letterbox),
## sonst bottom_gap über dem unteren Rand.

const SubtitleStyle = preload("res://scripts/ui/subtitle_style.gd")

var line := "":
	set(value):
		line = value
		var parts := SubtitleStyle.split(value)
		_speaker = parts[0]
		_text = parts[1]
		_t = 0.0
		_settle = SubtitleStyle.settle_time(_speaker, _text)
		set_process(_text != "")
		queue_redraw()
var bottom_gap := 40.0:
	set(value):
		bottom_gap = value
		queue_redraw()
## > 0: der Untertitel steht senkrecht mittig in einem Balken dieser Höhe am unteren Rand (Letterbox)
var bar_height := 0.0:
	set(value):
		bar_height = value
		queue_redraw()

var _speaker := ""
var _text := ""
var _t := 99.0
var _settle := 0.0


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(false)


## Animationsuhr: zeichnet jedes Bild neu, bis alles steht – danach ruht der Knoten
func _process(delta: float) -> void:
	_t += delta
	queue_redraw()
	if _t > _settle:
		set_process(false)


func _draw() -> void:
	if _text == "":
		return
	# Bildgröße statt size: unter einem CanvasLayer zieht ein Control seine Anker nicht auf (size blieb 0, nichts zu sehen)
	var area := get_viewport_rect().size
	# Im Balken breiter (eine Zeile passt meist), sonst wie die Durchsage
	var width := minf(area.x * 0.8, 1250.0) if bar_height > 0.0 else minf(area.x * 0.6, 900.0)
	var gap := bottom_gap
	if bar_height > 0.0:
		var block := SubtitleStyle.height(_speaker, SubtitleStyle.wrap_rows(_text, width).size())
		gap = maxf((bar_height - block) * 0.5 + 4.0, 8.0)
	SubtitleStyle.draw(self, area.x * 0.5, area.y - gap, width, _speaker, _text, 1.0, _t)
