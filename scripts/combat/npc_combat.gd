extends Node
## npc_combat.gd – Bewaffnete Passanten und Polizeiautos gegen die Agenten. Wer angreift, hängt von der
## Aufmerksamkeit des Agenten (notoriety.gd) und von der Fraktion ab:
##   Polizei:          VERDÄCHTIG + gezogene Waffe in der Nähe -> Warnung „Waffe weg!“. Wer sie ignoriert, fällt
##                     weiter auf. Ab GESUCHT wird geschossen. Polizeiautos halten an und schießen aus dem Fenster –
##                     und zwar nicht nur auf Agenten: Ein Streifenwagen nimmt sich JEDEN NPC vor, der gerade das
##                     Gesetz bricht (_breaks_law: wer in den letzten Sekunden GESCHOSSEN hat – eine gezogene Waffe
##                     allein reicht seit 2026-10-06 nicht mehr). Der Agent hat dabei immer Vorrang. Ein Verbrechen an
##                     einem Wehrlosen oder an Polizei/Miliz in Hörweite alarmiert die Wagen ringsum.
##   Unguided (Gang):  schon bei VERDÄCHTIG aggressiv – und immer, wenn ein Agent mit gezogener Waffe nah kommt.
##   Fremde Agenten:   konkurrierendes Syndikat, greifen ab VERDÄCHTIG an.
##   Miliz, Church:    ab GESUCHT gewarnt – sie greifen an, sobald ein gesuchter Agent nah kommt.
##   HÖCHSTE FAHNDUNG: alle Bewaffneten schießen auf Sicht.
## Wer von einem Agenten (oder dessen Gefolgsleuten) verletzt wird, wehrt sich immer, Kameraden der gleichen
## (oder verbündeten) Fraktion in der Nähe helfen mit. Getarnte Agenten werden erst bei HÖCHSTER FAHNDUNG erkannt.
## HILFE FÜR GETARNTE (Nutzer 2026-10-06): Nimmt ein Verfolger einen getarnten Agenten ins Ziel, kommen ihm Bewaffnete
## der Klon-Fraktion in PROVOKE_ALLY_RANGE zu Hilfe (_rally_for_disguise) – außer, der Verfolger gehört selbst zu ihr
## (dann hat der Agent einen der Ihren beschossen). Wachen einer Mission derselben Fraktion lassen sich täuschen (fooled_by).
## Überzeugte Bewaffnete kämpfen auf der Seite der Agenten.
##
## GEFOLGSLEUTE NACH EIGENEM ERMESSEN (seit 2026-09-25): Ein Bekehrter kämpft, wenn er eine Waffe trägt, mit der er
## umgehen kann (Followers.FIGHT_KINDS – ein Gefolgsmann mit Medikit, Persuadertron oder Mine ist kein Kämpfer).
## Gegner ist, wer (a) gerade einen Agenten oder Gefolgsmann angreift, (b) nach seiner Haltung einen Agenten
## angreifen WÜRDE (_attitude), (c) ein fremder Agent, sobald der Trupp VERDÄCHTIG ist, (d) Polizei, solange sie auf
## einen Agenten schießen darf (police_hostile_agents), (e) wer diesen Gefolgsmann oder einen im Gefolge neben ihm
## getroffen hat (Vergeltung). Nie Zivilisten, die nicht selbst angreifen, und nie andere Gefolgsleute. Die Liste
## (a)-(d) entsteht mit dem Wach-Roster einmal je Viertelsekunde für ALLE (_squad_enemies); je Gefolgsmann gehen
## dann nur die drei Nächsten an den teuren Sichtstrahl.
## LEINE: Gegner zählen nur bis LEASH_RANGE um den eigenen Agenten (persuaded_by); wer mehr als LEASH_BREAK von ihm
## weg ist oder dessen Ziel die Leine verlässt, bricht ab und kehrt ins Gefolge zurück (followers.gd).
## Gefolgsleute gehören keiner Fraktion mehr an (_faction_of): Ein bekehrter Punk schießt auf Punks, und die wehren
## sich. Flächenwaffen (Rakete, Graviton, Flammen) halten das Feuer, solange ein Agent oder Gefolgsmann im
## Wirkungsbereich steht – die Explosion trifft die eigenen Leute sonst mit.
##
## Die Fraktionen bekämpfen sich auch untereinander (Config.FACTION_ENEMIES): Unguided gegen Miliz, Syndikat
## und Church, Miliz gegen Syndikat und Unguided. Ziel wird nur, wer bewaffnet ist UND zu einer Fraktion
## gehört – Zivilisten, Ärzte und Hostessen nie. Die Polizei hat keine eigene Fehde: Sie schreitet nur gegen
## NPC ein, die SCHIESSEN (Nutzer 2026-10-06: has_fired, Config.POLICE_SHOOTER_MEMORY_MS) – eine gezogene Waffe
## allein reicht nicht mehr. Ausgenommen: Verbündete (Config.ALLIED_FACTIONS), die Wachen auf ihrem Posten vor den
## Fraktionszentralen (Meta-Flag "garrison" aus faction_squads.gd; nur solange der Trupp WIRKLICH Wache steht),
## Figuren einer Mission, und wer gerade auf einen Agenten schießt, den die Polizei selbst sucht
## (police_hostile_agents). Für Agenten gelten weiter die Fahndungsstufen.
## POLIZEI + MILIZ ALS BUND (_allied, nur im Gefecht): kein Beschuss untereinander, kein Schuss durcheinander hindurch
## (auch nicht durch Streifenwagen und Spinnen), keine Vergeltung untereinander, gegenseitige Hilfe bei Beschuss.
## Ein Agent als Ziel hat IMMER Vorrang vor einem NPC-Ziel, sonst schießt sich die Polizei mit Punks,
## statt den Spieler zu stellen. Trifft ein NPC einen anderen, wehrt sich das bewaffnete Opfer, Kameraden
## seiner (oder der verbündeten) Fraktion in der Nähe helfen mit, und war das Opfer wehrlos (unbewaffnet oder
## Polizist), jagt die Polizei den Schützen. Ein Gefecht zwischen NPC erhöht NIE die Aufmerksamkeit auf die Agenten –
## notoriety.gd rechnet nur an, was auf einen Agenten zurückgeht, und engaged/target_seen feuern nur
## für echte Agenten.
##
## SPIELERFRAKTION (Nutzerwunsch 2026-10-05, PlayerFaction.current): Spielt der Spieler die Kirche oder die Unguided, hat er
## Verbündete und Feinde in der Stadt. VERBÜNDETE (Leute seiner Stadtfraktion, PlayerFaction.ally) greifen den Trupp nicht an,
## gleich wie gesucht er ist – nur gereizt, als Feind einer Mission oder bei HÖCHSTER FAHNDUNG; sie schießen nicht durch
## Agenten hindurch und halten Flächenwaffen zurück wie das Gefolge (_spares_squad). FEINDE (PlayerFaction.enemies) gehen auf
## den Trupp los, sobald er nah ist, auch ganz ohne Fahndung – getarnte Agenten erkennen sie erst bei HÖCHSTER FAHNDUNG. Für
## das Gefolge sind Feinde immer Gegner. Als EuroCorp (VORGABE, das bisherige Spiel) wird jede dieser Regeln mit einem
## einzigen Vergleich übersprungen: keine neuen Zufallszahlen, dieselbe Reihenfolge der Prüfungen.
##
## Geschossen wird mit den echten Waffen aus combat.gd (gleiche Effekte, Sounds und Treffer), aber mit
## weniger Schaden, Streuung und in Feuerstößen.
##
## HÖHE GILT IN BEIDE RICHTUNGEN: Wer höher steht, schießt weiter – dieselbe Formel wie für die Agenten
## (WeaponStats.range_with_height). Ein NPC auf der Straße bekommt gegen einen Agenten am Fenster oder auf
## dem Dach also NICHTS dazu, er muss näher heran; steht ein Posten selbst oben, schießt er weiter hinunter.
## Gerechnet wird mit dem ECHTEN Abstand samt Höhe: Waagerecht steht ein Ziel 24 m über der Straße fast
## auf demselben Fleck, und ohne diese Unterscheidung liefe die Wache unter das Hochhaus und feuerte
## senkrecht in die Fassade. Darum hält sie umgekehrt waagerecht Abstand (MAX_UP_ANGLE), und sie zielt auf
## Kopfhöhe statt auf die Brust, weil ein Schuss von unten sonst in der Brüstung einschlägt.
##
## INSASSEN (Auto, Flugwagen): Für Sicht, Abstand und Zielen zählt der WAGEN (walker.presence_point, _presence),
## nicht der unsichtbare Körper auf dem Boden darunter. Getroffen wird das Blech (combat._targets kennt keine
## Insassen), gelaufen wird zur Stelle unter dem Wagen. Ein Flugwagen in 25 m Höhe liegt damit außerhalb fast
## jeder Reichweite von der Straße – so gewollt (keine Luftverfolgung in v1).
##
## STELLUNGSWECHSEL (Nutzer 2026-10-06: „die sollen ihre positionen verändern. das muss wie ein echter kampf aussehen“):
## Sieht ein Kämpfer sein Ziel und erreicht es, führt ihn npc_tactics.gd (_tactics.tick in _engage) – geparkt statt alle
## 0,6 s move_to(eigene Stelle), Seitensprünge in der Feuerpause, Gehfeuer, Ausweichen, Seitschritt bei verstellter
## Schussbahn, hohe Deckung mit Versteck und Ausguck, Leapfrog im Trupp, Flankieren, verletzt zurück, Granaten ausweichen,
## Punks brechen aus. Hier stehen nur die Haken; Zielwahl, Schussregeln, Bund, Tarnung und Gefolge-Regeln sind unberührt.
## NpcTactics.NPC_TACTICS = false: der alte Weg.
##
## SICHTKEGEL (Nutzer 2026-10-11: „führe sichtkegel ein“, vision.gd): Einen Agenten ENTDECKT ein Kämpfer nur, wenn er im
## Kegel vor ihm steht (Vision.in_cone, vor dem Sichtstrahl) – Warnung der Polizei, Punks bei gezogener Waffe, Missionswachen,
## Angriff ab GESUCHT. Wer schon kämpft (in_combat), den Agenten im Ziel oder im Groll hat oder vom Trupp gereizt wurde
## (_aware_of_squad, auch der ALARM einer Mission), schaut sich rundum um. Von hinten angeschlichen wird also nicht bemerkt;
## von hinten getroffen dreht man sich erst um (REACT_TIME in _provoke; solange zielt er auf keinen, der hinter ihm steht –
## auch nicht auf den Agenten, der geschossen hat). Ein ungesehener MD-9-Mord (Meta "unseen_kill", combat.dissolve_now)
## reizt nur, wer ihn doch sieht: Streifenwagen mit freier Sicht, Kameraden und Polizei bis PROVOKE_ALLY_RANGE mit Täter
## oder Opfer im Kegel (_on_attacked, _saw_quiet_kill). Fehden zwischen NPC, Maschinen und die Groll-Schleife bleiben rundum.
##
## BESATZUNG ENTSCHEIDET SELBST (Nutzer 2026-10-21: „sie können aber auch in den autos bleiben und von da schießen. das müssen sie
## selbst entscheiden“). Mit dem Paket police_crews.gd (Knoten „PoliceCrews“, nur über traffic.police_crews() und call) sitzen in
## Streifenwagen und Polizei-Bulli ("van") echte Beamte. Je Wagen im Gefecht fragt _crew_decide die Besatzung (crews.decide mit einem
## Lagebild ctx, siehe _crew_context): "stay" = drinbleiben und aus Fenstern/Tür schießen (shooters_inside Schützen, je einer an einem
## Fensterplatz der Zielseite, der Bulli auch aus der Hecktür – derselbe Schussweg combat._bullet, dieselben Bund-Regeln), "dismount"
## = alle steigen auf der dem Ziel ABGEWANDTEN Seite aus (crews.deploy, Modus "fight"; kein Fahrer mehr), "bail" = alle raus. Der
## Wagen hält, solange seine Leute draußen kämpfen, und ruft sie zurück (recall), wenn es ruhig ist. Schießen nur, solange jemand
## drin sitzt; Treffer auf die Schützen am Fenster sind Treffer aufs Blech (Wagenschaden), und wer im zerstörten Wagen sitzt, stirbt
## (traffic.car_destroying -> crews.kill_inside). OHNE PoliceCrews bleibt alles wie vorher: ein Gewehr je Streifenwagen, der Bulli
## fährt nur mit.
## FENSTERWAFFEN JE INSASSE (Nutzer 2026-10-21: „sind 4 polizisten im flugauto, gucken auch 4 waffen aus jedem fenster. sie können
## nur schießen wenn die sicht frei ist“, „van … nur zwei haben vorne fenster zum schießen“, „nur noch uzi“, „arme mit waffen aus
## dem auto gestreckt“, „auto brauchen keinen fahrer“): Mit Besatzung hält jeder Beamte drin seine Uzi aus SEINEM Fenster
## (vehicle_guns.gd, CarGun.rack – Arm des Insassen über car_occupants, sonst ein Ersatzlauf). Streife bis 4 Läufe, Bulli nur die zwei
## Kabinenfenster. Feuern darf nur ein Lauf mit freier Sicht von SEINER Mündung (Welt und eigener Rumpf); der Takt bleibt einer je
## Wagen (Schaden je Sekunde wie vorher), die Mündung wandert reihum. Hat keiner Sicht, schweigt der Wagen; nach BLIND_TIME hält er
## nicht mehr an (rollt weiter) und das Lagebild meldet "los" = false (die Besatzung steigt eher aus). Ziele entdeckt die Streife
## mit den Augen ihrer Insassen am Fenster (vision.gd, Kegel je Kopf, _crew_sees); im Gefecht und gegen Angreifer rundum.

signal warning_given(person, agent)   # Polizei warnt einen Agenten („Waffe weg!“)
signal engaged(attacker, agent)       # jemand eröffnet das Feuer auf einen Agenten
signal target_seen(agent, position: Vector3)  # Polizei sieht einen Agenten, den sie bekämpft (Fahndung)

const Config = preload("res://scripts/config.gd")
const Levels = preload("res://scripts/world/levels.gd")   # Keller (28/29) sind keine Fensterplätze: is_upper
const Terrain = preload("res://scripts/world/terrain.gd")
const CombatScript = preload("res://scripts/combat/combat.gd")
const WeaponStats = preload("res://scripts/combat/weapon_stats.gd")
const WeaponModel = preload("res://scripts/characters/weapon_model.gd")
const Followers = preload("res://scripts/characters/followers.gd")
const Bystanders = preload("res://scripts/characters/bystanders.gd")
const PlayerFaction = preload("res://scripts/data/player_faction.gd")
const NpcTactics = preload("res://scripts/combat/npc_tactics.gd")
const Vision = preload("res://scripts/characters/vision.gd")
const VehicleGuns = preload("res://scripts/combat/vehicle_guns.gd")   # Fensterwaffen je Insasse (Arm, Sicht je Mündung)
## Multiplayer Stufe 0 (2026-11-17): Register aller Trupps. Die Agenten-Schleifen laufen über Squads.all_agents() (mit einem Trupp
## dieselben Agenten in derselben Reihenfolge wie _squad.agents), die Haltung zu einem Agenten fragt die Fraktion SEINES Trupps
## (Squads.faction_of), und Kameraden/Gefolge-Schonung sind Paarfragen nach dem Team (Squads.same_side) – nur bei mehreren Trupps,
## mit einem bleibt jede Rechnung wörtlich die alte. _is_squad_member bleibt „irgendeine Spielerseite“.
const Squads = preload("res://scripts/net/squads.gd")

enum Attitude { NONE, WARN, ATTACK }

const THINK_INTERVAL := 0.25
const SIGHT_RANGE := 28.0           # so weit sehen und verfolgen Kämpfer ein Ziel (echter Abstand, Höhe zählt mit)
## So steil kann ein Kämpfer höchstens hinaufzielen. Darüber kommt er an den, der oben steht, nicht heran
## und tritt zurück: Bei einem Ziel 12 m über ihm (4. Etage) braucht er 6,9 m waagerechten Abstand, bei
## einem Dach 24 m über der Straße 13,9 m. Genau so soll es aussehen – die Wache stellt sich auf die andere
## Straßenseite und zielt hinauf, statt an der Hauswand zu kleben und in die eigene Decke zu schießen.
## (Gemessen: Zwischen zwei Fassaden liegen 13 m, Config.SIDEWALK_SETBACK zweimal plus 6 m Fahrbahn.)
const MAX_UP_ANGLE := Config.MAX_UP_ANGLE
const HIGH_TARGET := 1.5            # ab so viel Höhenunterschied gilt ein Ziel als „oben“ (halbe Etage)
const HIGH_AIM := 1.5               # und wird auf Kopfhöhe beschossen, sonst schluckt die Brüstung den Schuss
## Sichtstrahl auf einen Insassen: so weit über presence_point (Wagenmitte + 0,5 m), also etwa aufs Dach –
## bei einem Bodenwagen dieselben 1,1 m über der Straße wie bei einer stehenden Figur.
const RIDER_SIGHT_LIFT := 0.6
## Steht er im Winkel und die Brüstung ist trotzdem im Weg, tritt er Schritt für Schritt weiter zurück,
## bis er über sie hinwegsieht. So bleibt die Regel richtig, egal wie hoch die Brüstung am Ende gebaut wird.
const PUSH_BACK_STEP := 2.5
const PUSH_BACK_MAX := 10.0
const ALERT_RANGE := 15.0           # gewarnte Fraktionen greifen an, wenn ein Agent so nah kommt
const GANG_RANGE := 9.0             # Unguided: gezogene Waffe so nah = Provokation
const WARN_RANGE := 11.0            # Polizei warnt Agenten mit gezogener Waffe in dieser Nähe
const WARN_TIME := 3.0
const WARN_COOLDOWN := 6.0
const EVENT_WARNING_IGNORED := 9.0  # Aufmerksamkeit je ignorierter Warnung
const PROVOKE_TIME := 45.0          # so lange wehrt sich ein Angegriffener gegen den Angreifer
## Getroffen heisst nicht gesehen: Wer den Angreifer im Moment des Treffers NICHT sieht, dreht sich erst
## einmal in die Schussrichtung und sucht ihn. Ohne das wirbelt jeder Getroffene im selben Bild herum und
## feuert zurueck, auch wenn der Schuss von hinten aus 25 m kam.
const REACT_TIME := 0.9             # Reaktionszeit auf einen Schuss aus dem Ruecken
const PROVOKE_ALLY_RANGE := 18.0
const LOSE_TIME := 6.0              # so lange ohne Sicht, dann wird aufgegeben
const DRAW_TIME := Vector2(0.5, 0.9)
const BURST_TIME := Vector2(0.5, 1.2)
const BURST_PAUSE := Vector2(0.6, 1.4)
const COMBAT_SPEED := 1.5
const NPC_DAMAGE_FACTOR := 0.3      # NPCs treffen schwächer als Agenten
const NPC_SPREAD := 3.0             # zusätzliche Streuung (Grad); die Bewegungsstufe (stehen/gehen/rennen) multipliziert die GESAMTE
									# Streuung samt diesem Wert (walker.aim_spread, Nutzer 2026-10-01) – laufende Schützen treffen schlechter
const AIM_ERROR := 0.035            # Zielfehler je Meter Abstand
const EXPLOSIVE_RANGE := 10.0       # Unguided werfen Sprengladungen so weit
const EXPLOSIVE_INTERVAL := 7.0
const CAR_RANGE := 24.0
const CAR_ALERT_RANGE := 26.0       # so weit hört ein Streifenwagen ein Verbrechen und rückt darauf aus
const CAR_WEAPON := "uzi"
const CAR_EMITTER_HEIGHT := 1.0
## Augpunkt der Zielsuche über dem Wagenknoten (Unterkante) je Typ (scale_plan §2.8): Streife 1,0 × K = 1,30 (Modell #08 × 1,30,
## Dach 1,18), Bulli auf Kopfhöhe in der Kabine (Sitz 0,92 + 0,75). Andere Typen: CAR_EMITTER_HEIGHT.
const EMITTER_HEIGHT := {"police": CAR_EMITTER_HEIGHT * VehicleGuns.K_POLICE, "van": 1.7}
## Ziel da, Läufe draußen, aber kein Lauf mit freier Sicht so lange: nicht mehr anhalten, Lagebild "los" = false (fw_plan §4)
const BLIND_TIME := 2.0
## BESATZUNG (siehe Kopf, police_crews.gd)
const CAR_FULL_HEALTH := 120.0        # = traffic.CAR_HEALTH (nicht vorgeladen: keine Bindung Kampf <-> Verkehr)
const CREW_DECIDE_INTERVAL := 1.0     # so oft wird die Besatzung gefragt (decide selbst hält Hysterese, ≤ 1 Wechsel je ~15 s)
const CREW_DISMOUNT_COOLDOWN := 20.0  # höchstens so oft steigt eine Besatzung im Gefecht aus (Bauplan Abschnitt 3)
const CREW_LOST_TIME := 6.0           # ein verlorenes Ziel (ins Haus, um die Ecke) zählt so lange noch für die Entscheidung
const CREW_RECALL_AFTER := 12.0       # danach so lange ohne Ziel: Der Wagen ruft seine Leute zurück (crews.recall)
const CREW_HOLD_MAX := 75.0           # so lange wartet ein Wagen höchstens auf seine Leute, dann fährt er (Waisen räumt P1 ab)
const CREW_THREAT_MS := 3000          # Explosionen und Granaten so lange als Bedrohung merken ...
const CREW_THREAT_MARGIN := 6.0       # ... wenn der Wagen im Wirkungsradius plus so viel lag
const CREW_THREAT_KEEP := 12          # höchstens so viele Einträge
const CREW_CLOSE_RANGE := 25.0        # Rückfall ohne decide: Ziel zu Fuß so nah -> aussteigen (ab 2 Mann)
const CREW_BAIL_HEALTH := 0.4         # Rückfall ohne decide: Wagen unter 40 % (oder brennt, Explosion nah) -> alle raus
## Fensterplätze je Seite (Anteil der halben Länge, + = hinten) und Höhe der Mündung über der Wagenmitte (Knoten). Mehr Schützen als
## Plätze auf der Zielseite schießen nicht (sie säßen auf der falschen Seite). Bulli: dazu die Hecktür, wenn das Ziel hinten liegt.
const WINDOW_SLOTS := {"police": [-0.25, 0.3], "van": [-0.55, 0.0, 0.45]}
const WINDOW_HEIGHT := {"police": 0.95 * VehicleGuns.K_POLICE, "van": 1.5}   # Streife × K (Modell #08 × 1,30)
const REAR_DOOR_COS := 0.75           # Bulli: Ziel so genau hinter dem Heck (cos des Winkels) -> auch aus der Hecktür
const ROSTER_INTERVAL := 0.25       # so oft wird die Liste der bewaffneten NPC gebaut – einmal für alle Kämpfer
const NPC_TARGET_STICKY := 0.5      # der angefangene NPC-Gegner zählt halb so weit weg (kein Zielspringen)
const RETALIATE_REPEAT_MS := 400    # so oft zählt ein Treffer desselben Opfers als neuer Angriff
## GEFOLGSLEUTE (siehe Kopf): Leine um den eigenen Agenten, und wie viele Kandidaten den Sichtstrahl bekommen
const LEASH_RANGE := 20.0           # Gegner zählen nur so nah am eigenen Agenten ...
const LEASH_BREAK := 24.0           # ... weiter weg (Gefolgsmann oder sein Ziel): abbrechen und zurück
## WACHEN DES EIGENEN HQ (player_hq_site.gd, Nutzer 2026-10-25): Figuren der Spielerseite wie Gefolgsleute (persuaded_by), aber an
## IHREM Posten statt an einem Agenten angeleint (Meta HQ_POST, Weltpunkt), mit eigener Leinen- und Sichtweite (HQ_LEASH, HQ_SIGHT –
## Scharfschützen auf dem Dach reichen weit) und immer angriffsbereit (HQ_GUARD: wie ein Gefolge mit gezogener Waffe). Ohne diese
## Metas ist alles wie vorher.
const HQ_GUARD := "hq_guard"
const HQ_POST := "hq_post"
const HQ_LEASH := "hq_leash"
const HQ_SIGHT := "hq_sight"
const FOLLOWER_LOSE_TIME := 3.0     # ein Gefolgsmann sucht einen verlorenen Gegner kürzer als ein NPC (LOSE_TIME)
## Bekehrte sind keine Schützen (Wunsch des Spielers: „Bekehrte sollen schlechter treffen“). Beides kommt auf die
## NPC-Werte obendrauf: Zielfehler je Meter mal FOLLOWER_AIM_FACTOR (auf 15 m ±1,2 m statt ±0,5 m – etwa jeder
## dritte Feuerstoß sitzt) und FOLLOWER_SPREAD Grad mehr Streuung je Schuss.
const FOLLOWER_AIM_FACTOR := 2.3
const FOLLOWER_SPREAD := 4.0
const ENEMY_CANDIDATES := 3         # so viele nächste Gegner bekommen je Überlegung einen Sichtstrahl
const SPLASH_MARGIN := 1.0          # Sicherheitsabstand zum Wirkungsradius von Rakete und Graviton
const FLAME_MARGIN := 0.8           # Flammenkegel: so viel breiter als die Streuung gilt als gefährlich
## Waffenarten, mit denen ein Passant eine MASCHINE (Drohne, Spinne, Streifenwagen) überhaupt treffen kann – Strahl, Kugel,
## Flamme, Rakete, Schwarzes Loch, Keule (combat._trace/_blast/_flame kennen Drohnen und Spinnen). Wer nur Ladung, Mine,
## Draht, Granate, Medikit ... trägt, bekommt keinen Groll gegen sie und flieht wie bisher.
const MACHINE_KINDS := ["bullet", "laser", "lance", "flame", "rocket", "graviton", "mace"]
const MACHINE_LABELS := {"drone": "Air Patrol", "spider": "Spider", "car": "Patrol Car"}

