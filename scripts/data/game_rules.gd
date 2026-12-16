extends RefCounted
## game_rules.gd – REGELN DES GANZEN SPIELS (EIN REGELWERK (E-R) (2026-11-23), VERTRAG 2 und 4.1).
## EIN REGELWERK (E-R) (2026-11-23): Regeln des ganzen Spiels; Paarwerte wirken nur zwischen Agenten verschiedener Seiten;
## weapon_stats bleibt Grundtabelle; Weltdeckel stehen nur hier.
## Herkunft: die Werte von scripts/data/versus_rules.gd (Versus 0.9 (E1) (2026-11-22)), Namen und Zahlen wörtlich übernommen.
## Einzelspieler- und Mehrspieler-Mechaniken sind GLEICH (Grundsatz W7): eine Regel fragt höchstens nach MODUS (modes.gd),
## SEITE (Squads) und FIGURENART – nie nach Mensch/Computer oder Netz. Was zwischen den Modi abweicht (Zugang, Ablauf:
## gesperrte Geräte, Kit, Tragegrenzen, Lager, Polizei, HQ …), steht NUR in scripts/data/modes.gd.
## Laden: per preload erlaubt und gewollt (A22 für diese Datei aufgehoben, VERTRAG 1). Nur statisch: Konstanten und statische
## Funktionen, kein Zustand.


# ==============================================================================
## AGENTS (Paarregeln)
# ==============================================================================
## Gelten nur für Treffer eines Agenten (oder seines Gefolges) einer Seite auf einen Agenten einer FEINDLICHEN Seite
## (CombatRules.pair) – Passanten, Polizei und Stadt spüren davon nichts. Mit nur einer Seite (Kampagne, Free Roam allein,
## Koop) wirkt keiner dieser Werte.

## Waffenfaktor auf feindliche Agenten (Schütze = Agent, ausdrücklich genannte Waffe; sonst 1,0)
## Versus 0.9 (E1) Nacharbeit (2026-11-22): nach den M6-Duellen mit vollem Magazin und Takt je Sekunde
## auf DESIGN 7.4 gestellt – Treffer bis Tod auf 100 LP: Uzi 28 (×0,52 = 3,64; bei Trefferquote ~0,81 auf 10 m ~3,7 s – mit 0,55
## gemessen 3,2 s), Minigun 50 (×0,34 = 2,04; 2,95 s), Pulse Laser 10 (×0,36 = 10,1; 3,16 s), Mace 10 (×0,42 = 10,1; 4,05 s);
## Lance 24/s (4,17 s) und Flamer (3,46 s) unverändert.
const FACTOR := {"uzi": 0.52, "minigun": 0.34, "pulse_laser": 0.36, "plasma_lance": 0.40, "electron_mace": 0.42, "flamer": 0.42}
const MINIGUN_SPREAD := 3.0          # Grad (statt 5) – nur auf ein feindliches Agenten-Ziel
const R1_MAX_SHARE := 0.95           # R1: ein Treffer höchstens 95 % von max_health (Ausnahme CTX_CORE)
const RIFLE_HEAD := 60.0             # R2 (absolut, statt max_health + 1000)
const RIFLE_CHEST := 40.0
const RIFLE_LOW := 20.0
const PRECISION_TOP := 1.55          # R2: Präzisionsziel auf feindlichen Agenten oben bei 1,55 m kappen
const PIERCE := [1.0, 0.5, 0.25]     # Durchschlag: 1., 2., 3. getroffene Figur (Faktor nur auf feindliche Agenten)
const MOVE_SPREAD_WALK := 0.6        # R3: + Grad, Ziel geht (waagerecht ≥ MOVE_WALK_SPEED)
const MOVE_SPREAD_RUN := 1.5         # R3: + Grad, Ziel rennt (≥ MOVE_RUN_SPEED = config CONSPICUOUS_RUN_SPEED)
const MOVE_WALK_SPEED := 0.5
const MOVE_RUN_SPEED := 4.2
const STUN_MAX_S := 3.0              # R4: Betäubung höchstens 3 s je Fenster …
const STUN_IMMUNE_S := 8.0           # … danach 8 s immun
const SLOW_MIN := 0.4                # R4 (E1 ohne Anwendung, siehe A6)
const FALL_CAP := 70.0               # R5: Sturzschaden nach feindlichem Stoß/Wurf höchstens 70 LP je Marke (DESIGN 7.2 R5);
                                     #     ein Opfer mit weniger LP kann daran sterben
