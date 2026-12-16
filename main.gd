extends Node3D
## main.gd – Einstiegspunkt des Syndicate-Wars-Prototyps (Godot 4.7).
## Hängt am leeren Node3D der Main-Szene, setzt alle Teile zusammen und verarbeitet die Eingabe.
##
## Projektstruktur (alles per Code, kein Szenen-Editor nötig):
##   scripts/config.gd          Alle Stellschrauben (Größen, Farben, Kamera, Look, Layer, Rollen)
##   scripts/util/              MeshFactory, MaterialLibrary, ProceduralTextures, BuildContext
##   scripts/render/            Pixel-Viewport, Umriss-/Dither-Post-Process, Röntgen-/Sichtkegel-Ansicht
##   scripts/world/             Umgebung, Navigation, Stadt, Gebäude, Straßenraum
##   scripts/effects/           Licht-Animation, Regen, Dampf, fliegende Autos, Space-Shuttle (dropship.gd)
##   scripts/vehicles/          Autos (Karosserie-Generator) und Straßenverkehr
##   scripts/combat/            Kampfsystem: Waffenwerte, Schießen (Rechtsklick), Effekte
##   scripts/characters/        Figuren-Aufbau, Laufen (Walker), Agenten + Squad, Passanten, Spawner
##   scripts/camera/            Taktik-Kamera
##   scripts/ui/                HUD mit Agenten-Leiste, Zielmarkierung
##   scripts/audio/             Hintergrundmusik + Soundeffekte (Dateien in audio/music/, audio/sfx/)
##   shaders/                   Umriss/Dither, Holo-Tafel

const Config = preload("res://scripts/config.gd")
const Weapons = preload("res://scripts/data/weapons.gd")   # Reihenfolge für die Schnellwahl (Strg+1 … Strg+0)
const WeaponStats = preload("res://scripts/combat/weapon_stats.gd")   # Versus 0.9 (E1): voller Vorrat (Munitionsdeckel)
const BuildContext = preload("res://scripts/util/build_context.gd")
const MaterialLibrary = preload("res://scripts/util/material_library.gd")
const MeshFactory = preload("res://scripts/util/mesh_factory.gd")
const PixelViewport = preload("res://scripts/render/pixel_viewport.gd")
const OutlinePostProcess = preload("res://scripts/render/outline_post_process.gd")
const PipelineWarmup = preload("res://scripts/render/pipeline_warmup.gd")   # Ruckler 2026-11-15: Proben hinter dem Ladeschirm
const WorldEnvironmentBuilder = preload("res://scripts/world/world_environment_builder.gd")
const CityBuilder = preload("res://scripts/world/city_builder.gd")
const Destruction = preload("res://scripts/combat/destruction.gd")
const Gore = preload("res://scripts/combat/gore.gd")
const CityNavigation = preload("res://scripts/world/city_navigation.gd")
const LevelOfDetail = preload("res://scripts/world/level_of_detail.gd")
const LightCuller = preload("res://scripts/world/light_culler.gd")
const Activity = preload("res://scripts/world/activity_manager.gd")
const Districts = preload("res://scripts/data/districts.gd")
const Water = preload("res://scripts/effects/water.gd")
const ContactShadows = preload("res://scripts/effects/contact_shadows.gd")
const LightAnimator = preload("res://scripts/effects/light_animator.gd")
const Rain = preload("res://scripts/effects/rain.gd")
const DustMotes = preload("res://scripts/effects/dust_motes.gd")
const FlyingTraffic = preload("res://scripts/effects/flying_traffic.gd")
const FreeformSkyTraffic = preload("res://scripts/effects/freeform_sky_traffic.gd")
const Pigeons = preload("res://scripts/effects/pigeons.gd")
const AmbientSounds = preload("res://scripts/audio/ambient_sounds.gd")
const StreetScenes = preload("res://scripts/characters/street_scenes.gd")
const Searchlights = preload("res://scripts/effects/searchlights.gd")
const LaserSight = preload("res://scripts/effects/laser_sight.gd")
const FireDirector = preload("res://scripts/effects/fire_director.gd")
const Weather = preload("res://scripts/effects/weather.gd")
const HumanoidBuilder = preload("res://scripts/characters/humanoid_builder.gd")
## PAKET BTS (2026-11-24), ONSLAUGHT-Nacharbeit M3: nur für _ons_prewarm_figures (beide lädt crowd_spawner/walker ohnehin)
const FigureSkin = preload("res://scripts/characters/figure_skin.gd")
const WeaponModel = preload("res://scripts/characters/weapon_model.gd")
const Squad = preload("res://scripts/characters/squad.gd")
const Walker = preload("res://scripts/characters/walker.gd")
const CrowdSpawner = preload("res://scripts/characters/crowd_spawner.gd")
const Bystanders = preload("res://scripts/characters/bystanders.gd")
const SweepScans = preload("res://scripts/characters/sweep_scans.gd")
const StreetCrime = preload("res://scripts/characters/street_crime.gd")
const AgentScanner = preload("res://scripts/characters/agent_scanner.gd")
const PolicePatrol = preload("res://scripts/characters/police_patrol.gd")
const PoliceDrones = preload("res://scripts/characters/police_drones.gd")
const Spiders = preload("res://scripts/characters/spiders.gd")
const PoliceResponse = preload("res://scripts/characters/police_response.gd")
const Traffic = preload("res://scripts/vehicles/traffic.gd")
const VehicleSound = preload("res://scripts/vehicles/vehicle_sound.gd")
const VehicleControl = preload("res://scripts/vehicles/vehicle_control.gd")
const SkyCars = preload("res://scripts/vehicles/sky_cars.gd")
const ElevatorControl = preload("res://scripts/world/elevator_control.gd")
const BuildingInteriors = preload("res://scripts/world/building_interiors.gd")
const CameraRig = preload("res://scripts/camera/camera_rig.gd")
const LookDirector = preload("res://scripts/render/look_director.gd")
const Hud = preload("res://scripts/ui/hud.gd")
const IntroScreen = preload("res://scripts/ui/intro_screen.gd")
const TargetMarker = preload("res://scripts/ui/target_marker.gd")
const AgentPaths = preload("res://scripts/ui/agent_paths.gd")
const VisionCones = preload("res://scripts/ui/vision_cones.gd")
const MusicPlayer = preload("res://scripts/audio/music_player.gd")
const SoundEffects = preload("res://scripts/audio/sound_effects.gd")
const VisionModes = preload("res://scripts/render/vision_modes.gd")
const Combat = preload("res://scripts/combat/combat.gd")
const Notoriety = preload("res://scripts/combat/notoriety.gd")
const NpcCombat = preload("res://scripts/combat/npc_combat.gd")
const WantedPosters = preload("res://scripts/ui/wanted_posters.gd")
const FactionSquads = preload("res://scripts/characters/faction_squads.gd")
const Lookouts = preload("res://scripts/characters/lookouts.gd")
const Dropships = preload("res://scripts/effects/dropship.gd")
const WeaponDrops = preload("res://scripts/combat/weapon_drops.gd")
const FollowOrders = preload("res://scripts/characters/follow_orders.gd")
const Followers = preload("res://scripts/characters/followers.gd")
const PersuadeOrders = preload("res://scripts/characters/persuade_orders.gd")
const CloneOrders = preload("res://scripts/characters/clone_orders.gd")
const DissolveOrders = preload("res://scripts/characters/dissolve_orders.gd")
## Leichen wegschaffen: greifen (Linksklick), hinterherziehen, werfen (Rechtsklick), im Wasser versenken
const CorpseHaul = preload("res://scripts/combat/corpse_haul.gd")
const DissolveFx = preload("res://scripts/effects/dissolve_fx.gd")
const CloneFx = preload("res://scripts/effects/clone_fx.gd")
const ConversionFx = preload("res://scripts/effects/conversion_fx.gd")
const GarbageTrucks = preload("res://scripts/vehicles/garbage_truck.gd")
const FloorLife = preload("res://scripts/world/floor_life.gd")
const Session = preload("res://scripts/mission/session.gd")
const MissionData = preload("res://scripts/mission/mission_data.gd")
const CitySize = preload("res://scripts/world/city_size.gd")
const MissionRunner = preload("res://scripts/mission/mission_runner.gd")
const FreeRoamGoal = preload("res://scripts/mission/free_roam_goal.gd")
const MissionHud = preload("res://scripts/mission/mission_hud.gd")
const MainMenu = preload("res://scripts/ui/main_menu.gd")
## Vorhang zwischen den Szenen: Der Aufbau wartet, bis er gehoben ist (_await_screen_up)
const TransitionCurtain = preload("res://scripts/ui/transition_curtain.gd")
## Spielerfraktion des laufenden Spiels (statisch, vor dem Stadtbau gesetzt) und Spielerprofile (Editor-Test: kein Einfluss)
const PlayerFaction = preload("res://scripts/data/player_faction.gd")
const Profiles = preload("res://scripts/mission/profiles.gd")
## Freie Karte (city.base = "freeform", Missionseditor): Register der Freiform-Module ohne harte preload-Bindung
const FreeformRuntime = preload("res://scripts/world/freeform/freeform_runtime.gd")
## Ort der Mission auf der Weltkugel des Ladeschirms (Aufdecken: von der Kugel in die Stadt, _reveal_context)
const WorldCities = preload("res://scripts/data/world_cities.gd")
## Untergrund-Ansicht (Plan „Keller, Kellereingänge, Tunnel und Brücken“, 2026-10-19): schneidet den Boden über gezeigten
## Kellern auf; is_cut fragt der Zielstrahl (combat) und die Waffenablage (weapon_drops)
const UndergroundView = preload("res://scripts/world/underground/underground_view.gd")
## MULTIPLAYER STUFE 0 (2026-11-17): Netz-IDs, Trupp-Register, Befehlsweg und die Ausführer der Welt-Verben (Linksklick, Tasten,
## Fahrzeuge, Aufzug, Keller, Aufheben). Jede Handlung des lokalen Spielers (Spieler 1) läuft als Befehlsobjekt über Commands.
const NetIds = preload("res://scripts/net/net_ids.gd")
const Squads = preload("res://scripts/net/squads.gd")
const Command = preload("res://scripts/net/command.gd")
const Commands = preload("res://scripts/net/commands.gd")
const VerbsWorld = preload("res://scripts/net/verbs_world.gd")
## EIN REGELWERK (E-R) (2026-11-23): Spielmodus (Zugang/Ablauf) – modes.gd ist das EINE Verzeichnis dessen, was sich zwischen Kampagne, Free Roam und
## ELIMINATION unterscheidet (game_mode, VERTRAG 2.5). preload erlaubt und gewollt (VERTRAG 1).
const Modes = preload("res://scripts/data/modes.gd")
## Ausführer der Agenten-Verben (Kachel/Inventar, Bautrupp T3) – nur wenn es die Datei gibt (load, kein preload)
const VERBS_AGENT_PATH := "res://scripts/net/verbs_agent.gd"
## MULTIPLAYER STUFE 1 (2026-11-17): Verbindung und Lobby. Die Netz-Sitzung ist der Knoten /root/NetSession (net_session.gd,
## kein Autoload); hier wird sie NUR per load() und untypisiert angefasst – ohne Sitzung wird das Skript nie geladen, der
## Einzelspieler läuft wörtlich wie vorher. Auftrag "net" (Menüwahl der Lobby oder Session.play_net): _enter_net_game liest
## START, der Aufbau legt die Trupps ALLER Spieler an (_spawn_net_squads), stellt sie auf die Startplätze (_place_net_squads)
## und wartet nach dem Aufdecken an der Bereit-Schranke (_net_barrier), bis der Host GO gibt – erst dann Eingabe frei und
## Feuerpause aufgehoben, auf allen Rechnern zugleich.
const NET_SESSION_PATH := "res://scripts/net/net_session.gd"
const NET_HUD_PATH := "res://scripts/ui/net_hud.gd"
const NET_NODE_NAME := "NetSession"              # Spiegel von net_session.NODE_NAME
const NET_TXT_LOST := "CONNECTION LOST"          # Spiegel von net_session.TXT_LOST
## Startplätze (VERTRAG 1.5, ohne Stadtwürfel): COOP = Startplatz des Free Roam + Versatz je Spieler (Spieler 1 wörtlich wie
## im Einzelspieler); VERSUS = Kreuzung in der Ecke je Spieler (Vorzeichen x/z) + Lage des Platzes zur Mitte der Startplätze
const NET_COOP_OFFSETS := [Vector3(0.0, 0.0, 0.0), Vector3(3.2, 0.0, 0.0), Vector3(-3.2, 0.0, 0.0), Vector3(0.0, 0.0, 3.2)]
const NET_VERSUS_SIGNS := [Vector2(-1.0, -1.0), Vector2(1.0, 1.0), Vector2(1.0, -1.0), Vector2(-1.0, 1.0)]
## MULTIPLAYER STUFE 2 (2026-11-18): Abgleich-Kern (VERTRAG mp2). Der Host rechnet alles Bewegliche und schickt Schnappschüsse; der
## Mitspieler säubert bei GO seine im Spiel entstandenen Figuren/Wagen, schaltet die Systeme aus, die Figuren und Wagen erzeugen,
## bewegen oder entscheiden (NET_CLIENT_OFF), und zeigt alles als Puppen. Die Replikatoren werden NUR im Mehrspieler geladen.
const REPLICATION_HOST_PATH := "res://scripts/net/replication_host.gd"
const REPLICATION_CLIENT_PATH := "res://scripts/net/replication_client.gd"
## Felder von main, die beim Mitspieler ab GO PROCESS_MODE_DISABLED werden (VERTRAG 3.4, mit Grund in _net_client_world).
## crowd, traffic, sky_cars, mission_runner/free_goal und combat.stance haben eigene Wege (siehe dort).
const NET_CLIENT_OFF := ["activity", "garbage_trucks", "police", "police_response", "police_crews", "police_drones", "spiders",
	"dropships", "notoriety", "npc_combat", "faction_squads", "lookouts", "followers", "power_repair", "bystanders", "sweep_scans",
	"street_crime", "breaks", "break_roles", "city_life", "street_scenes", "floor_life"]
## ... und zusätzlich unsichtbar: Drohnen, Spinnen und Shuttles fehlten beim Mitspieler bis Stufe 3 (sonst hingen sie still in der
## Luft). Multiplayer Stufe 3b (2026-11-18): leer – sie sind jetzt Puppen (OBJ-Abschnitt, puppet_step vom ReplicationClient).
const NET_CLIENT_HIDE := []
## Multiplayer Stufe 3b (2026-11-18): Felder von combat, die beim Mitspieler ab GO zusätzlich PROCESS_MODE_DISABLED werden
## (Bild über puppet_step vom ReplicationClient); combat.domes/bubbles laufen weiter (reines Bild/Altern, Entstehen per Ereignis)
const NET_CLIENT_OFF_COMBAT := ["sentries", "holes", "razor", "remote_bombs"]
const NET_POWER_GRID_PATH := "res://scripts/world/power_grid.gd"
## MULTIPLAYER STUFE 4 (2026-11-18): Kassen je Spieler (NetWallets, PROFIL) und Versus-Partie (MatchVersus, VERSUS) – nur bei GO per
## load(), nie preload (im Einzelspieler lädt keins davon). Rückkehr in die Lobby über Session.main_menu {"open": "lobby"}.
const NET_WALLETS_PATH := "res://scripts/net/net_wallets.gd"
const MATCH_VERSUS_PATH := "res://scripts/net/match_versus.gd"
## ONSLAUGHT (2026-11-24), Vertrag scratchpad onslaught/VERTRAG.md 9 (a)/(e): Partie-Knoten des Wellenmodus (MatchOnslaught, per load()
## bei GO, beide Rollen – im Einzelspieler und in jedem anderen Modus lädt er nie) und der Sperrtext der gesperrten Verben dort
const MATCH_ONSLAUGHT_PATH := "res://scripts/net/match_onslaught.gd"
const TXT_DENIED_ONSLAUGHT := "NOT IN ONSLAUGHT"
const NET_ST_LOBBY := 3                          # Spiegel von net_session.ST_LOBBY
const NET_KIND_FREE := "free"                    # Spiegel von net_session.KIND_FREE
const NET_KIND_MISSION := "mission"              # Spiegel von net_session.KIND_MISSION
## VERSUS 0.9 (E1) (2026-11-22, Vertrag scratchpad e1/VERTRAG.md A1, A4, A14, A19, A22, 6.1–6.3): Versus-Karten (kind "mp", TYCHO
## DUEL), die Laufzeitknoten der Versus-Partie (Reihenfolge A1 in _net_make_match_nodes) und die Stellschrauben. ALLES davon nur per
## load() und nur im Versus-Zweig – nie preload: im Einzelspieler und im Koop lädt keins dieser Skripte (Invariante E1).
## EIN REGELWERK (E-R) (2026-11-23): Die Invariante gilt nur noch für MatchVersus, MatchLog, mp_tuning und mp_layer. Die Regelknoten des GANZEN
## Spiels – CombatRules (combat_rules.gd, rechnet die Regeln; nicht beim Mitspieler) und CombatMarks (combat_marks.gd, Warnungen
## und Rückblick im Bild, beide Rollen) – entstehen in JEDEM Spiel am Ende von _build_world (per load(), _make_rules_node). Statt
## VERSUS_COMBAT_PATH, VERSUS_MARKS_PATH, VERSUS_RULES_PATH; der J/H-Text ist Modes.TXT_CREDITS.
const NET_KIND_MP := "mp"                        # Spiegel von net_session.KIND_MP
const COMBAT_RULES_PATH := "res://scripts/combat/combat_rules.gd"
const COMBAT_MARKS_PATH := "res://scripts/ui/combat_marks.gd"
const MATCH_LOG_PATH := "res://scripts/net/match_log.gd"
const MP_TUNING_PATH := "res://scripts/net/mp_tuning.gd"
const MP_LAYER_PATH := "res://scripts/net/mp_layer.gd"
const NET_VERSUS_ROW := 1.6                      # Versus mit mp-Ebene: Abstand eines Agenten ohne eigenen Startpunkt (m)
## Startplätze des zweiten Trupps in einer Koop-Mission (VERTRAG mp4 3.2): seitlicher Versatz je Spieler (Index p-1) und wie weit ein
## eingerasteter Platz neben dem gewünschten liegen darf
const NET_MISSION_SIDE := [0.0, 1.8, -1.8, 3.6]
const NET_MISSION_SNAP := 1.2
const NET_MISSION_FALLBACK := 0.6
## CHAT + CHEATS (2026-11-22, Vertrag scratchpad chat/VERTRAG.md 2.4/2.5): die Enter-Zeile /root/ChatLine – mit Netz-Sitzung Chat,
## ohne Cheat-Konsole. _ready legt sie an (ensure), menu_open sagt ihr, dass das Hauptmenü steht, und _follow_target ruht, solange
## getippt wird (ChatLine.typing). chat_line.gd lädt selbst nichts aus scripts/net, kein main, kein camera_rig.
const ChatLine = preload("res://scripts/ui/chat_line.gd")

var navigation: CityNavigation
var interiors: BuildingInteriors  # begehbare Gebäude: Erdgeschosse, Etagen, Fahrstühle (Teil der Stadt, city.interiors)
var music: MusicPlayer
var sfx: SoundEffects
var environment: Environment
var weather: Weather
var _rain: GPUParticles3D
var dust: GPUParticles3D          # Schwebestaub um den Kamera-Pivot (Grafik-Panel schaltet ihn)
var _rain_field: GPUParticlesCollisionHeightField3D  # Höhenkarte, an der die Tropfen abprallen
var vision: VisionModes
var combat: Combat
var notoriety: Notoriety          # Aufmerksamkeit je Agent (nicht zu sehr auffallen!)
var npc_combat: NpcCombat         # Polizei, Gangs, Miliz, Church, fremde Agenten schießen zurück
var wanted_posters: WantedPosters # Fahndungsbilder auf der Himmelswerbung über den Kreuzungen
var faction_squads: FactionSquads # Zentralen der Fraktionen: Fahndungs- und Jagdtrupps durchsuchen Gebäude
var lookouts: Lookouts            # Posten an Fenstersimsen und auf Dächern: stehen still, schießen von oben
var _post_material: ShaderMaterial  # Umriss-/Dither-Post-Process (null, wenn TOON_OUTLINES aus)
var camera_rig: CameraRig
var squad: Squad
var crowd: CrowdSpawner
var police: PolicePatrol
var police_drones: PoliceDrones   # fliegende Polizeidrohnen: patrouillieren über den Straßen, scannen, schießen mit dem Pulslaser
var spiders: Spiders              # Militärspinnen: laufen über Dächer und Wände, vier Pulslaser zugleich (mission_runner liest main.spiders)
var police_response: PoliceResponse  # Tatorte: wo geschossen oder gesprengt wird, rückt die Polizei an
var weapon_drops: WeaponDrops     # Waffen, die in der Welt liegen: abgelegt, gefallen, versteckt
var follow_orders: FollowOrders   # Linksklick auf eine Person: Die Auswahl bleibt ihr auf den Fersen
var followers: Followers          # Gefolgschaft: mit dem Persuadertron Bekehrte folgen dem Trupp und kämpfen mit
var persuade_orders: PersuadeOrders  # Rechtsklick mit dem Persuadertron auf eine Person: Agent geht hin und bekehrt
var clone_orders: CloneOrders       # Rechtsklick mit dem Clone Shield auf eine Person: Agent geht hin, scannt, trägt ihren Körper
var dissolve_orders: DissolveOrders # Rechtsklick mit dem Molecular Dissolver: Agent geht hin, stößt zu, das Opfer zerfällt zu Staub
var corpse_haul: CorpseHaul        # Linksklick auf eine Leiche: Agent geht hin, packt sie am Kragen, zieht sie mit; Rechtsklick wirft sie
## Rechtsklick auf das Radar einer Zentrale: Agent fährt aufs Dach und hackt es (hack_orders.gd, erbt von persuade_orders).
## Untypisiert und zur Laufzeit geladen: Fehlt das Skript, läuft das Spiel ohne Hack-Befehl weiter.
var hack_orders = null
const HACK_ORDERS_PATH := "res://scripts/characters/hack_orders.gd"
## STROM (Nutzer 2026-10-13: „Jedes Haus hat außen einen Stromkasten … Ausschalten dauert 10 Sekunden. Reparieren 1 Minute.“):
## Rechtsklick auf einen Stromkasten/-verteiler schickt einen Agenten hin (power_orders.gd, erbt von persuade_orders wie hack_orders);
## Techniker der Stadt und Leute der Zentralen reparieren nach einer Weile (power_repair.gd). Beide untypisiert, zur Laufzeit geladen.
var power_orders = null
var power_repair = null
const POWER_ORDERS_PATH := "res://scripts/characters/power_orders.gd"
const POWER_REPAIR_PATH := "res://scripts/world/power_repair.gd"
## PAUSEN (Nutzer 2026-10-13: „Jeder macht mal zyklisch 'ne Pause. Außer meine Agents.“): breaks.gd plant und führt die Pausen
## (untypisiert, zur Laufzeit geladen – fehlt es, macht niemand Pause); break_roles.gd meldet Passanten, Polizei und Hostessen an,
## die übrigen Rollen (Labor, Bewohner, Wachen, Missionsfiguren, Techniker) melden sich selbst über seine Fassade an.
const BREAKS_PATH := "res://scripts/world/breaks.gd"
const BreakRoles = preload("res://scripts/characters/break_roles.gd")
var breaks = null
var break_roles: BreakRoles
## STADTLEBEN (Nutzer 2026-10-20: „das muss lebendig sein die stadt … aktiver alle bürger“): city_life.gd führt Besorgungen,
## Türen, Kiosks, Gruppen und den Vorrat „drinnen“ (Knoten „CityLife“). Untypisiert, zur Laufzeit geladen – fehlt es, läuft die
## Stadt wie bisher. SW2_LIFE=0 schaltet es in city_life.gd selbst ab.
const CITY_LIFE_PATH := "res://scripts/characters/city_life.gd"
var city_life = null
## LEBENDIGE STADT II (Nutzer 2026-10-28: „die Stadt insgesamt ist mir nicht lebendig genug“): Geräusche an Orten (Bars, Feuerfass,
## Kofferradio) und ferne Sirenen, Tauben, Straßenszenen an handgesetzten Orten (world.scenes, street_scenes.gd).
var ambient_sounds: AmbientSounds = null
var pigeons: Pigeons = null
var street_scenes = null
## BESATZUNGEN DER POLIZEIFAHRZEUGE (Nutzer 2026-10-21: Flugstreife, Streifenwagen und Bulli mit 1–8 Beamten, die aussteigen,
## einsteigen – und selbst entscheiden, ob sie drinbleiben und aus dem Fenster schießen): police_crews.gd (Knoten „PoliceCrews“).
## Untypisiert, zur Laufzeit geladen – die anderen Pakete fragen nur nach dem Knotennamen; fehlt er, läuft alles wie vorher.
const POLICE_CREWS_PATH := "res://scripts/characters/police_crews.gd"
var police_crews = null
## INSASSEN HINTER DEN SCHEIBEN (car_occupants.gd, Knoten „CarOccupants“, Glas-Plan Paket G2; Nutzer 2026-10-21: „dass ich sehen
## kann wieviele leute im auto sitzen“): Büsten der echten Insassen (Agenten, Diebe, Halter), der Polizei-Besatzungen und der
## gedachten Mitfahrer im Verkehr. AUS (kein Knoten): Config.CAR_OCCUPANTS = false, Config.CAR_GLASS = false oder SW2_OCCUPANTS=0.
const CarOccupants = preload("res://scripts/vehicles/car_occupants.gd")
var car_occupants = null
## SAAT DES STADTLEBENS (life_seed.gd; Nutzer 2026-10-20: „wenn ich die map restarte dann bewegen sie sich gleich. arbeite mit
## seeds“ + „der seed bleibt für jede map gleich, kann aber im editor geändert werden.“) – world.life_seed der Mission
const LifeSeed = preload("res://scripts/world/life_seed.gd")
const Terrain = preload("res://scripts/world/terrain.gd")
var garbage_trucks: GarbageTrucks # Müllabfuhr: räumt Leichen, Waffen, Trümmer und Blut wieder weg
var floor_life: FloorLife         # Bewohner und Fundstücke in den Obergeschossen
var dropships: Dropships          # Space-Shuttle: bringt Fraktionsleute zur Zentrale und beamt sie herunter
var traffic: Traffic
var vehicle_control: VehicleControl  # Agenten steigen in Autos ein und fahren damit (nur per Linksklick)
var sky_cars: SkyCars             # Flugleitstand: Landebuchten und Flugwagen (starten, fliegen, schweben, landen)
var elevator_control: ElevatorControl  # Fahrstühle: Taste F / Klick auf den Aufzug -> Stockwerkswähler im HUD
var underground_view: UndergroundView  # Schnitt in den Boden über gezeigten Kellern (Spielkamera; der Editor hat eine eigene)
## Register der Tunnel, Brücken und Kellereingänge (passages.gd, Knoten „Passages“ im Stadtbaum) – aus city.passages, null auf
## Pfaden ohne Durchgänge. Untypisiert: Die Stadt kennt das Feld erst ab Etappe 2 (city.get liefert sonst null).
var passages = null
var humanoids: HumanoidBuilder
## Aufbau-Kontext der Stadt (rng, Materialien, Lichter) – Multiplayer Stufe 0: Squads.spawn_squad baut damit weitere Trupps
var build_ctx: BuildContext
var verbs_world: Node = null      # Ausführer der Welt-Verben (scripts/net/verbs_world.gd)
var verbs_agent: Node = null      # Ausführer der Agenten-Verben (scripts/net/verbs_agent.gd, falls vorhanden)
## Multiplayer Stufe 1 (2026-11-17): Mehrspieler-Partie? START des Hosts (NUR LESEN: mission_path, life_seed, mode, players …),
## die Sitzung als WeakRef (sie lebt unter /root und kann jederzeit gehen), die kleine Netzanzeige (net_hud.gd)
var net_game := false
var net_start: Dictionary = {}
var _net_ref: WeakRef = null
var net_hud: Node = null
var _net_go := false               # GO angekommen (Schranke offen) – erst ab dann führt ein Verbindungsende ins Menü
var _net_lost_reason := ""         # letzter Trennungstext der Sitzung (falls sie schon weg ist, wenn die Schranke fragt)
## Multiplayer Stufe 2 (2026-11-18): ABGLEICH-KERN. net_client = dieser Rechner ist Mitspieler (nicht Host) – ab GO ist seine Welt
## Puppe der Schnappschüsse des Hosts (_net_client_world). net_replicator = ReplicationHost bzw. ReplicationClient unter main
## (replication_host.gd / replication_client.gd, nur im Mehrspieler per load, nie preload). Beide liest der Replikator.
var net_client := false
var net_replicator: Node = null
## MULTIPLAYER STUFE 4 (2026-11-18): Modus und Kartenart aus START ("" im Einzelspieler), Kassen je Spieler (NetWallets, beide
## Rollen) und Versus-Partie (MatchVersus, nur VERSUS) – beide erst ab GO, sonst null. Lesen: Runner, VERSUS, PROFIL, WIRTSCHAFT.
var net_mode := ""
var net_kind := ""
var net_wallets = null
var net_match = null
## EIN REGELWERK (E-R) (2026-11-23): Spielmodus (Modes.of(mission, net_start) als erste Zeile von _build_world: Modes.CAMPAIGN / FREE_ROAM /
## ELIMINATION, "" vor dem Aufbau), die Regelknoten CombatRules (nicht beim Mitspieler) und CombatMarks (beide Rollen) – in JEDEM
## Spiel, untypisiert, fehlt ein Skript: null – und der Seiten-Nebel (sides_fog, _apply_sides_fog: Modus erlaubt Nebel und ≥ 2 Seiten).
var game_mode := ""
var combat_rules = null
var combat_marks = null
var sides_fog := false
## VERSUS 0.9 (E1) (2026-11-22), A1: Partieprotokoll (MatchLog, nur Host) – nur im Versus ab GO, sonst null.
## EIN REGELWERK (E-R) (2026-11-23): versus_combat und versus_marks sind ALIASE von combat_rules und combat_marks (MatchVersus, MatchLog und Treiber
## lesen die alten Namen) – gesetzt werden immer beide zusammen (_build_world).
var versus_combat = null
var versus_marks = null
var match_log = null
var target_marker: TargetMarker
## Doppelklick = Rennen (siehe _handle_move_click): wann und wo zuletzt auf den Boden geklickt wurde (Frist und Toleranz:
## Config.RUN_DOUBLE_CLICK_MS / _PX)
var _last_click_ms := -100000
var _last_click_pos := Vector2.ZERO
var hud: Hud                      # Agenten-Leiste, Zielanzeige unter der Maus, Meldungen, Minikarte
var light_culler: LightCuller     # schaltet ferne Lichter aus (große Stadt)
var activity: Activity            # Ruhezonen: Passanten und Autos weit weg ruhen
var water: Water                  # begehbares Wasser: Wellenringe unter den Füßen, Spritzer, Regentropfen
var contact_shadows: ContactShadows  # dunkler Fleck unter Figuren und Autos (sonst schweben sie im Dunkeln)
var bystanders: Bystanders        # Passanten reagieren auf gezogene Waffen, Gefechte, Autodiebstahl, Einbruch
var sweep_scans: SweepScans       # Absuch-Trupps und -Wachen scannen jeden in ihrem Sichtkegel (Waffen außer Messer = Feuer)
var street_crime: StreetCrime     # Punks klauen Autos und knallen Leute ab (Stadtleben)
var _scream_window := 0           # Zeitfenster für die Schrei-Obergrenze
var _screams_this_second := 0
var agent_scanner: AgentScanner   # Implantate der Agenten scannen Ziele in der Nähe von selbst

## MISSION (scripts/mission/): die geladene Missionsdatei – leer im freien Spiel. Sie wirkt schon beim Stadtbau
## (Eingriffe in die Stadt, Stadtleben drumherum) und dann über den mission_runner (Trupp, Figuren, Regeln).
var mission: Dictionary = {}
var mission_path := ""
var from_editor := false          # aus dem Missionseditor gestartet: ESC-Menü und Ende bieten den Weg zurück
var mission_runner: MissionRunner
var free_goal: FreeRoamGoal         # Ziel und Messer des freien Spiels (statt mission_runner; null in Missionen)
## Eigenes HQ des Spielers (world/player_hq_site.gd, dynamisch geladen); null ohne Datei
const PLAYER_HQ_PATH := "res://scripts/world/player_hq_site.gd"
var player_hq: Node = null
## Zufallsaufträge des freien Spiels (mission/free_jobs.gd, dynamisch geladen); null in Missionen
const FREE_JOBS_PATH := "res://scripts/mission/free_jobs.gd"
var free_jobs: Node = null
## Beim Stadtbau aufgestellte Objekte und Props der Mission: Missions-id -> Wurzelknoten (city_edits.built). Der
## CityBuilder lebt nur in _build_world – ohne diese Tabelle fände mission_objects.gd (Auslöser, Tore, SPAWN/REMOVE)
## kein einziges Objekt wieder. Leer im freien Spiel.
var mission_objects := {}
var mission_hud: MissionHud       # Ziele, Meldungen, Pausenmenü (ESC) – auch im freien Spiel (nur Pause)
## Eingabe gesperrt: Zwischensequenz läuft oder die Mission ist vorbei. Kamera-Tasten sperrt camera_rig selbst
## (cinematic), Klicks und Tasten des Spiels hier.
var input_locked := false
var _world_right_down := false
## Chat + Cheats (2026-11-22): Das Hauptmenü steht (von add_child(menu) bis chosen) – die Enter-Zeile liest es als Kontext MENU
var menu_open := false
var agent_paths: Node3D           # Wegstrecken der laufenden Agenten (in Zwischensequenzen ausgeblendet)
var vision_cones: VisionCones     # Sichtkegel am Boden (ebenso)
var laser_sight: Node3D           # Laservisier (ebenso)

var _render_viewport: Viewport  # SubViewport (Pixel-Look) oder Root-Viewport
var materials: MaterialLibrary  # alle Materialien der Stadt (Fassaden, Straße, Wind) – das Grafik-Panel
								# stellt ihre Shader-Parameter im laufenden Spiel um
## FREIE KARTE (city.base = "freeform"): im Missionseditor selbst gezeichnete Stadt statt des Rasters. Gesetzt direkt nach
## city.build. Stufe 1a: Straßen, Häuser, Laufen; Stufe 1b: Bodenverkehr auf dem Spurgraph (graph_traffic.gd). Keine
## Flugwagen, keine Drohnen, keine Hintergrund-Flieger und Suchscheinwerfer (die fliegen alle das 66-m-Raster ab, das es
## hier nicht gibt). Siehe _city_counts.
var _freeform := false
## Kennzahlen des Freiform-Aufbaus (RoadGeometry.stats: road_km, walk_km_side, paved_m2 …) für _city_counts. Nur die
## kleine Tabelle wird gemerkt, nicht der Erbauer – der hält Aufbaudaten, die nach dem Stadtbau freigegeben werden sollen.
var _freeform_stats := {}
## Spurgraph der freien Karte (road_graph.gd, auch RoadGraph.active) oder null: Wagenzahlen und GraphTraffic
var _road_graph = null
## PARTEIEN + GEFUEHL (E2) (2026-11-23), Vertrag scratchpad e2/VERTRAG.md 5.1 (Trupp PARTIE): lokale Sitzung VS PC (net_local, aus
## _enter_net_game – nur Sitzungstechnik: kein Replikator), Konsole benutzt (cheats_used: setzt cheat_console bei jedem angenommenen
## Befehl außer help/fps; MatchVersus zahlt dann nichts aus), Bodenring der Verbündeten (TeamMarks) und Ansager (MatchVoice) – beide
## nur im Versus ab GO –, Ergebnis des Kartenlesers S1–S6 (tac_graph, map_reader_stats; nur wo Regeln gerechnet werden und mit
## CPU-Platz bzw. SW2_MAP_READER=1) und der zugeschaute Teamkamerad (spectate_player, 0 = keiner; net_hud zeigt „SPECTATING P3“).
var net_local := false
var cheats_used := false
var team_marks = null
var match_voice = null
var tac_graph = null
var map_reader_stats: Dictionary = {}
var spectate_player := 0
## VS PC 1.0 (E3) (2026-11-23), Vertrag scratchpad e3/VERTRAG.md 2.2/9.2 (Trupp KARTE): Computergegner – Knoten „Bots“
## (scripts/ai/bot_director.gd, NUR per load(), nur wo die Regeln gerechnet werden: mit CPU-Platz bei GO bzw. bei einer Übernahme);
## null sonst (Einzelspieler, Mitspieler, Partie ohne CPU-Platz).
var bots = null
## VS PC 1.0 (E3) (2026-11-23), Integration: im Ladebild vorgeladene Computergegner-Skripte (Verweise bis zum Szenenende, 2.2)
var _bots_warm: Array = []
const BOTS_PATH := "res://scripts/ai/bot_director.gd"
const TEAM_MARKS_PATH := "res://scripts/ui/team_marks.gd"
const MATCH_VOICE_PATH := "res://scripts/ui/match_voice.gd"
const MAP_READER_PATH := "res://scripts/ai/map_reader.gd"
const STAGE_AI_READ := "AI IS READING THE MAP"
const STAGE_AI_READ_AT := 0.74       # Fortschritt zwischen "navsync" (0,69) und "optics" (0,80)
## G11: Leertaste zweimal innerhalb so vieler ms = Sprung zum letzten Alarm (combat_marks.last_alarm); Zuschauen 2-Hz-Prüfung
const ALARM_DOUBLE_MS := 350
const SPECTATE_CHECK_MS := 500
const TEAM_LETTERS_FALLBACK := ["A", "B", "C", "D"]   # nur ohne mp_tuning (Spiegel von MpTuning.TEAM_LETTERS, reine Anzeige)
var _space_last_ms := -100000        # letzter Druck der Leertaste (G11)
var _mate_player := 0                # zuletzt mit Taste 6 gewählter Teamkamerad (Spieler), 0 = keiner
var _mate_key_ms := -100000          # Druck der Taste 6 (Halten ≥ SELECT_TAP_MS = folgen)
var _spectate_next_ms := 0
## E4a (2026-11-23), Vertrag scratchpad e4/VERTRAG.md 5.4: wirksame CITY-Wahl dieser Partie ("off"/"calm", nur wenn sie die Weltwerte
## geändert hat; "" = Kartenwerte, Einzelspieler immer ""), und 5.1: Frist (ms), bis zu der main die Zentralen noch in den Lagegraphen
## nachträgt, falls bei GO noch keine gegründet war (0 = nichts offen).
var _city_level := ""
var _hq_zones_until := 0
const HQ_ZONES_WAIT_MS := 30000
## E4a (2026-11-23), 3.4: Ziel, das MatchVersus.spectate zuletzt angenommen hat (0 = eigene Seite) – _set_spectate fragt bis dahin nach
var _spectate_ok := 0


