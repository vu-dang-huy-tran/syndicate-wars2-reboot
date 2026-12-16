extends "res://scripts/characters/walker.gd"
## agent.gd – Spieler-Agent: Nummer über dem Kopf, Auswahlring, Lebenspunkte, Waffe.

signal health_changed
signal weapon_changed
## Getragene Missionsgegenstände geändert (cargo, unten) – die Agentenkachel zeichnet ihre Koffer-Chips neu (agent_panel.gd)
signal cargo_changed
## INVENTAR geändert (inventory.gd – Nutzer 2026-10-12: „Items so machen wie bei Diablo 2“): Inhalt oder Lage im Raster,
## Koffer in der Hand. Kommt auch bei jedem cargo_changed. Das Inventarfenster (weapon_picker.gd) zeichnet danach neu; einen
## reinen Waffenwechsel meldet weiter weapon_changed.
signal inventory_changed
## CHIRURGIE im CYBER LAB (Nutzer 2026-10-12: „Das Einbauen der Teile dauert Zeit, so 2 Minuten pro Teil. In der Zeit kann
## ich den Agenten nicht steuern.“): Beginn und Ende einer Operation (begin_surgery, _finish_surgery, Tod). Die Restzeit fragt
## die Anzeige selbst ab (surgery_info) – kein Signal je Bild.
signal surgery_changed

const Names = preload("res://scripts/data/names.gd")
const MARKER_SHADER := preload("res://shaders/squad_marker.gdshader")
const MaterialLibrary = preload("res://scripts/util/material_library.gd")
const MeshFactory = preload("res://scripts/util/mesh_factory.gd")
const WeaponModel = preload("res://scripts/characters/weapon_model.gd")
const CloneFx = preload("res://scripts/effects/clone_fx.gd")
const Weapons = preload("res://scripts/data/weapons.gd")
const WeaponStats = preload("res://scripts/combat/weapon_stats.gd")
const Cargo = preload("res://scripts/data/cargo.gd")
const Inventory = preload("res://scripts/data/inventory.gd")
## CYBER LAB in der Stadt (cyber_labs.gd): begin_surgery legt den Agenten auf den OP-Tisch, install_mod setzt die gekaufte
## Stufe am Ende der Operation um
const AgentMods = preload("res://scripts/characters/agent_mods.gd")
## Die OP-RÖHRE (Nutzer 2026-10-12: „eine Röhre fährt von der Decke herunter und umschließt den Agenten“, „man sieht einen
## Roboterarm … nur Schatten“, „er schwebt in der Röhre, alle Gliedmaßen ausgestreckt“): begin_surgery hängt sie an. Sie
## liest surgery_info() und is_dead selbst jedes Bild und räumt sich am Ende bzw. beim Tod selbst ab – die Pose gilt nur fürs
## Bild, am Spielzustand ändert sie nichts.
const SurgeryTube = preload("res://scripts/effects/surgery_tube.gd")

const NUMBER_COLOR := Color(0.3, 0.95, 1.0)
const NUMBER_COLOR_IDLE := Color(0.45, 0.55, 0.7)
## Bannerfarbe „IMPLANT INSTALLED“ (_finish_surgery)
const SURGERY_DONE_COLOR := Color(0.45, 1.0, 0.6)

var number := 1
## BESITZER (Multiplayer Stufe 0, 2026-11-17): Spieler-Nummer des Trupps, 1 = lokaler Spieler. squad.spawn setzt ihn; Befehle
## (Commands) gelten nur für Agenten ihres Spielers, Banner zeigt nur der lokale Spieler (_post_banner).
var owner_player := 1
## LOKALER SPIELER (Multiplayer Stufe 1, 2026-11-17): Spieler-Nummer dieses Rechners, gesetzt von Squads.set_local_player
## (Einzelspieler 1, Mitspieler 2..4). _post_banner zeigt nur Meldungen seiner Agenten.
static var local_owner := 1
## Waffen-ID aus scripts/data/weapons.gd
var weapon_name := "":
	set(value):
		weapon_name = value
		# SICHERHEITSNETZ: Die Waffe in der Hand hat immer ein Feld im Raster (siehe inv_at). Bekommt die Hand eine Waffe von
		# außerhalb der Ausrüstung (Regie, ein künftiger Weg), wird sie hier eingeräumt, solange Platz ist. Sonst hängt
		# carried_weapons() sie hinten an – Strg+Zahl und Polizei-Scan sehen sie so oder so.
		if loadout_limited and value != "" and not inv_at.has(value) and Inventory.in_grid(value):
			add_to_loadout(value)
		weapon_changed.emit()

## false = Waffe weggesteckt (Rechtsklick auf die Waffen-Kachel). Agenten starten unauffällig mit
## weggesteckter Waffe – eine offen getragene Waffe fällt auf (notoriety.gd).
var weapon_drawn := false:
	set(value):
		weapon_drawn = value
		weapon_changed.emit()
var max_health := 100.0
## AUSRÜSTUNG: Die Waffen und Gürtelstücke, die dieser Agent bei sich hat – in einer Mission die Vorgabe (mission_runner.gd →
## set_loadout), im freien Spiel aus dem Katalog gefüllt (ensure_inventory). Waffenauswahl (weapon_picker), Schnellwahl
## (main._quick_weapon) und was beim Tod herausfällt (weapon_drops._inventory) richten sich danach; Aufheben nimmt eine Waffe
## dazu, Ablegen nimmt sie heraus (weapon_drops.take / drop_from). Die Reihenfolge ist die der Vergabe (first_wieldable) – die
## Schnellwahl folgt dagegen dem Raster (carried_weapons).
## loadout_limited = false heißt: der ganze Katalog wie früher im freien Spiel. Das gibt es nur noch bis ensure_inventory (Ende
## von setup_agent, set_loadout mit leerer Liste) – seit dem Inventar-Raster trägt JEDER Agent eine echte Ausrüstung. Eine
## LEERE Liste heißt dann: Er hat eben nichts mehr (letzte Waffe abgelegt), nicht plötzlich alles.
var loadout: Array[String] = []
var loadout_limited := false
## INVENTAR-RASTER (inventory.gd – Nutzer 2026-10-12: „Items so machen wie bei Diablo 2: ich habe ein Rechteck, das ist mein
## Inventar. Waffen haben eine gewisse Größe.“): Waffen-ID -> linkes oberes Feld (Vector2i) für jede mitgeführte Waffe, AUCH
## für die in der Hand. Sie bleibt im Raster liegen (dort abgedunkelt): Ein Waffenwechsel mit Strg+Zahl kann so mitten im
## Gefecht nie an fehlendem Platz scheitern, und carried_weapons() zählt weiter alles, was er trägt (Polizei-Scans).
## Gürtelausrüstung (Medikits) hat kein Feld; Koffer merken ihres im eigenen Eintrag ("at", siehe cargo).
var inv_at: Dictionary = {}
## Die Ausrüstung stammt aus dem ganzen Katalog (ensure_inventory), nicht aus Vorgabe oder Besitz. Am Missionsende darf davon
## nichts als „behalten“ in den Besitz wandern – früher hielt das loadout_limited = false ab (mission_runner._record_result).
var catalog_kit := false
## Waffen, die er aus dem Katalog-Kit abgelegt hat (remove_from_loadout) – ein Brust-Ausbau füllt neue Felder aus dem Katalog
## (refit_inventory), aber nicht mit dem, was schon am Boden liegt (sonst gäbe es dieselbe Waffe zweimal).
var _catalog_out := {}
## MISSIONSGEGENSTÄNDE (Koffer & Co., cargo.gd – Nutzer 2026-10-12: „in einer Mission muss ich einen Koffer aus einer Zentrale
## stehlen und zu einem Punkt bringen“). Je Eintrag {"id": Kennung aus cargo.gd, "tag": Missionsgegenstand (items[].id) oder "",
## "at": Feld im Inventar-Raster (Vector2i)}. GETRENNT von loadout und ammo: Ein Koffer ist keine Waffe – Strg+Zahl und die
## Missionsausrüstung sehen ihn nie, und er gilt im freien Spiel genau wie in der Mission. Platz im Raster braucht er trotzdem
## (add_cargo: kein Platz = nicht aufgehoben). Hinein und heraus geht es über weapon_drops (take, drop_cargo, spill beim Tod);
## der Tag wandert dabei mit, damit die Mission IHREN Koffer wiederfindet.
## Zu sehen ist cargo[0] in der linken Hand (_mount_cargo); cargo_to_hand holt einen anderen nach vorn, sein Feld bleibt.
var cargo: Array[Dictionary] = []
## Schlüssel eines Koffers in der Belegung (inventory.gd): "cargo:<Index in cargo>"
const CARGO_KEY := "cargo:"
## ZWEITSTÜCKE (Nutzer 2026-10-12: „ich kann nun auch Waffen aufheben, die ich schon habe, bis mein Inventar voll ist“): Jede weitere
## Waffe einer Art, die er schon trägt, liegt mit EIGENEM Feld im Raster und behält ihre eigene Munition und ihren Tag (Missionswaffe).
## loadout/inv_at/ammo zählen jede Art weiter EINMAL – die erste ist „die“ Waffe (Hand, Strg+Zahl, Polizei-Scan, Mitnahme in die
## nächste Mission). Je Eintrag {"id", "at": Vector2i, "ammo": int, "tag": String}. Hinein: weapon_drops.take (add_spare). Heraus:
## Ablegen (weapon_drops.drop_spare), Strg+Klick im Fenster (merge_spare: Munition in die Waffe der Art, Nutzer: „mit Strg+Klick
## wird die Munition zu meiner bestehenden Waffe addiert“), Tod (weapon_drops.spill). Fällt die erste Waffe weg, rückt das erste
## Zweitstück an ihre Stelle (remove_from_loadout). Eine neue Ausrüstung (set_loadout) beginnt ohne.
var spares: Array[Dictionary] = []
## Schlüssel eines Zweitstücks in der Belegung (inventory.gd): "spare:<Index in spares>"
const SPARE_KEY := "spare:"

var health := 100.0:
	set(value):
		health = clampf(value, 0.0, max_health)
		_refresh_injury()   # stark verletzt = nur noch gehen (walker._walk_only): sofort, nicht erst im 0,5-s-Takt
		health_changed.emit()
		if _ring_dim != null and health <= 0.0:
			_ring_dim.visible = false  # tote Agenten tragen keinen Ring mehr

var selected := false:
	set(value):
		if is_psycho():
			# Psycho-Agenten gehorchen nicht (go_psycho): bleiben abgewählt. Was der Spieler inzwischen will
			# (Zahl, Shift, Alle), gilt nach dem Anfall.
			_was_selected = value
			value = false
		selected = value
		if _ring != null:
			_ring.visible = selected
			_ring_dim.visible = not selected and is_alive()
		if _label != null:
			_label.modulate = PSYCHO_LABEL if is_psycho() else (NUMBER_COLOR if selected else NUMBER_COLOR_IDLE)

