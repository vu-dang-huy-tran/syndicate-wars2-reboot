extends RefCounted
## underground_kit.gd – BAUKASTEN DES UNTERGRUNDS (Plan „Keller, Kellereingänge, Tunnel und Brücken“, 2026-10-19), rein
## statisch wie interior_kit: die Hülle eines Kellers („Liner“: Innenwände in voller Höhe, schraffiertes Schnittband bis
## Brüstungshöhe, Boden- und Kappenflächen – ein aufgeschnittener Boden zeigt nie leeres Schwarz), die Tunnelröhre, die
## Schuttwand nach einem Einsturz und der Kiosk eines Kellereingangs. Alles auf Config.UNDERGROUND_VISUAL_LAYER (der Kiosk
## steht oben auf dem Gehweg und bleibt auf Ebene 1), ohne Schattenwurf, ohne GI, ohne Light3D. Die Liner-Materialien
## (shaders/underground_liner.gdshader, je Modus eines) baut und behält diese Datei selbst; was je Keller anders ist
## (Höhe, Brüstung, Stil, Akzentfarbe), steht in Instanz-Uniforms am MeshInstance3D – kein Material wird je verändert.
##
## DIE GRUBE (Etappe 1). underground_view schneidet den Boden über einem gezeigten Keller per Sehstrahl auf (shaders/
## underground_cut.gdshaderinc): weg fällt die Fußfläche UND der nahe Streifen davor. Jeder Strahl durch die Öffnung muss
## auf einer gezeichneten Fläche enden – dafür sorgt diese Hülle (Begründung im Kopf von underground_liner.gdshader):
##   Innenwände       auf der Innenfläche der Außenwand (Grundriss - INNER_INSET), Fußboden bis Straße, nur von innen
##   Außenflächen     auf Grundriss + OUTER_GROW, von -SLAB bis zur ECHTEN Bodenhöhe (nicht bis zur Oberkante der
##                    Schnittbox, die 0,25 m darüber liegt – sonst stünde eine dunkle Lippe über dem Gehweg)
##   Schnittkappe     Wandring auf Brüstungshöhe: fängt Strahlen, die in der Wandstärke absteigen
##   Erdboden         unter Raum und Wandring auf -SLAB
##   Portale          Lücken (Tunnelmund, Kiosk-Ausgang) mit Laibungen und einer Portal-Kappe je Lücke, einem eigenen Knoten
##                    "PortalCap_<i>" (Etappe 2 blendet ihn aus, sobald dahinter ein Tunnel gezeigt wird)
## Die Schnittbox muss GENAU zu diesen Außenflächen passen: underground_view nimmt OUTER_GROW und SLAB von hier.
##
## DER TUNNEL (Etappe 2, tunnel_liner) spricht dieselbe Sprache wie die Grube (vom Nutzer abgenommen, scratchpad e1_look):
## ein aufgeschnittener Graben – heller Estrich mit Warnstreifen (mode 3), Seitenwände als Tübbingringe in voller Höhe bis zur
## Straße (mode 0, Stil THEME_TUNNEL), die nahe Wand auf Brüstungshöhe geschnitten mit heller Krone, darüber dunkle Erde und
## die grelle Schnittkante auf Straßenhöhe. Licht nur als Leuchtflächen (warme Arbeitsleuchten, ihr Schein ist Emission),
## kein Light3D. Am Teilungspunkt ein SCHOTT (Rahmen auf den Wänden, Pfostenstümpfe, Winkel-Schwelle): Dort wechselt der
## Besitzer der Hälfte, door_passed feuert – der Türton bekommt einen sichtbaren Rahmen. An jedem Ende eine Portal-Kappe
## "PortalCap_0"/"PortalCap_1" (verschlossene Tür), solange das Haus dahinter nicht gezeigt wird (set_portal_caps).
## Die Schuttwand (rubble_wall) schließt einen Tunnel nach einem Einsturz auf der Seite des überlebenden Hauses.
##
## LANGE TUNNEL (Etappe 3, Nutzerwunsch „es dürfen auch lange Tunnel entstehen“, bis ~120 m mit bis zu 2 Knicken): Die Röhre
## ist ohnehin aus Stücken <= TUNNEL_PIECE gebaut (alles in EINEM Mesh, 4 Oberflächen, egal wie lang), Knicke auf Gehrung;
## Arbeitsleuchten (alle TUNNEL_LAMP_SPACING m) und Notlichter (TUNNEL_ALARM_SPACING) malt der Shader längs des Bogens. Dazu jetzt: senkrechte Ecklinien
## auch an jedem KNICK (UV2 = Abstand zur nächsten Ecke, nicht nur zu den Enden – die Röhre liest sich als Folge von
## Kästen wie die Grube), Kilometrierung auf dem Boden alle CHAINAGE m (nur mit Schild) und ein grüner AUSGANG am Ende
## eines Kiosk-Tunnels (caps[e] = "exit", siehe tunnel_liner). window_cap liefert underground_view die Schnittfläche quer
## durch die Röhre am Ende eines Schnittfensters.
##
## DER KIOSK (Etappe 3, kiosk): Ein Kellereingang auf der Straße ist ein überdachter Treppenkiosk – kein Loch im Boden
## (final.md E5): Die Figur geht zur Tür, verschwindet wie im Aufzug und steht unten an der Tür (passages.gd). Damit es
## nach „hier geht es hinunter“ aussieht, malt kiosk.gdshader auf eine Fläche über der Öffnung eine Treppe, die per
## Blickstrahl in die Tiefe läuft (Interior Mapping), mit leuchtenden Stufenkanten und Neon-Handlauf. Zwei Arten:
##   cellar  kompakter Glaskasten am Haus (1,6 × 3,2 m, passt an die Fassadenseite eines 3,5-m-Gehwegs), Schild = Clubname
##           oder „B1“
##   plaza   Metro-Pavillon (3 × 5 m) mit Glasdach, Totem und leuchtendem Schildkasten (ohne Schrift – keine Benamungen)
## Je Kiosk 2 Oberflächen (Körper + Holo-Glas) und ein Label3D, Sichtweite DETAIL_RANGE_MEDIUM, nur Leuchtflächen, kein
## Light3D, keine Kollision (die setzt passages.gd unter "Underground"). kiosk_set_dead schaltet ihn ab (Haus eingestürzt):
## Licht aus, Schild dunkel, Sperrbretter vor der Tür, rotes Warnlicht.
##
## DIE ECHTE TREPPE (Etappe 3b, Nutzer: „treppe benutzen aniamtion, nicht beamen“): Unter jedem Kiosk liegt jetzt ein echter
## Treppenschacht, den die Figuren sichtbar hinunter- und hinaufgehen (passages.gd führt sie über walker.follow_script_path
## an den Punkten aus kiosk()["stair"]). Form: PODESTTREPPE mit zwei Läufen nebeneinander – der obere Lauf beginnt an der
## Kiosktür und fällt zur Rückseite (-z), ein Zwischenpodest hinter dem Kiosk (unter dem Gehweg), der untere Lauf kommt
## zurück und endet auf dem unteren Podest direkt am Ausgang. Warum zwei Läufe: 3,6 m Höhe brauchen bei 34° gut 5 m Lauf, der
## Kiosk ist 3,2 m lang, und der Ausgang in der Kellerwand liegt neben der Kioskmitte (underground_plan legt ihn dorthin) –
## ein gerader Lauf endete 3 m hinter dem Ausgang, der Weg zurück führte unter den eigenen Stufen durch. Der untere Lauf liegt
## auf der Seite des Ausgangs (Kellerkiosk: zum Haus, exit_local), so tritt die Figur vom Podest seitlich in den Keller bzw.
## (Platzkiosk) geradeaus durch die Endwand in den Tunnel.
##   Hülle des Schachts = basement_liner (dieselbe Schnittsprache: helle Wände, Erde, Krone, Ecklinien), Stufen, Podeste,
##   Mittelwange mit Neon-Handlauf und Wandhandläufe als EINE Oberfläche im Liner-Material (mode 2, Vertexfarbe r = STEP_KIND).
##   Gebaut wird erst beim ersten Öffnen (kiosk_set_open / kiosk_ensure_stair) und NICHT unter dem Kioskkörper: Die Sichtblocker-
##   Logik (building_interiors._collect_geometry) blendete sonst mit dem Kiosk auch die Treppe aus, sobald die Figur darin steht.
##   Der Knoten hängt neben dem Körper (unter "Underground") und geht mit dem Kiosk (tree_exiting). Sichtbar nur, solange offen.
##   kiosk_set_open blendet dazu Dach, Schild, Glas und Bordrahmen des Kiosks aus (gerastert, kiosk.gdshader) und verbirgt die
##   gemalte Treppe der Schachtfläche, damit sie nie über einer Figur auf den echten Stufen liegt.
##   kiosk_stair_space liefert den Raum für passages.stair_spaces() im Schema von underground_spaces (Schnittbox = Außenflächen
##   der Schachthülle), set_door_open öffnet die Portal-Tür am Ausgang (Kellerkappe bzw. grüner EXIT des Tunnels) für den Gang.
##
## VERTRAG: basement_liner, theme_of (Etappe 1), tunnel_liner, rubble_wall, set_portal_caps (Etappe 2), kiosk,
## kiosk_set_dead, window_cap (Etappe 3), kiosk(..., depth, exit_local) mit "stair"/"shaft", kiosk_stair_plan,
## kiosk_set_stair, kiosk_ensure_stair, kiosk_set_open, kiosk_stair_space, set_door_open (Etappe 3b) fertig.

const Config = preload("res://scripts/config.gd")
const Levels = preload("res://scripts/world/levels.gd")
const Terrain = preload("res://scripts/world/terrain.gd")
const SkybridgeKit = preload("res://scripts/world/underground/skybridge_kit.gd")
const LINER_SHADER := preload("res://shaders/underground_liner.gdshader")
const KIOSK_SHADER := preload("res://shaders/kiosk.gdshader")
const KIOSK_GLASS_SHADER := preload("res://shaders/skybridge_glass.gdshader")

## Außenfläche der Hülle (= Rand der Schnittbox) so weit vor dem Grundriss. Mit INNER_INSET 0,3 ist die Wand 0,35 dick.
const OUTER_GROW := 0.05
## Innenfläche so weit hinter dem Grundriss – dort, wo interior_kit sonst die Innenseite der Außenwand hat (die Keller-
## etage baut keine Außenwände; Trennwände und Möbel bleiben im selben Innenrechteck).
const INNER_INSET := Config.WALL_THICKNESS
## Erdboden unter Raum und Wandring: Fußboden - SLAB. Die Schnittbox reicht genauso tief.
const SLAB := 0.4
## Lichte Höhe eines Portals (Tunnelmund, Kiosk-Ausgang) über dem Fußboden.
const PORTAL_HEIGHT := 2.5

## Stile der Kellerhülle (theme_of), Muster im Liner-Shader (cut_info.w).
const THEME_BUNKER := 0   # Betonpaneele, Warnsockel, Natriumstreifen – Lager, Garage, schlichte Keller
const THEME_CLUB := 1     # schwarzer Lack, Neonröhren – Stripclub, Arkade
const THEME_DATA := 2     # blauschwarz, LED-Raster – Datenfestung
const THEME_CLINIC := 3   # weiß-türkise Fliesen, rote Kreuze – Klinik, Ripperdoc
const THEME_VAULT := 4    # Bernstein-Stahl mit Nieten – Pfandhaus
const THEME_TUNNEL := 5   # Tübbingringe, Kabelpritsche, Arbeitsleuchten – nur Tunnelwände (tunnel_liner)

## Wandstärke der Tunnelröhre: Innenfläche auf der halben lichten Breite, Außenfläche (= Rand der Schnittbox) so viel weiter
## draußen – wie beim Keller INNER_INSET + OUTER_GROW. underground_view legt sie auf die halbe lichte Breite eines Tunnelraums.
const TUNNEL_WALL := INNER_INSET + OUTER_GROW
## Wandstücke höchstens so lang: die Wandhöhe folgt je Ecke dem Boden darüber (Terrain.ground_at), unter Gelände sitzt die
## Schnittkante dann oben auf dem Hang statt in der Luft oder in der Erde.
const TUNNEL_PIECE := 2.0
## Pfostenstümpfe des Schotts: so weit ragen sie von der Wand in den Tunnel, so dick sind sie längs, bis Brüstungshöhe.
const BULKHEAD_DEPTH := 0.22
const BULKHEAD_THICK := 0.3
## Die Innenwand einer Portal-Kappe steht so weit im Tunnel (die echte Wand dahinter ist die Kellerwand des Hauses).
const CAP_INSET := 0.05
## Tunnelwände enden so weit UNTER der gemessenen Bodenoberkante: Nichts darf durch Fahrbahn oder Gehweg stoßen (die
## Glaskante von underground_view deckt die Fuge oben ab).
const TOP_SINK := 0.02
const DEFAULT_ACCENT := Color(0.35, 0.95, 1.0)
const RUBBLE_ACCENT := Color(1.0, 0.22, 0.08)   # Leuchtleiste der Absperrung vor einer Schuttwand: Warnrot
## Salz der Optik (final.md E8): Schuttbrocken je Lage gewürfelt, nie aus _ctx.rng.
const LOOK_SALT := 9931
## Kilometrierung langer Tunnel: alle so viele Meter eine Bodenschrift (nur mit Schild, erst ab 2 × CHAINAGE Länge).
const CHAINAGE := 36.0
## Grüne Ausgänge (wie interior_kit.PORTAL_EXIT): Ende eines Kiosk-Tunnels.
const EXIT_COLOR := Color(0.2, 1.0, 0.45)

## TUNNELLICHTER DEZENT (Nutzer 2026-10-20: „die lauflichter in tunneln viel dezenter machen“): Leuchtkästen, Rippenkanten,
## Kabel, Leitlinie und Notlichter der Röhre (Stil THEME_TUNNEL, mode 0/3 in underground_liner.gdshader) lagen teils über der
## Glow-Schwelle 1,6 (Leuchtkasten 2,6, Rippenkanten 1,7, Notlicht bis 2,6), die Leitstriche liefen mit 1,3 m/s, die
## Bodenlachen wechselten alle 3 m die Seite. Jetzt alles unter der Schwelle, schmal, ruhig – der Tunnel liest sich über den
## gleichmäßig hellen Estrich und die Tübbingwände. _liner_material setzt die Uniforms einmal, die Vorgaben im Shader sind
## dieselben Zahlen. In Klammern der alte Wert.
const TUNNEL_LAMP_GLOW := 0.9          # Leuchtkasten der Arbeitsleuchte (2,6 = LIT_STRIP)
const TUNNEL_LAMP_SIZE := Vector2(0.5, 0.07)   # Leuchtkasten Breite × Höhe in m (0,9 × 0,14)
const TUNNEL_LAMP_SPACING := 9.0       # Arbeitsleuchte je Wand alle so viele m, Gegenwand um die Hälfte versetzt (6)
const TUNNEL_WASH := 0.3               # Schein der Leuchte auf der Wand darunter, × Albedo (0,75)
const TUNNEL_FLOOR_BASE := 0.55        # Grundlicht des Estrichs, × Albedo (0,2) – trägt die Lesbarkeit
const TUNNEL_FLOOR_POOL := 0.28        # Lichtlache unter einer Leuchte obendrauf (0,85)
const TUNNEL_POOL_SIGMA := 2.2         # Breite der Lache längs in m (1,7) – weicher, kein Fleckenmuster
const TUNNEL_RIB_GLOW := 0.3           # Leuchtkanten der Tübbingrippen (1,7)
const TUNNEL_RIB_LINE := 0.012         # ... halbe Linienbreite in m (0,022)
const TUNNEL_CABLE_GLOW := 0.3         # Kabel in der Pritsche (0,9)
const TUNNEL_GUIDE_GLOW := 0.2         # Leitlinie in der Bodenmitte (0,9)
const TUNNEL_GUIDE_SPEED := 0.0        # Wandern der Leitstriche zum näheren Ausgang in m/s (1,3 – das „Lauflicht“): steht
const TUNNEL_GUIDE_PULSE := 0.3        # ... statt dessen langsames Atmen, Anteil der Helligkeit (0 = ruhig), Periode ~9 s
const TUNNEL_ALARM_GLOW := 0.6         # rote Notlichter (1,6 ± 1,0 mit 2,5 rad/s), jetzt ± 15 % mit 0,7 rad/s
const TUNNEL_ALARM_SPACING := 24.0     # ... je Wand alle so viele m, Gegenwand um die Hälfte versetzt (12)

