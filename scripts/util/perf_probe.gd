extends RefCounted
## perf_probe.gd – STOPPUHR FÜR LEISTUNGSSPITZEN (Leistungsumbau Stufe 1, 2026-10-26).
##
## Nur aktiv mit der Umgebungsvariable SW2_AI_PROF=1 (Messläufe); sonst kostet ein Aufruf einen einzigen bool-Test. Ein System
## nimmt die Startzeit mit start() und meldet mit lap(); was länger als LIMIT_MS dauerte, steht als Zeile
## "AIPROF <system> <teil> <ms>" im Log. So lassen sich die Spitzen EINZELNER Bilder (pp_driver: SYS_MAX) einer Funktion
## zuordnen, ohne das Projekt zu kopieren und umzubenennen (alte Methode: instrument.py, siehe Gedächtnis).

static var on: bool = OS.get_environment("SW2_AI_PROF") == "1"
const LIMIT_MS := 1.5


## Startzeit in Mikrosekunden (0, wenn die Stoppuhr aus ist)
static func start() -> int:
	return Time.get_ticks_usec() if on else 0


## Zeit seit t0 melden, falls über LIMIT_MS; liefert die neue Startzeit für den nächsten Abschnitt
static func lap(system: String, part: String, t0: int) -> int:
	if not on:
		return 0
	var now := Time.get_ticks_usec()
	var ms := (now - t0) / 1000.0
	if ms >= LIMIT_MS:
		print("AIPROF %s %s %.2f ms f=%d" % [system, part, ms, Engine.get_process_frames()])
	return now
