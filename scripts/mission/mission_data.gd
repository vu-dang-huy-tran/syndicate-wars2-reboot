extends RefCounted
## mission_data.gd – DAS MISSIONSFORMAT. Eine Mission ist eine JSON-Datei; der Editor (scripts/editor/) schreibt
## sie, das Spiel (mission_runner.gd) liest sie. Diese Datei ist die EINE Stelle, die weiß, wie eine Mission
## aussieht: Vorgabewerte, Laden mit Auffüllen fehlender Felder, Speichern, Auflisten, Kennungen, und die
## Wörter der kleinen Regelsprache (Bedingungen, Aktionen).
##
## Aufbau (alle Positionen als [x, y, z] in Metern, Weltkoordinaten; "level" 0 = Straße/Erdgeschoss,
## 1..n = Etage eines Hauses, n = Dach bei begehbarem Dach, NEGATIV = Keller: -1 = BASEMENT 1, -2 = BASEMENT 2):
## KELLER IM SPEICHER (levels.gd): intern heißen die Keller 28 / 29 (Levels.BASEMENT_BASE), damit jede Abfrage „> 0“ /
## „>= 0“ / „< 0“ der Spiel-KI richtig bleibt. Umgerechnet wird NUR hier: normalize -> Levels.from_public (idempotent –
## zweimal normalisieren schadet nicht), save_file -> Levels.to_public auf einer Kopie (wie die Stadtgröße, city_size.gd).
## Betroffen: squad, units (auch Streifenpunkte und Befehlsziele, orders_data.gd), items, zones.
##   title, briefing                        Anzeige im Missionsmenü (Englisch, siehe english-only-ui)
##   player_faction  "eurocorp" (Vorgabe = das bisherige Spiel) | "church" | "unguided": wer die vier Agenten sind
##              (scripts/data/player_faction.gd). Bewusst NICHT in world (das ist das Stadtleben drumherum) und nicht
##              "faction" (das heißt in den Stadtdaten "dieses Haus ist eine Zentrale"). In einer Kampagne gilt immer die
##              Fraktion der Kampagne – normalize schreibt sie hierher, player_faction_of liest sie auch ungespeichert.
##   campaign, campaign_order   "" = einzelne Mission (Menü SINGLE MISSIONS), sonst Kampagnen-Schlüssel ("eurocorp" |
##              "church", PlayerFaction.CAMPAIGNS) und die Stelle darin (1, 2, …): Mission n ist erst spielbar, wenn
##              n-1 gewonnen ist (scripts/mission/profiles.gd). Gleiche Stellen ordnet der Titel.
##   world_city ""  = automatisch (eine feste Stadt aus dem Titel), sonst Schlüssel aus scripts/data/world_cities.gd
##              ("tokyo", "new_york" …): auf diese Stadt zoomt die Weltkugel beim Laden, und das Briefing nennt sie als
##              Ort ("TOKYO · DOWNTOWN"). Rein erzählerisch – die Stadt im Spiel bleibt dieselbe. Unbekanntes wird "".
##   reward     { credits, replay_percent, weapons[], penalties { civilian_killed, civilian_hurt, building, property } }
##              Lohn der Mission: credits -1 = AUTOMATISCH aus der Bedrohung des Briefings (briefing_data.reward),
##              replay_percent = Anteil bei jedem weiteren Sieg, weapons = Belohnung beim ERSTEN Sieg, penalties =
##              Abzug je Fall vom Lohn (0 = keine Strafe) für Schaden des Trupps an Zivilisten und ihrem Eigentum
##              (scripts/mission/mission_penalties.gd).
##   city       { blocks{}, props[], removed[], objects[], streets{}, terrain{} }   Eingriffe in die Stadt
##              (siehe scripts/world/city_edits.gd); objects[] { id, asset, pos, yaw, scale, indestructible,
##              physics "auto"|"loose"|"static"|"walkable", spawn } (Physik: scripts/data/swars_object_physics.gd);
##              props[] { id, kind, pos, yaw, spawn }. spawn wie bei units: "start" = steht von Anfang an da,
##              "script" = unsichtbar und ohne Kollision, bis eine SPAWN-Aktion es zeigt (Tor, Barrikade, Kiste).
##              Objekte und Props sind die "Dinge" der Ereignisse: Bedingungen touched/destroyed/damaged und die
##              Aktionen move_object/destroy/remove verweisen mit ihrer Kennung darauf (Feld "object" bzw. "objects" –
##              eine Kennung aus objects[] ODER props[], new_id hält sie missionsweit eindeutig; find_object).
##              base   fehlt oder "grid" = die generierte Rasterstadt (freies Spiel, alle mitgelieferten Missionen);
##                     "freeform" = die GEZEICHNETE Stadt aus layout (Straßen, Häuser – scripts/world/freeform/
##                     city_model.gd beschreibt das Format). blocks/streets bleiben dann liegen, zählen aber nicht.
##              layout { v, map{size, ground}, nodes[], roads[], houses[], faces[], lots[], landmarks[], plazas[],
##                     skywalks[], tunnels[], bridges[], entrances[], districts{} } – nur bei base "freeform" geschrieben,
##                     damit Rasterkarten aus dem neuen Editor auch in älteren Ständen öffnen. tunnels/bridges/entrances:
##                     TUNNEL, BRÜCKEN, KELLEREINGÄNGE der freien Karte (Format in city_model.gd, Häuser über ihre Kennung)
##              underground { auto, houses{"x,z": n}, tunnels[], bridges[], entrances[], removed[] }   KELLER, TUNNEL,
##                     BRÜCKEN der Rasterstadt (scripts/world/underground/underground_plan.gd): auto = Keller nach Bautyp
##                     (Vorgabe an, auch für alte Missionen), houses = Kellerzahl 0..2 je Haus über die Grundrissmitte
##                     (auf 0,1 m, Fangradius 1 m). Freie Karten tragen den Keller im Haus (layout.houses[].basement) und
##                     den Abschnitt nur, wenn die Datei ihn hat – dort ist auto aus, wenn es fehlt. tunnels/bridges wie in
##                     city_model.gd, aber house = Grundrissmitte "x,z"; auto = auch Tunnel und Brücken nach Regel
##                     (underground_plan.gd), removed = Kennungen auto_tunnel_… / auto_bridge_…, die NICHT entstehen.
##                     EBENEN der Durchgänge (a/b.level, entrances[].to.level, auch in layout) wie überall: Platte -1/-2,
##                     im Speicher 28/29 (_each_passage_end).
##                     sealed {"x,z": "all" | [Seiten 0..3]} VERSIEGELTE Straßeneingänge eines Hauses (Etappe 4; Seiten wie
##                     door.side der freien Karte: 0 = +Z, 1 = +X, 2 = −Z, 3 = −X); [] = ausdrücklich offen (überstimmt die
##                     Tresor-Automatik). Freie Karten tragen es im Haus (layout.houses[].sealed). Schreiben: CityEdits.ug_*.
##   world      { civilians, traffic, police, life_seed }   Stadtleben drumherum (Anteile 0..1). life_seed = SAAT DES
##              STADTLEBENS (life_seed.gd, 0..LIFE_SEED_MAX): gleiche Saat = bei jedem Start dasselbe Leben; fehlt sie, leitet
##              default_life_seed sie aus Dateiname bzw. Titel ab (jede Karte ihre eigene), neue Missionen würfeln eine.
##   squad[4]   { pos, level, yaw, weapons[], disguise, disguise_unit, disguise_seconds, stance }  Startplatz und Ausrüstung der
##              Agenten (weapons[0] in der Hand; leere Liste = alles wie im freien Spiel). START ALS KLON: disguise = Rolle
##              aus DISGUISE_ROLES ("" = eigener Körper), disguise_unit = Kennung einer Person der Mission, deren Aussehen
##              (Saat = Kennung), Rolle und Gebäudezutritt der Agent trägt ("" = nur die Rolle), disguise_seconds = Dauer
##              (0 = bis zum ersten feindlichen Treffer). Kein Clone Shield nötig, keine Ladung (disguise_of).
##   units[]    { id, kind, role, weapon, pos, level, yaw, team, behavior, alert, health, spawn, patrol{}, access[] }
##              access: Häuser, die die Figur ohne Alarm betreten darf. Je Eintrag [x, z] (Mitte der Grundfläche –
##              Rasterstadt) oder {house, at: [x, z]} (freie Karte: Haus-Kennung zuerst, die Mitte als Rückfall –
##              ein verschobenes Haus behält so seinen Zutritt). Lesen über access_house / access_at.
##              kind: "person" (Vorgabe, alte Dateien ohne Feld) = eine Figur der Stadt; "spider" = die MILITIA SPIDER
##              (scripts/characters/spiders.gd): role bleibt "soldier" (Fraktion Miliz), weapon "pulse_laser", kein
##              Zutritt. pos darf auf einem Dach liegen – die Spinne stellt sich selbst darüber; ihre Streifenpunkte
##              sind Dach- und Straßenpunkte und werden NICHT auf die Navigation eingerastet.
##              "police_vehicle" = POLIZEIFAHRZEUG MIT BESATZUNG (Nutzer 2026-10-21: Flugstreife, Streifenwagen, Bulli mit
##              1–4 bzw. bis 8 Beamten, die selbst entscheiden, ob sie drinbleiben und aus dem Fenster schießen oder
##              aussteigen): vehicle "car" (Streifenwagen) | "van" (Polizei-Bulli, nur am Boden) | "flyer" (Flugstreife),
##              crew 1..4 (Bulli 1..8, VEHICLE_CREW), behavior "parked" (steht am Platz, Besatzung drin; nicht bei der
##              Flugstreife) | "patrol" (fährt/fliegt mit der Stadt Streife, der Polizeieinsatz darf sie rufen) | "respond"
##              (wartet, kommt beim ALARM der Mission zum Trupp und setzt die Besatzung ab), team "hostile" (greift den
##              Trupp in der Alarmweite an – auch ohne Fahndung) | "neutral" (Stadtpolizei: GESUCHTE und Schützen),
##              alert = Alarmweite, health = Panzerung (Faktor auf die Lebenspunkte des Wagens). role "police", weapon ""
##              und access [] sind fest; pos steht auf der Straße (level 0). Alte Dateien kennen die Felder nicht –
##              new_unit hat sie nicht, _fill schreibt sie nie in eine Person.
##   items[]    { id, weapon, pos, level, spawn }   Waffen, die in der Welt liegen (auch Dach, Etage); spawn
##              "script" = liegt erst da, wenn eine SPAWN-Aktion sie hinlegt. MISSIONSGEGENSTÄNDE (Nutzer 2026-10-12: „einen
##              Koffer aus einer Zentrale stehlen und zu einem Punkt bringen“): weapon darf auch eine Kennung aus
##              scripts/data/cargo.gd sein ("briefcase", "metal_case", "secure_case", "data_core") – dann liegt dort ein
##              Koffer statt einer Waffe, der Agent trägt ihn in der linken Hand, lässt ihn beim Tod fallen und legt ihn
##              über seine Kachel ab. Die Kennung des Eintrags reist als Etikett (tag) mit, durch Aufheben, Ablegen und
##              Fallenlassen – daran findet der Runner ihn wieder (mission_runner.item_position). is_cargo_item sagt, was
##              es ist; item_name nennt beides. GIVE und die Waffenkammer kennen nur Waffen (cargo.gd steht bewusst nicht
##              in weapons.gd).
##   zones[]    { id, name, pos, level, radius }  benannte Orte – Bedingungen und Aktionen verweisen darauf
##   cutscenes[]{ id, name, letterbox, music, music_volume, shots[] { pos, zoom, yaw, pitch, move, hold, text,
##              follow, audio, audio_volume, audio_wait } }   music: Datei statt der Spielmusik, solange die Sequenz
##              läuft ("" = Spielmusik bleibt); audio: Sprachzeile/Geräusch ab Beginn der Einstellung, audio_wait =
##              die Einstellung hält mindestens, bis es verklungen ist; *_volume in dB
##   objectives[]{ id, text, mode, when[] }   der Reihe nach: Ziel 2 zählt erst, wenn Ziel 1 erfüllt ist
##   fail[]     Bedingungen, von denen EINE die Mission verliert (Vorgabe: alle Agenten tot)
##   rules[]    { id, name, once, mode, enabled, when[], do[] }   WENN … DANN … – die Skriptsprache der Mission;
##              enabled false = die Regel schläft, bis eine RULE-Aktion sie einschaltet ("Falle scharf machen")
##   brief      { codename, sender, location, time, threat, music, music_volume, voice, voice_volume, show{},
##              pages[] { id, title, text, image, audio, audio_volume }, dossiers[] { id, thing, title, text, image },
##              markers[] { id, thing, pos, label, color }, map { auto, center [x, z], size },
##              armoury { choose, weapons[], max } }   DAS BRIEFING vor dem Einsatz (scripts/mission/briefing_data.gd baut
##              daraus, was der Spieler sieht). Alles leer = automatisch: Absender je Spielerfraktion (EUROCORP COMMAND,
##              THE HIGH PRIEST, UNGUIDED CELL – PlayerFaction.sender), Ort = Stadt der
##              Weltkugel (world_city) und Viertel des ersten Ziels, Bedrohung aus den Feinden, Karte rahmt Trupp und Ziele, Dossiers für jedes Ziel.
##              Haupttext bleibt "briefing" oben. thing = Kennung einer Figur, Waffe, Zone, eines Objekts oder Props.
##              armoury: darf der Spieler die Ausrüstung der Agenten im Briefing ändern, aus welchen Waffen (leer = alle),
##              wie viele Waffen je Agent (Gürtelausrüstung zählt nicht mit). Bilder: virtueller Pfad wie bei Audio
##              ("res://missions/images/gate.png"), gefunden über TextureLoader.resolve_image.
##
## Bedingung: {"if": art, "not": bool, …}   Aktion: {"do": art, …}   (Arten siehe COND_* / ACT_*)
## Diese Regeln SIND das Ereignis-System: ein Auslöser ist eine Bedingung (Agent berührt Objekt, Objekt zerstört,
## Zähler erreicht, Countdown abgelaufen …), ein Ereignis sind die Aktionen der Regel (Tor absenken, Feinde
## erscheinen lassen, Zwischensequenz, Ton, Explosion …). Kein zweites, paralleles System – sonst gäbe es zwei
## Stellen für Prüfung, Verweise und Löschwarnungen.
## Audiodateien stehen als virtueller Pfad in der Mission ("res://missions/audio/tor.ogg", "res://audio/sfx/…");
## gefunden werden sie über AudioLoader.resolve_path (auch user://missions/audio im exportierten Spiel).
##
## Warum JSON und keine Godot-Ressource: Der Nutzer will die Dateien lesen und von Hand anfassen können, und
## eine .tres hinge an Klassenpfaden, die sich beim nächsten Umbau verschieben.

const FORMAT := "sw2-mission"
## 2 = freie Karten (city.base/layout, Zutritt per Haus-Kennung). Geladen wird 1 wie 2: Version 1 kennt beides nur
## nicht, normalize füllt es nicht auf – Rasterkarten bleiben Rasterkarten.
const VERSION := 2
## RASTERMARKE city.grid (Straßenumbau 2026-10-21: Raster 66 -> 73 m, Fahrbahn 9 m, Gehweg 5,5 m): das BLOCK_SPACING, für das
## die Koordinaten einer Rastermission gelten. Fehlt sie, gilt 66 (alte Datei) – tools/migrate_roads.py rechnet solche
## Dateien EINMAL um und setzt sie. Neue Rastermissionen tragen sie von Anfang an (new_mission), sonst hielte das Werkzeug
## sie für alt und verschöbe sie ein zweites Mal. Freie Karten markieren ihren Stand in city.layout.road_v (CityModel.ROAD_V).
const GRID_KEY := "grid"
## Hier liegen die mitgelieferten Missionen. Aus dem Godot-Editor heraus gestartet ist res:// beschreibbar –
## dann speichert der Missionseditor direkt ins Projekt (und die Datei wandert mit ins fertige Spiel).
const RES_DIR := "res://missions/"
## Fallback im exportierten Spiel (res:// ist dort nur lesbar).
const USER_DIR := "user://missions/"
const EXT := ".json"

## Teams: wie eine gesetzte Figur zum Trupp steht.
const TEAM_HOSTILE := "hostile"   # greift den Trupp an, sobald sie ihn sieht (alert-Radius)
const TEAM_NEUTRAL := "neutral"   # verhält sich wie ihre Rolle in der Stadt (Polizei kontrolliert, Punks pöbeln)
const TEAM_CIVILIAN := "civilian" # flieht, kämpft nie
const TEAMS := [TEAM_HOSTILE, TEAM_NEUTRAL, TEAM_CIVILIAN]

## Verhalten einer gesetzten Figur.
const BEHAVIOR_GUARD := "guard"     # steht auf ihrem Platz, schaut in yaw-Richtung
const BEHAVIOR_PATROL := "patrol"   # läuft ihre Wegpunkte ab
const BEHAVIOR_WANDER := "wander"   # schlendert um ihren Platz (bleibt aber, wird nicht ersetzt)
const BEHAVIORS := [BEHAVIOR_GUARD, BEHAVIOR_PATROL, BEHAVIOR_WANDER]

## Wann eine gesetzte Figur in der Welt erscheint.
const SPAWN_START := "start"        # von Anfang an
const SPAWN_SCRIPT := "script"      # erst durch die Aktion "spawn" (Verstärkung, Hinterhalt)
const SPAWNS := [SPAWN_START, SPAWN_SCRIPT]

## Art einer gesetzten Einheit. Unbekanntes (Tippfehler, neuere Datei) wird beim Laden zur Person – eine Figur
## erscheint dann wenigstens, statt dass die Mission an einem fehlenden Zweig hängt.
const KIND_PERSON := "person"       # Figur der Stadt (crowd.spawn_unit)
const KIND_SPIDER := "spider"       # MILITIA SPIDER: läuft über Dächer und Wände, 4 Pulslaser, Schwachstelle oben (Rücken)
const KIND_POLICE_VEHICLE := "police_vehicle"   # Streifenwagen, Bulli oder Flugstreife MIT Besatzung (police_crews.gd)
const UNIT_KINDS := [KIND_PERSON, KIND_SPIDER, KIND_POLICE_VEHICLE]
## POLIZEIFAHRZEUG (Kopf, units[]): Art, Besatzung, Verhalten. Die Arten heißen wie bei PoliceCrews.register ("car" | "van" |
## "flyer"); VEHICLE_TRAFFIC_TYPE ist der Typ in traffic.gd/vehicle_builder.gd (die Flugstreife baut police_drones.spawn_at).
const VEHICLE_CAR := "car"
const VEHICLE_VAN := "van"
const VEHICLE_FLYER := "flyer"
const VEHICLES := [VEHICLE_CAR, VEHICLE_VAN, VEHICLE_FLYER]
const VEHICLE_TRAFFIC_TYPE := {VEHICLE_CAR: "police", VEHICLE_VAN: "van"}
const VEHICLE_NAMES := {VEHICLE_CAR: "PATROL CAR", VEHICLE_VAN: "POLICE VAN", VEHICLE_FLYER: "AIR PATROL"}
## Besatzung je Art (Nutzer: „mit 1 - 4 polizisten drin“, Bulli „bis zu 8“) und die Vorgabe beim Setzen
const VEHICLE_CREW := {VEHICLE_CAR: Vector2i(1, 4), VEHICLE_VAN: Vector2i(1, 8), VEHICLE_FLYER: Vector2i(1, 4)}
const VEHICLE_CREW_DEFAULT := {VEHICLE_CAR: 2, VEHICLE_VAN: 6, VEHICLE_FLYER: 2}
const VEHICLE_PARKED := "parked"     # steht am Platz (Flugstreife: gibt es nicht – sie hält sich nie still in der Luft)
const VEHICLE_PATROL := "patrol"     # = BEHAVIOR_PATROL: fährt bzw. fliegt Streife mit dem Stadtverkehr
const VEHICLE_RESPOND := "respond"   # wartet, kommt beim ALARM der Mission zum Trupp
const VEHICLE_BEHAVIORS := [VEHICLE_PARKED, VEHICLE_PATROL, VEHICLE_RESPOND]
## Alarmweite eines feindlichen Fahrzeugs: etwas über der Schussweite des Wagens (npc_combat.CAR_RANGE 24 m)
const VEHICLE_ALERT := 30.0
## Vorgaben einer neuen Spinne: Sie sieht weit (Config.SPIDER_SIGHT 60) – 45 m Alarmweite statt der 22 m einer Wache
const SPIDER_ROLE := "soldier"
const SPIDER_WEAPON := "pulse_laser"
const SPIDER_ALERT := 45.0

const PATROL_LOOP := "loop"         # 1-2-3-1-2-3
const PATROL_PINGPONG := "pingpong" # 1-2-3-2-1
const PATROL_ONCE := "once"         # 1-2-3, dann stehen bleiben
const PATROL_MODES := [PATROL_LOOP, PATROL_PINGPONG, PATROL_ONCE]

## --- Bedingungen ----------------------------------------------------------------------------------
const COND_START := "start"            # sofort (einmal, beim Missionsbeginn)
const COND_TIME := "time"              # {seconds}: so lange läuft die Mission schon
const COND_DEAD := "dead"              # {unit}: diese Figur ist tot
const COND_ALL_DEAD := "all_dead"      # alle feindlichen Figuren sind tot
const COND_IN_ZONE := "in_zone"        # {who, zone}: who = "any_agent" | "all_agents" | Figuren-ID
const COND_PERSUADED := "persuaded"    # {unit}: mit dem Persuadertron bekehrt
const COND_TAKEN := "taken"            # {item}: ein Agent hat die Waffe (den Koffer) aufgehoben – bleibt wahr
const COND_FLAG := "flag"              # {flag}: eine Regel hat diesen Merker gesetzt
const COND_OBJECTIVE := "objective"    # {objective}: dieses Ziel ist erfüllt
const COND_AGENTS_DEAD := "agents_dead" # alle Agenten sind tot
const COND_ALARM := "alarm"            # irgendeine feindliche Figur hat den Trupp entdeckt
## Ereignis-Auslöser an Objekten (Feld "object" = Kennung aus city.objects ODER city.props)
const COND_TOUCHED := "touched"        # {object, who, reach}: who ist bis reach Meter am Quader des Objekts (Zustand
                                       # wie in_zone – wer weggeht, macht sie wieder falsch)
const COND_DESTROYED := "destroyed"    # {object}: das Objekt ist zerstört (bleibt wahr)
const COND_DAMAGED := "damaged"        # {object, percent}: percent <= 0 = überhaupt getroffen, sonst Schaden >= percent %
                                       # (bleibt wahr, sobald erreicht)