## START. Erst der Verbindungsschirm, dann die Stadt.
## DAS ABGEWARTETE BILD IST DER GANZE PUNKT: Jede Stufe von _build_world() blockiert den Hauptfaden am Stück
## (die Stadt allein mehrere Sekunden), in denen Godot nichts zeichnet. Baute man sofort, hinge das Fenster die
## ganze Zeit schwarz, und der Schirm erschiene erst, wenn er nichts mehr zu überbrücken hat.
##
## Das Warten steckt in intro_screen.run_connection und zählt dort eigene _process-Durchläufe. Weder
## process_frame allein noch RenderingServer.frame_post_draw taugen dafür: Ersteres kann zwei aufeinander
## folgende Wartepunkte im SELBEN Bild durchlassen, Letzteres kommt in einem --headless-Lauf nie – gemessen
## wurde die Stadt dort dann gar nicht mehr gebaut.
##
## LADE-TAKT (Nutzerwunsch 2026-10-05: „alles muss super smooth ineinander laufen“): Der Aufbau ist kein Block mehr,
## sondern Stufen mit Stand auf dem Schirm (set_stage) – zwischen den großen lässt er ein Bild durch (_breathe), und das
## schwere erste Bild danach ist in seine Teile zerlegt (_settle_world). Jede Stufe steht mit ihrer Dauer im Log
## ("[BUILD] …", "[SETTLE] …").
## AUFDECKEN (Nutzerwunsch 2026-10-05: „nach dem Laden reinzoomen bis zur Stadt“): intro_screen.finish(ctx) bekommt, wohin
## es fliegt und wem es die Kamera übergibt (_reveal_context); erst wenn es fertig ist, beginnt die Mission. Bis dahin
## FEUERPAUSE: Hinter dem Schirm greift niemand an und niemand schlägt Alarm (_hold_fire, release_hold_fire).
##
## Der Ton läuft während des Blockierens weiter, weil Godot ihn in einem eigenen Faden mischt. Der Ruf ist
## nach 2,15 s durch, das Bett läuft als Schleife weiter – gemessen ist genau das die Lücke, die es füllt.
##
## VOR ALLEM ANDEREN: statische Register der vorigen Stadt leeren (Session.reset – nach einem Szenenwechsel aus Editor,
## Neustart oder Menü) und den Auftrag lesen. Ohne Auftrag (Programmstart) oder mit "menu" kommt zuerst das
## Hauptmenü (mit "open" geht es gleich auf eine Seite, z. B. das Briefing der nächsten Kampagnenmission); "free" und
## "mission" (Testspiel aus dem Editor, RETRY) gehen direkt in den Aufbau.
## SPIELERFRAKTION: PlayerFaction.current steht VOR _build_world fest – aus der Mission (_load_mission; eine
## Kampagnenmission spielt die Fraktion ihrer Kampagne) bzw. aus der Wahl für FREE ROAM. Ohne Angabe bleibt es bei
## Session.reset(): EuroCorp, das bisherige Spiel.
func _ready() -> void:
	if Config.PHYS_30HZ:
		# VERSUCH (Leistungsumbau Welle B, Hebel 4, Vorgabe aus): 30-Hz-Physik mit Interpolation – Nebenwirkungen in config.gd
		Engine.physics_ticks_per_second = 30
		get_tree().physics_interpolation = true
	Session.reset()
	PlayerFaction.set_city_override("")   # E4a (2026-11-23), Vertrag e4 5.3: Stadtsicht der vorigen Partie nie mitnehmen (session.gd bleibt unberührt)
	LifeSeed.reset()   # statisch: die Saat des vorigen Spiels darf nie durchsickern (_build_world setzt die neue)
	# Multiplayer Stufe 1 (2026-11-17): lokaler Spieler zurück auf 1 (Einzelspieler); eine Netz-Partie setzt ihre eigene
	# Nummer in _enter_net_game. Dynamisch, damit der Parse nicht vom Stand von squads.gd abhängt.
	_set_local_player(1)
	# Chat + Cheats (2026-11-22): die Enter-Zeile unter /root (einmal je Programm; verzögert eingehängt, zieht keine Zufallszahl,
	# vergibt keine Netz-ID)
	ChatLine.ensure(get_tree())
	var request := Session.take()
	var mode := str(request.get("mode", "menu"))
	if mode == "mission":
		_leave_stale_net()
		if not _load_mission(str(request.get("path", "")), bool(request.get("from_editor", false)), request.get("loadout")):
			Session.main_menu(get_tree())
			return
	elif mode == "free":
		_leave_stale_net()
		_enter_free_roam(request.get("faction", PlayerFaction.DEFAULT))
	elif mode == "net":
		# Multiplayer Stufe 1: Ersatzweg ohne Menü (Session.play_net – Treiber, später Stufe 4)
		if not _enter_net_game():
			Session.main_menu(get_tree(), {"open": "multiplayer", "notice": NET_TXT_LOST})
			return
	else:
		# Ein Menü ohne laufende Partie kennt keine alte Sitzung – außer bei der Rückkehr in die Lobby (Multiplayer Stufe 4,
		# 2026-11-18): open "lobby" und Sitzung im Zustand LOBBY – sie bleibt stehen, main_menu öffnet gleich die Lobby
		var open: Variant = request.get("open")
		if not _net_lobby_return(open):
			_leave_stale_net()
		var menu := MainMenu.new()
		menu.open_hint = (open as Dictionary).duplicate(true) if open is Dictionary else {}
		menu_open = true   # Chat + Cheats (2026-11-22): Kontext MENU für die Enter-Zeile
		add_child(menu)
		var choice: Dictionary = await menu.chosen
		menu_open = false
		# Menü (samt 3D-Büro und dessen SubViewport) vor dem Stadtbau loswerden – es rendert sonst weiter
		menu.queue_free()
		var chosen_mode := str(choice.get("mode", ""))
		if chosen_mode != "net":
			_leave_stale_net()   # Multiplayer Stufe 1: wer nicht über die Lobby startet, verlässt eine offene Sitzung sauber
		match chosen_mode:
			"editor":
				# Die zuletzt bearbeitete Mission wieder öffnen (merkt sich der Editor beim Öffnen/Speichern) –
				# sonst stünde man jedes Mal vor einer leeren Mission
				Session.open_editor(get_tree(), Session.last_editor_mission())
				return
			"quit":
				get_tree().quit()
				return
			"mission":
				if not _load_mission(str(choice.get("path", "")), false, choice.get("loadout")):
					Session.main_menu(get_tree())
					return
			"free":
				_enter_free_roam(choice.get("faction", PlayerFaction.DEFAULT))
			"net":
				# Multiplayer Stufe 1: die Lobby hat START erhalten (start_received) – gemeinsamer Aufbau
				if not _enter_net_game():
					Session.main_menu(get_tree(), {"open": "multiplayer", "notice": NET_TXT_LOST})
					return
	var screen_at := Time.get_ticks_msec()
	_intro = IntroScreen.new()
	add_child(_intro)
	# PARTEIEN + GEFUEHL (E2) (2026-11-23), G10: Ladebild der Partie (Serie, Karte, Aufteilung, Regelkarte) – leer ohne
	# START.split_line (Einzelspieler, Koop): dann ruft niemand set_match_info
	var info := _match_info_lines()
	if not info.is_empty() and _intro.has_method("set_match_info"):
		_intro.call("set_match_info", PackedStringArray(info))
	# begin/run_connection über has_method: Der Schirm wird parallel umgebaut (intro_screen.gd, Ladeschirm-Paket) – fest
	# zugesagt sind nur set_stage und finish. Fehlte eine der beiden alten Methoden, liefe der Start trotzdem.
	if _intro.has_method("begin"):
		_intro.call("begin")
	# run_connection hebt den Vorhang, tippt Titel und Missionszeile ein und wartet dafür selbst einige Bilder ab – der
	# Schirm steht also längst, bevor der Aufbau den Hauptfaden blockiert.
	if _intro.has_method("run_connection"):
		await _intro.call("run_connection")
	# Erst bauen, wenn der Schirm wirklich zu sehen ist – sonst fröre der Vorhang halb gehoben über dem Stadtbau ein
	await _await_screen_up(screen_at)
	await _build_world()
	# NICHT sofort aufdecken: Die Stadt STEHT jetzt, aber gezeichnet wurde sie noch kein einziges Mal.
	# Der Schirm bleibt, bis die Welt dahinter flüssig läuft – das Ruckeln der ersten Bilder (Shader,
	# Navigation, Passanten) passiert so verdeckt statt vor den Augen des Spielers.
	# Solange er steht, keine Befehle: Ein Klick auf den Schirm schickte sonst schon Agenten los (_unhandled_input
	# kennt ab _world_ready keinen Schirm mehr). Nur selbst gesperrt wird selbst freigegeben – eine Sperre des Runners
	# (Zwischensequenz) bleibt unangetastet.
	var locked_here := not input_locked
	if locked_here:
		set_input_locked(true)
	await _settle_world()
	# Das Aufdecken fliegt von der Kugel auf den Trupp zu – dessen Startplätze setzt der Runner noch hinter dem Schirm
	if net_game:
		await _net_prepare()   # Multiplayer Stufe 1: Runner ohne Zeitgrenze, dann die Startplätze ALLER Trupps, Netzanzeige
	else:
		await _await_runner_prepared()
	var intro := _intro
	if intro != null and is_instance_valid(intro):
		_show_stage(STAGE_READY, 1.0)
		await _finish_intro(intro, _reveal_context())
		# Alter Schirm (ohne Signal finished): finish() kehrt sofort zurück und blendet danach erst ab – dann wie früher
		# auf sein Verschwinden warten. Der neue spielt das Aufdecken IN finish() und gibt sich selbst frei.
		if is_instance_valid(intro) and intro.is_inside_tree() and not intro.has_signal("finished"):
			await intro.tree_exited
	_intro = null
	if net_game:
		# Multiplayer Stufe 1: Eingabe gesperrt und Feuerpause aktiv, bis der Host GO gibt (alle Welten stehen)
		if is_inside_tree():
			await _net_barrier(locked_here)
		return
	if locked_here and input_locked:
		set_input_locked(false)
	if mission_runner != null:
		# Die Mission beginnt erst, wenn der Schirm weg ist – sonst liefe die Eröffnungssequenz unter ihm ab. begin() hebt
		# im selben Augenblick die Feuerpause auf (release_hold_fire).
		if is_inside_tree():   # beim Abbau der Szene (Menü, Editor) verlässt der Schirm den Baum mit ihr
			mission_runner.begin()
	elif is_inside_tree():
		release_hold_fire()   # freies Spiel: kein Missionsbeginn – die Pause endet mit dem Aufdecken
		if free_goal != null and is_instance_valid(free_goal):
			free_goal.begin()


## Missionsdatei laden (fehlende Felder mit Vorgaben aufgefüllt). false, wenn sie fehlt oder kaputt ist.
## loadout: Ausrüstung aus dem Briefing (Menü, Editor-Vorschau, RETRY) – siehe _apply_loadout.
## Setzt dazu die Spielerfraktion der Mission (MissionData.player_faction_of: Kampagne vor player_faction; alte Missionen
## ohne Feld = EuroCorp) und schaltet bei einem Editor-Testlauf das Profil ab (keine Mods, kein Lohn, keine Buchung –
## der Autor testet seine Mission so, wie sie geschrieben ist).
func _load_mission(path: String, p_from_editor: bool, loadout: Variant = null) -> bool:
	var loaded := MissionData.load_file(path)
	if loaded.is_empty():
		push_warning("Mission %s: nicht lesbar – zurück ins Menü" % path)
		return false
	mission = loaded
	mission_path = path
	from_editor = p_from_editor
	# Stadtgröße der Mission (city.size_blocks, z. B. Free Roam 7 x 7 – Nutzer 2026-10-13: „es ruckelt auf meiner Kiste“) VOR
	# dem Stadtbau: Boden, Raster, Wahrzeichen, Kamera, Karte und Stückzahlen fragen ab hier Config.half_blocks/scaled
	CitySize.apply(mission)
	if p_from_editor:
		Profiles.suppressed = true
	PlayerFaction.current = MissionData.player_faction_of(mission)
	PlayerFaction.set_city_override("")   # E4a (2026-11-23), Vertrag e4 5.3: jeder Einzelspieler-Weg ohne Stadtsicht (_build_world setzt sie im Versus)
	_apply_loadout(loadout)
	return true


## FREIES SPIEL: die Editor-Karte MissionData.FREE_ROAM_PATH als Mission laden (Messer-Start, Ziel Kaserne, Wachen, Sperrzonen mit
## Regeln – alles im Editor änderbar). Die im Menü gewählte Fraktion gilt statt der der Datei und wird NACH dem Laden gesetzt (_load_mission
## setzt sonst die der Datei). Fehlt die Datei oder ist sie kaputt, bleibt mission leer und das freie Spiel läuft wie vorher (mit
## free_roam_goal.gd) – der Spielstart hängt nie an dieser Datei.
func _enter_free_roam(faction: Variant) -> void:
	var key := PlayerFaction.sanitize(faction)
	_load_mission(MissionData.free_roam_path(), false, null)
	PlayerFaction.current = key


# ==============================================================================
#  MULTIPLAYER STUFE 1 (2026-11-17): Partie über die Netz-Sitzung (/root/NetSession)
# ==============================================================================

## Squads.set_local_player (VERTRAG 2.3) über die Skript-Ressource: Squads.call(…) lehnt der Parser ab (call() auf dem
## Klassennamen gilt als nicht statisch), und ein direkter Aufruf hinge vom Stand von squads.gd ab. GDScript.call führt die
## statische Funktion aus.
func _set_local_player(p: int) -> void:
	var script: Script = Squads
	script.call("set_local_player", p)


## Die Netz-Sitzung oder null (ohne Sitzung, schon gegangen oder im Abbau). Lädt kein Skript – nur der Knotenname. Eine
## verlassene Sitzung benennt sich sofort um (net_session.leave: „NetSessionClosed“, frei erst am Bildende) – sie zählt nicht.
func net_session() -> Node:
	if _net_ref != null:
		var held: Variant = _net_ref.get_ref()
		if held != null and is_instance_valid(held) and not (held as Node).is_queued_for_deletion() \
				and String((held as Node).name) == NET_NODE_NAME:
			return held as Node
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return null
	var node := tree.root.get_node_or_null(NET_NODE_NAME)
	if node == null or node.is_queued_for_deletion():
		return null
	return node


## Auftrag "net": Die Sitzung steht im Zustand STARTING (START ist da). Mission aus START laden (Stufe 1: FREE ROAM), eigene
## Fraktion, Profil aus (gleiche Startbedingungen für alle), eigene Spielernummer (Squads.LOCAL_PLAYER: auf dem Rechner des
## Mitspielers 2), main bei der Sitzung anmelden. false = keine gültige Sitzung (dann zurück ins Menü).
## Die Signale der Sitzung hängen schon HIER an: Ein Verbindungsende mitten im Stadtbau (Hauptfaden blockiert) kommt so
## auch dann an, wenn die Sitzung danach sofort geht (_net_lost_reason).
func _enter_net_game() -> bool:
	var net = net_session()   # untypisiert: net_session.gd entsteht parallel (Parse unabhängig von ihrem Stand)
	if net == null:
		push_warning("Mehrspieler: keine Netz-Sitzung – zurück ins Menü")
		return false
	if int(net.get("state")) != int(net.ST_STARTING):
		push_warning("Mehrspieler: Sitzung nicht im Start (Zustand %s) – zurück ins Menü" % str(net.get("state")))
		return false
	var start_v: Variant = net.get("start")
	if not (start_v is Dictionary) or (start_v as Dictionary).is_empty():
		push_warning("Mehrspieler: START fehlt – zurück ins Menü")
		return false
	net_start = (start_v as Dictionary).duplicate(true)
	if not _load_mission(str(net_start.get("mission_path", MissionData.FREE_ROAM_PATH)), false, null):
		return false
	# Multiplayer Stufe 4 (2026-11-18): Modus und Kartenart aus START. Mission = Fraktion der Mission für alle (A2; _load_mission hat
	# sie schon gesetzt), FREE ROAM = eigene Wahl aus der Lobby. Das Profil wirkt bei jedem Spieler (A6) – Trupp-Mods und -Haltung
	# kommen trotzdem aus START (_spawn_net_squads), damit alle Rechner dieselben Trupps bauen.
	net_mode = "versus" if str(net_start.get("mode", "coop")) == "versus" else "coop"
	net_kind = str(net_start.get("kind", ""))
	# Versus 0.9 (E1) (2026-11-22): "mp" = Versus-Karte (TYCHO DUEL) – Fraktion wie FREE ROAM die eigene Wahl, Mission mit Runner
	if net_kind != NET_KIND_FREE and net_kind != NET_KIND_MISSION and net_kind != NET_KIND_MP:
		net_kind = NET_KIND_FREE if MissionData.is_free_roam(mission) else NET_KIND_MISSION
	if net_kind != NET_KIND_MISSION:
		PlayerFaction.current = PlayerFaction.sanitize(net.call("local_faction"))
	Profiles.suppressed = false
	_set_local_player(int(net.get("local_player")))
	_net_ref = weakref(net)
	net.call("attach_game", self)
	net_game = true
	net_client = not bool(net.get("is_host"))   # Multiplayer Stufe 2: Mitspieler – ab GO Puppen-Welt (_net_client_world)
	net_local = net.get("local") == true   # PARTEIEN + GEFUEHL (E2) (2026-11-23): VS PC – Sitzung ohne Peer (kein Abgleich)
	if net.has_signal("player_left"):
		net.connect("player_left", _on_net_player_left)
	if net.has_signal("session_ended"):
		net.connect("session_ended", _on_net_session_ended)
	# Multiplayer Stufe 4 (2026-11-18): Rückkehr in die Lobby (beide Rollen) und Wunsch des Mitspielers (Host)
	if net.has_signal("to_lobby"):
		net.connect("to_lobby", _on_net_to_lobby)
	if net.has_signal("want_lobby"):
		net.connect("want_lobby", _on_net_want_lobby)
	print("[NET] Partie: Spieler %d von %d, Modus %s/%s, Fraktion %s" % [int(net.get("local_player")),
		(net_start.get("players", []) as Array).size(), net_mode, net_kind, PlayerFaction.current])
	return true


## Multiplayer Stufe 4 (2026-11-18): Rückkehr ins Menü mit {"open": "lobby"} bei einer Sitzung im Zustand LOBBY? Dann bleibt sie
## stehen (main_menu öffnet gleich die Lobby). Lädt kein Skript – nur der Knoten.
func _net_lobby_return(open: Variant) -> bool:
	if not (open is Dictionary) or str((open as Dictionary).get("open", "")) != "lobby":
		return false
	var net = net_session()
	return net != null and net.get("state") != null and int(net.get("state")) == NET_ST_LOBBY


## Multiplayer Stufe 4 (2026-11-18): beide Rollen – die Sitzung ist zurück in der Lobby (BACK TO LOBBY / RESTART des Hosts). Bild
## abschalten (RETURNING TO LOBBY), dann das Menü mit der Lobby.
func _on_net_to_lobby() -> void:
	print("[NET] zurück in die Lobby")
	if mission_hud != null and is_instance_valid(mission_hud) and mission_hud.has_method("net_to_lobby"):
		mission_hud.call("net_to_lobby")
	elif is_inside_tree():
		Session.main_menu(get_tree(), {"open": "lobby"})


## Multiplayer Stufe 4 (2026-11-18): nur Host – ein Mitspieler hat am Endschirm BACK TO LOBBY gedrückt
func _on_net_want_lobby(player: int) -> void:
	print("[NET] Spieler %d will in die Lobby" % player)
	if mission_hud != null and is_instance_valid(mission_hud) and mission_hud.has_method("net_want_lobby"):
		mission_hud.call("net_want_lobby", player)


## Jeder andere Auftrag (Menü, Mission, freies Spiel, Editor): eine noch offene Sitzung sauber verlassen. Lädt kein Skript –
## ohne Knoten passiert nichts. Eine Sitzung, die schon im Abbau ist, wird nicht noch einmal verlassen (ihr Trennungstext
## für die Seite MULTIPLAYER bliebe sonst nicht stehen).
func _leave_stale_net() -> void:
	var tree := get_tree()
	if tree == null or tree.root == null:
		return
	var node := tree.root.get_node_or_null(NET_NODE_NAME)
	if node != null and not node.is_queued_for_deletion() and node.has_method("leave"):
		node.call("leave", "")


## Nur Host: ein Mitspieler ist gegangen – sein Trupp bleibt stehen (die Sitzung löst seinen Abzug), hier nur die Durchsage
func _on_net_player_left(player: int, _reason: String) -> void:
	print("[NET] Spieler %d gegangen" % player)
	if net_mode == "versus" and net_match != null:
		return   # Versus 0.9 (E1) (2026-11-22), A7: „PLAYER n LEFT – FORFEIT“ zeigt MatchVersus genau einmal (Signal banner); PARTEIEN + GEFUEHL (E2): ebenso „PLAYER n LEFT“ + player_gone
	if mission_hud != null and is_instance_valid(mission_hud):
		mission_hud.post_banner("PLAYER %d LEFT" % player)


## Nur Mitspieler: Verbindung zum Host weg. Vor GO entscheidet die Schranke (_net_barrier), danach geht es ins Menü
## (mission_hud.net_lost: Abschalten mit dem Grund als Schriftzug, dann die Seite MULTIPLAYER mit Hinweis).
func _on_net_session_ended(reason: String) -> void:
	_net_lost_reason = reason
	print("[NET] Sitzung beendet: %s" % reason)
	if _net_go and mission_hud != null and is_instance_valid(mission_hud):
		mission_hud.call("net_lost", reason)


## Eintrag eines Spielers aus START ({player, name, faction, team, loadout}) oder {}
func _net_player_entry(player: int) -> Dictionary:
	for e: Variant in (net_start.get("players", []) as Array):
		if e is Dictionary and int((e as Dictionary).get("player", 0)) == player:
			return e
	return {}


## TRUPPS ALLER SPIELER im Aufbau, an der Stelle des einen Trupps im Einzelspieler (gleicher ctx.rng-Stand auf jedem
## Rechner), Spieler AUFSTEIGEND: Spieler 1 baut seinen Körper aus dem Stadtwürfel (wie im Einzelspieler), alle anderen
## mit gesichertem Würfel (squad.build_body) – so läuft ctx.rng auf allen Rechnern gleich weiter. Der eigene Trupp wird
## main.squad (UI/HUD, Squads.LOCAL_PLAYER), die fremden kommen über Squads.spawn_squad, ohne Einrasten (snap false: die
## Navigationskarte ist im Aufbau noch nicht abgeglichen) – ihre Plätze setzt erst _place_net_squads.
func _spawn_net_squads(ctx: BuildContext) -> void:
	var entries: Array = []
	for e: Variant in (net_start.get("players", []) as Array):
		if e is Dictionary and int((e as Dictionary).get("player", 0)) >= 1:
			entries.append(e)
	entries.sort_custom(func(a, b): return int(a.get("player", 0)) < int(b.get("player", 0)))
	var own := int(Squads.LOCAL_PLAYER)
	for e: Dictionary in entries:
		var p := int(e.get("player", 0))
		var opts := {"player": p, "team": int(e.get("team", p)),
			"faction": PlayerFaction.sanitize(e.get("faction", PlayerFaction.DEFAULT))}
		# Multiplayer Stufe 4 (2026-11-18): Mods und Haltung des Besitzers aus START – für JEDEN Trupp, auf allen Rechnern gleich;
		# fehlen sie, gelten keine (nie das lokale Profil: sonst bauten Host und Mitspieler verschiedene Trupps)
		opts["mods"] = e.get("mods") if e.get("mods") is Array else [{}, {}, {}, {}]
		opts["stance"] = e.get("stance") if e.get("stance") is Array else [0.0, 0.0, 0.0, 0.0]
		# PARTEIEN + GEFUEHL (E2) (2026-11-23), 2.4/2.9: Agenten je Platz aus START (EQUAL TEAMS) – fehlt der Schlüssel, baut squad.gd
		# wie bisher Config.SQUAD_SIZE (Einzelspieler, Koop, E1-START)
		if e.has("agents"):
			opts["agents"] = int(e.get("agents", Config.SQUAD_SIZE))
		if p == own:
			squad = Squad.new()
			add_child(squad)
			squad.spawn(ctx, humanoids, navigation, opts)
		else:
			opts["origin"] = Vector3.ZERO
			opts["snap"] = false
			if Squads.spawn_squad(self, opts) == null:
				push_error("Mehrspieler: Trupp von Spieler %d nicht angelegt" % p)
	if squad == null:
		# Sicherheitsnetz (eigener Eintrag fehlt in START): ein Trupp muss main.squad sein, sonst fehlt dem HUD alles
		push_error("Mehrspieler: eigener Spieler %d fehlt in START – Trupp nach Vorgabe" % own)
		squad = Squad.new()
		add_child(squad)
		squad.spawn(ctx, humanoids, navigation, {"player": own, "team": own, "mods": [{}, {}, {}, {}],
			"stance": [0.0, 0.0, 0.0, 0.0]})
	# Bis _place_net_squads stehen die Trupps nebeneinander am Ursprung: Spieler p in der Aufstellung des Einzelspieler-Trupps,
	# um NET_COOP_OFFSETS[p-1] versetzt – auf jedem Rechner gleich (Spieler 1 genau wie im Einzelspieler), und niemand steckt
	# im anderen (der lokale Trupp entsteht immer um den Ursprung, spawn_squad stellte die fremden ebenfalls dorthin).
	for sq: Variant in Squads.squads():
		var base: Vector3 = NET_COOP_OFFSETS[(int(sq.player) - 1) % NET_COOP_OFFSETS.size()]
		var i := 0
		for a: Variant in sq.agents:
			var at: Vector3 = Squad.FORMATION[i % Squad.FORMATION.size()] * 1.2 + base \
				+ Vector3(0.0, Config.SIDEWALK_HEIGHT + 0.2, 0.0)
			if Terrain.active:
				at.y = Terrain.ground_at(at.x, at.z) + 0.2
			a.global_position = at
			a.velocity = Vector3.ZERO
			i += 1
	print("[NET] Trupps angelegt: %d (eigener: Spieler %d)" % [Squads.count(), int(squad.player)])
	_apply_handicap()   # E4a (2026-11-23), Vertrag e4 4: HANDICAP-Gesundheit je Platz aus START (beide Rollen gleich, vor GO)


## E4a (2026-11-23), Vertrag e4 4 – HANDICAP je PLATZ (Mensch und CPU gleich, W7; sichtbar, immer UNRANKED): START players[i].handicap
## {"health": h, "agents": k} steht nur bei ≠ {100, 0}. Gesundheit: max_health = round(max_health × h/100), health = max_health – direkt
## nach dem Bau aller Trupps, also vor GO und auf beiden Rechnern gleich (der Mitspieler bekommt max_health ohnehin mit AGENT-STATE).
## Die Zusatzagenten k stecken in START players[i].agents (net_session verteilt sie reihum, ≤ 4 je Platz) und kommen über opts.agents
## in squad.spawn – keine weitere Regel hier. Medikits und Rückblick bleiben unverändert; scripts/ai liest das nie.
func _apply_handicap() -> void:
	for sq: Variant in Squads.squads():
		var hcp: Variant = _net_player_entry(int(sq.player)).get("handicap")
		if not (hcp is Dictionary):
			continue
		var h := int((hcp as Dictionary).get("health", 100))
		if h == 100 or h <= 0:
			continue
		var n := 0
		for a: Variant in sq.agents:
			if a == null or not is_instance_valid(a):
				continue
			a.max_health = roundf(float(a.max_health) * float(h) / 100.0)
			a.health = a.max_health
			n += 1
		print("[NET] HANDICAP Spieler %d: %d %% Gesundheit an %d Agenten" % [int(sq.player), h, n])


## Nach dem Einschwingen: auf den Runner warten (OHNE die 3-s-Grenze des Einzelspielers – sein _place_squad muss vor
## _place_net_squads gelaufen sein, sonst überschriebe er die Plätze wieder), dann alle Startplätze setzen und die
## Netzanzeige anlegen.
func _net_prepare() -> void:
	if mission_runner != null and is_instance_valid(mission_runner) and not mission_runner.prepared:
		await mission_runner.prepared_done
	if not is_inside_tree():
		return
	if net_client:
		_net_client_no_damage()   # Multiplayer Stufe 3 (2026-11-18), Nacharbeit: vor den Startplätzen (siehe dort)
	_place_net_squads()
	var script: Variant = load(NET_HUD_PATH) if ResourceLoader.exists(NET_HUD_PATH) else null
	if script is Script and (script as Script).can_instantiate():
		net_hud = (script as Script).new()
		add_child(net_hud)
		net_hud.call("setup", self, net_session())


## Multiplayer Stufe 3 (2026-11-18), Nacharbeit: Der Mitspieler rechnet ab den Startplätzen keinen Schaden mehr – dieselben Schalter
## (combat/gore/destruction/props.net_puppet), die der ReplicationClient bei GO setzt, nur früher. Bis GO lief seine Welt sonst rund
## 8 s mit voller Logik um den EIGENEN Startplatz (VERSUS: beim Host schläft die Gegend dort): gemessen ein Spinnen-Laser, der einen
## Passanten tötete, und ein Wagen, der eine Laterne umfuhr – beides 3,6 s vor GO, ohne Host, und GO hob nichts davon auf.
func _net_client_no_damage() -> void:
	var gore_v: Variant = combat.get("gore") if combat != null else null
	var destr_v: Variant = combat.get("destruction") if combat != null else null
	var props_v: Variant = (destr_v as Object).get("props") if destr_v is Object else null
	var list: Array = [combat, gore_v, destr_v, props_v]
	# Multiplayer Stufe 3b (2026-11-18): auch die Sondersysteme (vor GO rechnet keine Spinne/Drohne/kein Turm lokal mit Wirkung)
	list.append_array([police_drones, spiders, dropships, garbage_trucks, interiors, _net_power_grid()])
	if combat != null:
		for key: String in ["sentries", "holes", "domes", "bubbles", "razor", "remote_bombs"]:
			list.append(combat.get(key))
	for o: Variant in list:
		if o is Object and is_instance_valid(o) and "net_puppet" in (o as Object):
			(o as Object).set("net_puppet", true)



## STARTPLÄTZE ALLER TRUPPS (VERTRAG 1.5, keine Zufallszahl, auf jedem Rechner gleich): COOP nebeneinander am Start des
## Free Roam (NET_COOP_OFFSETS), VERSUS je Spieler eine Kreuzung in einer anderen Ecke (NET_VERSUS_SIGNS, eine Kreuzung vor
## dem Stadtrand). Eingerastet wie der Runner (_street_spot), Blick wie der Platz. Überschreibt _place_squad des Runners
## auch für den eigenen Trupp. Ausrüstung je Platz aus START (bei jedem Spieler die der Karte). Kamera auf den EIGENEN Trupp.
func _place_net_squads() -> void:
	var slots: Array = []
	for s: Variant in (mission.get("squad", []) if mission.get("squad") is Array else []):
		if s is Dictionary:
			slots.append(s)
	if net_mode == "versus" and _place_net_versus_squads(slots):
		return   # Versus 0.9 (E1) (2026-11-22): mp-Ebene bzw. Tabelle 6.1 statt der Eckformel unten
	if slots.is_empty():
		push_warning("Mehrspieler: Karte ohne Startplätze – Trupps bleiben, wo sie sind")
		return
	if net_kind == NET_KIND_MISSION and mission_runner != null and is_instance_valid(mission_runner):
		_place_net_mission_squads(slots)   # Multiplayer Stufe 4 (2026-11-18): Koop in einer Mission (VERTRAG mp4 3.2)
		return
	var middle := Vector3.ZERO
	for slot: Dictionary in slots:
		middle += MissionData.v3(slot.get("pos"))
	middle /= float(slots.size())
	var versus := str(net_start.get("mode", "coop")) == "versus"
	var corner := (maxi(0, Config.half_blocks() - 2) + 0.5) * Config.BLOCK_SPACING
	var sum := Vector3.ZERO
	var placed := 0
	for sq: Variant in Squads.squads():
		var p := int(sq.player)
		var loadout: Variant = _net_player_entry(p).get("loadout", [])
		var agents: Array = sq.agents
		for i in mini(slots.size(), agents.size()):
			var slot: Dictionary = slots[i]
			var pos := MissionData.v3(slot.get("pos"))
			var want: Vector3
			if versus:
				var s: Vector2 = NET_VERSUS_SIGNS[(p - 1) % NET_VERSUS_SIGNS.size()]
				want = Vector3(s.x * corner, 0.1, s.y * corner) + (pos - middle)
			else:
				var off: Vector3 = NET_COOP_OFFSETS[(p - 1) % NET_COOP_OFFSETS.size()]
				want = pos + off
			var spot: Vector3 = mission_runner._street_spot(want) if mission_runner != null else navigation.closest_point(want)
			var agent = agents[i]
			agent.global_position = spot
			agent.velocity = Vector3.ZERO
			agent.rotation.y = deg_to_rad(float(slot.get("yaw", 0.0)))
			if loadout is Array and i < (loadout as Array).size() and (loadout as Array)[i] is Array:
				agent.set_loadout((loadout as Array)[i])
				if agent.loadout_limited:
					agent.weapon_name = agent.first_wieldable()
				agent.weapon_drawn = false
			_mode_ammo_caps(agent)   # ONSLAUGHT (2026-11-24), VERTRAG 9 (b): Tragegrenzen des Modus (Kampagne/Free Roam: ohne Wirkung)
			if sq == squad:
				sum += spot
				placed += 1
	if placed > 0:
		var center := sum / float(placed)
		camera_rig.position = Vector3(center.x, camera_rig.position.y, center.z)
		if Terrain.active:
			camera_rig.position.y = camera_rig.ground_under(center.x, center.z)
		_update_camera_floor()
	print("[NET] Startplätze gesetzt (%s), eigener Trupp um (%.1f | %.1f)" % ["VERSUS" if versus else "CO-OP",
		camera_rig.position.x, camera_rig.position.z])


## Versus 0.9 (E1) (2026-11-22): STARTPLÄTZE IM VERSUS (Vertrag scratchpad e1/VERTRAG.md 6.1/6.2, A9, R6, 2.3 Launcher; keine
## Zufallszahl, auf jedem Rechner gleich). Platz eines Spielers = Spieler − 1; im Seitentausch der Serie (START.series.swap) sind
## Spieler 1 und 2 vertauscht. MIT mp-Ebene (MpLayer.of, TYCHO DUEL): Agent i auf Startpunkt i seines Platzes (fehlt einer:
## NET_VERSUS_ROW neben dem letzten), Blick = yaw des Punkts, eingerastet wie _place_net_mission_squads – im Haus auf der Etage
## (runner._locate/_floor_spot + arrive_on_level), draußen _street_spot. OHNE mp-Ebene (OPEN CITY): Tabelle 6.1
## (MpTuning.versus_starts) + Lage des Missionsplatzes zur Mitte der Plätze, _street_spot, Blick zur Stadtmitte. Danach je Agent
## die Ausrüstung aus START und die Tragegrenzen des Modus (_mode_ammo_caps). Kamera auf den eigenen Trupp. false =
## mp_tuning.gd/mp_layer.gd fehlen – dann der alte Weg (_place_net_squads). Beide Skripte nur hier per load() (A22).
func _place_net_versus_squads(slots: Array) -> bool:
	var tuning := _net_versus_script(MP_TUNING_PATH)
	var layer := _net_versus_script(MP_LAYER_PATH)
	if tuning == null or layer == null:
		push_warning("Mehrspieler: %s oder %s fehlt – Versus-Startplätze nach der alten Eckformel" % [MP_TUNING_PATH, MP_LAYER_PATH])
		return false
	var mp: Variant = layer.call("of", mission)
	var with_layer := mp is Dictionary and not (mp as Dictionary).is_empty()
	if not with_layer and slots.is_empty():
		push_warning("Mehrspieler: Karte ohne Startplätze – Trupps bleiben, wo sie sind")
		return true
	var series_v: Variant = net_start.get("series")
	var swap: bool = series_v is Dictionary and (series_v as Dictionary).get("swap") == true
	var runner = mission_runner if mission_runner != null and is_instance_valid(mission_runner) else null
	var bases: Array = []
	var middle := Vector3.ZERO
	if not with_layer:
		var found: Variant = tuning.call("versus_starts", 2 * Config.half_blocks() + 1)
		bases = found if found is Array else []
		if bases.is_empty():
			return false
		for slot: Dictionary in slots:
			middle += MissionData.v3(slot.get("pos"))
		middle /= float(slots.size())
	var sum := Vector3.ZERO
	var placed := 0
	# PARTEIEN + GEFUEHL (E2) (2026-11-23), 5.1: k-ter Trupp eines Teams in Platzreihenfolge (OPEN CITY: Versatz quer zum Blick)
	var mate_k := {}
	var per_team := {}
	for sq: Variant in Squads.squads():
		var tk := int(sq.team)
		mate_k[int(sq.player)] = int(per_team.get(tk, 0))
		per_team[tk] = int(per_team.get(tk, 0)) + 1
	var mate_m := float(tuning.get_script_constant_map().get("OPEN_CITY_MATE_M", 6.0))
	var e2_starts := 0
	var e2_bases := 0
	for sq: Variant in Squads.squads():
		var p := int(sq.player)
		var side := p - 1
		if swap and (p == 1 or p == 2):
			side = 2 - p   # A9: Spiel 2 getauscht, Spiel 3 wieder getauscht
		var loadout: Variant = _net_player_entry(p).get("loadout", [])
		var agents: Array = sq.agents
		# PARTEIEN + GEFUEHL (E2) (2026-11-23), 5.1: START trägt je Platz die Startpunkte ("starts", Reihen rechnet build_start) bzw. die
		# Basis ("base", OPEN CITY) – dann ohne Seitentausch und ohne die Reihenformel +x. Ohne beides: der E1-Weg unten.
		var entry := _net_player_entry(p)
		var got_e2: Array = []
		if entry.get("starts") is Array and not (entry.get("starts") as Array).is_empty():
			got_e2 = _place_versus_starts(sq, entry.get("starts"), loadout, runner)
			e2_starts += 1
		elif not with_layer and entry.has("base"):
			var base_pos: Vector3 = bases[int(entry.get("base", 0)) % bases.size()]
			got_e2 = _place_versus_base(sq, base_pos, int(mate_k.get(p, 0)), mate_m, slots, middle, loadout, runner)
			e2_bases += 1
		if not got_e2.is_empty():
			if sq == squad:
				sum += got_e2[0]
				placed += int(got_e2[1])
			continue
		var points: Array = []
		if with_layer:
			var got: Variant = layer.call("slot_starts", mission, side)
			points = got if got is Array else []
			if points.is_empty():
				push_warning("Mehrspieler: mp-Ebene ohne Platz %d – Trupp von Spieler %d bleibt stehen" % [side + 1, p])
				continue
		var count := agents.size() if with_layer else mini(slots.size(), agents.size())
		for i in count:
			var agent = agents[i]
			var spot: Vector3
			var where: Dictionary = {}
			if with_layer:
				var k := mini(i, points.size() - 1)
				var point: Dictionary = points[k]
				var pos: Vector3 = point["pos"]
				if i > k:
					pos += Vector3(NET_VERSUS_ROW * float(i - k), 0.0, 0.0)
				if runner != null:
					where = runner._locate(pos)
					spot = runner._floor_spot(where, pos) if not where.is_empty() else runner._street_spot(pos)
				else:
					spot = navigation.closest_point(pos)
				agent.rotation.y = deg_to_rad(float(point["yaw"]))
			else:
				var slot: Dictionary = slots[i]
				var base: Vector3 = bases[side % bases.size()]
				var want := Vector3(base.x, 0.1, base.z) + (MissionData.v3(slot.get("pos")) - middle)
				spot = runner._street_spot(want) if runner != null else navigation.closest_point(want)
				# Blick zur Stadtmitte (walker: vorn = -Z, rotation.y = atan2(-dir.x, -dir.z))
				agent.rotation.y = atan2(spot.x, spot.z) if Vector2(spot.x, spot.z).length() > 0.5 \
					else deg_to_rad(float(slot.get("yaw", 0.0)))
			agent.global_position = spot
			agent.velocity = Vector3.ZERO
			if loadout is Array and i < (loadout as Array).size() and (loadout as Array)[i] is Array:
				agent.set_loadout((loadout as Array)[i])
				if agent.loadout_limited:
					agent.weapon_name = agent.first_wieldable()
				agent.weapon_drawn = false
			_mode_ammo_caps(agent)   # EIN REGELWERK (E-R) (2026-11-23), M8: Tragegrenzen des Modus (Modes.ammo_cap)
			# Spieler 1 auf seinem ersten Platz steht beim Host schon dort, wo _place_squad des Runners ihn im Haus angemeldet hat
			if not where.is_empty() and not (p == 1 and side == 0 and sq == squad):
				interiors.arrive_on_level(agent, where["entry"], int(where["level"]))
			if sq == squad:
				sum += spot
				placed += 1
	if placed > 0:
		var center := sum / float(placed)
		camera_rig.position = Vector3(center.x, camera_rig.position.y, center.z)
		if Terrain.active:
			camera_rig.position.y = camera_rig.ground_under(center.x, center.z)
		_update_camera_floor()
	print("[NET] Startplätze gesetzt (VERSUS, %s%s), eigener Trupp um (%.1f | %.1f)" % ["mp-Ebene" if with_layer else
		"Tabelle 6.1", ", Seiten getauscht" if swap and e2_starts + e2_bases == 0 else "", camera_rig.position.x,
		camera_rig.position.z])
	if e2_starts + e2_bases > 0:
		print("[NET] E2-Startplätze aus START: %d Trupps über starts, %d über base (OPEN CITY, Versatz %.1f m)" % [e2_starts,
			e2_bases, mate_m])
	return true


