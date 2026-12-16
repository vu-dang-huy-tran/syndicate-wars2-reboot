extends RefCounted
## cyber_labs.gd – DIE CYBER LABS DER STADT: Regeln für Kauf und Einbau der Körper-Modifikationen im laufenden Spiel.
## Nutzer 2026-10-12: „Zusatzteile kann man NUR in einem Gebäude namens CYBER LAB kaufen und einbauen“ und „zieh das aus
## dem Menü um“ – das Hauptmenü hat keine CYBER-LAB-Seite mehr; das Inventarfenster (weapon_picker.gd) zeigt das Labor in
## seiner linken Spalte und kauft NUR über dieses Skript.
##
## WAS EIN CYBER LAB IST (Nutzer 2026-10-12 abends: „Das Labor ist ein GROSSES Gebäude, nur ZWEI Etagen hoch“): der große
## Bautyp "cyberlab" (building_types.gd BIG, Anzeige "CYBER LAB", Leuchtschrift auf der Traufe über der Haupttür und Attika
## mit Leuchtkante aus building_builder.gd). Bis dahin war es der kleine Straßenladen "ripperdoc" – der heißt jetzt wieder
## CLINIC und ist kein Labor mehr. Der Typ steht in keiner Würfelliste: In der Rasterstadt wird jeder gewürfelte Klinik-
## Solitär und jeder Solitär im Ripperdoc-Viertel (Slums) zum Labor, getauscht NACH allen Würfen des Blocks (block_builder.
## _build_solitaer – jeder andere Block bleibt bitgleich); dazu kommen Blockvorgaben des Editors {"archetype": "solitaer",
## "type": "cyberlab"} (Freies Spiel: free_roam.json) und freie Häuser mit diesem Typ (house_builder.gd). Erkannt wird ein
## Labor zur Laufzeit an Entry.type_key der Gebäudeeinträge (building_interiors.gd) – im Rasterviertel wie auf der freien Karte.
##
## WANN GEHT EIN KAUF: Der Agent lebt und steht (nicht betäubt/umgeworfen), ein Spielerprofil ist aktiv (kein
## Editor-Testlauf, Profiles.suppressed), er liegt nicht schon unter dem Messer, die Stufe ist nicht ausgereizt, die Brust
## ist eingebaut (außer man kauft gerade sie), er STEHT IN einem Cyber Lab (interiors.building_of – jede Etage zählt), im
## Labor sind GENUG WISSENSCHAFTLER (siehe unten) und das Guthaben reicht.
##
## WISSENSCHAFTLER (Nutzer 2026-10-12: „Um etwas einzubauen braucht man Wissenschaftler im Gebäude: Stufe 1 einen, Stufe 2
## zwei, Stufe 3 drei“ und „ich kann auch Wissenschaftler mitbringen, die ich mit dem Persuadertron entführt habe“): Für
## Stufe L eines Teils müssen L x SCIENTISTS_PER_LEVEL lebende, stehende Figuren mit Rolle doctor IM SELBEN Labor sein –
## jede Etage, nicht auf dem Dach. Wer sie sind, ist egal: Laborpersonal, Missionsfiguren aus dem Editor, Gefolgsleute
## (persuaded_by – sie zählen in JEDEM Labor, in dem sie gerade stehen), auch wer gerade in Panik ist. Agenten zählen nie
## (auch nicht als Klon im Kittel). Geprüft wird nur beim BEGINN der Operation (upgrade_problem / upgrade): Läuft sie,
## läuft sie zu Ende, auch wenn die Wissenschaftler gehen oder sterben.
## Gezählt wird über building_interiors.walkers_in – die angemeldeten Figuren der Häuser (Bewohner, Gewimmel, Gefolge,
## Missionsfiguren), nicht über alle Passanten: Das offene Inventar fragt viermal je Sekunde. Ein Passant im Kittel, der
## von der Straße hereinschlendert, ist nicht angemeldet und zählt deshalb nicht – erst bekehrt (dann ist er Gefolge).
## PAUSE (Nutzer 2026-10-13: „Wissenschaftler müssen gehen aus dem Lab und essen in der Noodle Bar und kehren wieder ins Labor“):
## Wer in der Pause ist (break_roles.on_break), zählt NICHT – auch nicht auf dem Weg durchs Labor zur Tür. Der Grund nennt dann,
## wie viele gerade weg sind: "NEEDS 2 SCIENTISTS (1 HERE · 1 AT LUNCH)" (bzw. ON BREAK für Zigarette und Automat).
## LABORPERSONAL: Jedes Labor hat fest 1..STAFF_MAX Wissenschaftler (lab_staff_count – aus der Gebäudekennung, KEIN Zug aus
## einem Stadt- oder Etagenwürfel). Sie stehen im ERDGESCHOSS an ihren Arbeitsplätzen; floor_life.gd lässt sie einziehen,
## sobald ein Agent das Labor betritt oder die Maus darauf ruht (siehe dort).
##
## OPERATION (Nutzer 2026-10-12: „Das Einbauen der Teile dauert, ca. 2 Minuten pro Teil“ und „in der Zeit kann ich den
## Agenten nicht steuern“): Erst wird gebucht (siehe KASSENBUCH), dann legt sich der Agent für SURGERY_SECONDS Spielzeit
## unter das Messer (agent.begin_surgery: betäubt wie vom Gas, nicht steuerbar; die Zeit steht mit dem Spiel). Erst danach
## wirkt die Stufe (agent.install_mod – bei der Brust auch das größere Raster). Ein Teil zur Zeit je Agent; andere Agenten
## operieren gleichzeitig.
##
## KASSENBUCH – IN EINER MISSION IST JEDER KAUF VORLÄUFIG (Nutzer 2026-10-12: „Wenn eine Mission erfolgreich war, werden die
## Körpermodifikationen und die Waffen, die man erbeutet hat, ins Menü übernommen“): Läuft eine Mission, deren Ergebnis ins
## Profil geht (mission_runner._profile_on – meldet sich mit open_mission an), bucht upgrade NICHT im Profil, sondern
## schreibt {slot, part, level, cost, profile} ins Kassenbuch (_ledger) und beginnt die Operation. Das Guthaben im Fenster
## (credits) ist das des Profils minus dieser Kosten, Stufen-, Brust- und Wissenschaftler-Prüfung rechnen mit Profil +
## Kassenbuch (level_of) – ein zweiter Kauf desselben Teils geht so auf die nächste Stufe, und eine vorgemerkte Brust gilt.
## SIEG: mission_runner._record_result bucht das Kassenbuch der Reihe nach (take_pending -> Profiles.commit_mods) – auch eine
## Operation, die im Augenblick des Siegs noch läuft, und auch das Teil eines Agenten, der danach fiel (er hat es in der
## nächsten Mission, wie früher). NIEDERLAGE, ABBRUCH, RETRY, MENÜ: Das Kassenbuch verfällt (take_pending bzw. release_mission
## aus mission_runner._exit_tree) – bezahlt war ja noch nichts. Nach dem Missionsende (Endschirm) wird nichts mehr gekauft
## (ERR_MISSION_OVER).
## VERKÄUFE IM PFANDHAUS (Nutzer 2026-10-13: „im Pfandhaus kann ich Waffen aus meinem Inventar verkaufen“, pawnshops.gd) stehen im
## SELBEN Kassenbuch: Einträge haben eine Art "kind" – "mod" (Kauf, wie oben) oder "sale" ({kind, slot, part "sale:<Waffe>", weapon,
## level 0, cost = MINUS Erlös, credit = Erlös, profile}). Das Guthaben im Fenster ist Profil + Verkäufe − Käufe (credits), und der
## Sieg bucht beides der Reihe nach (Profiles.commit_mods – derselbe Aufruf aus mission_runner, unverändert): Ein Verkauf vor einem
## Kauf bezahlt ihn auch beim Buchen. Eine Niederlage lässt die Verkäufe verfallen wie die Käufe – die Waffe ist trotzdem weg.
## Warum "part" mit "sale:" beginnt und "cost" negativ ist: mission_runner._record_result (fremde Datei) reicht bei einer Niederlage
## nur slot/part/level/cost an den Endschirm weiter – so erkennt mission_hud den Verkauf und seinen Betrag auch dort (is_sale).
## FREIES SPIEL bucht weiter SOFORT (Profiles.buy_mod, wie bisher): Es hat keinen mission_runner mit Ergebnis (free_roam_goal.gd
## bzw. ein Runner mit free_roam, _profile_on = false) und damit nie einen Sieg, der das Kassenbuch einlösen könnte – ein
## vorläufiger Kauf wäre dort nur verlorenes Geld.
## Kein statischer Verweis auf den Runner: gemerkt wird seine instance_id, und jede Frage prüft, ob er noch im Baum hängt
## (_runner). Ein Szenenwechsel ohne _exit_tree-Meldung ließe so trotzdem kein altes Kassenbuch stehen.
##
## Kein Knoten, kein Zustand: Die Gebäude kommen über walker.gd (static var interiors, von main.gd gesetzt, von
## session.gd beim Szenenwechsel auf null) – wie weapon_drops.gd sie auch holt.