const COND_COUNTER := "counter"        # {counter, op, value}: Zähler (ACT_COUNTER) verglichen mit value; nie gesetzt = 0
const COND_TIMER := "timer"            # {timer}: dieser Countdown (ACT_TIMER) ist abgelaufen (bis zum Neustart)
const COND_HEALTH := "health"          # {who, percent}: lebende(r) who hat höchstens percent % der Lebenspunkte
## {who, by}: TARNUNG AUFGEFLOGEN – ein UNGETARNTER Agent wird von einer anderen Seite gejagt (Ziel, Groll, Drohne,
## Spinne, Jagdtrupp einer Zentrale, GESUCHT = Polizei). Ein Agent mit Clone Shield fliegt nie auf; sein Schutz fällt
## erst mit einem feindlichen Treffer (combat). who = "any_agent" (auch ein toter) | "all_agents" (alle lebenden) |
## "agent_1".."agent_4" (WHO_AGENT, Platz im Trupp); by = COVER_BY ("any" = egal wer, "mission" = Figuren der Mission).
## Zustand wie in_zone: bleibt gesetzt, bis der Agent sich neu tarnt (mission_cover.gd, mission_runner Kopf).
const COND_COVER_BLOWN := "cover_blown"
## {faction, what}: ZENTRALE AUSGESCHALTET – faction = HQ_FACTIONS | "any" (irgendeine) | "all" (jede, die es gibt);
## what = HQ_WHATS: supply_cut (Nachschub gekappt, egal wie), radar_down (gehackt oder zerstört), radar_hacked,
## radar_destroyed, hq_destroyed. Die Zustände laufen nur vorwärts (faction_squads.hq_state) – einmal wahr, bleibt wahr.
const COND_HQ_DOWN := "hq_down"
## {item, zone}: ABGELIEFERT (Nutzer 2026-10-12: „einen Koffer … zu einem Punkt bringen“) – der Gegenstand (Koffer ODER
## Waffe aus items[]) ist in der Zone: in der Hand eines LEBENDEN Agenten, der in ihr steht, oder dort am Boden liegend
## (abgelegt, fallen gelassen). Ein Zustand wie in_zone – trägt ihn jemand wieder hinaus, ist sie wieder falsch; ein Ziel
## bleibt trotzdem erfüllt (Ziele rasten ein). Gefunden wird er über sein Etikett (= Kennung aus items[]), das durch
## Aufheben, Ablegen und Fallenlassen mitreist (mission_runner.item_position).
const COND_DELIVERED := "delivered"
## BEFEHLE (Nutzer 2026-10-13: „eine Figur geht per Zeit-Trigger irgendwo hin, legt eine Bombe ab, nimmt einen Koffer mit“ –
## Format units[].orders in orders_data.gd): {unit, orders} = diese Person hat den letzten Schritt des Satzes getan;
## {unit, orders, step} = sie hat Schritt step (ab 1) getan – damit verkettet man Ereignisse („WENN DIE BOMBE LIEGT …“)
const COND_ORDERS_DONE := "orders_done"
const COND_ORDERS_STEP := "orders_step"
## {unit}: BOMBE SCHARF (Nutzer 2026-10-19: „Ja, bau die Remote Explosive als NPC-Befehl PLACE BOMB ein, mit einer Regel-Aktion
## zum Zünden.“) – eine REMOTE EXPLOSIVE, die diese Person per PLACE BOMB angeheftet hat, haftet noch scharf (remote_bombs.gd).
## unit "" = irgendeine Bombe einer Missionsfigur. Ein ZUSTAND: mit NOT (und ORDER STEP DONE des Bombenschritts) = „entschärft,
## eingesammelt oder hochgegangen“. Vor dem Anheften falsch.
const COND_BOMB_ARMED := "bomb_armed"
## {unit}: LEICHE GEFUNDEN (Nutzer 2026-10-27: „eine Leiche verstecken, dass niemand Alarm schlägt“) – jemand hat den Toten dieser
## Figur gesehen, nachgesehen und gemeldet (bystanders._report_body: Bürger, Polizei, Kameraden) oder einen Agenten beim
## Schleifen ertappt. unit "" = irgendein Toter der Mission. Versenkt (Wasser) oder zerstäubt (MD-9) findet ihn niemand. Bleibt wahr.
const COND_BODY_FOUND := "body_found"
## Neue Arten nur ANS ENDE: der Editor zählt Menüeinträge über diese Liste
const COND_KINDS := [COND_START, COND_TIME, COND_DEAD, COND_ALL_DEAD, COND_IN_ZONE, COND_PERSUADED, COND_TAKEN,
	COND_FLAG, COND_OBJECTIVE, COND_AGENTS_DEAD, COND_ALARM, COND_TOUCHED, COND_DESTROYED, COND_DAMAGED, COND_COUNTER,
	COND_TIMER, COND_HEALTH, COND_COVER_BLOWN, COND_HQ_DOWN, COND_DELIVERED, COND_ORDERS_DONE, COND_ORDERS_STEP,
	COND_BOMB_ARMED, COND_BODY_FOUND]
## COND_HQ_DOWN: Zentralen (= faction_squads.FACTIONS, hier als Text – die Datenschicht lädt faction_squads nicht)
const HQ_ANY := "any"
const HQ_ALL := "all"
const HQ_FACTIONS := ["police", "unguided", "militia", "church", "syndicate"]
const HQ_SUPPLY_CUT := "supply_cut"
const HQ_RADAR_DOWN := "radar_down"
const HQ_RADAR_HACKED := "radar_hacked"
const HQ_RADAR_DESTROYED := "radar_destroyed"
const HQ_DESTROYED := "hq_destroyed"
const HQ_WHATS := [HQ_SUPPLY_CUT, HQ_RADAR_DOWN, HQ_RADAR_HACKED, HQ_RADAR_DESTROYED, HQ_DESTROYED]
const HQ_NAMES := {"police": "police HQ", "unguided": "Unguided HQ", "militia": "militia HQ", "church": "Church HQ",
	"syndicate": "syndicate HQ"}
const WHO_ANY_AGENT := "any_agent"
const WHO_ALL_AGENTS := "all_agents"
## Ein bestimmter Agent (1-basiert: "agent_1".."agent_4") – nur bei COND_COVER_BLOWN. Kann nie mit einer Figuren-Kennung
## (vier Hex-Zeichen) verwechselt werden. Lesen über agent_slot / who_agent.
const WHO_AGENT := "agent_%d"
## Wer die Tarnung auffliegen lässt (COND_COVER_BLOWN "by"): Fraktionsschlüssel wie Config.FACTION_OF_ROLE (hier als
## Text, die Datenschicht lädt config nicht für Werte), "any" = egal wer, "mission" = Figuren/Spinnen dieser Mission.
## "police" zählt auch GESUCHT (notoriety-Stufe 2+), Streifenwagen und Drohnen.
const COVER_BY := ["any", "police", "church", "militia", "unguided", "syndicate", "mission"]
const COVER_BY_WORDS := {"any": "", "police": "the police", "church": "the Church", "militia": "the militia",
	"unguided": "the Unguided", "syndicate": "rival agents", "mission": "mission enemies"}
## START ALS KLON (squad[i].disguise): Rollen, deren Körper ein Agent zu Beginn tragen darf – dieselben wie ROLE_WORDS.
## Dazu DISGUISE_TECHNICIAN (Nutzer 2026-10-13: „Ich kann den Kasten ausschalten, wenn ich als Reparateur geklont getarnt bin –
## ohne Verdacht.“): keine Rolle, sondern ein Zivilist in Arbeitskleidung (HumanoidBuilder.LOOK_TECHNICIAN) mit dem Beruf
## "technician" (Meta "trade" der Vorlage im mission_runner) – so getarnt meldet niemand, dass er Stromkästen abschaltet.
const DISGUISE_TECHNICIAN := "technician"
const DISGUISE_ROLES := ["soldier", "police", "punk", "zealot", "priest", "rival_agent", "civilian", "doctor", "hostess",
	DISGUISE_TECHNICIAN]
## Würfel-Saat des Klonkörpers ohne kopierte Person (Platz 0..3) – Editor-Marker und Spiel bauen daraus dieselbe Figur
const DISGUISE_SEED := "CLONE-%d"
## Vergleich von COND_COUNTER
const OP_AT_LEAST := "at_least"   # >=
const OP_AT_MOST := "at_most"     # <=
const OP_EXACTLY := "exactly"     # ==
const COUNTER_TESTS := [OP_AT_LEAST, OP_AT_MOST, OP_EXACTLY]

## --- Aktionen -------------------------------------------------------------------------------------
const ACT_MESSAGE := "message"      # {text}
const ACT_CUTSCENE := "cutscene"    # {cutscene}
const ACT_WAIT := "wait"            # {seconds}: die folgenden Aktionen dieser Regel kommen später
const ACT_FLAG := "flag"            # {flag}: Merker setzen
const ACT_ALARM := "alarm"          # {units}: leer = alle feindlichen greifen sofort an
const ACT_SPAWN := "spawn"          # {units, objects, items, effect}: alles mit spawn = "script" erscheint
const ACT_MOVE := "move"            # {unit, zone, run}: Figur läuft in die Zone und bleibt dort
const ACT_WIN := "win"              # {text}
const ACT_FAIL := "fail"            # {text}
const ACT_REMOVE := "remove"        # {units, objects, items, effect}: verschwinden lassen (Figuren weg, Objekte versteckt)
const ACT_DESTROY := "destroy"      # {objects}: mit ihrem eigenen Zerstörungsbild kaputtmachen
const ACT_MOVE_OBJECT := "move_object"  # {object, offset, turn, seconds, ease, back, wait}: Tor senken, Tür schieben –
                                        # offset (Meter, Welt) und turn (Grad um Y) relativ zur GESETZTEN Lage; back =
                                        # zurück in die gesetzte Lage; wait = die nächsten Aktionen warten auf das Ende
const ACT_SOUND := "sound"          # {file, where, zone, object, volume, wait}: Audiodatei abspielen (wait = so lange warten)
const ACT_MUSIC := "music"          # {file, fade, loop}: Spielmusik ersetzen; file "" = zurück zur normalen Musik
const ACT_EXPLODE := "explode"      # {where, zone, object, radius, damage, crater}
const ACT_SHAKE := "shake"          # {strength, seconds}: Bildschirm wackelt (auch in Zwischensequenzen)
const ACT_KILL := "kill"            # {units}: diese Figuren sterben
const ACT_HEAL := "heal"            # {amount}: jeder lebende Agent bekommt amount % seiner Lebenspunkte zurück
const ACT_GIVE := "give"            # {weapon}: jeder lebende Agent bekommt diese Waffe (oder Gürtelausrüstung) – nie einen
                                    # Missionsgegenstand (cargo.gd): der liegt als items[]-Eintrag in der Welt
const ACT_COUNTER := "counter"      # {counter, op, value}: Zähler um value ändern ("add", auch negativ) oder setzen
const ACT_TIMER := "timer"          # {timer, op, seconds, show, text}: Countdown starten/anhalten, show = im HUD
const ACT_RULE := "rule"            # {rule, on}: andere Regel ein-/ausschalten (einschalten setzt ONLY ONCE zurück)
const ACT_ORDERS := "orders"        # {unit, orders}: diese Person führt Befehlssatz orders aus (neu von Schritt 1 an)
const ACT_ORDERS_STOP := "orders_stop"  # {unit}: ihre Befehle enden, THEN des Satzes gilt (bleiben, zurück, Karte verlassen)
## {unit}: BOMBE ZÜNDEN (Nutzer 2026-10-19, siehe COND_BOMB_ARMED) – jede REMOTE EXPLOSIVE, die diese Person per PLACE BOMB
## angeheftet hat (auch wenn sie inzwischen tot ist); unit "" = jede Bombe einer Missionsfigur. Wie das Zünden des Spielers
## (remote_bombs.blow), Schuld hat die Person – nie der Trupp. Keine Bombe mehr da (eingesammelt, explodiert): nichts.
const ACT_DETONATE := "detonate"
const ACT_KINDS := [ACT_MESSAGE, ACT_CUTSCENE, ACT_WAIT, ACT_FLAG, ACT_ALARM, ACT_SPAWN, ACT_MOVE, ACT_WIN, ACT_FAIL,
	ACT_REMOVE, ACT_DESTROY, ACT_MOVE_OBJECT, ACT_SOUND, ACT_MUSIC, ACT_EXPLODE, ACT_SHAKE, ACT_KILL, ACT_HEAL, ACT_GIVE,
	ACT_COUNTER, ACT_TIMER, ACT_RULE, ACT_ORDERS, ACT_ORDERS_STOP, ACT_DETONATE]

## Unterarten der Aktionen (Werte der Felder op / effect / ease / where)
const OP_ADD := "add"               # ACT_COUNTER: value dazuzählen
const OP_SET := "set"               # ACT_COUNTER: auf value setzen
const COUNTER_OPS := [OP_ADD, OP_SET]
const OP_START := "start"           # ACT_TIMER: (neu) starten
const OP_STOP := "stop"             # ACT_TIMER: anhalten und ausblenden
const TIMER_OPS := [OP_START, OP_STOP]
const EFFECT_NONE := "none"         # SPAWN/REMOVE: einfach da bzw. weg
const EFFECT_FLASH := "flash"       # SPAWN/REMOVE: Funken und Lichtblitz an jedem Ding
const EFFECTS := [EFFECT_NONE, EFFECT_FLASH]
const EASE_SMOOTH := "smooth"       # MOVE OBJECT: weich anfahren und abbremsen
const EASE_LINEAR := "linear"       # MOVE OBJECT: gleichmäßig (Förderband, Aufzug)
const EASES := [EASE_SMOOTH, EASE_LINEAR]
const WHERE_EVERYWHERE := "everywhere"  # SOUND: ohne Ort, überall gleich laut (Funkspruch, Sirene der ganzen Stadt)
const WHERE_ZONE := "zone"              # SOUND/EXPLODE: in der Mitte der Zone
const WHERE_OBJECT := "object"          # SOUND/EXPLODE: am Objekt (der Ton wandert mit, wenn es sich bewegt)
const SOUND_PLACES := [WHERE_EVERYWHERE, WHERE_ZONE, WHERE_OBJECT]
const EXPLODE_PLACES := [WHERE_ZONE, WHERE_OBJECT]

const MODE_ALL := "all"   # alle Bedingungen (UND)
const MODE_ANY := "any"   # eine reicht (ODER)

const DEFAULT_AGENT_WEAPONS := ["minigun", "uzi", "pulse_laser", "flamer"]

## --- Briefing -------------------------------------------------------------------------------------
const THREAT_AUTO := "auto"         # aus den Feinden der Mission berechnet (briefing_data.auto_threat)
## Index = Stufe auf dem Bedrohungsbalken (1..4); "auto" steht vorn, damit die Auswahl im Editor mit AUTO beginnt
const THREATS := [THREAT_AUTO, "low", "medium", "high", "extreme"]
const MARKER_COLORS := ["red", "cyan", "yellow", "green", "white"]
## Abschnitte des Briefings, die der Autor abschalten kann (brief.show) – fehlende Schalter sind an
const BRIEF_SHOW_KEYS := ["objectives", "defeat", "enemies", "squad", "map", "targets"]
## Absender ohne eigenen Eintrag für die VORGABE-Fraktion (EuroCorp). Je Fraktion: PlayerFaction.sender – das zeigt das
## Briefing (briefing_data.summary); diese Konstante bleibt für Stellen ohne Mission in der Hand.
const BRIEF_DEFAULT_SENDER := "EUROCORP COMMAND"
const BRIEF_PAGE_TITLE := "INTEL"
## Lagekarte (brief.map.size = Kantenlänge in Metern): Vorgabe und Grenzen der VON HAND eingestellten Größe. Enger als
## 40 m zeigt die Karte nur noch ein Haus, weiter als 2 km nur noch Striche.
const BRIEF_MAP_SIZE := 240.0
const BRIEF_MAP_MIN := 40.0
const BRIEF_MAP_MAX := 2000.0
## Waffenkammer: Waffen je Agent (Gürtelausrüstung wie Medikits zählt nicht mit). Höchstens 10, weil Strg+1 … Strg+0
## nicht mehr als zehn Waffen erreichen (main._quick_weapon).
const ARMOURY_MAX := 4
const ARMOURY_MAX_LIMIT := 10

## --- Lohn und Strafen (reward) --------------------------------------------------------------------
## credits -1 = automatisch aus der Bedrohung (briefing_data.reward); sonst fester Betrag
const REWARD_AUTO := -1
## Anteil des Lohns bei jedem weiteren Sieg (Prozent): Wiederholen lohnt sich, aber nicht als Gelddruckmaschine
const REWARD_REPLAY_PERCENT := 25
## Strafgeld je Fall (Credits) – abgezogen vom Lohn, nie darunter (mission_penalties.gd zählt, mission_runner rechnet)
const PENALTY_KINDS := ["civilian_killed", "civilian_hurt", "building", "property"]
const PENALTY_DEFAULTS := {"civilian_killed": 250, "civilian_hurt": 50, "building": 600, "property": 100}
## Obergrenzen für von Hand eingetragene Beträge (JSON speichert float – so bleibt jede Zahl exakt)
const REWARD_MAX := 1000000
const PENALTY_MAX := 100000

## --- Kampagnen --------------------------------------------------------------------------------------
const CAMPAIGN_NONE := ""
## Höchste Stelle in einer Kampagne (der Editor zählt bis hierhin)
const CAMPAIGN_ORDER_MAX := 99

## Rollen in den lesbaren Sätzen ("C3D8 (rival agent)"): dieselben kurzen Wörter wie roles.gd short_name – hier
## eigens, weil die Datenschicht nichts aus dem Editor laden soll (der Runner braucht diese Datei ohne Editor).
const ROLE_WORDS := {"soldier": "militia", "police": "police", "punk": "punk", "zealot": "zealot", "priest": "priest",
	"rival_agent": "rival agent", "civilian": "civilian", "doctor": "scientist", "hostess": "hostess",
	"technician": "technician"}   # nur Starttarnung (DISGUISE_TECHNICIAN), keine Rolle einer Person

const Weapons = preload("res://scripts/data/weapons.gd")
## Missionsgegenstände (Koffer, Datenkern): reine Daten, lädt nur mesh_factory – kein Zyklus
const Cargo = preload("res://scripts/data/cargo.gd")
## Inventar-Raster der Agenten (Nutzer 2026-10-12): reine Daten, lädt nur weapons.gd und cargo.gd – kein Zyklus
const Inventory = preload("res://scripts/data/inventory.gd")
const SwarsObjects = preload("res://scripts/world/swars_objects.gd")
const SwarsObjectPhysics = preload("res://scripts/data/swars_object_physics.gd")
const CityModel = preload("res://scripts/world/freeform/city_model.gd")
## Nur für die Prüfung "Datei gefunden?" (resolve_path). audio_loader.gd lädt diese Datei NICHT – kein Zyklus.
const AudioLoader = preload("res://scripts/audio/audio_loader.gd")
## Ebenso für Bilder des Briefings (resolve_image). texture_loader.gd lädt diese Datei NICHT – kein Zyklus.
const TextureLoader = preload("res://scripts/util/texture_loader.gd")
## Spielerfraktion und Kampagnen: reine Daten (lädt nur config.gd) – kein Zyklus, kein Editor
const PlayerFaction = preload("res://scripts/data/player_faction.gd")
## Städte der Weltkugel (Ladebildschirm, Briefing-Ort): reine Daten, lädt nichts – kein Zyklus
const WorldCities = preload("res://scripts/data/world_cities.gd")
## Stadtgröße je Mission (city.size_blocks): lädt nur config.gd und districts.gd – kein Zyklus
const CitySize = preload("res://scripts/world/city_size.gd")
## Befehle einer Figur (units[].orders): reine Daten, lädt nur cargo.gd und weapons.gd – NICHT diese Datei (kein Zyklus)
const OrdersData = preload("res://scripts/mission/orders_data.gd")
## KELLER: Ebenen auf Platte (-1/-2) <-> im Speicher (28/29) – nur in normalize und save_file
const Levels = preload("res://scripts/world/levels.gd")
## Rastermarke GRID_KEY (BLOCK_SPACING): config.gd lädt diese Datei nicht – kein Zyklus (CitySize lädt sie ohnehin)
const Config = preload("res://scripts/config.gd")

## Sammlungen einer freien Karte (city.layout), deren Einträge Kennungen tragen – new_id vergibt nie eine davon doppelt
const LAYOUT_ID_KEYS := ["nodes", "roads", "houses", "faces", "lots", "landmarks", "plazas", "skywalks", "tunnels", "bridges",
	"entrances"]


# ==============================================================================
#  VORGABEN
# ==============================================================================

## Neue Mission. base "grid" = die generierte Stadt wie bisher; "freeform" = leerer Boden (ground: "concrete" |
## "dirt" | "asphalt_lot"), auf den der Nutzer Straßen und Häuser selbst setzt. Der Trupp steht in beiden Fällen am
## Ursprung.
static func new_mission(base := "grid", ground := "concrete") -> Dictionary:
	var squad: Array = []
	for i in 4:
		squad.append({"pos": [float(i) * 1.6 - 2.4, 0.1, 6.0], "level": 0, "yaw": 0.0,
			"weapons": [DEFAULT_AGENT_WEAPONS[i]], "disguise": "", "disguise_unit": "", "disguise_seconds": 0.0})
	var city := {"blocks": {}, "props": [], "removed": [], "objects": [], "streets": {}, "terrain": {}, "surface": {}}
	if base == CityModel.BASE_FREEFORM:
		city["base"] = CityModel.BASE_FREEFORM
		city["layout"] = CityModel.empty_layout(ground)
	else:
		city["underground"] = new_underground()
		city[GRID_KEY] = Config.BLOCK_SPACING
	return {
		"format": FORMAT,
		"version": VERSION,
		"title": "NEW MISSION",
		"briefing": "",
		"player_faction": PlayerFaction.DEFAULT,
		"campaign": CAMPAIGN_NONE,
		"campaign_order": 1,
		"world_city": WorldCities.AUTO,
		"city": city,
		"world": {"civilians": 1.0, "traffic": 1.0, "police": true, LIFE_SEED_KEY: new_life_seed()},
		"squad": squad,
		"units": [],
		"items": [],
		"zones": [],
		"cutscenes": [],
		"objectives": [],
		"fail": [new_condition(COND_AGENTS_DEAD)],
		"rules": [],
		"brief": new_brief(),
		"reward": new_reward(),
		"editor": {},   # Kamera beim Speichern usw. – nur für den Editor
	}


## FREIES SPIEL ALS EDITOR-KARTE (Nutzer 2026-10-08: „das kannst du mit dem map editor gut lösen“): Die Datei FREE_ROAM_PATH ist eine
## ganz gewöhnliche Mission – Messer-Start, Ziel Kaserne, Wachen und Sperrzonen mit Regeln stehen darin und lassen sich im Editor
## ändern. Das Feld "free_roam": true (nur dort) macht sie zur Karte des Menüpunkts FREE ROAM: main.gd startet sie mit der
## gewählten Spielerfraktion statt der der Datei, der Runner verbucht kein Profil (kein Lohn, keine Strafen), RETRY startet ein neues
## freies Spiel (mission_hud._retry), und list_missions versteckt sie. Fehlt die Datei oder ist sie kaputt, läuft das freie Spiel
## wie vorher ohne Mission (free_roam_goal.gd als Rückfall).
const FREE_ROAM_PATH := "res://missions/free_roam.json"


static func is_free_roam(data: Dictionary) -> bool:
	return bool(data.get("free_roam", false))


## SAAT DES STADTLEBENS (world.life_seed, life_seed.gd; Nutzer 2026-10-20: „der seed bleibt für jede map gleich, kann aber im
## editor geändert werden.“). Ganze Zahl 0..LIFE_SEED_MAX – sechs Stellen lassen sich im Editor noch abtippen.
const LIFE_SEED_KEY := "life_seed"
const LIFE_SEED_MAX := 999999


## Neue zufällige Saat (neue Mission, Würfel im Editor). Eigener Würfel: der globale Zufall gehört im Spiel dem Stadtleben.
static func new_life_seed() -> int:
	var dice := RandomNumberGenerator.new()
	dice.randomize()
	return dice.randi_range(1, LIFE_SEED_MAX)


## Saat einer Karte OHNE gespeicherte: fest aus dem Dateinamen (ohne Ordner und Endung – res:// und user:// geben dieselbe),
## ohne Pfad aus dem Titel (slug: „FREE ROAM“ -> free_roam, wie der Dateiname, den der Editor daraus macht). Jede Karte bekommt
## so ihre eigene, bei jedem Start dieselbe; das freie Spiel (free_roam.json) seine.
static func default_life_seed(data: Dictionary, path := "") -> int:
	var key := path.get_file().get_basename() if path != "" else ""
	if key == "":
		key = slug(str(data.get("title", "")))
	return posmod(hash(["life_seed", key]), LIFE_SEED_MAX + 1)


## Gültige Saat aus einem Feldwert (JSON: float; von Hand vielleicht Text) – null, wenn keine Zahl drinsteht. Außerhalb
## 0..LIFE_SEED_MAX wird umgebrochen statt gekappt: zwei verschiedene große Zahlen bleiben verschiedene Saaten.
static func _life_seed_value(value: Variant) -> Variant:
	var n: int
	if value is int:
		n = value
	elif value is float and is_finite(value):
		n = int(value)
	elif value is String and (value as String).strip_edges().is_valid_int():
		n = (value as String).strip_edges().to_int()
	else:
		return null
	return posmod(n, LIFE_SEED_MAX + 1)


## Saat einer geladenen Mission (main.gd). Leere Mission = freies Spiel ohne Datei: die Saat von free_roam.json.
static func life_seed_of(data: Dictionary, path := "") -> int:
	if data.is_empty():
		return default_life_seed({}, FREE_ROAM_PATH)
	var world: Variant = data.get("world")
	var stored: Variant = _life_seed_value((world as Dictionary).get(LIFE_SEED_KEY)) if world is Dictionary else null
	return int(stored) if stored != null else default_life_seed(data, path)


static func new_unit(id: String, pos: Vector3, level: int) -> Dictionary:
	return {"id": id, "kind": KIND_PERSON, "role": "soldier", "weapon": "uzi", "pos": arr3(pos), "level": level, "yaw": 0.0,
		"team": TEAM_HOSTILE, "behavior": BEHAVIOR_GUARD, "alert": 22.0, "health": 1.0, "spawn": SPAWN_START,
		"patrol": {"mode": PATROL_LOOP, "run": false, "points": []}, "access": []}


