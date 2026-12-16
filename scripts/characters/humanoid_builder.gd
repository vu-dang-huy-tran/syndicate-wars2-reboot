extends RefCounted
## humanoid_builder.gd – Baut die Figuren (Agenten, Zivilisten, Wissenschaftler, Unguided, Polizei, Miliz, Zeloten,
## Hohepriester, EuroCorp-Agenten) aus weichen Low-Poly-Formen:
## Rumpf als Loft aus elliptischen Querschnitten (Hüfte, Taille, Brust, Schultern), spitz zulaufende Glieder mit
## Knie- und Ellbogen-Gelenken, runde Köpfe, Hände und Schuhe. Rolle und Geschlecht bestimmen Proportionen, Outfit, Frisur und Akzente.
## Agenten tragen lange Trenchcoats mit hohem Kragen; die Schöße hängen an eigenen Drehpunkten und schwingen beim
## Gehen mit den Beinen (Animation: walker.gd, Rig-Einträge "knees" und "coat").
## Rumpf, Arme und Kopf hängen an einem Oberkörper-Drehpunkt (Hüfthöhe), der Kopf an einem eigenen Drehpunkt
## am Hals – so kann die Figur im Stand atmen, das Gewicht verlagern und sich umschauen (Idle-Animation).
## Alle Maße gelten für eine 1,8 m große Figur (Füße bei y = 0, Blick nach -Z) und werden mit s = Größe / 1,8
## skaliert. Die Meshes sind maßstabsunabhängig und werden zwischen allen Figuren geteilt.

const Config = preload("res://scripts/config.gd")
const BuildContext = preload("res://scripts/util/build_context.gd")
const MeshFactory = preload("res://scripts/util/mesh_factory.gd")
const FigureMeshes = preload("res://scripts/characters/figure_meshes.gd")
const TechGear = preload("res://scripts/characters/tech_gear.gd")

const SIDES := 12            # Ecken je Querschnitt (Rumpf, Mantel, Rock)
const HIP_Y := 0.92          # Hüftgelenk
const THIGH := 0.42          # Oberschenkel
const SHIN := 0.44           # Unterschenkel (Knöchel bei y = 0.06)
const SHOULDER_Y := 1.45
const UPPER_ARM := 0.28
const FOREARM := 0.27
const HEAD_Y := 1.67
const NECK_Y := 1.53         # Kopf-Drehpunkt
const ROBE_FRONT_GAP := 22.0 # Zelotenrobe: halbe Öffnung vorn in Grad (≈ ein Drittel der Breite wie im Sprite)
## ECHTE KÖPFE (Config.REAL_HEADS): Die hängenden Haarteile (Lofts aus figure_meshes.HAIR_*_RINGS, auch der weiche Haarstoff) waren
## für den breiten Loft-Kopf gebaut – auf dem schmaleren echten Schädel rücken sie mit diesem Maß (× head_scale) unter Bob bzw.
## Mähne, statt seitlich abzustehen.
const REAL_LONG_FIT := Vector3(0.85, 1.0, 0.87)

## ZIVILE VIELFALT (Nutzer 2026-10-26: „nun alle zivilisten mehr varieiren, farben und formen“): Paletten für _civilian_variety.
## Alltagsfarben (sRGB, character() hellt dunkle noch auf), dazu seltene Neon-Akzente – alle ≤ 1,0, Eigenleuchten = Albedo × 0,5
## bleibt weit unter der Glow-Schwelle 1,6.
const CIV_TOPS := [Color(0.92, 0.92, 0.9), Color(0.74, 0.75, 0.77), Color(0.44, 0.45, 0.47), Color(0.12, 0.12, 0.13),
	Color(0.05, 0.05, 0.06), Color(0.12, 0.17, 0.32), Color(0.3, 0.36, 0.2), Color(0.45, 0.1, 0.14), Color(0.78, 0.6, 0.18),
	Color(0.1, 0.42, 0.42), Color(0.62, 0.3, 0.15), Color(0.82, 0.74, 0.6), Color(0.5, 0.68, 0.85), Color(0.86, 0.6, 0.68),
	Color(0.62, 0.55, 0.78), Color(0.15, 0.3, 0.18), Color(0.28, 0.28, 0.3), Color(0.25, 0.35, 0.55), Color(0.7, 0.2, 0.2),
	Color(0.95, 0.85, 0.4)]
const CIV_NEON := [Color(0.95, 0.2, 0.58), Color(0.2, 0.85, 0.95), Color(0.55, 0.95, 0.2), Color(0.95, 0.5, 0.1),
	Color(0.68, 0.3, 0.95)]
const CIV_BOTTOMS := [Color(0.17, 0.24, 0.38), Color(0.1, 0.13, 0.22), Color(0.36, 0.46, 0.6), Color(0.06, 0.06, 0.07),
	Color(0.22, 0.22, 0.24), Color(0.55, 0.5, 0.36), Color(0.3, 0.2, 0.12), Color(0.28, 0.3, 0.18), Color(0.45, 0.45, 0.47),
	Color(0.75, 0.68, 0.55), Color(0.12, 0.14, 0.25), Color(0.85, 0.84, 0.8), Color(0.35, 0.08, 0.12)]
const CIV_COATS := [Color(0.6, 0.45, 0.28), Color(0.05, 0.05, 0.06), Color(0.1, 0.13, 0.24), Color(0.2, 0.2, 0.22),
	Color(0.27, 0.3, 0.17), Color(0.35, 0.08, 0.12), Color(0.5, 0.4, 0.3), Color(0.45, 0.45, 0.47)]
const CIV_SHIRTS := [Color(0.92, 0.92, 0.9), Color(0.7, 0.8, 0.92), Color(0.8, 0.8, 0.82), Color(0.9, 0.85, 0.75)]
const CIV_SHOES := [Color(0.04, 0.04, 0.05), Color(0.04, 0.04, 0.05), Color(0.25, 0.14, 0.07), Color(0.88, 0.88, 0.86),
	Color(0.4, 0.4, 0.42), Color(0.34, 0.19, 0.09), Color(0.6, 0.1, 0.1)]   # Nahprüfung: Hellbraun 0,55/0,4/0,25 wirkte barfuß
const CIV_HAIR := [Color(0.04, 0.035, 0.03), Color(0.1, 0.07, 0.05), Color(0.2, 0.13, 0.07), Color(0.35, 0.18, 0.08),
	Color(0.45, 0.15, 0.07), Color(0.75, 0.6, 0.35), Color(0.85, 0.78, 0.6), Color(0.28, 0.2, 0.12)]
const CIV_HAIR_DYED := [Color(0.95, 0.3, 0.65), Color(0.3, 0.6, 1.0), Color(0.6, 0.3, 0.95), Color(0.3, 0.85, 0.5),
	Color(0.9, 0.2, 0.15)]
## ZIVILKLEIDUNG „ETWAS FUTURISTISCHER“ (Nutzer 2026-11-13: „kleidung der npc etwas futuristischer.“): Paletten für
## _civilian_future – „Regenstadt + ein Signal“. Dunkle, kühle Töne (Grau immer blaustichig: neutrales Mittelgrau kippt im LUT
## ins Sandbraun), ein Viertel helle Oberteile, ein Fünftel EINE satte Signalfarbe als Fläche (Albedo ≤ 1,0 – leuchtet nicht).
## Bewusst NICHT dabei: Jeansblau, Khaki, Braun, Trench-Beige; Bernstein/Gelb/Orange (Techniker), Violett (Polizei), Pastelle.
## DARK: Graphit, Schwarz, Schiefer, Petrol tief, Petrol, Nachtblau, Oliv tief, Oliv, Stahl, Weinrot (die ersten drei = die
## dunklen Zweitfarben zu hellen Oberteilen)
const FUT_TOPS_DARK := [Color(0.13, 0.14, 0.17), Color(0.05, 0.05, 0.06), Color(0.24, 0.28, 0.34), Color(0.06, 0.24, 0.28),
	Color(0.1, 0.38, 0.42), Color(0.08, 0.12, 0.26), Color(0.2, 0.24, 0.14), Color(0.3, 0.34, 0.2), Color(0.34, 0.39, 0.46),
	Color(0.36, 0.08, 0.13)]
## LIGHT: gebrochenes Weiß, kühles Hellgrau, Eisblau, Silberblau
const FUT_TOPS_LIGHT := [Color(0.88, 0.88, 0.85), Color(0.66, 0.7, 0.75), Color(0.5, 0.66, 0.82), Color(0.62, 0.68, 0.76)]
## SIGNAL: Türkis (gesättigt um 0,5 – helles Türkis wird im LUT Pfirsich), Magenta, Signalrot, Limette
const FUT_SIGNAL := [Color(0.08, 0.52, 0.58), Color(0.85, 0.18, 0.5), Color(0.82, 0.16, 0.14), Color(0.52, 0.78, 0.18)]
## Einteiler: Schiefer, Stahl, Petrol tief, Petrol, Nachtblau, Graphit, Weinrot – nie Weiß (Arzt), nie Oliv (Miliz)
const FUT_SUITS := [Color(0.24, 0.28, 0.34), Color(0.34, 0.39, 0.46), Color(0.06, 0.24, 0.28), Color(0.1, 0.38, 0.42),
	Color(0.08, 0.12, 0.26), Color(0.13, 0.14, 0.17), Color(0.36, 0.08, 0.13)]
## Hosen/Röcke: die ersten FUT_BOTTOMS_DARK sind dunkel (Schwarz, Graphit, Tinte, Anthrazit, Petrol tief, Schwarzoliv), dann
## Stahl, Schiefer hell, Kaltweiß
const FUT_BOTTOMS := [Color(0.05, 0.05, 0.06), Color(0.12, 0.13, 0.16), Color(0.08, 0.09, 0.16), Color(0.2, 0.22, 0.27),
	Color(0.05, 0.17, 0.2), Color(0.15, 0.18, 0.12), Color(0.32, 0.36, 0.44), Color(0.46, 0.5, 0.56), Color(0.84, 0.85, 0.84)]
const FUT_BOTTOMS_DARK := 6
## Jacken/Mäntel: Schwarz, Graphit, Schiefer, Oliv, Weinrot; ab FUT_COATS_LONG nur als kurze Jacke: Stahl hell, Regenweiß
## (ein langer weißer Mantel ist der Arztkittel), Petrol tief, Nachtblau (ein langer dunkelblauer läse sich nachts als Polizei)
const FUT_COATS := [Color(0.05, 0.05, 0.06), Color(0.14, 0.15, 0.18), Color(0.26, 0.3, 0.36), Color(0.25, 0.29, 0.17),
	Color(0.33, 0.07, 0.11), Color(0.56, 0.61, 0.67), Color(0.82, 0.83, 0.82), Color(0.07, 0.22, 0.26), Color(0.08, 0.11, 0.22)]
const FUT_COATS_LONG := 5
## Rollkragen unter Jacke/Mantel
const FUT_SHIRTS := [Color(0.88, 0.88, 0.85), Color(0.66, 0.7, 0.75), Color(0.13, 0.14, 0.17), Color(0.06, 0.24, 0.28)]
## Schuhe: Schwarz ×2, Graphit, Hellgrau, Weiß (kein Braun mehr)
const FUT_SHOES := [Color(0.04, 0.04, 0.05), Color(0.04, 0.04, 0.05), Color(0.17, 0.18, 0.21), Color(0.58, 0.62, 0.67),
	Color(0.88, 0.88, 0.86)]
const FUT_PIPE_LIGHT := Color(0.8, 0.86, 0.9)    # matte Paspel auf dunklem Stoff
const FUT_PIPE_DARK := Color(0.1, 0.12, 0.15)    # … auf hellem Stoff
const FUT_DRAWS := 32             # feste Zahl der Züge des zweiten Würfels (siehe _civilian_future)
const FUT_OLD_SHARE := 0.13       # so viele bleiben wörtlich wie vorher („ein paar Altmodische gehören ins Bild“)
const FUT_JUMPSUIT_SHARE := 0.28  # Einteiler unter denen, die Langarm + lange Hose ohne Mantel tragen (≈ 9 % aller)
const FUT_LINE_GLOW := 1.5        # Emission der Leuchtlinie (hellster Kanal bleibt unter der Glow-Schwelle 1,6)
## Stehkragen: der Körperhals ist bis hier Stoff (Vorgabe des Shaders 1,485). Nahprüfung mit gedrehtem Kopf: 1,56 (Stoff bis zur
## Naht) zeigt die gezackte Naht zwischen Körperhals und Kopfstummel als Zahnkante, 1,515 noch kleine Zähne, 1,505 ist sauber.
## Höher ginge der Kragen nur, wenn auch der Kopfstummel (head_skin) Stoff würde – das sichtbare Stück ist der Kragenring.
const FUT_NECKLINE := 1.505
const REAL_MANE_FIT := Vector3(0.86, 1.0, 0.95)
## Griffpunkt der rechten Faust echter Körper (Ellbogen-Raum; links gespiegelt): build_bodies.py meldet je Variante „GRIP …“,
## Mann -0,025..-0,029 / -0,346..-0,359, Frau -0,022..-0,027 / -0,333..-0,347. Die Waffe hängt mit ihrem Ursprung (= Griff) dort.
const REAL_GRIP_MALE := Vector3(-0.027, -0.352, 0.0)
const REAL_GRIP_FEMALE := Vector3(-0.024, -0.341, 0.0)
## HALSACHSE der echten Figuren (z, Figurenmaß; gemessen an Körperhals und Kopfstummel, Mann 0,011–0,018, Frau 0,022–0,026):
## Der Kopf dreht und nickt um einen Punkt AUF dieser Achse, und head_skin/body_skin legen im Halsband dieselbe Normale an
## (waagrecht radial um die Senkrechte durch diesen Punkt) – so gibt es beim Kopfdrehen keinen Licht- oder Umrisssprung an der
## Naht (Nutzer 2026-10-26: „warum sehe ich ne hals naht ?“). head_skin.gdshader rechnet mit denselben Werten.
const REAL_NECK_AXIS_Z_MALE := 0.018
const REAL_NECK_AXIS_Z_FEMALE := 0.024

## TECHNIKER (Nutzer 2026-10-13: „Ich kann den Kasten ausschalten, wenn ich als Reparateur geklont getarnt bin – ohne Verdacht.“):
## Wer sich als Techniker tarnen will, muss erst einen auf der Straße ERKENNEN. Darum ist "technician" eine KLEIDUNG, keine Rolle:
## build(..., LOOK_TECHNICIAN, ...) baut einen Zivilisten (alle Würfe wie bei jedem Zivilisten) in Arbeitskleidung. Der Beruf
## selbst steht als Meta "trade" an der Figur (power_repair) – ein Klon kopiert das Rig und trägt die Ausrüstung mit.
## SEIT 2026-10-13 CYBERPUNK (Nutzer: „Der Techniker muss ein Cyberpunk-Techniker sein.“ – Warnweste und Bauhelm passten nicht in
## die Neonstadt): Ausrüstung, Kopfteil und Handschuhe baut tech_gear.gd („Line Tech“); hier stehen nur die Anschlüsse
## (Stoff- und Stiefelfarben, Knie, Rumpf, Handschuhe, Kopf).
const LOOK_TECHNICIAN := "technician"

## BERNSTEIN GEHÖRT DEM TECHNIKER (Nutzer 2026-10-13: man muss ihn in der Menge erkennen, um ihn zu klonen): Bernstein-, Natrium- und
## Gold-Neon an Passanten (Brust-/Gürtelstreifen, Leuchtbrille) und Hostessen wird nach dem Wurf durch dieses Violett ersetzt –
## gleiche Zufallsfolge, nur die Farbe ist anders. Die Hohepriester behalten ihr Gold (Robe mit Kapuze, verwechselt niemand).
const NEON_INSTEAD_OF_AMBER := Color(0.55, 0.3, 1.0)

## FRAUEN NUR IN ZIVILEN ROLLEN UND BEI UNGUIDED (Config.can_be_female, Nutzer 2026-10-13: „Nur Zivilisten können Frauen sein.“,
## dann „Doch, Punks gibt es weibliche“). Bis dahin gab es in diesen Rollen auch Frauen, und ein Frauenkörper zieht in build()
## einen Würfel mehr als ein Mann (Frisur). Bekommt build() für eine dieser Rollen female = true – der Spawner hat eine Frau gewürfelt –, baut es einen Mann und zieht
## diese Würfel trotzdem: Rollen, Plätze und Aussehen aller danach gebauten Figuren bleiben, wie sie waren. Die Polizei fehlt hier
## mit Absicht: Sie ist seit 2026-09-24 männlich und zieht seitdem keine Frauenwürfel mehr – das bleibt so.
const FORMERLY_FEMALE_ROLES := [Config.ROLE_SOLDIER, Config.ROLE_ZEALOT, Config.ROLE_PRIEST, Config.ROLE_RIVAL_AGENT]

