extends RefCounted
## holo_style.gd – FARBEN, SCHRIFTEN, ZEITEN UND MASSE DES HOLO-PROJEKTORMENÜS (Nutzerwunsch 2026-10-05: „das Menü ist
## grafisch wie ein PROJEKTOR aufgebaut“). Eine Stelle für alles, was holo_frame / holo_box / holo_button / holo_label /
## holo_list / holo_entry / holo_stage gemeinsam zeichnen – lägen die Werte verstreut, liefe der Look nach der zweiten
## Änderung auseinander (dieselbe Begründung wie sw_chrome.gd fürs HUD).
##
## DIE FARBEN SIND DIE DES ORIGINALS, nicht geraten: gelesen aus der Palette S-PROJ.PAL des Holomenü-Musters
## (Downloads/holomenu_alpha_sample_v0_10) an den Indizes, die bflib_mitctr.c benutzt – Kasten Rand 247 (Flieder),
## Füllung 56 (Violett, über die Geistertabelle zu 50 % gemischt), Knopf Rand 174 (Cyan), Füllung 243 (Petrol), und die
## Farbtabelle text_colours (bflib_texts.c) für die einlaufende Schriftspitze: 174 → 175 → 176 → 50, also Cyan über
## helles Cyan bis Weiß an der vordersten Stelle.
##
## ÖFFENTLICH
##   Farben COL_*, Zeiten PHASE_TIME / STAGGER / VANISH_TIME / CONTENT_FADE, Maße LINE_W, BEAM_W, CHAMFER, SWEEP_LAG …
##   static func font(kind := "body") -> Font        "body" | "bold" | "tracked" | "title" (gesperrt + kräftig)
##   static func theme() -> Theme                    Godot-Standardelemente (Slider, Häkchen, Auswahl, Bildlauf,
##                                                   Eingabe, Tooltip) im Holo-Look – an die Wurzel einer Seite hängen
##   static func accent_of(value: Variant) -> Color  Akzent eines Rahmens: Color = diese Farbe, true = PRIMÄR (hell),
##                                                   false/null = keiner (Color(0,0,0,0))
##   static func lead_color(i: int, lead: int, cyan := true) -> Color   Farbe des i-ten Zeichens der Schriftspitze
##   static func field_box(focus := false) -> StyleBoxFlat               Eingabefeld (holo_entry, theme)
##   static func backdrop_fill(color, alpha, button := false) -> Color   Füllung direkt über dem Hintergrund (dichter)
##   static func backdrop_material() -> ShaderMaterial                    Hintergrund-Shader (Zurücknehmen, Balken)
##   static func add_scroll_fade(scroll: ScrollContainer, color := COL_SCROLL_FADE, height := SCROLL_FADE_HEIGHT,
##                               cue_color := COL_CYAN) -> Node2D
##                         Bildlauf-Hinweis: Verlauf + Winkel oben/unten, nur solange dort noch Inhalt liegt (siehe
##                         holo_scroll_fade.gd). Doppelt aufrufen schadet nicht: es gibt den vorhandenen zurück und
##                         übernimmt Farbe/Höhe. HoloList hat ihn schon von sich aus.

