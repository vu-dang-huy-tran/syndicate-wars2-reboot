extends Node
## mission_runner.gd – SPIELT EINE MISSION. Liest die Datei aus mission_data.gd und setzt sie in die fertige Stadt:
## Trupp auf seine Startplätze mit seiner Ausrüstung, gesetzte Figuren (Wachen, Streifen, Schlenderer, Posten auf
## Dächern und in Etagen), Waffen am Boden, Zonen – und dann die kleine Regelsprache: Ziele der Reihe nach,
## Niederlage-Bedingungen, WENN-DANN-Regeln mit Meldungen, Zwischensequenzen, Alarm, Verstärkung, Sieg.
##
## ABLAUF:
##   setup()   entsteht am Ende von main._build_world, noch hinter dem Verbindungsschirm. Startet _prepare() als
##             Koroutine: warten, bis die Stadt-Navigation steht (closest_point liefert vorher den Nullpunkt), die
##             gesetzten Objekte erfassen und die mit spawn "script" verstecken (MissionObjects – VOR den Figuren:
##             ein verstecktes Tor gibt seinen Durchgang frei, bevor jemand losläuft), die nötigen Etagen und Dächer
##             bauen, ein Physikbild warten (Etagenkarte und Kollision kommen erst dann an, siehe floor_life.gd),
##             dann Trupp, Figuren und Waffen setzen, zuletzt die Töne der Mission vorladen. Alles noch unsichtbar
##             hinter dem Schirm – der Spieler sieht die Welt erst fertig.
##   begin()   ruft main.gd, wenn der Schirm weg ist. Ab hier läuft die Missionsuhr, und die Regeln werden alle
##             TICK Sekunden geprüft. "mission starts" ist genau in der ersten Prüfung wahr – eine Eröffnungssequenz
##             läuft so erst, wenn man sie auch sieht. Vorher fragt main opening_cutscene() (Aufdecken direkt in den
##             Letterbox statt ins HUD).
##   FEUERPAUSE bis begin() (Fensterlauf 2026-10-05: ein feindlicher Agent 8 m neben dem Start schoss schon hinter dem
##             Ladeschirm): Kampf und Fahndung der Stadt hält main an (main.HOLD_FIRE_SYSTEMS – darunter npc_combat, das
##             auch die Feinde dieser Mission führt), die Alarmweite feindlicher SPINNEN hält der Runner selbst auf 0
##             (_spawn_spider). begin() gibt beides frei (_release_hold_fire).
##
## ENTSCHEIDUNGEN DER REGELSPRACHE (der Editor zeigt nur die Wörter, die Bedeutung steht hier):
##   - ZIELE der Reihe nach: Ziel 2 wird erst geprüft, wenn Ziel 1 erfüllt ist. Sind alle erfüllt, ist die Mission
##     gewonnen – aber erst, wenn die Regeln durch sind, die GENAU DIESER Abschluss ausgelöst hat (eine Regel "Ziel 2
##     erfüllt -> Zwischensequenz" soll ihre Abschlusssequenz noch zeigen dürfen), und keine Sequenz mehr läuft.
##     Eine Regel, die schon vorher lief (ein Hinterhalt mit WAIT), hält den Sieg nicht auf. Eine Mission ohne Ziele
##     gewinnt nur über die Aktion WIN.
##   - REGELN feuern an der FLANKE: wenn ihre Bedingungen von falsch auf wahr wechseln. "once" heißt: nie wieder.
##     Ohne "once" feuert sie beim nächsten Wechsel erneut – nicht alle 0,2 s, solange etwas wahr bleibt (sonst
##     wiederholte "WENN Agent in Zone DANN Meldung" die Meldung im Takt). Eine laufende Regel (wartet gerade,
##     zeigt eine Zwischensequenz) wird nicht noch einmal gestartet.
##   - WAIT hält nur die folgenden Aktionen DIESER Regel auf; CUTSCENE ebenso, bis die Sequenz vorbei ist.
##   - ALL_DEAD: Alle feindlichen Figuren, die gerade in der Welt sind, sind tot (oder bekehrt) – und mindestens
##     eine war da. Noch nicht erschienene Verstärkung (spawn = "script") zählt NICHT mit: Eine Regel, deren
##     Hinterhalt nie ausgelöst wird, soll die Mission nicht unlösbar machen. Solange eine Verstärkung gerade
##     ERSCHEINT (Etage wird gebaut), ist "alle tot" nicht wahr.
##   - DEAD: Die Figur ist tot oder aus der Welt (zu Staub zerfallen, von der Müllabfuhr geholt). Noch nicht
##     erschienen heißt NICHT tot.
##   - ALARM: gilt, sobald eine feindliche Figur den Trupp (oder sein Gefolge) angreift oder die Aktion ALARM
##     lief – und bleibt dann gesetzt. Ein Alarm lässt sich nicht zurücknehmen.
##   - IN_ZONE: waagerecht im Kreis, in der Höhe ZONE_HEIGHT um die Höhe der Zone (eine Zone auf dem Dach meint
##     nicht die Straße darunter). "all_agents" meint alle LEBENDEN Agenten.
##   - PERSUADED bleibt wahr, auch wenn der Bekehrte später fällt.
##   - TAKEN: ein Agent hat die Waffe bzw. den Missionsgegenstand aufgehoben – bleibt wahr, auch wenn er ihn wieder ablegt.
##   - DELIVERED (Nutzer 2026-10-12: Koffer aus einer Zentrale stehlen und zu einem Punkt bringen): Der Gegenstand ist in
##     der Zone – in der Hand eines LEBENDEN Agenten, der in ihr steht, oder dort am Boden (abgelegt, mit dem Träger
##     gefallen). Ein ZUSTAND wie IN_ZONE (dieselbe Zonenprüfung _in_zone, derselbe Regeltakt – wer hineinläuft, löst es
##     im nächsten Takt aus). Wo der Gegenstand gerade ist, sagt item_position: Er trägt seine items[]-Kennung als
##     Etikett durch Aufheben, Ablegen und Fallenlassen – am Boden weapon_drops.Drop.tag, in der Hand agent.cargo
##     (Koffer, cargo.gd) bzw. das Etikett am Träger (Waffe, weapon_drops.carrier_of). Ein toter Träger zählt nicht: Bis
##     sein Inventar herausfällt (spill), ist der Gegenstand "nirgends", danach liegt er.
##   - MOVE: Figuren, die im selben Bild in dieselbe Zone geschickt werden (die MOVE-Aktionen EINER Regel), laufen als
##     Gruppe – eine Marschkolonne wie der Trupp des Spielers – und stellen sich dort um die Mitte auf (siehe _move).
##   - COVER BLOWN (mission_cover.gd, nur gebaut, wenn die Mission die Bedingung benutzt): Ein UNGETARNTER Agent wird von
##     einer anderen Seite gejagt (Ziel/Groll von Fußkämpfern und Streifenwagen, Drohne, Spinne, Jagdtrupp einer
##     Zentrale, GESUCHT = Polizei). Mit Clone Shield fliegt niemand auf – die Tarnung fällt erst mit einem feindlichen
##     Treffer, danach zählt die Jagd. Ein ZUSTAND wie IN_ZONE, der aber gesetzt bleibt, bis sich der Agent NEU tarnt:
##     ONLY ONCE feuert beim ersten Auffliegen, EVERY TIME nach einer neuen Tarnung und erneutem Auffliegen wieder. who:
##     any_agent zählt auch einen toten Agenten (der tödliche Treffer eines Jägers fliegt mit auf), all_agents meint alle
##     lebenden, agent_N den Platz N. by: "any" oder die Seite, die ihn gejagt hat (gesammelt seit dem Auffliegen).
##     NOT = "unentdeckt bleiben" (Ziel: STAY UNDETECTED). In der Niederlage-Liste endet die Mission mit "COVER BLOWN".
##   - START ALS KLON (squad[i].disguise): siehe _apply_start_disguises – gilt wie ein Clone Shield, ohne Ladung.
##   - AUFTRÄGE (units[].orders, Nutzer 2026-10-13: „eine Figur per Zeit-Trigger irgendwo hingeht, dort eine Bombe ablegt und einen
##     Koffer mitnimmt und woanders hingeht“): unit_orders.gd, nur gebaut, wenn eine Figur einen Auftrag hat. Aktionen ORDERS /
##     ORDERS STOP, Bedingungen ORDERS DONE / ORDERS STEP. Der Auftrag führt die Figur nur, wenn nichts anderes sie führt
##     (_drive_units: Gefecht, Panik, Alarm, Absuchen, Marsch gehen vor). Wer per LEAVE die Karte verlässt, ist "weg", nicht DEAD.
##     Einen Koffer in Figurenhand kennt item_position (Raute über dem Träger); ABGELIEFERT folgt dem Träger wie bei Agenten.
##   - REMOTE EXPLOSIVE DER FIGUREN (Nutzer 2026-10-19: „Ja, bau die Remote Explosive als NPC-Befehl PLACE BOMB ein, mit einer
##     Regel-Aktion zum Zünden.“): Der Schritt PLACE BOMB · REMOTE EXPLOSIVE heftet sie an (unit_orders.gd), die Aktion DETONATE
##     BOMB {unit} zündet jede Bombe dieser Figur – auch wenn sie tot ist –, unit "" jede einer Missionsfigur (remote_bombs
##     .detonate_mission; Schuld die Figur, nie der Trupp). Keine mehr da (eingesammelt, abgeschossen): nichts. Die Bedingung BOMB
##     IS ARMED {unit} ist ein ZUSTAND wie IN_ZONE: wahr, solange eine davon scharf haftet (mission_armed) – mit NOT und ORDER STEP
##     DONE des Bombenschritts heißt es „entschärft oder hochgegangen“.
##   - FACTION HQ DOWN (hq_down {faction, what}): liest faction_squads.hq_state. Die Zustände laufen dort nur vorwärts
##     (Radar gehackt/zerstört, Zentrale zerstört), ein Einrasten braucht es nicht. "any" = irgendeine Zentrale, "all" =
##     jede, die es gibt (keine = falsch). Gibt es die Zentrale (noch) nicht, ist die Bedingung falsch. Zielmarke: eine
##     Raute über dem Radar (radar_point).
##   - Unbekannte Bedingungen (eine Datei aus einer neueren Fassung) sind immer FALSCH, auch mit NOT – sonst wäre
##     "NOT <unbekannt>" immer wahr, und ein Ziel wäre sofort erfüllt.
##
## EREIGNISSE (Objekte, Zähler, Countdowns, Ton – eine Regel ist das Ereignis, ihre Bedingung der Auslöser):
##   - TOUCHED ist ein ZUSTAND wie IN_ZONE: wahr, solange who bis reach Meter am Quader des Objekts steht (Agent im
##     Wagen: am Wagen, Spinne: am Bauch – presence_point). DESTROYED und DAMAGED RASTEN EIN (_latch): Ein Trümmerhaufen
##     wird nicht wieder heil, und ein Treffer bleibt ein Treffer, auch wenn das Objekt danach verschwindet.
##   - ZÄHLER (COUNTER): nie gesetzt = 0. COUNTDOWNS (TIMER) laufen mit der Missionsuhr (stehen in der Pause, laufen in
##     Zwischensequenzen weiter) und bleiben nach dem Ablaufen "abgelaufen", bis eine TIMER-Aktion sie neu startet. STOP
##     nimmt den Countdown weg, ohne dass er abläuft (entschärft).
##   - REGEL AUS/AN (RULE): Eine ausgeschaltete Regel wird nicht geprüft. Einschalten setzt sie zurück (ONLY ONCE darf wieder
##     feuern, die Flanke beginnt neu – ist die Bedingung schon wahr, feuert sie im nächsten Takt). Ausschalten bricht auch
##     ihre noch ausstehenden Aktionen ab: "WAIT 10 -> EXPLOSION" ist entschärft, wenn eine andere Regel sie vorher
##     ausschaltet. Schaltet eine Regel SICH SELBST aus, laufen ihre restlichen Aktionen noch zu Ende.
##   - SPAWN/REMOVE gelten für Figuren, Objekte/Props und Waffen am Boden. Entfernt wird nur, was gerade da ist: Eine
##     Leiche bleibt liegen, das Gefolge des Spielers gehört ihm. Eine entfernte Figur gilt als DEAD ("aus der Welt").
##     Versteckte Objekte erscheinen per SPAWN wieder; Waffen ebenso, solange sie niemand aufgehoben hat.
##     MISSIONSGEGENSTÄNDE: REMOVE nimmt ihn, wo er gerade ist – auch aus der Hand eines Agenten (die Übergabe am Ziel);
##     SPAWN legt ihn an seinen gesetzten Platz, aber nur, solange er nirgends ist (nie ein zweiter Koffer).
##
## FIGUREN (crowd.spawn_unit: gesteuert, werden nie ersetzt, schlafen nie):
##   hostile   Merkmal "mission_hostile" = Alarmradius: npc_combat greift den Trupp in diesem Umkreis auf Sicht an,
##             gleich wie auffällig er ist; das Gefolge hält sie für Gegner. TÄUSCHUNG: Einen Agenten im Klonkörper
##             IHRER Fraktion (oder Rolle) hält sie für einen der Ihren – npc_combat im Alarmradius, der Runner bei ALARM
##             (_hunt/_fooled). Wer ihn schon im Visier oder Groll hat (beschossen), sieht durch.
##   neutral   verhält sich wie seine Rolle in der Stadt (Polizei kontrolliert, Punks pöbeln).
##   civilian  unbewaffnet, flieht wie jeder Passant.
##   Alle tragen "mission_unit" (building_interiors: schneidet kein Haus auf), "mission_team" (npc_combat: dieselbe
##   Seite bekriegt sich nicht, auch aus verfeindeten Fraktionen) und "faction_hq" (Straßenkriminalität und
##   Polizeieinsatz lassen sie in Ruhe). Polizisten bekommen "garrison" (kein Einsatzbefehl der Stadt).
##   guard    steht auf seinem Platz und schaut in yaw-Richtung; nach einem Gefecht geht er dorthin zurück.
##   patrol   läuft seine Wegpunkte ab (loop/pingpong/once, Wartezeit je Punkt, run = schneller). Die Wegpunkte
##            gelten auf der Ebene, auf der die Figur steht – mit dem Aufzug fährt eine Streife nicht.
##   wander   schlendert in WANDER_RADIUS um ihren Platz, bleibt dabei stehen und schaut sich um. Eigener Takt
##            statt des Stammplatzes aus pedestrian.gd (home/home_radius): Der rastet jedes neue Ziel auf der
##            STADT-Karte ein – in einer Etage läge es dann auf dem Gehweg unter dem Haus, und die Figur liefe gegen
##            die Fensterfront. So bleibt sie gesteuert (controlled), und die Polizeikontrolle nimmt sie nicht mit.
##   Auf einem Dach ohne begehbaren Zugang oder einem Sims (kein Stockwerk des Hauses an dieser Stelle) wird die
##   Figur ein POSTEN wie in lookouts.gd: hold_still, Merkmal "lookout", eine Trittfläche auf LAYER_RAILING unter
##   den Füßen – npc_combat lässt sie dort stehen und schießen. In einer Etage oder auf einem begehbaren Dach wird
##   die Etage vorher gebaut und die Figur dort als Bewohner angemeldet (watch_resident): Etagenkarte, Sicht,
##   Verstecken auf nicht gezeigten Etagen.
##
## SPINNE (kind "spider", MILITIA SPIDER – scripts/characters/spiders.gd, main.spiders):
##   Keine Figur der Stadt: main.spiders.spawn() setzt sie, ihr Verhalten (Streife über die Dächer, Wände hinauf,
##   Gefecht mit vier Pulslasern) gehört ganz dem Spinnen-Manager. Der Runner reicht nur Kennung, Team, Alarmweite,
##   Lebensfaktor und die Route weiter – die Streifenpunkte UNEINGERASTET (Dachpunkte; closest_point zöge sie auf den
##   Gehweg darunter). Keine Etage wird für sie gebaut, sie läuft nie über _drive_units (_busy & Co. lesen Felder, die nur
##   ein Fußgänger hat) und MOVE erreicht sie nicht (u.stationary). Ihr Griff u.person ist der Wurzelknoten
##   (spider_body.gd) mit genau der Oberfläche, die der Runner liest: is_dead, persuaded_by (immer null), body_height,
##   visible, global_position, alarmed (sie hat das Feuer auf den Trupp eröffnet -> ALARM), wake(), raise_alarm().
##   Ohne Spinnen-Manager (main.spiders null) erscheint sie nicht – mit Warnung in der Konsole.
##
## POLIZEIFAHRZEUG (kind "police_vehicle", Nutzer 2026-10-21 – Streifenwagen, Bulli, Flugstreife MIT Besatzung):
##   Keine Figur: Der Wagen gehört dem Verkehr (traffic.spawn_type_at, "police" | "van") bzw. der Flugstreife
##   (police_drones.spawn_at), die Besatzung der PoliceCrews (police_crews.gd, Knoten „PoliceCrews“ unter main; register mit
##   der Zahl aus dem Editor). Ob sie drinbleiben und aus dem Fenster schießen oder aussteigen, entscheiden sie SELBST
##   (police_crews.decide, gefragt von npc_combat bzw. police_drones) – der Runner bestellt nur. Fehlt PoliceCrews (main.gd
##   legt es nach der Integration an), legt der Runner es selbst an, sobald die Mission ein Fahrzeug hat und Polizei an ist
##   (_police_crews; create gibt einen bestehenden Knoten zurück – nie zwei).
##   Griff u.person ist ein VehicleBody (Node3D unter dem Runner, folgt dem Wagen jedes Bild) mit der Oberfläche, die der
##   Runner liest: is_dead (zerstört ODER ganze Besatzung tot – rastet ein), persuaded_by null, health/max_health (Wagen),
##   body_height, presence_point(), alarmed (hat den Trupp angegriffen -> ALARM). u.stationary: MOVE der Figuren, Marsch,
##   Absuchen, Pausen und Befehle lassen ihn in Ruhe; _drive_vehicles (VEHICLE_TICK) führt ihn.
##   behavior parked  steht abgestellt am Platz (car.crew_stop = true: der Polizeieinsatz der Stadt nimmt ihn nicht mit).
##            patrol  fährt mit dem Verkehr bzw. fliegt Streife – ein Streifenwagen wie jeder andere (der Einsatz darf ihn rufen).
##            respond wartet (abgestellt bzw. auf Streife) und kommt beim ALARM der Mission – oder, feindlich, sobald er den
##                    Trupp sieht – zum nächsten Agenten: Bodenwagen fahren hin (crew_stop + drive_to) und bestellen die
##                    Besatzung (crews.dispatch "fight" feindlich, sonst "scene" = nachsehen); die Flugstreife wird umgelenkt
##                    (divert_to), neutral landet eine Streife dort (request_landing).
##   team hostile     greift den Trupp ab der Alarmweite an, OHNE Fahndung: Reizung wie nach einem Treffer (Groll – npc_combat
##                    bzw. police_drones.provoked, VEHICLE_PROVOKE, im Takt erneuert). Ab da gilt der Weg der Polizei: Fenster
##                    oder aussteigen entscheidet die Besatzung. Ausgestiegene tragen mission_team/mission_hostile (jagen den
##                    Trupp wie Feinde der Mission). Ein Klon in Polizeiuniform täuscht sie wie jede Polizeiwache (_fooled).
##        neutral     Stadtpolizei: GESUCHTE Agenten und NPC-Schützen (police-militia-bloc), sonst nichts.
##   KILL = zerstören (Explosion, Besatzung an Bord stirbt – ohne Täter), REMOVE = Wagen weg ohne Tote (Besatzung vergessen,
##   wer draußen ist, wird Waise), MOVE = Bodenwagen fährt zur Zone und hält am Bordstein (Flugstreife: nichts).
##
## KOSTEN: Zwei Takte (Regeln 0,2 s, Figuren 0,25 s), beide nur über die Figuren und Zonen der Mission. Keine
## Schleife über die Stadt. Fahrzeuge: je VEHICLE_TICK ein Sichtstrahl je feindlichem Fahrzeug mit Agent in Alarmweite.

signal prepared_done
signal objectives_changed
signal message_posted(text: String)
## Nur die Durchsage unten im Bild, ohne Eintrag im Protokoll (das neue Ziel steht ohnehin in der Zieltafel)
signal banner_posted(text: String)
signal mission_ended(won: bool, text: String)

const Config = preload("res://scripts/config.gd")
const MissionData = preload("res://scripts/mission/mission_data.gd")
const CutscenePlayer = preload("res://scripts/mission/cutscene_player.gd")
## Töne, Musik und Sprachzeilen der Mission (auch die Zwischensequenz spielt darüber) – nur im Spiel, nie im Editor
const MissionAudio = preload("res://scripts/mission/mission_audio.gd")
## Die gesetzten Objekte und Props der Stadt als Dinge der Regeln: zeigen, verstecken, bewegen, zerstören, berühren
const MissionObjects = preload("res://scripts/mission/mission_objects.gd")
const Weapons = preload("res://scripts/data/weapons.gd")
const WeaponStats = preload("res://scripts/combat/weapon_stats.gd")
const Fx = preload("res://scripts/combat/fx.gd")
const Terrain = preload("res://scripts/world/terrain.gd")
## PAUSEN (Nutzer 2026-10-13: „Jeder macht mal zyklisch 'ne Pause. Außer meine Agents.“): Figuren mit Posten oder Runde melden
## sich bei breaks.gd an (_register_break), außer der Autor schaltet es im Editor ab (TAKES BREAKS, JSON "breaks": false – alte
## Missionen ohne das Feld: an). Gruppe je BREAK_CELL-Zelle um den Platz, höchstens BREAK_SHARE davon zugleich weg. In der Pause
## ist die Figur _busy: Das Verhalten ruht (Wegpunkt und Wartezeit bleiben stehen) und setzt danach dort fort (interrupted).
const BreakRoles = preload("res://scripts/characters/break_roles.gd")
const BREAK_CELL := 24.0
const BREAK_SHARE := 1.0 / 3.0
## Freie Karte (city.base = "freeform"): Zutritt je Haus-ID statt je Punkt (_access_house)
const FreeformRuntime = preload("res://scripts/world/freeform/freeform_runtime.gd")
## Marschkolonne für Gruppen, die gemeinsam in eine Zone laufen (_move) – dieselbe Logik wie beim Trupp des Spielers
const MarchColumn = preload("res://scripts/characters/march_column.gd")
## SPIELERPROFIL (Lohn, Strafgeld, Fortschritt): nur wenn eins wirkt (_profile_on) – sonst läuft alles wie bisher
const Profiles = preload("res://scripts/mission/profiles.gd")
## CYBER LABS: Kassenbuch der vorläufigen Mod-Käufe dieser Mission (open_mission in setup, eingelöst bzw. verworfen in
## _record_result, freigegeben in _exit_tree – Nutzer 2026-10-12, siehe Kopf von cyber_labs.gd)
const CyberLabs = preload("res://scripts/world/cyber_labs.gd")
const PlayerFaction = preload("res://scripts/data/player_faction.gd")
const BriefingData = preload("res://scripts/mission/briefing_data.gd")
const MissionPenalties = preload("res://scripts/mission/mission_penalties.gd")
## COVER BLOWN: Deckung je Agent – nur gebaut, wenn die Mission die Bedingung benutzt
const MissionCover = preload("res://scripts/mission/mission_cover.gd")
## AUFTRÄGE der Figuren (Kopf) – nur gebaut, wenn eine Figur einen hat
const UnitOrders = preload("res://scripts/mission/unit_orders.gd")
## START ALS KLON: Vorlage-Figur außerhalb des Baums (_apply_start_disguises) und Agent.DISGUISE_UNTIL_HIT
const PedestrianScript = preload("res://scripts/characters/pedestrian.gd")
const AgentScript = preload("res://scripts/characters/agent.gd")
## POLIZEIFAHRZEUGE: Maße nur aus vehicle_builder.TYPES (skaliert je Modell, scale_plan) – vehicle_height()
const VehicleBuilder = preload("res://scripts/vehicles/vehicle_builder.gd")
## MULTIPLAYER STUFE 4 (2026-11-18): Trupp-Register und Netz-IDs (seit Stufe 0 von main.gd/squad.gd geladen – im Einzelspieler
## lädt hier nichts Neues). Koop zählt alle Koop-Trupps (_team_agents), der Puppen-Runner des Mitspielers bindet Figuren per ID.
const Squads = preload("res://scripts/net/squads.gd")
const NetIds = preload("res://scripts/net/net_ids.gd")
## EIN REGELWERK (E-R) (2026-11-23): Zugang und Ablauf je Modus (Strafgeld, Niederlage/Ziele, Missionsende, Kartenregeln) – modes.gd, game_mode
const Modes = preload("res://scripts/data/modes.gd")

const TICK := 0.2                 # Takt der Regeln
const BEHAVIOR_TICK := 0.25       # Takt der Figuren (Wache, Streife, Jagd)
const ZONE_HEIGHT := 2.5          # Höhenband einer Zone (eine Etage ist 3 m)
const WANDER_RADIUS := 8.0
const GUARD_SLACK := 0.8          # so weit darf eine Wache von ihrem Platz abweichen (wie faction_squads)
const WAYPOINT_REACH := 1.0       # ab hier gilt ein Wegpunkt als erreicht
const REPATH := 2.0               # so oft wird ein Laufbefehl erneuert (geht verloren, wenn etwas anderes führt)
const RUN_FACTOR := 1.5           # "run": so viel schneller als Schritttempo
const DEFAULT_ALERT := 22.0
const ALARM_HUNT_TIME := 60.0     # so lange jagt eine alarmierte Figur den Trupp
## ABSUCHEN NACH EINEM LEICHENFUND (body_found, _sweep): Finder und Feindliche in der Nähe gehen Punkte um den Fundort ab
const SWEEP_TIME := 45.0          # so lange suchen sie, dann zurück zu ihrem Verhalten (Posten, Streife)
const SWEEP_CALL := 30.0          # so weit ruft der Finder Kameraden dazu
const SWEEP_HELPERS := 3          # höchstens so viele kommen dazu
const SWEEP_RADIUS := 12.0        # Suchpunkte bis so weit um den Fundort
const SWEEP_LOOK := 2.5           # so lange bleibt einer an einem Suchpunkt stehen und schaut
const SWEEP_REPATH := 10.0        # nach so vielen Sekunden ohne Ankunft (versperrt) der nächste Punkt
const SWEEP_SCAN_TICK := 0.5      # so oft schaut eine absuchende Wache, wen sie scannen sollte (sweep_scans)
const ALARM_REPROVOKE := 8.0      # so oft wird der Angriffsbefehl erneuert (npc_combat.PROVOKE_TIME ist 45 s)
const ALARM_SIGHT := 60.0         # Alarmierte sehen weiter (ihr Alarmradius wird mindestens so groß)
const SNAP_REACH := 3.0           # weicht der eingerastete Punkt weiter ab, bleibt die Figur, wo sie gesetzt wurde
const SPIDER_WANDER_RADIUS := 70.0  # Spinne mit WANDER: so weit streift sie um ihren Platz (spiders.spawn home_radius)
## Plätze einer Marschgruppe in der Zone (_march_slot): Nachbarn gut 1,9 m auseinander (Ausweichradius 0,45 je Figur,
## Mitten nie unter 0,9 m) – dicht genug, dass es wie EINE Gruppe aussieht, weit genug, dass niemand schiebt.
const MARCH_SPACING := 1.25
const MARCH_SNAP := 1.0           # weicht ein eingerasteter Platz weiter ab (Hauswand, Bordstein), gilt die Zonenmitte
const GOLDEN_ANGLE := 2.399963    # ~137,5°: die Plätze verteilen sich damit von selbst rundherum
const PREPARE_TIMEOUT := 1800     # Physikbilder (30 s), dann wird ohne fertige Navigation gesetzt
const FOOTING := Vector3(1.4, 0.3, 1.4)
const MARKER_LIFT := 0.9          # Zielmarke so hoch über dem Kopf
const COL_MESSAGE := Color(0.25, 0.88, 1.0)
const COL_OBJECTIVE := Color(0.35, 1.0, 0.5)
const COL_TARGET := Color(1.0, 0.35, 0.22)
const COL_ZONE := Color(0.3, 0.9, 1.0)
const COL_ITEM := Color(1.0, 0.65, 0.2)
const COL_FLASH := Color(0.55, 0.85, 1.0)   # SPAWN/REMOVE mit effect "flash": Funken und Lichtblitz (kühl, "Teleport")
const COL_HEAL := Color(0.3, 1.0, 0.5)      # HEAL: dieselbe Farbe wie das Medikit (weapon_stats.gd)
## GIVE ohne Platz im Inventar: derselbe Orangeton wie „NO ROOM IN INVENTORY“ beim Aufheben (weapon_drops.gd)
const COL_NO_ROOM := Color(1.0, 0.6, 0.15)
## KILL: Stärke des Treffers, den set_last_hit meldet – unter Config.DISMEMBER_DAMAGE (50): Die Figur fällt um (Ragdoll),
## statt zu zerreißen. Die Aktion ist ein Tod aus der Regie (Gift, Scharfschütze, Herzschlag), keine Explosion.
const KILL_STRENGTH := 40.0
const MIN_BLAST_RADIUS := 0.5     # EXPLODE: combat._blast teilt durch den Radius
## Lebenspunkte je Rolle (Faktor "health" der Mission darauf) – dieselben wie bei den Zentralen (faction_squads).
const ROLE_HEALTH := {
	Config.ROLE_POLICE: 70.0, Config.ROLE_PUNK: 50.0, Config.ROLE_SOLDIER: 80.0, Config.ROLE_ZEALOT: 55.0,
	Config.ROLE_PRIEST: 55.0, Config.ROLE_RIVAL_AGENT: 100.0, Config.ROLE_AGENT: 100.0,
}
const ROLES := [Config.ROLE_AGENT, Config.ROLE_CIVILIAN, Config.ROLE_DOCTOR, Config.ROLE_PUNK, Config.ROLE_POLICE,
	Config.ROLE_SOLDIER, Config.ROLE_ZEALOT, Config.ROLE_PRIEST, Config.ROLE_RIVAL_AGENT, Config.ROLE_HOSTESS]
## POLIZEIFAHRZEUGE (Kopf). PoliceCrews nur über Pfad und Knotennamen (Paket P1 – kein preload fremder neuer Dateien).
const CREWS_PATH := "res://scripts/characters/police_crews.gd"
const CREWS_NODE := "PoliceCrews"
const VEHICLE_TICK := 0.5          # Takt der Fahrzeuge: Alarmweite, Anfahrt, Zustand
const VEHICLE_PROVOKE := 6.0       # Reizung gegen einen Agenten (npc_combat/police_drones zählen sie herunter, der Takt erneuert)
const VEHICLE_REDRIVE := 10.0      # RESPOND: so oft wird das Ziel nachgeführt, solange noch niemand ausgestiegen ist ...
const VEHICLE_REDRIVE_MOVE := 20.0 # ... und nur, wenn der Agent so weit weitergezogen ist
const VEHICLE_FLY_REACH := 20.0    # Flugstreife: Umlenk-/Landereichweite über ihren Abstand hinaus
## SICHT AUS DEM WAGEN (Nutzer 21.10.: „sichtkegel aus dem auto pro insasse der am fenster sitzt“): Die Strahlen der
## Alarmweite beginnen an den KÖPFEN der Insassen am Fenster (CarOccupants.window_viewers – Bulli nur die zwei vorn; nur über
## Pfad und Methodenliste, die Datei baut ein anderes Paket). Ohne Rigs oder ohne Kopf am Fenster: ein Auge in Kopfhöhe aus
## dem Bauplan – dieser Anteil der Karosseriehöhe über der Unterkante (skaliert: Streife 1,18 m -> 0,80 m, Bulli 2,57 m ->
## 1,75 m, d. h. Sitz + 0,75 m Kopf). Früher fest 1,0 m über dem Ursprung (beim Bulli unter den Scheiben, bei der
## Flugstreife über dem Dach).
const VEHICLE_EYE_SHARE := 0.68
const OCCUPANTS_PATH := "res://scripts/vehicles/car_occupants.gd"
## Bauplan je Fahrzeugart in vehicle_builder.TYPES (Flugstreife = Streifenwagen, police_drones.CAR_TYPE); die Höhe daraus
## setzt Marke über dem Dach und Mitte des Griffs (vehicle_height – keine festen Zahlen, der Wagen ist skaliert)
const VEHICLE_TYPE := {"car": "police", "van": "van", "flyer": "police"}
const VEHICLE_FULL_HEALTH := 120.0 # = traffic.CAR_HEALTH (nicht vorgeladen)
const DRONE_FULL_HEALTH := 100.0   # Rückfall, falls police_drones nichts sagt (Config.POLICE_DRONE_HEALTH)
const DRONE_CRASH_STATE := 3       # police_drones.State.CRASH (0–3 unverändert, Vertrag)
## Multiplayer Stufe 4 (2026-11-18): Host prüft so oft, ob sich die Träger der Missionsgegenstände geändert haben (obj.carriers);
## der Mitspieler sucht so oft nach Figuren, deren SPAWN noch fehlte (units)
const NET_CARRIER_CHECK := 1.0
const NET_BIND_TICK := 0.5
const NET_SQUAD_LOST_TEXT := "SQUAD LOST – YOUR PARTNER FIGHTS ON"
const NET_SQUAD_LOST_COLOR := Color(1.0, 0.45, 0.25)


