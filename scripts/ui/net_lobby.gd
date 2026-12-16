extends Control
## net_lobby.gd – SEITE LOBBY IM HAUPTMENÜ: VS PC und Online (Host/Mitspieler, VERSUS/CO-OP) auf EINER Seite (W7, Grundsatz EIN
## Regelwerk). Herkunft: Multiplayer Stufe 1 (2026-11-17) und 4 (2026-11-18), Versus 0.9 (E1), Chat + Cheats (2026-11-22), EIN REGELWERK
## (E-R), PARTEIEN + GEFUEHL (E2), VS PC 1.0 (E3), E4a (alle 2026-11-23) – deren Regeln, Texte und Sitzungsaufrufe gelten unverändert.
##
## MENUE-MIX (2026-11-24), Bauplan scratchpad menue_bau/PLAN.md 2/5 (Entwurf A „ein Blick“, Vorlagen menue_einfach/einblick/*.html,
## Nutzer: „das Menü ist echt kompliziert geworden, das muss einfach und schnell verständlich sein“): NUR DIE ANSICHT IST NEU. Regeln,
## Startgründe, Plätze und Optionen stehen in net_session.gd; die Seite ruft wie bisher set_seat, cycle_seat, set_team, set_cpu_faction,
## set_cpu_levels, set_preset, set_map, set_mode, set_option, set_handicap, set_team_handicap, set_faction, set_ready, set_gear,
## set_wallet, start_game (alle _choose_*/_cycle_*-Wege von E2–E4a bleiben, dazu Wege mit festem Wert für die neuen Knöpfe).
##   DREI VERANKERTE EBENEN statt einer Spalte (Befund F1 aus E4a: die Fußzeile fiel bei 16:9 aus dem Bild): Kopf (oben, HEAD_H), Fuß
##   (unten verankert, FOOT_H samt StartReason), Körper dazwischen (clip_contents; keine Mindesthöhe über ≈ 450 px, die rechte Spalte rollt
##   notfalls). Bezugsfläche 1152 × 648 für jede 16:9-Fenstergröße (canvas_items/expand).
##   Kopf    HeadKicker („SKIRMISH“ / „MULTIPLAYER · YOU HOST“ / „MULTIPLAYER · CONNECTED TO …“), HeadTitle „VS PC“; online statt des
##           Titels das Segment ModeVersus | ModeCoop (Host) bzw. ModeValue (Mitspieler), Host dazu HostAddress (Klick kopiert die
##           Adresse). Rechts RuleChips: Chip_mode, Chip_series, Chip_time, Chip_rank und Chip_<option> nur bei ≠ Vorgabe (Punkt) – Klick
##           öffnet MORE OPTIONS.
##   Körper  links MapPanel: MapView (lobby_art.MapSketch – Basen in Teamfarbe mit „P1 · P3“, Lage aus mp.bases/seating der Karte),
##           MapTitle, MapFacts (Beschreibung beim Darüberfahren), ChangeMapButton → Ebene MapPicker. Rechts (RightScroll) PresetRow
##           (Preset_1v1/2v2/1v3/ffa mit Bild; FREE FOR ALL gesperrt mit Grund), je Team TeamBlock_<X> mit Band TeamHead_<X> (→ TeamPanel,
##           HcpTeamBadge_<X>) und Platzkarten SeatRow_<n> (Klick → SeatPanel): CpuFaction_<n> (Wappen, links vor/rechts zurück), Name,
##           AgentPips_<n>, HcpBadge_<n> (nur ≠ 100 %), Seat_<n> (Stufenbalken, links nächste/rechts vorige Stufe, nur EASY … IMPOSSIBLE+)
##           mit LevelText_<n>; online je Mensch Ready_<n>, Ping_<n>, MapFlag_<n> (nur ohne MAP OK); offener Platz INVITE + SeatAddress_<n>
##           + SeatCpu_<n>/SeatClose_<n>. Geschlossene Plätze haben keine Karte – AddSeat_<X> „+ ADD CPU“ je Team. VsLine mit ForcesLine.
##           CO-OP: PlayerRow_<n> + WaitingRow (Host: InviteBox mit InviteAddress).
##   Fuß     LeaveButton, EnterHint (Klick öffnet die Enter-Zeile), NoticeLine (Meldungen) über HoverHint (Erklärung unter der Maus),
##           MoreButton + MoreBadge (Zahl geänderter Optionen), StartReason über dem Hauptknopf: StartButton (Host – online setzt er READY
##           mit und startet in EINEM Klick) bzw. ReadyButton (Mitspieler).
##   Ebenen  SeatPanel (je Platz: SLOT Kind_<n>_*, LEVEL Level_<n>_* + LevelHint_<n> + LevelAll, TEAM Team_<n>_<X>, FACTION
##           CpuFaction_<n>_<key> bzw. eigener Platz Faction_<key>, HEALTH Hcp_<n>_<v>, SQUAD GEAR Gear_<slot>…, SeatRemove), TeamPanel
##           (HcpTeam_<X>_<n>), MorePanel (OptGear_*, OptTeam_*, OptAgents_*, OptCity_*, OptFactions_* + RequiresLine, OptPolice_* /
##           PoliceValue, VersusLine, MoreNote, PerfLine, FullWarnLine; Mitspieler OptionsValue/MoreValue), MapPicker (MapList, MapRow_<key>).
##           Sie liegen über der Seite, werden auf den Körper geklemmt und rollen; _refresh baut sie NICHT neu (nur Werte; neu nur, wenn
##           sich der Aufbau des gezeigten Platzes ändert). Esc schließt zuerst die offene Ebene.
##   Konsole/Chat: KEIN Kasten mehr (ConsoleBox/ChatBox/ChatLines/ChatInput und set_dock entfallen) – die Enter-Zeile (/root/ChatLine)
##           zeichnet ungedockt mit Platte und weicht keep_out() aus: Fuß, rechte Spalte, offene Ebene.
##   Weg: YOU-Kasten, SummaryLine, SupportsLine, MapDesc (Text steht als Tooltip/Hinweis an MapFacts), Stil-Text AUTO.
##
## ONSLAUGHT (2026-11-24), Vertrag scratchpad onslaught/VERTRAG.md 8 (Notiz simple-menus): CO-OP-Ansicht mit einer Onslaught-Karte (Eintrag
##   "rule": "onslaught") – Kopf HeadTitle „ONSLAUGHT“ (lokal; online wie heute das Modus-Segment), Regel-Chips Chip_ons_waves ENDLESS WAVES ·
##   Chip_ons_kit RIFLE + MEDIKIT · Chip_ons_supply SUPPLY DROPS · Chip_ons_best BEST n (Profiles.ons_record, nur mit Lauf) – nur Anzeige,
##   Erklärung beim Darüberfahren; keine Presets, keine CPU-Karten, kein MoreButton, keine GearBox (statt ihrer OnsKitLine in der rechten
##   Spalte und OnsKitHint im eigenen SeatPanel: EVERY AGENT: LONG RANGE RIFLE + MEDIKIT); lokal keine Einladung/WaitingRow (Plätze 2–4
##   geschlossen). Skizze MapView mit rally/Toren/Kistenpunkten (lobby_art MapSketch.ons). Kartenwahl: Abschnitt ONSLAUGHT vor VERSUS MAPS
##   (rot-orange), Zeilenmarke „ONSLAUGHT · 1–4 PLAYERS“, Tooltip = die Regelkarte (Vertrag 1); lokal sichtbar. Ein Spieler genügt (START).
##
## OWN-Ausrüstung wird zusammengestellt WIE IM BRIEFING (briefing_screen._init_loadouts/_result_loadout, über BriefingData) – siehe
## _gear_context; was jeder Platz mitnimmt, geht als vier Listen an die Sitzung (set_gear). Die eigene WALLET (Profiles.wallet_of) geht
## beim Öffnen und nach jedem Kartenwechsel an die Sitzung (set_wallet).
##
## DIE NETZ-SITZUNG wird NUR über ihren Knoten /root/NetSession angesprochen (untypisiert; Skript nur per load(), Konstanten gespiegelt).
## Signale: lobby_changed → _refresh; notice → Meldungszeile; start_received → start_game; session_ended (Mitspieler: Host weg) →
## NetSession.last_notice = Grund, dann back; state_changed IDLE → back. Gemerkt in profiles.cfg [game]: mp_mode, mp_faction, mp_map.
##
## ÖFFENTLICH (Seitenvertrag mit main_menu.gd)
##   signal back                                ◀ BACK/LEAVE bzw. Sitzung zu Ende (Esc behandelt das Menü, offene Ebene zuerst hier)
##   signal start_game                          START ist da – ab ins Spiel
##   func setup(stage: Control, args: Dictionary) -> void   args.local (VS PC), args.again (PLAY AGAIN online: gemerkte Karte NICHT
##                                              wieder wählen), args.notice (Meldung beim Öffnen)
##   func before_back() -> void                 Sitzung verlassen (leave("")) – das Menü ruft es vor dem Zurückgehen; NIE im _exit_tree
##   func focus_default() -> void
##   func keep_out() -> Array                   Freihalte-Flächen der Enter-Zeile (Leinwand-Rechtecke)
##   var host_changed_last / host_changed_count  Mitspieler: letzte Meldung HOST CHANGED (Testtreiber)

signal back
signal start_game

const HoloStyle = preload("res://scripts/ui/holo/holo_style.gd")
const HoloButton = preload("res://scripts/ui/holo/holo_button.gd")
const HoloLabel = preload("res://scripts/ui/holo/holo_label.gd")
const HoloSounds = preload("res://scripts/ui/holo/holo_sounds.gd")
const Kit = preload("res://scripts/ui/campaign_screen.gd")
const Profiles = preload("res://scripts/mission/profiles.gd")
const PlayerFaction = preload("res://scripts/data/player_faction.gd")
const MissionData = preload("res://scripts/mission/mission_data.gd")     # Multiplayer Stufe 4: Ausrüstung je Karte
const BriefingData = preload("res://scripts/mission/briefing_data.gd")
const Weapons = preload("res://scripts/data/weapons.gd")
const Inventory = preload("res://scripts/data/inventory.gd")
const ChatLine = preload("res://scripts/ui/chat_line.gd")              # Enter-Zeile (lädt selbst nichts aus scripts/net)
const Modes = preload("res://scripts/data/modes.gd")                   # EIN REGELWERK (E-R): POLICE CHECKS
const Art = preload("res://scripts/ui/lobby_art.gd")                   # MENUE-MIX (2026-11-24): Skizze, Balken, Wappen, Figürchen

const NET_SESSION_PATH := "res://scripts/net/net_session.gd"
const NET_MAPS_PATH := "res://scripts/net/net_maps.gd"
const NET_NODE := "NetSession"
## Spiegel von net_session.gd (Zahlen gleich halten – die Seite liest sie nicht über den Skriptnamen)
const ST_IDLE := 0
const ST_LOBBY := 3
const ST_STARTING := 4
const MAX_PLAYERS := 4
const MODE_COOP := "coop"
const MODE_VERSUS := "versus"
const KIND_MISSION := "mission"
const KIND_FREE := "free"
const KIND_MP := "mp"
const GEAR_EQUAL := "equal"
const GEAR_OWN := "own"
const CHARGES_TAG := "charges:"          # briefing_data.gd CHARGES_TAG

const MODE_SETTING := "mp_mode"          # wie net_menu.gd – der Host behält seinen Modus für das nächste Mal
const FACTION_SETTING := "mp_faction"
const MAP_SETTING := "mp_map"            # zuletzt gewählte Karte des Hosts (Schlüssel)
const TEAM_LETTERS := ["A", "B", "C", "D"]
const NOTICE_TIME := 3.0
const PING_OK := 80
const PING_SLOW := 160

const TXT_FIREWALL := "FIRST TIME HOSTING? WINDOWS MAY ASK FOR NETWORK ACCESS – ALLOW IT FOR PRIVATE NETWORKS."
const TXT_MODE := {MODE_COOP: "CO-OP – both squads fight on the same side, shared objectives.",
	MODE_VERSUS: "VERSUS – squad against squad. You only see enemy agents your squad can see."}
const TXT_EQUAL := "EQUAL GEAR – SET BY HOST"
const TXT_STANDARD_KIT := "STANDARD KIT: UZI · MD-9 · 2 MEDIKITS"
const TXT_OWN_UNRANKED := "OWN GEAR – UNRANKED"
const TXT_OPEN_CITY := "OPEN CITY"
const TXT_ELIM := "ELIMINATION · BEST OF %d · %d:%02d"      # Werte aus mp_tuning.gd (load, nur im Versus)
const MP_TUNING_PATH := "res://scripts/net/mp_tuning.gd"
const TXT_RANKED := "RANKED"
const TXT_UNRANKED := "UNRANKED"
const TXT_GAME3_SIDE := "GAME 3 – LOSER OF GAME 2 TAKES THE WINNING SIDE"
const TXT_COOP_ONLY := "CO-OP: PICK A CO-OP MAP FIRST"
const POLICE_ITEMS := [[Modes.POLICE_RANDOM, "RANDOM", "Patrols stop and scan agents at random – as in the campaign."],
	[Modes.POLICE_ON_CAUSE, "ON CAUSE", "Police only scan agents who are suspicious or wanted, or who run with a weapon drawn."]]
const TXT_POLICE_CAPTION := "POLICE CHECKS"
const TXT_POLICE_HOST := "%s  ·  SET BY THE HOST"
const TXT_POLICE_MISSION := "%s  ·  SET BY THE MISSION"
const TXT_POLICE_MODE := "%s  ·  SET BY THE MODE"
const TXT_OWN_TIP := "Everyone brings their own weapons and mods; devices not in this mode's armoury stay home."
const SEAT_HUMAN := "human"              # Spiegel net_session.SEAT_*
const SEAT_OPEN := "open"
const SEAT_CPU := "cpu"
const SEAT_CLOSED := "closed"
const TEAM_SIZE_EQUAL := "equal"
const TEAM_SIZE_FULL := "full"
const PRESET_ITEMS := [["1v1", "1 VS 1"], ["2v2", "2 VS 2"], ["1v3", "1 VS 3"], ["ffa", "FREE FOR ALL"]]
const PRESET_HINTS := {"1v1": "1 VS 1 – you against one computer syndicate.", "2v2": "2 VS 2 – you and a partner against two.",
	"1v3": "1 VS 3 – you alone against three.", "ffa": "FREE FOR ALL – every squad for itself."}
## E4a (2026-11-23): Spiegel von MpTuning.TEAM_COLORS – Team D violett (Grün heißt „verbündet“)
const TEAM_LETTER_COLORS := [Color(0.0, 0.88, 1.0), Color(1.0, 0.40, 0.14), Color(1.0, 0.85, 0.22), Color(0.70, 0.42, 1.0)]
const LEVEL_TEXT := {"easy": "EASY", "medium": "MEDIUM", "hard": "HARD", "impossible": "IMPOSSIBLE"}
const HOST_CHANGED_MS := 1500            # höchstens eine Meldung HOST CHANGED je 1,5 s
const CPU_WORD := "CPU"
const TXT_OPEN_SEAT := "OPEN – WAITING FOR A PLAYER"
const TXT_TEAM_EQUAL := "EQUAL TEAMS – 4 AGENTS PER TEAM"
const TXT_TEAM_FULL := "FULL SQUADS – UNRANKED"
const TXT_FFA_MAP := "%s HOLDS %d SIDES – FREE FOR ALL NEEDS A 3- OR 4-SIDE MAP"
const TXT_HOST_CHANGED := "HOST CHANGED: %s"
const TXT_VS_PC := "VS PC"
const TXT_VS_PC_READY := "READY – START THE MATCH"
# --- E4a (2026-11-23): Spiegel der Sitzungsschlüssel ---
const OPT_CITY := "city"
const OPT_FACTIONS := "factions"
const OPT_AGENTS := "agents"
const OPT_TEAM_HCP := "team_hcp"
const FACTIONS_ALIGNED := "aligned"
const REQ_NEUTRAL := "factions_neutral"
const LEVEL_PLUS := "impossible+"                       # Spiegel MpTuning.LEVEL_PLUS
const PLUS_WORD := "IMPOSSIBLE+"
const HCP_HEALTH := [75, 100, 125, 150]                 # Spiegel MpTuning.HANDICAP_HEALTH
const HCP_AGENTS := [0, 1, 2, 4]                        # Spiegel MpTuning.HANDICAP_AGENTS
const AGENT_ITEMS := [4, 3, 2]                          # Spiegel MpTuning.AGENTS_CHOICES
const SEAT_AGENTS_MAX := 4                              # Spiegel MpTuning.HANDICAP_SEAT_MAX
const CITY_ITEMS := [["off", "OFF", "Empty streets – no civilians, traffic or police."],
	["calm", "CALM", "Half the civilians and traffic of the map."], ["full", "FULL", "The whole living city of the map."]]
const FACTION_ITEMS := [["neutral", "NEUTRAL", "The city treats every side alike – no allied gangs, no faction enemies. Ranked."],
	["aligned", "ALIGNED", "Your faction's friends and enemies in the city count. Unranked."]]

# --- MENUE-MIX (2026-11-24): Maße (Bezugsfläche 1152 × 648), Farben und Texte der neuen Ansicht ---
const PAGE_X := 24.0                     # Kit.MARGIN_X
const PAGE_TOP := 44.0                   # Kit.MARGIN_TOP – darüber steht die Uhr der Bühne
const PAGE_BOTTOM := 18.0                # Kit.MARGIN_BOTTOM
const HEAD_H := 52.0
const FOOT_H := 70.0
const LAYER_GAP := 8.0
const MAP_SHARE := 0.54                  # Breite der Kartentafel; die rechte Spalte nimmt den Rest
const CARD_H := 48.0
const PRESET_H := 70.0
const BAND_W := 50.0
const ADD_H := 28.0
const SEAT_PANEL_W := 586.0
const TEAM_PANEL_W := 560.0
const LAYER_PAD := 12.0
const CHIPS_OPT_MAX := 2                 # so viele geänderte Optionen als Chip, der Rest als „+N“
const LEVEL_KEYS := ["easy", "medium", "hard", "impossible", LEVEL_PLUS]   # Kreis der Stufenbalken (ohne OPEN/CLOSED)
const COL_INK := Color(0.043, 0.024, 0.125)                     # #0b0620 – Schrift auf Teamfarbe
const COL_PANEL_BG := Color(0.07, 0.035, 0.2, 0.86)
const COL_CARD_BG := Color(0.043, 0.024, 0.125, 0.8)
const COL_LAYER_BG := Color(0.055, 0.03, 0.165, 0.97)
const COL_EDGE := Color(0.659, 0.533, 0.988, 0.55)              # Flieder-Rand
const COL_EDGE_DIM := Color(0.659, 0.533, 0.988, 0.28)
const COL_CLEAR := Color(0, 0, 0, 0)
const TXT_SKIRMISH := "SKIRMISH"
const TXT_MP_HOST := "MULTIPLAYER  ·  YOU HOST  ·  PORT %d"
const TXT_MP_JOINED := "MULTIPLAYER  ·  CONNECTED TO %s : %d"
const TXT_NEEDS_BASES := "NEEDS 3–4 BASES"
const TXT_ADD_CPU := "+  ADD CPU"
const TXT_ADD_OPEN := "+  OPEN SLOT"
const TXT_MORE_OPTIONS := "MORE OPTIONS"
const TXT_DEFAULT_MARK := "•  = DEFAULT"
const TXT_AT_ONCE := "CHANGES APPLY AT ONCE"
const TXT_COPIED := "ADDRESS COPIED – %s"
const TXT_ENTER_CONSOLE := "ENTER  ·  CONSOLE"
const TXT_ENTER_CHAT := "ENTER  ·  CHAT"
const TXT_FIREWALL_SHORT := "WINDOWS MAY ASK FOR NETWORK ACCESS – CLICK ALLOW"
const TXT_MAP_LIMIT := "MAP LIMIT"
const TXT_NEEDS_SLOTS := "NEEDS 2 SLOTS"
const TXT_HOLDS_SIDES := "%s HOLDS %d SIDES"
const TXT_LEVEL_ALL := "SAME FOR ALL OPPONENTS"
# --- ONSLAUGHT (2026-11-24): Wellenmodus (Vertrag scratchpad onslaught/VERTRAG.md 1, 8) ---
const ONS_RULE := "onslaught"                           # Eintrag "rule" (net_maps RULE_ONSLAUGHT)
const COL_ONS := Color(1.0, 0.42, 0.18)                 # rot-orange: Abschnitt ONSLAUGHT, Chip ENDLESS WAVES
const TXT_ONSLAUGHT := "ONSLAUGHT"
const TXT_ONS_KIT := "EVERY AGENT: LONG RANGE RIFLE + MEDIKIT"
const TXT_ONS_READY := "READY – START THE RUN"
## Regelkarte (Vertrag 1, wörtlich – Spiegel von OnslaughtPlan.rule_lines; die Lobby lädt kein Spielskript)
const ONS_RULE_CARD := ["HOLD OUT AGAINST ENDLESS WAVES – EVERY KILL COUNTS.",
	"EVERY AGENT STARTS WITH A LONG RANGE RIFLE AND A MEDIKIT.",
	"SUPPLY DROPS AFTER EVERY WAVE: MEDIKITS AND SPECIAL WEAPONS.",
	"EVERY FIFTH WAVE IS A BOSS WAVE.",
	"IT ENDS WHEN YOUR LAST AGENT FALLS – OR WHEN YOU END THE RUN."]
## Regel-Chips im Kopf [Schlüssel, Text, Erklärung beim Darüberfahren]
const ONS_CHIPS := [["ons_waves", "ENDLESS WAVES", "Wave after wave, stronger every time – every fifth wave is a boss wave. Every kill counts."],
	["ons_kit", "RIFLE + MEDIKIT", "Every agent starts with a long range rifle and a medikit. Rifle ammo is refilled after every wave."],
	["ons_supply", "SUPPLY DROPS", "A shuttle drops a crate after every wave: medikits and special weapons."]]

## Gemerkte Wahl MISSION/OWN je Karte (Schlüssel key|sum|path) für dieses Programm – nach BACK TO LOBBY steht sie wieder so da
static var _last_choice := {}
## MENUE-MIX (2026-11-24): Basenlage je Kartendatei (einmal gelesen): {"pos": [Vector2 0..1], "seating": {Aufteilung: [Basen]}}
static var _base_cache := {}


## MENUE-MIX (2026-11-24): flacher Klickknopf (Godot-Button ohne Text, Inhalt als Kinder mit Ankern). Linksklick = pressed (auch der
## Rückfall pressed.emit der Testtreiber), Rechtsklick = back_pressed (Schalter „zurück“)
class Tap extends Button:
	signal back_pressed

	func _init() -> void:
		focus_mode = Control.FOCUS_NONE
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		text = ""

	func _gui_input(event: InputEvent) -> void:
		var mouse := event as InputEventMouseButton
		if mouse == null or mouse.button_index != MOUSE_BUTTON_RIGHT:
			return
		accept_event()
		if mouse.pressed and not disabled:
			back_pressed.emit()


## MENUE-MIX (2026-11-24): Signalbalken des Pings (Tooltip „RTT 17 MS“) – grün/gold/rot wie die alte Zahl
class PingBars extends Control:
	var ms := -2

	func _init() -> void:
		custom_minimum_size = Vector2(19.0, 12.0)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_PASS

	func set_ms(value: int) -> void:
		if value == ms:
			return
		ms = value
		tooltip_text = ("RTT %d MS" % value) if value >= 0 else "NO PING YET"
		queue_redraw()

	func _draw() -> void:
		var bars := 0
		var col := HoloStyle.COL_TEXT_DIM
		if ms >= 0:
			bars = 4 if ms < 40 else (3 if ms < PING_OK else (2 if ms < PING_SLOW else 1))
			col = HoloStyle.COL_GREEN if ms < PING_OK else (HoloStyle.COL_GOLD if ms < PING_SLOW else HoloStyle.COL_RED)
		var w := 3.0
		var gap := 1.6
		for i in 4:
			var h := size.y * (0.35 + 0.65 * float(i) / 3.0)
			var r := Rect2(Vector2(float(i) * (w + gap), size.y - h), Vector2(w, h))
			draw_rect(r, col if i < bars else Color(HoloStyle.COL_TEXT_DIM, 0.35))


var _stage: Control = null
var _args: Dictionary = {}
var _net: Node = null                # die Sitzung (untypisiert benutzt)
var _host := false
var _local := 0                      # eigene Spielernummer
var _done := false                   # start_game bzw. back gemeldet
var _ended := false                  # die Sitzung hat sich selbst beendet – before_back trennt nicht mehr
var _left := false                   # leave schon gerufen
var _signature := ""                 # was die gebauten Karten zeigen
var _last_mode := ""
var _last_options := ""
var _faction := PlayerFaction.DEFAULT
var _notice_ticket := 0

var _map_entries: Array = []         # Host: NetMaps.list_for_host
var _map_rows := {}                  # Host: Schlüssel -> HoloButton (MapRow_<key>)
var _gear_tag := ""                  # Karte, für die _ctx gilt (key|sum|path)
var _gear_view := ""                 # was die Ausrüstungszeilen zeigen
var _ctx: Dictionary = {}            # Ausrüstung der gewählten Karte (_gear_context)
var _own_choice: Array = [false, false, false, false]

var _ping_labels := {}               # Spieler -> PingBars
var _map_scroll: ScrollContainer = null
var _map_list: VBoxContainer = null
var _map_title: HoloLabel
var _map_facts: HoloLabel
var _faction_buttons := {}           # eigener Platz (SeatPanel): Faction_<key>
var _faction_tip: HoloLabel = null
var _mode_buttons := {}              # Host online: ModeVersus/ModeCoop
var _mode_value: HoloLabel = null    # Mitspieler: geltender Modus
var _gear_opt_buttons := {}          # Host: equal/own -> HoloButton (OptGear_<key>)
var _options_value: HoloLabel = null # Mitspieler: geltende Optionen
var _versus_line: HoloLabel = null   # „ELIMINATION · BEST OF 3 · 6:00 · RANKED“
var _police_buttons := {}            # Host: RANDOM/ON_CAUSE -> HoloButton
var _police_value: HoloLabel = null
var _free_row: HoloButton = null     # Kartenzeile FREE ROAM (heißt im Versus OPEN CITY)
var _info_view := ""                 # Karte|Modus, für die MapTitle/MapFacts gelten
var _tuning: Script = null           # mp_tuning.gd (nur im Versus per load)
var _gear_buttons: Array = []        # je Platz [MISSION, OWN]
var _gear_names: Array = []          # je Platz HoloLabel
var _gear_hint: HoloLabel
var _ready_button: HoloButton = null
var _ready_hint: HoloLabel = null    # MENUE-MIX: entfällt (StartReason sagt es) – bleibt null
var _start_reason: HoloLabel
var _start_button: HoloButton = null
var _notice_line: HoloLabel
var _is_local := false               # lokale Sitzung VS PC (session.local oder args.local)
var _presets_row: HBoxContainer = null
var _preset_buttons := {}            # Schlüssel -> HoloButton (Preset_<key>)
var _forces_line: HoloLabel = null
var _perf_line: HoloLabel = null
var _warn_line: HoloLabel = null
var _team_opt_buttons := {}          # Host: equal/full -> HoloButton (OptTeam_<key>)
var _summary_now: Dictionary = {}    # summary() dieses _refresh
var _setup_seen: Dictionary = {}     # Mitspieler: zuletzt gemeldeter Stand
var _setup_flash_ms := -100000
var _setup_pending := false
var _city_opt_buttons := {}          # Host: off/calm/full -> HoloButton (OptCity_<key>)
var _factions_opt_buttons := {}      # Host: neutral/aligned -> HoloButton (OptFactions_<key>)
var _agents_opt_buttons := {}        # Host: 4/3/2 -> HoloButton (OptAgents_<n>)
var _agents_row: Control = null
var _more_value: HoloLabel = null    # Mitspieler: Werte als Text (MoreValue)
var _requires_line: HoloLabel = null # Anforderung der Karte (RequiresLine)
var _more_note: HoloLabel = null     # Seitenregel der Stadt, HANDICAP-Zeile + PAY (MoreNote)
var _gear_rows: Array = []           # die vier Zeilen Gear_<slot>
var _chat_ref: WeakRef = null        # /root/ChatLine
## Mitspieler: letzte Meldung HOST CHANGED und ihre Zahl (nur lesen – Testtreiber; die Meldungszeile steht nur 3 s)
var host_changed_last := ""
var host_changed_count := 0