## Kurznamen der Fraktionen für den Info-Kasten (describe)
const FACTION_LABELS := {
	"police": "Police", "unguided": "Unguided", "militia": "Militia",
	"church": "Church", "syndicate": "Syndicate",
}

## Ein bewaffneter Passant
class Fighter:
	var person
	var gun                  # CombatScript.Gun
	var stats: Dictionary
	var target = null        # Agent oder Passant (Gefolgsmann)
	var warn_agent = null
	var warn_timer := 0.0
	var warn_cooldown := 0.0
	var draw_timer := 0.0
	var burst := 0.0
	var pause := 0.0
	var aim_offset := Vector3.ZERO
	var unseen := 0.0
	var last_seen := Vector3.ZERO
	var push_back := 0.0     # zusätzlicher waagerechter Abstand zu einem Ziel über ihm (Brüstung im Weg)
	var repath := 0.0
	var think := 0.0
	var provoked := {}       # Angreifer -> verbleibende Sekunden
	var react := 0.0         # > 0: sucht den Schuetzen noch (REACT_TIME), zielt noch nicht
	var react_from := Vector3.ZERO   # Richtung, aus der der Schuss kam
	var seen_riding := false # saß das Ziel beim letzten Sichtkontakt in einem Wagen? (last_seen ist dann der Wagen)
	## SCHIESSEN MIT LADUNG (Waffen mit stats "charge", combat.choose_charge): Der Schütze entscheidet je Feuerstoß selbst, ob er
	## Schnellfeuer gibt oder auflädt. charge_goal > 0 = gerade ein Ladestoß (die Ladung, auf die er wartet); temper = sein Charakter.
	var charge_goal := 0.0
	var temper := randf()
	## STELLUNGSWECHSEL (npc_tactics.gd): Zustand der Taktik (NpcTactics.Tac) und wo der letzte Prüfschuss hängen blieb
	## (_clear_shot: Kamerad oder Trefferpunkt) – der Seitschritt geht davon weg.
	var tac = null
	var blocked_by := Vector3.INF

## Streifenwagen, der aus dem Fenster schießt
class CarGun:
	var car
	var target = null
	var stats: Dictionary
	var cooldown := 0.0
	var burst := 0.0
	var pause := 0.0
	var draw := 0.0
	var alarm := 0.0
	var think := 0.0
	var provoked := {}
	var model: Node3D                   # Gewehr am ersten Fensterplatz (wie früher) ...
	var models: Array[Node3D] = []      # ... und an den weiteren (je Schütze eins, BESATZUNG)
	var turn := 0                       # Schussfolge über die Fensterplätze
	# --- Besatzung (police_crews.gd, siehe Kopf); ohne PoliceCrews bleibt alles auf den Startwerten ---
	var inside := 0
	var out := 0
	var decision := ""                  # letzte Antwort von decide ("stay"/"dismount"/"bail")
	var decide_t := 0.0
	var dismount_cool := 0.0
	var deployed := false               # eigene Leute kämpfen draußen (Modus "fight"): Wagen hält und wartet
	var recalled := false
	var hold := 0.0                     # so lange wartet er schon
	var calm := 0.0                     # so lange schon ohne Ziel
	var last_target = null              # zuletzt gesehenes Ziel (auch kurz nach dem Verlieren, CREW_LOST_TIME)
	var last_pos := Vector3.ZERO
	var lost := 0.0
	var hit_ms := -100000               # zuletzt beschossen (Lagebild "under_fire")
	# --- Fensterwaffen je Insasse (vehicle_guns.gd), nur mit Besatzung ---
	var rack: VehicleGuns.Rack = null
	var blind := 0.0                    # so lange schon Ziel da, aber kein Lauf mit freier Sicht

var _squad
var _crowd
var _traffic
var _combat
var _notoriety
var _navigation
var _sfx
var _materials
var interiors         # building_interiors.gd (optional): Versteckte in Gebäuden sieht man nur aus der Nähe
var _fighters := {}   # Passant -> Fighter
var _cars := {}       # Traffic.Car -> CarGun
var _cleanup := 0.0   # Aufräumen entfernter Kämpfer/Autos nur einmal pro Sekunde
var _roster: Array = []   # bewaffnete NPC mit Fraktion (mögliche Fehde-Ziele), viermal je Sekunde neu
var _roster_time := 0.0
var _retaliate_ms := {}   # [Opfer-ID, Angreifer-ID] -> Zeitpunkt des zuletzt ausgewerteten Treffers
## Schütze -> Zeitpunkt (ms) seines letzten lauten Schusses (combat.shots_fired, je Waffe höchstens alle 0,5 s;
## leise Waffen zählen nicht). has_fired fragt das: Die Polizei schießt nur noch auf NPC, die geschossen haben.
var _shot_ms := {}
## followers.gd (setzt sich dort selbst ein, darf null sein): Liste des Gefolges für Flächenwaffen-Schutz und Vergeltung
var followers = null
## Lebende Wachen des eigenen HQ (player_hq_site.gd setzt die Zahl) – ohne Gefolge baut _build_squad_enemies trotzdem die Liste
var hq_guard_count := 0
var _squad_enemies: Array = []   # Gegner des Trupps (Regeln a-d im Kopf), mit dem Roster neu gebaut
## NOTWEHR GEGEN MASCHINEN (Nutzer 2026-10-06: „warum verteidigen sich NPC nicht gegen Polizeidrohnen, die auf sie
## schießen?“): Knoten einer Maschine, die einen Passanten getroffen hat -> [Art, Eintrag] mit Art "drone"
## (police_drones.Drone), "spider" (spiders.Spider) oder "car" (traffic.Car mit Bordwaffe). Erst beim ersten Treffer
## eingetragen (_machine_behind), also ohne Maschinengefecht leer und kostenlos. Der Knoten steht dann als Groll in
## Fighter.provoked und als Fighter.target – alle Stellen, die dort eine Figur erwarten (_alive, _can_see, is_down),
## fragen vorher _machines (_target_alive, _machine_point, _sees_machine).
var _machines := {}
## Streifenwagen schießen aus dem Fenster (_update_car). Eine Mission ohne Polizei (world.police = false, main.gd)
## schaltet das ab – die Wagen fahren dann nur noch als gewöhnlicher Verkehr mit.
var police_cars := true
## STELLUNGSWECHSEL (npc_tactics.gd, siehe Kopf): null = alter Weg (NpcTactics.NPC_TACTICS false)
var _tactics = null
## BESATZUNG: Explosionen und Granaten der letzten Sekunden [Ort, Radius, ms] – Lagebild "threat" (combat-Signale, nur angehängt)
var _threats: Array = []
## Zähler für Messungen und Tests (crew_stats)
var _crew_stats := {"decide": 0, "stay": 0, "dismount": 0, "bail": 0, "deployed": 0, "recalls": 0, "window_shots": 0,
	"silent_frames": 0}
## Plätze, die gerade feuern dürfen (VehicleGuns.Rack.shooters) – ein Puffer für alle Wagen
var _seat_buf: Array[int] = []


func _init() -> void:
	name = "NpcCombat"


func setup(squad, crowd, traffic, combat, notoriety, navigation, sound_effects, materials) -> void:
	_squad = squad
	_crowd = crowd
	_traffic = traffic
	_combat = combat
	_notoriety = notoriety
	_navigation = navigation
	_sfx = sound_effects
	_materials = materials
	combat.person_hurt.connect(_on_attacked)
	combat.person_killed.connect(_on_attacked)
	combat.persuaded.connect(_on_persuaded)
	combat.shots_fired.connect(_on_shots_fired)
	traffic.car_damaged.connect(_on_car_damaged)
	# Fensterläufe am Wrack lassen? Nie: beim Zerstören weg (vor dem Wrack, traffic.destroy_car / seize)
	if traffic.has_signal("car_destroying"):
		traffic.car_destroying.connect(_on_car_destroying)
	VehicleGuns.prewarm(materials)
	# Bedrohung für die Besatzungen (Raketen, Granaten, Explosionen in der Nähe -> alle raus), nur gemerkt, nie ausgewertet ohne Gefecht
	if combat.has_signal("explosion_caused"):
		combat.explosion_caused.connect(_on_blast)
	if combat.has_signal("grenade_thrown"):
		combat.grenade_thrown.connect(_on_grenade)
	if NpcTactics.NPC_TACTICS:
		_tactics = NpcTactics.new(self, combat, traffic, interiors)   # interiors setzt main.gd erst danach – tactics fragt nach


## Zähler des Stellungswechsels für Messungen (leer ohne npc_tactics)
func tactics_stats() -> Dictionary:
	return _tactics.stats() if _tactics != null else {}


func _exit_tree() -> void:
	for f: Fighter in _fighters.values():
		_free_gun_fx(f.gun)
	for c: CarGun in _cars.values():
		c.rack = null
	VehicleGuns.release()


## Wagen wird zerstört (Wrack, Schwarzes Loch): Fensterläufe weg, Arme der Insassen los.
func _on_car_destroying(car) -> void:
	var c: CarGun = _cars.get(car)
	if c != null and c.rack != null:
		c.rack.free_all()
		c.rack = null


# ==============================================================================
#  ABFRAGEN (HUD)
# ==============================================================================

## Kurzbeschreibung für den Info-Kasten, leer wenn der Passant nicht kämpft.
func describe(person) -> String:
	var f: Fighter = _fighters.get(person)
	if f == null or person.is_dead:
		return ""
	if f.target != null and is_instance_valid(f.target):
		if _machines.has(f.target):
			return "fighting %s" % MACHINE_LABELS.get(_machines[f.target][0], "Machine")
		return "fighting %s" % _name_of(f.target)
	if f.warn_agent != null and is_instance_valid(f.warn_agent):
		return "warning Agent %d" % f.warn_agent.number
	return ""


## Greift diese Figur gerade einen Agenten oder Gefolgsmann an (Regel a)? combat.persuade_yields fragt das: Auf
## einen Angreifer wird geschossen, statt den Persuadertron-Agenten in sein Feuer zu schicken.
func attacks_squad(person) -> bool:
	return _attacks_squad(person)


## Kämpft dieser Passant gerade – gegen einen Agenten oder gegen eine verfeindete Fraktion?
func is_attacking(person) -> bool:
	var f: Fighter = _fighters.get(person)
	return f != null and f.target != null


## Wen bekämpft diese Figur gerade? null = niemanden. police_response.gd entscheidet damit, ob ein Beamter für
## einen Zugriff taugt: Wer schon auf DIESEN Agenten schießt, ist der Nächste am Haus und kommt mit; wer gerade
## einen Punk stellt, bleibt, wo er ist. is_attacking() allein reichte nicht - es nennt das Ziel nicht.
func target_of(person):
	var f: Fighter = _fighters.get(person)
	return f.target if f != null else null


## Agenten, auf die die Polizei auf Sicht schießt – dieselbe Regel wie _attitude und _car_target (ab GESUCHT,
## getarnt erst bei HÖCHSTER FAHNDUNG). police_response.gd fragt damit, gegen wen sich ein Sturm lohnt: Wer nur
## VERDÄCHTIG ist, bekommt auf der Straße eine Warnung, aber kein Einsatzkommando ins Haus.
func police_hostile_agents() -> Array:
	var result: Array = []
	if _squad == null or _notoriety == null:
		return result
	for agent in Squads.all_agents():
		if agent.is_dead or not agent.is_alive():
			continue
		var stage: int = _notoriety.stage(agent)
		if stage >= 3 or (stage >= 2 and agent.disguise_time <= 0.0):
			result.append(agent)
	return result


## Die Fahndung (notoriety.gd) für police_response.gd: dessen setup() bekommt sie nicht mitgegeben, und main.gd
## bleibt, wie es ist. Über ihr Signal "noticed" erfährt der Sturm, in welches Haus ein Zeuge den Gesuchten
## hineingehen sah.
func get_notoriety():
	return _notoriety


## PAKET BTS (2026-11-24), ONSLAUGHT-Nacharbeit M2: läuft keine Fahndung (notoriety.heat_off, Modusspalte notoriety "off")? Dann meldet
## engaged nichts mehr – „… OPENS FIRE ON AGENT n“ (notoriety_banner) war im Wellenmodus nur Lärm. Das Gefecht selbst bleibt.
func _heat_off() -> bool:
	return _notoriety != null and _notoriety.get("heat_off") == true


## Hat diese Figur in den letzten Config.POLICE_SHOOTER_MEMORY_MS laut geschossen (combat.shots_fired)? Die Polizei
## (zu Fuß, Streifenwagen, Drohnen) greift NPC nur noch damit an, nicht mehr wegen einer gezogenen Waffe.
func has_fired(node) -> bool:
	if node == null or not is_instance_valid(node) or not _shot_ms.has(node):
		return false
	return Time.get_ticks_msec() - int(_shot_ms[node]) <= Config.POLICE_SHOOTER_MEMORY_MS


func _on_shots_fired(shooter, _position: Vector3) -> void:
	if shooter != null and is_instance_valid(shooter):
		_shot_ms[shooter] = Time.get_ticks_msec()


## AGGRESSIONS-REGLER (agent_stance.gd, Nutzer 2026-11-10) – nur Abfragen, keine Zufallszahlen:
## Wer schießt gerade auf diesen Agenten? Fußkämpfer mit ihm als Ziel und einem lauten Schuss in den letzten Config.STANCE_SHOT_MS, dazu
## Streifenwagen (ihr Knoten), die ihn im Ziel haben. out wird geleert und gefüllt.
func shooters_at(agent, out: Array) -> void:
	out.clear()
	if agent == null:
		return
	var now := Time.get_ticks_msec()
	for f: Fighter in _fighters.values():
		if f.target != agent or not _alive(f.person) or not _shot_ms.has(f.person):
			continue
		if now - int(_shot_ms[f.person]) <= Config.STANCE_SHOT_MS:
			out.append(f.person)
	for car: Variant in _cars:
		var c: CarGun = _cars[car]
		if c.target == agent and is_instance_valid(car.node) and not car.asleep:
			out.append(car.node)


## Gegner des Trupps (Regeln a-d im Kopf, mit dem Roster gebaut) – dieselbe Liste wie für das Gefolge
func squad_enemies() -> Array:
	return _squad_enemies


## Maschine hinter einem Schützen-Knoten: ["drone"|"spider"|"car", Eintrag] oder [] (keine Maschine)
func machine_ref(shooter) -> Array:
	var node = _machine_behind(shooter)
	if node == null or not _machines.has(node):
		return []
	var entry: Array = _machines[node]
	return entry


## Bewaffnete Streifenwagen (Wagen-Einträge des Verkehrs), wach, von keinem Agenten gekapert – für „ganz rechts“
func armed_cars(out: Array) -> void:
	out.clear()
	if not police_cars or _traffic == null:
		return
	for car in _traffic.awake:
		if _armed_car(car) and is_instance_valid(car.node) and car.occupants.is_empty():
			out.append(car)


## Gefährdet eine Flächenwaffe (Rakete, Graviton) mit Ziel aim einen Agenten oder Gefolgsmann – auch den Schützen selbst?
## Wie _endangers_squad, nur ohne Kämpfer-Eintrag (für die Agenten, agent_stance._fire).
## Multiplayer Stufe 0 (2026-11-17): Bei mehreren Trupps zählen nur Agenten und Gefolge desselben Teams wie der Schütze (Koop: alle,
## Versus: nur die eigenen); mit einem Trupp prüft die Schleife wie bisher jeden.
func endangers_squad_at(kind: String, stats: Dictionary, _muzzle: Vector3, aim: Vector3, shooter) -> bool:
	var radius := 0.0
	match kind:
		"rocket":
			radius = float(stats.get("radius", 3.0)) + SPLASH_MARGIN
		"graviton":
			radius = maxf(float(stats.get("radius", 3.0)), float(stats.get("pull", 0.0)) * 0.5) + SPLASH_MARGIN
		_:
			return false
	var sided: bool = Squads.is_multi() and shooter != null
	for agent in Squads.all_agents():
		if agent.is_dead or agent.in_vehicle != null:
			continue
		if sided and not Squads.same_side(agent, shooter):
			continue
		if (agent.global_position + Vector3.UP).distance_to(aim) <= radius:
			return true
	if followers != null:
		for other in followers.list():
			if sided and not Squads.same_side(other, shooter):
				continue
			if (other.global_position + Vector3.UP).distance_to(aim) <= radius:
				return true
	return false


## Steht ein lebender Agent außerhalb der Mitte? Dann braucht agent_stance die Gegnerliste auch ohne Gefolge (_build_squad_enemies):
## rechts für die Gegner des Trupps, links für alle, die den Trupp gerade angreifen.
func _stance_needs_enemies() -> bool:
	for agent in Squads.all_agents():
		var s = agent.get("stance")
		if s != null and absf(float(s)) >= Config.STANCE_NEUTRAL and agent.is_alive():
			return true
	return false


## Wer jagt gerade welchen Agenten? {Agent: {Fraktion: true}} – für die Deckung einer Mission (mission_cover.gd) und
## den Nachschub der Zentralen. Gezählt werden Fußkämpfer (Ziel ist der Agent oder sie sind gegen ihn gereizt; nicht
## das Gefolge, nicht im Psycho-Anfall, nicht tot) und Streifenwagen (zählen als "police"). Figuren ohne Fraktion
## (bewaffnete Zivilisten) stehen als "civilian" darin, Figuren einer Mission zusätzlich als "mission". Nur Abfragen,
## keine Zufallszahlen. Eine eingeschläferte Wache (process_mode DISABLED) zählt nur mit ihrem Ziel – ihr Groll
## läuft dann nicht ab und wäre sonst eine eingefrorene Jagd.
func hunters_of_squad() -> Dictionary:
	var out := {}
	if _squad == null:
		return out
	for f: Fighter in _fighters.values():
		var p = f.person
		if not _alive(p) or p.persuaded_by != null or f.gun.psycho:
			continue
		var asleep: bool = p.process_mode == Node.PROCESS_MODE_DISABLED
		var faction := _faction_of(p)
		if faction == "":
			faction = "civilian"
		var mission: bool = p.has_meta("mission_team")
		if f.target != null and _is_agent(f.target):
			_note_hunter(out, f.target, faction, mission)
		if asleep:
			continue
		for attacker in f.provoked.keys():
			if _is_agent(attacker) and attacker != f.target:
				_note_hunter(out, attacker, faction, mission)
	if police_cars:
		for car: Variant in _cars:
			if not is_instance_valid(car.node) or car.asleep:
				continue
			var c: CarGun = _cars[car]
			if c.inside <= 0 and _crew_brain() != null:
				continue   # niemand an Bord, der jagt (die Ausgestiegenen zählen als Fußkämpfer)
			if c.target != null and _is_agent(c.target):
				_note_hunter(out, c.target, "police", false)
			for attacker in c.provoked.keys():
				if _is_agent(attacker) and attacker != c.target:
					_note_hunter(out, attacker, "police", false)
	return out


static func _note_hunter(out: Dictionary, agent, faction: String, mission: bool) -> void:
	if not out.has(agent):
		out[agent] = {}
	var factions: Dictionary = out[agent]
	factions[faction] = true
	if mission:
		factions["mission"] = true


## Jagt diese Figur (Fußkämpfer) bzw. dieser Streifenwagen (sein Knoten) gerade diesen Agenten – Ziel oder Groll?
func hunts(person, agent) -> bool:
	if person == null or agent == null or not is_instance_valid(person):
		return false
	var f: Fighter = _fighters.get(person)
	if f != null:
		return f.target == agent or f.provoked.has(agent)
	for car: Variant in _cars:
		if is_instance_valid(car.node) and car.node == person:
			var c: CarGun = _cars[car]
			return c.target == agent or c.provoked.has(agent)
	return false


## Querschläger? Ein Fußkämpfer oder Streifenwagen (sein Knoten), der diesen Agenten weder im Ziel hat noch gegen ihn
## gereizt ist. combat.gd fragt das, bevor ein Treffer die Tarnung bricht: Ein Helfer der Klon-Fraktion, der am Agenten
## vorbei auf dessen Verfolger schießt, oder ein Wagen, der einen feuernden Punk bekämpft, soll ihn nicht enttarnen.
## Unbekannte Schützen (weder Kämpfer noch Wagen) sind keine Querschläger.
func strays_at(shooter, agent) -> bool:
	if shooter == null or not is_instance_valid(shooter):
		return false
	var f: Fighter = _fighters.get(shooter)
	if f != null:
		return f.target != agent and not f.provoked.has(agent)
	for car: Variant in _cars:
		if is_instance_valid(car.node) and car.node == shooter:
			var c: CarGun = _cars[car]
			return c.target != agent and not c.provoked.has(agent)
	return false


## TARNUNG TÄUSCHT DIE EIGENEN (Nutzer 2026-10-06): Hält who einen getarnten Agenten für einen der Ihren? who ist eine
## Figur (Fraktion oder Rolle gleich der Klon-Rolle) oder ein Fraktionsschlüssel ("church" ...). Nur die Tarnung zählt –
## Groll (provoked), Missionsalarm und HÖCHSTE FAHNDUNG prüft der Aufrufer selbst. Gefolgsleute haben keine Fraktion
## und lassen sich nie täuschen. Für npc_combat._attitude, spiders._agent_hostile und mission_runner (_hunt/_alarm).
static func fooled_by(who, agent) -> bool:
	if agent == null or not is_instance_valid(agent) or not agent.has_method("set_disguised"):
		return false
	if float(agent.disguise_time) <= 0.0:
		return false
	var clone_role := String(agent.get("clone_role"))
	if clone_role == "":
		return false
	var clone_faction: String = Config.FACTION_OF_ROLE.get(clone_role, "")
	if typeof(who) == TYPE_STRING or typeof(who) == TYPE_STRING_NAME:
		return clone_faction != "" and String(who) == clone_faction
	if who == null or not is_instance_valid(who) or who.get("persuaded_by") != null:
		return false
	var role = who.get("role")
	if role != null and String(role) == clone_role:
		return true
	var faction := _faction_of(who)
	return faction != "" and faction == clone_faction


## Wen greift er an? Agenten und Gefolgsleute beim Namen, NPC-Gegner über ihre Fraktion.
static func _name_of(target) -> String:
	if target.has_method("set_disguised"):
		return "Agent %d" % target.number
	if target.get("persuaded_by") != null:
		return "Followers"
	var label: String = FACTION_LABELS.get(_faction_of(target), "Civilians")
	return label


# ==============================================================================
#  ABLAUF
# ==============================================================================

