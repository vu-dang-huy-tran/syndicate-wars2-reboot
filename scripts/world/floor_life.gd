extends Node
## floor_life.gd – Leben in den Obergeschossen.
##
## Die Hochhäuser sind begehbar, eingerichtet – und waren menschenleer. Wer aus dem Aufzug stieg, stand in
## einer möblierten Wohnung, in der nie jemand wohnte, und es gab dort auch nichts zu holen.
##
## BEWOHNT WIRD BEIM BETRETEN DES HAUSES, nicht erst beim Betreten der Etage. Das ist der Unterschied
## zwischen „die Wohnung ist bewohnt“ und „die Wohnung wird bewohnt, sobald ich hinsehe“: Mit der
## Röntgen- und der Infrarot-Ansicht schaut man durch die Decke, und ein Haus, dessen Bewohner erst beim
## Aussteigen aus dem Aufzug entstehen, ist dort oben leer. Wer ein Hochhaus betritt, löst deshalb die
## ganze Säule aus – aber ETAGE FÜR ETAGE über BUILD_TICK verteilt, denn eine Etage zu bauen heißt
## interior_kit.build() plus einen Neuaufbau der Kollision, und acht davon in einem Frame sind ein
## sichtbarer Hakler.
##
## BEIM VERLASSEN ZIEHEN SIE WIEDER AUS. Sobald der letzte Agent das Haus verlässt, werden die Bewohner
## aus der Welt genommen (crowd.remove_person – derselbe Weg, den faction_squads für ruhende Wachen und
## lookouts für abgeräumte Posten nimmt). Sie schlafen NICHT nur: Eine schlafende Figur würde vom
## activity_manager sofort wieder geweckt, sobald die Kamera in der Nähe steht, und dann liefe das ganze
## Haus weiter mit. Weg ist weg, und weg kostet nichts.
## Zurück kommen sie beim nächsten Betreten – dieselben Leute, denn der Würfel hängt am Ort. NUR wenn dort
## jemand GESTORBEN ist, bleibt die Wohnung leer: Die Leiche liegt ja noch da, und ein Toter, der beim
## zweiten Besuch wieder herumsteht, wäre die schlechteste Art von Wiederkehr.
##
## ZWEI TAKTE JE ETAGE. Erst wird sie gebaut, im Takt darauf bezogen: Die Navigation einer frischen Etage
## ist im selben Frame noch nicht beim Navigationsserver angekommen, floor_points() liefert dann eine leere
## Liste (gemessen). Vor dem Betreten des Hauses kostet das Haus weiterhin keine einzige Figur.
##
## DER WÜRFEL HÄNGT AM ORT, nicht am Stadt-RNG. Seed ist dieselbe Rechnung, mit der die Etage selbst gebaut
## wird (Gebäudeposition mal 10, Etagennummer): Dieselbe Wohnung ist bei jedem Start dieselbe Wohnung – mit
## denselben Bewohnern und demselben Fund im Schrank –, und die Zufallsfolge des Stadtaufbaus bleibt
## unberührt (ein einziger zusätzlicher Zug daraus verschöbe jedes Haus).
##
## BEWOHNER stehen und schlendern, sie laufen nicht durchs Haus: Sie bekommen ihren Stammplatz (home) auf
## der Etage, und building_interiors.watch_extra schaltet ihre Navigation auf die Karte DIESER Etage um –
## ohne das liefen sie gegen die Fassade, weil die Stadtkarte dort oben kein einziges Polygon hat.
##
## GEFUNDEN wird nur Leichtes: eine Uzi im Schrank, ein Medikit, eine Gasgranate. Das schwere Gerät steht
## in den Zentralen (weapon_drops.CACHES) und soll dort auch bleiben – ein Raketenwerfer im dritten Stock
## eines Wohnhauses wäre kein Fund, sondern ein Witz.
##
## WO EIN AGENT STEHT, WIRD GELAUFEN. Die 0–2 Stehenden je Etage reichen für eine Wohnung, nicht für eine
## Büroetage von 53 x 53 m (2.800 m²) – die las sich als verlassen. Auf der Etage, auf der ein Agent steht,
## kommt deshalb das Gewimmel aus floor_crowd.gd dazu: Leute nach Fläche und Nutzung, die quer über die
## Etage laufen. Das gilt auch im ERDGESCHOSS öffentlicher Häuser (Kundschaft im Laden, Gäste in der Bar);
## GROUND_FLOOR unten meint nur die Stehenden und die Fundstücke dieses Skripts. Alle übrigen Etagen des
## Hauses behalten allein die billigen Stehenden – jede wache Figur kostet gemessen rund 0,26 ms je Frame.
## Die Stehenden zählen in die Kopfzahl ihrer Etage mit (resident_count), damit die Decke von 14 für die
## Etage gilt und nicht je Skript.
##
## VORSCHAU (Wunsch 2026-10-04: „jedes Gebäude in meiner Range als Wire, sobald ich mit der Maus drüber fahre – ich will Leute aus
## anderen Etagen rausschießen können“, „mit jeder Waffe“): Zeigt ein Spieler mit gezogener Waffe auf ein Haus, in dem noch nie
## jemand war, stünde im Gitter nichts. Ruht die Maus PEEK_DWELL lang darauf, bezieht peek() die Etagen, die der Mausstrahl durchquert
## (building_interiors.hover_levels) – derselbe Würfel wie beim Betreten, also DIESELBEN Leute, die später auch ein Agent dort fände.
## Anders als beim Betreten schneidet das Haus dabei nicht auf (Meta "peek", building_interiors._physics_process): Es bleibt Gitter,
## und alle Etagen zeigen ihre Leute. Fährt die Maus fort, ziehen sie nach PEEK_GRACE wieder aus (release_empty) – wer starb, bleibt
## tot, wer lebend hinausgestoßen wurde, geht als Passant seiner Wege (_release_to_street). Betritt ein Agent das Haus, werden die
## Vorschau-Leute zu ganz gewöhnlichen Bewohnern (_adopt). Gebaute Etagen werden nie freigegeben, darum deckelt PEEK_FLOOR_BUDGET,
## wie viele Vorschauen insgesamt bauen dürfen.
##
## LABORPERSONAL DER CYBER LABS (Nutzer 2026-10-12: „Um etwas einzubauen braucht man Wissenschaftler im Gebäude“, Regeln in
## cyber_labs.gd): Das ERDGESCHOSS bleibt sonst ohne Stehende (GROUND_FLOOR) – im Labor stehen dort fest
## CyberLabs.lab_staff_count Wissenschaftler (1..3, aus der Gebäudekennung) an ihren Arbeitsplätzen (freie Stehpunkte vor einem
## Möbel, eigener Würfel STAFF_SEED_OFFSET), controlled wie jeder Stehende: Sie bleiben im Haus, können aber in Panik geraten,
## fliehen, sterben und bekehrt werden. Sie ziehen ein, sobald ein Agent das Labor betritt (vorn in der Warteschlange: Das
## Erdgeschoss ist da schon gebaut, seine Stehpunkte brauchen den Navigationsserver nicht), mit der Vorschau (Maus auf dem
## Labor) und über resident_count, wenn das Gewimmel des Erdgeschosses nach ihnen fragt – sie zählen in dessen Kopfzahl.
## Beim Verlassen ziehen sie aus wie Bewohner. ANDERS als eine Wohnung zählt hier JEDE PERSON für sich (_staff_gone, wie
## floor_crowd._gone): Wer starb, bekehrt mitging oder lebend hinausgestoßen wurde, kommt nie wieder – die Kollegen beim
## nächsten Besuch schon. Sonst wäre ein Labor nach einem einzigen Toten (oder einem mitgenommenen Wissenschaftler) für immer
## leer, und das Mitbringen von Bekehrten (Nutzerwunsch) hieße, das eine Labor zu plündern, um das andere zu füllen.
##
## WÄNDE (Nutzer 2026-10-12: „Wissenschaftler stehen nur rum oder laufen die ganze Zeit gegen Wände“, gemessen im Testlabor):
## Das Personal bekam nie ein Laufziel, und der Kartenwechsel beim Anmelden schickte es zum Vorgabeziel (0, 0, 0) – gegen die
## Wand oder zur Tür hinaus (Ursache und Halt in building_interiors.watch_resident). Hier steht jeder zusätzlich mit einem
## Halt an seinem Arbeitsplatz; die Arbeit am Platz und das OP-Team am Rohr macht surgery_crew.gd (aus _process).
## RUHE BEI BEWAFFNETER KUNDSCHAFT (gleicher Wunsch): Laborpersonal und Rekruten sind „ruhige Figuren“ (pedestrian.panic_filter,
## flee_goal): Eine gezogene Waffe oder ein rennender bewaffneter Trupp erschreckt sie nicht – im Cyber Lab sind die Kunden
## bewaffnet –, nur GEWALT in der Nähe (_violence: Schüsse, Explosionen, Treffer, Tote, Einstürze aus den Signalen von combat
## und destruction). Fliehen sie, dann über die Etagenkarte zur Tür, die am weitesten von der Gefahr liegt, und hinaus – steht
## die Gefahr in der Tür, in den Raum, der am weitesten weg liegt. Ist die Panik vorbei, gehen sie zurück an ihren Platz
## (Meta FLED_META; wer gerade draußen ist, wird bis dahin nicht zum Passanten, _release_outside).
## REKRUTEN (Nutzer 2026-10-12: „Bringe ich Wissenschaftler, die ich mit dem Persuadertron entführt habe, ins Labor, BLEIBEN
## sie dort“): Ein bekehrter Wissenschaftler, der mit seinem Agenten ins Erdgeschoss eines Cyber Labs KOMMT (von draußen –
## wer im Labor selbst bekehrt wird, geht mit), verlässt das Gefolge (followers.hand_over), legt eine getragene Waffe ab, bekommt
## einen freien Arbeitsplatz (dieselbe Platzwahl wie das Personal) und gehört ab da zum Labor: zählt bei scientists_in, bleibt,
## wenn die Agenten gehen, und steht beim nächsten Besuch wieder da. Anders als das Personal wird er dabei nicht neu gebaut
## (sein Aussehen kommt aus keinem Würfel), sondern GEPARKT: unsichtbar, ohne Kollision und Physik, aus den Listen der Stadt
## (_park_recruit) – und beim nächsten Einzug des Personals wieder hingestellt. Wer stirbt, ist weg; wer wieder bekehrt wird,
## geht mit. Rekruten aus einer Mission halten dauerhaft das Merkmal "inspecting" (LAB_HOLD_META): Sonst holte mission_runner
## die freigegebene Figur zurück zu ihrem alten Posten (_drive_units fragt nur _busy).
##
## PAUSEN (Nutzer 2026-10-13: „Wissenschaftler müssen gehen aus dem Lab und essen in der Noodle Bar und kehren wieder ins Labor“
## und „Jeder macht mal zyklisch 'ne Pause. Außer meine Agents.“): Personal, Rekruten und Bewohner melden sich bei breaks.gd an
## (über break_roles.gd, _register_break). Wann und wohin entscheidet breaks.gd; hier steht, wann sie NICHT gehen (OP im Labor,
## Vorschau, nicht am Platz) und dass niemand in der Pause verloren geht: Wer gerade beim Essen ist, steht DRAUSSEN – und
## draußen hieß bisher „lebend hinausgestoßen“ (_release_outside, _move_out: zum Passanten, Platz für immer leer). Ein
## Wissenschaftler auf dem Weg zur Noodle Bar war damit für sein Labor verloren. Jetzt bleibt er in der Pause beim Haus; ziehen
## die Agenten aus, während er weg ist, wird er ein PAUSENGÄNGER (_leavers): Er isst zu Ende und verschwindet erst, wenn ihn
## niemand mehr sieht oder wenn er durch seine eigene Haustür zurückkommt (_tend_leavers) – nie vor der Kamera auf der Straße.
## Betritt ein Agent das Labor wieder, solange er noch isst, ist er wieder Personal (kein Doppelgänger, _populate_staff).
## ABGEBROCHENE PAUSE (gemessen 2026-10-13: eine Schießerei an der Straße, der Wissenschaftler floh auf halbem Weg zur Noodle Bar):
## breaks.gd gibt ihn dort zurück, wo er gerade steht – draußen. Er geht dann selbst nach Hause (bring_back, _tend_returns): ins
## Erdgeschoss zu Fuß, in ein Obergeschoss bis zur Haustür und von dort hinauf, wenn ihn keiner sieht; so lange gilt er nicht als
## hinausgestoßen.
## VERSIEGELTE HÄUSER (Etappe 4, 2026-10-20, Nutzer: „Gebäudeeingänge entfernen, sodass manche Gebäude nur durch Tunnel zu
## erreichen sind“): Hat ein Haus keine offene Straßentür (building_interiors.all_sealed, _shut), geht von hier aus niemand zu einer
## Tür. Die Flucht des Laborpersonals führt dann in den fernsten Raum statt hinaus, wer draußen zurück nach Hause will, wird
## ungesehen an seinen Platz gesetzt (kein Gang gegen die Wand), Pausengänger verschwinden, sobald sie keiner sieht. Dass Bewohner
## eines solchen Hauses gar nicht erst hinausgehen, entscheidet breaks.gd (Pause am Platz). Teilweise versiegelte Häuser brauchen
## nichts: building_interiors führt in door_normal/extra_doors dann nur noch offene Türen.

