extends Node3D
## spinner.gd – DREHENDES TEIL (Config.INTERIOR_MOTION): Deckenventilator, Lüfterrad, Drehschild.
##
## Der billigste Weg, einen Innenraum lebendig aussehen zu lassen: Aus 50 Grad Kameraneigung sieht man einem
## Ventilator genau von der Seite zu, auf der die Drehung auffällt. Eine Zeile Arbeit je Bild, keine Physik,
## keine Partikel.
##
## WARUM EIN EIGENER KNOTEN und nicht ein Shader: Die Flügel sind Quader aus dem gemeinsamen Mesh-Cache und
## teilen sich ihr Material mit dem Rest der Deckeninstallation. Ein Vertex-Shader müsste ein eigenes
## Material bekommen und damit einen eigenen Zeichenaufruf – der Knoten kostet weniger.

## Umdrehungen: speed ist Bogenmaß je Sekunde. 2,4 sind gut 23 Umdrehungen je Minute – langsam genug, dass
## die Flügel einzeln zu sehen bleiben und nicht zu einer grauen Scheibe verschmieren.
var speed := 2.4
var axis := Vector3.UP


func _ready() -> void:
	name = "Ventilator"


func _process(delta: float) -> void:
	rotate(axis, speed * delta)