const Walker = preload("res://scripts/characters/walker.gd")
const Profiles = preload("res://scripts/mission/profiles.gd")
const Shop = preload("res://scripts/data/shop.gd")
const Names = preload("res://scripts/data/names.gd")
const MeshFactory = preload("res://scripts/util/mesh_factory.gd")
const Config = preload("res://scripts/config.gd")
const BreakRoles = preload("res://scripts/characters/break_roles.gd")
## Multiplayer Stufe 4 (2026-11-18): lokaler Spieler (Squads.LOCAL_PLAYER) für die Kasse je Besitzer (Abschnitt am Dateiende)
const Squads = preload("res://scripts/net/squads.gd")
## EIN REGELWERK (E-R) (2026-11-23), M3: Labor und Pfandhaus sind Modusregeln (Modes "lab"/"pawnshop", Text Modes.TXT_CREDITS)
const Modes = preload("res://scripts/data/modes.gd")

## Pausengruppe des Laborpersonals: BREAK_GROUP + Gebäudekennung (floor_life._register_break meldet so an, siehe Kopf PAUSE)
const BREAK_GROUP := "lab:"

## Bautyp der Cyber Labs (building_types.gd BIG; dieselbe Zeichenkette steht als LAB_TYPE in block_builder.gd und
## building_builder.gd, die diese Datei nicht vorladen)
const TYPE_KEY := "cyberlab"
## Anzeigename (dieselbe Schrift wie über der Tür und im Editor)
const TITLE := "CYBER LAB"

## Gründe, warum gerade nichts eingebaut werden kann (Anzeige im Inventar, Englisch). Wo das Profil schon einen Text hat,
## derselbe – sonst stünde im Fenster ein anderer Grund als der, den Profiles.buy_mod meldet.
const ERR_NOT_IN_LAB := "NOT IN A CYBER LAB"
const ERR_NO_PROFILE := "NO PROFILE"
const ERR_MAX: String = Profiles.ERR_MAX          # "MAXIMUM LEVEL"
const ERR_CREDITS: String = Profiles.ERR_CREDITS  # "NOT ENOUGH CREDITS"
const ERR_DOWN := "AGENT DOWN"
const ERR_SURGERY := "SURGERY IN PROGRESS"
## Im Aufzug, im Sog oder im Fahrzeug (walker.displaced / in_vehicle): Dort setzt die OP-Betäubung (walker.stun) nicht ein und
## die OP-Uhr stünde (Aufzug: process_mode DISABLED) – erst aussteigen, dann operieren (Integration 2026-10-12).
const ERR_BUSY := "AGENT BUSY"
const ERR_CHEST_FIRST: String = Profiles.ERR_CHEST_FIRST   # "INSTALL A CHEST FIRST"
const ERR_AGENT: String = Profiles.ERR_AGENT      # kein Platz 0..3 (kein Agent des Trupps)
const ERR_PART: String = Profiles.ERR_PART        # unbekanntes Körperteil
## Die Mission ist vorbei (Endschirm): Das Kassenbuch ist schon eingelöst bzw. verfallen – kein Kauf mehr (Kopf, KASSENBUCH)
const ERR_MISSION_OVER := "MISSION OVER"
## STROM (Nutzer 2026-10-13: „Wenn ich ihn kaputtschieße oder deaktiviere, gibt es dort keinen Strom mehr … keine OP mehr
## möglich“): Stromkasten des Labors oder Verteiler seines Blocks aus (power_grid.gd) – keine neue OP; eine laufende steht
## (agent._surgery_tick, lab_powered) und geht weiter, sobald der Strom zurück ist.
const ERR_NO_POWER := "NO POWER"
## Das Stromnetz wird zur Laufzeit geladen (kein preload): Fehlt es, hat jedes Labor Strom.
const POWER_GRID_PATH := "res://scripts/world/power_grid.gd"
static var _power_grid: Script = null
static var _power_tried := false

## Dauer einer Operation in SPIELZEIT-Sekunden (Nutzer 2026-10-12: „ca. 2 Minuten pro Teil“). Sie läuft im _physics_process
## des Agenten mit (agent._surgery_tick) – steht das Spiel (Pause), steht auch die OP.
const SURGERY_SECONDS := 120.0