## --- Kasten (Panel) ----------------------------------------------------------------------------------
const COL_PANEL_LINE := Color(0.659, 0.533, 0.988)      # Palette 247 (168,136,252) – Flieder
const COL_PANEL_FILL := Color(0.329, 0.141, 0.722)      # Palette 56 (84,36,184) – Violett, gemischt
const PANEL_FILL_ALPHA := 0.5                           # Geistertabelle des Originals: halb und halb
## --- Knopf ---------------------------------------------------------------------------------------------
const COL_BUTTON_LINE := Color(0.0, 0.988, 0.988)       # Palette 174 (0,252,252) – Cyan
const COL_BUTTON_FILL := Color(0.078, 0.518, 0.455)     # Palette 243 (20,132,116) – Petrol
const BUTTON_FILL_ALPHA := 0.42                         # ruhend: durchscheinend wie im Original (DrawFlags 4)
const BUTTON_HOVER_ALPHA := 0.9                         # überfahren/Fokus: fast deckend (DrawFlags 0)
## --- Dichte über dem Hintergrund (Polish 2026-10-05) ----------------------------------------------------
## Das helle Büro (Lampe, Lichtleisten, Monitorband, grüne Terminalschrift) schien durch die halbdurchsichtigen Kästen
## und machte Schrift unlesbar („MISSIONS WON“ auf der Kirchenkarte, NO UPGRADE im Labor, Einstellungszeilen). Rahmen,
## die DIREKT über dem Hintergrund liegen, lassen darum nur noch diesen Teil ihres bisherigen Durchscheins durch.
## Büro hinter den Textflächen abdunkeln, besonders die senkrechten Lichtleisten.
## Die Flächen zwischen den Rahmen bleiben unverändert.
const BACKDROP_PASS := 0.31
const BUTTON_BACKDROP_PASS := 0.5   # Knöpfe: ruhend 0,42 → 0,71 – so dicht wie die Rahmen, Überfahren hebt sie ab
## Die Füllfarbe wird im selben Maß abgedunkelt: über Schwarz sieht ein Kasten aus wie vorher (dunkles Violett), nur
## Helles von hinten kommt nicht mehr durch. Leicht angehoben, weil der Hintergrund hinter Seiten etwas gedimmt ist.
const FILL_LIFT := 1.08
## --- Hintergrund, solange eine Seite steht (Polish 2026-10-05) ------------------------------------------
## Büro bzw. Bild treten zurück, sobald die ersten Kästen stehen: etwas dunkler, kaum merklich weich, Spitzlichter
## (Lampe, Lichtleisten) gestaucht, Ränder leicht abgedunkelt. Strahlen, Fächer und Funken liegen in der Lichtschicht
## der Bühne DARÜBER und bleiben deshalb voll hell – das Licht des Projektors soll sich vor dem ruhigeren Raum abheben.
## Zweiter Durchgang (Nutzer: das 3D-Büro IST die Kulisse): 35 % Abdunklung, 4 px Unschärfe und Vignette 0,3 machten
## den Raum zum dunklen Brei. Die Lesbarkeit kommt jetzt vor allem aus dem Stauchen der Spitzlichter (KNEE) und der
## dichteren Füllung – nicht mehr daraus, das ganze Büro wegzudrehen.
const FOCUS_DIM := 0.15           # so viel Helligkeit geht weg
const FOCUS_DEFOCUS_PX := 1.2     # Radius der Unschärfe in Bildpunkten bei 1080 Zeilen: nur die Terminalschrift flirrt nicht
const FOCUS_KNEE := 0.6           # ab dieser Helligkeit wird gestaucht – die Lampe brennt nicht mehr weiß aus
const FOCUS_VIGNETTE := 0.14      # Abdunklung zu den Rändern (leicht – die Lichtleisten am Rand sollen stehen bleiben)
const FOCUS_DELAY := 0.3          # erst nach einer Phase: die Strahlen der ersten Kästen schießen noch übers volle Büro
const FOCUS_FADE := 0.6           # Dauer des Übergangs
## Balken neben einem 4:3-Bild (Kirche Z-PROJ): weichgezeichnete Kopie statt Schwarz, damit keine harte Kante steht
const SIDE_COLUMNS := 40          # so schmal wird die Kopie (≈ 16 Originalspalten je Spalte → stark weich)
const SIDE_EDGE_FADE := 0.05      # Anteil der Bildbreite, über den das scharfe Bild in die Kopie übergeht
const SIDE_NEAR := 0.7            # Helligkeit der Kopie am Bildrand …
const SIDE_FAR := 0.22            # … und am Fensterrand
## --- Text ----------------------------------------------------------------------------------------------
const COL_WHITE := Color(0.973, 0.973, 0.973)           # Palette 50
const COL_CYAN := Color(0.0, 0.988, 0.988)              # 174
const COL_CYAN_LIGHT := Color(0.486, 0.988, 0.988)      # 175
const COL_CYAN_PALE := Color(0.737, 0.988, 0.988)       # 176
const COL_LILAC := Color(0.659, 0.533, 0.988)           # 247
const COL_LILAC_PALE := Color(0.910, 0.894, 0.988)      # 218
const COL_GREEN := Color(0.220, 0.831, 0.502)           # 244 (Textfarbe 2 – „bestätigt“)
const COL_PINK := Color(0.988, 0.596, 0.988)            # 87 (Textfarbe 5)
const COL_GOLD := Color(1.0, 0.82, 0.3)                 # Guthaben (Profile), Kirche
const COL_RED := Color(1.0, 0.36, 0.32)                 # Fehler, Strafen
const COL_TEXT := Color(0.86, 0.88, 1.0)                # Fließtext in Kästen: blasses Flieder-Weiß
const COL_TEXT_DIM := Color(0.58, 0.55, 0.80)
const COL_BUTTON_TEXT := Color(0.80, 0.99, 1.0)         # Knopfschrift: Weiß mit Cyanstich
const COL_DISABLED := Color(0.42, 0.42, 0.55)
## --- Bildlauf-Hinweis (holo_scroll_fade.gd) -------------------------------------------------------------
## Etwas dunkler als ein Kasten über dem Büro aussieht (≈ 0,22 | 0,10 | 0,46): der Inhalt „taucht“ in die Füllung ab,
## und der Cyan-Winkel davor hebt sich ab. Für farbige Kästen (Kirche gold) eigene Farbe übergeben.
const COL_SCROLL_FADE := Color(0.16, 0.07, 0.36)
const SCROLL_FADE_HEIGHT := 22.0  # gut anderthalb Textzeilen
## --- Licht des Projektors -----------------------------------------------------------------------------
## Strahlen und Fächer werden ADDITIV gezeichnet (holo_stage, Lichtschicht): Alpha ist hier die Lichtstärke.
const BEAM_ALPHA := 0.55          # Strahl Projektor → Ecke (Original: Linie in Kastenfarbe, Geistermodus)
const BEAM_GLOW_ALPHA := 0.12     # breiter Schein um den Strahl
const FAN_ALPHA_ORIGIN := 0.16    # Fächer: am Projektor …
const FAN_ALPHA_TIP := 0.05       # … an der laufenden Spitze (Original: Schattierung 0x8000 statt 0x200000) …
const FAN_ALPHA_LAG := 0.16       # … am nachlaufenden Punkt
const SPARKLE_SIZE := 6.0         # Funke an jeder Spitze (Halbe Strahllänge)

