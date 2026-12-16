extends "res://scripts/characters/walker.gd"
## pedestrian.gd – Passant: läuft zu zufälligen Zielen auf dem NavMesh
## und sucht sich ein neues, wenn er angekommen ist oder feststeckt.
## Wird er von einem Auto erfasst, stirbt er und bleibt liegen.
## Im Kampf: hat Lebenspunkte, flieht bei Schüssen in der Nähe (Panik) und kann von einem
## Agenten mit dem Persuadertron bekehrt werden – dann folgt er diesem Agenten.
## Bewaffnete fliehen nicht vor Schüssen; ob sie kämpfen, entscheidet npc_combat.gd (in_combat).
##
## BEKEHRUNG (seit 2026-09-25): Der Agent geht bis auf Armlänge heran, combat.persuade_now setzt ERST convert_time
## und ruft DANN persuade(agent). Solange convert_time läuft, steht die Figur still, reißt die Arme hoch und dreht
## sich zum Agenten, während sie von innen heraus aufglüht (conversion_fx.gd). Danach führt sie followers.gd:
## Platz in der Aufstellung hinter seinem Agenten, Waffen vom Boden aufheben, Tempo. Gekämpft wird in npc_combat.gd.
## persuaded_by bleibt DER eine Merker "gehört dem Spieler" (über 20 Stellen fragen ihn ab) und zeigt IMMER auf
## einen LEBENDEN Agenten – die Aufmerksamkeit (notoriety._responsible) rechnet ihm alles an, was der Gefolgsmann
## tut. Fällt dieser Agent, übernimmt der nächste lebende Agent desselben Trupps (_reassign); erst wenn keiner mehr
## lebt, ist die Figur wieder frei.

signal died
## Die Figur rennt gerade in Panik los (main.gd hängt den Schrei daran)
signal panicked

const STUCK_TIMEOUT := 1.5  # Sekunden ohne Fortschritt, bis ein neues Ziel gewählt wird
const PANIC_SPEED := 2.6    # rennt in Panik so viel schneller
const PANIC_SPREAD := Vector2(0.75, 1.3)  # Panikdauer je Schreck: so viel kürzer bzw. länger als bestellt (siehe panic)
const FOLLOW_SPEED := 2.4   # Überzeugte halten mit ihrem Agenten Schritt (followers.gd setzt es jeden Takt neu)
const HURT_COOLDOWN_MS := 700
const IDLE_CHANCE := 0.35                 # so oft bleibt ein Passant am Ziel eine Weile stehen
const IDLE_TIME := Vector2(2.5, 8.0)
const HOME_IDLE_TIME := Vector2(9.0, 30.0)  # mit Stammplatz: steht meist und schlendert nur ab und zu ein paar Schritte
## Gruppe aller lebenden Gefolgsleute. followers.gd trägt sie ein; Aufzug und Anzeige fragen sie ab. Wer freigegeben
## wird oder stirbt, trägt sich hier SOFORT selbst aus – der Manager merkt es erst im nächsten Bild, und in dieser
## Lücke nähme sonst ein Aufzug einen Befreiten mit.
const FOLLOWER_GROUP := "followers"
const WeaponModel = preload("res://scripts/characters/weapon_model.gd")
const ConversionFx = preload("res://scripts/effects/conversion_fx.gd")
## Multiplayer Stufe 0 (2026-11-17): Register aller Trupps – das Gefolge sucht seinen neuen Anführer im Trupp SEINES Agenten
## (Squads.squad_of; ohne Register wie bisher der Elternknoten des Agenten).
const Squads = preload("res://scripts/net/squads.gd")

var _stuck_time := 0.0
var _wait_time := 0.0  # > 0: steht am Ziel und schaut sich um
## Config.ROLE_* (vom CrowdSpawner gesetzt). Mit der Rolle steht auch fest, ob die Figur Möbel wegtritt,
## die sie festhalten – die Zivilbevölkerung tut das nicht (walker.kicks_furniture).
var role := "":
	set(value):
		role = value
		kicks_furniture = not (value in Config.CIVIL_ROLES)