const Config = preload("res://scripts/config.gd")
const Probe = preload("res://scripts/util/perf_probe.gd")   # Stoppuhr der Messläufe (SW2_AI_PROF=1), sonst stumm
const FloorCrowd = preload("res://scripts/world/floor_crowd.gd")
const CyberLabs = preload("res://scripts/world/cyber_labs.gd")
const SurgeryCrew = preload("res://scripts/world/surgery_crew.gd")
const MeshFactory = preload("res://scripts/util/mesh_factory.gd")
const WeaponDrops = preload("res://scripts/combat/weapon_drops.gd")
const BreakRoles = preload("res://scripts/characters/break_roles.gd")
## EIGENES HQ (Nutzer 2026-10-25, player_hq.gd): Ein HQ wird nie wieder bezogen – seine Eigentümer sind tot oder bekehrt, es gehört
## dem Spieler. Und die Eigentümer-Zählung fürs Gründen kommt von hier (owners_of, populate_all).
const PlayerHq = preload("res://scripts/world/player_hq.gd")
## Multiplayer Stufe 0 (2026-11-17): Agenten aller Trupps (Squads.all_agents – ein Trupp: wie squad.agents); „sieht ihn jemand“
## (_near_view) auch nah an einem Zusatz-Pivot.
const Squads = preload("res://scripts/net/squads.gd")
const Views = preload("res://scripts/net/views.gd")

const SEED_OFFSET := 5519          # eigener Würfel; die Stadt würfelt weiter wie bisher
const SPOT_SEED_OFFSET := 5531     # eigener Würfel für die Stammplätze (_resident_points)
const RESIDENT_CHANCE := 0.55      # so oft wohnt überhaupt jemand auf einer Etage
const SECOND_RESIDENT := 0.35      # ... und so oft sind es zwei
const DOCTOR_SHARE := 0.18         # ein Teil der Bewohner sind Wissenschaftler (weißer Kittel)
## AUCH BEWOHNER GEHÖREN FRAKTIONEN AN: In einem Wohnsilo im Slum wohnen Unguided, im Regierungsviertel
## Polizisten, im Finanzviertel Agenten eines fremden Syndikats. Gewichte und Waffen kommen aus floor_crowd
## (dieselbe Tabelle für Laufkundschaft und Bewohner), der Anteil ist kleiner – wer WOHNT, ist meistens Zivilist.
const FACTION_SHARE := 0.22
const FACTION_HEALTH := 80.0
const RESIDENT_HEALTH := 40.0
const HOME_RADIUS := 2.5           # so weit schlendert ein Bewohner um seinen Platz
## So oft ist auf einer Etage überhaupt eine Waffe – ob bewohnt oder nicht.
const WEAPON_CHANCE := 0.26
## Und so oft davon trägt der Bewohner sie am Mann, statt sie liegen zu lassen. Er zieht sie nie (Zivilisten
## kämpfen nicht, npc_combat kennt sie ohne Fraktion gar nicht als Kämpfer) – aber er lässt sie fallen,
## wenn er stirbt. Wer eine Wohnung ausräumen will, muss dann eben den Bewohner fragen.
const CARRIED_SHARE := 0.5
const GROUND_FLOOR := false        # im Erdgeschoss nicht: dort sind Läden, und die Tür steht offen
const BUILD_TICK := 0.25           # so oft wird eine weitere Etage vorbereitet (Last verteilen)
## GROSSE TÜRME (seit 2026-09-27 ist jede Etage begehbar, bis 22): Beim Betreten wird die Säule nur bis
## ENTRY_FLOORS bewohnt – das ist genau die ganze Säule der früheren 8-Etagen-Häuser, dort ändert sich nichts.
## Darüber entstehen die Etagen erst, wenn ein Agent in ihre Nähe fährt: NEAR_FLOORS über und unter ihm. Sonst
## baute ein 22-Etagen-Turm beim Betreten 21 Etagen samt Kollision und weckte bis zu 40 Bewohner
## (je rund 0,26 ms) – für Etagen, die man nie sieht (Röntgen und Infrarot schauen nur durch die Nachbardecken).
const ENTRY_FLOORS := 7
const NEAR_FLOORS := 3
## VORSCHAU (siehe Kopf): so lange muss die Maus auf dem Haus ruhen (Überstreichen kostet nichts – und die Überblendung des Gitters,
## building_interiors.WIRE_FADE_IN, läuft in dieser Zeit ruckelfrei zu Ende: Eine Etage zu bauen kostet 6–28 ms), so oft kommt eine
## Etage der Vorschau dran (schneller als BUILD_TICK: Der Spieler wartet darauf), so lange bleiben die Leute nach dem Wegfahren, so viele
## Etagen je Haus dürfen Vorschauen beziehen und so viele Etagen dürfen Vorschauen im ganzen Spiel bauen.
const PEEK_DWELL := 0.55
const PEEK_TICK := 0.12
const PEEK_GRACE := 6.0
const PEEK_MAX_LEVELS := 12
const PEEK_FLOOR_BUDGET := 320
## So viele Häuser halten gleichzeitig ihre Vorschau-Leute (je Haus bis zu 5 Etagen zu je ~0,7 Bewohnern): Wer weiter streift, lässt das
## älteste Haus sofort ausziehen. Ohne die Grenze hielte ein Streifzug der Maus über zehn Häuser dreißig Wachen zugleich.
const PEEK_MAX_HOUSES := 3
## LABORPERSONAL (siehe Kopf): eigener Würfel für Arbeitsplätze und Aussehen, und wie weit ein Wissenschaftler um seinen
## Platz steht (wirkt erst, wenn ihn niemand mehr führt – controlled hält ihn ohnehin am Platz).
const STAFF_SEED_OFFSET := 5537
const STAFF_RADIUS := 1.0
## So weit stehen zwei Arbeitsplätze mindestens auseinander (Schulterbreite plus Luft – ineinander stehende Kittel, gemessen)
const STAFF_SPACING := 0.9
## Was sich in einer Wohnung findet. Nichts davon entscheidet ein Gefecht – es ist Nachschub, kein Arsenal.
const FINDS := ["uzi", "uzi", "medikit", "knockout_gas", "razor_wire", "persuadertron", "high_explosive"]
## FREIES SPIEL (Nutzer 2026-10-19: „verstecke auch leichte Waffen in den Etagen von Häusern“): Dort beginnt der Trupp nur mit
## dem Messer (MD-9), und das schwere Gerät liegt IN den Zentralen (weapon_drops.CACHES). Leichte Waffen liegen deshalb öfter in
## den Wohnungen als in einer Mission (deren Trupp kommt ausgerüstet), und seltener trägt sie der Bewohner am Mann – ein Versteck
## soll man finden, nicht erst jemandem abnehmen. Die Liste ist schwerer auf Schusswaffen gewichtet (Uzi). main.gd setzt
## free_roam nach setup(), vor dem ersten Betreten. Seit 2026-10-19 auch ab und zu eine Remote Explosive (Nutzer: „verteil die
## Waffe auch in Free Roam“) – einmal in der Liste, also seltener als HE; mehrere davon gibt es im Punk-Versteck (weapon_drops.CACHES).
const FREE_WEAPON_CHANCE := 0.5
const FREE_CARRIED_SHARE := 0.25
const FREE_FINDS := ["uzi", "uzi", "uzi", "uzi", "knockout_gas", "psycho_gas", "high_explosive", "high_explosive", "medikit",
	"razor_wire", "persuadertron", "remote_explosive"]
## RUHE (siehe Kopf): so lange und so weit zählt eine Gewalttat (combat.PANIC_RADIUS ist 16 m; gemeldet wird am Ort des
## Schützen bzw. Opfers, darum etwas weiter)
const CALM_MEMORY_MS := 2000
const CALM_RANGE := 20.0
const VIOLENCE_MAX := 48
## Flucht: so weit hinter die Tür, und so nah an der Gefahr gilt eine Tür als versperrt
const FLEE_OUT := 6.0
const FLEE_DOOR_SAFE := 3.5
## Merkmale an Personal und Rekruten (surgery_crew.gd liest sie mit)
const FACE_META := "lab_face"            # Blickpunkt am Arbeitsplatz (Möbel), INF = keiner
const FLED_META := "lab_fled"            # ist vor Gewalt geflohen und geht danach zurück an den Platz
const RECRUIT_META := "lab_staff_recruit"
const PARKED_META := "lab_parked"
const LAB_HOLD_META := "lab_mission_hold"   # "inspecting" stammt vom Labor (Rekrut aus einer Mission, siehe Kopf)
const MISSION_HOLD_META := "inspecting"
## Bewohner: Kennung des Hauses, dem er gehört (target_info zeigt „Owner BLDG 3F9A“, player_hq zählt ihn als Eigentümer)
const OWNER_META := "owner_of"
## REKRUTEN (siehe Kopf): so oft wird nach Gefolgsleuten im Labor gesehen; Meldung
const RECRUIT_TICK_MS := 500
const JOIN_TEXT := "SCIENTIST JOINED CYBER LAB · BLDG %s · %d SCIENTISTS"
const JOIN_COLOR := Color(0.45, 1.0, 0.8)
## PAUSEN (siehe Kopf): so viel einer Gruppe darf gleichzeitig weg sein (aufgerundet – im Labor die Hälfte, auf einer Etage ein
## Drittel), so weit vom Platz darf er beim Losgehen höchstens stehen, und die Pausengänger eines geräumten Hauses: so weit weg
## von Kamera und Agenten verschwindet er, so nah an seiner Tür geht er hinein (nachdem er mindestens LEAVER_AWAY weg war), und
## so lange darf der Weg zur Tür nach einer abgebrochenen Pause dauern.
const LAB_BREAK_SHARE := 0.5
const FLOOR_BREAK_SHARE := 1.0 / 3.0
const BREAK_FROM_HOME := 1.2
const LEAVER_GONE := 45.0
const LEAVER_DOOR := 1.3
const LEAVER_AWAY := 3.0
const LEAVER_TIMEOUT_MS := 40000
const LEAVER_STAFF_RECRUIT := -3   # Platzkennung eines Pausengängers: >= 0 Personal, -1 Bewohner, -2 Gewimmel, -3 Rekrut
const RETURN_TIMEOUT_MS := 240000  # Rückweg nach einer abgebrochenen Pause: so lange darf er dauern (250 m Fußweg und Panik)
const RETURN_REPATH_MS := 4000

