extends Control
## loading_view.gd – DAS BILD DES LADESCHIRMS „INITIATING DRONE CONNECTION“ im Look des Holo-Projektormenüs
## (Nutzerwunsch 2026-10-05: „alles muss super smooth ineinander laufen, das Laden muss optisch passen“). Violetter Raum,
## eine langsam drehende Holo-Weltkugel (loading_globe.gdshader) mit Umlaufbahn, Satellit und Uplink-Strahl zur Stadt
## der Mission (WorldCities.for_mission – dieselbe, die das Briefing nennt), darüber Kopfzeile in Fraktionsfarbe, der
## Titel als Holo-Schrift (HoloLabel: einlaufende Spitze im Verlauf), eine kleine Missionszeile und rechts der Kasten
## mit den Verbindungsschritten (loading_steps.gd).
##
## ZOOM INS SPIEL (Nutzerwunsch 2026-10-05, später am Tag: „'INITIATING DRONE CONNECTION' zeigt im Hintergrund eine
## Weltkugel. Nach dem Laden reinzoomen bis zur Stadt“): Während des LADENS bleibt die Kugel ruhig links (ein Zoom über
## die Ladezeit fröre bei jedem Baublock mitten im Flug ein). ERST WENN DIE WELT STEHT, spielt set_zoom den Flug als
## reine Funktion der Zeit; intro_screen.gd fährt dazu die Spielkamera aus großer Höhe herab. Höhe, Rollen und
## Rasterzelle laufen über den Übergang mit DEMSELBEN TEMPO weiter (dive_log_rate/dive_roll_rate) – es wirkt wie eine
## einzige Kamera. Auf einer FREIEN KARTE zeichnet das Raster die echten Straßen, Häuser und den Feldrand.
## Frühere Wünsche, die alle weiter gelten: „etwas langsamer in die Welt zoomen“, „der Zoom … auf den Planeten selbst ist
## so leer, da fehlen Partikel“, „ich meine Weltraum-Dust, was an mir vorbeizieht“, „in den Wolken ist ZU VIEL Dust“.
##
## AUGENSCHMAUS (Nutzerwunsch 2026-10-06: „mach das Reinzoomen noch krass aufwendiger, das muss ein Augenschmaus sein“).
## Drehbuch ORBITAL INSERTION, 8,7 s ab begin_zoom (Sekunden; nach dem Übergang führt die Spielkamera):
##   1 UPLINK-RISS 0–0,72     Kugel gleitet zur Mitte; Drehung und Neigung folgen einer GEDÄMPFTEN FEDER (≈ 3 % Überschwingen,
##                            bei 0,72 genau 1), der Umriss holt erst kurz Schwung (−3 %). Drei Satelliten feuern
##                            nacheinander Uplinks zur Stadt (LINK_AT), Funke an der Spitze, Aufschlag mit Ring. Drehunschärfe
##                            (Linse), die Zielmarke zieht einen Lichtschweif. Weltraumstaub ab 0,1 s.
##   2 EINRASTEN 0,72–1,15    Stoß (Linse wackelt), Fangringe schnappen nach innen, violett-weißer Blitz, anamorphotischer
##                            Streifen durch die Stadt, Farbsaum; die Sterne werden zur Himmelskugel; der Umriss ATMET (−4 %).
##   3 GLEITFLUG 1,15–2,35    Sturzflug auf einer Tempokurve (ramp, monotone Kubik): erst majestätisch. Die Kamera kreuzt den
##                            Ring des ORBITALNETZES (24 Satelliten), ein HELD-SATELLIT zieht nah vorbei (scharf, die Kugel
##                            weich – dann Bokeh und Schärfe auf die Kugel), die Sonne geht oben rechts auf. Höhepunkt des
##                            Raumstaubs, Warp-Schlieren.
##   4 DIAMANTRING 2,35–2,75  Der Rand mit seiner blauen Schale schiebt sich vor die Sonne, sie rötet sich; bei h = 1,2 die
##                            Perle mit Stern, Streifen und Schleier; danach leuchtet die Atmosphäre im Gegenlicht.
##   5 STURZ 2,75–3,85        Vollgas (bis ≈ 2,3 ln/s), der Umriss pumpt +12 %, Grollen. Nachtseite mit blühenden
##                            Stadtlichtern, Lichtglocke und Ping-Ringe über der Stadt, EINTRITTSPLASMA vom Rand her, Glut.
##   6 ZEITLUPE 3,85–4,85     Bremsen auf ein Viertel, über den Gewittertürmen; ein Blitz im Turm (4,30); Stadtschein in den
##                            Lücken; kaum noch Staub.
##   7 DURCHSTOSS 4,85–5,55   Wolkentunnel, Blitz in der Decke, die Decke reißt auf (Blitz, Farbsaum, Stoß, Bildstörung der
##                            Übergabe) – darunter die echte Stadt. Übergang (ZOOM_JUNCTION) unter voller Deckung.
##   8–10 (intro_screen.gd, loading_telemetry.gd, city_scan_wire.gd): Holo-Scan, Trupp aufschalten, Übergabe.
## Alles, was an einer Wolke hängt (Eintauchen, Weltwechsel, Blitz in der Decke, Aufreißen, Durchbruch-Effekte), hängt an
## der KAMERAHÖHE hr, nicht an der Zeit – es bleibt an der Wolke, auch wenn das Tempo sich ändert.
##
## ZWEI BENUTZER, EIN BILD: Die Kamerafahrt des Menüs (launch_sequence.gd) blendet aus ihrem Blitz in GENAU dieses Bild
## (start_clock), der Ladeschirm (intro_screen.gd) baut es gleich danach noch einmal und übernimmt die Uhr der Kugel
## (adopt_clock) – erstes Bild des Ladeschirms = letztes Bild der Fahrt, auch die Drehung. Erst danach tippt der Titel
## ein, die Missionszeile folgt, die Kugel dreht die Missionsstadt nach vorn und schaltet auf (Fangring, map_lock-Ton).
##
## EINGEFROREN MUSS ES GUT AUSSEHEN: Der Stadtbau blockiert den Hauptfaden immer wieder sekundenlang. Alles, was sich
## bewegt, ist entweder eine Funktion der Uhr (Kugeldrehung, Zielsuche, Fangring: Time.get_ticks_usec; Satellit, Puls,
## Abtastband: TIME im Shader) und springt nach einer Pause an die richtige Stelle, oder es ist VOR dem ersten Block
## fertig (Titel, Missionszeile, Aufschalten – intro_screen.run_connection wartet auf settled()). Keine Tweens. Der Zoom
## ist ebenso eine reine Funktion seiner Zeit (Feder, Tempokurve, Stöße, Blitze, Sonne – alles aus t bzw. hr).
##
## ÖFFENTLICH
##   LoadingView.new(faction: String, info := {})   info aus info_for() ({line, city}); {} = nur Bild (Übergabe)
##   static func info_for(mission: Dictionary, faction: String, test_run := false) -> Dictionary
##   func start_clock() -> void                     Übergabe: eigene Uhr, für den Ladeschirm hinterlegt (CLOCK_META)
##   func adopt_clock() -> void                     Ladeschirm: Uhr der Übergabe übernehmen (frisch), sonst eigene
##   func type_in() -> void                         Titel und Missionszeile eintippen, Stadt suchen und aufschalten
##   func settled() -> bool                         Titel, Zeile und Aufschalten sind durch (Aufbau darf blockieren)
##   func set_stage(text: String, progress: float) -> void / func complete() -> void   (loading_steps.gd)
##   func set_reveal(t: float) -> void              Aufdecken, t = Sekunden seit Beginn (REVEAL_END = fertig)
##   const REVEAL_END
##   func set_city(city: Dictionary) -> void        andere Zielstadt (WorldCities-Eintrag), z. B. aus dem Kontext von main
##   func city() -> Dictionary                      die Zielstadt (Kopie)
##   func set_lens(material: ShaderMaterial) -> void   Linse (loading_lens.gdshader) – set_zoom stellt ihre Werte
##   func begin_zoom(ground: Dictionary) -> void    Zoom beginnt; ground = Spielkamera am Übergang, Trupp, Raster bzw.
##                                                  Straßen der freien Karte (siehe dort)
##   func set_zoom(t: float, ground := {}) -> void   Zoom, t = Sekunden seit begin_zoom; ab ZOOM_JUNCTION führt die
##                                                  Spielkamera: ground = {log: ln(Starthöhe/Höhe), rate, zoom, pitch, yaw,
##                                                  fov, pivot}
##   func zoom_state() -> Dictionary                Stand des letzten set_zoom für Telemetrie und Töne (siehe dort)
##   static func hermite / hermite_rate / ramp / ramp_rate / dive_log_rate / dive_roll_rate,
##   const ZOOM_JUNCTION, ZOOM_VIEW_END, DIVE_ROLL, LINK_AT, ZOOM_LOCK_AT, SCAN_SPEED

const HoloStyle = preload("res://scripts/ui/holo/holo_style.gd")
const HoloLabel = preload("res://scripts/ui/holo/holo_label.gd")
const HoloSounds = preload("res://scripts/ui/holo/holo_sounds.gd")
const LoadingSteps = preload("res://scripts/ui/loading/loading_steps.gd")
const PlayerFaction = preload("res://scripts/data/player_faction.gd")
const WorldCities = preload("res://scripts/data/world_cities.gd")
const AudioLoader = preload("res://scripts/audio/audio_loader.gd")

const TITLE := "INITIATING DRONE CONNECTION"
## Erste Zeile im Kasten – steht schon im ersten Bild (auch in der Übergabe), main.gd meldet danach seine Stufen
const FIRST_STAGE := "SATELLITE UPLINK"
const SHADER_PATH := "res://scripts/ui/loading/loading_globe.gdshader"
const MAP_PATH := "res://assets/ui/globe/globe_holo.png"

## UHR DER KUGEL zwischen Übergabe und Ladeschirm: {usec, spin0, tilt0, ms}. Nur ein frischer Stempel zählt – ein
## liegengebliebener (Mission ließ sich nicht laden, zurück ins Menü) soll einen späteren Start nicht verdrehen.
const CLOCK_META := "sw2_loading_globe"
const CLOCK_FRESH_MS := 10000
const SPIN_SPEED := 0.0698        # rad/s = 4°/s, eine Umdrehung in 90 s; Ostdrehung – das Land zieht nach rechts
## Die Stadt steht nach dem Aufschalten 30° links der Mitte und wandert während des Ladens langsam durchs Bild
const CITY_AZIMUTH := -0.52
const TILT_PER_LAT := 0.55        # Neigung zur Stadt hin (Anteil ihrer Breite) …
const TILT_MAX := 0.5             # … höchstens so viel (rad)
const SEEK_TIME := 1.1            # Zielsuche: so lange dreht die Kugel die Stadt nach vorn (s)
const LOCK_DELAY := 0.45          # ohne Übergabe: Aufschalten so lange nach type_in (s)
const LOCK_ANIM := 0.5            # Fangring zieht sich zusammen (s)
const TITLE_RATE := 55.0          # Zeichen je Sekunde
const MISSION_DELAY := 0.28
const MISSION_RATE := 85.0

## Bildaufbau in Einheiten bei 648 Zeilen, x relativ zur Bildmitte (Kugel links, Kasten rechts, Schrift darüber)
const GLOBE_OFFSET := Vector2(-222.0, 376.0)
const GLOBE_RADIUS := 166.0
const BOX_OFFSET := Vector2(96.0, 236.0)
const KICKER_Y := 42.0
const TITLE_Y := 58.0
const MISSION_Y := 98.0
const CORNER_INSET := 18.0
const CORNER_LEN := 26.0

