extends Control
## briefing_screen.gd – DAS BRIEFING VOR DEM EINSATZ (Nutzerwunsch 2026-10-05: „Bevor eine Mission startet, ist ein
## Briefing nötig. Dort stehen die Missionsziele und so weiter … Ansonsten nimmt das Briefing, was die Mission schon
## vorgibt“). Kopf mit Deckname, Absender, Ort, Zeit und Bedrohung; Reiter OVERVIEW · INTEL · TARGETS · EQUIP; rechts
## immer die Lagekarte (briefing_map.gd); unten BACK und ACCEPT MISSION.
##
## HOLO-PROJEKTOR (Nutzerwunsch 2026-10-05: „das Menü ist grafisch wie ein PROJEKTOR aufgebaut“): Alles Sichtbare sind
## Holo-Rahmen aus scripts/ui/holo/ – Kopf, Reiter, Inhalt, Karte und Knöpfe bauen sich gestaffelt mit Lichtstrahlen
## aus dem Projektor auf, die Schrift tippt ein. Steht der Bildschirm in einer Bühne (options.stage oder eine HoloStage
## über ihm – das Hauptmenü), kommen Strahlen, Hintergrund, Uhr und Umgebungston von DORT; allein (Vorschau im Editor,
## älteres Menü) legt er sich eine eigene Bühne unter. Ein Reiterwechsel baut die Kästen des neuen Reiters neu auf
## (schneller als die großen Rahmen – wer zwischen Reitern springt, soll nicht warten). Jede Taste oder ein Klick
## während des Aufbaus zeigt sofort alles – erst die nächste Taste zählt (Enter schickt nie versehentlich los).
##
## Alles Gezeigte kommt aus BriefingData.summary(data) – dieselbe Ableitung, die der Editor als AUTO SUMMARY zeigt.
## Der Bildschirm hängt NICHT am Editor: Das Hauptmenü blendet ihn als Seite ein, der Editor legt ihn als Vorschau über
## seine Oberfläche (mission_editor.preview_briefing). Beide hören nur auf accepted / back.
##
## WAFFENWAHL (Nutzerwunsch: „Kann ich auch die Waffen wählen, die ich für jeden Agenten will?“ und „Ich kann die
## Vorgaben der Mission übernehmen oder sie mit meinen eigenen Waffen überschreiben“): Der Reiter EQUIP hat oben einen
## Schalter MISSION LOADOUT / OWN LOADOUT. accepted(loadout) trägt das Ergebnis: vier Listen von Waffen-Kennungen – eine
## LEERE Liste heißt wie in der Mission "alles wie im freien Spiel" (siehe _result_loadout).
## MIT PROFIL (Nutzerwünsche „Das Spiel merkt sich je Nutzer meine erworbenen Waffen“, „Mit Geld kauft man Waffen“):
## OWN LOADOUT wählt nur aus dem, was der Nutzer BESITZT (profile.owned ∩ Angebot der Mission), startet bei der
## Ausrüstung seiner Agenten im Profil (profile.agents[i].loadout) und schreibt sie beim Annehmen dorthin zurück.
## Die persönliche Auswahl zeigt nur vorhandene Ausrüstung. MISSION LOADOUT geht immer –
## die Mission stellt ihre Ausrüstung, auch was man nicht besitzt. Ohne Profil (und in der Editor-Vorschau: kein
## Einfluss des Profils) gilt wie bisher user://loadout.cfg.
## MITGEBRACHTES KIT (Nutzer 2026-10-12: „Wenn eine Mission erfolgreich abgeschlossen wurde, werden … die erbeuteten Waffen
## ins Menü übernommen, so dass man das nächste Level der Kampagne damit startet“): Im Briefing einer KAMPAGNENmission startet
## jeder Agent mit Profil-Kit (agents[slot].carry, nach dem letzten Sieg geschrieben) mit genau diesem Kit – der Bildschirm
## öffnet dafür in OWN LOADOUT, die Karte trägt „CARRIED OVER“ und „FROM <Mission>“. Das Kit ist NICHT an Angebot und max der
## Waffenkammer gebunden (verdient ist verdient), nur an das Raster des Agenten (BriefingData.carry_kit); bearbeiten lässt es
## sich wie jede eigene Ausrüstung, wenn die Waffenkammer Wahl erlaubt. Bei fester Waffenkammer (choose = false) tragen die
## Agenten mit Kit es trotzdem, die übrigen die Vorgabe. Ladungen am Gürtel reisen als Marke in der Ausrüstungsliste mit
## (BriefingData.charges_token, _result_loadout). Einzelmissionen: unverändert, das Kit zählt dort nicht.
## LOHN (Nutzerwunsch „Strafgeld … wird vom Lohn abgezogen“): OVERVIEW zeigt den Vertrag – Lohn (beim Wiederholen der
## Anteil), Belohnungswaffen des ersten Siegs und die Strafsätze für Schaden an Zivilisten.
##
## HOLOGRAMME (Nutzerwünsche 2026-10-05: „im Menü wenn ich auf der Tactical Map auf Punkte drücke, wird mir das
## 3D-Modell als Hologramm drehend langsam angezeigt“ und „das kannst du direkt in der TARGET-Tab bei den Cams
## anzeigen“): Im CAM-Rahmen jeder Akte kreist das Ding selbst als Hologramm (scripts/ui/holo/holo_cam.gd, Modelle aus
## holo_models.gd – Vorrat je Briefing, beim Verlassen freigegeben). Eine Akte des Autors MIT Bild behält ihr Bild.
## Ein Klick auf einen Marker der Lagekarte springt in TARGETS: Hat das Ding eine Akte, rollt sie ins Bild und blinkt
## auf; sonst (andere Feinde, Agenten, Zonen ohne Ziel, Marker des Autors) steht oben eine SCAN-Karte im selben Stil mit
## den Fakten des Spiels und dem Hologramm – immer nur eine, der nächste Klick ersetzt sie. Blendet der Autor TARGETS
## aus, hält der Klick das Ding nur auf der Karte fest.
##
## Bedienung: Tab/Umschalt+Tab oder ←/→ wechseln den Reiter, Enter nimmt an, Esc geht zurück. Der Haupttext läuft als
## Schreibmaschine ein; ein Klick oder eine Taste zeigt ihn sofort ganz.
## Ton: brief.music läuft als Schleife, solange der Bildschirm steht (die Umgebungsschleife der Bühne schweigt so
## lange); brief.voice spricht den Haupttext einmal beim Öffnen (die Musik tritt dabei zurück). Beim Öffnen der
## Brief-Ton (mail.wav, bei einer nie gespielten Mission danach die Ansage „new mail“ – im Menü spielt den das Menü),
## Ziele und Akten mit den Kartentönen. ACCEPT spielt NICHT initiating_drone_connection.wav: Der Verbindungsschirm (intro_screen.gd) ruft genau
## diese Datei gleich danach selbst – doppelt gesprochen klänge es kaputt. Beim Verlassen des Baums wird alles
## angehalten und losgelassen.
##
## MENÜ-PRÜFUNG 2026-11-16 (Nutzer: „Blocker + mittlere“ beheben):
## - MISSIONSGERÄT: Verlangen Ziele/Regeln einen Persuadertron (BriefingData.mission_gear) und trägt ihn keiner der eigenen
##   Ausrüstung, legt das Briefing ihn dem ersten Agenten dazu, bei dem er passt („MISSION GEAR ADDED – …“). Fehlt er trotzdem
##   (kein Platz, wieder herausgenommen), warnen Fußzeile und OVERVIEW; ACCEPT bleibt möglich (_add_mission_gear).
## - Hinweiszeile: JEDES Stück, das mangels Platz liegen bleibt („NO ROOM – … LEFT BEHIND“), nicht nur nicht angebotene.
## - Der Klick, der den Aufbau überspringt, löst weder ACCEPT noch BACK aus (_skip_click_ms).
## - ENTWURF: Die eigene Auswahl überlebt BACK (_drafts, nie ins Profil).
## - Ton: Musik und Brief-Ton erst, wenn der Vorhang oben ist, der Sprecher erst, wenn die Seite steht; "new" spricht wie
##   "auto" nie über einen Sprecher (_poll_audio, _play_open_sound).
##
## options (alle freiwillig): accept_text, back_text, editor (Vorschau im Editor – kein Profil), stage (die HoloStage,
## in der er steht), faction / campaign (Zusammenhang aus dem Menü; sonst die der Mission), path oder key (Mission –
## „schon gewonnen“, Wiederholungslohn, neue Mission), delay (Sekunden, bevor der Aufbau beginnt), mail ("auto" |
## "mail" | "new" | "none": Ton beim Öffnen – siehe _play_open_sound).

signal accepted(loadout: Array)
signal back

const EditorTheme = preload("res://scripts/editor/editor_theme.gd")
const Chrome = preload("res://scripts/ui/sw_chrome.gd")
const BriefingData = preload("res://scripts/mission/briefing_data.gd")
const BriefingMap = preload("res://scripts/ui/briefing_map.gd")
const MissionData = preload("res://scripts/mission/mission_data.gd")
const Profiles = preload("res://scripts/mission/profiles.gd")
const Shop = preload("res://scripts/data/shop.gd")
const PlayerFaction = preload("res://scripts/data/player_faction.gd")
const TextureLoader = preload("res://scripts/util/texture_loader.gd")
const AudioLoader = preload("res://scripts/audio/audio_loader.gd")
const Weapons = preload("res://scripts/data/weapons.gd")
## Inventar-Raster der Agenten (Nutzer 2026-10-12: „wie Diablo 2“) – die Waffenkammer prüft, ob eine Waffe noch hineinpasst
const Inventory = preload("res://scripts/data/inventory.gd")
const Names = preload("res://scripts/data/names.gd")
const Config = preload("res://scripts/config.gd")
const Levels = preload("res://scripts/world/levels.gd")   # Ebenen-Namen (Keller BASEMENT n)
const HoloStage = preload("res://scripts/ui/holo/holo_stage.gd")
const HoloBox = preload("res://scripts/ui/holo/holo_box.gd")
const HoloButton = preload("res://scripts/ui/holo/holo_button.gd")
const HoloLabel = preload("res://scripts/ui/holo/holo_label.gd")
const HoloSounds = preload("res://scripts/ui/holo/holo_sounds.gd")
const HoloStyle = preload("res://scripts/ui/holo/holo_style.gd")
const HoloCam = preload("res://scripts/ui/holo/holo_cam.gd")
const HoloModels = preload("res://scripts/ui/holo/holo_models.gd")
const TransitionCurtain = preload("res://scripts/ui/transition_curtain.gd")   # Ton erst, wenn der Vorhang oben ist
## Bausteinkiste der Menüseiten: credits_text (alle Seiten schreiben Guthaben gleich – "6,000 CR") und scroll_fade
## (Reiterseiten laufen unten weich aus, solange darunter noch Inhalt kommt)
const Kit = preload("res://scripts/ui/campaign_screen.gd")

## Eigene Ausrüstung über Missionen hinweg OHNE Profil: Abschnitt [loadout], Schlüssel agents = vier Listen von Kennungen
const LOADOUT_CFG := "user://loadout.cfg"
const LOADOUT_SECTION := "loadout"
const LOADOUT_KEY := "agents"

const TYPE_RATE := 400.0          # Zeichen je Sekunde der Schreibmaschine (Haupttext)
const BODY_RATE := 240.0          # längere Texte (INTEL-Seiten, Akten): schneller als die 60 der Beschriftungen
const MARGIN := 14.0
## Oben Platz für Uhr und Datum der Bühne (zwei kleine Holo-Kästen oben links, wie im Original)
const MARGIN_TOP := 46.0
const GAP := 8.0
const HEADER_H := 72.0
const FOOTER_H := 40.0
const TAB_H := 30.0
## Breite Karte : Inhalt. 0,68 : 1 gibt der Karte gut 40 % – genug für ein lesbares Straßennetz, und der Text links
## behält eine angenehme Zeilenlänge (bei 1152 px rund 90 Zeichen)
const MAP_RATIO := 0.68
const MUSIC_FADE_DB := 40.0       # Musik blendet aus -40 dB herein …
const MUSIC_FADE_RATE := 50.0     # … mit 50 dB je Sekunde (gut 0,8 s)
const MUSIC_DUCK_DB := 9.0        # so weit tritt sie zurück, solange gesprochen wird
const FLASH_TIME := 2.6           # Hinweis in der Fußzeile (zu viele Waffen, kopiert …)
const OVERLAY_HZ := 8.0           # Kamerastempel (REC blinkt, Uhr läuft)
const STILL_HEIGHT := 260.0       # INTEL-Bild
const PORTRAIT_SIZE := Vector2(150.0, 112.0)
const CARD_ICON_H := 30.0         # Waffensymbol in der Agentenkarte (181 x 42 verkleinert)
const TILE_ICON := Vector2(112.0, 26.0)
const EMPTY_SLOT_H := 20.0
## Deckkraft der Holo-Füllung: Textflächen dichter als das Original (0,5), damit Fließtext über dem Büro lesbar bleibt;
## innere Kästen (Ziele, Akten, Kacheln) dünner – sie liegen schon auf einer Füllung
const DECK_FILL := 0.64
const MAP_FILL := 0.55
const INNER_FILL := 0.34
const ROW_FILL := 0.16
## Innere Kästen bauen sich schneller auf als die großen Rahmen und folgen einander dichter – ein Reiterwechsel
## (EQUIP: gut 30 Kacheln) stünde mit Original-Zeiten erst nach Sekunden
const INNER_PHASE := 0.14
const INNER_STAGGER := 0.03
const STAGGER_SPAN := 0.6         # höchstens so lange, bis der letzte Kasten eines Reiters losläuft
## Kurze Beschriftungen tippen beim Reiterwechsel neu ein; der lange Lagetext nicht (der ist gelesen)
const RETYPE_MAX := 160
## Ansage „new mail“ nach dem Brief-Ton (mail.wav dauert knapp eine halbe Sekunde)
const NEW_MAIL_DELAY := 0.5
## Akte nach einem Kartenklick: kurz zweimal aufblitzen, dann in den Gewählt-Zustand ausklingen
const CARD_FLASH_TIME := 0.18
const CARD_SETTLE_TIME := 0.5
## Menü-Prüfung 2026-11-16: so lange hält höchstens die Sperre des Klicks, der den Aufbau übersprang (das Loslassen hebt sie
## sonst auf – die Zeit ist nur das Netz, falls es nie ankommt)
const SKIP_CLICK_MAX_MS := 2000
## Grund des Kamerabilds unter einem Hologramm: dunkler als das Rauschen ohne Signal, damit das Leuchten trägt
const HOLO_GROUND := Color(0.07, 0.07, 0.1)

## Bedrohungsstufe 0..4 (MINIMAL … EXTREME): Farbe von Balken und Wort
const THREAT_COLORS := [Color(0.45, 0.47, 0.62), Color(0.35, 1.0, 0.5), Color(1.0, 0.82, 0.25), Color(1.0, 0.52, 0.2),
	Color(1.0, 0.24, 0.2)]
const COL_WARN := Color(1.0, 0.82, 0.25)
const COL_FAIL := Color(1.0, 0.44, 0.38)
const COL_ITEM := Color(1.0, 0.6, 0.15)
const COL_POLICE := Color(0.35, 0.62, 1.0)
const COL_CIVILIAN := Color(0.35, 1.0, 0.5)
const COL_WHITE := Color(0.95, 0.97, 1.0)
const COL_GOLD := HoloStyle.COL_GOLD
const COL_BONUS := HoloStyle.COL_GREEN
## Strafsätze in Anzeigereihenfolge (Vertrag: "PENALTIES  CIVILIAN −250 · HURT −50 · BUILDING −600 · PROPERTY −100")
const PENALTY_LABELS := [["civilian_killed", "CIVILIAN"], ["civilian_hurt", "HURT"], ["building", "BUILDING"],
	["property", "PROPERTY"]]
## Kürzel der Körperteile auf der Agentenkarte (Mods aus dem CYBER LAB) – seit 2026-10-12 vier Teile (Shop.PARTS: Brust,
## Arme, Kopf, Beine; Kopf = früher Augen + Gehirn, Brust = früher Brust + Herz)
const PART_LETTERS := {"chest": "C", "arms": "A", "head": "H", "legs": "L"}

## Überwachungsbild: Graustufen in Cyan, jede dritte Bildschirmzeile dunkler (in echten Fensterpixeln – die Zeilen
## bleiben fein, egal wie groß das Bild gezogen wird), leichtes Rauschen und ein langsam durchlaufender heller Balken.
## Ohne Textur (ColorRect) bleibt nur das Rauschen: der „NO SIGNAL“-Grund der Dossiers ohne Bild.
const STILL_SHADER := """
shader_type canvas_item;
uniform vec3 tint : source_color = vec3(0.42, 0.93, 1.0);
uniform float strength = 0.78;
void fragment() {
	vec4 src = texture(TEXTURE, UV) * COLOR;
	float g = dot(src.rgb, vec3(0.299, 0.587, 0.114));
	vec3 mono = tint * (0.06 + g * 1.2);
	vec3 col = mix(src.rgb, mono, strength);
	float line = mod(floor(FRAGCOORD.y), 3.0) < 1.0 ? 0.7 : 1.0;
	float band = smoothstep(0.08, 0.0, abs(fract(UV.y * 0.6 - TIME * 0.06) - 0.5));
	float n = fract(sin(dot(floor(FRAGCOORD.xy) + vec2(floor(TIME * 24.0) * 7.3, 0.0), vec2(12.9898, 78.233))) * 43758.5453);
	col = col * line + (n - 0.5) * 0.08 + tint * band * 0.07;
	COLOR = vec4(col, src.a);
}
"""
## Hintergrund (add_backdrop, vom älteren Hauptmenü benutzt): Rand abdunkeln und feine Bildschirmzeilen über das Bild
const BACKDROP_SHADER := """
shader_type canvas_item;
void fragment() {
	vec2 d = (UV - 0.5) * vec2(1.0, 0.85);
	float vig = smoothstep(0.32, 0.8, length(d));
	float line = mod(floor(FRAGCOORD.y), 3.0) < 1.0 ? 0.12 : 0.0;
	COLOR = vec4(0.0, 0.0, 0.02, clamp(vig * 0.7 + line, 0.0, 1.0));
}
"""


# ==============================================================================
#  BAUSTEINE (auch vom Hauptmenü benutzt – Schnittstelle bleibt, wie sie war)
# ==============================================================================

## Platte im Stil der HUD-Kacheln (sw_chrome.gd) als Container: Verlauf, leuchtender Rand, Glanzstrich. Die Kinder
## liegen mit pad Abstand darin. Gezeichnet wird in _draw – das liegt unter den Kindern, über dem (leeren) Stil.
class Plate extends PanelContainer:
	var radius := 14.0
	var rim := Chrome.COL_RIM

	func _init(pad_x := 12.0, pad_y := 10.0, p_radius := 14.0) -> void:
		radius = p_radius
		var box := StyleBoxEmpty.new()
		box.content_margin_left = pad_x
		box.content_margin_right = pad_x
		box.content_margin_top = pad_y
		box.content_margin_bottom = pad_y
		add_theme_stylebox_override("panel", box)

	func _draw() -> void:
		Chrome.plate(self, Rect2(Vector2.ZERO, size), radius, rim, 2.0)


## Bedrohung als Balken aus vier schrägen Feldern; die ersten level leuchten in der Farbe der Stufe. off_fill/off_line:
## die dunklen Felder (das Briefing setzt sie in die durchscheinenden Holo-Töne, das Menü behält die alten)
class ThreatBar extends Control:
	var level := 0
	var color := Color.WHITE
	var off_fill := Color(0.03, 0.025, 0.08)
	var off_line := Color(0.36, 0.40, 0.92, 0.55)

	func _init(min_size := Vector2(112.0, 14.0)) -> void:
		custom_minimum_size = min_size
		mouse_filter = Control.MOUSE_FILTER_PASS

	func set_level(p_level: int, p_color: Color) -> void:
		level = p_level
		color = p_color
		queue_redraw()

	func _draw() -> void:
		var gap := 3.0
		var w := (size.x - gap * 3.0) / 4.0
		var h := size.y
		var slant := minf(h * 0.5, w * 0.4)
		for i in 4:
			var x := float(i) * (w + gap)
			var pts := PackedVector2Array([Vector2(x + slant, 0.0), Vector2(x + w, 0.0), Vector2(x + w - slant, h), Vector2(x, h)])
			var lit := i < level
			draw_colored_polygon(pts, color if lit else off_fill)
			var outline := pts.duplicate()
			outline.append(pts[0])
			draw_polyline(outline, Color(color.lightened(0.2), 0.95) if lit else off_line, 1.0, true)
			if lit:
				draw_line(Vector2(x + slant + 1.0, 1.5), Vector2(x + w - 1.5, 1.5), color.lightened(0.55), 1.0)


