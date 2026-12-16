extends Control
## office_backdrop.gd – DAS 3D-BÜRO HINTER DEM HOLO-MENÜ (Nutzerwunsch 2026-10-05: „das Büro wird eine 3D-Datei …
## jetzt haben wir nur ein Bild als Büro, später ein 3D-Büro. Leichte Kamerabewegung im Büro.“).
##
## res://assets/menu/office/office_eurocorp.glb (Blender-Export, ~124k Dreiecke, eingebettete Texturen, ohne Kamera und
## Lichter) in einem eigenen SubViewport mit eigener Welt, in voller Fensterauflösung, als Bild hinter der Holo-Bühne.
## Der Projektor auf dem Schreibtisch ("Center unit |", Deckel bei y 0,85) ist die Lichtquelle des Menüs:
## projector_screen_point() projiziert seine Linse JEDES BILD neu – die Strahlen der Holo-Rahmen bleiben so auf dem
## Gerät, obwohl die Kamera sanft treibt.
##
## LADEN: Hat der Godot-Editor die Datei importiert, kommt die PackedScene über load(); sonst (frisch kopiert, kein
## Import) liest GLTFDocument die .glb zur Laufzeit (gemessen headless: 150 ms Parsen + 20 ms Szene). Fehlt die Datei
## oder ist sie kaputt, meldet is_loaded() false – die Bühne zeigt dann das 2D-Bild.
##
## KAMERA (zweiter Durchgang 2026-10-05, Nutzer: „der 3D-Hintergrund im Menü ist noch nicht so optimal“): Die erste
## Einpassung aufs Referenzbild (0 | 1,66 | 2,85, 14,5° nach unten, 37°) ließ unter der Tischkante ein Fünftel Schwarz
## stehen – der Blick ging unter den Tisch. Jetzt höher, näher, steiler: (0 | 2,48 | 2,66), 30° nach unten, 32°
## Bildhöhe. Gerechnet (scratchpad launch_check/frame.py, mit der am alten Bild gemessenen Abweichung der Tischkante
## von +2,3 % Bildhöhe): Linse bei (0,50 | 0,56) wie proj_origin des Originals (319 | 269 von 640 x 480), Mitte der
## Tischkante am unteren Bildrand – das Bild schließt mit dem Tisch ab, die Kante läuft zu den Seiten hinaus –, Lampe bei
## x 0,80, Lichtleisten oben, Terminals links. Drift: Sinus mit unteilbaren Perioden (9,7–17 s), ±4 cm und ±0,6° – nie
## ein Schnitt. Dazu MAUS-PARALLAXE: die Kamera rückt geglättet ein paar Zentimeter zur Maus (PARALLAX_*).
##
## LOOK (derselbe Durchgang): Lichtleisten in blassem Violett → Cyan statt weiß ausgebrannt (eigener Shader
## menu_office_strip), die Punktlichter an ihrem Fuß (harte weiße Flecken auf dem Tisch) ersetzt durch hohe, weiche
## Wandstreifen (Strahler, die an der Wand nach oben streifen); Grundlicht aus einem Verlaufshimmel (Violett oben,
## Petrol unten) statt einer Farbe, dazu ein violetter Strahler auf die Rückwand und ein Petrol-Schimmer von unten;
## Volumennebel (dünn, violett), in dem Lampe, Wandstreifen und Projektor weiche Lichtschächte zeichnen; Staub, der in
## Lampen- und Projektorlicht treibt (zwei kleine GPUParticles3D); ein weicher additiver Lichtkegel über dem Projektor
## mit glimmender, leicht flackernder Linse; glänzender Tisch (eigene Materialkopie mit Klarlack, SSR); lebende
## Bildschirme (Terminaltext rollt, Cursor blinkt, das Monitorband flackert und stört – menu_office_screen). Alle
## Materialänderungen über eigene Kopien als surface_override: die importierte Szene ist eine geteilte Ressource, und
## ein zweites Menü sähe sonst schon veränderte Materialien.
##
## LAMPE (dritter Durchgang 2026-10-05, Auftrag: „die Lampe stiehlt dem Projektor den Blick“): Der weiße Fleck vor dem
## Lampenfuß war die SPIEGELUNG – Glanzpunkt des Strahlers und das Emission-8-Bild des Diffusors im Klarlack, genau
## dort, wo der Blick der Kamera vom Tisch zur Lampe reflektiert (gerechnet: x 0,77 | z 0,55, vor dem vorderen Fuß).
## Der Hitzepunkt am Hals war der Tragarm, der 5–15 cm unter dem Strahler im Kegel liegt: spot_attenuation 1,5 ist der
## ABSTANDS-Exponent (1/d^1,5 – je näher, desto steiler), nicht die Weiche. Jetzt LAMP_*: Exponent 0,5, viel weniger
## Energie, breiterer Kegel mit linearer Randweiche, kaum Glanzanteil (light_specular), große Leuchtfläche (weiche
## Schatten, breiter Glanz), wärmer; der Diffusor glüht schwächer (eigene Kopie). Der Lichtkreis bleibt lesbar warm,
## aber heller als die Linse wird er nicht mehr.
## Vierter Durchgang (das weiß-gelbe „Ei“ vor dem Lampenfuß blieb trotzdem): EINE Fenstersonde, je Aufnahme ein
## Verdächtiger aus (scratchpad lamp_probe, Mittel der Ei-Fläche 0..255): Glühen aus 130, Nebel aus 172, SSR aus 170,
## Himmelsspiegelung aus 168, Diffusor ohne Emission 170, Lampenteile versteckt 175 – alles unschuldig. Klarlack aus 132
## (nur der Klarlack-Anteil fällt weg). Strahler aus 11, light_size 0 → 23, light_specular 0 → 19. Ursache war die
## LEUCHTFLÄCHE (light_size 0,16) selbst: Godot verbreitert den Glanz einer Flächenleuchte, indem es N·H um
## size/Abstand anhebt – bei 26 cm Abstand stand N·H auf einem Gebiet von fast 30° fest auf 1, und der Lack (Klarlack-
## Rauheit 0,12 → GGX-Alpha 0,013, Spitze ≈ 1900) leuchtete dort als scharf umrandete, flache Scheibe in voller
## Spitzenhelligkeit, zur Kamera hin gestreckt. Auch 0,12 Glanzanteil holte das nicht unter Weiß. Jetzt Punktleuchte
## ohne Glanzanteil (LAMP_SIZE 0, LAMP_SPECULAR 0) und dafür mehr Energie für den diffusen Kreis (LAMP_ENERGY).
## Fünfter Durchgang (Nutzer: Lampe „aus und fast unsichtbar“): Ei weg, aber der 72°-Kegel verteilte die Energie über
## den halben Tisch – ein rötlicher Schleier statt eines Lichtkreises, hinter einer Seite ging er ganz unter. Zweite
## Fenstersonde (scratchpad lamp_probe2, Helligkeit 0..255, Linse frei 195 / hinter einer Seite 132): bisher Kreis p95
## 89 / 67 ohne Form; 50° bei Energie 4 / 6 / 9 → p99 145 / 171 / 198 (9 überstrahlt die Linse), hinter einer Seite
## (Energie 6) 118. Jetzt ENGERER Kegel mit weicher Randweiche und Energie zwischen 4 und 6 – ein klar umrissener,
## warmer, weicher Kreis um den Fuß, dunkler als die Linse. Glanz bleibt aus: schon 0,03 setzte einen heißen Punkt auf
## die Nickelkuppel des Fußes (Pixel über 230: 199 → 371). Der Diffusor (nur seine Leuchtlippe an der Schirmkante ist
## von oben zu sehen; die Unterseite spiegelt der Lack nicht – SSR kennt sie nicht, Sonde 4. Durchgang) glüht wieder
## über der Glühschwelle, damit die Kante als leuchtende Lampe liest.
##
## LEISTUNG: nur im Menü. Der SubViewport rendert nur, solange der Knoten sichtbar im Baum ist (set_active); beim
## Verlassen des Baums wird alles freigegeben (kein statischer Zwischenspeicher – nichts bleibt in der Stadt liegen).
## Darum: EINE Bühne je Menüsitzung und Seiten über holo_stage.show_page wechseln, nicht die Bühne neu bauen. Bewegtes
## läuft im Shader (TIME) oder auf der Grafikkarte (Partikel) – _process rechnet nur die Kamera.
##
## UNTERKLASSEN: temple_backdrop.gd (Kirche, Projektortempel) erbt die ganze Maschine – SubViewport, Einpassen,
## Drift, Parallaxe, Zurücknehmen, Laden – und ersetzt nur Welt, Szene und Projektor (Haken: scene_path, _build_world,
## _on_scene_loaded, lens_point, _apply_projector, _power_changed, holo_*; Ruhelage der Kamera über rest_*, Drift-Weite
## über motion_scale).
##
## VORLADEN (Nutzerwunsch 2026-10-05: „alles muss super smooth ineinander laufen“ – der Wechsel zur Kirche stand 1,26 s):
## Die Bühne lädt den jeweils anderen Raum im Hintergrund (request_scene: importierte Szene über den Thread-Lader von
## ResourceLoader, sonst GLTFDocument auf einem WorkerThreadPool-Arbeiter), instanziert ihn auf dem Hauptthread
## (take_scene) und reicht ihn als preloaded herein – _ready baut dann nur noch Welt und Lichter. Versteckt eingehängt
## rendert der Raum nicht; warm_up() rendert ihn EINMAL unsichtbar, damit Shader und Pipelines schon übersetzt sind,
## wenn er eingeblendet wird (gemessen headless ohne Grafik: Laden 12 ms Tempel / 34 ms Büro, Instanzieren ≤ 1 ms – die
## 1,26 s waren das erste Bild der neuen Welt).
##
## EINSCHALTEN (set_power, holo_stage.power_up beim ersten Erscheinen des Menüs): 0 → 1 über die Einschaltzeit. Das Bild
## blendet aus Schwarz auf (zuerst glimmt nur, was selbst leuchtet), die Raumlichter gehen nacheinander an – das
## hinterste zuerst, als Welle zum Betrachter, im Büro mit kurzem Leuchtstoff-Zucken –, das Grundlicht kommt nach, und
## bei POWER_LENS_AT zündet die Linse mit einem kurzen Aufflammen (Lichtschacht, Kegel). Ohne Aufruf steht alles auf 1.
##
## ÖFFENTLICH
##   signal loaded(ok: bool)
##   const SCENE_PATH, LENS (Linse in Weltkoordinaten), CAMERA_POS / CAMERA_PITCH_DEG / CAMERA_FOV, POWER_LENS_AT
##   var preloaded: Node3D                        vor dem Einhängen gesetzt: diese Szene statt selbst zu laden
##   static func request_scene(path) -> Dictionary   Hintergrund-Laden anstoßen (Auftrag)
##   static func scene_ready(job) -> bool / take_scene(job) -> Node3D / release_scene(job)   fertig? / abholen
##                                                (wartet notfalls, instanziert auf dem Hauptthread) / verwerfen
##   func warm_up() -> void / is_warm() -> bool   einmal unsichtbar rendern (Shader vorab übersetzen)
##   func set_power(amount: float) -> void        Einschalten 0..1 (siehe EINSCHALTEN)
##   func is_loaded() -> bool
##   func lens_point() -> Vector3                 Linse in Weltkoordinaten (Büro: LENS; Tempel: folgt der Pyramide)
##   func projector_screen_point() -> Vector2     Linse in den lokalen Koordinaten dieses Controls (= Bühne)
##   func set_active(on: bool)                    rendern an/aus (unsichtbar = aus)
##   func set_focus(amount: float)                0 = volles Büro, 1 = zurückgenommen hinter einer Seite (die Bühne
##                                                ruft es; etwas dunkler, kaum weich, Lampe gestaucht, weniger Glühen –
##                                                HoloStyle.FOCUS_*; der Raum bleibt als Kulisse sichtbar)
##   func set_flare(amount: float)                0..1 Projektor flammt auf (Linse, Kegel, Lichtschacht – launch_sequence)
##   func base_camera_transform() -> Transform3D  wo die Kamera ohne Fremdsteuerung gerade stünde (Drift + Parallaxe)
##   var cinematic := false                       true: die Kamera gehört jemand anderem (launch_sequence fährt sie)
##   var drift := true                            Kamerabewegung
##   var parallax := true                         Maus-Parallaxe
##   var viewport: SubViewport, var camera: Camera3D, var office: Node3D (der geladene Raum – auch der Tempel)
##   Missionsstart (launch_sequence fragt, statt Büromaße fest einzubauen):
##   func holo_base() -> Vector3                  Fuß der Lichtsäule; die Hologrammplatte schwebt darüber
##   func holo_scale() -> float                   Maßstab von Platte, Säule, Licht und Sturz (Büro 1)
##   func holo_approach(center, from, closer) -> Vector3   wo die Kamera vor dem Sturz steht
##   func holo_tint(fallback: Color) -> Color     Farbe des Hologramms (Büro: die der Fraktion)