## Eine gesetzte Figur der Mission und ihr Verhalten.
class Unit:
	var id := ""
	var kind := "person"         # MissionData.KIND_PERSON | KIND_SPIDER
	var def: Dictionary = {}
	var team := "hostile"
	var person = null            # Pedestrian – untypisiert, kann freigegeben sein; bei einer Spinne ihr Wurzelknoten
	var spawned := false
	var spawning := false
	var behavior := "guard"
	var post := Vector3.ZERO     # Platz einer Wache (Welt)
	var facing := Vector3.FORWARD  # Blickrichtung am Platz
	var points: Array[Vector3] = []
	var waits: Array[float] = []
	var mode := "loop"
	var index := 0
	var step := 1
	var wait_left := -1.0        # -1: unterwegs, sonst Restzeit am Wegpunkt
	var done := false            # Streife "once" am Ende angekommen
	var run := false
	var repath := 0.0
	var interrupted := false     # ein Gefecht, eine Flucht o. Ä. hat den Laufbefehl überschrieben
	var stationary := false      # Posten auf Dach/Sims (lookouts-Art): steht, läuft nie
	var indoors := false         # steht in einem Haus (Etage, Dach, Erdgeschoss) – läuft auf der Etagenkarte
	var persuaded := false
	var alarmed := 0.0           # > 0: jagt den Trupp (Aktion ALARM)
	var sweep_left := 0.0        # > 0: sucht die Gegend um sweep_at ab (Leichenfund, body_found)
	var sweep_at := Vector3.ZERO
	var sweep_goal := Vector3.ZERO
	var sweep_wait := 0.0
	var sweep_time := 0.0        # Sekunden auf dem Weg zum aktuellen Suchpunkt
	var sweep_n := 0             # wievielter Suchpunkt (0 = noch keiner)
	var scan_tick := 0.0         # bis zur nächsten Suche nach jemandem zum Scannen
	var reprovoke := 0.0
	## FEUERPAUSE (Kopf): Spinne, die vor begin() erschien – ihr Eintrag im Spinnen-Manager und die Alarmweite, die sie erst
	## mit begin() bekommt. null = nichts zurückgehalten.
	var held_spider = null
	var held_alert := 0.0
	## POLIZEIFAHRZEUG: der Wagen (traffic.Car bzw. police_drones.Drone – untypisiert), seine Art und der Stand der Anfahrt
	var vehicle = null
	var vehicle_kind := ""
	var responded := false       # RESPOND ist losgefahren (einmal je Alarm)
	var resp_goal := Vector3.INF # dorthin (Agent beim Losfahren, nachgeführt)
	var redrive := 0.0
	var drive_goal := Vector3.INF   # MOVE: Zielzone des Bodenwagens
	var land_asked := false      # RESPOND einer neutralen Flugstreife: Landung schon bestellt (nur einmal)


## Griff eines POLIZEIFAHRZEUGS für den Runner (siehe Kopf): dieselben Felder, die er an Figuren und Spinnen liest. Folgt
## dem Wagen jedes Bild (_follow_vehicles); kein Körper, keine Kollision.
class VehicleBody extends Node3D:
	var vehicle = null
	var kind := "car"
	var role := "police"         # _fooled: ein Klon in Polizeiuniform täuscht die Besatzung wie jede Polizeiwache
	var is_dead := false         # rastet ein (eine nachbesetzte Besatzung macht ein Ziel nicht wieder offen)
	var persuaded_by = null
	var body_height := 1.0
	var health := 1.0
	var max_health := 1.0
	var alarmed := false

	func presence_point() -> Vector3:
		return global_position + Vector3.UP * minf(body_height * 0.5, 1.2)

	func wake(_seconds: float) -> void:
		pass

	func raise_alarm() -> void:
		alarmed = true


var main                     # main.gd (untypisiert: kein zyklisches preload)
var data: Dictionary = {}
var path := ""
var from_editor := false
## FREIES SPIEL (MissionData.FREE_ROAM_PATH, Feld "free_roam"): kein Profil (kein Lohn, keine Strafen, kein Missionsstand), und
## mission_hud._retry startet ein neues freies Spiel derselben Fraktion statt die Datei als Mission.
var free_roam := false
var faction := ""           # Spielerfraktion dieser Runde (für RETRY im freien Spiel)
var prepared := false
var started := false
var ended := false
var won := false
var clock := 0.0             # Sekunden seit begin() (steht, solange das Spiel pausiert)
var alarm_raised := false
var flags := {}
var units := {}              # Kennung -> Unit
var items := {}              # Kennung -> {"def", "drop", "taken", "carrier"} (carrier: Agent, der die WAFFE aufhob)
var zones := {}              # Kennung -> Zonen-Dictionary aus der Datei
var goals: Array[Dictionary] = []   # [{"def", "done"}] in Reihenfolge
var current_goal := 0
var cutscenes: CutscenePlayer
var audio: MissionAudio             # Töne/Musik der Mission (cutscene_player spielt Szenenmusik und Sprachzeilen darüber)
var objects: MissionObjects         # gesetzte Objekte und Props (Kennung -> Knoten, zeigen/verstecken/bewegen/zerstören)
var counters := {}                  # Name -> float (ACT_COUNTER / COND_COUNTER; nie gesetzt = 0)
var _goal_progress := Vector2i.ZERO
var _guide_rules: Array = []    # Nur IDs, die Bedingungen liegen auch beim Mitspieler vor.
var timers := {}                    # Name -> {"left", "show", "text", "running", "expired"} (ACT_TIMER / COND_TIMER)

## [{"def", "fired", "running", "was", "enabled", "epoch"}] – epoch zählt hoch, wenn die Regel AUSGESCHALTET wird: Ein
## Lauf, der gerade wartet, sieht danach eine andere Zahl und bricht ab (siehe _run_rule, _switch_rule).
var _rules: Array[Dictionary] = []
var _found_bodies := {}             # LEICHE GEFUNDEN: Figuren-Kennung -> true (body_found, COND_BODY_FOUND)
var _latched := {}                  # eingerastete Objekt-Bedingungen (DESTROYED, DAMAGED): Schlüssel -> true
var _tick := 0.0
var _behavior_tick := 0.0
var _first_pass := false
var _win_pending := false
var _win_rules: Array[Dictionary] = []   # Regeln, die der letzte Zielabschluss ausgelöst hat (siehe Kopf)
var _markers: Array[Dictionary] = []   # [{"node", "unit", …}] – Zielmarken des aktuellen Ziels (item/deliver, object, hq)
var _markers_shown := true
var _marker_material: StandardMaterial3D
var _zone_material: StandardMaterial3D
var _item_material: StandardMaterial3D
var _reach_material: StandardMaterial3D
## Die Szene wird abgebaut (Neustart, Menü, Editor): Laufende Koroutinen (Aufbau, Regeln mit WAIT, Verstärkung) brechen
## nach ihrem nächsten await ab, statt auf einem Knoten ohne Baum weiterzumachen.
var _gone := false
## Marschgruppen (siehe _move): {"zone", "frame", "goal", "outdoors", "units": Array[Unit], "started", "column"}
var _marches: Array[Dictionary] = []
## STRAFGELD (mission_penalties.gd): zählt, was der Trupp Zivilisten antut – nur mit wirkendem Profil, sonst null
var penalties: MissionPenalties = null
## DECKUNG (mission_cover.gd): nur wenn eine Bedingung COVER BLOWN vorkommt, sonst null – keine Verbindung, kein Takt
var cover: MissionCover = null
## AUFTRÄGE (unit_orders.gd): nur wenn eine Figur der Mission "orders" hat, sonst null – kein Takt, keine Verbindung
var orders: UnitOrders = null
## START ALS KLON mit endlicher Dauer: [{"agent", "seconds"}] – begin() setzt die Zeit neu (combat zählt sie schon hinter
## dem Ladeschirm herunter). "Bis zum Treffer" steht hier nicht drin.
var _start_disguised: Array[Dictionary] = []
## ERGEBNIS fürs Profil, in _end genau einmal gesetzt und verbucht (Profiles.record_result); {} = keins (kein Profil,
## Editor-Testlauf). Felder des Vertrags: won, time, key, first_win, base, penalty, penalties, payout, kept,
## reward_weapons, mods_lost – dazu für den Endschirm: rates, replay_percent, credits (Guthaben danach), campaign,
## next_path, next_title, campaign_complete; seit 2026-10-12 (Sieg übernimmt Körper und Ausrüstung, _record_result):
## carry_kits (je Platz, für Profiles.record_result), carried [{slot, weapons, belt, from}], carry_lost [Plätze],
## implants_saved [{slot, part, level, cost}], implants_dropped [{slot, part, level, cost, why?}].
var result: Dictionary = {}
## Lohn der Mission (BriefingData.reward), beim Aufbau EINMAL bestimmt – derselbe Betrag, den das Briefing gezeigt hat
var _reward: Dictionary = {}
## POLIZEIFAHRZEUGE (Kopf): die erschienenen, ihr Takt und PoliceCrews (gefunden oder selbst angelegt; null = ohne Besatzung)
var _vehicles: Array[Unit] = []
var _vehicle_tick := 0.0
var _crews = null
var _crews_made := false
var _sight := PhysicsRayQueryParameters3D.new()
## Köpfe am Fenster (_window_viewers): CarOccupants einmal gesucht, die Liste einmal je Bild geholt
var _occupants: Script = null
var _occupants_checked := false
var _viewers: Array = []
var _viewers_frame := -1
## MULTIPLAYER STUFE 4 (2026-11-18), VERTRAG mp4 3.3/3.4: net_mode "" = Einzelspieler (dann bleibt alles wie bisher), "coop",
## "versus" – setzt main VOR setup. net_puppet = Mitspieler (setzt main VOR begin): rechnet nichts, wendet nur an, was der Host
## über den Partie-Kanal schickt (net_on_match). net_end = das over-Dict des Partie-Endes (Endschirm, beide Rollen).
var net_mode := ""
var net_puppet := false
## EIN REGELWERK (E-R) (2026-11-23): Spielmodus (Modes.CAMPAIGN / FREE_ROAM / ELIMINATION, main.game_mode) – setzt main VOR setup, in beiden Rollen.
## Die Ablaufregeln unten fragen NUR ihn (Modes.allows), nicht net_mode; net_mode bleibt für Abgleich und Kasse (Z/W).
var game_mode := ""
var net_end: Dictionary = {}
var _net_connected := false          # Mitspieler: an match_message der Sitzung angehängt
var _net_unit_nids := {}             # Mitspieler: Figuren-Kennung -> Netz-ID, noch nicht gebunden (SPAWN fehlte)
var _net_units_sent := {}            # Host: Figuren-Kennung -> zuletzt geschickte Netz-ID
var _net_carriers := {}              # Mitspieler: Gegenstand -> Netz-ID des Trägers (obj.carriers)
var _net_carriers_sent := {}         # Host: zuletzt geschickte Träger
var _net_taken := {}                 # Mitspieler: aufgehobene Gegenstände (obj.taken)
var _net_taken_sent: Array = []      # Host: zuletzt geschickte Liste
var _net_bind_tick := 0.0
var _net_lost_squads := {}           # Host (Koop): Spieler, deren ganzer Trupp gefallen ist (Banner einmal)


func _init() -> void:
	name = "MissionRunner"


func _exit_tree() -> void:
	_gone = true
	# Vorläufige Mod-Käufe, die kein Sieg eingelöst hat (RETRY, Menü, Editor, Abbruch), verfallen – bezahlt war nichts
	CyberLabs.release_mission(self)


func setup(p_main, mission: Dictionary, mission_path: String, p_from_editor: bool) -> void:
	main = p_main
	data = mission
	path = mission_path
	from_editor = p_from_editor
	free_roam = MissionData.is_free_roam(mission) and not p_from_editor   # im Editor-Testlauf ist es eine Mission wie jede andere
	faction = PlayerFaction.current
	# Ton und Objekte VOR der Zwischensequenz: cutscene_player spielt Szenenmusik und Sprachzeilen über runner.audio
	audio = MissionAudio.new()
	add_child(audio)
	audio.setup(main)
	objects = MissionObjects.new()   # erfasst die Stadt erst in _prepare (objects.setup), wenn die Navigation steht
	add_child(objects)
	cutscenes = CutscenePlayer.new()
	add_child(cutscenes)
	cutscenes.setup(main, self)
	if net_mode != "":
		_net_setup()   # Multiplayer Stufe 4 (2026-11-18): Rolle der Zwischensequenz, Mitspieler hört den Partie-Kanal
	# Strafgeld und Lohn nur mit Profil (nie im Editor-Testlauf): Ohne Profil entsteht hier nichts, kein Signal wird
	# verbunden – die Mission läuft genau wie vorher. Jetzt schon, denn mission_hud.attach hört gleich danach auf penalized.
	if _profile_on():
		_reward = BriefingData.reward(data)
		# Versus 0.9 (E1) (2026-11-22), A24: im Versus kein Strafgeld – das Profilgeld zählt dort nicht (Entscheidung 5 der Nutzer)
		# EIN REGELWERK (E-R) (2026-11-23), M11: Modusregel „penalties“ (nur ELIMINATION ohne Strafgeld)
		if Modes.allows(game_mode, "penalties"):
			penalties = MissionPenalties.new()
			if net_mode != "":
				penalties.set("net_mode", net_mode)   # Multiplayer Stufe 4 (2026-11-18): Strafen je Spieler (PROFIL)
			add_child(penalties)
			penalties.setup(self, main, _reward.get("penalties", {}))
		# Ab hier sind Käufe im CYBER LAB vorläufig (Kassenbuch, Nutzer 2026-10-12): gebucht wird erst beim Sieg. Nur mit Profil
		# und nie im freien Spiel – das hat kein Ergebnis, das sie einlösen könnte, und bucht weiter sofort.
		CyberLabs.open_mission(self)
	# DECKUNG nur, wenn die Mission COVER BLOWN irgendwo benutzt – sonst läuft alles genau wie vorher
	if MissionData.uses_condition(data, MissionData.COND_COVER_BLOWN):
		cover = MissionCover.new()
		add_child(cover)
		cover.setup(self, main)
	# AUFTRÄGE nur, wenn eine Figur welche hat (alte Missionen: nichts Neues)
	if UnitOrders.used_by(data):
		orders = UnitOrders.new()
		add_child(orders)
		orders.setup(self, main)
	for def: Dictionary in data.get("units", []):
		var u := Unit.new()
		u.id = str(def.get("id", ""))
		u.kind = str(def.get("kind", MissionData.KIND_PERSON))
		u.def = def
		u.team = str(def.get("team", MissionData.TEAM_HOSTILE))
		if u.id != "":
			units[u.id] = u
	for def: Dictionary in data.get("items", []):
		items[str(def.get("id", ""))] = {"def": def, "drop": null, "taken": false, "carrier": null}
	for zone: Dictionary in data.get("zones", []):
		zones[str(zone.get("id", ""))] = zone
	for def: Dictionary in data.get("objectives", []):
		goals.append({"def": def, "done": false})
	# Versus 0.9 (E1) Nacharbeit 2 (2026-11-22): auf OPEN CITY keine Regel der Karte (Prüfung je Regel: _skip_map_rules)
	for def: Dictionary in (data.get("rules", []) if not _skip_map_rules() else []):
		_rules.append({"def": def, "fired": false, "running": false, "was": false,
			"enabled": bool(def.get("enabled", true)), "epoch": 0})
	if main.weapon_drops != null:
		main.weapon_drops.drop_taken.connect(_on_drop_taken)
	_prepare()


# ==============================================================================
#  AUFBAU (hinter dem Verbindungsschirm)
# ==============================================================================

func _prepare() -> void:
	var waited := 0
	while not main.navigation.is_ready() and waited < PREPARE_TIMEOUT:
		await get_tree().physics_frame
		if _gone:
			return
		waited += 1
	# Die Karte meldet sich bereit, closest_point braucht aber noch einen Abgleich – zwei Bilder Luft
	for i in 2:
		await get_tree().physics_frame
		if _gone:
			return
	# OBJEKTE: Kennung -> Knoten aus dem Stadtbau, die mit spawn "script" verstecken (samt offenem Durchgang in der
	# Navigation) – jetzt, wo die Navigation steht, und bevor eine Figur ihren ersten Weg sucht
	objects.setup(main, data)
	# POLIZEIFAHRZEUGE: Besatzungen gleich zu Beginn (auch für die erst per Regel erscheinenden) – sonst änderte sich das
	# Verhalten aller Streifen der Stadt mitten im Spiel
	if _has_vehicles():
		_police_crews()
	# Erst ALLE Etagen und Dächer bauen, die der Trupp, die Startfiguren und die Waffen brauchen, dann EINMAL
	# warten: Die Etagenkarte und die neue Kollision sind erst im nächsten Physikbild da (floor_life.gd, Kopf).
	# Was erst per SPAWN erscheint (Figuren, Waffen), baut seine Etage dann selbst (_spawn_unit, _spawn_item).
	var places: Array = []
	for slot: Dictionary in data.get("squad", []):
		places.append([MissionData.v3(slot.get("pos")), int(slot.get("level", 0))])
	for u: Unit in units.values():
		# Spinnen stehen AUF einem Haus, nie darin, Fahrzeuge auf der Straße: für sie kein Dach und keine Etage bauen
		if not _machine(u) and str(u.def.get("spawn", MissionData.SPAWN_START)) == MissionData.SPAWN_START:
			places.append([MissionData.v3(u.def.get("pos")), int(u.def.get("level", 0))])
	for item: Dictionary in items.values():
		var def: Dictionary = item["def"]
		if not MissionData.is_scripted(def):
			places.append([MissionData.v3(def.get("pos")), int(def.get("level", 0))])
	var built := false
	for place: Array in places:
		if _ensure_level(place[0], place[1]):
			built = true
	if built:
		for i in 3:
			await get_tree().physics_frame
			if _gone:
				return
	_place_squad()
	# Spinne, die erst per Regel erscheint: Modell jetzt einmal bauen (Mesh-Cache, ~0,2 s), hinter dem Ladeschirm statt
	# als Ruckler mitten im Spiel (spiders.prewarm)
	var spiders_mgr = main.get("spiders") if main != null else null
	if spiders_mgr != null and spiders_mgr.has_method("prewarm"):
		for u: Unit in units.values():
			if u.kind == MissionData.KIND_SPIDER \
					and str(u.def.get("spawn", MissionData.SPAWN_START)) != MissionData.SPAWN_START:
				spiders_mgr.prewarm()
				break
	for u: Unit in units.values():
		if str(u.def.get("spawn", MissionData.SPAWN_START)) == MissionData.SPAWN_START:
			_spawn_now(u)
	# START ALS KLON: nach den Startfiguren, noch hinter dem Schirm und in der Feuerpause
	_apply_start_disguises()
	for id: String in items.keys():
		if not MissionData.is_scripted(items[id]["def"]):
			_place_item(id)   # spawn "script": liegt erst da, wenn eine SPAWN-Aktion sie nennt
	# Alle Töne der Mission einmal laden (Aktionen, Szenenmusik, Sprachzeilen) – hinter dem Schirm statt als Ruckler
	# beim ersten Abspielen (ein Ogg kostet beim ersten Laden gut 10 ms)
	audio.prefetch(MissionData.audio_paths(data))
	prepared = true
	prepared_done.emit()


## Der Schirm ist weg: Uhr an, Regeln an. Wartet notfalls noch auf den Aufbau.
func begin() -> void:
	if not prepared:
		await prepared_done
	if started or _gone:
		return
	started = true
	_release_hold_fire()
	# START ALS KLON mit fester Dauer: hinter dem Schirm hielt die Tarnung "bis zum Treffer" (combat zählt die Uhr auch
	# dort herunter) – erst jetzt läuft die eingestellte Zeit, voll
	for entry: Dictionary in _start_disguised:
		var agent = entry["agent"]
		if agent != null and is_instance_valid(agent) and not agent.is_dead and float(agent.disguise_time) > 0.0:
			agent.set_disguised(float(entry["seconds"]))
	clock = 0.0
	if not net_puppet:
		_guide_rules = _active_guides()
	_refresh_markers()
	objectives_changed.emit()
	if orders != null:
		orders.begin()   # Start als Klon merken: beendet keinen Auftrag
	if net_mode != "":
		_net_begin()   # Multiplayer Stufe 4 (2026-11-18): Host schickt Ziele/Figuren, Mitspieler wird Puppen-Runner
		if net_puppet:
			return   # die Regeln rechnet der Host
	_supply_campaign_gear()
	_first_pass = true
	_evaluate()
	_first_pass = false


## Das Briefing legt das Gerät normalerweise schon bei. Bei vollem Raster,
## mitgebrachtem Kit oder eigener Auswahl gibt es genau ein Ersatzgerät.
func _supply_campaign_gear() -> void:
	if game_mode != Modes.CAMPAIGN or str(data.get("campaign", "")) == "":
		return
	var gear := BriefingData.mission_gear(data)
	if gear.is_empty():
		return
	var team := _team_agents()
	var recipient = null
	for agent in team:
		if not is_instance_valid(agent) or not agent.is_alive():
			continue
		if agent.carries(gear) or (gear == BriefingData.GEAR_PERSUADE and agent.carries(BriefingData.GEAR_HARD)):
			return
		if recipient == null and agent.can_take(gear):
			recipient = agent
	var label := Weapons.short_name(gear).to_upper()
	if recipient != null:
		if _give(recipient, gear):
			_post_banner("%s · AGENT %02d" % [label, recipient.number], COL_OBJECTIVE, recipient)
		return
	for agent in team:
		if is_instance_valid(agent) and agent.is_alive():
			main.weapon_drops.place(gear, agent.global_position + Vector3.UP * 0.1, -1, true)
			_post_banner("%s AT INSERTION · FREE AN INVENTORY SLOT" % label, COL_NO_ROOM)
			return


## FEUERPAUSE ENDE (Kopf): Spinnen bekommen ihre Alarmweite zurück, main lässt Kampf und Fahndung der Stadt wieder laufen
## (main.release_hold_fire) – vor der ersten Prüfung der Regeln, damit ALARM, MOVE & Co. schon in eine laufende Stadt greifen.
func _release_hold_fire() -> void:
	for u: Unit in units.values():
		if u.held_spider != null:
			u.held_spider.alert = u.held_alert
			u.held_spider = null
	if main != null and main.has_method("release_hold_fire"):
		main.release_hold_fire()


## ERÖFFNUNGSSEQUENZ? Spielt eine eingeschaltete Regel mit der Bedingung "mission starts" (COND_START, nicht verneint) eine
## Zwischensequenz mit mindestens einer Einstellung? Dieselbe Lesart wie die Prüfung im Editor (MissionData.validate,
## at_start). main reicht das an den Ladeschirm (intro_screen.finish, ctx "opening_cutscene"): Er lässt das HUD dann aus und
## deckt direkt in den Letterbox auf – vorher blendete es ganz ein und verschwand mit dem Start der Sequenz schlagartig.
## Weitere Bedingungen derselben Regel werden nicht ausgewertet (vor begin() wäre jede Antwort geraten).
func opening_cutscene() -> bool:
	for state: Dictionary in _rules:
		if not bool(state["enabled"]):
			continue
		var rule: Dictionary = state["def"]
		var at_start := false
		for cond: Variant in rule.get("when", []):
			if cond is Dictionary and str((cond as Dictionary).get("if", "")) == MissionData.COND_START \
					and not bool((cond as Dictionary).get("not", false)):
				at_start = true
				break
		if not at_start:
			continue
		for action: Variant in rule.get("do", []):
			if not (action is Dictionary) or str((action as Dictionary).get("do", "")) != MissionData.ACT_CUTSCENE:
				continue
			var scene := MissionData.find(data, "cutscenes", str((action as Dictionary).get("cutscene", "")))
			var shots: Variant = scene.get("shots")
			if shots is Array and not (shots as Array).is_empty():
				return true
	return false


## Gebäude und Etage einer Stelle der Mission: {"entry", "level"} – leer im Freien. pos.y ist maßgeblich (der Editor
## hat sie an der echten Geometrie gemessen); gemessen wird knapp über dem Fußboden.
func _locate(pos: Vector3) -> Dictionary:
	var found: Dictionary = main.interiors.locate(pos + Vector3.UP * 0.3)
	return found


## Etage bzw. Dach an dieser Stelle bauen, falls es sie gibt. true, wenn es ein Haus war.
func _ensure_level(pos: Vector3, _level: int) -> bool:
	var where := _locate(pos)
	if where.is_empty():
		return false
	main.interiors._ensure_floor(where["entry"], int(where["level"]))
	return true


## Stehplatz auf einer Etage: auf deren Navigation eingerastet (floor_map), sonst genau dort auf Fußbodenhöhe.
func _floor_spot(where: Dictionary, pos: Vector3) -> Vector3:
	var interiors = main.interiors
	var entry = where["entry"]
	var level: int = int(where["level"])
	var floor_y: float = interiors._floor_world_y(entry, level)
	var snapped: Vector3 = interiors.snap_to_level(entry, level, pos, true)
	if not snapped.is_finite() or _flat(snapped, pos) > SNAP_REACH:
		snapped = pos
	return Vector3(snapped.x, floor_y + 0.05, snapped.z)


## Stehplatz im Freien: waagerecht auf die Stadt-Navigation eingerastet (nur wenn sie nah genug liegt), die Höhe
## kommt vom echten Boden darunter – das Navigationsnetz liegt bis zu 0,5 m über dem Belag.
func _street_spot(pos: Vector3) -> Vector3:
	var at := pos
	if Terrain.active:
		at.y = maxf(pos.y, Terrain.ground_at(pos.x, pos.z))   # Gelände: y 0 am Hügel läge im Hang (closest_point im Raum)
	var snapped: Vector3 = main.navigation.closest_point(at)
	if snapped != Vector3.ZERO and _flat(snapped, pos) <= SNAP_REACH:
		at = Vector3(snapped.x, pos.y, snapped.z)
	at.y = _ground_y(at)
	return at + Vector3.UP * 0.05


## Höhe des Bodens unter at (Straße, Gehweg, Gebäude) – at.y, wenn der Strahl nichts trifft.
## GELÄNDE: Der Strahl beginnt über der höheren von at und Boden (Terrain.ground_at) – eine Startstelle mit y 0 läge am
## Hügel im Hang, der Strahl begänne darin und träfe nichts; ohne Treffer gilt dann der Boden.
func _ground_y(at: Vector3) -> float:
	var space: PhysicsDirectSpaceState3D = main.get_world_3d().direct_space_state
	var from := at + Vector3.UP * 1.5
	var fallback := at.y
	if Terrain.active:
		fallback = Terrain.ground_at(at.x, at.z)
		from.y = maxf(at.y, fallback) + 1.5
	var query := PhysicsRayQueryParameters3D.create(from, at + Vector3.DOWN * 4.0,
		Config.LAYER_GROUND | Config.LAYER_BUILDINGS)
	var hit := space.intersect_ray(query)
	if hit.is_empty():
		return fallback
	var point: Vector3 = hit["position"]
	return point.y


## Die vier Agenten auf ihre Startplätze, mit ihrer Ausrüstung. Wer in einem Haus beginnt, wird dort angemeldet wie
## nach einer Aufzugsfahrt (arrive_on_level: kein Türgeräusch, keine Einbruchsmeldung, Haus aufgeschnitten).
## AUSRÜSTUNG MIT PROFIL: Hier wird nichts nachgerechnet. Das Briefing hat schon entschieden (main._apply_loadout schreibt
## die Wahl in squad[i].weapons): MISSION LOADOUT = die Vorgabe des Autors, auch Waffen, die der Spieler nicht besitzt;
## OWN LOADOUT = nur Besessenes (briefing_screen filtert, ein ganz leerer Agent behält die Vorgabe). Eine LEERE Liste heißt
## weiter "alles wie im freien Spiel" (seit dem Inventar-Raster: was davon hineinpasst, agent.ensure_inventory, catalog_kit) –
## und weil _record_result catalog_kit-Agenten nicht als "kept" in den Besitz bucht, lässt sich damit nichts erspielen. Die
## Waffe in der Hand liegt dann vorn in der Ausrüstung, first_wieldable gibt sie zurück. RETRY bringt dieselbe Wahl wieder,
## Editor-Testläufe die Datei, wie sie ist (kein Profil, Profiles.suppressed).
## RASTER (Nutzer 2026-10-12: Inventar je Brust-Stufe): set_loadout räumt in SEIN Raster ein (agent.grid_size) – die Mods
## stehen seit squad.spawn fest, das Briefing hat mit derselben Stufe aus dem Profil geprüft. Im Editor-Testlauf (keine Mods)
## gilt 8 x 4; was dort nicht passt, meldet die Prüfung im Editor als Hinweis „needs a CHEST upgrade“.
## MITGENOMMENE AUSRÜSTUNG (Nutzer 2026-10-12, Profiles.carry): Die Waffen hat das Briefing schon in die Liste gelegt; hier
## kommen nur die GÜRTEL-LADUNGEN dazu (_apply_carried_belt). Sie reisen als Marke "charges:<id>:<n>" in derselben Liste
## (BriefingData.belt_charges – main._apply_loadout kopiert nur Text, set_loadout übergeht die Marke) und stehen dort NUR, wenn
## das Briefing den Platz mit seinem mitgebrachten Kit starten lässt: Wer MISSION LOADOUT wählt, bekommt die Medikits der
## Mission voll – genau so, wie die Karte im Briefing sie zeigte (ohne „×n“). RETRY kopiert die Liste samt Marke.
func _place_squad() -> void:
	var slots: Array = data.get("squad", [])
	var agents: Array = main.squad.agents
	var sum := Vector3.ZERO
	var placed := 0
	# Nur in einer Kampagnenmission mit wirkendem Profil – Einzelmissionen und Editor-Testläufe laufen, wie die Datei ist
	var with_carry := _profile_on() and str(data.get("campaign", MissionData.CAMPAIGN_NONE)) != MissionData.CAMPAIGN_NONE
	for i in mini(slots.size(), agents.size()):
		var slot: Dictionary = slots[i]
		var agent = agents[i]
		var weapons: Array = slot.get("weapons", [])
		agent.set_loadout(weapons)
		if agent.loadout_limited:
			agent.weapon_name = agent.first_wieldable()   # Medikits liegen am Gürtel, nicht in der Hand
		agent.weapon_drawn = false
		if with_carry:
			_apply_carried_belt(agent, BriefingData.belt_charges(weapons))
		var pos := MissionData.v3(slot.get("pos"))
		var where := _locate(pos)
		var spot := _floor_spot(where, pos) if not where.is_empty() else _street_spot(pos)
		agent.global_position = spot
		agent.velocity = Vector3.ZERO
		agent.rotation.y = deg_to_rad(float(slot.get("yaw", 0.0)))
		# AGGRESSIONS-REGLER: Startwert der Mission geht vor dem Profil (squad.spawn)
		if slot.has("stance"):
			agent.stance = float(slot["stance"])
		if not where.is_empty():
			main.interiors.arrive_on_level(agent, where["entry"], int(where["level"]))
		sum += spot
		placed += 1
	if placed > 0:
		var center := sum / float(placed)
		main.camera_rig.position = Vector3(center.x, main.camera_rig.position.y, center.z)
		if Terrain.active:
			# Gelände: gleich auf den Boden am Startplatz (camera_rig zöge sonst von y 0 den Hügel hinauf)
			main.camera_rig.position.y = main.camera_rig.ground_under(center.x, center.z)
		main._update_camera_floor()


