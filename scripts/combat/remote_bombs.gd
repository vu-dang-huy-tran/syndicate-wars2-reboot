extends Node3D
## remote_bombs.gd – REMOTE EXPLOSIVE, die Haftbombe mit Fernzünder (Neubau 2026-10-19). Nutzerwunsch wörtlich:
##   „ich habe eine neue waffe sie heißt: Remote Explosive, ich kann diese bombe an hauswände, auto usw heften. noch mal auf
##   rechtklick löst sie aus. auch diese bombe kann durch beschuss ausgelöst werden. ich und andere fraktionen kann aber solche
##   bomben "einsammeln". es braucht nur etwas zeit. auch scharf gemachte bomben kann ich wieder einsammeln, es braucht nur zeit“
## Nachtrag: „npcs sammeln nur die bomben ein nur wenn sie die sehen und sich trauen und genügend zeit ist. bei einer trigger
##   explossiv sammelt meist kein npc ein weil das zu heikel ist.“
## Zweiter Nachtrag: „so könnte ich eine trigger explossive hinter einem auto verstecken, sobald ein npc einsteigt könnte ich den
##   dann in die luft jagen“
##
## Kind von combat.gd (wie sentries.gd, domes.gd). Haken in combat, alle schmal: set_trigger (Zünden geht jedem anderen Rechtsklick
## vor), _update_firing (Anheft-Gang statt Schuss), _detonate_charge (-> blow), _shoot_charge / _chain_charges / Flamme (wem die
## Explosion zählt: "blame"), _on_bomb_spilled (eine LOSE Remote wird beim Tod NICHT scharf), cancel_lay_for_selection,
## weapon_state ("armed_bomb" -> Kachel „ARMED“), begin_anonymous / end_anonymous / mark_anonymous (ferngezündet = ohne Täter,
## 2026-10-19). Außerhalb: main.gd (Linksklick = einsammeln, wire()), target_info (Zeiger AUFHEBEN und Ring über einer Bombe),
## street_crime.eject_now (Autodieb steigt vor der Explosion aus), weapon_drops.BOMBS (lose Remote ist beschießbar),
## notoriety.seen_planting + notoriety_banner (Grund "bomb"), mission_penalties (combat.anonymous_blast: Statistik trotz Anonymität).
##
## EINE HAFTENDE BOMBE = EIN EINTRAG IN combat._charges (Schlüssel "remote"). Damit gelten ohne weiteren Code alle Wege einer gelegten
## Ladung: Trefferkugel in _trace (Schlüssel "charge" -> _shoot_charge), Kette (_chain_charges), Flammenstrahl, Repulsor, Ionenimpuls,
## Rechtsklick-Einrasten (_bomb_under). Ihr Zünder ist "time" = INF – sie zählt nie herunter und piept nie ("beep" = INF); gezündet wird
## sie, indem "time" klein wird (Fernzünder DETONATE_DELAY, Schuss 0, Kette/Flamme kurz). combat._detonate_charge reicht sie an blow().
## c["pos"] liegt HIT_HEIGHT unter der Paketmitte – genau dort sitzt die Trefferkugel von combat (c["pos"] + CHARGE_HIT_HEIGHT).
##
## ANHEFTEN (order_attach, aus combat._update_firing – kurzer Klick: der Einzelschütze, gehalten: alle): Ziel ist die Fläche unter dem
##   Zeiger (combat._aim_trace, schaut durch das aufgeschnittene Haus) bzw. der Kasten eines Wagens (auch ruhende Wagen). Hauswand,
##   Struktur, Objekt, Tür: Bombe flach auf der Fläche, nach der Normale ausgerichtet; an senkrechten Flächen auf Greifhöhe begrenzt
##   (REACH_LOW..REACH_HIGH über dem Boden davor – höher geklickt rutscht sie auf REACH_SNAP herunter, wenn dort dieselbe Fläche ist).
##   Wagen: Seite, Front/Heck oder Dach des Kastens (VehicleBuilder.TYPES), mitfahrend. Der Agent läuft hin (wie High Explosive),
##   unter SQUAT_BELOW geht er in die Hocke, darüber greift er im Stehen mit gehobenem Arm hin. ERST DANN zählt das Magazin.
##   Anheften ist LEISE: kein Fluchtradius, keine Schussmeldung. Wer aber ZUSIEHT, löst sofort eine FAHNDUNG aus (Nutzer 2026-10-19:
##   „sobald man mich erwischt wie ich die trigger bomb irgendwo dran mache, geht ne fahndung raus“ – notoriety.seen_planting:
##   GESUCHT, Banner „MANHUNT: AGENT n IS WANTED – SEEN PLANTING A BOMB“), und bewaffnete Zeugen wissen danach von der Bombe
##   ("known"). Unbeobachtet passiert nichts.
## ZÜNDEN (request_detonate, aus combat.set_trigger): Hat ein Ausgewählter mit der Remote Explosive als Waffe eine eigene scharfe
##   Bombe, ist JEDER Rechtsklick (egal wohin, auch weggesteckt, auch aus dem Wagen) ihr Zünder – jeder Agent zündet nur seine eigene,
##   je Agent höchstens EINE scharfe. Zünder-Piep, DETONATE_DELAY später die Explosion (blow). Danach legt der nächste Klick wieder eine.
##   Stirbt der Besitzer, bleibt sie haften (Beschuss, Kette, Einsammeln).
##   ANONYM (Nutzer 2026-10-19 zur Autobombe: „das kann man nicht nachvolziehen wer das war“): Der Zünder bleibt weggesteckt, wenn er
##   es war (kein draw_weapon, also kein „SEEN DRAWING A WEAPON“), und die Explosion samt Kette und Insassen zählt NIEMANDEM
##   (combat.begin_anonymous: _explode mit agent = null – keine Notorität, keine Schussmeldung, keine Vergeltung, keine Fahndung,
##   keine Zeugenmeldung). Panik bleibt. Nur die Missionsstatistik (mission_penalties) erfährt den Besitzer; Missionsziele (DEAD)
##   zählen ohnehin jeden Tod. Wer die Bombe SICHTBAR abschießt, ist der Täter wie bei jedem Schuss (combat._shoot_charge).
## MARKIERUNG (Auftrag 2026-10-19: Aus der Spielkamera ist die Bombe nur ein roter LED-Punkt): Solange der lebende Besitzer sie
##   scharf hat, sendet sie alle PING_PERIOD s einen kurzen roten Ring zur Kamera hin (_update_pings, ohne Tiefentest – auch hinter
##   dem Wagen zu finden). Nur Bild, keine Regel: NPCs sehen sie weiter nur nach den Sichtregeln (_sees).
## EXPLOSION (blow): wie High Explosive (combat._explode: Schaden, Häuser, Wagen, Kette, lampost_blown), Krater nur am Boden
##   ("ground"), tödlicher Kern KILL_RADIUS. AUTOBOMBE: Der Wagen wird zerstört (traffic.destroy_car), alle INSASSEN sterben – Agenten
##   (vehicle_control wirft sie im car_wrecked aus) und der Autodieb (street_crime.eject_now) werden tödlich herausgeschleudert und
##   verkohlen. Fliegt der Flugwagen, stürzt er ab (sky.crash) und niemand überlebt den Aufschlag (traffic._kill_crash_victims).
##   Schuld: Schütze (_shoot_charge), Auslöser der Kette, beim Fernzünden der Besitzer.
## TRÄGER WEG: Wagen anderweitig zerstört (car_wrecked) oder Objekt/Struktur zerstört, Haus eingestürzt (destruction.is_body_destroyed)
##   -> die Bombe geht mit hoch. Wird ein Träger ohne Zerstörung aus der Welt genommen (weggestoßener Wagen nach SHOVE_STRANDED,
##   Schwarzes Loch, freigegebener Körper), FÄLLT sie als lose, unscharfe Remote Explosive herunter (_orphan) – robuster als eine stille
##   Explosion im Nichts, und die Bombe bleibt im Spiel (beschießbar, aufhebbar).
## EINSAMMELN (_start_job): Remote Explosive (haftend, egal wem) UND scharfe, tickende High Explosive / Ion Mine (combat._charges, auch
##   beim Tod herausgefallene). Spieler: Linksklick auf die Bombe (main.gd -> handle_click; Zeiger AUFHEBEN + Ring über ihr, hover_at).
##   Der nächste Ausgewählte geht hin, arbeitet COLLECT_REMOTE bzw. COLLECT_TIMED Sekunden (Hocke oder Hand an der Fläche, Klicken,
##   Fortschrittsring), dann +1 der Waffe (Remote, HE bzw. Ion – eine Zeitbombe hört auf zu ticken). Kein Platz im Raster: sie bleibt
##   entschärft liegen (lose, beschießbar). Abbruch: neuer Befehl, Treffer, Explosion, Wagen fährt weg. Lose Remote Explosives am Boden
##   hebt man wie jede Waffe auf (weapon_drops) – sie sind nicht scharf.
##   HINKOMMEN (Probelauf 2026-10-19: ein Milizionär blieb 2,2–2,6 m vor einer tickenden HE auf der Fahrbahn stehen und starb):
##   Passanten-Figuren (Polizei, Miliz, Punks) kennen nur den Gehweg (NAV_LAYER_WALKWAY) – ihr Weg endete am Bordstein, der letzte
##   Wegpunkt lag dort über den Füßen, die Navigation wurde nie fertig. Darum: während des Einsammelns darf ein NPC auf die Fahrbahn
##   (job "road", danach zurück), vorher prüft EINE Wegsuche, ob der Standpunkt erreichbar ist (_reachable), und wer trotzdem
##   STALL_TIME lang nicht vorankommt (RVO liefert 0, Gedränge), macht den Rest als Kampfschritt geradeaus (walker.hop_to, an RVO
##   vorbei) – scheitert auch der, bricht er ab und geht auf Abstand (NPC: "decided" = false -> _keep_away).
## EINSAMMELN – NPC (_scan_npcs, alle NPC_TICK s je Bombe, nur Figuren in NPC_REACH): Polizei, Miliz und bewaffnete Fraktions- und
##   Missionsleute (keine Zivilisten, kein Gefolge, keine Verbündeten der Spielerfraktion, nie die eigene Bombe ihrer Seite) sammeln nur,
##   wenn sie die Bombe SEHEN (vision.gd + Sichtweite je Anbringungsort, siehe VERSTECKT) oder das Anheften gesehen haben, sich TRAUEN
##   (EIN Mut-Wurf je Figur und Bombe, gemerkt in "decided": Grundmut je Seite COURAGE, mal Verletzung, mal FIGHT_FACTOR bei Gefecht
##   ringsum, mal REMOTE_DARE bei einer fernzündbaren Bombe – im Mittel wagt es nur ~1 von 8–10) und ZEIT ist (Zeitbombe: Restzeit >
##   Weg + Arbeit + TIME_MARGIN). Wer nicht will, geht auf Abstand (_keep_away) bzw. weicht über die vorhandene Granaten-Flucht aus
##   (combat.grenade_thrown -> npc_tactics). Je Bombe ein Sammler ("collector"). Während er an einer Remote hantiert, kann der Besitzer
##   noch zünden. Danach trägt er sie als Beute (Meta "bomb_loot") – beim Tod fällt sie heraus (Remote lose, HE/Ion scharf).
## VERSTECKT (Autobombe): Sichtweite je Anbringungsort statt eines Strahls je Pixel – am Wagen SEE_CAR (nur wer auf der Seite steht,
##   in die sie zeigt: FACING_MIN), Wagendach SEE_CAR_TOP, tief an einer Wand SEE_LOW, an Wand/Objekt SEE_WALL (abgewandte Seite: nie),
##   frei am Boden SEE_GROUND; tickende Zeitbomben SEE_TIMED (und HEAR_TIMED rundum – sie piepen). Wer sie nicht bemerkt, steigt ganz
##   normal ein (street_crime: Unguided klauen geparkte Wagen) – und fährt mit ihr davon.
## MISSIONSFIGUREN (Nutzer 2026-10-19: „Ja, bau die Remote Explosive als NPC-Befehl PLACE BOMB ein, mit einer Regel-Aktion zum
##   Zünden.“): unit_orders.gd fragt beim Schritt PLACE BOMB · REMOTE EXPLOSIVE npc_spot (stehender Wagen in NPC_CAR_RANGE – tief an
##   Heck oder Seite, mitfahrend wie beim Spieler –, sonst eine Wand direkt vor ihr in NPC_WALL_RANGE, sonst der Boden vor ihren
##   Füßen), lässt die Figur hingehen und sich bücken und heftet dann mit npc_plant an. Dieselbe Bombe wie die des Spielers (Eintrag
##   in combat._charges, Beschuss, Kette, Einsammeln, Autobombe), Besitzer ("agent") = die Figur, dazu "mission_unit" = ihre Kennung:
##   Darüber finden die Regeln sie, auch wenn die Figur längst tot oder fort ist (detonate_mission = Aktion DETONATE BOMB,
##   mission_armed = Bedingung BOMB IS ARMED). MEHRERE je Figur sind erlaubt (Missionen können das brauchen – eine Figur verteilt
##   drei Ladungen im Haus); die Regel „eine scharfe je AGENT“ (_armed) bleibt, Figuren stehen dort nie. Sicherung gegen eine
##   Schleife ohne Ende: höchstens NPC_MAX_BOMBS scharfe je Figur (darüber wird nicht angeheftet, Warnung in der Konsole).
##   SCHULD beim Zünden durch die Regel: die Figur (nie der Trupp – notoriety zählt nur Agenten und Gefolge, mission_penalties nur den
##   Trupp); ist sie inzwischen bekehrt (Gefolge eines Agenten) oder freigegeben, niemand. NICHT anonym (das gehört dem Spieler).
##   Kein Ping, keine Fahndung beim Anheften (die Regeln gelten den Agenten).
## Freigabe: Bomben, Ringe und Verknüpfungen hängen unter diesem Knoten bzw. als RemoteTransform3D am Träger (in _forget freigegeben).

const Config = preload("res://scripts/config.gd")
const WeaponStats = preload("res://scripts/combat/weapon_stats.gd")
const Weapons = preload("res://scripts/data/weapons.gd")
const MeshFactory = preload("res://scripts/util/mesh_factory.gd")
const VehicleBuilder = preload("res://scripts/vehicles/vehicle_builder.gd")
const Vision = preload("res://scripts/characters/vision.gd")
const Walker = preload("res://scripts/characters/walker.gd")
const PlayerFaction = preload("res://scripts/data/player_faction.gd")
const Squads = preload("res://scripts/net/squads.gd")      # Multiplayer Stufe 0 (2026-11-17): Trupps, Fraktion und Zielstrahl je Spieler
const NetIds = preload("res://scripts/net/net_ids.gd")     # Netz-ID jeder Bombe (Schlüssel "net_id" im Eintrag)

const WEAPON_ID := "remote_explosive"
const HE_ID := "high_explosive"
const ION_ID := "ion_mine"
const HIT_HEIGHT := 0.12          # wie combat.CHARGE_HIT_HEIGHT: die Trefferkugel sitzt so weit über c["pos"]
const KILL_RADIUS := 2.5          # wie combat.CHARGE_KILL_RADIUS: direkt daneben ist jeder tot, auch ein Agent
const FLOOR_NORMAL := 0.7         # Fläche mit Normale.y darüber = Boden (Krater möglich, kein Greifhöhen-Deckel)

# --- Anheften ---
const REACH_LOW := 0.3            # Greifhöhe an senkrechten Flächen über dem Boden davor ...
const REACH_HIGH := 2.0           # ... bis hierher
const REACH_SNAP := 1.85          # höher geklickt: so hoch rutscht der Punkt, wenn dort dieselbe Fläche ist
const SQUAT_BELOW := 0.75         # Anheft-/Arbeitspunkt tiefer als das über den Füßen: in die Hocke
const STAND_OFF := 0.55           # Standpunkt vor einer Wand / Wagenseite
const ARRIVE_GROUND := 0.9        # so nah (waagerecht) am Punkt am Boden: angekommen (wie combat.LAY_ARRIVE)
const ARRIVE_WALL := 1.05         # ... an einer senkrechten Fläche
const ARRIVE_STUCK := 1.7         # Navigation zu Ende, aber so nah: er streckt sich
const ATTACH_TIMEOUT := 20.0      # kommt er nicht hin: Auftrag verworfen (nichts verbraucht)
const REPATH := 0.6
const ATTACH_SQUAT_TIME := 0.5    # wie weapon_drops.REACH_DOWN: so lange nach Beginn der Hocke ist die Hand unten
const ATTACH_STAND_TIME := 0.45
const CAR_SLIP := 0.9             # so weit über die Armlänge (ARRIVE_STUCK/COLLECT_STUCK) hinaus darf der Punkt wegrücken, sonst Abbruch
const ATTACH_NOTORIETY := 9.0     # gesehen beim Anheften (wie notoriety.EVENT_WEAPON_TAKEN) – dazu sofort GESUCHT (seen_planting)
const PICKUP_NOTORIETY := 9.0     # gesehen beim Einsammeln (wie das Aufheben einer Waffe)
const SURFACE_LIFT := 0.012       # das Paket sitzt so weit vor der Fläche
const CAR_LOW := 0.45             # am Wagen tiefer als das (über seinem Ursprung): „tief an der Seite“
const ARM_POSE := 1.15            # Arm gehoben (walker.right_arm_pose) beim Anheften/Entschärfen im Stehen, je Höhe angepasst
const ARM_ELBOW := 0.3
const SQUAT_HOLD := 0.7           # place_down so festhalten: Hand bleibt unten (walker: zwischen SQUAT_UP 0,45 und PLACE_TIME - SQUAT_DOWN)
const WITNESS_RAYS := 8           # Zeugen des Anheftens: so viele Sichtstrahlen