## Rumpf-Querschnitte: [Höhe, halbe Breite, halbe Tiefe, Versatz nach vorn (-Z)]
const TORSO_MALE := [
	[0.84, 0.165, 0.105, 0.0],   # Schritt
	[0.96, 0.175, 0.112, 0.0],   # Hüfte
	[1.08, 0.152, 0.1, 0.0],     # Taille
	[1.2, 0.168, 0.11, -0.005],  # unterer Brustkorb
	[1.32, 0.188, 0.12, -0.01],  # Brust
	[1.42, 0.195, 0.105, 0.0],   # Schultern
	[1.49, 0.13, 0.078, 0.0],    # Schulteransatz
	[1.53, 0.055, 0.05, 0.0],    # Halsansatz
]
const TORSO_FEMALE := [
	[0.84, 0.162, 0.105, 0.0],
	[0.95, 0.18, 0.116, 0.01],   # breitere Hüfte
	[1.08, 0.118, 0.082, 0.0],   # schmale Taille
	[1.19, 0.132, 0.09, -0.005],
	[1.28, 0.148, 0.122, -0.025],  # Brust
	[1.37, 0.152, 0.095, -0.005],
	[1.44, 0.162, 0.08, 0.0],
	[1.49, 0.1, 0.064, 0.0],
	[1.52, 0.048, 0.045, 0.0],
]

static var _meshes := {}  # geteilte Meshes (Schlüssel -> Mesh)

var _ctx: BuildContext
## Körperbau-Variante der gerade gebauten Figur (Zivil-Vielfalt, 0 = Grundkörper) und das Kürzel dafür in den Mesh-Schlüsseln der
## Teile, die aus den Rumpf-Ringen entstehen (Mantel, Weste, Röcke, Techniker-Rumpf) – "" bei Variante 0 (Schlüssel wie bisher).
var _variant := 0
var _vk := ""
var _build_female := false


func _init(ctx: BuildContext) -> void:
	_ctx = ctx


## EINE Regel für eine Figur aus einer Kennung (Editor-Marker, START ALS KLON im mission_runner): Würfel aus
## hash(seed_text), 30 % Frauen in den zivilen Rollen (Config.can_be_female – Nutzer 2026-10-13: „Nur Zivilisten können
## Frauen sein.“, Unguided dürfen es auch; Zeloten und EuroCorp-Agenten würfeln weiter, werden aber Männer; Techniker sind
## immer Männer),
## Größe 1,66..1,86 (Agent fest 1,8), Neon aus der ganzen Palette (Viertel leer). Würfelstand und Viertel des Baukastens werden
## gesichert und zurückgesetzt – die Stadt würfelt danach genau wie ohne diesen Bau. Liefert {rig, female, height}.
func build_seeded(parent: Node3D, role: String, seed_text: String) -> Dictionary:
	var rng := _ctx.rng
	var saved_seed := rng.seed
	var saved_state := rng.state
	var saved_district := _ctx.district
	_ctx.district = {}
	rng.seed = hash(seed_text)
	var pre := _seeded_prelude(rng, role)
	var rolled_female: bool = pre[0]
	var female := rolled_female and Config.can_be_female(role)
	var height: float = pre[1]
	var rig := build(parent, height, role, rolled_female)
	rng.seed = saved_seed
	rng.state = saved_state
	_ctx.district = saved_district
	return {"rig": rig, "female": female, "height": height}


## Figur in einer KLEIDUNG statt einer Rolle (look, z. B. LOOK_TECHNICIAN) für Leute, die erst im Spiel entstehen (Techniker von
## power_repair und power_maintenance über crowd.spawn_unit): Würfel aus hash(seed_text), Stand des Stadtwürfels gesichert und
## zurückgesetzt – wie build_seeded, nur mit vorgegebener Größe und vorgegebenem Geschlecht (Techniker baut build() immer als
## Mann, Nutzer 2026-10-13). Liefert das Rig wie build().
func build_look(parent: Node3D, height: float, look: String, female: bool, seed_text: String) -> Dictionary:
	var rng := _ctx.rng
	var saved_seed := rng.seed
	var saved_state := rng.state
	rng.seed = hash(seed_text)
	var rig := build(parent, height, look, female)
	rng.seed = saved_seed
	rng.state = saved_state
	return rig


## Die ersten Würfe von build_seeded (auch roll_look): [gewürfelte Frau, Größe]. Kurzschluss wie früher in
## editor_markers._figure_marker: Polizei würfelt die Frau gar nicht (gleiche Zufallsfolge). Erst würfeln, dann die Regel: build()
## bekommt den Wurf und baut daraus einen Mann, wo keine Frau sein darf.
static func _seeded_prelude(rng: RandomNumberGenerator, role: String) -> Array:
	var rolled_female: bool = role != Config.ROLE_POLICE and rng.randf() < 0.3 and role in [Config.ROLE_PUNK, Config.ROLE_ZEALOT,
		Config.ROLE_RIVAL_AGENT, Config.ROLE_CIVILIAN, Config.ROLE_HOSTESS, Config.ROLE_DOCTOR]
	var height := 1.8 if role == Config.ROLE_AGENT else rng.randf_range(1.66, 1.86)
	return [rolled_female, height]


## LOOK OHNE BAU (car_occupants.gd: gedachte Mitfahrer und Besatzungen als Büste): GENAU die Würfe von build_seeded(…, role,
## seed_text) – derselbe Vorspann (_seeded_prelude), dieselbe Regel (_sex_rule), derselbe roll_outfit mit leerem Viertel –,
## ohne einen Knoten zu bauen und ohne den Stadtwürfel anzufassen. Wer später mit build_seeded und derselben Kennung gebaut
## wird, trägt also genau diesen Look (rig["look"] == roll_look, geprüft in tools/glass_tests/glass_g2_test.gd).
static func roll_look(role: String, seed_text: String) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(seed_text)
	var pre := _seeded_prelude(rng, role)
	var rule := _sex_rule(role, bool(pre[0]))
	var look := roll_outfit(rng, {}, String(rule[0]), bool(rule[1]), bool(rule[2]), bool(rule[3]))
	look["height"] = float(pre[1])
	return look


## Rolle und Geschlecht für build() aus dem Wurf des Aufrufers: [Rolle, Frau, Frauenwürfel ziehen, Techniker].
## Arbeitskleidung statt Rolle (LOOK_TECHNICIAN): gebaut wird ein Zivilist, Kleidung und Kopf ersetzt erst "tech" in roll_outfit.
## NUR ZIVILISTEN KÖNNEN FRAUEN SEIN (Config.can_be_female, Nutzer 2026-10-13), Techniker sind Männer. female ist hier der WURF
## des Spawners (person.female setzt er selbst nach der Regel – Name, Titel, Stimme). Eine gewürfelte Frau in einer Rolle, die bis
## 2026-10-13 Frauen hatte, wird ein Mann, zieht aber in roll_outfit die Würfel des Frauenkörpers (FORMERLY_FEMALE_ROLES).
static func _sex_rule(role: String, female: bool) -> Array:
	var tech := role == LOOK_TECHNICIAN
	if tech:
		role = Config.ROLE_CIVILIAN
	var female_dice := female and not tech and role in FORMERLY_FEMALE_ROLES
	if tech or not Config.can_be_female(role):
		female = false
	return [role, female, female_dice, tech]


## Baut die Figur als Kinder von parent (Ursprung = Füße, Blickrichtung -Z).
## Liefert das Rig für die Geh-Animation:
##   {"legs": [l, r], "knees": [l, r], "arms": [l, r] (Schultern), "elbows": [l, r] (Unterarm mit Hand),
##    "coat": [l, r] (Mantel-/Rockschöße, evtl. leer),
##    "upper": Oberkörper, "head": Kopf, "phone": Handy in der linken Hand (unsichtbar, evtl. null), "phase": float,
##    "hair_soft": Angaben für den weichen Haarstoff (leer ohne lange Haare, siehe _add_hair)}
func build(parent: Node3D, height: float, role: String, female: bool) -> Dictionary:
	# Arbeitskleidung statt Rolle (LOOK_TECHNICIAN) und Frauenregel: _sex_rule (Kleidung und Kopf ersetzt erst "tech" unten)
	var rule := _sex_rule(role, female)
	# Rollen-Look würfeln (roll_outfit: dieselben Ziehungen wie früher an dieser Stelle) und auspacken
	var outfit := roll_outfit(_ctx.rng, _ctx.district, rule[0], rule[1], rule[2], rule[3])
	# Erwarteter Look (expect_look, Insassen-Kopplung): die Würfe oben sind gezogen, nur das Ergebnis wird ersetzt
	outfit = _take_expected(outfit)
	return _build_body(parent, height, outfit)


## ABBILD EINER FIGUR AUS IHREM LOOK (car_occupants.gd – Nutzer 2026-10-21: „verwende die modelle der außenwelt von den
## figuren“ und „nicht einbacken, weil die köpfe sich im auto auch drehen und arme mit waffen aus dem auto gestreckt werden“):
## baut genau die Figur, deren rig["look"] (bzw. roll_look) übergeben wird – dieselben Meshes, Materialien und Gelenke wie
## draußen, OHNE einen Würfel zu werfen: Der Look steht schon fest, und die zwei Würfe des Körperbaus (Blinkphase der Polizei,
## Schrittphase) werden auf dem Würfel gezogen und danach zurückgesetzt – der Stadtwürfel steht hinterher, wo er stand.
## Größe aus look["height"]. Liefert das Rig wie build() (look = derselbe Dictionary, nur gelesen).
func build_from_look(parent: Node3D, look: Dictionary) -> Dictionary:
	var rng := _ctx.rng
	var saved_state := rng.state
	var rig := _build_body(parent, float(look.get("height", 1.8)), look)
	rng.state = saved_state
	return rig


## ERWARTETE LOOKS (Kopplung Insassen -> aussteigende Figur, car_occupants.gd): Wer aus einem Polizeiwagen steigt, wird von
## police_crews über crowd.spawn_unit -> build() NEU gebaut – mit dem Stadtwürfel jenes Augenblicks, also mit einem Look, den
## vorher niemand kennt. Darum legt police_crews (über CarOccupants.expect_leaver, Fixer 2026-10-21) UNMITTELBAR vor diesem einen
## Bau den Look des Sitzenden hier ab und verwirft danach jeden Rest (clear_expected) – der nächste build() dieser Rolle trägt ihn:
## Der Beamte an der Tür sieht aus wie der Insasse, der eben noch drin saß. KEIN zusätzlicher Würfel – build()
## würfelt seinen Look wie immer (gleiche Zufallsfolge für alles danach) und ersetzt nur das Ergebnis. Nur Rolle und Kleidung
## werden übernommen, die Größe bleibt die des Aufrufers (sie bestimmt auch Kollision und Augenhöhe der Figur). Einträge
## verfallen nach ttl Sekunden (abgebrochenes Aussteigen) und werden nie über ihre Rolle hinaus verwendet.
static var _expected := []   # [Rolle, Look, Verfallszeit in ms]


static func expect_look(look: Dictionary, ttl := 6.0) -> void:
	if look.is_empty():
		return
	_expected.append([String(look.get("role", "")), look, Time.get_ticks_msec() + int(ttl * 1000.0)])
	while _expected.size() > 16:
		_expected.pop_front()


static func clear_expected() -> void:
	_expected.clear()


static func _take_expected(outfit: Dictionary) -> Dictionary:
	if _expected.is_empty():
		return outfit
	var now := Time.get_ticks_msec()
	var role := String(outfit.get("role", ""))
	var tech := bool(outfit.get("tech", false))
	for i in range(_expected.size() - 1, -1, -1):
		if int(_expected[i][2]) < now:
			_expected.remove_at(i)
	for i in _expected.size():
		var entry: Array = _expected[i]
		var look: Dictionary = entry[1]
		if String(entry[0]) == role and bool(look.get("tech", false)) == tech \
				and bool(look.get("female", false)) == bool(outfit.get("female", false)):
			_expected.remove_at(i)
			return look.duplicate()
	return outfit


