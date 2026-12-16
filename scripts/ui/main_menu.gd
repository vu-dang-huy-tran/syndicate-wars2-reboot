extends CanvasLayer
## main_menu.gd – DAS HAUPTMENÜ ALS HOLO-PROJEKTOR (Nutzerwünsche 2026-10-05: „das Menü ist grafisch wie ein PROJEKTOR
## aufgebaut“, „eine USER-Auswahl“, „mit Geld kauft man im Menü Waffen“, „ich spiele eine KAMPAGNE: EuroCorp oder die
## Church of the New Epoch, die Missionen darin sind LINEAR“).
##
## main.gd hängt es ein, bevor irgendetwas gebaut wird, und wartet auf das Signal chosen. Die Stadt entsteht erst
## danach (für eine Mission mit deren Eingriffen) – das Menü kostet also nur sich selbst. main.gd gibt es vor dem Stadtbau
## frei; damit verschwindet auch das 3D-Büro der Bühne samt seinem SubViewport.
##
## EINE BÜHNE FÜR ALLES: Eine HoloStage (scripts/ui/holo/) trägt Hintergrund (EuroCorp: das 3D-Büro mit dem Projektor auf
## dem Schreibtisch; Kirche: die Kristallpyramide), Uhr, Umgebungsschleife und alle SEITEN. Ein Seitenwechsel lässt die
## alten Kästen zusammenklappen und baut die neuen gestaffelt vom Projektor aus auf. Seiten:
##   profiles   Nutzerwahl (profile_select.gd) – zuerst, wenn kein gültiges Profil aktiv ist; sonst über SWITCH USER
##   main       Projektorkonsole mit Einsatzwahl, Globus und letztem Auftrag
##   campaigns  zwei große Kampagnenkarten (Fraktionsfarbe, Fortschritt „3 / 8“, nächste Mission)
##   campaign   die Kette einer Kampagne (campaign_screen.gd) – Hintergrund in der Fraktion der Kampagne
##   missions   die Einzelmissionen (campaign_screen.gd ohne Kampagne)
##   briefing   briefing_screen.gd (Hintergrund in der Fraktion der Mission); ACCEPT MISSION meldet chosen mit der Ausrüstung
##   settings   settings_screen.gd (eigene Arbeitspakete, zur Laufzeit
##              geladen: fehlt eine Datei noch oder lässt sie sich nicht laden, steht eine Seite „OFFLINE“ mit BACK da).
##   multiplayer · lobby   Multiplayer Stufe 1 (2026-11-17): net_menu.gd (HOST GAME / JOIN GAME) und net_lobby.gd
##              (Spielerliste, Fraktion, READY, START GAME) – zur Laufzeit geladen wie settings (_build_net_page).
##              Seitenvertrag: Signale back, open_lobby, start_game; setup(stage, args); before_back() – das Menü ruft es
##              in _pop_from, BEVOR die Seite den Stapel verlässt (BACK-Knopf UND Esc), denn nur dort steht fest, dass der
##              Spieler zurückgeht: Beim Weitergehen MULTIPLAYER → LOBBY verlässt die Seite den Baum ebenfalls. Die
##              Netz-Sitzung (/root/NetSession, scripts/net/net_session.gd) lädt erst die Seite MULTIPLAYER – ohne sie
##              berührt das Menü kein Netzskript. START in der Lobby meldet chosen {"mode": "net"} nach der Kamerafahrt.
## KEIN CYBER LAB MEHR IM MENÜ (Nutzer 2026-10-12: „zieh das aus dem Menü um“): Körper-Modifikationen gibt es nur noch in
## einem CYBER-LAB-Gebäude der Stadt (scripts/world/cyber_labs.gd, Inventarfenster weapon_picker.gd). cyber_lab.gd bleibt
## als Bibliothek (Hologrammkörper, Stufenpunkte, Texte) für das Inventar stehen; ein alter Auftrag {"open": "lab"} öffnet
## einfach die Hauptseite.
## Zurück (◀ BACK, Esc) geht den Weg zurück, den man gekommen ist (_stack). Seiten fangen Esc selbst ab, wenn sie mehr
## wissen (Briefing, Namenseingabe); was keine Seite verbraucht, landet in _unhandled_input und geht hier zurück.
##
## GESPERRTES STARTET NIE: Eine Kampagnenmission öffnet ihr Briefing nur, wenn Profiles.is_unlocked sie freigibt – auch
## über den Auftrag open (NEXT MISSION ▶ am Missionsende).
##
## AUFTRAG open (Session.main_menu(tree, open), main.gd reicht ihn als open_hint durch):
##   {"open": "briefing", "path"}               Briefing dieser Mission; dahinter ihre Kette bzw. die Einzelmissionen
##   {"open": "campaign", "campaign", "path"}   Kette einer Kampagne (path: Eintrag mit dem Fokus)
##   {"open": "missions", "path"}               Einzelmissionen
##   {"open": "campaigns" | "settings" | "profiles"}
##   {"open": "multiplayer", "notice"}          Seite MULTIPLAYER; notice = rote Zeile (z. B. "CONNECTION LOST") –
##                                              Multiplayer Stufe 1 (2026-11-17), nach einer Partie bzw. Verbindungsende
##   {"open": "lobby"}                          Multiplayer Stufe 4 (2026-11-18): Rückkehr aus einer Partie (BACK TO LOBBY,
##                                              RESTART) – steht die Netz-Sitzung in der Lobby, direkt dorthin (Stapel main →
##                                              multiplayer → lobby, ohne Kamerafahrt); sonst die Seite MULTIPLAYER, die den
##                                              Grund aus NetSession.last_notice zeigt
##   (alles andere, auch das frühere "lab": die Hauptseite)
## Ohne Auftrag kehrt das Menü dorthin zurück, wo die letzte Mission gestartet wurde (Engine-Meta RETURN_META, beim
## Öffnen gelesen und gelöscht): Wer eine Kampagne spielt, steht nach dem Einsatz wieder vor ihrer Kette.
##
## EINSATZSTART MIT KAMERAFAHRT (Nutzerwunsch 2026-10-05: „wenn ich die Mission starte, soll mit dem Hintergrund noch
## was Cooles passieren“): ACCEPT MISSION und FREE ROAM melden chosen erst nach launch_sequence.gd (≈ 3 s: Rahmen ziehen
## sich in den Projektor, die Lagekarte wächst als 3D-Hologramm über dem Schreibtisch, die Kamera stürzt hinein, Blitz,
## Übergabe ans erste Bild des Verbindungsschirms; Klick/Taste überspringt). MISSION EDITOR und QUIT gehen sofort.
## launch_cinematic = false schaltet die Fahrt ab (Tests).
##
## VORHANG UND EINSCHALTEN (Nutzerwunsch 2026-10-05: „alles muss super smooth ineinander laufen“): Jeder Szenenwechsel
## läuft über den Vorhang (transition_curtain.gd) – das Menü erscheint also hinter einem deckenden Vorhang, beim
## Programmstart deckt es selbst einen. Erst wenn die Bühne steht (POWER_MIN_FRAMES ruhige Bilder, gemessen nach der
## Uhr; das erste Bild des 3D-Büros übersetzt Shader), hebt es ihn, fährt den Projektor hoch (stage.power_up, falls die
## Bühne das kann) und baut die erste Seite aus dem Projektor auf – bis dahin wartet sie (FIRST_HOLD), sonst stünde
## sie schon halb, wenn der Vorhang aufgeht. MISSION EDITOR und QUIT ziehen die Rahmen ein und lassen den Vorhang fallen,
## bevor chosen kommt – kein harter Schnitt in den Editor oder aus dem Programm.
##
## Jede Mission wird beim Aufbau EINMAL geladen und zusammengefasst (MissionData.load_file + BriefingData.summary, je
## ein paar Millisekunden; beim ersten Objekt einmal ~0,1 s für den Objektkatalog). Listen und Akten brauchen
## Bedrohung, Deckname und Lohn ohnehin, und das Menü steht vor dem ersten Bild – dort fällt die Zeit nicht auf.
##
## PARTEIEN + GEFUEHL (E2) (2026-11-23), Vertrag scratchpad e2/VERTRAG.md 4.2 (KONZEPT 7.1/7.2): Eintrag VS PC (Knoten Entry_vs_pc)
## unter FREE ROAM – eine LOKALE Sitzung ohne Netz: Sitzungsskript per load(), ensure, host_local(Fraktion aus profiles.cfg [game]
## faction), dann die Seite LOBBY mit args.local (net_lobby.gd). Fehlt das Skript, steht oben kurz VS PC UNAVAILABLE. Rückkehr aus
## einer VS-PC-Partie in die Lobby ({"open": "lobby"}, lokale Sitzung in LOBBY): Stapel Hauptseite → Lobby (ohne MULTIPLAYER);
## BACK/Esc verlässt die Sitzung. Ein Eintrag mehr samt Gruppenabstand (+58 px) – ENTRY_GAP 8 → 4, damit die Liste bei
## 1152 × 648 im Kasten bleibt (gerechnet: 10 × 38 + 3 × 4 + 12 × 6 = 464 ≤ ≈ 471 px Inhalt). Akten CAMPAIGN und SINGLE MISSIONS
## tragen den Fakt POLICE CHECKS · RANDOM (Modes.police_checks(Modes.CAMPAIGN), feste Zeile von E-R), MULTIPLAYER den neuen Satz.
##
## Hauptseite: Einsätze links, Tischprojektion in der Mitte, Einsatzspeicher rechts. Die Konsole bleibt auf
## ultrabreiten Monitoren mittig. Klick auf Name oder Guthaben öffnet die Dienstakte. PLAY AGAIN liest Profiles.last_match (Trupp
## SITZUNG, abgesichert über die Methodenliste) und startet je Art: VS PC direkt (host_local + apply_setup + START, sonst die Lobby
## mit Grund), Mehrspieler-Host (host + apply_setup, Stapel main → multiplayer → lobby), Kampagne (Briefing der nächsten Mission),
## FREE ROAM. Gemerkt wird hier FREE ROAM (Start) und die Kampagne (ACCEPT MISSION); VS PC/Host merkt die Sitzung bei START.
##

signal chosen(choice: Dictionary)

const HoloStage = preload("res://scripts/ui/holo/holo_stage.gd")
const HoloBox = preload("res://scripts/ui/holo/holo_box.gd")
const HoloButton = preload("res://scripts/ui/holo/holo_button.gd")
const HoloLabel = preload("res://scripts/ui/holo/holo_label.gd")
const HoloSounds = preload("res://scripts/ui/holo/holo_sounds.gd")
const HoloStyle = preload("res://scripts/ui/holo/holo_style.gd")
const MissionData = preload("res://scripts/mission/mission_data.gd")
const BriefingData = preload("res://scripts/mission/briefing_data.gd")
const BriefingScreen = preload("res://scripts/ui/briefing_screen.gd")
const Profiles = preload("res://scripts/mission/profiles.gd")
const PlayerFaction = preload("res://scripts/data/player_faction.gd")
const Modes = preload("res://scripts/data/modes.gd")   # EIN REGELWERK (E-R) (2026-11-23): POLICE CHECKS für FREE ROAM (RANDOM/ON_CAUSE)
const Shop = preload("res://scripts/data/shop.gd")
## MENUE-MIX (2026-11-24): Zeichenbausteine (Kartenskizze und Wappen) – Datei von Trupp SITZUNG, nur Zeichnen
const Art = preload("res://scripts/ui/lobby_art.gd")
## campaign_screen.gd ist zugleich die Bausteinkiste aller Menüseiten (Kit.page_frame, Kit.header_box …)
const CampaignScreen = preload("res://scripts/ui/campaign_screen.gd")
const Kit = preload("res://scripts/ui/campaign_screen.gd")
const ProfileSelect = preload("res://scripts/ui/profile_select.gd")
const GraphicsSettings = preload("res://scripts/render/graphics_settings.gd")
const LaunchSequence = preload("res://scripts/ui/holo/launch_sequence.gd")
const TransitionCurtain = preload("res://scripts/ui/transition_curtain.gd")

## Seiten anderer Arbeitspakete: per Pfad statt preload – sie entstehen parallel, und eine fehlende oder kaputte Datei
## darf das Menü nicht mitreißen (preload bräche schon beim Laden dieses Skripts ab)
## Multiplayer Stufe 1 (2026-11-17): auch die beiden Netz-Seiten – das Menü lädt sie (und mit ihnen die Netz-Sitzung) erst,
## wenn jemand MULTIPLAYER öffnet; der Einzelspieler lädt kein Netzskript
const PAGE_SCRIPTS := {"settings": "res://scripts/ui/settings_screen.gd",
	"multiplayer": "res://scripts/ui/net_menu.gd", "lobby": "res://scripts/ui/net_lobby.gd"}
const PAGE_TITLES := {"settings": "SETTINGS", "multiplayer": "MULTIPLAYER", "lobby": "LOBBY"}
## Knotenname der Netz-Sitzung unter /root (net_session.gd NODE_NAME) – nur gelesen, ohne das Skript zu laden
const NET_NODE := "NetSession"
## Gemerkter Port der Seite MULTIPLAYER (profiles.cfg [game], net_menu.gd) – die Akte von MULTIPLAYER zeigt ihn
const NET_PORT_SETTING := "mp_port"
const NET_DEFAULT_PORT := 7777   # Spiegel von net_session.gd DEFAULT_PORT
const NET_ST_LOBBY := 3          # Spiegel von net_session.gd ST_LOBBY (Multiplayer Stufe 4: Rückkehr in die Lobby)
## PARTEIEN + GEFUEHL (E2) (2026-11-23): VS PC – Sitzungsskript nur per load() (der Einzelspieler lädt es nie), Text bei Fehlschlag
const NET_SESSION_PATH := "res://scripts/net/net_session.gd"
const TXT_VS_PC_MISSING := "VS PC UNAVAILABLE – NETWORK SCRIPTS MISSING"
## Wohin das Menü nach einem Einsatz zurückkehrt (siehe Kopf) – eigener Schlüssel neben session.gd META
const RETURN_META := "sw2_menu_return"
## Fraktion für FREE ROAM in profiles.cfg [game] (nicht im Profil: gilt für jeden Nutzer dieses Rechners)
const FACTION_SETTING := "faction"
## EIN REGELWERK (E-R) (2026-11-23), Vertrag scratchpad er/VERTRAG.md 2.5 M10: POLICE CHECKS für FREE ROAM – gespeichert wie die
## Fraktion (profiles.cfg [game] police_checks), beim Start von FREE ROAM als Engine-Meta POLICE_META (main._police_pick liest sie;
## ob die Wahl gilt, sagt Modes.police_checks – in der Kampagne immer RANDOM). MENUE-MIX (2026-11-24): FreePolice unter der Einsatzwahl.
const POLICE_SETTING := "police_checks"
const POLICE_META := "sw2_police_checks"
## [Wert, Wort, Satz (Tooltip), kurzer Satz (Hinweiszeile, MENUE-MIX)]
const POLICE_ITEMS := [[Modes.POLICE_RANDOM, "RANDOM", "Patrols stop and scan your agents at random – as in the campaign.",
		"PATROLS SCAN YOUR AGENTS AT RANDOM"],
	[Modes.POLICE_ON_CAUSE, "ON CAUSE", "Police only scan agents who are suspicious or wanted, or who run with a weapon drawn.",
		"ONLY SUSPICIOUS, WANTED OR ARMED RUNNERS"]]
