extends Node3D
## weapon_drops.gd – Waffen, die in der Welt liegen: abgelegt, gefallen oder versteckt.
##
## WOHER SIE KOMMEN:
##   - Ein Agent legt seine Waffe ab (Waffenauswahl: ABLEGEN). Er steht danach unbewaffnet da.
##   - Ein Agent hebt eine andere auf: Die alte fällt an derselben Stelle zu Boden, nichts geht verloren.
##   - Eine bewaffnete Figur STIRBT und lässt ihre Waffe fallen. Aufgesammelt wird sie wie jede andere.
##   - Die Stadt legt welche aus (place(), siehe die Verstecke in main.gd).
##
## WARUM NICHT SOFORT BEIM TOD: Das Signal `died` feuert, BEVOR die Leiche liegt – knock_down schiebt sie
## noch bis zu 1,2 m weiter und kippt sie, und ein Posten vom Dach fällt danach noch über 20 m herunter.
## Wer im Signal ablegt, legt daneben oder in die Luft. Darum dieselbe Lösung wie bei der Blutlache
## (combat._on_walker_died): DROP_DELAY warten, dann den dann aktuellen Platz nehmen und auf den Boden setzen.
##
## WARUM EIN EIGENER KNOTEN UND NICHT DIE WAFFE DER LEICHE: crowd_spawner gibt den ganzen Teilbaum der
## Leiche nach Config.REPOP_CORPSE_TIME frei – samt ihrem Waffenmodell. Ein umgehängtes Modell verschwände
## mit ihr. Die abgelegte Waffe ist deshalb ein frisch gebautes Modell, das uns gehört.
##
## AUFHEBEN geht über die Maus: Die Zielanzeige nimmt Drops in ihre Trefferliste auf (target_info._pick),
## der Zeiger wird zum Aufheb-Sinnbild, und der Linksklick schickt den nächsten ausgewählten Agenten hin.
## Er hebt auf, sobald er da ist (REACH) – kein Extraklick.
##
## KOSTEN: Kein Prozess je Drop. Die Liste ist gedeckelt (MAX_DROPS, ältester fliegt raus – Vorbild
## marks.gd), das Einsammeln läuft nur für Agenten mit Auftrag, und das Leuchten ist ein Material ohne Licht.
##
## GEFOLGSLEUTE (seit 2026-09-25): Bekehrte ohne brauchbare Waffe suchen sich selbst eine (followers.gd). Hier
## stehen nur die Bausteine dafür – die Suche (nearest_loose), die Reservierung (claim/unclaim, Drop.claimed_by)
## und das Aufheben (take_for_follower). Laufen lässt sie der Manager, im eigenen gestaffelten Takt. Waffenlager
## der Zentralen (fixed) sind für sie tabu: Das schwere Gerät dort ist eine Entscheidung des SPIELERS, und ein
## Trupp, der an einer Zentrale vorbeigeht, würde sie sonst von selbst leer räumen. Der Spieler geht immer vor:
## Ein Aufheb-Klick hebt die Reservierung eines Gefolgsmanns auf, und was ein Agent holen soll, reserviert keiner.
##
## MISSIONSGEGENSTÄNDE (Koffer & Co., cargo.gd – Nutzer 2026-10-12: „in einer Mission muss ich einen Koffer aus einer Zentrale
## stehlen und zu einem Punkt bringen“) liegen hier als ganz normaler Drop mit cargo = true: dieselbe Maus, derselbe Zeiger,
## derselbe Gang zum Aufheben. Statt in Ausrüstung oder Hand wandert er in agent.cargo (linke Hand, siehe agent.gd); abgelegt
## wird über die Agentenkachel (drop_cargo), beim Tod fällt er mit heraus (spill). Der Tag (Drop.tag = items[].id der Mission)
## geht bei jedem Wechsel mit – so findet die Mission IHREN Koffer wieder (find_tag, carrier_of). Ein Gegenstand der Mission
## darf nie einfach verschwinden: Was kept() ist, verdrängt die Obergrenze nicht, holt die Müllabfuhr nicht und nimmt kein
## Gefolgsmann; fällt er aus der Welt, kommt er an seine letzte Ruhestelle zurück (_sync_bodies). Nur take() und das REMOVE
## der Mission nehmen ihn aus der Liste.

signal picked_up(agent, weapon_id: String)
## Dieselbe Übergabe wie picked_up, aber mit dem Stück selbst – die Mission (mission_runner.gd) will wissen, WELCHE
## liegende Waffe ein Agent genommen hat, nicht nur welche Art.
signal drop_taken(agent, drop)
signal dropped(weapon_id: String, position: Vector3)
## Eine BOMBE (BOMBS) ist beim Tod ihres Trägers herausgefallen – combat.gd schaltet sie scharf (combat._on_bomb_spilled).
## Ohne Empfänger (Testszene ohne combat) bleibt sie eine gewöhnliche liegende Waffe.
signal bomb_spilled(drop, person)

const Config = preload("res://scripts/config.gd")
const Probe = preload("res://scripts/util/perf_probe.gd")   # Stoppuhr der Messläufe (SW2_AI_PROF=1), sonst stumm
const MeshFactory = preload("res://scripts/util/mesh_factory.gd")
const WeaponModel = preload("res://scripts/characters/weapon_model.gd")
const WeaponStats = preload("res://scripts/combat/weapon_stats.gd")
const Weapons = preload("res://scripts/data/weapons.gd")
const Cargo = preload("res://scripts/data/cargo.gd")
const Terrain = preload("res://scripts/world/terrain.gd")
const Walker = preload("res://scripts/characters/walker.gd")   # Walker.interiors: Etage des Agenten (_walk_target)
const NetIds = preload("res://scripts/net/net_ids.gd")    # Multiplayer Stufe 0 (2026-11-17): Netz-ID je liegendem Stück
const Modes = preload("res://scripts/data/modes.gd")      # EIN REGELWERK (E-R) (2026-11-23): Lager (M9) und Tragegrenze (M8) je Modus
const Squads = preload("res://scripts/net/squads.gd")     # Multiplayer Stufe 0: alle Spieler-Agenten (Register)

## Waffenlager der Zentralen belegen davon bis zu 52 dauerhaft (sie sind fixed und werden nie verdrängt) –
## für alles, was im Gefecht liegen bleibt, muss trotzdem Platz sein.
## Liegende Waffen sind seit 2026-09-24 PHYSIKKÖRPER (RigidBody3D, Jolt): Sie fallen aus der Hand, rutschen,
## werden von Schüssen und Explosionen weggeschleudert (gore.gd) und bleiben Physik – schlafend kostet ein
## Körper nichts. Beim Tod fällt das GANZE Inventar (Agenten: alles aus ihrem Raster samt Gürtel – bis zu gut zwanzig
## Stücke; Passanten: ihre eine Waffe), darum der höhere Deckel.
const MAX_DROPS := 240
const BODY_MASS := 3.0
const BODY_LINEAR_DAMP := 0.6
const BODY_ANGULAR_DAMP := 2.5
const BODY_GRAVITY := 1.5        # wie Ragdolls und Trümmer (props.GRAVITY 22): 9,8 wirkte schwerelos
const SPILL_DELAY := 0.25        # so lange nach dem Tod, bis das Inventar aus der Hand fällt
const BLAST_SPILL_MS := 1500     # so lange nach einem Explosionstreffer fliegen die Waffen mit der Druckwelle (Agenten: 0,5-s-Takt)
const SPILL_SPEED := Vector2(1.5, 3.5)   # waagerechte Streuung je Stück
const SPILL_UP := Vector2(1.0, 2.2)
const DROP_DELAY := 0.9        # so lange nach dem Tod, bis die Leiche liegt und die Waffe fällt
const LIE_HEIGHT := 0.10       # Höhe über dem Boden, auf der eine Waffe liegt
## So nah muss ein Agent heran, um aufzuheben. Früher 1,8 m – mit der Hocke (die Hand erreicht den Boden gut
## einen halben Meter vor den Füßen) sprang die Waffe ihm dann über bis zu 1,5 m in die Hand. Die Navigation
## endet ohnehin ~0,4 m vor dem Punkt; wer nicht so nah kommt, greift über REACH_STUCK zu.
const REACH := 0.8
## Eine Waffe kann auf der Fahrbahn oder halb unter einer Leiche liegen – dorthin führt kein
## Gehweg. Steht der Agent so nah, wie die Navigation ihn lässt, und kommt nicht weiter, greift er
## trotzdem zu. Ohne das blieb er in Messungen bei 3,3 m stehen und hob nie auf.
const REACH_STUCK := 4.5
## …aber nur im selben Höhenband (Etage): mehr als das ist die Decke dazwischen.
const STUCK_BAND := 1.6
## So weit ist die Hocke fortgeschritten, wenn die Hand unten ist – genau dann wechselt die
## Waffe den Besitzer und der Sound spielt. Vorher sähe es aus, als flöge sie von selbst.
## Die Hand ist von walker.SQUAT_DOWN (0,45) bis PLACE_TIME − SQUAT_UP (0,75) am Boden.
const REACH_DOWN := 0.5
## Zuschläge bei der Frage, WER aufhebt (siehe _pick_agent). Größer als jeder Abstand innerhalb eines Trupps.
const UNARMED_BONUS := 40.0        # der Unbewaffnete geht vor
const SAME_WEAPON_PENALTY := 60.0  # wer sie schon trägt, nur wenn sonst niemand kann
## ZWEITSTÜCKE UND STRG+KLICK (Nutzer 2026-10-12: „ich kann nun auch Waffen aufheben, die ich schon habe, bis mein Inventar voll
## ist“ + „mit Strg+Klick auf die am Boden liegende Waffe wird die Munition zu meiner bestehenden Waffe addiert“):
##   Klick      – die Waffe kommt ins Raster. Trägt er dieselbe Art schon (mit Feld), wird sie ein ZWEITSTÜCK (agent.add_spare): eigenes
##                Feld, eigene Munition, eigener Tag. Kein Platz = NO_ROOM_TEXT, wie bei jeder anderen Waffe.
##   Strg+Klick – nur die Munition wandert in seine Waffe derselben Art (der alte Weg), die Waffe am Boden verschwindet; Platz braucht
##                er dafür keinen. Gehen nur Agenten, die die Art tragen – trägt sie keiner, wird es ein gewöhnliches Aufheben. Eine
##                Missionswaffe (Tag) wird nie eingeschmolzen, sie kommt immer als Stück ins Raster.
const AMMO_TEXT := "%s  +%d AMMO"
const FREE_HAND_BONUS := 40.0      # Koffer: wer noch keinen trägt, geht vor (die linke Hand ist frei)
## INVENTAR VOLL (Raster wie bei Diablo 2, inventory.gd – Nutzer 2026-10-12): Dann wird nichts aufgehoben – kein Gang hin, kein
## Bücken, nur diese Meldung. Orange: kein Alarm (rot), aber auch keine gewöhnliche Fundmeldung (GLOW_COLOR).
const NO_ROOM_TEXT := "NO ROOM IN INVENTORY"
const NO_ROOM_COLOR := Color(1.0, 0.6, 0.15)
## WAFFEN MIT TAG (Missionsgegenstand, mission_runner._place_item): Eine Waffe hat am Agenten keinen eigenen Eintrag, nur
## ihre Kennung in loadout/ammo. Der Tag wartet darum hier als Meta {Waffen-ID: Tag} am Träger und geht beim Ablegen,
## Herausschlagen und Fallenlassen zurück an den neuen Drop (_tag_in / _tag_out).
const TAG_META := "weapon_tags"
const WALK_TIMEOUT := 20.0     # kommt er nicht hin, wird der Auftrag verworfen
const PICK_RADIUS := 1.0       # Trefferradius des Mauszeigers (Figuren: 1,1)
## Markierung unter der Waffe: ein dünner Leuchtring, KEINE Fläche. Die erste Fassung war ein 70 cm
## großes leuchtendes Quadrat – auf dem Asphalt sah das aus wie ein blauer Teppich unter der Waffe.
const GLOW_RING := false       # Leuchtring unter liegenden Waffen (vom Nutzer abgeschaltet, 2026-09-25)
const GLOW_INNER := 0.30       # Innenradius des Rings
## Außenradius: 4,5 cm Strich. Die früheren 6 cm waren im halb aufgelösten Bild knapp ein Pixel; seit die Welt
## in echten Fensterpixeln rendert (pixel_viewport._fit_native), sind es gut zwei – "zu stark" (2026-09-25).
const GLOW_OUTER := 0.345
const GLOW_COLOR := Color(0.45, 0.95, 1.0)
const GLOW_ENERGY := 0.8       # vorher 1,4 ("etwas weniger")
const NPC_DROP_SHARE := Vector2(0.25, 0.7)  # so viel Munition ist in der Waffe eines Gefallenen noch drin
## BOMBEN (Nutzer 2026-10-19: „Wenn jemand stirbt und eine Bombe fallen lässt, auch aus dem Inventar, dann ist die Bombe direkt
## scharf und piept. Wenn jemand auf Bomben schießt, egal ob aktiv oder nicht, dann explodiert die.“): High Explosive und Ion Mine,
## die Zeitbomben aus combat._place_charge. Die Atomgranate gehört bewusst NICHT dazu – sonst würde jeder tote Milizionär und jeder
## Streifschuss ins Kasernenlager (CACHES "militia") einen Atompilz auslösen.
##   Beim Tod (spill) fällt jede Bombe mit Munition wie bisher als Physikkörper aus der Hand – und combat macht sie über bomb_spilled
##   sofort zur scharfen Ladung (Warnton, Zünder stats "fuse"), die dem Körper folgt.
##   Liegt eine Bombe ungezündet herum (abgelegt, aus der Hand geschlagen, Lager einer Zentrale), steht sie in `bombs`:
##   combat._trace hat für sie dieselbe Trefferkugel wie für gelegte Ladungen – wer sie trifft, zündet sie; Explosion und
##   Flammenstrahl in der Nähe ebenso (combat._chain_charges, _flame_charges).
##   Missionswaffen (Tag) bleiben außen vor: Ein Gegenstand der Mission darf nie einfach verschwinden (Kopf, kept()).
## REMOTE EXPLOSIVE (2026-10-19, remote_bombs.gd) gehört dazu, aber nur als BESCHIESSBARE liegende Bombe: Sie hat keinen Zeitzünder –
## beim Tod fällt sie lose und unscharf heraus (combat._on_bomb_spilled lässt sie liegen), Schuss, Explosion und Flamme zünden sie.
const BOMBS := ["high_explosive", "ion_mine", "remote_explosive"]

