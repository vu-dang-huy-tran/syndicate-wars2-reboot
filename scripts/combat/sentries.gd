extends Node3D
## sentries.gd – CERBERUS IFF, der aufstellbare Wachturm (Neubau 2026-10-19, Nutzerwunsch: „Cerberus IFF verbessern. Grafisch
## aufmotzen.“). Vorher stellte combat._deploy_turret das fünffach vergrößerte Gürtelmodell hin, und _update_turrets schoss alle
## 0,5 s auf _nearest_walker – also auf JEDEN, auch auf Zivilisten; Freund oder Feind kannte er nicht.
## Jetzt ein Kind von combat.gd (wie domes.gd und shockwave.gd). combat leitet nur weiter: _deploy_turret -> deploy, dazu schmale
## Haken in _trace (Treffer auf den Turm), _apply_hit (Schaden), _hit_surface (kein Einschussloch auf dem Turm) und _blast.
## Das Modell baut sentry_model.gd.
##
## AUFBAU (~1,3 s, _deploying): Das zusammengeklappte Gerät fliegt aus der Hand vor die Füße, landet (Schlag, Staub, Funken), die
##   drei Beine schwingen herab, setzen auf und stemmen die Nabe hoch (sentry_model.body_lift), das Teleskop fährt aus, der Kopf
##   richtet sich mit einem kurzen Blick zur Seite auf, das rote Auge flackert an (Hochfahr-Ton, roter Bodenpuls).
## ECHTES IFF (_rank): Nie auf die eigenen Leute des Besitzers, nie auf Unbewaffnete, die niemanden angreifen.
##   Spielerseite (Besitzer Agent oder Gefolgsmann):
##     Rang 1 – wer einen Agenten, Gefolgsmann oder den Turm in den letzten AGGRESSOR_MS getroffen hat, wer gerade einen von uns
##              angreift (npc_combat.attacks_squad), Drohnen und Spinnen, die einen Agenten jagen;
##     Rang 2 – Bewaffnete mit Groll gegen einen Agenten (npc_combat.hunts), feindliche Figuren einer Mission, fremde Agenten,
##              Feinde der Spielerfraktion, Türme der Gegenseite.
##     Die Polizei zählt also erst, wenn sie den Trupp jagt – ein Turm, der von sich aus Streifen abschießt, wäre eine Falle.
##   NPC-Besitzer (Beute aus weapon_drops "syndicate"): Rang 1 – wer den Besitzer, seine Fraktion (samt Bund) oder den Turm
##     getroffen hat, und das Ziel des Besitzers (npc_combat.target_of); Rang 2 – Agenten und Gefolgsleute. Ein Agent im Klon einer
##     Figur der Besitzer-Fraktion täuscht auch den Turm (wie die Wachen, npc_combat.fooled_by) – bis er angreift.
##   Innerhalb eines Rangs der Nächste; das laufende Ziel zählt STICKY m näher (kein Zielspringen). Geschossen wird NUR mit freier
##   Linie: Die Probe ist derselbe combat._trace wie der Schuss – steht ein Kamerad, ein Passant, ein Wagen oder eine Wand davor,
##   bleibt der Turm still. Läuft trotzdem jemand Falsches in den Feuerstoß, bricht er ab (_fire).
## KAMPF (_active): Der Kopf dreht WEICH (Tempo fällt kurz vor dem Ziel ab), im Leerlauf schwenkt er suchend mit einem dünnen,
##   dezenten Suchfächer. Vor jedem Feuerstoß ein roter Zielstrahl mit Zielkreis um die Füße (stats "lock" s, Nachstoß auf
##   dasselbe Ziel RELOCK s), dann stats "burst" Schuss abwechselnd aus beiden Läufen über combat._shot_hit / _shot_beam / _apply_hit
##   (Kuppeln, Schwarze Löcher, Drohnen, Spinnen, Ladungen – alles wie bei jedem Strahl), mit Mündungsblitz, Rückstoß des Laufs,
##   Kühlrippen, die nachglühen. Je Feuerstoß ein Alarm (Passanten fliehen) und shots_fired mit dem Besitzer als Schützen.
## VERWUNDBAR: stats "health". Explosionen über blast (combat._blast, Abfall wie bei Figuren), Schüsse der GEGENSEITE über
##   trace/damage (die eigene Seite schießt hindurch, wie durch die eigenen Leute). Unter DAMAGED_BELOW raucht und funkt er.
##   Zerstört (_destroy): Funken, kleine Explosion (combat._explode, dem Schützen zugerechnet), verkohltes Wrack, ein Bein knickt
##   weg, Rauch und ein kleines Feuer; nach WRECK_TIME versinkt es im Boden (_sink) und wird freigegeben.
## ABBAU (_shutting): Ladung leer (GameRules.SENTRY_LIFE_S, seit E-R 2026-11-23 für jeden Besitzer) -> Abschalt-Ton, Lichter flackern und erlöschen, Funken aus dem Kopf, der Kopf
##   sackt nach vorn, das Teleskop sinkt; nach SHUTDOWN_TIME versinkt er.
## Der Ladungsring auf der Nabe zeigt die Restlaufzeit (die letzten GAUGE_BLINK Felder blinken, die LEDs dann bernstein); die
## IFF-Streifen auf dem Kopf tragen die Farbe der Seite – Spielerfraktion (EuroCorp cyan) bzw. Feindrot.
## Freigabe: Türme hängen unter diesem Knoten und gehen mit ihm; _exit_tree leert den Mesh-Cache des Modells.

const Config = preload("res://scripts/config.gd")
const Fx = preload("res://scripts/combat/fx.gd")
const Marks = preload("res://scripts/combat/marks.gd")
const WeaponStats = preload("res://scripts/combat/weapon_stats.gd")
const SentryModel = preload("res://scripts/characters/sentry_model.gd")
const PlayerFaction = preload("res://scripts/data/player_faction.gd")
## Multiplayer Stufe 0 (2026-11-17): Die IFF-Seite eines Turms ist das TEAM seines Besitzers (s.team, 0 = keine Spielerseite) statt
## des bool s.squad – Freund ist, wer zum selben Team gehört (Koop: alle Trupps, Versus: nur der eigene). Mit einem Trupp genau die
## alte Rechnung (Team 1 = früher squad true). Jeder Turm trägt eine Netz-ID (Spiel-ID, NetIds.assign in deploy).
const Squads = preload("res://scripts/net/squads.gd")
const NetIds = preload("res://scripts/net/net_ids.gd")
## EIN REGELWERK (E-R) (2026-11-23): Regeln des ganzen Spiels – Weltdeckel, Laufzeit, Paarwerte (Schuss/Panzer) stehen in game_rules.gd
const GameRules = preload("res://scripts/data/game_rules.gd")
const SCAN_SHADER := preload("res://shaders/scan_laser.gdshader")

enum State { DEPLOY, ACTIVE, SHUTDOWN, WRECK }

## EIN REGELWERK (E-R) (2026-11-23), C4: Weltdeckel aus game_rules.gd; je Seite der Anteil GameRules.side_cap (_make_room)
const MAX_SENTRIES := GameRules.SENTRIES_WORLD     # gleichzeitig arbeitende Türme (6); der älteste schaltet ab, wenn ein weiterer kommt
const MAX_PER_OWNER := GameRules.SENTRY_PER_AGENT  # je Besitzer (2)
const MAX_REMAINS := 6             # abgeschaltete und Wracks, die zusätzlich herumliegen dürfen
const PLACE_AHEAD := 1.4           # so weit vor die Füße wird er gestellt (vor einer Wand näher)
const HAND_HEIGHT := 1.0           # Wurfhöhe (Hand)
const TOSS_ARC := 0.35

# --- Aufbau (Sekunden ab dem Wurf) ---
const T_LAND := 0.32
const T_UNFOLD := 0.42             # Dauer des Ausklappens nach der Landung
const T_MAST := 0.62
const T_MAST_LEN := 0.36
const T_HEAD := 0.86
const T_HEAD_LEN := 0.3
const T_EYE := 1.1
const T_READY := 1.3
const FOLD_PITCH := -0.6           # Kopf eingeklappt gesenkt
const DUST_COLOR := Color(0.17, 0.15, 0.13)
const SMOKE_COLOR := Color(0.04, 0.035, 0.035)   # schwarzer Rauch: so dunkel, sonst macht der LUT ihn beige

# --- Zielen ---
const THINK := 0.2                 # Zielwahl so oft (je Turm versetzt)
const TURN_RATE := 4.2             # rad/s Gieren ...
const PITCH_RATE := 3.0            # ... und Nicken, voll
const SLOW_ZONE := 0.5             # rad: darunter bremst der Kopf ab (weiches Einschwenken)
const AIM_OK := 0.07               # rad Restfehler: ausgerichtet
const AIM_LOST := 0.35             # rad: Zielaufschaltung verloren
const PITCH_MIN := -0.6
const PITCH_MAX := 0.9
const STICKY := 4.0                # m Bonus für das laufende Ziel
const CANDIDATES := 3              # so viele Beste bekommen je Überlegung die Linienprobe (_trace)
const BLOCK_MS := 700              # Ziel ohne freie Linie so lange übergehen
const LOS_LOSE := 0.6              # s ohne freie Linie, dann wird das laufende Ziel aufgegeben
const AGGRESSOR_MS := 10000        # so lange gilt ein Angreifer als Rang 1
const SWEEP_ANGLE := 1.1           # rad Suchschwenk zu jeder Seite
const SWEEP_PERIOD := 5.5
const IDLE_PITCH := -0.1
const ALARM_RADIUS := 12.0

# --- Feuer (Vorgaben, falls stats sie nicht nennt) ---
const LOCK_TIME := 0.3
const RELOCK := 0.12
const RELOCK_MS := 2500            # so lange nach dem letzten Stoß gilt dasselbe Ziel als aufgeschaltet
const BURST := 3
const BURST_GAP := 0.11
const BURST_PAUSE := 0.8
const SPREAD := 0.6                # Grad

# --- Bild ---
const BEAM_WIDTH := 0.055
const BEAM_LIFE := 0.1
const FLASH_SIZE := 0.32
const RECOIL := 0.07
const RECOIL_RETURN := 14.0
const HEAT_PER_SHOT := 0.22
const HEAT_COOL := 0.32
const HEAT_GLOW := 3.2             # dünne Rippen dürfen hell sein (Faustregel 2–4)
const HEAT_DARK := Color(0.9, 0.12, 0.04)
const HEAT_HOT := Color(1.0, 0.55, 0.15)
const EYE_IDLE := 2.6
const EYE_LOCK := 3.4
const EYE_FIRE := 4.0
const EYE_LIGHT := 0.9
const LED_GLOW := 2.6
const LED_IDLE := Color(0.25, 1.0, 0.45)
const LED_LOCK := Color(1.0, 0.6, 0.1)
const LED_FIRE := Color(1.0, 0.15, 0.1)
const LOW_CHARGE := 0.2            # Anteil Restladung: LEDs blinken bernstein
const GAUGE_BLINK := 2
const ENEMY_COLOR := Color(1.0, 0.3, 0.12)
## Suchfächer und Zielstrahl (scan_laser.gdshader): Linien brauchen Helligkeit statt Breite (look-lighting-pipeline), der Fächer
## bleibt dezent – die Fläche leuchtet nur an der Quelle und läuft nach vorn aus.
const FAN_REACH := 6.0
const FAN_HALF := 0.28             # rad halbe Öffnung
const FAN_FILL := 0.3
const FAN_EDGE := 2.2
const FAN_EDGE_WIDTH := 0.028
const FAN_SWEEP := 3.1
const LOCK_BEAM := 5.0
const LOCK_WIDTH := 0.032
const LOCK_DOT := 7.0
const LOCK_DOT_SIZE := 0.26
const RETICLE := 3.6
const RETICLE_ARC := 1.25          # rad je Bogen des Zielkreises
## Vertex-Farben eines ImmediateMesh werden auf 0..1 BESCHNITTEN (gemessen, siehe laser_sight.gd GAIN; Durchsicht 2026-10-19):
## Jede Helligkeit oben über 1 landete bei 1 – Zielstrahl, Leuchtpunkt, Bögen und Fächerkanten gleich hell, das Pulsen beim
## Aufschalten und der schwache Strahl zwischen zwei Stößen waren weg. Darum trägt die Vertex-Farbe nur Helligkeit / SCAN_GAIN,
## und der Shader-Uniform "intensity" (echter Float) multipliziert zurück. Muss über der größten Helligkeit liegen (LOCK_DOT).
const SCAN_GAIN := 8.0