## GÜRTEL-LADUNGEN aus der mitgenommenen Ausrüstung (belt {Kennung: Ladungen} aus den Marken der Briefing-Liste,
## BriefingData.belt_charges – das Briefing setzt sie aus Profiles.carry): Jedes Gürtelstück, das der Agent jetzt trägt UND
## mitgenommen hat, beginnt mit genau den Ladungen vom Ende des letzten Siegs (gedeckelt bei Config.MEDIKIT_CARRY_MAX) statt
## voll – „wie sie waren“. Ein Gürtelstück ohne Marke bleibt voll (kein Eintrag in ammo = voll, walker.ammo). Das Katalog-Kit
## (leere Missionsliste, catalog_kit) bekommt nichts: Es ist nicht seins.
## Nicht mehr direkt aus Profiles.carry (Prüfung 2026-10-12): Das galt auch für Plätze, die im Briefing MISSION LOADOUT
## nahmen – die Karte zeigte ein volles Medikit, im Einsatz war es halb leer.
func _apply_carried_belt(agent, belt: Dictionary) -> void:
	if belt.is_empty() or bool(agent.get("catalog_kit")):
		return
	var changed := false
	for key: Variant in belt:
		var item_id := str(key)
		if Weapons.is_item(item_id) and agent.loadout.has(item_id):
			agent.ammo[item_id] = clampi(int(belt[key]), 0, Config.MEDIKIT_CARRY_MAX)
			changed = true
	if changed:
		agent.weapon_changed.emit()   # Kachel (agent_panel) zeigt die Ladungen neu


## START ALS KLON (squad[i].disguise / disguise_unit / disguise_seconds, MissionData.disguise_of): Der Agent trägt von
## Anfang an einen fremden Körper – wie nach einem Clone Shield, aber ohne Gerät und ohne Ladung. Gebaut wird eine
## VORLAGE außerhalb des Baums (Pedestrian, nie in der Welt) mit HumanoidBuilder.build_seeded – Würfelstand und Viertel des
## Baukastens bleiben unberührt, und der Editor-Marker zeigt dieselbe Figur. Eine kopierte Person gibt dazu Kennung und
## Gebäudezutritt (_grant_access aus ihrer Datei – auch eine, die erst per Skript erscheint). wear_clone ohne Effekt (kein
## Flackern, kein Würfel), dann die Vorlage freigeben. Steht die kopierte Person schon in der Welt, wird statt der Vorlage
## IHR Körper getragen (sie selbst ist mit dem Stadtwürfel gebaut). Hinter dem Schirm gilt "bis zum Treffer"; eine feste
## Dauer setzt erst begin() (_start_disguised).
func _apply_start_disguises() -> void:
	# Multiplayer Stufe 4 (2026-11-18), Regel A9: der Start-Klon gilt für Platz i JEDES Trupps (auf allen Rechnern gleich, kein
	# Würfel); im Einzelspieler genau wie bisher nur main.squad
	# EIN REGELWERK (E-R) (2026-11-23): SEITE statt Sitzung – mehr als ein registrierter Trupp (Einzelspieler: einer → main.squad wie bisher)
	if Squads.count() > 1:
		for sq: Variant in Squads.squads():
			_apply_start_disguises_to(sq.agents)
		return
	_apply_start_disguises_to(main.squad.agents)


func _apply_start_disguises_to(agents: Array) -> void:
	var slots: Array = data.get("squad", []) if data.get("squad") is Array else []
	var humanoids = main.get("humanoids")
	if humanoids == null or not humanoids.has_method("build_seeded"):
		return
	for i in mini(slots.size(), agents.size()):
		if not (slots[i] is Dictionary):
			continue
		var slot: Dictionary = slots[i]
		var look := MissionData.disguise_of(data, slot, i)
		var role := str(look.get("role", ""))
		if role == "":
			continue
		var agent = agents[i]
		if agent == null or not is_instance_valid(agent) or agent.is_dead:
			continue
		# Steht das Vorbild (disguise_unit) schon in der Welt, trägt der Agent genau SEINEN Körper wie beim Clone Shield –
		# die Figur selbst baut crowd.spawn_unit mit dem Stadtwürfel, eine Vorlage aus build_seeded sähe anders aus
		var model: Unit = units.get(str(look.get("unit", "")))
		if model != null and model.spawned and _alive(model.person):
			if agent.wear_clone(model.person, null, false):
				_start_disguise(agent, slot)
			continue
		var template = PedestrianScript.new()
		template.name = "CloneTemplate_%d" % i
		template.role = role
		if role == MissionData.DISGUISE_TECHNICIAN:
			# TECHNIKER (Nutzer 2026-10-13: „… als Reparateur geklont getarnt – ohne Verdacht“): keine Rolle, sondern Arbeitskleidung
			# eines Zivilisten (build_seeded baut aus "technician" die Cyberpunk-Technikermontur, tech_gear.gd); das Meta "trade" erbt der Agent als
			# clone_trade – so meldet niemand seine Arbeit am Stromkasten (power_orders.disguised_as_technician)
			template.role = Config.ROLE_CIVILIAN
			template.set_meta("trade", MissionData.DISGUISE_TECHNICIAN)
		var body: Dictionary = humanoids.build_seeded(template, role, str(look.get("seed", "")))
		template.rig = body.get("rig", {})
		template.female = bool(body.get("female", false))
		template.body_height = float(body.get("height", Config.AGENT_HEIGHT))
		var unit_id := str(look.get("unit", ""))
		if unit_id != "":
			template.set_meta("mission_unit", unit_id)   # Scan-Fenster: der Klon heißt wie sein Vorbild
			var u: Unit = units.get(unit_id)
			if u != null:
				_grant_access(template, u.def)
		if agent.wear_clone(template, null, false):
			_start_disguise(agent, slot)
		template.free()


## Starttarnung an: bis zum Treffer; eine endliche Dauer setzt begin() neu (_start_disguised).
func _start_disguise(agent, slot: Dictionary) -> void:
	agent.set_disguised(AgentScript.DISGUISE_UNTIL_HIT)
	var seconds := maxf(float(slot.get("disguise_seconds", 0.0)), 0.0)
	if seconds > 0.0:
		_start_disguised.append({"agent": agent, "seconds": seconds})


# ==============================================================================
#  FIGUREN
# ==============================================================================

## Figur erscheinen lassen, deren Etage schon steht (Start) – oder erst bauen und ein Bild warten (Verstärkung).
func _spawn_unit(u: Unit) -> void:
	if u.spawned or u.spawning:
		return
	u.spawning = true
	var pos := MissionData.v3(u.def.get("pos"))
	if not _machine(u) and _ensure_level(pos, int(u.def.get("level", 0))):
		for i in 2:
			await get_tree().physics_frame
			if _gone:
				return
	u.spawning = false
	if not ended:
		_spawn_now(u)


func _spawn_now(u: Unit) -> void:
	if u.spawned:
		return
	if u.kind == MissionData.KIND_SPIDER:
		_spawn_spider(u)
		return
	if u.kind == MissionData.KIND_POLICE_VEHICLE:
		_spawn_vehicle(u)
		return
	var def := u.def
	var pos := MissionData.v3(def.get("pos"))
	var level := int(def.get("level", 0))
	var where := _locate(pos)
	var spot := pos
	if not where.is_empty():
		spot = _floor_spot(where, pos)
	elif level > 0:
		u.stationary = true   # Dach ohne Zugang, Sims, Aufbau: ein Posten wie in lookouts.gd
		spot = pos + Vector3.UP * 0.05
	else:
		spot = _street_spot(pos)
	var role := str(def.get("role", Config.ROLE_SOLDIER))
	if not ROLES.has(role):
		role = Config.ROLE_SOLDIER
	var weapon := str(def.get("weapon", ""))
	if not Weapons.WEAPONS.has(weapon) or u.team == MissionData.TEAM_CIVILIAN:
		weapon = ""
	var health := float(ROLE_HEALTH.get(role, 40.0)) * maxf(float(def.get("health", 1.0)), 0.05)
	if u.stationary:
		_add_footing(spot)
	var person = main.crowd.spawn_unit(role, spot, weapon, health)
	if person == null:
		return
	u.person = person
	u.spawned = true
	person.name = "Mission_%s" % u.id
	var yaw := deg_to_rad(float(def.get("yaw", 0.0)))
	person.rotation.y = yaw
	if weapon == "":
		person.equip("", null)   # spawn_unit baut immer ein Modell (Uzi als Rückfall) – unbewaffnet heißt ohne
	person.set_meta("mission_unit", u.id)
	person.set_meta("mission_team", u.team)
	_grant_access(person, def)
	person.set_meta("faction_hq", "MISSION")
	if u.team != MissionData.TEAM_HOSTILE and not (def.get("orders", []) as Array).is_empty():
		_steady(person)
	if u.team == MissionData.TEAM_HOSTILE:
		var alert := float(def.get("alert", DEFAULT_ALERT))
		person.set_meta("mission_hostile", alert if alert > 0.0 else DEFAULT_ALERT)
	if role == Config.ROLE_POLICE:
		person.set_meta("garrison", true)
	if not where.is_empty():
		main.interiors.watch_resident(person, where["entry"], int(where["level"]))
		u.indoors = true
	u.post = spot
	u.facing = Vector3(-sin(yaw), 0.0, -cos(yaw))
	if u.stationary:
		person.hold_still = true
		person.set_meta("lookout", true)
		person.set_meta("garrison", true)
		u.behavior = MissionData.BEHAVIOR_GUARD
	else:
		_setup_behavior(u, where)
	_register_break(u, where)
	objectives_changed.emit()   # die Anzeige kennt die Figur ab jetzt (Zielmarken)
	if _is_goal_target(u.id):
		_refresh_markers()


## PAUSEN (siehe BreakRoles oben): anmelden. Posten ohne Boden (stationary: Sims, Dach ohne Zugang) können nicht weg – sie rauchen
## am Platz (break_roles.register_in_place). Wachen kehren auf ihren Platz zurück; Streife und Schlendern gehen danach einfach
## weiter (zum gemerkten Wegpunkt bzw. in ihre Gegend), darum ohne Rückweg.
func _register_break(u: Unit, where: Dictionary) -> void:
	if not MissionData.takes_breaks(u.def) or not _alive(u.person):
		return
	var cell := "mission:%d,%d" % [floori(u.post.x / BREAK_CELL), floori(u.post.z / BREAK_CELL)]
	if u.stationary:
		BreakRoles.register_in_place(u.person, "mission", cell, "mission:" + u.id, _break_ok.bind(u), BREAK_SHARE)
		return
	var opts := {
		"group": cell,
		"cap": BREAK_SHARE,
		"facing": u.facing,
		"key": "mission:" + u.id,
		"activities": ["smoke", "lunch", "snack"],
		"can_leave": _break_ok.bind(u),
		"alert": _break_alert.bind(u),
		"detach": _break_detach.bind(u),
		"resume": _break_resume.bind(u),
	}
	if u.behavior == MissionData.BEHAVIOR_GUARD:
		opts["home"] = u.post
	else:
		opts["return"] = false
	if not where.is_empty():
		opts["entry"] = where["entry"]
		opts["floor"] = int(where["level"])
	BreakRoles.register(u.person, "mission", opts)


## Darf die Figur jetzt gehen? Nie vor dem Start, nach dem Ende, im Alarm, auf der Jagd, beim Absuchen oder im Marsch – das bricht
## auch eine laufende Pause ab. Sonst nur von ihrem Platz aus (Wache); Streife und Schlendern jederzeit – eine Streife wartet am
## Wegpunkt meist 0 s (Editor-Vorgabe), das Fenster „steht am Wegpunkt“ war nur einen Takt lang und traf die Fälligkeit (alle 8–15 s
## neu geprüft) praktisch nie: Streifen machten nie Pause. Der Wegpunkt-Index bleibt ohnehin stehen (_busy), danach geht es dorthin.
func _break_ok(p, u: Unit) -> bool:
	if orders != null and orders.active(u):
		return false   # mit Auftrag keine Pause (bricht auch eine laufende ab)
	if not started or ended or alarm_raised or u.persuaded or u.alarmed > 0.0 or u.sweep_left > 0.0 or not _alive(p) \
			or p != u.person:
		return false
	if not _marches.is_empty() and _marching(p):
		return false
	if BreakRoles.on_break(p) or u.stationary:
		return true   # unterwegs in der Pause bzw. am Platz: nur das oben bricht sie ab
	if p.has_meta("inspecting") or p.has_meta("sweep_scanning") or p.hold_still:
		return false
	match u.behavior:
		MissionData.BEHAVIOR_GUARD:
			return _flat(p.global_position, u.post) <= GUARD_SLACK * 2.0
	return true


## Rollen-Alarm während der Pause (Marsch, Missionsende, Bekehrung – Alarm, Jagd und Absuchen kennt breaks.gd selbst)
func _break_alert(p, u: Unit) -> bool:
	return not _break_ok(p, u)


## Loslassen: kein Blick auf den Posten, kein Schwenken, Waffe weg; das Verhalten ruht ohnehin (_busy)
func _break_detach(p, u: Unit) -> void:
	if not _alive(p):
		return
	u.interrupted = true
	p.facing_override = false
	p.post_sway = false
	if p.weapon_drawn:
		p.set_weapon_drawn(false)


## Zurück: das Verhalten setzt sofort fort (Posten bzw. der gemerkte Wegpunkt, _guard/_patrol mit interrupted)
func _break_resume(_p, u: Unit) -> void:
	u.interrupted = true
	u.repath = 0.0


## MILITIA SPIDER erscheinen lassen (siehe Kopf, SPINNE). pos ist der Punkt aus dem Editor – oft ein Dach; der Manager
## stellt den Körper selbst SPIDER_PATROL_ALT über das, was darunter steht, die Füße gleich aufgesetzt. Verhalten:
## guard = keine Route (steht über ihrem Platz), wander = streift im Umkreis von SPIDER_WANDER_RADIUS, patrol = Route.
## team: "hostile" greift den Trupp ab der Alarmweite an, sonst "neutral" (nur wer sie angreift, wird Ziel).
func _spawn_spider(u: Unit) -> void:
	var manager = main.get("spiders") if main != null else null
	if manager == null:
		push_warning("Mission: Spinne %s kann nicht erscheinen – kein Spinnen-Manager (main.spiders)" % u.id)
		return
	var def := u.def
	var pos := MissionData.v3(def.get("pos"))
	var yaw := deg_to_rad(float(def.get("yaw", 0.0)))
	var hostile := u.team == MissionData.TEAM_HOSTILE
	var alert := maxf(float(def.get("alert", MissionData.SPIDER_ALERT)), 0.0) if hostile else 0.0
	var points: Array[Vector3] = []
	var waits: Array[float] = []
	var behavior := str(def.get("behavior", MissionData.BEHAVIOR_GUARD))
	var patrol: Dictionary = def.get("patrol", {}) if def.get("patrol") is Dictionary else {}
	if behavior == MissionData.BEHAVIOR_PATROL:
		for point: Variant in patrol.get("points", []):
			if point is Dictionary:
				points.append(MissionData.v3((point as Dictionary).get("pos")))   # uneingerastet: Dach bleibt Dach
				waits.append(maxf(float((point as Dictionary).get("wait", 0.0)), 0.0))
		if points.is_empty():
			behavior = MissionData.BEHAVIOR_GUARD
	var opts := {
		"id": u.id,
		"health": maxf(float(def.get("health", 1.0)), 0.05),
		"team": "hostile" if hostile else "neutral",
		# FEUERPAUSE (Kopf): Vor begin() steht noch der Ladeschirm – mit Alarmweite eröffnete sie dahinter schon das Feuer.
		# Mit 0 greift eine feindliche Spinne nur den an, der auf sie schießt (spiders._agent_hostile) – und hinter dem
		# Schirm schießt niemand.
		"alert": alert if started else 0.0,
		"patrol": points,
		"waits": waits,
		"mode": str(patrol.get("mode", MissionData.PATROL_LOOP)),
	}
	if behavior == MissionData.BEHAVIOR_WANDER:
		opts["home_radius"] = SPIDER_WANDER_RADIUS
	var spider = manager.spawn(pos, yaw, opts)
	if spider == null or spider.node == null or not is_instance_valid(spider.node):
		push_warning("Mission: Spinne %s ist nicht erschienen" % u.id)
		return
	var node: Node3D = spider.node
	u.person = node
	u.spawned = true
	if not started and alert > 0.0:
		u.held_spider = spider
		u.held_alert = alert
	u.stationary = true   # MOVE, Marschgruppen und _drive_units lassen sie in Ruhe – sie führt sich selbst
	u.behavior = behavior
	u.post = pos
	u.facing = Vector3(-sin(yaw), 0.0, -cos(yaw))
	# Den Knoten NICHT umbenennen: er gehört dem Spinnen-Manager. Dieselben Merkmale wie eine Figur: Kennung im
	# Zielfenster, gleiche Seite der Mission (npc_combat schießt nicht auf die eigenen Leute). KEIN mission_hostile und
	# kein faction_hq – die gelten Fußgängern, die Spinne kennt ihre Alarmweite selbst.
	node.set_meta("mission_unit", u.id)
	node.set_meta("mission_team", u.team)
	objectives_changed.emit()
	if _is_goal_target(u.id):
		_refresh_markers()

# ==============================================================================
#  POLIZEIFAHRZEUGE (Kopf)
# ==============================================================================

static func _machine(u: Unit) -> bool:
	return u.kind == MissionData.KIND_SPIDER or u.kind == MissionData.KIND_POLICE_VEHICLE


func _has_vehicles() -> bool:
	for u: Unit in units.values():
		if u.kind == MissionData.KIND_POLICE_VEHICLE:
			return true
	return false


## PoliceCrews (police_crews.gd, Paket P1): der Knoten „PoliceCrews“ unter main bzw. das Feld main.police_crews. Fehlt er
## (main.gd legt ihn erst nach der Integration an), legt der Runner ihn EINMAL an – nur mit Polizei in dieser Mission und ohne
## SW2_CREWS=0 (dieselbe Schalterregel wie police_crews.enabled). create gibt einen bestehenden zurück, setup holt alles
## über die Felder von main. Abgeschaltet (process_mode DISABLED) gilt als fehlend – wie bei traffic.police_crews().
func _police_crews():
	if _crews != null and is_instance_valid(_crews) and _crews.is_inside_tree() \
			and _crews.process_mode != Node.PROCESS_MODE_DISABLED:
		return _crews
	_crews = null
	if main == null:
		return null
	var found: Node = main.get_node_or_null(CREWS_NODE)
	if found == null and main.get("police_crews") is Node:
		found = main.get("police_crews")
	if found == null and not _crews_made and _police_on() and OS.get_environment("SW2_CREWS") != "0" \
			and ResourceLoader.exists(CREWS_PATH):
		_crews_made = true   # ein Versuch – scheitert er, fahren die Wagen ohne Besatzungslogik
		var script: Script = load(CREWS_PATH)
		if script != null and _script_has(script, "create"):
			found = script.call("create", main)
			if found != null and found.has_method("setup"):
				found.call("setup", main)
				print("Mission: PoliceCrews angelegt (main.gd hat noch keinen – Integration)")
	if found == null or not is_instance_valid(found) or found.process_mode == Node.PROCESS_MODE_DISABLED:
		return null
	_crews = found
	return _crews


static func _script_has(script: Script, method: String) -> bool:
	for entry: Dictionary in script.get_script_method_list():
		if String(entry.get("name", "")) == method:
			return true
	return false


## Polizei in dieser Mission? (world.police – main._police_enabled liest dasselbe Feld)
func _police_on() -> bool:
	var world: Variant = data.get("world")
	return not (world is Dictionary) or bool((world as Dictionary).get("police", true))


## POLIZEIFAHRZEUG erscheinen lassen (siehe Kopf). Bodenwagen: traffic.spawn_type_at (abgestellt oder einfädelnd),
## Flugstreife: police_drones.spawn_at (nächste erlaubte Kreuzung bzw. Netzpunkt). Danach die Besatzung anmelden
## (register mit der Zahl aus dem Editor) und den Griff (VehicleBody) bauen. Ohne Verkehr/Streifen: Warnung, nichts.
func _spawn_vehicle(u: Unit) -> void:
	var def := u.def
	var kind := MissionData.vehicle_of(def)
	var crew := MissionData.crew_of(def)
	var pos := MissionData.v3(def.get("pos"))
	var behavior := str(def.get("behavior", MissionData.VEHICLE_PARKED))
	if not MissionData.vehicle_behaviors(kind).has(behavior):
		behavior = MissionData.VEHICLE_PATROL
	var armour := maxf(float(def.get("health", 1.0)), 0.05)
	var crews = _police_crews()
	var v = null
	if kind == MissionData.VEHICLE_FLYER:
		var drones = main.get("police_drones")
		if drones == null or not drones.has_method("spawn_at"):
			push_warning("Mission: Flugstreife %s kann nicht erscheinen – police_drones.spawn_at fehlt" % u.id)
			return
		v = drones.spawn_at(pos, crew)
	else:
		var traffic = main.get("traffic")
		if traffic == null or not traffic.has_method("spawn_type_at"):
			push_warning("Mission: Fahrzeug %s kann nicht erscheinen – traffic.spawn_type_at fehlt" % u.id)
			return
		# parked = true: steht abgestellt (PARKED, RESPOND wartet so); PATROL fädelt von dort in den Verkehr ein
		v = traffic.spawn_type_at(str(MissionData.VEHICLE_TRAFFIC_TYPE[kind]), pos, behavior != MissionData.VEHICLE_PATROL)
	if v == null or not is_instance_valid(v) or not (v.get("node") is Node3D):
		push_warning("Mission: Fahrzeug %s ist nicht erschienen (kein Platz an %s)" % [u.id, pos])
		return
	var node: Node3D = v.get("node")
	# Panzerung: Faktor auf die Lebenspunkte des Wagens (traffic.CAR_HEALTH bzw. Config.POLICE_DRONE_HEALTH). Die volle eigene
	# Panzerung steht als Meta "max_health" am Knoten: police_crews/npc_combat/police_drones messen „bail unter 30 %“ daran
	# (Review 2026-10-21: an der Vorgabe gemessen stieg bei ARMOUR 30 % jede Besatzung sofort aus, bei 1000 % nie).
	if v.get("health") != null:
		v.set("health", float(v.get("health")) * armour)
		node.set_meta("max_health", float(v.get("health")))
	# Fahrzeug der Mission: police_response zählt es nicht als fremden MEISTGESUCHT-Bulli (crew_stop bei parked/respond)
	node.set_meta("mission_vehicle", u.id)
	# Abgestellt oder wartend: für den Polizeieinsatz der Stadt "fremd beauftragt" (police_response._foreign_job) – er
	# nähme den Wagen sonst ab Stufe 2 mit. Auf Streife (patrol) ist er ein Streifenwagen wie jeder andere.
	if kind != MissionData.VEHICLE_FLYER and behavior != MissionData.VEHICLE_PATROL and "crew_stop" in v:
		v.set("crew_stop", true)
	if crews != null and crews.has_method("register"):
		crews.register(v, kind, crew)
	var body := VehicleBody.new()
	body.name = "Mission_%s" % u.id
	body.vehicle = v
	body.kind = kind
	body.body_height = vehicle_height(kind)
	body.max_health = maxf(float(v.get("health")) if v.get("health") != null else 1.0, 0.01)
	body.health = body.max_health
	body.set_meta("mission_unit", u.id)
	body.set_meta("mission_team", u.team)
	add_child(body)
	body.global_position = node.global_position
	u.person = body
	u.vehicle = v
	u.vehicle_kind = kind
	u.spawned = true
	u.stationary = true   # MOVE der Figuren, Marsch, Absuchen, Pausen und Befehle lassen ihn in Ruhe
	u.behavior = behavior
	u.post = pos
	var yaw := deg_to_rad(float(def.get("yaw", 0.0)))
	u.facing = Vector3(-sin(yaw), 0.0, -cos(yaw))
	u.responded = false
	u.redrive = 0.0
	if not _vehicles.has(u):
		_vehicles.append(u)
	objectives_changed.emit()
	if _is_goal_target(u.id):
		_refresh_markers()


## Höhe der Karosserie einer Fahrzeugart (car/van/flyer) in Metern: VehicleBuilder.TYPES, also nach dem Maßstab je Modell
## (Streife 1,18 statt 0,91; Bulli 2,57). Unbekannte Art: 1,0.
static func vehicle_height(kind: String) -> float:
	var spec: Variant = VehicleBuilder.TYPES.get(String(VEHICLE_TYPE.get(kind, "")))
	return float((spec as Dictionary).get("height", 1.0)) if spec is Dictionary else 1.0


## Kopfhöhe im Wagen über seinem Ursprung (Rückfall ohne Insassen-Rigs, VEHICLE_EYE_SHARE). Bodenwagen haben den Ursprung
## an der Unterkante (traffic._place), die Flugstreife in der Wagenmitte (police_drones, CAR_LIFT).
static func vehicle_eye(kind: String) -> float:
	var h := vehicle_height(kind)
	return h * VEHICLE_EYE_SHARE - (h * 0.5 if kind == MissionData.VEHICLE_FLYER else 0.0)


## Augen eines Fahrzeugs für die Alarmweite (siehe VEHICLE_EYE_SHARE): die Köpfe seiner Insassen am Fenster, sonst eins in
## Kopfhöhe aus dem Bauplan. Nie leer.
func _vehicle_eyes(u: Unit, node: Node3D) -> PackedVector3Array:
	var eyes := PackedVector3Array()
	for viewer: Variant in _window_viewers():
		if not (viewer is Dictionary):
			continue
		var head: Variant = (viewer as Dictionary).get("head")
		if not is_instance_valid(head) or not (head is Node3D) or not (head as Node3D).is_inside_tree():
			continue
		var root: Variant = (viewer as Dictionary).get("root")
		var mine := is_same((viewer as Dictionary).get("vehicle"), u.vehicle) or is_same(root, node)
		if not mine and is_instance_valid(root) and root is Node:
			mine = node.is_ancestor_of(root as Node)
		if mine:
			eyes.append((head as Node3D).global_position)
	if eyes.is_empty():
		eyes.append(node.global_position + Vector3.UP * vehicle_eye(u.vehicle_kind))
	return eyes


## CarOccupants.window_viewers() (Vertrag des Insassen-Pakets: {head, seat, vehicle, root, role, faction, person, armed}
## je Insasse an einem Fenster) – einmal je Bild für alle Fahrzeuge; fehlt die Datei oder die Methode: leer.
func _window_viewers() -> Array:
	var frame := Engine.get_process_frames()
	if frame == _viewers_frame:
		return _viewers
	_viewers_frame = frame
	_viewers = []
	if not _occupants_checked:
		_occupants_checked = true
		if ResourceLoader.exists(OCCUPANTS_PATH):
			var script: Script = load(OCCUPANTS_PATH)
			if script != null and _script_has(script, "window_viewers"):
				_occupants = script
	if _occupants != null:
		var got: Variant = _occupants.call("window_viewers")
		if got is Array:
			_viewers = got
	return _viewers


## Wagen des Fahrzeugs, solange er im Spiel ist (nicht zerstört, nicht abgestürzt, nicht ins Schwarze Loch gezogen) – sonst null.
func _vehicle_node(u: Unit) -> Node3D:
	var v = u.vehicle
	if v == null or not is_instance_valid(v):
		return null
	var node = v.get("node")
	if not (node is Node3D) or not is_instance_valid(node) or not (node as Node3D).is_inside_tree():
		return null
	if u.vehicle_kind == MissionData.VEHICLE_FLYER:
		var drones = main.get("police_drones")
		if drones != null and drones.has_method("alive"):
			return node if bool(drones.alive(v)) else null
		return node if int(v.get("state")) != DRONE_CRASH_STATE else null
	if bool(v.get("crashing")):
		return null
	var traffic = main.get("traffic")
	if traffic != null and not (traffic.get("cars") as Array).has(v):
		return null
	return node


## Jedes Bild: Griff auf den Wagen setzen (Marken, Zonen, Zwischensequenz). Zustand prüft _drive_vehicles.
func _follow_vehicles() -> void:
	for u: Unit in _vehicles:
		var body = u.person
		if body == null or not is_instance_valid(body) or bool(body.is_dead):
			continue
		var v = u.vehicle
		var node = v.get("node") if v != null and is_instance_valid(v) else null
		if node is Node3D and is_instance_valid(node):
			body.global_position = (node as Node3D).global_position


## Takt der Fahrzeuge (VEHICLE_TICK): tot? (zerstört oder ganze Besatzung tot), Lebensanteil, feindlich -> Reizung,
## RESPOND -> Anfahrt, MOVE -> angekommen.
func _drive_vehicles(step: float) -> void:
	for u: Unit in _vehicles.duplicate():
		var body = u.person
		if body == null or not is_instance_valid(body):
			_vehicles.erase(u)
			continue
		if bool(body.is_dead):
			continue
		var node := _vehicle_node(u)
		if node == null or _crew_gone(u):
			body.is_dead = true
			_vehicles.erase(u)
			objectives_changed.emit()
			_evaluate_soon()
			continue
		var health = u.vehicle.get("health")
		if health != null:
			body.health = clampf(float(health), 0.0, body.max_health)
		if u.alarmed > 0.0:
			u.alarmed = maxf(u.alarmed - step, 0.0)
		var hostile := u.team == MissionData.TEAM_HOSTILE or u.alarmed > 0.0
		var spotted = null
		if hostile:
			spotted = _vehicle_hostile(u, node)
		if u.behavior == MissionData.VEHICLE_RESPOND:
			if not u.responded and (alarm_raised or u.alarmed > 0.0 or spotted != null):
				_respond(u, node, hostile)
			elif u.responded:
				_respond_follow(u, node, hostile, step)
		if hostile:
			_tag_crew(u)
		if u.drive_goal.is_finite():
			_move_arrival(u)


## Ganze Besatzung tot oder verloren (nur mit PoliceCrews und einer angemeldeten Besatzung – ohne gibt es keine Zahl).
func _crew_gone(u: Unit) -> bool:
	var crews = _police_crews()
	if crews == null or not crews.has_method("crew_info"):
		return false
	var info: Dictionary = crews.crew_info(u.vehicle)
	return not info.is_empty() and int(info.get("initial", 0)) > 0 and int(info.get("total", 0)) <= 0


## FEINDLICH (team hostile oder ALARM): nächster lebender Agent in der Alarmweite mit freier Sicht aus der Karosserie wird
## Ziel – Reizung wie nach einem Treffer, die Besatzung entscheidet danach selbst (Fenster oder aussteigen). Ein Klon in
## Polizeiuniform täuscht, solange der Wagen ihn nicht schon im Groll hat. Liefert den Agenten (oder null).
func _vehicle_hostile(u: Unit, node: Node3D):
	if not started or ended:
		return null
	var reach := maxf(float(u.def.get("alert", MissionData.VEHICLE_ALERT)), 0.0)
	if u.alarmed > 0.0:
		reach = maxf(reach, ALARM_SIGHT)
	if reach <= 0.0:
		return null
	var eyes := _vehicle_eyes(u, node)
	var best = null
	var best_d := reach
	for agent in _team_agents():
		if agent == null or not is_instance_valid(agent) or not agent.is_alive():
			continue
		var at: Vector3 = _presence(agent)
		# der nächste Kopf zählt für die Weite; sehen muss ihn irgendein Kopf am Fenster
		var d := INF
		for eye: Vector3 in eyes:
			d = minf(d, eye.distance_to(at))
		if d > best_d:
			continue
		if _fooled(u.person, agent) and not _vehicle_hunts(u, agent):
			continue
		var seen := false
		for eye: Vector3 in eyes:
			if eye.distance_to(at) <= reach and _clear_sight(eye, at + Vector3.UP * 0.3):
				seen = true
				break
		if not seen:
			continue
		best = agent
		best_d = d
	if best != null:
		_provoke_vehicle(u, best)
		u.person.alarmed = true   # -> ALARM der Mission (_update_alarm)
	return best