## PARTEIEN + GEFUEHL (E2) (2026-11-23), 5.1: Agent i des Trupps auf START.players[i].starts[i] ({pos, yaw, level öffentlich};
## fehlt einer: der letzte) – eingerastet wie der E1-Weg (im Haus runner._locate/_floor_spot + arrive_on_level, draußen _street_spot),
## Blick = yaw. arrive_on_level nur, wenn der Agent dort noch nicht angemeldet ist (der eigene Trupp des Hosts steht nach _place_squad
## des Runners womöglich schon im Haus). Rückgabe [Summe der Plätze, Zahl] für die Kamera.
func _place_versus_starts(sq, starts: Array, loadout: Variant, runner) -> Array:
	const Levels = preload("res://scripts/world/levels.gd")
	var sum := Vector3.ZERO
	var placed := 0
	var off_level := 0
	var agents: Array = sq.agents
	for i in agents.size():
		var agent = agents[i]
		var st: Variant = starts[mini(i, starts.size() - 1)]
		var sd: Dictionary = st if st is Dictionary else {}
		var pos := MissionData.v3(sd.get("pos"))
		var level := Levels.from_public(int(sd.get("level", 0)))
		var where: Dictionary = {}
		var spot: Vector3
		if runner != null:
			where = runner._locate(pos)
			spot = runner._floor_spot(where, pos) if not where.is_empty() else runner._street_spot(pos)
		else:
			spot = navigation.closest_point(pos)
		if not where.is_empty() and int(where["level"]) != level:
			off_level += 1
		agent.rotation.y = deg_to_rad(float(sd.get("yaw", 0.0)))
		agent.global_position = spot
		agent.velocity = Vector3.ZERO
		_net_versus_kit(agent, loadout, i)
		if not where.is_empty() and not (interiors.building_of(agent) == where["entry"] \
				and interiors.floor_of(agent) == int(where["level"])):
			interiors.arrive_on_level(agent, where["entry"], int(where["level"]))
		sum += spot
		placed += 1
	if off_level > 0:
		push_warning("Mehrspieler: %d Startpunkte von Spieler %d liegen auf einer anderen Ebene als angegeben" % [off_level,
			int(sq.player)])
	return [sum, placed]


## PARTEIEN + GEFUEHL (E2) (2026-11-23), 5.1 – OPEN CITY: Basis = MpTuning.versus_starts[START.players[i].base] (Tabelle 6.1), der
## k-te Trupp eines Teams um OPEN_CITY_MATE_M · k quer zur Blickrichtung (Basis → Stadtmitte) versetzt; sonst wie der E1-Weg (Lage des
## Missionsplatzes zur Mitte der Plätze, _street_spot, Blick zur Stadtmitte). Rückgabe [Summe der Plätze, Zahl] für die Kamera.
func _place_versus_base(sq, base: Vector3, k: int, mate_m: float, slots: Array, middle: Vector3, loadout: Variant,
		runner) -> Array:
	var look := Vector3(-base.x, 0.0, -base.z)
	var across := Vector3(-look.z, 0.0, look.x).normalized() if look.length() > 0.5 else Vector3.RIGHT
	var shift := across * mate_m * float(k)
	var sum := Vector3.ZERO
	var placed := 0
	var agents: Array = sq.agents
	for i in mini(slots.size(), agents.size()):
		var agent = agents[i]
		var slot: Dictionary = slots[i]
		var want := Vector3(base.x, 0.1, base.z) + (MissionData.v3(slot.get("pos")) - middle) + shift
		var spot: Vector3 = runner._street_spot(want) if runner != null else navigation.closest_point(want)
		# Blick zur Stadtmitte (walker: vorn = -Z, rotation.y = atan2(-dir.x, -dir.z))
		agent.rotation.y = atan2(spot.x, spot.z) if Vector2(spot.x, spot.z).length() > 0.5 \
			else deg_to_rad(float(slot.get("yaw", 0.0)))
		agent.global_position = spot
		agent.velocity = Vector3.ZERO
		_net_versus_kit(agent, loadout, i)
		sum += spot
		placed += 1
	return [sum, placed]


## PARTEIEN + GEFUEHL (E2): Ausrüstung je Agent aus START (wie der E1-Weg) und die Tragegrenzen des Modus
func _net_versus_kit(agent, loadout: Variant, i: int) -> void:
	if loadout is Array and i < (loadout as Array).size() and (loadout as Array)[i] is Array:
		agent.set_loadout((loadout as Array)[i])
		if agent.loadout_limited:
			agent.weapon_name = agent.first_wieldable()
		agent.weapon_drawn = false
	_mode_ammo_caps(agent)   # EIN REGELWERK (E-R) (2026-11-23), M8: Tragegrenzen des Modus (Modes.ammo_cap)


## Versus 0.9 (E1) (2026-11-22), R6 und Launcher (Vertrag e1 2.3): jede Munition mit Deckel (Modes.ammo_cap ≥ 0) auf
## mini(Vorrat, Deckel) – Medikit 2 statt 3 Ladungen, Launcher 4 statt 8 Raketen. FÜLLPUNKT: Der Vorrat ist sonst LAZY (kein Eintrag
## in agent.ammo = voll, walker.ammo; combat._ammo_left/item_count lesen get(id, voll)) – hier steht er danach ausdrücklich drin,
## also sieht jeder Leser den Deckel, und kein späterer Füllpunkt hebt ihn wieder an. Kachel neu (weapon_changed).
## EIN REGELWERK (E-R) (2026-11-23), M8: Tragegrenze ist Zugang des Modus (Modes.ammo_cap(game_mode, id); −1 = kein Deckel) – umbenannt aus
## _net_versus_caps, ohne versus_rules.gd. Kampagne/Free Roam: keine Grenzen (die Funktion änderte nichts).
func _mode_ammo_caps(agent) -> void:
	var ids: Array = []
	for v: Variant in agent.loadout:
		ids.append(str(v))
	for k: Variant in agent.ammo.keys():
		if not ids.has(str(k)):
			ids.append(str(k))
	var changed := false
	for id: Variant in ids:
		var cap := Modes.ammo_cap(game_mode, str(id))
		if cap < 0:
			continue
		var left := mini(int(agent.ammo.get(str(id), WeaponStats.full_ammo(str(id)))), cap)
		if not agent.ammo.has(str(id)) or int(agent.ammo[str(id)]) != left:
			agent.ammo[str(id)] = left
			changed = true
	if changed:
		agent.weapon_changed.emit()


## Versus 0.9 (E1) (2026-11-22): Skript per load() – nur aus Versus-Zweigen (A22); null, wenn es fehlt oder nicht lädt
func _net_versus_script(path: String) -> Script:
	if not ResourceLoader.exists(path):
		return null
	var s: Variant = load(path)
	return s if s is Script and (s as Script).can_instantiate() else null


## Multiplayer Stufe 4 (2026-11-18): STARTPLÄTZE IN EINER KOOP-MISSION (VERTRAG mp4 3.2, keine Zufallszahl, auf jedem Rechner gleich).
## Reihe = letzter minus erster Platz (waagerecht; < 0,5 m: x), seitlich dazu je Spieler NET_MISSION_SIDE[p-1]. Spieler 1 steht
## wörtlich auf den Plätzen der Mission (wie _place_squad). Spieler p >= 2: eingerastet wie _place_squad – im selben Haus und auf
## derselben Etage wie der Platz _floor_spot, beide im Freien _street_spot; sonst (anderes Haus/Etage, ins Haus hinein oder hinaus,
## eingerastet > NET_MISSION_SNAP neben dem Wunsch) knapp NET_MISSION_FALLBACK neben dem Platz, auf dessen Ebene eingerastet. Blick wie
## der Platz, Ausrüstung aus START (Kampagnenmission: Gürtel-Ladungen der Marken, runner.net_apply_belt), Slot-Haltung für Platz i
## JEDES Trupps. Kamera auf den eigenen Trupp.
func _place_net_mission_squads(slots: Array) -> void:
	var runner = mission_runner
	var first := MissionData.v3((slots[0] as Dictionary).get("pos"))
	var last := MissionData.v3((slots[slots.size() - 1] as Dictionary).get("pos"))
	var row := Vector3(last.x - first.x, 0.0, last.z - first.z)
	if row.length() < 0.5:
		row = Vector3(1.0, 0.0, 0.0)
	var side := Vector3(-row.z, 0.0, row.x).normalized()
	var campaign := str(mission.get("campaign", MissionData.CAMPAIGN_NONE)) != MissionData.CAMPAIGN_NONE
	var sum := Vector3.ZERO
	var placed := 0
	var fallbacks := 0
	for sq: Variant in Squads.squads():
		var p := int(sq.player)
		var loadout: Variant = _net_player_entry(p).get("loadout", [])
		var agents: Array = sq.agents
		var off: float = NET_MISSION_SIDE[(p - 1) % NET_MISSION_SIDE.size()]
		for i in mini(slots.size(), agents.size()):
			var slot: Dictionary = slots[i]
			var agent = agents[i]
			var pos := MissionData.v3(slot.get("pos"))
			var home: Dictionary = runner._locate(pos)
			var base: Vector3 = runner._floor_spot(home, pos) if not home.is_empty() else runner._street_spot(pos)
			var spot := base
			var where: Dictionary = home
			if p != 1 and off != 0.0:
				var want := pos + side * off
				var at: Dictionary = runner._locate(want)
				var ok := false
				if not at.is_empty() and not home.is_empty() and at["entry"] == home["entry"] \
						and int(at["level"]) == int(home["level"]):
					spot = runner._floor_spot(at, want)
					ok = true
				elif at.is_empty() and home.is_empty():
					spot = runner._street_spot(want)
					ok = true
				if ok and Vector2(spot.x - want.x, spot.z - want.z).length() > NET_MISSION_SNAP:
					ok = false
				if not ok:
					var near := pos + side * NET_MISSION_FALLBACK * signf(off)
					spot = runner._floor_spot(home, near) if not home.is_empty() else runner._street_spot(near)
					fallbacks += 1
			agent.global_position = spot
			agent.velocity = Vector3.ZERO
			agent.rotation.y = deg_to_rad(float(slot.get("yaw", 0.0)))
			if loadout is Array and i < (loadout as Array).size() and (loadout as Array)[i] is Array:
				var list: Array = (loadout as Array)[i]
				agent.set_loadout(list)
				if agent.loadout_limited:
					agent.weapon_name = agent.first_wieldable()
				agent.weapon_drawn = false
				if campaign:
					runner.net_apply_belt(agent, list)
			if slot.has("stance"):
				agent.stance = float(slot["stance"])
			# Spieler 1 auf dem Rechner des Hosts hat _place_squad schon im Haus angemeldet (dieselbe Stelle)
			if not where.is_empty() and not (p == 1 and sq == squad):
				interiors.arrive_on_level(agent, where["entry"], int(where["level"]))
			if sq == squad:
				sum += spot
				placed += 1
	if placed > 0:
		var center := sum / float(placed)
		camera_rig.position = Vector3(center.x, camera_rig.position.y, center.z)
		if Terrain.active:
			camera_rig.position.y = camera_rig.ground_under(center.x, center.z)
		_update_camera_floor()
	print("[NET] Startplätze der Mission gesetzt (%d Trupps, %d Ausweichplätze), eigener Trupp um (%.1f | %.1f)" % [
		Squads.count(), fallbacks, camera_rig.position.x, camera_rig.position.z])


## BEREIT-SCHRANKE nach dem Aufdecken: der Sitzung melden, dass die eigene Welt steht, „WAITING FOR PLAYER 2 …“ zeigen und auf
## GO warten (der Host schickt es, sobald alle bereit sind; beide heben die Feuerpause im selben Augenblick auf). Bis dahin
## bleiben Eingabe und Feuerpause; Esc → Pause → MAIN MENU bricht das Warten ab. Ist die Schranke schon entschieden (GO kam im
## selben Aufruf, oder die Verbindung riss im Stadtbau), gilt resolved/resolved_ok/last_failure der Sitzung. Ohne GO:
## mission_hud.net_lost mit dem Grund.
func _net_barrier(locked_here: bool) -> void:
	var net = net_session()
	var ok := false
	var reason := _net_lost_reason
	if net != null:
		net.call("world_ready")
		if net_hud != null and is_instance_valid(net_hud):
			net_hud.call("set_waiting", true)
		if bool(net.get("resolved")):
			ok = bool(net.get("resolved_ok"))
			reason = str(net.get("last_failure"))
		else:
			var result: Variant = await net.start_resolved
			if result is Array and (result as Array).size() >= 2:
				ok = bool(result[0])
				reason = str(result[1])
			elif result is bool:
				ok = result
	if not is_inside_tree():
		return
	if net_hud != null and is_instance_valid(net_hud):
		net_hud.call("set_waiting", false)
	if mission_hud != null and is_instance_valid(mission_hud) and mission_hud.get("_leaving") == true:
		return   # der Spieler hat selbst verlassen (Esc → MAIN MENU/QUIT): kein „CONNECTION LOST“ über seinen eigenen Abgang
	if not ok:
		if reason == "":
			reason = _net_lost_reason if _net_lost_reason != "" else NET_TXT_LOST
		print("[NET] Schranke ohne GO: %s" % reason)
		if mission_hud != null and is_instance_valid(mission_hud):
			mission_hud.call("net_lost", reason)
		return
	_net_go = true
	# Eingabe frei wie im Einzelspieler (nur selbst gesperrt wird selbst freigegeben). Steht gerade das Pausenmenü, übernimmt es
	# die Sperre und gibt sie beim Schließen frei (mission_hud.net_hold_lock).
	if locked_here and input_locked:
		if not (mission_hud != null and bool(mission_hud.call("net_hold_lock"))):
			set_input_locked(false)
	print("[NET] GO %d" % int(Time.get_unix_time_from_system() * 1000.0))
	_net_make_match_nodes()   # Multiplayer Stufe 4 (2026-11-18): Kassen je Spieler, Versus-Partie – vor Abgleich und Missionsbeginn
	# Multiplayer Stufe 2: Abgleich – Host: Replikator VOR dem Missionsbeginn; Mitspieler: die ganze Puppen-Welt samt Missionsbeginn
	# (_net_client_world, Schritt 6) – dann hier nichts mehr
	_net_start_replication()
	if net_client:
		return
	if mission_runner != null:
		mission_runner.begin()   # hebt im selben Augenblick die Feuerpause auf (release_hold_fire)
	else:
		release_hold_fire()
		if free_goal != null and is_instance_valid(free_goal):
			free_goal.begin()


# ==============================================================================
#  MULTIPLAYER STUFE 2 (2026-11-18): Abgleich-Kern – Replikatoren und die Puppen-Welt des Mitspielers
# ==============================================================================

## Multiplayer Stufe 4 (2026-11-18): bei GO (beide Rollen) NetWallets (PROFIL) und – nur VERSUS – MatchVersus (VERSUS) unter main,
## je setup(main, net); Felder net_wallets/net_match. Erst ab GO: Davor entsteht aus der Wirtschaft nichts (VERTRAG mp4 6, ZEITPUNKT).
## Versus 0.9 (E1) (2026-11-22), A1 – im Versus nach NetWallets in FESTER Reihenfolge, alle über _net_make_node (setup(main, net)):
## (1) MatchVersus → net_match (liest in setup main.versus_combat), (2) nur Host MatchLog → match_log (liest net_match +
## versus_combat in setup). Außerhalb des Versus bleiben beide null; fehlt ein Skript, bleibt sein Feld null (Warnung in _net_make_node).
## EIN REGELWERK (E-R) (2026-11-23): CombatRules und CombatMarks entstehen nicht mehr hier, sondern in JEDEM Spiel am Ende von _build_world (Aliase
## versus_combat/versus_marks stehen bei GO schon). Nach MatchVersus hängt sich CombatMarks an die Partie (attach_match: ab dann
## verteilt MatchVersus Sperre/Warnung/Rückblick nebelgerecht).
func _net_make_match_nodes() -> void:
	var net = net_session()
	net_wallets = _net_make_node(NET_WALLETS_PATH, "NetWallets", net)
	# ONSLAUGHT (2026-11-24), VERTRAG 9 (a): im Wellenmodus (START mode bleibt "coop") derselbe Partie-Knoten-Platz mit MatchOnslaught
	# (Pfad und Name nach Modus in EINER Zuweisung) + MatchVoice – kein MatchLog, keine TeamMarks, keine Computergegner, kein attach_match
	var ons := game_mode == Modes.ONSLAUGHT
	if net_mode == "versus" or ons:
		net_match = _net_make_node(MATCH_ONSLAUGHT_PATH if ons else MATCH_VERSUS_PATH, "MatchOnslaught" if ons else "MatchVersus", net)
		if not ons and combat_marks != null and is_instance_valid(combat_marks) and net_match != null:
			combat_marks.attach_match(net_match)   # EIN REGELWERK (E-R) (2026-11-23)
		if not net_client and not ons:
			match_log = _net_make_node(MATCH_LOG_PATH, "MatchLog", net)
		# PARTEIEN + GEFUEHL (E2) (2026-11-23), 5.1/6.4/6.6: Bodenring der Verbündeten und Ansager – beide Rollen, NACH MatchVersus
		# (MatchVoice holt ihn selbst über den Knotennamen „MatchVersus“); fehlt ein Skript, bleibt das Feld null
		if not ons:
			team_marks = _net_make_node(TEAM_MARKS_PATH, "TeamMarks", net)
		match_voice = _net_make_node(MATCH_VOICE_PATH, "MatchVoice", net)
		if not ons:
			_make_bots(net)   # VS PC 1.0 (E3) (2026-11-23), 2.2: Computergegner – NACH MatchVoice, nur wo gerechnet wird


## VS PC 1.0 (E3) (2026-11-23), 2.2 – COMPUTERGEGNER bei GO (wörter-frei): nur wo die Regeln gerechnet werden (combat_rules != null);
## verbindet EINMAL das Signal computer_takes_over der Partie („MatchVersus“) mit _on_bots_takeover und legt mit einem CPU-Platz in
## START sofort den Knoten „Bots“ an. Ohne CPU-Platz entsteht nichts (der Director kommt dann erst bei einer Übernahme).
func _make_bots(net) -> void:
	if combat_rules == null:
		return
	_add_hq_zones()   # E4a (2026-11-23), Vertrag e4 5.1: Zentralen in den Lagegraphen – bei GO, VOR den Computergegnern
	var mv: Node = get_node_or_null("MatchVersus")
	if mv != null and mv.has_signal("computer_takes_over") and not mv.is_connected("computer_takes_over", _on_bots_takeover):
		mv.connect("computer_takes_over", _on_bots_takeover)
	if _start_has_bot():
		_make_bots_now(net)


## VS PC 1.0 (E3) (2026-11-23), 2.2: Knoten „Bots“ (bot_director.gd per load() über _net_make_node, setup(main, net)) – höchstens einmal
func _make_bots_now(net) -> void:
	if bots != null and is_instance_valid(bots):
		return
	bots = _net_make_node(BOTS_PATH, "Bots", net)


## E4a (2026-11-23), Vertrag e4 5.1 – ZENTRALEN IN DEN LAGEGRAPHEN (wörter-frei, nur wo gerechnet wird): Der Kartenleser kennt sie beim
## Lesen oft noch nicht (K11: Gründung nach der Bereitmeldung) – main reicht faction_squads.hq_marks() bei GO EINMAL an
## tac_graph.add_hq_zones (reine Daten). Steht bei GO noch keine Zentrale, trägt die 2-Hz-Prüfung in _process sie nach, sobald eine
## steht (höchstens HQ_ZONES_WAIT_MS lang). Ohne Lagegraphen (kein Leser) nichts; alles über has_method/call.
func _add_hq_zones() -> void:
	_hq_zones_until = Time.get_ticks_msec() + HQ_ZONES_WAIT_MS
	if _try_hq_zones():
		_hq_zones_until = 0


## E4a (2026-11-23), 5.1: true = erledigt (übergeben oder nichts zu tun), false = noch keine Zentrale gegründet
func _try_hq_zones() -> bool:
	if tac_graph == null or not (tac_graph is Object) or not is_instance_valid(tac_graph) \
			or not (tac_graph as Object).has_method("add_hq_zones"):
		return true
	if faction_squads == null or not is_instance_valid(faction_squads) or not faction_squads.has_method("hq_marks"):
		return true
	var marks: Variant = faction_squads.call("hq_marks")
	if not (marks is Array) or (marks as Array).is_empty():
		return false
	(tac_graph as Object).call("add_hq_zones", marks)
	print("[CITY] Zentralen im Lagegraphen: %d" % (marks as Array).size())
	return true


## VS PC 1.0 (E3) (2026-11-23), 2.2 – ÜBERNAHME (KONZEPT 6.6): ein Spieler ging, sein Team spielt weiter. Gibt es noch keinen Knoten
## „Bots“, legt main ihn an und ruft take_over(player); gibt es ihn schon, hört der Director das Signal selbst (kein Doppelruf).
func _on_bots_takeover(player: int) -> void:
	if combat_rules == null:
		return
	if bots != null and is_instance_valid(bots):
		return
	_make_bots_now(net_session())
	if bots != null and is_instance_valid(bots) and bots.has_method("take_over"):
		bots.call("take_over", player)


## VS PC 1.0 (E3) (2026-11-23), 2.2: kann ein Platz übernommen werden? = ein Team in START hat ≥ 2 Plätze (dann rechnet der Kartenleser
## und die Computergegner werden vorgeladen, auch ohne CPU-Platz)
func _takeover_possible() -> bool:
	var list: Variant = net_start.get("players")
	if not (list is Array):
		return false
	var per_team := {}
	for e: Variant in (list as Array):
		if not (e is Dictionary):
			continue
		var p := int((e as Dictionary).get("player", 0))
		var t := int((e as Dictionary).get("team", p))
		per_team[t] = int(per_team.get(t, 0)) + 1
	# VS PC 1.0 (E3) (2026-11-23), Integration: nur mit ≥ 2 Teams (im Koop steht alles in Team 1 – dort gibt es keine Übernahme)
	if per_team.size() < 2:
		return false
	# E4a (2026-11-23), Vertrag e4 3.1 (KONZEPT 6.6): mit ≥ 3 Seiten (FFA, auch Einzelplätze) übernimmt ebenfalls eine CPU – Regel nach SEITE
	if per_team.size() >= 3 or int(net_start.get("sides", 0)) >= 3:
		return true
	for t in per_team.keys():
		if int(per_team[t]) >= 2:
			return true
	return false


## EIN REGELWERK (E-R) (2026-11-23): Regelknoten (CombatRules, CombatMarks) per load() als Kind von main, setup(main, Sitzung oder null) – in JEDEM
## Spiel. Fehlt das Skript oder lädt es nicht: Warnung, null (das Spiel läuft ohne diesen Knoten weiter, die Felder bleiben null).
func _make_rules_node(path: String, node_name: String) -> Node:
	var script: Variant = load(path) if ResourceLoader.exists(path) else null
	if not (script is Script) or not (script as Script).can_instantiate():
		push_warning("Regelwerk: %s fehlt oder lädt nicht – ohne %s" % [path, node_name])
		return null
	var node: Node = (script as Script).new()
	node.name = node_name
	add_child(node)
	if node.has_method("setup"):
		node.call("setup", self, net_session())
	return node


## EIN REGELWERK (E-R) (2026-11-23), M15 – SEITEN-NEBEL als Seitenregel: sides_fog = der Modus erlaubt Nebel (Modes "fog") und es gibt mindestens zwei
## Seiten (Squads.side_count). Beide Rollen: Häuser (interiors.sides_fog) und Kiosktreppen (passages.sides_fog) öffnen dann nur
## eigene oder sichtbare Agenten; die Blutspur im Nebel (gore.vs_fog) nur, wo die Regeln gerechnet werden (combat_rules, nicht beim
## Mitspieler). Den Nebelfilter selbst (Metas net_fog) setzt in E-R weiter nur MatchVersus – ohne ihn bleibt sides_fog ohne Wirkung.
## Gerufen in _build_world (Etagenleben, nach CombatRules) und bei jedem squads_changed des Registers. Einzelspieler, Koop: eine
## Seite → false wie bisher. Liest nur, kein Würfel; null-sicher (auch beim Abbau der Szene).
func _apply_sides_fog() -> void:
	sides_fog = Modes.allows(game_mode, "fog") and Squads.side_count() >= 2
	if interiors != null and is_instance_valid(interiors):
		interiors.sides_fog = sides_fog
	if passages != null and is_instance_valid(passages):
		passages.set("sides_fog", sides_fog)
	if combat != null and is_instance_valid(combat) and combat.gore != null and is_instance_valid(combat.gore):
		combat.gore.set("vs_fog", sides_fog and combat_rules != null)


## EIN REGELWERK (E-R) (2026-11-23), M10: gewählte POLICE CHECKS – mit START (Mehrspieler) dessen options.police_checks (Lobby), sonst die Menüwahl
## FREE ROAM (Engine-Meta sw2_police_checks, main_menu); "" = keine Wahl. Ob die Wahl gilt (police_pick) und gültig ist, prüft
## Modes.police_checks – in der Kampagne und im kurzen Versus gilt immer die Vorgabe des Modus.
func _police_pick() -> String:
	if not net_start.is_empty():
		var opts: Variant = net_start.get("options")
		return str((opts as Dictionary).get("police_checks", "")) if opts is Dictionary else ""
	return str(Engine.get_meta("sw2_police_checks")) if Engine.has_meta("sw2_police_checks") else ""


func _net_make_node(path: String, node_name: String, net) -> Node:
	var script: Variant = load(path) if ResourceLoader.exists(path) else null
	if not (script is Script) or not (script as Script).can_instantiate():
		push_warning("Mehrspieler: %s fehlt oder lädt nicht" % path)
		return null
	var node: Node = (script as Script).new()
	node.name = node_name
	add_child(node)
	if node.has_method("setup"):
		node.call("setup", self, net)
	return node


## Nach GO (aus _net_barrier, vor dem Missionsbeginn): Host – Knoten „ReplicationHost“ (MANIFEST, Start-SPAWNs, Schnappschüsse);
## Mitspieler – _net_client_world (Säubern, Puppen, Systeme aus, „ReplicationClient“, Missionsbeginn). Nur hier wird ein
## Replikator-Skript geladen (load, nie preload): Ohne Sitzung kommt niemand hierher.
func _net_start_replication() -> void:
	var net = net_session()   # untypisiert (Parse unabhängig vom Stand von net_session.gd)
	if net == null:
		push_warning("Mehrspieler: keine Sitzung bei GO – kein Abgleich")
		if net_client:
			_net_client_begin()
		return
	if net_client:
		_net_client_world(net)
	elif net_local:
		print("[NET] lokale Sitzung – kein Abgleich")   # PARTEIEN + GEFUEHL (E2) (2026-11-23): VS PC ohne Peer, kein ReplicationHost
	else:
		_net_make_replicator(REPLICATION_HOST_PATH, "ReplicationHost", net)


## Replikator anlegen: Skript laden, Knoten unter main, setup(main, net), bei der Sitzung anmelden (sie gibt gepufferte
## Nachrichten sofort weiter). null, wenn das Skript fehlt oder nicht lädt (Warnung – das Spiel läuft dann ohne Abgleich).
func _net_make_replicator(path: String, node_name: String, net) -> Node:
	var script: Variant = load(path) if ResourceLoader.exists(path) else null
	if not (script is Script) or not (script as Script).can_instantiate():
		push_warning("Mehrspieler: %s fehlt oder lädt nicht – kein Abgleich" % path)
		return null
	var node: Node = (script as Script).new()
	node.name = node_name
	add_child(node)
	if node.has_method("setup"):
		node.call("setup", self, net)
	net_replicator = node
	if net != null and net.has_method("attach_replicator"):
		net.call("attach_replicator", node)
	return node


## PUPPEN-WELT DES MITSPIELERS (VERTRAG 4.1), streng in dieser Reihenfolge und in EINEM Aufruf:
## 1. Säubern: Figuren und Wagen, die HIER im Spiel entstanden sind (Spiel-ID oder keine ID: Garnisonen, Posten, Etagenleute,
##    Missionsfiguren, Ersatzwagen …), sind weg – der Host schickt seine als SPAWN, die Aufbau-IDs gelten auf beiden Rechnern.
## 2. Lokale Spiel-IDs ab jetzt mit Bit 30 (NetIds.set_client_local) – was trotzdem noch lokal entsteht, erkennt der Wächter.
## 3. Alles Bewegliche wird Puppe: alle Figuren, die Agenten ALLER Trupps, der Verkehr samt Flugwagen.
## 4. Systeme aus, die Figuren/Wagen erzeugen, bewegen oder entscheiden (NET_CLIENT_OFF, Tabelle VERTRAG 3.4); Signale trennen,
##    über die die Etagen Leute erzeugen (floor_life) bzw. Zeugen Alarm schlagen (bystanders).
## 5. Replikator „ReplicationClient“ (Schnappschüsse, SPAWN/DESPAWN/STATE/MANIFEST, Sicht an den Host).
## 6. Missionsbeginn wie bisher (Feuerpause aus, Banner), danach Runner bzw. Ziel des freien Spiels aus – die Regeln rechnet der Host.
## Säubern bei GO statt Abschalten im Aufbau: Bis GO baut und schwingt der Mitspieler genau wie der Host (gleiche Zufallsfolgen).
func _net_client_world(net) -> void:
	var started := Time.get_ticks_usec()
	# 1. Säubern (Agenten nie – sie stehen nicht in crowd.pedestrians)
	var purged_people := -1
	var purged_cars := -1
	if crowd != null and crowd.has_method("puppet_purge_runtime"):
		purged_people = int(crowd.call("puppet_purge_runtime"))
	if traffic != null and traffic.has_method("puppet_purge_runtime"):
		purged_cars = int(traffic.call("puppet_purge_runtime"))
	else:
		push_warning("Mehrspieler: traffic.puppet_purge_runtime fehlt – Wagen des Mitspielers nicht gesäubert")
	# 2. Lokale Spiel-IDs mit Bit 30
	_net_static_call(NetIds, "set_client_local", [true])
	# 3. Puppen
	var puppets := 0
	var missing := 0
	var figures: Array = []
	if crowd != null:
		figures.append_array(crowd.pedestrians)
	figures.append_array(Squads.all_agents())
	for walker: Variant in figures:
		if not is_instance_valid(walker):
			continue
		if (walker as Object).has_method("set_puppet"):
			walker.call("set_puppet", true)
			puppets += 1
		else:
			missing += 1
	if missing > 0:
		push_warning("Mehrspieler: %d Figuren ohne set_puppet – sie laufen lokal weiter" % missing)
	if traffic != null and traffic.has_method("set_puppet_mode"):
		traffic.call("set_puppet_mode", true)
	else:
		push_warning("Mehrspieler: traffic.set_puppet_mode fehlt – lokaler Verkehr läuft weiter")
	if sky_cars != null and is_instance_valid(sky_cars) and sky_cars.has_method("set_puppet_mode"):
		sky_cars.call("set_puppet_mode", true)
	# 4. Systeme aus
	var off: Array[String] = _net_client_systems_off()
	# 5. Replikator
	var rep := _net_make_replicator(REPLICATION_CLIENT_PATH, "ReplicationClient", net)
	print("[NET] Puppen-Welt: %d Figuren und %d Wagen gesäubert, %d Puppen, %d Systeme aus, Replikator %s, %.1f ms" % [
		purged_people, purged_cars, puppets, off.size(), "ja" if rep != null else "FEHLT",
		(Time.get_ticks_usec() - started) / 1000.0])
	# 6. Missionsbeginn, danach Runner/Ziel aus
	_net_client_begin()


## Missionsbeginn beim Mitspieler (Schritt 6): begin() hebt die Feuerpause auf (release_hold_fire stellt die Systeme her, die
## _net_client_systems_off vorher auf AUS umgeschrieben hat – sie bleiben also aus) und zeigt das Banner; danach rechnet der Runner
## nichts mehr selbst (Regeln, Uhr, Ziele: Host).
func _net_client_begin() -> void:
	if mission_runner != null and is_instance_valid(mission_runner):
		# Multiplayer Stufe 4 (2026-11-18): Puppen-Runner statt DISABLED – er hört den Partie-Kanal des Hosts (Ziele, Meldungen,
		# Zwischensequenzen, Ende) und rechnet selbst nichts; DISABLED pausierte Ton und Tweens von cutscene_player/mission_audio
		mission_runner.net_puppet = true
		mission_runner.begin()
		return
	release_hold_fire()
	if free_goal != null and is_instance_valid(free_goal):
		free_goal.begin()
		free_goal.process_mode = Node.PROCESS_MODE_DISABLED


## Schritt 4: die Systeme der Tabelle VERTRAG 3.4 beim Mitspieler aus. Liefert die Namen der ausgeschalteten Knoten.
##   Verkehr/Flugwagen: Puppen-Modus (Schritt 3, WAGEN) – nicht hier.
##   crowd: nur set_process(false) – der Nachschub (Nachrücker, Shuttle-Bestellungen) steht; NICHT process_mode, denn die Figuren
##          sind seine Kinder (weicher Stoff, Puppen-Animation über den Replikator).
##   NET_CLIENT_OFF: PROCESS_MODE_DISABLED (stoppt _process/_physics_process samt Kindern und Timern). Steht ein System gerade in der
##          Feuerpause (_held_modes), wird sein gemerkter Zustand auf AUS umgeschrieben – sonst schaltete release_hold_fire es wieder an.
##   combat.stance (Aggressions-Regler): entscheidet selbst übers Feuern der Agenten – aus. combat selbst bleibt (Zielfüller, Laser).
##   NET_CLIENT_HIDE zusätzlich unsichtbar (seit Stufe 3b leer). Multiplayer Stufe 3b (2026-11-18): dazu NET_CLIENT_OFF_COMBAT
##          (combat.sentries/holes/razor/remote_bombs) aus, Puppen-Modus an Drohnen/Spinnen/Shuttles/Müllwagen und losen Körpern,
##          Minikarte/Kampfmodus zeigen die Drohnen-/Spinnen-Puppen wieder, power_grid.record_changed → power_repair getrennt.
##   Signale: interiors.door_passed/floor_changed → floor_life (Etagenleute, Personal) und door_passed → bystanders (Einbruch-Alarm).
func _net_client_systems_off() -> Array[String]:
	var names: Array[String] = []
	if crowd != null:
		crowd.set_process(false)
		names.append("crowd(_process)")
	var nodes: Array = []
	for key: String in NET_CLIENT_OFF:
		nodes.append(get(key))
	var stance: Variant = combat.get("stance") if combat != null else null
	nodes.append(stance)
	if combat != null:
		for key: String in NET_CLIENT_OFF_COMBAT:   # Multiplayer Stufe 3b (2026-11-18)
			nodes.append(combat.get(key))
	for v: Variant in nodes:
		if not (v is Node) or not is_instance_valid(v):
			continue
		var node := v as Node
		if _held_modes.has(node):
			_held_modes[node] = Node.PROCESS_MODE_DISABLED
		node.process_mode = Node.PROCESS_MODE_DISABLED
		names.append(str(node.name))
	for key: String in NET_CLIENT_HIDE:
		var shown: Variant = get(key)
		if shown is Node3D and is_instance_valid(shown):
			(shown as Node3D).visible = false
	# Multiplayer Stufe 3b (2026-11-18): Drohnen, Spinnen, Shuttles, Müllwagen als Puppen; lose Körper kinematisch
	for mod: Variant in [police_drones, spiders, dropships, garbage_trucks]:
		if mod is Object and is_instance_valid(mod) and (mod as Object).has_method("set_puppet_mode"):
			(mod as Object).call("set_puppet_mode", true)
	var props_v: Variant = null
	if combat != null and combat.get("destruction") is Object:
		props_v = (combat.get("destruction") as Object).get("props")
	if props_v is Object and is_instance_valid(props_v) and (props_v as Object).has_method("set_loose_puppet"):
		(props_v as Object).call("set_loose_puppet", true)
	if hud != null:
		for panel: Variant in [hud.minimap, hud.combat_mode]:
			if panel != null and is_instance_valid(panel):
				panel.set("drones", police_drones)   # Multiplayer Stufe 3b: die Puppen tragen Zustand/Lage (vorher null)
				panel.set("spiders", spiders)
	if interiors != null:
		_net_disconnect(interiors.door_passed, floor_life, "_on_door_passed")
		_net_disconnect(interiors.floor_changed, floor_life, "_on_floor_changed")
		_net_disconnect(interiors.door_passed, bystanders, "_on_door_passed")
	# Multiplayer Stufe 3b: sonst plante das ausgeschaltete power_repair Techniker über das Signal
	var grid := _net_power_grid()
	if grid != null and grid.has_signal("record_changed"):
		_net_disconnect(Signal(grid, "record_changed"), power_repair, "_on_record_changed")
	return names