## Aufdecken (Sekunden ab Beginn): Schrift und Kasten klappen zur Mittellinie (wie ein Holo-Rahmen beim Seitenwechsel),
## die Kugel blitzt, dann öffnet sich die Blende von der Kugelmitte bis über die Bildecken
const COLLAPSE_TIME := 0.28
const FLASH_TIME := 0.24
const IRIS_START := 0.06
const IRIS_TIME := 0.72
const REVEAL_END := IRIS_START + IRIS_TIME

## ZOOM (Sekunden ab begin_zoom, siehe Drehbuch im Kopf). Beat 1: zur Mitte und einrasten …
const ZOOM_CENTER_TIME := 0.72     # Kugel gleitet zur Bildmitte, Stadt dreht genau nach vorn
const ZOOM_LOCK_AT := 0.72         # Stadt rastet ein: Stoßring, Fangringe, Blitz, Streifen, map_lock
const ZOOM_R1 := 0.40              # Umrissradius nach dem Zentrieren (Anteil der Bildhöhe)
const ZOOM_PERSP0 := 0.258         # tan(halber Kugelwinkel) zu Beginn des Sturzflugs = Kamera 4 Radien vom Mittelpunkt
## Feder für Drehung und Neigung: Dämpfung, Eigenfrequenz (rad/s); ab SPRING_HOLD_FROM wird sie bis ZOOM_CENTER_TIME
## sanft auf genau 1 gezogen (bleibt eine reine Funktion von t)
const SPRING_ZETA := 0.75
const SPRING_OMEGA := 9.0
const SPRING_HOLD_FROM := 0.55
const PULL_BACK := 0.03            # Schwung holen: der Umriss zieht sich erst so weit zurück …
const PULL_BACK_TIME := 0.4        # … in dieser Zeit (hin und zurück)
## Die drei Uplinks: Beginn (s) und Wachsen (s); Aufschlag = LINK_AT + LINK_GROW
const LINK_AT := [0.22, 0.37, 0.52]
const LINK_GROW := 0.12
## Beat 2: Atem vor dem Sturz – der Umriss zieht sich um BREATH zurück und lässt in den Sturzflug los
const BREATH := 0.04
const BREATH_FROM := 0.78
const BREATH_TO := 1.38
## Beat 3–7: Sturzflug. Höhe über der Oberfläche in Kugelradien, h = DIVE_H0 · (DIVE_H1/DIVE_H0)^ramp(t). Die Tempokurve
## (RAMP_KEYS: Zeit, Anteil am Logarithmus der Höhe) ist eine MONOTONE Kubik (Fritsch–Carlson): Gleitflug, Sturz,
## Zeitlupe über den Wolken, Durchstoß. Ihr Endtempo ist RAMP_END_RATE ln/s – damit übernimmt die Spielkamera.
const DIVE_START := 1.15
const DIVE_TIME := 4.40
const DIVE_H0 := 3.0
const DIVE_H1 := 0.035
const RAMP_KEYS := [Vector2(1.15, 0.0), Vector2(2.65, 0.21), Vector2(3.85, 0.74), Vector2(4.85, 0.86), Vector2(5.55, 1.0)]
const RAMP_END_RATE := 1.0
const DIVE_ROLL := 0.6             # die Kamera rollt im Sturzflug so weit (rad, Bild im Uhrzeigersinn) – roll = DIVE_ROLL · ramp
const ZOOM_JUNCTION := DIVE_START + DIVE_TIME   # 5,55 s: ab hier führt die Spielkamera (intro_screen.gd)
const PUMP_AT := 2.75              # Beat 5: der Umriss pumpt +PUMP in PUMP_RISE s und federt zurück
const PUMP := 0.12
const PUMP_RISE := 0.15
## Orbitalnetz (Beat 3): 24 Satelliten auf einem Ring, den die Kamera bei NET_CROSS_AT kreuzt (Radius aus ramp gelöst)
const NET_CROSS_AT := 1.95
const NET_SATS := 24
const NET_POINTS := 128
const NET_NORMAL := Vector3(0.55, 0.82, 0.15)   # Ringebene fast längs der Flugbahn: die Kamera fliegt knapp daneben durch
## Held-Satellit (Beat 3): zieht in dieser Zeit von links unten nach rechts oben vorbei
const HERO_FROM := 1.70
const HERO_TO := 2.20
## Sonne (Beat 3–4): fest im Blickraum, 27° neben der Achse (oben rechts, für jede Stadt gleich – keine echte Tageszeit)
const SUN_VIEW := Vector3(0.41, 0.19, -0.89)
const SUN_FROM := 1.2
const SUN_TO := 1.6
const PING_AT := [3.0, 3.4]        # Beat 5: Ping-Ringe über der Stadt
const BOLT_AT := 4.30              # Beat 6: Blitz im Gewitterturm
const DECK_FLASH_HR := 1.38        # Beat 7: Blitz in der Decke (Kamerahöhe)
## Phase 3. Die Kamera stürzt durch die WOLKENDECKE (Unter-/Oberkante in Vielfachen der Kamerahöhe am Übergang, hr).
## Alles daran hängt an hr, nicht an der Zeit – so bleibt es an der Wolke, auch wenn sich das Tempo ändert:
## Eintauchen (das Innere quillt zu und deckt dann GANZ), darin der Wechsel von Holo-Kugel zu echter Stadt (unsichtbar,
## kein Schild schimmert mehr durch), dann reißt die Decke unten auf. Unter der Decke landet das Raster auf der Stadt,
## tiefe Wolkenfetzen ziehen noch vorbei (Shader), dann vergeht beides (die Fristen GRID_*/CLOUD_OUT_* relativ zu
## ZOOM_JUNCTION).
const DECK_LO := 1.03
const DECK_HI := 1.77
const WHITE_IN_FROM := 1.82        # hr: das Innere quillt zu …
const WHITE_IN_TO := 1.5           # … und deckt ab hier ganz
const WORLD_FADE_HR_FROM := 1.45   # im vollen Inneren: Kugel weg, echte Stadt dahinter …
const WORLD_FADE_HR_TO := 1.2
const DECK_OPEN_FROM := 1.13       # … dann reißt die Decke auf (DURCHBRUCH: Blitz, Farbsaum, Stoß, Bildstörung) …
const DECK_OPEN_TO := 0.8          # … und ist durch
## Ohne Shader (Notbild): das Bild blendet nach der Zeit aus
const WORLD_FADE_FROM := -0.2
const WORLD_FADE_TO := 0.06
const GRID_FROM := -0.02           # Landewelle beginnt (die Decke reißt gerade auf) …
const GRID_LANDED := 0.4           # … Raster liegt (Zielklammern sitzen)
const GRID_OUT_FROM := 1.3         # Raster löst sich auf (6,85–7,55 s)
const GRID_OUT_TO := 2.0
## Scan-Welle (Raster und Drahthäuser, city_scan_wire.gd): so schnell läuft sie vom Trupp aus (m/s)
const SCAN_SPEED := 90.0
const CLOUD_OUT_FROM := 0.75       # Sicherheitsausblendung der Wolken (die tiefen Fetzen sind dann durch)
const CLOUD_OUT_TO := 1.1
## Tilt-Shift der Linse nach dem Durchbruch (relativ zu ZOOM_JUNCTION): Miniatur, dann scharf ins Spiel
const TILT_IN := 0.25
const TILT_OUT_FROM := 1.45
const TILT_OUT_TO := 2.05
## Danach ist vom Ladeschirm nichts mehr zu sehen – intro_screen gibt das Bild hier frei
const ZOOM_VIEW_END := ZOOM_JUNCTION + 2.1
## STAUB IM ZOOM (loading_dust.gdshader). Weg durchs Feld = Grundtempo + Anteil am Logarithmus der Höhe: Der Staub rast
## genau im Tempo des Sturzflugs und läuft am Übergang mit dem Abstieg der Spielkamera weiter. Das Grundtempo trägt ihn
## schon beim Zentrieren – Weltraumstaub ist ab der ersten Zoom-Zehntelsekunde da.
const DUST_SHADER_PATH := "res://scripts/ui/loading/loading_dust.gdshader"
const DUST_BASE_SPEED := 1.8       # Feldeinheiten/s (das Feld ist 6 tief)
const DUST_BASE_RAMP := 0.2        # Anlauf des Grundtempos (s)
const DUST_PER_LOG := 4.2          # Feldeinheiten je Einheit ln(Höhe) – die Schlieren werden mit dem Sturz von selbst länger
const DUST_IN := 0.1               # blendet ab hier ein (s ab begin_zoom) …
const DUST_IN_TIME := 0.35         # … in dieser Zeit
const DUST_PUSH := 0.4             # Druckwelle beim Einrasten: so viel Weg zusätzlich …
const DUST_PUSH_TIME := 0.12       # … mit diesem Abklingen
const DUST_OUT_FROM := 0.15        # unter der Decke vergeht er (relativ zu ZOOM_JUNCTION) …
const DUST_OUT_TO := 0.6
const DUST_FOCAL := 0.9            # Brennweite des Felds in Bildhöhen
## Freie Karte: so viele Mittellinien-Strecken und Häuser zeichnet das Raster höchstens (Breite der Datentextur im
## Shader, MAX_ROADS/MAX_HOUSES dort) – intro_screen wählt die dem Trupp nächsten
const MAX_ROAD_SEGS := 128
const MAX_HOUSES := 64
## Höhenanzeige der Telemetrie: Meter = Übergangshöhe · hr^ALT_EXP (bei hr = 85,7 rund 19.100 km, am Übergang genau die
## Kamerahöhe der Spielkamera – die Anzeige läuft dort nahtlos in echte Meter weiter)
const ALT_EXP := 2.566


## Lage der Kugel in einem Bild des Zooms (alles, was die Projektion braucht)
class Geo:
	var center := Vector2.ZERO
	var radius := 1.0
	var persp := 0.0
	var cam_d := 1e6
	var spin := 0.0
	var tilt := 0.0
	var roll := 0.0
	var h := 3.0
	var rate := 0.0     # Tempo von ln(Höhe) je Sekunde (positiv = sinkt)


var faction := PlayerFaction.DEFAULT
var tint := Color(0.3, 0.95, 1.0)

var _info := {}
var _city := {}
var _city_dir := Vector3(0.0, 0.0, -1.0)
var _bg: ColorRect
var _mat: ShaderMaterial
var _dust: ColorRect               # Staub im Zoom, über der Kugel (loading_dust.gdshader) – null, wenn der Shader fehlt
var _dust_mat: ShaderMaterial
var _net: Control                  # Orbitalnetz im Zoom (zwischen Staub und Marken)
var _marks: Control
var _kicker: HoloLabel
var _title: HoloLabel
var _mission: HoloLabel
var _steps: LoadingSteps
var _map: Texture2D
var _globe_center := Vector2(354.0, 376.0)
var _globe_r := GLOBE_RADIUS
var _iris_max := 6.0
var _lens: ShaderMaterial          # Linse (intro_screen.gd) – null = ohne

var _epoch_us := 0
var _spin0 := 0.0
var _tilt0 := 0.3
var _adopted := false
var _seek_us := -1
var _seek_spin := 0.0
var _seek_tilt := 0.0
var _lock_us := -1
var _lock_sounded := false
var _typing := false
var _title_done := false
var _mission_done := false

## Zoom (begin_zoom/set_zoom): Ausgangslage der Kugel, Ziel der Drehung, Spielkamera am Übergang
var _zooming := false
var _z_spin0 := 0.0
var _z_spin1 := 0.0
var _z_tilt0 := 0.0
var _z_tilt1 := 0.0
var _z_center0 := Vector2.ZERO
var _z_r0 := GLOBE_RADIUS
var _z_ground := {"zoom": 210.0, "fov": 56.0, "pitch": 89.0, "yaw": 0.0, "pivot": Vector2.ZERO, "plane": 0.0,
	"squad": Vector2.ZERO}