# --- Modell (Paket an der Fläche: Sprengstoffblock, Klebebänder, Magnetklammern, Elektronik, Antenne, LED + kleines Licht) ---
const MODEL_SCALE := 1.35
const CENTER_UP := 0.06           # Paketmitte über der Fläche (Welt, schon mit MODEL_SCALE)
const LED_RED := Color(1.0, 0.1, 0.08)
const LED_PERIOD := 1.1           # scharf: kurzes Blinken je Sekunde
const LED_ON := 0.13
const LED_IDLE := 0.45            # LED zwischen zwei Blinkern
const LED_PEAK := 5.0             # dünne Teile dürfen hell sein (look-lighting-pipeline)
const LIGHT_ENERGY := 0.8
const LIGHT_RANGE := 1.6
const HAND_BLINK := 0.9           # Zünder in der Hand: LED blinkt, solange eine Bombe des Agenten scharf haftet
const HAND_BLINK_ON := 0.16
const HAND_LED_ON := 6.0
const HAND_LED_OFF := 0.5

# --- Zünden ---
const DETONATE_DELAY := 0.15
const DETONATE_BEEP_DB := -5.0
const DETONATE_BEEP_PITCH := 2.2
const CHAIN_MIN := 0.15           # Träger zerstört: so spät geht sie mit hoch (wie combat.CHAIN_DELAY_*)
const CHAIN_MAX := 0.4
const RIDER_BLAST := 260.0        # Wurfstärke der Insassen (combat._mark_blast -> Config.BLAST_LAUNCH_*)

# --- Einsammeln ---
const COLLECT_REMOTE := 4.0       # haftende Remote Explosive (scharf)
const COLLECT_TIMED := 2.5        # tickende High Explosive / Ion Mine
const COLLECT_REACH := 1.0
const COLLECT_STUCK := 1.8
const COLLECT_WALK_MAX := 18.0
const CLICK_EVERY := 0.42
const CLICK_DB := -13.0
const PICK_RADIUS := 0.7          # wie combat.BOMB_PICK_RADIUS: so nah muss der Mausstrahl an der Bombe sein
const PICK_BEHIND := 0.6          # so weit hinter der ersten Fläche darf sie liegen (sie sitzt AUF der Wand / am Wagen)
const RING_RADIUS := 0.34
const RING_WIDTH := 0.028
const RING_STEPS := 40
const COL_RING_AGENT := Color(0.35, 0.95, 1.0, 0.85)
const COL_RING_NPC := Color(1.0, 0.42, 0.15, 0.85)
const COL_RING_TRACK := Color(0.35, 0.95, 1.0, 0.18)
const COL_HOVER := Color(0.55, 1.0, 0.85, 0.4)   # Mint wie der Zeiger AUFHEBEN
const LOOT_META := "bomb_loot"
const LOOT_SPILL_DELAY := 0.3     # wie weapon_drops.SPILL_DELAY
## HINKOMMEN (siehe Kopf, Probelauf 2026-10-19): Fortschritt alle STALL_SAMPLE s messen; weniger als STALL_MOVE je Takt, und das
## STALL_TIME lang = festgefahren. Liegt der Standpunkt dann höchstens HOP_RANGE weit, ein Kampfschritt (walker.hop_to) dorthin,
## höchstens HOP_TIME s, Tempo aus seinem Gehtempo (HOP_PACE). Sonst – oder scheitert der Schritt – Abbruch.
const STALL_SAMPLE := 0.5
const STALL_MOVE := 0.15
const STALL_TIME := 1.5
const HOP_RANGE := 3.5
const HOP_TIME := 3.0
const HOP_PACE := Vector2(1.2, 3.0)
const ROOF_SLACK := 0.5           # Wagendach: der Standpunkt neben dem Wagen darf so viel weiter weg liegen (_reachable)

# --- Markierung für den Spieler (eigene scharfe Bombe, siehe Kopf MARKIERUNG) ---
const PING_PERIOD := 2.0          # alle so viele Sekunden ein Ping ...
const PING_TIME := 0.6            # ... so lange wächst und verblasst der Ring
const PING_FIRST := 0.4           # erster Ping so kurz nach dem Anheften
const PING_R0 := 0.15
const PING_R1 := 1.1
const PING_WIDTH := 0.06          # ~2 Bildpunkte aus der Spielkamera
const PING_ALPHA := 0.6
const PING_COLOR := Color(1.0, 0.16, 0.1)

# --- NPC: sehen, trauen, Zeit ---
const NPC_TICK := 0.4
const NPC_REACH := 18.0           # so weit (waagerecht) kommt eine Figur überhaupt in Frage
const NPC_BAND := 4.0             # ... und höchstens so weit darüber/darunter
const NPC_RAYS := 8               # Sichtstrahlen je Takt (über alle Bomben)
const SEE_GROUND := 12.0
const SEE_WALL := 9.0
const SEE_LOW := 4.0
const SEE_CAR := 3.0
const SEE_CAR_TOP := 6.0
const SEE_TIMED := 16.0
const HEAR_TIMED := 6.0
const FACING_MIN := 0.2           # cos: so weit muss die Fläche der Bombe zum Betrachter zeigen
const LOW_HEIGHT := 0.45          # an der Wand tiefer als das: SEE_LOW
## Grundmut je Seite (Schlüssel wie npc_tactics.DOCTRINES): Polizei und fremde Agenten trauen sich am ehesten, Miliz mittel,
## Punks und Kirche kaum.
const COURAGE := {"police": 0.75, "syndicate": 0.7, "militia": 0.55, "unguided": 0.3, "church": 0.25, "priest": 0.2,
	"civil": 0.35}
const REMOTE_DARE := 0.15         # fernzündbar = „zu heikel“: Polizei 11 %, Miliz 8 %, Punk 4,5 % (im Mittel ~1 von 9)
const HURT_MIN := 0.3             # schwer verletzt bleibt höchstens so viel Mut übrig
const FIGHT_FACTOR := 0.35        # Schießerei in der Nähe (police_response.fight_near)
const TIME_MARGIN := 1.5          # Zeitbombe: so viel Puffer muss übrig bleiben
const NPC_PACE := 1.8             # geschätztes Gehtempo (m/s) für die Zeitfrage
const AVOID_EXTRA := 1.5          # Abstand halten: Radius + so viel
const AVOID_AGAIN_MS := 4000
const WARN_AGAIN_MS := 6000       # grenade_thrown je Bombe höchstens so oft
const DANGER_S := 8.0             # so lange meidet die Taktik die Stelle einer Remote (npc_tactics._mark_danger)
const COLLECTOR_ROLES := [Config.ROLE_POLICE, Config.ROLE_SOLDIER, Config.ROLE_PUNK, Config.ROLE_ZEALOT, Config.ROLE_PRIEST,
	Config.ROLE_RIVAL_AGENT]
const SIDE_NAMES := {"police": "POLICE", "militia": "MILITIA", "unguided": "UNGUIDED", "church": "CHURCH",
	"syndicate": "SYNDICATE"}
const CHECK_TICK := 0.25          # Träger prüfen

# --- Missionsfiguren (PLACE BOMB · REMOTE EXPLOSIVE, siehe Kopf MISSIONSFIGUREN) ---
const NPC_CAR_RANGE := 2.5        # so nah (waagerecht bis an seinen Kasten) muss ein stehender Wagen sein
const NPC_CAR_SPEED := 0.5        # schneller als das (m/s) und nicht geparkt: fährt – kein Ziel
const NPC_CAR_HEIGHT := 0.4       # am Wagen so hoch über seiner Unterseite: tief an Heck oder Seite (SEE_CAR – kaum zu sehen)
const NPC_WALL_RANGE := 1.2       # so weit vor ihr darf die Wand sein
const NPC_WALL_HEIGHT := 0.6      # Anheftpunkt an der Wand über ihren Füßen – sie bückt sich wie bei High Explosive
const NPC_WALL_FAN := 0.6         # außer geradeaus auch so weit (rad) links und rechts nach einer Wand sehen
const NPC_GROUND_AHEAD := 0.45    # am Boden so weit vor ihren Füßen (wie die gelegte Ladung)
const NPC_PLANT_REACH := 1.6      # so weit (waagerecht) darf der Punkt beim Anheften von ihr weg sein
const NPC_MAX_BOMBS := 12         # so viele scharfe Bomben je Missionsfigur höchstens (LOOP)

const COL_OK := Color(0.45, 0.95, 1.0)
const COL_WARN := Color(1.0, 0.6, 0.15)
const COL_ALERT := Color(1.0, 0.35, 0.25)
const OUT_OF_REACH_TEXT := "OUT OF REACH"
const CANT_REACH_TEXT := "CAN'T REACH THE SPOT"
const MOVED_TEXT := "TARGET MOVED AWAY"
const NO_ROOM_TEXT := "NO ROOM IN INVENTORY – BOMB LEFT DEFUSED"

## Nachgereicht von main.gd (wire), alle dürfen fehlen
var notoriety = null
## EIN REGELWERK (E-R) (2026-11-23): CombatRules (setzt es selbst, in JEDEM Spiel beim Rechner der Regeln; beim Mitspieler null) –
## Haken in blow (mark_riders, Paarregel P13) und vs_points (Nebel) am Dateiende (Zünderringe); _kill_rider liest nur die Marke.
var combat_rules = null
var police_response = null
var street_crime = null

var _combat
var _bombs: Array[Dictionary] = []   # haftende Remote Explosives (dieselben Einträge wie in combat._charges)
var _armed := {}                     # Agent -> seine scharfe Bombe (höchstens eine)
var _orders := {}                    # Agent -> Anheft-Gang
var _jobs := {}                      # Figur -> Einsammeln (Agent oder NPC)
var _hover = null                    # Bombe unter der Maus (hover_at, target_info)
var _hover_frame := -10
var _hover_ring: MeshInstance3D
var _hover_mesh: ImmediateMesh
var _ring_mat: StandardMaterial3D
var _ping_mat: StandardMaterial3D     # Markierung der eigenen scharfen Bombe (_update_pings): ohne Tiefentest
var _led_on: Material
var _led_off: Material
var _tick := 0.0
var _npc_tick := 0.0
var _rays := 0
var _clock := 0.0
var _prewarming := false


func _init() -> void:
	name = "RemoteBombs"


func setup(combat) -> void:
	_combat = combat
	var traffic = combat._traffic
	if traffic != null and traffic.has_signal("car_wrecked") and not traffic.car_wrecked.is_connected(_on_car_wrecked):
		traffic.car_wrecked.connect(_on_car_wrecked)
	_ring_mat = StandardMaterial3D.new()
	_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ring_mat.vertex_color_use_as_albedo = true
	_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ring_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_ring_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_ping_mat = _ring_mat.duplicate() as StandardMaterial3D
	_ping_mat.no_depth_test = true   # auch hinter dem Wagen / an der abgewandten Wand zu finden (nur für den Spieler)
	_ping_mat.render_priority = 1
	_hover_mesh = ImmediateMesh.new()
	_hover_ring = _ring_node(_hover_mesh)
	if combat._materials != null:
		_led_on = combat._materials.emissive(LED_RED, HAND_LED_ON)
		_led_off = combat._materials.emissive(Color(0.4, 0.04, 0.04), HAND_LED_OFF)


## main.gd reicht nach, was combat nicht kennt: {"notoriety", "police_response", "street_crime"} (fehlende Schlüssel bleiben null).
func wire(parts: Dictionary) -> void:
	for key: String in parts:
		if key in ["notoriety", "police_response", "street_crime"]:
			set(key, parts[key])


## Szenenwechsel: Die Bomben hängen unter diesem Knoten und gehen mit ihm; nur die Verweise leeren.
func _exit_tree() -> void:
	_bombs.clear()
	_armed.clear()
	_orders.clear()
	_jobs.clear()
	_hover = null


## Modell, LED-Material, Licht und Ring einmal kurz zeichnen (aus combat.setup), sonst ruckelt die erste Bombe.
func prewarm() -> void:
	if _combat == null or _combat._materials == null:
		return
	var parts := _build_model()
	var root: Node3D = parts["root"]
	add_child(root)
	var pos := Vector3(0.0, -80.0, 0.0)
	root.global_position = pos
	var light: OmniLight3D = parts["light"]
	light.visible = true
	light.light_energy = LIGHT_ENERGY
	(parts["led"] as StandardMaterial3D).emission_energy_multiplier = LED_PEAK
	_draw_ring(_hover_mesh, pos, Vector3.UP, 1.0, COL_HOVER, COL_RING_TRACK)
	_hover_ring.visible = true
	# Markierung (_update_pings) hat ein eigenes Material ohne Tiefentest – sonst ruckelte der erste Ping
	var ping_mesh := ImmediateMesh.new()
	var ping := _ring_node(ping_mesh)
	ping.material_override = _ping_mat
	_ring_strip(ping_mesh, pos, Vector3.RIGHT, Vector3.BACK, 1.0, PING_R1, PING_WIDTH, PING_COLOR * Color(1, 1, 1, 0.01))
	_prewarming = true   # _update_hover blendet den Ring so lange nicht aus
	var tween := root.create_tween()
	tween.tween_interval(0.3)   # kurz wirklich zeichnen, sonst wird nichts übersetzt
	tween.tween_callback(func() -> void:
		root.queue_free()
		if is_instance_valid(ping):
			ping.queue_free()
		_prewarming = false
		if is_instance_valid(_hover_ring):
			_hover_ring.visible = false
			_hover_mesh.clear_surfaces())


# ==============================================================================
#  ÖFFENTLICH (combat, main, target_info, agent_panel über combat.weapon_state)
# ==============================================================================

## Hat dieser Agent eine eigene scharfe Remote Explosive? (Kachel „ARMED“, Zünder-LED)
func has_armed(agent) -> bool:
	return _armed_bomb(agent) != null


## Würde der nächste Rechtsklick zünden (dieselbe Auswahlregel wie request_detonate)? main.gd fragt das VOR dem Stromkasten
## (power_orders.request_box nimmt den Druck sonst bei weggestecktem Zünder für sich – „egal wohin“, Durchsicht 2026-10-19).
## agents (Multiplayer Stufe 0, 2026-11-17): die Abzug-Gruppe eines Befehls; null = Auswahl des lokalen Trupps (Eingabe, Hülle).
func detonator_ready(agents = null) -> bool:
	if _combat == null or _combat._squad == null:
		return false
	for agent in _pool(agents):
		if _picked(agent, agents) and agent.is_alive() and not agent.is_down and String(agent.weapon_name) == WEAPON_ID \
				and _armed_bomb(agent) != null:
			return true
	return false


## RECHTSKLICK = ZÜNDER (combat.set_trigger, vor allen anderen Rechtsklick-Aufträgen): Jeder Ausgewählte mit der Remote Explosive
## als Waffe (gezogen oder nicht, auch im Wagen) und einer eigenen scharfen Bombe zündet SEINE. true = gezündet, der Klick ist
## erledigt (kein Gang, kein Schuss, keine Salve).
## agents (Multiplayer Stufe 0, 2026-11-17): die Abzug-Gruppe des Befehls FIRE_PRESS; null = Auswahl des lokalen Trupps (Hülle).
func request_detonate(agents = null) -> bool:
	if _combat == null or _combat._squad == null:
		return false
	var done := false
	for agent in _pool(agents):
		if not _picked(agent, agents) or not agent.is_alive() or agent.is_down or String(agent.weapon_name) != WEAPON_ID:
			continue
		var c = _armed_bomb(agent)
		if c == null:
			continue
		done = true
		if bool(c.get("fired", false)):
			continue   # schon unterwegs (Doppelklick)
		c["fired"] = true
		# ANONYM (Nutzer 2026-10-19 zur Autobombe: „das kann man nicht nachvolziehen wer das war“): Der Zünder bleibt, wo er ist –
		# kein draw_weapon mehr (das gab „SEEN DRAWING A WEAPON“, danach MANHUNT und Polizeifeuer, Probelauf 2026-10-19) –, und
		# die Explosion zählt niemandem (blow: "anon" -> combat.begin_anonymous). "anon_owner" nur für die Missionsstatistik.
		c["blame"] = null
		c["anon"] = true
		c["anon_owner"] = agent
		c["time"] = minf(float(c["time"]), DETONATE_DELAY)
		_sound_path(WeaponStats.sound_path("explosive_warning"), agent.global_position, DETONATE_BEEP_DB, DETONATE_BEEP_PITCH)
	return done


## RECHTSKLICK MIT GEZOGENER REMOTE EXPLOSIVE (combat._update_firing, nur Agenten): zum Punkt unter dem Zeiger gehen und dort
## anheften. Ein neuer Auftrag ersetzt den alten; Magazin, Zeugen und Bombe erst beim Anheften (_attach).
func order_attach(gun, stats: Dictionary) -> void:
	var agent = gun.agent
	if _combat == null or agent == null or not is_instance_valid(agent) or agent.in_vehicle != null:
		return
	if _armed_bomb(agent) != null:
		return   # Sicherheitsnetz: Mit scharfer Bombe ist der Klick der Zünder (request_detonate), nie eine zweite
	# Hand schon an der Fläche (zweiter Klick, gehaltene Taste nach HOLD_TIME – _hold_all setzt fired_this_press zurück): Das Anheften
	# läuft zu Ende wie bei der Ladung, deren Leger sich schon bückt. Ersetzt, merkte sich _raise_arm des neuen Auftrags den GEHOBENEN
	# Arm als „alten“ Wert – der Arm bliebe nach dem Anheften oben stehen (Durchsicht 2026-10-19).
	if _orders.has(agent) and bool(_orders[agent]["work"]):
		return
	var spot := _resolve_spot(agent)
	if spot.is_empty():
		_post(OUT_OF_REACH_TEXT, COL_WARN, agent)
		return
	_drop_order(agent)   # alter Gang (noch unterwegs): Arm/Hocke sauber zurück, ohne Meldung
	_end_job(agent, false)
	var haul = _combat.corpse_haul
	if haul != null and is_instance_valid(haul):
		haul.cancel_grab(agent)   # wie combat._order_lay: sonst zöge ihn der Gang zur Leiche im Zickzack mit
	_orders[agent] = {"gun": gun, "stats": stats, "spot": spot, "weapon": String(agent.weapon_name), "time": 0.0,
		"repath": 0.0, "work": false, "t": 0.0, "need": ATTACH_STAND_TIME, "from": Vector3.ZERO, "squat": false, "arm": []}
	if _flat(_spot_point(spot), agent.global_position) > ARRIVE_GROUND and _combat._sfx != null:
		# Multiplayer Stufe 3 (2026-11-18): Rückmeldung an den Besitzer – eigener Agent wie bisher, fremder als TOAST (post_for)
		if _combat.owned_locally(agent):
			_combat._sfx.play(Config.SFX_GO_THERE)
		elif _combat.banner != null and _combat.banner.has_method("post_for"):
			_combat.banner.post_for(agent, "", Color.WHITE, 0.0, Config.SFX_GO_THERE)