signal loaded(ok: bool)

const AudioLoader = preload("res://scripts/audio/audio_loader.gd")
const HoloStyle = preload("res://scripts/ui/holo/holo_style.gd")

const SCENE_PATH := "res://assets/menu/office/office_eurocorp.glb"
## Linse des Projektors: Mitte des Deckels (x −0,134..0,136, z −0,016..0,162, Oberseite y 0,851) knapp darüber
const LENS := Vector3(0.0, 0.86, 0.07)
const CAMERA_POS := Vector3(0.0, 2.48, 2.66)
const CAMERA_PITCH_DEG := -30.0
const CAMERA_FOV := 32.0
## Maus-Parallaxe: so weit rückt die Kamera zur Maus (Maus am Fensterrand = voller Ausschlag), geglättet mit dieser
## Rate (1/s) – träge genug, dass es wie Kopfbewegung wirkt und nicht wie Ruckeln
const PARALLAX_POS := Vector2(0.05, 0.03)
const PARALLAX_SMOOTH := 2.2
## Shader der lebenden Teile (alle unter res://shaders/, Präfix menu_)
const SHADER_STRIP := "res://shaders/menu_office_strip.gdshader"
const SHADER_SCREEN := "res://shaders/menu_office_screen.gdshader"
const SHADER_BEAM := "res://shaders/menu_beam.gdshader"
## Projektor: Kegel über der Linse (Höhe, Radius oben) und die Ruhewerte von Linse/Kegel/Lichtschacht; set_flare legt
## FLARE_* oben drauf
const CONE_HEIGHT := 0.62
const CONE_TOP_RADIUS := 0.24
const COL_PROJECTOR := Color(0.66, 0.54, 1.0)
const LENS_ENERGY := 2.6
const CONE_ALPHA := 0.06
const BEAM_ENERGY := 0.9
const BEAM_FOG := 2.2
const FLARE_LENS := 10.0
const FLARE_CONE := 0.22
const FLARE_BEAM := 4.0
const FLARE_FOG := 6.0
## Staub im Licht: Teilchen je Wolke, Lebensdauer (s), Kantenlänge eines Korns (m – bei 1080 Zeilen ≈ 3 px).
## Nutzer 2026-10-06: „weniger Dust bei der Bürolampe und Beamer“ – auf ein Drittel (90/70 wirkte wie Schneetreiben)
const DUST_LAMP := 30
const DUST_PROJECTOR := 24
const DUST_LIFETIME := 9.0
const DUST_SIZE := 0.0055
## Terminals: Cursor-Rechteck (u0, v0, u1, v1) auf der jeweiligen Textur – das Eingabezeichen steht verschieden weit
## rechts („root@control:~$ _“ / „root@auxiliary:~$ _“, gemessen auf den 1536er-Bildern)
const CURSOR_MAIN := Vector4(0.222, 0.862, 0.240, 0.898)
const CURSOR_LEFT := Vector4(0.246, 0.862, 0.262, 0.898)
## Drift: Ausschlag und Perioden (s) – Perioden ohne gemeinsamen Teiler, damit sich kein Muster wiederholt
const DRIFT_POS := Vector3(0.04, 0.025, 0.035)
const DRIFT_POS_PERIOD := Vector3(13.0, 17.0, 11.3)
const DRIFT_YAW_DEG := 0.6
const DRIFT_YAW_PERIOD := 15.1
const DRIFT_PITCH_DEG := 0.45
const DRIFT_PITCH_PERIOD := 9.7
## Größter SubViewport (ein 5120er-Bildschirm im Vollbild bräuchte sonst 5120 x 1440 nur fürs Menü)
const MAX_PIXELS := Vector2i(3840, 2160)
## Knoten, deren Name so beginnt, werden ausgeblendet (Vorgabe der Spezifikation; in der aktuellen Datei gibt es keinen)
const HIDE_PREFIXES := ["Reference appearance"]
## Glühen des Büros: frei und hinter einer Seite. Der Schein um Lampe und Lichtleisten reicht weit unter die Kästen –
## dort ist er Blendung, nicht Stimmung; der Shader dunkelt nur ab, kleiner wird der Hof nur an der Quelle.
## 0,55 statt 0,45 (zweiter Durchgang): Mit nur noch 15 % Abdunklung soll das Büro als Raum stehen bleiben – die Lampe
## darf leuchten, nur ihr weißer Hof unter den Kästen bleibt kleiner als frei (0,75); weiß brennt nichts aus, weil der
## Shader die Spitzlichter staucht (HoloStyle.FOCUS_KNEE).
const GLOW_INTENSITY := 0.75
const GLOW_INTENSITY_FOCUSED := 0.55
## Schreibtischlampe (siehe LAMPE). Tisch 0,26 m unter dem Strahler: Mitte des Lichtkreises ≈ ENERGY · 0,26^−ATTEN
## = 2,6 · 1,96 ≈ 5,1 (vorher 2,6 · 0,26^−1,5 ≈ 19,6 – darum brannte es aus); 5 cm vor dem Tragarm ≈ 12 statt ≈ 230.
## ENERGY 2,6 statt 0,9 (vierter Durchgang): Ohne Glanz trägt nur noch der diffuse Anteil, und der dunkle Nussbaum gab
## bei 0,9 kaum einen Kreis her – gemessen +24 Helligkeitsstufen am Fuß bei 0,9, hochgerechnet ≈ +50 bei 2,6; die Linse
## liegt bei ≈ 185, der Kreis bleibt also deutlich darunter. SPECULAR 0 und SIZE 0: Glanz einer Flächenleuchte im Lack
## WAR das „Ei“ (siehe LAMPE) – auch der kleine Glanzpunkt einer Punktleuchte (Sonde: 0,12 ohne Fläche) bleibt weg.
## Fünfter Durchgang (siehe LAMPE): 72° machten bei 0,26 m Höhe einen Kreis von 0,8 m Radius – Schleier statt Kreis.
## 52° ≈ 0,33 m Radius um den Fuß; ANGLE_ATTEN ist der Exponent der Randweiche (1 − rim^x): 0,5 läuft am Rand am
## flachsten aus (weicher Saum, keine Ellipsenkante wie bei 0,7). ENERGY 5 liegt zwischen den gemessenen 4 (p99 145)
## und 6 (p99 171), unter der Linse (195); ATTEN 0,6 wie in der Sonde – der Tragarm im Kegel bekam keinen Hitzepunkt.
const LAMP_ENERGY := 5.0
const LAMP_ATTEN := 0.6
const LAMP_ANGLE := 52.0
const LAMP_ANGLE_ATTEN := 0.5
const LAMP_RANGE := 2.4
const LAMP_SPECULAR := 0.0
const LAMP_SIZE := 0.0
## Streulicht der Lampe im Raumdunst: 0,9 leuchtete den Nebel unter dem breiten 72°-Kegel an (Nutzer-Screenshot
## 2026-10-05). Die Nebelenergie wird mit light_energy multipliziert – 0,02 · 5 = 0,1 bleibt ein Hauch (Sonde 2:
## 0,05 · 6 = 0,3 änderte am Bild nichts Sichtbares; der enge Kegel steht ohnehin nur unter dem Schirm)
const LAMP_FOG := 0.02
const LAMP_COLOR := Color(1.0, 0.70, 0.40)
## Schein rund um den Schirm: ohne Glanz (sonst wieder ein Punkt auf dem Nickel), flacher Abfall. 0,3 statt 0,12
## (fünfter Durchgang): gibt dem engeren Kreis einen warmen Hof, der weich in den Tisch ausläuft, und dem Fuß Wärme
## (Sonde 2: Energie 1 allein hob die Kreismitte um ≈ 30 Stufen – 0,3 ist ein Hauch davon)
const LAMP_GLOW_ENERGY := 0.3
const LAMP_GLOW_ATTEN := 0.5
## Diffusor und Leuchtlippe (glTF: Emission 8): so hell glühen sie jetzt. Das „Ei“ war NICHT der Diffusor (Sonde 4.
## Durchgang: Emission 0 ließ es stehen), 1,1 lag aber unter der Glühschwelle (0,95) – die Lippe an der Schirmkante,
## das einzige von oben sichtbare Leuchtteil, blieb eine stumpfe Linie. 2,5 blüht leicht warm aus (Sonde 2: ab 3 schon
## so gesättigt wie 8), als dünne Kante bleibt sie neben der Linse klein
const LAMP_DIFFUSER_EMISSION := 2.5
## Obergrenze der Helligkeit, die ins Glühen eingeht: Einzelne sehr helle Stellen (Diffusor, Linse, ihr Spiegelbild im
## Lack) blühen sonst zu großen weißen Flecken auf, statt nur zu schimmern
const GLOW_LUMINANCE_CAP := 3.0
## EINSCHALTEN (siehe Kopf), alles in Anteilen der Einschaltzeit 0..1: bis POWER_FADE ist das Bild aufgeblendet, bei
## POWER_LENS_AT zündet die Linse, die Raumlichter beginnen nacheinander zwischen POWER_WAVE.x und .y und brauchen je
## POWER_IGNITE; der Zündfunke der Linse (wirkt wie set_flare) klingt mit e^(−Anteil · POWER_SPARK_DECAY) ab
const POWER_FADE := 0.45
const POWER_LENS_AT := 0.18
const POWER_WAVE := Vector2(0.06, 0.72)
const POWER_IGNITE := 0.2
const POWER_SPARK := 1.2
const POWER_SPARK_DECAY := 9.0
const POWER_AMBIENT := Vector2(0.12, 0.9)   # Grundlicht kommt in diesem Abschnitt
const POWER_FLICKER := 0.5        # Leuchtstoff-Zucken beim Anspringen (Tempel weicher, power_flicker)
## Lichter, die zur Linse gehören (zünden mit ihr statt in der Welle)
const LENS_LIGHTS := ["ProjectorRim", "LensLight"]