# --- MENUE-MIX (2026-11-24): Ansicht ---
var _head: Control = null
var _body: Control = null
var _footer: Control = null
var _park: Control = null            # unsichtbarer Halter (GearBox, VsLine), solange sie nirgends stehen
var _head_kicker: HoloLabel = null
var _head_title: HoloLabel = null
var _rule_chips: HBoxContainer = null
var _chips_sig := ""
var _map_view: Control = null        # Art.MapSketch
var _sketch_sig := ""
var _map_hint: HoloLabel = null      # Firewall-Hinweis (Host online)
var _right_scroll: ScrollContainer = null
var _right: VBoxContainer = null
var _cards: VBoxContainer = null
var _card_nodes := {}                # Platz/Spieler -> Karte
var _team_heads := {}                # Team -> TeamHead_<X>
var _vs_line: HBoxContainer = null
var _vs_word: HoloLabel = null
var _hover_line: HoloLabel = null
var _hover_owner: Control = null
var _more_button: HoloButton = null
var _more_badge: PanelContainer = null
var _more_badge_label: HoloLabel = null
var _gear_box: VBoxContainer = null
var _address_text := ""              # „192.168.1.23 : 7797“ bzw. „ONLY THIS COMPUTER …“
var _address_copy := ""              # „192.168.1.23:7797“ (Zwischenablage)
var _seats_now: Array = []
var _players_now: Array = []
var _more_vs_rows: VBoxContainer = null
var _more_rules_row: Control = null
var _more_gear_info: HoloLabel = null
# Ebenen
var _seat_panel: PanelContainer = null
var _team_panel: PanelContainer = null
var _more_panel: PanelContainer = null
var _map_picker: PanelContainer = null
var _panel_kind := ""                # "" | "seat" | "team" | "more" | "map"
var _panel_seat := 0
var _panel_team := 0
var _sp_key := ""
var _tp_key := ""
var _sp_kind := {}
var _sp_level := {}
var _sp_team := {}
var _sp_cpu_faction := {}
var _sp_health := {}
var _sp_level_hint: HoloLabel = null
var _sp_level_all: HoloButton = null
var _tp_buttons := {}
var _level_all := false              # LevelAll: Stufenwahl gilt für alle Gegner (set_cpu_levels)
var _place_pending := false


func _init() -> void:
	name = "NetLobbyPage"
	set_meta("holo_instant", true)   # MENUE-MIX (2026-11-24), Nutzer „Ja, sofort“: Lobby steht sofort (HoloStyle.is_instant)


# ==============================================================================
#  AUFBAU
# ==============================================================================

func setup(stage: Control, args: Dictionary) -> void:
	_stage = stage
	_args = args
	_net = _session()
	# PARTEIEN + GEFUEHL (E2) (2026-11-23): lokale Sitzung VS PC (Seite ohne Netzteile)
	_is_local = args.get("local") == true or (_net != null and _net.get("local") == true)
	if _net != null:
		_host = _net.get("is_host") == true
		_local = int(_net.get("local_player"))
		_faction = PlayerFaction.sanitize(_net.call("local_faction") if _net.has_method("local_faction") else
			Profiles.get_setting(FACTION_SETTING, PlayerFaction.DEFAULT))
		if _host:
			_map_entries = _list_maps()
			if _is_local:
				# E2: nur Versus-Karten + FREE ROAM (als OPEN CITY); ONSLAUGHT (2026-11-24): die Onslaught-Karten (kind "mp") bleiben drin
				_map_entries = _versus_entries(_map_entries)
	_build()
	if _net == null or int(_net.get("state")) == ST_IDLE:
		# Ohne Sitzung gibt es keine Lobby (Verbindung gerade weg) – zurück, MULTIPLAYER zeigt den Grund
		_ended = true
		_finish_back.call_deferred()
		return
	for pair: Array in [["lobby_changed", _on_lobby_changed], ["notice", _on_notice], ["start_received", _on_start_received],
			["session_ended", _on_session_ended], ["state_changed", _on_state_changed]]:
		if _net.has_signal(str(pair[0])):
			_net.connect(str(pair[0]), pair[1])
	# MENUE-MIX (2026-11-24): die Enter-Zeile nur bereitstellen – kein Andocken mehr (sie zeichnet ungedockt und weicht keep_out aus)
	var chat: Node = ChatLine.ensure(get_tree()) if is_inside_tree() else null
	_chat_ref = weakref(chat) if chat != null else null
	# Multiplayer Stufe 4: vor der ersten Partie dieser Sitzung die gemerkte Karte des Hosts wieder wählen. MENUE-MIX (2026-11-24): nicht
	# bei PLAY AGAIN online (args.again – die Sitzung hat die gemerkte Aufstellung samt Karte schon übernommen)
	if _host and not _is_local and int(_net.get("rounds")) == 0 and args.get("again") != true:
		_restore_map()
	if int(_net.get("state")) == ST_LOBBY:
		_ask("lobby_shown")
	_refresh()
	var note := str(args.get("notice", "")).strip_edges()
	if note != "":
		_flash(note, HoloStyle.COL_GOLD)
	# START schon da (der Host war schneller, als diese Seite stand)
	if int(_net.get("state")) == ST_STARTING:
		_on_start_received.call_deferred()


## MENUE-MIX (2026-11-24): drei verankerte Ebenen (Kopf, Körper, Fuß) und die vier Ebenen darüber
func _build() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_park = Control.new()
	_park.name = "Park"
	_park.visible = false
	_park.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_park)
	_head = _plain("Head")
	_anchor(_head, Control.PRESET_TOP_WIDE, PAGE_X, PAGE_TOP, -PAGE_X, PAGE_TOP + HEAD_H)
	add_child(_head)
	_build_head()
	_body = _plain("Body")
	_anchor(_body, Control.PRESET_FULL_RECT, PAGE_X, PAGE_TOP + HEAD_H + LAYER_GAP, -PAGE_X, -(PAGE_BOTTOM + FOOT_H + LAYER_GAP))
	_body.clip_contents = true
	add_child(_body)
	_build_body()
	_footer = _plain("Footer")
	_anchor(_footer, Control.PRESET_BOTTOM_WIDE, PAGE_X, -(PAGE_BOTTOM + FOOT_H), -PAGE_X, -PAGE_BOTTOM)
	add_child(_footer)
	_build_footer()
	_build_gear_box()
	_build_vs_line()
	_seat_panel = _make_layer("SeatPanel", "", "SeatPanelClose")
	_team_panel = _make_layer("TeamPanel", "", "TeamPanelClose")
	_build_more_panel()
	if _host:
		_build_map_picker()
	resized.connect(_queue_place)


## Kopf: links Kicker und Titel bzw. Modus-Segment (+ Adresse), rechts die Regel-Chips
func _build_head() -> void:
	var row := HBoxContainer.new()
	row.name = "HeadRow"
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.add_theme_constant_override("separation", 12)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_head.add_child(row)
	var left := VBoxContainer.new()
	left.name = "HeadLeft"
	left.add_theme_constant_override("separation", 1)
	left.alignment = BoxContainer.ALIGNMENT_CENTER
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(left)
	if _host and not _is_local:
		var found := _addresses()
		var port := int(_net.get("port")) if _net != null else 0
		_address_text = ("%s : %d" % [found[0], port]) if not found.is_empty() else "ONLY THIS COMPUTER (127.0.0.1 : %d)" % port
		_address_copy = ("%s:%d" % [found[0], port]) if not found.is_empty() else "127.0.0.1:%d" % port
	_head_kicker = Kit.make_label(_kicker_text(), 11, HoloStyle.COL_CYAN, "tracked")
	_head_kicker.name = "HeadKicker"
	left.add_child(_head_kicker)
	var title_row := HBoxContainer.new()
	title_row.name = "HeadTitleRow"
	title_row.add_theme_constant_override("separation", 10)
	title_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left.add_child(title_row)
	_head_title = Kit.make_label(TXT_VS_PC if _is_local else "LOBBY", 26, HoloStyle.COL_WHITE, "title")
	_head_title.name = "HeadTitle"
	_head_title.visible = _is_local   # online steht an seiner Stelle das Modus-Segment bzw. der Modus
	title_row.add_child(_head_title)
	var mode := _net_mode()
	if _host and not _is_local:
		var group := ButtonGroup.new()
		for item: Array in [[MODE_VERSUS, "ModeVersus", "VERSUS"], [MODE_COOP, "ModeCoop", "CO-OP"]]:
			var key := str(item[0])
			var button := HoloButton.new(str(item[2]), 15)
			button.name = str(item[1])
			button.toggle_mode = true
			button.button_group = group
			button.focus_mode = Control.FOCUS_NONE
			button.custom_minimum_size = Vector2(118.0, 32.0)
			button.button_pressed = key == mode
			button.pressed.connect(_choose_mode.bind(key))
			_hint(button, str(TXT_MODE.get(key, "")))
			title_row.add_child(button)
			_mode_buttons[key] = button
		var address := _chip_tap("HostAddress", "JOIN  " + _address_text, HoloStyle.COL_CYAN, false)
		address.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		address.pressed.connect(_copy_address.bind(_address_copy))
		_hint(address, "Give this address to the other players – they type it under JOIN GAME. Click to copy.\n" + TXT_FIREWALL)
		title_row.add_child(address)
	elif not _is_local:
		_mode_value = Kit.make_label(_mode_word(mode), 24, HoloStyle.COL_WHITE, "title")
		_mode_value.name = "ModeValue"
		_mode_value.mouse_filter = Control.MOUSE_FILTER_PASS
		_hint(_mode_value, "CHOSEN BY THE HOST")
		title_row.add_child(_mode_value)
	row.add_child(Kit.spacer(false))
	_rule_chips = HBoxContainer.new()
	_rule_chips.name = "RuleChips"
	_rule_chips.add_theme_constant_override("separation", 6)
	_rule_chips.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_rule_chips.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_rule_chips)


func _kicker_text() -> String:
	if _is_local:
		return TXT_SKIRMISH
	if _host:
		return TXT_MP_HOST % (int(_net.get("port")) if _net != null else 0)
	if _net == null:
		return "MULTIPLAYER"
	return TXT_MP_JOINED % [str(_net.get("address")), int(_net.get("port"))]


## Körper: links die Kartentafel, rechts (rollend) Schnellwahl und Teams bzw. Spieler
func _build_body() -> void:
	var row := HBoxContainer.new()
	row.name = "BodyRow"
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.add_theme_constant_override("separation", 14)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.add_child(row)
	row.add_child(_build_map_panel())
	_right_scroll = ScrollContainer.new()
	_right_scroll.name = "RightScroll"
	_right_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_right_scroll.size_flags_stretch_ratio = 1.0 - MAP_SHARE
	_right_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	row.add_child(_right_scroll)
	_right = VBoxContainer.new()
	_right.name = "RightColumn"
	_right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_right.add_theme_constant_override("separation", 8)
	_right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_right_scroll.add_child(_right)
	if _host:
		_build_presets()
	_cards = VBoxContainer.new()
	_cards.name = "Cards"
	_cards.add_theme_constant_override("separation", 6)
	_cards.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_right.add_child(_cards)


## Kartentafel: Skizze mit Basen, „MAP“, CHANGE MAP (Host), Titel und Fakten unten links
func _build_map_panel() -> Control:
	var panel := PanelContainer.new()
	panel.name = "MapPanel"
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_stretch_ratio = MAP_SHARE
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", _flat(COL_PANEL_BG, COL_EDGE, 1, 0))
	var area := Control.new()
	area.name = "MapArea"
	area.clip_contents = true
	area.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(area)
	_map_view = Art.MapSketch.new()
	_map_view.name = "MapView"
	_map_view.custom_minimum_size = Vector2.ZERO
	_anchor(_map_view, Control.PRESET_FULL_RECT, 12.0, 30.0, -12.0, -60.0)
	area.add_child(_map_view)
	var kicker := Kit.make_label("MAP" if _host else "MAP  ·  CHOSEN BY THE HOST", 11, HoloStyle.COL_CYAN, "tracked")
	kicker.name = "MapKicker"
	kicker.position = Vector2(14.0, 9.0)
	area.add_child(kicker)
	if _host:
		var change := HoloButton.new("CHANGE MAP", 12)
		change.name = "ChangeMapButton"
		change.focus_mode = Control.FOCUS_NONE
		_anchor(change, Control.PRESET_TOP_RIGHT, -150.0, 6.0, -10.0, 34.0)
		# MENUE-MIX (2026-11-24), Integration: frei verankert steht die Größe schon vor dem Einhängen fest – RESIZED kommt nie, die
		# Beschriftung bliebe 0 breit (Text links neben dem Rahmen, Lauf h02–h12). Einmal nach dem Einhängen auslegen.
		change.ready.connect(change.notification.bind(Control.NOTIFICATION_RESIZED), CONNECT_ONE_SHOT)
		change.pressed.connect(_toggle_map_picker)
		_hint(change, "Pick another map.")
		area.add_child(change)
		if not _is_local:
			_map_hint = Kit.clip_label(TXT_FIREWALL_SHORT, 11, HoloStyle.COL_CYAN_LIGHT, "tracked")
			_map_hint.name = "MapHint"
			_map_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			_anchor(_map_hint, Control.PRESET_BOTTOM_WIDE, 14.0, -78.0, -14.0, -62.0)
			_map_hint.mouse_filter = Control.MOUSE_FILTER_PASS
			_map_hint.tooltip_text = TXT_FIREWALL
			_map_hint.visible = false
			area.add_child(_map_hint)
	var names := VBoxContainer.new()
	names.name = "MapNames"
	names.add_theme_constant_override("separation", 0)
	names.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_anchor(names, Control.PRESET_BOTTOM_WIDE, 14.0, -58.0, -14.0, -8.0)
	area.add_child(names)
	_map_title = Kit.clip_label("FREE ROAM", 22, HoloStyle.COL_WHITE, "title")
	_map_title.name = "MapTitle"
	_map_title.mouse_filter = Control.MOUSE_FILTER_PASS
	names.add_child(_map_title)
	_map_facts = Kit.clip_label("", 11, HoloStyle.COL_CYAN_LIGHT, "tracked")
	_map_facts.name = "MapFacts"
	_map_facts.mouse_filter = Control.MOUSE_FILTER_PASS
	names.add_child(_map_facts)
	_hint(_map_title, "")
	_hint(_map_facts, "")
	return panel


## Schnellwahl (Host): vier Bildkacheln; FREE FOR ALL gesperrt (Schloss + „NEEDS 3–4 BASES“), Klick nennt dann den Grund
func _build_presets() -> void:
	_presets_row = HBoxContainer.new()
	_presets_row.name = "PresetRow"
	_presets_row.add_theme_constant_override("separation", 6)
	_presets_row.custom_minimum_size = Vector2(0.0, PRESET_H)
	_presets_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_presets_row.visible = false
	_right.add_child(_presets_row)
	for item: Array in PRESET_ITEMS:
		var key := str(item[0])
		var tile := HoloButton.new("", 12)
		tile.name = "Preset_" + key
		tile.toggle_mode = true
		tile.focus_mode = Control.FOCUS_NONE
		tile.custom_minimum_size = Vector2(0.0, PRESET_H)
		tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tile.size_flags_stretch_ratio = 1.25 if key == "ffa" else 1.0
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 1)
		box.alignment = BoxContainer.ALIGNMENT_CENTER
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_anchor(box, Control.PRESET_FULL_RECT, 4.0, 5.0, -4.0, -4.0)
		tile.add_child(box)
		var icon: Control = Art.PresetIcon.new()
		icon.name = "PresetIcon"
		icon.set("key", key)
		icon.custom_minimum_size = Vector2(64.0, 26.0)
		icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		box.add_child(icon)
		var label := Kit.make_label(str(item[1]), 12, HoloStyle.COL_WHITE, "tracked")
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(label)
		var why := Kit.make_label(TXT_NEEDS_BASES, 11, HoloStyle.COL_TEXT_DIM, "body")
		why.name = "PresetWhy"
		why.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		why.visible = false
		box.add_child(why)
		tile.set_meta(&"lobby_icon", icon)
		tile.set_meta(&"lobby_why", why)
		tile.set_meta(&"lobby_lock", "")
		tile.pressed.connect(_on_preset_pressed.bind(key))
		_hint(tile, str(PRESET_HINTS.get(key, "")))
		_presets_row.add_child(tile)
		_preset_buttons[key] = tile


## Fuß (eigene, unten verankerte Ebene): Startgrund über dem Hauptknopf, darunter BACK, Enter-Hinweis, Meldung/Hinweis, MORE, START
func _build_footer() -> void:
	var col := VBoxContainer.new()
	col.name = "FooterColumn"
	col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	col.add_theme_constant_override("separation", 0)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_footer.add_child(col)
	_start_reason = Kit.clip_label("", 12, HoloStyle.COL_TEXT_DIM, "tracked")
	_start_reason.name = "StartReason"
	_start_reason.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_start_reason.custom_minimum_size = Vector2(0.0, 16.0)
	col.add_child(_start_reason)
	var row := HBoxContainer.new()
	row.name = "FooterRow"
	row.add_theme_constant_override("separation", 12)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(row)
	var leave := HoloButton.new("◀  BACK" if _is_local else "◀  LEAVE", 14)
	leave.name = "LeaveButton"
	leave.press_sound = HoloSounds.CANCEL
	leave.focus_mode = Control.FOCUS_NONE   # zurück geht auch über Esc
	leave.custom_minimum_size = Vector2(132.0, 44.0)
	leave.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	leave.pressed.connect(_on_leave_pressed)
	if _is_local:
		_hint(leave, "Back to the main menu.")
	elif _host:
		_hint(leave, "Close the game – everyone in the lobby is disconnected.")
	else:
		_hint(leave, "Leave the lobby.")
	row.add_child(leave)
	var enter := _chip_tap("EnterHint", TXT_ENTER_CONSOLE if _is_local else TXT_ENTER_CHAT, HoloStyle.COL_TEXT_DIM, false, 14)
	enter.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	enter.pressed.connect(_on_enter_hint)
	_hint(enter, "Console: type help." if _is_local else "Chat with everyone in the lobby.")
	row.add_child(enter)
	var notes := VBoxContainer.new()
	notes.name = "FooterNotes"
	notes.add_theme_constant_override("separation", 1)
	notes.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	notes.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	notes.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(notes)
	_notice_line = Kit.clip_label("", 12, HoloStyle.COL_CYAN, "tracked")
	_notice_line.name = "NoticeLine"
	notes.add_child(_notice_line)
	_hover_line = Kit.clip_label("", 11, HoloStyle.COL_TEXT_DIM, "tracked")
	_hover_line.name = "HoverHint"
	_hover_line.auto_type = false
	_hover_line.typing_sound = false
	notes.add_child(_hover_line)
	_more_button = HoloButton.new(TXT_MORE_OPTIONS, 14)
	_more_button.name = "MoreButton"
	_more_button.focus_mode = Control.FOCUS_NONE
	_more_button.custom_minimum_size = Vector2(214.0, 44.0)
	_more_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_more_button.pressed.connect(_toggle_more)
	_hint(_more_button, "Gear, team size, city, factions, police – the rules of this lobby.")
	row.add_child(_more_button)
	_more_badge = PanelContainer.new()
	_more_badge.name = "MoreBadge"
	_more_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_more_badge.add_theme_stylebox_override("panel", _flat(HoloStyle.COL_CYAN, HoloStyle.COL_CYAN, 0, 10))
	_anchor(_more_badge, Control.PRESET_CENTER_RIGHT, -30.0, -10.0, -8.0, 10.0)
	_more_badge.visible = false
	_more_button.add_child(_more_badge)
	_more_badge_label = Kit.make_label("0", 12, COL_INK, "bold")
	_more_badge_label.shadow = false
	_more_badge_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_more_badge_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_more_badge.add_child(_more_badge_label)
	if _host:
		_start_button = HoloButton.new("START  ▶", 20)
		_start_button.name = "StartButton"
		_start_button.accent = true
		_start_button.chamfer = true
		_start_button.fill_alpha = 0.7   # wie PlayAgainButton des Hauptmenüs: EIN heller Hauptknopf
		_start_button.focus_mode = Control.FOCUS_NONE
		_start_button.press_sound = HoloSounds.MAP_LOCK
		_start_button.custom_minimum_size = Vector2(250.0, 52.0)
		_start_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_start_button.disabled = true
		_start_button.pressed.connect(_on_start_pressed)
		row.add_child(_start_button)
	else:
		_ready_button = HoloButton.new("READY", 20)
		_ready_button.name = "ReadyButton"
		_ready_button.toggle_mode = true
		_ready_button.chamfer = true
		_ready_button.fill_alpha = 0.7
		_ready_button.press_sound = ""   # eigener Ton je Richtung (_on_ready_toggled)
		_ready_button.custom_minimum_size = Vector2(250.0, 52.0)
		_ready_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_ready_button.toggled.connect(_on_ready_toggled)
		_hint(_ready_button, "")
		row.add_child(_ready_button)
		_show_ready(false)


## SQUAD GEAR (vier Agentenzeilen wie bisher) – einmal gebaut, steht im SeatPanel des eigenen Platzes, sonst im unsichtbaren Halter
func _build_gear_box() -> void:
	_gear_box = VBoxContainer.new()
	_gear_box.name = "GearBox"
	_gear_box.add_theme_constant_override("separation", 4)
	_gear_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_park.add_child(_gear_box)
	_gear_box.add_child(Kit.section("SQUAD GEAR"))
	for slot in 4:
		var row := HBoxContainer.new()
		row.name = "Gear_%d" % slot
		row.add_theme_constant_override("separation", 6)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_gear_box.add_child(row)
		var caption := Kit.make_label("AGENT %d" % (slot + 1), 11, HoloStyle.COL_TEXT_DIM, "tracked")
		caption.custom_minimum_size = Vector2(70.0, 0.0)
		caption.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(caption)
		var gear_group := ButtonGroup.new()
		var mission := _toggle_button("MISSION", "Gear_%d_mission" % slot, 82.0, 28.0, gear_group)
		mission.pressed.connect(_choose_gear.bind(slot, false))
		row.add_child(mission)
		var own := _toggle_button("OWN", "Gear_%d_own" % slot, 60.0, 28.0, gear_group)
		own.pressed.connect(_choose_gear.bind(slot, true))
		row.add_child(own)
		var names := Kit.clip_label("", 11, HoloStyle.COL_WHITE, "tracked")
		names.name = "GearNames_%d" % slot
		names.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		names.mouse_filter = Control.MOUSE_FILTER_PASS
		row.add_child(names)
		_gear_buttons.append([mission, own])
		_gear_names.append(names)
		_gear_rows.append(row)
	_gear_hint = Kit.body_label("", 11, HoloStyle.COL_TEXT_DIM)
	_gear_hint.name = "GearHint"
	_gear_box.add_child(_gear_hint)


## VS-Zeile zwischen zwei Teams (bleibt erhalten, wandert beim Neubau der Karten nur um): „VS“ + ForcesLine „B STRONGER“ / „EVEN“
func _build_vs_line() -> void:
	_vs_line = HBoxContainer.new()
	_vs_line.name = "VsLine"
	_vs_line.add_theme_constant_override("separation", 10)
	_vs_line.custom_minimum_size = Vector2(0.0, 22.0)
	_vs_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_park.add_child(_vs_line)
	_vs_line.add_child(Kit.Rule.new(Color(HoloStyle.COL_LILAC, 0.5)))
	_vs_word = Kit.make_label("VS", 16, HoloStyle.COL_WHITE, "title")
	_vs_word.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_vs_line.add_child(_vs_word)
	_forces_line = Kit.make_label("", 12, HoloStyle.COL_GREEN, "tracked")
	_forces_line.name = "ForcesLine"
	_forces_line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_forces_line.mouse_filter = Control.MOUSE_FILTER_PASS
	_hint(_forces_line, "")
	_vs_line.add_child(_forces_line)
	_vs_line.add_child(Kit.Rule.new(Color(HoloStyle.COL_LILAC, 0.5)))


## MORE OPTIONS (Ebene über der rechten Spalte, einmal gebaut): Host Knöpfe, Mitspieler dieselben Werte als Text
func _build_more_panel() -> void:
	_more_panel = _make_layer("MorePanel", TXT_MORE_OPTIONS, "MorePanelClose")
	var head := _layer_part(_more_panel, &"layer_head") as HBoxContainer
	if head != null:
		var legend := Kit.make_label(TXT_DEFAULT_MARK, 11, HoloStyle.COL_TEXT_DIM, "tracked")
		legend.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		head.add_child(legend)
		head.move_child(legend, 1)
	var box := _layer_box(_more_panel)
	_more_vs_rows = VBoxContainer.new()
	_more_vs_rows.name = "MoreVersusRows"
	_more_vs_rows.add_theme_constant_override("separation", 8)
	_more_vs_rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_more_vs_rows)
	if _host:
		var gear := _panel_row(_more_vs_rows, "GEAR")
		var gear_group := ButtonGroup.new()
		for item: Array in [[GEAR_EQUAL, "STANDARD KIT", "Everyone starts with the standard kit (UZI · MD-9 · 2 MEDIKITS), no mods – ranked.",
				true], [GEAR_OWN, "OWN GEAR", TXT_OWN_TIP + " Unranked.", false]]:
			var key := str(item[0])
			var b := _toggle_button(str(item[1]), "OptGear_" + key, 150.0, 38.0, gear_group, item[3] == true)
			b.pressed.connect(_choose_gear_option.bind(key))
			_hint(b, str(item[2]))
			gear.add_child(b)
			_gear_opt_buttons[key] = b
		var team := _panel_row(_more_vs_rows, "AGENTS")
		var team_group := ButtonGroup.new()
		for item: Array in [[TEAM_SIZE_EQUAL, "4 PER TEAM", "Every team fields four agents, split over its squads – ranked.", true],
				[TEAM_SIZE_FULL, "FULL SQUADS", "Every squad fields four agents – a team of three squads brings twelve. Unranked.", false]]:
			var key := str(item[0])
			var b := _toggle_button(str(item[1]), "OptTeam_" + key, 150.0, 38.0, team_group, item[3] == true)
			b.pressed.connect(_choose_team_size.bind(key))
			_hint(b, str(item[2]))
			team.add_child(b)
			_team_opt_buttons[key] = b
		var agents := _panel_row(_more_vs_rows, "PER SIDE")
		_agents_row = agents.get_parent() as Control
		var agents_group := ButtonGroup.new()
		for n: Variant in AGENT_ITEMS:
			var count := int(n)
			var b := _toggle_button(str(count), "OptAgents_%d" % count, 60.0, 32.0, agents_group)
			b.pressed.connect(_choose_agents.bind(count))
			_hint(b, "Agents per side in a free for all (split over its slots).")
			agents.add_child(b)
			_agents_opt_buttons[count] = b
		_warn_line = _panel_text(_more_vs_rows, "FullWarnLine", HoloStyle.COL_GOLD)
		var city := _panel_row(_more_vs_rows, "CITY")
		var city_group := ButtonGroup.new()
		for item: Array in CITY_ITEMS:
			var key := str(item[0])
			var b := _toggle_button(str(item[1]), "OptCity_" + key, 98.0, 38.0, city_group, false, TXT_MAP_LIMIT)
			b.pressed.connect(_choose_city.bind(key))
			_hint(b, str(item[2]))
			city.add_child(b)
			_city_opt_buttons[key] = b
		var factions := _panel_row(_more_vs_rows, "FACTIONS")
		var factions_group := ButtonGroup.new()
		for item: Array in FACTION_ITEMS:
			var key := str(item[0])
			var b := _toggle_button(str(item[1]), "OptFactions_" + key, 150.0, 38.0, factions_group, key == "neutral")
			b.pressed.connect(_choose_factions.bind(key))
			_hint(b, str(item[2]))
			factions.add_child(b)
			_factions_opt_buttons[key] = b
	else:
		_options_value = _panel_text(_more_vs_rows, "OptionsValue", HoloStyle.COL_WHITE)
		_more_value = _panel_text(_more_vs_rows, "MoreValue", HoloStyle.COL_WHITE)
		_warn_line = _panel_text(_more_vs_rows, "FullWarnLine", HoloStyle.COL_GOLD)
	_requires_line = _panel_text(_more_vs_rows, "RequiresLine", HoloStyle.COL_TEXT_DIM)
	# POLICE CHECKS (EIN REGELWERK (E-R)): wählbar nur beim Host, wo der Modus es erlaubt (CO-OP auf FREE ROAM), sonst fester Text
	var police := _panel_row(box, "POLICE")
	if _host:
		var group := ButtonGroup.new()
		for item: Array in POLICE_ITEMS:
			var key := str(item[0])
			var b := _toggle_button(str(item[1]), "OptPolice_" + key, 130.0, 34.0, group)
			b.pressed.connect(_choose_police.bind(key))
			_hint(b, str(item[2]))
			police.add_child(b)
			_police_buttons[key] = b
	_police_value = Kit.clip_label("", 12, HoloStyle.COL_WHITE, "tracked")
	_police_value.name = "PoliceValue"
	_police_value.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	police.add_child(_police_value)
	_more_gear_info = _panel_text(box, "MoreGearInfo", HoloStyle.COL_TEXT_DIM)
	_more_gear_info.text = "SQUAD GEAR: CLICK YOUR CARD – THE MAP'S KIT OR YOUR OWN WEAPONS, PER AGENT."
	var rules := _panel_row(box, "RULES")
	_more_rules_row = rules.get_parent() as Control
	var rules_col := VBoxContainer.new()
	rules_col.add_theme_constant_override("separation", 3)
	rules_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rules_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rules.add_child(rules_col)
	_versus_line = Kit.body_label("", 12, HoloStyle.COL_WHITE)
	_versus_line.name = "VersusLine"
	rules_col.add_child(_versus_line)
	_more_note = Kit.body_label("", 11, HoloStyle.COL_GOLD)
	_more_note.name = "MoreNote"
	_more_note.visible = false
	rules_col.add_child(_more_note)
	_perf_line = Kit.clip_label("", 11, HoloStyle.COL_GREEN, "tracked")
	_perf_line.name = "PerfLine"
	rules_col.add_child(_perf_line)
	rules_col.add_child(Kit.body_label("RULES COME WITH THE MODE – HOVER FOR DETAILS.", 11, HoloStyle.COL_TEXT_DIM))