## Linksklick der Auswahl (combat.cancel_lay_for_selection aus main): Anheft-Gänge enden – wer schon die Hand an der Fläche hat,
## heftet noch an (wie bei der Ladung) –, Einsammeln bricht ab. Multiplayer Stufe 0 (2026-11-17): die Agenten des Befehls
## (combat.cancel_lay_for, Präambel jedes Klicks).
func cancel_for(agents: Array) -> void:
	if _combat == null or _combat._squad == null:
		return
	for agent in agents:
		if _orders.has(agent) and not bool(_orders[agent]["work"]):
			_drop_order(agent)
		if _jobs.has(agent):
			_end_job(agent, false)


## Hülle für Altaufrufer: die Auswahl des lokalen Trupps.
func cancel_for_selection() -> void:
	if _combat == null or _combat._squad == null:
		return
	cancel_for(_combat._squad.selected_agents())


## LINKSKLICK AUF EINE BOMBE (main._handle_move_click): Der nächste freie Ausgewählte geht hin und sammelt sie ein. true = der
## Klick ist verbraucht. Sammelt schon ein NPC, geht der Spieler vor (der NPC lässt ab).
## from/dir: der Klickstrahl aus dem Befehl; agents (Multiplayer Stufe 0, 2026-11-17): die Agenten des Befehls COLLECT_BOMB/CLICK,
## null = Auswahl des lokalen Trupps (Hülle).
func handle_click(from: Vector3, dir: Vector3, agents = null) -> bool:
	if _combat == null:
		return false
	var c = _pick(from, dir)
	if c == null:
		return false
	var collector = c.get("collector")
	if collector != null and is_instance_valid(collector) and _jobs.has(collector):
		if collector.has_method("set_disguised"):
			return true   # ein Agent ist schon dabei
		_end_job(collector, false)
	var agent = _pick_agent(_center(c), agents)
	if agent == null:
		return false
	_start_job(agent, c, true)
	return true


## AGENTEN EINES BEFEHLS (Multiplayer Stufe 0, 2026-11-17): agents aus dem Befehl; null = Hülle für Altaufrufer – die Agenten des
## lokalen Trupps, von denen _picked nur die ausgewählten durchlässt (genau die bisherige Schleife über agent.selected, kein neues Array).
func _pool(agents) -> Array:
	if agents != null:
		return agents
	return _combat._squad.agents


static func _picked(agent, agents) -> bool:
	if agents != null:
		return is_instance_valid(agent)
	return bool(agent.selected)


## Liegt eine einsammelbare Bombe unter dem Mausstrahl (target_info, jedes Bild bei freiem Strahl)? Merkt sie für den Ring.
func hover_at(from: Vector3, dir: Vector3) -> bool:
	if _combat == null:
		return false
	var c = _pick(from, dir)
	if c != null:
		_hover = c
		_hover_frame = Engine.get_process_frames()
	return c != null


## PROBELAUF (Skript-Harness, nicht im Spiel benutzt): eine Bombe für agent sofort anheften – ohne Maus, ohne Gang, ohne Magazin.
## car (Traffic.Car) gesetzt: an dessen Kasten nahe at. Sonst die Fläche unter at (Strahl von at + normal · 0,5 nach at − normal · 0,5).
## Liefert den Eintrag in combat._charges ({} = nichts getroffen). Hat agent schon eine scharfe, ersetzt diese das Register nicht.
func test_attach(agent, at: Vector3, normal := Vector3.UP, car = null) -> Dictionary:
	var spot := {}
	if car != null:
		spot = _car_spot(car, at)
	else:
		var n := normal.normalized()
		var query := PhysicsRayQueryParameters3D.create(at + n * 0.5, at - n * 0.5,
			Config.LAYER_BUILDINGS | Config.LAYER_GROUND | Config.LAYER_LOOSE)
		var hit := get_world_3d().direct_space_state.intersect_ray(query)
		if hit.is_empty():
			return {}
		spot = _surface_spot({"point": hit["position"], "normal": hit["normal"], "collider": hit["collider"]}, agent)
	if spot.is_empty():
		return {}
	return _create_bomb(agent, WeaponStats.of(WEAPON_ID), spot, _spot_xf(spot))


## combat._detonate_charge: Die Bombe ist schon aus combat._charges genommen – hier Träger, Insassen, Schuld und Explosion.
## Ferngezündet ("anon"): alles ohne Täter, eingeklammert von combat.begin_anonymous/end_anonymous.
func blow(c: Dictionary) -> void:
	var center := _center(c)
	var placer = c.get("agent")
	if placer != null and not is_instance_valid(placer):
		placer = null
	var blame = placer
	if c.has("blame"):
		blame = c["blame"] if c["blame"] != null and is_instance_valid(c["blame"]) else null
	# ANONYM (ferngezündet, oder von einer anonymen Explosion mitgerissen – siehe Kopf ZÜNDEN): niemandem zuzurechnen. Ein Schuss
	# (combat._shoot_charge) nimmt "anon" wieder weg und setzt den Schützen in "blame".
	var anon: bool = bool(c.get("anon", false)) and blame == null
	var stats: Dictionary = c["stats"]
	var car = c.get("car") if String(c.get("mount", "")) == "car" else null
	var root = c.get("node")
	if net_bus != null:   # Multiplayer Stufe 3b: Grund für CHARGE_GONE aus _forget (0 = gezündet)
		c["net_why"] = 0
	_forget(c)
	if anon:
		# VOR dem Wrack: dessen car_wrecked findet die Explosion so schon in der Missionsstatistik (mission_penalties)
		_combat.begin_anonymous(c.get("anon_owner", placer), center, float(stats.get("radius", 6.5)))
	var victims: Array = []
	var airborne := false
	var traffic = _combat._traffic
	if car != null and traffic != null and traffic.cars.has(car) and is_instance_valid(car.node):
		# AUTOBOMBE: erst die Insassen sichtbar hinaus (Agenten: vehicle_control im car_wrecked; der Autodieb hier), dann das Wrack
		airborne = bool(traffic.is_airborne(car))
		victims = car.occupants.duplicate()
		if not airborne and street_crime != null and is_instance_valid(street_crime) and street_crime.has_method("eject_now"):
			var punk = street_crime.eject_now(car)
			if punk != null:
				victims.append(punk)
		if blame != null:
			car.node.set_meta("last_attacker", blame)   # Wrack -> Aufmerksamkeit (combat._damage_car vermerkt es genauso)
		elif anon and car.node.has_meta("last_attacker"):
			car.node.remove_meta("last_attacker")   # ein älterer Schuss auf den Wagen macht niemanden zum Täter der Autobombe
		if combat_rules != null: combat_rules.mark_riders(victims, c.get("anon_owner", placer) if anon else blame)   # EIN REGELWERK (E-R) (2026-11-23), P13: Insassen-Deckel (nur Paare)
		traffic.destroy_car(car)   # Bodenwagen: Wrack; Flugwagen in der Luft: Absturz, beim Aufschlag stirbt jeder
	if root != null and is_instance_valid(root):
		root.queue_free()
	_combat._explode(center, float(stats.get("radius", 6.5)), float(stats.get("damage", 150.0)), blame, true, 1,
		bool(c.get("ground", false)), KILL_RADIUS)
	if not airborne:
		for victim in victims:
			_kill_rider(victim, center, blame)
	if anon:
		_combat.end_anonymous()


# ==============================================================================
#  MISSIONSFIGUREN (unit_orders.gd, mission_runner.gd – siehe Kopf MISSIONSFIGUREN)
# ==============================================================================

## Wohin heftet person ihre Bombe? Ein stehender Wagen in NPC_CAR_RANGE (nur draußen, mit freier Sicht), sonst eine Wand direkt
## vor ihr, sonst der Boden vor ihren Füßen – {} nur ohne Figur/combat. Der Platz trägt zusätzlich "stand" (dort steht sie dabei)
## und "walk" (erst dorthin gehen: Wagen und Wand; am Boden bückt sie sich, wo sie steht). ground_only: gleich der Boden (sie
## kam an Wagen bzw. Wand nicht heran).
func npc_spot(person, ground_only := false) -> Dictionary:
	if _combat == null or person == null or not is_instance_valid(person):
		return {}
	var feet: Vector3 = (person as Node3D).global_position
	var forward: Vector3 = -(person as Node3D).global_transform.basis.z
	forward.y = 0.0
	forward = forward.normalized() if forward.length_squared() > 0.0001 else Vector3.FORWARD
	var inside = Walker.interiors
	var indoors: bool = ground_only or (inside != null and is_instance_valid(inside) and inside.building_of(person) != null)
	var spot := {}
	if not indoors:
		var car = _npc_car(feet)
		if car != null:
			spot = _car_spot(car, _npc_car_point(car, feet))
	if spot.is_empty() and not ground_only:
		spot = _npc_wall(person, feet, forward)
	var walk := not spot.is_empty()
	if spot.is_empty():
		spot = _npc_ground(person, feet, forward)
	if spot.is_empty():
		return {}
	var at := _spot_point(spot)
	spot["stand"] = _stand_point(spot, at, person) if walk else feet
	spot["walk"] = walk and _flat(spot["stand"], feet) > 0.35
	return spot


## Wo der Anheftpunkt eines Platzes aus npc_spot JETZT ist (ein Wagen nimmt ihn mit)
func spot_point(spot: Dictionary) -> Vector3:
	return _spot_point(spot)


## Anheften (unit_orders, wenn die Hand unten ist): Bombe an spot, Besitzer person, "mission_unit" = ihre Kennung. {} = nicht
## angeheftet – der Wagen ist weg/weggefahren, der Träger zerstört, oder sie hat schon NPC_MAX_BOMBS scharfe.
func npc_plant(person, spot: Dictionary) -> Dictionary:
	if _combat == null or person == null or not is_instance_valid(person) or spot.is_empty() or not _spot_valid(spot):
		return {}
	var unit_id := str(person.get_meta("mission_unit")) if person.has_meta("mission_unit") else ""
	if unit_id != "" and _mission_bombs(unit_id).size() >= NPC_MAX_BOMBS:
		push_warning("Remote Explosive: Figur %s hat schon %d scharfe Bomben – keine weitere angeheftet" % [unit_id, NPC_MAX_BOMBS])
		return {}
	var at := _spot_point(spot)
	var reach := NPC_PLANT_REACH + (CAR_SLIP if spot.get("car") != null else 0.0)
	if _flat(at, (person as Node3D).global_position) > reach:
		return {}   # der Wagen ist ihm unter der Hand weggefahren
	var c := _create_bomb(person, WeaponStats.of(WEAPON_ID), spot, _spot_xf(spot))
	c["mission_unit"] = unit_id
	_sound_path(Config.SFX_WEAPON_DROP, _center(c), -3.0, 1.55)   # Klacken der Magnetklammern (wie _attach)
	get_tree().create_timer(0.28).timeout.connect(func() -> void:
		if is_instance_valid(self) and _combat != null and _combat._charges.has(c):
			_sound_path(WeaponStats.sound_path("explosive_warning"), _center(c), -9.0, 1.7))   # kurzer Scharf-Piep
	return c


## AKTION DETONATE BOMB: jede scharfe Bombe, die diese Missionsfigur angeheftet hat ("" = jede einer Missionsfigur) – auch wenn
## sie inzwischen tot ist. Wie das Zünden des Spielers: Piep, DETONATE_DELAY später blow() (Wagen, Insassen, Krater, Kette).
## Schuld: die Figur selbst; bekehrt (Gefolge zählt dem Trupp) oder freigegeben: niemand. Liefert die Zahl (0 = keine mehr da).
func detonate_mission(unit_id: String) -> int:
	var count := 0
	for c in _mission_bombs(unit_id):
		var placer = c.get("agent")
		var blame = null
		if placer != null and is_instance_valid(placer) and not placer.has_method("set_disguised") \
				and placer.get("persuaded_by") == null:
			blame = placer
		c["fired"] = true
		c["blame"] = blame   # gesetzt: die Kette (_chain_charges) schreibt keinen anderen Täter hinein
		c.erase("anon")
		c["time"] = minf(float(c["time"]), DETONATE_DELAY)
		_sound_path(WeaponStats.sound_path("explosive_warning"), _center(c), DETONATE_BEEP_DB, DETONATE_BEEP_PITCH)
		count += 1
	return count


## BEDINGUNG BOMB IS ARMED: haftet noch eine scharfe, nicht gezündete Bombe dieser Missionsfigur ("" = irgendeiner)?
func mission_armed(unit_id: String) -> bool:
	return not _mission_bombs(unit_id).is_empty()


## Zielmarke „DEFUSE THE BOMB OF …“ (mission_runner): Mitte der ersten scharfen Bombe dieser Missionsfigur – INF ohne
func mission_bomb_point(unit_id: String) -> Vector3:
	var list := _mission_bombs(unit_id)
	return _center(list[0]) if not list.is_empty() else Vector3.INF


## Scharfe, noch nicht gezündete Bomben einer Missionsfigur ("" = aller Missionsfiguren)
func _mission_bombs(unit_id: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if _combat == null:
		return out
	for c in _bombs:
		if not c.has("mission_unit") or (unit_id != "" and str(c["mission_unit"]) != unit_id):
			continue
		if bool(c.get("fired", false)) or not _combat._charges.has(c):
			continue
		if c["node"] == null or not is_instance_valid(c["node"]):
			continue
		out.append(c)
	return out


## Nächster stehender Wagen in NPC_CAR_RANGE (waagerecht bis an seinen Kasten), auf ihrer Höhe, ohne Wand dazwischen – keine
## Flugwagen in der Luft, keine fahrenden, keine mit Agenten darin, keine abstürzenden.
func _npc_car(feet: Vector3):
	var traffic = _combat._traffic
	if traffic == null:
		return null
	var space := get_world_3d().direct_space_state
	var best = null
	var best_d := NPC_CAR_RANGE
	for car in traffic.cars:
		if car == null or not is_instance_valid(car.node) or bool(car.crashing) or bool(traffic.is_airborne(car)):
			continue
		if not car.occupants.is_empty() or (not bool(car.parked) and absf(float(car.speed)) > NPC_CAR_SPEED):
			continue
		var base: Vector3 = car.node.global_position
		if absf(base.y - feet.y) > 1.5:
			continue
		var forward := _car_forward(car)
		var side := forward.cross(Vector3.UP).normalized()
		var rel := feet - base
		var dx := maxf(absf(rel.dot(side)) - float(car.half_width), 0.0)
		var dz := maxf(absf(rel.dot(forward)) - float(car.half_length), 0.0)
		var d := Vector2(dx, dz).length()
		if d >= best_d:
			continue
		var eye := feet + Vector3.UP * 0.9
		var query := PhysicsRayQueryParameters3D.create(eye, _npc_car_point(car, feet), Config.LAYER_BUILDINGS)
		if not space.intersect_ray(query).is_empty():
			continue   # Wand, Zaun, Schaufenster dazwischen
		best_d = d
		best = car
	return best


## Fahrtrichtung eines Wagens waagerecht (wie _car_spot)
static func _car_forward(car) -> Vector3:
	var forward: Vector3 = car.heading
	forward.y = 0.0
	if forward.length_squared() < 0.0001:
		forward = -(car.node as Node3D).global_transform.basis.z
		forward.y = 0.0
	return forward.normalized() if forward.length_squared() > 0.0001 else Vector3.FORWARD


## Punkt am Wagen für _car_spot: steht sie dahinter, tief am Heck (etwas zur Mitte); sonst tief an der Seite, auf der sie steht –
## nie vorn (Heck/Seite: dort sieht sie der Fahrer beim Einsteigen nicht, SEE_CAR nur von dieser Seite)
func _npc_car_point(car, feet: Vector3) -> Vector3:
	var base: Vector3 = car.node.global_position
	var forward := _car_forward(car)
	var side := forward.cross(Vector3.UP).normalized()
	var hw: float = car.half_width
	var hl: float = car.half_length
	var rel := feet - base
	var lx := rel.dot(side)
	var lz := rel.dot(forward)
	var up := Vector3.UP * NPC_CAR_HEIGHT
	if lz < -hl and absf(lx) < hw + 0.5:
		return base + forward * -hl + side * clampf(lx, -hw * 0.6, hw * 0.6) + up
	return base + side * _sign(lx) * hw + forward * clampf(lz, -hl * 0.8, hl * 0.4) + up


## Wand direkt vor ihr (geradeaus, sonst leicht links/rechts – die nächste), tief (NPC_WALL_HEIGHT): Haus, Struktur, Objekt, Tür,
## loser Müll. {} ohne Wand in NPC_WALL_RANGE.
func _npc_wall(person, feet: Vector3, forward: Vector3) -> Dictionary:
	var space := get_world_3d().direct_space_state
	var from := feet + Vector3.UP * NPC_WALL_HEIGHT
	var best := {}
	var best_d := INF
	for turn: float in [0.0, -NPC_WALL_FAN, NPC_WALL_FAN]:
		var dir := forward.rotated(Vector3.UP, turn)
		var query := PhysicsRayQueryParameters3D.create(from, from + dir * NPC_WALL_RANGE,
			Config.LAYER_BUILDINGS | Config.LAYER_LOOSE)
		var hit := space.intersect_ray(query)
		if hit.is_empty() or absf((hit["normal"] as Vector3).y) > FLOOR_NORMAL:
			continue
		var d := from.distance_to(hit["position"])
		if d < best_d:
			best_d = d
			best = hit
	if best.is_empty():
		return {}
	return _surface_spot({"point": best["position"], "normal": best["normal"], "collider": best["collider"]}, person)


## Boden vor ihren Füßen (Straße, Etagenboden, Kiste) – trifft der Strahl nichts Brauchbares, fest an ihren Füßen
func _npc_ground(person, feet: Vector3, forward: Vector3) -> Dictionary:
	var at := feet + forward * NPC_GROUND_AHEAD
	var query := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.6, at - Vector3.UP * 0.9,
		Config.LAYER_BUILDINGS | Config.LAYER_GROUND | Config.LAYER_LOOSE)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty() and (hit["normal"] as Vector3).y > FLOOR_NORMAL:
		var spot := _surface_spot({"point": hit["position"], "normal": hit["normal"], "collider": hit["collider"]}, person)
		if not spot.is_empty():
			return spot
	var xf := Transform3D(_surface_basis(Vector3.UP, forward.cross(Vector3.UP)), feet + Vector3.UP * SURFACE_LIFT)
	return {"mount": "static", "car": null, "host": null, "prop": null, "hostbody": null, "roof": false, "ground": true,
		"see": SEE_GROUND, "facing": false, "xf": xf}