## Getragene Waffe (Schlüssel aus weapons.gd) – leer bei normalen Bürgern
var weapon_name := ""
## 3D-Modell der Waffe (null bei Unbewaffneten) und ob sie gezogen ist (set_weapon_drawn)
var weapon_node: Node3D
var weapon_drawn := false
## Kämpft gerade (npc_combat.gd): läuft nicht umher, folgt nicht, flieht nicht
var in_combat := false
## Ruht (activity_manager.gd: weit weg von Kamera und Agenten): keine Physik, kein Ausweichen
var asleep := false
## Stammplatz (Hostessen vor ihrem Haus): bleibt im Umkreis home_radius, steht die meiste Zeit mit Blick zur Straße
## (home_facing) und rennt nur bei Gefahr weg – danach kommt sie zurück. Vector3.INF = kein Stammplatz.
var home := Vector3.INF
var home_radius := 3.5
var home_facing := Vector3.ZERO
var wake_until_ms := 0  # bis dahin wach bleiben (nach Treffern, Alarm, Kontrollen)
var max_health := 40.0
var health := 40.0
## > 0: rennt in Panik weg (Sekunden)
var panic_time := 0.0
## Agent, dem dieser Passant nach dem Persuadertron folgt (null = frei). Immer ein lebender Agent (siehe Kopf).
var persuaded_by: Node3D = null
## > 0: wird gerade bekehrt (Restsekunden, conversion_fx.HOLD_TIME). Steht still, Arme hoch, Blick zum Agenten –
## kein Folgen, kein Umherlaufen, kein Kampf (npc_combat fragt das ab). Zählt in _physics_process herunter.
var convert_time := 0.0
## followers.gd führt diese Figur (Aufstellung, Tempo, Waffen). Ohne Manager bleibt das alte, einfache Folgen hinter
## dem eigenen Agenten übrig (_follow) – Testszenen und der Augenblick zwischen persuade() und der Übernahme.
var follow_managed := false
## Dem Körper ist die Energie entzogen (Altlast des früheren Chromotap-Saugers; seit 2026-10-19 setzt nur noch der MD-9 es für den
## Staub – der Chromotap ist jetzt eine Zeitblase, time_bubbles.gd). target_info zeigt es als „exhausted“.
var drained := false
var _follow_timer := 0.0
var _panic_from := Vector3.ZERO
var _last_hurt_ms := 0
## Navigationsebenen VOR der ersten Bekehrung, -1 = nie bekehrt. Ein Bewohner eines Hauses läuft auf
## GEHWEG|INNENRAUM – das alte persuade(null) setzte jeden auf GEHWEG zurück, und ein freigegebener Bewohner
## kam nie wieder in sein Haus. Gemerkt wird nur beim ERSTEN Mal, sonst hielte eine zweite Bekehrung die
## Gefolgsmann-Ebenen für die ursprünglichen.
var _home_layers := -1
## Trupp (squad.gd) des Agenten, der bekehrt hat – für die Nachfolge, auch wenn der Agent selbst nicht mehr taugt.
var _squad_node = null
## hold_still stammt von der Bekehrung (und wird an ihrem Ende wieder freigegeben – nur dann)
var _convert_hold := false
## RUHIGE FIGUREN (Nutzer 2026-10-12: „Wissenschaftler stehen nur rum oder laufen die ganze Zeit gegen Wände“ – das
## Laborpersonal der Cyber Labs, floor_life.gd setzt beide Haken). Leer = gewöhnlicher Passant, alles wie bisher.
##   panic_filter (person, from) -> bool: Gilt ein Schreck OHNE forced? false = nein. Im Cyber Lab ist bewaffnete Kundschaft
##     der Alltag: Eine gezogene Waffe oder eine rennende bewaffnete Gruppe (bystanders) erschreckt dort niemanden, nur GEWALT in
##     der Nähe (Schüsse, Treffer, Tote, Explosionen). combat meldet einen Schuss erst NACH dem Fluchtradius (_alarm vor
##     shots_fired) – darum fragt ein abgelehnter Schreck im nächsten Physikschritt EINMAL nach (_calm_pending). Geschrien
##     (panicked) wird erst, wenn er gilt.
##   flee_goal (person, from) -> Vector3: Fluchtziel über die NAVIGATION statt geradeaus (_flee) – drinnen hieße geradeaus:
##     gegen die Wand. Die Etagenkarte führt zur Tür und hinaus (building_interiors._ground_map). INF = doch geradeaus.
var panic_filter: Callable
var flee_goal: Callable
var _calm_pending := Vector3.INF
var _calm_duration := 0.0

## STADTLEBEN (Plan „Lebendige Stadt“, AP1, 2026-10-20 – Nutzer: „bürger nicht statisch die ganze zeit rumstehen … das muss
## lebendig sein die stadt“). Haken für city_life.gd; ohne sie ist alles wie vorher.
##   errand_hook (person) -> bool: Besorgung statt Zufallsbummel. _pick_new_target fragt ihn NACH der Wegsuch-Marke
##     (walker.path_token); true = der Haken hat ein Ziel gesetzt (move_to) oder ein Verweilen (hold_for). Sagt er true und tut
##     keins von beiden, steht die Figur kurz (TOKEN_WAIT) und fragt dann neu – sonst fräße sie jedes Bild eine Marke.
##   idle_chance: so oft bleibt sie am Ziel eine Weile stehen (Vorgabe IDLE_CHANCE; das Stadtleben senkt sie für seine Leute).
##   life_hold: das Stadtleben führt (Tür, Kiosk, Gruppe, Skriptbahn): der Bummel-Zweig ruht GANZ – keine Abfrage beim
##     NavigationAgent (walker.follow_script_path setzt ein Halt-Ziel; jede Frage nach is_navigation_finished hieße dann eine
##     Wegsuche). hold_for läuft trotzdem ab.
##   hold_for(s): s Sekunden bewusst stehen (Schaufenster, Bank, Zwischenhalt), danach wie nach jeder Ankunft _pick_new_target.
##     Dabei wird der NavigationAgent NIE gefragt (_stand): Ohne Ruhemodus parkt die Figur (walker.park, kein Weg, kein Ziel).
## LIFE_AWAY_META „life_away“: versteckt, „drinnen“ (city_life.stash) – wake() und set_asleep(false) tun dann nichts.
const LIFE_AWAY_META := "life_away"
const TOKEN_WAIT := Vector2(0.5, 1.5)   # keine Wegsuch-Marke frei: so lange umschauen, dann neu fragen
var errand_hook: Callable
var idle_chance := IDLE_CHANCE
var life_hold := false
var _stand := false          # steht bewusst (hold_for oder Warten auf eine Marke): _wait_time läuft ohne Navigationsabfrage
var _order_serial := 0       # zählt Laufbefehle und Verweilen (prüft, ob der errand_hook wirklich etwas vorgab)