## Letzter angenommener Einsatz je Nutzer (+ Profil-Kennung) in profiles.cfg [game]: {path, time}. Das Profil selbst
## merkt sich nur Siege und Versuche – die Dienstakte der Hauptseite will aber auch „zuletzt gespielt“ zeigen
const LAST_MISSION_SETTING := "last_mission_"
## Esc gleich nach einem Seitenwechsel zählt nicht – sonst sprängen zwei schnelle Esc zwei Seiten zurück, bevor die
## erste überhaupt steht. In Bildzeit gezählt (wie der Aufbau der Kästen), nicht in Uhrzeit: Ein langes erstes Bild
## (Aufbau der Seite) verbrauchte die Sperre sonst, bevor man etwas sieht.
const NAV_COOLDOWN := 0.26
## EINSCHALTEN (siehe Kopf): mindestens so viele Bilder abwarten, dann das erste, das schneller als POWER_SMOOTH_MS war –
## spätestens nach POWER_MAX_FRAMES. Die erste Seite wartet so lange (FIRST_HOLD = „bis auf Weiteres“) und beginnt
## FIRST_LEAD nach dem Heben, wenn der Projektor schon anläuft.
const POWER_MIN_FRAMES := 3
const POWER_SMOOTH_MS := 50.0
const POWER_MAX_FRAMES := 45
const FIRST_HOLD := 3600.0
const FIRST_LEAD := 0.3
## MISSION EDITOR / QUIT: so lange fällt der Vorhang, während die Rahmen in den Projektor zurückgehen
const LEAVE_DROP := 0.4
## Kurzer roter Hinweis in der Hinweiszeile der Hauptseite (leere SINGLE MISSIONS, VS PC fehlt) – so lange wie die Meldung der
## Kettenseite
const FLASH_TIME := 2.6

const CommandKey = preload("res://scripts/ui/holo/command_key.gd")
const GlobeShader = preload("res://scripts/ui/holo/command_globe.gdshader")
const CONSOLE_SIZE := Vector2(1152,648)
const HEAD_H := 56.0
const RECORD_W := 560.0
const HINT_RATE := 420.0             # die Hinweiszeile tippt schnell (Zeichen je Sekunde), ohne Tippton
const OPERATIONS := {"campaign": "CAMPAIGN", "vs_pc": "VS PC", "multiplayer": "MULTIPLAYER",
	"onslaught": "ONSLAUGHT", "free": "FREE ROAM"}
const UTILITIES := {"missions": "MISSIONS", "settings": "SETTINGS", "editor": "EDITOR", "quit": "QUIT"}
const BASE_IDLE := Color(0.55, 0.52, 0.75, 0.55)   # Basis der Skizze ohne Team
const GEAR_EQUAL := "equal"
## Vorschlag ohne letzte Partie (NEW HERE?): VS PC mit der Vorgabe der Sitzung (host_local: TYCHO DUEL, 1 VS 1, CPU EASY)
const SUGGEST_MAP := "TYCHO DUEL"
const SUGGEST_KEY := "tycho_duel"
const TXT_MP_MISSING := "MULTIPLAYER UNAVAILABLE – NETWORK SCRIPTS MISSING"
const TXT_AGAIN_MAP := "LAST MAP NOT FOUND – CHOOSE A MAP"
const TXT_AGAIN_GEAR := "OWN GEAR – CHECK YOUR SQUAD, THEN START"
const TXT_NO_SINGLES := "NO SINGLE MISSIONS ON FILE – SAVE ONE IN THE MISSION EDITOR WITHOUT A CAMPAIGN"
const HINT_RECORD := "SERVICE RECORD  ·  CLICK USER OR CREDITS"
# --- ONSLAUGHT (2026-11-24): Wellenmodus im Hauptmenü (Vertrag scratchpad onslaught/VERTRAG.md 8) ---
const ONS_RULE := "onslaught"                 # Schnappschuss/Karteneintrag "rule"
const ONS_MAP_KEY := "drop_yard"              # Spiegel NetMaps.ONS_DEFAULT_KEY – Bestwert des Chips (DROP YARD, jede Spielerzahl)
const TXT_ONS_HINT := "ENDLESS WAVES ON DROP YARD  ·  PLAY SOLO OR HOST A CO-OP GAME IN MULTIPLAYER"
const TXT_ONS_TIP := "ONSLAUGHT – hold out against endless waves on DROP YARD. Every kill counts. Every agent starts with a long range rifle and a medikit; a shuttle drops medikits and special weapons after every wave; every fifth wave is a boss wave. It ends when your last agent falls – or when you end the run. Solo here, or host it under MULTIPLAYER for up to 3 friends."
const TXT_ONS_MISSING := "DROP YARD NOT FOUND – PICK AN ONSLAUGHT MAP"
## Ein Satz je Eintrag für die Hinweiszeile (MainHint) – die langen Erklärungen stehen im Tooltip (_tip_for)
const MAIN_HINTS := {
	"vs_pc": "YOU AGAINST UP TO THREE COMPUTER SYNDICATES – PICK MAP, TEAMS AND HOW HARD THEY PLAY",
	"multiplayer": "HOST OR JOIN OVER YOUR NETWORK OR BY IP – CO-OP OR VERSUS, UP TO FOUR PLAYERS",
	"campaign": "FIGHT FOR EUROCORP OR THE CHURCH OF THE NEW EPOCH – MISSIONS UNLOCK ONE BY ONE",
	"free": "THE OPEN CITY – START WITH A BLADE, DESTROY THE MILITIA BARRACKS  ·  J JOBS  ·  H HQ",
	"missions": "STAND-ALONE OPERATIONS FROM THE MISSION EDITOR – PLAY THEM IN ANY ORDER",
	"settings": "GRAPHICS, SOUND AND CONTROLS – SAVED AT ONCE",
	"editor": "BUILD YOUR OWN OPERATIONS AND CAMPAIGNS",
	"quit": "LEAVE THE CITY",
	"switch": "SWITCH TO ANOTHER USER OR CREATE A NEW ONE",
}
## Lange Erklärungen (früher die Akte rechts) – Tooltip der Einsätze und Werkzeuge
const MAIN_TIPS := {
	"campaign": "Fight for EuroCorp or for the Church of the New Epoch. Campaign missions unlock one after another – win one to open the next.",
	"missions": "Stand-alone operations, playable in any order. Each one names the faction you play.",
	"missions_none": "No single missions on file yet. Every mission you save in the MISSION EDITOR without a campaign appears here – a stand-alone operation, playable in any order.",
	"free": "The open city, no briefing. Your four agents start with nothing but an MD-9 blade – take weapons from the fallen or buy them in the city. One standing order: DESTROY THE MILITIA BARRACKS. Press J for jobs, H for your HQ. Your agents keep their upgrades – install more in a CYBER LAB in the city.",
	"vs_pc": "Your syndicate against up to three computer syndicates. Pick the map, the teams and how hard each opponent plays – EASY, MEDIUM, HARD, IMPOSSIBLE or IMPOSSIBLE+. 1 vs 1, 2 vs 2, 1 vs 3 or free for all.",
	"multiplayer": "Play together over your local network or by IP address. CO-OP: both squads fight on one side – in the open city or in a mission. VERSUS: up to four squads in any teams – computer players fill free slots. One player hosts and picks the map – the other joins with the host's address. Every player keeps their own credits and progress.",
	"settings": "Graphics, sound and controls. Changes are saved at once – sound is heard at once, graphics apply when the city is built.",
	"switch": "Switch to another user or create a new one – every user keeps their own credits, weapons, upgrades and progress.",
	"editor": "Build your own operations: place units, weapons and zones, script objectives, rules and cutscenes, write the briefing – and add missions to a campaign.",
	"quit": "Leave the city.",
}

## Auftrag aus Session.main_menu (main.gd setzt ihn vor add_child)
var open_hint: Dictionary = {}
## Kamerafahrt ins Hologramm vor dem Einsatz (siehe Kopf)
var launch_cinematic := true

var _root: Control
var _stage: HoloStage
var _stack: Array[Dictionary] = []   # Weg durch die Seiten: {kind, args}; der letzte Eintrag ist die gezeigte Seite
var _page: Control
var _kind := ""
var _done := false
var _pending := false                # ein Seitenwechsel ist schon unterwegs (Doppelklick)
var _nav_cool := 0.0                 # Restzeit der Esc-Sperre nach einem Seitenwechsel (s)
var _focus_target: Control           # Fokus nach dem Zeigen (Seiten ohne focus_default)
var _missions := {}                  # Pfad -> {data, summary} (beim Aufbau einmal geladen)
var _summaries := {}                 # Pfad -> summary
var _mission_count := 0
var _chains := {}                    # Kampagne -> Profiles.campaign_missions
var _singles: Array[Dictionary] = []
var _free_faction := PlayerFaction.DEFAULT
var _free_police := Modes.POLICE_RANDOM   # EIN REGELWERK (E-R) (2026-11-23): POLICE CHECKS für FREE ROAM
var _powered := false                # Vorhang gehoben, Projektor eingeschaltet (einmal je Menü, siehe Kopf)
var _power_frames := 0
var _power_tick := 0                 # Uhrzeit des letzten Bildes beim Warten aufs Einschalten (µs)

# Hauptseite (bei jedem Zeigen neu gebaut) – MENUE-MIX (2026-11-24)
var _entries := {}                   # Eintrag -> HoloButton (Einsätze, Werkzeuge, "again" = PlayAgainButton, "switch")
var _tools_row: HBoxContainer = null
var _again := {}                     # was PLAY AGAIN zeigt und startet (_again_info)
var _again_button: HoloButton = null
var _record_panel: HoloBox = null    # SERVICE RECORD (Klick auf USER/CREDITS)
var _record_shade: Control = null    # unsichtbare Fläche hinter dem RecordPanel: Klick daneben schließt es
var _free_crest: Art.Crest = null       # Wappen im Fraktionsschalter FreeFaction
var _free_tag: HoloLabel = null      # Fraktionsname im Schalter FreeFaction
var _police_tag: HoloLabel = null    # Wert im Chip FreePolice
var _hint: HoloLabel = null          # MainHint: ein Satz zum gemeinten Element, rot kurz Meldungen (_flash_main)
var _hint_focus := ""                # Satz des Elements mit Fokus (Rückfall, wenn die Maus einen Chip verlässt)
var _hint_text := ""                 # gerade gewünschter Satz (steht wieder da, wenn die rote Meldung abläuft)
var _hint_red := false
var _hint_flash := 0                 # Zähler: nur die jüngste Meldung stellt die Zeile zurück


func _init() -> void:
	name = "MainMenu"
	layer = 150


func _ready() -> void:
	# Gespeichertes VOLLBILD/VSYNC schon im Menü (nicht erst beim ersten Stadtbau); ohne Datei passiert nichts, und
	# was schon so steht, wird nicht umgeschaltet
	GraphicsSettings.apply_display()
	# Hinter dem Vorhang aufbauen: Nach einem Szenenwechsel steht er schon, beim Programmstart deckt ihn das Menü selbst.
	# hold: Das Menü hebt ihn selbst, sobald die Bühne steht (_power_up) – das Selbst-Heben des Vorhangs käme sonst bei
	# einem zähen ersten Büro-Bild womöglich zuerst und deckte eine Bühne ohne Seiten auf.
	if not TransitionCurtain.is_down(get_tree()):
		TransitionCurtain.drop(get_tree(), 0.0)
	TransitionCurtain.hold(get_tree())
	_root = Control.new()
	_root.name = "Root"
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_stage = HoloStage.new()
	_root.add_child(_stage)
	_load_missions()
	_free_faction = PlayerFaction.sanitize(Profiles.get_setting(FACTION_SETTING, PlayerFaction.DEFAULT))
	_free_police = _sanitize_police(Profiles.get_setting(POLICE_SETTING, Modes.POLICE_RANDOM))   # EIN REGELWERK (E-R) (2026-11-23)
	# Die Rückkehr-Marke immer verbrauchen – auch wenn ein Auftrag sie übertrumpft, gilt sie nur für EIN Öffnen
	var back_to := _take_return()
	_start(open_hint if not open_hint.is_empty() else back_to)


## Alle Missionen einmal laden und zusammenfassen; dazu die beiden Ketten und die Einzelmissionen in der Reihenfolge,
## die auch Profiles.next_mission benutzt
func _load_missions() -> void:
	for mission: Dictionary in MissionData.list_missions():
		if mission.has("error"):
			continue   # kaputte Datei (kein gültiges JSON): nur der Editor zeigt sie, spielen lässt sie sich nicht
		var path := str(mission["path"])
		var data := MissionData.load_file(path)
		if data.is_empty():
			continue
		var summary := BriefingData.summary(data)
		_missions[path] = {"data": data, "summary": summary}
		_summaries[path] = summary
	_mission_count = _missions.size()
	for key: String in PlayerFaction.CAMPAIGN_KEYS:
		_chains[key] = Profiles.campaign_missions(key)
	_singles = Profiles.single_missions()


static func _take_return() -> Dictionary:
	if not Engine.has_meta(RETURN_META):
		return {}
	var value: Variant = Engine.get_meta(RETURN_META)
	Engine.remove_meta(RETURN_META)
	return value if value is Dictionary else {}


## Erste Seite: ohne Nutzer die Nutzerwahl (ein Auftrag verfällt dann), sonst die Hauptseite – und darüber gestapelt,
## was der Auftrag verlangt. Gezeigt wird nur die oberste; die darunter entstehen erst beim Zurückgehen.
func _start(hint: Dictionary) -> void:
	_stack.clear()
	if Profiles.active().is_empty():
		_stack.append({"kind": "profiles", "args": {"can_back": false}})
		_show_top()
		return
	_stack.append({"kind": "main", "args": {}})
	var open := str(hint.get("open", ""))
	var path := str(hint.get("path", ""))
	match open:
		"briefing":
			if not _route_briefing(path):
				_flash_top("LOCKED – WIN THE MISSION BEFORE IT FIRST" if _missions.has(path) else "MISSION NOT FOUND")
		"campaign":
			var campaign := PlayerFaction.sanitize_campaign(hint.get("campaign", _campaign_of(path)))
			if campaign != "":
				_stack.append({"kind": "campaigns", "args": {"focus": campaign}})
				_stack.append({"kind": "campaign", "args": {"campaign": campaign, "focus": path}})
		"missions":
			_stack.append({"kind": "missions", "args": {"focus": path}})
		"campaigns", "settings":
			_stack.append({"kind": open, "args": {}})
		"profiles":
			_stack.append({"kind": "profiles", "args": {"can_back": true}})
		"multiplayer":
			# Multiplayer Stufe 1 (2026-11-17): nach einer Partie bzw. Verbindungsende zurück auf die Seite MULTIPLAYER, der
			# Grund (CONNECTION LOST …) steht dort als rote Zeile
			_stack.append({"kind": "multiplayer", "args": {"notice": str(hint.get("notice", ""))}})
		"lobby":
			# Multiplayer Stufe 4 (2026-11-18): BACK TO LOBBY / RESTART – dieselbe Sitzung steht in der Lobby: direkt dorthin,
			# MULTIPLAYER darunter (LEAVE und Esc führen dorthin). Ohne Sitzung in der Lobby: MULTIPLAYER, die Seite liest den
			# Grund selbst aus NetSession.last_notice.
			# PARTEIEN + GEFUEHL (E2) (2026-11-23): lokale Sitzung (VS PC) – Hauptseite → Lobby ohne MULTIPLAYER; steht sie nicht
			# (mehr) in der Lobby, bleibt es bei der Hauptseite
			if _session_is_local():
				if _net_in_lobby():
					_stack.append({"kind": "lobby", "args": {"returned": true, "local": true}})
			else:
				_stack.append({"kind": "multiplayer", "args": {}})
				if _net_in_lobby():
					_stack.append({"kind": "lobby", "args": {"returned": true}})
		# Jeder andere Auftrag – auch "lab" (die Menüseite gibt es nicht mehr, Nutzer 2026-10-12) – endet auf der Hauptseite
	_show_top()