## Kartenwahl (Host, Ebene über der Kartentafel): Zwischenköpfe und Zeilen MapRow_<key> wie bisher, Versus-Karten mit kleiner Skizze
func _build_map_picker() -> void:
	_map_picker = _make_layer("MapPicker", "CHOOSE A MAP", "MapPickerClose")
	_map_scroll = _layer_part(_map_picker, &"layer_scroll") as ScrollContainer
	if _map_scroll != null:
		_map_scroll.name = "MapScroll"
	_map_list = _layer_box(_map_picker)
	_map_list.name = "MapList"
	_map_list.add_theme_constant_override("separation", 4)
	_fill_map_list()


## Kartenliste des Hosts: FREE ROAM, VERSUS MAPS, je Kampagne eine Zwischenzeile und ihre freigeschalteten Missionen, dann die
## Einzelmissionen. MENUE-MIX (2026-11-24): Zeilen mit Titel und Tag, Versus-Karten und FREE ROAM mit kleiner Skizze
func _fill_map_list() -> void:
	var group := ButtonGroup.new()
	var last := "-"
	for value: Variant in _map_entries:
		if not (value is Dictionary):
			continue
		var entry: Dictionary = value
		var mission := str(entry.get("kind", "")) == KIND_MISSION
		var versus_map := str(entry.get("kind", "")) == KIND_MP
		var ons := _is_ons(entry)   # ONSLAUGHT (2026-11-24): eigener Abschnitt vor VERSUS MAPS (net_maps stellt sie davor)
		var campaign := str(entry.get("campaign", ""))
		var part := ("c:" + campaign if campaign != "" else "single") if mission else (("ons" if ons else "mp") if versus_map else "free")
		if part != last:
			last = part
			if part != "free":
				var text := PlayerFaction.campaign_title(campaign).to_upper() if campaign != "" else "SINGLE MISSIONS"
				var color := PlayerFaction.color(PlayerFaction.campaign_faction(campaign)) if campaign != "" else HoloStyle.COL_LILAC
				if part == "mp":
					text = "VERSUS MAPS"
					color = HoloStyle.COL_GOLD
				elif part == "ons":
					text = TXT_ONSLAUGHT
					color = COL_ONS
				var head := Kit.make_label(text, 11, color, "tracked")
				head.custom_minimum_size = Vector2(0.0, 18.0)
				head.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
				_map_list.add_child(head)
		var key := str(entry.get("key", ""))
		var order := int(entry.get("order", 0))
		var title := str(entry.get("title", key)).to_upper()
		var button := HoloButton.new("", 12)
		button.name = ("MapRow_" + key).validate_node_name()
		button.toggle_mode = true
		button.button_group = group
		button.focus_mode = Control.FOCUS_NONE
		button.custom_minimum_size = Vector2(0.0, 34.0 if mission else 62.0)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_anchor(row, Control.PRESET_FULL_RECT, 8.0, 3.0, -10.0, -3.0)
		button.add_child(row)
		if not mission:
			var sketch: Control = Art.MapSketch.new()
			sketch.set("compact", true)
			sketch.set("seed", absi(hash(key)))
			sketch.custom_minimum_size = Vector2(88.0, 52.0)
			sketch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			if ons:
				sketch.set("ons", _ons_sketch(entry))   # ONSLAUGHT (2026-11-24): rally, Tore, Kistenpunkte
			else:
				sketch.set("bases", _picker_bases(entry))
			row.add_child(sketch)
		var words := VBoxContainer.new()
		words.add_theme_constant_override("separation", 0)
		words.alignment = BoxContainer.ALIGNMENT_CENTER
		words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		words.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(words)
		var name_label := Kit.clip_label(("%02d  " % order if campaign != "" and order > 0 else "") + title, 13, HoloStyle.COL_WHITE,
			"title")
		words.add_child(name_label)
		# PARTEIEN + GEFUEHL (E2) (2026-11-23): „VERSUS · 2 SIDES“ bzw. „2–4 SIDES“; VS PC: FREE ROAM nur als Versus
		var tag_text := ("VERSUS · " + _sides_text(entry) if versus_map else "CO-OP · VERSUS") if not mission else "CO-OP"
		if _is_local and not mission:
			tag_text = "VERSUS · " + _sides_text(entry)
		if ons:
			tag_text = _ons_tag(entry)   # ONSLAUGHT (2026-11-24): „ONSLAUGHT · 1–4 PLAYERS“
		if not mission:
			words.add_child(Kit.clip_label(tag_text, 11, COL_ONS if ons else HoloStyle.COL_TEXT_DIM, "tracked"))
		else:
			var tag := Kit.make_label(tag_text, 11, HoloStyle.COL_TEXT_DIM, "tracked")
			row.add_child(tag)
			tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		button.pressed.connect(_on_map_row.bind(key))
		if ons:
			# ONSLAUGHT (2026-11-24): Erklärung = die Regelkarte (Hinweiszeile eine Zeile, Tooltip fünf Zeilen)
			_hint(button, _ons_card(false))
			button.tooltip_text = _ons_card(true)
		else:
			_hint(button, str(entry.get("desc", "")))
		_map_list.add_child(button)
		_map_rows[key] = button
		if str(entry.get("kind", "")) == KIND_FREE:
			_free_row = button   # heißt im Versus OPEN CITY (_refresh)
			button.set_meta(&"lobby_title", title)
			button.set_meta(&"lobby_label", name_label)


## Basen einer Zeile der Kartenwahl (nur Lage und Buchstabe, Teamfarben nach Reihenfolge)
func _picker_bases(entry: Dictionary) -> Array:
	var sides := clampi(int(entry.get("sides", 2)), 2, MAX_PLAYERS)
	var info := _base_info(entry)
	var spots: Array = info.get("pos", []) if info.get("pos") is Array else []
	var out: Array = []
	var defaults := _default_spots(sides)
	for k in sides:
		var pos: Vector2 = spots[k] if k < spots.size() and spots[k] is Vector2 else (defaults[k] if k < defaults.size() else
			Vector2(0.5, 0.5))
		out.append({"pos": pos, "letter": _team_letter(k + 1), "color": _team_color(k + 1), "label": ""})
	return out


# ==============================================================================
#  BAUSTEINE DER ANSICHT (MENUE-MIX 2026-11-24)
# ==============================================================================

static func _plain(node_name: String) -> Control:
	var c := Control.new()
	c.name = node_name
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


static func _anchor(c: Control, preset: Control.LayoutPreset, left: float, top: float, right: float, bottom: float) -> void:
	c.set_anchors_preset(preset)
	c.offset_left = left
	c.offset_top = top
	c.offset_right = right
	c.offset_bottom = bottom


static func _flat(bg: Color, border: Color, width := 1, radius := 0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(width)
	s.set_corner_radius_all(radius)
	s.anti_aliasing = radius > 0
	return s


## Stil eines flachen Knopfs: ruhend bg/border, unter der Maus heller mit hover-Rand
static func _style_tap(tap: Button, bg: Color, border: Color, hover: Color, radius := 0) -> void:
	var normal := _flat(bg, border, 1, radius)
	var hot := _flat(Color(bg.lightened(0.08), minf(bg.a + 0.1, 1.0)) if bg.a > 0.0 else Color(HoloStyle.COL_CYAN, 0.06), hover, 2,
		radius)
	tap.add_theme_stylebox_override("normal", normal)
	tap.add_theme_stylebox_override("hover", hot)
	tap.add_theme_stylebox_override("pressed", hot)
	tap.add_theme_stylebox_override("hover_pressed", hot)
	tap.add_theme_stylebox_override("disabled", normal)
	tap.add_theme_stylebox_override("focus", StyleBoxEmpty.new())


## Breite eines Texts in der Holo-Schrift (Chips messen sich selbst – ein Button nimmt die Größe seiner Kinder nicht an)
static func _text_w(text: String, font_size: int, kind := "tracked") -> float:
	var font := HoloStyle.font(kind)
	if font == null:
		return float(text.length() * font_size) * 0.72
	return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x


## Chip (Kopf, Enter-Hinweis, Adresse): Rahmen + Text (+ Punkt bei geänderter Option), Breite nach dem Text
func _chip_tap(node_name: String, text: String, color: Color, lit: bool, radius := 0) -> Tap:
	var tap := Tap.new()
	tap.name = node_name
	var edge := Color(HoloStyle.COL_CYAN, 0.95) if lit else Color(color, 0.55)
	_style_tap(tap, Color(0.047, 0.024, 0.133, 0.62), edge, HoloStyle.COL_CYAN_LIGHT, radius)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 5)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	tap.add_child(row)
	var label := Kit.make_label(text, 11, HoloStyle.COL_CYAN_PALE if lit else color, "tracked")
	label.name = "ChipText"
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(label)
	var extra := 0.0
	if lit:
		var dot := ColorRect.new()
		dot.color = HoloStyle.COL_CYAN
		dot.custom_minimum_size = Vector2(5.0, 5.0)
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(dot)
		extra = 10.0
	tap.custom_minimum_size = Vector2(ceilf(_text_w(text, 11) + 22.0 + extra + float(radius)), 26.0)
	return tap


## Erklärung beim Darüberfahren: Tooltip + Hinweiszeile im Fuß (einmal je Knoten verbinden; Text ändern mit _set_hint)
func _hint(c: Control, text: String) -> void:
	if c == null:
		return
	_set_hint(c, text)
	c.mouse_entered.connect(_on_hint_enter.bind(c))
	c.mouse_exited.connect(_on_hint_exit.bind(c))


func _set_hint(c: Control, text: String) -> void:
	if c == null or not is_instance_valid(c):
		return
	c.tooltip_text = text
	c.set_meta(&"lobby_hint", text)
	if c == _hover_owner and _hover_line != null:
		_hover_line.text = text


func _on_hint_enter(c: Control) -> void:
	if _hover_line == null or c == null or not is_instance_valid(c):
		return
	_hover_owner = c
	_hover_line.text = str(c.get_meta(&"lobby_hint")) if c.has_meta(&"lobby_hint") else c.tooltip_text


func _on_hint_exit(c: Control) -> void:
	if c != _hover_owner or _hover_line == null:
		return
	_hover_owner = null
	_hover_line.text = ""


## Umschaltknopf der Ebenen (eigene Beschriftung, darunter optional ein Zusatz wie „MAP LIMIT“; Vorgabe mit Punkt oben links)
func _toggle_button(text: String, node_name: String, width: float, height: float, group: ButtonGroup = null, default_mark := false,
		sub := "") -> HoloButton:
	var b := HoloButton.new(text if sub == "" else "", 12)
	b.name = node_name
	b.toggle_mode = true
	if group != null:
		b.button_group = group
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(width, height)
	if sub != "":
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 0)
		box.alignment = BoxContainer.ALIGNMENT_CENTER
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_anchor(box, Control.PRESET_FULL_RECT, 3.0, 2.0, -3.0, -2.0)
		b.add_child(box)
		var main := Kit.make_label(text, 12, HoloStyle.COL_BUTTON_TEXT, "title")
		main.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(main)
		var small := Kit.make_label(sub, 11, HoloStyle.COL_TEXT_DIM, "tracked")
		small.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		small.visible = false
		box.add_child(small)
		b.set_meta(&"lobby_sub", small)
	if default_mark:
		var dot := Kit.make_label("•", 13, HoloStyle.COL_CYAN, "body")
		dot.position = Vector2(5.0, 0.0)
		b.add_child(dot)
	return b


## Knopf sperren (Schloss oben rechts, Zusatzzeile wie „MAP LIMIT“, Grund als Erklärung) bzw. freigeben
func _lock_button(b: HoloButton, locked: bool, reason: String, hint := "") -> void:
	if b == null or not is_instance_valid(b):
		return
	b.disabled = locked
	var lock: Control = b.get_meta(&"lobby_lock_icon") if b.has_meta(&"lobby_lock_icon") else null
	if locked and lock == null:
		lock = Kit.LockIcon.new(HoloStyle.COL_TEXT_DIM)
		lock.position = Vector2(b.custom_minimum_size.x - 15.0, 3.0)
		b.add_child(lock)
		b.set_meta(&"lobby_lock_icon", lock)
	if lock != null:
		lock.visible = locked
	if b.has_meta(&"lobby_sub"):
		var sub: Variant = b.get_meta(&"lobby_sub")
		if sub is Control and is_instance_valid(sub):
			(sub as Control).visible = locked
	if not b.has_meta(&"lobby_hint"):
		_hint(b, reason if locked else hint)
	else:
		_set_hint(b, reason if locked else hint)
	b.queue_redraw()


## Zeile einer Ebene: Beschriftung links, rechts der Behälter für die Knöpfe (Rückgabe)
func _panel_row(parent: Control, caption: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = "Row_" + caption.validate_node_name().replace(" ", "_")
	row.add_theme_constant_override("separation", 10)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(row)
	var label := Kit.make_label(caption, 12, HoloStyle.COL_TEXT, "tracked")
	label.custom_minimum_size = Vector2(84.0, 0.0)
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(label)
	var items := HBoxContainer.new()
	items.add_theme_constant_override("separation", 6)
	items.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	items.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(items)
	return items


## Textzeile einer Ebene (eingerückt wie die Knöpfe)
func _panel_text(parent: Control, node_name: String, color: Color) -> HoloLabel:
	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 94)
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(pad)
	var label := Kit.body_label("", 11, color)
	label.name = node_name
	pad.add_child(label)
	return label


## Eine Ebene (SeatPanel, TeamPanel, MorePanel, MapPicker): Kopf mit Titel und ✕, darunter rollender Inhalt; liegt über der Seite
func _make_layer(node_name: String, title: String, close_name: String) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.name = node_name
	panel.visible = false
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var style := _flat(COL_LAYER_BG, Color(HoloStyle.COL_CYAN, 0.85), 1, 0)
	style.content_margin_left = LAYER_PAD
	style.content_margin_right = LAYER_PAD
	style.content_margin_top = LAYER_PAD - 2.0
	style.content_margin_bottom = LAYER_PAD
	style.shadow_color = Color(0.0, 0.0, 0.0, 0.55)
	style.shadow_size = 14
	panel.add_theme_stylebox_override("panel", style)
	var frame := VBoxContainer.new()
	frame.add_theme_constant_override("separation", 8)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(frame)
	var head := HBoxContainer.new()
	head.name = "LayerHead"
	head.add_theme_constant_override("separation", 10)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(head)
	var title_label := Kit.clip_label(title, 18, HoloStyle.COL_WHITE, "title")
	title_label.name = "LayerTitle"
	title_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(title_label)
	var close := Tap.new()
	close.name = close_name
	close.custom_minimum_size = Vector2(28.0, 28.0)
	close.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_style_tap(close, COL_CLEAR, COL_CLEAR, HoloStyle.COL_CYAN_LIGHT)
	var x := Kit.make_label("✕", 15, HoloStyle.COL_WHITE, "body")
	x.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	x.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	x.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	close.add_child(x)
	close.pressed.connect(_on_layer_close)
	_hint(close, "Close (Esc).")
	head.add_child(close)
	var scroll := ScrollContainer.new()
	scroll.name = "LayerScroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	frame.add_child(scroll)
	var content := VBoxContainer.new()
	content.name = "LayerContent"
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 10)
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scroll.add_child(content)
	panel.set_meta(&"layer_title", title_label)
	panel.set_meta(&"layer_head", head)
	panel.set_meta(&"layer_scroll", scroll)
	panel.set_meta(&"layer_box", content)
	add_child(panel)
	return panel


static func _layer_part(panel: Control, key: StringName) -> Variant:
	if panel == null or not is_instance_valid(panel) or not panel.has_meta(key):
		return null
	return panel.get_meta(key)


func _layer_box(panel: Control) -> VBoxContainer:
	return _layer_part(panel, &"layer_box") as VBoxContainer


func _layer_title(panel: Control, text: String, color := HoloStyle.COL_WHITE) -> void:
	var label := _layer_part(panel, &"layer_title") as HoloLabel
	if label == null:
		return
	label.color = color
	Kit.retext(label, text)


## Holo-Knöpfe, die nie erschienen sind (im unsichtbaren Halter gebaut und dann umgehängt – dabei kommt kein visibility_changed),
## jetzt aufbauen; schon stehende bleiben, wie sie sind
func _wake(root: Node) -> void:
	if root == null or not is_instance_valid(root) or not root.is_inside_tree():
		return
	for node: Node in root.find_children("*", "", true, false):
		if not (node is CanvasItem) or not node.has_method("holo_frame") or not node.has_method("appear"):
			continue
		if not (node as CanvasItem).is_visible_in_tree():
			continue
		var frame: Variant = node.call("holo_frame")
		if frame is Object and int((frame as Object).get("state")) == 0:   # HoloFrame.State.IDLE – nie aufgebaut
			node.call("appear", 0.0)


## Inhalt einer Ebene leeren – die GearBox geht vorher in den Halter zurück (sie wird nie freigegeben)
func _clear_box(box: Control) -> void:
	if box == null:
		return
	if _gear_box != null and is_instance_valid(_gear_box) and _gear_box.get_parent() != _park and box.is_ancestor_of(_gear_box):
		_gear_box.get_parent().remove_child(_gear_box)
		_park.add_child(_gear_box)
	for child: Node in box.get_children():
		box.remove_child(child)
		child.queue_free()


# ==============================================================================
#  KARTEN DER RECHTEN SPALTE (MENUE-MIX 2026-11-24)
# ==============================================================================

func _rebuild_cards(versus: bool, seats: Array, players: Array, present: int) -> void:
	if _vs_line != null and _vs_line.get_parent() != _park:
		_vs_line.get_parent().remove_child(_vs_line)
		_park.add_child(_vs_line)
	if _hover_owner != null and (not is_instance_valid(_hover_owner) or _cards.is_ancestor_of(_hover_owner)):
		_hover_owner = null
		_hover_line.text = ""
	for child: Node in _cards.get_children():
		_cards.remove_child(child)
		child.queue_free()
	_ping_labels.clear()
	_card_nodes.clear()
	_team_heads.clear()
	if versus:
		_build_team_blocks(seats, players)
	else:
		_build_player_cards(players, present)
	_queue_place()


## VERSUS: je Team ein Block (Band + Karten), dazwischen VS; geschlossene Plätze ohne Karte, dafür AddSeat_<X>
func _build_team_blocks(seats: Array, players: Array) -> void:
	var by_team := {}
	var closed := 0
	for i in seats.size():
		var s: Dictionary = seats[i]
		var kind := str(s.get("kind", SEAT_OPEN))
		if kind == SEAT_CLOSED:
			if i >= 1:
				closed += 1
			continue
		var t := clampi(int(s.get("team", 1)), 1, MAX_PLAYERS)
		if not by_team.has(t):
			by_team[t] = []
		(by_team[t] as Array).append(i + 1)
	var teams: Array = by_team.keys()
	teams.sort()
	var can_add := _host and closed > 0
	for k in teams.size():
		var t := int(teams[k])
		_cards.add_child(_team_block(t, by_team[t], seats, players, can_add))
		if k == 0 and teams.size() == 2:
			_vs_line.get_parent().remove_child(_vs_line)
			_cards.add_child(_vs_line)
	if teams.size() != 2:
		_vs_line.get_parent().remove_child(_vs_line)
		_cards.add_child(_vs_line)   # ≥ 3 Seiten: Kräfte ohne „VS“ unter den Blöcken
	_vs_line.visible = teams.size() >= 2
	_vs_word.visible = teams.size() == 2


func _team_block(team: int, list: Array, seats: Array, players: Array, can_add: bool) -> Control:
	var color := _team_color(team)
	var letter := _team_letter(team)
	var block := PanelContainer.new()
	block.name = "TeamBlock_" + letter
	block.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := Color(0.07, 0.035, 0.2).lerp(color, 0.14)
	block.add_theme_stylebox_override("panel", _flat(Color(bg, 0.9), Color(color, 0.55), 1, 0))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 0)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	block.add_child(row)
	var head := Tap.new()
	head.name = "TeamHead_" + letter
	head.custom_minimum_size = Vector2(BAND_W, 0.0)
	head.size_flags_vertical = Control.SIZE_FILL
	var clickable := _host and _net_mode() == MODE_VERSUS
	_style_tap(head, color, color, HoloStyle.COL_WHITE if clickable else color)
	var band := VBoxContainer.new()
	band.add_theme_constant_override("separation", 0)
	band.alignment = BoxContainer.ALIGNMENT_CENTER
	band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	band.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	head.add_child(band)
	var big := Kit.make_label(letter, 24, COL_INK, "title")
	big.shadow = false
	big.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	band.add_child(big)
	var small := Kit.make_label("TEAM", 11, COL_INK, "tracked")
	small.shadow = false
	small.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	band.add_child(small)
	var extra := int(_ask("team_handicap", [team], 0)) if _net != null else 0
	if extra > 0:
		var badge := Kit.make_label("+%d" % extra, 12, COL_INK, "bold")
		badge.name = "HcpTeamBadge_" + letter
		badge.shadow = false
		badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		band.add_child(badge)
	if clickable:
		head.pressed.connect(_open_team_panel.bind(team))
		_hint(head, "TEAM %s – CLICK FOR EXTRA AGENTS%s" % [letter, (" (+%d NOW)" % extra) if extra > 0 else ""])
	else:
		head.mouse_default_cursor_shape = Control.CURSOR_ARROW
		_hint(head, "TEAM %s%s" % [letter, ("  ·  +%d EXTRA AGENTS" % extra) if extra > 0 else ""])
	row.add_child(head)
	_team_heads[team] = head
	var pad := MarginContainer.new()
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side: String in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		pad.add_theme_constant_override(side, 6)
	row.add_child(pad)
	var cards := VBoxContainer.new()
	cards.add_theme_constant_override("separation", 6)
	cards.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pad.add_child(cards)
	for n: Variant in list:
		var seat_n := int(n)
		cards.add_child(_seat_card(seat_n, seats[seat_n - 1] as Dictionary, _entry_of_player(players, seat_n)))
	if can_add:
		cards.add_child(_add_tile(team))
	return block


## Platzkarte SeatRow_<n> (48 px): P<n> + Wappen, Name, Figürchen, Herz-Badge; rechts Stufe (CPU), READY/Ping/Karte (Mensch online)
## bzw. INVITE (offener Platz des Hosts)
func _seat_card(n: int, seat: Dictionary, entry: Dictionary) -> Control:
	var kind := str(seat.get("kind", SEAT_OPEN))
	var team := int(seat.get("team", 1 if n % 2 == 1 else 2))
	var human := kind == SEAT_HUMAN
	var cpu := kind == SEAT_CPU
	var own := human and n == _local
	var left: bool = human and entry.get("left", false) == true
	var color := _team_color(team)
	var clickable := (_host and kind != SEAT_CLOSED) or own
	var card := Tap.new()
	card.name = "SeatRow_%d" % n
	card.custom_minimum_size = Vector2(0.0, CARD_H)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var edge := Color(HoloStyle.COL_LILAC_PALE, 0.8) if own else (COL_EDGE_DIM if kind == SEAT_OPEN else COL_EDGE)
	_style_tap(card, Color(COL_CARD_BG, 0.45) if kind == SEAT_OPEN else COL_CARD_BG, edge,
		HoloStyle.COL_CYAN_LIGHT if clickable else edge)
	if clickable:
		card.pressed.connect(_open_seat_panel.bind(n))
	else:
		card.mouse_default_cursor_shape = Control.CURSOR_ARROW
	_card_nodes[n] = card
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 9)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_anchor(row, Control.PRESET_FULL_RECT, 7.0, 2.0, -10.0, -2.0)
	card.add_child(row)
	var badge := VBoxContainer.new()
	badge.add_theme_constant_override("separation", 0)
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(badge)
	badge.add_child(Kit.make_label("P%d" % n, 11, HoloStyle.COL_TEXT_DIM, "tracked"))
	var faction := PlayerFaction.DEFAULT
	if cpu:
		faction = PlayerFaction.sanitize(seat.get("faction", entry.get("faction", PlayerFaction.DEFAULT)))
	elif human:
		faction = _shown_faction(entry if not entry.is_empty() else seat)
	var word := PlayerFaction.display(faction).to_upper()
	if cpu or human:
		var crest: Control = Art.Crest.new()
		crest.set("faction", faction)
		crest.custom_minimum_size = Vector2(26.0, 26.0)
		if cpu and _host:
			var tap := Tap.new()
			tap.name = "CpuFaction_%d" % n
			tap.custom_minimum_size = Vector2(28.0, 28.0)
			_style_tap(tap, COL_CLEAR, COL_CLEAR, HoloStyle.COL_CYAN_LIGHT)
			_anchor(crest, Control.PRESET_FULL_RECT, 1.0, 1.0, -1.0, -1.0)
			tap.add_child(crest)
			tap.pressed.connect(_cycle_cpu_faction.bind(n, faction, false))
			tap.back_pressed.connect(_cycle_cpu_faction.bind(n, faction, true))
			_hint(tap, "%s  –  LEFT CLICK: NEXT FACTION  ·  RIGHT CLICK: BACK" % word)
			badge.add_child(tap)
		else:
			crest.name = ("CpuFaction_%d" % n) if cpu else ("Crest_%d" % n)
			if left:
				crest.modulate = Color(1.0, 1.0, 1.0, 0.4)
			badge.add_child(crest)
	var mid := VBoxContainer.new()
	mid.add_theme_constant_override("separation", 1)
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(mid)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 7)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mid.add_child(top)
	var low := HBoxContainer.new()
	low.add_theme_constant_override("separation", 7)
	low.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mid.add_child(low)
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 1)
	right.alignment = BoxContainer.ALIGNMENT_CENTER
	right.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var name_text := ""
	var hint := ""
	var health := _seat_health(seat)
	match kind:
		SEAT_HUMAN:
			name_text = str(entry.get("name", seat.get("name", ""))).strip_edges()
			if name_text == "":
				name_text = "PLAYER %d" % n
			if _is_local and own:
				name_text = "YOU"
			top.add_child(_name_label(name_text, HoloStyle.COL_TEXT_DIM if left else HoloStyle.COL_WHITE))
			_health_badge(top, n, health)
			_pips(low, n, color)
			var tags := PackedStringArray()
			if not _is_local and (n == 1 or entry.get("host", false) == true):
				tags.append("HOST")
			if own and not _is_local:
				tags.append("YOU")
			if left:
				tags.append("LEFT")
			if not tags.is_empty():
				low.add_child(Kit.make_label("  ·  ".join(tags), 11, HoloStyle.COL_RED if left else HoloStyle.COL_GOLD, "tracked"))
			if not _is_local:
				_human_status(right, n, entry, left)
			if own:
				hint = "%s  ·  %s  –  CLICK TO CHANGE" % ["YOU" if _is_local else name_text, word]
			elif _host:
				hint = "%s  ·  %s  –  CLICK FOR TEAM AND HEALTH" % [name_text, word]
			else:
				hint = "%s  ·  %s" % [name_text, word]
		SEAT_CPU:
			name_text = str(seat.get("name", entry.get("name", ""))).strip_edges()
			if name_text == "":
				name_text = CPU_WORD
			top.add_child(_name_label(CPU_WORD, HoloStyle.COL_WHITE))
			var id_text := name_text.trim_prefix(CPU_WORD).strip_edges()
			if id_text != "":
				var id_label := Kit.make_label(id_text, 11, HoloStyle.COL_TEXT_DIM, "tracked")
				id_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				top.add_child(id_label)
			_health_badge(top, n, health)
			_pips(low, n, color)
			var level_key := _seat_level_key(seat)
			var level_word := _level_word(level_key)
			var bars: Control = Art.LevelBars.new()
			bars.set("filled", _level_fill(level_key))
			bars.set("plus", level_key == LEVEL_PLUS)
			bars.set("color", HoloStyle.COL_LILAC_PALE)
			if _host:
				var tap := Tap.new()
				tap.name = "Seat_%d" % n
				tap.custom_minimum_size = Vector2(80.0, 20.0)
				tap.size_flags_horizontal = Control.SIZE_SHRINK_END
				_style_tap(tap, COL_CLEAR, COL_CLEAR, HoloStyle.COL_CYAN_LIGHT)
				_anchor(bars, Control.PRESET_FULL_RECT, 3.0, 2.0, -3.0, -2.0)
				tap.add_child(bars)
				tap.pressed.connect(_cycle_level.bind(n, false))
				tap.back_pressed.connect(_cycle_level.bind(n, true))
				_hint(tap, "%s  –  LEFT CLICK: HARDER  ·  RIGHT CLICK: EASIER" % level_word)
				right.add_child(tap)
			else:
				bars.name = "Seat_%d" % n
				bars.custom_minimum_size = Vector2(72.0, 16.0)
				bars.size_flags_horizontal = Control.SIZE_SHRINK_END
				right.add_child(bars)
			var level_label := Kit.make_label(level_word, 12, HoloStyle.COL_WHITE, "tracked")
			level_label.name = "LevelText_%d" % n
			level_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			right.add_child(level_label)
			var about := _level_text(level_key)
			hint = "%s  ·  %s%s" % [name_text, about if about != "" else level_word, "  –  CLICK TO CHANGE" if _host else ""]
		_:
			# offener Platz: beim Host online INVITE + Adresse + „+ CPU“ / „✕ CLOSE“, sonst „OPEN – WAITING FOR A PLAYER“
			if _host and not _is_local:
				var invite := Kit.make_label("INVITE", 11, HoloStyle.COL_CYAN, "tracked")
				top.add_child(invite)
				var address := _chip_tap("SeatAddress_%d" % n, _address_text, HoloStyle.COL_WHITE, false)
				address.custom_minimum_size.y = 20.0
				address.pressed.connect(_copy_address.bind(_address_copy))
				_hint(address, "Give this address to the other player – they type it under JOIN GAME. Click to copy.\n" + TXT_FIREWALL)
				low.add_child(address)
				var buttons := HBoxContainer.new()
				buttons.add_theme_constant_override("separation", 6)
				buttons.mouse_filter = Control.MOUSE_FILTER_IGNORE
				right.add_child(buttons)
				if not _is_mission(_map()):
					var add_cpu := _chip_tap("SeatCpu_%d" % n, "+  CPU", HoloStyle.COL_CYAN, false)
					add_cpu.pressed.connect(_choose_kind.bind(n, SEAT_CPU))
					_hint(add_cpu, "Put a computer player here.")
					buttons.add_child(add_cpu)
				var close := _chip_tap("SeatClose_%d" % n, "✕  CLOSE", HoloStyle.COL_TEXT_DIM, false)
				close.pressed.connect(_choose_kind.bind(n, SEAT_CLOSED))
				_hint(close, "Close this slot.")
				buttons.add_child(close)
				hint = "OPEN SLOT  –  GIVE THE ADDRESS TO A FRIEND, OR ADD A CPU"
			else:
				top.add_child(Kit.clip_label(TXT_OPEN_SEAT, 12, HoloStyle.COL_TEXT_DIM, "tracked"))
				hint = TXT_OPEN_SEAT
	row.add_child(right)
	_hint(card, hint)
	return card