## --- Zeiten ---------------------------------------------------------------------------------------------
## Das Original zählt 24 Takte je Phase mit DrawSpeed 4 – bei 60 Bildern etwa 18 Bilder ≈ 0,3 s je Phase.
const PHASE_TIME := 0.3
const STAGGER := 0.07             # Abstand zweier Rahmen beim gestaffelten Aufbau einer Seite
const VANISH_TIME := 0.16         # Seitenwechsel: alte Rahmen klappen zur Mittellinie zusammen
const CONTENT_FADE := 0.14        # Inhalt eines Kastens blendet nach dem Füllen ein
const TYPE_RATE := 60.0           # Zeichen je Sekunde der Schriftspitze (Original: ein Zeichen je Bild)
const LEAD := 4                   # so viele Zeichen leuchten an der Spitze (Original: 4 im Cyan-Modus)
## SCHNELLER LASER (2026-11-25, Nutzer: „warum der laser nicht mehr aufbaut im menu, der ist weg“): Sofort-Seiten (Lobby) bauen
## sich wieder aus dem Projektor auf – dieselben Strahlen, nur kurze Phasen, enge Staffel, schnelle Schrift (siehe is_instant).
const FAST_PHASE := 0.07          # statt PHASE_TIME: ein Rahmen steht nach 0,21 s statt 0,9 s
const FAST_STAGGER := 0.015       # statt STAGGER
const FAST_TYPE_RATE := 240.0     # statt TYPE_RATE
const FAST_WINDOW_MS := 1500      # so lange nach appear_all gilt ein Rahmen als Teil des Seitenaufbaus (danach: sofort da)
const BUILD_META := "holo_build_ms"   # an der Sofort-Seite: Zeitpunkt des letzten appear_all (Time.get_ticks_msec)