func _clear_sight(from: Vector3, to: Vector3) -> bool:
	if main == null or not is_instance_valid(main) or not main.is_inside_tree():
		return true
	var space: PhysicsDirectSpaceState3D = main.get_world_3d().direct_space_state
	_sight.from = from
	_sight.to = to
	_sight.collision_mask = Config.LAYER_BUILDINGS
	return space.intersect_ray(_sight).is_empty()


## Hat der Wagen diesen Agenten schon als Ziel oder im Groll?
func _vehicle_hunts(u: Unit, agent) -> bool:
	if u.vehicle_kind == MissionData.VEHICLE_FLYER:
		var grudge = u.vehicle.get("provoked")
		return grudge is Dictionary and (grudge as Dictionary).has(agent) or u.vehicle.get("target") == agent
	var npc = main.get("npc_combat")
	var node = u.vehicle.get("node")
	return npc != null and npc.has_method("hunts") and bool(npc.hunts(node, agent))


## Reizung gegen agent (VEHICLE_PROVOKE, im Takt erneuert): Flugstreife über ihr Feld provoked (police_drones zählt es herunter
## und wählt daraus in _think), Bodenwagen über npc_combat (provoke_vehicle, wenn es die Methode gibt – sonst der Groll seines
## CarGun-Eintrags wie nach einem Treffer, npc_combat._on_car_damaged). Der Wagen wird geweckt: ruhende rechnet npc_combat nicht.
func _provoke_vehicle(u: Unit, agent) -> void:
	var v = u.vehicle
	if u.vehicle_kind == MissionData.VEHICLE_FLYER:
		var grudge = v.get("provoked")
		if grudge is Dictionary:
			if not (grudge as Dictionary).has(agent):
				v.set("think", 0.0)
			(grudge as Dictionary)[agent] = VEHICLE_PROVOKE
		return
	var traffic = main.get("traffic")
	if traffic != null and traffic.has_method("wake_car"):
		traffic.wake_car(v, VEHICLE_PROVOKE + 2.0)
	var npc = main.get("npc_combat")
	if npc == null:
		return
	if npc.has_method("provoke_vehicle"):
		npc.call("provoke_vehicle", v, agent, VEHICLE_PROVOKE)
		return
	var guns = npc.get("_cars")
	if guns is Dictionary and (guns as Dictionary).has(v):
		var gun = (guns as Dictionary)[v]
		var grudge = gun.get("provoked") if gun != null else null
		if grudge is Dictionary:
			if not (grudge as Dictionary).has(agent):
				gun.set("think", 0.0)
			(grudge as Dictionary)[agent] = VEHICLE_PROVOKE


## Ausgestiegene eines FEINDLICHEN Fahrzeugs tragen die Seite der Mission (mission_team, mission_hostile = Alarmweite): Sie
## jagen den Trupp wie die Feinde der Mission und beschießen deren Leute nicht. Gefunden über crew_of (instance_id des Wagens)
## unter den wachen Passanten – nur solange jemand draußen ist.
func _tag_crew(u: Unit) -> void:
	var crews = _police_crews()
	if crews == null or not crews.has_method("crew_out") or int(crews.crew_out(u.vehicle)) <= 0:
		return
	var vid: int = (u.vehicle as Object).get_instance_id()
	var alert := maxf(float(u.def.get("alert", MissionData.VEHICLE_ALERT)), ALARM_SIGHT if u.alarmed > 0.0 else 0.0)
	for p in main.crowd.awake:
		if p == null or not is_instance_valid(p) or not p.has_meta("crew_of") or int(p.get_meta("crew_of")) != vid:
			continue
		if not p.has_meta("mission_team"):
			p.set_meta("mission_team", MissionData.TEAM_HOSTILE)
		p.set_meta("mission_hostile", alert if alert > 0.0 else MissionData.VEHICLE_ALERT)


## RESPOND (Kopf): zum nächsten Agenten. Bodenwagen fahren hin und bestellen die Besatzung ("fight" feindlich – mit dem Agenten
## als Ziel –, sonst "scene"); die Flugstreife wird umgelenkt, neutral landet eine Streife dort.
func _respond(u: Unit, node: Node3D, hostile: bool) -> void:
	var agent = _nearest_agent(node.global_position)
	if agent == null:
		return
	u.responded = true
	u.redrive = VEHICLE_REDRIVE
	var goal: Vector3 = agent.global_position
	u.resp_goal = goal
	if u.vehicle_kind == MissionData.VEHICLE_FLYER:
		var drones = main.get("police_drones")
		if drones == null:
			return
		var reach := _flat(node.global_position, goal) + VEHICLE_FLY_REACH
		if drones.has_method("divert_to"):
			drones.divert_to(goal, reach)
		if hostile:
			_provoke_vehicle(u, agent)
		elif not u.land_asked and drones.has_method("request_landing"):
			u.land_asked = true   # eine Landung je Fahrzeug – das Nachführen lenkt nur noch um
			drones.request_landing(goal, reach)
		return
	_drive_vehicle(u, goal)
	var crews = _police_crews()
	if crews != null and crews.has_method("dispatch"):
		if hostile:
			node.set_meta("crew_target", agent)   # P1 liest es als Ziel-Rückfall
		crews.dispatch(u.vehicle, goal, "fight" if hostile else "scene", -1, agent if hostile else null)


## Unterwegs: Ziel nachführen, solange niemand draußen ist und der Agent weitergezogen ist. FEINDLICH: Jagd, solange es
## feindlich ist (fährt dem Trupp nach, sobald die Besatzung wieder drin ist). NEUTRAL: nur auf der Anfahrt (Auftrag offen) –
## danach ist es ein Einsatz der Stadtpolizei, kein Hinterherfahren durch die ganze Stadt.
func _respond_follow(u: Unit, node: Node3D, hostile: bool, step: float) -> void:
	u.redrive -= step
	if u.redrive > 0.0:
		return
	u.redrive = VEHICLE_REDRIVE
	var crews = _police_crews()
	var info: Dictionary = crews.crew_info(u.vehicle) if crews != null and crews.has_method("crew_info") else {}
	if int(info.get("out", 0)) > 0:
		return
	if not hostile and not bool(info.get("job", false)):
		return
	var agent = _nearest_agent(node.global_position)
	if agent == null or (u.resp_goal.is_finite() and _flat(agent.global_position, u.resp_goal) < VEHICLE_REDRIVE_MOVE):
		return
	u.responded = false   # beim nächsten Takt neu losfahren (_respond)


## Bodenwagen losfahren lassen: abgestellt -> einfädeln, mit Besatzung an den Bordstein (crew_stop), Route zum Ziel,
## Blaulicht. Kein Weg: wieder abstellen (die Besatzung steigt dann am Platz aus, falls bestellt).
func _drive_vehicle(u: Unit, goal: Vector3) -> bool:
	var traffic = main.get("traffic")
	var v = u.vehicle
	if traffic == null or not traffic.has_method("drive_to"):
		return false
	var was_parked := bool(v.get("parked"))
	if was_parked:
		traffic.set_parked(v, false)
	if "crew_stop" in v:
		v.set("crew_stop", true)
	if not bool(traffic.drive_to(v, goal, true)):
		if was_parked:
			traffic.set_parked(v, true)
		return false
	traffic.wake_car(v, 30.0)
	traffic.set_duty(v, 30.0)
	return true


## MOVE eines Bodenwagens: zur Zone fahren und am Bordstein halten (die Besatzung bleibt drin). Flugstreife: nichts.
func _move_vehicle(u: Unit, goal: Vector3) -> void:
	if not u.spawned or not _alive(u.person) or u.vehicle_kind == MissionData.VEHICLE_FLYER:
		return
	if _drive_vehicle(u, goal):
		u.drive_goal = goal
		u.behavior = MissionData.VEHICLE_PARKED   # danach steht er dort (kein RESPOND von der alten Stelle aus)


func _move_arrival(u: Unit) -> void:
	var v = u.vehicle
	if bool(v.get("at_curb")) or (bool(v.get("arrived")) and absf(float(v.get("speed"))) < 0.3):
		u.post = u.drive_goal
		u.drive_goal = Vector3.INF


## KILL: zerstören – ohne Täter (keine Fahndung: den letzten Angreifer vergessen). Die Besatzung an Bord stirbt (car_destroying ->
## police_crews.kill_inside bzw. police_drones._crash), wer draußen ist, überlebt.
func _destroy_vehicle(u: Unit) -> void:
	var node := _vehicle_node(u)
	if node == null:
		return
	if node.has_meta("last_attacker"):
		node.remove_meta("last_attacker")
	if u.vehicle_kind == MissionData.VEHICLE_FLYER:
		var drones = main.get("police_drones")
		if drones != null and drones.has_method("damage"):
			drones.damage(u.vehicle, float(u.vehicle.get("health")) + 1.0, node.global_position, Vector3.DOWN, null)
		return
	var traffic = main.get("traffic")
	if traffic != null and traffic.has_method("destroy_car"):
		traffic.destroy_car(u.vehicle)


## REMOVE: Wagen weg, ohne Tote. Besatzung vergessen (Versteckte frei, Draußen = Waisen) und als leer anmelden – dann findet
## car_destroying (seize) niemanden mehr an Bord. Bodenwagen: aus dem Verkehr nehmen (seize) und den Knoten freigeben;
## Flugstreife: police_drones entfernt sie (wie eine abgeflogene leere Streife). false = ging nicht (bleibt stehen).
func _remove_vehicle(u: Unit) -> bool:
	var v = u.vehicle
	var crews = _police_crews()
	if crews != null and crews.has_method("forget"):
		crews.forget(v)
		if crews.has_method("register"):
			crews.register(v, u.vehicle_kind, 0)
	if u.vehicle_kind == MissionData.VEHICLE_FLYER:
		var drones = main.get("police_drones")
		if drones == null or not (drones.has_method("despawn") or drones.has_method("_despawn")):
			push_warning("Mission: Flugstreife %s kann nicht entfernt werden" % u.id)
			return false
		drones.call("despawn" if drones.has_method("despawn") else "_despawn", v)
	else:
		var traffic = main.get("traffic")
		if traffic == null or not traffic.has_method("seize") or not bool(traffic.seize(v)):
			push_warning("Mission: Fahrzeug %s kann nicht entfernt werden (besetzt?)" % u.id)
			return false
		var node = v.get("node")
		if node is Node and is_instance_valid(node):
			(node as Node).queue_free()
	_vehicles.erase(u)
	if is_instance_valid(u.person):
		u.person.queue_free()
	return true


## ZUTRITT (Editor: BUILDING ACCESS) einer gesetzten Figur auf node übertragen (Meta "building_access"): Mitte der
## Grundfläche je Haus -> Eintrag der Stadt. Freie Karte (Format 2): {"house": ID, "at": [x, z]} – die ID zuerst, denn ein
## Haus, das mit seiner Straße gewandert ist, steht nicht mehr am gespeicherten Punkt; der Punkt ist nur der Rückfall.
## Auch für die Vorlage eines START-KLONS (der Agent erbt den Zutritt über wear_clone).
func _grant_access(node: Node, def: Dictionary) -> void:
	for anchor: Variant in (def.get("access", []) if def.get("access") is Array else []):
		var house = null
		if anchor is Dictionary:
			house = _access_house(anchor)
		elif anchor is Array and (anchor as Array).size() >= 2:
			house = main.interiors.building_at(Vector3(float(anchor[0]), 0.0, float(anchor[1])))
		if house != null:
			main.interiors.grant_access(node, house)


## Gebäudeeintrag eines Zutritts im Format 2 ({"house": ID, "at": [x, z]}): erst über die Haus-ID (Eintrag, dessen
## Gebäude HouseBuilder als "Building_H<ID>" angelegt hat – FreeformRuntime.house_id_of), dann über den Punkt.
## null, wenn beides nichts findet (Haus gelöscht oder eingestürzt).
func _access_house(anchor: Dictionary):
	var id := str(anchor.get("house", ""))
	if id != "":
		for entry in main.interiors.entries:
			if entry.body != null and is_instance_valid(entry.body) and FreeformRuntime.house_id_of(entry) == id:
				return entry
	var at: Variant = anchor.get("at")
	if at is Array and (at as Array).size() >= 2:
		return main.interiors.building_at(Vector3(float(at[0]), 0.0, float(at[1])))
	return null


## Verhalten aus der Datei übernehmen. Streifen-Wegpunkte im Freien werden einmal auf die Stadt-Navigation
## eingerastet; auf Etagen bleiben sie, wie sie sind (move_to rastet dort selbst auf der Etagenkarte ein).
func _setup_behavior(u: Unit, where: Dictionary) -> void:
	var person = u.person
	u.behavior = str(u.def.get("behavior", MissionData.BEHAVIOR_GUARD))
	match u.behavior:
		MissionData.BEHAVIOR_PATROL:
			var patrol: Dictionary = u.def.get("patrol", {})
			u.mode = str(patrol.get("mode", MissionData.PATROL_LOOP))
			u.run = bool(patrol.get("run", false))
			for point: Dictionary in patrol.get("points", []):
				var at := MissionData.v3(point.get("pos"))
				if where.is_empty():
					if Terrain.active:
						at.y = maxf(at.y, Terrain.ground_at(at.x, at.z))   # nicht im Hang einrasten
					var snapped: Vector3 = main.navigation.closest_point(at)
					if snapped != Vector3.ZERO and _flat(snapped, at) <= SNAP_REACH:
						at = Vector3(snapped.x, at.y, snapped.z)
				u.points.append(at)
				u.waits.append(maxf(float(point.get("wait", 0.0)), 0.0))
			if u.points.is_empty():
				u.behavior = MissionData.BEHAVIOR_GUARD
		MissionData.BEHAVIOR_WANDER:
			pass   # eigener Takt (_wander), die Figur bleibt gesteuert
		_:
			u.behavior = MissionData.BEHAVIOR_GUARD


## Trittfläche unter einem Posten (wie lookouts._add_shape): LAYER_RAILING hält Figuren, aber keine Kugeln und
## keine Blicke. Hängt am Gebäude darunter (versinkt beim Einsturz mit), sonst an der Mission.
func _add_footing(at: Vector3) -> void:
	var body := StaticBody3D.new()
	body.name = "MissionFooting"
	body.collision_layer = Config.LAYER_RAILING
	body.collision_mask = 0
	var box := BoxShape3D.new()
	box.size = FOOTING
	var shape := CollisionShape3D.new()
	shape.shape = box
	shape.position = Vector3(0.0, -FOOTING.y / 2.0, 0.0)
	body.add_child(shape)
	var parent: Node = self
	var space: PhysicsDirectSpaceState3D = main.get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.5, at + Vector3.DOWN * 3.0,
		Config.LAYER_BUILDINGS)
	var hit := space.intersect_ray(query)
	if not hit.is_empty() and hit["collider"] is Node3D:
		parent = hit["collider"]
	parent.add_child(body)
	body.global_position = at


## Knoten einer Figur der Mission (Zwischensequenz: "follow") – null, solange sie nicht da oder schon weg ist.
func unit_node(id: String) -> Node3D:
	var u: Unit = units.get(id)
	if u == null or not u.spawned or not is_instance_valid(u.person):
		return null
	return u.person


static func _alive(person) -> bool:
	return person != null and is_instance_valid(person) and not person.is_dead


## Wird die Figur gerade von etwas anderem geführt? Gefecht, Flucht, Bekehrung, Psycho, Kontrolle, Hocke –
## dann lässt das Verhalten sie in Ruhe und setzt den Laufbefehl danach neu.
## inspecting: sieht gerade nach einer Leiche (bystanders._start_inspection, Nutzer 2026-10-11: „Auch Missions wachen sollen
## Leichen begutachten“) – so lange führt die Mission sie nicht; danach (interrupted) geht sie sofort zurück auf den Posten.
## JAGD+LEBEN (2026-11-24), K8: ignore_combat = das Gefecht (in_combat) zählt nicht – der WaveDirector entscheidet selbst, wann
## npc_combat führt (Ziel auf derselben Etage) und wann er (Tür, Aufzug). Vorgabe false: Story und alle anderen Aufrufer wie bisher.
static func _busy(p, ignore_combat := false) -> bool:
	return (p.in_combat and not ignore_combat) or p.panic_time > 0.0 or p.is_down or p.convert_time > 0.0 or p.psycho_time > 0.0 \
		or p.displaced or p.hands_up or p.run_dir != Vector3.ZERO or p.place_down > 0.0 or p.has_meta("inspecting") \
		or p.has_meta("sweep_scanning") or BreakRoles.on_break(p)


func _drive_units(step: float) -> void:
	for u: Unit in units.values():
		if _machine(u):
			continue   # führt sich selbst (spiders.gd, _drive_vehicles) – und _busy läse Fußgängerfelder, die ihr Knoten nicht hat
		if not u.spawned or not _alive(u.person):
			continue
		var p = u.person
		if p.persuaded_by != null:
			if not u.persuaded:
				_release(u)
			continue
		if _busy(p):
			u.interrupted = true
			# Ein Scan beim Absuchen (sweep_scans) zählt zur Suchzeit – sonst verlängerte jeder Scan, auch ein
			# abgebrochener, das Absuchen um seine ganze Dauer (Anlauf bis 12 s + Laser)
			if u.sweep_left > 0.0 and p.has_meta("sweep_scanning"):
				u.sweep_left = maxf(u.sweep_left - step, 0.0)
			continue
		if u.alarmed > 0.0:
			_hunt(u, step)
			continue
		if u.sweep_left > 0.0:
			_sweep(u, step)
			continue
		if not _marches.is_empty() and _marching(p):
			_march_repath(u, step)   # läuft mit ihrer Marschgruppe: Ziel und Tempo gibt die Kolonne vor (siehe _move)
			continue
		# AUFTRAG (unit_orders.gd): erst hier – alles darüber hält ihn an, danach geht er am selben Schritt weiter
		if orders != null and orders.drive(u, step):
			continue
		match u.behavior:
			MissionData.BEHAVIOR_GUARD:
				_guard(u, step)
			MissionData.BEHAVIOR_PATROL:
				_patrol(u, step)
			MissionData.BEHAVIOR_WANDER:
				_wander(u, step)


## Bekehrt: gehört jetzt dem Spieler (followers.gd führt ihn). Alle Merkmale der Mission weg – sonst hielte das
## Gefolge ihn weiter für einen Gegner und npc_combat für einen Kameraden der Feinde.
func _release(u: Unit) -> void:
	if orders != null:
		orders.unit_lost(u)   # Auftrag vorbei, ein getragener Koffer fällt
	_leave_march(u)
	u.persuaded = true
	u.alarmed = 0.0
	var p = u.person
	for key: String in ["mission_hostile", "mission_team", "faction_hq", "lookout", "garrison"]:
		if p.has_meta(key):
			p.remove_meta(key)
	p.post_sway = false
	if u.stationary:
		p.hold_still = false
	objectives_changed.emit()


func _guard(u: Unit, step: float) -> void:
	var p = u.person
	if u.stationary or _flat(p.global_position, u.post) <= GUARD_SLACK:
		if u.run:
			u.run = false
			p.speed_factor = 1.0
		u.interrupted = false
		p.facing_override = true
		p.post_sway = true   # Wache schwenkt um ihre Blickrichtung (walker.post_turn)
		p.face_point = u.post + u.facing * 8.0
		return
	u.repath -= step
	if u.interrupted or u.repath <= 0.0:
		u.interrupted = false
		u.repath = REPATH
		p.controlled = true
		p.facing_override = false
		p.post_sway = false
		p.speed_factor = RUN_FACTOR if u.run else 1.0
		p.move_to(u.post)


func _patrol(u: Unit, step: float) -> void:
	var p = u.person
	if u.done:
		_guard(u, step)
		return
	var target: Vector3 = u.points[u.index]
	if u.wait_left >= 0.0:
		u.wait_left -= step
		if u.wait_left < 0.0:
			_advance(u)
			u.interrupted = true   # sofort zum nächsten Punkt losschicken
		return
	if _flat(p.global_position, target) <= WAYPOINT_REACH:
		u.wait_left = u.waits[u.index]
		p.move_to(p.global_position)
		return
	u.repath -= step
	if u.interrupted or u.repath <= 0.0:
		u.interrupted = false
		u.repath = REPATH
		p.facing_override = false
		p.speed_factor = RUN_FACTOR if u.run else 1.0
		p.move_to(target)


## SCHLENDERN: ein paar Schritte zu einem Punkt in WANDER_RADIUS um den Platz, dort 2,5 bis 8 s stehen, weiter.
## Draußen nur auf Gehwege (closest_point + is_walkway, alle paar Sekunden je Figur – nicht je Bild).
func _wander(u: Unit, step: float) -> void:
	var p = u.person
	if u.interrupted:
		u.interrupted = false
		u.wait_left = 0.0   # nach Gefecht oder Flucht gleich wieder los, zurück in die Gegend um den Platz
	if not p.nav_agent.is_navigation_finished():
		u.repath += step   # hier: Laufzeit des aktuellen Wegs – wer 12 s nicht ankommt, sucht sich ein neues Ziel
		if u.repath < 12.0:
			return
		u.wait_left = 0.0
	u.repath = 0.0
	if u.wait_left < 0.0:
		u.wait_left = randf_range(2.5, 8.0)   # gerade angekommen: eine Weile stehen
		return
	u.wait_left -= step
	if u.wait_left > 0.0:
		return
	var angle := randf() * TAU
	var goal := u.post + Vector3(cos(angle), 0.0, sin(angle)) * (sqrt(randf()) * WANDER_RADIUS)
	if not u.indoors and Terrain.active:
		goal.y += Terrain.ground_at(goal.x, goal.z) - Terrain.ground_at(u.post.x, u.post.z)   # am Hang mitsteigen
	if not u.indoors:
		var snapped: Vector3 = main.navigation.closest_point(goal)
		if snapped == Vector3.ZERO or not main.navigation.is_walkway(snapped):
			return   # Fahrbahn oder Hauswand – im nächsten Takt ein anderer Punkt
		goal = snapped
	u.wait_left = -1.0
	p.facing_override = false
	p.speed_factor = 1.0
	p.move_to(goal)


## Nächster Wegpunkt nach der Art der Streife. "once" bleibt am letzten Punkt stehen und schaut in Laufrichtung.
func _advance(u: Unit) -> void:
	var count := u.points.size()
	var previous: Vector3 = u.points[u.index]
	u.wait_left = -1.0
	if count <= 1:
		u.done = true
	else:
		match u.mode:
			MissionData.PATROL_PINGPONG:
				if u.index + u.step >= count or u.index + u.step < 0:
					u.step = -u.step
				u.index += u.step
			MissionData.PATROL_ONCE:
				if u.index + 1 >= count:
					u.done = true
				else:
					u.index += 1
			_:
				u.index = (u.index + 1) % count
	if u.done:
		u.post = previous
		var before: Vector3 = u.points[maxi(count - 2, 0)]
		var along := Vector3(previous.x - before.x, 0.0, previous.z - before.z)
		if along.length() > 0.1:
			u.facing = along.normalized()
		u.run = false


## ALARM: zum nächsten Agenten laufen, bis npc_combat das Gefecht übernimmt (dann ist die Figur _busy). Oben in einem
## Haus oder auf einem Posten läuft niemand der Straße hinterher – dort bleibt es beim Angriffsbefehl.
## TÄUSCHUNG: Agenten im Körper SEINER Fraktion hält die Figur für einen der Ihren – sie jagt und reizt sie nicht. Sind alle
## Lebenden so getarnt, wartet sie (die Jagd läuft weiter ab, bricht aber nicht ab: fällt eine Tarnung, geht es los).
func _hunt(u: Unit, step: float) -> void:
	var p = u.person
	u.alarmed -= step
	var agent = _nearest_agent(p.global_position, p)
	if u.alarmed <= 0.0 or (agent == null and _nearest_agent(p.global_position) == null):
		u.alarmed = 0.0
		u.interrupted = true
		return
	if agent == null:
		return
	u.reprovoke -= step
	if u.reprovoke <= 0.0:
		u.reprovoke = ALARM_REPROVOKE
		if p.weapon_name != "":
			main.npc_combat.provoke(p, agent)
	if u.stationary:
		return
	var interiors = main.interiors
	if interiors.building_of(p) != interiors.building_of(agent) or interiors.floor_of(p) != interiors.floor_of(agent):
		return   # andere Etage, anderes Haus: der Weg ginge über einen Aufzug, den die Figur nicht kennt
	u.repath -= step
	if u.interrupted or u.repath <= 0.0:
		u.interrupted = false
		u.repath = REPATH
		p.controlled = true
		p.facing_override = false
		p.speed_factor = RUN_FACTOR
		p.move_to(agent.global_position)


## Nächster lebender Agent; mit watcher ohne die, die watcher für einen der Seinen hält (_fooled).
func _nearest_agent(from: Vector3, watcher = null):
	var best = null
	var best_d := INF
	for agent in _team_agents():
		if not agent.is_alive():
			continue
		if watcher != null and _fooled(watcher, agent):
			continue
		var d: float = agent.global_position.distance_squared_to(from)
		if d < best_d:
			best_d = d
			best = agent
	return best


## Hält person diesen Agenten für einen der Ihren? Getarnt als ihre Rolle oder ihre Fraktion (Config.FACTION_OF_ROLE) –
## außer sie hat ihn schon im Visier oder im Groll (npc_combat.hunts: wer beschossen wurde, sieht durch).
func _fooled(person, agent) -> bool:
	if float(agent.disguise_time) <= 0.0:
		return false
	var look := str(agent.clone_role)
	var role := str(person.get("role")) if person.get("role") != null else ""
	if look == "" or role == "":
		return false
	var side := str(Config.FACTION_OF_ROLE.get(role, ""))
	if look != role and (side == "" or str(Config.FACTION_OF_ROLE.get(look, "")) != side):
		return false
	var npc = main.get("npc_combat")
	if npc != null and npc.has_method("hunts") and bool(npc.hunts(person, agent)):
		return false
	return true


# ==============================================================================
#  WAFFEN UND MISSIONSGEGENSTÄNDE AM BODEN
# ==============================================================================

func _place_item(id: String) -> void:
	var item: Dictionary = items[id]
	var def: Dictionary = item["def"]
	var weapon := str(def.get("weapon", ""))
	var at := MissionData.v3(def.get("pos")) + Vector3.UP * 0.05
	# IN EINEM HAUS (der Koffer auf einer Etage der Zentrale): wie eine Figur auf die Etagen-Navigation einrasten (_floor_spot) –
	# die spart schwere Möbel aus. Der Editor zeigt keine Möbel; ohne das lag ein Koffer leicht unter einer Schreibtischplatte,
	# von oben verdeckt. Den Rest macht weapon_drops: fest + Etikett = genau hier, ohne Stadt-Navigation (_ground_exact).
	var where := _locate(at)
	if not where.is_empty():
		at = _floor_spot(where, at)
	if MissionData.is_cargo_item(def):
		# MISSIONSGEGENSTAND (Koffer): liegt fest wie eine Lagerwaffe, die Kennung reist als Etikett mit – daran findet
		# item_position ihn wieder, auch nachdem ihn ein Agent abgelegt hat oder mit ihm gefallen ist (neues Fundstück,
		# dasselbe Etikett). weapon_drops räumt ihn nie weg (Obergrenze, Müllabfuhr, Sog).
		item["drop"] = main.weapon_drops.place_cargo(weapon, at, id, true)
		return
	if not Weapons.WEAPONS.has(weapon):
		return
	# fixed: eingefroren, exakt auf dem Boden, nie verdrängt und nie von der Müllabfuhr geholt (weapon_drops.gd). Etikett
	# auch an der Waffe: am Boden findet find_tag sie (DELIVERED), und sie liegt genau wie ein Koffer an der Editor-Stelle
	item["drop"] = main.weapon_drops.place(weapon, at, -1, true, Vector3.ZERO, false, id)


## Aufgehoben – das gesetzte Fundstück oder eins mit seinem Etikett, das ein Agent zwischendurch abgelegt hat. Bei einer
## WAFFE merkt sich der Eintrag zusätzlich den Agenten: Rückfall für _carrier_of, falls weapon_drops.carrier_of fehlt.
func _on_drop_taken(agent, drop) -> void:
	var tag := _drop_tag(drop)
	for id: String in items:
		var item: Dictionary = items[id]
		if item["drop"] == drop or (tag != "" and tag == id):
			item["taken"] = true
			if not MissionData.is_cargo_item(item["def"]):
				item["carrier"] = agent
	_evaluate_soon()


## Etikett eines Fundstücks (weapon_drops.Drop.tag = Kennung aus items[]); "" = keins. Über get(): Ein Fundstück ohne
## das Feld gibt null statt eines Laufzeitfehlers.
static func _drop_tag(drop) -> String:
	if drop == null:
		return ""
	var tag: Variant = drop.get("tag")
	return tag if tag is String else ""


## WO IST DER GEGENSTAND? {"pos": Vector3, "carrier": Agent oder null} – {} = nirgends (noch nicht erschienen, entfernt,
## sein Träger ist gerade gefallen und das Inventar noch nicht heraus). Zuerst in der Hand eines LEBENDEN Agenten
## (_carrier_of), dann am Boden (_lying_drop). Öffentlich: auch für Leser außerhalb (HUD, Minikarte).
func item_position(id: String) -> Dictionary:
	if not items.has(id) or main == null or not is_instance_valid(main):
		return {}
	var carrier = _carrier_of(id)
	if carrier != null:
		# Ein toter Träger hält ihn noch bis spill (0,5-s-Takt von weapon_drops) – so lange zählt er nirgends, nicht
		# als "in der Zone", nur weil die Leiche dort liegt
		var alive: bool = carrier.is_alive() if carrier.has_method("is_alive") else _alive(carrier)   # Figur (Auftrag) statt Agent
		if alive:
			return {"pos": carrier.global_position, "carrier": carrier}
		return {}
	var drop = _lying_drop(id)
	if drop != null:
		return {"pos": drop.position, "carrier": null}
	return {}


## Agent, der den Gegenstand gerade trägt (auch ein gerade Gefallener), sonst null. weapon_drops.carrier_of kennt beides:
## Koffer (agent.cargo) und Waffen mit Etikett (am Träger gemerkt). Fehlt die Funktion, sucht der Runner selbst: Koffer
## über agent.has_cargo_tag, eine Waffe über den Agenten, der sie aufhob (_on_drop_taken), solange er sie noch trägt.
func _carrier_of(id: String):
	if net_puppet:
		return _net_carrier(id)   # Multiplayer Stufe 4 (2026-11-18): beim Mitspieler meldet der Host den Träger (obj.carriers)
	if orders != null:
		var npc = orders.carrier_of(id)   # Koffer in der Hand einer Figur mit Auftrag (unit_orders.gd)
		if npc != null:
			return npc
	var manager = main.weapon_drops
	if manager != null and manager.has_method("carrier_of"):
		var found = manager.carrier_of(id)
		return found if found != null and is_instance_valid(found) else null
	var item: Dictionary = items[id]
	if MissionData.is_cargo_item(item["def"]):
		if main.squad != null:
			for agent in _team_agents():
				if agent != null and is_instance_valid(agent) and agent.has_method("has_cargo_tag") \
						and bool(agent.has_cargo_tag(id)):
					return agent
		return null
	var carrier = item.get("carrier")
	if carrier != null and is_instance_valid(carrier) and carrier.has_method("carries") \
			and bool(carrier.carries(str(item["def"].get("weapon", "")))):
		return carrier
	return null


## Das Fundstück am Boden mit dieser Kennung: zuerst über das Etikett (weapon_drops.find_tag – auch ein abgelegtes oder
## mit dem Träger gefallenes), sonst das zuletzt gesetzte, solange es noch in der Liste liegt. null = keins.
func _lying_drop(id: String):
	var manager = main.weapon_drops if main != null else null
	if manager == null or not items.has(id):
		return null
	if manager.has_method("find_tag"):
		var found = manager.find_tag(id)
		if found != null:
			return found
	var drop = items[id]["drop"]
	if drop != null and manager.drops.has(drop):
		return drop
	return null