var _interiors
var _squad
var _crowd
var _weapon_drops
var _navigation
var _done := {}    # schon bezogene Wohnungen: Gebäude + Etage
var _queue: Array = []   # [entry, level, gebaut?] – Etagen, die noch drankommen
var _peek_queue: Array = []   # dasselbe für die Vorschau (kommt vor _queue dran, schneller getaktet)
var _peeked := {}        # Körper-ID -> Ablaufzeit (msec): Häuser unter der Maus, deren Leute bleiben dürfen
var _peek_levels := {}   # Körper-ID -> {Etage: true}: so viele Etagen hat die Vorschau dort schon angefasst
var _peek_hover = null   # das Haus, auf dem die Maus gerade ruht (building_interiors.hover_entry)
var _peek_start := 0     # seit wann (msec)
var _peek_built := 0     # Etagen, die Vorschauen gebaut haben (Deckel PEEK_FLOOR_BUDGET)
var _survivor_check := 0 # wann zuletzt nach Hinausgestoßenen gesehen wurde (msec)
var _dropped := {}       # Wohnungsschlüssel -> true: das Fundstück dieser Etage wurde schon einmal abgelegt (kein Nachschub bei jedem Blick)
var _residents := {}     # Wohnungsschlüssel -> Array der Bewohner (zum Ausziehen beim Verlassen)
var _spent := {}         # dort ist jemand gestorben: Die Wohnung bleibt für immer leer
## Wie viele Stehende der Würfel einer Etage zugeteilt hat – bleibt über Aus- und Wiedereinzug stehen (und
## auch, wenn dort jemand starb): floor_crowd zieht die Zahl von seiner Kopfzahl ab, und die soll bei jedem
## Besuch dieselbe sein.
var _rolled := {}
## LABORPERSONAL (siehe Kopf): Wohnungsschlüssel des Erdgeschosses -> {Personennummer: Figur} der gerade Anwesenden, und
## -> {Personennummer: true} für die, die nie wiederkommen. Die Nummer bleibt auch dann lesbar, wenn die Figur schon
## freigegeben ist (Molecular Dissolver) – darum ein Wörterbuch je Nummer statt der Meta an der Figur.
var _staff_slots := {}
var _staff_gone := {}
## REKRUTEN (siehe Kopf): Wohnungsschlüssel des Labor-Erdgeschosses -> Array der Rekruten (im Labor oder geparkt)
var _recruits := {}
## PAUSENGÄNGER (siehe Kopf): Figur -> {"key", "slot", "house", "far", "sent"} – ihr Haus ist geräumt, sie sind noch beim Essen
var _leavers := {}
## RÜCKWEG nach einer abgebrochenen Pause (siehe Kopf): Figur -> {"entry", "level", "home", "since", "asked"}
var _returning := {}
## Gefolgsmann -> Instanz-ID des Hauses, in dem er beim letzten Blick stand (0 = draußen): Beitritt nur beim HINEINKOMMEN
var _follower_seen := {}
var _recruit_check := 0
## RUHE (siehe Kopf): [Ort, Zeitpunkt (msec), Reichweite] der letzten Gewalttaten
var _violence: Array = []
var _tick := 0.0
## Das Gewimmel auf den Etagen, auf denen ein Agent steht (floor_crowd.gd).
var crowd_life: FloorCrowd
## OP-Team am Rohr und Arbeit am Platz in den Cyber Labs (surgery_crew.gd)
var crew: SurgeryCrew
## Freies Spiel (siehe FREE_FINDS): mehr leichte Waffen in den Wohnungen
var free_roam := false
## Versus 0.9 (E1) (2026-11-22), A14: keine Etagenfunde (main setzt es im Versus, beide Rollen). Die Würfe bleiben dieselben (gleiche
## Zufallsfolge je Etage), nur liegt dann nichts herum und kein Bewohner trägt eine Waffe.
var no_finds := false


func _init() -> void:
	name = "FloorLife"


## weapon_drops darf fehlen (dann liegt nichts herum), crowd nicht.
func setup(interiors, crowd, weapon_drops, navigation, squad) -> void:
	_interiors = interiors
	_crowd = crowd
	_squad = squad
	_weapon_drops = weapon_drops
	_navigation = navigation
	interiors.door_passed.connect(_on_door_passed)
	interiors.floor_changed.connect(_on_floor_changed)
	crowd_life = FloorCrowd.new()
	add_child(crowd_life)
	crowd_life.setup(interiors, crowd, squad, self)
	crew = SurgeryCrew.new()
	crew.setup(interiors, squad, self)
	_listen_for_violence()


## Ein Agent hat ein Haus betreten: die ganze Säule vormerken. Ab jetzt steht in jeder Etage, was dort
## steht – auch in denen, die man nur durch die Decke sieht.
func _on_door_passed(agent: Node3D, entered: bool) -> void:
	if not agent.has_method("set_disguised"):
		return
	crowd_life.poke()  # gleich nachsehen, nicht erst im nächsten Viertelsekunden-Takt
	if not entered:
		_check_empty()
		return
	var entry = _interiors.building_of(agent)
	_adopt(entry)
	_queue_staff(entry)
	if entry == null or entry.floor_count < 2:
		return
	_queue_floors(entry, 1, mini(entry.floor_count - 1, ENTRY_FLOORS))


## Cyber Lab betreten: das Laborpersonal im Erdgeschoss VORN einreihen (siehe Kopf) – ein Agent, der zum Aufrüsten kommt,
## soll nicht erst auf die Obergeschosse warten. Doppelt eingereiht schadet nicht (_process prüft _done).
func _queue_staff(entry) -> void:
	if entry == null or not _has_staff(entry) or _done.has(_key(entry, 0)):
		return
	# Steht das Erdgeschoss schon (der Regelfall beim Betreten), gleich als "gebaut" einreihen – sonst kostete der leere
	# Bauschritt einen ganzen BUILD_TICK, bis das Personal dasteht. (Review 2026-10-12)
	_queue.push_front([entry, 0, entry.floors.has(0)])


## Hat dieses Haus Laborpersonal im Erdgeschoss (Cyber Lab, siehe Kopf)?
static func _has_staff(entry) -> bool:
	return CyberLabs.lab_staff_count(entry) > 0


## EIGENES HQ (player_hq.gd): ALLE Obergeschosse dieses Hauses beziehen (auch über ENTRY_FLOORS) – erst dann steht fest, wer dort
## wohnt. Das HQ-Fenster ruft es, solange ein Agent im Haus steht und das Fenster offen ist.
func populate_all(entry) -> void:
	if entry == null or not is_instance_valid(entry.body):
		return
	_queue_staff(entry)   # Cyber Lab: das Personal zählt mit
	if entry.floor_count < 2:
		return
	for level in range(1, entry.floor_count):
		var key := _key(entry, level)
		if not _done.has(key) and not _spent.has(key) and not _is_queued(entry, level):
			_queue.append([entry, level, false])


## Die Bewohner dieses Hauses als Liste für das HQ-Fenster und die Markierungen (Nutzer 2026-10-25: „zeig mir wer die besitzer
## sind“): [{"person", "level"}] – auch Tote und Bekehrte, solange die Wohnung bezogen ist (dann zeigt das Fenster sie als erledigt).
func owner_list(entry) -> Array:
	var out: Array = []
	if entry == null or not is_instance_valid(entry.body):
		return out
	for level in range(1, entry.floor_count):
		for person in _residents.get(_key(entry, level), []):
			if is_instance_valid(person):
				out.append({"person": person, "level": level})
	# Laborpersonal eines Cyber Labs gehört dazu (Rekruten nicht – die hat der Spieler mitgebracht)
	var staff: Variant = _staff_slots.get(_key(entry, 0))
	if staff is Dictionary:
		for person in (staff as Dictionary).values():
			if is_instance_valid(person):
				out.append({"person": person, "level": 0})
	return out


## Die EIGENTÜMER dieses Hauses für player_hq.gd: {"left": lebende, nicht bekehrte Bewohner (auch die gerade in der Pause sind),
## "floors": [ihre Etagen], "checking": Obergeschosse, die noch nicht bezogen sind}. Wo jemand starb oder bekehrt mitging, ist die
## Wohnung ohnehin für immer leer (_spent).
func owners_of(entry) -> Dictionary:
	var out := {"left": 0, "floors": [], "checking": 0}
	if entry == null or not is_instance_valid(entry.body):
		return out
	var floors: Array = []
	for level in range(1, entry.floor_count):
		var key := _key(entry, level)
		if _spent.has(key):
			continue
		if not _done.has(key):
			out["checking"] = int(out["checking"]) + 1
			continue
		for person in _residents.get(key, []):
			if not is_instance_valid(person) or person.is_dead or person.persuaded_by != null:
				continue
			out["left"] = int(out["left"]) + 1
			if not floors.has(level):
				floors.append(level)
	# Laborpersonal (Cyber Lab): steht erst, wenn das Erdgeschoss bezogen ist
	if _has_staff(entry):
		var key0 := _key(entry, 0)
		if not _done.has(key0):
			out["checking"] = int(out["checking"]) + 1
		var staff: Variant = _staff_slots.get(key0)
		if staff is Dictionary:
			for person in (staff as Dictionary).values():
				if is_instance_valid(person) and not person.is_dead and person.persuaded_by == null:
					out["left"] = int(out["left"]) + 1
					if not floors.has(0):
						floors.append(0)
	out["floors"] = floors
	return out


## Etagen from..to (Obergeschosse, das Dach nie) zum Bauen und Bewohnen vormerken, soweit noch nicht geschehen
func _queue_floors(entry, from: int, to: int) -> void:
	for level in range(maxi(from, 1), mini(to, entry.floor_count - 1) + 1):
		if not _done.has(_key(entry, level)):
			_queue.append([entry, level, false])


## Ein Agent ist durch eine Tür nach draußen. Jedes Haus, in dem jetzt KEIN Agent mehr steht, wird geräumt.
## Gefragt wird über alle Agenten, nicht über den einen, der gerade hinausging: Zwei Agenten können sich im
## selben Haus aufhalten, und dann bleibt es bewohnt.
func _check_empty() -> void:
	var occupied := {}
	for agent in Squads.all_agents():   # Multiplayer Stufe 0: Agenten aller Trupps
		if not agent.is_alive():
			continue
		var entry = _interiors.building_of(agent)
		if entry != null:
			occupied[entry.body.get_instance_id()] = true
	release_empty(occupied)
	crowd_life.clear_except(occupied)


## Alle Häuser räumen, die NICHT in occupied stehen (Instanz-ID des Gebäudekörpers -> true). Öffentlich, weil
## floor_crowd dieselbe Frage im Takt stellt: Stirbt der letzte Agent IM Haus, kommt nie ein door_passed –
## die Bewohner blieben für immer, und weil sie das Haus als beobachtete Figuren offen halten, bliebe es auch
## für immer aufgeschnitten.
func release_empty(occupied: Dictionary) -> void:
	var now := Time.get_ticks_msec()
	var keys: Array = _residents.keys()
	for key: String in _recruits.keys():   # ein Labor mit Rekruten, dessen Personal (noch) nicht eingezogen ist
		if not _residents.has(key):
			keys.append(key)
	for key: String in keys:
		var house := int(key.split("_")[0])
		# auch ein Haus unter der Maus bleibt bewohnt (Vorschau, siehe Kopf), bis PEEK_GRACE nach dem Wegfahren verstrichen ist
		if occupied.has(house) or int(_peeked.get(house, 0)) > now:
			continue
		_move_out(key)


## Die Bewohner einer Wohnung verlassen die Welt. Stirbt dort jemand, bleibt die Wohnung für immer leer.
## Ebenso, wenn ein Bewohner BEKEHRT wurde (Persuadertron): Er gehört jetzt dem Spieler und bleibt in der Welt –
## sonst verschwände der Gefolgsmann spurlos, sobald der letzte Agent das Haus verlässt (er läuft ja meist
## gerade mit ihnen hinaus). Die Wohnung wird dabei wie nach einem Todesfall abgeschlossen: Zöge beim
## nächsten Besuch "derselbe" Bewohner wieder ein, stünde er doppelt in der Stadt – einmal zu Hause, einmal
## hinter dem Trupp.
func _move_out(key: String) -> void:
	_park_recruits(key)   # Rekruten eines Labors bleiben, nur außer Sicht (siehe Kopf)
	if _staff_slots.has(key):
		_move_out_staff(key)
		return
	if not _residents.has(key):
		return
	for person in _residents[key]:
		if not is_instance_valid(person):
			# Schon freigegeben – zu Staub zerfallen (Molecular Dissolver) oder weggeräumt: Das ist ein Todesfall,
			# die Wohnung bleibt leer. Sonst zöge beim nächsten Besuch derselbe Bewohner wieder ein.
			_spent[key] = true
			continue
		if person.is_dead:
			_spent[key] = true   # die Leiche bleibt liegen, und nachziehen soll hier niemand
			continue
		if person.persuaded_by != null:
			_spent[key] = true   # mit dem Trupp ausgezogen: nicht entfernen, nicht nachziehen
			continue
		if BreakRoles.on_break(person) or _returning.has(person):
			hold_leaver(person, key, -1, _house_of(key))   # in der Pause: isst zu Ende (siehe Kopf), die Wohnung bleibt bewohnbar
			continue
		if _interiors.building_of(person) == null:
			# Lebend aus dem Haus gestoßen (Repulsor Rifle) und draußen gelandet: Er verschwände sonst vor aller Augen auf der
			# Straße. Er wird zum gewöhnlichen Passanten; seine Wohnung bleibt wie nach einem Auszug mit dem Trupp leer.
			_release_to_street(person)
			_spent[key] = true
			continue
		_crowd.remove_person(person)
	_residents.erase(key)
	if not _spent.has(key):
		_done.erase(key)   # beim nächsten Betreten ziehen dieselben Leute wieder ein


## Das Laborpersonal verlässt die Welt – JE PERSON (siehe Kopf): Wer tot ist, zu Staub zerfiel, bekehrt mitging oder lebend
## draußen steht, kommt auf _staff_gone; die übrigen gehen und stehen beim nächsten Besuch wieder an ihren Plätzen.
func _move_out_staff(key: String) -> void:
	var slots: Dictionary = _staff_slots[key]
	for index: int in slots.keys():
		var person = slots[index]
		if not is_instance_valid(person) or person.is_dead or person.persuaded_by != null:
			_mark_staff_gone(key, index)   # die Leiche bleibt liegen, der Bekehrte bleibt beim Trupp
			continue
		if BreakRoles.on_break(person) or _returning.has(person):
			hold_leaver(person, key, index, _house_of(key))   # beim Essen: kommt wieder, der Platz bleibt (siehe Kopf)
			continue
		if _interiors.building_of(person) == null:
			_release_to_street(person)
			_mark_staff_gone(key, index)
			continue
		_crowd.remove_person(person)
	_staff_slots.erase(key)
	_residents.erase(key)
	_done.erase(key)