var _ring: MeshInstance3D
var _ring_dim: MeshInstance3D   # schwacher Ring, solange der Agent nicht ausgewählt ist
var _label: Label3D
var _materials: MaterialLibrary
var _weapon_node: Node3D
var _cargo_node: Node3D   # Modell von cargo[0]: linke Hand oder linke Hüfte (_mount_cargo), sonst null
var _cargo_id := ""       # wessen Modell _cargo_node gerade zeigt
var _cargo_at_hip := false   # hängt er gerade an der Hüfte (_cargo_wants_hip) statt in der Hand?
var _cargo_depth := 0.0      # Unterkante unter dem Griff (Cargo.hang_depth, Figur 1,8 m)
## > 0: getarnt (Clone Shield). DISGUISE_UNTIL_HIT = hält bis zum feindlichen Treffer (combat._damage_walker), sonst
## Restsekunden (Start als Klon mit Dauer aus dem Editor). Die gezogene Waffe ist auch getarnt sichtbar (Config.CLONE_SHOWS_WEAPON).
var disguise_time := 0.0
## Endlicher Platzhalter statt INF (sicher für ceili, int und JSON); zählt nicht herunter (combat._process)
const DISGUISE_UNTIL_HIT := 1.0e7
## CLONE SHIELD (clone_orders.gd, combat.clone_now): Der Agent trägt den Körper eines anderen Menschen. Gebaut wird
## eine KOPIE von dessen Körperteilen (Node.duplicate – Meshes und Materialien bleiben geteilt, es kostet nur Knoten).
## Der eigene Körper bleibt UNSICHTBAR am Agenten hängen und kommt beim Auffliegen zurück, samt Rig, Größe und Stimme.
## _own = {"rig", "roots", "height", "female"} solange geklont, sonst leer.
var _own := {}
var _clone_roots: Array = []   # Körperteile der Kopie (direkte Kinder des Agenten)
## Rolle und Geschlecht des Vorbilds (Info-Tafel), "" = eigenes Gesicht
var clone_role := ""
var clone_female := false
## Beruf des Vorbilds (Meta "trade" der Figur, "technician" bei den Technikern von power_repair.gd), "" = keiner.
## Nutzer 2026-10-13: „Ich kann den Kasten ausschalten, wenn ich als Reparateur geklont getarnt bin – ohne Verdacht.“
## Wer im Körper eines Technikers steckt, arbeitet an Stromkästen, ohne dass Zeugen es melden
## (power_orders.disguised_as_technician). Eigenes Feld statt clone_role: Ein Techniker ist Zivilist oder Mann einer
## Zentrale – die Rolle entscheidet weiter, wen die Tarnung täuscht, der Beruf nur, was am Kasten auffällt.
var clone_trade := ""
## Häuser, die das Vorbild betreten durfte (building_interiors: Meta "building_access") – gilt, solange der Klon
## getragen wird (clone_role nicht leer). So kommt man ohne Einbruchsmeldung hinein.
var clone_access: Array = []
var clone_of := ""   # Kennung des Vorbilds (Anzeige im Scan-Fenster)
## Das Vorbild selbst (untypisiert, kann freigegeben sein): Sieht es den Agenten in seiner Gestalt, ist die Tarnung weg
## (clone_orders._watch_originals, Nutzer 2026-10-11). Bei einer Rollenvorlage (Missionsstart) nur ein Bauteil außerhalb der Welt.
var clone_source = null
## Zählt die Klickbefehle des Spielers (main._handle_move_click). Eine Kontrolle, die beim Anhalten einen anderen Stand
## gemerkt hat, gilt als VERWEIGERT: Der Agent geht weiter (police_patrol, sweep_scans – Nutzer 2026-10-12).
var order_serial := 0
## AGGRESSIONS-REGLER (agent_stance.gd, Nutzer 2026-11-10): -1 ganz links (DEFENSIVE: nur Notwehr, Deckung, zurück zum Platz) … 0 Mitte
## (NEUTRAL: nie selbst, wie vorher) … +1 ganz rechts (AGGRESSIVE: verlässt den Platz, alle Bewaffneten). Stufenlos; nahe 0 rastet der
## Wert auf die Mitte (Config.STANCE_SNAP). Startwert: squad.spawn (Profil), mission_runner._place_squad (Mission).
signal stance_changed
var stance := 0.0:
	set(value):
		var v := clampf(value, -1.0, 1.0)
		if absf(v) < Config.STANCE_SNAP:
			v = 0.0
		if is_equal_approx(v, stance):
			return
		stance = v
		stance_changed.emit()
## Die Tarnung ist abgelaufen, aber der Agent liegt gerade (Betäubung, Hocke) – erst wenn er steht, kommt der eigene
## Körper zurück (_physics_process). Umbauen, während die Hocke das Rig stellt, ließe beide Körper halb gebeugt zurück.
var _restore_pending := false
var _last_hurt_ms := 0
var _was_selected := false   # Auswahl vor dem Psycho-Zustand (kommt danach zurück)
const PSYCHO_LABEL := Color(1.0, 0.35, 0.95)
## VON EINEM AUTO ERFASST (Wunsch 2026-09-25): Ein überlebender Agent fällt nicht um, er wird weggestoßen
## (walker.knock_down -> shove_away, Tempo nach Wagentempo); stirbt er, wird er zur Ragdoll. Ein Aufprall zählt
## EINMAL: traffic._run_over meldet jedes Physikbild, solange die Karosserie ihn berührt, und zog vorher jedes Mal
## Schaden ab. Gezählt in Physikbildern, nicht in Uhrzeit – so hält die Sperre auch bei ruckelndem Spiel.
const CAR_HIT_COOLDOWN_FRAMES := 48   # 0,8 s bei 60 Physikbildern je Sekunde
var _car_hit_until_frame := 0

## KÖRPER-MODIFIKATIONEN (CYBER LAB, agent_mods.gd – Nutzerwunsch 2026-10-05). Gesetzt NUR von AgentMods.apply
## (squad.spawn, Stufen aus dem Spielerprofil); alles ist mit dem Wert der Stufe 0 vorbelegt. Ohne Profil, im
## Editor-Test und für jede Figur, die kein Spieler-Agent ist, rechnet damit jede Stelle genau wie vorher: mal 1.0 ist
## in Gleitkomma exakt, Selbstheilung 0 springt gleich wieder hinaus, und gewürfelt wird nirgends.
## Ein geklonter Agent (wear_clone) behält sie – getauscht wird nur der Körper, nicht die Implantate.
## mods = Stufen je Körperteil ({"legs": 2, …}), leer = Original-Agent (Anzeige, Missionsende).
var mods := {}
## ARMS: Nachladezeit und Hitze je Schuss – combat.gd liest beides beim SCHÜTZEN, wo es die Werte aus WeaponStats
## holt (die Tabelle ist geteilt und wird nie für einen Agenten umgeschrieben).
var reload_mult := 1.0
var heat_mult := 1.0
## CHEST: Anteil des Schadens, der ankommt (apply_damage; in take_hit nur für den Autounfall, siehe dort). Die Brust bestimmt
## außerdem das INVENTAR-RASTER (grid_size).
var damage_taken_mult := 1.0
## CHEST (bis 2026-10-12 das eigene Teil HEART): Selbstheilung in HP/s (_vitals_refresh), ruht health_regen_pause Sekunden
## nach jedem Treffer. Ausdauer: walker.stamina_drain_mult / stamina_regen_mult.
var health_regen := 0.0
var health_regen_pause := 5.0
var _regen_wait := 0.0       # Spielzeit bis zur nächsten Heilung (zählt im 0,5-s-Takt von _vitals_refresh herunter)
## apply_damage hat den CHEST-Faktor schon angewandt und reicht den Treffer an take_hit weiter – dort nicht noch einmal
var _damage_scaled := false
## HEAD (bis 2026-10-12 EYES): Faktor auf die Streuung (aim_spread), Radius und Dauer des automatischen Scans (agent_scanner.gd)
var aim_mult := 1.0
var scan_range: float = Config.SCAN_AUTO_RANGE
var scan_time_mult := 1.0
## HEAD (bis 2026-10-12 BRAIN): Faktor auf die Dauer von Betäubung und Psycho (stun, go_psycho); police_persuasion = Stufe 3:
## der einfache Persuadertron bekehrt auch Polizei (persuades_police, gefragt von combat.persuade_check).
var status_time_mult := 1.0
var police_persuasion := false
## CHIRURGIE (begin_surgery): {"part", "level", "left", "total"} solange operiert wird, sonst leer
var _surgery := {}
## STROM IM LABOR (Nutzer 2026-10-13: „kein Strom … keine OP mehr möglich“): Ohne Strom steht die OP-Uhr (_surgery_tick, Eintrag
## "paused" in _surgery) und die Röhre dimmt (surgery_tube liest "paused" aus surgery_info); kommt der Strom zurück, läuft sie weiter.
## Geprüft wird alle SURGERY_POWER_TICK s, nicht je Bild. cyber_labs.gd wird zur Laufzeit geladen – kein preload in jeder Figur.
const SURGERY_POWER_TICK := 0.25
const SURGERY_PAUSE_COLOR := Color(1.0, 0.6, 0.2)
const CYBER_LABS_PATH := "res://scripts/world/cyber_labs.gd"
static var _cyber_labs: Script = null
var _surgery_power_t := 0.0


## Nummer, Waffe, Auswahlring und Kopf-Label anlegen (nach setup() aufrufen).
func setup_agent(p_number: int, p_weapon: String, materials: MaterialLibrary) -> void:
	number = p_number
	weapon_name = p_weapon
	bumps_furniture = true  # Agenten rennen leichte Möbel um (walker.gd / props.bump_at)
	kicks_furniture = true  # und treten schwere Stücke weg, die den Weg zu lange sperren (props.push_from)

	var ring_mesh := PlaneMesh.new()
	ring_mesh.size = Vector2(1.86, 1.86)
	var active := ShaderMaterial.new()
	active.shader = MARKER_SHADER
	var inactive := ShaderMaterial.new()
	inactive.shader = MARKER_SHADER
	inactive.set_shader_parameter("selected", false)
	_ring = MeshFactory.instance(ring_mesh, active, Vector3.UP * 0.055, false)
	_ring_dim = MeshFactory.instance(ring_mesh, inactive, Vector3.UP * 0.055, false)
	add_child(_ring)
	add_child(_ring_dim)

	# Nummer schwebt über dem Kopf, ist immer lesbar und durch Gebäude hindurch sichtbar
	_label = Label3D.new()
	_label.text = str(number)
	_label.font_size = 32
	_label.pixel_size = 0.0006
	_label.fixed_size = true
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.no_depth_test = true
	# Über der Röntgen-Einfärbung bleiben die lokalen Agentennummern lesbar.
	_label.render_priority = Material.RENDER_PRIORITY_MAX
	_label.outline_render_priority = Material.RENDER_PRIORITY_MAX - 1
	_label.outline_size = 10
	_label.outline_modulate = Color.BLACK
	_label.position = Vector3(0.0, Config.AGENT_HEIGHT + 0.5, 0.0)
	add_child(_label)

	selected = selected  # Setter anwenden -> Ring/Label passend einfärben

	_materials = materials
	weapon_changed.connect(_update_weapon_model)
	_update_weapon_model()
	# Ab hier hat jeder Agent ein echtes Inventar (im freien Spiel bis eben „der ganze Katalog“). Eine Mission legt danach ihre
	# Ausrüstung darüber (mission_runner._place_squad → set_loadout).
	ensure_inventory()


## Ausrüstung einer Mission setzen (unbekannte Waffen fallen weg, doppelte ebenso) und ins Raster packen (Inventory.pack: die
## großen zuerst, sonst zerstückeln kleine Teile die Zeilen). Was nicht mehr hineinpasst, trägt er NICHT – mit Warnung; die
## Waffenkammer des Briefings lässt es gar nicht erst so weit kommen. Gestutzt wird VORHER in der Reihenfolge der Liste
## (Inventory.fit_in_order): Es fallen hintere Stücke weg, nie die erste Waffe (die in der Hand) – pack allein ließ bei zu
## vollen Autorenlisten gerade sie liegen. Dieselbe Rechnung meldet die Prüfung im Editor (mission_data).
## Das Raster ist SEINES (grid_size: Brust-Stufe – Nutzer 2026-10-12): Die Mods stehen seit squad.spawn fest, die
## Waffenkammer rechnet mit derselben Stufe aus dem Profil. Ohne Brust-Mod (auch im Editor-Testlauf) 8 x 4.
## Eine leere Liste heißt hier wie im Missionsformat: alles wie im freien Spiel (ensure_inventory).
func set_loadout(weapon_ids: Array) -> void:
	loadout.clear()
	inv_at.clear()
	spares.clear()
	var ids: Array[String] = []
	for value in weapon_ids:
		var weapon_id := str(value)
		if Weapons.WEAPONS.has(weapon_id) and not ids.has(weapon_id):
			ids.append(weapon_id)
	loadout_limited = false
	catalog_kit = false
	if ids.is_empty():
		ensure_inventory()
		return
	var grid := grid_size()
	var fit := Inventory.fit_in_order(ids, grid)
	var packed := Inventory.pack(fit["kept"], grid)
	var placed: Dictionary = packed["placed"]
	for weapon_id: String in ids:
		if not Inventory.in_grid(weapon_id):
			loadout.append(weapon_id)   # Gürtel: ohne Feld
		elif placed.has(weapon_id):
			loadout.append(weapon_id)
			inv_at[weapon_id] = placed[weapon_id]
	var overflow: Array = (fit["dropped"] as Array) + (packed["overflow"] as Array)
	if not overflow.is_empty():
		push_warning("Agent %d: kein Platz im Inventar für %s – nicht mitgenommen" % [number, str(overflow)])
	loadout_limited = true
	_reseat_cargo()
	inventory_changed.emit()