func _physics_process(delta: float) -> void:
	if is_down:
		super(delta)  # betäubt (stun): walker animiert die Betäubungs-Hocke; sonst kehrt er sofort zurück
		return
	# Anführer gefallen: sofort an den nächsten lebenden Agenten weitergeben – auch mitten im Gefecht, denn
	# npc_combat misst die Leine des Gefolgsmanns an persuaded_by (sonst hinge er an einer Leiche).
	if persuaded_by != null and (not is_instance_valid(persuaded_by) or persuaded_by.is_dead):
		_reassign()
	if _calm_pending.is_finite():
		# Nachfrage eines abgelehnten Schrecks (siehe panic_filter): War es doch Gewalt, gilt er jetzt
		var from := _calm_pending
		_calm_pending = Vector3.INF
		if panic_filter.is_valid() and bool(panic_filter.call(self, from)):
			panic(from, _calm_duration)
	if psycho_time > 0.0 and convert_time <= 0.0:
		super(delta)  # Psycho: der Walker steuert (Irrlauf) – kein Folgen, kein Umherlaufen, keine Panik-Flucht
		return
	# KI-LOD (walker.LOD_STRIDE): außerhalb des Bilds nur jeden n-ten Schritt entscheiden, mit der aufgelaufenen Zeit (lod_dt)
	var lod_skip := _lod_step(delta)
	var lod_dt := delta if lod_skip else _lod_take()
	if convert_time > 0.0:
		_convert_step(delta)
	elif persuaded_by != null and not in_combat:
		_follow(delta)
	elif panic_time > 0.0:
		panic_time -= delta
		if panic_time <= 0.0:
			speed_factor = 1.0
			if run_dir != Vector3.ZERO or home != Vector3.INF:
				# Gefahr vorbei: zurück zum Stammplatz bzw. ein neues Ziel hier in der Nähe – sonst liefe er seinen
				# alten Weg von vor der Flucht weiter, womöglich mitten zurück ins Geschehen
				run_dir = Vector3.ZERO
				_wait_time = 0.0
				if not controlled and not in_combat:
					_pick_new_target()
	if run_dir != Vector3.ZERO:
		# Rennt geradeaus weg (siehe _flee). Setzt jemand panic_time von außen auf 0 (Polizeieinsatz), endet es hier.
		if panic_time <= 0.0:
			run_dir = Vector3.ZERO
	elif navigation != null and navigation.is_ready() and not controlled and not in_combat and persuaded_by == null and not is_hopping():
		# Granatensprung ohne Gefecht (npc_tactics): kein Umherlaufen und kein is_navigation_finished (Wegsuche außer Budget)
		if lod_skip:
			pass   # KI-LOD: diesmal nicht entscheiden; die Zeit sammelt walker._lod_dt
		elif _stand:
			# Bewusst stehen (hold_for, Warten auf eine Wegsuch-Marke): NIE den NavigationAgent fragen, nur die Zeit läuft
			_wait_time -= lod_dt
			if _wait_time <= 0.0:
				_pick_new_target()
		elif life_hold:
			pass   # das Stadtleben führt (siehe life_hold): kein Umherlaufen, keine Abfrage
		elif nav_agent.is_navigation_finished():
			if _wait_time > 0.0:
				_wait_time -= lod_dt
				if _wait_time <= 0.0:
					_pick_new_target()
			elif panic_time <= 0.0 and home != Vector3.INF:
				if global_position.distance_to(home) > home_radius + 2.0:
					_pick_new_target()  # noch nicht zu Hause (z. B. nach einer Flucht)
				else:
					_wait_time = randf_range(HOME_IDLE_TIME.x, HOME_IDLE_TIME.y)
					_face_street()
			elif panic_time <= 0.0 and Terrain.above_ground(global_position) > Config.SIDEWALK_HEIGHT * 0.5 \
					and randf() < idle_chance:
				# nur auf dem Gehweg, nicht auf dem Zebrastreifen – gemessen über der Fahrbahn an dieser Stelle
				# (Terrain.above_ground: ohne Gelände einfach y, am Hang läge sonst jede Stelle bergab "unter" dem Gehweg)
				_wait_time = randf_range(IDLE_TIME.x, IDLE_TIME.y)
			else:
				_pick_new_target()
		elif velocity.length_squared() < 0.1:
			_stuck_time += lod_dt
			if _stuck_time > STUCK_TIMEOUT:
				_pick_new_target()
		else:
			_stuck_time = 0.0
	super(delta)


## KI-LOD (walker._lod_ok): nur wer ganz gewöhnlich unterwegs ist – nicht im Kampf, nicht folgend, nicht in Panik oder Flucht, nicht
## bei der Bekehrung, nicht im Kampfschritt, nicht zielend, nicht schleifend, nicht im Wagen, nicht gerade gestoßen.
func _lod_ok() -> bool:
	return not in_combat and persuaded_by == null and panic_time <= 0.0 and run_dir == Vector3.ZERO and convert_time <= 0.0 \
			and not is_hopping() and not facing_override and not hauling and in_vehicle == null \
			and _shove.length_squared() <= 0.0001 and _drag.length_squared() <= 0.0001


