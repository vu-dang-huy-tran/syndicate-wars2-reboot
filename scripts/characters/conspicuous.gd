extends RefCounted
## conspicuous.gd – AUFFÄLLIGKEIT (Nutzerwunsch 2026-10-01: „polizei prüft häufiger wenn menschen vor ihnen rennen. am
## unauffälligsten ist man wenn man einzeln geht unbewaffnet. panik: man rennt in einer bewaffneten gruppe“).
## ERKUNDUNG (Stand VOR dem Umbau, Zahlen aus dem Messlauf, 3 Beamte/1 Läufer, Takt 0,5 s):
##  1. Fußstreife (police_patrol): je Takt würfelt jeder freie Beamte POLICE_CHECK_CHANCE 0,08, dann nimmt er mit Wurf 0,2
##     einen Agenten (14 m, Sicht, Gehweg) – sonst den NÄCHSTEN Passanten (14 m). Agent: p 0,016/Takt = 32 s, Passant 0,08.
##  2. Streifenwagen (police_patrol._start_car_scans): kein Wurf – der nächste Passant in 12 m mit Sicht wird gescannt (Pause
##     3–8 s), ein Agent mit Wurf 0,2 je Takt. Drohne (police_drones._scan_candidate): 10 m waagerecht, Agent Wurf 0,2.
##  3. Der Scan entscheidet allein notoriety.police_scan (erkennbare Waffe, auch weggesteckt = GESUCHT, MD-9 nie). Nichts davon
##     fragte bisher nach Rennen, Bewaffnung oder Gruppen: gehend/rennend, mit/ohne Waffe gab dieselbe Rate (Messung).
##  4. Panik kennt nur combat._alarm (Schüsse), bystanders (GEZOGENE Waffe sichtbar, Gefechte) und Feuer/Gas: pedestrian.panic()
##     (Bewaffnete fliehen nie, außer forced). Rennende bewaffnete Gruppen mit weggesteckten Waffen schreckten niemanden.
## HIER: ein Abbild alle ~1/6 s (refresh, nur wache Figuren + Agenten), daraus Stufe und Faktor je Figur. Gerannt wird nach
## der ECHTEN Geschwindigkeit am Boden (get_real_velocity), nicht nach Feldern von Agent oder Befehl.
## STUFE:  0 = einzeln, gehend, unbewaffnet · 1 = bewaffnet (auch weggesteckt), gehend · 2 = rennend (bewaffnet oder nicht)
##         3 = rennend UND bewaffnet in einer Gruppe (>= 2 Bewaffnete rennen innerhalb GROUP_RADIUS).
## FAKTOR: Stufe 0 = 1, bewaffnet x1,5, rennend x3, bewaffnete rennende Gruppe zusätzlich x1,6 (Obergrenze 8). Der Beamte
##         würfelt seine Kontrolle mit POLICE_CHECK_CHANCE x Faktor, sieht Rennende bis zu 1,6fach (Gruppe 1,85fach) weiter,
##         aber nur VOR sich im Sichtkegel; Streifenwagen und Drohnen scannen rundum. Polizisten selbst zählen nie.
## SEIT 2026-10-11 (Sichtkegel, vision.gd): Der Kegel des Beamten gilt für JEDEN, nicht nur für Rennende jenseits der
##         gewohnten Reichweite – halber Winkel Config.VISION_CONE_DEG_ARMED, Blickrichtung aus den Augen (Kopf schwenkt mit),
##         rundum nur unter Config.VISION_CLOSE (1 m), Länge höchstens VISION_RANGE ab Augenhöhe (~15,9 m: Rennende also
##         nicht mehr bis 22/26 m) – genau der Kegel, den Taste I zeigt. Die Messwerte unten stammen von davor („hinten“
##         ist jetzt 0, „rennend 15–21 m weit“ nur noch bis ~16 m).
## GEMESSEN 2026-10-01 (Messlauf im Bild: je Takt eine Kontrolle auf den Läufer, 3 Beamte, p je Beamter und Takt):
##   Agent vorher überall 0,0156 (32 s bis zur Kontrolle) · nachher einzeln gehend unbewaffnet 0,016 (31 s) · gehend bewaffnet
##   0,024 (21 s) · rennend 0,050 (10 s) · rennend bewaffnet 0,071 (7 s) · bewaffnete Gruppe 0,118 (4 s) · rennend 15–21 m weit
##   0,047 (vorher nie) · rennend HINTER dem Beamten 0,015 (wie früher). Passant vorher überall 0,080 (6,2 s): 0,081 · 0,121 ·
##   0,233 · 0,363 · 0,562 · fern 0,240 · hinten 0,079. Wagen (Agent je Takt) 0,19 · 0,28 · 0,52 · 0,72 · 0,96, Drohne 0,20 ·
##   0,30 · 0,60 · 0,90 · 1,0. Abbild-Neuaufbau 0,55 ms bei 325 wachen Passanten (~0,06 ms je Bild, höchstens 6 x je Sekunde).
## „Bewaffnet“ = Ausrüstung, nicht gezogen: weapons.gd kind „waffe“ (Medikit, Persuadertron und Co. nicht); der MD-9 zählt nur
## gezogen (concealed). Der Faktor ändert nur WIE OFT geprüft wird – das Ergebnis bleibt notoriety.police_scan.