## WAFFENLAGER DER ZENTRALEN. Das schwere Gerät steht nicht auf der Straße (crowd_spawner.ARSENAL) – wer es
## will, holt es dort, wo es hingehört, und das heißt: an der Tür einer Fraktionszentrale vorbei, an der
## ein Trupp Wache steht. Genau das macht den Raketenwerfer zu einer Entscheidung und nicht zu einem Fund.
## JEDE FRAKTION IHR EIGENES ARSENAL (Nutzer 2026-10-19: „Militär: schwere Waffen wie Atombomben usw., Punks Maschinenpistolen
## und Bomben – überleg dir was“). Wer eine Zentrale ausräumt, soll vorher wissen, was er dort findet – darum je Fraktion ein
## klares Thema statt einer Mischung. Die Reihenfolge zählt: Das Erste liegt am weitesten hinten (_stock_inside), das Beste also
## dort, wo man am tiefsten hinein muss.
##   Kaserne:    das schwerste Gerät – Atomgranaten, Satellitenschlag, Raketenwerfer, Minigun, Scharfschützengewehr,
##               Wachroboter (Cerberus IFF) und Sprengladungen
##   Versteck:   Maschinenpistolen und Bomben – Haftbomben mit Fernzünder (Remote Explosive, ganz hinten; Nutzer 2026-10-19: „auch
##               in den HQs von Punks“), Uzis, Sprengladungen, Ionenminen, Sprengdraht und ein selbstgebauter Flammenwerfer
##   Syndikat:   teure, saubere Technik und Spionage – Gravitonkanone, Pulslaser, Repulsor, Clone Shields, Displacertron,
##               Chromotap, Auto-Medikits
##   Tempel:     Energiewaffen und Bekehrung – Plasmalanzen, Elektronenkeulen, Psychogas, Persuadertron 2, Stasisfeld
##   Polizei:    Dienstwaffen zum Festnehmen – Uzis, eine Minigun, Betäubungsgas, Stacheldraht, Stasisfeld, Disrupter
##               (gegen Bekehrte), Medikits
## IN DER ZENTRALE, NICHT DAVOR (Nutzer 2026-10-19: „Waffen sollen in den HQs gelagert sein, nicht davor“): Bis dahin lagen die
## Lager in zwei Reihen 2,2 m vor der Haustür auf dem Gehweg – wer vorbeilief, sah das Arsenal und nahm es mit. Jetzt liegen sie
## im ERDGESCHOSS, beieinander im hintersten Teil der Halle (weit weg von der Tür): Wer sie will, muss hinein, an den Wachen vorbei.
## Ausgelegt wird erst, wenn das Erdgeschoss steht – gebaut wird es beim ersten Betreten oder für das Gitter unter der Maus
## (floor_life.peek); vorher kennt niemand die Möbel, und ein Lager unter einer Schreibtischplatte wäre von oben unsichtbar.
## Die Plätze kommen deshalb aus building_interiors.free_spots (außerhalb jeder Stellfläche, nicht vor Tür und Aufzug), still
## (kein Fallgeräusch, der Agent steht ja gerade in der Tür).
const CACHES := {
	"militia": ["nuclear_grenade", "nuclear_grenade", "satelite_rain", "launcher", "launcher", "minigun", "minigun",
		"long_range_rifle", "cerberus_iff", "high_explosive", "high_explosive"],
	"unguided": ["remote_explosive", "remote_explosive", "high_explosive", "high_explosive", "high_explosive", "ion_mine", "ion_mine",
		"trigger_wire", "uzi", "uzi", "uzi", "uzi", "flamer"],
	"syndicate": ["graviton_gun", "pulse_laser", "pulse_laser", "repulsor_rifle", "clone_shield", "clone_shield",
		"displacertron", "chromotap", "auto_medikit", "auto_medikit"],
	"church": ["plasma_lance", "plasma_lance", "persuadertron_2", "electron_mace", "electron_mace", "stasis_field",
		"psycho_gas", "psycho_gas"],
	"police": ["minigun", "uzi", "uzi", "stasis_field", "disrupter", "knockout_gas", "knockout_gas", "knockout_gas",
		"razor_wire", "razor_wire", "medikit", "medikit"],
}
const CACHE_SEED := 6113       # eigener Würfel für die Lagerplätze (Ort der Zentrale), nie der Stadt-Zufall
const CACHE_CANDIDATES := 8    # so viele freie Plätze je Waffe ziehen; das Lager nimmt die hintersten, nahe beieinander
const CACHE_MARGIN := 0.7      # Abstand zu jedem Möbel (halbe Länge eines Raketenwerfers – er liegt quer zum Platz)
const CACHE_PAIR := 0.45       # reichen die Plätze nicht (kleine Zentrale): die nächste Waffe so weit daneben
const CACHE_POLL := 0.5        # so oft wird nachgesehen, ob das Erdgeschoss einer Zentrale inzwischen steht


## Eine Waffe, die in der Welt liegt.
class Drop:
	var weapon_id := ""
	var ammo := 0             # Vorrat, der mit der Waffe übergeht
	var node: Node3D          # der RigidBody3D mit dem Modell
	var ring: Node3D          # Leuchtring, liegt flach am Boden unter der Waffe (top_level)
	var position := Vector3.ZERO   # Mitte der Waffe; wird je Bild nachgeführt, solange der Körper wach ist
	var taken := false        # schon aufgehoben: zählt nicht mehr, wird gleich entfernt
	var fixed := false        # Waffenlager einer Zentrale: zählt nicht gegen MAX_DROPS
	## Gefolgsmann, der gerade dorthin unterwegs ist (followers.gd), sonst null. Untypisiert: Der Reservierende kann
	## freigegeben werden, dann gilt die Waffe wieder als frei (siehe _claimed_by_other).
	var claimed_by = null
	var cargo := false        # Missionsgegenstand aus cargo.gd (Koffer): keine Munition, wird in der linken Hand getragen
	var tag := ""             # Kennung des Missionsgegenstands (items[].id), "" = keiner; wandert mit (Kopf)
	var home := Vector3.INF   # letzte Ruhestelle eines kept()-Stücks: dorthin zurück, falls es aus der Welt fällt
	## Netz-ID (Multiplayer Stufe 0, 2026-11-17): Spiel-ID aus place(). Ein Koffer nimmt sie mit in agent.cargo ("net_id" im
	## Eintrag) und legt sie beim Ablegen/Fallenlassen wieder an sein neues Stück – derselbe Gegenstand, dieselbe ID.
	var net_id := 0

	## Gehört der Mission oder einer Zentrale und darf nicht einfach verschwinden: nie verdrängt (MAX_DROPS), nie von der
	## Müllabfuhr geholt, nie von Gefolgsleuten genommen.
	func kept() -> bool:
		return fixed or cargo or tag != ""


## Ein Agent ist zu einer Waffe unterwegs.
class Errand:
	var agent
	var drop: Drop
	var time := 0.0
	var repath := 0.0
	var ammo_only := false    # Strg+Klick: nur die Munition in seine Waffe derselben Art (take)


var drops: Array[Drop] = []
## Die liegenden, ungezündeten Bomben (BOMBS) aus drops – eigene kurze Liste, weil combat._trace sie je Schuss durchgeht und
## drops bis zu MAX_DROPS Einträge hat. Gepflegt in place, _remove und release.
var bombs: Array[Drop] = []
## notoriety.gd (wird nach dem Aufbau gesetzt). Ohne es fällt nichts auf – das Aufheben funktioniert
## trotzdem, nur eben ohne Folgen.
var notoriety
## npc_combat.gd (setzt followers.gd): Nach dem Aufheben liest es die Kampfwerte des Gefolgsmanns neu (rearm).
var npc_combat = null
## combat.gd (setzt sich selbst, sobald main combat.weapon_drops zuweist): Vor dem Herausfallen kommt das Magazin zurück in den
## Vorrat (combat.return_magazine) – die letzte Bombe eines Agenten steckt oft schon darin.
var combat = null

var _squad
var _crowd
var _navigation
var _materials
var _sfx
var _banner
var _errands: Array[Errand] = []
var _tick := 0.0
var _agent_tick := 0.0
var _faction_squads
var _caches_pending := false   # die Zentralen sind noch nicht gegründet
var _caches_wait := 0.0
var _unstocked: Array = []     # Zentralen (faction_squads.HQ), deren Lager noch auf ihr Erdgeschoss wartet
var _time := 0.0
var _rng := RandomNumberGenerator.new()
## Multiplayer Stufe 4 (2026-11-18): Ereignisbus des Hosts (event_host, setzt ihn wie in Stufe 3a) – meldet jedes Hinlegen/Wegnehmen
## (drop_place/drop_gone); null im Einzelspieler und beim Mitspieler. net_puppet: Mitspieler ab GO – Fundstücke nur noch vom Host
## (net_place/net_gone), lokal entsteht keins (Abschnitt am Dateiende).
var net_bus = null
var net_puppet := false
var _net_placing := false
## EIN REGELWERK (E-R) (2026-11-23): combat_rules = CombatRules (setzt es selbst, in JEDEM Spiel beim Rechner der Regeln; beim
## Mitspieler null) – Zugang M5 (modes.gd deny_devices) in handle_click/take/take_for_follower. game_mode (BEIDE Rollen, main setzt
## es vor stock_caches): Lager der Zentralen nach Modes.cache_list (M9) und Tragegrenze Modes.ammo_cap (M8) in take. Kampagne und
## Free Roam: nichts gesperrt, kein Deckel, dieselben Lager wie bisher (cache_list gibt dieselbe Liste zurück).
var combat_rules = null
var game_mode := ""


func _init() -> void:
	name = "WeaponDrops"


func setup(squad, crowd, navigation, materials, sound_effects, banner) -> void:
	_squad = squad
	_crowd = crowd
	_navigation = navigation
	_materials = materials
	_sfx = sound_effects
	_banner = banner
	_rng.randomize()
	for person in crowd.pedestrians:
		_watch(person)
	crowd.spawned.connect(_watch)


## Jede bewaffnete Figur soll ihre Waffe fallen lassen. Angehängt wird an ALLE – ob sie eine Waffe trägt,
## entscheidet sich erst im Augenblick des Todes (sie kann zwischendurch gewechselt haben).
func _watch(person) -> void:
	if not person.died.is_connected(_on_died):
		person.died.connect(_on_died.bind(person))


# ==============================================================================
#  ABLEGEN UND FALLENLASSEN
# ==============================================================================

func _on_died(person) -> void:
	await get_tree().create_timer(SPILL_DELAY).timeout
	if is_instance_valid(person):
		spill(person)


## Beim Tod fällt ALLES aus der Hand, was die Figur trug – als Physikkörper, mit etwas Streuung, damit die
## Stücke um die Leiche verteilt liegen. Agenten: ihr ganzes Inventar (agent.loadout – im freien Spiel aus dem Katalog
## gefüllt, agent.ensure_inventory); leere Waffen bleiben weg, die gehaltene fällt immer. Passanten haben eine Waffe,
## mit dem üblichen Rest-Anteil (NPC_DROP_SHARE). Einmal je Figur (Meta "weapons_spilled").
## MISSIONSGEGENSTÄNDE (agent.cargo) fallen mit, samt Tag – auch wenn er keine einzige Waffe trug.
func spill(person) -> void:
	if not is_instance_valid(person) or person.has_meta("weapons_spilled"):
		return
	if net_puppet:
		person.set_meta("weapons_spilled", true)   # Multiplayer Stufe 4: was herausfällt, schickt der Host (net_place)
		return
	person.set_meta("weapons_spilled", true)
	if combat != null and combat.has_method("return_magazine"):
		combat.return_magazine(person)
	var items := _inventory(person)
	var carried: Array = []
	var raw = person.get("cargo")   # nur Agenten tragen Koffer; Passanten haben das Feld nicht (null)
	if raw is Array:
		carried = (raw as Array).duplicate()
	if items.is_empty() and carried.is_empty():
		return
	var origin := _hand_or_feet(person)
	var blast := _blast_launch(person)
	var first := true
	for item: Array in items:
		var impulse := _spill_impulse(blast)
		var at := origin + Vector3(impulse.x, 0.0, impulse.z).normalized() * 0.12 + Vector3.UP * _rng.randf_range(0.0, 0.25)
		var weapon_id := String(item[0])
		# Zweitstücke (_inventory: dritter Eintrag) tragen ihren Tag selbst, die erste Waffe einer Art hat ihn in TAG_META
		var tag := String(item[2]) if item.size() > 2 else _tag_out(person, weapon_id)
		var drop := place(weapon_id, at, int(item[1]), false, impulse, not first, tag)
		if drop != null and bombs.has(drop):
			bomb_spilled.emit(drop, person)   # BOMBS: fliegt aus der Hand wie alles andere – und ist sofort scharf
		first = false
	# Koffer: aus der LINKEN Hand (dort hängt er, agent._mount_cargo)
	var left := _hand_or_feet(person, 0)
	for entry in carried:
		var impulse := _spill_impulse(blast)
		place_cargo(String((entry as Dictionary).get("id", "")), left + Vector3.UP * 0.1,
			String((entry as Dictionary).get("tag", "")), false, impulse, not first, int((entry as Dictionary).get("net_id", 0)))
		first = false
	if not items.is_empty():
		# Die Waffe in der Hand verschwindet – sie liegt jetzt daneben.
		var node = person.get("weapon_node")
		if node != null and is_instance_valid(node):
			node.queue_free()
		person.weapon_name = ""
	if not carried.is_empty() and person.has_method("clear_cargo"):
		person.clear_cargo()   # NACH weapon_name: sonst baute _update_weapon_model die Waffe am Toten noch einmal
	if person.has_method("clear_spares"):
		person.clear_spares()   # die Zweitstücke liegen jetzt daneben (_inventory)
	if person.has_meta(TAG_META):
		person.remove_meta(TAG_META)   # Tags leerer Waffen, die nicht gefallen sind (_inventory nimmt getaggte immer mit)