## DER KÖRPERBAU (bis 2026-10-21 der zweite Teil von build()): Figur aus einem fertigen Look (roll_outfit bzw. rig["look"]).
## Zieht genau die zwei Würfe wie früher an dieser Stelle (Blinkphase der Polizei in _add_equipment, Schrittphase am Ende).
func _build_body(parent: Node3D, height: float, outfit: Dictionary) -> Dictionary:
	var rng := _ctx.rng
	var mats := _ctx.materials
	var s := height / 1.8
	var role := String(outfit["role"])
	var female := bool(outfit["female"])
	_build_female = female
	var tech := bool(outfit["tech"])
	var skin: Color = outfit["skin"]
	var skin_mat := mats.character(outfit["skin_fixed"] if outfit["skin_fixed"] != null else skin, 0.6, 0.0)
	var cloth: Color = outfit["cloth"]
	var pants: Color = outfit["pants"]
	var coat_color: Color = outfit["coat_color"]
	var hair: Color = outfit["hair"]
	var has_coat: bool = outfit["has_coat"]
	var has_hat: bool = outfit["has_hat"]
	var has_visor: bool = outfit["has_visor"]
	var visor_color: Color = outfit["visor_color"]
	var accent: Color = outfit["accent"]
	var has_accent: bool = outfit["has_accent"]
	var coat_hem: float = outfit["coat_hem"]
	var coat_gap: float = outfit["coat_gap"]
	var hood_color: Color = outfit["hood_color"]
	var has_hood: bool = outfit["has_hood"]
	var armor_color: Color = outfit["armor_color"]
	var sleeve_color: Color = outfit["sleeve_color"]
	var has_sleeve_color: bool = outfit["has_sleeve_color"]
	var tail_color: Color = outfit["tail_color"]
	var has_tail_color: bool = outfit["has_tail_color"]
	var coat_flare: float = outfit["coat_flare"]
	var pad_color: Color = outfit["pad_color"]
	var pad_size: Vector3 = outfit["pad_size"]
	var pad_pos: Vector2 = outfit["pad_pos"]
	var pad_layered: bool = outfit["pad_layered"]
	var belt_color: Color = outfit["belt_color"]
	var belt_y: float = outfit["belt_y"]
	var helmet_color: Color = outfit["helmet_color"]
	var top_style: String = outfit["top_style"]
	var bottom_style: String = outfit["bottom_style"]
	var armored: bool = outfit["armored"]
	var helmet: bool = outfit["helmet"]
	var has_boots: bool = outfit["has_boots"]
	var hair_style: String = outfit["hair_style"]

	var glossy := role == Config.ROLE_HOSTESS  # Lack und Latex glänzen im Neonlicht
	var leather := role == Config.ROLE_PUNK and top_style == "full"  # Lederjacke: matter Glanz
	# top_rough / bot_rough / coat_rough: Kunstfaser-Glanz der Zivilkleidung (_civilian_future, 2026-11-13) – fehlt das Feld
	# (alle anderen Rollen, Schalter aus), gilt der alte Wert
	var cloth_mat := mats.character(cloth, 0.22 if glossy else (0.42 if leather else (TechGear.FABRIC_ROUGH if tech
		else float(outfit.get("top_rough", 0.75)))), 0.0)
	var pants_mat := mats.character(pants, 0.22 if glossy else (TechGear.FABRIC_ROUGH if tech
		else float(outfit.get("bot_rough", 0.7))), 0.0)
	if role == Config.ROLE_SOLDIER:
		# Flecktarn: Oliv, Dunkelgrün, Braun, Schwarz – Ärmel, Hose und Rumpf; Weste, Platten, Helm bleiben schwarz
		# Heller Grund, dunkle Flecken: kräftiger Hell-Dunkel-Kontrast, sonst verschwimmt das Muster aus der Ferne
		cloth_mat = mats.camo([Color(0.34, 0.35, 0.2), Color(0.09, 0.13, 0.07), Color(0.25, 0.17, 0.09), Color(0.03, 0.03, 0.025)])
		pants_mat = cloth_mat
	var hair_mat := mats.hair(hair, 0.55 if role in [Config.ROLE_AGENT, Config.ROLE_RIVAL_AGENT] else 0.8)   # Strähnen-Shader
	var accent_mat := mats.emissive(accent, 3.0)
	var armor_mat := mats.character(armor_color, 0.35, 0.6)
	# Miliz: auch Schutzweste und Schulterplatten im Flecktarn, eine Spur dunkler als der Anzug (sonst verschmelzen
	# sie mit ihm); nur die Stiefel bleiben schwarz
	var vest_mat: Material = armor_mat
	if role == Config.ROLE_SOLDIER:
		vest_mat = mats.camo([Color(0.26, 0.28, 0.15), Color(0.07, 0.1, 0.05), Color(0.2, 0.13, 0.07), Color(0.03, 0.03, 0.025)], 0.6)
	var boot_mat := armor_mat if armored else mats.character(Color(0.04, 0.04, 0.05), 0.25, 0.4)
	if outfit.has("shoe_color") and not armored:
		boot_mat = mats.character(outfit["shoe_color"], 0.45, 0.1)   # Zivil-Vielfalt
	if tech:
		boot_mat = mats.character(TechGear.BOOT, 0.85, 0.0)   # matte Arbeitsstiefel statt glänzender Halbschuhe
	var metal_mat := mats.character(Color(0.5, 0.5, 0.53), 0.3, 0.7)  # Nieten, Schnallen
	# Techniker: isolierte Stulpenhandschuhe statt bloßer Hände (heller, matt – TechGear.glove_mesh)
	var hand_mat: Material = mats.character(TechGear.GLOVE, 0.9, 0.0) if tech else skin_mat
	var coat_mat: StandardMaterial3D = null
	var tail_mat: StandardMaterial3D = null
	if has_coat:
		# beidseitig: offene Schöße und Kragen sind von innen sichtbar
		coat_mat = mats.character(coat_color, 0.6 if role in [Config.ROLE_AGENT, Config.ROLE_RIVAL_AGENT]
			else float(outfit.get("coat_rough", 0.75)), 0.0, true)
		tail_mat = mats.character(tail_color, 0.75, 0.0, true) if has_tail_color else coat_mat

	# Welche Körperteile sind Haut, welche Stoff?
	var bare_arms := top_style in ["tank", "crop_tank"]
	var bare_midriff := top_style in ["crop", "crop_tank"]
	var bare_legs := bottom_style != "pants"
	var upper_arm_mat: Material = skin_mat if bare_arms else cloth_mat
	var forearm_mat: Material = skin_mat if bare_arms or top_style == "crop" else cloth_mat
	if has_coat:
		upper_arm_mat = coat_mat
		forearm_mat = coat_mat
	if has_sleeve_color:
		upper_arm_mat = mats.character(sleeve_color, 0.6, 0.0)
		forearm_mat = upper_arm_mat
	var midriff_mat := skin_mat if bare_midriff else cloth_mat
	# Rock = Stoff des Oberteils (Kleid); Zivil-Vielfalt: dress = false -> Rock in der Hosenfarbe
	var bottom_mat := cloth_mat if bottom_style in ["mini", "skirt"] and bool(outfit.get("dress", true)) else pants_mat
	var leg_mat := skin_mat if bare_legs else pants_mat

	# --- Proportionen ----------------------------------------------------------------------
	var hip_x := 0.085 if female else 0.095
	var shoulder_x := 0.152 if female else 0.182
	var thigh_r := Vector2(0.084, 0.058) if female else Vector2(0.09, 0.062)       # oben, unten
	var shin_r := Vector2(0.056, 0.036) if female else Vector2(0.062, 0.042)
	var upper_arm_r := Vector2(0.041, 0.033) if female else Vector2(0.05, 0.04)
	var forearm_r := Vector2(0.032, 0.025) if female else Vector2(0.039, 0.03)
	if has_coat:
		upper_arm_r += Vector2(0.012, 0.012)  # Ärmel
		forearm_r += Vector2(0.01, 0.014)
	var torso: Array = TORSO_FEMALE if female else TORSO_MALE
	# ECHTER KÖRPER (Config.REAL_BODIES): starre Teile aus dem echten Netz an denselben Gelenken, EIN Material je Look (body_skin.gdshader
	# malt die Kleidung aus Zonen – dieselben Materialien wie die Loft-Teile unten). Shorts/Hotpants und Stiefelschaft sind Zonen statt
	# Zylinder, Gelenkkugeln und Handgelenk fallen weg (die Teile überlappen an den Gelenken).
	var real_body := Config.REAL_BODIES and FigureMeshes.real_bodies_ready()
	var body_mat: ShaderMaterial = null
	_variant = 0
	_vk = ""
	if real_body:
		var pant_end := 1.0
		match bottom_style:
			"shorts":
				pant_end = 0.3
			"hotpants":
				pant_end = 0.12
			"mini", "skirt":
				pant_end = 0.0
		var leg_cover: Material = pants_mat if pant_end > 0.0 else skin_mat
		var extra := {}
		if outfit.has("sleeve_end") and not has_coat and not has_sleeve_color:
			extra["sleeve_end"] = float(outfit["sleeve_end"])
		# Nahprüfung: Muster/Stoff des Oberteils lag sonst auch auf nackten Armen (Träger-/bauchfreie Tops) – Ärmel enden hier
		if bare_arms and not has_coat and not has_sleeve_color:
			extra["sleeve_end"] = 0.0
		elif top_style == "crop" and not has_coat and not has_sleeve_color:
			extra["sleeve_end"] = minf(float(extra.get("sleeve_end", 1.0)), 0.5)
		if outfit.has("neck_v"):
			extra["neck_v"] = float(outfit["neck_v"])
		for k: String in ["pat_top", "pat_top_col", "pat_bot", "pat_bot_col"]:
			if outfit.has(k):
				extra[k] = outfit[k]
		# ZIVILKLEIDUNG 2026-11-13 (_civilian_future): Stehkragen, Farbblock, Kragenring, Linie – Look-Felder 1:1 als
		# Material-Uniforms (body_skin), hier wird nichts gewürfelt
		if outfit.has("neckline"):
			extra["neckline"] = float(outfit["neckline"])
		for k: String in ["block", "block_col", "collar", "collar_col", "seam", "seam_col"]:
			if outfit.has(k):
				extra[k] = outfit[k]
		extra["neck_axis_z"] = REAL_NECK_AXIS_Z_FEMALE if female else REAL_NECK_AXIS_Z_MALE   # Halsband-Normale (body_skin)
		extra["neck_radius"] = 0.072 if female else 0.092   # Halssäule um die Achse (Körperhals = Kopfring, s. body_skin)
		if female and has_accent:
			extra["belt_col"] = Color(accent.r, accent.g, accent.b, 1.0)   # Leuchtgürtel im Shader (siehe body_skin)
		elif has_accent and not (has_coat or armored):
			extra["chest_col"] = Color(accent.r, accent.g, accent.b, 1.0)  # Brust-Leuchtstreifen im Shader
		body_mat = mats.body_skin(skin_mat, cloth_mat, midriff_mat, bottom_mat, upper_arm_mat, forearm_mat, leg_cover, boot_mat,
			pant_end, float(outfit.get("boot_top", 0.36 if has_boots else 0.0)), extra)   # boot_top: Stiefelblock (_civilian_future)
		# Körperbau-Variante: Rumpf-Ringe (Mantel, Weste, Gürtel, Röcke, Techniker-Ausrüstung) wachsen mit dem Körper
		_variant = int(outfit.get("body_variant", 0))
		if _variant > 0:
			var k := FigureMeshes.real_body_ring_scale(female, _variant)
			torso = _scaled_rings(torso, k)
			_vk = "_v%d" % _variant

	# --- Beine: Hüfte -> Oberschenkel, Knie -> Unterschenkel und Schuh ----------------------
	var legs: Array[Node3D] = []
	var knees: Array[Node3D] = []
	var feet: Array[Node3D] = []   # Schuhe (walker._pose_squat hält sie in der Hocke flach)
	for side: float in [-1.0, 1.0]:
		var hip := Node3D.new()
		hip.position = Vector3(side * hip_x, HIP_Y, 0.0) * s
		parent.add_child(hip)
		var lr := "l" if side < 0.0 else "r"
		if real_body:
			_real_piece(hip, "thigh_" + lr, female, body_mat, leg_mat, s)
		else:
			_segment(hip, "thigh", thigh_r, THIGH, leg_mat, s)
			if bottom_style == "shorts":
				_limb(hip, thigh_r + Vector2(0.014, 0.018), 0.17, -0.02, pants_mat, s)
			elif bottom_style == "hotpants":
				_limb(hip, thigh_r + Vector2(0.01, 0.012), 0.075, -0.02, pants_mat, s)
		var knee := Node3D.new()
		knee.position = Vector3(0.0, -THIGH, 0.0) * s
		hip.add_child(knee)
		if real_body:
			_real_piece(knee, "shin_" + lr, female, body_mat, leg_mat, s)
		else:
			_ball(knee, Vector3.ZERO, Vector3.ONE * thigh_r.y * 2.0, leg_mat, s)
			_segment(knee, "shin", shin_r, SHIN, leg_mat, s)
		var sole := Vector3(0.0, -SHIN - 0.06, 0.0)  # Boden im Knie-Drehpunkt
		var foot := Vector3.ONE * (0.92 if female else 1.0)
		if tech:
			foot *= TechGear.FOOT_SCALE   # klobige Arbeitsstiefel
		if has_boots:
			# Stiefel bis unters Knie (bei Punks mit Schnallenriemen); echter Körper: Schaft = Zone, Riemen eng um die Wade
			if not real_body:
				_limb(knee, Vector2(shin_r.x * 0.85 + 0.016, shin_r.y + 0.016), SHIN - 0.14, 0.14, boot_mat, s)
			if role == Config.ROLE_PUNK:
				var strap := (0.05 if female else 0.058) if real_body else shin_r.x * 0.85 + 0.022
				_limb(knee, Vector2(strap, strap), 0.025, 0.2, metal_mat, s, false)
			feet.append(_part(knee, FigureMeshes.shoe("boot"), boot_mat, sole, s, foot))
		elif bare_legs:
			# Schuh mit Absatz
			feet.append(_part(knee, FigureMeshes.shoe("heel"), boot_mat, sole, s, foot))
			_limb(knee, Vector2(0.016, 0.012), 0.07, SHIN - 0.02, boot_mat, s)
		else:
			# Techniker: klobige Arbeitsschuhe (Stiefelform ohne Schaft)
			feet.append(_part(knee, FigureMeshes.shoe("boot" if tech else "flat"), boot_mat, sole, s, foot))
		if tech:
			# Knieplatten, Stiefelschaft, Schnallen (ein Mesh je Knie)
			TechGear.add_leg(knee, side, female, s, shin_r)
		legs.append(hip)
		knees.append(knee)

	# --- Rumpf: Loft mit Hose/Rock unten, Taille, Oberteil ---------------------------------
	var upper := _pivot(parent, "Upper", Vector3(0.0, HIP_Y, 0.0), s)
	var neck_z := 0.0
	if Config.REAL_HEADS and FigureMeshes.real_heads_ready():
		neck_z = REAL_NECK_AXIS_Z_FEMALE if female else REAL_NECK_AXIS_Z_MALE   # Drehpunkt auf der Halsachse (s. o.)
	var head := _pivot(upper, "Head", Vector3(0.0, NECK_Y, neck_z), s)
	var last := torso.size() - 1
	var waist_ring := 2
	# Drei getrennte Teile statt einer Fläche je Material: Godot meldet sonst Fehler, wenn eine verkohlte Figur
	# (material_override) entfernt wird.
	var segments := [[0, 1, bottom_mat], [1, waist_ring + 1, midriff_mat], [waist_ring + 1, last, cloth_mat]]
	if real_body:
		var torso_part := _add_multi(upper, FigureMeshes.real_body_part(female, "torso", _variant), [body_mat], s)
		torso_part.set_meta("std_twin", cloth_mat)
		torso_part.set_meta("skin_core", true)   # Körperkern: figure_skin.gd häutet ihn bei Passanten (Config.FIGURE_SKIN)
		segments = []
	for i in segments.size():
		var segment: Array = segments[i]
		var mesh := FigureMeshes.loft("torso_%s_%d" % [female, i], torso, 0.0, 360.0, i == segments.size() - 1, i == 0,
			Vector3.ZERO, 0.0, segment[0], segment[1])
		_add_multi(upper, mesh, [segment[2]], s)

	# Röcke als zwei Hälften, die mit den Beinen schwingen
	var coat_tails: Array[Node3D] = []
	match bottom_style:
		"mini":
			coat_tails = _add_tails(parent, "mini", bottom_mat, hip_x, _skirt_rings([[0.97, 0.182, 0.12], [0.72, 0.21, 0.15, 0.04]]),
				0.0, s, -1.0, 24.0)  # Faltenrock
		"skirt":
			coat_tails = _add_tails(parent, "skirt", bottom_mat, hip_x, _skirt_rings([[0.97, 0.182, 0.12], [0.72, 0.205, 0.145, 0.015],
				[0.5, 0.225, 0.17, 0.035]]), 0.0, s, -1.0, 16.0)

	if armored:
		# Schutzweste + Schulterpolster
		var vest := []
		for i in range(waist_ring, last):
			var ring: Array = torso[i]
			vest.append([ring[0], ring[1] * 1.08 + 0.012, ring[2] * 1.12 + 0.014, ring[3]])
		_add_multi(upper, FigureMeshes.loft("vest_%s%s" % [female, _vk], vest), [vest_mat], s)
		for side: float in [-1.0, 1.0]:
			_add_pauldron(upper, side, Vector3(shoulder_x + 0.01, 1.47, 0.0), Vector3(0.17, 0.07, 0.18), vest_mat, true, s)
	if tech:
		# Cyberpunk-Ausrüstung am Oberkörper (Gurte, Platten, Werkzeuggürtel, Kabeltrommel, Akku) als EIN Mesh
		TechGear.add_torso(upper, torso, female, s, _vk)
	if has_coat and role == Config.ROLE_ZEALOT:
		coat_tails = _add_robe(parent, upper, torso, coat_mat, mats.character(hood_color, 0.85, 0.0),
			mats.character(Color(0.07, 0.06, 0.07), 0.8, 0.0), hip_x, s)
	elif has_coat:
		coat_tails = _add_coat(parent, upper, torso, coat_mat, tail_mat, hip_x, coat_hem, coat_gap, coat_flare, female, s)
	if pad_size != Vector3.ZERO:
		# Schulterstücke auf dem Mantel (Polizei: groß und silbern, Agenten: kleine silberne Kappen)
		var pad_mat := mats.character(pad_color, 0.35, 0.45)
		for side: float in [-1.0, 1.0]:
			_add_pauldron(upper, side, Vector3(shoulder_x + pad_pos.x, pad_pos.y, 0.0), pad_size, pad_mat, pad_layered, s)
	if belt_y > 0.0:
		# Gürtel über dem Mantel: etwas weiter als die Schöße an ihrem oberen Rand, vorn eine Schnalle
		var hip_ring: Array = torso[1]
		_add_belt(upper, belt_y, hip_ring[1] + 0.05, hip_ring[2] + 0.05, 0.07, mats.character(belt_color, 0.7, 0.0), s)
	if leather:
		_part(upper, FigureMeshes.shoulder_spikes(), metal_mat, Vector3.ZERO, s, Vector3(0.84, 1.0, 1.0) if female else Vector3.ONE)
	if has_accent:
		# Leuchtstreifen: bei Männern auf der Brust, bei Frauen als Gürtel
		# echter Körper: Maße des echten Rumpfs (gemessen an body_*.glb: Frau bei 0,99 m halbe Breite 0,158, z -0,099..0,088;
		# Mann bei 1,34 m vorn -0,151) – sonst schwebte der Gürtel als Reifen um die Taille und der Streifen steckte in der Brust
		if female:
			if real_body:
				pass   # Nahprüfung: der Reifen stach je Variante nur stellenweise heraus – body_skin malt ihn (belt_col)
			else:
				_ball(upper, Vector3(0.0, 0.99, 0.0), Vector3(0.37, 0.022, 0.25), accent_mat, s, false)
		else:
			var front: float = -torso[4][2] + torso[4][3] - (0.03 if has_coat or armored else 0.004)
			# echter Körper ohne Mantel/Panzer: body_skin malt den Streifen (chest_col) – die Kugel steckte bei kräftigen
			# Varianten bis auf einen Leuchtfleck in der Brust (Nahprüfung)
			if not (real_body and not (has_coat or armored)):
				_ball(upper, Vector3(0.0, 1.34, front), Vector3(0.18, 0.025, 0.02), accent_mat, s, false)

	# --- Arme: Schulter -> Oberarm, Ellbogen -> Unterarm und Hand (leicht abgespreizt) --------
	var arms: Array[Node3D] = []
	var elbows: Array[Node3D] = []
	var real_grip := false   # echte Hände mit Faust-Fassung: Waffen sitzen im Griffpunkt der Faust (rig "grip")
	for side: float in [-1.0, 1.0]:
		var shoulder := Node3D.new()
		shoulder.position = (Vector3(side * shoulder_x, SHOULDER_Y, 0.0) - _origin(upper)) * s
		shoulder.rotation.z = side * 0.05
		upper.add_child(shoulder)
		var lr := "l" if side < 0.0 else "r"
		var elbow := Node3D.new()
		elbow.position = Vector3(0.0, -UPPER_ARM, 0.0) * s
		if real_body:
			_real_piece(shoulder, "uarm_" + lr, female, body_mat, upper_arm_mat, s)
			shoulder.add_child(elbow)
			# Unterarm mit Hand; Techniker: ohne Hand, dafür der Isolierhandschuh (gibt es nur beim Mann – Techniker sind Männer)
			var bare := tech and FigureMeshes.real_body_part(female, "farm_bare_" + lr, _variant) != null
			var forearm_piece := _real_piece(elbow, ("farm_bare_" if bare else "farm_") + lr, female, body_mat, forearm_mat, s)
			# Zwei Handhaltungen (Nutzer 2026-10-26: „waffen liegen seltsam in den händen der figuren“): locker gebeugt und als
			# Faust um einen Griff – WeaponModel.set_hand tauscht das Netz, wenn die Hand etwas hält
			var grip_mesh := FigureMeshes.real_body_part(female, "farm_grip_" + lr, _variant)
			if not bare and grip_mesh != null:
				forearm_piece.set_meta("hand_relaxed", forearm_piece.mesh)
				forearm_piece.set_meta("hand_grip", grip_mesh)
				real_grip = true
			if tech:
				_part(elbow, TechGear.glove_mesh(forearm_r, female), hand_mat, Vector3(0.0, -FOREARM + 0.004, -0.004), s,
					Vector3.ONE * (0.9 if female else 1.0))
			if role == Config.ROLE_PUNK:
				var cuff := 0.034 if female else 0.04
				_limb(elbow, Vector2(cuff, cuff), 0.04, FOREARM - 0.07, metal_mat, s, false)  # Nietenarmband
			arms.append(shoulder)
			elbows.append(elbow)
			continue
		_ball(shoulder, Vector3(0.0, -0.01, 0.0), Vector3.ONE * upper_arm_r.x * 1.95, upper_arm_mat, s)
		_segment(shoulder, "upper_arm", upper_arm_r, UPPER_ARM, upper_arm_mat, s)
		shoulder.add_child(elbow)
		_ball(elbow, Vector3.ZERO, Vector3.ONE * upper_arm_r.y * 2.0, forearm_mat, s)
		_segment(elbow, "forearm", forearm_r, FOREARM, forearm_mat, s)
		if has_coat:
			_limb(elbow, forearm_r * 0.75, 0.03, FOREARM - 0.015, skin_mat, s)  # Handgelenk
		# Techniker: Hand mit Stulpe in EINEM Mesh (kein Teil mehr als die bloße Hand)
		_part(elbow, TechGear.glove_mesh(forearm_r, female) if tech else FigureMeshes.hand(), hand_mat,
			Vector3(0.0, -FOREARM + 0.004, -0.004), s, Vector3.ONE * (0.9 if female else 1.0))
		if role == Config.ROLE_PUNK:
			_limb(elbow, forearm_r + Vector2(0.008, 0.008), 0.04, FOREARM - 0.07, metal_mat, s, false)  # Nietenarmband
		arms.append(shoulder)
		elbows.append(elbow)

	# --- Hals, Kopf, Helm/Hut, Haare, Visier ----------------------------------------------
	# Frauenkopf etwas kleiner; Haare, Kapuze, Helm und Gesicht skalieren mit
	var head_scale := Vector3(0.925, 0.9375, 0.93) if female else Vector3.ONE
	var head_at := Vector3(0.0, HEAD_Y, 0.0)
	# ECHTER KOPF (Config.REAL_HEADS, figure_meshes.real_part): Kopf mit Hals, Augäpfeln, Brauen und Lippen in EINEM Teil – ersetzt
	# Halszylinder, Loft-Kopf und gemaltes Gesicht (zwei Teile weniger). Die Frauen-Netze haben schon ihre Größe. Hautfarbe wie
	# Hände und alter Kopf (lineare Albedo von skin_mat); std_twin: das StandardMaterial3D, das Dissolver und Co. nachbilden.
	var real := Config.REAL_HEADS and FigureMeshes.real_heads_ready()
	if real:
		var head_part := _part(head, FigureMeshes.real_part(female, "head"), mats.head_skin(), head_at, s)
		# als Vector4 (linear): eine Color rechnet Godot bei Instanz-Uniforms selbst noch einmal nach linear um – gemessen: dunkle
		# Haut wurde schwarz
		var tone := skin_mat.albedo_color.srgb_to_linear()
		head_part.set_instance_shader_parameter("skin_tone", Vector4(tone.r, tone.g, tone.b, 1.0 if female else 0.0))
		head_part.set_meta("std_twin", skin_mat)
		head_part.set_meta("skin_core", true)
	else:
		_limb(upper, Vector2(0.042, 0.047), 0.12, -1.62, skin_mat, s)
		_part(head, FigureMeshes.head(), skin_mat, head_at, s, head_scale)  # mit Nase und Ohren
		# Gesicht: Augen, Brauen, Mund (face_marks.gdshader); unter der Leuchtbrille nur Nase und Mund
		var eyes_hidden := (has_visor and not helmet) or tech   # Techniker: Leuchtvisier
		_part(head, FigureMeshes.face_marks(not eyes_hidden, female), mats.face_paint(), head_at, s, head_scale,
			Vector3.ZERO, false)
	if helmet:
		# Polizei (Sprite): silberner Helm mit Kamm, dunkles Visier vorm Gesicht
		var helmet_mat := mats.character(helmet_color, 0.35, 0.45, true)
		_part(head, FigureMeshes.helmet(), helmet_mat, head_at, s, head_scale)
		_part(head, FigureMeshes.helmet_crest(), helmet_mat, head_at, s, head_scale)
		_part(head, FigureMeshes.visor("full"), mats.character(Color(0.05, 0.05, 0.07), 0.2, 0.4, true), head_at, s,
			head_scale, Vector3.ZERO, false)
	elif armored:
		# Miliz: Feldmütze im Tarnmuster des Anzugs
		_part(head, FigureMeshes.field_cap(), cloth_mat, head_at, s, head_scale)
	elif tech:
		# Techniker: Visier-Halbhelm mit gedämpftem Visierband, Funkmodul und Kühlrippen
		TechGear.add_head(head, head_at, head_scale, s)
	elif has_hat:
		var hat_mat := mats.character(Color(0.08, 0.08, 0.1), 0.6, 0.0)
		_limb(head, Vector2(0.16, 0.16), 0.014, -1.772, hat_mat, s)
		_limb(head, Vector2(0.085, 0.1), 0.1, -1.87, hat_mat, s)
	var hair_soft := _add_hair(head, hair_style, hair_mat, s, head_scale, helmet or has_hood,
		has_hat or tech, female, real)
	if has_hood:
		# Kapuze: umschließt Hinterkopf und Seiten, vorn offen fürs Gesicht (beidseitig: man sieht hinein), dazu ein
		# Kragen, der sich vom Hals über die Schultern legt
		var hood_mat := mats.character(hood_color, 0.85, 0.0, true)
		_part(head, FigureMeshes.hood(), hood_mat, head_at, s, head_scale)
		_part(upper, FigureMeshes.cowl(), hood_mat, Vector3.ZERO, s, Vector3(0.87, 1.0, 0.92) if female else Vector3.ONE)

	if has_visor and not helmet:
		# Leuchtende Cyber-Brille um die Augen (zeigt auch die Blickrichtung -Z); echter Kopf: an sein Gesicht angepasstes Band
		if real:
			# Nahprüfung: 5,0 (und noch 2,4) blühte am echten Gesicht zum weißen Balken (Gläser liegen flächig an) – 1,8 bleibt farbig und glimmt noch (1,3 wirkte wie ein flaches Band)
			_part(head, FigureMeshes.real_part(female, "glasses"), mats.emissive(visor_color, 1.8), head_at, s, Vector3.ONE,
				Vector3.ZERO, false)
		else:
			_part(head, FigureMeshes.visor("glasses"), mats.emissive(visor_color, 5.0), head_at, s, head_scale, Vector3.ZERO,
				false)

	_add_equipment(upper, role, elbows, accent_mat, s)

	# Handy für Passanten (Idle: kurz draufschauen)
	var phone: MeshInstance3D = null
	if role in [Config.ROLE_CIVILIAN, Config.ROLE_PUNK, Config.ROLE_DOCTOR]:
		phone = _ball(elbows[0], Vector3(0.0, -FOREARM - 0.07, -0.04), Vector3(0.05, 0.1, 0.02), mats.emissive(Color(0.55, 0.85, 1.0), 2.5), s, false)
		phone.visible = false

	# LOOK fürs Abbild der Figur (car_occupants.gd: die Insassen-Büste im Wagen, Nutzer 2026-10-21 „insassen müssen passen zu den
	# leuten die da eingestiegen sind“) – das Würfelergebnis von roll_outfit, kein weiterer Wurf. Ein Klon trägt es mit dem Rig
	# (agent._map_rig kopiert Dictionaries): Wer im fremden Körper einsteigt, sitzt auch so im Wagen.
	outfit["height"] = height
	var rig := {"legs": legs, "knees": knees, "feet": feet, "arms": arms, "elbows": elbows, "coat": coat_tails, "upper": upper,
		"head": head, "phone": phone, "phase": rng.randf() * TAU, "hair_soft": hair_soft, "look": outfit}
	if real_grip:
		# Griffpunkt in der rechten Faust (Raum des Ellbogens, 1,8-m-Figur; gemessen in build_bodies.py, Mittel der Varianten)
		rig["grip"] = REAL_GRIP_FEMALE if female else REAL_GRIP_MALE
	return rig