## Wissenschaftler je Stufe (Nutzer 2026-10-12: Stufe 1 = 1, Stufe 2 = 2, Stufe 3 = 3). Als Konstante, damit man es stellen kann.
const SCIENTISTS_PER_LEVEL := 1
## Grund „zu wenige Wissenschaftler“: beginnt immer mit diesem Wort, danach "3 SCIENTISTS (2 HERE)" (scientists_problem).
## Das Inventar erkennt den Grund am Anfang – die Zahlen ändern sich ja.
const ERR_SCIENTISTS := "NEEDS"
## Laborpersonal je Haus: 1 .. STAFF_MAX (lab_staff_count)
const STAFF_MAX := 3

## Arten der Kassenbuch-Einträge (Kopf, VERKÄUFE IM PFANDHAUS): Mod-Kauf im Labor bzw. Waffenverkauf im Pfandhaus. Ein Eintrag
## ohne "kind" (ältere Fassung) ist ein Mod-Kauf.
const KIND_MOD := "mod"
const KIND_SALE: String = Profiles.SALE_KIND   # "sale" – das Profil bucht damit (commit_mods), eine Quelle für beide
## "part" eines Verkaufs: "sale:<Waffen-ID>" – nie ein Körperteil (Shop.PARTS), und am Endschirm auch ohne "kind" erkennbar
const SALE_PART_PREFIX: String = Profiles.SALE_PART_PREFIX


## Die Gebäudeverwaltung der laufenden Stadt (building_interiors.gd) oder null (Menü, Szenenwechsel, Prüfskript)
static func interiors() -> Variant:
	var inside: Variant = Walker.interiors
	if inside == null or not is_instance_valid(inside) or not ("entries" in inside):
		return null
	return inside


## Ist dieser Gebäudeeintrag ein Cyber Lab (und steht er noch)?
static func is_lab(entry: Variant) -> bool:
	if entry == null or not ("type_key" in entry):
		return false
	if str(entry.type_key) != TYPE_KEY:
		return false
	return entry.body != null and is_instance_valid(entry.body)


## Alle Cyber Labs der Stadt (Gebäudeeinträge, Reihenfolge des Stadtbaus); [] ohne Stadt. Für Minikarte und Inventar.
static func labs() -> Array:
	var inside: Variant = interiors()
	if inside == null:
		_labs_ids.clear()
		_labs_owner = 0
		_labs_count = -1
		return []
	return labs_in(inside)


## ZWISCHENSPEICHER (Review 2026-10-12): Die Stadt hat weit über tausend Gebäudeeinträge; das offene Inventar fragt viermal
## je Sekunde nach dem nächsten Labor (nearest), die Minikarte alle zwei Sekunden – jedes Mal ein GDScript-Durchlauf über
## alle Einträge, gut eine Millisekunde. Neu gesucht wird nur, wenn die Verwaltung wechselt (Szenenwechsel), sich die Zahl
## der Einträge ändert (Haus eingestürzt: remove_building; freie Karte: Häuser kommen nach dem Aufschub) oder spätestens
## nach LABS_RESCAN_MS. Gemerkt werden nur instance_ids – ein statischer Verweis hielte Einträge über den Szenenwechsel fest.
const LABS_RESCAN_MS := 5000
static var _labs_ids: Array[int] = []
static var _labs_owner := 0      # instance_id der Verwaltung, zu der die Liste gehört
static var _labs_count := -1     # entries.size() beim letzten Durchlauf
static var _labs_at := 0         # Time.get_ticks_msec() des letzten Durchlaufs


## Die Cyber Labs einer bestimmten Gebäudeverwaltung (die Minikarte hat ihre eigene Referenz, main.gd setzt dieselbe)
static func labs_in(inside: Object) -> Array:
	var out: Array = []
	if inside == null or not is_instance_valid(inside) or not ("entries" in inside):
		return out
	var entries: Array = inside.get("entries")
	var now := Time.get_ticks_msec()
	if inside.get_instance_id() != _labs_owner or entries.size() != _labs_count or now - _labs_at >= LABS_RESCAN_MS:
		_labs_owner = inside.get_instance_id()
		_labs_count = entries.size()
		_labs_at = now
		_labs_ids.clear()
		for entry: Variant in entries:
			if is_lab(entry):
				_labs_ids.append((entry as Object).get_instance_id())
	for id: int in _labs_ids:
		var entry: Object = instance_from_id(id)
		if entry != null and is_lab(entry):
			out.append(entry)
	return out


## Das Cyber Lab, in dem der Agent gerade steht (jede Etage, nicht das Dach draußen) – sonst null
static func lab_of(agent) -> Variant:
	if agent == null or not is_instance_valid(agent) or not (agent is Node3D):
		return null
	var inside: Variant = interiors()
	if inside == null:
		return null
	var entry: Variant = inside.building_of(agent)
	if not is_lab(entry):
		return null
	# Das Dach gehört zum Haus, ist aber draußen (building_interiors.is_rooftop) – dort operiert niemand
	if inside.has_method("is_rooftop") and bool(inside.is_rooftop(agent)):
		return null
	return entry


## Hat dieses Labor (Gebäudeeintrag) Strom? Stromkasten an UND Verteiler des Blocks an (power_grid.has_power). true ohne Labor oder
## ohne Stromnetz – dann sperrt nichts.
static func lab_powered(entry: Variant) -> bool:
	if entry == null:
		return true
	if _power_grid == null and not _power_tried:
		_power_tried = true
		if ResourceLoader.exists(POWER_GRID_PATH):
			_power_grid = load(POWER_GRID_PATH) as Script
	if _power_grid == null:
		return true
	return bool(_power_grid.call("has_power", entry))


## Hat das Labor, in dem dieser Agent liegt bzw. steht, Strom? (agent._surgery_tick: ohne Strom steht die OP-Uhr)
static func agent_lab_powered(agent) -> bool:
	return lab_powered(lab_of(agent))


## Weltpunkt der Haupttür eines Gebäudeeintrags auf Bodenhöhe (wie die Türplakette in building_interiors._door_sign_at)
static func door_of(entry: Variant) -> Vector3:
	if entry == null or entry.body == null or not is_instance_valid(entry.body):
		return Vector3.ZERO
	var normal: Vector3 = entry.door_normal
	var size: Vector3 = entry.size
	var local := normal * MeshFactory.facade_half_extent(size, normal) + normal.cross(Vector3.UP) * float(entry.door_offset) \
		+ Vector3(0.0, -size.y / 2.0, 0.0)
	var body: Node3D = entry.body
	return body.global_transform * local if body.is_inside_tree() else body.transform * local