## Wurf eines Stücks aus der Hand eines Gefallenen: etwas Streuung und hoch – oder mit der Druckwelle (blast).
func _spill_impulse(blast: Vector3) -> Vector3:
	var scatter := Vector3(_rng.randf_range(-1, 1), 0.0, _rng.randf_range(-1, 1)).normalized()
	if blast != Vector3.ZERO:
		# Explosionstod: mit der Druckwelle steil hoch, jedes Stück etwas anders, damit sie sich trennen
		return blast * _rng.randf_range(0.8, 1.15) + scatter * _rng.randf_range(0.5, 1.5)
	return scatter * _rng.randf_range(SPILL_SPEED.x, SPILL_SPEED.y) + Vector3.UP * _rng.randf_range(SPILL_UP.x, SPILL_UP.y)


## Starb die Figur in einer Explosion (combat._mark_blast)? Dann die Wurfgeschwindigkeit der Druckwelle wie bei
## Ragdolls und Teilen (Config.BLAST_LAUNCH_*: steil hoch, 5..10 m/s), sonst ZERO. Die Notiz gilt nur kurz:
## Wer eine Explosion überlebt und Sekunden später erschossen wird, lässt seine Waffe normal fallen.
func _blast_launch(person) -> Vector3:
	if not person.has_meta("blast_hit"):
		return Vector3.ZERO
	var info: Dictionary = person.get_meta("blast_hit")
	person.remove_meta("blast_hit")
	if Time.get_ticks_msec() - int(info["ms"]) > BLAST_SPILL_MS:
		return Vector3.ZERO
	var out: Vector3 = person.global_position - (info["pos"] as Vector3)
	out.y = 0.0
	if out.length_squared() < 0.01:
		out = Vector3(_rng.randf_range(-1, 1), 0.0, _rng.randf_range(-1, 1))
	var speed := clampf(Config.BLAST_LAUNCH_BASE + Config.BLAST_LAUNCH_PER_DAMAGE * float(info["strength"]),
		Config.BLAST_LAUNCH_MIN, Config.BLAST_LAUNCH_MAX)
	return (out.normalized() * Config.BLAST_LAUNCH_FLAT + Vector3.UP * Config.BLAST_LAUNCH_UP).normalized() * speed


## [[id, Munition], ...] – was die Figur trägt. Zweitstücke eines Agenten (agent.spares) als [id, Munition, Tag].
func _inventory(person) -> Array:
	var items: Array = []
	var current: String = String(person.get("weapon_name"))
	if person.has_method("set_disguised"):
		# Waffen mit Tag (Missionsgegenstand, TAG_META) fallen immer – auch leer geschossen, sonst wäre der Gegenstand weg
		var tags: Dictionary = person.get_meta(TAG_META) if person.has_meta(TAG_META) else {}
		for weapon_id: String in Weapons.WEAPONS:
			# In einer Mission trägt der Agent nur seine Ausrüstung (agent.loadout) – nur die fällt heraus
			if person.has_method("carries") and not person.carries(weapon_id) and weapon_id != current \
					and not tags.has(weapon_id):
				continue
			var left: int = int(person.ammo.get(weapon_id, WeaponStats.full_ammo(weapon_id)))
			# Ohne Munitionswert (MD-9: full_ammo 0 = unbegrenzt) ist eine Waffe nie leer – sie fällt immer
			if left > 0 or weapon_id == current or tags.has(weapon_id) or WeaponStats.full_ammo(weapon_id) <= 0:
				items.append([weapon_id, maxi(left, 0)])
		# Zweitstücke: wie die übrigen – leere bleiben weg, getaggte und solche ohne Munitionswert fallen immer
		for entry: Dictionary in _spares_of(person):
			var spare_id := String(entry.get("id", ""))
			var rounds := maxi(int(entry.get("ammo", 0)), 0)
			var spare_tag := String(entry.get("tag", ""))
			if Weapons.has(spare_id) and (rounds > 0 or spare_tag != "" or WeaponStats.full_ammo(spare_id) <= 0):
				items.append([spare_id, rounds, spare_tag])
		return items
	if current == "":
		return items
	var left: int = int(person.ammo.get(current, WeaponStats.full_ammo(current)))
	if left <= 0:
		left = roundi(WeaponStats.full_ammo(current) * _rng.randf_range(NPC_DROP_SHARE.x, NPC_DROP_SHARE.y))
	items.append([current, left])
	return items


## Wo das Inventar einer Leiche herausfällt: an der rechten Hand, wenn die noch in der Nähe des Körpers ist
## (Ragdoll-Pose, oder der Arm liegt als abgetrenntes Teil daneben), sonst über der Rumpfmitte.
## side 0 = linke Hand – dort hängt ein getragener Koffer (agent._mount_cargo).
static func _hand_or_feet(person, side := 1) -> Vector3:
	var root: Vector3 = person.global_position
	var rig: Dictionary = person.rig if person.get("rig") != null else {}
	var elbows: Array = rig.get("elbows", [])
	if elbows.size() == 2 and is_instance_valid(elbows[side]):
		var hand: Vector3 = (elbows[side] as Node3D).global_position
		if hand.distance_to(root) < 2.5:
			return hand + Vector3.UP * 0.1
	return root + Vector3.UP * 0.6


## Ein Agent legt seine Waffe ab: Er bückt sich, setzt sie ab und steht danach unbewaffnet da
## (combat feuert dann nicht mehr).
func drop_from(agent) -> bool:
	var weapon: String = agent.weapon_name
	if weapon == "":
		return false
	agent.place_down = agent.PLACE_TIME
	await get_tree().create_timer(REACH_DOWN).timeout
	if not _able(agent) or agent.weapon_name != weapon or agent.in_vehicle != null or agent.displaced:
		return false
	var left: int = int(agent.ammo.get(weapon, WeaponStats.full_ammo(weapon)))
	# dort, wo die Hand in der Hocke den Boden erreicht; ein Tag (Missionswaffe) geht mit
	place(weapon, _hand_or_feet(agent), left, false, Vector3.ZERO, false, _tag_out(agent, weapon))
	agent.ammo.erase(weapon)
	_leave_loadout(agent, weapon)   # Mission: abgelegt heißt nicht mehr dabei (ein Zweitstück rückt nach)
	agent.weapon_name = ""
	agent.weapon_drawn = false   # leere Hand ist nicht „gezogen“ – sonst blockierte sie Ziehen und Einzelschuss der anderen
	if notoriety != null:
		# Ablegen fällt nur auf, wenn es jemand sieht (Sichtkegel, notoriety.report_witnessed) – ungesehen kostet es nichts.
		notoriety.report_witnessed(agent, notoriety.EVENT_WEAPON_DROPPED, agent.global_position)
	if _banner != null:
		_banner.post_for(agent, "%s DROPPED" % Weapons.display_name(weapon).to_upper(), GLOW_COLOR)   # Stufe 3: an den Besitzer
	return true


## Eine getragene Waffe ablegen – auch eine, die NICHT in der Hand liegt (Nutzerwunsch 2026-10-08: eine Kachel aus dem Waffenmenü
## ziehen = Waffe droppen, weapon_picker.gd). Die Waffe in der Hand geht den Weg von drop_from (Hand leer, Waffe weggesteckt).
## Jede andere kommt aus der Ausrüstung (agent.loadout, ihr Feld im Raster wird frei): Sie fällt vor die Füße, mit Restmunition;
## Hand und gezogen/weggesteckt bleiben, wie sie sind.
func drop_weapon(agent, weapon_id: String) -> bool:
	if weapon_id == "":
		return false
	if weapon_id == agent.weapon_name:
		return await drop_from(agent)
	if not bool(agent.get("loadout_limited")) or not agent.loadout.has(weapon_id):
		return false
	agent.place_down = agent.PLACE_TIME
	await get_tree().create_timer(REACH_DOWN).timeout
	if not _able(agent) or not agent.loadout.has(weapon_id) or agent.in_vehicle != null or agent.displaced:
		return false
	var left: int = int(agent.ammo.get(weapon_id, WeaponStats.full_ammo(weapon_id)))
	place(weapon_id, _hand_or_feet(agent), left, false, Vector3.ZERO, false, _tag_out(agent, weapon_id))
	agent.ammo.erase(weapon_id)
	_leave_loadout(agent, weapon_id)
	if notoriety != null:
		notoriety.report_witnessed(agent, notoriety.EVENT_WEAPON_DROPPED, agent.global_position)   # nur gesehen, wie drop_from
	if _banner != null:
		_banner.post_for(agent, "%s DROPPED" % Weapons.display_name(weapon_id).to_upper(), GLOW_COLOR)
	return true


## ZWEITSTÜCK ABLEGEN (aus dem Inventarfenster gezogen, weapon_picker: Schlüssel "spare:<i>"): wie drop_weapon – in die Hocke, vor die
## Füße, mit SEINER Munition und SEINEM Tag. Hand, erste Waffe der Art und gezogen/weggesteckt bleiben, wie sie sind. Koroutine.
func drop_spare(agent, index: int) -> bool:
	var list := _spares_of(agent)
	if index < 0 or index >= list.size() or not agent.has_method("remove_spare_at"):
		return false
	if not _able(agent) or agent.in_vehicle != null or agent.displaced or agent.is_down:
		return false
	var entry: Dictionary = list[index]
	agent.place_down = agent.PLACE_TIME
	await get_tree().create_timer(REACH_DOWN).timeout
	if not _able(agent) or agent.in_vehicle != null or agent.displaced or agent.is_down:
		return false
	# Inzwischen kann sich die Liste verschoben haben (ein zweites Ablegen, Strg+Klick im Fenster) – den Eintrag selbst suchen
	var at: int = _spares_of(agent).find(entry)
	if at < 0:
		return false
	var removed: Dictionary = agent.remove_spare_at(at)
	if removed.is_empty():
		return false
	var weapon_id := String(removed.get("id", ""))
	place(weapon_id, _hand_or_feet(agent), maxi(int(removed.get("ammo", 0)), 0), false, Vector3.ZERO, false,
		String(removed.get("tag", "")))
	if notoriety != null:
		notoriety.report_witnessed(agent, notoriety.EVENT_WEAPON_DROPPED, agent.global_position)   # nur gesehen, wie drop_from
	if _banner != null:
		_banner.post_for(agent, "%s DROPPED" % Weapons.display_name(weapon_id).to_upper(), GLOW_COLOR)
	return true


## ZWEITSTÜCK IN DIE HAND (Inventarfenster: Klick auf ein Zweitstück oder auf HAND gezogen): Die Hand ist immer die ERSTE Waffe
## der Art (agent.inv_at/ammo/TAG_META) – darum tauschen die beiden Feld, Munition und Tag. So hält er genau das angeklickte Stück und
## schießt mit SEINER Munition (sonst griff er zur leeren ersten, und die volle zweite lag nutzlos im Raster); die bisherige erste
## liegt danach als Zweitstück auf dessen Feld. false = kein solches Zweitstück, oder die erste der Art hat kein Feld.
func swap_in_spare(agent, index: int) -> bool:
	var list := _spares_of(agent)
	if index < 0 or index >= list.size() or not _has_field(agent, String((list[index] as Dictionary).get("id", ""))):
		return false
	var entry: Dictionary = list[index]
	var weapon_id := String(entry.get("id", ""))
	var cells: Dictionary = agent.inv_at
	var first_at: Variant = cells[weapon_id]
	var first_ammo := int(agent.ammo.get(weapon_id, WeaponStats.full_ammo(weapon_id)))
	var first_tag := _tag_out(agent, weapon_id)
	cells[weapon_id] = entry.get("at", first_at)
	agent.ammo[weapon_id] = maxi(int(entry.get("ammo", 0)), 0)
	_tag_in(agent, weapon_id, String(entry.get("tag", "")))
	entry["at"] = first_at
	entry["ammo"] = first_ammo
	entry["tag"] = first_tag
	if agent.has_signal("inventory_changed"):
		agent.inventory_changed.emit()
	return true


## Zweitstücke einer Figur (agent.spares: [{id, at, ammo, tag}]); Passanten und ältere Agenten haben keine.
static func _spares_of(person) -> Array:
	if person == null or not is_instance_valid(person):
		return []
	var list: Variant = person.get("spares")
	return list if list is Array else []


## Die Waffe verlässt die Ausrüstung (agent.remove_from_loadout). Trug er ein Zweitstück derselben Art, rückt es dort nach
## (agent.gd gibt seinen Eintrag zurück) – sein Tag (Missionswaffe) gehört dann zur Art und wartet in TAG_META.
static func _leave_loadout(person, weapon_id: String) -> void:
	if person == null or not person.has_method("remove_from_loadout"):
		return
	var promoted: Variant = person.remove_from_loadout(weapon_id)
	if promoted is Dictionary and not (promoted as Dictionary).is_empty():
		_tag_in(person, weapon_id, String((promoted as Dictionary).get("tag", "")))