## Name einer Karte: so breit wie der Text (höchstens 150 px, sonst gekürzt) – Kennung und Herz stehen gleich dahinter
func _name_label(text: String, color: Color) -> HoloLabel:
	var label := Kit.clip_label(text, 15, color, "title")
	label.size_flags_horizontal = Control.SIZE_FILL
	label.custom_minimum_size = Vector2(minf(_text_w(text, 15, "title") + 4.0, 150.0), 0.0)
	return label


## Herz-Badge HcpBadge_<n> nur bei ≠ 100 % (W7: Mensch und CPU gleich)
func _health_badge(box: HBoxContainer, n: int, health: int) -> void:
	if health == 100:
		return
	var label := Kit.make_label("HP %d %%" % health, 11, HoloStyle.COL_GOLD, "tracked")   # MP-PRÜFUNG (2026-11-30): HUD-Cyberstil statt Herz
	label.name = "HcpBadge_%d" % n
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_PASS
	_hint(label, "HANDICAP – %d %% HEALTH · UNRANKED" % health)
	box.add_child(label)


## Figürchen = Agenten des Platzes (summary().agents, sonst 4)
func _pips(box: HBoxContainer, n: int, color: Color) -> void:
	var pips: Control = Art.AgentPips.new()
	pips.name = "AgentPips_%d" % n
	pips.set("count", _seat_agents(n))
	pips.set("color", color)
	pips.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	box.add_child(pips)


## READY-Stand, Ping und Kartenkennzeichen eines Menschen (online)
func _human_status(right: VBoxContainer, n: int, entry: Dictionary, left: bool) -> void:
	var state_text := "NOT READY"
	var state_color := HoloStyle.COL_TEXT_DIM
	if left:
		state_text = "LEFT"
		state_color = Color(HoloStyle.COL_RED, 0.8)
	elif entry.get("ready", false) == true:
		state_text = "✓ READY"
		state_color = HoloStyle.COL_GREEN
	var state_label := Kit.make_label(state_text, 12, state_color, "tracked")
	state_label.name = "Ready_%d" % n
	state_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	right.add_child(state_label)
	if left:
		return
	var sub := HBoxContainer.new()
	sub.add_theme_constant_override("separation", 6)
	sub.alignment = BoxContainer.ALIGNMENT_END
	sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right.add_child(sub)
	# Kartenkennzeichen: steht immer da (Testtreiber lesen „MAP OK“), sichtbar aber nur ohne MAP OK
	var problem := _map_problem(entry)
	var flag := Kit.make_label("MAP OK" if problem == "" else problem, 11,
		HoloStyle.COL_TEXT_DIM if problem == "CHECKING MAP" else HoloStyle.COL_RED, "tracked")
	flag.name = "MapFlag_%d" % n
	flag.mouse_filter = Control.MOUSE_FILTER_PASS
	flag.tooltip_text = str(entry.get("map_why", ""))
	flag.visible = problem != ""
	sub.add_child(flag)
	if not (n == 1 or entry.get("host", false) == true):
		var bars := PingBars.new()
		bars.name = "Ping_%d" % n
		sub.add_child(bars)
		_ping_labels[n] = bars
		_show_ping(n, entry)


## „+ ADD CPU“ (bzw. online auf einer Mission „+ OPEN SLOT“) – belegt den ersten geschlossenen Platz für dieses Team
func _add_tile(team: int) -> Control:
	var letter := _team_letter(team)
	var tap := Tap.new()
	tap.name = "AddSeat_" + letter
	tap.custom_minimum_size = Vector2(0.0, ADD_H)
	tap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_tap(tap, Color(COL_CARD_BG, 0.3), COL_EDGE_DIM, HoloStyle.COL_CYAN_LIGHT)
	var open_only := _is_mission(_map()) and not _is_local
	var label := Kit.make_label(TXT_ADD_OPEN if open_only else TXT_ADD_CPU, 12, HoloStyle.COL_TEXT_DIM, "tracked")
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	tap.add_child(label)
	tap.pressed.connect(_add_seat.bind(team))
	_hint(tap, ("ADD AN OPEN SLOT TO TEAM %s" if open_only else "ADD A COMPUTER PLAYER TO TEAM %s") % letter)
	return tap


## CO-OP: Spielerkarten PlayerRow_<n>, darunter WaitingRow (Host: InviteBox mit der Adresse)
func _build_player_cards(players: Array, present: int) -> void:
	var ons := _is_ons(_map())   # ONSLAUGHT (2026-11-24)
	var head_text := "PLAYERS  ·  %d / %d" % [present, MAX_PLAYERS]
	if ons:
		head_text = "SOLO  ·  YOUR SQUAD OF 4" if _is_local else "PLAYERS  ·  %d / %d" % [present, _ons_players_max(_map())]
	var head := Kit.make_label(head_text, 12, HoloStyle.COL_LILAC, "tracked")
	head.name = "PlayersHead"
	_cards.add_child(head)
	for entry: Dictionary in players:
		_cards.add_child(_player_card(entry))
	var free := _free_slots(present)   # E2: im CO-OP zählen nur offene Plätze (ONSLAUGHT lokal: keine – keine Einladung)
	if free > 0:
		_cards.add_child(_waiting_card(free))
	if ons:
		_cards.add_child(_ons_kit_line())


func _player_card(entry: Dictionary) -> Control:
	var p := int(entry.get("player", 0))
	var own := p == _local
	var left: bool = entry.get("left", false) == true
	var faction := _shown_faction(entry)
	var card := Tap.new()
	card.name = "PlayerRow_%d" % p
	card.custom_minimum_size = Vector2(0.0, CARD_H)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var edge := Color(HoloStyle.COL_LILAC_PALE, 0.8) if own else COL_EDGE
	_style_tap(card, COL_CARD_BG, edge, HoloStyle.COL_CYAN_LIGHT if own else edge)
	if own:
		card.pressed.connect(_open_seat_panel.bind(p))
	else:
		card.mouse_default_cursor_shape = Control.CURSOR_ARROW
	_card_nodes[p] = card
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 9)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_anchor(row, Control.PRESET_FULL_RECT, 7.0, 2.0, -10.0, -2.0)
	card.add_child(row)
	var badge := VBoxContainer.new()
	badge.add_theme_constant_override("separation", 0)
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(badge)
	badge.add_child(Kit.make_label("P%d" % p, 11, HoloStyle.COL_TEXT_DIM, "tracked"))
	var crest: Control = Art.Crest.new()
	crest.name = "Crest_%d" % p
	crest.set("faction", faction)
	crest.custom_minimum_size = Vector2(26.0, 26.0)
	if left:
		crest.modulate = Color(1.0, 1.0, 1.0, 0.4)
	badge.add_child(crest)
	var mid := VBoxContainer.new()
	mid.add_theme_constant_override("separation", 1)
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(mid)
	var name_text := str(entry.get("name", "")).strip_edges()
	if name_text == "":
		name_text = "PLAYER %d" % p
	mid.add_child(_name_label(name_text, HoloStyle.COL_TEXT_DIM if left else HoloStyle.COL_WHITE))
	var tags := PackedStringArray([PlayerFaction.display(faction).to_upper()])
	if entry.get("host", false) == true or p == 1:
		tags.append("HOST")
	if own:
		tags.append("YOU")
	mid.add_child(Kit.clip_label("  ·  ".join(tags), 11, HoloStyle.COL_TEXT_DIM if left else PlayerFaction.color(faction), "tracked"))
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 1)
	right.alignment = BoxContainer.ALIGNMENT_CENTER
	right.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(right)
	_human_status(right, p, entry, left)
	# ONSLAUGHT (2026-11-24): das Kit bringt der Modus – die eigene Karte wählt nur die Fraktion
	var own_hint := "%s  –  CLICK TO PICK YOUR FACTION" if _is_ons(_map()) else "%s  –  CLICK TO PICK FACTION AND GEAR"
	_hint(card, (own_hint % name_text) if own else name_text)
	return card


func _waiting_card(slots: int) -> Control:
	var plate := PanelContainer.new()
	plate.name = "WaitingRow"
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := _flat(Color(COL_CARD_BG, 0.35), COL_EDGE_DIM, 1, 0)
	style.content_margin_left = 12.0
	style.content_margin_right = 10.0
	style.content_margin_top = 6.0
	style.content_margin_bottom = 6.0
	plate.add_theme_stylebox_override("panel", style)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate.add_child(col)
	col.add_child(Kit.clip_label("WAITING FOR PLAYERS …  ·  %d SLOT%s FREE" % [slots, "" if slots == 1 else "S"], 12,
		HoloStyle.COL_TEXT_DIM, "tracked"))
	if _host and not _is_local:
		var invite := HBoxContainer.new()
		invite.name = "InviteBox"
		invite.add_theme_constant_override("separation", 10)
		invite.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_child(invite)
		var word := Kit.make_label("INVITE", 12, HoloStyle.COL_CYAN, "tracked")
		word.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		invite.add_child(word)
		var address := _chip_tap("InviteAddress", _address_text, HoloStyle.COL_WHITE, false)
		address.pressed.connect(_copy_address.bind(_address_copy))
		_hint(address, "Give your partner this address – they type it under JOIN GAME. Click to copy.\n" + TXT_FIREWALL)
		invite.add_child(address)
		var found := _addresses()
		if found.size() > 1:
			var others := Kit.clip_label("OTHER NETWORKS:  " + "  ·  ".join(found.slice(1)), 11, HoloStyle.COL_TEXT_DIM, "tracked")
			others.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			invite.add_child(others)
	return plate


# ==============================================================================
#  ANZEIGE
# ==============================================================================

## Alles aus dem Zustand der Sitzung neu: Karte (bei einem Wechsel die Ausrüstung neu), Karten der rechten Spalte (nur bei sichtbarer
## Änderung neu gebaut – die Signatur trägt Art, Team, Stufe, Gesundheit, Agenten), Ping, Kopf, Optionen, Ebenen, START.
func _refresh() -> void:
	if _net == null or not is_instance_valid(_net):
		return
	var players := _players()
	var mode := _net_mode()
	var versus := mode == MODE_VERSUS
	var entry := _map()
	var mission := _is_mission(entry)
	_summary_now = _summary() if versus else {}
	var seats: Array = _seats(players) if versus else []
	_players_now = players
	_seats_now = seats
	var flashed := false   # E2: Karten-/Modusmeldung in diesem Durchgang – dann keine HOST-CHANGED-Meldung dazu
	var tag := _tag_of(entry)
	if tag != _gear_tag:
		var first := _gear_tag == ""
		_rebuild_gear(entry)
		if not first and not _host:
			_flash("THE HOST PICKED %s – PRESS READY AGAIN" % _shown_title(entry, mode), HoloStyle.COL_GOLD)
			flashed = true
	var info := tag + "|" + mode
	if info != _info_view:
		_info_view = info
		_show_map_info(entry)
		if _free_row != null and is_instance_valid(_free_row):
			var free_title := str(_free_row.get_meta(&"lobby_title")) if _free_row.has_meta(&"lobby_title") else "FREE ROAM"
			var label: Variant = _free_row.get_meta(&"lobby_label") if _free_row.has_meta(&"lobby_label") else null
			if label is HoloLabel and is_instance_valid(label):
				# ONSLAUGHT (2026-11-24): lokal heißt FREE ROAM immer OPEN CITY (auch während DROP YARD gewählt ist – VS PC spielt es als VERSUS)
				Kit.retext(label as HoloLabel, TXT_OPEN_CITY if versus or _is_local else free_title)
	_mark_map_row(entry)
	# ONSLAUGHT (2026-11-24): lokal heißt der Kopf nach der Karte (ONSLAUGHT bzw. VS PC); der Wellenmodus hat keine MORE-Optionen
	var ons := _is_ons(entry)
	if _is_local and _head_title != null and _head_title.text != (TXT_ONSLAUGHT if ons else TXT_VS_PC):
		Kit.retext(_head_title, TXT_ONSLAUGHT if ons else TXT_VS_PC)
	if _more_button != null and _more_button.visible == ons:
		_more_button.visible = not ons
		if ons and _panel_kind == "more":
			_close_layers()
	var present := 0
	var parts := PackedStringArray([mode, str(_local), tag, str(mission), str(entry.get("faction", "")), str(_is_local)])
	for row_entry: Dictionary in players:
		if row_entry.get("left", false) != true:
			present += 1
		parts.append("%d|%s|%s|%d|%s|%s|%s|%s|%s" % [int(row_entry.get("player", 0)), str(row_entry.get("name", "")),
			str(row_entry.get("faction", "")), int(row_entry.get("team", 0)), str(row_entry.get("ready", false)),
			str(row_entry.get("left", false)), str(row_entry.get("host", false)), str(row_entry.get("map_ok", false)),
			str(row_entry.get("map_why", ""))])
	for seat: Variant in seats:
		parts.append(_seat_sig(seat as Dictionary))   # Art, Team, Stufe, Fraktion, Name, Gesundheit je Platz
	if versus:
		parts.append(str(_map_sides(entry)))
		# MENUE-MIX (2026-11-24): Figürchen (Agenten je Platz) und Team-Badges stehen auf den Karten
		parts.append(str(_summary_now.get("agents", {})))
		parts.append(_team_hcp_text(_options()))
	elif _net.get("seats") is Array:
		parts.append(str(_free_slots(present)))   # CO-OP: geschlossene Plätze ändern die Zahl der freien
	var signature := ";".join(parts)
	if signature != _signature:
		_signature = signature
		_rebuild_cards(versus, seats, players, present)
	else:
		for row_entry: Dictionary in players:
			_show_ping(int(row_entry.get("player", 0)), row_entry)
	_update_sketch(versus)
	if _map_hint != null:
		_map_hint.visible = _host and not _is_local and present < 2
	# Modus (der Host kann ihn wechseln). E2: READY bleibt, außer die Karte wechselt mit
	if _last_mode != "" and mode != _last_mode and not _host:
		_flash("THE HOST SWITCHED TO %s" % _mode_word(mode) + (" – PRESS READY AGAIN" if flashed else ""), HoloStyle.COL_GOLD)
		flashed = true
	_last_mode = mode
	var can_coop := _map_modes(entry).has(MODE_COOP)
	for key: String in _mode_buttons.keys():
		var button: HoloButton = _mode_buttons[key]
		button.set_pressed_no_signal(key == mode)
		button.disabled = key == MODE_COOP and not can_coop
		button.queue_redraw()
	if _mode_value != null:
		Kit.retext(_mode_value, _mode_word(mode))
	_show_options(mode, _summary_now)
	_show_more(versus, _summary_now)
	_show_presets(versus, entry)
	_show_summary(versus, _summary_now)
	_show_chips(versus, _summary_now)
	_host_changed(seats, flashed)
	# Eigene Fraktion (bei einer Mission gesperrt) und READY so, wie die Sitzung sie kennt
	var own := _own_entry(players)
	var shown := _shown_faction(own) if not own.is_empty() else _faction
	if not own.is_empty():
		var chosen := PlayerFaction.sanitize(own.get("faction", _faction))
		if chosen != _faction:
			_faction = chosen
	_show_faction(shown, mission)
	var own_ready: bool = not own.is_empty() and own.get("ready", false) == true
	if _ready_button != null:
		if own_ready != _ready_button.button_pressed:
			_ready_button.set_pressed_no_signal(own_ready)
		_ready_button.disabled = not _host and not own.is_empty() and _map_problem(own) != ""
		_show_ready(own_ready)
	_update_layers()
	_show_gear()
	_show_start(players, present)


## Skizze der Kartentafel: Basen in Teamfarbe mit ihren Plätzen („P1 · P3“) – nur bei einer Änderung neu gesetzt
func _update_sketch(versus: bool) -> void:
	if _map_view == null:
		return
	var entry := _map()
	var bases := _sketch_bases(entry, _seats_now, versus)
	# ONSLAUGHT (2026-11-24): Wellenmodus-Karte – rally (mit den Spielern „P1 · P2“), Tore, Kistenpunkte statt Basen
	var ons: Dictionary = {}
	if _is_ons(entry):
		ons = _ons_sketch(entry)
		var names := PackedStringArray()
		for row_entry: Dictionary in _players_now:   # CO-OP: nur Menschen in der Liste (nie CPU, E11)
			if row_entry.get("left", false) != true:
				names.append("P%d" % int(row_entry.get("player", 0)))
		ons["label"] = " · ".join(names)
	var sig := str(bases) + str(ons)
	if sig == _sketch_sig:
		return
	_sketch_sig = sig
	_map_view.set("bases", bases)
	_map_view.set("ons", ons)


## Basen der gewählten Karte für die Teams der Aufstellung: Lage aus mp.bases (normiert), Zuordnung über mp.seating[<Aufteilung>],
## sonst Basen in Teamreihenfolge, ohne Daten MapSketch.default_positions. Nur Anzeige.
func _sketch_bases(entry: Dictionary, seats: Array, versus: bool) -> Array:
	if not versus:
		return []
	var by_team := {}
	for i in seats.size():
		var s: Variant = seats[i]
		if not (s is Dictionary) or str((s as Dictionary).get("kind", "")) == SEAT_CLOSED:
			continue
		var t := clampi(int((s as Dictionary).get("team", 1)), 1, MAX_PLAYERS)
		if not by_team.has(t):
			by_team[t] = []
		(by_team[t] as Array).append(i + 1)
	var teams: Array = by_team.keys()
	teams.sort()
	if teams.is_empty():
		return []
	var info := _base_info(entry)
	var spots: Array = info.get("pos", []) if info.get("pos") is Array else []
	var seating: Dictionary = info.get("seating", {}) if info.get("seating") is Dictionary else {}
	var order: Variant = seating.get(str(_summary_now.get("split", "")))
	var defaults := _default_spots(maxi(teams.size(), 2))
	var out: Array = []
	for k in teams.size():
		var t := int(teams[k])
		var idx := int((order as Array)[k]) if order is Array and k < (order as Array).size() else k
		var pos := Vector2(0.5, 0.5)
		if idx >= 0 and idx < spots.size() and spots[idx] is Vector2:
			pos = spots[idx]
		elif k < defaults.size() and defaults[k] is Vector2:
			pos = defaults[k]
		var names := PackedStringArray()
		for n: Variant in (by_team[t] as Array):
			names.append("P%d" % int(n))
		out.append({"pos": pos, "letter": _team_letter(t), "color": _team_color(t), "label": " · ".join(names)})
	return out


## Standardlage je Basenzahl (lobby_art.MapSketch.default_positions)
static func _default_spots(sides: int) -> Array:
	var got: Variant = Art.MapSketch.default_positions(sides)
	return got if got is Array else []


## Basenlage einer Versus-Karte (einmal je Datei gelesen und gemerkt): Startpunkte mp.bases[i].start[0].pos (x/z) um ihre Mitte auf
## 0..1 normiert, dazu mp.seating. FREE ROAM und Missionen: {} (Standardlage)
static func _base_info(entry: Dictionary) -> Dictionary:
	var path := str(entry.get("path", ""))
	if path == "" or str(entry.get("kind", "")) != KIND_MP:
		return {}
	if _base_cache.has(path):
		return _base_cache[path]
	var out := {}
	if FileAccess.file_exists(path):
		var data := MissionData.load_file(path)
		var mp: Variant = data.get("mp")
		if mp is Dictionary:
			var raw: Array = []
			var bases: Variant = (mp as Dictionary).get("bases")
			if bases is Array:
				for b: Variant in (bases as Array):
					var start: Variant = (b as Dictionary).get("start") if b is Dictionary else null
					var first: Variant = (start as Array)[0] if start is Array and not (start as Array).is_empty() else null
					var pos: Variant = (first as Dictionary).get("pos") if first is Dictionary else null
					if pos is Array and (pos as Array).size() >= 3:
						raw.append(Vector2(float((pos as Array)[0]), float((pos as Array)[2])))
			if not raw.is_empty():
				var lo: Vector2 = raw[0]
				var hi: Vector2 = raw[0]
				for v: Vector2 in raw:
					lo = Vector2(minf(lo.x, v.x), minf(lo.y, v.y))
					hi = Vector2(maxf(hi.x, v.x), maxf(hi.y, v.y))
				var mid := (lo + hi) * 0.5
				var reach := maxf(maxf(hi.x - lo.x, hi.y - lo.y) * 0.5, 1.0)
				var spots: Array = []
				for v: Vector2 in raw:
					var p := (v - mid) / reach * 0.38 + Vector2(0.5, 0.5)
					spots.append(Vector2(clampf(p.x, 0.08, 0.92), clampf(p.y, 0.1, 0.9)))
				out["pos"] = spots
			var seating: Variant = (mp as Dictionary).get("seating")
			if seating is Dictionary:
				out["seating"] = (seating as Dictionary).duplicate()
	_base_cache[path] = out
	return out


## Schnellwahl nur beim Host in VERSUS; FREE FOR ALL nur, wenn die Karte ffa kann (sonst gesperrt: Schloss im Bild, „NEEDS 3–4 BASES“,
## Klick nennt den Grund). Hervorgehoben ist die Aufteilung, die gerade steht (summary().split)
func _show_presets(versus: bool, entry: Dictionary) -> void:
	if _presets_row == null:
		return
	_presets_row.visible = versus and _host
	if not versus:
		return
	var ffa_ok: bool = entry.get("ffa", false) == true and _map_sides(entry) >= 3
	var reason := TXT_FFA_MAP % [_shown_title(entry, MODE_VERSUS), _map_sides(entry)]
	var split := str(_summary_now.get("split", ""))
	for key: String in _preset_buttons.keys():
		var tile: HoloButton = _preset_buttons[key]
		var locked := key == "ffa" and not ffa_ok
		tile.set_meta(&"lobby_lock", reason if locked else "")
		var on := not locked and (split == key or (key == "ffa" and split.begins_with("ffa")))
		if tile.button_pressed != on:
			tile.set_pressed_no_signal(on)
			tile.queue_redraw()
		var icon: Variant = tile.get_meta(&"lobby_icon") if tile.has_meta(&"lobby_icon") else null
		if icon is Control and is_instance_valid(icon):
			(icon as Control).set("locked", locked)
		var why: Variant = tile.get_meta(&"lobby_why") if tile.has_meta(&"lobby_why") else null
		if why is Control and is_instance_valid(why):
			(why as Control).visible = locked
		tile.modulate = Color(1.0, 1.0, 1.0, 0.7 if locked else 1.0)
		_set_hint(tile, reason if locked else str(PRESET_HINTS.get(key, "")))


func _on_preset_pressed(key: String) -> void:
	var tile: Variant = _preset_buttons.get(key)
	var lock := ""
	if tile is HoloButton and (tile as HoloButton).has_meta(&"lobby_lock"):
		lock = str((tile as HoloButton).get_meta(&"lobby_lock"))
	if lock != "":
		HoloSounds.play(HoloSounds.WEAPON_SELL)
		_flash(lock, HoloStyle.COL_GOLD)
		_show_presets(_net_mode() == MODE_VERSUS, _map())
		return
	_choose_preset(key)
	_show_presets(_net_mode() == MODE_VERSUS, _map())


## Kräfte (VsLine), PERFORMANCE und FULL-Warnzeile (MorePanel) aus summary()
func _show_summary(versus: bool, summary: Dictionary) -> void:
	var show := versus and not summary.is_empty()
	var forces := str(summary.get("forces", "")) if show else ""
	if _forces_line != null:
		_forces_line.color = HoloStyle.COL_RED if forces.contains("MUCH") else \
			(HoloStyle.COL_GOLD if forces.contains("STRONGER") else HoloStyle.COL_GREEN)
		Kit.retext(_forces_line, forces.replace("FORCES: ", "").replace("TEAM ", ""))
		_set_hint(_forces_line, (forces + "  –  estimate from levels, agents and health.") if forces != "" else "")
	var perf: Dictionary = summary.get("perf") if show and summary.get("perf") is Dictionary else {}
	var perf_text := str(perf.get("line", ""))
	if str(perf.get("hint", "")) != "":
		perf_text += "  ·  " + str(perf.get("hint", ""))
	var grade := str(perf.get("grade", ""))
	if _perf_line != null:
		_perf_line.color = HoloStyle.COL_GREEN if grade == "SMOOTH" else (HoloStyle.COL_GOLD if grade == "OK" else HoloStyle.COL_RED)
		_perf_line.visible = perf_text != ""
		Kit.retext(_perf_line, perf_text)
	var warn := str(summary.get("warn", "")) if show else ""
	if _warn_line != null:
		_warn_line.visible = warn != ""
		Kit.retext(_warn_line, warn)