func _process(delta: float) -> void:
	if _crowd == null:
		return
	_roster_time -= delta
	if _roster_time <= 0.0:
		_roster_time = ROSTER_INTERVAL
		_build_roster()
	if _tactics != null:
		_tactics.frame(delta)   # Entscheidungsplätze, ein Laufbefehl, Granaten-Reaktionen, Trupps – vor den Kämpfern
	# nur wache Passanten und Autos (ruhende sind außer Sicht- und Schussweite aller Agenten)
	for person in _crowd.awake:
		if person.weapon_name == "":
			continue
		var f: Fighter = _fighters.get(person)
		if person.persuaded_by != null and not Followers.can_fight_with(person.weapon_name) \
				and not CombatScript.is_psycho(person):
			# Gefolgsmann mit Medikit, Persuadertron, Mine, Gas ...: kein Kämpfer. In NPC-Hand liefe die Waffe durch
			# combat._update_firing wie beim Agenten – ein Persuadertron bekehrte Leute für einen Passanten.
			if f != null and (f.target != null or person.in_combat):
				_disengage(f)
			continue
		if f == null:
			f = _add_fighter(person)
		_update_fighter(f, delta)
	if police_cars:
		for car in _traffic.awake:
			if _armed_car(car) and is_instance_valid(car.node):
				_update_car(car, delta)
	_cleanup -= delta
	if _cleanup > 0.0:
		return
	_cleanup = 1.0
	var stale: int = Time.get_ticks_msec() - RETALIATE_REPEAT_MS * 4
	for pair: Array in _retaliate_ms.keys():
		if int(_retaliate_ms[pair]) < stale:
			_retaliate_ms.erase(pair)
	var shot_stale: int = Time.get_ticks_msec() - Config.POLICE_SHOOTER_MEMORY_MS
	for shooter in _shot_ms.keys():
		if not is_instance_valid(shooter) or int(_shot_ms[shooter]) < shot_stale:
			_shot_ms.erase(shooter)
	for person in _fighters.keys():
		if not is_instance_valid(person) or not person.is_inside_tree():
			_free_gun_fx(_fighters[person].gun)
			_fighters.erase(person)
	for node in _machines.keys():
		if not is_instance_valid(node):
			_machines.erase(node)   # abgestürzte Drohne, abgebaute Spinne: Knoten weg (lebende bleiben, sie sind Ziel/Groll)
	for car in _cars.keys():
		if not _traffic.cars.has(car):
			_put_away_guns(_cars[car])
			var gone: CarGun = _cars[car]
			if gone.rack != null:
				gone.rack.free_all()
				gone.rack = null
			_cars.erase(car)
		elif not _traffic.awake.has(car) and _cars[car].rack != null:
			_cars[car].rack.hide_all()   # eingeschlafen: Arme rein (der Knoten ist ohnehin unsichtbar)


## Alle Bewaffneten mit Fraktion aus der Wach-Liste. Einmal je Viertelsekunde für ALLE Kämpfer zusammen –
## je Kämpfer neu wäre die Liste bei ~20 wachen Bewaffneten das Quadrat an Arbeit.
func _build_roster() -> void:
	_roster.clear()
	for person in _crowd.awake:
		if person.weapon_name == "" or person.persuaded_by != null:
			continue  # Unbewaffnete werden nie Ziel einer Fehde, Überzeugte gehören zum Trupp
		if person.is_dead or person.is_down or person.displaced:
			continue
		if person.process_mode == Node.PROCESS_MODE_DISABLED:
			continue  # ruhende Wache einer Zentrale (faction_squads.gd)
		if not Config.FACTION_OF_ROLE.has(person.role):
			continue  # Zivilisten, Ärzte, Hostessen: keine Fraktion, keine Feinde
		if person.has_meta("mission_team"):
			continue  # Figuren einer Mission führen keine Fehden der Stadt (siehe _npc_target)
		_roster.append(person)
	_build_squad_enemies()


## Gegner des Trupps für die Gefolgsleute (Regeln a-d im Kopf) – einmal je Roster für alle Gefolgsleute zusammen.
## Ohne Gefolge bleibt die Liste leer und kostet nichts.
func _build_squad_enemies() -> void:
	_squad_enemies.clear()
	if _squad == null or _notoriety == null or (followers != null and followers.count() == 0 and hq_guard_count <= 0
			and not _stance_needs_enemies()):
		return
	var police_hostile := not police_hostile_agents().is_empty()
	var rivals_hostile: bool = _notoriety.top_stage() >= 1
	for f: Fighter in _fighters.values():
		var q = f.person
		if not _alive(q) or q.persuaded_by != null or q.is_down:
			continue
		if q.process_mode == Node.PROCESS_MODE_DISABLED:
			continue  # ruhende Wache einer Zentrale (faction_squads.gd)
		if _hostile_to_squad(f, police_hostile, rivals_hostile):
			_squad_enemies.append(q)


## Ist dieser Kämpfer ein Gegner des Trupps? (a) greift gerade einen von uns an – egal wer, auch ein bewaffneter
## Zivilist; sonst nur Fraktionsleute: (d) Polizei, solange sie auf Agenten schießen darf, (c) fremde Agenten ab
## VERDÄCHTIG, (b) alle anderen, wenn sie nach ihrer Haltung (_attitude) einen Agenten angreifen würden.
func _hostile_to_squad(f: Fighter, police_hostile: bool, rivals_hostile: bool) -> bool:
	if f.target != null and _is_squad_member(f.target):
		return true
	var q = f.person
	if q.has_meta("mission_hostile"):
		return true   # feindliche Figur einer Mission (mission_runner.gd): für das Gefolge immer ein Gegner
	if not Config.FACTION_OF_ROLE.has(q.role):
		return false  # Zivilisten, Ärzte, Hostessen: nur wer selbst angreift (a)
	# SPIELERFRAKTION: Feinde der eigenen Seite sind immer Gegner. Das muss VOR dem Zweig der fremden Agenten stehen – der
	# kehrt sonst zurück, ohne zu fragen, und für die Kirche oder die Unguided SIND die fremden Agenten (EuroCorp) der Feind.
	# Verbündete brauchen keinen eigenen Zweig: Sie sind weder Polizei noch fremde Agenten und landen unten bei _attitude,
	# das sie nur gereizt oder bei HÖCHSTER FAHNDUNG angreifen lässt.
	if _side_enemy(q):
		return true
	if q.role == Config.ROLE_POLICE:
		return police_hostile
	if q.role == Config.ROLE_RIVAL_AGENT:
		return rivals_hostile
	for agent in Squads.all_agents():
		if agent.is_dead or not agent.is_alive():
			continue
		var d: float = q.global_position.distance_to(_presence(agent))
		if d <= SIGHT_RANGE and _attitude(f, agent, d, Squads.faction_of(agent)) == Attitude.ATTACK:
			return true
	return false


func _add_fighter(person) -> Fighter:
	var f := Fighter.new()
	f.person = person
	f.gun = CombatScript.Gun.new()
	f.gun.agent = person
	f.gun.weapon_id = person.weapon_name
	# HQ-Wachen (HQ_GUARD) sind ausgebildet: Werte wie gewöhnliche Kämpfer, nicht die schlechteren eines Bekehrten
	f.stats = _npc_stats(person.weapon_name, person.persuaded_by != null and not person.has_meta(HQ_GUARD))
	f.think = randf() * THINK_INTERVAL  # verteilt, nicht alle im selben Frame
	_fighters[person] = f
	return f


## follower: Werte eines Bekehrten (noch mehr Streuung, FOLLOWER_SPREAD). Die Werte gelten, solange der Eintrag
## lebt – darum legt _on_persuaded und die Freigabe (followers.gd) ihn über rearm() neu an.
static func _npc_stats(weapon_id: String, follower := false) -> Dictionary:
	var stats := WeaponStats.of(weapon_id).duplicate()
	if stats.has("damage"):
		stats["damage"] = float(stats["damage"]) * NPC_DAMAGE_FACTOR
	# FOLLOWER_SPREAD nur, wo "spread" die STREUUNG je Schuss ist (Kugel, Laser). Beim Flammenwerfer ist es der
	# halbe Öffnungswinkel des Schadenskegels (combat._flame): Mehr Grad hieße dort MEHR Getroffene und Brände,
	# das Gegenteil von "Bekehrte treffen schlechter". Dort bleibt es beim Zielfehler (FOLLOWER_AIM_FACTOR).
	var worse: bool = follower and String(stats.get("kind", "")) in ["bullet", "laser"]
	stats["spread"] = float(stats.get("spread", 0.0)) + NPC_SPREAD + (FOLLOWER_SPREAD if worse else 0.0)
	if stats["kind"] == "explosive":
		stats["range"] = EXPLOSIVE_RANGE
		stats["interval"] = EXPLOSIVE_INTERVAL
		stats["payload"] = "charge"
	return stats


func _update_fighter(f: Fighter, delta: float) -> void:
	var p = f.person
	if p.process_mode == Node.PROCESS_MODE_DISABLED:
		if f.gun.firing or f.gun.charging:
			_cease_fire(f)  # mitten im Feuerstoß eingeschläfert (Psycho, Gefecht): Schleifenton und Flamme aus
		return  # ruhende Wache einer Zentrale (faction_squads.gd)
	_count_down(f.provoked, delta)
	f.warn_cooldown -= delta
	f.gun.cooldown -= delta * float(p.time_warp)   # Zeitblase des Chromotap (time_bubbles.gd): drinnen feuert er in Zeitlupe
	f.gun.alarm_timer -= delta
	_combat.cool_gun(f.gun, delta)  # Hitze fließt auch ab, während er nicht feuert
	if p.is_dead or p.displaced:
		if f.target != null or f.warn_agent != null or p.in_combat:
			_disengage(f)
		return
	# PSYCHO (Psychogas): npc_combat kommandiert ihn nicht – kein Ziel nach Fraktion, keine freie-Bahn-Prüfung,
	# keine Warnung. combat.psycho_fire ballert auf irgendwen, auch auf die eigenen Leute. Muss VOR der
	# Panik-Prüfung unten stehen: Wer flieht, stellt dort das Feuer ein.
	var psycho: bool = CombatScript.is_psycho(p)
	if psycho and not f.gun.psycho:
		f.gun.psycho = true
		_cease_fire(f)   # eine begonnene Ladung gehört nicht in den Anfall (combat.psycho_fire ballert frei)
		_end_warning(f)
		f.target = null
		p.in_combat = true   # Streife, Einsatz, Gefolge, Straßenkriminalität lassen ihn los
		p.hands_up = false
	elif not psycho and f.gun.psycho:
		f.gun.psycho = false
		_combat.psycho_end(f.gun, f.stats)
		_disengage(f)
		return
	if psycho:
		if p.is_down or not _combat.psycho_fire(f.gun, f.stats, delta):
			_cease_fire(f)
		return
	if p.convert_time > 0.0:
		# wird gerade bekehrt (pedestrian.convert_time): steht mit erhobenen Armen still, kämpft nicht
		if f.target != null or f.warn_agent != null or p.in_combat:
			_disengage(f)
		return
	if p.is_down or p.panic_time > 0.0:
		_cease_fire(f)  # liegt am Boden oder flieht (Feuer, Schüsse)
		if _tactics != null:
			_tactics.end(f)   # kein Kampfschritt, keine Deckung mehr – die Flucht steuert der Walker
		return
	if f.react > 0.0:
		f.react -= delta
		# Umdrehen und suchen. Nicht bei einem Kaempfer, den ein anderes System fuehrt (police_response.gd)
		# und nicht, wenn er ohnehin schon jemanden im Visier hat.
		if f.target == null and not p.controlled:
			p.facing_override = true
			p.face_point = f.react_from
			if f.react <= 0.0:
				p.facing_override = false
	f.think -= delta
	if f.think <= 0.0:
		f.think = THINK_INTERVAL
		_choose_target(f)
	if f.target != null:
		_engage(f, delta)
	elif f.warn_agent != null:
		_update_warning(f, delta)


## Ziel wählen: nächster sichtbarer Gegner, auf den die Fraktion schießt. Sonst ggf. warnen.
func _choose_target(f: Fighter) -> void:
	var p = f.person
	var eye: Vector3 = p.global_position + Vector3.UP * 1.5
	var best = null
	var best_distance := INF
	var warn = null
	if p.persuaded_by != null:
		# GEFOLGSMANN an der Leine seines Agenten (siehe Kopf): zu weit weg, oder das Ziel hat die Leine
		# verlassen -> abbrechen, followers.gd holt ihn an seinen Platz zurück.
		var leash := _leash_center(p)
		if not leash.is_finite():
			if f.target != null or p.in_combat:
				_disengage(f)
			return
		if p.global_position.distance_to(leash) > _leash_break(p):
			# LEINE GERISSEN (zurückgeblieben, Agent auf einer anderen Etage, auf dem Dach, weit weg ausgestiegen):
			# Von sich aus greift er nicht mehr an, er gehört zurück ins Gefolge. NOTWEHR bleibt aber – wer gerade
			# einen von uns angreift (a) oder ihn getroffen hat (e), bekommt Antwort, gemessen um ihn selbst wie im
			# Wagenfall (_leash_center). Vorher kehrte dieser Zweig vor jeder Gegnerwahl um: Ein Provozierter schoss
			# PROVOKE_TIME lang weiter auf ihn, und er stand bewaffnet da, ohne je zurückzuschießen.
			best = _enemy_of_squad(f, eye, true)
			if best == null:
				if f.target != null or p.in_combat:
					_disengage(f)
				return
		else:
			best = _enemy_of_squad(f, eye)
			# Agent hat die Waffe weggesteckt: Das Gefolge hört auf, von sich aus anzugreifen (siehe _leader_drawn).
			# Wer gerade einen von uns angreift oder diesen Gefolgsmann getroffen hat, bleibt Gegner – er wehrt sich.
			# AGGRESSIONS-REGLER: Steht sein Agent links (DEFENSIVE), kämpft er nur gegen den, der den Trupp angreift oder IHN
			# getroffen hat (Regel a + e; Nutzer 2026-11-11: „wenn ganz defensiv soll die agents alle attackieren was sie angreift“)
			var defend := _leader_stance(p) <= -Config.STANCE_NEUTRAL
			if best == null and f.target != null \
					and (defend or not _leader_drawn(p)) and not _attacks_squad(f.target) and not f.provoked.has(f.target):
				_disengage(f)
				return
			if best == null and f.target != null \
					and (not _target_alive(f.target) or _presence(f.target).distance_to(leash) > _leash_break(p)):
				_disengage(f)
				return
	else:
		var look := Vector3.INF   # Blickrichtung (Vision.eye_dir) – erst gerechnet, wenn ein Agent den Kegel braucht
		var wary := -1            # kennt er den Trupp schon (_aware_of_squad)? -1 = noch nicht gefragt
		# DREHT SICH NOCH UM (REACT_TIME, _provoke: Treffer aus dem Rücken): Den Schützen nimmt er erst danach ins Ziel, wie die
		# Groll-Schleife unten (break), und bis dahin sieht er nur, was im Kegel VOR ihm steht – Groll und Wissen um den Trupp
		# geben den Rundumblick erst nach dem Umdrehen frei. Sonst übersprang der Groll den Kegel, und ein von hinten
		# beschossener Wachposten feuerte ohne jede Reaktionszeit über die Schulter auf den Agenten zurück.
		var turning: bool = f.react > 0.0 and f.target == null
		for agent in Squads.all_agents():
			# JAGD+LEBEN (2026-11-24), K5: auch nicht, wer gerade aus dem Spiel ist (Aufzugskabine, Displacertron – _target_alive
			# false): Sonst nahm er ihn im nächsten Bild wieder ins Ziel, _engage ließ ihn fallen – Ziel an, Ziel aus, je Bild
			if agent.is_dead or not agent.is_alive() or agent.displaced:
				continue
			# Echter Abstand: Ein Agent im 8. Stock steht waagerecht fast auf demselben Fleck, ist aber 24 m weg.
			# Sitzt er in einem Wagen, zählt der Wagen (presence_point) – im Flugwagen 25 m über der Straße.
			var at: Vector3 = _presence(agent)
			var d: float = p.global_position.distance_to(at)
			if d > maxf(SIGHT_RANGE, _mission_alert(p)):
				continue
			var attitude := _attitude(f, agent, d, Squads.faction_of(agent))
			if attitude == Attitude.NONE:
				continue
			if turning and f.provoked.has(agent):
				continue   # dreht sich noch um und sucht den Schützen (REACT_TIME)
			# SICHTKEGEL (siehe Kopf): ENTDECKEN nur im Kegel vor ihm – die Polizei warnt nur, wen sie vor sich hat, ein Punk
			# reagiert nur auf die Waffe, die er sieht, und an einer Missionswache schleicht man von hinten vorbei. Wer den
			# Agenten schon im Ziel oder im Groll hat, wer kämpft (in_combat, steckt in in_cone) oder vom Trupp gereizt wurde
			# (Missionsalarm: mission_runner._hunt reizt alle 8 s), sieht rundum. Die Gradrechnung kommt VOR dem Strahl.
			if f.target != agent and not f.provoked.has(agent):
				if wary < 0:
					wary = 1 if not turning and _aware_of_squad(f) else 0
				if wary == 0:
					if look == Vector3.INF:
						look = Vision.eye_dir(p)
					if not Vision.in_cone(p, at, look):
						continue
			if not _can_see(eye, agent, p):
				continue
			if attitude == Attitude.ATTACK and d < best_distance:
				best = agent
				best_distance = d
			elif attitude == Attitude.WARN and warn == null:
				warn = agent
		# Gefolgsleute UND NPC, die auf diesen Kämpfer oder seine Kameraden geschossen haben:
		# Vergeltung gilt immer, egal aus welcher Fraktion der Angreifer kommt.
		for attacker in f.provoked.keys():
			if f.react > 0.0:
				break  # dreht sich noch um und sucht den Schuetzen (REACT_TIME)
			if _machines.has(attacker):
				# MASCHINE (Drohne, Spinne, Streifenwagen), die ihn oder einen Kameraden beschossen hat: dieselbe Regel wie für
				# Figuren – nah genug und frei zu sehen. Gezielt wird auf den Rumpf (_machine_point), nicht auf Füße oder Brust.
				if not _machine_alive(attacker):
					continue
				var hull: Vector3 = _machine_point(attacker)
				var dm: float = p.global_position.distance_to(hull)
				if dm < best_distance and dm <= SIGHT_RANGE and _sees_machine(p, eye, hull):
					best = attacker
					best_distance = dm
				continue
			if not _alive(attacker) or attacker.has_method("set_disguised"):
				continue
			var d: float = p.global_position.distance_to(_presence(attacker))
			if d < best_distance and d <= SIGHT_RANGE and _can_see(eye, attacker, p):
				best = attacker
				best_distance = d
		# Erst wenn kein Agent zu bekämpfen und keiner zu warnen ist: verfeindete NPC.
		# Der Spieler geht vor, sonst stellt sich die Polizei mit Punks statt mit ihm.
		if best == null and warn == null:
			best = _npc_target(f, eye)
	if best != null:
		if p.role == Config.ROLE_POLICE and best.has_method("set_disguised"):
			target_seen.emit(best, best.global_position)
		if f.warn_agent != null:
			_end_warning(f)
		if f.target != best:
			_acquire(f, best)
		f.unseen = 0.0
		f.last_seen = _machine_point(best) if _machines.has(best) else _presence(best)
		f.seen_riding = _riding(best)
	elif f.target != null:
		# Ziel außer Sicht (oder nicht mehr feindlich): noch eine Weile zum letzten bekannten Ort. Eine Maschine, die
		# abstürzt, einschläft oder weiter als SIGHT_RANGE wegfliegt, fällt so ebenfalls weg (_target_alive bzw. LOSE_TIME).
		f.unseen += THINK_INTERVAL
		var lose := FOLLOWER_LOSE_TIME if p.persuaded_by != null else LOSE_TIME
		if not _target_alive(f.target) or f.unseen >= lose:
			_disengage(f)
	elif warn != null and f.warn_agent == null and f.warn_cooldown <= 0.0:
		_start_warning(f, warn)


## Verfeindeter NPC als Ziel: Fraktionsfehde (FACTION_ENEMIES, FACTION_SIGHT) und die Polizei gegen jeden, der
## gerade geschossen hat (_police_pursues, POLICE_DRAWN_RANGE). Gerechnet wird nur über den Zwischen-
## speicher _roster, und der teure Sichtstrahl geht erst an den besten Kandidaten nach Abstand.
func _npc_target(f: Fighter, eye: Vector3):
	var p = f.person
	# FIGUREN EINER MISSION (mission_runner.gd) führen keine Fehden der Stadt – weder als Jäger noch als Gejagte
	# (_build_roster). Sonst erschossen Punks der Stadt die gesetzte Miliz-Streife binnen Sekunden (gemessen), bevor
	# der Spieler sie je zu Gesicht bekam. Wer sie trifft, bekommt trotzdem Antwort (provoked, _choose_target).
	if p.has_meta("mission_team"):
		return null
	var faction: String = Config.FACTION_OF_ROLE.get(p.role, "")
	if faction == "":
		return null
	var enemies: Array = Config.FACTION_ENEMIES.get(faction, [])
	var police: bool = p.role == Config.ROLE_POLICE
	if enemies.is_empty() and not police:
		return null
	var best = null
	var best_distance := INF
	for other in _roster:
		if other == p or not _alive(other):
			continue
		var other_faction: String = Config.FACTION_OF_ROLE.get(other.role, "")
		var reach := 0.0
		if other_faction in enemies:
			reach = Config.FACTION_SIGHT
		# POLIZEI GEGEN SCHÜTZEN (Nutzer 2026-10-06): nur wer gerade geschossen hat (_police_pursues) – eine
		# gezogene Waffe allein reicht nicht mehr. Die Wachen vor den Zentralen ("garrison") bleiben ausgenommen.
		if police and _police_pursues(other, p):
			reach = maxf(reach, Config.POLICE_DRAWN_RANGE)
		if reach <= 0.0:
			continue
		var current: bool = other == f.target
		if current:
			reach = maxf(reach, SIGHT_RANGE)  # einmal angefangen: verfolgen, solange er zu sehen ist
		var d: float = p.global_position.distance_to(other.global_position)
		if d > reach:
			continue
		if current:
			d *= NPC_TARGET_STICKY  # lieber den Angefangenen fertig machen als zum nächsten springen
		if d < best_distance:
			best = other
			best_distance = d
	if best == null or not _can_see(eye, best, p):
		return null
	return best


## Zeigt dieser Agent eine WAFFE? Gezogen UND als Waffe erkennbar – seit 2026-09-26 auch Persuadertron und Clone
## Shield (bystanders.looks_like_weapon): Wer so ein Gerät offen trägt, wird verwarnt wie mit einer Uzi. Die Aufträge
## ziehen es deshalb erst auf den letzten Metern (persuade_orders.DRAW_AT).
static func _shows_weapon(agent) -> bool:
	return agent.weapon_drawn and Bystanders.looks_like_weapon(agent.weapon_name)


## SICHTKEGEL: Weiß dieser Kämpfer schon vom Trupp – hat er einen Agenten oder Gefolgsmann im Ziel oder im Groll (beschossen,
## Jagdtrupp einer Zentrale, Zugriff der Polizei, ALARM einer Mission)? Dann sucht er rundum nach ALLEN Agenten, nicht nur
## nach dem, der ihn gereizt hat. Der Groll ist meist leer – die Schleife kostet so gut wie nichts.
func _aware_of_squad(f: Fighter) -> bool:
	if f.target != null and _is_squad_member(f.target):
		return true
	for attacker in f.provoked.keys():  # .keys(): freigegebene Schlüssel derselben Adresse machen 'for in dict' endlos
		if _is_squad_member(attacker):
			return true
	return false


## Wie steht dieser Kämpfer zu einem Agenten im Abstand d?
## Multiplayer Stufe 0 (2026-11-17): side_faction = Fraktion des Trupps dieses Agenten (Squads.faction_of); "" = PlayerFaction.current
## (bitgleich mit dem Bisherigen, für Spieler 1 liefert faction_of genau das).
func _attitude(f: Fighter, agent, d: float, side_faction := "") -> Attitude:
	if f.provoked.has(agent):
		return Attitude.ATTACK
	# FEIND EINER MISSION (mission_runner.gd, Merkmal "mission_hostile" = Alarmradius in Metern): greift den Trupp an,
	# sobald er ihn in diesem Umkreis sieht – gleich wie auffällig er ist und ob er getarnt ist. Ein einmal
	# angefangenes Gefecht verfolgt er so weit, wie er sieht.
	# TARNUNG (Nutzer 2026-10-06): Einen Agenten im Körper der EIGENEN Fraktion (oder Rolle) hält die Wache für einen der
	# Ihren (fooled_by) – dann gelten die Regeln unten (getarnt: erst bei HÖCHSTER FAHNDUNG). Wer gereizt ist, sieht oben durch.
	var alert := _mission_alert(f.person)
	if alert > 0.0 and d <= (maxf(alert, SIGHT_RANGE) if f.target == agent else alert) and not fooled_by(f.person, agent):
		return Attitude.ATTACK
	var stage: int = _notoriety.stage(agent)
	# SPIELERFRAKTION (nicht EuroCorp – dort überspringt ein einziger Vergleich den Block): NACH Reizung und Missionsalarm,
	# damit ein Verbündeter, den man anschießt, oder eine Figur, die der Autor feindlich gesetzt hat, trotzdem angreift;
	# VOR Tarnung und Fahndungsstufe, weil die Seite mehr zählt als die Stufe.
	var side: String = side_faction if side_faction != "" else PlayerFaction.current
	if side != PlayerFaction.EUROCORP:
		if _side_ally(f.person, side):
			if stage < 3:
				return Attitude.NONE   # die eigenen Leute – erst bei HÖCHSTER FAHNDUNG (unten) nicht mehr
		elif _side_enemy(f.person, side):
			if agent.disguise_time > 0.0 and stage < 3:
				return Attitude.NONE   # den Agenten im fremden Körper erkennt auch der Feind nicht
			if d <= (SIGHT_RANGE if f.target == agent else ALERT_RANGE):
				return Attitude.ATTACK   # wie die Punks gegen jeden Agenten – nur schon ohne jede Fahndung
	if agent.disguise_time > 0.0 and stage < 3:
		return Attitude.NONE
	if stage >= 3:
		return Attitude.ATTACK
	# einmal im Gefecht: verfolgen, solange er sichtbar ist; sonst erst angreifen, wenn er nah ist
	var near: bool = d <= (SIGHT_RANGE if f.target == agent else ALERT_RANGE)
	match f.person.role:
		Config.ROLE_POLICE:
			if stage >= 2:
				return Attitude.ATTACK
			if stage == 1 and _shows_weapon(agent) and d <= WARN_RANGE:
				return Attitude.WARN
		Config.ROLE_PUNK:
			if stage >= 1 and near:
				return Attitude.ATTACK
			if _shows_weapon(agent) and (d <= GANG_RANGE or f.target == agent):
				return Attitude.ATTACK
		Config.ROLE_RIVAL_AGENT:
			if stage >= 1 and near:
				return Attitude.ATTACK
		_:
			if stage >= 2 and near:
				return Attitude.ATTACK
	return Attitude.NONE