## Stapel bis zum Briefing einer Mission: Hauptseite → Kampagnenkarten → Kette (bzw. Einzelmissionen) → Briefing.
## false (Briefing NICHT gestapelt): Mission unbekannt oder gesperrt – dann endet der Weg bei der Liste.
func _route_briefing(path: String) -> bool:
	var campaign := _campaign_of(path)
	if campaign != "":
		_stack.append({"kind": "campaigns", "args": {"focus": campaign}})
		_stack.append({"kind": "campaign", "args": {"campaign": campaign, "focus": path}})
	else:
		_stack.append({"kind": "missions", "args": {"focus": path}})
	if not _missions.has(path) or not _can_play(path):
		return false
	_stack.append({"kind": "briefing", "args": {"path": path, "mail": "new"}})
	return true


## Meldung auf der obersten (noch nicht gebauten) Seite – die Kettenseite zeigt sie in ihrer Fußzeile
func _flash_top(text: String) -> void:
	if not _stack.is_empty():
		(_stack[-1]["args"] as Dictionary)["flash"] = text


func _campaign_of(path: String) -> String:
	var summary: Dictionary = _summaries.get(path, {}) if _summaries.get(path) is Dictionary else {}
	return PlayerFaction.sanitize_campaign(summary.get("campaign", ""))


## Multiplayer Stufe 4 (2026-11-18): Steht eine Netz-Sitzung in der Lobby? Nur über ihren Knoten gelesen – das Menü lädt
## dafür kein Netzskript (ohne Sitzung gibt es den Knoten nicht).
func _net_in_lobby() -> bool:
	if not is_inside_tree():
		return false
	var net: Node = get_tree().root.get_node_or_null(NET_NODE)
	return net != null and not net.is_queued_for_deletion() and int(net.get("state")) == NET_ST_LOBBY


## PARTEIEN + GEFUEHL (E2) (2026-11-23): Ist die Sitzung eine lokale (VS PC, Feld local der Sitzung)? Nur über den Knoten gelesen.
func _session_is_local() -> bool:
	if not is_inside_tree():
		return false
	var net: Node = get_tree().root.get_node_or_null(NET_NODE)
	return net != null and not net.is_queued_for_deletion() and net.get("local") == true


## Darf diese Mission aus dem Menü gestartet werden? Einzelmissionen immer, Kampagnenmissionen nur freigeschaltet.
func _can_play(path: String) -> bool:
	if not _missions.has(path):
		return false
	var campaign := _campaign_of(path)
	if campaign == "":
		return true
	var chain: Array = _chains.get(campaign, []) if _chains.get(campaign) is Array else []
	for i in chain.size():
		if str((chain[i] as Dictionary).get("path", "")) == path:
			return Profiles.is_unlocked(Profiles.active(), campaign, i, chain)
	return false


# ==============================================================================
#  SEITENWECHSEL
# ==============================================================================

## Oberste Seite des Stapels bauen und zeigen. Seiten anderer Arbeitspakete werden erst eingehängt und dann eingerichtet
## ("late"): Manche brauchen den Baum schon in setup (Ton, Bühne). Danach baut die Bühne sie gestaffelt auf – nach dem
## Zusammenklappen der alten Seite.
func _show_top() -> void:
	_pending = false
	if _done or _stack.is_empty():
		return
	var top: Dictionary = _stack[-1]
	var kind := str(top["kind"])
	var args: Dictionary = top["args"]
	_focus_target = null
	var built := _build_page(kind, args)
	if _done:
		return   # die Seite hat schon gewählt (nicht lesbare Mission -> main.gd)
	var page: Control = built.get("page") as Control if built.get("page") is Control else null
	if page == null:
		# Nicht baubar (gesperrt, verschwunden): einen Schritt zurück statt einer leeren Bühne
		_stack.pop_back()
		if not _stack.is_empty():
			_show_top()
		return
	_kind = kind
	_page = page
	_stage.set_faction(str(built.get("faction", PlayerFaction.DEFAULT)))
	var had_page := _stage.current_page() != null
	# MENUE-MIX (2026-11-24), „Lobby sofort“: eine Sofort-Seite ersetzt die alte ohne Zusammenklappen – sonst stünde die Lobby
	# über dem noch sichtbaren Hauptmenü. SCHNELLER LASER (2026-11-25): Die Lobby baut sich dabei wieder per Laser auf, sofort
	# ab dem Klick und schnell (HoloStyle.FAST_*); die Daten liegen durch das Vorlesen schon bereit.
	_stage.show_page(page, not HoloStyle.is_instant(page))
	var late: Variant = built.get("late")
	if late is Callable and (late as Callable).is_valid():
		(late as Callable).call()
		_stage.appear_all(page, HoloStyle.VANISH_TIME if had_page else 0.0)
	if not _powered:
		_stage.appear_all(page, FIRST_HOLD)   # wartet aufs Einschalten (_power_up)
	_nav_cool = NAV_COOLDOWN
	set_process(true)
	if page.has_method("focus_default"):
		page.call("focus_default")
	elif _focus_target != null and is_instance_valid(_focus_target) and _focus_target.is_inside_tree():
		_focus_target.grab_focus()


func _build_page(kind: String, args: Dictionary) -> Dictionary:
	match kind:
		"profiles":
			return {"page": _build_profiles(args)}
		"main":
			return {"page": _build_main(args)}
		"campaigns":
			return {"page": _build_campaigns(args)}
		"campaign", "missions":
			return _build_chain(kind, args)
		"briefing":
			return _build_briefing(args)
		"settings":
			return _build_foreign(kind, args)
		"multiplayer", "lobby":
			return _build_net_page(kind, args)
	return {}


## Vorwärts – aus einem Knopf-Signal heraus erst im nächsten Schritt (der Knopf steckt mitten in seiner Eingabe), und
## nur einmal, auch bei einem Doppelklick
func _navigate(kind: String, args: Dictionary = {}) -> void:
	if _done or _pending:
		return
	_pending = true
	_push.call_deferred(kind, args)


func _push(kind: String, args: Dictionary) -> void:
	if _done:
		return
	_stack.append({"kind": kind, "args": args})
	_show_top()


## Eine Seite meldet back (Knopf oder ihr eigenes Esc): im nächsten Schritt eine Seite zurück. Nie verworfen – die Seite
## hat sich dann schon für erledigt erklärt und meldete kein zweites Mal.
func _on_page_back(page: Control) -> void:
	_pop_from.call_deferred(page)


func _pop_from(page: Control) -> void:
	if _done or page != _page or _stack.size() <= 1:
		return
	# Multiplayer Stufe 1 (2026-11-17): Die Seite erfährt hier – und NUR hier –, dass der Spieler zurückgeht (BACK-Knopf
	# und Esc laufen beide hier durch). Netz-Seiten trennen dann die Sitzung bzw. brechen das Verbinden ab; im _exit_tree
	# ginge das nicht, denn beim Weitergehen zur Lobby verlässt die Seite MULTIPLAYER den Baum ebenfalls.
	if page != null and is_instance_valid(page) and page.has_method("before_back"):
		page.call("before_back")
	_stack.pop_back()
	_show_top()


## Esc, das keine Seite verbraucht hat: eine Seite zurück (nicht auf der Hauptseite, nicht in der Nutzerwahl – die
## entscheidet selbst, ob es ein Zurück gibt)
func _unhandled_input(event: InputEvent) -> void:
	if _done or not (event is InputEventKey):
		return
	var key := event as InputEventKey
	if not key.pressed or key.echo or key.keycode != KEY_ESCAPE:
		return
	# MENUE-MIX (2026-11-24): ein offenes SERVICE RECORD schließt zuerst
	if _kind == "main" and _record_open():
		get_viewport().set_input_as_handled()
		_toggle_record(false)
		return
	if _stack.size() <= 1 or _kind == "profiles":
		return
	get_viewport().set_input_as_handled()
	if _nav_cool > 0.0 or _pending:
		return
	HoloSounds.play(HoloSounds.CANCEL)
	_pop_from(_page)


## Chat + Cheats (2026-11-22): Darf Enter hier die Zeile öffnen (scripts/ui/chat_line.gd, Vertrag scratchpad chat/VERTRAG.md
## 2.5)? Nein im Briefing (Enter = ACCEPT MISSION), während der Startfahrt und nach der Wahl – _done steht ab _choose, also schon
## während der Fahrt, bis chosen. Die Seite der Nutzerwahl regelt der Fokus ihres Eingabefelds (die Zeile öffnet über keinem
## LineEdit). Nur der Einzelspieler fragt – mit Netz-Sitzung ist die Zeile Chat und überall offen.
func chat_allowed() -> bool:
	return not _done and _kind != "briefing"


## VS PC 1.0 (E3) (2026-11-23), Vertrag e3 11 (b): Freihalte-Flächen der gezeigten Seite (Leinwand-Rechtecke) für die Enter-Zeile –
## die Seite liefert sie selbst (net_lobby.keep_out: Platzblock samt Zusammenfassung); andere Seiten: keine. Nur beim Zeichnen gefragt.
## MENUE-MIX (2026-11-24): die Hauptseite liefert die Werkzeugzeile (die Zeile erscheint darüber) und ein offenes SERVICE RECORD.
func keep_out() -> Array:
	if _kind == "main":
		return _main_keep_out()
	if _page == null or not is_instance_valid(_page) or not _page.has_method("keep_out"):
		return []
	var got: Variant = _page.call("keep_out")
	return got if got is Array else []


func _process(delta: float) -> void:
	if not _powered:
		_power_step()
	elif not _warm_q.is_empty():
		_warm_step()   # MENUE-MIX (2026-11-24): eine Datei je Bild vorlesen (Lobby sofort)
	_nav_cool -= delta
	if _nav_cool <= 0.0 and _powered and _warm_q.is_empty():
		set_process(false)


## Warten, bis die Bühne steht – Bilddauer nach der Uhr (ein Shader-Bild meldet ein winziges delta, intro_screen.gd)
func _power_step() -> void:
	var now := Time.get_ticks_usec()
	var frame_ms := (now - _power_tick) / 1000.0 if _power_tick > 0 else INF
	_power_tick = now
	_power_frames += 1
	if _power_frames < POWER_MIN_FRAMES:
		return
	if frame_ms >= POWER_SMOOTH_MS and _power_frames < POWER_MAX_FRAMES:
		return
	_power_up()


## Bühne steht: Vorhang heben, Projektor hochfahren, erste Seite aus dem Projektor bauen (siehe Kopf)
func _power_up() -> void:
	if _powered:
		return
	_powered = true
	TransitionCurtain.lift(get_tree())
	if _stage == null:
		return
	if _stage.has_method("power_up"):
		_stage.call("power_up")
	if _page != null and is_instance_valid(_page) and _page.is_inside_tree():
		_stage.appear_all(_page, FIRST_LEAD)
	_warm_start()


## MENUE-MIX (2026-11-24), Nutzer „Lobby sofort“: Missions- und Kartenlisten im Leerlauf des Hauptmenüs vorlesen – je Bild EINE
## Datei (MissionData.list_info, NetMaps.entry_for halten das Ergebnis je Pfad fest). Danach öffnet die Lobby ohne das
## Standbild, in dem sie vorher alle 40+ Dateien samt md5 las. Dauert ≈ 1 s, während die Hauptseite steht.
const WARM_MAPS_PATH := "res://scripts/net/net_maps.gd"
var _warm_q: Array = []
var _warm_maps: Script = null


func _warm_start() -> void:
	if not _warm_q.is_empty() or Engine.has_meta("sw2_menu_warmed"):
		return
	for dir_path: String in [MissionData.RES_DIR, MissionData.USER_DIR, "res://missions/mp/", "user://missions/mp/"]:
		var dir := DirAccess.open(dir_path)
		if dir == null:
			continue
		for file_name: String in dir.get_files():
			if file_name.ends_with(MissionData.EXT):
				_warm_q.append(dir_path + file_name)
	if ResourceLoader.exists(WARM_MAPS_PATH):
		_warm_maps = load(WARM_MAPS_PATH) as Script
	set_process(true)


func _warm_step() -> void:
	var path := str(_warm_q.pop_front())
	if not path.contains("/mp/"):
		MissionData.list_info(path)
	if _warm_maps != null:
		_warm_maps.call("entry_for", path)
	if _warm_q.is_empty():
		Engine.set_meta("sw2_menu_warmed", true)


## Die großen Skripte der Lobby erst übersetzen, wenn die Maus bzw. der Fokus auf VS PC oder MULTIPLAYER steht (Absicht) – so
## bleibt der Grundsatz „der Einzelspieler lädt kein Netzskript“ für alle, die nur Kampagne/Free Roam spielen, und das erste
## Öffnen der Lobby spart das Übersetzen (≈ 0,3–0,5 s). Einmal je Prozess; die Verweise halten den Zwischenspeicher.
var _warm_keep: Array = []


func _warm_lobby_scripts() -> void:
	if not _warm_keep.is_empty():
		return
	for p: String in [PAGE_SCRIPTS["lobby"], NET_SESSION_PATH]:
		if ResourceLoader.exists(p):
			_warm_keep.append(load(p))


## Wahl an main.gd. back_to: wohin das Menü nach dem Einsatz zurückkehrt (RETURN_META); leer = Hauptseite.
## Ein Einsatz (Mission, FREE ROAM) geht erst nach der Kamerafahrt hinaus – _done steht schon vorher, damit während der
## Fahrt keine Seite mehr wechselt und kein zweites chosen kommt.
func _choose(choice: Dictionary, back_to: Dictionary = {}) -> void:
	if _done:
		return
	_done = true
	var mode := str(choice.get("mode", ""))
	if (mode == "editor" or mode == "quit") and _stage != null and _stage.is_inside_tree():
		# Kein harter Schnitt: Rahmen zurück in den Projektor, Vorhang zu, erst dann melden. main.gd gibt das Menü frei
		# und wechselt (Session – der Vorhang deckt dann schon) bzw. beendet hinter dem Vorhang.
		_stage.retract_all()
		TransitionCurtain.drop(get_tree(), LEAVE_DROP)
		TransitionCurtain.when_covered(get_tree(), _emit_choice.bind(choice, back_to))
		return
	var info := _launch_info(choice) if launch_cinematic else {}
	if not info.is_empty() and _stage != null and _stage.is_inside_tree():
		var launch := LaunchSequence.new()
		_root.add_child(launch)
		launch.finished.connect(func() -> void: _emit_choice(choice, back_to), CONNECT_ONE_SHOT)
		launch.play(_stage, info)
		return
	_emit_choice(choice, back_to)