## Regel-Chips im Kopf: Modus, Serie, Zeit, Wertung; geänderte Optionen mit Punkt (höchstens CHIPS_OPT_MAX, Rest „+N“). Klick → MORE
func _show_chips(versus: bool, summary: Dictionary) -> void:
	if _rule_chips == null:
		return
	var items: Array = []   # [Name, Text, Farbe, geändert, Erklärung]
	var ons := _is_ons(_map())
	if ons:
		# ONSLAUGHT (2026-11-24), Vertrag 8: Regel-Chips des Wellenmodus – nur Anzeige (keine Optionen, kein MORE), Erklärung beim Darüberfahren
		for item: Array in ONS_CHIPS:
			items.append([str(item[0]), str(item[1]), COL_ONS if str(item[0]) == "ons_waves" else HoloStyle.COL_LILAC_PALE, false,
				str(item[2])])
		var best := Profiles.ons_record(Profiles.active(), str(_map().get("key", "")))
		if not best.is_empty():
			items.append(["ons_best", "BEST %d" % int(best.get("kills", 0)), HoloStyle.COL_GOLD, false,
				"Your best run on this map: %d kills, wave %d." % [int(best.get("kills", 0)), int(best.get("wave", 0))]])
	elif versus:
		var open_city := str(_map().get("kind", KIND_FREE)) == KIND_FREE
		var parts := _rule_parts(open_city, int(summary.get("sides", 2)))
		var ranked: bool = summary.get("ranked", false) == true
		items.append(["mode", "ELIMINATION", HoloStyle.COL_LILAC_PALE, false, "ELIMINATION – the last squad standing wins the game."])
		if str(parts.get("series", "")) != "":
			items.append(["series", str(parts["series"]), HoloStyle.COL_LILAC_PALE, false, "Games per match."])
		if str(parts.get("time", "")) != "":
			items.append(["time", str(parts["time"]), HoloStyle.COL_LILAC_PALE, false, "Time per game, then sudden death."])
		items.append(["rank", TXT_RANKED if ranked else TXT_UNRANKED, HoloStyle.COL_GREEN if ranked else HoloStyle.COL_TEXT_DIM, false,
			"RANKED needs the standard kit, equal teams, no CPU and no handicap."])
	else:
		items.append(["mode", "CO-OP", HoloStyle.COL_LILAC_PALE, false, str(TXT_MODE.get(MODE_COOP, ""))])
	var changed: Array = [] if ons else _changed_options(versus, summary)
	for i in changed.size():
		var c: Array = changed[i]
		if i < CHIPS_OPT_MAX or changed.size() == CHIPS_OPT_MAX + 1:
			items.append([str(c[0]), str(c[1]), HoloStyle.COL_CYAN_PALE, true, str(c[2])])
		else:
			items.append(["more", "+%d" % (changed.size() - CHIPS_OPT_MAX), HoloStyle.COL_CYAN_PALE, true,
				"%d more changed options." % (changed.size() - CHIPS_OPT_MAX)])
			break
	_show_badge(changed.size())
	var sig := str(items)
	if sig == _chips_sig:
		return
	_chips_sig = sig
	for child: Node in _rule_chips.get_children():
		if _hover_owner == child:
			_hover_owner = null
			_hover_line.text = ""
		_rule_chips.remove_child(child)
		child.queue_free()
	for item: Array in items:
		var tint: Color = item[2]
		var chip := _chip_tap("Chip_" + str(item[0]), str(item[1]), tint, item[3] == true)
		if ons:
			chip.mouse_default_cursor_shape = Control.CURSOR_ARROW   # ONSLAUGHT (2026-11-24): nur Anzeige – keine MORE-Ebene
			_hint(chip, str(item[4]))
		else:
			chip.pressed.connect(_open_more)
			_hint(chip, str(item[4]) + "  –  CLICK FOR MORE OPTIONS")
		_rule_chips.add_child(chip)


## „BEST OF 3“ / „FIRST TO 2“ und „6:00“ (Werte aus mp_tuning.gd wie _versus_rules_text)
func _rule_parts(open_city: bool, sides := 2) -> Dictionary:
	var out := {"series": "", "time": ""}
	if _tuning_script() == null:
		return out
	var times: Variant = _tuning.call("elim_times_for", open_city, sides) if _has_static(_tuning, "elim_times_for") \
		else _tuning.call("elim_times", open_city)
	var consts := _tuning.get_script_constant_map()
	var best: Variant = consts.get("SERIES_BEST_OF", 3)
	if sides <= 2 and _has_static(_tuning, "series_max_games"):
		best = _tuning.call("series_max_games", 2)
	var seconds := int((times as Dictionary).get("time", 0)) if times is Dictionary else 0
	out["series"] = ("FIRST TO %d" % int(consts.get("SERIES_WINS", 2))) if sides >= 3 else ("BEST OF %d" % int(best))
	if seconds > 0:
		out["time"] = "%d:%02d" % [floori(seconds / 60.0), seconds % 60]
	return out


## Optionen ≠ Vorgabe: [Schlüssel, Chiptext, Erklärung] – Zahl = MoreBadge
func _changed_options(versus: bool, summary: Dictionary) -> Array:
	var out: Array = []
	var opts := _options()
	if versus:
		if str(opts.get("gear", GEAR_EQUAL)) == GEAR_OWN:
			out.append(["gear", "OWN GEAR", TXT_OWN_UNRANKED])
		if str(opts.get("team_size", TEAM_SIZE_EQUAL)) == TEAM_SIZE_FULL:
			out.append(["team_size", "FULL SQUADS", TXT_TEAM_FULL])
		var got: Variant = _ask("city_choices", [], ["full"])
		var choices: Array = got if got is Array and not (got as Array).is_empty() else ["full"]
		var pick := str(opts.get(OPT_CITY, ""))
		if choices.has(pick) and pick != str(choices[choices.size() - 1]):
			out.append(["city", "CITY " + pick.to_upper(), "City life below the map's default."])
		if str(opts.get(OPT_FACTIONS, "")) == FACTIONS_ALIGNED:
			out.append(["factions", "ALIGNED", "FACTIONS: ALIGNED – UNRANKED"])
		var sides := int(summary.get("sides", 2))
		var per: Variant = opts.get(OPT_AGENTS)
		if sides >= 3 and typeof(per) in [TYPE_INT, TYPE_FLOAT] and int(per) != _ffa_default(sides):
			out.append(["agents", "%d PER SIDE" % int(per), "Agents per side in a free for all."])
		var hcp := _team_hcp_text(opts)
		if hcp != "":
			out.append(["team_hcp", hcp.replace("TEAM ", ""), "HANDICAP: " + hcp + " · UNRANKED"])
	var police_mode := _police_mode(_net_mode())
	if Modes.allows(police_mode, "police_pick"):
		var police := Modes.police_checks(police_mode, str(opts.get("police_checks", "")))
		if police != Modes.police_checks(police_mode, ""):
			out.append(["police", "POLICE " + _police_word(police), TXT_POLICE_CAPTION + ": " + _police_word(police)])
	return out


## Agenten je Seite ab 3 Seiten ohne Wahl (MpTuning.FFA_AGENTS)
func _ffa_default(sides: int) -> int:
	var t := _tuning_script()
	if t != null:
		var table: Variant = t.get_script_constant_map().get("FFA_AGENTS")
		if table is Dictionary and (table as Dictionary).has(sides):
			return int((table as Dictionary)[sides])
	return 4 if sides <= 3 else 3


func _show_badge(count: int) -> void:
	if _more_badge == null:
		return
	_more_badge.visible = count > 0
	if _more_badge_label != null and _more_badge_label.text != str(count):
		_more_badge_label.text = str(count)


## Mitspieler: „HOST CHANGED: …“ bei Platz-, Team-, Stufen- und Optionswechsel des Hosts (Vergleich alt/neu, höchstens eine Meldung je
## HOST_CHANGED_MS; was dazwischen kommt, meldet der nächste Durchgang gesammelt). resync: Karten-/Moduswechsel (eigene Meldung)
func _host_changed(seats: Array, resync: bool) -> void:
	if _host or _is_local:
		return
	var now_snap := _setup_snapshot(seats)
	if _setup_seen.is_empty() or resync or str(_setup_seen.get("mode", "")) != str(now_snap.get("mode", "")):
		_setup_seen = now_snap
		return
	if now_snap == _setup_seen:
		return
	var now := Time.get_ticks_msec()
	if now - _setup_flash_ms < HOST_CHANGED_MS:
		if not _setup_pending and is_inside_tree():
			_setup_pending = true
			get_tree().create_timer(float(HOST_CHANGED_MS - (now - _setup_flash_ms)) / 1000.0 + 0.05).timeout.connect(
				_on_setup_timer)
		return
	var text := _setup_diff(_setup_seen, now_snap)
	_setup_seen = now_snap
	if text == "":
		return
	_setup_flash_ms = now
	host_changed_last = TXT_HOST_CHANGED % text
	host_changed_count += 1
	_flash(host_changed_last, HoloStyle.COL_GOLD)


func _on_setup_timer() -> void:
	_setup_pending = false
	if not _done:
		_refresh()


## Stand, den der Mitspieler vergleicht: Modus, Optionen, je Platz Art/Stufe/Team
func _setup_snapshot(seats: Array) -> Dictionary:
	var opts := _options()
	var snap := {"mode": _net_mode(), "gear": str(opts.get("gear", GEAR_EQUAL)),
		"team_size": str(opts.get("team_size", TEAM_SIZE_EQUAL)), "police": str(opts.get("police_checks", "")),
		# E4a (2026-11-23): MORE – CITY, FACTIONS, AGENTS, HANDICAP je Team
		"city": str(opts.get(OPT_CITY, "")), "factions": str(opts.get(OPT_FACTIONS, "")), "agents": str(opts.get(OPT_AGENTS, "")),
		"team_hcp": _team_hcp_text(opts)}
	for i in seats.size():
		var s: Dictionary = seats[i]
		snap["s%d" % (i + 1)] = [str(s.get("kind", "")), str(s.get("level", "")), int(s.get("team", 0)), _seat_health(s),
			_seat_plus(s)]   # E4a: dazu Gesundheit und IMPOSSIBLE+
	return snap


## „P3 TEAM B · CPU HARD · FULL SQUADS“ – nur Neues; ein Mensch, der kommt oder geht, meldet die Sitzung selbst (notice)
func _setup_diff(old: Dictionary, now: Dictionary) -> String:
	var parts := PackedStringArray()
	for i in MAX_PLAYERS:
		var key := "s%d" % (i + 1)
		if not now.has(key) or not old.has(key) or now[key] == old[key]:
			continue
		var a: Array = old[key]
		var b: Array = now[key]
		var bits := PackedStringArray()
		if int(a[2]) != int(b[2]) and str(b[0]) != SEAT_CLOSED:
			bits.append("TEAM " + _team_letter(int(b[2])))
		var was_human := str(a[0]) == SEAT_HUMAN or str(b[0]) == SEAT_HUMAN
		var plus_now: bool = b.size() > 4 and b[4] == true
		var plus_was: bool = a.size() > 4 and a[4] == true
		if not was_human and (str(a[0]) != str(b[0]) or str(a[1]) != str(b[1]) or plus_now != plus_was):
			bits.append(_seat_text(str(b[0]), str(b[1]), plus_now))
		elif b.size() > 3 and a.size() > 3 and int(a[3]) != int(b[3]) and str(b[0]) != SEAT_CLOSED:
			bits.append("H %d %%" % int(b[3]))   # E4a (2026-11-23): HANDICAP-Gesundheit des Platzes
		if not bits.is_empty():
			parts.append("P%d %s" % [i + 1, " · ".join(bits)])
	if str(old.get("gear", "")) != str(now.get("gear", "")):
		parts.append(TXT_STANDARD_KIT if str(now.get("gear", "")) == GEAR_EQUAL else TXT_OWN_UNRANKED)
	if str(old.get("team_size", "")) != str(now.get("team_size", "")):
		parts.append(TXT_TEAM_FULL if str(now.get("team_size", "")) == TEAM_SIZE_FULL else TXT_TEAM_EQUAL)
	if str(old.get("police", "")) != str(now.get("police", "")) and str(now.get("police", "")) != "":
		parts.append(TXT_POLICE_CAPTION + " " + _police_word(str(now.get("police", ""))))
	# E4a (2026-11-23): MORE
	if str(old.get("city", "")) != str(now.get("city", "")) and str(now.get("city", "")) != "":
		parts.append("CITY " + str(now.get("city", "")).to_upper())
	if str(old.get("factions", "")) != str(now.get("factions", "")) and str(now.get("factions", "")) != "":
		parts.append("FACTIONS " + str(now.get("factions", "")).to_upper())
	if str(old.get("agents", "")) != str(now.get("agents", "")) and str(now.get("agents", "")) != "":
		parts.append("AGENTS " + str(now.get("agents", "")))
	if str(old.get("team_hcp", "")) != str(now.get("team_hcp", "")):
		parts.append("HANDICAP " + (str(now.get("team_hcp", "")) if str(now.get("team_hcp", "")) != "" else "OFF"))
	if parts.size() > 3:
		parts = parts.slice(0, 3)
		parts.append("…")
	return " · ".join(parts)


# ==============================================================================
#  PLÄTZE (PARTEIEN + GEFUEHL (E2) (2026-11-23); MENUE-MIX (2026-11-24): Wege mit festem Wert für Karten und SeatPanel)
# ==============================================================================

## Host: Platz-Schalter (OPEN → CPU EASY → … → CLOSED; die Sitzung kennt die Reihenfolge, auch lokal und im CO-OP)
func _cycle_seat(n: int, back: bool) -> void:
	if _done or not _host:
		return
	_ask("cycle_seat", [n, back])


## Host: Team-Schalter – Linksklick nächstes, Rechtsklick voriges Team, reihum über so viele Teams, wie die Karte Seiten hat
func _cycle_team(n: int, team: int, back: bool) -> void:
	if _done or not _host:
		return
	var sides := _map_sides(_map())
	var next := posmod(clampi(team, 1, MAX_PLAYERS) - 1 + (-1 if back else 1), sides) + 1
	if next != team:
		_ask("set_team", [n, next])


## Host: Fraktion eines CPU-Platzes reihum (EUROCORP → CHURCH → UNGUIDED) – Wappen der Karte: links vor, rechts zurück
func _cycle_cpu_faction(n: int, faction: String, back: bool) -> void:
	if _done or not _host:
		return
	var keys: Array = PlayerFaction.KEYS
	var i := keys.find(faction)
	_ask("set_cpu_faction", [n, str(keys[posmod(i + (-1 if back else 1), keys.size())])])


## MENUE-MIX (2026-11-24): Stufenbalken Seat_<n> – links nächste, rechts vorige Stufe, Kreis NUR über EASY … IMPOSSIBLE+ (set_seat)
func _cycle_level(n: int, back: bool) -> void:
	if _done or not _host:
		return
	var seat := _seat_view(n)
	if str(seat.get("kind", "")) != SEAT_CPU:
		return
	var i := LEVEL_KEYS.find(_seat_level_key(seat))
	var next := str(LEVEL_KEYS[posmod(maxi(i, 0) + (-1 if back else 1), LEVEL_KEYS.size())])
	_ask("set_seat", [n, SEAT_CPU, next])
	_flash("P%d  ·  CPU %s" % [n, _level_word(next)], HoloStyle.COL_GOLD)


## Host: Schnellwahl (set_preset der Sitzung setzt Teams und belegt bzw. schließt Plätze, 2.3)
func _choose_preset(key: String) -> void:
	if _done or not _host:
		return
	_ask("set_preset", [key])


## Host: TEAM SIZE (EQUAL / FULL) – READY bleibt stehen (2.6)
func _choose_team_size(key: String) -> void:
	if _done or not _host:
		return
	key = TEAM_SIZE_FULL if key == TEAM_SIZE_FULL else TEAM_SIZE_EQUAL
	if key == str(_options().get("team_size", TEAM_SIZE_EQUAL)):
		return
	_ask("set_option", ["team_size", key])
	_flash(TXT_TEAM_FULL if key == TEAM_SIZE_FULL else TXT_TEAM_EQUAL, HoloStyle.COL_GOLD)


## MENUE-MIX (2026-11-24): SLOT des SeatPanels bzw. „+ CPU“/„✕ CLOSE“ der INVITE-Karte (set_seat; CPU behält ihre Stufe, sonst EASY)
func _choose_kind(n: int, kind: String) -> void:
	if _done or not _host:
		return
	if kind == SEAT_CPU and _is_mission(_map()):
		HoloSounds.play(HoloSounds.WEAPON_SELL)
		_flash("CPU SLOTS: VERSUS MAPS ONLY", HoloStyle.COL_GOLD)
		_sync_layers()
		return
	_ask("set_seat", [n, kind, ""])
	_flash("P%d  ·  %s" % [n, "CPU" if kind == SEAT_CPU else kind.to_upper()], HoloStyle.COL_GOLD)


## MENUE-MIX (2026-11-24): LEVEL des SeatPanels – mit LevelAll für ALLE Gegner (set_cpu_levels), sonst nur dieser Platz (set_seat)
func _choose_level(n: int, level: String) -> void:
	if _done or not _host:
		return
	if _level_all and _is_opponent(n):
		if _ask("set_cpu_levels", [level], false) == true:
			_flash("ALL OPPONENTS  ·  CPU %s" % _level_word(level), HoloStyle.COL_GOLD)
		return
	_ask("set_seat", [n, SEAT_CPU, level])
	_flash("P%d  ·  CPU %s" % [n, _level_word(level)], HoloStyle.COL_GOLD)


## LevelAll „SAME FOR ALL OPPONENTS“: an → alle Gegner sofort auf die Stufe dieses Platzes, weitere Stufenwahl gilt für alle
func _choose_level_all(n: int) -> void:
	if _done or not _host:
		return
	_level_all = _sp_level_all != null and _sp_level_all.button_pressed
	if _level_all:
		var level := _seat_level_key(_seat_view(n))
		if _ask("set_cpu_levels", [level], false) == true:
			_flash("ALL OPPONENTS  ·  CPU %s" % _level_word(level), HoloStyle.COL_GOLD)


## MENUE-MIX (2026-11-24): TEAM des SeatPanels (set_team) – Teams über die Seiten der Karte hinaus sind gesperrt
func _choose_team(n: int, team: int) -> void:
	if _done or not _host:
		return
	if team > _map_sides(_map()):
		HoloSounds.play(HoloSounds.WEAPON_SELL)
		_flash(TXT_HOLDS_SIDES % [_shown_title(_map(), MODE_VERSUS), _map_sides(_map())], HoloStyle.COL_GOLD)
		_sync_layers()
		return
	_ask("set_team", [n, team])


## MENUE-MIX (2026-11-24): FACTION eines CPU-Platzes im SeatPanel (set_cpu_faction)
func _choose_cpu_faction(n: int, key: String) -> void:
	if _done or not _host:
		return
	_ask("set_cpu_faction", [n, PlayerFaction.sanitize(key)])


## MENUE-MIX (2026-11-24): HEALTH des SeatPanels (set_handicap) – Mensch und CPU gleich (W7)
func _choose_health(n: int, health: int) -> void:
	if _done or not _host:
		return
	if health == _seat_health(_seat_view(n)):
		return
	_ask("set_handicap", [n, health])
	_flash("P%d HANDICAP %d %% HEALTH%s" % [n, health, "" if health == 100 else " – UNRANKED"], HoloStyle.COL_GOLD)


## MENUE-MIX (2026-11-24): EXTRA AGENTS des TeamPanels (set_team_handicap)
func _choose_team_hcp(team: int, agents: int) -> void:
	if _done or not _host:
		return
	_ask("set_team_handicap", [team, agents])
	_flash("TEAM %s HANDICAP +%d AGENTS – UNRANKED" % [_team_letter(team), agents] if agents > 0 else
		"TEAM %s HANDICAP OFF" % _team_letter(team), HoloStyle.COL_GOLD)


## MENUE-MIX (2026-11-24): SeatRemove „✕ REMOVE CPU“ (→ CLOSED)
func _remove_seat(n: int) -> void:
	if _done or not _host:
		return
	_ask("set_seat", [n, SEAT_CLOSED, ""])
	_flash("P%d  ·  CLOSED" % n, HoloStyle.COL_GOLD)


## MENUE-MIX (2026-11-24): AddSeat_<X> – erster geschlossener Platz wird CPU EASY (online auf einer Mission: OPEN) im Team X
func _add_seat(team: int) -> void:
	if _done or not _host:
		return
	var open_only := _is_mission(_map()) and not _is_local
	for i in range(1, mini(_seats_now.size(), MAX_PLAYERS)):
		var s: Variant = _seats_now[i]
		if not (s is Dictionary) or str((s as Dictionary).get("kind", "")) != SEAT_CLOSED:
			continue
		var n := i + 1
		_ask("set_seat", [n, SEAT_OPEN if open_only else SEAT_CPU, "" if open_only else "easy"])
		_ask("set_team", [n, team])
		_flash("P%d  ·  %s  ·  TEAM %s" % [n, "OPEN" if open_only else "CPU EASY", _team_letter(team)], HoloStyle.COL_GOLD)
		return


## Text des Platz-Schalters: „CPU EASY“ / „OPEN“ / „CLOSED“ (Mensch: „PLAYER“). E4a (2026-11-23): plus → „CPU IMPOSSIBLE+“
static func _seat_text(kind: String, level: String, plus := false) -> String:
	match kind:
		SEAT_CPU:
			return CPU_WORD + " " + (PLUS_WORD if plus else str(LEVEL_TEXT.get(level, "EASY")))
		SEAT_CLOSED:
			return "CLOSED"
		SEAT_HUMAN:
			return "PLAYER"
	return "OPEN"


static func _seat_sig(seat: Dictionary) -> String:
	return "%s|%d|%s|%s|%s|%s|%s" % [str(seat.get("kind", "")), int(seat.get("team", 0)), str(seat.get("level", "")),
		str(seat.get("faction", "")), str(seat.get("name", "")), str(seat.get("style", "")),
		str(seat.get("handicap", ""))]   # E4a (2026-11-23): HANDICAP ändert die Karte


static func _team_letter(team: int) -> String:
	return str(TEAM_LETTERS[clampi(team - 1, 0, TEAM_LETTERS.size() - 1)])


## Teamfarbe (Spiegel mp_tuning.TEAM_COLORS – die Seite liest das Skript nur im Versus; so steht die Karte auch ohne es)
func _team_color(team: int) -> Color:
	var tuning := _tuning_script()
	if tuning != null:
		var c: Variant = tuning.call("team_color", team)
		if c is Color:
			return c
	return TEAM_LETTER_COLORS[clampi(team - 1, 0, TEAM_LETTER_COLORS.size() - 1)]


## Belegte Plätze (Mensch oder CPU)
static func _occupied(seats: Array) -> int:
	var n := 0
	for seat: Variant in seats:
		var kind := str((seat as Dictionary).get("kind", "")) if seat is Dictionary else ""
		if kind == SEAT_HUMAN or kind == SEAT_CPU:
			n += 1
	return n


## Seiten der Karte (Eintrag sides, net_maps 3.4; ohne Angabe 2)
func _map_sides(entry: Dictionary) -> int:
	var sides := int(entry.get("sides", _summary_now.get("map_sides", 2)))
	return clampi(sides, 2, MAX_PLAYERS)


## Freie Plätze im CO-OP: offene Plätze der Sitzung (seats), sonst 4 − anwesende Spieler
func _free_slots(present: int) -> int:
	var raw: Variant = _net.get("seats") if _net != null and is_instance_valid(_net) else null
	if raw is Array and (raw as Array).size() >= MAX_PLAYERS:
		var free := 0
		for seat: Variant in (raw as Array):
			if seat is Dictionary and str((seat as Dictionary).get("kind", "")) == SEAT_OPEN:
				free += 1
		return free
	return maxi(MAX_PLAYERS - present, 0)


## Die 4 Plätze (2.1, abgeleitet): seats der Sitzung, sonst lobby.seats, sonst aus players
func _seats(players: Array) -> Array:
	var raw: Variant = _net.get("seats") if _net != null and is_instance_valid(_net) else null
	if not (raw is Array) or (raw as Array).size() < MAX_PLAYERS:
		var info: Variant = _net.get("lobby") if _net != null and is_instance_valid(_net) else null
		raw = (info as Dictionary).get("seats") if info is Dictionary else null
	var out: Array = []
	for i in MAX_PLAYERS:
		if raw is Array and i < (raw as Array).size() and (raw as Array)[i] is Dictionary:
			out.append((raw as Array)[i])
			continue
		var e := _entry_of_player(players, i + 1)
		if e.is_empty():
			out.append({"kind": SEAT_OPEN, "team": 1 if i % 2 == 0 else 2, "level": "", "style": "", "faction": "", "name": ""})
		else:
			out.append({"kind": SEAT_CPU if e.has("bot") else SEAT_HUMAN, "team": int(e.get("team", i + 1)),
				"level": str(e.get("level", "")), "style": str(e.get("style", "")), "faction": str(e.get("faction", "")),
				"name": str(e.get("name", ""))})
	return out


## MENUE-MIX (2026-11-24): Sicht eines Platzes für Karte/SeatPanel (VERSUS: seats; CO-OP: der Spieler als Menschenplatz)
func _seat_view(n: int) -> Dictionary:
	if _net_mode() == MODE_VERSUS:
		if n >= 1 and n <= _seats_now.size() and _seats_now[n - 1] is Dictionary:
			return _seats_now[n - 1]
		return {}
	var e := _entry_of_player(_players_now, n)
	if e.is_empty():
		return {}
	return {"kind": SEAT_HUMAN, "team": 1, "faction": str(e.get("faction", "")), "name": str(e.get("name", ""))}


## Team eines Platzes / das eigene; Gegner = anderes Team als der eigene Platz
func _seat_team(n: int) -> int:
	return clampi(int(_seat_view(n).get("team", 1)), 1, MAX_PLAYERS)


func _is_opponent(n: int) -> bool:
	return _seat_team(n) != _seat_team(maxi(_local, 1))


## Agenten eines Platzes aus summary().agents (Schlüssel Zahl oder Text), sonst 4
func _seat_agents(n: int) -> int:
	var a: Variant = _summary_now.get("agents")
	if a is Dictionary:
		var d: Dictionary = a
		var v: Variant = d.get(n, d.get(str(n)))
		if typeof(v) in [TYPE_INT, TYPE_FLOAT]:
			return clampi(int(v), 0, 8)
	return 4


## Stufe eines CPU-Platzes als Kreisstelle (IMPOSSIBLE+ abgeleitet), Wort und Balkenzahl
func _seat_level_key(seat: Dictionary) -> String:
	if _seat_plus(seat):
		return LEVEL_PLUS
	var level := str(seat.get("level", ""))
	return level if LEVEL_TEXT.has(level) else "easy"


static func _level_word(key: String) -> String:
	return PLUS_WORD if key == LEVEL_PLUS else str(LEVEL_TEXT.get(key, "EASY"))


static func _level_fill(key: String) -> int:
	return clampi(LEVEL_KEYS.find(key) + 1, 1, 4)


## Zusammenfassung der Sitzung (summary(), beide Rollen; sonst lobby.summary; sonst leer)
func _summary() -> Dictionary:
	var s: Variant = _ask("summary", [], null)
	if s is Dictionary:
		return s
	var info: Variant = _net.get("lobby") if _net != null and is_instance_valid(_net) else null
	var t: Variant = (info as Dictionary).get("summary") if info is Dictionary else null
	return t if t is Dictionary else {}


static func _entry_of_player(players: Array, p: int) -> Dictionary:
	for e: Variant in players:
		if e is Dictionary and int((e as Dictionary).get("player", 0)) == p:
			return e
	return {}


## VS PC: nur Versus-Karten (kind mp) und FREE ROAM (als OPEN CITY)
static func _versus_entries(entries: Array) -> Array:
	var out: Array = []
	for e: Variant in entries:
		if e is Dictionary and str((e as Dictionary).get("kind", "")) in [KIND_MP, KIND_FREE]:
			out.append(e)
	return out


## mp_tuning.gd (per load(), nur im Versus) – gemerkt in _tuning
func _tuning_script() -> Script:
	if _tuning == null and ResourceLoader.exists(MP_TUNING_PATH):
		var s: Variant = load(MP_TUNING_PATH)
		_tuning = s if s is Script else null
	return _tuning