## Gefolgsmann: nächster sichtbarer Gegner des Trupps (_squad_enemies, Regeln a-d) oder wer ihn getroffen hat (e,
## provoked) – an der Leine seines Agenten. Der angefangene Gegner zählt halb so weit weg (kein Zielspringen) und
## darf bis LEASH_BREAK statt LEASH_RANGE vom Agenten weg sein. Sichtstrahlen nur für die ENEMY_CANDIDATES
## Nächsten: Bisher ging an JEDEN Kandidaten einer, bei zehn Gefolgsleuten und zwanzig Kämpfern alle 0,25 s.
## defend_only: Leine gerissen (_choose_target) – nur Notwehr (a, e), und die Leine liegt um ihn selbst.
func _enemy_of_squad(f: Fighter, eye: Vector3, defend_only := false):
	var p = f.person
	var leader_at: Vector3 = p.global_position if defend_only else _leash_center(p)
	var near: Array = []   # [Abstand, Figur], aufsteigend
	# Mit weggesteckter Waffe des Agenten nur Notwehr: Regel (a) – wer gerade einen von uns angreift – und unten (e).
	# Aus eigenem Antrieb (b)-(d) greift das Gefolge nur an, solange sein Agent die Waffe gezogen hat. Sonst risse
	# ein Gefolgsmann den Trupp in ein Gefecht, obwohl der Spieler gerade unauffällig durch die Stadt geht.
	var proactive := not defend_only and _leader_drawn(p)
	# AGGRESSIONS-REGLER (Nutzer 2026-11-10: „gefolge übernimmt die agressivität“): Die Stellung SEINES Agenten gilt auch für ihn.
	# Mitte = wie bisher. Links (DEFENSIVE): nur wer den Trupp angreift (a: Ziel ist ein Agent oder Gefolgsmann – Nutzer 2026-11-11:
	# „wenn ganz defensiv soll die agents alle attackieren was sie angreift“) oder ihn getroffen hat (e, unten). Ganz rechts
	# (AGGRESSIVE) mit gezogener Waffe: dazu JEDER in Reichweite (Nutzer 2026-11-11: „bei aggression alle in reichweite angreifen“ –
	# Config.STANCE_ALL_EVERYONE: wache Figuren, bewaffnet oder nicht, auch Zivilisten und Missionsfiguren; false = nur die
	# Bewaffneten der Stadtfehden aus _roster). Nie Verbündete der Spielerseite, nie Schutzbefohlene der Mission (Bekehren/Begleiten).
	# Die Leine wächst mit (_leash_range).
	var stance := _leader_stance(p)
	if stance <= -Config.STANCE_NEUTRAL:
		for other in _squad_enemies:
			if _attacks_squad(other):
				_consider_enemy(f, other, leader_at, near)
	else:
		for other in _squad_enemies:
			if proactive or _attacks_squad(other):
				_consider_enemy(f, other, leader_at, near)
		if proactive and stance >= Config.STANCE_ALL_ARMED:
			var everyone: bool = Config.STANCE_ALL_EVERYONE and _crowd != null
			var brain = _combat.get("stance") if _combat != null else null
			var side := Squads.faction_of(p)   # Multiplayer Stufe 0: Verbündete der Fraktion SEINES Trupps (Spieler 1 = current)
			for other in (_crowd.awake if everyone else _roster):
				if other.is_down or other.displaced or _side_ally(other, side):
					continue
				if everyone and brain != null and bool(brain._protected_person(other)):
					continue
				_consider_enemy(f, other, leader_at, near)
	if f.react <= 0.0:   # sonst dreht er sich noch um und sucht den Schützen (REACT_TIME)
		for attacker in f.provoked.keys():
			if not is_instance_valid(attacker) or (_is_squad_member(attacker) and not _foe(p, attacker)) \
					or _machines.has(attacker):
				continue   # Maschinen bekämpft das Gefolge nicht (nur Passanten, _machine_attacked); Versus V5: feindliche Agenten ja
			_consider_enemy(f, attacker, leader_at, near, true)
	for entry: Array in near:
		if _can_see(eye, entry[1], p):
			return entry[1]
	return null


## Kandidat für _enemy_of_squad prüfen und nach Abstand einsortieren (höchstens ENEMY_CANDIDATES, keine Doppelten).
## Multiplayer Stufe 3 (2026-11-18, Versus V5): provoked = aus der Groll-Liste (wer ihn/einen Kameraden getroffen hat) – nur dann ist
## ein Gefolgsmann eines FEINDLICHEN Teams Kandidat (_foe; zurückschießen, nicht von selbst). Sonst nie Gefolge, wie bisher.
func _consider_enemy(f: Fighter, other, leader_at: Vector3, near: Array, provoked := false) -> void:
	if other == f.person or not _alive(other) \
			or (other.get("persuaded_by") != null and not (provoked and _foe(f.person, other))):
		return
	var at: Vector3 = _presence(other)
	var current: bool = other == f.target
	var leash := _leash_range(f.person)
	if at.distance_to(leader_at) > (leash + LEASH_BREAK - LEASH_RANGE if current else leash):
		return
	var d: float = f.person.global_position.distance_to(at)
	var sight := maxf(SIGHT_RANGE, float(f.person.get_meta(HQ_SIGHT))) if f.person.has_meta(HQ_SIGHT) else SIGHT_RANGE
	if d > sight:
		return
	if current:
		d *= NPC_TARGET_STICKY
	for entry: Array in near:
		if entry[1] == other:
			return
	var i := 0
	while i < near.size() and float(near[i][0]) <= d:
		i += 1
	if i >= ENEMY_CANDIDATES:
		return
	near.insert(i, [d, other])
	if near.size() > ENEMY_CANDIDATES:
		near.resize(ENEMY_CANDIDATES)


## GEFOLGE ZIEHT UND STECKT EIN WIE SEIN AGENT (Wunsch des Spielers): Hat der eigene Agent die Waffe gezogen, hält
## das Gefolge seine auch im Anschlag und greift nach eigenem Ermessen an (Regeln b-d). Steckt er sie weg, steckt
## das Gefolge ein (followers.gd spiegelt das jeden Takt) und wehrt sich nur noch (Regel a und Vergeltung e).
## Im Wagen zählt die Waffe nicht – das Gefolge wartet dann und verteidigt sich nur.
static func _leader_drawn(p) -> bool:
	if p.has_meta(HQ_GUARD):
		return true   # HQ-Wache: immer im Dienst (siehe HQ_GUARD)
	var leader = p.persuaded_by
	return _alive(leader) and leader.get("weapon_drawn") == true and leader.get("in_vehicle") == null


## Greift dieser Kämpfer gerade einen Agenten oder Gefolgsmann an? (Regel a – auch mit weggesteckter Waffe Gegner)
func _attacks_squad(other) -> bool:
	var fo: Fighter = _fighters.get(other)
	return fo != null and fo.target != null and _is_squad_member(fo.target)


## Mitte der Leine eines Gefolgsmanns: sein Agent. Sitzt der im Wagen, wartet das Gefolge dort, wo es steht
## (followers.gd) – dann ist es selbst die Mitte und wehrt sich wenigstens in seiner Umgebung, statt an einem
## davonfahrenden Auto zu hängen und nie zurückzuschießen. Vector3.INF: kein lebender Agent (gleich frei).
static func _leash_center(p) -> Vector3:
	if p.has_meta(HQ_POST):
		return p.get_meta(HQ_POST)   # HQ-Wache: angeleint an ihren Posten (siehe HQ_GUARD)
	var leader = p.persuaded_by
	if not _alive(leader):
		return Vector3.INF
	if leader.get("in_vehicle") != null:
		var here: Vector3 = p.global_position
		return here
	return _presence(leader)


## Leinenweite eines Gefolgsmanns: LEASH_RANGE, bei einer HQ-Wache ihre eigene (HQ_LEASH)
static func _leash_range(p) -> float:
	if p.has_meta(HQ_LEASH):
		return float(p.get_meta(HQ_LEASH))
	# AGGRESSIONS-REGLER: Die Leine folgt der Stellung seines Agenten – links enger (bis STANCE_FOLLOWER_LEASH.x), rechts weiter
	var s := _leader_stance(p)
	if s <= -Config.STANCE_NEUTRAL:
		return lerpf(LEASH_RANGE, Config.STANCE_FOLLOWER_LEASH.x, inverse_lerp(Config.STANCE_NEUTRAL, 1.0, -s))
	if s >= Config.STANCE_NEUTRAL:
		return lerpf(LEASH_RANGE, Config.STANCE_FOLLOWER_LEASH.y, inverse_lerp(Config.STANCE_NEUTRAL, 1.0, s))
	return LEASH_RANGE


## AGGRESSIONS-REGLER: Stellung des Agenten, dem dieser Gefolgsmann folgt (agent.stance, -1..+1); 0 ohne Agenten und für HQ-Wachen
## (die folgen niemandem).
static func _leader_stance(p) -> float:
	if p.has_meta(HQ_GUARD):
		return 0.0
	var leader = p.get("persuaded_by")
	if leader == null or not is_instance_valid(leader):
		return 0.0
	var s = leader.get("stance")
	return 0.0 if s == null else float(s)


## Ab hier reißt die Leine (LEASH_BREAK, bei einer HQ-Wache um denselben Rand weiter als ihre Leine)
static func _leash_break(p) -> float:
	return _leash_range(p) + LEASH_BREAK - LEASH_RANGE


## Würde der Schuss eines Gefolgsmanns die eigenen Leute mit erwischen? Rakete und Graviton: ein Agent oder
## Gefolgsmann im Wirkungsradius um den Zielpunkt; Flammenwerfer: im Kegel. Direkt in der Schussbahn fängt
## _clear_shot ab. Die Rakete ist der eigentliche Grund (ihre Explosion trifft jeden, combat._blast). Das Schwarze
## Loch der Graviton Gun reißt seit 2026-09-25 ebenfalls JEDEN hinein, auch die eigenen Agenten – als Sperrzone gilt
## der halbe Sog-Radius (9 m). Die Flamme verschont die eigene Seite zwar (combat.is_squad_side), aber ein Agent
## mitten im Flammenstrahl sieht aus wie Eigenbeschuss – also auch dort Feuer halten.
## Die Elektronenkeule eines GEFOLGSMANNS springt nie auf die eigene Seite (combat._chain_next) – nur ihr WASSER-Strom ginge in den
## Trupp, siehe _mace_water_endangers (dort hält er Feuer).
## Seit der Spielerfraktion fragen auch VERBÜNDETE hier (_spares_squad). Für sie gilt die Flamme nicht als schonend (combat
## verschont nur die eigene Seite des Schützen), und ihre Keule springt auf JEDEN – siehe _mace_chain_endangers.
## Kostet je Bild ein paar Abstände (vier Agenten, höchstens zehn Gefolgsleute) – nur für Gefolgsleute mit einer
## dieser Waffen, während sie feuern wollen.
func _endangers_squad(f: Fighter, muzzle: Vector3, aim: Vector3) -> bool:
	var kind: String = f.stats["kind"]
	if kind == "mace":
		if f.person.persuaded_by == null and _mace_chain_endangers(f, aim):
			return true   # Verbündeter (kein Gefolgsmann): sein Blitz spränge in den Trupp
		return _mace_water_endangers(f, aim)
	var radius := 0.0
	match kind:
		"rocket":
			radius = float(f.stats.get("radius", 3.0)) + SPLASH_MARGIN
		"graviton":
			radius = maxf(float(f.stats.get("radius", 3.0)), float(f.stats.get("pull", 0.0)) * 0.5) + SPLASH_MARGIN
		"flame":
			pass
		_:
			return false
	var multi := Squads.is_multi()   # Multiplayer Stufe 0: nur bei mehreren Trupps fragt _protects, wen er schont
	for agent in Squads.all_agents():
		if agent.is_dead or agent.in_vehicle != null:
			continue
		if multi and not _protects(f, agent):
			continue
		if _in_splash(f, kind, radius, muzzle, aim, agent.global_position):
			return true
	if followers != null:
		for other in followers.list():
			if multi and not _protects(f, other):
				continue
			if other != f.person and _in_splash(f, kind, radius, muzzle, aim, other.global_position):
				return true
	return false


## Die Elektronenkeule eines Gefolgsmanns springt nie auf die eigene Seite, aber das WASSER leitet ihren Blitz (combat._mace_water): Zielt ein
## Gefolgsmann ins Wasser (oder auf jemanden darin) und steht ein Agent oder Gefolgsmann im selben Wasser in Reichweite des
## Stroms, hält er das Feuer.
func _mace_water_endangers(f: Fighter, aim: Vector3) -> bool:
	var spot: Vector3 = aim
	if f.target != null and is_instance_valid(f.target):
		spot = f.target.global_position
	if not _combat._in_water(spot):
		return false
	var radius := float(f.stats.get("water_radius", 20.0))
	var mates: Array = []
	var multi := Squads.is_multi()   # Multiplayer Stufe 0: nur bei mehreren Trupps fragt _protects, wen er schont
	for agent in Squads.all_agents():
		if not agent.is_dead and agent.in_vehicle == null:
			if multi and not _protects(f, agent):
				continue
			mates.append(agent)
	if followers != null:
		for other in followers.list():
			if other != f.person:
				if multi and not _protects(f, other):
					continue
				mates.append(other)
	for mate in mates:
		var feet: Vector3 = mate.global_position
		if Vector2(feet.x - spot.x, feet.z - spot.z).length() <= radius and _combat._in_water(feet):
			return true
	return false


## Die Keule eines VERBÜNDETEN ist für combat.gd eine gewöhnliche NPC-Keule: Ihr Blitz springt vom Getroffenen zur nächsten Figur,
## Agenten eingeschlossen (combat._chain_next, mit Config.FRIENDLY_FIRE sogar auf jeden). Steht ein Agent oder Gefolgsmann so nah
## am Ziel, dass ihn schon der erste Sprung erreichen kann (Sprungweite bei voller Ladung), hält er das Feuer. Weitere Sprünge
## über Dritte bleiben ungeprüft – das wäre je Bild eine Suche über die ganze Menge, und wer so weit weg steht, bekommt nach
## drei Sprüngen nur noch einen Bruchteil ab.
func _mace_chain_endangers(f: Fighter, aim: Vector3) -> bool:
	var spot: Vector3 = aim
	if f.target != null and is_instance_valid(f.target):
		spot = f.target.global_position
	var radius := float(f.stats.get("chain_range", 5.0)) * 1.5 + SPLASH_MARGIN
	var multi := Squads.is_multi()   # Multiplayer Stufe 0: nur bei mehreren Trupps fragt _protects, wen er schont
	for agent in Squads.all_agents():
		if agent.is_dead or agent.in_vehicle != null:
			continue
		if multi and not _protects(f, agent):
			continue
		var feet: Vector3 = agent.global_position
		if Vector2(feet.x - spot.x, feet.z - spot.z).length() <= radius:
			return true
	if followers != null:
		for other in followers.list():
			if multi and not _protects(f, other):
				continue
			var at: Vector3 = other.global_position
			if Vector2(at.x - spot.x, at.z - spot.z).length() <= radius:
				return true
	return false


static func _in_splash(f: Fighter, kind: String, radius: float, muzzle: Vector3, aim: Vector3, feet: Vector3) -> bool:
	var body := feet + Vector3.UP * 1.0
	if kind != "flame":
		return body.distance_to(aim) <= radius
	var dir := aim - muzzle
	if dir.length_squared() < 0.0001:
		return false
	dir = dir.normalized()
	var to := body - muzzle
	var along := to.dot(dir)
	var reach := float(f.stats.get("range", 8.0)) + FLAME_MARGIN
	if along <= 0.0 or along > reach:
		return false
	var cone := tan(deg_to_rad(float(f.stats.get("spread", 18.0))))
	return (to - dir * along).length() <= along * cone + FLAME_MARGIN


func _acquire(f: Fighter, target) -> void:
	var p = f.person
	var first: bool = f.target == null
	f.target = target
	p.in_combat = true
	p.hands_up = false
	if not _stationary(p):
		p.hold_still = false   # ein Posten am Fenster oder auf dem Dach bleibt stehen, auch im Gefecht
	p.facing_override = true
	f.burst = 0.0
	f.pause = randf_range(0.2, 0.5)
	# Mit npc_tactics gestreut statt 0: Ein gemeinsam gereizter Trupp suchte sonst im selben Bild seinen Weg
	f.repath = randf() * 0.4 if _tactics != null else 0.0
	f.push_back = 0.0
	if _tactics != null:
		_tactics.begin(f)   # Band, Lehre, Leine, gestreute Takte
	if not p.weapon_drawn:
		p.set_weapon_drawn(true)
		f.draw_timer = randf_range(DRAW_TIME.x, DRAW_TIME.y)
		_sfx.play_file_at(Config.SFX_WEAPON_DRAW_PATH, p.global_position, 0.1, -6.0)
	if first and p.role == Config.ROLE_POLICE and p.persuaded_by == null:   # ein bekehrter Beamter ruft nicht mehr
		_sfx.play_police_at(p.global_position)
	if first and target.has_method("set_disguised") and not _heat_off():   # PAKET BTS (2026-11-24), M2: ohne Fahndung keine Meldung
		engaged.emit(p, target)
	# Bei JEDER Zielaufnahme eines getarnten Agenten (nicht nur der ersten): Die Klon-Fraktion kommt ihm zu Hilfe.
	# Ungetarnt kostet das einen Vergleich, keine Zufallszahl.
	if _is_agent(target) and float(target.disguise_time) > 0.0:
		_rally_for_disguise(target, p)


## HILFE DER KLON-FRAKTION (Nutzer 2026-10-06: „Ich bin als Zelot getarnt und beschieße jemanden, der mich dann verfolgt.
## Zeloten in der Nähe kommen MIR zu Hilfe.“). Bewaffnete der Fraktion, als die der Agent getarnt ist, in PROVOKE_ALLY_RANGE
## um ihn werden gegen den Verfolger gereizt – der Zweig für gereizte Angreifer in _choose_target lässt sie dann angreifen.
## Nichts geschieht bei HÖCHSTER FAHNDUNG (dann erkennt ihn jeder) und wenn der Verfolger selbst zur Klon-Fraktion oder
## -Rolle gehört: Dann hat der Agent einen der Ihren beschossen, und sie stehen auf der Seite des Opfers. Ausgenommen sind
## Gefolgsleute, wer selbst gegen den Agenten gereizt ist, ruhende Wachen und wer mit dem Verfolger auf einer Seite steht
## (Fraktion, Bund, Missionsseite). Je Paar Agent/Verfolger höchstens alle RETALIATE_REPEAT_MS.
func _rally_for_disguise(agent, pursuer) -> void:
	if pursuer == null or not is_instance_valid(pursuer) or pursuer.get("persuaded_by") != null:
		return
	var clone_role := String(agent.get("clone_role"))
	var faction: String = Config.FACTION_OF_ROLE.get(clone_role, "")
	if faction == "":
		return
	if _notoriety != null and _notoriety.stage(agent) >= 3:
		return
	if _faction_of(pursuer) == faction or str(pursuer.get("role")) == clone_role:
		return
	var pair := ["rally", agent.get_instance_id(), pursuer.get_instance_id()]
	var now: int = Time.get_ticks_msec()
	if now - int(_retaliate_ms.get(pair, -100000)) < RETALIATE_REPEAT_MS:
		return
	_retaliate_ms[pair] = now
	var at: Vector3 = _presence(agent)
	for person in _crowd.awake:
		if person == pursuer or person.weapon_name == "" or person.is_dead or person.persuaded_by != null:
			continue
		if person.process_mode == Node.PROCESS_MODE_DISABLED:
			continue  # ruhende Wache einer Zentrale (faction_squads.gd)
		if _faction_of(person) != faction:
			continue
		if person.global_position.distance_to(at) > PROVOKE_ALLY_RANGE:
			continue
		var helper: Fighter = _fighters.get(person)
		if helper != null and helper.provoked.has(agent):
			continue  # selbst gegen den Agenten gereizt: hilft ihm nicht
		if _allied(person, pursuer):
			continue
		_provoke(person, pursuer)