## --- Maße (Oberflächen-Einheiten; das Fenster rechnet in 1152 x 648, ein Originalpixel ≈ 1,35 Einheiten) ---
const LINE_W := 1.5               # Rahmenlinie
const BEAM_W := 1.0               # Strahl
const CHAMFER := 8.0              # abgeschrägte Ecke oben rechts (Original 5 px, Flag 0x10)
const SWEEP_LAG := 20.0           # Fächer: nachlaufender Punkt 15 Originalpixel hinter der Spitze
const PAD_X := 12.0               # Innenabstand eines Kastens
const PAD_Y := 9.0
const BUTTON_PAD_X := 14.0
const BUTTON_PAD_Y := 6.0
const FONT_SIZE := 14
const BUTTON_FONT_SIZE := 15

## Hintergrund-Shader für das Büro (office_backdrop) UND das Bild der Bühne (holo_stage) – ein Shader, damit beide
## gleich zurücktreten. inner = Lage des eigentlichen Bilds in der Fläche (Büro: ganze Fläche, 4:3-Bild: mit Balken).
## COLOR aus vertex() mitnehmen: darin stecken modulate/self_modulate – das Einblenden der Bühne (_fade_in) bleibt so.
const BACKDROP_SHADER := """
shader_type canvas_item;

uniform vec4 inner = vec4(0.0, 0.0, 1.0, 1.0);
uniform float aspect = 0.5625;
uniform sampler2D sides : filter_linear, repeat_disable;
uniform float has_sides = 0.0;
uniform float edge_fade = 0.05;
uniform float side_near = 0.7;
uniform float side_far = 0.22;
uniform float amount = 0.0;
uniform float dim = 0.15;
uniform float defocus_px = 1.2;
uniform float knee = 0.6;
uniform float vignette = 0.14;

varying vec4 tint;

void vertex() {
	tint = COLOR;
}

void fragment() {
	vec2 iuv = (UV - inner.xy) / inner.zw;
	vec2 cuv = clamp(iuv, vec2(0.0), vec2(1.0));
	vec3 c = texture(TEXTURE, cuv).rgb;
	if (amount > 0.001) {
		vec2 r = vec2(aspect, 1.0) * (defocus_px * amount / 1080.0) / inner.zw;
		vec3 sum = c * 2.0;
		float n = 2.0;
		for (int i = 0; i < 6; i++) {
			float a = float(i) * 1.0472 + 0.5236;
			sum += texture(TEXTURE, cuv + vec2(cos(a), sin(a)) * r * 0.5).rgb * 1.5;
			n += 1.5;
		}
		for (int i = 0; i < 10; i++) {
			float a = float(i) * 0.6283;
			sum += texture(TEXTURE, cuv + vec2(cos(a), sin(a)) * r).rgb;
			n += 1.0;
		}
		c = sum / n;
	}
	vec2 bar = step(vec2(0.0005), inner.xy);
	vec2 edge = min(iuv, vec2(1.0) - iuv);
	vec2 w = mix(step(vec2(0.0), edge), smoothstep(vec2(0.0), vec2(edge_fade), edge), bar);
	vec3 side = vec3(0.0);
	if (has_sides > 0.5) {
		vec2 reach = max(inner.xy / inner.zw, vec2(0.0001));
		vec2 out_d = max(-iuv, iuv - vec2(1.0)) / reach * bar;
		float far = clamp(max(out_d.x, out_d.y), 0.0, 1.0);
		side = texture(sides, cuv).rgb * mix(side_near, side_far, smoothstep(0.0, 1.0, far));
	}
	c = mix(side, c, w.x * w.y);
	if (amount > 0.001) {
		float peak = max(c.r, max(c.g, c.b));
		float k = mix(1.0, knee, amount);
		if (peak > k) {
			float over = peak - k;
			c *= (k + over / (1.0 + over * 3.0)) / peak;
		}
		float v = smoothstep(0.35, 1.0, length((UV - vec2(0.5)) * 2.0));
		c *= (1.0 - dim * amount) * (1.0 - vignette * amount * v);
	}
	COLOR = vec4(c, 1.0) * tint;
}
"""