var drift := true
var parallax := true
var cinematic := false
var viewport: SubViewport
var camera: Camera3D
var office: Node3D
## Ruhelage der Kamera und wie weit Drift/Parallaxe ausschlagen – Unterklassen (Tempel) setzen eigene Werte
var rest_position := CAMERA_POS
var rest_pitch_deg := CAMERA_PITCH_DEG
var rest_fov := CAMERA_FOV
var motion_scale := 1.0
var glow_free := GLOW_INTENSITY
var glow_focused := GLOW_INTENSITY_FOCUSED
var power_flicker := POWER_FLICKER
## Vorgeladene Szene (siehe VORLADEN) – vor dem Einhängen setzen; sonst lädt der Raum selbst
var preloaded: Node3D
var _view: TextureRect
var _material: ShaderMaterial
var _env: Environment
var _focus := 0.0
var _time := 0.0
var _ok := false
var _active := true
var _parallax := Vector2.ZERO      # geglättete Mausstellung -1..1
var _flare := 0.0
var _beam: SpotLight3D             # Lichtschacht des Projektors im Nebel
var _lens_mat: ShaderMaterial
var _cone_mat: ShaderMaterial
var _warm := false                 # schon einmal gerendert (Shader übersetzt)
var _warm_frame := -1              # in diesem Bild bestellt warm_up sein Bild
var _rendering := false            # SubViewport rendert gerade jedes Bild …
var _render_from := 0              # … seit diesem Bild
# Einschalten (siehe Kopf)
var _power := 1.0
var _lens_on := 1.0                # 0 = Linse aus, 1 = an
var _spark := 0.0                  # Zündfunke der Linse, liegt wie set_flare oben drauf
var _power_lights: Array[Light3D] = []   # Raumlichter in Einschaltreihenfolge (das hinterste zuerst)
var _power_base := PackedFloat32Array()  # ihre Energie …
var _power_fog := PackedFloat32Array()   # … und Nebelenergie in Ruhe
var _lens_lights: Array[Light3D] = []
var _lens_base := PackedFloat32Array()
var _ambient_base := -1.0