## PAUSEN (Nutzer 2026-10-13: „Jeder macht mal zyklisch 'ne Pause. Außer meine Agents.“): Macht diese Figur ab und zu Pause
## (Zigarette, Mittag in der Noodle Bar)? Feld "breaks" – fehlt es (alte Missionen, neue Figuren), dann ja; der Editor schreibt
## "breaks": false nur, wenn TAKES BREAKS ausgeschaltet wird. Darum steht es auch nicht in new_unit (_fill schriebe es sonst in
## jede alte Datei).
static func takes_breaks(unit: Dictionary) -> bool:
	return bool(unit.get("breaks", true))


## Neue MILITIA SPIDER: dieselbe Form wie eine Figur (Skript, Ziele, Streife, Ziehen und Löschen im Editor laufen
## unverändert), nur kind, Waffe und Alarmweite anders. pos darf ein Dachpunkt sein (level = Dach).
static func new_spider(id: String, pos: Vector3, level: int) -> Dictionary:
	var unit := new_unit(id, pos, level)
	unit["kind"] = KIND_SPIDER
	unit["role"] = SPIDER_ROLE
	unit["weapon"] = SPIDER_WEAPON
	unit["team"] = TEAM_HOSTILE
	unit["behavior"] = BEHAVIOR_GUARD
	unit["alert"] = SPIDER_ALERT
	unit["health"] = 1.0
	return unit


## Ist diese Einheit eine Spinne? (fehlendes Feld = Person: Dateien von vor der Spinne)
static func is_spider(unit: Dictionary) -> bool:
	return str(unit.get("kind", KIND_PERSON)) == KIND_SPIDER


## Neues POLIZEIFAHRZEUG (Editor „POLICE VEHICLE“): dieselbe Form wie eine Figur (Skript, Ziele, Ziehen, Löschen und
## Kopieren laufen unverändert), dazu vehicle und crew. Vorgabe: Stadtpolizei (neutral), steht am Platz – die Flugstreife
## fliegt Streife (stillstehen kann sie nicht).
static func new_police_vehicle(id: String, pos: Vector3, vehicle := VEHICLE_CAR) -> Dictionary:
	var unit := new_unit(id, pos, 0)
	var kind := vehicle if VEHICLES.has(vehicle) else VEHICLE_CAR
	unit["kind"] = KIND_POLICE_VEHICLE
	unit["vehicle"] = kind
	unit["crew"] = int(VEHICLE_CREW_DEFAULT[kind])
	unit["role"] = "police"
	unit["weapon"] = ""
	unit["team"] = TEAM_NEUTRAL
	unit["behavior"] = VEHICLE_PATROL if kind == VEHICLE_FLYER else VEHICLE_PARKED
	unit["alert"] = VEHICLE_ALERT
	unit["health"] = 1.0
	return unit


## Ist diese Einheit ein Polizeifahrzeug mit Besatzung?
static func is_police_vehicle(unit: Dictionary) -> bool:
	return str(unit.get("kind", KIND_PERSON)) == KIND_POLICE_VEHICLE


## Keine Figur der Stadt (Spinne, Fahrzeug): kein Körper zum Kopieren, kein Persuadertron, keine Etage, keine Befehle
static func is_machine(unit: Dictionary) -> bool:
	return is_spider(unit) or is_police_vehicle(unit)


## Art eines Polizeifahrzeugs ("car" | "van" | "flyer"), Unbekanntes = Streifenwagen
static func vehicle_of(unit: Dictionary) -> String:
	var kind := str(unit.get("vehicle", VEHICLE_CAR))
	return kind if VEHICLES.has(kind) else VEHICLE_CAR


## Erlaubte Besatzung je Art (min, max)
static func crew_range(vehicle: String) -> Vector2i:
	return VEHICLE_CREW.get(vehicle, VEHICLE_CREW[VEHICLE_CAR])


## Besatzung eines Fahrzeugs, auf den Bereich seiner Art begrenzt
static func crew_of(unit: Dictionary) -> int:
	var kind := vehicle_of(unit)
	var span := crew_range(kind)
	return clampi(int(_num_or(unit.get("crew"), float(VEHICLE_CREW_DEFAULT[kind]))), span.x, span.y)


## Erlaubte Verhalten je Art: Die Flugstreife kann nicht abgestellt werden (police_drones kennt kein Schweben am Platz)
static func vehicle_behaviors(vehicle: String) -> Array:
	if vehicle == VEHICLE_FLYER:
		return [VEHICLE_PATROL, VEHICLE_RESPOND]
	return VEHICLE_BEHAVIORS


## Anzeigename ("PATROL CAR", "POLICE VAN", "AIR PATROL")
static func vehicle_name(unit: Dictionary) -> String:
	return str(VEHICLE_NAMES[vehicle_of(unit)])


## Platz im Trupp (0..3) eines who "agent_1".."agent_4" – -1 für alles andere (any_agent, Figuren-Kennung, Kaputtes)
static func agent_slot(who: String) -> int:
	if not who.begins_with("agent_"):
		return -1
	var tail := who.substr(6)
	if not tail.is_valid_int():
		return -1
	var n := tail.to_int()
	return n - 1 if n >= 1 and n <= 4 else -1


## who für den Agenten auf Platz i (0..3): "agent_1".."agent_4"
static func who_agent(i: int) -> String:
	return WHO_AGENT % (i + 1)


## START ALS KLON eines Platzes (squad[i], i = 0..3): {role, unit, seed}. Eine kopierte Person gibt Rolle und Saat (ihre
## Kennung) vor – ihre AKTUELLE Rolle gewinnt, falls der Autor sie nachträglich geändert hat. Gelöscht, Spinne oder eine
## Rolle ohne Körper ("agent") -> nur die Rolle des Platzes mit Saat DISGUISE_SEED. Rolle "" = kein Klon (alles leer).
## role DISGUISE_TECHNICIAN ist die Arbeitskleidung (HumanoidBuilder baut daraus einen Zivilisten in Technikermontur, der Runner gibt der
## Vorlage Rolle civilian und das Meta "trade"); Anzeigen schreiben sie über ROLE_WORDS als TECHNICIAN.
## EINE Stelle für Editor-Marker, Briefing und mission_runner – so trägt der Agent im Spiel, was der Autor sah.
static func disguise_of(data: Dictionary, slot: Dictionary, i: int) -> Dictionary:
	var role := _str_or(slot.get("disguise", ""))
	var unit_id := _str_or(slot.get("disguise_unit", "")).strip_edges()
	if unit_id != "":
		var unit := find(data, "units", unit_id)
		var unit_role := str(unit.get("role", ""))
		if not unit.is_empty() and not is_machine(unit) and DISGUISE_ROLES.has(unit_role):
			return {"role": unit_role, "unit": unit_id, "seed": unit_id}
	if not DISGUISE_ROLES.has(role):
		return {"role": "", "unit": "", "seed": ""}
	return {"role": role, "unit": "", "seed": DISGUISE_SEED % i}


## Benutzt die Mission diese Bedingungsart irgendwo (Ziele, Niederlage, Regeln – auch ausgeschaltete)? Der Runner baut
## teure Wächter (mission_cover.gd) nur dann.
static func uses_condition(data: Dictionary, kind: String) -> bool:
	var lists: Array = []
	for goal: Variant in (data.get("objectives", []) if data.get("objectives") is Array else []):
		if goal is Dictionary:
			lists.append((goal as Dictionary).get("when", []))
	lists.append(data.get("fail", []))
	for rule: Variant in (data.get("rules", []) if data.get("rules") is Array else []):
		if rule is Dictionary:
			lists.append((rule as Dictionary).get("when", []))
	for list: Variant in lists:
		if not (list is Array):
			continue
		for cond: Variant in list:
			if cond is Dictionary and str((cond as Dictionary).get("if", "")) == kind:
				return true
	return false


static func new_waypoint(pos: Vector3, level: int) -> Dictionary:
	return {"pos": arr3(pos), "level": level, "wait": 0.0}


static func new_item(id: String, weapon: String, pos: Vector3, level: int) -> Dictionary:
	return {"id": id, "weapon": weapon, "pos": arr3(pos), "level": level, "spawn": SPAWN_START}


## Ist dieser items[]-Eintrag ein MISSIONSGEGENSTAND (Koffer, Datenkern – cargo.gd) statt einer Waffe? Direkt über Cargo,
## nicht über Weapons: Die Datenschicht soll dieselbe Antwort geben, egal wie weapons.gd gerade aussieht.
static func is_cargo_item(item: Dictionary) -> bool:
	return Cargo.has(str(item.get("weapon", "")))


## Anzeigename einer Kennung aus items[].weapon: Missionsgegenstand oder Waffe ("Briefcase", "Long Range Rifle")
static func item_name(weapon_id: String) -> String:
	return Cargo.display_name(weapon_id) if Cargo.has(weapon_id) else Weapons.display_name(weapon_id)


## Gattungswort im Satz: "item" für Missionsgegenstände, sonst "weapon" ("weapon 8C2F (uzi)", "item 8C2F (briefcase)").
## Gelöscht oder unbekannt -> "weapon" (so hieß es immer).
static func _item_word(data: Dictionary, id: Variant) -> String:
	return "item" if is_cargo_item(find(data, "items", str(id))) else "weapon"


static func new_zone(id: String, pos: Vector3, level: int) -> Dictionary:
	return {"id": id, "name": "ZONE " + id, "pos": arr3(pos), "level": level, "radius": 6.0}


## music: Audiodatei, die während der Sequenz statt der Spielmusik läuft ("" = Spielmusik läuft weiter).
static func new_cutscene(id: String) -> Dictionary:
	return {"id": id, "name": "CUTSCENE " + id, "letterbox": true, "music": "", "music_volume": 0.0, "shots": []}


## audio: Sprachzeile oder Geräusch ab Beginn der Einstellung; audio_wait = die Einstellung hält mindestens, bis es
## verklungen ist (sonst schnitte die nächste Einstellung den Satz mitten im Wort ab).
static func new_shot(pos: Vector3, zoom: float, yaw: float, pitch: float) -> Dictionary:
	return {"pos": arr3(pos), "zoom": snappedf(zoom, 0.1), "yaw": snappedf(yaw, 0.1),
		"pitch": snappedf(pitch, 0.1), "move": 1.5, "hold": 2.0, "text": "", "follow": "",
		"audio": "", "audio_volume": 0.0, "audio_wait": false}


static func new_objective(id: String) -> Dictionary:
	return {"id": id, "text": "", "mode": MODE_ALL, "when": []}


## enabled false = die Regel schläft, bis eine RULE-Aktion sie einschaltet (Falle, die erst scharf gemacht wird).
static func new_rule(id: String) -> Dictionary:
	return {"id": id, "name": "RULE " + id, "once": true, "mode": MODE_ALL, "enabled": true,
		"when": [new_condition(COND_START)], "do": []}


static func new_condition(kind: String) -> Dictionary:
	var cond := {"if": kind, "not": false}
	match kind:
		COND_TIME:
			cond["seconds"] = 30.0
		COND_DEAD, COND_PERSUADED, COND_BODY_FOUND:
			cond["unit"] = ""
		COND_IN_ZONE:
			cond["who"] = WHO_ANY_AGENT
			cond["zone"] = ""
		COND_TAKEN:
			cond["item"] = ""
		COND_DELIVERED:
			cond["item"] = ""
			cond["zone"] = ""
		COND_FLAG:
			cond["flag"] = "flag1"
		COND_OBJECTIVE:
			cond["objective"] = ""
		COND_TOUCHED:
			cond["object"] = ""
			cond["who"] = WHO_ANY_AGENT
			cond["reach"] = 1.5
		COND_DESTROYED:
			cond["object"] = ""
		COND_DAMAGED:
			cond["object"] = ""
			cond["percent"] = 0.0
		COND_COUNTER:
			cond["counter"] = "counter1"
			cond["op"] = OP_AT_LEAST
			cond["value"] = 1.0
		COND_TIMER:
			cond["timer"] = "timer1"
		COND_HEALTH:
			cond["who"] = WHO_ANY_AGENT
			cond["percent"] = 50.0
		COND_COVER_BLOWN:
			cond["who"] = WHO_ANY_AGENT
			cond["by"] = "any"
		COND_HQ_DOWN:
			cond["faction"] = HQ_ANY
			cond["what"] = HQ_SUPPLY_CUT
		COND_ORDERS_DONE:
			cond["unit"] = ""
			cond["orders"] = "A"
		COND_ORDERS_STEP:
			cond["unit"] = ""
			cond["orders"] = "A"
			cond["step"] = 1
		COND_BOMB_ARMED:
			cond["unit"] = ""   # "" = irgendeine Bombe einer Missionsfigur (der Editor setzt die Person mit Remote ein)
	return cond


## Zentrale im Satz: "the police HQ" / "any faction HQ" / "every faction HQ"
static func hq_ref(faction: String) -> String:
	if faction == HQ_ANY:
		return "any faction HQ"
	if faction == HQ_ALL:
		return "every faction HQ"
	return "the " + str(HQ_NAMES.get(faction, faction + " HQ"))


static func new_action(kind: String) -> Dictionary:
	var action := {"do": kind}
	match kind:
		ACT_MESSAGE:
			action["text"] = "MESSAGE"
		ACT_CUTSCENE:
			action["cutscene"] = ""
		ACT_WAIT:
			action["seconds"] = 2.0
		ACT_FLAG:
			# leer: der Editor setzt beim Anlegen einen Namen aus dem Regelnamen ein ("target_down") – "flag1" sagte
			# nichts und passte nur zufällig zur Vorgabe von FLAG IS SET
			action["flag"] = ""
		ACT_ALARM:
			action["units"] = []
		ACT_SPAWN, ACT_REMOVE:
			# eine Liste je Sorte statt einer gemischten: der Runner muss nicht raten, was hinter einer Kennung steckt,
			# und alte SPAWN-Aktionen (nur units) bleiben gültig
			action["units"] = []
			action["objects"] = []
			action["items"] = []
			action["effect"] = EFFECT_NONE
		ACT_MOVE:
			action["unit"] = ""
			action["zone"] = ""
			action["run"] = false
		ACT_WIN:
			action["text"] = "MISSION COMPLETE"
		ACT_FAIL:
			action["text"] = "MISSION FAILED"
		ACT_DESTROY:
			action["objects"] = []
		ACT_MOVE_OBJECT:
			# Vorgabe: 3 m nach unten – das häufigste Ereignis ist das Tor, das im Boden versinkt
			action["object"] = ""
			action["offset"] = [0.0, -3.0, 0.0]
			action["turn"] = 0.0
			action["seconds"] = 2.0
			action["ease"] = EASE_SMOOTH
			action["back"] = false
			action["wait"] = false
		ACT_SOUND:
			action["file"] = ""
			action["where"] = WHERE_EVERYWHERE
			action["zone"] = ""
			action["object"] = ""
			action["volume"] = 0.0
			action["wait"] = false
		ACT_MUSIC:
			action["file"] = ""
			action["fade"] = 1.5
			action["loop"] = true
		ACT_EXPLODE:
			action["where"] = WHERE_ZONE
			action["zone"] = ""
			action["object"] = ""
			action["radius"] = 6.0
			action["damage"] = 150.0
			action["crater"] = true
		ACT_SHAKE:
			action["strength"] = 1.0
			action["seconds"] = 1.0
		ACT_KILL:
			action["units"] = []
		ACT_HEAL:
			action["amount"] = 100.0
		ACT_GIVE:
			action["weapon"] = "uzi"
		ACT_COUNTER:
			# leer wie bei ACT_FLAG: der Editor setzt einen Namen ein (oder den eines schon geprüften Zählers)
			action["counter"] = ""
			action["op"] = OP_ADD
			action["value"] = 1.0
		ACT_TIMER:
			action["timer"] = "timer1"
			action["op"] = OP_START
			action["seconds"] = 60.0
			action["show"] = true
			action["text"] = "TIME LEFT"
		ACT_RULE:
			action["rule"] = ""
			action["on"] = true
		ACT_ORDERS:
			action["unit"] = ""
			action["orders"] = "A"
		ACT_ORDERS_STOP:
			action["unit"] = ""
		ACT_DETONATE:
			action["unit"] = ""   # "" = jede Bombe einer Missionsfigur
	return action


## Steht dieses Ding (Figur, Waffe, Objekt, Prop) erst auf Befehl einer SPAWN-Aktion in der Welt? Fehlendes Feld =
## von Anfang an da – Einträge, die der Editor gerade angelegt hat, gingen noch nicht durch normalize.
static func is_scripted(entry: Dictionary) -> bool:
	return str(entry.get("spawn", SPAWN_START)) == SPAWN_SCRIPT


## Briefing einer neuen Mission: alles leer = automatisch (siehe Kopf der Datei). Lautstärken in dB wie bei den
## Zwischensequenzen; voice = Sprecher des Haupttexts (spielt einmal beim Öffnen), music = läuft, solange das Briefing
## offen ist.
static func new_brief() -> Dictionary:
	var show := {}
	for key: String in BRIEF_SHOW_KEYS:
		show[key] = true
	return {"codename": "", "sender": "", "location": "", "time": "", "threat": THREAT_AUTO,
		"music": "", "music_volume": 0.0, "voice": "", "voice_volume": 0.0, "show": show,
		"pages": [], "dossiers": [], "markers": [],
		"map": {"auto": true, "center": [0.0, 0.0], "size": BRIEF_MAP_SIZE},
		"armoury": {"choose": true, "weapons": [], "max": ARMOURY_MAX}}


## INTEL-Seite: Überschrift, Text, Bild (Überwachungsfoto), optional ein Ton (Funkspruch, Sprachaufnahme)
static func new_brief_page(id: String) -> Dictionary:
	return {"id": id, "title": BRIEF_PAGE_TITLE, "text": "", "image": "", "audio": "", "audio_volume": 0.0}


## Dossier über ein Ding der Karte (thing = Kennung einer Figur, Waffe, Zone, eines Objekts oder Props). title "" =
## automatisch (Rolle und Kennung, Name der Zone …); die Fakten (Rolle, Waffe, Lebenspunkte …) fügt das Spiel selbst an.
static func new_dossier(id: String, thing: String) -> Dictionary:
	return {"id": id, "thing": thing, "title": "", "text": "", "image": ""}


## Zusätzlicher Marker auf der Lagekarte: an einem Ding (thing) – es wandert mit, wenn das Ding verschoben wird – oder,
## mit thing "", an einem festen Punkt pos.
static func new_marker(id: String, thing: String, pos: Vector3 = Vector3.ZERO) -> Dictionary:
	return {"id": id, "thing": thing, "pos": arr3(pos), "label": "", "color": MARKER_COLORS[0]}


## Lohn einer neuen Mission: automatisch aus der Bedrohung, 25 % bei Wiederholung, keine Belohnungswaffen, die
## Standard-Strafsätze
static func new_reward() -> Dictionary:
	return {"credits": REWARD_AUTO, "replay_percent": REWARD_REPLAY_PERCENT, "weapons": [],
		"penalties": PENALTY_DEFAULTS.duplicate()}


## Spielerfraktion der Mission: in einer Kampagne die der Kampagne, sonst player_faction (gesäubert). Auch für
## ungespeicherte Daten des Editors, in denen gerade erst eine Kampagne gewählt wurde.
static func player_faction_of(data: Dictionary) -> String:
	var campaign := PlayerFaction.sanitize_campaign(data.get("campaign", CAMPAIGN_NONE))
	if campaign != CAMPAIGN_NONE:
		return PlayerFaction.campaign_faction(campaign)
	return PlayerFaction.sanitize(data.get("player_faction", PlayerFaction.DEFAULT))


# ==============================================================================
#  LESBARE FORM (Regelliste im Editor, Zielanzeige im Spiel)
# ==============================================================================

## with_roles = false lässt die Rolle hinter der Kennung weg ("C3D8" statt "C3D8 (rival agent)") – für Listen, die
## schon bei dieser Figur stehen (USED IN SCRIPT im Formular der Figur).
static func condition_text(cond: Dictionary, data: Dictionary = {}, with_roles := true) -> String:
	var neg := bool(cond.get("not", false))
	var text := ""
	match str(cond.get("if", "")):
		COND_START:
			text = "mission starts"
		COND_TIME:
			text = "%ds have passed" % int(float(cond.get("seconds", 0.0)))
		COND_DEAD:
			# Polizeifahrzeug: zerstört ODER seine ganze Besatzung tot (mission_runner, VehicleBody.is_dead)
			var dead_word := "is dead"
			if is_police_vehicle(find(data, "units", str(cond.get("unit", "")))):
				dead_word = "is destroyed or its crew is dead"
			text = "%s %s" % [_unit_ref(data, cond.get("unit", ""), with_roles), dead_word]
		COND_ALL_DEAD:
			text = "all hostiles are dead"
		COND_BODY_FOUND:
			var whose := str(cond.get("unit", ""))
			text = "a body was found" if whose == "" else "the body of %s was found" % _unit_ref(data, whose, with_roles)
		COND_IN_ZONE:
			var who := str(cond.get("who", WHO_ANY_AGENT))
			var subject := "an agent" if who == WHO_ANY_AGENT else ("all agents" if who == WHO_ALL_AGENTS else _unit_ref(data, who, with_roles))
			text = "%s %s in %s" % [subject, "are" if who == WHO_ALL_AGENTS else "is", zone_name(data, str(cond.get("zone", "")))]
		COND_PERSUADED:
			text = "%s is persuaded" % _unit_ref(data, cond.get("unit", ""), with_roles)
		COND_TAKEN:
			text = "%s %s is taken" % [_item_word(data, cond.get("item", "")), _item_ref(data, cond.get("item", ""), with_roles)]
		COND_DELIVERED:
			# "item 8C2F (briefcase) is in EXTRACT" – in der Hand eines Agenten dort oder dort am Boden
			text = "%s %s is in %s" % [_item_word(data, cond.get("item", "")), _item_ref(data, cond.get("item", ""), with_roles),
				zone_name(data, str(cond.get("zone", "")))]
		COND_FLAG:
			text = "flag '%s' is set" % str(cond.get("flag", ""))
		COND_OBJECTIVE:
			# Nummer und Text des Ziels wie auf der Zielkarte ("#1 …") – NIE objective_text(): ein Ziel, das sich selbst
			# prüft, liefe sonst im Kreis. Ohne Daten (oder unbekannt) bleibt die Kennung.
			var goal_id := str(cond.get("objective", ""))
			text = "objective %s is done" % _ref(goal_id)
			var goals: Array = data.get("objectives", [])
			for i in goals.size():
				if goals[i] is Dictionary and str(goals[i].get("id", "")) == goal_id and goal_id != "":
					var own := str(goals[i].get("text", "")).strip_edges()
					text = "objective #%d (%s) is done" % [i + 1, own] if own != "" else "objective #%d is done" % (i + 1)
					break
		COND_AGENTS_DEAD:
			text = "all agents are dead"
		COND_ALARM:
			text = "hostiles raise the alarm"
		COND_TOUCHED:
			var who := str(cond.get("who", WHO_ANY_AGENT))
			var subject := "an agent touches" if who == WHO_ANY_AGENT else (
				"all agents touch" if who == WHO_ALL_AGENTS else _unit_ref(data, who, with_roles) + " touches")
			text = "%s %s" % [subject, object_ref(data, cond.get("object", ""))]
		COND_DESTROYED:
			text = "%s is destroyed" % object_ref(data, cond.get("object", ""))
		COND_DAMAGED:
			var percent := float(cond.get("percent", 0.0))
			if percent <= 0.0:
				text = "%s is hit" % object_ref(data, cond.get("object", ""))
			else:
				text = "%s is %s%% damaged" % [object_ref(data, cond.get("object", "")), _num(percent)]
		COND_COUNTER:
			text = "counter '%s' is %s %s" % [str(cond.get("counter", "")),
				str(cond.get("op", OP_AT_LEAST)).replace("_", " "), _num(cond.get("value", 0.0))]
		COND_TIMER:
			text = "timer '%s' runs out" % str(cond.get("timer", ""))
		COND_HEALTH:
			var who := str(cond.get("who", WHO_ANY_AGENT))
			var subject := "an agent is" if who == WHO_ANY_AGENT else (
				"all agents are" if who == WHO_ALL_AGENTS else _unit_ref(data, who, with_roles) + " is")
			text = "%s at %s%% health or less" % [subject, _num(cond.get("percent", 50.0))]
		COND_COVER_BLOWN:
			# "agent 2's cover is blown by the police"
			text = "%s cover is blown%s" % [_cover_subject(str(cond.get("who", WHO_ANY_AGENT))),
				_cover_by_text(str(cond.get("by", "any")))]
		COND_HQ_DOWN:
			# "the radar of the Unguided HQ is hacked"
			var hq := hq_ref(str(cond.get("faction", HQ_ANY)))
			match str(cond.get("what", HQ_SUPPLY_CUT)):
				HQ_RADAR_DOWN:
					text = "the radar of %s is down" % hq
				HQ_RADAR_HACKED:
					text = "the radar of %s is hacked" % hq
				HQ_RADAR_DESTROYED:
					text = "the radar of %s is destroyed" % hq
				HQ_DESTROYED:
					text = "%s is destroyed" % hq
				_:
					text = "%s is cut off" % hq
		COND_ORDERS_DONE:
			# "5F75 (punk) finished orders A"
			text = "%s finished orders %s" % [_unit_ref(data, cond.get("unit", ""), with_roles),
				OrdersData.set_ref(data, str(cond.get("unit", "")), str(cond.get("orders", "")))]
		COND_ORDERS_STEP:
			# "5F75 (punk) placed the bomb (orders A, step 2)" – was der Schritt tut, steht im Satz
			text = "%s %s" % [_unit_ref(data, cond.get("unit", ""), with_roles), OrdersData.step_condition_text(data, cond)]
		COND_BOMB_ARMED:
			# "the bomb of 5F75 (punk) is armed" / "a mission bomb is armed"
			var bomber := str(cond.get("unit", ""))
			text = "a mission bomb is armed" if bomber == "" else "the bomb of %s is armed" % _unit_ref(data, bomber, with_roles)
		_:
			text = str(cond.get("if", "?"))
	return ("NOT " + text) if neg else text