## Was das Hologramm der Fahrt zeigt: die Lagekarte der Mission (dieselbe wie im Briefing) bzw. für FREE ROAM eine
## Rasterstadt. Leer = keine Fahrt (Editor, Beenden, eine Mission, die sich nicht laden ließ).
func _launch_info(choice: Dictionary) -> Dictionary:
	match str(choice.get("mode", "")):
		"mission":
			var entry: Dictionary = _missions.get(str(choice.get("path", "")), {}) \
				if _missions.get(str(choice.get("path", ""))) is Dictionary else {}
			if entry.is_empty():
				return {}
			var summary: Dictionary = entry["summary"]
			return {"map": summary.get("map", {}), "faction": str(summary.get("faction", PlayerFaction.DEFAULT)),
				"generic": false}
		"free":
			return {"map": {}, "faction": str(choice.get("faction", PlayerFaction.DEFAULT)), "generic": true}
		"net":
			# Multiplayer Stufe 1 (2026-11-17): dieselbe Fahrt wie FREE ROAM, in der eigenen Fraktion dieser Partie. Die
			# Sitzung nur über ihren Knoten lesen – das Menü lädt dafür kein Netzskript.
			var net: Node = get_tree().root.get_node_or_null(NET_NODE) if is_inside_tree() else null
			var faction := PlayerFaction.DEFAULT
			if net != null and net.has_method("local_faction"):
				faction = PlayerFaction.sanitize(net.call("local_faction"))
			# Multiplayer Stufe 4 (2026-11-18): eine Mission im Mehrspieler zeigt ihre Lagekarte wie "mission"
			var start: Variant = net.get("start") if net != null else null
			if start is Dictionary and str((start as Dictionary).get("kind", "")) == "mission":
				var path := str((start as Dictionary).get("mission_path", ""))
				var found: Dictionary = _missions.get(path, {}) if _missions.get(path) is Dictionary else {}
				if not found.is_empty():
					var summary: Dictionary = found["summary"]
					return {"map": summary.get("map", {}), "faction": str(summary.get("faction", faction)), "generic": false}
			return {"map": {}, "faction": faction, "generic": true}
	return {}


func _emit_choice(choice: Dictionary, back_to: Dictionary) -> void:
	if back_to.is_empty():
		if Engine.has_meta(RETURN_META):
			Engine.remove_meta(RETURN_META)
	else:
		Engine.set_meta(RETURN_META, back_to)
	chosen.emit(choice)


# ==============================================================================
#  NUTZERWAHL
# ==============================================================================

func _build_profiles(args: Dictionary) -> Control:
	var page := ProfileSelect.new()
	var focus := Profiles.active_id()
	page.setup({"can_back": bool(args.get("can_back", false)) and not Profiles.active().is_empty(),
		"focus": focus if focus != "" else Profiles.last_id(), "total": _mission_count, "chains": _chains,
		"stage": _stage})
	page.chosen.connect(func(id: String) -> void: _on_profile_chosen(page, id))
	page.back.connect(func() -> void: _on_page_back(page))
	page.quit_requested.connect(func() -> void: _choose({"mode": "quit"}))
	return page


## Nutzer gewählt (auch frisch angelegt): aktiv machen und von vorn auf der Hauptseite beginnen
func _on_profile_chosen(page: Control, id: String) -> void:
	if _done or page != _page:
		return
	if not Profiles.set_active(id) or Profiles.active().is_empty():
		HoloSounds.play(HoloSounds.WEAPON_SELL)
		push_warning("Menü: Profil %s lässt sich nicht laden" % id)
		_show_top.call_deferred()   # Nutzerwahl neu aufbauen
		return
	_stack.clear()
	_stack.append({"kind": "main", "args": {}})
	_show_top.call_deferred()


# ==============================================================================
# Hauptseite – Tischprojektor und Einsatzwahl
func _build_main(args: Dictionary) -> Control:
	var profile := Profiles.active()
	var page := Control.new()
	page.name = "MainPage"
	var console := Control.new()
	console.name = "CommandConsole"
	page.add_child(console)
	console.set_anchors_preset(Control.PRESET_CENTER)
	console.position = -CONSOLE_SIZE * 0.5
	console.size = CONSOLE_SIZE
	console.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_projector(console)
	_entries.clear()
	_hint = null
	_hint_red = false
	_free_crest = null
	_free_tag = null
	_police_tag = null
	_record_panel = null
	_record_shade = null
	_again = _again_info(profile)
	_place(console, _build_main_head(profile), Rect2(818, 22, 310, 56))
	_place(console, _build_operations(profile), Rect2(36, 132, 298, 355))
	_place(console, _build_last_match(), Rect2(818, 132, 298, 355))
	_place(console, _build_tools(profile), Rect2(96, 545, 960, 42))
	_hint = Kit.make_label("", 11, HoloStyle.COL_CYAN_LIGHT, "tracked")
	_hint.name = "MainHint"
	_hint.autowrap = true
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_hint.chars_per_second = HINT_RATE
	_hint.typing_sound = false
	_place(console, _hint, Rect2(64, 593, 1024, 44))
	_build_record_layer(console, profile)
	var focus := str(args.get("focus", "again" if str(_again.get("kind", "")) != "" else "campaign"))
	var target: HoloButton = _entries.get(focus) if _entries.get(focus) is HoloButton else null
	if target == null or target.focus_mode == Control.FOCUS_NONE:
		focus = "again"
		target = _again_button
	_focus_target = target
	_hint_focus = _hint_for(focus)
	_show_hint(_hint_focus)
	return page


func _place(parent: Control, child: Control, rect: Rect2) -> void:
	parent.add_child(child)
	child.position = rect.position
	child.size = rect.size


func _build_projector(console: Control) -> void:
	var globe := ColorRect.new()
	globe.name = "HoloEarth"
	globe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var projection := ShaderMaterial.new()
	projection.shader = GlobeShader
	projection.set_shader_parameter("atlas", preload("res://assets/ui/globe/globe_holo.png"))
	globe.material = projection
	_place(console, globe, Rect2(319, 89, 514, 466))
	# Emblem und Schriftzug sitzen als Einheit mittig über dem Globus.
	var emblem := TextureRect.new()
	emblem.name = "Emblem"
	emblem.mouse_filter = Control.MOUSE_FILTER_IGNORE
	emblem.texture = preload("res://assets/ui/syndicate_icon.png")
	emblem.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	emblem.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_place(console, emblem, Rect2(304, 21, 64, 64))
	var logo := TextureRect.new()
	logo.name = "Logo"
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	logo.texture = preload("res://assets/ui/menu/title.png")
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	var light := ShaderMaterial.new()
	light.shader = preload("res://scripts/ui/holo/command_title.gdshader")
	logo.material = light
	_place(console, logo, Rect2(368, 2, 500, 84))
	console.draw.connect(_draw_console.bind(console))


func _draw_console(c: Control) -> void:
	for side: int in [-1, 1]:
		var start := 576.0 + side * 200.0
		var end := 576.0 + side * 540.0
		c.draw_line(Vector2(start,95), Vector2(end,95),Color("8e6dcb"),1.)
		for i in 12:
			var x := start + side * i * 6.0
			c.draw_line(Vector2(x,92),Vector2(x+side*3,98),Color(HoloStyle.COL_CYAN,1.0-i*.065),2.,true)
		c.draw_line(Vector2(end,95),Vector2(end,111),HoloStyle.COL_LILAC)
		c.draw_line(Vector2(end,513),Vector2(end,526),HoloStyle.COL_LILAC)
		c.draw_line(Vector2(end,526),Vector2(start,526),Color("8e6dcb"),1.)



func _build_main_head(profile: Dictionary) -> Control:
	var head := HBoxContainer.new()
	head.name = "MainHead"
	head.custom_minimum_size = Vector2(0.0, HEAD_H)
	head.add_theme_constant_override("separation", 14)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.alignment = BoxContainer.ALIGNMENT_END
	var user := HoloBox.new(10,6)
	var line := HBoxContainer.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_theme_constant_override("separation",12)
	user.add_child(line)
	var identity := VBoxContainer.new()
	identity.mouse_filter = Control.MOUSE_FILTER_IGNORE
	identity.add_theme_constant_override("separation",0)
	line.add_child(identity)
	var operator_name := Kit.make_label(str(profile.get("display","")),14,HoloStyle.COL_WHITE,"title")
	while operator_name.font_size > 10 and operator_name.natural_width() > 188.:
		operator_name.font_size -= 1
	identity.add_child(operator_name)
	identity.add_child(Kit.make_label(Kit.credits_text(int(profile.get("credits",0))),14,HoloStyle.COL_GOLD,"bold"))
	var knob := HoloButton.new("SWITCH",11)
	knob.name = "Entry_switch"
	knob.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	knob.tooltip_text = _wrap(_tip_for("switch",profile))
	knob.mouse_entered.connect(_show_hint.bind(str(MAIN_HINTS["switch"])))
	knob.mouse_exited.connect(_hover_end)
	knob.pressed.connect(_activate_main.bind("switch"))
	line.add_child(knob)
	_entries["switch"] = knob
	user.name = "UserBox"
	user.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	user.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	user.gui_input.connect(_on_user_box_input.bind(user))
	user.mouse_entered.connect(_show_hint.bind(HINT_RECORD))
	user.mouse_exited.connect(_hover_end)
	head.add_child(user)
	return head


## Linksklick auf den Nutzerkasten (nicht auf SWITCH – der Knopf verbraucht seinen Klick): SERVICE RECORD auf/zu
func _on_user_box_input(event: InputEvent, box: Control) -> void:
	var mouse := event as InputEventMouseButton
	if mouse == null or mouse.button_index != MOUSE_BUTTON_LEFT or not mouse.pressed:
		return
	box.accept_event()
	if _done or _pending or _kind != "main":
		return
	_toggle_record(not _record_open())


## Einsatzspeicher für Vorschlag, Wiederholen und Kampagnenfortsetzung
func _build_last_match() -> Control:
	var band := HoloBox.new(15., 12.)
	band.name = "LastMatch"
	band.chamfer = true
	band.accent = Color("9878ec")
	band.fill_alpha = 1.0
	band.phase_time = .09
	var row := VBoxContainer.new()
	row.add_theme_constant_override("separation", 7)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	band.add_child(row)
	var kicker := Kit.section("QUICK MATCH" if str(_again.get("kind","")) == "" else str(_again["kicker"]), HoloStyle.COL_CYAN)
	kicker.name = "LastMatchKicker"
	row.add_child(kicker)
	var title := Kit.clip_label(str(_again.get("title","")), 16, HoloStyle.COL_WHITE, "title")
	while title.font_size > 12 and title.natural_width() > 265.:
		title.font_size -= 1
	title.name = "LastMatchTitle"
	title.tooltip_text = str(_again.get("title",""))
	row.add_child(title)
	var sketch := Art.MapSketch.new()
	sketch.name = "LastMatchMap"
	sketch.custom_minimum_size = Vector2(0, 110)
	sketch.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sketch.compact = true
	sketch.seed = int(_again.get("seed", 0))
	var bases: Variant = _again.get("bases", [])
	sketch.bases = bases if bases is Array else []
	var ons_sketch: Variant = _again.get("ons", {})   # ONSLAUGHT (2026-11-24): rally, Tore, Kistenpunkte statt Basen
	sketch.ons = ons_sketch if ons_sketch is Dictionary else {}
	row.add_child(sketch)
	var details := PackedStringArray()
	for parts: Array in _again.get("chips", []):
		var words := PackedStringArray()
		for value: Variant in parts:
			if value is String:
				words.append(_short(value, 38))
		if not words.is_empty():
			details.append(" ".join(words))
	var chips := Kit.make_label("   /   ".join(details), 12, HoloStyle.COL_CYAN_LIGHT, "bold")
	chips.name = "LastMatchChips"
	chips.autowrap = true
	chips.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	row.add_child(chips)
	_again_button = HoloButton.new(str(_again.get("button", "")), 17)
	_again_button.name = "PlayAgainButton"
	_again_button.accent = true
	_again_button.chamfer = true
	_again_button.fill_alpha = 0.7
	_again_button.press_sound = HoloSounds.MAP_LOCK
	_again_button.custom_minimum_size = Vector2(0,42)
	_again_button.phase_time = .07
	_again_button.tooltip_text = _wrap(str(_again.get("tip", "")))
	_again_button.focus_entered.connect(_on_entry_focus.bind("again"))
	if not (str(_again.get("kind", "")) in ["campaign", "free"]):
		# MENUE-MIX (2026-11-24), „Lobby sofort“: PLAY AGAIN von VS PC/Mehrspieler bzw. NEW HERE? braucht die Sitzung
		_again_button.mouse_entered.connect(_warm_lobby_scripts)
		_again_button.focus_entered.connect(_warm_lobby_scripts)
	_again_button.pressed.connect(_activate_main.bind("again"))
	row.add_child(_again_button)
	var sub := Kit.clip_label(str(_again.get("sub", "")), 10, HoloStyle.COL_LILAC_PALE, "bold")
	sub.name = "LastMatchSub"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	row.add_child(sub)
	_entries["again"] = _again_button
	return band


static func _crest(faction: String, side: float) -> Art.Crest:
	var crest := Art.Crest.new()
	crest.faction = PlayerFaction.sanitize(faction)
	crest.custom_minimum_size = Vector2(side, side)
	crest.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return crest


## Rahmen der Chips und Tags (dunkle Platte, Fliederrand)
static func _box_style(bg: Color, edge: Color, pad_x: float, pad_y: float) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = edge
	box.set_border_width_all(1)
	box.content_margin_left = pad_x
	box.content_margin_right = pad_x
	box.content_margin_top = pad_y
	box.content_margin_bottom = pad_y
	return box


static func _short(text: String, chars: int) -> String:
	return text if text.length() <= chars else text.substr(0, chars - 1).strip_edges() + "…"


## Tooltip-Text in Zeilen von höchstens width Zeichen (Tooltips brechen nicht selbst um)
static func _wrap(text: String, width := 72) -> String:
	var out := PackedStringArray()
	for para: String in text.split("\n"):
		var line := ""
		for word: String in para.split(" ", false):
			if line != "" and line.length() + 1 + word.length() > width:
				out.append(line)
				line = word
			else:
				line = word if line == "" else line + " " + word
		out.append(line)
	return "\n".join(out)


func _build_operations(profile: Dictionary) -> Control:
	var row := VBoxContainer.new()
	row.name = "Operations"
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(Kit.section("OPERATIONS", HoloStyle.COL_CYAN))
	for id: String in OPERATIONS:
		row.add_child(_command_key(id, OPERATIONS[id], profile, true))
	var options := HBoxContainer.new()
	options.alignment = BoxContainer.ALIGNMENT_CENTER
	options.add_theme_constant_override("separation", 4)
	options.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(options)
	options.add_child(_free_faction_switch())
	options.add_child(_free_police_chip())
	return row


func _command_key(id: String, title: String, profile: Dictionary, operation: bool) -> HoloButton:
	var key := CommandKey.new(title, 14)
	key.label.visible = false
	key.phase_time = .065
	key.name = "VsPcOnslaught" if id == "onslaught" else "Entry_" + id
	key.symbol = id if operation else ""
	key.detail = _operation_detail(id,profile) if operation else _tool_count(id)
	key.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	key.size_flags_vertical = Control.SIZE_EXPAND_FILL
	key.custom_minimum_size = Vector2(0,43 if operation else 38)
	key.tooltip_text = _wrap(TXT_ONS_TIP if id == "onslaught" else _tip_for(id, profile))
	key.focus_entered.connect(_on_entry_focus.bind(id))
	if id in ["vs_pc","multiplayer","onslaught"]:
		key.mouse_entered.connect(_warm_lobby_scripts)
		key.focus_entered.connect(_warm_lobby_scripts)
	if id == "onslaught":
		var best := Profiles.ons_record(profile, ONS_MAP_KEY)
		if not best.is_empty():
			key.detail = "BEST %d" % int(best.get("kills",0))
		key.press_sound = HoloSounds.MAP_LOCK
		key.pressed.connect(_open_onslaught)
	else:
		key.pressed.connect(_activate_main.bind(id))
	if id == "quit":
		key.press_sound = HoloSounds.CANCEL
	if id == "missions" and _singles.is_empty():
		key.muted = true
		key.press_sound = ""
	_entries[id] = key
	return key