## Im Gefecht: auf Schussweite herangehen, zielen, in Feuerstößen schießen.
func _engage(f: Fighter, delta: float) -> void:
	var p = f.person
	var target = f.target
	if not _target_alive(target):
		# JAGD+LEBEN (2026-11-24), K5 – GILT ÜBERALL (Story, Stadt, Versus, ONSLAUGHT): Ziel tot oder in der Aufzugskabine
		# (displaced). Bisher wurde hier nur f.target gelöscht: in_combat blieb stehen, und die Figur galt für Missionslauf
		# (mission_runner._busy), Director und Stadt für immer als „im Gefecht“ – sie stand geparkt da. Jetzt gleich neu wählen
		# (_choose_target wie bisher im nächsten Takt: nächstes sichtbares Ziel als neue Zielaufnahme – Polizeiton, engaged –, die
		# Waffe bleibt dabei gezogen; ebenso eine Warnung der Polizei). Gibt es nichts mehr, endet das Gefecht über _disengage
		# (in_combat aus, Taktik aus, zurück an Missionslauf/Stadt/Director – derselbe Weg wie nach LOSE_TIME: Wachen gehen auf
		# ihren Posten, Streifen weiter, Passanten bummeln, Gefolge in die Reihe).
		_cease_fire(f)
		f.target = null
		f.think = THINK_INTERVAL
		_choose_target(f)
		if f.target == null and f.warn_agent == null:
			_disengage(f)
		return
	# MASCHINE (Drohne, Spinne, Streifenwagen): Ziel ist ihr Rumpf (_machine_point), behandelt wie ein Wagen – kein Brust-
	# oder Kopfzuschlag, gelaufen wird zur Stelle darunter, und MAX_UP_ANGLE hält ihn waagerecht auf Abstand (_stand_off).
	# Getroffen wird über denselben Weg wie bei den Agenten: combat._trace -> drones.damage / spiders.damage / _damage_car.
	var machine: bool = _machines.has(target)
	var visible := f.unseen <= 0.0
	# JAGD+LEBEN (2026-11-24), K6: Eine Wellenfigur (ons_wave, Horde) WEISS, wo ihr Ziel ist – auch außer Sicht läuft sie zur echten
	# Lage statt bis LOSE_TIME zum zuletzt gesehenen Ort. Geschossen wird weiter nur auf Sicht (ready verlangt visible).
	var knows: bool = visible or (p.has_meta("ons_wave") and p.persuaded_by == null)
	var goal: Vector3 = f.last_seen
	if knows:
		goal = _machine_point(target) if machine else _presence(target)
	# IM WAGEN (Auto oder Flugwagen) ist der Wagen das Ziel: goal ist schon seine Mitte (presence_point), also
	# ohne Brust- oder Kopfzuschlag – der Trefferkörper des Wagens in combat._trace sitzt 0,4 m über dem Knoten.
	# Die Kugeln treffen das Blech, vehicle_control._pass_damage reicht einen Teil an die Insassen weiter.
	var in_car: bool = machine or (_riding(target) if knows else f.seen_riding)
	var muzzle: Vector3 = p.muzzle_position(f.stats.get("muzzle", 0.3))
	# Steht das Ziel oben (Fenster, Dach), wird auf den Kopf gezielt: Auf Brusthöhe schlüge der Schuss von
	# unten in der Brüstung ein, und der Posten da oben bliebe unangreifbar.
	var high: bool = goal.y - muzzle.y > HIGH_TARGET
	var lift := 0.0
	if not in_car:
		lift = 0.4 if visible and target.is_down else (HIGH_AIM if high else 1.0)
	var aim_point: Vector3 = goal + Vector3.UP * lift
	# Laufziel am BODEN: Unter einem Flugwagen liegt goal 25 m hoch, und closest_point rastete darauf womöglich
	# auf einem Dach ein. Gelaufen wird zur Stelle darunter (_firing_spot hält trotzdem den Abstand, den der
	# Winkel nach oben verlangt – stand_off rechnet mit der echten Höhe).
	var walk_goal: Vector3 = goal
	if in_car:
		walk_goal = Vector3(goal.x, 0.0 if not Terrain.active else Terrain.ground_at(goal.x, goal.z), goal.z)
	p.facing_override = true
	# Beim Rennen (npc_tactics: Seitensprung, Deckung, Ausweichen) halb in die Laufrichtung gedreht, sonst aufs Ziel
	p.face_point = aim_point if _tactics == null else _tactics.face_point(f, aim_point)
	var flat := _flat_distance(p.global_position, goal)     # zum LAUFEN zählt nur der Weg am Boden
	var d := muzzle.distance_to(aim_point)                  # zum SCHIESSEN der echte Abstand samt Höhe
	var reach := WeaponStats.range_with_height(f.stats, muzzle, aim_point)
	# Ziel über dem Schützen: so viel waagerechten Abstand braucht er, um überhaupt hinaufzielen zu können
	var stand_off := _stand_off(muzzle, aim_point)
	# MASCHINE mit Rakete oder Graviton: Die Ladung geht am Rumpf hoch – eine Drohne kreist tief über ihren eigenen Leuten.
	# Er hält waagerecht mindestens den Wirkungsradius Abstand (wie _endangers_squad, Graviton: halber Sog), sonst trifft
	# er sich und die Kameraden darunter; zu nah schießt er nicht (ready verlangt flat >= stand_off) und weicht zurück.
	if machine:
		match String(f.stats["kind"]):
			"rocket":
				stand_off = maxf(stand_off, float(f.stats.get("radius", 3.0)) + SPLASH_MARGIN)
			"graviton":
				stand_off = maxf(stand_off, maxf(float(f.stats.get("radius", 3.0)), float(f.stats.get("pull", 0.0)) * 0.5) + SPLASH_MARGIN)

	# Ein Posten OBEN (Fenster, Dach) läuft einem Ziel auf der Straße nicht hinterher: Sein Weg dorthin ginge
	# über den Fahrstuhl, und die Navigation der Etage kennt keinen Punkt auf der Straße – er liefe gegen die
	# eigene Wand. Er bleibt stehen und schießt, sobald es reicht. Erkannt wird das über die Etagenabfrage der
	# Innenräume; wer Wachen oben hinstellt, muss sie dort anmelden (interiors.watch_extra).
	var posted: bool = _stationary(p) or (goal.y < p.global_position.y - HIGH_TARGET and _exposed_high(p))

	# Bewegung: heran bis auf Schussweite, dann stehen bleiben – bei einem Ziel über sich aber nur bis an
	# den Schusswinkel heran, sonst klebt der Kämpfer an der Hauswand und sieht nichts mehr.
	# STELLUNGSWECHSEL: Wer weder Posten noch Stürmer einer fremden Etage ist, den führt npc_tactics je Bild (tick). Gibt
	# es false zurück (drinnen, Etage, Dach, kontrolliert, im Wagen), gilt der alte Takt – angehalten wird dann mit park
	# (keine Wegsuche) statt mit move_to(eigene Stelle).
	f.repath -= delta
	var raid: bool = not machine and _led_by_raid(p, target)
	var steered := false
	if _tactics != null and not posted and not raid:
		steered = _tactics.tick(f, walk_goal, aim_point, visible, d, reach, stand_off + f.push_back, machine, in_car, delta)
	if not steered and f.repath <= 0.0:
		f.repath = 0.6
		if raid:
			# Sturmtrupp: den Weg zur Tür, zum Aufzug und hinauf bestimmt police_response.gd (geparkt bliebe er stehen)
			if _tactics != null:
				_tactics.release(f)
		elif posted:
			p.speed_factor = 1.0
			if _tactics != null:
				_tactics.halt(f)
			else:
				p.move_to(p.global_position)
		elif not visible or d > reach * 0.8 or flat < stand_off + f.push_back:
			p.speed_factor = _approach_speed(p)
			p.move_to(_walk_point(p, _firing_spot(p.global_position, walk_goal, stand_off + f.push_back)))
		else:
			p.speed_factor = 1.0
			if _tactics != null:
				_tactics.halt(f)
			else:
				p.move_to(p.global_position)

	# Schießen: gezogen, in Reichweite, im Schusswinkel, zum Ziel gedreht – in Feuerstößen. Nicht beim Rennen und nicht im
	# Versteck (npc_tactics.holds_fire); im Gehen (Seitschritt, rückwärts, vorrücken) schon – mit der Gehstreuung.
	f.draw_timer -= delta
	var ready: bool = visible and d <= reach and flat >= stand_off and f.draw_timer <= 0.0 and _facing(p, aim_point)
	if ready and _tactics != null and _tactics.holds_fire(f):
		ready = false
	if not ready:
		_cease_fire(f)
		return
	if f.burst <= 0.0:
		f.pause -= delta
		if f.pause > 0.0:
			_cease_fire(f)
			return
		if not _clear_shot(f, aim_point, d):
			# Auf ein Ziel über ihm: Steht etwas im Weg, obwohl er im Winkel steht, ist es die Brüstung –
			# dann noch einen Schritt weiter zurück, bis er darüber hinwegsieht.
			if stand_off > 0.0:
				f.push_back = minf(f.push_back + PUSH_BACK_STEP, PUSH_BACK_MAX)
			f.pause = 0.4
			f.repath = 0.0
			if _tactics != null:
				_tactics.on_blocked(f)   # zur Seite treten (oder aus der eigenen Deckung weiter hervor) statt zu warten
			_cease_fire(f)
			return
		f.push_back = 0.0  # freie Bahn: der zusätzliche Abstand war nicht nötig
		f.burst = randf_range(BURST_TIME.x, BURST_TIME.y)
		# Eine Waffe mit Ladung (Pulslaser, Electron Mace): Er entscheidet selbst, ob dieser Stoß Schnellfeuer wird oder ein
		# aufgeladener Schuss. Dann dauert der "Stoß" so lange wie das Laden und endet mit dem Loslassen (siehe unten).
		f.charge_goal = _combat.choose_charge(f.stats, d, reach, in_car, f.temper)
		if f.charge_goal > 0.0:
			f.burst = f.charge_goal * float(f.stats["charge"]["time"])
		f.gun.fired_this_press = false
		var error := d * AIM_ERROR * (FOLLOWER_AIM_FACTOR if p.persuaded_by != null and not p.has_meta(HQ_GUARD) else 1.0)
		f.aim_offset = Vector3(randf_range(-error, error), randf_range(-error, error) * 0.5, randf_range(-error, error))
		if _tactics != null:
			_tactics.on_burst_start(f, d)   # mit diesem Stoß gehen (seitlich, rückwärts, vor)?
	f.burst -= delta
	if f.burst <= 0.0:
		f.pause = randf_range(BURST_PAUSE.x, BURST_PAUSE.y)
		if _tactics != null:
			_tactics.on_burst_end(f)   # Pause nach Lehre, Ortswechsel, zurück ins Versteck
	if (p.persuaded_by != null or _spares_any_side(f)) and _endangers_squad(f, muzzle, aim_point + f.aim_offset):
		# Flächenwaffe, und ein Agent oder Gefolgsmann steht mit drin: Feuer halten, gleich noch einmal schauen
		# (Gefolgsleute und Verbündete der Spielerfraktion)
		f.burst = 0.0
		f.pause = 0.4
		_cease_fire(f)
		return
	if f.charge_goal > 0.0:
		# LADESTOSS: laden, solange der Stoß läuft; wenn er endet, lässt er los (EIN dicker Schuss) und macht Pause
		var released := f.burst <= 0.0
		_combat.npc_charge(f.gun, f.stats, aim_point + f.aim_offset, delta, not released)
		if released:
			f.charge_goal = 0.0
		return
	_combat._update_firing(f.gun, f.stats, aim_point + f.aim_offset, delta)


## Wohin der Kämpfer läuft: normalerweise zum Ziel. Steht das Ziel über ihm, hält er waagerecht Abstand –
## von direkt unter der Fassade bekommt er es nie vor den Lauf (MAX_UP_ANGLE). Der Platz liegt auf der Seite,
## auf der er ohnehin schon steht; steht er genau darunter, tritt er in irgendeine Richtung heraus.
static func _firing_spot(from: Vector3, goal: Vector3, stand_off: float) -> Vector3:
	if stand_off <= 0.0:
		return goal
	var away := Vector3(from.x - goal.x, 0.0, from.z - goal.z)
	away = away.normalized() if away.length() > 0.5 else Vector3.RIGHT
	var spot := Vector3(goal.x, from.y, goal.z) + away * stand_off
	if Terrain.active:
		# am Hang: die eigene Höhe um den Höhenunterschied des Bodens versetzt, sonst rastete closest_point den Platz
		# im Raum ein – womöglich auf der Straße unter dem Hang
		spot.y += Terrain.ground_at(spot.x, spot.z) - Terrain.ground_at(from.x, from.z)
	return spot


## JAGD+LEBEN (2026-11-24), K3: Tempo beim Herangehen auf dem alten Weg (drinnen, Etage, Ausgenommene) – Wellenfiguren (ons_wave)
## im Lauf wie npc_tactics (HORDE_SPEED), alle anderen wie bisher COMBAT_SPEED.
static func _approach_speed(p) -> float:
	if p.has_meta("ons_wave") and p.get("persuaded_by") == null:
		return NpcTactics.HORDE_SPEED
	return COMBAT_SPEED


## Laufziel auf der Karte, auf der der Kämpfer GERADE steht (wie faction_squads._snap_for). Oben in einem Haus
## rechnet sein NavigationAgent auf der Etagen-Karte; _navigation.closest_point kennt nur die Stadt-Karte und
## rastet auf den Erdgeschoss-Streifen darunter oder den Gehweg vor der Fassade ein – wo der Streifen fehlt
## (Aufzugsschacht, Wandabstand), lief ein Beamter im 1. OG zur Außenwand statt zum Gegner. Oben wird deshalb
## gar nicht eingerastet: move_to() setzt ohnehin die eigene Höhe. Auf der Straße bleibt alles wie bisher.
func _walk_point(p, point: Vector3) -> Vector3:
	# Gefolgsleute dürfen auf die Fahrbahn und in Häuser – der Wegsucher rastet selbst ein. Spart je Nachführen
	# ein closest_point (0,7 ms), und bis zu zehn Gefolgsleute führen im Gefecht alle 0,6 s nach.
	if p.persuaded_by != null:
		return point
	if interiors != null and int(interiors.floor_of(p)) > 0:
		return point
	# Liegt der Punkt schon auf dem Gehweg (Blockraster bzw. GroundIndex – ohne Abfrage), rastet der Wegsucher ihn ohnehin
	# auf die eigenen Ebenen ein: closest_point (0,7 ms) mit npc_tactics nur noch daneben (Fahrbahn, Hausgrundriss).
	if _tactics != null and NpcTactics.on_walkway(point):
		return point
	return _navigation.closest_point(point)


## Gehört der Kämpfer zu einem Sturmtrupp (police_response.gd setzt das Merkmal "storming") und steht sein Ziel
## NICHT auf derselben Etage desselben Hauses? Dann läuft er den Weg des Trupps und schießt nur, wenn er dabei
## freie Sicht hat. Ohne diese Regel zog ihn das Gefecht alle 0,6 s zurück unter das Fenster: Gemessen standen
## zwei Beamte 60 s lang 22–25 m vor dem Haus und feuerten ins 1. OG, statt hineinzugehen (_firing_spot hält
## wegen MAX_UP_ANGLE waagerecht Abstand zu jedem Ziel über dem Schützen).
## JAGD+LEBEN (2026-11-24), K7: Wellenfiguren (ons_wave) zählen wie Stürmer – bei anderem Haus oder anderer Etage führt der
## WaveDirector (Tür, Aufzug, Etage), das Gefecht zieht sie nicht vors Haus.
func _led_by_raid(p, target) -> bool:
	if interiors == null or not (p.has_meta("storming") or p.has_meta("ons_wave")) or p.persuaded_by != null:
		return false   # ein bekehrter Stürmer gehört zum Gefolge, nicht mehr zum Sturmtrupp
	return interiors.building_of(p) != interiors.building_of(target) \
		or int(interiors.floor_of(p)) != int(interiors.floor_of(target))


## Freie Schussbahn zum Ziel? Keine Wand dazwischen und kein Kamerad der eigenen Fraktion im Weg.
## d ist der echte Abstand zum Zielpunkt (mit Höhe) – mit dem waagerechten wäre der Prüfstrahl bei einem
## Ziel über dem Schützen nur einen Meter lang und jede Decke dazwischen bliebe unentdeckt.
func _clear_shot(f: Fighter, aim_point: Vector3, d: float) -> bool:
	if f.stats["kind"] in CombatScript.INDIRECT_KINDS or f.stats["kind"] == "explosive":
		return true
	# Genau von dort prüfen, wo auch geschossen wird: Ein Posten auf dem Dach lehnt sich über die Brüstung
	# (combat.lean_out). Ohne diese Zeile sähe er sein eigenes Deck als Hindernis und feuerte nie nach unten.
	var muzzle: Vector3 = _combat.lean_out(f.person, f.person.muzzle_position(f.stats.get("muzzle", 0.3)), aim_point)
	var hit: Dictionary = _combat._trace(muzzle, (aim_point - muzzle).normalized(), d + 1.0, f.person)
	if not hit["hit"] or hit["walker"] == f.target or hit["distance"] >= d - 0.6:
		return true
	# Ziel ist eine Maschine: Der Strahl trifft ihren Rumpf (Drohnenzylinder, Spinnenpanzer, Blech) ein Stück VOR dem
	# Zielpunkt in der Mitte – das ist der Treffer, kein Hindernis.
	if f.target != null and _machines.has(f.target) and _hits_machine(f.target, hit):
		return true
	var blocker = hit["walker"]
	# Wo die Prüfung hängen blieb – der Kamerad selbst oder der Trefferpunkt: npc_tactics tritt davon weg zur Seite (CLEAR)
	var stuck: Vector3 = hit["point"]
	f.blocked_by = blocker.global_position if blocker != null else stuck
	if blocker != null:
		if f.person.persuaded_by != null:
			# auf der Seite der Agenten: keine Kameraden treffen. Multiplayer Stufe 0 (2026-11-17): bei mehreren Trupps nur die
			# desselben Teams (Versus: durch fremde Agenten hindurch darf er) – mit einem Trupp die alte Frage.
			if Squads.is_multi():
				return not Squads.same_side(blocker, f.person)
			return not _is_squad_member(blocker)
		if _is_squad_member(blocker):
			# anderer Agent oder Gefolgsmann: ebenfalls ein Gegner – außer für einen Verbündeten der Spielerfraktion, der
			# gerade jemand anderen bekämpft: Der schießt nicht durch die Agenten hindurch (_spares_squad). Multiplayer Stufe 0:
			# verbündet mit der Fraktion des Trupps, zu dem der Kamerad in der Linie gehört.
			return not _spares_squad(f, Squads.faction_of(blocker))
		# nicht durch die eigenen Leute schießen – die Fraktion zählt, nicht nur die Rolle (Zeloten/Priester), und
		# seit dem Bund auch die Verbündeten (Polizei schießt nicht durch Soldaten und umgekehrt, _allied)
		return blocker.role != f.person.role and not _allied(blocker, f.person)
	# Eine MILITÄRSPINNE (spiders.gd) in der Linie – meist eines ihrer langen Beine: Wer nicht zur Miliz gehört, schießt
	# trotzdem (ein Treffer auf ihren Panzer schadet niemandem, den er schonen will). Milizsoldaten und dieselbe Seite einer
	# Mission halten das Feuer – sie brennten sonst ihrer eigenen Spinne Löcher in die Beine.
	var spider = hit.get("spider")
	if spider != null:
		return not _allied(spider.node, f.person)   # Bund: auch die Polizei brennt der Spinne keine Löcher in die Beine
	# EIGENE DECKUNG (npc_tactics): Der erste Treffer ist der Automat, Baum, Wagen oder die Hausecke, hinter der er steht –
	# nicht hineinschießen; on_blocked lässt ihn weiter hervortreten.
	if _tactics != null and _tactics.own_cover(f, hit):
		return false
	# BUND: Polizei und Miliz schießen nicht durch einen Streifenwagen hindurch – außer, ihr Ziel sitzt selbst darin.
	var car = hit["car"]
	if car != null and _armed_car(car) and _police_bloc(f.person) \
			and (f.target == null or not is_instance_valid(f.target) or f.target.get("in_vehicle") != car):
		return false
	# Autos und STRASSENOBJEKTE werden einfach mit durchlöchert, Wände und Strukturen nicht. Die Objekte
	# gehören seit dem Umbau dazu: Sie sind jedem Beschuss ausgesetzt und zerbrechen darunter. Ohne sie
	# stellte sich ein Kämpfer hinter einer Mülltonne tot – er hielt das Feuer ein, weil sein Prüfstrahl an
	# der Tonne hängen blieb, obwohl seine erste Salve sie weggeräumt hätte. Ebenso ein CERBERUS-TURM der Gegenseite
	# (sentries.gd, 2026-10-19 – _trace meldet nur Türme der anderen Seite): Er steht meist genau vor seinem Agenten, und
	# sonst träte jeder Gegner vor ihm nur noch zur Seite, statt auf ihn zu schießen.
	return hit["car"] != null or hit.get("prop") != null or hit.get("sentry") != null


## BUND für Streifenwagen und Drohnen (police_drones._fire_pulse): Steht ein Polizist oder Soldat der Stadt (keine
## Missionsfigur – dort setzt der Autor die Seiten) zwischen Mündung und Ziel? Dann wird nicht geschossen.
func bloc_in_line(shooter_node, muzzle: Vector3, aim: Vector3, target) -> bool:
	var d := muzzle.distance_to(aim)
	if d < 0.1:
		return false
	var hit: Dictionary = _combat._trace(muzzle, (aim - muzzle) / d, d + 1.0, shooter_node)
	if not hit["hit"] or float(hit["distance"]) >= d - 0.6:
		return false
	# EIGENE FAHRZEUGE: Ein Bulli zerschoss die Streife zwischen sich und dem Ziel (Review fahrzeug-gesamtbau, V4). Ein Polizeiwagen
	# bzw. eine Flugstreife in der Schusslinie sperrt den Schuss wie ein Beamter – außer es ist das Ziel selbst oder der eigene Wagen.
	var car = hit["car"]
	var police_car: bool = car != null and _traffic != null and _traffic.is_police_type(car.type_name)
	# geklaut (Agent am Steuer) ist er kein Polizeiwagen mehr und darf getroffen werden
	if police_car and car.driver == null and car != target and is_instance_valid(car.node) and car.node != shooter_node:
		return true
	var drone = hit["drone"]
	if drone != null and drone != target and drone.get("node") != shooter_node:
		return true   # Flugstreifen sind immer Polizei
	var blocker = hit["walker"]
	if blocker == null or blocker == target:
		return false
	return _police_bloc(blocker) and not _has_mission_team(blocker)


func _cease_fire(f: Fighter) -> void:
	f.burst = 0.0
	f.charge_goal = 0.0
	if f.gun.charging:
		_combat._charge_cancel(f.gun)   # halbe Ladung verfällt, die Leuchtkugel verschwindet
	if f.gun.firing:
		_combat._stop_firing(f.gun, f.stats)


## Kampf beenden: Waffe weg, weiter umherlaufen (Gefolgsleute folgen wieder).
func _disengage(f: Fighter) -> void:
	_cease_fire(f)
	_end_warning(f)
	f.target = null
	f.unseen = 0.0
	if _tactics != null:
		_tactics.end(f)   # Kampfschritt und Deckung vorbei; das move_to unten entparkt (Gefolge: followers.gd)
	var p = f.person
	if not is_instance_valid(p):
		return
	p.in_combat = false
	p.facing_override = false
	# Gefolgsleute NICHT auf Schritttempo zurück: Das blieb nach dem ersten Gefecht für immer so (nichts setzte
	# FOLLOW_SPEED wieder), und das Gefolge schlich mit 2,2 m/s hinter dem Trupp her. followers.gd setzt das
	# Tempo ohnehin jeden Takt – das hier ist nur der richtige Ausgangswert.
	var follower: bool = p.persuaded_by != null
	p.speed_factor = p.FOLLOW_SPEED if follower else 1.0
	if not p.is_dead:
		# Ein Stürmer steckt die Waffe nicht weg, nur weil er den Gegner hinter einer Wand verloren hat –
		# er ist mitten im Haus und sucht weiter (police_response.gd holt ihn im nächsten Takt ab).
		# Ein Gefolgsmann hält die Waffe danach so, wie sein Agent sie hält (siehe _leader_drawn).
		if follower:
			p.set_weapon_drawn(_leader_drawn(p))
		elif not p.has_meta("storming") and not p.has_meta("ons_wave"):
			p.set_weapon_drawn(false)   # JAGD+LEBEN (2026-11-24), K7: die Horde (ons_wave) jagt weiter, Waffe bleibt gezogen
		# Ein Gefolgsmann bekommt seinen Platz von followers.gd – eine Wegsuche zum eigenen Standpunkt wäre umsonst
		if not follower:
			p.move_to(p.global_position)  # angekommen -> sucht sich selbst ein neues Ziel


# ==============================================================================
#  WARNUNG DER POLIZEI
# ==============================================================================

func _start_warning(f: Fighter, agent) -> void:
	var p = f.person
	f.warn_agent = agent
	f.warn_timer = WARN_TIME
	p.in_combat = true
	p.hands_up = false
	if not _stationary(p):
		p.hold_still = false
	p.set_weapon_drawn(true)
	p.facing_override = true
	p.face_point = _presence(agent)
	p.move_to(p.global_position)
	_sfx.play_police_at(p.global_position)
	# Keine Sprechblase über dem Kopf mehr (Wunsch des Spielers): Die Warnung sind Polizei-Ton und
	# Banner (warning_given -> notoriety_banner).
	warning_given.emit(p, agent)


func _update_warning(f: Fighter, delta: float) -> void:
	var p = f.person
	var agent = f.warn_agent
	if not is_instance_valid(agent) or not agent.is_alive() or not _shows_weapon(agent) \
			or p.global_position.distance_to(_presence(agent)) > WARN_RANGE * 1.6:
		_end_warning(f)  # Waffe weggesteckt oder weg (auch: im Flugwagen davon): erledigt
		p.in_combat = false
		p.facing_override = false
		p.set_weapon_drawn(false)
		p.move_to(p.global_position)
		return
	p.face_point = _presence(agent)
	f.warn_timer -= delta
	if f.warn_timer <= 0.0:
		# Warnung ignoriert: fällt weiter auf, erneut warnen
		f.warn_timer = WARN_TIME
		# PAKET BTS (2026-11-24), B5-heat: Grund "warning" für notoriety.why_of (Betrag unverändert; bei ON_SHOT ohne eigene Tat gekappt)
		_notoriety.report(agent, EVENT_WARNING_IGNORED, agent.global_position, false, true, "warning")
		_sfx.play_police_at(p.global_position)
		warning_given.emit(p, agent)


func _end_warning(f: Fighter) -> void:
	if f.warn_agent != null:
		f.warn_cooldown = WARN_COOLDOWN
	f.warn_agent = null


# ==============================================================================
#  POLIZEIAUTOS
# ==============================================================================