const Config = preload("res://scripts/config.gd")
const Vision = preload("res://scripts/characters/vision.gd")
const Weapons = preload("res://scripts/data/weapons.gd")
const WeaponStats = preload("res://scripts/combat/weapon_stats.gd")
## Multiplayer Stufe 0 (2026-11-17): Das Abbild umfasst die Agenten ALLER Trupps (Squads.all_agents; mit einem Trupp
## dieselben Agenten in derselben Reihenfolge wie squad.agents). squad bleibt als „System aktiv“-Wache.
const Squads = preload("res://scripts/net/squads.gd")

const REFRESH_FRAMES := 10   # Physikbilder zwischen zwei Neuaufbauten des Abbilds (60 Hz: 1/6 s)
const BAND := 3.0            # so viel Höhenunterschied trennt zwei Figuren (andere Etage, Dach): nicht „beieinander“

## Abbild: Figur -> Vector3(Stufe, Faktor, Faktor beim Gehen). Nur Figuren der Stufe >= 1 stehen darin.
static var _frame := -1000000
static var _info := {}
static var _notables: Array = []   # Stufe >= 1, ohne Polizei und ohne Gefolge des Spielers (die kontrolliert niemand)
static var _runners: Array = []    # bewaffnete Rennende, auch Gefolge und Agenten (zählen für Gruppen)
static var _members: Array = []    # davon: mit mindestens einem weiteren bewaffneten Rennenden in GROUP_RADIUS
## cos des halben Sichtkegels der Fußstreife (noticed): einmal vorab statt cos(deg_to_rad()) je Aufruf.
static var _cos_cone := cos(deg_to_rad(Config.VISION_CONE_DEG_ARMED))


## Statische Zustände verwerfen (Szenenwechsel, Beenden): Das Abbild hält Verweise auf Figuren.
static func release() -> void:
	_frame = -1000000
	_info.clear()
	_notables.clear()
	_runners.clear()
	_members.clear()


## Rennt die Figur gerade? ECHTE waagerechte Geschwindigkeit am Boden >= CONSPICUOUS_RUN_SPEED (4,2 m/s: Passanten gehen
## mit 2,2, in Panik ~5,7; Agenten gehen 3,0 und rennen 6,0). Nicht im Wagen, nicht in der Luft, nicht tot oder am Boden.
static func is_running(w) -> bool:
	if w == null or not is_instance_valid(w):
		return false
	if w.is_dead or w.is_down or w.displaced or w.in_vehicle != null:
		return false
	var v: Vector3 = w.get_real_velocity()
	var limit: float = Config.CONSPICUOUS_RUN_SPEED
	if v.x * v.x + v.z * v.z < limit * limit:
		return false
	return w.is_on_floor()


## Trägt die Figur eine WAFFE (weggesteckt zählt)? Agent und Passant: weapon_name, laut weapons.gd kind „waffe“ – Ausrüstung wie
## Medikit, Persuadertron, Clone Shield nicht. Der Molecular Dissolver (concealed) zählt nur gezogen. Ein getarnter Agent (Clone
## Shield) trägt unsichtbar – wie beim Polizei-Scan (bystanders.scan_betrays).
static func armed(w) -> bool:
	if w == null or not is_instance_valid(w):
		return false
	var id: String = w.weapon_name
	if id == "" or not Weapons.WEAPONS.has(id):
		return false
	if String(Weapons.WEAPONS[id].get("kind", "")) != "waffe":
		return false
	var disguise = w.get("disguise_time")   # nur Agenten haben das Feld
	if disguise != null and float(disguise) > 0.0:
		return false
	return not (WeaponStats.is_concealed(id) and not w.weapon_drawn)