# ==============================================================================
#  ABLAUF
# ==============================================================================

func _process(delta: float) -> void:
	if _combat == null:
		return
	_clock += delta
	for agent in _orders.keys():
		_update_order(agent, delta)
	_update_bombs(delta)
	_update_pings(delta)
	for person in _jobs.keys():
		if _jobs.has(person):
			_update_job(person, delta)
	_update_hover()
	_update_hand_leds()
	_tick -= delta
	if _tick <= 0.0:
		_tick = CHECK_TICK
		_check_carriers()
	_npc_tick -= delta
	if _npc_tick <= 0.0:
		_npc_tick = NPC_TICK
		_scan_npcs()


# ==============================================================================
#  ANHEFTEN
# ==============================================================================

## Wohin unter dem Zeiger? {} = nichts Erreichbares. Erst ein Wagen (sein Kasten, auch ruhende Wagen), sonst die erste Fläche.
## ZEIGER JE SPIELER (Multiplayer Stufe 0, 2026-11-17): der Kamerastrahl des Spielers DIESES Agenten (PlayerAim, lokal je Bild vom
## combat-Füller, sonst per AIM-Befehl gefüllt) statt combat._aim_from/_aim_dir – ein Agent von Spieler 2 heftet an, wohin SEIN
## Spieler zeigt. Ohne Register (Probelauf ohne main) die alten combat-Felder, falls es sie noch gibt.
func _resolve_spot(agent) -> Dictionary:
	var aim = Squads.aim_of(int(agent.owner_player)) if agent.get("owner_player") != null else null
	var from_v: Variant = aim.ray_from if aim != null else _combat.get("_aim_from")
	var dir_v: Variant = aim.ray_dir if aim != null else _combat.get("_aim_dir")
	if not (from_v is Vector3) or not (dir_v is Vector3):
		return {}
	var from: Vector3 = from_v
	var dir: Vector3 = dir_v
	var hit: Dictionary = _combat._aim_trace(from, dir)
	var limit := 400.0
	if bool(hit.get("hit", false)):
		limit = from.distance_to(hit["point"])
	var car = hit.get("car")
	var car_t := limit if car != null else limit + 0.05
	var traffic = _combat._traffic
	if traffic != null:
		for candidate in traffic.cars:
			if candidate == car or not is_instance_valid(candidate.node):
				continue
			var t: float = _combat._car_box_hit(candidate, from, dir, car_t)
			if t < car_t:
				car_t = t
				car = candidate
	if car != null and is_instance_valid(car.node):
		return _car_spot(car, from + dir * car_t)
	if not bool(hit.get("hit", false)):
		return {}
	return _surface_spot(hit, agent)


## WAGEN: nächste Fläche des Kastens (Seite, Front/Heck, Dach) im Rahmen von combat._car_box_hit (Ursprung = Unterseite, vorn =
## heading). Seiten höchstens bis REACH_HIGH über der Straße; ein zu hohes Dach (Laster) wird zur nächsten Seite.
func _car_spot(car, point: Vector3) -> Dictionary:
	var base: Vector3 = car.node.global_position
	var forward: Vector3 = car.heading
	forward.y = 0.0
	if forward.length_squared() < 0.0001:
		forward = -car.node.global_transform.basis.z
		forward.y = 0.0
	forward = forward.normalized()
	var side := forward.cross(Vector3.UP).normalized()
	var hw: float = car.half_width
	var hl: float = car.half_length
	var height := float(VehicleBuilder.TYPES.get(car.type_name, {}).get("height", 1.2))
	var rel := point - base
	var lx := clampf(rel.dot(side), -hw, hw)
	var ly := clampf(rel.y, 0.12, height)
	var lz := clampf(rel.dot(forward), -hl, hl)
	var ground_y: float = _combat._ground_at(base + Vector3.UP * 0.5, base.y).y
	var top := ground_y + REACH_HIGH
	var dx := hw - absf(lx)
	var dz := hl - absf(lz)
	var dy := height - ly
	var roof := dy <= dx and dy <= dz and base.y + height <= top
	var normal: Vector3
	if roof:
		normal = Vector3.UP
		ly = height
	elif dx <= dz:
		normal = side * _sign(lx)
		lx = _sign(lx) * hw
	else:
		normal = forward * _sign(lz)
		lz = _sign(lz) * hl
	if not roof:
		ly = clampf(ly, 0.12, maxf(top - base.y, 0.12))
	var world := base + side * lx + Vector3.UP * ly + forward * lz
	if world.y - ground_y > REACH_HIGH + 0.05 or world.y < ground_y - 0.5:
		return {}   # Flugwagen in der Luft, Wagen auf einem anderen Niveau
	var xf := Transform3D(_surface_basis(normal, forward), world + normal * SURFACE_LIFT)
	return {"mount": "car", "car": car, "host": car.node, "rel": car.node.global_transform.affine_inverse() * xf, "xf": xf,
		"prop": null, "hostbody": null, "ground": false, "roof": roof, "see": SEE_CAR_TOP if roof else SEE_CAR,
		"facing": not roof}


## FLÄCHE: Boden (flach) oder Wand/Objekt/Tür. Wer trägt sie? Objekt (props: loser Müll und eigene Knoten bewegen sich mit), Haus
## oder Struktur (Einsturz), sonst ein bewegter Körper (RigidBody, AnimatableBody: mitgehend) oder fester Grund.
func _surface_spot(hit: Dictionary, agent) -> Dictionary:
	var point: Vector3 = hit["point"]
	var normal: Vector3 = hit.get("normal", Vector3.UP)
	if normal.length_squared() < 0.01:
		normal = Vector3.UP
	normal = normal.normalized()
	var collider = hit.get("collider")
	var spot := {"mount": "static", "car": null, "host": null, "prop": null, "hostbody": null, "roof": false}
	var destruction = _combat.destruction
	if collider != null and is_instance_valid(collider) and destruction != null:
		var prop = destruction.prop_of(collider)
		if prop != null:
			spot["prop"] = prop
			if prop.body != null and is_instance_valid(prop.body):
				spot["mount"] = "dynamic"
				spot["host"] = prop.body
			elif prop.node != null and is_instance_valid(prop.node):
				spot["mount"] = "dynamic"
				spot["host"] = prop.node
		else:
			var b = destruction._building_of(collider)
			if b == null and collider.has_meta("house_body"):
				# TRAGPFEILER im Keller (building_interiors._build_pillars): Der Innenraum hängt neben dem Hauskörper, die Meta führt
				# zum Haus – fällt es, geht die Bombe mit hoch, statt unsichtbar unter der Straße zu schweben
				var house: Variant = collider.get_meta("house_body")
				if house is Node and is_instance_valid(house):
					b = destruction._building_of(house)
			if b != null:
				spot["hostbody"] = b.body
			else:
				var s = destruction.structure_of(collider)
				if s != null:
					spot["hostbody"] = s.body
	if spot["prop"] == null and spot["hostbody"] == null and collider is CollisionObject3D and not (collider is StaticBody3D):
		spot["mount"] = "dynamic"   # Tür, Aufzug, bewegter Körper: die Bombe geht mit
		spot["host"] = collider
	var hint: Vector3
	if normal.y > FLOOR_NORMAL:
		# BODEN oder Oberseite (Tisch, Kiste): Steht er darauf, ist es Boden; sonst Greifhöhe über dem Boden daneben
		var below := _nav_point(agent, point)
		var h := point.y - below.y
		if h > REACH_HIGH or h < -0.6:
			return {}
		spot["ground"] = true
		spot["see"] = SEE_GROUND
		spot["facing"] = false
		hint = -agent.global_transform.basis.z
		hint = hint.cross(Vector3.UP)
	else:
		var out := Vector3(normal.x, 0.0, normal.z)
		out = out.normalized() if out.length_squared() > 0.0001 else Vector3.FORWARD
		var floor_y: float = _combat._ground_at(point + out * 0.4, agent.global_position.y).y
		var h := point.y - floor_y
		if h > REACH_HIGH or h < REACH_LOW:
			var probe := _probe_surface(point, normal, floor_y + clampf(h, REACH_LOW, REACH_SNAP), collider)
			if not probe.is_empty():
				point = probe["point"]
				normal = (probe["normal"] as Vector3).normalized()
				h = point.y - floor_y
			elif h > REACH_HIGH:
				return {}
		spot["ground"] = false
		spot["see"] = SEE_LOW if h < LOW_HEIGHT else SEE_WALL
		spot["facing"] = true
		hint = normal.cross(Vector3.UP)
	var xf := Transform3D(_surface_basis(normal, hint), point + normal * SURFACE_LIFT)
	spot["xf"] = xf
	var host = spot["host"]
	if host != null:
		spot["rel"] = (host as Node3D).global_transform.affine_inverse() * xf
	return spot


## Dieselbe Fläche auf Höhe want_y? Waagerechter Strahl in die Fläche hinein; {} = dort ist sie nicht (Fensterloch, Kante).
func _probe_surface(point: Vector3, normal: Vector3, want_y: float, collider) -> Dictionary:
	var out := Vector3(normal.x, 0.0, normal.z)
	if out.length_squared() < 0.0001:
		return {}
	out = out.normalized()
	var at := Vector3(point.x, want_y, point.z)
	var query := PhysicsRayQueryParameters3D.create(at + out * 0.35, at - out * 0.45,
		Config.LAYER_BUILDINGS | Config.LAYER_GROUND | Config.LAYER_LOOSE)
	var probe := get_world_3d().direct_space_state.intersect_ray(query)
	if probe.is_empty() or (collider != null and probe["collider"] != collider):
		return {}
	if absf((probe["normal"] as Vector3).y) > FLOOR_NORMAL:
		return {}
	return {"point": probe["position"], "normal": probe["normal"]}


func _update_order(agent, delta: float) -> void:
	var o: Dictionary = _orders[agent]
	if not is_instance_valid(agent):
		_orders.erase(agent)
		return
	# Tot, umgeworfen, eingestiegen, Waffe gewechselt, Psycho, Träger weg: Auftrag verfällt, verbraucht ist noch nichts
	if not agent.is_alive() or agent.is_down or agent.in_vehicle != null or String(agent.weapon_name) != String(o["weapon"]) \
			or _combat.is_psycho(agent) or _armed_bomb(agent) != null or not _spot_valid(o["spot"]):
		_drop_order(agent)
		return
	var spot: Dictionary = o["spot"]
	var at := _spot_point(spot)
	o["time"] = float(o["time"]) + delta
	if bool(o["work"]):
		_face(agent, at)
		if _flat(at, agent.global_position) > ARRIVE_STUCK + CAR_SLIP:
			_drop_order(agent, MOVED_TEXT)   # der Wagen ist ihm unter der Hand weggefahren
			return
		if bool(o["squat"]):
			_hold_squat(agent)
		o["t"] = float(o["t"]) + delta
		if float(o["t"]) >= float(o["need"]):
			_orders.erase(agent)
			_restore_arm(agent, o)
			_attach(agent, o)
		return
	if float(o["time"]) > ATTACH_TIMEOUT:
		_drop_order(agent, CANT_REACH_TEXT)
		agent.move_to(agent.global_position)
		return
	var flat := _flat(at, agent.global_position)
	var dy: float = at.y - agent.global_position.y
	var reach := ARRIVE_GROUND if _spot_flat(spot) else ARRIVE_WALL
	if bool(spot.get("roof", false)):
		reach = ARRIVE_STUCK   # Wagendach: er steht neben dem Wagen und streckt sich hinüber (_car_side_stand)
	var ended: bool = agent.nav_agent != null and agent.nav_agent.is_navigation_finished() and float(o["time"]) > 0.6
	if dy > -0.6 and dy < REACH_HIGH + 0.25 and (flat <= reach or (ended and flat <= ARRIVE_STUCK)):
		agent.move_to(agent.global_position)   # HALT (walker.move_to)
		o["work"] = true
		o["t"] = 0.0
		o["from"] = at
		o["squat"] = dy < SQUAT_BELOW
		o["need"] = ATTACH_SQUAT_TIME if bool(o["squat"]) else ATTACH_STAND_TIME
		if bool(o["squat"]):
			agent.place_down = agent.PLACE_TIME
		else:
			_raise_arm(agent, o, dy)
		_face(agent, at)
		return
	_face(agent, at)
	# Ziel immer wieder setzen (wie combat._update_lay_orders) – ein fahrender Wagen nimmt den Punkt mit
	o["repath"] = float(o["repath"]) - delta
	if float(o["repath"]) <= 0.0:
		o["repath"] = REPATH
		agent.move_to(_stand_point(spot, at, agent))


func _drop_order(agent, text := "") -> void:
	if not _orders.has(agent):
		return
	var o: Dictionary = _orders[agent]
	_orders.erase(agent)
	if is_instance_valid(agent):
		_restore_arm(agent, o)
	if text != "":
		_post(text, COL_WARN, agent)


## Die Hand ist an der Fläche: Magazin, Bombe, Klacken, Scharf-Piep, Zeugen. LEISE – kein Fluchtradius, keine Schussmeldung;
## gesehen = sofort GESUCHT (notoriety.seen_planting).
func _attach(agent, o: Dictionary) -> void:
	var spot: Dictionary = o["spot"]
	if not _spot_valid(spot):
		return
	var gun = o["gun"]
	var stats: Dictionary = o["stats"]
	_combat._spend_shot(gun, stats)
	gun.cooldown = float(stats.get("interval", 1.0))
	# Nachladen JETZT anstoßen (Magazin 1 ist leer): Sonst begänne es erst beim nächsten Druck – nach einem langen Gang ist
	# shot_pending längst abgelaufen, und _pick_single_shooter überginge den Agenten beim ersten Klick nach dem Zünden („nichts
	# passiert“). „Danach legt der nächste Rechtsklick wieder eine neue“ (Durchsicht 2026-10-19). Ohne Vorrat: keine Wirkung.
	_combat._weapon_ready(gun, stats)
	var c := _create_bomb(agent, stats, spot, _spot_xf(spot))
	var at := _center(c)
	_sound_path(Config.SFX_WEAPON_DROP, at, -3.0, 1.55)   # metallisches Klacken der Magnetklammern
	get_tree().create_timer(0.28).timeout.connect(func() -> void:
		if is_instance_valid(self) and _combat != null and _combat._charges.has(c):
			_sound_path(WeaponStats.sound_path("explosive_warning"), _center(c), -9.0, 1.7))   # kurzer Scharf-Piep
	# BEIM ANHEFTEN ERWISCHT = FAHNDUNG (Nutzer 2026-10-19: „sobald man mich erwischt wie ich die trigger bomb irgendwo dran
	# mache, geht ne fahndung raus“): Sieht es ein Zeuge, ist der Agent sofort GESUCHT (notoriety.seen_planting); unbeobachtet
	# nichts. Vorher machte das nur VERDÄCHTIG (report_witnessed, Probelauf 2026-10-19).
	if notoriety != null and is_instance_valid(notoriety):
		var seen_at: Vector3 = agent.presence_point() if agent.has_method("presence_point") else agent.global_position
		notoriety.seen_planting(agent, ATTACH_NOTORIETY, seen_at)
	_note_witnesses(agent, c)


## Bewaffnete Zeugen des Anheftens kennen die Bombe ("known") – sie müssen sie danach nicht mehr selbst entdecken.
func _note_witnesses(agent, c: Dictionary) -> void:
	var crowd = _combat._crowd
	if crowd == null:
		return
	var seen_at: Vector3 = agent.presence_point() if agent.has_method("presence_point") else agent.global_position
	var space := get_world_3d().direct_space_state
	var known: Dictionary = c["known"]
	var rays := 0
	for p in crowd.awake:
		if rays >= WITNESS_RAYS:
			break
		if not _collector_type(p):
			continue
		# Höhe: wer erhöht steht, sieht weiter (Vision.in_reach – derselbe Faktor wie in Vision.sees)
		var feet: Vector3 = (p as Node3D).global_position
		if not Vision.in_reach(feet, feet + Vector3.UP * Config.VISION_EYE, seen_at, Config.VISION_RANGE):
			continue
		if not Vision.can_witness(p) or not Vision.in_cone(p, seen_at):
			continue
		rays += 1
		if Vision.sees(p, seen_at, Config.VISION_RANGE, space, null, null, false):
			known[p.get_instance_id()] = true