## Das nächste Cyber Lab zu pos (waagerechter Abstand zur Haupttür): {"entry", "distance", "code" ("3F9A"), "door"};
## {} = es gibt keins (Karte ohne Labor, keine Stadt).
static func nearest(pos: Vector3) -> Dictionary:
	var best: Dictionary = {}
	var best_distance := INF
	for entry: Variant in labs():
		var door := door_of(entry)
		var distance := Vector2(door.x - pos.x, door.z - pos.z).length()
		if distance < best_distance:
			best_distance = distance
			best = {"entry": entry, "distance": distance, "door": door}
	if not best.is_empty():
		best["code"] = code_of(best["entry"])
	return best


## Kennung eines Gebäudeeintrags ("3F9A") – dieselbe wie im Inventar und im Scan-Fenster; "" ohne stehenden Körper
static func code_of(entry: Variant) -> String:
	if entry == null or not (entry is Object) or not ("body" in entry):
		return ""
	var body: Variant = (entry as Object).get("body")
	if not (body is Node3D) or not is_instance_valid(body):
		return ""
	var node: Node3D = body
	return Names.building_id(node.global_position if node.is_inside_tree() else node.position)


# ==============================================================================
#  WISSENSCHAFTLER (siehe Kopf)
# ==============================================================================

## So viele Wissenschaftler braucht Stufe level eines Teils (Stufe x SCIENTISTS_PER_LEVEL)
static func scientists_required(level: int) -> int:
	return maxi(level, 0) * SCIENTISTS_PER_LEVEL


## Der Grund für Anzeige und Ablehnung: "NEEDS 3 SCIENTISTS (2 HERE)", bei einem "NEEDS 1 SCIENTIST (0 HERE)"; mit away
## (scientists_away) die Abwesenden dazu: "NEEDS 2 SCIENTISTS (1 HERE · 1 AT LUNCH)"
static func scientists_problem(need: int, have: int, away := {}) -> String:
	return "%s %d %s (%d HERE%s)" % [ERR_SCIENTISTS, need, "SCIENTIST" if need == 1 else "SCIENTISTS", have, away_text(away)]


## " · 1 AT LUNCH", " · 1 ON BREAK", beides oder "" (siehe Kopf, PAUSE)
static func away_text(away: Dictionary) -> String:
	var text := ""
	var lunch := int(away.get("lunch", 0))
	var other := int(away.get("other", 0))
	if lunch > 0:
		text += " · %d AT LUNCH" % lunch
	if other > 0:
		text += " · %d ON BREAK" % other
	return text


## Wissenschaftler dieses Labors gerade in der Pause: {"lunch": n, "other": m} (Kopf, PAUSE)
static func scientists_away(entry: Variant) -> Dictionary:
	var code := code_of(entry)
	if code == "":
		return {"lunch": 0, "other": 0}
	return BreakRoles.away_by_activity(BREAK_GROUP + code)


## Festes Laborpersonal dieses Hauses: 1..STAFF_MAX, aus der Gebäudekennung gerechnet – derselbe Wert bei jedem Start und
## jedem Besuch, und KEIN Zug aus dem Stadt- oder einem Etagenwürfel (sonst stünden anderswo andere Leute). 0 = kein Labor.
static func lab_staff_count(entry: Variant) -> int:
	if not is_lab(entry):
		return 0
	var code := code_of(entry)
	if code == "":
		return 0
	return 1 + posmod(hash(code), STAFF_MAX)


## Zählt diese Figur als Wissenschaftler? Rolle doctor, lebt und steht (nicht betäubt, nicht umgeworfen) – und ist kein
## Agent (auch nicht als Klon im Kittel: Agenten haben set_disguised, wie floor_life sie erkennt). Panik ist egal.
static func is_scientist(walker: Variant) -> bool:
	if walker == null or not is_instance_valid(walker) or not (walker is Node3D):
		return false
	var node: Node3D = walker
	if node.has_method("set_disguised"):
		return false
	if str(node.get("role")) != Config.ROLE_DOCTOR:
		return false
	return node.get("is_dead") != true and node.get("is_down") != true


## Wissenschaftler, die gerade IN diesem Haus stehen – jede Etage, nicht auf dem Dach (dort operiert auch niemand, lab_of).
## Nur die angemeldeten Figuren dieses Hauses (building_interiors.walkers_in), nicht die ganze Stadt. 0 ohne Stadt.
static func scientists_in(entry: Variant) -> int:
	if entry == null or not (entry is Object):
		return 0
	var inside: Variant = interiors()
	if inside == null or not inside.has_method("walkers_in"):
		return 0
	var roof_check: bool = inside.has_method("is_rooftop")
	var count := 0
	for walker: Variant in inside.walkers_in(entry):
		if not is_scientist(walker):
			continue
		if roof_check and bool(inside.is_rooftop(walker)):
			continue
		if BreakRoles.on_break(walker):
			continue   # in der Pause (Kopf, PAUSE): zählt erst wieder, wenn er zurück ist
		count += 1
	return count


## Wissenschaftler im Cyber Lab, in dem dieser Agent steht – 0, wenn er in keinem steht
static func scientists_here(agent) -> int:
	var lab: Variant = lab_of(agent)
	if lab == null:
		return 0
	return scientists_in(lab)


## Platz 0..3 dieses Agenten im Spielerprofil – derselbe wie in squad.spawn (Profiles.agent_mods(i), Agent i + 1 trägt
## number = i + 1). -1 = kein Agent des Trupps.
static func profile_slot(agent) -> int:
	if agent == null or not is_instance_valid(agent) or not ("mods" in agent):
		return -1
	var number: Variant = agent.get("number")
	if not (number is int):
		return -1
	var slot: int = int(number) - 1
	return slot if slot >= 0 and slot < Profiles.SLOTS else -1


## Wirkt ein Profil auf dieses Spiel? Nicht im Editor-Testlauf: Profiles.suppressed ODER der Trupp hängt an einem Host
## mit from_editor (dieselbe Prüfung wie squad._editor_test – sonst kaufte ein Testlauf echte Teile).
static func has_profile(agent = null) -> bool:
	if not Profiles.enabled():
		return false
	if agent != null and is_instance_valid(agent) and agent is Node:
		var squad: Node = (agent as Node).get_parent()
		var host: Node = squad.get_parent() if squad != null else null
		if host != null and host.get("from_editor") == true:
			return false
		# Multiplayer Stufe 4 (2026-11-18): der Besitzer braucht ein Profil (Host: Kopie seiner Wallet)
		if net_wallets() != null:
			return not profile_for(owner_of(agent)).is_empty()
	return true