## Ruhen lassen oder aufwecken. Ruhend läuft weder die Physik noch das Ausweichen (das der Navigationsserver
## sonst auch bei abgeschalteten Knoten weiter anstößt). Zustand und Ziele bleiben erhalten.
## Einschlafend geht die Figur EINMAL in den neutralen Stand (walker.settle_pose) – sonst fröre sie mitten im Schritt ein.
## Versteckte (LIFE_AWAY_META, city_life) weckt nur das Stadtleben selbst. Wer vom Stadtleben geführt wird (life_hold) oder
## bewusst steht (_stand), bekommt beim Aufwachen kein neues Ziel – sein Halter bzw. die Wartezeit entscheidet.
func set_asleep(value: bool) -> void:
	if asleep == value:
		return
	if not value and has_meta(LIFE_AWAY_META):
		return
	asleep = value
	if value:
		velocity = Vector3.ZERO
		nav_agent.velocity = Vector3.ZERO
		nav_agent.avoidance_enabled = false
		process_mode = Node.PROCESS_MODE_DISABLED
		settle_pose()   # nach asleep = true: _idle_turn_amp liefert dann 0, der lange Schritt dreht die Figur nicht
		return
	process_mode = Node.PROCESS_MODE_INHERIT
	if not is_down:
		nav_agent.avoidance_enabled = true
	_stuck_time = 0.0
	if not is_dead and not controlled and persuaded_by == null and not life_hold and not _stand \
			and nav_agent.is_navigation_finished():
		_pick_new_target()


## Für seconds wach bleiben (und sofort aufwachen, falls ruhend). Versteckte (LIFE_AWAY_META) bleiben, wo sie sind.
func wake(seconds: float) -> void:
	if has_meta(LIFE_AWAY_META):
		return
	wake_until_ms = maxi(wake_until_ms, Time.get_ticks_msec() + int(seconds * 1000.0))
	if asleep:
		set_asleep(false)


## Anteil der Lebenspunkte (walker.aim_spread, walker._refresh_injury)
func health_fraction() -> float:
	return health / maxf(max_health, 1.0)


func take_hit(push_direction: Vector3, _damage: float) -> void:
	if is_dead:
		return
	wake(6.0)
	is_dead = true
	health = 0.0
	# Gefolgsmann oder mitten in der Bekehrung gefallen: Leuchten und Merker weg, sonst glüht die Leiche (samt
	# Ragdoll und abgetrennten Teilen) weiter blau. clear() ist bei jeder anderen Figur ein harmloser Leerlauf.
	ConversionFx.clear(self)
	convert_time = 0.0
	if _convert_hold:
		_convert_hold = false
		hold_still = false
	hands_up = false
	follow_managed = false
	if is_in_group(FOLLOWER_GROUP):
		remove_from_group(FOLLOWER_GROUP)
	persuaded_by = null
	knock_down(push_direction, 0.0)
	died.emit()


## Waffentreffer: Lebenspunkte abziehen; bei 0 tot. knock = umwerfen, sonst nur zusammenzucken.
func apply_damage(amount: float, push_direction: Vector3, knock := false) -> void:
	if is_dead:
		return
	wake(6.0)
	health -= amount
	if health <= 0.0:
		take_hit(push_direction, amount)
		return
	_refresh_injury()   # stark verletzt = nur noch gehen, auch auf der Flucht (walker._walk_only)
	if knock:
		knock_down(push_direction, 1.5)
	else:
		stagger(push_direction, amount)  # Rückstoß je Treffer, ohne umzufallen (walker.gd)
		if amount >= 3.0 and Time.get_ticks_msec() - _last_hurt_ms > HURT_COOLDOWN_MS:
			_last_hurt_ms = Time.get_ticks_msec()
			hurt.emit()
	panic(global_position - push_direction * 5.0)


## In Panik vor einer Gefahr bei from wegrennen. Bewaffnete lassen sich von Schüssen und Treffern nicht
## vertreiben – nur forced (Psychogas, Feuer, Disrupter) wirkt bei allen.
func panic(from: Vector3, duration := 6.0, forced := false) -> void:
	if is_dead or persuaded_by != null or displaced:
		return
	if weapon_name != "" and not forced:
		return
	# RUHIGE FIGUR (siehe panic_filter): keine Gewalt in der Nähe – kein Schreck, aber im nächsten Physikschritt nachfragen
	if not forced and panic_filter.is_valid() and not bool(panic_filter.call(self, from)):
		_calm_pending = from
		_calm_duration = duration
		return
	var was_calm := panic_time <= 0.0
	wake(duration * PANIC_SPREAD.y + 2.0)
	# GESTREUT: Ein Schuss erschreckt alle im Umkreis im selben Bild. Mit fester Dauer beruhigten sie sich auch alle
	# im selben Physik-Schritt und suchten sich gleichzeitig ein neues Ziel – je Figur eine Wegsuche von gemessen
	# ~0,7 ms, zusammen Spitzen von 5–11 ms. Jeder beruhigt sich etwas anders schnell.
	panic_time = maxf(panic_time, duration * randf_range(PANIC_SPREAD.x, PANIC_SPREAD.y))
	_wait_time = 0.0
	speed_factor = PANIC_SPEED
	_panic_from = from
	_flee(forced)
	if was_calm:
		panicked.emit()


