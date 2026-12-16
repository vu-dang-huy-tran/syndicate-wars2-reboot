extends RefCounted
## marks.gd – Spuren des Kampfes als Decals: Einschusslöcher (Wände, Straßen, Gehwege), glühende Brandspuren von
## Lasern und Plasma, Glasrisse und Scherben, Blutspritzer (fliegende Tropfen, roter Nebel, Flecken am Boden und
## an Wänden dahinter, Austrittsstreifen), Blutlachen unter Toten, Fontänen aus Stümpfen und die Tropfspur eines
## Verwundeten. Die Spuren bleiben liegen; erst wenn sehr viele zusammenkommen, blenden die ältesten aus (Leistung).
## Im Regen läuft Blut im Freien aus und wäscht weg (Config.BLOOD_RAIN_WASH, Abschnitt AUSWASCHEN IM REGEN).

const Fx = preload("res://scripts/combat/fx.gd")
const Config = preload("res://scripts/config.gd")
const Terrain = preload("res://scripts/world/terrain.gd")

## LEISTUNG (Stufe 1, 2026-10-26): 150 statt 500 (Brandflecken, Glasrisse; Kugellöcher setzt impacts.gd mit eigenem Pool).
const MAX_HOLES := 150
## Blut ist das Hauptmittel dieses Spiels, nicht die Beigabe: Die Grenze liegt bewusst hoch, und weil die
## Spuren dauerhaft sind (BLOOD_LIFETIME), füllt sich ein Schauplatz über ein Gefecht hinweg wirklich auf.
## Aufgeräumt wird nicht von der Zeit, sondern von der Müllabfuhr. Der Deckel steht in config.gd, weil er
## mit dem Cluster-Limit in project.godot zusammenhängt.
const MAX_BLOOD := Config.BLOOD_DECAL_MAX
## BLUTLACHEN UNTER TOTEN haben seit Stufe 1 ein EIGENES Budget: Mit dem kleinen Fleckendeckel (BLOOD_DECAL_MAX 150) hätte ein
## Minigun-Gefecht die Lachen schon nach Sekunden verdrängt – sie sind aber das, was von einem Gefecht stehen bleiben soll.
const MAX_POOLS := Config.BLOOD_POOL_MAX
## WIEDERVERWENDUNG: Ein verdrängtes Blut-Decal blendet weiter weich aus, wird danach aber nicht freigegeben, sondern
## unsichtbar geparkt (_blood_spare) und für den nächsten Fleck wiederbenutzt – im langen Gefecht wächst so die Zahl der
## Knoten nicht mehr (gemessen vorher: +614 Decals, Knoten 93.160 -> 95.198). Höchstens SPARE_MAX liegen bereit.
const SPARE_MAX := 64
## Wie weit hinter dem Getroffenen noch eine Wand gesucht wird, die etwas abbekommt. War 2,5 m – damit
## blieben die meisten Wände sauber, weil in einer 6 m breiten Straße fast nie jemand direkt davor steht.
const WALL_REACH := 7.0
## GELÄNDE: Liegt der Bezugspunkt eines Bodenflecks (Füße, Explosionsmitte) höchstens so weit neben dem Boden, folgt
## jeder Fleck dem Hang – Höhe und Neigung an SEINER Stelle (_slope_spot). Die Decals sind nur 0,3 m dick: Zwei Meter
## neben den Füßen liegt der Boden am Hang schon 0,4 m höher oder tiefer, flach gelegt träfen sie dort nichts.
const GROUND_SNAP := 0.5
## Gemessen: Mit 2 bis 5 Flecken je Wand und drei Strahlen kamen rund 25 Decals auf EINEN Treffer – damit
## wäre die alte Obergrenze nach 18 Treffern voll gewesen. Seit der Deckel bei 1400 liegt, dürfen es 2 bis 4 sein.
const WALL_SPLATS := Config.BLOOD_WALL_SPLATS
const WALL_SPREAD := 0.7              # so weit streuen sie um den Einschlag (Meter)
const HOLE_LIFETIME := INF   # Spuren bleiben dauerhaft
const BLOOD_LIFETIME := INF
const BLOOD_COLOR := Color(0.72, 0.02, 0.03)
const BLOOD_GLOW := 0.2   # leichtes Eigenleuchten: bleibt auch nachts im Neonlicht rot
## BLUT GLÄNZT (Regennacht Teil 3, Config.BLOOD_GLOSS). Ein Blut-Decal änderte bisher nur Farbe und Eigenleuchten des Bodens –
## die Lache war so matt wie der Asphalt unter ihr. Jetzt trägt jedes Blut-Decal eine ORM-Textur und eine Normalen-Textur
## aus seiner eigenen Form (Wulst am Rand, leicht wellige Oberfläche): Lachen, Spritzer und Schleifspuren fangen das Licht.
## Auf Fahrbahn und Gehweg zählt das Blut für die Lichtspuren als Pfütze (street_gloss.gdshaderinc, GLOSS_SLICK): trocken
## eine weiche, schwächere Spur der Laterne, nass schmal und kräftig. Die Texturen entstehen beim Vorwärmen (_ensure), mit
## Schalter aus gar nicht.
## DIE ORM-TEXTUR IST FÜR ALLE FLÄCHEN DIESELBE UND HARMLOS (Nacharbeit 12.11.): Ein Decal mischt Rauheit und Metall in JEDE
## Fläche unter sich – Innenböden, Möbel, Leichen, Müll. Die rechnen ihr Glanzlicht mit GGX (Config.TOON_SPECULAR ist aus);
## mit Rauheit 0,06 bis 0,22 und Metall 0,4 lag dessen Spitze unter einer Laterne beim Hundertfachen der Glow-Schwelle.
## Darum: Rauheit überall Config.BLOOD_GLOSS_ROUGH (nicht unter etwa 0,5), Metall nur als schwache KENNUNG. Dass Blut auf
## der Straße glatt ist und mit dem Regen glatter wird, rechnet allein der Straßen-Shader – aus der Kennung und SEINER
## Nässe. Blut im Haus, im Keller und an Wänden ändert sich mit dem Wetter also nicht (kein set_wetness mehr).
const GLOSS_BUMP := 2.6                  # Höhe -> Neigung (Image.bump_map_to_normal_map): Randwulst rund 40°
const GLOSS_WAVE := 0.03                 # Wellen auf der Fläche (Anteil der Höhe); 0,16 sah aus wie zerknittertes Tuch
## KENNUNG für die Lichtspuren der Straße im Metall-Kanal (die Straße selbst hat nie Metall): BASE + SPAN x Stärke auf
## trockener Straße (Config.BLOOD_GLOSS_SLICK). street_gloss.gdshaderinc liest sie zurück (GLOSS_SLICK_CODE = beide Werte
## mal 0,93, so viel deckt ein Decal in der Mitte). Bewusst klein: Auf Flächen mit GGX hebt Metall F0 (Rot 0,04 -> rund 0,12).
const GLOSS_CODE_BASE := 0.06
const GLOSS_CODE_SPAN := 0.10
## BLUT WÄSCHT IM REGEN AUS (Config.BLOOD_RAIN_WASH; Zeiten und Stärken dort). Jedes Blut-Decal im Freien trägt einen Stand
## (Meta &"mk_w", Klasse Wash): Fortschritt t von 0 (frisch) bis 1 (weg). weather._process ruft bei Regen wash_step; das zählt
## die Regenzeit (_wash_clock) und schreibt in Zeitscheiben fort (WASH_RATE Flecken je Sekunde, nie alle in einem Bild).
## Aus t folgen
##   - die TEXTURSTUFE: 0 Original, 1 schmaler wässriger Hof, 2 breiter Hof um einen dünneren Kern, 3 blasser Schleier,
##     zum Rand hin mit Löchern. Der Kern bleibt stehen, der RAND wandert – das liest sich als Verlaufen (das ganze Decal
##     größer zu ziehen liest sich als „Fleck wird größer“). Die Fassungen entstehen beim Vorwärmen (_ensure_wash).
##   - stufenlos dazwischen: die Größe (nur wenig, Config.BLOOD_WASH_GROW), die Farbdeckung (albedo_mix – der Glanz hängt
##     am Alpha der Textur und bleibt: verdünntes Blut spiegelt wie Wasser), das Eigenleuchten und zuletzt modulate.a.
## Ob ein Fleck im Freien liegt, entscheidet _exposed EINMAL je Blut-Ereignis beim Anlegen – keine Strahlen je Bild.
const WASH_RAIN_MIN := 0.15              # Regenstärke, ab der es wäscht (das Ein- und Ausblenden des Regens zählt nur anteilig)
const WASH_RATE := 240.0                 # Zeitscheibe: so viele Flecken je Sekunde (150 + 48 Decals: eine Runde in rund 0,8 s) …
const WASH_BATCH := 24                   # … und nie mehr als so viele in einem Bild
const WASH_STAGE_1 := 0.06               # Fortschritt, ab dem der schmale Hof gilt (4,5 s voller Regen bei 75 s Gesamtzeit)
const WASH_STAGE_2 := 0.16               # … der breite Hof (12 s)
const WASH_STAGE_3 := 0.55               # … der Schleier (41 s). Über Config.BLOOD_WASH_CORPSE_HOLD halten: Leichenlachen bleiben Hof
const WASH_SPREAD_END := 0.30            # bis hier läuft der Fleck auseinander (22 s)
const WASH_VEIL_AT := 0.65               # ab hier blendet alles aus (modulate.a), bei 1,0 ist der Fleck weg
const WASH_GLOW_END := 0.85              # Eigenleuchten: voll bis WASH_SPREAD_END, von dort bis hier auf null (modulate.a wirkt nicht darauf)
const WASH_GLOW_VEIL := 0.1              # der Schleier leuchtet höchstens so stark (BLOOD_GLOW ist 0,2)
## VERWASCHENE TEXTUREN (_wash_textures). Die Form steht um 1/WASH_PAD verkleinert in der Mitte, das Decal wird beim Tausch
## um WASH_PAD größer (der Fleck bleibt, wo er war) – in den Rand läuft das Blut aus. Streifen und Schlieren brauchen längs
## weniger Rand (WASH_PAD_LONG: so ist er in Metern rundum etwa gleich breit). WASH_EDGE: über diesen Anteil der Kante läuft
## jede verwaschene Textur am Bildrand auf null aus (sonst sähe man das Decal-Rechteck).
const WASH_PAD := 2.0
const WASH_PAD_LONG := 1.25
const WASH_EDGE := 0.08
const WASH_NARROW := 0.4                 # schmaler Hof (Stufe 1) als Anteil des breiten (Config.BLOOD_WASH_HALO)
const WASH_POOL_HALO := 0.7              # Lachen sind groß: ihr Hof im Verhältnis schmaler (rund 50 cm an einer 2,5-m-Lache)
const WASH_LOBE := 0.3                   # Lappen des Hofs: Wellenlänge als Anteil der Formgröße
const WASH_HALO_ALPHA := Vector2(0.50, 0.55)   # Deckkraft des Hofs in Stufe 1 / Stufe 2 (innen, nach außen dünner)
const WASH_CORE_THIN := Vector2(0.62, 0.92)    # Kern in Stufe 2: Deckkraft, wo er schon dünn gewaschen ist / wo er noch steht
const WASH_GLOW_RED := 0.5               # Leuchttextur: Grün und Blau so weit zurückgenommen (im Dunkeln bleibt der Hof rot statt violett)
const WASH_VEIL_ALPHA := Vector2(0.10, 0.70)   # Schleier (Stufe 3): Deckkraft in seinen Löchern / an der dichtesten Stelle
const WASH_RELIEF := 0.4                 # Randwulst der Stufe 1 (Anteil von GLOSS_BUMP; ab Stufe 2 ist der Film flach)
## FARBWEG. Nicht heller werden, sondern kühler: Helles Rot kippt nach AgX ins Orange, neutrales Grau wird sandbraun.
## Darum sinkt der Rotwert (0,72 -> 0,62 -> 0,50), Blau steigt etwas stärker als Grün (Richtung Krapprot, weg von Orange),
## und Rot bleibt mindestens 2,9-mal so groß wie Blau und Grün (kein Grau). Blau nicht höher: Im bläulichen Nachtlicht
## abseits der Laternen wurde der Hof mit 0,16 violett (erste Bildreihe) – verdünntes Blut soll rot bleiben.
const WASH_TINT_1 := Color(0.62, 0.09, 0.11)   # wässriges Rot (Hof)
const WASH_TINT_2 := Color(0.50, 0.15, 0.17)   # blasser Schleier
const WASH_VARY := Vector2(0.8, 1.25)    # Tempo je Fleck (aus dem Ort gehasht: nicht alle verschwinden im selben Augenblick)
const WASH_PUDDLE_RATE := 1.3            # in einer Pfütze so viel schneller
const WASH_POOL_RATE := 0.7              # Lachen: viel Blut, wäscht langsamer (weg nach rund 107 s statt 75)
const WASH_WALL_RATE := 0.5              # Wandspritzer: der Regen trifft die Wand nur schräg
const WASH_WALL_GROW := 0.4              # … und dort läuft es kaum auseinander (Anteil von Config.BLOOD_WASH_GROW)
const WASH_ROOF_REACH := 55.0            # Strahl aus dem Himmel: mindestens so hoch über dem Fleck (Oberkante der Regen-Höhenkarte) …
const WASH_SKY := 400.0                  # … und nie unter dieser Höhe (über jedem Turm: der Strahl soll im Freien beginnen)
## Vordach-Erkennung (Vordächer haben keine Kollision): flache BoxMesh-Platte, deren Unterkante WASH_SLAB_BAND über dem
## Fleck liegt, höchstens WASH_SLAB_THICK dick, schmale Kante mindestens WASH_SLAB_SPAN.x (Vordächer 1,6 / 1,9 / 2,4 m tief,
## 0,22 dick; Marktdach 2,9 × 0,15; Türmarkise gedreht 1,28 × 0,41), lange Kante höchstens WASH_SLAB_SPAN.y.
const WASH_SLAB_BAND := Vector2(2.0, 5.5)
const WASH_SLAB_THICK := 0.45
const WASH_SLAB_SPAN := Vector2(1.0, 80.0)
const WASH_PROBE_MS := 500               # so lange gilt eine Probe am selben Ort weiter (Dauerfeuer auf eine Figur)
const WASH_PROBE_KEEP := 32              # so viele geprüfte Orte merkt sich _wash_probe höchstens (Ruckler 2026-11-16)
const WASH_NOISE_SEED := 7301            # FastNoiseLite der Lappen und Löcher (eigenes Rauschen, kein Stadt-Würfel)
const PUDDLE_N := 128                    # Kantenlänge des abgelesenen Pfützenfelds
const PUDDLE_TILE := 20.0                # = street_surface.gdshader: texture(puddle_tex, p / 20.0)
## Innenböden liegen auf Sichtebene 2 (building_interiors._set_interior_layer): Mit cull_mask 1 war in
## aufgeschnittenen Gebäuden JEDER Blutfleck unsichtbar – das Decal traf nur die Stadt auf Ebene 1.
## KELLER (Plan „Keller, Kellereingänge, Tunnel und Brücken“): auch auf dem Untergrund (Config.UNDERGROUND_VISUAL_LAYER) –
## Böden, Hülle und Möbel der Kellerebenen liegen dort.
const DECAL_LAYERS := 1 | (1 << (Config.INTERIOR_VISUAL_LAYER - 1)) | (1 << (Config.UNDERGROUND_VISUAL_LAYER - 1))