# --- Schaden ---
const SHOT_ARMOR := 0.6            # Panzer gegen Schüsse (Explosionen voll)
const HIT_RADIUS := 0.4            # Trefferzylinder um die Mittelachse ...
const HIT_BOTTOM := 0.1
const HIT_TOP := 1.15              # ... bis so hoch über dem Boden, plus Teleskop-Hub
const HIT_FX_MS := 90              # Funken/Querschläger höchstens so oft (Plasmalanze trifft je Bild)
const DAMAGED_BELOW := 0.4
const BLAST_RADIUS := 2.2
const BLAST_DAMAGE := 35.0
const WRECK_FALL := 0.35
const WRECK_PITCH := -0.85
const WRECK_BUCKLE := 0.7
const WRECK_TILT := 0.3
const WRECK_FIRE := 3.5
const WRECK_TIME := 7.0
const SHUTDOWN_TIME := 4.5
const FLICKER_TIME := 1.2
const SHUTDOWN_SPARKS := [0.15, 0.55, 0.95]
const SLUMP_PITCH := -0.62
const SLUMP_GRAVITY := 3.0
const SINK_TIME := 1.4
const SINK_DEPTH := 0.8

# --- Töne ---
const SND_LAND := "res://audio/sfx/weapon_drop.wav"
const SND_LEGS := "res://audio/sfx/weapon_draw.wav"
const SND_MAST := "res://audio/sfx/sky_projector_draw.wav"
const SND_BOOT := "res://audio/sfx/combat/weapon_charged.wav"
const SND_LOCK := "res://audio/sfx/combat/weapon_power_up.wav"
const SND_SHOT := "res://audio/sfx/combat/weapon_laser.wav"
const SND_DOWN := "res://audio/sfx/combat/minigun_wind_down_1.wav"
const SND_HIT := ["res://audio/sfx/combat/ricochet.wav", "res://audio/sfx/combat/ricochet_3.wav"]


## Ein aufgestellter Turm
class Sentry:
	var owner_node: Node3D = null
	var team := 1                  # Team der Spielerseite des Besitzers (Agent oder Gefolgsmann); 0 = NPC-Besitzer (Multiplayer Stufe 0, vorher bool squad)
	var side := ""                 # Fraktion dieser Spielerseite (Squads.faction_of des Besitzers); "" = NPC-Besitzer
	var look := ""                 # E4a (2026-11-23), Vertrag e4 5.3: ECHTE Fraktion des Besitzers (Squads.look_faction_of) – nur Turmfarbe
	var net_id := 0                # Netz-ID (Multiplayer Stufe 0, Spiel-ID aus deploy)
	var faction := ""              # Seite eines NPC-Besitzers (Fraktion bzw. "mission:<Seite>")
	var stats: Dictionary = {}
	var color := Color(1.0, 0.2, 0.25)
	var model: Dictionary = {}
	var root: Node3D = null
	var scan: MeshInstance3D = null
	var scan_mesh: ImmediateMesh = null
	var smoke: Node3D = null
	var ground := Vector3.ZERO
	var start := Vector3.ZERO
	var facing := 0.0              # Gierwinkel der Aufstellung (Welt)
	var state := 0
	var t := 0.0                   # Zeit im Zustand
	var done := 0                  # Bitmaske: Aufbau-/Abbau-Schritte, deren Ton und Effekt schon liefen
	var duration := 40.0
	var life := 40.0
	var health := 150.0
	var max_health := 150.0
	var fold := 1.6
	var lift := 0.0
	var yaw := 0.0                 # Kopf, Welt
	var pitch := 0.0
	var pitch_speed := 0.0
	var sweep := 0.0
	var sweep_center := 0.0
	var mode := 0                  # 0 sucht, 1 verfolgt, 2 schaltet auf, 3 feuert (Lichter)
	var target = null
	var target_kind := ""          # "walker", "drone", "spider", "sentry"
	var clear_line := false
	var blind := 0.0
	var think := 0.0
	var lock := 0.0
	var lock_sounded := false
	var locked_ms := -100000
	var shots_left := 0
	var shot_timer := 0.0
	var cooldown := 0.0
	var barrel := 0
	var recoil := [0.0, 0.0]
	var heat := 0.0
	var flash := 0.0               # getroffen: Auge flackert
	var spark_timer := 0.0
	var hit_fx_ms := -100000
	var blocked := {}              # Ziel -> bis wann (ms) übergangen
	var aggressors := {}           # Angreifer -> Zeitpunkt (ms)
	var wreck_leg := 0
	var wreck_yaw := 0.0
	var wreck_from := {}
	## Multiplayer Stufe 3b (2026-11-18): nur als PUPPE beim Mitspieler – gemeldete Kopfwinkel und Aufschaltung (O_SENTRY), Länge des
	## Zielstrahls (letzter Schuss), Zeitpunkt des letzten Schusses (Lichter, Strahl)
	var net_yaw := 0.0
	var net_pitch := 0.0
	var net_lock := 0.0
	var net_aim := 9.0
	var net_shot_ms := -100000


var _combat
var _sentries: Array[Sentry] = []
var _clock := 0.0
## Multiplayer Stufe 3b (2026-11-18): Host im Mehrspieler: net_bus = EventHost (ReplicationHost setzt es) – je EINE Zeile in deploy,
## _boot, _start_shutdown, _destroy, _remove und _fire (nach der IFF-Prüfung). Mitspieler: net_puppet = true – Türme sind Puppen
## (net_spawn/net_state/net_shot/puppet_pose/puppet_step am Dateiende, _process bleibt aus).
var net_bus = null
var net_puppet := false
## EIN REGELWERK (E-R) (2026-11-23): combat_rules = CombatRules (setzt es selbst, in JEDEM Spiel beim Rechner der Regeln; beim
## Mitspieler null). Paarhaken in _fire (10 Schaden auf feindliche Agenten) und damage (Panzer 1,0 gegen feindliche Schützen).
## Für alle und ohne combat_rules: Laufzeit GameRules.SENTRY_LIFE_S (deploy, net_spawn), Deckel je Seite (_make_room), Ion Mine
## (ion_disable/_ion_offline am Dateiende).
var combat_rules = null
var _ion_off := {}            # instance_id des Turms -> bis ms lahmgelegt (ion_disable)


func _init() -> void:
	name = "Sentries"


func setup(combat) -> void:
	_combat = combat
	combat.person_hurt.connect(_on_hurt)
	combat.person_killed.connect(_on_hurt)


func _exit_tree() -> void:
	# Bezüge der Türme untereinander lösen (Durchsicht 2026-10-19): Zwei Türme, die sich gegenseitig im Visier haben (target,
	# blocked), hielten sich als RefCounted-Ring am Leben – Godot meldete sie samt ImmediateMesh beim Beenden als Leck.
	for s: Sentry in _sentries:
		s.target = null
		s.blocked.clear()
		s.aggressors.clear()
	_sentries.clear()
	SentryModel.release()


## Shader beim Start übersetzen (Probelauf 2026-10-19: der erste Turm eines Gefechts ruckelte – Panzer, Leuchtteile und Suchfächer
## kamen zum ersten Mal auf den Schirm): je Seitenfarbe ein Turm samt gezeichnetem Fächer und Zielstrahl 80 m unter der Stadt,
## 0,3 s lang, NICHT in _sentries (kein Ziel, kein Ton). Wie Fx.prewarm / impacts.prewarm, gerufen aus combat.setup.
func prewarm() -> void:
	if _combat == null:
		return
	var pos := Vector3(0.0, -80.0, 0.0)
	for squad_side: bool in [true, false]:
		var s := Sentry.new()
		s.model = SentryModel.build(_combat._materials, _side_color(squad_side), s.color)
		s.root = s.model["root"]
		s.root.top_level = true
		add_child(s.root)
		s.root.global_position = pos
		_build_scan(s)
		_draw_scan(s, 1.0, pos + Vector3(0.0, 0.0, -5.0), 1.0, pos + Vector3(0.0, 0.0, -5.0), 0.8)
		var root := s.root
		var tween := root.create_tween()
		tween.tween_interval(0.3)   # kurz wirklich zeichnen, sonst wird nichts übersetzt
		tween.tween_callback(root.queue_free)


func has_sentries() -> bool:
	return not _sentries.is_empty()


# ==============================================================================
#  AUFSTELLEN
# ==============================================================================

## Ein Turm für owner_node (Agent, Gefolgsmann oder NPC), PLACE_AHEAD vor dessen Füßen. stats = Werte der Waffe (bei NPC schon
## gedämpft, npc_combat._npc_stats).
func deploy(owner_node, stats: Dictionary) -> void:
	if _combat == null or not is_instance_valid(owner_node) or not (owner_node is Node3D):
		return
	var holder := owner_node as Node3D
	var forward := -holder.global_transform.basis.z
	forward.y = 0.0
	if forward.length_squared() < 0.0001:
		forward = Vector3.FORWARD
	forward = forward.normalized()
	var feet := holder.global_position
	var ground: Vector3 = _combat._ground_at(feet + forward * _place_ahead(feet, forward), feet.y)
	_make_room(holder)   # EIN REGELWERK (E-R) (2026-11-23): je Besitzer, je Seite, Welt (ersetzt den Versus-Deckel 1 je Spieler)
	var s := Sentry.new()
	s.owner_node = holder
	s.team = _side_team(holder)
	s.side = Squads.faction_of(holder) if s.team != 0 else ""
	s.look = Squads.look_faction_of(holder) if s.team != 0 else ""   # E4a (2026-11-23), 5.3: Anzeige; Regelwege behalten s.side
	s.faction = _side_key(holder)
	NetIds.assign(s)
	s.stats = stats
	var color: Color = stats.get("color", Color(1.0, 0.2, 0.25))
	s.color = color
	s.model = SentryModel.build(_combat._materials, _side_color(s.team != 0, _look(s)), color)
	s.root = s.model["root"]
	s.root.top_level = true
	add_child(s.root)
	s.facing = atan2(-forward.x, -forward.z)
	s.start = feet + Vector3.UP * HAND_HEIGHT + forward * 0.35
	s.ground = ground
	s.root.global_transform = Transform3D(Basis(Vector3.UP, s.facing), s.start)
	s.yaw = s.facing
	s.sweep_center = s.facing
	s.pitch = FOLD_PITCH
	s.fold = SentryModel.LEG_FOLD
	s.duration = float(GameRules.SENTRY_LIFE_S)   # EIN REGELWERK (E-R) (2026-11-23), G2: 25 s für JEDEN Besitzer (stats "duration" 40 nicht mehr)
	s.life = s.duration
	s.max_health = maxf(float(stats.get("health", 150.0)), 1.0)
	s.health = s.max_health
	_build_scan(s)
	_pose(s)
	SentryModel.set_gauge(s.model, SentryModel.GAUGE_SEGMENTS)
	_sentries.append(s)
	if net_bus != null: net_bus.call("sentry_spawn", s, holder, "cerberus_iff", s.start, s.ground, s.facing, s.side)   # Multiplayer Stufe 3b: SENTRY_SPAWN


## Abstand vor den Füßen: PLACE_AHEAD, vor einer Wand entsprechend weniger (der Turm soll nicht in der Fassade stehen).
func _place_ahead(feet: Vector3, forward: Vector3) -> float:
	var from := feet + Vector3.UP * 0.5
	var query := PhysicsRayQueryParameters3D.create(from, from + forward * (PLACE_AHEAD + 0.5), Config.LAYER_BUILDINGS)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return PLACE_AHEAD
	return clampf(from.distance_to(hit["position"]) - 0.6, 0.2, PLACE_AHEAD)


## Deckel: je Besitzer MAX_PER_OWNER, je Seite der Anteil am Weltdeckel, zusammen MAX_SENTRIES arbeitende Türme – der älteste
## schaltet ab. Reste (abgeschaltet, Wrack) höchstens MAX_REMAINS, der älteste verschwindet sofort.
## EIN REGELWERK (E-R) (2026-11-23), C4: DREI Stufen, jede mit der neu gezählten Liste live – (1) je Besitzer (Agent, Gefolgsmann,
## NPC) wie bisher; (2) je Seite (Team des Besitzers, _side_team; NPC-Türme Team 0 nur gegen die Welt): arbeiten schon
## GameRules.side_cap(MAX_SENTRIES, Squads.side_count()) Türme dieser Seite, schaltet der älteste DIESER Seite ab; (3) Welt wie
## bisher. Mit EINER Seite ist der Anteil der Weltdeckel – (2) greift nur, wenn alle arbeitenden Türme dieser Seite gehören, und
## trifft dann denselben ältesten wie (3) früher (wirkungsgleich). Ersetzt den Versus-Deckel „1 Turm je Spieler“ (_vs_make_room).
func _make_room(holder: Node3D) -> void:
	var mine: Array[Sentry] = []
	var live: Array[Sentry] = []
	var remains: Array[Sentry] = []
	for s: Sentry in _sentries:
		if _armed(s):
			live.append(s)
			if s.owner_node == holder:
				mine.append(s)
		else:
			remains.append(s)
	if mine.size() >= MAX_PER_OWNER:
		_start_shutdown(mine[0])
		live.erase(mine[0])
	var team := _side_team(holder)
	if team != 0:
		var side: Array[Sentry] = []
		for s: Sentry in live:
			if s.team == team:
				side.append(s)
		if side.size() >= GameRules.side_cap(MAX_SENTRIES, Squads.side_count()):
			_start_shutdown(side[0])
			live.erase(side[0])
	if live.size() >= MAX_SENTRIES:
		_start_shutdown(live[0])
	if remains.size() >= MAX_REMAINS:
		_remove(remains[0])