## ALTE AGENTEN OHNE AUSRÜSTUNG (loadout_limited = false: „der ganze Katalog“ des freien Spiels) einmal in ein echtes Inventar
## umwandeln – 29 Waffen passen nicht in sein Raster (grid_size: 8 x 4 bis 10 x 8 je nach Brust-Stufe). Eingeräumt wird
## leicht nach schwer, solange es passt (Inventory.
## catalog_fill – dieselbe Rechnung zeigt das Briefing an: Strg+1 … Strg+9 bleiben damit dieselben leichten Stücke wie vorher),
## dazu der ganze Gürtel wie bisher. Die Waffe in der Hand MUSS mit: Findet sie keinen Platz mehr (Minigun, Flammenwerfer –
## schwer, also zuletzt dran), liegt sie zuerst unten rechts und der Rest wird drumherum gefüllt. Sie steht vorn in der
## Ausrüstung, damit first_wieldable sie wieder in die Hand gibt (mission_runner._place_squad bei leerer Missionsliste).
## Danach ist er loadout_limited, und jeder weitere Aufruf tut nichts – darum fragen die Inventar-Wege hier unten ihn vorher,
## ohne zu wissen, ob es nötig ist.
func ensure_inventory() -> void:
	if loadout_limited:
		return
	loadout.clear()
	inv_at.clear()
	spares.clear()
	var base := _cells()   # nur Koffer, die er schon trägt – sie behalten ihr Feld
	var hand: String = weapon_name if Weapons.has(weapon_name) and Inventory.in_grid(weapon_name) else ""
	var placed := Inventory.catalog_fill(hand, base, grid_size())
	_catalog_out.clear()
	if placed.has(hand):
		loadout.append(hand)
		inv_at[hand] = placed[hand]
	for weapon_id: String in Weapons.wieldable():
		if placed.has(weapon_id) and not loadout.has(weapon_id):
			loadout.append(weapon_id)
			inv_at[weapon_id] = placed[weapon_id]
	for item_id: String in Weapons.items():
		loadout.append(item_id)
	loadout_limited = true
	catalog_kit = true
	inventory_changed.emit()


## Trägt der Agent diese Waffe bzw. dieses Gürtelstück bei sich? (Vor ensure_inventory: alles.)
func carries(weapon_id: String) -> bool:
	return not loadout_limited or loadout.has(weapon_id)


## INVENTAR-RASTER dieses Agenten (Spalten x Zeilen) – folgt der BRUST-Stufe (Nutzer 2026-10-12: „Waffen sollen mehr Platz
## einnehmen und weniger Inventarplatz – es sei denn, du hast ein Chest-Upgrade“): 8 x 4 ohne Brust-Mod bis 10 x 8 auf Stufe 3
## (Inventory.grid_for). Gelesen aus mods, also erst NACH der Operation größer (install_mod), nicht schon beim Kauf. JEDE
## Rechnung mit dem Raster in dieser Datei gibt es mit; Inventarfenster (weapon_picker) und Kachel lesen es hier.
func grid_size() -> Vector2i:
	return Inventory.grid_for(AgentMods.level(mods, "chest"))


## BRUST-AUSBAU (grid_size ist gewachsen – install_mod, squad.spawn nach AgentMods.apply): Nichts wird umgeräumt, jedes Stück
## bleibt, wo es liegt (die Raster wachsen nur, inventory.gd). Dazu kommt, was bisher keinen Platz hatte: ein Koffer ohne Feld
## (_reseat_cargo), die Hand ohne Feld (Sicherheitsnetz im Setter von weapon_name) und beim KATALOG-KIT des freien Spiels
## (catalog_kit) die Waffen, die jetzt zusätzlich passen – leicht nach schwer in die neuen Felder, der Kofferplatz
## (Inventory.reserve_for) bleibt dabei frei wie beim ersten Füllen; was er abgelegt hat, kommt nicht zurück (_catalog_out).
## Eine Missionsausrüstung bekommt nichts geschenkt: Was der Autor vergab, ist schon da.
## fresh = true (squad.spawn): Das Kit wurde eben erst für das kleine Raster gefüllt und ist unberührt – dann ganz neu
## füllen, genau so, wie das Briefing es mit derselben Brust-Stufe anzeigt (BriefingData.free_kit).
func refit_inventory(fresh := false) -> void:
	if not loadout_limited:
		return   # noch „der ganze Katalog“: ensure_inventory füllt später gleich mit dem neuen Raster
	if fresh and catalog_kit and cargo.is_empty():
		loadout_limited = false
		ensure_inventory()
		return
	_reseat_cargo()
	if weapon_name != "" and Weapons.has(weapon_name) and Inventory.in_grid(weapon_name) and not inv_at.has(weapon_name):
		add_to_loadout(weapon_name)
	if catalog_kit:
		_fill_catalog_gaps()
	inventory_changed.emit()


## Katalog-Kit nach einem Brust-Ausbau auffüllen (refit_inventory): wie Inventory.catalog_fill leicht nach schwer auf den ersten
## freien Platz, nur um die liegenden Stücke herum.
func _fill_catalog_gaps() -> void:
	var grid := grid_size()
	var cells := _cells()
	var reserve := Inventory.reserve_for(grid)
	if reserve.has_area() and Inventory.fits(cells, reserve.size, reserve.position, "", grid):
		cells["_reserve"] = {"at": reserve.position, "size": reserve.size}
	for weapon_id: String in Weapons.wieldable():
		if loadout.has(weapon_id) or _catalog_out.has(weapon_id) or not Inventory.in_grid(weapon_id):
			continue
		var size := Inventory.size_of(weapon_id)
		var at := Inventory.find_spot(cells, size, "", grid)
		if at == Inventory.NONE:
			continue
		cells[weapon_id] = {"at": at, "size": size}
		loadout.append(weapon_id)
		inv_at[weapon_id] = at


## ALLE mitgeführten Waffen (ohne Gürtel und Koffer) in der LESEREIHENFOLGE DES RASTERS (Nutzer 2026-10-12: „Schnellauswahl mit
## Strg+1 bis 9 bleibt – dabei das Inventar von links nach rechts, Zeile für Zeile“). Strg+1 ist die erste davon
## (main._quick_weapon). Die Waffe in der Hand gehört dazu, sie liegt ja weiter im Raster – die Polizei (bystanders.scan_betrays)
## prüft genau diese Liste. Hätte die Hand doch einmal kein Feld (Sicherheitsnetz im Setter ohne Platz), kommt sie hinten dazu.
func carried_weapons() -> Array[String]:
	ensure_inventory()
	var result: Array[String] = Inventory.reading_order(_weapon_cells())
	if weapon_name != "" and Weapons.has(weapon_name) and not Weapons.is_item(weapon_name) and not result.has(weapon_name):
		result.append(weapon_name)
	return result


## Belegung des Rasters im Format von inventory.gd: Waffen unter ihrer ID, Koffer als "cargo:<Index>" (CARGO_KEY). Die
## Schlüssel der Koffer entstehen bei jedem Aufruf neu aus der Liste – nimmt remove_cargo_at einen heraus, rücken die übrigen
## einfach nach. ignore_key = das Stück selbst (Ziehen im Fenster: passt es woanders hin?).
func inventory_cells(ignore_key := "") -> Dictionary:
	ensure_inventory()
	return _cells(ignore_key)


func _cells(ignore_key := "") -> Dictionary:
	var cells := _weapon_cells(ignore_key)
	for i in cargo.size():
		var key := CARGO_KEY + str(i)
		var at: Variant = cargo[i].get("at", Inventory.NONE)
		if key != ignore_key and at is Vector2i and at != Inventory.NONE:
			cells[key] = {"at": at, "size": Inventory.size_of(String(cargo[i].get("id", "")))}
	_spare_cells(cells, ignore_key)
	return cells


## Zweitstücke in eine Belegung eintragen ("spare:<i>"). Nicht in _weapon_cells: Die Lesereihenfolge für Strg+Zahl zählt jede Art
## einmal (carried_weapons).
func _spare_cells(cells: Dictionary, ignore_key := "") -> void:
	for i in spares.size():
		var key := SPARE_KEY + str(i)
		var at: Variant = spares[i].get("at", Inventory.NONE)
		if key != ignore_key and at is Vector2i and at != Inventory.NONE:
			cells[key] = {"at": at, "size": Inventory.size_of(String(spares[i].get("id", "")))}


func _weapon_cells(ignore_key := "") -> Dictionary:
	var cells := {}
	for weapon_id: String in loadout:
		if weapon_id != ignore_key and inv_at.has(weapon_id):
			cells[weapon_id] = {"at": inv_at[weapon_id], "size": Inventory.size_of(weapon_id)}
	return cells


## Kann er dieses Stück aufheben (weapon_drops.take, _pick_agent)? Gürtelausrüstung immer (Ladungen in den Vorrat, gedeckelt),
## sonst nur mit einem freien Platz im Raster – auch eine Waffe, die er schon trägt: Sie wird ein Zweitstück (add_spare). Volles
## Inventar heißt: liegen lassen („NO ROOM IN INVENTORY“); nur Strg+Klick lädt ihre Munition ohne Platz (weapon_drops._merges).
func can_take(id: String) -> bool:
	if id == "" or not (Weapons.has(id) or Cargo.has(id)):
		return false
	if not Inventory.in_grid(id):
		return true
	ensure_inventory()
	return Inventory.find_spot(_cells(), Inventory.size_of(id), "", grid_size()) != Inventory.NONE


## Waffe oder Gürtelstück in die Ausrüstung aufnehmen (aufgehoben, GIVE der Mission). Eine Waffe bekommt den ersten freien Platz
## in Lesereihenfolge – so legt auch Diablo 2 ein aufgehobenes Stück ab. false = kein Platz, und dann kommt NICHTS dazu; wer
## aufhebt, fragt vorher can_take. Schon dabei: true ohne Änderung (die Munition legt der Aufrufer in den Vorrat).
func add_to_loadout(weapon_id: String) -> bool:
	if weapon_id == "" or not Weapons.has(weapon_id):
		return false
	ensure_inventory()
	if not Inventory.in_grid(weapon_id):
		if not loadout.has(weapon_id):
			loadout.append(weapon_id)   # Gürtel: ohne Feld
			inventory_changed.emit()
		return true
	if inv_at.has(weapon_id) and loadout.has(weapon_id):
		return true
	var at := Inventory.find_spot(_cells(weapon_id), Inventory.size_of(weapon_id), "", grid_size())
	if at == Inventory.NONE:
		return false
	if not loadout.has(weapon_id):
		loadout.append(weapon_id)
	inv_at[weapon_id] = at
	_catalog_out.erase(weapon_id)
	inventory_changed.emit()
	return true