## Verbindung signal → obj.method lösen, falls sie besteht (obj darf fehlen)
func _net_disconnect(sig: Signal, obj: Variant, method: String) -> void:
	if not (obj is Object) or not is_instance_valid(obj):
		return
	var target := Callable(obj as Object, method)
	if sig.is_connected(target):
		sig.disconnect(target)


## Statische Funktion eines fremden Skripts (Multiplayer-Parallelbau: Parse unabhängig von dessen Stand) – nur, wenn es sie gibt
func _net_static_call(script: Script, method: String, args: Array) -> void:
	for m: Dictionary in script.get_script_method_list():
		if str(m.get("name", "")) == method:
			script.callv(method, args)
			return
	push_warning("Mehrspieler: %s.%s fehlt" % [script.resource_path.get_file(), method])


## Im Briefing gewählte Ausrüstung in die Mission schreiben, BEVOR der Runner sie liest (mission_runner._place_squad):
## vier Listen von Waffen-Kennungen -> squad[i].weapons. Nur ein vollständiger Satz zählt (sonst bleibt die Mission,
## wie sie ist). Eine leere Liste bleibt leer – sie heißt dort "alles wie im freien Spiel". Neue Listen statt der
## übergebenen: Der Auftrag liegt am Engine-Singleton und könnte von woanders noch gelesen werden.
func _apply_loadout(loadout: Variant) -> void:
	if not (loadout is Array) or (loadout as Array).size() != 4:
		return
	for value: Variant in (loadout as Array):
		if not (value is Array):
			return
	var slots: Array = mission.get("squad", []) if mission.get("squad") is Array else []
	for i in mini(slots.size(), 4):
		if not (slots[i] is Dictionary):
			continue
		var ids: Array = []
		for id: Variant in (loadout[i] as Array):
			ids.append(str(id))
		(slots[i] as Dictionary)["weapons"] = ids


## E4a (2026-11-23), Vertrag e4 5.3 – FACTIONS: NEUTRAL (Regel nach MODUS + START-Option, beide Rollen gleich): Modus-Spalte
## city_factions "neutral" und START options.factions nicht "aligned" → die Stadt sieht JEDE Spielerseite als EUROCORP
## (PlayerFaction.set_city_override); sonst "" (echte Fraktionen). Aussehen, Absender und Teamfarbe bleiben die gewählte Fraktion
## (Squads.look_faction_of). Einzelspieler (Spalte "real"): "" – wie bisher.
func _apply_city_factions() -> void:
	var neutral := str(Modes.row(game_mode).get("city_factions", "real")) == "neutral"
	var opts: Variant = net_start.get("options")
	var aligned := opts is Dictionary and str((opts as Dictionary).get("factions", "")) == "aligned"
	PlayerFaction.set_city_override(PlayerFaction.EUROCORP if neutral and not aligned else "")
	if PlayerFaction.city_override != "":
		print("[CITY] FACTIONS: NEUTRAL – Stadtsicht %s (echte Fraktion bleibt im Aussehen)" % PlayerFaction.city_override)


## E4a (2026-11-23), Vertrag e4 5.4 – CITY-WAHL (nur in Modi mit Spalte city_pick, Wert aus START options.city = schon die wirksame
## Wahl nach der Seitenregel; beide Rollen gleich, nie nach Menschenzahl): VOR dem Stadtbau auf eine KOPIE der Weltwerte –
## mission["world"] wird durch die geänderte Kopie ersetzt (main hält seine eigene, frisch geladene Mission), damit alle Leser
## (_world_share, _police_enabled, Straßenszenen, mission_runner/mission_cover world.police) dieselben Werte sehen; die Lebens-Saat und
## alles Übrige bleiben. OFF: Passanten 0, Verkehr 0, Polizei aus, Straßenszenen leer (Straßenkriminalität aus: _build_world legt
## street_crime still). CALM von einer FULL-Karte: Passanten × 0,5, Verkehr × 0,5. Sonst (Wahl = Kartenvorgabe): Kartenwerte.
func _apply_city_option() -> void:
	_city_level = ""
	if not Modes.allows(game_mode, "city_pick"):
		return
	var opts: Variant = net_start.get("options")
	if not (opts is Dictionary) or not (opts as Dictionary).has("city"):
		return
	var level := str((opts as Dictionary).get("city", ""))
	var map_level := _map_city_default()
	if level != "off" and not (level == "calm" and map_level == "full"):
		return
	var world: Dictionary = {}
	if mission.get("world") is Dictionary:
		world = (mission["world"] as Dictionary).duplicate(true)
	if level == "off":
		world["civilians"] = 0.0
		world["traffic"] = 0.0
		world["police"] = false
		# E4a (2026-11-23), Integration (Gegenleser kosten 1): world.scenes bleibt in der Kopie (der Kartenleser S11 liest sie, sein
		# Cache kennt die Stadtwahl nicht) – die Straßenszenen schaltet bei OFF die Baustelle ab (_city_level, Szenen-Aufbau)
	else:
		world["civilians"] = clampf(float(world.get("civilians", 1.0)), 0.0, 1.0) * 0.5
		world["traffic"] = clampf(float(world.get("traffic", 1.0)), 0.0, 1.0) * 0.5
	mission["world"] = world
	_city_level = level
	print("[CITY] CITY %s auf der Karte (Vorgabe %s): Passanten %.2f, Verkehr %.2f, Polizei %s" % [level.to_upper(),
		map_level.to_upper(), float(world.get("civilians", 1.0)), float(world.get("traffic", 1.0)), str(world.get("police", true))])


## E4a (2026-11-23), 5.4: Stadtstufe der Karte (mp.defaults.city: "off"/"calm"/"full"); ohne mp-Ebene (OPEN CITY, Free Roam) "full"
func _map_city_default() -> String:
	var mp: Variant = mission.get("mp")
	var defaults: Variant = (mp as Dictionary).get("defaults") if mp is Dictionary else null
	if defaults is Dictionary:
		return str((defaults as Dictionary).get("city", "full"))
	return "full"


## Anteil des Stadtlebens aus der Mission (world.civilians / world.traffic, 0..1); im freien Spiel immer 1.
func _world_share(key: String) -> float:
	if mission.is_empty():
		return 1.0
	var world: Dictionary = mission.get("world", {})
	return clampf(float(world.get(key, 1.0)), 0.0, 1.0)


## MENSCHENDICHTE einer Mission (world.crowd, Nutzer 2026-10-28 zu ec01: „mach die Stadt etwas kleiner, aber mehr Menschen“):
## Faktor auf den Passantenvorrat der freien Karte und auf die freien Bürger im Bild (city_life.set_crowd). 1 = wie bisher;
## auf FREIEN Karten (alle Story-Missionen) wirkt nur der Vorrat: life_pois kennt dort keine Türen, der Nachschub ins Bild
## holt niemanden heraus (gemessen ec01: 54-mal „feed:no_door“) – die Leute im Bild folgen allein der Passantendichte.
## civilians bleibt der Anteil 0..1 (leere Stadt), crowd macht eine belebte Stadt dichter. Der Bildzeit-Regler von city_life nimmt
## bei zu langer Bildzeit trotzdem wieder Leute weg.
const CROWD_MAX := 2.5

func _world_crowd() -> float:
	if mission.is_empty():
		return 1.0
	return clampf(float((mission.get("world", {}) as Dictionary).get("crowd", 1.0)), 0.25, CROWD_MAX)


## OHNE LUFT (Mission world.airless, Mond): kein Wetter, keine Tauben, kein Himmelsverkehr, keine Stadtgeräusche
func _airless() -> bool:
	return not mission.is_empty() and bool((mission.get("world", {}) as Dictionary).get("airless", false))


## PAKET BTS (2026-11-24), S2 – RUHE AN DEN STARTPLÄTZEN: Radius aus der Modusspalte start_calm_m (heute nur ELIMINATION 60 m); je Basis
## der Karte (mission.mp.bases[].start[].pos) ein Kreis um die Mitte ihrer Startpunkte (x, z; y 0): [[Vector3, Radius], …]. Dort wird
## kein Polizist geboren (crowd_spawner._spawn), freie Beamte gehen hinaus (police_patrol._leave_calm). Nur Modus und Karte – in beiden
## Rollen gleich, damit die Startbevölkerung überall gleich gebaut wird. Radius ≤ 0 oder keine Basen → [] (alles wie bisher).
func _police_free_zones() -> Array:
	var r := float(Modes.row(game_mode).get("start_calm_m", 0.0))
	if r <= 0.0:
		return []
	var mp: Variant = mission.get("mp")
	var bases: Variant = (mp as Dictionary).get("bases") if mp is Dictionary else null
	if not (bases is Array):
		return []
	var out: Array = []
	for base: Variant in (bases as Array):
		var starts: Variant = (base as Dictionary).get("start") if base is Dictionary else null
		if not (starts is Array):
			continue
		var sum := Vector3.ZERO
		var n := 0
		for st: Variant in (starts as Array):
			if st is Dictionary and (st as Dictionary).has("pos"):
				var p := MissionData.v3((st as Dictionary)["pos"])
				sum += Vector3(p.x, 0.0, p.z)
				n += 1
		if n > 0:
			out.append([sum / float(n), r])
	return out


## PAKET BTS (2026-11-24), ONSLAUGHT-Nacharbeit M2 – SPINNEN OHNE FAHNDUNGSLÄRM: spiders.gd meldet über post_for an einen Agenten
## gerichtet „MILITIA SPIDER OPENS FIRE ON/ATTACKS AGENT n“ (Beschussmeldung, je Agent alle 8 s – im Wellenmodus nur Lärm über
## Wellenzeile und Splash, PRUEFUNG ONSLAUGHT M2) und an alle „MILITIA SPIDER DESTROYED“ (subject null). Mit Fahndung (Modusspalte
## notoriety "on": Kampagne, Free Roam, ELIMINATION) bekommt spiders das Banner selbst – alles wie bisher. Ohne Fahndung ("off", heute
## ONSLAUGHT) einen Filter, der nur die Weltmeldungen weiterreicht. Nur der Modus entscheidet, für alle Spieler gleich.
func _spider_banner() -> Object:
	if Modes.notoriety_on(game_mode):
		return hud.notoriety_banner
	var only := BannerWorldOnly.new()
	only.target = hud.notoriety_banner
	return only


## PAKET BTS (2026-11-24), M2: Banner-Filter für _spider_banner – post_for nur mit subject null (Weltmeldung) an das echte Banner;
## an Agenten gerichtete Meldungen fallen weg. seconds < 0 = Vorgabe des Banners (dann ohne die beiden letzten Argumente).
class BannerWorldOnly extends RefCounted:
	var target: Object = null

	func post_for(subject, text: String, color: Color, seconds := -1.0, sound := "") -> void:
		if subject != null or target == null or not is_instance_valid(target):
			return
		if seconds < 0.0:
			target.call("post_for", subject, text, color)
		else:
			target.call("post_for", subject, text, color, seconds, sound)


## Polizei in der Stadt? Im freien Spiel immer; eine Mission kann sie abschalten (world.police = false).
func _police_enabled() -> bool:
	if mission.is_empty():
		return true
	var world: Dictionary = mission.get("world", {})
	return bool(world.get("police", true))


## EINSTIEGSMISSIONEN (Nutzer 2026-10-28 zu ec01): world.street_roles {Rolle: Faktor} verschiebt die Passanten-Rollen,
## world.street_arms "light" gibt jedem Bewaffneten auf der Straße die Uzi, world.police_max_stage (1..3) deckelt den
## Polizeieinsatz an Tatorten. Fehlt ein Feld (freies Spiel, alle übrigen Missionen), bleibt alles wie bisher.
func _apply_street_world() -> void:
	if mission.is_empty():
		return
	var world: Dictionary = mission.get("world", {})
	var factors: Variant = world.get("street_roles")
	if factors is Dictionary:
		for role: Variant in (factors as Dictionary):
			crowd.role_factors[str(role)] = maxf(float((factors as Dictionary)[role]), 0.0)
	crowd.light_arms = str(world.get("street_arms", "")) == "light"


func _police_max_stage() -> int:
	if mission.is_empty():
		return 3
	return clampi(int((mission.get("world", {}) as Dictionary).get("police_max_stage", 3)), 1, 3)


## BESATZUNGEN (police_crews.gd) anlegen – nach Verkehr, Passanten, Drohnen, Polizei-Einsatz und sweep_scans: setup(self) holt
## sich alles über die Feldnamen. Danach finden Verkehr (traffic.police_crews), npc_combat, police_drones, police_response und
## der Missions-Runner den Knoten über seinen Namen; beiden Polizei-Knoten wird er zusätzlich direkt gegeben.
## AUS heißt hier: GAR NICHT ANLEGEN – Mission ohne Polizei (world.police = false) bzw. SW2_CREWS=0. Ein abgeschalteter Knoten
## (process_mode DISABLED) gälte bei police_drones nicht als fehlend; ohne Knoten läuft jedes Paket nachweislich wie vor dem Umbau.
func _setup_police_crews() -> void:
	police_crews = null
	if not _police_enabled() or OS.get_environment("SW2_CREWS") == "0" or not ResourceLoader.exists(POLICE_CREWS_PATH):
		return
	var crews_script: Variant = load(POLICE_CREWS_PATH)
	if not (crews_script is Script) or not (crews_script as Script).can_instantiate():
		return
	var pc: Variant = (crews_script as Script).call("create", self)
	if not (pc is Node) or not is_instance_valid(pc):
		return
	if (pc as Node).get_parent() == null:
		add_child(pc as Node)
	police_crews = pc
	(pc as Node).call("setup", self)
	police_response.crews = pc
	police_drones.crews = pc


## INSASSEN-BÜSTEN (car_occupants.gd) anlegen – direkt nach den Besatzungen: setup(self) holt Verkehr, Flugstreifen, Trupp und
## PoliceCrews über die Feldnamen (street_crime entsteht erst danach und wird je Bild über main.street_crime gelesen).
func _setup_car_occupants() -> void:
	car_occupants = null
	if not Config.CAR_OCCUPANTS or not Config.CAR_GLASS or OS.get_environment("SW2_OCCUPANTS") == "0":
		return
	var node: Node = CarOccupants.new()
	add_child(node)
	node.call("setup", self)
	car_occupants = node


## SAAT DES STADTLEBENS festlegen (life_seed.gd): world.life_seed der Mission bzw. die feste Vorgabe der Karte
## (MissionData.life_seed_of – freies Spiel ohne Datei: die von free_roam.json); SW2_LIFE_SEED überstimmt beides (Tests).
## Zu Beginn von _build_world: Alles, was das Leben würfelt (Verkehr, Polizei, Spinnen, Passanten), entsteht erst danach.
func _choose_life_seed() -> void:
	if net_game:
		# Multiplayer Stufe 1: die Saat des Hosts aus START, wörtlich (sein SW2_LIFE_SEED gilt für alle) – gleiches Leben
		LifeSeed.set_value(int(net_start.get("life_seed", 0)))
		print("Stadtleben: Saat %d (Host)" % LifeSeed.value)
		return
	var chosen := LifeSeed.choose(MissionData.life_seed_of(mission, mission_path))
	print("Stadtleben: Saat %d%s" % [chosen, " (SW2_LIFE_SEED)" if LifeSeed.env_forced() else ""])


## GLOBALER ZUFALL aus der Saat – EINMAL, sobald die Stadt steht (nach dem letzten Luftholen, vor Trupp, Passanten und
## Systemen). randf/randi und alles, was die Engine selbst würfelt (NavigationServer3D.region_get_random_point: Startplätze und
## Ziele der Passanten), folgen damit der Karte: gleiche Saat = gleiches Leben, andere Saat = anderes. Der Stadtbau davor würfelt
## aus ctx.rng (Config.CITY_SEED) und bleibt bei jeder Saat gleich.
func _seed_global_life() -> void:
	seed(LifeSeed.mix("global"))


## MILITÄRSPINNEN IM FREIEN SPIEL: Config.SPIDER_FREE_COUNT Stück bei der Kaserne der Miliz (faction_squads.landmark_bodies
## ["militia"], ihr Bunker), SPIDER_SPAWN_RING Meter von ihm entfernt auf der STRASSE: Ein Strahl von oben muss den Boden
## treffen, kein Haus – nach SPIDER_SPAWN_TRIES Würfen ohne Straße nimmt sie das erste Dach (sie läuft ohnehin darüber).
## Nur Rasterstadt ohne Mission: Missionen setzen ihre Spinnen selbst (mission_runner), die freie Karte hat keine Kaserne.
## Ohne Kaserne keine Spinne. Eigener Zufall (Saat des Stadtlebens + SPIDER_SEED_OFFSET, life_seed.gd): Der Zufall der Stadt
## (ctx.rng) ist nach dem Bau tabu, jeder weitere Wurf daraus verschöbe alles, was danach würfelt.
const SPIDER_SEED_OFFSET := 7433
const SPIDER_SPAWN_RING := Vector2(25.0, 40.0)
const SPIDER_SPAWN_TRIES := 24

func _spawn_free_spiders() -> void:
	if spiders == null or (not mission.is_empty() and not MissionData.is_free_roam(mission)) or _freeform or faction_squads == null:
		return
	var kaserne = faction_squads.landmark_bodies.get("militia")
	if kaserne == null or not is_instance_valid(kaserne) or not (kaserne is Node3D):
		return
	var mitte: Vector3 = (kaserne as Node3D).global_position
	var zufall := RandomNumberGenerator.new()
	zufall.seed = LifeSeed.mix(["free_spiders", SPIDER_SEED_OFFSET])   # Startplätze = Stadtleben (life_seed.gd), nicht Stadtbau
	var space := get_world_3d().direct_space_state
	for i in Config.SPIDER_FREE_COUNT:
		var ort = null
		var notfall = null
		for versuch in SPIDER_SPAWN_TRIES:
			var winkel := zufall.randf() * TAU
			var abstand := zufall.randf_range(SPIDER_SPAWN_RING.x, SPIDER_SPAWN_RING.y)
			var p := mitte + Vector3(cos(winkel), 0.0, sin(winkel)) * abstand
			var query := PhysicsRayQueryParameters3D.create(Vector3(p.x, mitte.y + 400.0, p.z), Vector3(p.x, mitte.y - 100.0, p.z),
				Config.LAYER_BUILDINGS | Config.LAYER_GROUND)
			var hit := space.intersect_ray(query)
			if hit.is_empty():
				continue
			var punkt: Vector3 = hit["position"]
			if notfall == null:
				notfall = punkt
			var body = hit["collider"]
			if body is CollisionObject3D and ((body as CollisionObject3D).collision_layer & Config.LAYER_BUILDINGS) == 0:
				ort = punkt
				break
		if ort == null:
			ort = notfall
		if ort == null:
			continue
		spiders.spawn(ort, zufall.randf() * TAU)


## STADTLEBEN JE KARTE: {cars, parked, npc, garbage}.
## RASTERSTADT (freies Spiel, alle bisherigen Missionen): genau die bisherigen Formeln – Config-Vorgaben mal
## world.traffic bzw. world.civilians, Müllwagen unskaliert.
## FREIE KARTE: Wagen nach dem, was gezeichnet ist (RoadGraph.scaled_counts, Stufe 1b): fahrende min(CAR_COUNT,
## Spur-km · 7), abgestellte min(PARKED_CAR_COUNT, Parkreihen-km · 3,3), beide mal world.traffic; Müllwagen erst ab
## 2 Straßen-km. Ohne Spurgraph (Modul fehlt) keine Wagen. Passanten nach dem, was gezeichnet ist:
## min(NPC_COUNT, Gehweg-km je Seite · FREEFORM_NPC_PER_KM + Pflaster-ha · 6) mal world.civilians – eine leere Karte
## hat 0 Passanten (erlaubt), ein Dorf ein paar Dutzend statt 680 auf 200 m Gehweg. Die Kennzahlen liefert
## RoadGeometry.stats (walk_km_side, paved_m2) des Freiform-Aufbaus, gemerkt direkt nach city.build (_freeform_stats).
## Passanten je Gehweg-km und Seite auf der freien Karte (2026-10-27 von 10,8 – Nutzer: „warum sind die Städte leer, da sind ja
## keine Autos oder Zivilisten“). Die Obergrenze bleibt Config.NPC_COUNT. 2026-10-28 von 16 auf 24 (Nutzer: „die Stadt insgesamt
## ist mir nicht lebendig genug“) – wach sind ohnehin nur die im Bild (activity.gd), der Rest ruht.
const FREEFORM_NPC_PER_KM := 24.0

func _city_counts() -> Dictionary:
	var car_share := _world_share("traffic")
	var civ_share := _world_share("civilians")
	var counts := {
		# Config.scaled: kleinere Stadt einer Mission (city_size.gd) = weniger Wagen und Leute, dieselbe Dichte
		"cars": roundi(Config.scaled(Config.CAR_COUNT) * car_share),
		"parked": roundi(Config.scaled(Config.PARKED_CAR_COUNT) * car_share),
		"npc": roundi(Config.scaled(Config.NPC_COUNT) * civ_share),
		"garbage": Config.scaled(Config.GARBAGE_TRUCK_COUNT),
	}
	if not _freeform:
		return counts
	counts["cars"] = 0
	counts["parked"] = 0
	counts["garbage"] = 0
	if _road_graph != null:
		var scaled: Dictionary = _road_graph.scaled_counts(car_share)
		counts["cars"] = int(scaled["cars"])
		counts["parked"] = int(scaled["parked"])
		counts["garbage"] = int(scaled["garbage"])
	var walk_km :=float(_freeform_stats.get("walk_km_side", 0.0))
	var paved_ha := float(_freeform_stats.get("paved_m2", 0.0)) / 10000.0
	var crowd := _world_crowd()
	counts["npc"] = roundi(minf(float(Config.NPC_COUNT) * maxf(crowd, 1.0),
		(walk_km * FREEFORM_NPC_PER_KM + paved_ha * 6.0) * crowd) * civ_share)
	print("Freie Karte: %d Passanten (%.2f Gehweg-km je Seite, %.2f ha Pflaster, Dichte x%.2f), %d Wagen, %d abgestellt" % [
		int(counts["npc"]), walk_km, paved_ha, crowd, int(counts["cars"]), int(counts["parked"])])
	return counts


## Szene verlässt den Baum (Menü, Editor, Neustart, Beenden): statische Register der freien Karte leeren – CityModel,
## RoadGeometry, GroundIndex, Terrain.ground_override, Districts.position_override und Co. (Session.release_all).
## Kinder verlassen den Baum vor main, niemand braucht sie danach noch. Ein statisches Callable, das über das
## Programmende lebt, hat hier schon einmal einen Absturz beim Beenden verursacht.
func _exit_tree() -> void:
	# Mitten im Laden verlassen (Beenden, Absturz der Mission): Weltkarte und Physik-Takt gehören dem Fenster bzw. der
	# Engine, nicht der Szene – die nächste Szene (Editor, Menü, neues Spiel) erbte sonst eine stehende Navigation
	# oder einen Physikschritt je Bild. Siehe _breathe und _settle_world.
	_release_load_holds()
	# Schnittvolumen sind statisch (UndergroundView.is_cut fragt ohne Knoten) – der Knoten gibt sie in seinem eigenen
	# _exit_tree schon ab (Kinder verlassen den Baum vor main); hier noch einmal ausdrücklich, falls er nie im Baum hing.
	if underground_view != null and is_instance_valid(underground_view):
		underground_view.release()
	passages = null   # der Knoten gehört dem Stadtbaum (Links und Körper räumt er selbst ab) – hier nur den Verweis lösen
	Session.release_all()   # direkt: session.gd hat es (Script.has_method auf statischen Funktionen war unsicher)
	PlayerFaction.set_city_override("")   # E4a (2026-11-23), Vertrag e4 5.3: Stadtsicht endet mit der Partie
	Traffic.surface_hook = Callable()   # Flächenabfrage des Verkehrs der freien Karte (graph_traffic.gd leert sie auch)
	FreeformRuntime.release_graph()     # RoadGraph.active – vor release, das den Skript-Zwischenspeicher leert
	FreeformRuntime.release()


## Eingabe des Spiels sperren oder freigeben. Beim Sperren wird ein gehaltener Abzug losgelassen und ein offenes
## Auswahlfenster geschlossen – sonst feuerte die Auswahl durch die ganze Sequenz weiter.
func set_input_locked(locked: bool) -> void:
	if locked:
		_world_right_down = false
	input_locked = locked
	if combat != null:
		combat.input_locked = locked   # bei gesperrter Eingabe zeigt die Maus auf kein Haus (combat._update_hover)
	if not locked or not _world_ready:
		return
	# Ladungen verwerfen, nicht abfeuern: Für Pulslaser und Mace ist das Loslassen der Feuerbefehl (combat.cancel_charges)
	# MP-PRÜFUNG (2026-11-30): als Befehl CANCEL_TRIGGER – beim Mitspieler (Vorwärts-Modus) erreicht nur der Befehl den Host; ohne
	# ihn feuerte das FIRE_RELEASE darunter dort die volle Ladung ab. Der Direktaufruf bleibt für die lokale Vorschau (doppelt = harmlos).
	var me := Squads.LOCAL_PLAYER   # Multiplayer Stufe 1: die des LOKALEN Spielers (im Einzelspieler 1 wie bisher)
	Commands.execute(Command.make(me, Command.CANCEL_TRIGGER))
	combat.cancel_charges(me)
	combat.set_trigger(false, get_viewport().get_mouse_position())
	hud.weapon_picker.close()
	if hud.floor_picker != null:
		hud.floor_picker.close()


## ZWISCHENSEQUENZ (cutscene_player.gd): HUD, Zielmarkierung, Wegstrecken und Laservisier aus, Eingabe gesperrt.
func set_cinematic(on: bool) -> void:
	set_input_locked(on)
	if hud != null:
		hud.visible = not on
	if target_marker != null and on:
		target_marker.visible = false
	if agent_paths != null:
		agent_paths.visible = not on
	if vision_cones != null:
		vision_cones.visible = not on
	if laser_sight != null:
		laser_sight.visible = not on
	if mission_hud != null:
		mission_hud.set_cinematic(on)