## Stand des letzten set_zoom (zoom_state, Orbitalnetz)
var _zt := 0.0
var _zg := Geo.new()
var _zstate := {}
var _net_r := 3.3
var _net_e1 := Vector3.RIGHT
var _net_e2 := Vector3.UP
var _bolt_world: Array[Vector3] = []   # Blitzkanal in der Decke (Welt x, Höhe über dem Pivot, Welt z), aus der Kamera bei BOLT_AT

## Ungeladene Karte (Editor hat sie noch nicht importiert): roh gelesen und hier SCHWACH gemerkt – Übergabe und
## Ladeschirm teilen sie, und wenn beide weg sind, ist sie es auch (nichts bleibt im Speicher hängen)
static var _map_ref: WeakRef = null
## Tangenten der Tempokurve (einmal berechnet, siehe _ramp_tangents)
static var _ramp_m := PackedFloat32Array()


func _init(p_faction := PlayerFaction.DEFAULT, p_info := {}) -> void:
	name = "LoadingView"
	faction = PlayerFaction.sanitize(p_faction)
	tint = PlayerFaction.color(faction)
	_info = p_info
	_city = (p_info.get("city") as Dictionary) if p_info.get("city") is Dictionary else {}
	if _city.is_empty():
		_city = WorldCities.free_roam_city()
	_city_dir = WorldCities.city_direction(_city)
	_tilt0 = _city_tilt()
	_spin0 = _front_spin()
	_epoch_us = Time.get_ticks_usec()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()
	resized.connect(_layout)


func _ready() -> void:
	_layout()
	_update_globe(Time.get_ticks_usec())


## Infos für die Missionszeile und die Stadt auf der Kugel. Freies Spiel: London (WorldCities.free_roam_city).
static func info_for(mission: Dictionary, p_faction: String, test_run := false) -> Dictionary:
	var city := WorldCities.free_roam_city() if mission.is_empty() else WorldCities.for_mission(mission)
	var parts := PackedStringArray()
	if test_run:
		parts.append("TEST RUN")
	if mission.is_empty():
		parts.append("FREE ROAM")
	else:
		var title := str(mission.get("title", "")).strip_edges().to_upper()
		parts.append("OPERATION " + title if title != "" else "OPERATION")
	parts.append(PlayerFaction.display(PlayerFaction.sanitize(p_faction)))
	if str(city.get("name", "")) != "":
		parts.append(str(city["name"]))
	return {"line": "  ·  ".join(parts), "city": city}


# ==============================================================================
#  AUFBAU
# ==============================================================================

func _build() -> void:
	_bg = ColorRect.new()
	_bg.name = "Globe"
	_bg.color = Color.WHITE
	_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shader := load(SHADER_PATH) as Shader
	if shader != null:
		_mat = ShaderMaterial.new()
		_mat.shader = shader
		_map = _load_map()
		_mat.set_shader_parameter("globe_map", _map)
		_mat.set_shader_parameter("map_on", 1.0 if _map != null else 0.0)
		_mat.set_shader_parameter("tint", tint)
		_mat.set_shader_parameter("city_dir", _city_dir)
		_bg.material = _mat
	else:
		_bg.color = Color(0.03, 0.02, 0.07)   # ohne Shader wenigstens der Grundton der Bühne
	add_child(_bg)

	# Staub: steht SCHON JETZT im Bild (dust_on = 0 zeichnet nichts) – sein Shader ist beim Zoomstart längst übersetzt,
	# der erste Zoomframe ruckelt nicht (siehe Kopf von loading_dust.gdshader)
	var dust_shader := load(DUST_SHADER_PATH) as Shader
	if dust_shader != null and _mat != null:
		_dust_mat = ShaderMaterial.new()
		_dust_mat.shader = dust_shader
		_dust_mat.set_shader_parameter("tint", tint)
		_dust = ColorRect.new()
		_dust.name = "Dust"
		_dust.color = Color.WHITE
		_dust.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_dust.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_dust.material = _dust_mat
		add_child(_dust)

	_net = Control.new()
	_net.name = "Network"
	_net.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_net.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_net.draw.connect(_draw_network)
	add_child(_net)

	_marks = Control.new()
	_marks.name = "Marks"
	_marks.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_marks.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_marks.draw.connect(_draw_marks)
	add_child(_marks)

	_kicker = _make_label("Kicker", PlayerFaction.display(faction) + " ORBITAL NETWORK", 11, tint, "tracked", false)
	_title = _make_label("Title", TITLE, 24, HoloStyle.COL_WHITE, "title", true)
	_title.chars_per_second = TITLE_RATE
	_title.typed.connect(func() -> void: _title_done = true)
	_mission = _make_label("Mission", str(_info.get("line", "")), 12, HoloStyle.COL_LILAC_PALE, "tracked", true)
	_mission.chars_per_second = MISSION_RATE
	_mission.typing_sound = false
	_mission.typed.connect(func() -> void: _mission_done = true)

	_steps = LoadingSteps.new()
	_steps.tint = tint
	_steps.gold = faction == PlayerFaction.CHURCH
	_steps.set_stage(FIRST_STAGE, 0.0)
	add_child(_steps)


## Mittig gesetzte Holo-Schrift; hidden = wartet unsichtbar auf type_in (erstes Bild: noch kein Zeichen)
func _make_label(label_name: String, text: String, font_size: int, color: Color, kind: String, hidden: bool) -> HoloLabel:
	var label: HoloLabel = HoloLabel.new(text, font_size, color, kind)
	label.name = label_name
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.cyan_lead = faction == PlayerFaction.EUROCORP   # Kirche/Unguided: Spitze Flieder → Weiß wie die Kästen
	label.auto_type = false
	if hidden:
		label.clear_typing()
	add_child(label)
	return label


## Kugelkarte: importiert, sonst roh von der Platte mit Mipmaps (die Glühkante braucht sie) – wie texture_loader.gd,
## aber ohne dessen dauerhaften Zwischenspeicher (siehe _map_ref)
static func _load_map() -> Texture2D:
	if AudioLoader.can_load_imported(MAP_PATH):
		var imported := load(MAP_PATH) as Texture2D
		if imported != null:
			return imported
	if _map_ref != null:
		var cached: Variant = _map_ref.get_ref()
		if cached is Texture2D:
			return cached
	if not FileAccess.file_exists(MAP_PATH):
		return null
	var image := Image.load_from_file(ProjectSettings.globalize_path(MAP_PATH))
	if image == null or image.is_empty():
		return null
	image.generate_mipmaps()
	var texture := ImageTexture.create_from_image(image)
	_map_ref = weakref(texture)
	return texture


func _layout() -> void:
	var u := minf(size.y / 648.0, size.x / 1152.0)
	if u <= 0.0:
		return
	var cx := size.x * 0.5
	var oy := (size.y - 648.0 * u) * 0.5
	_globe_center = Vector2(cx + GLOBE_OFFSET.x * u, oy + GLOBE_OFFSET.y * u)
	_globe_r = GLOBE_RADIUS * u
	var reach := 0.0
	for corner: Vector2 in [Vector2.ZERO, Vector2(size.x, 0.0), Vector2(0.0, size.y), size]:
		reach = maxf(reach, corner.distance_to(_globe_center))
	_iris_max = reach / maxf(_globe_r, 1.0) + 0.6
	if _mat != null:
		_mat.set_shader_parameter("rect_size", size)
		_mat.set_shader_parameter("center", _globe_center)
		_mat.set_shader_parameter("radius", _globe_r)
	if _dust_mat != null:
		_dust_mat.set_shader_parameter("rect_size", size)
		_dust_mat.set_shader_parameter("focal", size.y * DUST_FOCAL)
	_place(_kicker, oy + KICKER_Y * u, 16.0)
	_place(_title, oy + TITLE_Y * u, 34.0)
	_place(_mission, oy + MISSION_Y * u, 18.0)
	_steps.position = Vector2(cx + BOX_OFFSET.x * u, oy + BOX_OFFSET.y * u)
	_steps.pivot_offset = _steps.size * 0.5


func _place(label: HoloLabel, y: float, height: float) -> void:
	label.position = Vector2(0.0, y)
	label.size = Vector2(size.x, height)
	label.pivot_offset = label.size * 0.5


# ==============================================================================
#  UHR DER KUGEL
# ==============================================================================

## Übergabe (launch_sequence.gd): Uhr ab jetzt, hinterlegt für den Ladeschirm
func start_clock() -> void:
	_epoch_us = Time.get_ticks_usec()
	_adopted = false
	Engine.set_meta(CLOCK_META, {"usec": _epoch_us, "spin0": _spin0, "tilt0": _tilt0, "ms": Time.get_ticks_msec()})
	_update_globe(_epoch_us)


## Ladeschirm: Uhr der Übergabe übernehmen (dann steht die Kugel genau wie im letzten Bild der Fahrt und sucht ihre
## Stadt erst in type_in) – sonst eine eigene, mit der Stadt gleich vorn. Der Stempel wird dabei verbraucht.
func adopt_clock() -> void:
	if Engine.has_meta(CLOCK_META):
		var stamp: Variant = Engine.get_meta(CLOCK_META)
		Engine.remove_meta(CLOCK_META)
		if stamp is Dictionary and (stamp as Dictionary).has("usec") \
				and Time.get_ticks_msec() - int((stamp as Dictionary).get("ms", 0)) < CLOCK_FRESH_MS:
			var clock := stamp as Dictionary
			_epoch_us = int(clock["usec"])
			_spin0 = float(clock.get("spin0", _spin0))
			_tilt0 = float(clock.get("tilt0", _tilt0))
			_adopted = true
	if not _adopted:
		_epoch_us = Time.get_ticks_usec()
		_spin0 = _front_spin()
		_tilt0 = _city_tilt()
	_update_globe(Time.get_ticks_usec())


## Drehung, bei der die Stadt CITY_AZIMUTH neben der Bildmitte steht (Ry(spin) addiert spin zum Winkel atan2(x, z);
## die Stadt liegt in der Welt bei lon + 180°, siehe WorldCities.direction)
func _front_spin() -> float:
	return CITY_AZIMUTH - (deg_to_rad(float(_city.get("lon", 0.0))) - PI)


func _city_tilt() -> float:
	return clampf(deg_to_rad(float(_city.get("lat", 0.0))) * TILT_PER_LAT, -TILT_MAX, TILT_MAX)


func _seek_k(now: int) -> float:
	if _seek_us < 0:
		return 0.0
	var k := clampf(float(now - _seek_us) / (SEEK_TIME * 1000000.0), 0.0, 1.0)
	return k * k * (3.0 - 2.0 * k)


func _spin_at(now: int) -> float:
	return _spin0 + SPIN_SPEED * float(now - _epoch_us) / 1000000.0 + _seek_spin * _seek_k(now)


func _tilt_at(now: int) -> float:
	return _tilt0 + _seek_tilt * _seek_k(now)


## Zielmarke 0..1: blendet mit dem Aufschalten auf
func _city_on(now: int) -> float:
	if _lock_us < 0 or now < _lock_us:
		return 0.0
	return clampf(float(now - _lock_us) / 120000.0, 0.0, 1.0)


## Ansicht = Rx(tilt) * Ry(spin) * Welt – dieselbe Rechnung wie im Shader
static func _view_dir(v: Vector3, spin: float, tilt: float) -> Vector3:
	var cs := cos(spin)
	var ss := sin(spin)
	var r := Vector3(v.x * cs + v.z * ss, v.y, -v.x * ss + v.z * cs)
	var ct := cos(tilt)
	var st := sin(tilt)
	return Vector3(r.x, r.y * ct - r.z * st, r.y * st + r.z * ct)


