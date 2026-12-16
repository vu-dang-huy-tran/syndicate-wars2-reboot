extends RefCounted
## life_seed.gd – SAAT DES STADTLEBENS (Nutzer 2026-10-20: „bürger bewegen sich zufällig aber wenn ich die map restarte dann
## bewegen sie sich gleich. arbeite mit seeds“ und „der seed bleibt für jede map gleich, kann aber im editor geändert werden.“).
## Einbinden mit: const LifeSeed = preload("res://scripts/world/life_seed.gd")
##
## EINE Zahl je Karte (Mission: world.life_seed, mission_data.gd; fehlt sie, leitet MissionData.default_life_seed sie aus der
## Datei ab – jede Karte bekommt so ihre eigene). Gleiche Karte + gleiche Saat = dasselbe Leben bei jedem Start; andere Saat =
## anderes Leben. Die Testumgebung überstimmt sie mit SW2_LIFE_SEED (choose).
##
## WER DARAUS WÜRFELT: alles, was das LEBEN der Stadt würfelt – Startplätze und Nachschub der Passanten, Hostessen, Waffen der
## Bewaffneten, Straßenkriminalität, Pausentakt, Stadtleben/Gruppen/Kiosks, Verkehr, Polizeistreifen und -einsätze, Drohnen,
## Spinnen, die Jagd der Zentralen. Jede Quelle mit EIGENEM Salz (mix/rng), damit ein zusätzlicher Wurf an einer Stelle die
## Folge der anderen nicht verschiebt.
## WER NICHT: der Stadtbau (ctx.rng = Config.CITY_SEED), die Lage der Zentralen (hash([CITY_SEED, HQ_SEED])) und alles, was
## Häuser, Straßen, Viertel oder Keller baut – die Stadt sieht bei jeder Saat gleich aus, nur ihr Leben ändert sich.
## Der globale Zufall (randf/randi und alles, was die Engine selbst würfelt, z. B. NavigationServer3D.region_get_random_point)
## wird einmal nach dem Stadtbau mit mix("global") gesetzt (main.gd, _seed_global_life).
##
## Statisch, weil die Saat für EIN Spiel gilt und von überall gebraucht wird: main.gd setzt sie vor dem Stadtbau (set_value bzw.
## choose) und reset() beim Start jeder Spielszene – ein voriges Spiel darf nie durchsickern.

const Config = preload("res://scripts/config.gd")

## Umgebungsvariable der Tests: ganze Zahl = diese Saat statt der der Mission (leer/ungültig = keine Vorgabe)
const ENV_KEY := "SW2_LIFE_SEED"

## Saat dieses Spiels (0 = Vorgabe vor dem ersten set_value – würfelt trotzdem reproduzierbar)
static var value := 0


static func set_value(v: int) -> void:
	value = v


## Zahl für einen Zufallsgeber: Stadt-Saat, Lebens-Saat und das Salz der Quelle (Text oder Zahl – je Quelle ein eigenes)
static func mix(salt) -> int:
	return hash([Config.CITY_SEED, value, salt])


## Eigener Zufallsgeber einer Quelle, schon gesetzt (seed = mix(salt))
static func rng(salt) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = mix(salt)
	return r


## Zurück auf die Vorgabe (Start jeder Spielszene, main._ready)
static func reset() -> void:
	value = 0


## Saat für diesen Start festlegen: die der Karte – außer SW2_LIFE_SEED gibt eine vor. Gibt die gültige Saat zurück.
static func choose(map_value: int) -> int:
	var env := OS.get_environment(ENV_KEY).strip_edges()
	set_value(env.to_int() if env.is_valid_int() else map_value)
	return value


## Gibt die Testumgebung eine Saat vor? (Nur fürs Log.)
static func env_forced() -> bool:
	return OS.get_environment(ENV_KEY).strip_edges().is_valid_int()