## MISSIONSGEGENSTAND ABLEGEN (Klick auf seinen Chip in der Agentenkachel, agent_panel.gd): wie drop_weapon – in die Hocke,
## mit der Hand am Boden (REACH_DOWN) liegt er vor den Füßen, mit seinem Tag. Waffe, Hand und gezogen/weggesteckt bleiben.
## KEINE Aufmerksamkeit: Einen Koffer abzustellen ist nichts, was einem Zeugen auffällt (anders als eine Waffe hinzulegen) –
## verdächtig ist das Stehlen (take). Koroutine; true, wenn er liegt.
func drop_cargo(agent, index := 0) -> bool:
	if not _able(agent) or not agent.has_method("remove_cargo_at") or index < 0 or index >= agent.cargo.size():
		return false
	# Am Boden (betäubt, umgestoßen) legt er nichts ab – die Kachel dimmt das Kärtchen dann (agent_panel._can_put_down), der Klick
	# kommt aber trotzdem hier an. Eine Hocke auf einem Liegenden verdreht sonst die Betäubungspose (wie take: is_down).
	if agent.in_vehicle != null or agent.displaced or agent.is_down:
		return false
	var entry: Dictionary = agent.cargo[index]
	agent.place_down = agent.PLACE_TIME
	await get_tree().create_timer(REACH_DOWN).timeout
	if not _able(agent) or agent.in_vehicle != null or agent.displaced or agent.is_down:
		return false
	# Inzwischen kann sich die Liste verschoben haben (ein zweiter Klick, die Mission hat einen weggenommen) – den Eintrag
	# selbst suchen, nicht die alte Stelle
	var at: int = agent.cargo.find(entry)
	if at < 0:
		return false
	var removed: Dictionary = agent.remove_cargo_at(at)
	if removed.is_empty():
		return false
	var cargo_id := String(removed.get("id", ""))
	# Linke Hand: dort hing er; in der Hocke ist sie am Knie, also vor den Füßen
	place_cargo(cargo_id, _hand_or_feet(agent, 0), String(removed.get("tag", "")), false, Vector3.ZERO, false,
		int(removed.get("net_id", 0)))
	if _banner != null:
		_banner.post_for(agent, "%s DROPPED" % Cargo.display_name(cargo_id).to_upper(), GLOW_COLOR)
	return true


## AUS DER HAND GESCHLAGEN (Repulsor Rifle, combat._shove_walker; Wunsch 2026-10-04: „wird jemand getroffen, verliert er auch seine
## Waffe, die er gerade gezogen hat“): Nur die GEZOGENE Waffe in der Hand fällt – mit Restmunition, ein Stück in Stoßrichtung –, alles
## andere bleibt am Mann. Gilt für Passanten, Fraktionen, Gefolge und eigene Agenten (Eigenbeschuss). Der Passant steht danach
## unbewaffnet da (npc_combat.rearm räumt seinen Kampfeintrag ab), der Agent hat eine leere Hand (wie nach ABLEGEN). Kein Alarm, keine
## Fahndungsmeldung. true, wenn etwas gefallen ist.
func knock_out_of_hand(person, push: Vector3) -> bool:
	if person == null or not is_instance_valid(person) or person.is_dead:
		return false
	var weapon := String(person.get("weapon_name"))
	if weapon == "" or not bool(person.get("weapon_drawn")):
		return false
	var left: int = int(person.ammo.get(weapon, WeaponStats.full_ammo(weapon)))
	var dir := Vector3(push.x, 0.0, push.z)
	dir = dir.normalized() if dir.length_squared() > 0.0001 else Vector3.FORWARD
	place(weapon, _hand_or_feet(person), left, false, dir * 4.0 + Vector3.UP * 2.5, false, _tag_out(person, weapon))
	person.ammo.erase(weapon)
	_leave_loadout(person, weapon)   # Mission: aus der Hand geschlagen heißt nicht mehr dabei (ein Zweitstück rückt nach)
	var node = person.get("weapon_node")
	if node != null and is_instance_valid(node):
		node.queue_free()   # Passanten: das Modell in der Hand (wie spill)
	person.weapon_name = ""
	if person.has_method("is_alive"):
		person.weapon_drawn = false   # Agent: leere Hand ist nicht „gezogen“ (wie drop_from)
		if _banner != null:
			_banner.post_for(person, "%s KNOCKED FROM HAND" % Weapons.display_name(weapon).to_upper(), GLOW_COLOR)
	if npc_combat != null:
		npc_combat.rearm(person)
	return true


## Eine Waffe an dieser Stelle hinlegen. ammo < 0 heißt "volle Waffe" (Verstecke in der Stadt).
## fixed: Waffenlager – eingefroren, exakt auf dem Boden. impulse: fällt/fliegt von at aus (Inventar aus der
## Hand); ohne Impuls wird at auf den Boden eingerastet und die Waffe fällt aus 30 cm auf ihn.
## tag: Missionsgegenstand (items[].id), "" = keiner – steht schon am Drop, bevor die Obergrenze greift (kept()).
## Missionsgegenstände aus cargo.gd gehen genauso (cargo = true, ohne Munition); lesbarer ist place_cargo.
## net_id (Multiplayer Stufe 0, 2026-11-17): die ID, die das Stück mitbringt (Koffer aus agent.cargo); 0 = neue Spiel-ID.
func place(weapon_id: String, at: Vector3, ammo := -1, fixed := false, impulse := Vector3.ZERO, silent := false,
		tag := "", net_id := 0) -> Drop:
	if weapon_id == "":
		return null
	if net_puppet and not _net_placing:
		return null   # Multiplayer Stufe 4: beim Mitspieler entsteht kein eigenes Fundstück
	var drop := Drop.new()
	NetIds.assign(drop, net_id)   # keine Zufallszahl: nur der laufende Zähler der Spiel-IDs
	drop.weapon_id = weapon_id
	drop.cargo = Cargo.has(weapon_id)
	drop.tag = tag
	drop.ammo = ammo if ammo >= 0 else WeaponStats.full_ammo(weapon_id)
	if drop.cargo:
		drop.ammo = 0   # ein Koffer hat keinen Vorrat
	drop.fixed = fixed
	if impulse == Vector3.ZERO:
		# Feste Stücke liegen GENAU dort, wo sie hingelegt wurden (_ground_exact): die der Mission an der Stelle des Editors
		# (mission_runner._place_item), die Lager auf einem freien Platz im Erdgeschoss der Zentrale (_stock_inside). Die
		# Stadt-Navigation hätte beide hinaus auf den Gehweg gezogen.
		var ground := _ground_exact(at) if fixed else _ground(at)
		drop.position = ground + Vector3.UP * (LIE_HEIGHT if fixed else LIE_HEIGHT + 0.3)
	else:
		drop.position = at
	drop.node = _build_node(drop, impulse)
	add_child(drop.node)
	drop.home = drop.position
	if impulse != Vector3.ZERO:
		(drop.node as RigidBody3D).apply_central_impulse(impulse * BODY_MASS)
		(drop.node as RigidBody3D).angular_velocity = Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1),
			_rng.randf_range(-1, 1)).normalized() * _rng.randf_range(3.0, 9.0)
	_place_ring(drop)
	if _sfx != null and not silent:
		_sfx.play_file_at(Config.SFX_WEAPON_DROP, drop.position, 0.08)
	drops.append(drop)
	if is_bomb(weapon_id) and tag == "" and drop.ammo > 0:
		bombs.append(drop)   # BOMBS: beschießbar (combat._trace); leer geschossen ist kein Sprengstoff mehr drin
	_enforce_limit()
	if net_bus != null:
		_net_announce(drop)   # Multiplayer Stufe 4: Host meldet das Stück dem Mitspieler
	if net_puppet:
		return drop
	dropped.emit(weapon_id, drop.position)
	return drop


## MISSIONSGEGENSTAND hinlegen (Koffer & Co., cargo.gd): wie place, ohne Munition, mit Tag. fixed (Mission: liegt von Anfang
## an da, z. B. auf einer Etage der Zentrale) = eingefroren, genau auf dem Boden. null, wenn die Kennung keine aus cargo.gd ist.
## net_id: siehe place (ein abgelegter oder herausgefallener Koffer behält seine ID).
func place_cargo(cargo_id: String, at: Vector3, tag := "", fixed := false, impulse := Vector3.ZERO, silent := false,
		net_id := 0) -> Drop:
	if not Cargo.has(cargo_id):
		return null
	return place(cargo_id, at, 0, fixed, impulse, silent, tag, net_id)


## Das liegende Stück mit diesem Tag (Missionsgegenstand) oder null. Auch während sich gerade ein Agent danach bückt
## (taken): Es liegt dann noch da – erst take() nimmt es aus der Liste. Sonst wäre der Gegenstand eine halbe Sekunde lang
## „nirgends“ (weder am Boden noch in der Hand).
func find_tag(tag: String) -> Drop:
	if tag == "":
		return null
	for drop in drops:
		if drop.tag == tag:
			return drop
	return null


## Wer trägt den Missionsgegenstand mit diesem Tag gerade bei sich – als Koffer (agent.cargo) oder als Waffe (TAG_META)?
## Der Agent oder null. Auch ein gerade Gefallener zählt noch, bis sein Inventar herausfällt (spill, 0,5-s-Takt).
func carrier_of(tag: String):
	if tag == "" or _squad == null:
		return null
	for agent in _all_agents():   # alle Trupps (Multiplayer Stufe 0, 2026-11-17)
		if not is_instance_valid(agent):
			continue
		if agent.has_method("has_cargo_tag") and agent.has_cargo_tag(tag):
			return agent
		if agent.has_meta(TAG_META) and (agent.get_meta(TAG_META) as Dictionary).values().has(tag):
			return agent
		for entry: Dictionary in _spares_of(agent):   # als Zweitstück einer Art, die er schon trug
			if String(entry.get("tag", "")) == tag:
				return agent
	return null


## Tag einer aufgehobenen Waffe am Träger merken (TAG_META) – nur für die ERSTE Waffe einer Art; ein Zweitstück trägt seinen Tag in
## seinem Eintrag (agent.spares). Ohne Zweitstücke (ältere agent.gd) verschmelzen zwei getaggte Stücke derselben Art – dann gilt der
## jüngere Tag.
static func _tag_in(person, weapon_id: String, tag: String) -> void:
	if tag == "" or person == null or not is_instance_valid(person):
		return
	var tags: Dictionary = person.get_meta(TAG_META) if person.has_meta(TAG_META) else {}
	tags[weapon_id] = tag
	person.set_meta(TAG_META, tags)


## Tag dieser Waffe vom Träger nehmen (sie verlässt ihn gerade), "" = keiner.
static func _tag_out(person, weapon_id: String) -> String:
	if person == null or not is_instance_valid(person) or not person.has_meta(TAG_META):
		return ""
	var tags: Dictionary = person.get_meta(TAG_META)
	var tag := String(tags.get(weapon_id, ""))
	tags.erase(weapon_id)
	if tags.is_empty():
		person.remove_meta(TAG_META)
	return tag


## Leuchtring flach auf den Boden unter die Waffe (Strahl; sonst Waffenhöhe minus Auflage).
func _place_ring(drop: Drop) -> void:
	if drop.ring == null or not is_instance_valid(drop.ring):
		return
	var at: Vector3 = drop.position
	var ground := at.y - LIE_HEIGHT
	var query := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.5, at + Vector3.DOWN * 3.0,
		Config.LAYER_GROUND | Config.LAYER_BUILDINGS)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		ground = float(hit["position"].y)
	drop.ring.global_transform = Transform3D(Basis.IDENTITY, Vector3(at.x, ground + 0.03, at.z))


## Modell der Waffe flach auf den Boden, darunter ein Leuchtfleck. Das Modell ist dasselbe wie in der Hand –
## man erkennt die Waffe also von oben wieder.
## Obergrenze halten: Die ÄLTESTE herumliegende Waffe verschwindet – aber niemals eine aus einem
## Waffenlager. Ohne diese Ausnahme räumte der erste Schusswechsel in der Stadt die Arsenale der Zentralen
## leer, denn die liegen von Anfang an da und wären damit immer die ältesten.
## Ebenso nie ein Missionsgegenstand (kept(): Koffer, Waffe mit Tag) – nach einem großen Gefecht wäre sonst der Koffer weg,
## den die Mission verlangt.
func _enforce_limit() -> void:
	while drops.size() > MAX_DROPS:
		var victim: Drop = null
		for drop in drops:
			if not drop.kept():
				victim = drop
				break
		if victim == null:
			return   # nur noch Lager und Missionsgegenstände: dann bleibt es eben voll
		_remove(victim)


