extends Control
## combat_mode.gd – Kampfmodus: Sobald ein Agent seine Waffe gezogen hat, bekommt jede Person und jedes Auto
## in Sicht einen farbigen Kasten – denselben Eckrahmen, den ein Ziel unter dem Mauszeiger bekommt
## (target_info.draw_brackets). So sieht man auf einen Blick, wen man vor sich hat:
##   Polizei blau · Unguided violett · Miliz grün · Church of the New Epoch gold · fremde Agenten rot-orange ·
##   Zivilbevölkerung grau · Streifenwagen blau, andere Autos bernstein.
## Die EIGENEN GEFOLGSLEUTE bekommen keinen Kasten (Wunsch des Spielers): Ein Rahmen sagt „Ziel“, und wer mit
## dem Trupp läuft, ist keins. Er stand außerdem dauernd da, weil der Persuadertron nach dem Bekehren gezogen bleibt.
## Ebenso die VERBÜNDETEN der Spielerfraktion (Kirche: Zeloten und Priester, Unguided: Punks – TargetInfo.player_ally),
## solange sie nicht selbst auf den Trupp schießen; dann bekommen sie ihren Kasten zurück, blinkend wie jeder Angreifer.
## Die FRAKTIONSFARBE bekommt nur, wer schon gescannt ist (target_info.gd: Maus drüber oder Nahscan der
## Implantate). Alle anderen sind grau wie die Zivilbevölkerung – man weiß eben noch nicht, wer dort steht,
## und ein Unguided in Zivil sieht aus wie jeder andere, bis man ihn erfasst hat.
## Wer gerade auf den Trupp schießt, dessen Kasten blinkt hell. Stecken alle Agenten die Waffen weg,
## verschwinden die Kästen.
## Fliegende Polizeidrohnen bekommen IMMER den blauen Kasten: Sie lassen sich gar nicht scannen (die
## Zielanzeige kennt nur Figuren und Autos), und eine Drohne mit Blaulicht muss auch niemand erst erfassen.
## Ebenso die MILITÄRSPINNEN (spiders.gd): immer der grüne Milizkasten um den Rumpf, blinkend, solange sie kämpfen.
##
## Gezeichnet wird auf dem Bildschirm, nicht am Modell: Ein Eckrahmen bleibt bei jedem Zoom gleich gut lesbar,
## während der frühere Leuchtrand am Mesh bei dieser Kamera nur eine matschige Aura war. Nebenbei arbeitet die
## Kennzeichnung damit auch in der Röntgen- und der Infrarot-Ansicht, wo der Overlay-Platz der Wärme-Markierung
## gehört – und sie sieht dort aus wie überall sonst.
## Verdeckte Ziele bekommen keinen Kasten (Prüfung nur im Takt, nicht je Bild); in den Sichtmodi sieht man
## durch Wände, dort gilt jedes Ziel als sichtbar.
## Als Control zeichnet es außerdem die Anzeige „KAMPFMODUS“ unter der Agenten-Leiste. Die Farblegende der
## Fraktionen darunter ist auf Wunsch des Spielers entfallen.

signal changed(active: bool)

## Kästen um die Ziele zeigen? Schalter SETTINGS → HUD → COMBAT BOXES (graphics_settings.gd, Ziel „static“ – wie die
## Brand- und Blutregler ein statischer Wert, den die Einstellungsseite im Menü setzt, bevor es die Stadt gibt). Aus:
## keine Kästen, auch nicht für Drohnen und Spinnen; die Anzeige „COMBAT MODE“ bleibt, sie sagt nur, dass eine Waffe gezogen ist.
static var boxes_enabled := true

const Config = preload("res://scripts/config.gd")
const TargetInfo = preload("res://scripts/ui/target_info.gd")