func _operation_detail(id: String, profile: Dictionary) -> String:
	match id:
		"vs_pc":
			return _vspc_record_text(profile)   # VS PC 1.0 (E3) (2026-11-23): „WON 3 · HARD“ / „WON 0“ / „NEW“
		"multiplayer":
			return "2–4"
		"campaign":
			var count := _campaign_count(profile)
			return "%d / %d" % [count.x, count.y]
	return ""


func _corner_box() -> PanelContainer:
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", _box_style(Color(.04,.024,.14,.8), Color(HoloStyle.COL_LILAC,.6),5.,4.))
	return box


## Gewonnene / alle Kampagnenmissionen beider Kampagnen
func _campaign_count(profile: Dictionary) -> Vector2i:
	var done := 0
	var total := 0
	for key: String in PlayerFaction.CAMPAIGN_KEYS:
		var chain: Array = _chains.get(key, []) if _chains.get(key) is Array else []
		total += chain.size()
		for entry: Variant in chain:
			if entry is Dictionary and Profiles.has_won(profile, str((entry as Dictionary).get("key", ""))):
				done += 1
	return Vector2i(done, total)


# --- FREE ROAM: Fraktion und POLICE CHECKS unter der Einsatzwahl ------------------------------------------------------------
## Menü-Prüfung 2026-11-16 (Pfeile als eigene Klickflächen) bleibt: jede Fläche verbraucht ihren Klick (accept_event, Filter STOP) –
## FREE ROAM startet dann nicht. Gespeichert wie bisher in profiles.cfg [game] faction / police_checks.

## Unter FREE ROAM: ◀ Wappen FRAKTION ▶ – Pfeile vor/zurück, Klick auf die Mitte = nächste Fraktion
func _free_faction_switch() -> Control:
	var box := _corner_box()
	box.name = "FreeFaction"
	box.mouse_filter = Control.MOUSE_FILTER_STOP
	box.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	box.gui_input.connect(_on_free_input.bind(box, 1, false))
	box.mouse_entered.connect(_hover_free_faction)
	box.mouse_exited.connect(_hover_end)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 3)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(row)
	row.add_child(_free_arrow("◀", -1))
	_free_crest = _crest(_free_faction, 13.0)
	row.add_child(_free_crest)
	_free_tag = Kit.make_label(PlayerFaction.display(_free_faction), 10, PlayerFaction.color(_free_faction), "tracked")
	_free_tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_free_tag)
	row.add_child(_free_arrow("▶", 1))
	return box


func _free_arrow(glyph: String, step: int) -> Control:
	var hit := Control.new()
	hit.name = "FreeFaction_prev" if step < 0 else "FreeFaction_next"
	hit.custom_minimum_size = Vector2(16.0, 16.0)
	hit.mouse_filter = Control.MOUSE_FILTER_STOP
	hit.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var label := Kit.make_label(glyph, 10, HoloStyle.COL_CYAN, "tracked")
	label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hit.add_child(label)
	hit.mouse_entered.connect(_on_arrow_hover.bind(label, true))
	hit.mouse_exited.connect(_on_arrow_hover.bind(label, false))
	hit.gui_input.connect(_on_free_input.bind(hit, step, false))
	return hit


func _on_arrow_hover(label: HoloLabel, on: bool) -> void:
	if is_instance_valid(label):
		label.color = HoloStyle.COL_WHITE if on else HoloStyle.COL_CYAN
	if on:
		_hover_free_faction()
	else:
		_hover_end()


## Unten rechts im Bild: POLICE · RANDOM / ON CAUSE – Klick schaltet um
func _free_police_chip() -> Control:
	var box := _corner_box()
	box.name = "FreePolice"
	box.mouse_filter = Control.MOUSE_FILTER_STOP
	box.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	box.gui_input.connect(_on_free_input.bind(box, 1, true))
	box.mouse_entered.connect(_hover_police)
	box.mouse_exited.connect(_hover_end)
	_police_tag = Kit.make_label(_police_chip_text(_free_police), 10, HoloStyle.COL_CYAN, "tracked")
	box.add_child(_police_tag)
	return box


## Linksklick auf FreeFaction/FreePolice: verbrauchen (sonst startete die Kachel FREE ROAM), beim Drücken umschalten
func _on_free_input(event: InputEvent, area: Control, step: int, police: bool) -> void:
	var mouse := event as InputEventMouseButton
	if mouse == null or mouse.button_index != MOUSE_BUTTON_LEFT:
		return
	area.accept_event()
	if not mouse.pressed or _done or _pending or _kind != "main":
		return
	var tile: HoloButton = _entries.get("free") if _entries.get("free") is HoloButton else null
	if tile == null or not tile.has_appeared():
		return
	if police:
		_step_free_police()
		_hover_police()
	else:
		_step_free_faction(step)
		_hover_free_faction()


func _hover_free_faction() -> void:
	_show_hint("PLAY AS %s  ·  CLICK TO CHANGE SIDE" % PlayerFaction.display(_free_faction))


func _hover_police() -> void:
	_show_hint("POLICE CHECKS %s – %s  ·  CLICK TO CHANGE" % [_police_word(_free_police), _police_hint(_free_police)])


static func _police_chip_text(value: String) -> String:
	return "POLICE  ·  " + _police_word(value)


## Fraktion für FREE ROAM einen Schritt weiter (Klick auf ◀ ▶ bzw. die Mitte)
func _step_free_faction(step: int) -> void:
	var i := PlayerFaction.KEYS.find(_free_faction)
	_set_free_faction(str(PlayerFaction.KEYS[posmod(i + step, PlayerFaction.KEYS.size())]))
	HoloSounds.play(HoloSounds.HIGHLIGHT)


## Fraktion für FREE ROAM wählen und für den nächsten Start merken (profiles.cfg [game] faction) – auch die Vorgabe von VS PC
func _set_free_faction(key: String) -> void:
	key = PlayerFaction.sanitize(key)
	if key != _free_faction:
		_free_faction = key
		Profiles.set_setting(FACTION_SETTING, key)
	if _free_tag != null and is_instance_valid(_free_tag):
		_free_tag.color = PlayerFaction.color(key)
		_free_tag.text = PlayerFaction.display(key)
	if _free_crest != null and is_instance_valid(_free_crest):
		_free_crest.faction = key


func _step_free_police() -> void:
	var keys: Array = []
	for item: Array in POLICE_ITEMS:
		keys.append(str(item[0]))
	var i := keys.find(_free_police)
	_set_free_police(str(keys[posmod(i + 1, keys.size())]))
	HoloSounds.play(HoloSounds.HIGHLIGHT)


## POLICE CHECKS für FREE ROAM wählen und merken (profiles.cfg [game] police_checks)
func _set_free_police(value: String) -> void:
	value = _sanitize_police(value)
	if value != _free_police:
		_free_police = value
		Profiles.set_setting(POLICE_SETTING, value)
	if _police_tag != null and is_instance_valid(_police_tag):
		_police_tag.text = _police_chip_text(value)


static func _sanitize_police(value: Variant) -> String:
	var v := str(value) if value != null else ""
	return v if v == Modes.POLICE_RANDOM or v == Modes.POLICE_ON_CAUSE else Modes.POLICE_RANDOM


static func _police_word(value: String) -> String:
	for item: Array in POLICE_ITEMS:
		if str(item[0]) == value:
			return str(item[1])
	return value.replace("_", " ")


static func _police_hint(value: String) -> String:
	for item: Array in POLICE_ITEMS:
		if str(item[0]) == value:
			return str(item[3])
	return ""


## Klick auf PLAY ONSLAUGHT: lokale Sitzung (host_local mit der Fraktion von FREE ROAM), Karte = Vorgabe des Wellenmodus
## (NetSession.onslaught_entry → set_map: die Sitzung stellt CO-OP, Plätze und Optionen selbst ein), dann die LOBBY (args.local) – START
## ist der zweite Klick. Fehlt die Karte, öffnet die Lobby mit Hinweis (kein Absturz). Wie _open_vs_pc: _pending sperrt den zweiten Klick.
func _open_onslaught() -> void:
	if _done or _pending or _kind != "main":
		return
	(_stack[-1]["args"] as Dictionary)["focus"] = "onslaught"
	_toggle_record(false, false)
	_pending = true
	var net: Node = await _vs_pc_session()
	_pending = false
	if _done or _kind != "main" or not is_inside_tree():
		return
	if net == null or not net.has_method("host_local") or net.call("host_local", _free_faction) != true:
		HoloSounds.play(HoloSounds.WEAPON_SELL)
		_flash_main(TXT_VS_PC_MISSING)
		return
	var entry: Variant = net.call("onslaught_entry") if net.has_method("onslaught_entry") else {}
	if entry is Dictionary and not (entry as Dictionary).is_empty():
		net.call("set_map", entry)
	var m: Variant = net.get("map")
	var ok := m is Dictionary and str((m as Dictionary).get("rule", "")) == ONS_RULE
	_navigate("lobby", {"local": true, "notice": "" if ok else TXT_ONS_MISSING})


# --- Werkzeugzeile und Hinweiszeile ----------------------------------------------------------------------------------

func _build_tools(profile: Dictionary) -> Control:
	var row := HBoxContainer.new()
	row.name = "MainTools"
	row.add_theme_constant_override("separation", 18)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for id: String in UTILITIES:
		row.add_child(_command_key(id, UTILITIES[id], profile, false))
	_tools_row = row
	return row



func _tool_count(id: String) -> String:
	match id:
		"missions":
			return str(_singles.size()) if not _singles.is_empty() else "NONE"
	return ""


func _on_entry_focus(id: String) -> void:
	_hint_focus = _hint_for(id)
	_show_hint(_hint_focus)


func _hint_for(id: String) -> String:
	if id == "onslaught":
		return TXT_ONS_HINT
	if id == "again":
		return str(_again.get("hint", ""))
	if id == "missions" and _singles.is_empty():
		return TXT_NO_SINGLES
	return str(MAIN_HINTS.get(id, ""))


## Satz in die Hinweiszeile (tippt schnell ein); steht gerade eine rote Meldung, kommt er nach ihr
func _show_hint(text: String) -> void:
	_hint_text = text
	if _hint_red or _hint == null or not is_instance_valid(_hint):
		return
	Kit.retext(_hint, text)


## Maus verlässt einen Chip/Kasten ohne Fokus: wieder der Satz des Elements mit Fokus
func _hover_end() -> void:
	_show_hint(_hint_focus)


## Kurzer roter Hinweis in der Hinweiszeile (FLASH_TIME lang), danach wieder der Satz – ersetzt die Kopfzeile der alten Akte
func _flash_main(text: String) -> void:
	if _hint == null or not is_instance_valid(_hint):
		return
	_hint_flash += 1
	_hint_red = true
	_hint.color = HoloStyle.COL_RED
	Kit.retext(_hint, text)
	# Methode statt Lambda: ist das Menü bis dahin frei (Einsatzstart), fällt die Verbindung einfach weg
	get_tree().create_timer(FLASH_TIME).timeout.connect(_end_flash_main.bind(_hint_flash))


func _end_flash_main(ticket: int) -> void:
	if ticket != _hint_flash or _hint == null or not is_instance_valid(_hint):
		return
	_hint_red = false
	_hint.color = HoloStyle.COL_CYAN_LIGHT
	Kit.retext(_hint, _hint_text)


## Lange Erklärung (früher die Akte rechts) als Tooltip – samt der Fakten, die die Akte trug
func _tip_for(id: String, profile: Dictionary) -> String:
	var text := str(MAIN_TIPS.get(id, ""))
	match id:
		"vs_pc":
			text += "\n\nRECORD  " + _vspc_record_text(profile)
			# ONSLAUGHT (2026-11-24): eigene Taste unter MULTIPLAYER
			var ons_record := _ons_record_text(profile)
			text += "\nPLAY ONSLAUGHT  ENDLESS WAVES ON DROP YARD" + ("  ·  " + ons_record if ons_record != "" else "")
		"multiplayer":
			text += "\n\nMODES  CO-OP · VERSUS · SKIRMISH  ·  MAPS  FREE ROAM · MISSIONS  ·  PORT  %d" % _net_port()
		"campaign":
			text += "\n"
			for entry: Dictionary in PlayerFaction.CAMPAIGNS:
				text += "\n" + _campaign_line(entry, profile)
			text += "\nPOLICE CHECKS  " + _police_word(Modes.police_checks(Modes.CAMPAIGN))
		"missions":
			if _singles.is_empty():
				text = str(MAIN_TIPS["missions_none"]) + "\n\nMISSION EDITOR  ·  MISSION TAB  ·  CAMPAIGN: NONE"
			else:
				text += "\n\n%d ON FILE" % _singles.size()
			text += "\nPOLICE CHECKS  " + _police_word(Modes.police_checks(Modes.CAMPAIGN))
		"free":
			text += "\n"
			for item: Array in POLICE_ITEMS:
				text += "\nPOLICE CHECKS %s – %s" % [str(item[1]), str(item[2])]
		"switch":
			text += "\n\nSIGNED IN AS %s  ·  USERS ON FILE  %d" % [str(profile.get("display", "")).to_upper(), Profiles.list().size()]
	return text


## Kampagne im Tooltip von CAMPAIGN: „EUROCORP 3 / 20 · NEXT ▶ BLACKOUT“
func _campaign_line(entry: Dictionary, profile: Dictionary) -> String:
	var key := str(entry["key"])
	var chain: Array = _chains.get(key, []) if _chains.get(key) is Array else []
	if chain.is_empty():
		return "%s  ·  NO MISSIONS YET" % str(entry["title"])
	var progress := Profiles.campaign_progress(profile, key, chain)
	var line := "%s  %d / %d" % [str(entry["title"]), int(progress["done"]), int(progress["total"])]
	if bool(progress.get("complete", false)):
		return line + "  ·  CAMPAIGN COMPLETE"
	var next: Dictionary = progress.get("next", {}) if progress.get("next") is Dictionary else {}
	if not next.is_empty():
		line += "  ·  NEXT ▶ " + str(next.get("title", "")).to_upper()
	return line


# --- SERVICE RECORD (Klick auf USER/CREDITS) -------------------------------------------------------------------------

## Ebene über der Seite, rechts unter dem Nutzerkasten: SERVICE RECORD (_build_record) mit ✕. Dahinter eine unsichtbare Fläche –
## ein Klick daneben schließt (und löst nichts darunter aus); Esc schließt (_unhandled_input).
func _build_record_layer(page: Control, profile: Dictionary) -> void:
	_record_shade = Control.new()
	_record_shade.name = "RecordShade"
	_record_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_record_shade.mouse_filter = Control.MOUSE_FILTER_STOP
	_record_shade.visible = false
	_record_shade.gui_input.connect(_on_record_shade_input)
	page.add_child(_record_shade)
	var panel := HoloBox.new(18.0, 12.0)
	panel.name = "RecordPanel"
	panel.chamfer = true
	panel.fill_alpha = 0.82
	panel.auto_appear = false
	panel.visible = false
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	panel.offset_right = -float(Kit.MARGIN_X)
	panel.offset_left = panel.offset_right - RECORD_W
	panel.offset_top = float(Kit.MARGIN_TOP) + HEAD_H + 6.0
	panel.offset_bottom = panel.offset_top + 40.0
	panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	panel.grow_vertical = Control.GROW_DIRECTION_END
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(row)
	var record := _build_record(profile)
	record.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(record)
	var close := HoloButton.new("✕", 13)
	close.name = "RecordPanelClose"
	close.focus_mode = Control.FOCUS_NONE
	close.press_sound = HoloSounds.CANCEL
	close.custom_minimum_size = Vector2(30.0, 26.0)
	close.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	close.pressed.connect(_toggle_record.bind(false, false))
	row.add_child(close)
	page.add_child(panel)
	_record_panel = panel