# ==============================================================================
#  DIE BOMBE
# ==============================================================================

func _create_bomb(placer, stats: Dictionary, spot: Dictionary, xf: Transform3D) -> Dictionary:
	var parts := _build_model()
	var root: Node3D = parts["root"]
	add_child(root)
	root.global_transform = xf
	var c := {"pos": Vector3.ZERO, "time": INF, "fuse": INF, "stats": stats, "agent": placer, "nuke": false, "ion": false,
		"node": root, "beep": INF, "blink": 0.0, "remote": true, "mount": String(spot.get("mount", "static")),
		"car": spot.get("car"), "host": spot.get("host"), "prop": spot.get("prop"), "hostbody": spot.get("hostbody"),
		"rt": null, "see": float(spot.get("see", SEE_WALL)), "facing": bool(spot.get("facing", true)),
		"ground": bool(spot.get("ground", false)), "r_led": parts["led"], "r_light": parts["light"],
		"clock": randf() * LED_PERIOD, "lit": false, "known": {}, "decided": {}, "avoid": {}, "warn_ms": -100000}
	var host = spot.get("host")
	if host != null and is_instance_valid(host):
		# MITFAHREN: eine Verknüpfung am Träger schiebt das Paket mit (Wagen, loser Müll, kippende Laterne, Tür). Das Paket selbst
		# hängt NICHT unter dem Träger – wird der freigegeben, fällt es als lose Bombe herunter (_orphan) statt mitzuverschwinden.
		var rt := RemoteTransform3D.new()
		rt.name = "RemoteBombLink"
		rt.update_scale = false
		(host as Node3D).add_child(rt)
		rt.global_transform = xf
		rt.remote_path = rt.get_path_to(root)
		c["rt"] = rt
	c["pos"] = _center(c) - Vector3.UP * HIT_HEIGHT
	NetIds.assign_dict(c)   # Spiel-ID (Multiplayer Stufe 0, 2026-11-17): Ziel von Einsammeln/Zielen über Befehle
	_combat._charges.append(c)
	_bombs.append(c)
	if net_bus != null:   # Multiplayer Stufe 3b: BOMB_PLACE (Lage relativ zum Träger: Wagen/Prop, sonst Welt)
		_net_place(c)
	if placer != null and placer.has_method("set_disguised"):
		_armed[placer] = c
	return c


## Paket: Sprengstoffblock mit zwei Klebebändern, Magnetklammern an den Enden, Elektronikkästchen obenauf, kurze schräge Antenne,
## rote LED (eigenes Material, blinkt) und ein kleines Licht. +Y = Flächennormale, Ursprung auf der Fläche.
func _build_model() -> Dictionary:
	var m = _combat._materials
	var root := Node3D.new()
	root.name = "RemoteBomb"
	root.top_level = true
	var model := Node3D.new()
	model.name = "Model"
	model.scale = Vector3.ONE * MODEL_SCALE
	root.add_child(model)
	var block: Material = m.make(Color(0.36, 0.33, 0.24), 0.85, 0.0)
	var tape: Material = m.make(Color(0.06, 0.06, 0.07), 0.9, 0.0)
	var steel: Material = m.make(Color(0.45, 0.46, 0.5), 0.35, 0.8)
	var dark: Material = m.make(Color(0.1, 0.1, 0.12), 0.45, 0.7)
	_part(model, MeshFactory.box(Vector3(0.22, 0.055, 0.13)), block, Vector3(0.0, 0.0285, 0.0), true)
	for x: float in [-0.06, 0.06]:
		_part(model, MeshFactory.box(Vector3(0.024, 0.059, 0.134)), tape, Vector3(x, 0.0295, 0.0), false)
	for x: float in [-0.122, 0.122]:
		_part(model, MeshFactory.box(Vector3(0.026, 0.02, 0.15)), steel, Vector3(x, 0.01, 0.0), false)
	_part(model, MeshFactory.box(Vector3(0.08, 0.035, 0.07)), dark, Vector3(0.035, 0.0735, 0.0), false)
	var tilt := 0.55
	var up := Vector3(-sin(tilt), cos(tilt), 0.0)
	var antenna := _part(model, MeshFactory.cylinder(0.004, 0.14), steel, Vector3(0.0, 0.091, -0.018) + up * 0.07, false)
	antenna.rotation = Vector3(0.0, 0.0, tilt)
	_part(model, MeshFactory.sphere(0.007, 0.014), dark, Vector3(0.0, 0.091, -0.018) + up * 0.14, false)
	var led := StandardMaterial3D.new()
	led.albedo_color = LED_RED.darkened(0.6)
	led.emission_enabled = true
	led.emission = LED_RED
	led.emission_energy_multiplier = LED_IDLE
	_part(model, MeshFactory.sphere(0.012, 0.024), led, Vector3(0.062, 0.093, 0.022), false)
	var light := OmniLight3D.new()
	light.light_color = LED_RED
	light.omni_range = LIGHT_RANGE
	light.shadow_enabled = false
	light.light_energy = 0.0
	light.visible = false
	root.add_child(light)
	light.position = Vector3(0.0, 0.3, 0.0)
	return {"root": root, "led": led, "light": light}


func _part(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3, shadow: bool) -> MeshInstance3D:
	var part := MeshFactory.instance(mesh, mat, pos, shadow)
	parent.add_child(part)
	return part


## Jedes Bild: Lage der mitfahrenden Bomben (Trefferkugel, Kette, Flamme lesen c["pos"]), LED-Blinken.
func _update_bombs(delta: float) -> void:
	for c in _bombs:
		var root = c["node"]
		if root == null or not is_instance_valid(root):
			continue
		if c["rt"] != null:
			c["pos"] = _center(c) - Vector3.UP * HIT_HEIGHT
		c["clock"] = float(c["clock"]) + delta
		var fired := bool(c.get("fired", false))
		var on: bool = fmod(float(c["clock"]), 0.12) < 0.06 if fired else fmod(float(c["clock"]), LED_PERIOD) < LED_ON
		if on != bool(c["lit"]):
			c["lit"] = on
			(c["r_led"] as StandardMaterial3D).emission_energy_multiplier = LED_PEAK if on else LED_IDLE
			var light: OmniLight3D = c["r_light"]
			light.visible = on
			light.light_energy = LIGHT_ENERGY if on else 0.0


## Zünder-LED in der Hand (weapon_model "DetonatorLed"): blinkt rot, solange eine eigene Bombe scharf haftet, sonst glimmt sie.
## Multiplayer Stufe 0 (2026-11-17): die Agenten ALLER Trupps (Squads.all_agents – mit einem Trupp genau squad.agents).
func _update_hand_leds() -> void:
	if _led_on == null or _combat._squad == null:
		return
	for agent in Squads.all_agents():
		if not is_instance_valid(agent) or String(agent.weapon_name) != WEAPON_ID:
			continue
		var node = agent.get("_weapon_node")
		if node == null or not is_instance_valid(node):
			continue
		var led = node.get_meta("rb_led") if node.has_meta("rb_led") else null
		if led == null or not is_instance_valid(led):
			led = node.find_child("DetonatorLed", true, false)
			if led == null:
				continue
			node.set_meta("rb_led", led)
		var c = _armed_bomb(agent)
		var on := false
		if c != null:
			on = bool(c.get("fired", false)) or fmod(_clock, HAND_BLINK) < HAND_BLINK_ON
		var want: Material = _led_on if on else _led_off
		if (led as MeshInstance3D).material_override != want:
			(led as MeshInstance3D).material_override = want


## MARKIERUNG FÜR DEN SPIELER (Auftrag 2026-10-19: Aus der Spielkamera ist eine haftende Bombe nur ein roter LED-Punkt – die
## eigene muss man wiederfinden): Jede scharfe Bombe eines LEBENDEN Agenten (sein Eintrag in _armed, noch nicht gezündet)
## sendet alle PING_PERIOD s einen Ring, der in PING_TIME s von PING_R0 auf PING_R1 wächst und verblasst – flach zur Kamera
## (wie ein Radarecho), ohne Tiefentest (_ping_mat: auch hinter dem Wagen, an der abgewandten Wand, unter dem Vordach).
## Dezent statt Dauer-Symbol (minimal-hud: keine Overlays, die stehen bleiben). Nur Bild: An der Sehregel der NPCs (_sees)
## ändert das nichts. Ring-Knoten je Bombe erst beim ersten Ping, frei in _forget.
func _update_pings(delta: float) -> void:
	var cam: Camera3D = _combat._camera if _combat != null else null
	for c in _bombs:
		var ring = c.get("ping")
		if not _pinging(c):
			if ring != null and is_instance_valid(ring) and (ring as Node3D).visible:
				ring.visible = false
				(c["ping_mesh"] as ImmediateMesh).clear_surfaces()
			continue
		if ring == null or not is_instance_valid(ring):
			var made := ImmediateMesh.new()
			ring = _ring_node(made)
			ring.material_override = _ping_mat
			c["ping"] = ring
			c["ping_mesh"] = made
			c["ping_t"] = PING_PERIOD - PING_FIRST
		c["ping_t"] = float(c.get("ping_t", 0.0)) + delta
		var phase := fmod(float(c["ping_t"]), PING_PERIOD)
		var mesh: ImmediateMesh = c["ping_mesh"]
		if phase > PING_TIME:
			if (ring as Node3D).visible:
				ring.visible = false
				mesh.clear_surfaces()
			continue
		var f := phase / PING_TIME
		var center := _center(c)
		var n := Vector3.UP
		if cam != null and is_instance_valid(cam):
			var to_cam := cam.global_position - center
			if to_cam.length_squared() > 0.01:
				n = to_cam.normalized()
		var a := n.cross(Vector3.UP if absf(n.y) < 0.9 else Vector3.RIGHT).normalized()
		var b := n.cross(a)
		var col := PING_COLOR
		col.a = PING_ALPHA * (1.0 - f)
		mesh.clear_surfaces()
		_ring_strip(mesh, center, a, b, 1.0, lerpf(PING_R0, PING_R1, 1.0 - (1.0 - f) * (1.0 - f)), PING_WIDTH, col)
		ring.visible = true


## Bekommt diese Bombe die Markierung? Scharf, nicht gezündet, Besitzer ein lebender Agent, dessen EINE scharfe sie ist.
func _pinging(c: Dictionary) -> bool:
	if bool(c.get("fired", false)):
		return false
	var placer = c.get("agent")
	if placer == null or not is_instance_valid(placer) or not placer.has_method("set_disguised") or not placer.is_alive():
		return false
	return is_same(_armed.get(placer), c)   # dieselbe Bombe, nicht nur ein gleich aussehender Eintrag (== vergleicht Inhalte)


## Träger prüfen (CHECK_TICK): zerstört -> mit hochgehen; ohne Zerstörung aus der Welt -> lose herunterfallen (_orphan).
func _check_carriers() -> void:
	var destruction = _combat.destruction
	for c in _bombs.duplicate():
		if not _combat._charges.has(c):
			_forget(c)   # combat hat sie anderweitig entfernt
			if c["node"] != null and is_instance_valid(c["node"]):
				c["node"].queue_free()
			continue
		var root = c["node"]
		if root == null or not is_instance_valid(root):
			_combat._charges.erase(c)
			_forget(c)
			continue
		if bool(c.get("fired", false)):
			continue
		var prop = c.get("prop")
		match String(c["mount"]):
			"car":
				var car = c.get("car")
				if car == null or not is_instance_valid(car.node) or not car.node.is_inside_tree():
					_orphan(c)
				# Wrack: _on_car_wrecked zündet; Schwarzes Loch / weggestoßen: der Knoten lebt weiter und nimmt sie mit
			"dynamic":
				# ZERSTÖRT zuerst: Sorten mit "smash": "vanish" geben ihren Knoten beim Zerstören frei – geprüft nach „Knoten weg“, fiele
				# die Bombe eines zerschossenen Objekts nur lose herunter, statt mit hochzugehen (Durchsicht 2026-10-19)
				var host = c.get("host")
				if prop != null and bool(prop.destroyed):
					_carrier_gone(c)
				elif host == null or not is_instance_valid(host) or not host.is_inside_tree():
					_orphan(c)
			_:
				if prop != null and bool(prop.destroyed):
					_carrier_gone(c)
				elif c.get("hostbody") != null and destruction != null:
					var body = c["hostbody"]
					if not is_instance_valid(body) or destruction.is_body_destroyed(body):
						_carrier_gone(c)   # Haus stürzt ein, Struktur bricht: kein schwebender Rest


## Der Träger ist zerstört (Objekt, Struktur, Hauseinsturz): sie geht kurz danach mit hoch – zählt dem, der den Träger zuletzt
## beschossen hat (combat.culprit_for), sonst niemandem.
func _carrier_gone(c: Dictionary) -> void:
	if not c.has("blame"):
		c["blame"] = _combat.culprit_for(_center(c))
	c["time"] = minf(float(c["time"]), randf_range(CHAIN_MIN, CHAIN_MAX))
	c["fired"] = true


## Der Träger ist ohne Zerstörung aus der Welt (weggestoßener Wagen abgeräumt, Körper freigegeben): Das Paket fällt als lose,
## unscharfe Remote Explosive herunter (weapon_drops: beschießbar, aufhebbar). Der Zünder des Besitzers ist wieder frei.
func _orphan(c: Dictionary) -> void:
	var at := _center(c)
	_combat._charges.erase(c)
	_forget(c)
	if c["node"] != null and is_instance_valid(c["node"]):
		c["node"].queue_free()
	var drops = _combat.weapon_drops
	if drops != null:
		drops.place(WEAPON_ID, at, 1, false, Vector3(randf_range(-0.4, 0.4), 0.8, randf_range(-0.4, 0.4)), true)


## traffic.car_wrecked: Der Wagen ist zerstört (Beschuss, Explosion, Absturz) – die Bomben daran gehen mit hoch. Sie folgen ab jetzt
## dem Wrack (mount "dynamic"), blow zerstört ihn nicht noch einmal. Schuld: wer den Wagen zerstört hat (Meta last_attacker).
func _on_car_wrecked(node: Node3D) -> void:
	for c in _bombs.duplicate():
		var car = c.get("car")
		if car == null or not is_instance_valid(car.node) or car.node != node or bool(c.get("fired", false)):
			continue
		c["mount"] = "dynamic"
		c["host"] = node
		c["car"] = null
		if not c.has("blame"):
			var who = node.get_meta("last_attacker") if node.has_meta("last_attacker") else null
			c["blame"] = who if who != null and is_instance_valid(who) else null
		_combat.mark_anonymous(c)   # Wrack einer ANONYMEN Explosion (Autobombe mit zweiter Bombe dran): bleibt anonym
		c["time"] = minf(float(c["time"]), randf_range(CHAIN_MIN, CHAIN_MAX))
		c["fired"] = true


## Aus allen Listen dieses Knotens (nicht aus combat._charges): Register, Zünder des Besitzers, Verknüpfung am Träger,
## Markierung (Ping), Maus.
## Laufende Einsammel-Aufträge merken es selbst (_job_ok: Bombe nicht mehr in combat._charges).
func _forget(c: Dictionary) -> void:
	if net_bus != null and _bombs.has(c):   # Multiplayer Stufe 3b: CHARGE_GONE (Grund "net_why", sonst 3 = verloren/heruntergefallen)
		net_bus.call("charge_gone", NetIds.of(c), int(c.get("net_why", 3)), _center(c))
	_bombs.erase(c)
	var placer = c.get("agent")
	if placer != null and _armed.get(placer) == c:
		_armed.erase(placer)
	var rt = c.get("rt")
	if rt != null and is_instance_valid(rt):
		rt.queue_free()
	c["rt"] = null
	var ping = c.get("ping")
	if ping != null and is_instance_valid(ping):
		ping.queue_free()
	c["ping"] = null
	if _hover == c:
		_hover = null


## Insasse eines gesprengten Wagens: tödlich hinausgeschleudert (Wurf wie eine Explosion), verkohlt. Schuld = blame.
func _kill_rider(walker, center: Vector3, blame) -> void:
	if walker == null or not is_instance_valid(walker) or walker.in_vehicle != null:
		return
	if walker.has_meta(&"vs_rider") and Time.get_ticks_msec() < int((walker.get_meta(&"vs_rider") as Array)[0]): return   # Versus 0.9 (E1): A21 – markiert: 60–90 statt Tod
	# Schon tot (die Explosion selbst war schneller, Probelauf 2026-10-19: Halter lag mit Blut statt verkohlt neben dem Wrack):
	# nur noch verkohlen, kein zweiter Wurf
	if walker.is_dead:
		if not walker.has_meta("charred"):
			_combat._char(walker)
		return
	var push: Vector3 = walker.global_position - center
	push.y = 0.0
	if push.length_squared() < 0.01:
		push = Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0))
	if walker.has_method("set_last_hit"):
		walker.set_last_hit(RIDER_BLAST, walker.global_position + Vector3.UP, "blast")
	_combat._mark_blast(walker, center, RIDER_BLAST)
	_combat._damage_walker(walker, float(walker.max_health) + 1000.0, push.normalized(), true, blame)
	if walker.is_dead and not walker.has_meta("charred"):
		_combat._char(walker)


# ==============================================================================
#  EINSAMMELN (Agent und NPC)
# ==============================================================================

## Remote Explosives (haftend, nicht schon gezündet) und tickende Zeitbomben mit Modell – keine Atomgranate.
func _collectibles() -> Array:
	var out: Array = []
	for c in _combat._charges:
		if c.get("node") == null or bool(c.get("nuke", false)) or not is_instance_valid(c["node"]):
			continue
		if c.has("remote"):
			if not bool(c.get("fired", false)):
				out.append(c)
		elif float(c.get("time", 0.0)) > 0.05:
			out.append(c)
	return out