func _init() -> void:
	name = "OfficeBackdrop"
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	viewport = SubViewport.new()
	viewport.name = "OfficeView"
	viewport.own_world_3d = true
	viewport.transparent_bg = false
	viewport.msaa_3d = Viewport.MSAA_4X
	viewport.use_debanding = true
	viewport.positional_shadow_atlas_size = 2048
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(viewport)
	_build_world()
	_view = TextureRect.new()
	_view.name = "OfficeImage"
	_view.texture = viewport.get_texture()
	_view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_view.stretch_mode = TextureRect.STRETCH_SCALE
	_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Linear: die Unschärfe tastet zwischen den Bildpunkten ab (bei 1:1-Abbildung sieht das Bild ohne Seite gleich aus)
	_view.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_material = HoloStyle.backdrop_material()
	_view.material = _material
	add_child(_view)
	resized.connect(_fit)
	get_viewport().size_changed.connect(_fit)
	visibility_changed.connect(func() -> void: set_active(_active))
	_fit()
	_load()
	_collect_power_lights()
	set_focus(_focus)   # die Bühne kann schon vor _ready zurückgenommen haben …
	set_power(_power)   # … oder eingeschaltet
	set_active(_active) # versteckt eingehängt (vorgeladen): rendert nicht


func _exit_tree() -> void:
	if viewport != null:
		viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED


## Nie eingehängt (vorgeladen, dann verworfen): die vorbereitete Szene nicht liegen lassen
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and preloaded != null and is_instance_valid(preloaded) \
			and not preloaded.is_inside_tree() and preloaded.get_parent() == null:
		preloaded.free()


func is_loaded() -> bool:
	return _ok


func is_warm() -> bool:
	return _warm or (_rendering and Engine.get_process_frames() > _render_from)


## Einmal rendern, auch versteckt (siehe VORLADEN): Shader und Pipelines dieser Welt werden JETZT übersetzt, während
## niemand hinsieht – nicht im ersten Bild der Überblendung. Danach schläft der SubViewport wieder (UPDATE_ONCE).
func warm_up() -> void:
	if viewport == null or is_warm() or not _ok:
		return
	_warm = true
	_warm_frame = Engine.get_process_frames()
	if viewport.render_target_update_mode != SubViewport.UPDATE_ALWAYS:
		viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


## Pfad der Szene – der Tempel liefert seinen eigenen
func scene_path() -> String:
	return SCENE_PATH


## Linse in Weltkoordinaten (Büro: fest auf dem Deckel)
func lens_point() -> Vector3:
	return LENS


## Missionsstart: die Lichtsäule steht auf der Linse, die Platte schwebt darüber – im Büro in Büromaßen
func holo_base() -> Vector3:
	return LENS


func holo_scale() -> float:
	return 1.0


## Vor dem Sturz rückt die Kamera um den Anteil closer auf der Linie zur Plattenmitte heran (Blick bleibt von oben)
func holo_approach(center: Vector3, from: Vector3, closer: float) -> Vector3:
	return center + (from - center) * (1.0 - closer)


func holo_tint(fallback: Color) -> Color:
	return fallback


## Linse in lokalen Koordinaten dieses Controls. Ohne geladenes Büro: die Stelle des 2D-Bilds (319 | 269 von 640 x 480).
func projector_screen_point() -> Vector2:
	if camera == null or viewport == null or not camera.is_inside_tree():
		return size * Vector2(319.0 / 640.0, 269.0 / 480.0)
	var px := camera.unproject_position(lens_point())
	var vp := Vector2(viewport.size)
	if vp.x < 1.0 or vp.y < 1.0:
		return size * 0.5
	return px * (size / vp)


func set_active(on: bool) -> void:
	_active = on
	if viewport == null:
		return
	var render := on and is_visible_in_tree()
	var frame := Engine.get_process_frames()
	if render:
		viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		if not _rendering:
			_render_from = frame
	else:
		# Warm ist erst, wer ein Bild zu Ende gerendert hat – nicht, wer im selben Bild an- und wieder abgeschaltet wurde
		if _rendering and frame > _render_from and _ok:
			_warm = true
		# ein Aufwärmbild aus diesem Bild (warm_up) nicht verwerfen
		viewport.render_target_update_mode = SubViewport.UPDATE_ONCE if _warm_frame == frame \
			else SubViewport.UPDATE_DISABLED
	_rendering = render
	set_process(render)


## Hinter einer Seite zurücktreten (die Bühne blendet amount weich 0 → 1): Shader dunkelt ab, zeichnet weich und
## staucht Spitzlichter; das Glühen wird an der Quelle schwächer, damit der Lampenhof nicht unter die Kästen blüht.
func set_focus(amount: float) -> void:
	_focus = clampf(amount, 0.0, 1.0)
	if _material != null:
		_material.set_shader_parameter("amount", _focus)
	if _env != null:
		var glow := lerpf(glow_free, glow_focused, _focus)
		if not is_equal_approx(_env.glow_intensity, glow):
			_env.glow_intensity = glow


## Projektor flammt auf (launch_sequence beim Missionsstart): Linse gleißt, Kegel wird dichter, der Lichtschacht im
## Nebel steht hell. 0 = Ruhe.
func set_flare(amount: float) -> void:
	_flare = clampf(amount, 0.0, 1.5)
	_apply_projector()


## Linse, Kegel und Lichtschacht aus Aufflammen (set_flare), Zündfunke und Einschaltzustand – der Tempel ersetzt das
func _apply_projector() -> void:
	var flare := _flare + _spark
	if _lens_mat != null:
		_lens_mat.set_shader_parameter("energy", (LENS_ENERGY + FLARE_LENS * flare) * _lens_on)
	if _cone_mat != null:
		_cone_mat.set_shader_parameter("alpha", (CONE_ALPHA + FLARE_CONE * flare) * _lens_on)
	if _beam != null:
		_beam.light_energy = (BEAM_ENERGY + FLARE_BEAM * flare) * _lens_on
		_beam.light_volumetric_fog_energy = (BEAM_FOG + FLARE_FOG * flare) * _lens_on


