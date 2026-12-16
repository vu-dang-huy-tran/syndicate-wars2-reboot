extends Node
## faction_squads.gd – Zentralen und Einsatztrupps der Fraktionen.
## Jede Fraktion hat in der Stadt eine Zentrale (Gebäude mit Leuchtschrift auf dem Dach und farbigem Licht an der
## Tür): Polizeizentrale, Unguided-Versteck, Miliz-Kaserne, Tempel der Church of the New Epoch und die Zentrale
## eines fremden Syndikats. Vor jeder Zentrale steht ein Trupp Wache.
##   Polizei:         Wird ein Agent GESUCHT (notoriety.gd), rückt der Trupp der Polizeizentrale aus. Bei HÖCHSTER
##                    FAHNDUNG oder mehreren Gesuchten schickt die Zentrale weitere Trupps (mit Taschenlampen).
##   Alle Fraktionen: Greift jemand ihre Leute aus der Ferne an (außer Reichweite der Getroffenen), schickt die
##                    Zentrale ihren Trupp los und jagt den Angreifer, bis die Spur kalt ist.
## Einsatz: zum zuletzt bekannten Ort laufen, dann ein Gebäude nach dem anderen durchsuchen (Tür sichern, ein Beamter
## bleibt als Wache draußen, das Team teilt sich im Innenraum auf). Ist alles in der Nähe durchsucht, streifen sie
## umher und fangen von vorn an. Sichtungen lenken die Trupps um; sieht einer den Gesuchten, übernimmt npc_combat.gd
## das Gefecht und die anderen kommen zur Unterstützung. Danach kehren die Trupps in ihre Zentrale zurück
## (Verstärkungen verschwinden darin).
## Nachschub: Gefallene Wachen ersetzt die Zentrale nach und nach – alle Config.GARRISON_RESPAWN Sekunden bestellt
## sie GENAU EINE neue Wache, und die kommt nicht aus dem Haus, sondern per Space-Shuttle (dropship.gd): Es
## landet neben der Zentrale, die Wache steigt aus und läuft auf ihren Posten. Solange ein Shuttle unterwegs ist,
## wird kein zweites bestellt. Obergrenze ist immer die Sollstärke aus FACTIONS[...]["units"] – mehr Wachen
## bekommt eine Zentrale nie, auch nicht, wenn sich der Trupp während des Flugs verändert hat (beim Aussteigen
## wird alles noch einmal geprüft). Eine eingestürzte Zentrale bekommt kein Shuttle mehr: Dorthin wird niemand
## gebracht. Ruhende Wachen gelten nicht als gefallen, sonst würde die Zentrale volllaufen, während der Spieler
## weit weg ist. Nur der Nachschub fliegt – beim Stadtaufbau stehen die Wachen sofort auf ihren Posten.
## Zurückgebliebene (2026-10-01): Hängt ein Mitglied beim Marsch trotz allem fest (walker._watch_jam kommt nicht frei, gemessen:
## Hausecke, Türpfosten, Kübelinsel), setzt _rescue_stragglers es als LETZTE INSTANZ neben den Trupp – nur, wo es niemand sieht.
## Marschkolonne (Nutzerwunsch 2026-09-30: „Checke, dass jeder Squad zusammen läuft“): Jeder weite STRASSENMARSCH
## eines Trupps – Ausrücken, Streife, Rückkehr, Anmarsch zur Tür, Unterstützung – läuft über march_column.gd: Der dem
## Ziel nächste führt, die anderen gehen in seiner Spur, er wartet auf Nachzügler (siehe _move_formation).
## ENDLOSER NACHSCHUB (2026-10-06, Plan H4): Jede Fraktion schickt Trupps aus ihrer Zentrale, solange sie einen Agenten
## jagt – höchstens MAX_SQUADS_PER_HQ zugleich, tote Trupps ersetzt sie nach REPLACE_DELAY. Gejagt wird nur auf BELEG
## (_note_hunt): Angriff auf ein Mitglied, ein Mitglied bekämpft einen Agenten (npc_combat.hunters_of_squad), eine
## Spinne des freien Spiels hat ihn als Hauptziel, Polizei: GESUCHT (_check_wanted). Ein bloß existierender Trupp ist
## kein Beleg – sonst liefe die Jagd ewig. Missionsfiguren und eine von der Tarnung getäuschte Fraktion liefern keine.
## NACHSCHUB-SPERRE (_hq_supplies): Radar auf dem Dach gehackt oder zerstört (hq_radar.gd) oder Zentrale zerstört
## (destruction.is_body_destroyed – auch ausgebrannte Ruinen-Kerne) – dann kommt NICHTS mehr: keine Trupps, keine
## Wachen per Shuttle, keine Fraktionsleute für die Straße (hq_door), keine Polizeidrohnen. Wer da ist, kämpft weiter.
## KELLER UND VERSIEGELTE HÄUSER (Etappe 4 des Plans „Keller, Kellereingänge, Tunnel und Brücken“, 2026-10-20): Eine Razzia fährt
## auch in die Keller (B2/B1, intern 28/29) – sie stehen im Etagenplan (_plan_levels), sortiert nach Levels.rank: von ganz unten
## nach oben, das Dach zuletzt; mit frischem Hinweis die gemeldete Ebene zuerst, dann nach Abstand. Die KI nimmt nur Haustür und
## Aufzug (final.md E5: keine Kiosks, keine Tunnel). Ein Haus, dessen Straßentüren ALLE versiegelt sind (building_interiors.
## all_sealed – Nutzer: „sodass manche Gebäude nur durch Tunnel zu erreichen sind“), ist für einen Trupp deshalb tabu: keine Tür
## (_entry_door null), abgehakt wie ein Haus ohne Gehweg vor der Tür, weiter mit dem nächsten – eine Prüfung je Hausauswahl, kein
## Anrennen gegen die Wand. Teilweise versiegelte Häuser brauchen hier nichts: building_interiors hält dann in door_normal/
## extra_doors nur noch die OFFENEN Türen. Eine Zentrale entsteht nie in einem Haus ohne offene Tür (_hq_shut) – übersprungen,
## ohne die Würfelfolge der Zentralenwahl zu verschieben (die anderen Zentralen bleiben, wo sie waren).

signal dispatched(hq_name: String, agent)
signal search_started(agent, position: Vector3)
## Nachschub einer Zentrale gekappt oder ihr Zustand geändert. what: "radar_hacked" | "radar_destroyed" | "hq_destroyed".
signal hq_status_changed(key: String, what: String)

const Config = preload("res://scripts/config.gd")
const Probe = preload("res://scripts/util/perf_probe.gd")   # Stoppuhr der Messläufe (SW2_AI_PROF=1), sonst stumm
const LifeSeed = preload("res://scripts/world/life_seed.gd")   # Saat des Stadtlebens (je Karte, im Editor änderbar)
const Levels = preload("res://scripts/world/levels.gd")   # Ebenen-Namen der Türtafel (Keller BASEMENT n)
const MeshFactory = preload("res://scripts/util/mesh_factory.gd")
const Terrain = preload("res://scripts/world/terrain.gd")
const Vision = preload("res://scripts/characters/vision.gd")
const Walker = preload("res://scripts/characters/walker.gd")   # ohne feste Polygon-Grenze (Engine-Fehler, siehe walker.jam_path)
## Freie Karte (city.base = "freeform"): Häuser mit Fraktionsfahne, Abstand zum Trupp-Start (_place_headquarters_freeform)
const FreeformRuntime = preload("res://scripts/world/freeform/freeform_runtime.gd")
## Radar auf dem Dach jeder Zentrale (zerstörbar nur durch Explosion, hackbar auf dem Dach)
const HqRadar = preload("res://scripts/world/hq_radar.gd")
## PAUSEN (Nutzer 2026-10-13: „Jeder macht mal zyklisch 'ne Pause. Außer meine Agents.“): Wachen an der Tür und vor den Mauern
## melden sich bei breaks.gd an (_register_break). Höchstens ein Drittel einer Wache ist zugleich weg (aufgerundet), nie während
## einer Fahndung, Jagd, eines Absuchens oder eines Gefechts der Zentrale; ein leerer Posten ist ein Fenster für den Spieler.
const BreakRoles = preload("res://scripts/characters/break_roles.gd")
## Multiplayer Stufe 0 (2026-11-17): Agenten ALLER Trupps (Startplatz, Fahndung, Abstände, Ruhe der Wachen). _in_view bleibt,
## wie es ist (Kamerapfad vermutlich tot – Reparatur entscheiden die Nutzer).
const Squads = preload("res://scripts/net/squads.gd")
const GUARD_BREAK_SHARE := 1.0 / 3.0

enum State { GUARD, ARRIVE, SEARCH, PATROL, RETURN }
## SWEEP (Nutzer 2026-10-11: „Die Verstärkung, die durch einen Leichenfund geholt wird, jagt nicht, sondern sucht die Gegend
## dort ab, sofern keine Fahndung anliegt.“): Absuchen ohne Ziel – kein gejagter Agent (agent = null), Häuser und Straßen um
## den Fundort, SWEEP_TIME lang, dann heim (report_body, _dispatch_sweep).
enum Mission { NONE, WANTED, HUNT, SWEEP }
## Unterzustände einer Durchsuchung (State.SEARCH). Ein eigener STATE wäre falsch: squad.state wird an fünf
## weiteren Stellen gelesen und heißt für die alle "im Gebäude" – egal, ob der Trupp gerade läuft, am Aufzug
## wartet oder fährt. squad.step bleibt damit der Wegpunkt INNERHALB einer Etage; eine zweite Bedeutung
## ("-1 = zur Tür") verträgt er nicht mehr, sobald zwischen zwei Etagen ein Sammeln, eine Fahrt und am Ende
## ein Abstieg liegen.
enum Phase { DOOR, SWEEP, LIFT, RIDE, EXIT }
## Was NACH dem Verlassen des Gebäudes geschieht. Nötig, weil ein Trupp im 5. OG nicht umdisponieren kann:
## Seine Navigation ist dort die Etagen-Karte, und auf der liegt kein einziger Punkt der Stadt. Ein
## Straßenziel hieße: losrennen, gegen die Fassade laufen, bis ein Zeitzähler ihn erlöst.
enum After { NEXT, GOAL, HOME }

## Zentralen: Name, Mitglieder (Rolle + Waffe), Lebenspunkte, Farbe, Waffen der Wachen gezogen?
## HIER steht das schwere Gerät, nicht auf der Straße (crowd_spawner.ARSENAL): Die Kaserne führt den
## Raketenwerfer, das fremde Syndikat die Gravitonkanone, das Versteck der Unguided den Werfer und den
## Flammenwerfer. Die Polizeizentrale bleibt bei Dienstwaffen – eine Streife mit Sprengstoff wäre kein
## härterer Gegner, sondern ein kaputtes Stadtbild.
const FACTIONS := {
	"police": {"name": "POLICE HQ", "short": "POLICE HQ", "color": Color(0.3, 0.55, 1.0), "health": 70.0, "guard_drawn": false,
		"units": [[Config.ROLE_POLICE, "uzi"], [Config.ROLE_POLICE, "uzi"], [Config.ROLE_POLICE, "uzi"], [Config.ROLE_POLICE, "uzi"]]},   # nur Uzi (Nutzer 2026-10-21)
	"unguided": {"name": "UNGUIDED HIDEOUT", "short": "UNGUIDED HQ", "color": Color(0.85, 0.3, 1.0), "health": 50.0, "guard_drawn": false,
		"units": [[Config.ROLE_PUNK, "uzi"], [Config.ROLE_PUNK, "flamer"], [Config.ROLE_PUNK, "uzi"], [Config.ROLE_PUNK, "launcher"]]},
	"militia": {"name": "MILITIA BARRACKS", "short": "MILITIA HQ", "color": Color(0.45, 0.95, 0.3), "health": 80.0, "guard_drawn": true,
		"units": [[Config.ROLE_SOLDIER, "minigun"], [Config.ROLE_SOLDIER, "launcher"], [Config.ROLE_SOLDIER, "pulse_laser"], [Config.ROLE_SOLDIER, "minigun"]],
		# Wachposten VOR den Mauern der Kaserne (barracks.gd Meta outer_posts; Nutzer 2026-10-08: „mehr wachen vor den mauern“):
		# eigene Posten, nicht Teil des Stammtrupps – sie rücken nie aus. Kein Raketenwerfer: Vor der Mauer stünde die Straße im Feuer.
		"outer_units": [[Config.ROLE_SOLDIER, "minigun"], [Config.ROLE_SOLDIER, "pulse_laser"], [Config.ROLE_SOLDIER, "minigun"],
			[Config.ROLE_SOLDIER, "pulse_laser"], [Config.ROLE_SOLDIER, "minigun"], [Config.ROLE_SOLDIER, "pulse_laser"],
			[Config.ROLE_SOLDIER, "minigun"], [Config.ROLE_SOLDIER, "pulse_laser"]]},
	"church": {"name": "TEMPLE OF THE NEW EPOCH", "short": "CHURCH HQ", "color": Color(1.0, 0.85, 0.45), "health": 55.0, "guard_drawn": false,
		"units": [[Config.ROLE_ZEALOT, "electron_mace"], [Config.ROLE_ZEALOT, "pulse_laser"], [Config.ROLE_ZEALOT, "electron_mace"], [Config.ROLE_PRIEST, "plasma_lance"]]},
	"syndicate": {"name": "RIVAL SYNDICATE", "short": "SYNDICATE HQ", "color": Color(0.3, 1.0, 0.65), "health": 100.0, "guard_drawn": true,
		"units": [[Config.ROLE_RIVAL_AGENT, "graviton_gun"], [Config.ROLE_RIVAL_AGENT, "launcher"], [Config.ROLE_RIVAL_AGENT, "pulse_laser"]]},
}
const FACTION_OF_ROLE := {
	Config.ROLE_POLICE: "police", Config.ROLE_PUNK: "unguided", Config.ROLE_SOLDIER: "militia",
	Config.ROLE_ZEALOT: "church", Config.ROLE_PRIEST: "church", Config.ROLE_RIVAL_AGENT: "syndicate",
}

const HQ_SEED := 7717
const HQ_MIN_START_DISTANCE := 45.0  # keine Zentrale direkt am Startpunkt der Agenten
## Freie Karte: so lange nach "Navigation bereit" wird höchstens auf die ersten Passanten gewartet. Eine selbst
## gezeichnete Stadt darf ohne Gehwege sein (0 Passanten) – ohne diese Frist stünden ihre Zentralen nie.
const FREEFORM_PEDESTRIAN_WAIT := 5.0
const REMOTE_ATTACK_RANGE := 16.0    # Angriff aus dieser Entfernung (oder weiter) alarmiert die Zentrale
const WITNESS_REACH := 20.0          # so weit um das Opfer herum wird nach einem Zeugen des Schusses gesucht
## Hat NIEMAND den Schuetzen gesehen, kennt die Zentrale nur die RICHTUNG, aus der gefeuert wurde. Der
## Trupp rueckt dann auf einen Punkt in dieser Richtung aus und durchsucht von dort aus die Haeuser. Der
## Fehler waechst mit dem Abstand (BLIND_TIP mal Abstand, gedeckelt): Bei 15 m liegt die Meldung 6 m
## daneben, bei 60 m schon 20 m – ein Schuetze vom Dach bleibt damit erst einmal unentdeckt, statt dass
## die halbe Fraktion im selben Augenblick vor seiner Tuer steht.
const BLIND_TIP := 0.4
const BLIND_TIP_MAX := 20.0
const HUNT_COLD_TIME := 75.0         # so lange ohne Kontakt, dann ist die Spur kalt
const MAX_WANTED_SQUADS := 3
## ENDLOSER NACHSCHUB: höchstens so viele Trupps einer Zentrale gleichzeitig im Einsatz (GESUCHT und Jagd teilen sich
## das Limit), Abstand zwischen zwei Aussendungen, Wartezeit nach einem ausgelöschten Trupp, und global höchstens so
## viele erzeugte Verstärkungstrupps (Stammtrupps zählen nicht) – Bildzeit: je Trupp vier wache Figuren.
const MAX_SQUADS_PER_HQ := 3
const SWEEP_TIME := 90.0       # Absuchen nach einem Leichenfund: so lange sucht der Trupp die Gegend ab, dann heim
const SWEEP_OVERTIME := 60.0   # ... ein angefangenes Haus wird fertig durchsucht, aber höchstens so viel länger
const SWEEP_JOIN := 30.0       # sucht schon ein Trupp dieser Zentrale so nah am Fundort, wird nur seine Zeit verlängert
const SWEEP_SCAN_TICK := 0.5   # so oft schaut ein Absuch-Trupp, wen er scannen sollte (sweep_scans.find_target)
const DISPATCH_INTERVAL := 5.0
const REPLACE_DELAY := 8.0
const MAX_REINFORCEMENTS := 5
const HUNT_NOTE_MS := 500            # Angriffe ohne Zeugen: höchstens so oft wird der Ort neu geschätzt (Sichtprüfungen)
## Freie Karte/Ersatzhaus: Schriftzug über dem Dach so hoch, dass er über dem Radar (3 m) steht
const ROOF_LABEL_LIFT := 4.6
const DISPATCH_DELAY := 3.0          # so lange nach Fahndungsbeginn rückt der erste Trupp aus
const REINFORCE_TIME := 40.0         # HÖCHSTE FAHNDUNG: so oft kommt ein weiterer Trupp dazu
const SIGHTING_MAX_AGE := 60.0       # ältere Hinweise zählen nicht mehr
const TIP_ERROR := 10.0              # ohne Sichtung: ungefährer Hinweis auf den Aufenthaltsort
const SEARCH_RADIUS := 38.0
const ARRIVE_DISTANCE := 3.5
const NEW_GOAL_DISTANCE := 8.0       # so weit muss eine Sichtung entfernt sein, um die Suche umzulenken
## ETAGE: So frisch muss eine Sichtung sein, damit der Trupp DIREKT in ihre Etage fährt. SIGHTING_MAX_AGE
## (60 s) ist dafür viel zu lang – in einer Minute ist der Gesuchte zwei Etagen weiter, und dann ist
## Durchkämmen das bessere Verfahren. Der ORT bleibt trotzdem 60 s gültig: Das Haus verlässt man langsamer
## als die Etage.
const LEVEL_TIP_MAX_AGE := 20.0
## Einstiegsumkreis für Nachzügler und Zurückgebliebene: größer als jeder Grundriss. Ob jemand im richtigen
## Haus auf der richtigen Etage steht, prüft _lift_info ohnehin – der Umkreis soll nur nicht der Grund sein,
## warum ein Trupp sich auf zwei Etagen verteilt.
const STRAY_REACH := 60.0
const ROOM_POINT_TIME := 5.0         # höchstens so lange je Wegpunkt im Gebäude
const DOOR_TIMEOUT := 40.0
const PATROL_RADIUS := 22.0
const RUN_SPEED := 1.5
const SEARCH_SPEED := 1.0
const REPATH := 0.8
const SUPPORT_RANGE := 30.0          # Wachen helfen Kameraden, die so nah an der Zentrale kämpfen
const STUCK_TIME := 2.5              # so lange ohne Vorankommen, dann ein Stück ausweichen
## LETZTE INSTANZ gegen Zurückgebliebene (_rescue_stragglers). Anlass 2026-10-01 (Nutzer „Squads sollen zusammen laufen“): Auf
## dem Rückweg des Unguided-Trupps stand ein Mitglied 45 s+ am selben Fleck (Spreizung Median 15,6 m, Max 26,8 m), ähnlich
## „90 s an der Tür des durchsuchten Hauses“ und ein Führender 87 s an einer Ecke. URSACHE: Gehweg-Netzkante direkt auf der
## Fassade (siehe city_navigation.FACADE_CLEARANCE) – die Kapsel stößt an Ecke/Pfosten, und walker._watch_jam, das sie befreien
## soll, bekam kein Budget. Das ist behoben; diese Sicherung fängt, was trotzdem klemmt (Kübelinsel, Müll, Fahrzeug im Weg),
## ohne nach der Ursache zu fragen: Wer RESCUE_TIME Sekunden nicht RESCUE_MOVE m vorankommt und dabei mehr als RESCUE_FAR
## vom nächsten Kameraden steht (oder RESCUE_STALL Sekunden lang, egal wie nah, während sein Ziel noch weit ist), wird versetzt –
## zum Kameraden bzw. RESCUE_HOP m den Weg entlang. Nur wenn weder Start noch Ziel im Bild der Kamera liegen.
const RESCUE_CLOCK := 0.5            # so oft (Sekunden) wird gemessen – eine Abstandsrechnung je Mitglied
const RESCUE_TIME := 8.0
const RESCUE_FAR := 12.0
const RESCUE_MOVE := 1.0
const RESCUE_STALL := 20.0
const RESCUE_GOAL := 6.0             # Ziel näher als das: der Marsch ist praktisch zu Ende, kein Sprung
const RESCUE_HOP := 6.0
const RESCUE_MATE := 1.6             # so weit neben dem Kameraden entsteht die Stelle
## Wachen ohne Agenten in der Nähe ruhen: Sie werden vorübergehend entfernt (die Zentrale merkt sich nur ihre Zahl)
## und stehen wieder auf ihren Posten, sobald ein Agent näher kommt, ein Einsatz beginnt oder die Fraktion
## angegriffen wird. Spart die Physik- und Animationskosten der Figuren.
const WAKE_DISTANCE := 55.0
const SLEEP_DISTANCE := 65.0
## WACHPOSTEN VOR DEN MAUERN (outer_units, Meta outer_posts am Zentralenkörper): Jeder Posten ist ein eigener Platzhalter (HQ.outer),
## kein Mitglied des Stammtrupps – der rückt aus, wenn die Zentrale jagt, die Posten bleiben stehen. Sie ruhen wie die Wachen
## (WAKE_/SLEEP_DISTANCE, gemessen vom POSTEN, nicht von der Tür: Die Tore liegen 45–50 m von der Bunkertür), ein gefallener Posten
## wird nach OUTER_RESPAWN Sekunden ersetzt – nur bei laufendem Nachschub und nur, wo kein Agent näher als OUTER_CLEAR steht (sonst
## stünde er vor aller Augen aus dem Nichts da).
const OUTER_RESPAWN := 120.0
const OUTER_CLEAR := 60.0
enum Outer { ASLEEP, UP, DEAD }
## Nachschub per Shuttle: Meldet dropship.gd so lange nach der Bestellung kein Aussteigen (Flug abgebrochen,
## Shuttle entfernt), gilt der Auftrag als verloren und die Zentrale darf wieder bestellen. Länger als jeder
## Anflug, sonst käme eine zweite Wache, während die erste noch in der Luft ist.
const GUARD_DELIVERY_TIMEOUT := 60.0
const FORMATION := [Vector3(0.0, 0.0, 0.0), Vector3(-1.3, 0.0, 1.3), Vector3(1.3, 0.0, 1.3), Vector3(0.0, 0.0, 2.6)]
## MARSCHKOLONNE: dieselbe Logik wie beim Trupp des Spielers (squad.gd), siehe _move_formation.
const MarchColumn = preload("res://scripts/characters/march_column.gd")
## Frühestens so lange nach dem Aufstellen darf ein Mitglied, das nicht (mehr) in der Kolonne läuft, sie neu aufstellen
## lassen (_column_rejoin). Sonst stellte ein Nachzügler sie jede REPATH-Runde neu auf, und die Spur begänne immer
## wieder beim Führenden.
const COLUMN_REJOIN := 4.0
## Unterstützung: So weit darf sich der Kämpfer vom Ziel der laufenden Kolonne entfernen, bevor sie neu aufgestellt
## wird. Sein Platz ändert sich im Gefecht ständig – bei jedem Schritt neu aufzustellen hieße, die Spur nie zu nutzen.
const SUPPORT_DRIFT := 6.0
const FLASHLIGHT_COLOR := Color(0.85, 0.92, 1.0)
const LABEL_COLOR := Color(0.35, 0.65, 1.0)