## Bombe unter dem Mausstrahl (wie combat._bomb_under) – verdeckt nicht hinter der ersten Fläche (combat._aim_trace: schaut durch
## das aufgeschnittene Haus, kennt Wagenkästen). null = keine.
func _pick(from: Vector3, dir: Vector3):
	var best := PICK_RADIUS
	var found = null
	var found_t := 0.0
	for c in _collectibles():
		var mid := _center(c)
		var t := (mid - from).dot(dir)
		if t <= 0.0:
			continue
		var d := (from + dir * t).distance_to(mid)
		if d < best:
			best = d
			found = c
			found_t = t
	if found == null:
		return null
	var hit: Dictionary = _combat._aim_trace(from, dir)
	if bool(hit.get("hit", false)) and found_t > from.distance_to(hit["point"]) + PICK_BEHIND:
		return null
	return found


## Wer holt sie? Der nächste Ausgewählte, der kann (lebt, steht, zu Fuß, nicht auf dem OP-Tisch, kein Psycho); wer eine Leiche zieht,
## nur, wenn sonst keiner kann. agents (Multiplayer Stufe 0, 2026-11-17): die Agenten des Befehls; null = Auswahl des lokalen Trupps.
func _pick_agent(at: Vector3, agents = null):
	var best = null
	var best_score := INF
	for agent in (agents if agents != null else _combat._squad.selected_agents()):
		if not agent.is_alive() or agent.is_down or agent.in_vehicle != null or _combat.is_psycho(agent):
			continue
		if agent.has_method("in_surgery") and agent.in_surgery():
			continue
		var score: float = agent.global_position.distance_to(at)
		if agent.get("hauling") == true:
			score += 50.0
		if score < best_score:
			best_score = score
			best = agent
	return best


## Einsammeln beginnen. false = er kommt gar nicht hin (_reachable): Agent – Meldung CAN'T REACH; NPC – er gibt diese Bombe
## auf ("decided" = false, der nächste Takt schickt ihn auf Abstand). Ein NPC darf dafür auf die Fahrbahn (siehe Kopf HINKOMMEN).
func _start_job(person, c: Dictionary, by_agent: bool) -> bool:
	var at := _center(c)
	var stand := _stand_point_of(c, at, person)
	var nav: NavigationAgent3D = person.get("nav_agent")
	var road_added := not by_agent and nav != null and (nav.navigation_layers & Config.NAV_LAYER_ROAD) == 0
	var layers: int = (nav.navigation_layers | Config.NAV_LAYER_ROAD) if road_added else (nav.navigation_layers if nav != null else 0)
	if not _reachable(person, stand, at, layers, _on_car_roof(c)):
		if by_agent:
			_post(CANT_REACH_TEXT, COL_WARN, person)
		elif c.has("decided"):
			(c["decided"] as Dictionary)[person.get_instance_id()] = false
		return false
	_end_job(person, false)
	if by_agent:
		_drop_order(person)
	var remote := c.has("remote")
	var job := {"c": c, "agent": by_agent, "need": COLLECT_REMOTE if remote else COLLECT_TIMED, "t": 0.0, "work": false,
		"time": 0.0, "repath": 0.0, "hp": float(person.health), "click": 0.0, "ring": null, "mesh": null, "squat": false,
		"from": Vector3.ZERO, "arm": [], "held": false, "ctrl": bool(person.controlled), "road": road_added,
		"probe": STALL_SAMPLE, "mark": (person as Node3D).global_position, "stall": 0.0, "hop": 0}
	if road_added:
		nav.navigation_layers = layers   # Fahrbahn für die Dauer des Auftrags (_end_job nimmt sie wieder weg)
	c["collector"] = person
	_jobs[person] = job
	if not by_agent:
		# Wie das Nachsehen einer Leiche (bystanders._start_inspection): Missionsfiguren hält das Merkmal "inspecting" an
		# (mission_runner._busy, danach zurück auf den Posten), alle anderen übernimmt controlled.
		if person.has_meta("mission_unit"):
			if not person.has_meta("inspecting"):
				person.set_meta("inspecting", true)
				job["held"] = true
		else:
			person.controlled = true
		person.facing_override = false
		person.post_sway = false
		if person.has_method("wake"):
			person.wake(COLLECT_WALK_MAX + float(job["need"]) + 5.0)
	person.move_to(stand)
	return true


## Kommt person bis an die Bombe? EINE Wegsuche auf seinen Ebenen (layers, beim NPC samt Fahrbahn): Endet der Weg weiter als
## COLLECT_STUCK (waagerecht) von der Bombe – so weit, wie _update_job „angekommen“ gelten lässt –, ist sie für ihn außer
## Reichweite (Probelauf 2026-10-19: Weg endete am Bordstein, 2,2–2,6 m vor der HE). Auf einer Etagenkarte nicht: Dort läuft er
## ohne Weg die Luftlinie (walker._direct). Kein Server/keine Karte: im Zweifel ja.
func _reachable(person, stand: Vector3, at: Vector3, layers: int, roof: bool) -> bool:
	var inside = Walker.interiors
	if inside != null and is_instance_valid(inside) and int(inside.floor_of(person)) > 0:
		return true
	var nav: NavigationAgent3D = person.get("nav_agent")
	if nav == null or layers == 0:
		return true
	var map := nav.get_navigation_map()
	if not map.is_valid():
		return true
	var path := Walker.jam_path(map, (person as Node3D).global_position, stand, layers)   # ohne feste Polygon-Grenze (Engine-Fehler, siehe walker.jam_path)
	if path.is_empty():
		return false
	return _flat(path[path.size() - 1], at) <= COLLECT_STUCK + (ROOF_SLACK if roof else 0.0)


func _update_job(person, delta: float) -> void:
	var job: Dictionary = _jobs[person]
	if not _job_ok(person, job):
		_end_job(person, false)
		return
	job["hp"] = float(person.health)
	var c: Dictionary = job["c"]
	var at := _center(c)
	# NPC AN EINER ZEITBOMBE: Reicht der Zünder nicht mehr für den Rest der Arbeit (noch unterwegs: die ganze) plus TIME_MARGIN, lässt
	# er ab – der Mut-Wurf schätzte den Weg mit NPC_PACE, Umwege und Gedränge kosten mehr. Ohne diese Prüfung lief ein Milizionär bis
	# COLLECT_WALK_MAX (18 s, länger als der Zünder) weiter und starb neben der Bombe (Probelauf 2026-10-19). _end_job merkt ihn als
	# „traut sich nicht mehr“, der nächste NPC-Takt schickt ihn auf Abstand (_keep_away).
	if not bool(job["agent"]) and not c.has("remote"):
		var rest := float(job["need"]) - (float(job["t"]) if bool(job["work"]) else 0.0)
		if float(c.get("time", 0.0)) < rest + TIME_MARGIN:
			_end_job(person, false)
			return
	job["time"] = float(job["time"]) + delta
	if not bool(job["work"]):
		var flat := _flat(at, person.global_position)
		var dy: float = at.y - person.global_position.y
		# Kampfschritt (_stalled) zu Ende? Gescheitert (Wand, Gedränge, Bordstein, Zeit) = aufgeben; angekommen = weiter wie sonst
		var hopping := int(job["hop"]) == 1
		if hopping and not bool(person.is_hopping()):
			job["hop"] = 2
			hopping = false
			if int(person.hop_result) == 2:
				_end_job(person, false, CANT_REACH_TEXT)
				return
		# Geparkt (nach dem Kampfschritt) NICHT nach dem Weg fragen – is_navigation_finished rechnete den alten Weg neu (walker)
		var ended: bool = not bool(person.parked) and person.nav_agent.is_navigation_finished() and float(job["time"]) > 0.6
		var reach := COLLECT_STUCK if _on_car_roof(c) else COLLECT_REACH   # Wagendach: von der Seite aus
		if dy > -0.8 and dy < REACH_HIGH + 0.3 and (flat <= reach or (ended and flat <= COLLECT_STUCK)):
			_begin_work(person, job, at, dy)
			return
		if float(job["time"]) > COLLECT_WALK_MAX:
			_end_job(person, false, CANT_REACH_TEXT)
			return
		if hopping:
			return   # der Schritt läuft geradeaus – kein neues Laufziel (move_to beendete ihn)
		if _stalled(person, job, delta, c, at):
			return
		job["repath"] = float(job["repath"]) - delta
		if float(job["repath"]) <= 0.0:
			job["repath"] = REPATH
			person.move_to(_stand_point_of(c, at, person))
		return
	if _flat(at, person.global_position) > COLLECT_STUCK + CAR_SLIP:
		_end_job(person, false, MOVED_TEXT)   # der Wagen ist ihm unter der Hand weggefahren
		return
	_face(person, at)
	if bool(job["squat"]):
		_hold_squat(person)
	job["t"] = float(job["t"]) + delta
	job["click"] = float(job["click"]) - delta
	if float(job["click"]) <= 0.0:
		job["click"] = CLICK_EVERY * randf_range(0.8, 1.2)
		_sound_path(Config.SFX_WEAPON_TAKE, at, CLICK_DB, randf_range(1.8, 2.3))
	if job["mesh"] != null:
		var frac := clampf(float(job["t"]) / float(job["need"]), 0.0, 1.0)
		_draw_ring(job["mesh"], at, _normal(c), frac, COL_RING_AGENT if bool(job["agent"]) else COL_RING_NPC, COL_RING_TRACK)
	if float(job["t"]) >= float(job["need"]):
		_finish_job(person, job)


## FESTGEFAHREN (siehe Kopf HINKOMMEN): Alle STALL_SAMPLE s den zurückgelegten Weg messen. Steht er STALL_TIME lang (weniger als
## STALL_MOVE je Takt), obwohl er hin soll – RVO liefert 0 (npc-fire-and-move: safe_velocity 0), der letzte Wegpunkt liegt über
## den Füßen, Gedränge um die Bombe –, geht er EINMAL im Kampfschritt geradeaus zum Standpunkt (walker.hop_to: an RVO vorbei,
## Wände und der Bordstein halten ihn selbst auf), wenn der höchstens HOP_RANGE weit ist. Sonst, oder beim zweiten Mal: Abbruch
## (Agent: CAN'T REACH THE SPOT; NPC: gibt die Bombe auf und geht auf Abstand). true = Auftrag beendet.
func _stalled(person, job: Dictionary, delta: float, c: Dictionary, at: Vector3) -> bool:
	job["probe"] = float(job["probe"]) - delta
	if float(job["probe"]) > 0.0:
		return false
	job["probe"] = float(job["probe"]) + STALL_SAMPLE
	var here: Vector3 = (person as Node3D).global_position
	var moved := _flat(here, job["mark"])
	job["mark"] = here
	if moved >= STALL_MOVE or float(person.place_down) > 0.0 or float(person.stab_time) > 0.0:
		job["stall"] = 0.0
		return false
	job["stall"] = float(job["stall"]) + STALL_SAMPLE
	if float(job["stall"]) < STALL_TIME:
		return false
	job["stall"] = 0.0
	var stand := _stand_point_of(c, at, person)
	if int(job["hop"]) == 0 and _flat(stand, here) <= HOP_RANGE and person.has_method("hop_to"):
		var pace := clampf(float(person.speed) * float(person.speed_factor), HOP_PACE.x, HOP_PACE.y)
		if bool(person.hop_to(stand, pace, HOP_TIME)):
			job["hop"] = 1
			return false
	_end_job(person, false, CANT_REACH_TEXT)
	return true


## Darf er weitermachen? Abbruch bei Treffer (weniger Leben als im letzten Bild), Explosion (Bombe weg), Tod, Sturz, Wagen, Psycho,
## Bekehrung; NPC zusätzlich bei Panik und Gefecht.
func _job_ok(person, job: Dictionary) -> bool:
	if not is_instance_valid(person):
		return false
	var c: Dictionary = job["c"]
	if c.get("collector") != person or not _combat._charges.has(c) or bool(c.get("fired", false)):
		return false
	if float(person.health) < float(job["hp"]) - 0.01:
		return false
	if person.is_dead or person.is_down or person.displaced or person.in_vehicle != null:
		return false
	if person.has_method("is_psycho") and person.is_psycho():
		return false
	if bool(job["agent"]):
		if not person.is_alive() or (person.has_method("in_surgery") and person.in_surgery()):
			return false
		return true
	if float(person.panic_time) > 0.0 or bool(person.in_combat) or person.persuaded_by != null:
		return false
	var npc = _combat.npc_combat
	return npc == null or not npc.is_attacking(person)


func _begin_work(person, job: Dictionary, at: Vector3, dy: float) -> void:
	person.move_to(person.global_position)   # HALT
	job["work"] = true
	job["t"] = 0.0
	job["from"] = at
	job["squat"] = dy < SQUAT_BELOW
	if bool(job["squat"]):
		person.place_down = person.PLACE_TIME
	else:
		_raise_arm(person, job, dy)
	_face(person, at)
	var mesh := ImmediateMesh.new()
	job["mesh"] = mesh
	job["ring"] = _ring_node(mesh)
	var c: Dictionary = job["c"]
	_sound_path(Config.SFX_WEAPON_DROP, at, -12.0, 1.8)
	# Ein NPC macht sich an einer Bombe des Spielers zu schaffen: kurz melden – der Besitzer kann jetzt noch zünden
	var placer = c.get("agent")
	if not bool(job["agent"]) and placer != null and is_instance_valid(placer) and placer.has_method("set_disguised"):
		_post("%s DEFUSING %s" % [_side_name(person), "REMOTE EXPLOSIVE" if c.has("remote") else "CHARGE"], COL_ALERT, placer)


## Fertig: Bombe weg (aus combat._charges, Modell frei – eine Zeitbombe hört damit auf zu ticken), +1 für den Sammler.
func _finish_job(person, job: Dictionary) -> void:
	var c: Dictionary = job["c"]
	var at := _center(c)
	var weapon_id := WEAPON_ID if c.has("remote") else (ION_ID if bool(c.get("ion", false)) else HE_ID)
	var placer = c.get("agent")
	_end_job(person, true)
	_combat._charges.erase(c)
	if net_bus != null:   # Multiplayer Stufe 3b: CHARGE_GONE eingesammelt (HE/Ion hier, Remote über _forget)
		_net_collected(c, at)
	if c.has("remote"):
		_forget(c)
	if c["node"] != null and is_instance_valid(c["node"]):
		c["node"].queue_free()   # bei einer herausgefallenen Bombe der Physikkörper samt Lampe und Licht
	if bool(job["agent"]):
		_stow(person, weapon_id, at)
		return
	_loot(person, weapon_id)
	_sound_path(Config.SFX_WEAPON_TAKE, at, -4.0, 1.0)
	if placer != null and is_instance_valid(placer) and placer.has_method("set_disguised"):
		if c.has("remote"):
			_post("REMOTE EXPLOSIVE TAKEN BY %s" % _side_name(person), COL_ALERT, placer)
		else:
			_post("CHARGE DEFUSED BY %s" % _side_name(person), COL_ALERT, placer)


func _end_job(person, done: bool, text := "") -> void:
	if not _jobs.has(person):
		return
	var job: Dictionary = _jobs[person]
	_jobs.erase(person)
	var c: Dictionary = job["c"]
	if c.get("collector") == person:
		c.erase("collector")
	if job["ring"] != null and is_instance_valid(job["ring"]):
		job["ring"].queue_free()
	if not is_instance_valid(person):
		return
	_restore_arm(person, job)
	# Kampfschritt aus _stalled: nicht geparkt stehen bleiben (sein Alltag, Gefolge, Taktik setzen sonst kein neues Ziel)
	if int(job.get("hop", 0)) != 0 and bool(person.get("parked")) and person.has_method("unpark"):
		person.unpark()
	# Fahrbahn nur für den Auftrag (_start_job): wieder weg – außer bekehrt (Gefolge darf überall hin) oder im Polizeieinsatz
	if bool(job.get("road", false)) and person.persuaded_by == null and person.get("nav_agent") != null \
			and not (police_response != null and is_instance_valid(police_response) and police_response.on_duty(person)):
		person.nav_agent.navigation_layers = int(person.nav_agent.navigation_layers) & ~Config.NAV_LAYER_ROAD
	if not bool(job["agent"]):
		if not done and c.has("decided"):
			# Abgebrochen (Weg versperrt – Passanten laufen nicht auf die Fahrbahn –, Treffer, Spieler ging vor): er gibt diese Bombe
			# auf und hält nur noch Abstand, statt alle NPC_TICK s denselben vergeblichen Gang neu zu beginnen
			(c["decided"] as Dictionary)[person.get_instance_id()] = false
		if bool(job["held"]) and person.has_meta("inspecting"):
			person.remove_meta("inspecting")
		# controlled zurück wie bystanders._end_inspection – außer Missionsfigur (mission_runner führt sie), Bekehrung, Polizeieinsatz
		if not person.has_meta("mission_unit") and not bool(job["ctrl"]) and person.persuaded_by == null \
				and not (police_response != null and is_instance_valid(police_response) and police_response.on_duty(person)):
			person.controlled = false
		if not bool(person.in_combat):
			person.facing_override = false
	elif not done and text != "":
		_post(text, COL_WARN, person)