## AUFBAU IN STUFEN (siehe LOAD_STAGES und _breathe): Jede Stufe meldet ihre Dauer ins Log und ihren Stand auf den
## Schirm; nur an den drei Stellen mit await _breathe() läuft zwischendurch ein Bild. Alles ab squad.spawn läuft wie
## früher am Stück – dort hängen schon Systeme mit _process, Signalen und call_deferred im Baum, die sich auf einen
## Bau in EINEM Bild verlassen (graphics_panel._apply_groups_later, minimap.rebake, sky_cars' erste Bilder).
func _build_world() -> void:
	game_mode = Modes.of(mission, net_start)   # EIN REGELWERK (E-R) (2026-11-23): Modus VOR jedem System (beide Rollen)
	_apply_city_factions()   # E4a (2026-11-23), Vertrag e4 5.3: FACTIONS: NEUTRAL – Stadtsicht VOR jedem Stadtsystem (Einzelspieler: "")
	_apply_city_option()     # E4a (2026-11-23), Vertrag e4 5.4: CITY-Wahl aus START auf eine Kopie der Weltwerte VOR dem Stadtbau
	_build_usec = Time.get_ticks_usec()
	NetIds.reset()   # Multiplayer Stufe 0: Netz-IDs dieses Aufbaus (Aufbau-IDs in fester Reihenfolge, Spiel-IDs wieder ab 1)
	# WELTKARTE DER NAVIGATION SOFORT SYNCHRON – VOR DEM ERSTEN DURCHGELASSENEN BILD. Dasselbe tut city_navigation._enter_tree,
	# aber erst mitten im Stadtbau. Läuft vorher ein Bild durch (_breathe), schaltet Godot die eben angelegte Karte darin
	# an und beginnt ihren ersten Abgleich im Hintergrund-Thread; das spätere Abschalten des asynchronen Aufbaus holt
	# ihn nie mehr ein (siehe city_navigation._enter_tree). Gemessen 2026-10-05: Iteration blieb für immer 0,
	# is_ready() nie wahr, kein einziger Passant – mit dieser Zeile Iteration 2, Passanten laufen.
	NavigationServer3D.map_set_use_async_iterations(get_world_3d().navigation_map, false)
	_stage("env")
	# Saat des Stadtlebens VOR allem, was daraus würfelt (Verkehr, Spinnen, Polizei … entstehen erst weiter unten)
	_choose_life_seed()
	# Ein gemeinsamer RNG mit festem Seed -> die Stadt sieht bei jedem Start gleich aus.
	# Reihenfolge der Aufrufe nicht ändern, sonst verschiebt sich die Zufallsfolge.
	var rng := RandomNumberGenerator.new()
	rng.seed = Config.CITY_SEED

	_render_viewport = PixelViewport.setup(self)
	# Die Welt zeichnet erst in _settle_world – vorher sähe sie hinter dem Schirm ohnehin niemand (siehe _hold_world_render)
	_hold_world_render(true)
	environment = WorldEnvironmentBuilder.build(self, float(mission.get("world", {}).get("dusk", 0.0)) if not mission.is_empty() else 0.0)

	var lights := LightAnimator.new()
	add_child(lights)
	materials = MaterialLibrary.new(rng)
	var ctx := BuildContext.new(rng, materials, lights)
	build_ctx = ctx
	humanoids = HumanoidBuilder.new(ctx)
	# LUFTHOLEN 1 – vor der Stadt. Im Baum: Pixel-Viewport, Umgebung, Mond, LightAnimator (würfelt mit EIGENEM _rng, nie
	# aus ctx.rng), der Schirm. Noch keine Kamera: Es wird nichts 3D gezeichnet.
	_stage("city")
	await _breathe()
	# MULTIPLAYER STUFE 0 (2026-11-17): Trupp-Register und Befehlsweg unter main – vor squad.spawn (meldet sich dort an)
	Squads.ensure(self)
	Commands.ensure(self)

	var city := CityBuilder.new(ctx)
	if not mission.is_empty():
		# Eingriffe der Mission in die Stadt (Blöcke, Viertel, Objekte) – VOR dem Bau, city_builder wendet sie dabei an
		var city_edits: Dictionary = mission.get("city", {})
		city.edits = city_edits
		# Objekte, die das Missionsskript bewegt, zeigt oder entfernt: schaltbarer Durchgang statt festem Nav-Loch
		city.dynamic_objects = MissionData.dynamic_objects(mission)
		# Orte von Trupp, Einheiten, Gegenständen und Zonen: Automatische Kellerkiosks (underground_plan) halten Abstand davon
		city.keep_clear = MissionData.keep_clear_spots(mission)
		# SPIELFELD der freien Karte (Nutzerwunsch 2026-09-30: „die map soll so groß sein dass alle wege und gebäude
		# drauf passen“): Rechteck um Straßen, Häuser, Flächen und alles, was die Mission hinstellt – VOR dem Bau, der
		# Boden entsteht nur darin. Rasterkarten: kein Feld (Rect2()), alles wie bisher.
		var play_field := FreeformRuntime.compute_play_field(mission)
		if play_field.has_area():
			print("Spielfeld: %.0f x %.0f m (x %.0f..%.0f, z %.0f..%.0f)" % [play_field.size.x, play_field.size.y,
				play_field.position.x, play_field.end.x, play_field.position.y, play_field.end.y])
	# Original-Objekte der Mission im Spiel PHYSIKALISCH bauen: lose Kisten, zerstörbare Props und Strukturen,
	# begehbare Brücken/Rampen mit eigener Navigation (city_edits.gd). Der Editor lässt es aus.
	city.physical_objects = true
	navigation = city.build(self)
	if city.city_edits != null:
		mission_objects = city.city_edits.built   # Rasterstadt wie freie Karte (freeform_builder setzt city_edits)
	interiors = city.interiors  # entsteht mit der Stadt; HUD, Squad und Sound kommen später und werden nachgereicht
	var freeform_builder = city.get("freeform")
	_freeform = freeform_builder != null or FreeformRuntime.is_freeform()
	if _freeform:
		var geo = freeform_builder.get("geo") if freeform_builder != null else null
		if geo == null:
			geo = FreeformRuntime.road_geometry()
		var stats: Variant = geo.get("stats") if geo != null else null
		_freeform_stats = (stats as Dictionary).duplicate() if stats is Dictionary else {}
		# Spurgraph für den Verkehr (Stufe 1b): Spuren, Verbinder, Komplexe, Parkreihen – vor _city_counts (Wagenzahlen)
		_road_graph = FreeformRuntime.build_road_graph(freeform_builder)
	Walker.interiors = interiors  # Psycho-Irrlauf: Passanten rennen nicht durch Türen (walker._psycho_step)
	# LUFTHOLEN 2 – Stadt steht, Netz noch ungebacken. Neu im Baum ist nur die Stadt selbst; ihre Skripte mit _process
	# sind harmlos: Drehteile (spinner), Leuchtflackern (light_flicker), Himmelsschrift (sky_projector_node), die
	# Innenräume (_process schaltet sich ohne Röntgen ab, _physics_process ohne beobachtete Agenten nur _update_rides).
	# Keine await/call_deferred/create_timer im Stadtbau (scripts/world, gesucht 2026-10-05). Mit queue_free entfernte
	# Teile hat der Bau vorher aus dem Baum genommen – dass sie jetzt schon gelöscht sind statt erst nach dem Aufbau,
	# merkt niemand.
	_stage("navmesh")
	await _breathe()
	navigation.bake()
	light_culler = LightCuller.new()  # feste Lichter der Stadt: nur in Kameranähe eingeschaltet
	add_child(light_culler)
	light_culler.collect(self)
	# LUFTHOLEN 3 – Netz gebacken, Lichter gesammelt. Neu: light_culler (ohne Kamera kein _process-Werk). Die gebackenen
	# Regionen hängen jetzt an der Karte – ein Abgleich hier sähe schon alles und kostete den vollen Preis (1,3 s bei 12.800
	# Polygonen, gemessen); _breathe hält die Karte deshalb an, er kommt wie bisher erst nach dem Aufbau (_settle_world),
	# einmal statt zweimal. Was bake() mit queue_free abgibt
	# (Stanz-Hindernisse), sammelt light_culler.collect oben nicht ein.
	_stage("systems")
	await _breathe()
	# Die Stadt steht (gebaut, Netz gebacken, letztes Luftholen vorbei): ab hier würfelt das LEBEN – globaler Zufall aus der Saat
	_seed_global_life()

	if net_game:
		_spawn_net_squads(ctx)   # Multiplayer Stufe 1: alle Trupps an genau dieser Stelle (gleicher ctx.rng-Stand überall)
	else:
		squad = Squad.new()
		add_child(squad)
		squad.spawn(ctx, humanoids, navigation)
	# Gebäude öffnen sich, wenn ein Agent hineingeht – Multiplayer Stufe 0: das persistente Sammel-Array ALLER Trupps (mit einem
	# Trupp dieselben Agenten in derselben Reihenfolge wie squad.agents; der Etagenschnitt über selected bleibt beim lokalen Trupp)
	interiors.watch(Squads.all_agents())
	_create_camera()
	light_culler.camera = camera_rig.camera
	lights.camera = camera_rig.camera  # Blinken/Flackern nur in Kameranähe
	# Große LED-Wände als Lichtprojektor. Umgebungsvariable vor Konstante. Aus = kein Knoten, und Skript und Shader werden gar nicht erst geladen.
	# Ohne RenderingDevice (headless) gibt es weder Blit noch Projektor.
	var led_env := OS.get_environment("SW2_LED_LIGHT")
	if (Config.LED_WALL_LIGHT if led_env == "" else led_env == "1") and RenderingServer.get_rendering_device() != null:
		add_child(load("res://scripts/world/led_wall_light.gd").new(camera_rig))
	# UNTERGRUND-ANSICHT: erst jetzt – die Stadt (und mit ihr interiors) steht und die Spielkamera gibt es. Durchgänge
	# (Tunnel, Etappe 2): das Register aus city.passages – per get, weil ältere Stadtpfade das Feld nicht haben (dann null).
	# Gesetzt wird nichts, solange kein Keller und kein Tunnel gezeigt wird.
	var passages_v: Variant = city.get("passages")
	passages = passages_v if is_instance_valid(passages_v) and passages_v is Node else null
	underground_view = UndergroundView.new()
	underground_view.name = "UndergroundView"
	add_child(underground_view)
	underground_view.setup(camera_rig.camera, interiors, passages)
	underground_view.dim_above = true   # Blickführung: Straße und Laternen um eine offene Grube dunkeln ab (outline_dither)
	_create_effects(ctx)

	target_marker = TargetMarker.new()
	add_child(target_marker)
	target_marker.setup(materials)
	squad.order_completed.connect(func() -> void: target_marker.visible = false)
	if Config.SHOW_AGENT_PATHS:
		var paths := AgentPaths.new()  # Wegstrecken der laufenden Agenten zum Ziel
		add_child(paths)
		paths.setup(squad)
		agent_paths = paths
	# SICHTKEGEL am Boden (vision_cones.gd): Person unter der Maus, in der Sichtkegel-Ansicht (Taste I) alle Gescannten in
	# der Nähe, beim MD-9-Anlauf Opfer und Zeugen. Menge, Kampf, Zielanzeige und Sichtmodi reicht attach() weiter unten nach.
	var cones := VisionCones.new()
	add_child(cones)
	cones.setup(squad, camera_rig, interiors)
	vision_cones = cones

	_stage("hud")
	hud = Hud.new()
	add_child(hud)
	hud.setup(squad)

	music = MusicPlayer.new()
	add_child(music)
	sfx = SoundEffects.new()
	sfx.listener = camera_rig.camera  # Welt-Sounds werden mit Abstand zur Kamera leiser
	add_child(sfx)
	interiors.sfx = sfx  # Aufzugstüren (Config.SFX_DOOR an der Kabine) – nachgereicht, die Stadt stand vor dem Sound
	weather = Weather.new()
	add_child(weather)
	weather.setup(_rain, environment, materials, _rain_field)  # Regen an/aus, Nebelbänke, Stadt- und Regengeräusche
	interiors.door_passed.connect(func(agent: Node3D, _entered: bool) -> void:
		if not sides_fog or not agent.has_meta(&"net_fog"):   # Versus 0.9 (E1) Nacharbeit: Tür im Nebel lautlos; EIN REGELWERK (E-R) (2026-11-23), M15
			sfx.play_at(Config.SFX_DOOR, agent.global_position))
	# Schärfeebene und Farbstimmung des Viertels der Kamera nachführen
	var look := LookDirector.new()
	add_child(look)
	look.setup(camera_rig, _render_viewport, _post_material)
	weather.moon = get_node_or_null("Moon")  # Gewitter läuft über das Mondlicht
	weather.airless = _airless()
	hud.add_graphics_panel(self)  # Grafik-Werkstatt (F10): braucht Environment, Lichter und Wetter

	_stage("crowd")
	crowd = CrowdSpawner.new()
	# Stadtleben einer Mission: world.civilians skaliert die Passanten (und die Hostessen), world.police = false
	# lässt keine Polizisten unter ihnen gehen. Im freien Spiel beides wie immer. Die Zahlen kommen aus _city_counts
	# (Raster: genau die alten Formeln; freie Karte: nach Gehweg-Kilometern und Pflasterfläche).
	var counts := _city_counts()
	crowd.setup(ctx, humanoids, navigation, int(counts["npc"]))
	crowd.population_share = _world_share("civilians")
	crowd.no_police = not _police_enabled()
	crowd.police_free = _police_free_zones()   # PAKET BTS (2026-11-24), S2: Ruhekreise an den Startplätzen (Modus + Karte, beide Rollen)
	_apply_street_world()
	# Nachschub: Gefallene Passanten werden getaktet ersetzt und treten dabei aus einer Tür. Beide Teile
	# stehen hier schon bereit – die Gebäude seit city.build() weiter oben, die Kamera seit _create_camera() –
	# deshalb direkt bei der Geburt und nicht nachgereicht. Ohne sie käme der Ersatz irgendwo auf dem Gehweg.
	crowd.interiors = interiors  # Türen der begehbaren Gebäude (Wohnhaus wie Laden, Zentralen zählen nicht)
	crowd.camera_rig = camera_rig     # Türen in Config.REPOP_CAMERA_RANGE zur Kamera werden bevorzugt
	add_child(crowd)

	# Schmerzensschreie: Agenten, vorhandene und später nachrückende Passanten
	for agent in squad.agents:
		_add_hurt_sound(agent)
	for person in crowd.pedestrians:
		_add_hurt_sound(person)
		_add_scream(person)
	crowd.spawned.connect(_add_hurt_sound)
	crowd.spawned.connect(_add_scream)

	# FREIE KARTE, Stufe 1b: Verkehr auf dem Spurgraph (graph_traffic.gd erbt von traffic.gd und ersetzt nur Planung
	# und Geometrie). Geladen über FreeformRuntime (load statt preload): Fehlt die Datei oder parst sie nicht, bleibt es
	# beim Rasterverkehr – ohne Spurgraph mit 0 Wagen (_city_counts). Der Knoten muss trotzdem stehen: Kampf, Polizei,
	# Müllabfuhr, Zeugen, HUD und Fahrzeugsteuerung halten ihn fest.
	_stage("traffic")
	var graph_traffic: Script = FreeformRuntime.graph_traffic_script() if _freeform and _road_graph != null else null
	if graph_traffic != null:
		traffic = graph_traffic.new()
	else:
		traffic = Traffic.new()
	add_child(traffic)
	# world.traffic einer Mission skaliert fahrende und abgestellte Wagen samt Parkplatzbuchten (freies Spiel: 1)
	var car_share := _world_share("traffic")
	traffic.setup(ctx, crowd, squad, int(counts["cars"]), sfx, Districts.removed_junctions())
	traffic.spawn_parked(int(counts["parked"]), ctx.rng)  # abgestellte Wagen auf dem Gehweg
	var bays: Array = ctx.parking_spots
	if car_share < 1.0:
		bays = bays.slice(0, roundi(bays.size() * car_share))
	if _freeform:
		bays = []   # freie Karte: Parkplatzbuchten sammelt nur der Rasterbau (Wagen stehen am Bordstein, spawn_parked)
	traffic.spawn_parked_at(bays, ctx.rng)     # und die Buchten der Parkplätze
	# Flugwagen: Der Leitstand hängt hier nur ein. Buchten und Wagen baut er selbst später, nach dem ersten
	# Physikbild (Säulenprüfung per Strahl bis Reiseflughöhe) und mit EIGENEM Würfel (Config.SKY_SEED_OFFSET) –
	# ctx.rng und damit die ganze Stadt bleiben unberührt. Muss NACH dem Verkehr samt abgestellten Wagen stehen:
	# Die Flugwagen reiht sky_cars als Traffic.Car in denselben Verkehr ein (traffic.spawn_flyer) – Picken, HUD,
	# Treffer und Einsteigen gelten so ohne Sonderweg. Alles, was setup braucht, steht schon: Navigation,
	# Trupp, Kamera und Ton. vehicle_control und die Minikarte bekommen ihn weiter unten nachgereicht.
	# FREIE KARTE: kein Leitstand (sky_cars bleibt null). Seine Buchten und sein Flugnetz sitzen auf den Kreuzungen des
	# Rasters – über einer selbst gezeichneten Stadt stünden sie im Nichts. Alle Abnehmer (Verkehr, Fahrzeugsteuerung,
	# Minikarte, Kamerahöhe) kommen ohne ihn aus; das Flugnetz der freien Karte folgt in einer späteren Stufe.
	if not _freeform:
		sky_cars = SkyCars.new()
		add_child(sky_cars)
		sky_cars.setup(ctx, traffic, navigation, squad, camera_rig, sfx)
		traffic.sky = sky_cars
		# Nachgereicht wie crowd.interiors: Dachlandung auf begehbaren Dächern (roofs_near, roof_landing_info; beim
		# Einsturz fällt ein Wagen vom Dach) und die Frei-Prüfung unter dem Wagen (Passanten und Leichen ohne Kollision)
		sky_cars.interiors = interiors
		sky_cars.crowd = crowd
	var vehicle_sound := VehicleSound.new()  # Schwebegeräusch je wachem Auto
	add_child(vehicle_sound)
	vehicle_sound.setup(traffic)

	_stage("combat")
	water = Water.new()  # Wasserflächen leben: Ringe, wo jemand durchläuft
	add_child(water)
	water.setup(squad, crowd, weather)

	contact_shadows = ContactShadows.new()  # ein MultiMesh mit einem Fleck je wacher Figur und je wachem Auto
	add_child(contact_shadows)
	contact_shadows.setup(squad, crowd, traffic, materials)

	activity = Activity.new()  # weit weg von Kamera und Agenten ruhen Passanten und Autos
	add_child(activity)
	activity.setup(camera_rig, squad, crowd, traffic)

	police = PolicePatrol.new()  # Polizisten und Polizeiautos kontrollieren und scannen Passanten
	add_child(police)
	police.setup(crowd, sfx, traffic)

	combat = Combat.new()  # Rechtsklick: ausgewählte Agenten feuern mit ihrer Waffe
	add_child(combat)
	var screen_scale := float(Config.PIXEL_SCALE) if _render_viewport != get_viewport() else 1.0
	combat.setup(squad, crowd, traffic, navigation, sfx, materials, camera_rig.camera, screen_scale)
	combat.shake_requested.connect(camera_rig.shake)
	combat.nuke_view_requested.connect(camera_rig.nuke_view)
	# Shader der Bekehrung (Leuchten von innen heraus) jetzt übersetzen, nicht beim ersten Bekehren: Sonst
	# hinge genau in dem Augenblick, auf den der Spieler schaut, ein Bild. Die Probe steht weit unter der Stadt
	# und verschwindet nach ein paar Bildern wieder – dieselbe Idee wie Fx.prewarm in combat.setup.
	ConversionFx.prewarm(combat)
	CloneFx.prewarm(combat)
	DissolveFx.prewarm(combat)   # Auflöse-Material (Körper, Schatten) und Staub-Teilchen
	var destruction := Destruction.new()  # Gebäude stürzen ein, Autos brennen aus, Figuren verkohlen
	add_child(destruction)
	destruction.setup(self, navigation, interiors, traffic, crowd, squad, sfx)
	combat.destruction = destruction
	interiors.props = destruction.props  # Möbel der Etagen melden sich dort als umrennbare, zerstörbare Objekte an
	Walker.furniture = destruction.props  # Squad-Agenten rennen leichte Möbel um (walker.bumps_furniture)
	# Gewalt: Ragdolls, abgetrennte Teile, Blutspur (gore.gd). Nach destruction, weil die Fleischbrocken über
	# dessen Trümmerliste laufen; walker.knock_down fragt Walker.gore bei jedem Tod.
	var gore := Gore.new()
	add_child(gore)
	gore.setup(materials, destruction.props, crowd, squad)
	combat.gore = gore
	Walker.gore = gore

	# Feuerbudget: Brände nah an der Kamera brennen voll, weiter weg sparsam, ganz weit nur noch als Glut.
	# MUSS NACH combat stehen: combat.setup ruft Fx.prewarm, und das spielt zum Aufwärmen Brände 80 m
	# UNTER der Stadt ab. Und nach destruction, weil von dort die Gebäude- und Wrackbrände kommen.
	# Er ist zugleich der einzige Weg, auf dem fx.gd erfährt, wo die Kamera steht (siehe Fx._eye).
	var fire_director := FireDirector.new()
	add_child(fire_director)
	fire_director.setup(camera_rig)

	_stage("factions")
	vision = VisionModes.new()
	add_child(vision)
	vision.setup(_post_material, interiors, squad, crowd, traffic, sfx)
	interiors.xray_camera = camera_rig.camera  # Röntgen-Ansicht gilt für die Blöcke rund um die Kamera
	interiors.prewarm_wire()   # Kanten-Shader jetzt übersetzen, nicht beim ersten Überfahren eines Hauses
	hud.add_vision_buttons(vision, camera_rig)
	hud.add_target_info(camera_rig.camera, screen_scale, squad, crowd, traffic, combat, vision)
	# Nahe Ziele scannen die Agenten selbst (mit der Maus geht es weiter über jede Entfernung)
	agent_scanner = AgentScanner.new()
	add_child(agent_scanner)
	agent_scanner.setup(squad, crowd, traffic, hud.target_info, sfx)

	# Aufmerksamkeit: Wer zu sehr auffällt, wird gesucht – Polizei und Fraktionen greifen an
	notoriety = Notoriety.new()
	# EIN REGELWERK (E-R) (2026-11-23), M10: POLICE CHECKS aus dem Modus (Kampagne RANDOM, ELIMINATION ON_CAUSE, Free Roam wählbar: _police_pick) –
	# beide Rollen, vor add_child (statt versus_calm, E1 A19). PAKET BTS (2026-11-24), S1: ELIMINATION jetzt ON_SHOT (Modes.POLICE_ON_SHOT)
	notoriety.police_checks = Modes.police_checks(game_mode, _police_pick())
	# PAKET BTS (2026-11-24), ONSLAUGHT-Nacharbeit M2: Modusspalte notoriety ("off" = keine Fahndung) – beide Rollen, VOR setup
	notoriety.heat_off = not Modes.notoriety_on(game_mode)
	add_child(notoriety)
	notoriety.setup(squad, crowd, combat, traffic, destruction)
	notoriety.interiors = interiors
	npc_combat = NpcCombat.new()
	add_child(npc_combat)
	npc_combat.setup(squad, crowd, traffic, combat, notoriety, navigation, sfx, materials)
	npc_combat.interiors = interiors
	combat.interiors = interiors  # Zielstrahl schaut durch aufgeschnittene Gebäude (siehe _resolve_aim)
	combat.hud_target_info = hud.target_info  # Maus auf dem HUD = kein Haus unter der Maus (combat._update_hover)
	hud.target_info.set("passages", passages)  # Figuren auf Brücken: Deck und Brüstung verdecken sie nicht (target_info._visible)
	vision_cones.attach(crowd, combat, hud.target_info, vision)  # Sichtkegel: Menge, MD-9-Anläufe, Maus, Taste I
	wanted_posters = WantedPosters.new()
	add_child(wanted_posters)
	wanted_posters.setup(squad, notoriety)
	npc_combat.target_seen.connect(notoriety.police_saw)
	# Die Fußstreife scannt jetzt auch Agenten (police_patrol._find_agent) und meldet das Ergebnis an die Fahndung:
	# Wer eine erkennbare Waffe trägt – gezogen oder weggesteckt –, ist enttarnt (notoriety.police_scan). Die drei
	# entstehen erst hier, die Streife steht schon weiter oben: nachreichen.
	police.squad = squad
	police.notoriety = notoriety
	police.npc_combat = npc_combat
	faction_squads = FactionSquads.new()
	faction_squads.auto_hq = bool(mission.get("world", {}).get("auto_hq", true)) if not mission.is_empty() else true
	add_child(faction_squads)
	for key: String in city.landmarks:  # Zentralen sitzen in ihren Wahrzeichen
		var landmark: Dictionary = city.landmarks[key]
		if landmark["info"].has("faction") and landmark["hq_body"] != null:
			faction_squads.landmark_bodies[landmark["info"]["faction"]] = landmark["hq_body"]
	faction_squads.setup(squad, crowd, interiors, navigation, notoriety, npc_combat, combat, sfx, materials)
	faction_squads.lights = lights   # Blinklicht der HQ-Radare (LightAnimator: aus, wenn die Kamera weit weg ist)
	# MISSION OHNE POLIZEI: Die Polizeizentrale schickt weder GESUCHT- noch Jagdtrupps, ihre Wachen bleiben stehen.
	faction_squads.police_dispatch = _police_enabled()
	# Nachgereicht (wie contact_shadows.drones_from und vehicle_control.bystanders): crowd muss weit oben
	# entstehen, weil Verkehr, Polizei und Kampf es brauchen – die Zentralen gibt es erst hier. Fraktionsleute
	# sollen aber aus ihrem eigenen Haus nachrücken, dafür fragt der Nachschub faction_squads.hq_door().
	crowd.faction_squads = faction_squads
	# Posten an Fenstern und auf Dächern: Höhe wird zum Vorteil – und zur Gefahr. Muss NACH
	# faction_squads.setup() stehen, denn erst dort bekommen die Zentralen ihr Gebäude (entry.faction);
	# dort steht immer eine Wache. add_child VOR setup: setup misst per Raycast, wo unter jedem Posten
	# der Boden liegt, und braucht dafür die Welt.
	lookouts = Lookouts.new()
	add_child(lookouts)
	lookouts.setup(crowd, interiors, squad, camera_rig, materials, npc_combat)
	hud.add_weapon_state(combat)   # Magazin, Vorrat, Nachladen und Hitze in der Agentenleiste
	hud.add_notoriety(squad, notoriety, npc_combat, sfx)
	hud.notoriety_banner.watch_squads(faction_squads)
	hud.add_combat_mode(squad, crowd, traffic, npc_combat, vision)  # Waffen gezogen: Gescannte im Fraktionskasten
	hud.add_minimap(camera_rig, squad, crowd, npc_combat)           # Stadtkarte mit Vierteln und Wahrzeichen
	hud.minimap.interiors = interiors   # freie Karte: Hausgrundrisse und Zentralen (gebacken wird aufgeschoben, minimap.setup)
	hud.minimap.target_info = hud.target_info       # Erfasste Figuren in ihrer Fraktionsfarbe statt grau
	hud.minimap.sky = sky_cars                      # Flugwagen und ihre Landebuchten in der Signaturfarbe
	hud.minimap.faction_squads = faction_squads     # Zentralen: gekappt/zerstört, Radar (Schwenk, Ring, X)
	hud.target_info.set("faction_squads", faction_squads)   # Radar-Tafel unter der Maus (target_info, falls vorhanden)

	# Waffen, die in der Welt liegen. Braucht die Auswahl (wer hebt auf), die Passanten (wer lässt fallen),
	# die Navigation (wohin fällt sie), die Materialien (Modell und Leuchtfleck), Sound und die Meldungen.
	# Steht NACH dem HUD (Meldungen, Zielanzeige) und VOR LevelOfDetail.apply – die Modelle wollen Sichtweiten.
	_stage("orders")
	weapon_drops = WeaponDrops.new()
	add_child(weapon_drops)
	weapon_drops.setup(squad, crowd, navigation, materials, sfx, hud.notoriety_banner)
	if combat.gore != null:
		combat.gore.weapon_drops = weapon_drops   # Waffen am Boden fliegen bei Schuss und Explosion mit
	combat.weapon_drops = weapon_drops             # Repulsor Rifle: die gezogene Waffe fällt aus der Hand
	weapon_drops.notoriety = notoriety             # Aufheben und Ablegen fällt Zeugen auf
	hud.target_info.weapon_drops = weapon_drops    # liegende Waffen unter der Maus, eigener Zeiger
	hud.weapon_picker.weapon_drops = weapon_drops  # Inventarfenster (weapon_picker.gd): Waffen ablegen
	# EIN REGELWERK (E-R) (2026-11-23), M9: Lager der Zentralen nach dem Modus (Modes.cache_list; ELIMINATION: ohne gesperrte Geräte, ≤ 3 je Zentrale,
	# keine in Tempel/Versteck) – beide Rollen, vor stock_caches (statt versus_caches)
	weapon_drops.game_mode = game_mode
	weapon_drops.stock_caches(faction_squads)      # schweres Gerät liegt in den Zentralen, nicht auf der Straße

	# Müllabfuhr: Sie braucht den Verkehr (sie IST Verkehr), die Passanten (Leichen), die liegenden Waffen,
	# die Trümmer und den Sound. Muss NACH weapon_drops und props stehen – beide räumt sie ab.
	garbage_trucks = GarbageTrucks.new()
	add_child(garbage_trucks)
	garbage_trucks.setup(traffic, crowd, weapon_drops, destruction.props, squad, sfx,
		int(counts["garbage"]), combat.gore)

	# Verfolgen: Ein Linksklick auf eine Person hängt die Auswahl dauerhaft an sie. Braucht nur den Trupp
	# und die Navigation – das Ziel kommt aus der Zielanzeige, wie beim Einsteigen und Aufheben.
	follow_orders = FollowOrders.new()
	add_child(follow_orders)
	follow_orders.setup(squad, navigation)

	# GEFOLGSCHAFT: Wer mit dem Persuadertron bekehrt wurde, folgt dem Trupp in Formation, hebt herumliegende
	# Waffen auf und kämpft selbstständig. Der Manager braucht alles, was ein Gefolgsmann berührt: den Trupp
	# (wem er folgt), combat (Signal persuaded, Schießen), npc_combat (Gegnerwahl), die liegenden Waffen, die
	# Innenräume (Etagen, Aufzug), Navigation, Passanten und die Meldungen. Steht deshalb HIER – nach
	# npc_combat, weapon_drops, den Innenräumen und dem HUD. Das Signal combat.persuaded verbindet er selbst.
	followers = Followers.new()
	add_child(followers)
	followers.setup({"squad": squad, "combat": combat, "npc_combat": npc_combat, "weapon_drops": weapon_drops,
		"interiors": interiors, "navigation": navigation, "crowd": crowd, "banner": hud.notoriety_banner})
	combat.followers = followers   # Deckel der Gefolgschaft (persuade_check), Zielanzeige
	# Bekehren im Nahkontakt: Der Rechtsklick (combat.set_trigger) schickt einen Agenten mit Persuadertron hin.
	# Wer bekehren geht, lässt Verfolgen und den Weg zu einer Waffe fallen – deshalb die beiden Nachreichungen.
	# vehicle_control (Einsteigen abbrechen) kommt weiter unten dazu, es entsteht erst dort.
	persuade_orders = PersuadeOrders.new()
	add_child(persuade_orders)
	persuade_orders.setup(squad, combat, navigation, hud.notoriety_banner)
	persuade_orders.follow_orders = follow_orders
	persuade_orders.weapon_drops = weapon_drops
	persuade_orders.sfx = sfx
	combat.persuade_orders = persuade_orders
	# Clone Shield: derselbe Laufauftrag (clone_orders erbt von persuade_orders), am Ziel ein Scan und der Körpertausch.
	clone_orders = CloneOrders.new()
	add_child(clone_orders)
	clone_orders.setup(squad, combat, navigation, hud.notoriety_banner)
	clone_orders.follow_orders = follow_orders
	clone_orders.weapon_drops = weapon_drops
	clone_orders.sfx = sfx
	combat.clone_orders = clone_orders
	# Molecular Dissolver: wieder derselbe Laufauftrag (dissolve_orders erbt von persuade_orders), am Ziel der Stoß.
	dissolve_orders = DissolveOrders.new()
	add_child(dissolve_orders)
	dissolve_orders.setup(squad, combat, navigation, hud.notoriety_banner)
	dissolve_orders.follow_orders = follow_orders
	dissolve_orders.weapon_drops = weapon_drops
	dissolve_orders.sfx = sfx
	combat.dissolve_orders = dissolve_orders
	# LEICHEN WEGSCHAFFEN (Wunsch 2026-10-12: „Ich kann Leichen … ziehen und aus dem Sichtfeld von Zeugen schaffen. Zum Beispiel kann
	# ich die Leichen ins Wasser schmeißen.“): Linksklick auf eine Leiche (Zielanzeige: hovered_corpse) schickt den nächsten freien
	# Agenten hin, er steckt die Waffe weg und zieht sie als Ragdoll hinter sich her (gore.gd); Rechtsklick wirft sie zum Zeiger
	# (combat._request_throw, VOR allen anderen Rechtsklick-Aufträgen). Braucht gore (combat.gore, darf fehlen – dann zieht
	# corpse_haul den Körper ohne Physik), die Zeugenregel (notoriety), Navigation, Sound und die Innenräume (Sichtprüfung).
	corpse_haul = CorpseHaul.new()
	add_child(corpse_haul)
	corpse_haul.setup(squad, crowd, combat, combat.gore, notoriety, navigation, sfx, interiors)
	combat.corpse_haul = corpse_haul
	hud.target_info.corpse_haul = corpse_haul   # Zeiger GREIFEN über einer Leiche, WERFEN solange einer zieht
	# HACKEN: wieder derselbe Laufauftrag (hack_orders erbt von persuade_orders) – Lift aufs Dach, 8 s am Radar, Zeugenregel.
	# Alles über set(): Felder, die es (noch) nicht gibt, bleiben folgenlos.
	if ResourceLoader.exists(HACK_ORDERS_PATH):
		var hack_script: Script = load(HACK_ORDERS_PATH)
		if hack_script != null:
			hack_orders = hack_script.new()
			add_child(hack_orders)
			hack_orders.setup(squad, combat, navigation, hud.notoriety_banner)
			var hack_parts := {"follow_orders": follow_orders, "weapon_drops": weapon_drops, "sfx": sfx,
				"interiors": interiors, "faction_squads": faction_squads, "npc_combat": npc_combat,
				"notoriety": notoriety, "target_info": hud.target_info}
			for field: String in hack_parts:
				hack_orders.set(field, hack_parts[field])
			combat.set("hack_orders", hack_orders)
			persuade_orders.set("hack_orders", hack_orders)
			clone_orders.set("hack_orders", hack_orders)
			dissolve_orders.set("hack_orders", hack_orders)
			hud.target_info.set("hack_orders", hack_orders)
	# STROM: derselbe Laufauftrag für Stromkasten und -verteiler (power_orders erbt von persuade_orders) – 10 s abschalten, 60 s
	# reparieren, Zeugenregel; dazu die Reparaturtrupps der Stadt (power_repair). Beide dürfen fehlen, alles über set().
	if ResourceLoader.exists(POWER_ORDERS_PATH):
		var power_script: Script = load(POWER_ORDERS_PATH)
		if power_script != null:
			power_orders = power_script.new()
			add_child(power_orders)
			power_orders.setup(squad, combat, navigation, hud.notoriety_banner)
			var power_parts := {"follow_orders": follow_orders, "weapon_drops": weapon_drops, "sfx": sfx,
				"interiors": interiors, "notoriety": notoriety, "hack_orders": hack_orders}
			for field: String in power_parts:
				power_orders.set(field, power_parts[field])
			hud.target_info.set("power_orders", power_orders)
	if ResourceLoader.exists(POWER_REPAIR_PATH):
		var repair_script: Script = load(POWER_REPAIR_PATH)
		if repair_script != null:
			power_repair = repair_script.new()
			add_child(power_repair)
			power_repair.setup({"crowd": crowd, "navigation": navigation, "interiors": interiors,
				"faction_squads": faction_squads, "squad": squad, "combat": combat, "camera_rig": camera_rig, "sfx": sfx,
				"banner": hud.notoriety_banner, "power_orders": power_orders})
	# Greift die Person unter dem Zeiger den Trupp an, wird der Rechtsklick zum Schuss statt zum Bekehren
	# (combat.persuade_yields) – das weiß nur npc_combat.
	combat.npc_combat = npc_combat

	# Leben in den Obergeschossen: Bewohner und Fundstücke, sobald eine Etage zum ersten Mal gebaut wird.
	# Braucht die Innenräume (Signal und Etagen-Navigation), den Spawner (Bewohner), die liegenden Waffen
	# (Fundstücke) und die Navigation. Muss NACH weapon_drops stehen.
	floor_life = FloorLife.new()
	add_child(floor_life)
	floor_life.setup(interiors, crowd, weapon_drops, navigation, squad)
	floor_life.free_roam = mission.is_empty() or MissionData.is_free_roam(mission)   # mehr leichte Waffen in den Wohnungen
	# EIN REGELWERK (E-R) (2026-11-23), M4: Etagenfunde nach dem Modus (ELIMINATION: keine; beide Rollen) – vorher nur im Versus gesetzt (E1 A14)
	floor_life.no_finds = not Modes.allows(game_mode, "floor_finds")
	# Versus 0.9 (E1) Nacharbeit (2026-11-22), B1: Häuser und Kiosktreppen öffnen nur eigene oder sichtbare Agenten (beide Rollen)
	# EIN REGELWERK (E-R) (2026-11-23), M15: als SEITENREGEL (_apply_sides_fog) – jetzt und bei jeder Seitenänderung des Trupp-Registers neu
	_apply_sides_fog()
	var squad_reg = Squads.get_register()
	if squad_reg != null and squad_reg.has_signal("squads_changed") and not squad_reg.is_connected("squads_changed", _apply_sides_fog):
		squad_reg.connect("squads_changed", _apply_sides_fog)

	# Fliegende Polizeidrohnen: brauchen squad, crowd, combat, notoriety, npc_combat, Kamera, Innenräume,
	# Sound und die HUD-Meldungen – und müssen VOR LevelOfDetail.apply entstehen (eigene Sichtweiten).
	_stage("drones")
	police_drones = PoliceDrones.new()
	add_child(police_drones)
	police_drones.setup(ctx, squad, crowd, combat, notoriety, interiors, camera_rig, sfx, npc_combat,
		hud.notoriety_banner)
	police_drones.lookouts = lookouts           # Heckenschützen an Fenstern und auf Dächern sind ihr Hauptauftrag
	police_drones.faction_squads = faction_squads   # Radar der Polizeizentrale aus/zerstört: keine neuen Drohnen
	contact_shadows.drones_from(police_drones)  # Bodenflecken auch unter den Drohnen
	traffic.drones = police_drones              # Wende in der Luft (Immelmann): nie durch eine Drohne (keine Physik)
	hud.minimap.drones = police_drones          # Drohnen als blaue Punkte auf der Stadtkarte
	hud.combat_mode.drones = police_drones      # ... und im Kampfmodus als blauer Kasten
	# Mission ohne Polizei (world.police = false): keine Drohnen am Himmel. Nicht spawn(0) – spawn setzt die erste
	# Drohne über dem Zentrum immer, auch bei 0.
	# Freie Karte: spawn erkennt sie selbst und fliegt das Flugnetz der gezeichneten Straßen (freeform_flight_net.gd),
	# Anzahl nach Netzlänge (Config.POLICE_DRONE_PER_KM); eingesetzt wird nach dem Abtasten im ersten Bild.
	if _police_enabled():
		police_drones.spawn(Config.scaled(Config.POLICE_DRONE_COUNT))   # kleinere Stadt: weniger Streifen, gleiche Dichte
	combat.drones = police_drones   # Schüsse der Agenten können Drohnen treffen
	combat.banner = hud.notoriety_banner

	# MILITÄRSPINNEN (spiders.gd): dieselben Abhängigkeiten wie die Drohnen und ebenso VOR LevelOfDetail.apply (eigene
	# Sichtweiten). NICHT an die Polizei gebunden – sie gehören der Miliz. Der Manager entsteht immer: Missionen setzen ihre
	# Spinnen selbst ein (mission_runner -> main.spiders.spawn), Kampf, Kampfmodus und Karte kennen ihn auch ohne eine Spinne.
	# add_child VOR setup: Ein- und Fußpunkte suchen per Raycast und brauchen die Welt.
	spiders = Spiders.new()
	add_child(spiders)
	# PAKET BTS (2026-11-24), ONSLAUGHT-Nacharbeit M2: ohne Fahndung nur die Weltmeldungen der Spinnen (_spider_banner)
	spiders.setup(ctx, squad, crowd, combat, notoriety, interiors, camera_rig, sfx, npc_combat, _spider_banner())
	combat.spiders = spiders            # Treffer, Explosionen, Flamme, Ionenimpuls, Zielen und Raketenlenkung
	hud.minimap.spiders = spiders       # große grüne Marke mit acht Beinstrahlen
	hud.combat_mode.spiders = spiders   # grüner Milizkasten um den Rumpf
	faction_squads.spiders = spiders    # Spinne des freien Spiels mit einem Agenten als Hauptziel = Jagd der Miliz
	_spawn_free_spiders()

	# Tatort-Einsatz: Wo viel geschossen wird – und sofort bei jeder Explosion – rückt die Polizei an.
	# Braucht die Passanten (Beamte), den Verkehr (Streifenwagen), die Navigation, das Kampfsystem (Meldungen
	# über Schüsse, Tote und Explosionen), npc_combat (wer schon kämpft, wird nicht kommandiert), die
	# HUD-Meldungen und den Sound. Die Drohnen werden NACHGEREICHT wie combat.drones: Sie entstehen zwar
	# schon oben, aber ohne sie funktioniert der Einsatz genauso – dann kommt eben keine geflogen.
	police_response = PoliceResponse.new()
	add_child(police_response)
	police_response.setup(crowd, traffic, navigation, combat, npc_combat, hud.notoriety_banner, sfx)
	police_response.drones = police_drones
	police_response.max_stage = _police_max_stage()
	hud.minimap.response = police_response  # Tatorte als pulsierender Ring auf der Stadtkarte
	if not _police_enabled():
		# MISSION OHNE POLIZEI – so wenig Polizei wie möglich, ohne in die Stadt einzugreifen: keine Polizisten unter
		# den Passanten (crowd.no_police), keine Drohnen, keine Kontrollen, kein Einsatz an Tatorten, Streifenwagen
		# schießen nicht. Übrig bleiben die Wachen der Polizeizentrale und Streifenwagen als bloßer Verkehr.
		police.process_mode = Node.PROCESS_MODE_DISABLED
		police_response.process_mode = Node.PROCESS_MODE_DISABLED
		hud.minimap.response = null
		npc_combat.police_cars = false

	# Space-Shuttle: bringt nachrückende Fraktionsleute (faction_squads: gefallene Wachen, crowd: Fraktionsleute der
	# Stadtbevölkerung) zur Zentrale und beamt sie herunter. Braucht Navigation (Beampunkt), Materialien, Kamera
	# (Entfernen außer Sicht) und Sound – alles vier steht hier. Beiden Auftraggebern wird es NACHGEREICHT wie
	# crowd.faction_squads (sie entstehen weiter oben und kommen ohne es aus, dann rückt eben niemand nach).
	# Muss wie die Drohnen VOR LevelOfDetail.apply entstehen: Es setzt eigene Sichtweiten (es fliegt 72 m hoch),
	# die das LOD sonst auf 80 m kürzte – das Shuttle zerfiele im Anflug.
	dropships = Dropships.new()
	add_child(dropships)
	dropships.setup(navigation, materials, camera_rig, sfx)
	faction_squads.dropships = dropships
	crowd.dropships = dropships

	# Agenten im Fahrzeug: braucht Verkehr, Navigation, Kamera, Aufmerksamkeit und die HUD-Meldungen
	vehicle_control = VehicleControl.new()
	add_child(vehicle_control)
	vehicle_control.setup(squad, traffic, navigation, camera_rig, notoriety, hud.notoriety_banner, sfx)
	persuade_orders.vehicle_control = vehicle_control   # wer bekehren geht, steigt nicht mehr ein
	clone_orders.vehicle_control = vehicle_control
	dissolve_orders.vehicle_control = vehicle_control
	if hack_orders != null:
		hack_orders.set("vehicle_control", vehicle_control)
	if power_orders != null:
		power_orders.set("vehicle_control", vehicle_control)   # wer zum Stromkasten geht, steigt nicht mehr ein
	# Flugwagen: fliegen, landen zum Aussteigen, Banner des Leitstands. Nach dem Flug (gelandet, ausgestiegen,
	# Auswahl gewechselt) gehört der Kamera-Pivot wieder der Etage der Auswahl – sofort, nicht erst beim
	# nächsten Tür- oder Etagenereignis.
	vehicle_control.sky = sky_cars
	vehicle_control.interiors = interiors   # Aus- und Einstieg an einem Flugwagen auf dem Dach
	vehicle_control.sky_camera_done.connect(_update_camera_floor)
	# Fahrstühle: der Stockwerkswähler liegt als letztes Kind im HUD (über allem), die Bedienung verbindet Taste F
	# und den Klick auf den Aufzug mit der Mechanik in building_interiors (lift_at / ride / floor_changed). Steht
	# hier, weil sie Squad, HUD-Meldungen und die fertige Mechanik braucht – alles drei gibt es erst jetzt.
	hud.add_floor_picker()
	elevator_control = ElevatorControl.new()
	add_child(elevator_control)
	elevator_control.setup(squad, interiors, hud.floor_picker, hud.notoriety_banner)
	hud.target_info.elevator_control = elevator_control  # Mauszeiger über einem bedienbaren Aufzug
	# KELLEREINGÄNGE (passages.gd, Etappe 3): Das Register gehört dem Stadtbaum und kennt weder Auswahl noch Meldungszeile – beides
	# gibt es erst hier. Dazu die Aufzugsbedienung: Mitfahrer und Gefolgsleute wie beim Lift (elevator_control.party_of), Banner über
	# elevator_control.post. Per has_method/set: Ein Register ohne diese Felder bleibt still (set auf ein fehlendes Feld tut nichts).
	if passages != null and is_instance_valid(passages):
		if passages.has_method("setup_play"):
			# Etappe 3b: dazu die Kamera – passages ruft _update_camera_floor jedes Bild, solange ein Ausgewählter die Kiosktreppe geht
			passages.setup_play(squad, hud.notoriety_banner, elevator_control, _update_camera_floor)
		else:
			passages.set("squad", squad)
			passages.set("banner", hud.notoriety_banner)
			passages.set("elevator_control", elevator_control)
	# BEFEHLSWEG (Multiplayer Stufe 0, 2026-11-17): Ausführer der Welt-Verben – hier, weil alle Bedienungen, die ein Klick
	# erreicht (follow/persuade/clone/dissolve/hack/power_orders, corpse_haul, weapon_drops, vehicle_control, elevator_control,
	# passages), jetzt stehen. Die Agenten-Verben (Kachel, Inventar) kommen aus verbs_agent.gd, falls es die Datei gibt.
	verbs_world = VerbsWorld.new()
	add_child(verbs_world)
	verbs_world.setup(self)
	if ResourceLoader.exists(VERBS_AGENT_PATH):
		var verbs_script: Variant = load(VERBS_AGENT_PATH)
		if verbs_script is Script and (verbs_script as Script).can_instantiate():
			verbs_agent = (verbs_script as Script).new()
			add_child(verbs_agent)
			if verbs_agent.has_method("setup"):
				verbs_agent.call("setup", self)
	# Kamera-Pivot auf die Etage der Auswahl (siehe _update_camera_floor): nach jeder Fahrt, bei jedem Betreten oder
	# Verlassen eines Hauses und bei jedem Auswahlwechsel
	interiors.floor_changed.connect(func(_walker: Node3D, _entry, _level: int) -> void: _update_camera_floor())
	interiors.door_passed.connect(func(_agent: Node3D, _entered: bool) -> void: _update_camera_floor())
	# HAUSEINSTURZ (Tragpfeiler 2026-10-20): Wer drin war, ist tot und bekommt kein door_passed mehr – ohne diesen Anstoß bliebe
	# der Pivot auf der Etage oder im Keller eines Hauses stehen, das es nicht mehr gibt
	interiors.building_removed.connect(func(_body: Node3D) -> void: _update_camera_floor())
	# VERSIEGELTE HÄUSER (Etappe 4): Will ein eigener Agent aus dem Erdgeschoss eines Hauses ohne offene Straßentür hinaus, bleibt er an
	# der Innenwand stehen und der Kern meldet no_exit (je Figur höchstens alle 3 s). Nur eigene Agenten bekommen das Banner –
	# Razzien, Trupps, Missionseinheiten und Bewohner werden ebenso beobachtet, sollen aber nichts melden.
	if interiors.has_signal("no_exit"):
		# Multiplayer Stufe 3 (2026-11-18): Der Host rechnet auch die Agenten der Mitspieler – deren Banner geht über post_for
		# (MELDUNGEN) nur an den Besitzer. Einzelspieler: Squads.is_multi() ist falsch, der zweite Zweig läuft nie.
		interiors.connect("no_exit", func(walker: Node3D, _entry) -> void:
			if squad != null and is_instance_valid(squad) and (squad.agents as Array).has(walker):
				hud.notoriety_banner.post("NO EXIT – USE THE LIFT", Color(1.0, 0.45, 0.2))
			elif not net_client and Squads.is_multi() and walker is Squads.Agent \
					and Squads.player_of(walker) != Squads.LOCAL_PLAYER and hud.notoriety_banner.has_method("post_for"):
				hud.notoriety_banner.call("post_for", walker, "NO EXIT – USE THE LIFT", Color(1.0, 0.45, 0.2)))
	# Beim Auswählen kommt die Kamerafahrt dazu (_on_selection_changed). Die Reihenfolge stimmt so: squad.spawn
	# wählt beim Aufstellen schon einmal alle aus, da ist hier noch nichts verbunden – die Kamera fährt also
	# nicht gleich beim Start los.
	squad.selection_changed.connect(_on_selection_changed)
	# Zeugen: gezogene Waffe vertreibt Passanten, ein Autodiebstahl ruft den Besitzer auf den Plan,
	# ein Gefecht räumt die Straße, und in ein fremdes Haus (rote Türplakette) geht man nicht ungesehen.
	bystanders = Bystanders.new()
	add_child(bystanders)
	bystanders.setup(squad, crowd, notoriety, npc_combat, interiors, hud.notoriety_banner)
	vehicle_control.bystanders = bystanders
	bystanders.police_response = police_response  # Leichenfund: wer einen Toten sieht, ruft die Polizei (Nutzer 2026-10-11)
	bystanders.faction_squads = faction_squads  # ... und ein Kamerad der eigenen Fraktion holt Verstärkung
	sweep_scans = SweepScans.new()
	add_child(sweep_scans)
	sweep_scans.setup(squad, crowd)
	sweep_scans.notoriety = notoriety   # Kontrolle verweigert -> VERDÄCHTIG (notoriety.fled_check)
	sweep_scans.traffic = traffic       # hinter einem Wagen abtauchen (Vision.hidden_from)
	faction_squads.sweep_scans = sweep_scans    # Absuch-Trupps (Leichenfund) scannen; mission_runner liest main.sweep_scans
	police_response.sweep_scans = sweep_scans   # ... und die Beamten, die einen Tatort untersuchen
	police_response.notoriety = notoriety
	police_drones.traffic = traffic             # Landeplatz, Spursperre, Absturz (sonst fragt die Streife main.traffic)
	_setup_police_crews()
	_setup_car_occupants()

	# Punks machen dumme Dinge: klauen Autos, knallen Leute ab. Muss NACH npc_combat, traffic und
	# bystanders stehen – das Gefecht führt npc_combat, und der Besitzer des geklauten Wagens hängt
	# an den Zeugen. camera_rig entscheidet, ob eine Tat überhaupt stattfindet (nur im Blickfeld).
	street_crime = StreetCrime.new()
	add_child(street_crime)
	street_crime.setup(squad, crowd, traffic, npc_combat, navigation, camera_rig, hud.notoriety_banner, sfx)
	street_crime.bystanders = bystanders  # wie oben bei vehicle_control nachgereicht, nicht als 9. Abhängigkeit
	if _city_level == "off":
		street_crime.process_mode = Node.PROCESS_MODE_DISABLED   # E4a (2026-11-23), 5.4: CITY OFF – keine Straßenkriminalität (die Feuerpause behält es)
	# REMOTE EXPLOSIVE (combat/remote_bombs.gd, Kind von combat): Zeugen des Anheftens (notoriety), Schießerei in der Nähe macht NPCs
	# zaghafter (police_response.fight_near), und der Autodieb steigt vor der Explosion aus (street_crime.eject_now) – nachgereicht
	if combat.remote_bombs != null:
		combat.remote_bombs.wire({"notoriety": notoriety, "police_response": police_response, "street_crime": street_crime})

	# Laservisier des Scharfschützengewehrs: zeigt, wo der Schuss landet – seit es Etagen und Dächer gibt,
	# entscheidet die Geometrie darüber, ob er überhaupt hinauskommt. Braucht die Auswahl, die Kamera und
	# denselben Bildmaßstab wie die Zielerfassung (Pixel-Look rechnet Mausposition um).
	var sight := LaserSight.new()
	add_child(sight)
	sight.setup(squad, camera_rig.camera, combat, materials)
	laser_sight = sight

	# Sichtweiten für Kleinkram (Draw Calls) – einmal über alles, was jetzt steht
	_stage("lod")
	LevelOfDetail.apply(self)
	light_culler.update_now()

	# PAUSEN (siehe breaks oben): nach Etagenleben, Zentralen, Posten, Polizei und Wartung, vor der Mission – deren Figuren melden
	# sich beim Erscheinen an. breaks.gd zuerst: break_roles meldet über dessen Fassade an. Passanten entstehen erst, wenn die
	# Navigation steht (crowd._physics_process) – crowd.spawned ist dann längst verbunden.
	if ResourceLoader.exists(BREAKS_PATH):
		var breaks_script: Script = load(BREAKS_PATH)
		if breaks_script != null:
			# create: city_builder hat den Planer meist schon angelegt – ein zweiter per .new() räumte sich selbst ab (_enter_tree),
			# und breaks zeigte dann auf einen freigegebenen Knoten
			breaks = breaks_script.call("create", self)
	break_roles = BreakRoles.new()
	add_child(break_roles)
	break_roles.setup(self)
	# STADTLEBEN (siehe city_life oben): nach den Pausen (es meldet sich bei breaks/break_roles an und hört auf break_ended),
	# street_crime und passages stehen schon. create(self) legt den Knoten „CityLife“ an, setup(self) holt sich den Rest.
	# Ohne Datei, ohne create oder ausgeschaltet (SW2_LIFE=0) läuft die Stadt wie bisher.
	if ResourceLoader.exists(CITY_LIFE_PATH):
		var life_script: Variant = load(CITY_LIFE_PATH)
		if life_script is Script and (life_script as Script).can_instantiate():
			var life: Variant = (life_script as Script).call("create", self)
			if life is Node and is_instance_valid(life):
				city_life = life
				if (life as Node).get_parent() == null:
					add_child(life as Node)   # create() hat ihn nicht selbst eingehängt
				if (life as Node).has_method("setup"):
					(life as Node).call("setup", self)
				if (life as Node).has_method("set_crowd"):
					(life as Node).call("set_crowd", _world_crowd())   # Missionsdichte: mehr freie Bürger im Bild
	_stage("street life")
	if not _airless():
		ambient_sounds = AmbientSounds.new()
		add_child(ambient_sounds)
		ambient_sounds.setup(self)
		pigeons = Pigeons.new()
		add_child(pigeons)
		pigeons.setup(self)
	var scene_list: Variant = (mission.get("world", {}) as Dictionary).get("scenes", []) if not mission.is_empty() else []
	if scene_list is Array and not (scene_list as Array).is_empty() and _city_level != "off":   # E4a (2026-11-23): CITY OFF ohne Szenen
		street_scenes = StreetScenes.new()
		add_child(street_scenes)
		print("Straßenszenen: %d" % street_scenes.setup_scenes(self, scene_list, materials))

	# Pausenmenü (ESC) gibt es immer; eine Mission bringt dazu Ziele, Meldungen und ihr Ende mit. Der Runner setzt
	# Trupp, Figuren und Waffen, sobald die Navigation steht – noch hinter dem Verbindungsschirm (siehe _ready).
	_stage("mission")
	mission_hud = MissionHud.new()
	add_child(mission_hud)
	mission_hud.setup(self)
	if not mission.is_empty():
		mission_runner = MissionRunner.new()
		mission_runner.net_mode = net_mode   # Multiplayer Stufe 4 (2026-11-18): VOR setup ("" im Einzelspieler)
		mission_runner.game_mode = game_mode   # EIN REGELWERK (E-R) (2026-11-23): Modus VOR setup (beide Rollen; Ablaufregeln M11–M14)
		add_child(mission_runner)
		mission_runner.setup(self, mission, mission_path, from_editor)
		mission_hud.attach(mission_runner)
		if bystanders != null:
			bystanders.mission_runner = mission_runner   # Missionswachen sehen nach Leichen und lösen beim Fund Alarm aus
	else:
		# FREIES SPIEL: nur das Messer, am Ende die Kaserne der Miliz zerstören (free_roam_goal.gd). Immer, auch wenn die
		# Zentralen noch nicht gegründet sind (das geschieht erst in faction_squads._process): Gewonnen wird, sobald die
		# Miliz-Zentrale existiert UND zerstört ist.
		free_goal = FreeRoamGoal.new()
		add_child(free_goal)
		free_goal.setup(self, PlayerFaction.current)
		free_goal.arm(squad.agents)
		mission_hud.attach(free_goal)
	# FEUERPAUSE bis zum Missionsbeginn (siehe HOLD_FIRE_SYSTEMS). Seit dem letzten Luftholen lief kein Bild – keins dieser
	# Systeme hat also schon gedacht. Die Drohnen halten erst nach ihren ersten Weltbildern an (_settle_world).
	# EIGENES HQ (world/player_hq_site.gd, Nutzer 2026-10-25): nach dem Runner – der Missionsschlüssel ist der Platz im Profil.
	# Dynamisch geladen wie city_life: Fehlt die Datei, läuft alles wie vorher.
	# Multiplayer Stufe 4 (2026-11-18): HQ und Zufallsaufträge auch im Mehrspieler, bei BEIDEN Rollen (die Wirtschaft schaltet sich
	# selbst erst ab GO scharf und spiegelt beim Mitspieler nur; gebucht wird beim Besitzer). Einzelspieler unverändert.
	# Versus 0.9 (E1) (2026-11-22), A14: im Versus weder HQ noch Aufträge (beide Rollen) – dort zählt nur das Partiegeld
	# EIN REGELWERK (E-R) (2026-11-23), M1/M2: Modusregeln „hq“ und „jobs“ (ELIMINATION: keins) – Aufträge weiter nur auf der freien Karte
	if Modes.allows(game_mode, "hq") and ResourceLoader.exists(PLAYER_HQ_PATH):
		var hq_script: Variant = load(PLAYER_HQ_PATH)
		if hq_script is Script and (hq_script as Script).can_instantiate():
			player_hq = (hq_script as Script).call("create", self)
			if player_hq != null and player_hq.has_method("setup"):
				player_hq.call("setup", self)
	# ZUFALLSAUFTRÄGE (mission/free_jobs.gd, Nutzer 2026-10-25): nur im freien Spiel – Leute entführen, töten, sprengen … gegen Geld
	if Modes.allows(game_mode, "jobs") and (mission.is_empty() or MissionData.is_free_roam(mission)) \
			and ResourceLoader.exists(FREE_JOBS_PATH):
		var jobs_script: Variant = load(FREE_JOBS_PATH)
		if jobs_script is Script and (jobs_script as Script).can_instantiate():
			free_jobs = (jobs_script as Script).call("create", self)
			if free_jobs != null and free_jobs.has_method("setup"):
				free_jobs.call("setup", self)
	# EIN REGELWERK (E-R) (2026-11-23), VERTRAG 3.3 – REGELKNOTEN IN JEDEM SPIEL (alle Systeme stehen, vor der Feuerpause). WO: nur wo die Regeln
	# gerechnet werden – nicht beim Mitspieler, dort rechnet der Host – CombatRules → combat_rules (+ Alias versus_combat); danach
	# der Seiten-Nebel erneut (gore.vs_fog hängt an combat_rules). CombatMarks in BEIDEN Rollen → combat_marks (+ Alias
	# versus_marks; verbindet sich in setup mit combat_rules, falls da). Gesperrte Verben des Modus in BEIDEN Rollen (Kampagne,
	# Free Roam, Koop: leere Liste = keine Sperre wie bisher; ELIMINATION: SELL/UPGRADE/HQ/JOB mit Modes.TXT_CREDITS).
	if not net_client:
		combat_rules = _make_rules_node(COMBAT_RULES_PATH, "CombatRules")
		versus_combat = combat_rules
		_apply_sides_fog()
	combat_marks = _make_rules_node(COMBAT_MARKS_PATH, "CombatMarks")
	versus_marks = combat_marks
	Commands.set_denied(Modes.deny_verbs(game_mode), _mode_deny_text())   # ONSLAUGHT (2026-11-24), 9 (e): Text nach Modus
	# ONSLAUGHT (2026-11-24), VERTRAG 9 (d): Spinnen-Mesh im Ladeteil vorwärmen (beide Rollen, einmal) – sonst Standbild bei Welle 5
	if game_mode == Modes.ONSLAUGHT and spiders != null:
		var warm_us := Time.get_ticks_usec()
		spiders.prewarm()
		# ONSLAUGHT (2026-11-24), Integration: EINE Logzeile je Ladevorgang (Testauftrag 17 A: „spiders.prewarm im Ladeteil“)
		print("[ONS] spiders.prewarm im Ladeteil: %.1f ms" % ((Time.get_ticks_usec() - warm_us) / 1000.0))
	# PAKET BTS (2026-11-24), ONSLAUGHT-Nacharbeit M3: Figurenarten der Wellen vorwärmen (beide Rollen, einmal, Stadtwürfel unberührt)
	if game_mode == Modes.ONSLAUGHT:
		var fig_us := Time.get_ticks_usec()
		var warmed := _ons_prewarm_figures()
		print("[ONS] Figurenarten im Ladeteil vorgewärmt: %d Körper, %d Waffen, %.1f ms" % [int(warmed[0]), int(warmed[1]),
			(Time.get_ticks_usec() - fig_us) / 1000.0])
	_hold_fire(HOLD_FIRE_SYSTEMS)
	if police_drones != null:
		_held_lookouts = police_drones.lookouts
		police_drones.lookouts = null
	if Modes.allows(game_mode, "armoury") and not from_editor:
		add_child(preload("res://scripts/ui/armoury_access.gd").new())
	_world_ready = true   # ab jetzt darf _process auf Trupp und Kamera zugreifen
	_stage("")   # letzte Stufe abschließen (Log)