## Zeichenfläche für eigene Zeichnungen (Kamerastempel, Umrisse, Fakten-Zeile): ruft paint(self) in _draw
class Painter extends Control:
	var paint: Callable

	func _init(p_paint: Callable, min_size := Vector2.ZERO) -> void:
		paint = p_paint
		custom_minimum_size = min_size
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		if paint.is_valid():
			paint.call(self)


## Dünne Linie hinter einer Abschnittsüberschrift, mit einem kleinen Quadrat am Ende (Farbe wählbar: Holo-Flieder im
## Briefing, Cyan im älteren Menü)
class Rule extends Control:
	var color := Chrome.COL_CYAN

	func _init(p_color := Chrome.COL_CYAN) -> void:
		color = p_color
		custom_minimum_size = Vector2(8.0, 12.0)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var y := roundf(size.y * 0.5) + 0.5
		draw_line(Vector2(0.0, y), Vector2(size.x - 6.0, y), Color(color, 0.22), 1.0)
		draw_rect(Rect2(size.x - 4.0, y - 2.0, 4.0, 4.0), Color(color, 0.6))


static func threat_color(level: int) -> Color:
	return THREAT_COLORS[clampi(level, 0, THREAT_COLORS.size() - 1)]


static func make_label(text: String, font_size: int, color: Color, font: Font = null) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	if font != null:
		label.add_theme_font_override("font", font)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


## Gesperrte Großbuchstaben für Überschriften und Stempel (2 px Zeichenabstand)
static func tracked_font() -> FontVariation:
	var font := FontVariation.new()
	font.base_font = ThemeDB.fallback_font
	font.spacing_glyph = 2
	return font


## Kräftiger Schnitt für Titel und Kennungen – die Standardschrift hat keinen fetten Schnitt, also künstlich verstärkt
static func bold_font() -> FontVariation:
	var font := FontVariation.new()
	font.base_font = ThemeDB.fallback_font
	font.variation_embolden = 0.6
	return font


## Abschnittsüberschrift: Cyan, gesperrt, mit Linie bis zum rechten Rand. Liefert die Zeile (für Knöpfe daneben).
static func section(parent: Control, text: String, font: Font) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.add_child(make_label(text, 12, Chrome.COL_CYAN, font))
	row.add_child(Rule.new())
	parent.add_child(row)
	return row


## Stil einer anklickbaren Karte: "normal", "hover", "selected"
static func card_style(state: String) -> StyleBoxFlat:
	match state:
		"hover":
			return EditorTheme.box(Color(0.10, 0.09, 0.26), Color(Chrome.COL_CYAN, 0.55), 7, 1, 8.0)
		"selected":
			return EditorTheme.box(Color(0.08, 0.12, 0.30), Chrome.COL_CYAN, 7, 2, 8.0)
	return EditorTheme.box(Color(0.055, 0.045, 0.14), Color(0.30, 0.34, 0.80, 0.55), 7, 1, 8.0)


## Kleines Schild ("OBJECTIVE 1", "AUTO INTEL", "CITY")
static func badge(text: String, color: Color, font_size := 10) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", EditorTheme.box(Color(color, 0.12), Color(color, 0.7), 4, 1, 3.0))
	panel.add_child(make_label(text, font_size, color))
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return panel


## Hintergrund des älteren Menüs: Schwarz, das abgedunkelte Brückenbild des Verbindungsaufbaus, Schleier, Zeilen.
## Das Briefing selbst braucht ihn nicht mehr – es steht auf einer Holo-Bühne.
static func add_backdrop(parent: Control) -> void:
	var black := ColorRect.new()
	black.color = Color.BLACK
	parent.add_child(black)
	var image := TextureRect.new()
	image.texture = TextureLoader.load_texture(Config.INTRO_IMAGE_PATH)
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	image.modulate = Color(0.32, 0.34, 0.5)
	parent.add_child(image)
	var shade := ColorRect.new()
	shade.color = Color(0.02, 0.01, 0.06, 0.5)
	parent.add_child(shade)
	var scan := ColorRect.new()
	scan.color = Color.WHITE
	var shader := Shader.new()
	shader.code = BACKDROP_SHADER
	var material := ShaderMaterial.new()
	material.shader = shader
	scan.material = material
	parent.add_child(scan)
	for layer: Control in [black, image, shade, scan]:
		layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		layer.mouse_filter = Control.MOUSE_FILTER_IGNORE


# --- Holo-Bausteine des Briefings ---------------------------------------------------------------------------

## Beschriftung, die sich materialisiert (holo_label.gd): tippt ein, sobald ihr Rahmen steht
static func _label(text: String, font_size: int, color: Color, kind := "body") -> HoloLabel:
	return HoloLabel.new(text, font_size, color, kind)


## Abschnittsüberschrift im Holo-Look: Cyan, gesperrt, Fliederlinie bis zum Rand. Liefert die Zeile (Knöpfe daneben).
static func _section(parent: Control, text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var label := _label(text, 12, HoloStyle.COL_CYAN, "tracked")
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(label)
	row.add_child(Rule.new(HoloStyle.COL_PANEL_LINE))
	parent.add_child(row)
	return row


## Schild in Holo-Art: harte Ecken, durchscheinend in der Farbe, gesperrte Schrift
static func _chip(text: String, color: Color, font_size := 10) -> PanelContainer:
	var panel := PanelContainer.new()
	var s := StyleBoxFlat.new()
	s.bg_color = Color(color, 0.14)
	s.border_color = Color(color, 0.75)
	s.set_border_width_all(1)
	s.content_margin_left = 6.0
	s.content_margin_right = 6.0
	s.content_margin_top = 1.0
	s.content_margin_bottom = 1.0
	panel.add_theme_stylebox_override("panel", s)
	panel.add_child(_label(text, font_size, color, "tracked"))
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return panel


## Fläche eines Waffenplatzes in einer Agentenkarte: harte Ecken wie die Holo-Linien, Rand in edge
static func _slot_style(edge: Color, bg := Color(0.03, 0.02, 0.09, 0.55), pad := 3.0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = edge
	s.set_border_width_all(1)
	s.content_margin_left = pad + 1.0
	s.content_margin_right = pad + 1.0
	s.content_margin_top = pad
	s.content_margin_bottom = pad
	return s


## Kleiner Holo-Knopf (Werkzeuge, Sprecher). Ohne Tastaturfokus: Hier steuern Reiter-Tasten, Enter und Esc – ein
## Fokus bliebe nach dem Überfahren hell stehen und sähe aus wie ein zweiter gewählter Knopf.
static func _hbutton(text: String, tip: String, font_size := 11, kind := "tracked") -> HoloButton:
	var button := HoloButton.new(text, font_size)
	button.font_kind = kind
	button.tooltip_text = tip
	button.focus_mode = Control.FOCUS_NONE
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return button


## Innerer Holo-Kasten (Ziel, Akte, Agentenkarte, Waffenkachel): kurzer Aufbau, dünne Füllung
static func _inner_box(pad_x := 8.0, pad_y := 6.0) -> HoloBox:
	var box := HoloBox.new(pad_x, pad_y)
	box.phase_time = INNER_PHASE
	box.big = 0
	box.fill_alpha = INNER_FILL
	return box


# ==============================================================================
#  ZUSTAND
# ==============================================================================

var _data: Dictionary = {}
var _has_city_shop := false
var _summary: Dictionary = {}
var _options: Dictionary = {}
var _show: Dictionary = {}
var _done := false
var _accepted := false            # ACCEPT gedrückt: die fremde Bühne wird gleich mit dem Menü abgebaut
var _audio_pending := false
var _opened := false              # Brief-Ton gespielt (einmal je Öffnen)

var _ui: Control                 # alles Sichtbare (setup baut es neu); die Tonkanäle liegen daneben und bleiben
var _deck: HoloBox               # der Inhaltskasten der Reiter
var _map: BriefingMap
var _content: PanelContainer
var _tab_order: Array[String] = []
var _tab_buttons := {}           # Reiter -> HoloButton
var _pages := {}                 # Reiter -> Seite (ScrollContainer)
var _current_tab := ""
var _sticky: Array = []          # Hervorhebung der Karte aus der Auswahl (Dossier, Agent) – Überfahren kehrt dahin zurück
var _warn: HoloLabel
var _flash_left := 0.0
var _accept_button: HoloButton
var _back_button: HoloButton
var _still_material: ShaderMaterial
var _vignette: GradientTexture2D
var _animated: Array[Control] = []
var _overlay_redraw := 0.0
var _clock := 0.0
var _icons := {}                 # Waffen-Kennung -> Texture2D (oder null)

# Bühne (Holo-Projektor)
var _stage: HoloStage            # die Bühne, deren Projektor die Strahlen wirft
var _own_stage: HoloStage        # selbst angelegt (Editor-Vorschau, älteres Menü) – sonst null
var _stage_given := false        # fremde Bühne (Hauptmenü): Fraktion und Umgebungston beim Verlassen zurückgeben
var _faction_before := ""
var _faction_saved := false
var _ambient_before := true
var _ambient_saved := false
var _faction := PlayerFaction.DEFAULT
var _campaign := ""
var _accent := PlayerFaction.color(PlayerFaction.DEFAULT)

# Profil
var _profile: Dictionary = {}    # das aktive Profil ({} = keins oder Editor-Vorschau)
var _use_profile := false
var _owned := {}                 # Kennung -> true (Besitz des Profils)
var _key := ""                   # Missionsschlüssel (options.key / options.path)
var _replay := false             # schon gewonnen: Wiederholung zahlt nur den Anteil
var _new_mission := false        # nie versucht: „new mail“ beim Öffnen

# Schreibmaschine
var _type_label: HoloLabel
var _typing := false

# Ton
var _music: AudioStreamPlayer
var _voice: AudioStreamPlayer
var _sfx: AudioStreamPlayer
var _music_gain := 0.0           # Einblenden (dB unter dem Zielpegel)
var _music_db := 0.0
var _voice_button: HoloButton
var _voice_idle := ""
var _voice_key := ""             # was gerade spricht: "narration" oder die Kennung einer INTEL-Seite

# INTEL
var _intel_view: VBoxContainer
var _page_buttons: Array[HoloButton] = []

# TARGETS
var _dossier_cards: Array[Control] = []
var _selected_dossier := -1
var _holo_models: HoloModels    # Vorrat der Hologramm-Modelle (bleibt über setup hinweg, frei beim Verlassen)
var _tabs_row: HBoxContainer     # Reiterzeile (TARGETS kommt beim ersten Kartenklick nach, wenn es noch fehlt)
var _tab_group: ButtonGroup
var _targets_box: VBoxContainer  # Inhalt der TARGETS-Seite (Akten, oben die Scan-Karte)
var _targets_scroll: ScrollContainer
var _scan_card: Control          # Scan-Karte nach einem Kartenklick (null = keine)
var _scan_key := ""              # was sie zeigt (derselbe Klick nochmal baut nicht neu)
var _scan_info: Dictionary = {}  # der Kartenklick dazu (Agent: nach einem Wechsel in EQUIP neu gebaut, _refresh_scan)
var _scan_ids: Array = []        # was sie auf der Karte hervorhebt
var _scroll_target: Control      # im nächsten Bild ins Bild rollen (Ablauf erst nach dem Einsortieren)

# EQUIP
var _arm: Dictionary = {}
var _defaults: Array = []        # Vorgaben der Mission je Agent (armoury.defaults)
var _free: Array = []            # Platz mit leerer Liste in der Mission = alles wie im freien Spiel
var _offered := {}               # angebotene Kennungen
var _own: Array = []             # eigene Ausrüstung je Agent
var _own_mode := false
var _carry: Array = []           # mitgebrachtes Kit je Agent (BriefingData.carry_kit, {} = keins) – nur Kampagne mit Profil
var _dropped: Array[String] = [] # gemerkte Waffen, die diese Mission nicht anbietet (Anzeigenamen)
var _selected_agent := 0
var _cards_row: HBoxContainer
var _tiles := {}                 # Kennung -> {panel, carriers}
var _switch_mission: HoloButton
var _switch_own: HoloButton
var _equip_hint: HoloLabel
var _drop_note: HoloLabel
var _tool_buttons: Array[HoloButton] = []
var _refresh_queued := false

# Menü-Prüfung 2026-11-16
## Entwurf der eigenen Ausrüstung je "<Profil>|<Mission>" (BACK, Weg in die Waffenkammer) – nur im Speicher, nie im Profil
static var _drafts := {}
var _gear := ""                  # Gerät, das die Mission verlangt (BriefingData.mission_gear; "" = keins)
var _gear_slot := -1             # diesem Platz hat das Briefing es dazugelegt (-1 = nicht nötig bzw. kein Platz)
var _gear_note: HoloLabel        # Hinweis dazu in EQUIP …
var _gear_overview: HoloLabel    # … und auf OVERVIEW
var _no_room: Array[String] = [] # mangels Platz liegen gebliebene Stücke ("PERSUADERTRON (AGENT 1)")
var _skip_click_ms := -1         # Klick, der den Aufbau übersprang (Zeit in ms, -1 = keiner): löst weder ACCEPT noch BACK aus
var _audio_wait := false         # Musik und Brief-Ton warten, bis der Vorhang oben ist …
var _voice_wait := false         # … der Sprecher, bis die Seite steht


func _init() -> void:
	name = "BriefingScreen"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP   # nichts darunter (Menü, Editor) bekommt Klicks
	_music = _player("BriefingMusic")
	_voice = _player("BriefingVoice")
	_sfx = _player("BriefingSelect")
	_sfx.volume_db = Config.SFX_VOLUME_DB
	_voice.finished.connect(_on_voice_finished)
	_holo_models = HoloModels.new()


func _player(player_name: String) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.name = player_name
	add_child(player)
	return player


func _ready() -> void:
	if _audio_pending:
		_start_audio()


## Ton anhalten UND loslassen: Ein Stream, der am Spieler hängen bleibt, hielte die (geteilte) Ressource fest. Eine
## fremde Bühne bekommt ihre Fraktion und ihren Umgebungston zurück – nicht nach ACCEPT: Dann baut das Menü gerade
## ab, und ein Fraktionswechsel lüde dort noch das 3D-Büro, Sekundenbruchteile bevor es freigegeben wird.
## Hologramm-Modelle: Die Kameras sind schon aus dem Baum (Kinder zuerst) und haben ihre Modelle zurückgegeben – jetzt
## alles frei. Im Menü auch die statischen Zwischenspeicher, die nur das Briefing gefüllt hat (holo_models.gd).
func _exit_tree() -> void:
	for player: AudioStreamPlayer in [_music, _voice, _sfx]:
		if player != null:
			player.stop()
			player.stream = null
	_audio_wait = false
	_voice_wait = false
	if not _accepted:
		_restore_stage()
		_keep_draft()   # Menü-Prüfung 2026-11-16: jeder Weg hinaus ohne ACCEPT behält die eigene Auswahl
	if _holo_models != null:
		_holo_models.release()


## Außerhalb des Baums freigegeben: gebaute Modelle trotzdem nicht verwaist liegen lassen. Im Baum NICHT hier – das
## Skript hört PREDELETE, bevor der Knoten den Baum verlässt; die Kameras geben ihre Modelle erst danach zurück, und
## _exit_tree räumt sie dann ab.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _holo_models != null and not is_inside_tree():
		_holo_models.release()


## Bildschirm aus einer (normalisierten) Mission bauen. options: siehe Kopf.
func setup(data: Dictionary, options: Dictionary = {}) -> void:
	_clear()
	_data = data
	_has_city_shop = false
	for house: Variant in data.get("city", {}).get("layout", {}).get("houses", []):
		if house is Dictionary and house.get("type") == "armoury":
			_has_city_shop = true
			break
	_options = options
	# Editor-Vorschau: Die statischen Zwischenspeicher (Original-Objekte, Spinne) gehören dem Editor
	_holo_models.release_statics = not bool(options.get("editor", false))
	_summary = BriefingData.summary(data)
	_show = _summary.get("show", {}) if _summary.get("show") is Dictionary else {}
	_arm = _summary.get("armoury", {}) if _summary.get("armoury") is Dictionary else {}
	_init_context()
	_init_profile()
	_init_loadouts()
	_build()
	if is_inside_tree():
		_start_audio()
	else:
		_audio_pending = true


func _clear() -> void:
	_done = false
	_accepted = false
	for player: AudioStreamPlayer in [_music, _voice, _sfx]:
		player.stop()
		player.stream = null
	if _ui != null:
		var parent := _ui.get_parent()
		if parent != null:
			parent.remove_child(_ui)
		_ui.queue_free()
		_ui = null
	_deck = null
	_map = null
	_tab_order.clear()
	_tab_buttons.clear()
	_pages.clear()
	_current_tab = ""
	_sticky = []
	_animated.clear()
	_page_buttons.clear()
	_dossier_cards.clear()
	_selected_dossier = -1
	_tabs_row = null
	_tab_group = null
	_targets_box = null
	_targets_scroll = null
	_scan_card = null
	_scan_key = ""
	_scan_info = {}
	_scan_ids = []
	_scroll_target = null
	_tiles.clear()
	_tool_buttons.clear()
	_type_label = null
	_typing = false
	_voice_button = null
	_voice_key = ""
	_flash_left = 0.0
	_selected_agent = 0
	_own_mode = false
	_switch_mission = null
	_switch_own = null
	_cards_row = null
	_gear_note = null
	_gear_overview = null
	_skip_click_ms = -1
	_audio_wait = false
	_voice_wait = false


func _shown(key: String) -> bool:
	return bool(_show.get(key, true))


## Fraktion und Kampagne des Zusammenhangs: was das Menü mitgibt (es kennt den Weg hierher), sonst die der Mission
func _init_context() -> void:
	var given := str(_options.get("faction", "")).strip_edges()
	_faction = PlayerFaction.sanitize(given if given != "" else _summary.get("faction", PlayerFaction.DEFAULT))
	_accent = PlayerFaction.color(_faction)
	_campaign = PlayerFaction.sanitize_campaign(_summary.get("campaign", ""))
	if _campaign == "":
		_campaign = PlayerFaction.sanitize_campaign(_options.get("campaign", ""))


## Das aktive Profil – nicht in der Editor-Vorschau und nicht in einem unterdrückten Lauf (Vertrag §4/§10: Editor-Tests
## ganz ohne Profil). Missionsschlüssel aus options.key oder options.path (die Daten selbst kennen ihren Pfad nicht).
func _init_profile() -> void:
	_profile = {}
	_use_profile = false
	_owned.clear()
	_replay = false
	_new_mission = false
	_key = str(_options.get("key", "")).strip_edges()
	var path := str(_options.get("path", "")).strip_edges()
	if _key == "" and path != "":
		_key = Profiles.mission_key(path)
	if bool(_options.get("editor", false)) or not Profiles.enabled():
		return
	_profile = Profiles.active()
	_use_profile = not _profile.is_empty()
	if not _use_profile:
		return
	var owned: Variant = _profile.get("owned")
	if owned is Array:
		for id: Variant in (owned as Array):
			_owned[str(id)] = true
	if _key != "":
		var stats := Profiles.mission_stats(_profile, _key)
		_replay = int(stats.get("wins", 0)) > 0
		_new_mission = int(stats.get("attempts", 0)) == 0


func _is_owned(id: String) -> bool:
	return not _use_profile or _owned.has(id)


## Zeigt das Briefing den Vertrag (Lohn, Strafen)? Mit Profil – dort gibt es Geld – und in der Editor-Vorschau (der
## Autor sieht, was er eingestellt hat). Ohne Profil gibt es kein Geld, also auch keinen Lohn.
func _contract_shown() -> bool:
	return (_use_profile or bool(_options.get("editor", false))) and _summary.get("reward") is Dictionary


# ==============================================================================
#  BÜHNE
# ==============================================================================

## Die Bühne, in der der Bildschirm steht: options.stage, sonst eine HoloStage über ihm, sonst eine eigene (deckend:
## Hintergrund, Uhr, Umgebungston). Liefert den Knoten, unter den _ui gehängt wird.
func _prepare_stage() -> Control:
	if _own_stage == null:
		_stage = _find_stage()
		_stage_given = _stage != null
	if _stage == null:
		_own_stage = HoloStage.new()
		_own_stage.name = "BriefingStage"
		# Fraktion VOR dem Einhängen: Im _ready baut die Bühne ihren Hintergrund – sonst lüde eine Kirchen-Mission erst
		# das 3D-Büro der Vorgabe, nur um es gleich wieder zu verstecken
		_own_stage.faction = _faction
		add_child(_own_stage)
		move_child(_own_stage, 0)
		_stage = _own_stage
		_stage_given = false
	if _stage_given:
		if not _faction_saved:
			_faction_before = _stage.faction
			_faction_saved = true
	_stage.set_faction(_faction)
	return _own_stage.content if _own_stage != null else self


func _find_stage() -> HoloStage:
	var given: Variant = _options.get("stage")
	if is_instance_valid(given) and given is Node:
		var stage := given as HoloStage
		if stage != null:
			return stage
	var walk := get_parent()
	while walk != null:
		if walk.is_in_group(HoloStage.GROUP):
			var stage := walk as HoloStage
			if stage != null:
				return stage
		walk = walk.get_parent()
	return null


## Fremde Bühne zurückgeben, wie sie war – aber nur, was seither niemand anders geändert hat
func _restore_stage() -> void:
	if not _stage_given or _stage == null or not is_instance_valid(_stage):
		return
	if _ambient_saved:
		_ambient_saved = false
		_stage.ambient = _ambient_before
	if _faction_saved:
		_faction_saved = false
		if _stage.faction == _faction:
			_stage.set_faction(_faction_before)


func _set_stage_ambient(on: bool) -> void:
	if _stage == null or not is_instance_valid(_stage):
		return
	if _stage_given and not _ambient_saved:
		_ambient_before = _stage.ambient
		_ambient_saved = true
	_stage.ambient = on


# ==============================================================================
#  AUFBAU
# ==============================================================================

func _build() -> void:
	_still_material = ShaderMaterial.new()
	var shader := Shader.new()
	shader.code = STILL_SHADER
	_still_material.shader = shader
	_vignette = _make_vignette()

	var host := _prepare_stage()
	_ui = Control.new()
	_ui.name = "UI"
	_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.theme = HoloStyle.theme()
	host.add_child(_ui)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side: String in ["margin_left", "margin_right", "margin_bottom"]:
		margin.add_theme_constant_override(side, int(MARGIN))
	margin.add_theme_constant_override("margin_top", int(MARGIN_TOP if _stage.show_clock else MARGIN))
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", int(GAP))
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(column)
	column.add_child(_build_header())
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 12)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(body)
	body.add_child(_build_deck())
	if _shown("map"):
		var map_box := HoloBox.new(8.0, 6.0)
		map_box.name = "MapBox"
		map_box.big = 1
		map_box.fill_alpha = MAP_FILL
		map_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		map_box.size_flags_stretch_ratio = MAP_RATIO
		body.add_child(map_box)
		_map = BriefingMap.new()
		map_box.add_child(_map)
		var map_info: Variant = _summary.get("map", {})
		_map.setup(map_info if map_info is Dictionary else {})
		# Marker anklicken: Akte bzw. Scan-Karte mit Hologramm in TARGETS (_on_map_pick)
		_map.clickable = true
		_map.marker_clicked.connect(_on_map_pick)
		# Die Karte materialisiert sich von oben nach unten, sobald ihr Kasten steht
		map_box.appeared.connect(_map.reveal)
	column.add_child(_build_footer())
	_select_tab(_tab_order[0], false)
	_update_warning()
	# Gestaffelt aufbauen: Kopf, Reiter, Inhalt, Karte, Knöpfe; die Kästen IM Inhalt, sobald er steht. Ruft das Menü
	# danach show_page, gilt dessen Staffelung (nach dem Wegklappen der alten Seite) – ein zweites appear startet neu.
	_stage.appear_all(_ui, maxf(float(_options.get("delay", 0.0)), 0.0))


# ------------------------------------------------------------------ Kopf

func _build_header() -> Control:
	var box := HoloBox.new(18.0, 8.0)
	box.name = "Header"
	box.chamfer = true
	box.chamfer_size = 14.0
	# Fremde Seite (Kirche gold, Unguided violett): der ganze Kopf in ihrer Farbe. EuroCorp behält das Flieder/Violett
	# des Originals – ein Akzent färbte auch die Füllung, und ein petrolfarbener Kopf läse sich wie ein Knopf.
	box.accent = _accent if not PlayerFaction.is_default(_faction) else false
	box.fill_alpha = 0.58
	box.big = 1
	box.custom_minimum_size = Vector2(0.0, HEADER_H)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 24)
	box.add_child(row)

	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.alignment = BoxContainer.ALIGNMENT_CENTER
	left.add_theme_constant_override("separation", 0)
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(left)
	var kicker := _label(_kicker_text(), 11, _accent.lerp(HoloStyle.COL_WHITE, 0.15), "tracked")
	kicker.clip_text = true
	left.add_child(kicker)
	var codename := str(_summary.get("codename", ""))
	var title := str(_summary.get("title", "")).strip_edges()
	var headline := codename if codename != "" else (title if title != "" else "UNTITLED OPERATION")
	var head := _label(headline.to_upper(), 24, HoloStyle.COL_WHITE, "title")
	head.clip_text = true
	left.add_child(head)
	# Fakten in einer gezeichneten Zeile: Beschriftung leise, Wert hell, am rechten Rand abgeschnitten. Als Labels in
	# einer HBox schöbe ein langer Ortsname (vom Autor frei getippt) die ganze Oberfläche aus dem Fenster.
	var pairs: Array = []
	if codename != "" and title != "":
		pairs.append(["", title.to_upper(), HoloStyle.COL_CYAN])
	pairs.append(["FROM", str(_summary.get("sender", "")), HoloStyle.COL_WHITE])
	pairs.append(["LOCATION", str(_summary.get("location", "")), HoloStyle.COL_WHITE])
	pairs.append(["TIME", str(_summary.get("time", "")), HoloStyle.COL_WHITE])
	if str(_summary.get("campaign","")).is_empty():
		pairs.append(["MAP", str(_summary.get("map_type", "")), HoloStyle.COL_WHITE])
	var limit := float(_summary.get("time_limit", -1.0))
	if limit >= 0.0:
		pairs.append(["TIME LIMIT", BriefingData.clock(limit), COL_WARN])
	if _contract_shown():
		pairs.append(["PAYMENT", Kit.credits_text(_payment()), COL_GOLD])
	var facts := Painter.new(_paint_pairs.bind(pairs, 12), Vector2(0.0, 18.0))
	facts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_child(facts)

	var right := VBoxContainer.new()
	right.custom_minimum_size = Vector2(250.0, 0.0)
	right.alignment = BoxContainer.ALIGNMENT_CENTER
	right.add_theme_constant_override("separation", 2)
	row.add_child(right)
	var threat: Dictionary = _summary.get("threat", {}) if _summary.get("threat") is Dictionary else {}
	var level := int(threat.get("level", 0))
	var color := threat_color(level)
	right.add_child(_label("THREAT LEVEL" + ("  ·  ESTIMATED" if bool(threat.get("auto", true)) else ""), 10,
		HoloStyle.COL_TEXT_DIM.lightened(0.2), "tracked"))
	var bar_row := HBoxContainer.new()
	bar_row.add_theme_constant_override("separation", 12)
	right.add_child(bar_row)
	var bar := ThreatBar.new(Vector2(124.0, 16.0))
	bar.off_fill = Color(HoloStyle.COL_PANEL_FILL, 0.3)
	bar.off_line = Color(HoloStyle.COL_PANEL_LINE, 0.6)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.set_level(level, color)
	bar.tooltip_text = str(threat.get("reason", ""))
	bar_row.add_child(bar)
	bar_row.add_child(_label(str(threat.get("word", "")), 19, color, "bold"))
	var reason := _label(str(threat.get("reason", "")), 10, HoloStyle.COL_TEXT_DIM.lightened(0.15))
	reason.clip_text = true
	right.add_child(reason)
	return box