## Agent: +1 der Waffe. Trägt er die Art schon, nur Munition (kein Platz nötig); sonst ein Feld im Raster (Diablo-Inventar). Passt sie
## nicht: entschärft liegen lassen (lose Drop, beschießbar) und melden.
func _stow(agent, weapon_id: String, at: Vector3) -> void:
	if agent.has_method("ensure_inventory"):
		agent.ensure_inventory()
	var label := Weapons.display_name(weapon_id).to_upper()
	var known: bool = (agent.has_method("carries") and bool(agent.carries(weapon_id))) or String(agent.weapon_name) == weapon_id
	var stowed := false
	if known:
		agent.ammo[weapon_id] = int(agent.ammo.get(weapon_id, WeaponStats.full_ammo(weapon_id))) + 1
		stowed = true
	elif (not agent.has_method("can_take") or bool(agent.can_take(weapon_id))) and bool(agent.add_to_loadout(weapon_id)):
		agent.ammo[weapon_id] = 1
		if String(agent.weapon_name) == "":
			agent.weapon_name = weapon_id   # leere Hand: wie weapon_drops.take
		stowed = true
	if not stowed:
		var drops = _combat.weapon_drops
		if drops != null:
			drops.place(weapon_id, at, 1, false, Vector3.ZERO, false)
		_post(NO_ROOM_TEXT, COL_WARN, agent)
		return
	_combat.ammo_changed.emit(agent, weapon_id, int(agent.ammo.get(weapon_id, 0)))
	_sound_path(Config.SFX_WEAPON_TAKE, agent.global_position, 0.0, 1.0)
	_post("%s %s (+1)" % [label, "RECOVERED" if weapon_id == WEAPON_ID else "DEFUSED"], COL_OK, agent)
	if notoriety != null and is_instance_valid(notoriety):
		notoriety.report_witnessed(agent, PICKUP_NOTORIETY, agent.global_position, "pickup", true)


## NPC: Die Bombe ist jetzt seine Beute – unsichtbar dabei, beim Tod fällt sie heraus (_on_looter_died).
func _loot(person, weapon_id: String) -> void:
	var list: Array = person.get_meta(LOOT_META) if person.has_meta(LOOT_META) else []
	list.append(weapon_id)
	person.set_meta(LOOT_META, list)
	if person.has_signal("died"):
		var on_died := _on_looter_died.bind(person)
		if not person.died.is_connected(on_died):
			person.died.connect(on_died, CONNECT_ONE_SHOT)


## Tod eines Beuteträgers: Die Bomben fallen wie sein Inventar aus der Hand (weapon_drops) – Remote lose und unscharf, High
## Explosive / Ion Mine nach der bestehenden Todes-Regel sofort scharf (combat._on_bomb_spilled).
func _on_looter_died(person) -> void:
	await get_tree().create_timer(LOOT_SPILL_DELAY).timeout
	if not is_instance_valid(person) or not person.has_meta(LOOT_META) or _combat == null:
		return
	var list: Array = person.get_meta(LOOT_META)
	person.remove_meta(LOOT_META)
	var drops = _combat.weapon_drops
	if drops == null:
		return
	var origin: Vector3 = drops._hand_or_feet(person)
	for id in list:
		var drop = drops.place(String(id), origin + Vector3.UP * randf_range(0.0, 0.2), 1, false, drops._spill_impulse(Vector3.ZERO), true)
		if drop != null and drops.bombs.has(drop) and String(id) != WEAPON_ID:
			_combat._on_bomb_spilled(drop, person)


# ==============================================================================
#  NPC: SEHEN, TRAUEN, ZEIT
# ==============================================================================

func _scan_npcs() -> void:
	var crowd = _combat._crowd
	if crowd == null:
		return
	var bombs := _collectibles()
	if bombs.is_empty():
		return
	_rays = 0
	var space := get_world_3d().direct_space_state
	var now := Time.get_ticks_msec()
	var reach_sq := NPC_REACH * NPC_REACH
	for c in bombs:
		var at := _center(c)
		if not c.has("decided"):
			c["decided"] = {}
			c["known"] = {}
			c["avoid"] = {}
			c["warn_ms"] = -100000
		var decided: Dictionary = c["decided"]
		var known: Dictionary = c["known"]
		for p in crowd.awake:
			var q: Vector3 = (p as Node3D).global_position
			var dx := q.x - at.x
			var dz := q.z - at.z
			if dx * dx + dz * dz > reach_sq or absf(q.y - at.y) > NPC_BAND:
				continue
			if not _collector_type(p):
				continue
			var pid: int = p.get_instance_id()
			if decided.has(pid):
				if not bool(decided[pid]):
					_keep_away(p, c, at, now)
				elif _free_bomb(c) and _able_npc(p) and _can_walk(p) and _time_ok(p, c, at):
					# hatte sich getraut, der vorige Sammler ließ ab – bei einer Zeitbombe nur, wenn der Zünder JETZT noch reicht (der Wurf
					# kann Sekunden alt sein, Durchsicht 2026-10-19)
					_start_job(p, c, false)
				continue
			if not _able_npc(p) or not _foreign(p, c):
				continue
			if not known.has(pid):
				if _rays >= NPC_RAYS or not _sees(p, c, at, space):
					continue
			# DER EINE MUT-WURF je Figur und Bombe – nicht jede Sekunde neu, sonst traute sich am Ende doch immer einer
			var dare: bool = randf() < _courage(p, c, at) and _time_ok(p, c, at) and _can_walk(p)
			decided[pid] = dare
			if dare:
				if _free_bomb(c):
					_start_job(p, c, false)
			else:
				_decline(p, c, at, now)


## Kommt diese Figur als Sammler in Frage? Polizei, Miliz, Punks, Kirche, fremde Agenten – oder eine bewaffnete Missionsfigur.
## Keine Agenten, keine Zivilisten.
func _collector_type(p) -> bool:
	if p == null or not is_instance_valid(p) or p.has_method("set_disguised"):
		return false
	if String(p.get("role")) in COLLECTOR_ROLES:
		return true
	return p.has_meta("mission_unit") and String(p.get("weapon_name")) != ""


## Gerade fähig: lebt, steht, frei, bewaffnet, kein Gefolge, keine Panik, kein Gefecht, nicht schon beim Einsammeln.
func _able_npc(p) -> bool:
	if p.is_dead or p.is_down or p.displaced or p.in_vehicle != null or p.persuaded_by != null:
		return false
	if float(p.panic_time) > 0.0 or bool(p.in_combat) or bool(p.get("asleep")) or _jobs.has(p):
		return false
	if p.has_method("is_psycho") and p.is_psycho():
		return false
	if not Vision.armed(p):
		return false
	var npc = _combat.npc_combat
	return npc == null or not npc.is_attacking(p)


## Darf er hinlaufen? Wie beim Nachsehen einer Leiche: keine Posten (hold_still, lookout), keine Trupps und Wachen der Zentralen, kein
## Absuch-Scan; Missionsfiguren ja (über "inspecting"), sonst nur, wer nicht schon gesteuert wird.
func _can_walk(p) -> bool:
	if p.hold_still or p.has_meta("lookout") or p.has_meta("garrison") or p.has_meta("sweep_scanning"):
		return false
	# Missionsfiguren VOR faction_hq prüfen (Probelauf 2026-10-19): mission_runner gibt jeder Missionsfigur faction_hq "MISSION" –
	# mit der alten Reihenfolge sammelte in Missionen nie eine Figur eine Bombe ein
	if p.has_meta("mission_unit"):
		return not p.has_meta("inspecting")
	if p.has_meta("faction_hq"):
		return false
	return not p.controlled


func _free_bomb(c: Dictionary) -> bool:
	var collector = c.get("collector")
	return collector == null or not is_instance_valid(collector) or not _jobs.has(collector)


## Ist es eine FREMDE Bombe? Bomben des Spielers (Agent, Gefolge) sind es für alle außer den Verbündeten der Spielerfraktion; die
## eines lebenden NPC nicht für seine eigene Seite (Fraktion samt Bund, Missionsteam). Herrenlose (Leger tot) für jeden.
func _foreign(p, c: Dictionary) -> bool:
	var placer = c.get("agent")
	if placer == null or not is_instance_valid(placer):
		return true
	if placer == p:
		return false
	if placer.has_method("set_disguised") or placer.get("persuaded_by") != null:
		return not _player_ally(p, Squads.faction_of(placer))   # Bombe des Spielers (auch eines toten Agenten) – Fraktion SEINES Trupps
	if bool(placer.get("is_dead")):
		return true   # herrenlos: der Leger ist tot (beim Tod herausgefallen)
	if p.has_meta("mission_team") and placer.has_meta("mission_team") \
			and String(p.get_meta("mission_team")) == String(placer.get_meta("mission_team")):
		return false
	var mine := String(Config.FACTION_OF_ROLE.get(p.get("role"), ""))
	var theirs := String(Config.FACTION_OF_ROLE.get(placer.get("role"), ""))
	if mine != "" and (mine == theirs or theirs in Config.ALLIED_FACTIONS.get(mine, [])):
		return false
	return true


## Verbündeter der Spielerfraktion (wie target_info.player_ally): als EuroCorp nie.
## side_faction (Multiplayer Stufe 0, 2026-11-17, Regel F): Fraktion des Trupps des Legers (Squads.faction_of); "" = PlayerFaction.current.
func _player_ally(p, side_faction := "") -> bool:
	var side: String = side_faction if side_faction != "" else PlayerFaction.current
	if side == PlayerFaction.EUROCORP:
		return false
	if p.get("persuaded_by") != null or p.has_meta("mission_hostile"):
		return false
	var faction := String(Config.FACTION_OF_ROLE.get(p.get("role"), ""))
	return faction != "" and faction == String(PlayerFaction.ALLIES.get(side, ""))


## SIEHT p die Bombe? Die eine Sehregel (vision.gd: Zeuge möglich, Kegel, Sichtstrahl) mit der Sichtweite des Anbringungsorts – an
## einer Wand, an einem Wagen nur von der Seite, in die das Paket zeigt (VERSTECKT, siehe Kopf). Tickende Zeitbomben hört man nah.
func _sees(p, c: Dictionary, at: Vector3, space: PhysicsDirectSpaceState3D) -> bool:
	if not Vision.can_witness(p):
		return false
	var remote := c.has("remote")
	var feet: Vector3 = (p as Node3D).global_position
	var eye := feet + Vector3.UP * Config.VISION_EYE
	var d := eye.distance_to(at)
	var heard := not remote and d <= HEAR_TIMED
	var reach := float(c.get("see", SEE_WALL)) if remote else SEE_TIMED
	if d > reach and not heard:
		return false
	var n := _normal(c)
	if remote and bool(c.get("facing", false)):
		var face := Vector2(n.x, n.z)
		var to := Vector2(feet.x - at.x, feet.z - at.z)
		if face.length_squared() > 0.0001 and to.length_squared() > 0.0001 \
				and face.normalized().dot(to.normalized()) < FACING_MIN:
			return false   # abgewandte Seite: hinter der Wand, vor dem Wagen statt dahinter
	if not heard and not Vision.in_cone(p, at):
		return false
	_rays += 1
	var query := PhysicsRayQueryParameters3D.create(eye, at + n * 0.1, Config.LAYER_BUILDINGS)
	return space.intersect_ray(query).is_empty()


## Mut (0..1): Grundmut der Seite, Verletzung, Gefecht ringsum, und bei einer fernzündbaren Bombe REMOTE_DARE („zu heikel“).
func _courage(p, c: Dictionary, at: Vector3) -> float:
	var base := float(COURAGE.get(_side_key(p), COURAGE["civil"]))
	var hp := clampf(float(p.health) / maxf(float(p.max_health), 1.0), 0.0, 1.0)
	base *= lerpf(HURT_MIN, 1.0, hp)
	if police_response != null and is_instance_valid(police_response) and police_response.fight_near(at):
		base *= FIGHT_FACTOR
	if c.has("remote"):
		base *= REMOTE_DARE
	return clampf(base, 0.0, 0.95)


## Reicht der Zünder? Weg (geschätzt NPC_PACE) + Arbeit + TIME_MARGIN. Remote hat keinen Zünder – da entscheidet nur der Mut.
func _time_ok(p, c: Dictionary, at: Vector3) -> bool:
	if c.has("remote"):
		return true
	var walk := _flat(at, (p as Node3D).global_position) / NPC_PACE
	return float(c.get("time", 0.0)) > walk + COLLECT_TIMED + TIME_MARGIN


## Traut sich nicht (oder keine Zeit): Kämpfer weichen über die vorhandene Granaten-Flucht aus (combat.grenade_thrown -> npc_tactics,
## je Bombe höchstens alle WARN_AGAIN_MS; Leger null – unit_orders hält das sonst für SEINE gelegte Bombe), alle übrigen gehen auf
## Abstand (_keep_away).
func _decline(p, c: Dictionary, at: Vector3, now: int) -> void:
	if now - int(c.get("warn_ms", -100000)) >= WARN_AGAIN_MS:
		c["warn_ms"] = now
		var fuse := DANGER_S if c.has("remote") else float(c.get("time", 1.0))
		_combat.grenade_thrown.emit(at, float((c["stats"] as Dictionary).get("radius", 6.5)), fuse, null)
	_keep_away(p, c, at, now)


## Nicht direkt daneben stehen bleiben: Wer die Bombe kennt und sich nicht traut, geht aus ihrem Radius (+ AVOID_EXTRA). Nur freie
## Figuren (keine Missionsfigur, kein Posten, nicht im Gefecht – die führen andere), je Figur höchstens alle AVOID_AGAIN_MS.
func _keep_away(p, c: Dictionary, at: Vector3, now: int) -> void:
	if not _able_npc(p) or not _can_walk(p) or p.has_meta("mission_unit"):
		return
	var avoid: Dictionary = c["avoid"]
	var pid: int = p.get_instance_id()
	if now < int(avoid.get(pid, 0)):
		return
	var r := float((c["stats"] as Dictionary).get("radius", 6.5)) + AVOID_EXTRA
	var off: Vector3 = (p as Node3D).global_position - at
	off.y = 0.0
	if off.length() >= r:
		return
	avoid[pid] = now + AVOID_AGAIN_MS
	var away := off.normalized() if off.length() > 0.1 else Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0)).normalized()
	var spot := at + away * (r + 1.5)
	var nav = _combat._navigation
	p.move_to(nav.closest_point(spot) if nav != null else spot)


## Schlüssel für COURAGE (wie npc_tactics._doc_key): Priester eigens, sonst die Fraktion der Rolle, sonst "civil".
static func _side_key(p) -> String:
	var role := String(p.get("role"))
	if role == Config.ROLE_PRIEST:
		return "priest"
	var faction := String(Config.FACTION_OF_ROLE.get(role, ""))
	return faction if COURAGE.has(faction) else "civil"


static func _side_name(p) -> String:
	var faction := String(Config.FACTION_OF_ROLE.get(p.get("role"), ""))
	return String(SIDE_NAMES.get(faction, "GUARDS"))


# ==============================================================================
#  HILFEN
# ==============================================================================

func _armed_bomb(agent):
	if agent == null or not _armed.has(agent):
		return null
	var c = _armed[agent]
	if _combat == null or not _combat._charges.has(c):
		_armed.erase(agent)
		return null
	return c


## Mitte der Bombe: das Paket (Remote) bzw. die Trefferkugel einer Zeitbombe (combat: c["pos"] + CHARGE_HIT_HEIGHT).
func _center(c: Dictionary) -> Vector3:
	if c.has("remote"):
		var root = c.get("node")
		if root != null and is_instance_valid(root):
			return (root as Node3D).global_transform * Vector3(0.0, CENTER_UP, 0.0)
	return (c["pos"] as Vector3) + Vector3.UP * HIT_HEIGHT


## Flächennormale einer haftenden Bombe (Paket +Y); Zeitbomben liegen am Boden.
func _normal(c: Dictionary) -> Vector3:
	if c.has("remote"):
		var root = c.get("node")
		if root != null and is_instance_valid(root):
			return (root as Node3D).global_transform.basis.y.normalized()
	return Vector3.UP


func _spot_xf(spot: Dictionary) -> Transform3D:
	var host = spot.get("host")
	if host != null and is_instance_valid(host) and spot.has("rel"):
		return (host as Node3D).global_transform * (spot["rel"] as Transform3D)
	return spot["xf"]


func _spot_point(spot: Dictionary) -> Vector3:
	return _spot_xf(spot).origin


func _spot_flat(spot: Dictionary) -> bool:
	return _spot_xf(spot).basis.y.normalized().y > FLOOR_NORMAL and not bool(spot.get("roof", false))


func _spot_valid(spot: Dictionary) -> bool:
	var car = spot.get("car")
	if car != null:
		var traffic = _combat._traffic
		return traffic != null and traffic.cars.has(car) and is_instance_valid(car.node)
	var host = spot.get("host")
	if host != null and not is_instance_valid(host):
		return false
	var prop = spot.get("prop")
	return prop == null or not bool(prop.destroyed)


## Standpunkt zum Anheften: vor der Wand/Wagenseite, neben dem Wagen (Dach), am Boden der Punkt selbst – eingerastet auf die
## Navigation (bzw. die Etage, auf der er steht).
func _stand_point(spot: Dictionary, at: Vector3, agent) -> Vector3:
	var n := _spot_xf(spot).basis.y.normalized()
	var stand := at
	if bool(spot.get("roof", false)) and spot.get("car") != null:
		stand = _car_side_stand(spot["car"], at)
	elif n.y <= FLOOR_NORMAL:
		var out := Vector3(n.x, 0.0, n.z)
		stand = at + (out.normalized() if out.length_squared() > 0.0001 else Vector3.FORWARD) * STAND_OFF
	return _nav_point(agent, stand)


## Standpunkt zum Einsammeln einer Bombe (Remote: vor ihrer Fläche bzw. neben dem Wagen; Zeitbombe: der Punkt selbst).
func _stand_point_of(c: Dictionary, at: Vector3, person) -> Vector3:
	var n := _normal(c)
	var stand := at
	if n.y <= FLOOR_NORMAL:
		var out := Vector3(n.x, 0.0, n.z)
		stand = at + (out.normalized() if out.length_squared() > 0.0001 else Vector3.FORWARD) * STAND_OFF
	elif _on_car_roof(c):
		stand = _car_side_stand(c["car"], at)
	return _nav_point(person, stand)