func _mark_staff_gone(key: String, index: int) -> void:
	if not _staff_gone.has(key):
		_staff_gone[key] = {}
	_staff_gone[key][index] = true


## Ein Bewohner ist für seine Wohnung verloren (lebend hinausgestoßen): Eine Wohnung bleibt dann leer (_spent), beim
## Laborpersonal nur dieser eine Platz (siehe Kopf).
func _lose(key: String, person) -> void:
	if _staff_slots.has(key) and person.has_meta("lab_staff"):
		var index := int(person.get_meta("lab_staff"))
		person.remove_meta("lab_staff")
		(_staff_slots[key] as Dictionary).erase(index)
		_mark_staff_gone(key, index)
		return
	_spent[key] = true


## Jemand ist auf einer Etage angekommen. Fängt die Fälle ab, die der Vormerkung entgehen (ein Agent, der
## über das Dach oder einen Nachbarturm kommt). Nur Agenten zählen – ein Fahndungstrupp, der ein Haus
## durchsucht, soll keine Wohnungen bevölkern.
func _on_floor_changed(walker: Node3D, entry, level: int) -> void:
	if not walker.has_method("set_disguised"):
		return
	crowd_life.poke()
	_adopt(entry)
	_populate(entry, level)
	# im hohen Turm die Nachbaretagen nachziehen (siehe NEAR_FLOORS)
	if entry != null and entry.floor_count - 1 > ENTRY_FLOORS:
		_queue_floors(entry, level - NEAR_FLOORS, level + NEAR_FLOORS)


## Eine Etage nach der anderen: erst bauen, im Takt darauf beziehen (siehe Kopf).
func _process(delta: float) -> void:
	var pt := Probe.start()
	_update_peek()
	pt = Probe.lap("floor_life", "peek", pt)
	_tend_labs(delta)
	if not _leavers.is_empty():
		_tend_leavers()
	pt = Probe.lap("floor_life", "labs+leavers", pt)
	if _queue.is_empty() and _peek_queue.is_empty():
		return
	_tick -= delta
	if _tick > 0.0:
		return
	var peeking := not _peek_queue.is_empty()
	_tick = PEEK_TICK if peeking else BUILD_TICK
	var queue: Array = _peek_queue if peeking else _queue
	var job: Array = queue.pop_front()
	var entry = job[0]
	var level: int = job[1]
	if not is_instance_valid(entry.body) or _done.has(_key(entry, level)):
		return
	if peeking and not _peek_wanted(entry):
		return   # die Maus ist längst woanders (oder das Haus stürzte ein): nicht mehr bauen, nicht mehr bevölkern
	if not bool(job[2]):
		if peeking:
			_peek_built += 1
		_interiors._ensure_floor(entry, level)  # baut Modell, Navigation und Kollision dieser Etage
		if level <= 0 and not GROUND_FLOOR:
			if _has_staff(entry):
				queue.push_front([entry, level, true])   # Cyber Lab: im nächsten Takt zieht das Laborpersonal ein (siehe Kopf)
				return
			_done[_key(entry, level)] = true   # Erdgeschoss: nur gebaut (die Möbel zeigt das Gitter), bewohnt wird es nicht
			return
		queue.append([entry, level, true])
		return
	_populate(entry, level, peeking)
	Probe.lap("floor_life", "populate", pt)


# ==============================================================================
#  VORSCHAU (siehe Kopf)
# ==============================================================================

## Jeden Frame: Ruht die Maus auf einem Haus, werden seine Etagen vorgemerkt; was nicht mehr unter der Maus liegt, läuft ab.
## Ein Haus, in dem schon ein Agent steht, bekommt keine Vorschau (es ist aufgeschnitten, seine Leute gehören dem Betreten). Kehrt die Maus
## in der Nachfrist zurück, gilt die Frist sofort wieder – die Wartezeit PEEK_DWELL betrifft nur das erste Bevölkern.
func _update_peek() -> void:
	var now := Time.get_ticks_msec()
	var entry = _interiors.hover_entry
	if entry != null and is_instance_valid(entry.body) and not entry.occupied:
		if entry != _peek_hover:
			_peek_hover = entry
			_peek_start = now
		var house: int = entry.body.get_instance_id()
		if _peeked.has(house):
			_peeked[house] = now + int(PEEK_GRACE * 1000.0)
		if now - _peek_start >= int(PEEK_DWELL * 1000.0):
			peek(entry, _interiors.hover_levels)
	else:
		_peek_hover = null
	if now - _survivor_check >= 500:
		_survivor_check = now
		_release_outside()
		if not _returning.is_empty():
			_tend_returns()
	if _peeked.is_empty():
		return
	var expired := false
	for house: int in _peeked.keys():
		if int(_peeked[house]) <= now:
			_peeked.erase(house)
			_peek_levels.erase(house)
			expired = true
	if expired:
		_check_empty()   # räumt, was nicht mehr unter der Maus liegt und in dem kein Agent steht


## Wird für dieses Haus noch eine Vorschau gewünscht (steht es in der Liste und ist die Frist nicht abgelaufen) und steht es noch?
func _peek_wanted(entry) -> bool:
	if not is_instance_valid(entry.body) or not _interiors.entries.has(entry):
		return false
	return int(_peeked.get(entry.body.get_instance_id(), 0)) > Time.get_ticks_msec()


## Wer lebend aus dem Haus gestoßen wurde und draußen steht, wird SOFORT zum Passanten – nicht erst, wenn das ganze Haus auszieht (er stünde
## sonst bis dahin als geführte Figur regungslos auf dem Gehweg).
func _release_outside() -> void:
	for key: String in _residents.keys():
		var list: Array = _residents[key]
		for i in range(list.size() - 1, -1, -1):
			var person = list[i]
			if not is_instance_valid(person) or person.is_dead or person.persuaded_by != null:
				continue
			if person.has_meta(FLED_META):
				continue   # vor Gewalt aus dem Labor geflohen: geht nach der Panik zurück an seinen Platz (siehe Kopf)
			if BreakRoles.on_break(person) or _returning.has(person):
				continue   # in der Pause (Noodle Bar, Zigarette vor der Tür) oder auf dem Rückweg: ist nicht hinausgestoßen
			if _interiors.building_of(person) == null:
				_release_to_street(person)
				list.remove_at(i)
				_lose(key, person)
	for key: String in _recruits.keys():
		var list: Array = _recruits[key]
		for i in range(list.size() - 1, -1, -1):
			var person = list[i]
			if not is_instance_valid(person) or person.is_dead or person.persuaded_by != null \
					or person.has_meta(PARKED_META) or person.has_meta(FLED_META) or BreakRoles.on_break(person) \
					or _returning.has(person):
				continue
			if _interiors.building_of(person) == null:
				_release_to_street(person)   # lebend hinausgestoßen: wie beim Personal für das Labor verloren
				list.remove_at(i)


## Die Etagen levels (nächste zuerst) dieses Hauses für die Vorschau vormerken und die Frist verlängern. Öffentlich, damit sich
## ein Test oder ein anderes Skript ein Haus ansehen kann.
func peek(entry, levels: Array) -> void:
	var house: int = entry.body.get_instance_id()
	var now := Time.get_ticks_msec()
	if not _peeked.has(house) and _peeked.size() >= PEEK_MAX_HOUSES:
		var oldest := -1
		for other: int in _peeked.keys():
			if oldest < 0 or int(_peeked[other]) < int(_peeked[oldest]):
				oldest = other
		_peeked[oldest] = now   # läuft im selben Frame ab (_update_peek): Das älteste Haus zieht aus
	_peeked[house] = now + int(PEEK_GRACE * 1000.0)
	var known: Dictionary = _peek_levels.get(house, {})
	for level: int in levels:
		if level < 0 or level >= entry.floor_count:
			continue
		# Cyber Lab: Das Laborpersonal steht im Erdgeschoss und soll auch im Gitter zu sehen sein (siehe Kopf)
		if level == 0 and (GROUND_FLOOR or entry.floors.has(0)) and not _has_staff(entry):
			continue   # das Erdgeschoss wird hier nur gebaut (für die Möbel im Gitter), nie bewohnt – und nur einmal
		var key := _key(entry, level)
		if _done.has(key) or _spent.has(key):
			continue   # schon bezogen (von einem Agenten oder einem früheren Blick) – oder dort gestorben
		if known.size() >= PEEK_MAX_LEVELS and not known.has(level):
			continue
		if _is_queued(entry, level):
			continue
		var built: bool = entry.floors.has(level)
		if not built and _peek_built >= PEEK_FLOOR_BUDGET:
			continue
		known[level] = true
		_peek_queue.append([entry, level, built])
	_peek_levels[house] = known


func _is_queued(entry, level: int) -> bool:
	for list: Array in [_peek_queue, _queue]:
		for job: Array in list:
			if job[0] == entry and int(job[1]) == level:
				return true
	return false


## Ein Agent steht jetzt im Haus: Die Leute der Vorschau werden gewöhnliche Bewohner (das Haus schneidet für sie auf, nur die
## gezeigte Etage zeigt Leute) und das Haus verlässt die Liste der Vorschauhäuser.
func _adopt(entry) -> void:
	if entry == null or not is_instance_valid(entry.body):
		return
	var house: int = entry.body.get_instance_id()
	_peeked.erase(house)
	_peek_levels.erase(house)
	for table: Dictionary in [_residents, _recruits]:
		for key: String in table.keys():
			if int(key.split("_")[0]) != house:
				continue
			var list: Array = table[key]
			for person in list:
				if is_instance_valid(person) and person.has_meta("peek"):
					person.remove_meta("peek")
					_register_adopted(entry, key, person, list.find(person))


## Ein lebend aus dem Haus Gestoßener wird zum gewöhnlichen Passanten: nicht mehr geführt, ohne Stammplatz in der Luft, nicht
## mehr beobachtet, und tot wird er wie jeder Passant ersetzt.
func _release_to_street(person) -> void:
	person.controlled = false
	person.home = Vector3.INF
	_uncalm(person)
	for meta in ["peek", "no_respawn", FACE_META, FLED_META, RECRUIT_META, PARKED_META, OWNER_META]:
		if person.has_meta(meta):
			person.remove_meta(meta)
	_drop_lab_hold(person)
	_interiors.unwatch(person)


static func _key(entry, level: int) -> String:
	return "%d_%d" % [entry.body.get_instance_id(), level]


## Die Wohnung beziehen. Genau einmal je Gebäude und Etage.
func _populate(entry, level: int, peeked := false) -> void:
	if level <= 0 and not GROUND_FLOOR:
		if level == 0 and _has_staff(entry):
			_populate_staff(entry, peeked)   # Cyber Lab (siehe Kopf)
		return
	# DACH EINER ZENTRALE (Plan H2): Dort stehen Radar und Dachposten – keine Bewohner, keine Fundwaffe (und kein
	# Würfelzug: der private Zufall der Etage wird gar nicht erst angelegt). "==": Keller (intern 28/29) sind kein Dach – mit ">="
	# blieben die Keller jeder Zentrale leer.
	if String(entry.faction) != "" and bool(entry.rooftop) and level == int(entry.floor_count):
		return
	if not is_instance_valid(entry.body) or _done.has(_key(entry, level)) or _spent.has(_key(entry, level)):
		return
	if PlayerHq.is_hq(entry):
		_done[_key(entry, level)] = true   # das eigene HQ: niemand zieht mehr ein (Kopf von player_hq.gd)
		return
	drop_leavers(_key(entry, level))   # isst einer der alten Bewohner noch: der Würfel stellt gleich „denselben“ wieder hin
	_done[_key(entry, level)] = true
	var points: Array = _resident_points(entry, level)
	if points.is_empty():
		return  # Etage ohne begehbares Rechteck (Technikgeschoss) – dort wohnt niemand
	var at: Vector3 = entry.body.global_position
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(roundi(at.x * 10.0), level, roundi(at.z * 10.0))) + SEED_OFFSET

	# WAFFE UND BEWOHNER SIND UNABHÄNGIG. Eine leere Wohnung mit einer Waffe darin ist genau das, was man
	# sucht, wenn man ein Hochhaus durchkämmt – ein Versteck. Wohnt jemand dort, gehört die Waffe ihm:
	# Dann TRÄGT er sie (und lässt sie beim Sterben fallen), oder sie liegt bei ihm in der Wohnung.
	var find := ""
	var finds: Array = FREE_FINDS if free_roam else FINDS
	if rng.randf() < (FREE_WEAPON_CHANCE if free_roam else WEAPON_CHANCE):
		find = finds[rng.randi() % finds.size()]

	var living: Array = []
	if rng.randf() < RESIDENT_CHANCE:
		var armed: String = find if find != "" and rng.randf() < (FREE_CARRIED_SHARE if free_roam else CARRIED_SHARE) else ""
		if no_finds:
			armed = ""   # Versus 0.9 (E1) (2026-11-22), A14: kein bewaffneter Bewohner (der Wurf oben bleibt)
		_add_resident(living, points[0], rng, armed, entry, level, peeked)
		if armed != "":
			find = ""   # er hat sie am Mann, also liegt sie nicht mehr herum
		if points.size() > 1 and rng.randf() < SECOND_RESIDENT:
			_add_resident(living, points[1], rng, "", entry, level, peeked)
		if not living.is_empty():
			_residents[_key(entry, level)] = living
	_rolled[_key(entry, level)] = living.size()

	# Was niemand trägt, liegt am hintersten Punkt der Etage – also nicht dort, wo der Bewohner steht.
	if find != "" and not no_finds and _weapon_drops != null and not _dropped.has(_key(entry, level)):   # Versus 0.9 (E1): A14
		_dropped[_key(entry, level)] = true
		_weapon_drops.place(find, points[points.size() - 1])