const FALL_MARK_S := 6.0             # … solange die Marke so frisch ist
## Versus 0.9 (E1) Nacharbeit 2 (2026-11-22): Rest der Marke nach einem feindlichen Treffer MIT Schaden und Wurf (Rakete, Granate,
## Ladung …) – Sturz, Einsturz, Trümmer, Wagen und jeder andere Schaden an combat vorbei ziehen zusammen höchstens so viel ab
## (CombatRules.on_apply). Der Repulsor (Stoß ohne Schaden) behält FALL_CAP. BEGRÜNDUNG: Rakete 47,7 (gemessen, alle Werferduelle)
## + ihr Brand 2,5 s × 12 LP/s = 30 → 77,7, Luft bis 100 = 22,3; 15 lässt 7 LP Rand – ein Sturz/Stoß nach EINER Rakete tötet nie,
## der zweite Treffer bleibt nötig (Launcher 2 Treffer ~3,5 s, DESIGN 7.4). Mit FALL_CAP 70 genügte eine Rakete + Sturz.
const KNOCK_FALL_CAP := 15.0
const LOCK_S := 0.6                  # R8: das Linienziel so lange gehalten, dann erst der erste Schuss darauf
const LOCK_IDLE_S := 0.25            # R8: ohne Abfrage so lange → LOCK endet (Wegstecken, Tod, Agent nicht mehr bereit)
const REVEAL_HIT_S := 1.5            # R10
const STAB_BACK := 30.0              # MD-9 gegen feindliche Agenten (hinten / Seite / vorn, nie Sofort-Tod)
const STAB_FLANK := 15.0
const STAB_FRONT := 8.0
const CHARGE_CORE_M := 1.5           # HE/Remote: tödlicher Kern (statt 2,5); nie größer als der Kern des Aufrufers
const SENTRY_SHOT := 10.0            # Cerberus je Schuss auf feindliche Agenten (statt 20)
const SENTRY_SHOT_ARMOR := 1.0       # Kugeln voll (statt 0,6)
const RIDER_CAP := 90.0              # A21: Wrack + Bombe + Brand zusammen höchstens so viel auf einen feindlichen Insassen
const RIDER_MARK_MS := 3000
## A20: EIN Täterfenster für KILL FEED, Abschuss und Todes-Rückblick (EIN REGELWERK (E-R) (2026-11-23): auch der
## Einzelspieler-Rückblick; ein eigenes RECAP_WINDOW_MS gibt es nicht mehr)
const BLAME_WINDOW_MS := 6000
## Trefferart je Schadensweg (CombatRules.on_damage, rec "ctx"). combat.gd übergibt diese Kennzahlen als Zahl.
const CTX_HIT := 0
const CTX_BLAST := 1
const CTX_CORE := 2
const CTX_BURN := 3
const CTX_STAB := 4
const CTX_OTHER := 5

const CHARGES_PREFIX := "charges:"   # Marke "charges:<id>:<n>" in Ausrüstungslisten (Modes.filter_loadout)


## Waffenfaktor auf feindliche Agenten (unbekannt = 1,0).
static func factor(weapon_id: String) -> float:
	return float(FACTOR.get(weapon_id, 1.0))


## R3: Zusatzstreuung (Grad) nach dem waagerechten Tempo des Ziels – 0 stehend, WALK gehend, RUN rennend.
static func move_spread(target_speed: float) -> float:
	if target_speed >= MOVE_RUN_SPEED:
		return MOVE_SPREAD_RUN
	if target_speed >= MOVE_WALK_SPEED:
		return MOVE_SPREAD_WALK
	return 0.0


## MD-9 gegen feindliche Agenten: wie combat.stab_damage (front = Vision.front_dot beim Ausholen), aber hinten STAB_BACK,
## seitlich STAB_FLANK → vorn STAB_FRONT linear, nie INF (kein Sofort-Tod, kein Zerfall).
static func stab(front: float, back_cos: float, front_cos: float) -> float:
	if front <= back_cos:
		return STAB_BACK
	var t := clampf((front - back_cos) / maxf(front_cos - back_cos, 0.001), 0.0, 1.0)
	return lerpf(STAB_FLANK, STAB_FRONT, t)