## Wird zum Gefolgsmann von agent (Persuadertron). null gibt ihn wieder frei – der EINE Ausgang für jede Freigabe
## (Disrupter, letzter Agent gefallen), damit Leuchten, Gruppe und Navigationsebenen immer mit aufgeräumt werden.
##
## Beim Bekehren wird die Figur aus allem gelöst, was sie vorher geführt hat: controlled (Kontrolle, Etagen-
## bewohner, Fraktionstrupp), hold_still (Posten, Kontrolle), Hände hoch, Stammplatz (Hostessen), Blickzwang,
## Flucht. Ohne das stand ein bekehrter Bewohner mit controlled = true da oder eine Hostess lief zu ihrem Haus
## zurück, statt seinem Agenten zu folgen. Läuft gerade die Bekehrung (convert_time > 0), bleiben Stillstand und
## erhobene Arme bis zu ihrem Ende (_convert_step).
func persuade(agent: Node3D) -> void:
	wake(3.0)
	persuaded_by = agent
	panic_time = 0.0
	run_dir = Vector3.ZERO
	_wait_time = 0.0
	_stuck_time = 0.0
	if agent != null:
		if _home_layers < 0:
			_home_layers = nav_agent.navigation_layers
		var own_squad = Squads.squad_of(agent)   # Multiplayer Stufe 0: Trupp dieses Agenten (registriert = sein Elternknoten)
		_squad_node = own_squad if own_squad != null else agent.get_parent()
		controlled = false
		home = Vector3.INF
		facing_override = false
		hold_still = false
		hands_up = false
		_convert_hold = false
		if convert_time > 0.0:
			_convert_hold = true
			hold_still = true
			hands_up = true
			facing_override = true
			face_point = agent.global_position
			# Den alten Weg (Spaziergang, Kontrolle, Heimweg) verwerfen: Er läge nach HOLD_TIME noch im NavigationAgent,
			# und stünde der Gefolgsmann dann schon nah genug an seinem Platz, gäbe followers.gd ihm keinen neuen
			# Befehl – er liefe davon. Eine Wegsuche je Bekehrung, nicht je Takt.
			move_to(global_position)
		speed_factor = FOLLOW_SPEED
		# Gefolgsleute dürfen, wohin ihr Agent geht: Gehweg, quer über die Fahrbahn, in die Häuser
		# (NAV_LAYERS_FREE wie die Agenten, seit 2026-11-15 ohne WALKWAY – dieselben Ebenen prüft followers.gd jeden Takt)
		nav_agent.navigation_layers = Config.NAV_LAYERS_FREE
		return
	# FREIGABE
	ConversionFx.clear(self)
	if convert_time > 0.0 or _convert_hold:
		_end_conversion()
	follow_managed = false
	if is_in_group(FOLLOWER_GROUP):
		remove_from_group(FOLLOWER_GROUP)
	_squad_node = null
	speed_factor = 1.0
	nav_agent.navigation_layers = _home_layers if _home_layers >= 0 else Config.NAV_LAYER_WALKWAY
	if not is_dead:
		_pick_new_target()


## Waffe ziehen (in die Hand, Arme im Anschlag) oder wegstecken. is_instance_valid: spill() gibt das Modell eines
## Toten frei, ohne weapon_node zu leeren – mount() auf einem freigegebenen Knoten bräche ab.
func set_weapon_drawn(drawn: bool) -> void:
	if weapon_node == null or not is_instance_valid(weapon_node) or drawn == weapon_drawn:
		return
	weapon_drawn = drawn
	WeaponModel.mount(self, weapon_node, weapon_name, drawn, body_height / 1.8)


## Andere Waffe in die Hand (weapon_drops.take_for_follower: Gefolgsmann hebt auf). Das alte Modell verschwindet,
## das neue sitzt dort, wo die Waffe gerade ist – gezogen in der Hand, sonst am Körper (WeaponModel.mount entscheidet
## nach weapon_drawn und hängt das Modell selbst an die richtige Stelle). weapon_id "" oder model null = entwaffnen.
## Die Kampfwerte liest npc_combat.rearm() neu; das ruft der Aufrufer, weil nur er npc_combat kennt.
## Passanten haben keinen Setter auf weapon_name wie der Agent (agent.gd baut dort sein Modell neu) – deshalb
## geht jeder Waffenwechsel eines Passanten über diese eine Stelle.
func equip(weapon_id: String, model: Node3D) -> void:
	if weapon_node != null and is_instance_valid(weapon_node) and weapon_node != model:
		weapon_node.queue_free()
	weapon_node = null
	if weapon_id == "" or model == null:
		if model != null and is_instance_valid(model):
			model.queue_free()
		weapon_name = ""
		weapon_drawn = false
		# Arme wieder frei (dieselben Werte wie WeaponModel.mount beim Wegstecken)
		right_arm_pose = 0.0
		right_elbow_pose = 0.2
		right_arm_swing = 1.0
		left_arm_pose = 0.0
		left_elbow_pose = 0.2
		left_arm_inward = 0.0
		right_arm_inward = 0.0
		return
	weapon_name = weapon_id
	weapon_node = model
	WeaponModel.mount(self, model, weapon_id, weapon_drawn, body_height / 1.8)