## Stammplätze: FREIE Stehpunkte (building_interiors.free_spots), nicht die Raummitten aus floor_points() – dort
## steht in einer eingerichteten Wohnung der Tisch. Gemessen vorher: 11 von 70 Bewohnerplätzen (16 %) lagen in
## einer schweren Stellfläche, ein Bewohner stand die ganze Messung lang AUF dem Esstisch. Eigener Würfel, damit
## die Würfe für Bewohner und Fundstück dieselben bleiben; ohne freie Punkte bleibt es bei den Raummitten.
func _resident_points(entry, level: int) -> Array:
	var at: Vector3 = entry.body.global_position
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(roundi(at.x * 10.0), level, roundi(at.z * 10.0))) + SPOT_SEED_OFFSET
	var result: Array = []
	for spot: Dictionary in _interiors.free_spots(entry, level, 3, rng):
		result.append(spot["at"])
	if result.is_empty():
		result = _interiors.floor_points(entry, level, 3)
	return result


## Ein Bewohner zieht ein. Er bekommt seinen Stammplatz und die Navigation seiner Etage; um beides kümmert
## sich danach building_interiors (watch_extra prüft alle 0,1 s, auf welcher Etage die Figur steht).
func _add_resident(living: Array, spot: Vector3, rng: RandomNumberGenerator, weapon: String, entry, level: int,
		peeked := false) -> void:
	var role: String = Config.ROLE_DOCTOR if rng.randf() < DOCTOR_SHARE else Config.ROLE_CIVILIAN
	var health := RESIDENT_HEALTH
	var use: String = String(entry.floors[level].use) if entry.floors.has(level) else ""
	var factions: Dictionary = FloorCrowd._faction_weights(entry, use)
	if not factions.is_empty() and rng.randf() < FACTION_SHARE:
		role = FloorCrowd._pick_role(factions, rng)
		weapon = FloorCrowd._weapon_for(role, rng)
		health = FACTION_HEALTH
	var person = _crowd.spawn_unit(role, spot, weapon, health)
	if person == null:
		return
	person.home = spot
	person.home_radius = HOME_RADIUS
	if peeked:
		person.set_meta("peek", true)   # hält das Haus nicht offen und zeigt auf JEDER Etage (building_interiors)
	_interiors.grant_access(person, entry)   # wer hier wohnt, darf hinein – und wer ihn klont, auch
	person.set_meta(OWNER_META, CyberLabs.code_of(entry))   # Eigentümer dieses Hauses (Scan-Fenster, eigenes HQ)
	# watch_resident statt watch_extra: dieselbe Beobachtung, aber ohne das Türgeräusch, das jeder frisch
	# eingezogene Bewohner auslöste (der 0,1-s-Takt hielt ihn für jemanden, der durch die Tür kam).
	_interiors.watch_resident(person, entry, level)
	person.move_to(spot)   # Ziel = Stammplatz – ohne lief er nach dem Kartenwechsel zum Weltursprung (siehe Kopf, WÄNDE)
	living.append(person)
	_register_break(person, entry, level, "resident", "flat:%s:%d" % [_key(entry, level), living.size() - 1])


## LABORPERSONAL einziehen lassen (siehe Kopf): einmal je Besuch, nur mit gebautem Erdgeschoss (sonst gäbe es keine
## Stehpunkte – dann eben beim nächsten Anlauf, _done bleibt frei). Die Kopfzahl (_rolled) ist die FESTE Zahl des Labors,
## auch wenn Plätze leer bleiben: Das Gewimmel des Erdgeschosses zieht sie von seiner Kopfzahl ab, und für einen Toten
## rückt dort niemand nach (wie bei den Bewohnern).
func _populate_staff(entry, peeked: bool) -> void:
	if not is_instance_valid(entry.body) or not entry.floors.has(0):
		return
	var key := _key(entry, 0)
	if _done.has(key):
		return
	# Ohne Vorschau nur, solange noch ein Agent im Labor steht: Wer in der ersten Viertelsekunde wieder hinausging, ließe den
	# eingereihten Auftrag sonst das Personal ins leere Labor setzen – das Haus schnitte kurz auf und zöge im nächsten Takt
	# wieder aus. _done bleibt frei, der nächste Besuch fragt neu. (Integration 2026-10-12)
	if not peeked and not _agent_inside(entry):
		return
	var staff := CyberLabs.lab_staff_count(entry)
	if staff <= 0:
		return
	_done[key] = true
	_rolled[key] = staff
	var points := _staff_points(entry, staff)
	var at: Vector3 = entry.body.global_position
	var base: int = hash(Vector3i(roundi(at.x * 10.0), 0, roundi(at.z * 10.0))) + STAFF_SEED_OFFSET
	var gone: Dictionary = _staff_gone.get(key, {})
	var slots := {}
	var living: Array = []
	for index in staff:
		if gone.has(index):
			continue   # gestorben, bekehrt mitgegangen oder hinausgestoßen: Der Platz bleibt leer
		var back = _leaver_at(key, index)
		if back != null:
			# Noch beim Essen, als das Labor geräumt wurde (siehe Kopf): Er IST wieder Personal – kein Zweiter an seinem Platz.
			# Kein watch_resident (er steht draußen; die Pause bringt ihn zurück an den Platz)
			_leavers.erase(back)
			slots[index] = back
			living.append(back)
			continue
		var spot: Dictionary = points[index]
		var person = crowd_life.build_staff(Config.ROLE_DOCTOR, spot["at"], hash([base, index]))
		if person == null:
			continue
		person.home = spot["at"]
		person.home_radius = STAFF_RADIUS
		person.set_meta("lab_staff", index)
		person.set_meta(FACE_META, spot["face"])   # Arbeit am Platz (surgery_crew) dreht sich dorthin
		if peeked:
			person.set_meta("peek", true)   # wie die Vorschau-Bewohner (_add_resident)
		_face(person, spot["face"])
		_interiors.grant_access(person, entry)   # wer hier arbeitet, darf hinein – und wer ihn klont, auch
		_interiors.watch_resident(person, entry, 0)
		person.move_to(spot["at"])   # Ziel = Arbeitsplatz (siehe Kopf, WÄNDE): Weggeschobene finden zurück
		_calm(person)
		slots[index] = person
		living.append(person)
		_register_break(person, entry, 0, "scientist", "lab:%s:%d" % [CyberLabs.code_of(entry), index])
	# Auch eine leere Liste eintragen: Beim Verlassen räumt _move_out_staff dann _done, und der nächste Besuch fragt neu
	_staff_slots[key] = slots
	_residents[key] = living
	_unpark_recruits(entry, key, peeked)


## Steht gerade ein lebender Agent in diesem Haus (jede Etage)?
func _agent_inside(entry) -> bool:
	if _squad == null:
		return false
	for agent in Squads.all_agents():   # Multiplayer Stufe 0: Agenten aller Trupps
		if is_instance_valid(agent) and agent.is_alive() and _interiors.building_of(agent) == entry:
			return true
	return false


## ARBEITSPLÄTZE des Laborpersonals: genau count Punkte {"at", "face"} im Erdgeschoss, je zwei mindestens STAFF_SPACING
## auseinander. Freie Stehpunkte vor einem Möbel zuerst (face endlich: dort steht ein Pult, ein Behandlungsstuhl, ein Regal),
## dann die übrigen freien, dann die Raummitten. Ein winziges, vollgestelltes Labor bekommt trotzdem sein ganzes Personal –
## versetzt neben einem schon vergebenen Platz; die Kollision schiebt notfalls zurecht. Eigener Würfel (STAFF_SEED_OFFSET),
## nie der der Etage oder der Stadt.
func _staff_points(entry, count: int) -> Array:
	var at: Vector3 = entry.body.global_position
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(roundi(at.x * 10.0), 0, roundi(at.z * 10.0))) + STAFF_SEED_OFFSET + 1
	var desks: Array = []
	var others: Array = []
	# OP-FELDER (interior_kit._furnish_cyberlab, Nutzer 2026-10-13): der freie Behandlungsplatz für Röhre und OP-Team – kein
	# Arbeitsplatz darin. Ohne Feld (alte Etage, Ersatz-Innenraum) bleibt die Liste leer und alles wie bisher.
	var bays := _bays_of(entry, 0)
	for spot: Dictionary in _interiors.free_spots(entry, 0, count + 3, rng):
		if _in_bay(bays, spot["at"]):
			continue
		var face: Vector3 = spot["face"]
		if face.is_finite():
			desks.append(spot)
		else:
			others.append(spot)
	# Mit Mindestabstand übernehmen: Im 6x7-m-Labor lieferte free_spots nur einen Punkt, und die Mitte des größten Raums
	# (floor_points) lag 0,44 m daneben – zwei Wissenschaftler standen ineinander (gemessen, Integration 2026-10-12).
	var result: Array = []
	for spot: Dictionary in desks + others:
		_take_spot(result, spot)
	if result.size() < count:
		# floor_points liefert die RAUMMITTEN – genau dort liegen die OP-Felder
		for point: Vector3 in _interiors.floor_points(entry, 0, count + 2):
			if not _in_bay(bays, point):
				_take_spot(result, {"at": point, "face": Vector3.INF})
	if result.is_empty():
		result.append({"at": Vector3(at.x, at.y - float(entry.size.y) / 2.0, at.z), "face": Vector3.INF})
	var known := result.size()
	# Der versetzte Platz bleibt IM Grundriss (Wandabstand wie free_spots "inner"): Ein Stehpunkt nah an der Außenwand plus
	# Versatz nach außen stellte den Wissenschaftler hinter die Wand auf den Gehweg – _release_outside machte ihn eine halbe
	# Sekunde später zum Passanten, und das Labor hätte ihn für immer verloren (_staff_gone). (Review 2026-10-12)
	var room := Vector2(float(entry.size.x), float(entry.size.z)) / 2.0 - Vector2.ONE * (Config.WALL_THICKNESS + 0.6)
	room = Vector2(maxf(room.x, 0.0), maxf(room.y, 0.0))
	while result.size() < count:
		var near: Dictionary = result[(result.size() - known) % known]
		# Acht Richtungen um den Nachbarplatz: die erste, die nach dem Einklemmen in den Grundriss allen Abstand lässt –
		# sonst die letzte (ein winziges Labor bekommt sein Personal trotzdem, eng)
		var place := Vector3.INF
		for turn in 8:
			var side := Vector3(STAFF_SPACING, 0.0, 0.0).rotated(Vector3.UP, TAU * (float(turn) + 0.5 * float(result.size())) / 8.0)
			place = Vector3(near["at"]) + side
			place.x = clampf(place.x, at.x - room.x, at.x + room.x)
			place.z = clampf(place.z, at.z - room.y, at.z + room.y)
			if _spot_free(result, place) and not _in_bay(bays, place):
				break
		result.append({"at": place, "face": near["face"]})
	return result.slice(0, count)


## OP-Felder einer Etage in Welt-x/z samt Radius: [[Mitte: Vector2, Radius: float], ...] aus den Metas, die interior_kit
## am Etagenknoten setzt ("surgery_bays" lokal zur Hausmitte, "surgery_bay_radius"). Leer, wenn die Etage keine hat.
static func _bays_of(entry, level: int) -> Array:
	var out: Array = []
	var storey = entry.floors.get(level)
	if storey == null or not is_instance_valid(storey.node) or not storey.node.has_meta("surgery_bays"):
		return out
	var local: Variant = storey.node.get_meta("surgery_bays")
	if not (local is PackedVector2Array):
		return out
	var radius := 2.6
	if storey.node.has_meta("surgery_bay_radius"):
		radius = float(storey.node.get_meta("surgery_bay_radius"))
	var at: Vector3 = entry.body.global_position
	for p: Vector2 in local:
		out.append([Vector2(at.x + p.x, at.z + p.y), radius])
	return out