## Kopfzeile über dem Titel: Art, Geheimhaltung, Kampagne mit Stelle bzw. die gespielte Seite (nur wenn nicht EuroCorp)
func _kicker_text() -> String:
	var parts := PackedStringArray(["MISSION BRIEFING"])
	parts.append("EDITOR PREVIEW" if bool(_options.get("editor", false)) else "CLASSIFIED")
	if _campaign != "":
		parts.append("%s CAMPAIGN  ·  MISSION %d" % [PlayerFaction.campaign_title(_campaign),
			int(_summary.get("campaign_order", 1))])
	elif not PlayerFaction.is_default(_faction):
		parts.append("PLAYING AS " + PlayerFaction.full_name(_faction))
	return "  ·  ".join(parts)


## Zeile aus [Beschriftung, Wert, Farbe]: Beschriftung klein und leise, Wert hell; was nicht mehr passt, fällt weg
func _paint_pairs(c: Control, pairs: Array, font_size: int) -> void:
	var font := c.get_theme_default_font()
	var x := 0.0
	var base := c.size.y * 0.5 + font_size * 0.36
	for pair: Array in pairs:
		var caption: String = pair[0]
		var value: String = str(pair[1]).strip_edges()
		if value == "":
			continue
		var cap_w := 0.0
		if caption != "":
			cap_w = font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size - 3).x + 6.0
		var val_w := font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		if x + cap_w + val_w > c.size.x:
			if x == 0.0:
				c.draw_string(font, Vector2(x + cap_w, base), value, HORIZONTAL_ALIGNMENT_LEFT, c.size.x - cap_w, font_size, pair[2])
			break
		if caption != "":
			c.draw_string(font, Vector2(x, base - 1.0), caption, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size - 3,
				HoloStyle.COL_TEXT_DIM.lightened(0.15))
		c.draw_string(font, Vector2(x + cap_w, base), value, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, pair[2])
		x += cap_w + val_w + 22.0


# ------------------------------------------------------------------ Inhalt mit Reitern

func _build_deck() -> Control:
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.size_flags_stretch_ratio = 1.0
	column.add_theme_constant_override("separation", 6)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 6)
	column.add_child(tabs)
	_tabs_row = tabs
	_deck = HoloBox.new(10.0, 8.0)
	_deck.name = "Deck"
	_deck.big = 1
	_deck.fill_alpha = DECK_FILL
	_deck.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(_deck)
	_content = PanelContainer.new()
	_content.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_deck.add_child(_content)

	var group := ButtonGroup.new()
	_tab_group = group
	_add_tab(tabs, group, "overview", "OVERVIEW", _build_overview())
	var pages: Array = _summary.get("pages", []) if _summary.get("pages") is Array else []
	if not pages.is_empty():
		_add_tab(tabs, group, "intel", "INTEL  %d" % pages.size() if pages.size() > 1 else "INTEL", _build_intel(pages))
	var dossiers: Array = _summary.get("dossiers", []) if _summary.get("dossiers") is Array else []
	if _shown("targets") and not dossiers.is_empty():
		_add_tab(tabs, group, "targets", "TARGETS", _build_targets(dossiers))
		_count_targets()
	var choose := bool(_arm.get("choose", true))
	# Ein mitgebrachtes Kit zeigt der Reiter immer – auch wenn der Autor SQUAD ausgeblendet hat: Es ist die Sache des Spielers
	if choose or _shown("squad") or _any_carry():
		_add_tab(tabs, group, "equip", "EQUIP" if choose else "SQUAD", _build_equip(choose))
	return column


## at >= 0: an dieser Stelle der Reiterzeile einfügen (TARGETS kommt nachträglich vor EQUIP), sonst hinten anhängen
func _add_tab(row: HBoxContainer, group: ButtonGroup, id: String, text: String, page: Control, at := -1) -> void:
	var button := HoloButton.new(text, 12)
	button.font_kind = "tracked"
	button.toggle_mode = true
	button.button_group = group
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(0.0, TAB_H)
	button.pressed.connect(_select_tab.bind(id, true))
	row.add_child(button)
	page.visible = false
	_content.add_child(page)
	if at >= 0 and at < _tab_order.size():
		row.move_child(button, at)
		_tab_order.insert(at, id)
	else:
		_tab_order.append(id)
	_tab_buttons[id] = button
	_pages[id] = page


## Reiterseite mit festen Teilen: top (über der Rollfläche) und bottom (darunter) rollen nie mit – Knöpfe und Vertrag
## stehen so immer ganz da. Die Rollfläche nimmt den ganzen Rest (Polish 2026-10-05, zweiter Durchgang): Das Kürzen auf
## ganze Kästen (Kit.fit_scroll) ließ einen leeren Streifen stehen, hinter dem Ziel 2 (OVERVIEW) bzw. die ganze
## Waffenkammer (EQUIP) verschwand. Was nicht mehr passt, wird jetzt angeschnitten und läuft weich aus (Kit.scroll_fade) –
## angeschnitten ist sichtbar, und der Verlauf sagt „weiterrollen“.
func _pinned_page(parts: Array, top: Control, bottom: Control) -> Control:
	var scroll: ScrollContainer = parts[0]
	var box: VBoxContainer = parts[1]
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 8)
	page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if top != null:
		page.add_child(top)
	page.add_child(scroll)
	if bottom != null:
		page.add_child(bottom)
	Kit.scroll_fade(scroll)
	return page


## Seite eines Reiters: senkrecht rollbar, Inhalt mit Abstand zur Rollleiste
func _page() -> Array:
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var pad := MarginContainer.new()
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pad.add_theme_constant_override("margin_right", 10)
	pad.add_theme_constant_override("margin_left", 2)
	pad.add_theme_constant_override("margin_top", 2)
	# Luft unter dem letzten Kasten: Rahmenlinie und Schein liegen auf seiner Kante – ganz hinuntergerollt stehen sie so
	# sichtbar über dem Rand statt darauf (der weiche Rand ist dann weg, Kit.scroll_fade)
	pad.add_theme_constant_override("margin_bottom", 4)
	scroll.add_child(pad)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 12)
	pad.add_child(box)
	return [scroll, box]


# ------------------------------------------------------------------ Fußzeile

func _build_footer() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	row.custom_minimum_size = Vector2(0.0, FOOTER_H)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var back_text := str(_options.get("back_text", "BACK"))
	_back_button = HoloButton.new(back_text if back_text.contains("◀") else "◀  " + back_text, 14)
	_back_button.font_kind = "tracked"
	_back_button.custom_minimum_size = Vector2(170.0, FOOTER_H)
	_back_button.focus_mode = Control.FOCUS_NONE
	_back_button.press_sound = HoloSounds.CANCEL
	_back_button.tooltip_text = "Back (Esc)"
	_back_button.pressed.connect(_on_footer_pressed.bind(false))
	row.add_child(_back_button)
	_warn = _label("", 12, COL_WARN, "tracked")
	_warn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_warn.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_warn.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_warn.clip_text = true
	row.add_child(_warn)
	var accept_text := str(_options.get("accept_text", "ACCEPT MISSION"))
	_accept_button = HoloButton.new(accept_text if accept_text.contains("▶") else accept_text + "  ▶", 16)
	_accept_button.font_kind = "title"
	_accept_button.custom_minimum_size = Vector2(260.0, FOOTER_H)
	_accept_button.focus_mode = Control.FOCUS_NONE
	# Hauptknopf: EuroCorp im hellen Primär-Look des Kits, fremde Seiten in ihrer Farbe
	_accept_button.accent = _accent if not PlayerFaction.is_default(_faction) else true
	_accept_button.chamfer = true
	_accept_button.tooltip_text = "Start the mission (Enter)"
	_accept_button.pressed.connect(_on_footer_pressed.bind(true))
	row.add_child(_accept_button)
	return row


## ACCEPT / BACK per Maus – nicht mit dem Klick, der gerade den Aufbau übersprungen hat (Menü-Prüfung 2026-11-16: ein
## Doppelklick auf OPEN BRIEFING startete so die Mission ungelesen). Tasten haben ihren eigenen Schutz (_input).
func _on_footer_pressed(accept: bool) -> void:
	if _skip_click_blocks():
		return
	if accept:
		_accept()
	else:
		_back()


func _skip_click_blocks() -> bool:
	return _skip_click_ms >= 0 and Time.get_ticks_msec() - _skip_click_ms < SKIP_CLICK_MAX_MS


func _end_skip_click() -> void:
	_skip_click_ms = -1


# ==============================================================================
#  OVERVIEW
# ==============================================================================

func _build_overview() -> Control:
	var parts := _page()
	var box: VBoxContainer = parts[1]
	var head := _section(box, "SITUATION")
	var voice := str(_summary.get("voice", ""))
	if voice != "":
		_voice_button = _hbutton("▶  NARRATION", "Play the spoken briefing (again = stop)")
		_voice_idle = _voice_button.text
		var button := _voice_button
		_voice_button.pressed.connect(func() -> void:
			_toggle_voice("narration", voice, float(_summary.get("voice_volume", 0.0)), button, "▶  NARRATION"))
		head.add_child(_voice_button)
	var text := str(_summary.get("text", "")).strip_edges()
	if text == "":
		var empty := _label("No situation report. Command's orders are the objectives below.", 14, HoloStyle.COL_TEXT_DIM)
		empty.autowrap = true
		box.add_child(empty)
	else:
		_type_label = _label(text, 15, HoloStyle.COL_TEXT)
		_type_label.autowrap = true
		_type_label.line_spacing = 3.0
		_type_label.chars_per_second = TYPE_RATE
		_type_label.lead = 6
		_type_label.typed.connect(_on_text_typed)
		_typing = true
		box.add_child(_type_label)

	var goals: Array = _summary.get("objectives", []) if _summary.get("objectives") is Array else []
	if _shown("objectives"):
		_section(box, "OBJECTIVES")
		if goals.is_empty():
			box.add_child(_label("No objectives. Move freely – nothing to win.", 13, HoloStyle.COL_TEXT_DIM))
		for goal: Variant in goals:
			if goal is Dictionary:
				box.add_child(_objective_row(goal))

	if _shown("defeat"):
		_section(box, "MISSION FAILS IF")
		var fails: Array = _summary.get("defeat", []) if _summary.get("defeat") is Array else []
		for line: Variant in fails:
			box.add_child(_fail_row(str(line)))
		var limit := float(_summary.get("time_limit", -1.0))
		if limit >= 0.0:
			var chips := HBoxContainer.new()
			chips.add_child(_chip("TIME LIMIT  " + BriefingData.clock(limit), COL_WARN, 12))
			box.add_child(chips)

	if _shown("enemies"):
		_section(box, "ENEMY ESTIMATE")
		box.add_child(_enemy_block())
	var tail := Control.new()
	tail.custom_minimum_size = Vector2(0.0, 4.0)
	box.add_child(tail)
	# Menü-Prüfung 2026-11-16: Missionsgerät (dazugelegt bzw. fehlt) FEST UNTEN über dem Vertrag – unter den Zielen lag die
	# Zeile bei vier Zielen schon außerhalb des Bilds. Text und Farbe setzt _update_gear_notes; versteckt nimmt sie keinen Platz.
	_gear_overview = _label("", 12, COL_GOLD, "tracked")
	_gear_overview.autowrap = true
	_gear_overview.visible = false
	if not _contract_shown():
		return _pinned_page(parts, null, _gear_overview)
	# VERTRAG FEST UNTEN: In der Rollfläche stand er beim Öffnen genau an der Unterkante – Lohnkasten und Strafsatz halb
	# abgeschnitten. Lohn und Strafen sind das, was man vor dem Annehmen wissen muss, also immer ganz zu sehen.
	var contract := VBoxContainer.new()
	contract.add_theme_constant_override("separation", 6)
	contract.mouse_filter = Control.MOUSE_FILTER_IGNORE
	contract.add_child(_gear_overview)
	_build_contract(contract)
	return _pinned_page(parts, null, contract)