func _update_globe(now: int) -> void:
	if _mat == null:
		return
	_mat.set_shader_parameter("spin", _spin_at(now))
	_mat.set_shader_parameter("tilt", _tilt_at(now))
	_mat.set_shader_parameter("city_on", _city_on(now))
	_mat.set_shader_parameter("lock_t", float(now - _lock_us) / 1000000.0 if _lock_us >= 0 and now >= _lock_us else 0.0)


func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	if _zooming:
		_marks.queue_redraw()
		return   # im Zoom setzt set_zoom alle Uniforms – hier liefe sonst die Ladedrehung dagegen
	_update_globe(now)
	if _typing and not _lock_sounded and _lock_us >= 0 and now >= _lock_us:
		_lock_sounded = true
		HoloSounds.play(HoloSounds.MAP_LOCK, -4.0)
	_marks.queue_redraw()


# ==============================================================================
#  ABLAUF
# ==============================================================================

func type_in() -> void:
	if _typing:
		return
	_typing = true
	var now := Time.get_ticks_usec()
	if _adopted:
		# Zielsuche: aus der Drehung der Übergabe in SEEK_TIME so weit weiter (kürzester Weg), dass die Stadt am Ende auf
		# CITY_AZIMUTH steht – danach dreht die Kugel im alten Tempo weiter, die Stadt wandert nach rechts
		_seek_us = now
		var end_us := now + int(SEEK_TIME * 1000000.0)
		var natural := _spin0 + SPIN_SPEED * float(end_us - _epoch_us) / 1000000.0
		_seek_spin = wrapf(_front_spin() - natural, -PI, PI)
		_seek_tilt = _city_tilt() - _tilt0
		_lock_us = end_us
	else:
		_lock_us = now + int(LOCK_DELAY * 1000000.0)
	_title.type_in()
	_mission.type_in(MISSION_DELAY)


func settled() -> bool:
	if not _typing or _lock_us < 0:
		return false
	return _title_done and _mission_done and Time.get_ticks_usec() >= _lock_us + int(LOCK_ANIM * 1000000.0)


func set_stage(text: String, progress: float) -> void:
	_steps.set_stage(text, progress)


func complete() -> void:
	_steps.complete()


## Aufdecken als reine Funktion der Zeit seit Beginn (eine Pause springt an die richtige Stelle, nichts friert halb ein,
## das länger als ein Bild steht)
func set_reveal(t: float) -> void:
	_collapse(t)
	if _mat == null:
		_bg.modulate.a = 1.0 - clampf((t - IRIS_START) / IRIS_TIME, 0.0, 1.0)
		return
	_mat.set_shader_parameter("flash", sin(clampf(t / FLASH_TIME, 0.0, 1.0) * PI) * 0.9)
	var k := clampf((t - IRIS_START) / IRIS_TIME, 0.0, 1.0)
	_mat.set_shader_parameter("iris", k * k * (3.0 - 2.0 * k) * _iris_max)


## Schrift, Kasten und Schild klappen zur Mittellinie (wie ein Holo-Rahmen beim Seitenwechsel) – Aufdecken und Zoom
func _collapse(t: float) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var c := clampf(t / COLLAPSE_TIME, 0.0, 1.0)
	var bright := 1.0 + 0.9 * sin(c * PI)
	var alpha := 1.0 - smoothstep(0.55, 1.0, c)
	for item: Control in [_kicker, _title, _mission, _steps]:
		item.pivot_offset = item.size * 0.5
		item.scale = Vector2(1.0 + 0.05 * c, maxf(1.0 - c * c, 0.02))
		item.modulate = Color(bright, bright, bright, alpha)
	_marks.modulate.a = 1.0 - c


# ==============================================================================
#  ZOOM INS SPIEL – Kurven (alle rein, alle statisch)
# ==============================================================================

## Kubische Hermite-Kurve von 0 nach 1 mit Anfangs- und Endtempo v0/v1 (1 = Durchschnittstempo). Bleibt für Werte bis
## etwa 3 monoton. Damit hängen Sturzflug und Abstieg der Spielkamera tempogleich aneinander.
static func hermite(s: float, v0: float, v1: float) -> float:
	var x := clampf(s, 0.0, 1.0)
	return v0 * x + (3.0 - 2.0 * v0 - v1) * x * x + (v0 + v1 - 2.0) * x * x * x


## Ableitung von hermite nach s (Tempo im Anteil je Anteil) – außerhalb von 0..1 steht die Kurve: 0
static func hermite_rate(s: float, v0: float, v1: float) -> float:
	if s < 0.0 or s > 1.0:
		return 0.0
	return v0 + 2.0 * (3.0 - 2.0 * v0 - v1) * s + 3.0 * (v0 + v1 - 2.0) * s * s


## Gedämpfte Feder für Drehung und Neigung (Beat 1): 1 − e^(−ζωt)(cos ω_d t + ζω/ω_d · sin ω_d t), ≈ 3 % Überschwingen,
## ab SPRING_HOLD_FROM sanft auf genau 1 gezogen – bei ZOOM_CENTER_TIME steht die Stadt exakt vorn.
static func spring(t: float) -> float:
	if t <= 0.0:
		return 0.0
	var zw := SPRING_ZETA * SPRING_OMEGA
	var wd := SPRING_OMEGA * sqrt(1.0 - SPRING_ZETA * SPRING_ZETA)
	var w := 1.0 - exp(-zw * t) * (cos(wd * t) + zw / wd * sin(wd * t))
	return lerpf(w, 1.0, smoothstep(SPRING_HOLD_FROM, ZOOM_CENTER_TIME, t))


## Tangenten der Tempokurve nach Fritsch–Carlson (monoton, kein Rückwärtsflug): Anfangstempo 0, Endtempo so, dass ln(Höhe)
## am Übergang mit RAMP_END_RATE je Sekunde fällt
static func _ramp_tangents() -> PackedFloat32Array:
	if not _ramp_m.is_empty():
		return _ramp_m
	var n := RAMP_KEYS.size()
	var d := PackedFloat32Array()
	d.resize(n - 1)
	for i in n - 1:
		var a: Vector2 = RAMP_KEYS[i]
		var b: Vector2 = RAMP_KEYS[i + 1]
		d[i] = (b.y - a.y) / (b.x - a.x)
	var m := PackedFloat32Array()
	m.resize(n)
	m[0] = 0.0
	m[n - 1] = RAMP_END_RATE / log(DIVE_H0 / DIVE_H1)
	for i in range(1, n - 1):
		m[i] = 0.0 if d[i - 1] * d[i] <= 0.0 else (d[i - 1] + d[i]) * 0.5
	for i in n - 1:
		if is_zero_approx(d[i]):
			m[i] = 0.0
			m[i + 1] = 0.0
			continue
		var al := m[i] / d[i]
		var be := m[i + 1] / d[i]
		var q := al * al + be * be
		if q > 9.0:
			var tau := 3.0 / sqrt(q)
			m[i] = tau * al * d[i]
			m[i + 1] = tau * be * d[i]
	_ramp_m = m
	return m


## Anteil am Logarithmus der Höhe zur Zeit t (0 bei DIVE_START, 1 am Übergang, danach linear mit dem Endtempo weiter)
static func ramp(t: float) -> float:
	var m := _ramp_tangents()
	var n := RAMP_KEYS.size()
	var first: Vector2 = RAMP_KEYS[0]
	var last: Vector2 = RAMP_KEYS[n - 1]
	if t <= first.x:
		return 0.0
	if t >= last.x:
		return last.y + m[n - 1] * (t - last.x)
	for i in n - 1:
		var a: Vector2 = RAMP_KEYS[i]
		var b: Vector2 = RAMP_KEYS[i + 1]
		if t <= b.x:
			var dx := b.x - a.x
			var u := (t - a.x) / dx
			var u2 := u * u
			var u3 := u2 * u
			return (2.0 * u3 - 3.0 * u2 + 1.0) * a.y + (u3 - 2.0 * u2 + u) * dx * m[i] + (3.0 * u2 - 2.0 * u3) * b.y \
				+ (u3 - u2) * dx * m[i + 1]
	return last.y


## Tempo von ramp je Sekunde
static func ramp_rate(t: float) -> float:
	var m := _ramp_tangents()
	var n := RAMP_KEYS.size()
	var first: Vector2 = RAMP_KEYS[0]
	var last: Vector2 = RAMP_KEYS[n - 1]
	if t <= first.x:
		return 0.0
	if t >= last.x:
		return m[n - 1]
	for i in n - 1:
		var a: Vector2 = RAMP_KEYS[i]
		var b: Vector2 = RAMP_KEYS[i + 1]
		if t <= b.x:
			var dx := b.x - a.x
			var u := (t - a.x) / dx
			var u2 := u * u
			return ((6.0 * u2 - 6.0 * u) * a.y + (3.0 * u2 - 4.0 * u + 1.0) * dx * m[i] + (6.0 * u - 6.0 * u2) * b.y
				+ (3.0 * u2 - 2.0 * u) * dx * m[i + 1]) / dx
	return m[n - 1]


## Tempo am Ende des Sturzflugs: Logarithmus der Höhe je Sekunde (die Spielkamera sinkt mit diesem Tempo los)
static func dive_log_rate() -> float:
	return log(DIVE_H0 / DIVE_H1) * _ramp_tangents()[RAMP_KEYS.size() - 1]


## Rollen am Ende des Sturzflugs in rad/s (die Spielkamera dreht mit diesem Tempo weiter) – roll = DIVE_ROLL · ramp
static func dive_roll_rate() -> float:
	return DIVE_ROLL * _ramp_tangents()[RAMP_KEYS.size() - 1]


## Höhe über der Oberfläche (Kugelradien) vor dem Übergang
static func dive_h(t: float) -> float:
	return DIVE_H0 * pow(DIVE_H1 / DIVE_H0, ramp(t))


## Punsch in den Sturz (Beat 5): 0, Gipfel 1 nach PUMP_RISE, klingt aus (am Übergang längst 0)
static func pump(t: float) -> float:
	var u := (t - PUMP_AT) / PUMP_RISE
	if u <= 0.0:
		return 0.0
	return u * exp(1.0 - u)


## Rechteck-Glocke mit weichen Kanten: 1 zwischen a und b (je w Rampe)
static func _hat(x: float, a: float, b: float, w: float) -> float:
	return smoothstep(a - w, a, x) * (1.0 - smoothstep(b, b + w, x))


## Wertrauschen in einer Dimension (−1..1) – das Grollen der Linse als reine Funktion der Zeit
static func _vnoise1(x: float, seed: float) -> float:
	var i := floorf(x)
	var f := x - i
	f = f * f * (3.0 - 2.0 * f)
	var a := fposmod(sin(i * 127.1 + seed * 311.7) * 43758.5453, 1.0)
	var b := fposmod(sin((i + 1.0) * 127.1 + seed * 311.7) * 43758.5453, 1.0)
	return lerpf(a, b, f) * 2.0 - 1.0


# ==============================================================================
#  ZOOM INS SPIEL – Ablauf
# ==============================================================================

## Andere Zielstadt (Kontext von main.gd). Vor begin_zoom aufrufen – die Drehung zum Ziel rechnet mit ihr.
func set_city(p_city: Dictionary) -> void:
	if p_city.is_empty() or str(p_city.get("key", "")) == str(_city.get("key", "?")):
		return
	_city = p_city.duplicate()
	_city_dir = WorldCities.city_direction(_city)
	if _mat != null:
		_mat.set_shader_parameter("city_dir", _city_dir)
	_marks.queue_redraw()


func city() -> Dictionary:
	return _city.duplicate()


## Linse (loading_lens.gdshader, gehört intro_screen): set_zoom stellt ihre Werte, solange es dieses Bild gibt
func set_lens(material: ShaderMaterial) -> void:
	_lens = material