func _build_scan(s: Sentry) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = SCAN_SHADER
	mat.set_shader_parameter("laser_color", s.color)
	mat.set_shader_parameter("core_color", s.color.lerp(Color.WHITE, 0.55))
	mat.set_shader_parameter("pulse_strength", 0.45)
	mat.set_shader_parameter("intensity", SCAN_GAIN)   # die Vertex-Farben tragen Helligkeit / SCAN_GAIN
	var mesh := ImmediateMesh.new()
	var node := MeshInstance3D.new()
	node.name = "Scan"
	node.mesh = mesh
	node.material_override = mat
	node.top_level = true
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	node.extra_cull_margin = 16.0
	node.visible = false
	s.root.add_child(node)
	node.global_transform = Transform3D.IDENTITY
	s.scan = node
	s.scan_mesh = mesh


# ==============================================================================
#  ABLAUF
# ==============================================================================

func _process(delta: float) -> void:
	if _sentries.is_empty():
		return
	_clock += delta
	var bubbles = _combat.bubbles if _combat != null else null
	for s: Sentry in _sentries.duplicate():
		if s.root == null or not is_instance_valid(s.root):
			_sentries.erase(s)
			continue
		# ZEITBLASE des Chromotap (time_bubbles.gd): Ein Turm darin klappt aus, dreht, zielt, feuert und entlädt sich in Zeitlupe
		# wie die Figuren um ihn herum
		var dt := delta
		if bubbles != null and bubbles.has_bubbles():
			dt *= float(bubbles.warp_at(_center(s)))
		s.t += dt
		match s.state:
			State.DEPLOY:
				_deploying(s, dt)
			State.ACTIVE:
				_active(s, dt)
			State.SHUTDOWN:
				_shutting(s, dt)
			State.WRECK:
				_wrecked(s, dt)


## Wurf, Landung, Beine, Mast, Kopf, Auge – siehe Kopf und die Zeiten T_*.
func _deploying(s: Sentry, delta: float) -> void:
	var t := s.t
	if t < T_LAND:
		var u := t / T_LAND
		var pos := s.start.lerp(s.ground, u)
		pos.y = lerpf(s.start.y, s.ground.y, u * u) + TOSS_ARC * u * (1.0 - u)   # fällt beschleunigt, kleiner Bogen
		var wobble := sin(u * PI) * 0.35
		s.root.global_transform = Transform3D(Basis(Vector3.UP, s.facing) * Basis(Vector3.RIGHT, -wobble), pos)
	else:
		s.root.global_transform = Transform3D(Basis(Vector3.UP, s.facing), s.ground)
		if not _step(s, 1):
			_landed(s)
		# Beine: schwingen herab und schnappen ein (Überschwinger), die Nabe hebt sich mit (sentry_model.body_lift)
		var u := clampf((t - T_LAND) / T_UNFOLD, 0.0, 1.0)
		s.fold = SentryModel.LEG_FOLD * (1.0 - _back_out(u))
		if u >= 1.0 and not _step(s, 2):
			_legs_locked(s)
		var m := clampf((t - T_MAST) / T_MAST_LEN, 0.0, 1.0)
		s.lift = SentryModel.LIFT_UP * _back_out(m)
		if m > 0.0 and not _step(s, 4):
			_sound(SND_MAST, _center(s), -9.0, 1.25)
		# Kopf richtet sich auf, mit einem kurzen Blick zur Seite
		var h := clampf((t - T_HEAD) / T_HEAD_LEN, 0.0, 1.0)
		s.pitch = lerpf(FOLD_PITCH, IDLE_PITCH, smoothstep(0.0, 1.0, h))
		s.yaw = s.facing + sin(h * PI) * 0.4
		if t >= T_EYE and not _step(s, 8):
			_boot(s)
	_tick_life(s)
	_lights(s, delta)
	_pose(s)
	if t >= T_READY:
		s.state = State.ACTIVE
		s.t = 0.0
		s.think = randf() * THINK
		s.sweep = 0.0


func _landed(s: Sentry) -> void:
	_sound(SND_LAND, s.ground, -2.0, 0.7)
	Fx.ring(_combat, s.ground, 0.15, 1.1, _side_color(s.team != 0, _look(s)) * 0.35, 0.4, 0.06)
	# Nur drei schnelle Funken: mehr und langsamer blühten sie zu einem Haufen Leuchtkugeln auf (Probelauf 2026-10-19)
	Fx.sparks(_combat, s.ground + Vector3.UP * 0.08, Color(1.0, 0.72, 0.4), 3, 6.0)
	Fx.smoke(_combat, s.ground + Vector3.UP * 0.1, _combat._materials, 0.45, DUST_COLOR, 1.1)


## Beine eingerastet: Klacken und ein Staubwölkchen je Fuß. KEINE Funken: Fx.sparks (Glühwürfel 8,0) blühten aus der Nähe zu
## leuchtenden Kugeln auf – mit 2 m/s hingen sie am Fuß, mit 6,5 m/s flogen sie als Lampen davon (Probeläufe 2026-10-19).
func _legs_locked(s: Sentry) -> void:
	_sound(SND_LEGS, s.ground, -4.0, 0.75)
	var reach := SentryModel.HIP_R - SentryModel.FOOT.z
	for a: float in SentryModel.LEG_ANGLES:
		var foot: Vector3 = s.root.global_transform * Vector3(sin(a) * reach, 0.03, -cos(a) * reach)
		Fx.smoke(_combat, foot + Vector3.UP * 0.05, _combat._materials, 0.18, DUST_COLOR, 0.7)


## Auge an: Ton, roter Lichtblitz am Kopf, roter Puls am Boden („IFF online“).
func _boot(s: Sentry) -> void:
	_sound(SND_BOOT, _center(s), -7.0, 1.1)
	Fx.flash(_combat, _eye_point(s) + Vector3.UP * 0.2, s.color, 2.2, 3.5, 0.3)
	Fx.ring(_combat, s.ground, 0.4, 2.6, s.color * 0.5, 0.6, 0.05)
	if net_bus != null: net_bus.call("sentry_state", s.net_id, s.state, s.t, s.ground)   # Multiplayer Stufe 3b: SENTRY_STATE (Aufbau-Uhr)


func _active(s: Sentry, delta: float) -> void:
	_tick_life(s)
	if s.life <= 0.0:
		_start_shutdown(s)
		return
	if _ion_offline(s, delta): return   # EIN REGELWERK (E-R) (2026-11-23), G3: Ion Mine (jedes Spiel) – zielt/feuert nicht, LEDs aus, Laufzeit läuft
	s.cooldown -= delta
	s.think -= delta
	if s.think <= 0.0:
		s.think = THINK + randf() * 0.06
		_choose_target(s)
	elif s.target != null and not _target_valid(s, s.target, s.target_kind):
		_drop_target(s)
	# Zielrichtung: aufs Ziel, sonst Suchschwenk um die letzte Blickrichtung
	var head := _head_point(s)
	var want_yaw: float
	var want_pitch: float
	var aim := Vector3.INF
	if s.target != null:
		aim = _target_point(s.target, s.target_kind)
		var to := aim - head
		want_yaw = atan2(-to.x, -to.z)
		want_pitch = clampf(atan2(to.y, Vector2(to.x, to.z).length()), PITCH_MIN, PITCH_MAX)
		s.sweep_center = want_yaw
		s.sweep = 0.0
	else:
		s.sweep += delta * TAU / SWEEP_PERIOD
		want_yaw = s.sweep_center + sin(s.sweep) * SWEEP_ANGLE
		want_pitch = IDLE_PITCH + 0.05 * sin(s.sweep * 2.3)
	# WEICH drehen: volles Tempo nur bei großem Fehler, kurz vor dem Ziel bremst der Kopf ab
	var dy := angle_difference(s.yaw, want_yaw)
	var turn := TURN_RATE * delta * clampf(absf(dy) / SLOW_ZONE, 0.18, 1.0)
	s.yaw = wrapf(s.yaw + clampf(dy, -turn, turn), -PI, PI)
	var dp := want_pitch - s.pitch
	var nod := PITCH_RATE * delta * clampf(absf(dp) / SLOW_ZONE, 0.18, 1.0)
	s.pitch += clampf(dp, -nod, nod)
	# Aufschalten und Feuern
	var lock_level := 0.0
	var ring := -1.0
	s.mode = 0
	if s.target != null:
		s.mode = 1
		if s.clear_line:
			var err := absf(angle_difference(s.yaw, want_yaw)) + absf(want_pitch - s.pitch) * 0.7
			if s.shots_left > 0:
				s.mode = 3
				lock_level = 0.5
				s.shot_timer -= delta
				if s.shot_timer <= 0.0:
					_fire(s, aim)
			elif s.cooldown <= 0.0:
				var need := RELOCK if Time.get_ticks_msec() - s.locked_ms < RELOCK_MS else float(s.stats.get("lock", LOCK_TIME))
				if err < AIM_OK:
					if not s.lock_sounded:
						s.lock_sounded = true
						_sound(SND_LOCK, head, -9.0, 1.5)
					s.lock += delta
				elif err > AIM_LOST:
					s.lock = maxf(0.0, s.lock - delta * 2.0)
				if s.lock > 0.0:
					s.mode = 2
					var progress := clampf(s.lock / need, 0.0, 1.0)
					lock_level = (0.55 + 0.45 * progress) * (0.75 + 0.25 * sin(_clock * 38.0))
					ring = lerpf(1.0, 0.55, progress)
				if s.lock >= need:
					_start_burst(s)
			else:
				s.mode = 3
				lock_level = 0.22   # zwischen zwei Stößen bleibt ein schwacher Zielstrahl stehen
	else:
		s.lock = 0.0
		s.shots_left = 0
	var feet := Vector3.INF
	if ring > 0.0 and s.target_kind == "walker":
		feet = (s.target as Node3D).global_position + Vector3.UP * 0.06
	var fan := clampf(s.t / 0.5, 0.0, 1.0) if s.target == null else 0.0
	_damaged(s, delta)
	_lights(s, delta)
	_pose(s)
	_draw_scan(s, fan, aim, lock_level, feet, ring)


func _start_burst(s: Sentry) -> void:
	s.shots_left = int(s.stats.get("burst", BURST))
	s.shot_timer = 0.0
	s.lock = 0.0
	s.locked_ms = Time.get_ticks_msec()
	var at := _center(s)
	_combat._alarm(at, ALARM_RADIUS)
	var shooter = _shooter(s)
	if shooter != null:
		_combat.shots_fired.emit(shooter, at)


## Ein Schuss aus dem nächsten Lauf auf aim. Derselbe Weg wie der Pulslaser der Agenten, nur kleiner: Strahl entlang des
## Schusswegs (Kuppel, Schwarzes Loch), Treffer über _apply_hit, Rußfleck an Wänden.
func _fire(s: Sentry, aim: Vector3) -> void:
	var muzzles: Array = s.model["muzzles"]
	var muzzle: Vector3 = (muzzles[s.barrel] as Node3D).global_position
	var shooter = _shooter(s)
	var dir := _spread((aim - muzzle).normalized(), SPREAD)
	var reach := WeaponStats.range_with_height(s.stats, muzzle, aim) + 1.5
	var hit: Dictionary = _combat._shot_hit(muzzle, dir, reach, shooter)
	var struck = hit["walker"]
	if struck != null and struck != s.target and _rank(s, struck) == 0:
		# IFF: Ein Freund oder Unbeteiligter ist in die Linie gelaufen – Feuer halten, gleich neu überlegen
		s.shots_left = 0
		s.cooldown = 0.35
		s.blocked[s.target] = Time.get_ticks_msec() + BLOCK_MS
		s.think = 0.0
		return
	if net_bus != null: net_bus.call("sentry_shot", s.net_id, s.barrel, hit["point"], (1 if _combat._hit_surface(hit) else 0) | (2 if hit.has("swallowed") else 0) | (4 if bool(hit["hit"]) and not hit.has("swallowed") else 0), muzzle)   # Multiplayer Stufe 3b: SENTRY_SHOT (1 Fläche/Rußfleck, 2 verschluckt, 4 Funken)
	var color := s.color
	_combat._shot_beam(_combat, muzzle, hit, color, BEAM_WIDTH, BEAM_LIFE)
	Fx.muzzle_flash(_combat, muzzle, dir, color, FLASH_SIZE)
	Fx.flash(_combat, muzzle + dir * 0.25, color, 2.4, 3.5, 0.08)
	var hit_dir: Vector3 = hit.get("dir", dir)
	var damage := float(s.stats.get("damage", 20.0))
	if combat_rules != null and struck != null and combat_rules.pair(shooter, struck): damage = float(GameRules.SENTRY_SHOT)   # EIN REGELWERK (E-R) (2026-11-23), P12: 10 je Schuss auf feindliche Agenten
	if hit.has("swallowed"):
		if _combat.holes != null:
			_combat.holes.swallowed_at(hit["point"])
	elif bool(hit["hit"]):
		Fx.sparks(_combat, hit["point"], color, 7, 4.5)
	_combat._apply_hit(hit, damage, hit_dir, false, shooter, 1.0, true, "cerberus_iff")   # EIN REGELWERK (E-R) (2026-11-23): Waffen-ID immer (liest nur on_damage: KILL FEED, Rückblick; Pfeiler wie "")
	_combat._bullet_push(hit, hit_dir, damage)
	_combat._shot_through(muzzle, dir, hit, damage)
	if _combat._hit_surface(hit) and not _combat._hit_glass(hit, damage):
		Marks.scorch_mark(_combat, hit["point"], hit["normal"], 0.22)
	_sound(SND_SHOT, muzzle, -7.0, randf_range(1.12, 1.3))
	s.recoil[s.barrel] = RECOIL
	s.heat = minf(1.0, s.heat + HEAT_PER_SHOT)
	s.barrel = 1 - s.barrel
	s.shots_left -= 1
	s.shot_timer = float(s.stats.get("burst_gap", BURST_GAP))
	if s.shots_left <= 0:
		s.cooldown = float(s.stats.get("pause", BURST_PAUSE))