## Der Hinweis-Knoten lädt holo_style NICHT zurück (alle Farben kommen über add_scroll_fade) – kein Ladekreis.
const HoloScrollFade = preload("res://scripts/ui/holo/holo_scroll_fade.gd")

static var _fonts := {}
static var _backdrop_shader: Shader = null


## MENUE-MIX (2026-11-24), Nutzer „Ja, sofort“: Seiten mit Meta "holo_instant" = true (die Lobby, net_lobby._init) stehen
## schnell (vorher ≈ 2,5 s bis START, weil appear_all jeden Rahmen staffelt und Rahmen in Rahmen auf den äußeren warten).
## SCHNELLER LASER (2026-11-25): Der erste Wurf („sofort“ = show_now) nahm der Lobby den Projektor-Aufbau – die Nutzer
## vermissten den Laser. Jetzt baut sich eine Sofort-Seite beim Seitenaufbau (fast_build) MIT Strahlen auf, nur schnell
## (FAST_PHASE, FAST_STAGGER, FAST_TYPE_RATE); was später dazukommt (neue Zeilen, Aktualisierungen), steht weiter sofort da.
static func is_instant(node: Node) -> bool:
	return instant_page(node) != null


## Die Sofort-Seite über node (der Knoten mit Meta "holo_instant"), sonst null
static func instant_page(node: Node) -> Node:
	var n := node
	while n != null:
		if n.has_meta("holo_instant") and bool(n.get_meta("holo_instant")):
			return n
		n = n.get_parent()
	return null


## Läuft auf der Sofort-Seite über node gerade der Seitenaufbau? Dann schneller Laser statt sofort da. Seitenaufbau heißt:
## Die Seite wird noch zusammengesetzt (noch kein appear_all – die Lobby legt Kästen schon vor show_page an) oder appear_all
## liegt höchstens FAST_WINDOW_MS zurück.
static func fast_build(node: Node) -> bool:
	var page := instant_page(node)
	if page == null:
		return false
	if not page.has_meta(BUILD_META):
		return true
	return Time.get_ticks_msec() - int(page.get_meta(BUILD_META)) <= FAST_WINDOW_MS


## Seitenaufbau einer Sofort-Seite beginnt (holo_stage.appear_all): Fenster für fast_build öffnen
static func mark_build(node: Node) -> void:
	var page := instant_page(node)
	if page != null:
		page.set_meta(BUILD_META, Time.get_ticks_msec())


## Schriften: die Standardschrift des Projekts als Varianten (wie briefing_screen.tracked_font/bold_font).
static func font(kind := "body") -> Font:
	if _fonts.has(kind):
		return _fonts[kind]
	var base: Font = ThemeDB.fallback_font
	var variation := FontVariation.new()
	variation.base_font = base
	match kind:
		"bold":
			variation.variation_embolden = 0.6
		"tracked":
			variation.spacing_glyph = 2
		"title":
			variation.variation_embolden = 0.5
			variation.spacing_glyph = 2
	_fonts[kind] = variation
	return variation


## Akzent eines Rahmens. Color → genau diese Linienfarbe (Fraktionsfarbe einer Kampagnenkarte), true → PRIMÄR (heller,
## fast weißer Rand – ACCEPT MISSION, CONTINUE), alles andere → kein Akzent (Alpha 0).
static func accent_of(value: Variant) -> Color:
	if value is Color:
		return value
	if value is bool and value:
		return COL_CYAN_PALE
	return Color(0, 0, 0, 0)


