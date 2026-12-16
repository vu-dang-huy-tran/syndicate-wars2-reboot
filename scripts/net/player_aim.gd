extends RefCounted
## player_aim.gd – ZIELEN UND ABZUG JE SPIELER (Multiplayer Stufe 0, 2026-11-17). Bis Stufe 0 lag das als Bildschirmpunkt und
## Auswahl im Singleton combat (_trigger, _aim_*, _held …). Jetzt ein Zustand je Spieler in WELTKOORDINATEN: Die lokale
## Eingabe füllt den EINGABE-Block jedes Bild aus Maus und Kamera (combat-Füller), ein Testtreiber oder später das Netz von
## außen (Befehl AIM). Den ABZUG-Zustand schreibt nur der Ausführer (combat.press/release/_process). Der LOKAL-Block gehört
## allein dem Füller des lokalen Spielers und wird nie übertragen.
## Wohnort: squad.aim (je Trupp genau eines, in squad._init angelegt).

var player := 1

# --- EINGABE (Weltkoordinaten; lokal vom Füller, beim Treiber/Netz von außen; übertragbar) ---
var group: Array = []            # Agenten am Abzug (lokal: aus agent.selected, Reihenfolge von squad.agents)
var ray_from := Vector3.ZERO     # Kamerastrahl (Präzisionswaffen, Pfeiler-/Radar-/Anheft-Strahl)
var ray_dir := Vector3.FORWARD
var point := Vector3.ZERO        # aufgelöster Zielpunkt (bis Stufe 0 combat._aim_point)
var normal := Vector3.UP         # combat._aim_normal
var bomb := Vector3.INF          # combat._aim_bomb (INF = keine)
var walker = null                # höchstens EINES von walker/car/drone/spider gesetzt (wie bisher)
var car = null
var drone = null
var spider = null
var pillar := {}                 # nur beim Druck: {entry/building, index} (target_info.hovered_pillar + Strahl)
var radar = null                 # nur beim Druck (hack_orders.radar_under(ray))
## ZIELFERNROHR (2026-11-25), Vertrag S/zielfernrohr/VERTRAG.md §6: der Spieler schaut durchs Fernrohr (lokal: combat-Füller aus
## combat.scope_agent; Netz: "sc" in den 20-Hz-AIM-Paketen und im FIRE_PRESS-Schnappschuss). Wirkt bei allen Spielern gleich: Der
## Aggressions-Regler ruht für den Visier-Schützen (combat player_busy), combat pflegt daraus die Agenten-Meta sw2_scope (Glanz).
var scope := false

# --- ABZUG-ZUSTAND (Simulation, nur der Ausführer schreibt) ---
var trigger := false             # combat._trigger
var press_time := 0.0            # _press_time
var held := false                # _held
var held_time := 0.0             # _held_time
var hold_done := false           # _hold_done
var hold_attack := false         # _hold_attack
var hold_dissolve = null         # _hold_dissolve
var hold_pillar := {}            # _hold_pillar
var single_shooter = null        # _single_shooter
var next_shooter := 0            # _next_shooter

# --- LOKAL (nur Füller des lokalen Spielers, nie übertragen) ---
var screen := Vector2.ZERO       # _aim_screen
var dirty := false               # _aim_dirty
var idle := 0.0                  # _aim_idle


## Steht der Agent am Abzug? (Ersatz für agent.selected in combat; keine Allokation)
func has(agent) -> bool:
	return group.has(agent)


## Kopiert NUR den Eingabe-Block (Befehl AIM, Schnappschuss). Die Gruppe wird in place übernommen (kein neues Array).
func copy_input_from(src) -> void:
	if src == null or src == self:
		return
	group.clear()
	group.append_array(src.group)
	ray_from = src.ray_from
	ray_dir = src.ray_dir
	point = src.point
	normal = src.normal
	bomb = src.bomb
	walker = src.walker
	car = src.car
	drone = src.drone
	spider = src.spider
	pillar = src.pillar
	radar = src.radar
	scope = bool(src.scope)   # ZIELFERNROHR (2026-11-25)


## Kein Ziel unter dem Zeiger (Punkt und Strahl bleiben)
func clear_targets() -> void:
	walker = null
	car = null
	drone = null
	spider = null
	bomb = Vector3.INF
	pillar = {}
	radar = null


## Das gesetzte Ziel (Walker, Wagen, Drohne oder Spinne) oder null
func target_node():
	if walker != null:
		return walker
	if car != null:
		return car
	if drone != null:
		return drone
	if spider != null:
		return spider
	return null