class HQ:
	var key := ""
	var info: Dictionary
	var entry                   # BuildingInteriors.Entry
	var door := Vector3.ZERO
	var posts: Array = []       # Wachposten vor der Tür
	var outer: Array = []       # Wachposten vor den Mauern: [{pos, face, unit, member, state (Outer), timer}] – siehe OUTER_RESPAWN
	var garrison: Squad
	var respawn := 0.0
	var delivery := false       # ein Shuttle mit einer Wache ist unterwegs – kein zweites bestellen
	var delivery_age := 0.0     # Sekunden seit der Bestellung (GUARD_DELIVERY_TIMEOUT)
	var marker: Node3D
	# --- Nachschub-Zustand (nur vorwärts: einmal gekappt, bleibt gekappt) ---
	var destroyed := false      # Gebäude zerstört (freigegeben, eingestürzt, ausgebrannter Ruinen-Kern)
	var radar_hacked := false
	var radar_destroyed := false
	var cut_reason := ""        # "" = liefert Nachschub; sonst das ERSTE Ereignis, das ihn gekappt hat
	var cooldown := 0.0         # Sekunden bis zur nächsten Aussendung (DISPATCH_INTERVAL / REPLACE_DELAY)
	var anchor := Vector3.ZERO  # Mitte des Gebäudes bei der Gründung (Karte und Zielmarke nach dem Einsturz)
	var top := 0.0              # halbe Gebäudehöhe (Dach über anchor)
	var radar = null            # hq_radar.gd (untypisiert: wird mit einem einstürzenden Haus freigegeben)
	var radar_built := false
	var light: OmniLight3D      # Türlicht, Leuchtband, Schild, Schriftzug – werden beim Kappen gedimmt
	var strip: MeshInstance3D
	var door_sign: Label3D
	var label: Label3D

class Squad:
	var hq: HQ
	var garrison := false       # Stammtrupp der Zentrale (sonst Verstärkung)
	var members: Array = []
	var mission := Mission.NONE
	var agent = null            # gesuchter bzw. gejagter Agent
	var state := State.GUARD
	var goal := Vector3.ZERO    # letzter bekannter Aufenthaltsort
	var target := Vector3.ZERO  # Laufziel der Streife
	var entry = null            # Gebäude, das gerade durchsucht wird
	var door := Vector3.ZERO
	var points: Array = []      # Wegpunkte im Innenraum
	var step := -1              # -1 = zur Tür, 0.. = Wegpunkte, >= points.size() = zurück zur Tür
	var step_time := 0.0
	var building_time := 0.0
	var searched := {}          # Entry -> true
	var phase := Phase.DOOR     # Unterzustand der Durchsuchung (löst die Bedeutung "step == -1" ab)
	var level := 0              # Etage, die gerade durchsucht wird (0 = Erdgeschoss, floor_count = Dach)
	var next_level := 0         # Zieletage der laufenden Fahrt – floor_of() meldet die schon WÄHREND der Fahrt
	var plan: Array[int] = []   # noch abzuarbeitende Etagen in ihrer Reihenfolge; leer = nur Erdgeschoss
	var phase_time := 0.0       # Uhr der laufenden Phase (building_time ist ab jetzt die Uhr des ganzen Hauses)
	var lift_point := Vector3.ZERO  # Sammelpunkt vor der Kabine auf der aktuellen Etage
	var guard = null            # Mitglied, das die ganze Razzia über an der Haustür steht (null = zu wenig Leute)
	var after := After.NEXT     # was nach dem Verlassen des Gebäudes geschieht
	var leaving := false        # Abbruch läuft: erst herunter, dann hinaus – dann erst after
	var pending := Vector3.ZERO # Ziel, das erst gilt, wenn der Trupp wieder draußen steht (After.GOAL)
	var goal_entry = null       # Gebäude der letzten Sichtung (null = draußen gesehen)
	var goal_level := -1        # Etage der letzten Sichtung (-1 = draußen/unbekannt)
	var goal_ms := 0            # Zeitpunkt der letzten Sichtung (LEVEL_TIP_MAX_AGE)
	var repath := 0.0
	var time := 0.0
	var contact := 0.0          # Jagd: Sekunden seit dem letzten Kontakt
	var provoke_timer := 0.0
	var asleep := false         # ruhende Wachen (weit weg von den Agenten, vorübergehend entfernt)
	var sleeping := 0           # so viele Wachen ruhen
	var sweep_left := 0.0       # Mission.SWEEP: Restzeit des Absuchens
	var scan_tick := 0.0        # Mission.SWEEP: bis zur nächsten Suche nach jemandem zum Scannen
	var label: Label3D
	var column = null           # MarchColumn des laufenden Straßenmarschs (höchstens eine je Trupp, _move_formation)
	var column_point := Vector3.INF  # Ziel, für das sie aufgestellt wurde (so, wie der Ablauf es übergibt)
	var column_center := Vector3.ZERO  # eingerasteter Mittelpunkt der Plätze am Ziel
	var column_time := 0.0      # Sekunden seit dem Aufstellen (COLUMN_REJOIN)
	var marching := false       # in diesem Takt wurde ein Straßenmarsch befohlen – sonst endet die Kolonne
	var logic_dt := 0.0         # aufgelaufene Zeit seit dem letzten Ablauf-Schritt (_run_squad läuft nur jedes SQUAD_SLICES-te Bild)
	var rescue_clock := 0.0     # Sekunden seit der letzten Messung der Zurückgebliebenen (RESCUE_CLOCK)

var headquarters: Array[HQ] = []
## So oft hat _rescue_stragglers jemanden versetzt (Messung und Fehlersuche).
var rescued := 0
## Wahrzeichen als Zentralen: Fraktion -> Gebäudekörper (main.gd setzt das aus city.landmarks). Fraktionen ohne
## Eintrag bekommen wie bisher ein großes Gebäude irgendwo in der Stadt.
var landmark_bodies := {}
## Von main.gd NACHGEREICHT (wie crowd.faction_squads): dropship.gd bringt nachrückende Wachen per Shuttle zur
## Zentrale. Erwartet "deliver(near: Vector3, on_arrival: Callable) -> bool". Darf fehlen – dann rückt niemand
## nach, denn es gibt keinen Ersatzweg (null-Prüfung + has_method in _order_guard).
var dropships
## Mission mit „Police: off“ (main.gd): Die Polizeizentrale schickt weder GESUCHT- noch Jagdtrupps; ihre Wachen bleiben.
var police_dispatch := true
## Nachgereicht von main.gd (dürfen fehlen): Militärspinnen (Beleg „Hauptziel“), LightAnimator (Blinklicht des Radars)
var spiders
var lights

var _agents_squad
var _crowd
var _interiors
var _navigation
var _notoriety
var _npc_combat
var _sfx
var _materials
var _squads: Array[Squad] = []
var _last_known := {}     # Agent -> {"pos", "ms"}
var _wanted_time := {}    # Agent -> Sekunden seit Fahndungsbeginn
var _tick := 0.0
## LEISTUNG (Stufe 1, 2026-10-26): Der Sekundentakt lief als sechs Prüfungen in EINEM Bild (gemessen Spitzen 7,6–13,2 ms im
## Gefecht). Jetzt eine Prüfung je Bild hintereinander, in derselben Reihenfolge und jede mit Schritt 1,0 – die Würfelfolge der
## Prüfungen bleibt gleich, sie verteilt sich nur über sechs aufeinanderfolgende Bilder. _stage = nächste Prüfung (6 = fertig).
var _stage := 6
var _placed := false
## sweep_scans.gd (main.gd reicht es nach): Absuch-Trupps gehen zu jedem in ihrem Sichtkegel und scannen ihn (_sweep_scan).
var sweep_scans
var _place_wait := 1.0   # nach dem Backen kurz warten, bis alle Regionen (auch Innenräume) abfragbar sind
var _place_tries := 0
var _ready_clock := 0.0  # freie Karte: Sekunden seit "Navigation bereit" ohne Passanten (FREEFORM_PEDESTRIAN_WAIT)
var _hq_warned := false  # freie Karte: die Warnung "kein Haus für Zentralen" kam schon (genau einmal)
var _combat
## Jagden je Fraktion: Schlüssel -> {Agent -> {"time", "cold", "pos", "ms"}} (nur aus Belegen, siehe _note_hunt)
var _hunts := {}
## Eigener Würfel für den geschätzten Ort eines Angriffs OHNE Stammtrupp (neuer Weg) – der Stadtwürfel bleibt unberührt.
var _rng := RandomNumberGenerator.new()


func _init() -> void:
	name = "FactionSquads"


## Freie Karte: Fraktionen ohne Fahnenhaus bekommen das größte freie Haus als Zentrale. false (Mission world.auto_hq) = nur
## Fahnenhäuser (main setzt es vor setup).
var auto_hq := true


func setup(agents_squad, crowd, interiors, navigation, notoriety, npc_combat, combat, sound_effects, materials) -> void:
	_agents_squad = agents_squad
	_crowd = crowd
	_interiors = interiors
	_navigation = navigation
	_notoriety = notoriety
	_npc_combat = npc_combat
	_combat = combat
	_sfx = sound_effects
	_materials = materials
	# Jagd = Stadtleben (life_seed.gd); die LAGE der Zentralen bleibt am Stadtwürfel (_place_headquarters)
	_rng.seed = LifeSeed.mix(["hunt", HQ_SEED])
	notoriety.noticed.connect(report_sighting)
	npc_combat.target_seen.connect(report_sighting)
	combat.person_hurt.connect(_on_attacked)
	combat.person_killed.connect(_on_attacked)


## Zentrale und Trupp verweisen aufeinander – beim Beenden lösen, sonst bleiben sie im Speicher.
func _exit_tree() -> void:
	for squad in _squads:
		squad.hq = null
	for hq in headquarters:
		hq.garrison = null
		hq.radar = null
	_squads.clear()
	headquarters.clear()
	_hunts.clear()


## Hinweis auf den Aufenthaltsort eines Agenten (Zeuge, Polizist, Streifenwagen). Lenkt die Trupps um.
func report_sighting(agent, pos: Vector3) -> void:
	var spot := _spot(agent, pos)
	_last_known[agent] = {"pos": pos, "ms": Time.get_ticks_msec(), "entry": spot["entry"], "level": spot["level"]}
	for squad in _squads:
		if squad.agent != agent or squad.mission == Mission.NONE:
			continue
		# Sichtung in dem Haus, das der Trupp gerade durchsucht: Er lässt die Etage liegen und fährt hin,
		# statt die ganze Suche von vorn zu beginnen – er ist ja schon drin.
		if squad.state == State.SEARCH and spot["entry"] != null and spot["entry"] == squad.entry:
			_retarget_level(squad, int(spot["level"]))
			continue
		# _flat misst WAAGERECHT: Zwischen Erdgeschoss und 6. OG liegen null Meter. Ohne den Etagen- und
		# Gebäudevergleich würde jede reine Etagenmeldung stillschweigend verworfen, der Trupp erführe nie,
		# dass er hochfahren muss, und "sie wissen, wo ich bin" wäre tot.
		if _flat(squad.goal, pos) > (4.0 if squad.state == State.ARRIVE else NEW_GOAL_DISTANCE) \
				or int(spot["level"]) != squad.goal_level or spot["entry"] != squad.goal_entry:
			_set_goal(squad, pos)


## LEICHENFUND IN DEN EIGENEN REIHEN (bystanders._report_body, Nutzer 2026-10-11: „… es sei denn der entdeckte Tote ist von
## der gleichen Fraktion. Dann wird auch Verstärkung geholt.“ – und: „Die Verstärkung … jagt nicht, sondern sucht die Gegend
## dort ab, sofern keine Fahndung anliegt.“): Ein Mitglied der Fraktion key hat einen toten Kameraden nachgesehen, den einer
## der Agenten getötet hat (Meta killed_by, gesetzt von police_response beim Mord).
##   FAHNDUNG LÄUFT (_manhunt: die Fraktion jagt diesen Agenten schon, bei der Polizei auch GESUCHT): ein weiterer Beleg mit dem
##     Fundort (_note_hunt) – die Jagd geht weiter, wie bei jedem Angriff. Rückgabe "hunt".
##   SONST: Die Zentrale schickt einen Trupp zum ABSUCHEN (Mission.SWEEP, _dispatch_sweep): kein Ziel, nur der Fundort – sie
##     suchen Häuser und Straßen dort ab und kehren nach SWEEP_TIME heim. Sieht dabei einer einen Agenten, entscheidet
##     npc_combat wie immer (Sichtkegel, Stufe, gezogene Waffe). Rückgabe "sweep".
## "" = nichts (keine Zentrale, gekappter Nachschub, Missionsfigur, kein Agent als Täter, Limit erreicht).
func report_body(key: String, body) -> String:
	if not _placed or body == null or not is_instance_valid(body) or body.has_meta("mission_team"):
		return ""
	var hq := headquarters_of(key)
	if hq == null or not _may_hunt(key) or not body.has_meta("killed_by"):
		return ""
	var agent = body.get_meta("killed_by")
	if agent == null or not is_instance_valid(agent) or not agent.is_alive():
		return ""
	var at: Vector3 = (body as Node3D).global_position
	if _manhunt(key, agent):
		_note_hunt(key, agent, at)
		return "hunt"
	return "sweep" if _dispatch_sweep(hq, at) else ""


## Läuft gegen diesen Agenten schon eine Fahndung dieser Fraktion? Jagd-Eintrag (_hunts) oder, bei der Polizei, GESUCHT.
func _manhunt(key: String, agent) -> bool:
	if _hunts.has(key) and (_hunts[key] as Dictionary).has(agent):
		return true
	return key == "police" and _notoriety.stage(agent) >= 2


## Absuch-Trupp zum Fundort schicken. Sucht schon einer dieser Zentrale in der Nähe, wird nur seine Zeit verlängert. Sonst
## eine Verstärkung aus der Zentrale (_spawn_squad: nichts bei gekapptem Nachschub, globales Limit MAX_REINFORCEMENTS),
## ersatzweise der Stammtrupp, wenn er gerade nur Wache steht. Höchstens MAX_SQUADS_PER_HQ Einsätze je Zentrale.
func _dispatch_sweep(hq: HQ, at: Vector3) -> bool:
	for squad in _squads:
		if squad.hq == hq and squad.mission == Mission.SWEEP and _flat(squad.goal, at) < SWEEP_JOIN:
			squad.sweep_left = SWEEP_TIME
			return true
	if _active_squads(hq) >= MAX_SQUADS_PER_HQ:
		return false
	var squad: Squad = _spawn_squad(hq, false) if _reinforcements_out() < MAX_REINFORCEMENTS else null
	if squad == null and hq.garrison != null and hq.garrison.mission == Mission.NONE:
		# Ruhende Wachen (Agenten weiter als SLEEP_DISTANCE – der Normalfall, die Leiche liegt bei den Agenten) haben
		# keine Mitglieder: erst aufstehen lassen, wie in _check_hunts.
		_set_asleep(hq.garrison, false)
		if not hq.garrison.members.is_empty():
			squad = hq.garrison
	if squad == null:
		return false
	_start_mission(squad, Mission.SWEEP, null, at)
	squad.sweep_left = SWEEP_TIME
	return true


## Was die Zentrale ueber den Standort des Angreifers erfaehrt. Hat das Opfer oder ein Kamerad in der Naehe
## freie Sicht auf ihn, ist es der genaue Ort. Sonst weiss man nur, aus welcher Richtung gefeuert wurde
## (siehe BLIND_TIP): Der gemeldete Punkt liegt auf der Linie Opfer -> Schuetze, aber daneben.
## rng: null = Stadtwürfel (der alte Weg mit Stammtrupp, Reihenfolge unverändert), sonst ein eigener (neuer Jagd-Weg).
func _reported_spot(victim, shooter, rng: RandomNumberGenerator = null) -> Vector3:
	if _npc_combat == null or _saw_shooter(victim, shooter):
		return shooter.global_position
	var from: Vector3 = victim.global_position
	var to: Vector3 = shooter.global_position
	var error: float = minf(_flat(from, to) * BLIND_TIP, BLIND_TIP_MAX)
	var side_roll: float = rng.randf_range(-error, error) if rng != null else randf_range(-error, error)
	var aside := (to - from).cross(Vector3.UP).normalized() * side_roll
	var along_roll: float = rng.randf_range(-error, error) if rng != null else randf_range(-error, error)
	var along := (to - from).normalized() * along_roll
	return _navigation.closest_point(to + aside + along)


## Hat das Opfer selbst oder ein Kamerad derselben Fraktion in der Naehe den Schuetzen gesehen?
## SICHTKEGEL (vision.gd): Gesehen hat ihn nur, wer ihn VOR sich hatte – das von hinten getroffene Opfer kennt nur die
## Richtung (unscharfer Ort, BLIND_TIP). Wer schon kämpft, schaut rundum (Vision.in_cone). Die Gradrechnung vor dem Strahl.
func _saw_shooter(victim, shooter) -> bool:
	var at: Vector3 = shooter.presence_point() if shooter.has_method("presence_point") else shooter.global_position
	if Vision.in_cone(victim, at) and _npc_combat.has_line_of_sight(victim, shooter):
		return true
	var faction: String = FACTION_OF_ROLE.get(victim.role, "")
	for person in _crowd.awake:
		if person == victim or person.is_dead or person.is_down or person.persuaded_by != null:
			continue
		if String(FACTION_OF_ROLE.get(person.role, "")) != faction:
			continue
		if _flat(person.global_position, victim.global_position) > WITNESS_REACH:
			continue
		if Vision.in_cone(person, at) and _npc_combat.has_line_of_sight(person, shooter):
			return true
	return false


## Ort, Gebäude und Etage einer Sichtung. Die Etage kommt NICHT aus der gemeldeten Position, sondern aus der
## Mechanik: building_interiors führt für jede beobachtete Figur Gebäude und Etage mit – und während einer
## Aufzugsfahrt steht dort schon die ZIELetage (ride() setzt sie beim Einsteigen). Genau richtig: Der Trupp
## fährt dorthin, wo der Agent hinwill. Aus seiner Weltposition käme die falsche Etage heraus, denn die bleibt
## am Einstiegsort stehen, solange er unsichtbar in der Kabine steckt. Kennt die Mechanik die Figur nicht,
## wird der gemeldete Punkt ausgewertet.
func _spot(agent, pos: Vector3) -> Dictionary:
	var entry = null
	var level := -1
	if agent != null and is_instance_valid(agent) and _interiors.building_of(agent) != null:
		entry = _interiors.building_of(agent)
		level = _interiors.floor_of(agent)
	else:
		var where: Dictionary = _interiors.locate(pos)
		entry = where.get("entry")
		level = int(where.get("level", -1))
	return {"pos": pos, "entry": entry, "level": level}


## Neue Sichtung in dem Haus, das der Trupp gerade durchsucht: Etagenplan neu aufstellen (die gemeldete Etage
## zuerst) und hinfahren. Eine laufende Fahrt bleibt unberührt – die Kabine hält nicht auf halber Strecke.
## Dass dabei schon abgesuchte Etagen wieder in den Plan kommen, ist gewollt: "Da war er eben noch."
func _retarget_level(squad: Squad, level: int) -> void:
	squad.goal_entry = squad.entry
	squad.goal_level = level
	squad.goal_ms = Time.get_ticks_msec()
	if level <= 0 or level == squad.level or squad.leaving:
		return
	if squad.phase == Phase.LIFT or squad.phase == Phase.RIDE:
		return
	_plan_levels(squad, squad.entry)
	squad.plan.erase(squad.level)
	_next_level(squad)


## Trupps, die gerade nach einem Agenten fahnden oder ihn jagen (für Tests und HUD).
func squads_after(agent) -> int:
	var count := 0
	for squad in _squads:
		if squad.agent == agent and squad.mission != Mission.NONE:
			count += 1
	return count


## Fraktionen (HQ-Schlüssel), deren Trupps gerade nach diesem Agenten fahnden oder ihn jagen – für die Deckung einer
## Mission (mission_cover.gd: „aufgeflogen = eine andere Fraktion fahndet nach ihm“). Jeder Schlüssel einmal; Trupps
## ohne Mitglieder zählen nicht. Nur Abfragen, keine Zufallszahlen.
func hunting_factions(agent) -> Array[String]:
	var found: Array[String] = []
	if agent == null:
		return found
	for squad in _squads:
		if squad.mission == Mission.NONE or squad.agent != agent or squad.members.is_empty() or squad.hq == null:
			continue
		var key: String = squad.hq.key
		if key != "" and not found.has(key):
			found.append(key)
	for key: String in _hunts:   # laufende Jagd aus Belegen (auch ohne Trupp unterwegs)
		var recs: Dictionary = _hunts[key]
		if recs.has(agent) and not found.has(key):
			found.append(key)
	return found