## KIOSK (siehe Kopf). Lokal: Ursprung = Mitte der Grundfläche auf dem Boden, x quer, z längs, Tür an der +z-Stirn, y hoch.
const KIOSK_CELLAR := "cellar"
const KIOSK_PLAZA := "plaza"
## Grundfläche x (quer) × Dachhöhe × z (längs, Tür vorn). Kellerkiosk: x steht quer zur Fassade (1,6 m – auf dem 3,5-m-Gehweg
## bleiben 1,9 m Weg), z längs der Fassade; die Tür blickt den Gehweg entlang.
const CELLAR_KIOSK_SIZE := Vector3(1.6, 2.45, 3.2)
const PLAZA_KIOSK_SIZE := Vector3(3.0, 3.1, 5.0)
const CELLAR_STAIR := 1.1      # lichte Treppenbreite (= Türbreite)
const PLAZA_STAIR := 2.2
const KIOSK_DOOR_REACH := 0.6  # Türpunkt (Rückgabe "door") so weit vor der Türebene
## Sockel: Absatz und Schachtfläche liegen so hoch über dem Ursprung. Der Aufrufer setzt den Ursprung auf die Gehfläche;
## liegt er 0,1 m zu tief (Fahrbahn- statt Gehweghöhe, SIDEWALK_HEIGHT), verschwände eine bodennahe Schachtfläche unter der
## Gehwegplatte – 0,12 m Sockel sind gegen beides sicher (ein Kantstein hoch, die Figur verschwindet ohnehin an der Tür).
const KIOSK_SHAFT_Y := 0.12
const KIOSK_DARK := Color(0.075, 0.08, 0.095)
const LIT_STRIP_KIOSK := 2.6   # Leuchtleisten wie tower_dressing LIT_STRIP
## Schnittfläche am Fensterende (window_cap): Raumhöhe und Straßenplatte wie im Liner-Shader (ROOM_HEIGHT, TOP_BAND).
const WINDOW_ROOM := 3.0
const WINDOW_TOP_BAND := 0.45

## KIOSK-TREPPE (Etappe 3b, siehe Kopf). Maße lokal im Kiosk (Ursprung Mitte der Grundfläche auf dem Boden, Tür an +z).
const STAIR_DEPTH := 3.5          # Vorgabe: B1-Fußboden so tief unter dem Kiosk (Levels: Unterkante - 3,5)
const STAIR_RUN := 0.27           # Auftritt
const STAIR_RISE_MAX := 0.19      # höchste Steigung; die Stufenzahl folgt der Tiefe (3,6 m: 20 Stufen à 0,181 = 34°)
const STAIR_SPINE := 0.08         # Mittelwange zwischen den Läufen
const CELLAR_FLIGHT := 0.68       # lichte Breite je Lauf: Kellerkiosk (Schacht innen 1,44 – passt unter den 1,6-m-Kiosk)
const PLAZA_FLIGHT := 1.0         # Platzkiosk
const STAIR_MID_LANDING := 0.9    # Zwischenpodest längs (Kellerkiosk; Platz 1,1)
const CELLAR_BOTTOM := 1.4        # unteres Podest längs = Ausgang in der Kellerwand (passages EXIT_WIDTH)
const PLAZA_BOTTOM := 1.0         # unteres Podest vor der Endwand zum Tunnel
const CELLAR_EXIT_WIDTH := 1.4    # Lücke in der Schachtwand zum Keller (wie passages EXIT_WIDTH)
const PLAZA_EXIT_WIDTH := 2.2     # Lücke in der Endwand zum Tunnel (Tür des grünen Ausgangs bei 3 m Tunnelbreite)
const STAIR_SLAB := 0.3           # Laufplatte unter der Stufenkantenlinie
const STAIR_PARAPET := 0.9        # Handläufe und Wangenkrone über der Stufenkantenlinie
const STAIR_PARAPET_FOOT := 0.35  # Brüstung der Mittelwange über dem unteren Podest: so weit unter die Kantenlinie
## Platzkiosk: Außenfläche der Endwand so weit vor dem Tunnelende (die Kappe des Tunnels liegt 0,05 davor – kein Flimmern
## zweier Flächen in einer Ebene)
const STAIR_END_GAP := 0.06
## Vertexfarbe r der Treppenteile im Liner-Shader (mode 2, KIOSKTREPPE); g: 0 Tritt/Podest, 0,5 Setzstufe, 1 Wange/Platte
const STEP_KIND := 0.4
## Öffnen (kiosk_set_open): so lange blendet es, so weit gehen Glas und Schild zurück (Dach, Schild, Bordrahmen rastert
## kiosk.gdshader mit der Instanz-Uniform "open" weg)
const OPEN_FADE_TIME := 0.35
const OPEN_GLASS_FADE := 0.75
const OPEN_LABEL_FADE := 0.6

const _THEMES := {
	"stripclub": THEME_CLUB, "arkade": THEME_CLUB,
	"datenfestung": THEME_DATA,
	"klinik": THEME_CLINIC, "ripperdoc": THEME_CLINIC,
	"pfandhaus": THEME_VAULT,
}

# Liner-Materialien je Modus (0 Innenwand, 1 Außenfläche, 2 Flächen) – einmal gebaut, nie verändert
static var _liner_materials := {}
# Kiosk: Körper (kiosk.gdshader) und Holo-Glas (skybridge_glass.gdshader) – je eines für die Stadt, nie verändert
static var _kiosk_material: ShaderMaterial
static var _kiosk_glass: ShaderMaterial
# Linienvorlagen der Kioske (_kiosk_wire_source): ein BoxMesh je Maß für die ganze Stadt, nie verändert
static var _wire_boxes := {}


## LEUCHTKANTEN aus config.gd (Nutzer 2026-10-20: „die outlines sind viel zu stark am leuchten“, Config.UNDERGROUND_RIM_GLOW
## und Nachbarn): beim Anlegen gesetzt, danach nie verändert – ein Material je Modus für die ganze Stadt.
static func _liner_material(mode: int) -> ShaderMaterial:
	var mat: ShaderMaterial = _liner_materials.get(mode)
	if mat == null:
		mat = ShaderMaterial.new()
		mat.shader = LINER_SHADER
		mat.set_shader_parameter("mode", mode)
		mat.set_shader_parameter("rim_glow", Config.UNDERGROUND_RIM_GLOW)
		mat.set_shader_parameter("rim_width", Config.UNDERGROUND_RIM_WIDTH)
		mat.set_shader_parameter("line_glow", Config.UNDERGROUND_LINE_GLOW)
		mat.set_shader_parameter("crown_glow", Config.UNDERGROUND_CROWN_GLOW)
		mat.set_shader_parameter("grime_amount", Config.UNDERGROUND_GRIME)
		mat.set_shader_parameter("district_colors", Config.UNDERGROUND_DISTRICT_COLORS)
		# Tunnellichter (Konstanten TUNNEL_* oben) – wirken nur in der Röhre (Stil 5, Tunnelboden), sonst ungenutzt
		mat.set_shader_parameter("tunnel_lamp_glow", TUNNEL_LAMP_GLOW)
		mat.set_shader_parameter("tunnel_lamp_size", TUNNEL_LAMP_SIZE)
		mat.set_shader_parameter("tunnel_lamp_spacing", TUNNEL_LAMP_SPACING)
		mat.set_shader_parameter("tunnel_wash", TUNNEL_WASH)
		mat.set_shader_parameter("tunnel_floor_base", TUNNEL_FLOOR_BASE)
		mat.set_shader_parameter("tunnel_floor_pool", TUNNEL_FLOOR_POOL)
		mat.set_shader_parameter("tunnel_pool_sigma", TUNNEL_POOL_SIGMA)
		mat.set_shader_parameter("tunnel_rib_glow", TUNNEL_RIB_GLOW)
		mat.set_shader_parameter("tunnel_rib_line", TUNNEL_RIB_LINE)
		mat.set_shader_parameter("tunnel_cable_glow", TUNNEL_CABLE_GLOW)
		mat.set_shader_parameter("tunnel_guide_glow", TUNNEL_GUIDE_GLOW)
		mat.set_shader_parameter("tunnel_guide_speed", TUNNEL_GUIDE_SPEED)
		mat.set_shader_parameter("tunnel_guide_pulse", TUNNEL_GUIDE_PULSE)
		mat.set_shader_parameter("tunnel_alarm_glow", TUNNEL_ALARM_GLOW)
		mat.set_shader_parameter("tunnel_alarm_spacing", TUNNEL_ALARM_SPACING)
		_liner_materials[mode] = mat
	return mat


## Stärken der Glaskante über der Grube (shaders/underground_glass.gdshader) aus config.gd – für underground_view, einmal beim
## Anlegen seines Glasmaterials. Ohne diesen Aufruf gelten die Vorgaben im Shader (dieselben Zahlen wie in config.gd).
static func tune_glass(mat: ShaderMaterial) -> void:
	if mat == null:
		return
	mat.set_shader_parameter("edge_glow", Config.UNDERGROUND_RIM_GLOW)
	mat.set_shader_parameter("edge_w", Config.UNDERGROUND_RIM_WIDTH)
	mat.set_shader_parameter("spill_alpha", Config.UNDERGROUND_RIM_SPILL)


## Sichtebene des Untergrunds als Maske (GeometryInstance3D.layers).
static func underground_layers() -> int:
	return 1 << (Config.UNDERGROUND_VISUAL_LAYER - 1)


## Hülle eines Kellergeschosses. Lokal wie interior_kit.build: Ursprung = Mitte der Ebene auf Fußbodenhöhe, der Aufrufer
## hängt den Knoten unter den Etagenknoten.
##   size     Grundriss des Hauses (x/z zählen)
##   height   vom Fußboden bis zur Bodenoberkante darüber (B1 3,5 m, B2 6,5 m – Schnittband bis zur Straße)
##   portals  Lücken in der Hülle, je {"normal": Vector3, "offset": float, "width": float} (Tunnelmund, Kiosk-Ausgang);
##            offset entlang der Wand wie interior_kit (Tangente = normal × UP, also (-n.z, 0, n.x))
##   theme    Stil aus theme_of(type_key), accent = Leuchtfarbe der Kanten
## Ein MeshInstance3D "Liner" (bis zu 3 Oberflächen) plus je Portal ein "PortalCap_<i>". Kosten: ~3 Draw Calls, nur
## solange die Etage gezeigt wird; Bau unter 1 ms.
## with_caps = false: keine Portal-Kappen (Kiosk-Treppenschacht – hinter seinem Ausgang liegt immer Keller oder Tunnel).
static func basement_liner(_materials, size: Vector3, height: float, portals: Array, theme: int, accent: Color,
		with_caps := true) -> Node3D:
	var node := Node3D.new()
	node.name = "BasementLiner"
	var h := maxf(height, 0.6)
	var rail := minf(Config.RAIL_HEIGHT, h - 0.1)
	var ph := minf(PORTAL_HEIGHT, h - 0.3)
	var inner := Vector2(maxf(size.x / 2.0 - INNER_INSET, 0.2), maxf(size.z / 2.0 - INNER_INSET, 0.2))
	var outer := Vector2(size.x / 2.0 + OUTER_GROW, size.z / 2.0 + OUTER_GROW)
	# B2: Platte der Kellerebene darüber (B1-Fußboden) im Schnitt der Innenwand
	var slab_line := 0.0
	var above := Config.FLOOR_HEIGHT + Levels.BASEMENT_EXTRA
	if h > above + 1.0:
		slab_line = h - above
	var walls := [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]
	var gaps := {}   # Wandnormale -> Array[Vector2] (von, bis entlang der Tangente)
	for n: Vector3 in walls:
		gaps[n] = []
	var caps: Array[Dictionary] = []
	for p: Variant in portals:
		if not (p is Dictionary):
			continue
		var pd: Dictionary = p
		var n := _snap_normal(pd.get("normal", Vector3.ZERO))
		if n == Vector3.ZERO:
			continue
		var half_len := _along_half(inner, n)
		var w := clampf(float(pd.get("width", 2.0)), 0.6, half_len * 2.0 - 0.2)
		var c := clampf(float(pd.get("offset", 0.0)), -half_len + w / 2.0 + 0.1, half_len - w / 2.0 - 0.1)
		(gaps[n] as Array).append(Vector2(c - w / 2.0, c + w / 2.0))
		caps.append({"n": n, "from": c - w / 2.0, "to": c + w / 2.0})

	var s_in := _Surf.new()
	var s_out := _Surf.new()
	var s_cap := _Surf.new()
	for n: Vector3 in walls:
		var g: Array = gaps[n]
		var t := Vector3(-n.z, 0.0, n.x)
		# Innenwand (zeigt nach innen), volle Höhe
		var d_in := _across_half(inner, n)
		var l_in := _along_half(inner, n)
		for seg: Vector2 in _segments(-l_in, l_in, g):
			s_in.quad_st(n * d_in, t, seg.x, seg.y, 0.0, h, -n, Color(0, 0, 0), Vector2(-l_in, l_in))
		for gap: Vector2 in g:
			s_in.quad_st(n * d_in, t, gap.x, gap.y, ph, h, -n, Color(0, 0, 0), Vector2(-l_in, l_in))   # Sturz über dem Portal
		# Außenfläche (zeigt nach außen), -SLAB bis Bodenhöhe
		var d_out := _across_half(outer, n)
		var l_out := _along_half(outer, n)
		for seg: Vector2 in _segments(-l_out, l_out, g):
			s_out.quad_st(n * d_out, t, seg.x, seg.y, -SLAB, h, n, Color(0, 0, 0))
		for gap: Vector2 in g:
			s_out.quad_st(n * d_out, t, gap.x, gap.y, ph, h, n, Color(0, 0, 0))
			s_out.quad_st(n * d_out, t, gap.x, gap.y, -SLAB, 0.0, n, Color(0, 0, 0))
			# Laibungen, Sturzunterseite und Schwelle durch die Wandstärke (Schnittflächen)
			for s: float in [gap.x, gap.y]:
				var side := t if s == gap.x else -t
				s_cap.quad([n * d_in + t * s, n * d_out + t * s, n * d_out + t * s + Vector3.UP * ph,
					n * d_in + t * s + Vector3.UP * ph], side,
					[Vector2(0, 0), Vector2(d_out - d_in, 0), Vector2(d_out - d_in, ph), Vector2(0, ph)], Color(0.5, 0, 0))
			s_cap.quad([n * d_in + t * gap.x + Vector3.UP * ph, n * d_out + t * gap.x + Vector3.UP * ph,
				n * d_out + t * gap.y + Vector3.UP * ph, n * d_in + t * gap.y + Vector3.UP * ph], Vector3.DOWN,
				[Vector2(0, 0), Vector2(d_out - d_in, 0), Vector2(d_out - d_in, gap.y - gap.x), Vector2(0, gap.y - gap.x)],
				Color(0.5, 0, 0))
			s_cap.quad([n * d_in + t * gap.x, n * d_out + t * gap.x, n * d_out + t * gap.y, n * d_in + t * gap.y], Vector3.UP,
				[Vector2(0, 0), Vector2(d_out - d_in, 0), Vector2(d_out - d_in, gap.y - gap.x), Vector2(0, gap.y - gap.x)],
				Color(0.5, 0, 0))
		# Schnittkappe auf Brüstungshöhe über der Wandstärke dieser Seite (x-Seiten zwischen den z-Streifen)
		var cap_len := l_out if absf(n.z) > 0.5 else l_in
		for seg: Vector2 in _segments(-cap_len, cap_len, g):
			var y := Vector3.UP * rail
			s_cap.quad([n * d_in + t * seg.x + y, n * d_out + t * seg.x + y, n * d_out + t * seg.y + y,
				n * d_in + t * seg.y + y], Vector3.UP,
				[Vector2(seg.x, 0), Vector2(seg.x, d_out - d_in), Vector2(seg.y, d_out - d_in), Vector2(seg.y, 0)],
				Color(0.5, 0, 0))
	# Erdboden unter Raum und Wandring
	var b := Vector3.DOWN * SLAB
	s_cap.quad([b + Vector3(-outer.x, 0, -outer.y), b + Vector3(outer.x, 0, -outer.y), b + Vector3(outer.x, 0, outer.y),
		b + Vector3(-outer.x, 0, outer.y)], Vector3.UP,
		[Vector2(-outer.x, -outer.y), Vector2(outer.x, -outer.y), Vector2(outer.x, outer.y), Vector2(-outer.x, outer.y)],
		Color(0, 0, 0))

	var mesh := ArrayMesh.new()
	for pair: Array in [[s_in, 0], [s_out, 1], [s_cap, 2]]:
		var surf: _Surf = pair[0]
		if surf.add_to(mesh):
			mesh.surface_set_material(mesh.get_surface_count() - 1, _liner_material(int(pair[1])))
	var cut_info := Vector4(h, rail, slab_line, float(theme))
	var liner := MeshInstance3D.new()
	liner.name = "Liner"
	liner.mesh = mesh
	_dress(liner, cut_info, accent)
	node.add_child(liner)

	# Portal-Kappen: verschlossene Tür in der Lücke, bündig mit der Außenfläche – eigener Knoten je Portal
	if not with_caps:
		caps.clear()
	for i in caps.size():
		var cap: Dictionary = caps[i]
		var n: Vector3 = cap["n"]
		var t := Vector3(-n.z, 0.0, n.x)
		var d_out := _across_half(outer, n)
		var g0: float = cap["from"]
		var g1: float = cap["to"]
		var w := g1 - g0
		var col := Color(1.0, clampf(w / 8.0, 0.0, 1.0), clampf(ph / 8.0, 0.0, 1.0))
		var sp := _Surf.new()
		sp.quad([n * d_out + t * g0, n * d_out + t * g1, n * d_out + t * g1 + Vector3.UP * ph,
			n * d_out + t * g0 + Vector3.UP * ph], -n,
			[Vector2(0, 0), Vector2(w, 0), Vector2(w, ph), Vector2(0, ph)], col)
		var cap_mesh := ArrayMesh.new()
		if sp.add_to(cap_mesh):
			cap_mesh.surface_set_material(0, _liner_material(2))
		var cap_node := MeshInstance3D.new()
		cap_node.name = "PortalCap_%d" % i
		cap_node.mesh = cap_mesh
		cap_node.set_meta("portal", {"normal": n, "offset": (g0 + g1) / 2.0, "width": w})
		_dress(cap_node, cut_info, accent)
		node.add_child(cap_node)
	return node