## Die Waffe als Physikkörper: das Modell flach im Körper, ein Quader aus der Modellhülle als Kollision, eigene
## Ebene LAYER_GORE (stößt an Boden, Gebäude, Geländer – nie an Figuren; Schüsse und Explosionen erreichen sie
## über gore.gd). Lager (fixed) sind eingefroren. Der Ring hängt als top_level-Kind daran: Er bleibt flach am
## Boden und geht trotzdem mit der Waffe weg.
func _build_node(drop: Drop, impulse: Vector3) -> Node3D:
	var body := RigidBody3D.new()
	body.name = "Drop_" + drop.weapon_id
	body.collision_layer = Config.LAYER_GORE
	body.collision_mask = Config.LAYER_GROUND | Config.LAYER_BUILDINGS | Config.LAYER_RAILING
	body.mass = BODY_MASS
	body.continuous_cd = true
	body.gravity_scale = BODY_GRAVITY
	body.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	body.linear_damp = BODY_LINEAR_DAMP
	body.angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	body.angular_damp = BODY_ANGULAR_DAMP
	body.can_sleep = true
	body.freeze = drop.fixed
	# Jede Waffe liegt anders herum da. Der Winkel hängt am ORT, nicht am Zufallsgenerator der Stadt:
	# Dieselbe Stelle sieht bei jedem Start gleich aus, und der Stadtaufbau bleibt unberührt.
	var yaw := fmod(absf(drop.position.x * 7.3 + drop.position.z * 3.1), TAU)
	var tilt := Vector3.ZERO
	if impulse != Vector3.ZERO:
		tilt = Vector3(_rng.randf_range(-0.6, 0.6), 0.0, _rng.randf_range(-0.6, 0.6))
	body.transform = Transform3D(Basis.from_euler(Vector3(tilt.x, yaw, tilt.z)), drop.position)
	var model := WeaponModel.build(drop.weapon_id, _materials)
	# AUF DIE SEITE GELEGT: Lauf waagerecht, Oberseite zur Seite – von oben sieht man das Profil der Waffe.
	# Vorher stand hier eine Drehung um X ("flach hingelegt"), die den Lauf (-Z) senkrecht nach OBEN drehte:
	# Eine abgelegte Waffe fiel ohne Schwung und Kippen und blieb aufrecht stehen (2026-09-25). Nur Waffen
	# Gefallener kippten um, weil sie mit Streuung aus der Hand fallen.
	model.rotation = Vector3(0.0, 0.0, PI * 0.5)
	body.add_child(model)
	# Kollisionsquader aus der Modellhülle (die Modelle sind unterschiedlich lang: Uzi bis Raketenwerfer)
	var box := [AABB(), false]
	_merge_aabb(model, model.transform, box)
	var aabb: AABB = box[0] if box[1] else AABB(Vector3(-0.3, -0.05, -0.05), Vector3(0.6, 0.1, 0.1))
	var shape := BoxShape3D.new()
	shape.size = Vector3(maxf(aabb.size.x, 0.08), maxf(aabb.size.y, 0.08), maxf(aabb.size.z, 0.08))
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.position = aabb.get_center()
	body.add_child(collision)
	if drop.fixed:
		# Lager (eingefroren, fällt nicht): Unterkante der Modellhülle genau auf den Boden, sonst schwebte die
		# liegende Waffe um ihre halbe Dicke über dem Belag
		var ground_y := drop.position.y - LIE_HEIGHT
		drop.position.y = ground_y - aabb.position.y + 0.005
		body.transform.origin = drop.position
	# LEUCHTRING AUS (Wunsch 2026-09-25: "die Umrandung der Waffen, die da liegen, ausmachen"). Erst war er
	# "zu stark" und wurde gedimmt, dann sollte er ganz weg. drop.ring bleibt null; _place_ring prüft das.
	# Wieder einschalten: GLOW_RING auf true.
	if GLOW_RING:
		# Der Ring liegt schon in der XZ-Ebene (TorusMesh), muss also nicht gedreht werden.
		var glow := MeshFactory.instance(MeshFactory.torus(GLOW_INNER, GLOW_OUTER, 16, 6),
			_materials.emissive(GLOW_COLOR, GLOW_ENERGY), Vector3.ZERO, false)
		glow.top_level = true
		body.add_child(glow)
		drop.ring = glow
	return body


## Hülle aller Meshes unter node, in den Koordinaten des Körpers.
static func _merge_aabb(node: Node, xform: Transform3D, box: Array) -> void:
	for child in node.get_children():
		var t := xform
		if child is Node3D:
			t = xform * (child as Node3D).transform
		if child is MeshInstance3D and (child as MeshInstance3D).mesh != null:
			var a: AABB = (child as MeshInstance3D).mesh.get_aabb()
			for i in 8:
				var corner: Vector3 = t * a.get_endpoint(i)
				if box[1]:
					box[0] = (box[0] as AABB).expand(corner)
				else:
					box[0] = AABB(corner, Vector3.ZERO)
					box[1] = true
		_merge_aabb(child, t, box)


## Auf welchem Boden landet die Waffe? Die Stadt-Navigation kennt NUR Gehweg und Fahrbahn – kein
## einziges Polygon eines Obergeschosses liegt darin. Wer im 5. OG ablegt, bekäme von ihr den Punkt auf
## der STRASSE darunter: waagerecht sogar richtig, nur zwölf Meter zu tief, und die Waffe lag plötzlich
## im Erdgeschoss. Der eingerastete Punkt gilt deshalb nur, wenn er auch in der HÖHE passt; sonst bleibt
## die Waffe genau dort liegen, wo sie hingelegt wurde.
## Die HÖHE kommt danach von einer echten Bodenabtastung (Boden, Gehweg, Etagenplatte): Das Navigationsnetz
## liegt je nach Rundung bis zu 0,5 m über dem Belag, und der Root einer Ragdoll-Leiche steht auf der Höhe
## des liegenden Rumpfs – beides ließ Waffen sichtbar in der Luft schweben.
## GELÄNDE: Liegt at unter dem Boden (eine Mission mit y 0 am Hügel, ein Ablegepunkt auf Schulterhöhe bergauf),
## wird erst auf den Boden gehoben (Terrain.ground_at) – sonst begänne die Abtastung im Hügel und träfe nichts. Trifft
## sie gar nichts (y 0 über einer Senke), gilt der Boden dort statt der Höhe in der Luft.
## KELLER (2026-10-19): Liegt at mehr als 1 m UNTER dem Gelände und findet die Abtastung genau dort einen Fußboden, ist
## das der Keller (Etagenplatte) – die Waffe bleibt unten, statt auf den Hang über dem Haus gehoben zu werden. Sonst (at
## lag im Hügel) wie bisher. Ohne Gelände genügt die alte Rechnung: Die Stadt-Navigation liegt dort > 1,5 m höher und
## wird verworfen, die Abtastung ab at + 1 trifft den Kellerboden.
func _ground(at: Vector3) -> Vector3:
	var cellar := _cellar_floor(at)
	if cellar.is_finite():
		return cellar
	if Terrain.active:
		at.y = maxf(at.y, Terrain.ground_at(at.x, at.z))
	var point: Vector3 = _navigation.closest_point(at)
	if absf(point.y - at.y) > 1.5 or Vector2(point.x - at.x, point.z - at.z).length() > 3.0:
		point = at
	var query := PhysicsRayQueryParameters3D.create(point + Vector3.UP * 1.0, point + Vector3.DOWN * 4.0,
		Config.LAYER_GROUND | Config.LAYER_BUILDINGS)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		point.y = float(hit["position"].y)
	elif Terrain.active:
		point.y = Terrain.ground_at(point.x, point.z)
	return point


## MISSIONSGEGENSTAND (fest, mit Tag – Koffer oder Waffe aus items[]): waagerecht GENAU dort, wo ihn der Editor hingelegt hat,
## nur die Höhe aus der Bodenabtastung. Ohne das Einrasten von _ground: Die Stadt-Navigation kennt nur Gehweg und Fahrbahn,
## und ein Koffer im Erdgeschoss einer Zentrale, keine 3 m hinter der Wand, rutschte hinaus auf den Gehweg vor dem Haus.
## Auf Etagen setzt ihn mission_runner vorher selbst auf die Etagen-Navigation (an schweren Möbeln vorbei).
## Keller wie in _ground: unter dem Gelände zuerst der Fußboden genau dort.
func _ground_exact(at: Vector3) -> Vector3:
	var cellar := _cellar_floor(at)
	if cellar.is_finite():
		return cellar
	var point := at
	if Terrain.active:
		point.y = maxf(point.y, Terrain.ground_at(point.x, point.z))
	var query := PhysicsRayQueryParameters3D.create(point + Vector3.UP * 1.0, point + Vector3.DOWN * 4.0,
		Config.LAYER_GROUND | Config.LAYER_BUILDINGS)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		point.y = float(hit["position"].y)
	return point


## Fußboden UNTER DEM GELÄNDE an at (Keller): nur mit Gelände und nur, wenn at mehr als 1 m unter Terrain.ground_at liegt;
## abgetastet ab at + 1 m wie in _ground. INF = kein solcher Fall (oder nichts getroffen: at lag im Hügel) – der Aufrufer
## rechnet dann wie bisher. Kostet nur in diesem Fall einen Strahl.
func _cellar_floor(at: Vector3) -> Vector3:
	if not Terrain.active or at.y >= Terrain.ground_at(at.x, at.z) - 1.0:
		return Vector3.INF
	var query := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 1.0, at + Vector3.DOWN * 4.0,
		Config.LAYER_GROUND | Config.LAYER_BUILDINGS)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return Vector3.INF
	return Vector3(at.x, float(hit["position"].y), at.z)


func _remove(drop: Drop) -> void:
	if net_bus != null and drop != null and drops.has(drop):
		_net_gone_out(drop, 0)   # Multiplayer Stufe 4: aufgehoben, verdrängt, weggeräumt
	drops.erase(drop)
	bombs.erase(drop)
	for errand in _errands.duplicate():
		if errand.drop == drop:
			_errands.erase(errand)
	if is_instance_valid(drop.node):
		drop.node.queue_free()


## Gehört diese Waffe zu den BOMBS (scharf beim Tod, beschießbar)?
static func is_bomb(weapon_id: String) -> bool:
	return weapon_id in BOMBS


## Das Stück verlässt die Liste, sein KÖRPER bleibt – combat.gd übernimmt ihn als scharfe Ladung (_arm_drop) und gibt ihn mit der
## Explosion frei. Wie _remove, nur ohne queue_free: Wer zu ihm unterwegs ist oder sich gerade bückt, findet es nicht mehr
## (take, _run_errand, take_for_follower und is_claimed_by fragen drops.has), und taken sperrt jeden, der den Drop noch in der Hand hat.
func release(drop: Drop) -> void:
	if net_bus != null and drop != null and drops.has(drop):
		_net_gone_out(drop, 1)   # Multiplayer Stufe 4: wird zur scharfen Ladung (combat)
	drop.taken = true
	drop.claimed_by = null
	drops.erase(drop)
	bombs.erase(drop)
	for errand in _errands.duplicate():
		if errand.drop == drop:
			_errands.erase(errand)


## Die Lager der Fraktionszentralen auslegen (CACHES). NICHT sofort, und zwar zweimal nicht: faction_squads sucht seine
## Zentralen erst in seinem _process, beim Aufbau der Stadt gibt hq_door() noch für jede Fraktion Vector3.INF zurück
## (gemessen: ab Frame ~200 stehen alle fünf Türen) – und ausgelegt wird IM Erdgeschoss, das erst beim ersten Betreten
## oder Hinsehen entsteht (siehe CACHES). Darum merken wir uns erst die Zentralen (_collect_caches) und legen dann je
## Zentrale aus, sobald ihr Erdgeschoss steht (_stock_ready). Eine eingestürzte Zentrale wird übersprungen.
func stock_caches(faction_squads) -> void:
	_faction_squads = faction_squads
	_caches_pending = true


## Die gegründeten Zentralen vormerken. Gibt ihre Zahl zurück; 0 heißt "noch keine Tür da".
func _collect_caches() -> int:
	var count := 0
	for key: String in CACHES:
		if _faction_squads.hq_door(key) == Vector3.INF:
			continue
		var hq = _faction_squads.headquarters_of(key)
		if hq == null or hq.entry == null or _unstocked.has(hq):
			continue
		_unstocked.append(hq)
		count += 1
	return count


## Jede vorgemerkte Zentrale, deren Erdgeschoss inzwischen gebaut ist, bekommt ihr Lager. Eingestürzte fallen heraus.
func _stock_ready() -> void:
	var interiors = Walker.interiors
	for hq in _unstocked.duplicate():
		var entry = hq.entry
		if entry == null or not is_instance_valid(entry.body):
			_unstocked.erase(hq)   # eingestürzt, bevor jemand hineinsah: Das Lager ist mit ihr verschüttet
			continue
		if interiors == null or not entry.floors.has(0):
			continue
		_unstocked.erase(hq)
		_stock_inside(hq, interiors)


## Das Lager einer Zentrale im Erdgeschoss auslegen: freie Plätze ziehen (free_spots, eigener Würfel am Ort der Zentrale –
## dieselbe Zentrale hat bei jedem Start dasselbe Lager), den von der Tür am weitesten entfernten als Ecke des Lagers
## nehmen und die Waffen auf die ihm nächsten Plätze legen. Reichen die Plätze nicht (kleine Zentrale, vollgestellte Halle),
## liegt die nächste Waffe CACHE_PAIR neben einer schon gelegten. Gibt die Zahl der ausgelegten Waffen zurück.
func _stock_inside(hq, interiors) -> int:
	var entry = hq.entry
	var weapons: Array = CACHES.get(hq.key, [])
	weapons = Modes.cache_list(game_mode, hq.key, weapons)   # EIN REGELWERK (E-R) (2026-11-23), M9: ELIMINATION ohne Tempel/Versteck, ≤ 3; sonst dieselbe Liste
	if weapons.is_empty():
		return 0
	var center: Vector3 = entry.body.global_position
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(roundi(center.x * 10.0), 0, roundi(center.z * 10.0))) + CACHE_SEED
	var spots: Array = []
	for spot: Dictionary in interiors.free_spots(entry, 0, weapons.size() * CACHE_CANDIDATES, rng, CACHE_MARGIN, CACHE_MARGIN + 0.4):
		spots.append(spot["at"])
	if spots.is_empty():
		spots = interiors.floor_points(entry, 0, weapons.size())
	if spots.is_empty():
		spots = [Vector3(center.x, center.y - entry.size.y / 2.0, center.z)]   # Notfall: Mitte der Halle
	var door: Vector3 = hq.door
	var corner: Vector3 = spots[0]
	for point: Vector3 in spots:
		if _flat_gap(point, door) > _flat_gap(corner, door):
			corner = point
	spots.sort_custom(func(a: Vector3, b: Vector3) -> bool: return _flat_gap(a, corner) < _flat_gap(b, corner))
	var side: Vector3 = entry.door_normal.cross(Vector3.UP).normalized()
	var count := 0
	for i in weapons.size():
		var spot: Vector3 = spots[i % spots.size()] + side * (CACHE_PAIR * float(i / spots.size()))
		# fest: gehört zur Zentrale, nicht zum Müll; still: kein Fallgeräusch beim Betreten
		if place(String(weapons[i]), spot + Vector3.UP * 0.05, -1, true, Vector3.ZERO, true) != null:
			count += 1
	return count