static var _res := {}
static var _holes: Array[Decal] = []
static var _blood: Array[Decal] = []
static var _pools: Array[Decal] = []
static var _blood_spare: Array[Decal] = []
## Mengenregler (F10, 0..4): skaliert Tropfenzahl, Fleckengröße und Lachen; 0 = kein Blut.
static var blood_amount := Config.BLOOD_AMOUNT
static var mist_enabled := Config.BLOOD_MIST
## Blut glänzt (siehe GLOSS_BUMP): Schalter zur Laufzeit (set_gloss).
static var gloss_enabled := Config.BLOOD_GLOSS
## Blut wäscht im Regen aus (siehe WASH_*): Schalter zur Laufzeit (set_wash), Regenuhr, Zeitscheibe, Ringzeiger.
static var wash_enabled := Config.BLOOD_RAIN_WASH
static var _wash_clock := 0.0            # aufgelaufene Regenzeit in Sekunden VOLLEN Regens
static var _wash_due := 0.0              # Guthaben der Zeitscheibe (Flecken)
static var _wash_ring := 0               # Ringzeiger über _blood, dann _pools
static var _wash_now := false            # gilt für alle Decals des laufenden Blut-Ereignisses (_wash_probe)
## Zuletzt geprüfte Orte (_wash_probe), älteste vorn: je Eintrag [Zeit in ms, Ort, im Freien?]. Ruckler 2026-11-16: mehrere
## statt eines – bei einer Explosion wechseln die Blut-Ereignisse zwischen den Opfern hin und her.
static var _probes: Array = []
## VORMERKEN (Ruckler 2026-11-16, Messlauf mit Stoppuhren im Speicher): Im Bild einer Explosion mit zwei bis vier Toten liefen
## bis zu 20 Blut-Ereignisse auf einmal – die meisten nicht über combat, sondern direkt aus gore.gd (Blut je abgerissenem Glied,
## Blutring beim Zerfetzen, Lachen unter Teilen): 3,5–5 ms von 10–16 ms Skriptzeit dieses einen Bilds. Hängt jemand eine Senke ein
## (queue_sink, combat.setup), geben blood_hit, blood_death, blood_burst und blood_pool ihre Werte nur dorthin weiter;
## combat._drain_blood arbeitet sie in den nächsten Bildern in der Reihenfolge der Aufrufe über run_queued ab. Es entfällt
## nichts und es wird nichts ausgedünnt (Ort, Richtung, Stärke, Budget wie gerufen; Würfe, Deckel und Vordach-Probe fallen
## beim Abarbeiten). Ohne Senke läuft alles sofort wie früher. blood_spurt (liefert den Knoten), Tropfspur und Schleifspuren
## bleiben sofort.
const Q_HIT := 0
const Q_DEATH := 1
const Q_BURST := 2
const Q_POOL := 3
static var queue_sink := Callable()      # func(kind: int, args: Array) – args[0] ist immer der Elternknoten
static var _direct := false              # run_queued läuft: jetzt wirklich ausführen
## Pfützenmaske der Straße als Byte-Feld (PUDDLE_N²). Hängt nur an Config.CITY_SEED (const) – release() lässt es stehen.
static var _puddles := PackedByteArray()
## Messwert für Prüfläufe: so lange hat _ensure_wash zuletzt gebraucht (Mikrosekunden).
static var wash_build_usec := 0
## Verwaschene Texturen dauerhaft im Decal-Atlas halten (_wash_hold). AUS: Gemessen 12.11. (ec01, Einzelabschüsse im
## 10-s-Abstand, je rund 40 Bilder mit Erstnutzung einer Textur) kostet der Neuaufbau des Atlas ohne Halter im Mittel
## +0,4 bis +1,0 ms in diesem einen Bild, das längste solche Bild lag bei 13,6 / 14,7 ms (p95 aller Bilder 13,3 / 13,8) –
## kein Ruck. Mit Haltern +0,0 ms, dafür 63 Texturen mehr dauerhaft im Atlas. Erst einschalten, wenn doch einer auffällt.
static var wash_hold := false
## Lebende Partikelknoten je Sorte – jeder ist ein eigener Draw-Call, darum gedeckelt (Config.BLOOD_*_MAX).
static var _spray_live := 0
static var _mist_live := 0
static var _spurt_live := 0


## Stand eines Blut-Decals im Regen (Meta &"mk_w"; nur Decals im Freien tragen ihn).
class Wash:
	var t := 0.0                 # Fortschritt: 0 frisch .. 1 weg
	var seen := 0.0              # Stand von _wash_clock beim letzten Besuch
	var rate := 1.0              # Tempo (Pfütze schneller, Lache und Wand langsamer, je Fleck verschieden)
	var grow := 1.2              # Endfaktor der Größe (Config.BLOOD_WASH_GROW)
	var base := Vector2.ZERO     # Breite / Länge vor dem Regen
	var pad := Vector2.ONE       # Rand der verwaschenen Textur (WASH_PAD), sobald eine aufliegt
	var tex: Texture2D = null    # Original-Textur (Schlüssel zu _res["wash"]); null = im Regen noch nicht besucht
	var stage := 0               # 0 Original, 1 schmaler Hof, 2 breiter Hof, 3 Schleier
	var body_id := 0             # Lache: die Leiche darüber (Instanz-ID), 0 = keine


## Einschussloch an einer Wand oder auf dem Boden (normal = Oberflächen-Normale).
## SEIT 2026-10-07 NICHT MEHR VON combat._bullet BENUTZT: Kugellöcher setzt impacts.gd (klein, dunkel, ohne hellen Rand, fester Pool
## mit Ausblenden). Die 26–38 cm großen Ringe hier lasen sich auf nassem Asphalt als lila Seifenblasen.
static func bullet_hole(parent: Node3D, pos: Vector3, normal: Vector3) -> void:
	_ensure()
	# Größer und mit voller Deckkraft: Bei dieser Kamera war ein 16-cm-Loch mit 80 % Alpha auf gemustertem
	# Asphalt schlicht nicht zu sehen.
	var decal := _decal(parent, pos, normal, randf_range(0.26, 0.38), _res["hole"], _holes, MAX_HOLES, HOLE_LIFETIME)
	decal.modulate = Color(1, 1, 1, randf_range(0.95, 1.0))


## Brandspur (Laser, Plasma, Graviton): dunkler Fleck, dessen Rand kurz orange glüht.
static func scorch_mark(parent: Node3D, pos: Vector3, normal: Vector3, size: float, glow := Color(1.0, 0.45, 0.1)) -> void:
	_ensure()
	var decal := _decal(parent, pos, normal, size * randf_range(0.85, 1.15), _res["burn"], _holes, MAX_HOLES, HOLE_LIFETIME)
	decal.texture_emission = _res["burn_glow"]
	decal.emission_energy = 3.0
	decal.modulate = Color(glow.r, glow.g, glow.b, 1.0).lerp(Color.WHITE, 0.4)
	var tween := decal.create_tween()
	tween.tween_property(decal, "emission_energy", 0.0, 2.5).set_ease(Tween.EASE_OUT)
	tween.tween_callback(func() -> void: decal.modulate = Color.WHITE)


## Treffer an einer Figur: Tropfen fliegen in Schussrichtung, ein roter Nebelstoß steht kurz am Einschlag,
## Flecken landen am Boden dahinter, bei kräftigen Treffern ein Austrittsstreifen – und Spritzer an einer
## Wand, wenn eine nah genug ist. strength ~ Schaden (mehr Blut bei starken Treffern).
static func blood_hit(parent: Node3D, pos: Vector3, dir: Vector3, ground_y: float, strength: float) -> void:
	var scale := clampf(blood_amount, 0.0, 4.0)
	if scale <= 0.0:
		return
	if _queued(Q_HIT, [parent, pos, dir, ground_y, strength]):
		return   # vorgemerkt (Ruckler 2026-11-16, siehe queue_sink)
	_ensure()
	_wash_probe(parent, Vector3(pos.x, ground_y, pos.z))
	var boost := clampf(scale, 0.3, 2.5)
	var size_k := 0.85 + 0.15 * scale
	var flat := _flat(dir)
	var amount := clampf(strength / 10.0, 0.5, 3.0)
	# Tropfen und Nebel
	_spray(parent, pos, (flat + Vector3.UP * 0.35).normalized(), int((8 + amount * 8) * boost), 0.9)
	_mist(parent, pos + Vector3.UP * 0.05, flat, int(5 + amount * 3), false)
	# Flecken am Boden hinter der Figur. Gedeckelt bei 10: Bei Regler 4 und amount 3 wären es sonst 19, und mit
	# Streifen und Wand (bis 12) über 30 Decals je Treffer – eine Minigun (6,7 Treffer/s) hätte MAX_BLOOD in
	# 7 s voll und hielte ~130 verdrängte Flecken zusätzlich im Ausblenden. Beim Standardregler (2,2) ändert
	# der Deckel nichts (Höchstwert dort: 10); die Größe (size_k) wächst mit dem Regler weiter.
	var slope := _on_slope(Vector3(pos.x, ground_y, pos.z))
	for i in mini(int(1 + amount * 1.5 * scale), 10):
		var spot := Vector3(pos.x, ground_y, pos.z) + flat * randf_range(0.3, 1.6 + amount * 0.6) \
			+ flat.cross(Vector3.UP) * randf_range(-0.7, 0.7)
		_blood_glow(_decal(parent, _slope_spot(spot, slope), _slope_normal(spot, slope),
			randf_range(0.35, 0.8) * (0.7 + amount * 0.3) * size_k,
			_res["splats"].pick_random(), _blood, MAX_BLOOD, BLOOD_LIFETIME, true))
	# Austrittsstreifen: der Schwall, der hinten rausgeht, zieht einen Strich über den Boden
	if Config.BLOOD_STREAK and amount >= 0.6:
		_streak(parent, Vector3(pos.x, ground_y, pos.z) + flat * 0.35, flat, 0.22 + 0.10 * amount, 1.0 + 0.6 * amount)
	_wall_splatter(parent, pos, flat, amount)


## Tod einer Figur: ein dicker Schwall Tropfen, viel Nebel, zwei große Flecken neben dem Körper und Wände dahinter.
static func blood_death(parent: Node3D, pos: Vector3, dir: Vector3, ground_y: float, _strength: float) -> void:
	var scale := clampf(blood_amount, 0.0, 4.0)
	if scale <= 0.0:
		return
	if _queued(Q_DEATH, [parent, pos, dir, ground_y, _strength]):
		return   # vorgemerkt (Ruckler 2026-11-16, siehe queue_sink)
	_ensure()
	_wash_probe(parent, Vector3(pos.x, ground_y, pos.z))
	var boost := clampf(scale, 0.3, 2.5)
	var size_k := 0.85 + 0.15 * scale
	var flat := _flat(dir)
	_spray(parent, pos, (flat + Vector3.UP * 0.5).normalized(), int(30 * boost), 1.1)
	_mist(parent, pos + Vector3.UP * 0.1, flat, 12, false)
	var side := flat.cross(Vector3.UP)
	var slope := _on_slope(Vector3(pos.x, ground_y, pos.z))
	for s: float in [-1.0, 1.0]:
		var spot := Vector3(pos.x, ground_y, pos.z) + side * s * 0.5 + flat * randf_range(-0.2, 0.4)
		_blood_glow(_decal(parent, _slope_spot(spot, slope), _slope_normal(spot, slope), randf_range(0.5, 0.9) * size_k,
			_res["splats"].pick_random(), _blood, MAX_BLOOD, BLOOD_LIFETIME, true))
	_wall_splatter(parent, pos, flat, 2.0)