## Zoom beginnt (intro_screen.finish). ground = Spielkamera am Übergang und was das Raster zeichnet:
##   zoom (m), fov (Grad), pitch (Grad), yaw (rad, camera_rig.rotation.y), pivot (Vector2, Welt x/z), plane (Boden
##   relativ zum Pivot, m), squad (Vector2, Ziel der Zielklammern), cell (m) und origin (Vector2) des Blockrasters,
##   freeform (bool) mit roads (PackedVector4Array: Mittellinien-Strecken a.xz/b.xz), road_hw (PackedFloat32Array: halbe
##   Fahrbahnbreite je Strecke), houses (PackedVector4Array: min.xz/max.xz) und field (Rect2, Spielfeld).
func begin_zoom(ground: Dictionary) -> void:
	if _zooming:
		return
	_zooming = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for key: String in _z_ground.keys():
		if ground.has(key):
			_z_ground[key] = ground[key]
	var now := Time.get_ticks_usec()
	_z_spin0 = _spin_at(now)
	_z_tilt0 = _tilt_at(now)
	# Stadt GENAU nach vorn: Ry(spin) bringt sie auf x = 0 (siehe _front_spin mit Azimut 0), Rx(Breite) auf die Mitte;
	# kürzester Weg ab der Drehung, die die Kugel am Ende des Zentrierens von selbst hätte
	var lon := deg_to_rad(float(_city.get("lon", 0.0)))
	var face := PI - lon
	var drift := _z_spin0 + SPIN_SPEED * ZOOM_CENTER_TIME
	_z_spin1 = drift + wrapf(face - drift, -PI, PI)
	_z_tilt1 = deg_to_rad(float(_city.get("lat", 0.0)))
	_z_center0 = _globe_center
	_z_r0 = _globe_r
	# Orbitalnetz: Radius so, dass die Kamera ihn bei NET_CROSS_AT kreuzt; Ringebene fast längs der Flugbahn
	_net_r = 1.0 + dive_h(NET_CROSS_AT)
	var n := NET_NORMAL.normalized()
	_net_e1 = n.cross(Vector3(0.0, 0.0, 1.0)).normalized()
	_net_e2 = n.cross(_net_e1).normalized()
	_bolt_world.clear()
	if _mat != null:
		var lat := _z_tilt1
		_mat.set_shader_parameter("city_dir", _city_dir)
		_mat.set_shader_parameter("city_east", Vector3(-cos(lon), 0.0, sin(lon)))
		_mat.set_shader_parameter("city_north", Vector3(sin(lon) * sin(lat), cos(lat), cos(lon) * sin(lat)))
		_mat.set_shader_parameter("iris", 0.0)
		_mat.set_shader_parameter("cloud_unit", float(_z_ground["zoom"]))
		_mat.set_shader_parameter("cloud_deck", Vector2(DECK_LO, DECK_HI))
		_mat.set_shader_parameter("grid_cell", float(ground.get("cell", 16.5)))
		_mat.set_shader_parameter("grid_origin", ground.get("origin", Vector2(33.0, 33.0)))
		_mat.set_shader_parameter("sat_mode", 1)
		_mat.set_shader_parameter("sun_view", SUN_VIEW.normalized())
		_mat.set_shader_parameter("grid_wave_at", ground.get("squad", Vector2.ZERO))
		_upload_map(ground)


## Freie Karte: Straßen, Häuser und Spielfeld als Datentextur für das Raster (Shader road_data/road_mode). Sonst bleibt
## das Blockraster der Rasterstadt.
func _upload_map(ground: Dictionary) -> void:
	var free: bool = ground.get("freeform") == true
	var field: Rect2 = ground["field"] if ground.get("field") is Rect2 else Rect2()
	_mat.set_shader_parameter("road_mode", 1 if free else 0)
	_mat.set_shader_parameter("field_box", Vector4(field.position.x, field.position.y, field.end.x, field.end.y)
		if free and field.has_area() else Vector4.ZERO)
	var segs: PackedVector4Array = ground["roads"] if free and ground.get("roads") is PackedVector4Array \
		else PackedVector4Array()
	var widths: PackedFloat32Array = ground["road_hw"] if ground.get("road_hw") is PackedFloat32Array \
		else PackedFloat32Array()
	var boxes: PackedVector4Array = ground["houses"] if free and ground.get("houses") is PackedVector4Array \
		else PackedVector4Array()
	var n := mini(segs.size(), MAX_ROAD_SEGS)
	var m := mini(boxes.size(), MAX_HOUSES)
	_mat.set_shader_parameter("road_n", n)
	_mat.set_shader_parameter("house_n", m)
	if n == 0 and m == 0:
		return
	# Zeile 0 Strecken, Zeile 1 halbe Breite (in x), Zeile 2 Häuser – je MAX_ROAD_SEGS Texel RGBA32F
	var data := PackedFloat32Array()
	data.resize(MAX_ROAD_SEGS * 3 * 4)
	data.fill(0.0)
	for i in n:
		var seg := segs[i]
		data[i * 4] = seg.x
		data[i * 4 + 1] = seg.y
		data[i * 4 + 2] = seg.z
		data[i * 4 + 3] = seg.w
		data[(MAX_ROAD_SEGS + i) * 4] = widths[i] if i < widths.size() else 3.0
	for i in m:
		var box := boxes[i]
		var at := (MAX_ROAD_SEGS * 2 + i) * 4
		data[at] = box.x
		data[at + 1] = box.y
		data[at + 2] = box.z
		data[at + 3] = box.w
	var image := Image.create_from_data(MAX_ROAD_SEGS, 3, false, Image.FORMAT_RGBAF, data.to_byte_array())
	_mat.set_shader_parameter("road_data", ImageTexture.create_from_image(image))


## Lage der Kugel zur Zeit t (siehe Drehbuch). Bis ZOOM_JUNCTION rechnet das Bild alles selbst; danach kommt die Höhe aus
## der Spielkamera (ground.log/rate). Rein: dieselbe Zeit gibt dieselbe Lage (Schweif und Blitz rechnen damit zurück).
func _geo(t: float, vs: Vector2, ground: Dictionary) -> Geo:
	var g := Geo.new()
	var a := spring(t)
	g.spin = lerpf(_z_spin0 + SPIN_SPEED * t, _z_spin1, a)
	g.tilt = lerpf(_z_tilt0, _z_tilt1, a)
	var c := smoothstep(0.0, ZOOM_CENTER_TIME, t)
	g.center = _z_center0.lerp(vs * 0.5, c)
	var r_a := lerpf(_z_r0, ZOOM_R1 * vs.y, c)
	r_a *= 1.0 - PULL_BACK * sin(PI * clampf(t / PULL_BACK_TIME, 0.0, 1.0))
	r_a *= 1.0 - BREATH * sin(PI * clampf((t - BREATH_FROM) / (BREATH_TO - BREATH_FROM), 0.0, 1.0))
	var j := t - ZOOM_JUNCTION
	g.h = DIVE_H0
	if t < DIVE_START:
		g.persp = ZOOM_PERSP0 * smoothstep(0.0, DIVE_START, t)   # erst wird aus der flachen Kugel eine nahe
	else:
		if j < 0.0:
			g.h = dive_h(t)
			g.rate = log(DIVE_H0 / DIVE_H1) * ramp_rate(t)
		else:
			g.h = DIVE_H1 * exp(-float(ground.get("log", dive_log_rate() * j)))
			g.rate = float(ground.get("rate", dive_log_rate()))
		g.persp = 1.0 / sqrt(maxf((1.0 + g.h) * (1.0 + g.h) - 1.0, 1e-8))
	g.cam_d = sqrt(1.0 + 1.0 / (g.persp * g.persp)) if g.persp > 1e-4 else 1e6
	g.radius = r_a * (g.persp / ZOOM_PERSP0 if t >= DIVE_START else 1.0) * (1.0 + PUMP * pump(t))
	g.roll = DIVE_ROLL * ramp(t) if t > DIVE_START else 0.0
	return g


## Punkt im Blickraum der Kugel (nach Drehung/Neigung, Kugelmitte = 0, Kamera auf +z) -> Bildpunkt (oben links)
static func _to_screen(g: Geo, v: Vector3) -> Vector2:
	var gg := Vector2(v.x, v.y)
	if g.persp > 1e-4:
		gg /= maxf(g.cam_d - v.z, 1e-4) * g.persp
	var s := gg.rotated(-g.roll)
	return g.center + Vector2(s.x, -s.y) * g.radius


## Kamera über der Stadt zur Zeit t vor dem Übergang (Shader gcam): Abstand, Neigung, Drehung, Brennweite
func _cam_before(t: float, vs: Vector2, g: Geo) -> Vector4:
	var yaw0 := float(_z_ground["yaw"])
	return Vector4(float(_z_ground["zoom"]) * g.h / DIVE_H1, deg_to_rad(float(_z_ground["pitch"])),
		yaw0 + g.roll - DIVE_ROLL, vs.y * 0.5 / tan(deg_to_rad(clampf(float(_z_ground["fov"]), 5.0, 150.0)) * 0.5))


