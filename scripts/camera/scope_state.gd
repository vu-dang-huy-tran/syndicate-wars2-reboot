extends RefCounted
## scope_state.gd – ZIELFERNROHR (2026-11-25): gemeinsamer Zustand aller Fernrohr-Module und Haken (Vertrag S/zielfernrohr/VERTRAG.md).
## NUR WERTE, NIE KNOTEN: ein statischer Knotenverweis überlebt den Szenenabbau (Absturz Exit 139, siehe Fx.release). Schreiber ist allein
## camera_rig.scope_step / sniper_scope (Trupp KAMERA); alle anderen lesen. phase == OFF und world == false heißt: Iso, jeder Haken bitgleich.

const OFF := 0          # Iso
const IN := 1           # Tauchflug + Iris hinein
const ON := 2           # im Fernrohr
const OUT := 3          # Iris + Rückflug
const MAGS := [1.0, 1.5, 2.0, 3.0, 4.0, 5.0, 6.5, 8.0, 10.0]   # Rasten (ungetypte Konstante: parst sicher)
const BASE_FOV := 40.0          # senkrecht, = Iso-FOV
const FAR := 400.0              # Sichtweite im Visier, fest je Sitzung (Leiter: 400 -> 320 -> 260, Vertrag 9)
const FADE_BEGIN_K := 0.6       # Fern-Überblendung beginnt bei FAR * 0,6
const FADE_END_K := 0.95        # ... und ist bei FAR * 0,95 ganz Himmel; Kuppel bei fade_end + 10

static var phase := OFF
static var t := 1.0              # Fortschritt der laufenden Blende 0..1 (IN/OUT), sonst 1
static var world := false        # Welt umgeschaltet (gesetzt im Schwarz der Iris, gelöscht im Schwarz des Austritts)
static var iris := 1.0           # Blende 0 = zu .. 1 = offen (Overlay zeichnet; im Flug = Vollbild-Blende, im Visier = Okular)
static var dome := 0.0           # Himmelskuppel + Fern-Überblendung 0..1 (Einblendung im Flug, 1 im Visier)
static var exit_kind := 0        # 0 normal, 1 Störung "SIGNAL LOST", 2 sofort
static var mag := 1.0            # Istvergrößerung (gedämpft)
static var mag_index := 2        # Raste in MAGS (Zielwert)
static var fov := 40.0           # senkrechtes FOV in Grad (Istwert)
static var eye := Vector3.ZERO   # Augpunkt (Welt)
static var look := Vector3.FORWARD   # Blickrichtung (Welt, normiert, mit Schwanken/Rückstoß)
static var focus := Vector3.ZERO     # gedämpfter Fokus (Welt): Fadenkreuz-Treffer, sonst 80 m voraus am Boden
static var range_m := 0.0        # Entfernungsmesser Auge -> Fadenkreuz-Treffer in m (0 = kein Treffer bis FAR)
static var steady := 0.0         # Luft angehalten 0..1
static var breath := 1.0         # Atemvorrat 0..1
static var agent_id := 0         # Instanz-ID des Schützen (0 = keiner)
static var far := FAR
static var fade_begin := FAR * FADE_BEGIN_K
static var fade_end := FAR * FADE_END_K
static var serial := 0           # +1 bei jedem Eintritt


static func active() -> bool:
	return phase != OFF


static func reset() -> void:
	phase = OFF
	t = 1.0
	world = false
	iris = 1.0
	dome = 0.0
	exit_kind = 0
	mag = 1.0
	fov = BASE_FOV
	steady = 0.0
	breath = 1.0
	agent_id = 0
	range_m = 0.0