## Gemeinsame Einstellungen jedes Hüllen-Meshes: Untergrund-Ebene, kein Schatten, keine GI, Instanz-Uniforms (tunnel_info
## nur für Tunnelteile), meta keep_visible: LevelOfDetail.apply_to setzt der Hülle keine Sichtweite (eine Kappe unter 6 m
## bekäme sonst 150 m und fehlte am Rand einer weiten Ansicht).
static func _dress(mi: MeshInstance3D, cut_info: Vector4, accent: Color, tunnel_info := Vector4.ZERO) -> void:
	mi.layers = underground_layers()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	mi.set_meta("keep_visible", true)
	mi.set_instance_shader_parameter("cut_info", cut_info)
	mi.set_instance_shader_parameter("accent", accent)
	if tunnel_info != Vector4.ZERO:
		mi.set_instance_shader_parameter("tunnel_info", tunnel_info)


## Wandnormale auf die nächste Achse (±X, ±Z) runden; ZERO, wenn keine waagrechte Richtung.
static func _snap_normal(v: Variant) -> Vector3:
	if not (v is Vector3):
		return Vector3.ZERO
	var n: Vector3 = v
	if absf(n.x) < 0.01 and absf(n.z) < 0.01:
		return Vector3.ZERO
	if absf(n.x) >= absf(n.z):
		return Vector3.RIGHT if n.x > 0.0 else Vector3.LEFT
	return Vector3.BACK if n.z > 0.0 else Vector3.FORWARD


## Halbe Wandlänge (entlang der Tangente) und halber Abstand (entlang der Normalen) eines Rechtecks mit halben Maßen r.
static func _along_half(r: Vector2, n: Vector3) -> float:
	return r.y if absf(n.x) > 0.5 else r.x


static func _across_half(r: Vector2, n: Vector3) -> float:
	return r.x if absf(n.x) > 0.5 else r.y


## Teilstücke von a bis b ohne die Lücken (je Vector2(von, bis)).
static func _segments(a: float, b: float, gaps: Array) -> Array[Vector2]:
	var cuts: Array = gaps.duplicate()
	cuts.sort_custom(func(p: Vector2, q: Vector2) -> bool: return p.x < q.x)
	var out: Array[Vector2] = []
	var start := a
	for g: Vector2 in cuts:
		var g0 := clampf(g.x, a, b)
		var g1 := clampf(g.y, a, b)
		if g0 > start + 0.001:
			out.append(Vector2(start, g0))
		start = maxf(start, g1)
	if b > start + 0.001:
		out.append(Vector2(start, b))
	return out


## Stil der Kellerhülle nach Bautyp (THEME_*; 0 = schlichter Betonkeller).
static func theme_of(type_key: String) -> int:
	return int(_THEMES.get(type_key, THEME_BUNKER))


## Tunnelröhre entlang segments_world (Welt, y = Fußboden; der Knoten liegt im URSPRUNG, der Aufrufer hängt ihn unter einen
## Knoten im Weltursprung), lichte Breite width. height = Fußboden bis Bodenoberkante darüber (B1 flach 3,5) – nur der
## Rückfall: Die Wandhöhe misst die Hülle je Ecke selbst (Terrain.ground_at), damit die Schnittkante auch unter einem Hang
## auf dem Boden sitzt. caps = [Kappe am Anfang, Kappe am Ende] (bool, Startzustand von PortalCap_0/_1 – umschalten mit
## set_portal_caps, sobald das Haus am Ende gezeigt bzw. wieder geschlossen wird). Ein Eintrag "exit" (String) macht aus der
## Kappe den grünen AUSGANG eines Kiosk-Tunnels (Tür mit leuchtendem Rahmen und EXIT-Schild, meta "exit"): immer sichtbar,
## set_portal_caps lässt ihn stehen – hinter ihm liegt kein Haus, sondern die Treppe zum Kiosk.
## Lang (bis ~120 m) und mit Knicken: siehe Kopf (LANGE TUNNEL).
## split = Teilungspunkt (Welt; INF = Bogenmitte): dort steht das Schott. accent = Leuchtfarbe der Kanten (wie der Keller,
## building_interiors._accent_of), sign_text = Schablonenschrift auf dem Boden am Schott (leer = keine).
## Aufbau: ein MeshInstance3D "Liner" mit 4 Oberflächen (Wände, Außenflächen, Kronen/Erdboden/Schott, Boden) und zwei
## Kappen-Knoten mit je 3; alles auf der Untergrund-Ebene, ohne Schatten, ohne GI, meta keep_visible (LevelOfDetail lässt
## die Hülle in Ruhe). Kosten: Bau ~1 ms je 20 m (150 m ~3 ms), ~4 Draw Calls solange sichtbar (Sichtbarkeit steuert
## passages.gd).
## arc_info (optional, für eine Röhre in STÜCKEN – passages.gd baut lange Tunnel abschnittsweise): x = Bogen des Stückanfangs
## in der ganzen Röhre, y = Länge der ganzen Röhre (<= 0: dieses Stück ist die ganze Röhre). Damit laufen Tübbingringe,
## Arbeitsleuchten, Notlichter, die Leitlinie (immer zum näheren ECHTEN Ende) und die Kilometrierung über die Fugen weiter,
## und an einer Fuge stehen weder Ecklinien noch Wandstirnen (dort geht die Röhre im Nachbarstück weiter). split und das
## Schott bleiben Weltpunkt bzw. Bogen im Stück.
static func tunnel_liner(_materials, segments_world: PackedVector3Array, width: float, height: float, caps: Array,
		split := Vector3.INF, accent := DEFAULT_ACCENT, sign_text := "", arc_info := Vector2(0.0, -1.0)) -> Node3D:
	var node := Node3D.new()
	node.name = "TunnelLiner"
	var path := _tunnel_path(segments_world)
	if path.is_empty():
		return node
	var pts: PackedVector3Array = path["pts"]
	var arcs: PackedFloat32Array = path["s"]
	var miters: PackedVector3Array = path["m"]
	var rights: PackedVector3Array = path["r"]
	var corner0: PackedFloat32Array = path["c0"]
	var corner1: PackedFloat32Array = path["c1"]
	var count := pts.size()
	var total: float = arcs[count - 1]
	var w2 := maxf(width, 1.2) / 2.0
	var out2 := w2 + TUNNEL_WALL
	var rail := Config.RAIL_HEIGHT
	# Wandhöhe je Ecke und Seite: Fußboden bis Bodenoberkante über der Wand (Innen- und Außenfläche gemessen, das Tiefere),
	# dann das Minimum mit den Nachbarecken und TOP_SINK darunter. Grund: Zwischen zwei Ecken wird linear gemittelt – über
	# einer Bordsteinkante (Gehweg 0,1 / Fahrbahn 0) ragte die Wand sonst auf der Fahrbahnseite bis 5 cm heraus, samt
	# leuchtender Schnittkante, auch wenn der Tunnel gar nicht aufgeschnitten ist. Unsinn (unter 1,6 m) -> height.
	var side_h: Array[PackedFloat32Array] = []
	var sum := 0.0
	for si in 2:
		var raw := PackedFloat32Array()
		for k in count:
			var p := pts[k]
			var off := miters[k] * (w2 if si == 0 else -w2)
			var off_o := miters[k] * (out2 if si == 0 else -out2)
			raw.append(minf(Terrain.ground_at(p.x + off.x, p.z + off.z), Terrain.ground_at(p.x + off_o.x, p.z + off_o.z)) - p.y)
		var hs := PackedFloat32Array()
		for k in count:
			var h: float = raw[k]
			if k > 0:
				h = minf(h, raw[k - 1])
			if k < count - 1:
				h = minf(h, raw[k + 1])
			h -= TOP_SINK
			if h < 1.6:
				h = maxf(height, 1.6)
			hs.append(h)
			sum += h
		side_h.append(hs)
	var nominal := sum / float(count * 2)
	var heights := PackedFloat32Array()   # je Ecke die niedrigere Seite (Kappen, quer über die ganze Röhre)
	for k in count:
		heights.append(minf(side_h[0][k], side_h[1][k]))
	var s_split := total / 2.0
	if split.is_finite():
		s_split = _arc_at(pts, arcs, split)
	s_split = clampf(s_split, 0.0, total)
	# Stück einer längeren Röhre: Bogen-Versatz, ganze Länge, Fugen an den Enden (siehe arc_info)
	var s_off := maxf(arc_info.x, 0.0)
	var full := maxf(arc_info.y, s_off + total) if arc_info.y > 0.0 else total
	var seam0 := s_off > 0.01
	var seam1 := s_off + total < full - 0.01
	# Teilung AUF einer Fuge (passages.gd legt sie dorthin, wenn das Stück die echte Teilung nicht enthält): kein Schott, kein
	# Schott-Anstrich im Shader – sonst stünde an jeder Fuge eines langen Tunnels ein Rahmen (Integrator Etappe 3)
	var split_on_seam := (seam0 and s_split <= 0.01) or (seam1 and s_split >= total - 0.01)

	var s_in := _Surf.new()
	var s_out := _Surf.new()
	var s_cap := _Surf.new()
	var s_floor := _Surf.new()
	var down := Vector3.DOWN * SLAB
	for k in count - 1:
		var p0 := pts[k]
		var p1 := pts[k + 1]
		var m0 := miters[k]
		var m1 := miters[k + 1]
		var a0: float = arcs[k]
		var a1: float = arcs[k + 1]
		var u0 := a0 + s_off   # UV längs = Bogen in der GANZEN Röhre
		var u1 := a1 + s_off
		var right := rights[k]   # waagrechte Normale des Stücks (nach rechts)
		# Ecken dieses Abschnitts; eine Fuge zum Nachbarstück ist keine Ecke
		var k0: float = corner0[k] if not (seam0 and corner0[k] <= 0.001) else -1000.0
		var k1: float = corner1[k] if not (seam1 and corner1[k] >= total - 0.001) else total + 1000.0
		for side: float in [1.0, -1.0]:
			var flag := 1.0 if side > 0.0 else 0.0
			var hs: PackedFloat32Array = side_h[0 if side > 0.0 else 1]
			var h0: float = hs[k]
			var h1: float = hs[k + 1]
			var c0 := _tunnel_color(flag, h0, nominal)
			var c1 := _tunnel_color(flag, h1, nominal)
			var i0 := p0 + m0 * (w2 * side)
			var i1 := p1 + m1 * (w2 * side)
			var o0 := p0 + m0 * (out2 * side)
			var o1 := p1 + m1 * (out2 * side)
			# Innenwand (zeigt in den Tunnel), voll hoch – UV2 = Abstand zur nächsten Ecke des Stücks (Tunnelende ODER Knick):
			# Ecklinien an den Portalen und an jedem Knick
			var e0 := Vector2(a0 - k0, k1 - a0)
			var e1 := Vector2(a1 - k0, k1 - a1)
			s_in.quad_c([i0, i1, i1 + Vector3.UP * h1, i0 + Vector3.UP * h0], -right * side,
				[Vector2(u0, 0.0), Vector2(u1, 0.0), Vector2(u1, h1), Vector2(u0, h0)], [c0, c1, c1, c0], [e0, e1, e1, e0])
			# Außenfläche (zeigt nach außen), -SLAB bis Bodenhöhe
			s_out.quad([o0 + down, o1 + down, o1 + Vector3.UP * h1, o0 + Vector3.UP * h0], right * side,
				[Vector2(u0, -SLAB), Vector2(u1, -SLAB), Vector2(u1, h1), Vector2(u0, h0)], Color(0, 0, 0))
			# Krone auf Brüstungshöhe über der Wandstärke (uv.y = 0 an der Raumseite: Leuchtlinie)
			var y := Vector3.UP * rail
			s_cap.quad([i0 + y, o0 + y, o1 + y, i1 + y], Vector3.UP,
				[Vector2(u0, 0.0), Vector2(u0, TUNNEL_WALL), Vector2(u1, TUNNEL_WALL), Vector2(u1, 0.0)], Color(0.5, 0, 0))
		# Boden (lichte Breite) und Erdboden unter Boden und Wänden
		var l0 := p0 - m0 * w2
		var r0 := p0 + m0 * w2
		var l1 := p1 - m1 * w2
		var r1 := p1 + m1 * w2
		s_floor.quad([l0, r0, r1, l1], Vector3.UP,
			[Vector2(u0, -w2), Vector2(u0, w2), Vector2(u1, w2), Vector2(u1, -w2)], Color(0, 0, 0))
		s_cap.quad([p0 - m0 * out2 + down, p0 + m0 * out2 + down, p1 + m1 * out2 + down, p1 - m1 * out2 + down],
			Vector3.UP, [Vector2(u0, -out2), Vector2(u0, out2), Vector2(u1, out2), Vector2(u1, -out2)], Color(0, 0, 0))
	# Schnittflächen der Wandstärke an beiden Enden (bis Brüstungshöhe – darüber ist die nahe Wand weggeschnitten); an einer
	# Fuge nicht (die Wand läuft im Nachbarstück weiter)
	for e in 2:
		if (e == 0 and seam0) or (e == 1 and seam1):
			continue
		var k := 0 if e == 0 else count - 1
		var p := pts[k]
		var m := miters[k]
		var outward := -_tangent(rights[k]) if e == 0 else _tangent(rights[count - 2])
		for side: float in [1.0, -1.0]:
			var i := p + m * (w2 * side)
			var o := p + m * (out2 * side)
			s_cap.quad([i + down, o + down, o + Vector3.UP * rail, i + Vector3.UP * rail], outward,
				[Vector2(0.0, -SLAB), Vector2(TUNNEL_WALL, -SLAB), Vector2(TUNNEL_WALL, rail), Vector2(0.0, rail)],
				Color(0.5, 0, 0))
	if not split_on_seam:
		_bulkhead(s_cap, pts, arcs, rights, s_split, w2, rail)

	var mesh := ArrayMesh.new()
	for pair: Array in [[s_in, 0], [s_out, 1], [s_cap, 2], [s_floor, 3]]:
		var surf: _Surf = pair[0]
		if surf.add_to(mesh):
			mesh.surface_set_material(mesh.get_surface_count() - 1, _liner_material(int(pair[1])))
	var cut_info := Vector4(nominal, rail, 0.0, float(THEME_TUNNEL))
	var tunnel_info := Vector4(w2 * 2.0, full, s_split + s_off if not split_on_seam else -1000.0, 0.0)
	var liner := MeshInstance3D.new()
	liner.name = "Liner"
	liner.mesh = mesh
	_dress(liner, cut_info, accent, tunnel_info)
	node.add_child(liner)

	# Portal-Kappen an beiden Enden ("exit" = grüner Ausgang eines Kiosk-Tunnels, immer sichtbar)
	for e in 2:
		var k := 0 if e == 0 else count - 1
		var into := _tangent(rights[0]) if e == 0 else -_tangent(rights[count - 2])
		var exit := e < caps.size() and _cap_is_exit(caps[e])
		var cap := _tunnel_cap(pts[k], into, miters[k], w2, out2, heights[k], nominal, rail, exit)
		cap.name = "PortalCap_%d" % e
		cap.set_meta("end", e)
		if exit:
			cap.set_meta("exit", true)
		_dress(cap, cut_info, EXIT_COLOR if exit else accent, tunnel_info)
		cap.visible = exit or (e < caps.size() and _cap_on(caps[e]))
		node.add_child(cap)

	# KEINE Bodenschrift mehr (Kilometrierung „T-07  036 M“, Schild am Schott): Nutzer 2026-10-20 „Nimm die Benamungen
	# raus wie Skylink oder Metro“. sign_text bleibt nur als Parameter.
	return node