## Stufe 0..3 eines Körperteils, wie sie gerade am Agenten wirkt (agent.mods; leer = Original)
static func part_level(agent, part: String) -> int:
	if agent == null or not is_instance_valid(agent) or not ("mods" in agent):
		return 0
	var mods: Variant = agent.get("mods")
	if not (mods is Dictionary):
		return 0
	var value: Variant = (mods as Dictionary).get(part, 0)
	if value is int or value is float:
		return clampi(int(value), 0, Shop.MOD_MAX)
	return 0


## Preis der NÄCHSTEN Stufe dieses Körperteils (-1 = schon ausgereizt)
static func price(agent, part: String) -> int:
	var level := part_level(agent, part)
	return Shop.mod_cost(level + 1) if level < Shop.MOD_MAX else -1


## Guthaben, mit dem gerade gekauft werden kann: das des aktiven Profils minus der vorläufigen Käufe plus der vorläufigen
## Verkäufe dieser Mission (Kopf, KASSENBUCH und VERKÄUFE IM PFANDHAUS) – nie unter 0, nie über Profiles.CREDITS_MAX. 0 ohne
## Profil oder im Editor-Testlauf.
static func credits(player := 0) -> int:
	if not Profiles.enabled():
		return 0
	if net_wallets() != null:
		return _net_credits(player)   # Multiplayer Stufe 4 (2026-11-18): Profil + Kassenbuch des Besitzers
	return clampi(int(Profiles.active().get("credits", 0)) - pending_cost() + pending_sales(), 0, Profiles.CREDITS_MAX)


# ==============================================================================
#  KASSENBUCH EINER MISSION (siehe Kopf)
# ==============================================================================

## Vorläufige Käufe UND Verkäufe der laufenden Mission in ihrer Reihenfolge: Mod-Kauf {"kind" "mod", "slot", "part", "level",
## "cost", "profile" (Kennung)}, Verkauf {"kind" "sale", "slot", "part" "sale:<Waffe>", "weapon", "level" 0, "cost" (= −Erlös),
## "credit", "profile"} (Kopf, VERKÄUFE IM PFANDHAUS)
static var _ledger: Array[Dictionary] = []
## instance_id des mission_runner, dem das Kassenbuch gehört; 0 = keine Mission mit Ergebnis -> sofort buchen
static var _ledger_runner := 0


## Eine Mission, deren Ergebnis ins Profil geht, beginnt (mission_runner.setup, nur mit _profile_on): leeres Kassenbuch, ab
## jetzt ist jeder Kauf vorläufig.
static func open_mission(runner: Object) -> void:
	_ledger.clear()
	_ledger_runner = runner.get_instance_id() if runner != null and is_instance_valid(runner) else 0


## Das Kassenbuch zum Missionsende herausgeben UND leeren (mission_runner._record_result: Sieg = buchen, sonst verfällt es).
## Nur der eigene Runner bekommt etwas. Der Runner bleibt angemeldet – bis zu seinem Abbau gilt ERR_MISSION_OVER.
static func take_pending(runner: Object) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if runner == null or not is_instance_valid(runner) or runner.get_instance_id() != _ledger_runner:
		return out
	for entry: Dictionary in _ledger:
		out.append(entry.duplicate())
	_ledger.clear()
	return out


## Der Runner geht (mission_runner._exit_tree: RETRY, Menü, Editor, Spielende): Was noch im Kassenbuch steht, verfällt, und
## ab jetzt wird wieder sofort gebucht (freies Spiel).
static func release_mission(runner: Object) -> void:
	if runner == null or runner.get_instance_id() == _ledger_runner:
		_ledger.clear()
		_ledger_runner = 0


## Der angemeldete Runner, solange er im Baum hängt – sonst null (und ein liegengebliebenes Kassenbuch ist weg).
static func _runner() -> Node:
	if _ledger_runner == 0:
		return null
	var runner: Object = instance_from_id(_ledger_runner)
	if runner == null or not (runner is Node) or not (runner as Node).is_inside_tree():
		_ledger.clear()
		_ledger_runner = 0
		return null
	return runner as Node


## Läuft gerade eine Mission mit Ergebnis (Käufe vorläufig)?
static func mission_open() -> bool:
	var runner := _runner()
	return runner != null and runner.get("ended") != true


## Ist die Mission mit Ergebnis vorbei (Endschirm) – dann wird nichts mehr gekauft?
static func mission_over() -> bool:
	var runner := _runner()
	return runner != null and runner.get("ended") == true


## Kopie des Kassenbuchs für Anzeigen (Inventar, HUD): [{kind, slot, part, level, cost, profile, (weapon, credit)}] in Reihenfolge –
## Käufe UND Verkäufe (is_sale trennt sie); [] ohne Mission.
static func pending() -> Array:
	var out: Array = []
	if _runner() == null:
		return out
	if net_wallets() != null:
		return entries_of(0)   # Multiplayer Stufe 4 (2026-11-18): nur die Einträge des lokalen Spielers
	for entry: Dictionary in _ledger:
		out.append(entry.duplicate())
	return out


## Summe der vorläufigen KÄUFE (Mods) des AKTIVEN Profils (0 ohne Mission) – Verkäufe zählt pending_sales
static func pending_cost(player := 0) -> int:
	if _runner() == null or _ledger.is_empty():
		return 0
	if net_wallets() != null:
		return _net_sum(player, false)   # Multiplayer Stufe 4: Einträge mit "player"
	var id := str(Profiles.active().get("id", ""))
	var total := 0
	for entry: Dictionary in _ledger:
		if str(entry.get("profile", "")) == id and not is_sale(entry):
			total += int(entry.get("cost", 0))
	return total


## Summe der vorläufigen VERKÄUFE (Pfandhaus) des AKTIVEN Profils (0 ohne Mission) – erst der Sieg zahlt sie aus
static func pending_sales(player := 0) -> int:
	if _runner() == null or _ledger.is_empty():
		return 0
	if net_wallets() != null:
		return _net_sum(player, true)   # Multiplayer Stufe 4: Einträge mit "player"
	var id := str(Profiles.active().get("id", ""))
	var total := 0
	for entry: Dictionary in _ledger:
		if str(entry.get("profile", "")) == id and is_sale(entry):
			total += sale_credit(entry)
	return total


## Vorläufige Verkäufe des aktiven Profils in dieser Mission (Kopien, Reihenfolge des Verkaufs) – für das Inventarfenster
static func pending_sale_list() -> Array:
	var out: Array = []
	if _runner() == null:
		return out
	var id := str(Profiles.active().get("id", ""))
	var net := net_wallets() != null   # Multiplayer Stufe 4: die Einträge des lokalen Spielers
	for entry: Dictionary in _ledger:
		if (_net_mine(entry, 0) if net else str(entry.get("profile", "")) == id) and is_sale(entry):
			out.append(entry.duplicate())
	return out