## Blut an der Wand hinter dem Getroffenen. Gesucht wird nicht nur GERADEAUS: Ein Schuss, der jemanden
## streift, spritzt fächerförmig, und in einer Straße steht die nächste Wand meistens schräg dahinter.
## Drei Strahlen decken das ab, ohne dass es teuer wird – und getroffen wird nur, was senkrecht steht
## (absf(normal.y) < 0.5), sonst klebte das Blut an Decken und Gehwegplatten.
static func _wall_splatter(parent: Node3D, pos: Vector3, flat: Vector3, amount: float) -> void:
	var size_k := 0.85 + 0.15 * clampf(blood_amount, 0.0, 4.0)
	var space := parent.get_world_3d().direct_space_state
	var side := flat.cross(Vector3.UP)
	var hit_walls: Array = []
	for spread: float in [0.0, 0.55, -0.55]:
		var dir := (flat + side * spread).normalized()
		var query := PhysicsRayQueryParameters3D.create(pos, pos + dir * WALL_REACH, 2)  # Layer Gebäude
		var wall := space.intersect_ray(query)
		if wall.is_empty() or absf(wall["normal"].y) >= 0.5:
			continue
		var at: Vector3 = wall["position"]
		var doppelt := false
		for other: Vector3 in hit_walls:
			doppelt = doppelt or other.distance_to(at) < 0.6
		if doppelt:
			continue
		hit_walls.append(at)
		var count := randi_range(WALL_SPLATS.x, WALL_SPLATS.y)
		var normal: Vector3 = wall["normal"]
		var tangent := normal.cross(Vector3.UP).normalized()
		if tangent.length_squared() < 0.01:
			tangent = Vector3.RIGHT
		for i in count:
			# Um den Einschlag streuen, nach unten stärker: Blut läuft
			var spot := at + tangent * randf_range(-WALL_SPREAD, WALL_SPREAD) \
				+ Vector3.UP * randf_range(-WALL_SPREAD * 1.4, WALL_SPREAD * 0.6)
			_blood_glow(_decal(parent, spot, normal,
				randf_range(0.3, 0.85) * (0.7 + amount * 0.25) * size_k, _res["splats"].pick_random(),
				_blood, MAX_BLOOD, BLOOD_LIFETIME, true))


## Blutlache unter einer toten Figur: breitet sich langsam aus und bleibt liegen, auch wenn die Leiche entfernt wird.
## size_range = voller Durchmesser (Meter), grow = Sekunden bis dahin; kleine Werte für abgetrennte Teile.
static func blood_pool(parent: Node3D, body: Node3D, center: Vector3, size_range := Config.BLOOD_POOL_SIZE,
		grow := Config.BLOOD_POOL_GROW) -> void:
	var scale := clampf(blood_amount, 0.0, 4.0)
	if scale <= 0.0:
		return
	if _queued(Q_POOL, [parent, body, center, size_range, grow]):
		return   # vorgemerkt (Ruckler 2026-11-16, siehe queue_sink)
	_ensure()
	_wash_probe(parent, center)
	# am Hang in der Neigung des Bodens: die Lache wächst auf 2–3 m, flach gelegt träfe ihr Rand den Hang nicht mehr
	var decal := _decal(parent, center, _slope_normal(center, _on_slope(center)), 0.35, _res["pool"], _pools,
		MAX_POOLS, INF, true)
	_blood_glow(decal)
	if decal.has_meta(&"mk_w"):
		var wash: Wash = decal.get_meta(&"mk_w")
		wash.rate *= WASH_POOL_RATE   # viel Blut: braucht im Regen länger
		if body != null and is_instance_valid(body):
			wash.body_id = body.get_instance_id()   # solange die Leiche darin liegt, bleibt ein wässriger Hof (_wash_decal)
	# Nahprüfung 26.10.: 0,5 m Höhe färbte die liegende Leiche selbst mit rot ein (Rumpf und Kopf verschwanden in der
	# Lache) – 0,14 m reicht für Bodenfugen und Bordstein-Kanten, der Körper liegt darüber
	decal.size.y = 0.14
	var full := randf_range(size_range.x, size_range.y) * clampf(0.6 + 0.2 * scale, 0.6, 1.2)
	var tween := decal.create_tween()
	decal.set_meta(&"mk_tw", tween)   # bei Wiederverwendung abbrechen (_reset_decal)
	tween.tween_property(decal, "size", Vector3(full, 0.14, full), grow).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)


## Explosionstod / Zerfetzen: ein Ring aus Tropfen fliegt in alle Richtungen, breiter Nebel, Flecken rund um
## das Zentrum und Spritzer an einer zufälligen Wand. budget < 1 drosselt alles (mehrere Tote zugleich).
static func blood_burst(parent: Node3D, center: Vector3, radius: float, amount: float, budget := 1.0) -> void:
	var scale := clampf(blood_amount, 0.0, 4.0)
	if scale <= 0.0 or budget <= 0.0:
		return
	if _queued(Q_BURST, [parent, center, radius, amount, budget]):
		return   # vorgemerkt (Ruckler 2026-11-16, siehe queue_sink)
	_ensure()
	_wash_probe(parent, center)
	var boost := clampf(scale, 0.3, 2.5)
	var size_k := 0.85 + 0.15 * scale
	# Die Knotenskalierung setzt den Ringradius (Welt-Koordinaten: Emissionsorte und Geschwindigkeiten
	# wachsen mit, die gezeichnete Tropfengröße nicht – die kommt aus scale_min/max des Materials).
	# Zählt wie _spray gegen BLOOD_SPRAY_MAX: Auch der Ring ist ein Tropfen-Knoten, und mehrere Explosionstote
	# zugleich liefen sonst am Deckel vorbei.
	if _spray_live < Config.BLOOD_SPRAY_MAX:
		var burst := Fx._one_shot(parent, center + Vector3.UP * 0.4, mini(int(40 * boost * budget), 90), 1.2,
			_res["burst_pm"], _res["drop_mesh"], radius * 0.4, 1.0)
		_spray_live += 1
		burst.tree_exiting.connect(func() -> void: _spray_live -= 1)
	_mist(parent, center + Vector3.UP * 0.5, _random_flat(), int(14 * budget), true)
	var slope := _on_slope(center)
	for i in int((6 + 4 * amount) * budget):
		var spot := center + _random_flat() * randf_range(0.6, maxf(radius, 0.7))
		_blood_glow(_decal(parent, _slope_spot(spot, slope), _slope_normal(spot, slope), randf_range(0.4, 0.9) * size_k,
			_res["splats"].pick_random(), _blood, MAX_BLOOD, BLOOD_LIFETIME, true))
	_wall_splatter(parent, center + Vector3.UP * 1.0, _random_flat(), 2.5)


## Fontäne aus einem Stumpf: läuft seconds lang unter holder (Ragdoll-Teil) an offset in Richtung dir, dann
## versiegt sie und der Knoten räumt sich selbst weg. offset und dir liegen im LOKALEN Raum von holder (der
## Strahl dreht sich mit dem Teil, wie es aus einem Stumpf muss – eine Weltrichtung vorher mit
## holder.global_basis.inverse() umrechnen). Die Tropfen selbst fliegen in Welt-Koordinaten (local_coords
## aus), damit sie liegen bleiben, wo sie waren, wenn das Teil weiterfliegt. null, wenn schon zu viele laufen.
static func blood_spurt(holder: Node3D, offset: Vector3, dir: Vector3, seconds: float) -> GPUParticles3D:
	var scale := clampf(blood_amount, 0.0, 4.0)
	if scale <= 0.0 or _spurt_live >= Config.BLOOD_SPURT_MAX:
		return null
	_ensure()
	var boost := clampf(scale, 0.3, 2.5)
	var particles := Fx._emitter(holder, mini(int(26 * boost), 60), 0.55, _res["spurt_pm"], _res["drop_mesh"], 1.0)
	particles.local_coords = false
	particles.position = offset
	particles.basis = _aim(dir)
	_spurt_live += 1
	particles.tree_exiting.connect(func() -> void: _spurt_live -= 1)
	var tween := particles.create_tween()
	tween.tween_interval(seconds)
	tween.tween_callback(func() -> void: particles.emitting = false)
	tween.tween_interval(0.8)
	tween.tween_callback(particles.queue_free)
	return particles


## Ein Tropfen der Blutspur eines Verwundeten (walker.gd ruft das alle BLOOD_TRAIL_SPACING Meter).
static func blood_trail_drop(parent: Node3D, pos: Vector3, ground_y: float) -> void:
	var scale := clampf(blood_amount, 0.0, 4.0)
	if scale <= 0.0:
		return
	_ensure()
	_wash_probe(parent, Vector3(pos.x, ground_y, pos.z))
	var size_k := 0.85 + 0.15 * scale
	var spot := Vector3(pos.x + randf_range(-0.15, 0.15), ground_y, pos.z + randf_range(-0.15, 0.15))
	var slope := _on_slope(Vector3(pos.x, ground_y, pos.z))
	_blood_glow(_decal(parent, _slope_spot(spot, slope), _slope_normal(spot, slope), randf_range(0.12, 0.28) * size_k,
		_res["splats"].pick_random(), _blood, MAX_BLOOD, BLOOD_LIFETIME, true))


## Schleifspur von from nach to (Leiche geschleift, Körperteil gerutscht): ein Streifen, dicht bei from,
## der zu to hin ausfranst.
static func blood_streak(parent: Node3D, from: Vector3, to: Vector3, width: float) -> void:
	var scale := clampf(blood_amount, 0.0, 4.0)
	if scale <= 0.0:
		return
	_ensure()
	_wash_probe(parent, from)
	var along := Vector3(to.x - from.x, 0.0, to.z - from.z)
	var length := along.length()
	if length < 0.05:
		return
	_streak(parent, from, along / length, width * (0.85 + 0.15 * scale), length)


## SCHLEIFSPUR einer gezogenen Leiche (corpse_haul._smear, Nutzer 2026-10-12: „die Blutspur sieht noch zu gleichmäßig aus“). Anders
## als blood_streak (EIN Tropfenumriss, vorn breit, hinten spitz – aneinandergereiht eine Kette gleicher Tropfen) eine von vier
## Schliere-Varianten ohne Spitze, mit unruhiger Kante, Längsschlieren und Lücken; die Enden laufen weich aus, damit
## aufeinanderfolgende Stücke ineinander übergehen. Zufällige Variante, zufällig gespiegelt (Richtung umgedreht).
static func blood_smear(parent: Node3D, from: Vector3, to: Vector3, width: float) -> void:
	var scale := clampf(blood_amount, 0.0, 4.0)
	if scale <= 0.0:
		return
	_ensure()
	_wash_probe(parent, from)
	var along := Vector3(to.x - from.x, 0.0, to.z - from.z)
	var length := along.length()
	if length < 0.05:
		return
	var flat := along / length
	var start := from
	if randf() < 0.5:   # gespiegelt: dieselbe Strecke, von der anderen Seite aufgetragen
		start = Vector3(to.x, from.y, to.z)
		flat = -flat
	var center := start + flat * length * 0.5
	var slope := _on_slope(start)
	var smears: Array = _res["smears"]
	_blood_glow(_decal(parent, _slope_spot(center, slope), _slope_normal(center, slope), width * (0.85 + 0.15 * scale),
		smears.pick_random(), _blood, MAX_BLOOD, BLOOD_LIFETIME, false, flat, length))


## Glasriss (Spinnennetz) auf einer Scheibe, dazu ein paar Splitter. Liefert das Decal (wird beim Zerspringen entfernt).
static func glass_crack(parent: Node3D, pos: Vector3, normal: Vector3) -> Decal:
	_ensure()
	var decal := _decal(parent, pos, normal, randf_range(0.7, 1.0), _res["crack"], _holes, MAX_HOLES, HOLE_LIFETIME)
	decal.texture_emission = _res["glow"][_res["crack"]]
	decal.emission_energy = 0.3
	glass_shards(parent, pos, normal, 6)
	return decal


## Scherben fliegen aus der Wand und regnen glitzernd herab.
static func glass_shards(parent: Node3D, pos: Vector3, normal: Vector3, amount: int) -> void:
	if amount <= 0:
		return
	_ensure()
	var shards := Fx._one_shot(parent, pos + normal * 0.1, amount, 1.4, _res["shard_pm"], _res["shard_mesh"], 1.0, 0.9)
	var out := (normal + Vector3.DOWN * 0.2).normalized()
	shards.global_transform.basis = Basis(Quaternion(Vector3.UP, out))


## Blutspuren und Einschusslöcher in diesem Umkreis verschwinden lassen (Müllfahrzeug). Sie werden nicht
## hart entfernt, sondern ausgeblendet – ein Fleck, der von einem Bild aufs nächste weg ist, fällt auf.
## band begrenzt den flach gerechneten Umkreis nach oben: Ein Wandspritzer im 3. Stock bleibt.
static func clear_around(center: Vector3, radius: float, band := INF, fade := 1.2) -> int:
	var count := 0
	for list: Array in [_blood, _pools, _holes]:
		for decal: Decal in list.duplicate():
			if not is_instance_valid(decal):
				continue
			var at: Vector3 = decal.global_position
			if Vector2(at.x - center.x, at.z - center.z).length() > radius:
				continue
			if band < INF and _band_gap(at, center) > band:
				continue
			list.erase(decal)
			_fade_out(decal, fade)
			count += 1
	return count


## Zähler für die Grafiktafel (F10): Decals und lebende Partikelknoten je Sorte.
static func stats() -> Dictionary:
	return {"blood": _blood.size() + _pools.size(), "blood_max": MAX_BLOOD + MAX_POOLS, "holes": _holes.size(),
		"spray": _spray_live, "mist": _mist_live, "spurt": _spurt_live, "spare": _blood_spare.size()}


## Texturen schon beim Start erzeugen (sonst ruckelt der erste Treffer).
## parent (Ruckler 2026-11-16, Messlauf mit Stoppuhren im Speicher): Die Partikel-Materialien des Bluts übersetzen ihren
## Shader erst, wenn sie zum ERSTEN MAL an einen Partikelknoten gehängt werden – der erste Blutring einer Sitzung kostete
## genau dort 7,5 ms (process_material = burst_pm in Fx._one_shot; Marks.blood_burst 9,6 ms statt 0,5–0,9 ms). Fx.prewarm
## erreicht nur die Materialien in Fx._res. Darum hier jede Sorte einmal mit zwei Teilchen 80 m unter der Stadt (wie
## Fx.prewarm): kein Decal, kein Ton, kein Zufallszug, die Zähler der lebenden Knoten (_spray_live …) bleiben unberührt,
## die Knoten räumen sich nach 0,74 s selbst weg.
static func prewarm(parent: Node3D = null) -> void:
	_ensure()
	if parent == null or not parent.is_inside_tree():
		return
	var pos := Vector3(0.0, -80.0, 0.0)
	for pair: Array in [["spray_pm", "drop_mesh"], ["burst_pm", "drop_mesh"], ["spurt_pm", "drop_mesh"], ["mist_pm", "mist_quad"],
			["mist_wide_pm", "mist_quad"], ["shard_pm", "shard_mesh"]]:
		Fx._one_shot(parent, pos, 2, 0.2, _res[pair[0]], _res[pair[1]], 1.0, 1.0)