## Liegt die Waffe nicht mehr da? (take() entfernt sie; eine feste Waffe verschwindet auf keinem anderen Weg.)
func _item_taken(id: String) -> bool:
	if net_puppet:
		return _net_taken.has(id)   # Multiplayer Stufe 4 (2026-11-18): beim Mitspieler meldet der Host, was aufgehoben ist (obj.taken)
	var item: Dictionary = items.get(id, {})
	if item.is_empty():
		return false
	if bool(item["taken"]):
		return true
	var drop = item["drop"]
	if drop != null and not main.weapon_drops.drops.has(drop):
		item["taken"] = true
	return bool(item["taken"])


## SPAWN einer Waffe (spawn "script", oder vorher per REMOVE weggenommen): Liegt sie in einem Haus, erst die Etage bauen
## und zwei Physikbilder warten wie bei einer Figur (_spawn_unit) – die Waffe fiele sonst durch den noch fehlenden Boden.
## Liegt sie schon da oder hat sie jemand aufgehoben, geschieht nichts. Ein MISSIONSGEGENSTAND erscheint, solange er
## nirgends ist – auch nach dem Aufheben, wenn ihn ein REMOVE weggenommen hat (Übergabe, dann neuer Auftrag); nie doppelt.
func _spawn_item(id: String, flash: bool) -> void:
	var item: Dictionary = items.get(id, {})
	if item.is_empty() or bool(item.get("spawning", false)):
		return
	if MissionData.is_cargo_item(item["def"]):
		if not item_position(id).is_empty() or _carrier_of(id) != null:
			return
	elif bool(item["taken"]):
		return
	var drop = item["drop"]
	if drop != null and main.weapon_drops.drops.has(drop):
		return
	var def: Dictionary = item["def"]
	if _ensure_level(MissionData.v3(def.get("pos")), int(def.get("level", 0))):
		item["spawning"] = true
		for i in 2:
			await get_tree().physics_frame
			if _gone:
				return
		item["spawning"] = false
	if ended:
		return
	_place_item(id)
	drop = item["drop"]
	if drop == null:
		return
	if flash:
		var at: Vector3 = drop.position
		_flash(at + Vector3.UP * 0.3)
	_refresh_markers()   # Ziel "Waffe holen": die Raute erscheint mit der Waffe


## REMOVE einer Waffe, die noch am Boden liegt. Der Verweis wird gelöscht, nicht als "aufgehoben" gezählt: Sonst hielte
## _item_taken die verschwundene Waffe für genommen, und TAKEN (Ziel "Waffe holen") wäre erfüllt.
func _remove_item(id: String, flash: bool) -> void:
	var item: Dictionary = items.get(id, {})
	if item.is_empty():
		return
	if MissionData.is_cargo_item(item["def"]):
		_remove_cargo(id, flash)
		return
	if bool(item["taken"]):
		return
	var drop = item["drop"]
	if drop == null or not main.weapon_drops.drops.has(drop):
		return
	var at: Vector3 = drop.position
	main.weapon_drops._remove(drop)   # wie take(): aus der Liste, Aufheb-Aufträge verworfen, Knoten weg
	item["drop"] = null
	if flash:
		_flash(at + Vector3.UP * 0.3)
	_refresh_markers()


## REMOVE eines MISSIONSGEGENSTANDS, wo er gerade ist: aus der Hand des Agenten (agent.remove_cargo_tag – die Übergabe am
## Ziel: abgeliefert, weg damit) oder vom Boden. TAKEN bleibt, wie es war: aufgehoben bleibt aufgehoben, ein nie
## aufgehobener zählt nicht als genommen (wie bei der Waffe oben). Danach ist er nirgends – DELIVERED wird falsch, SPAWN
## kann ihn wieder hinlegen.
func _remove_cargo(id: String, flash: bool) -> void:
	var item: Dictionary = items[id]
	var at := Vector3.ZERO
	var carrier = _carrier_of(id)   # auch ein gerade Gefallener – sonst fiele der Koffer gleich danach mit spill heraus
	if carrier != null:
		if orders != null and orders.carrier_of(id) == carrier:
			orders.remove_cargo(id)   # aus der Hand einer Figur mit Auftrag
		elif not carrier.has_method("remove_cargo_tag") or not bool(carrier.remove_cargo_tag(id)):
			return
		at = carrier.global_position + Vector3.UP * 0.6   # der Blitz an der Hand, nicht an den Füßen
	else:
		var drop = _lying_drop(id)
		if drop == null:
			return
		at = drop.position
		main.weapon_drops._remove(drop)   # wie bei der Waffe: aus der Liste, Aufheb-Aufträge verworfen, Knoten weg
	item["drop"] = null
	if flash:
		_flash(at + Vector3.UP * 0.3)
	_refresh_markers()
	_evaluate_soon()


# ==============================================================================
#  TAKT
# ==============================================================================

func _process(delta: float) -> void:
	if not _vehicles.is_empty():
		_follow_vehicles()   # auch vor begin(): Marken, Zwischensequenz „follow“ und Zonen sehen den Wagen, wo er ist
	if not started:
		return
	_update_markers()
	if ended:
		return
	clock += delta
	if not timers.is_empty():
		_count_down(delta)
	_behavior_tick -= delta
	if _behavior_tick <= 0.0:
		_behavior_tick = BEHAVIOR_TICK
		_drive_units(BEHAVIOR_TICK)
	if not _vehicles.is_empty():
		_vehicle_tick -= delta
		if _vehicle_tick <= 0.0:
			_vehicle_tick = VEHICLE_TICK
			_drive_vehicles(VEHICLE_TICK)
	_tick -= delta
	if _tick <= 0.0:
		_tick = TICK
		_evaluate()


func _evaluate_soon() -> void:
	_tick = minf(_tick, 0.0)


## COUNTDOWNS: laufen mit der Missionsuhr (_process steht in der Pause und nach dem Ende). Abgelaufen bleibt abgelaufen,
## bis eine TIMER-Aktion neu startet – und die Regeln prüfen gleich im nächsten Bild, nicht erst im nächsten Takt.
func _count_down(delta: float) -> void:
	for timer: Dictionary in timers.values():
		if not bool(timer["running"]):
			continue
		timer["left"] = float(timer["left"]) - delta
		if float(timer["left"]) <= 0.0:
			timer["left"] = 0.0
			timer["running"] = false
			timer["expired"] = true
			_evaluate_soon()
			if net_mode != "":
				_net_send_obj()   # Multiplayer Stufe 4 (2026-11-18): abgelaufen


func _evaluate() -> void:
	if ended:
		return
	_update_alarm()
	if cover != null:
		cover.update()   # DECKUNG: vor den Bedingungen, damit COVER BLOWN im selben Takt gilt
	if net_mode == "coop":
		_net_squads_lost()   # Multiplayer Stufe 4 (2026-11-18): ganzer Trupp eines Spielers gefallen – Banner nur bei ihm
	# NIEDERLAGE: eine Bedingung reicht. Aufgeflogen heißt auf dem Endschirm auch so.
	# Multiplayer Stufe 4 (2026-11-18): VERSUS ohne Niederlage und Ziele – das Ende macht MatchVersus (net_finish)
	# EIN REGELWERK (E-R) (2026-11-23), M12: Modusregel „fail_goals“ (ELIMINATION: keine Niederlage, keine Ziele)
	var fail_goals := Modes.allows(game_mode, "fail_goals")
	for cond: Dictionary in (data.get("fail", []) if fail_goals else []):
		if _check(cond):
			var blown := str(cond.get("if", "")) == MissionData.COND_COVER_BLOWN and not bool(cond.get("not", false))
			_end(false, "COVER BLOWN" if blown else "MISSION FAILED")
			return
	# ZIELE der Reihe nach (mehrere in einem Takt, wenn sie zugleich erfüllt sind)
	var changed := false
	while current_goal < goals.size() and fail_goals:
		var goal: Dictionary = goals[current_goal]
		var def: Dictionary = goal["def"]
		if not _check_all(def.get("when", []), str(def.get("mode", MissionData.MODE_ALL))):
			break
		goal["done"] = true
		current_goal += 1
		changed = true
		main.hud.notoriety_banner.post_for(null, "OBJECTIVE COMPLETE", COL_OBJECTIVE)   # Multiplayer Stufe 3: Weltmeldung an alle
		if current_goal < goals.size():
			banner_posted.emit("NEW OBJECTIVE: " + MissionData.objective_text(goals[current_goal]["def"], data))
	var completed := false
	var previous_progress := _goal_progress
	_goal_progress = _current_progress()
	var guides := _active_guides()
	var guides_changed := guides != _guide_rules
	if changed or guides_changed:
		_guide_rules = guides
		_refresh_markers()
	if changed or _goal_progress != previous_progress or guides_changed:
		objectives_changed.emit()
	if changed and current_goal >= goals.size():
		_win_pending = true
		completed = true
	# Welche Regeln liefen schon VOR dem Abschluss? Nur die danach gestarteten halten den Sieg auf.
	var before: Array[Dictionary] = []
	if completed:
		for state: Dictionary in _rules:
			if bool(state["running"]):
				before.append(state)
	# REGELN
	for state: Dictionary in _rules:
		var rule: Dictionary = state["def"]
		if not bool(state["enabled"]) or (bool(rule.get("once", true)) and bool(state["fired"])) \
				or bool(state["running"]):
			continue
		var now := _check_all(rule.get("when", []), str(rule.get("mode", MissionData.MODE_ALL)))
		var edge: bool = now and not bool(state["was"])
		state["was"] = now
		if edge:
			state["fired"] = true
			_run_rule(state)
		if ended:
			return
	if completed:
		for state: Dictionary in _rules:
			if bool(state["running"]) and not before.has(state):
				_win_rules.append(state)
	if _win_pending and not ended and not cutscenes.playing and not _outro_running():
		_end(true, "MISSION COMPLETE")


func _outro_running() -> bool:
	for state: Dictionary in _win_rules:
		if bool(state["running"]):
			return true
	return false


## Feindliche Figur greift den Trupp an -> Alarm (bleibt gesetzt).
func _update_alarm() -> void:
	if alarm_raised:
		return
	for u: Unit in units.values():
		if u.team != MissionData.TEAM_HOSTILE or not u.spawned or not _alive(u.person):
			continue
		if _machine(u):
			# npc_combat kennt die Spinne nicht (attacks_squad liefe ins Leere) – sie meldet selbst, dass sie das Feuer
			# auf den Trupp eröffnet hat (spider_body.alarmed); ein Fahrzeug über VehicleBody.alarmed (_vehicle_hostile)
			if bool(u.person.alarmed):
				alarm_raised = true
				return
			continue
		if main.npc_combat.attacks_squad(u.person):
			alarm_raised = true
			return


# ==============================================================================
#  BEDINGUNGEN
# ==============================================================================

func _check_all(conditions: Array, mode: String) -> bool:
	if conditions.is_empty():
		return false   # keine Bedingung = nie (ein halb fertiges Ziel im Editor soll nicht sofort erfüllt sein)
	var any := mode == MissionData.MODE_ANY
	for cond: Dictionary in conditions:
		var ok := _check(cond)
		if any and ok:
			return true
		if not any and not ok:
			return false
	return not any


func _check(cond: Dictionary) -> bool:
	var truth := false
	match str(cond.get("if", "")):
		MissionData.COND_START:
			truth = _first_pass
		MissionData.COND_TIME:
			truth = clock >= float(cond.get("seconds", 0.0))
		MissionData.COND_DEAD:
			var u: Unit = units.get(str(cond.get("unit", "")))
			# Per Auftrag LEAVE gegangen: "weg", nicht tot (unit_orders.has_left)
			truth = u != null and u.spawned and not _alive(u.person) and not (orders != null and orders.has_left(u.id))
		MissionData.COND_ALL_DEAD:
			truth = _all_hostiles_down()
		MissionData.COND_IN_ZONE:
			truth = _who_in_zone(str(cond.get("who", MissionData.WHO_ANY_AGENT)), str(cond.get("zone", "")))
		MissionData.COND_PERSUADED:
			var u: Unit = units.get(str(cond.get("unit", "")))
			if u != null and u.spawned and not u.persuaded and _alive(u.person) and u.person.persuaded_by != null:
				_release(u)
			truth = u != null and u.persuaded
		MissionData.COND_TAKEN:
			truth = _item_taken(str(cond.get("item", "")))
		MissionData.COND_DELIVERED:
			truth = _delivered(str(cond.get("item", "")), str(cond.get("zone", "")))
		MissionData.COND_FLAG:
			truth = flags.has(str(cond.get("flag", "")))
		MissionData.COND_OBJECTIVE:
			truth = _goal_done(str(cond.get("objective", "")))
		MissionData.COND_AGENTS_DEAD:
			truth = true
			for agent in _team_agents():
				if agent.is_alive():
					truth = false
					break
		MissionData.COND_ALARM:
			truth = alarm_raised
		MissionData.COND_TOUCHED:
			truth = _touching(str(cond.get("who", MissionData.WHO_ANY_AGENT)), str(cond.get("object", "")),
				maxf(float(cond.get("reach", 1.5)), 0.0))
		MissionData.COND_DESTROYED:
			var id := str(cond.get("object", ""))
			var destroyed: bool = objects.is_destroyed(id)
			truth = _latch("destroyed:" + id, destroyed)
		MissionData.COND_DAMAGED:
			# percent <= 0: überhaupt getroffen; sonst ab diesem Schaden. Der Schlüssel trägt die Schwelle – zwei
			# Bedingungen auf dasselbe Objekt (getroffen / halb kaputt) rasten getrennt ein.
			var id := str(cond.get("object", ""))
			var percent := float(cond.get("percent", 0.0))
			var ratio: float = objects.damage_ratio(id)
			var hit := ratio > 0.0 if percent <= 0.0 else ratio >= percent / 100.0
			truth = _latch("damaged:%s:%s" % [id, percent], hit)
		MissionData.COND_COUNTER:
			truth = _compare(float(counters.get(str(cond.get("counter", "")), 0.0)),
				str(cond.get("op", MissionData.OP_AT_LEAST)), float(cond.get("value", 1.0)))
		MissionData.COND_TIMER:
			var timer: Dictionary = timers.get(str(cond.get("timer", "")), {})
			truth = bool(timer.get("expired", false))
		MissionData.COND_HEALTH:
			var limit := float(cond.get("percent", 50.0)) / 100.0
			truth = _who_matches(str(cond.get("who", MissionData.WHO_ANY_AGENT)),
				func(node) -> bool: return _health_ratio(node) <= limit)
		MissionData.COND_COVER_BLOWN:
			truth = cover != null and cover.blown(str(cond.get("who", MissionData.WHO_ANY_AGENT)), str(cond.get("by", "any")))
		MissionData.COND_HQ_DOWN:
			truth = _hq_down(str(cond.get("faction", MissionData.HQ_ANY)), str(cond.get("what", MissionData.HQ_SUPPLY_CUT)))
		UnitOrders.COND_DONE:
			truth = orders != null and orders.is_done(str(cond.get("unit", "")), str(cond.get("orders", "A")))
		UnitOrders.COND_STEP:
			truth = orders != null and orders.step_done(str(cond.get("unit", "")), str(cond.get("orders", "A")),
				int(cond.get("step", 1)))
		MissionData.COND_BODY_FOUND:
			var whose := str(cond.get("unit", ""))
			truth = not _found_bodies.is_empty() if whose == "" else _found_bodies.has(whose)
		MissionData.COND_BOMB_ARMED:
			var bombs = _remote_bombs()
			truth = bombs != null and bool(bombs.mission_armed(str(cond.get("unit", ""))))
		_:
			return false   # unbekannte Art: immer falsch, auch mit NOT (siehe Kopf)
	return truth != bool(cond.get("not", false))


## FACTION HQ DOWN: eine Zentrale ("police" ...), irgendeine ("any") oder jede vorhandene ("all").
func _hq_down(faction: String, what: String) -> bool:
	var squads = _faction_squads()
	if squads == null:
		return false
	if faction != MissionData.HQ_ANY and faction != MissionData.HQ_ALL:
		return _hq_matches(squads.hq_state(faction), what)
	var seen := false
	for key: String in MissionData.HQ_FACTIONS:
		var state: Dictionary = squads.hq_state(key)
		if not bool(state.get("exists", false)):
			continue
		seen = true
		var hit := _hq_matches(state, what)
		if hit and faction == MissionData.HQ_ANY:
			return true
		if not hit and faction == MissionData.HQ_ALL:
			return false
	return seen and faction == MissionData.HQ_ALL


static func _hq_matches(state: Dictionary, what: String) -> bool:
	if not bool(state.get("exists", false)):
		return false
	var radar := str(state.get("radar", ""))
	match what:
		MissionData.HQ_RADAR_DOWN:
			return radar == "hacked" or radar == "destroyed"
		MissionData.HQ_RADAR_HACKED:
			return radar == "hacked"
		MissionData.HQ_RADAR_DESTROYED:
			return radar == "destroyed"
		MissionData.HQ_DESTROYED:
			return bool(state.get("destroyed", false))
	return not bool(state.get("supplies", true))   # HQ_SUPPLY_CUT


func _faction_squads():
	if main == null or not is_instance_valid(main):
		return null
	var squads = main.get("faction_squads")
	if squads == null or not is_instance_valid(squads) or not squads.has_method("hq_state"):
		return null
	return squads


func _all_hostiles_down() -> bool:
	var seen := false
	for u: Unit in units.values():
		if u.team != MissionData.TEAM_HOSTILE:
			continue
		if u.spawning:
			return false
		if not u.spawned:
			continue
		seen = true
		if _alive(u.person) and not u.persuaded and u.person.persuaded_by == null:
			return false
	return seen


func _who_in_zone(who: String, zone_id: String) -> bool:
	var zone: Dictionary = zones.get(zone_id, {})
	if zone.is_empty():
		return false
	if who == MissionData.WHO_ANY_AGENT or who == MissionData.WHO_ALL_AGENTS:
		var living := 0
		var inside := 0
		for agent in _team_agents():
			if not agent.is_alive():
				continue
			living += 1
			if _in_zone(agent.global_position, zone):
				inside += 1
		if who == MissionData.WHO_ANY_AGENT:
			return inside > 0
		return living > 0 and inside == living
	var u: Unit = units.get(who)
	if u == null or not u.spawned or not _alive(u.person):
		return false
	# Spinne: ihr Knoten ist die Rumpfmitte (2,6 m über der Straße – mehr als ZONE_HEIGHT); es zählt der Bauch
	# (presence_point, ~1,7 m über Straße bzw. Dach), sonst löste eine Straßenzone für sie nie aus
	var at: Vector3 = u.person.presence_point() if _machine(u) else u.person.global_position
	return _in_zone(at, zone)


## ABGELIEFERT (Kopf): Der Gegenstand ist in der Zone – getragen von einem lebenden Agenten oder einer Figur mit Auftrag, die
## in ihr steht (deren Position), oder dort am Boden (die des Fundstücks). Dieselbe Zonenprüfung wie IN_ZONE.
func _delivered(item_id: String, zone_id: String) -> bool:
	var zone: Dictionary = zones.get(zone_id, {})
	if zone.is_empty():
		return false
	var where := item_position(item_id)
	if where.is_empty():
		return false
	# Auch in der Hand einer FIGUR mit Auftrag (unit_orders.gd) zählt, wo sie steht (Vorgabe 2026-10-13: DELIVERED folgt dem
	# Träger): „WHEN C45E DELIVERED TO ESCAPE → FAIL“ soll feuern, wenn der Kurier ihn hineinträgt – sonst bräuchte der
	# Designer dafür ein DROP oder FINISHED. Führt sein Weg durch die Zielzone des Spielers, zählt das auch – Sache der Route.
	return _in_zone(where["pos"], zone)


static func _in_zone(pos: Vector3, zone: Dictionary) -> bool:
	var center := MissionData.v3(zone.get("pos"))
	if _flat(pos, center) > float(zone.get("radius", 6.0)):
		return false
	var dy := pos.y - center.y
	if Terrain.active and _ground_zone(zone, center):
		# Zone am BODEN: Am Hang zählt die Höhe über dem Boden an der jeweiligen Stelle – ein Kreis von 12 m überspannt
		# bei 20 % Gefälle schon ±2,4 m, und die absolute Höhe ließe den Rand bergauf und bergab nie auslösen.
		# Liegt die Mitte (alte Datei, Gelände später gemalt) unter dem Boden, gilt sie als auf dem Boden.
		dy = (pos.y - Terrain.ground_at(pos.x, pos.z)) - maxf(center.y - Terrain.ground_at(center.x, center.z), 0.0)
	return absf(dy) <= ZONE_HEIGHT


## Liegt die Zone am Boden (keine Etage, Mitte höchstens ZONE_HEIGHT über dem Gelände)? Nur mit Gelände gefragt.
static func _ground_zone(zone: Dictionary, center: Vector3) -> bool:
	return int(zone.get("level", 0)) <= 0 and center.y - Terrain.ground_at(center.x, center.z) <= ZONE_HEIGHT


func _goal_done(id: String) -> bool:
	for goal: Dictionary in goals:
		if str(goal["def"].get("id", "")) == id:
			return bool(goal["done"])
	return false


## Eingerastete Bedingung: einmal wahr, immer wahr. Das Objekt selbst kann danach verschwinden (Trümmer geräumt, Knoten
## frei) – die Regel "Tor zerstört -> …" soll trotzdem nicht wieder falsch werden und beim nächsten Wechsel erneut feuern.
func _latch(key: String, now: bool) -> bool:
	if now:
		_latched[key] = true
	return _latched.has(key)


## COUNTER-Vergleich; eine unbekannte Art ist falsch (wie eine unbekannte Bedingung).
static func _compare(value: float, op: String, target: float) -> bool:
	match op:
		MissionData.OP_AT_LEAST:
			return value >= target
		MissionData.OP_AT_MOST:
			return value <= target
		MissionData.OP_EXACTLY:
			return is_equal_approx(value, target)
	return false


## Trifft test auf who zu? any_agent: auf einen lebenden Agenten; all_agents: auf alle lebenden (und es lebt noch einer);
## sonst auf die Figur mit dieser Kennung – erschienen und am Leben. test bekommt den Knoten (Agent, Figur, Spinne).
func _who_matches(who: String, test: Callable) -> bool:
	if who == MissionData.WHO_ANY_AGENT or who == MissionData.WHO_ALL_AGENTS:
		var living := 0
		var hits := 0
		for agent in _team_agents():
			if not agent.is_alive():
				continue
			living += 1
			if bool(test.call(agent)):
				if who == MissionData.WHO_ANY_AGENT:
					return true
				hits += 1
		return who == MissionData.WHO_ALL_AGENTS and living > 0 and hits == living
	var u: Unit = units.get(who)
	if u == null or not u.spawned or not _alive(u.person):
		return false
	return bool(test.call(u.person))


## TOUCHED: who steht bis reach Meter am Quader des Objekts (mission_objects.is_near: gedrehter Quader samt Höhenband;
## versteckt oder zerstört = nie).
func _touching(who: String, id: String, reach: float) -> bool:
	if not objects.has_object(id):
		return false
	return _who_matches(who, func(node) -> bool: return objects.is_near(id, _presence(node), reach))


## Wo jemand für Berührung "ist": Agent und Figur an den Füßen bzw. im Wagen am Wagen (walker.presence_point – der Körper
## eines Insassen steht unsichtbar auf der Straße darunter), die Spinne am Bauch (spider_body.presence_point; ihr Knoten
## ist die Rumpfmitte 2,6 m über der Straße).
static func _presence(node) -> Vector3:
	if node.has_method("presence_point"):
		var at: Vector3 = node.presence_point()
		return at
	var pos: Vector3 = node.global_position
	return pos


## Lebensanteil 0..1. Die Spinne führt ihre Punkte beim Verwalter (spider_body.spider: spiders.gd Spider), nicht am Knoten.
static func _health_ratio(node) -> float:
	var spider = node.get("spider")
	if spider != null:
		return float(spider.health) / maxf(float(spider.max_health), 1.0)
	return float(node.health) / maxf(float(node.max_health), 1.0)


# ==============================================================================
#  AKTIONEN
# ==============================================================================

## Die Aktionen einer Regel nacheinander. Wird die Regel unterwegs AUSGESCHALTET (_switch_rule: epoch zählt hoch), bricht
## der Lauf vor der nächsten Aktion ab und lässt "running" in Ruhe – das hat _switch_rule schon zurückgesetzt, und ein
## inzwischen neu gestarteter Lauf derselben Regel gehört nicht mehr diesem.
func _run_rule(state: Dictionary) -> void:
	state["running"] = true
	var epoch := int(state["epoch"])
	var rule: Dictionary = state["def"]
	for action: Dictionary in rule.get("do", []):
		if ended or _gone or int(state["epoch"]) != epoch:
			break
		await _do(action, state)
		if _gone:
			return
	if int(state["epoch"]) == epoch:
		state["running"] = false


## Eine Aktion. state = die Regel, die sie ausführt (RULE: sich selbst auszuschalten bricht den eigenen Lauf nicht ab).
## Blockierende Aktionen warten (await), alle anderen kehren sofort zurück; nie _evaluate() von hier (wir stecken in
## dessen Schleife über die Regeln), nur _evaluate_soon().
func _do(action: Dictionary, state: Dictionary = {}) -> void:
	match str(action.get("do", "")):
		MissionData.ACT_MESSAGE:
			post_message(str(action.get("text", "")))
		MissionData.ACT_CUTSCENE:
			var scene := MissionData.find(data, "cutscenes", str(action.get("cutscene", "")))
			if not scene.is_empty():
				if net_mode != "":
					_net_send(0, {"k": "cut", "id": str(action.get("cutscene", ""))})   # Multiplayer Stufe 4: auch beim Mitspieler
				await cutscenes.play(scene)
		MissionData.ACT_WAIT:
			var seconds := float(action.get("seconds", 0.0))
			if seconds > 0.0:
				await get_tree().create_timer(seconds, false).timeout   # pausiert mit dem Spiel
		MissionData.ACT_FLAG:
			flags[str(action.get("flag", ""))] = true
		MissionData.ACT_ALARM:
			_alarm(action.get("units", []))
		MissionData.ACT_SPAWN:
			if net_mode != "" and not _list(action, "objects").is_empty():
				_net_send(0, {"k": "act", "a": action})   # Versus 0.9 (E1) (2026-11-22), 6.5: Objekte auch beim Mitspieler
			var flash := str(action.get("effect", MissionData.EFFECT_NONE)) == MissionData.EFFECT_FLASH
			for id in _list(action, "units"):
				var u: Unit = units.get(str(id))
				if u != null:
					var was := u.spawned
					await _spawn_unit(u)
					if _gone:
						return
					if flash and not was and u.spawned and _alive(u.person):
						_flash(_presence(u.person) + Vector3.UP * (0.0 if _machine(u) else 1.0))
			for id in _list(action, "objects"):
				_show_object(str(id), true, flash)
			for id in _list(action, "items"):
				await _spawn_item(str(id), flash)
				if _gone:
					return
		MissionData.ACT_MOVE:
			_move(str(action.get("unit", "")), str(action.get("zone", "")), bool(action.get("run", false)))
		MissionData.ACT_WIN:
			_end(true, str(action.get("text", "MISSION COMPLETE")))
		MissionData.ACT_FAIL:
			_end(false, str(action.get("text", "MISSION FAILED")))
		MissionData.ACT_REMOVE:
			if net_mode != "" and not _list(action, "objects").is_empty():
				_net_send(0, {"k": "act", "a": action})   # Versus 0.9 (E1) (2026-11-22), 6.5: Objekte auch beim Mitspieler
			var flash := str(action.get("effect", MissionData.EFFECT_NONE)) == MissionData.EFFECT_FLASH
			for id in _list(action, "units"):
				_remove_unit(str(id), flash)
			for id in _list(action, "objects"):
				_show_object(str(id), false, flash)
			for id in _list(action, "items"):
				_remove_item(str(id), flash)
		MissionData.ACT_DESTROY:
			# mission_objects.destroy: mit dem eigenen Zerstörungsbild (Struktur, Prop); unzerstörbar = verschwindet nur
			for id in _list(action, "objects"):
				if objects.has_object(str(id)):
					objects.destroy(str(id))
		MissionData.ACT_MOVE_OBJECT:
			var id := str(action.get("object", ""))
			if not objects.has_object(id):
				return
			var easing := str(action.get("ease", MissionData.EASE_SMOOTH))
			if net_mode != "":
				_net_send(0, {"k": "act", "a": action})   # Versus 0.9 (E1) (2026-11-22), 6.5: das Tor fährt auch beim Mitspieler
			# 0 zurück = unmöglich (begehbar, zerstört, fehlt): dann wartet auch WAIT nicht
			var took: float = objects.move(id, MissionData.v3(action.get("offset")), float(action.get("turn", 0.0)),
				maxf(float(action.get("seconds", 2.0)), 0.0), easing, bool(action.get("back", false)))
			if bool(action.get("wait", false)) and took > 0.0:
				await get_tree().create_timer(took, false).timeout   # pausiert mit dem Spiel
		MissionData.ACT_SOUND:
			if net_mode != "":
				_net_send(0, {"k": "snd", "action": action})   # Multiplayer Stufe 4 (2026-11-18): Ton auch beim Mitspieler
			var length := _play_sound(action)
			if bool(action.get("wait", false)) and length > 0.0:
				await get_tree().create_timer(length, false).timeout
		MissionData.ACT_MUSIC:
			if net_mode != "":
				_net_send(0, {"k": "snd", "action": action})   # Multiplayer Stufe 4 (2026-11-18)
			audio.set_music(str(action.get("file", "")), maxf(float(action.get("fade", 1.5)), 0.0),
				bool(action.get("loop", true)))
		MissionData.ACT_EXPLODE:
			var at := _blast_point(action)
			if at.is_finite():
				if net_mode != "":
					_net_send(0, {"k": "act", "a": action})   # Versus 0.9 (E1) (2026-11-22), 6.5: Krater am Objektfuß beim Mitspieler
				var radius := maxf(float(action.get("radius", 6.0)), MIN_BLAST_RADIUS)
				var crater := bool(action.get("crater", true))
				# Am Objekt knallt es in seiner Mitte, der Krater gehört aber unter seinen Fuß: combat._crater_at sucht
				# den Boden nur 1 m unter dem Sprengpunkt – unter der Mitte eines 3-m-Tors (1,5 m hoch) nie die Straße.
				if crater and str(action.get("where", MissionData.WHERE_ZONE)) == MissionData.WHERE_OBJECT:
					main.combat._crater_at(objects.foot_of(str(action.get("object", ""))) + Vector3.UP * 0.2, radius)
					crater = false
				# Ohne Täter (null): niemand wird gesucht, die Polizei sieht nach dem Knall (police_response) – wie bei
				# einem explodierenden Wagen (combat._on_car_destroyed). Ton, Krater, Häuser, Kettenreaktion: alles dabei.
				# Strafgeld: Was die Regie sprengt, zahlt der Spieler nicht (fremder Eintrag im Gedächtnis, VOR dem Knall).
				if penalties != null:
					penalties.note_script_blast(at, radius)
				main.combat._explode(at, radius, maxf(float(action.get("damage", 150.0)), 0.0), null, true, 1, crater)
		MissionData.ACT_SHAKE:
			# shake = der Stoß am Anfang (klingt ab), rumble = der gehaltene Pegel für die Dauer; die Kamera nimmt das
			# Stärkere von beiden (camera_rig, gedeckelt bei 2,0 bzw. 1,2)
			var strength := maxf(float(action.get("strength", 1.0)), 0.0)
			var seconds := maxf(float(action.get("seconds", 1.0)), 0.0)
			if net_mode != "":
				_net_send(0, {"k": "act", "a": action})   # Versus 0.9 (E1) (2026-11-22), 6.5: die Kamera bebt auch beim Mitspieler
			main.camera_rig.shake(strength)
			if seconds > 0.0:
				main.camera_rig.rumble(strength, seconds)
		MissionData.ACT_KILL:
			for id in _list(action, "units"):
				_kill_unit(str(id))
		MissionData.ACT_HEAL:
			var share := maxf(float(action.get("amount", 100.0)), 0.0) / 100.0
			for agent in _team_agents():   # Multiplayer Stufe 4: „den Trupp“ = alle Koop-Agenten (Regel A9)
				if not agent.is_alive():
					continue
				var top: float = agent.max_health
				var now: float = agent.health
				agent.health = minf(top, now + top * share)   # Setter: Verletzung, Lebensbalken (health_changed)
				Fx.heal_particles(agent, COL_HEAL)
		MissionData.ACT_GIVE:
			var weapon := str(action.get("weapon", ""))
			if Weapons.WEAPONS.has(weapon):
				# Wer keinen Platz im Inventar hat, findet sie vor seinen Füßen (_give) – EINE Meldung für alle, nicht vier
				var dropped := false
				var given: Array = _give_agents()   # Multiplayer Stufe 4: Trupp 1 (Regel A9) – im Einzelspieler main.squad
				for agent in given:
					if agent.is_alive() and not _give(agent, weapon):
						dropped = true
				if dropped:
					_post_banner("NO ROOM – %s DROPPED" % Weapons.display_name(weapon).to_upper(), COL_NO_ROOM, given)
		MissionData.ACT_COUNTER:
			var counter := str(action.get("counter", ""))
			if counter != "":
				var value := float(action.get("value", 1.0))
				if str(action.get("op", MissionData.OP_ADD)) == MissionData.OP_SET:
					counters[counter] = value
				else:
					counters[counter] = float(counters.get(counter, 0.0)) + value
				_evaluate_soon()
		MissionData.ACT_TIMER:
			var timer := str(action.get("timer", ""))
			if timer != "":
				if str(action.get("op", MissionData.OP_START)) == MissionData.OP_STOP:
					timers.erase(timer)   # angehalten heißt entschärft: weder Anzeige noch "abgelaufen"
				else:
					timers[timer] = {"left": maxf(float(action.get("seconds", 60.0)), 0.0),
						"show": bool(action.get("show", true)), "text": str(action.get("text", "")).strip_edges().to_upper(),
						"running": true, "expired": false}
				if net_mode != "":
					_net_send_obj()   # Multiplayer Stufe 4 (2026-11-18): Countdown gestartet/gestoppt
		MissionData.ACT_RULE:
			_switch_rule(str(action.get("rule", "")), bool(action.get("on", true)), state)
		UnitOrders.ACT_ORDERS:
			if orders != null:
				orders.start(str(action.get("unit", "")), str(action.get("orders", "A")))
		UnitOrders.ACT_STOP:
			if orders != null:
				orders.stop(str(action.get("unit", "")))
		MissionData.ACT_DETONATE:
			# Wie das Zünden des Spielers (remote_bombs.blow), DETONATE_DELAY später; die Regel wartet nicht darauf
			var bombs = _remote_bombs()
			if bombs != null and int(bombs.detonate_mission(str(action.get("unit", "")))) > 0:
				_evaluate_soon()   # BOMB IS ARMED ist ab jetzt falsch