## WÜRFEL DES ROLLEN-LOOKS (seit 2026-10-21 aus build() herausgezogen, Ziehungen und Reihenfolge UNVERÄNDERT): Haut, Neon,
## Haare, Kleidung, Mantel, Hut, Brille, Neonstreifen, Schnitt und Frisur. Statisch und ohne Materialien, damit dieselben Würfe
## auch OHNE Bau gehen – roll_look() für die Insassen-Büsten (car_occupants.gd): Wer später aus dem Wagen steigt, sieht aus wie
## seine Büste vorher. rng = der Würfel des Baus (build: _ctx.rng), district = Viertel ({} = alle Neonfarben). role, female,
## female_dice, tech: schon nach der Frauen- und Technikerregel (_sex_rule). Liefert alle Angaben als Dictionary (KEYS siehe
## Ende) – build() baut daraus die Figur, und dasselbe Dictionary hängt als rig["look"] am Rig.
static func roll_outfit(rng: RandomNumberGenerator, district: Dictionary, role: String, female: bool, female_dice: bool,
		tech: bool) -> Dictionary:
	var skin := Color(0.8, 0.65, 0.55).lerp(Color(0.35, 0.25, 0.2), rng.randf())
	var skin_fixed: Variant = null   # feste Hautfarbe der Rolle (Agent, Zelot), sonst der Wurf
	var neon := _not_amber(_pick(rng, district.get("neon", Config.NEON_COLORS)))

	# --- Rollen-Look --------------------------------------------------------------
	var cloth: Color            # Oberkörper
	var pants: Color            # Beine
	var coat_color: Color       # langer Mantel (falls vorhanden)
	var hair := Color(0.1, 0.08, 0.06).lerp(Color(0.5, 0.35, 0.2), rng.randf())
	var has_coat := false
	var has_hat := false
	var has_visor := false
	var visor_color := neon
	var accent := neon          # Leuchtstreifen
	var has_accent := false
	var coat_hem := 0.45        # Saumhöhe des Mantels
	var coat_gap := 14.0        # Öffnung des Mantels vorn/hinten in Grad (Roben fast geschlossen)
	var hood_color := Color.BLACK
	var has_hood := false
	var armor_color := Color(0.12, 0.14, 0.2)
	var sleeve_color := Color.BLACK   # eigene Ärmelfarbe (sonst Mantel bzw. Oberteil)
	var has_sleeve_color := false
	var tail_color := Color.BLACK     # Mantelschöße in anderer Farbe als Mantel-Oberteil und Ärmel
	var has_tail_color := false
	var coat_flare := 1.0             # Ausstellung der Schöße (1 = Trenchcoat, 0 = gerade)
	var pad_color := Color.BLACK      # Schulterstücke auf dem Mantel
	var pad_size := Vector3.ZERO      # Größe 0 = keine
	var pad_pos := Vector2.ZERO       # (Abstand vom Schultergelenk nach außen, Höhe)
	var pad_layered := false          # zweite Platte darunter (Panzerung)
	var belt_color := Color.BLACK
	var belt_y := 0.0                 # Gürtel über dem Mantel, 0 = keiner
	var helmet_color := Color.BLACK   # Polizeihelm
	var punk_jacket := false          # Unguided: Lederjacke mit Ärmeln statt Tanktop
	match role:
		Config.ROLE_AGENT:  # nach dem Syndicate-Wars-Sprite: schwarzes Oberteil mit Ärmeln, silberne Schulterkappen,
			# gerader khaki-olivfarbener Langmantel, dunkles Haar, kein Visier
			cloth = Color(0.03, 0.025, 0.02)
			pants = Color(0.04, 0.035, 0.03)
			coat_color = Color(0.03, 0.025, 0.02)
			tail_color = Color(0.33, 0.32, 0.25)
			has_tail_color = true
			hair = Color(0.21, 0.19, 0.16)
			has_coat = true
			coat_hem = 0.15
			coat_flare = 0.3
			pad_color = Color(0.55, 0.55, 0.57)
			pad_size = Vector3(0.13, 0.05, 0.16)
			pad_pos = Vector2(0.02, 1.49)
			# gedämpfte Hautfarbe wie im Sprite, bei allen Agenten gleich (Zufallswert oben bleibt gezogen: gleiche RNG-Folge)
			skin_fixed = Color(0.47, 0.42, 0.35)
		Config.ROLE_DOCTOR:
			cloth = Color(0.85, 0.9, 0.95)
			pants = Color(0.6, 0.7, 0.8)
			coat_color = Color(0.9, 0.95, 1.0)
			has_coat = true
			has_visor = true
			visor_color = Color(0.2, 0.9, 1.0)
			accent = Color(0.2, 0.9, 1.0)
			has_accent = true
			coat_hem = 0.52
		Config.ROLE_PUNK:  # Unguided wie im Syndicate-Wars-Bild: Punks mit langen, meist roten Haaren – dunkellila
			# Lederjacke oder Tanktop, Nieten-Stacheln auf den Schultern, dunkle Hosen, schwere Stiefel, kein Neon
			var tone := rng.randf()  # EIN Zufallswert wie früher für die Hosenfarbe: gleiche Zufallsfolge
			cloth = [Color(0.2, 0.05, 0.28), Color(0.27, 0.07, 0.35), Color(0.07, 0.05, 0.09), Color(0.6, 0.58, 0.56)][int(tone * 4.0) % 4]
			pants = Color(0.05, 0.05, 0.08).lerp(Color(0.13, 0.1, 0.17), fposmod(tone * 7.0, 1.0))
			hair = [Color(0.62, 0.12, 0.07), Color(0.75, 0.1, 0.09), Color(0.45, 0.14, 0.08), Color(0.62, 0.12, 0.07),
				Color(0.34, 0.12, 0.45), Color(0.12, 0.08, 0.06)][int(tone * 13.0) % 6]
			punk_jacket = fposmod(tone * 3.0, 1.0) < 0.6
		Config.ROLE_POLICE:  # nach dem Syndicate-Wars-Sprite: violetter geschlossener Langmantel, silberner Helm mit dunklem
			# Visier, große silberne Schulterstücke, graue Ärmel, dunkler Gürtel, schwarze Stiefel – kein Neon
			cloth = Color(0.27, 0.08, 0.45)
			pants = Color(0.13, 0.04, 0.22)
			coat_color = Color(0.27, 0.08, 0.45)  # Farbfilter und Palette ziehen Violett ins Blaue, darum rotstichig
			has_coat = true
			coat_hem = 0.17
			coat_gap = 4.0
			sleeve_color = Color(0.4, 0.41, 0.48)
			has_sleeve_color = true
			helmet_color = Color(0.5, 0.51, 0.58)
			pad_color = Color(0.56, 0.57, 0.64)
			pad_size = Vector3(0.21, 0.08, 0.22)
			pad_pos = Vector2(0.035, 1.49)
			pad_layered = true
			belt_color = Color(0.13, 0.14, 0.18)
			belt_y = 1.05
		Config.ROLE_SOLDIER:  # Miliz-Operative: Tarnanzug, Weste und Schulterplatten im Flecktarn (siehe unten),
			# Feldmütze statt Helm, schwarze Stiefel
			cloth = Color(0.22, 0.25, 0.13)
			pants = Color(0.22, 0.25, 0.13)
			armor_color = Color(0.07, 0.07, 0.08)
		Config.ROLE_ZEALOT:  # nach dem Syndicate-Wars-Sprite: rote Kapuze, Schulterkuppeln, Brust und Beine, lavendelfarbener Überwurf
			cloth = Color(0.41, 0.1, 0.07)
			pants = Color(0.41, 0.1, 0.07)
			coat_color = Color(0.44, 0.46, 0.64)
			has_coat = true  # baut _add_robe statt _add_coat
			has_hood = true
			hood_color = Color(0.41, 0.1, 0.07)
			# blassgoldenes Gesicht wie im Sprite (der Zufallswert oben bleibt gezogen: gleiche RNG-Folge)
			skin_fixed = Color(0.59, 0.55, 0.37)
		Config.ROLE_PRIEST:  # dunkelroter Umhang mit Kapuze
			cloth = Color(0.12, 0.02, 0.04)
			pants = Color(0.08, 0.02, 0.03)
			coat_color = Color(0.32, 0.04, 0.08)
			has_coat = true
			coat_hem = 0.08
			coat_gap = 4.0
			has_hood = true
			hood_color = Color(0.28, 0.03, 0.07)
			accent = Color(1.0, 0.75, 0.2)
			has_accent = true
		Config.ROLE_RIVAL_AGENT:
			cloth = Color(0.06, 0.06, 0.07)
			pants = Color(0.05, 0.05, 0.06)
			coat_color = Color(0.1, 0.1, 0.11)
			hair = Color(0.05, 0.04, 0.04)
			has_coat = true
			has_visor = true
			visor_color = Color(0.2, 1.0, 0.4)
			coat_hem = 0.3
		Config.ROLE_HOSTESS:  # Vergnügungsviertel: knappes, glänzendes Outfit in Signalfarben, Neonhaar, hohe Stiefel
			cloth = _pick(rng, [Color(1.0, 0.1, 0.55), Color(0.85, 0.05, 0.1), Color(0.1, 0.85, 0.95), Color(0.92, 0.92, 0.95),
				Color(0.06, 0.05, 0.08), Color(0.6, 0.15, 0.9)])
			pants = cloth
			hair = _pick(rng, [Color(1.0, 0.3, 0.7), Color(0.3, 0.9, 1.0), Color(0.95, 0.85, 0.5), Color(0.75, 0.2, 1.0),
				Color(0.08, 0.06, 0.08), Color(0.9, 0.2, 0.15)])
			accent = _not_amber(_pick(rng, [Color(1.0, 0.2, 0.7), Color(0.3, 0.95, 1.0), Color(1.0, 0.75, 0.2)]))
			has_accent = true
		_:  # Zivilist
			cloth = Color.from_hsv(rng.randf(), rng.randf_range(0.3, 0.7), rng.randf_range(0.3, 0.7))
			pants = Color.from_hsv(rng.randf(), rng.randf_range(0.1, 0.4), rng.randf_range(0.15, 0.4))
			coat_color = cloth.darkened(0.3)
			has_coat = rng.randf() < 0.35
			rng.randf()   # war der Hut-Wurf (Nutzer 2026-10-26: „diesen komischen hut entfernen“) – Würfelfolge bleibt
			has_visor = rng.randf() < 0.3
			has_accent = rng.randf() < 0.4

	# --- Outfit-Schnitt ------------------------------------------------------------------
	# top:    full (lange Ärmel) | crop (bauchfrei) | tank (ärmellos) | crop_tank (beides)
	# bottom: pants | shorts | hotpants (sehr kurz) | mini (Minirock) | skirt (knielang)
	var top_style := "full"
	var bottom_style := "pants"
	var armored := role == Config.ROLE_SOLDIER  # Weste, Schulterplatten, Feldmütze
	var helmet := role == Config.ROLE_POLICE
	var has_boots := armored or role in [Config.ROLE_PUNK, Config.ROLE_RIVAL_AGENT, Config.ROLE_POLICE]
	var hair_style := "slick" if role in [Config.ROLE_AGENT, Config.ROLE_RIVAL_AGENT] else "short"
	if role == Config.ROLE_PUNK:
		top_style = "full" if punk_jacket else "tank"
	if female:
		has_hat = false
		hair_style = _pick(rng, ["long", "ponytail", "bob"])
		match role:
			Config.ROLE_PUNK:
				# wie im Bild: bauchfreies Top, sehr kurze Hose, Stiefel, rote Haare im Pferdeschwanz. Die pick()-Aufrufe
				# bleiben stehen, damit die Zufallsfolge gleich bleibt (Nutzer 2026-10-13: „Doch, Punks gibt es weibliche“).
				top_style = _pick(rng, ["crop_tank", "crop_tank"])
				bottom_style = _pick(rng, ["hotpants", "hotpants"])
				hair_style = _pick(rng, ["ponytail", "ponytail"])
				hair = Color(0.72, 0.1, 0.08)
			Config.ROLE_DOCTOR:
				hair_style = _pick(rng, ["bun", "ponytail"])
				bottom_style = _pick(rng, ["skirt", "pants"])
			Config.ROLE_HOSTESS:
				top_style = _pick(rng, ["crop_tank", "crop", "tank"])
				bottom_style = _pick(rng, ["mini", "mini", "shorts"])
				hair_style = _pick(rng, ["long", "long", "ponytail", "bob"])
				has_boots = true
			Config.ROLE_CIVILIAN:
				top_style = _pick(rng, ["full", "crop", "tank", "crop_tank"])
				bottom_style = _pick(rng, ["pants", "shorts", "mini", "skirt"])
				has_boots = bottom_style in ["shorts", "mini"] and rng.randf() < 0.6
				# Mantel nur, wenn er nichts verdeckt, was gezeigt werden soll
				has_coat = top_style == "full" and bottom_style == "pants" and rng.randf() < 0.3
	elif role == Config.ROLE_PUNK:
		hair_style = "mane"
	if female_dice:
		# Der Würfel, den der Frauenkörper oben gezogen hätte (pick() der Frisur = ein randi) – an derselben Stelle, damit
		# auch der Rest DIESER Figur (Schrittphase) gleich würfelt
		rng.randi()
	if role in [Config.ROLE_ZEALOT, Config.ROLE_POLICE]:
		hair_style = "short"  # unter Kapuze bzw. Helm wird davon nichts gebaut
	elif armored and female:
		hair_style = "ponytail"  # unter der Feldmütze: Bob und lange Haare stächen durch die Krone
	if tech:
		# TECHNIKER (siehe LOOK_TECHNICIAN): Die Würfe oben bleiben gezogen (gleiche Zufallsfolge wie jeder Zivilist), was sie
		# ergaben, wird hier ersetzt – nichts Buntes, kein Mantel, keine Brille, kein Neon: gedeckte Arbeitskleidung, die
		# Silhouette der Ausrüstung bestimmt das Bild
		cloth = TechGear.CLOTH
		pants = TechGear.PANTS
		has_coat = false
		has_hat = false
		has_visor = false
		has_accent = false
		top_style = "full"
		bottom_style = "pants"
		has_boots = false   # Stiefelform ohne Schaft – Schaft und Knieplatten baut TechGear.add_leg
		hair_style = "short"   # unter dem Halbhelm baut _add_hair nichts – ein Zopf stieße beim Gehen in den Akku-Rucksack
	var out := {
		"role": role, "female": female, "tech": tech, "skin": skin, "skin_fixed": skin_fixed, "neon": neon, "cloth": cloth,
		"pants": pants, "coat_color": coat_color, "hair": hair, "has_coat": has_coat, "has_hat": has_hat,
		"has_visor": has_visor, "visor_color": visor_color, "accent": accent, "has_accent": has_accent, "coat_hem": coat_hem,
		"coat_gap": coat_gap, "hood_color": hood_color, "has_hood": has_hood, "armor_color": armor_color,
		"sleeve_color": sleeve_color, "has_sleeve_color": has_sleeve_color, "tail_color": tail_color,
		"has_tail_color": has_tail_color, "coat_flare": coat_flare, "pad_color": pad_color, "pad_size": pad_size,
		"pad_pos": pad_pos, "pad_layered": pad_layered, "belt_color": belt_color, "belt_y": belt_y,
		"helmet_color": helmet_color, "punk_jacket": punk_jacket, "top_style": top_style, "bottom_style": bottom_style,
		"armored": armored, "helmet": helmet, "has_boots": has_boots, "hair_style": hair_style
	}
	if role == Config.ROLE_CIVILIAN and OS.get_environment("SW2_NO_CIV_VARIETY") == "":   # Umgebungsvariable: Vergleichsläufe
		_civilian_variety(out)
	return out


