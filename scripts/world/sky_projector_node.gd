extends Node3D
## sky_projector_node.gd – Uhr und Ton eines Himmelsprojektors (advertising_builder.sky_projector).
##
## UHR: Bild (holo_projection / holo_figure) und Schreibstrahl (sky_write_beam) lesen ihren Schreibtakt aus dem
## Uniform write_clock, das dieser Knoten jedes Bild setzt – nicht aus der Shader-Zeit TIME. Die lässt sich aus
## GDScript nicht auslesen, und der Ton muss genau dann laufen, wenn der Strahl schreibt.
## TON: Das Zeichengeräusch aus dem Menü von Syndicate Wars (DrawLong1.WAV, 0,67 s) wird während der Schreibphase
## immer wieder neu angespielt und klingt danach natürlich aus (in Schleife riss es am Ende mitten im Klang ab);
## leise und nur in der Nähe (Config.SFX_SKY_DRAW_*; das Ohr sitzt am Kamera-Pivot).

const Config = preload("res://scripts/config.gd")

var materials: Array[ShaderMaterial] = []
var sound: AudioStreamPlayer3D
var clock := 0.0


func _process(delta: float) -> void:
	clock += delta
	for mat in materials:
		mat.set_shader_parameter("write_clock", clock)
	if sound != null and not sound.playing and fmod(clock, Config.SKY_WRITE_PERIOD) < Config.SKY_WRITE_TIME:
		sound.play()