func _on_record_shade_input(event: InputEvent) -> void:
	var mouse := event as InputEventMouseButton
	if mouse == null or not mouse.pressed:
		return
	if _record_shade != null and is_instance_valid(_record_shade):
		_record_shade.accept_event()
	_toggle_record(false)


func _record_open() -> bool:
	return _record_panel != null and is_instance_valid(_record_panel) and _record_panel.visible


## SERVICE RECORD auf/zu; beim Öffnen baut der Projektor den Kasten neu auf
func _toggle_record(on: bool, sound := true) -> void:
	if _record_panel == null or not is_instance_valid(_record_panel) or _record_panel.visible == on:
		return
	if _record_shade != null and is_instance_valid(_record_shade):
		_record_shade.visible = on
	_record_panel.visible = on
	if on:
		_record_panel.appear(0.0)
	if sound:
		HoloSounds.play(HoloSounds.MAP_HIGHLIGHT if on else HoloSounds.CANCEL)


## DIENSTAKTE (SERVICE RECORD): Siege, verdiente Credits, Waffen, Implantate, der letzte Einsatz und VS PC; Strafen nur, wenn es
## welche gab. MENUE-MIX (2026-11-24): steht nicht mehr unten in der Akte, sondern im RecordPanel (Klick auf USER/CREDITS).
func _build_record(profile: Dictionary) -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(Kit.section("SERVICE RECORD  ·  " + str(profile.get("display", "")).to_upper()))
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 14)
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(grid)
	# Gewonnen = verschiedene Missionen auf der Platte (nicht die Zahl aller Siege – Wiederholungen zählten sonst mit)
	var won := 0
	for path: String in _missions.keys():
		if Profiles.has_won(profile, Profiles.mission_key(path)):
			won += 1
	var stats: Dictionary = profile.get("stats", {}) if profile.get("stats") is Dictionary else {}
	var earned := int(stats.get("credits_earned", 0))
	grid.add_child(Kit.stat_cell("MISSIONS WON", "%d / %d" % [won, _mission_count],
		HoloStyle.COL_GOLD if won > 0 and won == _mission_count else HoloStyle.COL_WHITE))
	# Null in Weiß wie „0 / 6“ und „0 / 72“ daneben: grau sah „0 CR“ als einzige Zahl abgeschaltet aus
	grid.add_child(Kit.stat_cell("CREDITS EARNED", Kit.credits_text(earned),
		HoloStyle.COL_GOLD if earned > 0 else HoloStyle.COL_WHITE))
	grid.add_child(Kit.stat_cell("WEAPONS OWNED", "%d / %d" % [_owned(profile).size(), Shop.catalogue().size()]))
	grid.add_child(Kit.stat_cell("UPGRADES INSTALLED", "%d / %d" % [Kit.mod_total(profile), Kit.mod_max()]))
	var last := _last_operation(profile)
	box.add_child(_record_line("LAST OPERATION", str(last[0]), last[1]))
	var record := _vspc_record_text(profile)
	box.add_child(_record_line("VS PC", record,
		HoloStyle.COL_GOLD if record.begins_with("WON") and record != "WON 0" else HoloStyle.COL_WHITE))
	var ons_record := _ons_record_text(profile)   # ONSLAUGHT (2026-11-24): nur, wenn gespielt
	if ons_record != "":
		box.add_child(_record_line("ONSLAUGHT", ons_record, HoloStyle.COL_GOLD))
	box.add_child(_record_line("USERS ON FILE", str(Profiles.list().size()), HoloStyle.COL_WHITE))
	var fines := int(stats.get("penalties", 0))
	var casualties := int(stats.get("civilians_killed", 0))
	if fines > 0 or casualties > 0:
		box.add_child(_record_line("PENALTIES", "%s  ·  CIVILIAN CASUALTIES %d" % [Kit.credits_text(-fines), casualties],
			HoloStyle.COL_RED.lerp(HoloStyle.COL_TEXT, 0.3)))
	return box


func _record_line(caption: String, value: String, color: Color) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var label := Kit.make_label(caption, 9, HoloStyle.COL_TEXT_DIM, "tracked")
	label.custom_minimum_size = Vector2(118.0, 0.0)
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(label)
	row.add_child(Kit.clip_label(value, 12, color, "tracked"))
	return row


## [Text, Farbe] des letzten Einsatzes: der Vermerk beim ACCEPT (LAST_MISSION_SETTING), sonst – ältere Profile – der
## jüngste erste Sieg. Titel, Stand (gewonnen mit Bestzeit / noch nicht) und wann.
func _last_operation(profile: Dictionary) -> Array:
	var path := ""
	var when := 0
	var saved: Variant = Profiles.get_setting(LAST_MISSION_SETTING + str(profile.get("id", "")), {})
	if saved is Dictionary and _missions.has(str((saved as Dictionary).get("path", ""))):
		path = str((saved as Dictionary).get("path", ""))
		when = int((saved as Dictionary).get("time", 0))
	else:
		for candidate: String in _missions.keys():
			var first := int(Profiles.mission_stats(profile, Profiles.mission_key(candidate)).get("first_win", 0))
			if first > when:
				when = first
				path = candidate
	if path == "":
		return ["NONE YET  ·  START WITH THE CAMPAIGN", HoloStyle.COL_TEXT_DIM]
	var summary: Dictionary = _summaries.get(path, {}) if _summaries.get(path) is Dictionary else {}
	var parts := PackedStringArray([str(summary.get("title", "UNTITLED OPERATION")).strip_edges().to_upper()])
	var stats := Profiles.mission_stats(profile, Profiles.mission_key(path))
	var color := HoloStyle.COL_TEXT
	if int(stats.get("wins", 0)) > 0:
		var best := float(stats.get("best_time", -1.0))
		parts.append("WON" + ("  ·  BEST " + BriefingData.clock(best) if best >= 0.0 else ""))
		color = HoloStyle.COL_GREEN
	elif int(stats.get("attempts", 0)) > 0:
		parts.append("NOT WON YET")
	if when > 0:
		parts.append(Kit.when_text(when))
	return ["  ·  ".join(parts), color]


## VS PC 1.0 (E3) (2026-11-23), Vertrag e3 10.9: VS-PC-Akte als Text – „WON 3 · HARD“ (Siege aller Stufen · höchste Stufe mit Sieg),
## „WON 0“ nach Partien ohne Sieg, sonst „NEW“ (Profiles.vspc_record liest nur stats.vspc_*)
static func _vspc_record_text(profile: Dictionary) -> String:
	var rec := Profiles.vspc_record(profile)
	var won := int(rec.get("won", 0))
	var best := str(rec.get("best", ""))
	if won > 0:
		return "WON %d" % won + ("  ·  " + best.to_upper() if best != "" else "")
	return "WON 0" if int(rec.get("played", 0)) > 0 else "NEW"


static func _owned(profile: Dictionary) -> Array:
	return profile.get("owned", []) if profile.get("owned") is Array else []


## Gemerkter Port der Seite MULTIPLAYER (nur gültige Werte, sonst die Vorgabe)
static func _net_port() -> int:
	var port := str(Profiles.get_setting(NET_PORT_SETTING, NET_DEFAULT_PORT)).to_int()
	return port if port >= 1024 and port <= 65535 else NET_DEFAULT_PORT


# --- Maße und Freihalte-Flächen --------------------------------------------------------------------------------------

## Freihalte-Flächen der Hauptseite für die Enter-Zeile (chat_line): die Werkzeugzeile (die Zeile erscheint darüber) und ein offenes
## SERVICE RECORD – Leinwand-Rechtecke wie net_lobby.keep_out
func _main_keep_out() -> Array:
	var out: Array = []
	for c: Variant in [_tools_row, _record_panel]:
		if c == null or not is_instance_valid(c) or not (c as Control).is_visible_in_tree():
			continue
		var control := c as Control
		var r: Rect2 = control.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, control.size)
		if r.has_area():
			out.append(r)
	return out


# --- Aktivieren --------------------------------------------------------------------------------------------------------

func _activate_main(id: String) -> void:
	if _done or _pending or _kind != "main":
		return
	(_stack[-1]["args"] as Dictionary)["focus"] = id
	_toggle_record(false, false)
	match id:
		"again":
			_play_again()
		"campaign":
			_navigate("campaigns")
		"missions":
			if _singles.is_empty():
				# Menü-Prüfung 2026-11-16: keine leere Seite – nur ein kurzer Hinweis (MENUE-MIX: in der Hinweiszeile)
				HoloSounds.play(HoloSounds.WEAPON_SELL)
				_flash_main(TXT_NO_SINGLES)
				return
			_navigate("missions")
		"free":
			_start_free(_free_faction, _free_police)
		"settings":
			_navigate(id)
		"vs_pc":
			_open_vs_pc()   # PARTEIEN + GEFUEHL (E2) (2026-11-23)
		"multiplayer":
			_navigate("multiplayer")   # Multiplayer Stufe 1 (2026-11-17)
		"switch":
			_navigate("profiles", {"can_back": true})
		"editor":
			_choose({"mode": "editor"})
		"quit":
			_choose({"mode": "quit"})


## FREE ROAM starten (Einsatzwahl oder PLAY AGAIN) und als letzte Partie merken
func _start_free(faction: String, police: String) -> void:
	Engine.set_meta(POLICE_META, police)   # EIN REGELWERK (E-R) (2026-11-23): main._police_pick (M10)
	_remember("free", {"faction": faction, "police": police})
	_choose({"mode": "free", "faction": faction})


## PARTEIEN + GEFUEHL (E2) (2026-11-23), Vertrag 4.2: VS PC – Sitzungsskript per load(), ensure, host_local mit der Fraktion aus
## profiles.cfg [game] faction (_free_faction); gelingt es, die Lobby mit args.local. Wird eine alte Sitzung gerade abgebaut
## (leave am Ende des Bildes), erst ein Bild warten – ensure gäbe sonst den sterbenden Knoten zurück (wie net_menu._fresh_session).
## _pending sperrt solange einen zweiten Klick.
## MENUE-MIX (2026-11-24), Bauplan 1: gibt es eine gemerkte VS-PC-Aufstellung, stellt apply_setup sie vor dem Öffnen her – die Lobby
## steht dann so, wie die letzte Partie gespielt wurde (E4b vspc_setup vorgezogen).
func _open_vs_pc() -> void:
	_pending = true
	var net: Node = await _vs_pc_session()
	_pending = false
	if _done or _kind != "main" or not is_inside_tree():
		return
	var ok := false
	if net != null and net.has_method("host_local"):
		ok = net.call("host_local", _free_faction) == true
	if not ok:
		HoloSounds.play(HoloSounds.WEAPON_SELL)
		_flash_main(TXT_VS_PC_MISSING)
		return
	var snap := _vspc_setup()   # ONSLAUGHT (2026-11-24): ein Lauf im Wellenmodus ersetzt die VS-PC-Aufstellung nicht
	if not snap.is_empty() and net.has_method("apply_setup"):
		net.call("apply_setup", snap)
	_navigate("lobby", {"local": true})


## Sitzungsknoten für VS PC (ensure des per load() gelesenen Skripts) oder null – auch für HOST AGAIN (dieselbe Sitzung)
func _vs_pc_session() -> Node:
	if not ResourceLoader.exists(NET_SESSION_PATH):
		return null
	var script: Variant = load(NET_SESSION_PATH)
	if not (script is Script) or not (script as Script).can_instantiate():
		return null
	var has_ensure := false
	for info: Dictionary in (script as Script).get_script_method_list():
		if str(info.get("name", "")) == "ensure":
			has_ensure = true
			break
	if not has_ensure:
		return null
	var old: Node = get_tree().root.get_node_or_null(NET_NODE)
	if old != null and old.is_queued_for_deletion():
		await get_tree().process_frame
		if _done or not is_inside_tree():
			return null
	var made: Variant = (script as Script).call("ensure", get_tree())
	return made as Node if made is Node else null


# --- PLAY AGAIN (Bauplan 4) ------------------------------------------------------------------------------------------

## Was das Band zeigt und PLAY AGAIN startet: {kind ("vspc" | "mp" | "campaign" | "free" | "" = Vorschlag), part (gemerkte Daten),
## kicker, title, chips [[Teil …]] (Teil = Text | {"bars": Stufe} | {"crest": Fraktion}), button, sub, hint, tip, seed, bases};
## Kampagne dazu campaign, path (Briefing), complete. Unbrauchbares (Karte/Mission fehlt) fällt auf den Vorschlag zurück.
func _again_info(profile: Dictionary) -> Dictionary:
	var last := _last_match()
	var kind := str(last.get("kind", ""))
	var part: Dictionary = last.get(kind) if last.get(kind) is Dictionary else {}
	var info := {}
	match kind:
		"vspc", "mp":
			# ONSLAUGHT (2026-11-24): ein Lauf im Wellenmodus liegt im selben Fach (Schnappschuss mit rule "onslaught")
			info = _again_ons_info(kind, part, profile) if str(part.get("rule", "")) == ONS_RULE else _again_setup(kind, part)
		"campaign":
			info = _again_campaign_info(part, profile)
		"free":
			info = _again_free_info(part)
	return info if not info.is_empty() else _again_suggest()


## VS PC bzw. Mehrspieler-Host aus dem Schnappschuss der Sitzung (setup_snapshot: map, title, shape, top_level, faction, teams …)
func _again_setup(kind: String, snap: Dictionary) -> Dictionary:
	if snap.is_empty() or (str(snap.get("map", "")) == "" and str(snap.get("path", "")) == ""):
		return {}
	var faction := PlayerFaction.sanitize(snap.get("faction", _free_faction))
	var shape := str(snap.get("shape", "")).strip_edges().to_upper()
	if shape == "":
		shape = _shape_of(snap)
	var map_title := str(snap.get("title", "")).strip_edges().to_upper()
	if map_title == "":
		map_title = str(snap.get("map", "")).replace("_", " ").to_upper()
	var chips: Array = [[map_title]]
	var top := str(snap.get("top_level", "")).strip_edges().to_lower()
	if top != "":
		chips.append(["CPU", {"bars": top}, top.to_upper()])
	chips.append([{"crest": faction}, PlayerFaction.display(faction)])
	var local := kind == "vspc"
	var info := {"kind": kind, "part": snap, "kicker": "LAST MATCH", "chips": chips, "seed": hash(str(snap.get("map", ""))),
		"bases": _snap_bases(snap)}
	if local:
		info.merge({"title": "VS PC  ·  " + shape, "button": "PLAY AGAIN  ▶", "sub": "ONE CLICK  ·  SAME SETUP",
			"hint": "STARTS THIS MATCH AGAIN AT ONCE – SAME MAP, TEAMS AND OPPONENTS",
			"tip": "Starts at once with the same map, teams, levels, factions and options. With OWN GEAR, or when the map is gone, the lobby opens instead."})
	else:
		info.merge({"title": "MULTIPLAYER  ·  " + shape, "button": "HOST AGAIN  ▶", "sub": "OPENS YOUR LOBBY  ·  SAME SETUP",
			"hint": "OPENS YOUR LOBBY WITH THE SAME SETUP – YOUR FRIENDS JOIN AS BEFORE",
			"tip": "Hosts again on port %d with the same map, mode, teams and options – your friends join with your address as before." % _net_port()})
	return info