## Schablonenschrift auf dem Tunnelboden (Label3D, flach – Transform setzt der Aufrufer), weiß mit Deckkraft alpha.
static func _stencil(text: String, pixel_size: float, alpha: float) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.font_size = 72
	label.pixel_size = pixel_size
	label.outline_size = 0
	label.modulate = Color(1.0, 1.0, 1.0, alpha)
	label.shaded = false
	label.double_sided = true
	label.layers = underground_layers()
	label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	label.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	label.set_meta("keep_visible", true)
	return label


## Kappen-Eintrag (caps[e]) sichtbar? bool wie gehabt, "exit" (und jeder andere nichtleere Text) ja, Zahl != 0 ja.
static func _cap_on(v: Variant) -> bool:
	if v is bool:
		return bool(v)
	if v is String or v is StringName:
		return String(v) != ""
	if v is int or v is float:
		return float(v) != 0.0
	return false


## Kappen-Eintrag "exit": das Ende eines Kiosk-Tunnels (grüner Ausgang statt verschlossener Haustür).
static func _cap_is_exit(v: Variant) -> bool:
	return (v is String or v is StringName) and String(v).to_lower() == "exit"


## Portal-Kappen eines Tunnels (PortalCap_0/_1 aus tunnel_liner) zeigen oder verbergen: caps = [Anfang, Ende] (bool).
## true = das Haus an diesem Ende wird NICHT gezeigt – die Kappe schließt den Graben, sonst sähe man ins Leere.
static func set_portal_caps(liner: Node, caps: Array) -> void:
	if liner == null or not is_instance_valid(liner):
		return
	for e in 2:
		var cap := liner.get_node_or_null("PortalCap_%d" % e) as Node3D
		if cap != null:
			cap.visible = cap.has_meta("exit") or (e < caps.size() and _cap_on(caps[e]))


## Schuttwand quer im Tunnel an at (Welt, Fußboden), Vorderseite in Richtung normal (zum überlebenden Haus), so breit wie
## der Tunnel. Ein Haufen gewürfelter Betonbrocken auf einer Böschung bis unter die Decke, Bewehrungseisen, davor eine
## Absperrung mit roter Leuchtleiste. Knoten "RubbleWall" (Transform: at, +Z = normal; der Aufrufer hängt ihn unter einen
## Knoten im Weltursprung), 1 Oberfläche, Untergrund-Ebene, kein Schatten, keine GI. Würfel je Lage (LOOK_SALT), nie aus
## _ctx.rng. Keine Kollision – den Blocker setzt passages.gd.
static func rubble_wall(_materials, at: Vector3, normal: Vector3, width: float) -> Node3D:
	var node := Node3D.new()
	node.name = "RubbleWall"
	var front := Vector3(normal.x, 0.0, normal.z)
	front = front.normalized() if front.length() > 0.01 else Vector3.BACK
	var lateral := Vector3.UP.cross(front).normalized()
	node.transform = Transform3D(Basis(lateral, Vector3.UP, front), at)
	var w := maxf(width, 1.2)
	var hw := w / 2.0
	var top := Config.FLOOR_HEIGHT - 0.1   # bis unter die Decke
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(roundi(at.x * 10.0), LOOK_SALT, roundi(at.z * 10.0))) ^ Config.CITY_SEED
	var s := _Surf.new()
	var rubble := Color(0.25, 0.5, 0.0)
	# Rückwand (schließt den Querschnitt dicht) und Böschung von hinten oben zum Fuß vorn
	s.quad([Vector3(-hw, 0.0, -1.6), Vector3(hw, 0.0, -1.6), Vector3(hw, top, -1.6), Vector3(-hw, top, -1.6)], Vector3.BACK,
		[Vector2(0, 0), Vector2(w, 0), Vector2(w, top), Vector2(0, top)], Color(0.25, 0.35, 0.0))
	var slope_n := Vector3(0.0, 2.2, top).normalized()
	s.quad([Vector3(-hw, top, -1.6), Vector3(hw, top, -1.6), Vector3(hw, 0.0, 0.6), Vector3(-hw, 0.0, 0.6)], slope_n,
		[Vector2(0, 0), Vector2(w, 0), Vector2(w, 3.6), Vector2(0, 3.6)], Color(0.25, 0.42, 0.0))
	# Brocken auf der Böschung (nach vorn kleiner und flacher)
	for i in 26:
		var z := rng.randf_range(-1.5, 0.5)
		var ground := lerpf(top, 0.0, (z + 1.6) / 2.2)
		var size := Vector3(rng.randf_range(0.3, 0.95), rng.randf_range(0.2, 0.6), rng.randf_range(0.3, 0.8))
		size *= lerpf(1.1, 0.6, (z + 1.5) / 2.0)
		var x := rng.randf_range(-hw + size.x * 0.4, hw - size.x * 0.4)
		var center := Vector3(x, maxf(ground - size.y * 0.15, size.y * 0.4), z)
		var basis := Basis.from_euler(Vector3(rng.randf_range(-0.4, 0.4), rng.randf_range(-PI, PI), rng.randf_range(-0.4, 0.4)))
		var tone := Color(0.25, rng.randf_range(0.2, 1.0), 0.0)
		_box(s, Transform3D(basis, center), size, tone)
	# Bewehrungseisen, schräg herausstehend
	for i in 7:
		var base := Vector3(rng.randf_range(-hw + 0.3, hw - 0.3), rng.randf_range(0.6, top - 0.4), rng.randf_range(-1.2, -0.2))
		var dir := Vector3(rng.randf_range(-0.6, 0.6), rng.randf_range(-0.2, 0.7), 1.0).normalized()
		var length := rng.randf_range(0.6, 1.4)
		var basis := Basis.looking_at(dir, Vector3.UP if absf(dir.y) < 0.95 else Vector3.RIGHT)
		_box(s, Transform3D(basis, base + dir * length * 0.5), Vector3(0.035, 0.035, length), Color(0.25, 0.3, 1.0))
	# Absperrung vor dem Fuß: zwei Pfosten, Warnbalken, oben eine rote Leuchtleiste
	var bar_z := 1.05
	for sx: float in [-1.0, 1.0]:
		_box(s, Transform3D(Basis.IDENTITY, Vector3(sx * (hw - 0.35), 0.5, bar_z)), Vector3(0.09, 1.0, 0.09), Color(0.7, 0, 0))
	_box(s, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.88, bar_z)), Vector3(w - 0.6, 0.16, 0.05), Color(0.7, 0, 0))
	_box(s, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.975, bar_z)), Vector3(w - 0.6, 0.03, 0.05), Color(0.7, 1.0, 0))
	var mesh := ArrayMesh.new()
	if s.add_to(mesh):
		mesh.surface_set_material(0, _liner_material(2))
	var mi := MeshInstance3D.new()
	mi.name = "Rubble"
	mi.mesh = mesh
	_dress(mi, Vector4(Config.FLOOR_HEIGHT + Levels.BASEMENT_EXTRA, Config.RAIL_HEIGHT, 0.0, float(THEME_TUNNEL)),
		RUBBLE_ACCENT)
	node.add_child(mi)
	return node


## SCHNITTFLÄCHE QUER durch eine Röhre am Ende eines Schnittfensters (underground_view: ein langer Tunnel wird nur in einem
## 30-m-Fenster um die Figur aufgeschnitten; ohne diese Fläche liefe der Blick am Fensterende ohne Kante unter die Straße).
## Lokal: Ursprung = Röhrenmitte auf Fußbodenhöhe, x quer (± halbe lichte Breite + TUNNEL_WALL), y hoch, Fläche in z = 0,
## beidseitig (Liner mode 2). Gezeigt wird, was ein echter Schnitt zeigte: die Erde/Straßenplatte ÜBER dem Raum (ab der
## Raumhöhe wie im Liner-Shader bis zur Straße) mit heller Deckenkante unten und greller Schnittkante oben, die beiden
## Wandstärken bis zum Boden und die Bodenplatte – die Röhre selbst bleibt offen, man sieht in sie hinein.
## width = lichte Breite, height = Fußboden bis Bodenoberkante. Untergrund-Ebene, kein Schatten, keine GI.
static func window_cap(width: float, height: float, accent: Color) -> MeshInstance3D:
	var w2 := maxf(width, 1.2) / 2.0
	var out2 := w2 + TUNNEL_WALL
	var h := maxf(height, 1.0)
	var room := minf(WINDOW_ROOM, h - WINDOW_TOP_BAND)
	var s := _Surf.new()
	var earth := Color(0, 0, 0)
	var rim := 0.06
	# Erde/Platte über dem Raum (bis unter die Schnittkante – keine Fläche liegt auf einer anderen, beide Seiten gleich)
	if h - rim > room + 0.01:
		s.quad([Vector3(-out2, room, 0), Vector3(out2, room, 0), Vector3(out2, h - rim, 0), Vector3(-out2, h - rim, 0)],
			Vector3.BACK, [Vector2(-out2, room), Vector2(out2, room), Vector2(out2, h - rim), Vector2(-out2, h - rim)], earth)
	# Wandstärken und Bodenplatte
	for side: float in [-1.0, 1.0]:
		var a := side * w2
		var b := side * out2
		s.quad([Vector3(minf(a, b), -SLAB, 0), Vector3(maxf(a, b), -SLAB, 0), Vector3(maxf(a, b), room, 0),
			Vector3(minf(a, b), room, 0)], Vector3.BACK,
			[Vector2(minf(a, b), -SLAB), Vector2(maxf(a, b), -SLAB), Vector2(maxf(a, b), room), Vector2(minf(a, b), room)], earth)
	s.quad([Vector3(-w2, -SLAB, 0), Vector3(w2, -SLAB, 0), Vector3(w2, 0.0, 0), Vector3(-w2, 0.0, 0)], Vector3.BACK,
		[Vector2(-w2, -SLAB), Vector2(w2, -SLAB), Vector2(w2, 0.0), Vector2(-w2, 0.0)], earth)
	# Deckenkante: helle Kappe, Leuchtlinie zur Raumseite (unten, uv.y = 0); Schnittkante oben: Leuchtleiste
	var cap_h := 0.07
	s.quad([Vector3(-w2, room - cap_h, 0), Vector3(w2, room - cap_h, 0), Vector3(w2, room, 0), Vector3(-w2, room, 0)],
		Vector3.BACK, [Vector2(-w2, 0.0), Vector2(w2, 0.0), Vector2(w2, cap_h), Vector2(-w2, cap_h)], Color(0.5, 0, 0))
	s.quad([Vector3(-out2, h - rim, 0), Vector3(out2, h - rim, 0), Vector3(out2, h, 0), Vector3(-out2, h, 0)], Vector3.BACK,
		[Vector2(-out2, 0.0), Vector2(out2, 0.0), Vector2(out2, rim), Vector2(-out2, rim)], Color(0.7, 1.0, 0))
	var mesh := ArrayMesh.new()
	if s.add_to(mesh):
		mesh.surface_set_material(0, _liner_material(2))
	var mi := MeshInstance3D.new()
	mi.name = "WindowCap"
	mi.mesh = mesh
	_dress(mi, Vector4(h, Config.RAIL_HEIGHT, 0.0, float(THEME_TUNNEL)), accent)
	return mi


# ------------------------------------------------------------------------------------------------------------------
#  Tunnel: Hilfen
# ------------------------------------------------------------------------------------------------------------------

## Mittellinie aufbereiten: doppelte Punkte weg, gerade Stücke in Teile <= TUNNEL_PIECE, je Ecke Bogen "s", waagrechte
## Gehrung "m" (Länge 1/cos(halber Knick), höchstens 3) und je Stück die Normale nach rechts "r" (am letzten Punkt die
## des letzten Stücks), dazu "c0"/"c1" = Bogen von Anfang und Ende des geraden Abschnitts, zu dem das Stück gehört (Ecken
## für die Ecklinien: Tunnelenden und Knicke). {} bei weniger als zwei verschiedenen Punkten.
static func _tunnel_path(src: PackedVector3Array) -> Dictionary:
	var clean := PackedVector3Array()
	for p: Vector3 in src:
		if clean.is_empty():
			clean.append(p)
			continue
		var last := clean[clean.size() - 1]
		if Vector2(p.x - last.x, p.z - last.z).length() > 0.05:
			clean.append(p)
	if clean.size() < 2:
		return {}
	# Zwischenpunkte auf einer Geraden (Teilungspunkt, Planer-Stützpunkte) sind keine Knicke: weg, sonst stünden dort
	# Ecklinien. Die Fußbodenhöhe ist längs des Bogens linear (passages.gd), sie bleibt dabei gleich.
	var k_mid := 1
	while k_mid < clean.size() - 1:
		var u := Vector2(clean[k_mid].x - clean[k_mid - 1].x, clean[k_mid].z - clean[k_mid - 1].z).normalized()
		var v := Vector2(clean[k_mid + 1].x - clean[k_mid].x, clean[k_mid + 1].z - clean[k_mid].z).normalized()
		if absf(u.cross(v)) < 0.035 and u.dot(v) > 0.0:
			clean.remove_at(k_mid)
		else:
			k_mid += 1
	var pts := PackedVector3Array()
	var arcs := PackedFloat32Array()
	var miters := PackedVector3Array()
	var rights := PackedVector3Array()
	var c0 := PackedFloat32Array()
	var c1 := PackedFloat32Array()
	var acc := 0.0
	var prev_right := Vector3.ZERO
	for k in clean.size() - 1:
		var a := clean[k]
		var b := clean[k + 1]
		var d := Vector3(b.x - a.x, 0.0, b.z - a.z)
		var length := d.length()
		var dir := d / length
		var right := Vector3(-dir.z, 0.0, dir.x)
		var pieces := maxi(1, ceili(length / TUNNEL_PIECE))
		for j in pieces:
			var f := float(j) / float(pieces)
			pts.append(a.lerp(b, f))
			arcs.append(acc + length * f)
			miters.append(_miter(prev_right, right) if j == 0 and k > 0 else right)
			rights.append(right)
			c0.append(acc)
			c1.append(acc + length)
		prev_right = right
		acc += length
	pts.append(clean[clean.size() - 1])
	arcs.append(acc)
	miters.append(prev_right)
	rights.append(prev_right)
	c0.append(c0[c0.size() - 1])
	c1.append(acc)
	return {"pts": pts, "s": arcs, "m": miters, "r": rights, "c0": c0, "c1": c1}


## Gehrung zweier Normalen (Einheitslänge): Versatzrichtung, deren Länge die Wand im Knick auf Abstand hält.
static func _miter(r0: Vector3, r1: Vector3) -> Vector3:
	var denom := 1.0 + r0.dot(r1)
	if denom < 0.2:
		return r1   # fast umkehrender Knick: keine Gehrung
	var m := (r0 + r1) / denom
	return m.limit_length(3.0)


## Richtung längs zur Normalen nach rechts (Umkehrung von right = (-dir.z, 0, dir.x)).
static func _tangent(right: Vector3) -> Vector3:
	return Vector3(right.z, 0.0, -right.x)


## Vertexfarbe einer Tunnel-Ecke (underground_liner, Kopf): a = 0 markiert Tunnel, g = Wandseite, b = Höhe relativ.
static func _tunnel_color(side: float, h: float, nominal: float) -> Color:
	return Color(0.0, side, clampf((h - nominal) / 8.0 + 0.5, 0.0, 1.0), 0.0)


## Bogenstelle des Punkts der Mittellinie, der p (waagrecht) am nächsten liegt.
static func _arc_at(pts: PackedVector3Array, arcs: PackedFloat32Array, p: Vector3) -> float:
	var best := INF
	var best_s := 0.0
	var q := Vector2(p.x, p.z)
	for k in pts.size() - 1:
		var a := Vector2(pts[k].x, pts[k].z)
		var b := Vector2(pts[k + 1].x, pts[k + 1].z)
		var ab := b - a
		var f := clampf((q - a).dot(ab) / maxf(ab.length_squared(), 1e-6), 0.0, 1.0)
		var d := q.distance_squared_to(a + ab * f)
		if d < best:
			best = d
			best_s = lerpf(arcs[k], arcs[k + 1], f)
	return best_s


## Index des Stücks, auf dem die Bogenstelle s liegt.
static func _segment_at(arcs: PackedFloat32Array, s: float) -> int:
	for k in arcs.size() - 1:
		if s <= arcs[k + 1]:
			return k
	return arcs.size() - 2


## Punkt der Mittellinie an der Bogenstelle s.
static func _point_at(pts: PackedVector3Array, arcs: PackedFloat32Array, s: float) -> Vector3:
	var k := clampi(_segment_at(arcs, s), 0, pts.size() - 2)
	var span: float = arcs[k + 1] - arcs[k]
	var f := clampf((s - arcs[k]) / span, 0.0, 1.0) if span > 0.0 else 0.0
	return pts[k].lerp(pts[k + 1], f)