## Herausnehmen (abgelegt, aus der Hand geschlagen): Das Feld wird frei. Trägt er ein Zweitstück dieser Art, RÜCKT ES NACH: Es
## wird die Waffe der Art (sein Feld, seine Munition in ammo – die Aufrufer haben die Munition der alten vorher gelöscht) und sein
## Eintrag kommt zurück, damit weapon_drops seinen Tag übernimmt. {} = keins nachgerückt.
func remove_from_loadout(weapon_id: String) -> Dictionary:
	ensure_inventory()
	var next := _spare_of(weapon_id)
	if next >= 0:
		var entry: Dictionary = spares[next]
		spares.remove_at(next)
		if not loadout.has(weapon_id):
			loadout.append(weapon_id)
		var at: Variant = entry.get("at", Inventory.NONE)
		if at is Vector2i and at != Inventory.NONE:
			inv_at[weapon_id] = at
		ammo[weapon_id] = maxi(int(entry.get("ammo", 0)), 0)
		inventory_changed.emit()
		return entry
	if not loadout.has(weapon_id) and not inv_at.has(weapon_id):
		return {}
	loadout.erase(weapon_id)
	inv_at.erase(weapon_id)
	if catalog_kit:
		_catalog_out[weapon_id] = true
	inventory_changed.emit()
	return {}


## Ein Stück im Fenster verschieben (Ziehen, weapon_picker.gd): key = Waffen-ID oder "cargo:<Index>", at = neues linkes oberes
## Feld. false, wenn es dort nicht ganz hineinpasst (Rand, ein anderes Stück) – dann bleibt alles, wie es war.
func move_item(key: String, at: Vector2i) -> bool:
	ensure_inventory()
	var size := Vector2i.ZERO
	var current: Variant = null
	var index := -1
	var spare := -1
	if key.begins_with(CARGO_KEY):
		index = _cargo_index(key)
		if index < 0:
			return false
		size = Inventory.size_of(String(cargo[index].get("id", "")))
		current = cargo[index].get("at", Inventory.NONE)
	elif key.begins_with(SPARE_KEY):
		spare = _spare_index(key)
		if spare < 0:
			return false
		size = Inventory.size_of(String(spares[spare].get("id", "")))
		current = spares[spare].get("at", Inventory.NONE)
	elif loadout.has(key) and inv_at.has(key):
		size = Inventory.size_of(key)
		current = inv_at[key]
	else:
		return false
	if current is Vector2i and current == at:
		return true
	if not Inventory.fits(_cells(), size, at, key, grid_size()):
		return false
	if index >= 0:
		cargo[index]["at"] = at
	elif spare >= 0:
		spares[spare]["at"] = at
	else:
		inv_at[key] = at
	inventory_changed.emit()
	return true


## Alter Weg (Waffenmenü vor dem Raster: eine Kachel auf eine andere ziehen) – jetzt ein TAUSCH der Felder, wenn beide am Platz
## des anderen ganz hineinpassen. Die Reihenfolge für Strg+Zahl folgt damit wie alles andere dem Raster.
func move_weapon(weapon_id: String, target_id: String) -> bool:
	if weapon_id == target_id or not inv_at.has(weapon_id) or not inv_at.has(target_id):
		return false
	var from: Vector2i = inv_at[weapon_id]
	var to: Vector2i = inv_at[target_id]
	var grid := grid_size()
	var cells := _cells()
	cells.erase(weapon_id)
	cells.erase(target_id)
	var size := Inventory.size_of(weapon_id)
	if not Inventory.fits(cells, size, to, "", grid):
		return false
	cells[weapon_id] = {"at": to, "size": size}
	if not Inventory.fits(cells, Inventory.size_of(target_id), from, "", grid):
		return false
	inv_at[weapon_id] = to
	inv_at[target_id] = from
	inventory_changed.emit()
	return true


## Die erste Waffe der Ausrüstung (in der Reihenfolge, wie der Editor sie vergeben hat), die man in die Hand nehmen kann und die
## ein Feld hat – "", wenn nur Gürtelausrüstung dabei ist (dann beginnt er mit leerer Hand).
func first_wieldable() -> String:
	for weapon_id: String in loadout:
		if not Weapons.is_item(weapon_id) and inv_at.has(weapon_id):
			return weapon_id
	return ""


## GEWICHT unten im Inventarfenster (Nutzer 2026-10-12: „statt Geld unten wie im Bild zeige das Gewicht an“), in kg: jede Waffe im
## Raster einmal, jeder Koffer, der Gürtel je LADUNG (drei Medikits wiegen dreimal so viel wie eins, leer gebraucht nichts).
func carried_weight() -> float:
	ensure_inventory()
	var total := 0.0
	for weapon_id: String in loadout:
		if not Inventory.in_grid(weapon_id):
			var charges := maxi(int(ammo.get(weapon_id, WeaponStats.full_ammo(weapon_id))), 0)
			total += charges * Inventory.weight_of(weapon_id)
		elif inv_at.has(weapon_id):
			total += Inventory.weight_of(weapon_id)
	if weapon_name != "" and Weapons.has(weapon_name) and not Weapons.is_item(weapon_name) and not inv_at.has(weapon_name):
		total += Inventory.weight_of(weapon_name)   # Hand ohne Feld (siehe carried_weapons)
	for entry: Dictionary in cargo:
		total += Inventory.weight_of(String(entry.get("id", "")))
	for entry: Dictionary in spares:
		total += Inventory.weight_of(String(entry.get("id", "")))   # jedes Zweitstück wiegt wie die Waffe
	return total


## Koffer nach einem Umbau der Waffen (set_loadout) wieder ins Raster: Wer noch frei liegt, bleibt; wer jetzt unter einer Waffe
## läge, bekommt den ersten freien Platz. Passt einer gar nicht mehr, behält er NONE – getragen bleibt er, nur ohne Feld (Warnung).
func _reseat_cargo() -> void:
	var grid := grid_size()
	var cells := _weapon_cells()
	_spare_cells(cells)
	for i in cargo.size():
		var size := Inventory.size_of(String(cargo[i].get("id", "")))
		var at: Variant = cargo[i].get("at", Inventory.NONE)
		var spot := Inventory.NONE
		if at is Vector2i and Inventory.fits(cells, size, at, "", grid):
			spot = at
		else:
			spot = Inventory.find_spot(cells, size, "", grid)
		cargo[i]["at"] = spot
		if spot == Inventory.NONE:
			push_warning("Agent %d: kein Platz im Inventar für %s" % [number, String(cargo[i].get("id", ""))])
			continue
		cells[CARGO_KEY + str(i)] = {"at": spot, "size": size}


## "cargo:<Index>" -> Index in cargo, -1 = kein gültiger Koffer-Schlüssel.
func _cargo_index(key: String) -> int:
	var tail := key.trim_prefix(CARGO_KEY)
	if not key.begins_with(CARGO_KEY) or not tail.is_valid_int():
		return -1
	var index := tail.to_int()
	return index if index >= 0 and index < cargo.size() else -1


## "spare:<Index>" -> Index in spares, -1 = kein gültiger Schlüssel.
func _spare_index(key: String) -> int:
	var tail := key.trim_prefix(SPARE_KEY)
	if not key.begins_with(SPARE_KEY) or not tail.is_valid_int():
		return -1
	var index := tail.to_int()
	return index if index >= 0 and index < spares.size() else -1


## Erstes Zweitstück dieser Art, -1 = keins.
func _spare_of(weapon_id: String) -> int:
	for i in spares.size():
		if String(spares[i].get("id", "")) == weapon_id:
			return i
	return -1


## ZWEITSTÜCK dazunehmen (weapon_drops.take – er trägt die Art schon): erster freier Platz in Lesereihenfolge, mit SEINER Munition
## (rounds) und seinem Tag. false = kein Platz, dann kommt nichts dazu.
func add_spare(weapon_id: String, rounds: int, tag := "") -> bool:
	if weapon_id == "" or not Weapons.has(weapon_id) or not Inventory.in_grid(weapon_id):
		return false
	ensure_inventory()
	var at := Inventory.find_spot(_cells(), Inventory.size_of(weapon_id), "", grid_size())
	if at == Inventory.NONE:
		return false
	spares.append({"id": weapon_id, "at": at, "ammo": maxi(rounds, 0), "tag": tag})
	inventory_changed.emit()
	return true


## Zweitstück index herausnehmen (Ablegen, weapon_drops.drop_spare). Gibt seinen Eintrag zurück, {} wenn es ihn nicht gibt.
func remove_spare_at(index: int) -> Dictionary:
	if index < 0 or index >= spares.size():
		return {}
	var entry: Dictionary = spares[index]
	spares.remove_at(index)
	inventory_changed.emit()
	return entry


## STRG+KLICK IM INVENTAR: die Munition dieses Zweitstücks in die Waffe der Art laden, das Stück verschwindet. Gibt die geladenen
## Schuss zurück, -1 = geht nicht (kein solches Stück, Missionswaffe mit Tag, die Art trägt er gar nicht mehr).
func merge_spare(index: int) -> int:
	if index < 0 or index >= spares.size():
		return -1
	var entry: Dictionary = spares[index]
	var weapon_id := String(entry.get("id", ""))
	# Waffe ohne Magazin (full_ammo 0 = unbegrenzt: Messer, Geräte): nichts zu laden – Zusammenführen hieße nur, das Stück
	# zu vernichten und ammo einen Zähler zu geben, den die Waffe nie hatte (Wunsch der Parallel-Sitzung 2026-10-13)
	if WeaponStats.full_ammo(weapon_id) <= 0:
		return -1
	if String(entry.get("tag", "")) != "" or not (loadout.has(weapon_id) or weapon_name == weapon_id):
		return -1
	var rounds := maxi(int(entry.get("ammo", 0)), 0)
	ammo[weapon_id] = int(ammo.get(weapon_id, WeaponStats.full_ammo(weapon_id))) + rounds
	spares.remove_at(index)
	inventory_changed.emit()
	return rounds


## Alle Zweitstücke weg (weapon_drops.spill: beim Tod sind sie herausgefallen).
func clear_spares() -> void:
	if spares.is_empty():
		return
	spares.clear()
	inventory_changed.emit()


## 3D-Waffe (eigenes Modell je Waffe, weapon_model.gd) passend zu weapon_name und weapon_drawn:
##   gezogen:     in der rechten Hand, Arm nach vorn im Anschlag (Ausrüstung locker tief gehalten)
##   weggesteckt: unsichtbar (weapon_model.gd, Kopf)
func _update_weapon_model() -> void:
	if _materials == null or rig.is_empty():
		return
	if _weapon_node != null:
		_weapon_node.queue_free()
		_weapon_node = null
	# Leere Hand: KEIN Modell. WeaponModel.build("") fiele auf die Uzi zurück – der Agent trüge nach dem
	# Ablegen unsichtbar eine Uzi weiter (weapon_drops.gd).
	if weapon_name == "":
		# Dieselben Werte wie WeaponModel.mount beim Wegstecken – sonst ging der Agent nach dem Ablegen mit
		# angewinkeltem, kaum schwingendem rechten Arm (Ellbogen und Schwung der alten Waffe)
		right_arm_pose = 0.0
		right_elbow_pose = 0.2
		right_arm_swing = 1.0
		left_arm_pose = 0.0
		left_elbow_pose = 0.2
		left_arm_inward = 0.0
		right_arm_inward = 0.0
		WeaponModel.set_hand(rig, 1, false)   # leere Hand: locker statt Faust (echte Körper)
		WeaponModel.set_hand(rig, 0, false)
		_mount_cargo()
		return
	_weapon_node = WeaponModel.build(weapon_name, _materials)
	# body_height statt AGENT_HEIGHT: Im geklonten Körper (wear_clone) ist die Hand eine andere
	WeaponModel.mount(self, _weapon_node, weapon_name, weapon_drawn, body_height / 1.8)
	_weapon_node.visible = _weapon_shown()
	# Erst NACH mount: Der Koffer überschreibt nur den linken Arm, und nur, wenn die Waffe ihn nicht braucht
	_mount_cargo()


# ==============================================================================
#  MISSIONSGEGENSTÄNDE (cargo.gd): tragen in der linken Hand
# ==============================================================================