## Unter DAMAGED_BELOW: Funken aus dem Kopf, eine Rauchfahne.
func _damaged(s: Sentry, delta: float) -> void:
	if s.health >= s.max_health * DAMAGED_BELOW:
		return
	if s.smoke == null or not is_instance_valid(s.smoke):
		s.smoke = Fx.smoke_plume(s.root, Vector3(0.0, 0.95, 0.0), 0.22, SMOKE_COLOR, true)
	s.spark_timer -= delta
	if s.spark_timer <= 0.0:
		s.spark_timer = randf_range(0.5, 1.4)
		var off := Vector3(randf_range(-0.12, 0.12), randf_range(0.0, 0.12), randf_range(-0.15, 0.15))
		Fx.sparks(_combat, _head_point(s) + off, Color(1.0, 0.75, 0.4), 5, 3.0)


## Ladung leer: abschalten (siehe Kopf). Auch, wenn ein neuer Turm den Platz braucht (_make_room).
func _start_shutdown(s: Sentry) -> void:
	if s.state == State.SHUTDOWN or s.state == State.WRECK:
		return
	_snap_down(s)
	s.state = State.SHUTDOWN
	s.t = 0.0
	s.done = 0
	s.pitch_speed = 0.0
	s.life = 0.0
	_drop_target(s)
	_clear_scan(s)
	SentryModel.set_gauge(s.model, 0)
	_sound(SND_DOWN, _center(s), -5.0, 0.6)
	if net_bus != null: net_bus.call("sentry_state", s.net_id, s.state, s.t, s.ground)   # Multiplayer Stufe 3b: SENTRY_STATE (Abbau)


func _shutting(s: Sentry, delta: float) -> void:
	var t := s.t
	# Kopf sackt nach einer kurzen Pause wie unter Schwerkraft nach vorn, das Teleskop sinkt
	if t > 0.25:
		s.pitch_speed += SLUMP_GRAVITY * delta
		s.pitch = maxf(SLUMP_PITCH, s.pitch - s.pitch_speed * delta)
		if s.lift > SentryModel.LIFT_UP * 0.3:   # nur absenken – schaltet er noch im Aufbau ab, führe der Mast sonst ein Stück aus
			s.lift = maxf(SentryModel.LIFT_UP * 0.3, s.lift - delta * 0.35)
	for k in SHUTDOWN_SPARKS.size():
		if t >= float(SHUTDOWN_SPARKS[k]) and not _step(s, 1 << k):
			var off := Vector3(randf_range(-0.12, 0.12), randf_range(0.0, 0.1), randf_range(-0.15, 0.15))
			Fx.sparks(_combat, _head_point(s) + off, Color(1.0, 0.7, 0.35), 9, 3.5)
	if t >= FLICKER_TIME and not _step(s, 16):
		var stripes: MeshInstance3D = s.model["stripes"]
		stripes.material_override = _combat._materials.emissive(_side_color(s.team != 0, _look(s)).darkened(0.5), 0.25)
	_lights(s, delta)
	_pose(s)
	if t >= SHUTDOWN_TIME:
		_sink(s, t - SHUTDOWN_TIME)


## Zerstört (Leben 0): Funken, Blitz, kleine Explosion, Wrack (siehe Kopf).
func _destroy(s: Sentry, attacker) -> void:
	if s.state == State.WRECK:
		return
	_snap_down(s)
	var center := _center(s)
	s.state = State.WRECK
	s.t = 0.0
	s.done = 0
	s.life = 0.0
	_drop_target(s)
	_clear_scan(s)
	SentryModel.char_model(s.model, _combat._materials)
	s.wreck_leg = randi() % SentryModel.LEG_ANGLES.size()
	s.wreck_yaw = s.yaw + randf_range(-0.9, 0.9)
	s.wreck_from = {"fold": s.fold, "lift": s.lift, "pitch": s.pitch, "yaw": s.yaw}
	Fx.sparks(_combat, center + Vector3.UP * 0.3, Color(1.0, 0.75, 0.4), 28, 7.0)
	Fx.flash(_combat, center + Vector3.UP * 0.5, Color(1.0, 0.55, 0.25), 9.0, 7.0, 0.45)
	# Die Explosion erst am Bildende: Sie läuft durch combat._blast und von dort zurück in blast() – nicht mitten in dessen Schleife
	var blamed = attacker if is_instance_valid(attacker) else null
	_combat.call_deferred("_explode", center, BLAST_RADIUS, BLAST_DAMAGE, blamed, true, 0, false)
	if s.smoke == null or not is_instance_valid(s.smoke):
		s.smoke = Fx.smoke_plume(s.root, Vector3(0.0, 0.9, 0.0), 0.35, SMOKE_COLOR, true)
	Fx.fire(_combat, s.ground + Vector3.UP * 0.5, 0.3, WRECK_FIRE, false)
	if net_bus != null: net_bus.call("sentry_state", s.net_id, s.state, s.t, s.ground)   # Multiplayer Stufe 3b: SENTRY_STATE (Wrack)


## Wrack: fällt in WRECK_FALL in sich zusammen (ein Bein knickt weg, der Rumpf kippt zu ihm hin, Kopf hängt), liegt, versinkt.
func _wrecked(s: Sentry, delta: float) -> void:
	var t := s.t
	var e := clampf(t / WRECK_FALL, 0.0, 1.0)
	e *= e
	var from: Dictionary = s.wreck_from
	s.fold = lerpf(float(from.get("fold", 0.0)), 0.15, e)
	s.lift = lerpf(float(from.get("lift", 0.0)), 0.02, e)
	s.pitch = lerpf(float(from.get("pitch", 0.0)), WRECK_PITCH, e)
	s.yaw = lerp_angle(float(from.get("yaw", s.yaw)), s.wreck_yaw, e)
	SentryModel.pose(s.model, s.fold, s.lift, s.yaw - s.facing, s.pitch)
	SentryModel.pose_leg(s.model, s.wreck_leg, lerpf(s.fold, WRECK_BUCKLE, e))
	var a: float = SentryModel.LEG_ANGLES[s.wreck_leg]
	var out := Vector3(sin(a), 0.0, -cos(a))
	var body: Node3D = s.model["body"]
	body.basis = Basis(Vector3.UP.cross(out).normalized(), WRECK_TILT * e)
	body.position.y = SentryModel.body_lift(s.fold) - 0.1 * e
	_lights(s, delta)
	if t >= WRECK_TIME:
		_sink(s, t - WRECK_TIME)


## Versinken im Boden (abgeschaltet oder Wrack), danach freigeben.
func _sink(s: Sentry, time: float) -> void:
	if not _step(s, 32):
		Fx.smoke(_combat, s.ground + Vector3.UP * 0.15, _combat._materials, 0.5, DUST_COLOR, 1.2)
		if s.smoke != null and is_instance_valid(s.smoke):
			Fx.extinguish(s.smoke, 0.8)
		s.smoke = null
	var u := clampf(time / SINK_TIME, 0.0, 1.0)
	var base := s.root.global_transform
	base.origin = s.ground - Vector3.UP * SINK_DEPTH * u * u
	s.root.global_transform = base
	if u >= 1.0:
		_remove(s)


func _remove(s: Sentry) -> void:
	if net_bus != null and _sentries.has(s): net_bus.call("sentry_state", s.net_id, 255, 0.0, s.ground)   # Multiplayer Stufe 3b: SENTRY_STATE 255 = entfernt
	_sentries.erase(s)
	s.target = null
	s.aggressors.clear()
	s.blocked.clear()
	if s.root != null and is_instance_valid(s.root):
		s.root.queue_free()
	s.root = null


# ==============================================================================
#  ZIELWAHL (IFF)
# ==============================================================================

func _choose_target(s: Sentry) -> void:
	var now := Time.get_ticks_msec()
	_prune(s, now)
	var head := _head_point(s)
	var reach := float(s.stats.get("range", 18.0))
	var cands: Array = []
	for w in _candidates(s):
		if w == s.owner_node or not _standing(w):
			continue
		var d := head.distance_to(_target_point(w, "walker"))
		if d > reach:
			continue
		var rank := _rank(s, w)
		if rank > 0:
			cands.append([_score(s, w, rank, d), w, "walker"])
	if s.team != 0:
		_machine_candidates(s, head, reach, cands)
	for o: Sentry in _sentries:
		if o == s or o.team == s.team or not _armed(o) or _player_ally(o, s.side) or _player_ally(s, o.side):
			continue
		var d := head.distance_to(_center(o))
		if d <= reach:
			cands.append([_score(s, o, 2, d), o, "sentry"])
	cands.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	var tested := 0
	for c: Array in cands:
		var node = c[1]
		if node != s.target and s.blocked.has(node) and int(s.blocked[node]) > now:
			continue
		if tested >= CANDIDATES:
			break
		tested += 1
		if _line_clear(s, head, node, String(c[2]), reach):
			if node != s.target:
				s.lock = 0.0
				s.lock_sounded = false
				s.shots_left = 0
			s.target = node
			s.target_kind = String(c[2])
			s.clear_line = true
			s.blind = 0.0
			return
		s.blocked[node] = now + BLOCK_MS
	# Niemand mit freier Linie: am laufenden Ziel kurz festhalten (es tritt gleich wieder hinter dem Wagen hervor), nicht schießen
	if s.target != null and _target_valid(s, s.target, s.target_kind) and s.blind < LOS_LOSE:
		s.blind += THINK
		s.clear_line = false
		s.shots_left = 0
		return
	_drop_target(s)


## Figuren, die als Ziel in Frage kommen: die wachen Passanten (darin das Gefolge); für einen NPC-Turm dazu die Agenten.
func _candidates(s: Sentry) -> Array:
	var list: Array = []
	if _combat._crowd != null:
		list.append_array(_combat._crowd.awake)
	# Multiplayer Stufe 0: alle Agenten aller Trupps; bei mehreren Trupps auch für einen Turm der Spielerseite (fremdes Team, _rank)
	if _combat._squad != null and (s.team == 0 or Squads.is_multi()):
		list.append_array(Squads.all_agents())
	return list


## Drohnen und Spinnen, die einen Agenten jagen (nur Türme der Spielerseite): Rang 1.
func _machine_candidates(s: Sentry, head: Vector3, reach: float, cands: Array) -> void:
	var drones = _combat.drones
	if drones != null and is_instance_valid(drones):
		for d in drones.drones:
			if bool(d.asleep) or not drones.alive(d) or not _hunts_squad_machine(s, d.hunt, d.provoked, []):
				continue
			var dist := head.distance_to(drones.aim_point(d))
			if dist <= reach:
				cands.append([_score(s, d, 1, dist), d, "drone"])
	var spiders = _combat.spiders
	if spiders != null and is_instance_valid(spiders):
		for sp in spiders.spiders:
			if bool(sp.asleep) or not spiders.alive(sp) or not _hunts_squad_machine(s, sp.hunt, sp.provoked, sp.targets):
				continue
			var dist := head.distance_to(spiders.aim_point(sp))
			if dist <= reach:
				cands.append([_score(s, sp, 1, dist), sp, "spider"])


## Multiplayer Stufe 0 (2026-11-17): Jagt die Maschine die Seite DIESES Turms (_own_side; mit einem Trupp = combat.is_squad_side)?
func _hunts_squad_machine(s: Sentry, hunt, provoked: Dictionary, targets: Array) -> bool:
	if hunt != null and _own_side(s, hunt):
		return true
	for k in provoked.keys():  # .keys(): freigegebene Schlüssel derselben Adresse machen 'for in dict' endlos
		if _own_side(s, k):
			return true
	for k in targets:
		if _own_side(s, k):
			return true
	return false