## Ziel: Nummer im Schild, Text. Überfahren hebt seine Dinge auf der Karte hervor, ein Klick hält sie fest.
func _objective_row(goal: Dictionary) -> Control:
	var row := _inner_box(8.0, 5.0)
	row.fill_alpha = ROW_FILL
	row.mouse_filter = Control.MOUSE_FILTER_STOP
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 12)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(line)
	var num := PanelContainer.new()
	num.custom_minimum_size = Vector2(26.0, 26.0)
	num.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	num.add_theme_stylebox_override("panel", _slot_style(HoloStyle.COL_CYAN, Color(0.0, 0.06, 0.08, 0.7), 0.0))
	num.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var digit := _label(str(int(goal.get("num", 0))), 15, HoloStyle.COL_CYAN, "bold")
	digit.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	digit.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	num.add_child(digit)
	line.add_child(num)
	var text := _label(str(goal.get("text", "")), 14, HoloStyle.COL_WHITE)
	text.autowrap = true
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	text.custom_minimum_size = Vector2(0.0, 26.0)
	line.add_child(text)
	var things: Array = goal.get("things", []) if goal.get("things") is Array else []
	var mapped := not things.is_empty() and _shown("map")
	if mapped:
		# kleines Fadenkreuz statt eines Schriftzeichens: ⌖ fehlt in der Standardschrift (Ersatzkästchen)
		var reticle := Painter.new(_paint_reticle, Vector2(18.0, 26.0))
		line.add_child(reticle)
		row.tooltip_text = "Hover to show it on the tactical map – click to keep it marked"
	row.mouse_entered.connect(func() -> void:
		row.accent = true
		row.fill_alpha = 0.5
		_highlight(things)
		if mapped:
			HoloSounds.play(HoloSounds.MAP_HIGHLIGHT))
	row.mouse_exited.connect(func() -> void:
		row.accent = false
		row.fill_alpha = ROW_FILL
		_highlight(_sticky))
	row.gui_input.connect(func(event: InputEvent) -> void:
		if mapped and event is InputEventMouseButton and (event as InputEventMouseButton).pressed \
				and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			_sticky = things.duplicate()
			_highlight(_sticky)
			HoloSounds.play(HoloSounds.MAP_LOCK))
	return row


func _paint_reticle(c: Control) -> void:
	var mid := c.size * 0.5
	var color := Color(HoloStyle.COL_CYAN, 0.6)
	c.draw_arc(mid, 5.0, 0.0, TAU, 20, color, 1.2, true)
	for dir: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		c.draw_line(mid + dir * 3.0, mid + dir * 8.0, color, 1.2)


func _fail_row(text: String) -> Control:
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 10)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mark := _label("✕", 14, COL_FAIL, "bold")
	mark.custom_minimum_size = Vector2(26.0, 0.0)
	mark.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	line.add_child(mark)
	var label := _label(text, 13, COL_FAIL.lerp(HoloStyle.COL_WHITE, 0.2))
	label.autowrap = true
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(label)
	return line


## Lohn dieses Einsatzes für den Spieler: voll beim ersten Sieg, sonst der Wiederholungsanteil
func _payment() -> int:
	var info: Dictionary = _summary.get("reward", {}) if _summary.get("reward") is Dictionary else {}
	return int(info.get("replay_credits", 0)) if _replay else int(info.get("credits", 0))


## VERTRAG: Lohn (Gold), Belohnungswaffen des ersten Siegs, Strafsätze. Wiederholung: der Anteil und der Hinweis
## darauf; eine schon besessene Belohnungswaffe ist als OWNED markiert (record_result gibt sie nicht zweimal).
func _build_contract(box: VBoxContainer) -> void:
	var info: Dictionary = _summary.get("reward", {}) if _summary.get("reward") is Dictionary else {}
	_section(box, "CONTRACT")
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(row)
	var percent := int(info.get("replay_percent", 0))
	var tile := _inner_box(12.0, 5.0)
	tile.accent = COL_GOLD
	tile.fill_alpha = 0.3
	tile.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tile.custom_minimum_size = Vector2(150.0, 0.0)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tile.add_child(v)
	v.add_child(_label(Kit.credits_text(_payment()), 20, COL_GOLD, "bold"))
	v.add_child(_label("PAYMENT  ·  REPLAY %d %%" % percent if _replay else "PAYMENT  ·  FIRST CLEAR", 9,
		HoloStyle.COL_TEXT_DIM.lightened(0.25), "tracked"))
	row.add_child(tile)
	var notes := VBoxContainer.new()
	notes.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	notes.alignment = BoxContainer.ALIGNMENT_CENTER
	notes.add_theme_constant_override("separation", 3)
	notes.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(notes)
	if _replay:
		var again := _label("ALREADY COMPLETED – REPLAY PAYS %d %% OF %s" % [percent, Kit.credits_text(int(info.get("credits", 0)))], 11,
			COL_BONUS, "tracked")
		again.autowrap = true
		notes.add_child(again)
	var ids: Array = info.get("weapon_ids", []) if info.get("weapon_ids") is Array else []
	if not ids.is_empty() and not _replay:
		var names := PackedStringArray()
		for id: Variant in ids:
			var weapon := str(id)
			names.append(Weapons.display_name(weapon).to_upper() + ("  (OWNED)" if _use_profile and _owned.has(weapon) else ""))
		var bonus := _label("BONUS ON FIRST CLEAR: " + ", ".join(names), 11, COL_BONUS, "tracked")
		bonus.autowrap = true
		notes.add_child(bonus)
	var penalties: Dictionary = info.get("penalties", {}) if info.get("penalties") is Dictionary else {}
	var parts := PackedStringArray()
	for entry: Array in PENALTY_LABELS:
		var amount := int(penalties.get(entry[0], 0))
		if amount > 0:
			# Tausender mit Komma wie jeder andere Betrag (ohne „CR“ je Satz – die Zeile sagt PENALTIES)
			parts.append("%s −%s" % [entry[1], Kit.credits_text(amount).trim_suffix(" CR")])
	# EINE ZEILE (Polish 2026-10-05, zweiter Durchgang): Der Vertrag steht fest unter der Rollfläche – jede Zeile hier
	# fehlt der Lage darüber. Vorher brach der gesperrte Satz um („PROPERTY −100“ allein in Zeile 2), und darunter stand
	# noch „Deducted from …“. Jetzt: PENALTIES gesperrt als Beschriftung, die Sätze in kräftiger (schmalerer) Schrift
	# mit Mittelpunkten; die Erklärung steckt im Tooltip der Zeile. Umbrechen darf sie nur noch bei sehr schmalem Fenster.
	var fine_row := HBoxContainer.new()
	fine_row.add_theme_constant_override("separation", 10)
	fine_row.mouse_filter = Control.MOUSE_FILTER_PASS   # trägt den Tooltip; die Beschriftungen lassen Klicks durch
	notes.add_child(fine_row)
	var fine_color := COL_FAIL.lerp(HoloStyle.COL_WHITE, 0.15)
	var caption := _label("PENALTIES" if not parts.is_empty() else "NO PENALTIES", 10,
		fine_color if not parts.is_empty() else HoloStyle.COL_TEXT_DIM, "tracked")
	caption.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	fine_row.add_child(caption)
	if not parts.is_empty():
		var fines := _label(" · ".join(parts), 11, fine_color, "bold")
		fines.autowrap = true
		fines.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		fine_row.add_child(fines)
		fine_row.tooltip_text = "Deducted from the payment for harm to civilians or their property."
	if bool(_options.get("editor", false)):
		var test := _label("Paid into the player's account – test plays from the editor pay nothing.", 11,
			HoloStyle.COL_TEXT_DIM)
		test.autowrap = true
		notes.add_child(test)


## Feindlage als Kacheln (Zahl groß, Bedeutung klein darunter), dann die Rollen und der Grund der Bedrohungsstufe
func _enemy_block() -> Control:
	var foes: Dictionary = _summary.get("enemies", {}) if _summary.get("enemies") is Dictionary else {}
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 8)
	flow.add_theme_constant_override("v_separation", 8)
	flow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(flow)
	var start := int(foes.get("start", 0))
	var later := int(foes.get("reinforcements", 0))
	var spiders := int(foes.get("spiders", 0))
	flow.add_child(_stat_tile(str(start), "HOSTILES ON SITE", COL_FAIL if start > 0 else HoloStyle.COL_TEXT_DIM))
	if later > 0:
		flow.add_child(_stat_tile(str(later), "REINFORCEMENTS", COL_WARN))
	if spiders > 0:
		flow.add_child(_stat_tile(str(spiders), "MILITIA SPIDER" if spiders == 1 else "MILITIA SPIDERS", COL_FAIL))
	var police := bool(foes.get("police", true))
	flow.add_child(_stat_tile("ACTIVE" if police else "NONE", "CITY POLICE", COL_POLICE if police else HoloStyle.COL_TEXT_DIM))
	flow.add_child(_stat_tile("%d%%" % roundi(float(foes.get("civilians", 1.0)) * 100.0), "CIVILIANS", COL_CIVILIAN))
	var roles: Dictionary = foes.get("by_role", {}) if foes.get("by_role") is Dictionary else {}
	if not roles.is_empty():
		var parts := PackedStringArray()
		for role: Variant in roles:
			parts.append("%s × %d" % [str(role), int(roles[role])])
		var line := _label("BY ROLE   " + "   ·   ".join(parts), 12, HoloStyle.COL_TEXT)
		line.autowrap = true
		box.add_child(line)
	var threat: Dictionary = _summary.get("threat", {}) if _summary.get("threat") is Dictionary else {}
	var level := int(threat.get("level", 0))
	var why := _label("ASSESSMENT: %s – %s" % [str(threat.get("word", "")), str(threat.get("reason", ""))], 12,
		threat_color(level).lerp(HoloStyle.COL_WHITE, 0.25))
	why.autowrap = true
	box.add_child(why)
	return box


func _stat_tile(value: String, caption: String, color: Color) -> Control:
	var tile := _inner_box(10.0, 5.0)
	tile.custom_minimum_size = Vector2(112.0, 0.0)
	tile.accent = Color(color, 1.0)
	tile.fill_alpha = 0.26
	tile.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tile.add_child(v)
	v.add_child(_label(value, 20, color, "bold"))
	v.add_child(_label(caption, 9, HoloStyle.COL_TEXT_DIM.lightened(0.25), "tracked"))
	return tile


# ==============================================================================
#  INTEL
# ==============================================================================

func _build_intel(pages: Array) -> Control:
	var parts := _page()
	var box: VBoxContainer = parts[1]
	if pages.size() > 1:
		var flow := HFlowContainer.new()
		flow.add_theme_constant_override("h_separation", 6)
		flow.add_theme_constant_override("v_separation", 6)
		box.add_child(flow)
		var group := ButtonGroup.new()
		for i in pages.size():
			var page: Dictionary = pages[i] if pages[i] is Dictionary else {}
			var chip := _hbutton("%02d  %s" % [i + 1, str(page.get("title", MissionData.BRIEF_PAGE_TITLE)).to_upper()],
				"Show this intel page", 12)
			chip.toggle_mode = true
			chip.button_group = group
			chip.phase_time = INNER_PHASE
			chip.pressed.connect(_show_page.bind(pages, i))
			flow.add_child(chip)
			_page_buttons.append(chip)
	_intel_view = VBoxContainer.new()
	_intel_view.add_theme_constant_override("separation", 10)
	box.add_child(_intel_view)
	_show_page(pages, 0)
	return _pinned_page(parts, null, null)


func _show_page(pages: Array, index: int) -> void:
	if index < 0 or index >= pages.size() or _intel_view == null:
		return
	for i in _page_buttons.size():
		_page_buttons[i].set_pressed_no_signal(i == index)
	if _voice_key != "" and _voice_key != "narration":
		_stop_voice()
	for child: Node in _intel_view.get_children():
		_intel_view.remove_child(child)
		child.queue_free()
	var page: Dictionary = pages[index] if pages[index] is Dictionary else {}
	var page_id := str(page.get("id", str(index)))
	var image := str(page.get("image", "")).strip_edges()
	if image != "":
		# Das Bild in einem eigenen Holo-Kasten: Der Projektor wirft es wie jeden anderen Rahmen an die Wand
		var frame := _inner_box(3.0, 3.0)
		frame.accent = HoloStyle.COL_CYAN
		frame.fill_alpha = 0.2
		frame.add_child(_make_still(TextureLoader.load_mission_image(image), _cam_id(page_id), Vector2(0.0, STILL_HEIGHT)))
		_intel_view.add_child(frame)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	_intel_view.add_child(head)
	var title := _label(str(page.get("title", MissionData.BRIEF_PAGE_TITLE)).to_upper(), 18, HoloStyle.COL_WHITE, "title")
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.clip_text = true
	head.add_child(title)
	var audio := str(page.get("audio", "")).strip_edges()
	if audio != "":
		var play := _hbutton("▶  VOICE", "Play the recording (again = stop)")
		var volume := float(page.get("audio_volume", 0.0))
		play.pressed.connect(func() -> void: _toggle_voice(page_id, audio, volume, play, "▶  VOICE"))
		head.add_child(play)
	var text := str(page.get("text", "")).strip_edges()
	if text != "":
		var body := _label(text, 14, HoloStyle.COL_TEXT)
		body.autowrap = true
		body.line_spacing = 3.0
		body.chars_per_second = BODY_RATE
		_intel_view.add_child(body)


# ==============================================================================
#  ÜBERWACHUNGSBILD
# ==============================================================================

## Bild als Überwachungsfoto: Shader (Cyan, Zeilen, Rauschen), dunkler Rand, Eckwinkel, Kamerastempel, REC.
## Ohne Textur bleibt das Rauschen – mit holo (Bauplan aus holo_models.gd, Akte/Scan-Karte) kreist darauf das Ding als
## Hologramm (holo_cam.gd, zwischen Grund und Stempel), sonst steht NO SIGNAL da (Bilddatei fehlt). Mit holo ist es ein
## Porträt: kleine Stempel, kein Fadenkreuz und keine Uhr.
func _make_still(texture: Texture2D, cam: String, min_size: Vector2, holo: Dictionary = {}) -> Control:
	var frame := Control.new()
	frame.custom_minimum_size = min_size
	frame.clip_contents = true
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var portrait := not holo.is_empty()
	var base: Control
	if texture != null:
		var picture := TextureRect.new()
		picture.texture = texture
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		base = picture
	else:
		var noise := ColorRect.new()
		noise.color = HOLO_GROUND if portrait else Color(0.13, 0.13, 0.17)
		base = noise
	base.material = _still_material
	frame.add_child(base)
	if texture == null and portrait:
		frame.add_child(HoloCam.new(_holo_models, holo, _faction == PlayerFaction.CHURCH))
	var vignette := TextureRect.new()
	vignette.texture = _vignette
	vignette.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	vignette.stretch_mode = TextureRect.STRETCH_SCALE
	frame.add_child(vignette)
	var overlay := Painter.new(_paint_still_overlay.bind(cam, texture == null and not portrait, portrait))
	frame.add_child(overlay)
	_animated.append(overlay)
	for child: Node in frame.get_children():
		var control := child as Control
		control.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		control.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return frame


func _make_vignette() -> GradientTexture2D:
	var gradient := Gradient.new()
	gradient.set_offset(0, 0.0)
	gradient.set_color(0, Color(0, 0, 0, 0))
	gradient.set_offset(1, 1.0)
	gradient.set_color(1, Color(0.0, 0.0, 0.02, 0.75))
	gradient.add_point(0.55, Color(0, 0, 0, 0))
	var tex := GradientTexture2D.new()
	tex.gradient = gradient
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 1.18)
	tex.width = 128
	tex.height = 128
	return tex


## Kennung der Kamera: vierstellig hex aus der Kennung der Seite / des Dings – bleibt bei jedem Öffnen dieselbe
static func _cam_id(key: String) -> String:
	return Names.person_id(hash("cam:" + key))


## Rahmen, Eckwinkel und Kennung in der Farbe des Hologramms darin: Kirche gold (wie holo_cam.TINT_GOLD), sonst Cyan
func _paint_still_overlay(c: Control, cam: String, no_signal: bool, portrait: bool) -> void:
	var s := c.size
	var font := c.get_theme_default_font()
	var tint: Color = COL_GOLD if portrait and _faction == PlayerFaction.CHURCH else Chrome.COL_CYAN
	c.draw_rect(Rect2(Vector2(0.5, 0.5), s - Vector2.ONE), Color(tint, 0.35), false, 1.0)
	var arm := minf(18.0, s.x * 0.12)
	var inset := 6.0
	for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
		var p := Vector2(inset + corner.x * (s.x - inset * 2.0), inset + corner.y * (s.y - inset * 2.0))
		var sx := 1.0 if corner.x == 0.0 else -1.0
		var sy := 1.0 if corner.y == 0.0 else -1.0
		c.draw_line(p, p + Vector2(arm * sx, 0.0), Color(tint, 0.9), 2.0)
		c.draw_line(p, p + Vector2(0.0, arm * sy), Color(tint, 0.9), 2.0)
	var small := 9 if portrait else 11
	_shadow_text(c, font, Vector2(inset + 6.0, inset + 6.0 + small), "CAM " + cam, small, tint)
	if int(_clock * 2.0) % 2 == 0:
		var rec := Vector2(s.x - inset - (30.0 if portrait else 40.0), inset + 6.0 + small * 0.6)
		c.draw_circle(rec, 3.0 if portrait else 4.0, Color(1.0, 0.2, 0.18))
		_shadow_text(c, font, rec + Vector2(7.0, small * 0.38), "REC", small, Color(1.0, 0.35, 0.3))
	if not portrait:
		var base := absi(hash(cam)) % 86400 + int(_clock)
		var stamp := "%02d:%02d:%02d" % [(base / 3600) % 24, (base / 60) % 60, base % 60]
		_shadow_text(c, font, Vector2(inset + 6.0, s.y - inset - 6.0), stamp, 11, tint)
		var mid := s * 0.5
		for dir: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
			c.draw_line(mid + dir * 6.0, mid + dir * 14.0, Color(tint, 0.55), 1.0)
	if no_signal and int(_clock * 1.2) % 2 == 0:
		var text := "NO SIGNAL"
		var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
		_shadow_text(c, font, Vector2((s.x - w) * 0.5, s.y * 0.5 + 24.0), text, 16, tint)


static func _shadow_text(c: CanvasItem, font: Font, pos: Vector2, text: String, font_size: int, color: Color) -> void:
	c.draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 4, Color(0, 0, 0, 0.85))
	c.draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


# ==============================================================================
#  TARGETS
# ==============================================================================

## TARGETS: eine Karte je Akte. Ohne Akte (der Reiter kommt dann erst mit dem ersten Kartenklick, _ensure_targets_tab)
## sagt eine Zeile, wie man etwas scannt.
func _build_targets(dossiers: Array) -> Control:
	var parts := _page()
	_targets_scroll = parts[0]
	_targets_box = parts[1]
	_targets_box.add_theme_constant_override("separation", 10)
	for i in dossiers.size():
		if dossiers[i] is Dictionary:
			_targets_box.add_child(_dossier_card(dossiers[i], i))
	if _dossier_cards.is_empty():
		var empty := _label("NO DOSSIERS – CLICK A MARKER ON THE TACTICAL MAP TO SCAN IT", 11, HoloStyle.COL_TEXT_DIM,
			"tracked")
		empty.autowrap = true
		_targets_box.add_child(empty)
	return _pinned_page(parts, null, null)