# ==============================================================================
#  LADE-TAKT (Nutzerwunsch 2026-10-05: „alles muss super smooth ineinander laufen“)
# ==============================================================================

## Stufen mit eigener Zeile auf dem Ladeschirm (intro_screen.set_stage): Schlüssel -> [Zeile, Fortschritt 0..1 zu BEGINN
## der Stufe]. Zu SEHEN sind nur Stufen, nach denen ein Bild durchläuft (_breathe, _settle_world) – alle anderen
## Schlüssel von _stage landen nur im Log. Der Fortschritt ist gemessene Zeit (Log "[BUILD]"/"[SETTLE]", Fensterlauf
## 2026-10-05, Rastermission example_first_strike: Aufbau 10,3 s + Einschwingen 4,7 s; Stadt 7,1 s samt ihrem ersten
## Bild, Netz 1,3, Systeme 1,8, Navigation 1,7, erstes 3D-Bild 2,4), damit der Balken im Takt der Arbeit springt.
const LOAD_STAGES := {
	"city": ["MAPPING CITY GRID", 0.02],
	"navmesh": ["TRACING STREET NETWORK", 0.47],
	"systems": ["DEPLOYING FIELD UNITS", 0.56],
	"navsync": ["SYNCHRONIZING NAVIGATION", 0.69],
	"optics": ["CALIBRATING OPTICS", 0.80],
	"feed": ["STABILIZING DRONE FEED", 0.92],
}
## Letzte Zeile, unmittelbar vor intro.finish()
const STAGE_READY := "CONNECTION ESTABLISHED"
## Vor dem ersten blockierenden Stück (_await_screen_up): so viele Bilder und so lange seit dem Einhängen des Schirms
## mindestens, so lange höchstens auf den Vorhang warten
const SCREEN_UP_FRAMES := 3
const SCREEN_UP_MIN_MS := 250
const SCREEN_UP_TIMEOUT_MS := 2500
## Einschwingen (_settle_world): ein Bild gilt unter SETTLE_SMOOTH_MS als ruhig, SETTLE_SMOOTH_FRAMES davon hintereinander
## heißt „läuft“; Notbremse nach SETTLE_TIMEOUT_MS. Die ersten SETTLE_LOG_FRAMES Bilder stehen einzeln im Log.
const SETTLE_SMOOTH_MS := 50.0
const SETTLE_SMOOTH_FRAMES := 6
const SETTLE_TIMEOUT_MS := 15000
const SETTLE_LOG_FRAMES := 10
## Höchstens so viele Bilder auf die bereite Navigation warten (normal 2) – danach geht es auch ohne weiter, wie früher
const SETTLE_NAV_FRAMES := 8

var _build_usec := 0            # Beginn des Aufbaus (Time.get_ticks_usec)
var _stage_key := ""            # laufende Stufe (_stage)
var _stage_usec := 0            # ihr Beginn
var _stage_frame_usec := 0      # davon in durchgelassenen Bildern (_breathe) – im Log getrennt ausgewiesen
var _nav_held := RID()          # Weltkarte, die _breathe gerade angehalten hat
var _render_held := false       # 3D-SubViewport angehalten (_hold_world_render)
var _render_mode := SubViewport.UPDATE_WHEN_VISIBLE   # sein Takt davor
var _saved_physics_steps := 0   # Projektwert, solange _settle_world ihn auf 1 hält (0 = nichts gehalten)


## Stufe wechseln: die vorige mit ihrer Dauer ins Log ("[BUILD] city 6123 ms", ein durchgelassenes Bild getrennt), die
## neue auf den Schirm, falls sie dort eine Zeile hat. "" schließt ab und schreibt die Gesamtzeit.
func _stage(key: String) -> void:
	var now := Time.get_ticks_usec()
	if _stage_key != "":
		var frame_ms := _stage_frame_usec / 1000.0
		var line := "[BUILD] %-9s %6.0f ms" % [_stage_key, (now - _stage_usec) / 1000.0 - frame_ms]
		if _stage_frame_usec > 0:
			line += "  (+ Bild %.0f ms)" % frame_ms
		print(line)
	_stage_key = key
	_stage_usec = now
	_stage_frame_usec = 0
	if key == "":
		print("[BUILD] gesamt    %6.0f ms" % ((now - _build_usec) / 1000.0))
		return
	_show_load_stage(key)


func _show_load_stage(key: String) -> void:
	var shown: Array = LOAD_STAGES.get(key, [])
	if shown.size() == 2:
		_show_stage(str(shown[0]), float(shown[1]))


## Zeile und Fortschritt an den Ladeschirm – nur, solange er steht und die Schnittstelle kennt (sonst nichts).
func _show_stage(text: String, progress: float) -> void:
	if _intro == null or not is_instance_valid(_intro) or not _intro.has_method("set_stage"):
		return
	_intro.call("set_stage", text, progress)


## Wartet, bis mindestens ein ganzes Bild durch ist (im Fenster: gezeichnet). Über die Bildzählung der Engine – zwei
## Wartepunkte hintereinander dürfen nie im selben Bild durchrutschen (siehe Kopf von _ready).
func _next_frame() -> void:
	var frame := Engine.get_process_frames()
	while Engine.get_process_frames() == frame and is_inside_tree():
		await get_tree().process_frame


## LUFTHOLEN im Aufbau: ein Bild durchlassen, damit der Schirm die neue Zeile zeichnet und seine eigene Bewegung ein Stück
## weiterläuft. Sicher nur an den drei Stellen in _build_world – dort steht jeweils, was in diesem Bild schon im Baum hängt
## und warum es nichts Halbfertiges anfasst.
## Die WELTKARTE der Navigation hält dabei an (map_set_active false): Hängen schon Regionen an ihr, gliche das
## durchgelassene Bild sie ab – bei der großen Stadt ~5 s für die ganze Karte, ganz gleich, wie wenig sich geändert hat
## (gemessen 2026-09-23) – und danach noch einmal, sobald der Rest des Aufbaus etwas anfasst. Angehalten wird sie genau
## einmal abgeglichen, gezielt in _settle_world. Wieder an geht sie nach dem Bild im selben Aufruf, der das nächste Stück
## baut; bis zum nächsten Luftholen bzw. bis _settle_world läuft dazwischen kein Physikschritt, also auch kein Abgleich.
## IMMER anhalten, nie nach map_is_active fragen: An- und Abschalten sind Aufträge in der Warteschlange des Servers, die
## erst der nächste Physikschritt abarbeitet – map_is_active meldet den Stand davor. Beim zweiten Luftholen stand dort
## noch „aus“ vom ersten, das Anhalten fiel weg, und das Bild glich die Karte doch ab (gemessen: 1,8 s statt 0,2 s).
## In der Reihenfolge abgearbeitet heißen „an“ (voriges Luftholen) und „aus“ (dieses) zusammen: aus.
func _breathe() -> void:
	var map := get_world_3d().navigation_map
	NavigationServer3D.map_set_active(map, false)
	_nav_held = map
	var started := Time.get_ticks_usec()
	await _next_frame()
	_stage_frame_usec += Time.get_ticks_usec() - started
	if _nav_held.is_valid():
		NavigationServer3D.map_set_active(_nav_held, true)
		_nav_held = RID()


## SCHIRM STEHT? Vor dem ersten blockierenden Stück muss der Ladeschirm zu sehen sein. Nach einem Szenenwechsel (RETRY,
## Editor-Test, Menü) liegt noch der Vorhang darüber (transition_curtain.gd), und der hebt sich per Tween – friert ihn der
## Stadtbau halb gehoben ein, starrt man die ganze Ladezeit auf einen violetten Schleier statt auf den Schirm. Gewartet
## wird, bis er weg ist (er gibt sich am Ende selbst frei), mindestens aber SCREEN_UP_FRAMES Bilder und SCREEN_UP_MIN_MS
## seit shown_at (eine Einblendung des Schirms soll nicht im ersten Bild stehen bleiben). Hebt niemand, lässt die
## Notbremse den Aufbau trotzdem los – der Vorhang hebt sich dann über seinen eigenen Wächter.
func _await_screen_up(shown_at: int) -> void:
	var started := Time.get_ticks_msec()
	var frames := 0
	while is_inside_tree():
		var now := Time.get_ticks_msec()
		var curtain := get_tree().root.get_node_or_null(TransitionCurtain.NODE_NAME)
		if frames >= SCREEN_UP_FRAMES and now - shown_at >= SCREEN_UP_MIN_MS and curtain == null:
			break
		if now - started >= SCREEN_UP_TIMEOUT_MS:
			print("[BUILD] Vorhang nach %d ms noch nicht gehoben – Aufbau beginnt trotzdem" % (now - started))
			break
		await _next_frame()
		frames += 1
	print("[BUILD] Schirm steht: %d ms gewartet, %d Bilder" % [Time.get_ticks_msec() - started, frames])


## DIE WELT ZEICHNET ERST, WENN SIE SOLL. Der 3D-SubViewport (PixelViewport: Palette bzw. Pixel-Look) steht vom Anfang des
## Aufbaus bis _settle_world auf UPDATE_DISABLED. Jedes Bild nach _create_camera zeichnete sonst die Stadt hinter dem
## deckenden Schirm – und das erste Zeichnen der Stadt ist teuer (Shader-Varianten, alle Instanzen erstmals einsortiert,
## SDFGI-Kaskaden). So bleiben die Bilder des Schirms billig, und das teure erste Zeichnen bekommt in _settle_world einen
## eigenen, gemessenen Platz. Zeichnet die Welt direkt ins Fenster (Palette aus), bleibt alles wie bisher: disable_3d des
## Fensters überlebte den Szenenwechsel, ein vergessenes Zurückstellen ließe den Editor ohne 3D.
func _hold_world_render(hold: bool) -> void:
	var sub := _render_viewport as SubViewport
	if sub == null:
		return
	if hold and not _render_held:
		_render_mode = sub.render_target_update_mode
		sub.render_target_update_mode = SubViewport.UPDATE_DISABLED
		_render_held = true
	elif not hold and _render_held:
		sub.render_target_update_mode = _render_mode
		_render_held = false


## Was der Lade-Takt an Navigation und Engine verstellt hat, zurückgeben (Ende von _settle_world, _exit_tree). Beides
## gehört nicht der Szene: Die Weltkarte ist die des Fensters, der Physik-Takt der Engine.
func _release_load_holds() -> void:
	if _nav_held.is_valid():
		NavigationServer3D.map_set_active(_nav_held, true)
		_nav_held = RID()
	if _saved_physics_steps > 0:
		Engine.max_physics_steps_per_frame = _saved_physics_steps
		_saved_physics_steps = 0


## EINSCHWINGEN HINTER DEM SCHIRM. Nach dem Aufbau kam früher EIN Bild von ~9 s (bei jedem Start, auch mit warmem
## Shader-Zwischenspeicher), dann Bilder um 130 ms und erst nach gut zehn Sekunden flüssige – der Schirm stand dabei still.
## Jetzt in Teilen, jedes mit eigener Zeile im Log ("[SETTLE] …"), vor jedem teuren Teil ein Bild mit seiner Zeile:
##   1. ERSTE WELTBILDER, noch ohne 3D ("navsync"): die ersten _process der fertigen Welt, call_deferred, dann der
##      Abgleich der Weltkarte, die _breathe seit dem Aufbau angehalten hat – bis navigation.is_ready(). Gemessen
##      (2026-10-05, 12.800 Polygone): Der erste Physikschritt baut eine Iteration noch OHNE die Polygone der Regionen
##      (deren eigene Iterationen entstehen erst dabei), der zweite fügt alles zusammen – 1,3 s, das Teuerste hier, mit
##      der Polygonzahl wachsend. Reihenfolge wie früher: erstes _process und erstes _physics_process vor dem Abgleich.
##      NICHT map_force_update: Es baute ebenfalls nur die leere Iteration, der echte Abgleich kam trotzdem danach.
##      Danach gilt die Feuerpause auch für die Drohnen (HOLD_FIRE_SYSTEMS: ihr erstes Bild ist Aufbau).
##   2. ein billiges Bild für die Zeile "optics" (sonst stünde sie erst NACH dem teuren 3D-Bild da)
##   3. ERSTES 3D-BILD: _hold_world_render(false) – die Stadt zeichnet zum ersten Mal, aus der Spielkamera, verdeckt.
##   4. BIS ES RUHIG LÄUFT: SETTLE_SMOOTH_FRAMES Bilder hintereinander unter SETTLE_SMOOTH_MS – Pipelines, SDFGI und das
##      Einschlafen ferner Figuren und Wagen passieren noch hinter dem Schirm, der dabei wieder flüssig läuft.
## PHYSIK-TAKT: Solange der Schirm steht, höchstens EIN Physikschritt je Bild. Sonst holt jedes Bild nach einem langen Stück
## die verlorene Zeit in drei Schritten nach (max_physics_steps_per_frame=3, Projekt) – jeder Schritt mit der ganzen
## wachen Stadt, und schon ist das nächste Bild wieder lang (die Spirale aus firefight-performance). Die Spielzeit hinter
## dem Schirm darf langsamer laufen, es sieht sie niemand. Danach zurück auf den Projektwert.
func _settle_world() -> void:
	var started := Time.get_ticks_usec()
	_saved_physics_steps = Engine.max_physics_steps_per_frame
	Engine.max_physics_steps_per_frame = 1
	var rid := _render_viewport.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid, true)
	var front := SettleProbe.new()
	var back := SettleProbe.new(front)
	add_child(front)
	add_child(back)
	# 1. Erste Weltbilder samt Abgleich der Navigation, noch ohne 3D – bis die Karte bereit ist (Notbremse SETTLE_NAV_FRAMES)
	var map := get_world_3d().navigation_map
	var before := NavigationServer3D.map_get_iteration_id(map)
	var nav_from := Time.get_ticks_usec()
	var nav_frames := 0
	_show_load_stage("navsync")
	while is_inside_tree():
		await _probe_frame(front, "Welt %d" % (nav_frames + 1), true)
		nav_frames += 1
		if navigation.is_ready() or nav_frames >= SETTLE_NAV_FRAMES:
			break
	print("[SETTLE] Navigation: %d Bilder, %.0f ms, Iteration %d -> %d, bereit: %s" % [nav_frames,
		(Time.get_ticks_usec() - nav_from) / 1000.0, before, NavigationServer3D.map_get_iteration_id(map),
		"ja" if navigation.is_ready() else "nein"])
	# Drohnen: ihr erstes Bild (Flugnetz abtasten, auf der freien Karte die Streifen einsetzen) ist durch – ab hier Feuerpause
	# auch für sie (siehe HOLD_FIRE_SYSTEMS)
	if _hold_fire_active:
		_hold_fire(["police_drones"])
	_log_look()
	# PARTEIEN + GEFUEHL (E2) (2026-11-23), 5.1/7: KARTENLESER S1–S6 direkt nach dem Abgleich der Navigation (noch ohne 3D) – nur wo
	# Regeln gerechnet werden, mit CPU-Platz oder zum Messen (SW2_MAP_READER=1); Einzelspieler ohne Messschalter: nichts
	if _reader_wanted():
		await _run_map_reader()
	# 2. Zeile für das erste 3D-Bild
	_show_load_stage("optics")
	await _probe_frame(front, "Zeile", true)
	# Ruckler 2026-11-15 (Nutzer: „Haare und Shader hinter dem Ladeschirm vorwärmen“): weiche Haare/Capes der Passanten JETZT
	# bauen und in den Vorrat legen (soft_coat.prewarm; gemessen 0,3 s für 81 Stoffe, höchstens 0,9 s) – im Spiel hielt jeder
	# Aufbau das Bild 4–5 ms an, im Befund-Lauf mit VSync 10–37 ms.
	# Entsteht die Bevölkerung erst ein Bild später, holt Teil 4 es nach (der Aufruf kostet nichts, wenn nichts fehlt).
	if crowd != null:
		crowd.prewarm_soft_cloth()
	# Ruckler 2026-11-15: Proben fürs Vorwärmen der Pipelines aufstellen – sie zeichnen ab dem ersten 3D-Bild mit (_warmup_begin)
	var warm := _warmup_begin()
	# 3. Erstes 3D-Bild
	_hold_world_render(false)
	await _probe_frame(front, "3D", true)
	await _warmup_end(warm, front)   # Ruckler 2026-11-15: die Proben noch ein paar Bilder stehen lassen, dann weg
	# 4. Bis es ruhig läuft
	_show_load_stage("feed")
	var calm := 0
	var frames := 0
	var worst := 0.0
	var smooth_from := Time.get_ticks_msec()
	while calm < SETTLE_SMOOTH_FRAMES and is_inside_tree():
		if crowd != null:
			crowd.prewarm_soft_cloth()   # Ruckler 2026-11-15: Nachzügler des Vorrats weicher Stoffe (siehe Teil 2)
		var ms: float = await _probe_frame(front, "Bild %d" % (frames + 1), frames < SETTLE_LOG_FRAMES)
		frames += 1
		worst = maxf(worst, ms)
		calm = calm + 1 if ms <= SETTLE_SMOOTH_MS else 0
		if Time.get_ticks_msec() - smooth_from >= SETTLE_TIMEOUT_MS:
			print("[SETTLE] Notbremse: nach %d ms noch nicht ruhig" % SETTLE_TIMEOUT_MS)
			break
	RenderingServer.viewport_set_measure_render_time(rid, false)
	front.queue_free()
	back.queue_free()
	_release_load_holds()
	var now := Time.get_ticks_usec()
	print("[SETTLE] ruhig nach %d Bildern (%.1f s, schlechtestes %.0f ms) | Einschwingen %.1f s, mit Aufbau %.1f s" % [
		frames, (Time.get_ticks_msec() - smooth_from) / 1000.0, worst, (now - started) / 1000000.0,
		(now - _build_usec) / 1000000.0])


## PARTEIEN + GEFUEHL (E2) (2026-11-23), 5.1: Kartenleser gewollt? Nur wo Regeln gerechnet werden (combat_rules: Host bzw.
## Einzelspieler) – und mit einem CPU-Platz in START oder zum Messen (SW2_MAP_READER=1).
## VS PC 1.0 (E3) (2026-11-23), 2.2: auch, wenn eine Übernahme möglich ist (ein Team mit ≥ 2 Plätzen)
func _reader_wanted() -> bool:
	return combat_rules != null and (_start_has_bot() or _takeover_possible() or OS.get_environment("SW2_MAP_READER") == "1")


## PARTEIEN + GEFUEHL (E2), 1.2: hat START einen CPU-Platz (Eintrag mit "bot")? Die EINE Stelle in main, die das liest – sie entscheidet
## nur, ob der Kartenleser beim Laden rechnet (keine Spielregel).
func _start_has_bot() -> bool:
	var list: Variant = net_start.get("players")
	if not (list is Array):
		return false
	for e: Variant in (list as Array):
		if e is Dictionary and (e as Dictionary).has("bot"):
			return true
	return false


## PARTEIEN + GEFUEHL (E2) (2026-11-23), 5.1/7.1: KARTENLESER S1–S6 hinter dem Ladeschirm – Zeile „AI IS READING THE MAP“, ein Bild
## abwarten, scripts/ai/map_reader.gd per load() (nie preload), tac_graph = reader.run(self, {}), map_reader_stats = reader.stats().
## Fehlt das Skript oder scheitert der Lauf: map_reader_stats = {"level": 0, "error": …} – das Laden geht weiter. Eine Zeile [AI].
## VS PC 1.0 (E3) (2026-11-23), 9.2 – PHASE 2 nach run() (Stufe 1): reader.sight_step(BOT_PERF.slice_us) je Bild, dazwischen ein Bild
## warten, höchstens BOT_PERF.reader_wall_ms Wanduhr (dann bleibt level 1, why "S7-S8 WALL CLOCK", kein Vermerk im Cache); danach
## map_reader_stats = reader.stats() (+ s7/s8/tt/tp, s78_cpu_ms, s78_wall_ms, s78_failed). Das Ladebild bleibt „AI IS READING THE MAP“.
## Dann das VORLADEN der Computergegner (gegen den GO-Ruck), wenn START einen CPU-Platz hat oder eine Übernahme möglich ist:
## load(BOTS_PATH) und dessen statisches warm() (holt alle Unterskripte per load()). Die Zeile [AI] trägt S7/S8/TT/TP.
func _run_map_reader() -> void:
	_show_stage(STAGE_AI_READ, STAGE_AI_READ_AT)
	await _next_frame()
	if not is_inside_tree():
		return
	var t0 := Time.get_ticks_usec()
	var script: Variant = load(MAP_READER_PATH) if ResourceLoader.exists(MAP_READER_PATH) else null
	if not (script is Script) or not (script as Script).can_instantiate():
		map_reader_stats = {"level": 0, "error": "NO SCRIPT"}
		tac_graph = null
		print("[AI] map_reader fehlt (%s) – Stufe 0, Laden geht weiter" % MAP_READER_PATH)
		return
	var reader: Object = (script as Script).new()
	var graph: Variant = reader.call("run", self, {}) if reader.has_method("run") else null
	tac_graph = graph if graph is Object else null
	# VS PC 1.0 (E3) (2026-11-23), 9.2: Phase 2 (S7/S8/Zeittafel/Punkte) in Scheiben hinter dem Ladeschirm
	var wall_note := ""
	if tac_graph != null and reader.has_method("sight_step"):
		var perf := _bot_perf()
		var slice_us := int(perf.get("slice_us", 4000))
		var wall_ms := int(perf.get("reader_wall_ms", 4000))
		var w0 := Time.get_ticks_msec()
		var done := false
		while is_inside_tree():
			done = bool(reader.call("sight_step", slice_us))
			if done or Time.get_ticks_msec() - w0 >= wall_ms:
				break
			await _next_frame()
		if not is_inside_tree():
			return
		if not done:
			wall_note = "S7-S8 WALL CLOCK %d MS" % wall_ms
	var st: Variant = reader.call("stats") if reader.has_method("stats") else null
	if st is Dictionary and (st as Dictionary).has("level"):
		map_reader_stats = (st as Dictionary).duplicate(true)
	else:
		map_reader_stats = {"level": 0, "error": "NO STATS" if reader.has_method("run") else "NO RUN"}
	if tac_graph == null and int(map_reader_stats.get("level", 0)) > 0:
		map_reader_stats["level"] = 0
		map_reader_stats["error"] = "NO GRAPH"
	if wall_note != "":
		map_reader_stats["why"] = wall_note
		map_reader_stats["s78_wall_abort"] = true
	# VS PC 1.0 (E3) (2026-11-23), 2.2: Vorladen der Computergegner im Ladebild (nur load(), statisches warm())
	if _start_has_bot() or _takeover_possible():
		var bd: Variant = load(BOTS_PATH) if ResourceLoader.exists(BOTS_PATH) else null
		if bd is Script:
			var has_warm := false
			for m: Dictionary in (bd as Script).get_script_method_list():
				if str(m.get("name", "")) == "warm":
					has_warm = true
					break
			# VS PC 1.0 (E3) (2026-11-23), Integration: Verweise halten (sonst gibt Godot die Skripte gleich wieder frei, GO-Ruck bliebe)
			_bots_warm = [bd]
			if has_warm:
				var wl: Variant = (bd as Script).call("warm")
				if wl is Array:
					_bots_warm.append_array(wl as Array)
	var ms := (Time.get_ticks_usec() - t0) / 1000.0
	var s := map_reader_stats
	var note := str(s.get("error", ""))
	if note == "":
		note = str(s.get("why", ""))
	print("[AI] map_reader S1 %s ms · S2 %s · S3–S5 %s · S6 %s · total %s · cache %s · level %d%s" % [
		str(s.get("s1_ms", "-")), str(s.get("s2_ms", "-")), str(s.get("s35_ms", "-")), str(s.get("s6_ms", "-")),
		str(s.get("total_ms", "-")), str(s.get("cache", "-")), int(s.get("level", 0)), "" if note == "" else " · " + note]
		+ " · S7 %s · S8 %s · TT %s · TP %s · cpu %s ms · wall %s ms%s · rays %s · covers %s · tt %s · chokes %s/%s/%s" % [
		str(s.get("s7_ms", "-")), str(s.get("s8_ms", "-")), str(s.get("tt_ms", "-")), str(s.get("tp_ms", "-")),
		str(s.get("s78_cpu_ms", "-")), str(s.get("s78_wall_ms", "-")), " · FAILED" if s.get("s78_failed") == true else "",
		str(s.get("rays", "-")), str(s.get("covers", "-")), str(s.get("tt_nodes", "-")), str(s.get("chokes_walk", "-")),
		str(s.get("chokes_neck", "-")), str(s.get("chokes_portal", "-"))]
		+ " · tp %s/%s/%s/%s/%s (main %.0f ms)" % [str(s.get("tp_encounter", "-")), str(s.get("tp_regroup", "-")),
		str(s.get("tp_fallback", "-")), str(s.get("tp_hide", "-")), str(s.get("tp_overwatch", "-")), ms]
		+ str(s.get("line_e4a", "")))   # E4a (2026-11-23), Integration: S11/pairs/third/regroup/fallback/public/hq · AI: AUTO · 0 HINTS