const TICK := 0.2
const MAX_MARKS := 80       # mehr Kästen als das wären ohnehin nur noch Konfetti
const BRACKET_THICK := 3.0  # etwas dünner als unter der Maus: es sind viele auf einmal
const FILL_ALPHA := 0.07    # ganz schwacher Farbschleier im Kasten, damit er als Fläche lesbar wird
const GROW := 3.0           # Abstand des Rahmens zum Ziel
## Quader um die Wagenmitte der Flugstreife. screen_box baut ihn ACHSPARALLEL, die Fahrtrichtung fällt
## also weg – darum steht in x und z die halbe DIAGONALE des Wagens (SW-Streifenwagen 4,60 x 2,22 m -> 2,56),
## nicht die halbe Breite. Mit den alten 1,3 (halbe Drohnenbreite) verfehlte der Kasten den Wagen der Länge nach.
## y = halbe Bauhöhe 0,49 (Schwebe-Pads bis Oberkante Leuchtbalken) plus etwas Reserve.
const DRONE_HALF := Vector3(2.56, 0.54, 2.56)
const DRONE_ENGAGE := 2     # police_drones.State.ENGAGE – als Zahl wie in minimap.gd, ohne preload
const SPIDER_ENGAGE := 1    # spiders.State.ENGAGE – ebenso als Zahl
const COL_POLICE := Color(0.15, 0.6, 1.0)
const COL_UNGUIDED := Color(0.85, 0.3, 1.0)
const COL_MILITIA := Color(0.1, 1.0, 0.3)
const COL_CHURCH := Color(1.0, 0.82, 0.3)
const COL_RIVAL := Color(1.0, 0.35, 0.15)
const COL_CIVILIAN := Color(0.62, 0.65, 0.72)   # Zivilbevölkerung UND alles noch nicht Gescannte:
												# grau, damit die Fraktionsfarben herausstechen
const COL_FOLLOWER := Color(0.3, 1.0, 0.55)
const COL_CAR := Color(1.0, 0.65, 0.15)
const ROLE_COLORS := {
	Config.ROLE_POLICE: COL_POLICE, Config.ROLE_PUNK: COL_UNGUIDED, Config.ROLE_SOLDIER: COL_MILITIA,
	Config.ROLE_ZEALOT: COL_CHURCH, Config.ROLE_PRIEST: COL_CHURCH, Config.ROLE_RIVAL_AGENT: COL_RIVAL,
}
const TOP := 84.0   # unter der Agenten-Leiste

var active := false

var _squad
var _crowd
var _traffic
var _target_info
var _npc_combat
var _vision
var drones               # police_drones.gd (wird nach dem Aufbau gesetzt), optional
var spiders              # spiders.gd: Militärspinnen (wird nach dem Aufbau gesetzt), optional
## {"target", "color", "pulse"} – im Takt zusammengestellt, jedes Bild gezeichnet. Eine Spinne trägt zusätzlich "half"
## (Halbmaße ihres Rumpfkastens): Daran erkennt _draw_marks sie, statt sie wie jedes andere Nicht-Node3D als Drohne zu vermessen.
var _marks: Array = []
var _tick := 0.0


func _init() -> void:
	name = "CombatMode"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


func setup(squad, crowd, traffic, target_info, npc_combat, vision) -> void:
	_squad = squad
	_crowd = crowd
	_traffic = traffic
	_target_info = target_info
	_npc_combat = npc_combat
	_vision = vision


func _process(delta: float) -> void:
	if _squad == null:
		return
	if active:
		queue_redraw()  # die Kästen hängen am Bild: jedes Bild neu zeichnen
	_tick -= delta
	if _tick > 0.0:
		return
	_tick = TICK
	var now_active := false
	for agent in _squad.agents:
		if agent.is_alive() and agent.weapon_drawn:
			now_active = true
			break
	if now_active != active:
		active = now_active
		changed.emit(active)
		queue_redraw()
		if not active:
			_marks.clear()
	if active:
		_collect_marks()


# ==============================================================================
#  MARKIERUNGEN
# ==============================================================================