## Karte einer Akte (index >= 0) oder die Scan-Karte eines Kartenklicks (index < 0, dossier.scan): Kamerabild mit
## Hologramm (holo = Bauplan, leer = aus dem Ding der Akte), Titel, Schilder, Fakten, Text. Die Scan-Karte gehört nicht
## zu _dossier_cards – ihr Klick wählt sie selbst (_select_scan), ihr Überfahren hebt _scan_ids hervor.
func _dossier_card(dossier: Dictionary, index: int, holo: Dictionary = {}) -> Control:
	var card := _inner_box(10.0, 8.0)
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(row)
	var scan := index < 0
	var thing := str(dossier.get("thing", ""))
	var image := str(dossier.get("image", "")).strip_edges()
	var texture: Texture2D = TextureLoader.load_mission_image(image) if image != "" else null
	var spec := holo if not holo.is_empty() else HoloModels.spec_for_thing(_data, thing)
	var cam_key := thing if thing != "" else str(dossier.get("id", ""))
	var portrait := _make_still(texture, _cam_id(cam_key), PORTRAIT_SIZE, spec)
	portrait.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(portrait)

	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 5)
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(info)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 6)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info.add_child(top)
	var title := _label(str(dossier.get("title", "")).to_upper(), 15, HoloStyle.COL_WHITE, "bold")
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.clip_text = true
	top.add_child(title)
	var num := int(dossier.get("num", 0))
	if num > 0:
		top.add_child(_chip("OBJECTIVE %d" % num, EditorTheme.COL_HOSTILE))
	if scan:
		top.add_child(_chip("LIVE SCAN", HoloStyle.COL_CYAN_LIGHT))
	elif bool(dossier.get("auto", false)):
		top.add_child(_chip("AUTO INTEL", HoloStyle.COL_CYAN_LIGHT))
	elif not bool(dossier.get("has_pos", true)) and thing != "":
		top.add_child(_chip("NOT ON MAP", HoloStyle.COL_TEXT_DIM))

	var facts: Array = dossier.get("facts", []) if dossier.get("facts") is Array else []
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 1)
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for fact: Variant in facts:
		var text := str(fact)
		if text.begins_with("ID: "):
			continue   # die Kennung steht schon im Titel
		var cut := text.find(": ")
		var cell := HBoxContainer.new()
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.add_theme_constant_override("separation", 5)
		cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if cut > 0:
			var caption := _label(text.left(cut), 9, HoloStyle.COL_TEXT_DIM.lightened(0.2), "tracked")
			caption.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			cell.add_child(caption)
		var value := _label(text.substr(cut + 2) if cut > 0 else text, 11, HoloStyle.COL_CYAN)
		value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		value.clip_text = true
		cell.add_child(value)
		grid.add_child(cell)
	if grid.get_child_count() > 0:
		info.add_child(grid)
	else:
		grid.free()   # nie im Baum gewesen – sonst bliebe je Akte ohne Fakten ein Waisenknoten zurück
	var body := str(dossier.get("text", "")).strip_edges()
	if body != "":
		var label := _label(body, 13, HoloStyle.COL_TEXT)
		label.autowrap = true
		label.chars_per_second = BODY_RATE
		info.add_child(label)

	card.set_meta("selected", false)
	card.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and (event as InputEventMouseButton).pressed \
				and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			if scan:
				_select_scan(true)
			else:
				_select_dossier(index, true))
	card.mouse_entered.connect(func() -> void:
		_restyle(card, true)
		var ids: Array = _scan_ids if scan else ([thing] if thing != "" else [])
		if not ids.is_empty():
			_highlight(ids)
			HoloSounds.play(HoloSounds.MAP_HIGHLIGHT))
	card.mouse_exited.connect(func() -> void:
		_restyle(card, false)
		_highlight(_sticky))
	card.set_meta("thing", thing)
	if not scan:
		_dossier_cards.append(card)
	return card


## Karte (Akte, Agent, Waffenkachel) einfärben: gewählt = Cyan-Rand über Petrol, überfahren = dichter, sonst dünn
func _restyle(card: Control, hovered: bool) -> void:
	var selected := card.has_meta("selected") and bool(card.get_meta("selected"))
	_card_state(card, "selected" if selected else ("hover" if hovered else "normal"))


func _card_state(card: Control, state: String) -> void:
	var box := card as HoloBox
	if box == null:
		card.add_theme_stylebox_override("panel", card_style(state))
		return
	match state:
		"selected":
			box.accent = HoloStyle.COL_BUTTON_LINE
			box.fill_alpha = 0.72
		"hover":
			box.accent = false
			box.fill_alpha = 0.62
		_:
			box.accent = false
			box.fill_alpha = INNER_FILL


func _select_dossier(index: int, by_click := false) -> void:
	_selected_dossier = index
	for i in _dossier_cards.size():
		_dossier_cards[i].set_meta("selected", i == index)
		_restyle(_dossier_cards[i], false)
	if index >= 0 and _scan_card != null and is_instance_valid(_scan_card):
		_scan_card.set_meta("selected", false)
		_restyle(_scan_card, false)
	var thing := ""
	if index >= 0 and index < _dossier_cards.size() and _dossier_cards[index].has_meta("thing"):
		thing = str(_dossier_cards[index].get_meta("thing"))
	_sticky = [thing] if thing != "" else []
	_highlight(_sticky)
	if by_click:
		HoloSounds.play(HoloSounds.MAP_LOCK)


## Scan-Karte wählen: keine Akte gewählt, ihre Dinge auf der Karte festgehalten
func _select_scan(by_click := false) -> void:
	if _scan_card == null or not is_instance_valid(_scan_card):
		return
	_selected_dossier = -1
	for card: Control in _dossier_cards:
		card.set_meta("selected", false)
		_restyle(card, false)
	_scan_card.set_meta("selected", true)
	_restyle(_scan_card, false)
	_sticky = _scan_ids.duplicate()
	_highlight(_sticky)
	if by_click:
		HoloSounds.play(HoloSounds.MAP_LOCK)


# ------------------------------------------------------------------ Klick auf die Lagekarte

## Marker (oder Zone) auf der Lagekarte angeklickt: Akte des Dings zeigen, sonst eine Scan-Karte oben in TARGETS –
## immer nur eine, der nächste Klick ersetzt sie (derselbe noch einmal lässt sie stehen). Ohne TARGETS (vom Autor
## ausgeblendet) bleibt das Ding nur auf der Karte festgehalten.
func _on_map_pick(info: Dictionary) -> void:
	if _done or _ui == null:
		return
	HoloSounds.play(HoloSounds.MAP_HIGHLIGHT)
	var ids := _pick_ids(info)
	if not _ensure_targets_tab():
		_sticky = ids
		_highlight(_sticky)
		return
	var thing := str(info.get("thing", ""))
	var index := _dossier_index(thing) if str(info.get("kind", "")) != "squad" else -1
	if index >= 0:
		_drop_scan()
		_open_targets()
		_select_dossier(index)
		_reveal_card(_dossier_cards[index])
		return
	var key := _scan_content_key(info)
	if _scan_card == null or not is_instance_valid(_scan_card) or key != _scan_key:
		_build_scan(info, key)
	_scan_ids = ids
	_open_targets()
	_select_scan()
	_reveal_card(_scan_card)


## Was ein Kartenklick hervorhebt: das Ding, beim Agenten seine Kennung (so heißt sein Marker), beim Marker des
## Autors ohne Ding dessen eigene Kennung
static func _pick_ids(info: Dictionary) -> Array:
	if str(info.get("kind", "")) == "squad":
		return [str(info.get("label", ""))]
	var thing := str(info.get("thing", ""))
	if thing != "":
		return [thing]
	var own := str(info.get("id", ""))
	return [own] if own != "" else []


static func _scan_key_of(info: Dictionary) -> String:
	return "%s|%s|%d|%s|%s" % [str(info.get("kind", "")), str(info.get("thing", "")), int(info.get("slot", -1)),
		str(info.get("id", "")), str(info.get("label", ""))]


## Schlüssel der Scan-Karte: das Angeklickte samt Bauplan und Fakten. Beim Agenten ändern sich Waffe in der Hand und
## Ausrüstung mit EQUIP – nur nach dem Angeklickten verglichen, bliebe nach einem Wechsel die alte Waffe stehen.
func _scan_content_key(info: Dictionary) -> String:
	return "%s|%s|%s" % [_scan_key_of(info), str(_scan_spec(info).get("key", "")),
		str(_scan_entry(info).get("facts", []))]


## Scan-Karte (neu) bauen: die alte geht, die neue steht oben in TARGETS
func _build_scan(info: Dictionary, key: String) -> void:
	_drop_scan()
	_scan_card = _dossier_card(_scan_entry(info), -1, _scan_spec(info))
	_scan_key = key
	_scan_info = info
	_targets_box.add_child(_scan_card)
	_targets_box.move_child(_scan_card, 0)
	_count_targets()


## Nach einem Wechsel in EQUIP: Zeigt die Scan-Karte einen Agenten, dessen Waffe oder Ausrüstung sich geändert hat, wird
## sie an derselben Stelle neu gebaut (Auswahl und Hervorhebung bleiben) – sonst zeigte TARGETS weiter die alte Waffe.
func _refresh_scan() -> void:
	if _scan_card == null or not is_instance_valid(_scan_card) or _scan_info.is_empty() or _targets_box == null:
		return
	var key := _scan_content_key(_scan_info)
	if key == _scan_key:
		return
	var ids := _scan_ids
	var selected := bool(_scan_card.get_meta("selected", false))
	_build_scan(_scan_info, key)
	_scan_ids = ids
	_scan_card.set_meta("selected", selected)
	_restyle(_scan_card, false)


func _dossier_index(thing: String) -> int:
	if thing == "":
		return -1
	for i in _dossier_cards.size():
		if _dossier_cards[i].has_meta("thing") and str(_dossier_cards[i].get_meta("thing")) == thing:
			return i
	return -1


## TARGETS gibt es noch nicht (Mission ohne Akten): Reiter jetzt anlegen, vor EQUIP. false = vom Autor ausgeblendet.
func _ensure_targets_tab() -> bool:
	if _pages.has("targets"):
		return _targets_box != null
	if not _shown("targets") or _tabs_row == null or _tab_group == null:
		return false
	_add_tab(_tabs_row, _tab_group, "targets", "TARGETS", _build_targets([]), _tab_order.find("equip"))
	return true


func _open_targets() -> void:
	if _current_tab != "targets":
		_select_tab("targets", true)   # kein eigener Reiterton: der Kartenton des Klicks steht schon


## Alte Scan-Karte weg: erst aus dem Baum (ihre Kamera gibt das Modell an den Vorrat zurück), dann freigeben
func _drop_scan() -> void:
	if _scan_card != null and is_instance_valid(_scan_card):
		var parent := _scan_card.get_parent()
		if parent != null:
			parent.remove_child(_scan_card)
		_scan_card.queue_free()
	_scan_card = null
	_scan_key = ""
	_scan_info = {}
	_scan_ids = []
	_count_targets()


## Zahl im Reiter TARGETS = Karten in der Liste: die Akten und, solange sie steht, die Scan-Karte (Nutzer sah drei
## Karten unter „TARGETS 2“). Ohne Karte nur das Wort.
func _count_targets() -> void:
	var tab: Variant = _tab_buttons.get("targets")
	if not is_instance_valid(tab) or not (tab is HoloButton):
		return
	var count := _dossier_cards.size()
	if _scan_card != null and is_instance_valid(_scan_card):
		count += 1
	(tab as HoloButton).text = "TARGETS  %d" % count if count > 0 else "TARGETS"


## Inhalt der Scan-Karte in der Form einer Akte: Agent (Platz, Waffe in der Hand, Ausrüstung), Ding der Mission
## (Titel und Fakten wie eine automatische Akte) oder Marker des Autors
func _scan_entry(info: Dictionary) -> Dictionary:
	var kind := str(info.get("kind", ""))
	var thing := str(info.get("thing", ""))
	var entry := {"id": "scan", "thing": thing, "title": "", "text": "", "image": "", "auto": false, "scan": true,
		"facts": [], "num": 0, "has_pos": true}
	if kind == "squad":
		var slot := clampi(int(info.get("slot", 0)), 0, 3)
		entry["thing"] = ""
		entry["title"] = "SCAN · AGENT " + Names.agent_id(slot + 1)
		entry["facts"] = _agent_facts(slot)
	elif thing != "" and MissionData.thing_kind(_data, thing) != "":
		entry["title"] = "SCAN · " + BriefingData.thing_title(_data, thing)
		entry["facts"] = BriefingData.thing_facts(_data, thing)
	else:
		var label := str(info.get("label", "")).strip_edges().to_upper()
		var at: Vector2 = info.get("pos", Vector2.ZERO) if info.get("pos") is Vector2 else Vector2.ZERO
		entry["title"] = "SCAN · " + ("MARKER " + label if label != "" else "MAP MARKER")
		entry["facts"] = ["TYPE: MAP MARKER", "POSITION: %d, %d" % [roundi(at.x), roundi(at.y)]]
	return entry


## Bauplan des Hologramms einer Scan-Karte
func _scan_spec(info: Dictionary) -> Dictionary:
	var thing := str(info.get("thing", ""))
	if str(info.get("kind", "")) == "squad":
		var slot := clampi(int(info.get("slot", 0)), 0, 3)
		return HoloModels.spec_for_agent(slot, _faction, _agent_hand(slot))
	if thing != "" and MissionData.thing_kind(_data, thing) != "":
		return HoloModels.spec_for_thing(_data, thing)
	return HoloModels.spec_for_marker()


## Fakten eines Agenten: Körper der gespielten Seite, Waffe in der Hand und Ausrüstung WIE SIE GERADE GEWÄHLT IST
## (EQUIP), Lage, Mods aus dem Profil
func _agent_facts(slot: int) -> Array:
	var facts: Array = []
	facts.append("ROLE: " + ("AGENT" if PlayerFaction.is_default(_faction) else PlayerFaction.display(_faction) + " AGENT"))
	var hand := _agent_hand(slot)
	facts.append("IN HAND: " + (Weapons.display_name(hand).to_upper() if hand != "" else "EMPTY HANDS"))
	if _full_arsenal(slot):
		facts.append("LOADOUT: " + BriefingData.FULL_ARSENAL)
	else:
		var weapons := 0
		var items := 0
		for value: Variant in _shown_loadout(slot):
			if Weapons.is_item(str(value)):
				items += 1
			else:
				weapons += 1
		facts.append("LOADOUT: %d %s · %d %s" % [weapons, "WEAPON" if weapons == 1 else "WEAPONS", items,
			"ITEM" if items == 1 else "ITEMS"])
	# Belegung und Gewicht des Inventars (Nutzer 2026-10-12) – dieselbe Rechnung wie die Zeile der Agentenkarte, im Raster
	# SEINER Brust-Stufe (_grid)
	facts.append("INVENTORY: " + BriefingData.kit_numbers(BriefingData.kit_info(_kit_ids(slot), _grid(slot), _shown_charges(slot))))
	if _shows_carry(slot):
		facts.append("KIT: " + _carry_label(slot))
	var squad: Array = _summary.get("squad", []) if _summary.get("squad") is Array else []
	var level := int((squad[slot] as Dictionary).get("level", 0)) if slot < squad.size() and squad[slot] is Dictionary else 0
	# Keller heißen BASEMENT n (Levels.label); from_public, falls die Zahl noch die von der Platte ist (-1/-2) – auf internen
	# Werten ändert es nichts
	level = Levels.from_public(level)
	facts.append("LOCATION: " + ("STREET LEVEL" if level == 0 else Levels.label(level)))
	# START ALS KLON (briefing_data._squad): "COVER: DISGUISED AS ZEALOT"
	var disguise := str((squad[slot] as Dictionary).get("disguise", "")) if slot < squad.size() and squad[slot] is Dictionary else ""
	if disguise != "":
		facts.append("COVER: DISGUISED AS " + str(MissionData.ROLE_WORDS.get(disguise, disguise.replace("_", " "))).to_upper())
	if _use_profile and _mods_line(slot) != "":
		facts.append("MODS: " + _mods_text(slot).to_upper())
	return facts


## Waffe in der Hand eines Agenten nach der gerade gezeigten Ausrüstung (die erste, die keine Gürtelausrüstung ist)
func _agent_hand(slot: int) -> String:
	var ids := _shown_loadout(slot)
	if _full_arsenal(slot):
		return str(ids[0]) if not ids.is_empty() else ""
	for value: Variant in ids:
		if not Weapons.is_item(str(value)):
			return str(value)
	return ""


## Karte zeigen: im nächsten Bild ins Bild rollen (erst dann ist sie einsortiert) und kurz aufblitzen lassen
func _reveal_card(card: Control) -> void:
	if card == null or not is_inside_tree():
		return
	_scroll_target = card
	if not get_tree().process_frame.is_connected(_scroll_to_target):
		get_tree().process_frame.connect(_scroll_to_target, CONNECT_ONE_SHOT)
	_flash_card(card)


func _scroll_to_target() -> void:
	var card := _scroll_target
	_scroll_target = null
	if card == null or not is_instance_valid(card) or not card.is_inside_tree():
		return
	if _targets_scroll == null or not is_instance_valid(_targets_scroll):
		return
	if card == _scan_card:
		_targets_scroll.scroll_vertical = 0   # steht ganz oben
	else:
		_targets_scroll.ensure_control_visible(card)


## Zweimal aufblitzen, dann in den Gewählt-Zustand ausklingen (der Tween hängt an der Karte – geht sie, endet er)
func _flash_card(card: Control) -> void:
	var box := card as HoloBox
	if box == null:
		return
	if box.has_meta("flash"):
		var old: Variant = box.get_meta("flash")
		if old is Tween and (old as Tween).is_valid():
			(old as Tween).kill()
	box.accent = HoloStyle.COL_CYAN_PALE
	var tween := box.create_tween()
	tween.tween_property(box, "fill_alpha", 0.25, CARD_FLASH_TIME).from(0.95)
	tween.tween_property(box, "fill_alpha", 0.95, CARD_FLASH_TIME)
	tween.tween_property(box, "fill_alpha", 0.72, CARD_SETTLE_TIME)
	tween.tween_callback(_restyle.bind(card, false))
	box.set_meta("flash", tween)


# ==============================================================================
#  EQUIP / SQUAD
# ==============================================================================

## Ausrüstungen vorbereiten: Vorgaben der Mission, eigene (aus dem Profil bzw. user://loadout.cfg, sonst die Vorgabe),
## was angeboten wird
func _init_loadouts() -> void:
	_defaults = _arm.get("defaults", []) if _arm.get("defaults") is Array else []
	while _defaults.size() < 4:
		_defaults.append([])
	_free = _arm.get("free", []) if _arm.get("free") is Array else []
	_offered.clear()
	for entry: Variant in (_arm.get("weapons", []) as Array if _arm.get("weapons") is Array else []):
		if entry is Dictionary:
			_offered[str((entry as Dictionary).get("id", ""))] = true
	_own.clear()
	_dropped.clear()
	_no_room.clear()
	_carry.clear()
	for i in 4:
		_carry.append(_carry_kit(i))
	var saved: Array = []
	if _use_profile:
		for i in 4:
			saved.append(Profiles.loadout(_profile, i))
	else:
		saved = load_saved_loadout()
	var own_arm := _own_armoury()
	for i in 4:
		# MITGEBRACHTES KIT: Es IST die eigene Ausrüstung dieses Agenten – ohne Abgleich mit Angebot, max und gemerkter Liste
		# (carry_kit hat schon auf sein Raster gestutzt). Was er sonst gemerkt hatte, meldet _drop_note darum auch nicht.
		if _carried_slot(i):
			_own.append(((_carry[i] as Dictionary)["ids"] as Array).duplicate())
			# Menü-Prüfung 2026-11-16: was das Kit nicht ins Raster brachte, sagt jetzt auch die Hinweiszeile (bisher nur der Tooltip)
			for value: Variant in ((_carry[i] as Dictionary).get("dropped", []) as Array):
				_note_no_room(str(value), i)
			continue
		var start := _own_default(i)
		if saved.size() == 4 and saved[i] is Array:
			for value: Variant in (saved[i] as Array):
				var id := str(value)
				if Weapons.has(id) and not _offered.has(id) and not _dropped.has(Weapons.display_name(id)):
					_dropped.append(Weapons.display_name(id))
			var cleaned := BriefingData.clean_loadout(saved[i], own_arm, _grid(i))
			# Menü-Prüfung 2026-11-16: JEDES angebotene, besessene Stück, das mangels Platz (Raster, max) wegfiel, meldet die
			# Hinweiszeile – der Persuadertron der alten Starterausrüstung (neben der Minigun) verschwand sonst still
			for value: Variant in (saved[i] as Array):
				var id := str(value)
				if Weapons.has(id) and _offered.has(id) and _is_owned(id) and not cleaned.has(id):
					_note_no_room(id, i)
			if not cleaned.is_empty():
				start = cleaned
		_own.append(start)
	# Mit mitgebrachtem Kit öffnet der Bildschirm in OWN LOADOUT – dort steht es, und dort lässt es sich bearbeiten. Bei fester
	# Waffenkammer gibt es keinen Schalter: Dann zeigen und nehmen nur die Plätze mit Kit es (_shows_carry).
	_own_mode = bool(_arm.get("choose", true)) and _any_carry()
	# Menü-Prüfung 2026-11-16: ein Entwurf dieser Mission (BACK, Waffenkammer) geht vor; sonst das Missionsgerät dazulegen
	_gear = BriefingData.mission_gear(_data)
	_gear_slot = -1
	if not _restore_draft():
		_add_mission_gear()