## Wo Schüsse starten (siehe weapon_stats.gd, muzzle in Modell-Einheiten). Ein freigegebenes Modell (siehe
## set_weapon_drawn) zählt wie keines: Dann startet der Schuss vor der Brust.
func muzzle_position(muzzle: float) -> Vector3:
	var node: Node3D = weapon_node if weapon_node != null and is_instance_valid(weapon_node) else null
	return WeaponModel.muzzle_position(self, node, weapon_drawn, muzzle)


## BEKEHRUNG LÄUFT: stillstehen, Arme hoch, zum Agenten drehen. Alles jeden Schritt neu gesetzt (drei Zuweisungen),
## damit kein anderes System die Pose mittendrin abräumt. Das Leuchten selbst macht conversion_fx.gd.
func _convert_step(delta: float) -> void:
	convert_time -= delta
	if convert_time <= 0.0:
		_end_conversion()
		return
	hands_up = true
	# hold_still JEDEN Schritt, nicht nur beim ersten: police_patrol._end_check gibt bei einem Bekehrten hold_still
	# frei (die Kontrolle soll nichts von sich zurücklassen) – ohne das liefe die Figur mitten in der Verwandlung
	# ihren alten Weg weiter, mit erhobenen Armen.
	_convert_hold = true
	hold_still = true
	if persuaded_by != null and is_instance_valid(persuaded_by):
		facing_override = true
		face_point = persuaded_by.global_position


## Bekehrung vorbei (oder abgebrochen): Arme runter, Stillstand und Blick frei – ab jetzt führt followers.gd.
func _end_conversion() -> void:
	convert_time = 0.0
	hands_up = false
	if _convert_hold:
		_convert_hold = false
		hold_still = false
	if not in_combat:
		facing_override = false


## Der Agent, dem er folgt, ist gefallen: an den nächsten lebenden Agenten desselben Trupps weitergeben. Ein
## schlichter Feldwechsel, kein neues persuade() – Aufstellung, Waffe und Ebenen bleiben, wie sie sind; nur die
## Aufmerksamkeit (notoriety._responsible) rechnet ab jetzt dem neuen Agenten an, was er tut. Erst wenn keiner
## mehr lebt, ist die Figur wieder frei. Agenten werden nie freigegeben (Tote bleiben liegen), der Trupp kommt
## trotzdem über _squad_node, falls der alte Agent doch einmal ungültig sein sollte.
## ZU FUSS VOR IM WAGEN: Seit jeder nur noch SEINEM Agenten folgt (followers.gd), entscheidet diese Wahl, wohin das
## Gefolge geht – und ein Agent im Wagen (oder auf dem Weg zur Wagentür) macht seinen Anker ungültig: Das Gefolge
## bliebe stehen, steckte die Waffen weg und wartete, bis der Spieler ihn aussteigen lässt, während zwei Kameraden
## zu Fuß 15 m weiter kämpfen. Der Wagen steht dabei oft näher (seine Position ist die, an der er einstieg). Nur wenn
## keiner mehr zu Fuß ist, geht das Gefolge an den nächsten im Wagen – und wartet dann eben dort.
func _reassign() -> void:
	var squad = _squad_node   # untypisiert: ein freigegebener Knoten ließe sich keiner Node-Variable zuweisen
	if (squad == null or not is_instance_valid(squad)) and is_instance_valid(persuaded_by):
		squad = Squads.squad_of(persuaded_by)   # Multiplayer Stufe 0: Trupp seines Agenten, sonst wie bisher der Elternknoten
		if squad == null:
			squad = persuaded_by.get_parent()
	var best: Node3D = null
	var best_distance := INF
	var walking: Node3D = null
	var walking_distance := INF
	if squad != null and is_instance_valid(squad) and "agents" in squad:
		for agent in squad.agents:
			if agent == null or not is_instance_valid(agent) or agent.is_dead:
				continue
			var d: float = global_position.distance_squared_to(agent.global_position)
			if d < best_distance:
				best_distance = d
				best = agent
			if agent.in_vehicle == null and agent.boarding == null and d < walking_distance:
				walking_distance = d
				walking = agent
	if walking != null:
		best = walking
	if best != null:
		persuaded_by = best
	else:
		persuade(null)


## Folgen OHNE followers.gd (Testszenen ohne Manager): alle 0,5 s auf 2,2 m an den eigenen Agenten heran. Im Spiel
## führt der Manager (follow_managed) – Aufstellung hinter seinem Agenten, Tempo, Waffen aufheben.
func _follow(delta: float) -> void:
	if follow_managed or persuaded_by == null:
		return
	_follow_timer -= delta
	if _follow_timer <= 0.0:
		_follow_timer = 0.5
		speed_factor = FOLLOW_SPEED  # npc_combat._disengage und police_response setzen es sonst zurück
		var offset := (global_position - persuaded_by.global_position)
		offset.y = 0.0
		if offset.length() > 3.0:
			move_to(persuaded_by.global_position + offset.normalized() * 2.2)
		else:
			move_to(global_position)