func _update_car(car, delta: float) -> void:
	var c: CarGun = _cars.get(car)
	if c == null:
		c = CarGun.new()
		c.car = car
		c.stats = _npc_stats(CAR_WEAPON)
		c.think = randf() * THINK_INTERVAL
		_cars[car] = c
	_count_down(c.provoked, delta)
	c.cooldown -= delta
	c.alarm -= delta
	c.think -= delta
	# BESATZUNG (siehe Kopf): crews == null -> wie früher, ein Gewehr und immer besetzt
	var crews: Node = _crew_brain()
	if crews != null:
		c.dismount_cool -= delta
		c.inside = _crew_int(crews, "crew_inside", car)
		c.out = _crew_int(crews, "crew_out", car)
		if c.inside <= 0:
			# Niemand an Bord, der sieht oder schießt. Kämpfen die eigenen Leute draußen, wartet der Wagen auf sie.
			c.target = null
			_crew_note_target(c, delta)
			_crew_hold(c, crews, delta)
			_put_away_guns(c)
			_rack_idle(c, delta)
			return
	if c.think <= 0.0:
		c.think = THINK_INTERVAL
		var previous = c.target
		c.target = _car_target(c)
		# Fahndung und HUD-Meldung gelten nur für echte Agenten: Ein Streifenwagen, der einen Punk stellt,
		# ist keine Sichtung des Spielers (siehe Kopf dieser Datei).
		var hunted: bool = c.target != null and _is_squad_member(c.target)
		if hunted:
			target_seen.emit(c.target, c.target.global_position)
		if c.target != null and previous == null:
			c.draw = 0.7
			c.pause = 0.0
			_sfx.play_police_at(car.node.global_position)
			if hunted and not _heat_off():   # PAKET BTS (2026-11-24), M2: ohne Fahndung keine Meldung
				engaged.emit(car.node, c.target)
	var shooters := 1
	if crews != null:
		# Die Besatzung entscheidet selbst: drinbleiben und schießen, aussteigen oder alle raus (_crew_decide)
		_crew_note_target(c, delta)
		_crew_hold(c, crews, delta)
		_crew_decide(c, crews, delta)
		shooters = _crew_shooters(c, crews)
	if c.target == null or not _alive(c.target):
		c.target = null
		_put_away_guns(c)
		_rack_idle(c, delta)
		return
	if shooters <= 0:
		_put_away_guns(c)   # wer drin sitzt, schießt gerade nicht ("bail": sie springen raus)
		_rack_idle(c, delta)
		return
	if crews != null:
		_update_car_window(c, crews, delta)
		return
	_traffic.halt(car, 0.6)  # anhalten, wenn möglich (nicht auf der Kreuzung)
	_traffic.set_duty(car, 6.0)  # Blaulicht an, solange geschossen wird (und kurz danach)
	var node: Node3D = car.node
	# Ziel über dem Wagen (Fenster, Dach): auf Kopfhöhe halten, sonst geht der Schuss in die Brüstung.
	# Sitzt das Ziel in einem Wagen, wird auf dessen Mitte gehalten (siehe _engage).
	var at: Vector3 = _presence(c.target)
	var high: bool = at.y - node.global_position.y > HIGH_TARGET
	var lift: float = 0.4 if c.target.is_down else (HIGH_AIM if high else 1.0)
	if _riding(c.target):
		lift = 0.0
	var aim: Vector3 = at + Vector3.UP * lift
	var right: Vector3 = car.heading.cross(Vector3.UP)
	var side := 1.0 if (aim - node.global_position).dot(right) >= 0.0 else -1.0
	# Waffen ragen aus den Seitenfenstern der Zielseite (ohne Besatzung: der eine Platz in der Wagenmitte wie früher)
	_window_muzzles(c, crews != null, aim, right, side, shooters)
	_show_guns(c, aim)
	c.draw -= delta
	if c.draw > 0.0 or car.speed > 4.0:
		return
	if c.burst <= 0.0:
		c.pause -= delta
		if c.pause > 0.0:
			return
		c.burst = randf_range(BURST_TIME.x, BURST_TIME.y)
	c.burst -= delta
	if c.burst <= 0.0:
		c.pause = randf_range(BURST_PAUSE.x, BURST_PAUSE.y)
	if c.cooldown > 0.0:
		return
	# n Schützen an n Fenstern: reihum aus den Plätzen, die Feuerfolge des Wagens bleibt die des alten Fenstergewehrs
	# (Feinschliff 2026-10-21, Messung: ein NPC-Schuss kostet ~0,8 ms, n-fache Folge = bis 1 ms je Bild – gleicher Look,
	# Mündungsfeuer wandert weiter von Fenster zu Fenster)
	var slots := _muzzle_buf.size()
	c.cooldown = float(c.stats["interval"])
	var muzzle: Vector3 = _muzzle_buf[c.turn % slots]
	c.turn = (c.turn + 1) % 64
	# BUND: nicht durch Polizisten oder Soldaten hindurch schießen (wie _clear_shot) – EIN Strahl je Schuss, Feuer halten
	if bloc_in_line(node, muzzle, aim, c.target):
		return
	var error := muzzle.distance_to(aim) * AIM_ERROR
	_combat._bullet(node, c.stats, muzzle, aim + Vector3(randf_range(-error, error), 0.0, randf_range(-error, error)))
	_combat._play(c.stats.get("sounds", []), muzzle)
	if crews != null:
		_crew_stats["window_shots"] += 1
	if c.alarm <= 0.0:
		c.alarm = 0.5
		_combat._alarm(muzzle, CombatScript.PANIC_RADIUS)


## Zielpunkt eines Wagens auf sein Ziel: über dem Wagen (Fenster, Dach) Kopfhöhe, sonst geht der Schuss in die Brüstung; Liegende
## tiefer; sitzt das Ziel in einem Wagen, dessen Mitte (siehe _engage).
func _car_aim(c: CarGun) -> Vector3:
	var at: Vector3 = _presence(c.target)
	var high: bool = at.y - c.car.node.global_position.y > HIGH_TARGET
	var lift: float = 0.4 if c.target.is_down else (HIGH_AIM if high else 1.0)
	if _riding(c.target):
		lift = 0.0
	return at + Vector3.UP * lift


## FENSTERWAFFEN JE INSASSE (siehe Kopf): Läufe führen (Rack), wer freie Sicht hat und ausgerichtet ist, darf feuern – höchstens
## shooters_inside, die Mündung reihum, der Takt einer je Wagen (c.stats.interval, wie das alte Fenstergewehr). Keiner frei: kein
## Schuss; nach BLIND_TIME hält der Wagen nicht mehr an (außer seine Leute sind draußen) und rollt weiter.
func _update_car_window(c: CarGun, _crews: Node, delta: float) -> void:
	var car = c.car
	var aim := _car_aim(c)
	var n := _rack_step(c, aim, true, delta)
	if n > 0:
		c.blind = 0.0
	else:
		c.blind += delta
	if c.blind < BLIND_TIME or c.out > 0:
		_traffic.halt(car, 0.6)  # anhalten, wenn möglich (nicht auf der Kreuzung)
	_traffic.set_duty(car, 6.0)  # Blaulicht an, solange ein Ziel da ist (und kurz danach)
	c.draw -= delta
	if c.draw > 0.0 or car.speed > 4.0:
		return
	if n <= 0:
		_crew_stats["silent_frames"] += 1
		return   # kein Lauf mit freier Sicht: schweigen (Feuerstoß und Abklingzeit laufen nicht weiter)
	if c.burst <= 0.0:
		c.pause -= delta
		if c.pause > 0.0:
			return
		c.burst = randf_range(BURST_TIME.x, BURST_TIME.y)
	c.burst -= delta
	if c.burst <= 0.0:
		c.pause = randf_range(BURST_PAUSE.x, BURST_PAUSE.y)
	if c.cooldown > 0.0:
		return
	c.cooldown = float(c.stats["interval"])
	var seat: int = _seat_buf[c.turn % n]
	c.turn = (c.turn + 1) % 64
	var muzzle: Vector3 = c.rack.muzzle(seat)
	if not muzzle.is_finite():
		return
	var node: Node3D = car.node
	# BUND: nicht durch Polizisten oder Soldaten hindurch schießen (wie _clear_shot) – EIN Strahl je Schuss, Feuer halten
	if bloc_in_line(node, muzzle, aim, c.target):
		return
	var error := muzzle.distance_to(aim) * AIM_ERROR
	_combat._bullet(node, c.stats, muzzle, aim + Vector3(randf_range(-error, error), 0.0, randf_range(-error, error)))
	_combat._play(c.stats.get("sounds", []), muzzle)
	_crew_stats["window_shots"] += 1
	if c.alarm <= 0.0:
		c.alarm = 0.5
		_combat._alarm(muzzle, CombatScript.PANIC_RADIUS)


## Rack anlegen (beim ersten Bewaffnen) und je Bild führen: Plätze nach der Besatzung drin, Ziel/aim, Sicht je Mündung. Gibt die
## Zahl der Läufe zurück, die jetzt feuern dürfen (_seat_buf).
func _rack_step(c: CarGun, aim: Vector3, has_target: bool, delta: float) -> int:
	var car = c.car
	if c.rack == null:
		if c.inside <= 0 or not has_target:
			return 0
		c.rack = VehicleGuns.make(car.node, car.node, "van" if String(car.type_name) == "van" else "car", _materials)
	c.rack.set_crew(c.inside)
	var key: int = (c.target as Object).get_instance_id() if has_target and c.target != null else 0
	var mask := Config.LAYER_BUILDINGS | (Config.LAYER_GROUND if Terrain.active else 0)
	c.rack.update(aim, has_target, key, Time.get_ticks_msec() * 0.001, delta,
		car.node.get_world_3d().direct_space_state, mask)
	if not has_target:
		return 0
	var cap := c.inside
	var crews := _crew_brain()
	if crews != null:
		cap = _crew_shooters(c, crews)
	return c.rack.shooters(cap, _seat_buf)


## Ohne Ziel bzw. ohne Schützen: Läufe noch HOLD Sekunden draußen, dann rein (nur wenn es ein Rack gibt).
func _rack_idle(c: CarGun, delta: float) -> void:
	c.blind = 0.0
	if c.rack == null:
		return
	_rack_step(c, Vector3.ZERO, false, delta)


## Für Tests und Anzeige: Fensterläufe dieses Wagens {kind, crew, shown, los, rig, in_arc, active, blind} – leer ohne Rack.
func gun_info(car) -> Dictionary:
	var c: CarGun = _cars.get(car)
	if c == null or c.rack == null:
		return {}
	var info: Dictionary = c.rack.info()
	info["blind"] = c.blind
	return info


## Mündungen der Schützen im Wagen nach _muzzle_buf (und je eine Richtung nach innen für das Gewehrmodell nach _inward_buf).
## Ohne Besatzung (crewed false) genau der alte Platz: Wagenmitte, 0,95 m hoch, 0,2 m neben der Seitenwand der Zielseite.
## Mit Besatzung: die Fensterplätze WINDOW_SLOTS der Zielseite in WINDOW_HEIGHT, beim Bulli zuerst die Hecktür, wenn das Ziel
## hinter ihm liegt – höchstens shooters Plätze.
var _muzzle_buf: Array[Vector3] = []
var _inward_buf: Array[Vector3] = []


func _window_muzzles(c: CarGun, crewed: bool, aim: Vector3, right: Vector3, side: float, shooters: int) -> void:
	_muzzle_buf.clear()
	_inward_buf.clear()
	var car = c.car
	var base: Vector3 = car.node.global_position
	var outward: Vector3 = right * side
	if not crewed:
		_muzzle_buf.append(base + Vector3.UP * float(WINDOW_HEIGHT.get(String(car.type_name), 0.95)) \
			+ outward * (car.half_width + 0.2))
		_inward_buf.append(outward * 0.25)
		return
	var type_name := String(car.type_name)
	var height: float = float(WINDOW_HEIGHT.get(type_name, 0.95))
	var back: Vector3 = -car.heading
	if type_name == "van":
		var to := aim - base
		to.y = 0.0
		if to.length_squared() > 0.01 and to.normalized().dot(back) > REAR_DOOR_COS:
			_muzzle_buf.append(base + Vector3.UP * height + back * (car.half_length + 0.2) + outward * 0.6)
			_inward_buf.append(back * 0.25)
	for frac in WINDOW_SLOTS.get(type_name, [0.0]):
		if _muzzle_buf.size() >= shooters:
			break
		_muzzle_buf.append(base + Vector3.UP * height + back * (float(frac) * car.half_length) + outward * (car.half_width + 0.2))
		_inward_buf.append(outward * 0.25)


## Je Mündung ein Gewehrmodell (c.model zuerst, weitere in c.models), auf das Ziel gerichtet. Überzählige verschwinden.
func _show_guns(c: CarGun, aim: Vector3) -> void:
	var node: Node3D = c.car.node
	var want := _muzzle_buf.size()
	if c.model == null:
		c.model = WeaponModel.build(CAR_WEAPON, _materials)
		node.add_child(c.model)
	while c.models.size() < want - 1:
		var extra: Node3D = WeaponModel.build(CAR_WEAPON, _materials)
		node.add_child(extra)
		c.models.append(extra)
	while c.models.size() > maxi(0, want - 1):
		var spare: Node3D = c.models.pop_back()
		if is_instance_valid(spare):
			spare.queue_free()
	for i in want:
		var gun: Node3D = c.model if i == 0 else c.models[i - 1]
		gun.global_position = _muzzle_buf[i] - _inward_buf[i]
		if gun.global_position.distance_squared_to(aim) > 0.01:
			gun.look_at(aim, Vector3.UP)


func _put_away_guns(c: CarGun) -> void:
	if c.model != null and is_instance_valid(c.model):
		c.model.queue_free()
	c.model = null
	for gun: Node3D in c.models:
		if is_instance_valid(gun):
			gun.queue_free()
	c.models.clear()


# ==============================================================================
#  BESATZUNG ENTSCHEIDET (police_crews.gd, Paket P1 – nur über traffic.police_crews() und call; siehe Kopf)
# ==============================================================================

## Der Knoten „PoliceCrews“, solange es ihn gibt und Streifenwagen schießen dürfen (police_cars) – sonst null (alter Weg).
func _crew_brain() -> Node:
	if not police_cars or _traffic == null or not _traffic.has_method("police_crews"):
		return null
	return _traffic.police_crews()


## Wagen mit Bordwaffe: der Streifenwagen immer (wie früher), der Polizei-Bulli nur mit Besatzungen (PoliceCrews).
func _armed_car(car) -> bool:
	var type_name := String(car.type_name)
	if type_name == "police":
		return true
	return type_name == "van" and _crew_brain() != null


static func _crew_int(crews: Node, method: String, car) -> int:
	if not crews.has_method(method):
		return 0
	return int(crews.call(method, car))


## Schützen an den Fenstern: crews.shooters_inside (P1 entscheidet, wer schießt – Fensterplätze mit freier Sicht, kein Fahrer),
## ohne die Abfrage alle drinnen. Nie mehr als drinnen sitzen.
func _crew_shooters(c: CarGun, crews: Node) -> int:
	var n := c.inside
	if crews.has_method("shooters_inside"):
		n = int(crews.call("shooters_inside", c.car))
	return clampi(n, 0, c.inside)


## Ziel merken – auch kurz nach dem Verlieren (CREW_LOST_TIME): Wer ins Haus oder um die Ecke geht, ist für die Entscheidung
## „aussteigen und nachsetzen“ gerade das Wichtigste. calm zählt die Zeit ohne Ziel (Rückruf).
func _crew_note_target(c: CarGun, delta: float) -> void:
	if c.target != null and _alive(c.target):
		c.last_target = c.target
		c.last_pos = _presence(c.target)
		c.lost = 0.0
		c.calm = 0.0
		return
	c.lost += delta
	c.calm += delta
	if c.last_target != null and (c.lost > CREW_LOST_TIME or not _alive(c.last_target)):
		c.last_target = null


## Eigene Leute kämpfen draußen (deployed): Der Wagen hält mit Blaulicht und wartet. Ist es CREW_RECALL_AFTER ruhig, ruft er sie
## zurück (crews.recall – P1 holt niemanden aus einem laufenden Gefecht); sind alle wieder drin (oder tot, ready_to_leave), oder
## wartet er schon CREW_HOLD_MAX, fährt er weiter.
func _crew_hold(c: CarGun, crews: Node, delta: float) -> void:
	if not c.deployed:
		return
	var car = c.car
	if car.driver != null:
		# Gestohlen (Agent am Steuer): nicht mehr anhalten, nicht mehr warten – police_crews macht die Leute draußen zu Waisen
		# (Review 2026-10-21: halt() in jedem Bild fror den gestohlenen Wagen bis CREW_HOLD_MAX ein)
		c.deployed = false
		c.recalled = false
		c.hold = 0.0
		return
	c.hold += delta
	var ready: bool = c.recalled and crews.has_method("ready_to_leave") and bool(crews.call("ready_to_leave", car))
	if (c.out <= 0 and c.hold > 3.0) or ready or c.hold > CREW_HOLD_MAX:
		c.deployed = false
		c.recalled = false
		c.hold = 0.0
		return
	_traffic.halt(car, 0.6)
	_traffic.set_duty(car, 4.0)
	# Nur wenn noch jemand draußen ist: recall löscht auch einen offenen Auftrag – kam inzwischen ein Tatort-Auftrag von
	# police_response (dispatch), bliebe der Wagen sonst ohne Aussteiger am Tatort stehen (Integrationslauf 2026-10-21).
	if not c.recalled and c.calm > CREW_RECALL_AFTER and c.out > 0 and crews.has_method("recall"):
		c.recalled = true
		crews.call("recall", car)
		_crew_stats["recalls"] += 1


## Je Wagen höchstens alle CREW_DECIDE_INTERVAL: Lagebild bauen, die Besatzung fragen (crews.decide; ohne die Abfrage die Regel
## aus dem Bauplan, _crew_fallback) und ein "dismount"/"bail" gleich umsetzen (_crew_dismount). decide hält die Hysterese selbst.
func _crew_decide(c: CarGun, crews: Node, delta: float) -> void:
	c.decide_t -= delta
	var subject = c.target if c.target != null else c.last_target
	if subject == null or not _alive(subject) or c.decide_t > 0.0:
		return
	c.decide_t = CREW_DECIDE_INTERVAL
	var ctx := _crew_context(c, subject)
	var verdict := "stay"
	if crews.has_method("decide"):
		verdict = String(crews.call("decide", c.car, ctx))
	else:
		verdict = _crew_fallback(ctx)
	_crew_stats["decide"] += 1
	if _crew_stats.has(verdict):
		_crew_stats[verdict] += 1
	c.decision = verdict
	if verdict == "dismount" or verdict == "bail":
		_crew_dismount(c, crews, verdict, subject, ctx)


## LAGEBILD für crews.decide(vehicle, ctx). Alle Schlüssel sind immer da:
##   kind "car"|"van", target (Figur), target_pos, distance (echt, ab Fensterhöhe), flat_distance, los (aus dem Wagen zu sehen),
##   target_on_foot, target_inside (im Haus), target_high (über dem Wagen), target_is_agent, halted (steht), can_drive (nicht
##   lahmgelegt, nicht hin), health 0..1, burning, threat 0..1 (Explosion/Granate in der Nähe, CREW_THREAT_MS), under_fire (in den
##   letzten 3 s getroffen), cover (Ziel seitlich: der Wagen deckt die Aussteiger auf der abgewandten Seite), crew_inside, crew_out,
##   weapon_range (CAR_RANGE), caller_deploys = true (npc_combat ruft deploy selbst – decide soll NICHT selbst aussteigen lassen).
func _crew_context(c: CarGun, subject) -> Dictionary:
	var car = c.car
	var node: Node3D = car.node
	var center: Vector3 = node.global_position
	var height: float = float(EMITTER_HEIGHT.get(String(car.type_name), CAR_EMITTER_HEIGHT))
	var eye := center + Vector3.UP * height
	var at: Vector3 = _presence(subject)
	var riding := _riding(subject)
	var inside_house := false
	if not riding and interiors != null and interiors.has_method("building_of"):
		inside_house = interiors.building_of(subject) != null
	# Eigene Panzerung: Meta "max_health" am Knoten (Mission, Editor ARMOUR 10–1000 %) – sonst die Vorgabe des Verkehrs
	var full: float = float(node.get_meta("max_health")) if node.has_meta("max_health") else CAR_FULL_HEALTH
	var health := clampf(float(car.health) / maxf(full, 1.0), 0.0, 1.0)
	var right: Vector3 = car.heading.cross(Vector3.UP)
	var rel := at - center
	return {
		"kind": "van" if String(car.type_name) == "van" else "car",
		"target": subject,
		"target_pos": at,
		"distance": eye.distance_to(at),
		"flat_distance": _flat_distance(center, at),
		"los": c.target == subject and c.blind < BLIND_TIME,   # gesehen (_car_target) UND ein Lauf mit freier Sicht
		"target_on_foot": not riding,
		"target_inside": inside_house,
		"target_high": at.y - center.y > HIGH_TARGET,
		"target_is_agent": _is_agent(subject),
		"halted": absf(float(car.speed)) < 0.3,
		"can_drive": float(car.disabled_time) <= 0.0 and health > 0.0,
		"health": health,
		"burning": node.has_meta("fire"),
		"threat": _threat_level(center),
		"under_fire": Time.get_ticks_msec() - c.hit_ms < 3000,
		"cover": absf(rel.dot(right)) > float(car.half_width),
		"crew_inside": c.inside,
		"crew_out": c.out,
		"weapon_range": CAR_RANGE,
		"caller_deploys": true,
	}


## Ohne crews.decide: die Regel aus dem Bauplan (Abschnitt 3) plus Notausstieg. Alle raus bei Explosion in der Nähe, Feuer oder
## Wagen unter CREW_BAIL_HEALTH; aussteigen (auch einer allein – kein Fahrer), wenn das Ziel zu Fuß nah ist, im Haus steckt oder
## außer Sicht ist.
static func _crew_fallback(ctx: Dictionary) -> String:
	if float(ctx["threat"]) >= 0.75 or bool(ctx["burning"]) or float(ctx["health"]) < CREW_BAIL_HEALTH:
		return "bail"
	if int(ctx["crew_inside"]) >= 1 and bool(ctx["target_on_foot"]) \
			and (bool(ctx["target_inside"]) or not bool(ctx["los"]) or float(ctx["distance"]) <= CREW_CLOSE_RANGE):
		return "dismount"
	return "stay"


## Aussteigen im Gefecht (Modus "fight"): "dismount" und "bail" = alle (kein Fahrer mehr, Nutzer: „auto brauchen keinen fahrer“).
## Erst wenn der Wagen steht; "dismount" höchstens alle CREW_DISMOUNT_COOLDOWN. Ausgestiegen wird auf der dem Ziel ABGEWANDTEN
## Seite (frame.curb) – der Wagen ist ihre Deckung; P1 setzt die Türpunkte, lässt sie aussteigen und provoziert sie gegen das Ziel.
func _crew_dismount(c: CarGun, crews: Node, verdict: String, subject, ctx: Dictionary) -> void:
	var car = c.car
	if not crews.has_method("deploy"):
		return
	if c.dismount_cool > 0.0 and verdict != "bail":
		return
	if absf(float(car.speed)) > 0.3:
		_traffic.halt(car, 0.6)
		c.decide_t = minf(c.decide_t, 0.3)   # gleich noch einmal, sobald er steht
		return
	var n := c.inside
	if n <= 0:
		return
	var sent := int(crews.call("deploy", car, _crew_frame(car, subject), c.last_pos, n, "fight", subject))
	if sent <= 0:
		return   # P1 lehnt ab (außer Sicht, OUT_MAX): sie bleiben drin und schießen weiter
	c.deployed = true
	c.recalled = false
	c.hold = 0.0
	c.dismount_cool = CREW_DISMOUNT_COOLDOWN
	_crew_stats["deployed"] += sent
	_traffic.set_duty(car, 6.0)
	_traffic.wake_car(car, 10.0)


## Türrahmen für crews.deploy: {"pos": Boden unter der Wagenmitte, "basis": nur die Gier (Neigung des Kissens weg), "hl", "hw",
## "curb": Aussteigeseite +1 rechts / −1 links = die dem Ziel abgewandte Seite, "rear": Bulli (Hecktür)}.
func _crew_frame(car, subject) -> Dictionary:
	var node: Node3D = car.node
	var pos: Vector3 = node.global_position
	var basis := Basis(Vector3.UP, float(car.yaw))
	var away := 1.0
	if subject != null and is_instance_valid(subject):
		var to: Vector3 = _presence(subject) - pos
		away = -1.0 if to.dot(basis.x) > 0.0 else 1.0
	return {"pos": Vector3(pos.x, float(car.ground_y), pos.z), "basis": basis, "hl": float(car.half_length),
		"hw": float(car.half_width), "curb": away, "rear": String(car.type_name) == "van"}


## Explosion (combat.explosion_caused) oder Granatenwurf (combat.grenade_thrown): als Bedrohung für Besatzungen merken.
func _on_blast(_shooter, position: Vector3, radius: float) -> void:
	_note_threat(position, radius)


func _on_grenade(pos: Vector3, radius: float, _fuse: float, _thrower) -> void:
	_note_threat(pos, radius)


func _note_threat(pos: Vector3, radius: float) -> void:
	_threats.append([pos, radius, Time.get_ticks_msec()])
	if _threats.size() > CREW_THREAT_KEEP:
		_threats.pop_front()


## Bedrohung am Wagen 0..1: eine Explosion/Granate der letzten CREW_THREAT_MS, deren Radius plus CREW_THREAT_MARGIN ihn erreicht
## (1 im Zentrum, 0,5 am Rand).
func _threat_level(at: Vector3) -> float:
	var now := Time.get_ticks_msec()
	var best := 0.0
	for entry: Array in _threats:
		if now - int(entry[2]) > CREW_THREAT_MS:
			continue
		var reach := float(entry[1]) + CREW_THREAT_MARGIN
		var d := _flat_distance(at, entry[0])
		if d < reach:
			best = maxf(best, 1.0 - 0.5 * d / reach)
	return best