## Ping eines Menschen in seine Signalbalken (der Host trägt keinen)
func _show_ping(p: int, entry: Dictionary) -> void:
	var bars: Variant = _ping_labels.get(p)
	if not (bars is PingBars) or not is_instance_valid(bars):
		return
	var ms := -1
	if entry.get("left", false) != true:
		ms = int(entry.get("ping", -1))
	(bars as PingBars).set_ms(ms)


## Titel, Fakten und Beschreibung (Tooltip/Hinweis) der gewählten Karte; Saat der Skizze
func _show_map_info(entry: Dictionary) -> void:
	var mode := _net_mode()
	Kit.retext(_map_title, _shown_title(entry, mode))
	var facts := PackedStringArray()
	if _is_ons(entry):
		# ONSLAUGHT (2026-11-24), Vertrag 8: Wellenmodus-Karte – Fakten kurz, die Regelkarte beim Darüberfahren
		facts.append(TXT_ONSLAUGHT)
		facts.append(_ons_players_text(entry))
		facts.append("ENDLESS WAVES")
		facts.append("CITY OFF")
		Kit.retext(_map_facts, "  ·  ".join(facts))
		_show_desc(_ons_card(false))
		_map_facts.tooltip_text = _ons_card(true)
		_map_title.tooltip_text = _ons_card(true)
		if _map_view != null:
			_map_view.set("seed", absi(hash(str(entry.get("key", "")))))
			_map_view.set("dim", false)
			_sketch_sig = ""
		return
	if str(entry.get("kind", "")) == KIND_MP:
		facts.append("%d BASES" % clampi(int(entry.get("sides", 2)), 2, MAX_PLAYERS))
		if str(entry.get("size", "")) != "":
			facts.append(str(entry.get("size", "")))
		facts.append("VERSUS MAP")
		facts.append("CITY " + str(entry.get("city", "full")).to_upper())   # E4a (2026-11-23): Stadtstufe der Karte
	elif _is_mission(entry):
		var campaign := str(entry.get("campaign", ""))
		if campaign != "":
			facts.append(PlayerFaction.campaign_title(campaign).to_upper())
			if int(entry.get("order", 0)) > 0:
				facts.append("MISSION %d" % int(entry.get("order", 0)))
		else:
			facts.append("SINGLE MISSION")
		var faction := str(entry.get("faction", ""))
		if faction != "":
			facts.append("PLAY AS " + PlayerFaction.display(faction).to_upper())
		facts.append("CO-OP")
	else:
		facts.append("OPEN CITY")
		if str(entry.get("size", "")) != "":
			facts.append(str(entry.get("size", "")))
		facts.append("VERSUS · " + TXT_UNRANKED if mode == MODE_VERSUS else "CO-OP OR VERSUS")
	Kit.retext(_map_facts, "  ·  ".join(facts))
	_show_desc(str(entry.get("desc", "")))
	if _map_view != null:
		_map_view.set("seed", absi(hash(str(entry.get("key", "")))))
		_map_view.set("dim", false)
		_sketch_sig = ""


## Beschreibung der Karte: nur noch beim Darüberfahren (Tooltip + Hinweiszeile an Titel und Fakten)
func _show_desc(text: String) -> void:
	_set_hint(_map_facts, text)
	_set_hint(_map_title, text)


## PARTEIEN + GEFUEHL (E2) (2026-11-23): Seiten einer Karte als Text – „2 SIDES“, eine FFA-Karte „2–4 SIDES“
static func _sides_text(entry: Dictionary) -> String:
	var sides := clampi(int(entry.get("sides", 2)), 2, MAX_PLAYERS)
	if entry.get("ffa", false) == true and sides >= 3:
		return "2–%d SIDES" % sides
	return "2 SIDES"


## Versus 0.9 (E1) (2026-11-22): angezeigter Kartentitel (groß) – FREE ROAM heißt im Versus OPEN CITY
static func _shown_title(entry: Dictionary, mode: String) -> String:
	if mode == MODE_VERSUS and str(entry.get("kind", KIND_FREE)) == KIND_FREE:
		return TXT_OPEN_CITY
	var title := str(entry.get("title", "FREE ROAM")).strip_edges().to_upper()
	return title if title != "" else "FREE ROAM"


## Host: gewählte Zeile der Kartenwahl hervorheben
func _mark_map_row(entry: Dictionary) -> void:
	if _map_rows.is_empty():
		return
	var key := str(entry.get("key", ""))
	for k: String in _map_rows.keys():
		var button: HoloButton = _map_rows[k]
		var on := k == key
		if button.button_pressed != on:
			button.set_pressed_no_signal(on)
			button.queue_redraw()


## Kartenwahl geöffnet: die gewählte Zeile ins Bild rollen (nächstes Bild, nach dem Layout)
func _scroll_map_now() -> void:
	if _map_scroll == null or not is_instance_valid(_map_scroll):
		return
	var hit: Variant = _map_rows.get(str(_map().get("key", "")))
	if hit is Control and is_instance_valid(hit) and (hit as Control).is_inside_tree():
		_map_scroll.ensure_control_visible(hit as Control)


## OPTIONS (MorePanel): GEAR/AGENTS/CITY/FACTIONS und die Regelzeile nur bei VERSUS (Host Knöpfe, Mitspieler Text), POLICE CHECKS in beiden
## Modi (EIN REGELWERK (E-R)). RANKED/UNRANKED aus summary().ranked (die EINE Funktion MpTuning.ranked).
func _show_options(mode: String, summary: Dictionary) -> void:
	var opts := _options()
	var gear := str(opts.get("gear", GEAR_EQUAL))
	var team_size := TEAM_SIZE_FULL if str(opts.get("team_size", TEAM_SIZE_EQUAL)) == TEAM_SIZE_FULL else TEAM_SIZE_EQUAL
	var open_city := str(_map().get("kind", KIND_FREE)) == KIND_FREE
	var police_mode := _police_mode(mode)
	var police := Modes.police_checks(police_mode, str(opts.get("police_checks", "")))
	var text := "%s|%s|%s|%s|%s" % [mode, str(open_city), gear, police, team_size]
	var changed := text != _last_options
	_last_options = text
	var versus := mode == MODE_VERSUS
	if _more_vs_rows != null:
		_more_vs_rows.visible = versus
	if _more_rules_row != null:
		_more_rules_row.visible = versus
	if _more_gear_info != null:
		_more_gear_info.visible = not versus
	if changed:
		for g: String in _gear_opt_buttons.keys():
			(_gear_opt_buttons[g] as HoloButton).set_pressed_no_signal(g == gear)
			(_gear_opt_buttons[g] as HoloButton).queue_redraw()
		for t: String in _team_opt_buttons.keys():
			(_team_opt_buttons[t] as HoloButton).set_pressed_no_signal(t == team_size)
			(_team_opt_buttons[t] as HoloButton).queue_redraw()
		_show_police(police_mode, police)
	if not versus:
		return
	var rules_text := _versus_rules_text(open_city, int(summary.get("sides", 2)))   # lädt mp_tuning.gd (nur im Versus)
	var ranked := false
	if summary.has("ranked"):
		ranked = summary.get("ranked") == true
	elif _tuning != null:
		var has_cpu := false
		for seat: Variant in _seats(_players()):
			has_cpu = has_cpu or (seat is Dictionary and str((seat as Dictionary).get("kind", "")) == SEAT_CPU)
		ranked = _tuning.call("ranked", gear, open_city, team_size, has_cpu) == true
	Kit.retext(_versus_line, rules_text + " · " + (TXT_RANKED if ranked else TXT_UNRANKED))
	_versus_line.color = HoloStyle.COL_GREEN if ranked else HoloStyle.COL_GOLD
	if _options_value != null:
		Kit.retext(_options_value, "%s  ·  %s  ·  SET BY THE HOST" % [TXT_STANDARD_KIT if gear == GEAR_EQUAL else TXT_OWN_UNRANKED,
			TXT_TEAM_FULL if team_size == TEAM_SIZE_FULL else TXT_TEAM_EQUAL])


## EIN REGELWERK (E-R) (2026-11-23): Modus der Regeln für diese Lobby-Lage – VERSUS = ELIMINATION, CO-OP auf einer Mission = CAMPAIGN,
## sonst FREE_ROAM (wie Modes.of beim Start)
func _police_mode(mode: String) -> String:
	if mode == MODE_VERSUS:
		return Modes.ELIMINATION
	if _is_ons(_map()):
		return ONS_RULE   # ONSLAUGHT (2026-11-24): Zeile "onslaught" in modes.gd (Polizei fest, keine Wahl)
	return Modes.CAMPAIGN if _is_mission(_map()) else Modes.FREE_ROAM


## EIN REGELWERK (E-R) (2026-11-23): POLICE CHECKS zeigen – wählbar nur beim Host, wo der Modus es erlaubt (police_pick), sonst fest
func _show_police(police_mode: String, police: String) -> void:
	var pick := Modes.allows(police_mode, "police_pick")
	for key: String in _police_buttons.keys():
		var button: HoloButton = _police_buttons[key]
		button.visible = pick
		button.set_pressed_no_signal(key == police)
		button.queue_redraw()
	var word := _police_word(police)
	var fixed := ""
	if not pick:
		fixed = (TXT_POLICE_MISSION if police_mode == Modes.CAMPAIGN else TXT_POLICE_MODE) % word   # ONSLAUGHT (2026-11-24): auch „MODE“
	elif not _host:
		fixed = TXT_POLICE_HOST % word
	_police_value.visible = fixed != ""
	Kit.retext(_police_value, fixed)


static func _police_word(value: String) -> String:
	return value.replace("_", " ")


## Versus 0.9 (E1) (2026-11-22): „ELIMINATION · BEST OF 3 · 6:00“ (OPEN CITY 10:00) aus mp_tuning.gd; fehlt es: „ELIMINATION“.
## E2: ab 3 Seiten „FIRST TO <SERIES_WINS>“
func _versus_rules_text(open_city: bool, sides := 2) -> String:
	if _tuning_script() == null:
		return "ELIMINATION"
	var times: Variant = _tuning.call("elim_times_for", open_city, sides) if _has_static(_tuning, "elim_times_for") \
		else _tuning.call("elim_times", open_city)
	var consts := _tuning.get_script_constant_map()
	var best: Variant = consts.get("SERIES_BEST_OF", 3)
	if sides <= 2 and _has_static(_tuning, "series_max_games"):
		best = _tuning.call("series_max_games", 2)
	var seconds := int((times as Dictionary).get("time", 0)) if times is Dictionary else 0
	if sides >= 3:
		return "ELIMINATION · FIRST TO %d · %d:%02d" % [int(consts.get("SERIES_WINS", 2)), floori(seconds / 60.0), seconds % 60]
	return TXT_ELIM % [int(best), floori(seconds / 60.0), seconds % 60]


## PLAY AS (SeatPanel des eigenen Platzes): gezeigte Fraktion (bei einer Mission die der Mission) und gesperrt, wenn die Mission sie
## festlegt. Die Knöpfe gibt es nur, solange das eigene Panel gebaut ist
func _show_faction(shown: String, locked: bool) -> void:
	for key: String in _faction_buttons.keys():
		var button: Variant = _faction_buttons[key]
		if not (button is HoloButton) or not is_instance_valid(button):
			continue
		(button as HoloButton).set_pressed_no_signal(key == shown)
		(button as HoloButton).disabled = locked and key != shown
		(button as HoloButton).queue_redraw()
	if _faction_tip != null and is_instance_valid(_faction_tip):
		Kit.retext(_faction_tip, ("FACTION SET BY THE MISSION: " + PlayerFaction.display(shown).to_upper()) if locked
			else _faction_text(shown))


## READY des Mitspielers (Hauptknopf)
func _show_ready(on: bool) -> void:
	if _ready_button == null:
		return   # Host/VS PC: kein READY-Knopf (START setzt READY mit)
	_ready_button.text = "✓  READY" if on else "READY"
	if on:
		_ready_button.accent = HoloStyle.COL_GREEN
		_ready_button.text_color = HoloStyle.COL_GREEN
	else:
		_ready_button.accent = true
		_ready_button.text_color = Color(0, 0, 0, 0)
	var hint := ""
	if on:
		hint = "You are ready – the host starts the game."
	else:
		hint = "Pick your side and gear, then press READY."
	Kit.retext(_ready_hint, hint)
	_set_hint(_ready_button, hint)
	_ready_button.queue_redraw()


## START: beim Host Knopf + Grund, beim Mitspieler nur, worauf er wartet.
## PARTEIEN + GEFUEHL (E2) (2026-11-23): in VERSUS der Grund aus start_problem() (rot Platz/Team/Karte, gold beim Warten); VS PC: READY –
## START THE MATCH, sobald can_start. MENUE-MIX (2026-11-24): online fehlt dem Host nur sein eigenes READY → START ist frei (er setzt READY
## mit und startet in EINEM Klick)
func _show_start(players: Array, present: int) -> void:
	var own := _own_entry(players)
	var own_ready: bool = own.get("ready", false) == true
	var waiting := PackedStringArray()   # andere, die noch nicht bereit sind
	var map_issue := ""                  # erster Mitspieler ohne die Karte: "PLAYER 2: MAP FILE DIFFERS"
	for entry: Dictionary in players:
		var p := int(entry.get("player", 0))
		if p == _local or entry.get("left", false) == true or entry.has("bot"):
			continue
		if entry.get("ready", false) != true:
			waiting.append(str(p))
		var problem := _map_problem(entry)
		if problem != "" and map_issue == "":
			map_issue = "PLAYER %d: %s" % [p, problem]
	var text := ""
	var color := HoloStyle.COL_TEXT_DIM
	var starting := int(_net.get("state")) == ST_STARTING
	var versus := _net_mode() == MODE_VERSUS
	var problem_now := str(_ask("start_problem", [], _ask("versus_problem", [], ""))) if versus else ""
	var series_text := _series_text()
	if starting:
		text = "STARTING …"
		color = HoloStyle.COL_CYAN
	elif series_text != "":
		text = series_text
		color = HoloStyle.COL_CYAN
		if _start_button != null:
			_start_button.disabled = true
			_start_button.queue_redraw()
	elif _host and versus:
		var can_vs: bool = _ask("can_start", [], false) == true
		# MENUE-MIX (2026-11-24), Integration: start_problem nennt nur den ERSTEN Wartenden (P1 vor P2) – „nur das eigene READY fehlt“
		# erst, wenn alle anderen Menschen bereit sind und die Karte haben (Lauf h14: grün „EVERYONE IS READY“ bei P2 NOT READY)
		var own_only := not _is_local and not own_ready and problem_now == "WAITING FOR P%d TO GET READY" % _local \
			and waiting.is_empty() and map_issue == ""
		if can_vs or own_only:
			text = TXT_VS_PC_READY if _is_local else "EVERYONE IS READY – START THE GAME"
			color = HoloStyle.COL_GREEN
		elif not _is_local and problem_now == "WAITING FOR P%d TO GET READY" % _local and not waiting.is_empty():
			# MENUE-MIX (2026-11-24), Integration: das eigene READY setzt START mit – genannt werden die anderen
			text = "WAITING FOR %s TO GET READY" % _players_word(waiting)
			color = HoloStyle.COL_GOLD
		elif problem_now != "":
			text = problem_now
			color = _problem_color(problem_now)
		else:
			text = "WAITING …"
		if _start_button != null:
			_start_button.disabled = not (can_vs or own_only)
			_start_button.queue_redraw()
	elif _host:
		var can: bool = _ask("can_start", [], false) == true
		# ONSLAUGHT (2026-11-24), Vertrag 8: im Wellenmodus genügt EIN Spieler (solo, auch online ohne Mitspieler)
		var ons := _is_ons(_map())
		var need := 1 if ons else 2
		var own_only := not own_ready and present >= need and map_issue == "" and waiting.is_empty()
		var ons_problem := str(_ask("start_problem", [], "")) if ons else ""
		if own_only and ons and ons_problem != "" and ons_problem != "WAITING FOR P%d TO GET READY" % _local:
			own_only = false   # ONSLAUGHT: ein anderer Grund als das eigene READY (z. B. mehr Spieler, als die Karte Trupps hält)
		if can or own_only:
			text = TXT_ONS_READY if ons and (_is_local or present < 2) else "EVERYONE IS READY – START THE GAME"
			color = HoloStyle.COL_GREEN
		elif present < need:
			text = "WAITING FOR A SECOND PLAYER"
		elif map_issue != "":
			text = "WAITING FOR " + map_issue
			color = HoloStyle.COL_GOLD if map_issue.ends_with("CHECKING MAP") else HoloStyle.COL_RED
		elif not waiting.is_empty():
			text = "WAITING FOR %s TO GET READY" % _players_word(waiting)
		elif ons_problem != "":
			text = ons_problem   # z. B. „DROP YARD HOLDS UP TO 2 SQUADS“
			color = _problem_color(ons_problem)
		else:
			text = "WAITING …"
		if _start_button != null:
			_start_button.disabled = not (can or own_only)
			_start_button.queue_redraw()
	else:
		var problem := _map_problem(own) if not own.is_empty() else ""
		if problem == "MAP MISSING":
			text = "THIS MAP IS MISSING ON YOUR COMPUTER – ASK THE HOST TO PICK ANOTHER"
			color = HoloStyle.COL_RED
		elif problem == "MAP FILE DIFFERS":
			text = "YOUR MAP FILE DIFFERS FROM THE HOST'S – BOTH NEED THE SAME GAME BUILD"
			color = HoloStyle.COL_RED
		elif problem != "":
			text = "CHECKING THE MAP …"
		elif not own_ready:
			text = "PRESS READY WHEN YOU HAVE PICKED YOUR SIDE AND GEAR"
			color = HoloStyle.COL_TEXT
		elif versus and problem_now != "":
			text = problem_now   # E2: was der Host noch klären muss bzw. auf wen er wartet
			color = _problem_color(problem_now)
		elif not waiting.is_empty():
			text = "WAITING FOR %s TO GET READY" % _players_word(waiting)
		else:
			text = "EVERYONE IS READY – WAITING FOR THE HOST TO START"
			color = HoloStyle.COL_GREEN
	_start_reason.color = color
	Kit.retext(_start_reason, text)


## PARTEIEN + GEFUEHL (E2) (2026-11-23): Farbe eines Startgrunds – Warten gold, Platz/Team/Karte rot
static func _problem_color(problem: String) -> Color:
	return HoloStyle.COL_GOLD if problem.begins_with("WAITING") else HoloStyle.COL_RED


## Versus 0.9 (E1) (2026-11-22), A8/A9: Zeile während des Auto-STARTs der Serie (net_session.rematch_pending); sonst "".
## PARTEIEN + GEFUEHL (E2) (2026-11-23): Serie je Team; ab 3 Seiten „FIRST TO 2 · A 1 · B 0 · C 1“
func _series_text() -> String:
	if _net_mode() != MODE_VERSUS or _ask("rematch_pending", [], false) != true:
		return ""
	var s: Variant = _net.get("series")
	if not (s is Dictionary) or (s as Dictionary).is_empty():
		return ""
	var d: Dictionary = s
	var wins: Dictionary = d["wins"] if d.get("wins") is Dictionary else {}
	var sides := clampi(int(_summary_now.get("sides", 2)), 2, MAX_PLAYERS)
	var score := ""
	if sides > 2:
		var bits := PackedStringArray()
		for t in range(1, sides + 1):
			bits.append("%s %d" % [_team_letter(t), int(wins.get(str(t), 0))])
		score = "FIRST TO %d · %s" % [int(d.get("target", 2)), " · ".join(bits)]
	elif str(_summary_now.get("split", "1v1")) == "1v1":
		score = "SERIES %d – %d" % [int(wins.get("1", 0)), int(wins.get("2", 0))]
	else:
		score = "SERIES A %d – %d B" % [int(wins.get("1", 0)), int(wins.get("2", 0))]
	var next := int(d.get("game", 1)) + 1
	if next == 3 and sides <= 2:
		return TXT_GAME3_SIDE + " · " + score
	return "%s · GAME %d STARTS …" % [score, next]


## "PLAYER 2" / "PLAYERS 2 AND 3" / "PLAYERS 2, 3 AND 4" – der Host heißt dazu „(HOST)“
static func _players_word(numbers: PackedStringArray) -> String:
	var names := PackedStringArray()
	for n: String in numbers:
		names.append(n + (" (HOST)" if n == "1" else ""))
	if names.size() == 1:
		return "PLAYER " + names[0]
	var head := ", ".join(names.slice(0, names.size() - 1))
	return "PLAYERS %s AND %s" % [head, names[names.size() - 1]]


static func _team_text(team: int) -> String:
	return "TEAM " + str(TEAM_LETTERS[clampi(team - 1, 0, TEAM_LETTERS.size() - 1)])


static func _mode_word(mode: String) -> String:
	return "VERSUS" if mode == MODE_VERSUS else "CO-OP"


static func _faction_text(key: String) -> String:
	for item: Array in PlayerFaction.ITEMS:
		if str(item[0]) == key:
			return str(item[2])
	return ""


## Kennzeichen der Karte eines Spielers: "" = MAP OK; "CHECKING MAP" (noch keine Antwort), "MAP MISSING", "MAP FILE DIFFERS"
static func _map_problem(entry: Dictionary) -> String:
	if entry.is_empty() or entry.get("map_ok", false) == true:
		return ""
	var why := str(entry.get("map_why", "")).strip_edges()
	if why == "":
		return "CHECKING MAP"
	if why.begins_with("MAP MISSING"):
		return "MAP MISSING"
	return "MAP FILE DIFFERS"


## Netzadressen dieses Rechners (net_session.local_addresses: IPv4 ohne 127.*/169.254.*, 192.168.* zuerst)
static func _addresses() -> PackedStringArray:
	var found: Variant = null
	var script := _session_script()
	if script != null and _has_static(script, "local_addresses"):
		found = script.call("local_addresses")
	var out := PackedStringArray()
	if found is PackedStringArray or found is Array:
		for address: Variant in found:
			out.append(str(address))
	return out


## Meldungszeile für NOTICE_TIME Sekunden (nur die jüngste stellt sie zurück)
func _flash(text: String, color := HoloStyle.COL_CYAN) -> void:
	if _notice_line == null or not is_instance_valid(_notice_line):
		return
	_notice_ticket += 1
	_notice_line.color = color
	Kit.retext(_notice_line, text)
	if is_inside_tree():
		get_tree().create_timer(NOTICE_TIME).timeout.connect(_end_flash.bind(_notice_ticket))


func _end_flash(ticket: int) -> void:
	if ticket != _notice_ticket or _notice_line == null or not is_instance_valid(_notice_line):
		return
	_notice_line.text = ""


func focus_default() -> void:
	if _ready_button != null and is_instance_valid(_ready_button) and _ready_button.is_inside_tree():
		_ready_button.grab_focus()


# ==============================================================================
#  EBENEN (MENUE-MIX 2026-11-24): SeatPanel, TeamPanel, MorePanel, MapPicker
# ==============================================================================

## Klick auf eine Karte: SeatPanel dieses Platzes (nochmal = zu)
func _open_seat_panel(n: int) -> void:
	if _done:
		return
	if _panel_kind == "seat" and _panel_seat == n:
		_close_layers()
		return
	_close_layers()
	_panel_kind = "seat"
	_panel_seat = n
	_sp_key = ""
	_update_seat_panel()
	if _panel_kind == "seat":
		_seat_panel.visible = true
		_place_layers()   # sofort an die Karte (kein Bild oben links), im nächsten Bild mit fertigem Layout genau
		_queue_place()


## Werte des offenen SeatPanels setzen; neu gebaut nur, wenn sich sein Aufbau ändert; zu, wenn der Platz verschwindet
func _update_seat_panel() -> void:
	if _panel_kind != "seat":
		return
	var n := _panel_seat
	var seat := _seat_view(n)
	var kind := str(seat.get("kind", SEAT_CLOSED))
	var own := kind == SEAT_HUMAN and n == _local
	if seat.is_empty() or kind == SEAT_CLOSED or not (_host or own):
		_close_layers()
		return
	var versus := _net_mode() == MODE_VERSUS
	var ons := _is_ons(_map())   # ONSLAUGHT (2026-11-24): keine GearBox – das Kit bringt der Modus (OnsKitHint)
	var show_gear := own and not ons and (not versus or not _equal_gear())
	var key := "%d|%s|%s|%s|%s|%s|%d|%s|%s|%s" % [n, kind, str(own), str(_host), _net_mode(), str(show_gear), _map_sides(_map()),
		str(_is_mission(_map())), str(_is_opponent(n)), str(ons)]
	if key != _sp_key:
		_sp_key = key
		_fill_seat_panel(n, seat, show_gear)
	_sync_seat_panel(n, seat)


func _fill_seat_panel(n: int, seat: Dictionary, show_gear: bool) -> void:
	var box := _layer_box(_seat_panel)
	_clear_box(box)
	_sp_kind.clear()
	_sp_level.clear()
	_sp_team.clear()
	_sp_cpu_faction.clear()
	_sp_health.clear()
	_faction_buttons.clear()
	_faction_tip = null
	_sp_level_hint = null
	_sp_level_all = null
	var kind := str(seat.get("kind", SEAT_OPEN))
	var human := kind == SEAT_HUMAN
	var cpu := kind == SEAT_CPU
	var own := human and n == _local
	var versus := _net_mode() == MODE_VERSUS
	var host_versus := _host and versus
	# SLOT (online Host, Platz 2–4 ohne Menschen)
	if host_versus and not _is_local and n >= 2 and not human:
		var row := _panel_row(box, "SLOT")
		var group := ButtonGroup.new()
		for item: Array in [[SEAT_OPEN, "OPEN", "Wait for a player to join this slot."], [SEAT_CPU, "CPU", "A computer player."],
				[SEAT_CLOSED, "CLOSED", "Nobody plays this slot."]]:
			var k := str(item[0])
			var b := _toggle_button(str(item[1]), "Kind_%d_%s" % [n, k], 96.0, 34.0, group)
			b.pressed.connect(_choose_kind.bind(n, k))
			_hint(b, str(item[2]))
			row.add_child(b)
			_sp_kind[k] = b
		if _is_mission(_map()) and _sp_kind.has(SEAT_CPU):
			_lock_button(_sp_kind[SEAT_CPU] as HoloButton, true, "CPU SLOTS: VERSUS MAPS ONLY")
	# LEVEL (CPU)
	if host_versus and cpu:
		var row := _panel_row(box, "LEVEL")
		var group := ButtonGroup.new()
		for k: String in LEVEL_KEYS:
			var b := _level_button(n, k, group)
			row.add_child(b)
			_sp_level[k] = b
		var under := HBoxContainer.new()
		under.add_theme_constant_override("separation", 10)
		under.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var pad := MarginContainer.new()
		pad.add_theme_constant_override("margin_left", 94)
		pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(pad)
		pad.add_child(under)
		_sp_level_hint = Kit.clip_label("", 11, HoloStyle.COL_TEXT, "tracked")
		_sp_level_hint.name = "LevelHint_%d" % n
		_sp_level_hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		under.add_child(_sp_level_hint)
		if _is_opponent(n):
			_sp_level_all = HoloButton.new(TXT_LEVEL_ALL, 11)
			_sp_level_all.name = "LevelAll"
			_sp_level_all.toggle_mode = true
			_sp_level_all.focus_mode = Control.FOCUS_NONE
			_sp_level_all.custom_minimum_size = Vector2(_text_w(TXT_LEVEL_ALL, 11, "title") + 26.0, 28.0)
			_sp_level_all.button_pressed = _level_all
			_sp_level_all.pressed.connect(_choose_level_all.bind(n))
			_hint(_sp_level_all, "On: every level you pick here goes to all computer opponents.")
			under.add_child(_sp_level_all)
	# TEAM
	if host_versus:
		var row := _panel_row(box, "TEAM")
		var group := ButtonGroup.new()
		var sides := _map_sides(_map())
		for t in range(1, MAX_PLAYERS + 1):
			var letter := _team_letter(t)
			var b := _toggle_button(letter, "Team_%d_%s" % [n, letter], 52.0, 38.0, group)
			b.accent = _team_color(t)
			b.text_color = _team_color(t)
			b.pressed.connect(_choose_team.bind(n, t))
			row.add_child(b)
			_sp_team[t] = b
			_lock_button(b, t > sides, TXT_HOLDS_SIDES % [_shown_title(_map(), MODE_VERSUS), sides], "TEAM " + letter)
	# FACTION
	if cpu and _host:
		var row := _panel_row(box, "FACTION")
		var group := ButtonGroup.new()
		for item: Array in PlayerFaction.ITEMS:
			var k := str(item[0])
			var b := _crest_button("CpuFaction_%d_%s" % [n, k], k, str(item[1]), group)
			b.pressed.connect(_choose_cpu_faction.bind(n, k))
			_hint(b, str(item[2]))
			row.add_child(b)
			_sp_cpu_faction[k] = b
	elif own:
		var row := _panel_row(box, "PLAY AS")
		var group := ButtonGroup.new()
		for item: Array in PlayerFaction.ITEMS:
			var k := str(item[0])
			var b := _crest_button("Faction_" + k, k, str(item[1]), group)
			b.pressed.connect(_choose_faction.bind(k))
			_hint(b, str(item[2]))
			row.add_child(b)
			_faction_buttons[k] = b
		_faction_tip = _panel_text(box, "FactionHint", HoloStyle.COL_TEXT_DIM)
	elif human:
		var row := _panel_row(box, "FACTION")
		var faction := _shown_faction(_entry_of_player(_players_now, n))
		row.add_child(Kit.make_label(PlayerFaction.display(faction).to_upper() + "  ·  PICKED BY THE PLAYER", 12,
			PlayerFaction.color(faction), "tracked"))
	# HEALTH (Mensch und CPU gleich, W7)
	if host_versus and (cpu or human):
		var row := _panel_row(box, "HEALTH")   # MP-PRÜFUNG (2026-11-30): kein Herz-Symbol
		var group := ButtonGroup.new()
		for v: Variant in _hcp_values("HANDICAP_HEALTH", HCP_HEALTH):
			var health := int(v)
			var b := _toggle_button("%d %%" % health, "Hcp_%d_%d" % [n, health], 76.0, 34.0, group, health == 100)
			b.pressed.connect(_choose_health.bind(n, health))
			_hint(b, "Handicap – %d %% health. Shown to everyone%s." % [health, "" if health == 100 else ", unranked"])
			row.add_child(b)
			_sp_health[health] = b
	# ONSLAUGHT (2026-11-24), Vertrag 8: statt der GearBox ein Satz – jeder Agent startet mit dem Kit des Modus
	if own and _is_ons(_map()):
		var kit_hint := _panel_text(box, "OnsKitHint", HoloStyle.COL_GOLD)
		kit_hint.text = TXT_ONS_KIT
	# SQUAD GEAR (eigener Platz, nur CO-OP oder OWN GEAR) – die eine GearBox wandert hierher
	if show_gear and _gear_box != null:
		_gear_box.get_parent().remove_child(_gear_box)
		box.add_child(_gear_box)
		_gear_view = ""
		_wake.call_deferred(_gear_box)
	# Fuß
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 10)
	foot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(foot)
	if cpu and _host and n >= 2:
		var remove := HoloButton.new("✕  REMOVE CPU", 12)
		remove.name = "SeatRemove"
		remove.focus_mode = Control.FOCUS_NONE
		remove.accent = HoloStyle.COL_RED
		remove.text_color = HoloStyle.COL_RED
		remove.custom_minimum_size = Vector2(150.0, 30.0)
		remove.pressed.connect(_remove_seat.bind(n))
		_hint(remove, "Close this slot.")
		foot.add_child(remove)
	foot.add_child(Kit.spacer(false))
	var at_once := Kit.make_label(TXT_AT_ONCE, 11, HoloStyle.COL_TEXT_DIM, "tracked")
	at_once.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	foot.add_child(at_once)