## Zoom als reine Funktion der Zeit seit begin_zoom (siehe Drehbuch im Kopf). Bis ZOOM_JUNCTION rechnet das Bild alles
## selbst; danach führt die Spielkamera, ground = {log: ln(Starthöhe / Höhe der Spielkamera), rate: dessen Tempo je
## Sekunde, zoom (m), pitch (Grad), yaw (rad), fov (Grad), pivot (Vector2)}. Fehlt ground, läuft es mit dem Endtempo des
## Sturzflugs weiter.
func set_zoom(t: float, ground := {}) -> void:
	if not _zooming:
		return
	_collapse(t)
	var j := t - ZOOM_JUNCTION
	if _mat == null:
		modulate.a = 1.0 - smoothstep(WORLD_FADE_FROM, WORLD_FADE_TO, j)
		return
	var vs := size if size.x > 0.0 and size.y > 0.0 else Vector2(1152.0, 648.0)
	var g := _geo(t, vs, ground)
	_zt = t
	_zg = g
	var h := g.h

	# KAMERA ÜBER DER STADT für Wolken und Raster (Shader gcam/gpivot, siehe dort): bis zum Übergang gedacht – über dem
	# Startpivot in Starthöhe × h / DIVE_H1, gedreht mit dem Rollen –, danach die echte Spielkamera aus ground.
	var yaw0 := float(_z_ground["yaw"])
	var cam := _cam_before(t, vs, g)
	var pivot: Vector2 = _z_ground["pivot"]
	if j >= 0.0:
		var cam_yaw := cam.z
		if ground.has("yaw"):
			cam_yaw = float(ground["yaw"])
			g.roll = DIVE_ROLL + cam_yaw - yaw0
		else:
			g.roll = DIVE_ROLL + dive_roll_rate() * j
			cam_yaw = yaw0 + dive_roll_rate() * j
		var cam_fov := float(ground.get("fov", _z_ground["fov"]))
		cam = Vector4(float(ground.get("zoom", cam.x)), deg_to_rad(float(ground.get("pitch", _z_ground["pitch"]))),
			cam_yaw, vs.y * 0.5 / tan(deg_to_rad(clampf(cam_fov, 5.0, 150.0)) * 0.5))
		if ground.get("pivot") is Vector2:
			pivot = ground["pivot"]
	var plane := float(_z_ground["plane"])
	var hr := h / DIVE_H1
	var diving := t >= DIVE_START
	# Raster „landet“: schwebt erst so hoch, dass es 1,7-mal so groß erscheint (näher an der Kamera), legt sich ab
	var land := smoothstep(GRID_FROM, GRID_LANDED, j)
	var lift := cam.x * (1.0 - 1.0 / (1.0 + 0.7 * (1.0 - land) * (1.0 - land)))
	# Zielklammern: aus der Bildmitte auf den Trupp, der nicht in der Mitte stehen muss (intro_screen rahmt den
	# Kartenkern und schwenkt erst im Abstieg zum Trupp)
	var aim := smoothstep(GRID_FROM, GRID_LANDED - 0.1, j)
	var squad_sp := _project(_z_ground["squad"], plane, cam, pivot) * aim

	# --- Kugel, Raum, Einrasten (Beat 1–2) ---
	_mat.set_shader_parameter("center", g.center)
	_mat.set_shader_parameter("radius", g.radius)
	_mat.set_shader_parameter("persp", g.persp)
	_mat.set_shader_parameter("spin", g.spin)
	_mat.set_shader_parameter("tilt", g.tilt)
	_mat.set_shader_parameter("roll", g.roll)
	_mat.set_shader_parameter("city_on", 1.0)
	_mat.set_shader_parameter("lock_t", 10.0)
	_mat.set_shader_parameter("ui_fade", 1.0 - smoothstep(0.85, 1.3, t))
	_mat.set_shader_parameter("mark_fade", 1.0 - smoothstep(DIVE_START + 0.25, DIVE_START + 0.85, t))
	_mat.set_shader_parameter("zoom_lock", t - ZOOM_LOCK_AT if t >= ZOOM_LOCK_AT else -1.0)
	_mat.set_shader_parameter("lock_rings", t - ZOOM_LOCK_AT if t >= ZOOM_LOCK_AT and t < ZOOM_LOCK_AT + 1.2 else -1.0)
	var since_lock := maxf(t - ZOOM_LOCK_AT, 0.0)
	_mat.set_shader_parameter("flash", 0.4 * smoothstep(ZOOM_LOCK_AT - 0.04, ZOOM_LOCK_AT, t) * exp(-since_lock * 9.0))
	_mat.set_shader_parameter("sat_in", smoothstep(0.0, 0.15, t))
	var link := Vector3.ZERO
	var landed := Vector3.ZERO
	for i in 3:
		var at := float(LINK_AT[i])
		link[i] = smoothstep(at, at + LINK_GROW, t)
		var since := t - (at + LINK_GROW)
		landed[i] = exp(-since * 9.0) if since >= 0.0 else 0.0
	_mat.set_shader_parameter("link_k", link)
	_mat.set_shader_parameter("link_land", landed)
	_set_trail(t, vs, g)
	_mat.set_shader_parameter("sky_k", smoothstep(0.7, 1.1, t))
	_mat.set_shader_parameter("sky_focal", ZOOM_R1 * vs.y / ZOOM_PERSP0)
	# Schärfeverlagerung auf den Held-Satelliten (Beat 3)
	_mat.set_shader_parameter("defocus", 0.55 * smoothstep(1.55, 1.75, t) * (1.0 - smoothstep(1.88, 2.05, t)))

	# --- Annäherung (Beat 3–5) ---
	_mat.set_shader_parameter("atmo", 1.0 + 1.5 * (1.0 - smoothstep(0.15, 2.5, h)))
	_mat.set_shader_parameter("haze", 0.85 * (1.0 - smoothstep(0.04, 1.0, h)))
	_mat.set_shader_parameter("detail_on", 1.0 - smoothstep(0.1, 0.9, h))
	_mat.set_shader_parameter("life_on", smoothstep(0.0, 0.4, t))
	_mat.set_shader_parameter("life_h", h)
	var sun := _set_sun(t, j, g)
	_mat.set_shader_parameter("bloom_k", 1.0 - smoothstep(0.2, 1.2, h))
	_mat.set_shader_parameter("dome_k", smoothstep(2.7, 3.05, t) * (1.0 - smoothstep(0.075, 0.115, h)))
	_mat.set_shader_parameter("ping", Vector2(t - float(PING_AT[0]), t - float(PING_AT[1])))

	# --- Wolken, Gewitter, Tunnel, Durchbruch (Beat 6–7, nach der Kamerahöhe hr) ---
	_mat.set_shader_parameter("gcam", cam)
	_mat.set_shader_parameter("gpivot", pivot)
	_mat.set_shader_parameter("gplane", plane)
	_mat.set_shader_parameter("cloud_on", 1.0 - smoothstep(CLOUD_OUT_FROM, CLOUD_OUT_TO, j) if diving else 0.0)
	_mat.set_shader_parameter("whiteout", smoothstep(WHITE_IN_FROM, WHITE_IN_TO, hr) if diving else 0.0)
	_mat.set_shader_parameter("deck_open", smoothstep(DECK_OPEN_FROM, DECK_OPEN_TO, hr) if diving else 0.0)
	_mat.set_shader_parameter("world_fade", smoothstep(WORLD_FADE_HR_FROM, WORLD_FADE_HR_TO, hr) if diving else 0.0)
	_mat.set_shader_parameter("under_glow", smoothstep(3.75, 4.25, t) if diving else 0.0)
	var bolt := _set_bolt(t, vs, g, cam, pivot, plane)
	var u_deck := log(DECK_FLASH_HR / hr) if diving else -1.0    # ≈ Sekunden seit dem Blitz in der Decke
	var deck_flash := 0.55 * smoothstep(-0.015, 0.0, u_deck) * exp(-maxf(u_deck, 0.0) * 13.0) if u_deck > -0.02 \
		and u_deck < 0.5 else 0.0
	_mat.set_shader_parameter("deck_flash", deck_flash)
	var u_breach := log(DECK_OPEN_FROM / hr) if diving else -1.0   # ≈ Sekunden seit dem Durchbruch (≈ 1 ln/s)

	# --- Unter der Decke (Beat 8): Raster landet, Welle läuft mit den Drahthäusern vom Trupp aus ---
	_mat.set_shader_parameter("grid_on", smoothstep(GRID_FROM, GRID_FROM + 0.3, j) * (1.0 - smoothstep(GRID_OUT_FROM, GRID_OUT_TO, j)))
	_mat.set_shader_parameter("grid_lift", lift)
	_mat.set_shader_parameter("grid_wave", maxf(j - GRID_FROM, 0.0) / (GRID_LANDED - GRID_FROM) * vs.length() * 0.55)
	_mat.set_shader_parameter("grid_wave_m", maxf(j - GRID_FROM, 0.0) * SCAN_SPEED + 6.0 if j > GRID_FROM else 0.0)
	_mat.set_shader_parameter("reticle", lerpf(0.34, 0.075, smoothstep(GRID_FROM, GRID_LANDED - 0.05, j)) * vs.y)
	_mat.set_shader_parameter("reticle_at", squad_sp)

	var dust := _set_dust(t, j, h, g, ground)
	_mat.set_shader_parameter("tunnel_travel", float(dust["travel"]))
	_net.queue_redraw()
	_set_lens(t, j, vs, g, sun, bolt, u_breach, float(dust["entry"]))

	# Stand für Telemetrie und Töne (intro_screen.gd, loading_telemetry.gd)
	var cv := _view_dir(_city_dir, g.spin, g.tilt)
	var city_vis := 1.0 if g.persp < 1e-4 else smoothstep(1.0 / g.cam_d, 1.0 / g.cam_d + 0.2, cv.z)
	var cam_h := cam.x * sin(cam.y) - plane
	var alt := cam_h if j >= 0.0 else (float(_z_ground["zoom"]) * sin(deg_to_rad(float(_z_ground["pitch"]))) - plane) \
		* pow(hr, ALT_EXP)
	_zstate = {"t": t, "center": g.center, "radius": g.radius, "h": h, "hr": hr, "rate": g.rate, "alt_m": alt,
		"city_px": _to_screen(g, cv), "city_vis": city_vis, "hero_px": dust["hero_px"], "hero_k": dust["hero_k"],
		"hero_size": dust["hero_size"], "bead": sun["bead"], "sun_px": sun["px"], "breach_u": u_breach,
		"bolt_u": t - BOLT_AT, "bolt_px": bolt["px"], "deck_flash": deck_flash, "entry": dust["entry"],
		"squad_px": vs * 0.5 + Vector2(squad_sp.x, -squad_sp.y), "reticle": lerpf(0.34, 0.075,
		smoothstep(GRID_FROM, GRID_LANDED - 0.05, j)) * vs.y, "roll": g.roll}


## Stand des letzten set_zoom (siehe dort): t, center, radius, h, hr (Kamerahöhe in Übergangshöhen), rate (ln/s), alt_m
## (Höhe für die Anzeige), city_px/city_vis, hero_px/hero_k/hero_size, bead, sun_px, breach_u (≈ s seit dem Durchbruch,
## < 0 davor), bolt_u (s seit dem Blitz), bolt_px, deck_flash, entry (Plasma), squad_px, reticle, roll
func zoom_state() -> Dictionary:
	return _zstate


## Lichtschweif der Zielmarke beim Herumreißen (Beat 1): wo sie vor 0,07 s stand, in Kugelkoordinaten dieses Bildes
func _set_trail(t: float, vs: Vector2, g: Geo) -> void:
	var k := smoothstep(0.02, 0.12, t) * (1.0 - smoothstep(0.62, 0.8, t))
	_mat.set_shader_parameter("trail_k", k)
	if k <= 0.0:
		return
	var back := _geo(maxf(t - 0.07, 0.0), vs, {})
	var px := _to_screen(back, _view_dir(_city_dir, back.spin, back.tilt))
	var s := (px - g.center) / maxf(g.radius, 1.0)
	_mat.set_shader_parameter("city_trail", Vector2(s.x, -s.y).rotated(g.roll))


## SONNE (Beat 3–4): fest im Blickraum; ihr Stoßparameter (1 + h) · sin 27° entscheidet über Sichtbarkeit, Rötung und
## die Perle des Diamantrings (genau bei 1 = am Rand). Rückgabe für Linse und Telemetrie: {px, vis, bead, veil, on, col}
func _set_sun(t: float, j: float, g: Geo) -> Dictionary:
	var sv := SUN_VIEW.normalized()
	var on := smoothstep(SUN_FROM, SUN_TO, t) * (1.0 - smoothstep(3.1, 3.5, t)) if j < 0.0 else 0.0
	var b_sun := (1.0 + g.h) * sqrt(1.0 - sv.z * sv.z)
	var vis := smoothstep(1.0, 1.006, b_sun)
	var bead := exp(-pow((b_sun - 1.002) / 0.022, 2.0)) * on
	var veil := exp(-pow((b_sun - 1.001) / 0.012, 2.0)) * on
	var redden := 1.0 - smoothstep(1.0, 1.07, b_sun)
	var col := Color(1.0, 0.97, 0.92).lerp(Color(1.0, 0.46, 0.2), redden)
	var px := Vector2(-1000.0, -1000.0)
	if g.persp > 1e-4:
		var s := Vector2(sv.x, sv.y) / (-sv.z * g.persp)
		s = s.rotated(-g.roll)
		px = g.center + Vector2(s.x, -s.y) * g.radius
	_mat.set_shader_parameter("sun_on", on)
	_mat.set_shader_parameter("sun_vis", vis)
	_mat.set_shader_parameter("bead", bead)
	_mat.set_shader_parameter("sun_col", Vector3(col.r, col.g, col.b))
	return {"px": px, "vis": vis, "bead": bead, "veil": veil, "on": on, "col": col}