## Einschalten (siehe Kopf). amount = Anteil der Einschaltzeit; 1 = alles in Ruhe (auch ohne je aufgerufen zu sein).
func set_power(amount: float) -> void:
	_power = clampf(amount, 0.0, 1.0)
	if _view != null:
		var k := smoothstep(0.0, POWER_FADE, _power)
		_view.modulate = Color(k, k, k)
	for i in _power_lights.size():
		if not is_instance_valid(_power_lights[i]):
			continue
		var e := _ignite((_power - _wave_start(i)) / POWER_IGNITE, power_flicker) if _power < 1.0 else 1.0
		_power_lights[i].light_energy = _power_base[i] * e
		_power_lights[i].light_volumetric_fog_energy = _power_fog[i] * e
	if _env != null and _ambient_base >= 0.0:
		_env.ambient_light_energy = _ambient_base * (smoothstep(POWER_AMBIENT.x, POWER_AMBIENT.y, _power)
			if _power < 1.0 else 1.0)
	_lens_on = smoothstep(POWER_LENS_AT, POWER_LENS_AT + 0.03, _power) if _power < 1.0 else 1.0
	_spark = POWER_SPARK * exp(-(_power - POWER_LENS_AT) * POWER_SPARK_DECAY) \
		if _power >= POWER_LENS_AT and _power < 1.0 else 0.0
	for i in _lens_lights.size():
		if is_instance_valid(_lens_lights[i]):
			_lens_lights[i].light_energy = _lens_base[i] * _lens_on * (1.0 + _spark)
	_apply_projector()
	_power_changed()


## Haken für Unterklassen: Einschaltzustand hat sich geändert (_power, _lens_on, _spark gelten schon)
func _power_changed() -> void:
	pass


## Startpunkt (Anteil) des i-ten Lichts der Welle
func _wave_start(i: int) -> float:
	if _power_lights.size() <= 1:
		return POWER_WAVE.x
	return lerpf(POWER_WAVE.x, POWER_WAVE.y, float(i) / float(_power_lights.size() - 1))


## Einschaltkurve eines Lichts: x 0 → 1 über POWER_IGNITE; flicker > 0 = kurzes Aufzucken und Zurückfallen wie eine
## Leuchtstoffröhre, bevor es steht (bei 0,5: Blitz ≈ 0,5 bei x 0,15, Delle ≈ 0,25 bei x 0,5, dann an)
static func _ignite(x: float, flicker: float) -> float:
	if x <= 0.0:
		return 0.0
	if x >= 1.0:
		return 1.0
	return clampf(smoothstep(0.0, 1.0, x) + flicker * sin(x * PI * 3.0) * (1.0 - x), 0.0, 1.0)


## Lichter der Welt für das Einschalten merken (einmal, nach dem Laden – in Ruhe): Linsenlichter zünden mit der Linse,
## der Rest geht als Welle an, das hinterste (weiteste von der Kamera) zuerst. Der Lichtschacht (_beam) gehört der Linse
## über _apply_projector.
func _collect_power_lights() -> void:
	_power_lights.clear()
	_lens_lights.clear()
	_power_base.clear()
	_power_fog.clear()
	_lens_base.clear()
	if _env != null:
		_ambient_base = _env.ambient_light_energy
	if viewport == null:
		return
	var wave: Array[Light3D] = []
	for node: Node in viewport.find_children("*", "Light3D", true, false):
		var light := node as Light3D
		if light == _beam:
			continue
		if LENS_LIGHTS.has(String(light.name)):
			_lens_lights.append(light)
			_lens_base.append(light.light_energy)
		else:
			wave.append(light)
	var eye := rest_position
	wave.sort_custom(func(a: Light3D, b: Light3D) -> bool:
		return a.global_position.distance_squared_to(eye) > b.global_position.distance_squared_to(eye))
	for light: Light3D in wave:
		_power_lights.append(light)
		_power_base.append(light.light_energy)
		_power_fog.append(light.light_volumetric_fog_energy)


func _process(delta: float) -> void:
	_time += delta
	_follow_mouse(delta)
	if not cinematic:
		_place_camera()


## Maus in -1..1 über diesem Control, geglättet (exp: unabhängig von der Bildrate gleich träge)
func _follow_mouse(delta: float) -> void:
	var target := Vector2.ZERO
	if parallax and size.x >= 1.0 and size.y >= 1.0:
		target = (get_local_mouse_position() / size * 2.0 - Vector2.ONE).clamp(-Vector2.ONE, Vector2.ONE)
	_parallax = _parallax.lerp(target, 1.0 - exp(-PARALLAX_SMOOTH * minf(delta, 0.1)))


## Fensterpixel statt Oberflächen-Einheiten: canvas_items-Streckung rechnet die Oberfläche in 1152 x 648, das Fenster ist
## 1920 x 1080 – ein SubViewport in Oberflächengröße wäre unscharf hochgezogen (siehe pixel_viewport.gd, gemessen).
func _fit() -> void:
	if viewport == null:
		return
	if _material != null and size.x >= 1.0:
		_material.set_shader_parameter("aspect", size.y / size.x)   # runde Unschärfe auch im Breitbild
	var scale := get_viewport().get_final_transform().get_scale() * get_global_transform_with_canvas().get_scale()
	var px := Vector2i((size * scale).round())
	px.x = clampi(px.x, 64, MAX_PIXELS.x)
	px.y = clampi(px.y, 64, MAX_PIXELS.y)
	if viewport.size != px:
		viewport.size = px


func _place_camera() -> void:
	if camera == null:
		return
	camera.transform = base_camera_transform()
	camera.fov = rest_fov


## Drift + Parallaxe: Maus rechts → Kamera rechts, Maus oben → Kamera hoch (nahe Dinge wandern gegen ferne).
## motion_scale streckt nur die Wege (in einem größeren Raum wären 4 cm unsichtbar), die Winkel bleiben.
func base_camera_transform() -> Transform3D:
	var t := _time if drift else 0.0
	var offset := Vector3(
		sin(t * TAU / DRIFT_POS_PERIOD.x) * DRIFT_POS.x + _parallax.x * PARALLAX_POS.x,
		sin(t * TAU / DRIFT_POS_PERIOD.y + 1.3) * DRIFT_POS.y - _parallax.y * PARALLAX_POS.y,
		sin(t * TAU / DRIFT_POS_PERIOD.z + 0.7) * DRIFT_POS.z) * motion_scale
	var euler := Vector3(
		deg_to_rad(rest_pitch_deg + sin(t * TAU / DRIFT_PITCH_PERIOD + 2.1) * DRIFT_PITCH_DEG),
		deg_to_rad(sin(t * TAU / DRIFT_YAW_PERIOD + 0.4) * DRIFT_YAW_DEG),
		0.0)
	return Transform3D(Basis.from_euler(euler), rest_position + offset)


# ==============================================================================
#  WELT: Umgebung, Lichter, Kamera
# ==============================================================================