## Satzanfang von COVER BLOWN: "an agent's" / "every agent's" / "agent 2's" ("someone's" bei kaputtem who)
static func _cover_subject(who: String) -> String:
	if who == WHO_ANY_AGENT:
		return "an agent's"
	if who == WHO_ALL_AGENTS:
		return "every agent's"
	var slot := agent_slot(who)
	return "agent %d's" % (slot + 1) if slot >= 0 else "someone's"


## " by the police" – leer für "any"; Unbekanntes bleibt als Wort stehen (die Prüfung meldet es)
static func _cover_by_text(by: String) -> String:
	if by == "" or by == "any":
		return ""
	return " by " + str(COVER_BY_WORDS.get(by, by))


static func action_text(action: Dictionary, data: Dictionary = {}, with_roles := true) -> String:
	match str(action.get("do", "")):
		ACT_MESSAGE:
			return "show \"%s\"" % str(action.get("text", ""))
		ACT_CUTSCENE:
			var scene := find(data, "cutscenes", str(action.get("cutscene", "")))
			return "play cutscene %s" % (str(scene.get("name", "")) if not scene.is_empty() else _ref(action.get("cutscene", "")))
		ACT_WAIT:
			return "wait %.1fs" % float(action.get("seconds", 0.0))
		ACT_FLAG:
			return "set flag '%s'" % str(action.get("flag", ""))
		ACT_ALARM:
			var ids: Array = action.get("units", [])
			return "alarm " + (_unit_list(data, ids, with_roles) if not ids.is_empty() else "all hostiles")
		ACT_SPAWN, ACT_REMOVE:
			var verb := "spawn " if str(action.get("do", "")) == ACT_SPAWN else "remove "
			var things := _thing_list(data, action, with_roles)
			var flash := " with a flash" if str(action.get("effect", EFFECT_NONE)) == EFFECT_FLASH else ""
			return verb + (things if things != "" else "(nothing)") + flash
		ACT_MOVE:
			# Polizeifahrzeug: fährt hin (mission_runner._move_vehicle) – „walks“ passte nicht
			var verb := "runs" if bool(action.get("run", false)) else "walks"
			if is_police_vehicle(find(data, "units", str(action.get("unit", "")))):
				verb = "drives"
			return "%s %s to %s" % [_unit_ref(data, action.get("unit", ""), with_roles), verb,
				zone_name(data, str(action.get("zone", "")))]
		ACT_WIN:
			return "WIN"
		ACT_FAIL:
			return "FAIL"
		ACT_DESTROY:
			var names := _object_list(data, action.get("objects", []))
			return "destroy " + (names if names != "" else "(nothing)")
		ACT_MOVE_OBJECT:
			var what := object_ref(data, action.get("object", ""))
			var then := " and wait" if bool(action.get("wait", false)) else ""
			if bool(action.get("back", false)):
				return "move %s back%s" % [what, then]
			var offset := v3(action.get("offset", []))
			var turn := float(action.get("turn", 0.0))
			var how := ""
			if not offset.is_zero_approx():
				how = " by (%s, %s, %s)" % [_num(offset.x), _num(offset.y), _num(offset.z)]
			if not is_zero_approx(turn):
				how += "%s turn %s°" % ["," if how != "" else "", _num(turn)]
			return "move %s%s in %.1fs%s" % [what, how, float(action.get("seconds", 0.0)), then]
		ACT_SOUND:
			var file := str(action.get("file", ""))
			var text := "play sound " + (file.get_file() if file != "" else "?")
			match str(action.get("where", WHERE_EVERYWHERE)):
				WHERE_ZONE:
					text += " at " + zone_name(data, str(action.get("zone", "")))
				WHERE_OBJECT:
					text += " at " + object_ref(data, action.get("object", ""))
			return text + (" and wait" if bool(action.get("wait", false)) else "")
		ACT_MUSIC:
			var file := str(action.get("file", ""))
			return ("music: " + file.get_file()) if file != "" else "normal music"
		ACT_EXPLODE:
			if str(action.get("where", WHERE_ZONE)) == WHERE_OBJECT:
				return "explosion at " + object_ref(data, action.get("object", ""))
			return "explosion at " + zone_name(data, str(action.get("zone", "")))
		ACT_SHAKE:
			return "shake screen %.1fs" % float(action.get("seconds", 0.0))
		ACT_KILL:
			var ids: Array = action.get("units", []) if action.get("units", []) is Array else []
			return "kill " + (_unit_list(data, ids, with_roles) if not ids.is_empty() else "(nobody)")
		ACT_HEAL:
			return "heal agents %s%%" % _num(action.get("amount", 0.0))
		ACT_GIVE:
			var weapon := str(action.get("weapon", ""))
			return "give agents " + (Weapons.display_name(weapon).to_lower() if Weapons.WEAPONS.has(weapon) else _ref(weapon))
		ACT_COUNTER:
			var counter := str(action.get("counter", ""))
			var value := float(action.get("value", 0.0))
			if str(action.get("op", OP_ADD)) == OP_SET:
				return "set counter '%s' to %s" % [counter, _num(value)]
			return "counter '%s' %s %s" % [counter, "-" if value < 0.0 else "+", _num(absf(value))]
		ACT_TIMER:
			var timer := str(action.get("timer", ""))
			if str(action.get("op", OP_START)) == OP_STOP:
				return "stop timer '%s'" % timer
			return "start timer '%s' %ss" % [timer, _num(action.get("seconds", 0.0))]
		ACT_RULE:
			return "%s rule '%s'" % ["enable" if bool(action.get("on", true)) else "disable",
				rule_name(data, str(action.get("rule", "")))]
		ACT_ORDERS:
			# "5F75 (punk) runs orders A"
			return "%s runs orders %s" % [_unit_ref(data, action.get("unit", ""), with_roles),
				OrdersData.set_ref(data, str(action.get("unit", "")), str(action.get("orders", "")))]
		ACT_ORDERS_STOP:
			return "%s stops his orders" % _unit_ref(data, action.get("unit", ""), with_roles)
		ACT_DETONATE:
			# "detonate the bombs of 5F75 (punk)" – eine Person kann mehrere angeheftet haben, alle gehen hoch
			var bomber := str(action.get("unit", ""))
			return "detonate all mission bombs" if bomber == "" else "detonate the bombs of %s" % _unit_ref(data, bomber, with_roles)
	return str(action.get("do", "?"))


static func rule_text(rule: Dictionary, data: Dictionary = {}) -> String:
	var parts := PackedStringArray()
	for cond: Dictionary in rule.get("when", []):
		parts.append(condition_text(cond, data))
	var joiner := " OR " if str(rule.get("mode", MODE_ALL)) == MODE_ANY else " AND "
	var acts := PackedStringArray()
	for action: Dictionary in rule.get("do", []):
		acts.append(action_text(action, data))
	return "WHEN %s THEN %s" % [joiner.join(parts) if not parts.is_empty() else "never",
		", ".join(acts) if not acts.is_empty() else "nothing"]


## Anzeige eines Ziels im Spiel: eigener Text, sonst aus den Bedingungen gebaut – als Befehl ("KILL C3D8",
## "REACH EXTRACT"), denn der Spieler liest es als Auftrag im HUD, nicht als Zustandsbeschreibung.
static func objective_text(goal: Dictionary, data: Dictionary = {}) -> String:
	var own := str(goal.get("text", "")).strip_edges()
	if own != "":
		return own
	var parts := PackedStringArray()
	for cond: Dictionary in goal.get("when", []):
		parts.append(_order_text(cond, data))
	var joiner := " OR " if str(goal.get("mode", MODE_ALL)) == MODE_ANY else " AND "
	return joiner.join(parts) if not parts.is_empty() else "OBJECTIVE"


## Eine Bedingung als Befehl an den Spieler. Verneinte und seltene Arten bleiben der Zustandssatz in Großbuchstaben.
static func _order_text(cond: Dictionary, data: Dictionary) -> String:
	if bool(cond.get("not", false)):
		# "NOT TIMER 'BOMB' RUNS OUT" liest sich im HUD wie ein Rätsel – als Frist ist es ein Auftrag
		if str(cond.get("if", "")) == COND_TIMER:
			return "BEFORE TIMER '%s' RUNS OUT" % str(cond.get("timer", "")).to_upper()
		# "NOT AN AGENT'S COVER IS BLOWN" ebenso: als Auftrag heißt es unentdeckt bleiben
		if str(cond.get("if", "")) == COND_COVER_BLOWN:
			var who := str(cond.get("who", WHO_ANY_AGENT))
			var by := _cover_by_text(str(cond.get("by", "any"))).to_upper()
			var slot := agent_slot(who)
			if slot >= 0:
				return "KEEP AGENT %d UNDETECTED%s" % [slot + 1, by]
			if who == WHO_ALL_AGENTS:
				return "KEEP ONE AGENT UNDETECTED%s" % by
			return "STAY UNDETECTED%s" % by
		# "NOT THE BOMB OF 5F75 IS ARMED" ebenso: als Auftrag heißt es entschärfen (eingesammelt oder abgeschossen zählt auch)
		if str(cond.get("if", "")) == COND_BOMB_ARMED:
			var bomber := str(cond.get("unit", ""))
			return "DEFUSE THE MISSION BOMBS" if bomber == "" else "DEFUSE THE BOMB OF " + bomber
		return condition_text(cond, data, false).to_upper()
	match str(cond.get("if", "")):
		COND_DESTROYED:
			return "DESTROY " + object_ref(data, cond.get("object", "")).to_upper()
		COND_DAMAGED:
			var percent := float(cond.get("percent", 0.0))
			var target := object_ref(data, cond.get("object", "")).to_upper()
			return ("HIT " + target) if percent <= 0.0 else ("DAMAGE %s %s%%" % [target, _num(percent)])
		COND_TOUCHED:
			var who := str(cond.get("who", WHO_ANY_AGENT))
			var thing := object_ref(data, cond.get("object", "")).to_upper()
			if who == WHO_ANY_AGENT:
				return "REACH " + thing
			if who == WHO_ALL_AGENTS:
				return "BRING ALL AGENTS TO " + thing
			return "BRING %s TO %s" % [_ref(who), thing]
		COND_TIMER:
			return "WAIT FOR TIMER '%s'" % str(cond.get("timer", "")).to_upper()
		COND_DEAD:
			return "KILL " + _ref(cond.get("unit", ""))
		COND_PERSUADED:
			return "PERSUADE " + _ref(cond.get("unit", ""))
		COND_BODY_FOUND:
			return "BODY FOUND" if str(cond.get("unit", "")) == "" else "BODY OF %s FOUND" % _ref(cond.get("unit", ""))
		COND_IN_ZONE:
			var who := str(cond.get("who", WHO_ANY_AGENT))
			var zone := zone_name(data, str(cond.get("zone", ""))).to_upper()
			if who == WHO_ANY_AGENT:
				return "REACH " + zone
			if who == WHO_ALL_AGENTS:
				return "BRING ALL AGENTS TO " + zone
			return "BRING %s TO %s" % [_ref(who), zone]
		COND_TAKEN:
			var item := find(data, "items", str(cond.get("item", "")))
			if item.is_empty():
				return "TAKE WEAPON " + _ref(cond.get("item", ""))
			return "TAKE THE " + item_name(str(item.get("weapon", ""))).to_upper()
		COND_DELIVERED:
			# "BRING THE BRIEFCASE TO EXTRACT" – Zonenname, sonst ihre Kennung (zone_name)
			var item := find(data, "items", str(cond.get("item", "")))
			var zone := zone_name(data, str(cond.get("zone", ""))).to_upper()
			if item.is_empty():
				return "BRING ITEM %s TO %s" % [_ref(cond.get("item", "")), zone]
			return "BRING THE %s TO %s" % [item_name(str(item.get("weapon", ""))).to_upper(), zone]
		COND_ALL_DEAD:
			return "KILL ALL HOSTILES"
		COND_TIME:
			return "SURVIVE %d S" % int(float(cond.get("seconds", 0.0)))
		COND_HQ_DOWN:
			# "HACK THE RADAR OF THE POLICE HQ" / "CUT OFF A FACTION HQ"
			var faction := str(cond.get("faction", HQ_ANY))
			var hq := "A FACTION HQ" if faction == HQ_ANY else hq_ref(faction).to_upper()
			match str(cond.get("what", HQ_SUPPLY_CUT)):
				HQ_RADAR_DOWN:
					return "TAKE DOWN THE RADAR OF " + hq
				HQ_RADAR_HACKED:
					return "HACK THE RADAR OF " + hq
				HQ_RADAR_DESTROYED:
					return "DESTROY THE RADAR OF " + hq
				HQ_DESTROYED:
					return "DESTROY " + hq
			return "CUT OFF " + hq
	return condition_text(cond, data, false).to_upper()


static func zone_name(data: Dictionary, id: String) -> String:
	var zone := find(data, "zones", id)
	if zone.is_empty():
		return "zone ?" if id == "" else "zone " + id
	return str(zone.get("name", id))


static func _ref(value: Variant) -> String:
	var s := str(value)
	return s if s != "" else "?"


## Figur im Satz: "C3D8 (rival agent)" – die Kennung allein sagt einem Menschen nichts, die Rolle schon.
static func _unit_ref(data: Dictionary, value: Variant, with_roles := true) -> String:
	var id := str(value)
	if id == "" or not with_roles:
		return _ref(id)
	var unit := find(data, "units", id)
	if unit.is_empty():
		return id
	if is_spider(unit):
		return "%s (militia spider)" % id
	if is_police_vehicle(unit):
		return "%s (%s)" % [id, vehicle_name(unit).to_lower()]
	var role := str(unit.get("role", ""))
	return "%s (%s)" % [id, str(ROLE_WORDS.get(role, role.replace("_", " ")))]


static func _unit_list(data: Dictionary, ids: Array, with_roles := true) -> String:
	var names := PackedStringArray()
	for id: Variant in ids:
		names.append(_unit_ref(data, id, with_roles))
	return ", ".join(names)


## Waffe im Satz: "8C2F (long range rifle)", Missionsgegenstand "8C2F (briefcase)"
static func _item_ref(data: Dictionary, value: Variant, with_roles := true) -> String:
	var id := str(value)
	if id == "" or not with_roles:
		return _ref(id)
	var item := find(data, "items", id)
	if item.is_empty():
		return id
	return "%s (%s)" % [id, item_name(str(item.get("weapon", ""))).to_lower()]


## Objekt im Satz: "object 3F9A"; ein Prop mit seiner Sorte ("street light 3F9A", "crate 1B2C") – so weiß der Leser
## der Regelliste, welches der Dinge auf der Karte gemeint ist. Ohne Daten oder gelöscht bleibt "object <Kennung>".
static func object_ref(data: Dictionary, value: Variant) -> String:
	var id := str(value)
	if id == "":
		return "object ?"
	var prop := _find_in_city(data, "props", id)
	if not prop.is_empty():
		var kind := str(prop.get("kind", "")).replace("_", " ").strip_edges()
		return "%s %s" % [kind if kind != "" else "prop", id]
	return "object " + id


static func _object_list(data: Dictionary, ids: Variant) -> String:
	var names := PackedStringArray()
	for id: Variant in (ids if ids is Array else []):
		names.append(object_ref(data, id))
	return ", ".join(names)


## Alles, was eine SPAWN-/REMOVE-Aktion nennt, in einem Satzteil: Figuren, dann Objekte, dann Waffen ("weapon 8C2F
## (uzi)", Missionsgegenstände "item 8C2F (briefcase)"). Leer, wenn die Aktion nichts nennt.
static func _thing_list(data: Dictionary, action: Dictionary, with_roles := true) -> String:
	var parts := PackedStringArray()
	var units: Variant = action.get("units", [])
	if units is Array and not (units as Array).is_empty():
		parts.append(_unit_list(data, units, with_roles))
	var objects := _object_list(data, action.get("objects", []))
	if objects != "":
		parts.append(objects)
	var items: Variant = action.get("items", [])
	for id: Variant in (items if items is Array else []):
		parts.append(_item_word(data, id) + " " + _item_ref(data, id, with_roles))
	return ", ".join(parts)


## Regel im Satz: ihr Name (den hat der Nutzer vergeben), sonst die Kennung.
static func rule_name(data: Dictionary, id: String) -> String:
	var rule := find(data, "rules", id)
	if rule.is_empty():
		return _ref(id)
	return str(rule.get("name", id))


## Zahl im Satz: ganze Zahlen ohne ".0" ("counter 'kills' is at least 3"), sonst auf zwei Stellen.
static func _num(value: Variant) -> String:
	var v := float(value)
	if is_equal_approx(v, roundf(v)):
		return str(int(roundf(v)))
	return str(snappedf(v, 0.01))


# ==============================================================================
#  PRÜFEN (Missionsprüfung im Editor)
# ==============================================================================

## Probleme der Mission als lesbare Zeilen (Englisch, der Editor zeigt sie an) – nur die FEHLER. Leer = spielbar.
## Für PLAY, den Runner und alle, die nur wissen wollen, ob etwas kaputt ist; Hinweise stehen in validate_entries.
static func validate(data: Dictionary) -> Array[String]:
	var problems: Array[String] = []
	for entry: Dictionary in validate_entries(data):
		if String(entry["level"]) == "error":
			problems.append(String(entry["text"]))
	return problems


## Hängt ein Ziel nur an NOT COVER BLOWN (alle Bedingungen so, oder eine davon bei ANY)? Dann wäre es beim Start erledigt.
static func _undetected_only(goal: Dictionary) -> bool:
	var conds: Array = goal.get("when", [])
	var any_mode := str(goal.get("mode", MODE_ALL)) == MODE_ANY
	var count := 0
	for cond: Variant in conds:
		if cond is Dictionary and str((cond as Dictionary).get("if", "")) == COND_COVER_BLOWN and bool((cond as Dictionary).get("not", false)):
			count += 1
	return count > 0 and (any_mode or count == conds.size())


## NOT BOMB IS ARMED ohne „die Bombe liegt“ daneben (Ziel oder Regel)? Vor dem Anheften ist es schon wahr – das Ziel wäre
## sofort erfüllt, die Regel liefe beim Start. Erst mit ORDER STEP DONE / FINISHED ORDERS (ALL) heißt es „entschärft,
## eingesammelt oder hochgegangen“.
static func _defuse_unanchored(owner: Dictionary) -> bool:
	var conds: Array = owner.get("when", []) if owner.get("when") is Array else []
	var defuse := false
	var planted := false
	for cond: Variant in conds:
		if not (cond is Dictionary):
			continue
		var test := str((cond as Dictionary).get("if", ""))
		var neg := bool((cond as Dictionary).get("not", false))
		if test == COND_BOMB_ARMED and neg:
			defuse = true
		elif (test == COND_ORDERS_STEP or test == COND_ORDERS_DONE) and not neg:
			planted = true
	return defuse and (not planted or str(owner.get("mode", MODE_ALL)) == MODE_ANY)