## Haftet sie auf dem Dach eines Wagens? (Dann wird von der Seite aus gearbeitet.)
func _on_car_roof(c: Dictionary) -> bool:
	return c.has("remote") and c.get("car") != null and String(c.get("mount", "")) == "car" and _normal(c).y > FLOOR_NORMAL


## Neben dem Wagen auf Höhe des Punkts (Dach): quer hinaus, STAND_OFF neben der Karosserie.
func _car_side_stand(car, at: Vector3) -> Vector3:
	var center: Vector3 = (car.node as Node3D).global_position
	var forward: Vector3 = car.heading
	forward.y = 0.0
	forward = forward.normalized() if forward.length_squared() > 0.0001 else Vector3.FORWARD
	var side := forward.cross(Vector3.UP).normalized()
	var lx := (at - center).dot(side)
	return at + side * _sign(lx) * (float(car.half_width) - absf(lx) + STAND_OFF)


## Wie weapon_drops._walk_target: Steht er in einem Obergeschoss und liegt der Punkt auf seiner Etage, genau dorthin (seine Etagenkarte
## rastet selbst ein); sonst der nächste Punkt der Stadt-Navigation.
func _nav_point(person, p: Vector3) -> Vector3:
	var inside = Walker.interiors
	if inside != null and is_instance_valid(inside) and int(inside.floor_of(person)) > 0 \
			and absf(p.y - (person as Node3D).global_position.y) < 1.5:
		return p
	var nav = _combat._navigation
	return nav.closest_point(p) if nav != null else p


## Blick zum Punkt (combat setzt facing_override je Bild nur für Agenten mit gezogener Waffe – dieser Knoten läuft danach).
func _face(person, at: Vector3) -> void:
	person.facing_override = true
	person.face_point = at
	if person.has_method("set_disguised"):
		person.aim_pitch = _combat._aim_pitch(person, at) if person.weapon_drawn else 0.0


## Hocke festhalten: place_down nicht unter SQUAT_HOLD sinken lassen (Hand bleibt am Boden). Ist sie schon vorbei (Panik), nicht neu.
static func _hold_squat(person) -> void:
	if float(person.place_down) > 0.0 and float(person.place_down) < SQUAT_HOLD:
		person.place_down = SQUAT_HOLD


## Arm heben (Hand an der Wand / am Wagen): je höher der Punkt, desto höher der Arm. Alte Werte in store["arm"].
static func _raise_arm(person, store: Dictionary, dy: float) -> void:
	store["arm"] = [float(person.right_arm_pose), float(person.right_elbow_pose)]
	var pose := clampf(ARM_POSE + (dy - 1.2) * 0.6, 0.7, 1.6)
	person.right_arm_pose = pose
	person.right_elbow_pose = ARM_ELBOW
	store["arm_set"] = pose


## Arm zurück – nur, wenn niemand ihn inzwischen anders gestellt hat (Waffenwechsel: WeaponModel.mount).
static func _restore_arm(person, store: Dictionary) -> void:
	var arm: Array = store.get("arm", [])
	if arm.size() == 2 and is_equal_approx(float(person.right_arm_pose), float(store.get("arm_set", -9.0))):
		person.right_arm_pose = arm[0]
		person.right_elbow_pose = arm[1]
	store["arm"] = []


## Ausrichtung auf der Fläche: +Y = Normale, +X möglichst entlang hint (Wand: waagerecht, Wagen: Längsachse).
static func _surface_basis(normal: Vector3, hint: Vector3) -> Basis:
	var y := normal.normalized()
	var x := hint - y * hint.dot(y)
	if x.length_squared() < 0.0001:
		x = Vector3.RIGHT - y * y.x
		if x.length_squared() < 0.0001:
			x = Vector3.FORWARD - y * y.z
	x = x.normalized()
	return Basis(x, y, x.cross(y))


static func _sign(value: float) -> float:
	return 1.0 if value >= 0.0 else -1.0


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


# ==============================================================================
#  RINGE (Maus, Fortschritt)
# ==============================================================================

func _ring_node(mesh: ImmediateMesh) -> MeshInstance3D:
	var ring := MeshInstance3D.new()
	ring.mesh = mesh
	ring.material_override = _ring_mat
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.top_level = true
	add_child(ring)
	ring.global_transform = Transform3D.IDENTITY
	return ring


## Ring über der Bombe unter der Maus (hover_at im selben oder letzten Bild), solange sie niemand einsammelt.
func _update_hover() -> void:
	if _prewarming:
		return
	var wanted: bool = _hover != null and Engine.get_process_frames() - _hover_frame <= 1 and _combat._charges.has(_hover) \
		and _free_bomb(_hover)
	if not wanted:
		if _hover_ring.visible:
			_hover_ring.visible = false
			_hover_mesh.clear_surfaces()
		return
	_hover_ring.visible = true
	_draw_ring(_hover_mesh, _center(_hover), _normal(_hover), 1.0, COL_HOVER, Color(0, 0, 0, 0))


## Ring um center in der Ebene der Normale: dünne Spur (track, ganz) und darüber der Fortschritt (frac 0..1, color).
## Weltkoordinaten (Knoten top_level auf IDENTITY). Vertex-Farben bleiben unter 1 (ImmediateMesh beschneidet sie, cerberus-iff).
func _draw_ring(mesh: ImmediateMesh, center: Vector3, normal: Vector3, frac: float, color: Color, track: Color) -> void:
	mesh.clear_surfaces()
	var n := normal.normalized() if normal.length_squared() > 0.0001 else Vector3.UP
	var a := n.cross(Vector3.UP if absf(n.y) < 0.9 else Vector3.RIGHT).normalized()
	var b := n.cross(a)
	var c := center + n * 0.02
	if track.a > 0.0:
		_ring_strip(mesh, c, a, b, 1.0, RING_RADIUS, RING_WIDTH * 0.6, track)
	if frac > 0.0:
		_ring_strip(mesh, c, a, b, frac, RING_RADIUS, RING_WIDTH, color)


static func _ring_strip(mesh: ImmediateMesh, c: Vector3, a: Vector3, b: Vector3, frac: float, radius: float, width: float,
		color: Color) -> void:
	var steps := maxi(3, ceili(RING_STEPS * frac))
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in steps + 1:
		var t := -PI * 0.5 + TAU * frac * float(i) / float(steps)
		var dir := a * cos(t) + b * sin(t)
		mesh.surface_set_color(color)
		mesh.surface_add_vertex(c + dir * (radius - width * 0.5))
		mesh.surface_set_color(color)
		mesh.surface_add_vertex(c + dir * (radius + width * 0.5))
	mesh.surface_end()


# ==============================================================================
#  TON, MELDUNG
# ==============================================================================

func _sound_path(path: String, pos: Vector3, volume_db: float, pitch: float) -> void:
	var sfx = _combat._sfx if _combat != null else null
	if sfx != null:
		sfx.play_file_at(path, pos, 0.04, volume_db, pitch)


## subject (Multiplayer Stufe 3, 2026-11-18): Agent, dessen Besitzer die Meldung bekommt (notoriety_banner.post_for); null = lokal.
func _post(text: String, color: Color, subject = null) -> void:
	var banner = _combat.banner if _combat != null else null
	if banner != null:
		if subject != null and banner.has_method("post_for"):
			banner.post_for(subject, text, color)
		else:
			banner.post(text, color)



# ==============================================================================
#  MULTIPLAYER STUFE 3b (2026-11-18): FERNBOMBEN ÜBER NETZ
# ==============================================================================
## Host (net_bus = EventHost): BOMB_PLACE beim Anheften (_create_bomb) – Lage und Drehung RELATIV zum Träger (Wagen: car.node, Prop:
## sein Körper bzw. Knoten), sonst in Welt; CHARGE_GONE in _forget (Grund "net_why": 0 gezündet, 1 eingesammelt, sonst 3 verloren)
## und für eingesammelte HE/Ion in _finish_job. Fällt eine Bombe herunter (_orphan), wird sie eine lose Waffe (weapon_drops, offen für
## Stufe 4) – darum KEIN zweites BOMB_PLACE (Abweichung vom Vertrag): Beim Mitspieler bliebe sonst nach dem Aufheben ein Paket liegen.
## Mitspieler (net_puppet, _process DISABLED): nur das Bild (_net_bombs) – am Träger der PUPPE über RemoteTransform3D, LED-Takt in
## puppet_step (vom ReplicationClient je Bild). Fehlt der Träger noch, wartet das Bild unsichtbar und hängt sich an, sobald er da ist.

const NET_HOST_FIXED := 0     # Träger-Art in BOMB_PLACE: fest (Welt)
const NET_HOST_CAR := 1       # Wagen (Car-ID)
const NET_HOST_PROP := 2      # Prop (Aufbau-ID)
const NET_RETRY := 0.5        # Mitspieler: so oft sucht ein Bild ohne Träger ihn erneut

var net_bus = null
var net_puppet := false
var _net_bombs := {}          # Mitspieler: Bomben-ID -> {"root", "rt", "led", "light", "clock", "lit", ["want", "retry"]}


## Host: BOMB_PLACE einer eben angehefteten (bzw. im Startpaket: haftenden) Bombe.
func _net_place(c: Dictionary) -> void:
	var root = c.get("node")
	if root == null or not is_instance_valid(root):
		return
	var xf: Transform3D = (root as Node3D).global_transform
	var kind := NET_HOST_FIXED
	var host_id := 0
	var host = c.get("host")
	var mount := String(c.get("mount", "static"))
	if host != null and is_instance_valid(host) and host is Node3D:
		if mount == "car" and c.get("car") != null and NetIds.of(c["car"]) != 0:
			kind = NET_HOST_CAR
			host_id = NetIds.of(c["car"])
		elif mount == "dynamic" and c.get("prop") != null and NetIds.of(c["prop"]) != 0:
			kind = NET_HOST_PROP
			host_id = NetIds.of(c["prop"])
	if kind != NET_HOST_FIXED:
		xf = (host as Node3D).global_transform.affine_inverse() * xf
	var n := xf.basis.y.normalized()
	var placer = c.get("agent")
	if placer != null and not is_instance_valid(placer):
		placer = null
	net_bus.call("bomb_place", NetIds.of(c), placer, kind, host_id, xf.origin, n, _net_spin(xf.basis, n))


## Host: eingesammelt (_finish_job) – Remote bekommt den Grund für _forget, HE/Ion melden sich hier (scharfe Fundbomben nicht: für
## sie gab es kein CHARGE_PLACE).
func _net_collected(c: Dictionary, at: Vector3) -> void:
	if c.has("remote"):
		c["net_why"] = 1
	elif not c.has("body"):
		net_bus.call("charge_gone", NetIds.of(c), 1, at)


## Host, Startpaket (FORMAT ruft es einmal bei GO): BOMB_PLACE aller haftenden Bomben.
func net_snapshot_start() -> void:
	if net_bus == null:
		return
	for c: Dictionary in _bombs:
		_net_place(c)


## Bezugsrichtung auf der Fläche (senkrecht zur Normalen), auf beiden Rechnern aus der Normalen allein.
static func _net_ref(n: Vector3) -> Vector3:
	var r := n.cross(Vector3.FORWARD) if absf(n.z) < 0.9 else n.cross(Vector3.RIGHT)
	return r.normalized() if r.length_squared() > 0.000001 else Vector3.RIGHT


## Drehung des Pakets um seine Normale (rad, 0..TAU) gegen _net_ref.
static func _net_spin(basis: Basis, n: Vector3) -> float:
	var x := basis.x - n * basis.x.dot(n)
	if x.length_squared() < 0.000001:
		return 0.0
	x = x.normalized()
	var r := _net_ref(n)
	return fposmod(atan2(n.dot(r.cross(x)), r.dot(x)), TAU)


## Basis aus Normale und Drehung (wie _surface_basis: x, y = Normale, z = x × y).
static func _net_basis(n: Vector3, spin: float) -> Basis:
	var y := n.normalized() if n.length_squared() > 0.0001 else Vector3.UP
	var x := _net_ref(y).rotated(y, spin)
	return Basis(x, y, x.cross(y))


## MITSPIELER: haftende Bombe (BOMB_PLACE). d: id, placer, host_kind, host (Car/Prop oder ID), pos, normal, spin.
func net_place(d: Dictionary) -> void:
	var id := int(d.get("id", 0))
	if id == 0 or _combat == null:
		return
	net_gone(id)   # dieselbe ID noch einmal: ersetzen
	var parts := _build_model()
	var root: Node3D = parts["root"]
	add_child(root)
	var pos: Vector3 = d.get("pos", Vector3.ZERO)
	var normal: Vector3 = d.get("normal", Vector3.UP)
	var local := Transform3D(_net_basis(normal, float(d.get("spin", 0.0))), pos)
	var e := {"root": root, "rt": null, "led": parts["led"], "light": parts["light"], "clock": randf() * LED_PERIOD, "lit": false}
	var placer = d.get("placer")   # Versus 0.9 (E1) (2026-11-22): Besitzer für vs_points (Remote eines Feindes blinkt)
	if placer is int:
		placer = NetIds.find(int(placer))
	e["player"] = Squads.player_of(placer) if placer != null and is_instance_valid(placer) else 0
	var kind := int(d.get("host_kind", NET_HOST_FIXED))
	if kind == NET_HOST_FIXED:
		root.global_transform = local
	else:
		var host = d.get("host")
		var host_id := int(host) if typeof(host) == TYPE_INT else NetIds.of(host)
		e["want"] = [kind, host_id, local]
		e["retry"] = 0.0
		if not _net_attach(e):
			root.visible = false   # Träger (noch) unbekannt: nicht irgendwo in der Welt zeigen
	_net_bombs[id] = e


## Bild an den Träger der Puppe hängen (RemoteTransform3D wie _create_bomb). false = Träger (noch) nicht da.
func _net_attach(e: Dictionary) -> bool:
	var want: Array = e["want"]
	var obj = NetIds.find(int(want[1])) if int(want[1]) != 0 else null
	if obj == null or not is_instance_valid(obj):
		return false
	var node = obj.get("node")
	if int(want[0]) == NET_HOST_PROP:
		var body = obj.get("body")
		if body != null and is_instance_valid(body):
			node = body
	if node == null or not is_instance_valid(node) or not (node is Node3D) or not (node as Node3D).is_inside_tree():
		return false
	var root: Node3D = e["root"]
	var rt := RemoteTransform3D.new()
	rt.name = "RemoteBombLink"
	rt.update_scale = false
	(node as Node3D).add_child(rt)
	rt.transform = want[2]
	root.global_transform = rt.global_transform.orthonormalized()
	rt.remote_path = rt.get_path_to(root)
	e["rt"] = rt
	e.erase("want")
	root.visible = true
	return true


## MITSPIELER: Bombe weg (CHARGE_GONE). true = die ID war hier bekannt. Die Explosion kommt als EXPLODE.
func net_gone(id) -> bool:
	var key := int(id)
	if not _net_bombs.has(key):
		return false
	var e: Dictionary = _net_bombs[key]
	_net_bombs.erase(key)
	for k: String in ["rt", "root"]:
		var node = e.get(k)
		if node != null and is_instance_valid(node):
			(node as Node).queue_free()
	return true


## MITSPIELER, je Bild (ReplicationClient): LED-Takt wie der Bildteil von _update_bombs; Bilder ohne Träger suchen ihn alle NET_RETRY s.
func puppet_step(delta: float) -> void:
	if _net_bombs.is_empty():
		return
	for id in _net_bombs.keys():
		var e: Dictionary = _net_bombs[id]
		var root = e["root"]
		if root == null or not is_instance_valid(root):
			net_gone(int(id))
			continue
		if e.has("want"):
			e["retry"] = float(e["retry"]) - delta
			if float(e["retry"]) <= 0.0:
				e["retry"] = NET_RETRY
				_net_attach(e)
		e["clock"] = float(e["clock"]) + delta
		var on: bool = fmod(float(e["clock"]), LED_PERIOD) < LED_ON
		if on != bool(e["lit"]):
			e["lit"] = on
			(e["led"] as StandardMaterial3D).emission_energy_multiplier = LED_PEAK if on else LED_IDLE
			var light: OmniLight3D = e["light"]
			light.visible = on
			light.light_energy = LIGHT_ENERGY if on else 0.0


# ==============================================================================
#  VERSUS 0.9 (E1) (2026-11-22): ZÜNDERRINGE DER REMOTE EXPLOSIVE – EIN REGELWERK (E-R) (2026-11-23): in jedem Spiel
# ==============================================================================
## combat.vs_fuse_points (BEIDE Rollen): je haftender, scharfer Remote {"pos", "player", "kind": "remote", "id"}. Host/Einzelspieler: aus
## _bombs, ohne die, die für den Spieler dieses Rechners im Nebel liegen (combat_rules.is_object_fogged, A5 – ohne Seiten-Nebel nie).
## Mitspieler: die Puppen-Bomben (_net_bombs) – sie kommen ohnehin erst bei Sicht an (N4); unsichtbare (Träger noch unbekannt) nicht.
func vs_points(out: Array) -> void:
	if net_puppet:
		for id in _net_bombs.keys():
			var e: Dictionary = _net_bombs[id]
			var root = e.get("root")
			if root == null or not is_instance_valid(root) or not (root as Node3D).visible:
				continue
			out.append({"pos": (root as Node3D).global_position, "player": int(e.get("player", 0)), "kind": "remote", "id": int(id)})
		return
	for c: Dictionary in _bombs:
		var id := NetIds.of(c)
		if combat_rules != null and id != 0 and combat_rules.is_object_fogged(id):
			continue
		var placer = c.get("agent")
		out.append({"pos": _center(c), "player": Squads.player_of(placer) if is_instance_valid(placer) else 0, "kind": "remote", "id": id})