static func _in_bay(bays: Array, point: Vector3) -> bool:
	for bay: Array in bays:
		var c: Vector2 = bay[0]
		if Vector2(point.x - c.x, point.z - c.y).length() < float(bay[1]):
			return true
	return false


## Platz übernehmen, wenn er mindestens STAFF_SPACING von allen schon vergebenen entfernt ist
static func _take_spot(result: Array, spot: Dictionary) -> void:
	if _spot_free(result, spot["at"]):
		result.append(spot)


static func _spot_free(result: Array, point: Vector3) -> bool:
	for other: Dictionary in result:
		var there: Vector3 = other["at"]
		if Vector2(there.x - point.x, there.z - point.z).length() < STAFF_SPACING * 0.95:
			return false
	return true


## Zum Arbeitsplatz drehen, sofort (wie floor_crowd._face beim Erscheinen). Im Stand fasst walker die Drehung nicht an.
static func _face(person: Node3D, point: Vector3) -> void:
	if not point.is_finite():
		return
	var to := point - person.global_position
	if Vector2(to.x, to.z).length_squared() < 0.04:
		return
	person.rotation.y = atan2(-to.x, -to.z)


## Wie viele Stehende gehören auf diese Etage? Bezieht sie dafür, falls noch nicht geschehen – deshalb erst
## fragen, wenn die Navigation der Etage steht (floor_crowd fragt nach dem Würfeln seiner Stehpunkte).
## Die Zahl ist die GEWÜRFELTE, nicht die der Lebenden: Stirbt ein Bewohner, rückt im Gewimmel keiner nach.
func resident_count(entry, level: int) -> int:
	_populate(entry, level)
	return int(_rolled.get(_key(entry, level), 0))


# ==============================================================================
#  CYBER LABS: ARBEIT, RUHE, FLUCHT, REKRUTEN (siehe Kopf)
# ==============================================================================

## Je Bild das OP-Team und die Arbeit am Platz (surgery_crew), alle RECRUIT_TICK_MS die Gefolgsleute im Labor und die Leute
## nach einer Flucht.
func _tend_labs(delta: float) -> void:
	if crew != null:
		crew.step(delta)
	var now := Time.get_ticks_msec()
	if now - _recruit_check < RECRUIT_TICK_MS:
		return
	_recruit_check = now
	_recruit_followers()
	_tend_workers()


## Laborpersonal und anwesende (nicht geparkte) Rekruten aller Labore – für surgery_crew (Arbeit am Platz)
func lab_workers() -> Array:
	var out: Array = []
	for key: String in _staff_slots:
		for person in (_staff_slots[key] as Dictionary).values():
			if is_instance_valid(person) and not person.is_dead:
				out.append(person)
	for key: String in _recruits:
		for person in _recruits[key]:
			if is_instance_valid(person) and not person.is_dead and not person.has_meta(PARKED_META):
				out.append(person)
	return out


## Rekruten aufräumen (tot: weg; wieder bekehrt: geht mit), bekehrtes Personal verliert die Ruhe, Rekruten aus einer Mission
## behalten ihre Sperre gegen mission_runner, und wer nach einer Flucht wieder ruhig ist, geht zurück an seinen Platz.
func _tend_workers() -> void:
	for key: String in _recruits.keys():
		var list: Array = _recruits[key]
		for i in range(list.size() - 1, -1, -1):
			var person = list[i]
			if not is_instance_valid(person) or person.is_dead:
				list.remove_at(i)   # die Leiche bleibt liegen, der Platz wird frei
			elif person.persuaded_by != null:
				list.remove_at(i)
				_leave_lab(person)
		if list.is_empty():
			_recruits.erase(key)
	var now := Time.get_ticks_msec()
	for person in lab_workers():
		if person.persuaded_by != null:
			_leave_lab(person)   # Personal, das mitgeht (_move_out_staff streicht seinen Platz beim Auszug)
			continue
		if person.has_meta(LAB_HOLD_META) and not person.has_meta(MISSION_HOLD_META):
			person.set_meta(MISSION_HOLD_META, true)   # ein Leichenfund (bystanders) hat die Sperre mitgenommen
		if not person.has_meta(FLED_META) or person.panic_time > 0.0 or person.is_down:
			continue
		var home: Vector3 = person.home
		if not home.is_finite() or now - int(person.get_meta(FLED_META)) > 60000:
			person.remove_meta(FLED_META)   # kein Platz oder nach einer Minute nicht zurück: dann eben nicht
			continue
		var here: Vector3 = person.global_position
		if _flat(here, home) <= 0.6 and _interiors.building_of(person) != null:
			person.remove_meta(FLED_META)
			if person.has_meta(FACE_META):
				_face(person, person.get_meta(FACE_META))
		elif person.nav_agent.is_navigation_finished() or _flat(person.nav_agent.target_position, home) > 0.5:
			person.speed_factor = 1.0
			person.move_to(home)


## Gehört nicht mehr zum Labor (wieder bekehrt): keine Ruhe, keine Arbeitsplatz-Merkmale, keine Missionssperre
func _leave_lab(person) -> void:
	_uncalm(person)
	for meta in [FACE_META, FLED_META, RECRUIT_META]:
		if person.has_meta(meta):
			person.remove_meta(meta)
	_drop_lab_hold(person)


func _drop_lab_hold(person) -> void:
	if person.has_meta(LAB_HOLD_META):
		person.remove_meta(LAB_HOLD_META)
		if person.has_meta(MISSION_HOLD_META):
			person.remove_meta(MISSION_HOLD_META)


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


# --- Ruhe bei bewaffneter Kundschaft (siehe Kopf, pedestrian.panic_filter) ---

## Gewalt mithören: Schüsse, Explosionen, Treffer, Tote (combat), Einstürze und zerstörte Bauten (destruction).
## Methoden statt Lambdas: Godot trennt sie von selbst, wenn dieser Knoten vor combat geht.
func _listen_for_violence() -> void:
	var host := get_parent()
	var combat = host.get("combat") if host != null else null
	if combat == null or not is_instance_valid(combat):
		return
	if combat.has_signal("shots_fired"):
		combat.shots_fired.connect(_on_shots_fired)
	if combat.has_signal("explosion_caused"):
		combat.explosion_caused.connect(_on_explosion)
	for signal_name: String in ["person_hurt", "person_killed"]:
		if combat.has_signal(signal_name):
			combat.connect(signal_name, _on_person_hit)
	var destruction = combat.get("destruction")
	if destruction != null and is_instance_valid(destruction):
		for signal_name: String in ["building_collapsed", "structure_destroyed"]:
			if destruction.has_signal(signal_name):
				destruction.connect(signal_name, _on_destroyed)


func _on_shots_fired(_shooter, position: Vector3) -> void:
	_note_violence(position, CALM_RANGE)


func _on_explosion(_shooter, position: Vector3, radius: float) -> void:
	_note_violence(position, maxf(CALM_RANGE, radius * 2.0))


func _on_person_hit(shooter, victim) -> void:
	if victim != null and is_instance_valid(victim) and victim is Node3D:
		_note_violence((victim as Node3D).global_position, CALM_RANGE)
	if shooter != null and is_instance_valid(shooter) and shooter is Node3D:
		_note_violence((shooter as Node3D).global_position, CALM_RANGE)


func _on_destroyed(position: Vector3) -> void:
	_note_violence(position, CALM_RANGE * 1.5)


func _note_violence(at: Vector3, reach: float) -> void:
	var now := Time.get_ticks_msec()
	while not _violence.is_empty() and (now - int(_violence[0][1]) > CALM_MEMORY_MS or _violence.size() >= VIOLENCE_MAX):
		_violence.pop_front()
	_violence.append([at, now, reach])


## pedestrian.panic_filter des Laborpersonals: Gilt ein Schreck? Nur bei Gewalt in der Nähe der Figur oder der Gefahr.
func _calm_check(person, from: Vector3) -> bool:
	var now := Time.get_ticks_msec()
	var here: Vector3 = (person as Node3D).global_position
	for record: Array in _violence:
		if now - int(record[1]) > CALM_MEMORY_MS:
			continue
		var at: Vector3 = record[0]
		var reach: float = record[2]
		if _flat(at, here) <= reach or _flat(at, from) <= reach:
			return true
	return false


## Ruhige Figur des Labors (siehe Kopf)
func _calm(person) -> void:
	person.panic_filter = _calm_check
	person.flee_goal = _lab_flee_goal


static func _uncalm(person) -> void:
	if "panic_filter" in person:
		person.panic_filter = Callable()
		person.flee_goal = Callable()


## pedestrian.flee_goal des Laborpersonals: Fluchtziel über die Navigation. Im Erdgeschoss vor die Tür, die am weitesten von
## der Gefahr liegt (FLEE_OUT dahinter; building_interiors._ground_map führt über die Etagenkarte hinaus) – liegt die Gefahr
## an jeder Tür (näher als FLEE_DOOR_SAFE) oder steht die Figur oben, in den Raum der Etage, der am weitesten weg liegt.
## Merkt FLED_META (Zeitpunkt): nach der Panik zurück an den Platz (_tend_workers). INF = außerhalb eines Labors: geradeaus.
func _lab_flee_goal(person, from: Vector3) -> Vector3:
	var entry = _interiors.building_of(person)
	if entry == null or not CyberLabs.is_lab(entry):
		return Vector3.INF
	var level: int = int(_interiors.floor_of(person))
	if level < 0 or level >= int(entry.floor_count):
		return Vector3.INF
	person.set_meta(FLED_META, Time.get_ticks_msec())
	var here: Vector3 = person.global_position
	if level == 0 and not _shut(entry):   # versiegelt (siehe Kopf): keine Tür hinaus, gleich in den fernsten Raum
		var center: Vector3 = entry.body.global_position
		var floor_y: float = center.y - float(entry.size.y) / 2.0
		var doors: Array = [{"normal": entry.door_normal, "offset": entry.door_offset}]
		doors.append_array(entry.extra_doors)
		var best := Vector3.INF
		var best_score := -INF
		var best_gap := 0.0
		for door: Dictionary in doors:
			var normal: Vector3 = door["normal"]
			var at: Vector3 = center + normal * MeshFactory.facade_half_extent(entry.size, normal) \
				+ normal.cross(Vector3.UP) * float(door["offset"])
			at.y = floor_y
			var gap := _flat(at, from)
			var score := gap - 0.35 * _flat(at, here)
			if score > best_score:
				best_score = score
				best = at + normal * FLEE_OUT
				best_gap = gap
		if best.is_finite() and best_gap >= FLEE_DOOR_SAFE:
			return best
	var far := Vector3.INF
	var far_gap := -1.0
	for point: Vector3 in _interiors.floor_points(entry, level, 6):
		var gap := _flat(point, from)
		if gap > far_gap:
			far_gap = gap
			far = point
	return far


# --- Rekruten (siehe Kopf) ---

func _followers():
	var host := get_parent()
	return host.get("followers") if host != null else null


## Bekehrte Wissenschaftler, die mit ihrem Agenten ins Erdgeschoss eines Cyber Labs HINEINKOMMEN, treten bei. „Hineinkommen“:
## Beim letzten Blick stand er woanders (draußen, anderes Haus) – wer im Labor selbst bekehrt wird, geht mit (sein erster
## Blick ist schon das Labor). Wer gerade nicht kann (oben, Gefecht, Bekehrung läuft, kein Agent mit drin), gilt weiter als
## „von draußen“ und kommt beim nächsten Blick dran.
func _recruit_followers() -> void:
	var followers = _followers()
	if followers == null or not is_instance_valid(followers) or not followers.has_method("hand_over"):
		_follower_seen.clear()
		return
	var list: Array = followers.list()
	if list.is_empty():
		_follower_seen.clear()
		return
	var seen := {}
	for person in list:
		var entry = _interiors.building_of(person)
		var here: int = entry.body.get_instance_id() if entry != null and is_instance_valid(entry.body) else 0
		var before: int = int(_follower_seen.get(person, -1))
		seen[person] = here
		if before < 0 or before == here or here == 0:
			continue
		if not CyberLabs.is_scientist(person) or not CyberLabs.is_lab(entry):
			continue
		if int(_interiors.floor_of(person)) != 0 or person.convert_time > 0.0 or person.in_combat or person.displaced \
				or not _agent_inside(entry):
			seen[person] = before
			continue
		_join_lab(entry, person, followers)
	_follower_seen = seen