## Ist dieser Kassenbuch-Eintrag (bzw. diese Zeile des Endschirms) ein VERKAUF im Pfandhaus? An "kind" oder – wo mission_runner
## nur slot/part/level/cost weiterreicht – am "part" "sale:<Waffe>" (Kopf, VERKÄUFE IM PFANDHAUS).
static func is_sale(entry: Variant) -> bool:
	if not (entry is Dictionary):
		return false
	var line: Dictionary = entry
	return str(line.get("kind", "")) == KIND_SALE or str(line.get("part", "")).begins_with(SALE_PART_PREFIX)


## Erlös eines Verkaufs-Eintrags: "credit", sonst −"cost" (Endschirmzeile einer Niederlage); nie negativ
static func sale_credit(entry: Variant) -> int:
	if not (entry is Dictionary):
		return 0
	var line: Dictionary = entry
	if line.has("credit"):
		return maxi(int(line.get("credit", 0)), 0)
	return maxi(-int(line.get("cost", 0)), 0)


## Waffe eines Verkaufs-Eintrags ("weapon", sonst aus "part" "sale:<Waffe>"); "" = keiner
static func sale_weapon(entry: Variant) -> String:
	if not is_sale(entry):
		return ""
	var line: Dictionary = entry
	var weapon := str(line.get("weapon", ""))
	if weapon == "":
		weapon = str(line.get("part", "")).trim_prefix(SALE_PART_PREFIX)
	return weapon


## VERKAUF IM PFANDHAUS vorläufig ins Kassenbuch (pawnshops.sell, nur solange mission_open – sonst bucht pawnshops sofort ins
## Profil): true = vermerkt. Der Erlös erscheint gleich im Guthaben (credits), ausgezahlt wird erst beim Sieg.
static func add_sale(slot: int, weapon_id: String, credit: int, player := 0) -> bool:
	if not mission_open() or weapon_id == "" or credit <= 0:
		return false
	if net_wallets() != null:
		_net_append({"kind": KIND_SALE, "slot": slot, "part": SALE_PART_PREFIX + weapon_id, "weapon": weapon_id, "level": 0,
			"cost": -credit, "credit": credit}, player)   # Multiplayer Stufe 4
		return true
	_ledger.append({"kind": KIND_SALE, "slot": slot, "part": SALE_PART_PREFIX + weapon_id, "weapon": weapon_id, "level": 0,
		"cost": -credit, "credit": credit, "profile": str(Profiles.active().get("id", ""))})
	return true


## EIGENES HQ (player_hq.gd, Nutzer 2026-10-25) im SELBEN Kassenbuch: Kosten {kind "hq", slot, part "hq:<was>", level 0, cost,
## mission, profile} – zählen in pending_cost wie ein Mod-Kauf (sie sind kein Verkauf) – und EIN Schnappschuss des Zustands
## {kind "hq", part "hq:state", cost 0, mission, record}. Der Sieg bucht beides (Profiles.commit_mods), sonst verfällt es.
static func add_hq(slot: int, part: String, cost: int, mission: String, player := 0) -> bool:
	if not mission_open() or not part.begins_with(Profiles.HQ_PART_PREFIX) or cost < 0:
		return false
	if net_wallets() != null:
		_net_append({"kind": Profiles.HQ_KIND, "slot": slot, "part": part, "level": 0, "cost": cost, "mission": mission}, player)
		return true
	_ledger.append({"kind": Profiles.HQ_KIND, "slot": slot, "part": part, "level": 0, "cost": cost, "mission": mission,
		"profile": str(Profiles.active().get("id", ""))})
	return true


## Schnappschuss des HQ-Zustands dieser Mission setzen (ersetzt den vorigen; steht immer am Ende des Kassenbuchs)
static func set_hq_state(mission: String, record: Dictionary, player := 0) -> void:
	if not mission_open():
		return
	if net_wallets() != null:
		_net_hq_state(mission, record, player)   # Multiplayer Stufe 4: nur der Schnappschuss DIESES Spielers wird ersetzt
		return
	for i in range(_ledger.size() - 1, -1, -1):
		if str(_ledger[i].get("part", "")) == Profiles.HQ_STATE_PART:
			_ledger.remove_at(i)
	_ledger.append({"kind": Profiles.HQ_KIND, "slot": -1, "part": Profiles.HQ_STATE_PART, "level": 0, "cost": 0,
		"mission": mission, "record": record.duplicate(true), "profile": str(Profiles.active().get("id", ""))})


## Ist dieser Eintrag (bzw. diese Zeile des Endschirms) ein HQ-Posten? ("part" beginnt mit "hq:")
static func is_hq(entry: Variant) -> bool:
	return entry is Dictionary and str((entry as Dictionary).get("part", "")).begins_with(Profiles.HQ_PART_PREFIX)


## Höchste vorläufig gekaufte Stufe eines Teils dieses Platzes im aktiven Profil – 0 = keine
static func pending_level(slot: int, part: String, player := 0) -> int:
	if _runner() == null or _ledger.is_empty():
		return 0
	var id := str(Profiles.active().get("id", ""))
	var net := net_wallets() != null   # Multiplayer Stufe 4: Einträge des Besitzers
	var level := 0
	for entry: Dictionary in _ledger:
		if is_sale(entry):
			continue
		if int(entry.get("slot", -1)) == slot and str(entry.get("part", "")) == part \
				and (_net_mine(entry, player) if net else str(entry.get("profile", "")) == id):
			level = maxi(level, int(entry.get("level", 0)))
	return level


## GEBUCHTE Stufe eines Teils dieses Platzes: Profil oder Kassenbuch, die höhere. Danach richten sich Preis, Höchststufe,
## Brust-Pflicht und Wissenschaftler des nächsten Kaufs. Ohne Mission = die Stufe im Profil.
static func level_of(slot: int, part: String, player := 0) -> int:
	return maxi(Profiles.mod_level(profile_for(player), slot, part), pending_level(slot, part, player))


## Liegt der Agent gerade unter dem Messer (agent.in_surgery)? false für alles ohne OP-Zustand.
static func in_surgery(agent) -> bool:
	if agent == null or not is_instance_valid(agent) or not agent.has_method("in_surgery"):
		return false
	return bool(agent.in_surgery())