## Meldung der Mission: als Durchsage unten in der Bildmitte (dort, wo auch der Text der Zwischensequenzen steht)
## und im kurzen Protokoll unter der Zieltafel (mission_hud.gd). NICHT über das Banner unter der Agentenleiste: Dort
## stehen die Meldungen der Fahndung, und eine lange Zeile aus dem Editor liefe dort in die Zieltafel hinein.
func post_message(text: String) -> void:
	var line := text.strip_edges()
	if line == "":
		return
	message_posted.emit(line)


## LEICHENFUND IN DER MISSION (bystanders._report_body): Eine FEINDLICHE Missionsfigur hat einen toten Kameraden ihrer Seite
## nachgesehen, den einer der Agenten getötet hat (Meta killed_by). Das ist die „Verstärkung“ der Mission (Nutzer 2026-10-11:
## „… gleiche Fraktion … dann wird auch Verstärkung geholt“), und die JAGT NICHT, sondern SUCHT DIE GEGEND AB, „sofern keine
## Fahndung anliegt“: Der Finder und bis zu SWEEP_HELPERS feindliche Kameraden in SWEEP_CALL gehen SWEEP_TIME lang Punkte um
## den Fundort ab (_sweep) und kehren dann zu ihrem Verhalten zurück. KEIN Alarm (alarm_raised bleibt, wie es ist) – sieht
## einer dabei einen Agenten, entscheidet npc_combat wie immer. Läuft der Alarm schon, jagen sie ohnehin: nichts zu tun.
## true, wenn jemand sucht (fürs Banner).
func body_found(finder, body) -> bool:
	# LEICHE GEFUNDEN (COND_BODY_FOUND): JEDE Meldung zählt – Bürger, Polizei, Kamerad, beim Schleifen ertappt –, auch nach
	# dem Alarm und auch, wenn niemand ausschwärmt. Darum vor allen Ausstiegen unten.
	if body != null and is_instance_valid(body) and body.has_meta("mission_unit"):
		var whose := str(body.get_meta("mission_unit"))
		if not _found_bodies.has(whose):
			_found_bodies[whose] = true
			_evaluate_soon()
	if alarm_raised or finder == null or body == null or not is_instance_valid(finder) or not is_instance_valid(body):
		return false
	if not finder.has_meta("mission_team") or not body.has_meta("mission_team") or not body.has_meta("killed_by"):
		return false
	if str(finder.get_meta("mission_team")) != MissionData.TEAM_HOSTILE or str(body.get_meta("mission_team")) != MissionData.TEAM_HOSTILE:
		return false
	var at: Vector3 = (body as Node3D).global_position
	var helpers := 0
	var searching := false
	for u: Unit in units.values():
		if _machine(u) or not u.spawned or not _alive(u.person) or u.persuaded or u.stationary:
			continue
		if u.team != MissionData.TEAM_HOSTILE or u.alarmed > 0.0:
			continue
		var is_finder: bool = u.person == finder
		if not is_finder:
			if helpers >= SWEEP_HELPERS or _flat(u.person.global_position, at) > SWEEP_CALL:
				continue
			helpers += 1
		if u.sweep_left <= 0.0:
			u.sweep_at = at
			u.sweep_n = 0
			u.sweep_wait = 0.0
		u.sweep_left = SWEEP_TIME
		u.scan_tick = float(absi(hash(u.id)) % 50) / 100.0   # versetzt: nicht alle Wachen im selben Bild (find_target)
		u.interrupted = true
		u.person.wake(SWEEP_TIME + 5.0)
		searching = true
	return searching


## Jagt diese Missionsfigur gerade den Trupp (Alarm, _hunt)? Für bystanders: Wer jagt, macht keinen Umweg zu einer Leiche
## (body_found täte bei Alarm ohnehin nichts). Der Klon eines Agenten trägt dieselbe Kennung – zählt nur die Figur selbst.
func hunting(person) -> bool:
	if person == null or not is_instance_valid(person) or not person.has_meta("mission_unit"):
		return false
	var u: Unit = units.get(str(person.get_meta("mission_unit")))
	return u != null and u.person == person and u.alarmed > 0.0


## Einen Suchpunkt nach dem anderen um sweep_at abgehen (goldener Winkel, je Figur versetzt), an jedem kurz stehen bleiben
## und schauen. Nach SWEEP_TIME zurück zum eigenen Verhalten (interrupted: Wache läuft auf ihren Posten, Streife weiter).
func _sweep(u: Unit, step: float) -> void:
	var p = u.person
	u.sweep_left -= step
	if u.sweep_left <= 0.0:
		u.sweep_left = 0.0
		u.interrupted = true
		u.repath = 0.0
		p.facing_override = false
		return
	# SCANNEN (Nutzer 2026-10-11: „Jeder Trupp, der nur die Gegend absucht, geht zu jedem in seinem Sichtfeld hin und scannt
	# denjenigen. Haben meine Agents Waffen außer Messer, wird das Feuer eröffnet.“) – sweep_scans führt sie dann (_busy)
	var scans = main.get("sweep_scans")
	if scans != null:
		u.scan_tick -= step
		if u.scan_tick <= 0.0:
			u.scan_tick = SWEEP_SCAN_TICK
			var target = scans.find_target(p)
			if target != null:
				scans.start(p, target, _on_sweep_scan.bind(u))
				return
	if u.sweep_wait > 0.0:
		u.sweep_wait -= step
		return
	u.sweep_time += step
	var arrived: bool = u.sweep_n > 0 and _flat(p.global_position, u.sweep_goal) < 1.5
	# Nach Scan, Nachsehen, Gefecht o. Ä. (interrupted): Deren move_to hat das Ziel überschrieben – wieder zum aktuellen
	# Suchpunkt, statt bis SWEEP_REPATH auf der Stelle zu stehen
	if u.interrupted:
		u.interrupted = false
		if u.sweep_n > 0 and not arrived and u.sweep_time < SWEEP_REPATH:
			p.controlled = true
			p.facing_override = false
			p.post_sway = false
			p.speed_factor = 1.0
			p.move_to(u.sweep_goal)
			return
	if u.sweep_n > 0 and not arrived and u.sweep_time < SWEEP_REPATH:
		return
	# Nur beim ERSTEN Ankommen schauen: Nach dem Schauen steht er noch am Punkt (arrived), und sweep_time = SWEEP_REPATH
	# lässt ihn dann zum nächsten weitergehen – vorher begann hier jedes Mal ein neues Schauen, er blieb am ersten Punkt
	if arrived and u.sweep_time < SWEEP_REPATH:
		u.sweep_wait = SWEEP_LOOK   # stehen bleiben und schauen, danach der nächste Punkt
		u.sweep_time = SWEEP_REPATH   # nach dem Schauen sofort der nächste Punkt
		return
	# nächster Punkt: goldener Winkel, je Figur um ihre Kennung versetzt, Abstand wechselt zwischen 4 m und SWEEP_RADIUS
	var angle := float(u.sweep_n) * 2.399963 + float(absi(hash(u.id)) % 628) / 100.0
	var radius := lerpf(4.0, SWEEP_RADIUS, fmod(float(u.sweep_n) * 0.618034, 1.0))
	var wish: Vector3 = u.sweep_at + Vector3(cos(angle), 0.0, sin(angle)) * radius
	var snapped: Vector3 = main.navigation.closest_point(wish)
	u.sweep_goal = snapped if snapped != Vector3.ZERO else u.sweep_at
	u.sweep_n += 1
	u.sweep_time = 0.0
	p.controlled = true
	p.facing_override = false
	p.post_sway = false
	p.speed_factor = 1.0
	p.move_to(u.sweep_goal)


## Scan einer absuchenden Wache fertig. Agent mit Waffen außer Messer: Die Wache und die mit ihr Absuchenden in SWEEP_CALL
## eröffnen das Feuer (npc_combat.provoke) – greift eine Feindliche den Trupp an, steht der Missions-Alarm von selbst
## (_update_alarm). Banner wie bei der Polizeikontrolle („SECURITY SCAN: AGENT n IDENTIFIED“ / „NO WEAPON FOUND“).
## Versus 0.9 (E1) Nacharbeit 2 (2026-11-22), A19: bei POLICE CHECKS ON CAUSE ohne Anlass weder Ergebnis noch Feuer – wie
## police_response/faction_squads._on_sweep_scan. Die Auswahl sperrt schon sweep_scans._agent_ok; hier das Ende (Anlass weggefallen).
## EIN REGELWERK (E-R) (2026-11-23), M10: notoriety.scan_ok statt „versus_calm and not vs_scan_ok“ (RANDOM: immer true).
func _on_sweep_scan(scanner, target, finished: bool, armed: bool, _u: Unit) -> void:
	if not finished or target == null or not is_instance_valid(target) or not target.has_method("set_disguised"):
		return
	var notoriety = main.get("notoriety")
	if notoriety != null and not notoriety.scan_ok(target): return
	if notoriety != null:
		notoriety.scan_result.emit(target, "SECURITY", armed)
	if not armed or main.npc_combat == null:
		return
	var shooters := 0   # Bewaffnete unter den Gereizten (provoke tut bei weapon_name "" nichts)
	for v: Unit in units.values():
		if _machine(v) or not v.spawned or not _alive(v.person) or v.persuaded:
			continue
		var near: bool = is_instance_valid(scanner) and v.sweep_left > 0.0 \
			and _flat(v.person.global_position, scanner.global_position) <= SWEEP_CALL
		if v.person == scanner or near:
			v.sweep_left = 0.0
			v.interrupted = true
			main.npc_combat.provoke(v.person, target)
			if v.person.weapon_name != "":
				shooters += 1
	if shooters > 0 or not is_instance_valid(scanner):
		return
	# Kein Bewaffneter unter den Absuchenden (unbewaffnete Wache allein): Dann eröffnen die bewaffneten Feindlichen in
	# SWEEP_CALL um die Wache das Feuer – sonst stünde „IDENTIFIED“ im Banner, und nichts geschähe
	for v: Unit in units.values():
		if _machine(v) or not v.spawned or not _alive(v.person) or v.persuaded:
			continue
		if v.team == MissionData.TEAM_HOSTILE and v.person.weapon_name != "" \
				and _flat(v.person.global_position, scanner.global_position) <= SWEEP_CALL:
			v.sweep_left = 0.0
			v.interrupted = true
			main.npc_combat.provoke(v.person, target)


## ALARM: die genannten Figuren (leer = alle feindlichen) greifen sofort an und jagen den Trupp. Wer genannt ist, ist
## ab jetzt feindlich – auch eine bisher neutrale Figur. Unbewaffnete können nicht angreifen.
func _alarm(ids: Array) -> void:
	alarm_raised = true
	var chosen: Array[Unit] = []
	if ids.is_empty():
		for u: Unit in units.values():
			if u.team == MissionData.TEAM_HOSTILE:
				chosen.append(u)
	else:
		for id in ids:
			var u: Unit = units.get(str(id))
			if u != null:
				chosen.append(u)
	for u: Unit in chosen:
		if u.kind == MissionData.KIND_POLICE_VEHICLE:
			# Fahrzeug: ab jetzt feindlich (auch ein neutrales) und jagt den Trupp – RESPOND fährt los (_drive_vehicles)
			u.alarmed = ALARM_HUNT_TIME
			_vehicle_tick = minf(_vehicle_tick, 0.0)
			continue
		if u.kind == MissionData.KIND_SPIDER:
			# Spinne: jagt den Trupp ab jetzt unabhängig von ihrer Alarmweite (spiders.gd) – sie hat kein weapon_name,
			# keine Jagd über _hunt und kein mission_hostile; das alles regelt ihr Manager
			if u.spawned and _alive(u.person):
				u.person.wake(ALARM_HUNT_TIME)   # schläft sie gerade (weit weg von Kamera und Trupp), erst aufwecken
				u.person.raise_alarm()
			continue
		# Alarm: Absuchen ist vorbei („sofern keine Fahndung anliegt“) – auch für Unbewaffnete, die nicht jagen können:
		# Die gehen zurück zu ihrem Verhalten, statt weiter Agenten anzuhalten und zu scannen. Bewaffnete jagen (unten).
		if u.sweep_left > 0.0:
			u.sweep_left = 0.0
			u.interrupted = true
		if not u.spawned or not _alive(u.person) or u.persuaded or u.person.weapon_name == "":
			continue
		var p = u.person
		var sight := ALARM_SIGHT
		if p.has_meta("mission_hostile"):
			sight = maxf(sight, float(p.get_meta("mission_hostile")))
		p.set_meta("mission_hostile", sight)
		u.alarmed = ALARM_HUNT_TIME
		u.reprovoke = 0.0
		u.interrupted = true
		p.wake(ALARM_HUNT_TIME)


## Kennungsliste einer Aktion (units/objects/items) – eine von Hand verdorbene Datei liefert hier keine Liste.
static func _list(action: Dictionary, key: String) -> Array:
	var list: Variant = action.get(key, [])
	return list if list is Array else []


## SPAWN/REMOVE eines Objekts oder Props: zeigen bzw. verstecken samt Kollision und Durchgang (mission_objects). Schon im
## gewünschten Zustand: nichts, auch kein Blitz.
func _show_object(id: String, shown: bool, flash: bool) -> void:
	if not objects.has_object(id) or objects.is_shown(id) == shown:
		return
	var at: Vector3 = objects.position_of(id)
	objects.set_shown(id, shown)
	if flash:
		_flash(at)


## REMOVE einer Figur: Sie verschwindet (crowd.remove_person, ohne Leiche, ohne fallende Waffen) und gilt danach als DEAD
## – "aus der Welt" wie eine zu Staub zerfallene. Nur wer gerade lebt: Eine Leiche räumt die Müllabfuhr, und das Gefolge
## des Spielers gehört ihm (remove_person verweigert es ohnehin). u.person wird null, damit Marken, Verhalten und
## Bedingungen den freigegebenen Knoten nie mehr anfassen.
func _remove_unit(id: String, flash: bool) -> void:
	var u: Unit = units.get(id)
	if u == null or not u.spawned or not _alive(u.person):
		return
	var at := _presence(u.person)
	if u.kind == MissionData.KIND_POLICE_VEHICLE:
		if not _remove_vehicle(u):
			return
		at += Vector3.UP
	elif u.kind == MissionData.KIND_SPIDER:
		# Die Spinne gehört ganz ihrem Verwalter (spiders.gd) – ohne dessen despawn() bleibt sie lieber stehen, als dass
		# ein halb abgebauter Körper weiterläuft
		var manager = main.get("spiders")
		if manager == null or not manager.has_method("despawn"):
			push_warning("Mission: Spinne %s kann nicht entfernt werden – spiders.gd hat kein despawn()" % id)
			return
		manager.despawn(u.person.get("spider"))
	else:
		if u.person.persuaded_by != null:
			return
		if orders != null:
			orders.unit_lost(u)   # Auftrag vorbei, ein getragener Koffer bleibt an der Stelle liegen
		_leave_march(u)
		main.crowd.remove_person(u.person)
		at += Vector3.UP
	u.person = null
	u.alarmed = 0.0
	if flash:
		_flash(at)
	objectives_changed.emit()


## KILL: Die Figur stirbt auf der Stelle, ohne Täter (keine Fahndung, keine Zeugen). Spinne: genau ihre restlichen Punkte
## als Treffer "crush" (Faktor 1, kein Panzer – spiders.damage), damit sie über ihren normalen Tod zusammenbricht.
func _kill_unit(id: String) -> void:
	var u: Unit = units.get(id)
	if u == null or not u.spawned or not _alive(u.person):
		return
	var p = u.person
	if u.kind == MissionData.KIND_POLICE_VEHICLE:
		_destroy_vehicle(u)
		return
	if u.kind == MissionData.KIND_SPIDER:
		var manager = main.get("spiders")
		var spider = p.get("spider")
		if manager != null and spider != null:
			manager.damage(spider, float(spider.health) + 1.0, _presence(p), Vector3.DOWN, null, "crush")
		return
	var push := Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0))
	if push.length_squared() < 0.01:
		push = Vector3.FORWARD
	if penalties != null:
		penalties.excuse(p)   # ein Tod aus der Regie geht nie aufs Konto des Trupps
	p.set_last_hit(KILL_STRENGTH, p.global_position + Vector3.UP, "blast")
	p.apply_damage(float(p.max_health) + 1.0, push.normalized(), true)


## GIVE nach den Regeln von weapon_drops.take, nur ohne Bücken und ohne Tausch: Die Waffe kommt DAZU (Mission: in die
## Ausrüstung; im freien Spiel trägt er ohnehin den ganzen Katalog) mit vollem Magazin; hatte er sie schon, wandert die
## Munition in den Vorrat. Gürtelausrüstung (Medikit) nur an den Gürtel, höchstens Config.MEDIKIT_CARRY_MAX Ladungen.
## IN DIE HAND nur bei leerer Hand – die Regie reißt niemandem mitten im Gefecht die Waffe weg. weapon_changed zeichnet
## die Kachel (agent_panel) neu; ohne das Signal sähe man Ausrüstung und Munition erst beim nächsten Waffenwechsel.
## INVENTAR (Nutzer 2026-10-12: Raster wie Diablo 2, Waffen haben eine Größe): Hat er für eine NEUE Waffe keinen Platz
## (agent.can_take bzw. add_to_loadout == false), bekommt er sie nicht – sie liegt mit vollem Magazin vor seinen Füßen
## (_drop_at_feet), aufheben kann er sie nach Umräumen selbst. Liefert dann false; die Meldung macht der Aufrufer, einmal
## für alle. Gürtelausrüstung und schon getragene Waffen (Munition wandert in den Vorrat) brauchen keinen neuen Platz.
## Ein Agent "alles wie im freien Spiel" bekommt vorher sein echtes Inventar (agent.ensure_inventory, wirkt nur einmal).
## Platz heißt: in SEINEM Raster (agent.grid_size, Brust-Stufe) – can_take und add_to_loadout rechnen damit selbst.
func _give(agent, weapon: String) -> bool:
	var belt := Weapons.is_item(weapon)
	if agent.has_method("ensure_inventory"):
		agent.ensure_inventory()
	# known auch für die Hand ohne Feld (Sicherheitsnetz im Setter von agent.weapon_name) – sonst überschriebe GIVE ihre Munition
	var known: bool = agent.carries(weapon) or String(agent.weapon_name) == weapon
	if not belt and not known and agent.has_method("can_take") and not bool(agent.can_take(weapon)):
		_drop_at_feet(agent, weapon)
		return false
	# add_to_loadout meldet seit dem Raster true/false (älteres agent.gd: nichts) – nur ein ausdrückliches false zählt
	var added: Variant = agent.add_to_loadout(weapon)
	if added is bool and not bool(added) and not belt and not known:
		_drop_at_feet(agent, weapon)
		return false
	var full := WeaponStats.full_ammo(weapon)
	var before: int = int(agent.ammo.get(weapon, full)) if known else 0
	agent.ammo[weapon] = before + full
	if belt:
		agent.ammo[weapon] = mini(int(agent.ammo[weapon]), Config.MEDIKIT_CARRY_MAX)
	var hand: String = agent.weapon_name
	if not belt and hand == "":
		agent.weapon_name = weapon   # der Setter baut das Modell und meldet weapon_changed
	else:
		agent.weapon_changed.emit()
	return true


## GIVE ohne Platz: die Waffe vor die Füße des Agenten, volles Magazin, ohne Etikett (sie ist kein Missionsgegenstand).
## Nicht fest – sie liegt wie jede abgelegte Waffe (Sog, Müllabfuhr). Ohne weapon_drops geht sie verloren wie früher eine
## Waffe, die niemand tragen konnte.
func _drop_at_feet(agent, weapon: String) -> void:
	var drops = main.get("weapon_drops")
	if drops == null:
		return
	var feet: Vector3 = agent.global_position
	drops.place(weapon, feet + Vector3.UP * 0.6, -1, false, Vector3.ZERO, false, "")


## Durchsage im Banner unter der Agenten-Leiste (hud.notoriety_banner) – still, wenn es (noch) keins gibt.
## subject (Multiplayer Stufe 3, 2026-11-18; notoriety_banner.post_for): null = Weltmeldung an alle, sonst dessen Besitzer
## (GIVE betrifft nur main.squad, den lokalen Trupp).
func _post_banner(text: String, color: Color, subject = null) -> void:
	var hud = main.get("hud")
	if hud == null:
		return
	var banner = hud.get("notoriety_banner")
	if banner != null:
		banner.post_for(subject, text, color)


## SOUND: überall gleich laut, in der Zonenmitte oder am Objekt – dort an seinem Knoten, damit der Ton mit einem
## fahrenden Tor mitwandert; ist der Knoten schon weg (zerstört), an seiner letzten Stelle. Liefert die Länge in Sekunden
## (0: Datei fehlt oder Ort gibt es nicht).
func _play_sound(action: Dictionary) -> float:
	var file := str(action.get("file", ""))
	if file == "":
		return 0.0
	var volume := float(action.get("volume", 0.0))
	var length := 0.0
	match str(action.get("where", MissionData.WHERE_EVERYWHERE)):
		MissionData.WHERE_ZONE:
			var zone: Dictionary = zones.get(str(action.get("zone", "")), {})
			if not zone.is_empty():
				length = audio.play_at(file, MissionData.v3(zone.get("pos")) + Vector3.UP, volume)   # Ohrhöhe
		MissionData.WHERE_OBJECT:
			var id := str(action.get("object", ""))
			var node: Node3D = objects.node_of(id)
			if node != null:
				length = audio.play_on(node, file, volume)
			elif objects.has_object(id):
				length = audio.play_at(file, objects.position_of(id), volume)
		_:
			# Gesprochene Zeile (Funkspruch aus missions/audio/…): über die Sprachspur – Welt und Musik weichen
			# solange (mission_audio Ducking). Andere „überall“-Geräusche (Alarm, Sirene) bleiben normale Töne.
			if file.begins_with("res://missions/audio/"):
				length = audio.voice(file, volume)
			else:
				length = audio.play(file, volume)
	return length


## REMOTE EXPLOSIVE der Missionsfiguren (combat.remote_bombs) – null ohne Kampfmodul (DETONATE BOMB tut dann nichts, BOMB IS
## ARMED bleibt falsch)
func _remote_bombs():
	if main == null or not is_instance_valid(main):
		return null
	var combat = main.get("combat")
	var bombs = combat.get("remote_bombs") if combat != null and is_instance_valid(combat) else null
	return bombs if bombs != null and is_instance_valid(bombs) and bombs.has_method("detonate_mission") else null


## Ort einer EXPLOSION: Mitte des Objekts – oder der Zone, dort auf dem Boden bzw. Dach darunter (combat._crater_at sucht
## den Boden nur 1 m unter dem Sprengpunkt, und eine Zonenmitte aus einer alten Datei kann am Hang im Gelände liegen).
## Vector3.INF, wenn es den Ort nicht (mehr) gibt.
func _blast_point(action: Dictionary) -> Vector3:
	if str(action.get("where", MissionData.WHERE_ZONE)) == MissionData.WHERE_OBJECT:
		var id := str(action.get("object", ""))
		if not objects.has_object(id):
			return Vector3.INF
		var at: Vector3 = objects.position_of(id)
		return at
	var zone: Dictionary = zones.get(str(action.get("zone", "")), {})
	if zone.is_empty():
		return Vector3.INF
	var center := MissionData.v3(zone.get("pos"))
	return Vector3(center.x, _ground_y(center) + 0.2, center.z)


## RULE: Regel ein- oder ausschalten (siehe Kopf). Ausschalten bricht ihren laufenden Lauf ab – außer bei sich selbst
## (caller): Die restlichen Aktionen der eigenen Regel laufen noch zu Ende.
func _switch_rule(id: String, on: bool, caller: Dictionary) -> void:
	for target: Dictionary in _rules:
		if str(target["def"].get("id", "")) != id:
			continue
		if on:
			target["enabled"] = true
			target["fired"] = false
			target["was"] = false
		else:
			target["enabled"] = false
			if bool(target["running"]) and not is_same(target, caller):
				target["epoch"] = int(target["epoch"]) + 1
				target["running"] = false
		_evaluate_soon()
		return


## effect "flash" (SPAWN/REMOVE): Funken und ein kurzer Lichtblitz an der Stelle. Eltern ist combat (Node3D, lebt so
## lange wie die Welt) – der Runner selbst ist nur ein Node.
func _flash(at: Vector3) -> void:
	var parent: Node3D = main.combat
	if parent == null:
		return
	Fx.sparks(parent, at, COL_FLASH, 28, 6.0)
	Fx.flash(parent, at, COL_FLASH, 8.0, 10.0, 0.35)


## Figur läuft (oder rennt) in die Zone und bleibt dort als Wache – Blick in Laufrichtung.
## ALS GRUPPE (Nutzerwunsch 2026-09-30: „Checke dass jeder Squad zusammen läuft“): Alle MOVE-Aktionen, die im selben
## Bild dieselbe Zone nennen, sind EINE Marschgruppe – die Aktionen einer Regel laufen ohne Pause nacheinander (SPAWN
## einer Figur auf der Straße wartet kein Bild). Vorher bekam jede Figur die Zonenmitte und ihre eigene Wegsuche:
## Die drei Verstärkungs-Punks von dead_end.json (Start 10 m auseinander, gut 120 m bis EXTRACT) liefen drei
## verschiedene Wege, gemessen im Median 37 m und bis 54 m auseinander, einer bis 46 m neben der Bahn des vordersten –
## und am Ziel wollten alle drei auf DENSELBEN Punkt, wo sie sich alle REPATH Sekunden gegenseitig wegschoben.
## Jetzt bekommt jede Figur ihren eigenen Platz um die Mitte (_march_slot), und ab MarchColumn.MIN_DISTANCE läuft die
## Gruppe als Marschkolonne (march_column.gd, wie der Trupp des Spielers): die dem Ziel nächste Figur führt, die anderen
## laufen in ihrer Spur. Losgeschickt wird im nächsten Physikbild (_start_march), wenn die Regel alle MOVE-Aktionen
## verteilt hat. Gemessen nachher (gleicher Lauf): Spreizung im Median 3,9 m, neben der Bahn des Führenden im Median 0 m.
## Die Spitzen (bis 18 m) liegen nur am Anfang: Die beiden hinteren standen auf der anderen Straßenseite und mussten erst
## über den Zebrastreifen (Punks laufen nur auf Gehwegen) – so lange wartet der Führende (march_column.WAIT).
## STANDHAFT: Figuren der Mission mit Befehlsfolge oder MOVE-Befehl (Begleitete, Befreite, Läufer) erschrecken nicht vor
## Schüssen in der Nähe. Durchspiel-Test 28.10.: Panik = geradeaus weg OHNE Navigation und setzt jeden Laufbefehl aus – Vale
## (ch04) rannte beim ersten Schuss nach Westen davon und starb dort, die Befreiten aus ch01/ch13 kamen nie am Ziel an.
## Erzwungene Schrecken (Feuer, Psychogas, Disrupter) wirken weiter.
static func _steady(p) -> void:
	if p.get("panic_filter") != null:
		p.panic_filter = func(_who, _from) -> bool: return false


func _move(unit_id: String, zone_id: String, run: bool) -> void:
	var u: Unit = units.get(unit_id)
	var zone: Dictionary = zones.get(zone_id, {})
	if u != null and u.kind == MissionData.KIND_POLICE_VEHICLE:
		if not zone.is_empty():
			_move_vehicle(u, MissionData.v3(zone.get("pos")))   # Bodenwagen fährt hin (Flugstreife: Hinweis der Prüfung)
		return
	if u == null or u.kind == MissionData.KIND_SPIDER:
		return   # die Spinne läuft nur ihre Route (Missionsprüfung: Hinweis)
	if zone.is_empty() or not u.spawned or not _alive(u.person) or u.stationary or u.persuaded:
		return
	if orders != null:
		orders.cancel(u.id)   # ein laufender Auftrag endet: der neuere Befehl der Regie gewinnt (ohne THEN)
	var p = u.person
	var goal := MissionData.v3(zone.get("pos"))
	var outdoors := int(zone.get("level", 0)) <= 0 and _locate(goal).is_empty()
	if outdoors:
		if Terrain.active:
			goal.y = maxf(goal.y, Terrain.ground_at(goal.x, goal.z))   # nicht im Hang einrasten
		var snapped: Vector3 = main.navigation.closest_point(goal)
		if snapped != Vector3.ZERO and _flat(snapped, goal) <= SNAP_REACH:
			goal = Vector3(snapped.x, goal.y, snapped.z)
	var along := Vector3(goal.x - p.global_position.x, 0.0, goal.z - p.global_position.z)
	if along.length() > 0.5:
		u.facing = along.normalized()
	u.behavior = MissionData.BEHAVIOR_GUARD
	u.post = goal
	u.run = run
	u.done = false
	u.sweep_left = 0.0   # ein Befehl der Mission geht vor dem Absuchen nach einem Leichenfund (_sweep)
	u.interrupted = true
	u.repath = 0.0
	p.controlled = true
	if u.team != MissionData.TEAM_HOSTILE:
		_steady(p)
	_leave_march(u)   # ein neuer MOVE löst die Figur aus ihrer alten Gruppe
	var frame := Engine.get_process_frames()
	for march: Dictionary in _marches:
		if not bool(march["started"]) and str(march["zone"]) == zone_id and int(march["frame"]) == frame:
			march["units"].append(u)
			return
	_marches.append({"zone": zone_id, "frame": frame, "goal": goal, "outdoors": outdoors, "units": [u],
		"started": false, "column": null})


## MARSCHGRUPPEN: neue losschicken, laufende Kolonnen einmal je Physikbild führen (march_column.step). Ohne Gruppe
## kostet das nichts.
func _physics_process(delta: float) -> void:
	if _marches.is_empty():
		return
	for i in range(_marches.size() - 1, -1, -1):
		var march: Dictionary = _marches[i]
		if not bool(march["started"]):
			_start_march(march)
		var column = march["column"]
		if column == null or column.step(delta) != MarchColumn.RUNNING:
			_marches.remove_at(i)