## ZIVILE VIELFALT (Nutzer 2026-10-26: „nun alle zivilisten mehr varieiren, farben und formen“): Körperbau (5 echte Körper je
## Geschlecht, figure_meshes.real_body_part), Farben aus Paletten, Schnitte (T-Shirt, Langarm, Tanktop, V-Ausschnitt, Shorts,
## Jacke/Anzug, Kleid oder Rock mit eigener Farbe), Muster (Streifen, Karo), Schuh- und Haarfarben, Frisuren.
## KEIN Würfel des Stadtwürfels: alles aus einem EIGENEN Würfel, dessen Seed die schon gewürfelten Werte dieser Person sind
## (Haut, Oberteil, Hose, Haar – je Person verschieden). roll_look (Insassen) und build() kommen so zum selben Ergebnis, die
## Zufallsfolge der Stadt bleibt bitgleich. Ersetzt nur Ergebnisse (wie der Techniker), Frauen gibt es weiter nur, wo build() sie
## erlaubt. Techniker behalten ihre Arbeitskleidung, bekommen aber einen Körperbau.
static func _civilian_variety(o: Dictionary) -> void:
	var vr := RandomNumberGenerator.new()
	# Seed-Text hier bilden (cloth/pants/hair werden unten überschrieben) – auch der Nachschritt _civilian_future nimmt ihn
	var seed_text := "%s|%s|%s|%s|vielfalt" % [o["skin"], o["cloth"], o["pants"], o["hair"]]
	vr.seed = hash(seed_text)
	var female := bool(o["female"])
	var r := vr.randf()
	var variant := 0
	if female:
		variant = 0 if r < 0.25 else (1 if r < 0.45 else (2 if r < 0.7 else (3 if r < 0.85 else 4)))
	else:
		variant = 0 if r < 0.3 else (1 if r < 0.5 else (2 if r < 0.68 else (3 if r < 0.83 else 4)))
	o["body_variant"] = variant
	var older := variant == 4
	if bool(o["tech"]):
		return
	# Farben
	o["cloth"] = (CIV_NEON[vr.randi() % CIV_NEON.size()] if vr.randf() < 0.1 else CIV_TOPS[vr.randi() % CIV_TOPS.size()])
	o["pants"] = CIV_BOTTOMS[vr.randi() % CIV_BOTTOMS.size()]
	o["coat_color"] = CIV_COATS[vr.randi() % CIV_COATS.size()]
	o["shoe_color"] = CIV_SHOES[vr.randi() % CIV_SHOES.size()]
	var hr := vr.randf()
	if older and hr < 0.6:
		o["hair"] = Color(0.55, 0.55, 0.56).lerp(Color(0.8, 0.8, 0.8), vr.randf())
	elif hr < 0.07:
		o["hair"] = CIV_HAIR_DYED[vr.randi() % CIV_HAIR_DYED.size()]
	else:
		o["hair"] = CIV_HAIR[vr.randi() % CIV_HAIR.size()]
	# Schnitte
	var sleeve := 1.0
	var neck_v := 0.0
	if not female:
		var t := vr.randf()
		if t < 0.38:
			sleeve = 1.0
		elif t < 0.82:
			sleeve = 0.36   # T-Shirt
		elif t < 0.9:
			o["top_style"] = "tank"
		else:
			neck_v = 0.05
		if vr.randf() < 0.3:
			neck_v = 0.05
		if not bool(o["has_coat"]) and vr.randf() < 0.14:
			o["bottom_style"] = "shorts"
		var hs := vr.randf()
		if older:
			o["hair_style"] = "none" if hs < 0.4 else "short"
		else:
			o["hair_style"] = "short" if hs < 0.52 else ("slick" if hs < 0.76 else ("none" if hs < 0.88 else "mane"))
	else:
		if String(o["top_style"]) == "full":
			var t := vr.randf()
			sleeve = 1.0 if t < 0.45 else (0.75 if t < 0.72 else 0.36)
		if vr.randf() < 0.35:
			neck_v = 0.06
		if String(o["bottom_style"]) in ["mini", "skirt"]:
			o["dress"] = vr.randf() < 0.45   # sonst Rock in eigener Farbe
		if vr.randf() < 0.1:
			o["hair_style"] = "bun"
	if bool(o["has_coat"]):
		sleeve = 1.0
		if vr.randf() < 0.5:
			# Sakko/Jacke bis zur Hüfte; die Hälfte als Anzug: Hose wie die Jacke, helles Hemd
			o["coat_hem"] = 0.76
			o["coat_flare"] = 0.15
			o["coat_gap"] = 8.0
			if not female and vr.randf() < 0.5:
				o["pants"] = o["coat_color"]
				o["cloth"] = CIV_SHIRTS[vr.randi() % CIV_SHIRTS.size()]
		else:
			o["coat_hem"] = [0.18, 0.3, 0.45][vr.randi() % 3]
			o["coat_flare"] = 0.5 + 0.5 * vr.randf()
	o["sleeve_end"] = sleeve
	o["neck_v"] = neck_v
	# Nahprüfung: Oberteil/Kleid/Hose fast in Hautfarbe wirkte nackt (beiges Kleid auf heller Haut) – ohne neuen Wurf
	# die nächste Palettenfarbe mit genug Abstand nehmen
	var skin_c: Color = o["skin"]
	o["cloth"] = _away_from_skin(o["cloth"], skin_c, CIV_TOPS)
	o["pants"] = _away_from_skin(o["pants"], skin_c, CIV_BOTTOMS)
	if bool(o["has_coat"]):
		o["coat_color"] = _away_from_skin(o["coat_color"], skin_c, CIV_COATS)
	# Muster: Streifen oder Karo auf dem Oberteil, Karo auf manchem Rock
	var pr := vr.randf()
	var cloth: Color = o["cloth"]
	var pat_col := cloth.darkened(0.45) if cloth.v > 0.35 else cloth.lightened(0.4)
	if vr.randf() < 0.4:
		pat_col = CIV_TOPS[vr.randi() % CIV_TOPS.size()]
	if pr < 0.14:
		o["pat_top"] = Vector4(1.0, 9.0 + 8.0 * vr.randf(), 0.6, 0.0)
		o["pat_top_col"] = pat_col
	elif pr < 0.24:
		o["pat_top"] = Vector4(2.0, 7.0 + 5.0 * vr.randf(), 0.5, 0.0)
		o["pat_top_col"] = pat_col
	if String(o["bottom_style"]) in ["mini", "skirt"] and vr.randf() < 0.22:
		o["pat_bot"] = Vector4(2.0, 8.0 + 4.0 * vr.randf(), 0.5, 0.0)
		o["pat_bot_col"] = (o["pants"] as Color).darkened(0.5)
	# ZIVILKLEIDUNG „etwas futuristischer“ (2026-11-13): Nachschritt mit eigenem zweitem Würfel – vr ist hier fertig gezogen
	if Config.civ_future_on():
		_civilian_future(o, seed_text)