## Vorgemerktes Blut-Ereignis jetzt ausführen (combat._drain_blood; kind/args wie von queue_sink erhalten). Ist der
## Elternknoten inzwischen weg, entfällt es (die Decals hingen an ihm); eine inzwischen freigegebene Leiche zählt als keine.
static func run_queued(kind: int, args: Array) -> void:
	var parent = args[0]
	if not is_instance_valid(parent) or not (parent is Node3D) or not (parent as Node3D).is_inside_tree():
		return
	_direct = true
	match kind:
		Q_HIT:
			blood_hit(parent, args[1], args[2], args[3], args[4])
		Q_DEATH:
			blood_death(parent, args[1], args[2], args[3], args[4])
		Q_BURST:
			blood_burst(parent, args[1], args[2], args[3], args[4])
		Q_POOL:
			var body = args[1]
			blood_pool(parent, body if is_instance_valid(body) else null, args[2], args[3], args[4])
	_direct = false


## true = der Aufruf ist an die Senke weitergegeben und läuft später über run_queued
static func _queued(kind: int, args: Array) -> bool:
	if _direct or not queue_sink.is_valid():
		return false
	queue_sink.call(kind, args)
	return true


## Blutglanz zur Laufzeit ein-/ausschalten (Vergleichsläufe, Regler): aus = Decals wie vor Teil 3.
static func set_gloss(on: bool) -> void:
	if on == gloss_enabled:
		return
	gloss_enabled = on
	_refresh_gloss()


static func _refresh_gloss() -> void:
	for list: Array in [_blood, _pools]:
		for decal in list:
			if is_instance_valid(decal):
				_blood_gloss(decal)


## Antrieb des Auswaschens (weather._process, nur bei Regen): Regenzeit weiterzählen und in Zeitscheiben fortschreiben –
## WASH_RATE Flecken je Sekunde, höchstens WASH_BATCH in einem Bild. Jeder Fleck holt beim Besuch nach, was seit seinem
## letzten Besuch an Regenzeit aufgelaufen ist; übersprungene oder doppelt besuchte Einträge (die Listen ändern sich
## laufend) sind darum harmlos. Kein Regen = kein Aufruf = keine Arbeit; in der Pause ruht weather._process und damit alles.
## bubbles = combat.bubbles, solange Zeitblasen des Chromotap stehen (sonst null): Blut darin wäscht in deren Zeitlupe.
static func wash_step(delta: float, rain: float, bubbles = null) -> void:
	if not wash_enabled or rain <= WASH_RAIN_MIN:
		return
	_wash_clock += delta * (rain - WASH_RAIN_MIN) / (1.0 - WASH_RAIN_MIN)
	if _blood.is_empty() and _pools.is_empty():
		_wash_due = 0.0
		return
	_wash_due = minf(_wash_due + delta * WASH_RATE, float(WASH_BATCH))
	var count := int(_wash_due)
	if count <= 0:
		return
	_wash_due -= float(count)
	_wash_pass(count, bubbles)


## Für Bildreihen und Tests: seconds Sekunden vollen Regen auf einmal nachholen – alle Flecken, ohne Zeitscheibe und ohne
## Regen-Gatter (wash_advance(0.0) ändert nichts).
static func wash_advance(seconds: float) -> void:
	if not wash_enabled:
		return
	_wash_clock += maxf(seconds, 0.0)
	_wash_ring = 0
	_wash_pass(_blood.size() + _pools.size(), null)


## Auswaschen zur Laufzeit ein-/ausschalten (Vergleichsläufe): aus = neue Flecken bleiben wie früher für immer liegen,
## schon verwaschene bleiben in ihrem Stand stehen (die Regenuhr steht). Beim Einschalten entstehen die verwaschenen
## Texturen, falls sie beim Vorwärmen fehlten (Config.BLOOD_RAIN_WASH false) – einmalig, nicht erst beim ersten Tausch.
static func set_wash(on: bool) -> void:
	wash_enabled = on
	if on and not _res.is_empty():
		_ensure_wash()


## Pfützenmaske der Straße übernehmen (weather.setup reicht materials.ground "puddle_tex"): als kleines Byte-Feld, damit
## _wash_tag beim Anlegen eines Flecks ablesen kann, ob er in einer Pfütze liegt. Einmal je Programmlauf.
static func set_puddle_mask(texture: Texture2D) -> void:
	if texture == null or not _puddles.is_empty():
		return
	var img := texture.get_image()
	if img == null or img.is_empty():
		return   # ohne Renderer: _puddle_at liefert dann überall den Mittelwert
	img.clear_mipmaps()
	img.convert(Image.FORMAT_L8)
	img.resize(PUDDLE_N, PUDDLE_N, Image.INTERPOLATE_BILINEAR)
	_puddles = img.get_data()


static func release() -> void:
	gloss_enabled = Config.BLOOD_GLOSS
	wash_enabled = Config.BLOOD_RAIN_WASH
	_wash_clock = 0.0
	_wash_due = 0.0
	_wash_ring = 0
	_wash_now = false
	_probes.clear()
	queue_sink = Callable()
	_direct = false
	_wash_unhold()
	_res.clear()
	_holes.clear()
	_blood.clear()
	_pools.clear()
	_blood_spare.clear()
	_spray_live = 0
	_mist_live = 0
	_spurt_live = 0


# ==============================================================================
#  INTERN
# ==============================================================================