func _build_world() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.0, 0.0, 0.0)
	# Grundlicht aus einem Verlaufshimmel statt einer Farbe (S-PROJ: alles im Violettstich, unten kühl): Flächen, die
	# nach oben schauen (Tisch), bekommen Violett, Unterseiten und Fußleisten Petrol. Der Himmel ist nur Lichtquelle –
	# zu sehen bleibt Schwarz (geschlossener Raum). Spiegelungen kommen aus demselben Verlauf: der glänzende Tisch und
	# das Nickel der Lampe tragen so einen violetten Schimmer statt eines schwarzen Lochs.
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.40, 0.22, 0.70)
	sky_mat.sky_horizon_color = Color(0.20, 0.10, 0.38)
	sky_mat.ground_horizon_color = Color(0.07, 0.24, 0.30)
	sky_mat.ground_bottom_color = Color(0.03, 0.17, 0.20)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 1.0
	env.ambient_light_energy = 0.35
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.05
	# Glühen: Lampe (Emission 8), Lichtleisten (≈ 1,9), Status-LED, Linse und Bildschirme sollen ausblühen
	env.glow_enabled = true
	env.glow_intensity = GLOW_INTENSITY
	env.glow_strength = 1.0
	env.glow_bloom = 0.03
	env.glow_hdr_threshold = 0.95
	env.glow_hdr_luminance_cap = GLOW_LUMINANCE_CAP
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	env.ssao_enabled = true
	env.ssao_radius = 0.5
	env.ssao_intensity = 1.4
	# Mäßige Bildschirmspiegelung: der lackierte Tisch spiegelt Lampe, Leisten und Projektorlicht
	env.ssr_enabled = true
	env.ssr_max_steps = 48
	env.ssr_fade_in = 0.15
	env.ssr_fade_out = 2.0
	env.ssr_depth_tolerance = 0.2
	# Volumennebel, dünn und violett: Lampe, Wandstreifen und Projektor zeichnen darin weiche Lichtschächte; ein Hauch
	# Grundlicht im Nebel (ambient_inject) gibt dem Raum Luft, ohne das Schwarz grau zu machen
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.03
	env.volumetric_fog_albedo = Color(0.62, 0.5, 1.0)
	env.volumetric_fog_anisotropy = 0.5
	env.volumetric_fog_length = 9.0
	env.volumetric_fog_ambient_inject = 0.04
	env.volumetric_fog_sky_affect = 0.0

	camera = Camera3D.new()
	camera.name = "OfficeCamera"
	camera.fov = CAMERA_FOV
	camera.near = 0.05
	camera.far = 30.0
	camera.environment = env
	_env = env
	camera.current = true
	viewport.add_child(camera)
	_place_camera()

	# Schreibtischlampe: Diffusor auf der Unterseite des Schirms (x 0,67..1,09, y 1,04) – warmes Licht nach unten auf
	# den Tisch, mit Schatten (das einzige Licht mit Schatten: die Lampe macht das Bild)
	# Dritter bis fünfter Durchgang (LAMPE oben): flacher Abstandsabfall, mittelbreiter Kegel mit weichem Saum, KEIN
	# Glanz und keine Leuchtfläche – die Fläche machte im Lack das „Ei“. Der Kreis auf dem Tisch kommt nur aus dem
	# diffusen Licht; die Schatten weicht shadow_blur auf (ohne light_size gibt es keine Halbschatten-Fläche mehr).
	var lamp := SpotLight3D.new()
	lamp.name = "LampSpot"
	lamp.position = Vector3(0.88, 1.02, 0.23)
	lamp.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	lamp.light_color = LAMP_COLOR
	lamp.light_energy = LAMP_ENERGY
	lamp.light_specular = LAMP_SPECULAR
	lamp.spot_range = LAMP_RANGE
	lamp.spot_angle = LAMP_ANGLE
	lamp.spot_attenuation = LAMP_ATTEN
	lamp.spot_angle_attenuation = LAMP_ANGLE_ATTEN
	lamp.light_size = LAMP_SIZE
	lamp.shadow_enabled = true
	lamp.shadow_blur = 1.5
	lamp.light_volumetric_fog_energy = LAMP_FOG
	viewport.add_child(lamp)
	var lamp_glow := _omni("LampGlow", Vector3(0.88, 0.98, 0.26), LAMP_COLOR, LAMP_GLOW_ENERGY, 1.4)
	lamp_glow.light_specular = 0.0
	lamp_glow.omni_attenuation = LAMP_GLOW_ATTEN
	viewport.add_child(lamp_glow)
	# Senkrechte Lichtleisten an der Rückwand (x ±0,5, z −0,78). Vorher je ein Punktlicht an ihrem Fuß – das machte
	# harte weiße Flecken auf den Tisch. Jetzt streift je ein Strahler von der Leiste an der Wand NACH OBEN (leicht
	# nach hinten gekippt): hohe, weiche Lichtbahnen auf Säule und Paneelen wie die Verläufe im Original; der Tisch
	# liegt unter dem Kegel und bleibt fleckenfrei. Links violetter, rechts kühler – der Raum bekommt Richtung.
	for side: float in [-1.0, 1.0]:
		var wash := SpotLight3D.new()
		wash.name = "WallWash"
		wash.position = Vector3(0.5 * side, 0.82, -0.70)
		wash.rotation_degrees = Vector3(80.0, 0.0, 0.0)
		wash.light_color = Color(0.70, 0.58, 1.0) if side < 0.0 else Color(0.56, 0.78, 1.0)
		wash.light_energy = 1.5
		wash.spot_range = 2.8
		wash.spot_angle = 30.0
		wash.spot_attenuation = 0.9
		wash.shadow_enabled = false
		wash.light_volumetric_fog_energy = 0.6
		viewport.add_child(wash)
	# Violetter Strahler von oben vorn auf die Rückwand: oben satt violett, nach unten abfallend (der Verlauf des
	# Originals); dazu der alte Schleier, der die Tischkante färbt
	var wall := SpotLight3D.new()
	wall.name = "WallViolet"
	var wall_at := Vector3(0.0, 3.0, 1.3)
	wall.transform = Transform3D(Basis.looking_at(Vector3(0.0, 1.7, -0.9) - wall_at, Vector3.UP), wall_at)
	wall.light_color = Color(0.50, 0.28, 1.0)
	wall.light_energy = 1.4
	wall.spot_range = 5.0
	wall.spot_angle = 50.0
	wall.spot_attenuation = 0.8
	wall.shadow_enabled = false
	wall.light_volumetric_fog_energy = 0.0
	viewport.add_child(wall)
	viewport.add_child(_omni("PurpleWash", Vector3(0.0, 2.5, 1.7), Color(0.56, 0.34, 0.95), 0.35, 5.0))
	# Petrol von unten hinter dem Tisch: die unteren Wandpaneele und die Rückkonsole kühl (Gegenstück zum Violett oben)
	viewport.add_child(_omni("TealFloor", Vector3(0.0, 0.25, -0.62), Color(0.10, 0.70, 0.75), 0.6, 2.2))
	# Cyan-Schimmer der Monitorreihe hinter dem Tisch
	viewport.add_child(_omni("ScreenSpill", Vector3(0.0, 0.85, -1.12), Color(0.25, 0.9, 0.85), 0.22, 1.4))
	# Projektor: Kegel nach oben – im Nebel ein weicher Lichtschacht (set_flare dreht ihn beim Missionsstart auf) –,
	# dazu ein kleiner violetter Kantenschein, damit das dunkle Gerät auf dem dunklen Tisch Kontur hat
	_beam = SpotLight3D.new()
	_beam.name = "ProjectorCone"
	_beam.position = LENS + Vector3(0.0, 0.01, 0.0)
	_beam.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	_beam.light_color = Color(0.58, 0.44, 1.0)
	_beam.light_energy = BEAM_ENERGY
	_beam.spot_range = 2.6
	_beam.spot_angle = 26.0
	_beam.light_volumetric_fog_energy = BEAM_FOG
	_beam.shadow_enabled = false
	viewport.add_child(_beam)
	viewport.add_child(_omni("ProjectorRim", LENS + Vector3(0.0, 0.09, 0.12), Color(0.66, 0.52, 1.0), 0.25, 0.5))
	_build_projector()
	_build_dust()


static func _omni(node_name: String, pos: Vector3, color: Color, energy: float, reach: float) -> OmniLight3D:
	var light := OmniLight3D.new()
	light.name = node_name
	light.position = pos
	light.light_color = color
	light.light_energy = energy
	light.omni_range = reach
	light.shadow_enabled = false
	light.light_volumetric_fog_energy = 0.0
	return light