## Wie viele ANDERE bewaffnete Rennende sind innerhalb GROUP_RADIUS (waagerecht) um w, auf derselben Etage? runners leer =
## die des Abbilds.
static func group_of(w, runners: Array = []) -> int:
	var pool: Array = runners if not runners.is_empty() else _runners
	var radius: float = Config.CONSPICUOUS_GROUP_RADIUS
	var p: Vector3 = w.global_position
	var n := 0
	for other in pool:
		if other == w or not is_instance_valid(other):
			continue
		var q: Vector3 = other.global_position
		var dx := q.x - p.x
		var dz := q.z - p.z
		if dx * dx + dz * dz <= radius * radius and absf(q.y - p.y) <= BAND:
			n += 1
	return n


## Stufe 0..3 (siehe Kopf), aus dem Abbild. fresh = jetzt frisch messen (Werkzeuge und Tests; Gruppen nur nach Abbild).
static func level(w, fresh := false) -> int:
	if fresh:
		var run := is_running(w)
		var gun := armed(w)
		if run and gun and group_of(w) > 0:
			return 3
		return 2 if run else (1 if gun else 0)
	var info = _info.get(w)
	return int(info.x) if info != null else 0


## Faktor, um den die Polizei diese Figur häufiger kontrolliert (1 = unauffällig), aus dem Abbild.
static func check_multiplier(w) -> float:
	var info = _info.get(w)
	return float(info.y) if info != null else 1.0


## Mit welchem Faktor schätzt ein Beobachter bei from die Figur w ein? 0 = er bemerkt sie gar nicht.
## base_radius = seine gewohnte Reichweite (Beamter 14 m, Wagen 12, Drohne 10): Innerhalb gilt jeder, ein Bewaffneter mit dem
## Faktor fürs Bewaffnete. RENNENDE sieht er weiter (Faktor Reichweite x1,6, bewaffnete Gruppe x1,85) und mit vollem Faktor.
## SICHTKEGEL (vision.gd, Nutzerwunsch 2026-10-11: „führe sichtkegel ein“): forward = Blickrichtung des Beamten (waagerecht,
## normiert; police_patrol._forward = Vision.eye_dir) – dann bemerkt er NUR, wer in seinem Kegel steht (halber Winkel
## Config.VISION_CONE_DEG_ARMED wie jeder Bewaffnete), und zwar jetzt auch innerhalb von base_radius: Ein Agent, der hinter
## dem Beamten vorbeigeht, wird nicht angehalten. Rundum nur ganz nah (Config.VISION_CLOSE, 1 m), und nie weiter als der
## gezeichnete Fächer (VISION_RANGE ab Augenhöhe) – auch Rennende nicht: Zeichnung und Regel lügen sich nicht an.
## forward = Vector3.ZERO heißt rundum (Streifenwagen, Drohne: Sensor auf dem Dach). flat = waagerechter Abstand (Drohne).
## HÖHE (Nutzer 2026-10-21: „je höher man ist desto weiter ist die sichtweite“): Mit Kegel wachsen Fächer und gewohnte
## Reichweite mit Vision.height_factor(from) – ein Beamter auf Brücke oder Dach bemerkt weiter; auf der Straße Faktor 1.
## Die Sensoren rundum (Wagen, Drohne) bleiben, wie sie sind (eigene Reichweiten der Aufrufer).
## CONSPICUOUS_CONE_DEG (75°) und CONSPICUOUS_CLOSE (3 m) in config.gd sind damit nicht mehr die Quelle.
static func noticed(w, from: Vector3, forward: Vector3, base_radius: float, flat := false) -> float:
	var info = _info.get(w)
	var lv := 0
	var factor := 1.0
	var walking := 1.0
	if info != null:
		lv = int(info.x)
		factor = info.y
		walking = info.z
	var p: Vector3 = w.global_position
	var dx := p.x - from.x
	var dz := p.z - from.z
	var d2 := dx * dx + dz * dz
	if not flat:
		var dy := p.y - from.y
		d2 += dy * dy
	if forward != Vector3.ZERO:
		# Fußstreife: GENAU der gezeichnete Kegel (vision_cones.gd, Vision.sees/in_cone) – sonst hielte die Polizei einen
		# Agenten an, den die Taste-I-Ansicht als ungesehen zeigt. Länge VISION_RANGE von den Augen (Füße + VISION_EYE) zu
		# den Füßen, auch für Rennende (deren x1,6 / x1,85 greift nur bis dorthin); Rücken-Bogen VISION_CLOSE waagerecht
		# (senkrecht darüber/darunter zählt damit als bemerkt – die Etage trennt ohnehin der Aufrufer, _band_gap).
		var h2 := dx * dx + dz * dz
		var ey := p.y - from.y - Config.VISION_EYE
		if h2 + ey * ey > Config.VISION_RANGE * Config.VISION_RANGE \
				and not Vision.in_reach(from, from + Vector3.UP * Config.VISION_EYE, p, Config.VISION_RANGE):
			return 0.0   # jenseits des Fächers (HÖHE: Vision.in_reach – der eigene Stand zählt nicht als Weg)
		if d2 >= base_radius * base_radius:
			var lift := Vision.lift_of(from)   # nur wer am Rand steht, kostet den Blick auf den Boden
			var high := Vision.factor_for_lift(lift)
			if high > 1.0:
				base_radius *= high
				var seen := Vision.seen_distance(lift, from, p) if not flat else sqrt(h2)
				d2 = seen * seen
		if h2 > Config.VISION_CLOSE * Config.VISION_CLOSE \
				and forward.x * dx + forward.z * dz < _cos_cone * sqrt(h2):
			return 0.0   # hinter ihm / außerhalb des Kegels: gar nicht bemerkt
	if lv >= 2:
		var scale: float = Config.CONSPICUOUS_REACH_GROUP if lv >= 3 else Config.CONSPICUOUS_REACH_RUN
		var reach := base_radius * scale
		if d2 <= reach * reach:
			return factor
	return walking if d2 < base_radius * base_radius else 0.0