## Wer bekommt einen Kasten? Jedes lebende, wache Ziele IM BILD mit freier Sicht von der Kamera aus.
## Läuft nur im Takt, und der Raycast kostet erst etwas, wenn das Ziel überhaupt auf dem Bildschirm liegt:
## Die Rechteck-Prüfung ist reine Rechnerei, die Sichtprüfung eine Anfrage an die Physik.
func _collect_marks() -> void:
	_marks.clear()
	if not boxes_enabled:
		return
	var screen := Rect2(Vector2.ZERO, size).grow(24.0)
	for person in _crowd.awake:
		if _marks.size() >= MAX_MARKS:
			break
		if person.is_dead or person.displaced or person.persuaded_by != null:
			continue   # eigene Gefolgsleute: kein Kasten (siehe Kopf)
		if TargetInfo.player_ally(person) and not _attacks_squad(person):
			continue   # Verbündete der Spielerfraktion ebenso (als EuroCorp nie)
		var rect: Rect2 = _target_info.screen_rect(person)
		if rect.size == Vector2.ZERO or not screen.intersects(rect):
			continue
		if not _target_info.camera_sees(person.global_position + Vector3.UP * person.body_height * 0.6):
			continue
		var pulse: bool = _npc_combat != null and _npc_combat.is_attacking(person)   # schießt auf den Trupp
		_marks.append({"target": person, "color": _color_of(person), "pulse": pulse})
	for car in _traffic.awake:
		if _marks.size() >= MAX_MARKS:
			break
		if not is_instance_valid(car.node):
			continue
		var car_rect: Rect2 = _target_info.screen_rect(car)
		if car_rect.size == Vector2.ZERO or not screen.intersects(car_rect):
			continue
		if not _target_info.camera_sees(car.node.global_position + Vector3.UP * 0.8):
			continue
		var known: bool = _target_info.is_scanned(car)
		var color: Color = COL_CIVILIAN
		if known:
			color = COL_POLICE if car.type_name == "police" else COL_CAR
		_marks.append({"target": car, "color": color, "pulse": false})
	# MILITÄRSPINNEN: immer grün (Miliz) – wie die Drohne lässt sie sich nicht scannen, und eine acht Beine breite Kampfmaschine
	# muss niemand erst erfassen. Der Kasten umfasst nur den Rumpf (spiders.screen_half), nicht die Beine: Er sagt, wohin man
	# zielt. Im Gefecht blinkt er. Ohne MAX_MARKS-Deckel: Es sind ein, zwei Spinnen, und im dichten Gewühl wäre ausgerechnet
	# der gefährlichste Gegner der, der keinen Kasten mehr bekommt.
	if spiders != null:
		for spider in spiders.spiders:
			if bool(spider.asleep) or not is_instance_valid(spider.node) or not spiders.alive(spider):
				continue
			var mitte: Vector3 = spider.node.global_position
			var half := _spider_half(spider)
			var box: Rect2 = _target_info.screen_box(mitte, half)
			if box.size == Vector2.ZERO or not screen.intersects(box):
				continue
			if not _target_info.camera_sees(mitte):
				continue
			_marks.append({"target": spider, "color": COL_MILITIA, "pulse": int(spider.state) == SPIDER_ENGAGE,
				"half": half})
	if drones == null:
		return
	for drone in drones.drones:
		if _marks.size() >= MAX_MARKS:
			break
		if drone.asleep or not is_instance_valid(drone.node):
			continue
		var at: Vector3 = drone.node.global_position
		if _target_info.screen_box(at, DRONE_HALF).size == Vector2.ZERO:
			continue
		if not _target_info.camera_sees(at):
			continue
		_marks.append({"target": drone, "color": COL_POLICE, "pulse": drone.state == DRONE_ENGAGE})


## Schießt diese Figur gerade auf einen Agenten oder Gefolgsmann? (Ein gereizter Verbündeter ist wieder ein Ziel.)
func _attacks_squad(person) -> bool:
	if _npc_combat == null:
		return false
	var target = _npc_combat.target_of(person)
	if target == null or not is_instance_valid(target):
		return false
	return target.has_method("set_disguised") or target.get("persuaded_by") != null


## Halbmaße des Rumpfkastens einer Spinne. screen_box baut den Quader ACHSPARALLEL – die Drehung der Spinne fällt weg. Darum
## steht in x und z beide Male das größere Maß (wie die halbe Diagonale beim Drohnenkasten): Sonst verfehlte der Kasten den
## 6,4 m langen Rumpf, sobald sie quer zur Weltachse läuft.
func _spider_half(spider) -> Vector3:
	var half: Vector3 = spiders.screen_half(spider)
	var flach := maxf(half.x, half.z)
	return Vector3(flach, half.y, flach)