func _score(s: Sentry, node, rank: int, distance: float) -> float:
	return float(rank) * 1000.0 + distance - (STICKY if node == s.target else 0.0)


## FREUND ODER FEIND: 0 = nie schießen, 1 = greift an (zuerst), 2 = bewaffneter Feind. Siehe Kopf.
func _rank(s: Sentry, w) -> int:
	if not is_instance_valid(w) or w == s.owner_node:
		return 0
	var now := Time.get_ticks_msec()
	var npc = _npc()
	if s.team != 0:
		if _own_side(s, w):
			return 0
		if _combat.is_squad_side(w):
			# Multiplayer Stufe 0 (nur bei mehreren Trupps erreichbar): Agent/Gefolgsmann eines FREMDEN Teams (Versus) =
			# feindliche Spielerseite, wie für einen NPC-Turm die Agenten
			return 1 if _aggressor(s, w, now) else 2
		if _aggressor(s, w, now):
			return 1
		if npc != null and npc.attacks_squad(w):
			return 1
		var weapon = w.get("weapon_name")
		if weapon == null or String(weapon) == "":
			return 0
		if npc != null and _hunts_squad(npc, w, s):
			return 2
		if w.has_meta("mission_hostile"):
			return 2
		var role = w.get("role")
		if role != null and String(role) == Config.ROLE_RIVAL_AGENT:
			return 2
		if _side_enemy(w, s.side):
			return 2
		return 0
	# NPC-Besitzer
	if _aggressor(s, w, now):
		return 1
	if npc != null and is_instance_valid(s.owner_node) and npc.target_of(s.owner_node) == w:
		return 1
	if _combat.is_squad_side(w):
		if _player_ally(s, Squads.faction_of(w)):
			return 0   # Turm eines Verbündeten der Spielerseite: Agenten nur als Angreifer oder Ziel des Besitzers (oben)
		if w.has_method("set_disguised") and float(w.get("disguise_time")) > 0.0 and _fooled(s, w):
			return 0
		return 2
	return 0


## Gehört der Besitzer eines NPC-Turms zur verbündeten Stadtfraktion der Spielerseite (PlayerFaction.ally: Kirche bzw. Unguided)?
## Dann sind Agenten, Gefolge und deren Türme keine Feinde – der Turm hält still wie sein Besitzer (Durchsicht 2026-10-19).
## Als EuroCorp nie (ally "").
## Multiplayer Stufe 0 (2026-11-17): side_faction = Fraktion der Spielerseite, um die es geht; "" = PlayerFaction.current (wie bisher).
static func _player_ally(s: Sentry, side_faction := "") -> bool:
	return s.team == 0 and s.faction != "" and s.faction == PlayerFaction.ally(side_faction if side_faction != "" else PlayerFaction.current)


func _aggressor(s: Sentry, w, now: int) -> bool:
	return s.aggressors.has(w) and now - int(s.aggressors[w]) <= AGGRESSOR_MS


## Multiplayer Stufe 0 (2026-11-17): alle Agenten (Squads.all_agents); bei mehreren Trupps nur die des Teams dieses Turms.
func _hunts_squad(npc, w, s: Sentry = null) -> bool:
	if _combat._squad == null:
		return false
	var sided: bool = s != null and Squads.is_multi()
	for agent in Squads.all_agents():
		if sided and Squads.team_of(agent) != s.team:
			continue
		if npc.hunts(w, agent):
			return true
	return false


## Täuscht dieser getarnte Agent einen NPC-Turm? Sein Klon gehört zur Fraktion des Besitzers (wie npc_combat.fooled_by).
func _fooled(s: Sentry, agent) -> bool:
	var clone_role = agent.get("clone_role")
	if clone_role == null or String(clone_role) == "" or s.faction == "":
		return false
	return String(Config.FACTION_OF_ROLE.get(String(clone_role), "")) == s.faction


## SPIELERFRAKTION (player_faction.gd): Gehört w zu einer Stadtfraktion, die die Seite des Spielers bekämpft? Als EuroCorp nie.
## Multiplayer Stufe 0 (2026-11-17): side_faction = Fraktion der Spielerseite des Turms (s.side); "" = PlayerFaction.current.
## E4a (2026-11-23), Vertrag e4 5.3: Rückfall "" = PlayerFaction.city_key() (FACTIONS: NEUTRAL; Einzelspieler = current)
func _side_enemy(w, side_faction := "") -> bool:
	var side: String = side_faction if side_faction != "" else PlayerFaction.city_key()
	if side == PlayerFaction.EUROCORP:
		return false
	var faction := _role_faction(w)
	return faction != "" and PlayerFaction.enemies(side).has(faction)


## Multiplayer Stufe 0 (2026-11-17): Team der Spielerseite einer Figur für den IFF – 0 = keine Spielerseite (auch der Psycho beim
## Schießen, combat.is_squad_side), sonst Squads.team_of. Mit einem Trupp 1 oder 0 wie früher das bool squad.
func _side_team(node) -> int:
	if not _combat.is_squad_side(node):
		return 0
	var t := Squads.team_of(node)
	return t if t != 0 else 1


## Multiplayer Stufe 0 (2026-11-17): Gehört node zur Spielerseite DIESES Turms (gleiches Team wie sein Besitzer)? Mit einem Trupp
## für einen Turm der Spielerseite genau combat.is_squad_side(node) wie bisher; für einen NPC-Turm nie.
func _own_side(s: Sentry, node) -> bool:
	if s.team == 0 or not _combat.is_squad_side(node):
		return false
	if not Squads.is_multi():
		return true
	return _side_team(node) == s.team


## Gehört node zu den Leuten des Turms? Spielerseite: Agenten und Gefolge. NPC-Turm: der Besitzer, seine Fraktion und deren Bund
## (Config.ALLIED_FACTIONS), bei Figuren einer Mission deren Seite.
func _friend(s: Sentry, node) -> bool:
	if not is_instance_valid(node):
		return false
	if s.team != 0:
		return _own_side(s, node)
	if node == s.owner_node:
		return true
	if _combat.is_squad_side(node) or s.faction == "":
		return false
	var key := _side_key(node)
	return key == s.faction or (Config.ALLIED_FACTIONS.get(s.faction, []) as Array).has(key)


static func _role_faction(node) -> String:
	if not is_instance_valid(node) or node.get("persuaded_by") != null:
		return ""   # Gefolgsleute gehören keiner Fraktion mehr an
	var role = node.get("role")
	if role == null:
		return ""
	return String(Config.FACTION_OF_ROLE.get(String(role), ""))


## Seite einer Figur für Freund-Feind: die Seite einer Mission ("mission_team") vor der Fraktion.
static func _side_key(node) -> String:
	if is_instance_valid(node) and node.get("persuaded_by") == null and node.has_meta("mission_team"):
		return "mission:%s" % str(node.get_meta("mission_team"))
	return _role_faction(node)


static func _standing(w) -> bool:
	return is_instance_valid(w) and not w.is_dead and not w.is_down and not w.displaced and w.in_vehicle == null


func _target_valid(s: Sentry, node, kind: String) -> bool:
	match kind:
		"walker":
			return _standing(node) and _rank(s, node) > 0 \
				and _head_point(s).distance_to(_target_point(node, kind)) <= float(s.stats.get("range", 18.0)) + 1.5
		"drone":
			var drones = _combat.drones
			return drones != null and is_instance_valid(drones) and drones.alive(node) and not bool(node.asleep)
		"spider":
			var spiders = _combat.spiders
			return spiders != null and is_instance_valid(spiders) and spiders.alive(node) and not bool(node.asleep)
		"sentry":
			return node is Sentry and _armed(node)
	return false


## Freie Linie vom Kopf zum Ziel – derselbe _trace wie der Schuss (mit dem Besitzer als Schützen: Kuppelregeln, eigene Seite).
## Bei Figuren genügt auch ein anderer Feind davor; Kamerad, Passant, Wagen, Wand oder Objekt davor sperren.
func _line_clear(s: Sentry, head: Vector3, node, kind: String, reach: float) -> bool:
	var at := _target_point(node, kind)
	var to := at - head
	var dist := to.length()
	if dist < HIT_RADIUS + 0.1:
		return true
	# Erst außerhalb des eigenen Trefferzylinders beginnen (sonst träfe die Probe den eigenen Turm, falls es den Besitzer nicht mehr gibt)
	var dir := to / dist
	var start := head + dir * (HIT_RADIUS + 0.05)
	var hit: Dictionary = _combat._trace(start, dir, minf(dist + 1.0, reach + 2.0), _shooter(s))
	match kind:
		"walker":
			var w = hit["walker"]
			return w == node or (w != null and _rank(s, w) > 0)
		"drone":
			return hit.get("drone") == node
		"spider":
			return hit.get("spider") == node
		"sentry":
			return hit.get("sentry") == node
	return false


func _target_point(node, kind: String) -> Vector3:
	match kind:
		"walker":
			var tall = node.get("body_height")
			var height := 1.8 if tall == null else float(tall)
			return (node as Node3D).global_position + Vector3.UP * minf(1.15, height * 0.62)
		"drone":
			return _combat.drones.aim_point(node)
		"spider":
			return _combat.spiders.aim_point(node)
		"sentry":
			return _center(node)
	return Vector3.ZERO


func _drop_target(s: Sentry) -> void:
	s.target = null
	s.target_kind = ""
	s.lock = 0.0
	s.lock_sounded = false
	s.shots_left = 0
	s.clear_line = false
	s.blind = 0.0


func _prune(s: Sentry, now: int) -> void:
	for k in s.aggressors.keys():
		if not is_instance_valid(k) or now - int(s.aggressors[k]) > AGGRESSOR_MS:
			s.aggressors.erase(k)
	for k in s.blocked.keys():
		if not is_instance_valid(k) or int(s.blocked[k]) <= now:
			s.blocked.erase(k)


## Treffer an einer Figur (combat.person_hurt/person_killed): Wer einen Freund des Turms trifft, ist für ihn Rang 1.
func _on_hurt(shooter, victim) -> void:
	if _sentries.is_empty() or not is_instance_valid(shooter) or not is_instance_valid(victim) or shooter == victim:
		return
	var now := Time.get_ticks_msec()
	for s: Sentry in _sentries:
		if not _armed(s) or shooter == s.owner_node:
			continue
		if _friend(s, victim) and not _friend(s, shooter):
			s.aggressors[shooter] = now
			s.think = minf(s.think, 0.05)


# ==============================================================================
#  TREFFER AUF DEN TURM (Haken aus combat.gd)
# ==============================================================================

## combat._trace: Trefferzylinder (HIT_RADIUS, HIT_BOTTOM bis HIT_TOP + Teleskop) der Türme der GEGENSEITE des Schützen – die
## eigene Seite schießt hindurch wie durch die eigenen Leute. {"distance", "point", "normal", "sentry"} oder {}.
func trace(from: Vector3, dir: Vector3, max_dist: float, shooter) -> Dictionary:
	var side: int = _side_team(shooter)   # Multiplayer Stufe 0: Team statt bool – Schüsse gehen durch die Türme des EIGENEN Teams
	var best := {}
	var best_t := max_dist
	for s: Sentry in _sentries:
		if s.team == side or s.state == State.WRECK or s.root == null or not is_instance_valid(s.root):
			continue
		var base := s.root.global_position
		var top := base.y + HIT_TOP + s.lift
		var t := _cylinder_hit(from, dir, base, HIT_RADIUS, base.y + HIT_BOTTOM, top, best_t)
		if t < 0.0:
			continue
		best_t = t
		var p := from + dir * t
		var normal := Vector3(p.x - base.x, 0.0, p.z - base.z)
		if p.y >= top - 0.02 or normal.length_squared() < 0.0001:
			normal = Vector3.UP
		else:
			normal = normal.normalized()
		best = {"distance": t, "point": p, "normal": normal, "sentry": s}
	return best


## Eintritt des Strahls in den senkrechten Zylinder (Achse durch base, Radius r, Höhe y0..y1) vor limit, sonst -1.
static func _cylinder_hit(from: Vector3, dir: Vector3, base: Vector3, r: float, y0: float, y1: float, limit: float) -> float:
	var ox := from.x - base.x
	var oz := from.z - base.z
	var a := dir.x * dir.x + dir.z * dir.z
	var t_in := 0.0
	var t_out := limit
	if a < 1e-8:
		if ox * ox + oz * oz > r * r:
			return -1.0
	else:
		var b := 2.0 * (ox * dir.x + oz * dir.z)
		var c := ox * ox + oz * oz - r * r
		var disc := b * b - 4.0 * a * c
		if disc < 0.0:
			return -1.0
		var sq := sqrt(disc)
		t_in = maxf(t_in, (-b - sq) / (2.0 * a))
		t_out = minf(t_out, (-b + sq) / (2.0 * a))
	if absf(dir.y) < 1e-8:
		if from.y < y0 or from.y > y1:
			return -1.0
	else:
		var ta := (y0 - from.y) / dir.y
		var tb := (y1 - from.y) / dir.y
		t_in = maxf(t_in, minf(ta, tb))
		t_out = minf(t_out, maxf(ta, tb))
	if t_in > t_out or t_in >= limit:
		return -1.0
	return t_in