## Einen Gegenstand dazunehmen (weapon_drops.take). tag = Missionsgegenstand, "" = keiner. Er bekommt den ersten freien Platz im
## Raster (Inventory.size_of: Koffer 3 x 2, Datenkern 1 x 2); false = kein Platz, er bleibt liegen.
func add_cargo(cargo_id: String, tag := "") -> bool:
	if cargo_id == "":
		return false
	ensure_inventory()
	var at := Inventory.find_spot(_cells(), Inventory.size_of(cargo_id), "", grid_size())
	if at == Inventory.NONE:
		return false
	cargo.append({"id": cargo_id, "tag": tag, "at": at})
	_cargo_refresh()
	return true


## Diesen Gegenstand in die linke Hand nehmen (Inventarfenster): Er wird cargo[0] und ist zu sehen (_mount_cargo); der bisherige
## rückt nach. Die Felder bleiben, wo sie sind – nur die Schlüssel "cargo:<i>" zählen danach neu.
func cargo_to_hand(index: int) -> void:
	if index <= 0 or index >= cargo.size():
		return
	var entry: Dictionary = cargo[index]
	cargo.remove_at(index)
	cargo.insert(0, entry)
	_cargo_refresh()


## Eintrag index herausnehmen (Ablegen über die Kachel, weapon_drops.drop_cargo). Gibt ihn zurück, {} wenn es ihn nicht gibt.
func remove_cargo_at(index: int) -> Dictionary:
	if index < 0 or index >= cargo.size():
		return {}
	var entry: Dictionary = cargo[index]
	cargo.remove_at(index)
	_cargo_refresh()
	return entry


## Den Gegenstand mit diesem Tag herausnehmen (Mission: REMOVE eines getragenen Gegenstands). false, wenn er ihn nicht hat.
func remove_cargo_tag(tag: String) -> bool:
	if tag == "":
		return false
	for i in cargo.size():
		if String(cargo[i].get("tag", "")) == tag:
			remove_cargo_at(i)
			return true
	return false


func has_cargo_tag(tag: String) -> bool:
	if tag == "":
		return false
	for entry: Dictionary in cargo:
		if String(entry.get("tag", "")) == tag:
			return true
	return false


## Alles weg (weapon_drops.spill: beim Tod ist es herausgefallen).
func clear_cargo() -> void:
	if cargo.is_empty() and _cargo_node == null:
		return
	cargo.clear()
	_cargo_refresh()


## Modell und Armhaltung neu: _update_weapon_model setzt den linken Arm erst so, wie die Waffe ihn will (WeaponModel.mount),
## und hängt den Koffer danach an – so kommt der Arm nach dem Ablegen auch wieder ins normale Schwingen.
func _cargo_refresh() -> void:
	_update_weapon_model()
	if cargo.is_empty() and _cargo_node != null:
		_drop_cargo_node()   # ohne Rig/Materialien (vor setup_agent) läuft _update_weapon_model nicht bis _mount_cargo
	cargo_changed.emit()
	inventory_changed.emit()   # Felder der Koffer hängen an der Liste (Schlüssel "cargo:<i>")


## Das Modell von cargo[0] anhängen (WeaponModel.mount_cargo): in die linke Hand – oder an die linke Hüfte, solange eine
## gezogene Zweihandwaffe die linke Hand am Lauf braucht. Läuft bei jedem _update_weapon_model, also auch nach jedem
## Körpertausch (wear_clone, _try_restore): Dort zieht der Koffer an die Hand des neuen Rigs um, statt mit dem
## unsichtbaren alten Körper zu verschwinden. Der Knoten heißt "Weapon_…": Die Effekte (Klon-Flackern, Bekehrungs-
## leuchten, Staubzerfall) lassen ihn dann wie die Waffe aus, und beim Tod fällt er ohnehin heraus (weapon_drops.spill).
func _mount_cargo() -> void:
	if cargo.is_empty():
		_drop_cargo_node()
		return
	if _materials == null or rig.is_empty():
		return
	var cargo_id := String(cargo[0].get("id", ""))
	if _cargo_node != null and (not is_instance_valid(_cargo_node) or _cargo_id != cargo_id):
		_drop_cargo_node()   # anderer Gegenstand vorn – oder der Knoten ging mit einem Körperteil verloren (Ragdoll, Gibs)
	if _cargo_node == null:
		_cargo_node = Node3D.new()
		_cargo_node.name = "Weapon_Cargo"
		_cargo_node.add_child(WeaponModel.build(cargo_id, _materials))
		_cargo_id = cargo_id
		_cargo_depth = WeaponModel.Cargo.hang_depth(cargo_id)
	var at_hip := _cargo_wants_hip()
	_cargo_at_hip = at_hip
	WeaponModel.mount_cargo(self, _cargo_node, at_hip, body_height / 1.8)
	# Auch an der Hüfte an: _process merkt, wann die linke Hand wieder frei ist (Leiche losgelassen)
	set_process(true)
	if not at_hip:
		_hang_cargo()


## Braucht die linke Hand gerade etwas anderes? Eine gezogene Zweihandwaffe stützt mit ihr den Lauf (WeaponModel.SUPPORT_*),
## oder der Agent schleift bzw. wirft eine Leiche (walker hauling / heave_time, corpse_haul.gd: beide Hände am Kragen) – der
## Koffer hinge dort hinter ihm in der Leiche. Dann hängt er solange an der linken Hüfte. Über get(): Das Schleifen baut eine
## andere Sitzung; fehlen die Felder, zählt nur die Waffe.
func _cargo_wants_hip() -> bool:
	if weapon_drawn and weapon_name != "" and WeaponModel.is_two_handed(weapon_name):
		return true
	var haul: Variant = get("hauling")
	var heave: Variant = get("heave_time")
	return (haul is bool and haul) or (heave is float and float(heave) > 0.0)


func _drop_cargo_node() -> void:
	if _cargo_node != null:
		if is_instance_valid(_cargo_node):
			_cargo_node.queue_free()
		_cargo_node = null
	_cargo_id = ""
	_cargo_at_hip = false
	set_process(false)


## Nur solange ein Koffer angehängt ist (set_process in _mount_cargo): Die Glieder bewegt walker im Physiktakt, gezeichnet
## wird danach – hier steht also die Haltung dieses Bildes schon fest. Wechselt die linke Hand ihre Aufgabe (Leiche gepackt
## oder losgelassen), wird umgehängt: _update_weapon_model setzt den Arm erst nach der Waffe und hängt den Koffer neu an.
func _process(_delta: float) -> void:
	if _cargo_node == null or not is_instance_valid(_cargo_node):
		set_process(false)   # kein Koffer (auch gleich nach _ready: Godot schaltet _process von selbst ein)
		return
	if _cargo_wants_hip() != _cargo_at_hip:
		_update_weapon_model()
		return
	if not _cargo_at_hip:
		_hang_cargo()


## Der Koffer hängt LOTRECHT unter der Hand, wie auch der Unterarm gerade steht: In der Hocke liegt der linke Unterarm auf
## dem Knie (walker SQUAT_LEFT_ARM), bei der Kontrolle sind die Hände oben, beim Zielen neigt sich der Arm – mit dem
## Unterarm gedreht stünde der Koffer dann waagerecht vom Knie ab. Die Länge zeigt in Blickrichtung des Oberkörpers.
## Eine Transformation je Bild und Agent, nur solange einer in der Hand hängt.
func _hang_cargo() -> void:
	if _cargo_node == null or not is_instance_valid(_cargo_node):
		set_process(false)
		return
	var hand := _cargo_node.get_parent() as Node3D
	if hand == null or not hand.is_inside_tree():
		return
	var s := body_height / 1.8
	var facing: Vector3 = global_transform.basis.z
	var upper = rig.get("upper")
	if is_instance_valid(upper) and upper is Node3D:
		facing = (upper as Node3D).global_transform.basis.z
	facing.y = 0.0
	if facing.length_squared() < 0.0001:
		facing = Vector3.BACK
	facing = facing.normalized()
	var hang := Basis(Vector3.UP.cross(facing), Vector3.UP, facing).scaled(Vector3.ONE * s)
	var grip: Vector3 = hand.global_transform * (WeaponModel.CARGO_GRIP * s)
	# NIE IM BODEN: In der Hocke mit einer Waffe im Anschlag setzt walker die LINKE Hand auf den Boden (SQUAT_REACH_ARM) –
	# der Koffer stünde dann zur Hälfte darin. So steht er auf dem Boden neben der Hand, bis sie wieder hochkommt.
	grip.y = maxf(grip.y, global_position.y + _cargo_depth * s + 0.01)
	_cargo_node.global_transform = Transform3D(hang, grip)


## Wo Schüsse starten: Mündung der gezogenen Waffe (muzzle in Modell-Einheiten, siehe weapon_stats.gd).
func muzzle_position(muzzle: float) -> Vector3:
	if _weapon_node == null:
		return global_position + Vector3.UP * (body_height * 0.6)
	return WeaponModel.muzzle_position(self, _weapon_node, weapon_drawn, muzzle)


## Treffer (auch eigene Explosionen): Lebenspunkte abziehen, bei starken Treffern umfallen.
func apply_damage(amount: float, push_direction: Vector3, knock := false) -> void:
	if is_dead:
		return
	if has_meta(&"cheat_god"): return   # Chat + Cheats (2026-11-22): GOD
	if rules_hook != null: amount = rules_hook.on_apply(self, amount, knock)   # Versus 0.9 (E1) Nacharbeit 2 (2026-11-22), EIN REGELWERK (E-R) (2026-11-23): JEDER Schaden -> CombatRules (an combat vorbei: Täter, R1, R5)
	elif has_meta(&"vs_fall_cap") and _vs_fall(): amount = _vs_fall_amount(amount)   # Versus 0.9 (E1) (2026-11-22): R5 – Sturzdeckel je Marke
	# CHEST (agent_mods.gd): EINMAL hier, am Eingang für Kugeln, Laser, Flammen, Explosionen, Brand und Sturz.
	# Tödliche und umwerfende Treffer gehen weiter an take_hit – dort nicht noch einmal (_damage_scaled).
	# Was mindestens max_health abzieht, ist als SICHERER TOD gemeint und bleibt es: Explosion direkt daneben
	# (combat: max_health + 1), Kopfschuss und Unfall (+ 1000), Einsturz (1000), Missionsbefehl – mit 0,7 lebte der
	# Agent neben seiner eigenen Ladung weiter.
	if amount < max_health:
		amount *= damage_taken_mult
	if amount > 0.0:
		_regen_wait = health_regen_pause   # CHEST: Selbstheilung ruht nach jedem Treffer
	if knock or health - amount <= 0.0:
		_damage_scaled = true
		take_hit(push_direction, amount)
		_damage_scaled = false
	else:
		stagger(push_direction, amount)  # Rückstoß je Treffer, ohne umzufallen (walker.gd)
		health -= amount
		# Schrei nicht öfter als alle 0,7 s (Brand-Schaden kommt in Häppchen). Die Schwelle lag bei 3,0 –
		# und damit ÜBER dem, was ein NPC-Treffer anrichtet: Eine Uzi macht 7 Schaden mal
		# npc_combat.NPC_DAMAGE_FACTOR (0,3), also 2,1. Die Agenten wurden beschossen und blieben stumm.
		if amount >= 1.0 and Time.get_ticks_msec() - _last_hurt_ms > 700:
			_last_hurt_ms = Time.get_ticks_msec()
			hurt.emit()


## Weggesteckt unsichtbar. Gezogen sichtbar – getarnt nur mit Config.CLONE_SHOWS_WEAPON (seit 2026-10-06: Schießen
## verrät den Klon nicht mehr, also hält er die Waffe auch sichtbar in der Hand).
func _weapon_shown() -> bool:
	return weapon_drawn and (disguise_time <= 0.0 or Config.CLONE_SHOWS_WEAPON)


