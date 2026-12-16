extends RefCounted
## city_underground.gd – DER ZUSATZDURCHGANG DES STADTBAUS für Untergrund und Brücken (Plan „Keller, Kellereingänge, Tunnel
## und Brücken“, 2026-10-19). Läuft nach allen Häusern und VOR Werbung, Leitungen (street_wires), Stromnetz und Bake:
## legt den Knoten Passages an, plant (underground_plan) und trägt Tunnel, Brücken und Kellereingänge ein.
##   build           Rasterstadt (city_builder, Haken direkt nach _cover_streets): Gezeichnetes aus city.underground und die
##                   Automatik (UndergroundPlan.plan_grid) – lange Tunnel/Brücken, Platz- und Kellerkiosks inklusive
##   build_freeform  freie Karte (freeform_builder, Schritt 9b) – nur, was gezeichnet ist (UndergroundPlan.plan_layout)
##   rebuild_live    Editor (Etappe 4): alles abräumen (passages.clear) und neu planen/eintragen – OHNE Bake; freie Karte aus
##                   dem CityModel, Rasterstadt aus dem Abschnitt city (Dictionary). Nur im Editor bzw. VOR dem Bake: Ein
##                   Kellerkiosk stanzt sein Loch als BAKE_TEMP vor dem Bake aus (passages.add_entrance meldet es danach).
## CityBuilder.passages bekommt das Ergebnis (beide Stadtarten).
##
## REIHENFOLGE: Passages hängt unter root (nie unter einer Navigationswurzel – nichts davon darf in den Bake), dann setup,
## dann add_tunnel / add_bridge / add_entrance je Spec. Tunnel VOR den Kiosks: Ein Platzkiosk verweist auf seinen Tunnel
## (b = {"entrance": id}), passages.add_entrance verlangt, dass der schon steht. Was Passages ablehnt (leerer Schlüssel),
## zählt nicht mit; ein abgelehnter Tunnel nimmt seinen Platzkiosk mit (der Kiosk wird gar nicht erst angeboten).
## Die Ausstanzung des Kiosks im Gehweg-Netz (BAKE_TEMP vor dem Bake) baut passages.gd selbst.
## Angenommene Kiosks landen als Grundflächen in UndergroundPlan.kiosks: city_builder lässt dort Litfaßsäulen und Automaten
## weg (NACH ihren Würfeln), freeform_dressing liest die gezeichneten selbst (UndergroundPlan.footprints).
## BILANZ: genau EINE Zeile je Stadtbau (final.md §6, zum Grep in Testläufen):
##   UNDERGROUND: basements N (M houses), tunnels N, bridges N, entrances N, long tunnels N, long bridges N
## („long“ = ab UndergroundPlan.LONG_TUNNEL_LENGTH.x bzw. LONG_BRIDGE_SPAN – zählt schon in tunnels/bridges mit). Lehnt Passages Geplantes ab, hängt „(refused: tunnels a, bridges b, entrances c)“ hinten an – das Muster davor bleibt.
## Dazu eine zweite Zeile für die langen Durchgänge und die Kiosks (Nutzerwunsch 2026-10-19, Etappe 3):
##   UNDERGROUND LONG: tunnels N (longest L m), bridges N (longest S m), kiosks cellar N plaza N
## Und eine dritte für die VERSIEGELTEN Häuser (Etappe 4, Nutzerwunsch „gebäude nur durch tunnel zu erreichen“):
##   UNDERGROUND SEALED: houses N (all fronts M, auto vaults A), forced ways F, unreachable U
## (unreachable = alle Fronten zu und interiors.has_way_in false – die KI weicht ihnen aus, der Editor warnt).
##
## VERTRAG: Etappe 2 (build, build_freeform) und Etappe 3 (Kellereingänge, lange Durchgänge) gefüllt; Etappe 4 rebuild_live.

const Passages = preload("res://scripts/world/underground/passages.gd")
const UndergroundPlan = preload("res://scripts/world/underground/underground_plan.gd")