## Schott am Teilungspunkt: je Wand ein Pfostenstumpf bis Brüstungshöhe (Warnanstrich, oben eine Leuchtleiste) – den Rahmen
## in voller Höhe malt der Wand-Shader (tunnel_info.z), die Winkel-Schwelle der Boden-Shader.
static func _bulkhead(s: _Surf, pts: PackedVector3Array, arcs: PackedFloat32Array, rights: PackedVector3Array,
		s_split: float, w2: float, rail: float) -> void:
	var k := clampi(_segment_at(arcs, s_split), 0, pts.size() - 2)
	var q := _point_at(pts, arcs, s_split)
	var right := rights[k]
	var t := _tangent(right)
	var basis := Basis(right, Vector3.UP, -t)   # x = rechts, z = gegen die Laufrichtung (beliebig, symmetrisch)
	var hgt := rail + 0.06
	for side: float in [1.0, -1.0]:
		var center := q + right * side * (w2 - BULKHEAD_DEPTH / 2.0 + 0.02) + Vector3.UP * (hgt / 2.0)
		_box(s, Transform3D(basis, center), Vector3(BULKHEAD_DEPTH + 0.04, hgt, BULKHEAD_THICK), Color(0.7, 0, 0))
		_box(s, Transform3D(basis, center + Vector3.UP * (hgt / 2.0 + 0.015)),
			Vector3(BULKHEAD_DEPTH + 0.04, 0.03, BULKHEAD_THICK), Color(0.7, 1.0, 0))


## Kappe eines Tunnelendes: Außenfläche (Schnittband von außen, mode 1), Innenwand mit Türlücke (Tübbing-Stil, mode 0),
## verschlossene Tür und Krone über der Endstärke (mode 2). p = Endpunkt (Fassade), into = Richtung in den Tunnel.
## exit = Ausgang eines Kiosk-Tunnels: dazu eine leuchtende EXIT-Tafel über der Tür (Schrift dunkel auf Grün wie
## interior_kit) – die Farbe (grün) setzt der Aufrufer als Instanz-accent, Rahmen und Tafel leuchten darin.
static func _tunnel_cap(p: Vector3, into: Vector3, m: Vector3, w2: float, out2: float, h: float, nominal: float,
		rail: float, exit := false) -> MeshInstance3D:
	var lat := m   # Gehrung am Ende = Normale des Endstücks
	var down := Vector3.DOWN * SLAB
	var face := p - into * OUTER_GROW
	var wall := p + into * CAP_INSET
	var door_w := clampf(w2 * 2.0 - 0.8, 1.2, 2.4)
	var ph := minf(PORTAL_HEIGHT, h - 0.3)
	var s_out := _Surf.new()
	var s_in := _Surf.new()
	var s_cap := _Surf.new()
	# Außenfläche quer über die ganze Röhre (zeigt aus dem Tunnel hinaus)
	s_out.quad([face - lat * out2 + down, face + lat * out2 + down, face + lat * out2 + Vector3.UP * h,
		face - lat * out2 + Vector3.UP * h], -into,
		[Vector2(-out2, -SLAB), Vector2(out2, -SLAB), Vector2(out2, h), Vector2(-out2, h)], Color(0, 0, 0))
	# Innenwand mit Türlücke (zeigt in den Tunnel); UV.x weit weg vom Bogen (kein Schott, keine Leuchte), UV2 = Ecken
	var col := _tunnel_color(0.0, h, nominal)
	var off := 1000.0
	var pieces := [Vector2(-w2, -door_w / 2.0), Vector2(door_w / 2.0, w2)]
	for seg: Vector2 in pieces:
		s_in.quad_c([wall + lat * seg.x, wall + lat * seg.y, wall + lat * seg.y + Vector3.UP * h, wall + lat * seg.x + Vector3.UP * h],
			into, [Vector2(off + seg.x, 0.0), Vector2(off + seg.y, 0.0), Vector2(off + seg.y, h), Vector2(off + seg.x, h)],
			[col, col, col, col], [Vector2(seg.x + w2, w2 - seg.x), Vector2(seg.y + w2, w2 - seg.y),
			Vector2(seg.y + w2, w2 - seg.y), Vector2(seg.x + w2, w2 - seg.x)])
	var g0 := -door_w / 2.0
	var g1 := door_w / 2.0
	s_in.quad_c([wall + lat * g0 + Vector3.UP * ph, wall + lat * g1 + Vector3.UP * ph, wall + lat * g1 + Vector3.UP * h,
		wall + lat * g0 + Vector3.UP * h], into,
		[Vector2(off + g0, ph), Vector2(off + g1, ph), Vector2(off + g1, h), Vector2(off + g0, h)], [col, col, col, col],
		[Vector2(g0 + w2, w2 - g0), Vector2(g1 + w2, w2 - g1), Vector2(g1 + w2, w2 - g1), Vector2(g0 + w2, w2 - g0)])
	# verschlossene Tür in der Lücke
	s_cap.quad([wall + lat * g0, wall + lat * g1, wall + lat * g1 + Vector3.UP * ph, wall + lat * g0 + Vector3.UP * ph], into,
		[Vector2(0, 0), Vector2(door_w, 0), Vector2(door_w, ph), Vector2(0, ph)],
		Color(1.0, clampf(door_w / 8.0, 0.0, 1.0), clampf(ph / 8.0, 0.0, 1.0)))
	# Krone über der Endstärke auf Brüstungshöhe
	var y := Vector3.UP * rail
	s_cap.quad([face - lat * out2 + y, face + lat * out2 + y, wall + lat * out2 + y, wall - lat * out2 + y], Vector3.UP,
		[Vector2(-out2, OUTER_GROW + CAP_INSET), Vector2(out2, OUTER_GROW + CAP_INSET), Vector2(out2, 0.0),
		Vector2(-out2, 0.0)], Color(0.5, 0, 0))
	var plate_at := wall + into * 0.05 + Vector3.UP * minf(ph + 0.3, h - 0.25)
	if exit:
		# EXIT-Tafel über der Tür (Rahmen-Art g = 1: Leuchtleiste in der Akzentfarbe = grün) und zwei Pfeilwinkel daneben
		var plate_basis := Basis(lat, Vector3.UP, into)
		_box(s_cap, Transform3D(plate_basis, plate_at), Vector3(1.0, 0.32, 0.06), Color(0.7, 1.0, 0))
		for sx: float in [-1.0, 1.0]:
			_box(s_cap, Transform3D(plate_basis, plate_at + lat * sx * 0.75), Vector3(0.18, 0.18, 0.04), Color(0.7, 1.0, 0))
	var mesh := ArrayMesh.new()
	for pair: Array in [[s_in, 0], [s_out, 1], [s_cap, 2]]:
		var surf: _Surf = pair[0]
		if surf.add_to(mesh):
			mesh.surface_set_material(mesh.get_surface_count() - 1, _liner_material(int(pair[1])))
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	if exit:
		var label := Label3D.new()
		label.name = "ExitText"
		label.text = "EXIT"
		label.font_size = 56
		label.pixel_size = 0.0055
		label.outline_size = 0
		label.modulate = Color(0.03, 0.1, 0.05)
		label.shaded = false
		label.double_sided = false
		label.layers = underground_layers()
		label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		label.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		label.set_meta("keep_visible", true)
		# Leseseite in den Tunnel (lokal +z = into), Textrichtung waagrecht
		label.transform = Transform3D(Basis(Vector3.UP.cross(into).normalized(), Vector3.UP, into), plate_at + into * 0.035)
		mi.add_child(label)
	return mi


## Quader (Transform xf, Kantenlängen size) als 6 Flächen in s; UV je Fläche in Metern.
static func _box(s: _Surf, xf: Transform3D, size: Vector3, col: Color) -> void:
	var h := size / 2.0
	var b := xf.basis
	for axis in 3:
		for sign_v: float in [1.0, -1.0]:
			var n := Vector3.ZERO
			n[axis] = sign_v
			var u := Vector3.ZERO
			var v := Vector3.ZERO
			u[(axis + 1) % 3] = 1.0
			v[(axis + 2) % 3] = 1.0
			var c := n * h[axis]
			var hu: float = h[(axis + 1) % 3]
			var hv: float = h[(axis + 2) % 3]
			var corners := [c - u * hu - v * hv, c + u * hu - v * hv, c + u * hu + v * hv, c - u * hu + v * hv]
			var world: Array = []
			for corner: Vector3 in corners:
				world.append(xf * corner)
			s.quad(world, (b * n).normalized(), [Vector2(0, 0), Vector2(hu * 2.0, 0), Vector2(hu * 2.0, hv * 2.0),
				Vector2(0, hv * 2.0)], col)


## Kiosk eines Kellereingangs: kind "cellar" (am Haus) | "plaza" (auf einem Platz, per Tunnel; "metro" gilt auch),
## sign_text = wird ignoriert (keine Benamungen, Nutzer 2026-10-20), accent = Leuchtfarbe.
## Rückgabe {"node": Node3D "Kiosk", "size": Vector3, "door": Vector3, "door_width": float, "kind": String}:
##   node   lokal: Ursprung = Mitte der Grundfläche auf dem Boden, Tür an der +z-Stirn, x quer. Der Aufrufer setzt Lage und
##          Drehung (Kellerkiosk: x quer zur Fassade, z längs) und hängt ihn unter "Underground" – KEINE Kollision dabei.
##   size   x = Breite (quer), y = Höhe bis Dachoberkante (ohne Schild), z = Länge – die Grundfläche für Ausstanz-Hindernis
##          und Körper (passages.gd)
##   door   Türpunkt lokal (KIOSK_DOOR_REACH vor der Türebene auf dem Boden): dorthin läuft die Figur, bevor sie die Treppe
##          nimmt – zugleich der ERSTE Punkt von "stair"
##   stair  (Etappe 3b) PackedVector3Array, lokal: Weg von "door" durch den Kiosk die echten Stufen hinunter bis aufs untere
##          Podest am Ausgang (y = Fuß der Figur: 0 vor der Tür, KIOSK_SHAFT_Y im Kiosk, -depth unten). Der letzte Punkt liegt
##          auf dem Podest vor dem Ausgang ("bottom"); den Schritt durch den Ausgang (Kellerwand bzw. Tunnelende) hängt der
##          Aufrufer an (passages: mouth, spot). Hinauf = umgekehrt.
##   shaft  AABB lokal: Außenflächen der Schachthülle = die Schnittbox (x/z), y von -depth (Fußboden unten) bis 0 (Boden)
##   bottom letzter Punkt von "stair"; exit = Mitte des Ausgangs auf der Innenfläche der Schachtwand (Fußboden)
## depth = Fußboden unten (B1 bzw. Tunnelende) unter dem Kiosk-Ursprung (m, > 0). exit_local = Ausgang lokal (Kellerkiosk: die
## Tür in der Kellerwand – ihr Vorzeichen in x wählt die Hausseite, z ihre Lage längs; Platzkiosk: das Tunnelende, der Tunnel
## läuft von dort nach +z); INF = Vorgabe (Keller: Haus auf +x, Ausgang bei z = 0; Platz: Tunnelende in der Mitte). Weiß der
## Aufrufer den Ausgang erst später, plant kiosk_set_stair die Treppe am fertigen Kiosk neu (die Optik entsteht ohnehin erst
## beim ersten Öffnen).
## Kinder: "Body" (kiosk.gdshader, eine Oberfläche inkl. Schachtfläche), "Glass" (Holo-Glas, additiv), "Sign" (Label3D,
## dreht sich zur Kamera). Sichtweite DETAIL_RANGE_MEDIUM, kein Schatten, keine GI, kein Light3D. Kosten: ~3 Draw Calls.
static func kiosk(_materials, kind: String, sign_text: String, accent: Color, depth := STAIR_DEPTH,
		exit_local := Vector3.INF) -> Dictionary:
	var k := kind.strip_edges().to_lower()
	var plaza := k == KIOSK_PLAZA or k == "metro"
	var size := PLAZA_KIOSK_SIZE if plaza else CELLAR_KIOSK_SIZE
	var node := Node3D.new()
	node.name = "Kiosk"
	var body = SkybridgeKit._Parts.new()
	var glass = SkybridgeKit._Parts.new()
	var stair := PLAZA_STAIR if plaza else CELLAR_STAIR
	var shaft := _kiosk_shell(body, glass, size, stair / 2.0, accent, plaza)
	if _kiosk_material == null:
		_kiosk_material = ShaderMaterial.new()
		_kiosk_material.shader = KIOSK_SHADER
		_kiosk_material.set_shader_parameter("line_glow", Config.UNDERGROUND_LINE_GLOW)   # gemalte Treppe wie die echte
		_kiosk_material.set_shader_parameter("grime_amount", Config.UNDERGROUND_GRIME)   # Verfall (2026-11-30)
		_kiosk_glass = ShaderMaterial.new()
		_kiosk_glass.shader = KIOSK_GLASS_SHADER
	var mi := MeshInstance3D.new()
	mi.name = "Body"
	mi.mesh = body.to_mesh(_kiosk_material)
	mi.set_instance_shader_parameter("accent", accent)
	mi.set_instance_shader_parameter("power", 1.0)
	mi.set_instance_shader_parameter("shaft", shaft)
	_kiosk_detail(mi)
	node.add_child(mi)
	var gi := MeshInstance3D.new()
	gi.name = "Glass"
	gi.mesh = glass.to_mesh(null)
	gi.material_override = _kiosk_glass
	gi.set_instance_shader_parameter("accent", accent)
	gi.set_instance_shader_parameter("power", 1.0)
	_kiosk_detail(gi)
	node.add_child(gi)
	_kiosk_wire_source(node, size, stair / 2.0, plaza)   # Linienvorlagen für die Strichzeichnung als Sichtblocker
	# KEINE Leuchtschrift (Nutzer 2026-10-20: keine Benamungen wie „METRO“) – der leuchtende Schildkasten bleibt ohne Text.
	node.set_meta("kiosk", {"kind": KIOSK_PLAZA if plaza else KIOSK_CELLAR, "accent": accent, "sign": ""})
	var plan := kiosk_stair_plan(k, depth, exit_local)
	node.set_meta("stair_plan", plan)
	return {"node": node, "size": size, "door": Vector3(0.0, 0.0, size.z / 2.0 + KIOSK_DOOR_REACH),
		"door_width": stair, "kind": KIOSK_PLAZA if plaza else KIOSK_CELLAR, "stair": plan["stair"], "shaft": plan["shaft"],
		"bottom": plan["bottom"], "exit": plan["exit"]}


## Toten Kiosk zeigen (sein Haus ist eingestürzt – passages.gd meldet ENTRANCE BLOCKED) bzw. wieder beleben: Strom der
## Leuchtteile aus (Instanz-Uniform power in kiosk.gdshader und im Glas), dafür Sperrbretter vor der Tür und ein rotes
## Warnlicht (nur am toten Kiosk gezeichnet), Schrift dunkel ohne Rand. Ein toter Kiosk schließt seine Treppe sofort.
## Mehrfach aufrufen ist harmlos.
static func kiosk_set_dead(node: Node, dead: bool) -> void:
	if node == null or not is_instance_valid(node):
		return
	node.set_meta("dead", dead)
	if dead and node.has_meta("kiosk"):
		kiosk_set_open(node, 0.0, 0.0)
	_kiosk_apply(node)


# ------------------------------------------------------------------------------------------------------------------
#  Kiosk: echte Treppe (Etappe 3b, siehe Kopf)
# ------------------------------------------------------------------------------------------------------------------