## Alle Figuren der Stufe >= 1 (ohne Polizei, ohne gefolgte): wenige – darüber läuft die Aufmerksamkeit der Beamten.
static func notables() -> Array:
	return _notables


## Bewaffnete Rennende, die zu einer Gruppe gehören (>= 2 innerhalb GROUP_RADIUS) – Auslöser der Panik (bystanders.gd).
static func group_members() -> Array:
	return _members


## Das Abbild neu aufbauen, höchstens alle REFRESH_FRAMES Physikbilder (also einmal je Takt, egal wie viele fragen):
## nur wache Passanten und die lebenden Agenten, kein Raycast. Wer weder rennt noch bewaffnet ist, kostet zwei Prüfungen.
static func refresh(crowd, squad) -> void:
	var frame := Engine.get_physics_frames()
	if frame >= _frame and frame - _frame < REFRESH_FRAMES:
		return
	_frame = frame
	_info.clear()
	_notables.clear()
	_runners.clear()
	_members.clear()
	if crowd != null:
		for person in crowd.awake:
			_classify(person, false)
	if squad != null:
		for agent in Squads.all_agents():   # Multiplayer Stufe 0: die Agenten aller Trupps
			_classify(agent, true)
	for w in _runners:
		if group_of(w, _runners) > 0:
			_members.append(w)
			_info[w] = Vector3(3, _factor(true, true, true), Config.CONSPICUOUS_ARMED_FACTOR)


static func _classify(w, is_agent: bool) -> void:
	if not is_instance_valid(w) or w.is_dead:
		return
	var follower := false
	if is_agent:
		if not w.is_alive():
			return
	else:
		if w.role == Config.ROLE_POLICE:
			return   # rennende Polizisten zählen nicht
		follower = w.persuaded_by != null
	var run := is_running(w)
	var gun := armed(w)
	if not run and not gun:
		return
	_info[w] = Vector3(2 if run else 1, _factor(run, gun, false), Config.CONSPICUOUS_ARMED_FACTOR if gun else 1.0)
	if run and gun:
		_runners.append(w)
	if not follower:
		_notables.append(w)


static func _factor(run: bool, gun: bool, group: bool) -> float:
	var f := 1.0
	if gun:
		f *= Config.CONSPICUOUS_ARMED_FACTOR
	if run:
		f *= Config.CONSPICUOUS_RUN_FACTOR
	if run and gun and group:
		f *= Config.CONSPICUOUS_GROUP_FACTOR
	return minf(f, Config.CONSPICUOUS_FACTOR_MAX)