## Decal an pos, flach auf der Fläche mit der Normalen normal. Hält die Liste list unter max_count (ältestes
## blendet aus). along/length: Streifen – die lokale +Z-Achse zeigt in Richtung along, das Decal ist length
## lang und size breit; random_turn gilt dann nicht.
static func _decal(parent: Node3D, pos: Vector3, normal: Vector3, size: float, texture: Texture2D, list: Array[Decal],
		max_count: int, lifetime: float, random_turn := true, along := Vector3.ZERO, length := -1.0) -> Decal:
	var bloody := is_same(list, _blood) or is_same(list, _pools)
	var decal: Decal = null
	if bloody:
		while decal == null and not _blood_spare.is_empty():
			var spare: Decal = _blood_spare.pop_back()
			if is_instance_valid(spare) and spare.is_inside_tree():
				decal = spare
	if decal != null:
		_reset_decal(decal)
	else:
		decal = Decal.new()
		if bloody:
			decal.set_meta(&"mk_blood", true)   # darf nach dem Ausblenden geparkt werden (_park)
		decal.top_level = true
		parent.add_child(decal)
		decal.tree_exiting.connect(func() -> void: _forget(decal))   # aus allen Listen, auch dem Vorrat
	decal.texture_albedo = texture
	decal.size = Vector3(size, 0.3, length if length > 0.0 else size)
	decal.upper_fade = 0.2
	decal.lower_fade = 0.2
	decal.normal_fade = 0.4
	decal.cull_mask = DECAL_LAYERS
	# Ferne Decals ausblenden: Das Cluster-Limit gilt je BILD, nicht je Stadt – was hinter der Blende liegt,
	# belegt keinen Platz mehr, und ein Fleck in 90 m ist bei dieser Kamera ohnehin ein Pixel.
	decal.distance_fade_enabled = true
	decal.distance_fade_begin = Config.BLOOD_FADE.x
	decal.distance_fade_length = Config.BLOOD_FADE.y
	var y := normal.normalized()
	var basis: Basis
	if along.length_squared() > 0.0001:
		var x := y.cross(along).normalized()
		var z := x.cross(y).normalized()   # = along (Dreifachprodukt), v = 0 der Textur liegt am Anfang
		basis = Basis(x, y, z)
	else:
		var helper := Vector3.FORWARD if absf(y.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT
		var x := helper.cross(y).normalized()
		var z := x.cross(y).normalized()
		basis = Basis(x, y, z)
		if random_turn:
			basis = basis * Basis(Vector3.UP, randf() * TAU)
	decal.global_transform = Transform3D(basis, pos + y * 0.02)
	if bloody and _wash_now:
		_wash_tag(decal, y)   # im Freien: läuft im Regen aus (Config.BLOOD_RAIN_WASH)
	list.append(decal)
	# Die ältesten weichen weich: Ein Fleck, der von einem Bild aufs nächste weg ist, fällt auf. Erst aus der
	# Liste, dann blenden – so kann weder clear_around noch eine zweite Verdrängung ihn nochmals anfassen.
	while list.size() > max_count:
		var oldest: Decal = list.pop_front()
		if is_instance_valid(oldest):
			_fade_out(oldest, 0.6)
	if lifetime < INF:
		var tween := decal.create_tween()
		tween.tween_interval(lifetime)
		tween.tween_callback(func() -> void: _fade_out(decal, 4.0))
	return decal


static func _fade_out(decal: Decal, duration: float) -> void:
	if not is_instance_valid(decal):
		return
	_kill_tween(decal)   # eine noch wachsende Lache hört auf zu wachsen
	var tween := decal.create_tween()
	decal.set_meta(&"mk_tw", tween)
	tween.tween_property(decal, "modulate:a", 0.0, duration)
	if decal.has_meta(&"mk_blood"):
		tween.tween_callback(func() -> void: _park(decal))
	else:
		tween.tween_callback(decal.queue_free)


## Ausgeblendetes Blut-Decal unsichtbar in den Vorrat (oder weg, wenn er voll ist) – siehe SPARE_MAX
static func _park(decal: Decal) -> void:
	if not is_instance_valid(decal):
		return
	decal.remove_meta(&"mk_tw")
	decal.remove_meta(&"mk_w")   # Stand des Auswaschens (der nächste Fleck bekommt seinen eigenen)
	if _blood_spare.size() >= SPARE_MAX or not decal.is_inside_tree():
		decal.queue_free()
		return
	decal.visible = false
	_blood_spare.append(decal)


## Ein Decal aus dem Vorrat für einen neuen Fleck herrichten: laufende Blende abbrechen, sichtbar, Grundwerte wie neu
static func _reset_decal(decal: Decal) -> void:
	_kill_tween(decal)
	decal.visible = true
	decal.modulate = Color.WHITE
	decal.texture_emission = null
	decal.texture_orm = null
	decal.texture_normal = null
	decal.emission_energy = 1.0
	decal.albedo_mix = 1.0          # war vom Auswaschen gesenkt
	decal.remove_meta(&"mk_w")      # Stand des vorigen Flecks (Farbtextur und Größe setzt _decal neu, Leuchten/ORM/Normale _blood_glow)


static func _kill_tween(decal: Decal) -> void:
	if decal.has_meta(&"mk_tw"):
		var tween: Variant = decal.get_meta(&"mk_tw")
		if tween is Tween and (tween as Tween).is_valid():
			(tween as Tween).kill()
		decal.remove_meta(&"mk_tw")


## Freigegebenes Decal aus allen Listen streichen (erase ohne Treffer ist erlaubt)
static func _forget(decal: Decal) -> void:
	_blood.erase(decal)
	_pools.erase(decal)
	_holes.erase(decal)
	_blood_spare.erase(decal)


# ------------------------------------------------------------------------------
#  AUSWASCHEN IM REGEN (Config.BLOOD_RAIN_WASH)
# ------------------------------------------------------------------------------

## Vor den Decals eines Blut-Ereignisses: Liegt sein Bezugspunkt im Freien? Das Ergebnis (_wash_now) gilt für alle Decals
## dieses Aufrufs (auch für Wandspritzer und Austrittsstreifen darin). Derselbe Ort innerhalb von WASH_PROBE_MS
## (Dauerfeuer auf eine Figur) wird nicht neu geprüft.
## RUCKLER 2026-11-16 (Messlauf mit Stoppuhren im Speicher, 106 Proben): Die Probe kostet im Mittel 0,75 ms, bis 3,4 ms – fast
## alles in RenderingServer.instances_cull_aabb (_under_slab; im Mittel 73 Treffer, die Schleife darüber 0,03 ms). Teuer ist
## die ERSTE Abfrage eines Bilds (1,5–2,5 ms), weitere im selben Bild 0,09–0,5 ms (Gegenprobe am Bildende, 156-mal: dieselbe
## Abfrage zweimal hintereinander 0,78 / 0,04 ms – die Zeit steckt im Nachziehen der seit dem letzten Bild bewegten Instanzen,
## das der Renderer sonst beim Zeichnen erledigt; sie ist also vorgezogen, nicht zusätzlich). Gemerkt wurde bisher nur der letzte Ort:
## Wechselten die Blut-Ereignisse zwischen mehreren Figuren (Explosion: 18–22 Proben in einem Bild), prüfte jedes neu. Jetzt
## bleiben die Orte der letzten WASH_PROBE_MS stehen – dieselbe Regel wie vorher (gleiche Frist ab der Probe, gleicher
## Abstand unter 1 m), nur für mehrere Orte zugleich.
static func _wash_probe(parent: Node3D, pos: Vector3) -> void:
	if not wash_enabled:
		_wash_now = false
		return
	var now := Time.get_ticks_msec()
	for i in range(_probes.size() - 1, -1, -1):   # jüngste zuerst
		var probe: Array = _probes[i]
		if now - int(probe[0]) >= WASH_PROBE_MS:
			break   # davor stehen nur noch ältere
		if pos.distance_squared_to(probe[1]) < 1.0:
			_wash_now = probe[2]
			return
	while not _probes.is_empty() and (now - int(_probes[0][0]) >= WASH_PROBE_MS or _probes.size() >= WASH_PROBE_KEEP):
		_probes.pop_front()
	_wash_now = _exposed(parent, pos)
	_probes.append([now, pos, _wash_now])


## Regnet es an diesem Bodenpunkt hin? Nein
##   - im Keller/Tunnel (unter dem Gelände),
##   - unter allem mit Kollision (Klotz über dem Erdgeschoss, Etagenplatte, Brücke, Überbau): EIN Strahl aus dem Himmel herab
##     bis knapp über den Fleck auf LAYER_BUILDINGS. Von oben, nicht vom Fleck nach oben: Ein Strahl, der IN einem Körper
##     beginnt, trifft ihn nicht. Das geöffnete Dach bleibt richtig im Freien,
##   - auf der OBERSTEN ETAGE: Über ihr liegt kein Kollisionsklotz mehr (building_interiors._rebuild_collision), und die
##     Dachplatte ist ohne geöffnetes Dach reine Optik. Darum ein kurzer Strahl nach unten: Steht der Fleck auf einem
##     Gebäudekörper, dessen Rumpf (Meta "hull") noch über ihn hinausragt, ist er drinnen (_inside_hull),
##   - unter einem Vordach und in einem Haus ohne Decke aus Kollision (über die Bildgeometrie: _under_slab).
static func _exposed(parent: Node3D, pos: Vector3) -> bool:
	if parent == null or not parent.is_inside_tree():
		return false
	if pos.y < Terrain.ground_at(pos.x, pos.z) - 1.0:
		return false
	var world := parent.get_world_3d()
	if world == null:
		return false
	var space := world.direct_space_state
	var near := pos + Vector3.UP * 0.5
	var sky := Vector3(pos.x, maxf(pos.y + WASH_ROOF_REACH, WASH_SKY), pos.z)
	if not space.intersect_ray(PhysicsRayQueryParameters3D.create(sky, near, Config.LAYER_BUILDINGS)).is_empty():
		return false
	var under := space.intersect_ray(PhysicsRayQueryParameters3D.create(near, pos + Vector3.DOWN * 0.6, Config.LAYER_BUILDINGS))
	if not under.is_empty() and _inside_hull(under["collider"], pos):
		return false
	return not (Config.BLOOD_WASH_CANOPIES and _under_slab(world, pos))


## Steht pos IN dem Gebäude, dessen Körper body ist (unter der Oberkante seines Rumpfs, MeshFactory.static_box)?
static func _inside_hull(body: Object, pos: Vector3) -> bool:
	if not (body is Node3D):
		return false
	for child: Node in (body as Node3D).get_children():
		if child is MeshInstance3D and child.has_meta("hull"):
			var box: AABB = (child as MeshInstance3D).global_transform * (child as MeshInstance3D).get_aabb()
			return pos.y < box.end.y - 1.0
	return false


## VORDÄCHER haben keine Kollision (building_builder._add_canopy, tower_dressing._canopy, Marktdach in block_builder,
## Türmarkise: nur MeshInstance3D mit einem Quader aus MeshFactory.box). Wie sky_cars._deco_in über die Bildgeometrie: eine
## dünne Säule über dem Fleck abfragen und nur flache, breite QUADER zählen, deren Unterkante über Kopfhöhe liegt. Kabelnetze
## und andere ArrayMeshes (großer flacher AABB, aber kein Dach) zählen nicht, ebenso wenig MultiMeshes, Lichter, Decals,
## Partikel. Dazu der RUMPF eines Hauses (Meta "hull"), in dem der Fleck steht: Ein Haus, das nur ein Geschoss hoch ist, hat
## über dem Erdgeschoss keinen Kollisionsklotz – der Strahl aus dem Himmel sähe es nicht. Headless liefert die Abfrage
## nichts (= kein Vordach).
static func _under_slab(world: World3D, pos: Vector3) -> bool:
	var low := pos.y + WASH_SLAB_BAND.x
	var column := AABB(Vector3(pos.x - 0.1, low, pos.z - 0.1), Vector3(0.2, WASH_SLAB_BAND.y - WASH_SLAB_BAND.x, 0.2))
	for id: int in RenderingServer.instances_cull_aabb(column, world.scenario):
		var node := instance_from_id(id) as MeshInstance3D
		if node == null or not (node.mesh is BoxMesh) or node.top_level or not node.is_inside_tree() \
				or not node.is_visible_in_tree():
			continue
		var box: AABB = node.global_transform * node.get_aabb()
		if node.has_meta("hull"):
			if pos.y < box.end.y - 1.0 and pos.y > box.position.y - 0.5 and pos.x >= box.position.x and pos.x <= box.end.x \
					and pos.z >= box.position.z and pos.z <= box.end.z:
				return true
			continue
		if box.position.y < low or box.size.y > WASH_SLAB_THICK:
			continue
		if minf(box.size.x, box.size.z) < WASH_SLAB_SPAN.x or maxf(box.size.x, box.size.z) > WASH_SLAB_SPAN.y:
			continue
		if pos.x >= box.position.x and pos.x <= box.end.x and pos.z >= box.position.z and pos.z <= box.end.z:
			return true
	return false


## Stand „wäscht im Regen aus“ an ein frisch gelegtes Blut-Decal im Freien hängen. up = Flächennormale. Tempo je Fleck aus
## dem Ort gehasht (kein Zufallszug); am Boden entscheidet die Pfützenmaske über Tempo und Reichweite.
static func _wash_tag(decal: Decal, up: Vector3) -> void:
	var at := decal.global_position
	var wash := Wash.new()
	wash.seen = _wash_clock
	var h := absf(sin(at.x * 12.9898 + at.z * 78.233 + at.y * 37.719)) * 43758.5453
	var vary := lerpf(WASH_VARY.x, WASH_VARY.y, h - floorf(h))
	if absf(up.y) < 0.5:
		wash.rate = WASH_WALL_RATE * vary
		wash.grow = lerpf(1.0, Config.BLOOD_WASH_GROW.x, WASH_WALL_GROW)
	else:
		var puddle := _puddle_at(at)
		wash.rate = lerpf(1.0, WASH_PUDDLE_RATE, puddle) * vary
		wash.grow = lerpf(Config.BLOOD_WASH_GROW.x, Config.BLOOD_WASH_GROW.y, puddle)
	decal.set_meta(&"mk_w", wash)


## Pfützenanteil am Ort (0 = nasser Belag, 1 = Pfütze), wie street_surface / street_common bei voller Nässe: die große
## Maske (dry = smoothstep(0,5; 0,88; mask)) und die feinen Regenpfützen der Fahrbahn (zwei kleine Kacheln mit denselben
## Versätzen, Stärke fine_puddles 0,6). Ohne Maske der Mittelwert. Dächer und offenes Gelände legen die Maske anders –
## dort stimmt nur das Mittel (wirkt allein auf Tempo und Reichweite).
static func _puddle_at(pos: Vector3) -> float:
	if _puddles.size() < PUDDLE_N * PUDDLE_N:
		return 0.5
	var dry := smoothstep(0.5, 0.88, _puddle_px(pos.x / PUDDLE_TILE, pos.z / PUDDLE_TILE))
	var fine := maxf(_puddle_px(pos.x / 4.5 + 0.13, pos.z / 4.5 + 0.61), _puddle_px(pos.x / 9.0 + 0.71, pos.z / 9.0 + 0.29))
	return 1.0 - minf(dry, lerpf(1.0, smoothstep(0.3, 0.6, fine), 0.6))


static func _puddle_px(u: float, v: float) -> float:
	var x := mini(int(fposmod(u, 1.0) * PUDDLE_N), PUDDLE_N - 1)
	var y := mini(int(fposmod(v, 1.0) * PUDDLE_N), PUDDLE_N - 1)
	return _puddles[y * PUDDLE_N + x] / 255.0


## Höchstens count Einträge ab dem Ringzeiger fortschreiben (erst _blood, dann _pools). Ein ganz ausgewaschenes Decal geht
## aus seiner Liste unsichtbar in den Vorrat (_park) – der Zeiger bleibt dann stehen, weil der Nächste nachrückt.
static func _wash_pass(count: int, bubbles) -> void:
	var left := mini(count, _blood.size() + _pools.size())
	while left > 0:
		left -= 1
		var n_blood := _blood.size()
		var total := n_blood + _pools.size()
		if total == 0:
			return
		if _wash_ring >= total:
			_wash_ring = 0
		var list: Array[Decal] = _blood if _wash_ring < n_blood else _pools
		var i := _wash_ring if _wash_ring < n_blood else _wash_ring - n_blood
		var decal = list[i]
		if is_instance_valid(decal) and decal.has_meta(&"mk_w"):
			var slow := 1.0
			if bubbles != null:
				slow = float(bubbles.warp_at(decal.global_position))   # Zeitblase: 1 = normal, 0,25 tief drinnen
			if _wash_decal(decal, decal.get_meta(&"mk_w"), slow):
				list.remove_at(i)
				_kill_tween(decal)
				_park(decal)
				continue
		_wash_ring += 1


## Einen Fleck um die seit seinem letzten Besuch aufgelaufene Regenzeit fortschreiben. true = ganz ausgewaschen.
static func _wash_decal(decal: Decal, wash: Wash, slow: float) -> bool:
	var dt := _wash_clock - wash.seen
	wash.seen = _wash_clock
	if dt <= 0.0:
		return false
	if decal.has_meta(&"mk_tw"):
		var tween: Variant = decal.get_meta(&"mk_tw")
		if tween is Tween and (tween as Tween).is_valid():
			return false   # die Lache breitet sich noch aus (blood_pool): erst läuft das Blut nach, dann kommt der Regen
	if wash.tex == null:
		# erster Besuch im Regen: Form und Größe vor dem Auswaschen merken (bei Lachen die ausgewachsene Größe)
		wash.tex = decal.texture_albedo
		wash.base = Vector2(decal.size.x, decal.size.z)
	var limit := 1.0
	if wash.body_id != 0:
		var body := instance_from_id(wash.body_id) as Node3D
		var at := decal.global_position
		if body != null and body.is_inside_tree() and Vector2(body.global_position.x - at.x,
				body.global_position.z - at.z).length() < wash.base.x * 0.5 + 0.8:
			limit = Config.BLOOD_WASH_CORPSE_HOLD   # die Leiche liegt noch in ihrer Lache und blutet nach
		else:
			wash.body_id = 0   # geholt oder weggezogen: ab jetzt wie jeder Fleck
	var t := minf(wash.t + dt * slow * wash.rate / Config.BLOOD_WASH_TIME, maxf(limit, wash.t))
	if t <= wash.t:
		return false
	wash.t = t
	if t >= 1.0:
		return true
	var stage := 3 if t >= WASH_STAGE_3 else (2 if t >= WASH_STAGE_2 else (1 if t >= WASH_STAGE_1 else 0))
	if stage != wash.stage:
		_wash_stage(decal, wash, stage)
	# AUSLAUFEN: Den Rand schieben die Texturstufen nach außen. Das Decal selbst wächst nur wenig, schnell am Anfang, dann
	# langsamer – um gleich viele Meter an beiden Kanten (ein Streifen wird nicht länger gezogen als breiter).
	var spread := clampf((t - WASH_STAGE_1) / (WASH_SPREAD_END - WASH_STAGE_1), 0.0, 1.0)
	var add := (wash.grow - 1.0) * (1.0 - (1.0 - spread) * (1.0 - spread)) * minf(wash.base.x, wash.base.y)
	decal.size = Vector3((wash.base.x + add) * wash.pad.x, decal.size.y, (wash.base.y + add) * wash.pad.y)
	# AUSBLEICHEN: erst dünnt nur die Farbe aus (albedo_mix – Rauheit und Kennung hängen am Alpha der Textur und bleiben: das
	# verdünnte Blut spiegelt wie Wasser), im letzten Abschnitt geht alles (modulate.a), die Pfütze der Straße übernimmt.
	var mix := 1.0
	var alpha := 1.0
	if t >= WASH_VEIL_AT:
		mix = Config.BLOOD_WASH_MIX.y
		alpha = 1.0 - (t - WASH_VEIL_AT) / (1.0 - WASH_VEIL_AT)
	elif t >= WASH_SPREAD_END:
		mix = lerpf(Config.BLOOD_WASH_MIX.x, Config.BLOOD_WASH_MIX.y, (t - WASH_SPREAD_END) / (WASH_VEIL_AT - WASH_SPREAD_END))
	else:
		mix = lerpf(1.0, Config.BLOOD_WASH_MIX.x, spread)
	decal.albedo_mix = mix
	decal.modulate = Color(1.0, 1.0, 1.0, alpha)
	# Eigenleuchten: nachts ist Blut vor allem darüber sichtbar – voll, solange es ausläuft, dann langsam auf null
	# (modulate.a wirkt nicht auf die Emission); der Schleier glimmt nur noch schwach
	var glow := BLOOD_GLOW * clampf(1.0 - (t - WASH_SPREAD_END) / (WASH_GLOW_END - WASH_SPREAD_END), 0.0, 1.0)
	decal.emission_energy = minf(glow, WASH_GLOW_VEIL) if stage >= 3 else glow
	return false


## Texturstufe wechseln (1 schmaler Hof, 2 breiter Hof, 3 Schleier – je eigene Farb- und Leuchttextur). Das Decal wird dabei
## um den Rand der verwaschenen Textur größer (die Form steht darin verkleinert in der Mitte) – die Größe setzt der Aufrufer
## gleich neu. _blood_gloss lässt die ORM-Textur stehen (die Straße spiegelt weiter) und setzt die Normalen-Textur der Stufe:
## Stufe 1 hat noch einen flacheren Randwulst, ab Stufe 2 ist der Film flach.
static func _wash_stage(decal: Decal, wash: Wash, stage: int) -> void:
	wash.stage = stage
	if stage < 1 or not _res.has("wash"):
		return
	var entry: Dictionary = _res["wash"].get(wash.tex, {})
	if entry.is_empty():
		return   # keine verwaschene Fassung (ohne Renderer): der Fleck wächst nur leicht und dünnt aus
	var form: Array = entry["forms"][stage - 1]
	wash.pad = entry["pad"]
	decal.texture_albedo = form[0]
	decal.texture_emission = form[1]
	_blood_gloss(decal)


## Verwaschene Fassungen aller Blut-Texturen: Original -> {"pad": Rand, "forms": [[Farbe, Leuchten] je Stufe 1..3]}.
## Beim Vorwärmen (_ensure) bzw. beim Einschalten zur Laufzeit (set_wash), nie beim ersten Tausch mitten im Gefecht.
static func _ensure_wash() -> void:
	if _res.is_empty() or _res.has("wash"):
		return
	var started := Time.get_ticks_usec()
	var wash := {}
	var halo: float = Config.BLOOD_WASH_HALO
	var jobs: Array = []
	for texture: ImageTexture in _res["splats"]:
		jobs.append([texture, Vector2(WASH_PAD, WASH_PAD), halo])
	jobs.append([_res["pool"], Vector2(WASH_PAD, WASH_PAD), halo * WASH_POOL_HALO])
	for texture: ImageTexture in _res["smears"] + [_res["streak"]]:
		jobs.append([texture, Vector2(WASH_PAD, WASH_PAD_LONG), halo])
	for i in jobs.size():
		var entry := _wash_textures(jobs[i][0], jobs[i][1], jobs[i][2], WASH_NOISE_SEED + i)
		if not entry.is_empty():
			wash[jobs[i][0]] = entry
	_res["wash"] = wash
	_wash_relief()
	for entry: Dictionary in wash.values():
		entry.erase("relief_src")   # das Bild der Stufe 1 lag nur für den Randwulst bereit
	_wash_hold()
	wash_build_usec = Time.get_ticks_usec() - started


## Randwulst der Stufe 1 (flacher als beim frischen Blut): Normalen-Textur zur Farbtextur in _res["gloss_normal"] eintragen,
## dort findet sie _blood_gloss. Aus dem Bild, das _wash_textures dafür liegen ließ; fehlt es (Glanz erst später
## eingeschaltet), über die Textur.
static func _wash_relief() -> void:
	if not _res.has("wash") or not _res.has("gloss_normal") or Config.BLOOD_GLOSS_RELIEF <= 0.001:
		return
	var normal: Dictionary = _res["gloss_normal"]
	for entry: Dictionary in _res["wash"].values():
		var first: ImageTexture = entry["forms"][0][0]
		if normal.has(first):
			continue
		if entry.has("relief_src"):
			normal[first] = _relief_image(entry["relief_src"], WASH_RELIEF)
			entry.erase("relief_src")
		else:
			normal[first] = _relief_texture(first, WASH_RELIEF)


## ATLAS-HALTER (nur mit wash_hold, Vorgabe aus – Messung dort). Der Decal-Atlas des Renderers wird neu aufgebaut, sobald
## eine Textur ihren ERSTEN Nutzer bekommt, und sie fliegt wieder heraus, wenn der letzte geht – beim Auswaschen wandern die
## Flecken in Wellen durch die neuen Texturen, der Neuaufbau kommt also immer wieder mitten im Regen. Mit wash_hold halten
## ein paar nackte Decal-RIDs (kein Knoten, keine Instanz, nichts im Bild) alle verwaschenen Texturen dauerhaft im Atlas:
## Er wird dann einmal beim Vorwärmen gepackt.
static func _wash_hold() -> void:
	if not wash_hold or _res.has("wash_hold") or not _res.has("wash"):
		return
	var textures: Array[Texture2D] = []
	for entry: Dictionary in _res["wash"].values():
		for form: Array in entry["forms"]:
			textures.append(form[0])
			textures.append(form[1])
		if _res.has("gloss_normal") and _res["gloss_normal"].has(entry["forms"][0][0]):
			textures.append(_res["gloss_normal"][entry["forms"][0][0]])
	var holders: Array[RID] = []
	for i in range(0, textures.size(), 4):
		var holder := RenderingServer.decal_create()
		for slot in mini(4, textures.size() - i):
			RenderingServer.decal_set_texture(holder, slot as RenderingServer.DecalTexture, textures[i + slot].get_rid())
		holders.append(holder)
	_res["wash_hold"] = holders


static func _wash_unhold() -> void:
	if not _res.has("wash_hold"):
		return
	for holder: RID in _res["wash_hold"]:
		RenderingServer.free_rid(holder)
	_res.erase("wash_hold")


## Drei verwaschene Fassungen einer Blut-Textur, jeweils Farbe + Leuchten. Die Form steht um 1/pad verkleinert in der Mitte.
##   Stufe 1 „läuft aus“:  der Kern bleibt, darum ein schmaler, gelappter Hof in wässrigem Rot.
##   Stufe 2 „verlaufen“:  der Hof ist breit (halo = Anteil am Formradius), der Kern dünner (am Rand zuerst).
##   Stufe 3 „Schleier“:   nur noch die blasse Fläche des Hofs, zum Rand hin mit Löchern, wo der Regen sie schon weggespült hat.
## Der Hof entsteht aus dem weichgezeichneten Alpha der Form (schmal aus einer feinen, breit aus einer groben Weichzeichnung),
## mal Rauschen (Lappen), dann Schwelle – er hängt also an der Form und wächst nach außen, statt sie zu skalieren. Die
## Löcher des Schleiers sitzen dort, wo der Kern in Stufe 2 schon dünner war. Am Bildrand laufen alle auf null aus.
## Leuchttextur: Farbe mal Alpha, im LINEAREN Licht (der Atlas liest sRGB: vormultipliziert wird mit Alpha hoch 1/2,2) –
## mit dem Alpha direkt wäre der halb deckende Hof nachts fast schwarz.
static func _wash_textures(texture: ImageTexture, pad: Vector2, halo: float, noise_seed: int) -> Dictionary:
	var read := texture.get_image()
	if read == null or read.is_empty():
		return {}
	var src := read.duplicate() as Image      # nie das gelieferte Bild selbst umbauen (ohne Renderer ist es das der Textur)
	src.clear_mipmaps()
	src.convert(Image.FORMAT_RGBA8)
	var w := src.get_width()
	var h := src.get_height()
	var tone := src.get_pixel(w / 2, h / 2)   # Farbe der Form – auch die durchsichtigen Bildpunkte tragen sie
	var fw := maxi(roundi(w / pad.x), 2)
	var fh := maxi(roundi(h / pad.y), 2)
	src.resize(fw, fh, Image.INTERPOLATE_BILINEAR)
	var canvas := Image.create(w, h, false, Image.FORMAT_RGBA8)
	canvas.fill(Color(tone.r, tone.g, tone.b, 0.0))
	canvas.blit_rect(src, Rect2i(0, 0, fw, fh), Vector2i((w - fw) / 2, (h - fh) / 2))
	var core := canvas.get_data()
	var form := float(mini(fw, fh))
	var reach := maxf(halo * 0.5 * form, 1.0)          # Hofbreite in Bildpunkten
	var near := _wash_blur(canvas, reach * WASH_NARROW * 0.8)
	var far := _wash_blur(canvas, reach * 0.65)
	var noise := FastNoiseLite.new()
	noise.seed = noise_seed
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 1.0 / maxf(WASH_LOBE * form, 6.0)
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = 2
	var fray := _wash_noise(noise, w, h)               # Lappen des Hofs
	noise.seed = noise_seed + 977
	noise.frequency = 1.0 / maxf(WASH_LOBE * form * 1.7, 12.0)   # nie kleinteilig: verstreute Farbpunkte schluckt die Palette nicht
	var blot := _wash_noise(noise, w, h)               # grobe Flecken: dünner Kern, Löcher im Schleier
	# Alpha -> Vormultiplikator der Leuchttextur (linear gerechnet, sRGB gespeichert)
	var lut := PackedByteArray()
	lut.resize(256)
	for i in 256:
		lut[i] = int(pow(i / 255.0, 1.0 / 2.2) * 255.0 + 0.5)
	var fill_1 := Image.create(w, h, false, Image.FORMAT_RGBA8)
	fill_1.fill(Color(WASH_TINT_1.r, WASH_TINT_1.g, WASH_TINT_1.b, 0.0))
	var fill_2 := Image.create(w, h, false, Image.FORMAT_RGBA8)
	fill_2.fill(Color(WASH_TINT_2.r, WASH_TINT_2.g, WASH_TINT_2.b, 0.0))
	var one := fill_1.get_data()
	var two := fill_1.get_data()
	var three := fill_2.get_data()
	var glow_1 := fill_1.get_data()
	var glow_2 := fill_1.get_data()
	var glow_3 := fill_2.get_data()
	var edge_px := maxf(WASH_EDGE * float(mini(w, h)), 1.0)
	var deepest := 1
	for i in range(3, far.size(), 4):
		deepest = maxi(deepest, far[i])
	var inv_deep := 1.0 / float(deepest)             # Tiefe im Fleck: 1 in der Mitte der Form, zum Rand kleiner
	const INV := 1.0 / 255.0
	const TH_N := 0.12    # Schwelle des schmalen Hofs im fein weichgezeichneten Alpha
	const TH_W := 0.07    # … des breiten im grob weichgezeichneten
	var t1 := Vector3(WASH_TINT_1.r, WASH_TINT_1.g, WASH_TINT_1.b) * 255.0
	var t2 := Vector3(WASH_TINT_2.r, WASH_TINT_2.g, WASH_TINT_2.b) * 255.0
	for y in h:
		var row := y * w
		var edge_y := clampf(minf(y, h - 1 - y) / edge_px, 0.0, 1.0)
		if edge_y <= 0.0:
			continue
		for x in w:
			var p := row + x
			var i := p * 4
			var ca: int = core[i + 3]
			var na: int = near[i + 3]
			var fa: int = far[i + 3]
			if ca == 0 and na < 4 and fa < 3:
				continue
			var edge := minf(edge_y, clampf(minf(x, w - 1 - x) / edge_px, 0.0, 1.0))
			if edge <= 0.0:
				continue
			var c := ca * INV
			var fr: float = fray[p] * INV
			var bl: float = blot[p] * INV
			var lobe := 0.45 + 1.1 * fr
			var nv := na * INV * lobe
			var fv := fa * INV * lobe
			var hof_n := smoothstep(TH_N * 0.55, TH_N * 1.45, nv)
			var hof_w := maxf(hof_n, smoothstep(TH_W * 0.55, TH_W * 1.6, fv))
			if hof_w <= 0.0 and ca == 0:
				continue
			var cr: float = core[i]
			var cg: float = core[i + 1]
			var cb: float = core[i + 2]
			# Stufe 1: Kern + schmaler Hof (nach außen dünner)
			var a1 := maxf(c, hof_n * WASH_HALO_ALPHA.x * (0.65 + 0.35 * smoothstep(TH_N, 0.5, nv))) * edge
			var k1 := smoothstep(0.3, 0.8, c)
			var b1 := int(a1 * 255.0)
			one[i] = int(lerpf(t1.x, cr, k1))
			one[i + 1] = int(lerpf(t1.y, cg, k1))
			one[i + 2] = int(lerpf(t1.z, cb, k1))
			one[i + 3] = b1
			glow_1[i] = one[i]
			glow_1[i + 1] = int(one[i + 1] * WASH_GLOW_RED)
			glow_1[i + 2] = int(one[i + 2] * WASH_GLOW_RED)
			glow_1[i + 3] = lut[b1]
			# Stufe 2: breiter Hof, der Kern dünner. Was stehen bleibt (keep), hängt am groben Rauschen UND an der Tiefe im
			# Fleck: Die Mitte hält am längsten, der Rand wäscht in Flecken weg (nur Rauschen fraß Löcher in die Mitte – Ringe).
			var keep := smoothstep(0.35, 0.75, 0.55 * bl + 0.55 * fa * inv_deep)
			var c2 := c * lerpf(WASH_CORE_THIN.x, WASH_CORE_THIN.y, keep)
			var a2 := maxf(c2, hof_w * WASH_HALO_ALPHA.y * (0.6 + 0.4 * smoothstep(TH_W, 0.4, fv))) * edge
			var k2 := 0.8 * smoothstep(0.3, 0.8, c2)
			var b2 := int(a2 * 255.0)
			two[i] = int(lerpf(t1.x, cr, k2))
			two[i + 1] = int(lerpf(t1.y, cg, k2))
			two[i + 2] = int(lerpf(t1.z, cb, k2))
			two[i + 3] = b2
			glow_2[i] = two[i]
			glow_2[i + 1] = int(two[i + 1] * WASH_GLOW_RED)
			glow_2[i + 2] = int(two[i + 2] * WASH_GLOW_RED)
			glow_2[i + 3] = lut[b2]
			# Stufe 3: Schleier mit Löchern
			var a3 := hof_w * lerpf(WASH_VEIL_ALPHA.x, WASH_VEIL_ALPHA.y, keep) * (0.75 + 0.25 * fr) * edge
			var k3 := 0.35 * c
			var b3 := int(a3 * 255.0)
			three[i] = int(lerpf(t2.x, t1.x, k3))
			three[i + 1] = int(lerpf(t2.y, t1.y, k3))
			three[i + 2] = int(lerpf(t2.z, t1.z, k3))
			three[i + 3] = b3
			glow_3[i] = three[i]
			glow_3[i + 1] = int(three[i + 1] * WASH_GLOW_RED)
			glow_3[i + 2] = int(three[i + 2] * WASH_GLOW_RED)
			glow_3[i + 3] = lut[b3]
	var forms: Array = []
	var first: Image = null
	for pair: Array in [[one, glow_1], [two, glow_2], [three, glow_3]]:
		var img := Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, pair[0])
		if first == null:
			first = img
		var glow := Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, pair[1])
		glow.premultiply_alpha()
		forms.append([ImageTexture.create_from_image(img), ImageTexture.create_from_image(glow)])
	return {"pad": pad, "forms": forms, "relief_src": first}