## Der Projektor bekommt sichtbares Licht: eine glimmende Linse (flache Scheibe knapp über dem Deckel, flackert leise)
## und darüber einen weichen, additiven Lichtkegel – vorher war das Gerät ein dunkles Kästchen ohne Strahl.
func _build_projector() -> void:
	var shader := load(SHADER_BEAM) as Shader
	if shader == null:
		return
	var lens := MeshInstance3D.new()
	lens.name = "ProjectorLens"
	var disc := CylinderMesh.new()
	disc.top_radius = 0.028
	disc.bottom_radius = 0.028
	disc.height = 0.003
	disc.radial_segments = 24
	disc.rings = 1
	lens.mesh = disc
	lens.position = Vector3(LENS.x, 0.853, LENS.z)
	lens.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_lens_mat = ShaderMaterial.new()
	_lens_mat.shader = shader
	_lens_mat.set_shader_parameter("color", Color(0.78, 0.70, 1.0))
	_lens_mat.set_shader_parameter("energy", LENS_ENERGY)
	_lens_mat.set_shader_parameter("alpha", 0.9)
	_lens_mat.set_shader_parameter("solid", 1.0)
	_lens_mat.set_shader_parameter("flicker", 0.08)
	lens.material_override = _lens_mat
	viewport.add_child(lens)
	var cone := MeshInstance3D.new()
	cone.name = "ProjectorGlow"
	var mesh := CylinderMesh.new()
	mesh.top_radius = CONE_TOP_RADIUS
	mesh.bottom_radius = 0.026
	mesh.height = CONE_HEIGHT
	mesh.radial_segments = 32
	mesh.rings = 4
	mesh.cap_top = false
	mesh.cap_bottom = false
	cone.mesh = mesh
	cone.position = Vector3(LENS.x, 0.853 + CONE_HEIGHT * 0.5, LENS.z)
	cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_cone_mat = ShaderMaterial.new()
	_cone_mat.shader = shader
	_cone_mat.set_shader_parameter("color", COL_PROJECTOR)
	_cone_mat.set_shader_parameter("energy", 1.0)
	_cone_mat.set_shader_parameter("alpha", CONE_ALPHA)
	_cone_mat.set_shader_parameter("height", CONE_HEIGHT)
	_cone_mat.set_shader_parameter("top_fade", 0.25)
	cone.material_override = _cone_mat
	viewport.add_child(cone)


## Staub, der im Licht treibt: unter dem Lampenschirm warm, über dem Projektor violett. GPU-Teilchen mit leichter
## Verwirbelung (kein CPU-Aufwand je Bild), additiv, ein weicher Punkt je Korn. preprocess: beim Öffnen schon verteilt.
func _build_dust() -> void:
	var dot := _dust_dot()
	viewport.add_child(_dust("DustLamp", Vector3(0.86, 0.90, 0.22), Vector3(0.22, 0.12, 0.24),
		Color(1.0, 0.80, 0.58, 0.4), DUST_LAMP, dot))
	viewport.add_child(_dust("DustProjector", Vector3(LENS.x, 1.12, LENS.z), Vector3(0.16, 0.26, 0.16),
		Color(0.72, 0.62, 1.0, 0.38), DUST_PROJECTOR, dot))


## Ein weicher runder Punkt (ein Staubkorn)
static func _dust_dot() -> GradientTexture2D:
	var dot := GradientTexture2D.new()
	var fade := Gradient.new()
	fade.set_color(0, Color(1.0, 1.0, 1.0, 1.0))
	fade.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
	dot.gradient = fade
	dot.fill = GradientTexture2D.FILL_RADIAL
	dot.fill_from = Vector2(0.5, 0.5)
	dot.fill_to = Vector2(1.0, 0.5)
	dot.width = 32
	dot.height = 32
	return dot


## grain = Kantenlänge eines Korns, reach streckt Wege und Verwirbelung – in einem großen Raum (Tempel) wäre Büro-Staub
## unsichtbar klein und stünde scheinbar still
static func _dust(node_name: String, center: Vector3, extents: Vector3, color: Color, amount: int,
		dot: Texture2D, grain := DUST_SIZE, reach := 1.0) -> GPUParticles3D:
	var dust := GPUParticles3D.new()
	dust.name = node_name
	dust.position = center
	dust.amount = amount
	dust.lifetime = DUST_LIFETIME
	dust.preprocess = DUST_LIFETIME
	dust.randomness = 0.4
	dust.fixed_fps = 30
	dust.visibility_aabb = AABB(-extents * 1.6, extents * 3.2)
	dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	process.emission_box_extents = extents
	process.direction = Vector3.UP
	process.spread = 180.0
	process.initial_velocity_min = 0.002 * reach
	process.initial_velocity_max = 0.012 * reach
	process.gravity = Vector3(0.0, -0.0015 * reach, 0.0)
	process.turbulence_enabled = true
	process.turbulence_noise_strength = 0.6
	process.turbulence_noise_scale = 1.6 * reach
	process.turbulence_influence_min = 0.02
	process.turbulence_influence_max = 0.06
	process.scale_min = 0.5
	process.scale_max = 1.2
	process.color = color
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.2, 0.75, 1.0])
	ramp.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	var ramp_tex := GradientTexture1D.new()
	ramp_tex.gradient = ramp
	process.color_ramp = ramp_tex
	dust.process_material = process
	var quad := QuadMesh.new()
	quad.size = Vector2(grain, grain)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = dot
	mat.disable_receive_shadows = true
	quad.material = mat
	dust.draw_pass_1 = quad
	return dust


# ==============================================================================
#  MATERIALIEN DES BÜROS (eigene Kopien, nur für diese Instanz)
# ==============================================================================