## Warum diese Stufe gerade nicht eingebaut werden kann – "" = es geht. Reihenfolge: erst was am Agenten und am Spiel
## liegt (tot/am Boden, kein Profil, schon in der OP), dann was für immer gilt (ausgereizt), dann die Brust-Pflicht, dann
## der Ort, dann der Strom (NO POWER), dann die Wissenschaftler im Labor (NEEDS n SCIENTISTS (m HERE)), zuletzt das Geld – so zeigt ein ausgereiztes
## Teil auch draußen MAXIMUM LEVEL und nicht „geh ins Labor“.
## Ein Agent in der OP ist betäubt (is_down) – er bekommt SURGERY IN PROGRESS, nicht AGENT DOWN.
static func upgrade_problem(agent, part: String) -> String:
	if lab_denied():
		return Modes.TXT_CREDITS   # EIN REGELWERK (E-R) (2026-11-23), M3 (vorher Versus A14): der Modus zählt nur das Partiegeld
	if agent == null or not is_instance_valid(agent) or agent.get("is_dead") == true \
			or (agent.has_method("is_alive") and not agent.is_alive()):
		return ERR_DOWN
	var surgery := in_surgery(agent)
	if agent.get("is_down") == true and not surgery:
		return ERR_DOWN
	if not has_profile(agent):
		return ERR_NO_PROFILE
	if mission_over():
		return ERR_MISSION_OVER
	if surgery:
		return ERR_SURGERY
	var slot := profile_slot(agent)
	if slot < 0:
		return ERR_AGENT
	if not Shop.PARTS.has(part):
		return ERR_PART
	# Stufen aus Profil + Kassenbuch (level_of, Kopf KASSENBUCH): ein vorgemerkter Kauf zählt wie ein gebuchter
	var owner := owner_of(agent)   # Multiplayer Stufe 4 (2026-11-18): 0 im Einzelspieler = aktives Profil wie bisher
	var level := level_of(slot, part, owner)
	if level >= Shop.MOD_MAX:
		return ERR_MAX
	if part != Shop.PART_REQUIRED and level_of(slot, Shop.PART_REQUIRED, owner) < 1:
		return ERR_CHEST_FIRST
	var lab: Variant = lab_of(agent)
	if lab == null:
		return ERR_NOT_IN_LAB
	# Dunkles Labor (Stromkasten oder Verteiler aus, power_grid.gd): keine OP – vor den Wissenschaftlern, die zählen dann nicht
	if not lab_powered(lab):
		return ERR_NO_POWER
	# Wissenschaftler für die Stufe, die jetzt gekauft würde (siehe Kopf) – nur hier, beim Beginn der Operation
	var need := scientists_required(level + 1)
	var have := scientists_in(lab)
	if have < need:
		return scientists_problem(need, have, scientists_away(lab))
	# im Labor, aber gerade im Aufzug/Sog/Fahrzeug (ERR_BUSY) – draußen sagt NOT IN A CYBER LAB mehr
	if agent.get("displaced") == true or agent.get("in_vehicle") != null:
		return ERR_BUSY
	# Der Rest (Guthaben): in einer Mission gegen das Guthaben minus Kassenbuch (credits), sonst mit genau der Prüfung, die
	# gleich auch bucht (Profiles.buy_mod)
	if mission_open():
		return ERR_CREDITS if credits(owner) < Shop.mod_cost(level + 1) else ""
	return Profiles.mod_problem(profile_for(owner), slot, part)


## Nächste Stufe kaufen und die OPERATION beginnen: "" = gekauft und der Agent liegt für SURGERY_SECONDS unter dem Messer
## (danach wirkt die Stufe, agent.install_mod am Ende der OP); sonst der Grund (upgrade_problem oder SAVE FAILED – dann ist
## nichts gebucht und nichts begonnen). Gekauft heißt (Kopf, KASSENBUCH): in einer Mission VORLÄUFIG im Kassenbuch – das
## Profil bleibt bis zum Sieg unberührt –, im freien Spiel sofort im Profil (Profiles.buy_mod, gespeichert). Ein Agent ohne
## OP-Zustand (fremdes Skript) bekommt die Stufe wie früher sofort.
static func upgrade(agent, part: String) -> String:
	var why := upgrade_problem(agent, part)
	if why != "":
		return why
	var slot := profile_slot(agent)
	var owner := owner_of(agent)   # Multiplayer Stufe 4 (2026-11-18): 0 im Einzelspieler
	var level := level_of(slot, part, owner) + 1
	if net_wallets() != null:
		why = _net_buy_mod(slot, part, level, owner)
		if why != "":
			return why
	elif mission_open():
		_ledger.append({"kind": KIND_MOD, "slot": slot, "part": part, "level": level, "cost": Shop.mod_cost(level),
			"profile": str(Profiles.active().get("id", ""))})
	else:
		var profile := Profiles.active()
		why = Profiles.buy_mod(profile, slot, part)
		if why != "":
			return why
		level = Profiles.mod_level(profile, slot, part)
	if agent.has_method("begin_surgery"):
		agent.begin_surgery(part, level, SURGERY_SECONDS)
	elif agent.has_method("install_mod"):
		agent.install_mod(part, level)
	return ""


## Stand der Operation eines Agenten für die Anzeige: {"part", "level", "left", "total"} (Sekunden) oder {} = keine
static func surgery_of(agent) -> Dictionary:
	if not in_surgery(agent) or not agent.has_method("surgery_info"):
		return {}
	var info: Variant = agent.surgery_info()
	return info if info is Dictionary else {}


# ==============================================================================
#  MEHRSPIELER: KASSE JE BESITZER (Multiplayer Stufe 4, 2026-11-18 – VERTRAG mp4 6)
# ==============================================================================
## Besitzer = owner_player des Agenten. Geprüft gegen main.net_wallets.profile_of(owner) (lokaler Spieler: Profiles.active()).
## FREIES SPIEL bucht sofort über net_wallets.book(owner, {"k": "mod"}) beim Besitzer; in einer Mission stehen Käufe, Verkäufe und
## HQ-Posten im Kassenbuch mit "player" (nur beim Host – der Mitspieler hat einen Spiegel seiner Einträge, net_set_ledger); der Sieg
## reicht sie je Spieler über take_pending_of an dessen Ergebnis (facts.purchases). Ohne main.net_wallets (Einzelspieler) läuft
## überall der alte Code wörtlich; jede Funktion oben fragt das mit EINEM net_wallets() ab.

const ERR_SAVE_FALLBACK: String = Profiles.ERR_SAVE


## EIN REGELWERK (E-R) (2026-11-23), M3: Verbietet der Modus des laufenden Spiels das Labor (Modes.allows(…, "lab") – nur ELIMINATION; Grund
## Modes.TXT_CREDITS)? Statt versus_game() (E1, A14). Modus = main.game_mode (Modes.current, beide Rollen); Kampagne, Free Roam,
## Koop, Menü und Editor (kein game_mode → CAMPAIGN): false – dort bleibt alles wörtlich wie vorher.
static func lab_denied() -> bool:
	return mode_denies("lab")