## Ab dieser Weglänge (m) zählt ein Durchgang in der Zeile „UNDERGROUND LONG“ als lang (= SkybridgeKit.LONG_SPAN; Tunnel
## ab UndergroundPlan.LONG_TUNNEL_LENGTH.x)
const LONG_BRIDGE_SPAN := 16.0


## Rasterstadt: Passages anlegen, unter root hängen, planen und eintragen. context wie UndergroundPlan.plan_grid
## ("navigation" ergänzt build selbst, "keep_clear": Orte der Missionsdinge).
static func build(root: Node3D, navigation, interiors, materials, edits: Dictionary, context := {}) -> Passages:
	var passages := _create(root, navigation, interiors, materials)
	var plan_context := context.duplicate()
	if not plan_context.has("navigation"):
		plan_context["navigation"] = navigation
	_register(passages, interiors, UndergroundPlan.plan_grid(interiors, edits, plan_context))
	return passages


## Freie Karte: dasselbe aus dem Modell (layout.tunnels/bridges/entrances – nur Gezeichnetes, final.md E8).
static func build_freeform(root: Node3D, navigation, interiors, materials, model) -> Passages:
	var passages := _create(root, navigation, interiors, materials)
	_register(passages, interiors, UndergroundPlan.plan_layout(interiors, model))
	return passages


## Editor: Durchgänge nach einer Änderung neu aufbauen, ohne zu backen (Kopf). model = CityModel (freie Karte:
## UndergroundPlan.plan_layout) oder der Missionsabschnitt city als Dictionary (Rasterstadt: plan_grid samt Automatik).
## materials bleibt für den Vertrag stehen – Passages hat seine Materialien aus setup. Ergebnis wie _register:
## {"made": {tunnels, bridges, entrances}, "refused": {…}} – {} ohne Register. Druckt keine Bilanzzeilen (der Editor baut oft).
## Häuser, die das Haus-Werkzeug in derselben Übernahme neu gebaut hat, haben neue Einträge in interiors: deshalb NACH dem
## Hausneubau aufrufen (editor_city_live, revision()).
static func rebuild_live(passages, interiors, _materials, model) -> Dictionary:
	if passages == null or not is_instance_valid(passages) or interiors == null:
		return {}
	passages.clear()
	var plan: Dictionary
	if model is Dictionary:
		plan = UndergroundPlan.plan_grid(interiors, model, {})
	else:
		plan = UndergroundPlan.plan_layout(interiors, model)
	return _register(passages, interiors, plan, true)


static func _create(root: Node3D, navigation, interiors, materials) -> Passages:
	var passages := Passages.new()
	# setup VOR add_child: Passages._enter_tree prüft die harte Regel (nicht unter navigation.sidewalks/streets) nur, wenn
	# es die Navigation schon kennt – andersherum lief die Prüfung ins Leere.
	passages.setup(interiors, navigation, materials)
	root.add_child(passages)
	return passages


