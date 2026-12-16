extends Node3D
## light_flicker.gd – KONTAKTFEHLER einer Deckenlampe (Config.INTERIOR_MOTION).
##
## Drinnen war alles starr, während draußen Regen, Nebel, Staub und Dampf laufen. Eine einzige flackernde
## Röhre bringt einen ganzen Raum zum Leben – aber nur, wenn sie sich wie ein DEFEKT verhält und nicht wie
## ein Blinklicht: lange ruhig, dann ein kurzer Aussetzer mit zwei, drei Zuckungen, dann wieder ruhig.
##
## WAS MITGEHT: Die Lampe dimmt das Licht UND ihre Leuchtfläche. Dimmte nur das Licht, bliebe der
## Lampenkörper hell und der Aussetzer sähe aus wie ein Fehler der Grafik. Dafür bekommt die flackernde
## Lampe eine eigene Kopie des Leuchtmaterials (building_interiors._add_lamp_body gibt sie zurück) – das
## gemeinsame Material aller Lampen zu verstellen würde die ganze Etage mitflackern lassen.
##
## KOSTEN: ein _process je flackernder Lampe. Es gibt nur auf der GEZEIGTEN Etage Licht, und davon flackert
## nach Config.INTERIOR_FLICKER_CHANCE etwa jede siebte – also zwei bis drei Knoten im ganzen Spiel.

var _light: SpotLight3D = null
var _lens: StandardMaterial3D = null
var _light_energy := 1.0
var _lens_energy := 1.0
var _phase := 0.0
var _time := 0.0
## Dauer eines Aussetzers und Abstand zwischen zweien. Der Abstand ist bewusst lang: Flackert es ständig,
## sieht der Raum nach Disko aus statt nach kaputter Leuchtstoffröhre.
const BURST := 0.55
const PERIOD := 7.5


func setup(light: SpotLight3D, lens: Material, phase: float) -> void:
	_light = light
	_light_energy = light.light_energy
	if lens is StandardMaterial3D:
		_lens = lens
		_lens_energy = _lens.emission_energy_multiplier
	# Versatz aus der Position: Zwei Lampen im selben Haus setzen nie gleichzeitig aus.
	_phase = fposmod(absf(phase) * 1.618, PERIOD)
	name = "Flackern"


func _process(delta: float) -> void:
	if not is_instance_valid(_light):
		queue_free()
		return
	_time += delta
	var t := fposmod(_time + _phase, PERIOD)
	var factor := 1.0
	if t < BURST:
		# Drei überlagerte schnelle Schwingungen: unregelmäßig genug, dass kein Takt zu hören ist.
		var u := t / BURST
		var wave := sin(u * 47.0) * 0.5 + sin(u * 113.0) * 0.3 + sin(u * 23.0) * 0.2
		# Am Anfang und Ende des Aussetzers weich einblenden, sonst springt die Helligkeit hart.
		var envelope := sin(u * PI)
		factor = clampf(1.0 - envelope * (0.55 + 0.45 * wave), 0.12, 1.0)
	_light.light_energy = _light_energy * factor
	if _lens != null:
		_lens.emission_energy_multiplier = _lens_energy * factor