## Ein Gefolgsmann tritt dem Labor bei (siehe Kopf): Waffe ablegen, aus dem Gefolge, Arbeitsplatz, Laborpersonal.
func _join_lab(entry, person, followers) -> void:
	var key := _key(entry, 0)
	_lay_down_weapon(person)
	if not followers.hand_over(person):
		return
	_forget_former_home(person)
	if person.has_meta("lab_staff"):
		person.remove_meta("lab_staff")   # früheres Personal (eines anderen oder dieses Labors – dort ausgetragen)
	person.controlled = true
	person.speed_factor = 1.0
	var layers: int = Config.NAV_LAYER_WALKWAY | Config.NAV_LAYER_INTERIOR
	if _navigation != null and _navigation.has_method("object_layers"):
		layers = _navigation.object_layers(layers)
	person.nav_agent.navigation_layers = layers
	person.set_meta("no_respawn", true)   # wie das Personal: kein Ersatz nach dem Tod, nie schlafen gelegt
	person.set_meta(RECRUIT_META, true)
	if person.has_meta("mission_unit"):
		person.set_meta(LAB_HOLD_META, true)
		person.set_meta(MISSION_HOLD_META, true)   # mission_runner._busy: die Mission holt ihn nicht zurück
	var spot := _recruit_spot(entry, key, person)
	person.home = spot["at"]
	person.home_radius = STAFF_RADIUS
	person.set_meta(FACE_META, spot["face"])
	_interiors.grant_access(person, entry)
	_interiors.watch_resident(person, entry, 0)
	person.move_to(spot["at"])
	_calm(person)
	if not _recruits.has(key):
		_recruits[key] = []
	_recruits[key].append(person)
	_register_break(person, entry, 0, "scientist", "lab:%s:r%d" % [CyberLabs.code_of(entry), person.get_instance_id()])
	if _weapon_drops != null and _weapon_drops.has_method("post_banner"):
		_weapon_drops.post_banner(JOIN_TEXT % [CyberLabs.code_of(entry), CyberLabs.scientists_in(entry)], JOIN_COLOR)


## ALTE LISTEN räumen, bevor ein Gefolgsmann beitritt (Review 2026-10-13). Ausgetragen wird ein Bekehrter sonst erst beim AUSZUG
## seines alten Hauses (_move_out, _move_out_staff, floor_crowd._dissolve) – und das kommt nie, solange dort noch ein Agent steht
## (vier Agenten: einer bleibt im Labor, einer geht mit dem bekehrten Wissenschaftler kurz vor die Tür und wieder hinein; oder
## er wurde im Labor selbst bekehrt und trat einmal über die Schwelle). Stand der Rekrut dann noch als Personal, Bewohner oder
## Kundschaft in der alten Liste, hielt ihn deren Auszug für einen der Ihren: geparkt (abgemeldet) galt er als „lebend
## draußen“ -> _release_to_street nahm ihm PARKED_META, und er blieb unsichtbar, stillgelegt und ohne Kollision für immer
## liegen; im Labor stehend nahm ihn crowd.remove_person ganz aus der Welt. Ausgetragen wird wie beim Bekehrten: Personal je
## Platz (_staff_gone), eine Wohnung bleibt leer (_spent – sonst zöge „derselbe“ Bewohner beim nächsten Besuch wieder ein),
## im Gewimmel kommt seine Nummer auf dessen Liste der Verlorenen.
func _forget_former_home(person) -> void:
	for key: String in _staff_slots.keys():
		var slots: Dictionary = _staff_slots[key]
		for index: int in slots.keys():
			if slots[index] == person:
				slots.erase(index)
				_mark_staff_gone(key, index)
	for key: String in _residents.keys():
		var list: Array = _residents[key]
		var at := list.find(person)
		if at < 0:
			continue
		list.remove_at(at)
		if not _staff_slots.has(key):
			_spent[key] = true
	for key: String in _recruits.keys():
		(_recruits[key] as Array).erase(person)   # Rekrut eines anderen Labors, wieder bekehrt (_tend_workers kam noch nicht dazu)
	if crowd_life != null:
		crowd_life.forget(person)


## Eine getragene Waffe vor die Füße legen (mit Restmunition und Missionskennung, wie knock_out_of_hand): Laborpersonal trägt
## keine – und ein geparkter Rekrut darf kein Kämpfer im Verzeichnis von npc_combat bleiben (hand_over liest ihn neu ein).
func _lay_down_weapon(person) -> void:
	var weapon := str(person.weapon_name)
	if weapon == "":
		return
	if _weapon_drops != null:
		var left: int = int(person.ammo.get(weapon, -1))
		var tag: String = WeaponDrops._tag_out(person, weapon)
		var node: Node3D = person
		var forward := -node.global_transform.basis.z
		forward.y = 0.0
		forward = forward.normalized() if forward.length_squared() > 0.0001 else Vector3.FORWARD
		_weapon_drops.place(weapon, node.global_position + forward * 0.6, left, false, Vector3.ZERO, false, tag)
	person.ammo.erase(weapon)
	person.equip("", null)


## Freier Arbeitsplatz für einen Rekruten: nicht auf einem Platz des Personals (alle festen Plätze außer denen, die nie
## wiederkommen) und nicht auf dem eines anderen Rekruten – aus derselben Platzwahl wie das Personal (_staff_points).
func _recruit_spot(entry, key: String, person) -> Dictionary:
	var taken: Array = []
	var staff := CyberLabs.lab_staff_count(entry)
	var gone: Dictionary = _staff_gone.get(key, {})
	if staff > 0:
		var fixed := _staff_points(entry, staff)
		for i in fixed.size():
			if not gone.has(i):
				taken.append(fixed[i])
	for other in _recruits.get(key, []):
		if is_instance_valid(other) and not other.is_dead and other != person:
			var home: Vector3 = other.home
			if home.is_finite():
				taken.append({"at": home})
	var pool := _staff_points(entry, taken.size() + 3)
	for spot: Dictionary in pool:
		if _spot_free(taken, spot["at"]):
			return spot
	if not pool.is_empty():
		return pool[pool.size() - 1]   # alles belegt: eng neben den anderen (wie _staff_points)
	return {"at": (person as Node3D).global_position, "face": Vector3.INF}


## Die Agenten verlassen das Labor: Rekruten bleiben, nur außer Sicht (siehe Kopf). Tote und wieder Bekehrte gehören nicht
## mehr dazu, wer draußen steht (hinausgestoßen, nach der Flucht nicht zurück), wird zum Passanten.
func _park_recruits(key: String) -> void:
	if not _recruits.has(key):
		return
	var list: Array = _recruits[key]
	for i in range(list.size() - 1, -1, -1):
		var person = list[i]
		if not is_instance_valid(person) or person.is_dead:
			list.remove_at(i)
			continue
		if person.persuaded_by != null:
			list.remove_at(i)
			_leave_lab(person)
			continue
		if person.has_meta(PARKED_META) or _leavers.has(person):
			continue
		if BreakRoles.on_break(person) or _returning.has(person):
			hold_leaver(person, key, LEAVER_STAFF_RECRUIT, _house_of(key))   # beim Essen: geparkt wird, wenn ihn keiner mehr sieht
			continue
		if _interiors.building_of(person) == null:
			_release_to_street(person)
			list.remove_at(i)
			continue
		_park_recruit(person)
	if list.is_empty():
		_recruits.erase(key)


## Parken: unsichtbar, ohne Kollision, Physik und Ausweichen, aus den Listen der Stadt (activity_manager, Kampf, Sicht gehen
## über crowd.pedestrians/awake) und nicht mehr beobachtet (er hielte das Haus sonst offen). displaced: Wer ihn trotzdem noch
## kennt (Leichenfund, Missionstakt), hält ihn für „aus der Welt“, wie im Aufzug.
func _park_recruit(person) -> void:
	BreakRoles.unregister(person)   # geparkt macht niemand Pause; beim Einzug meldet _unpark_recruits ihn wieder an
	_interiors.unwatch(person)
	person.velocity = Vector3.ZERO
	person.nav_agent.velocity = Vector3.ZERO
	person.nav_agent.avoidance_enabled = false
	person.visible = false
	person.collision_layer = 0
	person.displaced = true
	person.process_mode = Node.PROCESS_MODE_DISABLED
	_crowd.pedestrians.erase(person)
	_crowd.awake.erase(person)
	if person.has_meta("peek"):
		person.remove_meta("peek")
	person.set_meta(PARKED_META, true)
	# NOCH EINMAL ABMELDEN, am Ende des Bildes (Review 2026-10-13, gemessen): Geparkt wird meist im door_passed des letzten
	# Agenten, und das sendet building_interiors MITTEN in seinem 0,1-s-Durchlauf über eine Kopie von _agents + _extra. Der
	# Rekrut kam in dieser Kopie danach noch dran, stand im Labor und wurde dort sofort wieder eingetragen (_agent_buildings,
	# samt Türgeräusch) – danach führte ihn niemand mehr, der Eintrag blieb: scientists_in zählte den Geparkten, obwohl kein
	# Agent im Haus war. Nur, solange er noch geparkt ist (ein Einzug im selben Bild hat ihn längst wieder angemeldet).
	_unwatch_parked.call_deferred(person)


func _unwatch_parked(person) -> void:
	if is_instance_valid(person) and person.has_meta(PARKED_META):
		_interiors.unwatch(person)


## Beim Einzug des Personals stehen auch die Rekruten wieder an ihren Plätzen (Vorschau: mit Meta "peek" wie das Personal).
func _unpark_recruits(entry, key: String, peeked: bool) -> void:
	for person in _leavers.keys():
		var rec: Dictionary = _leavers[person]
		if String(rec["key"]) == key and int(rec["slot"]) == LEAVER_STAFF_RECRUIT:
			_leavers.erase(person)   # noch beim Essen: gehört wieder zum besetzten Labor und kommt von selbst zurück
	for person in _recruits.get(key, []):
		if not is_instance_valid(person) or person.is_dead or not person.has_meta(PARKED_META):
			continue
		person.remove_meta(PARKED_META)
		var home: Vector3 = person.home
		if home.is_finite():
			person.global_position = home
		person.displaced = false
		person.collision_layer = Config.LAYER_AGENTS
		person.visible = true
		person.process_mode = Node.PROCESS_MODE_INHERIT
		person.nav_agent.avoidance_enabled = true
		if not _crowd.pedestrians.has(person):
			_crowd.pedestrians.append(person)
		if not _crowd.awake.has(person):
			_crowd.awake.append(person)
		if peeked:
			person.set_meta("peek", true)
		_interiors.watch_resident(person, entry, 0)
		if home.is_finite():
			person.move_to(home)
		if person.has_meta(FACE_META):
			_face(person, person.get_meta(FACE_META))
		_register_break(person, entry, 0, "scientist", "lab:%s:r%d" % [CyberLabs.code_of(entry), person.get_instance_id()])


# ==============================================================================
#  PAUSEN (siehe Kopf)
# ==============================================================================

## Bei breaks.gd anmelden: Gruppe je Labor (Hälfte) bzw. je Etage (Drittel), Platz und Blick, Haus und Etage. key ist der feste
## Zeitplan über Besuche hinweg (dieselbe Wissenschaftlerin macht beim nächsten Besuch nicht sofort wieder Pause).
func _register_break(person, entry, level: int, kind: String, key: String) -> void:
	if entry == null or not is_instance_valid(entry.body):
		return
	var lab := kind == "scientist"
	var home: Vector3 = person.home
	var facing := Vector3.ZERO
	if person.has_meta(FACE_META):
		var face: Vector3 = person.get_meta(FACE_META)
		if face.is_finite() and home.is_finite():
			facing = Vector3(face.x - home.x, 0.0, face.z - home.z).normalized()
	var opts := {
		"group": (CyberLabs.BREAK_GROUP + CyberLabs.code_of(entry)) if lab else "floor:" + _key(entry, level),
		"cap": LAB_BREAK_SHARE if lab else FLOOR_BREAK_SHARE,
		"home": home,
		"facing": facing,
		"entry": entry,
		"floor": level,
		"key": key,
		"activities": ["lunch", "smoke"],
		"can_leave": _break_ok.bind(entry),
		"detach": _break_detach,
		"resume": _break_resume.bind(entry, level),
	}
	if lab:
		opts["prefer"] = "lunch"   # Nutzer 2026-10-13: Wissenschaftler essen in der Noodle Bar
	BreakRoles.register(person, kind, opts)