## Plan der Podesttreppe unter einem Kiosk (lokal wie kiosk), reine Rechnung ohne Knoten. kind/depth/exit_local wie kiosk.
## Rückgabe: "stair" (Weg), "shaft" (AABB), "bottom", "exit", dazu alles, was _kiosk_stair_node zum Bauen braucht:
## "plaza", "depth", "y_top", "ihw" (innere halbe Breite), "side_q" (+1/-1: Seite des unteren Laufs = Ausgangsseite),
## "z_head" (oberste Kante des oberen Laufs), "z_m" (Fuß des oberen = Kopf des unteren Laufs), "z_q" (Fuß des unteren),
## "z_lo"/"z_hi" (Innenflächen hinten/vorn), "n_p"/"n_q" (Steigungen je Lauf), "rise", "y_mid", "exit_n" (Normale der Wand
## mit dem Ausgang, lokal), "exit_w", "sw" (halbe Breite der Kiosköffnung), "z_open" (Türseite der Kiosköffnung).
## Stufen: Auftritt STAIR_RUN, Steigung = Höhe / Stufenzahl (<= STAIR_RISE_MAX). Die Stufen teilen sich so auf die Läufe auf,
## dass das untere Podest mittig vor dem Ausgang liegt (Keller) bzw. direkt vor der Endwand (Platz).
static func kiosk_stair_plan(kind: String, depth := STAIR_DEPTH, exit_local := Vector3.INF) -> Dictionary:
	var k := kind.strip_edges().to_lower()
	var plaza := k == KIOSK_PLAZA or k == "metro"
	var size := PLAZA_KIOSK_SIZE if plaza else CELLAR_KIOSK_SIZE
	var hl := size.z / 2.0
	var d := clampf(depth, 1.2, 9.0)
	var flight := PLAZA_FLIGHT if plaza else CELLAR_FLIGHT
	var ihw := flight + STAIR_SPINE / 2.0
	var lane := STAIR_SPINE / 2.0 + flight / 2.0
	var y_top := KIOSK_SHAFT_Y
	var land_mid := 1.1 if plaza else STAIR_MID_LANDING
	var landing := 0.85 if plaza else 0.65   # Absatz vor der gemalten Treppe (wie _kiosk_shell)
	var z_open := hl - landing
	var has_exit := exit_local.is_finite()
	var side_q := 1.0
	if has_exit and absf(exit_local.x) > 0.05:
		side_q = signf(exit_local.x)
	var z_e := 0.0
	var z_head := z_open
	var z_hi := hl - 0.05
	var z_q_goal := 0.0
	var exit_n := Vector3(side_q, 0.0, 0.0)
	var exit_w := CELLAR_EXIT_WIDTH
	var x_e := 0.0
	if plaza:
		z_e = clampf(exit_local.z if has_exit else 0.0, -hl + 1.0, z_open)
		x_e = clampf(exit_local.x if has_exit else 0.0, -ihw + 0.5, ihw - 0.5)
		z_hi = z_e - STAIR_END_GAP - TUNNEL_WALL
		z_head = z_hi
		z_q_goal = z_hi - PLAZA_BOTTOM
		exit_n = Vector3.BACK
		exit_w = minf(PLAZA_EXIT_WIDTH, ihw * 2.0 - 0.2)
	else:
		z_e = clampf(exit_local.z if has_exit else 0.0, -hl + CELLAR_BOTTOM / 2.0, hl - CELLAR_BOTTOM / 2.0)
		z_q_goal = z_e - CELLAR_BOTTOM / 2.0
	var drop := d + y_top
	var n := ceili(drop / STAIR_RISE_MAX - 0.001)
	var diff := maxi(roundi((z_head - z_q_goal) / STAIR_RUN), 0)
	diff = mini(diff, n - 4)
	if (n + diff) % 2 == 1:
		n += 1
	var n_p := (n + diff) >> 1   # n + diff ist gerade
	var n_q := n - n_p
	if n_q < 2:
		n_q = 2
		n_p = n - 2
	var rise := drop / float(n)
	var z_m := z_head - STAIR_RUN * float(n_p - 1)
	var z_q := z_m + STAIR_RUN * float(n_q - 1)
	var y_mid := y_top - rise * float(n_p)
	var z_lo := z_m - land_mid
	var x_p := -side_q * lane
	var x_q := side_q * lane
	# Weg hinunter: vor der Tür -> Schwelle -> Kopf des oberen Laufs -> Fuß -> Wende auf dem Zwischenpodest -> Kopf des unteren
	# Laufs -> Fuß -> unteres Podest vor dem Ausgang
	var pts := PackedVector3Array()
	pts.append(Vector3(0.0, 0.0, hl + KIOSK_DOOR_REACH))
	pts.append(Vector3(0.0, y_top, hl - 0.15))
	if plaza and z_open - z_head > 0.6:
		pts.append(Vector3(x_p * 0.5, y_top, (z_open + z_head) / 2.0))   # über den Boden des Kiosks bis zur Treppe
	pts.append(Vector3(x_p, y_top, z_head + 0.08))
	pts.append(Vector3(x_p, y_mid, z_m - STAIR_RUN * 0.5))
	var z_turn := z_m - land_mid * 0.55
	pts.append(Vector3(x_p * 0.5, y_mid, z_turn))
	pts.append(Vector3(x_q * 0.5, y_mid, z_turn))
	pts.append(Vector3(x_q, y_mid, z_m - 0.05))
	var foot := Vector3(x_q, -d, z_q + STAIR_RUN * 0.5)
	pts.append(foot)
	var bottom := foot
	if plaza:
		bottom = Vector3(lerpf(x_q, x_e, 0.6), -d, z_hi - 0.3)
	else:
		bottom = Vector3(x_q, -d, clampf(z_e, foot.z + 0.05, z_q + CELLAR_BOTTOM - 0.15))
	if bottom.distance_to(foot) > 0.05:
		pts.append(bottom)
	var exit := Vector3(x_e, -d, z_hi) if plaza else Vector3(side_q * ihw, -d, z_e)
	var out := TUNNEL_WALL
	var shaft := AABB(Vector3(-ihw - out, -d, z_lo - out), Vector3((ihw + out) * 2.0, d, z_hi - z_lo + out * 2.0))
	return {
		"plaza": plaza, "depth": d, "y_top": y_top, "ihw": ihw, "side_q": side_q, "z_head": z_head, "z_m": z_m, "z_q": z_q,
		"z_lo": z_lo, "z_hi": z_hi, "n_p": n_p, "n_q": n_q, "rise": rise, "y_mid": y_mid, "exit_n": exit_n, "exit_w": exit_w,
		"sw": (PLAZA_STAIR if plaza else CELLAR_STAIR) / 2.0, "z_open": z_open,
		"stair": pts, "shaft": shaft, "bottom": bottom, "exit": exit,
	}


## Treppe eines fertigen Kiosks neu planen (der Aufrufer kennt den Ausgang erst nach kiosk(), z. B. passages._cellar_exit):
## exit_local / depth wie kiosk. Eine schon gebaute Treppe wird ersetzt. Rückgabe wie kiosk_stair_plan ({} ohne Kiosk).
static func kiosk_set_stair(node: Node, depth: float, exit_local := Vector3.INF) -> Dictionary:
	if node == null or not is_instance_valid(node) or not node.has_meta("kiosk"):
		return {}
	var info: Variant = node.get_meta("kiosk")
	var kind := String((info as Dictionary).get("kind", KIOSK_CELLAR)) if info is Dictionary else KIOSK_CELLAR
	var plan := kiosk_stair_plan(kind, depth, exit_local)
	node.set_meta("stair_plan", plan)
	var old := _stair_node_of(node)
	if old != null:
		var was_visible := old.visible
		node.remove_meta("stair_node")
		if old.get_parent() != null:
			old.get_parent().remove_child(old)
		old.queue_free()
		if was_visible:
			kiosk_ensure_stair(node)
			var fresh := _stair_node_of(node)
			if fresh != null:
				fresh.visible = true
	return plan


## Treppenschacht eines Kiosks bauen, falls noch nicht geschehen (sonst nichts). Der Knoten "KioskStair" hängt NEBEN dem
## Kioskkörper (Eltern des obersten CollisionObject3D über dem Kiosk, also "Underground") mit der Weltlage des Kiosks – nicht
## darunter (Sichtblocker, Kopf) –, und wird mit dem Kiosk freigegeben. Ohne Körper/außerhalb des Baums: als Kind des Kiosks.
## Unsichtbar gebaut; kiosk_set_open zeigt ihn. true = steht.
static func kiosk_ensure_stair(node: Node) -> bool:
	if node == null or not is_instance_valid(node) or not (node is Node3D) or not node.has_meta("stair_plan"):
		return false
	if _stair_node_of(node) != null:
		return true
	var plan_v: Variant = node.get_meta("stair_plan")
	if not (plan_v is Dictionary):
		return false
	var accent := DEFAULT_ACCENT
	var info: Variant = node.get_meta("kiosk") if node.has_meta("kiosk") else {}
	if info is Dictionary and (info as Dictionary).get("accent") is Color:
		accent = (info as Dictionary)["accent"]
	var stair := _kiosk_stair_node(plan_v as Dictionary, accent)
	stair.visible = false
	var kiosk_node := node as Node3D
	var host: Node = kiosk_node
	var parent := kiosk_node.get_parent()
	while parent is CollisionObject3D:
		host = parent
		parent = parent.get_parent()
	if kiosk_node.is_inside_tree() and host != kiosk_node and parent is Node3D:
		(parent as Node3D).add_child(stair)
		stair.global_transform = kiosk_node.global_transform
		var ref: WeakRef = weakref(stair)
		var gone := func() -> void:
			var s: Variant = ref.get_ref()
			if s != null and is_instance_valid(s):
				(s as Node).queue_free()
		kiosk_node.tree_exiting.connect(gone, CONNECT_ONE_SHOT)
	else:
		kiosk_node.add_child(stair)
	node.set_meta("stair_node", stair)
	return true


## Kiosk öffnen (amount 1: jemand geht die Treppe) bzw. schließen (0), weich über fade Sekunden: Treppenschacht zeigen (bei
## Bedarf erst bauen), gemalte Treppe der Schachtfläche weg, Dach/Schild/Pfostenköpfe/Bordrahmen gerastert ausblenden,
## Glas und Leuchtschrift zurücknehmen. Bei 0 verschwindet der Schacht wieder. Ein toter Kiosk bleibt zu. Mehrfach aufrufen
## mit demselben Wert ist harmlos (passages.gd und underground_view dürfen beide).
static func kiosk_set_open(node: Node, amount: float, fade := OPEN_FADE_TIME) -> void:
	if node == null or not is_instance_valid(node) or not node.has_meta("kiosk"):
		return
	var want := clampf(amount, 0.0, 1.0)
	if bool(node.get_meta("dead", false)):
		want = 0.0
	if want > 0.0 and kiosk_ensure_stair(node):
		var stair := _stair_node_of(node)
		if stair != null:
			stair.visible = true
	if node.has_meta("open_goal") and is_equal_approx(float(node.get_meta("open_goal", 0.0)), want):
		return
	node.set_meta("open_goal", want)
	if node.has_meta("open_tween"):
		var old: Variant = node.get_meta("open_tween")
		if old is Tween and (old as Tween).is_valid():
			(old as Tween).kill()
		node.remove_meta("open_tween")
	var now := float(node.get_meta("open_now", 0.0))
	if fade <= 0.0 or absf(want - now) < 0.001 or not node.is_inside_tree():
		_kiosk_open_step(node, want)
		return
	var tween := node.create_tween()
	tween.tween_method(func(v: float) -> void: _kiosk_open_step(node, v), now, want, fade * absf(want - now))
	node.set_meta("open_tween", tween)


## Raum der Kiosktreppe für passages.stair_spaces() (Schema von building_interiors.underground_spaces, kind "stair"):
## {"key", "kind": "stair", "center" (Welt, Mitte der Schnittbox), "half" (Vector3: HALBE AUSSENMASSE der Hülle – underground_view
## nimmt sie unverändert als Box, ohne OUTER_GROW), "yaw", "floor_y" (Fußboden unten), "top_y" (Boden am Kiosk), "focus",
## "focus_point", "accent", "kiosk" (dieser Knoten – underground_view öffnet/schließt ihn mit dem Schnitt)}. node muss im Baum
## stehen (Weltlage); {} sonst.
static func kiosk_stair_space(node: Node3D, key := "", focus := 2, focus_point := Vector3.INF) -> Dictionary:
	if node == null or not is_instance_valid(node) or not node.is_inside_tree() or not node.has_meta("stair_plan"):
		return {}
	var plan: Dictionary = node.get_meta("stair_plan")
	var shaft: AABB = plan["shaft"]
	var xf := node.global_transform
	var center := xf * shaft.get_center()
	var bx := xf.basis.x
	var yaw := atan2(-bx.z, bx.x)   # Basis(UP, yaw) * X = (cos yaw, 0, -sin yaw)
	var floor_y := xf.origin.y + shaft.position.y
	var top_y := xf.origin.y + shaft.end.y
	var accent := DEFAULT_ACCENT
	var info: Variant = node.get_meta("kiosk") if node.has_meta("kiosk") else {}
	if info is Dictionary and (info as Dictionary).get("accent") is Color:
		accent = (info as Dictionary)["accent"]
	return {
		"key": key if key != "" else "stair:%d" % node.get_instance_id(),
		"kind": "stair",
		"center": center,
		"half": Vector3(shaft.size.x / 2.0, (top_y - floor_y) / 2.0, shaft.size.z / 2.0),
		"yaw": yaw,
		"floor_y": floor_y,
		"top_y": top_y,
		"focus": focus,
		"focus_point": focus_point if focus_point.is_finite() else center,
		"accent": accent,
		"kiosk": node,
	}


## Portal-Tür öffnen/schließen: cap = eine Portal-Kappe ("PortalCap_<i>" eines Kellers aus basement_liner oder eines Tunnels aus
## tunnel_liner, auch der grüne EXIT). Offen verwirft der Liner-Shader das Türblatt und – bei der Tunnelkappe – deren
## Außenfläche (tunnel_info.w = 1): Die Figur geht durch eine offene Tür statt durch ein Blatt. Für den Treppengang am
## Kiosk-Ausgang (passages.gd), danach wieder schließen.
static func set_door_open(cap: Node, open: bool) -> void:
	if cap == null or not is_instance_valid(cap) or not (cap is GeometryInstance3D):
		return
	var gi := cap as GeometryInstance3D
	var cur: Variant = gi.get_instance_shader_parameter("tunnel_info")
	var v: Vector4 = cur if cur is Vector4 else Vector4.ZERO
	v.w = 1.0 if open else 0.0
	gi.set_instance_shader_parameter("tunnel_info", v)


## Gebauter Treppenschacht eines Kiosks oder null.
static func _stair_node_of(node: Node) -> Node3D:
	if node == null or not node.has_meta("stair_node"):
		return null
	var s: Variant = node.get_meta("stair_node")
	if is_instance_valid(s) and s is Node3D:
		return s as Node3D
	return null


## Ein Schritt der Öffnen-Blende (Tween oder sofort): Stand merken, Kioskteile nachziehen, bei 0 den Schacht verbergen.
static func _kiosk_open_step(node: Node, v: float) -> void:
	if node == null or not is_instance_valid(node):
		return
	node.set_meta("open_now", v)
	_kiosk_apply(node)
	if v <= 0.0:
		var stair := _stair_node_of(node)
		if stair != null:
			stair.visible = false


## Instanz-Uniforms und Schrift eines Kiosks aus seinem Zustand (meta "dead", "open_now"): Strom (tot = 0), Öffnen (Körper:
## "open"; Glas und Schrift zurückgenommen). Kein Material wird verändert.
static func _kiosk_apply(node: Node) -> void:
	var dead := bool(node.get_meta("dead", false))
	var open := float(node.get_meta("open_now", 0.0))
	var p := 0.0 if dead else 1.0
	for child in node.get_children():
		if child is Label3D:
			var label := child as Label3D
			var lit: Variant = label.get_meta("lit_modulate", label.modulate)
			var base: Color = Color(0.07, 0.07, 0.085) if dead else (lit as Color if lit is Color else label.modulate)
			base.a *= 1.0 - OPEN_LABEL_FADE * open
			label.modulate = base
			label.outline_size = 0 if dead else int(label.get_meta("lit_outline", 8))
		elif child is MeshInstance3D:
			var mi := child as MeshInstance3D
			if mi.name == "Glass":
				mi.set_instance_shader_parameter("power", p * (1.0 - OPEN_GLASS_FADE * open))
			else:
				mi.set_instance_shader_parameter("power", p)
				if mi.name == "Body":
					mi.set_instance_shader_parameter("open", open)