func headquarters_of(key: String) -> HQ:
	for hq in headquarters:
		if hq.key == key:
			return hq
	return null


## Punkt vor der Tür einer Zentrale – Vector3.INF, wenn es diese Zentrale noch nicht oder nicht mehr gibt.
## crowd_spawner.gd fragt damit, WOHIN das Shuttle einen Fraktionsmann bringen soll: neben die Zentrale seiner
## Fraktion, nicht irgendwohin auf den Gehweg. Vector3.INF heißt: kein Shuttle, niemand rückt nach.
## Die Schlüssel sind die von FACTIONS und passen zu Config.FACTION_OF_ROLE.
## Billig: höchstens fünf Zentralen, kein Wegequery.
## Seit Plan H4 auch INF, wenn der Nachschub gekappt ist (Radar gehackt/zerstört, Zentrale zerstört): Dann kommt kein
## Fraktionsmann mehr auf die Straße, auch kein Shuttle, das schon fliegt (crowd_spawner prüft beim Landen erneut).
## Wer nur die Tür einer stehenden Zentrale braucht, nimmt headquarters_of(key).door.
func hq_door(faction_key: String) -> Vector3:
	for hq in headquarters:
		if hq.key == faction_key:
			return hq.door if _hq_supplies(hq) else Vector3.INF
	return Vector3.INF


## Steht das Gebäude der Zentrale noch? Eine eingestürzte Zentrale ist endgültig erledigt: Aus ihr rückt
## niemand mehr nach – keine Wache auf ihren Posten, kein Fraktionsmitglied in die Stadt (crowd_spawner.gd
## fragt über hq_door mit) und auch kein Verstärkungstrupp. Wer das Versteck der Unguided sprengt, dünnt
## damit dauerhaft die Punks in der Stadt aus. destruction.gd gibt den Gebäudekörper beim Einsturz frei;
## unser Eintrag zeigt danach auf ein gelöschtes Objekt – genau daran erkennen wir es.
func _hq_alive(hq: HQ) -> bool:
	return hq.entry != null and hq.entry.body != null and is_instance_valid(hq.entry.body)


## DIE Nachschub-Sperre: liefert die Zentrale noch? Nein, sobald ihr Radar gehackt oder zerstört oder sie selbst zerstört
## ist (cut_reason) oder ihr Körper fehlt. Gilt für hq_door, _spawn_squad (nach dem Aufbau), _check_garrisons,
## _on_guard_delivered und – über supplies() – für Polizeidrohnen. _set_asleep fragt bewusst nur _hq_alive: Wachen, die
## schon da sind, stehen auch bei abgeschaltetem Radar wieder auf.
## STROM (Nutzer 2026-10-13: „kein Strom … keine Verstärkung mehr aus der Zentrale“): Dazu braucht sie Strom – Stromkasten an und
## Verteiler ihres Blocks an (_hq_powered). Anders als cut_reason UMKEHRBAR: Repariert jemand den Kasten, liefert sie wieder.
func _hq_supplies(hq: HQ) -> bool:
	return hq.cut_reason == "" and _hq_alive(hq) and _hq_powered(hq)


## Stromnetz (power_grid.gd) zur Laufzeit geladen, kein preload: Fehlt es, hat jede Zentrale Strom.
const POWER_GRID_PATH := "res://scripts/world/power_grid.gd"
var _power_grid: Script = null
var _power_tried := false


## Hat die Zentrale Strom (power_grid.has_power ihres Gebäudes)?
func _hq_powered(hq: HQ) -> bool:
	if _power_grid == null and not _power_tried:
		_power_tried = true
		if ResourceLoader.exists(POWER_GRID_PATH):
			_power_grid = load(POWER_GRID_PATH) as Script
	return _power_grid == null or hq.entry == null or bool(_power_grid.call("has_power", hq.entry))


## Wachstand je Zentrale (für Tests und HUD): Sollstärke, aufgestellte und ruhende Wachen sowie die Sekunden
## bis zum nächsten Nachrücker – -1, wenn kein Nachschub fällig ist (Trupp vollständig oder im Einsatz).
## "shuttle" = ein Shuttle mit einer Wache ist bestellt und noch nicht gelandet.
func garrison_stats() -> Array:
	var stats: Array = []
	for hq in headquarters:
		var units: Array = hq.info["units"]
		var squad := hq.garrison
		var ist: int = 0 if squad == null else squad.members.size()
		var ruht: int = 0 if squad == null else squad.sleeping
		var waiting: bool = units.size() - ist - ruht > 0 and (squad == null or squad.state == State.GUARD) and _hq_supplies(hq)
		stats.append({
			"name": hq.info["name"],
			"soll": units.size(),
			"ist": ist,
			"ruht": ruht,
			"nachschub_in": maxf(0.0, Config.GARRISON_RESPAWN - hq.respawn) if waiting else -1.0,
			"shuttle": hq.delivery,
			"supply": hq.cut_reason,
		})
	return stats


func _process(delta: float) -> void:
	if not _placed:
		if _navigation == null or not _navigation.is_ready():
			return
		if _crowd.pedestrians.is_empty():
			# Rasterstadt: wie immer auf die ersten Passanten warten. Freie Karte: höchstens FREEFORM_PEDESTRIAN_WAIT –
			# ohne gezeichnete Gehwege kommt dort niemand, und die Zentralen sollen trotzdem stehen.
			if not FreeformRuntime.is_freeform():
				return
			_ready_clock += delta
			if _ready_clock < FREEFORM_PEDESTRIAN_WAIT:
				return
		_place_wait -= delta
		if _place_wait > 0.0:
			return
		_place_wait = 1.0
		_place_tries += 1
		_placed = _place_headquarters()
		if not _placed and _place_tries == 10:
			push_warning("Fraktionszentralen: keine passenden begehbaren Gebäude gefunden")
		return
	var t := Probe.start()
	_slice = (_slice + 1) % SQUAD_SLICES
	var list := _squads.duplicate()
	for i in list.size():
		var squad: Squad = list[i]
		squad.logic_dt += delta
		_update_squad(squad, delta, (i + _slice) % SQUAD_SLICES == 0)
	t = Probe.lap("faction_squads", "update_squads(%d)" % _squads.size(), t)
	_tick -= delta
	if _tick <= 0.0:
		_tick = 1.0
		if _stage < 6:
			while _stage < 6:   # Rest des alten Durchgangs nachholen (sehr langsame Bilder): nie eine Prüfung auslassen
				_run_stage()
		_stage = 0
	if _stage < 6:
		_run_stage()
		Probe.lap("faction_squads", "stage%d" % (_stage - 1), t)


## LEISTUNG (Stufe 1, 2026-10-26): Der Ablauf der Trupps (_run_squad) lief für alle neun Trupps in JEDEM Bild – gemessen
## 1,4 ms im Mittel und bis 9,5 ms in einem Bild. Jetzt kommt jeder Trupp jedes SQUAD_SLICES-te Bild dran (versetzt, mit der
## aufgelaufenen Zeit), die Marschkolonne (_step_column) läuft weiter in jedem Bild. Die Trupps behalten ihre Reihenfolge; alle
## Uhren im Ablauf rechnen mit Zeit, nicht mit Bildern.
const SQUAD_SLICES := 2
var _slice := 0


## Eine Prüfung des Sekundentakts (siehe _stage)
func _run_stage() -> void:
	match _stage:
		0:
			_check_hq_states(1.0)
		1:
			_check_wanted(1.0)
		2:
			_check_hunts(1.0)
		3:
			_check_garrisons(1.0)
		4:
			_check_sleep()
		5:
			_check_outer(1.0)
	_stage += 1


# ==============================================================================
#  ZENTRALEN
# ==============================================================================

## Große begehbare Gebäude, möglichst weit voneinander und vom Start der Agenten entfernt (fester Seed).
func _place_headquarters() -> bool:
	if FreeformRuntime.is_freeform():
		return _place_headquarters_freeform()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([Config.CITY_SEED, HQ_SEED])
	var candidates: Array = []
	var min_size := 10.0 if _place_tries <= 3 else 6.0  # notfalls auch kleinere Gebäude
	for entry in _interiors.entries:
		if entry.size.x < min_size or entry.size.z < min_size:
			continue
		if _flat(entry.body.global_position, Vector3.ZERO) < HQ_MIN_START_DISTANCE:
			continue
		if _room_points(entry).size() < 3 or _door_point(entry) == null:
			continue
		candidates.append(entry)
	# Zentralen in Wahrzeichen zuerst: der begehbare Kern des Bauwerks
	var keys: Array = []
	var chosen: Array = []
	for key: String in FACTIONS:
		var body = landmark_bodies.get(key)
		if body == null or not is_instance_valid(body):
			continue
		for entry in _interiors.entries:
			if entry.body == body and _door_point(entry) != null and not _hq_shut(entry):
				keys.append(key)
				chosen.append(entry)
				break
	var open_keys: Array = []
	for key: String in FACTIONS:
		if not key in keys:
			open_keys.append(key)
	# VERSIEGELT (siehe Kopf): Häuser ohne offene Tür bleiben in der Liste – der Würfel unten zieht damit dieselbe Zahl wie
	# früher –, werden aber nie Zentrale. Gezählt werden nur die brauchbaren.
	var usable := 0
	for entry in candidates:
		if not _hq_shut(entry):
			usable += 1
	if usable < open_keys.size():
		return false
	if chosen.is_empty() and not open_keys.is_empty():
		var first: int = rng.randi() % candidates.size()
		for i in candidates.size():
			var pick = candidates[(first + i) % candidates.size()]
			if not _hq_shut(pick):
				chosen.append(pick)   # i = 0: dasselbe Haus wie ohne Versiegelung
				break
		keys.append(open_keys.pop_front())
	while not open_keys.is_empty():
		var best = null
		var best_distance := -1.0
		for entry in candidates:
			if entry in chosen or _hq_shut(entry):
				continue
			var d := INF
			for other in chosen:
				d = minf(d, _flat(entry.body.global_position, other.body.global_position))
			if d > best_distance:
				best = entry
				best_distance = d
		chosen.append(best)
		keys.append(open_keys.pop_front())
	_found_headquarters(keys, chosen)
	return true


## Zentralen gründen: je Fraktion (keys[i]) im Gebäude chosen[i] – Besitz, Tür, Posten, Leuchtschrift, Stammtrupp.
## Gemeinsamer Schluss der Rasterstadt und der freien Karte (unverändert aus _place_headquarters herausgezogen).
func _found_headquarters(keys: Array, chosen: Array) -> void:
	for i in chosen.size():
		var hq := HQ.new()
		hq.key = keys[i]
		hq.info = FACTIONS[keys[i]]
		hq.entry = chosen[i]
		# Eine Zentrale ist nie ein öffentlicher Laden: Wer hier hineingeht, ist ein Eindringling und bekommt es
		# mit der ganzen Wachmannschaft zu tun (bystanders.gd). Die Türplakette wird dabei rot.
		_interiors.set_ownership(hq.entry, false, hq.key)
		hq.door = _door_point(chosen[i])
		hq.posts = _guard_posts(hq)
		hq.outer = _outer_slots(hq)
		hq.anchor = hq.entry.body.global_position
		hq.top = hq.entry.size.y / 2.0
		_build_marker(hq)
		_build_radar(hq)
		headquarters.append(hq)
		hq.garrison = _spawn_squad(hq, true)


## ZENTRALEN AUF DER FREIEN KARTE (city.base = "freeform"). Reihenfolge je Fraktion:
##   1. Das Haus, dem der Editor ihre Fahne gegeben hat (house.faction == Schlüssel) – vor jeder anderen Wahl und
##      ohne Größen- und Abstandsprüfung: Das hat der Autor so gewollt. Ein Fahnenhaus wird nie Zentrale einer
##      ANDEREN Fraktion, auch nicht, solange seine Tür noch nicht abfragbar ist.
##   2. Sonst das GRÖSSTE begehbare Haus mindestens HQ_MIN_START_DISTANCE vom Startplatz des Trupps (nicht vom
##      Nullpunkt: Der liegt auf einer selbst gezeichneten Stadt irgendwo, womöglich im Leeren). Kein Würfel – die
##      Wahl hängt nur an der Karte, also sieht jeder Start derselben Mission gleich aus.
## Zu wenig Häuser: Ab dem 4. Versuch (Mindestgröße gelockert) bekommen die Fraktionen ohne Haus eben keine Zentrale.
## Gar keins: EINE Warnung und Schluss – kein Versuch je Sekunde bis zum Spielende (vier Navigationsabfragen je Haus).
func _place_headquarters_freeform() -> bool:
	var start := _squad_start()
	# Mission mit world.auto_hq = false (handgebaute Story-Karten, Nutzer 2026-10-27): NUR die Fahnenhäuser werden Zentralen –
	# sonst landete z. B. die Miliz-Kaserne im Pumpenhaus eines Slums
	var auto := auto_hq
	var min_size := 10.0 if _place_tries <= 3 else 6.0
	var flagged := {}
	var candidates: Array = []
	for entry in _interiors.entries:
		if entry.body == null or not is_instance_valid(entry.body):
			continue
		if entry.body.has_meta("swo_building"):
			continue   # begehbares Original-Gebäude (swars_object_enterable.gd): kein Platz für Zentrale, Fahne und Dachradar
		var key := FreeformRuntime.house_faction(entry)   # Fahne aus dem Editor (house.faction)
		if FACTIONS.has(key):
			if not flagged.has(key) and _door_point(entry) != null and not _hq_shut(entry):
				flagged[key] = entry
			continue
		if not auto or entry.size.x < min_size or entry.size.z < min_size:
			continue
		if _flat(entry.body.global_position, start) < HQ_MIN_START_DISTANCE:
			continue
		if _room_points(entry).size() < 3 or _door_point(entry) == null or _hq_shut(entry):
			continue
		candidates.append(entry)
	candidates.sort_custom(_larger_entry)
	var keys: Array = []
	var chosen: Array = []
	for key: String in FACTIONS:
		if flagged.has(key):
			keys.append(key)
			chosen.append(flagged[key])
	var next := 0
	for key: String in FACTIONS:
		if key in keys or next >= candidates.size():
			continue
		keys.append(key)
		chosen.append(candidates[next])
		next += 1
	if auto and chosen.size() < FACTIONS.size() and _place_tries <= 3:
		return false   # Navigation vielleicht noch nicht überall abfragbar; ab Versuch 4 gilt die kleinere Mindestgröße
	if chosen.is_empty():
		if not _hq_warned:
			_hq_warned = true
			push_warning("Fraktionszentralen (freie Karte): kein passendes begehbares Haus – keine Zentralen")
		return true
	_found_headquarters(keys, chosen)
	return true


## Startplatz des Trupps: Mitte der Agenten zum Zeitpunkt der Wahl. mission_runner setzt sie zwei Physikbilder nach
## "Navigation bereit" auf ihre Plätze, die Wahl läuft frühestens eine Sekunde danach – bis dahin ist niemand gelaufen
## (der Verbindungsschirm steht noch). Ohne Agenten der Nullpunkt wie in der Rasterstadt.
func _squad_start() -> Vector3:
	var sum := Vector3.ZERO
	var count := 0
	for agent in Squads.all_agents():
		if is_instance_valid(agent):
			sum += agent.global_position
			count += 1
	return sum / float(count) if count > 0 else Vector3.ZERO


## Größere Grundfläche zuerst; gleich große nach Lage (x, dann z) – eine feste Reihenfolge ohne Würfel.
static func _larger_entry(a, b) -> bool:
	var area_a: float = a.size.x * a.size.z
	var area_b: float = b.size.x * b.size.z
	if not is_equal_approx(area_a, area_b):
		return area_a > area_b
	var pa: Vector3 = a.body.global_position
	var pb: Vector3 = b.body.global_position
	if not is_equal_approx(pa.x, pb.x):
		return pa.x < pb.x
	return pa.z < pb.z


func _guard_posts(hq: HQ) -> Array:
	var n: Vector3 = hq.entry.door_normal
	var t := n.cross(Vector3.UP)
	var posts: Array = []
	for offset: Vector3 in [t * 1.8 + n * 0.6, -t * 1.8 + n * 0.6, t * 1.4 + n * 3.0, -t * 1.4 + n * 3.0, n * 4.6]:
		posts.append(_navigation.closest_point(hq.door + offset))
	return posts


## Leuchtschrift über dem Dach, Leuchtband über der Tür, farbiges Licht.
func _build_marker(hq: HQ) -> void:
	var color: Color = hq.info["color"]
	var entry = hq.entry
	var center: Vector3 = entry.body.global_position
	var n: Vector3 = entry.door_normal
	var t := n.cross(Vector3.UP)
	var bottom: float = center.y - entry.size.y / 2.0
	hq.marker = Node3D.new()
	hq.marker.name = "HQ_" + hq.key
	add_child(hq.marker)

	# Schriftzug über dem Dach – nicht bei Wahrzeichen, die tragen ihren Namen schon selbst
	if not entry.body in landmark_bodies.values():
		var label := Label3D.new()
		label.text = hq.info["name"]
		label.font_size = 64
		label.pixel_size = 0.018
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.modulate = color
		label.outline_size = 14
		label.outline_modulate = Color(0.0, 0.0, 0.0, 0.85)
		hq.marker.add_child(label)
		label.global_position = Vector3(center.x, center.y + entry.size.y / 2.0 + ROOF_LABEL_LIFT, center.z)
		hq.label = label

	var wall: Vector3 = center + t * entry.door_offset + n * (MeshFactory.facade_half_extent(entry.size, n) + 0.08)
	var strip := MeshFactory.instance(MeshFactory.box(MeshFactory.wall_box(3.2, 0.28, 0.1, n)), _materials.emissive(color, 4.0),
		Vector3.ZERO, false)
	hq.marker.add_child(strip)
	strip.global_position = Vector3(wall.x, bottom + 2.75, wall.z)
	hq.strip = strip
	var light := MeshFactory.omni_light(color, 3.0, 10.0, Vector3.ZERO)
	hq.marker.add_child(light)
	hq.light = light
	light.global_position = Vector3(wall.x, bottom + 2.4, wall.z) + n * 1.5
	# Großes Leuchtschild mit dem Namen an der Fassade über der Tür (aus der Spielkamera gut lesbar)
	var sign := Label3D.new()
	sign.text = hq.info["name"]
	sign.font_size = 64
	sign.pixel_size = 0.014
	sign.modulate = color.lightened(0.25)
	sign.outline_size = 16
	sign.outline_modulate = Color(color.r * 0.25, color.g * 0.25, color.b * 0.25)
	sign.double_sided = false
	hq.marker.add_child(sign)
	sign.global_position = Vector3(wall.x, bottom + 4.3, wall.z) + n * 0.12
	sign.rotation.y = atan2(n.x, n.z)  # Schrift zeigt in Richtung der Tür-Normalen
	hq.door_sign = sign


## Trupp aus der Zentrale: Stammtrupp auf den Wachposten, Verstärkung vor der Tür.
## Ohne spots entsteht der ganze Trupp auf einmal – so stehen die Wachen beim Stadtaufbau von Anfang an auf
## ihrem Posten, und so treten die Verstärkungstrupps vor die Tür. Beim Spielstart fünf Shuttles einfliegen zu
## lassen wäre Unsinn: Die Zentralen sind längst besetzt, wenn der Spieler ankommt; nur der NACHSCHUB für
## gefallene Wachen kommt per Shuttle. spots sind Ausstiegspunkte eines gelandeten Shuttles: Dann entstehen
## genau so viele Wachen dort – der Fall, dass der ganze Trupp gefallen war und der erste Nachrücker ihn neu
## gründet (_on_guard_delivered).
func _spawn_squad(hq: HQ, garrison: bool, spots: Array = []) -> Squad:
	if _placed and not _hq_supplies(hq):
		return null  # Nachschub gekappt (Radar, Zerstörung): kein Trupp mehr, auch keine Verstärkung
	var squad := Squad.new()
	squad.hq = hq
	squad.garrison = garrison
	var units: Array = hq.info["units"]
	var total: int = units.size() if spots.is_empty() else mini(spots.size(), units.size())
	for i in total:
		var pos: Vector3
		if not spots.is_empty():
			pos = spots[i]
		elif garrison:
			pos = hq.posts[i % hq.posts.size()]
		else:
			pos = _navigation.closest_point(hq.door + FORMATION[i % FORMATION.size()])
		squad.members.append(_spawn_member(hq, units[i], pos, garrison))
	if squad.members.is_empty():
		return null  # niemand gespawnt -> keinen leeren Trupp registrieren
	_squads.append(squad)
	squad.state = State.GUARD if garrison else State.RETURN
	_set_status(squad, "on guard")
	return squad


func _spawn_member(hq: HQ, unit: Array, pos: Vector3, guarding: bool):
	var member = _crowd.spawn_unit(unit[0], pos, unit[1], hq.info["health"])
	member.set_meta("faction_hq", hq.info["name"])
	# Wachen der Zentralen stehen mit gezogener Waffe auf ihrem Posten (Miliz, Syndikat). Die Polizei schreitet seit
	# 2026-10-06 nur noch gegen NPC ein, die SCHIESSEN (npc_combat._police_pursues) – das Merkmal nimmt die Wache auf
	# ihrem Posten auch dann aus, sonst finge vor jeder Zentrale ein Krieg mit der Streife an, sobald sie feuert.
	# Verstärkung, die von der Zentrale aus losmarschiert, bekommt es NICHT – schießt sie unterwegs, soll die Streife
	# einschreiten. _update_squad hält das Merkmal danach aktuell.
	member.set_meta("garrison", guarding)
	_interiors.grant_access(member, hq.entry)   # Zutritt zur eigenen Zentrale – ein Klon kommt so an den Wachen vorbei
	if hq.key == "police":
		_add_flashlight(member)
	_interiors.watch_extra(member)  # Gebäude öffnen sich, wenn Trupp-Mitglieder hineingehen
	if guarding:
		_register_break(member, hq, pos)
	return member