## Vorschau-Leute werden Bewohner (_adopt): Erst jetzt nimmt breaks.gd sie an (Meta "peek" lehnt es ab) – mit demselben Schlüssel
## wie beim gewöhnlichen Einzug.
func _register_adopted(entry, key: String, person, index: int) -> void:
	if person.is_dead or person.persuaded_by != null:
		return
	if person.has_meta(RECRUIT_META):
		_register_break(person, entry, 0, "scientist", "lab:%s:r%d" % [CyberLabs.code_of(entry), person.get_instance_id()])
	elif person.has_meta("lab_staff"):
		_register_break(person, entry, 0, "scientist", "lab:%s:%d" % [CyberLabs.code_of(entry), int(person.get_meta("lab_staff"))])
	else:
		var level := int(key.split("_")[1])
		_register_break(person, entry, level, "resident", "flat:%s:%d" % [key, index])


## Darf er jetzt gehen? Nur vom eigenen Platz im eigenen Haus aus, nicht als Vorschau-Figur, nicht auf der Flucht, nicht im
## OP-Team (auch nicht auf dem Weg dorthin oder zurück) und im Labor nie, solange dort ein Agent unter dem Messer liegt.
func _break_ok(person, entry) -> bool:
	if not is_instance_valid(person) or person.is_dead or person.has_meta(PARKED_META):
		return false
	if BreakRoles.on_break(person):
		return true   # schon unterwegs: eine OP, die inzwischen begann, wartet nicht auf ihn – er kommt danach dazu (surgery_crew)
	if person.has_meta("peek") or person.has_meta(FLED_META) or _leavers.has(person) or _returning.has(person):
		return false
	if entry == null or not is_instance_valid(entry.body) or _interiors.building_of(person) != entry:
		return false
	var home: Vector3 = person.home
	var here: Vector3 = (person as Node3D).global_position
	if not home.is_finite() or _flat(here, home) > BREAK_FROM_HOME or absf(here.y - home.y) > 1.5:
		return false
	if crew != null and crew.is_busy(person):
		return false
	return not (CyberLabs.is_lab(entry) and _surgery_in(entry))


## Liegt in diesem Labor gerade ein Agent unter dem Messer?
func _surgery_in(entry) -> bool:
	if _squad == null:
		return false
	for agent in Squads.all_agents():   # Multiplayer Stufe 0: Agenten aller Trupps
		if is_instance_valid(agent) and not agent.is_dead and CyberLabs.in_surgery(agent) and CyberLabs.lab_of(agent) == entry:
			return true
	return false


## Loslassen: Arbeit am Platz aus (Haltung und Blick frei) – controlled hält ihn ohnehin, niemand sonst führt ihn
func _break_detach(person) -> void:
	if crew != null and is_instance_valid(person):
		crew.let_go(person)


## Zurück: an den Platz (falls die Pause ihn nicht ganz hinbrachte) und zum Pult drehen – die Arbeit am Platz beginnt von selbst
## (surgery_crew._update_desks). Ein Pausengänger eines geräumten Hauses gehört _tend_leavers.
func _break_resume(person, entry, level: int) -> void:
	if not is_instance_valid(person) or person.is_dead or person.persuaded_by != null or _leavers.has(person):
		return
	var home: Vector3 = person.home
	if _interiors.building_of(person) != entry or int(_interiors.floor_of(person)) != level:
		bring_back(person, entry, level, home)   # abgebrochen, draußen oder auf der falschen Etage (siehe Kopf)
		return
	if home.is_finite() and _flat((person as Node3D).global_position, home) > 0.8:
		person.speed_factor = 1.0
		person.move_to(home)
	SurgeryCrew._face_desk(person)


## RÜCKWEG (siehe Kopf): Diese Figur geht selbst zurück an home im Haus entry, Etage level. Öffentlich – floor_crowd meldet
## seine Leute ebenso an.
func bring_back(person, entry, level: int, home: Vector3) -> void:
	if entry == null or not home.is_finite():
		return
	_returning[person] = {"entry": entry, "level": level, "home": home, "since": Time.get_ticks_msec(), "asked": 0}


func is_returning(person) -> bool:
	return _returning.has(person)


## Alle 0,5 s: wer nach einer abgebrochenen Pause draußen steht, geht nach Hause – nach der Panik, zu Fuß ins Erdgeschoss; in ein
## Obergeschoss bis vor die Haustür und dann hinauf (ohne Aufzugsfahrt: dort sieht ihn niemand, das Haus ist zu oder zeigt die
## Etage eines Agenten). Ungesehen gleich an den Platz.
func _tend_returns() -> void:
	var now := Time.get_ticks_msec()
	for person in _returning.keys():
		var rec: Dictionary = _returning[person]
		if not is_instance_valid(person) or person.is_dead or person.persuaded_by != null or BreakRoles.on_break(person) \
				or _leavers.has(person) or now - int(rec["since"]) > RETURN_TIMEOUT_MS:
			_returning.erase(person)
			continue
		# Panik, liegt, kämpft, Aufzug – oder ein anderes System hält ihn gerade (Leichenfund: er schaut von hier, Scan, Hände hoch)
		if person.panic_time > 0.0 or person.is_down or person.in_combat or person.displaced or person.hands_up \
				or person.hold_still or person.has_meta("inspecting") or person.has_meta("sweep_scanning"):
			continue
		var entry = rec["entry"]
		if entry == null or not is_instance_valid(entry.body) or not _interiors.entries.has(entry):
			_returning.erase(person)
			continue
		var level: int = rec["level"]
		var home: Vector3 = rec["home"]
		var here: Vector3 = (person as Node3D).global_position
		var inside: bool = _interiors.building_of(person) == entry and int(_interiors.floor_of(person)) == level
		if inside and _flat(here, home) <= 0.8:
			_returning.erase(person)
			SurgeryCrew._face_desk(person)
			continue
		# VERSIEGELT (siehe Kopf): Auch ins Erdgeschoss führt dann kein Fußweg – ungesehen an den Platz, bis dahin kein Laufbefehl
		var shut := _shut(entry)
		if shut and not inside:
			if not _near_view(here):
				_place_home(person, entry, level, home)
				_returning.erase(person)
			continue
		if level > 0 and not inside:
			var door := CyberLabs.door_of(entry)
			if not _near_view(here) or _flat(here, door) <= LEAVER_DOOR:
				_place_home(person, entry, level, home)
				_returning.erase(person)
				continue
			if now - int(rec["asked"]) > RETURN_REPATH_MS:
				rec["asked"] = now
				person.speed_factor = 1.0
				person.move_to(door + (entry.door_normal as Vector3) * 0.4)
			continue
		if now - int(rec["asked"]) > RETURN_REPATH_MS or person.nav_agent.is_navigation_finished():
			rec["asked"] = now
			person.speed_factor = 1.0
			person.move_to(home)


## Obergeschoss ohne Aufzugsfahrt (siehe _tend_returns): an den Platz setzen und die Etage neu anmelden (Karte und Ausweichebene)
func _place_home(person, entry, level: int, home: Vector3) -> void:
	(person as Node3D).global_position = home + Vector3.UP * 0.1
	person.velocity = Vector3.ZERO
	_interiors.watch_resident(person, entry, level)
	person.move_to(home)
	SurgeryCrew._face_desk(person)


## Haus (Entry) zu einem Wohnungsschlüssel "Körper-ID_Etage" – null, wenn es nicht mehr steht
func _house_of(key: String):
	var id := int(key.split("_")[0])
	for entry in _interiors.entries:
		if entry.body != null and is_instance_valid(entry.body) and entry.body.get_instance_id() == id:
			return entry
	return null


## Pausengänger übernehmen (auch floor_crowd beim Auflösen einer Etage): slot >= 0 Personalplatz, -1 Bewohner, -2 Gewimmel,
## LEAVER_STAFF_RECRUIT Rekrut. house = sein Haus (Tür, Grundriss) oder null.
func hold_leaver(person, key: String, slot: int, house) -> void:
	_leavers[person] = {"key": key, "slot": slot, "house": house, "far": 0.0, "sent": 0}


## Pausengänger einer Wohnung bzw. Etage gehen lassen, bevor sie neu bezogen wird (sonst stünde „derselbe“ zweimal in der Welt)
func drop_leavers(key: String) -> void:
	for person in _leavers.keys():
		var rec: Dictionary = _leavers[person]
		if String(rec["key"]) == key and int(rec["slot"]) < 0 and int(rec["slot"]) != LEAVER_STAFF_RECRUIT:
			_finish_leaver(person, rec)


func _leaver_at(key: String, index: int):
	for person in _leavers.keys():
		var rec: Dictionary = _leavers[person]
		if String(rec["key"]) == key and int(rec["slot"]) == index and is_instance_valid(person) and not person.is_dead \
				and person.persuaded_by == null:
			return person
	return null


## Je Bild (wenige Figuren): Pausengänger verschwinden, sobald sie keiner mehr sieht, sobald sie wieder in ihrem Haus stehen
## oder durch ihre Haustür zurückkommen. Ist die Pause vorbei (oder abgebrochen) und er steht noch im Bild, geht er zur Tür.
func _tend_leavers() -> void:
	var now := Time.get_ticks_msec()
	for person in _leavers.keys():
		var rec: Dictionary = _leavers[person]
		var key: String = rec["key"]
		var slot: int = rec["slot"]
		if not is_instance_valid(person) or person.is_dead or person.persuaded_by != null:
			_leavers.erase(person)
			# Wie beim Auszug: tot oder bekehrt mitgegangen -> der Platz bleibt leer (Gewimmel und Rekruten tragen sich selbst aus)
			if slot >= 0:
				_mark_staff_gone(key, slot)
			elif slot == -1:
				_spent[key] = true
			continue
		var house = rec["house"]
		var house_ok: bool = house != null and is_instance_valid(house.body) and _interiors.entries.has(house)
		var here: Vector3 = (person as Node3D).global_position
		# VERSIEGELT (siehe Kopf): keine Tür, durch die er hineingehen könnte – er wartet, bis ihn keiner sieht
		var door_ok: bool = house_ok and not _shut(house)
		var door := CyberLabs.door_of(house) if door_ok else Vector3.INF
		var gap := _flat(here, door) if door_ok else INF
		if door_ok:
			rec["far"] = maxf(float(rec["far"]), gap)
		var done: bool = not (person as Node3D).visible or not _near_view(here) \
			or (house_ok and _interiors.building_of(person) == house) \
			or (gap <= LEAVER_DOOR and float(rec["far"]) >= LEAVER_AWAY)
		if not done and not BreakRoles.on_break(person):
			# Pause vorbei, aber noch draußen und im Bild: zur eigenen Haustür (dort verschwindet er hinein); ohne Haus oder nach
			# LEAVER_TIMEOUT_MS eben, sobald keiner hinsieht – also gleich
			if int(rec["sent"]) == 0 and door_ok and person.panic_time <= 0.0 and not person.is_down:
				rec["sent"] = now
				rec["far"] = maxf(float(rec["far"]), LEAVER_AWAY)
				person.speed_factor = 1.0
				person.move_to(door + (house.door_normal as Vector3) * 0.4)
			elif not house_ok or (int(rec["sent"]) > 0 and now - int(rec["sent"]) > LEAVER_TIMEOUT_MS):
				done = true
			elif int(rec["sent"]) == 0 and not door_ok:
				rec["sent"] = now   # versiegelt: die Uhr läuft trotzdem (LEAVER_TIMEOUT_MS), dann geht er auch im Bild
		if done:
			_finish_leaver(person, rec)


## Pausengänger geht: Rekruten werden geparkt (stehen beim nächsten Besuch wieder da), alle anderen verlassen die Welt wie beim
## Auszug – ohne Strich auf der Liste der Verlorenen.
func _finish_leaver(person, rec: Dictionary) -> void:
	_leavers.erase(person)
	if not is_instance_valid(person):
		return
	BreakRoles.unregister(person)
	if int(rec["slot"]) == LEAVER_STAFF_RECRUIT and not person.is_dead:
		_park_recruit(person)
		return
	_interiors.unwatch(person)
	_crowd.remove_person(person)


## Hat das Haus KEINE offene Straßentür (building_interiors.all_sealed, siehe Kopf)? Älterer Kern ohne die Abfrage: nein.
func _shut(entry) -> bool:
	return entry != null and _interiors != null and _interiors.has_method("all_sealed") and bool(_interiors.all_sealed(entry))


## Sieht ihn jemand? Kamera-Pivot oder ein lebender Agent näher als LEAVER_GONE
func _near_view(at: Vector3) -> bool:
	var host := get_parent()
	var rig = host.get("camera_rig") if host != null else null
	if rig != null and is_instance_valid(rig) and _flat((rig as Node3D).global_position, at) <= LEAVER_GONE:
		return true
	if Views.extra_count() > 0 and Views.near_extra_pivot(at, LEAVER_GONE):   # Multiplayer Stufe 0: Zusatz-Pivots
		return true
	if _squad != null:
		for agent in Squads.all_agents():   # Multiplayer Stufe 0: Agenten aller Trupps
			if is_instance_valid(agent) and agent.is_alive() and _flat(agent.global_position, at) <= LEAVER_GONE:
				return true
	return false