## Werte des SeatPanels (gewählte Knöpfe, Kopf, Stufentext)
func _sync_seat_panel(n: int, seat: Dictionary) -> void:
	var kind := str(seat.get("kind", SEAT_OPEN))
	var team := clampi(int(seat.get("team", 1)), 1, MAX_PLAYERS)
	var who := ""
	match kind:
		SEAT_CPU:
			who = str(seat.get("name", CPU_WORD)).strip_edges()
		SEAT_HUMAN:
			var e := _entry_of_player(_players_now, n)
			who = "YOU" if n == _local else str(e.get("name", seat.get("name", "PLAYER %d" % n))).strip_edges()
		_:
			who = "OPEN SLOT"
	var versus := _net_mode() == MODE_VERSUS
	_layer_title(_seat_panel, "P%d  ·  %s%s" % [n, who, ("  ·  TEAM " + _team_letter(team)) if versus else ""],
		_team_color(team) if versus else HoloStyle.COL_WHITE)
	_press_in(_sp_kind, kind)
	var level := _seat_level_key(seat)
	_press_in(_sp_level, level)
	if _sp_level_hint != null and is_instance_valid(_sp_level_hint):
		Kit.retext(_sp_level_hint, _level_text(level))
	if _sp_level_all != null and is_instance_valid(_sp_level_all) and _sp_level_all.button_pressed != _level_all:
		_sp_level_all.set_pressed_no_signal(_level_all)
		_sp_level_all.queue_redraw()
	_press_in(_sp_team, team)
	_press_in(_sp_cpu_faction, PlayerFaction.sanitize(seat.get("faction", PlayerFaction.DEFAULT)))
	_press_in(_sp_health, _seat_health(seat))


## In einer Knopfgruppe (Wert -> HoloButton) genau den Knopf value drücken (ohne Signal)
static func _press_in(buttons: Dictionary, value: Variant) -> void:
	for k: Variant in buttons.keys():
		var b: Variant = buttons[k]
		if not (b is HoloButton) or not is_instance_valid(b):
			continue
		var on: bool = k == value
		if (b as HoloButton).button_pressed != on:
			(b as HoloButton).set_pressed_no_signal(on)
			(b as HoloButton).queue_redraw()


## Stufenknopf Level_<n>_<key>: Balken + Wort (IMPOSSIBLE+ mit „HP 125 %“)
func _level_button(n: int, key: String, group: ButtonGroup) -> HoloButton:
	var b := HoloButton.new("", 11)
	b.name = "Level_%d_%s" % [n, key.replace("+", "_plus")]
	b.toggle_mode = true
	b.button_group = group
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(84.0, 52.0)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 1)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_anchor(col, Control.PRESET_FULL_RECT, 3.0, 3.0, -3.0, -3.0)
	b.add_child(col)
	var bars: Control = Art.LevelBars.new()
	bars.set("filled", _level_fill(key))
	bars.set("plus", false)
	bars.set("color", HoloStyle.COL_LILAC_PALE)
	bars.custom_minimum_size = Vector2(56.0, 13.0)
	bars.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.add_child(bars)
	var word := Kit.make_label(_level_word(key), 11, HoloStyle.COL_WHITE, "body")
	word.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(word)
	if key == LEVEL_PLUS:
		var heart := Kit.make_label("HP 125 %", 11, HoloStyle.COL_GOLD, "body")   # MP-PRÜFUNG (2026-11-30): HUD-Cyberstil
		heart.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		col.add_child(heart)
	b.pressed.connect(_choose_level.bind(n, key))
	var about := _level_text(key)
	_hint(b, _level_word(key) + ("  –  " + about if about != "" else ""))
	return b


## Fraktionsknopf mit Wappen (Faction_<key> bzw. CpuFaction_<n>_<key>)
func _crest_button(node_name: String, faction: String, text: String, group: ButtonGroup) -> HoloButton:
	var b := HoloButton.new("", 12)
	b.name = node_name
	b.toggle_mode = true
	b.button_group = group
	b.focus_mode = Control.FOCUS_NONE
	b.accent = PlayerFaction.color(faction)
	b.custom_minimum_size = Vector2(124.0, 56.0)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 2)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_anchor(col, Control.PRESET_FULL_RECT, 3.0, 3.0, -3.0, -3.0)
	b.add_child(col)
	var crest: Control = Art.Crest.new()
	crest.set("faction", faction)
	crest.custom_minimum_size = Vector2(24.0, 24.0)
	crest.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.add_child(crest)
	var label := Kit.make_label(text.to_upper(), 12, PlayerFaction.color(faction), "tracked")
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(label)
	return b


## Klick auf ein Teamband: TeamPanel (EXTRA AGENTS) – nur Host in VERSUS
func _open_team_panel(team: int) -> void:
	if _done or not _host or _net_mode() != MODE_VERSUS:
		return
	if _panel_kind == "team" and _panel_team == team:
		_close_layers()
		return
	_close_layers()
	_panel_kind = "team"
	_panel_team = team
	_tp_key = ""
	_update_team_panel()
	if _panel_kind == "team":
		_team_panel.visible = true
		_place_layers()
		_queue_place()


func _update_team_panel() -> void:
	if _panel_kind != "team":
		return
	var team := _panel_team
	var count := 0
	for s: Variant in _seats_now:
		if s is Dictionary and str((s as Dictionary).get("kind", "")) != SEAT_CLOSED and \
				clampi(int((s as Dictionary).get("team", 1)), 1, MAX_PLAYERS) == team:
			count += 1
	if count == 0 or _net_mode() != MODE_VERSUS:
		_close_layers()
		return
	var room := _team_room(count)
	var values := _hcp_values("HANDICAP_AGENTS", HCP_AGENTS)
	var key := "%d|%d|%s" % [team, room, str(values)]
	if key != _tp_key:
		_tp_key = key
		_fill_team_panel(team, room, values)
	_press_in(_tp_buttons, int(_ask("team_handicap", [team], 0)))


## Platz für Zusatzagenten eines Teams aus n Plätzen (≤ HANDICAP_SEAT_MAX Agenten je Platz – dieselbe Rechnung wie net_session._lineup)
func _team_room(n: int) -> int:
	var opts := _options()
	if str(opts.get("team_size", TEAM_SIZE_EQUAL)) == TEAM_SIZE_FULL:
		return maxi(0, n * _seat_max() - n * 4)
	var sides := int(_summary_now.get("sides", 2))
	var per_team := 4 if sides < 3 else _team_agents(opts, sides)
	return maxi(0, n * _seat_max() - maxi(per_team, n))


func _seat_max() -> int:
	var t := _tuning_script()
	if t != null:
		var v: Variant = t.get_script_constant_map().get("HANDICAP_SEAT_MAX")
		if typeof(v) in [TYPE_INT, TYPE_FLOAT]:
			return int(v)
	return SEAT_AGENTS_MAX


func _fill_team_panel(team: int, room: int, values: Array) -> void:
	var box := _layer_box(_team_panel)
	_clear_box(box)
	_tp_buttons.clear()
	var letter := _team_letter(team)
	_layer_title(_team_panel, "TEAM %s  ·  EXTRA AGENTS" % letter, _team_color(team))
	var row := _panel_row(box, "AGENTS")
	var group := ButtonGroup.new()
	for v: Variant in values:
		var k := int(v)
		var b := _toggle_button("+%d" % k, "HcpTeam_%s_%d" % [letter, k], 102.0, 44.0, group, k == 0, TXT_NEEDS_SLOTS)
		b.pressed.connect(_choose_team_hcp.bind(team, k))
		row.add_child(b)
		_tp_buttons[k] = b
		_lock_button(b, k > room, "TEAM %s HANDICAP NEEDS 2 SLOTS" % letter,
			"TEAM %s +%d AGENTS%s" % [letter, k, "" if k == 0 else " – SPREAD OVER ITS SLOTS · UNRANKED"])
	box.add_child(Kit.body_label("EXTRA AGENTS FOR TEAM %s – SPREAD OVER ITS SLOTS, AT MOST %d AGENTS PER SLOT. UNRANKED." % [letter,
		_seat_max()], 11, HoloStyle.COL_TEXT_DIM))


func _toggle_more() -> void:
	if _panel_kind == "more":
		_close_layers()
	else:
		_open_more()


func _open_more() -> void:
	if _done:
		return
	if _panel_kind == "more":
		return
	_close_layers()
	_panel_kind = "more"
	_more_panel.visible = true
	_place_layers()
	_queue_place()


func _toggle_map_picker() -> void:
	if _done or not _host or _map_picker == null:
		return
	if _panel_kind == "map":
		_close_layers()
		return
	_close_layers()
	_panel_kind = "map"
	_map_picker.visible = true
	_place_layers()
	_queue_place()
	if is_inside_tree() and not get_tree().process_frame.is_connected(_scroll_map_now):
		get_tree().process_frame.connect(_scroll_map_now, CONNECT_ONE_SHOT)


func _on_map_row(key: String) -> void:
	_choose_map(key)
	_close_layers()


func _on_layer_close() -> void:
	HoloSounds.play(HoloSounds.CANCEL)
	_close_layers()


func _close_layers() -> void:
	for p: Variant in [_seat_panel, _team_panel, _more_panel, _map_picker]:
		if p is Control and is_instance_valid(p):
			(p as Control).visible = false
	_panel_kind = ""
	_panel_seat = 0
	_panel_team = 0


## Offene Ebene oder null
func _open_layer() -> Control:
	match _panel_kind:
		"seat":
			return _seat_panel
		"team":
			return _team_panel
		"more":
			return _more_panel
		"map":
			return _map_picker
	return null


## Nach jedem _refresh: offene Ebene nachführen (Werte; Aufbau nur bei Änderung)
func _update_layers() -> void:
	match _panel_kind:
		"seat":
			_update_seat_panel()
		"team":
			_update_team_panel()
	if _panel_kind != "":
		_queue_place()


## Nach einer abgewiesenen Wahl: gedrückte Knöpfe wieder wie die Sitzung
func _sync_layers() -> void:
	if _panel_kind == "seat":
		_sync_seat_panel(_panel_seat, _seat_view(_panel_seat))
	elif _panel_kind == "team":
		_press_in(_tp_buttons, int(_ask("team_handicap", [_panel_team], 0)))


## Ebenen (nochmal) im nächsten Bild setzen – dann stehen die Container und die Mindestgrößen des neuen Inhalts
func _queue_place() -> void:
	if _place_pending or not is_inside_tree():
		return
	_place_pending = true
	get_tree().process_frame.connect(_on_place_frame, CONNECT_ONE_SHOT)


func _on_place_frame() -> void:
	_place_pending = false
	_place_layers()


## Lage der offenen Ebene: SeatPanel/TeamPanel links neben der rechten Spalte auf Höhe der Karte bzw. des Bands, MorePanel über der
## rechten Spalte (vom Fuß aufsteigend), MapPicker über der Kartentafel – immer auf den Körper geklemmt (rollt, wenn er nicht reicht)
func _place_layers() -> void:
	if not is_inside_tree() or _panel_kind == "":
		return
	var body := _local_rect(_body)
	var right := _local_rect(_right_scroll)
	match _panel_kind:
		"seat":
			var card: Variant = _card_nodes.get(_panel_seat)
			var mid := right.get_center().y
			if card is Control and is_instance_valid(card) and (card as Control).is_inside_tree():
				mid = _local_rect(card as Control).get_center().y
			var w := minf(SEAT_PANEL_W, maxf(320.0, right.position.x - body.position.x - 12.0))
			_fit_layer(_seat_panel, right.position.x - 12.0 - w, w, mid, body)
		"team":
			var head: Variant = _team_heads.get(_panel_team)
			var mid := right.get_center().y
			if head is Control and is_instance_valid(head) and (head as Control).is_inside_tree():
				mid = _local_rect(head as Control).get_center().y
			_fit_layer(_team_panel, right.position.x - 12.0 - TEAM_PANEL_W, TEAM_PANEL_W, mid, body)
		"more":
			var want := minf(_layer_want_h(_more_panel), body.size.y)
			_fit_layer(_more_panel, right.position.x, right.size.x, body.end.y - want * 0.5, body)
		"map":
			var panel := _body.find_child("MapPanel", true, false) as Control
			var rect := _local_rect(panel) if panel != null else body
			_more_size(_map_picker, rect)


func _fit_layer(panel: PanelContainer, x: float, w: float, mid_y: float, body: Rect2) -> void:
	if panel == null:
		return
	var least := panel.get_combined_minimum_size()
	w = maxf(w, least.x)
	var h := clampf(_layer_want_h(panel), least.y, maxf(body.size.y, least.y))
	var y := clampf(mid_y - h * 0.5, body.position.y, maxf(body.position.y, body.end.y - h))
	x = clampf(x, body.position.x, maxf(body.position.x, body.end.x - w))
	panel.position = Vector2(x, y)
	panel.size = Vector2(w, h)


func _more_size(panel: PanelContainer, rect: Rect2) -> void:
	if panel == null:
		return
	panel.position = rect.position
	panel.size = rect.size


## Gewünschte Höhe einer Ebene: Kopf + ganzer Inhalt + Ränder
func _layer_want_h(panel: Control) -> float:
	var head := _layer_part(panel, &"layer_head") as Control
	var box := _layer_part(panel, &"layer_box") as Control
	var h := LAYER_PAD * 2.0 + 10.0
	if head != null:
		h += head.get_combined_minimum_size().y
	if box != null:
		h += box.get_combined_minimum_size().y
	return h


## Rechteck eines Knotens in Seitenkoordinaten
func _local_rect(c: Control) -> Rect2:
	if c == null or not is_instance_valid(c):
		return Rect2(Vector2.ZERO, size)
	return Rect2(c.global_position - global_position, c.size)


## Esc schließt zuerst die offene Ebene (sonst geht es wie bisher an das Menü – zurück)
func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo or key.keycode != KEY_ESCAPE or _panel_kind == "":
		return
	get_viewport().set_input_as_handled()
	HoloSounds.play(HoloSounds.CANCEL)
	_close_layers()


## EnterHint: die Enter-Zeile öffnen wie mit Enter (chat_line.open_line, sonst Hinweis)
func _on_enter_hint() -> void:
	if _done:
		return
	var chat: Variant = _chat_ref.get_ref() if _chat_ref != null else null
	if (chat == null or not is_instance_valid(chat)) and is_inside_tree():
		chat = ChatLine.ensure(get_tree())
	if chat is Node and is_instance_valid(chat) and (chat as Node).has_method("open_line"):
		(chat as Node).call("open_line")
	else:
		_flash("PRESS ENTER", HoloStyle.COL_CYAN)


## Adresse in die Zwischenablage (Form „ip:port“ – JOIN GAME nimmt sie so)
func _copy_address(text: String) -> void:
	if text == "":
		return
	DisplayServer.clipboard_set(text)
	HoloSounds.play(HoloSounds.HIGHLIGHT)
	_flash(TXT_COPIED % text, HoloStyle.COL_CYAN)


## Freihalte-Flächen der Seite für die Enter-Zeile (Leinwand-Rechtecke): Fuß, rechte Spalte, offene Ebene – die ungedockte Zeile (mit
## Platte) steht damit links über dem Fuß über der Kartenskizze
func keep_out() -> Array:
	var out: Array = []
	for c: Variant in [_footer, _right_scroll, _open_layer()]:
		if c == null or not is_instance_valid(c) or not (c as Control).is_visible_in_tree():
			continue
		var control := c as Control
		var r: Rect2 = control.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, control.size)
		if r.has_area():
			out.append(r)
	return out


# ==============================================================================
#  AUSRÜSTUNG (Multiplayer Stufe 4, 2026-11-18) – dieselbe Zusammenstellung wie das Briefing
# ==============================================================================

## Neue Karte: Ausrüstung neu zusammenstellen, Wahl MISSION/OWN (gemerkt bzw. Vorgabe), an die Sitzung
func _rebuild_gear(entry: Dictionary) -> void:
	_gear_tag = _tag_of(entry)
	_ctx = _gear_context(entry)
	var saved: Variant = _last_choice.get(_gear_tag)
	if saved is Array and (saved as Array).size() == 4:
		_own_choice = (saved as Array).duplicate()
	else:
		var own := bool(_ctx.get("default_own", false))
		_own_choice = [own, own, own, own]
	_gear_view = ""
	_send_gear.call_deferred()
	_send_wallet.call_deferred()   # auch beim ersten Zeigen; danach je Kartenwechsel (HQ-Zustand der neuen Karte)


## Ausrüstung der Karte wie briefing_screen._init_loadouts (ohne Entwurf): je Platz die Vorgabe der Mission ("mission"; leer =
## alles wie im freien Spiel) und die EIGENE ("own": mitgebrachtes Kit in einer Kampagnenmission, sonst die gemerkte Liste aus
## dem Profil, gestutzt auf Besitz ∩ Angebot und das Raster der Brust-Stufe, sonst die Vorgabe, soweit besessen), dazu das
## Missionsgerät beim ersten passenden Agenten. choose = false (feste Waffenkammer): kein OWN; ein mitgebrachtes Kit gilt dann
## trotzdem (verdient ist verdient).
func _gear_context(entry: Dictionary) -> Dictionary:
	var ctx := {"ok": false, "choose": false, "mission": [[], [], [], []], "own": [[], [], [], []],
		"free": [false, false, false, false], "hand": ["", "", "", ""], "carried": [false, false, false, false],
		"belt": [{}, {}, {}, {}], "default_own": false}
	var path := str(entry.get("path", ""))
	if path == "" or not FileAccess.file_exists(path):
		return ctx
	var data := MissionData.load_file(path)
	if data.is_empty():
		return ctx
	var arm := BriefingData.armoury(data)
	var defaults: Array = arm.get("defaults", []) if arm.get("defaults") is Array else []
	var free: Array = arm.get("free", []) if arm.get("free") is Array else []
	var choose := bool(arm.get("choose", true))
	var profile := Profiles.active()
	var use_profile := not profile.is_empty()
	var owned := {}
	if use_profile and profile.get("owned") is Array:
		for id: Variant in (profile["owned"] as Array):
			owned[str(id)] = true
	var own_arm := arm
	if use_profile:
		own_arm = arm.duplicate()
		var offered: Array = []
		for item: Variant in (arm.get("weapons", []) as Array if arm.get("weapons") is Array else []):
			if item is Dictionary and owned.has(str((item as Dictionary).get("id", ""))):
				offered.append(item)
		own_arm["weapons"] = offered
	var campaign := PlayerFaction.sanitize_campaign(data.get("campaign", MissionData.CAMPAIGN_NONE))
	var grids: Array = []
	var any_carry := false
	for i in 4:
		var defs: Array = (defaults[i] as Array).duplicate() if i < defaults.size() and defaults[i] is Array else []
		var is_free := i < free.size() and bool(free[i])
		var grid := Inventory.grid_for(Profiles.mod_level(profile, i, "chest")) if use_profile else Inventory.grid_for(0)
		grids.append(grid)
		var kit := {}
		if use_profile and campaign != "":
			var carry := BriefingData.carry_kit(Profiles.carry(profile, i), grid)
			if not (carry.get("ids", []) as Array).is_empty():
				kit = carry
		var own: Array = []
		if not kit.is_empty():
			own = (kit["ids"] as Array).duplicate()
			ctx["belt"][i] = kit.get("belt", {}) if kit.get("belt") is Dictionary else {}
			ctx["carried"][i] = true
			any_carry = true
		else:
			own = defs.duplicate()
			if is_free:
				own = [own[0]] if not own.is_empty() else []
			if use_profile:
				own = own.filter(func(value: Variant) -> bool: return owned.has(str(value)))
			var saved: Array = Profiles.loadout(profile, i) if use_profile else []
			var cleaned := BriefingData.clean_loadout(saved, own_arm, grid)
			if not cleaned.is_empty():
				own = cleaned
		ctx["mission"][i] = [] if is_free else defs
		if not choose and not kit.is_empty():
			ctx["mission"][i] = own.duplicate()
		ctx["own"][i] = own
		ctx["free"][i] = is_free
		ctx["hand"][i] = str(defs[0]) if not defs.is_empty() else ""
	# Missionsgerät (Persuadertron …): trägt es keiner der vier in der eigenen Ausrüstung, dem ersten passenden dazulegen
	var gear := BriefingData.mission_gear(data)
	if choose and gear != "":
		var carried := false
		for i in 4:
			var ids: Array = ctx["own"][i]
			if ids.is_empty():
				ids = BriefingData.free_kit(i, grids[i]) if bool(ctx["free"][i]) else ctx["mission"][i]
			if BriefingData.carries_gear(gear, ids):
				carried = true
				break
		if not carried:
			var cap := int(arm.get("max", MissionData.ARMOURY_MAX))
			for i in 4:
				var list: Array = ctx["own"][i]
				if list.is_empty():
					continue
				var count := 0
				for value: Variant in list:
					if not Weapons.is_item(str(value)):
						count += 1
				if count >= cap or not Inventory.fits_all(list + [gear], grids[i]):
					continue
				list.append(gear)
				break
	ctx["ok"] = true
	ctx["choose"] = choose
	ctx["default_own"] = choose and any_carry
	return ctx


## Was Platz i gerade mitnimmt (wie briefing_screen._result_loadout). Bei VERSUS mit EQUAL GEAR immer die Vorgabe
func _result_list(i: int) -> Array:
	if not bool(_ctx.get("ok", false)):
		return []
	var own: Array = (_ctx["own"] as Array)[i]
	var carried := bool((_ctx["carried"] as Array)[i])
	var use_own := false
	if not _equal_gear():
		if bool(_ctx.get("choose", false)):
			use_own = bool(_own_choice[i]) and not own.is_empty()
		else:
			use_own = carried
	if not use_own:
		return ((_ctx["mission"] as Array)[i] as Array).duplicate()
	var ids: Array = own.duplicate()
	if carried:
		var belt: Dictionary = (_ctx["belt"] as Array)[i]
		for id: Variant in belt.keys():
			if ids.has(str(id)):
				ids.append(BriefingData.charges_token(str(id), int(belt[id])))
	return ids


## Ausrüstungszeilen zeigen (nur bei Änderung von Karte, Modus, Option oder Wahl)
func _show_gear() -> void:
	var equal := _equal_gear()
	var editable := bool(_ctx.get("ok", false)) and bool(_ctx.get("choose", false)) and not equal
	var view := "%s|%s|%s|%s|%s" % [_gear_tag, str(equal), str(editable), str(_own_choice), _net_mode()]
	if view == _gear_view:
		return
	_gear_view = view
	for row: Variant in _gear_rows:
		if row is Control and is_instance_valid(row):
			(row as Control).visible = not equal
	for i in 4:
		var pair: Array = _gear_buttons[i]
		var mission: HoloButton = pair[0]
		var own_button: HoloButton = pair[1]
		var own_list: Array = (_ctx["own"] as Array)[i] if bool(_ctx.get("ok", false)) else []
		var own_on := bool(_own_choice[i]) and editable and not own_list.is_empty()
		mission.set_pressed_no_signal(not own_on)
		own_button.set_pressed_no_signal(own_on)
		mission.disabled = not editable
		own_button.disabled = not editable or own_list.is_empty()
		own_button.tooltip_text = "You own none of the weapons this map allows." if own_list.is_empty() \
			else "Your own weapons: " + _names_of(own_list, i)
		mission.tooltip_text = "The map's kit: " + _names_of((_ctx["mission"] as Array)[i] if bool(_ctx.get("ok", false)) else [], i)
		mission.queue_redraw()
		own_button.queue_redraw()
		var label: HoloLabel = _gear_names[i]
		var text := _names_of(_result_list(i), i)
		if equal:
			text = "STANDARD KIT"   # Versus 0.9 (E1): EQUAL = Kit STANDARD für jeden Agenten (net_session.start_game)
		Kit.retext(label, text)
		label.tooltip_text = text
		label.color = HoloStyle.COL_GOLD if own_on else HoloStyle.COL_WHITE
	var hint := ""
	if equal:
		hint = TXT_EQUAL + " – " + TXT_STANDARD_KIT + " for everyone, no mods."
	elif _net_mode() == MODE_VERSUS and bool(_ctx.get("ok", false)):
		hint = TXT_OWN_UNRANKED + ": your weapons and mods; devices not in this mode's armoury stay home."
	elif not bool(_ctx.get("ok", false)):
		hint = "This map has no squad setup – everyone starts as the map says."
	elif not bool(_ctx.get("choose", false)):
		hint = "This mission issues a fixed loadout. Your agents bring their mods."
	else:
		var carried := false
		for i in 4:
			carried = carried or bool((_ctx["carried"] as Array)[i])
		hint = "MISSION: the map's kit. OWN: your weapons" + (" – incl. kit carried over" if carried else "") + \
			". Your agents bring their mods."
	Kit.retext(_gear_hint, hint)