## ONSLAUGHT (2026-11-24), Vertrag 8: Band LAST MATCH eines Laufs im Wellenmodus – Titel „ONSLAUGHT · DROP YARD“, Chips SOLO bzw. CO-OP n
## und die Fraktion, Unterzeile der Bestwert dieser Karte bei dieser Spielerzahl („BEST 112 KILLS · WAVE 9“), Skizze rally/Tore/Kisten.
## PLAY AGAIN (lokal, _again_vspc) startet den Lauf sofort wieder; HOST AGAIN (online, _again_mp) öffnet die Lobby mit derselben Karte.
func _again_ons_info(kind: String, snap: Dictionary, profile: Dictionary) -> Dictionary:
	if snap.is_empty() or (str(snap.get("map", "")) == "" and str(snap.get("path", "")) == ""):
		return {}
	var faction := PlayerFaction.sanitize(snap.get("faction", _free_faction))
	var map_title := str(snap.get("title", "")).strip_edges().to_upper()
	if map_title == "":
		map_title = str(snap.get("map", "")).replace("_", " ").to_upper()
	var squads := _snap_squads(snap)
	var best := Profiles.ons_record(profile, str(snap.get("map", "")), squads)
	var sub := "ENDLESS WAVES · NO RECORD YET"
	if not best.is_empty():
		sub = "BEST %d KILLS · WAVE %d" % [int(best.get("kills", 0)), int(best.get("wave", 0))]
	var sketch: Variant = snap.get("ons")
	var info := {"kind": kind, "part": snap, "kicker": "LAST MATCH", "title": "ONSLAUGHT · " + map_title,
		"chips": [["SOLO" if squads <= 1 else "CO-OP %d" % squads], [{"crest": faction}, PlayerFaction.display(faction)]],
		"sub": sub, "seed": hash(str(snap.get("map", ""))), "bases": [],
		"ons": (sketch as Dictionary).duplicate(true) if sketch is Dictionary else {}}
	if kind == "vspc":
		info.merge({"button": "PLAY AGAIN  ▶", "hint": "STARTS ONSLAUGHT AGAIN AT ONCE – SAME MAP, RIFLE AND MEDIKIT FOR EVERY AGENT",
			"tip": "Starts a new ONSLAUGHT run on %s at once. Endless waves – every kill counts." % map_title})
	else:
		info.merge({"button": "HOST AGAIN  ▶", "hint": "OPENS YOUR ONSLAUGHT LOBBY AGAIN – YOUR FRIENDS JOIN AS BEFORE",
			"tip": "Hosts ONSLAUGHT on %s again on port %d – your friends join with your address as before." % [map_title, _net_port()]})
	return info


## ONSLAUGHT (2026-11-24): Trupps eines Laufs aus dem Schnappschuss (CO-OP: teams[0].seats = die Spieler), mindestens 1
static func _snap_squads(snap: Dictionary) -> int:
	var teams: Variant = snap.get("teams")
	if teams is Array and not (teams as Array).is_empty() and (teams as Array)[0] is Dictionary:
		var seats: Variant = ((teams as Array)[0] as Dictionary).get("seats")
		if seats is Array:
			return clampi((seats as Array).size(), 1, 4)
	return 1


## ONSLAUGHT (2026-11-24): gemerkte VS-PC-Aufstellung für VS PC – liegt im Fach "vspc" ein Lauf im Wellenmodus, gilt die
## Aufstellung davor ("vspc_prev", von der Sitzung beim START mitgegeben), sonst die Vorgabe der Sitzung (TYCHO DUEL, 1 VS 1)
static func _vspc_setup() -> Dictionary:
	var snap := _last_part("vspc")
	if str(snap.get("rule", "")) != ONS_RULE:
		return snap
	var prev: Variant = snap.get("vspc_prev")
	return (prev as Dictionary).duplicate(true) if prev is Dictionary else {}


## ONSLAUGHT (2026-11-24): Bestwert über alle Karten und Spielerzahlen als Text – „BEST 112 · WAVE 9 · 14 RUNS“; "" ohne Lauf
static func _ons_record_text(profile: Dictionary) -> String:
	var rec := Profiles.ons_record(profile)
	if rec.is_empty():
		return ""
	var runs := int(rec.get("runs", 0))
	return "BEST %d · WAVE %d · %d %s" % [int(rec.get("kills", 0)), int(rec.get("wave", 0)), runs, "RUN" if runs == 1 else "RUNS"]


## Rückfall, wenn der Schnappschuss keine Form trägt: Plätze je Team zählen („1 VS 3“, ab drei Teams FREE FOR ALL)
static func _shape_of(snap: Dictionary) -> String:
	var per := {}
	var seats: Variant = snap.get("seats")
	if seats is Array:
		for s: Variant in (seats as Array):
			if s is Dictionary and ["human", "cpu"].has(str((s as Dictionary).get("kind", ""))):
				var t := int((s as Dictionary).get("team", 1))
				per[t] = int(per.get(t, 0)) + 1
	if per.size() >= 3:
		return "FREE FOR ALL"
	var keys: Array = per.keys()
	keys.sort()
	var counts := PackedStringArray()
	for k: Variant in keys:
		counts.append(str(per[k]))
	return " VS ".join(counts) if counts.size() >= 2 else "SKIRMISH"


## Basen der Skizze aus den Teams des Schnappschusses (Standardlage je Basenzahl; Team i auf Basis i, freie Basen gedämpft)
static func _snap_bases(snap: Dictionary) -> Array:
	var teams: Array = snap.get("teams") if snap.get("teams") is Array else []
	if teams.size() < 2:
		return []   # Koop: keine Gegenseiten
	var count := clampi(maxi(int(snap.get("map_sides", 0)), teams.size()), 2, 4)
	var spots: Array = Art.MapSketch.default_positions(count)
	var out: Array = []
	for i in count:
		var team: Dictionary = teams[i] if i < teams.size() and teams[i] is Dictionary else {}
		var t := int(team.get("team", 0))
		out.append({"pos": spots[i] if i < spots.size() else Vector2(0.5, 0.5), "letter": str(team.get("letter", "")),
			"color": Art.TEAM_COLORS[(t - 1) % Art.TEAM_COLORS.size()] if t >= 1 else BASE_IDLE,
			"label": str(team.get("label", ""))})
	return out


## Kampagne: Briefing der nächsten nicht gewonnenen Mission (komplett → die Kette); Einzelmission: dieselbe noch einmal
func _again_campaign_info(part: Dictionary, profile: Dictionary) -> Dictionary:
	var campaign := PlayerFaction.sanitize_campaign(part.get("campaign", ""))
	var path := str(part.get("path", ""))
	if campaign == "":
		if not _missions.has(path):
			return {}
		var summary: Dictionary = _summaries.get(path, {}) if _summaries.get(path) is Dictionary else {}
		var side := PlayerFaction.sanitize(summary.get("faction", PlayerFaction.DEFAULT))
		var label := str(summary.get("title", "UNTITLED OPERATION")).strip_edges().to_upper()
		return {"kind": "campaign", "part": part, "campaign": "", "path": path, "complete": false, "kicker": "LAST PLAYED",
			"title": "SINGLE MISSION", "chips": [[label], [{"crest": side}, PlayerFaction.display(side)]],
			"button": "PLAY AGAIN  ▶", "sub": "SAME MISSION  ·  BRIEFING", "hint": "OPENS THE BRIEFING OF THIS MISSION AGAIN",
			"tip": "Opens the briefing of %s again – ACCEPT MISSION starts it." % label, "seed": hash(path), "bases": []}
	var chain: Array = _chains.get(campaign, []) if _chains.get(campaign) is Array else []
	if chain.is_empty():
		return {}
	var progress := Profiles.campaign_progress(profile, campaign, chain)
	var faction := PlayerFaction.campaign_faction(campaign)
	var count := "%d / %d" % [int(progress["done"]), int(progress["total"])]
	var info := {"kind": "campaign", "part": part, "campaign": campaign, "kicker": "LAST PLAYED",
		"title": "CAMPAIGN  ·  " + PlayerFaction.display(faction), "seed": hash(campaign + path), "bases": []}
	if bool(progress.get("complete", false)):
		info.merge({"path": "", "complete": true, "chips": [[{"crest": faction}, "CAMPAIGN COMPLETE"], [count]],
			"button": "VIEW  ▶", "sub": "ALL MISSIONS WON", "hint": "CAMPAIGN WON – PICK ANY MISSION TO PLAY AGAIN",
			"tip": "Every mission of this campaign is won. Opens the chain – replay any mission you like."})
		return info
	var next: Dictionary = progress.get("next", {}) if progress.get("next") is Dictionary else {}
	var next_path := str(next.get("path", ""))
	if next_path == "" or not _missions.has(next_path):
		return {}
	var title := str(next.get("title", "")).strip_edges().to_upper()
	info.merge({"path": next_path, "complete": false,
		"chips": [[{"crest": faction}, "NEXT  %02d  %s" % [int(progress.get("next_index", 0)) + 1, title]], [count]],
		"button": "CONTINUE  ▶", "sub": "NEXT MISSION  ·  BRIEFING", "hint": "OPENS THE BRIEFING OF YOUR NEXT MISSION",
		"tip": "Opens the briefing of your next mission – %s. ACCEPT MISSION starts it." % title})
	return info


func _again_free_info(part: Dictionary) -> Dictionary:
	var faction := PlayerFaction.sanitize(part.get("faction", _free_faction))
	var police := _sanitize_police(part.get("police", _free_police))
	return {"kind": "free", "part": {"faction": faction, "police": police}, "kicker": "LAST PLAYED", "title": "FREE ROAM",
		"chips": [[{"crest": faction}, PlayerFaction.display(faction)], [_police_chip_text(police)]],
		"button": "PLAY AGAIN  ▶", "sub": "ONE CLICK  ·  THE OPEN CITY",
		"hint": "BACK INTO THE OPEN CITY AT ONCE – SAME SIDE, SAME POLICE CHECKS",
		"tip": "Starts FREE ROAM at once as %s with POLICE CHECKS %s." % [PlayerFaction.display(faction), _police_word(police)],
		"seed": hash("free_roam"), "bases": []}


## Ohne letzte Partie: VS PC 1 VS 1 mit der Vorgabe der Sitzung, startet sofort (wie „vspc“ ohne apply_setup)
func _again_suggest() -> Dictionary:
	var spots: Array = Art.MapSketch.default_positions(2)
	var bases: Array = []
	for i in mini(spots.size(), 2):
		bases.append({"pos": spots[i], "letter": "AB"[i], "color": Art.TEAM_COLORS[i], "label": "P%d" % (i + 1)})
	return {"kind": "", "part": {}, "kicker": "NEW HERE?", "title": "VS PC  ·  1 VS 1",
		"chips": [[SUGGEST_MAP], ["CPU", {"bars": "easy"}, "EASY"], [{"crest": _free_faction}, PlayerFaction.display(_free_faction)]],
		"button": "PLAY  ▶", "sub": "QUICK MATCH  ·  EASY OPPONENT",
		"hint": "A QUICK 1 VS 1 AGAINST AN EASY COMPUTER SYNDICATE – STARTS AT ONCE",
		"tip": "Your first match: you against one computer syndicate on %s, EASY. Starts at once – set up your own match under VS PC." % SUGGEST_MAP,
		"seed": hash(SUGGEST_KEY), "bases": bases}


func _play_again() -> void:
	var part: Dictionary = _again.get("part") if _again.get("part") is Dictionary else {}
	match str(_again.get("kind", "")):
		"vspc":
			_again_vspc(part)
		"mp":
			_again_mp(part)
		"campaign":
			_again_campaign()
		"free":
			_start_free(PlayerFaction.sanitize(part.get("faction", _free_faction)), _sanitize_police(part.get("police", _free_police)))
		_:
			_again_vspc({})   # NEW HERE?: VS PC mit der Vorgabe, sofort


## VS PC noch einmal: lokale Sitzung, Aufstellung über apply_setup (dieselben Setter wie die Lobby), Wallet, dann START ohne Lobby –
## nur mit STANDARD KIT und wenn can_start; sonst (OWN GEAR braucht die Ausrüstungszeilen, Karte fehlt, Startgrund) die Lobby mit Grund
## (args.notice – die Lobby zeigt ihn, wenn sie ihn liest)
func _again_vspc(snap: Dictionary) -> void:
	_pending = true
	var net: Node = await _vs_pc_session()
	_pending = false
	if _done or _kind != "main" or not is_inside_tree():
		return
	var faction := PlayerFaction.sanitize(snap.get("faction", _free_faction))
	if net == null or not net.has_method("host_local") or net.call("host_local", faction) != true:
		HoloSounds.play(HoloSounds.WEAPON_SELL)
		_flash_main(TXT_VS_PC_MISSING)
		return
	var reason := ""
	if not snap.is_empty() and (not net.has_method("apply_setup") or net.call("apply_setup", snap) != true):
		reason = TXT_AGAIN_MAP
	_wallet_to(net)
	var opts: Dictionary = snap.get("options") if snap.get("options") is Dictionary else {}
	# ONSLAUGHT (2026-11-24): der Wellenmodus bringt sein Kit mit – keine Ausrüstungszeilen, also auch kein Halt in der Lobby
	if reason == "" and str(opts.get("gear", GEAR_EQUAL)) != GEAR_EQUAL and str(snap.get("rule", "")) != ONS_RULE:
		reason = TXT_AGAIN_GEAR
	if reason == "" and net.has_method("can_start") and net.call("can_start") == true \
			and net.has_method("start_game") and net.call("start_game") == true:
		_choose({"mode": "net"})   # Kamerafahrt, dann Ladebild – die Lobby wird übersprungen
		return
	if reason == "" and net.has_method("start_problem"):
		reason = str(net.call("start_problem"))
	_navigate("lobby", {"local": true, "notice": reason})


## Eigene Wallet an die Sitzung wie die Lobby (_send_wallet): Profiles.wallet_of mit FREE ROAM und der gewählten Karte
func _wallet_to(net: Node) -> void:
	if net == null or not net.has_method("set_wallet"):
		return
	var m: Variant = net.get("map")
	var key := str((m as Dictionary).get("key", "")) if m is Dictionary else ""
	var w := Profiles.wallet_of(Profiles.active(), [key] if key != "" else [])
	if not w.is_empty():
		net.call("set_wallet", w)


## Mehrspieler-Host noch einmal: host(Port, Modus, Fraktion) + apply_setup, dann Stapel main → multiplayer → lobby {again: true}
## (die Lobby stellt dann nicht die gemerkte Karte her); scheitert host, die Seite MULTIPLAYER mit dem Grund
func _again_mp(snap: Dictionary) -> void:
	_pending = true
	var net: Node = await _vs_pc_session()
	_pending = false
	if _done or _kind != "main" or not is_inside_tree():
		return
	if net == null or not net.has_method("host"):
		HoloSounds.play(HoloSounds.WEAPON_SELL)
		_flash_main(TXT_MP_MISSING)
		return
	var faction := PlayerFaction.sanitize(snap.get("faction", _free_faction))
	if net.call("host", _net_port(), str(snap.get("mode", "")), faction) != true:
		HoloSounds.play(HoloSounds.WEAPON_SELL)
		var why: Variant = net.get("last_failure")
		_jump([{"kind": "multiplayer", "args": {"notice": str(why) if why != null else ""}}])
		return
	if net.has_method("apply_setup"):
		net.call("apply_setup", snap)
	_jump([{"kind": "multiplayer", "args": {}}, {"kind": "lobby", "args": {"again": true}}])