## Farbe der einlaufenden Schriftspitze: Zeichen 0 liegt direkt hinter dem schon geschriebenen Text, das letzte ganz
## vorne. Original (flashy_draw_text): Cyan-Modus 174 → 175 → 176 → 50 (Cyan bis Weiß), sonst 247 → … → 218 → 50
## (Flieder bis Weiß) – die vorderste Stelle blitzt weiß, dahinter setzt sich die Farbe.
static func lead_color(i: int, lead: int, cyan := true) -> Color:
	var k := float(i) / float(maxi(lead - 1, 1))
	if cyan:
		if k < 0.5:
			return COL_CYAN.lerp(COL_CYAN_LIGHT, k * 2.0)
		return COL_CYAN_PALE.lerp(COL_WHITE, (k - 0.5) * 2.0)
	return COL_LILAC.lerp(COL_WHITE, k)


## Füllung eines Rahmens, der direkt über dem Hintergrund liegt: dichter (BACKDROP_PASS), Farbe im selben Maß dunkler.
## Unter 0,25 Deckkraft läuft die Verdichtung aus – ein absichtlich fast leerer Rahmen wird kein dunkles Loch.
static func backdrop_fill(color: Color, alpha: float, button := false) -> Color:
	alpha = clampf(alpha, 0.0, 1.0)
	var pass_rate := BUTTON_BACKDROP_PASS if button else BACKDROP_PASS
	var dense := lerpf(alpha, 1.0 - (1.0 - alpha) * pass_rate, clampf(alpha / 0.25, 0.0, 1.0))
	var k := minf(alpha / maxf(dense, 0.001) * FILL_LIFT, 1.0)
	return Color(color.r * k, color.g * k, color.b * k, dense)


## Eigenes Material je Hintergrund (Büro, Bild), gemeinsamer Shader. Zurücknehmen über den Parameter "amount" (0..1).
static func backdrop_material() -> ShaderMaterial:
	if _backdrop_shader == null:
		_backdrop_shader = Shader.new()
		_backdrop_shader.code = BACKDROP_SHADER
	var material := ShaderMaterial.new()
	material.shader = _backdrop_shader
	material.set_shader_parameter("dim", FOCUS_DIM)
	material.set_shader_parameter("defocus_px", FOCUS_DEFOCUS_PX)
	material.set_shader_parameter("knee", FOCUS_KNEE)
	material.set_shader_parameter("vignette", FOCUS_VIGNETTE)
	material.set_shader_parameter("edge_fade", SIDE_EDGE_FADE)
	material.set_shader_parameter("side_near", SIDE_NEAR)
	material.set_shader_parameter("side_far", SIDE_FAR)
	material.set_shader_parameter("amount", 0.0)
	return material


## Bildlauf-Hinweis an eine Bildlauffläche hängen (Liste, Textkasten, Kachelraster). Senkrecht: oben/unten erscheint
## ein kurzer Verlauf in die Kastenfarbe mit einem Cyan-Winkel, NUR solange in dieser Richtung noch Inhalt liegt –
## Seiten, die ihre Flächen auf ganze Zeilen schneiden, zeigen so, dass es weitergeht. Idempotent: ein zweiter Aufruf
## gibt den vorhandenen Knoten zurück und übernimmt Farbe, Höhe und Winkelfarbe (HoloList legt ihn schon selbst an –
## eine Seite darf trotzdem aufrufen, z. B. um für einen goldenen Kirchenkasten die Farbe zu setzen).
static func add_scroll_fade(scroll: ScrollContainer, color := COL_SCROLL_FADE, height := SCROLL_FADE_HEIGHT,
		cue_color := COL_CYAN) -> Node2D:
	if scroll == null:
		return null
	for child: Node in scroll.get_children(true):
		var existing := child as HoloScrollFade
		if existing != null:
			existing.color = color
			existing.cue_color = cue_color
			existing.height = height
			return existing
	var fade: HoloScrollFade = HoloScrollFade.new(scroll, color, cue_color, height)
	# intern und hinten: wird nach dem Inhalt gezeichnet (darüber) und taucht in get_children() der Seite nicht auf
	scroll.add_child(fade, false, Node.INTERNAL_MODE_BACK)
	return fade