## Gefallene Wachen ersetzt die Zentrale nach und nach: je Takt (Config.GARRISON_RESPAWN) bestellt sie GENAU
## EIN Shuttle mit EINER Wache, danach läuft die Uhr neu – nach einem Massaker steht die Mannschaft also nicht
## plötzlich wieder komplett da. Nur wenn der Trupp zu Hause ist (State.GUARD); ist er im Einsatz, wartet die Uhr.
## Obergrenze ist die Sollstärke units.size(); "missing" zieht die ruhenden Wachen ab, weil die nur
## vorübergehend entfernt sind (_set_asleep) und nicht als gefallen gelten dürfen.
## Ruht der Trupp gerade, wird der Nachrücker bloß mitgezählt: Er kostet nichts und steht mit den anderen
## auf seinem Posten, sobald ein Agent näher kommt. Sonst flöge hinter dem Rücken des Spielers ein Shuttle
## ein, das niemand sieht, nur um den ganzen Trupp aufzuwecken.
## Solange ein Shuttle unterwegs ist (hq.delivery), wird kein zweites bestellt – die Uhr läuft aber weiter,
## der Takt bleibt also bei einer Wache je GARRISON_RESPAWN. Nimmt dropship.gd den Auftrag nicht an (alle
## Shuttles in der Luft, kein Landeplatz, Modul fehlt), passiert nichts weiter: Die Uhr bleibt auf Anschlag
## und der nächste Sekundentakt bestellt erneut. Es gibt KEINEN Ersatzweg – ohne Shuttle erscheint niemand.
## Kommt binnen GUARD_DELIVERY_TIMEOUT kein Aussteigen (Flug abgebrochen), verfällt der Merker.
func _check_garrisons(step: float) -> void:
	for hq in headquarters:
		if hq.delivery:
			hq.delivery_age += step
			if hq.delivery_age > GUARD_DELIVERY_TIMEOUT:
				hq.delivery = false  # kein Aussteigen gemeldet: Auftrag gilt als verloren, ein neuer darf folgen
		if not _hq_supplies(hq):
			hq.respawn = 0.0
			hq.delivery = false  # gekappt: Ein Shuttle, das noch fliegt, bringt niemanden (_on_guard_delivered)
			continue  # Radar aus oder Zentrale zerstört: hier rückt ab jetzt niemand mehr nach
		var units: Array = hq.info["units"]
		var squad := hq.garrison
		var missing: int = units.size() if squad == null else units.size() - squad.members.size() - squad.sleeping
		if missing <= 0 or (squad != null and squad.state != State.GUARD):
			hq.respawn = 0.0
			continue
		hq.respawn += step
		if hq.respawn < Config.GARRISON_RESPAWN or hq.delivery:
			continue
		if squad != null and squad.asleep:
			hq.respawn = 0.0
			squad.sleeping += 1  # ruhender Trupp: nur die Zahl wächst, kein Shuttle
		elif _order_guard(hq):
			hq.respawn = 0.0     # bestellt – die Wache kommt mit dem Shuttle, die Uhr läuft neu


## Bestellt bei dropship.gd ein Shuttle mit EINER Wache zur Tür der Zentrale. false, wenn der Auftrag nicht
## angenommen wurde (Modul fehlt, alle Shuttles in der Luft, kein Landeplatz) – dann ändert sich nichts.
## Callable.bind hängt hq HINTER den Aufrufparameter: dropship.gd ruft on_arrival(spot), bei uns kommt
## _on_guard_delivered(spot, hq) an. dropship.gd wird von main.gd nachgereicht und darf fehlen, deshalb defensiv.
func _order_guard(hq: HQ) -> bool:
	if dropships == null or not is_instance_valid(dropships) or not dropships.has_method("deliver"):
		return false
	var accepted: bool = dropships.deliver(hq.door, _on_guard_delivered.bind(hq))
	if not accepted:
		return false
	hq.delivery = true
	hq.delivery_age = 0.0
	return true


## Das Shuttle ist gelandet, die Wache steigt bei spot aus. Zwischen Bestellung und Ankunft liegen Sekunden,
## und in der Zeit kann sich alles geändert haben – deshalb wird hier ALLES noch einmal geprüft, und im
## Zweifel steigt niemand aus:
##   - die Zentrale ist inzwischen eingestürzt ("sobald eine Zentrale weg ist, wird auch keine dahin gebracht"),
##   - der Trupp ist ausgerückt (Fahndung, Jagd, Rückkehr) – eine Wache allein am leeren Posten wäre falsch,
##   - die Sollstärke ist wieder erreicht (mehr Wachen bekommt eine Zentrale nie),
##   - der Trupp ruht inzwischen (Spieler weit weg): Dann zählt die Wache nur mit und steht später mit den
##     anderen auf ihrem Posten – kostet keine Figur,
##   - kein brauchbarer Ausstiegspunkt (Nullpunkt = Navigationskarte nicht synchron) oder Spielende.
## War der ganze Trupp gefallen, gründet der erste Nachrücker ihn neu (_spawn_squad mit seinem Ausstiegspunkt).
## Die Wache bekommt wie alle Wachen das Merkmal "garrison" (_spawn_member) – ohne das nähme die Polizei eine
## postierte Wache ins Visier, sobald sie schießt (npc_combat._police_pursues). squad.repath = 0.0
## schickt sie sofort auf ihren Posten (_update_guard).
func _on_guard_delivered(spot: Vector3, hq: HQ) -> void:
	hq.delivery = false
	hq.delivery_age = 0.0
	if not is_inside_tree() or not _placed or not _hq_supplies(hq):
		return
	if not spot.is_finite() or spot == Vector3.ZERO:
		return
	var units: Array = hq.info["units"]
	var squad := hq.garrison
	if squad == null:
		hq.garrison = _spawn_squad(hq, true, [spot])  # ganzer Trupp gefallen: der Erste gründet ihn neu
		return
	if squad.state != State.GUARD:
		return
	if units.size() - squad.members.size() - squad.sleeping <= 0:
		return
	if squad.asleep:
		squad.sleeping += 1
		return
	squad.members.append(_spawn_member(hq, units[squad.members.size()], spot, true))
	squad.repath = 0.0  # die Neue bekommt sofort ihren Posten als Ziel


# ==============================================================================
#  RADAR UND NACHSCHUB-ZUSTAND (Plan H1/H4)
# ==============================================================================

## Radar aufs Dach: am Anker des Wahrzeichens (Metas radar_anchor/radar_yaw, LandmarkKit.mark_radar) – Häuser ohne Anker
## macht building_interiors.enable_roof begehbar und setzt den Anker selbst (sonst Dachmitte, nur zum Sprengen). Kein
## Würfel. Das Radar ist Kind des Gebäudekörpers: Es macht Ausschnitt/Röntgen mit und sinkt mit dem Haus.
func _build_radar(hq: HQ) -> void:
	var body = hq.entry.body
	if body == null or not is_instance_valid(body):
		return
	if not body.has_meta("radar_anchor") and _interiors != null and _interiors.has_method("enable_roof"):
		_interiors.enable_roof(hq.entry)
	var foot := Vector3(0.0, hq.entry.size.y / 2.0, 0.0)   # Notfall: Dachmitte (Körper sitzt in der Gebäudemitte)
	var yaw := 0.0
	if body.has_meta("radar_anchor"):
		foot = body.get_meta("radar_anchor")
	if body.has_meta("radar_yaw"):
		yaw = float(body.get_meta("radar_yaw"))
	var radar = HqRadar.build(body, foot, yaw, hq.key, hq.info["color"], _props(), lights)
	if radar == null or not is_instance_valid(radar):
		return
	hq.radar = radar
	hq.radar_built = true
	radar.state_changed.connect(_on_radar_state.bind(hq))


## Radar meldet einen neuen Zustand (gehackt, zerstört) – sofort übernehmen; der Sekundentakt ist nur das Netz darunter.
func _on_radar_state(_radar, hq: HQ) -> void:
	if is_inside_tree():
		_sync_radar(hq)


## Sicherheitsnetz im Sekundentakt: Zerstörung der Zentrale und stille Wege des Radars (mit dem Haus begraben, freigegeben).
func _check_hq_states(step: float) -> void:
	for hq in headquarters:
		hq.cooldown = maxf(0.0, hq.cooldown - step)
		_check_destroyed(hq)
		_sync_radar(hq)


## Zentrale zerstört? Körper weg, Einsturz begonnen oder ausgebrannter Ruinen-Kern (destruction.is_body_destroyed). Steht
## das Radar dann noch, geht es mit (radar.kill() – Explosionsweg, kippt und brennt auf dem Wrack).
func _check_destroyed(hq: HQ) -> void:
	if hq.destroyed:
		return
	var gone := not _hq_alive(hq)
	if not gone:
		var destruction = _destruction()
		gone = destruction != null and destruction.has_method("is_body_destroyed") and destruction.is_body_destroyed(hq.entry.body)
	if not gone:
		return
	hq.destroyed = true
	_cut(hq, "hq_destroyed")
	if hq.radar != null and is_instance_valid(hq.radar) and str(hq.radar.state_name()) != "destroyed":
		hq.radar.kill()


## Radarzustand übernehmen (nur vorwärts). Ein freigegebenes Radar (mit dem Haus gefallen) gilt als zerstört. Nach der
## Zerstörung der Zentrale ändert sich nur noch der Merker – keine zweite Meldung.
func _sync_radar(hq: HQ) -> void:
	if not hq.radar_built:
		return
	var state := "destroyed"
	if hq.radar != null and is_instance_valid(hq.radar):
		state = str(hq.radar.state_name())
	if state == "hacked" and not hq.radar_hacked and not hq.radar_destroyed:
		hq.radar_hacked = true
		_cut(hq, "radar_hacked", not hq.destroyed)
	elif state == "destroyed" and not hq.radar_destroyed:
		hq.radar_destroyed = true
		_cut(hq, "radar_destroyed", not hq.destroyed)


## Nachschub kappen (idempotent): erstes Ereignis merken, Shuttle-Auftrag fallen lassen, Tür dimmen bzw. Marke weg, melden.
func _cut(hq: HQ, what: String, announce := true) -> void:
	if hq.cut_reason == "":
		hq.cut_reason = what
	hq.respawn = 0.0
	hq.delivery = false   # ein Shuttle in der Luft bringt niemanden mehr (_on_guard_delivered prüft die Sperre)
	_show_cut(hq)
	if announce:
		hq_status_changed.emit(hq.key, what)


## Sichtbar machen: Zentrale zerstört = Leuchtschrift, Band, Licht und Schild weg; sonst gedimmt (Licht 3,0 -> 0,6,
## Band aus dem Material-Cache in dunkler Farbe – nie das geteilte Material verändern).
func _show_cut(hq: HQ) -> void:
	if hq.marker == null or not is_instance_valid(hq.marker):
		return
	if hq.destroyed:
		hq.marker.visible = false
		return
	var dim: Color = (hq.info["color"] as Color).darkened(0.55)
	if is_instance_valid(hq.light):
		hq.light.light_energy = 0.6
	if is_instance_valid(hq.strip):
		hq.strip.material_override = _materials.emissive(dim, 0.6)
	if is_instance_valid(hq.door_sign):
		hq.door_sign.modulate = dim
	if is_instance_valid(hq.label):
		hq.label.modulate = dim


func _destruction():
	if _combat == null or not is_instance_valid(_combat):
		return null
	return _combat.get("destruction")


func _props():
	var destruction = _destruction()
	return destruction.get("props") if destruction != null else null


# --- Öffentliche Abfragen (Mission, Karte, Banner, Drohnen, Hack-Befehl) ------------------------------------------

## Liefert die Zentrale dieser Fraktion Nachschub? true auch, wenn es (noch) keine gibt – dann sperrt nichts.
func supplies(key: String) -> bool:
	var hq := headquarters_of(key)
	return hq == null or _hq_supplies(hq)


## Kurzname für Meldungen ("UNGUIDED HQ").
func short_name(key: String) -> String:
	var info: Dictionary = FACTIONS.get(key, {})
	return str(info.get("short", key.to_upper() + " HQ"))


## Zustand einer Zentrale: exists, destroyed, radar ("online" | "hacked" | "destroyed" | "" = kein Radar), supplies,
## cut_reason, hackable (Radar auf begehbarem Dach).
func hq_state(key: String) -> Dictionary:
	var hq := headquarters_of(key)
	if hq == null:
		return {"exists": false, "destroyed": false, "radar": "", "supplies": true, "cut_reason": "", "hackable": false}
	var hackable := hq.radar_built and _radar_state(hq) == "online"
	var body = hq.entry.body if hq.entry != null else null
	if hackable and body != null and is_instance_valid(body) and body.has_meta("radar_hackable"):
		hackable = bool(body.get_meta("radar_hackable"))
	return {"exists": true, "destroyed": hq.destroyed, "radar": _radar_state(hq), "supplies": _hq_supplies(hq),
		"cut_reason": hq.cut_reason, "hackable": hackable}


func _radar_state(hq: HQ) -> String:
	if not hq.radar_built:
		return ""
	if hq.radar_destroyed:
		return "destroyed"
	if hq.radar_hacked:
		return "hacked"
	return "online"


## Das Radar einer Fraktion (null, wenn es keins gibt oder es mit dem Haus freigegeben wurde).
func radar_of(key: String) -> Node3D:
	var hq := headquarters_of(key)
	if hq == null or hq.radar == null or not is_instance_valid(hq.radar):
		return null
	return hq.radar


func key_of_radar(radar: Node3D) -> String:
	if radar == null:
		return ""
	for hq in headquarters:
		if hq.radar == radar:
			return hq.key
	return ""


## Wo das Radar steht (Zielmarke einer Mission) – nach dem Einsturz die alte Dachmitte. INF ohne Zentrale.
func radar_point(key: String) -> Vector3:
	var hq := headquarters_of(key)
	if hq == null:
		return Vector3.INF
	if hq.radar != null and is_instance_valid(hq.radar):
		return hq.radar.global_position
	return hq.anchor + Vector3.UP * hq.top


## Für die Karte: [{key, pos, state: "ok" | "cut" | "destroyed", radar: "online" | "hacked" | "destroyed" | ""}]. Zerstörte
## Zentralen bleiben darin (pos = Mitte bei der Gründung).
func hq_marks() -> Array[Dictionary]:
	var marks: Array[Dictionary] = []
	for hq in headquarters:
		# ohne Strom (power_grid) ebenfalls "cut" – solange es dunkel ist, kommt kein Nachschub (_hq_supplies)
		var state := "destroyed" if hq.destroyed else ("cut" if hq.cut_reason != "" or not _hq_powered(hq) else "ok")
		marks.append({"key": hq.key, "pos": hq.anchor, "state": state, "radar": _radar_state(hq)})
	return marks


## Hack vor Zeugen (hack_orders.gd, Plan H3): ein Beleg – die Fraktion jagt den Agenten, auch wenn er (noch) als einer
## der Ihren getarnt ist; der Zeuge hat ihn gerade ertappt.
func report_hack(key: String, agent: Node3D) -> void:
	if agent == null or not is_instance_valid(agent):
		return
	_note_hunt(key, agent, agent.global_position, true)
	report_sighting(agent, agent.global_position)


# ==============================================================================
#  ENDLOSE JAGD (Plan H4) – nur aus Belegen
# ==============================================================================

## Darf diese Zentrale jagen? Mission ohne Polizei: die Polizeizentrale nicht.
func _may_hunt(key: String) -> bool:
	return FACTIONS.has(key) and (key != "police" or police_dispatch)


## Hält die Tarnung diese Fraktion zum Narren (Klon-Fraktion, unter HÖCHSTER FAHNDUNG)? Dann liefert sie keine Belege.
func _fooled(key: String, agent) -> bool:
	if _npc_combat == null or agent == null or not is_instance_valid(agent):
		return false
	return _npc_combat.fooled_by(key, agent) and _notoriety.stage(agent) < 3


## Agent hinter einem Knoten: der Agent selbst oder der Herr eines Gefolgsmanns. null bei allem anderen.
static func _agent_of(node):
	if node == null or not is_instance_valid(node):
		return null
	if node.has_method("set_disguised"):
		return node
	var master = node.get("persuaded_by")
	if master != null and is_instance_valid(master):
		return master
	return null


## Beleg: Angriff eines Agenten (oder seines Gefolges) auf ein Mitglied – egal aus welcher Entfernung. Missionsfiguren
## zählen nicht (das regelt der Autor). reported = Ort aus dem alten Stammtrupp-Weg, sonst selbst geschätzt: nah = der
## Schütze, fern = Richtungsschätzung mit EIGENEM Würfel, gedrosselt (HUNT_NOTE_MS).
func _note_attack(hq: HQ, agent, victim, shooter, reported: Vector3) -> void:
	if agent == null or not is_instance_valid(agent) or victim.has_meta("mission_team") or not _may_hunt(hq.key):
		return
	var pos := reported
	if not pos.is_finite():
		var recs: Dictionary = _hunts.get(hq.key, {})
		var rec: Dictionary = recs.get(agent, {})
		if not rec.is_empty() and Time.get_ticks_msec() - int(rec["ms"]) < HUNT_NOTE_MS:
			pos = rec["pos"]
		elif _flat(shooter.global_position, victim.global_position) < REMOTE_ATTACK_RANGE:
			pos = shooter.global_position
		else:
			pos = _reported_spot(victim, shooter, _rng)
	_note_hunt(hq.key, agent, pos)


## Jagd-Eintrag anlegen oder auffrischen (Spur wieder warm, Ort neu). Laufende Jagdtrupps dieser Fraktion auf diesen
## Agenten verlieren ihren Kontakt-Zähler nicht – solange Belege kommen, geben sie nicht auf.
func _note_hunt(key: String, agent, pos: Vector3, force := false) -> void:
	if not _may_hunt(key) or agent == null or not is_instance_valid(agent) or not agent.is_alive():
		return
	if not force and _fooled(key, agent):
		return
	if not _hunts.has(key):
		_hunts[key] = {}
	var recs: Dictionary = _hunts[key]
	var rec: Dictionary = recs.get(agent, {})
	if rec.is_empty():
		rec = {"time": 0.0, "cold": 0.0, "pos": pos, "ms": 0}
		recs[agent] = rec
	rec["cold"] = 0.0
	rec["pos"] = pos
	rec["ms"] = Time.get_ticks_msec()
	for squad in _squads:
		if squad.mission == Mission.HUNT and squad.agent == agent and squad.hq != null and squad.hq.key == key:
			squad.contact = 0.0


## Belege aus dem Gefecht (Sekundentakt): Mitglieder einer Fraktion, die einen Agenten bekämpfen (Ziel oder Groll), und
## Spinnen des freien Spiels mit einem Agenten als Hauptziel (Miliz). hunters_of_squad liefert die Kandidaten billig;
## _engaged_by prüft nach, dass es ein Stadtmitglied ist (keine Missionsfigur) und kein Jagdtrupp nur aus Groll – ein
## Trupp zählt nur, solange er wirklich kämpft, sonst hielte er seine eigene Jagd ewig am Leben.
func _scan_engagements() -> void:
	if _npc_combat != null and _npc_combat.has_method("hunters_of_squad"):
		var hunters: Dictionary = _npc_combat.hunters_of_squad()
		for agent in hunters.keys():  # .keys(): freigegebene Schlüssel derselben Adresse machen 'for in dict' endlos
			if agent == null or not is_instance_valid(agent):
				continue
			var factions: Dictionary = hunters[agent]
			for key: String in FACTIONS:
				if factions.has(key) and _may_hunt(key) and not _fooled(key, agent) and _engaged_by(key, agent):
					_note_hunt(key, agent, agent.global_position)
	if spiders != null and is_instance_valid(spiders):
		for s in spiders.spiders:
			if s.team != "" or not spiders.alive(s):
				continue
			var agent = _agent_of(s.primary)
			if agent != null:
				_note_hunt("militia", agent, agent.global_position)


func _engaged_by(key: String, agent) -> bool:
	for person in _crowd.awake:
		if person.is_dead or person.persuaded_by != null or person.has_meta("mission_team"):
			continue
		if String(FACTION_OF_ROLE.get(person.role, "")) != key:
			continue
		if _npc_combat.target_of(person) == agent:
			return true
		if not person.has_meta("faction_hq") and _npc_combat.hunts(person, agent):
			return true
	return false


## Trupps einer Zentrale im Einsatz (GESUCHT und Jagd, Stammtrupp eingeschlossen). sweeps = false: ohne die Absuch-Trupps
## (Mission.SWEEP) – für den Bedarf einer FAHNDUNG (_check_hunts, _check_wanted). Ein Absucher zählt dort nicht als Jäger,
## er wird stattdessen umgelenkt (_sweeper): „sucht die Gegend ab, SOFERN KEINE FAHNDUNG ANLIEGT“.
func _active_squads(hq: HQ, sweeps := true) -> int:
	var count := 0
	for squad in _squads:
		if squad.hq == hq and squad.mission != Mission.NONE and not squad.members.is_empty() \
				and (sweeps or squad.mission != Mission.SWEEP):
			count += 1
	return count


## Absuch-Trupp dieser Zentrale, dessen Fundort near am nächsten liegt – er wird zur Fahndung umgelenkt, statt dass ein
## weiterer ausrückt (er ist schon draußen, meist genau beim Täter). null = keiner.
func _sweeper(hq: HQ, near: Vector3) -> Squad:
	var best: Squad = null
	var best_d := INF
	for squad in _squads:
		if squad.hq != hq or squad.mission != Mission.SWEEP or squad.members.is_empty():
			continue
		var d := _flat(squad.goal, near)
		if d < best_d:
			best_d = d
			best = squad
	return best


## Erzeugte Verstärkungstrupps in der ganzen Stadt (Stammtrupps zählen nicht) – Deckel MAX_REINFORCEMENTS.
func _reinforcements_out() -> int:
	var count := 0
	for squad in _squads:
		if not squad.garrison:
			count += 1
	return count