## "MINIGUN · MEDIKIT" (Marken fallen weg); leer: "UZI + FULL ARSENAL" (Platz wie im freien Spiel) bzw. "EMPTY HANDS"
func _names_of(ids: Array, i: int) -> String:
	if ids.is_empty():
		if bool(_ctx.get("ok", false)) and bool((_ctx["free"] as Array)[i]):
			var hand := str((_ctx["hand"] as Array)[i])
			return (Weapons.short_name(hand).to_upper() + " + " if hand != "" else "") + BriefingData.FULL_ARSENAL
		return "EMPTY HANDS"
	var names := PackedStringArray()
	for value: Variant in ids:
		var id := str(value)
		if id.begins_with(CHARGES_TAG) or not Weapons.has(id):
			continue
		names.append(Weapons.short_name(id).to_upper())
	return " · ".join(names) if not names.is_empty() else "EMPTY HANDS"


## Vier Listen an die Sitzung (aufgeschoben aus _refresh: die Sitzung meldet sofort lobby_changed zurück)
func _send_gear() -> void:
	if _done or _net == null or not is_instance_valid(_net) or not bool(_ctx.get("ok", false)):
		return
	var lists: Array = []
	for i in 4:
		lists.append(_result_list(i))
	_ask("set_gear", [lists])


func _equal_gear() -> bool:
	return _net_mode() == MODE_VERSUS and str(_options().get("gear", GEAR_EQUAL)) == GEAR_EQUAL


# ==============================================================================
#  BEDIENUNG
# ==============================================================================

func _choose_faction(key: String) -> void:
	if _done or _is_mission(_map()):
		return
	key = PlayerFaction.sanitize(key)
	Profiles.set_setting(FACTION_SETTING, key)
	if key != _faction:
		_faction = key
		_show_faction(key, false)
		# PARTEIEN + GEFUEHL (E2) (2026-11-23): der eigene Fraktionswechsel löscht READY nicht mehr
	_ask("set_faction", [key])


func _choose_mode(key: String) -> void:
	if _done or not _host:
		return
	key = MODE_VERSUS if key == MODE_VERSUS else MODE_COOP
	# Versus 0.9 (E1) (2026-11-22): CO-OP geht auf einer Versus-Karte nicht; VERSUS auf einer Koop-Mission wählt die Sitzung selbst
	# TYCHO DUEL (sonst FREE ROAM = OPEN CITY)
	if key == MODE_COOP and not _map_modes(_map()).has(MODE_COOP):
		HoloSounds.play(HoloSounds.WEAPON_SELL)
		_flash(TXT_COOP_ONLY, HoloStyle.COL_GOLD)
		_refresh()
		return
	Profiles.set_setting(MODE_SETTING, key)
	if key == _net_mode():
		return
	var before := str(_map().get("key", ""))
	_ask("set_mode", [key])
	if str(_map().get("key", "")) != before:
		_flash("MODE: %s – MAP: %s – EVERYONE PRESSES READY AGAIN" % [_mode_word(key), _shown_title(_map(), key)],
			HoloStyle.COL_GOLD)
	else:
		_flash("MODE: %s" % _mode_word(key), HoloStyle.COL_GOLD)   # PARTEIEN + GEFUEHL (E2): READY bleibt (2.6)


## Host: Karte wählen (gemerkt als mp_map)
func _choose_map(key: String) -> void:
	if _done or not _host:
		return
	var entry := _entry_of(key)
	if entry.is_empty():
		return
	if not _is_local:
		Profiles.set_setting(MAP_SETTING, key)   # E2: VS PC merkt sich keine Karte des Mehrspieler-Hosts
	if key == str(_map().get("key", "")):
		_refresh()
		return
	var was := _net_mode()
	_ask("set_map", [entry])
	var title := _shown_title(entry, _net_mode())
	if _is_ons(entry):
		# ONSLAUGHT (2026-11-24): die Karte bringt den Modus mit
		_flash("MAP: %s – %s%s" % [title, TXT_ONSLAUGHT, "" if _is_local else ", EVERYONE PRESSES READY AGAIN"], HoloStyle.COL_GOLD)
	elif _is_local:
		_flash("MAP: %s" % title, HoloStyle.COL_GOLD)   # E2: VS PC – kein READY (ONSLAUGHT (2026-11-24): vor den Modusmeldungen)
	elif was == MODE_VERSUS and not _map_modes(entry).has(MODE_VERSUS):
		_flash("MAP: %s – CO-OP ONLY, EVERYONE PRESSES READY AGAIN" % title, HoloStyle.COL_GOLD)
	elif was != MODE_VERSUS and str(entry.get("kind", "")) == KIND_MP:
		_flash("MAP: %s – VERSUS · %s, EVERYONE PRESSES READY AGAIN" % [title, _sides_text(entry)], HoloStyle.COL_GOLD)
	else:
		_flash("MAP: %s – EVERYONE PRESSES READY AGAIN" % title, HoloStyle.COL_GOLD)


## EIN REGELWERK (E-R) (2026-11-23): Host wählt POLICE CHECKS (nur CO-OP auf einer freien Karte)
func _choose_police(key: String) -> void:
	if _done or not _host:
		return
	if key == Modes.police_checks(_police_mode(_net_mode()), str(_options().get("police_checks", ""))):
		return
	_ask("set_option", ["police_checks", key])
	_flash("POLICE CHECKS: %s" % _police_word(key), HoloStyle.COL_GOLD)   # PARTEIEN + GEFUEHL (E2): READY bleibt (2.6)


func _choose_gear_option(key: String) -> void:
	if _done or not _host:
		return
	if key == str(_options().get("gear", GEAR_EQUAL)):
		return
	_ask("set_option", ["gear", key])
	_flash(TXT_STANDARD_KIT if key == GEAR_EQUAL else TXT_OWN_UNRANKED, HoloStyle.COL_GOLD)


## MISSION/OWN eines Agenten
func _choose_gear(slot: int, own: bool) -> void:
	if _done or slot < 0 or slot >= 4:
		return
	if _equal_gear() or not bool(_ctx.get("choose", false)):
		_gear_view = ""
		_show_gear()
		return
	if bool(_own_choice[slot]) == own:
		return
	_own_choice[slot] = own
	_last_choice[_gear_tag] = _own_choice.duplicate()
	_show_gear()
	_send_gear()


func _on_ready_toggled(on: bool) -> void:
	if _done:
		return
	HoloSounds.play(HoloSounds.MAP_LOCK if on else HoloSounds.CANCEL)
	_show_ready(on)
	_ask("set_ready", [on])


## START. MENUE-MIX (2026-11-24): online setzt der Host dabei sein READY (set_ready(true)) – EIN Klick statt READY + START
func _on_start_pressed() -> void:
	if _done or not _host:
		return
	if not _is_local:
		var own := _own_entry(_players())
		if not own.is_empty() and own.get("ready", false) != true:
			_ask("set_ready", [true])
	if _ask("can_start", [], false) != true:
		HoloSounds.play(HoloSounds.WEAPON_SELL)
		_refresh()
		_flash("CANNOT START YET – " + _start_reason.text, HoloStyle.COL_RED)
		return
	_start_button.disabled = true
	if _ask("start_game", [], false) != true:
		HoloSounds.play(HoloSounds.WEAPON_SELL)
		_flash("COULD NOT START – TRY AGAIN", HoloStyle.COL_RED)
		_refresh()
	# Erfolg: start_received kommt von der Sitzung (auch beim Host) → _on_start_received


func _on_leave_pressed() -> void:
	if _done:
		return
	_finish_back()


func _finish_back() -> void:
	if _done:
		return
	_done = true
	back.emit()


## Das Menü geht zurück (LEAVE oder Esc): Sitzung sauber verlassen – außer sie hat sich schon selbst beendet (dann steht
## ihr Grund in last_notice und darf nicht überschrieben werden)
func before_back() -> void:
	_done = true
	if _ended or _left:
		return
	_left = true
	var net := _session()
	if net != null and net.has_method("leave"):
		net.call("leave", "")


## Host, erste Lobby einer Sitzung: die zuletzt gewählte Karte (mp_map) wieder wählen, wenn sie in der Liste steht
func _restore_map() -> void:
	var saved := str(Profiles.get_setting(MAP_SETTING, "")).strip_edges()
	if saved == "" or saved == str(_map().get("key", "")):
		return
	var entry := _entry_of(saved)
	if not entry.is_empty():
		_ask("set_map", [entry])


## Eigene Wallet an die Sitzung (Profiles.wallet_of, dynamisch – fehlt sie, bleibt es bei der Kartenvorgabe ohne Mods). Mit zweiter
## Angabe (keys) nur die HQ-Zustände der gewählten Karte – nach jedem Kartenwechsel neu.
func _send_wallet() -> void:
	if _done or _net == null or not is_instance_valid(_net):
		return
	var script: Script = Profiles
	var args := _static_args(script, "wallet_of")
	if args < 1:
		push_warning("Lobby: Profiles.wallet_of fehlt – keine Wallet an die Sitzung")
		return
	var w: Variant = null
	if args >= 2:
		w = script.call("wallet_of", Profiles.active(), [str(_map().get("key", ""))])
	else:
		w = script.call("wallet_of", Profiles.active())
	if w is Dictionary and not (w as Dictionary).is_empty():
		_ask("set_wallet", [w])


# ==============================================================================
#  SIGNALE DER SITZUNG
# ==============================================================================

func _on_lobby_changed() -> void:
	if not _done:
		_refresh()


func _on_notice(text: String) -> void:
	if _done:
		return
	HoloSounds.play(HoloSounds.CANCEL if text.contains("LEFT") else HoloSounds.MAP_HIGHLIGHT)
	_flash(text, HoloStyle.COL_GOLD if text.contains("LEFT") else HoloStyle.COL_CYAN)


func _on_start_received() -> void:
	if _done:
		return
	_done = true
	_close_layers()
	_start_reason.color = HoloStyle.COL_CYAN
	Kit.retext(_start_reason, "STARTING …")
	start_game.emit()


## Nur Mitspieler: Host weg oder Verbindung verloren – Grund für die Seite MULTIPLAYER hinterlegen, dann zurück
func _on_session_ended(reason: String) -> void:
	_ended = true
	var script := _session_script()
	if script != null:
		script.set("last_notice", reason if reason != "" else "CONNECTION LOST")
	if not _done:
		HoloSounds.play(HoloSounds.WEAPON_SELL)
		_finish_back()


## Sitzung ist ohne session_ended ins IDLE gefallen (verlassen von anderswo): ebenfalls zurück
func _on_state_changed(state: int) -> void:
	if state == ST_IDLE and not _done:
		_ended = true
		_finish_back()


func _exit_tree() -> void:
	# Nur die Signale lösen – getrennt wird ausschließlich in before_back (siehe Kopf)
	if _net == null or not is_instance_valid(_net):
		return
	for pair: Array in [["lobby_changed", _on_lobby_changed], ["notice", _on_notice], ["start_received", _on_start_received],
			["session_ended", _on_session_ended], ["state_changed", _on_state_changed]]:
		if _net.has_signal(str(pair[0])) and _net.is_connected(str(pair[0]), pair[1]):
			_net.disconnect(str(pair[0]), pair[1])


# ==============================================================================
#  ZUGRIFF AUF DIE SITZUNG
# ==============================================================================

static func _session_script() -> Script:
	if not ResourceLoader.exists(NET_SESSION_PATH):
		return null
	var script: Variant = load(NET_SESSION_PATH)
	if script is Script and (script as Script).can_instantiate():
		return script
	return null


static func _has_static(script: Script, method: String) -> bool:
	return _static_args(script, method) >= 0


## Anzahl der Angaben einer Skriptfunktion (Methodenliste); -1 = fehlt
static func _static_args(script: Script, method: String) -> int:
	if script == null:
		return -1
	for info: Dictionary in script.get_script_method_list():
		if str(info.get("name", "")) == method:
			var args: Variant = info.get("args", [])
			return (args as Array).size() if args is Array else 0
	return -1


## Karten für den Host (net_maps.gd per load); fehlt das Skript: leer (die Sitzung bleibt bei FREE ROAM)
static func _list_maps() -> Array:
	if not ResourceLoader.exists(NET_MAPS_PATH):
		return []
	var script: Variant = load(NET_MAPS_PATH)
	if not (script is Script) or not _has_static(script as Script, "list_for_host"):
		return []
	var found: Variant = (script as Script).call("list_for_host", Profiles.active())
	var out: Array = []
	if found is Array:
		for e: Variant in (found as Array):
			if e is Dictionary:
				out.append(e)
	return out


func _session() -> Node:
	if not is_inside_tree():
		return null
	var node := get_tree().root.get_node_or_null(NET_NODE)
	if node == null or node.is_queued_for_deletion():
		return null
	return node


## Methode der Sitzung aufrufen; fehlt die Sitzung oder die Methode: fallback
func _ask(method: String, args: Array = [], fallback: Variant = null) -> Variant:
	if _net == null or not is_instance_valid(_net) or _net.is_queued_for_deletion() or not _net.has_method(method):
		return fallback
	return _net.callv(method, args)


func _players() -> Array:
	var list: Variant = _net.get("players") if _net != null and is_instance_valid(_net) else null
	var out: Array = []
	if list is Array:
		for entry: Variant in list:
			if entry is Dictionary:
				out.append(entry)
	return out


func _own_entry(players: Array) -> Dictionary:
	for entry: Dictionary in players:
		if int(entry.get("player", 0)) == _local:
			return entry
	return {}


func _net_mode() -> String:
	var mode: Variant = _net.get("mode") if _net != null and is_instance_valid(_net) else MODE_COOP
	return MODE_VERSUS if str(mode) == MODE_VERSUS else MODE_COOP


## Gewählte Karte der Sitzung (net.map) oder {}
func _map() -> Dictionary:
	var m: Variant = _net.get("map") if _net != null and is_instance_valid(_net) else null
	return m if m is Dictionary else {}


func _options() -> Dictionary:
	var o: Variant = _net.get("options") if _net != null and is_instance_valid(_net) else null
	return o if o is Dictionary else {}


## Eintrag der Kartenliste (Host) zu einem Schlüssel oder {}
func _entry_of(key: String) -> Dictionary:
	for value: Variant in _map_entries:
		if value is Dictionary and str((value as Dictionary).get("key", "")) == key:
			return value
	return {}


static func _is_mission(entry: Dictionary) -> bool:
	return str(entry.get("kind", "")) == KIND_MISSION


static func _map_modes(entry: Dictionary) -> Array:
	var m: Variant = entry.get("modes", [MODE_COOP, MODE_VERSUS])
	return m if m is Array else [MODE_COOP]


static func _tag_of(entry: Dictionary) -> String:
	return "%s|%s|%s" % [str(entry.get("key", "")), str(entry.get("sum", "")), str(entry.get("path", ""))]


## Fraktion, die ein Spieler in dieser Karte spielt: bei einer Mission die der Mission, sonst die gewählte
func _shown_faction(entry: Dictionary) -> String:
	var m := _map()
	if _is_mission(m) and str(m.get("faction", "")) != "":
		return PlayerFaction.sanitize(m.get("faction", PlayerFaction.DEFAULT))
	return PlayerFaction.sanitize(entry.get("faction", PlayerFaction.DEFAULT))


## Text der Stufe (MpTuning.level_text, per load) – "" ohne Stufe oder ohne mp_tuning
func _level_text(level: String) -> String:
	if level == "":
		return ""
	var t := _tuning_script()
	if t == null or not _has_static(t, "level_text"):
		return ""
	return str(t.call("level_text", level))


# ==============================================================================
#  E4a (2026-11-23): MORE, HANDICAP JE PLATZ, IMPOSSIBLE+, ANFORDERUNGEN – nur Lobby-Bedienung und Anzeige; die Sitzung rechnet
#  (set_option, set_team_handicap, set_handicap, city_choices, summary); Menschen- und CPU-Plätze bekommen dieselben Knöpfe (W7).
# ==============================================================================

## MORE (MorePanel, beide Rollen, jedes _refresh): Host Knöpfe nach den Optionen der Sitzung, Mitspieler die Werte als Text; dazu
## Anforderung der Karte und die Zeilen der Zusammenfassung (Seitenregel der Stadt, HANDICAP + eigener PAY-Faktor)
func _show_more(versus: bool, summary: Dictionary) -> void:
	if not versus:
		return
	var opts := _options()
	var got_choices: Variant = _ask("city_choices", [], ["full"])
	var choices: Array = got_choices if got_choices is Array else ["full"]
	var pick := str(opts.get(OPT_CITY, ""))
	if not choices.has(pick):
		pick = str(choices[choices.size() - 1]) if not choices.is_empty() else "full"
	var aligned := str(opts.get(OPT_FACTIONS, "")) == FACTIONS_ALIGNED
	var sides := int(summary.get("sides", 2))
	var per_team := _team_agents(opts, sides)
	var team_hcp: Dictionary = opts.get(OPT_TEAM_HCP) if opts.get(OPT_TEAM_HCP) is Dictionary else {}
	var present := {}
	for seat: Variant in _seats_now:
		if seat is Dictionary and str((seat as Dictionary).get("kind", "")) in [SEAT_HUMAN, SEAT_CPU]:
			present[int((seat as Dictionary).get("team", 1))] = true
	if _host:
		for key: String in _city_opt_buttons.keys():
			var button: HoloButton = _city_opt_buttons[key]
			button.set_pressed_no_signal(key == pick)
			_lock_button(button, not choices.has(key), "%s – %s" % [TXT_MAP_LIMIT, "THIS MAP ALLOWS: " + " · ".join(PackedStringArray(
				choices)).to_upper()], _city_tip(key))
		for key: String in _factions_opt_buttons.keys():
			var button: HoloButton = _factions_opt_buttons[key]
			button.set_pressed_no_signal((key == FACTIONS_ALIGNED) == aligned)
			button.queue_redraw()
		if _agents_row != null:
			_agents_row.visible = sides >= 3
		for n: Variant in _agents_opt_buttons.keys():
			var button: HoloButton = _agents_opt_buttons[n]
			button.set_pressed_no_signal(int(n) == per_team)
			button.queue_redraw()
	elif _more_value != null:
		var bits := PackedStringArray(["CITY " + pick.to_upper(), "FACTIONS " + ("ALIGNED" if aligned else "NEUTRAL")])
		if sides >= 3:
			bits.append("AGENTS %d" % per_team)
		for t: Variant in range(1, MAX_PLAYERS + 1):
			var k := int(team_hcp.get(str(int(t)), 0))
			if k > 0 and present.has(int(t)):
				bits.append("TEAM %s +%d" % [_team_letter(int(t)), k])
		Kit.retext(_more_value, "  ·  ".join(bits) + "  ·  SET BY THE HOST")
	# Anforderung der Karte (5.3): SANCTUM ISLAND „… NEEDS FACTIONS: NEUTRAL“ – rot, solange ALIGNED gewählt ist
	var req: Variant = _map().get("requires", [])
	var needs := req is Array and (req as Array).has(REQ_NEUTRAL)
	if _requires_line != null:
		_requires_line.visible = needs
		if needs:
			_requires_line.color = HoloStyle.COL_RED if aligned else HoloStyle.COL_TEXT_DIM
			Kit.retext(_requires_line, _needs_text())
	# Seitenregel der Stadt (TXT_CITY_CALM_4), HANDICAP-Zeile und eigener PAY-Faktor aus summary()
	var notes := PackedStringArray()
	var city_line := str(summary.get("city_line", ""))
	if city_line != "" and not city_line.begins_with("CITY:"):
		notes.append(city_line)
	var hcp_line := str(summary.get("handicap_line", ""))
	var pay_line := str(summary.get("pay_line", ""))
	if hcp_line != "":
		notes.append(hcp_line + ("  ·  " + pay_line if pay_line != "" else ""))
	elif pay_line != "":
		notes.append(pay_line)
	if _more_note != null:
		_more_note.visible = not notes.is_empty()
		Kit.retext(_more_note, "\n".join(notes))


static func _city_tip(key: String) -> String:
	for item: Array in CITY_ITEMS:
		if str(item[0]) == key:
			return str(item[2])
	return ""


## Text der Anforderung „<KARTE> NEEDS FACTIONS: NEUTRAL“ (MpTuning.TXT_NEEDS_NEUTRAL, sonst derselbe Text)
func _needs_text() -> String:
	var t := _tuning_script()
	var fmt := "%s NEEDS FACTIONS: NEUTRAL"
	if t != null:
		var c: Variant = t.get_script_constant_map().get("TXT_NEEDS_NEUTRAL")
		if c is String:
			fmt = c
	return fmt % _shown_title(_map(), MODE_VERSUS)


## Agenten je Team ab 3 Seiten wie die Sitzung: options.agents (4/3/2), sonst MpTuning.FFA_AGENTS je Seitenzahl (3 → 4, 4 → 3)
func _team_agents(opts: Dictionary, sides: int) -> int:
	var pick: Variant = opts.get(OPT_AGENTS)
	if typeof(pick) in [TYPE_INT, TYPE_FLOAT] and AGENT_ITEMS.has(int(pick)):
		return int(pick)
	return _ffa_default(sides)


## Gesundheit eines Platzes in % aus der Platzsicht (seats[i].handicap.health; ohne Angabe 100)
static func _seat_health(seat: Dictionary) -> int:
	var hv: Variant = seat.get("handicap")
	if hv is Dictionary:
		var h: Variant = (hv as Dictionary).get("health", 100)
		return int(h) if typeof(h) in [TYPE_INT, TYPE_FLOAT] else 100
	return 100


## „IMPOSSIBLE+“ eines CPU-Platzes (nur abgeleitet: Stufe impossible, 125 %, keine Zusatzagenten – MpTuning.is_plus)
func _seat_plus(seat: Dictionary) -> bool:
	if str(seat.get("kind", "")) != SEAT_CPU:
		return false
	var hv: Variant = seat.get("handicap")
	var agents := int((hv as Dictionary).get("agents", 0)) if hv is Dictionary else 0
	var level := str(seat.get("level", ""))
	var health := _seat_health(seat)
	var t := _tuning_script()
	if t != null and _has_static(t, "is_plus"):
		return t.call("is_plus", level, health, agents) == true
	return level == "impossible" and health == 125 and agents == 0


## „TEAM B +2 · TEAM C +1“ – HANDICAP je Team aus den Optionen ("" ohne)
static func _team_hcp_text(opts: Dictionary) -> String:
	var hcp: Variant = opts.get(OPT_TEAM_HCP)
	if not (hcp is Dictionary):
		return ""
	var bits := PackedStringArray()
	for t in range(1, MAX_PLAYERS + 1):
		var k: Variant = (hcp as Dictionary).get(str(t), 0)
		if typeof(k) in [TYPE_INT, TYPE_FLOAT] and int(k) > 0:
			bits.append("TEAM %s +%d" % [_team_letter(t), int(k)])
	return " · ".join(bits)


## Host: CITY wählen (nur Stufen bis zur Kartenvorgabe – die Sitzung prüft es auch)
func _choose_city(key: String) -> void:
	if _done or not _host:
		return
	var got: Variant = _ask("city_choices", [], [])
	if not (got is Array) or not (got as Array).has(key):
		_refresh()
		return
	_ask("set_option", [OPT_CITY, key])
	_flash("CITY: " + key.to_upper(), HoloStyle.COL_GOLD)


## Host: FACTIONS (NEUTRAL / ALIGNED – UNRANKED)
func _choose_factions(key: String) -> void:
	if _done or not _host:
		return
	_ask("set_option", [OPT_FACTIONS, key])
	_flash("FACTIONS: ALIGNED – UNRANKED" if key == FACTIONS_ALIGNED else "FACTIONS: NEUTRAL", HoloStyle.COL_GOLD)


## Host: AGENTS je Team ab 3 Seiten
func _choose_agents(count: int) -> void:
	if _done or not _host:
		return
	_ask("set_option", [OPT_AGENTS, count])
	_flash("FREE FOR ALL · %d AGENTS PER SIDE" % count, HoloStyle.COL_GOLD)


## Host: HANDICAP AGENTS einer Seite reihum 0 → +1 → +2 → +4 → 0 (Rechtsklick rückwärts)
func _cycle_team_hcp(team: int, back: bool) -> void:
	if _done or not _host:
		return
	var values := _hcp_values("HANDICAP_AGENTS", HCP_AGENTS)
	var now: Variant = _ask("team_handicap", [team], 0)
	var i := values.find(int(now) if typeof(now) in [TYPE_INT, TYPE_FLOAT] else 0)
	var next := int(values[posmod(i + (-1 if back else 1), values.size())])
	_ask("set_team_handicap", [team, next])
	_flash("TEAM %s HANDICAP +%d AGENTS – UNRANKED" % [_team_letter(team), next] if next > 0 else
		"TEAM %s HANDICAP OFF" % _team_letter(team), HoloStyle.COL_GOLD)


## Host: Gesundheit eines Platzes reihum 75 → 100 → 125 → 150 → 75 (Rechtsklick rückwärts)
func _cycle_health(n: int, health: int, back: bool) -> void:
	if _done or not _host:
		return
	var values := _hcp_values("HANDICAP_HEALTH", HCP_HEALTH)
	var i := values.find(health)
	if i < 0:
		i = values.find(100)
	var next := int(values[posmod(i + (-1 if back else 1), values.size())])
	_ask("set_handicap", [n, next])
	_flash("P%d HANDICAP %d %% HEALTH%s" % [n, next, "" if next == 100 else " – UNRANKED"], HoloStyle.COL_GOLD)


## Werteliste aus mp_tuning.gd (Konstante key) oder der Spiegel
func _hcp_values(key: String, fallback: Array) -> Array:
	var t := _tuning_script()
	if t != null:
		var got: Variant = t.get_script_constant_map().get(key)
		if got is Array and not (got as Array).is_empty():
			return got
	return fallback


# ==============================================================================
#  ONSLAUGHT (2026-11-24): WELLENMODUS IN DER LOBBY (Vertrag scratchpad onslaught/VERTRAG.md 1, 8) – nur Anzeige; die Regeln bringt die
#  Karte (Eintrag "rule": "onslaught"), START baut die Sitzung (Kit, Haltung, Saat)
# ==============================================================================

## Ist der Karteneintrag eine Onslaught-Karte (net_maps "rule": "onslaught")?
static func _is_ons(entry: Dictionary) -> bool:
	return str(entry.get("rule", "")) == ONS_RULE


## Skizzendaten des Eintrags (Kopie) für lobby_art MapSketch.ons – {} ohne Daten
static func _ons_sketch(entry: Dictionary) -> Dictionary:
	var got: Variant = entry.get("ons")
	return (got as Dictionary).duplicate(true) if got is Dictionary else {}


## Die Regelkarte (Vertrag 1): fünf Zeilen (Tooltip) bzw. eine Zeile (Hinweiszeile im Fuß)
static func _ons_card(lines: bool) -> String:
	var parts := PackedStringArray()
	for line: String in ONS_RULE_CARD:
		parts.append(line)
	return "\n".join(parts) if lines else "  ".join(parts)


## Plätze der Karte (players_max, 1..4)
static func _ons_players_max(entry: Dictionary) -> int:
	var most: Variant = entry.get("players_max", MAX_PLAYERS)
	return clampi(int(most), 1, MAX_PLAYERS) if typeof(most) in [TYPE_INT, TYPE_FLOAT] else MAX_PLAYERS


## „1–4 PLAYERS“ bzw. „SOLO“ (Karte für einen Spieler)
static func _ons_players_text(entry: Dictionary) -> String:
	var most := _ons_players_max(entry)
	return "SOLO" if most <= 1 else "1–%d PLAYERS" % most


## Zeilenmarke der Kartenwahl: „ONSLAUGHT · 1–4 PLAYERS“
static func _ons_tag(entry: Dictionary) -> String:
	return "%s · %s" % [TXT_ONSLAUGHT, _ons_players_text(entry)]


## Platte unter den Spielerkarten: EVERY AGENT: LONG RANGE RIFLE + MEDIKIT (statt der GearBox; Regelkarte beim Darüberfahren)
func _ons_kit_line() -> Control:
	var plate := PanelContainer.new()
	plate.name = "OnsKitLine"
	plate.mouse_filter = Control.MOUSE_FILTER_PASS
	var style := _flat(Color(COL_CARD_BG, 0.55), Color(HoloStyle.COL_GOLD, 0.45), 1, 0)
	style.content_margin_left = 12.0
	style.content_margin_right = 10.0
	style.content_margin_top = 7.0
	style.content_margin_bottom = 7.0
	plate.add_theme_stylebox_override("panel", style)
	plate.add_child(Kit.clip_label(TXT_ONS_KIT, 12, HoloStyle.COL_GOLD, "tracked"))
	_hint(plate, _ons_card(false))
	plate.tooltip_text = _ons_card(true)
	return plate