## "PERSUADERTRON (AGENT 1)" in die Liste der liegen gebliebenen Stücke (_drop_note)
func _note_no_room(id: String, slot: int) -> void:
	var text := "%s (AGENT %d)" % [Weapons.short_name(id).to_upper(), slot + 1]
	if not _no_room.has(text):
		_no_room.append(text)


## MISSIONSGERÄT (Menü-Prüfung 2026-11-16): Verlangt die Mission einen Persuadertron (BriefingData.mission_gear) und trägt ihn
## keiner der vier – je Platz die eigene Ausrüstung, bei leerer Liste das, was dann gilt (Vorgabe) –, legt das Briefing ihn
## dem ersten Agenten dazu, bei dem er ins Raster passt und max nicht überschreitet; verdrängt wird nichts. Die Mission stellt
## das Gerät: besessen sein muss es nicht (Profiles.set_loadouts merkt es beim Annehmen darum auch nicht). Passt er nirgends
## oder nehmen die Nutzer ihn wieder heraus, warnen Fußzeile und OVERVIEW (_gear_missing); ACCEPT bleibt möglich.
func _add_mission_gear() -> void:
	if _gear == "" or _squad_has_gear(true):
		return
	var cap := int(_arm.get("max", MissionData.ARMOURY_MAX))
	for i in 4:
		var list: Array = _own[i]
		if list.is_empty():
			continue   # leere Liste = die Vorgabe der Mission; das Gerät allein machte daraus einen Agenten ohne Waffe
		var count := 0
		for value: Variant in list:
			if not Weapons.is_item(str(value)):
				count += 1
		if count >= cap or not Inventory.fits_all(list + [_gear], _grid(i)):
			continue
		list.append(_gear)
		_gear_slot = i
		return


## Was Platz i in den Einsatz mitnähme: own = die eigene Ausrüstung (OWN LOADOUT), sonst wie gerade gezeigt (wie
## _result_loadout; ein Platz "alles wie im freien Spiel" mit dem, was davon ins Raster passt)
func _gear_ids(i: int, own: bool) -> Array:
	var list: Array = _own[i] if i < _own.size() else []
	if (own or _own_mode or _shows_carry(i)) and not list.is_empty():
		return list
	if _is_free(i):
		return BriefingData.free_kit(i, _grid(i))
	return _defaults[i] if _defaults[i] is Array else []


func _squad_has_gear(own: bool) -> bool:
	for i in 4:
		if BriefingData.carries_gear(_gear, _gear_ids(i, own)):
			return true
	return false


## Verlangt die Mission ein Gerät, das so keiner mitnähme?
func _gear_missing() -> bool:
	return _gear != "" and not _squad_has_gear(false)


func _gear_notice() -> String:
	if str(_data.get("campaign", "")) != "":
		return "%s PROVIDED AT START · KEEP A SLOT FREE" % _gear_name()
	return "THIS MISSION NEEDS A %s" % _gear_name()


func _gear_name() -> String:
	return Weapons.short_name(_gear).to_upper()


## Hinweis zum Missionsgerät in EQUIP und auf OVERVIEW: Warnung, wenn es fehlt; sonst, wem das Briefing es dazugelegt hat
## (nur solange er es in OWN LOADOUT noch trägt)
func _update_gear_notes() -> void:
	var text := ""
	var warn := _gear_missing()
	if warn:
		text = _gear_notice()
	elif _gear_slot >= 0 and _gear_slot < _own.size() and (_own_mode or _shows_carry(_gear_slot)) \
			and (_own[_gear_slot] as Array).has(_gear):
		text = "MISSION GEAR ADDED – %s (AGENT %d)" % [_gear_name(), _gear_slot + 1]
	for label: HoloLabel in [_gear_note, _gear_overview]:
		if label == null or not is_instance_valid(label):
			continue
		var line := text
		if warn and label == _gear_overview and bool(_arm.get("choose", true)) and str(_data.get("campaign", "")) == "":
			line += " – ADD ONE IN EQUIP"
		label.color = COL_FAIL if warn else COL_GOLD   # deutlich anders als der goldene Hinweis
		label.text = line
		label.visible = line != ""


## Mitgebrachtes Kit des Platzes i für DIESES Briefing ({} = keins): nur mit Profil und nur in einer Kampagnenmission
## (Einzelmissionen bleiben, wie sie waren). BriefingData.carry_kit stutzt auf das Raster seiner Brust-Stufe (_grid) –
## die Mods des letzten Siegs sind da schon gebucht.
func _carry_kit(i: int) -> Dictionary:
	if not _use_profile or str(_summary.get("campaign", MissionData.CAMPAIGN_NONE)) == MissionData.CAMPAIGN_NONE:
		return {}
	var kit := BriefingData.carry_kit(_profile_carry(i), _grid(i))
	return kit if not (kit.get("ids", []) as Array).is_empty() else {}


## Profil-Feld agents[slot].carry (Profiles.carry: gesäuberte Kopie, {} = keins)
func _profile_carry(slot: int) -> Dictionary:
	return Profiles.carry(_profile, slot)


func _carried_slot(i: int) -> bool:
	return i >= 0 and i < _carry.size() and not (_carry[i] as Dictionary).is_empty()


func _any_carry() -> bool:
	for i in 4:
		if _carried_slot(i):
			return true
	return false


## Zeigt und nimmt Platz i gerade sein mitgebrachtes Kit? In OWN LOADOUT (dort ist es seine eigene Liste) und bei fester
## Waffenkammer immer (kein Schalter – verdient ist verdient). In MISSION LOADOUT nicht: Dort gilt die Vorgabe der Mission.
func _shows_carry(i: int) -> bool:
	return _carried_slot(i) and (_own_mode or not bool(_arm.get("choose", true)))


## Zeigt Platz i "alles wie im freien Spiel" (leere Missionsliste, MISSION LOADOUT, kein mitgebrachtes Kit)?
func _full_arsenal(i: int) -> bool:
	return not _own_mode and _is_free(i) and not _shows_carry(i)


## Ladungen am Gürtel, wie Platz i sie gerade zeigt: die mitgebrachten, sonst {} (= volle)
func _shown_charges(i: int) -> Dictionary:
	if not _shows_carry(i):
		return {}
	var belt: Variant = (_carry[i] as Dictionary).get("belt")
	return belt if belt is Dictionary else {}


## Woher das Kit stammt, in Großbuchstaben ("" = unbekannt)
func _carry_from(i: int) -> String:
	if not _carried_slot(i):
		return ""
	return str((_carry[i] as Dictionary).get("from", "")).strip_edges().to_upper()


## "CARRIED OVER FROM DEAD END" (ohne bekannte Herkunft: "CARRIED OVER FROM YOUR LAST MISSION")
func _carry_label(i: int) -> String:
	var from := _carry_from(i)
	return "CARRIED OVER FROM " + (from if from != "" else "YOUR LAST MISSION")


## Herkunft für die Hinweiszeile: die des ersten Platzes mit Kit (alle Kits eines Siegs tragen dieselbe)
func _carry_label_any() -> String:
	for i in 4:
		if _carried_slot(i):
			return _carry_label(i)
	return ""


## "AGENT 1" bzw. "AGENTS 1, 2, 4" – wer mit mitgebrachtem Kit startet
func _carried_agents_text() -> String:
	var nums := PackedStringArray()
	for i in 4:
		if _carried_slot(i):
			nums.append(str(i + 1))
	return ("AGENT " if nums.size() == 1 else "AGENTS ") + ", ".join(nums)


## Waffenkammer für die EIGENE Ausrüstung: mit Profil nur, was der Nutzer besitzt (Besitz ∩ Angebot der Mission)
func _own_armoury() -> Dictionary:
	if not _use_profile:
		return _arm
	var out := _arm.duplicate()
	var weapons: Array = []
	for entry: Variant in (_arm.get("weapons", []) as Array if _arm.get("weapons") is Array else []):
		if entry is Dictionary and _owned.has(str((entry as Dictionary).get("id", ""))):
			weapons.append(entry)
	out["weapons"] = weapons
	return out


func _is_free(i: int) -> bool:
	return i < _free.size() and bool(_free[i])


## INVENTAR-RASTER des Agenten i (Nutzer 2026-10-12: „weniger Inventarplatz – es sei denn, du hast ein Chest-Upgrade“): nach
## der Brust-Stufe dieses Platzes im Profil (Profiles.mod_level), ohne Profil (Editor-Vorschau, kein Benutzer) Stufe 0 =
## 8 x 4. Dasselbe Raster bekommt der Agent im Einsatz (squad.spawn → agent.grid_size) – die Waffenkammer nimmt also genau
## an, was er dann auch trägt.
func _grid(i: int) -> Vector2i:
	if not _use_profile:
		return Inventory.grid_for(0)
	return Inventory.grid_for(Profiles.mod_level(_profile, i, "chest"))


## Eigene Ausrüstung ohne gemerkte: die Vorgabe der Mission. Ein Platz "alles wie im freien Spiel" startet mit seiner
## Waffe in der Hand – sein ganzer Katalog als eigene Liste wäre nicht wählbar (max), und eine gekappte Auswahl aus
## leicht nach schwer sähe aus wie Zufall. Mit Profil nur, was der Nutzer besitzt.
func _own_default(i: int) -> Array:
	var ids: Array = (_defaults[i] as Array).duplicate() if _defaults[i] is Array else []
	if _is_free(i):
		ids = [ids[0]] if not ids.is_empty() else []
	if _use_profile:
		ids = ids.filter(func(value: Variant) -> bool: return _owned.has(str(value)))
	return ids


func _shown_loadout(i: int) -> Array:
	if _own_mode or _shows_carry(i):
		return _own[i]
	return _defaults[i] if _defaults[i] is Array else []


## Was davon im Einsatz wirklich im Inventar liegt – für die Inventar-Zeile. Ein Platz "alles wie im freien Spiel" trägt
## seit dem Raster nicht mehr den ganzen Katalog, sondern was hineinpasst (BriefingData.free_kit, agent.ensure_inventory).
func _kit_ids(i: int) -> Array:
	if _full_arsenal(i):
		return BriefingData.free_kit(i, _grid(i))
	return _shown_loadout(i)


func _build_equip(choose: bool) -> Control:
	var parts := _page()
	var box: VBoxContainer = parts[1]
	var switch: HBoxContainer = null
	if choose:
		# FESTE KOPFZEILE über der Rollfläche: Schalter MISSION / OWN und die Werkzeuge RESET TO DEFAULT · SAME FOR ALL in
		# einer Reihe. Die Werkzeuge standen in der Überschrift der Waffenkammer und damit genau an der Unterkante der
		# Rollfläche – beim Öffnen halb abgeschnitten. Hier oben rollen sie nie weg.
		switch = HBoxContainer.new()
		switch.add_theme_constant_override("separation", 6)
		switch.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var group := ButtonGroup.new()
		_switch_mission = _switch_button("MISSION LOADOUT", group, true)
		_switch_mission.tooltip_text = "Take over the weapons the mission assigns"
		_switch_mission.pressed.connect(_set_own.bind(false))
		switch.add_child(_switch_mission)
		_switch_own = _switch_button("OWN LOADOUT", group, false)
		_switch_own.tooltip_text = "Override them with your own weapons – remembered for the next mission"
		if _use_profile:
			_switch_own.tooltip_text = "Override them with weapons you own – remembered in your profile"
		if _any_carry():
			_switch_own.tooltip_text += "\n%s: what your agents brought home" % _carry_label_any()
		_switch_own.pressed.connect(_set_own.bind(true))
		switch.add_child(_switch_own)
		var gap := Control.new()
		gap.custom_minimum_size = Vector2(4.0, 0.0)
		gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		switch.add_child(gap)
		# Schrift 10: vier Knöpfe in einer Reihe passen so auch bei 1152 px Breite neben die Karte
		var reset_tip := "All four agents back to the mission's loadout"
		if _any_carry():
			reset_tip = "Agents with a carried-over kit back to that kit, the others to the mission's loadout"
		var reset := _hbutton("RESET TO DEFAULT", reset_tip, 10)
		reset.pressed.connect(_reset_own)
		var same := _hbutton("SAME FOR ALL", "Give the selected agent's loadout to all four", 10)
		same.pressed.connect(_same_for_all)
		for tool_button: HoloButton in [reset, same]:
			tool_button.size_flags_vertical = Control.SIZE_FILL   # so hoch wie die Schalter – eine bündige Reihe
			tool_button.phase_time = INNER_PHASE
			switch.add_child(tool_button)
		_tool_buttons = [reset, same]
	_equip_hint = _label("", 12, HoloStyle.COL_TEXT_DIM.lightened(0.25))
	_equip_hint.autowrap = true
	box.add_child(_equip_hint)
	# Menü-Prüfung 2026-11-16: Missionsgerät (dazugelegt bzw. fehlt) – Text und Farbe setzt _update_gear_notes
	_gear_note = _label("", 11, COL_GOLD, "tracked")
	_gear_note.autowrap = true
	_gear_note.visible = false
	box.add_child(_gear_note)
	_drop_note = _label("", 11, COL_WARN.darkened(0.1))
	_drop_note.autowrap = true
	_drop_note.visible = false
	box.add_child(_drop_note)
	_cards_row = HBoxContainer.new()
	_cards_row.add_theme_constant_override("separation", 8)
	box.add_child(_cards_row)
	if choose:
		_section(box, "AVAILABLE EQUIPMENT")
		var weapons: Array = _arm.get("weapons", []) as Array if _arm.get("weapons") is Array else []
		var grid := GridContainer.new()
		grid.columns = 2
		grid.add_theme_constant_override("h_separation", 8)
		grid.add_theme_constant_override("v_separation", 6)
		box.add_child(grid)
		for entry: Variant in weapons:
			if entry is Dictionary and _is_owned(str(entry.get("id", ""))):
				grid.add_child(_weapon_tile(entry))
	_refresh_equip()
	return _pinned_page(parts, switch, null)


func _switch_button(text: String, group: ButtonGroup, left: bool) -> HoloButton:
	var button := HoloButton.new(text, 13)
	button.font_kind = "tracked"
	button.toggle_mode = true
	button.button_group = group
	button.button_pressed = left
	button.focus_mode = Control.FOCUS_NONE
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.custom_minimum_size = Vector2(0.0, 34.0)
	button.phase_time = INNER_PHASE
	button.chamfer = not left
	return button


func _set_own(on: bool) -> void:
	if _own_mode == on:
		return
	_own_mode = on
	_queue_refresh()


## Neu aufbauen erst NACH dem Klick: Die Knöpfe (✕, Platz) liegen in genau den Karten, die der Neuaufbau ersetzt – ein
## Knopf, der sich mitten in seinem eigenen Signal aus dem Baum nimmt, lässt die Eingabeverarbeitung ins Leere greifen.
func _queue_refresh() -> void:
	if _refresh_queued:
		return
	_refresh_queued = true
	_run_refresh.call_deferred()


func _run_refresh() -> void:
	_refresh_queued = false
	if _ui == null:
		return
	_refresh_equip(true)
	_update_warning()
	_refresh_scan()   # Scan-Karte eines Agenten zeigt die neue Waffe in der Hand


## Karten, Kacheln, Schalter und Hinweise auf den Stand bringen. Die vier Karten werden neu gebaut (je eine Handvoll
## Knoten) – einfacher und sicherer als jede Zeile einzeln nachzuführen. instant: nach einem Klick stehen die neuen
## Karten sofort da (ein neuer Projektor-Aufbau bei jeder Waffe wäre Theater); beim ersten Bau bauen sie sich auf.
func _refresh_equip(instant := false) -> void:
	if _cards_row == null:
		return
	var choose := bool(_arm.get("choose", true))
	if _switch_mission != null:
		_switch_mission.set_pressed_no_signal(not _own_mode)
		_switch_own.set_pressed_no_signal(_own_mode)
	# EINE Zeile (bei 1152 px): Die Waffenkammer darunter soll ohne Rollen zu sehen sein
	# MITGEBRACHTES KIT: Die Zeile sagt, woher es kommt („CARRIED OVER FROM …“) und wer damit startet – dafür darf sie bei
	# langem Missionstitel auch einmal umbrechen
	var carry := _any_carry()
	var one := _carried_agents_text().begins_with("AGENT ")
	if not choose:
		_equip_hint.text = "Command has fixed the loadout for this operation."
		if carry:
			_equip_hint.text += " %s %s the kit %s." % [_carried_agents_text(), "keeps" if one else "keep", _carry_label_any()]
	elif _own_mode and _use_profile and carry:
		_equip_hint.text = "%s: %s %s with what they brought home. Click weapons you own to add or remove." \
			% [_carry_label_any(), _carried_agents_text(), "starts" if one else "start"]
	elif _own_mode and _use_profile:
		_equip_hint.text = "Select owned equipment (max %d)." % int(_arm.get("max", MissionData.ARMOURY_MAX))
		if _has_city_shop:
			_equip_hint.text += " The cyan A marks the city Armoury."
	elif _own_mode:
		_equip_hint.text = "Pick an agent, click equipment to add or remove (max %d). Click a weapon to take it in hand." \
			% int(_arm.get("max", MissionData.ARMOURY_MAX))
	elif carry:
		_equip_hint.text = "The loadout this mission assigns. Switch to OWN LOADOUT for the kit %s." % _carry_label_any()
	else:
		_equip_hint.text = "The loadout this mission assigns. Switch to OWN LOADOUT to pick your own weapons."
	# Menü-Prüfung 2026-11-16: dazu JEDES Stück, das mangels Platz liegen blieb (_no_room)
	var notes := PackedStringArray()
	if not _dropped.is_empty():
		notes.append("NOT AVAILABLE HERE: " + ", ".join(PackedStringArray(_dropped)).to_upper())
	if not _no_room.is_empty():
		notes.append("NO ROOM – %s LEFT BEHIND" % ", ".join(PackedStringArray(_no_room)))
	_drop_note.visible = _own_mode and not notes.is_empty()
	_drop_note.text = "   ·   ".join(notes)
	_update_gear_notes()
	for button: HoloButton in _tool_buttons:
		button.disabled = not _own_mode
	for child: Node in _cards_row.get_children():
		_cards_row.remove_child(child)
		child.queue_free()
	for i in 4:
		_cards_row.add_child(_agent_card(i, instant))
	_refresh_tiles()