## Hält die Tarnung bis zum Treffer (Clone Shield, Start als Klon mit Dauer 0)?
func disguise_open_ended() -> bool:
	return disguise_time >= DISGUISE_UNTIL_HIT * 0.5


## Tarnung setzen (Sekunden, DISGUISE_UNTIL_HIT = bis zum Treffer) oder aufheben (0). Aufheben kommt nur noch von
## combat: abgelaufene Editor-Dauer oder break_disguise (feindlicher Treffer, Hack-Zeugen). Jedes Mal fällt dabei
## auch der geklonte Körper (_try_restore).
func set_disguised(seconds: float) -> void:
	disguise_time = seconds
	if _weapon_node != null:
		_weapon_node.visible = _weapon_shown()
	if _label != null and not is_dead:   # die Nummer eines Toten bleibt dunkelrot (take_hit)
		if is_psycho():
			_label.modulate = PSYCHO_LABEL
		else:
			_label.modulate = Color(0.5, 0.9, 0.6) if seconds > 0.0 else (NUMBER_COLOR if selected else NUMBER_COLOR_IDLE)
	if seconds <= 0.0 and not _own.is_empty():
		_restore_pending = true
		_try_restore()


# ==============================================================================
#  CLONE SHIELD: FREMDER KÖRPER
# ==============================================================================

func is_cloned() -> bool:
	return not _own.is_empty()


## Den Körper von victim anziehen: Kopie seiner Körperteile an den Agenten hängen, das Rig darauf umstellen, den
## eigenen Körper (oder eine frühere Kopie) per Hologramm-Flackern ausblenden (clone_fx.gd). host = Knoten für die
## Begleiteffekte (combat). false, wenn es nichts zu kopieren gibt.
##
## WAS KOPIERT WIRD: die direkten Körperteile aus dem Rig – Hüften (Beine), Oberkörper (Rumpf, Arme, Kopf) und Schöße
## bzw. Rock. Die Waffe des Opfers ("Weapon_…") fliegt aus der Kopie, ebenso Overlays (Bekehrungs-Leuchten,
## Wärme-Markierung – die setzt vision_modes im nächsten Takt neu). Das Rig der Kopie entsteht aus dem des Opfers,
## Knoten für Knoten übersetzt; die gemerkten Grundstellungen (idle, arm_z, squat_base) werden mitkopiert, denn aus
## einer Haltung mitten im Schritt ließen sie sich nicht mehr richtig ablesen.
##
## fx = false (Start als Klon, mission_runner hinter dem Ladeschirm): sofortiger Tausch ohne CloneFx – kein Flackern,
## kein Licht und KEIN randf (der Würfelzustand der Stadt bleibt unberührt). victim darf eine Vorlage außerhalb des
## Baums sein. Sichtbarkeiten wie am Ende von CloneFx.finish: Kopie sichtbar, eigener Körper unsichtbar, eine frühere
## Kopie wird freigegeben.
func wear_clone(victim: Node3D, host: Node, fx := true) -> bool:
	if is_dead or victim == null or not is_instance_valid(victim) or rig.is_empty():
		return false
	var source = victim.get("rig")
	if not (source is Dictionary) or (source as Dictionary).is_empty():
		return false
	var roots := body_roots(source)
	if roots.is_empty():
		return false
	CloneFx.finish(self)
	_restore_pending = false
	var map := {}
	var copies: Array = []
	for root: Node3D in roots:
		var copy := root.duplicate() as Node3D
		_pair(root, copy, map)
		copies.append(copy)
	for copy: Node3D in copies:
		_clean_copy(copy)
		add_child(copy)
	var old_copies := _clone_roots
	if _own.is_empty():
		_own = {"rig": rig, "roots": body_roots(rig), "height": body_height, "female": female}
	rig = _map_rig(source, map)
	_clone_roots = copies
	body_height = float(victim.get("body_height"))
	# Hockte das Vorbild gerade (Waffe aufheben, Betäubung), steckt die Hocke in der Kopie: Hüften tief, Rumpf
	# abgesetzt. Genau wie end_squat zurück in den Stand.
	if rig.has("squat_base") and rig.has("idle"):
		_pose_squat(0.0, body_height / 1.8, float(rig["idle"]["base_y"]))
	female = bool(victim.get("female"))
	clone_role = String(victim.get("role"))
	clone_female = female
	clone_trade = str(victim.get_meta("trade", ""))   # auch eine Vorlage (Start als Klon) trägt das Meta
	clone_access = (victim.get_meta("building_access") as Array).duplicate() if victim.has_meta("building_access") else []
	# Kennung aus der stabilen Netz-ID des Opfers (Names.seed_of, Multiplayer Stufe 0) – ohne ID wie bisher aus get_instance_id
	clone_of = String(victim.get_meta("mission_unit")) if victim.has_meta("mission_unit") else Names.person_id(Names.seed_of(victim))
	clone_source = victim
	_update_weapon_model()
	if not fx:
		for copy: Node3D in copies:
			copy.visible = true
		if old_copies.is_empty():
			for root in _own["roots"]:
				if is_instance_valid(root):
					(root as Node3D).visible = false
		else:
			for root in old_copies:
				if is_instance_valid(root):
					(root as Node3D).visible = false
					root.queue_free()
		return true
	# Neu klonen, während schon geklont: die alte Kopie flackert weg und wird freigegeben, der eigene Körper wartet
	if old_copies.is_empty():
		CloneFx.transition(host, self, _own["roots"], copies, false, true)
	else:
		CloneFx.transition(host, self, old_copies, copies, true, true)
	return true


## Eigenen Körper zurück, sobald es geht: nicht an einer Leiche (die Ragdoll hängt an der Kopie – der Tote behält das
## fremde Gesicht) und nicht, solange Betäubung oder Hocke das Rig stellen.
func _try_restore() -> void:
	if not _restore_pending or _own.is_empty():
		_restore_pending = false
		return
	if is_dead:
		_restore_pending = false
		return
	if is_down or place_down > 0.0:
		return
	_restore_pending = false
	var old_copies := _clone_roots
	CloneFx.finish(self)
	rig = _own["rig"]
	body_height = float(_own["height"])
	female = bool(_own["female"])
	var own_roots: Array = _own["roots"]
	_own = {}
	_clone_roots = []
	clone_role = ""
	clone_trade = ""
	clone_access = []
	clone_of = ""
	_update_weapon_model()
	CloneFx.transition(get_parent(), self, old_copies, own_roots, true, false)


func _physics_process(delta: float) -> void:
	if not _surgery.is_empty():
		_surgery_tick(delta)
	if _restore_pending:
		_try_restore()
	super(delta)
	if Terrain.active and _ring != null and (_ring.visible or _ring_dim.visible):
		var p := global_position
		var up := Vector3.UP
		if not _on_floor_map() and absf(p.y - Terrain.ground_at(p.x, p.z)) < 0.45:
			up = Terrain.normal_at(p.x, p.z)
		var local_up := (global_basis.inverse() * up).normalized()
		var tilt := Quaternion(Vector3.UP, local_up)
		_ring.quaternion = tilt
		_ring_dim.quaternion = tilt


# ==============================================================================
#  GEHEN ODER RENNEN
# ==============================================================================
## Nutzerwunsch 2026-10-01: „einmal klick sie gehen, doppelklick sie rennen.“ Agenten rennen mit speed (6 m/s,
## Config.AGENT_SPEED); ein einfacher Klick auf den Boden schickt sie im GEHTEMPO (WALK_SPEED, Passanten gehen mit
## ~2,2 m/s), der Doppelklick im Renntempo wie bisher. Das Tempo steckt in walker.gait (siehe dort), NICHT in
## speed_factor – die Marschkolonne und das Gefolge rechnen damit.
##
## WEM GEHÖRT DAS GEHTEMPO? Nur dem Klickbefehl. Jeder andere Auftrag schickt den Agenten über move_to (Bekehren, Klonen,
## Auflösen, Verfolgen, Waffe aufheben, Einsteigen, Aufzug, Kampf, Sprengladung, Zwischensequenzen …) und stellt ihn damit
## von selbst auf Rennen zurück – eine einzige Stelle statt eines Aufrufs in jedem Auftrag. Das Gehtempo überlebt nur
## die Aufrufe des Trupps selbst (squad.gd setzt click_scope um seine eigenen move_to-Aufrufe und die der Marschkolonne:
## Spurpunkte der Folgenden, Plätze am Ziel) und die Türwege der Innenräume (building_interiors schreibt das Laufziel
## direkt, nicht über move_to – der Weg ins Haus gehört noch zum Klickbefehl).
const WALK_SPEED := 3.0
## Nur squad.gd setzt das, und nur um die eigenen Aufrufe herum (nie über ein Bild hinaus).
static var click_scope := false


## Anteil von speed, der dem Gehtempo entspricht (WALK_SPEED / speed = 0,5 bei 6 m/s)
func walk_gait() -> float:
	return clampf(WALK_SPEED / maxf(speed, 0.1), 0.1, 1.0)


## Gehen (true) oder Rennen (false) für den Klickbefehl, der gleich folgt bzw. schon läuft. Steht der Agent, gilt das
## neue Tempo sofort; läuft er, zieht gait mit GAIT_RATE nach (Doppelklick: kein Ruck).
func set_walking(on: bool) -> void:
	if not on and not can_run():
		on = true   # stark verletzt: Rennen verweigert (siehe health_fraction)
	gait_goal = walk_gait() if on else 1.0
	if _move_speed < 0.5:
		gait = gait_goal


func is_walking() -> bool:
	return gait_goal < 0.999


## STARK VERLETZT: Rennen wird verweigert (Nutzer 2026-10-01: „wenn figuren stark verletzt sind können die nur noch gehen“).
## set_walking(false) – Doppelklick (squad.run_upgrade) und jeder andere Renn-Klick – bleibt dann beim Gehen; das
## Zielsymbol zeigt Gehen (squad.selection_can_run). Ein laufender Renn-Befehl fällt über die Begrenzung in walker.gd auf
## Gehtempo, ohne dass hier etwas umgestellt wird: Wer geheilt wird, läuft den Befehl wieder im Renntempo zu Ende.
func health_fraction() -> float:
	return health / maxf(max_health, 1.0)


## Jeder Laufbefehl, der NICHT vom Trupp (click_scope) kommt, ist ein anderer Auftrag und läuft im Renntempo.
## AUF DEM OP-TISCH (in_surgery) gilt KEIN Laufbefehl – weder Klick noch Auftrag noch Regie (Nutzer 2026-10-12: „In der
## Zeit kann ich den Agenten nicht steuern“). Sonst liefe er nach dem Aufstehen einem Ziel von mitten in der Operation nach.
func move_to(target: Vector3) -> void:
	if in_surgery():
		return
	if gait_goal < 0.999 and not click_scope:
		gait_goal = 1.0
	super.move_to(target)


## Die direkten Körperteile einer Figur laut Rig: Hüften, Oberkörper, Schöße/Rock (humanoid_builder.build hängt genau
## diese an die Figur selbst, alles andere hängt darunter).
static func body_roots(source: Dictionary) -> Array:
	var out: Array = []
	for node in source.get("legs", []):
		if node is Node3D and is_instance_valid(node):
			out.append(node)
	var upper = source.get("upper")
	if upper is Node3D and is_instance_valid(upper):
		out.append(upper)
	for node in source.get("coat", []):
		if node is Node3D and is_instance_valid(node):
			out.append(node)
	return out


## Original -> Kopie, Knoten für Knoten (duplicate() hält die Reihenfolge der Kinder).
static func _pair(original: Node, copy: Node, map: Dictionary) -> void:
	map[original] = copy
	var count := mini(original.get_child_count(), copy.get_child_count())
	for i in count:
		_pair(original.get_child(i), copy.get_child(i), map)