## Billiger Weichzeichner über Image.resize (C++): auf rund 1/(2 sigma) verkleinern – in Halbierungen (bilinear = Mittel aus
## 2×2), den Rest bilinear –, dann kubisch zurück auf die volle Größe. Liefert die Bilddaten (RGBA8).
static func _wash_blur(img: Image, sigma: float) -> PackedByteArray:
	var w := img.get_width()
	var h := img.get_height()
	var k := maxf(sigma * 2.0, 1.0)
	var tw := maxi(roundi(w / k), 2)
	var th := maxi(roundi(h / k), 2)
	var out := Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, img.get_data())
	while out.get_width() >= tw * 2 and out.get_height() >= th * 2:
		out.resize(out.get_width() / 2, out.get_height() / 2, Image.INTERPOLATE_BILINEAR)
	if out.get_width() != tw or out.get_height() != th:
		out.resize(tw, th, Image.INTERPOLATE_BILINEAR)
	out.resize(w, h, Image.INTERPOLATE_CUBIC)
	return out.get_data()


## Rauschbild in C++ (FastNoiseLite.get_image), als Bytes 0..255 je Bildpunkt.
static func _wash_noise(noise: FastNoiseLite, w: int, h: int) -> PackedByteArray:
	var img := noise.get_image(w, h, false, false, true)
	if img.get_format() != Image.FORMAT_L8:
		img.convert(Image.FORMAT_L8)
	return img.get_data()