## Missionsprüfung als Einträge {text, level, kind, id}. level "error" = die Mission läuft so nicht wie gedacht
## (PLAY fragt nach), "hint" = vermutlich ein Versehen, hält aber nichts auf. kind + id sagen dem Editor, wohin ein
## Klick auf den Eintrag springt: "rule" / "objective" / "cutscene" (Kennung; "objective" mit "" = die Zielliste),
## "fail" (Nummer in der Niederlage-Liste als Text), "unit" / "zone" / "item" (Kennung), "object" / "prop" (Kennung
## aus city.objects bzw. city.props – der Editor wählt das Ding auf der Karte aus), "squad" (Agent 0..3 als Text),
## "brief" (Kennung einer INTEL-Seite, eines Dossiers oder Kartenmarkers; "" = das Briefing selbst).
## Manche Einträge tragen zusätzlich "code" (z. B. "no_route") – daran hängt der Editor eine Sofortlösung.
## "never_spawned" gibt es für Figuren, Waffen, Objekte und Props: die Sofortlösung setzt spawn auf "start"
## (find_thing findet den Eintrag in jeder dieser Listen).
static func validate_entries(data: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var add := func(text: String, level: String, kind: String, id: String) -> void:
		out.append({"text": text, "level": level, "kind": kind, "id": id})
	var units := {}
	for unit: Dictionary in data.get("units", []):
		units[String(unit.get("id", ""))] = unit
		var points: Array = unit.get("patrol", {}).get("points", [])
		if is_police_vehicle(unit):
			_validate_vehicle(data, unit, points, add)
			continue
		if String(unit.get("behavior", "")) == BEHAVIOR_PATROL and points.size() < 1:
			add.call("%s patrols but has no waypoints." % unit["id"], "error", "unit", String(unit["id"]))
			out.back()["code"] = "no_route"   # code: der Editor bietet dazu eine Sofortlösung an
	var zones := {}   # Kennung -> Eintrag (DELIVERED fragt Lage und Radius)
	for zone: Dictionary in data.get("zones", []):
		zones[String(zone.get("id", ""))] = zone
	var items := {}   # Kennung -> Eintrag (spawn wird gebraucht)
	for item: Dictionary in data.get("items", []):
		var item_id := String(item.get("id", ""))
		items[item_id] = item
		# Unbekannte Kennung (von Hand, Tippfehler): mission_runner._place_item legt dann nichts hin – das Ziel "holen"
		# oder "abliefern" wäre unlösbar
		var thing := str(item.get("weapon", ""))
		if not Weapons.WEAPONS.has(thing) and not Cargo.has(thing):
			add.call("%s: unknown weapon or item '%s' – nothing will lie there." % [item_id, thing], "error", "item", item_id)
	# Objekte und Props getrennt: nur Objekte haben indestructible/physics, nur Objekte können sich bewegen.
	# Einträge ohne Kennung zählen nicht – sonst gälte ein leeres "object"-Feld als gewählt.
	var objects := {}
	for obj: Variant in _city_list(data, "objects"):
		if obj is Dictionary and str((obj as Dictionary).get("id", "")) != "":
			objects[str((obj as Dictionary).get("id", ""))] = obj
	var props := {}
	for prop: Variant in _city_list(data, "props"):
		if prop is Dictionary and str((prop as Dictionary).get("id", "")) != "":
			props[str((prop as Dictionary).get("id", ""))] = prop
	# Audiodateien: resolve_path fragt die Platte – jede Datei nur einmal je Prüfung (der Editor prüft nach jeder Änderung)
	var audio_ok := {}
	var has_audio := func(path: String) -> bool:
		if not audio_ok.has(path):
			audio_ok[path] = AudioLoader.resolve_path(path) != ""
		return bool(audio_ok[path])
	var scenes := {}
	for scene: Dictionary in data.get("cutscenes", []):
		scenes[String(scene.get("id", ""))] = true
		var scene_id := str(scene.get("id", ""))
		var scene_name := str(scene.get("name", scene_id))
		if (scene.get("shots", []) as Array).is_empty():
			add.call("Cutscene '%s' has no shots." % scene_name, "error", "cutscene", scene_id)
		var music := str(scene.get("music", ""))
		if music != "" and not bool(has_audio.call(music)):
			add.call("Cutscene '%s': music file %s not found." % [scene_name, music.get_file()], "error", "cutscene", scene_id)
		var shots: Array = scene.get("shots", []) if scene.get("shots", []) is Array else []
		for i in shots.size():
			if not (shots[i] is Dictionary):
				continue
			var audio := str((shots[i] as Dictionary).get("audio", ""))
			if audio != "" and not bool(has_audio.call(audio)):
				add.call("Cutscene '%s', shot %d: audio file %s not found." % [scene_name, i + 1, audio.get_file()], "error",
					"cutscene", scene_id)
	var goals := {}
	for goal: Dictionary in data.get("objectives", []):
		goals[String(goal.get("id", ""))] = true
	var checked := {}   # Merker, die geprüft werden -> {kind, id} der ersten Stelle (dorthin springt der Fehler)
	var counters_checked := {}   # Zähler, die geprüft werden -> {kind, id} der ersten Stelle
	var timers_checked := {}     # Countdowns, auf deren Ablauf etwas wartet -> {kind, id} der ersten Stelle
	var check_cond := func(cond: Dictionary, where: String, kind: String, id: String) -> void:
		match String(cond.get("if", "")):
			COND_DEAD, COND_PERSUADED:
				var unit_id := String(cond.get("unit", ""))
				if not units.has(unit_id):
					add.call("%s: no person chosen (or it was deleted)." % where, "error", kind, id)
				elif String(cond.get("if", "")) == COND_PERSUADED and is_spider(units[unit_id]):
					# Die Spinne ist eine Maschine: das Persuadertron wirkt nicht (spider_body.persuaded_by bleibt null)
					add.call("%s: %s is a MILITIA SPIDER – it can never be persuaded (use KILL)." % [where, unit_id],
						"hint", kind, id)
				elif String(cond.get("if", "")) == COND_PERSUADED and is_police_vehicle(units[unit_id]):
					# Ein Fahrzeug lässt sich nicht bekehren – nur die Beamten, die aussteigen (die gehören nicht zur Mission)
					add.call("%s: %s is a %s – a vehicle can never be persuaded (use DIES / DESTROYED)." % [where, unit_id,
						vehicle_name(units[unit_id])], "hint", kind, id)
			COND_BODY_FOUND:
				var whose := String(cond.get("unit", ""))
				if whose != "" and not units.has(whose):
					add.call("%s: the person was deleted (empty = any body)." % where, "error", kind, id)
			COND_IN_ZONE:
				if not zones.has(String(cond.get("zone", ""))):
					add.call("%s: no zone chosen (or it was deleted)." % where, "error", kind, id)
				var who := String(cond.get("who", WHO_ANY_AGENT))
				if who != WHO_ANY_AGENT and who != WHO_ALL_AGENTS and not units.has(who):
					add.call("%s: the person in the zone was deleted." % where, "error", kind, id)
			COND_TAKEN:
				if not items.has(String(cond.get("item", ""))):
					add.call("%s: no weapon or item chosen (or it was deleted)." % where, "error", kind, id)
			COND_DELIVERED:
				var item_id := str(cond.get("item", ""))
				var zone_id := str(cond.get("zone", ""))
				if not items.has(item_id):
					add.call("%s: no item chosen to deliver (or it was deleted)." % where, "error", kind, id)
				if not zones.has(zone_id):
					add.call("%s: no zone chosen to deliver to (or it was deleted)." % where, "error", kind, id)
				elif items.has(item_id) and not bool(cond.get("not", false)) and not is_scripted(items[item_id]) \
						and _lies_in_zone(items[item_id], zones[zone_id]):
					# Liegt schon beim Start in der Zone: als Ziel sofort erfüllt – fast immer die falsche Zone gewählt
					add.call("%s: %s already lies inside %s at the start – this is true at once." % [where,
						_item_ref(data, item_id), zone_name(data, zone_id)], "hint", kind, id)
			COND_OBJECTIVE:
				if not goals.has(String(cond.get("objective", ""))):
					add.call("%s: no objective chosen." % where, "error", kind, id)
			COND_FLAG:
				var flag := String(cond.get("flag", "")).strip_edges()
				if flag == "":
					add.call("%s: FLAG IS SET has no flag name." % where, "error", kind, id)
				elif not checked.has(flag):
					checked[flag] = {"kind": kind, "id": id}
			COND_TOUCHED, COND_DESTROYED, COND_DAMAGED:
				var test := str(cond.get("if", ""))
				var obj_id := str(cond.get("object", ""))
				if not objects.has(obj_id) and not props.has(obj_id):
					add.call("%s: no object chosen (or it was deleted)." % where, "error", kind, id)
				elif test != COND_TOUCHED and objects.has(obj_id) and bool((objects[obj_id] as Dictionary).get("indestructible", false)):
					# unzerstörbar = weder destruction.gd noch props.gd melden es an: kein Treffer, keine Zerstörung
					add.call("%s: object %s is INDESTRUCTIBLE – it can never be %s." % [where, obj_id,
						"destroyed" if test == COND_DESTROYED else "damaged"], "hint", kind, id)
				if test == COND_TOUCHED:
					var who := str(cond.get("who", WHO_ANY_AGENT))
					if who != WHO_ANY_AGENT and who != WHO_ALL_AGENTS and not units.has(who):
						add.call("%s: the person who should touch the object was deleted." % where, "error", kind, id)
			COND_HEALTH:
				var who := str(cond.get("who", WHO_ANY_AGENT))
				if who != WHO_ANY_AGENT and who != WHO_ALL_AGENTS and not units.has(who):
					add.call("%s: the hurt person was deleted." % where, "error", kind, id)
			COND_COVER_BLOWN:
				var who := str(cond.get("who", WHO_ANY_AGENT))
				if who != WHO_ANY_AGENT and who != WHO_ALL_AGENTS and agent_slot(who) < 0:
					add.call("%s: COVER BLOWN needs ANY AGENT, ALL AGENTS or AGENT 1-4." % where, "error", kind, id)
				var by := str(cond.get("by", "any"))
				if not COVER_BY.has(by):
					add.call("%s: COVER BLOWN by '%s' is unknown – choose ANYONE or a faction." % [where, by], "error", kind, id)
				# Ein Ziel "Tarnung fliegt auf" ist fast immer verkehrt herum gemeint. NICHT zu NOT raten: Ein Ziel ist erledigt,
				# sobald es einmal wahr ist – "unentdeckt" gehört in die Niederlagen (oder mit REACH ZONE o. Ä. kombiniert).
				if kind == "objective" and not bool(cond.get("not", false)):
					add.call("%s asks for a blown cover – to make the agents stay undetected, add COVER BLOWN as a DEFEAT condition instead." % where, "hint", kind, id)
			COND_HQ_DOWN:
				var hq_faction := str(cond.get("faction", HQ_ANY))
				var hq_what := str(cond.get("what", HQ_SUPPLY_CUT))
				if not HQ_FACTIONS.has(hq_faction) and hq_faction != HQ_ANY and hq_faction != HQ_ALL:
					add.call("%s: FACTION HQ DOWN for '%s' is unknown – choose an HQ, ANY HQ or EVERY HQ." % [where, hq_faction], "error", kind, id)
				if not HQ_WHATS.has(hq_what):
					add.call("%s: FACTION HQ DOWN '%s' is unknown – choose CUT OFF, a radar state or HQ DESTROYED." % [where, hq_what], "error", kind, id)
				# Freie Karte: Die Zentrale steht nur dort, wo ein Haus ihre Fahne trägt – sonst wählt das Spiel das größte
				# freie Haus, und auf einer kleinen Karte gibt es vielleicht keins: Dann bleibt die Bedingung falsch.
				if HQ_FACTIONS.has(hq_faction) and _is_freeform(data) and not _house_flagged(data, hq_faction):
					add.call("%s: no house on this map is flagged FACTION HQ %s – the game picks one itself, and on a small map there may be none (then this never becomes true)." % [where, hq_faction.to_upper()], "hint", kind, id)
				if HQ_FACTIONS.has(hq_faction) and hq_faction == PlayerFaction.ally(player_faction_of(data)) and (hq_what == HQ_RADAR_HACKED or hq_what == HQ_RADAR_DOWN):
					add.call("%s: the %s is on the player's side – its radar cannot be hacked, only blown up." % [where, str(HQ_NAMES.get(hq_faction, hq_faction))], "hint", kind, id)
				# EVERY HQ + RADAR HACKED: Das verbündete HQ zählt mit, sein Radar lässt sich aber nie hacken (hack_orders)
				var ally_hq := PlayerFaction.ally(player_faction_of(data))
				if hq_faction == HQ_ALL and hq_what == HQ_RADAR_HACKED and HQ_FACTIONS.has(ally_hq):
					add.call("%s: EVERY HQ with RADAR HACKED can never become true while the %s stands – the player's own side cannot hack its radar." % [where, str(HQ_NAMES.get(ally_hq, ally_hq))], "hint" if _is_freeform(data) else "error", kind, id)
			COND_COUNTER:
				var counter := str(cond.get("counter", "")).strip_edges()
				if counter == "":
					add.call("%s: COUNTER REACHES has no counter name." % where, "error", kind, id)
				elif not counters_checked.has(counter):
					counters_checked[counter] = {"kind": kind, "id": id}
			COND_TIMER:
				var timer := str(cond.get("timer", "")).strip_edges()
				if timer == "":
					add.call("%s: TIMER RUNS OUT has no timer name." % where, "error", kind, id)
				elif not timers_checked.has(timer):
					timers_checked[timer] = {"kind": kind, "id": id}
			COND_ORDERS_DONE, COND_ORDERS_STEP:
				# Person fehlt, Satz fehlt, Schritt außerhalb – orders_data.gd kennt das Befehlsformat
				for problem: Variant in OrdersData.condition_problems(cond, data):
					add.call("%s: %s" % [where, str(problem[0])], str(problem[1]), kind, id)
			COND_BOMB_ARMED:
				# Person gelöscht, Spinne, oder sie heftet gar keine REMOTE EXPLOSIVE an (orders_data.bomb_problems)
				for problem: Variant in OrdersData.bomb_problems(cond, data):
					add.call("%s: %s" % [where, str(problem[0])], str(problem[1]), kind, id)
				# Eine Niederlage „NOT BOMB IS ARMED“ ist vor dem Anheften wahr – die Mission wäre sofort verloren
				if kind == "fail" and bool(cond.get("not", false)):
					add.call("%s: NOT BOMB IS ARMED is true before the bomb is planted – the mission would be lost at once." %
						where, "error", kind, id)
	var goal_list: Array = data.get("objectives", [])
	for i in goal_list.size():
		var goal: Dictionary = goal_list[i]
		var goal_id := String(goal.get("id", ""))
		if (goal.get("when", []) as Array).is_empty():
			add.call("Objective #%d has no condition – it would be done at once." % (i + 1), "error", "objective", goal_id)
		elif _undetected_only(goal):
			# NOT COVER BLOWN ist beim Start wahr – allein (oder mit ANY) wäre das Ziel sofort erledigt
			add.call("Objective #%d only asks to stay undetected – that is true at the start, so it would be done at once. Combine it with REACH ZONE (ALL) or use COVER BLOWN as a DEFEAT condition." % (i + 1), "error", "objective", goal_id)
		for cond: Dictionary in goal.get("when", []):
			check_cond.call(cond, "Objective #%d" % (i + 1), "objective", goal_id)
		if _defuse_unanchored(goal):
			add.call("Objective #%d: NOT BOMB IS ARMED is already true before the bomb is planted – add PERSON DID AN ORDER STEP (his PLACE BOMB step) with COMBINE: ALL." %
				(i + 1), "hint", "objective", goal_id)
	var fail_list: Array = data.get("fail", [])
	for i in fail_list.size():
		if fail_list[i] is Dictionary:
			check_cond.call(fail_list[i], "Defeat condition", "fail", str(i))
	var set_by := {}         # Merker -> Kennung der ersten Regel, die ihn setzt
	var played := {}         # Zwischensequenzen, die irgendeine Regel abspielt
	var start_scenes := {}   # Zwischensequenz -> Name der Startregel, die sie schon abspielt
	var counters_set := {}   # Zähler -> Kennung der ersten Regel, die ihn ändert
	var timers_started := {} # Countdowns, die irgendeine Regel startet
	var spawned_things := {} # Objekte, Props und Waffen, die eine SPAWN-Aktion zeigt
	var switched_on := {}    # Regeln, die eine RULE-Aktion einschaltet
	var rule_ids := {}
	for rule: Variant in data.get("rules", []):
		if rule is Dictionary:
			rule_ids[str((rule as Dictionary).get("id", ""))] = true
	for rule: Dictionary in data.get("rules", []):
		var rule_id := String(rule.get("id", ""))
		var name := "Rule '%s'" % String(rule.get("name", rule.get("id", "")))
		if (rule.get("when", []) as Array).is_empty():
			add.call("%s has no condition." % name, "error", "rule", rule_id)
		if (rule.get("do", []) as Array).is_empty():
			add.call("%s does nothing." % name, "error", "rule", rule_id)
		var at_start := false
		for cond: Dictionary in rule.get("when", []):
			check_cond.call(cond, name, "rule", rule_id)
			if String(cond.get("if", "")) == COND_START and not bool(cond.get("not", false)):
				at_start = true
		if _defuse_unanchored(rule):
			add.call("%s: NOT BOMB IS ARMED is already true before the bomb is planted – it would run at the start. Add PERSON DID AN ORDER STEP (his PLACE BOMB step) with COMBINE: ALL." %
				name, "hint", "rule", rule_id)
		for action: Dictionary in rule.get("do", []):
			match String(action.get("do", "")):
				ACT_CUTSCENE:
					var scene_id := String(action.get("cutscene", ""))
					if not scenes.has(scene_id):
						add.call("%s: no cutscene chosen." % name, "error", "rule", rule_id)
						continue
					played[scene_id] = true
					# Zwei Startregeln mit derselben Sequenz: der Spieler sähe das Intro zweimal hintereinander
					if at_start:
						var scene_name := String(find(data, "cutscenes", scene_id).get("name", scene_id))
						if start_scenes.has(scene_id):
							add.call("%s and %s both play cutscene '%s' when the mission starts – it would run twice." % [
								start_scenes[scene_id], name, scene_name], "error", "rule", rule_id)
						else:
							start_scenes[scene_id] = name
				ACT_MOVE:
					if not units.has(String(action.get("unit", ""))) or not zones.has(String(action.get("zone", ""))):
						add.call("%s: SEND PERSON TO ZONE needs a person and a zone." % name, "error", "rule", rule_id)
					elif is_spider(units[String(action.get("unit", ""))]):
						# Die Spinne läuft nur ihre eigene Route (PATROL ROUTE) – ein Laufbefehl des Skripts erreicht sie nicht
						add.call("%s: %s is a MILITIA SPIDER – SEND PERSON TO ZONE does nothing; give it a PATROL ROUTE." % [
							name, String(action.get("unit", ""))], "hint", "rule", rule_id)
					elif is_police_vehicle(units[String(action.get("unit", ""))]) \
							and vehicle_of(units[String(action.get("unit", ""))]) == VEHICLE_FLYER:
						# Die Flugstreife fliegt ihr Raster bzw. Flugnetz – ein Ziel der Regie gibt es für sie nicht (RESPOND schon)
						add.call("%s: %s is an AIR PATROL – SEND TO ZONE does nothing; set its behaviour to RESPOND." % [
							name, String(action.get("unit", ""))], "hint", "rule", rule_id)
				ACT_SPAWN:
					# Abgebrochene Auswahl (ESC bei SPAWN ENEMIES…) oder von Hand angelegt: Die Regel liefe, aber es erschiene nichts
					if _list_field(action, "units").is_empty() and _list_field(action, "objects").is_empty() \
							and _list_field(action, "items").is_empty():
						add.call("%s: SPAWN has nothing chosen." % name, "error", "rule", rule_id)
					for id: Variant in action.get("units", []):
						var unit: Dictionary = units.get(String(id), {})
						if unit.is_empty():
							add.call("%s spawns %s, who was deleted." % [name, id], "error", "rule", rule_id)
						elif String(unit.get("spawn", "")) != SPAWN_SCRIPT:
							add.call("%s spawns %s, but %s is already there at the start (set APPEARS: BY SCRIPT)." % [name, id, id],
								"error", "rule", rule_id)
					for value: Variant in _list_field(action, "objects"):
						var obj_id := str(value)
						spawned_things[obj_id] = true
						var obj: Dictionary = objects.get(obj_id, props.get(obj_id, {}))
						if obj.is_empty():
							add.call("%s spawns object %s, which was deleted." % [name, obj_id], "error", "rule", rule_id)
						elif not is_scripted(obj):
							add.call("%s spawns %s, but it is already there at the start (set APPEARS: BY SCRIPT)." % [name,
								object_ref(data, obj_id)], "error", "rule", rule_id)
					for value: Variant in _list_field(action, "items"):
						var item_id := str(value)
						spawned_things[item_id] = true
						var item: Dictionary = items.get(item_id, {})
						if item.is_empty():
							add.call("%s spawns weapon %s, which was deleted." % [name, item_id], "error", "rule", rule_id)
						elif not is_scripted(item):
							add.call("%s spawns %s %s, but it already lies there at the start (set APPEARS: BY SCRIPT)." % [
								name, _item_word(data, item_id), item_id], "error", "rule", rule_id)
				ACT_FLAG:
					var flag := String(action.get("flag", "")).strip_edges()
					if flag == "":
						add.call("%s: SET FLAG has no flag name." % name, "error", "rule", rule_id)
					elif not set_by.has(flag):
						set_by[flag] = rule_id
				ACT_REMOVE:
					var gone_units := _list_field(action, "units")
					var gone_objects := _list_field(action, "objects")
					var gone_items := _list_field(action, "items")
					if gone_units.is_empty() and gone_objects.is_empty() and gone_items.is_empty():
						add.call("%s: REMOVE has nothing chosen." % name, "error", "rule", rule_id)
					for value: Variant in gone_units:
						if not units.has(str(value)):
							add.call("%s removes %s, who was deleted." % [name, str(value)], "error", "rule", rule_id)
					for value: Variant in gone_objects:
						if not objects.has(str(value)) and not props.has(str(value)):
							add.call("%s removes object %s, which was deleted." % [name, str(value)], "error", "rule", rule_id)
					for value: Variant in gone_items:
						if not items.has(str(value)):
							add.call("%s removes weapon %s, which was deleted." % [name, str(value)], "error", "rule", rule_id)
				ACT_DESTROY:
					var targets := _list_field(action, "objects")
					if targets.is_empty():
						add.call("%s: DESTROY has no object chosen." % name, "error", "rule", rule_id)
					for value: Variant in targets:
						var obj_id := str(value)
						if not objects.has(obj_id) and not props.has(obj_id):
							add.call("%s destroys object %s, which was deleted." % [name, obj_id], "error", "rule", rule_id)
						elif objects.has(obj_id) and bool((objects[obj_id] as Dictionary).get("indestructible", false)):
							# mission_objects.destroy lässt Unzerstörbares nur verschwinden – ohne Trümmer, ohne Knall
							add.call("%s: object %s is INDESTRUCTIBLE – DESTROY only makes it vanish." % [name, obj_id],
								"hint", "rule", rule_id)
				ACT_KILL:
					var victims := _list_field(action, "units")
					if victims.is_empty():
						add.call("%s: KILL has nobody chosen." % name, "error", "rule", rule_id)
					for value: Variant in victims:
						if not units.has(str(value)):
							add.call("%s kills %s, who was deleted." % [name, str(value)], "error", "rule", rule_id)
				ACT_MOVE_OBJECT:
					var obj_id := str(action.get("object", ""))
					if props.has(obj_id):
						# Props (Laternen, Bänke …) stehen in MultiMesh-Feldern und props.gd – kein eigener Körper zum Schieben
						add.call("%s: %s is street furniture – only original objects can move." % [name, object_ref(data, obj_id)],
							"error", "rule", rule_id)
					elif not objects.has(obj_id):
						add.call("%s: MOVE OBJECT has no object chosen (or it was deleted)." % name, "error", "rule", rule_id)
					elif is_walkable_object(objects[obj_id]):
						# Lauffläche mit eigener Navigation und Figuren obendrauf: die Wege lassen sich nicht mitbewegen
						add.call("%s: object %s is WALKABLE – walkable objects cannot move (set PHYSICS: STATIC)." % [name, obj_id],
							"error", "rule", rule_id)
					elif (not bool(action.get("back", false)) and v3(action.get("offset", [])).is_zero_approx()
							and is_zero_approx(float(action.get("turn", 0.0)))):
						add.call("%s: MOVE OBJECT moves %s by nothing – set a distance or a turn." % [name, obj_id],
							"hint", "rule", rule_id)
				ACT_SOUND:
					var file := str(action.get("file", ""))
					if file == "":
						add.call("%s: PLAY SOUND has no sound file chosen." % name, "error", "rule", rule_id)
					elif not bool(has_audio.call(file)):
						add.call("%s: sound file %s not found." % [name, file.get_file()], "error", "rule", rule_id)
					match str(action.get("where", WHERE_EVERYWHERE)):
						WHERE_ZONE:
							if not zones.has(str(action.get("zone", ""))):
								add.call("%s: PLAY SOUND has no zone chosen (or it was deleted)." % name, "error", "rule", rule_id)
						WHERE_OBJECT:
							var obj_id := str(action.get("object", ""))
							if not objects.has(obj_id) and not props.has(obj_id):
								add.call("%s: PLAY SOUND has no object chosen (or it was deleted)." % name, "error", "rule", rule_id)
				ACT_MUSIC:
					var file := str(action.get("file", ""))
					if file != "" and not bool(has_audio.call(file)):
						add.call("%s: music file %s not found." % [name, file.get_file()], "error", "rule", rule_id)
				ACT_EXPLODE:
					if str(action.get("where", WHERE_ZONE)) == WHERE_OBJECT:
						var obj_id := str(action.get("object", ""))
						if not objects.has(obj_id) and not props.has(obj_id):
							add.call("%s: EXPLOSION has no object chosen (or it was deleted)." % name, "error", "rule", rule_id)
					elif not zones.has(str(action.get("zone", ""))):
						add.call("%s: EXPLOSION has no zone chosen (or it was deleted)." % name, "error", "rule", rule_id)
				ACT_GIVE:
					var given := str(action.get("weapon", ""))
					if Cargo.has(given):
						# Missionsgegenstände reisen mit ihrem Etikett (items[]-Kennung) – ein geschenkter Koffer hätte keins
						add.call("%s: GIVE WEAPON cannot hand out the %s – place it as an item instead." % [name,
							Cargo.display_name(given).to_lower()], "error", "rule", rule_id)
					elif not Weapons.WEAPONS.has(given):
						add.call("%s: GIVE WEAPON has no valid weapon chosen." % name, "error", "rule", rule_id)
				ACT_COUNTER:
					var counter := str(action.get("counter", "")).strip_edges()
					if counter == "":
						add.call("%s: CHANGE COUNTER has no counter name." % name, "error", "rule", rule_id)
					elif not counters_set.has(counter):
						counters_set[counter] = rule_id
				ACT_TIMER:
					var timer := str(action.get("timer", "")).strip_edges()
					if timer == "":
						add.call("%s: START / STOP TIMER has no timer name." % name, "error", "rule", rule_id)
					elif str(action.get("op", OP_START)) == OP_START:
						timers_started[timer] = true
				ACT_RULE:
					var target := str(action.get("rule", ""))
					if not rule_ids.has(target):
						add.call("%s: ENABLE / DISABLE RULE has no rule chosen (or it was deleted)." % name, "error", "rule", rule_id)
					elif target == rule_id:
						# sich selbst ausschalten ist ONLY ONCE, sich selbst einschalten tut nie etwas (sie läuft ja gerade)
						add.call("%s switches itself – use ONLY ONCE / EVERY TIME instead." % name, "hint", "rule", rule_id)
					elif bool(action.get("on", true)):
						switched_on[target] = true
				ACT_ORDERS, ACT_ORDERS_STOP:
					for problem: Variant in OrdersData.action_problems(action, data):
						add.call("%s: %s" % [name, str(problem[0])], str(problem[1]), "rule", rule_id)
				ACT_DETONATE:
					# Person gelöscht/Spinne = Fehler; heftet sie keine REMOTE EXPLOSIVE an = Hinweis (orders_data.bomb_problems)
					for problem: Variant in OrdersData.bomb_problems(action, data):
						add.call("%s: %s" % [name, str(problem[0])], str(problem[1]), "rule", rule_id)
	for unit: Dictionary in data.get("units", []):
		if String(unit.get("spawn", "")) != SPAWN_SCRIPT:
			continue
		var spawned := false
		# MOVE, ALARM oder BEFEHLE – sonst steht die Verstärkung nur da, wo sie im Editor steht
		var sent := OrdersData.has_orders(unit)
		for rule: Dictionary in data.get("rules", []):
			for action: Dictionary in rule.get("do", []):
				var ids: Array = action.get("units", []) if action.get("units", []) is Array else []
				match String(action.get("do", "")):
					ACT_SPAWN:
						if ids.has(unit["id"]):
							spawned = true
					ACT_MOVE:
						if String(action.get("unit", "")) == String(unit["id"]):
							sent = true
					ACT_ALARM:
						if ids.has(unit["id"]) or (ids.is_empty() and String(unit.get("team", "")) == TEAM_HOSTILE):
							sent = true
		if not spawned:
			add.call("%s appears BY SCRIPT, but no rule spawns it." % unit["id"], "error", "unit", String(unit["id"]))
			out.back()["code"] = "never_spawned"
		elif not sent and String(unit.get("behavior", "")) == BEHAVIOR_GUARD:
			add.call("%s appears BY SCRIPT, but no rule sends or alarms it – it will only guard where it was placed." % unit["id"],
				"hint", "unit", String(unit["id"]))
	# START ALS KLON: kopierte Person gelöscht oder eine Spinne -> der Agent trüge nur die Rolle (disguise_of fällt darauf
	# zurück). code "disguise_missing": Sofortlösung des Editors = USE THE ROLE ONLY (disguise_unit leeren).
	var slots: Array = data.get("squad", []) if data.get("squad") is Array else []
	for i in slots.size():
		if not (slots[i] is Dictionary):
			continue
		var copy_id := _str_or((slots[i] as Dictionary).get("disguise_unit", ""))
		if copy_id == "":
			continue
		if not units.has(copy_id):
			add.call("Agent %d starts disguised as %s, who was deleted." % [i + 1, copy_id], "error", "squad", str(i))
			out.back()["code"] = "disguise_missing"
		elif is_spider(units[copy_id]):
			add.call("Agent %d starts disguised as %s – a MILITIA SPIDER has no body to copy." % [i + 1, copy_id], "error",
				"squad", str(i))
			out.back()["code"] = "disguise_missing"
		elif is_police_vehicle(units[copy_id]):
			add.call("Agent %d starts disguised as %s – a %s has no body to copy." % [i + 1, copy_id,
				vehicle_name(units[copy_id])], "error", "squad", str(i))
			out.back()["code"] = "disguise_missing"
		elif String((units[copy_id] as Dictionary).get("spawn", "")) == SPAWN_SCRIPT:
			# Der Klon entsteht aus der Saat, nicht aus der lebenden Figur – es geht, aber das Vorbild steht noch nicht da
			add.call("Agent %d starts disguised as %s, who only appears BY SCRIPT – the original is not there at the start." % [
				i + 1, copy_id], "hint", "squad", str(i))
	# INVENTAR (Nutzer 2026-10-12: Raster wie Diablo 2, „Waffen haben eine gewisse Größe“): agent.set_loadout stutzt die Liste
	# in ihrer Reihenfolge (Inventory.fit_in_order – hintere Stücke fallen weg, nie die Waffe in der Hand) – was keinen Platz
	# findet, hat der Agent im Einsatz nicht. Fehler, weil er dann anders ausgerüstet startet, als der Autor es eingetragen hat
	# (gleiche Stufe wie eine Waffe, die nirgends liegen wird). Genannt werden genau die Stücke, die liegen bleiben. Eine LEERE
	# Liste ("alles wie im freien Spiel") nimmt, was passt – so gewollt.
	# RASTER JE BRUST-STUFE (Nutzer 2026-10-12: „weniger Inventarplatz – es sei denn, du hast ein Chest-Upgrade“): 8 x 4 ohne
	# Brust-Mod bis 10 x 8 auf Stufe 3 (Inventory.grid_for). Welche Mods der Spieler hat, weiß die Mission nicht. Darum: passt es
	# nicht einmal ins GRÖSSTE Raster (Inventory.FULL), ist es ein Fehler wie bisher – das trägt kein Agent je. Passt es nur nicht
	# ins KLEINSTE (ohne Brust-Mod, so auch im Editor-Testlauf), ist es ein Hinweis: Wer keine Brust hat, lässt etwas liegen.
	var base_grid := Inventory.grid_for(0)
	for i in slots.size():
		if not (slots[i] is Dictionary):
			continue
		var weapons := _list_field(slots[i], "weapons")
		var overflow: Array = Inventory.fit_in_order(weapons, Inventory.FULL)["dropped"]
		if overflow.is_empty():
			var short: Array = Inventory.fit_in_order(weapons, base_grid)["dropped"]
			if short.is_empty():
				continue
			var without := PackedStringArray()
			for value: Variant in short:
				without.append(Weapons.display_name(str(value)).to_upper())
			add.call("Agent %d needs a CHEST upgrade to carry all of this – in the %d×%d inventory without one, %s %s behind." % [
				i + 1, base_grid.x, base_grid.y, ", ".join(without), "stays" if without.size() == 1 else "stay"],
				"hint", "squad", str(i))
			continue
		var left_behind := PackedStringArray()
		for value: Variant in overflow:
			left_behind.append(Weapons.display_name(str(value)).to_upper())
		add.call("Agent %d's weapons don't fit even in the largest %d×%d inventory – %s %s behind. Remove one or pick smaller weapons." % [
			i + 1, Inventory.FULL.x, Inventory.FULL.y, ", ".join(left_behind), "stays" if left_behind.size() == 1 else "stay"],
			"error", "squad", str(i))
	if goal_list.is_empty():
		var wins := false
		for rule: Dictionary in data.get("rules", []):
			for action: Dictionary in rule.get("do", []):
				if String(action.get("do", "")) == ACT_WIN:
					wins = true
		if not wins:
			add.call("No objectives and no WIN action – the mission can never be won.", "error", "objective", "")
	# Merker: geprüft, aber nie gesetzt = Tippfehler (der Auslöser feuert nie); gesetzt, aber nie geprüft = nur ein Hinweis
	for flag: String in checked:
		if not set_by.has(flag):
			add.call("Flag '%s' is checked but no rule sets it – typo?" % flag, "error", String(checked[flag]["kind"]),
				String(checked[flag]["id"]))
	for flag: String in set_by:
		if not checked.has(flag):
			add.call("Flag '%s' is set but nothing checks it." % flag, "hint", "rule", String(set_by[flag]))
	# Zähler genauso wie Merker
	for counter: String in counters_checked:
		if not counters_set.has(counter):
			add.call("Counter '%s' is checked but no rule changes it – typo?" % counter, "error",
				str(counters_checked[counter]["kind"]), str(counters_checked[counter]["id"]))
	for counter: String in counters_set:
		if not counters_checked.has(counter):
			add.call("Counter '%s' is changed but nothing checks it." % counter, "hint", "rule", str(counters_set[counter]))
	# Countdown, auf den gewartet wird, den aber nichts startet: läuft nie ab, der Auslöser feuert nie
	for timer: String in timers_checked:
		if not timers_started.has(timer):
			add.call("Timer '%s' is checked but no rule starts it – typo?" % timer, "error",
				str(timers_checked[timer]["kind"]), str(timers_checked[timer]["id"]))
	# Objekte, Props und Waffen BY SCRIPT, die keine SPAWN-Aktion zeigt: blieben die ganze Mission unsichtbar.
	# Selber code wie bei Figuren – die Sofortlösung setzt sie auf "von Anfang an da".
	for group: Array in [["object", objects], ["prop", props], ["item", items]]:
		var kind := str(group[0])
		var entries: Dictionary = group[1]
		for thing_id: String in entries:
			if thing_id == "" or not (entries[thing_id] is Dictionary) or not is_scripted(entries[thing_id]):
				continue
			if not spawned_things.has(thing_id):
				var what := (_cap(_item_word(data, thing_id)) + " " + _item_ref(data, thing_id)) if kind == "item" \
					else _cap(object_ref(data, thing_id))
				add.call("%s appears BY SCRIPT, but no rule spawns it." % what, "error", kind, thing_id)
				out.back()["code"] = "never_spawned"
	# Ausgeschaltete Regel, die nie jemand einschaltet: steht nur herum
	for rule: Dictionary in data.get("rules", []):
		if not bool(rule.get("enabled", true)) and not switched_on.has(str(rule.get("id", ""))):
			add.call("Rule '%s' is OFF at the start and no rule switches it on – it never runs." % str(rule.get("name",
				rule.get("id", ""))), "hint", "rule", str(rule.get("id", "")))
	for scene: Dictionary in data.get("cutscenes", []):
		if not played.has(String(scene.get("id", ""))):
			add.call("Cutscene '%s' never plays – no rule starts it." % scene.get("name", scene["id"]), "hint", "cutscene",
				String(scene["id"]))
	# KLEINERE STADT (city.size_blocks, city_size.gd): Jenseits des Rands gibt es weder Boden noch NavMesh – meist Inhalt, der
	# für die volle Stadt gesetzt wurde und beim Verkleinern draußen blieb. Agenten fielen ins Leere (Fehler), alles andere
	# ist nur ein Hinweis: der Editor lässt es zu.
	var side := CitySize.blocks_of(data)
	var beyond := "outside the %d×%d city (CITY SIZE) – there is no ground there." % [side, side]
	var outside := func(entry: Variant) -> bool:
		if not (entry is Dictionary):
			return false
		var at: Variant = (entry as Dictionary).get("pos")
		return at is Array and (at as Array).size() >= 3 and CitySize.outside(data, float(at[0]), float(at[2]))
	for i in slots.size():
		if bool(outside.call(slots[i])):
			add.call("Agent %d starts %s" % [i + 1, beyond], "error", "squad", str(i))
	for unit_id: String in units:
		if bool(outside.call(units[unit_id])):
			add.call("%s stands %s" % [unit_id, beyond], "hint", "unit", unit_id)
	for zone_id: String in zones:
		if bool(outside.call(zones[zone_id])):
			add.call("Zone %s lies %s" % [zone_id, beyond], "hint", "zone", zone_id)
	for item_id: String in items:
		if bool(outside.call(items[item_id])):
			add.call("%s %s lies %s" % [_cap(_item_word(data, item_id)), _item_ref(data, item_id), beyond], "hint", "item",
				item_id)
	for group: Array in [["object", objects], ["prop", props]]:
		var entries: Dictionary = group[1]
		for thing_id: String in entries:
			if bool(outside.call(entries[thing_id])):
				add.call("%s stands %s" % [_cap(object_ref(data, thing_id)), beyond], "hint", str(group[0]), thing_id)
	_validate_brief(data, add, has_audio)
	_validate_reward(data, add)
	# BEFEHLE der Figuren (units[].orders): Sätze ohne Schritte, Ziele weg, Koffer keine Missionssache … (orders_data.gd)
	out.append_array(OrdersData.validate(data))
	return out


## Prüfung des Briefings (Teil von validate_entries; add/has_audio sind dessen Helfer, damit jede Audiodatei je Prüfung
## nur einmal auf der Platte gesucht wird). Fehler: Bild/Ton fehlt, Dossier/Marker zeigt auf Gelöschtes, unbekannte
## Waffe in der Waffenkammer. Hinweise: leeres Dossier, Briefing ganz ohne eigenen Text, zu kleine Waffengrenze.
## POLIZEIFAHRZEUG prüfen (validate_entries): Stadt ohne Polizei, Platz nicht auf der Straße, Wegpunkte (fährt mit dem
## Verkehr), Verhalten, das die Art nicht kann.
static func _validate_vehicle(data: Dictionary, unit: Dictionary, points: Array, add: Callable) -> void:
	var id := str(unit.get("id", ""))
	var what := "%s (%s)" % [id, vehicle_name(unit)]
	var world: Variant = data.get("world")
	if world is Dictionary and not bool((world as Dictionary).get("police", true)):
		# main.gd schaltet dann Besatzungen, Fenstergewehre und Einsatz ab – der Wagen ist bloß Verkehr
		add.call("%s: POLICE is off for this mission (MISSION tab) – the vehicle has no crew and never fights." % what,
			"hint", "unit", id)
	if int(unit.get("level", 0)) != 0:
		add.call("%s stands on a roof or a floor – police vehicles start on the street below it." % what, "hint", "unit", id)
	if not points.is_empty():
		add.call("%s ignores its waypoints – a vehicle drives with the city traffic (PATROL) or comes on ALARM (RESPOND)." % what,
			"hint", "unit", id)
	if not vehicle_behaviors(vehicle_of(unit)).has(str(unit.get("behavior", ""))):
		add.call("%s: an AIR PATROL can't stand still – it patrols (PATROL) or comes on ALARM (RESPOND)." % what,
			"error", "unit", id)
	if unit.has("orders"):
		add.call("%s: vehicles take no ORDERS – use SEND TO ZONE in a rule or behaviour RESPOND." % what, "hint", "unit", id)


static func _validate_brief(data: Dictionary, add: Callable, has_audio: Callable) -> void:
	var raw: Variant = data.get("brief")
	if not (raw is Dictionary):
		return
	var brief: Dictionary = raw
	var image_ok := {}
	var has_image := func(path: String) -> bool:
		if not image_ok.has(path):
			image_ok[path] = TextureLoader.resolve_image(path) != ""
		return bool(image_ok[path])
	for pair: Array in [["music", "music"], ["voice", "narration"]]:
		var file := _str_or(brief.get(pair[0], "")).strip_edges()
		if file != "" and not bool(has_audio.call(file)):
			add.call("Briefing: %s file %s not found." % [pair[1], file.get_file()], "error", "brief", "")
	var pages := _list_field(brief, "pages")
	for i in pages.size():
		if not (pages[i] is Dictionary):
			continue
		var page: Dictionary = pages[i]
		var page_id := _str_or(page.get("id", ""))
		var title := _str_or(page.get("title", "")).strip_edges()
		var where := "Briefing, intel page %d%s" % [i + 1, (" '%s'" % title) if title != "" else ""]
		var image := _str_or(page.get("image", "")).strip_edges()
		if image != "" and not bool(has_image.call(image)):
			add.call("%s: image %s not found." % [where, image.get_file()], "error", "brief", page_id)
		var audio := _str_or(page.get("audio", "")).strip_edges()
		if audio != "" and not bool(has_audio.call(audio)):
			add.call("%s: audio file %s not found." % [where, audio.get_file()], "error", "brief", page_id)
	var dossiers := _list_field(brief, "dossiers")
	for i in dossiers.size():
		if not (dossiers[i] is Dictionary):
			continue
		var dossier: Dictionary = dossiers[i]
		var dossier_id := _str_or(dossier.get("id", ""))
		var thing := _str_or(dossier.get("thing", ""))
		var title := _str_or(dossier.get("title", "")).strip_edges()
		var where := "Briefing, dossier '%s'" % (title if title != "" else (thing if thing != "" else str(i + 1)))
		# Ein Dossier ohne Ding ist erlaubt (Akte über jemanden, der nicht auf der Karte steht) – ein gelöschtes nicht
		if thing != "" and find_thing(data, thing).is_empty():
			add.call("%s: %s was deleted." % [where, thing], "error", "brief", dossier_id)
		var image := _str_or(dossier.get("image", "")).strip_edges()
		if image != "" and not bool(has_image.call(image)):
			add.call("%s: image %s not found." % [where, image.get_file()], "error", "brief", dossier_id)
		if _str_or(dossier.get("text", "")).strip_edges() == "":
			add.call("%s has no text – players only see the automatic facts." % where, "hint", "brief", dossier_id)
	var markers := _list_field(brief, "markers")
	for i in markers.size():
		if not (markers[i] is Dictionary):
			continue
		var marker: Dictionary = markers[i]
		var thing := _str_or(marker.get("thing", ""))
		if thing != "" and find_thing(data, thing).is_empty():
			var label := _str_or(marker.get("label", "")).strip_edges()
			add.call("Briefing, map marker '%s': %s was deleted." % [label if label != "" else str(i + 1), thing], "error",
				"brief", _str_or(marker.get("id", "")))
	if _str_or(data.get("briefing", "")).strip_edges() == "" and pages.is_empty():
		add.call("The briefing has no text and no intel pages – players only see the automatic summary.", "hint", "brief", "")
	var armoury: Variant = brief.get("armoury")
	if armoury is Dictionary:
		for value: Variant in _list_field(armoury, "weapons"):
			if not Weapons.WEAPONS.has(str(value)):
				add.call("Briefing: the armoury offers an unknown weapon '%s'." % str(value), "error", "brief", "")
		# Die Grenze gilt für EIGENE Ausrüstungen – eine Vorgabe, die schon mehr trägt, könnte der Spieler nie nachbauen
		var limit := int(_num_or(armoury.get("max", ARMOURY_MAX), ARMOURY_MAX))
		var squad: Array = data.get("squad", []) if data.get("squad", []) is Array else []
		for i in squad.size():
			if not (squad[i] is Dictionary):
				continue
			var count := 0
			for value: Variant in _list_field(squad[i], "weapons"):
				if Weapons.WEAPONS.has(str(value)) and not Weapons.is_item(str(value)):
					count += 1
			if count > limit:
				add.call("Briefing: the armoury allows %d weapons per agent, but agent %d starts with %d." % [limit, i + 1,
					count], "hint", "brief", "")
				break


## Prüfung des Lohns (Teil von validate_entries). Der Editor zeigt ihn im BRIEFING-Tab (Karte REWARD & PENALTIES) –
## deshalb kind "brief". Fehler: unbekannte Belohnungswaffe (Tippfehler von Hand – der Spieler bekäme sie nie).
static func _validate_reward(data: Dictionary, add: Callable) -> void:
	var raw: Variant = data.get("reward")
	if not (raw is Dictionary):
		return
	for value: Variant in _list_field(raw, "weapons"):
		if not Weapons.WEAPONS.has(str(value)):
			add.call("Reward: unknown weapon '%s' – players would never receive it." % str(value), "error", "brief", "")


## Wo verweist das Skript auf dieses Ding? kind: "unit" | "zone" | "item" | "object" (auch Props – "prop" gilt
## gleich) | "rule" | "cutscene" | "objective".
## Liefert [{text, where: "objective"|"fail"|"rule"|"brief"|"squad", id, index}]: id ist die Kennung des Ziels bzw. der
## Regel (bei "fail" die Nummer in der Niederlage-Liste als Text, bei "brief" die des Dossiers/Kartenmarkers, bei "squad"
## der Platz des Agenten 0..3 als Text, der diese Person als Klon trägt), index die
## Stelle in seiner Liste. Für die Warnung vor dem
## Löschen und USED IN SCRIPT im Formular der Figur/Zone/Waffe/des Objekts.
static func references(data: Dictionary, kind: String, id: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if id == "":
		return out
	# Objekte und Props teilen sich das Feld "object" – der Editor darf beide Markerarten so fragen, wie sie heißen
	if kind == "prop":
		kind = "object"
	var seen := {}
	var push := func(text: String, where: String, owner: String, index: int) -> void:
		var key := "%s|%s|%s" % [where, owner, text]
		if not seen.has(key):
			seen[key] = true
			out.append({"text": text, "where": where, "id": owner, "index": index})
	var goals: Array = data.get("objectives", [])
	for i in goals.size():
		if not (goals[i] is Dictionary):
			continue
		for cond: Variant in goals[i].get("when", []):
			if cond is Dictionary and _cond_uses(cond, kind, id):
				push.call("OBJECTIVE #%d – %s" % [i + 1, condition_text(cond, data, false).to_upper()], "objective",
					str(goals[i].get("id", "")), i)
	var fail: Array = data.get("fail", [])
	for i in fail.size():
		if fail[i] is Dictionary and _cond_uses(fail[i], kind, id):
			push.call("DEFEAT – %s" % condition_text(fail[i], data, false).to_upper(), "fail", str(i), i)
	var rules: Array = data.get("rules", [])
	for i in rules.size():
		if not (rules[i] is Dictionary):
			continue
		var rule: Dictionary = rules[i]
		var head := "RULE '%s'" % str(rule.get("name", rule.get("id", "")))
		for cond: Variant in rule.get("when", []):
			if cond is Dictionary and _cond_uses(cond, kind, id):
				push.call("%s – WHEN %s" % [head, condition_text(cond, data, false)], "rule", str(rule.get("id", "")), i)
		for action: Variant in rule.get("do", []):
			if action is Dictionary and _action_uses(action, kind, id):
				push.call("%s – THEN %s" % [head, action_text(action, data, false)], "rule", str(rule.get("id", "")), i)
	# BEFEHLE: Schritte, die zu diesem Ding gehen oder es aufheben (where "orders", id = Kennung der Figur mit den Befehlen –
	# der Editor wählt sie aus; ihr Formular zeigt die Schritte)
	for ref: Dictionary in OrdersData.references(data, kind, id):
		push.call(str(ref["text"]), "orders", str(ref["unit"]), int(ref["index"]))
	# START ALS KLON: Agenten, die diese Person kopieren (where "squad", id = Platz 0..3 als Text)
	if kind == "unit":
		var slots: Array = data.get("squad", []) if data.get("squad") is Array else []
		for i in slots.size():
			if slots[i] is Dictionary and _str_or((slots[i] as Dictionary).get("disguise_unit", "")) == id:
				push.call("AGENT %d STARTS DISGUISED AS THIS PERSON" % (i + 1), "squad", str(i), i)
	# Briefing: Dossiers und Kartenmarker zeigen auf Dinge der Karte – Löschen warnt davor wie vor Skriptverweisen.
	# id = Kennung des Dossiers bzw. Markers, index = Stelle in seiner Liste.
	var brief: Variant = data.get("brief")
	if brief is Dictionary and kind in ["unit", "zone", "item", "object"]:
		var dossiers := _list_field(brief, "dossiers")
		for i in dossiers.size():
			if dossiers[i] is Dictionary and _str_or(dossiers[i].get("thing", "")) == id:
				var title := _str_or(dossiers[i].get("title", "")).strip_edges()
				push.call("BRIEFING – DOSSIER '%s'" % (title.to_upper() if title != "" else id), "brief",
					_str_or(dossiers[i].get("id", "")), i)
		var markers := _list_field(brief, "markers")
		for i in markers.size():
			if markers[i] is Dictionary and _str_or(markers[i].get("thing", "")) == id:
				var label := _str_or(markers[i].get("label", "")).strip_edges()
				push.call("BRIEFING – MAP MARKER '%s'" % (label.to_upper() if label != "" else id), "brief",
					_str_or(markers[i].get("id", "")), i)
	return out


static func _cond_uses(cond: Dictionary, kind: String, id: String) -> bool:
	match kind:
		"unit":
			match str(cond.get("if", "")):
				COND_DEAD, COND_PERSUADED, COND_BODY_FOUND:
					return str(cond.get("unit", "")) == id
				COND_IN_ZONE, COND_TOUCHED, COND_HEALTH:
					return str(cond.get("who", "")) == id
				COND_ORDERS_DONE, COND_ORDERS_STEP, COND_BOMB_ARMED:
					return str(cond.get("unit", "")) == id
		"zone":
			return str(cond.get("if", "")) in [COND_IN_ZONE, COND_DELIVERED] and str(cond.get("zone", "")) == id
		"item":
			return str(cond.get("if", "")) in [COND_TAKEN, COND_DELIVERED] and str(cond.get("item", "")) == id
		"objective":
			return str(cond.get("if", "")) == COND_OBJECTIVE and str(cond.get("objective", "")) == id
		"object", "prop":
			return str(cond.get("if", "")) in [COND_TOUCHED, COND_DESTROYED, COND_DAMAGED] and str(cond.get("object", "")) == id
	return false


static func _action_uses(action: Dictionary, kind: String, id: String) -> bool:
	var act := str(action.get("do", ""))
	match kind:
		"unit":
			match act:
				ACT_ALARM, ACT_SPAWN, ACT_REMOVE, ACT_KILL:
					return _list_field(action, "units").has(id)
				ACT_MOVE, ACT_ORDERS, ACT_ORDERS_STOP, ACT_DETONATE:
					return str(action.get("unit", "")) == id
		"zone":
			match act:
				ACT_MOVE:
					return str(action.get("zone", "")) == id
				ACT_SOUND, ACT_EXPLODE:
					# nur, wenn die Zone wirklich der Ort ist – ein liegengebliebenes Feld bei "everywhere" zählt nicht
					return str(action.get("where", "")) == WHERE_ZONE and str(action.get("zone", "")) == id
		"item":
			if act == ACT_SPAWN or act == ACT_REMOVE:
				return _list_field(action, "items").has(id)
		"object", "prop":
			match act:
				ACT_SPAWN, ACT_REMOVE, ACT_DESTROY:
					return _list_field(action, "objects").has(id)
				ACT_MOVE_OBJECT:
					return str(action.get("object", "")) == id
				ACT_SOUND, ACT_EXPLODE:
					return str(action.get("where", "")) == WHERE_OBJECT and str(action.get("object", "")) == id
		"rule":
			return act == ACT_RULE and str(action.get("rule", "")) == id
		"cutscene":
			return act == ACT_CUTSCENE and str(action.get("cutscene", "")) == id
	return false


# ==============================================================================
#  LADEN / SPEICHERN
# ==============================================================================

static func missions_dir() -> String:
	# Aus dem Godot-Editor heraus (nicht exportiert) liegt das Projekt offen auf der Platte
	if OS.has_feature("editor"):
		return RES_DIR
	return USER_DIR


static func path_for(title: String) -> String:
	return missions_dir() + slug(title) + EXT


## Dateiname aus dem Titel: "Operation Night Owl" -> "operation_night_owl"
static func slug(title: String) -> String:
	var out := ""
	for c in title.to_lower().strip_edges():
		if (c >= "a" and c <= "z") or (c >= "0" and c <= "9"):
			out += c
		elif not out.ends_with("_"):
			out += "_"
	out = out.trim_prefix("_").trim_suffix("_")
	return out if out != "" else "mission"


static func free_roam_path() -> String:
	var custom := USER_DIR + FREE_ROAM_PATH.get_file()
	if FileAccess.file_exists(custom) and is_free_roam(load_file(custom)):
		return custom
	return FREE_ROAM_PATH


static func save_file(data: Dictionary, path: String) -> Error:
	var dir := path.get_base_dir()
	if not DirAccess.dir_exists_absolute(dir):
		var err := DirAccess.make_dir_recursive_absolute(dir)
		if err != OK:
			return err
	# Erst die vollständige Ausgabe prüfen. Das Original bleibt bis zum Austausch erhalten.
	var tmp := path + ".tmp"
	var file := FileAccess.open(tmp, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	data["format"] = FORMAT
	data["version"] = VERSION
	# KLEINERE STADT (city_size.gd): Die Datei hält Orte der vollen Stadt. Umgerechnet wird eine Kopie – data ist im Editor der
	# Arbeitsstand und bleibt in Koordinaten der gebauten Stadt.
	var out := data
	if CitySize.converts(data):
		out = data.duplicate(true)
		CitySize.to_file(out)
	# KELLER (levels.gd): Im Speicher 28/29, in der Datei -1/-2 – ebenfalls nur auf einer Kopie (data bleibt Arbeitsstand)
	if _has_basement_levels(out):
		if is_same(out, data):
			out = data.duplicate(true)
		_levels_to_file(out)
	var bytes := JSON.stringify(out, "\t", false).to_utf8_buffer()
	var written := file.store_buffer(bytes)
	file.flush()
	var status := file.get_error()
	file.close()
	if not written or status != OK or FileAccess.get_file_as_bytes(tmp) != bytes:
		DirAccess.remove_absolute(tmp)
		return ERR_FILE_CANT_WRITE
	# Auch auf Systemen, die das Ziel vor dem Umbenennen entfernen, bleibt eine Kopie.
	var backup := path + ".bak"
	if FileAccess.file_exists(path):
		var copied := DirAccess.copy_absolute(path, backup)
		if copied != OK or FileAccess.get_file_as_bytes(backup) != FileAccess.get_file_as_bytes(path):
			DirAccess.remove_absolute(tmp)
			return ERR_FILE_CANT_WRITE
	var moved := DirAccess.rename_absolute(tmp, path)
	if moved != OK:
		if not FileAccess.file_exists(path) and FileAccess.file_exists(backup):
			DirAccess.copy_absolute(backup, path)
		return moved
	var cache: Dictionary = Engine.get_meta(LIST_CACHE_META, {})
	cache.erase(path)
	return OK


## Lädt eine Mission und füllt fehlende Felder mit Vorgaben auf. Leeres Dictionary, wenn die Datei fehlt oder
## kein Missionsformat enthält.
static func load_file(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (parsed is Dictionary):
		push_warning("Mission %s: kein gültiges JSON" % path)
		return {}
	var data := normalize(parsed, path)
	# RASTERMARKE (GRID_KEY): Eine Rastermission ohne Marke stammt aus der Zeit vor dem Straßenumbau – ihre Orte liegen im
	# 66-m-Raster, Wachen stünden auf der Fahrbahn. Nur melden; umgerechnet wird mit tools/migrate_roads.py (einmalig).
	var city_v: Variant = data.get("city")
	if city_v is Dictionary and not CityModel.is_freeform(city_v):
		var grid: Variant = (city_v as Dictionary).get(GRID_KEY)
		if not (grid is float or grid is int) or absf(float(grid) - Config.BLOCK_SPACING) > 0.01:
			push_warning("Mission %s: Orte im alten %s-m-Raster (city.%s fehlt) – tools/migrate_roads.py rechnet sie auf %s m um"
				% [path, "66" if grid == null else str(grid), GRID_KEY, Config.BLOCK_SPACING])
	# KLEINERE STADT (city_size.gd): Orte auf dem Platz verschobener Wahrzeichen wandern mit (Wachen am Kasernentor). Volle
	# Größe: nichts.
	CitySize.to_city(data)
	return data


## Fehlende Felder auffüllen und Zahlen zurechtrücken (JSON kennt nur float: level 2 kommt als 2.0 zurück).
## path: Datei, aus der raw stammt (nur für die Vorgabe der Lebens-Saat, default_life_seed) – "" = aus dem Titel.
static func normalize(raw: Dictionary, path := "") -> Dictionary:
	var data := new_mission()
	for key: String in raw:
		data[key] = raw[key]
	for key: String in ["city", "world", "editor"]:
		if not (data[key] is Dictionary):
			data[key] = {}
	var city: Dictionary = data["city"]
	for key: String in ["blocks", "streets", "terrain", "surface"]:
		if not (city.get(key) is Dictionary):
			city[key] = {}
	for key: String in ["props", "removed", "objects"]:
		if not (city.get(key) is Array):
			city[key] = []
	_normalize_base(city)
	_normalize_underground(city)
	# Durchgänge (Tunnel, Brücken, Kellereingänge – Rasterstadt und freie Karte): Ebenen der Enden auf intern
	_each_passage_end(city, func(end: Dictionary) -> void:
		end["level"] = Levels.from_public(int(end.get("level", 0))))
	# Stadtgröße (city_size.gd): JSON liefert 9.0 – ganzzahlig, sonst schriebe jedes Speichern im Editor "size_blocks": 9.0
	if city.get(CitySize.KEY) is float:
		city[CitySize.KEY] = int(city[CitySize.KEY])
	# Original-Objekte: Physik-Vorgaben je Aufstellung (swars_object_physics.gd). indestructible = nie zerstörbar;
	# physics = "auto" (Klasse aus dem Katalog) oder erzwungen lose / fest / begehbar. Ältere Missionen kennen
	# beides nicht – Vorgabe ist das automatische Verhalten, Unbekanntes wird "auto".
	for value: Variant in city["objects"]:
		if value is Dictionary:
			var obj: Dictionary = value
			obj["indestructible"] = bool(obj.get("indestructible", false))
			var mode := String(obj.get("physics", "auto"))
			obj["physics"] = mode if SwarsObjectPhysics.PHYSICS_MODES.has(mode) else "auto"
			_fix_spawn(obj)
	# Gesetzte Props: wie Objekte von Anfang an da oder erst durch eine SPAWN-Aktion
	for value: Variant in city["props"]:
		if value is Dictionary:
			_fix_spawn(value)
	var world: Dictionary = data["world"]
	world["civilians"] = clampf(float(world.get("civilians", 1.0)), 0.0, 1.0)
	world["traffic"] = clampf(float(world.get("traffic", 1.0)), 0.0, 1.0)
	world["police"] = bool(world.get("police", true))
	# Lebens-Saat: aus raw lesen, nicht aus data – fehlt "world" in der Datei, stünde dort die gewürfelte von new_mission(), und
	# dieselbe Datei hätte bei jedem Laden ein anderes Leben. Fehlt sie, die feste Vorgabe der Karte; Speichern schreibt sie fest.
	var raw_world: Variant = raw.get("world")
	var stored: Variant = _life_seed_value((raw_world as Dictionary).get(LIFE_SEED_KEY)) if raw_world is Dictionary else null
	world[LIFE_SEED_KEY] = int(stored) if stored != null else default_life_seed(data, path)
	for key: String in ["squad", "units", "items", "zones", "cutscenes", "objectives", "fail", "rules"]:
		if not (data[key] is Array):
			data[key] = []
	# Trupp: immer genau vier Plätze
	var squad: Array = data["squad"]
	var fresh: Array = new_mission()["squad"]
	while squad.size() < 4:
		squad.append(fresh[squad.size()])
	while squad.size() > 4:
		squad.pop_back()
	for slot: Dictionary in squad:
		slot["level"] = Levels.from_public(int(slot.get("level", 0)))
		slot["yaw"] = float(slot.get("yaw", 0.0))
		slot.erase("enabled")
		if not (slot.get("weapons") is Array):
			slot["weapons"] = []
		# START ALS KLON: unbekannte Rolle = eigener Körper; die Kennung bleibt auch gelöscht stehen (die Prüfung meldet
		# es, disguise_of fällt auf die Rolle zurück); Dauer nie negativ (0 = bis zum Treffer)
		var look := _str_or(slot.get("disguise", ""))
		slot["disguise"] = look if DISGUISE_ROLES.has(look) else ""
		slot["disguise_unit"] = _str_or(slot.get("disguise_unit", "")).strip_edges()
		slot["disguise_seconds"] = maxf(_num_or(slot.get("disguise_seconds"), 0.0), 0.0)
		# AGGRESSIONS-REGLER: Startwert -1..+1 (fehlt = die Stellung, die der Spieler zuletzt gewählt hat – Profil)
		if slot.has("stance"):
			slot["stance"] = clampf(_num_or(slot.get("stance"), 0.0), -1.0, 1.0)
	for unit: Dictionary in data["units"]:
		_fill(unit, new_unit("", Vector3.ZERO, 0))
		unit["level"] = Levels.from_public(int(unit["level"]))
		if not UNIT_KINDS.has(str(unit["kind"])):
			unit["kind"] = KIND_PERSON
		if is_spider(unit):
			# Die Spinne hat feste Werte: Miliz (Fraktion), Pulslaser, kein Zutritt. Zivil kennt sie nicht – eine von
			# Hand auf "civilian" gesetzte wird neutral (kämpft nur, wenn man sie angreift).
			unit["role"] = SPIDER_ROLE
			unit["weapon"] = SPIDER_WEAPON
			unit["access"] = []
			if str(unit["team"]) == TEAM_CIVILIAN:
				unit["team"] = TEAM_NEUTRAL
		elif is_police_vehicle(unit):
			# Polizeifahrzeug: Art und Besatzung in ihren Grenzen, Verhalten der Art (die Flugstreife steht nie), Polizei ohne
			# Handwaffe und ohne Zutritt; zivil gibt es nicht (eine Streife flieht nicht) – wird Stadtpolizei
			var kind := vehicle_of(unit)
			unit["vehicle"] = kind
			unit["crew"] = crew_of(unit)
			if not vehicle_behaviors(kind).has(str(unit["behavior"])):
				unit["behavior"] = VEHICLE_PATROL if kind == VEHICLE_FLYER or str(unit["behavior"]) == BEHAVIOR_PATROL \
					else VEHICLE_PARKED
			unit["role"] = "police"
			unit["weapon"] = ""
			unit["access"] = []
			if str(unit["team"]) == TEAM_CIVILIAN:
				unit["team"] = TEAM_NEUTRAL
		if not (unit["access"] is Array):
			unit["access"] = []
		var access: Array = []
		for entry: Variant in unit["access"]:
			var clean: Variant = _clean_access(entry)
			if clean != null:
				access.append(clean)
		unit["access"] = access
		if not (unit["patrol"] is Dictionary):
			unit["patrol"] = new_unit("", Vector3.ZERO, 0)["patrol"]
		var patrol: Dictionary = unit["patrol"]
		_fill(patrol, new_unit("", Vector3.ZERO, 0)["patrol"])
		for point: Dictionary in patrol["points"]:
			point["level"] = Levels.from_public(int(point.get("level", 0)))
			point["wait"] = float(point.get("wait", 0.0))
		# BEFEHLE: nur, wenn die Figur welche hat – new_unit kennt "orders" bewusst nicht (_fill schriebe es sonst in jede
		# alte Datei), alte Missionen laden bitgleich
		if unit.has("orders"):
			OrdersData.normalize(unit)
	for item: Dictionary in data["items"]:
		item["level"] = Levels.from_public(int(item.get("level", 0)))
		_fix_spawn(item)
	for zone: Dictionary in data["zones"]:
		_fill(zone, new_zone(str(zone.get("id", "")), Vector3.ZERO, 0))
		zone["level"] = Levels.from_public(int(zone["level"]))
	for scene: Dictionary in data["cutscenes"]:
		_fill(scene, new_cutscene(str(scene.get("id", ""))))
		# Audio: Pfade bleiben Text (auch wenn die Datei fehlt – die Prüfung meldet es, der Nutzer sieht den Namen)
		scene["music"] = str(scene["music"])
		scene["music_volume"] = float(scene["music_volume"])
		for shot: Dictionary in scene["shots"]:
			_fill(shot, new_shot(Vector3.ZERO, 40.0, 45.0, 40.0))
			shot["audio"] = str(shot["audio"])
			shot["audio_volume"] = float(shot["audio_volume"])
			shot["audio_wait"] = bool(shot["audio_wait"])
	for goal: Dictionary in data["objectives"]:
		_fill(goal, new_objective(str(goal.get("id", ""))))
		_fix_conditions(goal["when"])
	_fix_conditions(data["fail"])
	for rule: Dictionary in data["rules"]:
		_fill(rule, new_rule(str(rule.get("id", ""))))
		rule["enabled"] = bool(rule["enabled"])
		_fix_conditions(rule["when"])
		for action: Dictionary in rule["do"]:
			_fill(action, new_action(str(action.get("do", ""))))
	# Briefing: ältere Missionen kennen es nicht – leer heißt automatisch (briefing_data.gd baut alles aus der Mission)
	data["brief"] = normalize_brief(data.get("brief"), data)
	# Kampagne und Spielerfraktion: Unbekanntes wird "" bzw. EuroCorp (das bisherige Spiel). In einer Kampagne IST die
	# Fraktion die der Kampagne – hier hineingeschrieben, damit jeder Leser (main.gd, Menü, Editor) dasselbe sieht.
	data["campaign"] = PlayerFaction.sanitize_campaign(data.get("campaign"))
	data["campaign_order"] = clampi(int(_num_or(data.get("campaign_order"), 1.0)), 1, CAMPAIGN_ORDER_MAX)
	data["player_faction"] = player_faction_of(data)
	# Stadt auf der Weltkugel: nur bekannte Schlüssel (auch "Tokyo"/"NEW YORK" von Hand), alles andere = automatisch
	data["world_city"] = WorldCities.sanitize(data.get("world_city"))
	# Lohn: ältere Missionen zahlen automatisch nach Bedrohung, mit den Standard-Strafsätzen
	data["reward"] = normalize_reward(data.get("reward"))
	return data


## reward auffüllen (normalize): credits < 0 = automatisch (-1), sonst 0..REWARD_MAX; replay_percent 0..100; weapons
## ohne Leere und Doppelte – unbekannte Kennungen BLEIBEN stehen, die Prüfung meldet sie (wie bei armoury.weapons);
## penalties: jede Art 0..PENALTY_MAX, fehlende mit dem Standardsatz. Gibt value selbst zurück, wenn es ein Dictionary
## war (aufgefüllt), sonst einen neuen Lohn.
static func normalize_reward(value: Variant) -> Dictionary:
	var reward: Dictionary = value if value is Dictionary else new_reward()
	var fresh := new_reward()
	_fill(reward, fresh)
	var credits := int(_num_or(reward["credits"], float(REWARD_AUTO)))
	reward["credits"] = REWARD_AUTO if credits < 0 else mini(credits, REWARD_MAX)
	reward["replay_percent"] = clampi(int(_num_or(reward["replay_percent"], float(REWARD_REPLAY_PERCENT))), 0, 100)
	var weapons: Array = []
	for entry: Variant in (reward["weapons"] if reward["weapons"] is Array else []):
		var weapon_id := _str_or(entry).strip_edges()
		if weapon_id != "" and not weapons.has(weapon_id):
			weapons.append(weapon_id)
	reward["weapons"] = weapons
	var penalties: Dictionary = reward["penalties"] if reward["penalties"] is Dictionary else {}
	for kind: String in PENALTY_KINDS:
		penalties[kind] = clampi(int(_num_or(penalties.get(kind), float(PENALTY_DEFAULTS[kind]))), 0, PENALTY_MAX)
	reward["penalties"] = penalties
	return reward


## brief auffüllen (normalize; briefing_data.summary für eine Kopie): fehlende Felder mit Vorgaben, Typen zurechtgerückt,
## Unbekanntes auf die Vorgabe – Bedrohung "auto", Markerfarbe "red", fehlende show-Schalter an, max 1..10. Unbekannte
## Waffen in armoury.weapons BLEIBEN stehen: die Prüfung meldet sie (der Autor sieht seinen Tippfehler), das Briefing
## übergeht sie. data = die Mission, zu der brief gehört – nur, damit Einträge ohne oder mit doppelter Kennung (von Hand
## bearbeitet) eine eigene bekommen; ohne data bleibt sie, wie sie ist. Gibt value selbst zurück, wenn es ein Dictionary
## war (aufgefüllt), sonst ein neues Briefing.
static func normalize_brief(value: Variant, data: Dictionary = {}) -> Dictionary:
	var brief: Dictionary = value if value is Dictionary else new_brief()
	var fresh := new_brief()
	_fill(brief, fresh)
	for key: String in ["codename", "sender", "location", "time", "music", "voice"]:
		brief[key] = _str_or(brief[key])
	for key: String in ["music_volume", "voice_volume"]:
		brief[key] = _num_or(brief[key], 0.0)
	var threat := _str_or(brief["threat"]).strip_edges().to_lower()
	brief["threat"] = threat if THREATS.has(threat) else THREAT_AUTO
	var show: Dictionary = brief["show"] if brief["show"] is Dictionary else {}
	for key: String in BRIEF_SHOW_KEYS:
		show[key] = _flag(show.get(key, true), true)
	brief["show"] = show
	brief["pages"] = _brief_entries(brief["pages"], data, func(id: String) -> Dictionary: return new_brief_page(id))
	for page: Dictionary in brief["pages"]:
		for key: String in ["title", "text", "image", "audio"]:
			page[key] = _str_or(page[key])
		page["audio_volume"] = _num_or(page["audio_volume"], 0.0)
	brief["dossiers"] = _brief_entries(brief["dossiers"], data, func(id: String) -> Dictionary: return new_dossier(id, ""))
	for dossier: Dictionary in brief["dossiers"]:
		for key: String in ["thing", "title", "text", "image"]:
			dossier[key] = _str_or(dossier[key])
	brief["markers"] = _brief_entries(brief["markers"], data, func(id: String) -> Dictionary: return new_marker(id, ""))
	for marker: Dictionary in brief["markers"]:
		marker["thing"] = _str_or(marker["thing"])
		marker["label"] = _str_or(marker["label"])
		var color := _str_or(marker["color"]).strip_edges().to_lower()
		marker["color"] = color if MARKER_COLORS.has(color) else MARKER_COLORS[0]
		marker["pos"] = arr3(_pos3(marker["pos"]))
	var map: Dictionary = brief["map"] if brief["map"] is Dictionary else {}
	_fill(map, fresh["map"])
	map["auto"] = _flag(map["auto"], true)
	var center: Variant = map["center"]
	if center is Array and (center as Array).size() >= 2:
		map["center"] = [_num_or(center[0], 0.0), _num_or(center[1], 0.0)]
	else:
		map["center"] = [0.0, 0.0]
	map["size"] = clampf(_num_or(map["size"], BRIEF_MAP_SIZE), BRIEF_MAP_MIN, BRIEF_MAP_MAX)
	brief["map"] = map
	var armoury: Dictionary = brief["armoury"] if brief["armoury"] is Dictionary else {}
	_fill(armoury, fresh["armoury"])
	armoury["choose"] = _flag(armoury["choose"], true)
	var offered: Array = []
	for value_id: Variant in (armoury["weapons"] if armoury["weapons"] is Array else []):
		var weapon_id := _str_or(value_id).strip_edges()
		if weapon_id != "" and not offered.has(weapon_id):
			offered.append(weapon_id)
	armoury["weapons"] = offered
	armoury["max"] = clampi(int(_num_or(armoury["max"], ARMOURY_MAX)), 1, ARMOURY_MAX_LIMIT)
	brief["armoury"] = armoury
	return brief


## Einträge einer Briefing-Liste (pages / dossiers / markers): nur Dictionaries, mit Vorgaben aufgefüllt. Fehlende oder
## doppelte Kennung -> eine neue (nur mit data), damit der Editor jeden Eintrag eindeutig anspringen kann.
static func _brief_entries(value: Variant, data: Dictionary, maker: Callable) -> Array:
	var out: Array = []
	if not (value is Array):
		return out
	var seen := {}
	for entry: Variant in value:
		if not (entry is Dictionary):
			continue
		var item: Dictionary = entry
		var defaults: Dictionary = maker.call(_str_or(item.get("id", "")))
		_fill(item, defaults)
		var id := _str_or(item["id"])
		if (id == "" or seen.has(id)) and not data.is_empty():
			id = new_id(data)
		item["id"] = id
		seen[id] = true
		out.append(item)
	return out


## Text eines Felds, das von Hand auch null oder eine Zahl sein kann – null wird "", nicht "<null>"
static func _str_or(value: Variant) -> String:
	return "" if value == null else str(value)


## Zahl eines Felds (JSON: float; von Hand vielleicht Text oder null) – sonst fallback
static func _num_or(value: Variant, fallback: float) -> float:
	if value is float or value is int:
		return float(value)
	if value is String and (value as String).is_valid_float():
		return (value as String).to_float()
	return fallback


## Schalter eines Felds (true/false, von Hand vielleicht 0/1) – sonst fallback
static func _flag(value: Variant, fallback: bool) -> bool:
	if value is bool:
		return value
	if value is float or value is int:
		return float(value) != 0.0
	return fallback


## Punkt eines Kartenmarkers: [x, y, z] oder (von Hand) [x, z] – sonst der Ursprung
static func _pos3(value: Variant) -> Vector3:
	if value is Array and (value as Array).size() == 2:
		return Vector3(_num_or(value[0], 0.0), 0.0, _num_or(value[1], 0.0))
	if value is Array and (value as Array).size() >= 3:
		return Vector3(_num_or(value[0], 0.0), _num_or(value[1], 0.0), _num_or(value[2], 0.0))
	return v3(value)


## spawn eines Dings (Waffe, Objekt, Prop): fehlt oder unbekannt = von Anfang an da. Lieber steht ein Tor zu viel
## herum, als dass ein Tippfehler es unsichtbar macht.
static func _fix_spawn(entry: Dictionary) -> void:
	var spawn := str(entry.get("spawn", SPAWN_START))
	entry["spawn"] = spawn if SPAWNS.has(spawn) else SPAWN_START


static func _fill(target: Dictionary, defaults: Dictionary) -> void:
	for key: String in defaults:
		if not target.has(key):
			target[key] = defaults[key]


## city.base / city.layout: Rasterkarten bleiben, wie sie sind (kein base-Schlüssel wird ergänzt – ältere Stände
## lesen die Datei weiter). Freie Karten bekommen fehlende Listen aufgefüllt; ohne gültiges layout gilt leerer Boden.
## Keine Rundreise durch CityModel: list_missions normalisiert JEDE Datei beim Auflisten, das bliebe billig.
static func _normalize_base(city: Dictionary) -> void:
	if not city.has("base"):
		return
	if not (city["base"] is String):
		city.erase("base")
		return
	if String(city["base"]) != CityModel.BASE_FREEFORM:
		return
	if not (city.get("layout") is Dictionary):
		city["layout"] = CityModel.empty_layout()
		return
	var layout: Dictionary = city["layout"]
	for key: String in LAYOUT_ID_KEYS:
		if not (layout.get(key) is Array):
			layout[key] = []
	if not (layout.get("map") is Dictionary):
		layout["map"] = {"size": CityModel.MAP_SIZE, "ground": "concrete"}
	if not (layout.get("districts") is Dictionary):
		layout["districts"] = {}
	if not layout.has("v"):
		layout["v"] = CityModel.LAYOUT_VERSION


## KELLER, TUNNEL, BRÜCKEN der Rasterstadt (underground_plan.gd): Vorgabe des Abschnitts city.underground
static func new_underground() -> Dictionary:
	return {"auto": true, "houses": {}, "sealed": {}, "tunnels": [], "bridges": [], "entrances": [], "removed": []}


## city.underground auffüllen (normalize). Rasterstadt: immer da, auto fehlt = an (auch alte Missionen bekommen so Keller –
## final.md E8). Freie Karte: nur, wenn die Datei ihn hat, auto fehlt = aus (dort zählt house.basement). Kellerzahlen
## ganzzahlig 0..2, Unbrauchbares fällt weg. Listen: nur Wörterbücher bleiben (removed: Texte); die Ebenen ihrer Enden
## rechnet normalize danach um (_each_passage_end).
static func _normalize_underground(city: Dictionary) -> void:
	var freeform := str(city.get("base", "")) == CityModel.BASE_FREEFORM
	if freeform and not city.has("underground"):
		return
	var raw: Variant = city.get("underground")
	var ug: Dictionary = raw if raw is Dictionary else {}
	ug["auto"] = _flag(ug.get("auto"), not freeform)
	var houses: Dictionary = {}
	var raw_houses: Variant = ug.get("houses", {})
	if raw_houses is Dictionary:
		for key: Variant in raw_houses:
			var n: Variant = (raw_houses as Dictionary)[key]
			if n is int or n is float:
				houses[str(key)] = clampi(int(n), 0, Levels.MAX_BASEMENTS)
	ug["houses"] = houses
	# VERSIEGELT (Etappe 4): "all" | sortierte, eindeutige Seiten 0..3 – [] bleibt (ausdrücklich offen), Unbrauchbares fällt weg
	var sealed: Dictionary = {}
	var raw_sealed: Variant = ug.get("sealed", {})
	if raw_sealed is Dictionary:
		for key: Variant in raw_sealed:
			var value: Variant = sealed_sides((raw_sealed as Dictionary)[key])
			if value != null:
				sealed[str(key)] = value
	ug["sealed"] = sealed
	for key: String in ["tunnels", "bridges", "entrances", "removed"]:
		var list: Variant = ug.get(key)
		var kept: Array = []
		for entry: Variant in (list if list is Array else []):
			if key == "removed":
				if entry is String or entry is StringName:
					kept.append(str(entry))
			elif entry is Dictionary:
				kept.append(entry)
		ug[key] = kept
	city["underground"] = ug


## Ein Wert "sealed" (Rasterstadt city.underground.sealed[...], freie Karte layout.houses[].sealed) gesäubert: "all" (auch true und
## alle vier Seiten) | sortierte, eindeutige Seiten 0..3 (auch []) | null = unbrauchbar. Gleiche Regel wie
## UndergroundPlan.sealed_value (dort ohne null) und CityModel.sealed_of (dort [] = null, die freie Karte kennt keine Automatik).
static func sealed_sides(raw: Variant) -> Variant:
	if raw is bool:
		return "all" if raw else []
	if raw is String or raw is StringName:
		return "all" if str(raw).strip_edges().to_lower() == "all" else null
	if not (raw is Array):
		return null
	var sides: Array = []
	for v: Variant in raw:
		if v is int or v is float:
			var side := posmod(int(v), 4)
			if not sides.has(side):
				sides.append(side)
	if sides.size() == 4:
		return "all"
	sides.sort()
	return sides


## Jedes Ende eines Durchgangs mit "level" (Tunnel/Brücke: a, b; Kellereingang: to) – in city.underground (Rasterstadt) und
## city.layout (freie Karte). normalize rechnet sie auf intern, save_file (über _each_level) zurück auf die Platte.
static func _each_passage_end(city: Variant, visit: Callable) -> void:
	if not (city is Dictionary):
		return
	for section_key: String in ["underground", "layout"]:
		var section: Variant = (city as Dictionary).get(section_key)
		if not (section is Dictionary):
			continue
		for key: String in ["tunnels", "bridges", "entrances"]:
			var list: Variant = (section as Dictionary).get(key, [])
			for entry: Variant in (list if list is Array else []):
				if not (entry is Dictionary):
					continue
				for end_key: String in ["a", "b", "to"]:
					var end: Variant = (entry as Dictionary).get(end_key)
					if end is Dictionary and (end as Dictionary).has("level"):
						visit.call(end)


## Steht irgendwo eine interne Kellerebene (save_file braucht dann eine Kopie)?
static func _has_basement_levels(data: Dictionary) -> bool:
	var found: Array[bool] = [false]
	_each_level(data, func(entry: Dictionary) -> void:
		if Levels.is_basement(int(entry.get("level", 0))):
			found[0] = true)
	if found[0]:
		return true
	var units: Variant = data.get("units", [])
	for unit: Variant in (units if units is Array else []):
		if unit is Dictionary and OrdersData.uses_basements(unit):
			return true
	return false


## Interne Kellerebenen -> Platte (-1/-2), in place auf der Kopie aus save_file
static func _levels_to_file(data: Dictionary) -> void:
	_each_level(data, func(entry: Dictionary) -> void:
		entry["level"] = Levels.to_public(int(entry.get("level", 0))))
	var units: Variant = data.get("units", [])
	for unit: Variant in (units if units is Array else []):
		if unit is Dictionary:
			OrdersData.levels_to_file(unit)


## Jeder Eintrag mit "level", den normalize umrechnet: squad, units (samt patrol.points), items, zones, die Enden der
## Durchgänge (_each_passage_end). Befehlsziele (units[].orders) kennt orders_data.gd selbst.
static func _each_level(data: Dictionary, visit: Callable) -> void:
	_each_passage_end(data.get("city"), visit)
	for key: String in ["squad", "units", "items", "zones"]:
		var list: Variant = data.get(key, [])
		for entry: Variant in (list if list is Array else []):
			if not (entry is Dictionary):
				continue
			if (entry as Dictionary).has("level"):
				visit.call(entry)
			if key != "units":
				continue
			var patrol: Variant = (entry as Dictionary).get("patrol")
			var points: Variant = (patrol as Dictionary).get("points", []) if patrol is Dictionary else []
			for point: Variant in (points if points is Array else []):
				if point is Dictionary and (point as Dictionary).has("level"):
					visit.call(point)


## Ein Zutrittseintrag: [x, z] bleibt [x, z] (Zahlen als float); {house, at} wird {house: Kennung, at: [x, z]}
## (at fehlt, wenn es keins gab). Unbrauchbares -> null (fällt weg).
static func _clean_access(entry: Variant) -> Variant:
	if entry is Array:
		if (entry as Array).size() >= 2:
			return [float(entry[0]), float(entry[1])]
		return null
	if entry is Dictionary:
		var out := {}
		var house := str((entry as Dictionary).get("house", ""))
		var at := access_at(entry)
		if house == "" and at.is_empty():
			return null
		out["house"] = house
		if not at.is_empty():
			out["at"] = at
		return out
	return null


## Zutrittseintrag für ein Haus: auf freien Karten mit Kennung ({house, at}), sonst wie bisher [x, z]
static func access_entry(house_id: String, at: Vector2) -> Variant:
	var point := [snappedf(at.x, 0.1), snappedf(at.y, 0.1)]
	if house_id == "":
		return point
	return {"house": house_id, "at": point}


## Haus-Kennung eines Zutrittseintrags ("" = alter Eintrag nur mit Ort)
static func access_house(entry: Variant) -> String:
	return str((entry as Dictionary).get("house", "")) if entry is Dictionary else ""


## Ort [x, z] eines Zutrittseintrags – [] wenn er keinen hat
static func access_at(entry: Variant) -> Array:
	var at: Variant = entry
	if entry is Dictionary:
		at = (entry as Dictionary).get("at", [])
	if at is Array and (at as Array).size() >= 2:
		return [float(at[0]), float(at[1])]
	return []


static func _fix_conditions(list: Variant) -> void:
	if not (list is Array):
		return
	for cond: Dictionary in list:
		_fill(cond, new_condition(str(cond.get("if", ""))))
		if str(cond.get("if", "")) == COND_HQ_DOWN:
			var faction := str(cond.get("faction", HQ_ANY))
			if not HQ_FACTIONS.has(faction) and faction != HQ_ANY and faction != HQ_ALL:
				cond["faction"] = HQ_ANY
			if not HQ_WHATS.has(str(cond.get("what", ""))):
				cond["what"] = HQ_SUPPLY_CUT
		elif str(cond.get("if", "")) == COND_ORDERS_STEP:
			# JSON liefert 2.0 – der Schritt ist eine Nummer (Auswahllisten vergleichen als Text: "2" != "2.0")
			cond["step"] = maxi(int(_num_or(cond.get("step"), 1.0)), 1)


## Liegt der items[]-Eintrag schon an seinem gesetzten Platz in der Zone? Grob wie mission_runner._in_zone: waagerecht
## im Kreis und höchstens 2,5 m (dessen ZONE_HEIGHT) über oder unter der Zonenmitte – ohne Gelände, nur für den Hinweis.
static func _lies_in_zone(item: Dictionary, zone: Dictionary) -> bool:
	var at := v3(item.get("pos"))
	var center := v3(zone.get("pos"))
	return Vector2(at.x - center.x, at.z - center.z).length() <= float(zone.get("radius", 6.0)) \
		and absf(at.y - center.y) <= 2.5


## Freie Karte? (city.base = "freeform")
static func _is_freeform(data: Dictionary) -> bool:
	var city: Variant = data.get("city", {})
	return city is Dictionary and str((city as Dictionary).get("base", "")) == CityModel.BASE_FREEFORM


## Trägt ein Haus der freien Karte die Fahne dieser Fraktion (house.faction)?
static func _house_flagged(data: Dictionary, faction: String) -> bool:
	var city: Variant = data.get("city", {})
	if not (city is Dictionary):
		return false
	var layout: Variant = (city as Dictionary).get("layout", {})
	if not (layout is Dictionary):
		return false
	var houses: Variant = (layout as Dictionary).get("houses", [])
	for house: Variant in (houses if houses is Array else []):
		if house is Dictionary and str((house as Dictionary).get("faction", "")) == faction:
			return true
	return false


## MENUE-MIX (2026-11-24), Nutzer „Lobby sofort“: Eintrag EINER Missionsdatei für list_missions, zwischengespeichert je Pfad,
## gültig solange die Änderungszeit gleich ist (vorher las jedes Öffnen der Lobby/Einzelmissionen alle Dateien neu – ein
## Standbild von ≈ 0,4 s). Ablage als Engine-Meta, damit der Speicher ein Entladen des Skripts übersteht. Rückgabe ist eine
## Kopie: {_skip} = kein Missionsformat; sonst der Listeneintrag (kaputt: mit error) plus _free (Karte des freien Spiels).
const LIST_CACHE_META := "sw2_list_missions_cache"


static func list_info(path: String) -> Dictionary:
	var mt := FileAccess.get_modified_time(path)
	var cache: Dictionary = Engine.get_meta(LIST_CACHE_META, {})
	var hit: Variant = cache.get(path)
	if hit is Array and (hit as Array).size() == 2 and int(hit[0]) == mt:
		return (hit[1] as Dictionary).duplicate(true)
	var file_name := path.get_file()
	var info := {}
	var json := JSON.new()
	var err := json.parse(FileAccess.get_file_as_string(path))
	if err != OK or not (json.data is Dictionary):
		var why := json.get_error_message() if err != OK else "not a mission (no { … } object)"
		# get_error_line zählt ab 0 – der Nutzer liest die Datei ab Zeile 1
		info = {"path": path, "file": file_name, "key": file_name.get_basename(), "title": file_name,
			"units": 0, "campaign": CAMPAIGN_NONE, "campaign_order": 1, "player_faction": PlayerFaction.DEFAULT,
			"error": "line %d: %s" % [json.get_error_line() + 1 if err != OK else 1, why]}
	elif str((json.data as Dictionary).get("format", "")) != FORMAT:
		info = {"_skip": true}
	else:
		var data := normalize(json.data)
		info = {"path": path, "file": file_name, "key": file_name.get_basename(),
			"title": str(data.get("title", file_name)),
			"briefing": str(data.get("briefing", "")), "units": (data["units"] as Array).size(),
			"objectives": (data["objectives"] as Array).size(), "modified": mt,
			"campaign": str(data["campaign"]), "campaign_order": int(data["campaign_order"]),
			"player_faction": str(data["player_faction"]), "_free": is_free_roam(data)}
	cache[path] = [mt, info.duplicate(true)]
	Engine.set_meta(LIST_CACHE_META, cache)
	return info


## Alle Missionen beider Ordner, nach Titel sortiert: [{path, file, key, title, briefing, units, objectives, modified,
## campaign, campaign_order, player_faction}]. modified = Unix-Zeit der Datei; key = Dateiname ohne Endung (der
## Missionsschlüssel der Spielerprofile, profiles.gd mission_key); campaign "" = einzelne Mission; player_faction schon
## aufgelöst (in einer Kampagne die der Kampagne). Kaputte Dateien (von Hand bearbeitet, fehlendes Komma) verschwinden
## NICHT still: Sie stehen als {path, file, key, title: file, units: 0, campaign: "", error: "line N: …"} in der Liste –
## das Hauptmenü lässt sie weg, der Öffnen-Dialog zeigt sie rot mit dem Grund.
static func list_missions(include_free_roam := false) -> Array[Dictionary]:
	var found := {}
	for dir_path: String in [RES_DIR, USER_DIR]:
		var dir := DirAccess.open(dir_path)
		if dir == null:
			continue
		for file_name: String in dir.get_files():
			if not file_name.ends_with(EXT):
				continue
			var info := list_info(dir_path + file_name)
			if info.has("_skip"):
				continue
			# Die Karte des FREIEN SPIELS (free_roam.json) ist keine wählbare Mission: nicht im Menü, nicht in Kampagnen, nicht in den
			# Profilständen. Nur der Öffnen-Dialog des Editors (include_free_roam) zeigt sie, damit man sie bearbeiten kann.
			if bool(info.get("_free", false)) and not include_free_roam:
				found.erase(file_name)   # eine user://-Fassung darf die res://-Fassung nicht doch auftauchen lassen
				continue
			info.erase("_free")
			# user:// überschreibt res:// mit gleichem Namen (im exportierten Spiel gespeicherte Fassung)
			found[file_name] = info
	var result: Array[Dictionary] = []
	for key: String in found:
		result.append(found[key])
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a["title"]) < str(b["title"]))
	return result


# ==============================================================================
#  HILFEN
# ==============================================================================

static func arr3(v: Vector3) -> Array:
	return [snappedf(v.x, 0.01), snappedf(v.y, 0.01), snappedf(v.z, 0.01)]


static func v3(value: Variant) -> Vector3:
	if value is Array and (value as Array).size() >= 3:
		return Vector3(float(value[0]), float(value[1]), float(value[2]))
	if value is Vector3:
		return value
	return Vector3.ZERO


## Neue vierstellige Hex-Kennung (Weltregel: niemand hat Namen, siehe names.gd), eindeutig in der ganzen Mission.
static func new_id(data: Dictionary) -> String:
	var used := {}
	for key: String in ["units", "items", "zones", "cutscenes", "objectives", "rules"]:
		for entry: Variant in data.get(key, []):
			if entry is Dictionary:
				used[str(entry.get("id", ""))] = true
	var city: Dictionary = data.get("city", {})
	for key: String in ["props", "objects"]:
		for entry: Variant in city.get(key, []):
			if entry is Dictionary:
				used[str(entry.get("id", ""))] = true
	# Briefing: INTEL-Seiten, Dossiers und Kartenmarker tragen Kennungen wie alles andere (Prüfung und Verweise springen
	# per Kennung hin – eine doppelte führte zum falschen Eintrag)
	var brief: Variant = data.get("brief", {})
	if brief is Dictionary:
		for key: String in ["pages", "dossiers", "markers"]:
			for entry: Variant in _list_field(brief, key):
				if entry is Dictionary:
					used[str(entry.get("id", ""))] = true
	# Freie Karte: Knoten, Straßen, Häuser … – gespeichert und (im Editor) im laufenden Modell, das neuer sein kann
	var layout: Variant = city.get("layout", {})
	if layout is Dictionary:
		for key: String in LAYOUT_ID_KEYS:
			var list: Variant = (layout as Dictionary).get(key, [])
			for entry: Variant in (list if list is Array else []):
				if entry is Dictionary:
					used[str(entry.get("id", ""))] = true
	var model = CityModel.active
	if model != null:
		for key: Variant in model.nodes:
			used[str(key)] = true
		for key: Variant in model.roads:
			used[str(key)] = true
		for key: Variant in model.houses:
			used[str(key)] = true
		for face: Variant in model.faces:
			if face is Dictionary:
				used[str(face.get("id", ""))] = true
	var dice := RandomNumberGenerator.new()
	dice.randomize()
	for attempt in 2000:
		var id := "%04X" % (dice.randi() & 0xFFFF)
		if not used.has(id):
			return id
	return "%04X" % (used.size() & 0xFFFF)


## Eintrag mit dieser Kennung in einer Liste der Mission (units, items, zones, …) – oder {}.
static func find(data: Dictionary, list_key: String, id: String) -> Dictionary:
	for entry: Variant in data.get(list_key, []):
		if entry is Dictionary and str(entry.get("id", "")) == id:
			return entry
	return {}


## Objekt hinter einem "object"-Feld: zuerst city.objects, dann city.props – oder {}. Die Kennungen sind
## missionsweit eindeutig (new_id), also gibt es keine Doppeldeutigkeit; find() sieht nur die oberste Ebene.
static func find_object(data: Dictionary, id: String) -> Dictionary:
	if id == "":
		return {}
	var obj := _find_in_city(data, "objects", id)
	return obj if not obj.is_empty() else _find_in_city(data, "props", id)


## In welcher Liste der Stadt das Objekt steht: "objects" | "props" | "" (unbekannt)
static func object_list_of(data: Dictionary, id: String) -> String:
	if id == "":
		return ""
	if not _find_in_city(data, "objects", id).is_empty():
		return "objects"
	if not _find_in_city(data, "props", id).is_empty():
		return "props"
	return ""


## Irgendein Ding der Mission mit dieser Kennung (Figur, Waffe, Zone, Objekt, Prop) – oder {}. Für Picks und
## Sofortlösungen, die nur eine Kennung kennen.
static func find_thing(data: Dictionary, id: String) -> Dictionary:
	if id == "":
		return {}
	for key: String in ["units", "items", "zones"]:
		var entry := find(data, key, id)
		if not entry.is_empty():
			return entry
	return find_object(data, id)


## Art des Dings mit dieser Kennung: "unit" | "item" | "zone" | "object" | "prop" | "" (wie die Markerarten im Editor)
static func thing_kind(data: Dictionary, id: String) -> String:
	if id == "":
		return ""
	for pair: Array in [["units", "unit"], ["items", "item"], ["zones", "zone"]]:
		if not find(data, str(pair[0]), id).is_empty():
			return str(pair[1])
	match object_list_of(data, id):
		"objects":
			return "object"
		"props":
			return "prop"
	return ""


## KELLEREINGÄNGE (Etappe 3, Plan „Keller, Kellereingänge, Tunnel und Brücken“): Orte (x/z) von allem, was die Mission auf
## die Karte stellt – Trupp, Figuren samt Streifenpunkten, Gegenstände, Zonen, Objekte und Props. Automatische Kiosks der
## Rasterstadt halten davon Abstand (UndergroundPlan.KIOSK_KEEP_CLEAR); main.gd reicht die Liste vor dem Stadtbau als
## CityBuilder.keep_clear weiter. Gelesen wird VOR city_edits.apply – genau das, was in der Datei steht.
static func keep_clear_spots(data: Dictionary) -> PackedVector2Array:
	var out := PackedVector2Array()
	for key: String in ["squad", "units", "items", "zones"]:
		var list: Variant = data.get(key, [])
		for entry: Variant in (list if list is Array else []):
			if not (entry is Dictionary):
				continue
			if (entry as Dictionary).has("pos"):
				var at := _pos3((entry as Dictionary)["pos"])
				out.append(Vector2(at.x, at.z))
			var patrol: Variant = (entry as Dictionary).get("patrol")
			var points: Variant = (patrol as Dictionary).get("points", []) if patrol is Dictionary else []
			for point: Variant in (points if points is Array else []):
				if point is Dictionary and (point as Dictionary).has("pos"):
					var at := _pos3((point as Dictionary)["pos"])
					out.append(Vector2(at.x, at.z))
	var city: Variant = data.get("city", {})
	for key: String in ["objects", "props"]:
		var list: Variant = (city as Dictionary).get(key, []) if city is Dictionary else []
		for entry: Variant in (list if list is Array else []):
			if entry is Dictionary and (entry as Dictionary).has("pos"):
				var at := _pos3((entry as Dictionary)["pos"])
				out.append(Vector2(at.x, at.z))
	return out


## Kennungen der Objekte und Props, die sich im Spiel ändern können: spawn "script" (erscheinen erst später) oder von
## MOVE OBJECT / REMOVE / SPAWN genannt. Der Stadtbau backt sie NICHT fest in die Navigation (sonst bliebe ein
## versunkenes Tor ein ewiges Loch im Wegenetz), sondern gibt ihnen einen schaltbaren Durchgang. Nur Kennungen,
## die es wirklich gibt; Reihenfolge wie in der Stadt, jede einmal. Ein begehbares Objekt, das NUR von MOVE OBJECT
## genannt wird, zählt nicht: das verbietet die Prüfung, und sein Deck bliebe sonst grundlos schaltbar.
static func dynamic_objects(data: Dictionary) -> Array[String]:
	var named := {}   # von SPAWN / REMOVE genannt
	var moved := {}   # von MOVE OBJECT genannt
	for rule: Variant in data.get("rules", []):
		if not (rule is Dictionary):
			continue
		for action: Variant in (rule as Dictionary).get("do", []):
			if not (action is Dictionary):
				continue
			match str((action as Dictionary).get("do", "")):
				ACT_MOVE_OBJECT:
					moved[str((action as Dictionary).get("object", ""))] = true
				ACT_REMOVE, ACT_SPAWN:
					for id: Variant in _list_field(action, "objects"):
						named[str(id)] = true
	var out: Array[String] = []
	for key: String in ["objects", "props"]:
		for entry: Variant in _city_list(data, key):
			if not (entry is Dictionary):
				continue
			var id := str((entry as Dictionary).get("id", ""))
			if id == "" or out.has(id):
				continue
			if is_scripted(entry) or named.has(id) or (moved.has(id) and key == "objects" and not is_walkable_object(entry)):
				out.append(id)
	return out


## Alle Audiodateien der Mission (SOUND, MUSIC, Musik und Ton der Zwischensequenzen), jede einmal, ohne leere – der
## Runner lädt sie vorab, damit der erste Ton im Spiel nicht ruckelt.
static func audio_paths(data: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var push := func(value: Variant) -> void:
		var path := str(value).strip_edges()
		if path != "" and not out.has(path):
			out.append(path)
	for rule: Variant in data.get("rules", []):
		if not (rule is Dictionary):
			continue
		for action: Variant in (rule as Dictionary).get("do", []):
			if action is Dictionary and str((action as Dictionary).get("do", "")) in [ACT_SOUND, ACT_MUSIC]:
				push.call((action as Dictionary).get("file", ""))
	for scene: Variant in data.get("cutscenes", []):
		if not (scene is Dictionary):
			continue
		push.call((scene as Dictionary).get("music", ""))
		for shot: Variant in (scene as Dictionary).get("shots", []):
			if shot is Dictionary:
				push.call((shot as Dictionary).get("audio", ""))
	return out


## Hat das Objekt eine eigene Lauffläche (WALKABLE: Brücke, Rampe, Treppe; oder ein Gleis)? Darauf liegen eigene
## Wege und stehen Figuren – das lässt sich nicht mitbewegen, darum verbietet die Prüfung MOVE OBJECT dafür.
## "auto" fragt die Klasse aus dem Katalog (swars_object_physics.gd) – sonst rutschte jede Brücke durch, die der
## Nutzer nicht von Hand auf WALKABLE gestellt hat.
static func is_walkable_object(obj: Dictionary) -> bool:
	var mode := str(obj.get("physics", "auto"))
	if mode == "walkable":
		return true
	if mode != "auto":
		return false
	var entry := SwarsObjects.entry(str(obj.get("asset", "")))
	if entry.is_empty():
		return false
	var physics := str(SwarsObjectPhysics.classify(entry).get("physics", "static"))
	return physics == "walkable" or physics == "deck"


## Liste der Stadt (city.objects / city.props) – leer, wenn es sie (noch) nicht gibt
static func _city_list(data: Dictionary, key: String) -> Array:
	var city: Variant = data.get("city", {})
	if not (city is Dictionary):
		return []
	var list: Variant = (city as Dictionary).get(key, [])
	return list if list is Array else []


static func _find_in_city(data: Dictionary, key: String, id: String) -> Dictionary:
	for entry: Variant in _city_list(data, key):
		if entry is Dictionary and str((entry as Dictionary).get("id", "")) == id:
			return entry
	return {}


## Listenfeld einer Aktion (units, objects, items) – leer, wenn es fehlt oder kaputt ist (von Hand bearbeitet)
static func _list_field(action: Dictionary, key: String) -> Array:
	var list: Variant = action.get(key, [])
	return list if list is Array else []


## Erster Buchstabe groß, Rest bleibt (capitalize() machte aus "3F9A" ein "3f9a")
static func _cap(text: String) -> String:
	return text.left(1).to_upper() + text.substr(1) if text != "" else text


## Tiefe Kopie (Rückgängig-Schnappschüsse, Test-Start aus dem Editor)
static func clone(data: Dictionary) -> Dictionary:
	return data.duplicate(true)