## BLITZ IM GEWITTERTURM (Beat 6): Lage einmal aus der Kamera zur Zeit BOLT_AT (rein – immer derselbe Turm), ein geknickter
## Kanal aus 8 Stücken in der Decke; Licht von innen über bolt, der Kanal im Bild über bolt_pts. Zwei Pulse
## (0 / 1 / 0,3 / 0,9 / 0 über 0,25 s). Rückgabe: {k (Helligkeit), px (Mitte des Kanals, oben links)}
func _set_bolt(t: float, vs: Vector2, g: Geo, cam: Vector4, pivot: Vector2, plane: float) -> Dictionary:
	var u := t - BOLT_AT
	var k := 0.0
	if u >= 0.0 and u <= 0.3:
		var p1 := exp(-pow((u - 0.03) / 0.022, 2.0))
		var p2 := 0.9 * exp(-pow((u - 0.15) / 0.03, 2.0))
		var floor_k := 0.3 * smoothstep(0.03, 0.06, u) * (1.0 - smoothstep(0.13, 0.25, u))
		k = clampf(maxf(maxf(p1, p2), floor_k), 0.0, 1.0)
	_mat.set_shader_parameter("bolt_core", k * (1.0 - smoothstep(0.08, 0.12, u)) if k > 0.0 else 0.0)
	if k <= 0.0:
		_mat.set_shader_parameter("bolt", Vector4.ZERO)
		return {"k": 0.0, "px": vs * 0.5}
	if _bolt_world.is_empty():
		var g0 := _geo(BOLT_AT, vs, {})
		var cam0 := _cam_before(BOLT_AT, vs, g0)
		var unit := float(_z_ground["zoom"])
		var top := plane + DECK_HI * 0.93 * unit
		var foot := _plane_hit(Vector2(-0.36, 0.2) * vs.y, top, cam0, pivot)
		var rng := RandomNumberGenerator.new()
		rng.seed = 4300
		for i in 9:
			var f := float(i) / 8.0
			var y := lerpf(top, plane + DECK_LO * 1.04 * unit, f)
			var off := Vector2(rng.randf_range(-9.0, 9.0), rng.randf_range(-9.0, 9.0)) * (0.3 + f)
			_bolt_world.append(Vector3(foot.x + off.x, y, foot.y + off.y))
	var pts := PackedVector2Array()
	for p: Vector3 in _bolt_world:
		pts.append(_project(Vector2(p.x, p.z), p.y, cam, pivot))
	_mat.set_shader_parameter("bolt_pts", pts)
	var mid: Vector3 = _bolt_world[4]
	_mat.set_shader_parameter("bolt", Vector4(mid.x, mid.z, k * 1.1, 60.0))
	var sp := pts[3]
	return {"k": k, "px": vs * 0.5 + Vector2(sp.x, -sp.y)}


## STAUB (siehe DUST_* und Kopf von loading_dust.gdshader): Weg und Tempo durchs Feld aus der Höhe – bis zum Übergang
## aus der Tempokurve, danach aus der Spielkamera (ground.log/rate) –, Farbe und Dichte nach der Phase (All, Atmosphäre,
## Wolken). DICHTE FÄLLT ZU DEN WOLKEN HIN (Nutzer: „in den Wolken ist ZU VIEL Dust“ – vorher stieg sie dort sogar an):
## im All 0,95, in der Wolkenzone 0,12, und der feine Staub ist unter hr 2,8 ganz aus (fine_on, kostet dann nichts).
## Dazu Warp-Schlieren, Glut beim Eintritt, der Held-Satellit und das Eintrittsplasma. Rückgabe für die anderen Teile.
func _set_dust(t: float, j: float, h: float, g: Geo, ground: Dictionary) -> Dictionary:
	var out := {"travel": 0.0, "entry": 0.0, "hero_px": Vector2(-1000.0, -1000.0), "hero_k": 0.0, "hero_size": 0.0}
	if _dust_mat == null:
		return out
	var span := log(DIVE_H0 / DIVE_H1)
	var lg := 0.0      # ln(Höhe) seit dem Start des Sturzflugs …
	var rate := 0.0    # … und sein Tempo je Sekunde
	if j >= 0.0:
		lg = span + float(ground.get("log", dive_log_rate() * j))
		rate = float(ground.get("rate", dive_log_rate()))
	elif t > DIVE_START:
		lg = log(DIVE_H0 / h)
		rate = span * ramp_rate(t)
	var ramp_b := 1.0 - exp(-t / DUST_BASE_RAMP)
	# Druckwelle beim Einrasten: der Staub schiebt kurz nach außen
	var push_u := maxf(t - ZOOM_LOCK_AT, 0.0)
	var push := DUST_PUSH * (1.0 - exp(-push_u / DUST_PUSH_TIME)) if t >= ZOOM_LOCK_AT else 0.0
	var push_rate := DUST_PUSH / DUST_PUSH_TIME * exp(-push_u / DUST_PUSH_TIME) if t >= ZOOM_LOCK_AT else 0.0
	var travel := DUST_BASE_SPEED * (t - DUST_BASE_RAMP * ramp_b) + DUST_PER_LOG * lg + push
	var speed := DUST_BASE_SPEED * ramp_b + DUST_PER_LOG * maxf(rate, 0.0) + push_rate
	var hr := h / DIVE_H1
	var cool := 1.0 - smoothstep(1.9, 3.4, hr)   # in der Wolkenzone kühles Weiß …
	var warm := (1.0 - smoothstep(0.12, 0.8, h)) * (1.0 - cool)   # … davor, in der Atmosphäre, warmer Staub
	var ember := (1.0 - smoothstep(0.32, 0.5, h)) * (1.0 - smoothstep(0.0, 0.5, cool))
	_dust_mat.set_shader_parameter("dust_on", smoothstep(DUST_IN, DUST_IN + DUST_IN_TIME, t)
		* (1.0 - smoothstep(DUST_OUT_FROM, DUST_OUT_TO, j)))
	_dust_mat.set_shader_parameter("travel", travel)
	_dust_mat.set_shader_parameter("speed", speed)
	var density := lerpf(0.95, 0.12, cool) * (1.0 - 0.4 * (1.0 - smoothstep(0.32, 0.5, h)))
	_dust_mat.set_shader_parameter("density", density)
	_dust_mat.set_shader_parameter("warm", warm)
	_dust_mat.set_shader_parameter("cool", cool)
	_dust_mat.set_shader_parameter("fine_on", smoothstep(2.8, 3.6, hr))
	_dust_mat.set_shader_parameter("gain", 1.0 + 0.6 * smoothstep(1.0, 1.4, t) * (1.0 - smoothstep(2.6, 3.1, t)))
	_dust_mat.set_shader_parameter("ember", ember)
	_dust_mat.set_shader_parameter("hyper_on", smoothstep(1.15, 1.45, t) * smoothstep(0.4, 0.62, h) if j < 0.0 else 0.0)
	_dust_mat.set_shader_parameter("glint_occ", lerpf(0.35 + 0.4 * density, 0.15, cool))
	_dust_mat.set_shader_parameter("flake_on", 1.0 - smoothstep(0.3, 0.8, cool))
	_dust_mat.set_shader_parameter("wisp_on", 1.0 - smoothstep(4.0, 6.0, hr))
	_dust_mat.set_shader_parameter("wisp_occ", 0.3)
	_dust_mat.set_shader_parameter("wisp_cap", 0.4)
	_dust_mat.set_shader_parameter("roll", g.roll)
	_dust_mat.set_shader_parameter("zoom_t", t)
	_dust_mat.set_shader_parameter("debris_on", smoothstep(0.25, 0.6, h))
	# Eintrittsplasma: Glocke über der Höhe (h 0,6 -> 0,12), nicht über der Zeit
	var entry := smoothstep(0.6, 0.38, h) * smoothstep(0.112, 0.14, h) if j < 0.0 else 0.0
	_dust_mat.set_shader_parameter("entry", entry)
	_dust_mat.set_shader_parameter("plasma_travel", travel)
	out["travel"] = travel
	out["entry"] = entry
	# HELD-SATELLIT (Beat 3): echte 3D-Bahn vor der Kamera, von links unten nach rechts oben, immer näher
	var u := (t - HERO_FROM) / (HERO_TO - HERO_FROM)
	var on := smoothstep(0.0, 0.1, u) * (1.0 - smoothstep(0.88, 1.0, u)) if u > 0.0 and u < 1.0 else 0.0
	_dust_mat.set_shader_parameter("hero_on", on)
	if on > 0.0:
		var vs := size if size.x > 0.0 and size.y > 0.0 else Vector2(1152.0, 648.0)
		var f := vs.y * DUST_FOCAL
		var z := lerpf(7.2, 1.0, u)
		var at := Vector2(lerpf(-2.9, 1.7, u), lerpf(-1.4, 1.7, u)) * f / z
		var half := f * 0.32 / z
		var blur := smoothstep(1.86, 2.05, t)
		_dust_mat.set_shader_parameter("hero_at", at)
		_dust_mat.set_shader_parameter("hero_size", half)
		_dust_mat.set_shader_parameter("hero_rot", 0.5 + 0.8 * u)
		_dust_mat.set_shader_parameter("hero_blur", blur)
		_dust_mat.set_shader_parameter("hero_glint", pow(maxf(sin(u * 9.0 + 1.1), 0.0), 16.0))
		out["hero_px"] = vs * 0.5 + Vector2(at.x, -at.y)
		out["hero_k"] = on * (1.0 - blur)
		out["hero_size"] = half
	return out