## VS PC 1.0 (E3) (2026-11-23), 9.2: Takte/Budgets der Computergegner (mp_tuning.BOT_PERF per load(); {} ohne)
func _bot_perf() -> Dictionary:
	var t: Variant = load(MP_TUNING_PATH) if ResourceLoader.exists(MP_TUNING_PATH) else null
	if t is Script:
		var p: Variant = (t as Script).get_script_constant_map().get("BOT_PERF")
		if p is Dictionary:
			return p
	return {}


## PARTEIEN + GEFUEHL (E2) (2026-11-23), 5.1/G10 – LADEBILD DER PARTIE (wörter-frei): [] ohne START.split_line (Einzelspieler, Koop),
## sonst bis zu 5 Zeilen: Serie („SERIES A 1 – 0 B · GAME 2“, nur ab Spiel 2), „<KARTE> · ELIMINATION“, START.split_line und die
## Regelkarte Zeile 1–2 (statische match_versus.rule_lines(net_start), per load() – im Einzelspieler lädt sie nie).
func _match_info_lines() -> Array:
	var out: Array = []
	if not net_start.has("split_line"):
		return out
	# ONSLAUGHT (2026-11-24), VERTRAG 9 (c): Wellenmodus – eigenes Ladebild (game_mode steht hier noch nicht: Modus aus START)
	if Modes.of(mission, net_start) == Modes.ONSLAUGHT:
		return _onslaught_info_lines()
	var se: Variant = net_start.get("series")
	if se is Dictionary and int((se as Dictionary).get("game", 1)) >= 2:
		out.append(_series_info_line(se))
	var title := str(mission.get("title", "")).strip_edges().to_upper()
	var opts: Variant = net_start.get("options")
	if opts is Dictionary and (opts as Dictionary).get("open_city") == true:
		var tun := _net_versus_script(MP_TUNING_PATH)   # OPEN CITY (FREE ROAM als Versus-Karte): Titel wie die Lobby
		title = str(tun.get_script_constant_map().get("OPEN_CITY_TITLE", "OPEN CITY")) if tun != null else "OPEN CITY"
	if title == "":
		title = str(net_start.get("mission_key", "MAP")).to_upper()
	out.append("%s · ELIMINATION" % title)
	var split_line := str(net_start.get("split_line", ""))
	if split_line != "":
		out.append(split_line)
	var mv := _net_versus_script(MATCH_VERSUS_PATH)
	if mv != null and _script_has(mv, "rule_lines"):
		var rl: Variant = mv.call("rule_lines", net_start)
		if rl is Array:
			for i in mini(2, (rl as Array).size()):
				out.append(str((rl as Array)[i]))
	while out.size() > 5:
		out.remove_at(out.size() - 1)
	return out


## ONSLAUGHT (2026-11-24), VERTRAG 9 (c) – LADEBILD DES WELLENMODUS (wörter-frei): „<KARTE> · ONSLAUGHT“ (Titel der Karte, sonst ihr
## Schlüssel), START.split_line („SOLO“ / „CO-OP · n PLAYERS“) und die Regelkarte Zeile 1–2 aus der statischen
## MatchOnslaught.rule_lines(net_start) (per load(); fehlt das Skript, bleiben die ersten beiden Zeilen)
func _onslaught_info_lines() -> Array:
	var out: Array = []
	var title := str(mission.get("title", "")).strip_edges().to_upper()
	if title == "":
		title = str(net_start.get("mission_key", "MAP")).to_upper()
	out.append("%s · ONSLAUGHT" % title)
	var split_line := str(net_start.get("split_line", ""))
	if split_line != "":
		out.append(split_line)
	var mo := _net_versus_script(MATCH_ONSLAUGHT_PATH)
	if mo != null and _script_has(mo, "rule_lines"):
		var rl: Variant = mo.call("rule_lines", net_start)
		if rl is Array:
			for i in mini(2, (rl as Array).size()):
				out.append(str((rl as Array)[i]))
	return out


## PAKET BTS (2026-11-24), ONSLAUGHT-Nacharbeit M3 – FIGURENARTEN DER WELLEN VORWÄRMEN (PRUEFUNG ONSLAUGHT M3: der erste Einsatz einer
## Figurenart kostete 38–69 ms in crowd.spawn_unit – Körperteile, Häutungsnetz und Waffe entstehen beim ersten Mal). Im Ladeteil wie
## spiders.prewarm, in beiden Rollen, einmal: je Rolle der Wellen 1 bis WAVES.size() (OnslaughtPlan.wave per load(); fehlt das Skript:
## nichts) Probe-Körper bauen und verwerfen wie power_maintenance._prewarm_gear. humanoids.build_look sichert und setzt den Stadtwürfel
## zurück – Stadt, Wellenfiguren und jede spätere Zufallszahl bleiben gleich; FigureSkin.attach/release füllt den Netz-Speicher der
## Häutung (die Probe hängt dafür kurz 80 m unter der Karte im Baum, es läuft kein Bild dazwischen). Rollen, für die spawn_unit eine
## Frau würfelt (Punks, Zeloten, Rivalen), auch mit diesem Wurf (anderer Körper bzw. andere Würfel). Je Waffe einmal WeaponModel.build.
## KEIN crowd.spawn_unit: das zöge Stadtwürfel, globalen Zufall und Netz-IDs und meldete die Figur bei allen Systemen an.
## Zeitdeckel ONS_WARM_MS. Liefert [Körper, Waffen].
const ONSLAUGHT_PLAN_PATH := "res://scripts/data/onslaught_plan.gd"
const ONS_WARM_SEEDS := 2      # Probe-Körper je Rolle und Wurf (verschiedene Looks: Frisur, Körpervariante, Kleidung)
const ONS_WARM_MS := 1500      # Deckel des ganzen Vorwärmens (Ladeschirm); gemessen wird je Körper davor

func _ons_prewarm_figures() -> Array:
	var plan := _net_versus_script(ONSLAUGHT_PLAN_PATH)
	if plan == null or humanoids == null or not _script_has(plan, "wave"):
		return [0, 0]
	var consts := plan.get_script_constant_map()
	var waves_v: Variant = consts.get("WAVES", [])
	var waves := (waves_v as Array).size() if waves_v is Array else 0
	var spider := str(consts.get("ROLE_SPIDER", "spider"))
	var roles: Array = []
	var weapons: Array = []
	for n in range(1, waves + 1):
		var w: Variant = plan.call("wave", n, 1)
		var groups: Variant = (w as Dictionary).get("groups") if w is Dictionary else null
		if not (groups is Array):
			continue
		for g: Variant in (groups as Array):
			if not (g is Dictionary):
				continue
			var role := str((g as Dictionary).get("role", ""))
			var weapon := str((g as Dictionary).get("weapon", ""))
			if role == "" or role == spider:
				continue
			if not roles.has(role):
				roles.append(role)
			if weapon != "" and not weapons.has(weapon):
				weapons.append(weapon)
	var t0 := Time.get_ticks_msec()
	var skins := FigureSkin.enabled()
	var bodies := 0
	for role: Variant in roles:
		var throws: Array = [false]
		if str(role) in [Config.ROLE_PUNK, Config.ROLE_ZEALOT, Config.ROLE_RIVAL_AGENT]:
			throws.append(true)   # wie spawn_unit: nur diese Rollen würfeln eine Frau
		for female: Variant in throws:
			for i in ONS_WARM_SEEDS:
				if Time.get_ticks_msec() - t0 > ONS_WARM_MS:
					break
				var holder := Node3D.new()
				holder.name = "OnsWarmProbe"
				add_child(holder)
				holder.position = Vector3(0.0, -80.0, 0.0)
				var rig: Dictionary = humanoids.build_look(holder, 1.68 if bool(female) else 1.82, str(role), bool(female),
					"ons_warm_%s_%d_%d" % [str(role), int(bool(female)), i])
				if skins and FigureSkin.attach(holder, rig):
					FigureSkin.release(holder)
				remove_child(holder)
				holder.free()
				bodies += 1
	var models := 0
	for weapon_id: Variant in weapons:
		var model: Node3D = WeaponModel.build(str(weapon_id), materials)
		if model != null:
			model.free()
			models += 1
	return [bodies, models]


## Serienzeile des Ladebilds: 2 Teams „SERIES A 1 – 0 B · GAME 2“, mehr Teams „SERIES · A 1 · B 0 · C 1 · GAME 2“ (Teams aus START)
func _series_info_line(se: Dictionary) -> String:
	var teams: Array = []
	for e: Variant in (net_start.get("players", []) as Array):
		if e is Dictionary:
			var t := int((e as Dictionary).get("team", 0))
			if t >= 1 and not teams.has(t):
				teams.append(t)
	teams.sort()
	var wins: Dictionary = se.get("wins") if se.get("wins") is Dictionary else {}
	var game := int(se.get("game", 1))
	if teams.size() == 2:
		return "SERIES %s %d – %d %s · GAME %d" % [_team_letter(teams[0]), int(wins.get(str(teams[0]), 0)),
			int(wins.get(str(teams[1]), 0)), _team_letter(teams[1]), game]
	var parts: Array = []
	for t: Variant in teams:
		parts.append("%s %d" % [_team_letter(int(t)), int(wins.get(str(t), 0))])
	return "SERIES · %s · GAME %d" % [" · ".join(PackedStringArray(parts)), game]


## Buchstabe eines Teams (MpTuning.team_letter per load(), sonst der Spiegel)
func _team_letter(t: int) -> String:
	var tun := _net_versus_script(MP_TUNING_PATH)
	if tun != null and _script_has(tun, "team_letter"):
		return str(tun.call("team_letter", t))
	return str(TEAM_LETTERS_FALLBACK[clampi(t - 1, 0, 3)])


## Hat das (statische) Skript eine Funktion dieses Namens? (wie _net_power_grid: über die Methodenliste)
static func _script_has(script: Script, fname: String) -> bool:
	if script == null:
		return false
	for m: Dictionary in script.get_script_method_list():
		if str(m.get("name", "")) == fname:
			return true
	return false


## PIPELINES VORWÄRMEN (Ruckler 2026-11-15, Nutzer: „Haare und Shader hinter dem Ladeschirm vorwärmen“). Gemessen: Die Engine
## übersetzt eine Pipeline erst in dem Bild, in dem ein Shader mit einem Netzformat zum ersten Mal GEZEICHNET wird – und das
## Einschwingen zeichnete nur die Startansicht. Alles andere kam im Spiel: 38 Stück im ersten Bild des Aufdeckens (80–89 ms),
## 10–12 in einem Bild beim ersten Losscrollen (52–60 ms), dazu Schüsse und Explosionen. Jetzt steht von jeder
## Kombination im Baum eine winzige Probe 9 m vor der Spielkamera (scripts/render/pipeline_warmup.gd – dort steht, was als
## gleich gilt, was gemessen ist und warum die Proben keinen Schatten werfen), unter dem Schirm: die erste Gruppe im ersten
## 3D-Bild, dann je Bild eine weitere (so verteilen sich die Übersetzungen), am Ende alle noch PipelineWarmup.FRAMES Bilder.
## Der Schirm steht dafür rund 0,5–0,7 s länger. Keine Spuren: keine Kollision, kein Ton, kein Zufallszug, danach ist alles
## wieder weg. Aus mit SW2_PIPE_WARM=0.
## Ruckler 2026-11-16: Die letzte Gruppe stellt die Teile der Häuser noch einmal DURCHSICHTIG auf – das Bild beim ersten
## Losscrollen (50 ms) war das erste Haus, das zum Gitter ausblendet (gemessen danach: 13–15 ms; Gruppe 0,27 s, beim
## allerersten Start einmalig rund 8,5 s). Die Proben folgen der Kamera (Missionen: Sprung zum Trupp), und nach dem
## Aushängen zeichnet sich das Regen-Höhenfeld einmal neu.
## Im Log: "[SETTLE] Vorwärmen: …" (Plan), vor jedem Bild "[SETTLE] Vorwärmen Gruppe …", "[SETTLE] Warm …" je Bild und der
## Zählerstand danach. Stürzt die Engine an einer Probe ab, nennt die letzte Zeile "Vorwärmen Gruppe" die Art.
func _warmup_begin() -> PipelineWarmup:
	if not PipelineWarmup.enabled or camera_rig == null or camera_rig.camera == null:
		return null
	var warm := PipelineWarmup.new()
	add_child(warm)
	warm.prepare(self, camera_rig.camera)
	print("[SETTLE] Vorwärmen: %s | Pipelines %d" % [warm.plan_summary(), _pipeline_compilations()])
	_warmup_group(warm, 0)
	return warm


## Eine Gruppe aufstellen – die Zeile steht VOR dem Bild im Log, in dem sie zum ersten Mal zeichnet
func _warmup_group(warm: PipelineWarmup, index: int) -> void:
	print("[SETTLE] Vorwärmen Gruppe %d (%s): %d Proben" % [index, warm.group_label(index), warm.add_group(index)])


## Die übrigen Gruppen, je Bild eine; dann alle noch PipelineWarmup.FRAMES Bilder mitzeichnen (Teilchen zeichnen erst im Bild
## nach ihrem Start), aushängen und freigeben – queue_free, nie free(): Das gäbe ihre Instanzen synchron frei (ein Abgleich
## mit dem Renderfaden je Knoten).
func _warmup_end(warm: PipelineWarmup, front: SettleProbe) -> void:
	if warm == null:
		return
	var started := Time.get_ticks_msec()
	for i in range(1, warm.group_count() + PipelineWarmup.FRAMES):
		if not is_inside_tree() or not is_instance_valid(warm):
			break
		if i < warm.group_count():
			_warmup_group(warm, i)
		else:
			warm.face()   # Ruckler 2026-11-16: auch im Nachlauf vor die AKTUELLE Kamera (Missionen: Sprung zum Trupp)
		await _probe_frame(front, "Warm %d" % i, true)
	var moves := 0
	var metres := 0.0
	if is_instance_valid(warm):
		moves = warm.follow_moves
		metres = warm.follow_metres
		if warm.get_parent() == self:
			remove_child(warm)
		# Ruckler 2026-11-16: Die Proben sind aus der Welt – das Regen-Höhenfeld einmal ohne sie neu zeichnen lassen
		warm.refresh_height_fields()
		warm.queue_free()
	print("[SETTLE] Vorwärmen fertig: %d ms nach dem ersten 3D-Bild, Pipelines %d, Kamera %d-mal nachgerückt (%.0f m)" % [
		Time.get_ticks_msec() - started, _pipeline_compilations(), moves, metres])


## Ein Bild abwarten und es zerlegt ins Log schreiben: Wanduhr, Skriptzeit aller _process bzw. _physics_process
## (SettleProbe), CPU-/GPU-Zeit des 3D-Viewports, Aufbau der Bildliste (frame_setup), Pipeline-Übersetzungen (Summe der
## Zähler), Draw Calls. Der Rest der Wanduhr ist Engine: Physikschritt, Navigation, Tweens/Timer/call_deferred, 2D, GPU.
## Liefert die Wanduhr in ms.
func _probe_frame(front: SettleProbe, tag: String, log_it: bool) -> float:
	front.proc_us = 0
	front.phys_us = 0
	var t := Time.get_ticks_usec()
	await _next_frame()
	var wall := (Time.get_ticks_usec() - t) / 1000.0
	if log_it and is_inside_tree():
		var rid := _render_viewport.get_viewport_rid()
		var scripts := (front.proc_us + front.phys_us) / 1000.0
		var cpu := RenderingServer.viewport_get_measured_render_time_cpu(rid)
		print("[SETTLE] %-7s %8.1f ms | Skripte %6.1f (Physik %5.1f) | 3D cpu %6.1f gpu %6.1f | setup %5.1f | Rest %7.1f | Pipelines %d | Draws %d" % [
			tag, wall, scripts, front.phys_us / 1000.0, cpu, RenderingServer.viewport_get_measured_render_time_gpu(rid),
			RenderingServer.get_frame_setup_time_cpu(), wall - scripts - cpu, _pipeline_compilations(),
			int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))])
	return wall


static func _pipeline_compilations() -> int:
	return int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_CANVAS)
		+ Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_MESH)
		+ Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SURFACE)
		+ Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_DRAW)
		+ Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SPECIALIZATION))


## Einmal: Was an teurem Licht- und Nachbearbeitungswerk an ist und wie groß Karte und Baum sind – damit sich ein langes
## erstes 3D-Bild einordnen lässt.
func _log_look() -> void:
	var lights: Dictionary = light_culler.stats() if light_culler != null else {}
	print("[SETTLE] Look: SDFGI %s, Volumennebel %s, SSIL %s, SSAO %s, SSR %s, Glow %s | Lichter %d (an %d, Schatten %d) | Navigation %d Polygone, %d Regionen | %d Knoten" % [
		_on_off(environment.sdfgi_enabled), _on_off(environment.volumetric_fog_enabled),
		_on_off(environment.ssil_enabled), _on_off(environment.ssao_enabled), _on_off(environment.ssr_enabled),
		_on_off(environment.glow_enabled), int(lights.get("lights", 0)), int(lights.get("on", 0)),
		int(lights.get("shadows", 0)), int(Performance.get_monitor(Performance.NAVIGATION_3D_POLYGON_COUNT)),
		int(Performance.get_monitor(Performance.NAVIGATION_3D_REGION_COUNT)),
		int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))])


static func _on_off(flag: bool) -> String:
	return "an" if flag else "aus"


## Messfühler für _settle_world: Der vordere läuft in _process und _physics_process vor allen anderen Knoten, der hintere
## (front gesetzt) nach allen – die Spanne dazwischen ist die Skriptzeit des ganzen Baums in diesem Bild.
class SettleProbe extends Node:
	var front: SettleProbe = null
	var proc_us := 0
	var phys_us := 0
	var _proc_at := 0
	var _phys_at := 0

	func _init(p_front: SettleProbe = null) -> void:
		front = p_front
		name = "SettleProbeBack" if p_front != null else "SettleProbeFront"
		process_priority = 1000000 if p_front != null else -1000000
		process_physics_priority = process_priority
		process_mode = Node.PROCESS_MODE_ALWAYS

	func _process(_delta: float) -> void:
		var now := Time.get_ticks_usec()
		if front == null:
			_proc_at = now
		elif front._proc_at > 0:
			front.proc_us += now - front._proc_at

	func _physics_process(_delta: float) -> void:
		var now := Time.get_ticks_usec()
		if front == null:
			_phys_at = now
		elif front._phys_at > 0:
			front.phys_us += now - front._phys_at


# ==============================================================================
#  AUFDECKEN UND FEUERPAUSE (Fensterlauf 2026-10-05)
# ==============================================================================

## Höchstens so lange (ms) wartet das Aufdecken auf den Aufbau des Runners (_await_runner_prepared)
const PREPARE_WAIT_MS := 3000

## FEUERPAUSE HINTER DEM SCHIRM. Fensterlauf 2026-10-05: „RIVAL AGENT OPENS FIRE ON AGENT 1“ – Agent 1 verlor Leben, bevor
## man ihn überhaupt sah (der Gegner stand 8 m neben dem Startplatz). Vom Aufbau bis zum Missionsbeginn (mission_runner.begin;
## freies Spiel: nach dem Aufdecken) greift niemand an, und niemand schlägt Alarm. Dafür stehen diese Systeme still
## (process_mode DISABLED). Die Figuren selbst laufen weiter (eigenes _physics_process, Navigation, Physik) – es entscheidet
## nur niemand, wen sie angreifen, warnen oder scannen:
##   npc_combat     JEDES Gefecht von Figuren und Streifenwagen: Polizei, Gangs, Fraktionen, fremde Agenten, Feinde der
##                  Mission ("mission_hostile"), Posten an Fenstern – samt Warnungen und der Meldung „… OPENS FIRE ON …“
##   police         Kontrollen und Scans von Fußstreife und Streifenwagen (Scan mit Waffe im Gepäck = GESUCHT)
##   street_crime   Punks klauen Wagen und schießen Leute an
##   police_drones  Scans und Feuer der Drohnen – erst ab Schritt 2 von _settle_world: Ihr erstes Bild ist Aufbau (Flugnetz
##                  abtasten, auf der freien Karte die Streifen einsetzen, die erste beim Trupp). Von Anfang an angehalten,
##                  erschiene die erst nach dem Aufdecken, mitten im Bild. In diesen ersten Bildern läuft je EIN Physikschritt
##                  (zusammen gut 0,1 s Spielzeit) – kein Scan wird darin fertig (2,6 s), und Heckenschützen (lookouts) sehen
##                  die Drohnen bis zum Ende der Pause gar nicht.
## Was sonst angreift, braucht eins davon oder eine Fahndungsstufe, die ohne sie nicht steigt (notoriety: gezeigte Waffen –
## die Eingabe ist gesperrt – und Scans): Zentralen und Jagdtrupps, Polizeieinsatz, die Spinnen des freien Spiels. Die laufen
## weiter und schwingen mit ein. SPINNEN EINER MISSION kennt npc_combat nicht – ihre Alarmweite hält mission_runner bis
## begin() zurück (_spawn_spider).
## Warum Anhalten statt einer Sperre in den Systemen selbst: eine Stelle statt fünf, die Systeme bleiben, wie sie sind, und
## ihr erstes Bild danach ist billig (Ziellisten neu aufbauen; ihren Aufbau haben die Drohnen schon hinter sich).
const HOLD_FIRE_SYSTEMS := ["npc_combat", "police", "street_crime"]

var _hold_fire_active := false
var _held_modes := {}                 # angehaltenes System -> sein process_mode davor (Mission ohne Polizei: DISABLED)
var _held_lookouts: Lookouts = null   # police_drones.lookouts, solange die Pause gilt


## Systeme der Feuerpause anhalten (Schlüssel = Felder von main). Mehrfach harmlos.
func _hold_fire(keys: Array) -> void:
	_hold_fire_active = true
	for key: String in keys:
		var node := get(key) as Node
		if node == null or _held_modes.has(node):
			continue
		_held_modes[node] = node.process_mode
		node.process_mode = Node.PROCESS_MODE_DISABLED


## FEUERPAUSE AUFHEBEN: alles wie vorher – eine Mission ohne Polizei behält ihre abgeschaltete Streife. Ruft
## mission_runner.begin() im Augenblick des Missionsbeginns, im freien Spiel _ready nach dem Aufdecken. Mehrfach harmlos.
func release_hold_fire() -> void:
	if not _hold_fire_active:
		return
	_hold_fire_active = false
	var names: Array[String] = []
	for node: Variant in _held_modes.keys():
		if is_instance_valid(node):
			(node as Node).process_mode = _held_modes[node]
			names.append(str((node as Node).name))
	_held_modes.clear()
	if police_drones != null and is_instance_valid(police_drones) and police_drones.lookouts == null:
		police_drones.lookouts = _held_lookouts
	_held_lookouts = null
	print("[SETTLE] Feuerpause aufgehoben, %.1f s nach Aufbaubeginn: %s" % [
		(Time.get_ticks_usec() - _build_usec) / 1000000.0, ", ".join(names)])


## Startplätze stehen, wenn der Runner seinen Aufbau hinter dem Schirm beendet hat (mission_runner._prepare: Trupp, Figuren,
## Waffen) – die Fahrt von der Kugel zielt auf den Trupp. Meist ist er längst fertig (er braucht die bereite Navigation und
## ein paar Physikbilder, das Einschwingen mehr). Höchstens PREPARE_WAIT_MS, dann ohne – begin() wartet ohnehin selbst.
func _await_runner_prepared() -> void:
	if mission_runner == null or mission_runner.prepared:
		return
	var started := Time.get_ticks_msec()
	while is_inside_tree() and is_instance_valid(mission_runner) and not mission_runner.prepared:
		if Time.get_ticks_msec() - started >= PREPARE_WAIT_MS:
			print("[SETTLE] Runner nach %d ms noch nicht aufgebaut – Aufdecken trotzdem" % PREPARE_WAIT_MS)
			return
		await _next_frame()
	print("[SETTLE] Runner aufgebaut nach %d ms Warten" % (Time.get_ticks_msec() - started))


## KONTEXT DES AUFDECKENS (Vertrag mit intro_screen.finish(ctx), Ladeschirm-Paket):
##   camera_rig        die Spielkamera – der Schirm fliegt von der Kugel hinab in die Stadt und übergibt sie dann
##   squad_center      Mitte des Trupps, Ziel der Fahrt (die Startplätze setzt mission_runner._place_squad)
##   city              Ort auf der Kugel (WorldCities: {key, name, region, lat, lon}); im freien Spiel dessen Vorgabe
##   opening_cutscene  die Mission beginnt mit einer Zwischensequenz (mission_runner.opening_cutscene): Das HUD bleibt aus,
##                     das Aufdecken geht direkt in den Letterbox über. Vorher blendete es ganz ein und verschwand im selben
##                     Augenblick wieder (Fensterlauf 2026-10-05).
##   skip_zoom         Testlauf aus dem Editor (F5): ohne die Fahrt – der Autor will gleich testen
func _reveal_context() -> Dictionary:
	var center := camera_rig.global_position if camera_rig != null else Vector3.ZERO
	if squad != null and not squad.agents.is_empty():
		center = squad.selection_center()
	var city := WorldCities.free_roam_city() if mission.is_empty() else WorldCities.for_mission(mission, mission_path)
	return {
		"camera_rig": camera_rig,
		"squad_center": center,
		"city": city,
		"opening_cutscene": mission_runner != null and mission_runner.opening_cutscene(),
		"skip_zoom": from_editor,
	}


## Aufdecken abspielen und abwarten. finish(ctx) über call und die Zahl seiner Parameter, wie begin/run_connection in
## _ready: Der Schirm wird parallel umgebaut – eine finish() ohne Kontext läuft so ebenfalls.
func _finish_intro(intro: IntroScreen, ctx: Dictionary) -> void:
	var takes_ctx := false
	for method: Dictionary in intro.get_method_list():
		if str(method.get("name", "")) == "finish":
			takes_ctx = (method.get("args", []) as Array).size() >= 1
			break
	if takes_ctx:
		await intro.call("finish", ctx)
	else:
		await intro.call("finish")


## Beim Verletzen einen zufälligen Schrei passend zum Geschlecht an der Position der Figur abspielen.
## Panik-Schrei: Jede Figur schreit höchstens alle SCREAM_COOLDOWN Sekunden, und in der ganzen Stadt
## höchstens SCREAM_MAX_PER_SECOND gleichzeitig – sonst wird eine fliehende Menge zum Chor.
func _add_scream(walker: Node3D) -> void:
	if not walker.has_signal("panicked"):
		return
	walker.panicked.connect(func() -> void:
		# BRENNENDE schreien anders und öfter: Ihren Schrei stößt combat._burn_scream an, mit eigener Aufnahme
		# und eigenem Takt. Ohne diese Sperre liefe beides übereinander – der Todeslauf löst alle 1,1 s neue
		# Panik aus, und über jedem Feuerschrei läge noch ein gewöhnlicher Panikschrei derselben Figur.
		if walker.has_meta("burning"):
			return
		var now := Time.get_ticks_msec()
		if now - int(walker.get_meta("scream_ms", -99999)) < int(Config.SCREAM_COOLDOWN * 1000.0):
			return
		if now - _scream_window > 1000:
			_scream_window = now
			_screams_this_second = 0
		if _screams_this_second >= Config.SCREAM_MAX_PER_SECOND:
			return
		_screams_this_second += 1
		walker.set_meta("scream_ms", now)
		sfx.play_file_at(Config.SFX_SCREAM_FEMALE if walker.female else Config.SFX_SCREAM_MALE,
			walker.global_position, 0.07, Config.SFX_SCREAM_DB))


## Stadtweit höchstens alle HURT_SOUND_MIN_GAP_MS ein Schmerzlaut: Eine Explosion wirft zwanzig Figuren um,
## und jede meldet hurt – ohne Lücke belegte das alle Weltstimmen auf einen Schlag (sound_effects.gd).
var _hurt_global_ms := 0


func _add_hurt_sound(walker: Node3D) -> void:
	walker.hurt.connect(func() -> void:
		var now := Time.get_ticks_msec()
		if now - _hurt_global_ms < Config.HURT_SOUND_MIN_GAP_MS:
			return
		_hurt_global_ms = now
		sfx.play_random_at(Config.SFX_HURT_FEMALE if walker.female else Config.SFX_HURT_MALE, walker.global_position))


func _create_camera() -> void:
	camera_rig = CameraRig.new()
	# Freie Karte: Der Pivot bleibt im Spielfeld (sonst schwenkt man in die Dunkelheit hinter der Mauer)
	camera_rig.field = FreeformRuntime.play_field()
	# Im SubViewport (Pixel-Look) oder direkt in der Szene; die 3D-Welt ist dieselbe.
	if _render_viewport == get_viewport():
		add_child(camera_rig)
	else:
		_render_viewport.add_child(camera_rig)
	if Config.TOON_OUTLINES:
		# Der Post-Process färbt auch die Röntgen-Ansicht ein
		_post_material = OutlinePostProcess.attach(camera_rig.camera).material_override


func _create_effects(ctx: BuildContext) -> void:
	_rain = Rain.build(camera_rig)  # folgt der Kamera
	if Config.DUST_MOTES:
		dust = DustMotes.build(camera_rig)  # Schwebestaub, folgt ebenfalls
	if Config.RAIN_COLLISION:
		# Gehört in die WELT, nicht an die Kamera: Das Höhenfeld zeichnet sich bei jeder Bewegung neu,
		# weather.gd rastet es deshalb auf ein grobes Gitter ein.
		_rain_field = Rain.build_collision_field(self)
	# FREIE KARTE: die Raster-Flieger und -Scheinwerfer zögen ihre Bahnen über dem Raster der generierten Stadt (und würfeln
	# dabei aus ctx.rng) – über einer selbst gezeichneten Stadt kreisten sie im Leeren. Seit 2026-10-28 (Nutzer: „Stadt nicht
	# lebendig genug“) eigene: Flieger über dem gezeichneten Straßennetz, Scheinwerfer neben Straßenlaternen.
	if _freeform:
		if not _airless():
			_create_freeform_sky(ctx)
		return
	var traffic := FlyingTraffic.new()
	add_child(traffic)
	traffic.spawn(ctx, Config.scaled(Config.FLYING_CAR_COUNT))   # laufen IMMER (kein Schlaf) – kleinere Stadt, weniger
	if Config.SEARCHLIGHT_COUNT > 0:
		var searchlights := Searchlights.new()
		add_child(searchlights)
		searchlights.spawn(ctx, Config.scaled(Config.SEARCHLIGHT_COUNT))


## Himmelsverkehr und Suchscheinwerfer der freien Karte (siehe _create_effects).
func _create_freeform_sky(ctx: BuildContext) -> void:
	var sky := FreeformSkyTraffic.new()
	add_child(sky)
	var flyers := sky.spawn(ctx.materials)
	var geo = FreeformRuntime.road_geometry()
	var placed := 0
	if Config.SEARCHLIGHT_COUNT > 0 and geo != null:
		var lamps: Array = geo.get("lamps") if geo.get("lamps") is Array else []
		var want := clampi(roundi(float(_freeform_stats.get("road_km", 1.0)) * 1.5), 2, 8)
		var rng := RandomNumberGenerator.new()
		rng.seed = LifeSeed.mix(["searchlights", 7001])
		var order := range(lamps.size())
		for i in range(order.size() - 1, 0, -1):
			var j := rng.randi_range(0, i)
			var tmp: int = order[i]
			order[i] = order[j]
			order[j] = tmp
		var points: Array = []
		for k: int in order:
			if points.size() >= want:
				break
			var lamp: Dictionary = lamps[k]
			var p: Vector2 = lamp.get("p", Vector2.ZERO)
			var toward: Vector2 = lamp.get("toward_road", Vector2.ZERO)
			p -= toward * 1.1
			var far := true
			for q: Vector3 in points:
				if Vector2(q.x, q.z).distance_to(p) < 100.0:
					far = false
					break
			if far:
				points.append(Vector3(p.x, Terrain.height_at(p.x, p.y) if Terrain.active else 0.0, p.y))
		if not points.is_empty():
			var searchlights := Searchlights.new()
			add_child(searchlights)
			searchlights.spawn_at(ctx.materials, points, rng.randi())
			placed = points.size()
	print("Freie Karte: %d Flieger am Himmel, %d Suchscheinwerfer" % [flyers, placed])


# ==============================================================================
#  INPUT (Point-and-Click)
# ==============================================================================

## TAB: Waffen der Auswahl ziehen oder wegstecken – wie der Rechtsklick auf die Waffen-Kachel, nur für alle
## Ausgewählten auf einmal. Hat auch nur einer die Waffe gezogen, stecken alle weg, sonst ziehen alle.
## Über _input, NICHT _unhandled_input: Tab ist in Godot die Taste für den Fokuswechsel (ui_focus_next).
## Hat ein Knopf den Fokus (etwa ABLEGEN in der Waffenauswahl nach einem Klick), verschluckte die GUI die
## Taste sonst. Alt+Tab (Fensterwechsel) zählt nicht. STRG+TAB legt die Waffe ab (_drop_selected_weapons).
func _input(event: InputEvent) -> void:
	if not _world_ready or input_locked:
		return
	# Vor der GUI lösen, auch wenn die Maus jetzt über einer Agentenkachel steht.
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and not event.pressed and _world_right_down:
		_world_right_down = false
		combat.set_trigger(false, event.position)
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_TAB \
			and not event.alt_pressed:
		if spectate_player > 0 and not event.ctrl_pressed:
			_mate_key()   # E4a (2026-11-23), Vertrag e4 3.4: beim Zuschauen wechselt Tab wie die 6 den Gezeigten (eigene Agenten sind tot)
		elif event.ctrl_pressed:
			_drop_selected_weapons()   # Wunsch 2026-09-26: „mit Strg+Tab soll die Waffe abgelegt werden“
		else:
			_toggle_selected_weapons()
		get_viewport().set_input_as_handled()


## STRG+TAB: Jeder ausgewählte Agent legt seine Waffe vor sich auf den Boden – derselbe Weg wie der Knopf ABLEGEN in
## der Waffenauswahl (weapon_drops.drop_from: in die Hocke, hinlegen, mit Restmunition). Wer im Wagen sitzt, liegt,
## schon mit leerer Hand dasteht oder gerade hockt, bleibt, wie er ist.
## Multiplayer Stufe 0 (2026-11-17): Befehl DROP_WEAPONS mit der Auswahl (Rumpf in verbs_world).
func _drop_selected_weapons() -> void:
	Commands.execute(Command.make(Squads.LOCAL_PLAYER, Command.DROP_WEAPONS, squad.selected_agents()))


## Strg+1 … Strg+0: Waffe Nummer index (0 = die leichteste) für alle ausgewählten, lebenden Agenten – gezogen, wie
## nach einer Wahl im Inventarfenster (weapon_picker.gd), mit der Ansage der Waffe.
## Je Agent zählt nur, was er bei sich hat (agent.carried_weapons, die Lesereihenfolge seines Inventar-Rasters): Strg+1 ist
## seine erste Waffe. Auch im freien Spiel – dort trägt jeder sein Start-Kit (agent.ensure_inventory).
## Multiplayer Stufe 0 (2026-11-17): Befehl QUICK_WEAPON mit der Auswahl (Rumpf in verbs_world); die Ansage bleibt hier.
func _quick_weapon(index: int) -> void:
	var cmd := Command.make(Squads.LOCAL_PLAYER, Command.QUICK_WEAPON, squad.selected_agents())
	cmd.arg = index
	var announced := String(Commands.execute(cmd).get("announced", ""))
	if announced != "":
		hud.weapon_picker.play_select_sound(announced)


## Multiplayer Stufe 0 (2026-11-17): Befehl TOGGLE_DRAW mit der Auswahl (Rumpf in verbs_world); der Ton bleibt hier – nur wenn
## jemand bewaffnet war (Ergebnis "draw").
func _toggle_selected_weapons() -> void:
	var result := Commands.execute(Command.make(Squads.LOCAL_PLAYER, Command.TOGGLE_DRAW, squad.selected_agents()))
	if result.has("draw"):
		hud.weapon_picker.play_handling_sound(bool(result["draw"]))