## Marschgruppe losschicken: Plätze um die Zonenmitte in der Reihenfolge der Aktionen, Tempo (run), dann die Kolonne –
## oder, wenn sie sich nicht lohnt (kurzer Weg, eine Figur, Zone auf einer Etage), jede Figur direkt auf ihren Platz.
func _start_march(march: Dictionary) -> void:
	march["started"] = true
	var goal: Vector3 = march["goal"]
	var outdoors: bool = march["outdoors"]
	var chosen: Array[Unit] = []
	for u: Unit in march["units"]:
		if u.spawned and _alive(u.person) and not u.persuaded and not u.stationary:
			chosen.append(u)
	var group: Array = []
	var slot_of := {}
	for k in chosen.size():
		var u := chosen[k]
		var p = u.person
		u.post = _march_slot(goal, k, chosen.size(), outdoors)
		p.facing_override = false
		p.speed_factor = RUN_FACTOR if u.run else 1.0   # VOR der Kolonne: Sie merkt sich dieses Tempo als Grundtempo
		group.append(p)
		slot_of[p] = u.post
	var column = MarchColumn.start(group, goal, slot_of) if outdoors and group.size() > 1 else null
	march["column"] = column
	for u: Unit in chosen:
		u.interrupted = false
		u.repath = REPATH
		if column == null:
			u.person.move_to(u.post)


## Platz Nummer k von n in der Zone: eine Sonnenblume um die Mitte (goldener Winkel, Radius mit der Wurzel) – Nachbarn gut
## 1,9 m auseinander und kein Raster, das an einer Hauswand hängen bliebe. Draußen auf die Stadt-Navigation eingerastet;
## liegt der eingerastete Punkt weiter als MARCH_SNAP daneben, gilt die Mitte (wie squad._formation_point). Auf einer
## Etage rastet move_to selbst auf der Etagenkarte ein.
func _march_slot(goal: Vector3, k: int, n: int, outdoors: bool) -> Vector3:
	if n <= 1:
		return goal
	var angle := GOLDEN_ANGLE * float(k)
	var wish := goal + Vector3(cos(angle), 0.0, sin(angle)) * (MARCH_SPACING * sqrt(float(k) + 0.5))
	if not outdoors:
		return wish
	var snapped: Vector3 = main.navigation.closest_point(wish)
	if snapped == Vector3.ZERO or _flat(snapped, wish) > MARCH_SNAP:
		return goal
	return Vector3(snapped.x, goal.y, snapped.z)


## Der FÜHRENDE einer Kolonne bekommt sein Ziel von ihr nur einmal, beim Start. Vorher setzte _guard es alle REPATH
## Sekunden neu – und das rechnet den Weg neu (NavigationAgent), genau das fehlte ihm dann (Befund bei den Fraktionstrupps
## 2026-09-30: ein Führender stand 87 s an einer Straßenecke fest). Also im alten Takt DASSELBE Ziel noch einmal: Die
## Kolonne erkennt es weiter als ihren eigenen Befehl (gleiches Ziel), Tempo und Warten bleiben ihre Sache. Die Folgenden
## bekommen von ihr ohnehin alle 0,2 s einen neuen Spurpunkt.
func _march_repath(u: Unit, step: float) -> void:
	u.repath -= step
	if u.repath > 0.0:
		return
	u.repath = REPATH
	for march: Dictionary in _marches:
		var column = march["column"]
		if column != null and column.leader == u.person and not column.final:
			u.person.move_to(u.post)
			return


## Läuft diese Figur gerade in einer Marschgruppe (noch nicht losgeschickt, oder in der Kolonne)? Dann lässt _drive_units
## sie in Ruhe: Ein Laufbefehl auf ihren Platz nähme sie aus der Spur, und das Tempo gehört der Kolonne.
func _marching(p) -> bool:
	for march: Dictionary in _marches:
		var column = march["column"]
		if column != null:
			if column.leader == p or column.members.has(p):
				return true
		elif not bool(march["started"]):
			for u: Unit in march["units"]:
				if u.person == p:
					return true
	return false


## Figur aus ihrer Marschgruppe nehmen (neuer MOVE, bekehrt). Führt sie eine Kolonne, ist die vorbei – die anderen gehen
## direkt auf ihre Plätze (cancel). Läuft sie in der Spur, fällt sie samt Tempo-Merker heraus: Sonst stellte die Kolonne
## ihr beim nächsten Takt das alte Grundtempo wieder her (march_column.step) – über das Tempo des neuen Befehls hinweg.
func _leave_march(u: Unit) -> void:
	var p = u.person
	for march: Dictionary in _marches:
		var column = march["column"]
		if column == null:
			if not bool(march["started"]):
				march["units"].erase(u)
			continue
		if column.leader == p:
			column.cancel(true)
			march["column"] = null   # _physics_process räumt die Gruppe ab
		elif column.members.has(p):
			column.members.erase(p)
			column.issued.erase(p)
			column.base_speed.erase(p)


func _end(p_won: bool, text: String) -> void:
	if ended:
		return
	# EIN REGELWERK (E-R) (2026-11-23), M13: Modusregel „mission_end“ (ELIMINATION endet über MatchVersus); net_puppet bleibt Technik (Z)
	if not Modes.allows(game_mode, "mission_end") or net_puppet:
		return   # Multiplayer Stufe 4 (2026-11-18): VERSUS endet über MatchVersus (net_finish), der Mitspieler über net_over
	ended = true
	won = p_won
	cutscenes.stop()
	audio.stop_all()   # Töne und Sprachzeilen aus; eine Missionsmusik (Siegesstück vor WIN) läuft unter dem Endschirm weiter
	_clear_markers()
	var line := text.strip_edges()
	if line == "":
		line = "MISSION COMPLETE" if p_won else "MISSION FAILED"
	# Ergebnis VOR dem Signal: Der Endschirm liest runner.result in _on_mission_ended. Verbucht wird hier und nicht
	# erst auf einen Knopfdruck – RETRY, MAIN MENU und Alt+F4 behalten es alle. Beim Abbau der Szene nichts mehr.
	if not _gone:
		if net_mode != "":
			_net_record(p_won)   # Multiplayer Stufe 4 (2026-11-18): je Spieler beim Besitzer (statt _record_result)
		else:
			_record_result(p_won)
	if net_mode != "":
		net_end = {"k": "over", "kind": "coop", "won": p_won, "text": line, "time": clock, "rows": []}
		_net_send(0, net_end)
	mission_ended.emit(p_won, line)
	if net_mode != "":
		_net_match_over()


## Wirkt ein Spielerprofil auf diese Mission? Nie im Editor-Testlauf (der Autor testet die Mission, wie sie geschrieben
## ist, und kann keine Credits erspielen), nie ohne aktives Profil.
func _profile_on() -> bool:
	return not from_editor and not free_roam and Profiles.enabled()


## ERGEBNIS bilden und EINMAL verbuchen (Profiles.record_result: Geld, Besitz, Missionsstand, Statistik). Lohn: voll beim
## ersten Sieg, sonst replay_percent davon (BriefingData.payment) – minus Strafgeld, nie unter 0, nur bei einem Sieg.
## kept: Waffen der ÜBERLEBENDEN Agenten mit begrenzter Ausrüstung, die der Spieler noch nicht besitzt (aufgehoben, per
## GIVE bekommen oder aus der Vorgabe der Mission); reward_weapons: Belohnung des ersten Siegs, soweit noch nicht im
## Besitz. Danach für den Endschirm: Guthaben und – bei einem Sieg in einer Kampagne – die nächste Mission.
## SIEG ÜBERNIMMT KÖRPER UND AUSRÜSTUNG (Nutzer 2026-10-12: „Wenn eine Mission erfolgreich war, werden die
## Körpermodifikationen und die Waffen, die man erbeutet hat, ins Menü übernommen, so dass man mit diesen das nächste Level
## der Kampagne beginnt“):
##   - MODS: Das Kassenbuch der Cyber Labs (CyberLabs.take_pending) wird bei einem Sieg der Reihe nach gebucht
##     (Profiles.commit_mods – nach dem Lohn, einmal bezahlt), sonst verfällt es. Für den Endschirm: implants_saved
##     [{slot, part, level, cost}] und implants_dropped [{slot, part, level, cost, why?}] (Niederlage: alles, NICHT bezahlt;
##     Sieg: nur, was beim Buchen nicht mehr ging – mit why).
##   - AUSRÜSTUNG (nur Kampagnenmissionen – nur dort wird sie auch gelesen): Jeder ÜBERLEBENDE Agent mit eigener Ausrüstung
##     nimmt mit, was er trägt (_carry_kit -> Profiles carry); ein gefallener Agent und das Katalog-Kit verlieren sie (carry
##     gelöscht). Niederlage und Einzelmission: carry bleibt unberührt. Für den
##     Endschirm: carried [{slot, weapons, belt, from}] (nur nicht leere) und carry_lost [Plätze, deren carry der Sieg löschte].
func _record_result(p_won: bool) -> void:
	# Kassenbuch IMMER abholen (leert es): Sieg = gleich buchen, alles andere = verfällt
	var purchases: Array[Dictionary] = CyberLabs.take_pending(self)
	if not _profile_on():
		return
	var profile := Profiles.active()
	if profile.is_empty():
		return
	var key := Profiles.mission_key(path)
	var first_win := not Profiles.has_won(profile, key)
	var reward: Dictionary = _reward if not _reward.is_empty() else BriefingData.reward(data)
	var base := int(reward.get("credits", 0)) if first_win else int(reward.get("replay_credits", 0))
	var counts := {}
	for kind: String in MissionData.PENALTY_KINDS:
		counts[kind] = int(penalties.totals.get(kind, 0)) if penalties != null else 0
	var penalty: int = penalties.total_credits() if penalties != null else 0
	var kept: Array = []
	for agent in main.squad.agents:
		# catalog_kit: leere Missionsliste – seit dem Inventar-Raster ist auch er loadout_limited (agent.ensure_inventory),
		# trägt aber ~20 Waffen aus dem KATALOG. Die zählten sonst alle als „behalten“ und landeten im Besitz.
		if not agent.is_alive() or not agent.loadout_limited or bool(agent.get("catalog_kit")):
			continue
		for weapon_id: String in agent.loadout:
			if Weapons.has(weapon_id) and not kept.has(weapon_id) and not Profiles.owns(profile, weapon_id):
				kept.append(weapon_id)
	var gifts: Array = []
	if p_won and first_win:
		for value: Variant in reward.get("weapon_ids", []):
			var weapon_id := str(value)
			if not gifts.has(weapon_id) and not Profiles.owns(profile, weapon_id):
				gifts.append(weapon_id)
	# MITNEHMEN (Kopf): je Platz die neue Ausrüstung ({} = löschen) – nur bei einem Sieg in einer KAMPAGNENmission, sonst
	# bleibt carry, wie es war. Einzelmissionen lesen carry nie (Briefing, _place_squad); schrieben sie es, startete die
	# nächste Kampagnenmission mit dem Kit einer Einzelmission – bzw. ohne Kit, wenn dort ein Agent fiel (Prüfung 2026-10-12).
	var campaign := str(data.get("campaign", MissionData.CAMPAIGN_NONE))
	var carry_kits: Array = []
	var carried: Array = []
	var carry_lost: Array = []
	if p_won and campaign != MissionData.CAMPAIGN_NONE:
		var squad_agents: Array = main.squad.agents
		for i in Profiles.SLOTS:
			if i >= squad_agents.size() or squad_agents[i] == null or not is_instance_valid(squad_agents[i]):
				carry_kits.append(null)   # kein Agent auf diesem Platz: unverändert
				continue
			var agent = squad_agents[i]
			var kit: Dictionary = {}
			if agent.is_alive() and not agent.is_dead and agent.loadout_limited and not bool(agent.get("catalog_kit")):
				kit = _carry_kit(agent)
			carry_kits.append(kit)
			if not kit.is_empty():
				carried.append({"slot": i, "weapons": (kit["weapons"] as Array).duplicate(),
					"belt": (kit["belt"] as Dictionary).duplicate(), "from": str(kit.get("from", ""))})
			elif not Profiles.carry(profile, i).is_empty():
				carry_lost.append(i)
	result = {
		"won": p_won, "time": clock, "key": key, "first_win": first_win, "base": base, "penalty": penalty,
		"penalties": counts, "payout": maxi(base - penalty, 0) if p_won else 0, "kept": kept,
		"reward_weapons": gifts, "mods_lost": false,
		"rates": penalties.rates.duplicate() if penalties != null else {},
		"replay_percent": int(reward.get("replay_percent", MissionData.REWARD_REPLAY_PERCENT)),
		"campaign": campaign, "next_path": "", "next_title": "", "campaign_complete": false,
		"carry_kits": carry_kits, "carried": carried, "carry_lost": carry_lost,
		"implants_saved": [], "implants_dropped": [],
	}
	if not Profiles.record_result(profile, result):
		result = {"won": p_won, "save_failed": true, "key": key, "time": clock}
		return
	# MODS AUS DEM KASSENBUCH (Kopf): Sieg = buchen (nach dem Lohn – gekauft wurde mit dem Geld von vorher, das reicht also
	# sicher), sonst verfallen sie ungebucht
	if p_won and not purchases.is_empty():
		var booked: Dictionary = Profiles.commit_mods(profile, purchases)
		result["implants_saved"] = booked.get("saved", [])
		result["implants_dropped"] = booked.get("failed", [])
		for failed: Variant in result["implants_dropped"]:
			push_warning("Mission %s: Implantat nicht gebucht – %s" % [key, str(failed)])
	elif not purchases.is_empty():
		var dropped: Array = []
		for entry: Dictionary in purchases:
			dropped.append({"slot": int(entry.get("slot", -1)), "part": str(entry.get("part", "")),
				"level": int(entry.get("level", 0)), "cost": int(entry.get("cost", 0))})
		result["implants_dropped"] = dropped
	result["credits"] = int(profile.get("credits", 0))
	# NÄCHSTE MISSION der Kampagne (Endschirm: NEXT MISSION / CAMPAIGN COMPLETE). Nur wenn diese Mission in der Kette
	# steht – eine Datei, die es nur unter einem anderen Namen gibt, soll nicht "abgeschlossen" melden.
	if p_won and campaign != MissionData.CAMPAIGN_NONE:
		var chain: Array = Profiles.campaign_missions(campaign)
		var inside := false
		for entry: Variant in chain:
			if entry is Dictionary and str((entry as Dictionary).get("key", "")) == key:
				inside = true
				break
		if inside:
			var next: Dictionary = Profiles.next_mission(campaign, key, chain)
			if next.is_empty():
				result["campaign_complete"] = Profiles.campaign_progress(profile, campaign, chain)["complete"]
			else:
				result["next_path"] = str(next.get("path", ""))
				result["next_title"] = str(next.get("title", ""))


## Was dieser Agent in die nächste Mission mitnimmt (Profiles carry): seine Waffen – die in der Hand ZUERST (das Briefing
## gibt sie ihm wieder in die Hand), dann der Rest in der Lesereihenfolge des Rasters (agent.carried_weapons) – und der
## Gürtel mit den Ladungen, die noch drin sind (leere Stücke fallen weg, gedeckelt bei Config.MEDIKIT_CARRY_MAX). Koffer
## (Missionsgegenstände, agent.cargo) bleiben in ihrer Mission. {} = nichts dabei.
func _carry_kit(agent) -> Dictionary:
	var weapons: Array = []
	var hand := str(agent.weapon_name)
	if Weapons.has(hand) and not Weapons.is_item(hand):
		weapons.append(hand)
	for weapon_id: String in agent.carried_weapons():
		if Weapons.has(weapon_id) and not Weapons.is_item(weapon_id) and not weapons.has(weapon_id):
			weapons.append(weapon_id)
	var belt := {}
	for item_id: String in Weapons.items():
		if not agent.loadout.has(item_id):
			continue
		var charges := mini(int(agent.ammo.get(item_id, WeaponStats.full_ammo(item_id))), Config.MEDIKIT_CARRY_MAX)
		if charges > 0:
			belt[item_id] = charges
	if weapons.is_empty() and belt.is_empty():
		return {}
	return {"weapons": weapons, "belt": belt, "from": title(), "from_key": Profiles.mission_key(path)}


# ==============================================================================
#  ANZEIGE (mission_hud.gd fragt hier nach)
# ==============================================================================

## Nur echte Teilziele zählen. Alternativen und gemischte Bedingungen sind kein Fortschrittsbalken.
func _current_progress() -> Vector2i:
	if current_goal >= goals.size() or str(data.get("campaign", "")) == "":
		return Vector2i.ZERO
	var goal: Dictionary = goals[current_goal]["def"]
	var conditions: Array = goal.get("when", [])
	if conditions.is_empty() or goal.get("mode") == MissionData.MODE_ANY:
		return Vector2i.ZERO
	var first: Dictionary = conditions[0]
	var kind := str(first.get("if", ""))
	if conditions.size() == 1 and kind == MissionData.COND_COUNTER and not first.get("not", false):
		var total := int(first.get("value", 0))
		if total > 1 and first.get("op") == MissionData.OP_AT_LEAST:
			return Vector2i(clampi(int(counters.get(first.get("counter"), 0)), 0, total), total)
	if conditions.size() < 2 or kind not in [MissionData.COND_DESTROYED, MissionData.COND_FLAG, MissionData.COND_DEAD, MissionData.COND_DELIVERED]:
		return Vector2i.ZERO
	var done := 0
	for c: Dictionary in conditions:
		if c.get("if") != kind or c.get("not", false):
			return Vector2i.ZERO
		if _check(c):
			done += 1
	return Vector2i(done, conditions.size())


## [{"text", "state"}] – state: "done", "current", "open"
func objective_lines() -> Array[Dictionary]:
	var lines: Array[Dictionary] = []
	if not Modes.allows(game_mode, "fail_goals"):   # EIN REGELWERK (E-R) (2026-11-23), M12
		return lines   # Multiplayer Stufe 4 (2026-11-18): VERSUS hat keine Missionsziele (ELIMINATION, net_hud zeigt die Wertung)
	for i in goals.size():
		var goal: Dictionary = goals[i]
		var state := "open"
		if bool(goal["done"]):
			state = "done"
		elif i == current_goal:
			state = "current"
		var label := MissionData.objective_text(goal["def"], data)
		if state == "current" and _goal_progress.y > 1:
			label = "%d/%d · %s" % [_goal_progress.x, _goal_progress.y, label]
		lines.append({"text": label, "state": state})
	return lines


func title() -> String:
	return str(data.get("title", "MISSION"))


## Laufende Countdowns mit "show" für die Anzeige: [{"text", "left"}] in der Reihenfolge, in der sie gestartet wurden.
## Nach dem Ende keiner mehr – ein stehengebliebener Countdown über der Nachbesprechung sähe aus wie ein Fehler.
func visible_timers() -> Array[Dictionary]:
	var shown: Array[Dictionary] = []
	if ended:
		return shown
	for timer: Dictionary in timers.values():
		if bool(timer["running"]) and bool(timer["show"]):
			shown.append({"text": str(timer["text"]), "left": float(timer["left"])})
	return shown


## Während einer Zwischensequenz keine Zielmarken (die Regie zeigt, was sie zeigen will).
func set_markers_visible(shown: bool) -> void:
	_markers_shown = shown
	for marker: Dictionary in _markers:
		var node: Node3D = marker["node"]
		if is_instance_valid(node):
			node.visible = shown


## Ist diese Figur Ziel des aktuellen Ziels (DEAD/PERSUADED)? Dann bekommt sie eine Marke, sobald sie erscheint.
func _is_goal_target(id: String) -> bool:
	if current_goal >= goals.size():
		return false
	for cond: Dictionary in goals[current_goal]["def"].get("when", []):
		var kind := str(cond.get("if", ""))
		if (kind == MissionData.COND_DEAD or kind == MissionData.COND_PERSUADED) and str(cond.get("unit", "")) == id:
			return true
	return false


## Manche Kampagnenziele zählen einzelne Schalter oder Evakuierungen über Regeln.
## Nur die noch offenen, freigeschalteten Wege zum aktuellen Ziel markieren.
func _active_guides() -> Array:
	var ids := []
	if current_goal >= goals.size() or str(data.get("campaign", "")) == "":
		return ids
	for goal: Dictionary in goals[current_goal]["def"].get("when", []):
		var kind := str(goal.get("if", ""))
		if kind not in [MissionData.COND_COUNTER, MissionData.COND_FLAG] or goal.get("not", false):
			continue
		for state: Dictionary in _rules:
			var rule: Dictionary = state["def"]
			if not state["enabled"] or state["fired"] or not rule.get("once", true):
				continue
			for action: Dictionary in rule.get("do", []):
				if action.get("do") != kind or action.get(kind) != goal.get(kind):
					continue
				if kind == MissionData.COND_COUNTER and (action.get("op") != "add" or float(action.get("value", 0)) <= 0):
					continue
				var spatial := false
				for c: Dictionary in rule.get("when", []):
					if c.get("if") == MissionData.COND_FLAG and not _check(c):
						spatial = false
						break
					if c.get("if") in [MissionData.COND_TOUCHED, MissionData.COND_IN_ZONE] and not c.get("not", false):
						spatial = true
				if spatial:
					ids.append(rule["id"])
				break
	return ids


func _marker_conditions() -> Array:
	var conditions: Array = goals[current_goal]["def"].get("when", []).duplicate()
	if not _guide_rules.is_empty():
		for state: Dictionary in _rules:
			var rule: Dictionary = state["def"]
			if rule.get("id") in _guide_rules:
				for c: Dictionary in rule.get("when", []):
					if c.get("if") in [MissionData.COND_TOUCHED, MissionData.COND_IN_ZONE] and not c.get("not", false):
						conditions.append(c)
	return conditions


## ZIELMARKEN des aktuellen Ziels: eine rote Raute über jeder Figur, die fallen oder bekehrt werden soll (durch
## Wände sichtbar wie die Nummern der Agenten), ein Ring um jede Zone, die erreicht werden soll, eine Raute über
## der Waffe, die geholt werden soll, eine Raute über dem Objekt, das zerstört/getroffen (rot) oder erreicht (cyan)
## werden soll – "DESTROY OBJECT 3F9A" sagt dem Spieler sonst nicht, welches. ABLIEFERN (DELIVERED): der Ring um die
## Zielzone und die Raute über dem Gegenstand, solange er irgendwo am Boden liegt (getragen: weg – der Spieler weiß, wer
## ihn hat). Mehr nicht – kein Pfeil am Bildrand, keine Legende.
func _refresh_markers() -> void:
	_clear_markers()
	if ended or current_goal >= goals.size() or not Modes.allows(game_mode, "fail_goals"):   # EIN REGELWERK (E-R) (2026-11-23), M12
		return
	for cond: Dictionary in _marker_conditions():
		if bool(cond.get("not", false)):
			# „DEFUSE THE BOMB OF 5F75“ (NOT BOMB IS ARMED, 2026-10-19): Raute über seiner scharfen REMOTE EXPLOSIVE – das Paket ist
			# aus der Spielkamera nur ein roter Punkt. Sie erscheint, sobald er anheftet (_update_markers fragt jedes Bild).
			if str(cond.get("if", "")) == MissionData.COND_BOMB_ARMED:
				var mark := _diamond(_marker_mat())
				add_child(mark)
				mark.scale = Vector3.ONE * 0.7
				_markers.append({"node": mark, "unit": null, "bomb": str(cond.get("unit", "")), "kind": "bomb"})
			continue
		match str(cond.get("if", "")):
			MissionData.COND_DEAD, MissionData.COND_PERSUADED:
				var u: Unit = units.get(str(cond.get("unit", "")))
				# Keine Raute über der MILIZ-SPINNE (Nutzer 2026-10-05: „warum ist über der Spinne diese Markierung? wir sind
				# hier nicht bei Sims“) – sie trägt ihren Lebensbalken (target_info) und ist ohnehin nicht zu übersehen.
				if u != null and u.spawned and _alive(u.person) and u.kind != MissionData.KIND_SPIDER:
					_add_marker(_diamond(_marker_mat()), u, "persuade" if str(cond.get("if", "")) == MissionData.COND_PERSUADED else "kill")
			MissionData.COND_IN_ZONE:
				# Minikarte: Agenten in die Zone = Abholpunkt (Ring), eine bestimmte Figur = Begleitauftrag (Ring + ihr Punkt)
				var who := str(cond.get("who", "any_agent"))
				var escort: Unit = units.get(who)
				_add_zone_ring(str(cond.get("zone", "")), "escort" if escort != null else "extract")
				if escort != null and not _markers.any(func(m: Dictionary): return m.get("escort") == escort):
					_markers.append({"node": null, "unit": null, "escort": escort, "kind": "escort"})
			MissionData.COND_TAKEN, MissionData.COND_DELIVERED:
				# Die Raute folgt dem Gegenstand (_update_markers) – nach einem SPAWN taucht sie mit ihm auf
				var item_id := str(cond.get("item", ""))
				var deliver := str(cond.get("if", "")) == MissionData.COND_DELIVERED
				if items.has(item_id) and (deliver or not _item_taken(item_id)):
					var mark := _diamond(_item_mat())
					add_child(mark)
					mark.scale = Vector3.ONE * 0.7
					_markers.append({"node": mark, "unit": null, "item": item_id, "deliver": deliver, "kind": "item"})
				if deliver:
					_add_zone_ring(str(cond.get("zone", "")), "deliver")
			MissionData.COND_DESTROYED, MissionData.COND_DAMAGED, MissionData.COND_TOUCHED:
				var id := str(cond.get("object", ""))
				if objects.has_object(id) and not objects.is_destroyed(id):
					var reach := str(cond.get("if", "")) == MissionData.COND_TOUCHED
					var mark := _diamond(_reach_mat() if reach else _marker_mat())
					add_child(mark)
					_markers.append({"node": mark, "unit": null, "object": id, "lift": _object_lift(id), "kind": "reach" if reach else "destroy"})
			MissionData.COND_HQ_DOWN:
				# Raute über dem Radar einer bestimmten Zentrale (ANY/ALL: keine – welche, entscheidet der Spieler)
				var faction := str(cond.get("faction", MissionData.HQ_ANY))
				if MissionData.HQ_FACTIONS.has(faction):
					var mark := _diamond(_marker_mat())
					add_child(mark)
					_markers.append({"node": mark, "unit": null, "hq": faction, "kind": "destroy",
						"what": str(cond.get("what", MissionData.HQ_SUPPLY_CUT))})
	set_markers_visible(_markers_shown)
	_update_markers()   # Objektmarken gleich an ihren Platz, nicht erst im nächsten Bild


## Ring um eine Zone (IN_ZONE, DELIVERED); unbekannte Zone: nichts
func _add_zone_ring(zone_id: String, kind := "extract") -> void:
	for marker: Dictionary in _markers:
		if marker.get("zone_id") == zone_id:
			return
	var zone: Dictionary = zones.get(zone_id, {})
	if zone.is_empty():
		return
	var ring := _ring(float(zone.get("radius", 6.0)))
	add_child(ring)
	var center := MissionData.v3(zone.get("pos"))
	var at := center + Vector3.UP * 0.08
	if Terrain.active and _ground_zone(zone, center):
		# am Hang: auf den Boden und in dessen Neigung (flach läge der Ring halb im Hügel)
		at.y = Terrain.ground_at(center.x, center.z) + 0.08
		ring.quaternion = Quaternion(Vector3.UP, Terrain.normal_at(center.x, center.z))
	ring.global_position = at
	_markers.append({"node": ring, "unit": null, "kind": kind, "zone_id": zone_id, "radius": float(zone.get("radius", 6.0))})


func _add_marker(node: Node3D, u: Unit, kind := "kill") -> void:
	add_child(node)
	_markers.append({"node": node, "unit": u, "kind": kind})
	_update_markers()


func _clear_markers() -> void:
	for marker: Dictionary in _markers:
		var node: Node3D = marker["node"]
		if is_instance_valid(node):
			node.queue_free()
	_markers.clear()


func _update_markers() -> void:
	if _markers.is_empty():
		return
	var bob := sin(Time.get_ticks_msec() * 0.004) * 0.12
	for marker: Dictionary in _markers:
		var node: Node3D = marker["node"]
		if not is_instance_valid(node):
			continue
		var u = marker["unit"]
		if u != null:
			var person = u.person
			if not _alive(person) or person.persuaded_by != null:
				node.visible = false
				continue
			var height: float = person.body_height
			node.global_position = person.global_position + Vector3.UP * (height + MARKER_LIFT + bob)
			node.visible = _markers_shown and person.visible
			node.rotate_y(0.04)
		elif marker.has("item"):
			# über dem Gegenstand am Boden – er kann wandern (abgelegt, mit dem Träger gefallen, vom Sog geschleudert).
			# TAKEN: aufgehoben = erledigt. DELIVERED: getragen oder nirgends = weg (der Ring der Zone zeigt den Weg).
			var item_id := str(marker["item"])
			var where: Dictionary = {}
			if bool(marker.get("deliver", false)) or not _item_taken(item_id):
				where = item_position(item_id)
			var holder = where.get("carrier") if not where.is_empty() else null
			if where.is_empty() or (holder != null and holder.has_method("set_disguised")):
				node.visible = false
			elif holder != null:
				# In der Hand einer FIGUR (Auftrag): Die Raute zeigt dem Spieler, wer ihn hat – über dem Kopf wie bei Zielfiguren
				node.global_position = (where["pos"] as Vector3) + Vector3.UP * (float(holder.body_height) + MARKER_LIFT)
				node.visible = _markers_shown and bool(holder.visible)
				node.rotate_y(0.03)
			else:
				node.global_position = (where["pos"] as Vector3) + Vector3.UP * 1.1
				node.visible = _markers_shown
				node.rotate_y(0.03)
		elif marker.has("hq"):
			# über dem Radar; erledigt oder Zentrale (noch) nicht da: weg
			var squads = _faction_squads()
			var key := str(marker["hq"])
			var point: Vector3 = squads.radar_point(key) if squads != null else Vector3.INF
			if not point.is_finite() or _hq_matches(squads.hq_state(key), str(marker["what"])):
				node.visible = false
			else:
				node.global_position = point + Vector3.UP * (3.2 + MARKER_LIFT + bob)
				node.visible = _markers_shown
				node.rotate_y(0.04)
		elif marker.has("bomb"):
			# über der scharfen REMOTE EXPLOSIVE der Figur (fährt am Wagen mit); keine (noch nicht angeheftet, entschärft): weg
			var bombs = _remote_bombs()
			var at: Vector3 = bombs.mission_bomb_point(str(marker["bomb"])) if bombs != null else Vector3.INF
			if not at.is_finite():
				node.visible = false
			else:
				node.global_position = at + Vector3.UP * (1.1 + bob)
				node.visible = _markers_shown
				node.rotate_y(0.04)
		elif marker.has("object"):
			# folgt der Mitte (ein Tor sinkt, die Raute mit); versteckt oder zerstört: weg
			var id := str(marker["object"])
			if objects.is_destroyed(id) or not objects.is_shown(id):
				node.visible = false
			else:
				var center: Vector3 = objects.position_of(id)
				node.global_position = center + Vector3.UP * (float(marker["lift"]) + bob)
				node.visible = _markers_shown
				node.rotate_y(0.04)


## ZIELE FÜR DIE MINIKARTE (Nutzer 2026-10-28: „grüner Punkt = entführen, rot = töten, usw., Kreis für den Extraktionspunkt“):
## [{"kind", "pos", "radius"}] aus denselben Marken wie in der Welt. kind: kill, persuade, escort, item, destroy, reach, bomb,
## extract/deliver/escort-Zone (mit "radius"). Figuren direkt (auch im Wagen), alles andere nur, solange seine Raute steht.
## AGGRESSIONS-REGLER (agent_stance.gd): Figuren, die kein Agent von selbst angreifen darf – die Ziele zum Bekehren und Begleiten des
## aktuellen Ziels (dieselben Marken wie die Rauten und die Minikarte).
func protected_people() -> Array:
	var out: Array = []
	for marker: Dictionary in _markers:
		var kind := str(marker.get("kind", ""))
		if kind != "persuade" and kind != "escort":
			continue
		var u = marker.get("escort") if marker.has("escort") else marker.get("unit")
		if u != null and u.person != null and is_instance_valid(u.person):
			out.append(u.person)
	return out