## Zähler der Besatzungs-Entscheidungen (Tests, Messläufe)
func crew_stats() -> Dictionary:
	return _crew_stats.duplicate()


## Wie entscheidet die Besatzung dieses Wagens gerade? ("" = noch nie gefragt) – für Tests und das HUD.
func crew_decision(car) -> String:
	var c: CarGun = _cars.get(car)
	return c.decision if c != null else ""


## Ziel eines Streifenwagens: zuerst ein gesuchter (oder angreifender) Agent, sonst der nächste
## Gesetzesbrecher. Der Agent hat IMMER Vorrang – sonst liefert sich die Streife ein Feuergefecht mit
## einem Punk, während der Gesuchte daneben steht (dieselbe Rangfolge wie bei der Fußstreife).
func _car_target(c: CarGun):
	var from: Vector3 = c.car.node.global_position \
		+ Vector3.UP * float(EMITTER_HEIGHT.get(String(c.car.type_name), CAR_EMITTER_HEIGHT))
	var best = null
	var best_distance := CAR_RANGE
	for agent in Squads.all_agents():
		if agent.is_dead or not agent.is_alive() or agent.in_vehicle == c.car:
			continue  # in_vehicle: Wer die Streife selbst gestohlen hat, sitzt IN ihr – sie zielte auf die eigene Mitte
		var stage: int = _notoriety.stage(agent)
		var hostile: bool = c.provoked.has(agent) or stage >= 3 or (stage >= 2 and agent.disguise_time <= 0.0)
		if not hostile:
			continue
		# Der Wagen kann nicht ausweichen und nicht senkrecht aus dem Seitenfenster schießen: Steht der Agent
		# hoch über ihm und der Wagen fast an der Hauswand, fährt die Streife weiter, statt zu halten.
		# Dasselbe für einen Flugwagen über der Straße: Ab 25 m Höhe liegt er außerhalb von CAR_RANGE.
		var at: Vector3 = _presence(agent)
		if _flat_distance(from, at) < _stand_off(from, at):
			continue
		var d := from.distance_to(at)
		if d < best_distance and _crew_sees(c, agent, at) and _can_see(from, agent):
			best = agent
			best_distance = d
	return best if best != null else _car_criminal(c, from)


## SICHTKEGEL DER INSASSEN (Nutzer: „sichtkegel aus dem auto pro insasse der am fenster sitzt“): Mit Besatzung entdeckt die Streife
## ein Ziel nur im Kegel eines Insassen am Fenster (vehicle_guns.crew_sees -> vision.gd; Plätze ohne Rig über virtual_eyes, also
## unabhängig von der Kamera). Wer schon ihr Ziel ist, kurz vorher war oder sie beschossen hat (Groll), wird rundum gesehen – wie
## Fußkämpfer im Gefecht. Ohne PoliceCrews bzw. ohne Insassendaten (keine Kabine): rundum wie früher.
func _crew_sees(c: CarGun, target, at: Vector3) -> bool:
	if c.inside <= 0 or _crew_brain() == null:
		return true
	if target == c.target or target == c.last_target or c.provoked.has(target):
		return true
	return VehicleGuns.crew_sees(c.car, c.car.node, at, c.inside) != 0


## Nächster Gesetzesbrecher in Schussweite des Wagens, mit freier Sicht. KEIN Kegel (Fixer 2026-10-21): Hier steht nur, wer die
## Streife beschossen hat oder gerade schießt (_breaks_law = has_fired) – Schüsse sind laut und werden rundum gehört (vision.gd:
## „Schüsse, Explosionen … rundum“), auch von Insassen, die gerade aus dem anderen Fenster schauen.
func _car_criminal(c: CarGun, from: Vector3):
	var best = null
	var best_distance := CAR_RANGE
	for other in _roster:  # bewaffnet, wach, mit Fraktion – Zivilisten stehen darin gar nicht
		if not _alive(other) or _police_bloc(other):
			continue  # Polizei und ihre Verbündeten (Miliz, Config.ALLIED_FACTIONS) nie
		if not c.provoked.has(other) and not _breaks_law(other):
			continue
		# Der Wagen kann nicht senkrecht aus dem Seitenfenster schießen: Wer hoch über ihm steht
		# (Fenstersims, Dach), ist keiner für ihn – dafür gibt es die Drohnen.
		if _flat_distance(from, other.global_position) < _stand_off(from, other.global_position):
			continue
		var d: float = from.distance_to(other.global_position)
		if other == c.target:
			d *= NPC_TARGET_STICKY  # den Angefangenen fertig machen, statt zum nächsten zu springen
		if d < best_distance and _can_see(from, other):
			best = other
			best_distance = d
	return best


## Bricht diese Figur aus Sicht einer Streife gerade das Gesetz? Seit 2026-10-06 (Nutzer: „Polizei schießt nur auf
## Einheiten, die schießen“) nur noch EIN Fall: Sie hat in den letzten Config.POLICE_SHOOTER_MEMORY_MS geschossen
## (has_fired) – ob Punk, Zelot oder fremder Agent. Eine gezogene Waffe allein ist kein Fall mehr, und „hat ein Ziel“
## (Ziehzeit, Anlauf) auch nicht. Dieselbe Regel wie zu Fuß (_police_pursues): ausgenommen Verbündete der Polizei, die
## Wachen vor den Zentralen, solange sie WIRKLICH Wache stehen (Meta "garrison" == true), und wer gerade auf einen
## Agenten schießt, den die Polizei selbst sucht.
func _breaks_law(person) -> bool:
	return _police_pursues(person, null)


## POLIZEI GEGEN NPC-SCHÜTZEN (zu Fuß: _npc_target, Streifenwagen: _breaks_law). Ein Ziel ist, wer GESCHOSSEN hat
## (has_fired) – nicht, wer nur eine Waffe zieht. Ausgenommen:
##   - Polizei und ihre Verbündeten (Config.ALLIED_FACTIONS; bei Figuren einer Mission nur dieselbe Seite, _allied),
##   - die Wachen auf ihrem Posten vor den Zentralen (Meta "garrison" == true; Posten aus lookouts.gd ebenso),
##   - Figuren einer Mission (mission_team; stehen ohnehin nicht im Roster),
##   - wer gerade auf einen Agenten schießt, den die Polizei selbst sucht (police_hostile_agents) – sie verteidigt
##     keinen Gesuchten gegen die Punks, die auf ihn feuern.
## officer: der Beamte zu Fuß (für _allied mit Missionsseiten) oder null (Streifenwagen).
func _police_pursues(person, officer) -> bool:
	if not has_fired(person):
		return false
	if bool(person.get_meta("garrison", false)) or person.has_meta("mission_team"):
		return false
	if _police_bloc(person) or (officer != null and _allied(person, officer)):
		return false
	return not _shoots_wanted(person)


## Öffentlich für police_drones._think: dieselbe Ausnahme wie für die Streife zu Fuß und im Wagen.
func shoots_wanted(person) -> bool:
	return _shoots_wanted(person)


## Schießt dieser Kämpfer gerade auf einen Agenten, den die Polizei selbst auf Sicht bekämpft (police_hostile_agents)?
func _shoots_wanted(person) -> bool:
	var f: Fighter = _fighters.get(person)
	if f == null or not _is_agent(f.target):
		return false
	return police_hostile_agents().has(f.target)


# ==============================================================================
#  REAKTIONEN
# ==============================================================================

## Verletzt oder getötet: das Opfer (falls bewaffnet) und Kameraden seiner Fraktion in der Nähe wehren sich,
## Polizei in der Nähe greift ein, wenn Polizisten oder Unbewaffnete angegriffen werden. Das gilt auch, wenn
## ein NPC auf einen NPC schießt – so wird ein Punk, der jemanden abknallt, von der Polizei gejagt.
## Querschläger unter Kameraden derselben Fraktion lösen nichts aus, sonst zerlegt sich jede Fraktion selbst.
## BUND (Config.ALLIED_FACTIONS, _allied): Polizei und Miliz vergelten nichts untereinander, Kameraden sind auch die
## Verbündeten (ein Polizist hilft dem beschossenen Soldaten und umgekehrt), und Streifenwagen rücken auch bei
## einem beschossenen Milizsoldaten aus.
func _on_attacked(shooter, victim) -> void:
	if not is_instance_valid(victim):
		return
	# UNGESEHENER MD-9-MORD (Meta "unseen_kill", combat.dissolve_now: tödlich von hinten, kein Passant sah Täter oder Opfer):
	# Bisher reizte JEDER Mord alle Bewaffneten in PROVOKE_ALLY_RANGE ohne jeden Sichttest, und die lautlose Klinge war in
	# Wahrheit ein Alarmknopf. Jetzt reagiert nur, wer es DOCH sieht – combat._unseen_stab fragt nur Passanten bis
	# Config.VISION_RANGE: Kameraden und Polizei bis PROVOKE_ALLY_RANGE mit Täter oder Opfer im Kegel (_saw_quiet_kill) und
	# Streifenwagen (rundum wie in _car_target) mit freier Sicht. Sonst führe die Streife fünf Meter neben dem Mord weiter.
	# Andere leise Waffen und ein überlebter Stich laufen wie jeder Treffer.
	var quiet: bool = victim.has_meta("unseen_kill")
	if _tactics != null and not quiet:
		# Getroffen: zur Seite springen oder zurück ins Versteck (npc_tactics) – vor allen Ausstiegen unten, auch bei
		# Gefolgsleuten, Feuer und Maschinen
		var hit_f: Fighter = _fighters.get(victim)
		if hit_f != null:
			_tactics.on_hit(hit_f)
	if _is_squad_member(victim):
		_rally_followers(shooter, victim)
		return
	if victim.get("weapon_name") == null:
		return
	if not _is_squad_member(shooter) and not _is_npc(shooter):
		# Feuer, Explosionen: kein Gegner. Eine MASCHINE (Polizeidrohne, Spinne, Streifenwagen) dagegen schon – das Opfer
		# und seine Kameraden wehren sich gegen sie (_machine_attacked).
		_machine_attacked(shooter, victim)
		return
	# Dauerschaden (brennende Figur, Plasmalanze) meldet JEDEN Frame einen Treffer, und der Umkreis-Durchgang
	# unten läuft über alle wachen Figuren. Bei mehreren Brennenden wäre das die teuerste Schleife des Spiels –
	# und sie würde immer nur dieselben PROVOKE_TIME Sekunden Vergeltung neu setzen. Darum je Opfer und
	# Angreifer höchstens alle RETALIATE_REPEAT_MS. Ein Todesstoß unmittelbar nach einem Treffer fällt damit
	# ebenfalls weg, und das ist richtig: Die Kameraden sind Millisekunden davor schon alarmiert worden.
	var pair := [victim.get_instance_id(), shooter.get_instance_id()]
	var now: int = Time.get_ticks_msec()
	if now - int(_retaliate_ms.get(pair, -100000)) < RETALIATE_REPEAT_MS:
		return
	_retaliate_ms[pair] = now
	var victim_role: String = victim.role
	var victim_faction: String = _faction_of(victim)
	var defenseless: bool = victim.weapon_name == "" or victim_role == Config.ROLE_POLICE
	if victim.weapon_name != "" and not victim.is_dead and not _allied(victim, shooter):
		_provoke(victim, shooter)
	for person in _crowd.awake:
		if person == victim or person == shooter or person.weapon_name == "" or person.is_dead \
				or person.persuaded_by != null:
			continue
		if person.global_position.distance_to(victim.global_position) > PROVOKE_ALLY_RANGE:
			continue  # echter Abstand: Wer vier Etagen höher steht, hat unten nichts mitbekommen
		if _allied(person, shooter):
			continue  # auf die eigenen Leute (und die Verbündeten) wird nicht zurückgeschossen
		# Kameraden: dieselbe oder eine verbündete Fraktion – bei Missionsfiguren entscheidet allein die Seite (_allied)
		var comrade: bool = person.role == victim_role or (victim_faction != "" and _allied(person, victim))
		if comrade or (defenseless and person.role == Config.ROLE_POLICE):
			if quiet and not _saw_quiet_kill(person, shooter, victim):
				continue
			_provoke(person, shooter)
	# Bund: Ein beschossener Soldat zählt für die Streifenwagen wie ein Wehrloser. Schießt dagegen selbst einer aus dem
	# Bund, nimmt ihn kein Wagen ins Visier (_car_criminal überginge ihn ohnehin). Missionsfiguren gehören nie zum Bund
	# der Stadt – ihre Seite setzt der Autor.
	var victim_bloc: bool = _police_bloc(victim) and not _has_mission_team(victim)
	var shooter_bloc: bool = _police_bloc(shooter) and not _has_mission_team(shooter)
	if not (defenseless or victim_bloc) or shooter_bloc:
		return
	# Streifenwagen in Hörweite nehmen die Verfolgung ebenfalls auf. Ohne das reagierte ein Wagen nur auf
	# das, was gerade vor seiner Windschutzscheibe steht, und führe an einem Mord hinter sich vorbei.
	# Nur bei WEHRLOSEN Opfern und bei Opfern aus dem Bund (Polizei, Miliz): In einer Fehde zwischen zwei anderen
	# bewaffneten Fraktionen ergreift die Streife keine Partei – wer dort feuert, wird ohnehin über _breaks_law zum
	# Ziel, sobald er in Schussweite ist.
	for car: Variant in _cars:
		if not is_instance_valid(car.node) or car.asleep:
			continue
		if car.node.global_position.distance_to(victim.global_position) > CAR_ALERT_RANGE:
			continue
		if quiet:
			var emitter: Vector3 = car.node.global_position + Vector3.UP * CAR_EMITTER_HEIGHT
			if not _can_see(emitter, shooter) and not _can_see(emitter, victim):
				continue   # ungesehener Stich: nur eine Streife, die Täter oder Opfer frei vor sich hat
		var patrol: CarGun = _cars[car]
		patrol.provoked[shooter] = PROVOKE_TIME
		patrol.think = 0.0


## Hat dieser Bewaffnete den UNGESEHENEN MD-9-Mord (_on_attacked, Meta "unseen_kill") doch gesehen? Täter oder Opfer im Kegel
## (Vision.in_cone, im Gefecht rundum) und frei zu sehen (_can_see). Für Liegende, Mitfahrer, Psychos und Bekehrte nie
## (Vision.can_witness). Selten gefragt (nur bei einem solchen Mord, nur Kameraden und Polizei in PROVOKE_ALLY_RANGE) –
## höchstens zwei Strahlen je Figur, die Gradrechnung davor kostet keinen.
func _saw_quiet_kill(person, shooter, victim) -> bool:
	if not Vision.can_witness(person) or not is_instance_valid(shooter):
		return false
	var eye: Vector3 = person.global_position + Vector3.UP * 1.5
	var look := Vision.eye_dir(person)
	if Vision.in_cone(person, _presence(shooter), look) and _can_see(eye, shooter, person):
		return true
	return Vision.in_cone(person, victim.global_position, look) and _can_see(eye, victim, person)


## GEFOLGSLEUTE WEHREN SICH (Regel e im Kopf): Trifft ein NPC einen Gefolgsmann, merkt sich der Getroffene den
## Schützen und bekämpft ihn, sobald er ihn sieht – bewaffnete Kameraden im Gefolge in der Nähe helfen mit. Trifft
## er einen AGENTEN, ist der Schütze ohnehin schon Gegner (Regel a). Querschläger von Agenten oder anderen
## Gefolgsleuten zählen nie – der Trupp beschießt sich nicht gegenseitig. Dieselbe Drosselung wie für NPC-Opfer.
## VERSUS V5 (Multiplayer Stufe 3, 2026-11-18): Schießt ein Agent oder Gefolgsmann eines FEINDLICHEN Teams (_foe), wehrt sich das
## Gefolge der Seite des Opfers gegen ihn – auch wenn das Opfer ein AGENT ist (der selbst wehrt sich über agent_stance). Das
## Gefolge des Schützen bleibt still (nur gleiches Team wie das Opfer). Mit einem Trupp oder im Koop: _foe falsch → wie bisher.
func _rally_followers(shooter, victim) -> void:
	var foe := _foe(shooter, victim)
	if not foe and (not _is_npc(shooter) or victim.has_method("set_disguised")):
		return
	var pair := [victim.get_instance_id(), shooter.get_instance_id()]
	var now: int = Time.get_ticks_msec()
	if now - int(_retaliate_ms.get(pair, -100000)) < RETALIATE_REPEAT_MS:
		return
	_retaliate_ms[pair] = now
	if not victim.is_dead and not (foe and victim.has_method("set_disguised")):
		_provoke(victim, shooter)
	if followers == null:
		return
	for other in followers.list():
		if other == victim or other.is_dead:
			continue
		if foe and not Squads.same_side(other, victim):
			continue   # Versus: nur das Gefolge des Opfer-Teams
		if other.global_position.distance_to(victim.global_position) <= PROVOKE_ALLY_RANGE:
			_provoke(other, shooter)


## NOTWEHR GEGEN MASCHINEN (Nutzer 2026-10-06: „warum verteidigen sich NPC nicht gegen Polizeidrohnen, die auf sie
## schießen?“). Trifft eine Polizeidrohne, eine Militärspinne oder die Bordwaffe eines Streifenwagens einen Passanten,
## bekommen das bewaffnete Opfer und bewaffnete Kameraden seiner (oder der verbündeten) Fraktion in PROVOKE_ALLY_RANGE
## einen Groll gegen die MASCHINE (ihren Knoten) – _choose_target nimmt sie dann wie jeden Angreifer ins Ziel, _engage
## schießt auf ihren Rumpf. Wie bei Figuren je Opfer und Maschine höchstens alle RETALIATE_REPEAT_MS.
## Nie gegen die Maschine wehren sich: Polizei und Miliz (Bund – Drohne und Streifenwagen sind Polizei, die Spinne ist
## Miliz; das gilt auch für Missionsfiguren dieser Fraktionen), dieselbe Missionsseite wie eine Missionsspinne, Gefolgsleute
## (sie folgen ihrem Agenten), und wer keine Waffe trägt, mit der er sie treffen kann (MACHINE_KINDS) – die fliehen wie
## bisher. Keine Zufallszahlen, solange keine Maschine trifft.
func _machine_attacked(shooter, victim) -> void:
	var node = _machine_behind(shooter)
	if node == null or not _machine_alive(node):
		return
	var pair := [victim.get_instance_id(), node.get_instance_id()]
	var now: int = Time.get_ticks_msec()
	if now - int(_retaliate_ms.get(pair, -100000)) < RETALIATE_REPEAT_MS:
		return
	_retaliate_ms[pair] = now
	var kind: String = String(_machines[node][0])
	if victim.weapon_name != "" and not victim.is_dead and victim.persuaded_by == null \
			and not _spares_machine(victim, node) and _can_fight_machines(victim, kind):
		_provoke(victim, node)
	var victim_role: String = victim.role
	var victim_faction: String = _faction_of(victim)
	var at: Vector3 = victim.global_position
	for person in _crowd.awake:
		if person == victim or person.weapon_name == "" or person.is_dead or person.persuaded_by != null:
			continue
		if person.global_position.distance_to(at) > PROVOKE_ALLY_RANGE:
			continue
		var comrade: bool = person.role == victim_role or (victim_faction != "" and _allied(person, victim))
		if not comrade or _spares_machine(person, node) or not _can_fight_machines(person, kind):
			continue
		_provoke(person, node)


## Knoten der Maschine hinter diesem Schützen (Drohne: Drone.node, Spinne: spider_body-Wurzel, Streifenwagen: Car.node),
## beim ersten Mal in _machines eingetragen – sonst null. Drohnen und Streifenwagen sind wenige; gesucht wird nur, wenn
## ein Treffer von etwas kommt, das weder Agent noch Passant ist.
func _machine_behind(shooter):
	if shooter == null or not is_instance_valid(shooter) or not (shooter is Node3D):
		return null
	if _machines.has(shooter):
		return shooter
	var spider = shooter.get("spider")
	if spider != null and _combat != null and _combat.spiders != null:
		_machines[shooter] = ["spider", spider]
		return shooter
	if _combat != null and _combat.drones != null:
		for d in _combat.drones.drones:
			if is_instance_valid(d.node) and d.node == shooter:
				_machines[shooter] = ["drone", d]
				return shooter
	for car: Variant in _cars:
		if is_instance_valid(car.node) and car.node == shooter:
			_machines[shooter] = ["car", car]
			return shooter
	return null


## Kämpft die Maschine noch und ist sie wach? Abgestürzt (Drohne CRASH), sterbend (Spinne), zerstört, ruhend oder von
## einem Agenten gekapert (Streifenwagen mit Insassen) -> nein, dann lässt der Kämpfer von ihr ab.
func _machine_alive(node) -> bool:
	if node == null or not is_instance_valid(node) or not _machines.has(node):
		return false
	var entry: Array = _machines[node]
	var ref = entry[1]
	match String(entry[0]):
		"drone":
			var drones = _combat.drones if _combat != null else null
			return drones != null and drones.alive(ref) and not bool(ref.asleep)
		"spider":
			var spiders = _combat.spiders if _combat != null else null
			return spiders != null and spiders.alive(ref) and not bool(ref.asleep)
		"car":
			# BESATZUNG: Ein Polizeiwagen, aus dem niemand mehr schießt (alle ausgestiegen), ist keine Maschine mehr – die
			# Kämpfer wenden sich den Beamten zu Fuß zu. Ohne PoliceCrews wie früher.
			return _cars.has(ref) and is_instance_valid(ref.node) and float(ref.health) > 0.0 and not bool(ref.asleep) \
				and ref.occupants.is_empty() and (_crew_brain() == null or (_cars[ref] as CarGun).inside > 0)
	return false


## Zielpunkt auf dem Rumpf: Drohne = Wagenmitte (drones.aim_point, Mitte des Trefferzylinders), Spinne = spiders.aim_point
## (Rumpfmitte, leicht angehoben), Streifenwagen = 0,5 m über dem Knoten (wie combat._current_aim).
func _machine_point(node) -> Vector3:
	var entry: Array = _machines[node]
	var ref = entry[1]
	match String(entry[0]):
		"drone":
			if _combat.drones != null:
				var at: Vector3 = _combat.drones.aim_point(ref)
				return at
		"spider":
			if _combat.spiders != null:
				var at: Vector3 = _combat.spiders.aim_point(ref)
				return at
	var pos: Vector3 = (node as Node3D).global_position
	return pos + (Vector3.UP * 0.5 if String(entry[0]) == "car" else Vector3.ZERO)


## Freie Sicht vom Auge auf den Rumpf einer Maschine – ein Strahl gegen die Gebäude wie in _can_see, aber ohne die
## Innenraum- und Insassenregeln für Figuren (eine Drohne steht in keinem Haus).
func _sees_machine(observer, eye: Vector3, hull: Vector3) -> bool:
	var from: Vector3 = _combat.lean_out(observer, eye, hull) if _combat != null else eye
	var query := PhysicsRayQueryParameters3D.create(from, hull, Config.LAYER_BUILDINGS)
	return get_viewport().world_3d.direct_space_state.intersect_ray(query).is_empty()


## Trifft dieser Prüfstrahl (combat._trace) genau die Maschine hinter node?
func _hits_machine(node, hit: Dictionary) -> bool:
	var entry: Array = _machines[node]
	match String(entry[0]):
		"drone":
			return hit.get("drone") == entry[1]
		"spider":
			return hit.get("spider") == entry[1]
		"car":
			return hit.get("car") == entry[1]
	return false


## Lebt das Ziel eines Kämpfers noch? Figuren über _alive, Maschinen über _machine_alive.
func _target_alive(target) -> bool:
	if target == null or not is_instance_valid(target):
		return false
	if _machines.has(target):
		return _machine_alive(target)
	return _alive(target)


## Wehrt sich diese Figur NICHT gegen die Maschine? Drohne und Streifenwagen sind Polizei, die Spinne Miliz: Polizei und
## Miliz (Bund, nach Fraktion – auch als Missionsfiguren) nie. Gegen eine Missionsspinne außerdem nicht ihre eigene Seite.
## SPINNE: Die Missionsseite geht vor (_allied fragt bei mission_team nur _same_faction) – eine Miliz- oder Polizeifigur der
## GEGENSEITE, auf die die Spinne schießt, wehrt sich. Und wen die Spinne nie beschießt (Spiegel von spiders._never_shoot:
## Fraktion "", Polizei, Kirche), der fängt auch nach einem Querschläger keinen einseitigen Zweikampf mit ihr an.
func _spares_machine(person, node) -> bool:
	if String(_machines[node][0]) != "spider":
		return _police_bloc(person)   # Drohne und Streifenwagen tragen nie mission_team
	if _allied(person, node):
		return true
	var faction := _faction_of(person)
	if faction == "" or faction == "police" or faction == "church":
		return true
	return not _has_mission_team(person) and not _has_mission_team(node) and _police_bloc(person)