static func _flat_gap(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## Alles wegräumen, was in diesem Umkreis liegt (Müllfahrzeug). Gibt die Zahl der entfernten Waffen zurück.
##
## ZWEI AUSNAHMEN, beide wichtig. Erstens die Waffenlager der Zentralen (Drop.fixed): Die gehören zur Stadt
## und nicht zum Müll – ein Wagen, der einmal am Militär vorbeifährt, hätte sonst das ganze Arsenal
## eingesammelt. Zweitens das Höhenband: Der Umkreis ist flach gerechnet, und eine Waffe im 5. Stock liegt
## in der Draufsicht direkt neben dem Wagen. Vom Boden aus kommt da niemand ran.
## Missionsgegenstände (kept(): Koffer, Waffen mit Tag) bleiben wie die Lager liegen – die Mission braucht sie noch.
func clear_around(center: Vector3, radius: float, band := INF) -> int:
	var count := 0
	for drop in drops.duplicate():
		if drop.kept():
			continue
		if band < INF and _band_gap(drop.position, center) > band:
			continue
		if Vector2(drop.position.x - center.x, drop.position.z - center.z).length() <= radius:
			_remove(drop)
			count += 1
	return count


## Liegende Waffen in diesem Umkreis – dieselbe Auswahl wie clear_around, nur ohne sie zu entfernen.
## Das Müllfahrzeug braucht die Stellen vorher, um dort seine Lichtsäulen zu setzen.
func loose_around(center: Vector3, radius: float, band := INF) -> Array[Vector3]:
	var found: Array[Vector3] = []
	for drop in drops:
		if drop.kept() or (band < INF and _band_gap(drop.position, center) > band):
			continue
		if Vector2(drop.position.x - center.x, drop.position.z - center.z).length() <= radius:
			found.append(drop.position)
	return found


# ==============================================================================
#  AUFHEBEN
# ==============================================================================

## Welche liegende Waffe trifft dieser Mausstrahl? Dieselbe Rechnung wie in target_info._pick, nur hier,
## damit die Zielanzeige nichts über Drops wissen muss außer: "frag hier nach".
func drop_under(from: Vector3, dir: Vector3) -> Drop:
	var best: Drop = null
	var best_score := PICK_RADIUS
	for drop in drops:
		if drop.taken or not is_instance_valid(drop.node):
			continue
		var at: Vector3 = drop.position + Vector3.UP * 0.2
		var along := (at - from).dot(dir)
		if along <= 0.0:
			continue
		var score := (from + dir * along).distance_to(at)
		if score < best_score:
			best_score = score
			best = drop
	return best


## Liegt an dieser Stelle eine Waffe? (Mauszeiger und Klick, target_info.)
func drop_at(point: Vector3, reach := PICK_RADIUS) -> Drop:
	var best: Drop = null
	var best_distance := reach
	for drop in drops:
		if drop.taken:
			continue
		var d := drop.position.distance_to(point)
		if d < best_distance:
			best_distance = d
			best = drop
	return best


## Linksklick auf eine liegende Waffe (main.gd). Der nächste ausgewählte, bewaffnungsfähige Agent geht hin
## und hebt sie auf. true, wenn der Klick verbraucht ist.
## VOLLES INVENTAR: Gehen nur Agenten ohne Platz dafür (agent.can_take), passiert nichts außer NO_ROOM_TEXT – keiner läuft
## hin, und der Klick ist trotzdem verbraucht (sonst liefe die Auswahl als gewöhnlicher Laufbefehl zum Fundstück).
## ammo_only = Strg+Klick (main.gd): nur die Munition in die Waffe derselben Art (siehe AMMO_TEXT oben). Trägt keiner der Ausgewählten
## die Art – oder ist es eine Missionswaffe (Tag), ein Koffer, Gürtelausrüstung –, ist es ein gewöhnliches Aufheben.
## agents (Multiplayer Stufe 0, 2026-11-17): die Agenten des Befehls (verbs_world, CLICK/PICKUP); null = Hülle für Altaufrufer,
## dann die Auswahl des lokalen Trupps wie bisher.
func handle_click(hovered, _target: Vector3, ammo_only := false, agents = null) -> bool:
	if not (hovered is Drop):
		return false
	var drop: Drop = hovered
	if drop.taken:
		return false
	var group: Array = _squad.selected_agents() if agents == null else agents
	if combat_rules != null and not group.is_empty() and combat_rules.denied(group[0], drop.weapon_id): return true   # EIN REGELWERK (E-R) (2026-11-23), M5: Klick verbraucht, Banner
	if ammo_only and (not _ammo_weapon(drop) or _pick_loader(drop, group) == null):
		ammo_only = false
	var agent = _pick_loader(drop, group) if ammo_only else _pick_agent(drop, false, group)
	if agent == null:
		if _pick_agent(drop, true, group) != null:
			_no_room(group)
			return true
		return false
	for errand in _errands.duplicate():
		if errand.agent == agent:
			_errands.erase(errand)   # ein neuer Auftrag ersetzt den alten
	# Der Spieler geht vor: Ist ein Gefolgsmann schon auf dem Weg dorthin, verliert er die Reservierung und
	# kehrt um (followers.gd merkt es im nächsten Takt). Bückt er sich schon (taken), ist es zu spät – siehe oben.
	drop.claimed_by = null
	var errand := Errand.new()
	errand.agent = agent
	errand.drop = drop
	errand.ammo_only = ammo_only
	_errands.append(errand)
	agent.move_to(_walk_target(agent, drop))
	return true


## Läuft gerade ein Agent zu diesem Fundstück (Auftrag aus handle_click)? main.gd spielt den Lauf-Ton nur dann – ein Klick
## bei vollem Inventar ist zwar verbraucht (NO_ROOM_TEXT), aber niemand geht los.
func walking_to(drop) -> bool:
	for errand in _errands:
		if errand.drop == drop:
			return true
	return false


## Wohin ein Agent zum Aufheben läuft. Steht er in einem Obergeschoss (oder auf dem Dach) und liegt das Stück auf seiner
## Etage – der Koffer in einer Zentrale (Nutzer 2026-10-12), ein Fundstück von floor_life –, dann genau dorthin: Seine
## Etagenkarte rastet den Punkt selbst ein. Die Stadt-Navigation (closest_point) kennt keine Etage und lieferte den Gehweg
## vor dem Haus; der Agent lief dann an die Außenwand statt zum Stück. Sonst wie immer der nächste Punkt der Stadt.
func _walk_target(agent, drop: Drop) -> Vector3:
	var inside = Walker.interiors
	if inside != null and is_instance_valid(inside) and int(inside.floor_of(agent)) > 0 			and absf(drop.position.y - float(agent.global_position.y)) < 1.5:
		return drop.position
	return _navigation.closest_point(drop.position)


## Wer holt die Waffe? NICHT einfach der Nächste. Wer dieselbe Waffe schon trägt, hat nichts davon – er
## tauschte Minigun gegen Minigun und legte seine eigene daneben. Wer gar keine hat, braucht sie am
## dringendsten. Der Weg entscheidet erst danach, und die beiden Zuschläge sind so groß gewählt, dass sie
## über jede Entfernung im Bild hinweg gelten (ein Trupp steht nie 40 m auseinander).
## Vorher aber: nur wer PLATZ dafür hat (Inventar-Raster, _has_room). any_room = true fragt ohne diese Bedingung – so merkt
## handle_click, ob es am Platz lag und nicht daran, dass keiner kann.
## agents (Multiplayer Stufe 0, 2026-11-17): unter wem gewählt wird; null = Auswahl des lokalen Trupps.
func _pick_agent(drop: Drop, any_room := false, agents = null):
	var best = null
	var best_score := INF
	for agent in (_squad.selected_agents() if agents == null else agents):
		if not _able(agent) or agent.is_down or agent.in_vehicle != null:
			continue
		if not any_room and not _has_room(agent, drop.weapon_id):
			continue
		var score: float = agent.global_position.distance_to(drop.position)
		if drop.cargo:
			# Koffer kommen in die linke Hand, Waffen spielen keine Rolle: Wer noch keinen trägt, geht vor, sonst der Nächste
			if agent.cargo.is_empty():
				score -= FREE_HAND_BONUS
		elif Weapons.is_item(drop.weapon_id):
			pass   # Medikit & Co. kommen an den Gürtel, nicht in die Hand: Ob er bewaffnet ist, spielt keine Rolle
		elif agent.weapon_name == "":
			score -= UNARMED_BONUS
		elif agent.weapon_name == drop.weapon_id:
			score += SAME_WEAPON_PENALTY
		if agent.get("hauling") == true:
			score += 50.0   # wie corpse_haul.HAULING_PENALTY: Wer eine Leiche zieht, bückt sich nur, wenn sonst keiner kann
		if score < best_score:
			best_score = score
			best = agent
	return best


## STRG+KLICK: Wer lädt die Munition in seine Waffe? Nur ein Ausgewählter, der dieselbe Art trägt (_loads) – Platz im Raster braucht
## er nicht. Der Nächste; wer eine Leiche zieht, nur wenn sonst keiner kann. null = keiner trägt die Art.
## agents (Multiplayer Stufe 0, 2026-11-17): unter wem gewählt wird; null = Auswahl des lokalen Trupps.
func _pick_loader(drop: Drop, agents = null):
	var best = null
	var best_score := INF
	for agent in (_squad.selected_agents() if agents == null else agents):
		if not _able(agent) or agent.is_down or agent.in_vehicle != null or not _loads(agent, drop.weapon_id):
			continue
		var score: float = agent.global_position.distance_to(drop.position)
		if agent.get("hauling") == true:
			score += 50.0
		if score < best_score:
			best_score = score
			best = agent
	return best


## Alle Spieler-Agenten (Multiplayer Stufe 0, 2026-11-17): aus dem Register (persistentes Sammel-Array, mit einem Trupp dieselben
## Agenten in derselben Reihenfolge wie _squad.agents); ohne Register (Testszene) die des eigenen Trupps.
func _all_agents() -> Array:
	if Squads.get_register() != null:
		return Squads.all_agents()
	return _squad.agents


## Trägt der Agent diese Waffenart (Ausrüstung oder Hand)? Vorher ensure_inventory – ein Agent ohne Raster „trüge“ sonst alles.
static func _loads(agent, weapon_id: String) -> bool:
	if agent.has_method("ensure_inventory"):
		agent.ensure_inventory()
	if String(agent.get("weapon_name")) == weapon_id:
		return true
	return agent.has_method("carries") and bool(agent.carries(weapon_id))


## Der Agent nimmt die Waffe – sie kommt DAZU, in ein freies Feld seines Inventars (agent.add_to_loadout). Die Restmunition
## wandert mit: Eine halb leere Waffe bleibt halb leer. Trägt er die Art schon, wird sie ein Zweitstück (agent.add_spare, eigenes
## Feld und eigene Munition); ammo_only (Strg+Klick) schüttet dagegen nur die Munition in seine Waffe der Art – ohne Platz im Raster.
## KEIN PLATZ (agent.can_take): Er bückt sich gar nicht erst, nur NO_ROOM_TEXT – der Auftrag ist schon verworfen (_run_errand).
## Noch einmal gefragt wird mit der Hand am Boden: Während des Bückens kann das Raster voll geworden sein (GIVE der Mission).
func take(agent, drop: Drop, ammo_only := false) -> void:
	if drop.taken or not _able(agent):
		return
	if combat_rules != null and not drop.cargo and combat_rules.denied(agent, drop.weapon_id): return   # EIN REGELWERK (E-R) (2026-11-23), M5
	if drop.cargo and not agent.has_method("add_cargo"):
		return   # Koffer tragen nur Agenten
	ammo_only = ammo_only and _merges(agent, drop)
	if not ammo_only and not _has_room(agent, drop.weapon_id):
		_no_room(agent)
		return
	drop.taken = true   # sofort sperren: Während des Bückens soll niemand dieselbe Waffe noch einmal greifen
	drop.claimed_by = null
	agent.place_down = agent.PLACE_TIME
	await get_tree().create_timer(REACH_DOWN).timeout
	# Wie bei take_for_follower: umgeworfen, eingestiegen, weggebeamt – oder die Hocke wurde abgebrochen
	# (walker.end_squat setzt place_down auf 0) –, dann wird nicht getauscht.
	if not _able(agent) or agent.is_down or agent.in_vehicle != null or agent.displaced \
			or agent.place_down <= 0.0 or not drops.has(drop):
		drop.taken = false
		return
	ammo_only = ammo_only and _merges(agent, drop)   # die Art kann er inzwischen abgelegt haben: dann ein gewöhnliches Aufheben
	if not ammo_only and not _has_room(agent, drop.weapon_id):
		drop.taken = false
		_no_room(agent)
		return
	if drop.cargo:
		_take_cargo(agent, drop)
		return
	var old: String = agent.weapon_name
	# JEDER AGENT HAT EINE AUSRÜSTUNG (Inventar-Raster; im freien Spiel aus dem Katalog gefüllt, agent.ensure_inventory): Die
	# aufgehobene Waffe kommt DAZU, die getragene bleibt dabei. Liegt dieselbe Art schon in der Ausrüstung, wandert die Munition
	# in den Vorrat. Den alten Tausch des freien Spiels (die Waffe in der Hand fiel zu Boden) gibt es nicht mehr – eine Waffe
	# in der Hand ohne Feld im Raster darf nicht entstehen.
	# GÜRTELAUSRÜSTUNG (Medikit, Auto Medikit; weapons.gd "item") kommt immer DAZU und nie in die Hand: Ladungen wandern in den
	# Vorrat (höchstens Config.MEDIKIT_CARRY_MAX), die Waffe in der Hand bleibt, wie sie ist. Ein Feld braucht sie nicht.
	var belt: bool = Weapons.is_item(drop.weapon_id)
	if agent.has_method("ensure_inventory"):
		agent.ensure_inventory()   # vor carries(): ein Agent ohne Raster „trüge“ sonst alles und bekäme Munition geschenkt
	# known auch für die Hand: Hat sie ausnahmsweise kein Feld (Sicherheitsnetz im Setter von agent.weapon_name bei vollem Raster),
	# steht sie nicht in loadout – die Munition der Hand würde sonst überschrieben statt addiert
	var known: bool = agent.carries(drop.weapon_id) or String(agent.weapon_name) == drop.weapon_id
	# ZWEITSTÜCK: dieselbe Art liegt schon mit Feld im Raster – die aufgehobene bekommt ein eigenes Feld und behält ihre Munition
	# und ihren Tag (agent.add_spare). Ohne Feld der ersten (Hand ohne Feld, Sicherheitsnetz) räumt add_to_loadout erst die erste
	# ein; ohne add_spare (ältere agent.gd) wandert die Munition wie früher in den Vorrat.
	var as_spare: bool = not ammo_only and not belt and known and _has_field(agent, drop.weapon_id) \
		and agent.has_method("add_spare")
	if as_spare:
		if not bool(agent.add_spare(drop.weapon_id, _mode_capped(drop.weapon_id, drop.ammo), drop.tag)):   # EIN REGELWERK (E-R) (2026-11-23), M8: Tragegrenze des Modus
			drop.taken = false   # kann nach _has_room nicht mehr passieren – und wenn doch, bleibt sie liegen
			_no_room(agent)
			return
		if old == "":
			agent.weapon_name = drop.weapon_id   # leere Hand: die Art wird gewählt, wie unten (die erste hat ihr Feld)
	elif not ammo_only and not bool(agent.add_to_loadout(drop.weapon_id)) and not known:
		drop.taken = false   # kann nach _has_room nicht mehr passieren – und wenn doch, bleibt sie liegen statt zu verschwinden
		_no_room(agent)
		return
	if not as_spare:
		var before: int = int(agent.ammo.get(drop.weapon_id, WeaponStats.full_ammo(drop.weapon_id))) if known else 0
		agent.ammo[drop.weapon_id] = before + drop.ammo
		if belt:
			agent.ammo[drop.weapon_id] = mini(int(agent.ammo[drop.weapon_id]), Config.MEDIKIT_CARRY_MAX)
		agent.ammo[drop.weapon_id] = _mode_capped(drop.weapon_id, int(agent.ammo[drop.weapon_id]))   # EIN REGELWERK (E-R) (2026-11-23), M8: ELIMINATION Medikit 2, Launcher 4; sonst unverändert
		# DIE HAUPTWAFFE BLEIBT (Nutzer 2026-10-08: „wenn ich eine Waffe aufhebe, ist sie nicht primär“ – die Waffe, die er vorher
		# hatte, bleibt Hauptwaffe): Eine aufgehobene Waffe kommt nur in die Ausrüstung. Kachel und Hand ändern sich nicht, auch
		# nicht gezogen/weggesteckt; die neue wählt man im Inventar oder mit Strg+Zahl. Ausnahme leere Hand (abgelegt): Dann wird
		# sie gewählt (weggesteckt, wie die leere Hand war) – sie hat ja eben ihr Feld bekommen.
		if not belt and old == "":
			agent.weapon_name = drop.weapon_id
		_tag_in(agent, drop.weapon_id, drop.tag)   # Missionswaffe: der Tag reist mit (TAG_META); ammo_only nimmt keine getaggte
	_remove(drop)
	if notoriety != null:
		# AUFHEBEN FÄLLT NUR AUF, WENN ES JEMAND SIEHT (Nutzerwunsch 2026-10-11: „wenn jemand sieht wie ich eine waffe aufhebe
		# macht mich das verdächtig“). report_witnessed zählt nur mit Zeugen im Sichtkegel; ungesehen kostet das Bücken nichts
		# mehr (früher EVENT_WEAPON_TAKEN × UNSEEN_FACTOR, als hätte es jemand gehört). Gesehen hebt derselbe Aufruf den Wert
		# dazu auf mindestens VERDÄCHTIG (suspicious = true: GESEHEN = VERDÄCHTIG mit DENSELBEN Zeugen – eine zweite, gedeckelte
		# Suche über seen_floor fand manchmal keinen, dann gab es Punkte ohne VERDÄCHTIG); erst der Betrag, dann der Mindestwert,
		# damit „mindestens 30“ nicht zu „30 + 10“ wird.
		# GÜRTELAUSRÜSTUNG (Medikit) ist keine Waffe: zählt gesehen wie bisher, macht aber nicht verdächtig.
		notoriety.report_witnessed(agent, notoriety.EVENT_WEAPON_TAKEN, agent.global_position, "" if belt else "pickup",
			not belt)
	if _sfx != null:
		_sfx.play_file_at(Config.SFX_WEAPON_TAKE, agent.global_position, 0.08)
	if _banner != null:
		if ammo_only:
			_banner.post_for(agent, AMMO_TEXT % [Weapons.display_name(drop.weapon_id).to_upper(), drop.ammo], GLOW_COLOR)
		else:
			_banner.post_for(agent, "%s PICKED UP (%d)" % [Weapons.display_name(drop.weapon_id).to_upper(), drop.ammo],
				GLOW_COLOR)
	picked_up.emit(agent, drop.weapon_id)
	drop_taken.emit(agent, drop)


## Strg+Klick möglich? Eine gewöhnliche Waffe mit Munition, ohne Tag (_ammo_weapon), deren Art er trägt (_loads).
static func _merges(agent, drop: Drop) -> bool:
	return _ammo_weapon(drop) and _loads(agent, drop.weapon_id)


## Taugt dieses Fundstück zum Einschmelzen? Kein Koffer, keine Missionswaffe (Tag), kein Gürtel – und eine Waffe MIT Munition: Das
## MD-9 hat keine (full_ammo 0 = unbegrenzt), Strg+Klick vernichtete es sonst gegen „+0 AMMO“. Dann wird es ein Aufheben.
static func _ammo_weapon(drop: Drop) -> bool:
	return not drop.cargo and drop.tag == "" and not Weapons.is_item(drop.weapon_id) \
		and WeaponStats.full_ammo(drop.weapon_id) > 0


## Hat die erste Waffe dieser Art ein Feld im Raster (agent.inv_at)?
static func _has_field(agent, weapon_id: String) -> bool:
	var cells: Variant = agent.get("inv_at")
	return cells is Dictionary and (cells as Dictionary).has(weapon_id)


## KOFFER & CO. (Drop.cargo) nach dem Bücken: ins Inventar-Raster (agent.add_cargo, mit dem Tag der Mission) – und in die linke
## Hand, wenn sie noch frei ist (zu sehen ist cargo[0]). Waffe, Hand, Ausrüstung und gezogen/weggesteckt bleiben, wie sie sind.
## Aufmerksamkeit GENAU wie beim Aufheben einer Waffe (Nutzer 2026-10-11: gesehen = verdächtig) – einen Koffer aus einer
## Zentrale zu tragen ist Diebstahl.
## Kein picked_up: Dessen Empfänger lesen eine Waffen-ID; drop_taken (die Mission will wissen, WELCHES Stück) kommt wie immer.
## Kein Platz (add_cargo false; take hat vorher gefragt): Er bleibt liegen.
func _take_cargo(agent, drop: Drop) -> void:
	if not bool(agent.add_cargo(drop.weapon_id, drop.tag)):
		drop.taken = false
		_no_room(agent)
		return
	# Netz-ID wandert mit (Multiplayer Stufe 0, 2026-11-17): add_cargo hängt den Eintrag hinten an
	if drop.net_id != 0 and not agent.cargo.is_empty():
		agent.cargo[agent.cargo.size() - 1]["net_id"] = drop.net_id
	_remove(drop)
	if notoriety != null:
		notoriety.report_witnessed(agent, notoriety.EVENT_WEAPON_TAKEN, agent.global_position, "pickup", true)
	if _sfx != null:
		_sfx.play_file_at(Config.SFX_WEAPON_TAKE, agent.global_position, 0.08)
	if _banner != null:
		_banner.post_for(agent, "%s PICKED UP" % Cargo.display_name(drop.weapon_id).to_upper(), GLOW_COLOR)
	drop_taken.emit(agent, drop)


## Aufheb-Auftrag dieses Agenten verwerfen (persuade_orders.gd und main.gd: ein neuer Befehl ersetzt ihn). Ohne
## das holte _run_errand den Agenten noch bis zu WALK_TIMEOUT Sekunden lang alle 0,6 s zur Waffe zurück, mitten
## durch jeden anderen Befehl. Kein Auftrag: nichts zu tun.
func cancel(agent) -> void:
	for errand in _errands.duplicate():
		if errand.agent == agent:
			_errands.erase(errand)


## Kann diese Figur gerade etwas aufheben oder ablegen? Agenten fragen is_alive() (Lebenspunkte), Passanten
## (Gefolgsleute) haben die Abfrage nicht – für sie zählt is_dead. Ein Aufruf von is_alive() auf einem Passanten
## bräche das Skript ab; darum geht jede solche Frage in dieser Datei hierüber.
static func _able(who) -> bool:
	if who == null or not is_instance_valid(who) or who.is_dead:
		return false
	if who.has_method("is_psycho") and who.is_psycho():
		return false  # Psycho (Psychogas): hebt nichts auf und legt nichts ab
	if who.has_method("in_surgery") and who.in_surgery():
		# Auf dem OP-Tisch des CYBER LAB (agent.begin_surgery, Nutzer 2026-10-12: „In der Zeit kann ich den Agenten nicht
		# steuern“): kein Aufheben, kein Ablegen – ein laufender Aufheb-Weg endet im nächsten Takt (_run_errand)
		return false
	if who.has_method("is_alive"):
		return who.is_alive()
	return true


## Hat er Platz für dieses Stück? Agenten fragen ihr Inventar-Raster (agent.can_take: Gürtel immer; eine Waffe, die er schon trägt,
## braucht seit den Zweitstücken ebenfalls ein freies Feld – nur Strg+Klick lädt ohne Platz, _merges). Figuren ohne Raster
## (Gefolgsleute tauschen ihre eine Waffe, take_for_follower) haben immer Platz.
static func _has_room(who, weapon_id: String) -> bool:
	return not who.has_method("can_take") or bool(who.can_take(weapon_id))


## „Kein Platz“ melden (NO_ROOM_TEXT). Der Banner frischt dieselbe Meldung nur auf, statt sie zu stapeln.
## who (Multiplayer Stufe 3, 2026-11-18): Agent bzw. Befehlsgruppe – nur dessen Besitzer sieht es (notoriety_banner.post_for).
func _no_room(who = null) -> void:
	if _banner != null:
		_banner.post_for(who if who != null else [], NO_ROOM_TEXT, NO_ROOM_COLOR)


## Eine Meldung in denselben Banner (notoriety_banner) für Stellen, die das HUD nicht kennen – der Agent meldet so das Ende
## seiner Operation im CYBER LAB (agent._post_banner: „AGENT 2: CHEST IMPLANT INSTALLED“). Ohne Banner (Testszene): still.
## subject (Multiplayer Stufe 3, 2026-11-18, darf fehlen): Agent, dessen Besitzer die Meldung bekommt (post_for); ohne = lokal wie bisher.
func post_banner(text: String, color: Color, subject = null) -> void:
	if _banner != null:
		if subject != null:
			_banner.post_for(subject, text, color)
		else:
			_banner.post(text, color)


# ==============================================================================
#  GEFOLGSLEUTE (followers.gd)
# ==============================================================================

## Nächste LOSE Waffe für einen Gefolgsmann: kein Waffenlager (fixed, siehe Kopf), nicht schon gegriffen, von
## keinem anderen reserviert und nicht das Ziel eines Agenten-Auftrags (der Spieler geht vor). band hält die Suche
## auf der eigenen Etage (wie clear_around – eine Waffe drei Stockwerke höher liegt in der Draufsicht daneben).
## accept(weapon_id) -> bool wählt die Waffenart. anchor/anchor_radius: Sie muss auch nah genug am Trupp liegen,
## sonst liefe der Gefolgsmann ihm davon. Abstände als Quadrate; höchstens MAX_DROPS Einträge, vom Manager etwa
## einmal je Sekunde und Gefolgsmann gefragt – das Callable läuft erst für die, die alle Abstände bestehen.
func nearest_loose(from: Vector3, radius: float, band: float, accept: Callable, anchor := Vector3.INF,
		anchor_radius := INF) -> Drop:
	var best: Drop = null
	var best_d := radius * radius
	var anchor_sq := anchor_radius * anchor_radius
	for drop in drops:
		if drop.kept() or drop.taken or not is_instance_valid(drop.node):
			continue   # kept(): Lager der Zentralen, Koffer und Missionswaffen gehören dem Spieler
		if _claimed_by_other(drop, null):
			continue
		if _band_gap(drop.position, from) > band:
			continue   # andere Etage (am Hang über dem Boden gemessen)
		var d := drop.position.distance_squared_to(from)
		if d >= best_d:
			continue
		if anchor.is_finite() and drop.position.distance_squared_to(anchor) > anchor_sq:
			continue
		if _errand_target(drop) or not bool(accept.call(drop.weapon_id)):
			continue
		best = drop
		best_d = d
	return best


## Reservieren: Nur einer läuft zu einer Waffe. true, wenn sie jetzt diesem Gefolgsmann gehört.
func claim(drop: Drop, person) -> bool:
	if drop == null or drop.taken or drop.kept() or not drops.has(drop):
		return false
	if _claimed_by_other(drop, person) or _errand_target(drop):
		return false
	drop.claimed_by = person
	return true


## Reservierung zurückgeben (Abbruch, Tod, Freigabe). Nur die eigene – eine inzwischen fremde bleibt.
func unclaim(drop: Drop, person) -> void:
	if drop != null and drop.claimed_by == person:
		drop.claimed_by = null


## Liegt die Waffe noch da und ist sie noch für diesen Gefolgsmann reserviert? (Ein Agenten-Klick hebt die
## Reservierung auf, ein Agent kann sie aufgehoben haben, die Müllabfuhr oder die Obergrenze sie entfernt.)
func is_claimed_by(drop: Drop, person) -> bool:
	return drop != null and not drop.taken and drop.claimed_by == person and drops.has(drop)


## Hat ein ANDERER als person die Waffe reserviert? Ein freigegebener Reservierender zählt nicht mehr.
static func _claimed_by_other(drop: Drop, person) -> bool:
	var holder = drop.claimed_by
	return holder != null and holder != person and is_instance_valid(holder)


## Ist diese Waffe das Ziel eines Agenten-Auftrags? (höchstens ein Auftrag je Agent – vier Vergleiche)
func _errand_target(drop: Drop) -> bool:
	for errand in _errands:
		if errand.drop == drop:
			return true
	return false


## Der Gefolgsmann nimmt die Waffe – dieselbe Folge wie take() beim Agenten: sofort sperren, bücken, erst mit der
## Hand am Boden (REACH_DOWN) wechselt sie den Besitzer, danach noch einmal prüfen. Was er vorher trug, fällt an
## seine Füße (auch ein Medikit oder Persuadertron, das er nicht benutzen kann – so bleibt es für die Agenten).
## Das Modell baut diese Datei selbst (Passanten haben keinen weapon_name-Setter wie der Agent) und hängt es über
## pedestrian.equip() an; npc_combat.rearm() liest danach die Kampfwerte neu – sonst schösse er mit den Werten
## seiner alten Waffe weiter (die Kämpfer-Daten werden beim Anlegen einmal gemerkt).
## KEINE Aufmerksamkeit: Die Agenten heben auf, weil der Spieler es will, und das fällt Zeugen auf. Gefolgsleute
## tun es von selbst – würde es angerechnet, stiege die Fahndung, ohne dass der Spieler etwas getan hätte.
## Nicht mit await aufrufen: Der Manager fragt den Ausgang im nächsten Takt über weapon_name ab.
func take_for_follower(person, drop: Drop) -> bool:
	if drop == null or drop.taken or drop.kept() or not drops.has(drop) or not _able(person):
		return false
	if person.get("persuaded_by") == null or _claimed_by_other(drop, person):
		return false
	if combat_rules != null and bool(combat_rules.is_denied_id(drop.weapon_id)): return false   # EIN REGELWERK (E-R) (2026-11-23), M5: Gefolge nimmt nichts, was der Modus nicht zulässt (still)
	drop.taken = true   # sofort sperren, wie take()
	drop.claimed_by = person
	person.place_down = person.PLACE_TIME
	await get_tree().create_timer(REACH_DOWN).timeout
	if not _able(person) or person.is_down or person.displaced or person.get("persuaded_by") == null \
			or not drops.has(drop):
		drop.taken = false
		drop.claimed_by = null
		return false
	var old: String = person.weapon_name
	if old != "":
		place(old, person.global_position, int(person.ammo.get(old, WeaponStats.full_ammo(old))))
		person.ammo.erase(old)
	var model := WeaponModel.build(drop.weapon_id, _materials)
	person.equip(drop.weapon_id, model)
	person.ammo[drop.weapon_id] = drop.ammo
	_remove(drop)
	if npc_combat != null and npc_combat.has_method("rearm"):
		npc_combat.rearm(person)
	if _sfx != null:
		_sfx.play_file_at(Config.SFX_WEAPON_TAKE, person.global_position, 0.08)
	if _banner != null:
		_banner.post_for(person, "FOLLOWER: %s PICKED UP" % Weapons.display_name(drop.weapon_id).to_upper(), GLOW_COLOR)
	# picked_up bleibt den Agenten vorbehalten (Signatur "agent") – hier bewusst nicht gesendet.
	return true


# ==============================================================================
#  TAKT
# ==============================================================================

func _process(delta: float) -> void:
	var pt := Probe.start()
	_time += delta
	if (_caches_pending or not _unstocked.is_empty()) and _faction_squads != null:
		_caches_wait -= delta
		if _caches_wait <= 0.0:
			_caches_wait = CACHE_POLL
			# Nach 30 s aufgeben: Dann gibt es schlicht keine Zentrale (Testszene, alles eingestürzt).
			if _caches_pending and (_collect_caches() > 0 or _time > 30.0):
				_caches_pending = false
			_stock_ready()
	pt = Probe.lap("weapon_drops", "caches", pt)
	_sync_bodies()
	pt = Probe.lap("weapon_drops", "sync_bodies(%d)" % drops.size(), pt)
	_agent_tick -= delta
	if _agent_tick <= 0.0:
		_agent_tick = 0.5
		if _squad != null:
			for agent in _all_agents():   # alle Trupps (Multiplayer Stufe 0, 2026-11-17)
				if agent.is_dead and not agent.has_meta("weapons_spilled"):
					spill(agent)   # Agenten haben kein died-Signal (combat pollt genauso)
	if _errands.is_empty():
		return
	_tick -= delta
	if _tick > 0.0:
		return
	_tick = 0.15
	for errand in _errands.duplicate():
		_run_errand(errand, 0.15)
	Probe.lap("weapon_drops", "errands", pt)


## Wache Körper (gerade gefallen, weggeschossen, geschleudert): Mitte und Ring nachführen. Schlafende Waffen
## kosten hier nur die Abfrage; aus der Welt gefallene verschwinden.
## MISSIONSGEGENSTÄNDE (kept()) verschwinden so nie: Sie kommen an ihre letzte Ruhestelle zurück (home, gemerkt, sobald
## der Körper eingeschlafen ist) – ein Schwarzes Loch oder eine Explosion darf den Koffer werfen, aber nicht vernichten.
func _sync_bodies() -> void:
	for drop in drops.duplicate():
		var body := drop.node as RigidBody3D
		if body == null or not is_instance_valid(body):
			continue
		if drop.fixed:
			continue
		if body.sleeping:
			if drop.cargo or drop.tag != "":
				drop.home = drop.position   # liegt still: hierher zurück, falls er später aus der Welt fällt
			continue
		drop.position = body.global_position
		if drop.position.y - Terrain.height_at(drop.position.x, drop.position.z) < -20.0:   # unter dem Gelände
			if drop.kept():
				_recover(drop)
			else:
				_remove(drop)
			continue
		_place_ring(drop)


## Ein Missionsgegenstand ist aus der Welt gefallen: ruhig zurück auf den Boden an seiner letzten Ruhestelle (sonst dort,
## wo er hingelegt wurde – home ist ab place() gesetzt).
func _recover(drop: Drop) -> void:
	var body := drop.node as RigidBody3D
	var at: Vector3 = drop.home if drop.home.is_finite() else drop.position
	body.linear_velocity = Vector3.ZERO
	body.angular_velocity = Vector3.ZERO
	body.global_position = _ground(at) + Vector3.UP * (LIE_HEIGHT + 0.3)
	drop.position = body.global_position
	_place_ring(drop)


func _run_errand(errand: Errand, step: float) -> void:
	var agent = errand.agent
	if not _able(agent) or errand.drop.taken or not drops.has(errand.drop):
		_errands.erase(errand)
		return
	errand.time += step
	if errand.time > WALK_TIMEOUT:
		_errands.erase(errand)
		return
	# Das Ziel immer wieder setzen. Ein einmaliges move_to geht verloren, sobald irgendetwas anderes den
	# Agenten anfasst (Ankunftslogik des Trupps, Ausweichen, ein Gefecht) – dann bliebe er auf halbem Weg
	# stehen. Gemessen kam er ohne das nie näher als 3 bis 4 m an die Waffe heran.
	errand.repath -= step
	if errand.repath <= 0.0:
		errand.repath = 0.6
		# Unterwegs voll geworden (GIVE der Mission, Umräumen im Inventar): gleich melden und den Weg aufgeben, statt erst am
		# Fundstück – er läuft nur noch zum zuletzt gesetzten Punkt aus
		if not (errand.ammo_only and _merges(agent, errand.drop)) and not _has_room(agent, errand.drop.weapon_id):
			_errands.erase(errand)
			_no_room(agent)
			return
		agent.move_to(_walk_target(agent, errand.drop))
	var distance: float = agent.global_position.distance_to(errand.drop.position)
	var stuck: bool = agent.nav_agent != null and agent.nav_agent.is_navigation_finished()
	# Festgelaufen greift er nur auf SEINER Höhe zu: Eine Etage darüber lag der Koffer sonst 3,1 m entfernt in Reichweite –
	# der Agent stand unten vor dem Haus und hob ihn durch die Decke auf (Durchspieltest 2026-10-27, ec01).
	if distance <= REACH or (distance <= REACH_STUCK and stuck and errand.time > 0.5 \
			and _band_gap(agent.global_position, errand.drop.position) < STUCK_BAND):
		_errands.erase(errand)
		take(agent, errand.drop, errand.ammo_only)


## Höhenabstand zweier Punkte für Höhenbänder: mit Gelände jeweils über dem Boden darunter gemessen (ein Hang ist
## keine andere Etage), ohne Gelände genau der alte Unterschied der y-Werte.
static func _band_gap(a: Vector3, b: Vector3) -> float:
	if not Terrain.active:
		return absf(a.y - b.y)
	return absf((a.y - Terrain.ground_at(a.x, a.z)) - (b.y - Terrain.ground_at(b.x, b.z)))


# ==============================================================================
#  MEHRSPIELER: FUNDSTÜCKE VOM HOST (Multiplayer Stufe 4, 2026-11-18 – VERTRAG mp4 Abschnitt 6 und 9.1)
# ==============================================================================
## HOST: place meldet jedes neue Stück über net_bus.drop_place({id, weapon, pos, tag, fixed, ammo}), _remove/release jedes
## verschwundene über net_bus.drop_gone(id, why) (why 0 = aufgehoben/verdrängt/weggeräumt, 1 = wird scharfe Ladung). Das Startpaket
## (replication_host._start_package) ruft net_snapshot_start: alle liegenden Stücke noch einmal – das ersetzt beim Mitspieler die
## Fundstücke, die seine Welt vor GO selbst ausgelegt hat (Mission, Waffenlager).
## MITSPIELER: set_puppet_mode(true) (ReplicationClient.setup) entfernt alle lokalen Stücke; danach entstehen sie nur noch über
## net_place (mit der Netz-ID des Hosts – Befehle wie PICKUP finden so dasselbe Stück) und verschwinden über net_gone. Keine Logik:
## spill legt nichts hin, place lehnt jeden anderen Aufruf ab, dropped wird nicht gemeldet.

func _net_dict(drop: Drop) -> Dictionary:
	return {"id": drop.net_id, "weapon": drop.weapon_id, "pos": drop.position, "tag": drop.tag, "fixed": drop.fixed,
		"ammo": drop.ammo}


func _net_announce(drop: Drop) -> void:
	if net_bus != null and is_instance_valid(net_bus) and net_bus.has_method("drop_place") and drop != null and drop.net_id != 0:
		net_bus.call("drop_place", _net_dict(drop))


func _net_gone_out(drop: Drop, why: int) -> void:
	if net_bus != null and is_instance_valid(net_bus) and net_bus.has_method("drop_gone") and drop.net_id != 0:
		net_bus.call("drop_gone", drop.net_id, why)


## Host: alle liegenden Stücke melden (Startpaket)
func net_snapshot_start() -> void:
	if net_bus == null:
		return
	for drop in drops:
		if not drop.taken:
			_net_announce(drop)


## Mitspieler: Puppen-Modus an (lokale Stücke weg) bzw. aus
func set_puppet_mode(on: bool) -> void:
	net_puppet = on
	if not on:
		return
	for drop in drops.duplicate():
		_remove(drop)
	bombs.clear()
	_errands.clear()


## Mitspieler: ein Stück des Hosts hinlegen (d wie _net_dict). Gibt es die ID schon, bleibt es beim vorhandenen.
func net_place(d: Dictionary) -> void:
	var id := int(d.get("id", 0))
	if id == 0:
		return
	for drop in drops:
		if drop.net_id == id:
			return
	var at: Variant = d.get("pos", Vector3.INF)
	if not (at is Vector3) or not (at as Vector3).is_finite():
		return
	_net_placing = true
	place(str(d.get("weapon", "")), at, int(d.get("ammo", -1)), bool(d.get("fixed", false)), Vector3.ZERO, true,
		str(d.get("tag", "")), id)
	_net_placing = false


## Mitspieler: Stück mit dieser Netz-ID entfernen; true = es lag hier
func net_gone(id: int) -> bool:
	for drop in drops:
		if drop.net_id == id:
			_remove(drop)
			return true
	return false


# ==============================================================================
#  EIN REGELWERK (E-R) (2026-11-23): TRAGEGRENZE JE MODUS (vorher „Vorratsdeckel“ nur im Versus, Versus 0.9 (E1) 2026-11-22)
# ==============================================================================

## Vorrat einer Art nach dem Modus gedeckelt (Modes.ammo_cap, M8: ELIMINATION Medikit 2, Launcher 4; -1 = kein Deckel – Kampagne
## und Free Roam). In jedem Spiel gerufen (take); ohne Deckel kommt amount unverändert zurück.
func _mode_capped(weapon_id: String, amount: int) -> int:
	var cap := Modes.ammo_cap(game_mode, weapon_id)
	return amount if cap < 0 else mini(amount, cap)