## Streifen am Boden: beginnt bei start, läuft length Meter in Richtung flat, width breit.
static func _streak(parent: Node3D, start: Vector3, flat: Vector3, width: float, length: float) -> void:
	var center := start + flat * length * 0.5
	var slope := _on_slope(start)
	_blood_glow(_decal(parent, _slope_spot(center, slope), _slope_normal(center, slope), width, _res["streak"], _blood,
		MAX_BLOOD, BLOOD_LIFETIME, false, flat, length))


## Tropfenwolke in Richtung up (leicht angehoben). Gedeckelt: Jeder Knoten ist ein Draw-Call, und eine Minigun
## setzt zehn Treffer je Sekunde.
static func _spray(parent: Node3D, pos: Vector3, up: Vector3, count: int, life: float) -> void:
	if _spray_live >= Config.BLOOD_SPRAY_MAX or count <= 0:
		return
	var spray := Fx._one_shot(parent, pos, count, life, _res["spray_pm"], _res["drop_mesh"], 1.0, 0.95)
	spray.global_transform.basis = _aim(up)
	_spray_live += 1
	spray.tree_exiting.connect(func() -> void: _spray_live -= 1)


## Roter Nebelstoß am Treffer: weiche Billboards, die kurz aufquellen und verwehen. Nur nahe der Kamera
## (BLOOD_MIST_RANGE) – in der Ferne wäre es Überzeichnung, die nur Füllrate kostet. wide = Explosion.
static func _mist(parent: Node3D, pos: Vector3, flat: Vector3, count: int, wide: bool) -> void:
	if not mist_enabled or count <= 0 or _mist_live >= Config.BLOOD_MIST_MAX:
		return
	if pos.distance_to(Fx._eye(parent, pos)) > Config.BLOOD_MIST_RANGE:
		return
	var puffs := Fx._one_shot(parent, pos, count, 0.6, _res["mist_wide_pm"] if wide else _res["mist_pm"],
		_res["mist_quad"], 1.0, 1.0)
	puffs.global_transform.basis = _aim((flat + Vector3.UP * 0.25).normalized())
	_mist_live += 1
	puffs.tree_exiting.connect(func() -> void: _mist_live -= 1)


## Waagerechter Einheitsvektor aus dir; ohne waagerechten Anteil eine zufällige Richtung.
static func _flat(dir: Vector3) -> Vector3:
	var flat := Vector3(dir.x, 0.0, dir.z)
	return flat.normalized() if flat.length_squared() > 0.001 else _random_flat()


static func _random_flat() -> Vector3:
	var angle := randf() * TAU
	return Vector3(cos(angle), 0.0, sin(angle))


## Basis, deren +Y nach dir zeigt (Partikel senden entlang +Y). Genau nach unten ist für die Quaternion
## zwischen zwei Vektoren nicht bestimmt – dann eine halbe Drehung um X.
static func _aim(dir: Vector3) -> Basis:
	var d := dir.normalized()
	if d.length_squared() < 0.5:
		return Basis()
	if d.dot(Vector3.UP) < -0.999:
		return Basis(Vector3.RIGHT, PI)
	return Basis(Quaternion(Vector3.UP, d))


static func _ensure() -> void:
	if not _res.is_empty():
		return
	Fx._ensure_resources()
	_res["hole"] = _hole_texture()
	var burn := _burn_textures()
	_res["burn"] = burn[0]
	_res["burn_glow"] = burn[1]
	_res["splats"] = [_splat_texture(11), _splat_texture(23), _splat_texture(37)]
	_res["pool"] = _pool_texture()
	_res["streak"] = _streak_texture()
	_res["smears"] = [_smear_texture(101), _smear_texture(202), _smear_texture(303), _smear_texture(404)]
	_res["crack"] = _crack_texture()
	# Leuchttexturen: Farbe mit Deckkraft vormultipliziert – sonst glüht das ganze Decal-Rechteck
	var glow := {}
	for texture: ImageTexture in _res["splats"] + _res["smears"] + [_res["pool"], _res["streak"], _res["crack"]]:
		glow[texture] = _emission_texture(texture)
	_res["glow"] = glow
	if gloss_enabled:
		_ensure_gloss()   # schon beim Vorwärmen (prewarm), sonst ruckelt der erste Treffer
	if wash_enabled:
		_ensure_wash()    # verwaschene Fassungen der Blut-Texturen (Config.BLOOD_RAIN_WASH) – nie mitten im Gefecht
	var shard := BoxMesh.new()
	shard.size = Vector3(0.07, 0.05, 0.01)
	var shard_mat := StandardMaterial3D.new()
	shard_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shard_mat.albedo_color = Color(0.9, 1.3, 1.6)
	shard.material = shard_mat
	_res["shard_mesh"] = shard
	_res["shard_pm"] = Fx._pm({"shape": ParticleProcessMaterial.EMISSION_SHAPE_SPHERE, "radius": 0.35, "direction": Vector3.UP,
		"spread": 55.0, "vel": Vector2(1.0, 3.5), "gravity": Vector3(0, -14, 0), "scale": Vector2(0.5, 1.6), "spin": true})
	# Tropfen: länglich und mit align_y in Flugrichtung gedreht – ein Würfel las sich als Konfetti.
	var drop := BoxMesh.new()
	drop.size = Vector3(0.03, 0.09, 0.03)
	var drop_mat := StandardMaterial3D.new()
	drop_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	drop_mat.albedo_color = BLOOD_COLOR * 1.3
	drop.material = drop_mat
	_res["drop_mesh"] = drop
	_res["spray_pm"] = Fx._pm({"shape": ParticleProcessMaterial.EMISSION_SHAPE_SPHERE, "radius": 0.1, "direction": Vector3.UP,
		"spread": 28.0, "vel": Vector2(2.5, 7.0), "gravity": Vector3(0, -16, 0), "scale": Vector2(0.5, 1.5), "align": true})
	# Stumpf-Fontäne: enger Strahl, gebremst, damit er nach wenigen Metern zusammenfällt
	_res["spurt_pm"] = Fx._pm({"shape": ParticleProcessMaterial.EMISSION_SHAPE_SPHERE, "radius": 0.03, "direction": Vector3.UP,
		"spread": 18.0, "vel": Vector2(2.0, 4.5), "gravity": Vector3(0, -14, 0), "damping": Vector2(0.2, 0.6),
		"scale": Vector2(0.6, 1.2), "align": true})
	# Explosion: Ring, Radius über die Knotenskalierung (blood_burst)
	_res["burst_pm"] = Fx._pm({"shape": ParticleProcessMaterial.EMISSION_SHAPE_RING, "ring": Vector2(0.9, 0.3),
		"direction": Vector3.UP, "spread": 70.0, "vel": Vector2(3.0, 8.0), "gravity": Vector3(0, -16, 0),
		"scale": Vector2(0.5, 1.6), "align": true})
	# Nebel: EIN geteiltes Material für alle Stöße (material_library.soft_particle legt je Aufruf ein neues an).
	# billboard_keep_scale ist Pflicht, sonst verwirft das Partikel-Billboard scale_min/max und die Kurve.
	var mist_mat := StandardMaterial3D.new()
	mist_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mist_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mist_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mist_mat.billboard_keep_scale = true
	mist_mat.vertex_color_use_as_albedo = true
	mist_mat.albedo_color = Color(0.40, 0.015, 0.02)
	mist_mat.albedo_texture = Fx._res["soft_tex"]
	_res["mist_mat"] = mist_mat
	_res["mist_quad"] = Fx._billboard_quad(1.0, mist_mat)
	var mist_ramp := [[0.0, Color(1, 1, 1, 0.0)], [0.12, Color(1, 1, 1, 0.6)], [0.6, Color(1, 1, 1, 0.35)], [1.0, Color(1, 1, 1, 0.0)]]
	var mist_curve := [Vector2(0, 0.45), Vector2(0.35, 1.0), Vector2(1, 1.5)]
	_res["mist_pm"] = Fx._pm({"shape": ParticleProcessMaterial.EMISSION_SHAPE_SPHERE, "radius": 0.15, "direction": Vector3.UP,
		"spread": 40.0, "vel": Vector2(1.2, 3.0), "gravity": Vector3(0, -1.5, 0), "damping": Vector2(3.5, 6.0),
		"scale": Vector2(0.22, 0.42), "scale_curve": mist_curve, "angle": true, "ramp": mist_ramp})
	_res["mist_wide_pm"] = Fx._pm({"shape": ParticleProcessMaterial.EMISSION_SHAPE_SPHERE, "radius": 0.6, "direction": Vector3.UP,
		"spread": 40.0, "vel": Vector2(1.0, 2.5), "gravity": Vector3(0, -1.5, 0), "damping": Vector2(3.5, 6.0),
		"scale": Vector2(0.35, 0.7), "scale_curve": mist_curve, "angle": true, "ramp": mist_ramp})


static func _blood_glow(decal: Decal) -> void:
	decal.texture_emission = _res["glow"][decal.texture_albedo]
	decal.emission_energy = BLOOD_GLOW
	_blood_gloss(decal)


## Glanz eines Blut-Decals setzen oder nehmen: die eine ORM-Textur, Normalen-Textur zu seiner Form.
static func _blood_gloss(decal: Decal) -> void:
	if not gloss_enabled or _res.is_empty():
		decal.texture_orm = null
		decal.texture_normal = null
		return
	if not _res.has("gloss_orm"):
		_ensure_gloss()
	decal.texture_orm = _res["gloss_orm"]
	decal.texture_normal = _res["gloss_normal"].get(decal.texture_albedo)


## Glanz-Texturen: EINE einfarbige ORM-Textur für alles Blut, je Blut-Textur eine Normalen-Textur aus ihrer Deckkraft.
static func _ensure_gloss() -> void:
	_res["gloss_orm"] = _orm_texture(Config.BLOOD_GLOSS_ROUGH, Config.BLOOD_GLOSS_SLICK)
	var normal := {}
	if Config.BLOOD_GLOSS_RELIEF > 0.001:
		for texture: ImageTexture in _res["splats"] + _res["smears"] + [_res["pool"], _res["streak"]]:
			normal[texture] = _relief_texture(texture)
	_res["gloss_normal"] = normal
	_wash_relief()   # Randwulst der verwaschenen Stufe 1, falls die Fassungen schon stehen (Glanz erst zur Laufzeit eingeschaltet)


## ORM-Textur des Bluts: R = Umgebungsverdeckung 1, G = Rauheit, B = Metall als Kennung (GLOSS_CODE_*: trägt die Stärke auf
## trockener Straße). Einfarbig – das Decal mischt sie mit der Deckkraft seiner Farbtextur über den Boden.
## Die Rauheit ist nach unten geklemmt (0,45): Darunter brennt das GGX-Glanzlicht auf Nicht-Straßen-Flächen aus (siehe oben).
static func _orm_texture(roughness: float, slick: float) -> ImageTexture:
	var img := Image.create(8, 8, false, Image.FORMAT_RGBA8)
	img.fill(Color(1.0, clampf(roughness, 0.45, 1.0), GLOSS_CODE_BASE + GLOSS_CODE_SPAN * clampf(slick, 0.0, 1.0), 1.0))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


## Normalen-Textur zu einer Blut-Textur. Höhe = Deckkraft (geglättet, zum Rand steil: der Wulst einer Flüssigkeit) plus
## flache Wellen auf der Fläche; die Umrechnung macht Image.bump_map_to_normal_map (liefert genau die Ausrichtung, die ein
## Decal erwartet: Rot = lokale X-Achse, Grün gespiegelt = lokale Z-Achse).
static func _relief_texture(texture: ImageTexture, strength := 1.0) -> ImageTexture:
	return _relief_image(texture.get_image(), strength)


## … dasselbe aus einem Bild (wird dabei verändert). strength < 1: flacherer Wulst (verwaschene Stufe 1, WASH_RELIEF).
static func _relief_image(img: Image, strength := 1.0) -> ImageTexture:
	img.clear_mipmaps()
	img.convert(Image.FORMAT_RGBA8)
	var w := img.get_width()
	var h := img.get_height()
	img.resize(maxi(w / 2, 1), maxi(h / 2, 1), Image.INTERPOLATE_BILINEAR)
	img.resize(w, h, Image.INTERPOLATE_CUBIC)
	var data := img.get_data()
	var heights := PackedFloat32Array()
	heights.resize(w * h)
	for y in h:
		var row := sin(y * 0.23 + 1.3)
		for x in w:
			var a := data[(y * w + x) * 4 + 3] / 255.0
			heights[y * w + x] = 1.0 - (1.0 - a) * (1.0 - a) + GLOSS_WAVE * a * sin(x * 0.31 + 2.0 * row) * cos(y * 0.27 + 0.9 * sin(x * 0.17))
	var bump := Image.create_from_data(w, h, false, Image.FORMAT_RF, heights.to_byte_array())
	bump.bump_map_to_normal_map(GLOSS_BUMP * Config.BLOOD_GLOSS_RELIEF * strength)
	bump.generate_mipmaps()
	return ImageTexture.create_from_image(bump)