## Kampagne weiter: Stapel wie _route_briefing (Kampagnenkarten → Kette → Briefing); komplett → die Kette
func _again_campaign() -> void:
	var campaign := str(_again.get("campaign", ""))
	if bool(_again.get("complete", false)) and campaign != "":
		_jump([{"kind": "campaigns", "args": {"focus": campaign}}, {"kind": "campaign", "args": {"campaign": campaign}}])
		return
	var path := str(_again.get("path", ""))
	if path == "" or not _missions.has(path):
		HoloSounds.play(HoloSounds.WEAPON_SELL)
		_flash_main("MISSION NOT FOUND")
		return
	_pending = true
	_again_route.call_deferred(path)


func _again_route(path: String) -> void:
	if _done:
		return
	_route_briefing(path)   # false (gesperrt): der Weg endet bei der Liste
	_show_top()


## Mehrere Seiten auf einmal stapeln und die oberste zeigen – im nächsten Schritt, nur einmal (wie _navigate)
func _jump(entries: Array) -> void:
	if _done or _pending:
		return
	_pending = true
	_push_all.call_deferred(entries)


func _push_all(entries: Array) -> void:
	if _done:
		return
	for entry: Variant in entries:
		if entry is Dictionary:
			_stack.append(entry as Dictionary)
	_show_top()


## Gibt es diese Funktion in profiles.gd? (last_match/remember_match baut Trupp SITZUNG parallel – nie hart aufrufen)
static func _profiles_can(method: String) -> bool:
	for info: Dictionary in (Profiles as Script).get_script_method_list():
		if str(info.get("name", "")) == method:
			return true
	return false


static func _last_match() -> Dictionary:
	if not _profiles_can("last_match"):
		return {}
	var got: Variant = (Profiles as Script).call("last_match")
	return got if got is Dictionary else {}


static func _last_part(kind: String) -> Dictionary:
	var part: Variant = _last_match().get(kind)
	return part if part is Dictionary else {}


## Partie merken (Profiles.remember_match: nur mit Profil, nie im Editor-Testlauf, einmal je Start)
static func _remember(kind: String, data: Dictionary) -> void:
	if _profiles_can("remember_match"):
		(Profiles as Script).call("remember_match", kind, data)


# ==============================================================================
#  KAMPAGNENKARTEN
# ==============================================================================

func _build_campaigns(args: Dictionary) -> Control:
	var profile := Profiles.active()
	var page := Control.new()
	page.name = "CampaignsPage"
	var column := Kit.page_frame(page)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 14)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(head)
	head.add_child(Kit.header_box("OPERATIONS  ·  CAMPAIGN", "SELECT CAMPAIGN", HoloStyle.COL_WHITE,
		"Choose your side. Missions unlock one after another – win one to open the next."))
	head.add_child(Kit.user_box(profile))
	column.add_child(Kit.spacer())
	var cards := HBoxContainer.new()
	cards.add_theme_constant_override("separation", 18)
	cards.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(cards)
	var focus := str(args.get("focus", ""))
	for entry: Dictionary in PlayerFaction.CAMPAIGNS:
		var card := _campaign_card(entry, profile)
		cards.add_child(card)
		if _focus_target == null or str(entry["key"]) == focus:
			_focus_target = card
	column.add_child(Kit.spacer())
	var footer := HBoxContainer.new()
	footer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(footer)
	footer.add_child(_back_button(page))
	return page


func _campaign_card(entry: Dictionary, profile: Dictionary) -> HoloButton:
	var key := str(entry["key"])
	var color: Color = entry["color"]
	var chain: Array = _chains.get(key, []) if _chains.get(key) is Array else []
	var progress := Profiles.campaign_progress(profile, key, chain) if not chain.is_empty() else \
		{"done": 0, "total": 0, "complete": false, "next": {}}
	var card := HoloButton.new("", 15)
	card.accent = color
	card.chamfer = true
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.custom_minimum_size = Vector2(0.0, 340.0)
	card.press_sound = HoloSounds.MAP_LOCK
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.offset_left = 24.0
	box.offset_right = -24.0
	box.offset_top = 18.0
	box.offset_bottom = -18.0
	box.add_theme_constant_override("separation", 8)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(box)
	box.add_child(Kit.make_label("CAMPAIGN  ·  PLAY AS " + PlayerFaction.display(str(entry["faction"])), 11, color, "tracked"))
	var title := Kit.make_label(str(entry["title"]), 26, color, "title")
	title.autowrap = true
	box.add_child(title)
	box.add_child(Kit.Rule.new(Color(color, 0.4)))
	box.add_child(Kit.body_label(str(entry.get("tagline", "")), 14))
	box.add_child(Kit.spacer())
	var count := HBoxContainer.new()
	count.add_theme_constant_override("separation", 10)
	count.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(count)
	count.add_child(Kit.make_label("%d / %d" % [int(progress["done"]), int(progress["total"])], 30, HoloStyle.COL_WHITE, "title"))
	var words := VBoxContainer.new()
	words.add_theme_constant_override("separation", 0)
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	count.add_child(words)
	words.add_child(Kit.make_label("MISSIONS", 10, HoloStyle.COL_TEXT_DIM, "tracked"))
	words.add_child(Kit.make_label("WON", 10, HoloStyle.COL_TEXT_DIM, "tracked"))
	box.add_child(Kit.PipBar.new(int(progress["done"]), int(progress["total"]), color))
	var next: Dictionary = progress.get("next", {}) if progress.get("next") is Dictionary else {}
	if int(progress["total"]) == 0:
		var empty := Kit.body_label("NO MISSIONS YET – ADD THEM IN THE MISSION EDITOR (MISSION TAB → CAMPAIGN)", 11,
			HoloStyle.COL_TEXT_DIM)
		box.add_child(empty)
	elif bool(progress.get("complete", false)):
		box.add_child(Kit.make_label("CAMPAIGN COMPLETE", 14, HoloStyle.COL_GOLD, "title"))
	else:
		box.add_child(Kit.clip_label("NEXT  ▶  " + str(next.get("title", "")).to_upper(), 14, HoloStyle.COL_WHITE, "bold"))
	card.focus_entered.connect(func() -> void:
		if _kind == "campaigns" and not _stack.is_empty():
			(_stack[-1]["args"] as Dictionary)["focus"] = key)
	card.pressed.connect(func() -> void:
		if _kind == "campaigns" and not _done and not _pending:
			(_stack[-1]["args"] as Dictionary)["focus"] = key
			_navigate("campaign", {"campaign": key}))
	return card


func _back_button(page: Control) -> HoloButton:
	var button := HoloButton.new("◀  BACK", 14)
	button.press_sound = HoloSounds.CANCEL
	button.focus_mode = Control.FOCUS_NONE   # zurück geht über Esc; die Tastatur bleibt bei den Einträgen
	button.custom_minimum_size = Vector2(150.0, 36.0)
	button.pressed.connect(func() -> void: _on_page_back(page))
	return button


# ==============================================================================
#  KETTE / EINZELMISSIONEN
# ==============================================================================

func _build_chain(kind: String, args: Dictionary) -> Dictionary:
	var campaign := PlayerFaction.sanitize_campaign(args.get("campaign", "")) if kind == "campaign" else ""
	if kind == "campaign" and campaign == "":
		return {}
	var missions: Array = _chains.get(campaign, []) if campaign != "" else _singles
	var screen := CampaignScreen.new()
	screen.setup(campaign, missions, _summaries, _stage, str(args.get("focus", "")))
	screen.back.connect(func() -> void: _on_page_back(screen))
	screen.open_mission.connect(func(path: String) -> void: _on_open_mission(screen, path))
	var note := str(args.get("flash", ""))
	if note != "":
		screen.flash(note)
		args.erase("flash")
	return {"page": screen, "faction": PlayerFaction.campaign_faction(campaign) if campaign != "" else PlayerFaction.DEFAULT}


func _on_open_mission(screen: Control, path: String) -> void:
	if _done or screen != _page:
		return
	if not _can_play(path):
		HoloSounds.play(HoloSounds.WEAPON_SELL)
		return
	(_stack[-1]["args"] as Dictionary)["focus"] = path
	_navigate("briefing", {"path": path})


# ==============================================================================
#  BRIEFING
# ==============================================================================

## Briefing auf der Bühne. Lässt sich die Mission nicht laden, geht die Wahl wie früher direkt an main.gd – das meldet
## den Fehler und kehrt ins Menü zurück. Gesperrtes wird nie gebaut.
func _build_briefing(args: Dictionary) -> Dictionary:
	var path := str(args.get("path", ""))
	var entry: Dictionary = _missions.get(path, {}) if _missions.get(path) is Dictionary else {}
	if entry.is_empty():
		_choose({"mode": "mission", "path": path})
		return {}
	if not _can_play(path):
		return {}
	var summary: Dictionary = entry["summary"]
	var data: Dictionary = entry["data"]
	var faction := PlayerFaction.sanitize(summary.get("faction", PlayerFaction.DEFAULT))
	# Post ist da – den Ton spielt das Briefing (options.mail), damit er nie doppelt kommt: über NEXT MISSION ▶ kommt sie
	# neu herein ("new"), aus der Liste wird sie geöffnet ("auto": mail.wav, bei einer nie gespielten Mission dazu die
	# Ansage „new mail“)
	# path: das Briefing erkennt daran „schon gewonnen“ (Profiles.has_won) und zeigt den Wiederholungslohn
	var mail := str(args.get("mail", ""))
	var options := {"campaign": str(summary.get("campaign", "")), "faction": faction, "stage": _stage, "path": path,
		"mail": mail if mail == "new" or mail == "none" else "auto"}
	var screen := BriefingScreen.new()
	screen.accepted.connect(func(loadout: Array) -> void: _on_briefing_accepted(screen, path, loadout))
	screen.back.connect(func() -> void: _on_page_back(screen))
	return {"page": screen, "faction": faction, "late": func() -> void: screen.setup(data, options)}


## ACCEPT MISSION: chosen wie bisher ({"mode":"mission","path","loadout"}); nach dem Einsatz zurück zur Liste, aus der
## die Mission kam (Kette oder Einzelmissionen)
func _on_briefing_accepted(screen: Control, path: String, loadout: Array) -> void:
	if _done or screen != _page:
		return
	var back_to := {}
	if _stack.size() >= 2:
		var from: Dictionary = _stack[-2]
		var args: Dictionary = from["args"]
		match str(from["kind"]):
			"campaign":
				back_to = {"open": "campaign", "campaign": str(args.get("campaign", "")), "path": path}
			"missions":
				back_to = {"open": "missions", "path": path}
	# Für die Dienstakte: „zuletzt gespielt“ (das Profil kennt nur Siege und Versuche, keinen Zeitpunkt je Start)
	var user := Profiles.active_id()
	if user != "":
		Profiles.set_setting(LAST_MISSION_SETTING + user, {"path": path, "time": int(Time.get_unix_time_from_system())})
	# MENUE-MIX (2026-11-24): PLAY AGAIN der Hauptseite – Kampagne (bzw. "" = Einzelmission) und Pfad
	_remember("campaign", {"campaign": _campaign_of(path), "path": path})
	_choose({"mode": "mission", "path": path, "loadout": loadout}, back_to)


# ==============================================================================
#  SEITEN ANDERER ARBEITSPAKETE (SETTINGS)
# ==============================================================================

## Vertrag: extends Control, signal back, optional func setup(stage). Zur Laufzeit geladen (siehe PAGE_SCRIPTS).
func _build_foreign(kind: String, args: Dictionary = {}) -> Dictionary:
	var path := str(PAGE_SCRIPTS.get(kind, ""))
	var page: Control = null
	if path != "" and ResourceLoader.exists(path):
		var script: Variant = load(path)
		if script is Script and script.can_instantiate():
			var made: Variant = script.new()
			if made is Control:
				page = made
			elif made is Node:
				(made as Node).free()
	if page == null:
		push_warning("Menü: %s fehlt oder lässt sich nicht laden – die Seite steht als OFFLINE da" % path)
		return {"page": _offline_page(kind)}
	page.name = str(PAGE_TITLES.get(kind, kind)).capitalize().replace(" ", "")
	if page.has_signal("back"):
		page.connect("back", _on_page_back.bind(page))
	var setup := func() -> void:
		if page.has_method("setup"):
			page.call("setup", _stage)
	return {"page": page, "late": setup,
		"faction": PlayerFaction.sanitize(args.get("faction", PlayerFaction.DEFAULT))}


## Multiplayer Stufe 1 (2026-11-17): Seiten MULTIPLAYER (net_menu.gd) und LOBBY (net_lobby.gd) – wie _build_foreign zur
## Laufzeit geladen, aber mit dem Netz-Seitenvertrag: setup(stage, args) im Baum ("late"); Signale back (eine Seite
## zurück, vorher before_back – siehe _pop_from), open_lobby (MULTIPLAYER → LOBBY, sobald die Sitzung in der Lobby steht)
## und start_game (START ist da: Kamerafahrt, dann chosen {"mode": "net"}). Alle drei nur von der GEZEIGTEN Seite: Die
## alte klappt nach einem Wechsel noch kurz weg und hört solange weiter auf die Sitzung.
## args.notice (Auftrag {"open": "multiplayer", "notice"}) gilt nur für EIN Zeigen – danach gelöscht, sonst stünde
## „CONNECTION LOST“ nach jedem Zurück aus der Lobby wieder da.
func _build_net_page(kind: String, args: Dictionary) -> Dictionary:
	var path := str(PAGE_SCRIPTS.get(kind, ""))
	var page: Control = null
	if path != "" and ResourceLoader.exists(path):
		var script: Variant = load(path)
		if script is Script and script.can_instantiate():
			var made: Variant = script.new()
			if made is Control:
				page = made
			elif made is Node:
				(made as Node).free()
	if page == null:
		push_warning("Menü: %s fehlt oder lässt sich nicht laden – die Seite steht als OFFLINE da" % path)
		return {"page": _offline_page(kind)}
	if page.has_signal("back"):
		page.connect("back", _on_page_back.bind(page))
	if page.has_signal("open_lobby"):
		page.connect("open_lobby", func() -> void:
			if page == _page and _kind == "multiplayer" and not _done:
				_navigate("lobby"))
	if page.has_signal("start_game"):
		page.connect("start_game", func() -> void:
			if page == _page and not _done:
				_choose({"mode": "net"}))
	var setup := func() -> void:
		if page.has_method("setup"):
			page.call("setup", _stage, args)
		args.erase("notice")
	return {"page": page, "late": setup}


func _offline_page(kind: String) -> Control:
	var page := Control.new()
	page.name = "OfflinePage"
	var column := Kit.page_frame(page)
	column.add_child(Kit.header_box("TERMINAL OFFLINE", str(PAGE_TITLES.get(kind, kind.to_upper())), HoloStyle.COL_WHITE))
	var box := HoloBox.new()
	box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(box)
	box.add_child(Kit.body_label("This terminal is not installed yet.", 15, HoloStyle.COL_TEXT_DIM))
	var footer := HBoxContainer.new()
	column.add_child(footer)
	footer.add_child(_back_button(page))
	return page