## _unhandled_input statt _input: Klicks auf die Agenten-Leiste werden dort schon
## verbraucht und lösen hier keinen Marschbefehl aus.
func _unhandled_input(event: InputEvent) -> void:
	# Vor dem Aufbau laufen schon Bilder durch (siehe _ready). Eine Mausbewegung in dieser Zeit lief sonst
	# in combat.set_aim() auf einem noch nicht vorhandenen Kampfsystem auf – gemessen als
	# "Nonexistent function 'set_aim' in base 'Nil'" gleich beim Start.
	# ZWISCHENSEQUENZ: Eingabe gesperrt – nur das Mausrad zoomt (Q/E dreht ohnehin, camera_rig._process), siehe cine_zoom_by
	if _world_ready and input_locked and camera_rig != null and camera_rig.cinematic \
			and event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			camera_rig.cine_zoom_by(-Config.ZOOM_STEP)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			camera_rig.cine_zoom_by(Config.ZOOM_STEP)
		return
	if not _world_ready or input_locked:
		return
	# Rechte Maustaste: Feuer (gedrückt halten = Dauerfeuer, Ziel folgt der Maus)
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
		if not event.pressed:
			return   # Bereits in _input verarbeitet
		# STROMKASTEN unter der Maus (power_orders.gd): Der DRUCK schickt einen Agenten zum Abschalten bzw. Reparieren und ist damit
		# erledigt – kein Schuss, kein Waffenziehen. Nimmt der Auftrag ihn nicht (Waffe gezogen = schießen, Leiche in der Hand =
		# werfen, niemand zu Fuß), läuft er wie immer an combat. Das Loslassen geht immer an combat.
		# REMOTE EXPLOSIVE: Ist der Druck ein Zünder (combat/remote_bombs.gd, „noch mal auf rechtklick löst sie aus“), geht er an
		# combat – auch über einem Stromkasten (Durchsicht 2026-10-19).
		var detonates: bool = event.pressed and combat.remote_bombs != null and combat.remote_bombs.detonator_ready()
		if event.pressed and not detonates and power_orders != null and hud.target_info.has_method("hovered_power") \
				and power_orders.request_box(hud.target_info.hovered_power()):
			return
		_world_right_down = true
		combat.set_trigger(true, event.position)
	elif event is InputEventMouseMotion:
		combat.set_aim(event.position)
	elif event is InputEventMouseButton and event.pressed:
		match event.button_index:
			MOUSE_BUTTON_LEFT:
				_handle_move_click(event.position, event.double_click)
			MOUSE_BUTTON_WHEEL_UP:
				camera_rig.zoom_by(-Config.ZOOM_STEP)
			MOUSE_BUTTON_WHEEL_DOWN:
				camera_rig.zoom_by(Config.ZOOM_STEP)
	elif event is InputEventKey and event.pressed and not event.echo:
		# SCHNELLWAHL (Wunsch 2026-09-26): Strg+1 … Strg+0 = die zehn leichtesten Waffen der Auswahl-Reihenfolge
		# (Weapons.wieldable, ohne Medikits) für alle Ausgewählten – im Gefecht schneller als das Menü. Vor der Agentenwahl, sonst
		# wählte Strg+1 zugleich Agent 1 aus.
		if event.ctrl_pressed and event.keycode >= KEY_0 and event.keycode <= KEY_9:
			_quick_weapon(9 if event.keycode == KEY_0 else event.keycode - KEY_1)
			return
		match event.keycode:
			KEY_1, KEY_2, KEY_3, KEY_4:
				squad.select(event.keycode - KEY_1, event.shift_pressed)
			KEY_5:
				squad.select_all()
			KEY_6:
				_mate_key()   # PARTEIEN + GEFUEHL (E2) (2026-11-23), G11: nächster Teamkamerad (Tippen = Sprung, Halten = folgen)
			KEY_SPACE:
				_space_key()   # PARTEIEN + GEFUEHL (E2), G11: einmal wie bisher, zweimal ≤ ALARM_DOUBLE_MS = letzter Alarm
			KEY_F:
				elevator_control.open_picker()  # Stockwerkswähler, wenn ein ausgewählter Agent an einem Aufzug steht
			KEY_J:
				if Modes.deny_verbs(game_mode).has(Command.JOB):
					_mode_credits_banner()   # EIN REGELWERK (E-R) (2026-11-23), M6 (vorher Versus A14): der Modus weist Aufträge ab
				elif free_jobs != null and is_instance_valid(free_jobs) and free_jobs.get("board") != null:
					free_jobs.get("board").call("toggle")   # Auftragstafel des freien Spiels (annehmen, ablehnen, abbrechen)
			KEY_H:
				if Modes.deny_verbs(game_mode).has(Command.HQ):
					_mode_credits_banner()   # EIN REGELWERK (E-R) (2026-11-23), M6 (vorher Versus A14): der Modus weist das HQ ab
				elif player_hq != null and is_instance_valid(player_hq):
					player_hq.call("toggle_window")   # HQ-Fenster (Gründen, Ausbau, HQ-Agenten, Waffenkammer)
			KEY_X:
				vision.toggle(VisionModes.XRAY)
			KEY_I:
				vision.toggle(VisionModes.CONES)   # Sichtkegel statt Infrarot (Nutzer 2026-10-11)
			KEY_F10:
				hud.toggle_graphics_panel()  # Grafik-Werkstatt ein-/ausblenden
			KEY_M:
				music.toggle_pause()
			KEY_N:
				music.next_track()
			KEY_EQUAL, KEY_PLUS, KEY_KP_ADD:
				_adjust_brightness(Config.BRIGHTNESS_STEP)
			KEY_MINUS, KEY_KP_SUBTRACT:
				_adjust_brightness(-Config.BRIGHTNESS_STEP)


## Versus 0.9 (E1) (2026-11-22), A14: J/H im Versus – Aufträge und HQ gibt es dort nicht, das Banner sagt warum
## EIN REGELWERK (E-R) (2026-11-23), M6: J/H in einem Modus, dessen deny_verbs das Verb enthält (heute nur ELIMINATION) – Banner Modes.TXT_CREDITS.
## Sonst (Kampagne, Free Roam, Koop) kein Banner: Tafel bzw. Fenster, falls vorhanden, sonst nichts. Umbenannt aus
## _versus_credits_banner.
func _mode_credits_banner() -> void:
	if mission_hud != null and is_instance_valid(mission_hud):
		mission_hud.post_banner(_mode_deny_text())   # ONSLAUGHT (2026-11-24), 9 (e): im Wellenmodus NOT IN ONSLAUGHT


## ONSLAUGHT (2026-11-24), VERTRAG 9 (e): Text der gesperrten Verben (SELL/UPGRADE/HQ/JOB) – im Wellenmodus TXT_DENIED_ONSLAUGHT
## (dort gibt es keine Partie-Credits), sonst Modes.TXT_CREDITS
func _mode_deny_text() -> String:
	return TXT_DENIED_ONSLAUGHT if game_mode == Modes.ONSLAUGHT else Modes.TXT_CREDITS


## Kamera-Pivot auf den Fußboden der Etage, auf der der erste ausgewählte Agent steht (0 = Straße, Erdgeschoss,
## im Auto). Wer im 3. OG steht, ist 9 m über dem Gehweg – mit dem Pivot unten rutschte seine Etage an den oberen
## Bildrand, bei nahem Zoom schaute die Kamera durch den Fußboden. camera_rig zieht die Höhe weich nach.
## Der Verbindungsschirm vor dem Spiel (intro_screen.gd); null, sobald er abgeblendet ist.
var _intro: IntroScreen
## Steht die Welt? Vor dem Aufbau laufen schon Bilder durch (siehe _ready) – ohne diese Wache griffe
## _process dort auf squad und camera_rig zu, die es noch gar nicht gibt.
var _world_ready := false
## Seit wann ein Auswahlton aussteht (ms), -1 = keiner. Siehe _update_select_sound.
var _select_sound_ms := -1


## Tasten, mit denen ein einzelner Agent ausgewählt wird. GEHALTEN heißt: Die Kamera bleibt an ihm dran
## (siehe _follow_target). Die Reihenfolge ist die der Agenten, die Taste 5 (alle) kommt separat dazu.
const FOLLOW_KEYS := [KEY_1, KEY_2, KEY_3, KEY_4]
## Kürzer gedrückt heißt TIPPEN (Auswahlton), länger heißt HALTEN (Kamera verfolgt, kein Ton).
## Ein normaler Tastendruck dauert 60–150 ms; wer bewusst hält, ist weit über dieser Grenze.
const SELECT_TAP_MS := 250


## GEDRÜCKT HALTEN = VERFOLGEN. Ein kurzer Druck auf die Zahl fährt einmal hin (_on_selection_changed);
## bleibt sie unten, zieht die Kamera jeden Frame mit, auch wenn der Agent läuft, fährt oder Aufzug fährt.
## Dieselbe weiche Dämpfung wie beim Folgen eines Wagens (camera_rig.follow, Config.CAMERA_FOLLOW_SMOOTH),
## und WASD behält Vorrang: Wer sich selbst umschaut, wird nicht zurückgerissen.
## Sitzt der Verfolgte in einem fliegenden Flugwagen, lässt _update_camera_floor die Pivothöhe in Ruhe (die
## Flughöhe setzt vehicle_control); follow nimmt ohnehin nur x und z.
## PARTEIEN + GEFUEHL (E2) (2026-11-23), G11: SPECTATING – 2-Hz-Prüfung (_spectate_check); ohne eigenes Folgen folgt die Kamera dann
## der Mitte des zugeschauten Teamkameraden (WASD hat Vorrang wie bei follow).
func _process(delta: float) -> void:
	if not _world_ready or input_locked:
		return
	var now_ms := Time.get_ticks_msec()
	if now_ms >= _spectate_next_ms:
		_spectate_next_ms = now_ms + SPECTATE_CHECK_MS
		_spectate_check()
		if _hq_zones_until > 0 and (now_ms > _hq_zones_until or _try_hq_zones()):
			_hq_zones_until = 0   # E4a (2026-11-23), 5.1: Zentralen nachgetragen (oder Frist vorbei)
	var ziel := _follow_target()
	_update_select_sound(ziel != Vector3.INF)
	if ziel == Vector3.INF and spectate_player > 0:
		ziel = _squad_center(Squads.squad_of_player(spectate_player))
	if ziel == Vector3.INF:
		return
	_update_camera_floor()   # der Verfolgte kann zwischendurch die Etage wechseln (Aufzug, Treppe)
	camera_rig.follow(ziel, delta)


## Position, der die Kamera gerade folgen soll – Vector3.INF, wenn nichts gehalten wird.
## Tastatur zuerst, danach die Kacheln der oberen Leiste: Beide Wege wählen denselben Agenten aus, also
## soll auch beides gleich verfolgen.
func _follow_target() -> Vector3:
	if ChatLine.typing: return Vector3.INF   # Chat + Cheats (2026-11-22): gehaltene 1–5 sind beim Tippen Text
	for i in mini(FOLLOW_KEYS.size(), squad.agents.size()):
		if Input.is_key_pressed(FOLLOW_KEYS[i]) and not Input.is_key_pressed(KEY_CTRL) and squad.agents[i].is_alive():
			return squad.agents[i].global_position
	if Input.is_key_pressed(KEY_5) and not Input.is_key_pressed(KEY_CTRL) and not squad.selected_agents().is_empty():
		return squad.selection_center()
	# PARTEIEN + GEFUEHL (E2) (2026-11-23), G11: Taste 6 GEHALTEN (≥ SELECT_TAP_MS) = dem gewählten Teamkameraden folgen
	if _mate_player > 0 and Input.is_key_pressed(KEY_6) and not Input.is_key_pressed(KEY_CTRL) \
			and Time.get_ticks_msec() - _mate_key_ms >= SELECT_TAP_MS:
		var mate_at := _squad_center(Squads.squad_of_player(_mate_player))
		if mate_at != Vector3.INF:
			return mate_at
	if hud == null or hud.agent_bar == null:
		return Vector3.INF
	# SICHERUNG: Verlässt die Maus beim Ziehen das Fenster, kann das Loslassen bei der Kachel nie ankommen –
	# sie bliebe für immer „gehalten“ und die Kamera klebte am Agenten fest. Ist die Taste nachweislich
	# oben, werden alle Kacheln zurückgesetzt.
	if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		for panel in hud.agent_bar.panels:
			panel.held = false
		return Vector3.INF
	for panel in hud.agent_bar.panels:
		var agent = panel.held_agent()
		if agent != null:
			return agent.global_position
	return Vector3.INF


## AUSWAHLTON NUR BEIM TIPPEN. Beim Drücken steht noch nicht fest, ob der Spieler tippt oder hält –
## deshalb wird der Ton nur VORGEMERKT und fällt erst beim Loslassen: Ist die Taste bis dahin kürzer als
## SELECT_TAP_MS unten gewesen, war es ein Tippen und der Ton kommt. Bleibt sie länger unten, verfolgt die
## Kamera den Agenten, und der Ton entfällt.
## Der Preis ist eine Verzögerung um die Dauer des Tastendrucks (typisch um 0,1 s). Die Alternative – sofort
## spielen und beim Halten abbrechen – schnitte einen 0,63 s langen Klang mitten im Wort ab.
## "Gehalten" kommt aus _follow_target: Es kennt Tasten UND die Kacheln der Leiste, der Ton verhält sich
## damit auf beiden Wegen gleich, ohne dass die Leiste davon wissen muss.
func _update_select_sound(gehalten: bool) -> void:
	if _select_sound_ms < 0:
		return
	if gehalten:
		if Time.get_ticks_msec() - _select_sound_ms > SELECT_TAP_MS:
			_select_sound_ms = -1   # das ist ein Halten: kein Ton
		return
	_select_sound_ms = -1
	if sfx != null:
		sfx.play(Config.SFX_AGENT_SELECTED)


func _update_camera_floor() -> void:
	# IM FLIEGENDEN FLUGWAGEN gehört der Pivot der Flughöhe: vehicle_control._update_sky_camera setzt sie jedes
	# Bild. Die Etagenhöhe eines Insassen wäre 0 (er steht unsichtbar auf der Straße unter dem Wagen) – sie hier
	# zu setzen, risse den Pivot bei jedem Tür-, Etagen- oder Auswahlereignis und bei gehaltener Folgetaste
	# (_process) sogar jedes Bild 25 m nach unten. Gefragt wird nach demselben Wagen, dem die Kamera folgt
	# (driven_car: der erste ausgewählte Agent, der in einem Wagen sitzt).
	if vehicle_control != null:
		var car = vehicle_control.driven_car()
		if car != null and traffic.is_airborne(car):
			return
	# pivot_height ist die Höhe ÜBER DEM BODEN (camera_rig, Gelände): level_height misst schon ab der Unterkante des
	# Hauses, die Dachhöhe des Flugwagens ist eine Weltkoordinate und wird auf den Boden unter dem Haus bezogen.
	# UNTER DER ERDE (Keller, Tunnel: interiors.is_underground) zählt zusätzlich die ABSOLUTE Fußbodenhöhe
	# (camera_rig.pivot_abs_y): Der Pivot taucht ab, und weil er an der Weltkoordinate hängt, schaukelt er nicht mit dem
	# Gelände darüber. level_height ist dort negativ (Fußboden unter der Unterkante). NAN = an der Oberfläche wie bisher.
	var height := 0.0
	var abs_y := NAN
	var lead: Node3D = null
	for agent in squad.selected_agents():
		lead = agent
		height = interiors.level_height(agent)
		if interiors.is_underground(agent):
			var entry = interiors.building_of(agent)
			if entry != null:
				abs_y = interiors.floor_world_y(entry, interiors.floor_of(agent))
		# AUF DER KIOSKTREPPE (passages.gd, Etappe 3b): Der Pivot folgt ihm Stufe für Stufe (absolute Fußhöhe) – hinunter taucht er
		# schon an der Kiosktür ab (Zoom wie bei der Ankunft unten), hinauf steigt er mit und kehrt oben an die Oberfläche zurück
		if passages != null and is_instance_valid(passages) and passages.has_method("stair_pivot_y"):
			var stair_y: float = passages.stair_pivot_y(agent)
			if not is_nan(stair_y):
				abs_y = stair_y
		# Im Flugwagen, der auf einem Dach STEHT: die Dachhöhe. Der Insasse selbst steht unsichtbar auf der Straße
		# unter dem Wagen (vehicle_control._update_occupants) und zählte als 0 – der Wagen säße oben am Bildrand.
		if agent.in_vehicle != null and sky_cars != null:
			var roof: Dictionary = sky_cars.roof_of(agent.in_vehicle)
			if not roof.is_empty():
				var foot: Vector3 = roof["entry"].body.global_position
				height = float(roof["deck_y"]) - camera_rig.ground_under(foot.x, foot.z)
		break
	camera_rig.pivot_height = height
	# ANKUNFT UNTEN: Beim Abtauchen zoomt camera_rig von selbst heran (Config.UNDERGROUND_ZOOM) – dann muss der Pivot auch
	# über der Grube stehen, sonst rückt sie beim Heranzoomen an den Bildrand. Weiche Fahrt wie die Leertaste.
	var diving := is_nan(camera_rig.pivot_abs_y) and not is_nan(abs_y)
	camera_rig.pivot_abs_y = abs_y
	if diving and lead != null and not camera_rig.cinematic:
		camera_rig.focus_on(lead.global_position)


## AUSWAHLWECHSEL: Pivot auf die Etage der Auswahl UND weiche Fahrt zu ihr hin. Wer die 2 drückt oder ihre
## Zahl in der Leiste anklickt, will seinen Agenten sehen – und der steht nach ein paar Befehlen selten noch
## im Bild. Gefahren wird mit derselben Dämpfung wie bei der Leertaste (camera_rig.focus_on über
## Config.CAMERA_FOCUS_SMOOTH, rund 0,4 s), es springt also nichts, und WASD bricht die Fahrt jederzeit ab.
## Ist niemand (Lebendiges) ausgewählt – etwa nach einem Shift-Klick, der den letzten abwählt, oder bei der
## Zahl eines Toten –, bleibt die Kamera stehen: selection_center() fiele dort auf den GANZEN Trupp zurück
## und risse das Bild grundlos quer über die Straße.
func _on_selection_changed() -> void:
	_update_camera_floor()
	if squad.selected_agents().is_empty():
		return
	_select_sound_ms = Time.get_ticks_msec()   # Ton erst beim Loslassen, siehe _update_select_sound
	camera_rig.focus_on(squad.selection_center())


# ==============================================================================
#  PARTEIEN + GEFUEHL (E2) (2026-11-23), G11 – Kamera: letzter Alarm, Teamkamerad, Zuschauen (Vertrag e2 5.1; gilt in jedem Spiel)
# ==============================================================================

## LEERTASTE: einmal wie bisher (Pivot auf die Etage, weiche Fahrt zur Auswahl); zweimal innerhalb ALARM_DOUBLE_MS → zum letzten Alarm
## (combat_marks.last_alarm: eigener Agent getroffen/gewarnt/gefallen, ≤ 30 s alt). Ohne Alarm bleibt es beim einfachen Druck.
func _space_key() -> void:
	var now := Time.get_ticks_msec()
	var twice := now - _space_last_ms <= ALARM_DOUBLE_MS
	_space_last_ms = -100000 if twice else now
	if twice and combat_marks != null and is_instance_valid(combat_marks) and combat_marks.has_method("last_alarm"):
		var alarm: Variant = combat_marks.call("last_alarm")
		if alarm is Dictionary and (alarm as Dictionary).has("pos") and (alarm as Dictionary)["pos"] is Vector3:
			camera_rig.focus_on((alarm as Dictionary)["pos"])
			return
	_update_camera_floor()
	camera_rig.focus_on(squad.selection_center())


## TASTE 6 (ohne Strg): nächster Teamkamerad-Trupp mit Lebenden (Squads.mates_of, im Kreis nach Spielernummer) – Sprung zu seiner
## Mitte; gehalten folgt die Kamera ihm (_follow_target). Beim Zuschauen wechselt 6 den Zugeschauten. Ohne Teamkameraden: nichts.
func _mate_key() -> void:
	_mate_key_ms = Time.get_ticks_msec()
	var mates := _living_mates()
	# E4a (2026-11-23), Vertrag e4 3.4: beim Zuschauen ohne lebende Teamkameraden (≥ 3 Seiten, eigene Seite aus) wechselt 6 durch die
	# lebenden Trupps der anderen Seiten (_spectate_targets) – derselbe Kreis nach Spielernummer
	if mates.is_empty() and spectate_player > 0:
		mates = _spectate_targets()
	if mates.is_empty():
		_mate_player = 0
		return
	var next := int(mates[0].player)
	var current := spectate_player if spectate_player > 0 else _mate_player
	for sq: Variant in mates:
		if int(sq.player) > current:
			next = int(sq.player)
			break
	_mate_player = next
	if spectate_player > 0:
		_set_spectate(next)   # E4a (2026-11-23): mit MatchVersus.spectate (Nebel der gezeigten Seite)
	var at := _squad_center(Squads.squad_of_player(next))
	if at != Vector3.INF:
		camera_rig.focus_on(at)


## Trupps der Teamkameraden (ohne den eigenen) mit mindestens einem lebenden Agenten, nach Spielernummer
func _living_mates() -> Array:
	var out: Array = []
	if squad == null or not is_instance_valid(squad):
		return out
	for sq: Variant in Squads.mates_of(int(squad.player)):
		if _squad_center(sq) != Vector3.INF:
			out.append(sq)
	return out


## Mitte der lebenden Agenten eines Trupps; Vector3.INF ohne Lebende (oder ohne Trupp)
func _squad_center(sq) -> Vector3:
	if sq == null or not is_instance_valid(sq):
		return Vector3.INF
	var sum := Vector3.ZERO
	var n := 0
	for a: Variant in sq.agents:
		if is_instance_valid(a) and not a.is_dead:
			sum += (a as Node3D).global_position
			n += 1
	return sum / float(n) if n > 0 else Vector3.INF


## SPECTATING (2 Hz aus _process): ELIMINATION läuft, der eigene Trupp hat keine Lebenden, ein Teamkamerad lebt → spectate_player =
## dieser Spieler (der bisherige, solange er lebt; sonst der mit 6 gewählte bzw. der erste); sonst 0. Der Nebel bleibt der des eigenen
## Teams (gleich). Zuschauen mit fremdem Nebel (FFA) kommt mit E4.
## E4a (2026-11-23), Vertrag e4 3.4: ohne lebende Teamkameraden in Partien mit ≥ 3 Seiten (FFA) schaut der Ausgeschiedene einem lebenden
## Trupp einer ANDEREN Seite zu (_spectate_targets); jeder Wechsel geht über _set_spectate an MatchVersus.spectate (Nebel der gezeigten
## Seite; online meldet MatchVersus des Mitspielers den Wunsch an den Host). Mit 2 Seiten wie bisher (dort endet die Partie).
func _spectate_check() -> void:
	var want := 0
	if game_mode == Modes.ELIMINATION and mission_runner != null and is_instance_valid(mission_runner) \
			and not mission_runner.ended and _squad_center(squad) == Vector3.INF:
		var mates := _living_mates()
		if mates.is_empty():
			mates = _spectate_targets()   # E4a (2026-11-23): FFA – andere Seiten (leer mit 2 Seiten)
		if not mates.is_empty():
			want = int(mates[0].player)
			for sq: Variant in mates:
				if int(sq.player) == spectate_player or (spectate_player <= 0 and int(sq.player) == _mate_player):
					want = int(sq.player)
					break
	if want != spectate_player:
		print("[CAM] Zuschauen: %s" % ("Spieler %d" % want if want > 0 else "aus"))
	_set_spectate(want)


## E4a (2026-11-23), Vertrag e4 3.4: lebende Trupps der ANDEREN Seiten, nach Spielernummer – nur in Partien mit ≥ 3 Seiten (Regel nach
## SEITE: START sides bzw. Teams im Register) und nur, wenn die eigene Seite keinen Lebenden mehr hat; sonst leer.
func _spectate_targets() -> Array:
	var out: Array = []
	if squad == null or not is_instance_valid(squad):
		return out
	if maxi(int(net_start.get("sides", 0)), Squads.side_count()) < 3:
		return out
	var own_team := int(squad.team)
	for sq: Variant in Squads.squads():
		if int(sq.team) == own_team and _squad_center(sq) != Vector3.INF:
			return []   # die eigene Seite lebt noch (Teamkamerad): kein fremder Nebel
	for sq: Variant in Squads.squads():
		if int(sq.team) != own_team and _squad_center(sq) != Vector3.INF:
			out.append(sq)
	out.sort_custom(func(a, b): return int(a.player) < int(b.player))
	return out


## E4a (2026-11-23), Vertrag e4 3.4: Zuschauer setzen – bei jedem Wechsel (auch zurück auf 0) MatchVersus.spectate(Zuschauer, Ziel)
## über den Knotennamen (has_method). MatchVersus entscheidet (Seite des Zuschauers aus, Ziel lebt) und zeigt den Nebel des Teams des
## Ziels (VS PC lokal, online über v_fog/v_spec). Zuschauer = Spieler des eigenen Trupps. Lehnt MatchVersus ab (z. B. ist die eigene
## Seite dort noch nicht als „aus“ gebucht), fragt die nächste 2-Hz-Prüfung noch einmal (_spectate_ok = zuletzt angenommenes Ziel).
func _set_spectate(target: int) -> void:
	spectate_player = target
	if target == _spectate_ok:
		return
	var mv: Node = get_node_or_null("MatchVersus")
	if mv == null or not mv.has_method("spectate") or squad == null or not is_instance_valid(squad):
		return
	if mv.call("spectate", int(squad.player), target) == true:
		_spectate_ok = target


## Tasten +/-: über die Einstellung "exposure" (Menü-Prüfung 2026-11-16) – gespeichert, F10-Regler und Menü zeigen denselben
## Wert, und er gilt wie dort als Faktor auf die Belichtung der Mission (Dämmerung), statt sie absolut zu überschreiben.
func _adjust_brightness(amount: float) -> void:
	const GraphicsSettings = preload("res://scripts/render/graphics_settings.gd")
	var value: Variant = GraphicsSettings.set_value("exposure", float(GraphicsSettings.get_value("exposure")) + amount, false)
	GraphicsSettings.save_later(get_tree())
	GraphicsSettings.apply_key("exposure", value, GraphicsSettings.world_from(self))
	var panel = hud.get("graphics_panel") if hud != null else null
	if panel != null and is_instance_valid(panel) and panel.has_method("_sync_controls"):
		panel.call("_sync_controls")   # F10-Regler still nachstellen (graphics_panel gehört einem anderen Trupp)
	print("Helligkeit: %.2f (Welt %.2f)" % [float(value), environment.tonemap_exposure])


## Raycast von der Kamera durch den Mauszeiger auf den Boden -> Laufziel für die Auswahl.
## Zeigt die Maus dabei auf ein Auto, wird daraus ein Einsteigebefehl; Agenten im Wagen fahren zum Ziel,
## statt zu laufen (vehicle_control.gd). Ein Klick auf den Aufzug öffnet den Stockwerkswähler (elevator_control.gd),
## und steht ein Agent in einem Obergeschoss, liegt das Ziel auf dessen Etage statt auf der Straße darunter.
## GEHEN ODER RENNEN (Nutzerwunsch 2026-10-01: „einmal klick sie gehen, doppelklick sie rennen“): Ein Klick auf den
## Boden schickt die Agenten im Gehtempo, der Doppelklick (run = InputEventMouseButton.double_click des Systems ODER der
## eigene Takt Config.RUN_DOUBLE_CLICK_MS / _PX, der zweite Druck) im Renntempo – der erste Klick des Doppelklicks hat das
## Gehen schon gestartet, der zweite stellt es um (squad.run_upgrade). Die Wegelinie (agent_paths) zeigt das Tempo als Farbe.
## Personen, Autos, Waffen, Türen und Aufzüge behalten ihre Bedeutung und laufen wie bisher im Renntempo.
func _handle_move_click(screen_pos: Vector2, run := false) -> void:
	hud.target_info.click_feedback()  # der Mauszeiger blitzt kurz auf: Der Befehl ist angekommen
	# Doppelklick nach EIGENER Uhr: Godots double_click ist der des Betriebssystems (~500 ms) und dem Spieler zu knapp. Ein
	# Klick höchstens RUN_DOUBLE_CLICK_MS nach dem vorigen, höchstens RUN_DOUBLE_CLICK_PX daneben, ist der zweite – und jeder
	# weitere in dieser Frist bleibt Rennen (er käme sonst als einfacher Klick und schickte die Agenten wieder ins Gehen).
	var now_ms := Time.get_ticks_msec()
	if now_ms - _last_click_ms < Config.RUN_DOUBLE_CLICK_MS and screen_pos.distance_to(_last_click_pos) < Config.RUN_DOUBLE_CLICK_PX:
		run = true
	_last_click_ms = now_ms
	_last_click_pos = screen_pos
	# Bei Pixel-Look ist der Render-Viewport kleiner als das Fenster -> Position umrechnen
	if _render_viewport != get_viewport():
		screen_pos /= float(Config.PIXEL_SCALE)
	var camera := camera_rig.camera
	var from := camera.project_ray_origin(screen_pos)
	var to := from + camera.project_ray_normal(screen_pos) * Config.RAY_LENGTH

	# Nur den Boden-Layer treffen (Klick auf Gebäude "fällt durch" auf die Straße) – und begehbare Original-Objekte
	# (LAYER_WALKABLE: Brücken, Rampen, Treppen mit eigenen Wegen). Ohne sie fiele ein Klick auf die Brücke auf
	# die Straße darunter. Gleise und alles andere tragen das Bit nicht und bleiben durchlässig.
	var query := PhysicsRayQueryParameters3D.create(from, to, Config.LAYER_GROUND | Config.LAYER_WALKABLE)
	var result := get_world_3d().direct_space_state.intersect_ray(query)
	if result.is_empty() or not navigation.is_ready():
		return

	# Auf den nächsten begehbaren Punkt des NavMesh einrasten. Der Strahl trifft nur den Boden – zeigt die Maus auf
	# ein aufgeschnittenes Obergeschoss, liegt das Ziel 3 bis 24 m höher auf dessen Navigation (sonst landete der
	# Klick auf dem Gehweg unter dem Haus, schräg versetzt um die Kameraneigung).
	# Auf einem Deck fragt ein Punkt 0,3 m ÜBER dem Treffer: Das Deck-Netz liegt leicht über der Oberfläche, und der
	# nächste Punkt soll auf dem Deck landen, nicht auf der Straße darunter.
	var probe: Vector3 = result["position"]
	var collider := result.get("collider") as CollisionObject3D
	if collider != null and (collider.collision_layer & Config.LAYER_WALKABLE) != 0:
		probe += Vector3.UP * 0.3
	var target := interiors.click_target(from, to, navigation.closest_point(probe))
	# Zeigt der Klick auf eine eingestürzte Brücke, rastet closest_point trotzdem auf ihre tote Region (Layer zählen
	# dort nicht) – click_fix nimmt dann den Boden darunter.
	target = navigation.click_fix(target)
	if squad.selected_agents().is_empty():
		return
	# BEFEHL (Multiplayer Stufe 0, 2026-11-17): Bis hier war alles Eingabe dieses Rechners (Uhr, Kamerastrahl, click_target mit dem
	# Aufschnitt, click_fix). Was der Klick bewirkt, steht jetzt in verbs_world (_on_click): die Präambel (order_serial, alle
	# Gänge abbrechen) und die Vorrangkette Bombe → Leiche → Kellereingang → Aufzug → Aufheben → Wagen → Verfolgen → Gehen/Rennen.
	# Der Befehl trägt die Auswahl als Agenten und alles Lokale aufgelöst: das Objekt unter der Maus, die Leiche und die Kiosktür
	# unter dem Zeiger, das Kamera-Auge (Gehäusetest der Kiosks), den Strahl, das Flugziel am Haus, Doppelklick und Strg.
	var hit: Vector3 = result["position"]
	var cmd := Command.make(Squads.LOCAL_PLAYER, Command.CLICK, squad.selected_agents(), hud.target_info.hovered())
	cmd.point = target
	cmd.hit = hit
	cmd.ray_from = from
	cmd.ray_dir = (to - from).normalized()
	cmd.point2 = _sky_aim(from, to, hit)
	if run:
		cmd.flags |= Command.F_RUN
	if Input.is_key_pressed(KEY_CTRL):
		cmd.flags |= Command.F_AMMO_ONLY   # STRG+KLICK auf eine Waffe: nur ihre Munition (weapon_drops.handle_click ammo_only)
	if hud.target_info.hovered_bomb():
		cmd.flags |= Command.F_HOVER_BOMB
	var eye := Vector3.INF
	if passages != null and is_instance_valid(passages) and passages.has_method("camera_eye"):
		eye = passages.camera_eye()
	cmd.arg = {"corpse": hud.target_info.hovered_corpse(), "entrance": hud.target_info.hovered_entrance(), "eye": eye}
	_click_feedback(cmd, Commands.execute(cmd))


## LOKALE RÜCKMELDUNG eines Klickbefehls (Multiplayer Stufe 0, 2026-11-17) nach dem Zweig, den verbs_world genommen hat – wie
## bisher am Ende jedes Zweigs in _handle_move_click: Lauf-Ton, Zielmarke, Etagentafel. Nur der lokale Spieler.
func _click_feedback(cmd, result: Dictionary) -> void:
	if not bool(result.get("ok", false)):
		return
	var hit: Vector3 = cmd.hit
	match String(result.get("branch", "")):
		"bomb", "corpse", "entrance", "vehicle":
			sfx.play(Config.SFX_GO_THERE)
		"lift":
			# Aufzug unter der Maus: Die Etagentafel geht auf statt eines Marschbefehls
			var lift: Dictionary = result.get("lift", {})
			elevator_control.open_for(lift.get("lead"), lift.get("info", {}))
		"pickup":
			if bool(result.get("walking_to", false)):
				sfx.play(Config.SFX_GO_THERE)   # bei vollem Inventar läuft niemand los: dann nur das Banner, kein Lauf-Ton
		"follow":
			sfx.play(Config.SFX_GO_THERE)
			var person: Node3D = result["person"]
			target_marker.show_at(person.global_position, squad.selection_can_run())   # Verfolgen läuft im Renntempo (Verletzte gehen)
		"run_kept":
			# Zweiter Klick eines Doppelklicks: nur das Tempo umgestellt – kein Zielsprung, kein zweiter Bestätigungston
			_show_walk_target(result["point"], hit, bool(result["upstairs"]), squad.selection_can_run())   # Verletzte: der Ring bleibt beim Gehen
		"move":
			sfx.play(Config.SFX_GO_THERE)
			_show_walk_target(result["point"], hit, bool(result["upstairs"]), cmd.has_flag(Command.F_RUN) and squad.selection_can_run())
	# Multiplayer Stufe 2 (2026-11-18): Beim Mitspieler bewegt der HOST die Agenten (Vorwärts-Modus) – die Laufweg-Linie (agent_paths
	# liest nav_agent) zeigt sofort zum Klickpunkt; walker.puppet_goal setzt nur das Anzeige-Ziel, keine Bewegung.
	if net_client:
		var branch := String(result.get("branch", ""))
		if branch == "move" or branch == "run_kept":
			var goal: Vector3 = result["point"]
			for agent: Variant in cmd.agents:
				if is_instance_valid(agent) and (agent as Object).has_method("puppet_goal"):
					agent.call("puppet_goal", goal)
			# PARTEIEN + GEFUEHL (E2) (2026-11-23), G1: Sofort-Quittung – Blick und Gangbild der eigenen Puppen bis zur ersten Probe des Hosts
			# (die Lage bleibt Host-Lage; replication_client.nudge)
			if net_replicator != null and is_instance_valid(net_replicator) and net_replicator.has_method("nudge"):
				net_replicator.call("nudge", cmd.agents, goal, branch == "run_kept" or cmd.has_flag(Command.F_RUN))
			_net_watch_marker(goal, cmd.agents)
		elif branch == "follow":
			_net_marker_seq += 1   # die Marke steht jetzt beim Verfolgten: die Wache des letzten Laufziels endet


## Multiplayer Stufe 2: Beim Mitspieler kommt squad.order_completed nie (die Agenten laufen beim Host, lokal ist niemand „angekommen“) –
## die Zielmarke ginge nie aus. Hier geht sie aus, sobald jeder Lebende zu Fuß der Gruppe waagerecht höchstens NET_MARKER_REACH vom
## Ziel steht (Kolonnenplätze liegen um den Klickpunkt), spätestens nach NET_MARKER_MAX_MS. Ein neuer Klick löst die Wache ab.
## Viertelsekunden-Takt über SceneTreeTimer – nur im Mehrspieler, kein Code je Bild.
const NET_MARKER_REACH := 3.5
const NET_MARKER_MAX_MS := 90000
var _net_marker_seq := 0


func _net_watch_marker(goal: Vector3, agents: Array) -> void:
	_net_marker_seq += 1
	var seq := _net_marker_seq
	var until := Time.get_ticks_msec() + NET_MARKER_MAX_MS
	while is_inside_tree() and Time.get_ticks_msec() < until:
		await get_tree().create_timer(0.25).timeout
		if seq != _net_marker_seq or not is_inside_tree():
			return
		var done := true
		for agent: Variant in agents:
			if not is_instance_valid(agent) or not agent.is_alive() or agent.in_vehicle != null:
				continue
			var at: Vector3 = (agent as Node3D).global_position
			if Vector2(at.x - goal.x, at.z - goal.z).length() > NET_MARKER_REACH:
				done = false
				break
		if done:
			break
	if seq == _net_marker_seq and target_marker != null and is_instance_valid(target_marker):
		target_marker.visible = false


## Zielmarkierung eines Bodenklicks: Gehen = ein Ring, Rennen = zusätzlich der innere (target_marker.gd).
func _show_walk_target(target: Vector3, hit: Vector3, upstairs: bool, run: bool) -> void:
	if upstairs:
		target_marker.show_at(target - Vector3(0.0, interiors.NAV_Y, 0.0), run)
	else:
		target_marker.show_at(Vector3(target.x, hit.y, target.z), run)


## Steht dieser Agent auf dem Dach, auf dem der Flugwagen hovered gelandet ist (sky_cars.roof_of)? Dann darf der
## Klick ein Einsteigen werden – vehicle_control._can_walk_to prüft es beim Losschicken noch einmal.
func _on_roof_of(agent, hovered) -> bool:
	if sky_cars == null or not (hovered is Object) or hovered is Node3D:
		return false
	var flyer = hovered.get("flyer")
	if not (flyer is bool) or not flyer:
		return false
	var roof: Dictionary = sky_cars.roof_of(hovered)
	return not roof.is_empty() and interiors.building_of(agent) == roof["entry"] \
		and interiors.floor_of(agent) == int(roof["level"])


## FLUGZIEL AM HAUS: Der Klickstrahl trifft nur den Boden (siehe _handle_move_click) – zeigt die Maus auf ein
## Hochhaus, liegt dieser Punkt weit hinter dem Haus auf der Straße. Für einen Flugwagen zählt, WAS angeklickt
## wurde: Trifft derselbe Strahl vorher ein Gebäude (Dach oder Fassade), ist dessen Trefferpunkt das Flugziel.
## Nur so landet er beim Aussteigen auf dem Dach, das man angeklickt hat (sky_cars: Landeplatzwahl am Klickziel).
## INF, wenn niemand aus der Auswahl in einem Flugwagen sitzt oder der Strahl kein Haus trifft – ein Treffer
## weniger als eine Etage über dem Boden ist Poller, Kiste oder Pfeilerfuß, kein Haus.
func _sky_aim(from: Vector3, to: Vector3, ground_hit: Vector3) -> Vector3:
	var flying := false
	for agent in squad.selected_agents():
		if agent.in_vehicle != null and bool(agent.in_vehicle.flyer):
			flying = true
			break
	if not flying:
		return Vector3.INF
	var query := PhysicsRayQueryParameters3D.create(from, to, Config.LAYER_BUILDINGS)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return Vector3.INF
	var at: Vector3 = hit["position"]
	if at.y < ground_hit.y + Config.FLOOR_HEIGHT:
		return Vector3.INF
	return at


## Multiplayer Stufe 3b (2026-11-18): PowerGrid.instance() (statisch, power_grid.gd ohne class_name) oder null – nur im Mehrspieler
func _net_power_grid() -> Object:
	if not ResourceLoader.exists(NET_POWER_GRID_PATH):
		return null
	var sc := load(NET_POWER_GRID_PATH) as Script
	if sc == null:
		return null
	for m: Dictionary in sc.get_script_method_list():
		if str(m.get("name", "")) == "instance":
			var g: Variant = sc.call("instance")
			return g as Object if g is Object and is_instance_valid(g) else null
	return null