## Specs des Plans eintragen und die Bilanzzeilen schreiben (Kopf); quiet = ohne Zeilen (Editor). Ergebnis: Zählung
## {"made": {tunnels, bridges, entrances}, "refused": {…}}
static func _register(passages: Passages, interiors, plan: Dictionary, quiet := false) -> Dictionary:
	UndergroundPlan.kiosks = []
	var made := {"tunnels": 0, "bridges": 0, "entrances": 0}
	var refused := {"tunnels": 0, "bridges": 0, "entrances": 0}
	var longest := {"tunnels": 0.0, "bridges": 0.0}
	var long_made := {"tunnels": 0, "bridges": 0}
	var kiosk_made := {"cellar": 0, "plaza": 0}
	var dead_tunnels := {}   # abgelehnte Tunnel, die zu einem Platzkiosk führen: der Kiosk entfällt mit
	for kind: String in ["tunnels", "bridges", "entrances"]:
		var list: Variant = plan.get(kind, [])
		for spec: Variant in (list if list is Array else []):
			if not (spec is Dictionary):
				continue
			var d: Dictionary = spec
			var key := ""
			match kind:
				"tunnels":
					key = passages.add_tunnel(d)
					if key == "" and _kiosk_end(d) != "":
						dead_tunnels[str(d.get("id", ""))] = true
				"bridges":
					key = passages.add_bridge(d)
				_:
					var to: Variant = d.get("to")
					if to is Dictionary and dead_tunnels.has(str((to as Dictionary).get("tunnel", ""))):
						refused[kind] += 1
						continue
					key = passages.add_entrance(d)
					if key != "":
						UndergroundPlan.kiosks.append(UndergroundPlan.footprint(d))
						var kiosk_kind := "plaza" if str(d.get("kind", "")) == "plaza" else "cellar"
						kiosk_made[kiosk_kind] += 1
			if key == "":
				refused[kind] += 1
				continue
			made[kind] += 1
			if kind != "entrances":
				var length := _length(d.get("pts"))
				longest[kind] = maxf(float(longest[kind]), length)
				var threshold := UndergroundPlan.LONG_TUNNEL_LENGTH.x if kind == "tunnels" else LONG_BRIDGE_SPAN
				if length >= threshold:
					long_made[kind] += 1
	var result := {"made": made, "refused": refused}
	if quiet:
		return result
	var levels := 0
	var houses := 0
	if interiors != null:
		for entry: Variant in interiors.entries:
			var n := int(interiors.basements_of(entry))
			levels += n
			if n > 0:
				houses += 1
	var line := "UNDERGROUND: basements %d (%d houses), tunnels %d, bridges %d, entrances %d, long tunnels %d, long bridges %d" % [
		levels, houses, made["tunnels"], made["bridges"], made["entrances"], long_made["tunnels"], long_made["bridges"]]
	if int(refused["tunnels"]) + int(refused["bridges"]) + int(refused["entrances"]) > 0:
		line += " (refused: tunnels %d, bridges %d, entrances %d)" % [refused["tunnels"], refused["bridges"],
			refused["entrances"]]
	print(line)
	print("UNDERGROUND LONG: tunnels %d (longest %.1f m), bridges %d (longest %.1f m), kiosks cellar %d plaza %d" % [
		long_made["tunnels"], longest["tunnels"], long_made["bridges"], longest["bridges"], kiosk_made["cellar"],
		kiosk_made["plaza"]])
	var sealed := sealed_stats(interiors)
	print("UNDERGROUND SEALED: houses %d (all fronts %d, auto vaults %d), forced ways %d, unreachable %d" % [
		sealed["houses"], sealed["all"], UndergroundPlan.auto_sealed.size(),
		int(UndergroundPlan.last_stats.get("v:forced", 0)), sealed["unreachable"]])
	return result


## VERSIEGELTE Häuser zählen (Kopf, dritte Zeile; auch für Tests): {"houses": mit mindestens einer versiegelten Front,
## "all": alle Fronten zu, "unreachable": alle zu und interiors.has_way_in false}. Ohne Kern-API (sealed_fronts) alles 0.
static func sealed_stats(interiors) -> Dictionary:
	var out := {"houses": 0, "all": 0, "unreachable": 0}
	if interiors == null:
		return out
	var can_all: bool = interiors.has_method("all_sealed")
	var can_way: bool = interiors.has_method("has_way_in")
	for entry: Variant in interiors.entries:
		var raw: Variant = entry.get("sealed_fronts")
		if not (raw is Array) or (raw as Array).is_empty():
			continue
		out["houses"] += 1
		if can_all and bool(interiors.all_sealed(entry)):
			out["all"] += 1
			if can_way and not bool(interiors.has_way_in(entry)):
				out["unreachable"] += 1
	return out


## Kennung des Kiosks am Ende b eines Tunnels, sonst ""
static func _kiosk_end(spec: Dictionary) -> String:
	var b: Variant = spec.get("b")
	if b is Dictionary and (b as Dictionary).has("entrance"):
		return str((b as Dictionary)["entrance"])
	return ""


## Waagerechte Weglänge der Spec-Punkte
static func _length(raw: Variant) -> float:
	var total := 0.0
	if raw is PackedVector3Array:
		var pts: PackedVector3Array = raw
		for i in pts.size() - 1:
			total += Vector2(pts[i + 1].x - pts[i].x, pts[i + 1].z - pts[i].z).length()
	return total