## combat._apply_hit: Schuss, Strahl oder Lanzenschnitt auf einen Turm (Panzer SHOT_ARMOR). Funken und Querschläger höchstens
## alle HIT_FX_MS – die Plasmalanze trifft je Bild.
func damage(target, amount: float, point: Vector3, _dir: Vector3, shooter) -> void:
	var s := target as Sentry
	if s == null or s.state == State.WRECK:
		return
	var now := Time.get_ticks_msec()
	if now - s.hit_fx_ms >= HIT_FX_MS:
		s.hit_fx_ms = now
		Fx.sparks(_combat, point, Color(1.0, 0.8, 0.5), 5, 4.0)
		if randf() < 0.3:
			_sound(String(SND_HIT.pick_random()), point, -6.0, randf_range(0.9, 1.1))
	_hurt(s, amount * (float(GameRules.SENTRY_SHOT_ARMOR) if combat_rules != null and _side_hostile(s, shooter) else SHOT_ARMOR), shooter)   # EIN REGELWERK (E-R) (2026-11-23), P12: Kugeln feindlicher Schützen voll


## combat._blast: Explosion in der Nähe (Abfall zum Rand wie bei Figuren; eine Kuppel schützt wie dort).
func blast(pos: Vector3, radius: float, damage_amount: float, agent) -> void:
	if _sentries.is_empty() or radius <= 0.0:
		return
	for s: Sentry in _sentries.duplicate():
		if s.state == State.WRECK or s.root == null or not is_instance_valid(s.root):
			continue
		var c := _center(s)
		var d := c.distance_to(pos)
		if d > radius + HIT_RADIUS:
			continue
		if _combat.domes != null and _combat.domes.shielded(c, pos):
			continue
		Fx.sparks(_combat, c, Color(1.0, 0.75, 0.4), 8, 5.0)
		_hurt(s, damage_amount * (1.0 - 0.6 * clampf(d / radius, 0.0, 1.0)), agent)


func _hurt(s: Sentry, amount: float, attacker) -> void:
	if amount <= 0.0 or s.state == State.WRECK:
		return
	s.health -= amount
	s.flash = 0.12
	if is_instance_valid(attacker) and attacker != s.owner_node and not _friend(s, attacker):
		s.aggressors[attacker] = Time.get_ticks_msec()
		s.think = minf(s.think, 0.05)
	if s.health <= 0.0:
		_destroy(s, attacker)


# ==============================================================================
#  BILD
# ==============================================================================

func _pose(s: Sentry) -> void:
	SentryModel.pose(s.model, s.fold, s.lift, s.yaw - s.facing, s.pitch)
	var barrels: Array = s.model["barrels"]
	for k in barrels.size():
		(barrels[k] as Node3D).position.z = float(s.recoil[k])


## Auge, LEDs, Augenlicht, Hitze der Rippen, Rückstoß – je Zustand.
func _lights(s: Sentry, delta: float) -> void:
	var eye := 0.0
	var led := LED_IDLE
	var led_glow := 0.0
	match s.state:
		State.DEPLOY:
			if s.t >= T_EYE:
				var k := clampf((s.t - T_EYE) / 0.18, 0.0, 1.0)
				var flicker := 1.0 if fmod(s.t * 37.0, 1.0) > 0.3 else 0.45
				eye = EYE_IDLE * k * flicker
				led_glow = LED_GLOW * k
		State.ACTIVE:
			match s.mode:
				3:
					eye = EYE_FIRE
					led = LED_FIRE
				2:
					eye = EYE_LOCK * (0.85 + 0.15 * sin(_clock * 40.0))
					led = LED_LOCK
				1:
					eye = EYE_LOCK * 0.9
					led = LED_LOCK
				_:
					eye = EYE_IDLE * (0.9 + 0.1 * sin(_clock * 2.6))
			led_glow = LED_GLOW
			if s.life < s.duration * LOW_CHARGE:
				led = LED_LOCK
				led_glow = LED_GLOW if fmod(_clock, 0.6) < 0.35 else 0.0
		State.SHUTDOWN:
			if s.t < FLICKER_TIME and randf() < 0.75 * (1.0 - s.t / FLICKER_TIME):
				eye = EYE_IDLE * 0.8
				led = LED_LOCK
				led_glow = LED_GLOW * 0.7
	s.flash -= delta
	if s.flash > 0.0 and eye > 0.0:
		eye *= 0.3 if fmod(_clock * 40.0, 1.0) > 0.5 else 1.3
	var eye_mat: StandardMaterial3D = s.model["eye_mat"]
	eye_mat.emission_energy_multiplier = eye
	var light: OmniLight3D = s.model["light"]
	if s.state != State.WRECK:
		light.visible = eye > 0.05
		light.light_energy = EYE_LIGHT * eye / EYE_IDLE
	var led_mat: StandardMaterial3D = s.model["led_mat"]
	led_mat.emission = led
	led_mat.emission_energy_multiplier = led_glow
	# Hitze: Rippen glühen nach jedem Schuss nach (dunkelrot -> orange), kühlen langsam ab
	s.heat = maxf(0.0, s.heat - HEAT_COOL * delta)
	var heat_mat: StandardMaterial3D = s.model["heat_mat"]
	if s.state == State.WRECK:
		s.heat = 0.0
	heat_mat.emission = HEAT_DARK.lerp(HEAT_HOT, s.heat)
	heat_mat.emission_energy_multiplier = HEAT_GLOW * pow(s.heat, 1.5)
	for k in 2:
		s.recoil[k] = float(s.recoil[k]) * exp(-RECOIL_RETURN * delta)


## Restladung (nur Aufbau und Betrieb): Ring füllen, die letzten Felder blinken.
func _tick_life(s: Sentry) -> void:
	s.life -= get_process_delta_time()
	var lit := ceili(clampf(s.life / s.duration, 0.0, 1.0) * float(SentryModel.GAUGE_SEGMENTS))
	SentryModel.set_gauge(s.model, lit)
	if lit > 0 and lit <= GAUGE_BLINK:
		(s.model["gauge_lit"] as MeshInstance3D).visible = fmod(_clock, 0.5) < 0.32


## Suchfächer (fan 0..1), Zielstrahl mit Leuchtpunkt (lock_level 0..1) und Zielkreis um die Füße (ring = Radius, < 0 = keiner).
## Ein ImmediateMesh je Turm, jedes Bild neu (wenige Dutzend Punkte), scan_laser.gdshader: COLOR.r = Helligkeit / SCAN_GAIN, .g = Fläche,
## .b = Zufall fürs Flackern, .a = runder Punkt.
func _draw_scan(s: Sentry, fan: float, aim: Vector3, lock_level: float, feet: Vector3, ring: float) -> void:
	var mesh := s.scan_mesh
	mesh.clear_surfaces()
	if fan <= 0.01 and (lock_level <= 0.01 or not aim.is_finite()):
		s.scan.visible = false
		return
	s.scan.visible = true
	var head: Node3D = s.model["pitch"]
	var frame := head.global_transform.basis.orthonormalized()
	var origin: Vector3 = head.global_transform * SentryModel.EYE_POS
	var forward := -frame.z
	var up := frame.y
	var eye := Fx.eye_position if Fx.eye_position.is_finite() else origin + Vector3.UP * 30.0
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	if fan > 0.01:
		var left := origin + forward.rotated(up, FAN_HALF) * FAN_REACH
		var right := origin + forward.rotated(up, -FAN_HALF) * FAN_REACH
		# Fläche: hell an der Quelle (UV.y 1), läuft nach vorn aus (UV.y 0)
		var fill := Color(FAN_FILL * fan / SCAN_GAIN, 1.0, 0.0, 0.0)
		_vertex(mesh, origin, Vector2(0.5, 1.0), fill)
		_vertex(mesh, left, Vector2(0.5, 0.0), fill)
		_vertex(mesh, right, Vector2(0.5, 0.0), fill)
		_line(mesh, origin, left, FAN_EDGE_WIDTH, FAN_EDGE * fan, 0.15, eye)
		_line(mesh, origin, right, FAN_EDGE_WIDTH, FAN_EDGE * fan, 0.65, eye)
		var sweep := origin + forward.rotated(up, FAN_HALF * sin(_clock * FAN_SWEEP)) * FAN_REACH
		_line(mesh, origin, sweep, FAN_EDGE_WIDTH * 0.8, FAN_EDGE * 1.5 * fan, 0.4, eye)
	if lock_level > 0.01 and aim.is_finite():
		_line(mesh, origin, aim, LOCK_WIDTH, LOCK_BEAM * lock_level, 0.8, eye)
		_dot(mesh, aim, LOCK_DOT_SIZE, LOCK_DOT * lock_level, eye)
		if ring > 0.0 and feet.is_finite():
			# drei Bögen kreisen um die Füße und ziehen sich mit der Aufschaltung zusammen
			for k in 3:
				var a0 := _clock * 3.0 + TAU * float(k) / 3.0
				for j in 4:
					var b0 := a0 + RETICLE_ARC * float(j) / 4.0
					var b1 := a0 + RETICLE_ARC * float(j + 1) / 4.0
					_line(mesh, feet + Vector3(cos(b0), 0.0, sin(b0)) * ring, feet + Vector3(cos(b1), 0.0, sin(b1)) * ring,
						0.045, RETICLE * lock_level, 0.2 + 0.1 * float(k), eye)
	mesh.surface_end()


func _clear_scan(s: Sentry) -> void:
	if s.scan_mesh != null:
		s.scan_mesh.clear_surfaces()
	if s.scan != null and is_instance_valid(s.scan):
		s.scan.visible = false


static func _vertex(mesh: ImmediateMesh, pos: Vector3, uv: Vector2, color: Color) -> void:
	mesh.surface_set_color(color)
	mesh.surface_set_uv(uv)
	mesh.surface_add_vertex(pos)


## Dünnes, zur Kamera gedrehtes Band von a nach b (wie scan_laser.gd).
static func _line(mesh: ImmediateMesh, a: Vector3, b: Vector3, width: float, brightness: float, seed_value: float,
		eye: Vector3) -> void:
	var along := b - a
	var across := along.cross(eye - (a + b) * 0.5)
	if across.length_squared() < 1e-10:
		return
	across = across.normalized() * width * 0.5
	var color := Color(brightness / SCAN_GAIN, 0.0, seed_value, 0.0)
	_vertex(mesh, a - across, Vector2(0.0, 0.0), color)
	_vertex(mesh, b - across, Vector2(0.0, 1.0), color)
	_vertex(mesh, b + across, Vector2(1.0, 1.0), color)
	_vertex(mesh, a - across, Vector2(0.0, 0.0), color)
	_vertex(mesh, b + across, Vector2(1.0, 1.0), color)
	_vertex(mesh, a + across, Vector2(1.0, 0.0), color)


## Runder Leuchtpunkt, zur Kamera gedreht.
static func _dot(mesh: ImmediateMesh, pos: Vector3, size: float, brightness: float, eye: Vector3) -> void:
	var forward := (eye - pos).normalized()
	var right := forward.cross(Vector3.UP)
	if right.length_squared() < 1e-8:
		right = Vector3.RIGHT
	right = right.normalized() * size * 0.5
	var up := right.cross(forward).normalized() * size * 0.5
	var color := Color(brightness / SCAN_GAIN, 0.0, 0.0, 1.0)
	_vertex(mesh, pos - right - up, Vector2(0.0, 0.0), color)
	_vertex(mesh, pos + right - up, Vector2(1.0, 0.0), color)
	_vertex(mesh, pos + right + up, Vector2(1.0, 1.0), color)
	_vertex(mesh, pos - right - up, Vector2(0.0, 0.0), color)
	_vertex(mesh, pos + right + up, Vector2(1.0, 1.0), color)
	_vertex(mesh, pos - right + up, Vector2(0.0, 1.0), color)


# ==============================================================================
#  HILFEN
# ==============================================================================

## Noch im Wurf (vor der Landung)? Dann sofort auf den Boden – ein Wrack oder abgeschaltetes Gerät bliebe sonst in der Luft hängen.
static func _snap_down(s: Sentry) -> void:
	if s.state == State.DEPLOY and s.t < T_LAND and s.root != null and is_instance_valid(s.root):
		s.root.global_transform = Transform3D(Basis(Vector3.UP, s.facing), s.ground)


## Arbeitet der Turm (Aufbau oder Betrieb)?
static func _armed(s: Sentry) -> bool:
	return s.state == State.DEPLOY or s.state == State.ACTIVE