func _agent_card(i: int, instant := false) -> Control:
	var card := _inner_box(7.0, 6.0)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.set_meta("selected", i == _selected_agent)
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	var hex := Names.agent_id(i + 1)
	card.tooltip_text = "Agent %s – click to select" % hex
	card.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and (event as InputEventMouseButton).pressed \
				and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			_select_agent(i, true))
	card.mouse_entered.connect(func() -> void: _restyle(card, true))
	card.mouse_exited.connect(func() -> void: _restyle(card, false))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(v)
	# Mitgebrachtes Kit: dieselbe Kopfzeile in Gold (keine zusätzliche Zeile oben – die vier Karten bleiben bündig); was es
	# ist, sagen Schild und Herkunft UNTEN in der Karte
	var carried := _shows_carry(i)
	v.add_child(_label("AGENT %d" % (i + 1), 9, COL_GOLD if carried else HoloStyle.COL_TEXT_DIM.lightened(0.25), "tracked"))
	# Mods als kleines Schild RECHTS NEBEN der Kennung statt als eigene Zeile darunter: Die Zeile schob IN HAND und alle
	# Plätze von Agent 1 um ~20 px tiefer als bei 2–4 – jetzt stehen alle vier Karten bündig. Das Schild ist niedriger
	# als die 19er-Kennung (mittig), die Kopfzeile wird dadurch nicht höher.
	var id_line := HBoxContainer.new()
	id_line.add_theme_constant_override("separation", 6)
	id_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(id_line)
	var hex_label := _label(hex, 19, HoloStyle.COL_CYAN, "bold")
	hex_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	id_line.add_child(hex_label)
	var mods := _mods_line(i)
	if mods != "":
		id_line.add_child(_chip(mods, COL_BONUS, 8))
		card.tooltip_text += "\nCyber mods: " + _mods_text(i)

	var editable := _own_mode
	var ids := _shown_loadout(i)
	var weapons: Array[String] = []
	var belt: Array[String] = []
	var full := _full_arsenal(i)
	if full:
		if not ids.is_empty():
			weapons.append(str(ids[0]))
	else:
		for value: Variant in ids:
			var id := str(value)
			if Weapons.is_item(id):
				belt.append(id)
			else:
				weapons.append(id)
	# INVENTAR (Nutzer 2026-10-12: Raster wie Diablo 2, „statt Geld unten wie im Bild zeige das Gewicht an“): belegte Felder
	# und Gewicht, so eingeräumt wie im Einsatz (BriefingData.kit_info). In JEDER Karte direkt unter der Kennung – die vier
	# Karten bleiben bündig. Gelb, wenn eine Vorgabe der Mission nicht ganz hineinpasst (eine eigene Wahl kann das nicht:
	# _toggle_weapon nimmt nichts an, was keinen Platz hat); welche Stücke liegen bleiben, sagt der Tooltip der Karte.
	# Raster nach der Brust-Stufe dieses Agenten (_grid): „GRID 18/32 · 9.5 KG“ ohne Brust-Mod, „…/80“ auf Stufe 3
	var grid := _grid(i)
	var kit := BriefingData.kit_info(_kit_ids(i), grid, _shown_charges(i))
	var fits := bool(kit.get("fits", true))
	var grid_line := _label("GRID " + BriefingData.kit_numbers(kit), 9,
		HoloStyle.COL_TEXT_DIM.lightened(0.45) if fits else COL_WARN, "tracked")
	grid_line.clip_text = true
	v.add_child(grid_line)
	card.tooltip_text += "\nInventory %d×%d%s" % [grid.x, grid.y,
		" – a CHEST upgrade in a cyber lab makes it bigger" if grid != Inventory.FULL else ""]
	if not fits:
		var left_behind := PackedStringArray()
		for value: Variant in (kit.get("overflow", []) as Array):
			left_behind.append(Weapons.display_name(str(value)))
		card.tooltip_text += "\nNo room in the inventory – left behind: %s" % ", ".join(left_behind)
	v.add_child(_caption("IN HAND"))
	if weapons.is_empty():
		v.add_child(_empty_slot("EMPTY HANDS", CARD_ICON_H + 16.0))
	else:
		v.add_child(_slot(i, weapons[0], true, editable))
	var cap := int(_arm.get("max", MissionData.ARMOURY_MAX))
	if full:
		v.add_child(_caption("CARRIED"))
		v.add_child(_arsenal_slot())
	elif weapons.size() > 1 or editable:
		v.add_child(_caption("CARRIED"))
		for k in range(1, weapons.size()):
			v.add_child(_slot(i, weapons[k], false, editable))
		if editable:
			for k in range(maxi(weapons.size(), 1), cap):
				v.add_child(_empty_slot("EMPTY"))
	if not belt.is_empty():
		v.add_child(_caption("BELT"))
		var flow := HFlowContainer.new()
		flow.add_theme_constant_override("h_separation", 4)
		flow.add_theme_constant_override("v_separation", 4)
		flow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(flow)
		for id: String in belt:
			flow.add_child(_belt_chip(i, id, editable))
	if carried:
		# UNTEN, nach Waffen und Gürtel: Die Plätze oben bleiben in allen vier Karten auf derselben Höhe
		var from := _carry_from(i)
		var chip := _chip("CARRIED OVER", COL_GOLD, 8)
		chip.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		v.add_child(chip)
		var from_line := _label("FROM " + (from if from != "" else "YOUR LAST MISSION"), 8,
			COL_GOLD.lerp(HoloStyle.COL_TEXT, 0.35), "tracked")
		from_line.clip_text = true
		v.add_child(from_line)
		card.tooltip_text += "\n%s – the kit this agent brought home" % _carry_label(i)
		var left_out: Array = (_carry[i] as Dictionary).get("dropped", []) as Array
		if not left_out.is_empty():
			var names := PackedStringArray()
			for value: Variant in left_out:
				names.append(Weapons.display_name(str(value)))
			card.tooltip_text += "\nNo room in this inventory for: %s" % ", ".join(names)
	_restyle(card, false)
	if instant:
		card.show_now()
	return card


## Mods des Agenten aus dem Profil als Kürzel fürs Schild in der Kopfzeile ("MOD C1 L2"); "" = keine (oder kein
## Profil). Ab drei Körperteilen nur noch die Zahl ("MODS 4") – neben der Kennung ist Platz für etwa neun Zeichen,
## die Einzelheiten stehen im Tooltip der Karte.
func _mods_line(i: int) -> String:
	if not _use_profile:
		return ""
	var parts := PackedStringArray()
	for part: String in Shop.PARTS:
		var level := Profiles.mod_level(_profile, i, part)
		if level > 0:
			parts.append("%s%d" % [str(PART_LETTERS.get(part, part.left(1).to_upper())), level])
	if parts.is_empty():
		return ""
	return "MOD " + " ".join(parts) if parts.size() <= 2 else "MODS %d" % parts.size()


func _mods_text(i: int) -> String:
	var parts := PackedStringArray()
	for part: String in Shop.PARTS:
		var level := Profiles.mod_level(_profile, i, part)
		if level > 0:
			parts.append("%s %d" % [part.to_upper(), level])
	return ", ".join(parts)


func _caption(text: String) -> HoloLabel:
	return _label(text, 8, HoloStyle.COL_TEXT_DIM, "tracked")


## Platz in der Agentenkarte: Waffensymbol, darunter der Name; eigene Ausrüstung: ✕ nimmt sie weg, Klick auf einen
## Platz ohne Hand nimmt die Waffe in die Hand (wandert nach vorn).
func _slot(agent: int, id: String, hand: bool, editable: bool) -> Control:
	var slot := PanelContainer.new()
	var edge := HoloStyle.COL_CYAN if hand else Color(HoloStyle.COL_PANEL_LINE, 0.55)
	slot.add_theme_stylebox_override("panel", _slot_style(edge))
	slot.mouse_filter = Control.MOUSE_FILTER_STOP if editable and not hand else Control.MOUSE_FILTER_PASS
	slot.tooltip_text = "%s\n%s" % [Weapons.display_name(id), BriefingData.stat_line(id)]
	if editable and not hand:
		slot.tooltip_text += "\nClick to take it in hand"
		slot.gui_input.connect(func(event: InputEvent) -> void:
			if event is InputEventMouseButton and (event as InputEventMouseButton).pressed \
					and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
				slot.accept_event()
				_select_agent(agent)
				_take_in_hand(agent, id))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 1)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot.add_child(v)
	var icon := TextureRect.new()
	icon.texture = _icon(id)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon.custom_minimum_size = Vector2(0.0, CARD_ICON_H)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(icon)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 2)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(row)
	var name_label := _label(Weapons.short_name(id).to_upper(), 10, HoloStyle.COL_WHITE if hand else HoloStyle.COL_TEXT)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.clip_text = true
	row.add_child(name_label)
	if editable:
		row.add_child(_remove_button(agent, id))
	return slot


func _remove_button(agent: int, id: String) -> Button:
	var remove := Button.new()
	remove.text = "✕"
	remove.flat = true
	remove.focus_mode = Control.FOCUS_NONE
	remove.tooltip_text = "Remove " + Weapons.display_name(id)
	remove.custom_minimum_size = Vector2(16.0, 14.0)
	remove.add_theme_font_size_override("font_size", 10)
	remove.add_theme_color_override("font_color", COL_FAIL)
	remove.add_theme_color_override("font_hover_color", HoloStyle.COL_WHITE)
	var pad := StyleBoxEmpty.new()
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		remove.add_theme_stylebox_override(state, pad)
	remove.pressed.connect(_remove_weapon.bind(agent, id))
	return remove


## Leerer Platz. Freie Tragplätze sind flach (EMPTY_SLOT_H): Sie zeigen nur, wie viel noch geht – in voller Höhe
## schoben vier davon die Waffenkammer aus dem Bild. Die leere Hand behält die volle Höhe (Reihe bleibt bündig).
func _empty_slot(text: String, height := EMPTY_SLOT_H) -> Control:
	var slot := PanelContainer.new()
	slot.add_theme_stylebox_override("panel", _slot_style(Color(HoloStyle.COL_PANEL_LINE, 0.25), Color(0, 0, 0, 0), 1.0))
	slot.custom_minimum_size = Vector2(0.0, height)
	slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var label := _label(text, 9, Color(HoloStyle.COL_TEXT_DIM, 0.75), "tracked")
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	slot.add_child(label)
	return slot


## Platz einer leeren Missionsliste: Der Agent trägt alles wie im freien Spiel – das als 29 Plätze zu zeigen wäre Unsinn
func _arsenal_slot() -> Control:
	var slot := PanelContainer.new()
	slot.add_theme_stylebox_override("panel", _slot_style(Color(HoloStyle.COL_CYAN, 0.6), Color(0.0, 0.1, 0.12, 0.45), 4.0))
	slot.custom_minimum_size = Vector2(0.0, CARD_ICON_H + 16.0)
	slot.tooltip_text = "As in free roam: every weapon that fits the inventory, light to heavy, plus all belt items"
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 0)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot.add_child(v)
	var head := _label(BriefingData.FULL_ARSENAL, 11, HoloStyle.COL_CYAN, "bold")
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(head)
	var sub := _label("EVERY WEAPON & ITEM", 8, HoloStyle.COL_TEXT_DIM.lightened(0.2), "tracked")
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(sub)
	return slot


func _belt_chip(agent: int, id: String, editable: bool) -> Control:
	var chip := PanelContainer.new()
	chip.add_theme_stylebox_override("panel", _slot_style(Color(COL_ITEM, 0.7), Color(COL_ITEM, 0.12), 1.0))
	chip.tooltip_text = "%s\n%s" % [Weapons.display_name(id), BriefingData.stat_line(id)]
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 2)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chip.add_child(row)
	var text := Weapons.short_name(id).to_upper()
	# Mitgebrachtes Kit: die Ladungen, mit denen er heimkam (nicht nachgefüllt)
	var charges := _shown_charges(agent)
	if charges.has(id):
		text += " ×%d" % int(charges[id])
		chip.tooltip_text += "\n%d charges left – carried over" % int(charges[id])
	row.add_child(_label(text, 9, COL_ITEM))
	if editable:
		row.add_child(_remove_button(agent, id))
	return chip


## Verfügbare Ausrüstung mit den Nummern ihrer Träger.
func _weapon_tile(entry: Dictionary) -> Control:
	var id := str(entry.get("id", ""))
	var tile := _inner_box(8.0, 4.0)
	tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tile.custom_minimum_size = Vector2(0.0, 46.0)
	tile.mouse_filter = Control.MOUSE_FILTER_STOP
	tile.tooltip_text = "%s\n%s" % [str(entry.get("name", id)), str(entry.get("text", ""))]
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tile.add_child(row)
	var icon := TextureRect.new()
	icon.texture = _icon(id)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon.custom_minimum_size = TILE_ICON
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(icon)
	var text := VBoxContainer.new()
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.alignment = BoxContainer.ALIGNMENT_CENTER
	text.add_theme_constant_override("separation", 0)
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(text)
	var name_label := _label(str(entry.get("short", entry.get("name", id))).to_upper(), 12, HoloStyle.COL_WHITE)
	name_label.clip_text = true
	text.add_child(name_label)
	var stats := _label(str(entry.get("stats", "")), 9, HoloStyle.COL_TEXT_DIM.lightened(0.2))
	stats.clip_text = true
	text.add_child(stats)
	var side := VBoxContainer.new()
	side.alignment = BoxContainer.ALIGNMENT_CENTER
	side.add_theme_constant_override("separation", 2)
	side.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(side)
	if bool(entry.get("item", false)):
		side.add_child(_chip("BELT", COL_ITEM, 8))
	var carriers := _label("", 10, HoloStyle.COL_CYAN, "bold")
	carriers.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	side.add_child(carriers)
	tile.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and (event as InputEventMouseButton).pressed \
				and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			_toggle_weapon(id))
	tile.mouse_entered.connect(func() -> void:
		tile.set_meta("hover", true)
		_style_tile(id))
	tile.mouse_exited.connect(func() -> void:
		tile.set_meta("hover", false)
		_style_tile(id))
	_tiles[id] = {"panel": tile, "carriers": carriers, "name": name_label}
	return tile


func _refresh_tiles() -> void:
	for id: Variant in _tiles:
		_style_tile(str(id))


## Kachel einfärben: beim gewählten Agenten ausgerüstet = gewählt (Cyan); rechts die Nummern aller Träger. Bei der
## Missionsausrüstung blass – angeklickt erklärt die Fußzeile, wie man selbst wählt. Nicht Besessenes noch blasser.
func _style_tile(id: String) -> void:
	if not _tiles.has(id):
		return
	var parts: Dictionary = _tiles[id]
	var tile: Control = parts["panel"]
	var hover := tile.has_meta("hover") and bool(tile.get_meta("hover"))
	var owned := _is_owned(id)
	var mine := _own_mode and (_own[_selected_agent] as Array).has(id)
	var state := "selected" if mine else ("hover" if hover and _own_mode and owned else "normal")
	_card_state(tile, state)
	var alpha := 1.0 if _own_mode else 0.55
	if not owned:
		alpha = 0.42
	tile.modulate = Color(1, 1, 1, alpha)
	var who := PackedStringArray()
	for i in 4:
		if (_shown_loadout(i) as Array).has(id) and not _full_arsenal(i):
			who.append(str(i + 1))
	(parts["carriers"] as HoloLabel).text = " ".join(who)


func _select_agent(i: int, by_click := false) -> void:
	_selected_agent = i
	for k in _cards_row.get_child_count():
		var card := _cards_row.get_child(k) as Control
		card.set_meta("selected", k == i)
		_restyle(card, false)
	_refresh_tiles()
	_sticky = [Names.agent_id(i + 1)]
	_highlight(_sticky)
	if by_click:
		HoloSounds.play(HoloSounds.MAP_HIGHLIGHT)


func _toggle_weapon(id: String) -> void:
	if not _is_owned(id) or not bool(_arm.get("choose", true)):
		return
	if not _own_mode:
		_flash("SWITCH TO OWN LOADOUT TO CHANGE WEAPONS", true)
		return
	var list: Array = _own[_selected_agent]
	if list.has(id):
		list.erase(id)
		HoloSounds.play(HoloSounds.CANCEL, -6.0)
	else:
		if Weapons.is_item(id):
			var belt := 0
			for value: Variant in list:
				if Weapons.is_item(str(value)):
					belt += 1
			var belt_cap := int(_arm.get("belt_max", Config.MEDIKIT_CARRY_MAX))
			if belt >= belt_cap:
				_flash("BELT FULL – %d ITEMS PER AGENT" % belt_cap, true)
				return
		else:
			var count := 0
			for value: Variant in list:
				if not Weapons.is_item(str(value)):
					count += 1
			var cap := int(_arm.get("max", MissionData.ARMOURY_MAX))
			if count >= cap:
				_flash("MAX %d WEAPONS PER AGENT – REMOVE ONE FIRST" % cap, true)
				return
			# INVENTAR (Nutzer 2026-10-12: „Waffen haben eine gewisse Größe“): Was mit dem Rest nicht ins Raster DIESES Agenten
			# passt (_grid: Brust-Stufe, 8 x 4 bis 10 x 8), nimmt die Waffenkammer gar nicht erst an – im Einsatz bliebe es sonst
			# stillschweigend im Lager (agent.set_loadout räumt nur ein, was Platz hat). Geprüft wie dort eingeräumt wird.
			var grid := _grid(_selected_agent)
			if not Inventory.fits_all(list + [id], grid):
				if grid != Inventory.FULL:
					_flash("NO ROOM FOR THE %s – REMOVE A WEAPON OR GET A CHEST UPGRADE" % Weapons.short_name(id).to_upper(), true)
				else:
					_flash("NO ROOM IN INVENTORY FOR THE %s – REMOVE A WEAPON FIRST" % Weapons.short_name(id).to_upper(), true)
				return
		list.append(id)
		_play_select(id)
	_queue_refresh()


func _remove_weapon(agent: int, id: String) -> void:
	if not _own_mode:
		return
	(_own[agent] as Array).erase(id)
	HoloSounds.play(HoloSounds.CANCEL, -6.0)
	_queue_refresh()


## Waffe nach vorn: die erste Waffe der Liste ist die in der Hand (mission_runner._place_squad)
func _take_in_hand(agent: int, id: String) -> void:
	var list: Array = _own[agent]
	if not list.has(id):
		return
	list.erase(id)
	list.insert(0, id)
	_play_select(id)
	_queue_refresh()


## Zurück auf den Anfang: die Vorgabe der Mission – ein Agent mit mitgebrachtem Kit zurück auf DIESES Kit (ein Klick soll
## nie verdiente Waffen kosten)
func _reset_own() -> void:
	for i in 4:
		_own[i] = ((_carry[i] as Dictionary)["ids"] as Array).duplicate() if _carried_slot(i) else _own_default(i)
	# Menü-Prüfung 2026-11-16: zurück auf den Anfang heißt auch: das Missionsgerät wieder dazu
	_gear_slot = -1
	_add_mission_gear()
	_queue_refresh()
	if _any_carry():
		_flash("BACK TO THE MISSION LOADOUT  ·  CARRIED-OVER KITS RESTORED")
	else:
		_flash("ALL AGENTS BACK TO THE MISSION LOADOUT" + ("  ·  OWNED WEAPONS ONLY" if _use_profile else ""))


## Jeder bekommt die Liste, gestutzt auf SEIN Raster (_grid – ein Agent ohne Brust-Mod trägt weniger als einer mit Stufe 3):
## hintere Stücke fallen weg, nie die Waffe in der Hand (BriefingData.fit_to_grid).
func _same_for_all() -> void:
	var source: Array = (_own[_selected_agent] as Array).duplicate()
	var trimmed := false
	for i in 4:
		var fitted := BriefingData.fit_to_grid(source, _grid(i))
		trimmed = trimmed or fitted.size() < source.size()
		_own[i] = fitted
	_queue_refresh()
	_flash("AGENT %s'S LOADOUT GIVEN TO ALL FOUR%s" % [Names.agent_id(_selected_agent + 1),
		"  ·  TRIMMED WHERE THE INVENTORY IS SMALLER" if trimmed else ""])


## Originale Waffenansage beim Ausrüsten – dieselben Dateien wie die Waffenauswahl im Spiel
func _play_select(id: String) -> void:
	var stream := AudioLoader.load_stream(Weapons.select_sound_path(id))
	if stream == null or not _sfx.is_inside_tree():
		return
	_sfx.stream = AudioLoader.once(stream)
	_sfx.play()


func _icon(id: String) -> Texture2D:
	if not _icons.has(id):
		_icons[id] = TextureLoader.load_texture(Weapons.icon_path(id)) if Weapons.has(id) else null
	return _icons[id]