func minimap_marks() -> Array:
	var out: Array = []
	if ended:
		return out
	for marker: Dictionary in _markers:
		var kind := str(marker.get("kind", ""))
		var u = marker.get("unit")
		if marker.has("escort"):
			u = marker["escort"]
		if u != null:
			var person = u.person
			if _alive(person) and (kind == "escort" or person.persuaded_by == null):
				out.append({"kind": kind, "pos": person.global_position})
			continue
		var node: Node3D = marker["node"]
		if not is_instance_valid(node) or (not node.visible and _markers_shown):
			continue
		if marker.has("radius"):
			out.append({"kind": kind, "pos": node.global_position, "radius": float(marker["radius"])})
		else:
			out.append({"kind": kind, "pos": node.global_position})
	return out


## Wie hoch über der Objektmitte (position_of) die Raute schwebt: bis knapp über die Oberkante des sichtbaren Modells
## plus MARKER_LIFT. Einmal beim Setzen der Marke gemessen, nur an den Meshes (eine Laterne trägt ein Licht, dessen AABB
## seine Reichweite ist) – owned = false, denn die Kinder des Stadtbaus haben keinen Besitzer, und find_children
## übersähe sie sonst.
func _object_lift(id: String) -> float:
	var top := 0.5
	var node: Node3D = objects.node_of(id)
	if node != null:
		var center: Vector3 = objects.position_of(id)
		var meshes: Array[Node] = node.find_children("*", "MeshInstance3D", true, false)
		if node is MeshInstance3D:
			meshes.append(node)
		for child: Node in meshes:
			var mesh := child as MeshInstance3D
			var box: AABB = mesh.global_transform * mesh.get_aabb()
			top = maxf(top, box.end.y - center.y)
	return top + MARKER_LIFT


func _diamond(material: Material) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.5
	mesh.bottom_radius = 0.0
	mesh.height = 0.85
	mesh.radial_segments = 4
	mesh.rings = 1
	var node := MeshInstance3D.new()
	node.name = "MissionMarker"
	node.mesh = mesh
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


func _ring(radius: float) -> MeshInstance3D:
	var mesh := TorusMesh.new()
	mesh.inner_radius = maxf(radius - 0.14, 0.1)
	mesh.outer_radius = maxf(radius, 0.2)
	mesh.rings = 64
	mesh.ring_segments = 4
	var node := MeshInstance3D.new()
	node.name = "MissionZone"
	node.mesh = mesh
	node.scale = Vector3(1.0, 0.25, 1.0)   # flach auf dem Boden
	node.material_override = _zone_mat()
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


## UNSHADED mit Farbe als Albedo: Ein unbeleuchtetes Material verwirft EMISSION (led-walls-Erkenntnis) – so
## leuchtet die Marke auch nachts in ihrer Farbe.
static func _flat_material(color: Color, through_walls: bool) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.no_depth_test = through_walls
	mat.render_priority = Material.RENDER_PRIORITY_MAX if through_walls else 0
	return mat


func _marker_mat() -> StandardMaterial3D:
	if _marker_material == null:
		_marker_material = _flat_material(Color(COL_TARGET, 0.9), true)
	return _marker_material


func _zone_mat() -> StandardMaterial3D:
	if _zone_material == null:
		_zone_material = _flat_material(Color(COL_ZONE, 0.75), false)
	return _zone_material


func _item_mat() -> StandardMaterial3D:
	if _item_material == null:
		_item_material = _flat_material(Color(COL_ITEM, 0.9), true)
	return _item_material


## Raute über einem Objekt, das erreicht werden soll (TOUCHED): Farbe der Zonen, aber durch Wände sichtbar wie die Figuren
func _reach_mat() -> StandardMaterial3D:
	if _reach_material == null:
		_reach_material = _flat_material(Color(COL_ZONE, 0.9), true)
	return _reach_material


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()



# ==============================================================================
#  MULTIPLAYER STUFE 4 (2026-11-18): Koop in Missionen, Ergebnis je Spieler, Puppen-Runner (VERTRAG mp4 3.3–3.7)
# ==============================================================================
# Im Einzelspieler (net_mode "") wird keine dieser Funktionen gerufen – ausser _team_agents/_give_agents, die dann genau
# main.squad.agents zurückgeben (dasselbe Array, gleiche Reihenfolge).
# HOST: rechnet die Mission wie im Einzelspieler; Änderungen gehen über den Partie-Kanal an den Mitspieler (net_session.send_match):
#   obj (Zielstand, Countdowns, Träger), msg/ban (Meldung/Durchsage), cut/cut_skip (Zwischensequenz), snd (Ton/Musik), units
#   (Figuren-Kennung -> Netz-ID), over (Ende). Ende: _net_record bucht je Spieler über NetWallets (beim Besitzer), dann over an alle,
#   mission_ended lokal, net_session.match_over (RESULTS).
# MITSPIELER (net_puppet): kein _evaluate, kein Figurentakt; _process ruht (set_process(false)), der Takt läuft über NetPuppetTick
#   (Marken, Countdown-Anzeige, Wagen-Griffe, spätes Binden). net_on_match wendet die Nachrichten an.

## „Den Trupp“ (Regel A9): Einzelspieler und VERSUS main.squad.agents (dasselbe Array), KOOP alle Agenten aller Koop-Trupps
## (Squads.all_agents – Trupp 1 Agent 1..4, Trupp 2 …).
## EIN REGELWERK (E-R) (2026-11-23): SEITE statt net_mode. Ein Trupp → main.squad.agents. Sonst das Team von Trupp 1 (Squads.squads()[0], beim Host
## main.squad): gehören ALLE Trupps dazu → Squads.all_agents() (dauerhaftes Array, = Koop); ist Trupp 1 allein darin → seine
## agents (dasselbe Array, = Versus); sonst (erst ab E2) ein neues Array der Agenten aller Trupps dieses Teams. Nie [] mit Register.
func _team_agents() -> Array:
	var list: Array = Squads.squads()
	if list.size() <= 1:
		return main.squad.agents
	var team := int(list[0].team)
	var mates := 0
	for sq: Variant in list:
		if int(sq.team) == team:
			mates += 1
	if mates == list.size():
		return Squads.all_agents()
	if mates == 1:
		return list[0].agents
	var out: Array = []
	for sq: Variant in list:
		if int(sq.team) == team:
			out.append_array(sq.agents)
	return out


## GIVE (Regel A9): Trupp 1 (= main.squad beim Host und im Einzelspieler); ist er im Koop ganz tot, der nächste Trupp mit Lebenden.
## EIN REGELWERK (E-R) (2026-11-23): SEITE statt net_mode – ein Trupp → main.squad.agents; sonst der erste Trupp mit Lebenden im Team von Trupp 1
## (Trupp 1 zuerst; Koop: jeder Trupp, Versus: nur Trupp 1), sonst main.squad.agents. Wirkung allein, Koop, Versus = vorher.
func _give_agents() -> Array:
	var list: Array = Squads.squads()
	if list.size() <= 1:
		return main.squad.agents
	var team := int(list[0].team)
	for sq: Variant in list:
		if int(sq.team) != team:
			continue
		for agent: Variant in sq.agents:
			if agent != null and is_instance_valid(agent) and agent.is_alive():
				return sq.agents
	return main.squad.agents


## Versus 0.9 (E1) Nacharbeit 2 (2026-11-22): OPEN CITY (Versus auf der FREE-ROAM-Karte) übernimmt KEINE Regel der Karte – setup legt
## sie gar nicht an (auch nicht für _switch_rule/opening_cutscene); missions/free_roam.json bleibt unverändert. Im Versus darf nur
## laufen, was die Stadt für BEIDE Spieler gleich betrifft. Geprüft, was die Datei hat:
##   INTRO (9755): start → message „Destroy the Militia barracks. J: jobs · H: HQ“ – Ziel, Aufträge und HQ gibt es im Versus nicht.
##   RESTRICTED AREA (392F): in_zone any_agent (14D8/E52F) → message, spawn 4 Soldaten (flash), alarm. „any_agent“ ist im Versus nur
##     main.squad (Spieler 1, _team_agents), und ALARM jagt nur ihn (_hunt → _nearest_agent): einseitig. Ohne die Regel erscheinen die
##     4 Reservisten (spawn "script") nicht; die 4 Wachen (spawn "start") stehen und kämpfen über npc_combat wie bisher (für beide gleich).
##   Ziel (hq_down militia) und Niederlage (agents_dead) liefen im Versus schon nicht (_evaluate, objective_lines, _refresh_markers).
##   Zähler, Countdowns, Sequenzen, Gegenstände, Objekte: hat die Karte keine. Die Zonen bleiben ohne Regel wirkungslos.
## Andere Versus-Karten (missions/mp, TYCHO DUEL: 0 Regeln), Koop und Einzelspieler: unverändert.
## EIN REGELWERK (E-R) (2026-11-23), M14: Modusregel „free_roam_rules“ (aus nur in ELIMINATION) statt net_mode; umbenannt aus _vs_skip_map_rules.
func _skip_map_rules() -> bool:
	return free_roam and not Modes.allows(game_mode, "free_roam_rules")


## Lokaler Spieler (1 = Host)
static func _local_player() -> int:
	return int(Squads.LOCAL_PLAYER)


## Die Netz-Sitzung (untypisiert) oder null
func _net():
	if main == null or not is_instance_valid(main) or not main.has_method("net_session"):
		return null
	return main.call("net_session")


## Host: Nachricht über den Partie-Kanal (player 0 = alle Mitspieler). Ohne Sitzung oder ohne send_match: nichts.
func _net_send(player: int, d: Dictionary) -> void:
	if net_mode == "" or net_puppet:
		return
	var net = _net()
	if net != null and net.has_method("send_match"):
		net.call("send_match", player, d)


## In setup (beide Rollen, nur Mehrspieler): Rolle der Zwischensequenz; der Mitspieler hängt sich an match_message.
func _net_setup() -> void:
	var client := bool(main.get("net_client"))
	cutscenes.set("net_role", 2 if client else 1)
	if client:
		var net = _net()
		if net != null and net.has_signal("match_message") and not _net_connected:
			net.connect("match_message", net_on_match)
			_net_connected = true


## In begin (nur Mehrspieler). Mitspieler: Puppen-Runner. Host: Signale an den Partie-Kanal, alles einmal schicken.
func _net_begin() -> void:
	if net_puppet:
		set_process(false)   # _process bleibt wörtlich der des Einzelspielers – der Puppen-Takt läuft über NetPuppetTick
		var tick := NetPuppetTick.new()
		tick.name = "NetPuppetTick"
		tick.runner = self
		add_child(tick)
		if orders != null:
			orders.process_mode = Node.PROCESS_MODE_DISABLED   # Aufträge führt der Host
		_net_bind_units()
		return
	if not objectives_changed.is_connected(_net_host_changed):
		objectives_changed.connect(_net_host_changed)
		message_posted.connect(_net_on_msg)
		banner_posted.connect(_net_on_ban)
	_net_host_changed()
	_net_host_loop()


## Host: Ziele/Figuren haben sich geändert (objectives_changed) – neue Figuren-IDs und den Zielstand schicken
func _net_host_changed() -> void:
	var map := _net_units_map()
	if not map.is_empty():
		_net_send(0, {"k": "units", "map": map})
	_net_send_obj()


func _net_on_msg(text: String) -> void:
	_net_send(0, {"k": "msg", "t": text})


func _net_on_ban(text: String) -> void:
	_net_send(0, {"k": "ban", "t": text})


## Host: Träger der Missionsgegenstände im Sekundentakt vergleichen (kein Code je Bild); geändert -> obj
func _net_host_loop() -> void:
	while not _gone and not ended:
		await get_tree().create_timer(NET_CARRIER_CHECK, false).timeout
		if _gone or ended:
			return
		if _net_carriers_now() != _net_carriers_sent or _net_taken_now() != _net_taken_sent:
			_net_send_obj()


## Host: Zielstand (Tabelle 7 „obj“): cur, done je Ziel, Countdowns, Träger {Gegenstand: Netz-ID}
func _net_send_obj() -> void:
	if net_mode == "" or net_puppet:
		return
	var done: Array = []
	for goal: Dictionary in goals:
		done.append(bool(goal["done"]))
	var t := {}
	for key: Variant in timers.keys():
		var timer: Dictionary = timers[key]
		t[str(key)] = {"left": float(timer.get("left", 0.0)), "show": bool(timer.get("show", true)),
			"text": str(timer.get("text", "")), "running": bool(timer.get("running", false)),
			"expired": bool(timer.get("expired", false))}
	_net_carriers_sent = _net_carriers_now()
	_net_taken_sent = _net_taken_now()
	_net_send(0, {"k": "obj", "cur": current_goal, "done": done, "timers": t, "carriers": _net_carriers_sent.duplicate(),
		"taken": _net_taken_sent.duplicate(), "guides": _guide_rules.duplicate(), "progress": [_goal_progress.x, _goal_progress.y]})


func _net_taken_now() -> Array:
	var out: Array = []
	for id: Variant in items.keys():
		if _item_taken(str(id)):
			out.append(str(id))
	return out


func _net_carriers_now() -> Dictionary:
	var out := {}
	for id: Variant in items.keys():
		var carrier = _carrier_of(str(id))
		var nid := NetIds.of(carrier)
		if nid != 0:
			out[str(id)] = nid
	return out


## Host: Figuren-Kennung -> Netz-ID der erschienenen Missionsfiguren, nur neue/geänderte (Wagen: die ID des Wagens, Spinne: ihres
## Knotens bzw. ihres Eintrags)
func _net_units_map() -> Dictionary:
	var map := {}
	for id: Variant in units.keys():
		var u: Unit = units[id]
		if not u.spawned:
			continue
		var nid := 0
		if u.kind == MissionData.KIND_POLICE_VEHICLE:
			nid = NetIds.of(u.vehicle)
		else:
			nid = NetIds.of(u.person)
			if nid == 0 and u.person != null and is_instance_valid(u.person):
				nid = NetIds.of(u.person.get("spider"))
		if nid == 0 or int(_net_units_sent.get(str(id), 0)) == nid:
			continue
		map[str(id)] = nid
		_net_units_sent[str(id)] = nid
	return map


## Mitspieler: eine Nachricht des Hosts (match_message). Fremde Arten (book, pen, v_fog …) gehören anderen Empfängern.
func net_on_match(d: Dictionary) -> void:
	if _gone or main == null or not bool(main.get("net_client")):
		return
	match str(d.get("k", "")):
		"obj":
			_net_apply_obj(d)
		"msg":
			post_message(str(d.get("t", "")))
		"ban":
			banner_posted.emit(str(d.get("t", "")))
		"cut":
			var scene := MissionData.find(data, "cutscenes", str(d.get("id", "")))
			if not scene.is_empty() and not ended:
				cutscenes.play(scene)
		"cut_skip":
			if cutscenes.has_method("net_skip"):
				cutscenes.call("net_skip")
		"snd":
			_net_play(d.get("action"))
		"units":
			var map: Variant = d.get("map")
			if map is Dictionary:
				for key: Variant in (map as Dictionary).keys():
					if units.has(str(key)):
						_net_unit_nids[str(key)] = int((map as Dictionary)[key])
				_net_bind_units()
		"over":
			net_over(d)
		"act":
			_net_act(d.get("a"))   # Versus 0.9 (E1) (2026-11-22), 6.5: Regelaktion des Hosts (Koop und Versus)


## Versus 0.9 (E1) (2026-11-22), Vertrag e1 6.5 – Mitspieler: dasselbe Bild bzw. dieselbe Bewegung wie die Regelaktion des Hosts
## ("act"), lokal, ohne Schaden und ohne Warten: MOVE OBJECT (objects.move – das Tor fährt auch hier), SPAWN/REMOVE nur der Teil
## objects (_show_object, Blitz wie beim Host), SHAKE (camera_rig.shake/rumble) und EXPLODE nur der Krater am Objektfuß – Feuerball,
## Knall und Schaden kommen schon über EXPLODE des Ereignisbusses bzw. rechnet der Host. Fremde Arten: nichts.
func _net_act(action: Variant) -> void:
	if not (action is Dictionary) or objects == null:
		return
	var a: Dictionary = action
	match str(a.get("do", "")):
		MissionData.ACT_MOVE_OBJECT:
			var id := str(a.get("object", ""))
			if objects.has_object(id):
				objects.move(id, MissionData.v3(a.get("offset")), float(a.get("turn", 0.0)),
					maxf(float(a.get("seconds", 2.0)), 0.0), str(a.get("ease", MissionData.EASE_SMOOTH)), bool(a.get("back", false)))
		MissionData.ACT_SPAWN, MissionData.ACT_REMOVE:
			var shown := str(a.get("do", "")) == MissionData.ACT_SPAWN
			var flash := str(a.get("effect", MissionData.EFFECT_NONE)) == MissionData.EFFECT_FLASH
			for id in _list(a, "objects"):
				_show_object(str(id), shown, flash)
		MissionData.ACT_SHAKE:
			var strength := maxf(float(a.get("strength", 1.0)), 0.0)
			var seconds := maxf(float(a.get("seconds", 1.0)), 0.0)
			if main.camera_rig != null:
				main.camera_rig.shake(strength)
				if seconds > 0.0:
					main.camera_rig.rumble(strength, seconds)
		MissionData.ACT_EXPLODE:
			var id := str(a.get("object", ""))
			if bool(a.get("crater", true)) and str(a.get("where", MissionData.WHERE_ZONE)) == MissionData.WHERE_OBJECT \
					and objects.has_object(id) and main.combat != null:
				var radius := maxf(float(a.get("radius", 6.0)), MIN_BLAST_RADIUS)
				main.combat._crater_at(objects.foot_of(id) + Vector3.UP * 0.2, radius)


func _net_apply_obj(d: Dictionary) -> void:
	var changed := false
	var guides: Variant = d.get("guides", [])
	if guides is Array and guides.size() <= _rules.size() and guides != _guide_rules:
		_guide_rules = guides.duplicate()
		changed = true
	var progress: Variant = d.get("progress")
	_goal_progress = Vector2i.ZERO
	if progress is Array and progress.size() == 2 and progress[0] is int and progress[1] is int:
		var total := clampi(progress[1], 0, 9999)
		_goal_progress = Vector2i(clampi(progress[0], 0, total), total)
	var done: Variant = d.get("done", [])
	for i in goals.size():
		var now: bool = done is Array and i < (done as Array).size() and bool((done as Array)[i])
		if bool(goals[i]["done"]) != now:
			goals[i]["done"] = now
			changed = true
	var cur := clampi(int(d.get("cur", current_goal)), 0, goals.size())
	if cur != current_goal:
		current_goal = cur
		changed = true
	var t: Variant = d.get("timers")
	if t is Dictionary:
		var fresh := {}
		for key: Variant in (t as Dictionary).keys():
			var e: Variant = (t as Dictionary)[key]
			if e is Dictionary:
				var ed: Dictionary = e
				fresh[str(key)] = {"left": float(ed.get("left", 0.0)), "show": bool(ed.get("show", true)),
					"text": str(ed.get("text", "")), "running": bool(ed.get("running", false)),
					"expired": bool(ed.get("expired", false))}
		timers = fresh
	var c: Variant = d.get("carriers")
	if c is Dictionary:
		_net_carriers = (c as Dictionary).duplicate()
	var taken: Variant = d.get("taken")
	if taken is Array:
		var now := {}
		for id: Variant in (taken as Array):
			now[str(id)] = true
		if now.size() != _net_taken.size():
			changed = true   # TAKEN-Raute verschwindet mit dem Aufheben
		_net_taken = now
	if changed and started and not ended:
		_refresh_markers()
	objectives_changed.emit()


## Mitspieler: Ton/Musik einer Aktion des Hosts (snd)
func _net_play(action: Variant) -> void:
	if not (action is Dictionary) or audio == null:
		return
	var a: Dictionary = action
	match str(a.get("do", "")):
		MissionData.ACT_SOUND:
			_play_sound(a)
		MissionData.ACT_MUSIC:
			audio.set_music(str(a.get("file", "")), maxf(float(a.get("fade", 1.5)), 0.0), bool(a.get("loop", true)))


## Mitspieler: Figuren an die Puppen des Hosts binden (NetIds.find); was noch fehlt, versucht der Puppen-Takt erneut
func _net_bind_units() -> void:
	var bound := false
	for id: Variant in _net_unit_nids.keys():
		var u: Unit = units.get(str(id))
		if u == null:
			_net_unit_nids.erase(id)
			continue
		var obj = NetIds.find(int(_net_unit_nids[id]))
		if obj == null:
			continue
		if u.kind == MissionData.KIND_POLICE_VEHICLE:
			u.vehicle = obj
		else:
			var node := _net_node_of(obj)
			if node == null:
				continue
			u.person = node
		u.spawned = true
		u.spawning = false
		_net_unit_nids.erase(id)
		bound = true
	if bound and started and not ended:
		_refresh_markers()
		objectives_changed.emit()


static func _net_node_of(obj) -> Node3D:
	if obj is Node3D and is_instance_valid(obj):
		return obj as Node3D
	if obj is Object and is_instance_valid(obj):
		var n: Variant = (obj as Object).get("node")
		if n is Node3D and is_instance_valid(n):
			return n as Node3D
	return null


## Mitspieler: Träger eines Missionsgegenstands laut Host (obj.carriers), sonst null
func _net_carrier(id: String):
	var nid := int(_net_carriers.get(id, 0))
	if nid == 0:
		return null
	return _net_node_of(NetIds.find(nid))


## Mitspieler: Takt je Bild (NetPuppetTick) – nur Anzeige: Wagen-Griffe, Marken, Countdown herunterzählen, spätes Binden
func _net_puppet_process(delta: float) -> void:
	if not _vehicles.is_empty():
		_follow_vehicles()
	if not started:
		return
	_update_markers()
	if ended:
		return
	clock += delta
	for timer: Dictionary in timers.values():
		if bool(timer.get("running", false)):
			timer["left"] = maxf(float(timer.get("left", 0.0)) - delta, 0.0)
	if not _net_unit_nids.is_empty():
		_net_bind_tick -= delta
		if _net_bind_tick <= 0.0:
			_net_bind_tick = NET_BIND_TICK
			_net_bind_units()


## Host: Zwischensequenz übersprungen (cutscene_player._input) – der Mitspieler bricht seine ab
func net_cut_skip() -> void:
	_net_send(0, {"k": "cut_skip"})


## Gürtel-Ladungen aus einer Ausrüstungsliste mit Marken (main._place_net_squads, Kampagnenmission)
func net_apply_belt(agent, list: Variant) -> void:
	if agent == null or not is_instance_valid(agent) or not (list is Array):
		return
	_apply_carried_belt(agent, BriefingData.belt_charges(list))


## Koop (Host, 5 Hz aus _evaluate): Ist der ganze Trupp eines Spielers gefallen, aber nicht alle, sieht nur er einmal
## SQUAD LOST – YOUR PARTNER FIGHTS ON (post_for an seinen Trupp). Die Niederlage kommt erst mit AGENTS_DEAD aller (_team_agents).
func _net_squads_lost() -> void:
	var lost: Array = []
	var alive_any := false
	for sq: Variant in Squads.squads():
		var alive := false
		for agent: Variant in sq.agents:
			if agent != null and is_instance_valid(agent) and agent.is_alive():
				alive = true
				break
		if alive:
			alive_any = true
		elif not _net_lost_squads.has(int(sq.player)):
			lost.append(sq)
	if not alive_any:
		return
	for sq: Variant in lost:
		_net_lost_squads[int(sq.player)] = true
		_post_banner(NET_SQUAD_LOST_TEXT, NET_SQUAD_LOST_COLOR, sq.agents)


## Spieler der Partie, die noch da sind: der lokale (Host) und die verbundenen Mitspieler aus START
func _net_players() -> Array:
	var out: Array = [_local_player()]
	var listed := {}
	var start: Variant = main.get("net_start")
	if start is Dictionary:
		for e: Variant in ((start as Dictionary).get("players", []) as Array):
			if e is Dictionary:
				listed[int((e as Dictionary).get("player", 0))] = true
	var net = _net()
	if net != null and net.has_method("remote_players"):
		for p: Variant in net.call("remote_players"):
			if listed.has(int(p)) and not out.has(int(p)):
				out.append(int(p))
	return out


## Host, Ende im Koop: je Spieler (nicht gegangen) EINE Buchung beim Besitzer (NetWallets.book): Mission mit Profil-Wirkung =
## result (Fakten, Regeln wie _record_result im Profil des Besitzers), FREE ROAM = coop (Statistik). runner.result = eigenes Ergebnis.
func _net_record(p_won: bool) -> void:
	var wallets = main.get("net_wallets")
	var profile_mission := not free_roam and not from_editor
	var key := Profiles.mission_key(path)
	var local := _local_player()
	for p: Variant in _net_players():
		var player := int(p)
		var b: Dictionary
		if profile_mission:
			b = {"k": "result", "facts": net_result_facts(player, p_won)}
		else:
			b = {"k": "coop", "key": key, "won": p_won}
		if wallets == null or not is_instance_valid(wallets) or not wallets.has_method("book"):
			push_warning("Mehrspieler: NetWallets fehlt – Ergebnis für Spieler %d nicht gebucht" % player)
			continue
		var res: Variant = wallets.call("book", player, b)
		if player == local and res is Dictionary and (res as Dictionary).get("result") is Dictionary:
			result = (res as Dictionary)["result"]


## FAKTEN eines Spielers für Profiles.result_from_facts (VERTRAG mp4 5.4): Zeit, Kampagne, Strafen des Spielers, je Platz
## {slot, alive, limited, catalog_kit, loadout, kit} und sein Kassenbuch (CyberLabs.take_pending_of – leert es). Dazu rates
## (Strafsätze für die Abrechnung am Endschirm). Nur Werte, keine Knoten.
func net_result_facts(player: int, p_won: bool) -> Dictionary:
	var counts := {}
	var penalty := 0
	if penalties != null:
		var totals: Variant = penalties.call("totals_of", player) if penalties.has_method("totals_of") \
			else (penalties.totals if player == _local_player() else {})
		for kind: String in MissionData.PENALTY_KINDS:
			counts[kind] = int((totals as Dictionary).get(kind, 0)) if totals is Dictionary else 0
		if penalties.has_method("total_credits_of"):
			penalty = int(penalties.call("total_credits_of", player))
		elif player == _local_player():
			penalty = penalties.total_credits()
	var agents_out: Array = []
	var sq = Squads.squad_of_player(player)
	var list: Array = sq.agents if sq != null else []
	for i in Profiles.SLOTS:
		var agent = list[i] if i < list.size() else null
		if agent == null or not is_instance_valid(agent):
			agents_out.append({"slot": i, "alive": false, "limited": false, "catalog_kit": false, "loadout": [], "kit": {}})
			continue
		var alive: bool = agent.is_alive() and not agent.is_dead
		var limited := bool(agent.loadout_limited)
		var catalog := bool(agent.get("catalog_kit"))
		var loadout: Array = []
		for weapon_id: Variant in agent.loadout:
			loadout.append(str(weapon_id))
		var kit: Dictionary = _carry_kit(agent) if alive and limited and not catalog else {}
		agents_out.append({"slot": i, "alive": alive, "limited": limited, "catalog_kit": catalog, "loadout": loadout,
			"kit": kit.duplicate(true)})
	var purchases: Array = []
	var labs: Script = CyberLabs
	var pending: Variant = null
	if _script_has(labs, "take_pending_of"):
		pending = labs.call("take_pending_of", self, player)
	elif player == _local_player():
		pending = CyberLabs.take_pending(self)
	if pending is Array:
		for entry: Variant in pending:
			if entry is Dictionary:
				purchases.append((entry as Dictionary).duplicate(true))
	return {"key": Profiles.mission_key(path), "path": path, "won": p_won, "time": clock,
		"campaign": str(data.get("campaign", MissionData.CAMPAIGN_NONE)), "penalties": counts, "penalty": penalty,
		"agents": agents_out, "purchases": purchases,
		"rates": penalties.rates.duplicate() if penalties != null else {}}


## Host: Partie vorbei (RESULTS bei der Sitzung)
func _net_match_over() -> void:
	var net = _net()
	if net != null and net.has_method("match_over"):
		net.call("match_over")


## Host, Ende von außen (MatchVersus): ended/won für den lokalen Spieler, over an alle, Endschirm, RESULTS. Gebucht hat der Aufrufer.
func net_finish(d: Dictionary) -> void:
	if ended or net_puppet or net_mode == "":
		return
	ended = true
	var over := d.duplicate(true)
	over["k"] = "over"
	if not over.has("time"):
		over["time"] = clock
	net_end = over
	won = _net_won(over)
	cutscenes.stop()
	audio.stop_all()
	_clear_markers()
	_net_send(0, over)
	mission_ended.emit(won, _net_line(over))
	_net_match_over()


## Mitspieler: over des Hosts – Ende wie beim Host (Endschirm), Ergebnis aus der eigenen Buchung (kam vorher, gleicher Kanal)
func net_over(d: Dictionary) -> void:
	if ended:
		return
	ended = true
	net_end = d.duplicate(true)
	won = _net_won(net_end)
	clock = float(net_end.get("time", clock))
	cutscenes.stop()
	audio.stop_all()
	_clear_markers()
	var wallets = main.get("net_wallets")
	var net = _net()
	var match_id := 0
	if net != null and net.get("match_id") != null:
		match_id = int(net.get("match_id"))
	elif main.get("net_start") is Dictionary:
		match_id = int((main.get("net_start") as Dictionary).get("match_id", 0))
	if wallets != null and is_instance_valid(wallets) and wallets.has_method("last_result"):
		var got: Variant = wallets.call("last_result", match_id)
		if got is Dictionary:
			result = got
	mission_ended.emit(won, _net_line(net_end))


## PARTEIEN + GEFUEHL (E2) (2026-11-23), Vertrag e2 5.7: Versus-Ende mit "winner_team" – gewonnen, wenn das Team des lokalen Spielers
## (START-Eintrag) das Siegerteam ist (FFA: Platz 1 laut over.places); ohne das Feld der E1-Weg (winner = Spielernummer)
func _net_won(over: Dictionary) -> bool:
	if str(over.get("kind", "coop")) == "versus":
		if over.has("winner_team"):
			return _net_team_won(over)
		return int(over.get("winner", 0)) == _local_player()
	return bool(over.get("won", false))


## PARTEIEN + GEFUEHL (E2) (2026-11-23): Team des lokalen Spielers aus START (sonst sein Trupp) gegen over.winner_team bzw. over.places
func _net_team_won(over: Dictionary) -> bool:
	var me := _local_player()
	var team := 0
	var start: Variant = main.get("net_start") if main != null and is_instance_valid(main) else null
	if start is Dictionary and (start as Dictionary).get("players") is Array:
		for e: Variant in ((start as Dictionary)["players"] as Array):
			if e is Dictionary and int((e as Dictionary).get("player", 0)) == me:
				team = int((e as Dictionary).get("team", 0))
				break
	if team <= 0:
		team = Squads.team_of_player(me)
	var places: Variant = over.get("places")
	var wt := int(over.get("winner_team", 0))
	# MP-PRÜFUNG (2026-11-30): geteilter 1. Platz (winner_team 0) ist DRAW, kein Sieg – nur der EINE Erste gewinnt
	if over.get("ffa") == true and places is Dictionary and (places as Dictionary).has(str(team)):
		return wt != 0 and int((places as Dictionary)[str(team)]) == 1
	return wt != 0 and wt == team


func _net_line(over: Dictionary) -> String:
	if str(over.get("kind", "coop")) == "versus":
		return str(over.get("why", "ELIMINATION"))
	var line := str(over.get("text", "")).strip_edges()
	if line == "":
		line = "MISSION COMPLETE" if bool(over.get("won", false)) else "MISSION FAILED"
	return line


## Takt des Puppen-Runners (Kind des Runners, nur beim Mitspieler angelegt): so bleibt mission_runner._process Zeichen für Zeichen
## der des Einzelspielers.
class NetPuppetTick extends Node:
	var runner = null

	func _process(delta: float) -> void:
		if runner != null and is_instance_valid(runner):
			runner._net_puppet_process(delta)