## Schritt bit schon erledigt? Setzt ihn dabei (Ton und Effekt laufen so genau einmal).
static func _step(s: Sentry, bit: int) -> bool:
	if (s.done & bit) != 0:
		return true
	s.done |= bit
	return false


## Mitte des Turms (Trefferpunkt für Explosionen, Zielpunkt fremder Türme, Tonquelle).
static func _center(s: Sentry) -> Vector3:
	if s.root == null or not is_instance_valid(s.root):
		return s.ground + Vector3.UP * 0.8
	return s.root.global_position + Vector3.UP * 0.8


## Kopfmitte (Zielen, Linienprobe).
static func _head_point(s: Sentry) -> Vector3:
	return (s.model["pitch"] as Node3D).global_transform * Vector3(0.0, SentryModel.HEAD_Y, 0.0)


static func _eye_point(s: Sentry) -> Vector3:
	return (s.model["pitch"] as Node3D).global_transform * SentryModel.EYE_POS


## Wer schießt, wenn der Turm schießt: der Besitzer (Abschüsse, Fahndung, Fraktionsgroll gehen auf ihn), oder niemand, wenn es
## ihn nicht mehr gibt.
static func _shooter(s: Sentry):
	return s.owner_node if is_instance_valid(s.owner_node) else null


func _npc():
	var npc = _combat.npc_combat
	return npc if npc != null and is_instance_valid(npc) else null


## IFF-Farbe der Seite: Spielerfraktion (EuroCorp cyan, Kirche gold, Unguided violett) bzw. Feindrot.
## Multiplayer Stufe 0 (2026-11-17): side_faction = Fraktion der Spielerseite des Turms; "" = PlayerFaction.current (wie bisher).
static func _side_color(squad: bool, side_faction := "") -> Color:
	return PlayerFaction.color(side_faction if side_faction != "" else PlayerFaction.current) if squad else ENEMY_COLOR


## E4a (2026-11-23), Vertrag e4 5.3: Fraktion für die Turmfarbe – die echte des Besitzers (s.look), sonst wie bisher s.side.
## Einzelspieler: look == side (kein override) → dieselbe Farbe.
static func _look(s: Sentry) -> String:
	return s.look if s.look != "" else s.side


func _sound(path: String, pos: Vector3, volume_db: float, pitch: float) -> void:
	var sfx = _combat._sfx
	if sfx != null:
		sfx.play_file_at(path, pos, 0.05, volume_db, pitch)


## Streuung um dir (wie combat._spread).
static func _spread(dir: Vector3, degrees: float) -> Vector3:
	var r := deg_to_rad(degrees)
	var across := dir.cross(Vector3.UP)
	if across.length_squared() < 0.000001:
		across = Vector3.RIGHT
	return dir.rotated(Vector3.UP, randf_range(-r, r)).rotated(across.normalized(), randf_range(-r, r) * 0.5).normalized()


## Ausklappen mit Überschwinger (wie Tween TRANS_BACK / EASE_OUT): 0 -> 1, kurz über 1 hinaus.
static func _back_out(u: float) -> float:
	const C1 := 1.70158
	const C3 := C1 + 1.0
	var x := u - 1.0
	return 1.0 + C3 * x * x * x + C1 * x * x


# ==============================================================================
#  MULTIPLAYER STUFE 3b (2026-11-18): Cerberus über Netz
# ==============================================================================
## HOST: net_rows (O_SENTRY je Takt für FORMAT), net_snapshot_start (Startpaket); Haken als EINE Zeile in deploy (SENTRY_SPAWN),
## _boot/_start_shutdown/_destroy/_remove (SENTRY_STATE mit Zeit im Zustand, 255 = entfernt) und _fire nach der IFF-Prüfung
## (SENTRY_SHOT).
## MITSPIELER: Türme sind Puppen. _process bleibt aus, der ReplicationClient ruft puppet_pose (Nutzlast: Zustand, Modus, Leben, Kopf,
## Aufschaltung, Hitze) und je Bild puppet_step. Aufbau, Abbau, Wrack und Versinken laufen über DIESELBEN Bildfunktionen wie beim Host
## (_deploying, _shutting, _wrecked; dt × Zeitblase), nur der Betrieb hat ein eigenes Bild (_net_active: Kopf folgt den gemeldeten
## Winkeln, Lichter nach Modus, Suchfächer/Zielstrahl). Keine Zielwahl, kein Treffer, kein Schaden, keine Explosion (EXPLODE kommt
## vom Host). Lage/Drehung des OBJ-Eintrags werden nicht angewandt: die Aufstellung kommt aus SENTRY_SPAWN, die Bewegung des
## Geräts (Wurf, Ausklappen, Versinken) ist reine Animation über s.t.

const NET_O_SENTRY := 3            # NetSnapshot O_SENTRY (net_snapshot.gd, FORMAT)
const NET_PAYLOAD := 8             # state, mode, Leben, Kopf-Gier u16, Neigung s8 ×80, Aufschaltung, Hitze – Kopf 18 B + 8 = 26 B
const NET_GONE := 255              # SENTRY_STATE: entfernt
const NET_HEAD_EASE := 14.0        # Kopf der Puppe folgt den 20-Hz-Winkeln so weich (je Sekunde)
const NET_RESYNC := 0.15           # s: weicht die Aufbau-Uhr mehr ab, wird sie auf die des Hosts gestellt
const NET_FIRE_MS := 350           # nach einem Schuss so lange der helle Zielstrahl (wie während des Feuerstoßes)


## HOST, je Takt (FORMAT): je Turm mit Netz-ID [Art, ID, Aufstellung, Nutzlast].
func net_rows(out: Array) -> void:
	for s: Sentry in _sentries:
		if s.net_id == 0 or s.root == null or not is_instance_valid(s.root):
			continue
		out.append([NET_O_SENTRY, s.net_id, s.root.global_transform, _net_payload(s)])


func _net_payload(s: Sentry) -> PackedByteArray:
	var p := PackedByteArray()
	p.resize(NET_PAYLOAD)
	p[0] = s.state & 0xFF
	p[1] = s.mode & 0xFF
	p[2] = clampi(roundi(s.health / maxf(s.max_health, 0.001) * 255.0), 0, 255)
	p.encode_u16(3, clampi(roundi((wrapf(s.yaw, -PI, PI) + PI) / TAU * 65535.0), 0, 65535))
	p.encode_s8(5, clampi(roundi(s.pitch * 80.0), -127, 127))
	var progress := 0.0
	if s.lock > 0.0:
		var need := RELOCK if Time.get_ticks_msec() - s.locked_ms < RELOCK_MS else float(s.stats.get("lock", LOCK_TIME))
		progress = clampf(s.lock / maxf(need, 0.01), 0.0, 1.0)
	p[6] = roundi(progress * 255.0)
	p[7] = clampi(roundi(s.heat * 255.0), 0, 255)
	return p


## HOST (Startpaket nach dem MANIFEST): SENTRY_SPAWN + SENTRY_STATE aller Türme.
func net_snapshot_start() -> void:
	if net_bus == null:
		return
	for s: Sentry in _sentries:
		if s.net_id == 0 or s.root == null or not is_instance_valid(s.root):
			continue
		net_bus.call("sentry_spawn", s, s.owner_node if is_instance_valid(s.owner_node) else null, "cerberus_iff", s.start, s.ground,
			s.facing, s.side)
		net_bus.call("sentry_state", s.net_id, s.state, s.t, s.ground)


## MITSPIELER (SENTRY_SPAWN): Turm bauen wie deploy, ohne Wurf-Logik (Platz, Deckel, Ziel) – Aufstellung vom Host. d: id, owner
## (Objekt oder ID), weapon, start, ground, facing, faction (Spielerfraktion der Seite, "" = NPC-Besitzer).
func net_spawn(d: Dictionary) -> void:
	if _combat == null:
		return
	var id := int(d.get("id", 0))
	if id == 0:
		return
	var have = NetIds.find(id)
	if have is Sentry and _sentries.has(have):
		return   # schon da (Startpaket doppelt)
	var who = d.get("owner")
	if who is int:
		who = NetIds.find(who)
	var holder: Node3D = null
	if who != null and is_instance_valid(who) and who is Node3D:
		holder = who
	var weapon := str(d.get("weapon", "cerberus_iff"))
	var stats: Dictionary = WeaponStats.of(weapon if WeaponStats.of(weapon).get("kind", "") == "turret" else "cerberus_iff")
	var side := str(d.get("faction", ""))
	var s := Sentry.new()
	s.owner_node = holder
	if holder != null:
		s.team = _side_team(holder)
		s.faction = _side_key(holder)
	else:
		s.team = 1 if side != "" else 0
	s.side = side if s.team != 0 else ""
	if s.side == "" and s.team != 0 and holder != null:
		s.side = Squads.faction_of(holder)
	# E4a (2026-11-23), 5.3: echte Fraktion für die Turmfarbe (Besitzer bekannt), sonst die gemeldete Seite
	s.look = Squads.look_faction_of(holder) if s.team != 0 and holder != null else s.side
	NetIds.assign(s, id)
	s.stats = stats
	var color: Color = stats.get("color", Color(1.0, 0.2, 0.25))
	s.color = color
	s.model = SentryModel.build(_combat._materials, _side_color(s.team != 0, _look(s)), color)
	s.root = s.model["root"]
	s.root.top_level = true
	add_child(s.root)
	s.facing = float(d.get("facing", 0.0))
	var start = d.get("start")
	var ground = d.get("ground")
	s.ground = ground if ground is Vector3 else Vector3.ZERO
	s.start = start if start is Vector3 else s.ground + Vector3.UP * HAND_HEIGHT
	s.root.global_transform = Transform3D(Basis(Vector3.UP, s.facing), s.start)
	s.yaw = s.facing
	s.sweep_center = s.facing
	s.pitch = FOLD_PITCH
	s.fold = SentryModel.LEG_FOLD
	s.duration = float(GameRules.SENTRY_LIFE_S)   # EIN REGELWERK (E-R) (2026-11-23), G2: wie deploy (Ladungsring der Puppe)
	s.life = s.duration
	s.max_health = maxf(float(stats.get("health", 150.0)), 1.0)
	s.health = s.max_health
	s.net_yaw = s.facing
	s.net_pitch = IDLE_PITCH
	_build_scan(s)
	_pose(s)
	SentryModel.set_gauge(s.model, SentryModel.GAUGE_SEGMENTS)
	_sentries.append(s)


## MITSPIELER (SENTRY_STATE): Zustand und Zeit im Zustand vom Host. DEPLOY = Aufbau-Uhr nachstellen (beim Auge-an), ACTIVE = fertig
## dastehen (Startpaket), SHUTDOWN/WRECK = Abbau- bzw. Wrackbild, 255 = weg. quiet: außerhalb Sicht – ohne Ton/Funken/Feuer.
func net_state(id, state: int, t: float, quiet := false) -> void:
	var s := _net_sentry(id)
	if s == null:
		return
	if state == NET_GONE:
		_remove(s)
		return
	match state:
		State.DEPLOY:
			if s.state == State.DEPLOY and absf(s.t - t) > NET_RESYNC:
				s.t = t
				_net_skip_deploy(s)
		State.ACTIVE:
			if s.state == State.DEPLOY:
				_net_ready(s)
			if s.state == State.ACTIVE:
				s.t = t
		State.SHUTDOWN:
			if s.state == State.DEPLOY or s.state == State.ACTIVE:
				_net_shutdown(s, quiet)
			if s.state == State.SHUTDOWN and t > s.t + NET_RESYNC:
				s.t = t
				_net_skip_shutdown(s)
		State.WRECK:
			if s.state != State.WRECK:
				_net_destroy(s, quiet)
			if t > s.t + NET_RESYNC:
				s.t = t   # _wrecked rechnet das Zusammenfallen aus s.t: springt gleich in die Lage


## MITSPIELER (SENTRY_SHOT): Schussbild wie _fire – Strahl, Mündungsfeuer, Blitz, Funken bzw. Verschlucken, Rußfleck, Ton, Rückstoß.
## Kein _apply_hit, kein Durchschlag, kein Stoß (Treffer kommen als HIT/DEATH vom Host).
func net_shot(id, barrel: int, end: Vector3, flags: int) -> void:
	var s := _net_sentry(id)
	if s == null or s.root == null or not is_instance_valid(s.root) or _combat == null:
		return
	var muzzles: Array = s.model["muzzles"]
	if muzzles.is_empty():
		return
	var b := clampi(barrel, 0, muzzles.size() - 1)
	var muzzle: Vector3 = (muzzles[b] as Node3D).global_position
	var dir := end - muzzle
	dir = dir.normalized() if dir.length_squared() > 0.000001 else -s.root.global_basis.z
	var color := s.color
	_combat._shot_beam(_combat, muzzle, {"point": end}, color, BEAM_WIDTH, BEAM_LIFE)
	Fx.muzzle_flash(_combat, muzzle, dir, color, FLASH_SIZE)
	Fx.flash(_combat, muzzle + dir * 0.25, color, 2.4, 3.5, 0.08)
	if (flags & 2) != 0:
		if _combat.holes != null and _combat.holes.has_method("swallowed_at"):
			_combat.holes.swallowed_at(end)
	elif (flags & 4) != 0:
		Fx.sparks(_combat, end, color, 7, 4.5)
	if (flags & 1) != 0:
		Marks.scorch_mark(_combat, end, -dir, 0.22)
	_sound(SND_SHOT, muzzle, -7.0, randf_range(1.12, 1.3))
	s.recoil[b] = RECOIL
	s.barrel = 1 - b
	s.net_aim = clampf(muzzle.distance_to(end), 1.0, 40.0)
	s.net_shot_ms = Time.get_ticks_msec()
	if s.state == State.ACTIVE:
		s.mode = 3