## Aus der Kopie alles entfernen, was nicht zum Körper gehört: die Waffe des Opfers und fremde Overlays.
static func _clean_copy(node: Node) -> void:
	for child in node.get_children():
		if String(child.name).begins_with("Weapon_"):
			node.remove_child(child)
			child.queue_free()
			continue
		if child is Node3D and child.has_meta("skin_hidden"):
			# Das Vorbild war ein gehäuteter Passant (figure_skin.gd): seine starren Kernteile waren ausgeblendet, der Klon zeigt sie
			(child as Node3D).visible = true
			child.remove_meta("skin_hidden")
		if child is Node3D and child.has_meta("soft_hidden"):
			# Das Vorbild trug einen weichen Mantel (soft_coat.gd): Seine starren Teile waren ausgeblendet, das Abbild hat
			# keinen weichen Stoff und braucht sie
			(child as Node3D).visible = true
			child.remove_meta("soft_hidden")
		if child is MeshInstance3D:
			var mesh := child as MeshInstance3D
			mesh.material_overlay = null
			if mesh.has_meta("base_overlay"):
				mesh.remove_meta("base_overlay")
		_clean_copy(child)


## Rig des Opfers auf die Kopie übersetzen: Knoten über die Zuordnung, Listen Eintrag für Eintrag, gemerkte
## Grundstellungen als tiefe Kopie, Zahlen unverändert.
static func _map_rig(source: Dictionary, map: Dictionary) -> Dictionary:
	var out := {}
	for key in source:
		var value = source[key]
		if value is Node:
			out[key] = map.get(value)
		elif value is Array:
			var list: Array = []
			for item in value:
				list.append(map.get(item) if item is Node else item)
			out[key] = list
		elif value is Dictionary:
			out[key] = (value as Dictionary).duplicate(true)
		else:
			out[key] = value
	return out


## PSYCHO (Psychogas): Der Agent gehorcht nicht mehr – abgewählt (damit laufen alle Klick-, Auswahl- und
## Rechtsklick-Wege ins Leere), die Nummer leuchtet magenta. Danach ist er wieder ausgewählt, wenn er es vorher war.
func go_psycho(seconds: float) -> void:
	var fresh := psycho_time <= 0.0
	var was := selected
	super(seconds * status_time_mult)   # HEAD (agent_mods.gd): der Anfall ist kürzer
	if fresh and psycho_time > 0.0:
		selected = false     # der Setter merkt sich dabei false ...
		_was_selected = was  # ... gemeint ist die Auswahl von VOR dem Anfall
		health_changed.emit()  # Agentenleiste neu zeichnen (abgewählt) – selection_changed führe die Kamera


func _psycho_over() -> void:
	super()
	selected = _was_selected and not is_dead
	health_changed.emit()


# ==============================================================================
#  KÖRPER-MODIFIKATIONEN (agent_mods.gd): die Stellen, an denen sie wirken
# ==============================================================================

## EINBAU IM LAUFENDEN SPIEL (Nutzer 2026-10-12: „Zusatzteile kann man NUR in einem Gebäude namens CYBER LAB kaufen
## und einbauen“): cyber_labs.upgrade bucht vorher im Profil, hier kommt nur die Wirkung an den Agenten – seit der
## Chirurgie (begin_surgery, „etwa 2 Minuten pro Teil“) erst am ENDE der Operation (_finish_surgery).
## Alles außer dem Tempo schreibt AgentMods.apply aus den Stufen neu (jedes Feld absolut, nichts häuft sich an).
## CHEST: Das Raster wächst mit (grid_size) – refit_inventory lässt alles liegen und füllt nur neue Felder.
## LEGS: Das Renntempo steckt seit squad.spawn im GRUNDTEMPO speed, nie in speed_factor (das gehört der Marschkolonne
## und dem Gefolge, die es überschreiben bzw. zurückschreiben). Darum wird speed im Verhältnis neuer zu alter Faktor
## umgerechnet – derselbe Wert, als hätte squad.spawn ihn schon so gebaut –, samt der Obergrenze der Navigation
## (walker.setup: max_speed = speed × 3). Wer gerade im Gehtempo läuft, bleibt bei WALK_SPEED (gait aus walk_gait neu).
func install_mod(part: String, level: int) -> void:
	if not AgentMods.PARTS.has(part):
		return
	var merged := AgentMods.normalize(mods)
	var old_mult := AgentMods.speed_mult(merged)
	var old_grid := grid_size()
	merged[part] = clampi(level, 0, AgentMods.MAX_LEVEL)
	AgentMods.apply(self, merged)
	if grid_size() != old_grid:
		refit_inventory()
	var new_mult := AgentMods.speed_mult(merged)
	if new_mult != old_mult:
		speed *= new_mult / maxf(old_mult, 0.01)
		if nav_agent != null:
			nav_agent.max_speed = speed * 3.0
		if is_walking():
			gait_goal = walk_gait()
			gait = gait_goal
	inventory_changed.emit()   # das Inventarfenster zeigt die Stufen in seiner linken Spalte


# ==============================================================================
#  CHIRURGIE IM CYBER LAB (Nutzer 2026-10-12)
# ==============================================================================
## „Das Einbauen der Teile dauert Zeit, so 2 Minuten pro Teil. In der Zeit kann ich den Agenten nicht steuern.“
## cyber_labs.upgrade kauft die Stufe (in einer Mission vorläufig im Kassenbuch, erst der Sieg bucht sie ins Profil; im freien
## Spiel sofort) und ruft dann begin_surgery: Der Agent liegt
## seconds Sekunden SPIELZEIT betäubt im Labor (_physics_process zählt – die Pause hält die Uhr an), erst danach wirkt das
## Teil (install_mod) und er steht auf.
## WIE BETÄUBT: genau die Betäubung des Knockout-Gases (walker.stun, is_down = wahr) – jedes System behandelt ihn damit schon
## als handlungsunfähig: er läuft nicht, schießt nicht, sackt in die Hocke und steht am Ende wieder auf. Bewusst super.stun
## und NICHT stun hier unten: Das kürzte die Zeit mit dem HEAD-Faktor (status_time_mult). Nachgezogen wird jedes Physikbild
## (_surgery_tick), solange operiert wird – nichts beendet sie vorher; am Ende läuft sie einfach aus. Gestöhnt wird nur
## beim Einsetzen (walker.stun).
## DAZU: move_to tut nichts (Klick, Auftrag, Regie), squad.selected_agents lässt ihn aus (kein Befehl erreicht ihn – auch
## Fahrzeug, Aufzug, Waffenwechsel), weapon_drops._able sagt nein (kein Aufheben, kein Ablegen, laufende Aufheb-Wege enden).
## Ein Teil zugleich je Agent; die anderen arbeiten weiter. STIRBT er, endet die Operation still – die Stufe bleibt gekauft
## (Kassenbuch bzw. Profil), nach einem Sieg hat er sie in der nächsten Mission. Ein Körpertausch (Clone Shield, wear_clone) ändert nichts: Die Operation hängt
## am Agenten, nicht am Körper. In einem Fahrzeug greift walker.stun nicht – dorthin kommt es nicht (cyber_labs prüft, dass
## er im Labor steht); geschähe es doch, zählt die Uhr trotzdem und die Betäubung setzt ein, sobald es geht.
func begin_surgery(part: String, level: int, seconds: float) -> void:
	if is_dead or not is_alive() or not AgentMods.PARTS.has(part) or in_surgery():
		return
	if seconds <= 0.0:
		install_mod(part, level)
		return
	move_to(global_position)   # HALT: altes Ziel und Weg weg – vor dem Eintrag, danach wiese move_to alles ab
	if weapon_drawn:
		weapon_drawn = false   # auf dem OP-Tisch steckt die Waffe weg (eine gezogene fällt Zeugen auf)
	_surgery = {"part": part, "level": clampi(level, 0, AgentMods.MAX_LEVEL), "left": seconds, "total": seconds}
	super.stun(seconds)
	# Röhre, Roboterarm, Schwebe-Pose (surgery_tube.gd) – NACH dem Eintrag, sie liest ihn sofort. Aufräumen braucht keinen
	# Aufruf: Ende (_finish_surgery) und Tod (_surgery_tick) sieht sie selbst und fährt hoch bzw. zerspringt.
	SurgeryTube.attach(self)
	surgery_changed.emit()
	inventory_changed.emit()   # das Inventarfenster zeigt den Fortschritt in seiner linken Spalte


## Liegt er gerade auf dem OP-Tisch?
func in_surgery() -> bool:
	return not _surgery.is_empty()


## Stand der Operation für die Anzeige: {"part", "level", "left" (Sekunden), "total"} – {} ohne Operation. Eine Kopie.
func surgery_info() -> Dictionary:
	return _surgery.duplicate()


## Ein Physikbild der Operation: Uhr weiter, Betäubung nachziehen; Tod beendet sie still, Ablauf baut das Teil ein.
func _surgery_tick(delta: float) -> void:
	if is_dead or not is_alive():
		_surgery = {}
		surgery_changed.emit()
		inventory_changed.emit()
		return
	if _surgery_paused(delta):
		# Kein Strom: Die Uhr steht, die Betäubung hält ihn trotzdem auf dem Tisch (wie unten nachgezogen)
		var held := float(_surgery.get("left", 0.0))
		if not stunned() or _stun < held:
			super.stun(held)
		return
	var left := float(_surgery.get("left", 0.0)) - delta
	if left <= 0.0:
		_finish_surgery()
		return
	_surgery["left"] = left
	# Nur nachziehen, wenn die Betäubung kürzer würde als die Operation (walker zählt sie im Bildtakt herunter) oder gar
	# nicht mehr greift (Graviton-Sog, Fahrzeug: walker.stun wartet ab) – sonst kein Aufruf je Bild
	if not stunned() or _stun < left:
		super.stun(left)


## Steht die Operation gerade, weil das Labor keinen Strom hat (cyber_labs.agent_lab_powered, alle SURGERY_POWER_TICK s)? Der Wechsel
## steht im Banner („SURGERY PAUSED – NO POWER“ / „SURGERY RESUMED“) und kommt über surgery_changed an die Anzeigen.
func _surgery_paused(delta: float) -> bool:
	_surgery_power_t -= delta
	if _surgery_power_t <= 0.0:
		_surgery_power_t = SURGERY_POWER_TICK
		if _cyber_labs == null:
			_cyber_labs = load(CYBER_LABS_PATH) as Script
		var powered := true
		if _cyber_labs != null:
			powered = bool(_cyber_labs.call("agent_lab_powered", self))
		var was := bool(_surgery.get("paused", false))
		if was == powered:
			_surgery["paused"] = not powered
			if powered:
				_post_banner("AGENT %d: SURGERY RESUMED" % number, SURGERY_DONE_COLOR)
			else:
				_post_banner("AGENT %d: SURGERY PAUSED – NO POWER" % number, SURGERY_PAUSE_COLOR)
			surgery_changed.emit()
	return bool(_surgery.get("paused", false))


## Operation fertig: Wirkung an den Agenten (install_mod – Raster, Tempo, alles), Meldung im Banner. Die Betäubung läuft
## von selbst aus (Restzeit ~0) – er steht auf wie nach dem Gas.
func _finish_surgery() -> void:
	var part := String(_surgery.get("part", ""))
	var level := int(_surgery.get("level", 0))
	_surgery = {}
	install_mod(part, level)
	surgery_changed.emit()
	_post_banner("AGENT %d: %s IMPLANT INSTALLED" % [number, AgentMods.title(part)], SURGERY_DONE_COLOR)


## Meldung im Banner des HUD (notoriety_banner) über weapon_drops.post_banner – der Agent kennt das HUD nicht, die Fundstücke
## schon (main.weapon_drops; Eltern-Kette Agent → Trupp → main). Ohne (Testszene, Vorschau) bleibt es still.
func _post_banner(text: String, color: Color) -> void:
	if owner_player != local_owner:
		return   # Banner sind Anzeige des LOKALEN Spielers (Multiplayer Stufe 1: local_owner = Squads.LOCAL_PLAYER)
	var squad_node := get_parent()
	var host: Node = squad_node.get_parent() if squad_node != null else null
	if host == null:
		return
	var drops: Variant = host.get("weapon_drops")
	if drops is Object and is_instance_valid(drops) and (drops as Object).has_method("post_banner"):
		(drops as Object).call("post_banner", text, color)