## Endlose Jagd je Fraktion: Einträge altern lassen (HUNT_COLD_TIME ohne Beleg = Ende), dann bei Bedarf EINEN Trupp
## schicken – erwünscht min(MAX_SQUADS_PER_HQ, Gejagte + längste Jagd / REINFORCE_TIME), Stammtrupp zuerst, Abstand
## DISPATCH_INTERVAL, nach einem ausgelöschten Trupp REPLACE_DELAY. Gesuchte Agenten jagt die Polizei über _check_wanted.
## Ohne Einträge: fünf Wörterbuchabfragen, kein Würfel.
func _check_hunts(step: float) -> void:
	_scan_engagements()
	# Fraktionen ohne Zentrale (freie Karte): Ihre Einträge altern trotzdem, sonst meldete hunting_factions sie ewig
	for key: String in _hunts.keys():
		if headquarters_of(key) != null:
			continue
		var orphan: Dictionary = _hunts[key]
		for agent in orphan.keys():
			if agent == null or not is_instance_valid(agent) or not agent.is_alive():
				orphan.erase(agent)
				continue
			var rec: Dictionary = orphan[agent]
			rec["cold"] = float(rec["cold"]) + step
			if float(rec["cold"]) > HUNT_COLD_TIME:
				orphan.erase(agent)
		if orphan.is_empty():
			_hunts.erase(key)
	for hq in headquarters:
		if not _hunts.has(hq.key):
			continue
		var recs: Dictionary = _hunts[hq.key]
		var hunted: Array = []
		var longest := 0.0
		for agent in recs.keys():
			if agent == null or not is_instance_valid(agent) or not agent.is_alive():
				recs.erase(agent)
				continue
			var rec: Dictionary = recs[agent]
			rec["time"] = float(rec["time"]) + step
			rec["cold"] = float(rec["cold"]) + step
			if float(rec["cold"]) > HUNT_COLD_TIME:
				recs.erase(agent)
				continue
			if _fooled(hq.key, agent):
				continue
			if hq.key == "police" and _notoriety.stage(agent) >= 2:
				continue   # GESUCHT: das regelt _check_wanted
			hunted.append(agent)
			longest = maxf(longest, float(rec["time"]))
		if recs.is_empty():
			_hunts.erase(hq.key)
			continue
		if hunted.is_empty() or hq.cooldown > 0.0 or not _may_hunt(hq.key):
			continue
		var desired := mini(MAX_SQUADS_PER_HQ, hunted.size() + int(longest / REINFORCE_TIME))
		if _active_squads(hq, false) >= desired:
			continue
		var pick = null
		for agent in hunted:
			if float(recs[agent]["time"]) < DISPATCH_DELAY:
				continue
			if pick == null or squads_after(agent) < squads_after(pick):
				pick = agent
		if pick == null:
			continue
		# Ein Absuch-Trupp dieser Zentrale wird zuerst umgelenkt (Fahndung geht vor dem Absuchen), dann wie bisher
		# Stammtrupp und Verstärkung.
		var squad: Squad = _sweeper(hq, recs[pick]["pos"])
		if squad == null:
			squad = hq.garrison
			if squad != null and squad.mission == Mission.NONE:
				_set_asleep(squad, false)
			if squad == null or squad.members.is_empty() or squad.mission != Mission.NONE:
				squad = _spawn_squad(hq, false) if _reinforcements_out() < MAX_REINFORCEMENTS else null
		if squad == null:
			continue   # gekappt oder globales Limit: wer da ist, kämpft weiter
		_start_mission(squad, Mission.HUNT, pick, recs[pick]["pos"])
		hq.cooldown = DISPATCH_INTERVAL


## Heimkehrer einer gekappten Zentrale verschwinden nicht im Haus (es kommt ja keiner nach), sie füllen die Wache auf –
## bei einer zerstörten Zentrale bewachen sie die Trümmer. Ohne Stammtrupp werden sie selbst zum Stammtrupp; ist der
## Stammtrupp gerade im Einsatz, gehen sie wie bisher hinein. Überzählige (über der Sollstärke) ebenso.
func _absorb(squad: Squad) -> void:
	var hq := squad.hq
	var home: Squad = hq.garrison
	if home == null or not _squads.has(home):
		_end_column(squad)
		squad.garrison = true
		hq.garrison = squad
		squad.state = State.GUARD
		squad.repath = 0.0
		return
	if home.mission != Mission.NONE:
		_despawn(squad)
		return
	_set_asleep(home, false)
	var units: Array = hq.info["units"]
	var room: int = units.size() - home.members.size() - home.sleeping
	_end_column(squad)
	for member in squad.members.duplicate():
		if room <= 0:
			break
		if not is_instance_valid(member) or member.is_dead or member.persuaded_by != null:
			continue
		squad.members.erase(member)
		home.members.append(member)
		room -= 1
	home.state = State.GUARD
	home.repath = 0.0
	_despawn(squad)


# ==============================================================================
#  EINSÄTZE
# ==============================================================================

## Polizei: Fahndung nach GESUCHTEN Agenten – Stammtrupp zuerst, dann Verstärkung aus der Zentrale.
func _check_wanted(step: float) -> void:
	var wanted: Array = []
	for agent in Squads.all_agents():
		if police_dispatch and agent.is_alive() and _notoriety.stage(agent) >= 2:
			wanted.append(agent)
			_wanted_time[agent] = float(_wanted_time.get(agent, 0.0)) + step
		else:
			_wanted_time.erase(agent)
	for squad in _squads:
		if squad.mission != Mission.WANTED or squad.agent in wanted:
			continue
		if wanted.is_empty():
			_return_home(squad)
		else:
			squad.agent = _nearest(wanted, squad.members[0].global_position)
			_set_goal(squad, _goal_for(squad.agent))
	var hq := headquarters_of("police")
	if wanted.is_empty() or hq == null:
		return
	var desired := wanted.size()
	for agent in wanted:
		if _notoriety.stage(agent) >= 3:
			desired = maxi(desired, 2 + int(_wanted_time[agent] / REINFORCE_TIME))
	desired = mini(desired, MAX_WANTED_SQUADS)
	# GESUCHT und Jagd der Polizei teilen sich EIN Limit und EINEN Takt je Zentrale (_active_squads, hq.cooldown).
	# Absuch-Trupps zählen nicht mit – sie werden umgelenkt (unten, _sweeper).
	if _active_squads(hq, false) >= desired or hq.cooldown > 0.0:
		return
	var pick = null
	for agent in wanted:
		if _wanted_time[agent] < DISPATCH_DELAY or _fooled("police", agent):
			continue
		if pick == null or squads_after(agent) < squads_after(pick):
			pick = agent
	if pick == null:
		return
	var goal := _goal_for(pick)
	var squad: Squad = _sweeper(hq, goal)   # Fahndung geht vor dem Absuchen: zuerst einen Absucher umlenken
	if squad == null:
		squad = hq.garrison
		if squad != null and squad.mission == Mission.NONE:
			_set_asleep(squad, false)
		if squad == null or squad.members.is_empty() or squad.mission != Mission.NONE:
			squad = _spawn_squad(hq, false) if _reinforcements_out() < MAX_REINFORCEMENTS else null
	if squad == null:
		return  # Nachschub gekappt oder globales Limit erreicht: Es kommt keine Verstärkung
	_start_mission(squad, Mission.WANTED, pick, goal)
	hq.cooldown = DISPATCH_INTERVAL


## Angriff auf eine Fraktion: aus der Ferne (oder auf die Wachen der Zentrale) -> die Zentrale jagt den Angreifer.
## UNGESEHENER MD-9-MORD (Meta "unseen_kill", combat.dissolve_now): Niemand hat Täter oder Opfer gesehen – die Zentrale
## erfährt nichts, kein Beleg, keine Jagd, kein geweckter Stammtrupp (Wunsch: Der Dissolver ist von hinten sehr stark).
func _on_attacked(shooter, victim) -> void:
	if not _placed or not is_instance_valid(victim) or not _npc_combat._is_squad_member(shooter):
		return
	if victim.get("role") == null or _npc_combat._is_squad_member(victim):
		return
	if victim.has_meta("unseen_kill"):
		return
	var hq := headquarters_of(FACTION_OF_ROLE.get(victim.role, ""))
	if hq == null:
		return
	var agent = shooter if shooter.has_method("set_disguised") else shooter.persuaded_by
	# Beleg für die endlose Jagd (_check_hunts). Ohne Stammtrupp kein alter Weg – der Ort wird dann selbst geschätzt.
	if hq.garrison == null:
		_note_attack(hq, agent, victim, shooter, Vector3.INF)
		return
	_set_asleep(hq.garrison, false)
	if hq.garrison.members.is_empty():
		_note_attack(hq, agent, victim, shooter, Vector3.INF)
		return
	var remote := _flat(shooter.global_position, victim.global_position) >= REMOTE_ATTACK_RANGE
	var reported := _reported_spot(victim, shooter)
	_note_attack(hq, agent, victim, shooter, reported)
	var guard: bool = victim in hq.garrison.members
	var squad := hq.garrison
	if squad.mission == Mission.HUNT and squad.agent == agent:
		squad.contact = 0.0  # neuer Angriff: Spur ist frisch
		if remote and _flat(squad.goal, reported) > NEW_GOAL_DISTANCE:
			_set_goal(squad, reported)
		return
	if squad.mission == Mission.SWEEP and (remote or guard) and _may_hunt(hq.key):
		_start_mission(squad, Mission.HUNT, agent, reported)   # der absuchende Stammtrupp hat den Täter: jetzt jagt er
		return
	if squad.mission != Mission.NONE or not (remote or guard):
		return
	if guard and not remote:
		_provoke_members(squad, agent)  # vor der Tür: die Wachen wehren sich gemeinsam
		return
	if not _may_hunt(hq.key):
		return  # Mission ohne Polizei: Die Polizeizentrale jagt niemanden, ihre Wachen bleiben
	_start_mission(squad, Mission.HUNT, agent, reported)


func _start_mission(squad: Squad, mission: Mission, agent, goal: Vector3) -> void:
	_set_asleep(squad, false)
	if mission != Mission.SWEEP:
		_cancel_scans(squad)   # ein Absucher wird umgelenkt: laufende Scans enden, alle gehen mit
	squad.mission = mission
	squad.agent = agent
	squad.contact = 0.0
	squad.searched.clear()
	for member in squad.members:
		member.set_weapon_drawn(true)
		member.facing_override = false
	if mission == Mission.HUNT:
		_provoke_members(squad, agent)
	_set_goal(squad, goal)
	if squad.hq.key == "police":
		_sfx.play_police_at(squad.members[0].global_position)
	if agent != null:
		dispatched.emit(squad.hq.info["name"], agent)   # Absuchen (SWEEP) hat kein Ziel – sein Banner kommt vom Fund


func _provoke_members(squad: Squad, agent) -> void:
	squad.provoke_timer = 10.0
	for member in squad.members:
		_npc_combat.provoke(member, agent)


## Einsatz beendet: zurück zur Zentrale (Verstärkung verschwindet dort).
## Einsatz beendet: zurück zur Zentrale (Verstärkung verschwindet dort). Aus einem Obergeschoss führt dorthin
## kein Weg – erst herunter, dann gilt es. Idempotent, denn _update_squad ruft es bei kalter Spur in JEDEM
## Frame; ohne die Sperre in _leave() liefe der Abstieg nie in seine Uhr.
func _return_home(squad: Squad) -> void:
	if squad.state == State.SEARCH and squad.level > 0:
		squad.after = After.HOME
		_leave(squad)
		return
	squad.mission = Mission.NONE
	squad.agent = null
	squad.state = State.RETURN
	squad.entry = null
	squad.level = 0
	squad.repath = 0.0
	squad.time = 0.0
	_clear_label(squad, false)


## Neues Ziel. Steht der Trupp in einem OBERGESCHOSS, darf er NICHT einfach losmarschieren: Seine Navigation
## ist dort die Etagen-Karte, und auf der gibt es keinen Weg nach draußen. Er liefe gegen die Fassade, bis ihn
## nach 60 s der Zeitzähler erlöst – eine Minute sichtbarer Unsinn. Also erst mit dem Aufzug herunter und
## hinaus (After.GOAL), dann gilt das neue Ziel. Die Unterschrift bleibt Vector3: Alle vier Aufrufer bleiben
## unberührt.
func _set_goal(squad: Squad, pos: Vector3) -> void:
	var spot := _spot(squad.agent, pos)
	squad.goal_entry = spot["entry"]
	squad.goal_level = int(spot["level"])
	squad.goal_ms = Time.get_ticks_msec()
	if squad.state == State.SEARCH and squad.level > 0:
		squad.pending = pos
		squad.after = After.GOAL
		_leave(squad)
		return
	squad.goal = _navigation.closest_point(pos)  # Sichtungen liegen nicht immer auf dem NavMesh
	squad.state = State.ARRIVE
	squad.entry = null
	squad.level = 0
	squad.repath = 0.0
	squad.time = 0.0
	_clear_label(squad, false)


## Etage, in die der Trupp DIREKT fahren darf – 0 = keine, dann wird von unten durchgekämmt. Drei Bedingungen:
## Die Sichtung muss DIESES Haus meinen, sie muss frisch sein (LEVEL_TIP_MAX_AGE), und der Aufzug muss dort halten
## (is_stop: Etagen, Dach UND Keller). Das ist die eine Stelle, die "es sei denn sie weiß, wo ich bin" entscheidet.
func _known_level(squad: Squad) -> int:
	if squad.goal_level <= 0 or squad.goal_entry != squad.entry or squad.entry == null:
		return 0
	if float(Time.get_ticks_msec() - squad.goal_ms) / 1000.0 > LEVEL_TIP_MAX_AGE:
		return 0
	# Früher "goal_level >= selectable_floors": Das warf jeden Keller hinaus (B1 ist intern 28, siehe levels.gd)
	if not _interiors.is_stop(squad.entry, squad.goal_level):
		return 0
	return squad.goal_level


## Letzter bekannter Ort – oder, ohne frische Sichtung, ein ungefährer Hinweis.
func _goal_for(agent) -> Vector3:
	var known: Dictionary = _last_known.get(agent, {})
	if not known.is_empty() and Time.get_ticks_msec() - int(known["ms"]) < SIGHTING_MAX_AGE * 1000.0:
		return known["pos"]
	var tip: Vector3 = agent.global_position + Vector3(randf_range(-1, 1), 0.0, randf_range(-1, 1)).normalized() * randf() * TIP_ERROR
	return _navigation.closest_point(tip)


## Öffentlich für die Polizei-Einsatzsteuerung (police_response.gd: Bulli bei MEISTGESUCHT) und die Besatzungen (police_crews.gd):
## dieselbe Zielwahl wie für die Fahndungstrupps – letzte frische Sichtung, sonst ein ungefährer Hinweis (TIP_ERROR).
func goal_for(agent) -> Vector3:
	return _goal_for(agent)


# ==============================================================================
#  ABLAUF EINES TRUPPS
# ==============================================================================

## Ein Takt eines Trupps: erst der Ablauf (_run_squad), danach die Marschkolonne (_step_column) – in dieser
## Reihenfolge, damit ein Ablauf ohne Marschbefehl (Gefecht, Wache, Razzia) die Kolonne im SELBEN Takt beendet.
func _update_squad(squad: Squad, delta: float, run := true) -> void:
	if run:
		# marching gilt bis zum nächsten Ablauf-Schritt (dazwischen marschiert die Kolonne weiter)
		squad.marching = false
		var step := squad.logic_dt
		squad.logic_dt = 0.0
		_run_squad(squad, step)
	_step_column(squad, delta)


func _run_squad(squad: Squad, delta: float) -> void:
	if squad.asleep:
		return
	for member in squad.members.duplicate():
		if not is_instance_valid(member) or member.is_dead:
			if is_instance_valid(member):
				_interiors.unwatch(member)
				var light: Node = member.get_node_or_null("Flashlight")
				if light != null:
					light.queue_free()
			squad.members.erase(member)
		elif member.persuaded_by != null:
			_release_converted(squad, member)
	if squad.members.is_empty():
		_clear_label(squad, false)
		_squads.erase(squad)
		if squad.mission != Mission.NONE and squad.hq != null:
			squad.hq.cooldown = maxf(squad.hq.cooldown, REPLACE_DELAY)   # Ersatz erst nach REPLACE_DELAY
		if squad.hq.garrison == squad:
			squad.hq.garrison = null
		return
	squad.time += delta
	squad.repath -= delta
	var ready: Array = []
	var fighting = null
	# Steht der Trupp gerade Wache? Nur dann lässt die Polizei ihn auch beim Schießen in Ruhe
	# (npc_combat._police_pursues). Auch der Stammtrupp einer Zentrale rückt zur Fahndung aus (State.ARRIVE,
	# SEARCH, PATROL) – unterwegs ist er ein bewaffneter Haufen wie jeder andere: Schießt er, greift die Streife ein.
	var on_post: bool = squad.state == State.GUARD
	for member in squad.members:
		member.set_meta("garrison", on_post)
		if member.is_psycho():
			continue  # Psychogas: steuert sich selbst; sonst liefe der Trupp zu ihm – in die Wolke
		if member.in_combat and not member.displaced:
			# displaced heißt hier: in der Aufzugskabine. npc_combat steigt bei process_mode == DISABLED
			# sofort aus und kommt nie zu der Stelle, die in_combat aufräumt – genau dieses process_mode
			# setzt _hide_walker. Ohne die Bedingung gälte ein Mitfahrer den ganzen Trupp über als "im
			# Gefecht", seine Position friert am Einstieg ein, und der Trupp liefe jeden Takt zur
			# Unterstützung an eine Stelle, an der niemand steht.
			fighting = member
		elif member.has_meta("sweep_scanning"):
			pass   # scannt gerade jemanden (sweep_scans) – nicht in der Formation, kommt danach wieder dazu
		elif BreakRoles.on_break(member):
			pass   # in der Pause (breaks.gd führt ihn) – sein Posten bleibt frei, bis er zurück ist (_update_guard)
		elif not member.is_down and not member.displaced:
			ready.append(member)
			if _column_waits(squad, member):
				# Der Führende steht ABSICHTLICH, solange er auf Nachzügler wartet (march_column bremst ihn bis auf 0).
				# Ein Ausweichschritt wäre ein fremder Befehl: Die Kolonne bräche, und alle liefen wieder einzeln los.
				# Hängt er dagegen bei vollem Tempo fest, bekommt er ihn wie jeder andere – gemessen 2026-09-30 stand
				# ein Führender ohne ihn 87 s an einer Straßenecke (walker._watch_jam kam nicht frei). Die Kolonne bricht
				# dann (BROKEN), die anderen gehen auf ihre Plätze, und zur nächsten REPATH-Runde steht eine neue.
				member.set_meta("stuck_time", 0.0)
			else:
				_unstick(member, delta)
			if squad.mission != Mission.NONE and not member.weapon_drawn:
				member.set_weapon_drawn(true)
	if squad.mission == Mission.HUNT:
		squad.contact = 0.0 if fighting != null else squad.contact + delta
		squad.provoke_timer -= delta
		if squad.provoke_timer <= 0.0:
			_provoke_members(squad, squad.agent)
		# Eine begonnene Razzia wird zu Ende gebracht. Ein Hochhaus kostet jetzt bis zu zwei Minuten; mit der
		# alten Regel bräche ein Jagdtrupp nach HUNT_COLD_TIME im dritten Stock ab und ginge nach Hause – und
		# der Spieler sähe sie ausgerechnet dann abziehen, wenn sie ihn fast hätten. Ist der Gejagte tot oder
		# weg, endet es weiterhin sofort.
		var raiding: bool = squad.state == State.SEARCH and not squad.leaving
		if not is_instance_valid(squad.agent) or not squad.agent.is_alive():
			_return_home(squad)
		elif squad.contact > HUNT_COLD_TIME and not raiding:
			_return_home(squad)
	elif squad.mission == Mission.SWEEP:
		squad.sweep_left -= delta
		var inside: bool = squad.state == State.SEARCH and not squad.leaving
		if squad.sweep_left <= 0.0 and (not inside or squad.sweep_left < -SWEEP_OVERTIME):
			_return_home(squad)
		elif sweep_scans != null:
			_sweep_scan(squad, ready, delta)
	_recover_strays(squad, ready, delta)
	_rescue_stragglers(squad, ready, delta)
	if ready.is_empty():
		return
	# Gefecht: die übrigen kommen zur Unterstützung (Wachen nur in der Nähe der Zentrale)
	if fighting != null and (squad.state != State.GUARD or _flat(fighting.global_position, squad.hq.door) < SUPPORT_RANGE):
		_set_status(squad, "in combat")
		# Plätze wie bisher um den Kämpfer (FORMATION ab dem zweiten Platz, 1,5-fach), jetzt über _move_formation:
		# von weiter weg als Kolonne, und der Mittelpunkt wird EINMAL eingerastet statt je Mitglied (_snap_for
		# kostete bis zu vier closest_point à 0,7 ms je REPATH – ausgerechnet im Gefecht).
		_move_formation(squad, ready, fighting.global_position, RUN_SPEED, 1, 1.5, SUPPORT_DRIFT)
		return
	match squad.state:
		State.GUARD:
			_update_guard(squad, ready)
		State.ARRIVE:
			_set_status(squad, _mission_text(squad, "moving in"))
			_move_formation(squad, ready, squad.goal, RUN_SPEED)
			var head = _march_head(squad, ready)
			var stuck: bool = squad.time > 4.0 and head.nav_agent.is_navigation_finished()
			if _flat(head.global_position, squad.goal) < ARRIVE_DISTANCE or stuck or squad.time > 60.0:
				_next_building(squad, head.global_position)
		State.SEARCH:
			_update_search(squad, ready, delta)
		State.PATROL:
			_set_status(squad, _mission_text(squad, "patrolling"))
			_move_formation(squad, ready, squad.target, SEARCH_SPEED)
			var head = _march_head(squad, ready)
			if _flat(head.global_position, squad.target) < ARRIVE_DISTANCE or squad.time > 25.0:
				squad.searched.clear()  # von vorn: der Gesuchte könnte zurückgekehrt sein
				_next_building(squad, head.global_position)
		State.RETURN:
			_set_status(squad, "returning to HQ")
			_move_formation(squad, ready, squad.hq.door, SEARCH_SPEED)
			if _flat(_march_head(squad, ready).global_position, squad.hq.door) < ARRIVE_DISTANCE or squad.time > 120.0:
				if squad.garrison:
					squad.state = State.GUARD
					squad.repath = 0.0
				elif not _hq_supplies(squad.hq):
					_absorb(squad)   # Nachschub gekappt: Heimkehrer füllen die Wache auf (bewachen auch Trümmer)
				else:
					_despawn(squad)  # Verstärkung geht in die Zentrale