## PANIK = GERADEAUS WEGRENNEN, OHNE NAVIGATION (Wunsch des Spielers: „einfach nur weg vom Geschehen“).
## Vorher suchte jede Flucht erst den nächsten Netzpunkt (map_get_closest_point auf der Stadtkarte, gemessen 0,7–1 ms)
## und dann einen Weg dorthin (noch einmal ~0,7 ms) – bei JEDEM Schuss für jeden Passanten im Umkreis, und für
## Brennende und am Ziel Angekommene sogar in jedem Physik-Schritt. Bei Kampfbeginn waren das 3–5 Fluchten je
## Bild; die Bildzeit stieg auf 70–90 ms und riss die Physik in die Nachhol-Spirale (4–5 Schritte je Bild).
## Jetzt setzt die Flucht nur eine Richtung (walker.flee_toward -> run_dir). Wer schon rennt, behält sie, solange die
## Gefahr hinter ihm liegt; Schreck ohne Richtung (Brand, Treffer ohne Stoß) ändert nichts. forced (Feuer, Gas,
## Disrupter) gibt immer eine neue Richtung – so schlagen Brennende ihre Haken (combat._burn_flee).
## GEGEN ETWAS GELAUFEN (Nutzer 2026-10-21: „sobald npcs fliehen und gegen etwas laufen, ändern sie einfach ihre richtung“):
## Das Abprallen macht der Walker (walker._run_steer/_run_bounce) – weiter ohne Navigation. Ein neuer Schreck kurz nach einem
## Abpraller schickt ihn nicht in dieselbe Wand zurück (flee_toward).
func _flee(forced := false) -> void:
	# RUHIGE FIGUR mit Fluchtziel (siehe flee_goal): über die Navigation. Jeder Schuss schreckt neu (_alarm alle 0,5 s) – ein
	# neuer Weg nur, wenn sich das Ziel merklich verschiebt oder der alte zu Ende ist (jede Wegsuche kostet).
	if flee_goal.is_valid():
		var goal: Variant = flee_goal.call(self, _panic_from)
		if goal is Vector3 and (goal as Vector3).is_finite():
			var aim: Vector3 = goal
			var now := nav_agent.target_position
			if run_dir != Vector3.ZERO or nav_agent.is_navigation_finished() \
					or Vector2(now.x - aim.x, now.z - aim.z).length() > 2.0:
				move_to(aim)
			return
	var away := global_position - _panic_from
	away.y = 0.0
	if away.length_squared() < 0.01:
		if run_dir != Vector3.ZERO:
			return
		var turn := _run_rand() * TAU   # Schreck genau hier: irgendeine Richtung (eigener Würfel je Person)
		away = Vector3(cos(turn), 0.0, sin(turn))
	flee_toward(away, _panic_from, forced)   # normiert, behält eine passende Richtung, meidet eben getroffene Wände


## Am Stammplatz zur Straße drehen (weich, per Tween – die Idle-Animation läuft dabei weiter).
func _face_street() -> void:
	if home_facing == Vector3.ZERO:
		return
	var yaw := atan2(-home_facing.x, -home_facing.z) + randf_range(-0.5, 0.5)
	var tween := create_tween()
	tween.tween_property(self, "rotation:y", rotation.y + wrapf(yaw - rotation.y, -PI, PI), 0.6).set_trans(Tween.TRANS_SINE)


## Stehende Passanten schwenken hin und her (walker._idle_turn) – nicht im Gefecht, in Panik, bei der Bekehrung und wenn sie
## schlafen. Hostessen halten ihr Gesicht zur Straße und schwenken nur leicht.
func _idle_turn_amp() -> float:
	var amp := super()
	if amp <= 0.0 or in_combat or panic_time > 0.0 or convert_time > 0.0 or asleep:
		return 0.0
	return minf(amp, 0.45) if home != Vector3.INF else amp


## Psycho vorbei: wer frei ist, sucht sich ein neues Ziel; Gefolgsleute, Kontrollierte und Kämpfer übernehmen
## ihre Systeme wieder (walker: HALT).
func _psycho_over() -> void:
	super()
	if persuaded_by == null and not controlled and not in_combat and panic_time <= 0.0:
		_pick_new_target()


## Neues Ziel. Panik zuerst (geradeaus weg, ohne Navigation – nie an der Marke). Sonst ERST die Wegsuch-Marke
## (walker.path_token; gibt es keine, kurz umschauen: TOKEN_WAIT, geparkt, ohne Abfrage), dann der Stammplatz der Hostess, dann
## die Besorgung des Stadtlebens (errand_hook), zuletzt der alte Zufallsbummel.
func _pick_new_target() -> void:
	_stuck_time = 0.0
	_wait_time = 0.0
	_stand = false
	if panic_time > 0.0:
		_flee()
		return
	if not path_token():
		_stand_for(randf_range(TOKEN_WAIT.x, TOKEN_WAIT.y))
		return
	if home != Vector3.INF:
		# ein paar Schritte am Haus entlang (oder nach einer Flucht zurück zum Stammplatz)
		var offset := Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0)) * home_radius
		move_to(navigation.closest_point(home + offset))
		return
	if errand_hook.is_valid():
		var serial := _order_serial
		var took: Variant = errand_hook.call(self)
		if took is bool and took:
			if serial == _order_serial:
				_stand_for(randf_range(TOKEN_WAIT.x, TOKEN_WAIT.y))   # „ja“ ohne Ziel und ohne Verweilen: kurz stehen, neu fragen
			return
	move_to(navigation.random_point_near(global_position, Config.WALK_TARGET_RADIUS))