## LINSE (loading_lens.gdshader): Stöße, Grollen, Dreh- und Zoomunschärfe, Farbsaum, Hitze, Bildstörung, Vignette,
## Tilt-Shift und der eine Lichtfleck – alles als reine Funktion von t bzw. hr (u_breach). Siehe Drehbuch im Kopf.
func _set_lens(t: float, j: float, vs: Vector2, g: Geo, sun: Dictionary, bolt: Dictionary, u_breach: float,
		entry: float) -> void:
	if _lens == null:
		return
	_lens.set_shader_parameter("rect_size", vs)
	# Wackeln: Stoß beim Einrasten (5 px), an der Perle (3 px), beim Durchbruch (6 px); Grollen im Sturz (1 -> 4 px, 18 Hz)
	var jitter := Vector2(_vnoise1(t * 34.0, 1.0), _vnoise1(t * 34.0, 2.0))
	var kick := 0.0
	if t >= ZOOM_LOCK_AT:
		kick += 5.0 * exp(-(t - ZOOM_LOCK_AT) * 10.0)
	kick += 3.0 * float(sun["bead"])
	if u_breach >= 0.0:
		kick += 6.0 * exp(-u_breach * 10.0)
	var rumble := lerpf(1.0, 4.0, smoothstep(2.75, 3.4, t)) * smoothstep(2.72, 2.82, t) * (1.0 - smoothstep(3.4, 3.95, t))
	var shake := jitter * kick + Vector2(_vnoise1(t * 18.0, 3.0), _vnoise1(t * 18.0, 4.0)) * rumble
	_lens.set_shader_parameter("shake", shake)
	# Blitze: Einrasten (2 Bilder), Durchbruch (3 Bilder) – additiv violett-weiß
	var flash := 0.55 * _hat(t, ZOOM_LOCK_AT - 0.004, ZOOM_LOCK_AT + 0.03, 0.006)
	if u_breach > -0.01:
		flash = maxf(flash, 0.6 * _hat(u_breach, 0.0, 0.045, 0.006))
	_lens.set_shader_parameter("flash", flash)
	# Farbsaum: Einrasten 6 px -> 0 in 0,4 s, im Sturz mit dem Tempo, Durchbruch 8 px
	var ca := 0.0
	if t >= ZOOM_LOCK_AT:
		ca = 6.0 * (1.0 - smoothstep(0.0, 0.4, t - ZOOM_LOCK_AT))
	if j < 0.0:
		ca = maxf(ca, 2.2 * clampf(g.rate / 2.3, 0.0, 1.0) * smoothstep(2.7, 2.9, t))
	if u_breach >= 0.0:
		ca = maxf(ca, 8.0 * exp(-u_breach * 8.0))
	_lens.set_shader_parameter("ca", ca)
	# Drehunschärfe beim Herumreißen (Tempo von Drehung und Neigung), Zoomunschärfe im Sturz (Tempo der Höhe)
	var swirl := 0.0
	if t < 0.8:
		var a := _geo(maxf(t - 0.01, 0.0), vs, {})
		var b := _geo(t + 0.01, vs, {})
		swirl = clampf((absf(b.spin - a.spin) + absf(b.tilt - a.tilt)) / 0.02 * 0.012, 0.0, 0.09) \
			* (1.0 - smoothstep(0.62, 0.78, t))
	_lens.set_shader_parameter("swirl", swirl)
	_lens.set_shader_parameter("swirl_at", g.center)
	_lens.set_shader_parameter("zoom_blur", clampf(g.rate * 0.03, 0.0, 0.085) * (1.0 - smoothstep(-0.3, 0.0, j)))
	_lens.set_shader_parameter("zoom_at", vs * 0.5)
	_lens.set_shader_parameter("heat", entry)
	_lens.set_shader_parameter("vignette", 0.15 * entry)
	var glitch := 1.0 - smoothstep(0.09, 0.12, u_breach) if u_breach >= 0.0 else 0.0
	_lens.set_shader_parameter("glitch", glitch)
	_lens.set_shader_parameter("tilt", smoothstep(0.0, TILT_IN, j) * (1.0 - smoothstep(TILT_OUT_FROM, TILT_OUT_TO, j)))
	# EIN Lichtfleck, nacheinander: Einrasten (Stadt, Fraktionsfarbe), Sonne/Diamantring (neutral, ≤ 20 % Fraktionsfarbe),
	# Blitz (Blauweiß), Durchbruch (Violett-Weiß)
	var at := vs * 0.5
	var k := 0.0
	var col := Color(1.0, 1.0, 1.0)
	var star := 0.0
	var veil := 0.0
	var streak_len := 0.55
	var bolt_u := t - BOLT_AT
	if t >= ZOOM_LOCK_AT - 0.01 and t < 1.35:
		at = _to_screen(g, _view_dir(_city_dir, g.spin, g.tilt))
		k = smoothstep(ZOOM_LOCK_AT - 0.01, ZOOM_LOCK_AT + 0.01, t) * exp(-(t - ZOOM_LOCK_AT) * 3.2)
		col = tint.lerp(Color(1.0, 1.0, 1.0), 0.25)
		star = 0.35 * exp(-(t - ZOOM_LOCK_AT) * 6.0)
	elif float(sun["on"]) > 0.001:
		at = sun["px"]
		var sc: Color = sun["col"]
		col = sc.lerp(tint, 0.15)
		k = float(sun["on"]) * (0.42 * float(sun["vis"]) + 1.7 * float(sun["bead"]))
		star = 0.3 * float(sun["vis"]) + 1.2 * float(sun["bead"])
		veil = float(sun["veil"])
		streak_len = 0.75
	elif bolt_u >= 0.0 and bolt_u <= 0.3:
		at = bolt["px"]
		k = float(bolt["k"]) * 0.9
		col = Color(0.76, 0.84, 1.0)
		star = 0.25
	elif u_breach > -0.03 and u_breach < 0.7:
		k = smoothstep(-0.03, 0.0, u_breach) * exp(-maxf(u_breach, 0.0) * 4.5)
		col = Color(0.86, 0.8, 1.0).lerp(tint, 0.2)
		star = 0.2
		streak_len = 0.8
	_lens.set_shader_parameter("flare_at", at)
	_lens.set_shader_parameter("flare_k", k)
	_lens.set_shader_parameter("flare_col", Vector3(col.r, col.g, col.b))
	_lens.set_shader_parameter("flare_star", star)
	_lens.set_shader_parameter("flare_veil", veil)
	_lens.set_shader_parameter("flare_len", streak_len)


## Weltpunkt (x, z) auf Höhe y über dem Pivot -> Bildpunkt ab Bildmitte (y nach oben) – die Umkehrung von plane_hit im
## Shader (cam = Abstand, Neigung, Drehung, Brennweite)
static func _project(world: Vector2, y: float, cam: Vector4, pivot: Vector2) -> Vector2:
	var rel := world - pivot
	var c := cos(cam.z)
	var s := sin(cam.z)
	var cp := cos(cam.y)
	var sn := sin(cam.y)
	var v := Vector3(rel.x * c - rel.y * s, y, rel.x * s + rel.y * c) - Vector3(0.0, sn, cp) * cam.x
	var depth := -v.y * sn - v.z * cp
	if depth <= 0.01:
		return Vector2.ZERO
	return Vector2(v.x, v.y * cp - v.z * sn) * cam.w / depth


## Bildpunkt ab Bildmitte (y nach oben) -> Weltpunkt (x, z) auf der Ebene in Höhe y über dem Pivot – plane_hit des Shaders
static func _plane_hit(sp: Vector2, y: float, cam: Vector4, pivot: Vector2) -> Vector2:
	var cp := cos(cam.y)
	var sn := sin(cam.y)
	var dir := Vector3(sp.x, sp.y * cp - cam.w * sn, -sp.y * sn - cam.w * cp)
	var origin := Vector3(0.0, sn, cp) * cam.x
	var k := (y - origin.y) / minf(dir.y, -1e-4)
	var r := Vector2(origin.x + dir.x * k, origin.z + dir.z * k)
	var cy := cos(cam.z)
	var sy := sin(cam.z)
	return Vector2(r.x * cy + r.y * sy, -r.x * sy + r.y * cy) + pivot


# ==============================================================================
#  ZEICHNEN: Orbitalnetz, Stadtname an der Zielmarke, Bildecken
# ==============================================================================

## ORBITALNETZ (Beat 3): Ring aus 24 Satelliten im Blickraum der Kugel, Radius _net_r – die Kamera kreuzt ihn bei
## NET_CROSS_AT; aus der Ferne eine dünne Holo-Ellipse über der Kugel, dann schwillt der nahe Bogen an und reißt aus dem
## Bild. Hinter der Kugel und hinter der Kamera wird nicht gezeichnet.
func _draw_network() -> void:
	if not _zooming:
		return
	var a := smoothstep(1.3, 1.62, _zt) * (1.0 - smoothstep(2.12, 2.45, _zt))
	var g := _zg
	if a <= 0.01 or g.persp <= 1e-4:
		return
	var line := Color(tint, 0.62 * a)
	var glow := Color(tint, 0.14 * a)
	var limit := Rect2(-size * 2.0, size * 5.0)
	var phase := _zt * 0.05
	var run := PackedVector2Array()
	for i in NET_POINTS + 1:
		var th := TAU * float(i) / float(NET_POINTS) + phase
		var p := (_net_e1 * cos(th) + _net_e2 * sin(th)) * _net_r
		var ok := g.cam_d - p.z > 0.04 and not _hidden_by_globe(p, g.cam_d)
		var s := Vector2.ZERO
		if ok:
			s = _to_screen(g, p)
			ok = limit.has_point(s)
		if ok:
			run.append(s)
			continue
		_flush_run(run, line, glow)
		run.clear()
	_flush_run(run, line, glow)
	var focal_px := g.radius / g.persp
	var hot := tint.lerp(Color.WHITE, 0.6)
	for k in NET_SATS:
		var th := TAU * float(k) / float(NET_SATS) + phase * 1.6 + 0.07
		var p := (_net_e1 * cos(th) + _net_e2 * sin(th)) * _net_r
		var depth := g.cam_d - p.z
		if depth <= 0.06 or _hidden_by_globe(p, g.cam_d):
			continue
		var s := _to_screen(g, p)
		if not limit.has_point(s):
			continue
		var r := clampf(0.016 * focal_px / depth, 1.4, 11.0)
		var tw := 0.75 + 0.25 * sin(_zt * 9.0 + float(k) * 1.7)
		_net.draw_circle(s, r * 2.6, Color(tint, 0.10 * a * tw))
		_net.draw_circle(s, r, Color(hot, 0.85 * a * tw))
		if r > 4.0:
			_net.draw_line(s - Vector2(r * 2.2, 0.0), s + Vector2(r * 2.2, 0.0), Color(tint, 0.5 * a), 1.0, true)


func _flush_run(run: PackedVector2Array, line: Color, glow: Color) -> void:
	if run.size() < 2:
		return
	_net.draw_polyline(run, glow, 4.0, true)
	_net.draw_polyline(run, line, 1.3, true)


## Liegt der Punkt p (Blickraum) für die Kamera auf (0, 0, cam_d) hinter der Einheitskugel?
static func _hidden_by_globe(p: Vector3, cam_d: float) -> bool:
	var c := Vector3(0.0, 0.0, cam_d)
	var d := p - c
	var dd := d.dot(d)
	var b := c.dot(d)
	var disc := b * b - dd * (cam_d * cam_d - 1.0)
	if disc <= 0.0:
		return false
	var s1 := (-b - sqrt(disc)) / dd
	return s1 > 0.0 and s1 < 1.0


func _draw_marks() -> void:
	var line := Color(tint, 0.38)
	var w := _marks.size.x
	var h := _marks.size.y
	var i := CORNER_INSET
	var l := CORNER_LEN
	for corner: Array in [[Vector2(i, i), Vector2(1, 0), Vector2(0, 1)], [Vector2(w - i, i), Vector2(-1, 0), Vector2(0, 1)],
			[Vector2(i, h - i), Vector2(1, 0), Vector2(0, -1)], [Vector2(w - i, h - i), Vector2(-1, 0), Vector2(0, -1)]]:
		var p: Vector2 = corner[0]
		_marks.draw_line(p, p + (corner[1] as Vector2) * l, line, 1.5)
		_marks.draw_line(p, p + (corner[2] as Vector2) * l, line, 1.5)
	var now := Time.get_ticks_usec()
	var on := _city_on(now)
	if on <= 0.01:
		return
	var cv := _view_dir(_city_dir, _spin_at(now), _tilt_at(now))
	# Schild erst, wenn der Fangring sitzt; hinter dem Kugelrand blendet es aus
	var a := on * clampf(cv.z / 0.25, 0.0, 1.0) * clampf((float(now - _lock_us) / 1000000.0 - 0.3) / 0.25, 0.0, 1.0)
	if a <= 0.01:
		return
	var p := _globe_center + Vector2(cv.x, -cv.y) * _globe_r
	var elbow := p + Vector2(24.0, -24.0)
	var col := Color(tint, 0.75 * a)
	var name_text := str(_city.get("name", ""))
	var lat := float(_city.get("lat", 0.0))
	var lon := float(_city.get("lon", 0.0))
	var where := "%s  ·  %.2f°%s %.2f°%s" % [str(_city.get("region", "")), absf(lat), "N" if lat >= 0.0 else "S",
		absf(lon), "E" if lon >= 0.0 else "W"]
	var f_name := HoloStyle.font("title")
	var f_where := HoloStyle.font("tracked")
	# Dunkle Platte unter dem Schild: es liegt über hellem Land und Stadtlichtern
	var plate_w := maxf(f_name.get_string_size(name_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x,
		f_where.get_string_size(where, HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x) + 12.0
	_marks.draw_rect(Rect2(elbow + Vector2(0.0, -20.0), Vector2(plate_w, 38.0)), Color(0.02, 0.01, 0.07, 0.55 * a))
	_marks.draw_line(p + Vector2(9.0, -9.0), elbow, col, 1.0, true)
	_marks.draw_line(elbow, elbow + Vector2(maxf(plate_w, 96.0), 0.0), col, 1.0, true)
	_marks.draw_string(f_name, elbow + Vector2(4.0, -5.0), name_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13,
		Color(HoloStyle.COL_WHITE, a))
	_marks.draw_string(f_where, elbow + Vector2(4.0, 13.0), where, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(tint, 0.85 * a))