## Vom Persuadertron bekehrt: Das Mitglied gehört ab jetzt dem Spieler (pedestrian.persuaded_by) und läuft mit
## dessen Trupp. Bisher blieb es in squad.members stehen – und dann zog die Zentrale weiter an derselben Figur:
## _update_guard schickte sie alle 2 s auf ihren Posten zurück, _move_formation nahm sie mit auf Razzia,
## _set_status schrieb "Wache" darüber, und beim Ruhen (_set_asleep) oder Abrücken (_despawn) wurde sie per
## remove_person aus der Welt genommen – ein Gefolgsmann, der mitten im Einsatz verschwindet. Deshalb hier
## loslassen, genau einmal, und zwar im selben Takt, in dem die Toten ausgetragen werden:
##   - aus den Mitgliedern streichen: Die Zentrale zählt ihn als fehlend und bestellt Ersatz per Shuttle
##     (_check_garrisons) – aus ihrer Sicht ist er übergelaufen, nicht ruhend;
##   - Türwache der laufenden Razzia? Dann steht dort ab jetzt niemand (_hold_guard kennt null);
##   - die Merkmale der Zentrale ablegen: "garrison" (npc_combat hielte ihn sonst für eine Postenwache),
##     "faction_hq" (street_crime und police_response lassen Zentralenleute in Ruhe), "squad_status" (die
##     Zielanzeige schriebe sonst weiter "Polizeizentrale: Wache" über einen Gefolgsmann), dazu die eigenen
##     Zähler stuck_time / stray_time;
##   - die Taschenlampe der Polizeitrupps aus: Gefolgsleute schlafen nie (activity_manager), ein SpotLight3D,
##     das für immer mit dem Trupp des Spielers mitläuft, kostet Licht-Budget, das nichts erklärt.
## NICHT abgemeldet wird er bei den Innenräumen (_interiors.unwatch): Ein Gefolgsmann geht mit dem Trupp in
## Häuser und fährt Aufzug – dafür muss building_interiors wissen, auf welcher Etage er steht. Dieselbe Liste
## benutzt der Gefolgsleute-Verwalter; ein unwatch von hier löschte dessen Anmeldung.
func _release_converted(squad: Squad, member) -> void:
	if squad.column != null and (member == squad.column.leader or squad.column.members.has(member)):
		_end_column(squad)   # er gehört jetzt dem Spieler; der Rest stellt sich beim nächsten Marschbefehl neu auf
	squad.members.erase(member)
	if squad.guard == member:
		squad.guard = null
	for key: String in ["garrison", "faction_hq", "squad_status", "stuck_time", "stray_time"]:
		if member.has_meta(key):
			member.remove_meta(key)
	var light: Node = member.get_node_or_null("Flashlight")
	if light != null:
		light.queue_free()


# ------------------------------------------------------------------------------
#  WACHPOSTEN VOR DEN MAUERN (HQ.outer, siehe OUTER_RESPAWN)
# ------------------------------------------------------------------------------

## Posten einer Zentrale aus den Metas ihres Körpers (barracks.gd _mark_security). Ohne outer_units in FACTIONS oder ohne Meta: keine.
## Der Punkt rastet auf das Netz ein (Gehweg vor der Mauer).
func _outer_slots(hq: HQ) -> Array:
	var slots: Array = []
	var units: Array = hq.info.get("outer_units", [])
	var body = hq.entry.body
	if units.is_empty() or body == null or not is_instance_valid(body) or not body.has_meta("outer_posts"):
		return slots
	var posts: Array = body.get_meta("outer_posts")
	for i in mini(posts.size(), units.size()):
		var post: Dictionary = posts[i]
		slots.append({"pos": _navigation.closest_point(post["pos"]), "face": post["face"], "unit": units[i], "member": null,
			"state": Outer.ASLEEP, "timer": 0.0})
	return slots


## Sekundentakt: jeden Posten ruhen lassen, wecken, bewachen lassen oder ersetzen.
func _check_outer(step: float) -> void:
	for hq in headquarters:
		for slot: Dictionary in hq.outer:
			_update_outer(hq, slot, step)


func _update_outer(hq: HQ, slot: Dictionary, step: float) -> void:
	var near := _agent_distance(slot["pos"])
	match int(slot["state"]):
		Outer.ASLEEP:
			# Bewusst _hq_alive, nicht _hq_supplies: Ist nur das Radar aus, stehen die ruhenden Posten wieder auf (wie die Wachen).
			if near < WAKE_DISTANCE and _hq_alive(hq):
				_outer_spawn(hq, slot)
		Outer.UP:
			var member = slot["member"]
			# Gefallen, entfernt oder bekehrt (dann ist es ein Gefolgsmann, kein Posten mehr): Der Platz wird nach einer Weile neu besetzt.
			if member == null or not is_instance_valid(member) or member.is_dead or member.persuaded_by != null:
				slot["member"] = null
				slot["state"] = Outer.DEAD
				slot["timer"] = 0.0
				return
			if member.in_combat or member.is_down or _npc_combat.is_attacking(member):
				return   # im Gefecht führt npc_tactics – kein Befehl dazwischen
			# in der Pause: breaks.gd führt ihn, danach stellt _outer_tend ihn zurück. Ruhen (= entfernen) nur, wenn ihn dabei
			# niemand sieht – sonst verschwände er vor der Kamera an der Noodle Bar
			if BreakRoles.on_break(member) and (near <= SLEEP_DISTANCE or hq.destroyed or _seen_on_break(member)):
				return
			if near > SLEEP_DISTANCE and not hq.destroyed:
				# Trümmerwache ruht nie (wie _check_sleep): Ohne Haus stünde sie beim Aufwachen nicht wieder auf
				_interiors.unwatch(member)
				_crowd.remove_person(member)
				slot["member"] = null
				slot["state"] = Outer.ASLEEP
				return
			_outer_tend(hq, slot, member)
		Outer.DEAD:
			if not _hq_supplies(hq):
				return   # Nachschub gekappt (Radar, Zerstörung): niemand rückt nach
			slot["timer"] = float(slot["timer"]) + step
			if float(slot["timer"]) >= OUTER_RESPAWN and near > OUTER_CLEAR:
				slot["state"] = Outer.ASLEEP   # steht wieder da, sobald ein Agent in WAKE_DISTANCE kommt


func _outer_spawn(hq: HQ, slot: Dictionary) -> void:
	var member = _spawn_member(hq, slot["unit"], slot["pos"], true)
	if member == null:
		return
	slot["member"] = member
	slot["state"] = Outer.UP
	_register_outer_break(member, hq, slot)
	_outer_tend(hq, slot, member)


## Auf den Posten stehen und nach außen schauen (wie _update_guard der Wachen an der Tür).
func _outer_tend(hq: HQ, slot: Dictionary, member) -> void:
	member.speed_factor = SEARCH_SPEED
	member.set_weapon_drawn(hq.info["guard_drawn"])
	var pos: Vector3 = slot["pos"]
	if _flat(member.global_position, pos) > 0.8:
		member.facing_override = false
		member.post_sway = false
		member.move_to(pos)
	else:
		member.facing_override = true
		member.post_sway = true   # Wache schwenkt um ihre Blickrichtung (walker.post_turn)
		member.face_point = pos + (slot["face"] as Vector3) * 8.0


## Waagerechter Abstand zum nächsten Agenten (wie _check_sleep, ohne Rücksicht darauf, ob er lebt).
func _agent_distance(p: Vector3) -> float:
	var nearest := INF
	for agent in Squads.all_agents():
		nearest = minf(nearest, _flat(agent.global_position, p))
	return nearest


## Wachen weit weg von allen Agenten ruhen, sobald sie auf ihren Posten stehen; kommt ein Agent näher, wachen sie auf.
func _check_sleep() -> void:
	for hq in headquarters:
		var squad := hq.garrison
		if squad == null or squad.mission != Mission.NONE:
			continue
		var nearest := INF
		for agent in Squads.all_agents():
			nearest = minf(nearest, _flat(agent.global_position, hq.door))
		if squad.asleep:
			if nearest < WAKE_DISTANCE:
				_set_asleep(squad, false)
			continue
		if hq.destroyed:
			continue   # Trümmerwache ruht nie: Ohne Haus stünde sie beim Aufwachen nicht wieder auf (_set_asleep)
		if squad.state != State.GUARD or nearest < SLEEP_DISTANCE:
			continue
		var settled := true
		for member in squad.members:
			# in der Pause: Ruhen hieße entfernen – vor der Kamera an der Noodle Bar nicht; ungesehen schon (breaks.gd merkt sich
			# seinen Takt über den Schlüssel des Postens)
			if member.in_combat or member.is_down or _npc_combat.is_attacking(member) \
					or (BreakRoles.on_break(member) and _seen_on_break(member)):
				settled = false
		if settled:
			_set_asleep(squad, true)


## Wachen ruhen lassen (entfernen, nur die Zahl merken) oder auf ihren Posten wieder aufstellen.
func _set_asleep(squad: Squad, asleep: bool) -> void:
	if squad == null or squad.asleep == asleep:
		return
	squad.asleep = asleep
	var hq := squad.hq
	var units: Array = hq.info["units"]
	if asleep:
		_end_column(squad)   # Gurt: Wachen ruhen nur im Zustand GUARD, und dort läuft keine Kolonne
		squad.sleeping = 0
		for member in squad.members:
			# Gurt zu _release_converted: Ein Bekehrter ruht nie mit den Wachen und zählt nicht als ruhende Wache.
			if is_instance_valid(member) and not member.is_dead and member.persuaded_by == null:
				_interiors.unwatch(member)
				_crowd.remove_person(member)
				squad.sleeping += 1
		squad.members.clear()
		return
	# Bewusst _hq_alive, NICHT _hq_supplies: Ist nur das Radar aus, stehen die ruhenden Wachen wieder auf.
	if not _hq_alive(hq):
		# Die Zentrale ist eingestürzt, während ihre Wachen ruhten: Sie kommen nicht wieder.
		# _update_squad räumt den leeren Trupp im nächsten Takt auf und setzt hq.garrison auf null.
		squad.sleeping = 0
		return
	for i in squad.sleeping:
		squad.members.append(_spawn_member(hq, units[i % units.size()], hq.posts[i % hq.posts.size()], squad.garrison))
	squad.sleeping = 0
	squad.state = State.GUARD
	squad.repath = 0.0


## Hängt ein Mitglied fest (Engstelle, Gedränge), kurz zur Seite ausweichen; der nächste Laufbefehl führt weiter.
func _unstick(member, delta: float) -> void:
	var stuck: float = member.get_meta("stuck_time", 0.0)
	# Granatensprung (npc_tactics) zuerst: is_navigation_finished suchte sonst den Weg neu, ein move_to bräche den Sprung ab
	if member.hold_still or member.is_hopping() or member.nav_agent.is_navigation_finished() or member.velocity.length() > 0.3:
		stuck = 0.0
	else:
		stuck += delta
	if stuck > STUCK_TIME:
		stuck = 0.0
		var side := Vector3(randf_range(-1, 1), 0.0, randf_range(-1, 1)).normalized() * 2.0
		member.move_to(_snap_for(member, member.global_position + side))
	member.set_meta("stuck_time", stuck)


## LETZTE INSTANZ gegen Zurückgebliebene (Konstanten und Anlass: RESCUE_*). Gemessen wird nur beim Straßenmarsch (ARRIVE,
## PATROL, RETURN) im 0,5-s-Takt: Stillstand = weniger als RESCUE_MOVE Bewegung seit dem Bezugspunkt, Weg nicht zu Ende,
## nicht absichtlich gehalten (hold_still, wartender Führender der Kolonne). Drinnen (Erdgeschoss/Etagen) nie – dort verteilt
## sich das Team mit Absicht (Razzia, Türwache).
func _rescue_stragglers(squad: Squad, ready: Array, delta: float) -> void:
	if squad.state != State.ARRIVE and squad.state != State.PATROL and squad.state != State.RETURN:
		squad.rescue_clock = 0.0
		return
	squad.rescue_clock += delta
	if squad.rescue_clock < RESCUE_CLOCK:
		return
	var dt := squad.rescue_clock
	squad.rescue_clock = 0.0
	for member in ready:
		var here: Vector3 = member.global_position
		var ref: Vector3 = member.get_meta("rescue_ref", Vector3.INF)
		var deliberate: bool = member.hold_still or member.nav_agent.is_navigation_finished() 				or _interiors.floor_of(member) >= 0 or _column_waits(squad, member)
		if deliberate or not ref.is_finite() or _flat(here, ref) > RESCUE_MOVE:
			member.set_meta("rescue_ref", here)
			member.set_meta("rescue_still", 0.0)
			continue
		var still: float = float(member.get_meta("rescue_still", 0.0)) + dt
		member.set_meta("rescue_still", still)
		if still < RESCUE_TIME:
			continue
		var mate = null
		var mate_gap := INF
		for other in ready:
			if other != member and _interiors.floor_of(other) < 0:
				var gap := _flat(other.global_position, here)
				if gap < mate_gap:
					mate_gap = gap
					mate = other
		var spot := Vector3.INF
		if mate != null and mate_gap > RESCUE_FAR:
			spot = _spot_beside(member, mate, ready)
		elif still >= RESCUE_STALL and _flat(here, member.nav_agent.target_position) > RESCUE_GOAL:
			spot = _spot_along_path(member)
		if not spot.is_finite() or _in_view(here) or _in_view(spot):
			continue   # nichts gefunden oder jemand sieht zu: im nächsten Takt noch einmal
		var goal: Vector3 = member.nav_agent.target_position
		member.global_position = spot   # das Netz liegt knapp über dem Belag, die Schwerkraft setzt ihn ab (wie walker._try_hop)
		member.velocity = Vector3.ZERO
		member.move_to(goal)            # dasselbe Ziel: Weg von hier neu; die Kolonne erkennt ihren Befehl weiter
		member.set_meta("rescue_ref", spot)
		member.set_meta("rescue_still", 0.0)
		member.set_meta("stuck_time", 0.0)
		rescued += 1


## Freie Stelle neben dem Kameraden: acht Punkte im Kreis (RESCUE_MATE), je einer MUSS auf den Ebenen des Mitglieds liegen
## (Weg von dort zum Kameraden kurz, ohne Innenräume) und von den anderen frei sein. Vector3.INF, wenn keine taugt.
func _spot_beside(member, mate, ready: Array) -> Vector3:
	var map: RID = _navigation.get_world_3d().navigation_map
	var layers: int = member.nav_agent.navigation_layers & ~Config.NAV_LAYER_INTERIOR
	var center: Vector3 = mate.global_position
	var first := randf() * TAU
	for k in 8:
		var a := first + TAU * float(k) / 8.0
		var want := center + Vector3(cos(a), 0.0, sin(a)) * RESCUE_MATE
		var path := Walker.jam_path(map, want, center, layers)
		if path.size() < 2:
			continue
		var spot: Vector3 = path[0]
		var length := 0.0
		for i in range(1, path.size()):
			length += _flat(path[i], path[i - 1])
		if _flat(spot, want) > 0.6 or _flat(path[path.size() - 1], center) > 0.8 or length > 4.0 * RESCUE_MATE:
			continue
		var free := true
		for other in ready:
			if other != member and _flat(other.global_position, spot) < 1.0:
				free = false
				break
		if free:
			return spot
	return Vector3.INF


## Stelle RESCUE_HOP m weiter auf dem eigenen Weg (der Führende oder der ganze Trupp steckt fest, es gibt keinen Kameraden,
## zu dem man ihn setzen könnte). Vector3.INF, wenn der Rest des Wegs kürzer als zwei Sprünge ist (dann ist er fast da).
func _spot_along_path(member) -> Vector3:
	var nav: NavigationAgent3D = member.nav_agent
	var path := nav.get_current_navigation_path()
	var from := maxi(nav.get_current_navigation_path_index() - 1, 0)
	if path.size() < 2 or from >= path.size() - 1:
		return Vector3.INF
	var rest := 0.0
	var prev: Vector3 = member.global_position
	for i in range(from + 1, path.size()):
		rest += _flat(path[i], prev)
		prev = path[i]
	if rest < 2.0 * RESCUE_HOP:
		return Vector3.INF
	var walked := 0.0
	prev = member.global_position
	for i in range(from + 1, path.size()):
		var seg := _flat(path[i], prev)
		if walked + seg >= RESCUE_HOP:
			return prev.lerp(path[i], (RESCUE_HOP - walked) / maxf(seg, 0.001))
		walked += seg
		prev = path[i]
	return Vector3.INF


## Liegt der Punkt im Bild der Kamera? Dann wird dort niemand versetzt. Ohne Kamera (Tests ohne Fenster) gilt: unbeobachtet.
func _in_view(p: Vector3) -> bool:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return false
	for lift in [0.0, 0.9, 1.8]:
		if cam.is_position_in_frustum(p + Vector3.UP * lift):
			return true
	return false


## Wachen: auf den Posten vor der Tür stehen und nach außen schauen.
func _update_guard(squad: Squad, ready: Array) -> void:
	_set_status(squad, "on guard")
	if squad.repath > 0.0:
		return
	squad.repath = 2.0
	var outward: Vector3 = squad.hq.entry.door_normal * 8.0
	for i in ready.size():
		var member = ready[i]
		# Fester Posten je MITGLIED (Platz in squad.members), nicht je Bereitem: Geht einer in die Pause, rückten die anderen sonst
		# einen Posten weiter und er würde beim Zurückkommen auf einen fremden Platz geschickt – sein Posten bleibt einfach frei
		var slot := maxi(squad.members.find(member), 0)
		var post: Vector3 = squad.hq.posts[slot % squad.hq.posts.size()]
		member.speed_factor = SEARCH_SPEED
		member.set_weapon_drawn(squad.hq.info["guard_drawn"])
		if _flat(member.global_position, post) > 0.8:
			member.facing_override = false
			member.post_sway = false
			member.move_to(post)
		else:
			member.facing_override = true
			member.post_sway = true   # Wache schwenkt um ihre Blickrichtung (walker.post_turn)
			member.face_point = post + outward


## PAUSEN (siehe BreakRoles oben): Stammwache anmelden – Gruppe je Zentrale, Platz = Posten, Blick nach draußen, rauchen meist
## neben dem Posten, manchmal Mittag in der Noodle Bar. key = Posten (fester Zeitplan, auch für den Nachrücker).
func _register_break(member, hq: HQ, pos: Vector3) -> void:
	var post := hq.posts.find(pos)
	# Ohne "home": Rückkehrpunkt ist die Stelle, an der er beim Losgehen stand – _break_ok lässt ihn nur von SEINEM Posten gehen
	# (_update_guard: Posten je Platz in squad.members). pos wäre bei Nachrückern der Landeplatz des Shuttles und nach dem Tod
	# eines Kameraden ein fremder Posten: Er liefe nach der Pause erst dorthin.
	BreakRoles.register(member, "guard", {
		"group": "hq:" + hq.key,
		"cap": GUARD_BREAK_SHARE,
		"facing": hq.entry.door_normal,
		"entry": hq.entry,
		"floor": 0,
		"key": "hq:%s:%d" % [hq.key, post] if post >= 0 else "",
		"activities": ["smoke", "lunch"],
		"prefer": "smoke",
		"can_leave": _break_ok.bind(hq),
		"alert": _break_alert.bind(hq),
		"detach": _break_detach,
		"resume": _break_resume.bind(hq),
	})


## Posten vor den Mauern: eigene Gruppe (ein Drittel der Mauerwache), Platz und Blick des Postens. _spawn_member hat ihn eben als
## Torwache angemeldet – neu anmelden.
func _register_outer_break(member, hq: HQ, slot: Dictionary) -> void:
	BreakRoles.unregister(member)
	BreakRoles.register(member, "guard", {
		"group": "hq_outer:" + hq.key,
		"cap": GUARD_BREAK_SHARE,
		"home": slot["pos"],
		"facing": slot["face"],
		"key": "hq_outer:%s:%d" % [hq.key, hq.outer.find(slot)],
		"activities": ["smoke", "lunch"],
		"prefer": "smoke",
		"can_leave": _outer_break_ok.bind(hq),
		"alert": _outer_break_alert.bind(hq),
		"detach": _break_detach,
		"resume": _break_resume.bind(hq),
	})


## Darf diese Torwache jetzt gehen? Nur in Ruhe (Trupp steht Wache, keine Fahndung/Jagd/Absuche, keiner im Gefecht) und von
## ihrem Posten aus.
func _break_ok(member, hq: HQ) -> bool:
	var squad := hq.garrison
	if squad == null or squad.asleep or squad.state != State.GUARD or squad.mission != Mission.NONE \
			or not squad.members.has(member) or _faction_alert(hq) or hq.posts.is_empty():
		return false
	for mate in squad.members:
		if is_instance_valid(mate) and (mate.in_combat or (_npc_combat != null and _npc_combat.is_attacking(mate))):
			return false
	if BreakRoles.on_break(member):
		return true   # schon unterwegs: nur Aufruhr und Gefecht oben brechen die Pause ab
	var post: Vector3 = hq.posts[squad.members.find(member) % hq.posts.size()]
	return _flat(member.global_position, post) <= 1.5


func _outer_break_ok(member, hq: HQ) -> bool:
	if _faction_alert(hq) or member.in_combat:
		return false
	for slot: Dictionary in hq.outer:
		if slot["member"] == member:
			if BreakRoles.on_break(member):
				return true
			return int(slot["state"]) == Outer.UP and _flat(member.global_position, slot["pos"]) <= 1.5
	return false


## Rollen-Alarm WÄHREND der Pause (breaks.gd fragt ihn je Takt): Die Zentrale rückt aus, sucht ab oder kämpft – dann sofort zurück.
## _break_ok prüft in der Pause nur noch genau das (der Platz zählt erst beim Losgehen).
func _break_alert(member, hq: HQ) -> bool:
	return not _break_ok(member, hq)


func _outer_break_alert(member, hq: HQ) -> bool:
	return not _outer_break_ok(member, hq)


## Sieht man diese Wache in ihrer Pause (im Bild oder nah an einem Agenten)? Dann wird sie nicht weggeräumt (_check_sleep, _update_outer).
func _seen_on_break(member) -> bool:
	return _in_view(member.global_position) or _agent_distance(member.global_position) <= SLEEP_DISTANCE


## Ist die Zentrale in Aufruhr? Zerstört, Jagd aus Belegen, irgendein Trupp von ihr im Einsatz (Fahndung, Jagd, Absuchen – das ist
## auch die „aufgeflogen“-Jagd, hunting_factions) oder – bei der Polizei – ein Agent GESUCHT.
func _faction_alert(hq: HQ) -> bool:
	if hq.destroyed or not _hq_alive(hq) or _hunts.has(hq.key):
		return true
	for squad in _squads:
		if squad.hq == hq and squad.mission != Mission.NONE:
			return true
	return hq.key == "police" and _notoriety != null and _notoriety.has_method("top_stage") and int(_notoriety.top_stage()) >= 2