## ZIVILKLEIDUNG „ETWAS FUTURISTISCHER“ (Nutzer 2026-11-13: „kleidung der npc etwas futuristischer.“) – Nachschritt am Ende
## von _civilian_variety (also nie für Techniker), Schalter Config.civ_future_on() (SW2_CIV_FUTURE=0 = wörtlich wie vorher).
## ZWEITER EIGENER WÜRFEL hash(seed_text + "|zukunft"): Er zieht SOFORT FUT_DRAWS Werte in fester Folge (z[0] … z[31]),
## danach wird nur gelesen – keine Abzweigung unten verschiebt einen Zug. Stadtwürfel und Vielfalt-Würfel bleiben bitgleich:
## Körperbau, Frisur, Schnitt, Mantel ja/nein je Person wie vorher. Ersetzt werden nur ERGEBNISSE (cloth, pants, coat_color,
## shoe_color, gefärbtes Haar, has_accent, has_visor, neck_v, Mantelform coat_hem/flare/gap, pat_*; sleeve_end nur beim
## Einteiler), dazu kommen Look-Felder – alles steht im Look (roll_look == build, _build_body würfelt nichts):
##   fut (true = neue Kleidung) · top_rough / bot_rough / coat_rough (Kunstfaser-Glanz) · block + block_col (Farbblock) ·
##   neckline + collar + collar_col (Stehkragen) · seam + seam_col (die EINE Linie) · boot_top (Stiefelschaft/-block) ·
##   pat_top / pat_bot mit den neuen Arten 3 (Band) und 4 (Verlauf).
## Bausteine: 1 Palette „Regenstadt + ein Signal“ · 2 Farbblöcke · 3 Stehkragen · 4 genau EINE Linie (matt oder leuchtend,
## statt Brust-Leuchtstreifen, Leuchtgürtel und Brustkugel) · 5 Muster-Tausch (kein Karo; Brustband, Verlauf) · 6 Einteiler
## und Stiefelblock · 7 Jacke statt Sakko/Trench · 8 ein Teil bleibt altmodisch.
## Regeln: kein Bernstein/Gelb/Orange (Techniker), kein Violett und kein langer dunkelblauer Mantel (Polizei), kein weißer
## Einteiler (Arzt); Leuchtlinie Emission 1,5. DUNKEL-REGEL: Oberteil und Hose dunkel -> heller Block oder Paspel.
static func _civilian_future(o: Dictionary, seed_text: String) -> void:
	var zr := RandomNumberGenerator.new()
	zr.seed = hash(seed_text + "|zukunft")
	var z := PackedFloat32Array()
	z.resize(FUT_DRAWS)
	for i in FUT_DRAWS:
		z[i] = zr.randf()
	# 8 · ein paar Altmodische: wörtlich wie vorher (auch ihr Karo und ihr Leuchtstreifen)
	if z[0] < FUT_OLD_SHARE:
		return
	o["fut"] = true
	var female := bool(o["female"])
	var has_coat := bool(o["has_coat"])
	var top_style := String(o["top_style"])
	var bottom_style := String(o["bottom_style"])
	var bare_arms := top_style in ["tank", "crop_tank"]
	var bare_mid := top_style in ["crop", "crop_tank"]
	var long_pants := bottom_style == "pants"
	var skin: Color = o["skin"]
	# Was wegfällt: Karo und Schmalstreifen, Brust-Leuchtstreifen / Leuchtgürtel / Brustkugel (dafür die EINE Linie unten),
	# ein Teil der Leuchtbrillen (30 % -> 18 %)
	for k: String in ["pat_top", "pat_top_col", "pat_bot", "pat_bot_col"]:
		o.erase(k)
	o["has_accent"] = false
	o["has_visor"] = bool(o["has_visor"]) and z[19] < 0.6

	# 1 · PALETTE: Oberteil 55 % dunkel, 25 % hell, 20 % Signal; Hose/Rock zu hellem oder Signal-Oberteil nur dunkel
	var tone := 0   # 0 dunkel, 1 hell, 2 Signal
	var cloth: Color
	if z[1] < 0.55:
		cloth = _away_from_skin(_zcol(FUT_TOPS_DARK, z[2]), skin, FUT_TOPS_DARK)
	elif z[1] < 0.8:
		tone = 1
		cloth = _away_from_skin(_zcol(FUT_TOPS_LIGHT, z[2]), skin, FUT_TOPS_LIGHT)
	else:
		tone = 2
		cloth = _zcol(FUT_SIGNAL, z[2])
	var pants := _away_from_skin(_zcol(FUT_BOTTOMS, z[3], FUT_BOTTOMS.size() if tone == 0 else FUT_BOTTOMS_DARK), skin, FUT_BOTTOMS)
	o["shoe_color"] = _zcol(FUT_SHOES, z[6])
	if int(o.get("body_variant", 0)) != 4 and z[7] < 0.09:
		o["hair"] = _zcol(CIV_HAIR_DYED, z[8])   # gefärbtes Haar 7 % -> rund 15 % (Ältere bleiben grau)

	# 7 · JACKE STATT SAKKO/TRENCH (nur Look-Werte; Ringe, Material und soft_coat unberührt): zwei Drittel kurz und gerade
	# (die Hälfte als Zweiteiler, Hose wie die Jacke), der Rest als schmaler Mantel in zwei festen Schnitten; darunter ein
	# Rollkragen statt Hemd mit V-Ausschnitt
	var suit := false
	if has_coat:
		var short := z[23] < 0.65
		var coat_pal: Array = FUT_COATS if short else FUT_COATS.slice(0, FUT_COATS_LONG)
		var coat_c := _away_from_skin(_zcol(coat_pal, z[5]), skin, coat_pal)
		if short:
			o["coat_hem"] = 0.76
			o["coat_flare"] = 0.15
			o["coat_gap"] = 8.0
			suit = z[24] < 0.5 and coat_c.v < 0.5   # kein heller Zweiteiler (Arzt: weißer Kittel, hellblaue Hose)
			if suit:
				pants = coat_c
			elif coat_c.v >= 0.5 and pants.v > 0.4:
				pants = FUT_BOTTOMS[1]   # helle Jacke nur zur dunklen Hose
			if coat_c.v >= 0.5:
				o["has_visor"] = false   # helle Jacke mit Leuchtbrille läse sich als Arzt
		else:
			o["coat_hem"] = 0.45 if z[25] < 0.5 or coat_c.v < 0.2 else 0.3
			o["coat_flare"] = 0.25 if z[25] < 0.5 else 0.45
			o["coat_gap"] = 14.0
			if coat_c.v < 0.2:
				o["has_visor"] = false   # schwarzer Langmantel mit Leuchtbrille = EuroCorp-Agent
		o["coat_color"] = coat_c
		cloth = _away_from_skin(_zcol(FUT_SHIRTS, z[26]), skin, FUT_SHIRTS)
		tone = 1 if cloth.v > 0.5 else 0

	# 6 · EINTEILER mit Stiefelschaft (nur wer Langarm + lange Hose ohne Mantel trägt): Oberteil = Hose in EINER Farbe, heller
	# Gürtelstrich, immer mit Farbblock und Stehkragen (sonst Schlafanzug)
	var jumpsuit := not has_coat and top_style == "full" and long_pants and z[20] < FUT_JUMPSUIT_SHARE
	if jumpsuit:
		cloth = _away_from_skin(_zcol(FUT_SUITS, z[2]), skin, FUT_SUITS)
		tone = 0
		pants = cloth
		o["sleeve_end"] = 1.0

	# 2 + 5 · EINE GRAFIK JE OBERTEIL (nur ohne Mantel – die Mantelärmel trügen sie sonst mit): Farbblock 48 %, Brustband 10 %,
	# Verlauf 8 %, breite Querstreifen 5 %, sonst einfarbig
	var style := ""
	if jumpsuit:
		style = "block"
	elif not has_coat:
		style = "block" if z[11] < 0.48 else ("band" if z[11] < 0.58 else ("dip" if z[11] < 0.66 else ("stripes" if z[11] < 0.71 else "")))
	# Zweitfarbe: zu dunklem Oberteil hell (40 %), Signal (25 %) oder Ton in Ton; zu hellem oder Signal-Oberteil dunkel
	var second: Color
	var second_bright := false
	if tone == 0:
		if z[13] < 0.4:
			second = _zcol(FUT_TOPS_LIGHT, z[14])
			second_bright = true
		elif z[13] < 0.65:
			second = _zcol(FUT_SIGNAL, z[14])
			second_bright = true
		else:
			second = cloth.lightened(0.3) if cloth.v < 0.3 else cloth.darkened(0.45)
	else:
		second = _zcol(FUT_TOPS_DARK, z[14], 3)
	if _skin_like(second, skin):
		second = FUT_TOPS_DARK[0]   # hautfarbene Passe = schulterfrei
		second_bright = false
	var bright := tone != 0   # trägt die Figur schon etwas Helles oder Farbiges? (Dunkel-Regel unten)
	var form := -1            # Farbblock: 0 Schulterpasse, 1 ganze Ärmel, 2 Mittelbahn, 3 Seitenbahnen
	match style:
		"block":
			if jumpsuit:
				form = 0 if z[12] < 0.6 else 2
			elif bare_arms:
				form = 2 if z[12] < 0.55 else 3   # ohne Ärmel keine Passe
			else:
				form = 0 if z[12] < 0.45 else (1 if z[12] < 0.62 else (2 if z[12] < 0.83 else 3))
			bright = bright or second_bright
		"band":
			o["pat_top"] = Vector4(3.0, 1.3, 1.0, 0.043)   # 8,6 cm hoch um Brust und Oberarme
			o["pat_top_col"] = second
			bright = bright or second_bright
		"dip":
			# Verlauf zwischen Saum und Schulter: eine Signal- oder dunklere Zweitfarbe sitzt an der Schulter, eine hellere am
			# Saum (helle Schultern am Trägertop lasen sich in der Vorschau wie durchsichtiger Stoff)
			var dip_lo := 1.2 if bare_mid else 1.02
			o["pat_top"] = Vector4(4.0, 1.42, 0.9, dip_lo) if second.v > cloth.v and second.s < 0.5 else Vector4(4.0, dip_lo, 0.9, 1.42)
			o["pat_top_col"] = second
			bright = bright or second_bright
		"stripes":
			o["pat_top"] = Vector4(1.0, 5.0 + 2.0 * z[28], 0.6, 0.0)   # 7–10 cm breit
			o["pat_top_col"] = cloth.lightened(0.3) if cloth.v < 0.3 else cloth.darkened(0.45)
	if jumpsuit:
		o["pat_bot"] = Vector4(3.0, 0.94, 1.0, 0.02)   # Gürtelstrich 4 cm knapp unter dem Bund
		o["pat_bot_col"] = second
	elif long_pants and style != "dip" and z[27] < 0.06:
		o["pat_bot"] = Vector4(4.0, 0.55, 0.9, 0.08)   # Hosenbein läuft zum Knöchel in eine Farbe aus
		if pants.v < 0.36:
			o["pat_bot_col"] = _zcol(FUT_SIGNAL, z[14])
			bright = true
		else:
			o["pat_bot_col"] = FUT_TOPS_DARK[0]

	# 6 · STIEFEL: Einteiler immer mit Schaft; sonst bei jedem Siebten mit langer Hose ein abgesetzter Stiefelblock in
	# Schuhfarbe (die Zone malt body_skin, der Schuh bleibt der flache)
	if jumpsuit:
		o["boot_top"] = 0.36
		o["shoe_color"] = FUT_SHOES[4] if z[22] < 0.5 else (FUT_SHOES[0] if cloth.v >= 0.2 else FUT_SHOES[3])
	elif long_pants and not bool(o["has_boots"]) and z[21] < 0.15:
		o["boot_top"] = [0.24, 0.36, 0.46][mini(int(z[22] * 3.0), 2)]
		o["shoe_color"] = (FUT_SHOES[3] if z[6] < 0.5 else FUT_SHOES[4]) if pants.v < 0.36 else FUT_SHOES[0]
	if o.has("boot_top") and (o["shoe_color"] as Color).v > 0.5:
		bright = true

	# 1 · KUNSTFASER-GLANZ für rund 30 % (Rauheit nie unter 0,38: darunter blüht der Glanzpunkt im Neon; die Hostess mit
	# 0,22 bleibt die Glänzendste)
	if z[9] < 0.3:
		if has_coat:
			o["coat_rough"] = 0.45
			if z[10] < 0.5:
				o["bot_rough"] = 0.45
		elif jumpsuit or (z[10] >= 0.5 and z[10] < 0.8):
			o["top_rough"] = 0.42
			o["bot_rough"] = 0.42
		elif z[10] < 0.5:
			o["top_rough"] = 0.42
		else:
			o["bot_rough"] = 0.45
	elif jumpsuit:
		o["top_rough"] = 0.7   # Einteiler: EIN Stoff
		o["bot_rough"] = 0.7

	# 4 · GENAU EINE LINIE: 18 % matte Paspel, 13 % dieselbe Linie leuchtend
	var line := 1 if z[17] < 0.18 else (2 if z[17] < 0.31 else 0)
	# DUNKEL-REGEL (Lesbarkeit nachts bei 60–70 Bildpunkten): Oberteil bzw. Jacke UND Hose dunkel und nichts Helles an der
	# Figur -> heller Block (einfarbiges Oberteil ohne Mantel), hellere Hose (unter der Jacke) oder eine matte Paspel
	var upper_c: Color = o["coat_color"] if has_coat else cloth
	if upper_c.v < 0.3 and pants.v < 0.3 and not bright and line == 0:
		if not has_coat and style == "":
			style = "block"
			form = 2 if bare_arms else 0
			second = _zcol(FUT_TOPS_LIGHT, z[14])
		elif has_coat and not suit and z[31] < 0.5:
			pants = FUT_BOTTOMS[FUT_BOTTOMS_DARK + mini(int(z[31] * 6.0), 2)]
		else:
			line = 1
	var blk := Vector4(0.0, 0.0, 0.0, 0.0 if bare_mid else 1.0)   # w: der Bauch ist Stoff
	var blk_col := Color(0.0, 0.0, 0.0, 0.0)
	if form >= 0:
		blk_col = Color(second.r, second.g, second.b, 1.0)
		match form:
			0:
				blk.x = 1.0   # Schulterpasse ab 1,36 m samt Schulterkappe (liegt im Blick der Kamera)
				blk.y = 1.36
				blk.z = 0.16
			1:
				blk.z = 1.2   # ganze Ärmel
			2:
				blk.x = 2.0   # Mittelbahn vorn und hinten, 10–11 cm
				blk.y = 0.048 if female else 0.055
			3:
				blk.x = 3.0   # Seitenbahnen
				blk.y = 0.08 if female else 0.095

	# 3 · STEHKRAGEN: 40 % der Oberteile mit Ärmeln, alle Einteiler und alles unter Jacke/Mantel. Der Körperhals wird bis
	# FUT_NECKLINE Stoff (Uniform neckline), kein V-Ausschnitt; ohne Mantel dazu ein runder Kragenring um den Halsansatz
	if not bare_arms and (jumpsuit or has_coat or z[15] < 0.4):
		o["neckline"] = FUT_NECKLINE
		o["neck_v"] = 0.0
		if not has_coat:
			var cc: Color
			if style == "band" or (form >= 1):
				cc = second   # Kragen in Band- bzw. Blockfarbe
			elif form == 0 or style == "dip":
				cc = cloth    # über der farbigen Schulter die Grundfarbe
			else:
				cc = cloth.lightened(0.3) if cloth.v < 0.3 else cloth.darkened(0.4)
			o["collar"] = Vector4((0.072 if female else 0.092) + 0.028, 1.51, 1.8, 0.0)
			o["collar_col"] = Color(cc.r, cc.g, cc.b, 1.0)

	# 4 · Ort der Linie: Blockkante (Vorrang), Ärmelbund, Hosensaum oder versetzte Frontnaht. Matt = helle Paspel auf dunklem,
	# dunkle auf hellem Stoff; leuchtend = die Neonfarbe des Viertels (accent ist schon _not_amber)
	if line > 0:
		var hem_ok := (long_pants and not o.has("boot_top") and not bool(o["has_boots"])) or bottom_style == "shorts"
		var spots: Array[int] = []
		if has_coat:
			# unter Jacke/Mantel der Hosensaum (bei kräftigen Körpern verschwinden die Handgelenke in den Schößen – Vorschau),
			# der Ärmelbund nur, wenn der Saum im Stiefel steckt
			spots.append(3 if hem_ok else 2)
		else:
			if blk.x > 0.5:
				spots.append(1)   # die Blockkante hat Vorrang (doppelt in der Auswahl)
				spots.append(1)
			if not bare_arms:
				spots.append(2)
			if hem_ok:
				spots.append(3)
			if form != 2:
				spots.append(4)
		if not spots.is_empty():
			var spot: int = spots[mini(int(z[18] * float(spots.size())), spots.size() - 1)]
			var under := cloth
			match spot:
				1:
					under = cloth if cloth.v > second.v else second
				2:
					under = upper_c if has_coat else (second if form == 1 else cloth)
				3:
					under = pants
			var lc: Color = o["accent"] if line == 2 else (FUT_PIPE_LIGHT if under.v < 0.6 else FUT_PIPE_DARK)
			o["seam"] = Vector4(float(spot), (0.045 if z[29] < 0.5 else -0.045) if spot == 4 else 0.0, 0.012,
				FUT_LINE_GLOW if line == 2 else 0.0)
			o["seam_col"] = Color(lc.r, lc.g, lc.b, 1.0)
	o["cloth"] = cloth
	o["pants"] = pants
	o["block"] = blk
	o["block_col"] = blk_col