## Laufbefehl: wie walker.move_to, beendet dazu ein bewusstes Stehen (hold_for, Warten auf eine Marke) – wer die Figur
## wegschickt (Kontrolle, Pause, Stadtleben), soll nicht von der abgelaufenen Wartezeit überholt werden.
func move_to(target: Vector3) -> void:
	_stand = false
	_order_serial += 1
	super(target)


## seconds Sekunden bewusst stehen (siehe life_hold/hold_for oben), danach wie nach jeder Ankunft _pick_new_target.
func hold_for(seconds: float) -> void:
	_order_serial += 1
	_stand_for(maxf(seconds, 0.0))


## Stehen ohne Navigationsabfrage: Zeit setzen und, wenn die Figur nicht ohnehin im Ruhemodus steht, parken (walker.park: sie
## folgt keinem alten Weg weiter, und weder walker noch der Festsitz-Wächter fragen den NavigationAgent).
func _stand_for(seconds: float) -> void:
	_wait_time = seconds
	_stand = true
	_stuck_time = 0.0
	if not resting and not parked:
		park()


# ==============================================================================
#  MULTIPLAYER STUFE 2 (2026-11-18): Netz-Leser und Puppe (siehe walker.gd, Abschnitt MULTIPLAYER STUFE 2)
# ==============================================================================
## Metas, die eine nachgebaute Figur beim Mitspieler braucht (Anzeige im Scan-Fenster, Missionskennung, Nachschub-Regel) – nur
## vorhandene gehen mit (net_spawn_params)
const NET_SPAWN_METAS := ["mission_unit", "no_respawn", "trade"]


## HOST: Walker-Bits plus gezogene Waffe und Panik (panic_time)
func net_flags() -> int:
	var f := super()
	if weapon_drawn:
		f |= NET_F_DRAWN
	if panic_time > 0.0:
		f |= NET_F_PANIC
	return f


## HOST: Bauparameter einer im Spiel entstandenen Figur (SPAWN, VERTRAG mp2 2.4). Der Mitspieler baut sie daraus mit
## humanoids.build_from_look (kein Würfel). look = KOPIE von rig["look"] mit der Körpergröße (reine Daten: Farben, Zahlen,
## Texte, Vector4); fehlt der Look (Figur ohne Rig), bleibt er leer – nachbauen kann der Mitspieler sie dann nicht.
## k nach Herkunft, soweit am Namen/Meta erkennbar: Hostess_ → hostess, Etage_ → floor (floor_crowd), no_respawn oder
## Trupp_ → unit (spawn_unit), sonst ped.
func net_spawn_params() -> Dictionary:
	var n := String(name)
	var k := "ped"
	if n.begins_with("Hostess_"):
		k = "hostess"
	elif n.begins_with("Etage_"):
		k = "floor"
	elif has_meta("no_respawn") or n.begins_with("Trupp_"):
		k = "unit"
	var look := {}
	var src: Variant = rig.get("look")
	if src is Dictionary and not (src as Dictionary).is_empty():
		look = (src as Dictionary).duplicate()
		look["height"] = body_height
	var meta := {}
	for key: String in NET_SPAWN_METAS:
		if has_meta(key):
			var v: Variant = get_meta(key)
			meta[key] = bool(v) if key == "no_respawn" else str(v)
	return {"id": net_id, "k": k, "name": n, "role": role, "female": female, "h": body_height, "look": look,
		"w": weapon_name, "mh": max_health, "hp": health, "spd": speed, "p": global_position, "y": rotation.y,
		"meta": meta, "dead": is_dead}


## MITSPIELER: Puppe (walker.set_puppet) – ein ruhender Passant wird wach, aber OHNE _pick_new_target (set_asleep(false)
## würfe eines); bewusstes Stehen und Warten enden, sie zählen beim Mitspieler nicht.
func set_puppet(on: bool) -> void:
	super(on)
	if on:
		asleep = false
		_stand = false
		_wait_time = 0.0
		_stuck_time = 0.0


## MITSPIELER: Waffe ziehen/wegstecken an der Flanke von NET_F_DRAWN (Modell an Hand bzw. Körper, Arme im Anschlag)
func _puppet_drawn(drawn: bool) -> void:
	set_weapon_drawn(drawn)


## MITSPIELER: Tod einer Puppe (walker._puppet_die) – dazu Lebenspunkte 0. KEIN Signal died (der Nachschub rechnet beim Host).
func _puppet_die() -> void:
	if is_dead:
		return
	super()
	health = 0.0


# ==============================================================================
#  MULTIPLAYER STUFE 3 (2026-11-18): Tod über DEATH (siehe walker.gd, Abschnitt MULTIPLAYER STUFE 3)
# ==============================================================================
## MITSPIELER: Tod mit Trefferbild (walker.puppet_die) – dazu Lebenspunkte 0 wie _puppet_die. KEIN Signal died.
func puppet_die(hit: Dictionary) -> void:
	super(hit)
	if is_dead:
		health = 0.0