## Loslassen: kein Blick nach draußen, kein Schwenken, Waffe weg (die Hände halten Zigarette oder Schale)
func _break_detach(member) -> void:
	if not is_instance_valid(member) or member.is_dead:
		return
	member.facing_override = false
	member.post_sway = false
	if member.weapon_drawn:
		member.set_weapon_drawn(false)


## Zurück: gleich wieder auf den Posten (_update_guard bzw. _outer_tend ziehen auch die Waffe wieder)
func _break_resume(_member, hq: HQ) -> void:
	if hq.garrison != null:
		hq.garrison.repath = 0.0


func _despawn(squad: Squad) -> void:
	_end_column(squad)
	for member in squad.members:
		# Gurt zu _release_converted: Ein Gefolgsmann geht nicht mit der Verstärkung in die Zentrale.
		if is_instance_valid(member) and member.persuaded_by == null:
			_interiors.unwatch(member)
			if not member.is_dead:
				_crowd.remove_person(member)
	_clear_label(squad, false)
	_squads.erase(squad)


## ABSUCH-TRUPP SCANNT (Nutzer 2026-10-11: „Jeder Trupp, der nur die Gegend absucht, geht zu jedem in seinem Sichtfeld hin
## und scannt denjenigen. Haben meine Agents Waffen außer Messer, wird das Feuer eröffnet.“): Alle SWEEP_SCAN_TICK schaut
## jedes Mitglied in seinen Kegel (sweep_scans.find_target); den ersten Fund geht EINER scannen, die anderen suchen weiter.
## Nicht während Aufzug, Fahrt und Abstieg (der Trupp muss beisammen sein; ein laufender Scan endet beim Sammeln am
## Aufzug, _start_lift) und nicht auf dem Heimweg. Die Türwache einer Razzia scannt nie – sie hält die Tür (_hold_guard).
## Der Scanner verlässt sofort Kolonne und ready: Weder march_column noch der Ablauf dieses Takts überschreiben sein Ziel.
func _sweep_scan(squad: Squad, ready: Array, delta: float) -> void:
	squad.scan_tick -= delta
	if squad.scan_tick > 0.0:
		return
	squad.scan_tick = SWEEP_SCAN_TICK
	if squad.state == State.GUARD or squad.state == State.RETURN:
		return
	if squad.state == State.SEARCH and (squad.leaving or not (squad.phase == Phase.SWEEP or squad.phase == Phase.DOOR)):
		return
	for member in squad.members:
		if is_instance_valid(member) and member.has_meta("sweep_scanning"):
			return   # einer scannt schon
	for member in ready:
		if squad.state == State.SEARCH and member == squad.guard:
			continue
		var target = sweep_scans.find_target(member)
		if target != null:
			_leave_column(squad, member)
			ready.erase(member)
			sweep_scans.start(member, target, _on_sweep_scan.bind(squad), squad.hq.info["color"], squad.hq.key.to_upper())
			return


## Laufende Scans der Mitglieder abbrechen (Aufzug, anderer Einsatz) – sie sind danach wieder einsatzbereit.
func _cancel_scans(squad: Squad) -> void:
	if sweep_scans == null or not is_instance_valid(sweep_scans):
		return
	for member in squad.members:
		if is_instance_valid(member) and member.has_meta("sweep_scanning"):
			sweep_scans.cancel(member)


## member verlässt die laufende Marschkolonne (er geht scannen). Führender: Kolonne beenden, die anderen stellen sich im
## selben Takt neu auf (repath = 0, wie bei einem neuen Ziel in _move_formation). Folgender: nur er fällt heraus, genau wie
## march_column._check einen Verklemmten entlässt (Tempo zurück, keine Spur-Befehle mehr) – sonst gäbe die Kolonne ihm alle
## TICK ein neues Spurziel, und je nach Takt gewänne sie gegen die Befehle des Scans.
func _leave_column(squad: Squad, member) -> void:
	var column = squad.column
	if column == null:
		return
	if member == column.leader:
		_end_column(squad)
		squad.repath = 0.0
		return
	if not column.members.has(member):
		return
	column.members.erase(member)
	column.issued.erase(member)
	column.factor.erase(member)
	column.next_issue.erase(member)
	column.stall.erase(member)
	member.speed_factor = float(column.base_speed.get(member, member.speed_factor))
	member.pace_cap = INF
	column.base_speed.erase(member)


## Scan fertig: Ein Agent mit Waffen außer Messer -> Feuer eröffnen. Der Trupp jagt ihn ab jetzt (Mission.HUNT, provoziert –
## npc_combat schießt), und es ist ein Beleg für die Jagd der Zentrale. Die Polizei macht ihn dazu GESUCHT (police_scan).
## Banner wie bei der Polizeikontrolle (notoriety.scan_result): „… SCAN: AGENT n IDENTIFIED“ bzw. „NO WEAPON FOUND“.
## Versus 0.9 (E1) Nacharbeit (2026-11-22), A19: bei POLICE CHECKS ON CAUSE ohne Anlass kein Ergebnis, keine Jagd – _note_hunt/HUNT
## hingen bisher nur an armed (Kit-Uzi). Wie police_scan, für jede Zentrale (Auswahl: sweep_scans._agent_ok).
## EIN REGELWERK (E-R) (2026-11-23), M10: notoriety.scan_ok statt „versus_calm and not vs_scan_ok“ (RANDOM: immer true).
func _on_sweep_scan(_scanner, target, finished: bool, armed: bool, squad: Squad) -> void:
	if not finished or target == null or not is_instance_valid(target) or not target.has_method("set_disguised"):
		return
	if _notoriety != null and not _notoriety.scan_ok(target): return
	if _notoriety != null:
		if squad.hq.key == "police":
			_notoriety.police_scan(target, "POLICE", 1 if armed else 0)
		else:
			_notoriety.scan_result.emit(target, short_name(squad.hq.key), armed)
	if not armed or not _squads.has(squad) or squad.members.is_empty():
		return
	_note_hunt(squad.hq.key, target, target.global_position, true)
	_start_mission(squad, Mission.HUNT, target, target.global_position)


func _mission_text(squad: Squad, text: String) -> String:
	if squad.mission == Mission.SWEEP:
		return "searching the area, %s" % text
	if squad.agent == null or not is_instance_valid(squad.agent):
		return text
	var verb := "tracking" if squad.mission == Mission.WANTED else "hunting"
	return "%s Agent %d, %s" % [verb, squad.agent.number, text]


## Nächstes noch nicht durchsuchtes, erreichbares Gebäude beim letzten bekannten Ort (kurze Wege bevorzugt) –
## oder Streife, wenn alles durchsucht ist.
func _next_building(squad: Squad, from: Vector3) -> void:
	_clear_label(squad, true)
	squad.entry = null
	squad.time = 0.0
	squad.repath = 0.0
	var best = null
	var best_door := Vector3.ZERO
	var best_score := INF
	for entry in _interiors.entries:
		# Die eigene Zentrale nur, wenn der Gesuchte zuletzt DRIN gesehen wurde (z. B. oben am Radar)
		if squad.searched.has(entry) or _taken(entry, squad) or (entry == squad.hq.entry and squad.goal_entry != entry):
			continue
		var to_goal := _flat(entry.body.global_position, squad.goal)
		if to_goal >= SEARCH_RADIUS:
			continue
		var score := to_goal + 0.5 * _flat(entry.body.global_position, from)
		# Weiß der Trupp, in WELCHEM Haus der Gesuchte gesehen wurde, geht er genau dorthin – auch wenn ein
		# anderes näher an der Meldung steht. Eine Sichtung im Obergeschoss rastet über closest_point
		# irgendwo auf der Straße ein, und das ist zwischen dicht stehenden Häusern nicht eindeutig: Sonst
		# durchsucht er das Nachbarhaus, während der Gesuchte im 6. OG nebenan sitzt.
		if entry == squad.goal_entry and squad.goal_level > 0:
			score -= SEARCH_RADIUS
		if score >= best_score:
			continue
		var door = _entry_door(entry)
		if door == null or not _reachable(from, door):
			squad.searched[entry] = true  # Tür nicht erreichbar – oder alle versiegelt (siehe Kopf): abgehakt, kein Neuversuch
			continue
		best = entry
		best_door = door
		best_score = score
	if best == null:
		squad.state = State.PATROL
		var offset := Vector3(randf_range(-1, 1), 0.0, randf_range(-1, 1)).normalized() * randf_range(8.0, PATROL_RADIUS)
		squad.target = _navigation.closest_point(squad.goal + offset)
		return
	squad.state = State.SEARCH
	squad.entry = best
	squad.door = best_door
	squad.points = []
	squad.step = 0
	squad.step_time = 0.0
	squad.building_time = 0.0
	squad.phase = Phase.DOOR
	squad.phase_time = 0.0
	squad.level = 0
	squad.next_level = 0
	squad.plan.clear()
	squad.after = After.NEXT
	squad.leaving = false
	squad.guard = null


## Durchsuchung eines Gebäudes – eine Razzia über ALLE Etagen: zur Tür, Erdgeschoss absuchen, mit dem Aufzug
## Etage für Etage nach oben, zuletzt das Dach, dann in EINER Fahrt herunter und hinaus. Weiß der Trupp aus
## einer frischen Sichtung, in welcher Etage der Gesuchte steht, fährt er sofort dorthin und arbeitet sich von
## dort nach außen. Einer sichert die ganze Zeit die Haustür.
## Hier steht kein Wort über Polizei oder Zentrale: Ein Trupp der Unguided macht in seinem Hochhaus dasselbe.
func _update_search(squad: Squad, ready: Array, delta: float) -> void:
	squad.building_time += delta
	squad.phase_time += delta
	if not _interiors.entries.has(squad.entry):
		_after_building(squad, squad.door)  # Haus eingestürzt: remove_building hat alle vor die Tür gesetzt
		return
	if squad.building_time > Config.SQUAD_RAID_TIMEOUT:
		_leave(squad)
	var team := _team(squad, ready)
	if team.is_empty():
		# Alle sitzen in der Kabine. Es gibt niemanden, dem man etwas befehlen könnte – displaced heißt:
		# nicht im Raum. Nur die Phase nachziehen, damit die Fahrt nicht in der Sammelphase hängen bleibt.
		if squad.phase == Phase.LIFT:
			squad.phase = Phase.RIDE
			squad.phase_time = 0.0
		return
	match squad.phase:
		Phase.DOOR:
			_search_door(squad, ready, team)
		Phase.SWEEP:
			_search_sweep(squad, team, delta)
		Phase.LIFT:
			_search_lift(squad, team)
		Phase.RIDE:
			_search_ride(squad, team)
		Phase.EXIT:
			_search_exit(squad, ready, team)


## Wer gerade durchsucht: die einsatzbereiten Mitglieder ohne die Türwache und ohne die, die im Aufzug sitzen.
## Ein Mitfahrer ist displaced, unsichtbar, ohne Kollision, und seine Position bleibt am Einstiegsort stehen –
## wer ihn als team[0] zum Maßstab nähme, rechnete mit einer Stelle, an der niemand steht.
func _team(squad: Squad, ready: Array) -> Array:
	var team: Array = []
	for member in ready:
		if member != squad.guard and not _interiors.is_riding(member):
			team.append(member)
	return team


## Zur Tür joggen. Dort teilt sich der Trupp: Einer bleibt als Wache stehen (ab drei Mann), der Rest geht
## hinein. Die Wache wird EINMAL bestimmt und bleibt es die ganze Razzia über – bisher wurde sie in jedem Takt
## neu gewählt, und dann stünde die "Wache an der Tür" plötzlich im 4. OG. Sie macht aus dem Haus eine Falle
## statt eines Wartezimmers: Der Vordereingang ist von der Straße aus sichtbar dicht.
func _search_door(squad: Squad, ready: Array, team: Array) -> void:
	_set_status(squad, _mission_text(squad, "heading to next building"))
	_move_formation(squad, ready, squad.door, RUN_SPEED)
	if _flat(team[0].global_position, squad.door) >= 2.5:
		if squad.phase_time > DOOR_TIMEOUT:
			_after_building(squad, squad.door)  # Tür nicht erreicht: dieses Haus abhaken
		return
	squad.guard = ready[ready.size() - 1] if ready.size() >= 3 else null
	squad.level = 0
	squad.building_time = 0.0
	_show_label(squad)
	if is_instance_valid(squad.agent) and _flat(squad.door, squad.agent.global_position) < 20.0:
		search_started.emit(squad.agent, squad.door)
	_plan_levels(squad, squad.entry)
	# "Es sei denn sie weiß, wo ich bin": Steht die gemeldete Etage vorn im Plan, wird das Erdgeschoss
	# übersprungen und sofort gefahren. Genau hier, einmal, beim Durchschreiten der Tür.
	if not squad.plan.is_empty() and squad.plan[0] == _known_level(squad):
		_next_level(squad)
		return
	_start_sweep(squad)


## Reihenfolge der Etagen einer Razzia. Ohne Aufzug bleibt die Liste leer – dann IST das Erdgeschoss das
## Gebäude, genau wie bisher, und an Flachbauten ändert sich nichts. Sonst alle Obergeschosse von unten nach
## oben und zuletzt das DACH: Es ist die oberste wählbare Ebene, der Spieler kann dort stehen, es kostet nur
## eine Fahrt mehr – und ohne es wäre "rauf aufs Dach" der garantierte Ausweg.
## KELLER (Etappe 4): Die Kellerebenen des Aufzugs (lift_stops, intern 28/29) kommen dazu – zusätzlich zu SQUAD_RAID_FLOORS,
## höchstens zwei Fahrten mehr. Sortiert wird nach Levels.rank (B2 -2, B1 -1, Etage n -> n), nie nach der Zahl: Sonst stünden
## die Keller als „Etage 28“ über dem Dach. Der Trupp kämmt also von ganz unten nach oben: G (an der Tür), B2, B1, 1, 2 … Dach –
## so viele Fahrten wie „erst hinauf, dann hinunter“, aber eine durchgehende Richtung.
## Weiß der Trupp die Etage, sortiert sich der ganze Plan nach dem Abstand zu ihr (in Ebenen, rank): Sie steht vorn, und wer
## dort nicht mehr ist, ist eine Ebene höher oder tiefer – nicht im Erdgeschoss. Gleich weit: die tiefere zuerst.
func _plan_levels(squad: Squad, entry) -> void:
	squad.plan.clear()
	if entry == null or entry.lift.is_empty():
		return
	var top: int = mini(_interiors.selectable_floors(entry), Config.SQUAD_RAID_FLOORS + 1)
	for level in range(1, top):
		squad.plan.append(level)
	for level: int in _interiors.lift_stops(entry):
		if Levels.is_basement(level):
			squad.plan.append(level)
	squad.plan.sort_custom(_by_rank_gap.bind(0, false))
	var hint := _known_level(squad)
	if hint > 0 and squad.plan.has(hint):
		squad.plan.sort_custom(_by_rank_gap.bind(Levels.rank(hint), true))


## Vergleich für _plan_levels: by_gap = nach Abstand zu mark (in Ebenen), sonst/bei Gleichstand nach Höhe (rank) aufsteigend.
static func _by_rank_gap(a: int, b: int, mark: int, by_gap: bool) -> bool:
	var rank_a := Levels.rank(a)
	var rank_b := Levels.rank(b)
	if by_gap:
		var gap_a := absi(rank_a - mark)
		var gap_b := absi(rank_b - mark)
		if gap_a != gap_b:
			return gap_a < gap_b
	return rank_a < rank_b


## Wegpunkte der aktuellen Etage holen und losschicken. Das ERDGESCHOSS behält seine vier Punkte aus dem
## Grundriss – dort gibt es keine Trennwände und es gilt die Stadt-Karte, also bleibt _room_points unverändert.
## Jede Etage darüber bekommt die Raummitten aus building_interiors.floor_points(): Nur die liegen
## nachweislich auf der Navigation DIESER Etage, und nur sie kennen die Trennwände, die es oben immer gibt.
func _start_sweep(squad: Squad) -> void:
	squad.points = _room_points(squad.entry) if squad.level <= 0 \
		else _interiors.floor_points(squad.entry, squad.level, Config.SQUAD_FLOOR_POINTS)
	squad.step = 0
	squad.step_time = 0.0
	squad.phase_time = 0.0
	squad.repath = 0.0
	squad.phase = Phase.SWEEP
	_label_floor(squad)


func _search_sweep(squad: Squad, team: Array, delta: float) -> void:
	_set_status(squad, _mission_text(squad, _floor_text(squad)))
	_blink_label(squad, team[0])
	squad.step_time += delta
	var limit: float = 8.0 + ROOM_POINT_TIME * squad.points.size() if squad.level <= 0 else Config.SQUAD_FLOOR_TIME
	if squad.step >= squad.points.size() or squad.phase_time > limit:
		_next_level(squad)
		return
	if squad.repath <= 0.0:
		squad.repath = REPATH
		for j in team.size():
			var index := mini(squad.step + j, squad.points.size() - 1)
			var spread := Vector3(0.6 * j, 0.0, 0.0) if squad.step + j >= squad.points.size() else Vector3.ZERO
			team[j].speed_factor = SEARCH_SPEED
			# NICHT über _navigation einrasten: Das ist die Stadt-Karte, oben käme die Straße heraus. Die
			# Punkte sind schon auf der Navigation ihrer Etage eingerastet.
			team[j].move_to(squad.points[index] + spread)
		_hold_guard(squad)
	var lead_point: Vector3 = squad.points[squad.step]
	var arrived: bool = _flat(team[0].global_position, lead_point) < 1.6 \
		or (squad.step_time > 1.0 and team[0].nav_agent.is_navigation_finished())
	if arrived or squad.step_time > ROOM_POINT_TIME:
		squad.step += maxi(1, team.size())
		squad.step_time = 0.0
		squad.repath = 0.0


## Etage abgehakt: die nächste aus dem Plan – oder hinaus.
func _next_level(squad: Squad) -> void:
	if squad.plan.is_empty():
		_leave(squad)
		return
	squad.next_level = squad.plan.pop_front()
	_start_lift(squad)


## Zum Aufzug der AKTUELLEN Etage sammeln. lift_spot liefert Vector3.INF nur, wenn das Haus gar keinen Aufzug
## hat – dann hätte _plan_levels auch keine Etage geliefert. Die Prüfung ist der Gurt, nicht der Fall.
func _start_lift(squad: Squad) -> void:
	squad.lift_point = _interiors.lift_spot(squad.entry, squad.level)
	if not squad.lift_point.is_finite():
		_leave(squad)
		return
	# Wer gerade scannt (sweep_scans), fehlt in ready/team und bliebe auf dieser Etage zurück: Der Scan endet hier, ab dem
	# nächsten Takt sammelt er sich mit den anderen am Aufzug.
	_cancel_scans(squad)
	squad.phase = Phase.LIFT
	squad.phase_time = 0.0
	squad.repath = 0.0


## Am Aufzug sammeln und GEMEINSAM einsteigen. lift_spot liegt 1,80 m vor der Kabinenmitte, also innerhalb von
## Config.LIFT_REACH 2,5. Eingestiegen wird trotzdem mit COMPANION_REACH: Die Formation zieht eine Vierergruppe
## gut zwei Meter auseinander. Und nur wer im SELBEN Takt von derselben zur selben Etage fährt, teilt sich die
## Kabine (_shared_ride) – sonst gondelt jeder einzeln hoch und die Stockwerksanzeige springt.
func _search_lift(squad: Squad, team: Array) -> void:
	_set_status(squad, _mission_text(squad, "taking the elevator"))
	if squad.repath <= 0.0:
		squad.repath = REPATH
		for i in team.size():
			team[i].facing_override = false
			team[i].speed_factor = SEARCH_SPEED
			team[i].move_to(squad.lift_point + FORMATION[i % FORMATION.size()] * 0.6)
		_hold_guard(squad)
	var late: bool = squad.phase_time > Config.SQUAD_LIFT_GATHER
	var reach: float = STRAY_REACH if late else Config.COMPANION_REACH
	var waiting := false
	for member in team:
		if _interiors.floor_of(member) != squad.level or not _interiors.ride(member, squad.next_level, reach):
			waiting = true
	if waiting and not late:
		return
	squad.phase = Phase.RIDE
	squad.phase_time = 0.0


## In der Kabine: warten, bis niemand mehr fährt. Danach zählt die Etage, auf der der Trupp WIRKLICH steht,
## und nicht der eigene Zähler – eine abgebrochene Fahrt setzt die Figur auf ihre EINSTIEGSetage zurück.
## Gefragt wird NICHT ready[0]: Nach dem displaced-Filter ist das per Konstruktion der Nachzügler, der gerade
## nicht mitgefahren ist. Gezählt wird die ZIELetage, sobald einer dort steht, sonst die höchste (nach Levels.rank),
## auf der noch jemand im richtigen Gebäude steht. KELLER (Etappe 4): Mit der rohen Zahl (maxi) wäre B1 = 28 „höher“
## als jede Etage – eine Fahrt hinunter, bei der einer oben blieb, hätte sonst den Zurückgebliebenen gezählt.
func _search_ride(squad: Squad, team: Array) -> void:
	_set_status(squad, _mission_text(squad, "taking the elevator"))
	for member in squad.members:
		if _interiors.is_riding(member):
			return
	var level := -1
	for member in team:
		if _interiors.building_of(member) != squad.entry:
			continue
		var at: int = _interiors.floor_of(member)
		if at == squad.next_level:
			level = at
			break
		if at >= 0 and (level < 0 or Levels.rank(at) > Levels.rank(level)):
			level = at
	if level < 0:
		_after_building(squad, squad.door)  # niemand mehr im Haus: hier ist die Razzia zu Ende
		return
	squad.level = level
	if level != squad.next_level or squad.leaving:
		squad.leaving = true   # Fahrt misslungen oder Abbruch läuft: keine neue Etage mehr, nur noch heraus
		squad.plan.clear()
		squad.phase = Phase.EXIT
		squad.phase_time = 0.0
		squad.repath = 0.0
		return
	_start_sweep(squad)


## Razzia beenden: erst hinunter, dann hinaus. Idempotent, denn der Abbruch kann jeden Takt neu angefordert
## werden. Ohne die Sperre würde phase_time laufend auf 0 zurückgesetzt und der Abstieg liefe nie in seine
## Zeitgrenze.
func _leave(squad: Squad) -> void:
	if squad.leaving:
		return
	squad.leaving = true
	squad.plan.clear()
	squad.phase = Phase.EXIT
	squad.phase_time = 0.0
	squad.repath = 0.0