## Farbe aus einer Palette zu einem schon gezogenen Wert v (0..1) – kein Würfel; n = nur die ersten n Einträge.
static func _zcol(palette: Array, v: float, n := -1) -> Color:
	var count := palette.size() if n < 0 else mini(n, palette.size())
	return palette[mini(int(v * float(count)), count - 1)]


## Farbe c zu nah an der Haut? Dann die nächste Farbe der Palette, die weit genug weg ist (kein Würfel).
static func _away_from_skin(c: Color, skin: Color, palette: Array) -> Color:
	if not _skin_like(c, skin):
		return c
	var i := palette.find(c)
	for step in range(1, palette.size()):
		var p: Color = palette[(maxi(i, 0) + step) % palette.size()]
		if not _skin_like(p, skin):
			return p
	return c


## „Wirkt wie Haut“: fast dieselbe RGB-Farbe ODER hautähnlicher Ton (Beige, Khaki, Braun: Farbton nah an der Haut, mittlere
## Sättigung) in ähnlicher Helligkeit. Grau/Weiß und kräftige Farben (Senf, Rost) bleiben erlaubt.
static func _skin_like(c: Color, skin: Color) -> bool:
	if Vector3(c.r - skin.r, c.g - skin.g, c.b - skin.b).length() < 0.22:
		return true
	var dh := absf(c.h - skin.h)
	dh = minf(dh, 1.0 - dh)
	return dh < 0.07 and c.s > 0.1 and c.s < 0.65 and absf(c.v - skin.v) < 0.3


## = BuildContext.pick (EIN randi), nur ohne Kontext – für die statischen Würfe in roll_outfit.
static func _pick(rng: RandomNumberGenerator, options: Array) -> Variant:
	return options[rng.randi() % options.size()]


## Langer Mantel: Oberteil über dem Rumpf, hoher offener Kragen und zwei Schöße bis hem (je einer pro Bein).
## tail_mat: Schöße (Agenten: schwarzes Oberteil, khakifarbene Schöße); flare: Ausstellung der Schöße (1 = Trenchcoat).
func _add_coat(parent: Node3D, upper: Node3D, torso: Array, coat_mat: Material, tail_mat: Material, hip_x: float, hem: float,
		gap: float, flare: float, female: bool, s: float) -> Array[Node3D]:
	var top := []
	for i in range(2, torso.size() - 1):
		var ring: Array = torso[i]
		top.append([ring[0], ring[1] * 1.09 + 0.014, ring[2] * 1.1 + 0.018, ring[3]])
	var top_part := _add_multi(upper, FigureMeshes.loft("coat_top_%s%s" % [female, _vk], top), [coat_mat], s)
	# Hochgestellter Kragen, vorn offen, oben leicht nach außen umgeschlagen
	var collar := [[1.47, 0.098, 0.083, 0.01], [1.54, 0.104, 0.09, 0.012], [1.6, 0.114, 0.1, 0.016]]
	_add_multi(upper, FigureMeshes.loft("coat_collar_%s%s" % [female, _vk], collar, 40.0, 320.0), [coat_mat], s)
	# Schöße: fallen in Falten, die zum Saum hin tiefer werden
	var hip: Array = torso[1]
	var rings := [[1.1, hip[1] + 0.03, hip[2] + 0.035, 0.01], [0.8, hip[1] + 0.03 + 0.02 * flare, hip[2] + 0.035 + 0.025 * flare, 0.045],
		[hem, hip[1] + 0.03 + 0.055 * flare, hip[2] + 0.035 + 0.055 * flare, 0.09]]
	var tails := _add_tails(parent, "coat_%s_%.2f_%d_%.2f" % [female, hem, int(gap), flare], tail_mat, hip_x, rings, gap, s,
		-1.0, 14.0)
	# Für den weichen Mantel (soft_coat.gd): sein Netz beginnt an der Schulter, ersetzt also das starre Oberteil, solange es läuft
	for tail in tails:
		tail.set_meta("coat_top_rings", top)      # [y, halbe Breite, halbe Tiefe, Versatz z], von unten nach oben
		tail.set_meta("coat_top_part", top_part)
		tail.set_meta("coat_top_mat", coat_mat)
	return tails


## Zelotenrobe nach dem Syndicate-Wars-Sprite: weiter, gerader Überwurf von den Schultern bis zum Boden, vorn offen
## (rote Brust, dunkler Gürtel und rote Beine sichtbar), hinten geschlossen; darüber zwei große rote Schulterkuppeln.
## Die untere Hälfte schwingt als zwei Schöße mit den Beinen; sie überlappt das Oberteil um 8 cm, damit beim Federn
## und Vorneigen kein Spalt aufgeht. So breit und tief, dass die Arme darin schwingen können.
func _add_robe(parent: Node3D, upper: Node3D, torso: Array, robe_mat: Material, red_mat: Material, belt_mat: Material,
		hip_x: float, s: float) -> Array[Node3D]:
	var cape := [[1.52, 0.17, 0.12, 0.01], [1.46, 0.27, 0.165, 0.01, 2.2, 0.01], [1.3, 0.3, 0.18, 0.012, 2.3, 0.03],
		[1.0, 0.315, 0.19, 0.015, 2.3, 0.05]]
	var cape_part := _add_multi(upper, FigureMeshes.loft("robe_cape", cape, ROBE_FRONT_GAP, 360.0 - ROBE_FRONT_GAP, false, false,
		Vector3.ZERO, 16.0), [robe_mat], s)
	for side: float in [-1.0, 1.0]:
		# runde Kuppel oben auf der Schulter wie im Sprite (kaum geneigt, eine Platte)
		_part(upper, FigureMeshes.pauldron(), red_mat, Vector3(side * 0.265, 1.535, 0.0), s, Vector3(0.29, 0.17, 0.31),
			Vector3(0.0, 0.0, -side * 0.18))
	var waist: Array = torso[2]
	_add_belt(upper, 1.11, waist[1] + 0.025, waist[2] + 0.025, 0.1, belt_mat, s)
	var rings := [[1.08, 0.318, 0.192, 0.05], [0.55, 0.345, 0.205, 0.075], [0.04, 0.385, 0.225, 0.1]]
	var tails := _add_tails(parent, "robe_%.3f" % hip_x, robe_mat, hip_x, rings, ROBE_FRONT_GAP, s, 0.0, 16.0)
	# Für das weiche Cape (soft_coat.gd, KIND_CAPE): sein Netz beginnt am Hals, ersetzt also den starren Umhang, solange es läuft
	for tail in tails:
		tail.set_meta("coat_top_rings", cape)     # [y, halbe Breite, halbe Tiefe, Versatz z, …], von oben nach unten
		tail.set_meta("coat_top_part", cape_part)
		tail.set_meta("coat_top_mat", robe_mat)
	return tails


## Zwei Schöße (links/rechts) aus offenen Querschnitts-Bögen, aufgehängt an Drehpunkten über den Hüftgelenken.
## rings: [Höhe, halbe Breite, halbe Tiefe, Faltentiefe (optional)]. gap: halbe Öffnung vorn in Grad (0 = geschlossener
## Rock); back_gap: hinten (negativ = wie vorn); folds: Falten je Vollkreis.
func _add_tails(parent: Node3D, key: String, mat: Material, hip_x: float, rings: Array, gap: float, s: float,
		back_gap := -1.0, folds := 0.0) -> Array[Node3D]:
	if back_gap < 0.0:
		back_gap = gap
	var tails: Array[Node3D] = []
	for side: float in [-1.0, 1.0]:
		var pivot := Node3D.new()
		pivot.position = Vector3(side * hip_x, rings[0][0], 0.0) * s
		pivot.set_meta("tail", key)   # "coat_…" / "robe_…" / "mini" / "skirt" – Mäntel werden im Tod ausgeblendet (walker)
		# Maße für den weichen Mantel (soft_coat.gd baut sein Netz aus denselben Ringen; Drehpunkt = Anker seiner Pins)
		pivot.set_meta("coat_rings", rings)
		pivot.set_meta("coat_scale", s)
		pivot.set_meta("coat_mat", mat)
		pivot.set_meta("coat_rest", pivot.position)
		parent.add_child(pivot)
		var loft := []
		for ring: Array in rings:
			loft.append([ring[0], ring[1], ring[2], 0.0, 2.0, ring[3] if ring.size() > 3 else 0.0])
		var arc_from := gap if side > 0.0 else 180.0 + back_gap
		var arc_to := 180.0 - back_gap if side > 0.0 else 360.0 - gap
		var mesh := FigureMeshes.loft("tail_%s_%s_%d%s" % [key, side, int(folds), _vk], loft, arc_from, arc_to, false, false,
			Vector3(side * hip_x, rings[0][0], 0.0), folds)
		_add_multi(pivot, mesh, [mat], s)
		tails.append(pivot)
	return tails


## Rollen-spezifische Ausrüstung (der Arztkoffer ist seit 2026-10-13 weg).
func _add_equipment(parent: Node3D, role: String, hands: Array[Node3D], accent_mat: Material, s: float) -> void:
	var mats := _ctx.materials
	match role:
		Config.ROLE_AGENT, Config.ROLE_RIVAL_AGENT, Config.ROLE_SOLDIER, Config.ROLE_PUNK, Config.ROLE_ZEALOT, Config.ROLE_PRIEST:
			pass  # Waffen baut agent.gd bzw. crowd_spawner.gd (weapon_model.gd)
		Config.ROLE_POLICE:
			# Das Sprite hat kein Schulterlicht mehr (die Waffe hängt im Holster, crowd_spawner.gd). Dessen Blinkphase
			# bleibt gezogen, damit die Zufallsfolge für alle später gebauten Figuren gleich bleibt.
			_ctx.rng.randf()
		Config.ROLE_DOCTOR:
			# KEIN Med-Koffer mehr (Nutzer 2026-10-13: „Wissenschaftler sollen nicht mehr mit Koffern rumlaufen“) – er
			# las sich wie ein Missionskoffer und störte am Schreibtisch, an der OP-Röhre und beim Essen. Der Koffer zog
			# keinen Würfel, die Zufallsfolge bleibt gleich.
			pass


## Frisuren als Schalen um den Schädel (figure_meshes.gd). Unter Helm oder Hut wird nur gebaut, was darunter herausschaut.
## real (Config.REAL_HEADS): die Schalen eng am echten Schädel (figure_meshes.real_part, schon in ihrer Größe), die hängenden
## Lofts mit REAL_LONG_FIT / REAL_MANE_FIT darunter gerückt; Pferdeschwanz und Dutt sitzen unverändert.
func _add_hair(parent: Node3D, style: String, hair_mat: Material, s: float, head_scale: Vector3,
		under_helmet: bool, under_hat: bool, female := false, real := false) -> Dictionary:
	var top := not under_helmet and not under_hat
	var at := Vector3(0.0, HEAD_Y, 0.0)
	var soft := {}
	if real:
		return _add_real_hair(parent, style, hair_mat, s, head_scale, top, female)
	# Die hängenden Teile bekommen die Strähnen-Fassung ihrer Frisur (ausgefranste Spitzen); Haube, Bob und Kappe das Grundmaterial
	var mats := _ctx.materials
	var src: Color = hair_mat.get_meta("hair_src")
	var rough: float = hair_mat.get_meta("hair_rough")
	match style:
		"short":
			if top:
				_part(parent, FigureMeshes.hair_cap(), hair_mat, at, s, head_scale)
		"slick":
			# nach hinten gekämmt, eng am Kopf und glänzend
			if top:
				_part(parent, FigureMeshes.hair_cap(0.985), hair_mat, at, s, head_scale)
		"mane":
			# lange, strähnige Haare bis über die Schultern (Unguided): Haube starr, Strähnen darunter können weich werden
			if top:
				_part(parent, FigureMeshes.hair_mane_cap(), hair_mat, at, s, head_scale)
				var sheet_mat := mats.hair(src, rough, "mane")
				soft = _soft_hair(style, _part(parent, FigureMeshes.hair_mane_sheet(), sheet_mat, at, s, head_scale), sheet_mat,
					s, head_scale)
		"long":
			if top:
				_part(parent, FigureMeshes.hair_bob(), hair_mat, at, s, head_scale)
			var long_mat := mats.hair(src, rough, "long")
			soft = _soft_hair(style, _part(parent, FigureMeshes.hair_long(), long_mat, at, s, head_scale), long_mat, s,
				head_scale)
		"ponytail":
			if top:
				_part(parent, FigureMeshes.hair_cap(), hair_mat, at, s, head_scale)
			var tail_mat := mats.hair(src, rough, "ponytail")
			soft = _soft_hair(style, _part(parent, FigureMeshes.ponytail(), tail_mat, at, s, head_scale), tail_mat, s,
				head_scale)
		"bob":
			if top:
				_part(parent, FigureMeshes.hair_bob(), hair_mat, at, s, head_scale)
		"bun":
			if top:
				_part(parent, FigureMeshes.hair_cap(), hair_mat, at, s, head_scale)
			_ball(parent, at + Vector3(0.0, 0.1, 0.1) * head_scale, Vector3(0.11, 0.1, 0.1), hair_mat, s)
	return soft


## Rumpf-Ringe [y, halbe Breite, halbe Tiefe, …] mit dem Umfang einer Körpervariante (k = Breite, Tiefe).
static func _scaled_rings(rings: Array, k: Vector2) -> Array:
	var out := []
	for ring: Array in rings:
		var r := ring.duplicate()
		r[1] = float(r[1]) * k.x
		r[2] = float(r[2]) * k.y
		out.append(r)
	return out


## Rock-Ringe für die aktuelle Körpervariante (Hüfte wächst mit dem Rumpf).
func _skirt_rings(rings: Array) -> Array:
	if _variant <= 0:
		return rings
	return _scaled_rings(rings, FigureMeshes.real_body_ring_scale(_build_female, _variant))


## Teil des ECHTEN Körpers (Config.REAL_BODIES) an seinem Gelenk: das Netz steht schon in dessen Koordinaten. twin = das
## StandardMaterial3D, das die Loft-Figur hier trug (Dissolver und Co. bilden es nach, siehe dissolve_fx std_twin).
func _real_piece(joint: Node3D, part: String, female: bool, mat: Material, twin: Material, s: float) -> MeshInstance3D:
	var piece := _part(joint, FigureMeshes.real_body_part(female, part, _variant), mat, Vector3.ZERO, s)
	piece.set_meta("std_twin", twin)
	piece.set_meta("skin_core", true)   # Körperkern (figure_skin.gd)
	return piece