## Ausrüstung, die accepted mitbringt: vier Listen. MISSION LOADOUT (oder keine Wahl): die Vorgaben – ein Platz mit
## leerer Missionsliste bleibt LEER, so behält er "alles wie im freien Spiel" (agent.set_loadout). OWN LOADOUT: die
## eigene Wahl; ein ganz leerer Agent bekäme mit [] aber den ganzen Katalog statt nichts – er behält dann die Vorgabe
## (die Fußzeile sagt das vorher).
## MITGEBRACHTES KIT: Ein Platz, der sein Kit zeigt (_shows_carry – auch bei fester Waffenkammer), nimmt es mit; dazu je
## Gürtelstück, das er noch trägt, seine heimgebrachten Ladungen als Marke "charges:<id>:<n>" (BriefingData.charges_token) –
## mission_runner._place_squad liest sie mit BriefingData.belt_charges und setzt agent.ammo, agent.set_loadout übergeht sie.
func _result_loadout() -> Array:
	var out: Array = []
	for i in 4:
		var own: Array = _own[i] if i < _own.size() else []
		if (_own_mode or _shows_carry(i)) and not own.is_empty():
			var ids: Array = own.duplicate()
			var charges := _shown_charges(i)
			for id: Variant in charges:
				if ids.has(str(id)):
					ids.append(BriefingData.charges_token(str(id), int(charges[id])))
			out.append(ids)
		elif _is_free(i):
			out.append([])
		else:
			out.append((_defaults[i] as Array).duplicate() if _defaults[i] is Array else [])
	return out


static func load_saved_loadout() -> Array:
	var cfg := ConfigFile.new()
	if cfg.load(LOADOUT_CFG) != OK:
		return []
	var value: Variant = cfg.get_value(LOADOUT_SECTION, LOADOUT_KEY, [])
	if not (value is Array) or (value as Array).size() != 4:
		return []
	return value


static func save_loadout(agents: Array) -> void:
	var clean: Array = []
	for value: Variant in agents:
		var ids: Array = []
		if value is Array:
			for id: Variant in (value as Array):
				ids.append(str(id))
		clean.append(ids)
	var cfg := ConfigFile.new()
	cfg.load(LOADOUT_CFG)   # fehlt die Datei, bleibt cfg leer – kein Fehler
	cfg.set_value(LOADOUT_SECTION, LOADOUT_KEY, clean)
	cfg.save(LOADOUT_CFG)


# ==============================================================================
#  REITER, KARTE, FUSSZEILE
# ==============================================================================

## Reiter zeigen. animate: Die Kästen des neuen Reiters baut der Projektor neu auf, kurze Beschriftungen tippen neu ein
## (beim ersten Zeigen im Aufbau nicht – da staffelt die Bühne alles zusammen).
func _select_tab(id: String, animate := true) -> void:
	if not _pages.has(id):
		return
	var changed := id != _current_tab
	_current_tab = id
	for key: Variant in _pages:
		(_pages[key] as Control).visible = key == id
		(_tab_buttons[key] as HoloButton).set_pressed_no_signal(key == id)
	match id:
		"targets":
			if _selected_dossier < 0 and _scan_card != null and is_instance_valid(_scan_card):
				_sticky = _scan_ids.duplicate()   # die Scan-Karte bleibt gewählt
			elif _selected_dossier < 0 and not _dossier_cards.is_empty():
				_select_dossier(0)
			else:
				_select_dossier(_selected_dossier)
		"equip":
			_sticky = [Names.agent_id(_selected_agent + 1)]
		_:
			_sticky = []
	_highlight(_sticky)
	if animate and changed:
		_animate_page(_pages[id])


## Neuer Reiter: seine Holo-Kästen gestaffelt neu aufbauen (die Bühne kennt die Verschachtelung), Beschriftungen direkt
## im Inhaltskasten neu eintippen. Nur, wenn der Inhaltskasten selbst schon steht – sonst übernimmt dessen Aufbau.
func _animate_page(page: Control) -> void:
	if _stage == null or not is_instance_valid(_stage) or _deck == null or not _deck.has_appeared():
		return
	# Viele Kästen (EQUIP: gut 30 Kacheln) dichter staffeln: Die ganze Seite steht nach gut einer Sekunde
	var count := 0
	for node: Node in page.find_children("*", "", true, false):
		if node.has_method("holo_frame") and (node as CanvasItem).is_visible_in_tree():
			count += 1
	_stage.appear_all(page, 0.0, minf(INNER_STAGGER, STAGGER_SPAN / float(maxi(count, 1))))
	var delay := 0.0
	for node: Node in page.find_children("*", "", true, false):
		if not node.has_method("type_in") or node == _type_label or not (node as CanvasItem).is_visible_in_tree():
			continue
		if str(node.get("text")).length() > RETYPE_MAX or _frame_of(node) != _deck:
			continue
		node.call("type_in", delay)
		delay += 0.02


## Nächster Holo-Rahmen über node (Kasten oder Knopf), null = keiner
static func _frame_of(node: Node) -> Node:
	var walk := node.get_parent()
	while walk != null:
		if walk.has_method("holo_frame"):
			return walk
		walk = walk.get_parent()
	return null


func _step_tab(step: int) -> void:
	if _tab_order.is_empty():
		return
	var index := maxi(_tab_order.find(_current_tab), 0)
	_select_tab(_tab_order[posmod(index + step, _tab_order.size())])
	HoloSounds.play(HoloSounds.HIGHLIGHT)


func _highlight(ids: Array) -> void:
	if _map != null:
		_map.highlight_things(ids)


## Kurzer Hinweis in der Fußzeile (tippt ein); danach stehen dort wieder die Warnungen (Agent ohne Waffe). error: mit
## dem Fehlerton der Waffenkammer (weapon_sell.wav)
func _flash(text: String, error := false) -> void:
	_flash_left = FLASH_TIME
	if _warn != null:
		_warn.color = COL_WARN
		_warn.set_text(text, true)
	if error:
		HoloSounds.play(HoloSounds.WEAPON_SELL)


func _update_warning() -> void:
	_update_gear_notes()
	if _warn == null or _flash_left > 0.0:
		return
	var parts := PackedStringArray()
	# Menü-Prüfung 2026-11-16: fehlt das Gerät, das die Ziele verlangen, steht das vorn – in jeder Ansicht (MISSION/OWN)
	if _gear_missing():
		parts.append(_gear_notice())
	if _own_mode:
		for i in 4:
			var armed := false
			for value: Variant in (_own[i] as Array):
				if not Weapons.is_item(str(value)):
					armed = true
			if not armed:
				var text := "AGENT %s HAS NO WEAPON" % Names.agent_id(i + 1)
				if (_own[i] as Array).is_empty():
					text += " – MISSION LOADOUT WILL BE USED"
				parts.append(text)
	_warn.color = COL_WARN
	_warn.text = "   ·   ".join(parts)


# ==============================================================================
#  EINGABE, TON, ABLAUF
# ==============================================================================

func _input(event: InputEvent) -> void:
	# Loslassen des Klicks, der den Aufbau übersprang: Die Sperre fällt erst NACH dieser Eingabe (deferred) – der Knopf unter
	# dem Zeiger meldet pressed beim Loslassen, also gleich danach in derselben Verteilung, und soll sie noch sehen
	if _skip_click_ms >= 0 and event is InputEventMouseButton and not (event as InputEventMouseButton).pressed \
			and not _is_wheel(event as InputEventMouseButton):
		_end_skip_click.call_deferred()
	if _done or _ui == null or not is_visible_in_tree():
		return
	if event is InputEventKey:
		var key := event as InputEventKey
		if not key.pressed or key.echo:
			return
		if key.keycode == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			HoloSounds.play(HoloSounds.CANCEL)
			_back()
			return
		if _build_pending():
			# Erste Taste im Aufbau: alles sofort zeigen – Enter schickt so nie los, bevor man etwas gesehen hat
			get_viewport().set_input_as_handled()
			_skip_build()
			return
		if _typing:
			# Jede Taste zeigt den Text sofort ganz – auch Enter, damit niemand beim Lesen versehentlich losschickt
			get_viewport().set_input_as_handled()
			_finish_typing()
			return
		match key.keycode:
			KEY_ENTER, KEY_KP_ENTER:
				get_viewport().set_input_as_handled()
				HoloSounds.play(HoloSounds.BUTTON)
				_accept()
			KEY_TAB:
				get_viewport().set_input_as_handled()
				_step_tab(-1 if key.shift_pressed else 1)
			KEY_LEFT:
				get_viewport().set_input_as_handled()
				_step_tab(-1)
			KEY_RIGHT:
				get_viewport().set_input_as_handled()
				_step_tab(1)
	elif event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		# Nicht verbrauchen: derselbe Klick darf auch einen Reiter wählen. ABER (Menü-Prüfung 2026-11-16): Nach _skip_build sind
		# alle Rahmen sofort bedienbar – die Holo-Knöpfe schlucken ihn dann NICHT mehr selbst, und ein Klick auf die Fläche des
		# noch unsichtbaren ACCEPT startete die Mission. Darum: über ACCEPT/BACK verbraucht (kein Knopfton), und die Sperre
		# _skip_click_ms hält beide still, bis die Maustaste wieder oben ist.
		if _build_pending():
			_skip_build()
			if not _is_wheel(event as InputEventMouseButton):
				_skip_click_ms = Time.get_ticks_msec()
				if _over_footer_button():
					get_viewport().set_input_as_handled()
		elif _typing:
			_finish_typing()


static func _is_wheel(event: InputEventMouseButton) -> bool:
	return event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_LEFT,
		MOUSE_BUTTON_WHEEL_RIGHT]


## Liegt der Mauszeiger über ACCEPT oder BACK?
func _over_footer_button() -> bool:
	for button: HoloButton in [_accept_button, _back_button]:
		if button != null and is_instance_valid(button) and button.is_visible_in_tree() \
				and button.get_global_rect().has_point(button.get_global_mouse_position()):
			return true
	return false


## Steht der Bildschirm noch im Aufbau? (ACCEPT ist der letzte große Rahmen der Staffelung)
func _build_pending() -> bool:
	return _accept_button != null and is_instance_valid(_accept_button) and _accept_button.is_visible_in_tree() \
		and not _accept_button.has_appeared()


## Aufbau überspringen: jeder sichtbare Rahmen sofort ganz da, Schrift darin fertig (auch der Lagetext)
func _skip_build() -> void:
	if _ui == null:
		return
	for node: Node in _ui.find_children("*", "", true, false):
		if not node.has_method("holo_frame") or not node.has_method("show_now"):
			continue
		if (node as CanvasItem).is_visible_in_tree() and not bool(node.call("is_shown")):
			node.call("show_now")
	if _warn != null:
		_warn.finish()
	_finish_typing()


func _finish_typing() -> void:
	_typing = false
	if _type_label != null and is_instance_valid(_type_label):
		_type_label.finish()


func _on_text_typed() -> void:
	_typing = false


func _process(delta: float) -> void:
	_clock += delta
	if _audio_wait or _voice_wait:
		_poll_audio()
	if _music.playing:
		_music_gain = minf(_music_gain + delta * MUSIC_FADE_RATE, 0.0)
		var duck := MUSIC_DUCK_DB if _voice.playing else 0.0
		_music.volume_db = _music_db + _music_gain - duck
	if _flash_left > 0.0:
		_flash_left -= delta
		if _flash_left <= 0.0:
			_update_warning()
	_overlay_redraw -= delta
	if _overlay_redraw <= 0.0:
		_overlay_redraw = 1.0 / OVERLAY_HZ
		for i in range(_animated.size() - 1, -1, -1):
			var overlay := _animated[i]
			if not is_instance_valid(overlay):
				_animated.remove_at(i)
			elif overlay.is_visible_in_tree():
				overlay.queue_redraw()


## Musik (Schleife, eingeblendet) und Sprecher des Haupttexts (einmal) starten – erst im Baum möglich. Dazu der
## Brief-Ton beim Öffnen. MENÜ-PRÜFUNG 2026-11-16: Über NEXT MISSION entsteht das Briefing schon im _ready des Menüs, hinter
## dem Vorhang – Ansage und Sprecher liefen, bevor ein Bild zu sehen war. Jetzt warten Musik und Brief-Ton, bis der Vorhang
## oben ist (bzw. sich hebt), der Sprecher zusätzlich, bis die Seite aufgebaut ist (_poll_audio, jedes Bild in _process).
func _start_audio() -> void:
	_audio_pending = false
	_audio_wait = true
	_voice_wait = false
	_poll_audio()


func _poll_audio() -> void:
	if _done or not is_inside_tree():
		return
	if _audio_wait and not TransitionCurtain.is_down(get_tree()):
		_audio_wait = false
		_voice_wait = true
		_begin_music()
	if _voice_wait and not _build_pending():
		_voice_wait = false
		_begin_voice()


func _begin_music() -> void:
	var music_path := str(_summary.get("music", "")).strip_edges()
	var has_music := false
	if music_path != "":
		var stream := AudioLoader.load_stream(music_path)
		if stream != null:
			# KOPIE schleifen: load() liefert importierte Dateien als geteilte Ressource (siehe AudioLoader.looped_copy)
			_music.stream = AudioLoader.looped_copy(stream)
			_music_db = float(_summary.get("music_volume", 0.0))
			_music_gain = -MUSIC_FADE_DB
			_music.volume_db = _music_db + _music_gain
			_music.play()
			has_music = true
	# Eigene Musik des Briefings: die Umgebungsschleife der Bühne schweigt so lange (zwei Schleifen übereinander)
	if has_music:
		_set_stage_ambient(false)
	elif _ambient_saved:
		_set_stage_ambient(_ambient_before)
	if not _opened:
		_opened = true
		_play_open_sound(str(_summary.get("voice", "")).strip_edges() != "")


## Sprecher des Haupttexts – erst, wenn die Seite steht (_poll_audio)
func _begin_voice() -> void:
	var voice_path := str(_summary.get("voice", "")).strip_edges()
	if voice_path != "" and _voice_button != null and is_instance_valid(_voice_button) and _voice_key == "":
		_toggle_voice("narration", voice_path, float(_summary.get("voice_volume", 0.0)), _voice_button, _voice_idle)


## Brief-Ton beim Öffnen. options.mail: "auto" = mail.wav, bei einer nie gespielten Mission danach die Ansage „new mail“
## (nicht über einen Sprecher des Autors hinweg); "mail" = genau dieser Ton; "new" (NEXT MISSION) = die Ansage „new mail“ –
## seit der Menü-Prüfung 2026-11-16 wie "auto" nie über einen Sprecher: Hat die Mission einen, nur mail.wav; "none" = keiner.
## Ohne Angabe gilt "auto" auf der eigenen Bühne (Editor-Vorschau) – in einer fremden Bühne spielt das Menü den Ton selbst
## (es weiß, ob die Post neu hereinkommt), doppelt klänge er wie ein Echo.
func _play_open_sound(narrated: bool) -> void:
	var mode := str(_options.get("mail", "none" if _stage_given else "auto")).strip_edges().to_lower()
	match mode:
		"auto":
			HoloSounds.play(HoloSounds.MAIL)
			if _new_mission and not narrated:
				get_tree().create_timer(NEW_MAIL_DELAY).timeout.connect(_play_new_mail)
		"mail":
			HoloSounds.play(HoloSounds.MAIL)
		"new":
			if narrated:
				HoloSounds.play(HoloSounds.MAIL)
			else:
				HoloSounds.play_new_mail()


func _play_new_mail() -> void:
	if not _done and is_inside_tree() and not _voice.playing:
		HoloSounds.play_new_mail()


## Sprachspur an/aus. Es spricht immer nur eine (Haupttext oder eine INTEL-Seite); der Knopf zeigt ■ STOP, solange sie läuft.
func _toggle_voice(key: String, path: String, volume_db: float, button: HoloButton, idle_text: String) -> void:
	if _voice_key == key and _voice.playing:
		_stop_voice()
		return
	_stop_voice()
	var stream := AudioLoader.load_stream(path)
	if stream == null:
		_flash("AUDIO FILE NOT FOUND", true)
		return
	if not _voice.is_inside_tree():
		return
	_voice.stream = AudioLoader.once(stream)
	_voice.volume_db = volume_db
	_voice.play()
	_voice_key = key
	_voice_button = button
	_voice_idle = idle_text
	button.text = "■  STOP"


func _stop_voice() -> void:
	_voice.stop()
	_on_voice_finished()


func _on_voice_finished() -> void:
	if _voice_button != null and is_instance_valid(_voice_button):
		_voice_button.text = _voice_idle
	_voice_key = ""


## ANNEHMEN: eigene Ausrüstung merken – mit Profil in profile.agents[i].loadout (gespeichert), sonst in
## user://loadout.cfg – und das Ergebnis melden. Kein Verbindungston hier: den spricht gleich der Verbindungsschirm.
func _accept() -> void:
	if _done:
		return
	_done = true
	_accepted = true
	_drafts.erase(_draft_key())   # angenommen: ab jetzt gilt das Gespeicherte (Menü-Prüfung 2026-11-16)
	if _own_mode and bool(_arm.get("choose", true)):
		if _use_profile:
			# Das aktive Profil frisch holen (dasselbe Dictionary, solange niemand den Nutzer gewechselt hat)
			var profile := Profiles.active()
			if not profile.is_empty() and str(profile.get("id", "")) == str(_profile.get("id", "")):
				if not Profiles.set_loadouts(profile, _own):
					push_warning("Briefing: eigene Ausrüstung ließ sich nicht im Profil speichern")
		else:
			save_loadout(_own)
	accepted.emit(_result_loadout())


func _back() -> void:
	if _done:
		return
	_done = true
	_keep_draft()   # Menü-Prüfung 2026-11-16: Umrüsten geht bei BACK nicht mehr verloren (_drafts)
	_stop_voice()
	_restore_stage()
	back.emit()


# ==============================================================================
#  ENTWURF DER EIGENEN AUSRÜSTUNG (Menü-Prüfung 2026-11-16)
# ==============================================================================

## Die eigene Ausrüstung, wie sie beim Verlassen ohne ACCEPT stand (BACK, Esc) – je Profil und
## Mission nur im Speicher (statisch: überlebt den Neuaufbau der Seite, den das Hauptmenü bei jeder Rückkehr macht), nie im
## Profil; gespeichert wird weiter nur mit ACCEPT. Er gilt, solange das Profil seine Agenten nicht geändert hat (_draft_stamp:
## ein Sieg bringt neue Kits, ein Brust-Ausbau ein anderes Raster, ACCEPT einer anderen Mission neue Ausrüstungen); ein
## Profilwechsel verwirft alle Entwürfe (_restore_draft). Neu Gekauftes gilt beim Neuaufbau ohnehin als besessen (_init_profile).
func _draft_key() -> String:
	return "%s|%s" % [str(_profile.get("id", "")) if _use_profile else "", _key]


## Den Entwurf nur ungültig machen, wenn sich Ausrüstung, Kit oder Raster geändert haben.
func _draft_stamp() -> String:
	if not _use_profile:
		return ""
	var parts: Array = []
	for i in 4:
		parts.append([Profiles.loadout(_profile, i), Profiles.carry(_profile, i), Profiles.mod_level(_profile, i, "chest")])
	return str(parts).md5_text()


func _keep_draft() -> void:
	if bool(_options.get("editor", false)) or _key == "" or _own.size() != 4 or _accepted:
		return
	_drafts[_draft_key()] = {"stamp": _draft_stamp(), "own": _own.duplicate(true), "own_mode": _own_mode,
		"gear_slot": _gear_slot, "selected": _selected_agent}


## Entwurf dieser Mission übernehmen (true) – vorher die anderer Nutzer verwerfen
func _restore_draft() -> bool:
	if bool(_options.get("editor", false)) or _key == "":
		return false
	var prefix := (str(_profile.get("id", "")) if _use_profile else "") + "|"
	for key: Variant in _drafts.keys():
		if not str(key).begins_with(prefix):
			_drafts.erase(key)
	var draft: Variant = _drafts.get(_draft_key())
	if not (draft is Dictionary):
		return false
	var d: Dictionary = draft
	var own: Variant = d.get("own")
	if str(d.get("stamp", "")) != _draft_stamp() or not (own is Array) or (own as Array).size() != 4:
		_drafts.erase(_draft_key())
		return false
	_own.clear()
	for value: Variant in (own as Array):
		_own.append((value as Array).duplicate() if value is Array else [])
	if bool(_arm.get("choose", true)):
		_own_mode = bool(d.get("own_mode", _own_mode))
	_gear_slot = int(d.get("gear_slot", -1))
	_selected_agent = clampi(int(d.get("selected", 0)), 0, 3)
	return true