## MITSPIELER, je Bild und Turm (FORMAT ruft puppet_pose(obj, pos, rot, payload); auch puppet_pose(obj, payload) geht): nur die
## Nutzlast zählt (siehe Abschnittskopf). SHUTDOWN/WRECK in der Nutzlast ohne Ereignis -> Bild hier beginnen (Ersatzweg).
func puppet_pose(obj, pos = null, _rot = null, payload = null) -> void:
	var s := _net_sentry(obj)
	if s == null:
		return
	var data = payload if payload is PackedByteArray else pos
	if not (data is PackedByteArray) or (data as PackedByteArray).size() < NET_PAYLOAD:
		return
	var p: PackedByteArray = data
	var st := int(p[0])
	if (st == State.SHUTDOWN or st == State.WRECK) and _armed(s):
		if st == State.WRECK:
			_net_destroy(s, false)
		else:
			_net_shutdown(s, false)
	if s.state == State.ACTIVE:
		s.mode = int(p[1])
	s.health = float(p[2]) / 255.0 * s.max_health
	s.net_yaw = float(p.decode_u16(3)) / 65535.0 * TAU - PI
	s.net_pitch = float(p.decode_s8(5)) / 80.0
	s.net_lock = float(p[6]) / 255.0
	if s.state != State.WRECK:
		s.heat = float(p[7]) / 255.0


## MITSPIELER, je Bild einmal: Bild aller Türme, in der Zeitblase verlangsamt wie beim Host (dt × warp_at).
func puppet_step(delta: float) -> void:
	if _sentries.is_empty():
		return
	_clock += delta
	var bubbles = _combat.bubbles if _combat != null else null
	for s: Sentry in _sentries.duplicate():
		if s.root == null or not is_instance_valid(s.root):
			_sentries.erase(s)
			continue
		var dt := delta
		if bubbles != null and bubbles.has_bubbles():
			dt *= float(bubbles.warp_at(_center(s)))
		s.t += dt
		match s.state:
			State.DEPLOY:
				_deploying(s, dt)
			State.ACTIVE:
				_net_active(s, dt)
			State.SHUTDOWN:
				_shutting(s, dt)
			State.WRECK:
				_wrecked(s, dt)


## Betrieb der Puppe: Kopf weich auf die gemeldeten Winkel, Lichter nach Modus, Suchfächer (sucht) bzw. Zielstrahl (schaltet auf,
## feuert) in Kopfrichtung – Länge vom letzten Schuss, der Zielkreis liegt auf Höhe der Aufstellung.
func _net_active(s: Sentry, delta: float) -> void:
	_tick_life(s)
	var k := minf(1.0, NET_HEAD_EASE * delta)
	s.yaw = wrapf(s.yaw + angle_difference(s.yaw, s.net_yaw) * k, -PI, PI)
	s.pitch = lerpf(s.pitch, s.net_pitch, k)
	_pose(s)
	var lock_level := 0.0
	var ring := -1.0
	var aim := Vector3.INF
	var feet := Vector3.INF
	if s.mode >= 1:
		var head := (s.model["pitch"] as Node3D).global_transform
		aim = head * SentryModel.EYE_POS - head.basis.z.normalized() * s.net_aim
	match s.mode:
		2:
			if not s.lock_sounded:
				s.lock_sounded = true
				_sound(SND_LOCK, _head_point(s), -9.0, 1.5)
			lock_level = (0.55 + 0.45 * s.net_lock) * (0.75 + 0.25 * sin(_clock * 38.0))
			ring = lerpf(1.0, 0.55, s.net_lock)
			feet = Vector3(aim.x, s.ground.y + 0.06, aim.z)
		3:
			lock_level = 0.5 if Time.get_ticks_msec() - s.net_shot_ms < NET_FIRE_MS else 0.22
		0:
			s.lock_sounded = false
	var fan := clampf(s.t / 0.5, 0.0, 1.0) if s.mode == 0 else 0.0
	_damaged(s, delta)
	_lights(s, delta)
	_pose(s)
	_draw_scan(s, fan, aim, lock_level, feet, ring)


func _net_sentry(obj) -> Sentry:
	if obj is int:
		obj = NetIds.find(obj)
	return obj as Sentry if obj is Sentry else null


## Aufbau-Uhr nachgestellt: Schritte, deren Zeit schon lange vorbei ist, nicht noch einmal mit Ton/Staub abspielen.
static func _net_skip_deploy(s: Sentry) -> void:
	if s.t >= T_LAND + 0.2:
		s.done |= 1
	if s.t >= T_LAND + T_UNFOLD + 0.2:
		s.done |= 2
	if s.t >= T_MAST + 0.2:
		s.done |= 4
	if s.t >= T_EYE + 0.2:
		s.done |= 8


## Fertig aufgebaut dastehen (Startpaket: der Turm stand beim Host schon) – ohne Wurf, Ton und Staub.
func _net_ready(s: Sentry) -> void:
	s.root.global_transform = Transform3D(Basis(Vector3.UP, s.facing), s.ground)
	s.done = 1 | 2 | 4 | 8
	s.fold = 0.0
	s.lift = SentryModel.LIFT_UP
	s.pitch = IDLE_PITCH
	s.yaw = s.facing
	s.state = State.ACTIVE
	s.t = 0.0
	s.sweep = 0.0
	_pose(s)


## Abschalten wie _start_shutdown (ohne Haken), quiet ohne Ton.
func _net_shutdown(s: Sentry, quiet: bool) -> void:
	_snap_down(s)
	s.state = State.SHUTDOWN
	s.t = 0.0
	s.done = 0
	s.pitch_speed = 0.0
	s.life = 0.0
	_drop_target(s)
	_clear_scan(s)
	SentryModel.set_gauge(s.model, 0)
	if not quiet:
		_sound(SND_DOWN, _center(s), -5.0, 0.6)


## Abbau-Uhr nachgestellt (Startpaket, spätes Ereignis): Funken der vergangenen Schritte übergehen, Streifen schon dunkel, Kopf
## gesackt.
func _net_skip_shutdown(s: Sentry) -> void:
	for k in SHUTDOWN_SPARKS.size():
		if s.t >= float(SHUTDOWN_SPARKS[k]) + 0.2:
			s.done |= 1 << k
	if s.t >= FLICKER_TIME and not _step(s, 16):
		var stripes: MeshInstance3D = s.model["stripes"]
		stripes.material_override = _combat._materials.emissive(_side_color(s.team != 0, _look(s)).darkened(0.5), 0.25)
	if s.t >= 1.5:
		s.pitch = SLUMP_PITCH
		s.lift = minf(s.lift, maxf(SentryModel.LIFT_UP * 0.3, s.lift - (s.t - 0.25) * 0.35))


## Zerstört wie _destroy, OHNE die Explosion (EXPLODE kommt vom Host); quiet ohne Funken, Blitz und Feuer.
func _net_destroy(s: Sentry, quiet: bool) -> void:
	if s.state == State.WRECK:
		return
	_snap_down(s)
	var center := _center(s)
	s.state = State.WRECK
	s.t = 0.0
	s.done = 0
	s.life = 0.0
	_drop_target(s)
	_clear_scan(s)
	SentryModel.char_model(s.model, _combat._materials)
	s.wreck_leg = randi() % SentryModel.LEG_ANGLES.size()
	s.wreck_yaw = s.yaw + randf_range(-0.9, 0.9)
	s.wreck_from = {"fold": s.fold, "lift": s.lift, "pitch": s.pitch, "yaw": s.yaw}
	if s.smoke == null or not is_instance_valid(s.smoke):
		s.smoke = Fx.smoke_plume(s.root, Vector3(0.0, 0.9, 0.0), 0.35, SMOKE_COLOR, true)
	if quiet:
		return
	Fx.sparks(_combat, center + Vector3.UP * 0.3, Color(1.0, 0.75, 0.4), 28, 7.0)
	Fx.flash(_combat, center + Vector3.UP * 0.5, Color(1.0, 0.55, 0.25), 9.0, 7.0, 0.45)
	Fx.fire(_combat, s.ground + Vector3.UP * 0.5, 0.3, WRECK_FIRE, false)


# ==============================================================================
#  EIN REGELWERK (E-R) (2026-11-23): SEITEN, ION MINE, MINIKARTE (vorher „CERBERUS IM VERSUS“, Versus 0.9 (E1) 2026-11-22)
# ==============================================================================
## _side_hostile nur mit combat_rules (Paarregel P12, damage); ion_disable/_ion_offline in JEDEM Spiel (G3, combat._ion_pulse);
## vs_marks von ANZEIGE (minimap, beide Rollen). Der Versus-Deckel „1 Turm je Spieler“ (_vs_make_room) ist in _make_room
## aufgegangen (Stufe 2: Anteil je Seite).

## Ist der Schütze ein Feind dieses Turms (Spielerseite eines anderen Teams)? Dann Panzer SENTRY_SHOT_ARMOR statt SHOT_ARMOR.
func _side_hostile(s: Sentry, shooter) -> bool:
	if s.team == 0 or shooter == null or not is_instance_valid(shooter):
		return false
	var t := _side_team(shooter)
	return t != 0 and t != s.team


## ION MINE (combat._ion_pulse, jedes Spiel): Türme in radius (+ Trefferradius) sind seconds lang lahm – jeder Turm, auch der
## eigene (G3) – wie SHUTDOWN, aber ohne Abbau; die Laufzeit läuft weiter (_tick_life in _active vor dem Haken).
func ion_disable(pos: Vector3, radius: float, seconds: float) -> void:
	if _sentries.is_empty():
		return
	var now := Time.get_ticks_msec()
	var until := now + int(seconds * 1000.0)
	# Abgelaufene Einträge (auch abgebauter oder entfernter Türme) fallen hier heraus – so wird _ion_off wieder leer
	for key in _ion_off.keys():
		if now >= int(_ion_off[key]):
			_ion_off.erase(key)
	for s: Sentry in _sentries:
		if not _armed(s) or s.root == null or not is_instance_valid(s.root):
			continue
		if _center(s).distance_to(pos) <= radius + HIT_RADIUS:
			_ion_off[s.get_instance_id()] = maxi(int(_ion_off.get(s.get_instance_id(), 0)), until)


## In _active: lahmgelegt? Dann kein Ziel, kein Schuss, kein Suchfächer, Auge und LEDs aus, Kopf hängt. true = Bild erledigt.
## Ohne Ion Mine (leeres _ion_off) sofort false – kostet je Turm und Bild nur diese Abfrage.
func _ion_offline(s: Sentry, delta: float) -> bool:
	if _ion_off.is_empty():
		return false
	var key := s.get_instance_id()
	if not _ion_off.has(key):
		return false
	if Time.get_ticks_msec() >= int(_ion_off[key]):
		_ion_off.erase(key)
		return false
	if s.target != null:
		_drop_target(s)
	s.mode = 0
	s.lock = 0.0
	s.shots_left = 0
	_clear_scan(s)
	s.pitch = maxf(SLUMP_PITCH, s.pitch - delta * 1.5)
	(s.model["eye_mat"] as StandardMaterial3D).emission_energy_multiplier = 0.0
	(s.model["led_mat"] as StandardMaterial3D).emission_energy_multiplier = 0.0
	(s.model["light"] as OmniLight3D).visible = false
	_damaged(s, delta)
	_pose(s)
	return true


## A5 (ANZEIGE, minimap 1 Hz, BEIDE Rollen): je arbeitendem Turm, dessen Besitzer dem Betrachter feindlich ist, {"pos", "player"}.
func vs_marks(out: Array, viewer_player: int) -> void:
	if _sentries.is_empty():
		return
	var sq = Squads.squad_of_player(viewer_player)
	var viewer_team := int(sq.team) if sq != null else viewer_player
	for s: Sentry in _sentries:
		if not _armed(s) or s.root == null or not is_instance_valid(s.root):
			continue
		var owner_ok := is_instance_valid(s.owner_node)
		var team := _side_team(s.owner_node) if owner_ok else s.team
		if team == 0 or team == viewer_team:
			continue
		out.append({"pos": _center(s), "player": Squads.player_of(s.owner_node) if owner_ok else 0})