## Leuchttextur zu einer Decal-Textur: RGB mit Alpha multipliziert, durchsichtige Bereiche werden schwarz.
static func _emission_texture(texture: ImageTexture) -> ImageTexture:
	var img := texture.get_image()
	img.clear_mipmaps()
	img.convert(Image.FORMAT_RGBA8)
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			img.set_pixel(x, y, Color(c.r * c.a, c.g * c.a, c.b * c.a, c.a))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


## Spinnennetz-Riss: Strahlen vom Einschlag und unterbrochene Ringe, hell und halbdurchsichtig.
static func _crack_texture() -> ImageTexture:
	const N := 64
	var rng := RandomNumberGenerator.new()
	rng.seed = 90210
	var rays: Array[float] = []
	for i in 6:
		rays.append(rng.randf() * TAU)
	var img := Image.create(N, N, false, Image.FORMAT_RGBA8)
	for y in N:
		for x in N:
			var v := Vector2(x + 0.5, y + 0.5) / N - Vector2(0.5, 0.5)
			var r := v.length() * 2.0
			var angle := atan2(v.y, v.x)
			var line := 0.0
			for ray in rays:
				if absf(wrapf(angle - ray, -PI, PI)) * r * N * 0.5 < 0.7 and r < 0.95:
					line = 1.0
			if absf(r - 0.45) < 0.025 and sin(angle * 5.0) > 0.2:
				line = 1.0
			if r < 0.06:
				line = 1.0
			img.set_pixel(x, y, Color(0.8, 0.92, 1.0, 0.6 * line))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


## Einschussloch: schwarzer Kern, dunkler, rissiger Ring, heller abgeplatzter Rand.
static func _hole_texture() -> ImageTexture:
	const N := 32
	var rng := RandomNumberGenerator.new()
	rng.seed = 4711
	var img := Image.create(N, N, false, Image.FORMAT_RGBA8)
	var cracks: Array[float] = []
	for i in 6:
		cracks.append(rng.randf() * TAU)
	for y in N:
		for x in N:
			var v := Vector2(x + 0.5, y + 0.5) / N - Vector2(0.5, 0.5)
			var r := v.length() * 2.0
			var angle := atan2(v.y, v.x)
			var color := Color(0, 0, 0, 0)
			# Mehr Kontrast als vorher: tiefschwarzer Kern, dunkler Ring bis weiter außen, und ein HELLER
			# abgeplatzter Rand. Der helle Rand ist das, was das Loch auf dunklem Asphalt überhaupt
			# sichtbar macht – vorher lag er bei 45 % Alpha und verschwand im Dither-Muster.
			if r < 0.34:
				color = Color(0.0, 0.0, 0.0, 1.0)
			elif r < 0.62:
				color = Color(0.06, 0.05, 0.05, 1.0)
			elif r < 0.95:
				color = Color(0.78, 0.76, 0.72, 0.85 * (1.0 - (r - 0.62) / 0.33))
			for crack in cracks:
				var diff := absf(wrapf(angle - crack, -PI, PI))
				if r < 1.0 and diff < 0.16 * (1.0 - r):
					color = Color(0.02, 0.02, 0.02, 1.0)
			img.set_pixel(x, y, color)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


## Brandspur: rußiger Fleck (Albedo) und ein Glutring (Emission).
static func _burn_textures() -> Array[ImageTexture]:
	const N := 48
	var albedo := Image.create(N, N, false, Image.FORMAT_RGBA8)
	var glow := Image.create(N, N, false, Image.FORMAT_RGBA8)
	for y in N:
		for x in N:
			var r := (Vector2(x + 0.5, y + 0.5) / N - Vector2(0.5, 0.5)).length() * 2.0
			var soot := clampf(1.0 - r, 0.0, 1.0)
			albedo.set_pixel(x, y, Color(0.02, 0.018, 0.015, clampf(soot * 1.6, 0.0, 0.95)))
			var ring := clampf(1.0 - absf(r - 0.35) / 0.2, 0.0, 1.0)
			glow.set_pixel(x, y, Color(1.0, 0.5, 0.15, 1.0) * ring)
	albedo.generate_mipmaps()
	glow.generate_mipmaps()
	return [ImageTexture.create_from_image(albedo), ImageTexture.create_from_image(glow)]


## Blutspritzer: unregelmäßiger Klecks mit verstreuten Tropfen.
static func _splat_texture(variant: int) -> ImageTexture:
	const N := 64
	var rng := RandomNumberGenerator.new()
	rng.seed = variant
	var blobs := [[Vector2(0.5, 0.5), rng.randf_range(0.14, 0.2)]]
	for i in rng.randi_range(4, 7):
		var angle := rng.randf() * TAU
		blobs.append([Vector2(0.5, 0.5) + Vector2(cos(angle), sin(angle)) * rng.randf_range(0.08, 0.2), rng.randf_range(0.06, 0.12)])
	for i in rng.randi_range(10, 18):
		var angle := rng.randf() * TAU
		blobs.append([Vector2(0.5, 0.5) + Vector2(cos(angle), sin(angle)) * rng.randf_range(0.22, 0.46), rng.randf_range(0.012, 0.035)])
	var img := Image.create(N, N, false, Image.FORMAT_RGBA8)
	for y in N:
		for x in N:
			var p := Vector2(x + 0.5, y + 0.5) / N
			var inside := 0.0
			for blob: Array in blobs:
				inside = maxf(inside, 1.0 - p.distance_to(blob[0]) / float(blob[1]))
			var alpha := clampf(inside * 4.0, 0.0, 0.92)
			img.set_pixel(x, y, Color(BLOOD_COLOR.r, BLOOD_COLOR.g, BLOOD_COLOR.b, alpha))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


## Austrittsstreifen: v läuft entlang +Z des Decals. Dichter Kern am Anfang (v < 0,25), der zum Ende hin dünner
## wird und ausfranst, dazu ein paar abgesetzte Tropfen nahe dem Schweif.
static func _streak_texture() -> ImageTexture:
	const W := 32
	const H := 96
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	# Halbe Breite je Zeile (0..0,5): vorn breit, hinten schmal, mit unruhiger Kante
	var edges: Array[float] = []
	var half := 0.42
	for y in H:
		var v := (y + 0.5) / float(H)
		var base := lerpf(0.42, 0.12, clampf((v - 0.2) / 0.8, 0.0, 1.0))
		half = lerpf(half, base + rng.randf_range(-0.09, 0.09), 0.5)
		edges.append(clampf(half, 0.04, 0.48))
	var drops := []
	for i in 7:
		drops.append([Vector2(rng.randf_range(0.2, 0.8) * W, rng.randf_range(0.6, 0.97) * H), rng.randf_range(1.0, 2.2)])
	var color := BLOOD_COLOR.darkened(0.1)
	var img := Image.create(W, H, false, Image.FORMAT_RGBA8)
	for y in H:
		var v := (y + 0.5) / float(H)
		var along := 0.9
		if v >= 0.85:
			along = lerpf(0.15, 0.0, (v - 0.85) / 0.15)
		elif v >= 0.25:
			along = lerpf(0.9, 0.15, (v - 0.25) / 0.6)
		for x in W:
			var u := (x + 0.5) / float(W)
			var inside := clampf((edges[y] - absf(u - 0.5)) * W * 0.5, 0.0, 1.0)   # weiche Kante, rund 2 px
			var alpha := along * inside
			for drop: Array in drops:
				var d := Vector2(x + 0.5, y + 0.5).distance_to(drop[0]) / float(drop[1])
				alpha = maxf(alpha, clampf((1.0 - d) * 3.0, 0.0, 0.85))
			img.set_pixel(x, y, Color(color.r, color.g, color.b, alpha))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


## Schliere einer geschleiften Leiche (blood_smear): keine Spitze, sondern ein unruhiges Band mit Längsschlieren (Stoff, Haare,
## Finger), dünnen und abreißenden Stellen und ein paar Spritzern; Anfang und Ende laufen weich aus (Überlappung der Stücke).
## seed wählt die Variante – vier verschiedene, damit die Spur sich nicht wiederholt.
static func _smear_texture(seed: int) -> ImageTexture:
	const W := 32
	const H := 128
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	# Bandbreite je Zeile (halb, 0..0,5) und Deckkraft der Grundfläche je Zeile: langsames Rauschen
	var half: Array[float] = []
	var fill: Array[float] = []
	var center: Array[float] = []
	var h_now := rng.randf_range(0.28, 0.4)
	var f_now := rng.randf_range(0.35, 0.6)
	var c_now := 0.5
	for y in H:
		h_now = clampf(lerpf(h_now, rng.randf_range(0.16, 0.46), 0.12), 0.1, 0.47)
		f_now = clampf(lerpf(f_now, rng.randf_range(0.05, 0.7), 0.08), 0.0, 0.75)
		c_now = clampf(lerpf(c_now, rng.randf_range(0.42, 0.58), 0.1), 0.4, 0.6)
		half.append(h_now)
		fill.append(f_now)
		center.append(c_now)
	# Längsschlieren: Lage quer (0..1), Breite in px, Stärke, Abrisse
	var lines := []
	for i in rng.randi_range(4, 8):
		lines.append([rng.randf_range(0.2, 0.8), rng.randf_range(0.6, 2.2), rng.randf_range(0.35, 0.95),
			rng.randf_range(0.0, TAU), rng.randf_range(0.04, 0.14)])
	var drops := []
	for i in rng.randi_range(3, 9):
		drops.append([Vector2(rng.randf_range(0.05, 0.95) * W, rng.randf_range(0.05, 0.95) * H), rng.randf_range(0.7, 1.9)])
	var color := BLOOD_COLOR.darkened(0.12)
	var img := Image.create(W, H, false, Image.FORMAT_RGBA8)
	for y in H:
		var v := (y + 0.5) / float(H)
		var ends := smoothstep(0.0, 0.1, v) * smoothstep(1.0, 0.88, v)   # weich ein- und ausblenden
		for x in W:
			var u := (x + 0.5) / float(W)
			var off := absf(u - center[y])
			var inside := clampf((half[y] - off) * W * 0.6, 0.0, 1.0)
			var alpha := fill[y] * inside
			for line: Array in lines:
				var lx: float = (float(line[0]) + 0.04 * sin(float(line[3]) + v * 9.0)) * W
				var d := absf(x + 0.5 - lx) / float(line[1])
				if d < 1.0:
					# Abrisse: die Schliere setzt aus und wieder ein (Sinus über die Länge, je Schliere eigene Phase/Dichte)
					var on := clampf(sin(float(line[3]) * 3.0 + v / float(line[4])) * 2.0 + 0.6, 0.0, 1.0)
					alpha = maxf(alpha, (1.0 - d) * float(line[2]) * on * inside)
			for drop: Array in drops:
				var dd := Vector2(x + 0.5, y + 0.5).distance_to(drop[0]) / float(drop[1])
				alpha = maxf(alpha, clampf((1.0 - dd) * 3.0, 0.0, 0.8))
			img.set_pixel(x, y, Color(color.r, color.g, color.b, clampf(alpha * ends, 0.0, 0.92)))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


## Blutlache: runde, weich gewellte Fläche, zur Mitte dunkler. 96 px, weil sie bis 3 m groß wird.
static func _pool_texture() -> ImageTexture:
	const N := 96
	var img := Image.create(N, N, false, Image.FORMAT_RGBA8)
	for y in N:
		for x in N:
			var v := Vector2(x + 0.5, y + 0.5) / N - Vector2(0.5, 0.5)
			var angle := atan2(v.y, v.x)
			var edge := 0.4 + 0.05 * sin(angle * 3.0 + 1.0) + 0.03 * sin(angle * 7.0)
			var r := v.length()
			var alpha := clampf((edge - r) * 30.0, 0.0, 0.93)
			var shade := BLOOD_COLOR.darkened(0.35 * clampf(1.0 - r / edge, 0.0, 1.0))
			img.set_pixel(x, y, Color(shade.r, shade.g, shade.b, alpha))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


# ==============================================================================
#  GELÄNDE
# ==============================================================================

## Liegt der Bezugspunkt eines Bodenflecks am Boden (höchstens GROUND_SNAP neben Terrain.ground_at)? Dann folgen die
## Flecken dem Hang. Auf Etagen, Dächern und ohne Gelände: false – alles bleibt flach wie bisher.
static func _on_slope(ref: Vector3) -> bool:
	return Terrain.active and absf(ref.y - Terrain.ground_at(ref.x, ref.z)) < GROUND_SNAP


## Fleck auf den Boden an SEINER Stelle (2 cm darüber wie die Bezugshöhe der Aufrufer) – nur am Hang.
static func _slope_spot(spot: Vector3, slope: bool) -> Vector3:
	if not slope:
		return spot
	return Vector3(spot.x, Terrain.ground_at(spot.x, spot.z) + 0.02, spot.z)


## Neigung des Bodens für das Decal (Projektionsachse) – nur am Hang, sonst senkrecht.
static func _slope_normal(spot: Vector3, slope: bool) -> Vector3:
	return Terrain.normal_at(spot.x, spot.z) if slope else Vector3.UP


## Höhenabstand zweier Punkte für Höhenbänder: mit Gelände über der Fahrbahn an der jeweiligen Stelle gemessen (billig –
## clear_around läuft über hunderte Decals), ohne Gelände genau der alte Unterschied.
static func _band_gap(a: Vector3, b: Vector3) -> float:
	return absf(Terrain.above_ground(a) - Terrain.above_ground(b))