## HEAD (bis 2026-10-12 BRAIN): Betäubung klingt schneller ab. Die Gaswolke frischt alle 0,2 s auf (combat._gas_contact) –
## kürzer wird also die Zeit NACH dem Verlassen der Wolke, genau wie beim Psycho (go_psycho).
func stun(seconds: float) -> void:
	if has_meta(&"cheat_god"): return   # Chat + Cheats (2026-11-22): GOD
	super(seconds * status_time_mult)


## HEAD Stufe 3 (früher BRAIN): Der einfache Persuadertron bekehrt auch Polizei. combat.persuade_check fragt das – EINE Stelle für
## Klick (persuade_orders) und Zielanzeige (target_info), beide rufen persuade_check.
func persuades_police() -> bool:
	return police_persuasion


## HEAD (früher EYES): Streuung eines Schusses – nach Bewegung, Ausdauer und Verletzung (walker.aim_spread) noch enger. Der Deckel
## AIM_SPREAD_MAX gilt davor; ein ruhiges Auge drückt auch den.
func aim_spread(degrees: float) -> float:
	return super(degrees) * aim_mult


## HEAD (früher EYES): Dauer eines automatischen Scans dieses Agenten (agent_scanner.gd)
func scan_time() -> float:
	return Config.SCAN_AUTO_TIME * scan_time_mult


## CHEST (früher HEART): Selbstheilung im selben 0,5-s-Takt wie Ausdauer und Verletzung (walker._watch_jam; ruht, solange er liegt).
## Sie wartet health_regen_pause Sekunden SPIELZEIT nach dem letzten Treffer (Pause hält die Uhr an) und schreibt health nur,
## wenn sich etwas ändert – der Setter zeichnet die Agentenleiste neu. Tote heilt sie nie.
func _vitals_refresh() -> void:
	super()
	if health_regen <= 0.0:
		return
	if _regen_wait > 0.0:
		_regen_wait -= JAM_SAMPLE
		if _regen_wait > 0.0:
			return
	if is_dead or health <= 0.0 or health >= max_health:
		return
	health = minf(max_health, health + health_regen * JAM_SAMPLE)


func is_alive() -> bool:
	return health > 0.0


## Von einem Auto erfasst: Schaden nehmen, umfallen. Überlebt der Agent, steht er wieder auf.
## Ein LIEGENDER Agent ist nicht mehr unverwundbar (das war er bis 2026-09-24: take_hit stieg bei is_down aus,
## und apply_damage schickt jeden tödlichen Treffer hierher – am Boden war er gegen Raketen gefeit). Tödlich
## im Liegen: stirbt und bleibt liegen; betäubt (stun): knock_down
## bricht den Wurf ab und macht die Ragdoll. Nicht tödlich im Liegen: nur Schaden, kein zweites Umfallen.
func take_hit(push_direction: Vector3, damage: float) -> void:
	if is_dead:
		return
	if has_meta(&"cheat_god"): return   # Chat + Cheats (2026-11-22): GOD
	var by_car := has_pending_hit() and String(_last_hit.get("kind", "")) == "car"
	if by_car:
		if Engine.get_physics_frames() < _car_hit_until_frame:
			return  # derselbe Wagen streift ihn noch – der Aufprall hat schon gezählt
		_car_hit_until_frame = Engine.get_physics_frames() + CAR_HIT_COOLDOWN_FRAMES
		# CHEST: Der Wagen (traffic._run_over) ruft take_hit direkt, an apply_damage vorbei. Kam der Treffer doch über
		# apply_damage, ist der Faktor schon drin.
		if not _damage_scaled and damage < max_health:
			damage *= damage_taken_mult
	if rules_hook != null and not _damage_scaled: damage = rules_hook.on_apply(self, damage, true)   # Versus 0.9 (E1) Nacharbeit 2 (2026-11-22), EIN REGELWERK (E-R) (2026-11-23): direkter take_hit (Wagen, Posten) -> CombatRules
	if damage > 0.0:
		_regen_wait = health_regen_pause
	health -= damage
	if health <= 0.0:
		is_dead = true
		selected = false
		_label.modulate = Color(0.4, 0.1, 0.1)
		if not is_down or stunned():
			knock_down(push_direction, 0.0)  # tot: Ragdoll (gore.ragdoll)
	elif not is_down:
		knock_down(push_direction, 2.5)  # lebend: weggestoßen, fällt nicht (walker.knock_down)


# ==============================================================================
#  MULTIPLAYER STUFE 2 (2026-11-18): Netz-Leser und Puppe (siehe walker.gd, Abschnitt MULTIPLAYER STUFE 2)
# ==============================================================================
## Netz-IDs nur zur Laufzeit laden (Mehrspieler): kein preload, damit dieses Skript nicht am Stand von scripts/net hängt
const NET_IDS_PATH := "res://scripts/net/net_ids.gd"


## HOST: Walker-Bits plus gezogene Waffe
func net_flags() -> int:
	var f := super()
	if weapon_drawn:
		f |= NET_F_DRAWN
	return f


## HOST: AGENT-STATE (VERTRAG mp2 2.4) – Waffe, gezogen, Haltung (Regler), Wagen (Netz-ID, 0 = keiner), Höchst-Lebenspunkte.
## Lebenspunkte und Ausdauer liest der Replikator je Takt selbst (Schnappschuss).
func net_agent_state() -> Dictionary:
	var veh := 0
	if in_vehicle != null and in_vehicle is Object and is_instance_valid(in_vehicle):
		var have: Variant = (in_vehicle as Object).get("net_id")
		if have != null:
			veh = int(have)
	return {"id": net_id, "w": weapon_name, "d": weapon_drawn, "st": stance, "veh": veh, "mh": max_health}


## MITSPIELER: AGENT-STATE vom Host übernehmen. Waffe und Ziehen über die Setter (Modell, Armhaltung, HUD), Haltung über den
## Setter (rastet ein, meldet nur Änderungen), Wagen aus der Netz-ID (unbekannt = keiner). Nur Geändertes wird gesetzt.
## Der Host gewinnt: Was ein ECHO-Befehl lokal vorweggenommen hat, wird hier überschrieben.
func puppet_agent_state(d: Dictionary) -> void:
	var w := String(d.get("w", weapon_name))
	if w != weapon_name:
		weapon_name = w
	var drawn := bool(d.get("d", weapon_drawn))
	if drawn != weapon_drawn:
		weapon_drawn = drawn
	if d.has("st"):
		stance = float(d["st"])
	if d.has("mh"):
		var mh := float(d["mh"])
		if not is_equal_approx(mh, max_health) and mh > 0.0:
			max_health = mh
			health = health   # Setter klemmt auf das neue Höchstmaß
	var veh := int(d.get("veh", 0))
	var car: Variant = null
	if veh != 0:
		var ids := load(NET_IDS_PATH) as Script
		if ids != null:
			car = ids.call("find", veh)
	if car != in_vehicle:
		in_vehicle = car


## MITSPIELER: Lebenspunkte und Ausdauer aus dem Schnappschuss (je 1/255 genau). Nur bei Änderung um mehr als eine Stufe
## (sonst feuerte health_changed jeden Takt), voll und leer immer. 0 = tot (walker._puppet_die, ohne Signal).
func puppet_vitals(hp: float, stam: float) -> void:
	if hp <= 0.0:
		if is_dead:
			if health > 0.0:
				health = 0.0
		elif health > 0.0:
			health = 0.0   # Multiplayer Stufe 3 (2026-11-18): nur die Anzeige – den Tod bringen DEATH (puppet_die) bzw. das DEAD-Bit
	elif absf(hp - health) > max_health / 255.0 or (hp >= max_health and health < max_health):
		health = hp
	if absf(stam - stamina) > 1.0 / 255.0 or (stam >= 1.0 and stamina < 1.0):
		stamina = stam


## MITSPIELER: Tod (walker._puppet_die) – dazu wie take_hit: abgewählt, Nummer dunkelrot, Lebenspunkte 0 (Ring weg, HUD)
func _puppet_die() -> void:
	if is_dead:
		if health > 0.0:
			health = 0.0
		return
	super()
	selected = false
	health = 0.0
	if _label != null:
		_label.modulate = Color(0.4, 0.1, 0.1)


# ==============================================================================
#  MULTIPLAYER STUFE 3 (2026-11-18): Tod über DEATH (siehe walker.gd, Abschnitt MULTIPLAYER STUFE 3)
# ==============================================================================
## puppet_vitals stirbt seit Stufe 3 nicht mehr selbst: Die Lebenspunkte kommen beim Empfang (~100 ms vor der Darstellungs-Uhr), der
## Tod erst mit DEATH bzw. dem DEAD-Bit – sonst sackte der Agent zusammen, bevor die Ragdoll käme (und beim Brandtod-Lauf mit 0,001
## Lebenspunkten, die als 0 ankommen, läge er, während er beim Host noch brennend rennt).
## MITSPIELER: Tod mit Trefferbild (walker.puppet_die) – dazu wie take_hit/_puppet_die: abgewählt, Nummer dunkelrot, Lebenspunkte 0
## (Ring weg, HUD). Kam der Tod schon über das DEAD-Bit, hat _puppet_die das erledigt.
func puppet_die(hit: Dictionary) -> void:
	var was_dead := is_dead
	super(hit)
	if was_dead or not is_dead:
		return
	selected = false
	health = 0.0
	if _label != null:
		_label.modulate = Color(0.4, 0.1, 0.1)


# ==============================================================================
#  VERSUS 0.9 (E1) (2026-11-22): R5 – STURZ NACH FEINDLICHEM STOSS/WURF
# ==============================================================================
## Meta vs_fall_cap = [bis_ms, Rest, Stoßer-NetId] setzt VersusCombat (on_damage mit knock, on_shove) – nur im Versus. Solange sie frisch
## ist, zieht jeder Sturzschaden (Trefferart "fall", walker._fall_land/_die_falling) höchstens den Rest ab und verbraucht ihn; der
## tödliche Fall im Flug ruht (walker._fall_plunge). Ein Opfer mit weniger Lebenspunkten als dem Rest kann daran sterben.

## Versus 0.9 (E1) Nacharbeit 2 (2026-11-22): VersusCombat (nur beim Host im Versus; setup setzt, _exit_tree löscht) – sonst null.
## EIN REGELWERK (E-R) (2026-11-23): jetzt CombatRules (scripts/combat/combat_rules.gd) in JEDEM Spiel auf dem Rechner, der die
## Regeln rechnet (Einzelspieler, Host; beim Mitspieler null). Name versus_hook → rules_hook, Logik gleich.
## apply_damage und ein direkter take_hit geben jeden Schaden an rules_hook.on_apply (Täter, R1, R5 für jeden Folgeschaden unter der
## Marke); was über combat._damage_walker kam, lässt on_apply unverändert durch. Ohne CombatRules bleibt der alte Weg (nur "fall").
static var rules_hook = null


## Gilt der Deckel für DIESEN Treffer? Nur Trefferart "fall" und nur, solange die Marke frisch ist.
func _vs_fall() -> bool:
	if not has_pending_hit() or String(_last_hit.get("kind", "")) != "fall":
		return false
	var m: Variant = get_meta(&"vs_fall_cap")
	return m is Array and (m as Array).size() >= 2 and Time.get_ticks_msec() < int((m as Array)[0])


## minf(amount, Rest), der Rest wird verbraucht (Rest 0: der nächste Sturz tut nichts mehr).
func _vs_fall_amount(amount: float) -> float:
	var m: Array = get_meta(&"vs_fall_cap")
	var rest := float(m[1])
	var take := minf(amount, rest)
	m[1] = rest - take
	set_meta(&"vs_fall_cap", m)
	return take