## Optik des Treppenschachts (lokal im Kiosk) aus dem Plan: "Shaft" (basement_liner ohne Kappen, Ausgang als Lücke) und
## "Steps" (eine Oberfläche, Liner mode 2): Boden unten, zwei Läufe, Zwischenpodest, Mittelwange mit Neon-Krone, Wandhandläufe,
## Leuchtrahmen um den Ausgang, beim Platzkiosk die Bodenplatte des Kiosks bis zur Treppe. Untergrund-Ebene, kein Schatten,
## keine GI, keep_visible. Kosten: 4 Draw Calls, nur solange offen; Bau ~1 ms.
static func _kiosk_stair_node(plan: Dictionary, accent: Color) -> Node3D:
	var root := Node3D.new()
	root.name = "KioskStair"
	var d := float(plan["depth"])
	var ihw := float(plan["ihw"])
	var side_q := float(plan["side_q"])
	var z_lo := float(plan["z_lo"])
	var z_hi := float(plan["z_hi"])
	var z_head := float(plan["z_head"])
	var z_m := float(plan["z_m"])
	var z_q := float(plan["z_q"])
	var y_top := float(plan["y_top"])
	var y_mid := float(plan["y_mid"])
	var rise := float(plan["rise"])
	var n_p := int(plan["n_p"])
	var n_q := int(plan["n_q"])
	var plaza := bool(plan["plaza"])
	var exit: Vector3 = plan["exit"]
	var exit_n: Vector3 = plan["exit_n"]
	var zc := (z_lo + z_hi) / 2.0
	# Hülle: Innenflächen auf ±ihw bzw. z_lo/z_hi, Lücke für den Ausgang (offset entlang der Tangente (-n.z, 0, n.x))
	var tangent := Vector3(-exit_n.z, 0.0, exit_n.x)
	var offset := Vector3(exit.x, 0.0, exit.z - zc).dot(tangent)
	var exit_w := float(plan["exit_w"])
	var portals := [{"normal": exit_n, "offset": offset, "width": exit_w}]
	var size := Vector3((ihw + INNER_INSET) * 2.0, 0.0, z_hi - z_lo + INNER_INSET * 2.0)
	var shell := basement_liner(null, size, d, portals, THEME_BUNKER, accent, false)
	shell.name = "Shaft"
	shell.position = Vector3(0.0, -d, zc)
	root.add_child(shell)

	var s := _Surf.new()
	var tread := Color(STEP_KIND, 0.0, 0.0)
	var riser := Color(STEP_KIND, 0.5, 0.0)
	var side := Color(STEP_KIND, 1.0, 0.0)
	var glow := Color(0.7, 1.0, 0.0)
	var sp := STAIR_SPINE / 2.0
	# Läufe: der obere (P) auf der Seite gegenüber dem Ausgang, der untere (Q) auf der Ausgangsseite
	var p0 := -ihw if side_q > 0.0 else sp
	var p1 := -sp if side_q > 0.0 else ihw
	var q0 := sp if side_q > 0.0 else -ihw
	var q1 := ihw if side_q > 0.0 else -sp
	# Boden unten über die ganze Grundfläche (kein Stufenrand)
	s.quad([Vector3(-ihw, -d, z_lo), Vector3(ihw, -d, z_lo), Vector3(ihw, -d, z_hi), Vector3(-ihw, -d, z_hi)], Vector3.UP,
		[Vector2(-ihw, 9.0), Vector2(ihw, 9.0), Vector2(ihw, 9.0), Vector2(-ihw, 9.0)], tread)
	# oberer Lauf: von z_head nach -z, unterer: von z_m nach +z
	_stair_flight(s, p0, p1, z_head, y_top, -1.0, n_p, rise, tread, riser, side)
	_stair_flight(s, q0, q1, z_m, y_mid, 1.0, n_q, rise, tread, riser, side)
	# Zwischenpodest über die ganze Breite; auf der Seite des unteren Laufs ist seine Kante bei z_m eine Stufenkante
	s.quad([Vector3(p0, y_mid, z_lo), Vector3(p1, y_mid, z_lo), Vector3(p1, y_mid, z_m), Vector3(p0, y_mid, z_m)], Vector3.UP,
		[Vector2(p0, 9.0), Vector2(p1, 9.0), Vector2(p1, 9.0), Vector2(p0, 9.0)], tread)
	s.quad([Vector3(-sp, y_mid, z_lo), Vector3(sp, y_mid, z_lo), Vector3(sp, y_mid, z_m), Vector3(-sp, y_mid, z_m)], Vector3.UP,
		[Vector2(-sp, 9.0), Vector2(sp, 9.0), Vector2(sp, 9.0), Vector2(-sp, 9.0)], tread)
	s.quad([Vector3(q0, y_mid, z_lo), Vector3(q1, y_mid, z_lo), Vector3(q1, y_mid, z_m), Vector3(q0, y_mid, z_m)], Vector3.UP,
		[Vector2(q0, z_m - z_lo), Vector2(q1, z_m - z_lo), Vector2(q1, 0.0), Vector2(q0, 0.0)], tread)
	s.quad([Vector3(-ihw, y_mid - STAIR_SLAB, z_lo), Vector3(ihw, y_mid - STAIR_SLAB, z_lo), Vector3(ihw, y_mid - STAIR_SLAB, z_m),
		Vector3(-ihw, y_mid - STAIR_SLAB, z_m)], Vector3.DOWN,
		[Vector2(-ihw, z_lo), Vector2(ihw, z_lo), Vector2(ihw, z_m), Vector2(-ihw, z_m)], side)
	# Mittelwange: neben dem unteren Lauf voll vom Boden bis über die Kantenlinie des oberen, über dem unteren Podest nur als
	# Brüstung (dort geht man unter dem oberen Lauf hindurch zum Ausgang); Krone = Neon-Handlauf
	var slope := rise / STAIR_RUN
	var top_m := y_top - (z_head - z_m) * slope + STAIR_PARAPET
	var top_q := y_top - (z_head - z_q) * slope + STAIR_PARAPET
	var top_h := y_top + STAIR_PARAPET
	var foot_q := top_q - STAIR_PARAPET - STAIR_PARAPET_FOOT
	var foot_h := y_top - STAIR_PARAPET_FOOT
	for sx: float in [-sp, sp]:
		var nx := Vector3(signf(sx), 0.0, 0.0)
		s.quad([Vector3(sx, -d, z_m), Vector3(sx, -d, z_q), Vector3(sx, top_q, z_q), Vector3(sx, top_m, z_m)], nx,
			[Vector2(z_m, -d), Vector2(z_q, -d), Vector2(z_q, top_q), Vector2(z_m, top_m)], side)
		if z_head - z_q > 0.01:
			s.quad([Vector3(sx, foot_q, z_q), Vector3(sx, foot_h, z_head), Vector3(sx, top_h, z_head), Vector3(sx, top_q, z_q)], nx,
				[Vector2(z_q, foot_q), Vector2(z_head, foot_h), Vector2(z_head, top_h), Vector2(z_q, top_q)], side)
	if z_head - z_q > 0.01:
		var under := Vector3(0.0, -1.0, slope).normalized()
		s.quad([Vector3(-sp, foot_q, z_q), Vector3(sp, foot_q, z_q), Vector3(sp, foot_h, z_head), Vector3(-sp, foot_h, z_head)],
			under, [Vector2(-sp, z_q), Vector2(sp, z_q), Vector2(sp, z_head), Vector2(-sp, z_head)], side)
	s.quad([Vector3(-sp, -d, z_m), Vector3(sp, -d, z_m), Vector3(sp, top_m, z_m), Vector3(-sp, top_m, z_m)], Vector3.FORWARD,
		[Vector2(-sp, -d), Vector2(sp, -d), Vector2(sp, top_m), Vector2(-sp, top_m)], side)
	s.quad([Vector3(-sp, foot_h, z_head), Vector3(sp, foot_h, z_head), Vector3(sp, top_h, z_head), Vector3(-sp, top_h, z_head)],
		Vector3.BACK, [Vector2(-sp, foot_h), Vector2(sp, foot_h), Vector2(sp, top_h), Vector2(-sp, top_h)], side)
	var crown_n := Vector3(0.0, 1.0, -slope).normalized()
	s.quad([Vector3(-sp, top_m, z_m), Vector3(sp, top_m, z_m), Vector3(sp, top_h, z_head), Vector3(-sp, top_h, z_head)], crown_n,
		[Vector2(-sp, z_m), Vector2(sp, z_m), Vector2(sp, z_head), Vector2(-sp, z_head)], glow)
	# Wandhandläufe (Leuchtrohr) über der Kantenlinie jedes Laufs
	var xw_p := (p0 if side_q > 0.0 else p1) + (0.05 if side_q > 0.0 else -0.05)
	var xw_q := (q1 if side_q > 0.0 else q0) - (0.05 if side_q > 0.0 else -0.05)
	_bar(s, Vector3(xw_p, top_h, z_head), Vector3(xw_p, top_m, z_m), 0.05, glow)
	_bar(s, Vector3(xw_q, y_mid + STAIR_PARAPET, z_m), Vector3(xw_q, y_mid - rise * float(n_q - 1) + STAIR_PARAPET, z_q), 0.05,
		glow)
	# Leuchtrahmen um den Ausgang (Innenfläche der Wand), Höhe wie die Lücke der Hülle
	var ph := minf(PORTAL_HEIGHT, d - 0.3)
	var half_w := exit_w / 2.0 + 0.05
	var into := -exit_n * 0.03   # Rahmen 3 cm vor der Wand im Schacht
	var at := exit + into
	var lat := tangent
	for sgn: float in [-1.0, 1.0]:
		var post := at + lat * (sgn * half_w) + Vector3.UP * (ph / 2.0)
		_box(s, Transform3D(Basis(lat, Vector3.UP, exit_n), post), Vector3(0.08, ph, 0.06), glow)
	_box(s, Transform3D(Basis(lat, Vector3.UP, exit_n), at + Vector3.UP * (ph + 0.04)), Vector3(half_w * 2.0 + 0.08, 0.08, 0.06),
		glow)
	# Platzkiosk: Boden des Kiosks von der Tür bis zur Treppe (über dem Tunnelende liegt kein Schacht; die gemalte Treppe ist
	# beim Öffnen weg)
	if plaza:
		var sw := float(plan["sw"]) + 0.02
		var z_open := float(plan["z_open"])
		if z_open > z_head + 0.01:
			s.quad([Vector3(-sw, y_top, z_head), Vector3(sw, y_top, z_head), Vector3(sw, y_top, z_open), Vector3(-sw, y_top, z_open)],
				Vector3.UP, [Vector2(-sw, 0.0), Vector2(sw, 0.0), Vector2(sw, z_open - z_head), Vector2(-sw, z_open - z_head)], tread)
	var mesh := ArrayMesh.new()
	if s.add_to(mesh):
		mesh.surface_set_material(0, _liner_material(2))
	var steps := MeshInstance3D.new()
	steps.name = "Steps"
	steps.mesh = mesh
	_dress(steps, Vector4(d, minf(Config.RAIL_HEIGHT, d - 0.1), 0.0, float(THEME_BUNKER)), accent)
	root.add_child(steps)
	return root


## Ein Treppenlauf zwischen x0 und x1: Kopf (oberste Kante) bei z_head auf y_head, Laufrichtung dir (±1 in z), n Steigungen
## (Setzstufe j bei z_head + dir·j·RUN, Trittfläche j dahinter; nach der letzten Setzstufe beginnt das Podest). Trittflächen
## tragen uv.y = Abstand zur Vorderkante (Kantenschutz im Shader), darunter die schräge Laufplatte.
static func _stair_flight(s: _Surf, x0: float, x1: float, z_head: float, y_head: float, dir: float, n: int, rise: float,
		tread: Color, riser: Color, side: Color) -> void:
	for j in n:
		var zj := z_head + dir * STAIR_RUN * float(j)
		var y_hi := y_head - rise * float(j)
		var y_lo := y_hi - rise
		s.quad([Vector3(x0, y_lo, zj), Vector3(x1, y_lo, zj), Vector3(x1, y_hi, zj), Vector3(x0, y_hi, zj)], Vector3(0.0, 0.0, dir),
			[Vector2(x0, y_lo), Vector2(x1, y_lo), Vector2(x1, y_hi), Vector2(x0, y_hi)], riser)
		if j < n - 1:
			var zn := zj + dir * STAIR_RUN
			s.quad([Vector3(x0, y_lo, zj), Vector3(x1, y_lo, zj), Vector3(x1, y_lo, zn), Vector3(x0, y_lo, zn)], Vector3.UP,
				[Vector2(x0, STAIR_RUN), Vector2(x1, STAIR_RUN), Vector2(x1, 0.0), Vector2(x0, 0.0)], tread)
	var z_last := z_head + dir * STAIR_RUN * float(n - 1)
	var y0 := y_head - STAIR_SLAB
	var y1 := y_head - rise * float(n - 1) - STAIR_SLAB
	var slope := rise / STAIR_RUN
	var under := Vector3(0.0, -1.0, -dir * slope).normalized()
	s.quad([Vector3(x0, y0, z_head), Vector3(x1, y0, z_head), Vector3(x1, y1, z_last), Vector3(x0, y1, z_last)], under,
		[Vector2(x0, 0.0), Vector2(x1, 0.0), Vector2(x1, absf(z_last - z_head)), Vector2(x0, absf(z_last - z_head))], side)


## Stab von a nach b mit quadratischem Querschnitt thick (Handläufe), als Quader in s.
static func _bar(s: _Surf, a: Vector3, b: Vector3, thick: float, col: Color) -> void:
	var d := b - a
	var length := d.length()
	if length < 0.01:
		return
	var z := d / length
	var up := Vector3.UP if absf(z.y) < 0.95 else Vector3.RIGHT
	var x := up.cross(z).normalized()
	var y := z.cross(x)
	_box(s, Transform3D(Basis(x, y, z), (a + b) / 2.0), Vector3(thick, thick, length), col)


## Sichtweite und Einstellungen der Kioskteile (alle unter 6 m): DETAIL_RANGE_MEDIUM, kein Schatten (Leuchtzeichnung bei
## Nacht, spart den Schattenpass), keine GI (dünne Leuchtleisten sollen kein SDFGI-Licht streuen), keep_visible.
static func _kiosk_detail(gi: GeometryInstance3D) -> void:
	gi.visibility_range_end = Config.DETAIL_RANGE_MEDIUM
	gi.visibility_range_end_margin = 4.0
	gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	gi.set_meta("keep_visible", true)


## STRICHZEICHNUNG ALS SICHTBLOCKER (Nutzer 2026-10-20: „warum werden tunnel eingänge ganz ausgeblendet wenn meine agenten
## hinter ihr stehen, wie bei den gebäuden eine wire zeigen“): building_interiors zeichnet einen Sichtblocker nur über BoxMesh-
## Quadern nach (xray_edges.gdshader: die Kanten des 3x2-UV-Rasters sind die Quaderkanten) – der Kiosk ist EIN gemischtes Mesh,
## er blendete ganz aus und hinterließ nichts. Darum trägt er unsichtbare Quader als Linienvorlagen (meta "wire_source", unter
## "WireSource"): Gehäuse, Türportal (steht 0,04 vor), Rand der Treppenöffnung, Schildkasten; der Platzkiosk dazu die Dachplatte
## mit Überstand und das Totem samt Leuchtwürfel. Sie hängen unter der Optik und kippen beim Wrack mit (passages._wreck_look).
## Nie gezeichnet (visible = false); building_interiors._wire_start legt ihre Linien-Zwillinge daneben (einmal, danach
## wiederverwendet). Maße wie _kiosk_shell. Kosten: keine, solange kein Gitter steht; sonst 4 bzw. 7 Draw Calls.
static func _kiosk_wire_source(node: Node3D, size: Vector3, sw: float, plaza: bool) -> void:
	var hw := size.x / 2.0
	var hl := size.z / 2.0
	var h := size.y
	var landing := 0.85 if plaza else 0.65
	var z_top := hl - landing
	var z_back := -hl + (0.3 if plaza else 0.18)
	var curb := 0.16 if plaza else 0.14
	var curb_h := KIOSK_SHAFT_Y + (0.12 if plaza else 0.1)
	var post := 0.16 if plaza else 0.1
	var door_h := h - (0.35 if plaza else 0.25)
	var sign_box := Vector3(2.6, 0.55, 0.14) if plaza else Vector3(1.3, 0.36, 0.1)
	var boxes: Array = [   # [Mitte lokal, Kantenlängen]
		[Vector3(0.0, h / 2.0, 0.0), Vector3(hw * 2.0, h, hl * 2.0)],
		[Vector3(0.0, door_h / 2.0, hl - 0.03), Vector3(sw * 2.0 + 0.26, door_h, 0.14)],
		[Vector3(0.0, curb_h / 2.0, (z_top + z_back - curb) / 2.0), Vector3(sw * 2.0 + curb * 2.0, curb_h, z_top - z_back + curb)],
		[Vector3(0.0, h + 0.1 + sign_box.y / 2.0, hl - (0.1 if plaza else 0.15)), sign_box],
	]
	if plaza:
		var beam := 0.14
		boxes.append([Vector3(0.0, h - beam / 2.0, 0.0), Vector3(hw * 2.0 + 0.4, beam, hl * 2.0 + 0.4)])
		var tx := -(hw - post / 2.0)
		var tz := hl - post / 2.0
		var top := h + 1.5
		boxes.append([Vector3(tx, (h + top) / 2.0, tz), Vector3(post + 0.04, top - h, post + 0.04)])
		boxes.append([Vector3(tx, top + 0.28, tz), Vector3(0.56, 0.56, 0.56)])
	var root := Node3D.new()
	root.name = "WireSource"
	for i in boxes.size():
		var extent: Vector3 = boxes[i][1]
		var mesh: BoxMesh = _wire_boxes.get(extent)
		if mesh == null:
			mesh = BoxMesh.new()
			mesh.size = extent
			_wire_boxes[extent] = mesh
		var mi := MeshInstance3D.new()
		mi.name = "WireBox%d" % i
		mi.mesh = mesh
		mi.position = boxes[i][0]
		mi.visible = false
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		mi.set_meta("wire_source", true)
		root.add_child(mi)
	node.add_child(root)