## Frisuren auf dem ECHTEN Kopf (siehe _add_hair): dieselben Fälle, dieselben Materialien, nur die Schalen aus dem Kopf-glb.
func _add_real_hair(parent: Node3D, style: String, hair_mat: Material, s: float, head_scale: Vector3, top: bool,
		female: bool) -> Dictionary:
	var at := Vector3(0.0, HEAD_Y, 0.0)
	var soft := {}
	var mats := _ctx.materials
	var src: Color = hair_mat.get_meta("hair_src")
	var rough: float = hair_mat.get_meta("hair_rough")
	match style:
		"short":
			if top:
				_part(parent, _real_hair(female, "hair_short"), hair_mat, at, s)
		"slick":
			if top:
				_part(parent, _real_hair(female, "hair_slick"), hair_mat, at, s)
		"mane":
			if top:
				_part(parent, _real_hair(female, "hair_mane"), hair_mat, at, s)
				var sheet_mat := mats.hair(src, rough, "mane")
				var fit := head_scale * REAL_MANE_FIT
				soft = _soft_hair(style, _part(parent, FigureMeshes.hair_mane_sheet(), sheet_mat, at, s, fit), sheet_mat, s, fit)
		"long":
			if top:
				_part(parent, _real_hair(female, "hair_bob"), hair_mat, at, s)
			var long_mat := mats.hair(src, rough, "long")
			var fit := head_scale * REAL_LONG_FIT
			soft = _soft_hair(style, _part(parent, FigureMeshes.hair_long(), long_mat, at, s, fit), long_mat, s, fit)
		"ponytail":
			if top:
				_part(parent, _real_hair(female, "hair_cap"), hair_mat, at, s)
			var tail_mat := mats.hair(src, rough, "ponytail")
			soft = _soft_hair(style, _part(parent, FigureMeshes.ponytail(), tail_mat, at, s, head_scale), tail_mat, s,
				head_scale)
		"bob":
			if top:
				_part(parent, _real_hair(female, "hair_bob"), hair_mat, at, s)
		"bun":
			if top:
				_part(parent, _real_hair(female, "hair_cap"), hair_mat, at, s)
			_ball(parent, at + Vector3(0.0, 0.1, 0.1) * head_scale, Vector3(0.11, 0.1, 0.1), hair_mat, s)
	return soft


## Haarschale des echten Kopfes; fehlt sie für dieses Geschlecht, die nächstbeste des anderen Schnitts.
static func _real_hair(female: bool, kind: String) -> ArrayMesh:
	var mesh := FigureMeshes.real_part(female, kind)
	if mesh == null:
		var other: Dictionary = {"hair_short": "hair_cap", "hair_slick": "hair_cap", "hair_mane": "hair_bob",
			"hair_cap": "hair_slick", "hair_bob": "hair_mane"}
		mesh = FigureMeshes.real_part(female, String(other.get(kind, kind)))
	return mesh


## Neon in Bernstein, Natrium oder Gold (Farbton 11°–61°, gesättigt, hell) wird NEON_INSTEAD_OF_AMBER – siehe dort.
static func _not_amber(color: Color) -> Color:
	if color.s > 0.55 and color.v > 0.6 and color.h > 0.03 and color.h < 0.17:
		return NEON_INSTEAD_OF_AMBER
	return color


## Angaben für den weichen Haarstoff (siehe _add_hair).
func _soft_hair(style: String, part: MeshInstance3D, hair_mat: Material, s: float, head_scale: Vector3) -> Dictionary:
	return {"style": style, "part": part, "mat": hair_mat, "scale": s, "head_scale": head_scale}


## Schulterplatte auf dem Oberkörper, nach außen geneigt; layered legt eine zweite, kleinere Platte tiefer und weiter
## außen darunter (gestaffelte Panzerung statt einer Kuppel). at: rechte Seite (x > 0), side spiegelt.
func _add_pauldron(parent: Node3D, side: float, at: Vector3, size: Vector3, mat: Material, layered: bool, s: float) -> void:
	_part(parent, FigureMeshes.pauldron_set(size, side, layered), mat, Vector3(side * at.x, at.y, at.z), s)


## Gürtel als Band um den Körper mit Schnalle vorn (y = Mitte, Maße als halbe Breite/Tiefe).
func _add_belt(parent: Node3D, y: float, half_x: float, half_z: float, height: float, mat: Material, s: float) -> void:
	_part(parent, FigureMeshes.band(half_x, half_z, height), mat, Vector3(0.0, y, 0.0), s)
	var buckle := _ctx.materials.character(Color(0.45, 0.45, 0.48), 0.3, 0.6)
	_part(parent, MeshFactory.box(Vector3(0.055, height * 0.8, 0.014)), buckle, Vector3(0.0, y, -half_z - 0.004), s)


# ==============================================================================
#  SITZEN IM WAGEN (car_occupants.gd)
# ==============================================================================
## SITZHALTUNG DER INSASSEN (Nutzer 2026-10-21: „auto brauchen keinen fahrer, also lenkung weg“ – alle sitzen gleich, Hände auf
## den Knien). Die Sitze der Wagen liegen tief (vehicle_builder.CABIN_SEATS: Sitzfläche = Hüftgelenk, oft nur 4 cm über der
## Unterkante): Die Oberschenkel liegen fast waagerecht nach vorn, die Unterschenkel samt Schuhen wären unter dem Wagenboden –
## sie werden ausgeblendet (sieht durch die Scheiben ohnehin niemand, und es spart je Bein vier Zeichenaufrufe). Mantel-, Roben-
## und Rockschöße legen sich flach über den Schoß (gekürzt wie walker._pose_squat), der Oberkörper lehnt leicht zurück.
## Gelenk-Vorzeichen wie überall im Rig: Beine/Arme rotation.x POSITIV = nach vorn, Rumpf POSITIV = nach hinten.
const SEAT_THIGH := 1.5          # Oberschenkel nach vorn (rad, PI/2 = waagerecht)
const SEAT_SPLAY := 0.07         # Knie leicht auseinander
const SEAT_RECLINE := 0.1        # Oberkörper an die Lehne
const SEAT_HEAD := -0.06         # Kopf gleicht die Lehne aus: Blick waagerecht
const SEAT_TAIL_LEN := 0.46      # so lang liegen Schöße und Rock über dem Schoß (Figuren-Maß)
const SEAT_TAIL_FLAT := 0.45     # so flach (die Tiefe der Schöße wird im Sitzen zur Höhe über den Oberschenkeln)
const SEAT_HAND := Vector3(0.03, 0.09, 0.07)   # Handmitte über dem Knie: nach außen, oben, zurück (Figuren-Maße)
const SEAT_GRIP := 0.34          # Ellbogen -> Handmitte (= break_poses.GRIP)
const SEAT_ELBOW_OUT := 0.15     # Ellbogen leicht abgespreizt


## Die Sitzhaltung einmal setzen (statisch – bewegt werden danach nur Kopf, Oberkörper und ein Arm, car_occupants.gd). Merkt die
## Ruhelage der Arme in rig["seat_rest"] (pose_arm_toward blendet von dort aus). s = Größe / 1,8. Kein Würfel.
static func pose_seated(rig: Dictionary, s: float) -> void:
	var legs: Array = rig.get("legs", [])
	var knees: Array = rig.get("knees", [])
	var upper := rig.get("upper") as Node3D
	var head := rig.get("head") as Node3D
	var knee_at: Array = []   # Kniepunkt je Bein im Raum der Figur
	for i in legs.size():
		var hip := legs[i] as Node3D
		var side := signf(hip.position.x) if absf(hip.position.x) > 0.0001 else (-1.0 if i == 0 else 1.0)
		hip.rotation = Vector3(SEAT_THIGH, 0.0, side * SEAT_SPLAY)
		knee_at.append(hip.position + hip.basis * (Vector3(0.0, -THIGH, 0.0) * s))
		if i < knees.size() and knees[i] is Node3D:
			(knees[i] as Node3D).visible = false
	for tail: Node3D in rig.get("coat", []):
		var rings: Variant = tail.get_meta("coat_rings") if tail.has_meta("coat_rings") else null
		var length := 0.5
		if rings is Array and (rings as Array).size() >= 2:
			length = maxf(float((rings as Array)[0][0]) - float((rings as Array)[(rings as Array).size() - 1][0]), 0.1)
		var base: Vector3 = tail.get_meta("coat_rest", tail.position)
		var stretch := clampf(SEAT_TAIL_LEN / length, 0.25, 1.0)
		tail.transform = Transform3D(Basis(Vector3.RIGHT, SEAT_THIGH) * Basis.from_scale(Vector3(1.0, stretch, SEAT_TAIL_FLAT)),
			Vector3(base.x, (HIP_Y + 0.03) * s, 0.02 * s))
	if upper != null:
		upper.rotation = Vector3(SEAT_RECLINE, 0.0, 0.0)
	if head != null:
		head.rotation = Vector3(SEAT_HEAD, 0.0, 0.0)
	var rest := {"arms": [], "elbows": []}
	var arms: Array = rig.get("arms", [])
	var elbows: Array = rig.get("elbows", [])
	for i in mini(arms.size(), elbows.size()):
		var arm := arms[i] as Node3D
		var elbow := elbows[i] as Node3D
		var side := -1.0 if i == 0 else 1.0
		var target := Vector3(side * 0.12 * s, (HIP_Y + 0.1) * s, -0.36 * s)
		if i < knee_at.size():
			target = (knee_at[i] as Vector3) + Vector3(side * SEAT_HAND.x, SEAT_HAND.y, SEAT_HAND.z) * s
		if upper != null:
			target = upper.transform.affine_inverse() * target
		var solved := solve_arm(arm.position, target, UPPER_ARM * s, SEAT_GRIP * s, side * SEAT_ELBOW_OUT)
		arm.transform = Transform3D(Basis.from_euler(solved[0]), arm.position)
		elbow.transform = Transform3D(Basis(Vector3.RIGHT, float(solved[1])), elbow.position)
		(rest["arms"] as Array).append(arm.transform)
		(rest["elbows"] as Array).append(elbow.transform)
	rig["seat_rest"] = rest


## ARM AUS DEM FENSTER (car_occupants.aim_arm, Nutzer: „arme mit waffen aus dem auto gestreckt“): Arm i (0 links, 1 rechts) zeigt
## gestreckt nach dir (Raum des Oberkörpers) – Oberarm, Unterarm und die Waffe in der Hand (Lauf entlang des Unterarms wie
## WeaponModel.mount) in einer Linie, die Oberseite der Waffe nach oben. w: Anteil gegen die Sitzhaltung (0 = Hand auf dem Knie,
## 1 = ganz gestreckt). Braucht pose_seated vorher (Ruhelage).
static func pose_arm_toward(rig: Dictionary, i: int, dir: Vector3, w: float) -> void:
	var arms: Array = rig.get("arms", [])
	var elbows: Array = rig.get("elbows", [])
	if i < 0 or i >= arms.size() or i >= elbows.size():
		return
	var arm := arms[i] as Node3D
	var elbow := elbows[i] as Node3D
	var rest: Dictionary = rig.get("seat_rest", {})
	var rest_arm: Transform3D = (rest["arms"] as Array)[i] if rest.has("arms") and i < (rest["arms"] as Array).size() else arm.transform
	var rest_elbow: Transform3D = (rest["elbows"] as Array)[i] if rest.has("elbows") and i < (rest["elbows"] as Array).size() \
		else elbow.transform
	if w <= 0.0 or dir.length_squared() < 0.000001:
		arm.transform = rest_arm
		elbow.transform = rest_elbow
		return
	var d := dir.normalized()
	var up := Vector3.UP - d * d.dot(Vector3.UP)
	if up.length_squared() < 0.0001:
		up = Vector3.BACK - d * d.dot(Vector3.BACK)
	up = up.normalized()
	var aim := Basis(d.cross(up), -d, -up)   # −Y entlang dir, −Z (Oberseite der Waffe) nach oben
	var q := rest_arm.basis.get_rotation_quaternion().slerp(aim.get_rotation_quaternion(), clampf(w, 0.0, 1.0))
	arm.transform = Transform3D(Basis(q), arm.position)
	elbow.transform = Transform3D(Basis(Vector3.RIGHT, lerpf(rest_elbow.basis.get_euler().x, 0.0, clampf(w, 0.0, 1.0))),
		elbow.position)


## Zwei-Glied-Rechnung (dieselbe wie break_poses.solve_arm – hier eigenständig, damit humanoid_builder nichts vorlädt, das ihn
## selbst vorlädt): Schulter und Ziel im Raum des Elternknotens, Oberarm a, Unterarm+Hand b, Ellbogen um twist abgespreizt.
## Rückgabe [Euler der Schulter (YXZ), Beugung des Ellbogens (rotation.x, POSITIV = Unterarm nach vorn)].
static func solve_arm(shoulder: Vector3, target: Vector3, a: float, b: float, twist: float) -> Array:
	var v := target - shoulder
	if v.length() < 0.0001:
		v = Vector3(0.0, -0.001, 0.0)
	var d := clampf(v.length(), absf(a - b) + 0.005, (a + b) * 0.998)
	v = v.normalized() * d
	var bend := acos(clampf((d * d - a * a - b * b) / (2.0 * a * b), -1.0, 1.0))
	var hand := Vector3(0.0, -a - b * cos(bend), -b * sin(bend))
	var spread := Basis(Vector3.BACK, twist) * hand
	var wx := spread.x
	var wy := v.y
	var wz := -sqrt(maxf(d * d - wx * wx - wy * wy, 0.0))
	var swing := atan2(wz, wy) - atan2(spread.z, spread.y)
	var yaw := atan2(v.x, v.z) - atan2(wx, wz)
	return [Vector3(swing, yaw, twist), bend]


# ==============================================================================
#  BAUTEILE
# ==============================================================================

## Spitz zulaufendes Glied an pivot: beginnt start unterhalb des Drehpunkts und reicht length nach unten.
## radii: (oben, unten). start < 0 legt das Teil stattdessen auf die absolute Höhe -start (z. B. Hals).
func _limb(pivot: Node3D, radii: Vector2, length: float, start: float, mat: Material, s: float, casts_shadow := true) -> MeshInstance3D:
	var key := "cyl_%.3f_%.3f_%.3f" % [radii.x, radii.y, length]
	if not _meshes.has(key):
		var cylinder := CylinderMesh.new()
		cylinder.top_radius = radii.x
		cylinder.bottom_radius = radii.y
		cylinder.height = length
		cylinder.radial_segments = 14
		cylinder.rings = 1
		_meshes[key] = cylinder
	var y := -start - length / 2.0 if start < 0.0 else -(start + length / 2.0)
	var part := _instance(_meshes[key], mat, (Vector3(0.0, y, 0.0) - (_origin(pivot) if start < 0.0 else Vector3.ZERO)) * s, Vector3.ONE * s, casts_shadow)
	pivot.add_child(part)
	return part


## Glied mit Muskelform (figure_meshes.limb) am Gelenk-Drehpunkt; reicht length nach unten.
func _segment(pivot: Node3D, kind: String, radii: Vector2, length: float, mat: Material, s: float) -> MeshInstance3D:
	return _part(pivot, FigureMeshes.limb(kind, radii.x, radii.y, length), mat, Vector3.ZERO, s)


## Geteiltes Mesh (figure_meshes.gd) an pos (Figuren-Koordinaten bzw. lokal an Glied-Gelenken), size skaliert die
## Originalmaße, rot dreht das Teil (Schulterstücke nach außen).
func _part(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3, s: float, size := Vector3.ONE, rot := Vector3.ZERO,
		casts_shadow := true) -> MeshInstance3D:
	var part := _instance(mesh, mat, (pos - _origin(parent)) * s, size * s, casts_shadow)
	part.rotation = rot
	parent.add_child(part)
	return part


## Ellipsoid (Kugel mit Durchmessern size) an pos.
func _ball(parent: Node3D, pos: Vector3, size: Vector3, mat: Material, s: float, casts_shadow := true) -> MeshInstance3D:
	if not _meshes.has("sphere"):
		var sphere := SphereMesh.new()
		sphere.radius = 0.5
		sphere.height = 1.0
		sphere.radial_segments = 16
		sphere.rings = 10
		_meshes["sphere"] = sphere
	var part := _instance(_meshes["sphere"], mat, (pos - _origin(parent)) * s, size * s, casts_shadow)
	parent.add_child(part)
	return part


## Drehpunkt (Oberkörper, Kopf) an der Figuren-Position figure_pos; Kinder geben weiter Figuren-Koordinaten an.
static func _pivot(parent: Node3D, pivot_name: String, figure_pos: Vector3, s: float) -> Node3D:
	var pivot := Node3D.new()
	pivot.name = pivot_name
	pivot.position = (figure_pos - _origin(parent)) * s
	pivot.set_meta("figure_origin", figure_pos)
	parent.add_child(pivot)
	return pivot


## Figuren-Koordinate eines Drehpunkts (Glied-Gelenke und die Figur selbst: Ursprung).
static func _origin(node: Node) -> Vector3:
	return node.get_meta("figure_origin", Vector3.ZERO)


static func _instance(mesh: Mesh, mat: Material, pos: Vector3, scale: Vector3, casts_shadow: bool) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = mat
	part.position = pos
	part.scale = scale
	if not casts_shadow:
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return part


## Loft-Mesh als Körperteil (Koordinaten des Meshes = Figuren-Koordinaten).
static func _add_multi(parent: Node3D, mesh: ArrayMesh, materials: Array, s: float) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.scale = Vector3.ONE * s
	part.position = -_origin(parent) * s
	part.material_override = materials[0]
	parent.add_child(part)
	return part