static func field_box(focus := false) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = Color(0.03, 0.02, 0.09, 0.72)
	s.border_color = COL_BUTTON_LINE if focus else Color(COL_PANEL_LINE, 0.75)
	s.set_border_width_all(1)
	s.set_corner_radius_all(0)
	s.content_margin_left = 8.0
	s.content_margin_right = 8.0
	s.content_margin_top = 5.0
	s.content_margin_bottom = 5.0
	return s


static func _flat(bg: Color, edge: Color, border := 1, pad := 6.0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = edge
	s.set_border_width_all(border)
	s.set_corner_radius_all(0)   # Holo-Kästen haben harte Ecken wie die Linien des Projektors
	s.content_margin_left = pad + 2.0
	s.content_margin_right = pad + 2.0
	s.content_margin_top = pad * 0.6
	s.content_margin_bottom = pad * 0.6
	return s


## Theme für alles, was keine Holo-Klasse hat (Einstellungen: Slider, Häkchen, Auswahllisten; Bildlaufleisten; Tooltips).
## Harte Ecken, durchscheinendes Petrol/Violett, Cyan für Fokus und Griffe – dieselbe Sprache wie die Holo-Knöpfe.
static func theme() -> Theme:
	var t := Theme.new()
	t.default_font = font("body")
	t.default_font_size = FONT_SIZE
	var normal := _flat(Color(COL_BUTTON_FILL, BUTTON_FILL_ALPHA), Color(COL_BUTTON_LINE, 0.75))
	var hover := _flat(Color(COL_BUTTON_FILL, BUTTON_HOVER_ALPHA), COL_BUTTON_LINE)
	var pressed := _flat(Color(COL_BUTTON_LINE, 0.55), COL_WHITE)
	var disabled := _flat(Color(0.05, 0.05, 0.10, 0.45), Color(COL_DISABLED, 0.5))
	for kind: String in ["Button", "OptionButton", "MenuButton"]:
		t.set_stylebox("normal", kind, normal)
		t.set_stylebox("hover", kind, hover)
		t.set_stylebox("pressed", kind, pressed)
		t.set_stylebox("hover_pressed", kind, pressed)
		t.set_stylebox("disabled", kind, disabled)
		t.set_stylebox("focus", kind, _flat(Color(0, 0, 0, 0), COL_WHITE))
		t.set_color("font_color", kind, COL_BUTTON_TEXT)
		t.set_color("font_hover_color", kind, COL_WHITE)
		t.set_color("font_pressed_color", kind, COL_WHITE)
		t.set_color("font_hover_pressed_color", kind, COL_WHITE)
		t.set_color("font_focus_color", kind, COL_WHITE)
		t.set_color("font_disabled_color", kind, COL_DISABLED)
	for kind: String in ["CheckBox", "CheckButton"]:
		var clear := _flat(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 3.0)
		var lit := _flat(Color(COL_BUTTON_FILL, 0.35), Color(0, 0, 0, 0), 0, 3.0)
		for state: String in ["normal", "pressed", "disabled", "focus"]:
			t.set_stylebox(state, kind, clear)
		t.set_stylebox("hover", kind, lit)
		t.set_stylebox("hover_pressed", kind, lit)
		t.set_color("font_color", kind, COL_TEXT)
		t.set_color("font_hover_color", kind, COL_WHITE)
		t.set_color("font_pressed_color", kind, COL_TEXT)
		t.set_color("font_hover_pressed_color", kind, COL_WHITE)
		t.set_color("font_disabled_color", kind, COL_DISABLED)
	t.set_icon("unchecked", "CheckBox", _check_icon(false))
	t.set_icon("checked", "CheckBox", _check_icon(true))
	t.set_icon("unchecked_disabled", "CheckBox", _check_icon(false, 0.4))
	t.set_icon("checked_disabled", "CheckBox", _check_icon(true, 0.4))
	for kind: String in ["LineEdit", "TextEdit", "SpinBox"]:
		t.set_stylebox("normal", kind, field_box(false))
		t.set_stylebox("focus", kind, field_box(true))
		t.set_stylebox("read_only", kind, field_box(false))
		t.set_color("font_color", kind, COL_WHITE)
		t.set_color("caret_color", kind, COL_CYAN)
		t.set_color("selection_color", kind, Color(COL_BUTTON_FILL, 0.8))
		t.set_color("font_placeholder_color", kind, COL_TEXT_DIM)
	t.set_color("font_color", "Label", COL_TEXT)
	var popup := _flat(Color(0.06, 0.03, 0.14, 0.96), COL_PANEL_LINE, 1, 4.0)
	t.set_stylebox("panel", "PopupMenu", popup)
	t.set_stylebox("panel", "PopupPanel", popup)
	t.set_stylebox("hover", "PopupMenu", _flat(Color(COL_BUTTON_FILL, BUTTON_HOVER_ALPHA), COL_BUTTON_LINE, 1, 2.0))
	t.set_color("font_color", "PopupMenu", COL_TEXT)
	t.set_color("font_hover_color", "PopupMenu", COL_WHITE)
	t.set_stylebox("panel", "TooltipPanel", _flat(Color(0.03, 0.02, 0.08, 0.95), COL_BUTTON_LINE, 1, 6.0))
	t.set_color("font_color", "TooltipLabel", COL_TEXT)
	# Bildlauf: dünne Fliederschiene, Cyan-Griff – wie die Rollleiste der Original-Textkästen
	for kind: String in ["VScrollBar", "HScrollBar"]:
		t.set_stylebox("scroll", kind, _flat(Color(COL_PANEL_FILL, 0.25), Color(COL_PANEL_LINE, 0.35), 1, 0.0))
		t.set_stylebox("scroll_focus", kind, _flat(Color(COL_PANEL_FILL, 0.25), Color(COL_PANEL_LINE, 0.35), 1, 0.0))
		t.set_stylebox("grabber", kind, _flat(Color(COL_BUTTON_LINE, 0.55), Color(0, 0, 0, 0), 0, 0.0))
		t.set_stylebox("grabber_highlight", kind, _flat(Color(COL_BUTTON_LINE, 0.85), Color(0, 0, 0, 0), 0, 0.0))
		t.set_stylebox("grabber_pressed", kind, _flat(COL_WHITE, Color(0, 0, 0, 0), 0, 0.0))
	t.set_stylebox("slider", "HSlider", _flat(Color(0.03, 0.02, 0.09, 0.7), Color(COL_PANEL_LINE, 0.7), 1, 2.0))
	t.set_stylebox("grabber_area", "HSlider", _flat(Color(COL_BUTTON_FILL, 0.9), Color(0, 0, 0, 0), 0, 2.0))
	t.set_stylebox("grabber_area_highlight", "HSlider", _flat(Color(COL_BUTTON_LINE, 0.7), Color(0, 0, 0, 0), 0, 2.0))
	var sep := StyleBoxLine.new()
	sep.color = Color(COL_PANEL_LINE, 0.45)
	sep.thickness = 1
	t.set_stylebox("separator", "HSeparator", sep)
	t.set_constant("separation", "HSeparator", 10)
	return t


## Kästchen 16 x 16 aus Code: leer = Cyanrahmen, an = Cyan gefüllt mit dunklem Kern (harte Ecken wie die Holo-Rahmen)
static func _check_icon(checked: bool, alpha := 1.0) -> ImageTexture:
	var n := 16
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var line := Color(COL_BUTTON_LINE, alpha)
	for i in n:
		for j in 2:
			img.set_pixel(i, j, line)
			img.set_pixel(i, n - 1 - j, line)
			img.set_pixel(j, i, line)
			img.set_pixel(n - 1 - j, i, line)
	if checked:
		img.fill_rect(Rect2i(4, 4, n - 8, n - 8), Color(COL_CYAN_PALE, alpha))
	else:
		img.fill_rect(Rect2i(2, 2, n - 4, n - 4), Color(COL_BUTTON_FILL, 0.35 * alpha))
	return ImageTexture.create_from_image(img)