## R2: Gewehrschaden nach Trefferzone (combat._hit_zone): "kopf" 60, "brust" 40, sonst 20 – absolut.
static func rifle_zone(zone: String) -> float:
	if zone == "kopf":
		return RIFLE_HEAD
	if zone == "brust":
		return RIFLE_CHEST
	return RIFLE_LOW


# ==============================================================================
## DEVICES
# ==============================================================================
## Geräte- und Eigenregeln: gelten in JEDEM Modus für jeden Besitzer, unabhängig vom Paar (VERTRAG 2.2, 2.4).
## (Die Knockout-Gaswolke hat kein eigenes Maß mehr: 30 s aus weapon_stats für jeden Werfer, G1.)
const FUSE_RING_M := 4.0             # Zünderring HE/Ion/Remote (W3)
const REMOTE_BLINK_M := 10.0         # scharfe Remote blinkt für Feinde in so viel Abstand (W4)
const ION_SENTRY_OFF_S := 8.0        # Ion Mine legt Cerberus in ihrem Radius so lange lahm – jeden Turm, auch eigene (G3)
const SENTRY_LIFE_S := 25.0          # Cerberus-Laufzeit (statt 40) – EIN REGELWERK (E-R) (2026-11-23): für JEDEN Besitzer (G2)
const MISSILE_WARN_PAD := 2.0        # gewarnt wird jeder lebende Agent einer anderen Seite in radius + 2 m um den Zielpunkt (W2)
const MISSILE_WARN_MIN_S := 1.0      # Warndauer mindestens (Dauer = max(Strecke / speed, 1,0 s)); KEINE Bedingung
## EIN REGELWERK (E-R) (2026-11-23), G4 Eigenbeschuss: DIREKTER Schaden (ctx HIT/BURN/STAB) eines Agenten oder Gefolgsmanns
## einer Seite auf einen Agenten DERSELBEN Seite (auch auf sich selbst) × 0,5 – nur unter max_health (sicherer Tod bleibt Tod),
## nie im Psycho-Anfall (dort combat.PSYCHO_AGENT_DAMAGE), nie auf Explosionswegen (dort combat.AGENT_BLAST_FACTOR wie bisher).
const FRIENDLY_FACTOR := 0.5
## EIN REGELWERK (E-R) (2026-11-23), G5 Medikit UNDER FIRE: hat in den letzten UNDER_FIRE_MS ein Schütze einer FREMDEN Seite
## den Heilenden getroffen → MEDIKIT_UNDER_FIRE_HEAL LP und MEDIKIT_UNDER_FIRE_PAUSE_S Pause; sonst weapon_stats (60 LP, 1,5 s).
const UNDER_FIRE_MS := 4000          # Startwert
const MEDIKIT_UNDER_FIRE_HEAL := 40.0
const MEDIKIT_UNDER_FIRE_PAUSE_S := 3.0


# ==============================================================================
## CAPS
# ==============================================================================
## EIN REGELWERK (E-R) (2026-11-23), VERTRAG 2.3: Weltdeckel stehen NUR hier; die Gerätedateien lesen sie
## (const MAX_… := GameRules.…_WORLD) und rechnen ihren Anteil je Seite selbst: side_cap(Weltdeckel, Squads.side_count()).
## Allein (eine Seite) = Weltdeckel wie bisher; Team 0 (NPC) zählt nur gegen den Weltdeckel.
const FOLLOWERS_WORLD := 10          # Gefolge (C1): 10 / 5 / 3 / 2 je Seite bei 1 / 2 / 3 / 4 Seiten
const DOMES_WORLD := 3               # Displacertron-Kuppeln (C2): 3 / 1 / 1 / 1
const BUBBLES_WORLD := 3             # Chromotap-Zeitblasen (C3): 3 / 1 / 1 / 1
const SENTRIES_WORLD := 6            # arbeitende Cerberus (C4): 6 / 3 / 2 / 1 je Seite …
const SENTRY_PER_AGENT := 2          # … und höchstens so viele je Agent (gilt überall wie bisher)


## Anteil einer Seite am Weltdeckel: max(1, welt / seiten), ganzzahlig (seiten < 1 zählt als 1).
static func side_cap(world: int, sides: int) -> int:
	@warning_ignore("integer_division")
	return maxi(1, world / maxi(sides, 1))