## Die Fraktionsfarbe gibt es erst nach dem Scan. Vorher ist jeder weiß wie die Zivilbevölkerung – genau
## das ist der Punkt: Man sieht, DASS dort jemand steht, aber nicht, wer. Gefolgsleute sind immer bekannt
## (target_info.known_without_scan): Wen man selbst bekehrt hat, muss man nicht erst erfassen.
func _color_of(person) -> Color:
	if not _target_info.is_scanned(person):
		return COL_CIVILIAN
	if person.persuaded_by != null:
		return COL_FOLLOWER
	return ROLE_COLORS.get(person.role, COL_CIVILIAN)


# ==============================================================================
#  ANZEIGE
# ==============================================================================

func _draw() -> void:
	if not active:
		return
	if boxes_enabled:   # im F10-Panel mitten im Gefecht abgeschaltet: die Kästen des letzten Takts nicht mehr zeichnen
		_draw_marks()
	var font := get_theme_default_font()
	var blink := fmod(Time.get_ticks_msec() / 1000.0, 1.0) < 0.65
	var title := "COMBAT MODE"
	# Rechts an der Säule vorbei (side_column belegt den linken Rand ab 8 px auf 42 px Breite) – vorher
	# lagen Titel und Legende zur Hälfte darunter.
	var x := 62.0
	var y := TOP
	var title_color := Color(1.0, 0.2, 0.2) if blink else Color(0.6, 0.1, 0.12)
	var title_width := font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
	draw_rect(Rect2(x - 6.0, y - 2.0, title_width + 12.0, 22.0), Color(0.05, 0.0, 0.02, 0.78))
	draw_rect(Rect2(x - 6.0, y - 2.0, title_width + 12.0, 22.0), title_color, false, 1.5)
	draw_string_outline(font, Vector2(x, y + 15.0), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, 4, Color.BLACK)
	draw_string(font, Vector2(x, y + 15.0), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, title_color)


## Ein Eckrahmen je markiertem Ziel, genau wie unter dem Mauszeiger. Wer gerade auf den Trupp schießt,
## dessen Rahmen schlägt zwischen seiner Fraktionsfarbe und Weiß hin und her.
func _draw_marks() -> void:
	var screen := Rect2(Vector2.ZERO, size)
	var flash := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.012)
	for mark: Dictionary in _marks:
		var target = mark["target"]
		if mark.has("half"):
			# Spinne: Sterbende und Wracks verlieren ihren Kasten sofort (spiders.alive), nicht erst im Takt
			if spiders == null or not is_instance_valid(target) or not spiders.alive(target):
				continue
		elif not _alive(target):
			continue
		var rect: Rect2 = _rect_of(target, mark.get("half"))

		if rect.size == Vector2.ZERO or not screen.intersects(rect.grow(24.0)):
			continue
		rect = rect.grow(GROW)
		var color: Color = mark["color"]
		if bool(mark["pulse"]):
			color = color.lerp(Color.WHITE, flash)
		draw_rect(rect, Color(color, FILL_ALPHA))
		TargetInfo.draw_brackets(self, rect, color, BRACKET_THICK)


## Figur, Auto oder Drohne: Ist das Ziel noch da? (Tote und Wracks verlieren ihren Kasten sofort, nicht
## erst im Takt.) Figuren sind selbst Node3D, Autos und Drohnen hängen an einem .node.
static func _alive(target) -> bool:
	if not is_instance_valid(target):
		return false   # schon freigegeben (Leiche abgeräumt, Wagen weg): `is` auf einer freien Instanz meldet sonst jedes Bild einen Fehler
	if target is Node3D:
		return is_instance_valid(target) and not target.is_dead and not target.displaced
	return is_instance_valid(target.node)


## Das passende Bildschirmrechteck: Figuren und Autos kann die Zielanzeige selbst vermessen, eine Drohne
## bekommt einen Quader um die Rumpfmitte. half: Halbmaße eines eigenen Quaders (Militärspinne, siehe _marks) – damit landet
## die Spinne NICHT im Drohnenzweig, der jedes andere Ziel ohne Node3D und ohne half_width mit DRONE_HALF vermisst.
func _rect_of(target, half = null) -> Rect2:
	if half != null:
		return _target_info.screen_box(target.node.global_position, half)
	if target is Node3D or target.get("half_width") != null:
		return _target_info.screen_rect(target)
	return _target_info.screen_box(target.node.global_position, DRONE_HALF)