## Lichtleisten, Bildschirme, Tisch und Wandpaneele bekommen eigene Materialien als surface_override. Gesucht wird
## nach Material- und Knotennamen der .glb (siehe Spezifikation §13); fehlt etwas, bleibt das Original stehen.
func _dress_office() -> void:
	var strip_shader := load(SHADER_STRIP) as Shader
	var screen_shader := load(SHADER_SCREEN) as Shader
	var copies := {}   # Originalmaterial -> Kopie (Tisch, Wände: eine Kopie für alle Teile)
	var strip_index := 0
	var screen_index := 0
	for node: Node in office.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null:
			continue
		var node_name := String(mi.name)
		for s in mi.mesh.get_surface_count():
			var mat := mi.get_active_material(s)
			if mat == null:
				continue
			var key := String(mat.resource_name)
			if node_name.ends_with("vertical light") and strip_shader != null:
				mi.set_surface_override_material(s, _strip_material(strip_shader, mi, strip_index))
				strip_index += 1
			elif key.ends_with("high-resolution display") and screen_shader != null and mat is BaseMaterial3D:
				var cursor := CURSOR_LEFT if node_name.begins_with("Left") else CURSOR_MAIN
				mi.set_surface_override_material(s, _terminal_material(screen_shader, mat as BaseMaterial3D, cursor,
					1.7 if node_name.begins_with("Left") else 0.0))
			elif key.begins_with("Reference appearance") and node_name.begins_with("Rear console") \
					and screen_shader != null and mat is BaseMaterial3D:
				mi.set_surface_override_material(s, _monitor_material(screen_shader, mat as BaseMaterial3D,
					_uv_region(mi.mesh, s), screen_index))
				screen_index += 1
			elif key.ends_with("continuous dark walnut") and mat is StandardMaterial3D:
				if not copies.has(mat):
					# Lackierter Nussbaum: glatter, mit Klarlack – Lampe, Leisten und Projektorlicht spiegeln sich (SSR)
					var desk := (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
					desk.roughness = 0.2
					desk.clearcoat_enabled = true
					desk.clearcoat = 0.55
					desk.clearcoat_roughness = 0.12
					copies[mat] = desk
				mi.set_surface_override_material(s, copies[mat])
			elif key.ends_with("lamp warm diffuser") and mat is BaseMaterial3D:
				if not copies.has(mat):
					# Diffusor und Leuchtlippe: volle Emission 8 brennt die Lippe gesättigt weiß aus (LAMP_DIFFUSER_EMISSION).
					# BaseMaterial3D statt StandardMaterial3D: Der glTF-Import kann auch ein ORMMaterial3D liefern – dann griff
					# die Abschwächung nie, und die volle Emission 8 blieb stehen
					var diffuser := (mat as BaseMaterial3D).duplicate() as BaseMaterial3D
					diffuser.emission_energy_multiplier = minf(diffuser.emission_energy_multiplier, LAMP_DIFFUSER_EMISSION)
					copies[mat] = diffuser
				mi.set_surface_override_material(s, copies[mat])
			elif key.ends_with("satin wall panels") and mat is StandardMaterial3D:
				if not copies.has(mat):
					# Paneele mit Violettstich und etwas mehr Glanz: die Wandstreifen zeichnen weiche Bahnen darauf
					var panel := (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
					panel.albedo_color = Color(0.17, 0.15, 0.26)
					panel.roughness = 0.34
					copies[mat] = panel
				mi.set_surface_override_material(s, copies[mat])


func _strip_material(shader: Shader, mi: MeshInstance3D, index: int) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = shader
	if mi.is_inside_tree():
		var box := mi.global_transform * mi.get_aabb()
		mat.set_shader_parameter("y_low", box.position.y)
		mat.set_shader_parameter("y_high", box.end.y)
	mat.set_shader_parameter("phase", float(index) * 2.3)
	return mat


static func _terminal_material(shader: Shader, source: BaseMaterial3D, cursor: Vector4, phase: float) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("screen", source.albedo_texture)
	mat.set_shader_parameter("mode", 0)
	mat.set_shader_parameter("boost", 1.2)
	mat.set_shader_parameter("cursor", cursor)
	mat.set_shader_parameter("phase", phase)
	return mat


static func _monitor_material(shader: Shader, source: BaseMaterial3D, region: Vector4, index: int) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("screen", source.albedo_texture)
	mat.set_shader_parameter("mode", 1)
	mat.set_shader_parameter("boost", 1.55)
	mat.set_shader_parameter("region", region)
	mat.set_shader_parameter("phase", float(index) * 1.37)
	return mat


## UV-Bereich einer Fläche (u0, v0, u1, v1) – die Rückbildschirme zeigen je einen Ausschnitt des Referenzbilds
static func _uv_region(mesh: Mesh, surface: int) -> Vector4:
	var arrays := mesh.surface_get_arrays(surface)
	if arrays.size() <= Mesh.ARRAY_TEX_UV or not (arrays[Mesh.ARRAY_TEX_UV] is PackedVector2Array):
		return Vector4(0.0, 0.0, 1.0, 1.0)
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	if uvs.is_empty():
		return Vector4(0.0, 0.0, 1.0, 1.0)
	var lo := uvs[0]
	var hi := uvs[0]
	for uv: Vector2 in uvs:
		lo = lo.min(uv)
		hi = hi.max(uv)
	return Vector4(lo.x, lo.y, hi.x, hi.y)


# ==============================================================================
#  LADEN
# ==============================================================================

func _load() -> void:
	var path := scene_path()
	if preloaded != null and is_instance_valid(preloaded):
		office = preloaded   # vorgeladen (siehe VORLADEN)
	else:
		office = _instantiate(path)
	preloaded = null
	_ok = office != null
	if _ok:
		viewport.add_child(office)
		_on_scene_loaded()
	else:
		push_warning("%s: %s nicht ladbar – das Menü zeigt das 2D-Bild" % [name, path])
	loaded.emit(_ok)


## Die Szene hängt schon in der Welt: Büro = Referenzteile ausblenden, Materialien anziehen. Der Tempel ersetzt das.
func _on_scene_loaded() -> void:
	office.name = "Office"
	for node: Node in office.find_children("*", "", true, false):
		for prefix: String in HIDE_PREFIXES:
			if String(node.name).begins_with(prefix) and node is Node3D:
				(node as Node3D).visible = false
	_dress_office()


## Importierte Szene, sonst GLTF zur Laufzeit. AudioLoader.can_load_imported prüft allgemein „.import da UND die Daten
## in .godot/imported vorhanden“ – dieselbe Prüfung wie bei Texturen (texture_loader.gd), sonst gäbe es Fehler-Spam.
## Ein Knoten, den generate_scene liefert, aber keiner als Node3D nimmt, wird gleich wieder freigegeben (kein Leck).
static func _instantiate(path: String) -> Node3D:
	if AudioLoader.can_load_imported(path):
		var packed := load(path) as PackedScene
		if packed != null:
			var node := packed.instantiate()
			if node is Node3D:
				return node as Node3D
			if node != null:
				node.free()
	if not FileAccess.file_exists(path):
		return null
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err := doc.append_from_file(path, state)
	if err != OK:
		push_warning("Menü-3D: GLTF-Fehler %s in %s" % [error_string(err), path])
		return null
	var scene := doc.generate_scene(state)
	if scene is Node3D:
		return scene as Node3D
	if scene != null:
		scene.free()
	return null


# ==============================================================================
#  VORLADEN IM HINTERGRUND (holo_stage, siehe Kopf)
# ==============================================================================

## Liest eine .glb ohne Import auf einem Arbeitsthread (GLTFDocument parst, Bilder werden dort dekodiert); die Szene
## entsteht danach auf dem Hauptthread (generate_scene in take_scene)
class GltfReader extends RefCounted:
	var path := ""
	var doc: GLTFDocument
	var state: GLTFState
	var ok := false

	func _init(p_path: String) -> void:
		path = p_path

	func run() -> void:
		doc = GLTFDocument.new()
		state = GLTFState.new()
		ok = doc.append_from_file(path, state) == OK


## Laden im Hintergrund anstoßen. Importiert: ResourceLoader-Thread (mit Unterthreads); sonst GltfReader auf dem
## WorkerThreadPool. Der Auftrag muss genau einmal mit take_scene oder release_scene abgeholt werden.
static func request_scene(path: String) -> Dictionary:
	var job := {"path": path, "mode": "none"}
	if AudioLoader.can_load_imported(path) \
			and ResourceLoader.load_threaded_request(path, "PackedScene", true) == OK:
		job["mode"] = "resource"
	elif FileAccess.file_exists(path):
		var reader := GltfReader.new(path)
		job["mode"] = "gltf"
		job["reader"] = reader
		job["task"] = WorkerThreadPool.add_task(reader.run, false, "Menü-3D " + path.get_file())
	return job


## Fertig gelesen? (ohne zu warten)
static func scene_ready(job: Dictionary) -> bool:
	match str(job.get("mode", "")):
		"resource":
			return ResourceLoader.load_threaded_get_status(str(job["path"])) != ResourceLoader.THREAD_LOAD_IN_PROGRESS
		"gltf":
			return WorkerThreadPool.is_task_completed(int(job["task"]))
	return true


## Abholen (Hauptthread): wartet, falls das Lesen noch läuft, und instanziert. null = nicht ladbar (die Bühne zeigt dann
## das 2D-Bild). Danach ist der Auftrag verbraucht.
static func take_scene(job: Dictionary) -> Node3D:
	var path := str(job.get("path", ""))
	var mode := str(job.get("mode", ""))
	job["mode"] = "taken"
	match mode:
		"resource":
			var packed := ResourceLoader.load_threaded_get(path) as PackedScene
			if packed != null:
				var node := packed.instantiate()
				if node is Node3D:
					return node as Node3D
				if node != null:
					node.free()
			push_warning("Menü-3D: %s ließ sich im Hintergrund nicht laden" % path)
		"gltf":
			WorkerThreadPool.wait_for_task_completion(int(job["task"]))
			var reader: GltfReader = job.get("reader")
			job.erase("reader")
			if reader != null and reader.ok:
				var scene := reader.doc.generate_scene(reader.state)
				if scene is Node3D:
					return scene as Node3D
				if scene != null:
					scene.free()
			push_warning("Menü-3D: GLTF %s ließ sich im Hintergrund nicht lesen" % path)
	return null


## Verwerfen (die Bühne geht, bevor der Raum gebraucht wurde): Lesen abwarten und alles freigeben – nichts bleibt im
## Lader liegen (ein nie abgeholter Thread-Auftrag hielte die Szene samt Texturen bis zum Programmende)
static func release_scene(job: Dictionary) -> void:
	var mode := str(job.get("mode", ""))
	job["mode"] = "taken"
	match mode:
		"resource":
			ResourceLoader.load_threaded_get(str(job["path"]))
		"gltf":
			WorkerThreadPool.wait_for_task_completion(int(job["task"]))
			job.erase("reader")