## Körper und Glas eines Kiosks (lokal, siehe kiosk) in body/glass (SkybridgeKit._Parts) bauen; Rückgabe = Instanz-Uniform
## shaft (halbe Treppenbreite, z der obersten Stufenkante, z der Rückkante der Öffnung). sw = halbe lichte Treppenbreite.
## Aufbau von der Tür (+z) nach hinten: Absatz mit Pfeilwinkeln, Öffnung mit Bordrahmen (Warnanstrich, Leuchtkante innen)
## und der Schachtfläche, Pfosten, Glaswände an den Langseiten und hinten (Seiten bis unters Dach), Handläufe, Glasdach im
## dunklen Rahmen mit leuchtender Umrandung (von oben die stärkste Linie), Türportal mit Leuchtstreifen und Schwelle,
## Schildkasten auf dem Dach, hinten eine Leuchttafel; Platzkiosk dazu Dachraster, Lauflicht im Sturz und ein Totem.
## Am toten Kiosk: Sperrbretter kreuz und quer vor der Tür, rotes Warnlicht auf dem Sturz.
static func _kiosk_shell(body, glass, size: Vector3, sw: float, accent: Color, plaza: bool) -> Vector4:
	var hw := size.x / 2.0
	var hl := size.z / 2.0
	var h := size.y
	var dark := KIOSK_DARK
	var landing := 0.85 if plaza else 0.65
	var z_top := hl - landing
	var z_back := -hl + (0.3 if plaza else 0.18)
	var curb := 0.16 if plaza else 0.14
	var curb_h := KIOSK_SHAFT_Y + (0.12 if plaza else 0.1)
	var post := 0.16 if plaza else 0.1
	# Schachtfläche (Muster 4): darauf malt der Shader die Treppe
	var y := KIOSK_SHAFT_Y
	body.quad([Vector3(-sw, y, z_back), Vector3(sw, y, z_back), Vector3(sw, y, z_top), Vector3(-sw, y, z_top)], Vector3.UP,
		[Vector2(-sw, z_back), Vector2(sw, z_back), Vector2(sw, z_top), Vector2(-sw, z_top)], Color(0, 0, 0), Vector2(0.0, 4.0))
	# Bordrahmen um die Öffnung (Warnanstrich), innen oben eine Leuchtkante – so hell wie die Kanten der echten Treppe darunter
	# (Config.UNDERGROUND_LINE_GLOW, vorher 2,2: Nutzer 2026-10-20 „die outlines sind viel zu stark am leuchten“)
	var run := z_top - z_back + curb
	var zc := (z_top + z_back - curb) / 2.0
	for side: float in [-1.0, 1.0]:
		body.box(Vector3(side * (sw + curb / 2.0), curb_h / 2.0, zc), Vector3(curb, curb_h, run), dark, 0.0, 1.0)
		body.box(Vector3(side * (sw + 0.015), curb_h + 0.006, zc), Vector3(0.03, 0.012, run), accent, Config.UNDERGROUND_LINE_GLOW, 0.0)
	body.box(Vector3(0.0, curb_h / 2.0, z_back - curb / 2.0), Vector3(sw * 2.0 + curb * 2.0, curb_h, curb), dark, 0.0, 1.0)
	body.box(Vector3(0.0, curb_h + 0.006, z_back - 0.015), Vector3(sw * 2.0, 0.012, 0.03), accent, Config.UNDERGROUND_LINE_GLOW, 0.0)
	# Absatz vor der Treppe: dunkler Rost mit Pfeilwinkeln (Muster 8), an der Tür eine Leuchtschwelle
	body.box(Vector3(0.0, KIOSK_SHAFT_Y / 2.0, (z_top + hl) / 2.0), Vector3(sw * 2.0 + curb * 2.0, KIOSK_SHAFT_Y, hl - z_top), dark,
		0.0, 8.0)
	body.box(Vector3(0.0, KIOSK_SHAFT_Y + 0.006, hl - 0.05), Vector3(sw * 2.0, 0.012, 0.06), accent, LIT_STRIP_KIOSK, 0.0)
	# Sockelblende vorn unter dem Absatz (Warnanstrich, die Stufe zur Tür)
	body.box(Vector3(0.0, KIOSK_SHAFT_Y / 2.0, hl + 0.005), Vector3(sw * 2.0 + curb * 2.0 + 0.01, KIOSK_SHAFT_Y + 0.004, 0.02), dark,
		0.0, 1.0)
	# Pfosten an den Ecken und in der Mitte der Langseiten (Platzkiosk: drei je Seite)
	var zs: Array[float] = [-hl + post / 2.0, hl - post / 2.0]
	zs.append(-0.2 if plaza else (z_top + z_back) / 2.0)
	for side: float in [-1.0, 1.0]:
		for pz: float in zs:
			body.box(Vector3(side * (hw - post / 2.0), h / 2.0, pz), Vector3(post, h, post), dark, 0.0, 0.0)
	# Türportal: Pfosten mit Leuchtstreifen innen, Sturz mit Leuchtkante unten; seitlich bis zu den Eckpfosten Blech
	var door_h := h - (0.35 if plaza else 0.25)
	var zd := hl - 0.06
	for side: float in [-1.0, 1.0]:
		var xp := side * (sw + 0.07)
		body.box(Vector3(xp, door_h / 2.0, zd), Vector3(0.12, door_h, 0.12), dark, 0.0, 0.0)
		body.box(Vector3(side * (sw + 0.004), door_h / 2.0, zd), Vector3(0.024, door_h - 0.1, 0.09), accent, LIT_STRIP_KIOSK,
			0.0)
		var x0 := sw + 0.13
		var x1 := hw - post
		if x1 > x0 + 0.02:
			body.box(Vector3(side * (x0 + x1) / 2.0, door_h / 2.0, zd), Vector3(x1 - x0, door_h, 0.05), dark, 0.0, 0.0)
	body.box(Vector3(0.0, door_h + (h - door_h) / 2.0 - 0.05, zd), Vector3(hw * 2.0 - post, h - door_h - 0.1, 0.14), dark, 0.0,
		0.0)
	body.box(Vector3(0.0, door_h + 0.006, zd), Vector3(sw * 2.0 + 0.14, 0.014, 0.1), accent, LIT_STRIP_KIOSK, 0.0)
	if plaza:
		# Lauflicht vorn im Sturz: Striche wandern quer – liest sich als „Eingang“ auch von weit
		body.box(Vector3(0.0, door_h + 0.16, hl + 0.015), Vector3(sw * 2.0 + 0.3, 0.07, 0.03), accent, LIT_STRIP_KIOSK, 3.0)
	# Handläufe innen an den Langseiten (Leuchtrohr)
	for side: float in [-1.0, 1.0]:
		body.box(Vector3(side * (hw - post - 0.05), 1.0, (z_top + z_back) / 2.0), Vector3(0.05, 0.05, z_top - z_back),
			accent, 2.2, 0.0)
	# Leuchttafel innen an der Rückwand (Netzplan / Werbung), von hinten durch das Glas zu sehen
	var panel := Vector3(2.2, 1.0, 0.06) if plaza else Vector3(1.1, 0.5, 0.05)
	body.box(Vector3(0.0, 1.75 if plaza else 1.7, -hl + post + 0.04), panel, accent, 0.0, 5.0)
	# Dach: Rahmen mit Überstand, Glas, leuchtende Umrandung
	var over := 0.2 if plaza else -0.03   # Kellerkiosk: Dach samt Leuchtkante bleibt in der Grundfläche (Fassade daneben)
	var rx := hw + over
	var rz := hl + over
	var beam := 0.14 if plaza else 0.1
	for sz: float in [-1.0, 1.0]:
		body.box(Vector3(0.0, h - beam / 2.0, sz * (rz - beam / 2.0)), Vector3(rx * 2.0, beam, beam), dark, 0.0, 0.0)
		body.box(Vector3(0.0, h + 0.012, sz * (rz + 0.012)), Vector3(rx * 2.0 + 0.05, 0.03, 0.03), accent, LIT_STRIP_KIOSK, 0.0)
	for sx: float in [-1.0, 1.0]:
		body.box(Vector3(sx * (rx - beam / 2.0), h - beam / 2.0, 0.0), Vector3(beam, beam, rz * 2.0), dark, 0.0, 0.0)
		body.box(Vector3(sx * (rx + 0.012), h + 0.012, 0.0), Vector3(0.03, 0.03, rz * 2.0 + 0.05), accent, LIT_STRIP_KIOSK, 0.0)
	if plaza:
		# Dachraster: Mittelholm längs und zwei Querriegel – das Glasdach liest sich als Pavillon
		body.box(Vector3(0.0, h - 0.06, 0.0), Vector3(0.08, 0.1, rz * 2.0), dark, 0.0, 0.0)
		for qz: float in [-hl / 2.0, hl / 2.0]:
			body.box(Vector3(0.0, h - 0.06, qz), Vector3(rx * 2.0, 0.1, 0.08), dark, 0.0, 0.0)
	# Schildkasten auf dem Dach an der Türseite (Muster 5), auf zwei Stützen
	var sign_box := Vector3(2.6, 0.55, 0.14) if plaza else Vector3(1.3, 0.36, 0.1)
	var sz_sign := hl - (0.1 if plaza else 0.15)
	body.box(Vector3(0.0, h + 0.1 + sign_box.y / 2.0, sz_sign), sign_box, accent, 0.0, 5.0)
	for sx: float in [-1.0, 1.0]:
		body.box(Vector3(sx * sign_box.x * 0.38, h + 0.05, sz_sign), Vector3(0.05, 0.1, 0.05), dark, 0.0, 0.0)
	if plaza:
		# Totem an der linken Türecke: Eckpfosten hochgezogen, Leuchtring, Leuchtwürfel obenauf
		var tx := -(hw - post / 2.0)
		var tz := hl - post / 2.0
		var top := h + 1.5
		body.box(Vector3(tx, (h + top) / 2.0, tz), Vector3(post + 0.04, top - h, post + 0.04), dark, 0.0, 0.0)
		body.box(Vector3(tx, top - 0.45, tz), Vector3(post + 0.1, 0.06, post + 0.1), accent, LIT_STRIP_KIOSK, 0.0)
		body.box(Vector3(tx, top + 0.28, tz), Vector3(0.56, 0.56, 0.56), accent, 0.0, 5.0)
		body.box(Vector3(tx, top + 0.62, tz), Vector3(0.12, 0.12, 0.12), Color(1.0, 0.08, 0.04), 6.0, 2.0)
	# Nur am toten Kiosk: Sperrbretter vor der Tür (Muster 6) und ein rotes Warnlicht (Muster 7)
	var zb := hl + 0.05
	var bx := sw + 0.08
	var lo := 0.3
	var hi := minf(door_h - 0.2, 1.9)
	body.beam(Vector3(-bx, lo, zb), Vector3(bx, hi, zb), Vector2(0.18, 0.05), dark, 0.0, 6.0, Vector3.BACK)
	body.beam(Vector3(-bx, hi, zb), Vector3(bx, lo, zb), Vector2(0.18, 0.05), dark, 0.0, 6.0, Vector3.BACK)
	body.beam(Vector3(-bx, 1.0, zb + 0.03), Vector3(bx, 1.0, zb + 0.03), Vector2(0.2, 0.05), dark, 0.0, 6.0, Vector3.BACK)
	body.box(Vector3(0.0, h + 0.09, zd), Vector3(0.16, 0.16, 0.16), Color(1.0, 0.08, 0.04), 6.0, 7.0)
	# Glas (additiv): Langseiten über die ganze Länge, Rückwand, Dach. UV x = Meter längs, y = Höhe; UV2.y = Scheibenhöhe
	var g0 := curb_h + 0.02
	var g1 := h - beam
	var gx := hw - post / 2.0
	for side: float in [-1.0, 1.0]:
		glass.quad([Vector3(side * gx, g0, -hl), Vector3(side * gx, g0, hl - 0.1), Vector3(side * gx, g1, hl - 0.1),
			Vector3(side * gx, g1, -hl)], Vector3(side, 0.0, 0.0),
			[Vector2(-hl, 0.0), Vector2(hl - 0.1, 0.0), Vector2(hl - 0.1, g1 - g0), Vector2(-hl, g1 - g0)], Color(0, 0, 0),
			Vector2(0.0, g1 - g0))
	var gz := -hl + post / 2.0
	glass.quad([Vector3(-gx, g0, gz), Vector3(gx, g0, gz), Vector3(gx, g1, gz), Vector3(-gx, g1, gz)], Vector3.FORWARD,
		[Vector2(-gx, 0.0), Vector2(gx, 0.0), Vector2(gx, g1 - g0), Vector2(-gx, g1 - g0)], Color(0, 0, 0), Vector2(0.0, g1 - g0))
	var ry := h - 0.02
	glass.quad([Vector3(-rx, ry, -rz), Vector3(rx, ry, -rz), Vector3(rx, ry, rz), Vector3(-rx, ry, rz)], Vector3.UP,
		[Vector2(-rz, -rx), Vector2(-rz, rx), Vector2(rz, rx), Vector2(rz, -rx)], Color(1, 0, 0), Vector2.ZERO)
	return Vector4(sw, z_top, z_back, 0.0)


## Sammelt Dreiecke einer Oberfläche (Position, Normale, UV, UV2, Farbe). Wicklung im Uhrzeigersinn von vorn (Godot), die
## Vorderseite bestimmt der Shader trotzdem über die Normale – die Wicklung ist nur der Ordnung halber richtig.
## UV2 = (Abstand zum Wandanfang, Abstand zum Wandende) in Metern für die Ecklinien der Innenwände (underground_liner);
## alles ohne Wandenden bekommt NO_ENDS – weit weg von jeder Ecke.
class _Surf:
	const NO_ENDS := Vector2(99.0, 99.0)
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var uvs2 := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()

	## Viereck a-b-c-d (umlaufend) mit Normale n und UVs je Ecke (UV2 je Ecke, leer = NO_ENDS).
	func quad(corners: Array, n: Vector3, quad_uvs: Array, col: Color, quad_uvs2: Array = []) -> void:
		var base := verts.size()
		for i in 4:
			verts.append(corners[i])
			normals.append(n)
			uvs.append(quad_uvs[i])
			uvs2.append(quad_uvs2[i] if quad_uvs2.size() == 4 else NO_ENDS)
			colors.append(col)
		var a: Vector3 = corners[0]
		var b: Vector3 = corners[1]
		var c: Vector3 = corners[2]
		# Godot: Vorderseite im Uhrzeigersinn -> (b - a) x (c - a) zeigt von der Vorderseite WEG
		if (b - a).cross(c - a).dot(n) > 0.0:
			indices.append_array(PackedInt32Array([base, base + 2, base + 1, base, base + 3, base + 2]))
		else:
			indices.append_array(PackedInt32Array([base, base + 1, base + 2, base, base + 2, base + 3]))

	## Wie quad, aber mit einer Farbe JE ECKE (Tunnelwände: Wandhöhe je Ecke in der Vertexfarbe, underground_liner).
	func quad_c(corners: Array, n: Vector3, quad_uvs: Array, cols: Array, quad_uvs2: Array = []) -> void:
		var base := verts.size()
		quad(corners, n, quad_uvs, cols[0], quad_uvs2)
		for i in 4:
			colors[base + i] = cols[i]

	## Senkrechtes Wandstück in der Ebene durch origin, entlang der Tangente t von s0 bis s1, Höhe y0 bis y1.
	## UV = (Meter entlang, Höhe über dem Fußboden). ends = (Anfang, Ende) der ganzen Wand entlang t -> UV2 (Ecklinien);
	## NO_ENDS = keine Ecken.
	func quad_st(origin: Vector3, t: Vector3, s0: float, s1: float, y0: float, y1: float, n: Vector3, col: Color,
			ends := NO_ENDS) -> void:
		var e2: Array = []
		if ends != NO_ENDS:
			var a := Vector2(s0 - ends.x, ends.y - s0)
			var b := Vector2(s1 - ends.x, ends.y - s1)
			e2 = [a, b, b, a]
		quad([origin + t * s0 + Vector3.UP * y0, origin + t * s1 + Vector3.UP * y0, origin + t * s1 + Vector3.UP * y1,
			origin + t * s0 + Vector3.UP * y1], n,
			[Vector2(s0, y0), Vector2(s1, y0), Vector2(s1, y1), Vector2(s0, y1)], col, e2)

	## Als Oberfläche an mesh anhängen; false, wenn leer.
	func add_to(mesh: ArrayMesh) -> bool:
		if verts.is_empty():
			return false
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		arrays[Mesh.ARRAY_TEX_UV2] = uvs2
		arrays[Mesh.ARRAY_COLOR] = colors
		arrays[Mesh.ARRAY_INDEX] = indices
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return true