## Trägt er eine Waffe, die diese Maschine treffen kann (MACHINE_KINDS)? Die Flamme nicht gegen die Drohne: combat._flame
## klemmt den Strahl auf rund 17° nach oben, und in 8 m Reichweite gibt es keinen Platz, von dem aus der Kegel ihren Rumpf
## in Flughöhe erreicht – der Flammenwerfer stünde nur darunter und verbrennte Treibstoff. Gegen Spinne und Wagen schon.
static func _can_fight_machines(person, kind: String) -> bool:
	var weapon_kind := String(WeaponStats.of(person.weapon_name).get("kind", ""))
	if kind == "drone" and weapon_kind == "flame":
		return false
	return weapon_kind in MACHINE_KINDS


## Dieser Bewaffnete greift attacker an, sobald er ihn sieht (z. B. Trupp einer Fraktionszentrale auf der Jagd).
func provoke(person, attacker) -> void:
	_provoke(person, attacker)


func _provoke(person, attacker) -> void:
	if person.persuaded_by != null:
		# Gefolgsmann: nur gegen Fremde, und nur, wenn er überhaupt kämpfen kann (Followers.FIGHT_KINDS). Multiplayer Stufe 3
		# (2026-11-18, Versus V5): ein Agent/Gefolgsmann eines FEINDLICHEN Teams ist für ihn ein Fremder (_foe)
		if (_is_squad_member(attacker) and not _foe(person, attacker)) or not Followers.can_fight_with(person.weapon_name):
			return
	var f: Fighter = _fighters.get(person)
	if f == null:
		f = _add_fighter(person)
	# Nur bei einer NEUEN Provokation: Ein Trupp, der alle zehn Sekunden erneut auf denselben Gejagten
	# angesetzt wird (faction_squads._provoke_members), haenge sonst ewig in der Reaktionszeit fest.
	# SICHTKEGEL: Auch wer freie Sicht HÄTTE, den Angreifer aber hinter sich hat (außerhalb Vision.in_cone), dreht sich erst
	# um – der Treffer von hinten. Bisher zählte nur der Sichtstrahl, und ein Getroffener feuerte im selben Bild über die
	# Schulter zurück. Die Gradrechnung kommt vor dem Strahl; im Gefecht (in_combat) ist der Kegel rundum.
	var eye: Vector3 = person.global_position + Vector3.UP * 1.5
	if _machines.has(attacker):
		# Maschine: ihren Rumpf suchen (kein _alive/_can_see – das sind Abfragen für Figuren)
		if not f.provoked.has(attacker) and f.target == null and _machine_alive(attacker):
			var hull: Vector3 = _machine_point(attacker)
			if not Vision.in_cone(person, hull) or not _sees_machine(person, eye, hull):
				f.react = maxf(f.react, REACT_TIME)
				f.react_from = hull
	elif not f.provoked.has(attacker) and f.target == null and _alive(attacker):
		var from: Vector3 = _presence(attacker)
		if not Vision.in_cone(person, from) or not _can_see(eye, attacker, person):
			f.react = maxf(f.react, REACT_TIME)
			f.react_from = from
	f.provoked[attacker] = PROVOKE_TIME
	f.think = 0.0


## Streifenwagen (mit Besatzung auch der Bulli) beschossen: Angreifer wird bekämpft, und die Besatzung überlegt gleich neu
## (Lagebild "under_fire", vielleicht raus).
func _on_car_damaged(car) -> void:
	if not _armed_car(car) or not is_instance_valid(car.node):
		return
	if _cars.has(car):
		var hit_gun: CarGun = _cars[car]
		hit_gun.hit_ms = Time.get_ticks_msec()
		hit_gun.decide_t = minf(hit_gun.decide_t, 0.2)
	# get_meta(name, null) kann den Standardwert nicht von "kein Standardwert" unterscheiden und meckert
	# dann in der Konsole – deshalb vorher fragen. Ohne Angreifer (Trümmer eines einstürzenden Hauses,
	# Feuer, Kettenexplosion) gibt es niemanden zu verfolgen.
	if not car.node.has_meta("last_attacker"):
		return
	var attacker = car.node.get_meta("last_attacker")
	var shooter_f: Fighter = _fighters.get(attacker) if is_instance_valid(attacker) else null
	if shooter_f != null and _cars.has(car) and (shooter_f.target == car.node or shooter_f.provoked.has(car.node)):
		# Ein Passant schießt GEZIELT auf die Streife zurück (_machine_attacked): Sie bleibt an ihm dran (_car_criminal
		# fragt provoked), auch wenn sein letzter Schuss länger als POLICE_SHOOTER_MEMORY_MS her ist. Querschläger anderer
		# Gefechte bleiben, wie sie waren.
		if not _cars[car].provoked.has(attacker):
			_cars[car].think = 0.0
		_cars[car].provoked[attacker] = PROVOKE_TIME
		return
	if not _is_squad_member(attacker):
		return
	if not attacker.has_method("set_disguised"):
		attacker = attacker.persuaded_by  # Gefolgsmann: sein Agent wird verfolgt
	if not _cars.has(car):
		_update_car(car, 0.0)
	_cars[car].provoked[attacker] = PROVOKE_TIME
	_cars[car].think = 0.0


## Streifenwagen/Bulli gegen attacker reizen wie nach einem Treffer (Groll seconds, sofort neu denken) – öffentlich für den
## Missions-Runner (feindliche Polizeifahrzeuge, Alarmweite: kurzer Groll, den sein Takt erneuert). Nur bewaffnete Wagen; ruhende
## rechnet npc_combat nicht (wecken!).
func provoke_vehicle(car, attacker, seconds := PROVOKE_TIME) -> void:
	if car == null or attacker == null or not is_instance_valid(attacker) or not _armed_car(car) or not is_instance_valid(car.node):
		return
	if not _cars.has(car):
		_update_car(car, 0.0)
	var gun: CarGun = _cars.get(car)
	if gun == null:
		return
	if not gun.provoked.has(attacker):
		gun.think = 0.0
	gun.provoked[attacker] = maxf(float(gun.provoked.get(attacker, 0.0)), seconds)


## Überzeugt: aufhören zu kämpfen, alte Feindschaften vergessen.
## Bekehrt: Gefecht beenden und den Eintrag neu anlegen lassen (rearm) – mit den Werten eines Bekehrten
## (FOLLOWER_SPREAD) und ohne alte Rechnungen (provoked).
func _on_persuaded(_agent, target) -> void:
	if _fighters.has(target):
		rearm(target)


## Waffe gewechselt (weapon_drops.take_for_follower): Die Kämpfer-Daten merken sich Waffe und Werte beim Anlegen
## (_add_fighter) – ohne das schösse ein Gefolgsmann, der die Uzi gegen einen Pulslaser getauscht hat, weiter mit
## Uzi-Werten. Also Feuer einstellen, Flammen- und Lanzeneffekt freigeben und den Eintrag löschen; _process legt
## ihn im nächsten Bild mit der neuen Waffe wieder an (oder gar nicht, wenn sie nicht zum Kämpfen taugt). Magazin,
## Nachladen und Hitze beginnen damit frisch.
func rearm(person) -> void:
	var f: Fighter = _fighters.get(person)
	if f == null:
		return
	if f.target != null or f.warn_agent != null or (is_instance_valid(person) and person.in_combat):
		_disengage(f)
	else:
		_cease_fire(f)
	_free_gun_fx(f.gun)
	_fighters.erase(person)


# ==============================================================================
#  HILFEN
# ==============================================================================

## Multiplayer Stufe 3 (2026-11-18, Versus V5): Gehören a und b verfeindeten Teams an (beide Spielerseite)? Mit einem Trupp oder im
## Koop immer false (Squads.is_multi kurzgeschlossen) – dann gelten die alten Regeln „der Trupp beschießt sich nicht“.
static func _foe(a, b) -> bool:
	return Squads.is_multi() and Squads.hostile(a, b)


func _is_squad_member(node) -> bool:
	if node == null or not is_instance_valid(node):
		return false
	if node.has_method("set_disguised"):
		return true
	var leader = node.get("persuaded_by")
	return leader != null and is_instance_valid(leader)


## Ein Passant, der selbst geschossen hat (kein Agent, kein Gefolgsmann, kein Streifenwagen).
static func _is_npc(node) -> bool:
	if node == null or not is_instance_valid(node) or node.has_method("set_disguised"):
		return false
	return node.get("weapon_name") != null and node.get("persuaded_by") == null


## Fraktion einer Figur; "" heißt keine (Zivilisten, Ärzte, Hostessen, Agenten, Gefolgsleute, Autos).
static func _faction_of(node) -> String:
	if node == null or not is_instance_valid(node):
		return ""
	if node.get("persuaded_by") != null:
		return ""  # Gefolgsleute gehören keiner Fraktion mehr an: Ein bekehrter Punk schießt auf Punks, sie auf ihn
	var role_value = node.get("role")
	if role_value == null:
		return ""
	var faction: String = Config.FACTION_OF_ROLE.get(role_value, "")
	return faction


## Dieselbe Fraktion? (Zeloten und Priester sind eine, Agenten gehören zu keiner.) Figuren derselben Seite einer
## Mission (Merkmal "mission_team") zählen ebenso: kein Vergeltungsfeuer, kein Schuss durch die eigenen Leute.
static func _same_faction(a, b) -> bool:
	if _same_mission_team(a, b):
		return true
	var faction := _faction_of(a)
	return faction != "" and faction == _faction_of(b)


## Beide gehören derselben Seite einer Mission an (mission_runner.gd: "hostile", "neutral", "civilian").
static func _same_mission_team(a, b) -> bool:
	if a == null or b == null or not is_instance_valid(a) or not is_instance_valid(b):
		return false
	if not a.has_meta("mission_team") or not b.has_meta("mission_team"):
		return false
	return str(a.get_meta("mission_team")) == str(b.get_meta("mission_team"))


## BUND (Nutzer 2026-10-06, Config.ALLIED_FACTIONS): Gehören beide zur selben oder zu verbündeten Fraktionen (Polizei +
## Miliz)? Nur fürs Gefecht – kein Beschuss untereinander, nicht durcheinander hindurch, keine Vergeltung, gegenseitige
## Hilfe. Ist einer von beiden eine Figur einer Mission, entscheidet allein _same_faction: Der Autor setzt die Seiten.
static func _allied(a, b) -> bool:
	if _has_mission_team(a) or _has_mission_team(b):
		return _same_faction(a, b)
	if _same_faction(a, b):
		return true
	return _allied_factions(_faction_of(a), _faction_of(b))


## Dieselbe oder eine verbündete Fraktion (Schlüssel aus Config.FACTION_OF_ROLE)? "" ist mit niemandem verbündet.
static func _allied_factions(fa: String, fb: String) -> bool:
	if fa == "" or fb == "":
		return false
	if fa == fb:
		return true
	var friends: Array = Config.ALLIED_FACTIONS.get(fa, [])
	return friends.has(fb)


## Gehört diese Figur zur Polizei oder zu ihren Verbündeten (Miliz)? Gefolgsleute nie (_faction_of).
static func _police_bloc(node) -> bool:
	return _allied_factions(_faction_of(node), "police")


static func _has_mission_team(node) -> bool:
	return node != null and is_instance_valid(node) and node.has_meta("mission_team")


## Ein Agent des Trupps (nicht das Gefolge)?
static func _is_agent(node) -> bool:
	return node != null and is_instance_valid(node) and node.has_method("set_disguised")


## SPIELERFRAKTION: Gehört diese Figur zur verbündeten Stadtfraktion des Spielers (PlayerFaction.ally – Kirche: Zeloten und
## Priester, Unguided: Punks)? Als EuroCorp nie (erster Vergleich, sonst nichts). Gefolgsleute haben keine Fraktion mehr
## (_faction_of), und eine Figur, die der Autor einer Mission FEINDLICH gesetzt hat ("mission_hostile"), ist kein Verbündeter –
## die Einstellung des Autors gewinnt. Neutrale Figuren einer Mission zählen nach ihrer Rolle.
## Multiplayer Stufe 0 (2026-11-17): side_faction = Fraktion der Spielerseite, um die es geht (Squads.faction_of des Agenten bzw.
## Gefolgsmanns); "" = PlayerFaction.current wie bisher. Dasselbe für _side_enemy und _spares_squad.
## E4a (2026-11-23), Vertrag e4 5.3: Rückfall "" = PlayerFaction.city_key() (FACTIONS: NEUTRAL – die Stadt sieht EUROCORP; sonst current)
static func _side_ally(person, side_faction := "") -> bool:
	var side: String = side_faction if side_faction != "" else PlayerFaction.city_key()
	if side == PlayerFaction.EUROCORP:
		return false
	var faction := _faction_of(person)
	if faction == "" or person.has_meta("mission_hostile"):
		return false
	return faction == PlayerFaction.ally(side)


## SPIELERFRAKTION: Gehört diese Figur zu einer Stadtfraktion, die die Seite des Spielers bekämpft (PlayerFaction.enemies –
## Kirche: EuroCorp ("syndicate") und Unguided; Unguided: EuroCorp, Kirche, Miliz)? Als EuroCorp nie.
## E4a (2026-11-23), 5.3: Rückfall "" = PlayerFaction.city_key() wie _side_ally
static func _side_enemy(person, side_faction := "") -> bool:
	var side: String = side_faction if side_faction != "" else PlayerFaction.city_key()
	if side == PlayerFaction.EUROCORP:
		return false
	var faction := _faction_of(person)
	return faction != "" and PlayerFaction.enemies(side).has(faction)


## Schont dieser Kämpfer den Trupp? Ein Verbündeter, der gerade NICHT einen von uns bekämpft (gereizt oder bei HÖCHSTER
## FAHNDUNG ist der Agent sein Ziel – dann gilt der Trupp für ihn wie für jeden Gegner). Er schießt nicht durch Agenten
## hindurch (_clear_shot) und hält Flächenwaffen zurück wie das Gefolge (_endangers_squad).
func _spares_squad(f: Fighter, side_faction := "") -> bool:
	var side: String = side_faction if side_faction != "" else PlayerFaction.current
	if side == PlayerFaction.EUROCORP:
		return false
	return _side_ally(f.person, side) and not _is_squad_member(f.target)


## Multiplayer Stufe 0 (2026-11-17): Schont dieser Kämpfer IRGENDEINE Spielerseite (Verbündeter der Fraktion eines der Trupps)?
## Mit einem Trupp genau _spares_squad(f) – ohne Schleife.
func _spares_any_side(f: Fighter) -> bool:
	if not Squads.is_multi():
		return _spares_squad(f)
	for sq in Squads.squads():
		if _spares_squad(f, Squads.faction_of_player(int(sq.player))):
			return true
	return false


## Multiplayer Stufe 0 (2026-11-17), nur bei mehreren Trupps gefragt: Schont dieser Kämpfer diesen Agenten/Gefolgsmann? Ein
## Gefolgsmann (auch eine HQ-Wache) schont sein eigenes Team (Squads.same_side), ein Verbündeter die Seite, mit deren Fraktion er
## verbündet ist.
func _protects(f: Fighter, member) -> bool:
	if f.person.persuaded_by != null:
		return Squads.same_side(member, f.person)
	return _spares_squad(f, Squads.faction_of(member))


## Alarmradius einer feindlichen Figur einer Mission (Merkmal "mission_hostile"), 0 für alle anderen.
static func _mission_alert(person) -> float:
	if person == null or not person.has_meta("mission_hostile"):
		return 0.0
	return float(person.get_meta("mission_hostile"))


static func _alive(node) -> bool:
	return node != null and is_instance_valid(node) and not node.is_dead and not node.displaced


## Wo ein Ziel für Sicht, Abstand und Zielen steht: walker.presence_point() – für Insassen der Wagen (im
## Flugwagen 25 m über der Straße), sonst die Füße. Ein Ziel ohne die Abfrage zählt mit seiner Position.
static func _presence(target) -> Vector3:
	if target.has_method("presence_point"):
		var at: Vector3 = target.presence_point()
		return at
	var pos: Vector3 = target.global_position
	return pos


## Sitzt das Ziel in einem Wagen (Auto, Flugwagen)?
static func _riding(target) -> bool:
	return target.get("in_vehicle") != null


## Freie Sicht (keine Gebäude) von eye auf target. Steht das Ziel HÖHER, wird auf den Kopf statt auf die
## Brust geprüft: Wer hinter einer 1,1-m-Brüstung steht, zeigt von unten gesehen nur den Oberkörper – ein
## Strahl auf Brusthöhe schlüge immer in der Brüstung ein und niemand schösse je zurück. Ob er dabei
## dicht an der Kante oder weit dahinter steht, entscheidet der Strahl selbst, und genau so soll es sein.
##
## NACH UNTEN wird von dort geschaut, wo auch geschossen wird: über die eigene Kante gelehnt (combat.lean_out),
## genau wie _clear_shot es tut. Ohne diese Zeile sah ein DACHPOSTEN sein eigenes Deck als Wand und bekam nie
## ein Ziel – gemessen: ein gesuchter Agent stand 5 m vor Building_635 (Posten 24 m darüber, Gewehr mit 70 m
## Reichweite) 30 Sekunden lang unbehelligt, der Kämpfer meldete durchgehend „kein Ziel“. Die Schussprüfung
## dahinter wäre frei gewesen, sie wurde nur nie erreicht: _choose_target steigt schon hier aus. Damit waren
## alle 16 Dachposten der Stadt reine Deko, und Wunsch (3) hing allein an den Fensterposten.
## Kostet nichts, solange das Ziel nicht mindestens Config.LEAN_MIN_DROP tiefer liegt – dann kehrt lean_out
## sofort zurück, ohne einen Strahl zu ziehen.
## Freie Sicht von einer Figur auf eine andere. Oeffentlich fuer faction_squads.gd: Die Zentrale erfaehrt
## den genauen Ort eines Angreifers nur, wenn ihn wirklich jemand gesehen hat.
func has_line_of_sight(observer, target) -> bool:
	if observer == null or not is_instance_valid(observer) or not _alive(target):
		return false
	return _can_see(observer.global_position + Vector3.UP * 1.5, target, observer)


## INSASSEN: Geschaut wird auf den Wagen (presence_point, knapp über der Mitte plus RIDER_SIGHT_LIFT, damit ein
## Bodenwagen nicht hinter jedem Poller verschwindet), und die Innenraum-Regel gilt für sie nicht – wer im Auto
## oder Flugwagen sitzt, ist draußen (building_interiors führt ihn auch so).
func _can_see(eye: Vector3, target, observer = null) -> bool:
	var riding := _riding(target)
	var at: Vector3 = _presence(target)
	var lift: float = HIGH_AIM if at.y > eye.y else 1.1
	if riding:
		lift = RIDER_SIGHT_LIFT
	var to: Vector3 = at + Vector3.UP * lift
	var on_stairs := not riding and _on_stairs(target)
	if not riding and not on_stairs and interiors != null and not _exposed_high(target) \
			and not interiors.visible_inside(target, observer, eye.distance_to(to)):
		return false
	var from: Vector3 = _combat.lean_out(observer, eye, to) if _combat != null else eye
	# AUF DER KIOSKTREPPE (Nutzer 2026-10-20: auf der Treppe zielen, feuern und getroffen werden) zählt auch der Boden: Sonst sähe man
	# sie durch die Erde. Gehäuse (voller Quader, optisch offen) und Boden IM Schacht der Bahn halten den Blick dagegen nicht auf –
	# wie combat._stair_through für die Schüsse.
	var mask := Config.LAYER_BUILDINGS | (Config.LAYER_GROUND if on_stairs else 0)
	var query := PhysicsRayQueryParameters3D.create(from, to, mask)
	var space := get_viewport().world_3d.direct_space_state
	var hit := space.intersect_ray(query)
	if hit.is_empty() or not on_stairs:
		return hit.is_empty()
	for _skip in 4:
		var body := hit.get("collider") as CollisionObject3D
		if body == null:
			return false
		var housing := body.has_meta("entrance")
		if not housing and (body.collision_layer & Config.LAYER_GROUND) == 0:
			return false
		if not bool(target.call("script_shaft_has", hit["position"], housing)):
			return false
		# hinter dem Treffer weiter (nicht den ganzen Körper ausnehmen: die Bodenplatte ist EIN Körper für die ganze Stadt)
		var dir := (to - from).normalized()
		var next: Vector3 = (hit["position"] as Vector3) + dir * 0.05
		if (to - next).dot(dir) <= 0.0:
			return true
		query = PhysicsRayQueryParameters3D.create(next, to, mask)
		query.hit_from_inside = false
		hit = space.intersect_ray(query)
		if hit.is_empty():
			return true
	return false


## Geht diese Figur gerade eine Kiosktreppe (walker.is_on_script_path)? Dann ist sie weder „im Haus“ noch hinter Erde: Der Schacht
## ist offen, sie steht im Kiosk (visible_inside gilt nicht).
static func _on_stairs(target) -> bool:
	return target != null and is_instance_valid(target) and target.has_method("is_on_script_path") \
		and bool(target.call("is_on_script_path"))


## Steht das Ziel oben im Gebäude – auf einem Obergeschoss oder auf dem Dach? Dann gilt die Innenraum-Regel
## nicht (visible_inside: von draußen erkennt man jemanden im Haus nur aus der Nähe). Wer am Fenster oder an
## der Brüstung steht, ist von der Straße aus zu sehen, sonst schösse niemand zurück und das Dach wäre ein
## sicherer Platz. Die Abfrage kommt defensiv über has_method: Sie entsteht mit den begehbaren Dächern und
## darf hier nicht vorausgesetzt werden.
func _exposed_high(target) -> bool:
	if _stationary(target):
		return true  # Posten stehen auf einem Sims oder Dach im Freien, nicht im dunklen Innenraum
	if interiors == null:
		return false
	if interiors.has_method("is_rooftop") and interiors.is_rooftop(target):
		return true
	# Levels.is_upper statt „>= 1“: Die Kellerebenen (intern 28/29) sind auch „>= 1“ – sonst stünde wer im Keller „am
	# Fenster“ und würde durch die Erde von der Straße aus gesehen und beschossen.
	if interiors.has_method("level_of"):
		return Levels.is_upper(int(interiors.level_of(target)))
	if interiors.has_method("floor_of"):
		return Levels.is_upper(int(interiors.floor_of(target)))
	return false


## Steht diese Figur auf einem festen Platz (characters/lookouts.gd setzt das Merkmal „lookout“)? Ein Posten
## am Fenstersims oder auf dem Dach darf im Gefecht weder losrennen noch sein hold_still verlieren: Sein Weg
## nach unten ginge über den Fahrstuhl, die Etagen-Navigation kennt keinen Punkt auf der Straße, und er liefe
## gegen die eigene Wand – oder vom Dach. Er bleibt stehen und schießt, sobald es reicht.
static func _stationary(person) -> bool:
	# Ein bekehrter Posten ist keiner mehr: Er geht mit dem Trupp und darf im Gefecht laufen.
	return person != null and is_instance_valid(person) and person.has_meta("lookout") \
		and person.get("persuaded_by") == null


static func _facing(person, point: Vector3) -> bool:
	var forward: Vector3 = -person.global_transform.basis.z
	var to := Vector3(point.x - person.global_position.x, 0.0, point.z - person.global_position.z)
	if to.length_squared() < 0.25:
		return true
	return Vector2(forward.x, forward.z).normalized().dot(Vector2(to.x, to.z).normalized()) > 0.9


static func _flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## Waagerechter Mindestabstand, den ein Schütze braucht, um zu einem Ziel über sich hinaufzielen zu können
## (MAX_UP_ANGLE) – 0, wenn das Ziel nicht nennenswert höher steht. Die EINE Stelle, an der dieser Winkel
## in Meter umgerechnet wird: Kämpfer zu Fuß (Anlaufplatz) und Streifenwagen (Zielwahl) benutzen sie beide.
static func _stand_off(from: Vector3, to: Vector3) -> float:
	var rise: float = to.y - from.y
	return 0.0 if rise <= HIGH_TARGET else rise / tan(deg_to_rad(MAX_UP_ANGLE))


static func _count_down(timers: Dictionary, delta: float) -> void:
	for key in timers.keys():
		timers[key] -= delta
		if timers[key] <= 0.0 or not is_instance_valid(key):
			timers.erase(key)


static func _free_gun_fx(gun) -> void:
	if gun.orb != null and is_instance_valid(gun.orb):
		gun.orb.queue_free()   # Leuchtkugel einer halben Ladung (combat._charge_feedback)
		gun.orb = null
	if gun.flame != null and is_instance_valid(gun.flame):
		gun.flame.queue_free()
	if gun.lance != null and is_instance_valid(gun.lance):
		gun.lance.queue_free()