func _search_exit(squad: Squad, ready: Array, team: Array) -> void:
	_set_status(squad, _mission_text(squad, "leaving the building"))
	if squad.level > 0:
		# Noch oben: in EINER Fahrt ins Erdgeschoss (vom Dach 2,5 s). Etage für Etage abzusteigen dauerte
		# dreimal so lang und sähe nicht nach Abrücken aus, sondern nach Umzug.
		squad.next_level = 0
		_start_lift(squad)
		if squad.phase == Phase.LIFT:
			return
		squad.level = 0  # kein Aufzug mehr: zu Fuß weiter, mehr können wir nicht tun
	_move_formation(squad, ready, squad.door, SEARCH_SPEED)
	if _flat(team[0].global_position, squad.door) < 3.0 or squad.phase_time > DOOR_TIMEOUT:
		_after_building(squad, team[0].global_position)


## Der Trupp steht wieder vor der Tür (ersetzt _finish_building). Jetzt erst gilt, was während der Razzia
## beschlossen wurde: nächstes Gebäude, ein neues Ziel oder zurück zur Zentrale. Mitten im Haus umzudisponieren
## geht nicht – von der sechsten Etage führt kein Weg auf die Straße.
func _after_building(squad: Squad, from: Vector3) -> void:
	if squad.entry != null:
		squad.searched[squad.entry] = true
	squad.guard = null
	squad.leaving = false
	squad.level = 0
	squad.plan.clear()
	squad.phase = Phase.DOOR
	var after := squad.after
	squad.after = After.NEXT
	match after:
		After.HOME:
			_return_home(squad)
		After.GOAL:
			_set_goal(squad, squad.pending)
		_:
			_next_building(squad, from)


## Die Wache hält ihren Posten an der Haustür, egal in welcher Etage der Rest gerade ist. Sie steht draußen,
## also wird ihr Ziel auf der Stadt-Karte eingerastet – _snap_for wäre hier falsch, sie soll ja nicht mit hoch.
func _hold_guard(squad: Squad) -> void:
	if squad.guard == null or not is_instance_valid(squad.guard) or squad.guard.is_down:
		return
	squad.guard.facing_override = false
	squad.guard.speed_factor = SEARCH_SPEED
	squad.guard.move_to(_navigation.closest_point(squad.door))


## Laufziel auf der Karte, auf der die Figur GERADE steht. _navigation.closest_point kennt nur die Stadt-Karte:
## Ein Fahnder im 5. OG bekäme damit einen Punkt auf der Straße unter sich; sein NavigationAgent rechnet aber
## auf der Etagen-Karte, rastet den Punkt dort in die nächstbeste Ecke ein und läuft los, ohne je anzukommen –
## kein Absturz, nur stiller Unsinn, bis eine Zeitgrenze greift. Oben wird deshalb gar nicht eingerastet:
## move_to() ersetzt die Höhe ohnehin durch die eigene.
func _snap_for(member, point: Vector3) -> Vector3:
	return point if _interiors.floor_of(member) > 0 else _navigation.closest_point(point)


## Wer nach der Razzia noch in einer Etage steht (Aufzug verpasst, im Gefecht aufgehalten, umgeworfen gewesen,
## Fahrt abgebrochen), kommt dort NIE von allein herunter: Es gibt keine Treppe, und auf der Etagen-Karte liegt
## kein einziger Punkt der Stadt. Er bekommt deshalb den Aufzug – und wer nach Config.SQUAD_STRAY_TIME immer
## noch oben steht, wird vor die Tür gesetzt (denselben Weg nimmt ein Einsturz für alle).
## Er fällt dafür aus ready heraus, sonst überschriebe der Trupp seinen Rückweg mit jedem Laufbefehl.
func _recover_strays(squad: Squad, ready: Array, delta: float) -> void:
	for i in range(ready.size() - 1, -1, -1):
		var member = ready[i]
		var level: int = _interiors.floor_of(member)
		var entry = _interiors.building_of(member)
		if level <= 0 or entry == null or (entry == squad.entry and squad.state == State.SEARCH):
			member.set_meta("stray_time", 0.0)
			continue
		ready.remove_at(i)
		var stray: float = float(member.get_meta("stray_time", 0.0)) + delta
		member.set_meta("stray_time", stray)
		if stray > Config.SQUAD_STRAY_TIME:
			member.set_meta("stray_time", 0.0)
			_interiors.put_outside(member)
			continue
		if _interiors.ride(member, 0, STRAY_REACH):
			continue
		var cabin: Vector3 = _interiors.lift_spot(entry, level)
		if cabin.is_finite():
			member.speed_factor = RUN_SPEED
			member.move_to(cabin)


## Wie Status und Tafel die Etage nennen – dieselbe Zählung wie der Stockwerkswähler des Spielers.
func _floor_text(squad: Squad) -> String:
	if squad.level <= 0:
		return "searching ground floor"
	if squad.entry != null and _interiors.rooftop_level(squad.entry) == squad.level:
		return "searching the roof"
	# Levels.label: ein Keller heißt "basement n" (nie "floor 28"), sonst "floor n" wie bisher
	return "searching %s" % Levels.label(squad.level).to_lower()


## Die Tafel über der Tür nennt die Etage. Von der Straße liest man, wie weit sich die Razzia hochgearbeitet
## hat, ohne die Etage selbst sehen zu müssen – und wer im Haus sitzt, sieht es beim Blick aus dem Fenster.
func _label_floor(squad: Squad) -> void:
	if squad.label == null or not is_instance_valid(squad.label):
		return
	var who: String = "POLICE" if squad.hq.key == "police" else squad.hq.info["name"]
	squad.label.text = "%s SEARCHING" % who
	if squad.level > 0 and squad.entry != null:
		# Levels.label: ein Keller heißt BASEMENT n, nie FLOOR 28 (und nie ROOF – Keller haben dort Vorrang)
		var floor_name := Levels.label(squad.level, _interiors.rooftop_level(squad.entry) == squad.level)
		squad.label.text += " · %s" % floor_name


## Die Tafel blinkt wie bisher – und STEIGT MIT. level_height() kennt auch das Dach, das nicht im Etagenraster
## liegt; FLOOR_HEIGHT x level wäre dort um viele Meter daneben. Im KELLER ist level_height negativ – die Tafel bleibt
## dann über der Tür (nicht unter 0), sonst steckte sie in der Erde.
func _blink_label(squad: Squad, lead) -> void:
	if squad.label == null or not is_instance_valid(squad.label):
		return
	squad.label.visible = fmod(squad.building_time, 0.8) < 0.55
	squad.label.global_position = squad.door + Vector3.UP * (3.4 + maxf(_interiors.level_height(lead), 0.0))


## STRASSENMARSCH des Trupps zu point. Plätze am Ziel: eingerasteter point + FORMATION[i + shift] * spacing.
## MARSCHKOLONNE (Nutzerwünsche 2026-09-30: „Agenten sollen möglichst zusammen laufen, sich am besten nicht trennen“,
## „checke, dass jeder Squad zusammen läuft“): Bisher bekam jedes Mitglied alle REPATH seinen Platz und damit seine
## EIGENE Wegsuche. Gemessen (kleine Karte, zwei Stammtrupps, je ~95 m Luftlinie hin und zurück): Wer einmal hing
## oder später loslief, holte nie wieder auf – Spreizung bis 21 m beim Ausrücken, 8,7 m über den ganzen Rückweg,
## Routenabweichung bis 16 m.
## Jetzt stellt ein weiter Marsch (ab MarchColumn.MIN_DISTANCE 12 m) eine Kolonne auf: Der dem Ziel nächste führt, die
## anderen laufen in seiner Spur, er bremst und wartet auf Nachzügler (march_column.gd). Solange derselbe Marsch läuft
## (point höchstens drift verschoben), bekommen nur Mitglieder AUSSERHALB der Kolonne alle REPATH ihren Platz
## (herausgefallen, wieder aufgestanden, anfangs weiter als JOIN weg); wer inzwischen nah genug ist, lässt sie neu
## aufstellen (_column_rejoin). Kurze Wege, Etagen und die Etagenkarte: wie bisher je Mitglied direkt.
## Gemessen mit Kolonne (gleiches Messskript): Ausrücken Median 5,3 m / Max 7,1 m, Rückweg Median 4,1–5,2 m (die Kolonne
## ist GAP 1,35 x 3 = 4 m lang); Ausreißer nur noch beim Sammeln am Start (Nachzügler aus dem Aufzug). Wer durch ein
## gebautes Erdgeschoss läuft, steht auf dessen Etagenkarte (building_interiors._sync_walker_map) – dort ruht die
## Kolonne (march_column.usable) und steht nach dem Ausgang wieder (gemessen: 7 s von 55 s ohne Kolonne).
## Beendet wird sie in _step_column, sobald ein Takt ohne Marschbefehl vergeht (Gefecht, Wache, Razzia, Aufzug …).
func _move_formation(squad: Squad, ready: Array, point: Vector3, speed: float, shift := 0, spacing := 1.0,
		drift := 0.5) -> void:
	squad.marching = true
	if squad.column != null:
		if _flat(point, squad.column_point) <= drift and not _column_rejoin(squad, ready):
			_column_others(squad, ready, point, speed, shift, spacing)
			return
		_end_column(squad)
		squad.repath = 0.0   # neues Ziel oder Nachzügler: sofort neu aufstellen, nicht erst nach REPATH
	if squad.repath > 0.0:
		return
	squad.repath = REPATH
	# EINMAL EINRASTEN, nicht je Mitglied: closest_point kostet auf der Stadtkarte gemessen 0,7 ms, und die
	# Wegsuche des NavigationAgent rastet jedes Ziel ohnehin selbst auf das Netz ein. Die Formationsversätze
	# (höchstens 2,6 m) kommen danach dazu. Vorher waren es vier Abfragen je Trupp alle REPATH Sekunden –
	# im Gefecht Spitzen von 3–7 ms. Oben auf einer Etage wird wie in _snap_for gar nicht eingerastet.
	var center := Vector3.INF
	var slots := {}
	var group: Array = []
	for i in ready.size():
		var member = ready[i]
		member.facing_override = false
		member.speed_factor = speed   # vor start(): die Kolonne rechnet ihr Tempo relativ zu diesem Wert
		var offset: Vector3 = FORMATION[(i + shift) % FORMATION.size()] * spacing
		if _interiors.floor_of(member) > 0:
			member.move_to(point + offset)
			continue
		if not center.is_finite():
			center = _navigation.closest_point(point)
		slots[member] = center + offset
		if MarchColumn.usable(member):
			group.append(member)
		else:
			member.move_to(slots[member])   # z. B. noch auf der Etagenkarte: start() nähme sonst niemanden mit
	if group.size() >= 2:
		squad.column = MarchColumn.start(group, center, slots)
		if squad.column != null:
			squad.column_point = point
			squad.column_center = center
			squad.column_time = 0.0
			return
	for member in group:
		member.move_to(slots[member])


## Laufende Kolonne: Nur wer NICHT in ihr läuft, bekommt alle REPATH seinen Platz wie bisher. Die in der Kolonne
## steuert march_column – ein Befehl von hier wäre für sie ein fremder und nähme sie heraus.
func _column_others(squad: Squad, ready: Array, point: Vector3, speed: float, shift: int, spacing: float) -> void:
	if squad.repath > 0.0:
		return
	squad.repath = REPATH
	var column = squad.column
	for i in ready.size():
		var member = ready[i]
		member.facing_override = false
		if member == column.leader:
			# DASSELBE Ziel neu setzen: NavigationAgent3D rechnet bei jedem Setzen den Weg neu, march_column sieht
			# weiter seinen eigenen Befehl (verglichen wird nur x/z). Bisher bekam jedes Mitglied alle REPATH sein
			# Ziel neu und damit einen frischen Weg; der Führende einer Kolonne bekäme es nur einmal beim Aufstellen –
			# ein verklemmter Weg (gemessen: 87 s an einer Ecke, Weg nicht zu Ende, kein Schritt) bliebe für immer.
			if column.slots.has(member):
				member.move_to(column.slots[member])
			continue
		if column.members.has(member):
			continue
		member.speed_factor = speed
		var offset: Vector3 = FORMATION[(i + shift) % FORMATION.size()] * spacing
		if _interiors.floor_of(member) > 0:
			member.move_to(point + offset)
		else:
			member.move_to(column.slots.get(member, squad.column_center + offset))


## Neu aufstellen, damit ein Mitglied wieder mitläuft? Ja, wenn jemand einsatzbereit auf der Stadtkarte steht, nicht
## in der Kolonne läuft (nach einem Ausweichschritt herausgefallen, wieder aufgestanden, anfangs zu weit weg) und
## inzwischen höchstens JOIN vom Führenden entfernt ist – frühestens COLUMN_REJOIN nach dem Aufstellen, nur zur
## REPATH-Runde und nie im Endspurt (final: alle gehen ohnehin auf ihre Plätze).
func _column_rejoin(squad: Squad, ready: Array) -> bool:
	var column = squad.column
	if column.final or squad.column_time < COLUMN_REJOIN or squad.repath > 0.0 or not is_instance_valid(column.leader):
		return false
	for member in ready:
		if member == column.leader or column.members.has(member) or not MarchColumn.usable(member):
			continue
		if _flat(member.global_position, column.leader.global_position) <= MarchColumn.JOIN:
			return true
	return false


## Wartet member als Führender der laufenden Kolonne gerade ABSICHTLICH auf Nachzügler? march_column drosselt ihn
## dafür unter seinen Startwert (ab 6 m Rückstand bis 0). Unter der Hälfte zählt es als Warten.
func _column_waits(squad: Squad, member) -> bool:
	var column = squad.column
	if column == null or member != column.leader:
		return false
	return float(member.speed_factor) < 0.5 * float(column.base_speed.get(member, member.speed_factor))


## Wer den Marsch anführt: der Führende der laufenden Kolonne, sonst wie bisher das erste einsatzbereite Mitglied.
## An ihm wird die Ankunft gemessen – die Folgenden erreichen laufend ihren wandernden Spurpunkt, bei ihnen hieße
## "Weg zu Ende" nicht "angekommen" (in ARRIVE löste das sonst nach 4 s die Durchsuchung am falschen Ort aus).
func _march_head(squad: Squad, ready: Array):
	if squad.column != null and ready.has(squad.column.leader):
		return squad.column.leader
	return ready[0]


## Die Kolonne läuft nur, solange der Trupp in diesem Takt marschiert ist. Jeder andere Ablauf (Gefecht, Wache,
## Razzia, Aufzug, Ruhen, Trupp aufgelöst) beendet sie – NACH seinen Befehlen, siehe _end_column.
func _step_column(squad: Squad, delta: float) -> void:
	if squad.column == null:
		return
	if not squad.marching or squad.asleep or not _squads.has(squad):
		_end_column(squad)
		return
	squad.column_time += delta
	if squad.column.step(delta) != MarchColumn.RUNNING:
		squad.column = null   # DONE (alle auf ihren Plätzen) oder BROKEN (Führender weg – die anderen gehen direkt)


## Kolonne abbrechen. release() setzt jeden auf sein Starttempo zurück – wer aber schon einem anderen Befehl folgt
## (Unterstützung mit RUN_SPEED, Suche mit SEARCH_SPEED, npc_combat), behält das Tempo dieses Befehls. Wer noch in der
## Spur lief, bleibt stehen, bis der neue Ablauf ihn schickt (spätestens nach REPATH).
func _end_column(squad: Squad) -> void:
	var column = squad.column
	squad.column = null
	if column == null:
		return
	var taken := {}
	for member in column.base_speed.keys():   # .keys(): freigegebene Schlüssel derselben Adresse machen 'for in dict' endlos
		if is_instance_valid(member) and not _column_order(column, member):
			taken[member] = member.speed_factor
	column.cancel(false)
	for member in taken.keys():  # .keys(): freigegebene Schlüssel derselben Adresse machen 'for in dict' endlos
		member.speed_factor = taken[member]


## Folgt member gerade dem letzten Befehl der Kolonne? Dieselbe Prüfung wie march_column._belongs (ohne Lebenszeichen).
static func _column_order(column, member) -> bool:
	var given: Variant = column.issued.get(member)
	if given == null:
		return false
	var now: Vector3 = member.nav_agent.target_position
	return Vector2(now.x - (given as Vector3).x, now.z - (given as Vector3).z).length() < 0.05


func _taken(entry, squad: Squad) -> bool:
	for other in _squads:
		if other != squad and other.entry == entry:
			return true
	return false


# ==============================================================================
#  GEBÄUDE UND WEGE
# ==============================================================================

## Führt ein Weg (Gehwege, Fahrbahn, Innenräume) von from bis zur Tür?
func _reachable(from: Vector3, door: Vector3) -> bool:
	var map: RID = _navigation.get_world_3d().navigation_map
	var layers := Config.NAV_LAYER_WALKWAY | Config.NAV_LAYER_INTERIOR
	var path := Walker.jam_path(map, _navigation.closest_point(from), door, layers)
	return not path.is_empty() and _flat(path[path.size() - 1], door) < 1.5


## Begehbarer Punkt vor der Tür (null, wenn es dort kein NavMesh gibt). NUR die Lage – ob die Tür offen ist, sagt _entry_door.
## Die Zentralenwahl fragt bewusst diese Fassung: Ihre Kandidatenliste (und damit die Würfelfolge) bleibt so wie vor den
## versiegelten Türen; versiegelte Häuser überspringt sie erst bei der Wahl (_hq_shut).
func _door_point(entry):
	var n: Vector3 = entry.door_normal
	var tangent := n.cross(Vector3.UP)
	var center: Vector3 = entry.body.global_position
	var outside: Vector3 = center + tangent * entry.door_offset + n * (MeshFactory.facade_half_extent(entry.size, n) + 1.3)
	# 0,3 m über dem Gehweg; mit Gelände über dem Boden vor der Tür (closest_point rastet im Raum ein)
	outside.y = 0.3 if not Terrain.active else Terrain.ground_at(outside.x, outside.z) + 0.2
	var p: Vector3 = _navigation.closest_point(outside)
	return p if _flat(p, outside) < 1.5 else null


## Tür, durch die ein Trupp HINEIN kann: _door_point, solange das Haus eine offene Straßentür hat – null, wenn alle versiegelt
## sind (siehe Kopf). Teilweise versiegelt: door_normal IST dann schon eine offene Tür (building_interiors._seal_doors).
func _entry_door(entry):
	if _hq_shut(entry):
		return null
	return _door_point(entry)


## Hat das Haus KEINE offene Straßentür (building_interiors.all_sealed)? Älterer Kern ohne die Abfrage: jede Tür gilt als offen.
func _hq_shut(entry) -> bool:
	return entry != null and _interiors != null and _interiors.has_method("all_sealed") and bool(_interiors.all_sealed(entry))


## Wegpunkte im Innenraum: hinter der Tür, die beiden hinteren Ecken, die Mitte (nur erreichbare).
func _room_points(entry) -> Array:
	var n: Vector3 = entry.door_normal
	var tangent := n.cross(Vector3.UP)
	var center: Vector3 = entry.body.global_position
	var a: float = MeshFactory.side_half_length(entry.size, n) - Config.WALL_THICKNESS - 1.0
	var b: float = MeshFactory.facade_half_extent(entry.size, n) - Config.WALL_THICKNESS - 1.0
	if a <= 0.3 or b <= 0.3:
		return []
	var wanted := [
		center + tangent * clampf(entry.door_offset, -a, a) + n * b * 0.7,
		center + tangent * (-a * 0.75) - n * b * 0.7,
		center + tangent * (a * 0.75) - n * b * 0.7,
		center,
	]
	var result: Array = []
	# Erdgeschoss: knapp über der Unterkante des Hauses (mit Gelände steht es auf seiner eigenen ebenen Fläche)
	var floor_y: float = 0.3 if not Terrain.active else center.y - entry.size.y / 2.0 + 0.2
	for w: Vector3 in wanted:
		w.y = floor_y
		var p: Vector3 = _navigation.closest_point(w)
		if _flat(p, w) < 1.2:
			result.append(p)
	return result


func _add_flashlight(member) -> void:
	var light := SpotLight3D.new()
	light.name = "Flashlight"
	light.light_color = FLASHLIGHT_COLOR
	light.light_energy = 7.0
	light.spot_range = 14.0
	light.spot_angle = 24.0
	light.shadow_enabled = false
	light.light_volumetric_fog_energy = 2.0
	light.position = Vector3(0.2, member.body_height * 0.72, -0.35)
	light.rotation.x = -0.38  # leicht nach unten
	member.add_child(light)


func _show_label(squad: Squad) -> void:
	_clear_label(squad, false)
	var label := Label3D.new()
	label.text = "%s SEARCHING" % ("POLICE" if squad.hq.key == "police" else squad.hq.info["name"])
	label.font_size = 28
	label.pixel_size = 0.0006
	label.fixed_size = true
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.modulate = LABEL_COLOR if squad.hq.key == "police" else squad.hq.info["color"]
	label.outline_size = 8
	label.outline_modulate = Color.BLACK
	add_child(label)
	label.global_position = squad.door + Vector3.UP * 3.4
	squad.label = label


## done = true: Gebäude ist durchsucht – kurz „DURCHSUCHT“ zeigen, dann ausblenden.
func _clear_label(squad: Squad, done: bool) -> void:
	var label := squad.label
	squad.label = null
	if label == null or not is_instance_valid(label):
		return
	if not done:
		label.queue_free()
		return
	label.visible = true
	label.text = "SEARCHED"
	var tween := label.create_tween()
	tween.tween_interval(1.5)
	tween.tween_property(label, "modulate:a", 0.0, 0.8)
	tween.tween_callback(label.queue_free)


func _set_status(squad: Squad, text: String) -> void:
	for member in squad.members:
		if is_instance_valid(member):
			member.set_meta("squad_status", "%s: %s" % [squad.hq.info["name"].capitalize().replace(" Hq", " HQ").replace(" Of The ", " of the "), text])


static func _nearest(agents: Array, pos: Vector3):
	var best = agents[0]
	for agent in agents:
		if _flat(agent.global_position, pos) < _flat(best.global_position, pos):
			best = agent
	return best


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
