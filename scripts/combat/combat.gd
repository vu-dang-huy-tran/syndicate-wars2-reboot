extends Node3D
## combat.gd – Kampfsystem: Rechtsklick in die Welt lässt die ausgewählten Agenten mit ihrer gezogenen Waffe
## feuern. Jede Waffe hat eigenes Verhalten, Schaden, Effekte und Sounds (Werte: weapon_stats.gd,
## Effekte: fx.gd). Das Ziel folgt der Maus.
##   Kurzer Rechtsklick: genau EIN Agent schießt – reihum der nächste, der gerade nicht nachlädt.
##   Rechte Taste gedrückt halten (ab HOLD_TIME): alle ausgewählten Agenten feuern gemeinsam.
##   Steht ein Kamerad in der Schusslinie, tritt der Schütze erst zur Seite und feuert dann.
##
## Ziele: Passanten (Lebenspunkte, Panik), Autos (explodieren), Polizeidrohnen, Militärspinnen (spiders.gd), Straßenobjekte
## (props.gd: Laternen, Tonnen, Automaten, Bäume), Bauwerke (destruction.gd: Fassadenglas,
## Strukturen, Einsturz) und Wände (Einschläge). Die eigenen Agenten werden von direkten Schüssen nie
## getroffen, von Explosionen aber schon (halber Schaden). Dasselbe gilt für die Gefolgsleute (bekehrt mit
## dem Persuadertron): Schüsse der eigenen Seite – Agent wie Gefolgsmann – gehen durch die eigenen Leute
## hindurch (is_squad_side), Explosionen nicht. Wer in einem Wagen sitzt (Auto, Flugwagen), steht in
## keiner Trefferliste: Getroffen wird der Wagen, der Schaden erreicht ihn nur darüber (siehe _targets).
## JEDE Schadensquelle geht durch dieselben zwei Stellen: _trace sucht das Ziel (Figur, Auto, Drohne,
## Objekt, Struktur), _apply_hit verteilt den Schaden. Wer eine neue Waffe oder Falle baut, ruft diese
## beiden - eigene Ziel-Schleifen je Waffe haben genau die Lücken erzeugt, die „alles ist zerstörbar“
## wieder schließen musste: Keule ohne Objekte und Drohnen, Mine und Draht ohne Fahndungsmeldung,
## Autoramme ohne alles.
##
## Der PERSUADERTRON schießt nicht: Ein Rechtsklick auf eine Person schickt einen Agenten hin
## (persuade_orders.gd), bekehrt wird erst im Nahkontakt (persuade_now, Effekt: conversion_fx.gd).
##
## HÖHE IST EIN VORTEIL: Jede Reichweitenprüfung läuft über WeaponStats.range_with_height(stats, Mündung,
## Ziel). Wer höher steht als sein Ziel – am Fenster eines Obergeschosses, auf dem Dach – schießt weiter,
## nach oben gibt es keinen Zuschlag (npc_combat.gd rechnet mit derselben Formel zurück). Getroffen wird
## der ganze Körper vom Knie bis über den Kopf (_trace), nicht nur ein Punkt auf Brusthöhe: Sonst käme ein
## Schuss von unten, der gerade über eine Brüstung streicht, nie an dem an, der dahinter steht.

## Explosionen in Kameranähe: Stärke 0..2 (für Kamerawackeln)
signal shake_requested(strength: float)
signal nuke_view_requested(spot: Vector3)   # Atombombe: Kamera auf den Pilz ziehen (camera_rig.nuke_view)
## Meldungen für Aufmerksamkeit (notoriety.gd) und Fraktionen (npc_combat.gd). shooter: Agent, bewaffneter NPC oder null.
signal shots_fired(shooter, position: Vector3)
signal person_hurt(shooter, victim)
signal person_killed(shooter, victim)
signal explosion_caused(shooter, position: Vector3, radius: float)
signal persuaded(agent, target)
## ANGRIFF BEGINNT (Nutzerwunsch 2026-10-11: „wenn jemand sieht dass ich jemanden attackiere“): Ein Agent greift eine
## Person an – beim MD-9 im Augenblick des Ausholens (dissolve_orders._arrive), bei jeder anderen Waffe mit dem Schuss
## eines nicht durchgedrehten Agenten auf die Person unter dem Zeiger (_report_attack, je Agent höchstens alle
## ATTACK_REPEAT_MS). Gemeldet wird der VERSUCH, nicht der Treffer: Auch ein Fehlschuss, ein lautloser Repulsor-Stoß
## oder eine Klinge, die nur ritzt, ist ein Angriff, den jemand sehen kann. Ob ihn jemand SIEHT, entscheidet der
## Empfänger (notoriety.seen_floor über den Sichtkegel).
signal attack_started(attacker, victim)
## Munitionsstand einer Figur hat sich geändert (HUD, Meldungen). left = Vorrat, 0 = leer.
signal ammo_changed(shooter, weapon_id: String, left: int)
## Die Tarnung eines Agenten ist gefallen (break_disguise): feindlicher Treffer oder Hack-Zeuge (shooter null).
signal disguise_broken(agent, shooter)
## Eine Granate ist geworfen (pos = vorausgesagte Landestelle) oder eine Zeitladung liegt (High Explosive, Ion Mine;
## pos = Liegeplatz). radius = Wirkungsradius, fuse = Sekunden bis zur Wirkung, thrower = Werfer/Leger oder null.
## Für Umstehende, die auseinanderlaufen sollen (npc_tactics.gd). Eine geworfene Ladung meldet sich zweimal: beim
## Wurf (Flugzeit + Zünder) und beim Aufsetzen mit dem genauen Liegeplatz.
signal grenade_thrown(pos: Vector3, radius: float, fuse: float, thrower)
## ANONYME EXPLOSION (Nutzer 2026-10-19 zur Autobombe: „das kann man nicht nachvolziehen wer das war“): Eine ferngezündete
## Remote Explosive (remote_bombs.blow) und alles, was sie in der Kette mitreißt, explodiert OHNE Täter – _explode bekommt
## agent = null. Damit gibt es keine Notorität, kein „seen attacking“, keine Fahndung, keine Vergeltung, keine Zeugenmeldung
## (person_hurt/person_killed gehen ohne Schützen gar nicht erst hinaus, explosion_caused meldet null). Panik bleibt (_alarm).
## bomb_owner = wessen Bombe es war – NUR für die Missionsstatistik (mission_penalties: getötete Zivilisten, Sachschaden), die sonst
## eine täterlose Explosion niemandem anrechnet. Missionsziele (COND_DEAD) prüfen ohnehin nur is_dead. Kommt vor dem Schaden
## (begin_anonymous), damit auch ein im selben Takt zerstörter Wagen schon zugeordnet werden kann.
signal anonymous_blast(bomb_owner, position: Vector3, radius: float)
## ZIELFERNROHR (2026-11-25), Vertrag S/zielfernrohr/VERTRAG.md §4.5/§8.2: Kugelschuss des EIGENEN Visier-Schützen (scope_agent), nur
## auf diesem Rechner – Blüte, Kugelspur von hinten und Rückstoß hängen daran (sniper_scope verbindet es mit camera_rig.scope_kick).
## path = Schussweg (geknickt um Schwarze Löcher) oder [Mündung, Endpunkt].
signal scope_shot(muzzle: Vector3, path: PackedVector3Array, stats: Dictionary)

const Config = preload("res://scripts/config.gd")
const AgentScript = preload("res://scripts/characters/agent.gd")
const WeaponStats = preload("res://scripts/combat/weapon_stats.gd")
const Fx = preload("res://scripts/combat/fx.gd")
const ShoveCollisions = preload("res://scripts/combat/shove_collisions.gd")
const Shockwave = preload("res://scripts/combat/shockwave.gd")
const Domes = preload("res://scripts/combat/domes.gd")
const RazorWires = preload("res://scripts/combat/razor_wires.gd")
const TimeBubbles = preload("res://scripts/combat/time_bubbles.gd")
const Marks = preload("res://scripts/combat/marks.gd")
const SoftCoatGovernor = preload("res://scripts/characters/soft_coat_governor.gd")
const Probe = preload("res://scripts/util/perf_probe.gd")   # Stoppuhr der Messläufe (SW2_AI_PROF=1), sonst stumm
const Gore = preload("res://scripts/combat/gore.gd")
const WeaponModel = preload("res://scripts/characters/weapon_model.gd")
const MeshFactory = preload("res://scripts/util/mesh_factory.gd")
const VehicleBuilder = preload("res://scripts/vehicles/vehicle_builder.gd")
const Water = preload("res://scripts/effects/water.gd")
const ConversionFx = preload("res://scripts/effects/conversion_fx.gd")
const DissolveFx = preload("res://scripts/effects/dissolve_fx.gd")
const Vision = preload("res://scripts/characters/vision.gd")
const VehicleGuns = preload("res://scripts/combat/vehicle_guns.gd")   # crew_sees: Kegel der Insassen (_patrol_sees, _drone_sees_stab)
const BlackHoles = preload("res://scripts/combat/black_holes.gd")
const Impacts = preload("res://scripts/combat/impacts.gd")
const Terrain = preload("res://scripts/world/terrain.gd")
const Levels = preload("res://scripts/world/levels.gd")   # Keller-Ebenen (28/29) für Zielstrahl und Bodenabtastung
const UndergroundView = preload("res://scripts/world/underground/underground_view.gd")   # is_cut: Boden über gezeigten Kellern
const Sentries = preload("res://scripts/combat/sentries.gd")
const AgentStance = preload("res://scripts/combat/agent_stance.gd")   # AGGRESSIONS-REGLER je Agent (Selbstfeuer, eigene Wege)
const PlasmaLances = preload("res://scripts/combat/plasma_lances.gd")
const RemoteBombs = preload("res://scripts/combat/remote_bombs.gd")
## Multiplayer Stufe 0 (2026-11-17): Zielen/Abzug je Spieler (PlayerAim), Trupp-Register (Squads), Befehlsweg (Commands), Netz-IDs
const PlayerAim = preload("res://scripts/net/player_aim.gd")
const Squads = preload("res://scripts/net/squads.gd")
const Commands = preload("res://scripts/net/commands.gd")
const Command = preload("res://scripts/net/command.gd")
const NetIds = preload("res://scripts/net/net_ids.gd")
const WalkerScript = preload("res://scripts/characters/walker.gd")   # script_walkers: wer gerade eine Kiosktreppe geht (_trace)
## EIN REGELWERK (E-R) (2026-11-23): Regeln des ganzen Spiels (Stich gegen Agenten einer feindlichen Seite, Ion-Lähmung des Cerberus)
const GameRules = preload("res://scripts/data/game_rules.gd")

## KIOSKTREPPE (Nutzer 2026-10-20: „ich kann während sie die treppe runter gehen/laufen immer noch waffen zielen/feuern“): Wer die
## Treppe geht (walker.follow_script_path), zielt und schießt wie im Laufen; beschossen wird er wie jeder andere (Trefferprüfung an
## der Körperachse, _trace). Im Schacht stehen aber Kollisionen, die man nicht sieht: die Ground-Box (y -1..0, ohne Loch – die
## Weltkollision ändert sich nach dem Bake nicht) und das Kiosk-Gehäuse als voller Quader. Ein SCHUSS, der dort im Schacht einer
## laufenden Bahn auftrifft (walker.script_shaft_has), fliegt hindurch – höchstens STAIR_SKIPS Mal je Strahl. Außerhalb des Schachts
## hält die Erde ihn weiter auf: Aus der Treppe heraus trifft nur, wer durch die Öffnung schießt. Zielstrahl und Blicke
## (ignore_walkers) bleiben unberührt – den Zielstrahl führt _aim_trace über den Schnitt (UndergroundView.is_cut).
const STAIR_SKIPS := 4
const STAIR_STEP := 0.02          # so weit (m) hinter der durchflogenen Fläche geht der Strahl weiter

const PANIC_RADIUS := 16.0        # so weit hören Passanten Schüsse und fliehen
const DISGUISE_BROKEN_COLOR := Color(1.0, 0.55, 0.25)   # Banner „AGENT n – DISGUISE BROKEN“
## So oft wird das Ziel unter der Maus nachgeführt, wenn nur gezielt und nicht geschossen wird.
## 20-mal je Sekunde: Die Drehung sieht flüssig aus, kostet aber nur ein Fünftel der Raycasts.
const AIM_IDLE_TICK := 0.05
## So viele Hindernisse zwischen Kamera und Haus (Laternen, Werbesäulen, Häuser, die gerade als Sichtblocker Gitter sind) überspringt
## der Mausstrahl, bis er ein Haus unter der Maus findet (_hover_pick).
const HOVER_PEEL := 5
## Neigung des Anschlags: Der Oberarm wird um diesen Anteil des Zielwinkels gedreht. Voll mitzugehen sieht
## übertrieben aus, weil sich Ellbogen und Handgelenk im echten Anschlag mitbewegen – der Lauf zeigt dann
## schon bei halbem Schulterwinkel richtig. Der genaue Wert ist gemessen, nicht geschätzt (siehe Tests).
const AIM_PITCH_SCALE := 1.0
const AIM_PITCH_MAX := 1.2      # etwa 69 Grad – darüber verrenkt sich die Schulter
## So viele Flächen des eigenen Hauses darf der Zielstrahl höchstens durchdringen (Außenwand, Trennwände,
## gegenüberliegende Außenwand – mehr als vier hintereinander gibt es in keinem Grundriss), plus den einen
## Schritt, mit dem er von oben auf die gezeigte Etage springt (siehe _aim_trace).
const AIM_WALL_SKIPS := 6
## So viele BODENKÖRPER im Untergrund-Schnitt darf er zusätzlich durchstechen (Ground-Box, Gelände, Gehweg- und
## Fahrbahnplatte liegen dort übereinander). Jeder wird danach ausgeschlossen, zählt also nur einmal.
const AIM_CUT_SKIPS := 4
## Ab dieser Steilheit der Trefferfläche gilt sie als Boden oder Decke und hält den Zielstrahl an.
## 0,5 entspricht 30 Grad: alles Flachere ist Boden, alles Steilere Wand.
const AIM_FLOOR_NORMAL := 0.5
## FREIER ZIELPUNKT = GENAU DORT, WO DER MAUSZEIGER AUFSETZT. Der Abstand hebt ihn nur so weit von der
## Trefferfläche ab, dass er nicht IN der Geometrie liegt.
## Vorher wurde er über waagerechten Flächen auf Brusthöhe angehoben (1,1 m, „damit ein freier Schuss nicht
## nach vier Metern im Boden landet“). Auf der STRASSE machte genau das das Zielen starr: Der Zielpunkt lag
## damit immer fast auf Mündungshöhe (1,29 m), die Neigung des Anschlags (_aim_pitch) blieb über die ganze
## Straße hinweg unter 6 Grad – die Agenten standen wie Geschütztürme da und drehten sich nur. Dazu log das
## Laservisier (sein Fleck lag meterweit neben dem Zeiger), und alles Flache – Fässer, Kisten, Motorhauben,
## Liegende – überschoss man grundsätzlich um 1,1 m. Wer jetzt vor die eigenen Füße zeigt, schießt auch dorthin.
const AIM_SURFACE_LIFT := 0.05
## So weit über dem Fußboden der gezeigten Etage zählt eine waagerechte Fläche noch als dieser Fußboden
## (Bodenplatte, Podest, Treppenabsatz). Alles darüber ist Decke oder Dach und lässt den Zielstrahl durch.
const AIM_FLOOR_BAND := 1.0
const CURSOR_PICK_RADIUS := 1.2   # so nah muss der Mauszeiger an einer Figur sein, um sie anzuvisieren
## ZIELFERNROHR (2026-11-25), Vertrag §6/§8.2: Im Fernrohr greift das Fadenkreuz eine Figur nur, wenn der Strahl ihre KÖRPERACHSE
## (BODY_LOW bis Scheitel) auf so viele Meter passiert – nicht der 1,2-m-Magnet um die Brust (aus der Vogelperspektive nötig, auf
## Augenhöhe falsch) – und nur vor dem ersten festen Treffer (+ SCOPE_SIGHT_SLACK): Wer hinter der Wand steht, wird nicht gegriffen.
const SCOPE_PICK_RADIUS := 0.32
const SCOPE_SIGHT_SLACK := 0.6
## So weit darf eine Figur senkrecht vom Zielpunkt abweichen, um noch als „dort“ zu gelten (Config.FLOOR_HEIGHT
## sind 3 m) – sonst greift der Persuadertron durch die Decke in die Etage darüber
const PICK_HEIGHT := 2.0
## Trefferkörper einer stehenden Figur: senkrechte Strecke vom Knie bis über den Kopf statt eines einzelnen
## Punkts auf Brusthöhe. Nur so trifft ein Schuss von unten, der eben über eine 1,1-m-Brüstung streicht, den
## der dahinter steht – und ein Schuss von oben den, der sich an die Wand drückt.
const BODY_LOW := 0.45            # Unterkante der Strecke über dem Boden
const BODY_HIGH := 1.55           # Oberkante (Kopf); mit BODY_RADIUS reicht der Körper bis gut 2 m
const BODY_RADIUS := 0.5
## Trefferzonen einer Präzisionswaffe, als Anteil der Körperhöhe gemessen (eine 1,8-m-Figur):
##   ab 0,80 (1,44 m) Kopf  -> sofort tot
##   ab 0,52 (0,94 m) Brust -> halber Schaden
##   darunter Unterkörper   -> ein Viertel
## HEAD_HEIGHT ist die Kopfmitte (zwischen Kinn und Scheitel) und dient als Zielhöhe, HEAD_RADIUS als
## Trefferradius für den Strahl – klein genug, dass ein Kopftreffer eine Leistung ist, groß genug, dass er
## bei der Streuung des Gewehrs (0,2 Grad) auf 40 m machbar bleibt.
const HEAD_HEIGHT := 0.86
const HEAD_RADIUS := 0.22
const ZONE_HEAD := 0.80
const ZONE_CHEST := 0.52
const ZONE_TOP := 0.94            # Oberende der Zielachse als Anteil der Körpergröße (Scheitel)
const ZONE_CHEST_FACTOR := 0.5
const ZONE_LOW_FACTOR := 0.25
const DOWN_CENTER := 0.4          # Liegende: flacher Körper knapp über dem Boden
const DOWN_RADIUS := 0.6
const STASIS_SLOW := 0.12
const AGENT_BLAST_FACTOR := 0.5   # Agenten nehmen von eigenen Explosionen halben Schaden
const CAR_BULLET_FACTOR := 0.5    # Autos sind gepanzert
const HOLD_TIME := 0.3            # ab so langem Drücken schießen alle Agenten
const BLOOD_INTERVAL_MS := 150    # Blutspritzer höchstens so oft je Figur (Dauerstrahlen, Minigun)
## Schaden an BAUWERKEN aus den Dauerwaffen: eigener Takt (siehe Gun.burn_timer). 0,5 s heißt zwei
## Meldungen je Sekunde statt 6,7 (Flamme) bzw. 60 (Lanze); der Schaden wird mit dem Takt verrechnet,
## die Wirkung je Sekunde bleibt also dieselbe.
const FLAME_STRUCT_TICK := 0.5
## SACHBESCHÄDIGUNG ZUORDNEN: props.prop_destroyed und destruction.structure_destroyed melden nur Ort
## und Sorte - wer geschossen hat, steht dort nicht. Deshalb merkt sich combat je Schützen den letzten
## Treffer auf ein Objekt oder eine Struktur; notoriety.gd fragt ihn über culprit_for() ab.
## 1,5 s und 6 m: So lange dauert es höchstens vom letzten Treffer bis zum Zerfall (auch bei einer
## Minigun mit 0,06 s Takt), und weiter als 6 m liegt kein Trümmerort von seinem Treffer weg. Ein
## Objekt, das erst Minuten später ausbrennt, ist damit absichtlich niemandes Schuld mehr.
const PROPERTY_BLAME_MS := 1500
const PROPERTY_BLAME_RANGE := 6.0
const PROPERTY_BLAME_KEEP := 6    # so viele Schützen gleichzeitig (vier Agenten und ihr Gefolge)
## Rasierdraht: So viele Strahlen setzt _cut_props_along höchstens entlang der Strecke an. Sechs
## Objekte auf 12 m Draht sind mehr, als auf einem Gehweg nebeneinander stehen.
const WIRE_CUT_STEPS := 6
## GELEGTE LADUNGEN (High Explosive, Ion Mine): Zeitzünder (stats "fuse", 10 s). Der Warnton bleibt
## derselbe, nur sein Abstand schrumpft gegen Ende: ein Achtel der Restzeit, höchstens 1 s, mindestens
## BEEP_MIN (10 s -> 1 s ... 5 s -> 0,6 s, 3 s -> 0,36 s, ab 1,4 s Dauerwarnung). Der Ton ist 0,47 s lang;
## kürzer als BEEP_MIN überlappte er sich mit sich selbst und belegte den halben Stimmen-Pool.
## Wer auf die Ladung schießt (_trace, Kugel um CHARGE_HIT_HEIGHT), zündet sie sofort; ein Flammenstrahl
## oder eine Explosion in der Nähe nach kurzer Verzögerung – so geht eine Kette sichtbar nacheinander hoch.
const BEEP_FACTOR := 0.12
const BEEP_MAX := 1.0
const BEEP_MIN := 0.18
const BEEP_VOLUME_DB := -8.0
const BEEP_GAP_MS := 100          # viele Ladungen: höchstens ein Warnton je so viele ms (Stimmen-Pool, 20)
const BLINK_TIME := 0.12          # so lange leuchtet die Zünderlampe je Warnton nach
const BLINK_ENERGY := 3.0
const BLINK_RANGE := 3.5
const LED_IDLE := 0.8             # Leuchtkraft der Zünderlampe zwischen zwei Tönen
const LED_PEAK := 6.0
const CHARGE_HIT_RADIUS := 0.45   # Trefferkugel einer gelegten Ladung (das Modell ist nur ~20 cm breit)
const CHARGE_HIT_HEIGHT := 0.12
## BOMBEN AUS WEAPON_DROPS (weapon_drops.BOMBS, Nutzer 2026-10-19): Wer stirbt, verliert seine Bomben scharf (_on_bomb_spilled) – sie
## fliegen als Physikkörper aus der Hand, die Ladung folgt dem Körper ("body"), Zünderlampe und Licht schweben darüber (top_level,
## der Körper kippt beliebig). Eine liegende, ungezündete Bombe zündet jeder Treffer (_trace: dieselbe Trefferkugel wie oben, um die
## Mitte des liegenden Körpers), eine Explosion und ein Flammenstrahl wie bei gelegten Ladungen.
const DROP_BOMB_HIT_HEIGHT := 0.05   # Trefferkugel über der Körpermitte (die liegt schon LIE_HEIGHT über dem Boden)
const DROP_BOMB_LED_HEIGHT := 0.11   # Zünderlampe über der Körpermitte – knapp über dem Modell, wie es auch liegt
const DROP_BOMB_FIRST_BEEP := 0.35   # erster Warnton: kurz nachdem sie aus der Hand gefallen ist
const BOMB_PICK_RADIUS := 0.7        # so nah muss der Mausstrahl an einer Bombe sein, damit der Schuss auf sie zielt (_bomb_under)
const CHAIN_DELAY_MIN := 0.12     # Kettenreaktion: so spät geht eine Ladung nach einer Explosion hoch
const CHAIN_DELAY_MAX := 0.35
const FLAME_CHARGE_DELAY := 0.3   # Ladung im Flammenstrahl
const LAY_REACH := 0.5            # wie weapon_drops.REACH_DOWN: so lange nach Beginn der Hocke ist die Hand unten
const LAY_AHEAD := 0.6            # so weit vor den Füßen setzt die Hand die Ladung ab
## ABLEGEN AM MAUSPUNKT (nur Agenten, _order_lay): Der Agent läuft hin und bückt sich, sobald er so nah ist.
## Kommt er nicht näher (Navigation zu Ende, wie weapon_drops.REACH_STUCK), legt er sie so nah wie möglich ab.
const LAY_ARRIVE := 0.9
const LAY_ARRIVE_STUCK := 4.5
const LAY_TIMEOUT := 20.0         # kommt er so lange nicht hin, wird der Auftrag verworfen (nichts verbraucht)
const LAY_REPATH := 0.6           # Laufziel nachsetzen, wie weapon_drops._run_errand
const BULLET_PUSH := 0.8           # zusätzlicher Rückstoß je Kugel in m/s (siehe _bullet_push) ...
const BULLET_PUSH_PER_DAMAGE := 0.02  # ... plus je Schadenspunkt
const BULLET_PUSH_MAX := 2.0
const CHARGE_KILL_RADIUS := 2.5  # so nah an einer Sprengladung (High Explosive) stirbt jeder, auch ein Agent
const CRATER_SCALE := 0.32        # Kraterradius je Meter Sprengradius (siehe _crater_at)
const CRATER_MIN := 0.8
## BETÄUBUNGSGAS (Wunsch 2026-09-25: "soll länger qualmen, und jeder, der damit in Berührung kommt, wird
## betäubt – auch wenn er später da reinläuft"). Vorher betäubte die Granate nur, wer beim Aufschlag im Radius
## stand, und die Wolke verzog sich nach 9 s. Jetzt steht sie stats "cloud" Sekunden, und alle GAS_TICK Sekunden
## wird jeder darin betäubt (walker.stun frischt auf): Wer drin bleibt, bleibt betäubt und wacht erst
## stats "duration" (4 s) nach dem Verfliegen auf. "Jeder" heißt auch die eigenen Agenten (GAS_HITS_AGENTS) –
## vorher waren sie gegen das eigene Gas immun.
## PSYCHO-SCHÜTZEN (combat.psycho_fire, für Agenten UND NPCs): Nur Waffen, die geradeaus wirken, werden
## "wild" abgefeuert (wie followers.FIGHT_KINDS – hier dupliziert, combat lädt followers nicht). Granaten
## (Psychogas-Kettenreaktion, Atomgranate), Ladungen, Minen, Draht, Türme, Satelliten, Tarnung, Medikit und
## Persuadertron gelten als unbewaffnet: Der Träger rennt nur.
const PSYCHO_FIRE_KINDS := ["bullet", "laser", "lance", "mace", "flame", "rocket", "graviton"]
const PSYCHO_REACH := 18.0            # so weit sucht ein Psycho ein Opfer
const PSYCHO_WILD := 0.3              # Anteil der Salven, die ins Blaue gehen
const PSYCHO_RETARGET := Vector2(0.6, 1.4)
const PSYCHO_BURST := Vector2(0.4, 1.1)
const PSYCHO_PAUSE := Vector2(0.3, 0.9)
const PSYCHO_DRAW := 0.35             # erst ziehen, dann schießen
const PSYCHO_TURN_OK := 0.9           # cos 25°: so weit muss er zum Ziel gedreht sein
const PSYCHO_AGENT_DAMAGE := 0.5      # Agenten ballern mit halbem Schaden und ...
const PSYCHO_AGENT_SPREAD := 5.0      # ... mehr Streuung – sonst ist der Trupp in zwei Sekunden tot
const GAS_TICK := 0.2
const GAS_HEIGHT := 2.5          # so weit über bzw. unter der Wolke wirkt sie nicht mehr (Etagen)
const GAS_HITS_AGENTS := true
const GAS_FOLLOW := 0.5           # so schnell (1/s) rückt die Zone zur weggestoßenen Dose nach
## Die Dose der Rauchgranate als Physikkörper (wie liegende Waffen, weapon_drops): Masse, Treffer-Radius für
## Kugeln, Stoß je Kugel
const CAN_MASS := 0.6
const CAN_HIT_RADIUS := 0.3
const CAN_BULLET_PUSH := Vector2(3.0, 5.0)
## ROLLEN (Wunsch 2026-09-25: "soll etwas weiter rollen, vielleicht Reibung runter"): Zylinderform statt Quader
## (der rutschte und kippte nur), wenig Reibung und Drehbremse, und die Dose nimmt den Schwung des Wurfs mit –
## sie landet quer zur Flugrichtung und rollt mit CAN_ROLL_SPEED weiter, rund 5,5 m, bis sie ausläuft.
const CAN_RADIUS := 0.065
const CAN_LENGTH := 0.26
const CAN_ROLL_SPEED := 3.5
const CAN_FRICTION := 0.5
const CAN_BOUNCE := 0.2
const ION_ARC_MAX := 8            # so viele Figuren bekommen beim Ionenimpuls einen eigenen Bogen
const EMP_CARS_MAX := 12          # so viele lahmgelegte Autos knistern gleichzeitig nach
const CLEAR_LINE_WIDTH := 0.9    # so nah an der Schusslinie steht ein Kamerad „im Weg“
const SIDESTEP_OFFSETS := [1.3, 2.1, 3.0, 4.0]  # mögliche Ausweichschritte quer zur Schussrichtung
const SIDESTEP_TIMEOUT := 2.0
const PENDING_SHOT_TIME := 3.0    # so lange wartet ein Einzelschuss, bis der Schütze freie Bahn hat
## Waffen, die nicht geradlinig schießen, brauchen keine freie Schusslinie
const INDIRECT_KINDS := ["grenade", "explosive", "mine", "wire", "turret", "heal", "disguise", "satellite", "persuade",
	"dissolve", "remote"]
## Aus dem Fahrzeug heraus gesperrt: Alles, was am Boden abgelegt wird, läge sonst unter dem eigenen Wagen
## (Ladung, Mine, Stolperdraht, Geschützturm) oder käme aus dem Orbit auf den eigenen Wagen herunter.
## "remote" (Remote Explosive): nur das ANHEFTEN – das Zünden aus dem Wagen geht vorher über press (remote_bombs.request_detonate).
const NO_VEHICLE_KINDS := ["explosive", "mine", "wire", "turret", "satellite", "remote"]
## Waffen, mit denen ein Rechtsklick nicht angreift (selection_has_gun) – wie target_info.NO_ATTACK_KINDS.
const NO_GUN_KINDS := ["heal", "disguise", "persuade", "dissolve"]

## Feuerzustand eines Agenten
## So lange pausiert ein Passant, wenn sein Magazin leer ist (siehe _spend_ammo).
const NPC_RELOAD_TIME := 2.6


class Gun:
	var agent
	var cooldown := 0.0
	var firing := false          # war im letzten Frame am Feuern (für Start-/Stopp-Sounds)
	var fired_this_press := false
	var flame: GPUParticles3D
	var lance: Node3D            # Plasmalanze: Wurzel ihres Strahl-Aufbaus, solange sie feuert (plasma_lances.gd)
	var loop_timer := 0.0        # Wiederholung von Dauer-Sounds (Flamer, Plasmalanze)
	## Eigener, LANGSAMER Takt fuer Schaden an Gebaeuden und Strukturen (Flammenwerfer, Plasmalanze).
	## Beide richten ihren Schaden vor dem Cooldown-Tor an, die Lanze sogar je Frame - und jeder Treffer
	## auf ein Bauwerk startet in destruction eine Schadensanzeige samt Tween (dort gemessen: 81 -> 560
	## gleichzeitige Tweens, Bildzeit 26 -> 50 ms). Ohne diesen zweiten Takt liefe genau das 6,7-mal
	## (Flamme) bzw. 60-mal (Lanze) je Sekunde auf dasselbe Haus.
	var burn_timer := 0.0
	var alarm_timer := 0.0
	var weapon_id := ""         # bei Waffenwechsel wird die Nachladezeit zurückgesetzt
	var sidestep_time := 0.0    # > 0: tritt gerade zur Seite, um freie Schussbahn zu bekommen
	var stepping_aside := false
	var step_spot := Vector3.ZERO
	var retry_time := 0.0       # > 0: kein Ausweichplatz gefunden, kurz warten
	var shot_pending := 0.0     # > 0: Einzelschuss (kurzer Klick) steht noch aus
	## AUFLADEN (stats "charge", siehe _update_charge): Ladung 0..1, solange die Taste gehalten wird; nach dem Loslassen wartet
	## der Schuss mit fire_charge höchstens fire_wait Sekunden darauf, dass Abklingzeit und Schusslinie frei sind.
	var charge := 0.0
	var charging := false
	var armed := false           # kurzer Klick des Einzelschützen vorgemerkt, auch bevor er laden konnte (blockierte Schusslinie)
	var charged_played := false  # der Ton "voll geladen" lief schon
	var fire_wait := 0.0
	var fire_charge := 0.0
	var orb: MeshInstance3D      # Leuchtkugel an der Mündung, wächst mit der Ladung
	var mag_left := -1          # Schuss im Magazin (-1 = noch nicht gefüllt, siehe _weapon_ready)
	var reload_ms := 0          # > 0: lädt nach, ab diesem Zeitpunkt ist das Magazin wieder voll
	var heat := 0.0             # 0..1 Hitze; bei 1 überhitzt (Config.WEAPON_HEAT_*)
	var overheated := false     # gesperrt, bis die Hitze unter WEAPON_HEAT_READY fällt
	## Psycho (psycho_fire): läuft gerade, Ziel (Figur oder null), Zielpunkt ins Blaue, Takte
	var psycho := false
	var psycho_target = null
	var psycho_point := Vector3.ZERO
	var psycho_offset := Vector3.ZERO
	var psycho_retarget := 0.0
	var psycho_burst := 0.0
	var psycho_pause := 0.0
	var psycho_draw := 0.0
	var psycho_drew := false     # die Waffe hat erst der Psycho gezogen: danach wieder weg (psycho_end)
	var net_ms := 0              # Multiplayer Stufe 3 (2026-11-18): letzte BEAM-/CHARGE-Meldung (Drossel 5 Hz, nur mit net_bus)

var _squad
var _crowd
var _traffic
var _navigation
var _sfx
var _materials
var _camera: Camera3D
var destruction  # Destruction (Gebäude, Wracks, Verkohlen); darf fehlen
var gore  # gore.gd (Ragdolls, abgetrennte Teile, Blutspur Verwundeter); darf fehlen
var holes  # black_holes.gd: die Schwarzen Löcher der Graviton Gun (Kind dieses Knotens, aus setup)
## impacts.gd: Einschläge der Kugeln (Funken, Staub, Glitzer, Tropfen, Löcher) aus festen Pools – Kind dieses Knotens, aus setup
var impacts: Impacts
## shove_collisions.gd: Aufprall weggestoßener Personen, Wagen, Drohnen und Flugwagen (Repulsor Rifle) – Kind dieses Knotens, aus setup
var shoves
## shockwave.gd: wandernde Druckwelle der Atombombe, die Personen, Wagen, Drohnen und Müll nach außen schleudert – Kind dieses Knotens
var shockwave
## domes.gd: Schutzkuppeln des Displacertron (reflektieren alles von außen) – Kind dieses Knotens
var domes
## sentries.gd: aufgestellte Wachtürme des Cerberus IFF (Aufbau, Freund-Feind-Zielwahl, Feuer, Treffer, Abbau) – Kind dieses Knotens
var sentries
## agent_stance.gd: AGGRESSIONS-REGLER (Nutzer 2026-11-10) – Selbstfeuer und eigene Wege je Agent nach agent.stance – Kind dieses Knotens
var stance
## Opfer eines SELBSTSCHUSSES (agent_stance._fire, nur während _update_firing gesetzt): _report_attack meldet dann dieses Ziel statt der
## Figur unter dem Zeiger (attack_started -> notoriety; links ist das Notwehr, rechts ein Angriff wie mit der Maus)
var auto_victim = null
## razor_wires.gd: Razor Wire zum Hinterherziehen (Rechtsklick: der Agent geht zum Zeiger und rollt den Draht ab) – Kind dieses Knotens
var razor
## time_bubbles.gd: Zeitblasen des Chromotap (Zeitlupe für alle Figuren und Wagen darin, Linse im Umriss-Post-Process) – Kind dieses Knotens
var bubbles
## plasma_lances.gd: die Strahlen der Plasmalanze (Schlauch, Mündungskugel, Blitze, Aura, Glutfleck; je Waffe ein Aufbau) – Kind dieses Knotens
var lances
## remote_bombs.gd: REMOTE EXPLOSIVE (Nutzer 2026-10-19) – anheften, Fernzünder, Einsammeln (Spieler und NPC), Autobombe. Die haftenden
## Bomben stehen als Einträge mit "remote" in _charges (Trefferkugel, Kette, Flamme wie jede Ladung) – Kind dieses Knotens
var remote_bombs
var drones  # police_drones.gd (optional): Drohnen können getroffen und abgeschossen werden
## spiders.gd (optional, main.gd): die MILITÄRSPINNEN. Analytischer Trefferkörper wie die Drohnen (kein Physikkörper –
## er stünde sonst den eigenen Strahlen der Spinne im Weg): Rumpf-Ellipsoid und 16 Beinkapseln über spiders.trace,
## Flächenschaden über spiders.nearest_point (der Rumpf ist 6 m lang, sein Mittelpunkt sagt über einen Treffer am Rand
## nichts). Den Panzer rechnet spiders.damage aus Trefferpunkt und Schussrichtung – von oben (Rücken) ist er schwach.
var spiders
var banner  # notoriety_banner.gd (optional): kurze Hinweise, z. B. gesperrte Waffe im Fahrzeug
## EIN REGELWERK (E-R) (2026-11-23): CombatRules (scripts/combat/combat_rules.gd, Kind von main) – setzt das Feld selbst in setup,
## in JEDEM Spiel auf dem Rechner, der die Regeln rechnet (Einzelspieler, Host; vorher VersusCombat nur im Versus). null = dieser
## Rechner rechnet keine Regeln (Mitspieler): jeder Regel-Haken unten ist dann genau dieser eine Feld-Test, der alte Weg läuft
## wörtlich. Paarregeln wirken nur zwischen Agenten verschiedener Seiten – ohne zweite Seite gibt CombatRules den alten Wert zurück
## (aimed_dir GENAU _aimed_dir, keine neue Zufallszahl). Werte aus game_rules.gd (GameRules), Zugang des Modus aus modes.gd.
var combat_rules = null
var _screen_scale := 1.0

## ZIELEN UND ABZUG JE SPIELER (Multiplayer Stufe 0, 2026-11-17). Was hier bis dahin als Felder des EINEN Spielers stand (_trigger,
## _press_time, _single_shooter, _next_shooter, _held, _held_time, _hold_done, _hold_attack, _hold_dissolve, _hold_pillar und das Ziel
## unter der Maus _aim_walker/_car/_drone/_spider/_point/_normal/_bomb/_from/_dir), liegt jetzt je Spieler in einem PlayerAim
## (scripts/net/player_aim.gd, Wohnort squad.aim) – in WELTKOORDINATEN und mit der Gruppe der Agenten am Abzug (aim.group) statt
## agent.selected. Die Bedeutung jedes Felds ist geblieben:
##   trigger – Abzug gedrückt (press setzt, release und ein verbrauchter Druck löschen ihn); press_time – wie lange die rechte Taste
##     schon gehalten wird; single_shooter – Agent, der beim aktuellen kurzen Klick schießt; next_shooter – Reihum-Zeiger über die Agenten
##   HALTEN = ALLE (Nutzer 2026-10-19: „Sobald ich die rechte Maustaste gedrückt halte, sollen alle Agents schießen“): held/held_time
##     sind die Taste selbst, unabhängig von trigger – den löscht press, sobald ein Druck verbraucht ist (Waffen ziehen, MD-9-Auftrag).
##     Bleibt sie HOLD_TIME unten, greift die ganze Gruppe an (_hold_all). hold_done: _hold_all lief für diesen Druck schon;
##     hold_attack: dieser Druck ist ein Angriff (kein Bekehren, Klonen, Hacken, reiner Leichenwurf); hold_dissolve: Person, auf die
##     dieser Druck einen MD-9-Auftrag gegeben hat (_request_dissolve); hold_pillar: Pfeiler dieses Drucks (pillar_info)
##   walker/car/drone/spider – das Ziel unter dem Zeiger (höchstens eines; drone: angevisierte Polizeidrohne, fliegt hoch, der
##     Bodenpunkt liegt woanders; spider: Militärspinne, ihr Rumpf hängt 12 m und mehr über der Straße); bomb – Bombe unter dem Zeiger
##     (_bomb_under): Dorthin geht der Schuss, nicht an point; point/normal – Treffer des Mausstrahls und Flächennormale (der freie
##     Zielpunkt wird nur um AIM_SURFACE_LIFT von ihr abgehoben, damit er knapp VOR der Fläche liegt statt in ihr); ray_from/ray_dir –
##     Kamerastrahl des letzten Zielens: Präzisionswaffen schneiden ihn gegen die Körperachse der Figur, um die gezeigte HÖHE zu bekommen
##   screen/dirty/idle – nur der lokale Füller: Mausposition, „Ziel erst im nächsten Bild neu bestimmen (nicht je Ereignis)“, Takt für
##     das Nachführen des Ziels ohne gedrückten Abzug
## WER SCHREIBT: Der lokale FÜLLER (set_trigger, set_aim, Anfang von _process) füllt local_aim aus Maus, Kamera und agent.selected und
## führt Druck/Loslassen als Befehl aus (Commands FIRE_PRESS/FIRE_RELEASE, SOFORT an der Eingabestelle). Die AUSFÜHRER (press,
## release, _process je Trupp) lesen nur den PlayerAim. _pa ist der gerade bearbeitete Spieler; außerhalb von press und _process
## steht er auf local_aim.
var local_aim: PlayerAim = PlayerAim.new()   # Spieler 1 – setup übernimmt main.squad.aim (= Squads.aim_of(1))
## ZIELFERNROHR (2026-11-25), Vertrag §6/§8.2: Agent, durch dessen Fernrohr der LOKALE Spieler gerade schaut (sniper_scope setzt ihn im
## Schwarz der Iris, löscht ihn beim Austritt), sonst null. Nur Eingabe-Abbildung: Gruppe am Abzug = er allein (_fill_local_group,
## local_aim.scope), enger Griff an der Körperachse (_resolve_aim), kein Haus unter der Maus, kein Pfeiler/Radar beim Druck, eigene
## 3D-Schusseffekte aus (_show_bullet). Schaden, Streuung, Reichweite, Durchschlag bleiben (EIN Regelwerk).
var scope_agent = null
var _scope_marked := 0                        # ZIELFERNROHR: Agenten mit Meta sw2_scope im letzten Durchgang (0 = keiner, nichts prüfen)
var _pa: PlayerAim = local_aim
var _pa_squad = null                          # Trupp von _pa (_pa_agents)
var _solo: Array = []                         # [_squad]: die Trupp-Liste, solange es kein Trupp-Register gibt (Testszenen)
var _no_agents: Array = []                    # leer, NUR LESEN
## building_interiors.gd (von main.gd nachgereicht, darf fehlen): Wer in einem aufgeschnittenen Gebäude
## steht, zielt durch dessen Wände hindurch – sonst zielt er auf unsichtbares Mauerwerk.
var interiors
var _guns := {}  # Agent -> Gun
var _med_until := {}  # Agent -> {Geräte-ID: Time.get_ticks_msec(), ab dem die nächste Ladung geht} (use_medikit)
## BEKEHREN (Persuadertron). Beides setzt main.gd nach dem Aufbau, beides darf fehlen (Tests):
##   followers       – followers.gd: die Gefolgschaft des Trupps (Deckel, Liste, Kampf der Gefolgsleute)
##   persuade_orders – persuade_orders.gd: Ein Rechtsklick auf eine Person schickt einen Agenten HIN,
##                     bekehrt wird erst im Nahkontakt (persuade_now). Siehe press.
##   npc_combat      – npc_combat.gd: Greift die Person unter dem Zeiger den Trupp an? (persuade_yields)
var followers = null
var persuade_orders = null
var npc_combat = null
## weapon_drops.gd (main.gd): Wer vom Repulsor Rifle getroffen wird, verliert die gezogene Waffe (_shove_walker). Darf fehlen.
## Dazu die BOMBEN (weapon_drops.BOMBS): beim Tod herausgefallene schaltet _on_bomb_spilled scharf, liegende stehen in _trace.
var weapon_drops = null:
	set(value):
		weapon_drops = value
		if value != null and value.has_signal("bomb_spilled") and not value.bomb_spilled.is_connected(_on_bomb_spilled):
			value.bomb_spilled.connect(_on_bomb_spilled)
		if value != null and "combat" in value:
			value.combat = self   # spill fragt return_magazine: Die Ladung im Magazin fällt mit heraus
## RÖNTGENBLICK (Wunsch 2026-10-04: „jedes Gebäude in meiner Range als Wire, sobald ich mit der Maus darüber fahre – ich will mit der Sniper
## Leute aus anderen Etagen rausschießen können“, dann „mit jeder Waffe soll das gehen, nicht nur mit Sniper“). Hält ein gewählter Agent
## IRGENDEINE Waffe gezogen (Nahkontaktgeräte ausgenommen) und liegt das Haus unter der Maus in ihrer Reichweite, meldet _update_hover es an
## building_interiors.set_hover: Gitter und Bewohner der Etagen unter dem Zeiger (floor_life.peek). NUR zum Sehen – der Schuss bleibt physisch: Durch die Fenster geht er, Wände und Möbel schützen die Leute
## (Wunsch 2026-10-04: „die leute haben ja keine deckung, möbel und wände sollen sie schützen ausser fenster“). hover_rids/hover_box dienen
## allein der Anzeige: Wer im Gitter steht, bleibt wählbar und zeigt seine Tafel (target_info).
var _hover_entry = null
var _see_rids: Array[RID] = []     # Kollisionskörper des Hauses unter der Maus (Kopie von interiors.hover_rids)
## target_info.gd (main.gd, darf fehlen): Liegt die Maus auf dem HUD, zeigt sie auf kein Haus.
var hud_target_info = null
## main.gd (set_input_locked): Zwischensequenz und Missionsende sperren die Eingabe – dann zeigt die Maus auf kein Haus.
var input_locked := false
## CLONE SHIELD: clone_orders.gd – derselbe Laufauftrag wie beim Persuadertron, am Ziel ein Scan und dann clone_now.
var clone_orders = null
## MOLECULAR DISSOLVER: dissolve_orders.gd – hinlaufen, zustoßen, dann dissolve_now.
var dissolve_orders = null
## HQ-RADAR: hack_orders.gd (main.gd reicht es nach, darf fehlen) – Rechtsklick auf das Radar einer Zentrale: Lift
## aufs Dach, 8 s hacken, Zeugenregel (siehe _request_hack).
var hack_orders = null
## LEICHEN WEGSCHAFFEN: corpse_haul.gd (main.gd reicht es nach, darf fehlen). Zieht ein ausgewählter Agent eine Leiche, wirft der
## Rechtsklick sie zum Zeiger (_request_throw, VOR allen anderen Rechtsklick-Aufträgen), und das Waffenziehen lässt ihn aus (_draw_weapons).
var corpse_haul = null
## Gefolgsleute zählen bei der Zielwahl so viel weiter vom Mausstrahl weg (siehe _resolve_aim)
const FOLLOWER_PICK_BIAS := 1.6
## So weit fliehen Passanten, die einen Menschen zu Staub zerfallen SEHEN (kein Schuss, kein _alarm bis 16 m). Seit
## 2026-10-11 nur, wer es im Sichtkegel hat und freie Sicht hat (_panic_seen) – ein ungesehener Stich in den Rücken
## bleibt still. Höchstens DISSOLVE_PANIC_RAYS Sichtstrahlen je Stich (die Kegelprüfung davor kostet keinen).
const DISSOLVE_ALARM := 9.0
const DISSOLVE_PANIC_RAYS := 10
## Streifenwagen als Zeugen des tödlichen Stichs (_patrol_sees): Augenhöhe über dem Wagenursprung (wie
## npc_combat.CAR_EMITTER_HEIGHT, von dort sucht der Wagen auch seine Ziele) und Sichtstrahlen je Stich
const STAB_PATROL_EYE := 1.0
const STAB_PATROL_RAYS := 4
const UNSEEN_STAB_RAYS := 24      # _unseen_stab: Sichtstrahlen je Frage (Täter, Opfer) – einmal je tödlichem Stich
const STAB_DRONE_REACH := 20.0    # _drone_sees_stab: so weit sieht eine Drohne den Stich (sie fliegt einige Meter hoch)
## MD-9 VON VORN (Nutzerwunsch 2026-10-11: „wenn eine person von vorn damit attackiert wird, ist der schaden stark
## reduziert“): Der Stich, der nicht tötet, ist nur ein kurzer cyanfarbener Funke an der Wunde – kein Zerfall. Werte unter
## der Glow-Schwelle (Config.GLOW_THRESHOLD 1,6): fx_sphere erreicht am Rand rund intensity × 1,3.
const STAB_SPARK_GLOW := 1.1
const STAB_SPARK_LIGHT := 1.0      # Lichtblitz an der Wunde (der tödliche Stich: dissolve_fx.STAB_LIGHT 2,0)
const STAB_SPARK_RANGE := 2.2
const STAB_SOUND_DB := -9.0        # derselbe Zisch-Laut wie beim Zerfall, leiser ...
const STAB_SOUND_PITCH := 1.5      # ... und höher, also kürzer (0,73 s -> ~0,5 s)
## attack_started aus _update_firing: je Agent höchstens so oft (Dauerfeuer meldet nicht jede Kugel)
const ATTACK_REPEAT_MS := 500
## Damit greift ein Schuss niemanden an, auch wenn eine Person unter dem Zeiger steht: Medikit, Schutzkuppel, Geschützturm
const NOT_ATTACK_KINDS := ["heal", "displace", "turret"]
## Agent -> {"target", "until"}: Nach dem Bekehren schaut der Agent noch so lange auf die Person, wie ihre
## Verwandlung dauert (ConversionFx.HOLD_TIME) – sonst risse ihn der Mauszeiger im selben Bild herum, und
## er stünde mit dem Rücken zu dem Menschen, der gerade von innen heraus aufleuchtet.
var _persuade_look := {}
var _attack_ms := {}   # Agent -> Time.get_ticks_msec() des letzten attack_started aus _update_firing (ATTACK_REPEAT_MS)

# MULTIPLAYER STUFE 3 (2026-11-18): Gefechte über Netz. Host im Mehrspieler: net_bus = EventHost (ReplicationHost setzt es),
# jeder Haken ist EINE Zeile `if net_bus != null:` in einer Ereignis-Funktion. Mitspieler: net_puppet = true – keine
# Schadenslogik (_explode/_blast/_damage_walker/_damage_car/_apply_hit kehren sofort zurück), Bild und Ton nur über net_*.
# Einzelspieler: beide bleiben null/false, der Projektil-Zähler zählt nie.
var net_bus = null
var net_puppet := false
var _net_proj_seq := 0                     # Projektil-ID (u16) für PROJ/STEER/END – zählt NUR mit net_bus
var _net_projectiles := {}                 # Mitspieler: Projektil-ID -> Bild der Rakete/Granate (net_proj_start, net_step)
var _net_beams := {}                       # Mitspieler: instance_id des Schützen -> Flamme/Lanze (net_show_beam)
var _net_charges := {}                     # Mitspieler: instance_id des Schützen -> Ladung (net_show_charge)
var _net_burns := {}                       # Mitspieler: instance_id der Figur -> Brand (net_show_burn)
var _net_notes := {}                       # Host: Spieler -> Zeit der letzten gedrosselten Meldung (NOT FROM A VEHICLE)
var _imp_normal := Vector3.ZERO            # _impact_kind: Normale des letzten Kugeleinschlags (für SHOT)
# Multiplayer Stufe 3b (2026-11-18): Mitspieler – gelegte Ladungen und gelegte Drähte als reine Bilder (Abschnitt am Dateiende)
var _net_placed: Array[Dictionary] = []    # Mitspieler: Bilder gelegter HE/Ion (net_charge_place … net_charge_gone)
var _net_lays := {}                        # Mitspieler: Draht-ID -> Knoten des gelegten Drahts (net_wire_lay … net_wire_end)

# Laufende Effekte mit Spiel-Logik
var _projectiles: Array[Dictionary] = []   # Raketen und Granaten
var _charges: Array[Dictionary] = []       # gelegte Sprengladungen und Ionenminen, Atomgranaten im Zünder
var _beep_ms := -100000                    # letzter Warnton einer Ladung (BEEP_GAP_MS)
var _laying: Array[Dictionary] = []        # Figuren, die sich gerade bücken, um eine Ladung abzulegen
var _lay_orders := {}                      # Agent -> Gang zum Mauspunkt, um dort eine Ladung abzulegen
var _emp_cars: Array[Dictionary] = []      # von der Ion Mine lahmgelegte Autos, die noch knistern
var _wires: Array[Dictionary] = []
var _fields: Array[Dictionary] = []        # Stasisfelder
var _gas: Array[Dictionary] = []           # stehende Betäubungsgaswolken (_update_gas)
## Der Psycho, der GERADE feuert (nur während psycho_fire -> _update_firing gesetzt): Für ihn gelten die
## Freund-Feind-Filter nicht (is_squad_side, _is_npc_shooter) – er trifft seine Kameraden. Nur für die Dauer des
## Schusses, nicht am Walker: Sonst drehte etwa ein Geschützturm, der mit dem Besitzer als Schützen feuert, auf
## die eigenen Leute, sobald der Besitzer Psycho wird.
static var _wild_shooter: Object = null
var _psycho_stats_cache := {}              # Waffe -> gedämpfte Kopie für Psycho-Agenten
var _smoke_cans: Array[RigidBody3D] = []   # Dosen der Rauchgranaten (Physikkörper, _push_cans/_blast_cans)
var _strikes: Array[Dictionary] = []       # geplante Satelliten-Einschläge
var _burning := {}                         # Figur -> {"time", "fx"}
var _dot_hit := false   # true, solange _update_burning Brandschaden austeilt: ein Brand-Tick bricht keine Tarnung
var _blast_depth := 0   # > 0, solange _blast Schaden austeilt: Explosionen schützt die Kuppel über den Sprengpunkt (domes.shielded), nicht über den Werfer
var _anon_depth := 0    # > 0, solange eine ANONYME Explosion läuft (begin_anonymous, siehe Signal anonymous_blast)
var _anon_owner = null  # ... und wessen Bombe sie war (nur Missionsstatistik; die Kette erbt es über mark_anonymous)
var _slowed := false
## Wer hat zuletzt WO ein Objekt oder eine Struktur beschossen (siehe PROPERTY_BLAME_MS)? Je Eintrag
## {"shooter", "pos", "ms"}, höchstens PROPERTY_BLAME_KEEP Stück - die Liste wächst also nicht mit
## der Zahl der Schützen in der Stadt.
var _property_hits: Array[Dictionary] = []
## Hat destruction sein Strukturregister schon? EINMAL geprüft und gemerkt, nicht je Schuss: _trace
## fragt bei jedem Treffer auf Mauerwerk danach, und das ist der heißeste Pfad der Datei. Fehlt das
## Register (ältere Fassung von destruction.gd), bleibt alles beim Alten - Einschussloch statt
## Strukturschaden, statt eines Laufzeitfehlers je Kugel.
var _structs_ready := false


func _init() -> void:
	name = "Combat"


## Geteilte Effekt-Ressourcen (statisch) vor dem Beenden freigeben, sonst stürzt Godot beim Herunterfahren ab.
func _exit_tree() -> void:
	Fx.release()
	Marks.release()
	Gore.release()
	MeshFactory.release()
	load("res://scripts/util/mesh_lod.gd").release()   # LOD-Kopien der Grundformen
	VehicleBuilder.release()
	load("res://scripts/world/swars_objects.gd").release()
	load("res://scripts/world/surface_paint.gd").reset()   # gemalte Flächen und Grasbüschel (grass_sprites.gd)   # Original-Objekte der Mission (city_edits.build_object)
	# Geteilte Meshes und Materialien der Militärspinne (spiders.gd -> spider_model.gd). load statt preload: spiders.gd
	# lädt combat.gd selbst (CombatScript.Gun) – eine gegenseitige preload-Bindung bleibt so aus dem Spiel.
	load("res://scripts/characters/spiders.gd").release()


func setup(squad, crowd, traffic, navigation, sound_effects, materials, camera: Camera3D, screen_scale: float) -> void:
	_squad = squad
	# Multiplayer Stufe 0 (2026-11-17): Zielzustand des lokalen Spielers = der seines Trupps (squad.aim), Abzug als Befehle
	var own_aim = squad.get("aim") if squad != null else null
	if own_aim != null:
		local_aim = own_aim
	_pa = local_aim
	_pa_squad = squad
	_solo = [squad]
	Commands.register(Command.FIRE_PRESS, _cmd_fire_press)
	Commands.register(Command.FIRE_RELEASE, _cmd_fire_release)
	Commands.register(Command.AIM, _cmd_aim)
	Commands.register(Command.CANCEL_TRIGGER, _cmd_cancel_trigger)
	_crowd = crowd
	_traffic = traffic
	_navigation = navigation
	_sfx = sound_effects
	_materials = materials
	_camera = camera
	_screen_scale = screen_scale
	holes = BlackHoles.new()
	add_child(holes)
	holes.setup(self)
	impacts = Impacts.new()
	add_child(impacts)
	shoves = ShoveCollisions.new()
	add_child(shoves)
	shoves.setup(self)
	shockwave = Shockwave.new()
	add_child(shockwave)
	shockwave.setup(self)
	domes = Domes.new()
	add_child(domes)
	domes.setup(self)
	sentries = Sentries.new()
	add_child(sentries)
	sentries.setup(self)
	stance = AgentStance.new()
	add_child(stance)
	stance.setup(self)
	razor = RazorWires.new()
	add_child(razor)
	razor.setup(self)
	bubbles = TimeBubbles.new()
	add_child(bubbles)
	bubbles.setup(self)
	lances = PlasmaLances.new()
	add_child(lances)
	lances.setup(self)
	remote_bombs = RemoteBombs.new()
	add_child(remote_bombs)
	remote_bombs.setup(self)
	traffic.car_destroyed.connect(_on_car_destroyed)
	# Tote Passanten (auch von Autos erfasst) bekommen eine Blutlache
	for person in crowd.pedestrians:
		person.died.connect(_on_walker_died.bind(person))
	crowd.spawned.connect(func(person: Node3D) -> void: person.died.connect(_on_walker_died.bind(person)))
	Fx.prewarm(self, materials)
	Marks.prewarm(self)   # Ruckler 2026-11-16: mit Elternknoten – auch die Partikel-Materialien des Bluts (der erste Blutring kostete 7,5 ms)
	Marks.queue_sink = _queue_blood   # Ruckler 2026-11-16: Blut-Ereignisse aller Aufrufer (auch gore.gd) vormerken, siehe BLUT-WARTESCHLANGE
	impacts.prewarm()
	sentries.prewarm()   # Cerberus IFF: Modell + Suchfächer (der erste Turm ruckelte sonst)
	bubbles.prewarm()    # Chromotap: Blasenhaut, Perle, Goldstaub
	lances.prewarm()     # Plasmalanze: Schlauch, Kugel, Blitze, Aura, Glutfleck (der erste Strahl ruckelte sonst)
	remote_bombs.prewarm()   # Remote Explosive: Paket, LED, Licht, Ring (die erste Bombe ruckelte sonst)
	_prefetch_sounds()       # Ruckler 2026-11-15: Waffentöne hinter dem Ladeschirm laden (das erste Abspielen lud sie mitten im Bild)
	# LASTREGLER (Stufe 1, 2026-10-26): ferne Passanten-Stoffe nur drosseln, wenn die Bildzeit über SOFT_LOAD_HIGH_MS steigt
	add_child(SoftCoatGovernor.new())
	Fx.shake_callback = func(strength: float, pos: Vector3) -> void:
		var distance := Vector2(pos.x - camera.global_position.x, pos.z - camera.global_position.z).length()
		var falloff := clampf(1.0 - distance / 90.0, 0.0, 1.0)
		if falloff > 0.0:
			shake_requested.emit(strength * falloff)
	# Gehaltenes Grollen geht direkt an die Kamera (das Signal trägt nur eine Stärke, hier braucht es
	# zusätzlich die Dauer). Dieselbe Entfernungsregel: weiter als 90 m spürt man nichts.
	Fx.rumble_callback = func(level: float, seconds: float, pos: Vector3) -> void:
		var distance := Vector2(pos.x - camera.global_position.x, pos.z - camera.global_position.z).length()
		var falloff := clampf(1.0 - distance / 90.0, 0.0, 1.0)
		if falloff > 0.0 and is_instance_valid(camera):
			var rig := camera.get_parent()
			if rig != null and rig.has_method("rumble"):
				rig.rumble(level * falloff, seconds)


## RUCKLER (2026-11-15, Messlauf mit Stoppuhren je Funktion): Das erste Abspielen JEDER Tondatei lud sie mitten im Bild
## (sound_effects.play_file_at -> _fetch), 10,8–11,9 ms je Datei, obwohl die Dateien nur wenige KB groß sind. Ein Gefecht spielt
## nacheinander Uzi 1–4, Minigun 1–4, deren Auslauf 1–4, Laser, Querschläger, den Warnton der Ladung … – 26 solcher Bilder in
## 115 s, und die acht teuersten Bilder von npc_combat (11–15 ms) waren alle ein solcher Erstaufruf. Deshalb fordert der Aufbau
## ALLE Töne des Waffenordners (WeaponStats.SOUND_DIR, 35 kleine Dateien) und die einzeln genannten vorab an
## (sound_effects.prefetch: Ladeauftrag im Hintergrund, play_file_at holt das fertige Ergebnis ab). Am Klang ändert sich nichts.
func _prefetch_sounds() -> void:
	if _sfx == null or not _sfx.has_method("prefetch"):
		return
	var paths: Array = [Config.SFX_WEAPON_DRAW_PATH, Config.SFX_WEAPON_DROP, Config.SFX_SMOKE_GRENADE]
	var seen := {}
	for file: String in DirAccess.get_files_at(WeaponStats.SOUND_DIR):
		var sound := file.trim_suffix(".import")   # im exportierten Spiel stehen dort nur die .import-Umleitungen
		if sound.get_extension().to_lower() in ["wav", "mp3", "ogg"] and not seen.has(sound):
			seen[sound] = true
			paths.append(WeaponStats.SOUND_DIR + sound)
	_sfx.prefetch(paths)


# ==============================================================================
#  EINGABE
# ==============================================================================

## Rechte Maustaste gedrückt/losgelassen (Bildschirmkoordinaten des Fensters).
## LOKALER FÜLLER (Multiplayer Stufe 0, 2026-11-17): Er löst den Druck mit Kamera und Auswahl des lokalen Spielers in WELTKOORDINATEN
## auf (local_aim: Gruppe aus agent.selected, Ziel unter dem Zeiger, beim Druck auch Pfeiler und Radar) und führt ihn als Befehl aus
## (Commands: FIRE_PRESS / FIRE_RELEASE). Was der Druck bewirkt – Aufträge, Waffen ziehen, Einzelschütze –, rechnet der Ausführer
## press/release. Befehle laufen in Stufe 0 SOFORT hier: Drücken und Loslassen im selben Bild (Aufladewaffen, _process) und
## HOLD_TIME bleiben wie vorher.
func set_trigger(pressed: bool, screen_pos: Vector2) -> void:
	local_aim.screen = screen_pos
	_fill_local_group()
	if not pressed:
		_fire(Command.FIRE_RELEASE)
		return
	_resolve_aim()
	_fill_press_targets()
	_fire(Command.FIRE_PRESS)


## Abzug-Befehl des lokalen Spielers ausführen (cmd.aim ist local_aim selbst: Der Füller hat ihn eben aufgelöst). Lehnt der Befehlsweg
## ab, weil er fehlt (Testszene ohne Commands/Squads), läuft der Ausführer direkt – der lokale Spieler darf immer abdrücken.
func _fire(verb: int) -> void:
	var cmd = Command.make(Squads.LOCAL_PLAYER, verb)
	if verb == Command.FIRE_PRESS:
		cmd.aim = local_aim
	if bool(Commands.execute(cmd).get("ok", false)):
		return
	if verb == Command.FIRE_PRESS:
		press(local_aim)
	else:
		release(local_aim)


## Beim Druck, was nur der lokale Zeiger weiß, als Weltdaten in den Zielzustand (Multiplayer Stufe 0): der Kellerpfeiler unter dem
## Zeiger (_pillar_at_cursor: Mausanzeige, sonst der Zielstrahl mit dem lokalen Aufschnitt) und das HQ-Radar unter dem Mausstrahl
## (hack_orders.radar_under – dieselbe Abfrage wie der Mauszeiger). Nur unter denselben Vorbedingungen, unter denen der Druck sie
## fragt (_request_pillar_stab, _request_hack); sonst bleiben sie leer.
func _fill_press_targets() -> void:
	local_aim.pillar = {}
	local_aim.radar = null
	if local_aim.scope:
		return   # ZIELFERNROHR (2026-11-25): ein Klick im Fernrohr ist ein Schuss – niemand geht zum Pfeiler oder zum Radar
	if destruction != null and _selection_has_dissolver(local_aim):
		local_aim.pillar = _pillar_at_cursor()
	if hack_orders != null and is_instance_valid(hack_orders) and aim_body(local_aim) == null \
			and local_aim.car == null and local_aim.drone == null and local_aim.spider == null:
		local_aim.radar = hack_orders.radar_under(local_aim.ray_from, local_aim.ray_dir)


## BEFEHLS-HANDLER des Abzugs (Commands, in setup angemeldet; Multiplayer Stufe 0). Sie lesen nichts Lokales: Der Schnappschuss
## (cmd.aim) kommt vom Füller des lokalen Spielers, von einem Testtreiber oder später aus dem Netz – ist er der Zielzustand selbst
## (lokal), entfällt die Kopie (copy_input_from).
func _cmd_fire_press(cmd) -> Dictionary:
	var pa := _aim_of_player(int(cmd.player))
	if pa == null:
		return {"ok": false, "why": "no aim"}
	if cmd.aim != null:
		pa.copy_input_from(cmd.aim)
	press(pa)
	if net_bus != null and int(cmd.player) != Squads.LOCAL_PLAYER:
		_net_vehicle_note(pa)   # Multiplayer Stufe 3: NOT FROM A VEHICLE beim fremden Spieler (_process bleibt unberührt)
	return {"ok": true}


func _cmd_fire_release(cmd) -> Dictionary:
	var pa := _aim_of_player(int(cmd.player))
	if pa == null:
		return {"ok": false, "why": "no aim"}
	release(pa)
	return {"ok": true}


func _cmd_aim(cmd) -> Dictionary:
	var pa := _aim_of_player(int(cmd.player))
	if pa == null:
		return {"ok": false, "why": "no aim"}
	if cmd.aim != null:
		pa.copy_input_from(cmd.aim)
	return {"ok": true}


func _cmd_cancel_trigger(cmd) -> Dictionary:
	cancel_charges(int(cmd.player))
	return {"ok": true}


## AUSFÜHRER DES DRUCKS (Befehl FIRE_PRESS, Multiplayer Stufe 0): der Rumpf des früheren set_trigger(true), jetzt für den Spieler dieses
## Zielzustands – aim.group sind die Agenten am Abzug, aim.walker … das Ziel, aim.pillar/aim.radar beim Druck belegt. Liest nichts
## Lokales. Der bearbeitete Spieler (_pa) gilt nur für die Dauer des Aufrufs.
func press(aim) -> void:
	var keep := _pa
	var keep_squad = _pa_squad
	_use(aim)
	_press()
	_pa = keep
	_pa_squad = keep_squad


func _press() -> void:
	_pa.trigger = true
	_pa.held = true
	_pa.held_time = 0.0
	_pa.hold_done = false
	_pa.hold_attack = false
	_pa.hold_dissolve = null
	_pa.hold_pillar = {}
	_pa.press_time = 0.0
	var solo := not Squads.is_multi()   # ein Trupp: alle Waffen sind die dieses Spielers (wie bisher)
	# BEKEHREN GEHT VOR – noch bevor der Klick zum Waffenziehen verbraucht wird: Steht eine Person unter dem
	# Zeiger und trägt ein Ausgewählter den Persuadertron, geht ER zu ihr hin (persuade_orders.gd) und zieht
	# das Gerät dabei selbst. Ist der Klick damit erledigt, schießt bei diesem Druck NIEMAND – die Uzi des
	# Nebenmanns träfe genau den Menschen, den man gerade für sich gewinnen will. Lehnt persuade_orders ab
	# (etwa ein Polizist ohne Persuadertron 2), läuft alles weiter wie ein gewöhnlicher Schuss.
	# Clone Shield wie Persuadertron: Beide Geräte in der Auswahl -> beide Agenten gehen hin, jeder tut seins.
	# REIHENFOLGE mit dem Molecular Dissolver: Wer bekehrt wird, wird nicht zerstäubt, und wen die Klinge holt, den
	# muss niemand mehr klonen. Der Dissolver behält den Klick nur, wenn niemand sonst schießen würde
	# (_request_dissolve) – greift die Person den Trupp an, feuern die Uzis daneben weiter.
	# LEICHE WERFEN GEHT ALLEM VOR (Wunsch 2026-10-12: „Mit Rechtsklick wird die Leiche in die Richtung geworfen.“): Wer eine
	# Leiche zieht, hat die Waffe weggesteckt – käme der Klick bis _draw_weapons, zöge er sie und ließe damit den Körper fallen,
	# statt ihn zu werfen. Der Zeiger zeigt dafür den Bogenpfeil (target_info: Cursor.THROW), auch über einer Person.
	var throwing := _request_throw()
	# GEMISCHTE AUSWAHL: Hat ein ANDERER Ausgewählter eine schießende Waffe gezogen, bleibt der Klick zugleich sein Schuss – sonst
	# flöge bei „alle auswählen“ die Leiche zum Gegner, und die Uzis daneben schwiegen (auch beim Halten). Nur der Zieher wirft, die
	# übrigen Aufträge (Bekehren, Zerstäuben, Klonen, Hacken) bleiben bei diesem Klick aus. Der Zeiger zeigt dann das Fadenkreuz.
	var throw_only := throwing and not _shooters_drawn(_pa)
	# REMOTE EXPLOSIVE ZÜNDEN (Nutzer 2026-10-19: „noch mal auf rechtklick löst sie aus“): Hat ein Ausgewählter mit der Remote
	# Explosive als Waffe eine eigene Bombe scharf, ist dieser Klick ihr Zünder (jeder zündet seine eigene, egal wohin geklickt) –
	# vor Bekehren, Zerstäuben, Klonen, Hacken und Schießen; kein neuer Gang, keine Salve (remote_bombs.request_detonate).
	var detonating := false if throwing else (remote_bombs != null and bool(remote_bombs.request_detonate(_pa.group)))
	var persuading := false if (throwing or detonating) else _request_persuade()
	var dissolving := false if (throwing or persuading or detonating) else _request_dissolve()
	var cloning := false if (throwing or dissolving or detonating) else _request_clone()
	# KELLERPFEILER MIT DER KLINGE (MD-9, _request_pillar_stab): nach den Personen – wer auf eine Person zeigt, meint sie
	var stabbing := false if (throwing or persuading or dissolving or cloning or detonating) else _request_pillar_stab()
	# HQ-RADAR HACKEN: nach den drei Personen-Aufträgen (eine Person unter dem Zeiger geht immer vor) und VOR dem
	# Waffenziehen – sonst zöge der erste Rechtsklick aufs Radar nur die Waffen (siehe _request_hack)
	var hacking := false if (throwing or persuading or dissolving or cloning or detonating or stabbing) else _request_hack()
	_pa.hold_attack = not (throw_only or persuading or cloning or hacking or detonating)
	if throw_only or persuading or cloning or dissolving or hacking or detonating or stabbing:
		_pa.trigger = false
		# Auch ein noch AUSSTEHENDER Einzelschuss vom vorigen Klick fällt weg: Er wartete womöglich nur darauf,
		# dass sein Schütze zur Seite tritt (_has_clear_line), und ginge dann auf das Ziel unter dem Zeiger –
		# genau den Menschen, der gerade bekehrt werden soll.
		for gun: Gun in _guns.values():
			if not solo and _gun_player(gun) != _pa.player:
				continue   # Multiplayer Stufe 0: nur die Waffen dieses Spielers
			gun.shot_pending = 0.0
			gun.fire_wait = 0.0   # ebenso ein wartender AUFGELADENER Schuss (stats "charge") und eine laufende Ladung
			_charge_cancel(gun)
		_pa.single_shooter = null
		return
	if _draw_weapons():
		_pa.trigger = false  # dieser Klick zieht nur die Waffen
		return
	for gun: Gun in _guns.values():
		if solo or _gun_player(gun) == _pa.player:
			gun.fired_this_press = false
	_pa.single_shooter = _pick_single_shooter()
	if _pa.single_shooter != null and _guns.has(_pa.single_shooter):
		_guns[_pa.single_shooter].shot_pending = PENDING_SHOT_TIME


## AUSFÜHRER DES LOSLASSENS (Befehl FIRE_RELEASE, Multiplayer Stufe 0): Abzug und Halten lösen (der Rumpf des früheren
## set_trigger(false)). Ein aufgeladener Schuss geht erst in _process los (charging/armed bei trigger == false) – Drücken und
## Loslassen im selben Bild bleiben damit ein kurzer Klick.
func release(aim) -> void:
	aim.trigger = false
	aim.held = false
	aim.held_time = 0.0
	aim.hold_done = false
	aim.hold_attack = false
	aim.hold_dissolve = null
	aim.hold_pillar = {}


# ------------------------------------------------------------------------------
#  SPIELER, GRUPPE, SEITE (Multiplayer Stufe 0, 2026-11-17)
# ------------------------------------------------------------------------------

## Diesen Zielzustand bearbeiten (press, aim_point): _pa und sein Trupp (_pa_agents).
func _use(aim) -> void:
	_pa = aim
	_pa_squad = _squad if aim == local_aim else Squads.squad_of_player(int(aim.player))


## Zielzustand eines Spielers (squad.aim); für den lokalen Spieler notfalls local_aim (ohne Trupp-Register). null = unbekannt.
func _aim_of_player(player: int) -> PlayerAim:
	var pa: PlayerAim = Squads.aim_of(player)
	if pa == null and player == Squads.LOCAL_PLAYER:
		pa = local_aim
	return pa


## Zielzustand des Spielers, dem dieser Schütze gehört (Agent: owner_player) – die Rückfragen „wohin zielt der Spieler dieses
## Schützen?“ (_rocket_lock, _report_attack, _spares_follower). Mit einem Trupp immer local_aim, also wie bisher das eine Ziel.
func _aim_of(shooter) -> PlayerAim:
	if not Squads.is_multi() or shooter == null or not is_instance_valid(shooter):
		return local_aim
	var owner_player: Variant = shooter.get("owner_player")
	if owner_player == null:
		return local_aim
	var pa := _aim_of_player(int(owner_player))
	return pa if pa != null else local_aim


## Gruppe am Abzug des LOKALEN Spielers frisch aus der sichtbaren Auswahl (agent.selected in der Reihenfolge von squad.agents; ein
## Psycho ist nie darin, der Setter hält ihn abgewählt). In place, ohne neues Array: Ändert sich nichts, wird nichts geschrieben.
## Der Füller ruft es bei jeder Eingabe und zu Beginn von _process, die lokalen Fragen (null = lokal) vor dem Lesen.
func _fill_local_group() -> void:
	if _squad == null:
		return
	var g: Array = local_aim.group
	# ZIELFERNROHR (2026-11-25), Vertrag §6: im Fernrohr steht nur der Visier-Schütze am Abzug (in place), local_aim.scope geht als
	# Netzbit "sc" an den Host (Regler ruht, Glanz). Ein freigegebener Schütze fällt hier heraus (sniper_scope beendet das Visier).
	if scope_agent != null:
		if is_instance_valid(scope_agent):
			local_aim.scope = true
			if g.size() != 1:
				g.resize(1)
			if g[0] != scope_agent:
				g[0] = scope_agent
			return
		scope_agent = null
	local_aim.scope = false
	var n := 0
	for agent in _squad.agents:
		if agent.selected:
			if n < g.size():
				if g[n] != agent:
					g[n] = agent
			else:
				g.append(agent)
			n += 1
	if g.size() != n:
		g.resize(n)


func _local_group() -> Array:
	_fill_local_group()
	return local_aim.group


## Gruppe am Abzug: aim = null → die des lokalen Spielers (frisch aus der Auswahl), ein PlayerAim → seine Gruppe, ein Array → diese
## Agenten (für Aufrufer, die ihre Agenten schon kennen, etwa ein Auftrag aus einem Befehl).
func _group_of(aim) -> Array:
	if aim == null:
		return _local_group()
	if aim is Array:
		return aim
	return aim.group


## Alle Agenten des Trupps von _pa (Reihum-Zeiger _pick_single_shooter) – leer, wenn der Spieler keinen Trupp hat
func _pa_agents() -> Array:
	return _pa_squad.agents if _pa_squad != null else _no_agents


## Spieler, dem die Waffe gehört (0 = keine Spielerseite)
func _gun_player(gun: Gun) -> int:
	return Squads.player_of(gun.agent)


## Die Agenten auf der Seite dieses Agenten (sein Trupp) – Kameraden in der Schusslinie (_blocking_agent). Mit einem Trupp der Trupp
## aus setup, wie bisher.
func _side_agents(agent) -> Array:
	if not Squads.is_multi():
		return _squad.agents
	var sq = Squads.squad_of(agent)
	return sq.agents if sq != null else _squad.agents


## Alle Spieler-Agenten (Squads.all_agents: Trupp 1, dann Trupp 2 …; ein persistentes Array, keine Allokation). Ohne Trupp-Register
## (Testszenen) der Trupp aus setup.
func _all_agents() -> Array:
	var all: Array = Squads.all_agents()
	return all if not all.is_empty() or _squad == null else _squad.agents


## Gehören a und b zur selben Seite? Mit einem Trupp entfällt die Frage (true: dort gilt die bisherige Regel „eigene Seite“ über
## is_squad_side allein), mit mehreren nur bei gleichem Team (Squads.same_side – Versus: das Gefolge des anderen Teams ist Gegner).
func _pair_side(a, b) -> bool:
	return not Squads.is_multi() or Squads.same_side(a, b)


## Gehört dieser Agent dem LOKALEN Spieler? Lokale Rückmeldungen (Ton GO_THERE, Banner) gibt es nur dann (Ereignisse für andere
## Spieler: Stufe 3). Ohne owner_player (kein Agent) zählt er als lokal – wie bisher.
func owned_locally(node) -> bool:
	if node == null or not is_instance_valid(node):
		return true
	var owner_player: Variant = node.get("owner_player")
	return owner_player == null or int(owner_player) == Squads.LOCAL_PLAYER


# ------------------------------------------------------------------------------

## Rechtsklick, während ausgewählte Agenten eine Leiche ziehen (corpse_haul.gd): Jeder von ihnen wirft seine zum Bodenpunkt unter
## dem Zeiger – derselbe Punkt, an dem eine Sprengladung abgelegt würde (_order_lay), also auch unter einer Spinne oder einer Fassade
## der Boden und nicht die Wand. Weite, Bogen und das Ausholen rechnet corpse_haul.throw (es kappt auch die Entfernung).
## true = mindestens einer hat geworfen, der Klick ist erledigt (siehe press): Bei diesem Druck schießt niemand.
func _request_throw() -> bool:
	if corpse_haul == null or not is_instance_valid(corpse_haul) or _squad == null:
		return false
	var threw := false
	for agent in _pa.group:
		if not agent.is_alive() or not corpse_haul.is_hauling(agent):
			continue
		var target := _ground_at(_below_spider_aim(_pa.point), agent.global_position.y)
		if corpse_haul.throw(agent, target):
			threw = true
	return threw


## Hat ein ausgewählter Agent, der KEINE Leiche zieht, eine Waffe gezogen, mit der der Rechtsklick schießt? Dieselbe Regel wie
## _draw_weapons (dort gibt sie false zurück: es wird geschossen) und target_info._weapons_drawn (Persuadertron, Clone Shield nicht).
## aim: Gruppe am Abzug (null = lokaler Spieler, siehe _group_of).
func _shooters_drawn(aim = null) -> bool:
	for agent in _group_of(aim):
		if not agent.is_alive() or agent.is_down or not agent.weapon_drawn:
			continue
		if WeaponStats.is_touch(agent.weapon_name):
			continue
		if corpse_haul != null and is_instance_valid(corpse_haul) and corpse_haul.is_hauling(agent):
			continue
		return true
	return false


## Rechtsklick auf eine Person mit einem Persuadertron in der Auswahl: Bekehrungsauftrag statt Schuss.
## true = der Klick ist erledigt (siehe press).
func _request_persuade() -> bool:
	if persuade_orders == null:
		return false
	var person = aim_body(_pa)
	if person == null or not _selection_has_persuader(_pa):
		return false
	if _kind_denied(_pa.group, "persuade"): return false   # EIN REGELWERK (E-R) (2026-11-23): Zugang des Modus (M5, Persuadertron 2)
	# Steht ein eigener Gefolgsmann dem Mausstrahl näher als die Person, zeigt der Spieler auf IHN – die Zielanzeige
	# nennt ihn "Gefolge" und bietet kein Bekehren an. _resolve_aim überspringt Gefolgsleute nur fürs SCHIESSEN
	# (der Gegner dahinter soll greifbar sein); hier hieße es, still den Nachbarn zu bekehren, auf den keiner zeigte.
	if _follower_nearer(person):
		return false
	# Wer den Trupp gerade angreift, wird beschossen und nicht umworben (persuade_yields).
	if persuade_yields(person, _pa):
		return false
	return bool(persuade_orders.request(person, _pa.group))


## Rechtsklick auf eine Person mit einem Clone Shield in der Auswahl: Klon-Auftrag statt Schuss (clone_orders.gd).
## Dieselben Vorbehalte wie beim Persuadertron: nicht, wenn ein eigener Gefolgsmann näher am Zeiger steht, und nicht
## gegen jemanden, der den Trupp gerade angreift, solange eine echte Waffe dabei ist.
func _request_clone() -> bool:
	if clone_orders == null or not _selection_has_cloner(_pa):
		return false
	if _kind_denied(_pa.group, "disguise"): return false   # EIN REGELWERK (E-R) (2026-11-23): Zugang des Modus (M5, Clone Shield)
	var person = aim_body(_pa)
	# GEFOLGSLEUTE KLONEN (Frage 2026-09-26: „warum kann ich Bekehrte nicht clonen?“): _resolve_aim überspringt eigene
	# Gefolgsleute fürs Schießen, aim_body kennt sie also gar nicht – der Klick landete beim Menschen dahinter oder im
	# Leeren, und _follower_nearer brach ihn obendrein ab. Kopieren darf man sie aber (clone_check). Steht ein eigener
	# Gefolgsmann näher am Zeiger als die Person, meint der Spieler IHN.
	var follower = _follower_at_cursor()
	if follower != null and (person == null or _ray_offset(follower.global_position + Vector3.UP) * FOLLOWER_PICK_BIAS
			< _ray_offset(person.global_position + Vector3.UP)):
		person = follower
	elif person != null and _follower_nearer(person):
		return false
	if person == null or persuade_yields(person, _pa):
		return false
	return bool(clone_orders.request(person, _pa.group))


## Rechtsklick auf das RADAR einer Zentrale: ein Agent fährt aufs Dach und hackt es (hack_orders.gd). true = der Klick ist
## erledigt. Nicht, wenn eine Person unter dem Zeiger steht (aim_body: die geht vor), und nicht, wenn ein Ausgewählter einen
## Werfer, Sprengsatz, eine Granate oder den Satelliten gezogen hat – dann bleibt der Klick der Schuss, der das Radar
## zerstört (hack_orders.BLAST_KINDS). Das Radar unter dem Mausstrahl (hack_orders.radar_under, dieselbe Abfrage wie der Mauszeiger)
## hat der Füller beim Druck in den Zielzustand gelegt (_fill_press_targets, Multiplayer Stufe 0).
func _request_hack() -> bool:
	if hack_orders == null or not is_instance_valid(hack_orders) or aim_body(_pa) != null:
		return false
	# Wagen, Drohne oder Spinne unter der Maus: Die Zielanzeige zeigt dann sie, nicht HACK – der Klick bleibt ein Schuss
	if _pa.car != null or _pa.drone != null or _pa.spider != null:
		return false
	if hack_orders.selection_blasts(_pa.group):
		return false
	var radar = _pa.radar
	if radar == null or not is_instance_valid(radar):
		return false
	return bool(hack_orders.request(radar, _pa.group))


## Eigener, sichtbarer Gefolgsmann am Mausstrahl (dieselbe Messung und derselbe Radius wie _resolve_aim, das ihn fürs
## Schießen überspringt) – oder null.
func _follower_at_cursor():
	if followers == null:
		return null
	var best = null
	var best_d := CURSOR_PICK_RADIUS
	for follower in followers.list():
		if not is_instance_valid(follower) or not follower.is_visible_in_tree() or follower.is_dead or follower.is_down:
			continue
		var d := _ray_offset(follower.global_position + Vector3.UP)
		if d < best_d:
			best_d = d
			best = follower
	return best


## Rechtsklick auf eine Person mit einem Molecular Dissolver in der Auswahl: ein Agent geht hin und stößt zu
## (dissolve_orders.gd). true = der Klick ist erledigt. Greift die Person den Trupp an und trägt ein anderer eine echte
## Waffe (persuade_yields), läuft der Agent trotzdem los – der Klick bleibt aber ein Schuss für die anderen.
func _request_dissolve() -> bool:
	if dissolve_orders == null:
		return false
	var person = aim_body(_pa)
	if person == null or not _selection_has_dissolver(_pa):
		return false
	if _kind_denied(_pa.group, "dissolve"): return false   # EIN REGELWERK (E-R) (2026-11-23): Zugang des Modus (M5; MD-9 ist frei – der Vollständigkeit halber)
	if _follower_nearer(person):
		return false
	var sent := bool(dissolve_orders.request(person, _pa.group))
	if sent:
		_pa.hold_dissolve = person   # bleibt die Taste unten, folgen alle MD-9-Träger (_hold_all)
	return sent and not persuade_yields(person, _pa)


## aim: Gruppe am Abzug (null = lokaler Spieler, siehe _group_of) – auch für persuade_orders.gd
func _selection_has_dissolver(aim = null) -> bool:
	for agent in _group_of(aim):
		if agent.is_alive() and agent.weapon_name != "" \
				and WeaponStats.of(agent.weapon_name)["kind"] == "dissolve":
			return true
	return false


func _selection_has_cloner(aim = null) -> bool:
	for agent in _group_of(aim):
		if agent.is_alive() and agent.weapon_name != "" \
				and WeaponStats.of(agent.weapon_name)["kind"] == "disguise":
			return true
	return false


## Wird der Rechtsklick auf diese Person zum SCHUSS, obwohl ein Persuadertron in der Auswahl ist? Ja, wenn sie den
## Trupp gerade ANGREIFT (npc_combat, Regel a) und ein Ausgewählter eine echte Waffe trägt. Sonst liefe der
## Persuadertron-Agent in das Feuer eines Punks, und die Uzis daneben schwiegen, so lange man die Taste auch hielte.
## Wer friedlich dasteht – bewaffnet oder nicht –, wird weiter bekehrt. Öffentlich für die Zielanzeige
## (target_info._persuade_state), damit Zeiger und Klick dasselbe sagen. aim: Gruppe am Abzug (null = lokaler Spieler).
func persuade_yields(person, aim = null) -> bool:
	if npc_combat == null or person == null or not is_instance_valid(person):
		return false
	return selection_has_gun(aim) and bool(npc_combat.attacks_squad(person))


## Trägt ein ausgewählter, lebender Agent eine Waffe, mit der ein Rechtsklick SCHIESST (gezogen oder nicht – der
## nächste Rechtsklick zieht sie)? Persuadertron, Medikit und Tarnung zählen nicht – dieselbe Liste wie die
## Zielanzeige (target_info.NO_ATTACK_KINDS). persuade_orders fragt das, bevor es einen Klick für sich behält.
## aim (Multiplayer Stufe 0): null = Auswahl des lokalen Spielers, PlayerAim = seine Gruppe am Abzug, Array = diese Agenten.
func selection_has_gun(aim = null) -> bool:
	for agent in _group_of(aim):
		if agent.is_alive() and not agent.is_down and agent.weapon_name != "" \
				and not (WeaponStats.of(agent.weapon_name)["kind"] in NO_GUN_KINDS):
			return true
	return false


## Liegt ein eigener, sichtbarer Gefolgsmann näher am Mausstrahl als diese Person? Dieselbe Messung wie
## _resolve_aim und target_info._pick (Abstand der Brust zum Strahl).
func _follower_nearer(person) -> bool:
	if followers == null:
		return false
	var mine := _ray_offset(person.global_position + Vector3.UP * 1.0)
	for follower in followers.list():
		if not follower.is_visible_in_tree():
			continue   # auf einer ausgeblendeten Etage: für die Maus gar nicht da
		var chest: Vector3 = follower.global_position + Vector3.UP * (0.35 if follower.is_down else 1.0)
		if _ray_offset(chest) * FOLLOWER_PICK_BIAS < mine:   # dieselbe Gewichtung wie die Zielwahl (_resolve_aim)
			return true
	return false


## Seitlicher Abstand eines Punkts zum zuletzt aufgelösten Mausstrahl dieses Spielers (INF hinter der Kamera).
func _ray_offset(point: Vector3) -> float:
	var t := (point - _pa.ray_from).dot(_pa.ray_dir)
	return INF if t <= 0.0 else (_pa.ray_from + _pa.ray_dir * t).distance_to(point)


## Trägt ein ausgewählter, lebender Agent einen Persuadertron (gezogen oder nicht)? aim: Gruppe am Abzug (null = lokal).
func _selection_has_persuader(aim = null) -> bool:
	for agent in _group_of(aim):
		if agent.is_alive() and _holds_persuader(agent):
			return true
	return false


## Ist die Waffe dieses Agenten ein Persuadertron (egal welcher)? WeaponStats.of("") liefert die Uzi – die leere
## Hand muss vorher abgefangen werden.
static func _holds_persuader(agent) -> bool:
	return agent.weapon_name != "" and WeaponStats.of(agent.weapon_name)["kind"] == "persuade"


## Hat kein ausgewählter Agent die Waffe gezogen, ziehen alle ausgewählten sie jetzt (statt zu schießen).
## Liefert true, wenn gezogen wurde.
## Ein gezogener PERSUADERTRON (oder CLONE SHIELD) zählt dabei nicht als gezogen: Den nimmt der Auftrag selbst in die
## Hand (persuade_orders/clone_orders). Zählte er, zöge nach dem ersten Bekehren kein Rechtsklick mehr die Uzis der anderen – sie
## schössen nie (_pick_single_shooter und die Salve brauchen weapon_drawn), während der Zeiger schon einen Treffer
## versprach. So zieht der nächste Rechtsklick die übrigen, und der Persuadertron bleibt, wie er ist.
## „Ausgewählt“ heißt seit Multiplayer Stufe 0: in der Gruppe am Abzug des bearbeiteten Spielers (_pa.group).
func _draw_weapons() -> bool:
	var candidates: Array = []
	for agent in _pa.group:
		# Wer eine Leiche zieht, zieht keine Waffe von selbst: Die gezogene Waffe ließe den Körper fallen (corpse_haul.gd). Das darf
		# nur ein ausdrücklicher Befehl – TAB, Waffenauswahl, Agentenkachel („lass die Leiche, kämpf“), nicht ein Rechtsklick, der
		# gerade nicht werfen konnte (etwa mitten im Ausholen).
		if corpse_haul != null and is_instance_valid(corpse_haul) and corpse_haul.is_hauling(agent):
			continue
		if agent.is_alive() and not agent.is_down:
			if agent.weapon_drawn:
				if WeaponStats.is_touch(agent.weapon_name):
					continue
				return false
			candidates.append(agent)
	for agent in candidates:
		draw_weapon(agent)
	return not candidates.is_empty()


## Die rechte Taste ist HOLD_TIME gehalten: ALLE Ausgewählten greifen an (Nutzer 2026-10-19: „Sobald ich die rechte Maustaste
## gedrückt halte, sollen alle Agents schießen“). Ein MD-9-Ziel dieses Drucks bekommt jeden MD-9-Träger
## (dissolve_orders.request_all), und wer eine Schusswaffe trägt, zieht sie und feuert mit der Salve – auch wenn der Druck selbst
## verbraucht war: Er hatte nur die Waffen gezogen (_draw_weapons zieht nichts, sobald EINER gezogen hat – die anderen blieben
## beim Halten stumm) oder einen MD-9-Agenten losgeschickt (dann schwiegen die Uzis daneben). Ein kurzer Klick bleibt, wie er
## war. Bekehren, Klonen, Hacken und der reine Leichenwurf greifen niemanden an (hold_attack) und bleiben unberührt.
## Je Spieler (Multiplayer Stufe 0): _process ruft es mit dem Zielzustand des Trupps in _pa.
func _hold_all() -> void:
	if not _pa.hold_attack:
		return
	if _pa.hold_dissolve != null and is_instance_valid(_pa.hold_dissolve) and dissolve_orders != null:
		dissolve_orders.request_all(_pa.hold_dissolve, _pa.group)
	if not _pa.hold_pillar.is_empty():
		_pillar_stab_all(_pa.hold_pillar)   # gehalten auf einem Pfeiler: alle MD-9-Träger der Auswahl gehen hin
	var gunners := false
	for agent in _pa.group:
		if not agent.is_alive() or agent.is_down or agent.weapon_name == "":
			continue
		if WeaponStats.of(agent.weapon_name)["kind"] in NO_GUN_KINDS:
			continue   # MD-9 (zieht der Auftrag erst am Opfer), Persuadertron, Clone Shield, Medikit
		if corpse_haul != null and is_instance_valid(corpse_haul) and corpse_haul.is_hauling(agent):
			continue   # die gezogene Waffe ließe die Leiche fallen (siehe _draw_weapons)
		draw_weapon(agent)
		gunners = true
	if not gunners or _pa.trigger:
		return
	# Der Druck war verbraucht: ab jetzt doch die gehaltene Salve (dieselbe wie nach HOLD_TIME bei einem Schuss-Druck)
	_pa.trigger = true
	_pa.press_time = maxf(_pa.press_time, HOLD_TIME)
	_pa.single_shooter = null
	var solo := not Squads.is_multi()
	for gun: Gun in _guns.values():
		if solo or _gun_player(gun) == _pa.player:
			gun.fired_this_press = false   # setzt sonst nur ein Schuss-Druck zurück (press)


## Ein einzelner Agent zieht seine Waffe, mit Geräusch. Öffentlich für persuade_orders.gd: Wer bekehren
## geht, nimmt den Persuadertron dafür selbst in die Hand – die anderen der Auswahl lassen ihre stecken.
func draw_weapon(agent) -> void:
	if agent == null or not is_instance_valid(agent) or agent.weapon_drawn:
		return
	# Wer die Waffe zieht, will kämpfen: Ein offener Gang zu einer Leiche (corpse_haul) steckte sie bei der Ankunft sonst mitten im
	# Gefecht wieder weg. Wer schon zieht, lässt sie über weapon_drawn ohnehin fallen (corpse_haul._run_haul).
	if corpse_haul != null and is_instance_valid(corpse_haul):
		corpse_haul.cancel_grab(agent)
	agent.weapon_drawn = true
	if _sfx != null:
		_sfx.play_file_at(Config.SFX_WEAPON_DRAW_PATH, agent.global_position, 0.08, -4.0)


## Reihum der nächste ausgewählte Agent, der schießen kann und nicht gerade nachlädt.
## Persuadertron-Träger kommen nicht an die Reihe: Sie schießen nie (siehe persuade_now), ein kurzer Klick,
## der bei ihnen landete, wäre verschenkt. Reihum über ALLE Agenten des Trupps von _pa (der Zeiger next_shooter zählt dort),
## an der Reihe nur, wer in der Gruppe am Abzug steht.
func _pick_single_shooter():
	var agents: Array = _pa_agents()
	for step in agents.size():
		var index := (_pa.next_shooter + step) % agents.size()
		var agent = agents[index]
		if not (_pa.has(agent) and agent.is_alive() and not agent.is_down and agent.weapon_drawn):
			continue
		if WeaponStats.is_touch(agent.weapon_name):
			continue   # Persuadertron, Clone Shield: feuern nie
		var gun: Gun = _guns.get(agent)
		# Wer nachlädt, überhitzt ist oder leer geschossen hat, kommt nicht an die Reihe – sonst wäre der
		# Klick verschenkt, und der Spieler sähe nur, dass nichts passiert. Eine Ladewaffe darf schon während der
		# Abklingzeit des letzten Schusses wieder laden (der Schuss wartet auf sie, _update_charge): Sonst begänne die
		# Ladung bei kurz aufeinanderfolgendem Drücken erst mit der Salve nach HOLD_TIME.
		var wanted := WeaponStats.of(agent.weapon_name)
		if gun != null and ((gun.cooldown > 0.0 and not wanted.has("charge")) or not _weapon_ready(gun, wanted)):
			continue
		_pa.next_shooter = (index + 1) % agents.size()
		return agent
	return null


## Mausbewegung bei gehaltener Taste: Ziel nachführen (lokaler Füller, nur local_aim).
func set_aim(screen_pos: Vector2) -> void:
	if screen_pos.is_equal_approx(local_aim.screen):
		return
	local_aim.screen = screen_pos
	# Bewegte Maus heißt SOFORT nachführen, nicht erst beim nächsten AIM_IDLE_TICK (bis zu 50 ms später).
	# Genau diese Verzögerung machte das Zielen zusätzlich zäh: Der Zeiger war schon weiter, der Agent drehte
	# sich noch zum vorigen Punkt. Godot fasst Mausbewegungen je Frame zusammen (use_accumulated_input), es
	# bleibt also bei höchstens einer Auflösung je Frame – und nur, solange überhaupt jemand zielt.
	local_aim.dirty = local_aim.trigger or (_squad != null and _anyone_aiming())


## Ziel unter der Maus des LOKALEN Spielers auflösen (Füller): Kamerastrahl, Treffer mit dem lokalen Aufschnitt (_aim_trace), Figur,
## Wagen, Drohne, Spinne oder Bombe unter dem Zeiger – alles in Weltkoordinaten nach local_aim (Multiplayer Stufe 0).
func _resolve_aim() -> void:
	var la := local_aim
	var pos := la.screen / _screen_scale
	var from := _camera.project_ray_origin(pos)
	var dir := _camera.project_ray_normal(pos)
	la.ray_from = from
	la.ray_dir = dir
	la.walker = null
	la.car = null
	la.drone = null
	la.spider = null
	var hit := _aim_trace(from, dir)
	la.point = hit["point"]
	la.normal = Vector3(hit.get("normal", Vector3.UP))
	if la.normal.length_squared() < 0.01:
		la.normal = Vector3.UP   # ins Leere gezielt: _trace liefert dort keine brauchbare Normale
	# Figuren nahe am Mauszeiger bevorzugen (sie sind aus der Vogelperspektive winzig).
	# GEFOLGSLEUTE DARF MAN ANVISIEREN (Wunsch 2026-09-26: „ich kann eigene Leute auch töten, mit Messer, mit
	# allem“ – vorher übersprang die Zielwahl sie ganz). Sie zählen aber FOLLOWER_PICK_BIAS-mal so weit weg: Steht
	# einer vor dem Gegner und zeigt die Maus irgendwo zwischen beide, greift der Zeiger den Gegner – nur wer direkt
	# auf den Gefolgsmann zeigt, meint ihn. Getroffen wird er dann auch (_spares_follower).
	var best := CURSOR_PICK_RADIUS
	if la.scope:
		# ZIELFERNROHR (2026-11-25), Vertrag §6: vom Auge aus eng an der Körperachse, nur vor dem ersten festen Treffer (_scope_pick).
		# Gefolge-Faktor, Versus-Liste und Nebel-Sperre wie unten; Drohne/Spinne/Bombe danach unverändert mit dem engen Radius.
		best = _scope_pick(la, from, dir)
	else:
		for walker in _targets():
			var chest: Vector3 = walker.global_position + Vector3.UP * 1.0
			var t := (chest - from).dot(dir)
			var d := (from + dir * t).distance_to(chest)
			if walker.persuaded_by != null:
				d *= FOLLOWER_PICK_BIAS
			if t > 0.0 and d < best:
				best = d
				la.walker = walker
		# VERSUS (Multiplayer Stufe 0): Agenten fremder Teams sind Ziele wie Passanten. Mit einem Team ist die Liste leer (kein Aufbau),
		# dann bleibt alles wie bisher; Agenten des eigenen Teams sind nie ein Ziel der Maus (Koop wie bisher die eigenen Agenten).
		for walker in Squads.hostile_agents(Squads.LOCAL_PLAYER):
			# Multiplayer Stufe 4 (2026-11-18, Test-Trupp): verborgene Gegner (VERSUS-Nebel, Meta net_fog) sind kein Ziel der Maus
			if walker.is_dead or walker.in_vehicle != null or walker.has_meta(&"net_fog"):
				continue
			var chest: Vector3 = walker.global_position + Vector3.UP * 1.0
			var t := (chest - from).dot(dir)
			var d := (from + dir * t).distance_to(chest)
			if t > 0.0 and d < best:
				best = d
				la.walker = walker
	if la.walker == null:
		la.car = hit["car"]
	# Nie den eigenen Wagen anvisieren – wer darin sitzt, schösse auf sich selbst
	if la.car != null and not la.car.occupants.is_empty():
		la.car = null
	# Fliegende Drohnen: ohne diese Prüfung trifft man sie nie, weil der Zeiger sonst den Boden anvisiert
	if drones != null:
		var picked = drones.pick(from, dir, best)
		if picked != null:
			la.drone = picked
			la.walker = null
			la.car = null
	# MILITÄRSPINNE: wie die Drohne über pick, denn der Zielstrahl (_aim_trace, ignore_walkers) läuft durch sie hindurch und
	# landete auf der Straße darunter – wer neben ihr steht und auf sie klickt, schösse sonst auf seine eigenen Füße.
	# Der Spielraum ist größer als bei Figuren (mindestens 2 m um den Rumpf): Sie ist riesig und läuft. Eine Drohne unter dem
	# Zeiger geht vor (sie wurde enger gegriffen). Steht eine Figur oder ein Auto genau unter dem Zeiger, gewinnt die Spinne
	# nur, wenn ihr RUMPF davor liegt – der Mausstrahl also zuerst sie trifft. Sonst ließe sich unter ihr niemand mehr anvisieren.
	# Hinter einem Haus: Der Mausstrahl endet an der Fassade (point) – eine Spinne dahinter übernimmt den Zeiger nicht
	# (sonst drehten sich die Agenten zu einem Ziel hinter der Wand, und Raketen rasteten auf sie ein statt auf die Fassade).
	if spiders != null and la.drone == null:
		var spider = spiders.pick(from, dir, maxf(best, 2.0), from.distance_to(la.point))
		if spider != null and (la.walker != null or la.car != null):
			var limit: float = float(hit["distance"])
			if la.walker != null:
				limit = from.distance_to(la.walker.global_position + Vector3.UP * 1.0)
			var cover: Dictionary = spiders.trace(from, dir, limit, null)
			if cover.is_empty() or cover.get("spider") != spider or String(cover.get("spider_part", "")) != "body":
				spider = null
		if spider != null:
			la.spider = spider
			la.walker = null
			la.car = null
	# BOMBE UNTER DEM ZEIGER (liegende aus weapon_drops.bombs, gelegte Ladungen – Nutzer 2026-10-19: „wenn jemand auf Bomben schießt,
	# explodiert die“): Ist sonst nichts gegriffen, zielt der Schuss auf ihre Mitte statt auf den Boden daneben. Der Zielstrahl läuft
	# durch sie hindurch (Drops liegen auf LAYER_GORE), und die Trefferkugel allein verzeiht nur ~0,4 m Klick daneben.
	# Die Strecken von der KAMERA aus: Im aufgeschnittenen Haus des Agenten setzt _aim_trace den Strahl hinter Dach und Wänden neu an,
	# hit["distance"] zählt dann ab diesem Neuansatz. near = das übersprungene Stück – Bomben darin (Etagen über der gezeigten) greift
	# der Zeiger nicht. Ohne Neuansatz ist near 0.
	# NUR der Schuss zielt auf die Bombe (bomb in _current_aim): point bleibt der geklickte Bodenpunkt – dort legt ein Agent
	# mit Ladung oder Draht ab (_lay_aim), sonst landete die neue Ladung genau auf der alten.
	la.bomb = Vector3.INF
	if la.walker == null and la.car == null and la.drone == null and la.spider == null:
		var weit := from.distance_to(la.point)
		la.bomb = _bomb_under(from, dir, maxf(weit - float(hit["distance"]), 0.0), weit)
	_update_hover(from, dir)


## ZIELFERNROHR (2026-11-25), Vertrag §6/§7.1: Figur unter dem Fadenkreuz (Strahl from/dir vom Auge). Gegriffen wird die Figur, deren
## Körperachse (BODY_LOW bis Scheitel, _body_point – Liegende in ihrer Mitte) der Strahl am nächsten passiert, höchstens
## SCOPE_PICK_RADIUS, und nur vor dem ersten festen Treffer des Zielstrahls (la.point, _aim_trace ignoriert Figuren) plus
## SCOPE_SIGHT_SLACK. Gefolge zählt FOLLOWER_PICK_BIAS-mal so weit, fremde Teams wie Passanten, verborgene (net_fog) nie.
## Rückgabe: der verbleibende Radius (Startwert für Drohne und Spinne in _resolve_aim).
func _scope_pick(la: PlayerAim, from: Vector3, dir: Vector3) -> float:
	var best := SCOPE_PICK_RADIUS
	var sight := from.distance_to(la.point) + SCOPE_SIGHT_SLACK
	for walker in _targets():
		var d := _scope_axis_gap(walker, from, dir, sight)
		if walker.persuaded_by != null:
			d *= FOLLOWER_PICK_BIAS
		if d < best:
			best = d
			la.walker = walker
	for walker in Squads.hostile_agents(int(la.player)):
		if walker.is_dead or walker.in_vehicle != null or walker.has_meta(&"net_fog"):
			continue
		var d := _scope_axis_gap(walker, from, dir, sight)
		if d < best:
			best = d
			la.walker = walker
	return best


## ZIELFERNROHR (2026-11-25): Abstand des Strahls zur Körperachse der Figur (INF hinter dem Auge oder hinter dem ersten festen Treffer)
func _scope_axis_gap(walker, from: Vector3, dir: Vector3, sight: float) -> float:
	var axis := _body_point(walker, from, dir, _aim_top(walker))
	var t := (axis - from).dot(dir)
	if t <= 0.0 or t > sight:
		return INF
	return (from + dir * t).distance_to(axis)


## Mitte der Trefferkugel der Bombe, die dem Mausstrahl am nächsten liegt (höchstens BOMB_PICK_RADIUS daneben), sonst Vector3.INF.
## near..limit: das Stück des Mausstrahls (ab Kamera), auf dem er sichtbar ist – davor das übersprungene, aufgeschnittene Haus, dahinter
## Boden oder Fassade: Eine Bombe hinter einer Wand, unter einer Etagenplatte oder auf einer ausgeblendeten Etage greift er nicht.
func _bomb_under(from: Vector3, dir: Vector3, near: float, limit: float) -> Vector3:
	var best := BOMB_PICK_RADIUS
	var found := Vector3.INF
	var centers: Array[Vector3] = []
	for c in _charges:
		if c["node"] != null:
			centers.append((c["pos"] as Vector3) + Vector3.UP * CHARGE_HIT_HEIGHT)   # wie die Kugel in _trace
	if weapon_drops != null:
		for drop in weapon_drops.bombs:
			centers.append(drop.position + Vector3.UP * DROP_BOMB_HIT_HEIGHT)
	for mitte in centers:
		var t := (mitte - from).dot(dir)
		if t <= 0.0 or t > limit + 0.5 or t < near - 0.5:
			continue
		var d := (from + dir * t).distance_to(mitte)
		if d < best:
			best = d
			found = mitte
	return found


## DAS HAUS UNTER DER MAUS (siehe _hover_entry). Läuft mit jeder Auflösung des Ziels – also nur, solange jemand zielt, höchstens einmal
## je Frame bei bewegter Maus und sonst im AIM_IDLE_TICK. Der Mausstrahl wird dafür ohne jede Passage gemessen (stabil: Das gerade
## durchsichtige Haus ist weiter DAS Haus unter der Maus und springt nicht zum Nachbarn dahinter).
func _update_hover(from: Vector3, dir: Vector3) -> void:
	if interiors == null or not interiors.has_method("set_hover"):
		return
	var entry = null
	# ZIELFERNROHR (2026-11-25): im Fernrohr kein Haus unter der Maus (kein Röntgen-Gitter auf Augenhöhe) – wie „nichts gezogen“
	if not input_locked and not local_aim.scope and not (hud_target_info != null and hud_target_info.mouse_over_ui):
		var shooters := _see_through_agents()
		if not shooters.is_empty():
			entry = _hover_pick(from, dir, shooters)
	if entry == null and _hover_entry == null:
		return
	interiors.set_hover(entry, from, dir)
	_hover_entry = interiors.hover_entry   # set_hover weist ein eingestürztes Haus ab: combat hält nur, was dort wirklich ansteht
	entry = _hover_entry
	_see_rids.clear()
	if entry != null:
		_see_rids.append_array(interiors.hover_rids)


## Das Haus unter der Maus lösen (nichts gezogen, Pause, Eingabesperre).
func clear_hover() -> void:
	if _hover_entry == null:
		return
	_hover_entry = null
	_see_rids.clear()
	if interiors != null:
		interiors.set_hover(null)


## Ausgewählte Agenten, die irgendeine Waffe gezogen haben und sie auch benutzen können. Nahkontaktgeräte (Persuadertron, Clone Shield,
## Molecular Dissolver: Reichweite eine Armlänge) und das Medikit zielen auf keine Häuser und zählen nicht.
func _see_through_agents() -> Array:
	var found: Array = []
	if _squad == null:
		return found
	for agent in _local_group():   # Multiplayer Stufe 0: Auswahl des LOKALEN Spielers (das Haus unter SEINER Maus)
		if agent.weapon_drawn and agent.is_alive() and not agent.is_down and agent.in_vehicle == null \
				and agent.weapon_name != "" and not WeaponStats.is_touch(String(agent.weapon_name)) \
				and String(WeaponStats.of(String(agent.weapon_name))["kind"]) != "heal":
			found.append(agent)
	return found


## Das Haus, auf das der Mausstrahl zuerst trifft – sofern es in Reichweite eines der Schützen liegt (Reichweite vom nächsten Punkt
## des Hauses aus gemessen, nicht von dem, den der Strahl gerade trifft: Es geht um das Haus, nicht um den Fleck) und nicht das
## eigene ist. Übersprungen werden Dinge, die kein Haus sind (Laterne, Werbesäule: dahinter geht es weiter) und Häuser, die nur als
## Sichtblocker Gitter sind. Trifft der Strahl zuerst den BODEN, zeigt die Maus auf die Straße. null = kein Haus.
## HAUS GEHALTEN: Ist eine Etage gebaut, steht das Haus oben und an den Fenstern offen – ein Mausstrahl kann hindurchgleiten, ohne einen
## Körper des Hauses zu berühren (er tritt durch die offene Fensterfront ein und an der gegenüberliegenden aus). Dann hielte die Physik
## die Maus plötzlich für „auf der Straße“, das Gitter flackerte weg. Deshalb zählt für das Haus, das schon unter der Maus ist, sein KASTEN:
## Schneidet der Mausstrahl ihn früher, als er auf etwas anderes trifft, bleibt es das Haus unter der Maus. Liegt die KAMERA im Kasten
## (bei 60-m-Türmen oft), sagt der Kasten nichts über den Zeiger – dann entscheidet allein die Physik.
## Übersprungen werden Häuser, die schon aufgeschnitten dastehen (ein Agent steht darin: man sieht ohnehin hindurch – auch das eigene Haus
## des Schützen, von dem aus man auf die Nachbarn zielt) und Häuser, die nur als Sichtblocker Gitter sind. Findet der Strahl hinter einem
## Sichtblocker nichts, ist der Sichtblocker selbst das Haus unter der Maus.
func _hover_pick(from: Vector3, dir: Vector3, shooters: Array):
	var held = _hover_entry
	var held_t := INF
	if held != null and (held.occupied or held.wireframe or held.fade > 0.0):
		held = null   # inzwischen betreten und aufgeschnitten: Man sieht hindurch, das Haus wird nicht mehr gehalten
	if held != null and is_instance_valid(held.body):
		var box := AABB(held.body.global_position - held.size * 0.5, held.size)
		if not box.has_point(from):
			var entry_point = box.intersects_ray(from, dir)
			if entry_point != null:
				held_t = from.distance_to(entry_point)
	var space := get_world_3d().direct_space_state
	var skip: Array[RID] = []
	var blocker = null
	for versuch in HOVER_PEEL:
		var query := PhysicsRayQueryParameters3D.create(from, from + dir * 400.0, Config.LAYER_BUILDINGS | Config.LAYER_GROUND)
		query.exclude = skip
		var hit := space.intersect_ray(query)
		if hit.is_empty() or not (hit["collider"] is CollisionObject3D):
			return _hover_end(held, held_t, INF, blocker, shooters)
		var collider: CollisionObject3D = hit["collider"]
		var reached := from.distance_to(hit["position"])
		var entry = interiors.entry_of_collider(collider)
		if entry == null:
			if (collider.collision_layer & Config.LAYER_BUILDINGS) == 0:
				return _hover_end(held, held_t, reached, blocker, shooters)   # Boden: kein Haus unter der Maus (außer dem gehaltenen)
			skip.append(collider.get_rid())      # Laterne, Werbesäule, Wahrzeichenteil ohne Eintrag: dahinter weiter
			continue
		var is_open: bool = entry.occupied or entry.wireframe or entry.fade > 0.0
		var is_blocker: bool = not is_open and interiors.is_sight_blocker(entry)
		if is_open or is_blocker:
			if is_blocker and blocker == null:
				blocker = entry
			for body in interiors.shell_bodies(entry):
				if body is CollisionObject3D:
					skip.append((body as CollisionObject3D).get_rid())
			continue
		if entry != held and held_t < reached:
			return _hover_end(held, held_t, reached, blocker, shooters)   # der Strahl durchquert zuerst das gehaltene Haus
		return entry if _hover_in_reach(entry, shooters) else null
	return _hover_end(held, held_t, INF, blocker, shooters)


## Das gehaltene Haus bleibt, wenn der Mausstrahl seinen Kasten vor dem Treffer (reached) schneidet und es noch in Reichweite liegt; sonst
## der Sichtblocker, der unterwegs übersprungen wurde.
func _hover_end(held, held_t: float, reached: float, blocker, shooters: Array):
	if held != null and held_t < reached and _hover_in_reach(held, shooters):
		return held
	if blocker != null and _hover_in_reach(blocker, shooters):
		return blocker
	return null


func _hover_in_reach(entry, shooters: Array) -> bool:
	var box := AABB(entry.body.global_position - entry.size * 0.5, entry.size)
	for agent in shooters:
		if interiors.building_of(agent) == entry:
			continue   # das eigene Haus (auch vom Dach aus) ist keins, durch das man schießt
		var stats := WeaponStats.of(String(agent.weapon_name))
		var muzzle: Vector3 = agent.muzzle_position(float(stats.get("muzzle", 0.3)))
		var near := Vector3(clampf(muzzle.x, box.position.x, box.end.x), clampf(muzzle.y, box.position.y, box.end.y),
			clampf(muzzle.z, box.position.z, box.end.z))
		if muzzle.distance_to(near) <= WeaponStats.range_with_height(stats, muzzle, near):
			return true
	return false


## Die obere Wandhälfte des Hauses, in dem der Schütze steht (Config.LAYER_WALL_UPPER): Wer IM Haus schießt, schießt wie von oben über die
## Trennwände hinweg (sie sind nur so hoch, wie man sie sieht). Wer draußen steht oder in einem anderen Haus, trifft sie bis zur Decke.
## Leer ohne Haus. Auch das Laservisier fragt es ab, damit es dieselbe Bahn zeigt wie der Schuss.
func own_wall_rids(shooter) -> Array[RID]:
	var rids: Array[RID] = []
	if interiors == null or not (shooter is Node3D):
		return rids
	var entry = interiors.building_of(shooter)
	if entry != null and entry.wall_top != null and is_instance_valid(entry.wall_top):
		rids.append(entry.wall_top.get_rid())
	return rids


## Die Körper des Hauses unter der Maus für die Anzeige (target_info: wen sieht man durchs Gitter?). Leer ohne Haus.
func hover_rids() -> Array[RID]:
	return _see_rids


## Das Haus unter der Maus als Kasten für die Anzeige: Möbel darin sieht man im Gitter nicht, sie sind kein Ziel für die Maus.
func hover_box() -> AABB:
	return interiors.hover_box if _hover_entry != null else AABB()


## ÜBER DIE EIGENE KANTE LEHNEN. Vom Dach auf die Straße zu schießen war ohne das unmöglich: Die Mündung
## liegt 1,25 m hinter der Fassade und nur 1,29 m über dem Deck, ein Ziel 6 m vor dem Haus liegt 67 Grad
## steil darunter – der Strahl schlägt nach 1,4 m im eigenen Fußboden ein (gemessen an Building_609, 0 von
## 5 Abständen kamen frei). Wer also gleich vor der Mündung eine WAAGERECHTE Fläche träfe und ein Ziel
## unter sich hat, lehnt sich darüber: Der Ausgangspunkt wandert waagerecht zum Ziel, bis die Bahn frei ist.
## Gezielt wird von dort neu (der Aufrufer rechnet die Richtung aus dem Rückgabewert), der Schuss bleibt also
## genau, und Leuchtspur wie Mündungsfeuer stehen sichtbar über der Brüstung statt im eigenen Deck.
## NUR waagerechte Flächen (Normale nach oben) zählen – durch eine senkrechte Wand lehnt sich niemand.
## Kostet nur dann etwas, wenn wirklich eine Kante im Weg ist: sonst bleibt es bei dem einen Prüfstrahl.
## Benutzt wird die Funktion an drei Stellen, und an allen dreien muss dasselbe herauskommen: beim Schuss
## selbst (_update_firing), bei der Schussprüfung der NPC (npc_combat._clear_shot) und bei ihrer Sichtprüfung
## (npc_combat._can_see) – sonst sieht ein Posten sein eigenes Deck als Wand und bekommt nie ein Ziel.
func lean_out(shooter, muzzle: Vector3, aim: Vector3) -> Vector3:
	if muzzle.y - aim.y < Config.LEAN_MIN_DROP:
		return muzzle                      # kein Schuss nach unten: nichts zu lehnen
	var dir := (aim - muzzle).normalized()
	var kante := _trace(muzzle, dir, Config.LEAN_PROBE, shooter, true)
	if not _is_ledge(kante):
		return muzzle                      # frei, eine Wand oder ein Auto – kein Fall fürs Lehnen
	var flach := Vector3(dir.x, 0.0, dir.z)
	if flach.length() < 0.01:
		return muzzle                      # senkrecht nach unten: da hilft auch Lehnen nicht
	flach = flach.normalized()
	for schritt in Config.LEAN_STEPS:
		var raus: float = Config.LEAN_MAX * float(schritt + 1) / float(Config.LEAN_STEPS)
		var von: Vector3 = muzzle + flach * raus
		var neu_dir := (aim - von).normalized()
		if not _is_ledge(_trace(von, neu_dir, Config.LEAN_PROBE, shooter, true)):
			return von
	return muzzle                          # auch ganz herausgelehnt im Weg: Schuss bleibt, wie er war


## Ist dieser Treffer eine KANTE, über die man sich lehnen kann – eine waagerechte Fläche dicht vor der
## Mündung (Deck, Fenstersims, Gesims)? Ein AUTO ist keine: _trace setzt für Fahrzeuge gar keine Normale
## (sie bleibt auf -dir stehen), und bei einem steilen Schuss nach unten zeigt -dir nach oben – ein
## Streifenwagen unter dem Schützen sähe damit aus wie ein Sims, und der Schütze lehnte sich über ihn
## hinweg. Durch Blech schießt man ohnehin hindurch (npc_combat._clear_shot lässt Autos passieren).
static func _is_ledge(hit: Dictionary) -> bool:
	return bool(hit["hit"]) and hit["car"] == null and Vector3(hit["normal"]).y >= 0.5


## Neigung des Anschlags für ein Ziel: Winkel zwischen Waagerechter und Ziellinie, gemessen ab der Mündung.
## Gedeckelt auf AIM_PITCH_MAX – ein Arm, der senkrecht nach unten zeigt, sieht aus wie ein Gliederfehler,
## und bei einem Ziel direkt unter dem Agenten wäre der Winkel 90 Grad.
func _aim_pitch(agent, aim: Vector3) -> float:
	var stats := WeaponStats.of(agent.weapon_name)
	var muzzle: Vector3 = agent.muzzle_position(float(stats.get("muzzle", 0.3)))
	var flach := Vector2(aim.x - muzzle.x, aim.z - muzzle.z).length()
	if flach < 0.05:
		return 0.0
	return clampf(atan2(aim.y - muzzle.y, flach) * AIM_PITCH_SCALE, -AIM_PITCH_MAX, AIM_PITCH_MAX)


## Zielstrahl von der Kamera. Ein aufgeschnittenes Gebäude ist nur OPTISCH weg – seine Kollision steht
## weiter, und ohne Behandlung bleibt der Strahl an der unsichtbaren Masse hängen, bevor er die Straße
## erreicht: Wer aus dem 3. OG auf den Gehweg zeigt, zielt dann auf eine Wand, die er gar nicht sieht
## (gemessen: Zielpunkt 7,8 m daneben und 6,6 m zu hoch, die Waffe neigte sich entsprechend falsch).
##
## Durchlässig sind aber NUR DIE WÄNDE des eigenen Hauses, nicht die ETAGENBÖDEN: Man sieht durch die
## aufgeschnittene Fassade hinaus, aber nicht durch den Boden, auf dem man steht. Unterschieden wird an der
## Trefferfläche – eine Wand steht senkrecht (Normale waagerecht), ein Boden liegt waagerecht (Normale
## senkrecht). Das braucht keine Sonderdaten aus building_interiors und gilt damit auch für Etagen, die es
## heute noch gar nicht gibt (Dächer).
##
## KELLER (Plan „Keller, Kellereingänge, Tunnel und Brücken“, 2026-10-19): Über einem gezeigten Keller ist der BODEN nur
## optisch weg (underground_view schneidet ihn im Shader auf, die Kollision der Stadt bleibt – nach dem Bake ändert sich
## an ihr nichts). Ein Bodentreffer, der im Schnitt liegt (UndergroundView.is_cut), wird deshalb übersprungen wie eine
## aufgeschnittene Wand; der Körper wird ausgeschlossen, mehrere übereinander (Box, Gelände, Platten) kosten je einen
## Schritt. Dafür HALTEN die Wände des gezeigten Kellers den Strahl: Dort sieht man sie (Liner, volle Höhe), und hinter
## ihnen ist Erde – ein hindurchgestochener Strahl fände nichts mehr und zielte 400 m tief ins Leere. Endet er trotzdem
## im Nichts, gilt der erste Bodentreffer im Schnitt (der Rand der Grube), wie vor dem Schnitt.
func _aim_trace(from: Vector3, dir: Vector3) -> Dictionary:
	var keller := {}
	var offen := _open_building_rids(keller)
	var hit := _aim_ray(from, dir, 400.0)
	if offen.is_empty() and not _cut_ground(hit):
		return hit
	var start := from
	var rest := 400.0
	var skip: Array[RID] = []
	var rand := {}   # erster Bodentreffer im Schnitt
	for versuch in AIM_WALL_SKIPS + AIM_CUT_SKIPS:
		if not hit["hit"] or not hit.has("collider"):
			return hit if rand.is_empty() else rand
		var collider = hit["collider"]
		var weiter: float = from.distance_to(hit["point"]) + 0.05
		if _cut_ground(hit):
			# Boden über dem gezeigten Keller: optisch weg, hindurch und den Körper fortan auslassen
			if rand.is_empty():
				rand = hit
			skip.append((collider as CollisionObject3D).get_rid())
		elif not (collider is CollisionObject3D) or not offen.has(collider.get_rid()):
			return hit                       # fremdes Haus oder Boden: der Strahl endet hier, wie er soll
		elif absf(float(hit["normal"].y)) <= AIM_FLOOR_NORMAL:
			# Senkrechte Fläche des eigenen Hauses = Wand: hindurch und dahinter weitersuchen – außer der Wand des
			# gezeigten KELLERS (bis eine Etagenhöhe über seinem Fußboden), siehe oben
			if keller.has(collider.get_rid()) and float(hit["point"].y) < float(offen[collider.get_rid()]) + Config.FLOOR_HEIGHT:
				return hit
		else:
			var boden: float = float(offen[collider.get_rid()])
			# Waagerechte Fläche des eigenen Hauses: Nur der Fußboden der GEZEIGTEN Etage hält den Strahl.
			if float(hit["point"].y) <= boden + AIM_FLOOR_BAND:
				return hit
			# DARÜBER: Decke, Etagenboden oder Dach – alles aufgeschnitten und optisch weg. Diese Flächen
			# EINZELN zu durchstechen reichte nicht: Jede Etage hat ihre eigene Bodenplatte, AIM_WALL_SKIPS
			# ist aber für Wände bemessen. Gemessen in Building_1 (8 Etagen, Agent auf Etage 1, Fußboden
			# 3,10 m): Der Strahl kreuzte der Reihe nach 21,10 / 18,10 / 15,10 / 12,10 / 9,10 / 6,10 m und
			# war nach vier Versuchen aufgebraucht – er blieb bei 9,10 m stehen. Die Agenten zielten damit
			# 3 m über ihre eigene Decke, mit 37 bis 69 Grad nach OBEN, egal wohin der Zeiger zeigte.
			# Deshalb springt der Strahl jetzt in EINEM Schritt auf die Höhe der gezeigten Etage, gleich
			# wie viele Decken dazwischenliegen. Übersprungen wird dabei ausschließlich das eigene,
			# aufgeschnittene Haus – ein fremdes Gebäude hält den Strahl schon eine Zeile weiter oben an.
			var band := boden + AIM_FLOOR_BAND
			if dir.y < -0.001 and from.y > band:
				var vorher := weiter
				weiter = maxf(weiter, (band - from.y) / dir.y + 0.05)
				# KELLERPFEILER im übersprungenen Stück (Nutzer 2026-10-20: „jede waffen können pfeiler zerstören“): Der Sprung
				# auf Fußboden + AIM_FLOOR_BAND begänne sonst IM Schaft – wer auf die obere Hälfte eines Pfeilers zeigte, zielte
				# auf den Boden dahinter (gemessen: 1,9 m daneben, die Uzi traf nur Boden). Nur im gezeigten Keller.
				if not keller.is_empty() and weiter > vorher + 0.01:
					var pfeiler := _aim_pillar(from + dir * vorher, dir, weiter - vorher, offen)
					if not pfeiler.is_empty():
						return pfeiler
		start = from + dir * weiter
		rest = maxf(0.0, 400.0 - weiter)
		if rest <= 0.0:
			return hit
		hit = _aim_ray(start, dir, rest, skip)
	return hit


## Ein Kellerpfeiler auf dem Stück a .. a + dir·length des Zielstrahls, das _aim_trace überspringt (nur LAYER_BUILDINGS, ohne die
## aufgeschnittenen Häuser offen) – als Treffer wie _trace ("distance" ab a, wie nach einem Neuansatz), sonst {}. Was dort sonst
## liegt (Möbel, Kioskglas), bleibt beim alten Weg.
func _aim_pillar(a: Vector3, dir: Vector3, length: float, offen: Dictionary) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(a, a + dir * length, Config.LAYER_BUILDINGS)
	var ex: Array[RID] = []
	for rid: RID in offen:
		ex.append(rid)
	query.exclude = ex
	var found := get_world_3d().direct_space_state.intersect_ray(query)
	if found.is_empty() or not (found["collider"] is Node) or not (found["collider"] as Node).has_meta("pillar"):
		return {}
	return {"point": found["position"], "distance": a.distance_to(found["position"]), "normal": found["normal"], "walker": null,
		"car": null, "prop": null, "drone": null, "charge": null, "shape": found["shape"], "struct": null, "hit": true,
		"spider": null, "spider_part": "", "collider": found["collider"]}


## Liegt dieser Treffer auf einem BODENKÖRPER (LAYER_GROUND: Ground-Box, Gelände, Gehweg, Fahrbahn) im aktiven
## Untergrund-Schnitt? Dort ist kein Boden zu sehen, also auch keiner zu treffen (siehe _aim_trace).
func _cut_ground(hit: Dictionary) -> bool:
	if not bool(hit["hit"]):
		return false
	var body := hit.get("collider") as CollisionObject3D
	if body == null or (body.collision_layer & Config.LAYER_GROUND) == 0:
		return false
	return UndergroundView.is_cut(hit["point"])


## Ein Zielstrahl, der auf RUHENDEM losem Straßenmüll landet (Config.LAYER_LOOSE, props.gd) wie früher auf dessen
## festem Quader – aber nicht auf fliegendem: Ein Sack im Sog eines Schwarzen Lochs oder im Flug nach einer
## Explosion zöge sonst Raketen und den Laserpunkt in die Luft. Höchstens drei solcher Körper werden durchstochen.
## exclude: Körper, die der Strahl schon hinter sich gelassen hat (Boden im Untergrund-Schnitt, _aim_trace).
func _aim_ray(from: Vector3, dir: Vector3, length: float, exclude: Array[RID] = []) -> Dictionary:
	var skip: Array[RID] = exclude.duplicate()
	var hit := _trace(from, dir, length, null, true, skip, Config.LAYER_LOOSE)
	for versuch in 3:
		var rb := hit.get("collider") as RigidBody3D
		if rb == null or (rb.collision_layer & Config.LAYER_LOOSE) == 0:
			return hit
		if rb.sleeping or rb.linear_velocity.length_squared() < 2.25:
			return hit   # liegt (oder rutscht nur): darauf darf man zielen
		skip.append(rb.get_rid())
		hit = _trace(from, dir, length, null, true, skip, Config.LAYER_LOOSE)
	return hit


## Körper der Gebäude, die gerade aufgeschnitten sind, weil ein ausgewählter Agent darin steht. Für das Auge
## sind sie durchsichtig, für den Zielstrahl sind es ihre WÄNDE auch (siehe _aim_trace). Die Kollision bleibt
## überall sonst erhalten: Der SCHUSS selbst trifft die Wand weiterhin – nur das Zielen schaut hindurch.
## Körper -> Fußbodenhöhe der gezeigten Etage (siehe interiors.shown_floor_y).
## cellars (optional, wird gefüllt): Körper -> true für Häuser, die gerade einen KELLER zeigen (Wände halten den
## Zielstrahl dort, siehe _aim_trace).
func _open_building_rids(cellars: Dictionary = {}) -> Dictionary:
	var rids := {}
	if interiors == null or not interiors.has_method("building_of"):
		return rids
	for agent in _local_group():   # Multiplayer Stufe 0: Aufschnitt der Auswahl des LOKALEN Spielers (sein Zielstrahl)
		if agent.is_dead:
			continue
		# AUF DEM DACH ist nichts aufgeschnitten (building_interiors._set_cutaway): Die Hülle steht, die Aufbauten auf dem
		# Dach (Kommandodeck, Ecktürme, Turmschaft) stehen. Zählte das Haus hier als offen, zielte man durch sie hindurch,
		# während der Schuss sie trifft.
		if interiors.has_method("is_rooftop") and interiors.is_rooftop(agent):
			continue
		var entry = interiors.building_of(agent)
		if entry == null or entry.body == null or not is_instance_valid(entry.body):
			continue
		var floor_y: float = interiors.shown_floor_y(entry.body)
		# INF heißt: Das Haus zeigt gerade gar keine Etage. Dann ist es für den Zielstrahl ein Haus wie
		# jedes andere – sonst gälte JEDE waagerechte Fläche als „Fußboden der gezeigten Etage“, und der
		# Strahl bliebe am Dach stehen.
		if not is_finite(floor_y):
			continue
		rids[entry.body.get_rid()] = floor_y
		var cellar := Levels.is_basement(int(entry.shown_floor))
		if cellar:
			cellars[entry.body.get_rid()] = true
		for other in entry.linked:
			if is_instance_valid(other) and other is CollisionObject3D:
				rids[other.get_rid()] = floor_y
				if cellar:
					cellars[other.get_rid()] = true
	return rids


## Zielt gerade jemand? Nur dann lohnt es, das Ziel unter der Maus ohne Abzug nachzuführen (lokaler Füller: Auswahl des lokalen Spielers).
func _anyone_aiming() -> bool:
	for agent in _local_group():
		if agent.weapon_drawn and agent.is_alive() and not agent.is_down and agent.in_vehicle == null:
			return true
	return false


## Zielpunkt für eine bestimmte Waffe. Normalwaffen zielen auf die Brust (feste Höhe, damit man im Gewühl
## überhaupt trifft). Eine PRÄZISIONSWAFFE zielt dorthin, wo der Mauszeiger auf der Figur steht: Der
## Kamerastrahl wird gegen die Körperachse geschnitten (_body_point), das ergibt die gezeigte Höhe als
## echten 3D-Punkt. Deshalb spielt die Parallaxe zwischen Kamera und Mündung keine Rolle – der Schuss geht
## von der Mündung zu diesem Punkt und damit durch die Stelle, auf die gezeigt wurde.
## Höher zoomen macht das Zielen leichter, genau wie es soll: Präzision ist hier eine Fähigkeit des Spielers.
## Für den bearbeiteten Spieler (_pa, Multiplayer Stufe 0).
func _aim_for(stats: Dictionary) -> Vector3:
	var koerper = aim_body(_pa)
	if not bool(stats.get("precision", false)) or koerper == null:
		return _current_aim()
	if combat_rules != null: return _body_point(koerper, _pa.ray_from, _pa.ray_dir, combat_rules.precision_top(_pa, koerper, _aim_top(koerper)))   # EIN REGELWERK (E-R) (2026-11-23): R2 – Kappung 1,55 m nur auf Agenten einer feindlichen Seite (sonst top)
	return _body_point(koerper, _pa.ray_from, _pa.ray_dir, _aim_top(koerper))


## Die Figur unter dem Mauszeiger – oder null, wenn dort keine steht, sie tot ist oder liegt. Nur dann
## zielt eine Präzisionswaffe frei auf der Körperachse. Das Laservisier braucht dieselbe Auskunft: Steht
## jemand unter dem Zeiger, gehört der Leuchtfleck auf SEINEN Körper und zeigt damit die Trefferzone.
## aim (Multiplayer Stufe 0): Zielzustand eines Spielers, null = der des lokalen Spielers.
func aim_body(aim = null):
	var pa: PlayerAim = aim if aim != null else local_aim
	var walker = pa.walker
	if walker == null or not is_instance_valid(walker):
		return null
	return null if walker.is_dead or walker.is_down else walker


## Der Punkt, auf den die ausgewählten Agenten gerade zielen – dieselbe Quelle, aus der auch geschossen wird.
## Das Laservisier (laser_sight.gd) MUSS das hier benutzen: Löste es die Maus selbst auf, zeigte der Punkt
## irgendwann woandershin als der Schuss, und ein Visier, das lügt, ist schlimmer als keines.
## aim (Multiplayer Stufe 0): Zielzustand eines Spielers, null = der des lokalen Spielers.
func aim_point(precision := false, aim = null) -> Vector3:
	var keep := _pa
	_pa = aim if aim != null else local_aim
	var at := _aim_for({"precision": precision}) if precision else _current_aim()
	_pa = keep
	return at


## Zielpunkt des bearbeiteten Spielers (_pa)
func _current_aim() -> Vector3:
	if _pa.drone != null and drones != null and drones.alive(_pa.drone):
		return drones.aim_point(_pa.drone)
	# Spinne: Rumpfmitte, etwas angehoben (spiders.aim_point). Von einem Dach geht der Schuss damit steil von oben in den
	# Rücken, ihre Schwachstelle – der Schuss läuft von der Mündung zu diesem Punkt, wie steil er auch ist (gedeckelt ist nur
	# die Armhaltung, _aim_pitch; MAX_UP_ANGLE gilt nur für NPC).
	if _pa.spider != null and spiders != null and spiders.alive(_pa.spider):
		return spiders.aim_point(_pa.spider)
	if _pa.walker != null and is_instance_valid(_pa.walker) and not _pa.walker.is_dead:
		return _pa.walker.global_position + Vector3.UP * 1.0
	if _pa.car != null and _traffic.cars.has(_pa.car):
		return _pa.car.node.global_position + Vector3.UP * 0.5
	if _pa.bomb.is_finite():
		return _pa.bomb   # Mitte ihrer Trefferkugel: Der Schuss geht durch die Bombe (_resolve_aim)
	return _pa.point + _pa.normal * AIM_SURFACE_LIFT


## Ablegepunkt für Ladung und Draht: der geklickte Boden – auch wenn der Schuss gerade auf eine Bombe daneben einrastet (bomb).
func _lay_aim(aim: Vector3) -> Vector3:
	return _pa.point + _pa.normal * AIM_SURFACE_LIFT if _pa.bomb.is_finite() else aim


# ==============================================================================
#  ABLAUF
# ==============================================================================

func _process(delta: float) -> void:
	if _squad == null:
		return
	_process_t0 = Time.get_ticks_usec()   # Ruckler 2026-11-16: _drain_blood setzt aus, wenn dieses Bild hier schon teuer war
	# props an den VERKEHR durchreichen: Die Autoramme (traffic._ram_props) braucht die Objektliste,
	# traffic selbst kennt aber weder destruction noch props - combat hält als einziges beide Handles.
	# main.gd setzt combat.destruction erst nach dem Stadtaufbau, darum hier und nicht in setup().
	# Zusammen damit wird einmal festgestellt, ob destruction Strukturen kennt (siehe _structs_ready).
	if destruction != null:
		if not _structs_ready:
			_structs_ready = destruction.has_method("structure_of") and destruction.has_method("damage_structure")
		if _traffic != null and _traffic.props == null and destruction.props != null \
				and destruction.props.has_method("ram"):
			_traffic.props = destruction.props
		# Müll und Trümmer, die eine Explosion wegschleudert, verletzen beim Aufprall (shove_collisions.gd)
		if shoves != null and destruction.props != null and "flight_hook" in destruction.props \
				and not destruction.props.flight_hook.is_valid():
			destruction.props.flight_hook = shoves.on_flight
	# Das Ziel unter der Maus wird auch ohne gedrückten Abzug bestimmt: Wer die Waffe gezogen hat, DREHT
	# sich dorthin (siehe facing_override weiter unten), und das Laservisier des Scharfschützengewehrs
	# zeigt dort seinen Punkt. Ohne Abzug reicht ein Takt von AIM_IDLE_TICK – ein Raycast plus die Suche
	# nach der nächsten Figur je Frame wäre für eine reine Drehung zu teuer.
	# Multiplayer Stufe 0 (2026-11-17): Der LOKALE FÜLLER zuerst – Gruppe am Abzug frisch aus der Auswahl, Takt und Auflösung des Ziels
	# unter der Maus (nur local_aim). Die Simulation darunter liest je Trupp nur den Zielzustand seines Spielers.
	_fill_local_group()
	local_aim.idle -= delta
	if not local_aim.dirty and local_aim.idle <= 0.0 and _anyone_aiming():
		local_aim.idle = AIM_IDLE_TICK
		local_aim.dirty = true
	elif _hover_entry != null and local_aim.idle <= 0.0 and not _anyone_aiming():
		clear_hover()   # Waffe weggesteckt oder Agent abgewählt: das Haus ist wieder massiv
	var pt := Probe.start()
	if local_aim.dirty:
		local_aim.dirty = false
		_resolve_aim()
	pt = Probe.lap("combat", "resolve_aim", pt)
	# JE TRUPP (Multiplayer Stufe 0): Halten/Salve und die Agentenschleife mit dem Zielzustand seines Spielers (_pa); „ausgewählt“ heißt
	# hier „in dessen Gruppe am Abzug“ (_pa.has). Mit einem Trupp genau die bisherige Rechnung und Reihenfolge. Ohne Trupp-Register
	# (Testszenen) der Trupp aus setup.
	var sides: Array = Squads.squads()
	if sides.is_empty():
		sides = _solo
	if combat_rules != null: combat_rules.tick(delta)   # EIN REGELWERK (E-R) (2026-11-23): R8 – LOCKs ohne Abfrage beenden, Todesmeldungen (einmal je Bild, vor der Agentenschleife)
	# ZIELFERNROHR (2026-11-25), Vertrag §6: Meta sw2_scope je Agent (Glanz, is_scoping, Netzbit beim Host) – nur wo die Simulation
	# läuft (Einzelspieler, Host; beim Mitspieler setzt sie replication_client aus dem Host-Bit). Geprüft wird nur, solange ein
	# Spieler im Visier ist oder im letzten Durchgang eine Meta stand – sonst keine Zeile mehr als vorher.
	var scope_scan := _scope_marked > 0 and not net_puppet
	_scope_marked = 0
	for sq in sides:
		_pa = local_aim if sq == _squad else sq.aim
		_pa_squad = sq
		var scope_pass: bool = scope_scan or (_pa.scope and not net_puppet)
		var aim := _current_aim()
		if _pa.held:
			_pa.held_time += delta
			if not _pa.hold_done and _pa.held_time >= HOLD_TIME:
				_pa.hold_done = true
				_hold_all()
		if _pa.trigger:
			_pa.press_time += delta
		var volley := _pa.trigger and _pa.press_time >= HOLD_TIME  # gehalten: alle feuern
		for agent in sq.agents:
			if agent.is_dead and not agent.has_meta("blood_pool"):
				_on_walker_died(agent)
			if scope_pass and _scope_mark(agent, _pa.scope and _pa.has(agent)):
				_scope_marked += 1   # ZIELFERNROHR (2026-11-25): Meta sw2_scope nur bei Änderung (vor dem Psycho-continue unten)
			var gun: Gun = _guns.get(agent)
			if gun == null:
				gun = Gun.new()
				gun.agent = agent
				_guns[agent] = gun
			if gun.weapon_id != agent.weapon_name:
				if gun.firing:
					_stop_firing(gun, WeaponStats.of(gun.weapon_id))
				gun.weapon_id = agent.weapon_name
				gun.cooldown = 0.0
				gun.mag_left = -1       # neue Waffe, neues Magazin
				gun.reload_ms = 0
				gun.heat = 0.0
				gun.overheated = false
				# Ein noch wartender Einzelschuss gehört der ALTEN Waffe: Nach Strg+Zahl flöge sonst ohne Klick z. B. eine
				# Atomgranate los (Prüfbefund 2026-09-26)
				gun.shot_pending = 0.0
				gun.stepping_aside = false
				_charge_cancel(gun)     # eine halbe Ladung gehört der alten Waffe
				gun.fire_wait = 0.0
				if _pa.single_shooter == agent:
					_pa.single_shooter = null
			gun.cooldown -= delta * agent.time_warp   # in einer Zeitblase feuert auch der Agent in Zeitlupe (time_bubbles.gd)
			gun.alarm_timer -= delta
			gun.shot_pending -= delta
			cool_gun(gun, delta)
			gun.sidestep_time -= delta
			gun.retry_time -= delta
			var stats := WeaponStats.of(agent.weapon_name)
			# Tarnung mit Ablaufzeit (Start als Klon mit Sekunden aus dem Editor) läuft ab – auch beim Psycho (der continue
			# unten übersprünge es sonst). Der Clone Shield hält bis zum Treffer (DISGUISE_UNTIL_HIT) und zählt nicht herunter.
			if agent.disguise_time > 0.0 and not agent.disguise_open_ended():
				agent.disguise_time -= delta
				if agent.disguise_time <= 0.0:
					agent.set_disguised(0.0)   # der eigene Körper flackert zurück (agent._try_restore, clone_fx.gd)
			# Auto Medikit am Gürtel heilt von selbst (kein Waffenslot mehr: Vorrat in agent.ammo, siehe use_medikit)
			if agent.health < Config.AUTO_MEDIKIT_BELOW and agent.is_alive():   # EIN REGELWERK (E-R) (2026-11-23): G6 – überall, wo er getragen wird; den Zugang des Modus prüft can_use_medikit (still)
				use_medikit(agent, "auto_medikit", true)
			# PSYCHO-AGENT: gehorcht nicht (abgewählt, agent.go_psycho), ballert selbst oder rennt nur. VOR dem
			# Maus-Zielen weiter unten, das sonst jedes Bild facing_override und face_point überschriebe.
			if is_psycho(agent) and agent.is_alive() and not agent.is_down:
				if not gun.psycho:
					gun.psycho = true
					gun.shot_pending = 0.0
					gun.stepping_aside = false
					_charge_cancel(gun)
					gun.fire_wait = 0.0
					if _lay_orders.has(agent) and not _lay_orders[agent]["bending"]:
						_lay_orders.erase(agent)
					if persuade_orders != null and persuade_orders.has_method("cancel"):
						persuade_orders.cancel(agent)
					if clone_orders != null:
						clone_orders.cancel(agent)
					if dissolve_orders != null:
						dissolve_orders.cancel(agent)
				if not psycho_fire(gun, _psycho_stats(agent.weapon_name), delta):
					agent.aim_pitch = 0.0
				continue
			elif gun.psycho:
				gun.psycho = false
				gun.shot_pending = 0.0
				psycho_end(gun, _psycho_stats(agent.weapon_name))
			# AGGRESSIONS-REGLER (agent_stance.gd, Nutzer 2026-11-10): Steht der Regler nicht in der Mitte, führt er den Agenten, solange der
			# Spieler ihn nicht selbst am Abzug hat – Blick und Feuer aufs Selbstziel, das Mauszielen unten entfällt dann für dieses Bild.
			# In der Mitte kehrt drive() sofort zurück (wie vorher: nie selbst).
			if stance != null:
				# ZIELFERNROHR (2026-11-25), Vertrag §6: im Visier hat der Spieler seinen Schützen immer (_pa.scope aus SEINEM PlayerAim:
				# Einzelspieler, Host und Mitspieler gleich) – der Regler dreht und feuert ihn dann nicht
				var player_busy: bool = _pa.has(agent) and (_pa.trigger or gun.shot_pending > 0.0 or gun.fire_wait > 0.0 \
					or gun.charging or gun.armed or _lay_orders.has(agent) or _pa.scope)
				if stance.drive(agent, gun, delta, player_busy):
					continue
			# Leere Hand: kein Schuss. WeaponStats.of("") liefert die Uzi zurück – ohne diese Prüfung feuerte
			# ein Agent, der seine Waffe abgelegt hat, unsichtbar mit einer Uzi weiter (weapon_drops.gd).
			# In der Hocke (place_down) wird nicht geschossen und nicht zur Maus gedreht – die Waffe liegt dann über
			# dem Knie, die andere Hand ist am Boden.
			# Versteckt im Transit (Aufzug, verdeckter Kiosk-Rückfall: building_interiors._hide_walker setzt displaced) wird nicht
			# geschossen – wer SICHTBAR die Kiosktreppe geht, ist nicht displaced und schießt wie im Laufen (siehe KIOSKTREPPE oben).
			var ready: bool = _pa.has(agent) and agent.is_alive() and not agent.is_down and not agent.displaced \
				and agent.weapon_drawn and agent.weapon_name != "" and agent.place_down <= 0.0
			# DER PERSUADERTRON FEUERT NIE, der CLONE SHIELD auch nicht. Beide wirken im Nahkontakt über ihre Aufträge
			# (persuade_orders -> persuade_now, clone_orders -> clone_now); durch _update_firing liefen sie sonst wieder
			# mit Magazin, _alarm und shots_fired, als wären sie eine Uzi.
			var persuader: bool = WeaponStats.is_touch(agent.weapon_name)
			# AUFLADEN: Waffen mit stats "charge" (Pulslaser, Electron Mace) schießen erst beim LOSLASSEN der Taste. Ist sie nicht
			# mehr gedrückt, wird die angesammelte Ladung als wartender Schuss festgehalten (_update_charge feuert ihn, sobald
			# Abklingzeit und Schusslinie frei sind). Der kurze Klick von press (shot_pending) wird dafür zu gun.armed.
			var charger: bool = stats.has("charge")
			if charger:
				# Der kurze Klick, den press beim Einzelschützen vormerkt (shot_pending), wird zu "armed": Er überlebt eine
				# blockierte Schusslinie (der Schütze tritt erst zur Seite) und gilt auch, wenn Drücken UND Loslassen im selben Bild
				# ankamen (dann ist trigger schon wieder false, charging war nie true).
				var tapped: bool = gun.shot_pending > 0.0
				gun.shot_pending = 0.0
				if tapped and _pa.trigger:
					gun.armed = true
				if not _pa.trigger and (gun.charging or gun.armed or tapped):
					if gun.fire_wait <= 0.0:
						gun.fire_charge = gun.charge if gun.charging else 0.0
						gun.fire_wait = PENDING_SHOT_TIME
					gun.charging = false
					gun.armed = false
					_charge_orb_free(gun)
			# Gehalten: alle. Kurzer Klick: nur der Einzelschütze – auch nach dem Loslassen, falls er erst zur Seite muss.
			var holding: bool = ready and not persuader and _pa.trigger and (volley or agent == _pa.single_shooter)
			var can_fire: bool = ready and not persuader \
				and (holding or (gun.fire_wait > 0.0 if charger else gun.shot_pending > 0.0))
			if not ready or persuader:
				gun.shot_pending = 0.0
			if combat_rules != null and can_fire and combat_rules.denied(agent, agent.weapon_name): can_fire = false   # EIN REGELWERK (E-R) (2026-11-23): Zugang des Modus (M5) – Banner beim Besitzer
			# Schießen beendet die Tarnung NICHT mehr (Wunsch 2026-10-06): Sie fällt erst bei einem feindlichen Treffer
			# (_damage_walker -> break_disguise). Die gezogene Waffe sieht man in der Klon-Hand (Config.CLONE_SHOWS_WEAPON).
			var riding: bool = agent.in_vehicle != null
			if riding and can_fire and stats["kind"] in NO_VEHICLE_KINDS:
				can_fire = false
				if banner != null and _pa.player == Squads.LOCAL_PLAYER:   # Banner: Anzeige des lokalen Spielers (Multiplayer Stufe 0)
					banner.post("NOT FROM A VEHICLE", Color(1.0, 0.45, 0.2))
			# Gezogene Waffe heißt zielen: Der Agent dreht sich zum Mauszeiger, auch ohne zu feuern und auch
			# BEIM LAUFEN. Vorher hing das an can_fire, also am gedrückten Abzug – die Agenten schauten beim
			# Zielen in die Richtung, in die sie zuletzt gelaufen waren, und beim Scharfschützengewehr kam der
			# Laserstrahl seitlich aus dem Lauf. Dass ein laufender Agent dabei seitwärts oder rückwärts geht,
			# ist gewollt: Mit gezogener Waffe bleibt das Ziel im Blick, so wie in jedem Taktikspiel.
			# Nur ein unsichtbarer Insasse dreht sich nicht.
			# Präzisionswaffen zielen auf den KOPF statt auf die Brust – sonst wäre die Kopftreffer-Regel
			# unspielbar, denn das Standardziel liegt bei 1,0 m über dem Boden, also am Brustbein.
			var ziel := _aim_for(stats)
			agent.facing_override = ready and not riding
			# Wer zum Bekehren unterwegs ist (oder gerade bekehrt hat), schaut die PERSON an und nicht den Zeiger –
			# auch wenn er inzwischen abgewählt ist. Sonst liefe er seitwärts auf sie zu, weil die Maus längst den
			# nächsten Befehl vorbereitet, und stünde bei der Verwandlung mit dem Rücken zu ihr.
			var bekehrt = _persuade_focus(agent)
			if bekehrt != null:
				ziel = bekehrt.global_position + Vector3.UP * 1.0
				agent.facing_override = not riding
			# Unterwegs zum Ablegen einer Ladung: Blick zur Ablegestelle statt zur Maus, sonst liefe er seitwärts hin
			if _lay_orders.has(agent):
				ziel = _lay_orders[agent]["target"]
			elif razor != null and razor.has_order(agent):
				ziel = razor.target_of(agent)
			elif not _pillar_stabs.is_empty():
				# Klinge am Kellerpfeiler (order_pillar_stab): Blick zum Schaft, auch abgewählt – sonst stäche er seitwärts
				var beton := _pillar_stab_aim(agent)
				if beton.is_finite():
					ziel = beton
					agent.facing_override = not riding
			agent.face_point = ziel
			# Der Anschlag neigt sich mit: waagerechte Entfernung gegen Höhenunterschied von der Mündung aus.
			# Ohne das zeigt der Lauf beim Zielen vom Dach auf die Straße geradeaus, und der Laserpunkt des
			# Scharfschützengewehrs läge sichtbar neben der Ziellinie.
			agent.aim_pitch = _aim_pitch(agent, ziel) if agent.facing_override else 0.0
			# Insassen weichen nicht aus: _has_clear_line schickt sie sonst per move_to quer über die Straße
			if can_fire and not riding and not stats["kind"] in INDIRECT_KINDS and not _has_clear_line(gun, agent, ziel):
				can_fire = false  # erst Platz machen, nicht den Vordermann treffen
			# Versus 0.9 (E1) (2026-11-22): R8 – Gewehr-LOCK am Linienziel, JEDES Bild je bereitem Gewehrträger (nicht kurzschließen).
			# EIN REGELWERK (E-R) (2026-11-23): nur mit ≥ 2 Seiten (combat_rules.multi_side) – sonst kein Strahl und keine Kosten
			if combat_rules != null and combat_rules.multi_side and ready and bool(stats.get("precision", false)):
				var lock_ok: bool = combat_rules.rifle_ready(gun, agent, ziel, delta, can_fire)
				can_fire = can_fire and lock_ok
			if charger:
				_update_charge(gun, stats, ziel, delta, ready and not persuader, holding, can_fire)
			elif can_fire:
				_update_firing(gun, stats, ziel, delta)
			elif gun.firing:
				_stop_firing(gun, stats)
	_pa = local_aim
	_pa_squad = _squad
	_charge_sound()
	pt = Probe.lap("combat", "agents", pt)

	_update_projectiles(delta)
	pt = Probe.lap("combat", "projectiles", pt)
	_update_lay_orders(delta)
	_update_charges(delta)
	_update_emp(delta)
	_update_wires(delta)
	_update_fields(delta)
	_update_gas(delta)
	_update_strikes(delta)
	_update_burning(delta)
	_update_pillar_stabs(delta)
	pt = Probe.lap("combat", "updates", pt)
	_drain_blood()   # vorgemerkte Blutspritzer (Ruckler 2026-11-15, siehe _queue_blood)
	Probe.lap("combat", "blood", pt)


## Wen soll dieser Agent gerade anschauen, weil er ihn bekehrt? Das Ziel eines laufenden Auftrags
## (persuade_orders.target_of) oder – für die Dauer der Verwandlung – den, den er eben bekehrt hat. Sonst null.
## Je Bild und Agent gefragt, aber es sind vier Agenten und eine Handvoll Aufträge: nichts, was zählt.
func _persuade_focus(agent) -> Node3D:
	if persuade_orders != null:
		var ziel = persuade_orders.target_of(agent)
		if ziel != null and is_instance_valid(ziel):
			return ziel
	if clone_orders != null:
		var vorbild = clone_orders.target_of(agent)
		if vorbild != null and is_instance_valid(vorbild):
			return vorbild
	if dissolve_orders != null:
		var opfer = dissolve_orders.target_of(agent)
		if opfer != null and is_instance_valid(opfer):
			return opfer
	if _persuade_look.has(agent):
		var blick: Dictionary = _persuade_look[agent]
		var person = blick["target"]
		if Time.get_ticks_msec() < int(blick["until"]) and is_instance_valid(person) and not person.is_dead:
			return person
		_persuade_look.erase(agent)
	return null


## Freie Schusslinie? Steht ein anderer Agent im Weg, sucht der Schütze einen Platz daneben und geht hin
## (nur wenn er nicht gerade einen Laufbefehl ausführt). Solange feuert er nicht.
func _has_clear_line(gun: Gun, agent, aim: Vector3) -> bool:
	if agent.has_method("is_on_script_path") and agent.is_on_script_path():
		# AUF DER KIOSKTREPPE kein Seitschritt: Die Bahn gehört passages.gd, ein move_to käme erst nach der Treppe an (und stellte
		# den Agenten auf Rennen um). Steht ein Kamerad in der Linie, wartet der Schuss.
		gun.stepping_aside = false
		return _blocking_agent(agent.global_position, aim, agent) == null
	if Terrain.above_ground(aim) - Terrain.above_ground(agent.global_position) > 3.0:
		return true  # steiler Schuss nach oben (Drohne, Spinne an der Fassade): Kameraden stehen nicht in der Bahn (am Hang: über dem Boden)
	var walking: bool = not agent.nav_agent.is_navigation_finished()
	var target: Vector3 = agent.nav_agent.target_position
	var ours := gun.stepping_aside and Vector2(target.x - gun.step_spot.x, target.z - gun.step_spot.z).length() < 0.2
	if _blocking_agent(agent.global_position, aim, agent) == null:
		if ours and walking:
			agent.move_to(agent.global_position)  # Bahn schon frei: stehen bleiben
		gun.stepping_aside = false
		return true
	if walking and not ours:
		return false  # läuft gerade zu einem Befehlsziel – dort neu versuchen
	if walking and gun.sidestep_time > 0.0:
		return false  # tritt noch zur Seite
	if gun.retry_time > 0.0:
		return false
	var spot = _sidestep_spot(agent, aim)
	if spot == null:
		if walking:
			agent.move_to(agent.global_position)
		gun.stepping_aside = false
		gun.retry_time = 0.4
		return false
	agent.move_to(spot)
	gun.step_spot = agent.nav_agent.target_position
	gun.stepping_aside = true
	gun.sidestep_time = SIDESTEP_TIMEOUT
	return false


## Nächster Agent (außer shooter) nahe der Linie von from zum Ziel, sonst null.
func _blocking_agent(from: Vector3, aim: Vector3, shooter):
	var best = null
	var best_t := INF
	for other in _side_agents(shooter):   # Multiplayer Stufe 0: die Kameraden = der Trupp des Schützen
		# Insassen eines Autos stehen niemandem im Weg (sie sitzen im Wagen, nicht auf der Straße)
		if other == shooter or other.is_dead or other.in_vehicle != null:
			continue
		var t := _along_line(from, aim, other.global_position)
		if t < best_t:
			best = other
			best_t = t
	return best


## Abstand entlang der Schusslinie from -> aim, wenn point zwischen Schütze und Ziel nahe an der Linie
## steht (waagerecht gemessen), sonst INF. Die HÖHE zählt mit: Schießt ein Agent vom Dach auf die Straße
## hinunter, steht der Kamerad dort unten waagerecht zwar genau in der Linie, die Kugel fliegt aber zwanzig
## Meter über ihm hinweg – ohne diese Prüfung würde der Schütze sinnlos zur Seite treten.
func _along_line(from: Vector3, aim: Vector3, point: Vector3) -> float:
	var dir := Vector3(aim.x - from.x, 0.0, aim.z - from.z)
	var length := dir.length()
	if length < 0.8:
		return INF
	dir /= length
	var rel := Vector3(point.x - from.x, 0.0, point.z - from.z)
	var t := rel.dot(dir)
	if t <= 0.15 or t >= length - 0.4 or (rel - dir * t).length() >= CLEAR_LINE_WIDTH:
		return INF
	var line_y: float = from.y + (aim.y - from.y) * (t / length)  # Höhe der Bahn dort, wo der Kamerad steht
	if line_y < point.y - 0.3 or line_y > point.y + 2.0:
		return INF
	return t


## Platz neben der Schusslinie, von dem aus kein Kamerad im Weg steht: erst quer weg vom Vordermann, kleine
## Schritte zuerst, notfalls schräg vor oder zurück. Der Platz liegt auf dem NavMesh, nicht auf einem anderen
## Agenten und nicht in der Schusslinie eines anderen ausgewählten Agenten. null, wenn nichts passt.
func _sidestep_spot(agent, aim: Vector3):
	var from: Vector3 = agent.global_position
	var dir := Vector3(aim.x - from.x, 0.0, aim.z - from.z).normalized()
	var side := Vector3(-dir.z, 0.0, dir.x)
	var blocker = _blocking_agent(from, aim, agent)
	var away := -1.0 if (blocker.global_position - from).dot(side) > 0.0 else 1.0
	for offset: float in SIDESTEP_OFFSETS:
		for along: float in [0.0, -1.2, 1.2]:
			for side_sign: float in [away, -away]:
				var wanted := from + side * offset * side_sign + dir * along
				var spot: Vector3 = _navigation.closest_point(wanted)
				if Vector2(spot.x - wanted.x, spot.z - wanted.z).length() > 0.5:
					continue  # Wand oder Straßenrand
				if _spot_usable(spot, aim, agent):
					return spot
	return null


func _spot_usable(spot: Vector3, aim: Vector3, agent) -> bool:
	if _blocking_agent(spot, aim, agent) != null:
		return false
	for other in _side_agents(agent):
		if other == agent or other.is_dead or other.in_vehicle != null:
			continue  # Insassen stehen nicht auf der Straße (siehe _blocking_agent)
		if Vector2(other.global_position.x - spot.x, other.global_position.z - spot.z).length() < 1.0:
			return false  # zu eng
		if _pa.has(other) and _along_line(other.global_position, aim, spot) < INF:   # am Abzug desselben Spielers (_process)
			return false  # würde selbst einem Kameraden im Weg stehen
	return true


func _update_firing(gun: Gun, stats: Dictionary, aim: Vector3, delta: float) -> void:
	# BEKEHREN IST KEIN SCHUSS. Agenten kommen mit dem Persuadertron gar nicht mehr hierher (_process), aber
	# npc_combat ruft diese Funktion für JEDEN bewaffneten Passanten – und ein Punk, der einen Persuadertron
	# aufgehoben hat, soll nicht Leute bekehren, die dann einem Punk folgen (persuaded_by gehört dem Spieler).
	# Also nichts: kein Magazin, kein _alarm, keine Fahndungsmeldung. Ebenso der Clone Shield: Er braucht einen
	# Agenten, der sich den Körper überzieht (agent.wear_clone) – ein Punk kann damit nichts anfangen.
	if stats["kind"] in WeaponStats.TOUCH_KINDS:
		if gun.firing:
			_stop_firing(gun, stats)
		return
	var agent = gun.agent
	var muzzle: Vector3 = _vehicle_muzzle(agent, aim) if agent.in_vehicle != null else agent.muzzle_position(stats.get("muzzle", 0.3))
	# Vom Dach oder aus dem Fenster nach unten: über die eigene Kante lehnen, sonst trifft der Schuss das
	# eigene Deck. Aus dem Fahrzeug heraus nicht – dort ist die Mündung ohnehin schon draußen.
	if agent.in_vehicle == null:
		muzzle = lean_out(agent, muzzle, aim)
	# Nicht feuerbereit (leer, lädt nach, überhitzt)? Dann hier raus, BEVOR Flamme oder Lanze laufen: Die
	# beiden richten ihren Schaden vor dem Cooldown-Tor an (siehe unten) und brennten sonst mit leerem Tank
	# weiter. Das Abschalten passiert nur einmal – _stop_firing spielt den Auslauf-Sound, und den will
	# niemand in jedem Bild hören.
	if not _weapon_ready(gun, stats):
		if gun.firing:
			_stop_firing(gun, stats)
		return
	if not gun.firing:
		gun.firing = true
		_play(stats.get("start_sounds", []), muzzle)
	match stats["kind"]:
		"flame":
			_flame(gun, stats, muzzle, aim, delta)
		"lance":
			_lance(gun, stats, muzzle, aim, delta)
	if gun.cooldown > 0.0:
		return
	if not stats.get("auto", true):
		if gun.fired_this_press:
			return
		gun.fired_this_press = true
	# GELEGTE LADUNG IN AGENTENHAND: Der Rechtsklick legt sie DORT ab, wo die Maus zeigt. Der Agent läuft hin
	# (_update_lay_orders), bückt sich und legt sie hin – Magazin, Alarm und Fahndungsmeldung erst dann.
	# Passanten und Gefolgsleute (npc_combat) legen weiter vor ihre Füße bzw. werfen (payload "charge").
	if stats["kind"] in ["explosive", "mine"] and stats.get("payload") != "charge" and _is_agent(agent):
		_order_lay(gun, stats, _lay_aim(aim))
		return
	# RAZOR WIRE IN AGENTENHAND: Rechtsklick = Gang zum Zeiger, der Draht rollt sich dabei ab (razor_wires.gd). Magazin, Alarm und
	# Fahndungsmeldung zählen, sobald der Draht anliegt. Trigger Wire und NPCs spannen weiter sofort (_lay_wire).
	if stats["kind"] == "wire" and stats.get("payload") == "razor" and _is_agent(agent):
		razor.order(gun, stats, _lay_aim(aim))
		return
	# REMOTE EXPLOSIVE (remote_bombs.gd, Nutzer 2026-10-19): Der Agent geht zum Zeiger und heftet sie dort an (Wand, Auto, Objekt,
	# Boden) – Magazin erst beim Anheften, LEISE (kein Alarm, keine Schussmeldung; gesehen = verdächtig). NPCs benutzen sie nicht:
	# Eingesammelte tragen sie nur als Beute.
	if stats["kind"] == "remote":
		if _is_agent(agent) and remote_bombs != null:
			remote_bombs.order_attach(gun, stats)
		return
	_spend_shot(gun, stats)
	gun.cooldown = _shot_cooldown(gun, stats, delta)   # Takt je Sekunde: Versus 0.9 (E1) Nacharbeit; Einzelspieler-Fix (Nutzer freigegeben, 2026-11-22) für alle Agenten
	gun.shot_pending = 0.0
	if stats["kind"] not in ["flame", "lance"]:
		_play(stats.get("sounds", []), muzzle)
	# Angriff auf eine Person melden (Sichtkegel-Zeugen, notoriety) – VOR dem silent-Tor: Den lautlosen Repulsor hört
	# niemand, aber wer hinschaut, sieht ihn.
	_report_attack(agent, stats)
	# "silent" (Repulsor Rifle): kein Fluchtradius und keine Fahndungsmeldung – der Schuss selbst bleibt unbemerkt
	if gun.alarm_timer <= 0.0 and not bool(stats.get("silent", false)):
		gun.alarm_timer = 0.5
		_alarm(agent.global_position, PANIC_RADIUS)
		shots_fired.emit(agent, agent.global_position)

	match stats["kind"]:
		"bullet":
			_bullet(agent, stats, muzzle, aim)
		"laser":
			_laser(agent, stats, muzzle, aim)
		"graviton":
			_graviton(agent, stats, muzzle, aim)
		"mace":
			_mace(agent, stats, muzzle, aim)
		"rocket":
			_rocket(agent, stats, muzzle, aim)
		"grenade":
			_throw(agent, stats, muzzle, aim)
		"explosive":
			if stats.get("payload") == "charge":
				_throw(agent, stats, muzzle, aim)  # NPCs werfen die Ladung zum Ziel
			else:
				_lay_charge(agent, stats, false)
		"mine":
			_lay_charge(agent, stats, true)
		"wire":
			_lay_wire(agent, stats, aim)
		"disrupt":
			_disrupt(agent, stats, muzzle, aim)
		"heal":
			_heal(agent, stats)
		"timebubble":
			bubbles.fire(agent, stats, muzzle, aim)   # Chromotap: Zeitblase am Zielpunkt (time_bubbles.gd)
		"turret":
			_deploy_turret(agent, stats)
		"satellite":
			_call_satellite(agent, stats, aim)
		"stasis":
			_stasis(agent, stats, aim)
		"displace":
			_displace(agent, stats, muzzle, aim)
		"shove":
			_shove(agent, stats, muzzle, aim)


## Einzelspieler-Fix (Nutzer freigegeben, 2026-11-22): Feuertakt je SEKUNDE für JEDEN Agenten in allen Modi. Bisher galt außerhalb
## des Versus cooldown = interval: Der Überhang des Bilds, in dem die Abklingzeit ablief, ging verloren, jeder Takt wurde auf ganze
## Bilder aufgerundet (60 FPS: Minigun 0,060 -> 0,067 s = +11 %, Uzi 0,110 -> 0,117 s = +6 %, Flamer 0,150 -> bis 0,167 s). Jetzt
## zählt der Überhang in den nächsten Takt, höchstens EIN Bild (× Zeitblase, wie die Abklingzeit in _process): Nach Feuerpause,
## Nachladen oder Waffenwechsel entsteht kein Vorrat, keine Salve wird nachgeholt. NPC-Schützen laufen über DENSELBEN Weg
## (npc_combat._update_fighter -> _update_firing mit eigener Gun, ebenso ihre Ladeschüsse und Psycho-Passanten), bleiben aber bei
## genau interval: Ihr Takt ist mit NPC_DAMAGE_FACTOR und Feuerstoß/Pause abgestimmt und gehört nicht zur Freigabe.
## EIN REGELWERK (E-R) (2026-11-23), G7: EIN Weg für alle Modi – der eigene Versus-Zweig (zweite Funktion, Agententest über
## is_player_agent) ist gelöscht; Agenten erkennt _is_agent, die Zeitblase zählt über time_warp wie in _process.
func _shot_cooldown(gun: Gun, stats: Dictionary, delta: float) -> float:
	var interval := float(stats.get("interval", 0.5))
	if not _is_agent(gun.agent):
		return interval
	var step := delta * float(gun.agent.time_warp)
	return interval + clampf(gun.cooldown, -step, 0.0)


## attack_started für einen Schuss aus _update_firing: nur ein Agent des Spielers (NPCs und Gefolge laufen auch hier
## durch, Psycho-Agenten gehorchen nicht – ihr Amoklauf ist kein Angriff „des Spielers“), nur auf eine lebende Person
## unter dem Zeiger, die kein eigener Agent ist (aim_body – dorthin zielen die gewählten Agenten), und je Agent höchstens
## alle ATTACK_REPEAT_MS: Eine Minigun feuert 16-mal je Sekunde, gesehen wird der Angriff einmal.
func _report_attack(agent, stats: Dictionary) -> void:
	if not _is_agent(agent) or is_psycho(agent) or agent == _wild_shooter:
		return
	if String(stats.get("kind", "")) in NOT_ATTACK_KINDS:
		return
	# Selbstschuss (agent_stance): sein Ziel, sonst der Zeiger SEINES Spielers (Multiplayer Stufe 0)
	var victim = auto_victim if auto_victim != null else aim_body(_aim_of(agent))
	if victim == null or _is_agent(victim):
		return
	var now := Time.get_ticks_msec()
	if _attack_ms.has(agent) and now - int(_attack_ms[agent]) < ATTACK_REPEAT_MS:
		return
	_attack_ms[agent] = now
	attack_started.emit(agent, victim)


# ==============================================================================
#  AUFLADEN (stats "charge": Pulslaser, Electron Mace)
# ==============================================================================
## Nutzerwunsch 2026-10-04: „waffen wie laser und electron mace laden beim halten und schießen erst, wenn man loslässt.
## WeaponPowerUp zum laden, WeaponCharged wenn voll aufgeladen ist. Je aufgeladener der Schuss, desto dicker der Strahl.“
## ABLAUF je Agent (_update_charge). NPCs, Fraktionen, Gefolge und Polizeidrohnen entscheiden selbst, ob sie Schnellfeuer geben
## oder aufladen (choose_charge, npc_charge; npc_combat._engage, police_drones._engage) – mit derselben Ladung und denselben Tönen:
##   Taste gedrückt (holding) und Schusslinie frei -> gun.charge wächst in stats["charge"]["time"] Sekunden von 0 auf 1; an der
##     Mündung wächst eine Leuchtkugel, der Ladeton steigt (_charge_sound), bei 1 kommt der Volltreffer-Ton einmal.
##   Taste los -> der Schuss wartet (gun.fire_wait, höchstens PENDING_SHOT_TIME) auf Abklingzeit, Magazin und Schusslinie und
##     geht dann als EIN Schuss los (_fire_charged): Schaden, Strahlbreite und Hitze wachsen linear mit der Ladung.
##   Ein kurzer Klick ist der Schuss mit (fast) leerer Ladung – so schießt die Waffe, wie sie vorher jeden Schuss schoss.
##   Kein Magazin / Nachladen / Überhitzung, Abwählen, Waffenwechsel, Psycho: die Ladung verfällt (_charge_cancel).
const CHARGE_TICK_LEN := 0.1856                  # Länge von weapon_power_up.wav (4092 Samples bei 22050 Hz) bei Tonhöhe 1
const CHARGE_TICK_PITCH := Vector2(0.8, 1.8)     # Tonhöhe des Ladetons: ab CHARGE_SOUND_FROM -> voll
const CHARGE_SOUND_FROM := 0.1                   # darunter bleibt es still – ein kurzer Klick soll nicht vorher piepen
const CHARGE_ORB_RADIUS := Vector2(0.05, 0.3)    # Leuchtkugel an der Mündung: leer -> voll (Meter)
const CHARGED_GAP_MS := 120                      # "voll"-Ton höchstens so oft (vier Agenten laden zugleich)
var _charge_lead := -1.0                         # höchste noch steigende Ladung dieses Bilds (-1 = niemand lädt)
var _charge_lead_pos := Vector3.ZERO             # ... und wo sie geladen wird (dort spielt der Ladeton)
var _charge_tick_ms := 0                         # nächster Ladeton frühestens zu dieser Zeit
var _charged_ms := 0                             # nächster Volltreffer-Ton frühestens zu dieser Zeit


## Ein Bild Aufladen für einen Agenten mit "charge"-Waffe (aufgerufen aus _process statt _update_firing).
## ready: kann handeln (ausgewählt, lebt, Waffe gezogen). holding: Taste gehalten und er ist an der Reihe (Salve oder Einzelschütze).
## can_fire: holding ODER ein wartender Schuss – nach der Prüfung auf freie Schusslinie (der Schütze tritt erst zur Seite).
func _update_charge(gun: Gun, stats: Dictionary, aim: Vector3, delta: float, ready: bool, holding: bool, can_fire: bool) -> void:
	if not ready:
		_charge_cancel(gun)
		gun.fire_wait = 0.0
		if gun.firing:
			_stop_firing(gun, stats)
		return
	var cfg: Dictionary = stats["charge"]
	# Losgelassen: der geladene Schuss wartet auf freie Bahn und Abklingzeit
	if gun.fire_wait > 0.0:
		gun.fire_wait -= delta
		if can_fire and gun.cooldown <= 0.0 and _weapon_ready(gun, stats):
			gun.fire_wait = 0.0
			_fire_charged(gun, stats, aim, delta, gun.fire_charge)
			gun.charge = 0.0
		return
	if holding and can_fire:
		if not _weapon_ready(gun, stats):
			_charge_cancel(gun)   # leer, lädt nach oder überhitzt: Es lässt sich nichts aufladen
			return
		if not gun.charging:
			gun.charging = true
			gun.charge = 0.0
			gun.charged_played = false
		gun.charge = minf(gun.charge + delta / maxf(float(cfg["time"]), 0.1), 1.0)
	elif gun.charging and not holding:
		_charge_cancel(gun)   # Taste noch unten, aber nicht mehr an der Reihe (sollte nicht vorkommen)
	if gun.charging:
		_charge_feedback(gun, stats, _charge_muzzle(gun, stats, aim))   # auch beim Zur-Seite-Treten: die Kugel bleibt an der Mündung
		if net_bus != null:
			_net_charge(gun)   # Multiplayer Stufe 3: CHARGE, 5 Hz


## Der aufgeladene Schuss: dieselbe Kette wie jeder Schuss (_update_firing: Magazin, Hitze, Alarm, Ton, Waffe), nur mit einer
## Kopie der Werte, in der Schaden, Strahlbreite ("width" – Laser) bzw. Blitzdicke ("beam" – Mace) und Hitze mit der Ladung
## gewachsen sind. "charge_level" steuert in _laser/_mace die Effekte (längerer Strahl, größerer Einschlag).
func _fire_charged(gun: Gun, stats: Dictionary, aim: Vector3, delta: float, level: float) -> void:
	var shot := scaled_shot(stats, level)
	_update_firing(gun, shot, aim, delta)
	if gun.firing:
		_stop_firing(gun, shot)   # kein Dauerfeuer: Der nächste Schuss braucht die nächste Ladung


## Kopie der Waffenwerte für einen Schuss mit Ladung level (0..1): Schaden, Strahlbreite ("width" – Laser) bzw. Blitzdicke
## ("beam" – Mace) und Hitze wachsen linear bis zu den Faktoren aus stats["charge"]; "charge_level" steuert in _laser/_mace die
## Effekte. Öffentlich für die Polizeidrohnen, die _laser ohne Gun aufrufen (police_drones._engage).
func scaled_shot(stats: Dictionary, level: float) -> Dictionary:
	var cfg: Dictionary = stats["charge"]
	var shot := stats.duplicate()
	var beam := lerpf(1.0, float(cfg["beam"]), level)
	shot["damage"] = float(stats["damage"]) * lerpf(1.0, float(cfg["damage"]), level)
	if stats.has("width"):
		shot["width"] = float(stats["width"]) * beam
	shot["beam"] = beam
	shot["heat"] = float(stats.get("heat", 0.0)) * lerpf(1.0, float(cfg["heat"]), level)
	shot["charge_level"] = level
	return shot


## Ladung verwerfen, Kugel weg.
func _charge_cancel(gun: Gun) -> void:
	if net_bus != null and gun.charging:
		net_bus.call("charge", gun.agent, 0.0)   # Multiplayer Stufe 3: Ladung abgebrochen
	gun.charging = false
	gun.armed = false
	gun.charge = 0.0
	gun.charged_played = false
	_charge_orb_free(gun)


## ALLE Ladungen verwerfen und die Taste lösen – ohne dass daraus ein Schuss wird. Für Eingabesperre (Zwischensequenz,
## Missionsende: main.set_input_locked) und Pause (mission_hud._open_pause): Dort käme das Loslassen sonst als Feuerbefehl
## durch (ein gehaltener Ladeschuss ginge mitten in der Sequenz los), oder – bei der Pause – nie an: Das Ereignis für das
## Loslassen erreicht ein pausiertes main nicht, trigger bliebe wahr und die Ladung wüchse mit losgelassener Taste weiter.
## player (Multiplayer Stufe 0, auch Befehl CANCEL_TRIGGER): wessen Abzug – ohne Angabe der lokale Spieler (Pause, Sperre).
func cancel_charges(player := 1) -> void:
	var pa := _aim_of_player(player)
	if pa == null:
		return
	pa.trigger = false
	pa.held = false
	pa.single_shooter = null
	if player == Squads.LOCAL_PLAYER:
		clear_hover()   # das Haus unter der Maus ist Anzeige des lokalen Spielers
	var solo := not Squads.is_multi()
	for gun: Gun in _guns.values():
		if not solo and _gun_player(gun) != player:
			continue
		gun.shot_pending = 0.0
		gun.fire_wait = 0.0
		_charge_cancel(gun)


func _charge_orb_free(gun: Gun) -> void:
	if gun.orb != null and is_instance_valid(gun.orb):
		gun.orb.queue_free()
	gun.orb = null


## Rückmeldung während des Ladens: Leuchtkugel an der Mündung (wächst mit der Ladung, voll = weißglühend und pulsierend),
## Meldung an den Ladeton (_charge_sound) und – einmal – der Volltreffer-Ton, sobald die Ladung voll ist.
func _charge_feedback(gun: Gun, stats: Dictionary, muzzle: Vector3) -> void:
	if _materials != null:
		if gun.orb == null or not is_instance_valid(gun.orb):
			var mesh := SphereMesh.new()
			mesh.radius = 0.5
			mesh.height = 1.0
			mesh.radial_segments = 12
			mesh.rings = 6
			var orb := MeshInstance3D.new()
			orb.mesh = mesh
			orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			orb.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
			orb.top_level = true
			add_child(orb)
			gun.orb = orb
		var full: bool = gun.charge >= 1.0
		var color: Color = stats["color"]
		gun.orb.material_override = _materials.emissive(color.lerp(Color.WHITE, 0.55) if full else color, 7.0 if full else 3.0)
		var pulse := 1.0 + (0.12 * sin(Time.get_ticks_msec() * 0.03) if full else 0.0)
		gun.orb.scale = Vector3.ONE * lerpf(CHARGE_ORB_RADIUS.x, CHARGE_ORB_RADIUS.y, gun.charge) * 2.0 * pulse
		gun.orb.global_position = muzzle
	if gun.charge < 1.0:
		if gun.charge >= CHARGE_SOUND_FROM and gun.charge > _charge_lead:
			_charge_lead = gun.charge
			_charge_lead_pos = muzzle
	elif not gun.charged_played:
		gun.charged_played = true
		var now := Time.get_ticks_msec()
		if _sfx != null and now >= _charged_ms:
			_charged_ms = now + CHARGED_GAP_MS
			_sfx.play_file_at(WeaponStats.sound_path("weapon_charged"), muzzle, 0.0, -1.0)


## Wo die Mündung dieses Schützen gerade sitzt (Leuchtkugel): im Fenster des Wagens oder an der Waffe in der Hand.
func _charge_muzzle(gun: Gun, stats: Dictionary, aim: Vector3) -> Vector3:
	var agent = gun.agent
	if agent.in_vehicle != null:
		return _vehicle_muzzle(agent, aim)
	return agent.muzzle_position(float(stats.get("muzzle", 0.3)))


## SELBST ENTSCHEIDEN (Nutzer 2026-10-04: „NPCs und Polizei sollen selbst entscheiden, wie sie schießen“): Mit welcher Ladung geht
## dieser Schütze den nächsten Feuerstoß an? 0 = Schnellfeuer wie bisher, sonst die Ladung (0..1), auf die er wartet, bevor er EINEN
## dicken Schuss loslässt. Für jeden NPC mit "charge"-Waffe (Passanten, Fraktionen, Gefolge: npc_combat._engage) und die
## Polizeidrohnen (police_drones._engage). Die Stellschrauben stehen in config.gd (NPC_CHARGE_*).
##   distance / reach  Abstand zum Ziel und Reichweite: weit weg lohnt der gezielte, dicke Schuss, nah dran ist Schnellfeuer sicherer
##   tough             hartes Ziel (Wagen, Heckenschütze): ein einziger dicker Schuss richtet dort mehr aus als ein Feuerstoß
##   temper            0..1 Charakter des Schützen (einmal gewürfelt, bleibt): Geduldige laden öfter und länger
func choose_charge(stats: Dictionary, distance: float, reach: float, tough: bool, temper: float) -> float:
	if not stats.has("charge"):
		return 0.0
	var far := clampf(inverse_lerp(Config.NPC_CHARGE_NEAR_FRAC, 1.0, distance / maxf(reach, 1.0)), 0.0, 1.0)
	var chance := Config.NPC_CHARGE_BASE + (far - 0.5) * Config.NPC_CHARGE_RANGE_WEIGHT \
		+ (Config.NPC_CHARGE_TOUGH if tough else 0.0) + (temper - 0.5) * Config.NPC_CHARGE_TEMPER
	if randf() >= clampf(chance, 0.0, Config.NPC_CHARGE_MAX_CHANCE):
		return 0.0
	var level := lerpf(Config.NPC_CHARGE_MIN_LEVEL, 1.0, far) + (temper - 0.5) * 0.3 + randf_range(-0.12, 0.12)
	return clampf(level, Config.NPC_CHARGE_MIN_LEVEL, 1.0)


## Ein Bild Aufladen für einen NPC-Schützen (npc_combat._engage). hold = weiter laden; false = JETZT loslassen: Der Schuss geht sofort
## oder gar nicht (anders als ein Agent wartet der NPC nicht auf Abklingzeit und Schusslinie – sein Gefecht prüft beides ohnehin je
## Bild). Gibt true zurück, wenn der Schuss gefallen ist.
func npc_charge(gun: Gun, stats: Dictionary, aim: Vector3, delta: float, hold: bool) -> bool:
	if hold:
		_update_charge(gun, stats, aim, delta, true, true, true)
		return false
	if not gun.charging:
		return false   # die Ladung ist unterwegs verfallen (Nachladen, Überhitzung): kein Schuss aus dem Nichts
	var level := gun.charge
	_charge_cancel(gun)
	if gun.cooldown > 0.0 or not _weapon_ready(gun, stats):
		return false
	_fire_charged(gun, stats, aim, delta, level)
	return true


## Ladeton: weapon_power_up.wav (0,19 s) lückenlos hintereinander, solange jemand lädt, mit der Ladung steigender Tonhöhe.
## EIN Strom für alle Agenten (die höchste Ladung bestimmt die Tonhöhe) – vier Agenten mit vier Strömen wären ein Brei.
## Einmal je Bild nach der Agentenschleife.
func _charge_sound() -> void:
	if _charge_lead >= 0.0 and _sfx != null:
		var now := Time.get_ticks_msec()
		if now >= _charge_tick_ms:
			var t := inverse_lerp(CHARGE_SOUND_FROM, 1.0, _charge_lead)
			var pitch := lerpf(CHARGE_TICK_PITCH.x, CHARGE_TICK_PITCH.y, t)
			_sfx.play_file_at(WeaponStats.sound_path("weapon_power_up"), _charge_lead_pos, 0.0, -2.0, pitch)
			# Vom SOLL-Zeitpunkt weiterzählen, solange der Strom läuft (der Bildtakt verschiebt den Start um bis zu ein Bild –
			# von "jetzt" aus gerechnet bliebe nach jedem Ton eine Lücke), sonst vom jetzigen Bild neu beginnen
			var length := int(CHARGE_TICK_LEN / pitch * 1000.0)
			_charge_tick_ms = (_charge_tick_ms if now - _charge_tick_ms < length else now) + length
	_charge_lead = -1.0


## Schuss aus dem fahrenden Auto: Die Waffe ragt aus dem Seitenfenster in Zielrichtung – dieselbe
## Bildsprache wie beim Streifenwagen (npc_combat.gd, CarGun). Die Mündung liegt außerhalb der Karosserie,
## sonst schlüge der erste Schuss im eigenen Wagen ein.
func _vehicle_muzzle(agent, aim: Vector3) -> Vector3:
	var car = agent.in_vehicle
	if car == null or not is_instance_valid(car.node):
		return agent.global_position + Vector3.UP
	var node: Node3D = car.node
	var right: Vector3 = car.heading.cross(Vector3.UP)
	var side := 1.0 if (aim - node.global_position).dot(right) >= 0.0 else -1.0
	return node.global_position + Vector3.UP * 0.95 + right * side * (car.half_width + 0.35)


## Vorrat dieser Waffe in der Hand dieses Schützen (OHNE das, was schon im Magazin steckt). -1 heißt
## unbegrenzt: Waffen ohne "ammo" in der Tabelle und Schützen ohne Munitionsbuch – der Streifenwagen feuert
## über _bullet und hat keins.
func _ammo_left(gun: Gun, stats: Dictionary) -> int:
	var full: int = int(stats.get("ammo", 0))
	if full <= 0:
		return -1
	var shooter = gun.agent
	if shooter == null or not is_instance_valid(shooter) or shooter.get("ammo") == null:
		return -1
	return int(shooter.ammo.get(_ammo_key(gun), full))


## Unter welchem Schlüssel steht die Munition? Die Waffen-ID des Guns, und solange die noch leer ist
## (erster Frame nach dem Aufbau) die Waffe der Figur.
func _ammo_key(gun: Gun) -> String:
	return gun.weapon_id if gun.weapon_id != "" else String(gun.agent.get("weapon_name"))


## Hitze abbauen, solange NICHT gefeuert wird. Läuft jeden Frame – deshalb steht der Aufruf bei den
## Gun-Timern und nicht in _update_firing. Öffentlich, weil die Passanten ihren eigenen Takt haben
## (npc_combat._update_fighter).
func cool_gun(gun: Gun, delta: float) -> void:
	if gun.heat <= 0.0 or gun.firing:
		return   # wer feuert, kühlt nicht ab – sonst hielte sich keine Waffe je die Waage
	gun.heat = maxf(gun.heat - Config.WEAPON_HEAT_COOL * delta, 0.0)
	if gun.overheated and gun.heat <= Config.WEAPON_HEAT_READY:
		gun.overheated = false


## Ist die Waffe feuerbereit? Hier stecken Magazin, Nachladen und Überhitzung – und nur hier.
## Reihenfolge: überhitzt schlägt alles (die Waffe glüht, da hilft kein volles Magazin), dann das laufende
## Nachladen, dann das leere Magazin.
##
## AGENTEN LAUFEN WIRKLICH LEER, PASSANTEN NICHT. Ist der Vorrat eines Agenten aufgebraucht, schweigt die
## Waffe, bis er eine neue aufhebt – für ihn ist Munition eine Entscheidung. Ein Punk, dem im Gefecht die
## Munition ausgeht und der dann dasteht, sähe dagegen kaputt aus, und nach einer Viertelstunde wäre die
## ganze Stadt still: Er bekommt am Ende jedes Nachladens ein volles Magazin.
func _weapon_ready(gun: Gun, stats: Dictionary) -> bool:
	if gun.overheated:
		return false
	var size: int = int(stats.get("mag", 0))
	if size <= 0:
		return true  # Waffe ohne Magazin: unverändert
	var now := Time.get_ticks_msec()
	if gun.reload_ms > 0:
		if now < gun.reload_ms:
			return false
		gun.reload_ms = 0
		gun.mag_left = _take_from_reserve(gun, stats, size)
		return gun.mag_left > 0
	if gun.mag_left < 0:
		gun.mag_left = _take_from_reserve(gun, stats, size)  # erstes Magazin
	if gun.mag_left > 0:
		return true
	if _ammo_left(gun, stats) == 0 and _is_agent(gun.agent):
		return false  # Vorrat leer: Der Agent muss sich Nachschub besorgen
	# ARMS-Modifikation (agent_mods.gd): kürzere Nachladezeit nur für Agenten des Spielers – alle anderen ×1,0
	gun.reload_ms = now + int(float(stats.get("reload", 2.0)) * 1000.0 * (float(gun.agent.reload_mult) if _is_agent(gun.agent) else 1.0))
	return false


## Magazin aus dem Vorrat füllen und den Vorrat entsprechend kürzen. Passanten haben einen unerschöpflichen
## Vorrat (siehe _weapon_ready), bekommen also immer ein volles Magazin.
func _take_from_reserve(gun: Gun, stats: Dictionary, size: int) -> int:
	var reserve := _ammo_left(gun, stats)
	if reserve < 0 or not _is_agent(gun.agent):
		return size
	var taken: int = mini(size, reserve)
	gun.agent.ammo[_ammo_key(gun)] = reserve - taken
	ammo_changed.emit(gun.agent, _ammo_key(gun), reserve - taken)
	return taken


## Ein Schuss ist gefallen: Magazin leeren, Hitze aufnehmen. Die EINE Stelle, an der gezählt wird – sie
## läuft für jede Waffe und jeden Schützen, und bei Dauerwaffen (Flammenwerfer, Plasmalanze) je Feuertakt.
func _spend_shot(gun: Gun, stats: Dictionary) -> void:
	if int(stats.get("mag", 0)) > 0:
		gun.mag_left = maxi(gun.mag_left - 1, 0)
	# ARMS-Modifikation: die Waffe des Agenten heizt langsamer auf (Faktor 1,0 ohne Modifikation und für NPCs)
	var heat: float = float(stats.get("heat", 0.0)) * (float(gun.agent.heat_mult) if _is_agent(gun.agent) else 1.0)
	if heat > 0.0:
		gun.heat = minf(gun.heat + heat, 1.0)
		if gun.heat >= 1.0:
			gun.overheated = true
	ammo_changed.emit(gun.agent, _ammo_key(gun), _ammo_left(gun, stats))


## Gehört diese Figur zum Trupp des Spielers? (Nur für die Munition – Gefolgsleute laden nach wie
## Passanten, ihre Waffe gehört ihnen und nicht dem Spieler.)
func _is_agent(shooter) -> bool:
	return shooter != null and is_instance_valid(shooter) and shooter.has_method("set_disguised")


## Ein Agent ist tot und sein Inventar fällt gleich heraus (weapon_drops.spill): Was noch im Magazin der Waffe in der Hand steckt,
## zurück in den Vorrat – sonst fiele z. B. die letzte High Explosive (Magazin 1, beim Rechtsklick schon aus dem Vorrat genommen) als
## leere Hülle heraus und würde nie scharf. Passanten führen kein Magazinbuch (_take_from_reserve), für sie bleibt alles, wie es ist.
func return_magazine(person) -> void:
	var gun: Gun = _guns.get(person)
	if gun == null or gun.mag_left <= 0 or not _is_agent(person) or gun.weapon_id != String(person.get("weapon_name")):
		return
	var reserve := _ammo_left(gun, WeaponStats.of(gun.weapon_id))
	if reserve >= 0:
		person.ammo[_ammo_key(gun)] = reserve + gun.mag_left
	gun.mag_left = 0


## Zustand der Waffe eines Agenten für die Anzeige (agent_panel.gd). Ohne Gun (noch nie gefeuert) werden
## volle Werte gemeldet, sonst stünde beim Spielstart überall "0".
func weapon_state(agent) -> Dictionary:
	var stats := WeaponStats.of(agent.weapon_name)
	var gun: Gun = _guns.get(agent)
	var size: int = int(stats.get("mag", 0))
	var reserve: int = int(agent.ammo.get(agent.weapon_name, int(stats.get("ammo", 0))))
	# Remote Explosive: Haftet eine eigene Bombe scharf, zeigt die Kachel „ARMED“ (der nächste Rechtsklick zündet)
	var armed_bomb: bool = remote_bombs != null and String(stats.get("kind", "")) == "remote" \
		and String(agent.weapon_name) != "" and bool(remote_bombs.has_armed(agent))
	if gun == null:
		return {"mag": size, "mag_size": size, "reserve": reserve, "heat": 0.0,
			"reloading": 0.0, "overheated": false, "armed_bomb": armed_bomb}
	var reloading := 0.0
	if gun.reload_ms > 0:
		reloading = maxf(float(gun.reload_ms - Time.get_ticks_msec()) / 1000.0, 0.0)
	return {"mag": maxi(gun.mag_left, 0), "mag_size": size, "reserve": reserve, "heat": gun.heat,
		"reloading": reloading, "overheated": gun.overheated, "armed_bomb": armed_bomb}


## ZIELFERNROHR (2026-11-25), Vertrag §8.2: Rest bis zum nächsten Schuss dieses Agenten in Sekunden (Repetier-Bogen im Okular),
## 0 ohne Gun (noch nie gefeuert)
func gun_cooldown(agent) -> float:
	var gun: Gun = _guns.get(agent)
	return maxf(gun.cooldown, 0.0) if gun != null else 0.0


## ZIELFERNROHR (2026-11-25), Vertrag §8.2: dieselbe Mündung wie der Schuss (_update_firing: muzzle_position, aus dem Wagen
## _vehicle_muzzle, sonst über die eigene Kante gelehnt – lean_out) zum Zielpunkt des Spielers dieses Agenten. Öffentliche Hülle für
## Anzeigen (Entfernung, IN RANGE, Durchschlag-Marken im Fernrohr). Vector3.ZERO ohne gültigen Agenten.
func muzzle_point(agent) -> Vector3:
	if agent == null or not is_instance_valid(agent) or not agent.has_method("muzzle_position"):
		return Vector3.ZERO
	var stats := WeaponStats.of(String(agent.weapon_name))
	var aim := aim_point(bool(stats.get("precision", false)), _aim_of(agent))
	if agent.in_vehicle != null:
		return _vehicle_muzzle(agent, aim)
	return lean_out(agent, agent.muzzle_position(float(stats.get("muzzle", 0.3))), aim)


## ZIELFERNROHR (2026-11-25), Vertrag §6/§8.2: schaut dieser Agent gerade durchs Fernrohr? (Meta sw2_scope: beim Einzelspieler und Host
## von combat gepflegt, beim Mitspieler aus dem Visier-Bit des Hosts – auf allen Rechnern gleich)
func is_scoping(agent) -> bool:
	return agent != null and is_instance_valid(agent) and agent.has_meta(&"sw2_scope") and bool(agent.get_meta(&"sw2_scope"))


## ZIELFERNROHR (2026-11-25): Meta sw2_scope auf on stellen, nur bei Änderung (Agentenschleife in _process). true = Meta steht jetzt.
func _scope_mark(agent, on: bool) -> bool:
	var was: bool = agent.has_meta(&"sw2_scope") and bool(agent.get_meta(&"sw2_scope"))
	if was != on:
		agent.set_meta(&"sw2_scope", on)
	return on


func _stop_firing(gun: Gun, stats: Dictionary) -> void:
	if net_bus != null and gun.firing and (stats.get("kind") == "flame" or stats.get("kind") == "lance"):
		gun.net_ms = 0
		net_bus.call("beam", gun.agent, _net_weapon(gun.agent, stats), false, Vector3.ZERO)   # Multiplayer Stufe 3: Strahl aus
	gun.firing = false
	var pos: Vector3 = gun.agent.global_position
	_play(stats.get("stop_sounds", []), pos)
	if gun.flame != null:
		gun.flame.emitting = false
	if gun.lance != null:
		# Plasmalanze: der Schlauch fällt kurz zur Achse zusammen (plasma_lances.release, setzt gun.lance auf null)
		if lances != null:
			lances.release(gun)
		elif is_instance_valid(gun.lance):
			gun.lance.queue_free()
		gun.lance = null


# ==============================================================================
#  SCHUSSWAFFEN
# ==============================================================================

## Projektil ohne Flugzeit (Uzi, Minigun, Gewehr): Leuchtspur, Einschlag, Schaden.
## DURCHSCHLAG (stats "pierce", Wunsch 2026-10-04: Long Range Rifle): Der Weg einer Kugel, die bis zu `pierce` FIGUREN durchschlägt.
## Liste der Treffer von vorn nach hinten: Jeder Eintrag ist ein _trace-Ergebnis; alle bis auf den letzten sind Figuren (die Kugel
## geht durch sie hindurch), der letzte ist, wo die Kugel endet – die Figur Nr. `pierce`, eine Wand, ein Auto, ein Objekt, eine
## Drohne oder die Reichweite. pierce 1 ist genau ein gewöhnlicher _trace. Eine Quelle für Schuss (_bullet) UND Laservisier.
func _pierce_trace(from: Vector3, dir: Vector3, reach: float, shooter, pierce: int) -> Array[Dictionary]:
	var hits: Array[Dictionary] = []
	var skip: Array = []
	while true:
		var hit := _trace(from, dir, reach, shooter, false, [], 0, skip)
		hits.append(hit)
		if hit["walker"] == null or hits.size() >= pierce:
			break
		skip.append(hit["walker"])
	return hits


## Für das Laservisier (laser_sight.gd): wen träfe ein Schuss mit dieser Waffe aus der Mündung entlang dir? Dieselbe Rechnung wie
## der Schuss (ohne Streuung). Öffentlich, damit Visier und Schuss nie auseinanderlaufen.
## Versus 0.9 (E1) (2026-11-22): N4 – im Mehrspieler (net_bus/net_puppet) fängt das Visier keine verborgenen Figuren (Meta net_fog);
## Schuss und LOCK (_pierce_trace/_shot_trace) bleiben ungefiltert.
func pierce_preview(from: Vector3, dir: Vector3, reach: float, shooter, stats: Dictionary) -> Array[Dictionary]:
	if net_bus != null or net_puppet: return _vs_preview(from, dir, reach, shooter, int(stats.get("pierce", 1)))
	return _pierce_trace(from, dir, reach, shooter, int(stats.get("pierce", 1)))


## SCHÜSSE UM SCHWARZE LÖCHER (Wunsch 2026-10-05: „Das schwarze Loch soll auch Schüsse ablenken.“). Der Weg eines Schusses wie
## _pierce_trace (pierce 1 = ein gewöhnlicher _trace), aber um die Löcher geknickt: holes.bend_path liefert die Knicke der geraden
## Linie, hier wird Abschnitt für Abschnitt mit _trace verfolgt (Mündung -> Knick, Knick -> nächster Knick, letzter Knick -> Rest der
## Reichweite). Was vor einem Knick getroffen wird, beendet den Schuss dort. _trace selbst bleibt gerade: Es dient auch Sichtlinien,
## dem Mauszielen, der Prüfung auf freie Schussbahn und dem Laservisier – das sind Blicke, keine Schüsse.
## Ohne Loch genau _pierce_trace, ohne jede zusätzliche Anlage (das läuft für jeden Schuss im Spiel, auch NPC-Feuer). Mit Knick trägt
## JEDER Treffer "from" und "dir" seines Abschnitts – Trefferzone und Schadensrichtung gehören zur Richtung, in der die Kugel ankam
## (der Schwachpunkt der Spinne oben hängt daran). Der letzte trägt außerdem "path" (Mündung, Knicke, Ende: Leuchtspur und Strahl je
## Abschnitt) und, wenn der Schuss im Schatten endet, "swallowed": kein Treffer, kein Einschlag (Aufrufer: holes.swallowed_at).
func _shot_trace_open(from: Vector3, dir: Vector3, reach: float, shooter, pierce := 1) -> Array[Dictionary]:
	if holes == null or not holes.has_holes():
		return _pierce_trace(from, dir, reach, shooter, pierce)
	var bends: Array[Dictionary] = holes.bend_path(from, dir, reach)
	if bends.is_empty():
		return _pierce_trace(from, dir, reach, shooter, pierce)
	var hits: Array[Dictionary] = []
	var skip: Array = []
	var path := PackedVector3Array([from])
	var start := from
	var heading := dir
	var left := reach
	for i in bends.size() + 1:
		var last := i == bends.size()
		var length := left if last else start.distance_to(bends[i]["at"])
		# Hinter einem Knick beginnt der Abschnitt einen Körperradius VOR dem Knickpunkt: Wer dicht neben dem Knick auf dessen
		# Außenseite steht, läge sonst hinter dem Ende des einen und vor dem Anfang des anderen Abschnitts – die Leuchtspur ginge
		# durch ihn hindurch, ohne zu treffen. Liegt dort etwas anderes (Wand, Wagen), zählt wie bisher erst ab dem Knick.
		var lead := 0.0 if i == 0 else DOWN_RADIUS
		while true:
			var hit := _trace(start - heading * lead, heading, length + lead, shooter, false, [], 0, skip)
			if lead > 0.0 and float(hit["distance"]) < lead:
				if hit["walker"] != null:
					hit["point"] = start   # die Spur endet am Knick, nicht ein Stück zurück
				else:
					hit = _trace(start, heading, length, shooter, false, [], 0, skip)
			hit["from"] = start
			hit["dir"] = heading
			if hit["walker"] != null and hits.size() + 1 < pierce:
				hits.append(hit)   # Durchschlag: weiter auf demselben Abschnitt
				skip.append(hit["walker"])
				continue
			if hit["hit"] or last:
				if lead == 0.0 or not (hit["point"] as Vector3).is_equal_approx(start):
					path.append(hit["point"])   # am Knick getroffen: kein Abschnitt der Länge 0 (der Laserkegel bliebe leer)
				hit["path"] = path
				hits.append(hit)
				return hits
			break   # Abschnitt frei: weiter ab dem Knick
		var bend: Dictionary = bends[i]
		var at: Vector3 = bend["at"]
		path.append(at)
		if bend["swallow"]:
			# Im Schatten verschwunden: ein Fehlschuss, der am Rand des Schattens endet (wie _trace ohne Treffer)
			hits.append({"point": at, "distance": length, "normal": -heading, "walker": null, "car": null, "prop": null,
				"drone": null, "charge": null, "shape": -1, "struct": null, "hit": false, "spider": null, "spider_part": "",
				"from": start, "dir": heading, "path": path, "swallowed": true})
			return hits
		left -= length
		start = at
		heading = bend["dir"]
	return hits


## Ein Strahl ohne Durchschlag (Laser, Plasmalanze, Repulsor, Geschütz): der eine Treffer von _shot_trace. Ohne Loch genau der
## alte _trace-Aufruf – die Lanze fragt 60-mal je Sekunde, Drohnen und Spinnenkapseln feuern Salven, da soll ohne Loch kein
## Array entstehen.
func _shot_hit(from: Vector3, dir: Vector3, reach: float, shooter) -> Dictionary:
	if (holes == null or not holes.has_holes()) and (domes == null or not domes.has_domes()):
		return _trace(from, dir, reach, shooter)
	var hits := _shot_trace(from, dir, reach, shooter)
	return hits[hits.size() - 1]


## DER SCHUSSWEG (Schwarze Löcher UND Schutzkuppeln). Ohne Kuppel genau _shot_trace_open (Löcher knicken, sonst gerade).
## SCHUTZKUPPELN (domes.gd, Displacertron): Gerät der Strahl von AUSSEN in eine Kuppel, wird er an ihrer Haut gespiegelt und läuft
## als neuer Abschnitt weiter (höchstens Domes.MAX_BOUNCES Mal) – die Leuchtspur knickt dort (Treffer tragen "path", "from" und
## "dir" wie beim Schwarzen Loch), und was hinter dem Knick getroffen wird, nimmt den Schaden. Beginnt der Strahl INNEN, fliegt er
## ungehindert hinaus (domes.entry kennt nur Eintritte). Figuren, die ein durchschlagender Strahl vor der Kuppel traf, bleiben getroffen.
func _shot_trace(from: Vector3, dir: Vector3, reach: float, shooter, pierce := 1) -> Array[Dictionary]:
	if domes == null or not domes.has_domes():
		return _shot_trace_open(from, dir, reach, shooter, pierce)
	var hits: Array[Dictionary] = []
	var path := PackedVector3Array([from])
	var start := from
	var heading := dir
	var left := reach
	var bounced := false
	for bounce in Domes.MAX_BOUNCES + 1:
		var entry: Dictionary = domes.entry(start, heading, left) if bounce < Domes.MAX_BOUNCES else {}
		var length := left if entry.is_empty() else float(entry["distance"])
		var section := _shot_trace_open(start, heading, maxf(length, 0.05), shooter, maxi(pierce - hits.size(), 1))
		var last: Dictionary = section[section.size() - 1]
		for strike: Dictionary in section:
			if not strike.has("from"):
				strike["from"] = start
				strike["dir"] = heading
		var sub_path := PackedVector3Array()
		if last.has("path"):
			sub_path = last["path"]
		if entry.is_empty() or bool(last["hit"]) or last.has("swallowed"):
			# Der Schuss endet in diesem Abschnitt (Treffer, Reichweite, Schatten)
			if bounced:
				if sub_path.size() > 1:
					for k in range(1, sub_path.size()):
						path.append(sub_path[k])
				else:
					path.append(last["point"])
				last["path"] = path
			hits.append_array(section)
			return hits
		# Von der Kuppel zurückgeworfen: Durchschlagene bleiben getroffen, der Strahl geht gespiegelt weiter
		for k in section.size() - 1:
			hits.append(section[k])
		if sub_path.size() > 2:
			for k in range(1, sub_path.size() - 1):
				path.append(sub_path[k])
		var at: Vector3 = entry["at"]
		var normal: Vector3 = entry["normal"]
		path.append(at)
		domes.ripple(entry["dome"], at)
		heading = Domes.reflect(heading, normal)
		start = at + normal * 0.08
		left = maxf(left - length, 0.0)
		bounced = true
	return hits


## Dosen anstoßen (_push_cans) und Leichen/Ragdolls treffen (gore.shoot) entlang des Schusswegs: eine Gerade von der Mündung, oder
## Abschnitt für Abschnitt, wenn ein Schwarzes Loch den Schuss geknickt hat (_shot_trace "path"). gore trifft nur den ERSTEN Körper.
func _shot_through(muzzle: Vector3, dir: Vector3, hit: Dictionary, damage: float) -> void:
	if not hit.has("path"):
		_push_cans(muzzle, dir, float(hit["distance"]))
		if gore != null:
			gore.shoot(muzzle, dir, float(hit["distance"]), damage)
		return
	var points: PackedVector3Array = hit["path"]
	var body_hit := gore == null
	for k in points.size() - 1:
		var length := points[k].distance_to(points[k + 1])
		if length < 0.001:
			continue
		var seg := (points[k + 1] - points[k]) / length
		_push_cans(points[k], seg, length)
		if not body_hit:
			body_hit = gore.shoot(points[k], seg, length, damage)


## Leuchtspur (und Matrix-Spur, wake > 0) entlang des Schusswegs: eine Gerade, oder je Abschnitt eine, wenn ein Schwarzes Loch den
## Schuss geknickt hat – der Knick ist so im Bild zu sehen.
func _shot_tracer(muzzle: Vector3, hit: Dictionary, color: Color, width: float, life: float, brightness: float, wake: float) -> void:
	if not hit.has("path"):
		Fx.tracer(self, muzzle, hit["point"], color, width, life, brightness)
		if wake > 0.0:
			Fx.bullet_wake(self, muzzle, hit["point"], 1.2, 0.022 * wake)
		return
	var points: PackedVector3Array = hit["path"]
	for k in points.size() - 1:
		Fx.tracer(self, points[k], points[k + 1], color, width, life, brightness)
		if wake > 0.0:
			Fx.bullet_wake(self, points[k], points[k + 1], 1.2, 0.022 * wake)


## Energiestrahl (Fx.beam) entlang des Schusswegs, je Abschnitt einer. Die weiteren Abschnitte hängen am ersten (parent), wer den
## ersten freigibt, nimmt sie mit (Cerberus-Turm). Die Plasmalanze nutzt das seit 2026-10-19 nicht mehr (plasma_lances.gd).
func _shot_beam(parent: Node3D, muzzle: Vector3, hit: Dictionary, color: Color, width: float, life: float) -> MeshInstance3D:
	if not hit.has("path"):
		return Fx.beam(parent, muzzle, hit["point"], color, width, life)
	var points: PackedVector3Array = hit["path"]
	var first := Fx.beam(parent, points[0], points[1], color, width, life)
	for k in range(1, points.size() - 1):
		Fx.beam(first, points[k], points[k + 1], color, width, life)
	return first


func _bullet(agent, stats: Dictionary, muzzle: Vector3, aim: Vector3) -> void:
	var dir: Vector3 = _aimed_dir(agent, stats, (aim - muzzle).normalized()) if combat_rules == null else combat_rules.aimed_dir(agent, stats, (aim - muzzle).normalized())   # EIN REGELWERK (E-R) (2026-11-23): R3 – ohne zweite Seite GENAU _aimed_dir
	# Die Kugel endet im LETZTEN Treffer; bei Durchschlag (stats "pierce") liegen davor die durchschlagenen Figuren. Schwarze
	# Löcher knicken den Weg (_shot_trace, Wunsch 2026-10-05) – ohne Loch ist das genau _pierce_trace.
	var hits := _shot_trace(muzzle, dir, WeaponStats.range_with_height(stats, muzzle, aim), agent, int(stats.get("pierce", 1)))
	var hit: Dictionary = hits[hits.size() - 1]
	_show_bullet(muzzle, hit, stats, aim - muzzle, agent)   # Leuchtspur + Mündungsfeuer (Multiplayer Stufe 3: auch beim Mitspieler); ZIELFERNROHR: Schütze
	var strongest := 0.0
	var weapon := _weapon_of(agent)   # Faktor für Kellerpfeiler (_apply_hit)
	for strike: Dictionary in hits:
		var schaden: float = stats["damage"]
		# Um ein Schwarzes Loch geknickt: Zone und Wucht aus dem Abschnitt, auf dem die Kugel ankam (_shot_trace "from"/"dir")
		var strike_from: Vector3 = strike.get("from", muzzle)
		var strike_dir: Vector3 = strike.get("dir", dir)
		# Präzisionswaffe in Agentenhand: Die Trefferzone entscheidet. Kopf tötet sofort, Brust halbiert,
		# Unterkörper viertelt – das ist die Stärke der Waffe und der Grund, warum man mit ihr zielt statt hält.
		# Bei Durchschlag gilt das für JEDE getroffene Figur nach ihrer eigenen Zone.
		if strike["walker"] != null and bool(stats.get("precision", false)) and _is_agent_shooter(agent):
			match _hit_zone(strike["walker"], strike_from, strike_dir):
				"kopf":
					schaden = maxf(schaden, float(strike["walker"].max_health) + 1000.0)  # sofort tot, egal wie zäh
				"brust":
					schaden *= ZONE_CHEST_FACTOR
				_:
					schaden *= ZONE_LOW_FACTOR
			# Versus 0.9 (E1) (2026-11-22): R2 – auf feindliche Agenten Zone absolut 60/40/20 × Durchschlag PIERCE[k].
			# EIN REGELWERK (E-R) (2026-11-23): Paarregel in jedem Spiel – ohne zweite Seite bleibt der Kopfschuss Sofort-Tod
			if combat_rules != null and combat_rules.pair(agent, strike["walker"]): schaden = combat_rules.rifle_hit(_hit_zone(strike["walker"], strike_from, strike_dir), hits, strike["walker"])
		strongest = maxf(strongest, schaden)
		# false: KEIN eigener Treffer-Effekt von Auto/Objekt/Struktur – den Einschlag zeigt _bullet_impact (sonst doppelt)
		_apply_hit(strike, schaden, strike_dir, stats.get("knock", false), agent, float(stats.get("car_factor", 1.0)), false, weapon)
		_bullet_push(strike, strike_dir, schaden)
	_shot_through(muzzle, dir, hit, strongest)  # Dosen, Leichen und Ragdolls im Schussweg
	if hit.has("swallowed"):
		holes.swallowed_at(hit["point"])   # im Schatten verschwunden: kein Einschlag, kein Querschläger
		if net_bus != null:
			_net_bullet_shot(agent, stats, muzzle, hit, -1)   # Multiplayer Stufe 3: SHOT ohne Einschlag
		return
	var impact := _bullet_impact(hit, hit.get("dir", dir), float(stats["damage"]))
	if net_bus != null:
		_net_bullet_shot(agent, stats, muzzle, hit, impact)   # Multiplayer Stufe 3: EIN SHOT je Kugel


## Bild eines Kugelschusses (Multiplayer Stufe 3, 2026-11-18: aus _bullet gezogen, Host und Mitspieler rufen es; Reihenfolge wie
## vorher): Leuchtspur je Abschnitt, MATRIX-SPUR (stats "wake": die Luft entlang der Bahn wirft Wellen), Mündungsfeuer entlang des
## LAUFS (barrel = Zielrichtung ohne Streuung), das Licht etwas davor, damit es den Boden vor dem Schützen anstrahlt.
## ZIELFERNROHR (2026-11-25), Vertrag §4.5/§6: shooter (Host: der Agent aus _bullet, Mitspieler: _net_node aus SHOT). Ist er der EIGENE
## Visier-Schütze (scope_agent, nur auf diesem Rechner), entfallen Leuchtspur, Matrix-Spur und Mündungsfeuer – auf 10× wären sie ein
## Balken quer durchs Bild; das Licht (Fx.flash) bleibt, dafür meldet scope_shot den Weg (Blüte, Kugelspur von hinten, Rückstoß).
## Alle anderen Rechner und Ansichten zeigen den Schuss wie bisher.
func _show_bullet(muzzle: Vector3, hit: Dictionary, stats: Dictionary, barrel: Vector3, shooter = null) -> void:
	var color: Color = stats["color"]
	var own_scope: bool = shooter != null and scope_agent != null and is_instance_valid(scope_agent) and shooter == scope_agent
	if not own_scope:
		_shot_tracer(muzzle, hit, color, stats.get("width", 0.04), stats.get("trail", 0.06), 5.0, float(stats.get("wake", 0.0)))
		Fx.muzzle_flash(self, muzzle, barrel, color, float(stats.get("flash", 0.5)))
	Fx.flash(self, muzzle + barrel.normalized() * 0.3, color, 5.0, 5.0, 0.08)
	if own_scope:
		var path: PackedVector3Array = hit["path"] if hit.has("path") else PackedVector3Array([muzzle, Vector3(hit["point"])])
		scope_shot.emit(muzzle, path, stats)


## EINSCHLAG EINER KUGEL (Nutzer 2026-10-07: „bei uzi und maschine gun ist der effekt wenn die kugel auf etwas trifft echt hässlich“).
## Hier wird nur entschieden, WAS getroffen wurde; das Bild baut impacts.gd je Material (Stein, Metall, Glas, Wasser, Erde, Holz –
## siehe dort). Vorher kamen überall dieselben Funken in der Farbe der Leuchtspur, auch bei Fehlschüssen mitten in der Luft.
## Kein Einschlag bei: Fehlschuss ins Leere, Figur (Blut: _apply_hit/_bleed), Drohne und Spinne (eigenes Trefferbild in
## police_drones/spiders), Ladung (explodiert), oberer Wandhälfte einer Etage (unsichtbar – er hinge mitten im Raum).
## Einschusslöcher nur auf festen Flächen (_hit_surface: Wände, Boden), nie auf Autos, Objekten oder Strukturen: Eine Minigun setzte
## dort früher 16 Löcher je Sekunde auf dieselbe Fläche, und was sich bewegt oder einstürzt, nähme das Loch nicht mit.
## Multiplayer Stufe 3 (2026-11-18): aufgeteilt in die LOGIK _impact_kind (Scheibe, Wasser, Material) und das BILD _show_impact,
## das auch der Mitspieler ruft. Reihenfolge und das randf des Querschlägers bleiben wie vorher. Rückgabe für den SHOT-Haken:
## -1 = kein Einschlag, sonst Impacts-Code | 256 (Loch) | 512 (Querschläger-Ton gespielt); die Normale steht in _imp_normal.
func _bullet_impact(hit: Dictionary, dir: Vector3, damage: float) -> int:
	var kind := _impact_kind(hit, dir, damage)
	if kind < 0:
		return -1
	var surface := kind & 255
	var rico := _show_impact(hit["point"], _imp_normal, dir, surface, (kind & 256) != 0, -1)
	return kind | (512 if rico else 0)


## LOGIK des Einschlags: was getroffen wurde (Material, Loch), Scheibe springt (_hit_glass), Wellenring im Wasser (_splash).
## -1 = kein Einschlag, sonst Impacts-Code | 256 (Loch); die (am Wagen/Objekt umgerechnete) Normale steht danach in _imp_normal.
func _impact_kind(hit: Dictionary, dir: Vector3, damage: float) -> int:
	if (not hit["hit"] or hit["walker"] != null or hit.get("drone") != null or hit.get("spider") != null
			or hit.get("charge") != null):
		return -1
	var point: Vector3 = hit["point"]
	var normal: Vector3 = hit["normal"]
	var surface := -1
	var hole := false
	if _hit_surface(hit):
		if _splash(point, 0.9):
			surface = Impacts.WATER          # dazu der Wellenring
		elif _hit_glass(hit, damage):
			surface = Impacts.GLASS          # Riss bzw. Zerspringen zeigt destruction.hit_glass
		else:
			surface = Impacts.STONE          # am Boden mit Rasen/Erde macht impacts daraus ERDE (ohne Loch)
			# Kellerpfeiler: Splitter und Staub ja, Loch nein – sein Bild wird bei jedem Zustandswechsel neu gebaut, ein Loch
			# hinge danach in der Luft über dem Stumpf
			hole = not _is_pillar(hit)
	elif hit["car"] != null:
		surface = Impacts.METAL
		normal = _car_normal(hit["car"], point, dir)
	elif hit.get("prop") != null:
		surface = _prop_surface(hit["prop"])
		normal = _prop_normal(hit, dir)
	elif hit.get("struct") != null:
		# Eine Scheibe in der getroffenen Fläche springt trotzdem: Glas hängt am Gebäude, nicht an der Struktur
		surface = Impacts.GLASS if _hit_glass(hit, damage) else _struct_surface(hit["struct"])
	if surface < 0:
		return -1
	_imp_normal = normal
	return surface | (256 if hole else 0)


## BILD des Einschlags (impacts.gd je Material) und – bei Stein und Metall – der Querschläger-Ton. ricochet: -1 = hier würfeln
## (Host/Einzelspieler, dasselbe randf wie vorher), 0/1 = Ergebnis des Hosts (Mitspieler, SHOT-Bit 16). true = Ton gespielt.
func _show_impact(point: Vector3, normal: Vector3, dir: Vector3, surface: int, hole: bool, ricochet: int) -> bool:
	impacts.bullet(point, normal, dir, surface, hole)
	if (surface == Impacts.STONE or surface == Impacts.METAL) and (randf() < 0.25 if ricochet < 0 else ricochet > 0):
		_play(["ricochet", "ricochet_3"], point, -6.0)
		return true
	return false


## Material eines Straßenobjekts aus seinem Rezept (props.gd KINDS "hit": sparks = Metall, glass, dust = Beton, splinter = Holz/Laub).
static func _prop_surface(prop) -> int:
	match String(prop.spec.get("hit", "sparks")):
		"glass":
			return Impacts.GLASS
		"dust":
			return Impacts.STONE
		"splinter":
			return Impacts.WOOD
	return Impacts.METAL


## Material einer Struktur: Glas, wenn sie nur aus Glas ist; dünne (Mast, Geländer, Schild am Pfahl) sind Blech, dicke (Mauer,
## Sockel, Wahrzeichen) Stein. Die Hülle reicht dafür – die Meshes einzeln zu prüfen kostete je Schuss.
static func _struct_surface(s) -> int:
	if s.glass:
		return Impacts.GLASS
	return Impacts.METAL if minf(s.size.x, s.size.z) < 0.7 else Impacts.STONE


## Flächennormale an einem Straßenobjekt. Traf der Physikstrahl das Objekt selbst (dünne Zäune, Mauerstücke: props.prop_of), stimmt
## seine Normale. Den runden Trefferzylinder von props.trace kennt die Physik nicht – deren Normale gehört zu einer Wand dahinter;
## dort zeigt die Normale waagerecht von der Achse des Objekts weg (oben drauf: nach oben).
func _prop_normal(hit: Dictionary, dir: Vector3) -> Vector3:
	var prop = hit["prop"]
	if hit.has("collider") and destruction != null and destruction.prop_of(hit["collider"]) == prop:
		return hit["normal"]
	var point: Vector3 = hit["point"]
	if point.y >= prop.position.y + prop.height - 0.05:
		return Vector3.UP
	var out := Vector3(point.x - prop.position.x, 0.0, point.z - prop.position.z)
	if out.length_squared() < 0.0004 or out.dot(dir) > 0.0:
		return -dir
	return out.normalized()


## Flächennormale am Trefferpunkt eines Wagens: die Seite seines Trefferquaders (_car_box_hit), auf der der Punkt liegt. Funken
## spritzen damit von Tür, Haube oder Dach weg statt zurück zum Schützen.
func _car_normal(car, point: Vector3, dir: Vector3) -> Vector3:
	var forward: Vector3 = car.heading
	var side := forward.cross(Vector3.UP)
	var height := float(VehicleBuilder.TYPES.get(car.type_name, {}).get("height", 1.2))
	var rel: Vector3 = point - car.node.global_position
	var local := Vector3(rel.dot(side) / (float(car.half_width) + 0.15), (rel.y - height * 0.5) / (height * 0.5 + 0.1),
		rel.dot(forward) / (float(car.half_length) + 0.1))
	var normal := side * signf(local.x)
	if absf(local.y) > absf(local.x) and absf(local.y) > absf(local.z):
		normal = Vector3.UP * signf(local.y)
	elif absf(local.z) > absf(local.x):
		normal = forward * signf(local.z)
	if normal.length_squared() < 0.5 or normal.dot(dir) > 0.0:
		return -dir
	return normal


## REPULSOR RIFLE (stats kind "shove", Wunsch 2026-10-04): wie das Scharfschützengewehr ein Strahl entlang der Ziellinie – aber OHNE
## Schaden. Die erste Figur, der erste Wagen (auch ein Flugwagen in der Luft) oder die erste Drohne auf der Linie wird weit
## weggestoßen (_shove_walker / _shove_car / drones.shove); loser Müll (Kiste, Tonne, Sack) wird weggeschleudert (props.shove_loose);
## Wände und feste Objekte stoppen den Strahl wirkungslos. Der Stoß selbst
## verletzt niemanden – aber was weitergleitet und auf andere prallt, verletzt sie stark (shove_collisions.gd, Wunsch 2026-10-07).
## Der Schuss ist still (stats "silent": _update_firing löst keinen Alarm aus). Dieselbe Matrix-Spur wie das Gewehr, dazu ein
## Druckring am Aufprall.
func _shove(agent, stats: Dictionary, muzzle: Vector3, aim: Vector3) -> void:
	var dir := _aimed_dir(agent, stats, (aim - muzzle).normalized())
	# Auch der Repulsor-Strahl knickt um Schwarze Löcher (_shot_trace, Wunsch 2026-10-05); gestoßen wird in der Richtung, in der
	# er ankommt
	var hit: Dictionary = _shot_hit(muzzle, dir, WeaponStats.range_with_height(stats, muzzle, aim), agent)
	var push_dir: Vector3 = hit.get("dir", dir)
	var color: Color = stats["color"]
	_show_shove(muzzle, hit, stats, aim - muzzle)   # Matrix-Spur + Mündungsfeuer (Multiplayer Stufe 3: auch beim Mitspieler)
	var cfg: Dictionary = stats["shove"]
	var struck := false
	if hit["walker"] != null:
		struck = _shove_walker(hit["walker"], push_dir, cfg, agent)
	elif hit["car"] != null:
		struck = _shove_car(hit["car"], push_dir, cfg, agent)
	elif hit.get("drone") != null and drones != null:
		# Flugstreife: waagerecht weggestoßen wie ein Flugwagen, die Polizei nimmt es dem Schützen übel (drones.shove)
		struck = drones.shove(hit["drone"], push_dir, float(cfg.get("air", cfg["car"])), agent)
		if struck:
			shoves.track("drone", hit["drone"], agent)
	elif hit.get("prop") != null and destruction != null and destruction.props != null \
			and destruction.props.has_method("shove_loose"):
		# Loser Müll (Kiste, Tonne, Sack): wird zum Geschoss – was er mit Tempo trifft, verletzt er schwer
		struck = destruction.props.shove_loose(hit["prop"], push_dir, float(cfg.get("trash", cfg["speed"])), float(cfg["up"]))
		if struck:
			shoves.track("trash", hit["prop"], agent)
	elif hit.get("charge") != null:
		# Eine Bombe (gelegt oder liegend, _trace) unter dem Strahl: Jeder Schuss zündet sie, auch der schadlose Repulsor
		# (Nutzer 2026-10-19: „wenn jemand auf Bomben schießt, egal ob aktiv oder nicht, dann explodiert die“)
		_shoot_charge(hit["charge"], agent)
		struck = true
	if struck:
		_show_shove_end(hit["point"], color, true)
	elif hit.has("swallowed"):
		holes.swallowed_at(hit["point"])
	else:
		_show_shove_end(hit["point"], color, false)
	if net_bus != null:   # Multiplayer Stufe 3: SHOT (Bit 1 gestoßen = Druckring, Bit 2 = Funken, keins = verschluckt)
		net_bus.call("shot", agent, _net_weapon(agent, stats), muzzle, hit["point"],
			1 if struck else (0 if hit.has("swallowed") else 2), 255, hit.get("normal", -dir), hit["walker"] if struck else null)


## Bild des Repulsor-Schusses (Multiplayer Stufe 3, aus _shove gezogen): Matrix-Spur und Mündungsfeuer.
func _show_shove(muzzle: Vector3, hit: Dictionary, stats: Dictionary, barrel: Vector3) -> void:
	var color: Color = stats["color"]
	_shot_tracer(muzzle, hit, color, stats.get("width", 0.04), stats.get("trail", 0.06), 3.0, float(stats.get("wake", 0.0)))
	Fx.muzzle_flash(self, muzzle, barrel, color, float(stats.get("flash", 0.5)))


## Ende des Repulsor-Strahls: gestoßen -> ein feiner Druckring (nichts Auffälliges), sonst (Wand, Objekt, ins Leere) Funken.
func _show_shove_end(point: Vector3, color: Color, struck: bool) -> void:
	if struck:
		Fx.ring(self, point, 0.2, 1.4, color * 0.55, 0.3, 0.05)
		Fx.shock_lens(self, point, 4.0, 0.4, 0.03)
	else:
		Fx.sparks(self, point, color, 4, 3.0)


## Eine Person wegstoßen: weit weg und ein Stück hoch (walker.launch), die gezogene Waffe fällt aus der Hand. Kein Schaden, keine
## Meldung (kein person_hurt: der Stoß verletzt niemanden – ein Sturz vom Dach schon, aber der gehört niemandem). Ein Passant, der
## nicht zum Trupp gehört, bekommt Angst. true, wenn der Stoß wirkte.
func _shove_walker(walker, dir: Vector3, cfg: Dictionary, shooter) -> bool:
	if not walker.has_method("launch") or not walker.launch(dir, float(cfg["speed"]), float(cfg["up"])):
		return false
	if bool(cfg.get("disarm", false)) and weapon_drops != null:
		weapon_drops.knock_out_of_hand(walker, dir)
	if walker.has_method("panic") and walker.get("persuaded_by") == null and not walker.has_method("set_disguised"):
		walker.panic(shooter.global_position if shooter is Node3D else walker.global_position - dir * 5.0, 3.0)
	shoves.track("walker", walker, shooter)   # prallt er auf andere, verletzt er sie
	if combat_rules != null: combat_rules.on_shove(walker, shooter)   # EIN REGELWERK (E-R) (2026-11-23): R5-Marke (nur Paar) + Eintrag dmg 0 (A20)
	return true


## Einen Wagen wegstoßen: Er rutscht mit cfg["car"] m/s in Stoßrichtung (traffic.shove_car) und bleibt dann stehen. Mit Insassen
## nicht (der Agent im Wagen kann nicht weggestoßen werden). Ein Flugwagen in der Luft treibt waagerecht mit cfg["air"] m/s ab
## (sky_cars.shove) und nimmt danach seine Route wieder auf; ein gelandeter bleibt stehen. Was dabei auf andere prallt, verletzt
## sie stark (shove_collisions.gd). true, wenn er sich bewegt.
func _shove_car(car, dir: Vector3, cfg: Dictionary, shooter = null) -> bool:
	if car.flyer:
		if not _traffic.is_airborne(car) or _traffic.sky == null \
				or not _traffic.sky.shove(car, dir, float(cfg.get("air", cfg["car"]))):
			return false
		shoves.track("flyer", car, shooter)
		return true
	if not _traffic.shove_car(car, dir, float(cfg["car"])):
		return false
	shoves.track("car", car, shooter)
	return true


func _laser(agent, stats: Dictionary, muzzle: Vector3, aim: Vector3) -> void:
	var dir: Vector3 = _aimed_dir(agent, stats, (aim - muzzle).normalized()) if combat_rules == null else combat_rules.aimed_dir(agent, stats, (aim - muzzle).normalized())   # EIN REGELWERK (E-R) (2026-11-23): R3 – ohne zweite Seite GENAU _aimed_dir
	# Schwarze Löcher knicken den Strahl (_shot_trace, Wunsch 2026-10-05): Wirkung in der Richtung, in der er ankommt
	var hit: Dictionary = _shot_hit(muzzle, dir, WeaponStats.range_with_height(stats, muzzle, aim), agent)
	var hit_dir: Vector3 = hit.get("dir", dir)
	var swallowed := hit.has("swallowed")
	_show_laser(muzzle, hit, stats, not swallowed)   # Strahl, Einschlagblitz, Funken (Multiplayer Stufe 3: auch beim Mitspieler)
	if swallowed:
		holes.swallowed_at(hit["point"])
	_apply_hit(hit, stats["damage"], hit_dir, false, agent, 1.0, true, _weapon_of(agent))
	_bullet_push(hit, hit_dir, stats["damage"])
	_shot_through(muzzle, dir, hit, stats["damage"])
	var scorch := false
	if _is_pillar(hit):
		pass   # Kellerpfeiler: kein Rußfleck (sein Bild wird neu gebaut, der Fleck bliebe in der Luft) – Funken und Blitz oben
	elif _hit_surface(hit) and not _hit_glass(hit, stats["damage"]):
		Marks.scorch_mark(self, hit["point"], hit["normal"], 0.35)
		scorch = true
	elif hit["struct"] != null:
		_hit_glass(hit, stats["damage"])  # Struktur: kein Rußfleck (Marks-Budget), Glas springt trotzdem
	if net_bus != null:   # Multiplayer Stufe 3: SHOT Laser (32), Bit 1 Einschlag, 2 Rußfleck, 64 Opfer; surface = Ladung × 250
		net_bus.call("shot", agent, _net_weapon(agent, stats), muzzle, hit["point"],
			32 | (0 if swallowed else 1) | (2 if scorch else 0) | (64 if hit["walker"] != null else 0),
			int(clampf(float(stats.get("charge_level", 0.0)), 0.0, 1.0) * 250.0), hit.get("normal", -hit_dir), hit["walker"])


## Bild des Laserschusses (Multiplayer Stufe 3, aus _laser gezogen; Reihenfolge wie vorher). AUFGELADENER SCHUSS (_fire_charged):
## dickerer, längerer Strahl (der Kegel behält die Breite des gewöhnlichen Schusses), größerer Einschlagblitz und mehr Funken.
## level 0 = wie bisher. impact = false: der Schuss endet im Schatten eines Schwarzen Lochs (kein Blitz, keine Funken).
func _show_laser(muzzle: Vector3, hit: Dictionary, stats: Dictionary, impact: bool) -> void:
	var color: Color = stats["color"]
	var level := float(stats.get("charge_level", 0.0))
	var base_width: float = float(stats["width"]) / float(stats.get("beam", 1.0))
	if not hit.has("path"):
		Fx.laser_cone(self, muzzle, hit["point"], color, stats["width"], 0.30 + 0.25 * level, base_width)
	else:
		# Geknickt: Strahl bis zum letzten Knick, der Kegel auf dem letzten Abschnitt – er blüht am Einschlag auf wie sonst,
		# und endet der Schuss im Schatten, strömt er sichtbar ins Loch
		var points: PackedVector3Array = hit["path"]
		var n := points.size()
		for k in n - 2:
			Fx.beam(self, points[k], points[k + 1], color, stats["width"], 0.30 + 0.25 * level)
		Fx.laser_cone(self, points[n - 2], points[n - 1], color, stats["width"], 0.30 + 0.25 * level, base_width)
	if impact:
		Fx.flash(self, hit["point"], color, 4.0 + 6.0 * level, 5.0 + 3.0 * level, 0.2 + 0.2 * level)
		Fx.sparks(self, hit["point"], color, 10 + int(20.0 * level), 5.0)


## Plasmalanze: durchgehender Strahl, solange die Taste gehalten wird.
## BILD (Neubau 2026-10-19 nach der Vorlage aus dem Original, Nutzer: „überarbeite die plasma lance, die sieht so aus wie auf dem
## bild“): dicker weißer Plasmaschlauch, Kugel an der Mündung, Blitzfächer, Aura um die getroffene Figur, Glutfleck und Funken –
## alles in plasma_lances.gd, EIN dauerhafter Aufbau je Waffe (vorher jedes Bild ein neuer Fx.beam). Hier bleiben Schaden, Ton,
## Rußfleck, Glas, Alarm und Anzünden.
func _lance(gun: Gun, stats: Dictionary, muzzle: Vector3, aim: Vector3, delta: float) -> void:
	var dir := (aim - muzzle).normalized()
	# Schwarze Löcher knicken den Strahl (_shot_trace, Wunsch 2026-10-05): ein Strahlstück je Abschnitt, Schaden in der Richtung,
	# in der er ankommt
	var hit: Dictionary = _shot_hit(muzzle, dir, WeaponStats.range_with_height(stats, muzzle, aim), gun.agent)
	dir = hit.get("dir", dir)
	if lances != null:
		lances.update(gun, muzzle, hit, stats)
	if net_bus != null:
		_net_beam(gun, stats, hit["point"])   # Multiplayer Stufe 3: BEAM an (Flanke + 5 Hz)
	# Figuren, Autos, Drohnen und Objekte nehmen den Strahl je Frame (Schaden * delta). Eine STRUKTUR
	# bekommt ihn stattdessen unten im Sekundentakt der Waffe am Stück: _lance läuft vor dem
	# Cooldown-Tor, also 60-mal je Sekunde, und jeder Bauwerkstreffer startet in destruction eine
	# Schadensanzeige samt Tween. Die Wirkung je Sekunde ist dieselbe, die Zahl der Meldungen nicht.
	# impact_fx = false (2026-10-19): Der Strahl bringt Glutfleck und Funken selbst mit – sonst sprühte _apply_hit an einem Auto
	# JEDES BILD sechs Fx.sparks-Glühwürfel (360 je Sekunde, aus der Nähe ein Ball aus Leuchtkugeln), an Objekten ebenso.
	# Kellerpfeiler ebenfalls je Bild (damage_pillar ist billig, baut nur beim Zustandswechsel neu; den Abrieb drosselt
	# destruction.pillar_hit)
	var weapon := _weapon_of(gun.agent)
	if hit["struct"] == null:
		_apply_hit(hit, stats["damage"] * delta, dir, false, gun.agent, 1.0, false, weapon)
	gun.loop_timer -= delta
	if gun.loop_timer <= 0.0:
		gun.loop_timer = stats["interval"]
		if hit["struct"] != null:
			_apply_hit(hit, stats["damage"] * float(stats["interval"]), dir, false, gun.agent, 1.0, true, weapon)
		_play(stats["sounds"], muzzle)
		if hit.has("swallowed"):
			holes.swallowed_at(hit["point"])   # der Strahl strömt ins Loch: kein Einschlag
		# (Funken und Lichtblitz im Sekundentakt sind raus: plasma_lances.gd zeigt den Einschlag dauerhaft – Glutfleck, Funkenstriche
		# aus dem Einschlag-Pool, Licht an der Kugel. Fx.sparks blühte aus der Nähe zu Leuchtkugeln auf.)
		if _hit_surface(hit) and not _is_pillar(hit) and not _hit_glass(hit, 100.0):
			Marks.scorch_mark(self, hit["point"], hit["normal"], 0.55)
		_alarm(gun.agent.global_position, PANIC_RADIUS)
		# Kein Anzünden mehr (Nutzer 2026-10-19: „anzünden raus“ – im Original brennt das Ziel der Lanze nicht, es steht nur in der
		# blau-weißen Aura von plasma_lances.gd)


## Graviton (Wunsch 2026-09-25): Die Waffe schießt eine Kugel ab, die am Zielpunkt zum SCHWARZEN LOCH wird – es
## zieht Menschen, Autos, Waffen und Müll an, lässt sie um sich kreisen, beugt das Licht und zerfällt am Ende in
## einer Explosion so stark wie eine Rakete. Alles Weitere in black_holes.gd. Es reißt ALLES hinein, auch die
## eigenen Agenten und das Gefolge (Wunsch 2026-09-25).
func _graviton(agent, stats: Dictionary, muzzle: Vector3, aim: Vector3) -> void:
	if holes != null:
		holes.fire(agent, stats, muzzle, aim)


## Electron Mace: die GRUPPENWAFFE (Nutzer 2026-10-04: „etwas schwächer, aber Gruppenschaden: der Blitz springt von einer nahe
## liegenden Person auf die andere, bis zu 3 mal. Auch wenn der Agent ins Wasser schießt, werden alle getroffen, die im Wasser
## stehen“). Blitz zum nächsten Ziel am Mauszeiger (oder zur Figur, die er unterwegs trifft); von dort springt er bis zu
## stats["chain"] mal zur nächsten noch nicht getroffenen Person in stats["chain_range"] Metern, jeder Sprung mit stats
## ["chain_falloff"] mal dem Schaden des vorigen. Endet der Blitz im Wasser, leitet es ihn weiter (_mace_water).
func _mace(agent, stats: Dictionary, muzzle: Vector3, aim: Vector3) -> void:
	var reach := WeaponStats.range_with_height(stats, muzzle, aim)
	var target = _nearest_walker(aim, 3.0, agent)
	# SCHUTZKUPPEL (domes.gd): Der Blitz zielt auf Figuren direkt (kein Strahl) – ob er die Kuppel durchschlüge, entscheidet die Linie
	# Mündung -> Ziel. Er endet an der Außenhaut und springt als kurzer Bogen zurück (_mace_reflect); kein Sprung ins Innere.
	if domes != null and domes.has_domes():
		var goal := aim
		if target != null and muzzle.distance_to(target.global_position) <= reach + 1.0:
			goal = target.global_position + Vector3.UP * 1.0
		elif muzzle.distance_to(aim) > reach:
			goal = muzzle + (aim - muzzle).normalized() * reach
		var length := muzzle.distance_to(goal)
		var bounce: Dictionary = domes.entry(muzzle, (goal - muzzle) / length, length) if length > 0.01 else {}
		if not bounce.is_empty():
			_mace_reflect(agent, stats, muzzle, bounce, reach)
			return
	var struck = null     # Figur, die der freie Blitz unterwegs trifft (auch von ihr springt er weiter)
	var end := aim
	if target != null and muzzle.distance_to(target.global_position) <= reach + 1.0:
		end = target.global_position + Vector3.UP * 1.0
	else:
		target = null
		var schlag := (aim - muzzle).normalized()
		var hit := _trace(muzzle, schlag, reach, agent)
		end = hit["point"]
		struck = hit["walker"]
		# Der Blitz trifft, was der Strahl trifft: Auto, Objekt, Drohne, Mauerwerk. Vorher stand hier nur
		# der Zweig für Autos - ein Schlag in eine Laterne, eine Flugstreife oder eine Hauswand verpuffte
		# wirkungslos. Autos nehmen jetzt wie bei jeder anderen Waffe den halben Schaden
		# (CAR_BULLET_FACTOR, in _apply_hit): Die Keule war bisher die einzige, die volle Wucht ins Blech
		# setzte - ein Sonderfall, der nur daran lag, dass sie _damage_car selbst rief.
		_apply_hit(hit, stats["damage"], schlag, false, agent, 1.0, true, _weapon_of(agent))
	var color: Color = stats["color"]
	# AUFGELADENER SCHLAG (_fire_charged): "beam" = Faktor auf die Blitzdicke (Standard 0,07 m), mehr Äste und ein größerer Blitz
	var beam := float(stats.get("beam", 1.0))
	var level := float(stats.get("charge_level", 0.0))
	_show_mace(muzzle, end, color, level, beam, -1)
	if net_bus != null:   # Multiplayer Stufe 3: SHOT Hauptblitz (Bit 32), surface = Ladung × 250
		net_bus.call("shot", agent, _net_weapon(agent, stats), muzzle, end, 32 | 1, int(clampf(level, 0.0, 1.0) * 250.0),
			Vector3.UP, target if target != null else struck)
	var first = target if target != null else struck   # Ausgangspunkt der Sprünge (getroffen ist er schon)
	var hit_list: Array = []
	if target != null:
		_damage_walker(target, stats["damage"], (end - muzzle).normalized(), false, agent, "electron_mace")   # Versus 0.9 (E1): Faktor (2.3)
	if first != null:
		hit_list.append(first)
		var power: float = stats["damage"]
		var here: Vector3 = end
		var from_node = first
		var jump := float(stats.get("chain_range", 5.0)) * (1.0 + 0.5 * level)
		for k in int(stats.get("chain", 1)):
			var next = _chain_next(from_node.global_position, jump, agent, hit_list)
			if next == null:
				break
			var next_end: Vector3 = next.global_position + Vector3.UP * 1.0
			power *= float(stats.get("chain_falloff", 0.6))
			_show_mace(here, next_end, color, level, beam, k)
			if net_bus != null:   # Multiplayer Stufe 3: SHOT je Sprung (Mündung = Sprungstart, Bits 2/4 = Sprung k, surface = Ladung × 250)
				net_bus.call("shot", agent, _net_weapon(agent, stats), here, next_end, 1 | ((k & 3) << 1),
					int(clampf(level, 0.0, 1.0) * 250.0),
					Vector3.UP, next)
			_damage_walker(next, power, (next_end - here).normalized(), false, agent, "electron_mace")   # Versus 0.9 (E1): Faktor; EIN REGELWERK (E-R) (2026-11-23): eigene Agenten × 0,5 (G4)
			hit_list.append(next)
			from_node = next
			here = next_end
	# WASSER LEITET: Stand der Getroffene im Wasser oder schlug der Blitz in eines, trifft er alle, die darin stehen
	var wet: Vector3 = first.global_position if first != null else end
	if stats.has("water_radius") and _in_water(wet):
		_mace_water(agent, stats, wet, hit_list, level)


## Der Blitz der Keule trifft eine Schutzkuppel von außen (domes.gd): Er endet an der Haut (Welle, Funken), und ein kürzerer Bogen
## springt gespiegelt nach draußen weiter – trifft er dort jemanden, nimmt der den halben Schaden. Springen kann er nicht mehr.
func _mace_reflect(agent, stats: Dictionary, muzzle: Vector3, bounce: Dictionary, reach: float) -> void:
	var color: Color = stats["color"]
	var level := float(stats.get("charge_level", 0.0))
	var beam := float(stats.get("beam", 1.0))
	var at: Vector3 = bounce["at"]
	var normal: Vector3 = bounce["normal"]
	Fx.lightning(self, muzzle, at, color, 0.25 + 0.15 * level, 3 + int(3.0 * level), 0.07 * beam)
	Fx.flash(self, at, color, 6.0, 6.0, 0.3)
	domes.ripple(bounce["dome"], at)
	var heading := Domes.reflect((at - muzzle).normalized(), normal)
	var rest := maxf(reach - float(bounce["distance"]), 4.0)
	var hit := _trace(at + normal * 0.1, heading, rest, agent)
	Fx.lightning(self, at, hit["point"], color, 0.2 + 0.1 * level, 2, 0.05 * beam)
	_apply_hit(hit, float(stats["damage"]) * 0.5, heading, false, agent, 1.0, true, _weapon_of(agent))


## Nächste Person für den Sprung des Mace-Blitzes: jede lebende Figur in max_distance (waagerecht, gleiche Etage), die noch nicht
## getroffen ist (exclude) – mit Config.FRIENDLY_FIRE auch der SCHÜTZE und seine Kameraden (Nutzer 2026-10-04: „der Blitz kommt
## zurück, weil man zu nah steht“): Wer näher am letzten Opfer steht als der nächste Gegner, bekommt den Sprung. Ohne
## Eigenbeschuss wie vorher (_nearest_walker lässt die eigene Seite aus).
func _chain_next(pos: Vector3, max_distance: float, shooter, exclude: Array):
	# Das GEFOLGE schießt nie auf den Trupp zurück (siehe _trace): Für Bekehrte springt der Blitz wie vorher nur zu Gegnern
	if not Config.FRIENDLY_FIRE or (is_squad_side(shooter) and not _is_agent_shooter(shooter)):
		var near = _nearest_walker(pos, max_distance, shooter, exclude)
		# SCHUTZKUPPEL: Der Blitz springt nicht von draußen nach drinnen
		return null if near != null and domes != null and domes.shielded(near.global_position, pos) else near
	var best = null
	var best_distance := max_distance
	for walker in _targets(true):
		if walker in exclude or walker.displaced:
			continue
		if domes != null and domes.shielded(walker.global_position, pos):
			continue
		if absf(walker.global_position.y - pos.y) > PICK_HEIGHT:
			continue
		var d := Vector2(walker.global_position.x - pos.x, walker.global_position.z - pos.z).length()
		if d < best_distance:
			best_distance = d
			best = walker
	return best


## Steht diese Stelle im Wasser? Wie _splash: flach über dem Boden und über einer Wasserfläche (Water.is_water). pos = Fußpunkt.
func _in_water(pos: Vector3) -> bool:
	return Water.current != null and Terrain.above_ground(pos) <= 0.6 and Water.is_water(pos)


## Liegt zwischen a und b durchgehend Wasser? Alle 1,5 m ein Stichpunkt – der Strom läuft nicht über Land.
func _water_connected(a: Vector3, b: Vector3) -> bool:
	var length := Vector2(b.x - a.x, b.z - a.z).length()
	var steps := int(length / 1.5)
	for i in range(1, steps + 1):
		if not Water.is_water(a.lerp(b, float(i) / float(steps + 1))):
			return false
	return true


## WASSER LEITET DEN BLITZ DER KEULE: Alle, die im selben Wasser stehen (Radius stats["water_radius"], bei Ladung bis zur Hälfte
## mehr; höchstens stats["water_max"] Opfer, die nächsten zuerst), bekommen stats["water_factor"] mal den Schaden des Blitzes.
## Mit Config.FRIENDLY_FIRE trifft es auch den Schützen und seine Kameraden, die im selben Wasser stehen, mit vollem Schaden; ohne
## Eigenbeschuss wie bei Explosionen nur die eigene Seite mit halbem Schaden (AGENT_BLAST_FACTOR), den Schützen nie.
## exclude: wer schon getroffen ist (Ziel und Sprünge). Zeichnung: ein Wellenring und Blitzbögen vom
## Einschlag zu den ersten sechs Opfern (die Kosten bleiben beschränkt, getroffen werden trotzdem alle).
func _mace_water(agent, stats: Dictionary, origin: Vector3, exclude: Array, level: float) -> void:
	var radius := float(stats["water_radius"]) * (1.0 + 0.5 * level)
	var victims: Array = []
	# Bekehrte (Gefolge) verschonen ihren Trupp und sich selbst auch im Wasser, siehe _chain_next
	var follower_shooter: bool = Config.FRIENDLY_FIRE and is_squad_side(agent) and not _is_agent_shooter(agent)
	for walker in _targets(true):
		if walker in exclude:
			continue
		if walker == agent and (not Config.FRIENDLY_FIRE or follower_shooter):
			continue
		if follower_shooter and is_squad_side(walker) and _pair_side(agent, walker):   # Multiplayer Stufe 0: dasselbe Team
			continue
		var feet: Vector3 = walker.global_position
		if absf(feet.y - origin.y) > PICK_HEIGHT:
			continue
		var d := Vector2(feet.x - origin.x, feet.z - origin.z).length()
		if d > radius or not _in_water(feet) or not _water_connected(origin, feet):
			continue
		if domes != null and domes.shielded(feet, origin):
			continue   # SCHUTZKUPPEL: auch das Wasser leitet nicht hinein
		victims.append([d, walker])
	var color: Color = stats["color"]
	var spot := origin + Vector3.UP * 0.08
	if Water.current != null:
		Water.current.splash(origin, 1.6)
	if victims.is_empty():
		if net_bus != null:   # Multiplayer Stufe 3: SHOT Wasser (8|16) ohne Ring – nur der Spritzer
			net_bus.call("shot", agent, _net_weapon(agent, stats), origin, origin, 8 | 16, 0, Vector3.UP, null)
		return
	victims.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var own_side := is_squad_side(agent)
	var power := float(stats["damage"]) * float(stats.get("water_factor", 0.8))
	var reach := 0.0
	var arcs := 0
	for i in mini(victims.size(), int(stats.get("water_max", 10))):
		var walker = victims[i][1]
		reach = maxf(reach, float(victims[i][0]))
		var chest: Vector3 = walker.global_position + Vector3.UP * 0.8
		var amount := power * (AGENT_BLAST_FACTOR if not Config.FRIENDLY_FIRE and own_side and is_squad_side(walker) \
			and _pair_side(agent, walker) else 1.0)
		if arcs < 6:
			arcs += 1
			Fx.lightning(self, spot, chest, color, 0.3, 2, 0.04)
			if net_bus != null:   # Multiplayer Stufe 3: SHOT Wasserbogen (8)
				net_bus.call("shot", agent, _net_weapon(agent, stats), spot, chest, 8, 0, Vector3.UP, walker)
		_damage_walker(walker, amount, (chest - spot).normalized(), false, agent, "electron_mace")   # Versus 0.9 (E1): Faktor; EIN REGELWERK (E-R) (2026-11-23): eigene Agenten × 0,5 (G4)
	Fx.ring(self, spot, 0.5, maxf(reach, 2.0), color, 0.7, 0.12)
	if net_bus != null:   # Multiplayer Stufe 3: SHOT Wasser (8|16): Spritzer an origin, Ring mit Radius |Ende − Mündung|
		net_bus.call("shot", agent, _net_weapon(agent, stats), origin, origin + Vector3.RIGHT * maxf(reach, 2.0), 8 | 16, 0,
			Vector3.UP, null)


## Flammenwerfer: Flammenstrahl-Partikel, Schaden im Kegel, Getroffene brennen.
func _flame(gun: Gun, stats: Dictionary, muzzle: Vector3, aim: Vector3, delta: float) -> void:
	var reach := WeaponStats.range_with_height(stats, muzzle, aim)
	if gun.flame == null:
		gun.flame = Fx.flame_emitter(self, _materials, reach)
	var dir := (aim - muzzle)
	dir.y = clampf(dir.y, -0.3 * dir.length(), 0.3 * dir.length())
	dir = dir.normalized()
	gun.flame.global_transform = Transform3D(Basis.looking_at(dir, Vector3.UP), muzzle)
	gun.flame.emitting = true
	if net_bus != null:
		_net_beam(gun, stats, muzzle + dir * reach)   # Multiplayer Stufe 3: BEAM an (Flanke + 5 Hz)
	gun.loop_timer -= delta
	# Der Bauwerks-Takt läuft HIER mit, vor dem Cooldown-Tor: Unten wird nur alle 0,15 s gerechnet,
	# dort wäre ein "- delta" je Durchlauf kein Zeitmaß mehr, sondern ein Bildzähler.
	gun.burn_timer -= delta
	if gun.loop_timer <= 0.0:
		gun.loop_timer = 0.9
		_play(stats["sounds"], muzzle)
	if gun.cooldown > 0.0:
		return
	var cone := cos(deg_to_rad(stats["spread"]))
	# Eigene Leute bleiben verschont wie bei der Kugel (siehe _trace): Ein Gefolgsmann mit Flammenwerfer
	# röstete sonst den Agenten, hinter dem er herläuft.
	var own_side := is_squad_side(gun.agent)
	# EIGENBESCHUSS (Config.FRIENDLY_FIRE): Die Flamme eines Agenten röstet auch Kameraden im Kegel
	var friendly: bool = Config.FRIENDLY_FIRE and _is_agent_shooter(gun.agent)
	for walker in _targets((_is_npc_shooter(gun.agent) and not own_side) or friendly):
		if walker == gun.agent:
			continue
		if _spares_follower(gun.agent, walker, own_side, true):
			continue
		if domes != null and domes.shielded(walker.global_position, muzzle):
			continue   # SCHUTZKUPPEL: weder Schaden noch Brand
		var to: Vector3 = walker.global_position + Vector3.UP * 1.0 - muzzle
		if to.length() <= reach and to.normalized().dot(dir) >= cone:
			_damage_walker(walker, stats["damage"] * stats["interval"], dir, false, gun.agent, "flamer")   # Versus 0.9 (E1): Faktor 0,42
			if walker.is_dead:
				_char(walker)
			_ignite(walker, 3.0, gun.agent, "flamer")   # Versus 0.9 (E1): der Brand trägt die Waffe
	for car in _traffic.cars.duplicate():
		var to: Vector3 = car.node.global_position - muzzle
		if to.length() <= reach + car.half_length and to.normalized().dot(dir) >= cone * 0.95:
			_damage_car(car, stats["damage"] * stats["interval"] * CAR_BULLET_FACTOR, gun.agent)
	# DROHNEN standen in keiner Kegelliste: Eine Flugstreife, die tief über der Straße hängt, flog
	# bisher unbeschadet durch den Flammenstrahl. Dieselbe Prüfung wie bei den Figuren, nur am
	# Zielpunkt der Drohne; die Liste wird kopiert, weil ein Abschuss sie während der Schleife ändert.
	if drones != null:
		for drone in drones.drones.duplicate():
			if not drones.alive(drone):
				continue
			var punkt: Vector3 = drones.aim_point(drone)
			var weg: Vector3 = punkt - muzzle
			if weg.length() <= reach and weg.normalized().dot(dir) >= cone:
				drones.damage(drone, stats["damage"] * stats["interval"], punkt, dir, gun.agent)
	# MILITÄRSPINNEN: Geprüft wird nicht die Rumpfmitte, sondern der Punkt ihres Rumpfs, der der Flammenachse am nächsten
	# liegt (nearest_point vom Lot der Mitte auf die Achse) – die Flamme leckt am Rand eines 6-m-Körpers, nicht nur an
	# seinem Herzen. Der Panzer hält Feuer halb ab (spiders.damage, Teil "flame").
	if spiders != null:
		for spider in spiders.spiders.duplicate():
			if bool(spider.asleep) or not spiders.alive(spider):
				continue
			var mitte: Vector3 = spiders.aim_point(spider)
			var achse: Vector3 = muzzle + dir * clampf((mitte - muzzle).dot(dir), 0.0, reach)
			var nah: Vector3 = spiders.nearest_point(spider, achse)
			var zum: Vector3 = nah - muzzle
			if zum.length() <= reach and (zum.length() < 0.5 or zum.normalized().dot(dir) >= cone):
				spiders.damage(spider, stats["damage"] * stats["interval"], nah, dir, gun.agent, "flame")
	# Gelegte Ladungen im Strahl zünden. Waagerecht verglichen: Die Ladung liegt am Boden, die Mündung
	# auf Brusthöhe – drei Meter vor dem Schützen liegt sie schon 22 Grad unter der Strahlachse.
	var flach := Vector3(dir.x, 0.0, dir.z).normalized()
	for c in _charges:
		if c["node"] == null:
			continue
		var zur_ladung: Vector3 = c["pos"] - muzzle
		if absf(zur_ladung.y) > 2.5:
			continue
		zur_ladung.y = 0.0
		if zur_ladung.length() <= reach and zur_ladung.normalized().dot(flach) >= cone:
			c["time"] = minf(float(c["time"]), FLAME_CHARGE_DELAY)
			if c.has("remote") and not c.has("blame"):
				c["blame"] = gun.agent   # Remote Explosive: zählt dem Flammenwerfer
	# Liegende, ungezündete Bomben (weapon_drops.BOMBS) genauso – sie werden dafür zur Ladung (_arm_drop) und zählen dem Schützen
	if weapon_drops != null and not weapon_drops.bombs.is_empty():
		for drop in weapon_drops.bombs.duplicate():
			var zur_bombe: Vector3 = drop.position - muzzle
			if absf(zur_bombe.y) > 2.5:
				continue
			zur_bombe.y = 0.0
			if zur_bombe.length() <= reach and zur_bombe.normalized().dot(flach) >= cone:
				_arm_drop(drop, FLAME_CHARGE_DELAY, gun.agent)
	if destruction != null:
		# NUR die Straßenobjekte je Feuerstoß (0,15 s): destruction.burn_cone ist seit dem Umbau ein
		# anderer Name für fire_cone und würde Häuser, Strukturen und Autos 6,7-mal je Sekunde durchsuchen
		# – der Takt unten (FLAME_STRUCT_TICK) wäre damit wirkungslos und die Kegelsuche liefe 60-mal
		# häufiger als nötig.
		destruction.props.burn_cone(muzzle, dir, reach, cone, stats["damage"] * stats["interval"])
		# Kellerpfeiler im Kegel: je Feuerstoß wie die Figuren (nur wenn die Mündung in einem Keller steht)
		_flame_pillars(gun.agent, muzzle, dir, reach, cone, stats["damage"] * stats["interval"])
		# Häuser, Wahrzeichen und Hofausstattung im Kegel - aber nur alle FLAME_STRUCT_TICK Sekunden
		# (siehe Gun.burn_timer), mit dem Schaden dieses Takts statt dem eines Feuerstoßes.
		if gun.burn_timer <= 0.0 and _structs_ready:
			gun.burn_timer = FLAME_STRUCT_TICK
			destruction.fire_cone(muzzle, dir, reach, cone, stats["damage"] * FLAME_STRUCT_TICK)
	Fx.flash(self, muzzle + dir * reach * 0.5, stats["color"], 4.0, 7.0, 0.2)


## Rakete mit Rauchspur, explodiert bei Treffer, an Wänden oder am Ende der Reichweite.
func _rocket(agent, stats: Dictionary, muzzle: Vector3, aim: Vector3) -> void:
	var dir := (aim - muzzle).normalized()
	var visual := _make_rocket_visual(muzzle, dir, stats["color"])   # Multiplayer Stufe 3: auch beim Mitspieler (net_proj_start)
	var node: Node3D = visual[0]
	var trail: Node3D = visual[1]
	# Ein Psycho lenkt nicht auf das Auto unter dem Mauszeiger – er ballert ins Blaue
	var wild: bool = agent != null and agent == _wild_shooter
	var lock = null if wild else _rocket_lock(agent)
	# Die Flugstrecke steht beim Abschuss fest (Höhenzuschlag von der Mündung zum Zielpunkt) – unterwegs
	# wird sie nicht neu gerechnet, sonst würde die Rakete im Sinkflug immer weiter fliegen. Eine GELENKTE
	# Rakete bekommt einen Zuschlag: Ihre Kurve ist länger als die Gerade, ohne ihn ginge ihr genau vor dem
	# ausweichenden Ziel die Strecke aus.
	var reach: float = WeaponStats.range_with_height(stats, muzzle, aim)
	if lock != null:
		reach *= Config.ROCKET_LOCK_REACH
	_projectiles.append({"node": node, "kind": "rocket", "dir": dir, "speed": stats["speed"], "travelled": 0.0,
		"reach": reach, "stats": stats, "agent": agent, "trail": trail, "lock": lock, "wild": wild})
	if net_bus != null:   # Multiplayer Stufe 3: PROJ (Art 0 Rakete), Ziel = Zielpunkt der Richtung
		_net_proj_seq = (_net_proj_seq + 1) & 0xFFFF
		_projectiles[_projectiles.size() - 1]["nid"] = _net_proj_seq
		_projectiles[_projectiles.size() - 1]["nst_dir"] = dir
		net_bus.call("proj_start", 0, _net_weapon(agent, stats), agent, muzzle, aim, float(stats["speed"]), _net_proj_seq)
	if combat_rules != null: combat_rules.missile_warn(agent, aim, stats, muzzle)   # EIN REGELWERK (E-R) (2026-11-23): MISSILE INBOUND (W2) für JEDEN Schützen, auch NPC – die Ziele (andere Seite) wählt CombatRules


## Bild einer Rakete (Multiplayer Stufe 3, aus _rocket gezogen; Host und Mitspieler): Gehäuse als leuchtende Kapsel, Fahne und
## Abschussblitz. Rückgabe [Gehäuse-Knoten, Fahne]. Senkrecht nach oben (Drohne direkt über dem Schützen): look_at mit Vector3.UP
## als Hochachse bricht mit "Up vector and direction are aligned" ab, und die Rakete behielte ihre Anfangslage – die Fahne qualmte
## dann quer. Die Fahne hängt NICHT am Geschoss: eigener Knoten in Weltkoordinaten, dem die Rakete je Frame nur NACHGEFÜHRT wird.
## Genau deshalb überlebt sie den Einschlag, bei dem das Geschoss queue_free() bekommt. Düsenflamme und Schublicht sitzen
## ebenfalls dort – sie gehören zum Triebwerk, nicht zum Gehäuse.
func _make_rocket_visual(muzzle: Vector3, dir: Vector3, color: Color) -> Array:
	var node := Node3D.new()
	node.top_level = true
	add_child(node)
	node.global_position = muzzle
	var body := MeshInstance3D.new()
	var capsule := CapsuleMesh.new()
	capsule.radius = 0.08
	capsule.height = 0.5
	body.mesh = capsule
	body.rotation.x = PI / 2.0
	body.material_override = _materials.emissive(color, 6.0)
	node.add_child(body)
	node.look_at(muzzle + dir, Vector3.RIGHT if absf(dir.y) > 0.98 else Vector3.UP)
	var trail := Fx.rocket_trail(self, color)
	trail.global_transform = node.global_transform
	Fx.rocket_launch(self, muzzle, dir, color)
	return [node, trail]


## Bild einer Granate im Flug (Multiplayer Stufe 3, aus _throw gezogen; Host und Mitspieler): leuchtende Kugel.
func _make_grenade_visual(start: Vector3, color: Color) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = MeshFactory.sphere(0.09, 0.18)
	node.material_override = _materials.emissive(color, 4.0)
	node.top_level = true
	add_child(node)
	node.global_position = start
	return node


## Lenkziel einer Rakete: das Fahrzeug oder die Drohne UNTER DEM MAUSZEIGER – genau das, was auch
## _current_aim() als Zielpunkt liefert. Die Rakete fliegt also dem hinterher, was das Visier anzeigt, und
## nicht irgendetwas anderem. Fußgänger sind ausdrücklich nicht dabei: Auf einen Menschen zielt man selbst,
## und eine Rakete, die einem Passanten um die Ecke nachfliegt, nähme dem Schuss jede Wucht.
##
## NUR für Agenten des Spielers. Punks, fremde Agenten und die Wachen der Zentralen schießen den Launcher
## über DIESELBE Funktion (_update_firing, aus npc_combat gerufen) – ließe man sie hier mit, lenkte ihre
## Rakete quer durch die halbe Stadt auf das Auto unter dem Mauszeiger des Spielers. Einen zweiten
## Codepfad, an dem man das sonst abfangen könnte, gibt es nicht.
func _rocket_lock(agent):
	if _is_npc_shooter(agent):
		return null
	var pa := _aim_of(agent)   # Multiplayer Stufe 0: das Ziel unter dem Zeiger SEINES Spielers
	if pa.drone != null and drones != null and drones.alive(pa.drone):
		return {"drone": pa.drone, "car": null}
	if pa.spider != null and spiders != null and spiders.alive(pa.spider):
		return {"drone": null, "car": null, "spider": pa.spider}
	# Nie den eigenen Wagen aufschalten – wer darin sitzt, schösse auf sich selbst (siehe _resolve_aim)
	if pa.car != null and _traffic.cars.has(pa.car) and pa.car.occupants.is_empty():
		return {"drone": null, "car": pa.car}
	return null


## Wo das Lenkziel JETZT ist und wie nah die Rakete heran muss, damit der Annäherungszünder auslöst. Leere
## Rückgabe, sobald das Ziel weg ist (abgeschossen, ausgebrannt, aus der Verwaltung gefallen) – die Rakete
## fliegt dann geradeaus weiter, statt auf einen toten Verweis zu zeigen. Geprüft wird JEDEN Frame.
func _rocket_goal(lock) -> Dictionary:
	if lock == null:
		return {}
	if lock["drone"] != null:
		if drones == null or not drones.alive(lock["drone"]):
			return {}
		return {"point": drones.aim_point(lock["drone"]), "fuse": Config.ROCKET_FUSE}
	# MILITÄRSPINNE: gelenkt wird auf die Rumpfmitte, der Zünder misst aber zur RUMPFHAUT (siehe _update_projectiles, Schlüssel
	# "spider") – zur Mitte gemessen zündete eine Rakete bei einem 6,4 m langen Rumpf entweder schon im Panzer oder Meter davor.
	var spider = lock.get("spider")
	if spider != null:
		if spiders == null or not spiders.alive(spider):
			return {}
		return {"point": spiders.aim_point(spider), "fuse": Config.ROCKET_FUSE, "spider": spider}
	var car = lock["car"]
	if car == null or not _traffic.cars.has(car) or not is_instance_valid(car.node):
		return {}
	# Beim Auto kommt die halbe Wagenbreite dazu: Der Zünder misst zur MITTE, und ein Bus ist 2 m breit –
	# sonst zündet er erst tief im Blech oder gar nicht.
	return {"point": car.node.global_position + Vector3.UP * 0.5, "fuse": Config.ROCKET_FUSE + car.half_width}


## Granate im Bogen zum Ziel (max. Reichweite), Wirkung beim Aufprall.
## MILITÄRSPINNE unter dem Zeiger (Nutzer 05.10.: Schwachstelle oben – „drop explosives on it“): Die Granate fällt im Bogen
## auf ihren RÜCKEN (spiders.top_point) und folgt ihr im Flug, statt neben ihren Füßen auf der Straße zu landen. Die
## Explosion liegt dann über dem Rumpf und drückt von oben auf ihn – spiders.damage rechnet den Treffer von oben.
func _throw(agent, stats: Dictionary, muzzle: Vector3, aim: Vector3) -> void:
	var start := muzzle
	var target := aim
	var flat := Vector3(target.x - start.x, 0.0, target.z - start.z)
	var reach := WeaponStats.range_with_height(stats, start, aim)  # von oben fliegt die Granate weiter
	var spider = _spider_of_aim(aim)
	if flat.length() > reach:
		target = start + flat.normalized() * reach
		spider = null
	if spider != null:
		target = spiders.top_point(spider)
	else:
		target = _ground_at(target)
	var node := _make_grenade_visual(start, stats["color"])   # Multiplayer Stufe 3: auch beim Mitspieler (net_proj_start)
	var duration := 0.5 + start.distance_to(target) / 20.0
	var grenade := {"node": node, "kind": "grenade", "from": start, "to": target, "time": 0.0,
		"duration": duration, "stats": stats, "agent": agent}
	if spider != null:
		grenade["spider"] = spider
	_projectiles.append(grenade)
	if net_bus != null:   # Multiplayer Stufe 3: PROJ (Art 1 Granate/Wurf), Ziel = Landepunkt, Flugzeit in s
		_net_proj_seq = (_net_proj_seq + 1) & 0xFFFF
		grenade["nid"] = _net_proj_seq
		net_bus.call("proj_start", 1, _net_weapon(agent, stats), agent, start, target, duration, _net_proj_seq)
	# Warnung an die Umstehenden mit der VORAUSGESAGTEN Landestelle: fuse = Flugzeit, bei Ladung und Atomgranate
	# plus deren Zünder (die Ladung meldet sich beim Aufsetzen in _place_charge noch einmal).
	var until := duration
	var payload: Variant = stats.get("payload", "")
	if payload == "charge" or payload == "nuke":
		until += float(stats.get("fuse", 10.0))
	grenade_thrown.emit(target, float(stats.get("radius", 6.0)), until, agent)


func _update_projectiles(delta: float) -> void:
	var seeker := cos(deg_to_rad(Config.ROCKET_SEEKER_DEG))
	var frame_delta := delta   # ZEITBLASE (time_bubbles.gd): je Geschoss läuft delta unten mit dem Zeitfaktor an seinem Ort
	var warping: bool = bubbles != null and bubbles.has_bubbles()
	for p in _projectiles.duplicate():
		var node: Node3D = p["node"]
		delta = frame_delta * (bubbles.warp_at(node.global_position) if warping else 1.0)   # Rakete/Granate in Zeitlupe
		_wild_shooter = null
		if p["kind"] == "rocket":
			# Rakete eines Psychos: Flugbahn und Explosion laufen wie sein Schuss (psycho_fire) – Kameraden
			# stehen nicht mehr unter Schutz, Treffer auf sie zählen als Treffer
			if p.get("wild", false) and is_instance_valid(p["agent"]):
				_wild_shooter = p["agent"]
			var step: float = p["speed"] * delta
			var from := node.global_position
			# LENKUNG. Erst drehen, dann prüfen, dann bewegen. Nur in dieser Reihenfolge laufen Prüfstrahl
			# und Bewegung über DIESELBE Richtung – sonst entsteht zwischen geprüftem und geflogenem Weg
			# eine Lücke, durch die die Rakete durch eine Hausecke rutscht.
			var goal := _rocket_goal(p["lock"])
			if goal.is_empty():
				p["lock"] = null
			else:
				var to: Vector3 = goal["point"] - from
				var dist := to.length()
				var want := to / maxf(dist, 0.0001)
				var kurs: float = want.dot(p["dir"])
				if kurs < seeker:
					# SUCHERGRENZE und zugleich die Sicherung gegen die eigene Truppe: Fällt das Ziel
					# seitlich aus dem Kegel, ist die Lenkung ENDGÜLTIG aus. Ohne sie dürfte die Rakete
					# beliebig weit herumziehen und mit 4,5 m Sprengradius über die eigenen Leute
					# zurückkommen – _blast läuft mit include_agents, Agenten nehmen halben Schaden.
					p["lock"] = null
				else:
					var achse: Vector3 = (p["dir"] as Vector3).cross(want)
					if achse.length_squared() > 0.000001:
						var winkel := acos(clampf(kurs, -1.0, 1.0))
						p["dir"] = (p["dir"] as Vector3).rotated(achse.normalized(),
							minf(winkel, Config.ROCKET_TURN_RATE * delta)).normalized()
						node.look_at(from + p["dir"],
							Vector3.RIGHT if absf(p["dir"].y) > 0.98 else Vector3.UP)
						if net_bus != null and p.has("nid"):
							_net_steer(p, from, false)   # Multiplayer Stufe 3: PROJ_STEER (> 2°, höchstens 10 Hz)
				# ANNÄHERUNGSZÜNDER. Der Trefferzylinder einer Flugstreife ist 1,75 m breit und 1,10 m HOCH,
				# und geprüft wird der Abstand am nächsten Punkt der Geraden – ein steil von unten kommender
				# Strahl geht an dem schmalen Band vorbei. Statt die Drohnenprüfung umzubauen, zündet die
				# gelenkte Rakete in Zielnähe von selbst. So macht es eine echte Lenkwaffe.
				# Bei der SPINNE zählt der Abstand zur Rumpfhaut, und die Rakete geht dort hoch, wo SIE ist: Von einem Dach
				# kommend also über dem Rücken – genau daran erkennt spiders.damage (Teil "blast") den Treffer von oben.
				var naehe := dist
				var knall: Vector3 = goal["point"]
				if goal.has("spider"):
					naehe = from.distance_to(spiders.nearest_point(goal["spider"], from))
					knall = from
				if naehe <= float(goal["fuse"]):
					_projectiles.erase(p)
					if net_bus != null and p.has("nid"):
						net_bus.call("proj_end", int(p["nid"]), from, 0)   # Multiplayer Stufe 3: PROJ_END (Zünder)
					Fx.rocket_trail_release(p["trail"])
					node.queue_free()
					_explode(knall, p["stats"]["radius"], p["stats"]["damage"], p["agent"], true, 1, true)
					continue
			# SCHWARZE LÖCHER (Wunsch 2026-10-05: „Das schwarze Loch soll auch Schüsse ablenken.“): Die Rakete fliegt im Bogen um
			# das Loch wie eine Masse durch ein Schwerefeld (holes.steer) – nach der Lenkung und vor dem Prüfstrahl, aus demselben
			# Grund wie oben. Gerät sie in den Schatten, ist sie VERSCHLUCKT, ohne Explosion: Was hinter dem Horizont geschieht,
			# kommt nicht heraus (wie die verschluckte Kugel, _shot_trace). Und 4,5 m Sprengradius mitten im Loch zerrissen zur
			# Unzeit alles, was dort kreist – das Loch hat sein eigenes Ende (Kollaps-Explosion). So wird es ein Schild gegen Raketen.
			if holes != null and holes.has_holes():
				var bent: Vector3 = holes.steer(from, p["dir"], float(p["speed"]), delta)
				if bent == Vector3.ZERO:
					_projectiles.erase(p)
					if net_bus != null and p.has("nid"):
						net_bus.call("proj_end", int(p["nid"]), from, 1)   # Multiplayer Stufe 3: PROJ_END verschluckt
					Fx.rocket_trail_release(p["trail"])
					node.queue_free()
					holes.swallowed_at(from, true)
					continue
				if bent != p["dir"]:
					p["dir"] = bent
					node.look_at(from + bent, Vector3.RIGHT if absf(bent.y) > 0.98 else Vector3.UP)
			# SCHUTZKUPPEL (domes.gd): Die Rakete prallt an der Außenhaut ab und fliegt gespiegelt weiter; die Lenkung ist damit aus
			if domes != null and domes.has_domes():
				var bounce: Dictionary = domes.entry(from, p["dir"], step + 0.3)
				if not bounce.is_empty():
					var normal: Vector3 = bounce["normal"]
					p["dir"] = Domes.reflect(p["dir"], normal)
					p["lock"] = null
					p["travelled"] += float(bounce["distance"])
					node.global_position = (bounce["at"] as Vector3) + normal * 0.1
					node.look_at(node.global_position + p["dir"], Vector3.RIGHT if absf(p["dir"].y) > 0.98 else Vector3.UP)
					p["trail"].global_transform = node.global_transform
					domes.ripple(bounce["dome"], bounce["at"])
					if net_bus != null and p.has("nid"):
						_net_steer(p, node.global_position, true)   # Multiplayer Stufe 3: PROJ_STEER nach Kuppel-Abprall
					continue
			var hit := _trace(from, p["dir"], step + 0.3, p["agent"])
			p["travelled"] += step
			if hit["hit"] or p["travelled"] >= p["reach"]:
				_projectiles.erase(p)
				if net_bus != null and p.has("nid"):   # Multiplayer Stufe 3: PROJ_END (Einschlag oder Reichweite)
					net_bus.call("proj_end", int(p["nid"]), hit["point"] if hit["hit"] else from, 0)
				# ERST die Fahne abhängen, DANN das Geschoss löschen: Sie hört auf zu qualmen und räumt
				# sich selbst auf, überlebt den Einschlag aber um ihre Lebensdauer – die Explosion läuft
				# vor einer stehenden Rauchsäule ab statt vor einem leeren Stück Straße.
				Fx.rocket_trail_release(p["trail"])
				node.queue_free()
				_explode(hit["point"] if hit["hit"] else from, p["stats"]["radius"], p["stats"]["damage"], p["agent"], true, 1, true)
			else:
				node.global_position = from + p["dir"] * step
				# Die Fahne folgt der LAGE der Rakete, nicht nur ihrem Ort. Das gehört ans ENDE des Blocks,
				# hinter die Lenkung – sonst qualmt eine kurvende Rakete quer.
				p["trail"].global_transform = node.global_transform
		else:
			p["time"] += delta
			if p.has("spider"):
				# Granate auf eine Spinne: folgt ihrem Rücken; stirbt sie im Flug, fällt die Granate auf den Boden darunter
				if spiders != null and spiders.alive(p["spider"]):
					p["to"] = spiders.top_point(p["spider"])
				else:
					p.erase("spider")
					p["to"] = _ground_at(p["to"] + Vector3.DOWN * 2.0, (p["to"] as Vector3).y - 3.0)
			var t: float = clampf(p["time"] / p["duration"], 0.0, 1.0)
			var from_pos: Vector3 = p["from"]
			var to_pos: Vector3 = p["to"]
			var arc := sin(t * PI) * (1.5 + from_pos.distance_to(to_pos) * 0.25)
			var before := node.global_position
			node.global_position = from_pos.lerp(to_pos, t) + Vector3.UP * arc
			# SCHUTZKUPPEL (domes.gd): Die Granate prallt an der Außenhaut ab und fliegt einen neuen Bogen nach außen
			if domes != null and domes.has_domes() and t < 1.0:
				var seg := node.global_position - before
				var seg_len := seg.length()
				var bounce: Dictionary = domes.entry(before, seg / seg_len, seg_len) if seg_len > 0.001 else {}
				if not bounce.is_empty():
					var normal: Vector3 = bounce["normal"]
					var at: Vector3 = bounce["at"]
					var away := Domes.reflect(seg / seg_len, normal)
					var flat := Vector3(away.x, 0.0, away.z)
					if flat.length_squared() < 0.04:
						flat = Vector3(normal.x, 0.0, normal.z)
					var carry := clampf(Vector2(to_pos.x - at.x, to_pos.z - at.z).length(), 4.0, 14.0)
					p["from"] = at + normal * 0.2
					p["to"] = _ground_at(at + flat.normalized() * carry)
					p["time"] = 0.0
					p["duration"] = 0.4 + (p["from"] as Vector3).distance_to(p["to"]) / 20.0
					p.erase("spider")
					node.global_position = p["from"]
					domes.ripple(bounce["dome"], at)
					if net_bus != null and p.has("nid"):   # Multiplayer Stufe 3: Abprall = alter Bogen endet, neuer beginnt
						net_bus.call("proj_end", int(p["nid"]), at, 2)
						_net_proj_seq = (_net_proj_seq + 1) & 0xFFFF
						p["nid"] = _net_proj_seq
						net_bus.call("proj_start", 1, _net_weapon(p["agent"], p["stats"]), p["agent"], p["from"], p["to"],
							float(p["duration"]), _net_proj_seq)
					continue
			if t >= 1.0:
				_projectiles.erase(p)
				if net_bus != null and p.has("nid"):
					net_bus.call("proj_end", int(p["nid"]), p["to"], 0)   # Multiplayer Stufe 3: PROJ_END Granate gelandet
				node.queue_free()
				_grenade_payload(p["stats"], p["to"], p["agent"], p["to"] - p["from"])
	_wild_shooter = null


## throw_dir: Flugrichtung der Granate – die Dose der Rauchgranate rollt darin weiter.
func _grenade_payload(stats: Dictionary, pos: Vector3, agent, throw_dir := Vector3.ZERO) -> void:
	match stats["payload"]:
		"knockout", "psycho":
			var cloud_life := float(stats.get("cloud", stats["duration"]))   # EIN REGELWERK (E-R) (2026-11-23): G1 – für JEDEN Werfer (keine Versus-Kürzung mehr)
			var psycho: bool = stats["payload"] == "psycho"
			# RAUCHGRANATE: grau, quillt aus einer Dose am Boden (Fx.smoke_grenade). Die Dose ist ein PHYSIKKÖRPER
			# (Wunsch 2026-09-25): Kugeln stoßen sie an, Explosionen schleudern sie weg – der Strahl wandert mit,
			# neuer Rauch quillt dort, wo sie gerade liegt, und die Betäubungszone rückt nach (_update_gas).
			var ground := _ground_at(pos + Vector3.UP * 0.5, pos.y)
			var can := _smoke_can(ground, cloud_life, throw_dir, "psycho_gas" if psycho else "knockout_gas")
			var fx: Dictionary = Fx.smoke_grenade(self, ground, stats["radius"], cloud_life, can,
				Fx.PSYCHO_SMOKE_COLOR if psycho else Fx.SMOKE_GRENADE_COLOR,
				Fx.PSYCHO_SMOKE_SHADE if psycho else Fx.SMOKE_GRENADE_SHADE)
			if _sfx != null:
				_sfx.play_file_at(Config.SFX_SMOKE_GRENADE, ground, 0.03)  # Knall und Zischen beim Losgehen
			if net_bus != null:   # Multiplayer Stufe 3: FX SMOKE (2, Betäubung) bzw. GAS (3, Psycho), a = Radius, b = Lebensdauer
				net_bus.call("fx", 3 if psycho else 2, ground, float(stats["radius"]), cloud_life, null)
			# Die Ballen lösen sich ab cloud_life − 4 s auf – so lange wirkt die Wolke auch
			# Wirkt, solange Rauch zu sehen ist: Getroffen wird, wer einen Ballen BERÜHRT (DustCloud.touches)
			var gas := {"pos": ground, "radius": float(stats["radius"]), "time": cloud_life + 2.0,
				"stun": float(stats["duration"]), "tick": 0.0, "age": 0.0, "can": can, "jet": fx.get("jet"),
				"cloud": fx.get("cloud"), "effect": "psycho" if psycho else "stun"}
			gas["agent"] = agent   # EIN REGELWERK (E-R) (2026-11-23): Werfer immer (R4 stun_allowed, nur im Paar)
			_gas.append(gas)
			_gas_contact(gas)  # wer beim Aufschlag drinsteht, sofort
		"charge":
			_place_charge(agent, stats, pos)
		"nuke":
			# kurzer Zünder, dann die ganz große Explosion
			var fused := {"pos": pos, "time": stats["fuse"], "stats": stats, "agent": agent, "nuke": true, "ion": false, "node": null, "beep": 99.0}
			NetIds.assign_dict(fused)   # Multiplayer Stufe 0: Spiel-ID der Ladung (charge_by_id)
			_charges.append(fused)


# ==============================================================================
#  SPRENGSTOFF, MINEN, DRAHT
# ==============================================================================

## Ladung ablegen: High Explosive (ion = false) oder Ion Mine (ion = true). Beide sind Zeitbomben mit
## stats["fuse"] Sekunden, piepen immer schneller (BEEP_*) und gehen hoch, wenn der Zünder abläuft, jemand
## darauf schießt (_trace -> _apply_hit), ein Flammenstrahl sie erfasst (_flame) oder eine Explosion in der
## Nähe sie mitreißt (_chain_charges). at: Zielpunkt einer geworfenen Ladung (NPCs), sonst vor den Füßen.
## Die Ion Mine war früher eine Annäherungsmine; seit sie eine Zeitbombe ist, liegt sie wie die Ladung
## vor dem Agenten (LAY_AHEAD, dort, wo die Hand beim Bücken den Boden erreicht) statt unter ihm.
## Beim Aufsetzen das Ablegegeräusch der Waffen (weapon_drops.place) – auch für eine geworfene Ladung.
func _place_charge(agent, stats: Dictionary, at := Vector3.INF, ion := false) -> void:
	var pos := _ground_at(agent.global_position - agent.global_transform.basis.z * LAY_AHEAD if at == Vector3.INF else at)
	if _sfx != null:
		_sfx.play_file_at(Config.SFX_WEAPON_DROP, pos, 0.08)
	var node := WeaponModel.build("ion_mine" if ion else "high_explosive", _materials)
	node.scale = Vector3.ONE * (1.8 if ion else 1.5)
	add_child(node)
	node.global_position = pos + Vector3.UP * 0.05
	var lamp := _fuse_lamp(node, stats, ion, pos, false)
	var fuse := float(stats.get("fuse", 10.0))
	# Der erste Ton kommt kurz nach dem Ablegegeräusch (stats "sounds"), nicht darauf.
	var c := {"pos": pos, "time": fuse, "fuse": fuse, "stats": stats, "agent": agent, "nuke": false,
		"ion": ion, "node": node, "led": lamp[0], "light": lamp[2], "beep": 0.5, "blink": 0.0}
	NetIds.assign_dict(c)   # Multiplayer Stufe 0: Spiel-ID der Ladung (charge_by_id)
	_charges.append(c)
	if net_bus != null:   # Multiplayer Stufe 3b: CHARGE_PLACE (Art 0 HE, 1 Ion; Zünder und Rest gleich)
		net_bus.call("charge_place", int(c["net_id"]), 1 if ion else 0, agent, pos, fuse, fuse)
	grenade_thrown.emit(pos, float(stats.get("radius", 6.0)), fuse, agent)


## Zünderlampe einer Ladung: eigenes Material je Ladung, weil ihre Leuchtkraft im Takt des Warntons pulsiert
## (material_library.emissive ist gecacht und geteilt). Dazu ein kleines Licht, das bei jedem Ton den
## Boden anstrahlt – EIN Licht je Ladung, das nur an- und ausgeht, statt je Ton ein neues (Fx.flash).
## floating = Bombe aus weapon_drops (_arm_drop): Der Körper kippt und rollt, die Lampe hängt darum NICHT am Modell, sondern schwebt
## als top_level über seiner Mitte (_update_charges führt sie nach) – sonst läge sie nach dem Fall womöglich unter der Bombe.
## Liefert [Material, Lampe, Licht].
func _fuse_lamp(node: Node3D, stats: Dictionary, ion: bool, pos: Vector3, floating: bool) -> Array:
	var color: Color = stats["color"] if ion else Color(1.0, 0.1, 0.1)
	var led_mat := StandardMaterial3D.new()
	led_mat.albedo_color = color.darkened(0.6)
	led_mat.emission_enabled = true
	led_mat.emission = color
	led_mat.emission_energy_multiplier = LED_IDLE
	var sphere := SphereMesh.new()
	sphere.radius = 0.022
	sphere.height = 0.044
	sphere.radial_segments = 8
	sphere.rings = 4
	var led := MeshInstance3D.new()
	led.mesh = sphere
	led.material_override = led_mat
	led.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if floating:
		led.top_level = true
		led.scale = Vector3.ONE * 1.5   # so groß wie auf einer gelegten Ladung (deren Modell ist 1,5-fach)
		node.add_child(led)
		led.global_position = pos + Vector3.UP * DROP_BOMB_LED_HEIGHT
	else:
		led.position = Vector3.UP * (0.03 if ion else 0.08)
		node.add_child(led)
	var light := OmniLight3D.new()
	light.top_level = true  # nicht mit der Modellgröße skalieren
	light.light_color = color
	light.omni_range = BLINK_RANGE
	light.shadow_enabled = false
	light.light_energy = 0.0
	light.visible = false
	node.add_child(light)
	light.global_position = pos + Vector3.UP * 0.35
	return [led_mat, led, light]


## Physikkörper der scharfen Bomben aus weapon_drops (_arm_drop) – sie stehen nicht mehr in weapon_drops.drops. Das Schwarze Loch
## (black_holes.gd) reißt sie trotzdem mit hinein wie jede liegende Waffe; die Ladung folgt ihrem Körper überallhin.
func armed_bomb_bodies() -> Array:
	var out: Array = []
	for c in _charges:
		if c.has("body") and is_instance_valid(c["body"]):
			out.append(c["body"])
	return out


## Beim Tod herausgefallene Bombe (weapon_drops.bomb_spilled): sofort scharf, voller Zünder (stats "fuse"), piept gleich los. Der
## Leger ist der Tote – wie bei einer Ladung, deren Leger inzwischen gestorben ist (_detonate_charge). Die Umstehenden laufen
## auseinander wie vor jeder gelegten Ladung (grenade_thrown) – sofort von der Hand aus und noch einmal, wo sie liegen bleibt
## ("warn", _update_charges): Nach einem Explosionstod fliegt sie 3–5 m weit, die erste Warnung läge dann neben der Bombe.
func _on_bomb_spilled(drop, person) -> void:
	# REMOTE EXPLOSIVE (remote_bombs.gd): Sie hat keinen Zeitzünder – sie fällt lose und unscharf heraus und piept nicht. Beschießbar
	# bleibt sie trotzdem (weapon_drops.bombs: Schuss, Explosion und Flamme zünden sie über _arm_drop mit kurzer Zeit).
	if drop != null and String(drop.weapon_id) == RemoteBombs.WEAPON_ID:
		return
	var c := _arm_drop(drop, -1.0, person)
	if not c.is_empty():
		c["warn"] = true
		grenade_thrown.emit(c["pos"], float((c["stats"] as Dictionary).get("radius", 6.0)), float(c["time"]), person)


## Eine liegende Bombe aus weapon_drops (Drop) wird zur Ladung in _charges: Der Drop verlässt die Liste (weapon_drops.release), sein
## Physikkörper bleibt und IST jetzt die Ladung – sie liegt, rollt und fliegt weiter, wie der Körper es tut ("body", _update_charges).
## time < 0: voller Zünder (Tod); sonst so viele Sekunden (Schuss 0 = im nächsten Bild, Kette/Flamme kurz). agent: wem die Explosion
## zählt. {} = keine (mehr) liegende Bombe – schon gezündet, aufgehoben, von der Müllabfuhr geholt.
func _arm_drop(drop, time: float, agent) -> Dictionary:
	if weapon_drops == null or drop == null or not weapon_drops.bombs.has(drop) or not is_instance_valid(drop.node):
		return {}
	weapon_drops.release(drop)
	var node: Node3D = drop.node
	var ion: bool = drop.weapon_id == "ion_mine"
	var stats: Dictionary = WeaponStats.of(drop.weapon_id)
	var pos: Vector3 = node.global_position
	var lamp := _fuse_lamp(node, stats, ion, pos, true)
	var fuse := float(stats.get("fuse", 10.0))
	var c := {"pos": pos, "time": fuse if time < 0.0 else time, "fuse": fuse, "stats": stats, "agent": agent, "nuke": false,
		"ion": ion, "node": node, "body": node, "led": lamp[0], "led_node": lamp[1], "light": lamp[2],
		"beep": DROP_BOMB_FIRST_BEEP, "blink": 0.0}
	NetIds.assign_dict(c, NetIds.of(drop))   # Multiplayer Stufe 0: die scharfe Bombe behält die ID des Fundstücks (sonst Spiel-ID)
	_charges.append(c)
	return c


## Ladung zu einer Netz-ID (NetIds.assign_dict: gelegte Ladung, Atomgranate im Zünder, scharfe Bombe, Remote Explosive) – {} wenn keine.
## Multiplayer Stufe 0: Ladungen sind Dictionaries und stehen nicht im ID-Register; combat sucht selbst.
func charge_by_id(id: int) -> Dictionary:
	if id == 0:
		return {}
	for c in _charges:
		if int(c.get("net_id", 0)) == id:
			return c
	return {}


## Agent legt eine Ladung: Er bleibt stehen, bückt sich (walker.place_down – dieselbe Bewegung wie beim
## Ablegen einer Waffe, weapon_drops.drop_from), und erst wenn die Hand unten ist (LAY_REACH), liegt die
## Ladung am Boden. Wer in der Zwischenzeit stirbt oder umgeworfen wird, legt nichts ab.
func _lay_charge(agent, stats: Dictionary, ion: bool) -> void:
	if agent.get("place_down") == null:
		_place_charge(agent, stats, Vector3.INF, ion)  # keine Figur mit Rig: sofort
		return
	agent.move_to(agent.global_position)  # HALT (walker.move_to): Wer sich bückt, läuft nicht weiter
	agent.place_down = agent.PLACE_TIME
	_laying.append({"agent": agent, "stats": stats, "ion": ion, "time": LAY_REACH})


## Rechtsklick eines Agenten mit High Explosive / Ion Mine: Ablegestelle = Bodenpunkt unter der Maus. Ein
## neuer Rechtsklick ersetzt den alten Auftrag, ein Linksklick hebt ihn auf (cancel_lay_for_selection).
func _order_lay(gun: Gun, stats: Dictionary, aim: Vector3) -> void:
	var agent = gun.agent
	# Ein offener Gang zu einer Leiche (corpse_haul, alle 0,6 s neu gesetzt) zöge ihn sonst im Zickzack zwischen beiden Zielen hin und her
	if corpse_haul != null and is_instance_valid(corpse_haul):
		corpse_haul.cancel_grab(agent)
	var target := _ground_at(_below_spider_aim(aim), agent.global_position.y)
	_lay_orders[agent] = {"gun": gun, "stats": stats, "ion": stats["kind"] == "mine", "target": target,
		"weapon": agent.weapon_name, "time": 0.0, "repath": 0.0, "bending": false, "bend": 0.0, "at": target}
	var weg := Vector2(target.x - agent.global_position.x, target.z - agent.global_position.z).length()
	if weg > LAY_ARRIVE and _sfx != null and owned_locally(agent):   # Rückmeldung nur an den lokalen Spieler (Multiplayer Stufe 0)
		_sfx.play(Config.SFX_GO_THERE)  # dieselbe Rückmeldung wie beim Gang zu einer Waffe
	elif weg > LAY_ARRIVE and net_bus != null and banner != null and banner.has_method("post_for"):
		banner.call("post_for", agent, "", Color.WHITE, 0.0, Config.SFX_GO_THERE)   # Multiplayer Stufe 3: Ton beim Spieler des Agenten


## Jeder Linksklick der Auswahl hebt ihre Ablege-Gänge auf (main.gd, wie persuade_orders). Wer sich schon
## bückt, legt die Ladung noch ab – die Hand ist unten, und das Magazin ist schon verbraucht.
## agents (Multiplayer Stufe 0): die Agenten des Befehls (verbs_world, Präambel eines Klicks) – nicht die Auswahl.
func cancel_lay_for(agents: Array) -> void:
	if _squad == null:
		return
	if razor != null:
		razor.cancel_for(agents)   # ein Razor Wire endet dort, wo der Agent steht
	if remote_bombs != null:
		remote_bombs.cancel_for(agents)   # Remote Explosive: Anheft-Gang und Einsammeln enden
	for agent in agents:
		if _lay_orders.has(agent) and not _lay_orders[agent]["bending"]:
			_lay_orders.erase(agent)


## Hülle für Altaufrufer: die Auswahl des lokalen Trupps
func cancel_lay_for_selection() -> void:
	if _squad == null:
		return
	cancel_lay_for(_squad.selected_agents())


func _update_lay_orders(delta: float) -> void:
	for agent in _lay_orders.keys():
		if not is_instance_valid(agent):
			_lay_orders.erase(agent)
			continue
		var o: Dictionary = _lay_orders[agent]
		if o["bending"]:
			o["bend"] -= delta
			if o["bend"] <= 0.0:
				_lay_orders.erase(agent)
				if agent.is_alive() and not agent.is_down and agent.in_vehicle == null:
					_place_charge(agent, o["stats"], o["at"], o["ion"])
			continue
		# Tot, umgeworfen, eingestiegen, Waffe gewechselt: Auftrag verfällt, verbraucht ist noch nichts.
		if not agent.is_alive() or agent.is_down or agent.in_vehicle != null or agent.weapon_name != o["weapon"] \
				or is_psycho(agent):
			_lay_orders.erase(agent)
			continue
		if agent.has_method("is_on_script_path") and agent.is_on_script_path():
			continue   # auf der Kiosktreppe: kein Bücken auf den Stufen, kein Laufziel neben der Bahn – danach geht es weiter
		o["time"] += delta
		if o["time"] > LAY_TIMEOUT:
			_lay_orders.erase(agent)
			agent.move_to(agent.global_position)
			continue
		var target: Vector3 = o["target"]
		var flach := Vector2(target.x - agent.global_position.x, target.z - agent.global_position.z)
		var weg := flach.length()
		var gleiche_ebene := absf(target.y - agent.global_position.y) < 1.5
		var am_ende: bool = agent.nav_agent != null and agent.nav_agent.is_navigation_finished() and o["time"] > 0.5
		if gleiche_ebene and weg <= LAY_ARRIVE:
			_start_lay(agent, o, target)
			continue
		if gleiche_ebene and am_ende and weg <= LAY_ARRIVE_STUCK:
			# Näher lässt ihn die Navigation nicht heran: so weit Richtung Ziel, wie die Hand reicht
			var dir := Vector3(flach.x, 0.0, flach.y) / maxf(weg, 0.001)
			_start_lay(agent, o, _ground_at(agent.global_position + dir * LAY_AHEAD, agent.global_position.y))
			continue
		# Das Ziel immer wieder setzen: Ein einmaliges move_to geht verloren, sobald irgendetwas anderes den
		# Agenten anfasst (Ankunftslogik des Trupps, Ausweichen) – siehe weapon_drops._run_errand.
		o["repath"] -= delta
		if o["repath"] <= 0.0:
			o["repath"] = LAY_REPATH
			agent.move_to(_navigation.closest_point(target) if _navigation != null else target)


## Angekommen: stehen bleiben, bücken; wenn die Hand unten ist (LAY_REACH), liegt die Ladung bei "at".
## Erst JETZT zählt es als Schuss: Magazin, Alarm für die Passanten, Meldung an Fahndung und Fraktionen.
func _start_lay(agent, o: Dictionary, at: Vector3) -> void:
	agent.move_to(agent.global_position)  # HALT (walker.move_to)
	agent.place_down = agent.PLACE_TIME
	o["bending"] = true
	o["bend"] = LAY_REACH
	o["at"] = at
	var gun: Gun = o["gun"]
	_spend_shot(gun, o["stats"])
	gun.cooldown = float(o["stats"].get("interval", 0.5))
	gun.alarm_timer = 0.5
	_alarm(agent.global_position, PANIC_RADIUS)
	shots_fired.emit(agent, agent.global_position)


func _update_charges(delta: float) -> void:
	for i in range(_laying.size() - 1, -1, -1):
		var l: Dictionary = _laying[i]
		l["time"] -= delta
		if l["time"] > 0.0:
			continue
		_laying.remove_at(i)
		var who = l["agent"]
		if not is_instance_valid(who) or who.is_dead or who.is_down or who.get("in_vehicle") != null:
			continue
		_place_charge(who, l["stats"], Vector3.INF, l["ion"])
	for c in _charges.duplicate():
		if c.has("body"):
			# Bombe aus weapon_drops (_arm_drop): Die Ladung ist, wo der Körper ist – Lampe und Licht schweben mit
			var body = c["body"]
			if not is_instance_valid(body):
				_charges.erase(c)   # Körper weg (Szenenwechsel, Aufräumen): nichts mehr da, das hochgehen könnte
				continue
			var p: Vector3 = (body as Node3D).global_position
			if p.y - Terrain.height_at(p.x, p.z) < -20.0:
				_charges.erase(c)   # aus der Welt gefallen (wie weapon_drops._sync_bodies): still verschwinden
				body.queue_free()
				continue
			c["pos"] = p
			# Liegt sie still (oder rollt sie nach 2 s noch), die Fluchtwarnung an der echten Stelle (_on_bomb_spilled)
			if c.has("warn") and ((body as RigidBody3D).sleeping or float(c["fuse"]) - float(c["time"]) > 2.0):
				c.erase("warn")
				grenade_thrown.emit(p, float((c["stats"] as Dictionary).get("radius", 6.0)), float(c["time"]),
					c["agent"] if is_instance_valid(c["agent"]) else null)
			if not (body as RigidBody3D).sleeping:
				(c["led_node"] as Node3D).global_position = p + Vector3.UP * DROP_BOMB_LED_HEIGHT
				(c["light"] as Node3D).global_position = p + Vector3.UP * 0.35
		c["time"] -= delta
		if c["time"] <= 0.0:
			_detonate_charge(c)
			continue
		if c["node"] == null:
			continue  # Atomgranate im Zünder: kein Modell, kein Warnton
		c["beep"] -= delta
		if c["beep"] <= 0.0:
			c["beep"] = clampf(float(c["time"]) * BEEP_FACTOR, BEEP_MIN, BEEP_MAX)
			c["blink"] = 1.0
			var now := Time.get_ticks_msec()
			# Nur HÖRBARE Töne zählen gegen BEEP_GAP_MS: Seit jeder tote Bombenträger in der Stadt eine piepende Bombe hinterlässt,
			# schluckte eine ferne im Endspurt (alle 0,18 s) sonst jeden zweiten Ton der Bombe direkt neben den Agenten.
			if _sfx != null and now - _beep_ms >= BEEP_GAP_MS and (not _sfx.has_method("audible") or _sfx.audible(c["pos"])):
				_beep_ms = now
				# Tonhöhe fest (keine Streuung): Nur der Abstand der Töne verrät, wie viel Zeit bleibt.
				_sfx.play_file_at(WeaponStats.sound_path("explosive_warning"), c["pos"], 0.0, BEEP_VOLUME_DB)
		if c["blink"] > 0.0:
			c["blink"] = maxf(0.0, float(c["blink"]) - delta / BLINK_TIME)
			var glow: float = c["blink"]
			c["led"].emission_energy_multiplier = LED_IDLE + (LED_PEAK - LED_IDLE) * glow
			c["light"].light_energy = BLINK_ENERGY * glow
			c["light"].visible = glow > 0.0


## Ladung zünden (Zünder abgelaufen, beschossen, mitgerissen). Der Leger kann in zehn Sekunden gestorben
## und freigegeben sein (Passanten werden eingespart) – dann zählt die Explosion niemandem.
func _detonate_charge(c: Dictionary) -> void:
	if not _charges.has(c):
		return
	_charges.erase(c)
	if net_bus != null:   # Multiplayer Stufe 3b: CHARGE_GONE gezündet (nur gelegte HE/Ion – Remote meldet remote_bombs._forget)
		_net_charge_gone(c, 0)
	# REMOTE EXPLOSIVE: Träger (Autobombe samt Insassen), Schuld ("blame") und Krater nur am Boden regelt remote_bombs.blow
	if c.has("remote") and remote_bombs != null:
		remote_bombs.blow(c)
		return
	if c["node"] != null and is_instance_valid(c["node"]):
		c["node"].queue_free()   # bei einer Bombe aus weapon_drops der Physikkörper samt Lampe und Licht
	# Von einer ANONYMEN Explosion mitgerissen (mark_anonymous, Nutzer 2026-10-19 „das kann man nicht nachvolziehen wer das
	# war“): ohne Täter, nur die Missionsstatistik erfährt den Besitzer der auslösenden Bombe
	var anon := bool(c.get("anon", false))
	var agent = null if anon else (c["agent"] if is_instance_valid(c["agent"]) else null)
	var stats: Dictionary = c["stats"]
	if anon:
		begin_anonymous(c.get("anon_owner"), c["pos"], float(stats.get("radius", 6.0)))
	if c["nuke"]:
		_nuke(c["pos"], stats, agent)
	elif c.get("ion", false):
		_ion_pulse(c["pos"], stats, agent)
	else:
		_explode(c["pos"], stats["radius"], stats["damage"], agent, true, 1, true, CHARGE_KILL_RADIUS)
	if anon:
		end_anonymous()


## Ein Schuss hat eine gelegte Ladung getroffen: Sie geht im nächsten Bild hoch (_update_charges). Eine liegende, ungezündete
## Bombe aus weapon_drops (_trace: {"drop": Drop}) ebenso – sie wird dafür zur Ladung, und die Explosion zählt dem Schützen.
## Ein Schuss ist nie anonym (Auftrag 2026-10-19: „Schießt ein Agent eine Bombe sichtbar ab, gelten die normalen Regeln“) –
## eine eben ferngezündete Remote, die im selben Augenblick noch getroffen wird, zählt damit dem Schützen.
func _shoot_charge(c: Dictionary, shooter = null) -> void:
	if c.has("drop"):
		_arm_drop(c["drop"], 0.0, shooter)
		return
	if c.has("remote"):
		c["blame"] = shooter   # Remote Explosive: Die Explosion zählt dem Schützen, nicht dem Besitzer (remote_bombs.blow)
	c.erase("anon")
	c["shot"] = true
	c["time"] = 0.0


## Explosion bei pos: Gelegte Ladungen im Umkreis gehen kurz danach mit hoch. Nur Ladungen mit Modell –
## eine Atomgranate im Zünder hat ihren eigenen, ohnehin kurzen Countdown. Liegende, ungezündete Bomben aus weapon_drops
## (BOMBS) gehen genauso mit hoch; ihre Explosion zählt dem, der die erste ausgelöst hat (agent). Läuft gerade eine ANONYME
## Explosion (begin_anonymous), bleibt auch alles anonym, was sie mitreißt (mark_anonymous).
func _chain_charges(pos: Vector3, radius: float, agent = null) -> void:
	for c in _charges:
		if c["node"] == null:
			continue
		var p: Vector3 = c["pos"]
		if p.distance_to(pos) <= radius:
			c["time"] = minf(float(c["time"]), randf_range(CHAIN_DELAY_MIN, CHAIN_DELAY_MAX))
			if c.has("remote") and not c.has("blame"):
				c["blame"] = agent   # Remote Explosive: zählt dem, der die erste Explosion ausgelöst hat
			mark_anonymous(c)
	if weapon_drops != null and not weapon_drops.bombs.is_empty():
		for drop in weapon_drops.bombs.duplicate():   # _arm_drop nimmt sie aus der Liste
			if drop.position.distance_to(pos) <= radius:
				mark_anonymous(_arm_drop(drop, randf_range(CHAIN_DELAY_MIN, CHAIN_DELAY_MAX), agent))


## ANONYME EXPLOSION beginnen (siehe Signal anonymous_blast): Ab hier bis end_anonymous rechnet die Kette (_chain_charges) und
## das Wrack (_damage_car) niemandem etwas zu. bomb_owner geht nur an die Missionsstatistik. Verschachtelt erlaubt
## (Wrack-Explosion mitten in der Autobombe) – der äußerste Besitzer bleibt.
func begin_anonymous(bomb_owner, pos: Vector3, radius: float) -> void:
	if bomb_owner != null and not is_instance_valid(bomb_owner):
		bomb_owner = null
	if _anon_depth == 0:
		_anon_owner = bomb_owner
	_anon_depth += 1
	anonymous_blast.emit(_anon_owner, pos, radius)


func end_anonymous() -> void:
	_anon_depth = maxi(_anon_depth - 1, 0)
	if _anon_depth == 0:
		_anon_owner = null


## Läuft gerade eine anonyme Explosion?
func anonymous_now() -> bool:
	return _anon_depth > 0


## Eine Ladung, die die laufende ANONYME Explosion mitreißt, bleibt anonym, wenn sie später hochgeht (_detonate_charge bzw.
## remote_bombs.blow lesen "anon"/"anon_owner"). Nicht, wer sie schon beschossen hat ("shot", Remote mit Schützen in "blame").
func mark_anonymous(c: Dictionary) -> void:
	if _anon_depth <= 0 or c.is_empty() or c.has("shot"):
		return
	if c.get("blame") != null:
		return
	c["anon"] = true
	c["anon_owner"] = _anon_owner


## Elektromagnetischer Impuls der Ion Mine. Das Bild baut Fx.ion_pulse; hier kommen die Bögen dazu, die
## ZU den Getroffenen springen (Figuren, Autos, Drohnen) – man sieht, wen der Impuls erwischt hat. Lahmgelegte
## Autos knistern weiter, solange sie stehen (_update_emp).
func _ion_pulse(pos: Vector3, stats: Dictionary, agent) -> void:
	var color: Color = stats["color"]
	var hot := color.lerp(Color(0.85, 0.95, 1.0), 0.6)
	var kern := pos + Vector3.UP * 0.35
	if net_bus != null:
		net_bus.call("explode", pos, float(stats["radius"]), 1, 8)   # Multiplayer Stufe 3: EXPLODE Bit ion
	_show_ion(pos, stats["radius"], color)
	_chain_charges(pos, stats["radius"], agent)
	var bogen := 0
	for walker in _targets(true):
		if walker.global_position.distance_to(pos) <= stats["radius"]:
			var push: Vector3 = (walker.global_position - pos).normalized()
			_mark_blast(walker, pos, stats["damage"])
			if bogen < ION_ARC_MAX:
				bogen += 1
				Fx.lightning(self, kern, walker.global_position + Vector3.UP * 1.0, hot, 0.35, 2, 0.08)
			# Über _damage_walker statt walker.apply_damage: NUR so melden Treffer und Tote
			# person_hurt / person_killed. Vorher lief die ganze Fahndung an der Mine vorbei - ein
			# Polizist, der im Impuls starb, kostete null Aufmerksamkeit.
			if walker.has_method("set_last_hit"):
				walker.set_last_hit(stats["damage"], walker.global_position + Vector3.UP, "blast")
			_damage_walker(walker, stats["damage"] * _blast_factor(walker), push, true, agent, "", 1)   # Versus 0.9 (E1): ctx 1 = CTX_BLAST ausdrücklich
	if sentries != null: sentries.ion_disable(pos, float(stats["radius"]), GameRules.ION_SENTRY_OFF_S)   # EIN REGELWERK (E-R) (2026-11-23): G3 – jeder Cerberus im Radius 8 s lahm, für jeden Werfer
	if gore != null:
		gore.blast(pos, stats["radius"], stats["damage"])
	for car in _traffic.cars.duplicate():
		if car.node.global_position.distance_to(pos) <= stats["radius"] + car.half_length:
			car.disabled_time = stats["duration"]
			Fx.lightning(self, kern, car.node.global_position + Vector3.UP * 0.9, hot, 0.35, 2, 0.08)
			_emp_crackle(car, hot)
			if _emp_cars.size() < EMP_CARS_MAX:
				_emp_cars.append({"car": car, "tick": randf_range(0.3, 0.7), "color": hot})
			_damage_car(car, stats["damage"], agent, pos)  # mit Angreifer: ein Wrack zählt sonst niemandem
	# Drohnen sind das natürlichste Ziel eines EMP und standen trotzdem in keiner Liste der Mine.
	# Radius + 2,3 m wie in _blast: Die Flugstreife ist ein 4,6-m-Wagen, kein Punkt.
	if drones != null:
		for drone in drones.drones.duplicate():
			if not drones.alive(drone):
				continue
			var punkt: Vector3 = drones.aim_point(drone)
			if punkt.distance_to(pos) <= float(stats["radius"]) + 2.3:
				Fx.lightning(self, kern, punkt, hot, 0.35, 2, 0.08)
				drones.damage(drone, stats["damage"], punkt, Vector3.UP, agent)
	# MILITÄRSPINNEN: Der Impuls lähmt sie kurz (Beine stehen, Laserkapseln schweigen – spiders.damage, Teil "ion"). Gemessen
	# wird zum nächsten Punkt ihres Rumpfs, nicht zur Mitte, und die Richtung kommt von der Mine – NICHT Vector3.UP wie bei der
	# Drohne. Ionen rechnet spiders.damage ohnehin mit dem Panzerfaktor (Lähmung, keine Schwachstelle).
	if spiders != null:
		for spider in spiders.spiders.duplicate():
			if bool(spider.asleep) or not spiders.alive(spider):
				continue
			var nah: Vector3 = spiders.nearest_point(spider, pos)
			if nah.distance_to(pos) <= float(stats["radius"]):
				Fx.lightning(self, kern, nah, hot, 0.35, 2, 0.08)
				spiders.damage(spider, stats["damage"], nah, _blast_dir(spider, pos, nah), agent, "ion")
	# Objekte UND Mauerwerk im Umkreis: destruction.explosion deckt Gebäude, Strukturen und
	# Straßenobjekte in einem Aufruf ab. Absichtlich ohne _explode: Der Impuls hat seine eigene
	# Bildsprache (Ring, Blitze), und er soll keinen Sprengstoff-Tatort auslösen - police_response
	# rechnet für eine Explosion 9 Hitze, das ist über der zweiten Schwelle (8) und damit sofort
	# POLIZEIEINSATZ.
	# false: Die Fahrer erschreckt _alarm gleich darunter, mit dem größeren Radius. Das zweite false: keine
	# Druckwelle für den losen Straßenmüll – eine Entladung wirft keine Kisten durch die Gegend.
	if destruction != null:
		destruction.explosion(pos, stats["radius"], stats["damage"], false, false)
		# KELLERPFEILER (Config.PILLAR_ION_FACTOR): Der Impuls schlägt Splitter heraus – gedämpft, mit der Abnahme einer
		# Keller-Explosion. Bricht einer, ist der Leger der Täter wie bei jeder Waffe (_pillar_blame).
		if destruction.has_method("pillar_blast") \
				and int(destruction.pillar_blast(pos, float(stats["radius"]), float(stats["damage"]) * Config.PILLAR_ION_FACTOR)) > 0:
			_pillar_blame(agent, pos)
	_alarm(pos, PANIC_RADIUS)


## Lahmgelegte Autos (Ion Mine) knistern, solange sie stehen: alle 0,35–0,9 s ein kleiner Bogen quer über die
## Karosserie mit ein paar Funken. Nur Linien und Funken, kein Licht je Auto (Lichtbudget).
func _update_emp(delta: float) -> void:
	for i in range(_emp_cars.size() - 1, -1, -1):
		var e: Dictionary = _emp_cars[i]
		var car = e["car"]
		if car == null or not is_instance_valid(car.node) or car.disabled_time <= 0.0:
			_emp_cars.remove_at(i)
			continue
		e["tick"] -= delta
		if e["tick"] <= 0.0:
			e["tick"] = randf_range(0.35, 0.9)
			_emp_crackle(car, e["color"])


func _emp_crackle(car, color: Color) -> void:
	var base: Vector3 = car.node.global_position
	var along: Vector3 = car.heading
	var side := along.cross(Vector3.UP).normalized()
	var a: Vector3 = base + along * randf_range(-0.8, 0.8) * car.half_length + side * car.half_width \
		+ Vector3.UP * randf_range(0.6, 1.3)
	var b: Vector3 = base + along * randf_range(-0.8, 0.8) * car.half_length - side * car.half_width \
		+ Vector3.UP * randf_range(0.3, 1.1)
	Fx.lightning(self, a, b, color, 0.2, 1, 0.06)
	Fx.sparks(self, a, color, 6, 4.0)


func _lay_wire(agent, stats: Dictionary, aim: Vector3) -> void:
	var a := _ground_at(agent.global_position)
	var flat := Vector3(aim.x - a.x, 0.0, aim.z - a.z)
	var length := minf(flat.length(), stats["range"])
	if length < 1.0:
		flat = -agent.global_transform.basis.z
		length = 4.0
	var b := _ground_at(a + flat.normalized() * length)
	var node := Node3D.new()
	add_child(node)
	var color: Color = stats["color"]
	for end: Vector3 in [a, b]:
		var post := MeshInstance3D.new()
		post.mesh = MeshFactory.box(Vector3(0.08, 0.5, 0.08))
		post.material_override = _materials.metal
		node.add_child(post)
		post.global_position = end + Vector3.UP * 0.25
	var line := Fx.tracer(self, a + Vector3.UP * 0.35, b + Vector3.UP * 0.35, color, 0.04, 90.0, 1.5)
	line.reparent(node)
	# Was zwischen den Pfählen steht, schneidet der Draht beim Ausrollen durch - Müllsack, Pflanze,
	# Tonne. EINMAL beim Auslegen und nicht je Bild: Ein Objekt läuft nicht in den Draht hinein, und
	# eine Prüfung je Bild wären bei 90 s Liegezeit 5400 Rastersuchen für immer dasselbe Ergebnis.
	_cut_props_along(a, b, stats["damage"], agent)
	_wires.append({"a": a, "b": b, "stats": stats, "agent": agent, "node": node, "life": 90.0, "hits": {}})
	if net_bus != null:   # Multiplayer Stufe 3b: WIRE_LAY; WIRE_END meldet der Knoten beim Freigeben (_update_wires bleibt unberührt)
		_net_wire_lay(_wires.back(), agent, stats, a, b)


## Objekte auf der Strecke a-b durchtrennen. destruction.trace_props liefert immer nur das NÄCHSTE
## Objekt, deshalb wird der Reststrahl hinter jedem Treffer neu angesetzt - und zwar um den ganzen
## Trefferzylinder, sonst fände der nächste Strahl dasselbe Stück noch einmal.
func _cut_props_along(a: Vector3, b: Vector3, amount: float, agent) -> void:
	if destruction == null:
		return
	var from := a + Vector3.UP * 0.35   # Höhe des Drahts zwischen den Pfählen
	var to := b + Vector3.UP * 0.35
	var rest := from.distance_to(to)
	if rest < 0.5:
		return
	var dir := (to - from) / rest
	for _step in WIRE_CUT_STEPS:
		var hit: Dictionary = destruction.trace_props(from, dir, rest)
		if hit.is_empty():
			return
		destruction.damage_prop(hit["prop"], amount, hit["point"], dir)
		_note_property_hit(agent, hit["point"])
		var radius: float = hit["prop"].radius
		var weiter: float = float(hit["distance"]) + radius * 2.0 + 0.2
		rest -= weiter
		if rest <= 0.0:
			return
		from += dir * weiter


func _update_wires(delta: float) -> void:
	for w in _wires.duplicate():
		w["life"] -= delta
		if w["life"] <= 0.0:
			_wires.erase(w)
			w["node"].queue_free()
			continue
		var stats: Dictionary = w["stats"]
		var touched := []
		for walker in _targets():
			if _distance_to_segment(walker.global_position, w["a"], w["b"]) < 0.45:
				touched.append(walker)
		# _distance_to_segment misst WAAGERECHT: Ohne die Ausnahme liefe jeder Flugwagen, der über den Draht
		# fliegt, in 25 m Höhe hinein. Der Abstand zuerst, die Abfrage an traffic nur für die paar am Draht.
		for car in _traffic.cars:
			if _distance_to_segment(car.node.global_position, w["a"], w["b"]) < car.half_width + 0.3 \
					and not _traffic.is_airborne(car):
				touched.append(car)
		if touched.is_empty():
			continue
		if stats["payload"] == "trigger":
			# Explodiert dort, wo der Draht berührt wurde
			_wires.erase(w)
			w["node"].queue_free()
			var victim = touched[0]
			var pos: Vector3 = victim.global_position if victim is Node3D else victim.node.global_position
			_explode(pos, stats["radius"], stats["damage"], w["agent"], true, 1, true)
		else:
			for victim in touched:
				var last: float = w["hits"].get(victim, -10.0)
				var now := Time.get_ticks_msec() / 1000.0
				if now - last < 1.0:
					continue
				w["hits"][victim] = now
				if victim is Node3D:
					# Über _damage_walker: Sonst meldet der Draht weder Verletzte noch Tote, und seine
					# Opfer zählen für die Fahndung überhaupt nicht (dieselbe Lücke wie bei der Mine).
					_damage_walker(victim, stats["damage"], Vector3.UP, false, w["agent"])
					Fx.sparks(self, victim.global_position + Vector3.UP * 0.4, Color(1, 0.2, 0.2), 8, 3.0)
				else:
					_damage_car(victim, stats["damage"], w["agent"], victim.node.global_position)
					Fx.sparks(self, victim.node.global_position, stats["color"], 10, 4.0)


# ==============================================================================
#  AUSRÜSTUNG
# ==============================================================================

## PERSUADERTRON: BEKEHREN IM NAHKONTAKT.
## Bis 2026-09-25 stand hier _persuade – ein Fernschuss über _update_firing (12 bzw. 16 m, nächste Figur
## um den Zielpunkt). Damit hing jeder Klick am Schussgefolge: Magazin, _alarm (das Ziel floh, bevor der
## Strahl ankam), shots_fired samt Fahndungspunkten, und gehalten feuerte die ganze Auswahl mit. Der Wunsch
## war das Bild aus dem Original: Der Agent geht HIN, und die Person wird von innen heraus umgedreht.
## Jetzt: persuade_orders.gd bringt den Agenten heran, persuade_now bekehrt. Kein Schuss, kein Alarm, keine
## Munition – aufgefallen wird trotzdem, über persuaded -> notoriety (EVENT_PERSUADE, zählt Zeugen).

## Darf dieser Agent diese Person JETZT bekehren? "" = ja, sonst ein Grund:
##   "invalid" – keine bekehrbare Figur (Agent, Auto, kein Walker) oder der Agent trägt keinen Persuadertron
##   "dead"    – tot, liegt am Boden oder aus der Welt genommen (Displacertron)
##   "taken"   – folgt schon dem Trupp
##   "vehicle" – sitzt in einem Wagen
##   "hard"    – Polizei, Miliz, Church, fremde Agenten: nur mit dem Persuadertron 2 ("police": true)
##   "full"    – die Gefolgschaft hat ihren Deckel erreicht (followers.MAX_FOLLOWERS)
## Die Reihenfolge ist Absicht: Erst was am Ziel liegt und jeder sofort sieht, dann was am Gerät liegt.
func persuade_check(agent, target) -> String:
	if agent == null or not is_instance_valid(agent) or target == null or not is_instance_valid(target):
		return "invalid"
	if not (target is Node3D) or not target.has_method("persuade") or target.has_method("set_disguised"):
		return "invalid"
	var weapon: String = agent.weapon_name
	if weapon == "" or WeaponStats.of(weapon)["kind"] != "persuade":
		return "invalid"
	if target.is_dead or target.is_down or target.displaced or is_psycho(target):
		return "dead"  # Psycho (Psychogas): läuft nicht still, die Verwandlung hielte ihn nicht
	if target.persuaded_by != null:
		return "taken"
	if target.in_vehicle != null:
		return "vehicle"
	# BRAIN-Modifikation Stufe 3: der einfache Persuadertron bekehrt auch Polizisten (Miliz, Kirche, Rivalen bleiben hart)
	if target.role in Config.HARD_ROLES and not bool(WeaponStats.of(weapon).get("police", false)) and not (target.role == Config.ROLE_POLICE and _is_agent(agent) and agent.persuades_police()):
		return "hard"
	if followers != null and followers.is_full_for(agent):   # EIN REGELWERK (E-R) (2026-11-23): C1 – Anteil der Seite am Weltdeckel (allein 10 wie bisher)
		return "full"
	return ""


## Bekehren – jetzt, an Ort und Stelle. persuade_orders.gd ruft das, sobald der Agent dicht genug heran ist.
## Reihenfolge laut Vertrag: convert_time VOR persuade(), denn persuade() lässt die erhobenen Arme nur dann
## stehen, wenn die Verwandlung schon läuft. persuaded feuert NACH persuade() – npc_combat und notoriety
## lesen dort schon persuaded_by. Kein _alarm, kein shots_fired: Die Hand auf der Schulter hört niemand.
func persuade_now(agent, target) -> bool:
	if persuade_check(agent, target) != "":
		return false
	var stats := WeaponStats.of(agent.weapon_name)
	var muzzle: Vector3 = agent.muzzle_position(float(stats.get("muzzle", 0.3)))
	_play(stats.get("sounds", []), muzzle)
	ConversionFx.start(self, target, muzzle)
	target.convert_time = ConversionFx.HOLD_TIME
	target.persuade(agent)
	# Der Agent schaut hin, solange die Verwandlung läuft (siehe _persuade_focus) – und zwar sofort, nicht
	# erst im nächsten Bild.
	_persuade_look[agent] = {"target": target,
		"until": Time.get_ticks_msec() + int(ConversionFx.HOLD_TIME * 1000.0)}
	agent.facing_override = true
	agent.face_point = target.global_position + Vector3.UP * 1.0
	persuaded.emit(agent, target)
	return true


## CLONE SHIELD: Darf dieser Agent diese Person JETZT klonen? "" = ja, sonst ein Grund:
##   "invalid" – keine Person (Agent, Auto), kein Körper zum Kopieren, oder der Agent trägt keinen Clone Shield
##   "dead"    – tot, liegt, aus der Welt genommen, Psycho (rennt wild umher, der Scan hielte nicht)
##   "vehicle" – sitzt in einem Wagen
##   "empty"   – keine Ladung mehr (weapon_stats "ammo")
## Anders als beim Persuadertron gibt es kein "hard" und kein "taken": kopiert wird jeder Mensch, auch Polizei.
func clone_check(agent, target) -> String:
	if agent == null or not is_instance_valid(agent) or target == null or not is_instance_valid(target):
		return "invalid"
	if not (target is Node3D) or not target.has_method("persuade") or target.has_method("set_disguised"):
		return "invalid"
	var weapon: String = agent.weapon_name
	if weapon == "" or WeaponStats.of(weapon)["kind"] != "disguise":
		return "invalid"
	var body = target.get("rig")
	if not (body is Dictionary) or (body as Dictionary).is_empty():
		return "invalid"
	if target.is_dead or target.displaced or is_psycho(target):
		return "dead"
	# BETÄUBT (KO-Gas, walker.stun) darf man klonen – das ist sogar der leise Weg (Nutzer 2026-10-11: „Klonen sollte nur noch
	# von hinten und durch KO-Gas möglich sein“, clone_orders.gd). Wer sonst am Boden liegt, nicht.
	if target.is_down and not (target.has_method("stunned") and target.stunned()):
		return "dead"
	if target.in_vehicle != null:
		return "vehicle"
	if not has_charge(agent):
		return "empty"
	return ""


## Klonen – jetzt, nach dem Scan (clone_orders.gd): Körper überziehen (agent.wear_clone, Flackern aus clone_fx.gd),
## eine Ladung verbrauchen, Tarnzeit setzen (clone_duration: bis zum Treffer). Kein _alarm, kein shots_fired: Der Scan ist leise.
## Danach steckt der Agent das Gerät weg – die Tarnung läuft von selbst, und ein offen getragener Scanner verriete ihn,
## sobald sie fällt (seit 2026-09-26 gilt jedes gezogene Gerät als Waffe, bystanders.looks_like_weapon).
func clone_now(agent, target) -> bool:
	if clone_check(agent, target) != "":
		return false
	if not agent.wear_clone(target, self):
		return false
	var stats := WeaponStats.of(agent.weapon_name)
	spend_charge(agent)
	agent.set_disguised(clone_duration(agent.weapon_name))
	_play(stats.get("sounds", []), agent.global_position + Vector3.UP)
	agent.weapon_drawn = false
	return true


## Tarnzeit des Clone Shields: weapon_stats "duration" > 0 = Sekunden, 0 (Standard seit 2026-10-06) = bis zum
## Treffer (AgentScript.DISGUISE_UNTIL_HIT, endlicher Platzhalter statt INF – sicher für ceili, int und JSON).
func clone_duration(weapon_id := "clone_shield") -> float:
	var stats := WeaponStats.of(weapon_id if weapon_id != "" else "clone_shield")
	if stats.get("kind", "") != "disguise":
		stats = WeaponStats.of("clone_shield")
	var seconds := float(stats.get("duration", 0.0))
	return seconds if seconds > 0.0 else AgentScript.DISGUISE_UNTIL_HIT


## TARNUNG BRICHT: eigener Körper zurück (agent.set_disguised(0) -> _try_restore, clone_fx.gd), Signal
## disguise_broken (mission_cover, Welle 2: Hack-Zeugen) und Banner. _reason nur zur Lesbarkeit der Aufrufer:
## "hit" (feindlicher Treffer, _damage_walker), "hack" (Zeugen beim Radar-Hack, shooter null) oder frei.
## false, wenn der Agent gar nicht getarnt war.
func break_disguise(agent, shooter, _reason := "hit") -> bool:
	if agent == null or not is_instance_valid(agent) or not agent.has_method("set_disguised"):
		return false
	if agent.disguise_time <= 0.0:
		return false
	agent.set_disguised(0.0)
	var by = shooter if shooter != null and is_instance_valid(shooter) else null
	disguise_broken.emit(agent, by)
	if banner != null:
		if banner.has_method("post_for"):   # Multiplayer Stufe 3: nur beim Spieler dieses Agenten (Einzelspieler: wie post)
			banner.call("post_for", agent, "AGENT %d – DISGUISE BROKEN" % int(agent.number), DISGUISE_BROKEN_COLOR)
		else:
			banner.post("AGENT %d – DISGUISE BROKEN" % int(agent.number), DISGUISE_BROKEN_COLOR)
	return true


## MOLECULAR DISSOLVER: Darf dieser Agent diese Person JETZT zerstäuben? "" = ja, sonst ein Grund:
##   "invalid" – keine Person (Agent, Auto), kein Körper, oder der Agent trägt keinen Molecular Dissolver
##   "dead"    – tot, liegt, aus der Welt genommen, zerfällt schon
##   "vehicle" – sitzt in einem Wagen
## Sonst jeder: Passanten, Polizei, Miliz, Kirche, fremde Agenten – und seit 2026-09-26 auch die eigenen
## Gefolgsleute („ich kann eigene Leute auch töten, mit Messer, mit allem“). Auch das ist ein Mord: Zeugen rufen die
## Polizei (_damage_walker meldet person_killed).
func dissolve_check(agent, target) -> String:
	if agent == null or not is_instance_valid(agent) or target == null or not is_instance_valid(target):
		return "invalid"
	if not (target is Node3D) or not target.has_method("persuade") or target.has_method("set_disguised"):
		if not (combat_rules != null and target is Node3D and target.has_method("set_disguised") and combat_rules.pair(agent, target)):   # EIN REGELWERK (E-R) (2026-11-23): MD-9 nur auf Agenten einer feindlichen Seite (Paar)
			return "invalid"
	var weapon: String = agent.weapon_name
	if weapon == "" or WeaponStats.of(weapon)["kind"] != "dissolve":
		return "invalid"
	var body = target.get("rig")
	if not (body is Dictionary) or (body as Dictionary).is_empty():
		return "invalid"
	if target.has_meta("dissolving") or target.is_dead or target.is_down or target.displaced:
		return "dead"
	if target.in_vehicle != null:
		return "vehicle"
	return ""


## ZUSTOSSEN – jetzt (dissolve_orders.gd im Augenblick des Treffers). front = Vision.front_dot(Opfer, Agent), genommen
## beim AUSHOLEN (dissolve_orders._arrive – im Ausholen dreht sich ein erschrockenes Opfer schon weg); +1 = der Agent steht
## genau vor dem Opfer, -1 = genau dahinter. Der Standard -1 ist der alte Stich: immer tödlich.
## VORN SCHWACH, HINTEN TÖDLICH (Nutzerwunsch 2026-10-11: „beim molecular dissolver wenn eine person von vorn damit
## attackiert wird, ist der schaden stark reduziert, von hinten ist diese waffe sehr stark“) – stab_damage:
##   hinten (front <= "back_cos", mehr als ~110° neben der Nase)  -> tödlich, Zerfall zu Staub wie bisher
##   seitlich -> "flank_damage", genau vorn (front >= "front_cos", ±60°) -> "front_damage", dazwischen linear
##   Reicht der Schaden für den Rest der Lebenspunkte, ist auch der Stich von vorn tödlich (Zerfall).
## TÖDLICH: Das Opfer stirbt über den EINEN Todesweg (_damage_walker: died, Zeugen und Fahndung, Polizei-Hitze,
## Vergeltung, Waffe fällt aus der Hand), aber STEHEND (walker.freeze_on_death: keine Ragdoll, kein Umfallen, kein
## Schrei) und ohne Blut (Metas blood_pool/blood_death). Danach übernimmt dissolve_fx.gd: Zerfall zu Staub, am Ende
## verlässt der Körper die Welt (crowd.remove_person). Hat es NIEMAND gesehen (Sichtkegel, _unseen_stab), trägt das
## Opfer VOR dem Todesweg die Meta "unseen_kill": notoriety, npc_combat, police_response, faction_squads und
## mission_cover zählen den Mord dann nicht – der lautlose Stich in den Rücken ist das, wofür die Klinge da ist.
## Fliehen tun nur, die es sehen (_panic_seen), nicht mehr alle im Umkreis.
## seen: Schon beim AUSHOLEN hat jemand zugesehen (stab_witnessed, dissolve_orders._arrive) – dann ist der Mord gesehen,
## auch wenn sich der Zeuge im Ausholen schon zur Flucht umgedreht hat.
## ÜBERLEBT (von vorn, von der Seite): ein gewöhnlicher Treffer (_stab_wound) – keine Metas, kein Zerfall.
## Kein Schuss, kein shots_fired – die Klinge ist lautlos. Eine Tarnung (Clone Shield) bleibt bestehen: Nur ein
## feindlicher Treffer bricht sie. false, wenn nichts ankam (dissolve_check, Schutzkuppel).
func dissolve_now(agent, target, front := -1.0, seen := false) -> bool:
	if dissolve_check(agent, target) != "":
		return false
	if combat_rules != null and target.has_method("set_disguised") and combat_rules.pair(agent, target): return _stab_vs_agent(agent, target, front)   # EIN REGELWERK (E-R) (2026-11-23): Paar – Treffer (ctx STAB), nie Staub
	var stats := WeaponStats.of(agent.weapon_name)
	var feet: Vector3 = target.global_position
	var height: float = float(target.body_height)
	var to_target: Vector3 = feet - agent.global_position
	to_target.y = 0.0
	var push: Vector3 = to_target.normalized() if to_target.length_squared() > 0.0001 else -agent.global_transform.basis.z
	# Einstich: auf der Seite zum Agenten, in Höhe der Klingenspitze (zwischen Bauch und Brust gehalten)
	var tip: Vector3 = agent.muzzle_position(float(stats.get("muzzle", 0.3)))
	var wound: Vector3 = feet - push * 0.13 + Vector3.UP * clampf(tip.y - feet.y, height * 0.5, height * 0.72)
	var damage := stab_damage(stats, front)
	if damage < float(target.health):
		return _stab_wound(agent, target, stats, damage, wound, push)
	# Brennt die Person: Feuer aus, sonst verkohlt _update_burning den Körper im nächsten Bild (das überschriebe
	# das Auflöse-Material)
	if _burning.has(target):
		var entry: Dictionary = _burning[target]
		Fx.extinguish(entry["fx"], 0.3)
		_burning.erase(target)
		target.remove_meta("burning")
	# Zeugen VOR dem Tod: Das Opfer selbst zählt nicht (es stirbt), der Agent nicht (er ist der Täter). Wer schon das
	# Ausholen gesehen hat (seen), bleibt Zeuge: Die gezogene Klinge versetzt ihn in Panik (bystanders, 4 Hz), und in
	# den 0,17 s bis zum Treffer dreht er sich zur Flucht – beim Treffer stünde er mit dem Rücken zur Tat.
	var unseen := not seen and _unseen_stab(agent, target)
	# Was schon vorher galt, bleibt beim Zurücknehmen (Schutzkuppel, unten) stehen
	var had_pool: bool = target.has_meta("blood_pool")
	var had_death: bool = target.has_meta("blood_death")
	var was_frozen: bool = target.freeze_on_death
	var was_drained: bool = target.drained
	target.set_meta("dissolving", true)   # crowd._on_died: keine Leiche; lookouts: kein Absturz vom Dach
	target.set_meta("blood_pool", true)   # _on_walker_died: keine Blutlache
	target.set_meta("blood_death", true)
	if unseen:
		target.set_meta("unseen_kill", true)   # VOR _damage_walker: person_killed wird darin gesendet
	target.freeze_on_death = true
	target.drained = true                 # auch der Chromotap holt nichts mehr aus dem Staub
	target.set_last_hit(5.0, wound, "dissolve")
	_damage_walker(target, float(target.health) + 1000.0, push, false, agent)
	if not is_instance_valid(target):
		return true
	if not target.is_dead:
		# SCHUTZKUPPEL (_damage_walker teilt von außen nichts aus): Das Opfer lebt. Ohne diese Rücknahme zerfiele ein
		# LEBENDER zu Staub (DissolveFx prüft nicht auf Tod) bzw. stürbe später erstarrt und ohne Blut.
		target.remove_meta("dissolving")
		if not had_pool:
			target.remove_meta("blood_pool")
		if not had_death:
			target.remove_meta("blood_death")
		if target.has_meta("unseen_kill"):
			target.remove_meta("unseen_kill")
		target.freeze_on_death = was_frozen
		target.drained = was_drained
		return false
	if _crowd != null:
		_crowd.corpses.erase(target)
	_play(stats.get("sounds", []), wound)
	if not unseen:
		_panic_seen(target, wound)
	DissolveFx.start(self, target, wound, push, _crowd)
	return true


## Schaden eines MD-9-Stichs aus der Lage zum Opfer (front wie in dissolve_now). INF = tödlich (Zerfall). Waffenwerte ohne
## "back_cos" stechen immer tödlich – so bleibt jede andere Klinge beim alten Verhalten.
static func stab_damage(stats: Dictionary, front: float) -> float:
	if not stats.has("back_cos"):
		return INF
	var back_cos := float(stats["back_cos"])
	if front <= back_cos:
		return INF
	var front_cos := float(stats.get("front_cos", 0.5))
	var t := clampf((front - back_cos) / maxf(front_cos - back_cos, 0.001), 0.0, 1.0)
	return lerpf(float(stats.get("flank_damage", 22.0)), float(stats.get("front_damage", 8.0)), t)


## Beim AUSHOLEN (dissolve_orders._arrive): Wird dieser Stich tödlich (stab_damage gegen die Lebenspunkte JETZT), und
## sieht ihn schon jemand (_unseen_stab)? Das Ergebnis geht als seen an dissolve_now: Wer die Klinge im Ausholen sieht,
## flieht und dreht sich dabei in Hundertsteln weg – beim Treffer allein gefragt, zählte der Mord, den er mit angesehen
## hat, als ungesehen (unseen_kill). Ein Stich, der nur verwundet, braucht die Frage nicht (kein Strahl); wird er bis zum
## Treffer doch tödlich (anderer Schaden dazwischen), entscheidet dort _unseen_stab allein.
## pending: Schaden laufender Stöße ANDERER Agenten auf dasselbe Opfer, die vorher treffen (dissolve_orders._arrive) – mit
## mehreren Agenten an einem Opfer ist „erst der zweite Stich tödlich“ der Normalfall, nicht die Ausnahme.
func stab_witnessed(agent, target, front: float, pending := 0.0) -> bool:
	if agent == null or target == null or not is_instance_valid(agent) or not is_instance_valid(target):
		return false
	if stab_damage(WeaponStats.of(agent.weapon_name), front) < float(target.health) - pending:
		return false
	return not _unseen_stab(agent, target)


## Ein Stich, den das Opfer überlebt: ein gewöhnlicher Treffer über _damage_walker (Zusammenzucken, Hand an die Wunde,
## Schmerzlaut, Flucht bzw. Gegenwehr, person_hurt -> Zeugen, Vergeltung), etwas Blut, ein kurzer cyanfarbener Funke und
## ein leiser, kurzer Zisch-Laut. KEINE Metas (dissolving, blood_*), kein freeze_on_death, kein drained: Stirbt die
## Person später, stirbt sie ganz gewöhnlich – oder beim nächsten Stich in den Rücken zu Staub. Niemand sonst gerät in
## Panik: Was Umstehende sehen, melden attack_started und person_hurt.
## Versus 0.9 (E1) (2026-11-22): weapon/ctx optional für den Stich gegen Agenten (EIN REGELWERK (E-R) (2026-11-23): _stab_vs_agent, ctx 4 = CTX_STAB) – sonst wie vorher.
func _stab_wound(agent, target, stats: Dictionary, damage: float, wound: Vector3, push: Vector3, weapon := "", ctx := -1) -> bool:
	var before := float(target.health)
	target.set_last_hit(damage, wound, "stab")
	_damage_walker(target, damage, push, false, agent, weapon, ctx)
	if not is_instance_valid(target) or float(target.health) >= before:
		return false   # Schutzkuppel: nichts angekommen
	_bleed(target, wound, push, damage)
	var color: Color = stats.get("color", DissolveFx.COLOR)
	Fx.sphere(self, wound, 0.13, 0.02, color, 0.18, STAB_SPARK_GLOW, 0.9)
	Fx.flash(self, wound, color, STAB_SPARK_LIGHT, STAB_SPARK_RANGE, 0.15)
	var sounds: Array = stats.get("sounds", [])
	if _sfx != null and not sounds.is_empty():
		_sfx.play_file_at(WeaponStats.sound_path(sounds.pick_random()), wound, 0.06, STAB_SOUND_DB, STAB_SOUND_PITCH)
	return true


## Hat NIEMAND den tödlichen Stich gesehen? Gefragt wird zweimal über den Sichtkegel (Vision.first_witness): Sieht jemand den
## Agenten (presence_point) oder das Opfer? Täter und Opfer zählen nicht. Ohne Crowd (Tests) gilt er als gesehen – das alte
## Verhalten. Die zweite Frage entfällt, sobald die erste einen Zeugen findet (höchstens 2 × 12 Sichtstrahlen je Stich).
## Danach die Streifenwagen (_patrol_sees): Ihre Besatzung steht nicht in der Menge.
func _unseen_stab(agent, target) -> bool:
	if _crowd == null:
		return false
	var space := get_world_3d().direct_space_state
	var exclude: Array = [agent, target]
	var at: Vector3 = agent.presence_point()
	# UNSEEN_STAB_RAYS statt der üblichen 12: Das läuft einmal je tödlichem Stich, und ein ausgeschöpftes Budget hieße
	# „ungesehen“ – im Gedränge wäre ein Mord vor Zeugen sonst still geblieben.
	if Vision.first_witness(_crowd.awake, at, Config.VISION_RANGE, space, interiors, agent, exclude, UNSEEN_STAB_RAYS) != null:
		return false
	var victim_at: Vector3 = target.global_position
	if Vision.first_witness(_crowd.awake, victim_at, Config.VISION_RANGE, space, interiors, agent, exclude,
			UNSEEN_STAB_RAYS) != null:
		return false
	return not _patrol_sees(agent, target, space) and not _drone_sees_stab(at, victim_at, space)


## POLIZEIDROHNEN ALS ZEUGEN (_unseen_stab): Eine wache Flugstreife zählt, wenn sie Täter oder Opfer bis STAB_DRONE_REACH frei
## sieht (LAYER_BUILDINGS). Ohne das galt ein Stich direkt unter einer Drohne als ungesehen. Höchstens STAB_PATROL_RAYS Strahlen.
## Seit den Besatzungen (Fixer 2026-10-21, Nutzer: „sichtkegel aus dem auto pro insasse der am fenster sitzt“): Sehen kann nur,
## wer drin sitzt – leer abgehoben zählt sie nicht –, und nur im Kegel eines Insassen am Fenster (vehicle_guns.crew_sees, auch
## ohne Rig über virtual_eyes). Je höher sie fliegt, desto weiter (police_drones._sight_factor, wie ihre Zielsuche).
func _drone_sees_stab(at: Vector3, victim_at: Vector3, space: PhysicsDirectSpaceState3D) -> bool:
	if drones == null:
		return false
	var with_crews: bool = drones.has_method("_crews") and drones.call("_crews") != null and drones.has_method("_crew_count")
	var rays := 0
	for d in drones.drones:
		if not drones.alive(d) or bool(d.asleep):
			continue
		var crew := -1
		if with_crews:
			crew = int(drones.call("_crew_count", d, "crew_inside"))
			if crew <= 0:
				continue   # niemand an Bord, der etwas sieht
		var reach := STAB_DRONE_REACH
		if drones.has_method("_sight_factor"):
			reach *= float(drones.call("_sight_factor", d))
		var hull: Vector3 = drones.aim_point(d)
		for point: Vector3 in [at, victim_at]:
			if hull.distance_to(point) > reach:
				continue
			if crew > 0 and VehicleGuns.crew_sees(d, d.node, point, crew) == 0:
				continue   # kein Insasse schaut dorthin
			if rays >= STAB_PATROL_RAYS:
				return false
			rays += 1
			var query := PhysicsRayQueryParameters3D.create(hull, point + Vector3.UP * Config.VISION_AIM, Config.LAYER_BUILDINGS)
			if space.intersect_ray(query).is_empty():
				return true
	return false


## STREIFENWAGEN ALS ZEUGEN (_unseen_stab): Die Besatzung ist keine Figur in der Menge, und Vision zählt Insassen nur über
## window_viewers (Rigs in der Nähe – das prüft first_witness schon). Ohne das galt ein Stich in den Rücken fünf Meter vor einem
## Streifenwagen als ungesehen, und der Wagen, der früher bei JEDEM Mord in 26 m ausrückte (npc_combat.CAR_ALERT_RANGE), blieb
## stehen. Zeuge ist ein wacher, nicht vom Trupp gekaperter Streifenwagen oder Bulli (traffic: type "police"/"van", driver null)
## bis Config.VISION_RANGE mit freier Sicht (LAYER_BUILDINGS; ins Haus nur aus der Nähe, interiors.visible_inside) auf Täter oder
## Opfer. Seit den Besatzungen (Fixer 2026-10-21, Nutzer: „sichtkegel aus dem auto pro insasse der am fenster sitzt“): nur mit
## jemandem an Bord (leer am Bordstein sieht niemand) und nur im Kegel eines Insassen am Fenster (vehicle_guns.crew_sees, auch
## ohne Rig über virtual_eyes). Ohne PoliceCrews wie früher rundum. Nur, wenn Streifenwagen überhaupt mitspielen
## (npc_combat.police_cars). Höchstens STAB_PATROL_RAYS Strahlen je Frage.
func _patrol_sees(agent, target, space: PhysicsDirectSpaceState3D) -> bool:
	if _traffic == null or npc_combat == null or not bool(npc_combat.get("police_cars")):
		return false
	var crews: Variant = npc_combat.call("_crew_brain") if npc_combat.has_method("_crew_brain") else null
	if not (crews is Object) or not is_instance_valid(crews) or not (crews as Object).has_method("crew_inside"):
		crews = null
	var figures: Array = [agent, target]
	var points: Array = [agent.presence_point(), target.global_position]
	var rays := 0
	for car in _traffic.awake:
		if car == null or not (car.type_name == "police" or (crews != null and car.type_name == "van")) or car.driver != null \
				or car.asleep or float(car.health) <= 0.0:
			continue
		if not is_instance_valid(car.node):
			continue
		var crew := -1
		if crews != null:
			crew = int((crews as Object).call("crew_inside", car))
			if crew <= 0:
				continue   # alle ausgestiegen: der leere Wagen sieht nichts
		var eye: Vector3 = (car.node as Node3D).global_position + Vector3.UP * STAB_PATROL_EYE
		for i in figures.size():
			var point: Vector3 = points[i]
			var distance := eye.distance_to(point)
			if distance > Config.VISION_RANGE:
				continue
			if interiors != null and not interiors.visible_inside(figures[i], null, distance):
				continue
			if crew > 0 and VehicleGuns.crew_sees(car, car.node, point, crew) == 0:
				continue   # kein Insasse am Fenster schaut dorthin
			if rays >= STAB_PATROL_RAYS:
				return false
			rays += 1
			var query := PhysicsRayQueryParameters3D.create(eye, point + Vector3.UP * Config.VISION_AIM, Config.LAYER_BUILDINGS)
			if space.intersect_ray(query).is_empty():
				return true
	return false


## Wer den Zerfall SIEHT (Sichtkegel, freie Sicht, DISSOLVE_ALARM), flieht – statt wie früher jeder im Umkreis von 9 m,
## auch hinter Mauern und mit dem Rücken zur Tat (_alarm). Billigstes zuerst: waagerechter Abstand, dann Zeuge möglich
## und Kegel (ohne Strahl), erst dann ein Sichtstrahl, höchstens DISSOLVE_PANIC_RAYS. Die Fahrer erschrecken nur, wenn
## es jemand gesehen hat (wer schreiend wegrennt, fällt auf). Bewaffnete fliehen nicht (pedestrian.panic kehrt bei
## weapon_name sofort um) – sie werden darum VOR dem Strahlbudget übersprungen: Sonst verbrauchten zehn Milizionäre auf dem
## Kasernenhof oder Polizisten am Kontrollpunkt alle Strahlen, und kein Unbewaffneter dahinter flöhe.
func _panic_seen(target, wound: Vector3) -> void:
	if _crowd == null:
		return
	var feet: Vector3 = target.global_position
	var reach2 := DISSOLVE_ALARM * DISSOLVE_ALARM
	var space := get_world_3d().direct_space_state
	var rays := 0
	var seen := false
	for person in _crowd.awake:
		if person == target or not is_instance_valid(person):
			continue
		if person.weapon_name != "":
			continue   # flieht nicht (pedestrian.panic), also kein Strahl
		var at: Vector3 = (person as Node3D).global_position
		var dx := at.x - feet.x
		var dz := at.z - feet.z
		if dx * dx + dz * dz > reach2:
			continue
		if not Vision.can_witness(person) or not Vision.in_cone(person, feet):
			continue
		if rays >= DISSOLVE_PANIC_RAYS:
			break
		rays += 1
		if Vision.sees(person, feet, DISSOLVE_ALARM, space, interiors, target, false):
			person.panic(wound)
			seen = true
	if seen and _traffic != null:
		_traffic.scare(wound, DISSOLVE_ALARM * Config.CAR_PANIC_RADIUS_FACTOR)


## Noch eine Ladung übrig? Für Geräte, die nie feuern (Clone Shield): Magazin und Vorrat wie bei jeder Waffe, nur ohne
## Nachladezeit – ein Gerät, das zwischen zwei Einsätzen „nachlädt“, wäre nur eine Pause ohne Bild.
func has_charge(agent) -> bool:
	var stats := WeaponStats.of(agent.weapon_name)
	var gun := _gun_of(agent)
	if gun.mag_left < 0:
		gun.mag_left = _take_from_reserve(gun, stats, int(stats.get("mag", 1)))   # erstes Magazin
	return gun.mag_left > 0 or _ammo_left(gun, stats) != 0


## Eine Ladung verbrauchen (siehe has_charge). _spend_shot meldet den neuen Stand an die Agentenleiste.
func spend_charge(agent) -> void:
	var stats := WeaponStats.of(agent.weapon_name)
	var gun := _gun_of(agent)
	var size: int = int(stats.get("mag", 1))
	if gun.mag_left <= 0:
		gun.mag_left = _take_from_reserve(gun, stats, size)
	_spend_shot(gun, stats)
	if gun.mag_left <= 0 and _ammo_left(gun, stats) != 0:
		gun.mag_left = _take_from_reserve(gun, stats, size)


## Gun eines Agenten, passend zu seiner Waffe (dieselbe Zurücksetzung wie in _process beim Waffenwechsel).
func _gun_of(agent) -> Gun:
	var gun: Gun = _guns.get(agent)
	if gun == null:
		gun = Gun.new()
		gun.agent = agent
		_guns[agent] = gun
	if gun.weapon_id != agent.weapon_name:
		if gun.firing:
			_stop_firing(gun, WeaponStats.of(gun.weapon_id))
		gun.weapon_id = agent.weapon_name
		gun.cooldown = 0.0
		gun.mag_left = -1
		gun.reload_ms = 0
		gun.heat = 0.0
		gun.overheated = false
	return gun


## Gehört diese Figur zur Seite des Spielers? Ein Agent des Trupps oder ein Gefolgsmann. Schüsse des GEFOLGES
## gehen durch die eigenen Leute hindurch (_trace, Flamme, Graviton-Splitter, Keule) – Explosionen nicht. Schüsse der AGENTEN
## treffen seit 2026-10-04 auch ihre Kameraden in der Linie (Config.FRIENDLY_FIRE, Eigenbeschuss).
## Duck-typed wie überall hier: Nur Agenten haben set_disguised, nur Passanten persuaded_by. Ein Polizeiwagen
## als Schütze (npc_combat.CarGun) hat keins von beidem und gehört damit nicht dazu.
func is_squad_side(node) -> bool:
	if node == null or not is_instance_valid(node):
		return false
	if node == _wild_shooter:
		return false  # Psycho beim Schießen: trifft auch die eigenen Leute
	if node.has_method("set_disguised"):
		return true
	return node.get("persuaded_by") != null


## Bleibt dieser Gefolgsmann von einem Schuss der eigenen Seite verschont? Grundsätzlich ja: Kugeln, Flamme, Keule
## und Co. gehen durch die eigenen Leute hindurch (siehe _trace). AUSSER ein Agent schießt und der Spieler hat genau
## diesen Gefolgsmann anvisiert (aim.walker) – dann ist es Absicht, und er wird getroffen (Wunsch 2026-09-26). So
## bleibt Querschläger-Feuer ungefährlich, und wer einen Bekehrten loswerden will, kann es.
## line_of_fire: Schuss, Strahl, Flamme – was auf dem Weg liegt, wird getroffen. Dann treffen AGENTEN auch Gefolgsleute,
## die zwischen ihnen und dem Gegner stehen (Nachwunsch 2026-09-26: „meine Agents können auch aus Versehen Gefolgsleute
## treffen“). Nur Schüsse des GEFOLGES gehen weiter durch die eigenen Leute. Ohne line_of_fire (Keule, Chromotap,
## Displacertron suchen sich ihr Opfer nahe am Zielpunkt) nur der gezielt anvisierte Gefolgsmann.
## Multiplayer Stufe 0 (2026-11-17): „eigen“ heißt dasselbe Team wie der Schütze (Squads.same_side) – das Gefolge eines ANDEREN Teams
## (Versus) wird nicht geschont; „anvisiert“ ist das Ziel des Spielers dieses Schützen. Mit einem Trupp wie bisher.
func _spares_follower(shooter, walker, own_side: bool, line_of_fire := false) -> bool:
	if not own_side or walker.get("persuaded_by") == null:
		return false
	if not _pair_side(shooter, walker):
		return false
	var by_agent: bool = shooter != null and is_instance_valid(shooter) and shooter.has_method("set_disguised")
	if by_agent and line_of_fire:
		return false
	var aimed = _aim_of(shooter).walker if by_agent else null
	var deliberate: bool = by_agent and aimed != null and walker == aimed
	return not deliberate


## Wie viele Gefolgsleute höchstens (Banner, Zielanzeige). Aus followers.gd, ohne es zu laden: combat soll
## nicht an einer Datei hängen, die selbst wieder combat kennt. Ohne Manager (Tests) die Zahl des Vertrags.
func follower_limit() -> int:
	if followers != null:
		var deckel = followers.get("MAX_FOLLOWERS")
		if deckel != null:
			return int(deckel)
	return 10


func _disrupt(agent, stats: Dictionary, muzzle: Vector3, aim: Vector3) -> void:
	var reach := WeaponStats.range_with_height(stats, muzzle, aim)
	var center: Vector3 = aim if muzzle.distance_to(aim) <= reach else muzzle + (aim - muzzle).normalized() * reach
	center = _ground_at(center)
	_show_disrupt(muzzle, center, stats)
	if net_bus != null:   # Multiplayer Stufe 3: SHOT Disrupter (Ring am Ende, Blitz von der Mündung)
		net_bus.call("shot", agent, _net_weapon(agent, stats), muzzle, center, 1, 255, Vector3.UP, null)
	for walker in _targets():
		if walker.global_position.distance_to(center) <= stats["radius"]:
			if walker.get("persuaded_by") != null:
				walker.persuade(null)
			walker.panic(center, 4.0, true)


func _heal(agent, stats: Dictionary) -> void:
	agent.health = minf(agent.max_health, agent.health + stats["damage"])
	_show_heal(agent, stats["color"])
	if net_bus != null:
		net_bus.call("fx", 4, agent.global_position, 0.0, 0.0, agent)   # Multiplayer Stufe 3: FX HEAL


## Bild der Heilung (Multiplayer Stufe 3, aus _heal gezogen; Host und Mitspieler): Funkeln an der Figur und ein Lichtblitz.
func _show_heal(agent, color: Color) -> void:
	Fx.heal_particles(agent, color)
	Fx.flash(self, agent.global_position + Vector3.UP, color, 4.0, 4.0, 0.6)


## Bild des Disrupters (Multiplayer Stufe 3, aus _disrupt gezogen): Ring am Ziel, Blitz von der Mündung.
func _show_disrupt(muzzle: Vector3, center: Vector3, stats: Dictionary) -> void:
	Fx.ring(self, center, 0.5, stats["radius"], stats["color"], 0.8, 0.15)
	Fx.lightning(self, muzzle, center + Vector3.UP, stats["color"], 0.3, 2)


# ==============================================================================
#  MEDIKITS (Gürtelausrüstung, weapons.gd "item")
# ==============================================================================

## Ladungen dieses Geräts (Medikit, Auto Medikit) beim Agenten; 0, wenn er es nicht bei sich hat. Fehlt ein Eintrag in
## agent.ammo, sind die Ladungen voll (wie bei Waffen, siehe walker.ammo).
func item_count(agent, item_id: String) -> int:
	if not agent.carries(item_id):
		return 0
	return int(agent.ammo.get(item_id, WeaponStats.full_ammo(item_id)))


## Kann der Agent dieses Gerät JETZT benutzen? Der Knopf in seiner Kachel (agent_panel.gd) fragt es, um zu leuchten oder
## gedämpft zu sein: lebendig, Ladung da, verletzt (bei vollem Leben wäre die Ladung verschenkt) und die Pause seit der
## letzten Ladung vorbei. Manuell zusätzlich: nicht bewusstlos am Boden und nicht im Psycho-Anfall (er gehorcht nicht).
func can_use_medikit(agent, item_id: String, automatic := false) -> bool:
	if not agent.is_alive() or agent.health >= agent.max_health:
		return false
	if combat_rules != null and bool(combat_rules.is_denied_id(item_id)): return false   # EIN REGELWERK (E-R) (2026-11-23): Zugang des Modus (M5) – Knopf gedämpft, ohne Banner
	if not automatic and (agent.is_down or is_psycho(agent)):
		return false
	if item_count(agent, item_id) <= 0:
		return false
	return Time.get_ticks_msec() >= int(_med_until.get(agent, {}).get(item_id, 0))


## Eine Ladung verbrauchen und heilen. automatic: der Auto Medikit zündet selbst (_process), sonst klickt der Spieler den
## Knopf. KEINE Waffe: kein Alarm, keine Fahndungsmeldung, die Hand bleibt, wie sie ist. Gibt zurück, ob geheilt wurde.
func use_medikit(agent, item_id := "medikit", automatic := false) -> bool:
	# EIN REGELWERK (E-R) (2026-11-23): Zugang des Modus (M5) – Banner beim Besitzer nur beim Klick. Der Auto Medikit (automatic, jedes
	# Bild aus _process) prüft still in can_use_medikit: sonst käme das Banner alle 2 s für jeden Verletzten, auch ohne das Gerät.
	if combat_rules != null and not automatic and bool(combat_rules.denied(agent, item_id)): return false
	if not can_use_medikit(agent, item_id, automatic):
		return false
	var stats := WeaponStats.of(item_id)
	if item_id == "medikit": stats = _medikit_stats(agent, stats)   # EIN REGELWERK (E-R) (2026-11-23): G5 – UNDER FIRE 40 LP / 3 s, sonst die Tabelle (60 / 1,5 s)
	var left := item_count(agent, item_id) - 1
	agent.ammo[item_id] = left
	if not _med_until.has(agent):
		_med_until[agent] = {}
	_med_until[agent][item_id] = Time.get_ticks_msec() + int(float(stats.get("interval", 1.5)) * 1000.0)
	_heal(agent, stats)
	_play(stats.get("sounds", []), agent.global_position)
	ammo_changed.emit(agent, item_id, left)
	return true


## (Der alte Lebenssauger des Chromotap, _drain / kind "drain", ist seit 2026-10-19 entfernt: Der Chromotap setzt jetzt eine
## Zeitblase, siehe time_bubbles.gd. walker.drained bleibt – der MD-9 markiert damit den Staub.)


## CERBERUS IFF (Neubau 2026-10-19, Nutzerwunsch: „Cerberus IFF verbessern. Grafisch aufmotzen.“): Aufstellen, Freund-Feind-Zielwahl,
## Feuer, Treffer und Abbau macht sentries.gd – hier nur die Weiterleitung. agent = Besitzer (Agent oder NPC mit Beute-Cerberus).
func _deploy_turret(agent, stats: Dictionary) -> void:
	sentries.deploy(agent, stats)


## Satellite Rain: Aus dem All werden Zielstrahlen auf die Stelle gerichtet, dann schlagen glühende Stäbe
## als grelle Strahlen ein – unzählige Explosionen in der ganzen Zone, danach Brände und Rauch.
func _call_satellite(agent, stats: Dictionary, aim: Vector3) -> void:
	var center := _ground_at(_below_spider_aim(aim))
	var radius: float = stats["radius"]
	var delay: float = stats["targeting"]
	# Zielmarkierung pulsiert, bis die Satelliten feuern (jede Sekunde ein Puls, zum Ende schneller)
	var t := 0.0
	var step := 1.0
	while t < delay:
		_strikes.append({"type": "pulse", "pos": center, "time": t, "stats": stats, "agent": agent})
		t += step
		if delay - t < 3.0:
			step = 0.4
	# Kurz vor dem Einschlag richten sich die Zielstrahlen aus dem Orbit aus
	_strikes.append({"type": "lock", "pos": center, "time": maxf(0.0, delay - 1.5), "stats": stats, "agent": agent})
	_strikes.append({"type": "impact", "pos": center, "time": delay, "stats": stats, "agent": agent})
	# Bombardement: viele Einschläge, in der Mitte dichter
	var barrage: float = stats["barrage"]
	for k in int(stats["strikes"]):
		var angle := randf() * TAU
		var dist := sqrt(randf()) * radius
		var pos := _ground_at(center + Vector3(cos(angle), 0.0, sin(angle)) * dist)
		_strikes.append({"type": "rod", "pos": pos, "time": delay + randf() * barrage, "stats": stats,
			"agent": agent, "full": k % 4 == 0})
	_strikes.append({"type": "aftermath", "pos": center, "time": delay + barrage + 0.3, "stats": stats, "agent": agent})


func _update_strikes(delta: float) -> void:
	for s in _strikes.duplicate():
		s["time"] -= delta
		if s["time"] > 0.0:
			continue
		_strikes.erase(s)
		var stats: Dictionary = s["stats"]
		var pos: Vector3 = s["pos"]
		var color: Color = stats["color"]
		match s["type"]:
			"pulse":
				Fx.ring(self, pos, float(stats["radius"]), float(stats["radius"]) * 0.15, Color(1.0, 0.25, 0.15), 0.9, 0.05)
				Fx.flash(self, pos + Vector3.UP * 1.0, Color(1.0, 0.2, 0.1), 3.0, 8.0, 0.4)
			"lock":
				for k in 3:
					var a := TAU * k / 3.0
					var sky := pos + Vector3(cos(a) * 25.0, 160.0, sin(a) * 25.0)
					Fx.beam(self, sky, pos + Vector3.UP * 0.2, Color(1.0, 0.25, 0.2), 0.1, 1.5)
			"impact":
				_play(stats["blast_sounds"], pos)
				Fx.column(self, pos, 180.0, Color(1.0, 1.0, 0.9), 2.5, 0.6)
				Fx.flash(self, pos + Vector3.UP * 10.0, color, 40.0, float(stats["radius"]) * 5.0, 1.2)
				Fx.ring(self, pos, 1.0, float(stats["radius"]) * 1.8, color, 0.9, 0.06)
				_alarm(pos, PANIC_RADIUS * 3.0)
			"rod":
				# glühender Stab: kurzer, sehr heller Strahl aus dem All, dann Explosion
				Fx.column(self, pos, 160.0, color, randf_range(0.35, 0.7), 0.3)
				_explode(pos, randf_range(2.5, 4.0), stats["damage"], s["agent"], false, 1 if s["full"] else 0, true)
				if s["full"]:
					_play(["lampost_blown"], pos, -4.0)
			"aftermath":
				var radius: float = stats["radius"]
				for k in 6:
					var angle := randf() * TAU
					Fx.ground_fire(self, _ground_at(pos + Vector3(cos(angle), 0.0, sin(angle)) * randf() * radius), _materials, randf_range(5.0, 9.0))
				Fx.smoke(self, pos + Vector3.UP * 3.0, _materials, radius * 0.7, Color(0.1, 0.09, 0.09), 7.0)


func _stasis(agent, stats: Dictionary, aim: Vector3) -> void:
	var reach := WeaponStats.range_with_height(stats, agent.global_position, aim)
	var center := _ground_at(aim if agent.global_position.distance_to(aim) <= reach else agent.global_position)
	var dome := Fx.sphere(self, center, 0.5, stats["radius"], stats["color"], stats["duration"], 1.2, 0.05, stats["duration"] * 0.6)
	_fields.append({"pos": center, "radius": stats["radius"], "time": stats["duration"], "dome": dome})


func _update_fields(delta: float) -> void:
	for f in _fields.duplicate():
		f["time"] -= delta
		if f["time"] <= 0.0:
			_fields.erase(f)
	if _fields.is_empty() and not _slowed:
		return
	_slowed = not _fields.is_empty()
	# Mit Insassen: Wer verlangsamt eingestiegen ist, muss beim Erlöschen des Feldes wieder 1,0 bekommen,
	# sonst schleicht er nach dem Aussteigen für immer mit 12 %. Im Wagen selbst wirkt car.slow.
	for walker in _targets(true, true):
		walker.slow = STASIS_SLOW if _in_field(walker.global_position) else 1.0
	for car in _traffic.cars:
		car.slow = STASIS_SLOW if _in_field(car.node.global_position) else 1.0


func _in_field(pos: Vector3) -> bool:
	for f in _fields:
		if pos.distance_to(f["pos"]) <= f["radius"]:
			return true
	return false


## DISPLACERTRON (Neubau 2026-10-07): Ein Projektor-Schuss entfaltet dort, wo er auftrifft, eine Schutzkuppel (domes.gd, Halbkugel,
## stats "radius", "duration"). Von außen kommt nichts hinein – Schüsse, Strahlen, Raketen, Granaten werden gespiegelt, Explosionen
## gedämpft –, von innen schießt man ungehindert hinaus. Wer darunter steht, ist geschützt. Vorher warf die Waffe eine Person für
## ein paar Sekunden aus der Zeit. Der Schuss läuft wie jeder Strahl über _shot_hit (auch eine fremde Kuppel spiegelt ihn).
## Mitte: der Boden unter dem Einschlag. Auf einer Fläche (Boden, Dach) genau dort, an Wand oder Figur der Boden daneben/darunter.
func _displace(agent, stats: Dictionary, muzzle: Vector3, aim: Vector3) -> void:
	# NPCs, die den Displacertron als Beute tragen (weapon_drops "syndicate"), setzen die Kuppel um SICH: Auf den Gegner gezielt
	# schützte sie ihn, und mit einer Kuppel, in der sie schon stehen, brauchen sie keine zweite.
	if _is_npc_shooter(agent):
		if not domes.inside(agent.global_position):
			domes.spawn(_ground_at(agent.global_position), float(stats["radius"]), float(stats["duration"]), stats["color"], Squads.team_of(agent))   # EIN REGELWERK (E-R) (2026-11-23): C2 (NPC Team 0 = nur Weltdeckel)
		return
	var dir := (aim - muzzle).normalized()
	var hit: Dictionary = _shot_hit(muzzle, dir, WeaponStats.range_with_height(stats, muzzle, aim), agent)
	var color: Color = stats["color"]
	_shot_tracer(muzzle, hit, color, 0.06, 0.18, 4.0, 0.0)
	Fx.muzzle_flash(self, muzzle, aim - muzzle, color, 0.6)
	var point: Vector3 = hit["point"]
	var normal: Vector3 = hit["normal"]
	var center: Vector3
	if hit["walker"] != null:
		center = _ground_at(hit["walker"].global_position)
	elif hit["hit"] and normal.y > 0.5:
		center = point
	elif hit["hit"]:
		center = _ground_at(point + Vector3(normal.x, 0.0, normal.z).normalized() * 1.0)
	else:
		center = _ground_at(point)   # Reichweite zu Ende: dort, wo der Schuss niedergeht
	domes.spawn(center, float(stats["radius"]), float(stats["duration"]), color, Squads.team_of(agent))   # EIN REGELWERK (E-R) (2026-11-23): C2 – Kuppeln je Seite (Team des Werfers)
	_play(["time_machine"], center)


# ==============================================================================
#  EXPLOSIONEN, SCHADEN, BRAND
# ==============================================================================

## crater: Explosion am Boden hinterlässt einen Krater (Fx.crater) – Sprengladung, Rakete, Stolperdraht,
## Satellitenschlag. Nicht bei Autowrack und Drohnenwrack: Dort liegt das Wrack, und ein Krater darunter
## sähe aus, als wäre es eingeschlagen.
## kill_radius: so nah ist jeder sofort tot, auch ein Agent (Sprengladung, CHARGE_KILL_RADIUS).
func _explode(pos: Vector3, radius: float, damage: float, agent, sound := true, quality := 1, crater := false,
		kill_radius := 0.0) -> void:
	if net_puppet:
		return   # Multiplayer Stufe 3: beim Mitspieler entscheidet der Host (EXPLODE -> net_show_explosion)
	if net_bus != null:
		net_bus.call("explode", pos, radius, quality, (1 if crater else 0) | (2 if sound else 0))   # Multiplayer Stufe 3: EXPLODE
	explosion_caused.emit(agent, pos, radius)
	_show_explosion(pos, radius, quality, crater, sound)
	_blast(pos, radius, damage, agent, true, quality, false, false, kill_radius)
	# false: Die Fahrer erschreckt _alarm in der nächsten Zeile (36 m) – destruction täte es nur im Sprengradius.
	if destruction != null:
		shoves.blame_next(agent)   # was die Druckwelle wegschleudert, geht auf sein Konto (shove_collisions.gd)
		destruction.explosion(pos, radius, damage, false)
	_alarm(pos, PANIC_RADIUS * 1.5)


func _nuke(pos: Vector3, stats: Dictionary, agent) -> void:
	if net_puppet:
		return   # Multiplayer Stufe 3: beim Mitspieler nur das Bild (net_show_explosion, Bit nuke)
	if net_bus != null:
		net_bus.call("explode", pos, float(stats["radius"]), 0, 4 | 1 | 2)   # Multiplayer Stufe 3: EXPLODE Bit nuke
	explosion_caused.emit(agent, pos, float(stats["radius"]) * 2.0)
	var radius: float = stats["radius"]
	_show_nuke(pos, radius, stats["blast_sounds"])
	nuke_view_requested.emit(pos)
	_blast(pos, radius, stats["damage"], agent, true, 0, true)  # trocken: alles verkohlt, kein Blutring, keine Teile
	if destruction != null:
		shoves.blame_next(agent)
		destruction.explosion(pos, radius * 1.2, stats["damage"] * 3.0, false)
	shockwave.start(pos, radius, float(stats["damage"]), agent)   # die Front läuft über 72 m und schleudert, was sie erreicht
	_alarm(pos, radius * 4.0)


## Flächenschaden mit Abfall zum Rand; Autos im Radius nehmen Schaden, Figuren werden weggeschleudert.
## Die Trefferinfo (walker.set_last_hit) trägt den Stoß VOR dem Agenten-Faktor: Der eigene Agent nimmt
## halben Schaden, fliegt aber genauso weit wie jeder Passant. Verkohlt wird erst ab CHAR_BLAST_DAMAGE
## (früher 40 – jeder Raketentote war schwarz und blutete nicht); darunter Ragdoll, Teile und Blut, und
## einmal je Explosion ein Blutring, dessen Menge mit der Zahl der Toten geteilt wird (12/N). Die
## Atombombe (nuke) bleibt trocken: Sie verkohlt alle, zerteilt niemanden und zeichnet keinen Ring.
## spare_squad: Gefolgsleute bleiben verschont (nur die Graviton-Splitter, siehe _graviton) – echte
## Explosionen treffen jeden.
func _blast(pos: Vector3, radius: float, damage: float, _agent, include_agents: bool, quality := 1, nuke := false,
		spare_squad := false, kill_radius := 0.0) -> void:
	if net_puppet:
		return   # Multiplayer Stufe 3: Schaden nur beim Host
	_chain_charges(pos, radius, _agent)  # gelegte Ladungen und liegende Bomben im Umkreis gehen mit hoch
	_blast_cans(pos, radius, damage)
	_blast_depth += 1
	var bled_deaths := 0
	for walker in _targets(include_agents):
		if spare_squad and walker.get("persuaded_by") != null and _pair_side(_agent, walker):   # Multiplayer Stufe 0: dasselbe Team
			continue
		var d: float = walker.global_position.distance_to(pos)
		if d > radius:
			continue
		# SCHUTZKUPPEL (domes.gd): Eine Explosion außerhalb erreicht niemanden unter der Kuppel
		if domes != null and domes.shielded(walker.global_position, pos):
			continue
		var falloff := 1.0 - 0.6 * d / radius
		var push: Vector3 = walker.global_position - pos
		push.y = 0.0
		if push.length_squared() < 0.01:
			push = Vector3(randf_range(-1, 1), 0, randf_range(-1, 1))
		var was_dead: bool = walker.is_dead
		var chest: Vector3 = walker.global_position + Vector3.UP * 1.0
		if walker.has_method("set_last_hit"):
			walker.set_last_hit(damage * falloff, chest, "nuke" if nuke else "blast")
		_mark_blast(walker, pos, damage * falloff)
		var amount := damage * falloff * _blast_factor(walker)
		var core: float = kill_radius if combat_rules == null else float(combat_rules.core_radius(_agent, walker, kill_radius))   # EIN REGELWERK (E-R) (2026-11-23): Kern je Opfer (Paar 1,5 m, sonst kill_radius)
		if d <= core:
			# DIREKT DANEBEN IST TOT, auch für Agenten (Wunsch 2026-09-25). Vorher: 160 × 0,93 Abfall × 0,5
			# Agenten-Faktor = 74 bei 100 Lebenspunkten – der Agent stand neben seiner Ladung und lebte weiter.
			amount = maxf(amount, float(walker.max_health) + 1.0)
		_damage_walker(walker, amount, push.normalized(), true, _agent, "", 2 if d <= core else 1)   # EIN REGELWERK (E-R) (2026-11-23): ctx IMMER 2 = CTX_CORE, 1 = CTX_BLAST (Explosionsweg: kein Eigenbeschuss-Faktor, G4)
		if walker.is_dead and (nuke or damage * falloff >= Config.CHAR_BLAST_DAMAGE):
			_char(walker)
		else:
			_bleed(walker, chest, push.normalized(), damage * falloff)
			if walker.is_dead and not was_dead:
				bled_deaths += 1
				_death_blood(walker, chest, push.normalized(), damage * falloff)
		if damage * falloff > 60.0:
			_ignite(walker, 2.5, _agent)
	if bled_deaths > 0 and quality > 0:
		Marks.blood_burst(self, pos, minf(radius, 5.0), 2.0, clampf(12.0 / float(bled_deaths), 0.35, 1.0))   # vorgemerkt (_queue_blood)
		if net_bus != null:   # Multiplayer Stufe 3: FX BLOOD_BURST (a = Radius × 10, b = Menge × 100 – der Bus rundet auf u8)
			net_bus.call("fx", 5, pos, minf(radius, 5.0) * 10.0, clampf(12.0 / float(bled_deaths), 0.35, 1.0) * 100.0, null)
	if gore != null:
		gore.blast(pos, radius, damage, nuke)  # Ragdolls und liegende Leichen fliegen mit
	# Echter 3D-Abstand: Ein Flugwagen 25 m über der Straße bleibt von einer Granate unten unberührt.
	_blast_depth -= 1
	for car in _traffic.cars.duplicate():
		var d: float = car.node.global_position.distance_to(pos)
		if d <= radius + car.half_length and not (domes != null and domes.shielded(car.node.global_position, pos)):
			_damage_car(car, damage * (1.0 - 0.5 * clampf(d / radius, 0.0, 1.0)), _agent, pos)
	# DROHNEN. Sie standen bisher in KEINER Explosionsliste. drones.damage() wird in der ganzen Codebasis
	# an genau EINER Stelle gerufen – _apply_hit – und eine Explosion läuft dort nie durch: Raketen,
	# Granaten, Minen, Sprengladungen und die Atombombe lösen alle _explode aus. Eine Rakete mitten in eine
	# Drohne richtete damit NULL Schaden an. Mit der Lenkung auf Drohnen wäre genau das der Normalfall.
	# Abgestürzte bleiben im Feld stehen, bis sie aufschlagen – alive() fängt sie ab.
	if drones != null:
		for drone in drones.drones.duplicate():
			if not drones.alive(drone):
				continue
			var punkt: Vector3 = drones.aim_point(drone)
			var dd := punkt.distance_to(pos)
			# + halbe Wagenlänge, genau wie beim Verkehr vier Zeilen darüber: Seit die Flugstreife ein
			# 4,6-m-Auto ist, wäre eine Rakete ins Heck sonst ein Volltreffer ohne Schaden gewesen.
			if dd > radius + 2.3 or (domes != null and domes.shielded(punkt, pos)):
				continue
			drones.damage(drone, damage * (1.0 - 0.6 * dd / radius), punkt, (punkt - pos).normalized(), _agent)
	# MILITÄRSPINNEN: Abstand zum NÄCHSTEN PUNKT ihres Rumpfs (spiders.nearest_point), nicht zur Mitte – eine Rakete an den
	# Rand eines 6,4 m langen Körpers wäre sonst ein Fehlschuss. Kein Zuschlag wie bei der Drohne: Der Punkt liegt schon auf
	# der Haut. Die Richtung zeigt von der Explosion zur Haut; liegt sie über dem Rücken, rechnet spiders.damage den
	# Treffer von oben (Schwachstelle).
	if spiders != null:
		for spider in spiders.spiders.duplicate():
			if bool(spider.asleep) or not spiders.alive(spider):
				continue
			var nah: Vector3 = spiders.nearest_point(spider, pos)
			var dd := nah.distance_to(pos)
			if dd > radius:
				continue
			spiders.damage(spider, damage * (1.0 - 0.6 * dd / radius), nah, _blast_dir(spider, pos, nah), _agent, "blast")
	# CERBERUS-TÜRME (sentries.gd): Explosionen in der Nähe beschädigen sie, Abfall zum Rand wie bei Figuren
	if sentries != null:
		sentries.blast(pos, radius, damage, _agent)


## Richtung einer Explosion (oder eines Ionenimpulses) zur Haut einer Spinne. Liegt der Sprengpunkt auf oder in der Haut
## (Rakete oder Granate schlägt direkt im Rumpf ein: nearest_point liefert dann den Sprengpunkt selbst), wäre (nah - pos)
## ein Nullvektor – dann zählt die Richtung zur Rumpfmitte, und ein Einschlag auf dem Rücken zeigt damit weiter nach unten.
func _blast_dir(spider, pos: Vector3, nah: Vector3) -> Vector3:
	var weg := nah - pos
	if weg.length_squared() < 0.0025:
		var mitte: Vector3 = spider.node.global_position
		weg = mitte - pos
		if weg.length_squared() < 0.0025:
			return Vector3.UP
	return weg.normalized()


## RÜCKSTOSS EINES GESCHOSSES (Wunsch 2026-09-25: "etwas stärker, wenn mich eine Kugel trifft"). Zusätzlich
## zum Stoß, den jeder Treffer über walker.stagger bekommt (0,35 + 0,06 × Schaden m/s). Der hing am Schaden, und
## NPC-Waffen sind gedämpft (npc_combat.NPC_DAMAGE_FACTOR 0,3): Eine Uzi-Kugel auf einen Agenten machte 2,1 Schaden,
## also 0,48 m/s und rund 2 cm Weg. Jetzt kommt je Geschoss BULLET_PUSH + BULLET_PUSH_PER_DAMAGE × Schaden dazu:
## NPC-Uzi auf einen Agenten ~14 cm, Agenten-Uzi auf einen Passanten ~24 cm, Gewehr bis zum Deckel
## Config.STAGGER_MAX. Nur Kugeln und Laserschüsse – Flamme und Lanze treffen je Bild und schöben sonst dauerhaft.
func _bullet_push(hit: Dictionary, dir: Vector3, damage: float) -> void:
	var walker = hit["walker"]
	if walker == null or walker.is_dead or not walker.has_method("push"):
		return
	walker.push(dir, clampf(BULLET_PUSH + BULLET_PUSH_PER_DAMAGE * damage, BULLET_PUSH, BULLET_PUSH_MAX))


## Dose der Rauchgranate: das Granatmodell als RigidBody3D auf der Ebene der Trümmer und Waffen (LAYER_GORE –
## stößt an Boden, Häuser und Geländer, nie an Figuren; Schüsse und Explosionen erreichen sie über
## _push_cans/_blast_cans, nicht über die Physik). Sie fällt aus 0,3 m und rollt sich auf die Seite; nach
## life + 1 s verschwindet sie mit der Wolke.
func _smoke_can(ground: Vector3, life: float, throw_dir := Vector3.ZERO, model_id := "knockout_gas") -> RigidBody3D:
	var body := RigidBody3D.new()
	body.name = "SmokeCan"
	body.collision_layer = Config.LAYER_GORE
	body.collision_mask = Config.LAYER_GROUND | Config.LAYER_BUILDINGS | Config.LAYER_RAILING
	body.mass = CAN_MASS
	body.continuous_cd = true
	body.gravity_scale = 1.5
	body.linear_damp = 0.05
	body.angular_damp = 1.3   # gemessen: 0,8 ließ sie 7,3 m weit rollen, 1,3 rund 5,5 m
	var surface := PhysicsMaterial.new()
	surface.friction = CAN_FRICTION
	surface.bounce = CAN_BOUNCE
	body.physics_material_override = surface
	var model := WeaponModel.build(model_id, _materials)
	model.scale = Vector3.ONE * 1.4
	body.add_child(model)
	# Das Modell ist ein Zylinder entlang Z (weapon_model._gas_capsule) – die Form auch, damit sie ROLLT
	var shape := CylinderShape3D.new()
	shape.radius = CAN_RADIUS
	shape.height = CAN_LENGTH
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.rotation.x = PI * 0.5
	body.add_child(collision)
	add_child(body)
	# Quer zur Flugrichtung aufsetzen und in Flugrichtung weiterrollen (Rollen ohne Rutschen: ω = oben × v / r)
	var flat := Vector3(throw_dir.x, 0.0, throw_dir.z)
	var dir := flat.normalized() if flat.length_squared() > 0.01 \
		else Vector3(randf_range(-1, 1), 0.0, randf_range(-1, 1)).normalized()
	var axis := dir.cross(Vector3.UP).normalized()
	body.global_transform = Transform3D(Basis.from_euler(Vector3(0.0, atan2(axis.x, axis.z), 0.0)),
		ground + Vector3.UP * (CAN_RADIUS + 0.03))
	body.linear_velocity = dir * CAN_ROLL_SPEED
	body.angular_velocity = Vector3.UP.cross(body.linear_velocity) / CAN_RADIUS
	_smoke_cans.append(body)
	body.tree_exiting.connect(func() -> void: _smoke_cans.erase(body))
	var tween := body.create_tween()
	tween.tween_interval(life + 1.0)
	tween.tween_callback(body.queue_free)
	return body


## Ein Schuss (Kugel, Laser) von from in dir bis max_dist streift eine Dose: anstoßen, die Kugel fliegt weiter.
func _push_cans(from: Vector3, dir: Vector3, max_dist: float) -> void:
	for body in _smoke_cans:
		if not is_instance_valid(body):
			continue
		var p := body.global_position
		var t := (p - from).dot(dir)
		if t <= 0.0 or t > max_dist + CAN_HIT_RADIUS:
			continue
		if (from + dir * t).distance_to(p) > CAN_HIT_RADIUS:
			continue
		body.sleeping = false
		var kick := (Vector3(dir.x, 0.0, dir.z).normalized() + Vector3.UP * 0.35).normalized()
		body.apply_central_impulse(kick * body.mass * randf_range(CAN_BULLET_PUSH.x, CAN_BULLET_PUSH.y))
		body.angular_velocity += Vector3(randf_range(-8, 8), randf_range(-4, 4), randf_range(-8, 8))
		Fx.sparks(self, p, Color(1.0, 0.85, 0.5), 6, 4.0)


## Explosion: Dosen im Umkreis fliegen steil hoch wie Leichen, Teile und Waffen (Config.BLAST_LAUNCH_*).
func _blast_cans(pos: Vector3, radius: float, damage: float) -> void:
	for body in _smoke_cans:
		if not is_instance_valid(body):
			continue
		var d := body.global_position.distance_to(pos)
		if d > radius * 1.3:
			continue
		var falloff := 1.0 - 0.6 * clampf(d / (radius * 1.3), 0.0, 1.0)
		var out := body.global_position - pos
		out.y = 0.0
		if out.length_squared() < 0.01:
			out = Vector3(randf_range(-1, 1), 0.0, randf_range(-1, 1))
		var v := clampf(Config.BLAST_LAUNCH_BASE + Config.BLAST_LAUNCH_PER_DAMAGE * damage * falloff, 3.0,
			Config.BLAST_LAUNCH_MAX)
		var launch := (out.normalized() * Config.BLAST_LAUNCH_FLAT + Vector3.UP * Config.BLAST_LAUNCH_UP).normalized()
		body.sleeping = false
		body.apply_central_impulse(launch * body.mass * v)
		body.angular_velocity += Vector3(randf_range(-10, 10), randf_range(-6, 6), randf_range(-10, 10))


## Ist node gerade Psycho (Psychogas)? Schützen können auch Autos, Drohnen oder null sein.
static func is_psycho(node) -> bool:
	if node == null or not is_instance_valid(node):
		return false
	var t = node.get("psycho_time")
	return t != null and float(t) > 0.0


## Kampfwerte eines Psycho-AGENTEN: halber Schaden, mehr Streuung (einmal je Waffe erzeugt).
func _psycho_stats(weapon_id: String) -> Dictionary:
	if not _psycho_stats_cache.has(weapon_id):
		var stats := WeaponStats.of(weapon_id).duplicate()
		if stats.has("damage"):
			stats["damage"] = float(stats["damage"]) * PSYCHO_AGENT_DAMAGE
		# Nur bei Kugel und Laser ist "spread" die Streuung je Schuss – beim Flammenwerfer wäre es der
		# Öffnungswinkel des Schadenskegels, mehr Grad hieße dort MEHR Getroffene (wie npc_combat._npc_stats)
		if String(stats.get("kind", "")) in ["bullet", "laser"]:
			stats["spread"] = float(stats.get("spread", 0.0)) + PSYCHO_AGENT_SPREAD
		_psycho_stats_cache[weapon_id] = stats
	return _psycho_stats_cache[weapon_id]


## PSYCHO BALLERT (Agenten aus _process, NPCs aus npc_combat._update_fighter – ein Pfad für beide): Waffe ziehen,
## alle PSYCHO_RETARGET Sekunden ein neues Opfer – irgendwer in PSYCHO_REACH, AUCH die eigenen Leute – oder ein
## Punkt ins Blaue, dann in Feuerstößen darauf halten. Liefert false, wenn er nicht schießen kann (keine
## taugliche Waffe, leer, liegt, im Wagen): Dann rennt er nur (walker._psycho_step mit psycho_pace 1).
## Genau EIN Aufruf je Bild und Gun: Flamme und Lanze wirken vor dem Cooldown-Tor.
func psycho_fire(gun: Gun, stats: Dictionary, delta: float) -> bool:
	var shooter = gun.agent
	if shooter == null or not is_instance_valid(shooter):
		return false
	var kind := String(stats.get("kind", ""))
	var agent_side: bool = shooter.has_method("set_disguised")
	var usable: bool = shooter.weapon_name != "" and kind in PSYCHO_FIRE_KINDS and not shooter.is_down \
		and shooter.in_vehicle == null and shooter.place_down <= 0.0
	if usable and agent_side and _ammo_left(gun, stats) <= 0 and gun.mag_left <= 0:
		usable = false  # Agent hat sich leergeschossen
	if not usable:
		if gun.firing:
			_stop_firing(gun, stats)
		shooter.psycho_pace = 1.0
		shooter.facing_override = false
		return false
	# Ziehen
	if not shooter.weapon_drawn:
		gun.psycho_draw = PSYCHO_DRAW
		gun.psycho_drew = true
		if agent_side:
			draw_weapon(shooter)
		elif shooter.has_method("set_weapon_drawn"):
			shooter.set_weapon_drawn(true)
	shooter.psycho_pace = 0.35  # taumelt beim Ballern, statt zu rennen
	# Neues Ziel
	gun.psycho_retarget -= delta
	var target = gun.psycho_target
	if target != null and (not is_instance_valid(target) or target.is_dead or target.displaced or target.in_vehicle != null):
		target = null
		gun.psycho_retarget = 0.0
	if gun.psycho_retarget <= 0.0:
		gun.psycho_retarget = randf_range(PSYCHO_RETARGET.x, PSYCHO_RETARGET.y)
		target = _psycho_pick(shooter) if randf() > PSYCHO_WILD else null
		if target == null:
			var a := randf() * TAU
			gun.psycho_point = shooter.global_position + Vector3(cos(a), 0.0, sin(a)) * randf_range(4.0, 14.0) \
				+ Vector3.UP * randf_range(0.2, 1.6)
		gun.psycho_offset = Vector3(randf_range(-1, 1), randf_range(-0.5, 0.5), randf_range(-1, 1))
		gun.psycho_target = target
	var aim: Vector3 = gun.psycho_point
	if target != null:
		var chest: Vector3 = target.global_position + Vector3.UP * (0.4 if target.is_down else 1.0)
		aim = chest + gun.psycho_offset * shooter.global_position.distance_to(chest) * 0.07
	shooter.facing_override = true
	shooter.face_point = aim
	if agent_side:
		shooter.aim_pitch = _aim_pitch(shooter, aim)
	# Ziehen abwarten, Feuerstoß und Pause
	if gun.psycho_draw > 0.0:
		gun.psycho_draw -= delta
		return true
	if gun.psycho_pause > 0.0:
		gun.psycho_pause -= delta
		if gun.psycho_pause <= 0.0:
			gun.psycho_burst = randf_range(PSYCHO_BURST.x, PSYCHO_BURST.y)
		if gun.firing:
			_stop_firing(gun, stats)
		return true
	gun.psycho_burst -= delta
	if gun.psycho_burst <= 0.0:
		gun.psycho_pause = randf_range(PSYCHO_PAUSE.x, PSYCHO_PAUSE.y)
	# Erst schießen, wenn er ungefähr zum Ziel schaut (die Drehung dauert Bruchteile einer Sekunde)
	var to_aim: Vector3 = aim - shooter.global_position
	to_aim.y = 0.0
	var forward: Vector3 = -shooter.global_transform.basis.z
	forward.y = 0.0
	if to_aim.length_squared() > 0.01 and forward.normalized().dot(to_aim.normalized()) < PSYCHO_TURN_OK:
		if gun.firing:
			_stop_firing(gun, stats)
		return true
	# Auch der Psycho-Schuss lässt die Tarnung stehen – nur ein feindlicher Treffer bricht sie (_damage_walker)
	gun.fired_this_press = false
	gun.shot_pending = 0.0
	_wild_shooter = shooter
	_update_firing(gun, stats, aim, delta)
	_wild_shooter = null
	return true


## Psycho vorbei: Feuer aus, Ziel vergessen, nicht mehr zielen.
func psycho_end(gun: Gun, stats: Dictionary) -> void:
	if gun.firing:
		_stop_firing(gun, stats)
	gun.psycho_target = null
	gun.psycho_pause = 0.0
	gun.psycho_burst = 0.0
	var shooter = gun.agent
	if shooter != null and is_instance_valid(shooter):
		shooter.facing_override = false
		shooter.psycho_pace = 1.0
		# Hatte er die Waffe stecken, steckt er sie wieder ein (der Spieler hatte sie nicht gezogen)
		if gun.psycho_drew and not shooter.is_dead and shooter.weapon_drawn:
			if shooter.has_method("set_disguised"):
				shooter.weapon_drawn = false
			elif shooter.has_method("set_weapon_drawn"):
				shooter.set_weapon_drawn(false)
	gun.psycho_drew = false


## Ein zufälliges Opfer in PSYCHO_REACH: Passanten, Polizei, Fraktionen, Gefolgsleute UND Agenten – nur nicht
## der Psycho selbst, Tote, Insassen und Weggebeamte, und nicht zwei Etagen tiefer.
func _psycho_pick(shooter):
	var here: Vector3 = shooter.global_position
	var pool: Array = []
	for person in _crowd.awake:
		if person != shooter and not person.is_dead and not person.displaced and person.in_vehicle == null:
			var d: Vector3 = person.global_position - here
			if absf(d.y) <= PICK_HEIGHT and Vector2(d.x, d.z).length() <= PSYCHO_REACH:
				pool.append(person)
	for agent in _all_agents():   # Multiplayer Stufe 0: Agenten aller Trupps
		if agent != shooter and not agent.is_dead and agent.in_vehicle == null and not agent.displaced:
			var d: Vector3 = agent.global_position - here
			if absf(d.y) <= PICK_HEIGHT and Vector2(d.x, d.z).length() <= PSYCHO_REACH:
				pool.append(agent)
	return pool.pick_random() if not pool.is_empty() else null


## Betäubungsgaswolken: alle GAS_TICK Sekunden jeden darin betäuben, abgelaufene entfernen.
func _update_gas(delta: float) -> void:
	for i in range(_gas.size() - 1, -1, -1):
		var gas: Dictionary = _gas[i]
		gas["time"] -= delta
		if gas["time"] <= 0.0:
			_gas.remove_at(i)
			continue
		gas["age"] = float(gas.get("age", 0.0)) + delta
		var can = gas.get("can")
		if can != null and is_instance_valid(can):
			var at: Vector3 = (can as Node3D).global_position
			var jet = gas.get("jet")
			if jet != null and is_instance_valid(jet):
				(jet as Node3D).global_position = at + Vector3.UP * 0.12
			# Die Zone rückt langsam zur Dose nach: Der alte Rauch steht noch, der neue quillt am neuen Ort
			gas["pos"] = (gas["pos"] as Vector3).lerp(at, 1.0 - exp(-GAS_FOLLOW * delta))
		gas["tick"] -= delta
		if gas["tick"] <= 0.0:
			gas["tick"] = GAS_TICK
			_gas_contact(gas)


## Jeder in der Wolke (waagerecht im Radius, nicht mehr als GAS_HEIGHT darüber oder darunter) wird betäubt bzw.
## bleibt es. Insassen von Wagen atmen nichts ein (_targets lässt sie aus, walker.stun ebenso).
func _gas_contact(gas: Dictionary) -> void:
	var pos: Vector3 = gas["pos"]
	var cloud = gas.get("cloud")
	var has_cloud: bool = cloud != null and is_instance_valid(cloud)
	var can = gas.get("can")
	var can_at: Vector3 = (can as Node3D).global_position if can != null and is_instance_valid(can) else pos
	# Ohne Wolkenknoten (Psychogas-Pfad, Wolke schon weg): der alte Kreis, der mit der Wolke wächst
	var radius: float = float(gas["radius"]) * clampf(0.35 + float(gas.get("age", 0.0)) / 3.0, 0.35, 1.0)
	var reach: float = float(gas["radius"]) * 2.2   # grober Vorfilter: so weit reicht der Rauch höchstens
	for walker in _targets(GAS_HITS_AGENTS):
		if not walker.has_method("stun"):
			continue
		var at: Vector3 = walker.global_position
		if has_cloud:
			var near_origin := Vector2(at.x - (cloud as Node3D).global_position.x, at.z - (cloud as Node3D).global_position.z).length() <= reach
			var near_can := Vector2(at.x - can_at.x, at.z - can_at.z).length() <= reach
			if not near_origin and not near_can:
				continue
			# Brust oder Knie in einem Rauchballen = in der Wolke
			if not (cloud.touches(at + Vector3.UP * 1.0, 0.25) or cloud.touches(at + Vector3.UP * 0.35, 0.25)):
				continue
		else:
			var d: Vector3 = at - pos
			if absf(d.y) > GAS_HEIGHT or Vector2(d.x, d.z).length() > radius:
				continue
		if gas.get("effect", "stun") == "psycho":
			if walker.has_method("go_psycho"):
				walker.go_psycho(gas["stun"])
		elif combat_rules != null:   # EIN REGELWERK (E-R) (2026-11-23): R4 – Fenster und Immunität nur im Paar (sonst seconds wie bisher), 0 = nicht betäuben
			var thrower = gas.get("agent")
			if typeof(thrower) == TYPE_OBJECT and not is_instance_valid(thrower):
				thrower = null   # E-R: freigegebener Werfer (NPC ausgeblendet/zerstäubt) zählt als keiner – wie in _damage_walker
			var stun_s := float(combat_rules.stun_allowed(walker, thrower, float(gas["stun"])))
			if stun_s > 0.0:
				walker.stun(stun_s)
		else:
			walker.stun(gas["stun"])


## Explosionstreffer an der Figur merken: Die Waffen eines Explosionstoten fallen erst SPILL_DELAY später aus
## der Hand (weapon_drops.spill), also nach dem Stoß der Druckwelle (gore.blast) – mit dieser Notiz fliegen sie
## trotzdem steil hoch wie Leiche und Teile (Wunsch 2026-09-25: "auch die Waffen sollen den Impuls bekommen").
func _mark_blast(walker, pos: Vector3, strength: float) -> void:
	walker.set_meta("blast_hit", {"pos": pos, "strength": strength, "ms": Time.get_ticks_msec()})


## Krater nur, wenn die Explosion AM BODEN war (Strahl nach unten findet ihn binnen ~1 m, ebene Fläche):
## Eine Rakete, die in 1,5 m Höhe eine Wand trifft, hinterlässt dort Ruß, aber kein Loch im Gehweg.
## Größe: CRATER_SCALE × Sprengradius, gedeckelt (HE 7 m -> 2,2 m, Rakete 4,5 m -> 1,4 m).
func _crater_at(pos: Vector3, radius: float) -> void:
	var query := PhysicsRayQueryParameters3D.create(pos + Vector3.UP * 0.6, pos + Vector3.DOWN * 1.0,
		Config.LAYER_GROUND | Config.LAYER_BUILDINGS)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty() or (hit["normal"] as Vector3).y < 0.7:
		return
	Fx.crater(self, hit["position"], clampf(radius * CRATER_SCALE, CRATER_MIN, Fx.CRATER_MAX_RADIUS))


func _blast_factor(walker) -> float:
	return AGENT_BLAST_FACTOR if walker.has_method("set_disguised") else 1.0  # nur Agenten haben Tarnung


## impact_fx = false: Auto, Objekt und Struktur zeigen KEINEN eigenen Treffer-Effekt (Funken, Splitterstaub) – die Kugel bringt ihren
## Einschlag selbst mit (_bullet -> _bullet_impact). Laser, Lanze, Keule usw. lassen es bei true.
## weapon: Waffen-ID des Schusses (nur für Kellerpfeiler, Config.PILLAR_WEAPON_FACTOR) – die Waffen hier geben sie mit
## (_weapon_of), "" = unbekannt (Cerberus-Turm über sentries.gd): Standardfaktor.
func _apply_hit(hit: Dictionary, damage: float, dir: Vector3, knock: bool, shooter = null,
		car_factor := 1.0, impact_fx := true, weapon := "") -> void:
	if net_puppet:
		return   # Multiplayer Stufe 3: Schaden nur beim Host
	if hit.get("charge") != null:
		_shoot_charge(hit["charge"], shooter)  # jeder Treffer zündet, auch ein Bruchteil der Plasmalanze
		return
	if hit.get("sentry") != null:
		if sentries != null:
			sentries.damage(hit["sentry"], damage * car_factor, hit["point"], dir, shooter)   # Cerberus-Turm (Panzer rechnet er selbst)
		return
	if hit["walker"] != null:
		if damage <= 0.0:
			return  # Schaden komplett abgefangen (z. B. Panzerung): Einschlag ja, Wirkung nein
		var walker = hit["walker"]
		var was_dead: bool = walker.is_dead
		if walker.has_method("set_last_hit"):
			walker.set_last_hit(damage, hit["point"], "bullet")
		_damage_walker(walker, damage, dir, knock, shooter, weapon)   # Versus 0.9 (E1): weapon für den Waffenfaktor (2.3)
		_bleed(walker, hit["point"], dir, damage)
		if walker.is_dead and not was_dead:
			_death_blood(walker, hit["point"], dir, damage)
	elif hit["car"] != null:
		_damage_car(hit["car"], damage * CAR_BULLET_FACTOR * car_factor, shooter)
		if impact_fx:
			Fx.sparks(self, hit["point"], Color(1.0, 0.8, 0.4), 6, 5.0)
	elif hit.get("drone") != null and drones != null:
		drones.damage(hit["drone"], damage, hit["point"], dir, shooter)
	elif hit.get("spider") != null and spiders != null:
		# Rumpf oder Bein (spiders.trace): Panzer, Rücken von oben und Beine rechnet spiders.damage aus Punkt und Richtung
		spiders.damage(hit["spider"], damage, hit["point"], dir, shooter, String(hit.get("spider_part", "body")))
	elif hit.get("prop") != null and destruction != null:
		destruction.damage_prop(hit["prop"], damage, hit["point"], dir, impact_fx)
		_note_property_hit(shooter, hit["point"])
	elif hit.get("struct") != null and destruction != null:
		# Reine Statik mit eigenem Eintrag: Wahrzeichen, Hofmauern, Masten, Brüstungen. Die Normale geht
		# mit, weil destruction daran die getroffene Fläche erkennt (Ruß, Funken, absprengbare Teile).
		destruction.damage_structure(hit["struct"], damage, hit["point"], dir, hit["normal"], false, impact_fx)
		_note_property_hit(shooter, hit["point"])
	elif _is_pillar(hit):
		# KELLERPFEILER: jede Waffe, nur langsamer als Sprengstoff (siehe _hit_pillar)
		_hit_pillar(hit, damage * pillar_factor(weapon), shooter)


## Bis wohin reicht die Zielachse dieser Figur? BODY_HIGH (1,55 m) ist ein fester Wert für das Treffen im
## Gewühl; beim Zielen mit der Maus muss der Kopf einer 1,90-m-Figur aber auch erreichbar sein.
static func _aim_top(walker) -> float:
	var hoehe: float = walker.body_height if walker.get("body_height") != null else 1.8
	return maxf(BODY_HIGH, hoehe * ZONE_TOP)


## Welche Zone hat der Schuss getroffen: "kopf", "brust" oder "unten"?
## Erst wird der Kopf geprüft, und zwar über den kürzesten Abstand des SCHUSSSTRAHLS zur Kopfmitte – nicht
## über den Trefferpunkt, denn der liegt auf der Körperachse und wäre bei einem Streifschuss am Kopf genauso
## weit weg wie bei einem Bauchtreffer. Sonst entscheidet die Höhe, auf der der Strahl die Achse passiert.
## Liegende zählen immer als "unten": Wer am Boden liegt, ist ohnehin kampfunfähig, und ein Kopftreffer auf
## einen Liegenden wäre eine Hinrichtung per Zufall.
func _hit_zone(walker, from: Vector3, dir: Vector3) -> String:
	if walker.is_down:
		return "unten"
	var hoehe: float = walker.body_height if walker.get("body_height") != null else 1.8
	var kopf: Vector3 = walker.global_position + Vector3.UP * hoehe * HEAD_HEIGHT
	var t: float = (kopf - from).dot(dir)
	if t > 0.0 and (from + dir * t).distance_to(kopf) <= HEAD_RADIUS:
		return "kopf"
	var treffer: Vector3 = _body_point(walker, from, dir, hoehe * ZONE_TOP)
	var anteil: float = (treffer.y - walker.global_position.y) / maxf(hoehe, 0.01)
	if anteil >= ZONE_HEAD:
		return "kopf"
	return "brust" if anteil >= ZONE_CHEST else "unten"


## Schießt hier ein Agent des Spielers (oder sein Gefolgsmann)? Die Präzisionsregel gilt nur für sie.
func _is_agent_shooter(shooter) -> bool:
	if shooter == null or not is_instance_valid(shooter) or shooter == _wild_shooter:
		return false  # kein Kopfschuss-Sofort-Tod für den Psycho
	return shooter.has_method("set_disguised")


## Trifft pos eine Wasserfläche (flach über dem Boden)? Dann Wellenring auslösen. Liefert, ob es Wasser war.
## "Flach über dem Boden" heißt über dem Gelände an dieser Stelle (Terrain.above_ground, ohne Gelände einfach y).
func _splash(pos: Vector3, strength: float) -> bool:
	if Terrain.above_ground(pos) > 0.6 or Water.current == null or not Water.is_water(pos):
		return false
	Water.current.splash(pos, strength)
	return true


## Bricht dieser Treffer die Tarnung des Agenten? Nein bei: nicht getarnt, kein (gültiger) Schütze, er selbst, eigener
## Trupp (Agent, Psycho-Kamerad, eigene Explosion) oder Gefolge, und bei jedem Querschläger eines Schützen, der den
## Agenten gar nicht jagt (shooter_hunts == 0) – die Zeloten, die einem als Zelot getarnten Agenten beistehen, oder ein
## Streifenwagen, eine Drohne, eine Spinne, die einen feuernden Punk bekämpfen. Brand-Ticks schließt der Aufrufer aus (_dot_hit).
func _hit_breaks_disguise(agent, shooter) -> bool:
	if agent.disguise_time <= 0.0 or shooter == null or not is_instance_valid(shooter) or shooter == agent:
		return false
	if shooter.has_method("set_disguised") or shooter.get("persuaded_by") != null:
		# VERSUS (Multiplayer Stufe 3, V2): Der Treffer eines Agenten oder Gefolgsmanns eines VERFEINDETEN Teams bricht sie
		return _hostile_pair(shooter, agent)
	return shooter_hunts(shooter, agent) != 0


## VERSUS (Multiplayer Stufe 3, 2026-11-18): Gehören a und b zu verfeindeten Teams der Spielerseite (Agent oder Gefolge)?
## Einzelspieler und Koop: immer false (is_multi kurzgeschlossen).
static func _hostile_pair(a, b) -> bool:
	return Squads.is_multi() and Squads.hostile(a, b)


## Jagt dieser Schütze den Agenten? 1 = ja (Ziel oder Groll), 0 = nein (ein Querschläger), -1 = unbekannter Schütze.
## Spinne: hunt/targets/provoked (und das Ziel eines laufenden Beinstichs); Drohne: hunt/provoked (nicht target – das ist auch das Scan-Ziel); Fußkämpfer und
## Streifenwagen über npc_combat (hunts/strays_at). Für _hit_breaks_disguise und mission_cover._on_hit.
func shooter_hunts(shooter, agent) -> int:
	if shooter == null or not is_instance_valid(shooter) or agent == null:
		return -1
	var spider = shooter.get("spider")
	if spider != null:
		return 1 if (spider.hunt == agent or spider.targets.has(agent) or spider.provoked.has(agent) or spider.strike_target == agent) else 0
	if drones != null:
		for d in drones.drones:
			if is_instance_valid(d.node) and d.node == shooter:
				return 1 if (d.hunt == agent or d.provoked.has(agent)) else 0
	if npc_combat != null and is_instance_valid(npc_combat):
		if npc_combat.has_method("strays_at") and bool(npc_combat.strays_at(shooter, agent)):
			return 0
		if npc_combat.has_method("hunts") and bool(npc_combat.hunts(shooter, agent)):
			return 1
	return -1


## Schaden an einer Person; meldet Verletzung oder Tod mit dem Schützen (Aufmerksamkeit, Fraktionen).
## Versus 0.9 (E1) (2026-11-22): weapon = Waffen-ID für den Waffenfaktor (nur ausdrücklich genannt), ctx = Trefferart
## (GameRules.CTX_*, -1 = aus _blast_depth/_dot_hit bestimmt). Beide optional – alte Aufrufer bleiben gültig.
func _damage_walker(walker, amount: float, dir: Vector3, knock: bool, shooter, weapon := "", ctx := -1) -> void:
	if net_puppet:
		return   # Multiplayer Stufe 3: Schaden nur beim Host
	# FREIGEGEBENE (2026-11-16, Skriptfehler aus Graviton-Läufen: „Left operand of 'is' is a previously freed instance“ zwei Zeilen
	# tiefer): Der Schütze eines noch offenen Schwarzen Lochs war schon eingespart. Ein freigegebener Schütze zählt als keiner
	# (wie in _detonate_charge), eine freigegebene Figur nimmt keinen Schaden. Für gültige Figuren und Schützen ändert sich nichts.
	if not is_instance_valid(walker):
		return
	if typeof(shooter) == TYPE_OBJECT and not is_instance_valid(shooter):
		shooter = null
	# SCHUTZKUPPEL (domes.gd): Was ein Angreifer AUSSERHALB direkt austeilt (Flamme, Blitz, Nahkampf), erreicht niemanden darunter.
	# Explosionen prüft _blast am Sprengpunkt (_blast_depth), nicht am Werfer: Eine Ladung, über der die Kuppel erst nach dem
	# Legen aufging, soll die Leute darunter ja treffen.
	if domes != null and _blast_depth == 0 and shooter is Node3D and is_instance_valid(shooter) \
			and domes.shielded(walker.global_position, (shooter as Node3D).global_position):
		return
	var was_dead: bool = walker.is_dead
	# Trefferinfo für knock_down (Wurf, Ragdoll, Teile): nur nachtragen, wenn der Aufrufer nichts Genaueres
	# gemeldet hat (Keule, Flammenwerfer, Draht, Turm, Chromotap).
	if walker.has_method("has_pending_hit") and not walker.has_pending_hit():
		walker.set_last_hit(amount, walker.global_position + Vector3.UP * 1.0, "bullet")
	# VOR dem Schaden prüfen: Ein sterbender Gefolgsmann verliert persuaded_by schon in take_hit
	var victim_agent: bool = walker.has_method("set_disguised")
	var victim_follower: bool = not victim_agent and walker.get("persuaded_by") != null
	# EIN REGELWERK (E-R) (2026-11-23): Paarregeln, Eigenbeschuss (G4) + Aufzeichnung (CombatRules.on_damage) in JEDEM Spiel, das Regeln
	# rechnet. ctx: 0 Treffer, 1 Explosion, 2 Kern, 3 Brand, 4 Stich (GameRules.CTX_*) – der Ausdruck bleibt genau so (G4 hängt daran)
	if combat_rules != null and walker.has_method("set_disguised"): amount = combat_rules.on_damage(walker, amount, shooter, weapon, ctx if ctx >= 0 else (1 if _blast_depth > 0 else (3 if _dot_hit else 0)), knock)
	walker.apply_damage(amount, dir, knock)
	# CLONE SHIELD (seit 2026-10-06): Ein feindlicher TREFFER bricht die Tarnung, eigene Schüsse nicht mehr. Auch ein
	# tödlicher Treffer zählt (mission_cover). Ohne Schützen (Sturz, Überfahren, Einsturz, Missions-KILL) nie.
	if victim_agent and amount > 0.0 and not was_dead and not _dot_hit and _hit_breaks_disguise(walker, shooter):
		break_disguise(walker, shooter, "hit")
	if shooter == null or walker == shooter or was_dead:
		return
	# Treffer INNERHALB des eigenen Trupps (Psycho-Agent auf Kameraden, eigene Explosion) melden nichts – mit EINER
	# Ausnahme: Ein GETÖTETER Gefolgsmann ist ein Mord wie jeder andere (Wunsch 2026-09-26: „wenn jemand sieht, dass
	# ich jemanden töte, egal wen, ruft er die Polizei“). Dann zählen die Zeugen (notoriety), die Polizei in der Nähe
	# greift an (npc_combat), der Tatort wird heiß (police_response). Ein bloß VERLETZTER Gefolgsmann bleibt still:
	# npc_combat hielte ihn noch für einen der Unseren und hetzte das restliche Gefolge auf den eigenen Agenten.
	# Eigene Agenten als Opfer melden nie etwas (die Aufmerksamkeit gehört ihnen ja selbst).
	var shooter_ours: bool = is_instance_valid(shooter) \
		and (shooter.has_method("set_disguised") or shooter.get("persuaded_by") != null)
	# VERSUS (Multiplayer Stufe 3, V1): Agent/Gefolge eines VERFEINDETEN Teams als Opfer meldet wie jeder andere Treffer
	if shooter_ours and (victim_agent or (victim_follower and not walker.is_dead)) and not _hostile_pair(shooter, walker):
		return
	if walker.is_dead:
		person_killed.emit(shooter, walker)
	else:
		person_hurt.emit(shooter, walker)


## Schaden an einem Auto; der Angreifer wird am Auto vermerkt (Wrack -> Aufmerksamkeit).
## Der Fahrer erschrickt (traffic.scare_car): Er flieht von from weg – dem Einschlag einer Explosion, sonst dem
## Schützen, und ohne beides (Trümmer, Feuer) vom eigenen Wagen aus. VOR dem Schaden, denn der kann den Wagen
## zerstören, und ein Wrack erschrickt nicht mehr. traffic.car_damaged löst dagegen KEINE Panik aus – sonst
## geriete jeder in Panik, der eine Laterne rammt.
func _damage_car(car, amount: float, shooter, from := Vector3.INF) -> void:
	if net_puppet:
		return   # Multiplayer Stufe 3: Schaden nur beim Host
	if combat_rules != null: combat_rules.on_car_hit(car, shooter)   # EIN REGELWERK (E-R) (2026-11-23): A20 – Eintrag dmg 0 je Insassen einer feindlichen Seite
	if shooter != null and is_instance_valid(car.node):
		car.node.set_meta("last_attacker", shooter)
	elif _anon_depth > 0 and is_instance_valid(car.node) and car.node.has_meta("last_attacker"):
		# ANONYME Explosion (begin_anonymous): Ein älterer Schuss auf den Wagen macht seinen Schützen nicht zum Täter des Wracks
		car.node.remove_meta("last_attacker")
	if is_instance_valid(car.node):
		var danger: Vector3 = from
		if danger == Vector3.INF:
			danger = car.node.global_position
			if shooter != null and is_instance_valid(shooter) and shooter is Node3D:
				danger = (shooter as Node3D).global_position
		_traffic.scare_car(car, danger)
	_traffic.damage_car(car, amount)


## Ein Schütze hat ein Objekt oder eine Struktur getroffen. props.prop_destroyed und
## destruction.structure_destroyed melden später nur ORT und SORTE - ohne diesen Merker wäre keine
## Sachbeschädigung einem Täter zuzurechnen. Explosionen tragen sich hier ABSICHTLICH nicht ein: Sie
## kosten über EVENT_EXPLOSION ohnehin schon 12 Aufmerksamkeit, und jede Kiste im Radius soll nicht
## noch einmal obendrauf kommen.
func _note_property_hit(shooter, pos: Vector3) -> void:
	if shooter == null or not is_instance_valid(shooter):
		return
	var now := Time.get_ticks_msec()
	for entry: Dictionary in _property_hits:
		if entry["shooter"] == shooter:
			entry["pos"] = pos
			entry["ms"] = now
			return
	_property_hits.append({"shooter": shooter, "pos": pos, "ms": now})
	if _property_hits.size() > PROPERTY_BLAME_KEEP:
		_property_hits.pop_front()


## Wer hat diese Stelle zuletzt beschossen? Für notoriety.gd, wenn dort ein zerstörtes Objekt oder eine
## zerstörte Struktur gemeldet wird. null heißt: niemand, den man dafür belangen kann.
func culprit_for(pos: Vector3):
	var now := Time.get_ticks_msec()
	var best = null
	var best_distance := PROPERTY_BLAME_RANGE
	for entry: Dictionary in _property_hits:
		if now - int(entry["ms"]) > PROPERTY_BLAME_MS or not is_instance_valid(entry["shooter"]):
			continue
		var treffer: Vector3 = entry["pos"]
		var d := treffer.distance_to(pos)
		if d < best_distance:
			best_distance = d
			best = entry["shooter"]
	return best


# ==============================================================================
#  KELLERPFEILER UNTER BESCHUSS (Nutzer 2026-10-20: „jede waffen können pfeiler zerstören, es bruacht nur länger als explossives“)
# ==============================================================================
## Jede Waffe mit Schaden nimmt einem Tragpfeiler in B1 Lebenspunkte – Kugel, Laser (auch geladen), Plasmalanze, Electron Mace,
## Flammenwerfer, Scharfschützengewehr, die Klinge des MD-9, der Ionen-Impuls (_ion_pulse) und der Cerberus-Turm. Gedämpft je
## Waffe (Config.PILLAR_WEAPON_FACTOR: eine Uzi braucht im Dauerfeuer ~22 s, eine Minigun ~7 s, eine HE nur einen Knall). Der
## Weg: _apply_hit erkennt den Pfeilerkörper (_is_pillar: Meta "pillar", LAYER_BUILDINGS) -> _hit_pillar -> destruction.pillar_hit
## (Schaden, Bild, Abrieb, beim Bruch Knall, pillar_destroyed und der gerichtete Sturz wie beim Sprengen). Die Flamme fragt den
## Kegel selbst (_flame_pillars), die Klinge geht über eigene Aufträge (order_pillar_stab). Keine Wirkung: Repulsor,
## Persuadertron, Clone Shield, Scanner, Medikits und die übrigen Geräte ohne Schaden.
## SCHULD: Bricht der Pfeiler durch einen Treffer, meldet _pillar_blame den Schützen mit explosion_caused – der Bruch knallt, und
## Fahndung (notoriety._on_building_collapsed: letzte Explosion ≤ 8 s, ≤ 30 m) wie Strafgeld (mission_penalties) rechnen den
## Einsturz Sekunden später genau dieser „Explosion“ zu. Wie beim Sprengen gibt es dafür auch den Polizeieinsatz (police_response).
const PILLAR_BREAK_RADIUS := 3.0      # Radius dieser Meldung (Staubwolke um den Fuß; Panik, Gedächtnis des Strafgelds)
const PILLAR_SIZE := 0.9              # Kantenlänge eines Pfeilers (gespiegelt aus pillar_kit.SIZE, wie destruction es hält)
const PILLAR_DESTROYED := 2           # pillar_kit.DESTROYED
## KLINGE GEGEN BETON (MD-9): Rechtsklick auf einen Pfeiler schickt EINEN MD-9-Träger der Auswahl hin (jeder weitere Klick einen
## mehr – wie bei Personen, dissolve_orders). Er stellt sich vor die ihm zugewandte Fläche und sticht im Takt der Waffe zu
## (walker.stab), jeder Stich "flank_damage" × Faktor. Schluss, wenn der Pfeiler bricht, ein anderer Laufbefehl kommt (sein
## Laufziel ist nicht mehr unseres), er die Klinge wegsteckt oder wechselt, umfällt, stirbt, einsteigt – oder nach
## PILLAR_STAB_TIMEOUT ohne Ankunft.
const PILLAR_STAB_REACH := 1.0        # so nah (m, waagerecht bis zur Schaftfläche) sticht er zu
const PILLAR_STAB_STUCK := 1.6        # steckt die Navigation fest (Pfeilersaum im NavMesh), reicht das
const PILLAR_STAB_STAND := 0.55       # Laufziel so weit vor der Fläche
const PILLAR_STAB_TIMEOUT := 20.0     # so lange darf der Weg dauern
const PILLAR_STAB_HEIGHT := 1.6       # Höhenband über dem Kellerboden, in dem er stehen muss (sonst andere Ebene)
const PILLAR_STAB_GOAL_SLACK := 0.6   # weicht sein Laufziel so weit von unserem ab, hat ihm jemand etwas anderes befohlen
const PILLAR_STAB_HIT_AT := 0.17      # walker.STAB_THRUST: dann trifft die Klinge
const PILLAR_STAB_TIME := 0.42        # walker.STAB_TIME: so lange dauert ein Stoß
var _pillar_stabs: Array[Dictionary] = []   # {"agent", "info", "goal", "time", "next", "strike", "struck", "arrived"}
# Pfeiler dieses Drucks: PlayerAim.hold_pillar (Multiplayer Stufe 0)


## Ist dieser Treffer der Schaft eines Kellerpfeilers (und nicht eine Figur, ein Auto, Objekt … davor)?
static func _is_pillar(hit: Dictionary) -> bool:
	if not hit.has("collider") or not _hit_surface(hit):
		return false
	var body: Variant = hit["collider"]
	return body is Node and is_instance_valid(body) and (body as Node).has_meta("pillar")


## Faktor auf den Waffenschaden gegen Beton (Config.PILLAR_WEAPON_FACTOR, unbekannt = Standard).
static func pillar_factor(weapon: String) -> float:
	return float(Config.PILLAR_WEAPON_FACTOR.get(weapon, Config.PILLAR_WEAPON_FACTOR_DEFAULT))


## Waffe in der Hand des Schützen (Agent, Passant, Gefolge); "" für Polizeiwagen, Drohnen und alles ohne weapon_name.
static func _weapon_of(shooter) -> String:
	if shooter == null or not is_instance_valid(shooter):
		return ""
	var weapon: Variant = shooter.get("weapon_name")
	return String(weapon) if weapon is String else ""


## Kugel, Strahl, Blitz oder Turmschuss auf einen Pfeiler (aus _apply_hit; amount schon gedämpft).
func _hit_pillar(hit: Dictionary, amount: float, shooter) -> void:
	if interiors == null or amount <= 0.0 or not interiors.has_method("pillar_info"):
		return
	var info: Dictionary = interiors.pillar_info(hit["collider"])
	if info.is_empty():
		return
	info["body"] = hit["collider"]
	_pillar_damage(info, amount, hit["point"], hit["normal"], shooter)


## Schaden an einem Pfeiler über destruction (Bild, Abrieb, Bruch, Sturz); bricht er dabei, ist der Schütze der Täter.
func _pillar_damage(info: Dictionary, amount: float, at: Vector3, normal: Vector3, shooter) -> void:
	if destruction == null or not destruction.has_method("pillar_hit"):
		return
	if bool(destruction.pillar_hit(info, amount, at, normal)):
		_pillar_blame(shooter, info.get("center", at))


## Ein Pfeiler ist durch einen Treffer gebrochen: knallt wie eine Explosion (siehe oben, SCHULD) und erschreckt die Umstehenden.
func _pillar_blame(shooter, at: Vector3) -> void:
	explosion_caused.emit(shooter if shooter != null and is_instance_valid(shooter) else null, at, PILLAR_BREAK_RADIUS)
	_alarm(at, PANIC_RADIUS)


## FLAMME AN BETON: Pfeiler im Kegel nehmen je Feuerstoß amount (× Faktor des Flammenwerfers). Nur wenn die Mündung in einem B1
## steht (locate: ein Blick in die Häuser des eigenen Blocks) und nur die Pfeiler DIESES Kellers – die Flamme geht durch keine
## Hauswand. Geprüft wird der Punkt des Schafts, der der Flammenachse am nächsten liegt (wie bei der Spinne).
func _flame_pillars(shooter, muzzle: Vector3, dir: Vector3, reach: float, cone: float, amount: float) -> void:
	if interiors == null or destruction == null or not interiors.has_method("locate"):
		return
	var spot: Dictionary = interiors.locate(muzzle)
	if spot.is_empty() or int(spot["level"]) != Levels.basement(1):
		return
	var entry = spot["entry"]
	var pillars: Array = entry.pillars
	if pillars.is_empty() or not is_instance_valid(entry.body):
		return
	var damage := amount * pillar_factor(_weapon_of(shooter))
	var floor_y := float(interiors.floor_world_y(entry, Levels.basement(1)))
	var at: Vector3 = entry.body.global_position
	var half := PILLAR_SIZE / 2.0
	for i in pillars.size():
		var pillar: Dictionary = pillars[i]
		if int(pillar.get("state", 0)) >= PILLAR_DESTROYED:
			continue
		var c: Vector2 = pillar["center"]
		var box := AABB(Vector3(at.x + c.x - half, floor_y, at.z + c.y - half), Vector3(PILLAR_SIZE, 2.9, PILLAR_SIZE))
		var axis := muzzle + dir * clampf((box.get_center() - muzzle).dot(dir), 0.0, reach)
		var near := axis.clamp(box.position, box.end)
		var to := near - muzzle
		if to.length() > reach or (to.length() > 0.5 and to.normalized().dot(dir) < cone):
			continue
		var info := {"entry": entry, "index": i, "side": pillar["side"], "center": Vector3(at.x + c.x, floor_y, at.z + c.y),
			"body": pillar.get("body")}
		_pillar_damage(info, damage, near, -dir, shooter)


## Pfeiler unter dem Zeiger: was die Mausanzeige zeigt (target_info.hovered_pillar), sonst der Zielstrahl. {} = keiner.
## Lokaler Füller (Multiplayer Stufe 0): beim Druck nach local_aim.pillar (_fill_press_targets).
func _pillar_at_cursor() -> Dictionary:
	if interiors == null or not interiors.has_method("pillar_info"):
		return {}
	var body: Variant = null
	if hud_target_info != null and is_instance_valid(hud_target_info) and hud_target_info.has_method("hovered_pillar"):
		var hov: Dictionary = hud_target_info.hovered_pillar()
		if not hov.is_empty() and is_instance_valid(hov["entry"]):
			var pillars: Array = hov["entry"].pillars
			var index := int(hov["index"])
			if index >= 0 and index < pillars.size():
				body = (pillars[index] as Dictionary).get("body")
	if body == null or not is_instance_valid(body):
		var hit := _aim_trace(local_aim.ray_from, local_aim.ray_dir)
		if not _is_pillar(hit):
			return {}
		body = hit["collider"]
	var info: Dictionary = interiors.pillar_info(body)
	if not info.is_empty():
		info["body"] = body
	return info


static func _carries_dissolver(agent) -> bool:
	return agent.weapon_name != "" and String(WeaponStats.of(agent.weapon_name).get("kind", "")) == "dissolve"


## Rechtsklick auf einen Pfeiler mit einem MD-9 in der Auswahl (press, nach Personen): der nächste MD-9-Träger, der nicht
## schon an DIESEM Pfeiler ist, geht hin. true = der Klick ist erledigt – außer ein anderer Ausgewählter hat eine schießende Waffe
## gezogen: Dann bleibt er sein Schuss (die Uzis daneben schießen auf denselben Pfeiler).
## Der Pfeiler kommt aus dem Zielzustand (aim.pillar, beim Druck vom Füller belegt – Multiplayer Stufe 0).
func _request_pillar_stab() -> bool:
	if destruction == null or _squad == null or not _selection_has_dissolver(_pa):
		return false
	var info: Dictionary = _pa.pillar
	if info.is_empty() or int(info.get("state", 0)) >= PILLAR_DESTROYED:
		return false
	var best = null
	var best_d := INF
	for agent in _pa.group:
		if not agent.is_alive() or agent.is_down or agent.in_vehicle != null or not _carries_dissolver(agent):
			continue
		var busy := pillar_stab_target(agent)
		if not busy.is_empty() and busy["entry"] == info["entry"] and int(busy["index"]) == int(info["index"]):
			continue
		var d: float = agent.global_position.distance_to(info["center"])
		if d < best_d:
			best_d = d
			best = agent
	if best != null:
		order_pillar_stab(best, info)
		if _sfx != null and _pa.player == Squads.LOCAL_PLAYER:   # Rückmeldung nur an den lokalen Spieler
			_sfx.play(Config.SFX_GO_THERE)
		elif net_bus != null and banner != null and banner.has_method("post_for"):
			banner.call("post_for", _pa.player, "", Color.WHITE, 0.0, Config.SFX_GO_THERE)   # Multiplayer Stufe 3: Ton beim Spieler
	_pa.hold_pillar = info   # bleibt die Taste unten, folgen alle MD-9-Träger (_hold_all)
	return not _shooters_drawn(_pa)


## Rechte Taste auf einem Pfeiler GEHALTEN (_hold_all): jeder ausgewählte MD-9-Träger, der noch nicht an ihm ist, geht hin.
func _pillar_stab_all(info: Dictionary) -> void:
	if _squad == null or interiors == null or int(interiors.pillar_state(info["entry"], int(info["index"]))) >= PILLAR_DESTROYED:
		return
	for agent in _pa.group:
		if not agent.is_alive() or agent.is_down or agent.in_vehicle != null or not _carries_dissolver(agent):
			continue
		var busy := pillar_stab_target(agent)
		if busy.is_empty() or busy["entry"] != info["entry"] or int(busy["index"]) != int(info["index"]):
			order_pillar_stab(agent, info)


## Auftrag „Pfeiler mit der Klinge bearbeiten“ (öffentlich für Tests). info wie building_interiors.pillar_info (+ "body").
func order_pillar_stab(agent, info: Dictionary) -> void:
	cancel_pillar_stab(agent)
	if dissolve_orders != null:
		dissolve_orders.cancel(agent)
	if persuade_orders != null and persuade_orders.has_method("cancel"):
		persuade_orders.cancel(agent)
	var order := {"agent": agent, "info": info, "goal": Vector3.INF, "time": 0.0, "next": 0.0, "strike": -1.0, "struck": false,
		"arrived": false}
	_pillar_stabs.append(order)
	_pillar_stab_walk(order)


func cancel_pillar_stab(agent) -> void:
	for order: Dictionary in _pillar_stabs.duplicate():
		if order["agent"] == agent:
			_pillar_stabs.erase(order)


## An welchem Pfeiler arbeitet dieser Agent mit der Klinge? {} = an keinem.
func pillar_stab_target(agent) -> Dictionary:
	for order: Dictionary in _pillar_stabs:
		if order["agent"] == agent:
			return order["info"]
	return {}


## Blickpunkt eines Agenten mit Pfeiler-Auftrag (Schaftmitte auf Brusthöhe), sonst Vector3.INF.
func _pillar_stab_aim(agent) -> Vector3:
	for order: Dictionary in _pillar_stabs:
		if order["agent"] == agent:
			var c: Vector3 = order["info"]["center"]
			return c + Vector3.UP * 1.1
	return Vector3.INF


## Waagerechter Abstand zur Schaftfläche und der Punkt darauf, der der Figur am nächsten liegt (y = Brusthöhe).
func _pillar_face(info: Dictionary, from: Vector3) -> Array:
	var c: Vector3 = info["center"]
	var half := PILLAR_SIZE / 2.0
	var near := Vector3(clampf(from.x, c.x - half, c.x + half), c.y + 1.1, clampf(from.z, c.z - half, c.z + half))
	return [Vector2(from.x - near.x, from.z - near.z).length(), near]


## Hinlaufen: vor die zugewandte Fläche (bei einem Agenten mitten im Schaft: auf die Hausseite des Pfeilers).
func _pillar_stab_walk(order: Dictionary) -> void:
	var agent = order["agent"]
	var info: Dictionary = order["info"]
	var face: Array = _pillar_face(info, agent.global_position)
	var near: Vector3 = face[1]
	var out := Vector3(agent.global_position.x - near.x, 0.0, agent.global_position.z - near.z)
	if out.length_squared() < 0.0001:
		var side: Vector3 = info.get("side", Vector3.ZERO)
		out = -side
	var goal := Vector3(near.x, float((info["center"] as Vector3).y), near.z) + out.normalized() * PILLAR_STAB_STAND
	agent.move_to(goal)
	order["goal"] = agent.nav_agent.target_position if agent.nav_agent != null else goal
	order["arrived"] = false


## Je Bild (_process): laufen, ankommen, zustechen.
func _update_pillar_stabs(delta: float) -> void:
	if _pillar_stabs.is_empty():
		return
	for order: Dictionary in _pillar_stabs.duplicate():
		var agent = order["agent"]
		var info: Dictionary = order["info"]
		if agent == null or not is_instance_valid(agent) or agent.is_dead or not agent.is_alive() or agent.is_down \
				or agent.in_vehicle != null or agent.displaced or is_psycho(agent) or not _carries_dissolver(agent) \
				or (bool(order["arrived"]) and not agent.weapon_drawn):
			_pillar_stabs.erase(order)   # umgeworfen, tot, eingestiegen, gewechselt, weggesteckt: Auftrag vorbei
			continue
		var state := int(interiors.pillar_state(info["entry"], int(info["index"]))) if interiors != null else -1
		if state < 0 or state >= PILLAR_DESTROYED:
			_pillar_stabs.erase(order)   # gebrochen (oder Haus weg): stehen bleiben, wo er ist
			continue
		var goal: Vector3 = order["goal"]
		var now_goal: Vector3 = agent.nav_agent.target_position if agent.nav_agent != null else goal
		if Vector2(now_goal.x - goal.x, now_goal.z - goal.z).length() > PILLAR_STAB_GOAL_SLACK:
			_pillar_stabs.erase(order)   # ein anderer Befehl (Linksklick, neues Ziel): der gilt
			continue
		order["time"] = float(order["time"]) + delta
		order["next"] = float(order["next"]) - delta
		var strike := float(order["strike"])
		if strike >= 0.0:
			# Stoß läuft: im Augenblick HIT_AT trifft die Klinge, danach zu Ende animieren
			strike += delta
			order["strike"] = strike
			if not bool(order["struck"]) and strike >= PILLAR_STAB_HIT_AT:
				order["struck"] = true
				_pillar_stab_hit(agent, info)
			if strike >= PILLAR_STAB_TIME:
				order["strike"] = -1.0
			continue
		var face: Array = _pillar_face(info, agent.global_position)
		var gap := float(face[0])
		var dy: float = agent.global_position.y - float((info["center"] as Vector3).y)
		var stuck: bool = agent.nav_agent != null and agent.nav_agent.is_navigation_finished()
		var close := absf(dy) < PILLAR_STAB_HEIGHT and (gap <= PILLAR_STAB_REACH or (stuck and gap <= PILLAR_STAB_STUCK))
		if not close:
			if bool(order["arrived"]) or (stuck and float(order["time"]) > 0.5):
				_pillar_stab_walk(order)   # weggestoßen oder falsch angekommen: neu ansetzen
			if float(order["time"]) > PILLAR_STAB_TIMEOUT:
				_pillar_stabs.erase(order)
				agent.move_to(agent.global_position)
			continue
		if not bool(order["arrived"]):
			order["arrived"] = true
			agent.move_to(agent.global_position)   # stehen bleiben (walker.stab verlangt es)
			order["goal"] = agent.nav_agent.target_position if agent.nav_agent != null else agent.global_position
			draw_weapon(agent)
		if agent.place_down > 0.0 or float(order["next"]) > 0.0:
			continue
		order["next"] = maxf(float(WeaponStats.of(agent.weapon_name).get("interval", 0.6)), PILLAR_STAB_TIME)
		order["strike"] = 0.0
		order["struck"] = false
		agent.stab((face[1] as Vector3) - agent.global_position)


## Die Klinge trifft den Beton: Splitter und Funken an der Fläche, ein heller Schlag, Schaden "flank_damage" × Faktor.
func _pillar_stab_hit(agent, info: Dictionary) -> void:
	var face: Array = _pillar_face(info, agent.global_position)
	if float(face[0]) > PILLAR_STAB_STUCK + 0.4:
		return   # im Ausholen weggestoßen: daneben
	var point: Vector3 = face[1]
	var normal := Vector3(agent.global_position.x - point.x, 0.0, agent.global_position.z - point.z)
	normal = normal.normalized() if normal.length_squared() > 0.0001 else -(info.get("side", Vector3.FORWARD) as Vector3)
	var stats := WeaponStats.of(agent.weapon_name)
	impacts.bullet(point, normal, -normal, Impacts.STONE, false)
	Fx.sparks(self, point, stats.get("color", Color(0.3, 0.85, 1.0)), 8, 3.5)
	_play(["ricochet", "ricochet_3"], point, -10.0)
	var amount := float(stats.get("flank_damage", 22.0)) * pillar_factor(agent.weapon_name)
	_pillar_damage(info, amount, point, normal, agent)


## Schießt ein NPC (bewaffneter Passant, Polizeiauto)? Dessen Schüsse treffen auch die Agenten.
static func _is_npc_shooter(shooter) -> bool:
	return shooter != null and is_instance_valid(shooter) \
		and (not shooter.has_method("set_disguised") or shooter == _wild_shooter)


## Traf eine Waffe eine Oberfläche (Wand, Boden) statt einer Figur, eines Autos oder Objekts?
static func _hit_surface(hit: Dictionary) -> bool:
	# Obere Wandhälfte einer Etage (LAYER_WALL_UPPER): unsichtbar, ein Einschussloch hinge mitten im Raum
	if hit.has("collider") and hit["collider"] is CollisionObject3D \
			and ((hit["collider"] as CollisionObject3D).collision_layer & Config.LAYER_WALL_UPPER) != 0:
		return false
	# "struct" gehört in diese Liste: Sonst bekäme jedes getroffene Wahrzeichen ZUSÄTZLICH zum
	# Strukturschaden ein Einschussloch - bei der Minigun 16 Stück je Sekunde auf derselben Fläche.
	return hit["hit"] and hit["walker"] == null and hit["car"] == null and hit.get("prop") == null \
		and hit.get("drone") == null and hit.get("struct") == null and hit.get("charge") == null \
		and hit.get("spider") == null and hit.get("sentry") == null


## Schuss auf eine Glasscheibe einer Fassade? Dann Riss bzw. Zerspringen statt Einschussloch.
func _hit_glass(hit: Dictionary, damage: float) -> bool:
	return destruction != null and hit.has("collider") and destruction.hit_glass(hit["collider"], hit["point"], hit["normal"], damage)


## BLUT-WARTESCHLANGE (Ruckler 2026-11-15, Messlauf mit Stoppuhren je Funktion): Marks.blood_hit kostet 1,3–2,7 ms je Treffer
## (bis zu zehn Flecken, Streifen, Wandspritzer) und lief im Bild des Schusses – zwei NPC-Schüsse mit Treffer im selben Bild
## machten aus npc_combat ein 4–5-ms-Bild, eine Explosion mit fünf Getroffenen legte 4,8 ms Blut auf ihr ohnehin teuerstes Bild.
## Die Spritzer werden deshalb nur VORGEMERKT und am Ende von _process abgearbeitet: je Bild so viele, wie ins Budget passen
## (mindestens einer), bei langer Schlange entsprechend mehr. Es geht nichts verloren und nichts wird ausgedünnt – das
## Blut erscheint höchstens ein paar Bilder später, in der Reihenfolge der Treffer und mit deren Werten (Ort, Richtung,
## Bodenhöhe, Stärke). gore.start_trail bleibt sofort (billig, fragt den Zustand der Figur im Augenblick des Treffers).
## NACHARBEIT 2026-11-16 (Messlauf mit sechs gezündeten Ladungen, Stoppuhren im Speicher). Das Bild der Explosion blieb bei
## 10–19 ms Skriptzeit (das erste der Sitzung 37 ms), weil
##   - der größte Teil des Bluts gar nicht hier durchlief: gore.gd ruft Marks beim Zerteilen direkt. Vorgemerkt wird jetzt in
##     Marks selbst (Marks.queue_sink = _queue_blood, siehe marks.gd VORMERKEN) – hier kommen damit die Blut-Ereignisse ALLER
##     Aufrufer an, auch Lachen (blood_pool). _bleed, _death_blood und der Blutring in _blast rufen Marks wieder direkt,
##   - die Schlange im Bild der Explosion schon den ersten Eintrag abarbeitete (1,2–2,7 ms obendrauf): War _process in diesem
##     Bild schon teuer (BLOOD_BUSY_US), setzt das Blut aus – höchstens BLOOD_SKIP_MAX Bilder hintereinander,
##   - das Budget mit der Länge der Schlange unbegrenzt wuchs und der letzte Eintrag es beliebig überzog: Jetzt ist es
##     gedeckelt (BLOOD_BUDGET_MAX_US), und vor jedem weiteren Eintrag eines Bilds wird geschätzt, ob er noch hineinpasst
##     (_blood_next_us: träger Höchstwert der zuletzt gemessenen Folge-Einträge). Der erste Eintrag eines Bilds läuft immer.
##     Erst über BLOOD_QUEUE_RUSH wartenden Einträgen wächst es wieder langsam mit (nichts soll sich stauen).
## Folge (Nachher-Lauf, sechs Explosionen mit 1–3 Toten): das Blut beginnt ein Bild nach der Explosion und ist nach 4–6 Bildern
## fertig (vorher 2–3), kein Folgebild über 3,7 ms; alle 124 vorgemerkten Ereignisse des Laufs wurden ausgeführt. Im Bild der
## Explosion selbst bleibt, was gore.gd beim Zerteilen tut (bei drei der sechs Explosionen ein gore._gib-Aufruf von 3,8–4,0 ms
## je Opfer; nicht weiter zerlegt) – das liegt nicht in dieser Datei.
const BLOOD_BUDGET_US := 1200      # Zeit je Bild für vorgemerktes Blut ...
const BLOOD_QUEUE_STEP := 6        # ... und je so viele wartende Einträge noch einmal so viel ...
const BLOOD_BUDGET_MAX_US := 3000  # ... aber nie mehr als das,
const BLOOD_QUEUE_RUSH := 48       # außer es warten mehr als so viele:
const BLOOD_RUSH_US := 50          # dann je weiterem wartenden Eintrag so viel dazu
const BLOOD_BUSY_US := 1500        # so viel hat _process in diesem Bild schon verbraucht: Blut setzt aus ...
const BLOOD_SKIP_MAX := 2          # ... höchstens so viele Bilder hintereinander
var _blood_queue: Array = []       # je Eintrag [Art (Marks.Q_*), Werte des Marks-Aufrufs] – Werte[0] ist der Elternknoten
var _blood_skips := 0
var _blood_next_us := 400          # Schätzwert für einen weiteren Eintrag im selben Bild (Mikrosekunden)
var _process_t0 := 0               # Beginn von _process in diesem Bild (Mikrosekunden)


## Senke von Marks (Marks.queue_sink): ein Blut-Ereignis vormerken
func _queue_blood(kind: int, args: Array) -> void:
	_blood_queue.append([kind, args])


func _drain_blood() -> void:
	if _blood_queue.is_empty():
		_blood_skips = 0
		return
	var t0 := Time.get_ticks_usec()
	var busy := t0 - _process_t0 >= BLOOD_BUSY_US
	if busy and _blood_skips < BLOOD_SKIP_MAX:
		_blood_skips += 1
		return
	_blood_skips = 0
	var waiting := _blood_queue.size()
	@warning_ignore("integer_division")
	var budget: int = mini(BLOOD_BUDGET_US * (1 + waiting / BLOOD_QUEUE_STEP), BLOOD_BUDGET_MAX_US)
	if waiting > BLOOD_QUEUE_RUSH:
		budget += BLOOD_RUSH_US * (waiting - BLOOD_QUEUE_RUSH)
	if busy:
		budget = 0   # ausgesetzt, so oft es ging: in einem teuren Bild nur der eine Eintrag
	var done := 0
	while done < waiting:
		var spent := Time.get_ticks_usec() - t0
		if done > 0 and spent + _blood_next_us > budget:
			@warning_ignore("integer_division")
			_blood_next_us = maxi(_blood_next_us * 3 / 4, 200)   # abgewiesen: Schätzwert klingt ab, sonst bliebe es bei einem je Bild
			break
		var e: Array = _blood_queue[done]
		done += 1
		Marks.run_queued(int(e[0]), e[1])
		if done > 1:
			@warning_ignore("integer_division")
			_blood_next_us = maxi(Time.get_ticks_usec() - t0 - spent, _blood_next_us * 3 / 4)
	if done >= _blood_queue.size():
		_blood_queue.clear()
	else:
		_blood_queue = _blood_queue.slice(done)


## Blutspritzer an einer getroffenen Figur (höchstens alle BLOOD_INTERVAL_MS, verkohlte Figuren bluten nicht).
func _bleed(walker, point: Vector3, dir: Vector3, damage: float) -> void:
	if walker.has_meta("charred"):
		return
	var now := Time.get_ticks_msec()
	if now - int(walker.get_meta("blood_ms", 0)) < BLOOD_INTERVAL_MS:
		return
	walker.set_meta("blood_ms", now)
	if combat_rules != null and walker.has_meta(&"net_fog"):   # EIN REGELWERK (E-R) (2026-11-23): Meta nur mit Seiten-Nebel. Versus 0.9 (E1) Nacharbeit (Test-Trupp): Host zeigt am verborgenen
		if net_bus != null:   # ... Gegner weder Fleck noch Spur (Nebel-Leck „Blut am Ort“); HIT an seinen Besitzer bleibt (event_host filtert)
			net_bus.call("hit", walker, point, dir, damage, "blast" if _blast_depth > 0 else "bullet")
		return
	Marks.blood_hit(self, point, dir, walker.global_position.y + 0.02, maxf(damage, 5.0))   # vorgemerkt (_queue_blood)
	if gore != null:
		gore.start_trail(walker)  # Verwundete tropfen beim Weiterlaufen
	if net_bus != null:   # Multiplayer Stufe 3: HIT (nach der Drossel), Art aus dem Zusammenhang (_blast zählt _blast_depth)
		net_bus.call("hit", walker, point, dir, damage, "blast" if _blast_depth > 0 else "bullet")


## Frischer Tod (nicht verkohlt): ein großer Schwall, einmal je Figur.
func _death_blood(walker, point: Vector3, dir: Vector3, damage: float) -> void:
	if walker.has_meta("charred") or walker.has_meta("blood_death"):
		return
	walker.set_meta("blood_death", true)
	Marks.blood_death(self, point, dir, walker.global_position.y + 0.02, maxf(damage, 20.0))   # vorgemerkt (_queue_blood)


## Tote Figur: nach dem Umfallen breitet sich eine Blutlache unter ihr aus (nicht bei verkohlten).
## Eine Ragdoll liegt erst nach bis zu 3,5 s still – so lange wird gewartet (Meta "ragdoll", gore.gd), sonst
## läge die Lache dort, wo die Leiche losflog. Ohne Kopf zählt die Rumpfmitte.
func _on_walker_died(walker) -> void:
	if walker.has_meta("blood_pool"):
		return
	walker.set_meta("blood_pool", true)
	await get_tree().create_timer(0.8).timeout
	var waited := 0.0
	while is_instance_valid(walker) and walker.has_meta("ragdoll") and waited < 5.0:
		await get_tree().create_timer(0.25).timeout
		waited += 0.25
	if not is_instance_valid(walker) or walker.has_meta("charred"):
		return
	var center: Vector3 = walker.global_position
	var top: Node3D = null
	if not walker.rig.is_empty():
		top = walker.rig.get("upper") if walker.has_meta("gib_head") else walker.rig.get("head")
	if top != null and top.global_position.distance_to(walker.global_position) < 2.5:
		center = (walker.global_position + top.global_position) * 0.5
	Marks.blood_pool(self, walker, _ground_at(center, walker.global_position.y))


## Versus 0.9 (E1) (2026-11-22): weapon = Waffe des Brandlegers (Flamer: Faktor auch auf den Brand) – EIN REGELWERK (E-R) (2026-11-23): im Eintrag immer.
func _ignite(walker, seconds: float, source = null, weapon := "") -> void:
	if walker.is_dead:
		return
	var entry: Dictionary = _burning.get(walker, {})
	if entry.is_empty():
		entry = {"time": seconds, "fx": Fx.burning(walker, _materials), "source": source}
		if weapon != "": entry["weapon"] = weapon   # EIN REGELWERK (E-R) (2026-11-23): immer eintragen (nur CombatRules.on_damage liest sie)
		_burning[walker] = entry
		walker.set_meta("burning", true)  # brennende Figuren ruhen nicht (activity_manager.gd)
		if walker.has_method("wake"):
			walker.wake(seconds + 2.0)
		if walker.has_method("panic"):
			walker.panic(walker.global_position + Vector3(randf_range(-2, 2), 0, randf_range(-2, 2)), seconds + 2.0, true)
		if net_bus != null:
			net_bus.call("burn", walker, seconds)   # Multiplayer Stufe 3: BURN (neu angezündet)
	else:
		if net_bus != null and seconds > float(entry["time"]) + 0.5:
			net_bus.call("burn", walker, seconds)   # Multiplayer Stufe 3: BURN verlängert (gedrosselt über die 0,5 s)
		entry["time"] = maxf(entry["time"], seconds)


## FEUERTOD: Wer brennend umkommt, fällt NICHT in dem Augenblick um, in dem seine Lebenspunkte auf null
## gehen. Stattdessen läuft er noch Config.BURN_DEATH_RUN Sekunden schreiend und brennend weiter und bricht
## erst dann zusammen. Das ist das Bild, das man von einem Feuer im Kopf hat – und spielerisch trägt es:
## Ein brennender Mensch rennt in Panik in die Menge und zündet dort nichts an, aber alle stieben auseinander.
##
## WARUM ALS AUFSCHUB DES TODES und nicht als "toter, der noch läuft": is_dead ist im ganzen Projekt die
## Zusicherung "diese Figur bewegt sich nicht mehr" – walker._physics_process steigt bei is_down aus,
## pedestrian.panic() steigt bei is_dead aus, Blutlache, Leichenverwaltung, Fahndung und das Nahscan-Panel
## hängen daran. Ein laufender Toter hätte jede dieser Stellen einzeln gebrochen. Solange der Todeslauf
## läuft, ist die Figur formal noch am Leben (health 0,001) – nur ist sie nicht mehr zu retten, und das
## Feuer zieht ihr keine Punkte mehr ab. Am Ende stirbt sie über den normalen Weg, samt Abschussgutschrift
## (_damage_walker meldet person_killed) und Verkohlung.
##
## Ein Schuss beendet den Lauf sofort: Er tötet über den gewöhnlichen Schadensweg, is_dead wird wahr, und
## der Zweig unten räumt Feuer und Eintrag ab.
func _update_burning(delta: float) -> void:
	for walker in _burning.keys():
		var entry: Dictionary = _burning[walker]
		if not is_instance_valid(walker):
			_burning.erase(walker)
			continue
		var source = entry.get("source")
		var valid_source = source if source != null and is_instance_valid(source) else null
		var run := float(entry.get("run", 0.0))
		if run > 0.0 and not walker.is_dead:
			# TODESLAUF: Brenndauer und Schaden ruhen, nur noch Rennen und Schreien.
			entry["run"] = run - delta
			_burn_scream(walker, entry, delta)
			if entry["run"] <= 0.0:
				# Jetzt fällt er – in Laufrichtung, damit er nicht rückwärts umkippt. Trefferart "fire":
				# Feuertote werden nie zerteilt, die 999 hieße sonst "Kopf ab" eine Zeile vor dem Verkohlen.
				if walker.has_method("set_last_hit"):
					walker.set_last_hit(10.0, walker.global_position + Vector3.UP, "fire")
				_dot_hit = true
				_damage_walker(walker, 999.0, -walker.global_transform.basis.z, false, valid_source, String(entry.get("weapon", "")))   # EIN REGELWERK (E-R) (2026-11-23): Waffe immer
				_dot_hit = false
			else:
				_burn_flee(walker, entry, delta)
			continue
		entry["time"] -= delta
		if entry["time"] <= 0.0 or walker.is_dead:
			if is_instance_valid(entry["fx"]):
				Fx.extinguish(entry["fx"], 0.8)
			_burning.erase(walker)
			walker.remove_meta("burning")
			if walker.is_dead:
				_char(walker)
			continue
		_burn_scream(walker, entry, delta)
		# DER TÖDLICHE TROPFEN startet den Todeslauf, statt zu töten.
		var damage := Config.BURN_DAMAGE_PER_SECOND * delta
		if Config.BURN_DEATH_RUN > 0.0 and walker.health - damage <= 0.0 and walker.has_method("panic"):
			entry["run"] = Config.BURN_DEATH_RUN
			entry["repanic"] = 0.0
			walker.health = 0.001     # unrettbar, aber formal noch am Leben (siehe Kopf)
			walker.wake(Config.BURN_DEATH_RUN + 3.0)
			_burn_flee(walker, entry, delta)
			continue
		_dot_hit = true
		_damage_walker(walker, damage, Vector3.ZERO, false, valid_source, String(entry.get("weapon", "")))   # EIN REGELWERK (E-R) (2026-11-23): Waffe immer (Brand des Flamers 0,42 nur im Paar)
		_dot_hit = false
		if walker.is_dead:
			_char(walker)


## Alle BURN_RUN_REPANIC Sekunden eine neue Fluchtrichtung: Ein Mensch in Flammen rennt nicht geradeaus,
## er schlägt Haken. forced = true, weil auch Bewaffnete sich vom Feuer vertreiben lassen (pedestrian.panic).
func _burn_flee(walker, entry: Dictionary, delta: float) -> void:
	entry["repanic"] = float(entry.get("repanic", 0.0)) - delta
	if entry["repanic"] > 0.0:
		return
	entry["repanic"] = Config.BURN_RUN_REPANIC
	if net_bus != null:   # Multiplayer Stufe 3: im Todeslauf ruht die Brenndauer beim Host – das Feuer beim Mitspieler nachhalten
		net_bus.call("burn", walker, Config.BURN_RUN_REPANIC + 1.5)
	var away := Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0))
	if away.length_squared() < 0.01:
		away = Vector3.FORWARD
	walker.panic(walker.global_position - away.normalized() * 8.0, Config.BURN_RUN_REPANIC + 1.5, true)


## Schrei anstoßen, solange die Figur brennt (siehe Config.BURN_SCREAM_INTERVAL). Der erste kommt sofort.
func _burn_scream(walker, entry: Dictionary, delta: float) -> void:
	if _sfx == null:
		return
	var wait := float(entry.get("scream", 0.0)) - delta
	if wait > 0.0:
		entry["scream"] = wait
		return
	entry["scream"] = Config.BURN_SCREAM_INTERVAL * randf_range(0.85, 1.25)
	_sfx.play_scream_at(walker.global_position, bool(walker.get("female")))


## Durch Feuer oder Explosion gestorben: verkohlt.
func _char(walker) -> void:
	if destruction != null:
		destruction.char_body(walker)
	if net_bus != null and is_instance_valid(walker):
		# Multiplayer Stufe 3: FX CHAR als 128|1 = ZUVERLÄSSIG (verkohlt ist Zustand der Leiche, net_show_fx rechnet code & 127)
		net_bus.call("fx", 129, walker.global_position, 0.0, 0.0, walker)


func _on_car_destroyed(pos: Vector3) -> void:
	_explode(pos, 5.0, 80.0, null)


## Passanten im Umkreis geraten in Panik (nur wache – ruhende sind weit weg von Kamera und Agenten).
## Die FAHRER hören weiter (Config.CAR_PANIC_RADIUS_FACTOR): Schuss 24 m, Explosion 36 m. Wer panikt und wer
## stattdessen nur durchfährt (Agent am Steuer), entscheidet traffic.scare – hier ist nur der Auslöser.
func _alarm(pos: Vector3, radius: float) -> void:
	for person in _crowd.awake:
		if not person.is_dead and person.global_position.distance_to(pos) <= radius:
			person.panic(pos)
	if _traffic != null:
		_traffic.scare(pos, radius * Config.CAR_PANIC_RADIUS_FACTOR)


# ==============================================================================
#  ZIELE UND STRAHLEN
# ==============================================================================

## Mögliche Ziele: lebende, wache Passanten (und auf Wunsch die eigenen Agenten).
## INSASSEN FEHLEN (in_vehicle != null): Ihr Körper steht unsichtbar auf dem Boden unter dem Wagen – im
## Flugwagen 25 m tiefer. Getroffen wird der Wagen, und dessen Schaden reicht vehicle_control._pass_damage
## anteilig an sie weiter. Damit ist auch ein Bodenwagen echte Deckung. Das gilt für jede Liste, die hier
## durchläuft: Strahl (_trace), Explosion (_blast), Minen, Draht, Flamme, Gas, Disruptor, Maus-Zielwahl.
## include_riders nur für Buchhaltung, die ALLE erreichen muss (Stasis-Faktor zurücksetzen, _update_fields).
func _targets(include_agents := false, include_riders := false) -> Array:
	var result := []
	for person in _crowd.awake:
		if not person.is_dead and not person.displaced and (include_riders or person.in_vehicle == null):
			result.append(person)
	if include_agents:
		for agent in _all_agents():   # Multiplayer Stufe 0: Agenten aller Trupps (persistentes Sammel-Array)
			if not agent.is_dead and (include_riders or agent.in_vehicle == null):
				result.append(agent)
	return result


## Wo eine Figur für Sicht, Abstand und Zielen steht – für Insassen der Wagen (walker.presence_point).
## Nur ein Durchreicher: Das Konzept nennt die Abfrage Combat.presence_point, der Vertrag legt sie in den
## Walker. Wer ein Combat-Handle hat, darf beides benutzen; es kommt dasselbe heraus.
static func presence_point(walker) -> Vector3:
	if walker.has_method("presence_point"):
		var at: Vector3 = walker.presence_point()
		return at
	var pos: Vector3 = walker.global_position
	return pos


## Nächste Figur um pos (waagerecht gemessen – aus der Vogelperspektive zielt man mit der Maus auf einen
## Punkt am Boden). Die Höhe entscheidet nur mit, WER überhaupt in Frage kommt: Seit man in Gebäude
## hineingeht, steht sonst jemand zwei Etagen tiefer genau unter dem Mauszeiger und wird überzeugt,
## abgesaugt oder weggebeamt, obwohl er gar nicht zu sehen ist.
## Die eigene Seite (Agenten und Gefolgsleute) ist für einen Schützen dieser Seite kein Kandidat – dieselbe
## Regel wie in _trace: Keule, Geschützturm, Chromotap und Displacertron greifen nie nach den eigenen Leuten.
func _nearest_walker(pos: Vector3, max_distance: float, _agent, exclude := [], include_dead := false):
	var best = null
	var best_distance := max_distance
	var own_side := is_squad_side(_agent)
	var pool: Array = _crowd.awake if include_dead else _targets(_is_npc_shooter(_agent) and not own_side)
	for walker in pool:
		# in_vehicle: Auch die Liste samt Toten (_crowd.awake) enthält Insassen – die sitzen im Wagen (siehe _targets)
		if walker in exclude or walker == _agent or walker.displaced or walker.in_vehicle != null:
			continue
		if _spares_follower(_agent, walker, own_side):
			continue
		if absf(walker.global_position.y - pos.y) > PICK_HEIGHT:
			continue  # andere Etage
		var d: float = Vector2(walker.global_position.x - pos.x, walker.global_position.z - pos.z).length()
		if d < best_distance:
			best_distance = d
			best = walker
	return best


## Strahl von from in Richtung dir: erster Treffer an Wand/Boden, Passant oder Auto (bis max_range).
## Rückgabe: {"point", "distance", "walker", "car", "hit"}. Schüsse der Agenten treffen keine Agenten und
## keine Gefolgsleute, Schüsse der Gefolgsleute ebenso wenig; Schüsse anderer NPCs (Passanten, Polizeiautos)
## treffen jeden – nur nie den Schützen selbst.
## exclude: Körper, die der Strahl durchdringt (RIDs). Gebraucht für das eigene, aufgeschnittene Gebäude
## beim Zielen – siehe _resolve_aim.
## Strahl gegen den Wagen als gedrehten Kasten: Länge und Breite aus Car (VehicleBuilder.TYPES), Höhe aus TYPES,
## Unterkante am Knoten, ein paar Zentimeter Zugabe. Früher drei Kugeln mit Radius halbe Breite + 0,2 – bei den SW-
## Modellen in echter Größe reichten die 0,5–0,8 m vor und hinter Laster und Transporter und fast 1 m über niedrige
## Dächer, Schüsse daneben zählten als Treffer. Abstand längs dir oder INF.
func _car_box_hit(car, from: Vector3, dir: Vector3, max_distance: float) -> float:
	var base: Vector3 = car.node.global_position
	var forward: Vector3 = car.heading
	var side := forward.cross(Vector3.UP)
	var height := float(VehicleBuilder.TYPES.get(car.type_name, {}).get("height", 1.2))
	var reach: float = car.half_length + car.half_width + height
	var rel := from - base
	# Grobtest: Strahl verfehlt die umschließende Kugel
	var along_ray := -rel.dot(dir)
	if along_ray < -reach or along_ray > max_distance + reach or (rel + dir * along_ray).length() > reach:
		return INF
	var origin := Vector3(rel.dot(side), rel.y, rel.dot(forward))
	var ray := Vector3(dir.dot(side), dir.y, dir.dot(forward))
	var lo := Vector3(-car.half_width - 0.15, -0.1, -car.half_length - 0.1)
	var hi := Vector3(car.half_width + 0.15, height + 0.1, car.half_length + 0.1)
	var t_in := 0.0
	var t_out := max_distance
	for axis in 3:
		if absf(ray[axis]) < 1e-6:
			if origin[axis] < lo[axis] or origin[axis] > hi[axis]:
				return INF
			continue
		var t_a: float = (lo[axis] - origin[axis]) / ray[axis]
		var t_b: float = (hi[axis] - origin[axis]) / ray[axis]
		t_in = maxf(t_in, minf(t_a, t_b))
		t_out = minf(t_out, maxf(t_a, t_b))
		if t_in > t_out:
			return INF
	return t_in if t_in > 0.0 else INF


## extra_mask: weitere Physik-Ebenen für den Strahl. Nur der Zielstrahl (_aim_trace) nimmt Config.LAYER_LOOSE dazu –
## der Zeiger soll AUF einer Kiste landen wie früher auf ihrem festen Quader. Schüsse nicht: Die treffen losen Müll
## über props.trace, und ein Physiktreffer daneben klebte ein Einschussloch in die Luft, sobald er weggeschoben wird.
## skip_walkers: Figuren, durch die der Strahl hindurchgeht (bereits getroffen: Durchschlag, siehe _pierce_trace).
## SCHÜSSE (ignore_walkers = false) fragen zusätzlich die obere Wandhälfte der Häuser ab (Config.LAYER_WALL_UPPER) – nur nicht die des Hauses,
## in dem der Schütze selbst steht (own_wall_rids). Der Zielstrahl der Maus und lean_out (ignore_walkers = true) kennen sie nicht.
func _trace(from: Vector3, dir: Vector3, max_range: float, _shooter, ignore_walkers := false,
		exclude: Array[RID] = [], extra_mask := 0, skip_walkers: Array = []) -> Dictionary:
	# "shape" ist der Shape-Index des Physiktreffers, "struct" der getroffene Bauwerksabschnitt: Der
	# Straßen-Clutter und die Wahrzeichen hängen an EINEM Körper mit hunderten Kollisionsformen - ohne
	# den Index ist dort kein Einzelteil zu unterscheiden (destruction.structure_of: Körper + Index).
	var result := {"point": from + dir * max_range, "distance": max_range, "normal": -dir, "walker": null, "car": null,
		"prop": null, "drone": null, "charge": null, "shape": -1, "struct": null, "hit": false,
		"spider": null, "spider_part": ""}
	var query := PhysicsRayQueryParameters3D.create(from, from + dir * max_range,
		Config.LAYER_BUILDINGS | Config.LAYER_GROUND | extra_mask)
	var blockers := exclude
	if not ignore_walkers:
		query.collision_mask |= Config.LAYER_WALL_UPPER
		var own := own_wall_rids(_shooter)
		if not own.is_empty():
			blockers = exclude.duplicate()
			blockers.append_array(own)
	if not blockers.is_empty():
		query.exclude = blockers
	var wall := get_world_3d().direct_space_state.intersect_ray(query)
	if not ignore_walkers and not wall.is_empty() and not WalkerScript.script_walkers.is_empty():
		wall = _stair_through(query, wall, dir)   # Schuss in den bzw. aus dem Treppenschacht (siehe KIOSKTREPPE)
	if not wall.is_empty():
		result["point"] = wall["position"]
		result["normal"] = wall["normal"]
		result["collider"] = wall["collider"]
		result["shape"] = wall["shape"]
		result["distance"] = from.distance_to(wall["position"])
		result["hit"] = true
	if not ignore_walkers:
		# EIGENE LEUTE SIND DURCHLÄSSIG. Schießt die Seite des Spielers (Agent oder Gefolgsmann), fliegt die
		# Kugel durch Agenten UND Gefolgsleute hindurch. Vorher traf ein Agent seine eigenen Bekehrten, und ein
		# bewaffneter Gefolgsmann – für combat ein gewöhnlicher NPC-Schütze – schoss den Agenten in den Rücken,
		# vor dem er herlief. Ein Gefolge, das mitkämpfen soll, wäre damit eine Gefahr für den Trupp gewesen.
		# Explosionen treffen weiterhin jeden (_blast): Wer eine Granate zwischen die eigenen Leute wirft, muss
		# damit leben. Die Prüfung kostet für fremde Schützen nichts – eigene gibt es nur eine Handvoll.
		var own_side := is_squad_side(_shooter)
		# EIGENBESCHUSS (Config.FRIENDLY_FIRE, Nutzer 2026-10-04): Schüsse eines AGENTEN treffen jetzt auch seine Kameraden in
		# der Linie – der Schütze tritt vorher zur Seite, wenn er es merkt (_has_clear_line), wer trotzdem hineinläuft, wird getroffen.
		# Schüsse des GEFOLGES bleiben durchlässig (siehe oben).
		var friendly: bool = Config.FRIENDLY_FIRE and _is_agent_shooter(_shooter)
		for walker in _targets((_is_npc_shooter(_shooter) and not own_side) or friendly):
			if walker == _shooter or (not skip_walkers.is_empty() and walker in skip_walkers):
				continue
			if _spares_follower(_shooter, walker, own_side, true):
				continue
			var body: Vector3 = _body_point(walker, from, dir)
			var t := (body - from).dot(dir)
			if t <= 0.0 or t >= result["distance"]:
				continue
			if (from + dir * t).distance_to(body) < (DOWN_RADIUS if walker.is_down else BODY_RADIUS):
				result["distance"] = t
				result["point"] = from + dir * t
				result["walker"] = walker
				result["hit"] = true
	for car in _traffic.awake:
		if car.node == _shooter:
			continue  # Polizeiauto schießt nicht sich selbst an
		if _shooter != null and _shooter is Node3D and _shooter.get("in_vehicle") == car:
			continue  # der eigene Wagen: sonst trifft jeder Schuss aus dem Fenster die eigene Karosserie
		var t := _car_box_hit(car, from, dir, result["distance"])
		if t < INF:
			result["distance"] = t
			result["point"] = from + dir * t
			result["walker"] = null
			result["car"] = car
			result["hit"] = true
	# Fliegende Polizeidrohnen (eigener Trefferzylinder); eine Drohne schießt sich nicht selbst ab
	if not ignore_walkers and drones != null:
		var drone_hit: Dictionary = drones.trace(from, dir, result["distance"], _shooter)
		if not drone_hit.is_empty():
			result["distance"] = drone_hit["distance"]
			result["point"] = drone_hit["point"]
			result["walker"] = null
			result["car"] = null
			result["prop"] = null
			result["drone"] = drone_hit["drone"]
			result["hit"] = true
	# MILITÄRSPINNEN (spiders.gd): Rumpf-Ellipsoid und Beinkapseln, nur wenn näher als alles bisher Getroffene. Liefert die
	# echte Eintrittsstelle samt Normale – ein Schuss von oben trifft damit wirklich den Rücken. Eine Spinne trifft weder
	# sich selbst noch eine andere (spiders.trace gibt bei einem Spinnen-Schützen {} zurück). Ohne Spinne kein Aufruf: _trace
	# ist der heißeste Pfad der Datei.
	if not ignore_walkers and spiders != null and not spiders.spiders.is_empty():
		var spider_hit: Dictionary = spiders.trace(from, dir, result["distance"], _shooter)
		if not spider_hit.is_empty() and float(spider_hit["distance"]) < float(result["distance"]):
			result["distance"] = spider_hit["distance"]
			result["point"] = spider_hit["point"]
			result["normal"] = spider_hit.get("normal", -dir)
			result["walker"] = null
			result["car"] = null
			result["prop"] = null
			result["drone"] = null
			result["spider"] = spider_hit["spider"]
			result["spider_part"] = String(spider_hit.get("spider_part", "body"))
			result["hit"] = true
	# Straßenobjekte (Kisten, Laternen, Bäume, Automaten ...) – nicht beim Zielen mit der Maus
	if not ignore_walkers and destruction != null:
		var prop_hit: Dictionary = destruction.trace_props(from, dir, result["distance"])
		if not prop_hit.is_empty():
			result["distance"] = prop_hit["distance"]
			result["point"] = prop_hit["point"]
			result["walker"] = null
			result["car"] = null
			result["drone"] = null
			result["spider"] = null
			result["spider_part"] = ""
			result["prop"] = prop_hit["prop"]
			result["hit"] = true
	# Gelegte Ladungen (High Explosive, Ion Mine): Wer draufschießt, zündet sie. Trefferkugel statt Modell –
	# eine 20-cm-Scheibe am Boden träfe man mit der Maus kaum. Gerechnet wird bis zum EINTRITT in die Kugel:
	# Ein Schuss, der kurz vor der Ladung in den Boden geht, erreicht sie nicht (Eintritt hinter dem Boden).
	if not ignore_walkers and not _charges.is_empty():
		for c in _charges:
			if c["node"] == null:
				continue
			var mitte: Vector3 = c["pos"] + Vector3.UP * CHARGE_HIT_HEIGHT
			var t := (mitte - from).dot(dir)
			var nah := (from + dir * t).distance_to(mitte)
			if nah >= CHARGE_HIT_RADIUS:
				continue
			var eintritt := t - sqrt(CHARGE_HIT_RADIUS * CHARGE_HIT_RADIUS - nah * nah)
			if eintritt <= 0.0 or eintritt >= result["distance"]:
				continue
			result["distance"] = eintritt
			result["point"] = from + dir * eintritt
			result["walker"] = null
			result["car"] = null
			result["drone"] = null
			result["spider"] = null
			result["spider_part"] = ""
			result["prop"] = null
			result["charge"] = c
			result["hit"] = true
	# LIEGENDE BOMBEN (weapon_drops.bombs: High Explosive, Ion Mine – abgelegt, gefallen, im Lager einer Zentrale): Auch ungezündet
	# zündet sie jeder Treffer. Dieselbe Kugel wie oben, um die Mitte des liegenden Körpers; der Treffer läuft als "charge" weiter
	# ({"drop": Drop}) – alle Stellen, die eine Ladung als Ziel kennen (kein Einschlag, kein Loch, _apply_hit), gelten damit auch hier.
	if not ignore_walkers and weapon_drops != null and not weapon_drops.bombs.is_empty():
		for drop in weapon_drops.bombs:
			var mitte: Vector3 = drop.position + Vector3.UP * DROP_BOMB_HIT_HEIGHT
			var t := (mitte - from).dot(dir)
			var nah := (from + dir * t).distance_to(mitte)
			if nah >= CHARGE_HIT_RADIUS:
				continue
			var eintritt := t - sqrt(CHARGE_HIT_RADIUS * CHARGE_HIT_RADIUS - nah * nah)
			if eintritt <= 0.0 or eintritt >= result["distance"]:
				continue
			result["distance"] = eintritt
			result["point"] = from + dir * eintritt
			result["walker"] = null
			result["car"] = null
			result["drone"] = null
			result["spider"] = null
			result["spider_part"] = ""
			result["prop"] = null
			result["charge"] = {"drop": drop}
			result["hit"] = true
	# Reine Statik: WELCHER Bauwerksabschnitt wurde getroffen? Letzte Stufe, weil sie nur zählt, wenn
	# weder Figur noch Auto, Drohne oder Objekt näher lagen. Die Abfrage ist laut Vertrag ein
	# Dictionary-Zugriff (O(1)) und kostet keinen zweiten Raycast - _trace läuft je Schuss, 20-mal je
	# Sekunde beim Nachführen des Ziels, je Kämpfer in npc_combat._clear_shot und je Bild in
	# target_info._line_clear. Beim reinen Zielen (ignore_walkers) wird sie gar nicht erst gebraucht.
	if not ignore_walkers and _structs_ready and result["hit"] and result["walker"] == null \
			and result["car"] == null and result["prop"] == null and result["drone"] == null \
			and result["spider"] == null and result["charge"] == null and result.has("collider"):
		result["struct"] = destruction.structure_of(result["collider"], result["shape"])
		if result["struct"] == null:
			# KEINE Struktur – vielleicht ein Straßenobjekt: Die Zäune, Geländer und Mauerstücke der Original-Objekte
			# sind dünn (bis 0 cm), der runde Trefferzylinder von props.trace verfehlt sie. Dann entscheidet der
			# Körper, den der Physikstrahl getroffen hat (ein Wörterbuchzugriff, props.prop_of). Der Treffer läuft
			# damit über _apply_hit -> damage_prop und verbraucht kein Einschussloch (_hit_surface).
			result["prop"] = destruction.prop_of(result["collider"])
	# CERBERUS-TÜRME (sentries.gd): Trefferzylinder der Türme der GEGENSEITE – die eigene Seite schießt hindurch wie durch die eigenen
	# Leute. Ganz am Ende, weil der Turm alles davor Gefundene (Wand, Struktur, Objekt) ersetzt, wenn er näher steht.
	if not ignore_walkers and sentries != null and sentries.has_sentries():
		var sentry_hit: Dictionary = sentries.trace(from, dir, result["distance"], _shooter)
		if not sentry_hit.is_empty():
			result["distance"] = sentry_hit["distance"]
			result["point"] = sentry_hit["point"]
			result["normal"] = sentry_hit["normal"]
			result["walker"] = null
			result["car"] = null
			result["drone"] = null
			result["spider"] = null
			result["spider_part"] = ""
			result["prop"] = null
			result["charge"] = null
			result["struct"] = null
			result["sentry"] = sentry_hit["sentry"]
			result["hit"] = true
			result.erase("collider")
	return result


## KIOSKTREPPE (siehe Kopf): Liegt der Physiktreffer wall eines Schusses auf dem Boden (LAYER_GROUND) oder einem Kiosk-Gehäuse
## (meta "entrance", passages._build_kiosk_body) im Schacht einer laufenden Treppen-Bahn, geht der Strahl knapp dahinter weiter
## (STAIR_STEP; ein Strahl, der IN einem Körper beginnt, meldet ihn nicht). Höchstens STAIR_SKIPS Flächen. Rückgabe: der nächste
## echte Treffer wie intersect_ray, {} = frei bis zum Ende der Abfrage. Nur gerufen, solange jemand eine Bahn geht.
func _stair_through(query: PhysicsRayQueryParameters3D, wall: Dictionary, dir: Vector3) -> Dictionary:
	var space := get_world_3d().direct_space_state
	var to := query.to
	for _skip in STAIR_SKIPS:
		if wall.is_empty() or not _stair_gap(wall["position"], wall["collider"]):
			return wall
		var from: Vector3 = wall["position"] + dir * STAIR_STEP
		if (to - from).dot(dir) <= 0.0:
			return {}
		var next := PhysicsRayQueryParameters3D.create(from, to, query.collision_mask, query.exclude)
		wall = space.intersect_ray(next)
	return wall


## Ist dieser Treffer Boden oder Kiosk-Gehäuse im Schacht von jemandem, der gerade eine Kiosktreppe geht (walker.script_shaft_has)?
func _stair_gap(point: Vector3, collider: Variant) -> bool:
	var body := collider as CollisionObject3D
	if body == null:
		return false
	var housing := body.has_meta("entrance")
	if not housing and (body.collision_layer & Config.LAYER_GROUND) == 0:
		return false
	for w: Variant in WalkerScript.script_walkers:
		if is_instance_valid(w) and (w as Object).call("script_shaft_has", point, housing):
			return true
	return false


## Der Punkt der senkrechten Körperachse (Knie bis Kopf), der dem Strahl am nächsten liegt – der Schuss wird
## dagegen geprüft statt gegen einen einzelnen Punkt auf Brusthöhe. Bei steilen Schüssen macht das den
## Unterschied: Ein Schuss von der Straße auf jemanden hinter einer Brüstung streift den Kopf, nicht die
## Brust; ein Schuss vom Dach hinunter kommt schräg von oben am Kopf herein.
static func _body_point(walker, from: Vector3, dir: Vector3, top := BODY_HIGH) -> Vector3:
	var base: Vector3 = walker.global_position
	if walker.is_down:
		return base + Vector3.UP * DOWN_CENTER
	var s := (BODY_LOW + BODY_HIGH) * 0.5
	var denom := 1.0 - dir.y * dir.y
	if denom > 0.0001:  # 0 hieße: der Strahl läuft genau senkrecht, dann taugt die Mitte der Achse
		var w: Vector3 = from - base
		s = (w.y - dir.y * w.dot(dir)) / denom
	return base + Vector3.UP * clampf(s, BODY_LOW, maxf(top, BODY_LOW + 0.1))


## Die angevisierte Militärspinne, wenn aim von ihr kommt (spiders.aim_point) – sonst null.
func _spider_of_aim(aim: Vector3):
	if _pa.spider == null or spiders == null or not spiders.alive(_pa.spider):
		return null
	return _pa.spider if aim.is_equal_approx(spiders.aim_point(_pa.spider)) else null


## Ziel kam von der Spinne: Boden bzw. Dach direkt unter ihr per langem Strahl. _ground_at tastet nur 0,9 m darüber bis
## 4 m darunter – klettert sie gerade eine Fassade hinab, hängt der Rumpf höher, und ohne Treffer fiele der Punkt auf y 0
## (über einem Haus: mitten in dessen Erdgeschoss).
func _below_spider_aim(aim: Vector3) -> Vector3:
	if _spider_of_aim(aim) == null:
		return aim
	var query := PhysicsRayQueryParameters3D.create(aim, aim + Vector3.DOWN * 300.0,
		Config.LAYER_GROUND | Config.LAYER_BUILDINGS)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return (hit["position"] as Vector3) + Vector3.UP * 0.1 if not hit.is_empty() else aim


## Bodenpunkt unter pos. Etagenböden liegen auf LAYER_BUILDINGS (building_interiors), nicht auf LAYER_GROUND –
## mit der alten Maske landete die Lache eines Toten im 3. Stock unten auf der Straße. Der Strahl beginnt
## unter 3 m (FLOOR_HEIGHT), sonst träfe er die Decke der Etage darüber. fallback_y: Füße der Figur.
## GELÄNDE: Der Strahl beginnt über der HÖHEREN von pos und Boden (Terrain.ground_at). Ein Zielpunkt auf Schulterhöhe
## des Werfers (Granate an der Reichweitengrenze, Brand im Umkreis) liegt bergauf oft UNTER dem Hang – der Strahl
## begann im Hügel, traf nichts, und die Wirkung landete auf y 0. Ohne Treffer und ohne fallback_y gilt der Boden.
## KELLER (2026-10-19): Liegt pos deutlich UNTER dem Gelände (mehr als 1 m), wird zuerst ab pos + 0,9 abgetastet – Blut,
## Brand und Granate im Keller landen auf dessen Fußboden (Etagenplatte, LAYER_BUILDINGS), nicht oben auf dem Hang über
## dem Haus. Trifft das nichts (pos lag im Hügel, der alte Fall oben), läuft alles wie bisher. Ohne Gelände braucht es
## das nicht: Der Strahl beginnt ohnehin bei pos + 0,9, und die flache Ground-Box reicht nur bis y -1.
func _ground_at(pos: Vector3, fallback_y := NAN) -> Vector3:
	var from := pos + Vector3.UP * 0.9
	var fallback := 0.0 if is_nan(fallback_y) else fallback_y
	var space := get_world_3d().direct_space_state
	if Terrain.active:
		var ground := Terrain.ground_at(pos.x, pos.z)
		if pos.y < ground - 1.0:
			var below := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, pos + Vector3.DOWN * 4.0,
				Config.LAYER_GROUND | Config.LAYER_BUILDINGS))
			if not below.is_empty():
				return below["position"]
		from.y = maxf(pos.y, ground) + 0.9
		if is_nan(fallback_y):
			fallback = ground
	var query := PhysicsRayQueryParameters3D.create(from, pos + Vector3.DOWN * 4.0,
		Config.LAYER_GROUND | Config.LAYER_BUILDINGS)
	var hit := space.intersect_ray(query)
	return hit["position"] if not hit.is_empty() else Vector3(pos.x, fallback, pos.z)


## Schussrichtung mit der Streuung DIESES Schützen (Nutzer 2026-10-01: „stehen und schießen = sehr genau, gehen und schießen =
## okay, rennen und schießen = mittel“; verletzt oder erschöpft schlechter): Die Waffenstreuung ("spread", bei NPC schon mit
## NPC_SPREAD/FOLLOWER_SPREAD) geht durch walker.aim_spread – Bewegungsstufe nach echtem Tempo, Ausdauer, Verletzung. Nur Kugel
## und Laser rufen das auf: Bei Flamme und Gas ist "spread" die Kegelbreite, Raketen und Granaten streuen nicht. Wagen und
## Drohnen als Schützen sind keine Figuren (kein aim_spread): ihre Streuung bleibt, wie sie war.
static func _aimed_dir(shooter, stats: Dictionary, dir: Vector3) -> Vector3:
	var degrees: float = stats.get("spread", 0.0)
	if shooter != null and is_instance_valid(shooter) and shooter.has_method("aim_spread"):
		degrees = shooter.aim_spread(degrees)
	return _spread(dir, degrees)


static func _spread(dir: Vector3, degrees: float) -> Vector3:
	if degrees <= 0.0:
		return dir
	var r := deg_to_rad(degrees)
	# Senkrecht nach oben oder unten (Agent auf dem Dach direkt über einer Spinne, Spinne schießt senkrecht auf die Straße) ist
	# das Kreuzprodukt mit UP null: Godot meldete dann je Schuss „axis must be normalized“. Ersatzachse statt Fehler.
	var quer := dir.cross(Vector3.UP)
	if quer.length_squared() < 0.000001:
		quer = Vector3.RIGHT
	return dir.rotated(Vector3.UP, randf_range(-r, r)).rotated(quer.normalized(), randf_range(-r, r) * 0.5).normalized()


static func _distance_to_segment(p: Vector3, a: Vector3, b: Vector3) -> float:
	var ab := Vector2(b.x - a.x, b.z - a.z)
	var ap := Vector2(p.x - a.x, p.z - a.z)
	var t := clampf(ap.dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
	return (ap - ab * t).length()


func _play(sounds: Array, pos: Vector3, volume_db := 0.0) -> void:
	if sounds.is_empty() or _sfx == null:
		return
	_sfx.play_file_at(WeaponStats.sound_path(sounds.pick_random()), pos, 0.06, volume_db)


# ==============================================================================
#  MULTIPLAYER STUFE 3 (2026-11-18): GEFECHTE ÜBER NETZ
# ==============================================================================
## Host (net_bus != null): die Haken oben schreiben je Ereignis einen Satz in den EventHost (scripts/net/event_host.gd, BUS).
## Mitspieler (net_puppet): event_client ruft die net_*-Darstellungen unten – sie rufen DIESELBEN Bild-/Ton-Funktionen wie der Host
## (_show_*, _make_*_visual, _show_impact, Fx, Marks, gore), führen aber keine Schadenslogik aus und senden keine Logik-Signale.
## Eigene Kürzel der Felder (KAMPF erzeugt und liest sie selbst, der Bus trägt nur u8):
##   SHOT bullet: flags 1 Einschlag, 2 Loch, 4 Glas, 8 Wasser, 16 Querschläger, 64 Opfer; surface = Impacts-Code (-1 = keiner)
##   SHOT laser:  32 immer, 1 Einschlag (Blitz+Funken), 2 Rußfleck, 64 Opfer; surface = Ladung × 250
##   SHOT mace:   32 Hauptblitz, sonst Sprung k in Bits 2/4; 8 Wasserbogen, 8|16 Wasser (Spritzer an muzzle, Ring bis end);
##                surface = Ladung × 250
##   SHOT shove:  1 gestoßen (Druckring), 2 Funken, keins = verschluckt.   SHOT disrupt: Ring am Ende.
##   FX: 129 = CHAR zuverlässig (128|1), 2 SMOKE / 3 GAS (a = Radius, b = Lebensdauer), 4 HEAL, 5 BLOOD_BURST (a ×10, b ×100)

## Waffen-ID eines Schusses für den Bus: die Waffe des Schützen, sonst (Streifenwagen, Drohne: kein weapon_name) der Eintrag, dessen
## Werte es sind. Nur mit net_bus gerufen.
func _net_weapon(shooter, stats: Dictionary) -> String:
	var w := _weapon_of(shooter)
	if w != "" and WeaponStats.STATS.has(w):
		var own: Dictionary = WeaponStats.STATS[w]
		# Nur, wenn es wirklich ihre Werte sind (Kopie aus Ladung/Psycho: gleiche Art und Farbe) – Prüflauf 2026-11-18: ein Agent mit
		# Persuadertron in der Hand, dem die Uzi per Feld schoss, meldete sonst „persuadertron“
		if is_same(own, stats) or (own.get("kind") == stats.get("kind") and own.get("color") == stats.get("color")):
			return w
	for k in WeaponStats.STATS.keys():
		if is_same(WeaponStats.STATS[k], stats):
			return String(k)
	for k in WeaponStats.STATS.keys():   # Kopie (Ladung, Psycho): nach Art und Farbe
		var s: Dictionary = WeaponStats.STATS[k]
		if s.get("kind") == stats.get("kind") and s.get("color") == stats.get("color"):
			return String(k)
	return ""


## SHOT einer Kugel (aus _bullet, nach _bullet_impact). impact: Rückgabe von _bullet_impact (-1 = kein Einschlag).
func _net_bullet_shot(agent, stats: Dictionary, muzzle: Vector3, hit: Dictionary, impact: int) -> void:
	var flags := 0
	var surface := -1
	var normal: Vector3 = hit.get("normal", Vector3.UP)
	if impact >= 0:
		surface = impact & 255
		flags = 1 | (2 if (impact & 256) != 0 else 0) | (16 if (impact & 512) != 0 else 0)
		if surface == Impacts.GLASS:
			flags |= 4
		elif surface == Impacts.WATER:
			flags |= 8
		normal = _imp_normal
	var victim = hit["walker"]
	if victim != null:
		flags |= 64
	net_bus.call("shot", agent, _net_weapon(agent, stats), muzzle, hit["point"], flags, surface, normal, victim)


## BEAM an (Flamme, Lanze): Flanke sofort, danach höchstens 5 Hz je Waffe.
func _net_beam(gun: Gun, stats: Dictionary, to: Vector3) -> void:
	var now := Time.get_ticks_msec()
	if gun.net_ms > 0 and now - gun.net_ms < 200:
		return
	gun.net_ms = now
	net_bus.call("beam", gun.agent, _net_weapon(gun.agent, stats), true, to)


## CHARGE beim Laden, höchstens 5 Hz je Waffe (0 heißt beim Bus „abgebrochen“, darum mindestens 0,01).
func _net_charge(gun: Gun) -> void:
	var now := Time.get_ticks_msec()
	if now - gun.net_ms < 200:
		return
	gun.net_ms = now
	net_bus.call("charge", gun.agent, maxf(gun.charge, 0.01))


## PROJ_STEER: Lenkung (nur wenn die Richtung seit der letzten Meldung > 2° gedreht hat, höchstens 10 Hz) bzw. Abprall (force).
func _net_steer(p: Dictionary, pos: Vector3, force: bool) -> void:
	var now := Time.get_ticks_msec()
	var d: Vector3 = p["dir"]
	if not force:
		if now - int(p.get("nst_ms", 0)) < 100:
			return
		var last: Vector3 = p.get("nst_dir", d)
		if last.angle_to(d) < 0.0349:   # 2°
			return
	p["nst_ms"] = now
	p["nst_dir"] = d
	net_bus.call("proj_steer", int(p["nid"]), pos, d)


## NOT FROM A VEHICLE für einen FREMDEN Spieler (aus _cmd_fire_press): Der lokale Banner steht in _process, das unverändert bleibt
## (Vertrag E2) – dort läuft er wie bisher nur für den lokalen Spieler. Hier: sitzt ein Agent seiner Gruppe im Wagen und hält eine
## Waffe, die dort nicht geht, bekommt ER die Meldung.
func _net_vehicle_note(pa: PlayerAim) -> void:
	for agent in _group_of(pa):
		if is_instance_valid(agent) and agent.in_vehicle != null \
				and WeaponStats.of(String(agent.weapon_name)).get("kind", "") in NO_VEHICLE_KINDS:
			_net_note(pa.player, "NOT FROM A VEHICLE", Color(1.0, 0.45, 0.2))
			return


## Meldung an einen fremden Spieler (NOT FROM A VEHICLE): höchstens alle 1,5 s je Spieler.
func _net_note(player: int, text: String, color: Color) -> void:
	var now := Time.get_ticks_msec()
	if now - int(_net_notes.get(player, -100000)) < 1500:
		return
	_net_notes[player] = now
	if banner != null and banner.has_method("post_for"):
		banner.call("post_for", player, text, color)


## Blitz der Keule (aus _mace gezogen; Host und Mitspieler): k < 0 = Hauptblitz mit Lichtblitz am Ende, sonst Sprung Nr. k.
func _show_mace(from: Vector3, to: Vector3, color: Color, level: float, beam: float, k: int) -> void:
	if k < 0:
		Fx.lightning(self, from, to, color, 0.25 + 0.15 * level, 3 + int(3.0 * level), 0.07 * beam)
		Fx.flash(self, to, color, 6.0 + 6.0 * level, 6.0 + 3.0 * level, 0.3 + 0.2 * level)
	else:
		Fx.lightning(self, from, to, color, 0.25 + 0.15 * level, 2, 0.07 * beam * pow(0.85, float(k)))


## Bild einer Explosion (aus _explode gezogen; Host und Mitspieler, Reihenfolge wie vorher): Krater, Wellenring, Feuerball, Knall.
func _show_explosion(pos: Vector3, radius: float, quality: int, crater: bool, sound: bool) -> void:
	if crater:
		_crater_at(pos, radius)
	_splash(pos, 3.0)
	Fx.explosion(self, pos, radius, _materials, Color(1.0, 0.5, 0.12), quality)
	if sound:
		_play(["lampost_blown"], pos)


## Bild der Atombombe (aus _nuke gezogen): Krater (doppelter Radius), Knall, Pilz.
func _show_nuke(pos: Vector3, radius: float, sounds: Array) -> void:
	_crater_at(pos, radius * 2.0)
	_play(sounds, pos)
	Fx.nuke(self, pos, radius, _materials)


## Bild des Ionenimpulses (aus _ion_pulse gezogen): Ring und Knall.
func _show_ion(pos: Vector3, radius: float, color: Color) -> void:
	Fx.ion_pulse(self, pos, radius, color)
	_play(["lampost_blown"], pos)


## ID oder Knoten aus einem Ereignis -> gültiger Knoten oder null (event_client löst IDs auf; hier nur zur Sicherheit).
func _net_node(v):
	if typeof(v) == TYPE_OBJECT:
		return v if is_instance_valid(v) else null
	if typeof(v) == TYPE_INT and int(v) != 0:
		var o = NetIds.find(int(v))
		return o if o != null and is_instance_valid(o) else null
	return null


## MITSPIELER: Schuss darstellen (SHOT). d: shooter, weapon, muzzle, end, flags, surface, normal, victim.
func net_show_shot(d: Dictionary) -> void:
	var stats: Dictionary = WeaponStats.of(String(d.get("weapon", "")))
	var muzzle: Vector3 = d.get("muzzle", Vector3.ZERO)
	var end: Vector3 = d.get("end", muzzle)
	var flags := int(d.get("flags", 0))
	var surface := int(d.get("surface", -1))
	var normal: Vector3 = d.get("normal", Vector3.UP)
	var shooter = _net_node(d.get("shooter"))
	if shooter != null and not _net_charges.is_empty():
		_net_charge_end(shooter)   # der geladene Schuss ist raus: Kugel an der Mündung weg
	var color: Color = stats["color"]
	var level := clampf(float(surface), 0.0, 250.0) / 250.0 if surface >= 0 else 0.0   # Laser/Keule: Ladung
	# Multiplayer Stufe 3b (2026-11-18): Weg um die Puppen-Löcher geknickt / an Kuppeln gespiegelt (sonst gerade wie in 3a)
	var way := _net_shot_way(muzzle, end, -(shooter as Node3D).global_transform.basis.z if shooter is Node3D else Vector3.ZERO)
	var barrel: Vector3 = ((way["path"] as PackedVector3Array)[1] - muzzle) if way.has("path") else end - muzzle
	var kind := String(stats.get("kind", "bullet"))
	if (flags & 1) == 0 and kind != "mace" and kind != "disrupt" and holes != null and holes.has_holes() \
			and holes.has_method("net_in_shadow") and bool(holes.call("net_in_shadow", end)):
		holes.swallowed_at(end)   # Multiplayer Stufe 3b: ohne Einschlag am Schatten eines Lochs geendet = verschluckt
	match kind:
		"laser":
			var shot: Dictionary = scaled_shot(stats, level) if stats.has("charge") else stats
			_show_laser(muzzle, way, shot, (flags & 1) != 0)
			if (flags & 2) != 0:
				Marks.scorch_mark(self, end, normal, 0.35)
			_play(stats.get("sounds", []), muzzle)
		"mace":
			var shot: Dictionary = scaled_shot(stats, level) if stats.has("charge") else stats
			var beam := float(shot.get("beam", 1.0))
			if (flags & 8) != 0:
				if (flags & 16) != 0:
					if Water.current != null:
						Water.current.splash(muzzle, 1.6)
					var ring := Vector2(end.x - muzzle.x, end.z - muzzle.z).length()
					if ring > 0.5:
						Fx.ring(self, muzzle + Vector3.UP * 0.08, 0.5, ring, color, 0.7, 0.12)
				else:
					Fx.lightning(self, muzzle, end, color, 0.3, 2, 0.04)
			elif (flags & 32) != 0:
				_show_mace(muzzle, end, color, level, beam, -1)
				_play(stats.get("sounds", []), muzzle)
			else:
				_show_mace(muzzle, end, color, level, beam, (flags >> 1) & 3)
		"shove":
			_show_shove(muzzle, way, stats, barrel)
			if (flags & 3) != 0:
				_show_shove_end(end, color, (flags & 1) != 0)
			_play(stats.get("sounds", []), muzzle)
		"disrupt":
			_show_disrupt(muzzle, end, stats)
			_play(stats.get("sounds", []), muzzle)
		_:
			var dir := end - muzzle
			var length := dir.length()
			_show_bullet(muzzle, way, stats, barrel, shooter)   # ZIELFERNROHR (2026-11-25): Schütze für die eigene Fernrohr-Sicht
			_play(stats.get("sounds", []), muzzle)
			if length > 0.001:
				dir /= length
				if gore != null:
					gore.shoot(muzzle, dir, length, float(stats.get("damage", 10.0)))   # lokale Ragdolls/Leichen im Schussweg
			else:
				dir = Vector3.FORWARD
			if (flags & 1) != 0 and surface >= 0 and surface < 255:
				if (flags & 8) != 0:
					_splash(end, 0.9)
				if (flags & 4) != 0 and destruction != null and destruction.has_method("net_glass_hit"):
					destruction.call("net_glass_hit", end, normal, float(stats.get("damage", 10.0)))
				_show_impact(end, normal, dir, surface, (flags & 2) != 0, 1 if (flags & 16) != 0 else 0)


## MITSPIELER: Dauerstrahl an/aus (BEAM). Flamme bzw. Lanze sitzt am Lauf der Puppe und zeigt zum gemeldeten Ziel; ohne
## Auffrischung erlischt sie nach 0,4 s (net_step).
func net_show_beam(shooter, weapon, on, to) -> void:
	shooter = _net_node(shooter)
	if shooter == null:
		return
	var key: int = shooter.get_instance_id()
	var e: Dictionary = _net_beams.get(key, {})
	if not bool(on):
		if not e.is_empty():
			_net_beam_off(e)
		return
	var stats: Dictionary = WeaponStats.of(String(weapon))
	if e.is_empty():
		e = {"node": shooter, "flame": null, "gun": null, "loop": 0.0, "flash": 0.0, "on": false}
		_net_beams[key] = e
	e["stats"] = stats
	e["kind"] = String(stats.get("kind", "flame"))
	e["to"] = to
	e["ms"] = Time.get_ticks_msec()
	e["on"] = true


func _net_beam_off(e: Dictionary) -> void:
	e["on"] = false
	if e["flame"] != null and is_instance_valid(e["flame"]):
		var flame: GPUParticles3D = e["flame"]
		flame.emitting = false
	if e["gun"] != null and lances != null:
		lances.release(e["gun"])


## MITSPIELER: Ladung (CHARGE): Leuchtkugel und Ladeton am Lauf der Puppe (dieselbe _charge_feedback wie beim Host), zwischen den
## Meldungen weitergezählt; 0 = abgebrochen, ohne Auffrischung weg nach 0,4 s.
func net_show_charge(shooter, level) -> void:
	shooter = _net_node(shooter)
	if shooter == null:
		return
	if float(level) <= 0.0:
		_net_charge_end(shooter)
		return
	var key: int = shooter.get_instance_id()
	var e: Dictionary = _net_charges.get(key, {})
	if e.is_empty():
		var gun := Gun.new()
		gun.agent = shooter
		gun.charging = true
		e = {"node": shooter, "gun": gun}
		_net_charges[key] = e
	var charging: Gun = e["gun"]
	charging.charge = clampf(float(level), 0.0, 1.0)
	e["ms"] = Time.get_ticks_msec()


func _net_charge_end(shooter) -> void:
	var key: int = shooter.get_instance_id()
	if not _net_charges.has(key):
		return
	_charge_orb_free(_net_charges[key]["gun"])
	_net_charges.erase(key)


## MITSPIELER: Rakete (Art 0) bzw. Granate (Art 1) startet (PROJ). d: nid, kind, weapon, shooter, from, to, speed (Rakete m/s,
## Granate Flugzeit s). Das Bild baut dieselbe Funktion wie beim Host; bewegt wird es in net_step, bis PROJ_END kommt (spätestens
## Reichweite bzw. Flugzeit + 0,5 s).
func net_proj_start(d: Dictionary) -> void:
	var nid := int(d.get("nid", 0))
	if _net_projectiles.has(nid):
		_net_proj_free(nid)
	var stats: Dictionary = WeaponStats.of(String(d.get("weapon", "")))
	var from: Vector3 = d.get("from", Vector3.ZERO)
	var to: Vector3 = d.get("to", from)
	var speed := float(d.get("speed", 0.0))
	var color: Color = stats["color"]
	_play(stats.get("sounds", []), from)
	if int(d.get("kind", 0)) == 0:
		var dir := to - from
		dir = dir.normalized() if dir.length_squared() > 0.000001 else Vector3.FORWARD
		var visual := _make_rocket_visual(from, dir, color)
		var v := maxf(speed, 1.0)
		var reach := WeaponStats.range_with_height(stats, from, to) * Config.ROCKET_LOCK_REACH
		_net_projectiles[nid] = {"kind": 0, "node": visual[0], "trail": visual[1], "dir": dir, "speed": v, "pos": from,
			"stop": from.distance_to(to), "travelled": 0.0, "hold": 0.0, "life": reach / v + 0.5, "steered": false}
	else:
		var duration := maxf(speed, 0.1)
		_net_projectiles[nid] = {"kind": 1, "node": _make_grenade_visual(from, color), "from": from, "to": to, "time": 0.0,
			"duration": duration, "life": duration + 0.5}


## MITSPIELER: Lenkung/Abprall einer Rakete (PROJ_STEER): Richtung übernehmen, Lage weich nachziehen.
func net_proj_steer(nid, pos, dir) -> void:
	var p: Dictionary = _net_projectiles.get(int(nid), {})
	if p.is_empty() or int(p["kind"]) != 0:
		return
	var d: Vector3 = dir
	if d.length_squared() > 0.000001:
		p["dir"] = d.normalized()
	p["pos"] = (p["pos"] as Vector3).lerp(pos, 0.6)
	p["steered"] = true


## MITSPIELER: Ende eines Projektils (PROJ_END) – die Rakete steht am gemeldeten Ort, die Fahne bleibt stehen und verweht
## (Fx.rocket_trail_release wie beim Host), die Granate verschwindet. Die Explosion kommt als eigenes EXPLODE.
func net_proj_end(nid, pos, _flags) -> void:
	var p: Dictionary = _net_projectiles.get(int(nid), {})
	if p.is_empty():
		return
	if int(p["kind"]) == 0 and is_instance_valid(p["node"]):
		var node: Node3D = p["node"]
		node.global_position = pos
		if is_instance_valid(p["trail"]):
			var trail: Node3D = p["trail"]
			trail.global_transform = node.global_transform
	_net_proj_free(int(nid))


func _net_proj_free(nid: int) -> void:
	var p: Dictionary = _net_projectiles.get(nid, {})
	_net_projectiles.erase(nid)
	if p.is_empty():
		return
	if int(p["kind"]) == 0 and is_instance_valid(p["trail"]):
		Fx.rocket_trail_release(p["trail"])
	if is_instance_valid(p["node"]):
		(p["node"] as Node3D).queue_free()


## MITSPIELER: Explosion darstellen (EXPLODE). flags: 1 Krater, 2 Knall, 4 Atombombe, 8 Ionenimpuls. Kein _blast, kein
## destruction.explosion, kein _alarm – nur Bild, Ton und die LOKALEN Leichen/Ragdolls fliegen (gore.blast, Wucht ≈ Radius × 20).
func net_show_explosion(pos, radius, quality, flags) -> void:
	var p: Vector3 = pos
	var r := float(radius)
	var f := int(flags)
	if (f & 4) != 0:
		_show_nuke(p, r, WeaponStats.of("nuclear_grenade").get("blast_sounds", []))
		if _camera != null and is_instance_valid(_camera) \
				and Vector2(p.x - _camera.global_position.x, p.z - _camera.global_position.z).length() < maxf(r * 4.0, 60.0):
			nuke_view_requested.emit(p)   # nur, wenn die eigene Kamera nah ist
		if gore != null:
			gore.blast(p, r, r * 20.0, true)
	elif (f & 8) != 0:
		_show_ion(p, r, WeaponStats.of("ion_mine")["color"])
		if gore != null:
			gore.blast(p, r, float(WeaponStats.of("ion_mine").get("damage", 50.0)))
	else:
		_show_explosion(p, r, int(quality), (f & 1) != 0, (f & 2) != 0)
		if gore != null:
			gore.blast(p, r, r * 20.0, false)


## MITSPIELER: Treffer an einer Figur (HIT): Blut über die Blut-Warteschlange, Blutspur, Zucken der Puppe (walker.puppet_hit).
func net_show_hit(victim, point, dir, damage, kind) -> void:
	victim = _net_node(victim)
	if victim == null or victim.has_meta("charred"):
		return
	var k := String(kind)
	if k != "fire" and k != "dissolve":
		Marks.blood_hit(self, point, dir, victim.global_position.y + 0.02, maxf(float(damage), 5.0))   # vorgemerkt (_queue_blood)
		if gore != null:
			gore.start_trail(victim)
	if victim.has_method("puppet_hit"):
		victim.call("puppet_hit", dir, float(damage))


## MITSPIELER: Tod (DEATH) mit dem Trefferbild des Hosts: die Puppe stirbt wie beim Host (walker.puppet_die: Ragdoll/Gibs bzw.
## Zusammensacken), dazu der Blutschwall (nicht bei Verkohlten, Zerstäubten, Erstarrten) und die Blutlache (_on_walker_died).
## Verkohlt wird über FX CHAR; hier nur vorhergesagt, damit kein Blut kommt (gleiche Schwelle wie _blast).
func net_show_death(victim, hit, flags, _shooter) -> void:
	victim = _net_node(victim)
	if victim == null:
		return
	var info: Dictionary = hit if hit is Dictionary else {}
	if victim.has_method("puppet_die"):
		victim.call("puppet_die", info)
	var key: int = victim.get_instance_id()
	if _net_burns.has(key):
		_net_burn_end(key)
	var kind := String(info.get("kind", "bullet"))
	var strength := float(info.get("strength", 20.0))
	var charred: bool = kind == "nuke" or kind == "fire" or kind == "dissolve" \
		or (kind == "blast" and strength >= Config.CHAR_BLAST_DAMAGE)
	if (int(flags) & 4) != 0:
		return   # erstarrt/zerstäubt: kein Blut, keine Lache
	if not charred:
		var point = info.get("point")
		var dir = info.get("dir")
		_death_blood(victim, point if point is Vector3 else victim.global_position + Vector3.UP,
			dir if dir is Vector3 else Vector3.FORWARD, strength)
	_on_walker_died(victim)


## MITSPIELER: Figur brennt (BURN, Sekunden; 0 = aus). Nur das Bild (Fx.burning) und die Schreie – keine Panik, kein Schaden.
func net_show_burn(victim, seconds) -> void:
	victim = _net_node(victim)
	if victim == null:
		return
	var key: int = victim.get_instance_id()
	var e: Dictionary = _net_burns.get(key, {})
	if float(seconds) <= 0.0:
		if not e.is_empty():
			_net_burn_end(key)
		return
	if e.is_empty():
		_net_burns[key] = {"node": victim, "fx": Fx.burning(victim, _materials), "time": float(seconds), "scream": 0.0}
	else:
		e["time"] = maxf(float(e["time"]), float(seconds))


func _net_burn_end(key: int) -> void:
	var e: Dictionary = _net_burns.get(key, {})
	_net_burns.erase(key)
	if not e.is_empty() and is_instance_valid(e["fx"]):
		Fx.extinguish(e["fx"], 0.8)


## MITSPIELER: kleine Bild-Ereignisse (FX). code & 127: 1 CHAR, 2 SMOKE, 3 GAS, 4 HEAL, 5 BLOOD_BURST, 7 ION.
func net_show_fx(code, pos, a, b, obj) -> void:
	var p: Vector3 = pos
	match int(code) & 127:
		1:
			obj = _net_node(obj)
			if obj != null:
				var key: int = obj.get_instance_id()
				if _net_burns.has(key):
					_net_burn_end(key)
				if destruction != null:
					destruction.char_body(obj)
		2, 3:
			var psycho := (int(code) & 127) == 3
			# Ohne Dose (lose Körper = Stufe 3b): der Rauch quillt am gemeldeten Boden
			Fx.smoke_grenade(self, p, float(a), float(b), null,
				Fx.PSYCHO_SMOKE_COLOR if psycho else Fx.SMOKE_GRENADE_COLOR,
				Fx.PSYCHO_SMOKE_SHADE if psycho else Fx.SMOKE_GRENADE_SHADE)
			if _sfx != null:
				_sfx.play_file_at(Config.SFX_SMOKE_GRENADE, p, 0.03)
		4:
			obj = _net_node(obj)
			if obj != null:
				var med: Dictionary = WeaponStats.of("medikit")
				_show_heal(obj, med["color"])
				_play(med.get("sounds", []), obj.global_position)
		5:
			Marks.blood_burst(self, p, float(a) * 0.1, 2.0, float(b) * 0.01)   # vorgemerkt (_queue_blood)
		7:
			_show_ion(p, float(a), WeaponStats.of("ion_mine")["color"])


## MITSPIELER, je Bild aus event_client: Projektil-Bilder bewegen, Strahlen am Lauf der Puppe halten, Ladungen weiterzählen,
## Brände auslaufen lassen. Ohne Einträge kehrt jeder Teil sofort zurück.
func net_step(delta: float) -> void:
	if not _net_projectiles.is_empty():
		_net_step_projectiles(delta)
	if not _net_beams.is_empty():
		_net_step_beams(delta)
	if not _net_charges.is_empty():
		_net_step_charges(delta)
	if not _net_burns.is_empty():
		_net_step_burns(delta)
	if not _net_placed.is_empty():
		_net_step_placed(delta)   # Multiplayer Stufe 3b: gelegte Ladungen piepen und blinken
	if not _net_anon_charges.is_empty():
		_vs_step_anon_charges(delta)   # Versus 0.9 (E1) (2026-11-22): Ladeglut verborgener Schützen (CHARGE_ANON)


func _net_step_projectiles(frame_delta: float) -> void:
	# Multiplayer Stufe 3b (2026-11-18): ZEITBLASE – je Geschoss läuft delta mit dem Zeitfaktor an seinem Ort (wie _update_projectiles
	# beim Host); die Blasen des Mitspielers stehen über BUBBLE an derselben Stelle
	var warping: bool = bubbles != null and bubbles.has_bubbles()
	for nid in _net_projectiles.keys():
		var p: Dictionary = _net_projectiles[nid]
		var node = p["node"]
		var delta := frame_delta
		if warping and is_instance_valid(node):
			delta = frame_delta * float(bubbles.warp_at((node as Node3D).global_position))
		p["life"] = float(p["life"]) - delta
		if not is_instance_valid(node) or float(p["life"]) <= 0.0:
			_net_proj_free(int(nid))
			continue
		if int(p["kind"]) == 0:
			# Eigener Schuss läuft sofort, sein Ende aber erst auf der Darstellungs-Uhr: am Zielpunkt kurz warten (≤ 0,25 s),
			# statt durch die Wand zu fliegen
			if not bool(p["steered"]) and float(p["travelled"]) >= float(p["stop"]) and float(p["hold"]) < 0.25:
				p["hold"] = float(p["hold"]) + delta
				continue
			var dir: Vector3 = p["dir"]
			var step := float(p["speed"]) * delta
			p["travelled"] = float(p["travelled"]) + step
			p["pos"] = (p["pos"] as Vector3) + dir * step
			var pos: Vector3 = p["pos"]
			var body: Node3D = node
			body.global_position = pos
			body.look_at(pos + dir, Vector3.RIGHT if absf(dir.y) > 0.98 else Vector3.UP)
			if is_instance_valid(p["trail"]):
				var trail: Node3D = p["trail"]
				trail.global_transform = body.global_transform
		else:
			p["time"] = float(p["time"]) + delta
			var t: float = clampf(float(p["time"]) / float(p["duration"]), 0.0, 1.0)
			var from_pos: Vector3 = p["from"]
			var to_pos: Vector3 = p["to"]
			var arc := sin(t * PI) * (1.5 + from_pos.distance_to(to_pos) * 0.25)
			var ball: Node3D = node
			ball.global_position = from_pos.lerp(to_pos, t) + Vector3.UP * arc


func _net_step_beams(delta: float) -> void:
	var now := Time.get_ticks_msec()
	for key in _net_beams.keys():
		var e: Dictionary = _net_beams[key]
		var node = e["node"]
		if not is_instance_valid(node):
			if e["flame"] != null and is_instance_valid(e["flame"]):
				(e["flame"] as Node).queue_free()
			_net_beams.erase(key)
			continue
		if not bool(e["on"]):
			continue
		if now - int(e["ms"]) > 400 or node.get("is_dead") == true:   # Versus 0.9 (E1) (2026-11-22, Test-Trupp): BEAM_ANON-Stellvertreter (Node3D) hat kein is_dead – bool(null) brach ab
			_net_beam_off(e)
			continue
		var stats: Dictionary = e["stats"]
		var muzzle: Vector3 = node.muzzle_position(float(stats.get("muzzle", 0.3))) if node.has_method("muzzle_position") \
			else (node as Node3D).global_position + Vector3.UP * 1.2
		var to: Vector3 = e["to"]
		e["loop"] = float(e["loop"]) - delta
		if e["kind"] == "lance":
			if lances != null:
				if e["gun"] == null:
					var gun := Gun.new()
					gun.agent = node
					e["gun"] = gun
				var back := muzzle - to
				lances.update(e["gun"], muzzle, {"point": to, "hit": true,
					"normal": back.normalized() if back.length_squared() > 0.0001 else Vector3.UP}, stats)
			if float(e["loop"]) <= 0.0:
				e["loop"] = float(stats.get("interval", 1.0))
				_play(stats.get("sounds", []), muzzle)
			continue
		var dir := to - muzzle
		dir.y = clampf(dir.y, -0.3 * dir.length(), 0.3 * dir.length())
		if dir.length_squared() < 0.0001:
			continue
		dir = dir.normalized()
		var reach := WeaponStats.range_with_height(stats, muzzle, to)
		if e["flame"] == null or not is_instance_valid(e["flame"]):
			e["flame"] = Fx.flame_emitter(self, _materials, reach)
		var flame: GPUParticles3D = e["flame"]
		flame.global_transform = Transform3D(Basis.looking_at(dir, Vector3.UP), muzzle)
		flame.emitting = true
		if float(e["loop"]) <= 0.0:
			e["loop"] = 0.9
			_play(stats.get("sounds", []), muzzle)
		e["flash"] = float(e["flash"]) - delta
		if float(e["flash"]) <= 0.0:
			e["flash"] = float(stats.get("interval", 0.15))
			Fx.flash(self, muzzle + dir * reach * 0.5, stats["color"], 4.0, 7.0, 0.2)


func _net_step_charges(delta: float) -> void:
	var now := Time.get_ticks_msec()
	for key in _net_charges.keys():
		var e: Dictionary = _net_charges[key]
		var node = e["node"]
		var gun: Gun = e["gun"]
		if not is_instance_valid(node) or now - int(e["ms"]) > 400:
			_charge_orb_free(gun)
			_net_charges.erase(key)
			continue
		var weapon: Variant = node.get("weapon_name")
		var stats: Dictionary = WeaponStats.of(String(weapon) if weapon is String else "")
		var cfg: Dictionary = stats.get("charge", {})
		gun.charge = minf(gun.charge + delta / maxf(float(cfg.get("time", 1.0)), 0.1), 1.0)
		var muzzle: Vector3 = node.muzzle_position(float(stats.get("muzzle", 0.3))) if node.has_method("muzzle_position") \
			else (node as Node3D).global_position + Vector3.UP * 1.2
		_charge_feedback(gun, stats, muzzle)


func _net_step_burns(delta: float) -> void:
	for key in _net_burns.keys():
		var e: Dictionary = _net_burns[key]
		var node = e["node"]
		if not is_instance_valid(node):
			_net_burns.erase(key)
			continue
		e["time"] = float(e["time"]) - delta
		if float(e["time"]) <= 0.0 or bool(node.get("is_dead")):
			_net_burn_end(int(key))
			continue
		e["scream"] = float(e["scream"]) - delta
		if float(e["scream"]) <= 0.0 and _sfx != null:
			e["scream"] = Config.BURN_SCREAM_INTERVAL * randf_range(0.85, 1.25)
			_sfx.play_scream_at((node as Node3D).global_position, bool(node.get("female")))



# ==============================================================================
#  MULTIPLAYER STUFE 3b (2026-11-18): SONDERSYSTEME ÜBER NETZ – LADUNGEN, GELEGTE DRÄHTE, SCHUSSWEG
# ==============================================================================
## Host (net_bus != null): CHARGE_PLACE in _place_charge, CHARGE_GONE in _detonate_charge (nur gelegte HE/Ion; Remote meldet
## remote_bombs._forget, eingesammelte HE/Ion remote_bombs._finish_job), WIRE_LAY in _lay_wire. Das Ende eines gelegten Drahts
## (WIRE_END) meldet sein Knoten beim Freigeben (tree_exiting, nur mit net_bus verbunden) – so bleibt _update_wires Zeichen für
## Zeichen, wie es war (Vertrag E2), und beide Enden (Lebenszeit, Auslösen) sind erfasst.
## Mitspieler: Ladungen und Drähte nur als Bild (_net_placed, _net_lays); Piepen und Blinken laufen in net_step weiter (Kopie des
## Takt-Teils von _update_charges), gezündet wird nie – die Explosion kommt als EXPLODE. Schüsse (net_show_shot) knicken an den
## Puppen-Löchern (holes.net_bend) bzw. spiegeln an Kuppeln (domes.net_reflect); ohne Einschlag am Schatten = verschluckt.

const NET_CHARGE_OVERDUE := 5.0   # Mitspieler: so lange über den Zünder hinaus ohne CHARGE_GONE -> das Bild geht still


## Host: CHARGE_GONE einer gelegten Ladung – nur HE/Ion mit Modell (Atomgranate im Zünder, scharfe Fundbombe und Remote nicht:
## für sie gab es kein CHARGE_PLACE).
func _net_charge_gone(c: Dictionary, why: int) -> void:
	if c.has("remote") or c.has("body") or c["node"] == null:
		return
	net_bus.call("charge_gone", NetIds.of(c), why, c["pos"])


## Host: WIRE_LAY eines gelegten Drahts (Trigger Wire, Razor Wire in NPC-Hand). Spiel-ID nur hier, also nur im Mehrspieler.
func _net_wire_lay(w: Dictionary, agent, stats: Dictionary, a: Vector3, b: Vector3) -> void:
	var id := NetIds.assign_dict(w)
	net_bus.call("wire_lay", id, _net_weapon(agent, stats), a, b)
	var node = w.get("node")
	if node != null and is_instance_valid(node):
		(node as Node).tree_exiting.connect(_net_wire_gone.bind(id, (a + b) * 0.5), CONNECT_ONE_SHOT)


## Host: Der Knoten eines gelegten Drahts geht (Lebenszeit um, ausgelöst, Szenenwechsel) – WIRE_END.
func _net_wire_gone(id: int, at: Vector3) -> void:
	if net_bus != null and is_instance_valid(net_bus):
		net_bus.call("wire_end", id, at)


## Host, Startpaket (FORMAT ruft es einmal bei GO): CHARGE_PLACE aller gelegten Ladungen, WIRE_LAY aller gelegten Drähte.
func net_snapshot_start() -> void:
	if net_bus == null:
		return
	for c: Dictionary in _charges:
		if c.has("remote") or c.has("body") or c["node"] == null or NetIds.of(c) == 0:
			continue
		var placer = c["agent"] if is_instance_valid(c["agent"]) else null
		net_bus.call("charge_place", NetIds.of(c), 1 if bool(c.get("ion", false)) else 0, placer, c["pos"], float(c["fuse"]),
			maxf(float(c["time"]), 0.0))
	for w: Dictionary in _wires:
		var agent = w["agent"] if is_instance_valid(w["agent"]) else null
		if NetIds.of(w) == 0:
			_net_wire_lay(w, agent, w["stats"], w["a"], w["b"])
		else:
			net_bus.call("wire_lay", NetIds.of(w), _net_weapon(agent, w["stats"]), w["a"], w["b"])


## MITSPIELER: gelegte Ladung (CHARGE_PLACE) – Modell und Zünderlampe wie _place_charge, ohne Logik. d: id, kind (0 HE, 1 Ion,
## 2 Remote = BOMB_PLACE, hier nichts), placer, pos, fuse, left.
func net_charge_place(d: Dictionary) -> void:
	var id := int(d.get("id", 0))
	var kind := int(d.get("kind", 0))
	if id == 0 or kind > 1:
		return
	net_charge_gone(id, 3)   # dieselbe ID noch einmal (Startpaket nach einem Ereignis): ersetzen
	var ion := kind == 1
	var weapon := "ion_mine" if ion else "high_explosive"
	var stats: Dictionary = WeaponStats.of(weapon)
	var pos: Vector3 = d.get("pos", Vector3.ZERO)
	if _sfx != null and not bool(d.get("quiet", false)):
		_sfx.play_file_at(Config.SFX_WEAPON_DROP, pos, 0.08)
	var node := WeaponModel.build(weapon, _materials)
	node.scale = Vector3.ONE * (1.8 if ion else 1.5)
	add_child(node)
	node.global_position = pos + Vector3.UP * 0.05
	var lamp := _fuse_lamp(node, stats, ion, pos, false)
	var fuse := float(d.get("fuse", stats.get("fuse", 10.0)))
	var placer = _net_node(d.get("placer"))   # Versus 0.9 (E1) (2026-11-22): Besitzer und Art für vs_fuse_points (Zünderringe)
	_net_placed.append({"net_id": id, "pos": pos, "time": float(d.get("left", fuse)), "fuse": fuse, "node": node,
		"led": lamp[0], "light": lamp[2], "beep": 0.5, "blink": 0.0, "ion": ion, "player": Squads.player_of(placer) if placer != null else 0})


## MITSPIELER: Ladung weg (CHARGE_GONE: gezündet, eingesammelt, verloren). true = die ID war hier bekannt (sonst fragt event_client
## remote_bombs). Die Explosion kommt als eigenes EXPLODE.
func net_charge_gone(id, _why = 0) -> bool:
	var key := int(id)
	for e: Dictionary in _net_placed:
		if int(e["net_id"]) == key:
			_net_placed_free(e)
			return true
	return false


func _net_placed_free(e: Dictionary) -> void:
	_net_placed.erase(e)
	var node = e["node"]
	if node != null and is_instance_valid(node):
		(node as Node).queue_free()


## MITSPIELER, je Bild aus net_step: der Takt-Teil von _update_charges (Warnton immer schneller, LED und Licht blinken) – ohne Zünden.
func _net_step_placed(delta: float) -> void:
	for e: Dictionary in _net_placed.duplicate():
		var node = e["node"]
		e["time"] = float(e["time"]) - delta
		if node == null or not is_instance_valid(node) or float(e["time"]) < -NET_CHARGE_OVERDUE:
			_net_placed_free(e)
			continue
		e["beep"] = float(e["beep"]) - delta
		if float(e["beep"]) <= 0.0:
			e["beep"] = clampf(float(e["time"]) * BEEP_FACTOR, BEEP_MIN, BEEP_MAX)
			e["blink"] = 1.0
			var now := Time.get_ticks_msec()
			if _sfx != null and now - _beep_ms >= BEEP_GAP_MS and (not _sfx.has_method("audible") or _sfx.audible(e["pos"])):
				_beep_ms = now
				_sfx.play_file_at(WeaponStats.sound_path("explosive_warning"), e["pos"], 0.0, BEEP_VOLUME_DB)
		if float(e["blink"]) > 0.0:
			e["blink"] = maxf(0.0, float(e["blink"]) - delta / BLINK_TIME)
			var glow: float = e["blink"]
			e["led"].emission_energy_multiplier = LED_IDLE + (LED_PEAK - LED_IDLE) * glow
			e["light"].light_energy = BLINK_ENERGY * glow
			e["light"].visible = glow > 0.0


## MITSPIELER: gelegter Draht (WIRE_LAY) – Pfähle und Linie wie _lay_wire, ohne _cut_props_along. d: id, weapon, a, b.
func net_wire_lay(d: Dictionary) -> void:
	var id := int(d.get("id", 0))
	if id == 0:
		return
	net_wire_end(id)
	var stats: Dictionary = WeaponStats.of(String(d.get("weapon", "trigger_wire")))
	var a: Vector3 = d.get("a", Vector3.ZERO)
	var b: Vector3 = d.get("b", a)
	var node := Node3D.new()
	add_child(node)
	var color: Color = stats.get("color", Color(1.0, 0.35, 0.2))
	for end: Vector3 in [a, b]:
		var post := MeshInstance3D.new()
		post.mesh = MeshFactory.box(Vector3(0.08, 0.5, 0.08))
		post.material_override = _materials.metal
		node.add_child(post)
		post.global_position = end + Vector3.UP * 0.25
	var line := Fx.tracer(self, a + Vector3.UP * 0.35, b + Vector3.UP * 0.35, color, 0.04, 90.0, 1.5)
	line.reparent(node)
	_net_lays[id] = node


## MITSPIELER: gelegter Draht weg (WIRE_END). true = die ID war ein gelegter Draht (sonst gehört sie razor).
func net_wire_end(id) -> bool:
	var key := int(id)
	if not _net_lays.has(key):
		return false
	var node = _net_lays[key]
	_net_lays.erase(key)
	if node != null and is_instance_valid(node):
		(node as Node).queue_free()
	return true


## MITSPIELER: Weg eines gemeldeten Schusses als Treffer-Dictionary für _show_* – {"point": end}, dazu "path" (Mündung, Knicke, Ende),
## wenn eine Kuppel ihn gespiegelt hat (domes.net_reflect, aus den DOME_RIPPLE-Punkten) bzw. ein Puppen-Loch ihn knickt (holes.net_bend;
## hint = Blickrichtung des Schützen, sie entscheidet zwischen den zwei möglichen Knicken).
func _net_shot_way(muzzle: Vector3, end: Vector3, hint := Vector3.ZERO) -> Dictionary:
	var way := {"point": end}
	var path := PackedVector3Array()
	if domes != null and domes.has_domes() and domes.has_method("net_reflect"):
		path = domes.call("net_reflect", muzzle, end)
	if path.size() < 3 and holes != null and holes.has_holes() and holes.has_method("net_bend"):
		path = holes.call("net_bend", muzzle, end, hint)
	if path.size() >= 3:
		way["path"] = path
	return way


# ==============================================================================
#  REGEL-HILFEN (EIN REGELWERK (E-R) (2026-11-23), aus Versus 0.9 (E1)), ZÜNDERRINGE, ANONYME STRAHLEN
# ==============================================================================
## EIN REGELWERK (E-R) (2026-11-23): _kind_denied, _medikit_stats und _stab_vs_agent laufen in JEDEM Spiel, das Regeln rechnet
## (combat_rules != null, auch im Einzelspieler) – ohne Sperre des Modus bzw. ohne zweite Seite ist das Ergebnis der alte Weg.
## vs_fuse_points fragen die Zünderringe (combat_marks, beide Rollen); _vs_preview, net_show_beam_at, net_show_charge_at und
## _vs_step_anon_charges sind Nebel-/Puppen-Technik des Mehrspielers (unverändert).

var _net_anon_beams := {}     # Mitspieler: Ersatzschlüssel (event_host, nie die NetId) -> Stellvertreter-Knoten an der Mündung (BEAM_ANON)
var _net_anon_charges := {}   # Mitspieler: Ersatzschlüssel -> {"gun", "at", "ms"} (CHARGE_ANON)


## A4 / EIN REGELWERK (E-R) (2026-11-23) M5: Trägt in der Gruppe NIEMAND ein im Modus zugelassenes Gerät dieser Art (kind), ist der
## Auftrag abgewiesen – das Banner (Modes.denied_text) kommt beim Besitzer (combat_rules.denied, gedrosselt). Ein zugelassenes
## Gerät gleicher Art daneben lässt den Auftrag zu. Ohne CombatRules (Mitspieler) und ohne Sperrliste des Modus (Kampagne,
## Free Roam: deny_devices leer) nie. Umbenannt aus _vs_kind_locked.
func _kind_denied(group: Array, kind: String) -> bool:
	if combat_rules == null:
		return false
	var free := false
	var held = null
	for agent in group:
		if agent == null or not is_instance_valid(agent) or not agent.is_alive() or String(agent.weapon_name) == "":
			continue
		if String(WeaponStats.of(agent.weapon_name).get("kind", "")) != kind:
			continue
		if bool(combat_rules.is_denied_id(String(agent.weapon_name))):
			if held == null:
				held = agent
		else:
			free = true
	if held == null or free:
		return false
	combat_rules.denied(held, String(held.weapon_name))
	return true


## G5 Medikit UNDER FIRE (EIN REGELWERK (E-R) (2026-11-23), umbenannt aus _vs_medikit_stats): Heilung und Pause aus
## combat_rules.medikit_values (Kopie, die Tabelle bleibt). Leer – kein Treffer einer fremden Seite in den letzten 4 s, oder ohne
## CombatRules – heißt: die Tabelle (weapon_stats: 60 LP, 1,5 s).
func _medikit_stats(agent, stats: Dictionary) -> Dictionary:
	if combat_rules == null:
		return stats
	var mv: Dictionary = combat_rules.medikit_values(agent)
	if mv.is_empty():
		return stats
	var out := stats.duplicate()
	out["damage"] = float(mv["heal"])
	out["interval"] = float(mv["pause"])
	return out


## MD-9 gegen einen Agenten einer feindlichen Seite (dissolve_now, Paar): GameRules.stab (hinten 30, Seite 15 -> vorn 8) als
## gewöhnlicher Treffer über _stab_wound mit ctx 4 (CTX_STAB) – nie Zerfall zu Staub, auch nicht beim letzten Stich (normaler Tod).
## Einstich wie dissolve_now (Seite zum Agenten, Höhe der Klingenspitze). EIN REGELWERK (E-R) (2026-11-23): umbenannt aus _vs_stab.
func _stab_vs_agent(agent, target, front: float) -> bool:
	var stats := WeaponStats.of(agent.weapon_name)
	var feet: Vector3 = target.global_position
	var height: float = float(target.body_height)
	var to_target: Vector3 = feet - agent.global_position
	to_target.y = 0.0
	var push: Vector3 = to_target.normalized() if to_target.length_squared() > 0.0001 else -agent.global_transform.basis.z
	var tip: Vector3 = agent.muzzle_position(float(stats.get("muzzle", 0.3)))
	var wound: Vector3 = feet - push * 0.13 + Vector3.UP * clampf(tip.y - feet.y, height * 0.5, height * 0.72)
	var damage := GameRules.stab(front, float(stats.get("back_cos", -0.34)), float(stats.get("front_cos", 0.5)))
	return _stab_wound(agent, target, stats, damage, wound, push, String(agent.weapon_name), 4)


## N4 (pierce_preview im Mehrspieler): wie _pierce_trace; liegt eine verborgene Figur (Meta net_fog) auf der Linie, geht der Strahl
## durch sie hindurch, als stünde sie nicht da. Ohne net_fog-Figur genau _pierce_trace (Koop: dasselbe Ergebnis).
func _vs_preview(from: Vector3, dir: Vector3, reach: float, shooter, pierce: int) -> Array[Dictionary]:
	var hits := _pierce_trace(from, dir, reach, shooter, pierce)
	var fog := false
	for h: Dictionary in hits:
		if h["walker"] != null and (h["walker"] as Object).has_meta(&"net_fog"):
			fog = true
			break
	if not fog:
		return hits
	var out: Array[Dictionary] = []
	var skip: Array = []
	for _guard in 16:
		var hit := _trace(from, dir, reach, shooter, false, [], 0, skip)
		var w = hit["walker"]
		if w != null and (w as Object).has_meta(&"net_fog"):
			skip.append(w)
			continue
		out.append(hit)
		if w == null or out.size() >= pierce:
			break
		skip.append(w)
	return out


## ZÜNDERRINGE (ANZEIGE, combat_marks 5 Hz, BEIDE Rollen; EIN REGELWERK (E-R) (2026-11-23): in jedem Spiel): scharfe HE/Ion und Remote als
## {"pos", "player", "kind", "id"} – eigene, fremde und NPC-Ladungen (Besitzer 0). Host/Einzelspieler: gelegte Ladungen aus _charges
## ohne die, die für den Host-Spieler im Nebel liegen (combat_rules.is_object_fogged), dazu remote_bombs.vs_points. Mitspieler:
## die Bilder _net_placed und die Puppen-Bomben – die kommen ohnehin erst bei Sicht an (N4).
func vs_fuse_points(out: Array) -> void:
	if net_puppet:
		for e: Dictionary in _net_placed:
			out.append({"pos": e["pos"], "player": int(e.get("player", 0)), "kind": "ion" if bool(e.get("ion", false)) else "he",
				"id": int(e["net_id"])})
	else:
		for c: Dictionary in _charges:
			if c.get("node") == null or c.has("remote") or c.has("body") or bool(c.get("nuke", false)):
				continue
			var id := NetIds.of(c)
			if combat_rules != null and id != 0 and combat_rules.is_object_fogged(id):
				continue
			var placer = c.get("agent")
			out.append({"pos": c["pos"], "player": Squads.player_of(placer) if is_instance_valid(placer) else 0,
				"kind": "ion" if bool(c.get("ion", false)) else "he", "id": id})
	if remote_bombs != null and remote_bombs.has_method("vs_points"):
		remote_bombs.vs_points(out)


## MITSPIELER (BEAM_ANON, event_client): Dauerstrahl (Flamme/Lanze) eines VERBORGENEN Schützen – ohne Körper, an der gemeldeten Lage.
## key = Ersatzschlüssel aus event_host (8.1). Ein Stellvertreter-Knoten je Schlüssel trägt die Mündung; Bild, Ton und Erlöschen
## laufen über net_show_beam/_net_step_beams wie beim sichtbaren Schützen.
func net_show_beam_at(key: int, weapon: String, on: bool, from: Vector3, to: Vector3) -> void:
	var proxy = _net_anon_beams.get(key)
	if proxy == null or not is_instance_valid(proxy):
		if not on:
			return
		var node := Node3D.new()
		node.name = "AnonBeam%d" % key
		add_child(node)
		_net_anon_beams[key] = node
		proxy = node
	(proxy as Node3D).global_position = from - Vector3.UP * 1.2   # _net_step_beams: Mündung = Lage + 1,2 m (ohne muzzle_position)
	net_show_beam(proxy, weapon, on, to)


## MITSPIELER (CHARGE_ANON, event_client): Ladeglut eines verborgenen Schützen – Bild und Ladeton wie _charge_feedback, ohne Körper.
## Die Waffe kommt nicht mit (Ersatzschlüssel, Ladung, Lage): gezeigt wird die Glut des Pulse Lasers. level 0 = abgebrochen.
func net_show_charge_at(key: int, level: float, at: Vector3) -> void:
	var e: Dictionary = _net_anon_charges.get(key, {})
	if level <= 0.0:
		if not e.is_empty():
			_charge_orb_free(e["gun"])
			_net_anon_charges.erase(key)
		return
	if e.is_empty():
		var gun := Gun.new()
		gun.charging = true
		e = {"gun": gun}
		_net_anon_charges[key] = e
	var g: Gun = e["gun"]
	g.charge = clampf(level, 0.0, 1.0)
	e["at"] = at
	e["ms"] = Time.get_ticks_msec()
	_charge_feedback(g, WeaponStats.of("pulse_laser"), at)


## MITSPIELER, je Bild aus net_step: anonyme Ladeglut weiterzählen, ohne Auffrischung nach 0,4 s weg (wie _net_step_charges).
func _vs_step_anon_charges(delta: float) -> void:
	var now := Time.get_ticks_msec()
	var stats := WeaponStats.of("pulse_laser")
	var cfg: Dictionary = stats.get("charge", {})
	for key in _net_anon_charges.keys():
		var e: Dictionary = _net_anon_charges[key]
		var g: Gun = e["gun"]
		if now - int(e["ms"]) > 400:
			_charge_orb_free(g)
			_net_anon_charges.erase(key)
			continue
		g.charge = minf(g.charge + delta / maxf(float(cfg.get("time", 1.0)), 0.1), 1.0)
		_charge_feedback(g, stats, e["at"])