## EIN REGELWERK (E-R) (2026-11-23), M3: true = die Modus-Spalte key ("lab", "pawnshop") ist im laufenden Spiel aus. Ohne Szenenbaum: false.
static func mode_denies(key: String) -> bool:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.current_scene == null:
		return false
	return not Modes.allows(Modes.current(tree), key)


## main.net_wallets (NetWallets, ab GO auf beiden Rechnern) oder null – Einzelspieler, Menü, vor GO
static func net_wallets() -> Object:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.current_scene == null:
		return null
	var w: Variant = tree.current_scene.get("net_wallets")
	return w as Object if w is Object and is_instance_valid(w) else null


## Besitzer eines Agenten im Mehrspieler (owner_player); 0 im Einzelspieler bzw. ohne Feld (= lokaler Spieler)
static func owner_of(agent) -> int:
	if net_wallets() == null or agent == null or not is_instance_valid(agent):
		return 0
	var owner: Variant = agent.get("owner_player")
	return int(owner) if owner != null else 0


## 0 → lokaler Spieler
static func _player(player: int) -> int:
	return Squads.LOCAL_PLAYER if player == 0 else player


## Profil, gegen das geprüft wird: lokaler Spieler bzw. Einzelspieler = Profiles.active(); Mitspieler (beim Host) = Kopie seiner
## Wallet (net_wallets.profile_of – nur lesen, nie speichern)
static func profile_for(player := 0) -> Dictionary:
	var w := net_wallets()
	if w == null or player == 0 or player == Squads.LOCAL_PLAYER:
		return Profiles.active()
	if not w.has_method("profile_of"):
		return {}
	var p: Variant = w.call("profile_of", player)
	return p if p is Dictionary else {}


static func _net_credits(player: int) -> int:
	var profile := profile_for(player)
	if profile.is_empty():
		return 0
	return clampi(int(profile.get("credits", 0)) - pending_cost(player) + pending_sales(player), 0, Profiles.CREDITS_MAX)


## Gehört dieser Kassenbuch-Eintrag dem Spieler (0 = lokal)?
static func _net_mine(entry: Dictionary, player: int) -> bool:
	return int(entry.get("player", 1)) == _player(player)


static func _net_sum(player: int, sales: bool) -> int:
	var total := 0
	for entry: Dictionary in _ledger:
		if not _net_mine(entry, player) or is_sale(entry) != sales:
			continue
		total += sale_credit(entry) if sales else int(entry.get("cost", 0))
	return total


## Eintrag des Besitzers anhängen (player, profile = Kennung seines Profils) und ihm seinen Spiegel schicken
static func _net_append(entry: Dictionary, player: int) -> void:
	var p := _player(player)
	entry["player"] = p
	entry["profile"] = str(profile_for(p).get("id", ""))
	_ledger.append(entry)
	_net_ledger_changed(p)


static func _net_hq_state(mission: String, record: Dictionary, player: int) -> void:
	var p := _player(player)
	for i in range(_ledger.size() - 1, -1, -1):
		if str(_ledger[i].get("part", "")) == Profiles.HQ_STATE_PART and int(_ledger[i].get("player", 1)) == p:
			_ledger.remove_at(i)
	_net_append({"kind": Profiles.HQ_KIND, "slot": -1, "part": Profiles.HQ_STATE_PART, "level": 0, "cost": 0, "mission": mission,
		"record": record.duplicate(true)}, p)


## Mod-Kauf im Mehrspieler: Mission → Kassenbuch des Besitzers; freies Spiel → Buchung beim Besitzer. "" = gekauft.
static func _net_buy_mod(slot: int, part: String, level: int, owner: int) -> String:
	if mission_open():
		_net_append({"kind": KIND_MOD, "slot": slot, "part": part, "level": level, "cost": Shop.mod_cost(level)}, owner)
		return ""
	var w := net_wallets()
	if w == null or not w.has_method("book"):
		return ERR_NO_PROFILE
	var res: Variant = w.call("book", _player(owner), {"k": "mod", "slot": slot, "part": part})
	if res is Dictionary and not bool((res as Dictionary).get("ok", false)):
		var why := str((res as Dictionary).get("why", ""))
		return why if why != "" else ERR_SAVE_FALLBACK
	return ""


## Kassenbuch des Spielers zum Missionsende herausgeben UND seine Einträge entfernen (mission_runner.net_result_facts, je Spieler).
## Nur der eigene Runner bekommt etwas. Einzelspieler: take_pending (unverändert).
static func take_pending_of(runner: Object, player: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if runner == null or not is_instance_valid(runner) or runner.get_instance_id() != _ledger_runner:
		return out
	var p := _player(player)
	for i in range(_ledger.size() - 1, -1, -1):
		if int(_ledger[i].get("player", 1)) == p:
			out.push_front(_ledger[i].duplicate(true))
			_ledger.remove_at(i)
	return out


## Einträge des Spielers (Kopien, Reihenfolge des Kassenbuchs) – für den Spiegel des Mitspielers
static func entries_of(player: int) -> Array:
	var out: Array = []
	var p := _player(player)
	for entry: Dictionary in _ledger:
		if int(entry.get("player", 1)) == p:
			out.append(entry.duplicate(true))
	return out


## Host: dem Besitzer (Mitspieler) seinen Kassenbuch-Spiegel schicken {"k": "ledger", "entries"}; der lokale Spieler liest direkt
static func _net_ledger_changed(player: int) -> void:
	if player == Squads.LOCAL_PLAYER:
		return
	var tree := Engine.get_main_loop() as SceneTree
	var main: Node = tree.current_scene if tree != null else null
	if main == null or main.get("net_client") == true or not main.has_method("net_session"):
		return
	var net: Variant = main.call("net_session")
	if net is Node and is_instance_valid(net) and (net as Node).has_method("send_match"):
		(net as Node).call("send_match", player, {"k": "ledger", "entries": entries_of(player)})


## Mitspieler: Spiegel seiner Kassenbuch-Einträge vom Host (player_hq_site leitet {"k": "ledger"} hierher). Die Anzeige (credits,
## pending, level_of) liest ihn wie ein eigenes Kassenbuch; gebucht wird nur beim Host (facts.purchases → Buchung "result").
static func net_set_ledger(entries: Variant) -> void:
	if not (entries is Array):
		return
	if _ledger_runner == 0:
		var tree := Engine.get_main_loop() as SceneTree
		var main: Node = tree.current_scene if tree != null else null
		var runner: Variant = main.get("mission_runner") if main != null else null
		if runner is Node and is_instance_valid(runner) and (runner as Node).is_inside_tree():
			_ledger_runner = (runner as Node).get_instance_id()
	_ledger.clear()
	for entry: Variant in entries:
		if entry is Dictionary:
			_ledger.append((entry as Dictionary).duplicate(true))
