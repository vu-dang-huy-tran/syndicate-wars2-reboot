extends Node3D
## props.gd – Zerstörbare Objekte im Straßenraum: Kisten, Mülltonnen, Müllsäcke, Poller, Laternen, Bäume,
## Holo-Litfaßsäulen, Getränkeautomaten, Hologramm-Projektoren und Himmelswerbung.
##   Jede Waffe trifft sie (Kugeln, Laser, Strahlen: trace + damage), Explosionen beschädigen alles im Umkreis
##   und schleudern leichte Objekte weg. Flammen und Explosionen setzen Bäume, Kisten und Müllsäcke in Brand.
##   Kisten splittern, Säcke platzen, Tonnen und Poller fliegen davon, Laternen und Bäume knicken um, Bäume
##   brennen aus, Holo-Säulen zerspringen funkensprühend, Automaten kippen um und verlieren ihre Dosen,
##   Hologramme und Himmelswerbung flackern und erlöschen, 3D-Holo-Tänzerinnen reißen, zerfallen in Lichtsplitter, und ihr
##   Projektor geht aus (KINDS "holo_dancer", Abschnitt HOLO-TÄNZERINNEN).
## Die Objekte werden beim Aufbau über Gruppen markiert (street_builder, block_builder, advertising_builder).
## LOSER MÜLL: Kisten, Tonnen und Säcke des Straßenrands sind Jolt-Körper, die Figuren, Autos, Treffer und
##   Druckwellen verschieben (KINDS["loose"], LOOSE_*); ihr Bild bleibt im MultiMesh und folgt dem Körper.
## SORTENKATALOG: KINDS ist keine Zahlentabelle mehr, sondern das Rezept einer Sorte – Lebenspunkte und
##   Trefferzylinder wie bisher, dazu Fußpunkt, Brand, Trefferbild, Zerstörbild und Ton. Neue Objekte der Stadt
##   melden sich über die Gruppen "props" (eigener Knoten, Meta "kind") und "props_clutter" (MultiMesh, ein Prop
##   je Instanz) an; was erst später entsteht (Dachaufbau, Etage), kommt über add_object/add_clutter nach.
## BRENNEN kann jede Sorte mit flammable: Ein einziger Brandweg (ignite) baut Größe und Dauer aus dem
##   Trefferzylinder, verkohlt die Meshes, lässt Leichtes zusammenfallen und steckt Nachbarn an (_burn_round).
##   Tank, Treibstofftank, Generator und Trafo brennen nicht, sie EXPLODIEREN (KINDS["explodes"]).
## MÖBEL der Etagen (kind "furniture") meldet building_interiors nach dem Bau jeder Etage an (add_furniture):
##   Schweres (Schreibtisch, Theke, Regal, Bett) steht fest – Kollisionsquader und Ausweichhindernis – und
##   zerbricht erst unter Beschuss; Leichtes (Stuhl, Hocker, Pflanze, Kiste, Kleinkram) rennt ein Squad-Agent
##   einfach um (bump_at). Umgekipptes bleibt liegen und ist weiter zerschießbar.

const Config = preload("res://scripts/config.gd")
const MeshLod = preload("res://scripts/util/mesh_lod.gd")
const Fx = preload("res://scripts/combat/fx.gd")
const WeaponStats = preload("res://scripts/combat/weapon_stats.gd")
const Terrain = preload("res://scripts/world/terrain.gd")
const HoloDancer = preload("res://scripts/effects/holo_dancer.gd")
## Freie Karte (city.base = "freeform"): Bordsteinrichtung und Zebrastreifen aus dem GroundIndex (_free_spot)
const FreeformRuntime = preload("res://scripts/world/freeform/freeform_runtime.gd")
## Multiplayer Stufe 0 (2026-11-17): Netz-IDs der Objekte (_register)
const NetIds = preload("res://scripts/net/net_ids.gd")

const CELL := 8.0                 # Rastergröße für die schnelle Treffersuche
const TRACE_PAD := 1.0            # trace: so weit (m) neben dem Strahl werden Zellen noch durchsucht
const GRAVITY := 22.0
## Splitter und umgeworfene Tonnen bleiben liegen, bis die Müllabfuhr kommt – die Obergrenze MAX_PIECES
## begrenzt sie ohnehin. War 45 s: Die Spur einer Explosion war nach einer Minute spurlos weg.
const PIECE_LIFETIME := 900.0
const MAX_PIECES := 350
## GELÄNDE: Liegt die Landehöhe eines Stücks höchstens so weit neben dem Boden unter seinem Start, soll es auf dem
## Boden landen – und folgt dann im Flug dem Hang (siehe _follow_terrain). Sonst (Dach, Etage) bleibt die Höhe fest.
const PIECE_TERRAIN_FOLLOW := 0.8
## GELÄNDE: Loser Müll, dessen Unterkante nach dem Freirücken höchstens so weit neben dem Boden liegt, wird genau
## auf den Boden an SEINER Stelle gesetzt (siehe _make_loose). Weiter weg (Dach, Vordach) bleibt er, wo er ist.
const LOOSE_TERRAIN_SNAP := 1.0
## GELÄNDE: So weit UNTER der Fahrbahn an seiner Stelle ist ein Körper durch den Boden gefallen (gemessen: unter
## hochgesetzten Hausflächen am Hang fehlt Bodenkollision, weggerollter Müll fiel dort 7 m tief) – still abschreiben
## wie unter LOOSE_LOST_Y, statt ihn unsichtbar unter der Stadt weiterzuführen. Kostet nur bei wachen Körpern.
const LOOSE_UNDER_TERRAIN := 3.0
const HIT_EFFECT_MS := 90         # Treffer-Effekte höchstens so oft je Objekt (Minigun)
const IGNITE_DAMAGE := 45.0       # ab diesem Explosionsschaden fangen brennbare Objekte Feuer
## FEUER-DECKEL: Gemessen (Fenster, VSync aus, 15x15 Blöcke) 0 Brände 44,9 FPS | 30: 43,6 | 60: 36,0 |
## 120: 23,7. 24 gleichzeitige Straßenbrände kosten damit unter 1,5 FPS. Etagenmöbel zählen GETRENNT: Eine
## aufgeschnittene Etage voller Stühle würde sonst allein den Deckel der ganzen Stadt aufbrauchen, und
## draußen brennt nichts mehr. Über beidem deckelt fx.gd noch einmal global (FIRE_TOTAL_MAX).
const MAX_BURNING := 24
const MAX_FURNITURE_FIRES := 12
## Ablauf eines Brandes. Die Anteile stammen aus dem alten Baum- und Kistenbrand und gelten jetzt für jede
## Sorte: Der Baum (Feuer 1,1 / 11 s) verkohlte nach 2,5 s = 0,23 seiner Brenndauer, schrumpfte über die
## letzten 3 s und stand nach 11 s als verkohltes Gerippe da; die Kiste (0,5 / 6 s) fiel nach 3,5 s = 0,58 zusammen.
const CHAR_AT := 0.23
const CHAR_COOL := 14.0           # so lange glüht Verkohltes nach (Uniform "heat", shaders/charred.gdshader)
const SHRINK_SECONDS := 3.0       # Laub verbrennt in den letzten Sekunden zum Gerippe (KINDS["shrink"])
const BURN_COLLAPSE := 0.58       # Anteil der Brenndauer, nach dem eine Sorte ohne Restsubstanz zusammenfällt
const BURN_NO_FLAME := 2.0        # Deckel erreicht: nur verkohlen und nach dieser Zeit zerstören, ohne Flamme
const FIRE_LIGHT_SIZE := 0.8      # erst ab dieser Feuergröße eines der 10 Feuerlichter (fx.gd MAX_FIRE_LIGHTS)
## BRANDAUSBREITUNG: eine Runde alle SPREAD_TICK, je brennendem Objekt höchstens alle SPREAD_EVERY ein Versuch.
## Bei 24 Bränden sind das 16 Nachbarsuchen je Sekunde über je 1-9 Rasterzellen (CELL 8,0) mit rund 10 Tests –
## weniger, als eine einzige Explosion heute kostet. SPREAD_HEIGHT ist Pflicht: Ohne den senkrechten Abstand
## zündet eine Kiste im Erdgeschoss die Möbel im ersten Stock, weil das Raster nur x/z kennt.
const SPREAD_TICK := 0.5
const SPREAD_EVERY := 1.5
const SPREAD_REACH := 2.5
const SPREAD_CHANCE := 0.5
const SPREAD_HEIGHT := 2.0
## KETTENREAKTION (Tank, Treibstofftank, Generator, Trafo): Die Explosion kommt einen Wimpernschlag NACH der
## Zerstörung. So läuft eine Kette im Werkhof gestaffelt statt in einem Frame, und props.explosion ruft sich
## über destruction.explosion nicht selbst rekursiv auf.
## Gestapeltes (siehe _drop_stacked): So weit wird nach dem gesucht, was auf dem Zerstörten stand – ein
## Containerstapel ist 2,5 m breit und 1,4 m versetzt, 6 m decken jede Lage ab, ohne über die Rasterzelle
## hinauszugehen. Der Sturz kommt 0,25 s später, damit er als Folge lesbar bleibt.
const STACK_REACH := 6.0
const STACK_DELAY := 0.25
const EXPLODE_DELAY := 0.12
## Zerstörungstöne stadtweit: höchstens alle SMASH_SOUND_MS einer. Ohne Bremse belegt eine Kettenzerstörung
## alle 20 Weltstimmen (sound_effects.gd WORLD_VOICES, die älteste wird überschrieben) – dann hört man weder
## Schüsse noch Explosionen. Treffertöne bleiben zusätzlich je Objekt über HIT_EFFECT_MS gedrosselt.
const SMASH_SOUND_MS := 70
## EINSTURZ: So viele der begrabenen Objekte zeigen noch Splitter und Ton, der Rest verschwindet still.
const CRUSH_SHOWN := 2
## RAMMEN (ram, gerufen vom fahrenden Auto): Erst ab diesem Tempo reißt ein Wagen etwas um – sonst räumt jedes
## einparkende Fahrzeug die halbe Möblierung ab. Leichtes (bis RAM_LIGHT Lebenspunkte laut Katalog) fliegt weg
## und stirbt: Kiste 20, Sack 8, Tonne 35, Bank 30, Fass 35, Laterne 45. Schweres nimmt Schaden nach Tempo:
## 14 m/s sind 84 Punkte und reißen einen Getränkeautomaten (90) fast um, ein Baum (60) braucht drei Anläufe,
## ein Betonriegel (220) bleibt stehen.
const RAM_MIN_SPEED := 4.0
const RAM_LIGHT := 50.0
const RAM_DAMAGE := 6.0
## VERDICHTUNG von _props: Abmelden markiert nur (removed) und räumt die Rasterzellen; die Liste wird erst neu
## gebaut, wenn ein Viertel von ihr tot ist. remove_furniture baute sie bei JEDEM Aufruf neu auf und läuft je
## Etagenwechsel – bei ~8000 Props war das der teuerste Posten des Wechsels.
const COMPACT_SHARE := 0.25
const COMPACT_MIN := 256
## Möbel: ab dieser Stellfläche (m²) ODER Höhe steht ein Stück fest (Kollision + Hindernis), darunter wird
## es umgerannt. Lebenspunkte von klein (Hocker) bis groß (Theke), linear über die Stellfläche bis 3 m².
const FURNITURE_HEAVY_AREA := 1.0
const FURNITURE_HEAVY_TOP := 1.5
const FURNITURE_HEALTH := Vector2(18.0, 90.0)
## Kollisionsquader eines Möbels reichen höchstens so hoch: Gemessen ragten 153 schwere Erdgeschoss-Stücke über
## Config.FLOOR_HEIGHT (bis 4,8 m, meist wegen eines Hologramms darauf) in die Etage darüber und hielten dort
## Figuren fest. 2,4 m bleibt unter der Deckenplatte; getroffen wird trotzdem der ganze Zylinder (prop.height).
const FURNITURE_COLLISION_TOP := 2.4
## SCHIEBEN: Wer gegen ein schweres Möbel läuft, schiebt es mit PUSH_SPEED seitlich aus seinem Weg (weg von der
## Linie, auf der er läuft) – statt daran hängen zu bleiben. Weiter als PUSH_MAX von seinem Platz geht es nicht;
## steht die Figur dann immer noch davor, kippt das Stück um und ist aus dem Weg.
## OHNE TON: Schieben und Umkippen in einer Etage sind stumm. Der Ton dafür war das Schuss-Sample
## "ricochet" und lief beim Schieben alle 450 ms erneut – bei vier Agenten quer durch eine möblierte
## Etage ein Dauerklackern. Zerstören (wegtreten, Beschuss) behält seinen Ton, das ist ein Ereignis.
const PUSH_SPEED := 1.6
const PUSH_MAX := 1.4
## WEGTRETEN: So lange muss ein Möbel eine Figur festhalten (sie stößt dagegen und kommt trotzdem kaum
## vom Fleck), bis sie es zerbricht. Schieben allein reicht in engen Räumen nicht – dort drückt das Stück
## gegen die Wand und geht keinen Zentimeter weiter. Nur Figuren mit kicks_furniture (alle außer der
## Zivilbevölkerung) treten; die Zeit zählt je Möbel, nicht je Figur.
## 0,6 s: kürzer als der Weg bis PUSH_MAX (1,4 m bei 1,6 m/s = 0,88 s). Sonst kippt das Stueck vorher von
## selbst um und niemand träte je etwas kaputt.
const KICK_SECONDS := 0.6
const KICK_SPEED := 0.5           # darunter gilt die Figur als festgehalten (m/s, waagerecht)
const BUMP_REACH := 0.35          # so weit greift eine laufende Figur über ihren Mittelpunkt hinaus in ein Möbel
## LOSER MÜLL (Wunsch 2026-09-27: "der müll auf den straßen sind physikalische objekte die man verschieben kann").
## Kisten, Tonnen und Säcke des Straßenrands sind echte Jolt-Körper (RigidBody3D auf Config.LAYER_LOOSE) statt fester
## Kollisionsquader – welche Sorte das ist, sagt der Katalog (KINDS["loose"]). Das BILD bleibt das MultiMesh (ein
## Draw Call je Sorte): _sync_loose schreibt Instanz, Fußpunkt und Rasterzellen nur für WACHE Körper nach, und die
## allermeisten schlafen. Die Figuren schieben den Müll, ohne selbst dagegen zu laufen – ihre Maske kennt das Bit
## nicht, Jolt bewegt die CharacterBody3D kinematisch und drückt den Körper aus dem Weg (geprüft: die Figur behält
## ihr Tempo, der Sack rutscht vor ihr her). Ins NavMesh wird der Müll NICHT mehr eingestanzt (street_builder legt
## seine Platzhalter-Quader auf LAYER_LOOSE, das Backen sieht nur GROUND | BUILDINGS): Mit Löchern liefen alle
## Figuren um jede Kiste herum und schöben nie etwas. Poller bleiben fest (sie sind eingelassen).
const LOOSE_LINEAR_DAMP := 0.4
const LOOSE_ANGULAR_DAMP := 1.2   # Tonnen rollen nach dem Umkippen ein paar Meter, nicht die Straße hinunter
## Schwerkraft wie alle anderen Körper des Spiels (Ragdolls Config.RAGDOLL_GRAVITY_SCALE, Waffen, Rauchdosen):
## Mit 9,8 schwebte der Müll neben den Leichen und Splittern derselben Explosion.
const LOOSE_GRAVITY := 1.5
## FREIRÜCKEN beim Anlegen: street_builder würfelt ohne Abstandsprüfung, und alles, was auf einem Wahrzeichen-Block
## landet, wandert auf Block (1,0) direkt neben dem Start – dort lagen rund 120 Stücke auf einer Linie ineinander.
## Als feste Quader war das egal, als Körper spränge der ganze Haufen beim ersten Anstoßen auseinander. Also längs
## des Bordsteins um diese Schritte verschieben, bis weder anderer Müll noch ein Hindernis (LAYER_BUILDINGS |
## RAILING) im Weg ist; findet sich nichts, bleibt das Stück weg. Keine Zufallszüge: gleiche Stadt bei jedem Start.
const LOOSE_SHIFTS := [0.0, 0.8, -0.8, 1.6, -1.6, 2.4, -2.4, 3.2, -3.2]
## Faktor auf die halbe Diagonale eines Quaders. 1,0 = Umkreis: Zwei gedrehte Kisten können sich dann nicht mehr
## berühren (0,9 ließ Ecke an Ecke bis zu 10 cm Überlappung zu – mitten im ersten Bild, auf Block (1,0)).
const LOOSE_GAP := 1.0
## Freigerückt wird nur bis hierher (Abstand längs des Bordsteins von der Blockmitte): street_builder hält die
## Zugänge zu den Zebrastreifen frei, und ohne NavMesh-Loch schöben die Passanten dort alles auf die Fahrbahn.
const LOOSE_ALONG_MAX := Config.SIDEWALK_SIZE / 2.0 - Config.CROSSWALK_OFFSET - Config.CROSSWALK_WIDTH - 0.5
## Wird ein Körper entfernt (zerstört, losgerissen), wachen die Nachbarn in diesem Umkreis auf – Jolt weckt nichts,
## was auf einem verschwundenen Körper schläft, und ein Sack auf einer zerschossenen Kiste hinge in der Luft.
const LOOSE_WAKE_REACH := 1.3
## So viele Physikbilder bleibt ein von uns geweckter Körper in _loose_awake, auch wenn er noch als schlafend gilt.
## Wer von AUSSEN nur sleeping = false setzt (Schwarzes Loch), bekommt kein sleeping_state_changed – fiele er vor
## dem ersten Anstoßen aus der Liste, kreiste er danach unsichtbar, und sein Bild stünde am alten Platz.
const LOOSE_WAKE_GRACE := 4
## Druckwelle: Loser Müll fliegt noch bis zum LOOSE_BLAST_RING-fachen Schadensradius weg. Innerhalb des Radius
## geht fast alles zu Bruch (Sack 8, Kiste 20, Tonne 35 Lebenspunkte) – ohne den Ring sähe man von der Physik bei
## einer Explosion nichts. Tempo am Explosionsort LOOSE_BLAST_SPEED, linear bis null am Ringrand.
const LOOSE_BLAST_RING := 1.8
const LOOSE_BLAST_SPEED := 18.0
## ... aber nicht durch Decken und Wände: höchstens so viel Höhenunterschied (mindestens LOOSE_BLAST_BAND, bei großen
## Explosionen der halbe Radius), und zwischen Explosion und Stück darf kein Gebäude stehen (ein Strahl je Stück).
## Sonst trat eine Ladung im zweiten Stock den Müll auf dem Gehweg, und eine Rakete an der Rückseite eines Hauses
## den an seiner Vorderseite.
const LOOSE_BLAST_BAND := 2.5
## Treffer schubsen: so viele m/s je Schadenspunkt, höchstens LOOSE_SHOT_MAX; unter LOOSE_SHOT_MIN gar nicht (die
## Flamme und die Lanze treffen je Bild mit kleinen Werten – gedrosselt ist es ohnehin über HIT_EFFECT_MS).
## 0,12 war zu wenig (gemessen): Eine Tonne, mit 12 Schaden über ihrer Mitte getroffen, wippte bei Schwerkraft 1,5
## nur zurück (1 cm) – zum Kippen braucht sie gut 1,6 J/kg. 0,2 kippt und rollt sie.
const LOOSE_SHOT_PUSH := 0.2
const LOOSE_SHOT_MAX := 4.0
const LOOSE_SHOT_MIN := 0.25
## Ab diesem Tempo rechnet Jolt den Körper kontinuierlich (sonst fällt er durch die 0,1 m dicke Gehwegplatte).
## Nur solange er fliegt: CCD auf ALLEN Körpern kostete bei den Ragdolls das Dreifache an Physikzeit.
const LOOSE_CCD_SPEED := 7.0
const LOOSE_LOST_Y := -30.0       # darunter ist ein Körper aus der Welt gefallen und wird still abgeschrieben

## SORTENKATALOG – das Rezept jeder Sorte. PFLICHT sind health, radius (Trefferzylinder, waagerecht), height
## (Zylinderhöhe über dem Fußpunkt) und flammable. Alles andere ist freiwillig und hat einen Vorgabewert:
##   "foot": Vector3      Versatz vom Knotenursprung zum FUSSPUNKT – löst die alten Handkorrekturen in setup()
##                        ab. Ein Meta "prop_foot" am Knoten sticht ihn, ein Meta "prop_height" die Höhe.
##   "aerial": bool       hängt unerreichbar hoch: kein Strahltreffer, kein Flammenkegel, kein Zerquetschen beim
##                        Einsturz, und die Explosion misst zur Zylindermitte statt zum Fußpunkt. (Das waren
##                        vier hartverdrahtete sky_ad-Ausnahmen.)
##   "no_trace": bool     Explosionsziel, aber kein Direktschussziel – für flaches Zeug, dessen runde
##                        Trefferblase Schüsse daneben schlucken würde.
##   "explosive_only": bool  nur Explosionen (damage mit explosive = true) kosten Leben – Kugeln, Strahlen, Flammen
##                        und Rammen schlagen nur Funken (_hit_effect, gedrosselt). Das HQ-Radar (hq_radar.gd).
##   "burn": Vector2     (Feuergröße, Brenndauer in s); ohne Angabe aus radius/height gerechnet.
##   "char": bool         die Meshes verkohlen während des Brandes (shaders/charred.gdshader).
##   "crown": String      Mesh-Klasse des brennenden Teils (Laubkrone): Dort sitzen Flamme und Schrumpfen.
##   "shrink": Vector3    Zielmaßstab der Krone am Brandende – Laub verbrennt zum Gerippe.
##   "rest": float        Restsubstanz: Nach dem Ausbrennen bleibt das Objekt mit so vielen Lebenspunkten
##                        stehen. OHNE "rest" fällt es zusammen (siehe BURN_COLLAPSE).
##   "explodes": Vector2  (Radius, Schaden): Die Sorte EXPLODIERT beim Zerstören, statt zu brennen.
##   "hit": String        Trefferbild: splinter (Späne im eigenen Material) | sparks (Metall) | dust (Beton) |
##                        glass (Glas/Neon, blaue Funken).
##   "hit_bits": Vector4  (Anzahl, Kantenlänge, Tempo, Bodenversatz) der Späne; Vorgabe (3, 0,1, 3,0, 0).
##   "smash": String      Zerstörbild des GENERISCHEN Wegs: vanish | topple | fling | shatter | glitch.
##   "sound"/"pitch"/"db" Ton beim Zerstören. Es gibt nur die drei Samples ricochet, ricochet_3 und
##                        lampost_blown (audio/sfx/combat) – der Sortencharakter entsteht über Tonhöhe und
##                        Lautstärke, wie schon beim Baum (lampost_blown, -10 dB, 0,55).
##   "loose": Dictionary  NUR MultiMesh-Sorten: jede Instanz wird ein RigidBody3D (siehe LOOSE_*). mass (kg),
##                        size (Kollisionsmaß, Mitte = Instanzursprung), round (Zylinder statt Quader – rollt nach
##                        dem Umkippen), hull (konvexe Linse aus size, z. B. der Sack), friction, bounce, fling
##                        (Faktor auf Druckwelle und Rammen: leicht fliegt weiter), bump (Ton beim Rammen:
##                        [Sample, dB, Tonhöhe], leer = stumm).
## Die ELF alten Sorten haben ihr eigenes, handgebautes Zerstörbild (siehe _destroy) und brauchen deshalb weder
## "smash" noch "sound": Sie sollen sich auf den Zentimeter verhalten wie bisher.
## RADIUS DER NEUZUGÄNGE: halbe Diagonale der Grundfläche, aber gedeckelt. Der Trefferzylinder ist rund – eine
## 1,8 m lange Bank mit Radius 0,95 verschluckt Schüsse, die einen halben Meter daneben vorbeigehen. Lieber 0,6
## und dafür ehrlich: Was daneben geht, geht daneben. Runde Körper (Tank, Fass, Mast) sind ohnehin exakt.
const KINDS := {
	# --- Straßenkram im MultiMesh (street_builder): kein eigener Knoten, ein Prop je Instanz ---
	# Kiste, Tonne und Sack sind loser Müll ("loose"): Maße wie die alten Kollisionsquader aus street_builder. Der
	# Sack bekommt eine flache Linsenhülle ("hull") wie sein Bild (Kugel 0,8 x 0,55): Mit einem Quader lag ein
	# umgekippter Sack 9 cm im Belag; die Linse rollt von selbst zurück auf ihre flache Seite.
	"crate": {"health": 20.0, "radius": 0.45, "height": 0.8, "flammable": true,
		"burn": Vector2(0.5, 6.0), "hit": "splinter",
		"loose": {"mass": 10.0, "size": Vector3(0.7, 0.7, 0.7), "round": false, "friction": 0.8, "bounce": 0.1,
			"fling": 1.0, "bump": ["ricochet_3", -10.0, 0.45]}},
	"bin": {"health": 35.0, "radius": 0.4, "height": 0.95, "flammable": false, "hit": "sparks",
		"loose": {"mass": 12.0, "size": Vector3(0.66, 0.9, 0.66), "round": true, "friction": 0.6, "bounce": 0.15,
			"fling": 0.9, "bump": ["ricochet", -7.0, 0.7]}},
	"bag": {"health": 8.0, "radius": 0.45, "height": 0.55, "flammable": true,
		"burn": Vector2(0.5, 6.0), "hit": "splinter", "hit_bits": Vector4(3, 0.1, 2.0, 0.0),
		"loose": {"mass": 3.0, "size": Vector3(0.72, 0.5, 0.72), "round": true, "hull": true, "friction": 1.0,
			"bounce": 0.02, "fling": 1.25, "bump": []}},
	"bollard": {"health": 80.0, "radius": 0.15, "height": 1.0, "flammable": false, "hit": "sparks"},
	# --- Eigene Knoten der Straße (street_builder, block_builder, advertising_builder) ---
	"lamp": {"health": 45.0, "radius": 0.25, "height": 4.2, "flammable": false, "hit": "sparks"},
	# Baum: Der Kübelkörper sitzt 0,35 m über dem Boden, der Baum wächst von seiner Oberkante (nochmal 0,35).
	# Gebrannt wird in der Krone, nicht am Kübel – darum "crown", und verkohlt werden nur Krone und Stamm.
	"tree": {"health": 60.0, "radius": 1.0, "height": 4.3, "flammable": true,
		"foot": Vector3(0.0, 0.35, 0.0), "burn": Vector2(1.1, 11.0), "char": true, "crown": "SphereMesh",
		"shrink": Vector3(0.5, 0.65, 0.5), "rest": 20.0, "hit": "splinter", "hit_bits": Vector4(4, 0.12, 2.5, -0.3)},
	"ad_column": {"health": 70.0, "radius": 0.65, "height": 2.8, "flammable": false, "hit": "glass"},
	"vending": {"health": 90.0, "radius": 0.65, "height": 1.9, "flammable": false,
		"foot": Vector3(0.0, -0.95, 0.0), "hit": "glass"},
	"holo": {"health": 40.0, "radius": 0.7, "height": 3.0, "flammable": false, "hit": "glass"},
	"sky_ad": {"health": 150.0, "radius": 5.0, "height": 6.0, "flammable": false,
		"foot": Vector3(0.0, -3.0, 0.0), "aerial": true, "hit": "glass"},
	"furniture": {"health": 30.0, "radius": 0.5, "height": 1.0, "flammable": false,  # je Stück überschrieben (add_furniture)
		"char": true, "hit": "splinter", "hit_bits": Vector4(2, 0.07, 2.5, 0.0)},

	# --- NEU: Hof, Platz und Wahrzeichen. Maße aus den Bauzeilen, nicht geraten. ---
	# Holzbank 1,8 x 0,45 x 0,5 (block_builder._hof_sitzecke): Holz, also Späne und Feuer.
	"bench": {"health": 30.0, "radius": 0.6, "height": 0.5, "flammable": true,
		"burn": Vector2(0.55, 7.0), "char": true, "hit": "splinter", "smash": "vanish",
		"sound": "ricochet", "db": -7.0, "pitch": 0.6},
	# Parkbank 2,1 x 0,56 (park.gd): Holzlatten auf Wangen – dieselbe Sprache wie die Hofbank.
	"park_bench": {"health": 30.0, "radius": 0.6, "height": 0.85, "flammable": true,
		"burn": Vector2(0.55, 7.0), "char": true, "hit": "splinter", "smash": "vanish",
		"sound": "ricochet", "db": -7.0, "pitch": 0.6},
	# Steinlaterne des Zentralparks: Fuß 0,84, Schaft, Lichtkammer, Pyramidendach – zusammen gut 2,1 m Stein.
	"park_lamp": {"health": 45.0, "radius": 0.42, "height": 2.15, "flammable": false,
		"hit": "dust", "smash": "topple", "sound": "ricochet_3", "db": -4.0, "pitch": 0.5},
	# Hofsäule mit Leuchtscheibe (block_builder): 5 m Beton mit Neonring – sie zerspringt wie die Holo-Säule.
	"holo_column": {"health": 60.0, "radius": 0.75, "height": 5.0, "flammable": false,
		"hit": "glass", "smash": "shatter", "sound": "lampost_blown", "db": -3.0, "pitch": 1.1},
	# Lichtstele im Wasserplatz-Becken: 0,22 x 2,6 x 0,22 Neon, ohne Kollision (sie steht im begehbaren Wasser).
	"stele": {"health": 22.0, "radius": 0.2, "height": 2.6, "flammable": false,
		"hit": "glass", "smash": "shatter", "sound": "lampost_blown", "db": -6.0, "pitch": 1.4},
	# Mastleuchte (Parkplatz, Kraftwerk): Träger-Node mit Schaft und Kopf – sie knickt um wie eine Laterne.
	"mast_lamp": {"health": 45.0, "radius": 0.3, "height": 4.4, "flammable": false,
		"hit": "sparks", "smash": "topple", "sound": "lampost_blown", "db": -6.0, "pitch": 0.95},
	# Flutlichtmast des Stadions: 20-24 m, die echte Höhe kommt als Meta "prop_height" mit.
	"floodlight": {"health": 120.0, "radius": 0.6, "height": 22.0, "flammable": false,
		"hit": "sparks", "smash": "topple", "sound": "lampost_blown", "db": -2.0, "pitch": 0.55},
	# Bannermast des Tempels: 10 m Metall, daran 1,8 x 6,0 m Tuch – das einzige Stoffziel im Bestand, und ein
	# brennendes Banner an einem 10-m-Mast liest man aus der Kamera sofort.
	"banner_mast": {"health": 35.0, "radius": 0.3, "height": 10.0, "flammable": true,
		"burn": Vector2(0.9, 9.0), "char": true, "hit": "splinter", "smash": "topple",
		"sound": "lampost_blown", "db": -5.0, "pitch": 0.7},
	# Feuerschale (Tempel, Unterschlupf): r 0,65-0,8, Glut und Flamme hängen schon als Kinder daran.
	"brazier": {"health": 50.0, "radius": 0.8, "height": 1.4, "flammable": true,
		"burn": Vector2(0.8, 8.0), "char": true, "hit": "dust", "smash": "topple",
		"sound": "ricochet_3", "db": -4.0, "pitch": 0.7},
	# Fass (Feuerfass, Trommel): r 0,42 x 1,0, rollt und fliegt davon.
	"barrel": {"health": 35.0, "radius": 0.45, "height": 1.0, "flammable": true,
		"burn": Vector2(0.6, 7.0), "char": true, "hit": "sparks", "smash": "fling",
		"sound": "ricochet", "db": -4.0, "pitch": 0.85},
	# Große Holzkiste (Kaserne, Unterschlupf) – nicht mit der MultiMesh-Sorte "crate" verwechseln.
	"crate_big": {"health": 45.0, "radius": 0.75, "height": 1.3, "flammable": true,
		"burn": Vector2(0.7, 7.0), "char": true, "hit": "splinter", "smash": "vanish",
		"sound": "ricochet", "db": -6.0, "pitch": 0.6},
	# Seecontainer 6,0 x 2,6 x 2,5: Radius 1,6 statt der halben Diagonale 3,25 – die Enden treffen ohnehin
	# zuerst seine Kollisionsbox, und eine 3-m-Blase würde die halbe Gasse leerschlucken.
	"container": {"health": 160.0, "radius": 1.6, "height": 2.6, "flammable": false,
		"hit": "sparks", "smash": "vanish", "sound": "lampost_blown", "db": -3.0, "pitch": 0.45},
	# Betonriegel des Polizei-Vorplatzes 0,34 x 0,95 x 2,6: massiv, er kippt nur um.
	"barrier": {"health": 220.0, "radius": 0.7, "height": 0.95, "flammable": false,
		"hit": "dust", "smash": "topple", "sound": "ricochet_3", "db": -3.0, "pitch": 0.45},
	# Torpylon 0,55 x 2,7 (Polizei, Kraftwerk).
	"gate_post": {"health": 90.0, "radius": 0.4, "height": 2.7, "flammable": false,
		"hit": "dust", "smash": "topple", "sound": "ricochet_3", "db": -4.0, "pitch": 0.6},
	# Poller als EIGENER Körper (Polizei-Vorplatz). Er heißt nicht "bollard", weil das die MultiMesh-Sorte ist
	# und deren Zerstörbild ungeprüft auf prop.clutter zugreift.
	"bollard_post": {"health": 80.0, "radius": 0.2, "height": 0.95, "flammable": false,
		"hit": "sparks", "smash": "fling", "sound": "ricochet", "db": -4.0, "pitch": 0.8},
	# Drachensockel des Casinos: Scheibe, Goldmast und Hologramm-Drache als Kinder.
	"pedestal": {"health": 70.0, "radius": 0.8, "height": 5.5, "flammable": false,
		"hit": "dust", "smash": "shatter", "sound": "ricochet_3", "db": -3.0, "pitch": 0.55},
	# Großer Torlampion (Casino): Papier und Licht, brennt sofort und ist dann weg.
	"lantern": {"health": 18.0, "radius": 0.45, "height": 1.1, "flammable": true,
		"burn": Vector2(0.45, 5.0), "hit": "glass", "smash": "vanish",
		"sound": "lampost_blown", "db": -8.0, "pitch": 1.5},
	# --- EXPLODIERENDE Sorten: Sie brennen NICHT, sie gehen hoch (Kettenreaktion im Werkhof, im Umspannfeld
	# und auf dem Kasernenhof). Radius und Schaden liegen bewusst unter der Rakete (4,5 / 110), damit eine
	# Kette Gebäude beschädigt, aber nicht den halben Block einreißt.
	"tank": {"health": 140.0, "radius": 2.2, "height": 5.5, "flammable": false,
		"explodes": Vector2(6.0, 120.0), "hit": "sparks", "smash": "vanish",
		"sound": "lampost_blown", "db": -1.0, "pitch": 0.4},
	"fuel_tank": {"health": 70.0, "radius": 0.9, "height": 2.3, "flammable": false,
		"explodes": Vector2(5.0, 95.0), "hit": "sparks", "smash": "vanish",
		"sound": "lampost_blown", "db": -2.0, "pitch": 0.5},
	"generator": {"health": 160.0, "radius": 2.0, "height": 2.5, "flammable": false,
		"explodes": Vector2(4.5, 75.0), "hit": "sparks", "smash": "vanish",
		"sound": "lampost_blown", "db": -2.0, "pitch": 0.45},
	"transformer": {"health": 120.0, "radius": 1.5, "height": 2.4, "flammable": false,
		"explodes": Vector2(4.0, 65.0), "hit": "sparks", "smash": "shatter",
		"sound": "lampost_blown", "db": -2.0, "pitch": 0.65},
	# --- Dachaufbauten (rooftop.gd). Sie entstehen erst beim ersten Betreten und melden sich über
	# add_object() nach – props.setup() hat sie noch nicht gesehen.
	"roof_unit": {"health": 70.0, "radius": 0.9, "height": 1.4, "flammable": false,
		"hit": "sparks", "smash": "vanish", "sound": "lampost_blown", "db": -4.0, "pitch": 0.6},
	"roof_dish": {"health": 25.0, "radius": 0.5, "height": 0.8, "flammable": false,
		"hit": "sparks", "smash": "topple", "sound": "ricochet", "db": -5.0, "pitch": 0.9},
	"roof_tank": {"health": 90.0, "radius": 1.1, "height": 2.4, "flammable": false,
		"hit": "sparks", "smash": "topple", "sound": "lampost_blown", "db": -3.0, "pitch": 0.5},
	# HQ-Radar auf dem Dach einer Fraktionszentrale (scripts/world/hq_radar.gd, angemeldet von HqRadar.build über
	# add_object). Nur Explosionen zählen: Eine HE-Ladung daneben (160, gemessen 1,2 m über dem Fuß – bis knapp 3 m vom
	# Mast, z. B. am Hack-Standplatz) oder zwei Raketen (2 x 110) zerstören es; eine Rakete oder ein Stolperdraht nicht.
	# Das Radar hört über Prop.on_destroyed mit (Zustand DESTROYED, Brand, Ruß), bevor prop_destroyed gesendet wird.
	"hq_radar": {"health": 130.0,"radius": 1.0, "height": 3.4, "flammable": false, "explosive_only": true,
		"hit": "sparks", "smash": "topple", "sound": "lampost_blown", "db": -2.0, "pitch": 0.6},
	# --- ORIGINAL-OBJEKTE (swars_objects.gd), aufgestellt vom Missionseditor (city_edits, Einteilung in
	# SwarsObjectPhysics.classify). Die FESTEN Sorten sind no_trace: Ein 8 m langer Zaun mit 0 cm Dicke hat keinen
	# ehrlichen Trefferzylinder – getroffen wird er über seinen Kollisionskörper (prop_of, combat._trace), die
	# Explosion misst über prop_reach. health ist hier nur der Rückfall und die Rammgrenze (RAM_LIGHT: bis 50 wird
	# umgefahren); die echten Lebenspunkte kommen je Objekt aus seiner Größe (Meta "prop_health").
	"swo_fence": {"health": 45.0, "radius": 0.3, "height": 2.0, "flammable": false, "no_trace": true,
		"hit": "sparks", "smash": "topple", "sound": "lampost_blown", "db": -6.0, "pitch": 0.8},
	"swo_barrier": {"health": 120.0, "radius": 0.6, "height": 1.2, "flammable": false, "no_trace": true,
		"hit": "dust", "smash": "topple", "sound": "lampost_blown", "db": -4.0, "pitch": 0.6},
	"swo_post": {"health": 60.0, "radius": 0.3, "height": 2.5, "flammable": false, "no_trace": true,
		"hit": "sparks", "smash": "topple", "sound": "lampost_blown", "db": -6.0, "pitch": 0.9},
	"swo_lamp": {"health": 45.0, "radius": 0.3, "height": 4.4, "flammable": false, "no_trace": true,
		"hit": "sparks", "smash": "topple", "sound": "lampost_blown", "db": -6.0, "pitch": 1.0},
	"swo_box": {"health": 110.0, "radius": 0.8, "height": 1.5, "flammable": false, "no_trace": true,
		"hit": "sparks", "smash": "vanish", "sound": "lampost_blown", "db": -4.0, "pitch": 0.55},
	"swo_marker": {"health": 25.0, "radius": 0.4, "height": 0.6, "flammable": false, "no_trace": true,
		"hit": "sparks", "smash": "vanish", "sound": "ricochet", "db": -8.0, "pitch": 1.2},
	# LOSE Original-Objekte (Kisten, Schrott): ein RigidBody3D aus SwarsObjects.instantiate_loose, angemeldet über die
	# Gruppe "props_loose" (add_loose_node). Kein MultiMesh – der Körper ist zugleich das Bild, "vanish" gibt ihn über
	# _drop_body frei. "loose" braucht es trotzdem: Druckwelle, Rammen und Freirücken lesen fling, bump und size.
	"swo_crate": {"health": 30.0, "radius": 0.5, "height": 1.0, "flammable": false,
		"hit": "sparks", "smash": "vanish", "sound": "ricochet_3", "db": -6.0, "pitch": 0.7,
		"loose": {"mass": 25.0, "size": Vector3(0.9, 0.9, 0.9), "round": false, "friction": 0.8, "bounce": 0.1,
			"fling": 0.9, "bump": ["ricochet_3", -9.0, 0.45]}},
	"swo_crate_wood": {"health": 25.0, "radius": 0.5, "height": 1.0, "flammable": true,
		"burn": Vector2(0.6, 7.0), "hit": "splinter", "smash": "vanish", "sound": "ricochet_3", "db": -6.0, "pitch": 0.6,
		"loose": {"mass": 25.0, "size": Vector3(0.9, 0.9, 0.9), "round": false, "friction": 0.8, "bounce": 0.1,
			"fling": 1.0, "bump": ["ricochet_3", -9.0, 0.45]}},
	"swo_scrap": {"health": 30.0, "radius": 0.5, "height": 0.8, "flammable": false,
		"hit": "sparks", "smash": "vanish", "sound": "ricochet_3", "db": -6.0, "pitch": 0.55,
		"loose": {"mass": 25.0, "size": Vector3(0.9, 0.9, 0.9), "round": false, "friction": 0.8, "bounce": 0.1,
			"fling": 1.0, "bump": ["ricochet_3", -9.0, 0.45]}},
	# --- STROMNETZ (scripts/world/power_grid.gd, Nutzer 2026-10-13): Hauskasten an der Fassade neben der Tür (0,5 x 0,8 x 0,25,
	# Fuß = Unterkante 0,9 m über dem Boden) und Blockverteiler am Gehweg (1,4 x 1,7 x 0,7). Zerstört bleiben beide als Wrack
	# STEHEN (eigener Zweig _break_power: Knoten, Kollision und Rasterplatz bleiben), denn jeder kann sie reparieren – das Netz
	# setzt sie über revive() wieder instand. Der Verteiler geht mit einer kleinen elektrischen Explosion hoch ("explodes":
	# Radius 3, Schaden 30 – Kästen und Möbel daneben, keine Häuser).
	"power_box": {"health": 40.0, "radius": 0.3, "height": 0.8, "flammable": false, "hit": "sparks",
		"sound": "ricochet", "db": -6.0, "pitch": 1.3},
	"power_grid": {"health": 120.0, "radius": 0.8, "height": 1.7, "flammable": false, "hit": "sparks",
		"explodes": Vector2(3.0, 30.0), "sound": "lampost_blown", "db": -2.0, "pitch": 0.75},
	# --- 3D-HOLO-TÄNZERIN (effects/holo_dancer.gd; Nutzer 2026-10-20: „warum gehen die holo tänzer nicht kaputt wenn ich die
	# beschieße?“). Angemeldet über HoloDancer.on_born bzw. die Gruppe "holo_dancers" (_watch_dancer), NICHT über "props" (die
	# Gruppe lesen auch Editor und Reklame). Radius, Höhe und Lebenspunkte je Figur aus Größe und Tanz (_enlist_dancer); die
	# Werte hier gelten für eine lebensgroße Stehende: zwei Uzi-Treffer. Licht ist kein Hindernis: keine Deckung, Autos fahren
	# hindurch (Prop.ghost). Zerstörbild im eigenen Zweig (_break_dancer).
	"holo_dancer": {"health": 14.0, "radius": 0.36, "height": 1.78, "flammable": false, "hit": "glass",
		"sound": "lampost_blown", "db": -6.0, "pitch": 1.7},
}
## Rezept für eine Sorte, die es nicht gibt: Ein Tippfehler im Meta "kind" soll den Stadtaufbau nicht mitten
## im Bau abreißen. _make meldet ihn per push_error und baut das Objekt generisch weiter.
const FALLBACK_KIND := {"health": 30.0, "radius": 0.4, "height": 1.0, "flammable": false,
	"hit": "sparks", "smash": "vanish"}

## Deckungssuche der NPCs (cover_near): dünner als dieser Radius deckt nichts (Laterne, Pfosten, Zaun), und wer mehr als
## COVER_MAX_DY höher oder tiefer steht, ist auf einer anderen Etage oder einem Dach.
const COVER_MIN_RADIUS := 0.35
const COVER_MAX_DY := 1.5

## HOLO-TÄNZERINNEN (KINDS "holo_dancer"): Bezugsgröße für Lebenspunkte und Effekte (eine 22-m-Figur hält gut 12-mal so viel aus
## wie eine lebensgroße – zwei Raketen), Zahl der Lichtsplitter, und das Raster, auf dem sich das Gedächtnis der zerschossenen
## ihren Fußpunkt merkt (25 cm: dieselbe Figur, wenn ihre Etage neu gebaut wird).
const DANCER_LIFE_SIZE := 1.78
const DANCER_SHARDS := Vector2i(8, 26)
const DANCER_KEY_STEP := 4.0


class Prop:
	var kind := ""
	var spec := {}                    # sein Rezept aus KINDS – einmal beim Anmelden geholt, nie wieder gesucht
	var node: Node3D                  # eigener Knoten – oder null bei MultiMesh-Clutter
	var clutter: MultiMeshInstance3D
	var index := -1
	var collision: CollisionShape3D
	var position := Vector3.ZERO      # Fußpunkt
	var radius := 0.5
	var height := 1.0
	var health := 1.0
	var burning := false
	var destroyed := false
	var last_hit_ms := 0
	## Aus dem Rezept vorgeholt, weil trace/explosion/burn_cone sie für JEDEN Kandidaten lesen: ein Feldzugriff
	## statt einer Wörterbuchsuche mit Zeichenkettenschlüssel.
	var flammable := false            # brennbar (bei Möbeln je Stück, siehe add_furniture)
	var fixture := false              # Festeinbau: kippt nicht (Aufzugstür, Deckenrig, Geländer)
	var aerial := false               # hängt unerreichbar hoch (Himmelswerbung)
	var no_trace := false             # kein Direktschussziel
	var explosive_only := false       # nur Explosionen schaden (KINDS["explosive_only"])
	## Wer mithören will, wenn GENAU dieses Objekt zerstört oder begraben wird (HQ-Radar): gerufen mit (buried: bool),
	## vor prop_destroyed. Leer = niemand. Ein freigegebener Empfänger macht die Callable ungültig – wird geprüft.
	var on_destroyed := Callable()
	## Brand
	var fire: Node3D                  # der laufende Brand – damit er mit dem Objekt stirbt
	var burn_left := 0.0              # Sekunden bis zum Ausbrennen (läuft in _burn_round)
	var burn_total := 0.0             # wie lang der Brand insgesamt dauert (für Verkohlen und Schrumpfen)
	var burn_stage := 0               # 0 = frisch, 1 = verkohlt, 2 = Krone schrumpft
	var spread_left := 0.0            # Wartezeit bis zum nächsten Ansteckversuch (SPREAD_EVERY)
	var exploded := false             # explodierende Sorte: genau EINMAL, sonst zündet die Kette sich selbst
	var skin: Material                # gemerkte Splitterfarbe (siehe _skin)
	## Möbel (kind "furniture", siehe add_furniture)
	var rect := Rect2()               # Stellfläche in Weltkoordinaten (x/z)
	var heavy := false                # steht fest: Kollisionsquader + Ausweichhindernis; Leichtes wird umgerannt
	var toppled := false              # liegt schon (umgerannt oder zerschossen)
	var removed := false              # abgemeldet (remove_furniture) – fällt aus Raster und Liste
	var obstacle := RID()             # RVO-Hindernis des NavigationServers (nur schwere Stücke)
	var home := Vector3.ZERO          # Fußpunkt beim Aufstellen (Grenze fürs Schieben, PUSH_MAX)
	var blocked := 0.0                # Sekunden, die es gerade jemanden festhält (KICK_SECONDS)
	## Loser Müll (KINDS["loose"])
	var body: RigidBody3D             # der Jolt-Körper; null bei allem Festen und sobald die Instanz weg ist
	var awake := false                # steht in _loose_awake (das Bild folgt dem Körper)
	var wake_tick := 0                # Physikbild des Aufweckens (siehe LOOSE_WAKE_GRACE)
	var blast_serial := 0             # zuletzt geschoben von Druckwelle Nummer ... (_blast_loose, entdoppelt)
	var cover_stamp := 0              # zuletzt gezählt von Deckungssuche Nummer ... (cover_near, entdoppelt)
	var trace_stamp := 0              # zuletzt geprüft von Strahlsuche Nummer ... (trace, entdoppelt)
	var spare_frame := -1             # in diesem Bild nimmt es keinen Explosionsschaden (spare_loose, Schwarzes Loch)
	## Waagerechte Ausdehnung über den Trefferzylinder hinaus (Original-Objekte: Meta "prop_reach" – ein 8 m langer
	## Zaun hat Radius 0,1). 0 = wie radius. Gilt für Rasterzellen und Explosionsabstand, siehe _span.
	var reach := 0.0
	## Physik-Körper dieses Objekts (prop_of) – zum Austragen beim Abmelden
	var colliders: Array = []
	## Vom Missionsskript versteckt (spawn "script" / REMOVE, mission_objects.gd über set_hidden): _alive sagt nein –
	## kein Treffer, keine Explosion, kein Brand, kein Rammen, kein Schwarzes Loch. Nicht zerstört: Es kann wiederkommen.
	var hidden := false
	## Versatz Knotenursprung -> Fußpunkt beim Anmelden (add_object) – relocate rechnet damit nach einer Bewegung neu
	var anchor := Vector3.ZERO
	## Hologramm (Holo-Tänzerin): keine Deckung, kein Rammen – und getroffen nur, solange visual im Bild ist (Etage ausgeblendet,
	## Strom aus: power_grid versteckt den Körper). visual null = keine Prüfung.
	var ghost := false
	var visual: Node3D = null
	## Multiplayer Stufe 0 (2026-11-17): Netz-ID (net_ids.gd) – innerhalb setup KIND_PROP + Anmeldereihenfolge, später Spiel-ID
	var net_id := 0

## Ein Objekt ist zerstört worden (Position, Sorte). Wer mitzählen oder reagieren will (Fahndung, Wertung),
## hört hier zu, statt props zu durchsuchen. Ein Einsturz meldet NICHT jedes begrabene Stück einzeln – siehe _bury.
signal prop_destroyed(position: Vector3, kind: String)

var _props: Array[Prop] = []
var _by_shape := {}                    # CollisionShape3D eines schweren Möbels -> Prop (push_from)
var _grid := {}                         # Vector2i -> Array[Prop]
var _pieces: Array[Dictionary] = []     # fliegende/liegende Trümmer
## Brennende Objekte: eigene Liste, damit _burn_round nicht über alle 8000 Props laufen muss. Straßen- und
## Möbelbrände zählen getrennt (MAX_BURNING / MAX_FURNITURE_FIRES), stehen aber in derselben Liste.
var _burning: Array[Prop] = []
var _fires := 0
var _furniture_fires := 0
var _burn_clock := 0.0                  # Restzeit bis zur nächsten Runde (SPREAD_TICK)
var _removed := 0                       # abgemeldete Leichen in _props (siehe COMPACT_SHARE)
var _smash_ms := 0                      # letzter Zerstörungston der ganzen Stadt (SMASH_SOUND_MS)
## Setzt destruction.setup(): Über diese Rückverbindung lösen explodierende Sorten ihre eigene Explosion aus
## (Tank, Treibstofftank, Generator, Trafo). Bleibt sie null, wird die Sorte nur zerstört.
var destruction = null
## Multiplayer Stufe 3 (2026-11-18, VERTRAG mp3 3/4): net_bus = EventHost beim Host (BUS setzt ihn), sonst null – je Haken EINE
## Prüfung in einer Ereignis-Funktion. net_puppet = Mitspieler: kein Schaden, keine Explosion, keine Brandausbreitung, keine
## Meldung; Zerstörung kommt über net_prop_hit/net_prop_destroy/net_prop_ignite.
var net_bus = null
var net_puppet := false
## Host: Begrabenes (_bury) als PROP_DESTROY melden? destruction._crush_area schaltet es für den Grundriss eines Einsturzes ab –
## den rechnet der Mitspieler selbst (gleiche Hausmaße); die gewürfelte Fallzone bleibt ein Ereignis.
var net_bury_events := true
var _sfx
var _charred: ShaderMaterial
var _piece_mesh := BoxMesh.new()
var _dark := StandardMaterial3D.new()
var _can_materials: Array[StandardMaterial3D] = []
var _shard_material := StandardMaterial3D.new()
var _gore_mat: StandardMaterial3D = null   # Fleischbrocken, erst beim ersten burst_gore angelegt
## Loser Müll: alle Körper hängen unter _loose_root (top_level, damit lokal = Welt). _loose_awake sind die wachen,
## nur die schreibt _sync_loose nach. Form und Oberfläche je Sorte EINMAL – 1.190 Körper teilen sich drei Formen.
var _loose_root: Node3D
var _loose_awake: Array[Prop] = []
var _loose_shapes := {}                 # Sorte -> Shape3D
var _loose_surfaces := {}               # Sorte -> PhysicsMaterial
## Wer fliegende Teile einer Explosion verfolgen will (combat/shove_collisions.gd, on_flight): Callable(kind, ref, extra) mit
## kind "trash" (ref = Prop mit Körper, von der Druckwelle weggeschleudert) oder "piece" (ref = Knoten eines zerstörten, mit der
## Explosion weggeflogenen Objekts, extra = {"piece": Trümmerdaten, "mass": kg}). Leer = niemand.
var flight_hook := Callable()
var _blast_serial := 0
var _cover_serial := 0                  # laufende Nummer der Deckungssuche (cover_near, Prop.cover_stamp)
var _trace_serial := 0                  # laufende Nummer der Strahlsuche (trace, Prop.trace_stamp)
## Die alten Kollisionsquader des Straßenbauers, die nur noch den Platz verraten haben. Sie gehen gesammelt weg
## (_free_placeholders): EIN Körper mit 1.190 Formen, und jede einzeln entfernte Form baute seine Gesamtform neu.
var _placeholders := {}                 # CollisionShape3D -> true
var _by_body := {}                      # RigidBody3D -> Prop (Schwarzes Loch: claim_loose, spare_loose)
var _loose_query: PhysicsShapeQueryParameters3D
var _loose_shifted := 0                 # Startbilanz (siehe setup): verschoben ...
var _loose_dropped := 0                 # ... und weggelassen
var _setup_done := false
## Multiplayer Stufe 0 (2026-11-17): Anmeldezähler NUR während setup (Aufbau-ID KIND_PROP); -1 = außerhalb (Spiel-IDs)
var _build_index := -1
## Physik-Körper -> Prop (prop_of). Dünne Zäune und Mauerstücke der Original-Objekte verfehlt der runde
## Trefferzylinder; dort entscheidet der Körper, den der Physikstrahl getroffen hat (combat._trace).
var _by_collider := {}
var _skins := {}                         # Katalogfarbe -> Splittermaterial (skin_for)
## HOLO-TÄNZERINNEN: Wurzelknoten -> Prop der angemeldeten (nur solange sie im Baum stehen), das GEDÄCHTNIS der zerschossenen
## (Fußpunkt _dancer_key -> true: Detailpass und Säulenbau bauen eine Etage neu – ohne es stünde sie wieder heil da) und die
## Splittermaterialien je Farbe.
var _dancers := {}
var _dancers_broken := {}
var _holo_shard_mats := {}


func _init() -> void:
	name = "Props"


## Die RVO-Hindernisse der Möbel gehören keinem Knoten (add_furniture legt sie direkt im NavigationServer an) und
## würden sonst beim Beenden als geleakte RIDs gemeldet (gemessen: 31 NavObstacle3D nach einem Testlauf).
func _exit_tree() -> void:
	for prop: Prop in _props:
		if prop.obstacle.is_valid():
			NavigationServer3D.free_rid(prop.obstacle)
			prop.obstacle = RID()
	# Der statische Rückruf zeigte sonst über das Ende dieser Welt hinaus auf uns (Sitzungswechsel, Beenden)
	if HoloDancer.on_born.get_object() == self:
		HoloDancer.on_born = Callable()


func setup(tree: SceneTree, sound_effects, charred: ShaderMaterial) -> void:
	_build_index = 0   # Multiplayer Stufe 0 (2026-11-17): ab hier Aufbau-IDs in Anmeldereihenfolge (bis zum Ende von setup)
	_sfx = sound_effects
	_charred = charred
	_dark.albedo_color = Color(0.05, 0.05, 0.06)
	_dark.roughness = 0.8
	for color: Color in [Color(0.8, 0.1, 0.1), Color(0.1, 0.3, 0.8), Color(0.85, 0.85, 0.9), Color(0.95, 0.75, 0.1)]:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		mat.metallic = 0.6
		mat.roughness = 0.35
		_can_materials.append(mat)
	_shard_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_shard_material.albedo_color = Color(0.5, 1.6, 2.0)
	_loose_root = Node3D.new()
	_loose_root.name = "LooseTrash"
	_loose_root.top_level = true
	add_child(_loose_root)

	# Die sechs alten Gruppen. Die Fußpunkt-Korrekturen von Hand (Baum +0,35, Automat -0,95, Himmelswerbung
	# -3,0) stehen jetzt als "foot" im Katalog – hier bleibt eine Zeile je Gruppe.
	for lamp in tree.get_nodes_in_group("street_lights"):
		add_object(lamp, "lamp")
	for planter in tree.get_nodes_in_group("trees"):
		add_object(planter, "tree")
	for column in tree.get_nodes_in_group("ad_columns"):
		add_object(column, "ad_column")
	for machine in tree.get_nodes_in_group("vending_machines"):
		add_object(machine, "vending")
	for holo in tree.get_nodes_in_group("holo_projectors"):
		add_object(holo, "holo")
	for ad in tree.get_nodes_in_group("sky_ads"):
		add_object(ad, "sky_ad")
	# Von Hand gesetzte Stücke (Missionseditor, Meta "exact") ZUERST: Sie stehen genau, wo der Autor sie hinstellte,
	# und der Zufallsmüll von street_builder rückt um sie herum frei (_free_spot), nicht umgekehrt.
	var fields := tree.get_nodes_in_group("clutter")
	for pass_exact: bool in [true, false]:
		for clutter in fields:
			if bool(clutter.get_meta("exact", false)) == pass_exact:
				add_clutter(clutter, String(clutter.get_meta("kind", "")), clutter.get_meta("collisions", []))
	# SIEBTE UND ACHTE SCHLEIFE: die generischen Gruppen. Ein Bauer braucht für ein neues Objekt nur noch
	# add_to_group("props") + set_meta("kind", ...) – keine Zeile mehr hier, kein Würfelzug, keine geänderte
	# Baureihenfolge. Optional sticht set_meta("prop_height", h) die Katalog-Höhe (Tanks 3,5-6,5 m,
	# Flutlichtmasten 20-24 m) und set_meta("prop_foot", v) den Katalog-Fußpunkt.
	for node in tree.get_nodes_in_group("props"):
		add_object(node, String(node.get_meta("kind", "")))
	for field in tree.get_nodes_in_group("props_clutter"):
		add_clutter(field, String(field.get_meta("kind", "")), field.get_meta("collisions", []))
	# NEUNTE SCHLEIFE: lose Original-Objekte (city_edits, SwarsObjects.instantiate_loose). Der Körper ist Knoten und
	# Bild zugleich – kein MultiMesh, kein Platzhalter, nichts freizurücken (der Autor hat ihn genau dort hingestellt).
	for node in tree.get_nodes_in_group("props_loose"):
		var body := node as RigidBody3D
		if body == null:
			continue
		var kind := String(body.get_meta("kind")) if body.has_meta("kind") else "swo_crate"
		var size := Vector3(0.9, 0.9, 0.9)
		if body.has_meta("swo_size") and body.get_meta("swo_size") is Vector3:
			size = body.get_meta("swo_size")
		add_loose_node(body, kind, size)
	# HOLO-TÄNZERINNEN (KINDS "holo_dancer"): die des Stadtbaus jetzt, alle späteren (Etagen, Detailpässe) meldet
	# HoloDancer.create über on_born.
	for dancer in tree.get_nodes_in_group("holo_dancers"):
		_watch_dancer(dancer, true)
	HoloDancer.on_born = _dancer_born
	_free_placeholders()
	_setup_done = true
	_build_index = -1   # Multiplayer Stufe 0 (2026-11-17): alles danach (Tänzerinnen, Radar, Hängebahn, Möbel) Spiel-ID
	var loose := 0
	for prop: Prop in _props:
		if prop.body != null:
			loose += 1
	print("Loser Müll: %d Körper, %d freigerückt, %d weggelassen (kein Platz)" % [loose, _loose_shifted, _loose_dropped])


# ==============================================================================
#  ANMELDEN UND ABMELDEN
# ==============================================================================

## Ein Objekt mit EIGENEM Knoten anmelden – beim Stadtaufbau über die Gruppe "props", später (Dachaufbau,
## Etagen-Festeinbau) von Hand. foot ist der Versatz vom Knotenursprung zum FUSSPUNKT; Vector3.ZERO heißt
## "nimm den aus dem Katalog bzw. das Meta prop_foot". Das ist die Fehlerquelle Nummer eins: LandmarkKit
## setzt seine Körper auf halbe Höhe, street_builder seine Laternen auf den Fuß. Ein um height/2 verschobener
## Trefferzylinder steckt halb im Boden – getroffen wird er dann nur von schräg oben.
func add_object(node: Node3D, kind: String, foot := Vector3.ZERO) -> Prop:
	var prop := _make(kind)
	prop.node = node
	if node.has_meta("prop_height"):
		prop.height = maxf(float(node.get_meta("prop_height")), 0.2)
	# Original-Objekte (city_edits): Trefferzylinder, Ausdehnung und Lebenspunkte aus der Größe des Objekts statt
	# aus dem Katalog – ein 2 m langes Geländer und ein 9 m langer Zaun sind dieselbe Sorte.
	if node.has_meta("prop_radius"):
		prop.radius = clampf(float(node.get_meta("prop_radius")), 0.05, 10.0)
	if node.has_meta("prop_reach"):
		prop.reach = maxf(float(node.get_meta("prop_reach")), 0.0)
	if node.has_meta("prop_health"):
		prop.health = maxf(float(node.get_meta("prop_health")), 1.0)
	var offset := foot
	if offset == Vector3.ZERO:
		if node.has_meta("prop_foot"):
			offset = node.get_meta("prop_foot")
		else:
			offset = prop.spec.get("foot", Vector3.ZERO)
	prop.anchor = offset
	prop.position = node.global_position + offset
	_map_colliders(prop, node)
	_register(prop)
	# STROMNETZ (power_grid.gd): Hauskasten und Verteiler tragen ihren Eintrag als Meta "power_record" – er hört ab jetzt auf die
	# Zerstörung (Prop.on_destroyed) und stellt das Objekt nach einer Reparatur wieder auf (revive). Ohne preload: Der Eintrag
	# ist ein Objekt mit attach_prop, mehr muss props nicht wissen.
	if node.has_meta("power_record"):
		var record: Variant = node.get_meta("power_record")
		if record is Object and (record as Object).has_method("attach_prop"):
			(record as Object).call("attach_prop", self, prop)
	return prop


## Physik-Körper -> Objekt (prop_of): der Knoten selbst, wenn er ein Körper ist, und seine direkten StaticBody3D-Kinder
## (Original-Objekte tragen ihre Kollision im Kind "Collision"). Nur direkte Kinder: tiefer hängt nichts, was einem
## Objekt allein gehört, und die Suche läuft beim Anmelden für jedes der ~8000 Objekte.
func _map_colliders(prop: Prop, node: Node) -> void:
	if prop.aerial:
		return   # Himmelswerbung bleibt ohne Direkttreffer (siehe "aerial"), auch wenn sie einen Körper hätte
	if node is CollisionObject3D:
		_by_collider[node] = prop
		prop.colliders.append(node)
	for child in node.get_children():
		if child is StaticBody3D:
			_by_collider[child] = prop
			prop.colliders.append(child)


## Einen LOSEN Original-Körper anmelden (city_edits: SwarsObjects.instantiate_loose, Gruppe "props_loose"). Anders als
## der Straßenmüll hat er kein MultiMesh: Der RigidBody3D ist Knoten, Körper und Bild zugleich. Sein Ursprung ist die
## Mitte des Quaders – dieselbe Konvention wie beim Müll, damit _sync_loose, _move_prop und _debris_floor unverändert
## passen. Er entsteht schlafend (instantiate_loose) und kostet Jolt nichts, bis ihn etwas anstößt.
## size = Maß des Körpers (skaliert). Eine Sorte ohne "loose"-Rezept wird zur Kiste: Druckwelle und Rammen lesen es.
func add_loose_node(body: RigidBody3D, kind: String, size: Vector3) -> Prop:
	if body == null or not is_instance_valid(body):
		return null
	if _by_body.has(body):
		return _by_body[body]   # schon angemeldet
	var sort := kind
	if not KINDS.has(sort) or not (KINDS[sort] as Dictionary).has("loose"):
		sort = "swo_crate"
	var prop := _make(sort)
	prop.node = body
	prop.body = body
	for child in body.get_children():
		if child is CollisionShape3D:
			prop.collision = child
			break
	prop.height = maxf(size.y, 0.2)
	prop.radius = clampf(0.5 * maxf(size.x, size.z), 0.3, 1.0)
	prop.position = body.global_position - Vector3.UP * prop.height * 0.5
	if body.has_meta("prop_health"):
		prop.health = maxf(float(body.get_meta("prop_health")), 1.0)   # unzerstörbar: 1e9
	var recipe: Dictionary = prop.spec["loose"]
	# Dieselbe Physik wie der Straßenmüll: gleiche Schwerkraft wie Leichen und Splitter, gleiche Dämpfung
	body.gravity_scale = LOOSE_GRAVITY
	body.linear_damp = LOOSE_LINEAR_DAMP
	body.angular_damp = LOOSE_ANGULAR_DAMP
	body.physics_material_override = _loose_surface(sort, recipe)
	body.sleeping_state_changed.connect(_on_loose_state.bind(prop))
	_by_body[body] = prop
	_by_collider[body] = prop
	prop.colliders.append(body)
	_register(prop)
	return prop


## Ein MultiMesh-Feld anmelden: ein Prop je Instanz, aber nur ein Draw Call für alle. collisions ist je Instanz
## deren CollisionShape3D oder null und darf kürzer als das Feld sein (die Poller haben gar keine).
## FUSSPUNKT: Die Instanzursprünge sitzen in der MITTE des Objekts (Konvention der vier Straßensorten), der
## Katalogversatz kommt darauf.
func add_clutter(node: MultiMeshInstance3D, kind: String, collisions: Array = []) -> void:
	if node == null or not is_instance_valid(node) or node.multimesh == null:
		push_error("props: add_clutter ohne MultiMesh (Sorte \"%s\")" % kind)
		return
	var offset: Vector3 = KINDS.get(kind, FALLBACK_KIND).get("foot", Vector3.ZERO)
	var loose: bool = KINDS.get(kind, FALLBACK_KIND).has("loose")
	var exact := bool(node.get_meta("exact", false))   # von Hand gesetzt: nicht anheben, nicht freirücken
	for i in node.multimesh.instance_count:
		var prop := _make(kind)
		prop.clutter = node
		prop.index = i
		if i < collisions.size():
			prop.collision = collisions[i]
		var center: Vector3 = node.global_transform * node.multimesh.get_instance_transform(i).origin
		if loose:
			center = _make_loose(prop, exact)
			if prop.destroyed:
				continue   # kein Platz gefunden: das Stück bleibt weg (_make_loose hat es schon versteckt)
		prop.position = center - Vector3.UP * prop.height / 2.0 + offset
		_register(prop)
	if loose and _setup_done:
		_free_placeholders()   # später nachgemeldetes Feld – beim Stadtaufbau räumt setup einmal am Ende


## Loser Müll: aus der Feld-Instanz wird ein RigidBody3D. Der Platz kommt aus dem alten Kollisionsquader, nicht aus
## dem MultiMesh – unter --headless liefert get_instance_transform nur die Einheitsmatrix, und 1.190 Körper im
## Ursprung flögen beim ersten Anstoßen auseinander. Der Quader selbst geht danach weg – er liegt auf LAYER_LOOSE,
## hat also nichts aufgehalten und auch kein Loch ins Wegenetz gestanzt. Der Körper entsteht SCHLAFEND und kostet
## Jolt dann nichts; er wacht auf, wenn ihn etwas berührt (Figur, anderer Müll) oder anstößt (_blast_loose,
## _nudge_loose, _ram_loose).
## Liefert die Mitte des Körpers (= Instanzursprung) in Weltkoordinaten.
func _make_loose(prop: Prop, exact := false) -> Vector3:
	var recipe: Dictionary = prop.spec["loose"]
	var size: Vector3 = recipe["size"]
	var xform: Transform3D
	var old := prop.collision
	if old != null and is_instance_valid(old):
		xform = old.global_transform
		_placeholders[old] = true   # geht gesammelt weg (_free_placeholders)
	else:
		xform = prop.clutter.global_transform * prop.clutter.multimesh.get_instance_transform(prop.index)
	prop.collision = null
	xform.basis = xform.basis.orthonormalized()
	# street_builder setzt die Unterkante auf y 0 – die Gehwegplatte ist aber Config.SIDEWALK_HEIGHT hoch, der Müll
	# steckte also 10 cm im Belag. Als Körper spränge er beim ersten Anstoßen heraus; deshalb liegt er gleich oben.
	# NICHT bei von Hand gesetzten Stücken (exact): Die stehen schon auf der echten Bodenhöhe – auf der Fahrbahn
	# schwebten sie sonst 10 cm über dem Asphalt, und der Autor hat sie genau dort hingestellt, wo sie sein sollen.
	var shape := _loose_shape(prop.kind, recipe)
	if not exact:
		var bottom := xform.origin.y - size.y * 0.5
		# Mit GELÄNDE dasselbe Fenster, gemessen am Boden an dieser Stelle (Terrain.ground_at): Das absolute Fenster
		# hob Müll am Hang in die Luft oder ließ ihn im Belag stecken.
		var floor_y := Config.SIDEWALK_HEIGHT
		var low := -0.2
		if Terrain.active:
			floor_y = Terrain.ground_at(xform.origin.x, xform.origin.z)
			low = floor_y - 0.3
		if bottom > low and bottom < floor_y:
			xform.origin.y += floor_y - bottom
		var free_at: Variant = _free_spot(prop, shape, xform)
		if free_at == null:
			# Nirgends Platz: lieber ein Stück weniger als ein Haufen, der beim ersten Anstoßen auseinanderspringt
			prop.destroyed = true
			_hide_clutter(prop)
			_loose_dropped += 1
			return xform.origin
		if (free_at as Vector3) != xform.origin:
			xform.origin = free_at
			_loose_shifted += 1
		if Terrain.active:
			# Nach dem Freirücken (bis 3,2 m längs des Bordsteins) liegt der Boden am Hang woanders als am Ursprung: Die
			# Unterkante steckte bis zu einem halben Meter im Hang (gemessen: 8 von 1176 Stücken), und ein Körper, dessen
			# Mitte im Gelände steckt, drückt die Physik beim ersten Anstoßen NACH UNTEN hinaus – er fiel durch die Welt.
			# Deshalb auf den Boden an der endgültigen Stelle, die tiefste Ecke knapp darüber (der Quader steht aufrecht,
			# der Hang nicht). Er schläft bis zum ersten Anstoß und setzt sich dann die letzten Zentimeter.
			var ground := Terrain.ground_at(xform.origin.x, xform.origin.z)
			var low_edge := xform.origin.y - size.y * 0.5
			if absf(low_edge - ground) < LOOSE_TERRAIN_SNAP:
				var grad := Terrain.sample_grad(xform.origin.x, xform.origin.z)
				var tilt := Vector2(grad.y, grad.z).length() * maxf(size.x, size.z) * 0.5
				xform.origin.y += ground + tilt + 0.02 - low_edge
	var body := RigidBody3D.new()
	body.collision_layer = Config.LAYER_LOOSE
	body.collision_mask = Config.LAYER_GROUND | Config.LAYER_BUILDINGS | Config.LAYER_RAILING \
		| Config.LAYER_AGENTS | Config.LAYER_LOOSE
	body.mass = float(recipe["mass"])
	body.gravity_scale = LOOSE_GRAVITY
	body.physics_material_override = _loose_surface(prop.kind, recipe)
	body.linear_damp = LOOSE_LINEAR_DAMP
	body.angular_damp = LOOSE_ANGULAR_DAMP
	body.can_sleep = true
	body.sleeping = true
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	body.transform = xform
	_loose_root.add_child(body)
	body.sleeping_state_changed.connect(_on_loose_state.bind(prop))
	prop.body = body
	prop.collision = collision
	_by_body[body] = prop
	# Das Bild gleich mit anheben (Unterkante auf den Belag) bzw. freirücken, sonst stünde es bis zum ersten
	# Anstoßen woanders als sein Körper
	prop.clutter.multimesh.set_instance_transform(prop.index, prop.clutter.global_transform.affine_inverse() * xform)
	return xform.origin


## Freier Platz für einen neuen Körper: xform.origin selbst oder längs des Bordsteins verschoben (LOOSE_SHIFTS).
## Frei heißt: kein schon angelegter loser Müll näher als die Summe der Reichweiten (über das Raster, ohne Physik –
## die Körper dieses Aufbaus sind für Abfragen noch nicht zuverlässig sichtbar) und keine feste Form auf
## LAYER_BUILDINGS | RAILING in der Kollisionsform (eine Abfrage je Versuch; die Häuser stehen längst).
## BORDSTEINRICHTUNG aus der Lage im Block: Wer weiter von der Blockmitte in x liegt, steht an einer Ost- oder
## Westseite und rückt in z – genau so würfelt street_builder seine Plätze. Liefert null, wenn nichts frei ist.
func _free_spot(prop: Prop, shape: Shape3D, xform: Transform3D) -> Variant:
	var recipe: Dictionary = prop.spec["loose"]
	var reach := _loose_reach(recipe)
	var ground = FreeformRuntime.ground_index()
	if ground != null:
		return _free_spot_freeform(ground, prop, shape, xform, reach)
	var spacing := Config.BLOCK_SPACING
	var local := Vector2(xform.origin.x - roundf(xform.origin.x / spacing) * spacing,
		xform.origin.z - roundf(xform.origin.z / spacing) * spacing)
	var along := Vector3(0.0, 0.0, 1.0) if absf(local.x) > absf(local.y) else Vector3(1.0, 0.0, 0.0)
	if _loose_query == null:
		_loose_query = PhysicsShapeQueryParameters3D.new()
		_loose_query.collision_mask = Config.LAYER_BUILDINGS | Config.LAYER_RAILING
	_loose_query.shape = shape
	var space := get_world_3d().direct_space_state
	var along_at := local.y if along.z > 0.5 else local.x   # heutiger Abstand längs des Bordsteins
	for shift: float in LOOSE_SHIFTS:
		if shift != 0.0 and absf(along_at + shift) > LOOSE_ALONG_MAX:
			continue   # nicht vor den Zebrastreifen-Zugang schieben
		var at := xform.origin + along * shift
		if _loose_crowded(at, reach):
			continue
		_loose_query.transform = Transform3D(xform.basis, at)
		if not space.intersect_shape(_loose_query, 1).is_empty():
			continue
		return at
	return null


## FREIRÜCKEN AUF DER FREIEN KARTE (city.base = "freeform"). Dort gibt es keine Blockmitte, aus der sich die
## Bordsteinrichtung ablesen ließe – Straßen laufen in jedem Winkel und in Kurven. Die Richtung kommt deshalb:
##   1. aus der Meta "curb_tangent" des Clutter-Feldes (Vector2 x/z oder Vector3), wenn der Erbauer sie setzt,
##   2. sonst aus GroundIndex.nearest_curb (Tangente des nächsten Bordsteins).
## Den Zebrastreifen-Zugang (im Raster LOOSE_ALONG_MAX) hält das Klassenraster frei: Liegt vor dem verschobenen
## Stück (1,5 m über den Bordstein in die Fahrbahn) ein Zebrastreifen, wird dieser Versatz übersprungen – ebenso
## jeder Versatz, der auf der Fahrbahn landete (Kurveninnenseite). Ohne Bordstein in Reichweite (Stück mitten auf
## freiem Boden) gibt es keine Richtung: dann nur der Platz selbst.
func _free_spot_freeform(ground, prop: Prop, shape: Shape3D, xform: Transform3D, reach: float) -> Variant:
	var origin := xform.origin
	var curb: Dictionary = ground.nearest_curb(origin.x, origin.z)
	var along := Vector3.ZERO
	var given: Variant = null
	if prop.clutter != null and prop.clutter.has_meta("curb_tangent"):
		given = prop.clutter.get_meta("curb_tangent")
	if given is Vector2:
		along = Vector3((given as Vector2).x, 0.0, (given as Vector2).y)
	elif given is Vector3:
		along = Vector3((given as Vector3).x, 0.0, (given as Vector3).z)
	elif not curb.is_empty():
		var tangent: Vector2 = curb["tangent"]
		along = Vector3(tangent.x, 0.0, tangent.y)
	if along.length_squared() > 0.0001:
		along = along.normalized()
	else:
		along = Vector3.ZERO
	var to_road := Vector2.ZERO
	var curb_gap := 0.0
	if not curb.is_empty():
		to_road = curb["to_road"]
		curb_gap = float(curb["distance"])
	if _loose_query == null:
		_loose_query = PhysicsShapeQueryParameters3D.new()
		_loose_query.collision_mask = Config.LAYER_BUILDINGS | Config.LAYER_RAILING
	_loose_query.shape = shape
	var space := get_world_3d().direct_space_state
	for shift: float in LOOSE_SHIFTS:
		if shift != 0.0 and along == Vector3.ZERO:
			continue
		var at := origin + along * shift
		if shift != 0.0 and (ground.is_road(at.x, at.z) or _crosswalk_in_front(ground, at, along, to_road, curb_gap, reach)):
			continue
		if _loose_crowded(at, reach):
			continue
		_loose_query.transform = Transform3D(xform.basis, at)
		if not space.intersect_shape(_loose_query, 1).is_empty():
			continue
		return at
	return null


## Liegt vor diesem Platz (über den Bordstein in die Fahrbahn geblickt) ein Zebrastreifen? Drei Blicke: Mitte und
## beide Enden des Stücks samt 0,5 m Luft – dieselbe Luft, die LOOSE_ALONG_MAX im Raster zum Streifen lässt.
func _crosswalk_in_front(ground, at: Vector3, along: Vector3, to_road: Vector2, curb_gap: float, reach: float) -> bool:
	if to_road == Vector2.ZERO:
		return false
	var into := to_road.normalized() * (curb_gap + 1.5)
	var side := Vector2(along.x, along.z) * (reach + 0.5)
	var base := Vector2(at.x, at.z) + into
	for probe: Vector2 in [base, base + side, base - side]:
		if (int(ground.class_at(probe.x, probe.y)) & ~FreeformRuntime.CLASS_MIXED) == FreeformRuntime.CLASS_CROSSWALK:
			return true
	return false


## Waagerechte Reichweite eines losen Stücks: Zylinder = Radius, Quader = halbe Diagonale mal LOOSE_GAP.
static func _loose_reach(recipe: Dictionary) -> float:
	var size: Vector3 = recipe["size"]
	if bool(recipe.get("round", false)):
		return size.x * 0.5
	return Vector2(size.x, size.z).length() * 0.5 * LOOSE_GAP


## Liegt an dieser Stelle schon loser Müll (Mitte zu Mitte näher als beide Reichweiten)?
func _loose_crowded(at: Vector3, reach: float) -> bool:
	var span := reach + 0.6
	for cx in range(floori((at.x - span) / CELL), floori((at.x + span) / CELL) + 1):
		for cz in range(floori((at.z - span) / CELL), floori((at.z + span) / CELL) + 1):
			for other: Prop in _grid.get(Vector2i(cx, cz), []):
				if other.body == null or other.destroyed:
					continue
				var mid := _center(other)
				if absf(mid.y - at.y) > 1.0:
					continue
				var need := reach + _loose_reach(other.spec["loose"])
				if Vector2(mid.x - at.x, mid.z - at.z).length_squared() < need * need:
					return true
	return false


## Die Platzhalter-Quader freigeben. Hängt ein Körper NUR an Platzhaltern (ClutterColliders: 1.190 Formen), geht
## er als Ganzes – eine Operation statt 1.190 Formänderungen. Sonst gehen die Formen einzeln. Immer erst aus dem
## Baum nehmen, dann queue_free (siehe big-city-performance: free() mitten im Stadtaufbau erzwingt Render-Syncs).
func _free_placeholders() -> void:
	if _placeholders.is_empty():
		return
	var parents := {}
	for shape: CollisionShape3D in _placeholders.keys():  # .keys(): freigegebene Schlüssel derselben Adresse machen 'for in dict' endlos
		if is_instance_valid(shape) and shape.get_parent() != null:
			parents[shape.get_parent()] = true
	for parent: Node in parents.keys():  # .keys(): freigegebene Schlüssel derselben Adresse machen 'for in dict' endlos
		var only := true
		for child in parent.get_children():
			# Schon zum Löschen vorgemerkte Formen (der Missionseditor räumt entfernte Stücke per queue_free) zählen
			# mit – sonst fiele der ganze Körper auf 1.190 einzelne Formänderungen zurück
			if not _placeholders.has(child) and not child.is_queued_for_deletion():
				only = false
				break
		if only and parent is CollisionObject3D and parent.get_parent() != null:
			parent.get_parent().remove_child(parent)
			parent.queue_free()
			continue
		for child in parent.get_children():
			if _placeholders.has(child):
				parent.remove_child(child)
				child.queue_free()
	_placeholders.clear()


## Eine Form je Sorte für alle Körper: Quader, bei der Tonne ein Zylinder – umgekippt rollt sie.
func _loose_shape(kind: String, recipe: Dictionary) -> Shape3D:
	if _loose_shapes.has(kind):
		return _loose_shapes[kind]
	var size: Vector3 = recipe["size"]
	var shape: Shape3D
	if bool(recipe.get("hull", false)):
		# Konvexe Hülle einer flachen Kugel: 12 Segmente reichen, Jolt rechnet mit der Hülle, nicht mit dem Bild
		var lens := SphereMesh.new()
		lens.radius = size.x * 0.5
		lens.height = size.y
		lens.radial_segments = 12
		lens.rings = 6
		shape = lens.create_convex_shape(true, true)
	elif bool(recipe.get("round", false)):
		var cylinder := CylinderShape3D.new()
		cylinder.radius = size.x * 0.5
		cylinder.height = size.y
		shape = cylinder
	else:
		var box := BoxShape3D.new()
		box.size = size
		shape = box
	_loose_shapes[kind] = shape
	return shape


func _loose_surface(kind: String, recipe: Dictionary) -> PhysicsMaterial:
	if _loose_surfaces.has(kind):
		return _loose_surfaces[kind]
	var surface := PhysicsMaterial.new()
	surface.friction = float(recipe.get("friction", 0.8))
	surface.bounce = float(recipe.get("bounce", 0.1))
	_loose_surfaces[kind] = surface
	return surface


## Jolt meldet Aufwachen und Einschlafen. Aufgewacht -> in die Liste, die das Bild nachführt. Das Einschlafen
## erledigt _sync_loose selbst: Es schreibt die Ruhelage noch einmal und nimmt den Körper dann heraus.
func _on_loose_state(prop: Prop) -> void:
	if prop.body != null and is_instance_valid(prop.body) and not prop.body.sleeping:
		_wake_loose(prop)


func _wake_loose(prop: Prop) -> void:
	prop.wake_tick = Engine.get_physics_frames()
	if prop.awake:
		return
	prop.awake = true
	_loose_awake.append(prop)


## Objekte wieder abmelden (ein Dach wird abgeräumt, eine Etage freigegeben). Gleicher Weg wie bei den Möbeln.
func remove_object(list: Array) -> void:
	_forget(list)


func _make(kind: String) -> Prop:
	var spec: Dictionary = KINDS.get(kind, FALLBACK_KIND)
	if not KINDS.has(kind):
		# Ein Tippfehler im Meta "kind" wäre sonst ein harter Laufzeitfehler mitten im Stadtaufbau. Das Objekt
		# wird generisch weitergebaut und die Sorte bleibt im Prop stehen – so steht der Tippfehler im Protokoll.
		push_error("props: unbekannte Sorte \"%s\" – Objekt wird generisch angemeldet" % kind)
	var prop := Prop.new()
	prop.kind = kind
	prop.spec = spec
	prop.radius = spec["radius"]
	prop.height = spec["height"]
	prop.health = spec["health"]
	prop.flammable = bool(spec.get("flammable", false))
	prop.aerial = bool(spec.get("aerial", false))
	prop.no_trace = prop.aerial or bool(spec.get("no_trace", false))
	prop.explosive_only = bool(spec.get("explosive_only", false))
	return prop


func _register(prop: Prop) -> void:
	_props.append(prop)
	# Multiplayer Stufe 0 (2026-11-17): Netz-ID ohne Zufallszug – im Aufbau (setup) der laufende Anmeldeindex, sonst Spiel-ID
	if _build_index >= 0:
		NetIds.assign(prop, NetIds.build_id(NetIds.KIND_PROP, _build_index))
		_build_index += 1
	else:
		NetIds.assign(prop)
	var reach := _span(prop)
	for cx in range(floori((prop.position.x - reach) / CELL), floori((prop.position.x + reach) / CELL) + 1):
		for cz in range(floori((prop.position.z - reach) / CELL), floori((prop.position.z + reach) / CELL) + 1):
			var key := Vector2i(cx, cz)
			if not _grid.has(key):
				_grid[key] = []
			_grid[key].append(prop)


## Objekte, deren Rasterzellen den Bereich um center (Radius reach, waagerecht) berühren.
func _nearby(center: Vector3, reach: float) -> Array:
	var result := []
	for cx in range(floori((center.x - reach) / CELL), floori((center.x + reach) / CELL) + 1):
		for cz in range(floori((center.z - reach) / CELL), floori((center.z + reach) / CELL) + 1):
			for prop in _grid.get(Vector2i(cx, cz), []):
				if not result.has(prop):
					result.append(prop)
	return result


## Heißer Code: Jeder Kandidat von trace, explosion, burn_cone, crush, bump_at, push_from und ram läuft hier
## durch. Darum nur Vergleiche – der Fx-Aufruf steckt in _lost und läuft nur im Übergang.
func _alive(prop: Prop) -> bool:
	if prop.destroyed or prop.hidden:
		return false
	if prop.node != null and not is_instance_valid(prop.node):
		_lost(prop)   # z. B. mit einem Gebäude eingestürzt
		return false
	if prop.clutter != null and not is_instance_valid(prop.clutter):
		_lost(prop)   # sein MultiMesh-Feld wurde freigegeben
		return false
	return true


## Das Objekt ist ohne unser Zutun verschwunden: still abschreiben und einen laufenden Brand MITNEHMEN.
## Sonst brennt die leere Stelle weiter (das Kistenfeuer hängt top_level am Props-Knoten) und der Deckel
## MAX_BURNING bleibt für immer belegt.
func _lost(prop: Prop) -> void:
	prop.destroyed = true
	_burn_stop(prop)
	_fire_out(prop, 0.8)


static func _center(prop: Prop) -> Vector3:
	return prop.position + Vector3.UP * prop.height * 0.5


## Rasterreichweite: der größere Wert aus Trefferzylinder und Ausdehnung (reach). Ein 8 m langer Zaun mit Radius 0,1
## stünde sonst nur in der Zelle seiner Mitte, und eine Explosion an seinem Ende fände ihn nicht. Für alle alten
## Sorten ist reach 0, es bleibt beim Radius.
static func _span(prop: Prop) -> float:
	return maxf(prop.reach, prop.radius)


# ==============================================================================
#  ÖFFENTLICH
# ==============================================================================

## Nächstes Objekt entlang des Strahls bis max_dist: {"distance", "point", "prop"} oder leer.
## Gemessen wird bis zum Eintritt in den Trefferzylinder – die Kollisionsbox eines Objekts stoppt den Strahl
## in der Physik schon an seiner Oberfläche, deshalb darf der Eintritt knapp hinter max_dist liegen.
## Himmelswerbung hängt zu hoch für direkte Schüsse – die trifft nur eine Explosion.
## see_box: ein Kasten (Haus unter der Maus, combat.hover_box), in dem Objekte den Strahl NICHT aufhalten – gilt nur für die ANZEIGE
## (target_info._prop_under): Möbel einer Etage, die man nur als Gitter sieht, sollen nicht als „Furnishings“ unter der Maus erscheinen. Schüsse
## treffen sie weiterhin (Deckung). Leerer Kasten (Größe 0) = alles zählt wie immer.
## NUR DIE ZELLEN ENTLANG DES STRAHLS (gemessen 2026-10-29, ec01: ~210 µs je Aufruf, Mausstrahl 2,4-mal je Bild): Vorher lief die Suche über
## das ganze Rechteck zwischen Anfang und Ende – ein schräger 40-m-Strahl sind 6 x 6 Zellen, von denen er nur ein Drittel kreuzt –, und ein
## Objekt, das in mehreren Zellen steht, wurde in jeder neu gerechnet. Jetzt je Spalte nur der Abschnitt des Strahls über ihr (beide um
## TRACE_PAD verbreitert wie das alte Rechteck), entdoppelt über Prop.trace_stamp. Ergebnis gleich: Der Eintrittspunkt jedes Treffers liegt in
## einer Zelle, in der das Objekt angemeldet ist (_register: Mitte ± _span), und höchstens 0,3 m hinter dem Strahlende.
func trace(from: Vector3, dir: Vector3, max_dist: float, see_box := AABB()) -> Dictionary:
	var skipping := see_box.size != Vector3.ZERO
	var to := from + dir * max_dist
	var best := {}
	var best_t := max_dist + 0.3
	_trace_serial += 1
	var dx := to.x - from.x
	var dz := to.z - from.z
	for cx in range(floori((minf(from.x, to.x) - TRACE_PAD) / CELL), floori((maxf(from.x, to.x) + TRACE_PAD) / CELL) + 1):
		# Abschnitt t0..t1 des Strahls über dieser Spalte (Draufsicht, Spalte um TRACE_PAD verbreitert)
		var t0 := 0.0
		var t1 := 1.0
		if absf(dx) > 0.000001:
			var ta := (cx * CELL - TRACE_PAD - from.x) / dx
			var tb := ((cx + 1) * CELL + TRACE_PAD - from.x) / dx
			t0 = maxf(0.0, minf(ta, tb))
			t1 = minf(1.0, maxf(ta, tb))
			if t0 > t1:
				continue
		var z_a := from.z + dz * t0
		var z_b := from.z + dz * t1
		for cz in range(floori((minf(z_a, z_b) - TRACE_PAD) / CELL), floori((maxf(z_a, z_b) + TRACE_PAD) / CELL) + 1):
			var cell: Variant = _grid.get(Vector2i(cx, cz))
			if cell == null:
				continue
			for prop: Prop in cell:
				if prop.trace_stamp == _trace_serial:
					continue
				prop.trace_stamp = _trace_serial
				if prop.no_trace:
					continue
				# ERST DIE GEOMETRIE, DANN DIE TEUREN PRÜFUNGEN (_alive, Sichtbarkeit, Kasten): Ein Mausstrahl über ein Haus mit gebauten Etagen
				# prüfte im Mittel 52 Objekte, davon 50 Möbel (gemessen ec01), und fast alle liegen neben dem Strahl. Die Reihenfolge ändert am
				# Ergebnis nichts – alles sind Filter, übernommen wird nur, was alle besteht.
				var center := prop.position + Vector3.UP * prop.height * 0.5   # = _center(prop), ohne Aufruf
				var hit_t := INF
				# MÖBEL SIND SO GROSS WIE IHRE STELLFLÄCHE, nicht wie der Kreis um sie herum: Der umschreibende Zylinder einer 4,2 x 1 m großen
				# Schrankwand hatte 2,2 m Radius – ein Schuss blieb 1,6 m vor ihr in der Luft stecken, und wer dort stand, sah keine Deckung
				# (die Deckungskästen im Gitter, building_interiors._update_cover, zeigen genau die Stellfläche).
				if prop.kind == "furniture" and not prop.toppled and prop.rect.size.x > 0.05 and prop.rect.size.y > 0.05:
					# Vorab in der Draufsicht: Kreis um die Stellfläche gegen die Strecke from..to. Der Eintrittspunkt eines Treffers liegt in der
					# Stellfläche und höchstens 0,3 m hinter dem Strahlende (best_t) – mit dieser Zugabe verwirft der Test keinen echten Treffer.
					var rc := prop.rect.get_center()
					var disc := prop.rect.size.length() * 0.5 + 0.3
					var ex := rc.x - from.x
					var ez := rc.y - from.z
					var along := clampf((ex * dx + ez * dz) / maxf(dx * dx + dz * dz, 0.000001), 0.0, 1.0)
					var qx := dx * along - ex
					var qz := dz * along - ez
					if qx * qx + qz * qz > disc * disc:
						continue
					hit_t = _footprint_entry(from, dir, prop)
				else:
					var t := (center - from).dot(dir)
					if t <= 0.0:
						continue
					var closest := from + dir * t
					var side := Vector2(closest.x - center.x, closest.z - center.z).length()
					if side > prop.radius or absf(closest.y - center.y) > prop.height * 0.5:
						continue
					hit_t = maxf(0.0, t - sqrt(prop.radius * prop.radius - side * side))
				if hit_t >= best_t:
					continue
				if not _alive(prop):
					continue
				if prop.visual != null and not prop.visual.is_visible_in_tree():
					continue   # Hologramm gerade nicht zu sehen (Etage ausgeblendet, Strom aus): Licht, das aus ist, hält nichts auf
				if skipping and see_box.has_point(center):
					continue
				best_t = hit_t
				best = {"distance": hit_t, "point": from + dir * hit_t, "prop": prop}
	return best


## DECKUNG für kämpfende NPCs (npc_tactics.gd): hohe, feste Objekte, hinter denen eine STEHENDE Figur verschwindet –
## Automaten, Litfaßsäulen, Bäume, Kioske, Kästen, schwere Schränke. Füllt out (wird vorher geleert) mit den Prop-Einträgen,
## deren Fußpunkt waagerecht höchstens reach (plus eigener Radius) von center entfernt liegt.
## Legt NICHTS an: Rasterzellen wie _nearby, aber entdoppelt über Prop.cover_stamp statt über Array.has (ein Objekt
## steht in jeder Zelle, die es berührt), und leere Zellen ohne das Ersatz-Array von _grid.get(key, []).
## Nicht dabei: Zerstörtes und Verstecktes (_alive), Himmelswerbung, Umgekipptes, Festeinbauten (Aufzugstür, Geländer),
## rollender Müll (awake), alles unter min_height, dünne Stangen unter COVER_MIN_RADIUS (Laterne, Pfosten, Zaun) und was
## COVER_MAX_DY oder mehr über/unter center steht (andere Etage, Dach). Von den Original-Objekten ohne Direkttreffer
## (no_trace) zählen nur Kasten und Absperrung – sie haben einen echten Kollisionskörper, der Kugeln aufhält.
func cover_near(center: Vector3, reach: float, min_height: float, out: Array) -> void:
	out.clear()
	_cover_serial += 1
	for cx in range(floori((center.x - reach) / CELL), floori((center.x + reach) / CELL) + 1):
		for cz in range(floori((center.z - reach) / CELL), floori((center.z + reach) / CELL) + 1):
			var cell: Variant = _grid.get(Vector2i(cx, cz))
			if cell == null:
				continue
			for prop: Prop in cell:
				if prop.cover_stamp == _cover_serial:
					continue
				prop.cover_stamp = _cover_serial
				if prop.height < min_height or prop.aerial or prop.toppled or prop.fixture or prop.awake or prop.removed \
						or prop.ghost:
					continue
				if prop.no_trace and prop.kind != "swo_box" and prop.kind != "swo_barrier":
					continue
				if absf(prop.position.y - center.y) >= COVER_MAX_DY:
					continue
				if prop.kind == "furniture":
					# Möbel decken mit ihrer Stellfläche (wie in trace), nicht mit dem umschreibenden Kreis
					if prop.rect.size.x <= 0.05 or prop.rect.size.y <= 0.05:
						continue
					if maxf(prop.rect.size.x, prop.rect.size.y) < COVER_MIN_RADIUS * 2.0:
						continue
				elif prop.radius < COVER_MIN_RADIUS:
					continue
				var dx := prop.position.x - center.x
				var dz := prop.position.z - center.z
				var limit := reach + prop.radius
				if dx * dx + dz * dz > limit * limit:
					continue
				if not _alive(prop):
					continue
				out.append(prop)


## Eintritt eines Strahls in die Stellfläche eines Möbelstücks (Quader über rect, von der Fußhöhe bis height): Abstand ab from, INF = verfehlt.
## Beginnt der Strahl im Quader, ist der Eintritt 0 (wie beim Zylinder).
static func _footprint_entry(from: Vector3, dir: Vector3, prop: Prop) -> float:
	var lo := Vector3(prop.rect.position.x, prop.position.y, prop.rect.position.y)
	var hi := Vector3(prop.rect.end.x, prop.position.y + prop.height, prop.rect.end.y)
	var t_in := 0.0
	var t_out := INF
	for axis in 3:
		if absf(dir[axis]) < 0.00001:
			if from[axis] < lo[axis] or from[axis] > hi[axis]:
				return INF
			continue
		var t_a := (lo[axis] - from[axis]) / dir[axis]
		var t_b := (hi[axis] - from[axis]) / dir[axis]
		t_in = maxf(t_in, minf(t_a, t_b))
		t_out = minf(t_out, maxf(t_a, t_b))
		if t_in > t_out:
			return INF
	return t_in


## Treffer mit damage Schaden aus Richtung dir. nudge = false: kein Schubs für losen Müll (Flammen drücken nicht).
## effect = false: kein Funken-/Glas-/Staub-Effekt – eine Kugel bringt ihren Einschlag selbst mit (combat._bullet_impact,
## impacts.gd). Die Holzspäne ("splinter") fliegen trotzdem: Sie sind Stücke des Objekts selbst in seinem Material.
func damage(prop: Prop, amount: float, point: Vector3, dir: Vector3, explosive := false, nudge := true, effect := true) -> void:
	if net_puppet or not _alive(prop):   # net_puppet: Multiplayer Stufe 3 (2026-11-18) – Schaden nur beim Host
		return
	if prop.explosive_only and not explosive:
		# Gepanzert (HQ-Radar): Kugeln, Strahlen, Flammen und Rammen schlagen nur Funken – gedrosselt wie jeder Treffer
		var now_ms := Time.get_ticks_msec()
		if now_ms - prop.last_hit_ms > HIT_EFFECT_MS:
			prop.last_hit_ms = now_ms
			_hit_effect(prop, point, effect)
		return
	prop.health -= amount
	var now := Time.get_ticks_msec()
	var fresh := now - prop.last_hit_ms > HIT_EFFECT_MS
	if fresh:
		prop.last_hit_ms = now
		_hit_effect(prop, point, effect)
	if prop.health <= 0.0:
		_destroy(prop, dir, explosive)
	elif fresh and nudge and not explosive and prop.body != null:
		_nudge_loose(prop, dir, amount, point)   # Explosionen schieben über _blast_loose


## Explosion: Schaden mit Abfall zum Rand, Brand bei starkem Schaden, leichte Objekte fliegen weg.
## push_loose = false: keine Druckwelle für losen Müll (Ionen-Impuls – eine elektrische Entladung, kein Sprengstoff).
## spare_loose = true: loses Zeug bekommt keinen Schaden (die wandernde Druckwelle der Atombombe schleudert es, statt es zu zerstören).
func explosion(pos: Vector3, radius: float, amount: float, push_loose := true, spare_loose := false) -> void:
	if net_puppet:
		return   # Multiplayer Stufe 3 (2026-11-18): Mitspieler – Zerstörung kommt als PROP_DESTROY
	var frame := Engine.get_process_frames()
	for prop: Prop in _nearby(pos, radius + 6.0):
		if not _alive(prop):
			continue
		if spare_loose and prop.body != null:
			continue
		if prop.spare_frame == frame:
			continue   # eben aus einem Schwarzen Loch geworfen: nur die Druckwelle (spare_loose)
		var center := _center(prop) if prop.aerial else prop.position + Vector3.UP * minf(prop.height * 0.5, 1.2)
		# _span statt radius: Bei einem langen Zaun zählt das nächste Ende, nicht der Zylinder um seine Mitte
		var distance := maxf(0.0, center.distance_to(pos) - _span(prop))
		if distance > radius:
			continue
		var falloff := 1.0 - 0.6 * distance / radius
		var push := prop.position - pos
		push.y = 0.0
		push = push.normalized() if push.length_squared() > 0.01 else Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)).normalized()
		# flammable steht im Prop, nicht mehr im Katalog: Ein Möbelstück kennt seine Brennbarkeit über sein
		# Material (add_furniture), nicht über seine Sorte.
		if amount * falloff >= IGNITE_DAMAGE and prop.flammable:
			ignite(prop)
		damage(prop, amount * falloff, center, push, true)
	# Was davon loser Müll ist und noch steht, fliegt weg – auch jenseits des Schadensradius (LOOSE_BLAST_RING).
	if push_loose:
		_blast_loose(pos, radius)


## Flammenwerfer: alles im Kegel nimmt Schaden, Brennbares fängt Feuer.
func burn_cone(origin: Vector3, dir: Vector3, reach: float, cone_cos: float, amount: float) -> void:
	if net_puppet:
		return   # Multiplayer Stufe 3 (2026-11-18): Brand-Schaden nur beim Host (Zünden kommt als PROP_IGNITE)
	for prop: Prop in _nearby(origin, reach + 1.0):
		if not _alive(prop) or prop.aerial:
			continue
		var to := _center(prop) - origin
		if to.length() > reach + prop.radius or to.normalized().dot(dir) < cone_cos * 0.95:
			continue
		if prop.flammable:
			ignite(prop)
		damage(prop, amount, _center(prop), dir, false, false)   # Flammen schubsen keinen losen Müll


## Alles, was unter einem einstürzenden Gebäude steht (Grundfläche + Rand), wird zerstört – aber STILL.
## Früher lief je Objekt damage(10000) und damit das volle Zerstörbild synchron im Einsturz-Frame. Mit den
## neuen Sorten stehen unter einem 66-m-Grundriss mehrere hundert Objekte: Das risse MAX_PIECES (350) in einem
## Frame leer und löschte damit ALLE älteren Trümmer der Stadt, und es belegte alle 20 Weltstimmen. Der
## Einsturzstaub deckt das Verschwinden ohnehin ab – zwei Splitterwolken und ein Ton reichen als Beleg.
## top_y: nur, was UNTER dieser Höhe steht. Ein herabstürzendes Original-Objekt (Brücke, Deck) begräbt die Straße
## darunter, aber nicht, was auf ihm selbst stand – das ist schon mitgefallen (drop_from). INF = alles wie bisher.
func crush(base: Vector3, half: Vector2, top_y := INF) -> void:
	var shown := 0
	for prop: Prop in _nearby(base, maxf(half.x, half.y) + 2.0):
		if not _alive(prop) or prop.aerial:
			continue
		if absf(prop.position.x - base.x) >= half.x or absf(prop.position.z - base.z) >= half.y:
			continue
		if prop.position.y >= top_y - 0.3:
			continue
		_bury(prop, shown < CRUSH_SHOWN)
		shown += 1


## Unter dem Einsturz begraben: abschreiben, Feuer aus, Kollision und Weg frei, Knoten weg.
## show = dieses eine Objekt noch mit Splittern und Ton (siehe crush).
func _bury(prop: Prop, show: bool) -> void:
	prop.destroyed = true
	_burn_stop(prop)
	_fire_out(prop, 0.4)
	if prop.collision != null and is_instance_valid(prop.collision):
		prop.collision.set_deferred("disabled", true)
	# Loser Original-Körper (kein Feld): Er ist zugleich das Bild und fiele sonst unsichtbar, ohne Form und wach für
	# immer durch die Welt. Beim Straßenmüll nimmt _hide_clutter den Körper mit.
	if prop.clutter == null:
		_drop_body(prop)
	_free_way(prop)
	if show:
		var center := _center(prop)
		_burst_pieces(center, 6, _skin(prop), 0.18, 3.5, prop.position.y)
		_play_smash(prop, center)
	if prop.clutter != null:
		_hide_clutter(prop)
	elif prop.node != null and is_instance_valid(prop.node):
		prop.node.visible = false
	_tell_destroyed(prop, true)
	if net_bus != null and net_bury_events:
		_net_destroyed(prop, Vector3.ZERO, 2)   # Multiplayer Stufe 3 (2026-11-18): PROP_DESTROY vergraben


## RAMMEN: Ein fahrendes Auto räumt ab, was vor ihm steht. pos = Wagenmitte, heading = Fahrtrichtung
## (waagerecht), half_length/half_width = seine halbe Karosserie, speed = sein Tempo in m/s. Geprüft wird das
## Rechteck vor dem Wagen, und zwar über das Raster – niemals linear über alle Objekte.
## Leicht oder schwer entscheidet der KATALOG, nicht der Rest der Lebenspunkte: Ein halb zerschossener
## Betonriegel ist immer noch ein Betonriegel und fliegt nicht davon.
## Losen Müll schiebt ein Wagen auch langsam weg (traffic ruft ab traffic.RAM_MIN_SPEED, 3 m/s) – ein Auto, das im
## Schritttempo durch eine Kiste auf der Fahrbahn gleitet, sähe man sofort. Alles Feste erst ab RAM_MIN_SPEED.
func ram(pos: Vector3, heading: Vector3, half_length: float, half_width: float, speed: float) -> void:
	if speed <= 0.5:
		return
	var solid := speed >= RAM_MIN_SPEED
	var forward := Vector3(heading.x, 0.0, heading.z)
	if forward.length_squared() < 0.0001:
		return
	forward = forward.normalized()
	var side := Vector3(-forward.z, 0.0, forward.x)
	var reach := sqrt(half_length * half_length + half_width * half_width)
	for prop: Prop in _nearby(pos, reach + 1.2):
		if not _alive(prop) or prop.aerial or prop.fixture or prop.ghost:   # durch ein Hologramm fährt man hindurch
			continue
		if absf(prop.position.y - pos.y) > 1.5:
			continue   # andere Etage oder Dach
		var to := prop.position - pos
		if absf(to.dot(forward)) > half_length + prop.radius or absf(to.dot(side)) > half_width + prop.radius:
			continue
		if prop.body != null:
			_ram_loose(prop, to, forward, side, speed)   # loser Müll fliegt weg und bleibt ganz
			continue
		if not solid:
			continue
		if float(prop.spec.get("health", 0.0)) <= RAM_LIGHT:
			damage(prop, 10000.0, _center(prop), forward, false)
		else:
			damage(prop, speed * RAM_DAMAGE, _center(prop), forward, false)


## Wie viele Objekte gerade brennen (Straße und Etage zusammen) – für Messung und Anzeige.
func burning_count() -> int:
	return _burning.size()


## Objekt zu einem getroffenen Physik-Körper – oder null (keins, zerstört, abgemeldet). O(1): ein Wörterbuchzugriff.
## combat._trace fragt hier, wenn der Physikstrahl etwas traf, das keine Struktur ist – dünne Zäune verfehlt der
## runde Trefferzylinder von trace().
func prop_of(collider: Object) -> Prop:
	if collider == null:
		return null
	var prop: Prop = _by_collider.get(collider)
	if prop == null or not _alive(prop):
		return null
	return prop


## Missionsobjekte (mission_objects.gd): Knoten -> Prop für eine ganze Liste in EINEM Lauf über alle Objekte – ein
## Lauf je Knoten wären bei ~8000 Objekten und einer Mission mit hundert Stücken Millionen Vergleiche. Gesucht wird
## der eigene Knoten (Laternen, Bänke, Automaten, Original-Objekte, lose Original-Körper) und das MultiMesh-Feld
## (Kiste, Tonne, Sack, Poller aus dem Editor – ein Feld je Stück). Auch schon zerstörte Objekte kommen zurück: Der
## Aufrufer hält sich den Prop selbst, prop_of liefert nach der Zerstörung null.
func props_for(nodes: Array) -> Dictionary:
	var wanted := {}
	for node: Variant in nodes:
		if is_instance_valid(node) and node is Node:
			wanted[node] = true
	var result := {}
	if wanted.is_empty():
		return result
	for prop: Prop in _props:
		var key: Node = null
		if prop.node != null and is_instance_valid(prop.node):
			key = prop.node
		elif prop.clutter != null and is_instance_valid(prop.clutter):
			key = prop.clutter
		if key != null and wanted.has(key) and not result.has(key):
			result[key] = prop
	return result


## Missionsskript (mission_objects.gd): Objekt versteckt oder wieder gezeigt. Versteckt fällt es aus _alive (kein
## Treffer, keine Explosion, kein Brand, kein Rammen, nichts für das Schwarze Loch); ein laufender Brand geht aus. Seine
## Körper, sein Bild und das Einfrieren eines losen Körpers übernimmt der Aufrufer.
func set_hidden(prop: Prop, hidden: bool) -> void:
	if prop == null or prop.hidden == hidden:
		return
	prop.hidden = hidden
	if hidden and prop.burning:
		_burn_stop(prop)
		_fire_out(prop, 0.4)


## Missionsskript: Das Objekt ist bewegt worden – Fußpunkt und Rasterzellen neu (sonst träfe es eine Explosion an der
## alten Stelle). Loser Körper: Fußpunkt unter seiner Mitte; eigener Knoten: Ursprung + Anmeldeversatz (anchor).
func relocate(prop: Prop) -> void:
	if prop == null or prop.destroyed:
		return
	var foot: Vector3
	if prop.body != null and is_instance_valid(prop.body):
		foot = prop.body.global_position - Vector3.UP * prop.height * 0.5
	elif prop.node != null and is_instance_valid(prop.node):
		foot = prop.node.global_position + prop.anchor
	else:
		return
	_move_prop(prop, foot)


## Splittermaterial in der Katalogfarbe eines Original-Objekts – eines je Farbe, von allen geteilt. Die Shader-
## Materialien der Original-Objekte taugen nicht als Splitter: Ein Quader mit ihnen zeigte ein Stück Atlas.
func skin_for(colour: Color) -> Material:
	if _skins.has(colour):
		return _skins[colour]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(colour.r, colour.g, colour.b, 1.0)
	mat.roughness = 0.85
	_skins[colour] = mat
	return mat


## Splitter von außen (destruction.gd): count kleine Quader in material fliegen von pos weg und bleiben auf ground
## liegen – über dieselbe Trümmerphysik und denselben Deckel (MAX_PIECES) wie alle anderen.
func burst(pos: Vector3, count: int, material: Material, size: float, speed: float, ground: float) -> void:
	_burst_pieces(pos, count, material, size, speed, ground)


## Glas und Bildschirme eines Original-Objekts zerspringen (destruction._shatter_library): Scherbenregen nach der
## Fläche (extent = Hülle: Breite, Höhe, Tiefe), Funken, ein kalter Blitz und das Klirren. ground_y = wo die
## Scherben liegen bleiben.
func shatter_fx(center: Vector3, extent: Vector3, explosive: bool, ground_y: float) -> void:
	var count := clampi(int(extent.x * extent.y / 3.0) + 10, 12, 30)
	_burst_pieces(center, count, _shard_material, 0.12, 6.0 if explosive else 4.0, ground_y)
	Fx.sparks(self, center, Color(0.5, 0.9, 1.0), 24, 6.0)
	Fx.flash(self, center, Color(0.5, 0.9, 1.0), 5.0, 6.0, 0.25)
	_play("lampost_blown", center, -2.0, 1.2)
	if _sfx != null:
		_sfx.play_file_at(Config.SFX_GLASS_BREAK_PATH, center, 0.12, -2.0)


## ES FÄLLT, WAS DARAUF STAND. Ein Original-Objekt (Brücke, Deck, Rampe) bricht weg oder verliert seine Kollision
## (destruction._release): Alles mit dem Fußpunkt in der Grundfläche (Mitte base, halbe Kanten half, waagerecht) und
## im Höhenband y_min..y_max verliert seinen Halt.
##   - Loser Müll wird nur geweckt: Jolt weckt nichts, dessen Stütze verschwindet – er hinge schlafend in der Luft.
##   - Feste Stücke (Zaun, Laterne, Kasten auf dem Deck) werden losgerissen und fallen als Trümmer. throw_piece tastet
##     beim ersten Aufsetzen nach dem echten Boden (_reprobe) – der Zaun von der Brücke landet auf der Straße darunter.
##   - Was schon auf dem Boden steht (weniger als 0,25 m darüber), bleibt stehen: Es stand nicht auf dem Objekt.
## Die Rasterzellen werden direkt durchgegangen (wie _blast_loose) und über ein Wörterbuch entdoppelt – _nearby ist
## quadratisch, und eine 24-m-Brücke deckt sechzehn Zellen voller Straßenmüll ab. Liefert die Zahl der Objekte.
func drop_from(base: Vector3, half: Vector2, y_min: float, y_max: float) -> int:
	var count := 0
	var seen := {}
	var reach := maxf(half.x, half.y) + 1.0
	for cx in range(floori((base.x - reach) / CELL), floori((base.x + reach) / CELL) + 1):
		for cz in range(floori((base.z - reach) / CELL), floori((base.z + reach) / CELL) + 1):
			for prop: Prop in _grid.get(Vector2i(cx, cz), []):
				if seen.has(prop):
					continue
				seen[prop] = true
				if prop.aerial or prop.fixture or prop.kind == "furniture" or not _alive(prop):
					continue
				if absf(prop.position.x - base.x) > half.x or absf(prop.position.z - base.z) > half.y:
					continue
				if prop.position.y < y_min or prop.position.y > y_max:
					continue
				if prop.body != null:
					if is_instance_valid(prop.body):
						prop.body.sleeping = false
						_wake_loose(prop)
						count += 1
					continue
				var floor_y := Terrain.ground_at(prop.position.x, prop.position.z)
				if prop.position.y - floor_y < 0.25:
					continue
				var node := _loosen(prop)
				if node == null:
					continue
				var out := Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0))
				if out.length_squared() > 0.0001:
					out = out.normalized() * randf_range(0.3, 1.2)
				throw_piece(node, out + Vector3.UP * randf_range(0.2, 0.8),
					Vector3(randf_range(-2.0, 2.0), randf_range(-1.0, 1.0), randf_range(-2.0, 2.0)), floor_y, true)
				count += 1
	return count


# ==============================================================================
#  LOSER MÜLL (Kiste, Tonne, Sack als RigidBody3D – siehe LOOSE_*)
# ==============================================================================

## Druckwelle bei pos mit Schadensradius radius: Alles Lose bis LOOSE_BLAST_RING × radius fliegt nach außen und oben
## weg, am Explosionsort mit LOOSE_BLAST_SPEED, am Ringrand mit null. Die Rasterzellen werden DIREKT durchgegangen
## (wie _spread), nicht über _nearby: Dessen Entdoppeln mit result.has() ist quadratisch, und der Ring einer
## Atombombe (35 m) überdeckt möblierte Häuser mit hunderten Stücken je Zelle. Entdoppelt wird hier über
## blast_serial – ein Objekt in zwei Zellen fliegt nicht doppelt so schnell.
func _blast_loose(pos: Vector3, radius: float) -> void:
	var ring := radius * LOOSE_BLAST_RING
	if ring <= 0.0:
		return
	var band := maxf(LOOSE_BLAST_BAND, radius * 0.5)
	var space := get_world_3d().direct_space_state
	_blast_serial += 1
	for cx in range(floori((pos.x - ring) / CELL), floori((pos.x + ring) / CELL) + 1):
		for cz in range(floori((pos.z - ring) / CELL), floori((pos.z + ring) / CELL) + 1):
			for prop: Prop in _grid.get(Vector2i(cx, cz), []):
				if prop.body == null or prop.blast_serial == _blast_serial or not _alive(prop):
					continue
				prop.blast_serial = _blast_serial
				var to := _center(prop) - pos
				var distance := maxf(0.0, to.length() - prop.radius)
				if distance >= ring or absf(to.y) > band:
					continue
				# Deckung: Steht ein Gebäude dazwischen, kommt die Druckwelle nicht an. Der Strahl beginnt 0,3 m
				# vor dem Explosionsort – eine Rakete zündet AUF der Fassade, und die zählt nicht als Deckung.
				if to.length() > 0.6:
					var from := pos + to.normalized() * 0.3
					var cover := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, _center(prop), Config.LAYER_BUILDINGS))
					if not cover.is_empty():
						continue
				var out := Vector3(to.x, 0.0, to.z)
				out = out.normalized() if out.length_squared() > 0.01 \
					else Vector3(randf_range(-1, 1), 0.0, randf_range(-1, 1)).normalized()
				var speed := LOOSE_BLAST_SPEED * (1.0 - distance / ring) * float(prop.spec["loose"].get("fling", 1.0))
				_launch(prop, out * speed + Vector3.UP * speed * randf_range(0.45, 0.8), 0.25)
				if flight_hook.is_valid():
					flight_hook.call("trash", prop, {})   # was dabei mit Tempo auf Menschen trifft, verletzt sie schwer


## Alle losen Stücke im Umkreis ring um pos, die nächsten zuerst, höchstens limit: [{"prop", "distance"}]. Für die wandernde
## Druckwelle der Atombombe (combat/shockwave.gd), die sie nach ihrer Ankunftszeit anstößt. Wie _blast_loose über die Rasterzellen
## und mit blast_serial entdoppelt, aber OHNE Deckungsstrahl – den schießt die Welle erst, wenn sie ein Stück erreicht.
func loose_in_ring(pos: Vector3, ring: float, limit: int) -> Array:
	var found: Array = []
	_blast_serial += 1
	for cx in range(floori((pos.x - ring) / CELL), floori((pos.x + ring) / CELL) + 1):
		for cz in range(floori((pos.z - ring) / CELL), floori((pos.z + ring) / CELL) + 1):
			for prop: Prop in _grid.get(Vector2i(cx, cz), []):
				if prop.body == null or prop.blast_serial == _blast_serial or not _alive(prop):
					continue
				prop.blast_serial = _blast_serial
				var distance := _center(prop).distance_to(pos)
				if distance < ring:
					found.append({"prop": prop, "distance": distance})
	found.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["distance"]) < float(b["distance"]))
	if found.size() > limit:
		found.resize(limit)
	return found


## Treffer ohne Zerstörung: ein Schubs in Schussrichtung, angesetzt am Treffpunkt – eine Tonne wackelt, kippt nach
## ein paar Treffern und rollt weg, eine Kiste rutscht.
func _nudge_loose(prop: Prop, dir: Vector3, amount: float, point: Vector3) -> void:
	var body := prop.body
	if not is_instance_valid(body):
		return
	var speed := minf(amount * LOOSE_SHOT_PUSH, LOOSE_SHOT_MAX)
	var push := Vector3(dir.x, 0.0, dir.z)
	if speed < LOOSE_SHOT_MIN or push.length_squared() < 0.0001:
		return
	push = push.normalized() * speed + Vector3.UP * speed * 0.25
	body.sleeping = false
	body.apply_impulse(push * body.mass, point - body.global_position)
	_wake_loose(prop)


## WEGSCHLEUDERN (Repulsor Rifle, combat._shove; Nutzer 2026-10-07: „auch müll kann geschleudert werden und leute töten“):
## Das Stück bekommt waagerecht speed m/s in dir und einen Hüpfer mit up m/s – es fliegt, prallt auf und überschlägt sich.
## Was dabei mit Tempo auf Menschen oder Wagen trifft, verletzt sie schwer (shove_collisions.gd, das den Körper über
## loose_motion verfolgt). GESETZT, NICHT AUFADDIERT wie bei _ram_loose: Ein zweiter Schuss auf dasselbe Stück macht es nicht
## schneller. Schwere Stücke (Automat, Bank) fliegen langsamer (Rezept "fling"). false: kein loser Körper oder zerstört.
func shove_loose(prop: Prop, dir: Vector3, speed: float, up: float) -> bool:
	var body := prop.body
	if body == null or prop.destroyed or prop.hidden or not is_instance_valid(body):
		return false
	var flat := Vector3(dir.x, 0.0, dir.z)
	if flat.length_squared() < 0.0001:
		return false
	var fling := minf(float(prop.spec["loose"].get("fling", 1.0)), 1.0)
	var want := flat.normalized() * speed * fling + Vector3.UP * up
	_launch(prop, want - body.linear_velocity, 0.0)   # in der Mitte angesetzt: ohne Drall fliegt es gerade (25 cm darüber schlug es senkrecht aus)
	return true


## Lage und Tempo eines losen Körpers für den Aufprall (shove_collisions.gd): {"pos", "vel", "radius", "mass"} oder {},
## wenn er zerstört, weg oder eingeschlafen ist.
func loose_motion(prop: Prop) -> Dictionary:
	var body := prop.body
	if body == null or prop.destroyed or prop.hidden or not is_instance_valid(body) or body.sleeping:
		return {}
	return {"pos": body.global_position, "vel": body.linear_velocity, "radius": prop.radius,
		"mass": float(prop.spec["loose"].get("mass", 10.0))}


## Aufprall: der Körper behält nur den Anteil keep seines Tempos (er hat seine Wucht im Getroffenen gelassen).
func loose_cut(prop: Prop, keep: float) -> void:
	var body := prop.body
	if body != null and is_instance_valid(body):
		body.linear_velocity *= clampf(keep, 0.0, 1.0)


## Ein fahrendes Auto erwischt losen Müll: Er fliegt in Fahrtrichtung etwas schneller als der Wagen davon, zur Seite,
## auf der er lag, und überschlägt sich (Stoß über der Mitte angesetzt). Kaputt geht dabei nichts – ein Sack auf der
## Motorhaube ist kein Schaden, den irgendwer zählt. to = Fußpunkt minus Wagenmitte.
## GESETZT, NICHT AUFADDIERT: props.ram läuft je Wagen alle 0,12 s (traffic.RAM_TICK). Liegt das Stück beim nächsten
## Blick noch im Rechteck, bekäme es sonst jedes Mal neuen Schwung und flöge immer schneller.
func _ram_loose(prop: Prop, to: Vector3, forward: Vector3, side: Vector3, speed: float) -> void:
	var body := prop.body
	if not is_instance_valid(body):
		return
	var lateral := side if to.dot(side) >= 0.0 else -side
	# Seitwärts und nach oben erst mit vollem Tempo voll: Ein Wagen im Schritttempo schiebt, er schleudert nicht
	var fling := float(prop.spec["loose"].get("fling", 1.0)) * minf(1.0, speed / 8.0)
	var want := forward * speed * randf_range(1.05, 1.3) + lateral * randf_range(1.5, 3.5) * fling \
		+ Vector3.UP * randf_range(1.5, 3.5) * fling
	if body.linear_velocity.dot(forward) >= speed:
		return   # fliegt dem Wagen schon davon
	var first := body.linear_velocity.length_squared() < 1.0
	_launch(prop, want - body.linear_velocity, 0.2)
	if first:
		var bump: Array = prop.spec["loose"].get("bump", [])
		if bump.size() == 3:
			_play(String(bump[0]), _center(prop), float(bump[1]), float(bump[2]))


## Schwung geben: velocity_change in m/s (unabhängig von der Masse), angesetzt lift Meter über der Mitte – so kippt und
## überschlägt sich das Stück, statt steif zu gleiten. Fliegt es schnell, rechnet Jolt es kontinuierlich
## (LOOSE_CCD_SPEED); _sync_loose schaltet das beim Einschlafen wieder ab.
func _launch(prop: Prop, velocity_change: Vector3, lift: float) -> void:
	var body := prop.body
	if not is_instance_valid(body):
		return
	body.sleeping = false
	body.apply_impulse(velocity_change * body.mass, Vector3.UP * lift)
	if (body.linear_velocity + velocity_change).length() > LOOSE_CCD_SPEED:
		body.continuous_cd = true
	_wake_loose(prop)


## Das Bild folgt dem Körper – nur für die wachen. Instanz, Fußpunkt, Rasterzellen und ein laufender Brand (der
## steht bei Feld-Sorten fest in der Welt, siehe ignite) ziehen mit. Ist der Körper eingeschlafen, wird die
## Ruhelage noch einmal geschrieben und er fällt aus der Liste. Kosten: nichts, solange nichts bewegt wird.
func _sync_loose() -> void:
	for i in range(_loose_awake.size() - 1, -1, -1):
		var prop: Prop = _loose_awake[i]
		var body := prop.body
		if prop.destroyed or body == null or not is_instance_valid(body):
			prop.awake = false
			_loose_awake.remove_at(i)
			continue
		var xform := body.global_transform
		var under := xform.origin.y - Terrain.height_at(xform.origin.x, xform.origin.z)   # über/unter dem Gelände
		if under < LOOSE_LOST_Y or (Terrain.active and under < -LOOSE_UNDER_TERRAIN):
			# Durch eine Lücke aus der Welt gefallen: still abschreiben wie ein begrabenes Stück
			prop.awake = false
			_loose_awake.remove_at(i)
			_bury(prop, false)
			continue
		if is_instance_valid(prop.clutter) and prop.clutter.multimesh != null:
			prop.clutter.multimesh.set_instance_transform(prop.index, prop.clutter.global_transform.affine_inverse() * xform)
		var step := _move_prop(prop, xform.origin - Vector3.UP * prop.height * 0.5)
		# Nur bei Feld-Instanzen: Deren Brand steht fest in der Welt. Ein loser Original-Körper trägt sein Feuer als
		# Kind (ignite, local) – es fährt schon mit, ein zweiter Schritt schöbe es doppelt so weit.
		if step != Vector3.ZERO and prop.clutter != null and prop.fire != null and is_instance_valid(prop.fire):
			prop.fire.global_position += step
		if body.sleeping and Engine.get_physics_frames() - prop.wake_tick > LOOSE_WAKE_GRACE:
			body.continuous_cd = false
			prop.awake = false
			_loose_awake.remove_at(i)


## Fußpunkt versetzen. Die Rasterzellen werden nur angefasst, wenn sich ihr Satz ändert (die allermeisten Schritte
## eines rutschenden Sacks bleiben in derselben 8-m-Zelle). Liefert den Versatz.
func _move_prop(prop: Prop, foot: Vector3) -> Vector3:
	var step := foot - prop.position
	if step.length_squared() < 0.000001:
		return Vector3.ZERO
	var reach := _span(prop)
	var same := floori((prop.position.x - reach) / CELL) == floori((foot.x - reach) / CELL) \
		and floori((prop.position.x + reach) / CELL) == floori((foot.x + reach) / CELL) \
		and floori((prop.position.z - reach) / CELL) == floori((foot.z - reach) / CELL) \
		and floori((prop.position.z + reach) / CELL) == floori((foot.z + reach) / CELL)
	if same:
		prop.position = foot
	else:
		_unregister(prop)
		prop.position = foot
		_register_cells(prop)
	return step


## Den Körper aufgeben (die Instanz verschwindet, fliegt als Trümmer davon oder wird abgemeldet). Aus _loose_awake
## fällt das Stück beim nächsten _sync_loose von selbst (body == null).
func _drop_body(prop: Prop) -> void:
	if prop.body == null:
		return
	var at := prop.position + Vector3.UP * prop.height * 0.5
	_by_body.erase(prop.body)
	if is_instance_valid(prop.body):
		at = prop.body.global_position
		prop.body.queue_free()
	prop.body = null
	prop.collision = null
	_wake_loose_near(at, LOOSE_WAKE_REACH)


## Losen Müll um center wecken (siehe LOOSE_WAKE_REACH): Was auf einem verschwundenen Körper, Pflanzkübel oder
## Automaten lag, fällt dann, statt in der Luft weiterzuschlafen. Schlafendes kostet sonst nichts – ein Weckruf
## zu viel nur einen halben Schlaftakt.
func _wake_loose_near(center: Vector3, reach: float) -> void:
	for cx in range(floori((center.x - reach) / CELL), floori((center.x + reach) / CELL) + 1):
		for cz in range(floori((center.z - reach) / CELL), floori((center.z + reach) / CELL) + 1):
			for prop: Prop in _grid.get(Vector2i(cx, cz), []):
				if prop.body == null or prop.destroyed or prop.hidden or not is_instance_valid(prop.body):
					continue
				var mid := _center(prop)
				if absf(mid.y - center.y) > reach + prop.height \
						or Vector2(mid.x - center.x, mid.z - center.z).length() > reach + prop.radius:
					continue
				# Nach dem KÖRPER fragen, nicht nach prop.awake: Die Liste kann einen Körper führen, der noch schläft
				if prop.body.sleeping:
					prop.body.sleeping = false
				_wake_loose(prop)


## Wo Splitter und weggeschleuderte Teile liegen bleiben: der Fußpunkt – bei WACHEM losem Müll aber der Boden unter
## ihm. prop.position folgt dem Körper auch in die Luft (Druckwelle, Schwarzes Loch); die Trümmerphysik tastet nicht
## nach dem Boden und ließe die Splitter sonst in Flughöhe für PIECE_LIFETIME hängen. Schlafender Müll liegt schon
## (vielleicht auf einer Kiste) – dort stimmt der Fußpunkt.
func _debris_floor(prop: Prop) -> float:
	if prop.body == null or not prop.awake or not is_instance_valid(prop.body):
		return prop.position.y
	var at := prop.body.global_position
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(
		at, at + Vector3.DOWN * 80.0, Config.LAYER_GROUND | Config.LAYER_BUILDINGS))
	return prop.position.y if hit.is_empty() else minf(prop.position.y, float(hit["position"].y))


## Wo eine Feld-Instanz gerade steht (Weltkoordinaten). Bei losem Müll ist das der Körper: Das MultiMesh hinkt bis
## zum nächsten _sync_loose ein Bild hinterher, und unter --headless liefert get_instance_transform nur die
## Einheitsmatrix.
func _instance_xform(prop: Prop) -> Transform3D:
	if prop.body != null and is_instance_valid(prop.body):
		return prop.body.global_transform
	return prop.clutter.global_transform * prop.clutter.multimesh.get_instance_transform(prop.index)


# ==============================================================================
#  MÖBEL (building_interiors.gd meldet die Stücke jeder gebauten Etage an)
# ==============================================================================

## Ein Möbelstück anmelden. node = Stellplatzknoten (interior_kit.Floor.put: alle Meshes des Stücks hängen darunter,
## sein Ursprung ist die Mitte der Stellfläche auf dem Fußboden), size = Stellfläche in x/z (achsparallel – die
## Häuser stehen achsparallel), top = Oberkante über dem Boden. Trefferzylinder aus der Stellfläche, Lebenspunkte
## nach ihrer Größe. SCHWERE Stücke (ab FURNITURE_HEAVY_AREA oder FURNITURE_HEAVY_TOP) bekommen einen
## Kollisionsquader im Körper body (der liegt auf Config.LAYER_RAILING: hält Figuren auf, lässt Kugeln und Blicke
## durch – getroffen werden sie über den Zylinder wie alles hier) und ein RVO-Hindernis auf der Karte map, damit
## Figuren um sie herum statt gegen sie laufen. Leichtes bekommt beides nicht: Es wird umgerannt (bump_at).
## allow_heavy = false: nie fest, immer umrennbar (Kleinkram des Detailpasses – er kennt die Möbel des Grundausbaus
## nicht und stellte schwere Schränke in den einzigen Gang, gemessen 0,63 m Restbreite hinter einer Tür).
## Ein RVO-Hindernis bekommt kein Möbel mehr: Die Etagen-Navigation spart schwere Stücke inzwischen aus
## (building_interiors._bake_floor_navigation), und am Rand eines Hindernisses lieferte RVO Geschwindigkeit 0 statt
## eines Entlanggleitens – gemessen 30 Stau-Fälle je Minute auf einer Verkaufsetage. map und avoidance_layers
## bleiben in der Signatur, damit ältere Aufrufer nicht brechen.
## flammable = das Stück brennt (Holz, Stoff, Papier, Laub). Die Sorte weiß das NICHT: Ein Möbel kennt seine
## Brennbarkeit über sein Material, und "furniture" steht für alles vom Papierkorb bis zur Stahltheke –
## darum kommt das Flag je Stück vom Aufrufer (building_interiors liest es aus dem Palettenschlüssel).
## fixture = Festeinbau (Aufzugstür, Deckenrig, Geländer): Er kippt nicht um. Ein Deckenobjekt, das um seine
## eigene Fußkante kippt, schwenkt 90 Grad in den Raum.
## Beide Parameter stehen AM ENDE: Die Datei hält ältere Aufrufer ausdrücklich stabil (siehe map/_avoidance_layers).
func add_furniture(node: Node3D, size: Vector2, top: float, body: StaticBody3D, _map: RID, _avoidance_layers: int,
		allow_heavy := true, flammable := false, fixture := false) -> Prop:
	var prop := _make("furniture")
	prop.node = node
	prop.flammable = flammable
	prop.fixture = fixture
	var foot := node.global_position
	prop.position = foot
	prop.rect = Rect2(Vector2(foot.x, foot.z) - size / 2.0, size)
	prop.radius = size.length() / 2.0
	prop.height = maxf(top, 0.2)
	var area := size.x * size.y
	prop.health = lerpf(FURNITURE_HEALTH.x, FURNITURE_HEALTH.y, clampf(area / 3.0, 0.0, 1.0))
	prop.heavy = allow_heavy and not fixture and (area >= FURNITURE_HEAVY_AREA or top >= FURNITURE_HEAVY_TOP)
	if prop.heavy and body != null:
		var solid := minf(prop.height, FURNITURE_COLLISION_TOP)
		var shape := BoxShape3D.new()
		shape.size = Vector3(size.x, solid, size.y)
		var collision := CollisionShape3D.new()
		collision.shape = shape
		body.add_child(collision)
		collision.global_position = foot + Vector3.UP * solid / 2.0
		prop.collision = collision
		_by_shape[collision] = prop
	prop.home = foot
	_register(prop)
	return prop


## Möbel wieder abmelden (der Detailpass einer verlassenen Etage wird freigegeben, ein Haus stürzt ein):
## Hindernisse und Kollisionsquader weg, Einträge aus Raster und Liste.
func remove_furniture(list: Array) -> void:
	_forget(list)


## Gemeinsamer Abmeldeweg für Möbel und nachgemeldete Objekte: Hindernis und Kollisionsquader weg, laufender
## Brand aus, Rastereinträge weg, Eintrag in _props nur MARKIERT.
## Die Liste _props wird bewusst NICHT bei jedem Aufruf neu gebaut (das war O(n) je Etagenwechsel und bei
## ~8000 Props der teuerste Posten des Wechsels), sondern erst, wenn ein Viertel von ihr tot ist. Gefunden
## wird ein Objekt ohnehin nur über das Raster, und daraus ist es sofort draußen.
func _forget(list: Array) -> void:
	if list.is_empty():
		return
	for prop: Prop in list:
		if prop.removed:
			continue
		prop.removed = true
		prop.destroyed = true
		_burn_stop(prop)
		_fire_out(prop, 0.5)
		_drop_body(prop)   # loser Müll: vor _release, das sonst nur die Form aus dem Körper nähme
		_release(prop)
		_unregister(prop)
		for body in prop.colliders:
			if _by_collider.get(body) == prop:
				_by_collider.erase(body)
		prop.colliders.clear()
		NetIds.release(prop)   # Multiplayer Stufe 0 (2026-11-17): abgemeldet (Möbel einer verlassenen Etage) – Eintrag weg
		_removed += 1
	if _removed >= COMPACT_MIN and _removed >= int(_props.size() * COMPACT_SHARE):
		_compact()


## Die Leichen aus _props werfen. Amortisiert: Ein Durchlauf je COMPACT_SHARE der Liste.
func _compact() -> void:
	var kept: Array[Prop] = []
	for prop: Prop in _props:
		if not prop.removed:
			kept.append(prop)
	_props = kept
	_removed = 0


## Eine laufende Figur (walker.bumps_furniture – die Squad-Agenten) rennt leichte Möbel um: Alles Leichte auf
## ihrer Etage, dessen Stellfläche (plus BUMP_REACH) sie trifft, kippt in Laufrichtung. Schweres hält sie auf.
func bump_at(pos: Vector3, dir: Vector3) -> void:
	for prop: Prop in _nearby(pos, BUMP_REACH + 0.6):
		# Festeinbauten (fixture) rennt niemand um: Eine Aufzugstür bleibt, wo sie ist.
		if prop.kind != "furniture" or prop.heavy or prop.fixture or prop.toppled or not _alive(prop):
			continue
		if absf(pos.y - prop.position.y) > 1.2:
			continue  # andere Etage
		if not prop.rect.grow(BUMP_REACH).has_point(Vector2(pos.x, pos.z)):
			continue
		_topple_furniture(prop, dir)   # stumm: siehe PUSH_SPEED


## Eine Figur ist beim Laufen (move_and_slide) gegen schwere Möbel gestoßen: jedes davon ein Stück zur Seite
## schieben (siehe PUSH_SPEED). walker = die Figur, dir = ihre waagerechte Laufrichtung (Länge = Tempo), delta =
## Physik-Schritt. Aufgerufen von walker.gd, nur wenn es in diesem Schritt einen Stoß gab – sonst kostet es nichts.
func push_from(walker: CharacterBody3D, dir: Vector3, delta: float) -> void:
	var forward := Vector3(dir.x, 0.0, dir.z)
	if forward.length_squared() < 0.0001:
		return
	forward = forward.normalized()
	# Kommt die Figur trotz Stoß kaum vom Fleck, hält das Möbel sie fest (get_real_velocity ist die
	# Bewegung NACH dem Abgleiten). Wer treten darf, zerbricht es nach KICK_SECONDS.
	var real := walker.get_real_velocity()
	var held := Vector2(real.x, real.z).length() < KICK_SPEED
	var kicks := bool(walker.get("kicks_furniture"))
	for i in walker.get_slide_collision_count():
		var hit := walker.get_slide_collision(i)
		var prop: Prop = _by_shape.get(hit.get_collider_shape())
		if prop == null or prop.toppled or not _alive(prop):
			continue
		if kicks and held:
			prop.blocked += delta
			if prop.blocked >= KICK_SECONDS:
				_kick_furniture(prop, forward)
				continue
		else:
			prop.blocked = maxf(0.0, prop.blocked - delta)
		_push(prop, walker.global_position, forward, delta, kicks)


## Ein Stück seitlich wegschieben: quer zur Laufrichtung, auf die Seite, auf der seine Mitte liegt – so gibt es
## den Weg frei, statt vor der Figur hergeschoben zu werden. Knoten, Kollisionsquader, Stellfläche und Raster
## ziehen mit. Ist PUSH_MAX erreicht, kippt es (_topple_furniture gibt auch die Kollision frei).
func _push(prop: Prop, from: Vector3, forward: Vector3, delta: float, kicks := false) -> void:
	var side := Vector3(-forward.z, 0.0, forward.x)
	var to_prop := Vector3(prop.position.x - from.x, 0.0, prop.position.z - from.z)
	if to_prop.dot(side) < 0.0:
		side = -side
	var step := side * PUSH_SPEED * delta
	var moved := Vector2(prop.position.x + step.x - prop.home.x, prop.position.z + step.z - prop.home.z).length()
	if moved > PUSH_MAX:
		# Weiter geht es nicht: Wer treten darf, zertritt es (dann liegt kein Klotz mehr in der Wand),
		# alle anderen kippen es nur um – umgekippt gibt es den Weg genauso frei.
		if kicks:
			_kick_furniture(prop, forward)
			return
		_topple_furniture(prop, forward)   # stumm: siehe PUSH_SPEED
		return
	_unregister(prop)
	prop.position += step
	prop.rect.position += Vector2(step.x, step.z)
	if is_instance_valid(prop.node):
		prop.node.global_position += step
	if prop.collision != null and is_instance_valid(prop.collision):
		prop.collision.global_position += step
	_register_cells(prop)


## Weggetreten: Das Möbel zerbricht wie unter Beschuss (kippt, Splitter, Licht aus) und gibt seinen
## Kollisionsquader frei – die Figur läuft im nächsten Schritt hindurch. Kein Schaden für irgendwen,
## es ist ein Tritt, kein Schuss.
func _kick_furniture(prop: Prop, dir: Vector3) -> void:
	prop.blocked = 0.0
	prop.health = 0.0
	_destroy(prop, dir, false)   # stumm wie jedes umfallende Möbel (siehe _smash_furniture)


## Aus den Rasterzellen austragen bzw. wieder eintragen (nach dem Verschieben liegt es woanders).
func _unregister(prop: Prop) -> void:
	var reach := _span(prop)
	for cx in range(floori((prop.position.x - reach) / CELL), floori((prop.position.x + reach) / CELL) + 1):
		for cz in range(floori((prop.position.z - reach) / CELL), floori((prop.position.z + reach) / CELL) + 1):
			var cell: Array = _grid.get(Vector2i(cx, cz), [])
			cell.erase(prop)


func _register_cells(prop: Prop) -> void:
	var reach := _span(prop)
	for cx in range(floori((prop.position.x - reach) / CELL), floori((prop.position.x + reach) / CELL) + 1):
		for cz in range(floori((prop.position.z - reach) / CELL), floori((prop.position.z + reach) / CELL) + 1):
			var key := Vector2i(cx, cz)
			if not _grid.has(key):
				_grid[key] = []
			_grid[key].append(prop)


## Kollisionsquader und Ausweichhindernis eines Möbels aufgeben (umgekippt, zerschossen oder abgemeldet).
func _release(prop: Prop) -> void:
	if prop.obstacle.is_valid():
		NavigationServer3D.free_rid(prop.obstacle)
		prop.obstacle = RID()
	if prop.collision != null:
		_by_shape.erase(prop.collision)
		if is_instance_valid(prop.collision):
			prop.collision.queue_free()
	prop.collision = null


## Möbel kippt um die Fußkante auf der abgewandten Seite (wie der Getränkeautomat) und rutscht ein Stück.
func _topple_furniture(prop: Prop, dir: Vector3) -> void:
	prop.toppled = true
	_release(prop)
	if not is_instance_valid(prop.node):
		return
	_break_dancers_on(prop.node, dir, false)   # eine Holo-Tänzerin darauf kippt nicht mit – ihr Projektor ist hin
	var away := Vector3(dir.x, 0.0, dir.z)
	away = away.normalized() if away.length_squared() > 0.01 else Vector3(randf_range(-1, 1), 0.0, randf_range(-1, 1)).normalized()
	var node := prop.node
	var start := node.global_transform
	var half := minf(prop.rect.size.x, prop.rect.size.y) / 2.0
	var pivot := prop.position + away * half
	var axis := Vector3.UP.cross(away)
	var angle := deg_to_rad(randf_range(78.0, 92.0))
	var slide := away * randf_range(0.15, 0.4)
	var tween := node.create_tween()
	tween.tween_method(func(t: float) -> void:
		var turn := Transform3D(Basis(axis, angle * t), Vector3.ZERO)
		var around := Transform3D(Basis.IDENTITY, pivot) * turn * Transform3D(Basis.IDENTITY, -pivot)
		node.global_transform = around * start
		node.global_position += slide * t, 0.0, 1.0, 0.6).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)


## Zerschossen: kippt (falls es noch steht), Splitter in seinem Material, Bildschirme und Leuchtdioden erlöschen.
func _smash_furniture(prop: Prop, dir: Vector3, explosive: bool) -> void:
	var center := _center(prop)
	var material := _skin(prop)
	_fire_out(prop, 0.6)   # in einer Etage darf kein Brand über das Stück hinaus stehen bleiben
	_break_dancers_on(prop.node, dir, explosive)   # Holo-Tänzerin darauf – auch auf Festeinbauten, die nicht kippen
	if prop.fixture:
		# Festeinbau: Er kippt NICHT. Ein Deckenobjekt um seine eigene Fußkante zu drehen, schwenkt es
		# 90 Grad in den Raum. Den Kollisionsquader gibt er trotzdem frei – das erledigte sonst das Kippen.
		prop.toppled = true
		_release(prop)
	elif not prop.toppled:
		_topple_furniture(prop, dir)
	if is_instance_valid(prop.node):
		for part in prop.node.get_children():
			if part is MeshInstance3D and part.material_override is StandardMaterial3D and part.material_override.emission_enabled:
				part.material_override = _dark
		_power_down(prop.node)   # echte Lichter (Lampe, Aufzug) gingen sonst nach dem Treffer weiter an
	_burst_pieces(center, 9 if explosive else 5, material, 0.13, 6.0 if explosive else 3.5, prop.position.y)
	Fx.sparks(self, center, Color(1.0, 0.8, 0.45), 8, 4.0)
	# STUMM (Nutzer 2026-10-12: „Möbel, die umfallen, sollen keinen Sound mehr machen“): Hier spielte ein Querschläger
	# (ricochet −6 dB) – bei jedem weggetretenen Stuhl, jedem zerschossenen Schreibtisch. Schuss und Explosion
	# haben ihren eigenen Ton; das Umfallen selbst bleibt lautlos.


## Material des größten Meshes eines Möbels (für seine Splitter).
func _furniture_material(prop: Prop) -> Material:
	var best: Material = _dark
	var best_size := 0.0
	if is_instance_valid(prop.node):
		for part in prop.node.get_children():
			if part is MeshInstance3D and part.mesh != null and part.material_override != null:
				var size: float = part.mesh.get_aabb().size.length()
				if size > best_size:
					best_size = size
					best = part.material_override
	return best


# ==============================================================================
#  BRAND (ein Weg für alle Sorten)
# ==============================================================================

## Brennbares Objekt anzünden. EIN Weg für alles: Größe und Dauer wachsen mit dem Trefferzylinder, das Rezept
## in KINDS darf beides überschreiben. Was danach passiert, macht _burn_round – verkohlen, schrumpfen,
## ausbrennen, Nachbarn anstecken.
## REIHENFOLGE: Erst ALLE Abbruchgründe, dann burning setzen. Vorher stand burning vor einem möglichen Return
## und ein Baum ohne Krone galt für immer als brennend, ohne je zu brennen – und splitterte fälschlich verkohlt.
func ignite(prop: Prop) -> void:
	if prop == null or prop.burning or not prop.flammable or not _alive(prop):
		return
	# Möbel zählen gegen ihren eigenen Deckel: Eine aufgeschnittene Etage würde sonst den Deckel der ganzen
	# Stadt aufbrauchen. Ist er erreicht, verkohlt das Stück und zerbricht trotzdem – ein Flammenwerfer in
	# einer vollen Etage soll nicht wirkungslos sein, er kostet nur kein Feuer mehr.
	var indoor := prop.kind == "furniture"
	if (indoor and _furniture_fires >= MAX_FURNITURE_FIRES) or (not indoor and _fires >= MAX_BURNING):
		if indoor:
			prop.burning = true
			_char_meshes(_burn_meshes(prop), CHAR_COOL)
			_after(prop, BURN_NO_FLAME, func() -> void:
				if _alive(prop):
					_destroy(prop, Vector3.UP, false))
		else:
			# Draußen bleibt das Objekt stehen und nimmt weiter Schaden aus dem Flammenkegel – es wird aber
			# sichtbar angekohlt, damit ein Flammenwerfer bei vollem Deckel nicht wirkungslos AUSSIEHT.
			# prop.burning wird dabei ausdrücklich NICHT gesetzt: Sonst meldete die Zielanzeige "brennt",
			# obwohl keine Flamme da ist, und die Splitter kämen in Kohlefarbe.
			_char_meshes(_burn_meshes(prop), CHAR_COOL)
		return
	prop.burning = true
	# Aus dem Trefferzylinder: eine Kiste (r 0,45) brennt klein und kurz, ein Baum (r 1,0) groß und lang.
	# Die Grenzen 0,45/1,3 und 6/14 s sind die Spanne, die Fx.fire sinnvoll skaliert (fx.gd: Flammenzahl
	# 3-6, Licht 0,8-3,0, Reichweite 3*size+2).
	var size := clampf(maxf(prop.radius, prop.height * 0.25), 0.45, 1.3)
	var life := clampf(4.0 + 6.0 * size, 6.0, 14.0)
	if prop.spec.has("burn"):
		var recipe: Vector2 = prop.spec["burn"]
		size = recipe.x
		life = recipe.y
	# Mit Restsubstanz (Baum) brennt es die volle Zeit und bleibt verkohlt stehen; alles andere fällt nach
	# BURN_COLLAPSE zusammen und verglimmt als Trümmerhaufen weiter.
	prop.burn_total = life if prop.spec.has("rest") else life * BURN_COLLAPSE
	prop.burn_left = prop.burn_total
	prop.burn_stage = 0
	prop.spread_left = SPREAD_EVERY
	if _burning.is_empty():
		_burn_clock = SPREAD_TICK   # erste Runde eine volle Taktzeit später, sonst zählt sie zu viel
	_burning.append(prop)
	if indoor:
		_furniture_fires += 1
	else:
		_fires += 1
	# Licht nur für große Brände: Es gibt 10 Feuerlichter in der ganzen Stadt (fx.gd MAX_FIRE_LIGHTS), die
	# sollen an Bäumen und Tanks hängen, nicht an Müllsäcken.
	var with_light := size >= FIRE_LIGHT_SIZE
	var crown := _crown_of(prop)
	if crown != null:
		# Laubsorte: Die Flamme sitzt IN der Krone, knapp unter ihrer Mitte – und fällt mit ihr, wenn der
		# Baum umgeknickt wird.
		prop.fire = Fx.fire(crown, Vector3.DOWN * 0.3, size, life, with_light, true)
	elif prop.node != null and is_instance_valid(prop.node):
		# Träger ist der Knoten selbst, local = true: Das Feuer fährt beim Umkippen mit und stirbt mit dem
		# Objekt. Bei Etagenmöbeln ist das PFLICHT – sonst hängt der Brand top_level am Props-Knoten und
		# brennt sichtbar weiter, wenn die Etage verborgen wird.
		var lift := minf(prop.height * 0.35, 1.2)
		prop.fire = Fx.fire(prop.node, prop.position + Vector3.UP * lift - prop.node.global_position,
			size, life, with_light, true)
	else:
		# MultiMesh-Instanz: Es gibt keinen eigenen Knoten, also steht der Brand fest in der Welt.
		prop.fire = Fx.fire(self, prop.position + Vector3.UP * 0.1, size, life, with_light, false)
	if indoor and prop.fire != null:
		# Sonst wäre das Feuer das einzige Teil der Etage, das der Mond beleuchtet. Im Keller: Untergrund-Ebene.
		_set_interior_layer(prop.fire, _storey_layers(prop))
	if net_bus != null:
		var net_id := _net_prop_id(prop)   # Multiplayer Stufe 3 (2026-11-18): PROP_IGNITE (Möbel und Spiel-IDs nicht)
		if net_id != 0:
			net_bus.call("prop_ignite", net_id)


## Die Runde des Brandes: Sie läuft nur alle SPREAD_TICK, nicht je Frame – ein Brand braucht keine 60 Hz.
## Von hinten nach vorne, damit Ausgebranntes herausfallen kann, während weiter vorne noch gezählt wird.
func _burn_round(delta: float) -> void:
	if _burning.is_empty():
		return
	_burn_clock -= delta
	if _burn_clock > 0.0:
		return
	var step := SPREAD_TICK - _burn_clock   # die wirklich vergangene Zeit, nicht der Sollwert
	_burn_clock = SPREAD_TICK
	for i in range(_burning.size() - 1, -1, -1):
		var prop: Prop = _burning[i]
		if not _alive(prop):
			_burn_stop(prop)
			continue
		prop.burn_left -= step
		var done := prop.burn_total - prop.burn_left
		if prop.burn_stage < 1 and done >= prop.burn_total * CHAR_AT and bool(prop.spec.get("char", false)):
			prop.burn_stage = 1
			_char_meshes(_burn_meshes(prop), CHAR_COOL)
		if prop.burn_stage < 2 and done >= prop.burn_total - SHRINK_SECONDS and prop.spec.has("shrink"):
			prop.burn_stage = 2
			var crown := _crown_of(prop)
			if crown != null:
				# Laub verbrennt: die Krone schrumpft zu einem verkohlten Gerippe
				crown.create_tween().tween_property(crown, "scale", prop.spec["shrink"], SHRINK_SECONDS)
		if prop.burn_left <= 0.0:
			_burn_out(prop)
			continue
		prop.spread_left -= step
		if prop.spread_left <= 0.0:
			prop.spread_left = SPREAD_EVERY
			_spread(prop)


## Ausgebrannt. Mit Restsubstanz (Baum) bleibt ein verkohltes Gerippe stehen, das man noch umschießen kann;
## alles andere fällt zusammen. Die Flamme des Zusammengefallenen bleibt an seinen Trümmern stehen, bis
## Fx.fire sie selbst löscht – so raucht die Stelle nach, statt schlagartig sauber zu sein.
func _burn_out(prop: Prop) -> void:
	_burn_stop(prop)
	if net_puppet and not prop.spec.has("rest"):
		return   # Multiplayer Stufe 3 (2026-11-18): das Zusammenfallen kommt als PROP_DESTROY des Hosts
	if prop.spec.has("rest"):
		prop.health = minf(prop.health, float(prop.spec["rest"]))
		_fire_out(prop, 1.5)
		return
	_destroy(prop, Vector3.UP, false)


## Nachbarn anstecken. SPREAD_HEIGHT ist Pflicht: Das Raster kennt nur x/z, ohne den senkrechten Abstand
## zündet eine Kiste im Erdgeschoss die Möbel im ersten Stock.
## Die Rasterzellen werden hier DIREKT durchgegangen, nicht über _nearby: Das entdoppelt mit result.has()
## linear, und in einer möblierten Etage stehen hunderte Stücke in derselben 8-m-Zelle (floor_life meldet alle
## Etagen eines Hauses gleichzeitig an) – das Entdoppeln wäre quadratisch. Ein Objekt, das in zwei Zellen
## liegt, wird dafür zweimal geprüft; das kostet zwei Vergleiche statt hunderter.
func _spread(prop: Prop) -> void:
	if net_puppet:
		return   # Multiplayer Stufe 3 (2026-11-18): Ansteckung würfelt nur der Host (PROP_IGNITE)
	var reach := SPREAD_REACH + prop.radius
	var at := prop.position
	for cx in range(floori((at.x - reach) / CELL), floori((at.x + reach) / CELL) + 1):
		for cz in range(floori((at.z - reach) / CELL), floori((at.z + reach) / CELL) + 1):
			for other: Prop in _grid.get(Vector2i(cx, cz), []):
				# Reihenfolge nach Kosten: Die allermeisten Objekte sind gar nicht brennbar.
				if other.burning or not other.flammable or other == prop:
					continue
				if absf(other.position.y - at.y) >= SPREAD_HEIGHT:
					continue
				if Vector2(other.position.x - at.x, other.position.z - at.z).length() > reach + other.radius:
					continue
				if randf() < SPREAD_CHANCE and _alive(other):
					ignite(other)


## Buchführung: aus der Brandliste und aus dem Deckel. Die Flamme bleibt stehen – ob sie erlischt, entscheidet
## der Weg, der hier hereinkommt (ein zerbrochenes Objekt löscht sie, ein zusammengefallenes lässt sie glimmen).
func _burn_stop(prop: Prop) -> void:
	var at := _burning.find(prop)
	if at < 0:
		return
	_burning.remove_at(at)
	if prop.kind == "furniture":
		_furniture_fires = maxi(0, _furniture_fires - 1)
	else:
		_fires = maxi(0, _fires - 1)
	prop.burn_left = 0.0


## Die Flamme dieses Objekts löschen, falls es noch eine hat.
func _fire_out(prop: Prop, fade := 1.0) -> void:
	if prop.fire == null:
		return
	if is_instance_valid(prop.fire):
		Fx.extinguish(prop.fire, fade)
	prop.fire = null


## Der brennende Teil einer Laubsorte (KINDS["crown"]) oder null.
func _crown_of(prop: Prop) -> MeshInstance3D:
	var crown_class := String(prop.spec.get("crown", ""))
	if crown_class == "" or prop.node == null or not is_instance_valid(prop.node):
		return null
	return _find_mesh(prop.node, crown_class)


## Was beim Brand verkohlt. Bei einer Laubsorte NUR Krone und Stamm – der Betonkübel und seine Leuchtkante
## sollen nicht schwarz werden. Sonst alle Meshes des Knotens.
## MultiMesh-Sorten bekommen eine LEERE Liste: material_override wirkt auf das ganze Feld, ein Verkohlen
## färbte alle 420 Kisten der Stadt gleichzeitig schwarz (use_colors ist im Bauer nicht gesetzt).
func _burn_meshes(prop: Prop) -> Array:
	if prop.node == null or not is_instance_valid(prop.node):
		return []
	var crown := _crown_of(prop)
	if crown != null:
		return [crown, _find_mesh(prop.node, "CylinderMesh")]
	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(prop.node, meshes, prop.fire)   # die Flammen selbst bleiben Flammen
	return meshes


## Etwas später erledigen, aber nur solange das Objekt noch da ist: Der Tween hängt am Knoten und stirbt mit
## ihm (bei MultiMesh-Instanzen bleibt nur der Props-Knoten als Träger).
func _after(prop: Prop, seconds: float, work: Callable) -> void:
	var host: Node = self
	if prop.node != null and is_instance_valid(prop.node):
		host = prop.node
	var tween := host.create_tween()
	tween.tween_interval(seconds)
	tween.tween_callback(work)


# ==============================================================================
#  TREFFER UND ZERSTÖRUNG
# ==============================================================================

## Splitterfarbe eines Objekts, EINMAL gemerkt. Früher griff der Kisten-Zweig ungeprüft auf
## prop.clutter.material_override zu – für jede knotenbasierte Sorte ein Nullzugriff beim ersten Treffer.
## Gemerkt wird, weil _hit_effect im Minigun-Takt läuft (HIT_EFFECT_MS 90 ms je Objekt) und
## _furniture_material alle Kinder samt mesh.get_aabb() durchgeht – bei einem Wahrzeichen mit über hundert
## Kindern ist das je Treffer messbar.
func _skin(prop: Prop) -> Material:
	if prop.burning and _charred != null:
		return _charred   # was brennt, splittert verkohlt
	if prop.skin != null:
		return prop.skin
	var mat: Material = null
	if prop.clutter != null and is_instance_valid(prop.clutter):
		mat = prop.clutter.material_override    # ein Feld, ein Material – für alle Instanzen dasselbe
	elif prop.node != null and is_instance_valid(prop.node) and prop.node.has_meta("swo"):
		# Original-Objekt: Es hat kein material_override (die Shader-Materialien sitzen geteilt am Mesh), das größte
		# Mesh lieferte Schwarz. Die Katalogfarbe ist die Farbe, die man auf dem Bildschirm sieht.
		mat = skin_for(_swo_colour(prop.node))
	elif prop.spec.has("crown"):
		mat = _leaf_material(prop)              # Laub, nicht der Betonkübel
	else:
		mat = _furniture_material(prop)         # das größte Mesh des Knotens
	if mat == null:
		mat = _dark
	prop.skin = mat
	return mat


## Katalogfarbe eines Original-Objekts (Meta "swo", Schlüssel "colour"); grau, wenn sie fehlt.
static func _swo_colour(node: Node) -> Color:
	var spec: Variant = node.get_meta("swo")
	if spec is Dictionary and (spec as Dictionary).has("colour"):
		var c: Variant = (spec as Dictionary)["colour"]
		if c is Color:
			return c
		if c is Array and (c as Array).size() >= 3:
			var rgb := Vector3(float(c[0]), float(c[1]), float(c[2]))
			if rgb.x > 1.0 or rgb.y > 1.0 or rgb.z > 1.0:
				rgb /= 255.0   # Katalogwerte 0..255
			return Color(rgb.x, rgb.y, rgb.z)
	return Color(0.35, 0.35, 0.38)


## effect = false (Kugeltreffer): nur die Späne, alles andere zeigt impacts.gd.
func _hit_effect(prop: Prop, point: Vector3, effect := true) -> void:
	if prop.ghost and prop.node != null and is_instance_valid(prop.node):
		HoloDancer.flicker(prop.node)   # Hologramm: kurzes Störbild bei jedem Treffer, auch bei Kugeln (effect = false)
	var hit_kind := String(prop.spec.get("hit", "sparks"))
	if not effect and hit_kind != "splinter":
		return
	if net_bus != null:
		var net_id := _net_prop_id(prop)   # Multiplayer Stufe 3 (2026-11-18): PROP_HIT, nur wenn hier ein Effekt kommt
		if net_id != 0:
			net_bus.call("prop_hit", net_id, point)
	match hit_kind:
		"splinter":
			var bits: Vector4 = prop.spec.get("hit_bits", Vector4(3, 0.1, 3.0, 0.0))
			_burst_pieces(point, int(bits.x), _skin(prop), bits.y, bits.z, _debris_floor(prop) + bits.w)
		"glass":
			Fx.sparks(self, point, Color(0.5, 0.9, 1.0), 10, 5.0)
		"dust":
			# Beton und Stein: kein Funkenflug, nur ein paar dunkle Krümel
			_burst_pieces(point, 3, _dark, 0.08, 2.0, prop.position.y)
		_:
			Fx.sparks(self, point, Color(1.0, 0.8, 0.45), 6, 4.0)


func _destroy(prop: Prop, dir: Vector3, explosive: bool) -> void:
	if prop.destroyed:
		return
	prop.destroyed = true
	if net_bus != null:
		_net_destroyed(prop, dir, 1 if explosive else 0)   # Multiplayer Stufe 3 (2026-11-18): PROP_DESTROY
	_burn_stop(prop)   # aus Liste und Deckel; ob die Flamme bleibt, entscheidet der Sorten-Zweig
	if prop.collision != null and is_instance_valid(prop.collision):
		prop.collision.set_deferred("disabled", true)
	var center := _center(prop)
	# VOR dem Verstecken messen (_hide_clutter nimmt den Körper mit): Zerbricht loser Müll in der Luft, fallen
	# Splitter und Glut auf den Boden darunter, statt in Flughöhe zu hängen
	var floor_y := _debris_floor(prop)
	if floor_y < prop.position.y - 0.3 and prop.fire != null and is_instance_valid(prop.fire):
		prop.fire.global_position.y -= prop.position.y - floor_y
	match prop.kind:
		"crate":
			_hide_clutter(prop)
			_burst_pieces(center, 8, _skin(prop), 0.22, 6.0 if explosive else 3.5, floor_y)
			Fx.wall_impact(self, center, Vector3.UP, 0.35)
		"bag":
			_hide_clutter(prop)
			_burst_pieces(center, 7, _skin(prop), 0.16, 5.0 if explosive else 3.0, floor_y)
		"bin", "bollard":
			_fling_clutter(prop, dir, explosive)
			Fx.sparks(self, center, Color(1.0, 0.8, 0.45), 12, 5.0)
			_play("ricochet", center, -4.0, 0.8)
		"lamp":
			_topple(prop.node, dir, randf_range(68.0, 86.0), 0.9)
			_power_down(prop.node)
			for part in prop.node.get_children():
				if part is MeshInstance3D and MeshLod.source(part.mesh) is SphereMesh:   # LOD-Kopie (mesh_lod.gd) zählt mit
					part.material_override = _dark
			Fx.sparks(self, prop.position + Vector3.UP * 4.0, Color(1.0, 0.8, 0.4), 16, 6.0)
			_play("lampost_blown", prop.position, -6.0)
		"tree":
			_fell_tree(prop, dir)
		"ad_column":
			_break_ad_column(prop, dir, explosive)
		"vending":
			_tip_vending(prop, dir)
		"holo":
			_break_holo(prop)
		"holo_dancer":
			_break_dancer(prop, dir, explosive)
		"sky_ad":
			_break_sky_ad(prop)
		"furniture":
			_smash_furniture(prop, dir, explosive)
		"power_box", "power_grid":
			_break_power(prop)
		_:
			# DEFAULT: Ohne ihn bliebe jede neue Sorte sichtbar stehen und gälte trotzdem als zerstört –
			# der sichtbarste mögliche Fehler.
			_smash_generic(prop, dir, explosive)
	# Loser Müll: Jeder Zweig oben versteckt die Instanz und nimmt damit den Körper mit. Kehrt einer vorzeitig
	# zurück (Feld weg), bliebe ein Körper mit abgeschalteter Form übrig, der für immer durch die Welt fällt.
	_drop_body(prop)
	_drop_stacked(prop)
	_tell_destroyed(prop, false)
	# Holo-Tänzerin: gemeldet in Brusthöhe statt in der Mitte – bei der 22-m-Figur der Holo-Plaza läge die 11 m über jedem
	# Treffer, und combat.culprit_for (6 m) fände den Schützen nicht (Fahndung, Strafgeld).
	if prop.ghost:
		center = prop.position + Vector3.UP * minf(prop.height * 0.5, 1.5)
	if not net_puppet:   # Multiplayer Stufe 3 (2026-11-18): Mitspieler meldet nichts
		prop_destroyed.emit(center, prop.kind)


## STROMNETZ (power_grid.gd): Hauskasten und Verteiler bleiben als Wrack stehen – Knoten, Kollision und Platz im Raster behalten
## sie, denn jeder kann sie reparieren (revive). Das kaputte Bild (aufgesprengte Tür, Ruß, Rauch, rote Diode) setzt power_grid.gd
## im on_destroyed-Rückruf (_tell_destroyed direkt danach); hier nur der Augenblick: Funkenregen, beim Verteiler ein kalter Blitz,
## Lichtbögen zum Boden, Blechsplitter und die kleine Explosion aus dem Katalog.
func _break_power(prop: Prop) -> void:
	var center := _center(prop)
	_fire_out(prop, 0.6)
	var metal := skin_for(Color(0.42, 0.44, 0.46))
	if prop.kind == "power_grid":
		Fx.flash(self, center, Color(0.6, 0.8, 1.0), 6.0, 9.0, 0.3)
		Fx.sparks(self, center + Vector3.UP * 0.4, Color(0.75, 0.88, 1.0), 30, 7.0)
		for k in 3:
			var foot := prop.position + Vector3(randf_range(-1.8, 1.8), 0.05, randf_range(-1.8, 1.8))
			Fx.lightning(self, center + Vector3.UP * randf_range(0.2, 0.7), foot, Color(0.55, 0.75, 1.0), 0.35, 2)
		Fx.scorch(self, prop.position, 1.4)
		_burst_pieces(center, 6, metal, 0.12, 5.0, prop.position.y)
		_blow_up(prop, center)
	else:
		Fx.sparks(self, center, Color(1.0, 0.85, 0.5), 18, 5.0)
		Fx.flash(self, center, Color(0.6, 0.8, 1.0), 2.5, 4.0, 0.15)
		# Der Hauskasten hängt 0,9 m über dem Boden an der Wand: Die Splitter fallen auf den Gehweg darunter (Meta "power_ground")
		var ground := prop.position.y
		if prop.node != null and is_instance_valid(prop.node) and prop.node.has_meta("power_ground"):
			ground = float(prop.node.get_meta("power_ground"))
		_burst_pieces(center, 3, metal, 0.08, 3.0, ground)
	_play_smash(prop, center)


## STROMNETZ: Ein zerstörter Kasten ist repariert (power_grid.gd) – er zählt wieder als heil: Lebenspunkte wie im Katalog,
## Explosion wieder scharf, unter einem Einsturz begraben wieder sichtbar. Der Rückruf (on_destroyed) gehört dem Aufrufer.
func revive(prop: Prop) -> void:
	if prop == null or prop.removed:
		return
	if prop.node != null and not is_instance_valid(prop.node):
		return
	prop.destroyed = false
	prop.exploded = false
	prop.toppled = false
	prop.burning = false
	prop.health = float(prop.spec.get("health", prop.health))
	if prop.node != null and not prop.node.visible:
		prop.node.visible = true


## Prop.on_destroyed rufen (HQ-Radar), genau einmal: Die Callable wird danach geleert.
func _tell_destroyed(prop: Prop, buried: bool) -> void:
	if net_puppet or not prop.on_destroyed.is_valid():   # net_puppet: Multiplayer Stufe 3 (HQ-Radar/Strom = 3b)
		return
	var hook := prop.on_destroyed
	prop.on_destroyed = Callable()
	hook.call(buried)


## Zerstörbild aller Sorten, die keinen eigenen Zweig haben: gesteuert über KINDS["smash"]. Immer gleich ist,
## was man sonst vergisst – Flamme aus, Licht aus, Weg frei, Splitter im eigenen Material, ein Ton mit Bremse.
func _smash_generic(prop: Prop, dir: Vector3, explosive: bool) -> void:
	var center := _center(prop)
	var material := _skin(prop)
	var flame := prop.fire   # vor dem Löschen merken: Der Brand darf nicht mit abgedunkelt werden
	_fire_out(prop, 0.6)     # sonst brennt die leere Stelle weiter
	if prop.node != null and is_instance_valid(prop.node):
		_power_down(prop.node)
		_dim_emissive(prop.node, flame)
	_free_way(prop)
	match String(prop.spec.get("smash", "vanish")):
		"topple":
			# Hohes und Dünnes knickt um und bleibt liegen (Mast, Säule, Pylon, Riegel).
			if prop.node != null and is_instance_valid(prop.node):
				_topple(prop.node, _topple_dir(prop, dir), randf_range(70.0, 88.0), 0.9)
			else:
				# EINE FELD-INSTANZ KANN NICHT KIPPEN: Ein MultiMesh hat keinen Knoten, den man drehen
				# könnte, und _topple(null) tat schlicht nichts – die Park-Steinlaterne stand nach dem
				# Zerstören unversehrt weiter da (gemessen im Fenster: Skalierung 1,73 unverändert).
				# Also derselbe Weg wie bei Tonne und Poller: als eigenes Teil wegkippen.
				_fling_clutter(prop, dir, explosive)
			_burst_pieces(center, 6, material, 0.16, 6.0 if explosive else 3.0, prop.position.y)
		"fling":
			_fling(prop, dir, explosive)
		"shatter":
			# Glas und Neon zerspringen funkensprühend und sind dann weg.
			_vanish(prop)
			_burst_pieces(center, 14, _shard_material, 0.1, 6.0 if explosive else 4.0, prop.position.y)
			Fx.sparks(self, center, Color(0.5, 0.9, 1.0), 24, 6.0)
			Fx.flash(self, center, Color(0.5, 0.9, 1.0), 5.0, 6.0, 0.25)
		"glitch":
			if prop.node != null and is_instance_valid(prop.node):
				_glitch_out([prop.node])
		_:
			# "vanish": Es zerfällt in Späne seines eigenen Materials.
			_vanish(prop)
			_burst_pieces(center, 8, material, 0.2, 6.0 if explosive else 3.5, prop.position.y)
			Fx.wall_impact(self, center, Vector3.UP, 0.35)
	_play_smash(prop, center)
	_blow_up(prop, center)


## Kipprichtung. ORIGINAL-OBJEKTE (Zaun, Mauerstück, Pfosten) kippen quer zu ihrer Längsachse: Ein 8 m langer Zaun,
## der längs umfiele, schwenkte mit seiner halben Länge durch den Boden. Die dünne Achse ist lokal Z, wenn das Objekt
## breiter (x) als tief (z) ist, sonst lokal X; die Trefferrichtung gibt nur das Vorzeichen vor. Alle anderen Sorten
## kippen wie bisher von der Trefferrichtung weg.
func _topple_dir(prop: Prop, dir: Vector3) -> Vector3:
	if not prop.kind.begins_with("swo_") or prop.node == null or not is_instance_valid(prop.node) \
			or not prop.node.has_meta("swo"):
		return dir
	var size := Vector3.ONE
	var spec: Variant = prop.node.get_meta("swo")
	if spec is Dictionary and (spec as Dictionary).get("size") is Vector3:
		size = (spec as Dictionary)["size"]
	var basis := prop.node.global_basis.orthonormalized()
	var axis := basis.z if size.x >= size.z else basis.x
	axis.y = 0.0
	if axis.length_squared() < 0.0001:
		return dir
	axis = axis.normalized()
	var side := Vector3(dir.x, 0.0, dir.z).dot(axis)
	if absf(side) < 0.0001:
		side = 1.0 if randf() < 0.5 else -1.0
	return axis * signf(side)


## Explodierende Sorte (Tank, Treibstofftank, Generator, Trafo): Die Explosion kommt über destruction, damit
## sie auch Gebäude, Figuren und Autos erwischt – und einen Wimpernschlag später, damit eine Kette im Werkhof
## gestaffelt läuft statt in einem Frame. Gegen die Endlosschleife: Das Objekt ist hier längst destroyed, und
## exploded lässt es das genau EINMAL tun.
func _blow_up(prop: Prop, center: Vector3) -> void:
	if net_puppet or prop.exploded or not prop.spec.has("explodes"):   # net_puppet: Multiplayer Stufe 3 – Druckwelle nur beim Host
		return
	prop.exploded = true
	var blast: Vector2 = prop.spec["explodes"]
	var boom = destruction
	if boom == null:
		return
	var tween := create_tween()
	tween.tween_interval(EXPLODE_DELAY)
	tween.tween_callback(func() -> void:
		if is_instance_valid(boom):
			boom.explosion(center, blast.x, blast.y))


## GESTAPELTES MITNEHMEN. Der obere Container eines Stapels sitzt quer versetzt AUF den unteren; wer den
## unteren wegschießt, ließe ihn in der Luft stehen – genau das Bild, das man sofort als Fehler liest.
## block_builder hinterlegt dafür am oberen Körper die Meta "stacked_on" mit dem Körper, auf dem er sitzt.
## Gesucht wird nur ein Rasterfeld weit, und der Sturz kommt einen Wimpernschlag später, damit er als FOLGE
## lesbar ist und nicht als zweiter Treffer. Stapel über mehrere Lagen lösen sich dadurch von selbst von
## unten nach oben auf: Jedes Zerstören ruft das hier erneut.
func _drop_stacked(prop: Prop) -> void:
	if net_puppet or prop.node == null or not is_instance_valid(prop.node):   # net_puppet: der obere kommt als PROP_DESTROY
		return
	var base: Node3D = prop.node
	for other: Prop in _nearby(prop.position, STACK_REACH):
		if other == prop or other.destroyed or other.node == null or not is_instance_valid(other.node):
			continue
		if not other.node.has_meta("stacked_on") or other.node.get_meta("stacked_on") != base:
			continue
		var victim: Prop = other
		var tween := create_tween()
		tween.tween_interval(STACK_DELAY)
		tween.tween_callback(func() -> void:
			if _alive(victim):
				_destroy(victim, Vector3.UP, false))


## Leuchtende Flächen eines zerstörten Objekts ausmachen. Leuchtringe, Warnbaken und Neonbänder hängen als
## eigene Meshes am Körper und blieben sonst hell, während das Objekt umgekippt danebenliegt. _power_down
## nimmt nur echte Lichter – das hier ist die Emission im Material.
func _dim_emissive(node: Node3D, skip: Node = null) -> void:
	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(node, meshes, skip)
	for mesh in meshes:
		if mesh.has_meta("swo_classes"):
			# Original-Objekt: Die Shader-Materialien gehören allen Objekten gemeinsam und werden nie angefasst. Ruß,
			# erlöschendes Leuchten und gesprungene Bildschirme kommen über den Instanz-Parameter
			# (swars_object.gdshaderinc, swo_damage) – 0,7 heißt: zerstört, aber nicht verkohlt wie eine Ruine.
			mesh.set_instance_shader_parameter("swo_damage", 0.7)
			continue
		var mat := mesh.material_override
		if mat is StandardMaterial3D and (mat as StandardMaterial3D).emission_enabled:
			mesh.material_override = _dark


## Sichtbar verschwinden – die MultiMesh-Instanz wird auf null skaliert, ein eigener Knoten unsichtbar.
func _vanish(prop: Prop) -> void:
	if prop.clutter != null:
		_hide_clutter(prop)
	elif prop.node != null and is_instance_valid(prop.node):
		prop.node.visible = false


## Wegschleudern: Eine MultiMesh-Instanz wird zu einem echten Einzelteil (siehe _fling_clutter), ein eigener
## Knoten fliegt selbst davon – seine Kollision ist da schon freigegeben, er ist nur noch Bild.
func _fling(prop: Prop, dir: Vector3, explosive: bool) -> void:
	if prop.clutter != null:
		_fling_clutter(prop, dir, explosive)
		return
	if prop.node == null or not is_instance_valid(prop.node):
		return
	var speed := randf_range(7.0, 13.0) if explosive else randf_range(2.5, 4.5)
	_add_piece(prop.node, dir * speed + Vector3.UP * (randf_range(5.0, 9.0) if explosive else randf_range(1.5, 3.0)),
		Vector3(randf_range(-8, 8), randf_range(-3, 3), randf_range(-8, 8)), prop.position.y + 0.25, true)
	if explosive:
		_report_flight(prop.node, prop)


## ZERSTÖRTE OBJEKTE UND WEGE: Bei knotenbasierten Sorten sitzt die Kollision im Körper selbst und bliebe als
## unsichtbare Wand stehen. Wir geben sie frei (Ebene 0) und schalten ein Ausweichhindernis ab – Schüsse und
## Figuren gehen durch das Wrack. Die Gehwegregion wird BEWUSST nicht neu gebacken: Das kostet einen Ruckler
## mitten im Gefecht. Das gebackene Loch bleibt also als unsichtbarer toter Fleck im Wegenetz stehen, um den
## Figuren weiter herumlaufen – hässlich im Plan, unsichtbar im Bild, und das ist der bessere Handel.
func _free_way(prop: Prop) -> void:
	var node := prop.node
	if node == null or not is_instance_valid(node):
		return
	_wake_loose_near(prop.position + Vector3.UP * prop.height * 0.5, prop.radius + 1.0)   # was darauf/daran lag, fällt
	if node is CollisionObject3D:
		(node as CollisionObject3D).collision_layer = 0
		(node as CollisionObject3D).collision_mask = 0
	for child in node.get_children():
		if child is CollisionObject3D:
			(child as CollisionObject3D).collision_layer = 0
			(child as CollisionObject3D).collision_mask = 0
		elif child is NavigationObstacle3D:
			var obstacle := child as NavigationObstacle3D
			obstacle.avoidance_enabled = false
			# Wirkt erst beim nächsten Backen – das wir hier absichtlich NICHT auslösen (siehe oben).
			obstacle.affect_navigation_mesh = false


## Zerstörungston nach Rezept, mit der stadtweiten Bremse (siehe _play). Sorten ohne "sound" bleiben stumm –
## die Kiste zersplittert seit jeher lautlos, nur ihr Einschlag klingt.
func _play_smash(prop: Prop, pos: Vector3) -> void:
	var sound := String(prop.spec.get("sound", ""))
	if sound == "":
		return
	_play(sound, pos, float(prop.spec.get("db", 0.0)), float(prop.spec.get("pitch", 1.0)))


## Eine Instanz des Feldes unsichtbar machen. Die Prüfung ist Pflicht: Seit es knotenbasierte Sorten gibt,
## kommt hier auch etwas ohne Feld an, und ein freigegebenes Feld (Etage weg) hinterlässt einen toten Zeiger.
func _hide_clutter(prop: Prop) -> void:
	# Loser Müll: Alle Wege, auf denen eine Instanz verschwindet (zerstört, weggeschleudert, losgerissen,
	# begraben), kommen hier vorbei – also stirbt der Körper hier. Sonst bliebe er als unsichtbares Hindernis
	# liegen, oder er fiele ohne Form für immer durch die Welt (_destroy schaltet seine Form ab).
	_drop_body(prop)
	if prop.clutter == null or not is_instance_valid(prop.clutter) or prop.clutter.multimesh == null:
		return
	var multimesh := prop.clutter.multimesh
	if prop.index < 0 or prop.index >= multimesh.instance_count:
		return
	var xform := multimesh.get_instance_transform(prop.index)
	multimesh.set_instance_transform(prop.index, Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), xform.origin))


## Tonne oder Poller wird als eigenes Teil weggeschleudert und bleibt liegen.
func _fling_clutter(prop: Prop, dir: Vector3, explosive: bool) -> void:
	if prop.clutter == null or not is_instance_valid(prop.clutter) or prop.clutter.multimesh == null:
		return
	var multimesh := prop.clutter.multimesh
	if prop.index < 0 or prop.index >= multimesh.instance_count:
		return
	var xform := _instance_xform(prop)
	# Loser Müll nimmt seinen Schwung mit: Eine rollende Tonne, die zerschossen wird, fliegt nicht rückwärts los
	var carry := prop.body.linear_velocity if prop.body != null and is_instance_valid(prop.body) else Vector3.ZERO
	var floor_y := _debris_floor(prop)   # vor dem Verstecken: danach ist der Körper weg
	_hide_clutter(prop)
	var piece := MeshInstance3D.new()
	piece.mesh = multimesh.mesh
	# Nur ein echtes Feld-Material übernehmen (siehe _loosen): sonst fiele eine Feld-Sorte mit Flächen-Materialien
	# (Turm-Poller) auf Schwarz zurück
	if prop.burning or prop.clutter.material_override != null:
		piece.material_override = _skin(prop)
	add_child(piece)
	piece.global_transform = xform
	var speed := randf_range(7.0, 13.0) if explosive else randf_range(2.5, 4.5)
	_add_piece(piece, carry + dir * speed + Vector3.UP * (randf_range(5.0, 9.0) if explosive else randf_range(1.5, 3.0)),
		Vector3(randf_range(-8, 8), randf_range(-3, 3), randf_range(-8, 8)), floor_y + 0.25, true)
	if explosive:
		_report_flight(piece, prop)


## Ein zerstörtes Objekt fliegt mit der Explosion davon (_fling): Wer es verfolgen will (flight_hook), bekommt die Trümmerdaten
## und ein Gewicht nach der Haltbarkeit der Sorte (Sack 8 ... Tonne 35 – gedeckelt). Splitter (_burst_pieces) melden sich nicht:
## Sie sind zu klein, um jemanden zu verletzen.
func _report_flight(node: Node3D, prop: Prop) -> void:
	if not flight_hook.is_valid() or _pieces.is_empty():
		return
	var mass := clampf(float(prop.spec.get("health", 20.0)), 6.0, 40.0)
	flight_hook.call("piece", node, {"piece": _pieces.back(), "mass": mass})


## Splitter: kleine Quader in material, fliegen von pos weg und bleiben liegen.
func _burst_pieces(pos: Vector3, count: int, material: Material, size: float, speed: float, ground: float) -> void:
	for i in count:
		var piece := MeshInstance3D.new()
		piece.mesh = _piece_mesh
		piece.material_override = material
		piece.scale = Vector3(randf_range(0.5, 1.4), randf_range(0.3, 0.8), randf_range(0.5, 1.4)) * size
		piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(piece)
		piece.global_position = pos
		var out := Vector3(randf_range(-1, 1), 0.0, randf_range(-1, 1)).normalized()
		_add_piece(piece, out * speed * randf_range(0.4, 1.0) + Vector3.UP * speed * randf_range(0.4, 1.0),
			Vector3(randf_range(-10, 10), randf_range(-10, 10), randf_range(-10, 10)), ground + size * 0.3, false)


## Fleischbrocken (gore.gd, Zerfetzen): laufen über _pieces wie Splitter – MAX_PIECES deckelt sie, und der
## Müllwagen (clear_pieces_around) räumt sie mit den Trümmern weg. Kein eigenes Register, kein eigener Frame-Hook.
func burst_gore(pos: Vector3, count: int, ground: float) -> void:
	_burst_pieces(pos, count, _gore_material(), 0.11, 8.0, ground)


func _gore_material() -> StandardMaterial3D:
	if _gore_mat == null:
		_gore_mat = StandardMaterial3D.new()
		_gore_mat.albedo_color = Color(0.40, 0.03, 0.03)
		_gore_mat.roughness = 0.55
	return _gore_mat


## Trümmer in diesem Umkreis abholen (garbage_truck.gd). Gibt zurück, wie viele es waren.
func clear_pieces_around(center: Vector3, radius: float, band := INF) -> int:
	var count := 0
	for piece: Dictionary in _pieces.duplicate():
		var raw: Variant = piece["node"]   # erst prüfen, dann typisiert zuweisen (siehe _process)
		if not is_instance_valid(raw):
			_pieces.erase(piece)
			continue
		var node: Node3D = raw
		if band < INF and _band_gap(node.global_position, center) > band:
			continue
		if Vector2(node.global_position.x - center.x, node.global_position.z - center.z).length() > radius:
			continue
		_pieces.erase(piece)
		node.queue_free()
		count += 1
	return count


# ==============================================================================
#  SCHWARZES LOCH (Graviton Gun, combat/black_holes.gd)
# ==============================================================================

## Was das Schwarze Loch losreißt und um sich kreisen lässt: alles Leichte, das frei steht – Müll, Kisten,
## Tonnen, Poller, Fässer, Bänke, Lampions, Automaten.
const LOOSE_KINDS := ["crate", "bin", "bag", "bollard", "barrel", "bollard_post", "bench", "park_bench",
	"crate_big", "lantern", "roof_dish", "vending"]
## ... davon kreist dieses weiter draußen und träger
const HEAVY_LOOSE := ["vending", "bench", "park_bench", "crate_big"]
## Hohes und Festes knickt zum Loch hin um (pull_over), statt loszufliegen.
const BEND_KINDS := ["lamp", "tree", "mast_lamp", "park_lamp", "gate_post", "banner_mast", "brazier", "barrier",
	"swo_fence", "swo_barrier", "swo_post", "swo_lamp"]
## "Saug mehr" (Wunsch 2026-09-25): Nah am Loch wird auch Hohes und Festes HERAUSGERISSEN und kreist mit (tear_loose
## mit rip_radius) – Laternen, Masten, Bäume, Säulen, Absperrungen. Alles davon kreist weit und träge ("heavy").
const RIP_KINDS := ["lamp", "tree", "mast_lamp", "park_lamp", "gate_post", "banner_mast", "brazier", "barrier",
	"ad_column", "holo", "stele", "holo_column", "roof_unit", "roof_tank",
	"swo_fence", "swo_barrier", "swo_post", "swo_lamp", "swo_box", "swo_marker"]


## Liegende und fliegende Trümmer im Umkreis aus der eigenen Physik nehmen. Die Knoten gehören danach dem
## Aufrufer, bis er sie mit throw_piece zurückgibt – mit ihrer Landepose "lie" (Splitter liegen flach auf, geworfene
## Objekte auf der Seite). Nur im Höhenband y_min..y_max, und zwar HIER: Was einmal aus _pieces genommen ist, hinge
## ausgesondert für immer in der Luft. Höchstens max_count. Liefert [{"node", "lie"}].
func take_pieces(center: Vector3, radius: float, max_count: int, y_min := -INF, y_max := INF) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for i in range(_pieces.size() - 1, -1, -1):
		if result.size() >= max_count:
			break
		var node: Node3D = _pieces[i]["node"]
		if not is_instance_valid(node):
			continue
		var at := node.global_position
		if at.y < y_min or at.y > y_max or at.distance_to(center) > radius:
			continue
		var lie: bool = _pieces[i]["lie"]
		_pieces.remove_at(i)
		result.append({"node": node, "lie": lie})
	return result


## Frei stehenden leichten Kram im Umkreis losreißen: Das Objekt gilt als zerstört (prop_destroyed, Kollision und
## Ausweichhindernis weg), sein Bild wird ein freier Knoten – bei Feld-Sorten eine Kopie der Instanz, sonst der
## Knoten selbst. Die Knoten gehören danach dem Aufrufer, zurück in die Trümmerphysik über throw_piece.
## y_min/y_max: nur Objekte mit dem Fußpunkt in diesem Höhenband (nicht das Dach über dem Loch).
## rip_radius: so nah (waagerecht) wird auch Hohes und Festes herausgerissen (RIP_KINDS).
## Liefert [{"node", "center", "heavy"}].
## Die Körper des losen Mülls im Umkreis (waagerecht radius, Fußpunkt im Höhenband): Das Schwarze Loch fängt sie
## wie liegende Waffen als Physikkörper ein – sie kreisen, prallen aneinander und fliegen beim Zerfall echt davon,
## statt zu Trümmern zu werden, die niemand mehr schieben kann. Was davon wirklich gefangen wird, meldet black_holes
## über claim_loose zurück.
func loose_bodies(center: Vector3, radius: float, y_min: float, y_max: float) -> Array[RigidBody3D]:
	var result: Array[RigidBody3D] = []
	for cx in range(floori((center.x - radius) / CELL), floori((center.x + radius) / CELL) + 1):
		for cz in range(floori((center.z - radius) / CELL), floori((center.z + radius) / CELL) + 1):
			for prop: Prop in _grid.get(Vector2i(cx, cz), []):
				if prop.body == null or prop.destroyed or prop.hidden or not is_instance_valid(prop.body) \
						or result.has(prop.body):
					continue
				if prop.position.y < y_min or prop.position.y > y_max:
					continue
				if Vector2(prop.position.x - center.x, prop.position.z - center.z).length() > radius:
					continue
				result.append(prop.body)
	return result


## Ein Körper aus loose_bodies ist gefangen: ab jetzt folgt ihm das Bild. black_holes setzt nur sleeping = false, und
## darauf meldet Godot kein sleeping_state_changed (der Knoten kennt den neuen Zustand ja schon) – das Bild bliebe
## sonst am alten Platz stehen, während der Körper kreist. Fremde Körper (Waffen, Dosen) werden ignoriert.
func claim_loose(body: Node) -> void:
	var prop: Prop = _by_body.get(body)
	if prop != null and not prop.destroyed:
		_wake_loose(prop)


## Das Schwarze Loch wirft seinen Fang beim Zerfall aus und zündet IM SELBEN BILD seine Explosion. Diese Körper
## überleben sie: Sie fliegen davon (die Druckwelle _blast_loose schiebt sie weiter), statt als Splitter zu enden.
## Ohne das zerbrach jeder gefangene Sack und jede Kiste – sie kreisten zuletzt eng um den Kern (Schaden fällt dort
## nie unter 44, mehr als jedes Stück aushält), und die Splitterflut räumte über MAX_PIECES alle alten Trümmer ab.
func spare_loose(bodies: Array) -> void:
	var frame := Engine.get_process_frames()
	for body in bodies:
		var prop: Prop = _by_body.get(body)
		if prop != null:
			prop.spare_frame = frame


func tear_loose(center: Vector3, radius: float, y_min: float, y_max: float, max_count: int,
		rip_radius := 0.0) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for prop: Prop in _nearby(center, radius):
		if result.size() >= max_count:
			break
		if not _alive(prop) or prop.aerial or prop.fixture:
			continue
		if prop.body != null:
			continue   # loser Müll kreist als echter Körper mit (loose_bodies), statt Trümmer zu werden
		var rip := RIP_KINDS.has(prop.kind)
		if not rip and not LOOSE_KINDS.has(prop.kind):
			continue
		if prop.position.y < y_min or prop.position.y > y_max:
			continue
		var mid := _center(prop)
		if rip:
			if Vector2(prop.position.x - center.x, prop.position.z - center.z).length() > rip_radius:
				continue
		elif mid.distance_to(center) > radius:
			continue
		var node := _loosen(prop)
		if node != null:
			result.append({"node": node, "center": mid, "heavy": rip or HEAVY_LOOSE.has(prop.kind), "height": prop.height})
	return result


func _loosen(prop: Prop) -> Node3D:
	var node: Node3D = null
	if prop.clutter != null:
		if not is_instance_valid(prop.clutter) or prop.clutter.multimesh == null:
			return null
		var multimesh := prop.clutter.multimesh
		if prop.index < 0 or prop.index >= multimesh.instance_count:
			return null
		var xform := _instance_xform(prop)
		var piece := MeshInstance3D.new()
		piece.mesh = multimesh.mesh
		# Nur ein echtes Feld-Material übernehmen: Viele Felder tragen ihre Materialien an den Mesh-Flächen (Parkbank:
		# Holz und Leuchtkante, Turm-Poller), _skin fiele dort auf Schwarz zurück
		if prop.burning or prop.clutter.material_override != null:
			piece.material_override = _skin(prop)
		add_child(piece)
		piece.global_transform = xform
		_hide_clutter(prop)
		node = piece
	elif prop.node != null and is_instance_valid(prop.node):
		node = prop.node
	else:
		return null
	prop.destroyed = true
	_burn_stop(prop)
	_fire_out(prop, 0.6)
	if net_bus != null:
		_net_destroyed(prop, Vector3.ZERO, 2)   # Multiplayer Stufe 3b (2026-11-18): vom Schwarzen Loch losgerissen – beim Mitspieler still weg
	if prop.collision != null and is_instance_valid(prop.collision):
		prop.collision.set_deferred("disabled", true)
	if prop.node != null and is_instance_valid(prop.node):
		_power_down(prop.node)
		_free_way(prop)
	_drop_stacked(prop)
	prop_destroyed.emit(_center(prop), prop.kind)
	return node


## Hohes und Festes (Laternen, Bäume, Masten) nimmt Schaden mit der Richtung ZUR Mitte – es knickt zum Loch hin
## um. amount gilt an der Mitte, am Rand sind es 70 % weniger.
func pull_over(center: Vector3, radius: float, amount: float) -> void:
	for prop: Prop in _nearby(center, radius):
		if not _alive(prop) or prop.aerial or not (BEND_KINDS.has(prop.kind) or prop.ghost):   # Hologramm: der Sog zerreißt es
			continue
		var to := center - prop.position
		to.y = 0.0
		var d := to.length()
		if d > radius or absf(prop.position.y - center.y) > 8.0:
			continue
		damage(prop, amount * (1.0 - 0.7 * d / radius), _center(prop), to / d if d > 0.01 else Vector3.RIGHT)


## Ein Knoten kommt in die Trümmerphysik (zurück): fliegt mit velocity, dreht mit spin und landet. floor_y ist nur die
## Schätzung des Bodens – beim ersten Aufsetzen tastet _process nach dem echten (_reprobe: über eine Dachkante fällt
## es weiter). Wie hoch der Ursprung dann über dem Boden sitzt, kommt aus der Hülle in der Landepose (lie).
func throw_piece(node: Node3D, velocity: Vector3, spin: Vector3, floor_y: float, lie := true) -> void:
	if not is_instance_valid(node):
		return
	var lift := _rest_lift(node, lie)
	_add_piece(node, velocity, spin, floor_y + lift, lie)
	var piece: Dictionary = _pieces.back()
	piece["probe"] = true
	piece["lift"] = lift
	_follow_terrain(piece, node, floor_y, lift)


## Ein geworfenes Stück (throw_piece) setzt zum ersten Mal auf: Liegt dort wirklich Boden? Einmal senkrecht tasten.
## Liegt der echte Boden deutlich tiefer, fliegt es weiter (true); sonst gilt der echte Boden als Landehöhe.
func _reprobe(piece: Dictionary, node: Node3D) -> bool:
	piece["probe"] = false
	var at := node.global_position
	var query := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.5, at + Vector3.DOWN * 80.0,
		Config.LAYER_GROUND | Config.LAYER_BUILDINGS)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return false
	var want := float(hit["position"].y) + float(piece.get("lift", 0.2))
	var falls := want < float(piece["ground"]) - 0.3
	piece["ground"] = want
	return falls


## Wie hoch der Ursprung eines liegenden Stücks über dem Boden sitzt: aus der Hülle seiner Meshes in der Landepose
## (_process: lie = um 90 Grad um X gekippt, lokales +Z zeigt dann nach unten; sonst fast aufrecht). Mal eigener
## Skalierung. Ohne Meshes 0,2 m wie früher.
static func _rest_lift(node: Node3D, lie: bool) -> float:
	var box := [AABB(), false]
	_merge_bounds(node, Transform3D.IDENTITY, box)
	if not box[1]:
		return 0.2
	var bounds: AABB = box[0]
	var s := node.scale.abs()
	if lie:
		return clampf(bounds.end.z * s.z, 0.02, 3.0)
	return clampf(-bounds.position.y * s.y, 0.02, 3.0)


static func _merge_bounds(node: Node, xform: Transform3D, box: Array) -> void:
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null and (node as MeshInstance3D).visible:
		var a: AABB = (node as MeshInstance3D).mesh.get_aabb()
		for i in 8:
			var corner: Vector3 = xform * a.get_endpoint(i)
			if box[1]:
				box[0] = (box[0] as AABB).expand(corner)
			else:
				box[0] = AABB(corner, Vector3.ZERO)
				box[1] = true
	for child in node.get_children():
		if child is Node3D and not (child as Node3D).top_level:
			_merge_bounds(child, xform * (child as Node3D).transform, box)


func _add_piece(node: Node3D, velocity: Vector3, spin: Vector3, ground: float, lie: bool) -> void:
	# Seit auch ganze Objekte wegfliegen (_fling), kommt hier nicht mehr nur ein Mesh an: Ein StaticBody3D
	# kennt gi_mode nicht, der Zugriff wäre ein harter Laufzeitfehler.
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_pieces.append({"node": node, "velocity": velocity, "spin": spin, "ground": ground, "lie": lie,
		"flying": true, "life": PIECE_LIFETIME})
	_follow_terrain(_pieces.back(), node, ground, 0.0)
	if _pieces.size() > MAX_PIECES:
		var oldest: Dictionary = _pieces.pop_front()
		if is_instance_valid(oldest["node"]):
			oldest["node"].queue_free()


## Der einzige Frame-Hook der Datei: Trümmerphysik und – seit es Brände gibt – die Brandrunde. Sie kostet in
## den meisten Frames nur einen Vergleich, weil _burning leer ist.
func _process(delta: float) -> void:
	_burn_round(delta)
	if not _loose_awake.is_empty():
		_sync_loose()
	for i in range(_pieces.size() - 1, -1, -1):
		var piece: Dictionary = _pieces[i]
		# ERST prüfen, dann typisiert zuweisen: Ein schon freigegebenes Teil (Möbel einer Etage, die mit dem Haus abgemeldet wurde)
		# in eine Node3D-Variable zu schreiben ist ein Laufzeitfehler – je Bild und Teil einer (514 beim Einsturz eines Turms).
		var raw: Variant = piece["node"]
		if not is_instance_valid(raw):
			_pieces.remove_at(i)
			continue
		var node: Node3D = raw
		if piece["flying"]:
			var velocity: Vector3 = piece["velocity"]
			velocity.y -= GRAVITY * delta
			piece["velocity"] = velocity
			node.global_position += velocity * delta
			node.rotation += piece["spin"] * delta
			if piece.has("terrain_lift"):
				# Gelände: Landehöhe = Boden unter der jetzigen Stelle (siehe _follow_terrain)
				piece["ground"] = Terrain.height_at(node.global_position.x, node.global_position.z) \
					+ float(piece["terrain_lift"])
			if node.global_position.y <= piece["ground"] and velocity.y < 0.0:
				if piece.get("probe", false) and _reprobe(piece, node):
					piece.erase("terrain_lift")   # der echte Boden liegt tiefer: dorthin fallen, nicht dem Hang folgen
					continue   # kein Boden auf dieser Höhe (Dachkante, Loch über der Straße): fällt weiter
				node.global_position.y = piece["ground"]
				node.rotation = Vector3(PI / 2.0 if piece["lie"] else randf_range(-0.2, 0.2), randf() * TAU, 0.0)
				piece["flying"] = false
		else:
			piece["life"] -= delta
			if piece["life"] <= 0.0:
				_pieces.remove_at(i)
				var tween := node.create_tween()
				tween.tween_property(node, "global_position:y", node.global_position.y - 0.6, 2.0)
				tween.tween_callback(node.queue_free)


## Knoten um seinen Fußpunkt von der Treffer-Richtung weg umkippen (mit Nachfedern).
static func _topple(node: Node3D, dir: Vector3, degrees: float, duration: float) -> void:
	var away := Vector3(dir.x, 0.0, dir.z)
	if away.length_squared() < 0.01:
		away = Vector3.RIGHT
	var axis := Vector3.UP.cross(away.normalized())
	var from_rotation := node.quaternion
	var to_rotation := Quaternion(axis, deg_to_rad(degrees)) * from_rotation
	var tween := node.create_tween()
	tween.tween_method(func(t: float) -> void: node.quaternion = from_rotation.slerp(to_rotation, t), 0.0, 1.0, duration) \
		.set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)


## Baum knickt über dem Pflanzkübel ab und fällt; Laub fliegt.
func _fell_tree(prop: Prop, dir: Vector3) -> void:
	var planter := prop.node
	var canopy := _find_mesh(planter, "SphereMesh")
	var trunk := _find_mesh(planter, "CylinderMesh")
	if canopy == null or trunk == null:
		return
	var pivot := Node3D.new()
	pivot.name = "FallenTree"
	pivot.position = Vector3(0.0, 0.3, 0.0)
	planter.add_child(pivot)
	trunk.reparent(pivot, true)
	canopy.reparent(pivot, true)
	_burst_pieces(canopy.global_position, 14, _leaf_material(prop), 0.14, 4.0, prop.position.y - 0.3)
	_topple(pivot, dir, randf_range(78.0, 88.0), 1.3)
	var tween := create_tween()
	tween.tween_interval(0.75)
	tween.tween_callback(func() -> void:
		if is_instance_valid(canopy):
			_burst_pieces(canopy.global_position, 10, _leaf_material(prop), 0.14, 3.0, prop.position.y - 0.3)
			Fx.wall_impact(self, canopy.global_position, Vector3.UP, 0.5))
	_play("lampost_blown", prop.position, -10.0, 0.55)


## Holo-Säule: der Bildschirm zerspringt funkensprühend, Licht aus, die Kappe fliegt weg.
func _break_ad_column(prop: Prop, dir: Vector3, explosive: bool) -> void:
	var column := prop.node
	var center := _center(prop)
	for part in column.get_children():
		if part is MeshInstance3D and MeshLod.source(part.mesh) is CylinderMesh and not MeshLod.source(part.mesh).cap_top:
			part.visible = false  # Holo-Bildschirm
		elif part is Node3D and part.is_in_group("holo_dancers"):
			# Tänzerin oben auf der Säule (advertising_builder.ad_column): zerfällt auf ihre Art; nicht angemeldet = weg wie früher
			if not _break_dancer_child(part, dir, explosive):
				part.visible = false
	_power_down(column)
	_burst_pieces(center, 16, _shard_material, 0.1, 6.0 if explosive else 4.0, prop.position.y)
	Fx.sparks(self, center, Color(0.5, 0.9, 1.0), 30, 7.0)
	Fx.flash(self, center, Color(0.5, 0.9, 1.0), 6.0, 6.0, 0.3)
	var smoke := Fx.smoke_plume(self, prop.position + Vector3.UP * 2.0, 0.35, Color(0.15, 0.15, 0.17), false)
	var tween := smoke.create_tween()
	tween.tween_interval(8.0)
	tween.tween_callback(func() -> void: Fx.extinguish(smoke))
	_play("lampost_blown", center, -2.0)


## Getränkeautomat kippt über die Unterkante, Auslage erlischt, Dosen fliegen heraus.
func _tip_vending(prop: Prop, dir: Vector3) -> void:
	var machine := prop.node
	_power_down(machine)
	for part in machine.get_children():
		if part is MeshInstance3D:
			var mat = part.material_override
			if mat is StandardMaterial3D and mat.emission_enabled:
				part.material_override = _dark
	var away := Vector3(dir.x, 0.0, dir.z)
	away = away.normalized() if away.length_squared() > 0.01 else Vector3.RIGHT
	var start := machine.global_transform
	var pivot := prop.position + away * 0.45
	var axis := Vector3.UP.cross(away)
	var tween := machine.create_tween()
	tween.tween_method(func(t: float) -> void:
		var turn := Transform3D(Basis(axis, deg_to_rad(88.0) * t), Vector3.ZERO)
		var around := Transform3D(Basis.IDENTITY, pivot) * turn * Transform3D(Basis.IDENTITY, -pivot)
		machine.global_transform = around * start, 0.0, 1.0, 0.8).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	var center := _center(prop)
	for i in 10:
		var can := MeshInstance3D.new()
		can.mesh = _piece_mesh
		can.material_override = _can_materials.pick_random()
		can.scale = Vector3(0.09, 0.15, 0.09)
		add_child(can)
		can.global_position = center + away * 0.4
		_add_piece(can, away * randf_range(2.0, 5.0) + Vector3(randf_range(-2, 2), randf_range(2.0, 5.0), randf_range(-2, 2)),
			Vector3(randf_range(-12, 12), 0.0, randf_range(-12, 12)), prop.position.y + 0.05, true)
	Fx.sparks(self, center, Color(1.0, 0.85, 0.5), 20, 6.0)
	_play("lampost_blown", center, -4.0, 0.8)


## Hologramm-Projektor: die Projektion flackert und erlischt, der Sockel sprüht Funken.
func _break_holo(prop: Prop) -> void:
	var holo := prop.node
	var parts: Array[Node3D] = []
	for part in holo.get_children():
		if part is Node3D and part.is_in_group("holo_dancers"):
			# 3D-Tänzerin (advertising_builder.holo_projector): zerfällt auf ihre Art (_break_dancer); nur eine nicht angemeldete
			# flackert wie früher mit aus
			if not _break_dancer_child(part, Vector3.UP, false):
				parts.append(part)
		elif part is GeometryInstance3D and not (part is MeshInstance3D and MeshLod.source(part.mesh) is CylinderMesh and MeshLod.source(part.mesh).cap_top
				and MeshLod.source(part.mesh).height >= 0.3):
			parts.append(part)  # alles außer dem Metallsockel
	_glitch_out(parts)
	_power_down(holo)
	Fx.sparks(self, prop.position + Vector3.UP * 0.4, Color(0.6, 0.9, 1.0), 24, 6.0)
	_play("lampost_blown", prop.position, -4.0, 1.3)


# ==============================================================================
#  HOLO-TÄNZERINNEN (effects/holo_dancer.gd, KINDS "holo_dancer")
# ==============================================================================

## Eine Tänzerin beobachten: angemeldet, sobald sie im Baum steht (und wieder, falls sie umgehängt wird), abgemeldet, wenn sie
## ihn verlässt – eine verlassene Etage nimmt ihre Tänzerinnen mit, ohne Leichen im Raster. city = vom Stadtbau (setup): Lage
## steht fest, sofort anmelden; ihre Lichter verwaltet light_culler (siehe _holo_power_die).
func _watch_dancer(node: Node, city := false) -> void:
	var root := node as Node3D
	if root == null or root.has_meta("holo_watched"):
		return
	root.set_meta("holo_watched", true)
	if city:
		root.set_meta("holo_city", true)
	root.tree_entered.connect(_dancer_entered.bind(root))
	root.tree_exiting.connect(_dancer_exiting.bind(root))
	if root.is_inside_tree():
		if city:
			_enlist_dancer(root)
		else:
			_enlist_dancer.call_deferred(root)


## HoloDancer.on_born: eine Tänzerin nach dem Stadtbau (Etage, Detailpass, Turm, Dach).
func _dancer_born(root: Node3D) -> void:
	_watch_dancer(root)


## Erst am Ende des Bildes anmelden (vor dem Zeichnen): Der Bauer setzt Lage und Drehung nach HoloDancer.create, und eine ganze
## Etage kommt auf einmal in den Baum.
func _dancer_entered(root: Variant) -> void:
	_enlist_dancer.call_deferred(root)


func _dancer_exiting(root: Variant) -> void:
	var prop: Prop = _dancers.get(root)
	_dancers.erase(root)
	if prop != null:
		_forget([prop])


## Anmelden: Trefferzylinder und Lebenspunkte aus ihrer Größe und ihrem Tanz (HoloDancer.hit_shape), keine Deckung, kein Rammen
## (ghost), getroffen nur sichtbar (visual = ihr Körper). Steht ihr Fußpunkt im Gedächtnis der zerschossenen, ist das eine neu
## gebaute Etage: gleich im Endzustand, Projektor still aus – kein Bild dazwischen (call_deferred läuft vor dem Zeichnen).
func _enlist_dancer(node: Variant) -> void:
	if not is_instance_valid(node) or not (node as Node).is_inside_tree() or _dancers.has(node):
		return
	var root := node as Node3D
	if root == null:
		return
	if root.has_meta("holo_broken") or _dancers_broken.has(_dancer_key(root.global_position)):
		HoloDancer.rest_broken(root)
		_holo_base_off(root, false)
		return
	var shape := HoloDancer.hit_shape(root)
	var standing := HoloDancer.standing_height(root)
	root.set_meta("prop_radius", shape.x)
	root.set_meta("prop_height", shape.y)
	root.set_meta("prop_health", float(KINDS["holo_dancer"]["health"]) * maxf(1.0, standing / DANCER_LIFE_SIZE))
	var prop := add_object(root, "holo_dancer")
	prop.ghost = true
	prop.visual = root.get_node_or_null("Skeleton3D/Body") as Node3D
	_dancers[root] = prop


static func _dancer_key(foot: Vector3) -> Vector3i:
	return Vector3i(roundi(foot.x * DANCER_KEY_STEP), roundi(foot.y * DANCER_KEY_STEP), roundi(foot.z * DANCER_KEY_STEP))


## ZERSTÖRT (aus _destroy): Fußpunkt ins Gedächtnis, Projektor aus – der Holo-Projektor der Straße geht als eigenes Objekt mit
## kaputt (_break_holo), sonst die Leuchtteile unter ihren Füßen (_holo_base_off) –, Ton, dann das Bild: HoloDancer.shatter
## (Störung, Zerfall), _dancer_burst wirft im Augenblick des Zerfalls die Lichtsplitter.
func _break_dancer(prop: Prop, dir: Vector3, explosive: bool) -> void:
	_dancers_broken[_dancer_key(prop.position)] = true
	var root := prop.node
	if root == null or not is_instance_valid(root):
		return
	var projector := _projector_of(prop)
	if projector == null:
		_holo_base_off(root, true)
	elif _alive(projector):
		_destroy(projector, dir, explosive)
	_play_smash(prop, _center(prop))
	HoloDancer.shatter(root, _dancer_burst)


## Der Hologramm-Projektor der Straße (Sorte "holo", advertising_builder.holo_projector), auf dessen Linse sie steht – oder null.
func _projector_of(prop: Prop) -> Prop:
	var parent := prop.node.get_parent()
	if parent == null:
		return null
	for other: Prop in _nearby(prop.position, 1.0):
		if other.kind == "holo" and other.node == parent:
			return other
	return null


## Ein Kind, das eine Tänzerin ist, mit zerstören (Projektor zerschossen, Säule zersprungen). false = keine angemeldete Tänzerin
## (dann macht der Aufrufer, was er früher machte).
func _break_dancer_child(node: Node, dir: Vector3, explosive: bool) -> bool:
	if not node.is_in_group("holo_dancers"):
		return false
	var prop: Prop = _dancers.get(node)
	if prop == null:
		return node.has_meta("holo_broken")
	if _alive(prop):
		_destroy(prop, dir, explosive)
	return true


## Ein Möbel kippt oder zerbricht: Tänzerinnen darauf (Podest, Tresen, Tisch, Bühne) zerfallen mit, statt mitzukippen und
## liegend weiterzutanzen. Nicht angemeldete (noch nicht im Gedächtnis) bekommen wenigstens Bild und Gedächtnis.
func _break_dancers_on(node: Node3D, dir: Vector3, explosive: bool) -> void:
	if node == null or not is_instance_valid(node):
		return
	for child in node.get_children():
		if not child.is_in_group("holo_dancers") or _break_dancer_child(child, dir, explosive):
			continue
		var root := child as Node3D
		if root != null and root.is_inside_tree():
			_dancers_broken[_dancer_key(root.global_position)] = true
			HoloDancer.shatter(root, _dancer_burst)


## Lichtsplitter, Funken und ein Lichtblitz in ihren Farben (Haut, Saum, Haar), im Augenblick des Zerfalls (HoloDancer.shatter).
## Größe, Zahl und Tempo wachsen mit der Figur: die 22-m-Frau der Holo-Plaza zerfällt in meterlange Scherben.
func _dancer_burst(root: Node3D) -> void:
	if not is_instance_valid(root) or not root.is_inside_tree():
		return
	var shape := HoloDancer.hit_shape(root)
	var k := sqrt(maxf(HoloDancer.standing_height(root) / DANCER_LIFE_SIZE, 0.3))
	var palette := HoloDancer.colors(root)
	var tints: Array[Color] = [palette[0], palette[3], palette[4]]
	var foot := root.global_position
	var center := foot + Vector3.UP * shape.y * 0.5
	var count := clampi(roundi(10.0 * k), DANCER_SHARDS.x, DANCER_SHARDS.y)
	_light_shards(center, shape.y * 0.5, shape.x, tints, count, clampf(0.09 * k * k, 0.08, 1.0), foot.y, k)
	for i in 3:
		Fx.sparks(self, foot + Vector3.UP * shape.y * (0.25 + 0.3 * float(i)), tints[i], 8, 3.0 * k)
	Fx.flash(self, center, tints[1], 2.0, 2.5 * k + 1.0, 0.2)
	_play("ricochet_3", center, -12.0, 2.2)   # helles Knistern beim Zerfall (gebremst wie jeder Zerstörungston)


## LICHTSPLITTER: kleine additive Scheiben in ihren Farben stieben aus dem Körper, sinken langsam und verlöschen nach 0,7–1,3 s.
## Bewusst NICHT über _pieces: Trümmer bleiben 15 min liegen und verdrängen bei MAX_PIECES echte Splitter – Licht bleibt nicht
## liegen. Je Splitter ein Tween, gebaut nur im Augenblick des Zerfalls.
func _light_shards(center: Vector3, half_height: float, reach: float, tints: Array[Color], count: int, size: float,
		ground: float, k: float) -> void:
	for i in count:
		var shard := MeshInstance3D.new()
		shard.mesh = _piece_mesh
		shard.material_override = _holo_shard_material(tints[i % tints.size()])
		shard.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var shape := Vector3(randf_range(0.5, 1.0), randf_range(0.7, 1.6), randf_range(0.08, 0.2)) * size
		shard.scale = shape
		add_child(shard)
		var start := center + Vector3(randf_range(-0.6, 0.6) * reach, randf_range(-0.9, 0.9) * half_height,
			randf_range(-0.6, 0.6) * reach)
		shard.global_position = start
		var out := Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0)).normalized()
		var velocity := out * randf_range(1.0, 2.6) * k + Vector3.UP * randf_range(0.3, 2.0) * k
		var spin := Vector3(randf_range(-9.0, 9.0), randf_range(-9.0, 9.0), randf_range(-9.0, 9.0))
		var life := randf_range(0.7, 1.3)
		var fall := 4.0 * k   # Licht sinkt, es fällt nicht
		var tween := shard.create_tween()
		tween.tween_method(func(t: float) -> void:
			var at := start + velocity * t + Vector3.DOWN * 0.5 * fall * t * t
			at.y = maxf(at.y, ground + 0.02)
			shard.global_position = at
			shard.rotation = spin * t
			shard.scale = shape * maxf(1.0 - smoothstep(0.4 * life, life, t), 0.02), 0.0, life, life)
		tween.tween_callback(shard.queue_free)


## Additives Splittermaterial je Farbe, unter der Glow-Schwelle wie die Tänzerin selbst (holo_dancer.gdshader: keine Blendflecken).
func _holo_shard_material(colour: Color) -> Material:
	if _holo_shard_mats.has(colour):
		return _holo_shard_mats[colour]
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = Color(minf(colour.r * 1.2, 1.0), minf(colour.g * 1.2, 1.0), minf(colour.b * 1.2, 1.0), 1.0)
	_holo_shard_mats[colour] = mat
	return mat


## DER PROJEKTOR GEHT AUS. Er ist überall ein Geschwister der Tänzerin unter demselben Knoten (Logo-Teller, Schild- und
## Dachscheibe, Projektorteller der Holo-Podeste, Podest im Club): Leuchtscheibe UNTER ihren Füßen (klein und flach), Lichtkegel
## und Licht UM ihre Achse. Was größer ist oder daneben liegt – der Tresen und die Bühne mit Neonsaum, auf denen sie tanzt, die
## Ringe eines Turms –, bleibt an. Aus heißt wie beim Stromausfall eines Hauses (destruction._collect_power/_power_set): Neon
## wird dunkles Glas, Lichtkegel verschwinden, geteilte Materialien bleiben unberührt (Ersatz je Instanz). loud = es flackert
## ein paarmal, Funken aus der Linse, ein Lichtblitz und draußen ein Rauchfaden; sonst still (Etage neu gebaut).
## Steht der Projektor WOANDERS (Holo-Plaza: acht Säulen rund ums Becken strahlen die 22-m-Figur an), legt der Bauer die Knoten
## als Meta "holo_base" (Array) an den Elternknoten der Tänzerin – sie gehen dann ganz aus, samt Lichtern.
func _holo_base_off(root: Node3D, loud: bool) -> void:
	HoloDancer.stage_fx_off(root, loud)   # Nebel und Discolicht der Tänzerin gehen mit aus (effects/dancer_stage_fx.gd)
	var parent := root.get_parent() as Node3D
	var items: Array = []
	var lights: Array = []
	if parent != null and destruction != null and parent.has_meta("holo_base"):
		var named: Variant = parent.get_meta("holo_base")
		if named is Array:
			for node: Variant in named:
				if is_instance_valid(node) and node is Node:
					destruction._collect_power(node, items)
	if parent != null and destruction != null:
		var foot := root.position
		var h := HoloDancer.local_height(root)
		var plate_reach := maxf(0.6, 0.35 * h)
		var plate_size := maxf(1.5, 0.75 * h)
		var plate_depth := maxf(0.6, 0.3 * h)
		var axis_reach := maxf(0.4, 0.25 * h)
		var halo_size := maxf(2.2, h)
		for child in parent.get_children():
			if child == root or child.is_in_group("holo_dancers"):
				continue
			if child is Light3D:
				var at: Vector3 = (child as Light3D).position - foot
				if Vector2(at.x, at.z).length() <= maxf(0.8, 0.3 * h) and at.y > -0.6 and at.y < 1.1 * h:
					lights.append(child)
				continue
			var geo := child as GeometryInstance3D
			if geo == null or not geo.visible:
				continue
			var box: AABB = geo.transform * geo.get_aabb()
			var mid := box.get_center() - foot
			var across := Vector2(mid.x, mid.z).length()
			var wide := maxf(box.size.x, box.size.z)
			var plate := across <= plate_reach and wide <= plate_size and box.size.y <= plate_depth \
				and box.end.y >= foot.y - plate_depth and box.position.y <= foot.y + 0.3
			var halo := across <= axis_reach and wide <= halo_size and box.end.y > foot.y and box.position.y < foot.y + h
			if plate or halo:
				destruction._collect_power(geo, items)
	var free_lights := root.has_meta("holo_city")
	if not loud:
		_holo_power_die(items, lights, free_lights)
		return
	if not items.is_empty() or not lights.is_empty():
		var tween := create_tween()
		for _flick in randi_range(2, 4):
			tween.tween_callback(_holo_power.bind(items, lights, false)).set_delay(randf_range(0.03, 0.1))
			tween.tween_callback(_holo_power.bind(items, lights, true)).set_delay(randf_range(0.03, 0.09))
		tween.tween_callback(_holo_power_die.bind(items, lights, free_lights))
	if not root.is_inside_tree():
		return
	var lens := root.global_position + Vector3.UP * 0.05
	var k := sqrt(maxf(HoloDancer.standing_height(root) / DANCER_LIFE_SIZE, 0.3))
	Fx.sparks(self, lens, Color(0.75, 0.88, 1.0), 18, 4.5 * k)
	Fx.flash(self, lens + Vector3.UP * 0.3, Color(0.6, 0.8, 1.0), 2.5, 3.0 * k + 1.0, 0.15)
	if free_lights:
		# Rauchfaden aus der verschmorten Linse – nur draußen: In einer Etage läge er auf der Sichtebene der Straße
		var wisp := Fx.smoke_plume(self, lens, 0.22 * k, Color(0.13, 0.13, 0.15), false)
		var fade := wisp.create_tween()
		fade.tween_interval(4.0)
		fade.tween_callback(func() -> void: Fx.extinguish(wisp))


func _holo_power(items: Array, lights: Array, on: bool) -> void:
	if destruction != null and not items.is_empty():
		destruction._power_set(items, on)
	for light: Variant in lights:
		if is_instance_valid(light):
			(light as Light3D).visible = on


## Endgültig aus: Leuchtteile dunkel, Blinker still (light_animator, Meta blink_enabled), Lichter weg – die des Stadtbaus
## freigeben (light_culler schaltete sichtbare sonst wieder ein), in Etagen nur verstecken (sie gehören deren Lichtliste).
func _holo_power_die(items: Array, lights: Array, free_lights: bool) -> void:
	_holo_power(items, lights, false)
	for item: Dictionary in items:
		var node: Variant = item["node"]
		if not is_instance_valid(node):
			continue
		if item["kind"] == "light":
			if free_lights:
				(node as Node).queue_free()
			continue
		(node as Node).set_meta("blink_enabled", false)
	if free_lights:
		for light: Variant in lights:
			if is_instance_valid(light):
				(light as Node).queue_free()


## Himmelswerbung: gestörtes Flackern, dann erlischt sie; Funken regnen herab.
func _break_sky_ad(prop: Prop) -> void:
	_glitch_out([prop.node])
	var center := _center(prop)
	for k in 4:
		Fx.sparks(self, center + Vector3(randf_range(-4, 4), randf_range(-2, 2), randf_range(-4, 4)), Color(0.7, 0.9, 1.0), 20, 4.0)
	_burst_pieces(center, 18, _shard_material, 0.2, 4.0, Terrain.height_at(center.x, center.z) + 0.05)
	_play("lampost_blown", center, 0.0, 0.6)


## Knoten flackern gestört und verschwinden dann.
func _glitch_out(nodes: Array) -> void:
	var tween := create_tween()
	for k in 7:
		tween.tween_callback(func() -> void:
			for node in nodes:
				if is_instance_valid(node):
					node.visible = not node.visible).set_delay(randf_range(0.04, 0.12))
	tween.tween_callback(func() -> void:
		for node in nodes:
			if is_instance_valid(node):
				node.visible = false)


## Lichter unter node flackern kurz und gehen aus.
func _power_down(node: Node) -> void:
	var lights: Array[Light3D] = []
	_collect_lights(node, lights)
	if lights.is_empty():
		return
	var tween := create_tween()
	for k in 3:
		tween.tween_callback(_set_lights.bind(lights, false)).set_delay(randf_range(0.03, 0.12))
		tween.tween_callback(_set_lights.bind(lights, true)).set_delay(randf_range(0.03, 0.1))
	tween.tween_callback(_set_lights.bind(lights, false))


static func _set_lights(lights: Array[Light3D], on: bool) -> void:
	for light in lights:
		if is_instance_valid(light):
			light.visible = on


static func _collect_lights(node: Node, result: Array[Light3D]) -> void:
	if node is Light3D:
		result.append(node)
	for child in node.get_children():
		_collect_lights(child, result)


## Alle Meshes unter einem Knoten (Vorbild _collect_lights). Für das Verkohlen: _find_mesh holt nur EINES.
## skip klammert einen Teilbaum aus, und zwar IMMER den laufenden Brand: Die Flammen von Fx.fire sind selbst
## MeshInstance3D-Kinder des Objekts. Ohne diese Ausnahme bekämen sie beim Verkohlen das Kohlematerial und das
## Feuer wäre ein schwarzes Viereck – der auffälligste Fehler, den ein brennendes Möbel machen kann.
static func _collect_meshes(node: Node, result: Array[MeshInstance3D], skip: Node = null) -> void:
	if node == skip:
		return
	if node is MeshInstance3D:
		result.append(node)
	for child in node.get_children():
		_collect_meshes(child, result, skip)


## Ein Etagenbrand gehört auf die Sichtebene der Etage. Sonst wäre das Feuer das einzige Teil der
## aufgeschnittenen Etage, das der Mond beleuchtet – der Rest läuft bewusst ohne ihn
## (building_interiors._set_interior_layer, world_environment_builder setzt die light_cull_mask des Mondes).
## layer_mask: die Ebenenmaske der Etage (_storey_layers); 0 = gewöhnliche Etage (Innenraum-Ebene, nur mit
## Config.INTERIOR_NO_MOON – sonst bleibt alles auf Ebene 1 wie früher). Der Untergrund gilt IMMER (Levels.visual_layer):
## Ein Kellerbrand auf Ebene 2 läge im Licht der Straßenlaternen, die durch die Erde reichen.
static func _set_interior_layer(node: Node, layer_mask := 0) -> void:
	if layer_mask == 0:
		if not Config.INTERIOR_NO_MOON:
			return
		layer_mask = 1 << (Config.INTERIOR_VISUAL_LAYER - 1)
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).layers = layer_mask
	for child in node.get_children():
		_set_interior_layer(child, layer_mask)


## Sichtebene der Etage, auf der ein Möbelstück steht, abgelesen an seinen eigenen Meshes (ohne den Brand): Etagen-
## und Kellerknoten bekommen ihre Ebene beim Bau (building_interiors._set_interior_layer bzw. Levels.visual_layer),
## das Möbel erbt sie. Liegt es auf dem Untergrund (Keller, Tunnel), kommt dessen Maske zurück, sonst 0 = Innenraum-
## Regel. So braucht props.gd die Ebenennummer nicht zu kennen (Plan „Keller, Kellereingänge, Tunnel und Brücken“).
static func _storey_layers(prop: Prop) -> int:
	if prop.node == null or not is_instance_valid(prop.node):
		return 0
	var ug := 1 << (Config.UNDERGROUND_VISUAL_LAYER - 1)
	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(prop.node, meshes, prop.fire)
	for mesh: MeshInstance3D in meshes:
		if (mesh.layers & ug) != 0:
			return ug
	return 0


func _char_meshes(meshes: Array, cool_time: float) -> void:
	if meshes.is_empty():
		return   # MultiMesh-Sorten: Ein Verkohlen färbte alle 420 Kisten der Stadt auf einmal schwarz
	var valid: Array[MeshInstance3D] = []
	for mesh in meshes:
		if mesh != null and is_instance_valid(mesh):
			mesh.material_override = _charred
			mesh.set_instance_shader_parameter("heat", 1.0)
			valid.append(mesh)
	var tween := create_tween()
	tween.tween_method(func(v: float) -> void:
		for mesh in valid:
			if is_instance_valid(mesh):
				mesh.set_instance_shader_parameter("heat", v), 1.0, 0.0, cool_time)


static func _find_mesh(node: Node, mesh_class: String) -> MeshInstance3D:
	if node == null or not is_instance_valid(node):
		return null
	for child in node.get_children():
		if child is MeshInstance3D and child.mesh != null and MeshLod.source(child.mesh).is_class(mesh_class):
			return child
		var nested := _find_mesh(child, mesh_class)
		if nested != null:
			return nested
	return null


func _leaf_material(prop: Prop) -> Material:
	var canopy := _find_mesh(prop.node, "SphereMesh")
	return canopy.material_override if canopy != null else _dark


## Zerstörungston mit stadtweiter Bremse: höchstens einer alle SMASH_SOUND_MS. Eine Kettenzerstörung (eine
## Rakete in einen Werkhof, ein Einsturz über einem Hof) belegte sonst in einem Frame alle 20 Weltstimmen –
## und die älteste wird überschrieben, also hörte man danach weder Schüsse noch Explosionen.
func _play(sound: String, pos: Vector3, volume_db := 0.0, pitch := 1.0) -> void:
	if _sfx == null:
		return
	var now := Time.get_ticks_msec()
	if now - _smash_ms < SMASH_SOUND_MS:
		return
	_smash_ms = now
	_sfx.play_file_at(WeaponStats.sound_path(sound), pos, 0.08, volume_db, pitch)


## GELÄNDE: Soll ein Stück auf dem BODEN landen (floor_y liegt höchstens PIECE_TERRAIN_FOLLOW neben dem Boden unter
## seinem Start – kein Dach, keine Etage), landet es auf dem Boden unter der Stelle, an der es aufkommt: Splitter und
## Tonnen fliegen Meter weit, und am Hang liegt der Boden dort tiefer oder höher als am Start. Gemerkt wird die Höhe
## über der Fahrbahn (lift = Auflage des Stücks); _process rechnet die Landehöhe je Bild aus Terrain.height_at.
## Ohne Gelände nichts.
func _follow_terrain(piece: Dictionary, node: Node3D, floor_y: float, lift: float) -> void:
	piece.erase("terrain_lift")
	if not Terrain.active or not is_instance_valid(node) or not node.is_inside_tree():
		return
	var at := node.global_position
	if absf(floor_y - Terrain.ground_at(at.x, at.z)) < PIECE_TERRAIN_FOLLOW:
		piece["terrain_lift"] = floor_y + lift - Terrain.height_at(at.x, at.z)


## Höhenabstand zweier Punkte für Höhenbänder: mit Gelände jeweils über dem Boden darunter gemessen, ohne einfach y.
static func _band_gap(a: Vector3, b: Vector3) -> float:
	if not Terrain.active:
		return absf(a.y - b.y)
	return absf((a.y - Terrain.ground_at(a.x, a.z)) - (b.y - Terrain.ground_at(b.x, b.z)))


# ==============================================================================
#  MULTIPLAYER STUFE 3 (2026-11-18) – Straßenobjekte über Netz (VERTRAG mp3 3/4/9.6)
# ==============================================================================

## Aufbau-ID eines Objekts für die Ereignisse – 0 bei Möbeln (IDs je Rechner verschieden, 3b) und Spiel-IDs (nach setup angemeldet).
static func _net_prop_id(prop: Prop) -> int:
	if prop == null or prop.kind == "furniture":
		return 0
	var id := prop.net_id
	if id == 0 or (id & NetIds.RUNTIME_BASE) != 0:
		return 0
	return id


## HOST: PROP_DESTROY (flags 1 explosiv, 2 vergraben); nur Objekte mit Aufbau-ID.
func _net_destroyed(prop: Prop, dir: Vector3, flags: int) -> void:
	var id := _net_prop_id(prop)
	if id != 0:
		net_bus.call("prop_destroy", id, dir, flags)


## MITSPIELER: PROP_HIT – derselbe Treffer-Effekt wie beim Host (der schickt ihn nur, wenn er einen zeigt).
func net_prop_hit(prop, at) -> void:
	if not (prop is Prop) or not _alive(prop):
		return
	var p: Vector3 = at
	_hit_effect(prop, p, true)


## MITSPIELER: PROP_DESTROY – dasselbe Zerstörbild (Sorten-Zweig) wie beim Host. QUIET oder vergraben: still abschreiben wie
## unter einem Einsturz (_bury ohne Splitter und Ton) – der Endzustand (weg, Weg frei, Brand aus) stimmt, das Bild nicht ganz.
func net_prop_destroy(prop, dir, flags, quiet := false) -> void:
	if not (prop is Prop) or not _alive(prop):
		return
	var p: Prop = prop
	var f := int(flags)
	if quiet or (f & 2) != 0:
		_bury(p, false)
		return
	p.health = minf(p.health, 0.0)
	var d: Vector3 = dir
	_destroy(p, d, (f & 1) != 0)


## MITSPIELER: PROP_IGNITE – Brand wie beim Host (Größe und Dauer aus dem Rezept, auf beiden Rechnern gleich). QUIET: nur verkohlt.
func net_prop_ignite(prop, quiet := false) -> void:
	if not (prop is Prop) or not _alive(prop):
		return
	var p: Prop = prop
	if quiet:
		if not p.burning:
			_char_meshes(_burn_meshes(p), CHAR_COOL)
		return
	ignite(p)


# ==============================================================================
#  MULTIPLAYER STUFE 3b (2026-11-18) – lose Körper und MANIFEST über Netz (VERTRAG mp3b 2/3.3/4)
# ==============================================================================
## HOST: net_loose_rows liefert je Takt (FORMAT, einmal für alle Mitspieler) die wachen losen Körper mit Aufbau-ID als O_LOOSE-Zeile
## [Art, ID, Lage, Nutzlast]. Fällt ein gemeldeter Körper aus _loose_awake (eingeschlafen), folgen bis zu NET_LOOSE_SLEEP_ROWS Takte
## eine Zeile mit Flag 1 (schläft): FORMAT schickt wegen des Ruhe-Takts nur die erste – die übrigen fangen ein Aushungern im Budget ab.
## MITSPIELER: set_loose_puppet(true) friert alle losen Körper kinematisch ein (keine eigene Physik, niemand schubst sie);
## puppet_loose setzt Körper und Bild aus der geglätteten Lage des Hosts. Einzelspieler ruft nichts davon.
const NET_O_LOOSE := 6               # net_snapshot O_LOOSE (VERTRAG mp3b 3.3) – Zahl gespiegelt, kein preload
const NET_LOOSE_SLEEP_ROWS := 3
var _net_loose_sent := {}            # Aufbau-ID -> [Prop, Takt der letzten Zeile, verbleibende Schlaf-Zeilen]
var _net_loose_serial := 0
var _net_loose_awake := PackedByteArray([0])
var _net_loose_asleep := PackedByteArray([1])
var net_loose_puppet := false        # Mitspieler: lose Körper eingefroren (set_loose_puppet)
var net_manifest_stats := {}         # Mitspieler: Ergebnis von net_apply_manifest (Test)


## HOST: O_LOOSE-Zeilen anhängen (FORMAT leert out vorher). Kosten: nichts, solange kein loser Körper wach ist.
func net_loose_rows(out: Array) -> void:
	_net_loose_serial += 1
	for prop: Prop in _loose_awake:
		var id := _net_prop_id(prop)
		if id == 0 or prop.destroyed or not is_instance_valid(prop.body):
			continue
		var track: Variant = _net_loose_sent.get(id)
		if track == null:
			_net_loose_sent[id] = [prop, _net_loose_serial, NET_LOOSE_SLEEP_ROWS]
		else:
			var held: Array = track
			held[1] = _net_loose_serial
			held[2] = NET_LOOSE_SLEEP_ROWS
		out.append([NET_O_LOOSE, id, prop.body.global_transform, _net_loose_awake])
	if _net_loose_sent.is_empty():
		return
	for id: int in _net_loose_sent.keys():
		var track: Array = _net_loose_sent[id]
		if int(track[1]) == _net_loose_serial:
			continue
		var prop: Prop = track[0]
		var left := int(track[2])
		if left <= 0 or prop.destroyed or not is_instance_valid(prop.body):
			_net_loose_sent.erase(id)
			continue
		track[2] = left - 1
		out.append([NET_O_LOOSE, id, prop.body.global_transform, _net_loose_asleep])


## MITSPIELER: alle losen Körper kinematisch (on) bzw. wieder frei. Die eben noch wachen fallen aus _loose_awake – ihr Bild steht.
func set_loose_puppet(on: bool) -> void:
	net_loose_puppet = on
	for prop: Prop in _props:
		if not is_instance_valid(prop.body):
			continue
		var body: RigidBody3D = prop.body
		if on:
			body.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
		body.freeze = on
	if on:
		for prop: Prop in _loose_awake:
			prop.awake = false
		_loose_awake.clear()


## MITSPIELER: Lage eines losen Körpers vom Host (FORMAT je Bild aus der Glättung). Wach: Körper setzen und in _loose_awake – das
## Bild folgt über _sync_loose wie beim Host. Schläft: Ruhelage setzen, Bild sofort schreiben und aus _loose_awake nehmen.
func puppet_loose(prop, pos, rot, sleeping) -> void:
	if not (prop is Prop):
		return
	var p: Prop = prop
	if p.destroyed or not is_instance_valid(p.body):
		return
	var body: RigidBody3D = p.body
	if not body.freeze:
		body.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
		body.freeze = true
	var at: Vector3 = pos
	var q: Quaternion = rot
	var xform := Transform3D(Basis(q.normalized()), at)
	if bool(sleeping):
		if not p.awake and body.global_transform.is_equal_approx(xform):
			return   # Ruhelage steht schon (FORMAT ruft je Bild mit der gehaltenen Probe)
		body.global_transform = xform
		_net_loose_image(p, xform)
		if p.awake:
			p.awake = false
			_loose_awake.erase(p)
		return
	body.global_transform = xform
	_wake_loose(p)


## Bildteil von _sync_loose für EIN Stück (Instanz, Fußpunkt/Raster, Feld-Brand) – ohne Abschreiben beim Durchfallen (Host-Sache).
func _net_loose_image(prop: Prop, xform: Transform3D) -> void:
	if is_instance_valid(prop.clutter) and prop.clutter.multimesh != null:
		prop.clutter.multimesh.set_instance_transform(prop.index, prop.clutter.global_transform.affine_inverse() * xform)
	var step := _move_prop(prop, xform.origin - Vector3.UP * prop.height * 0.5)
	if step != Vector3.ZERO and prop.clutter != null and prop.fire != null and is_instance_valid(prop.fire):
		prop.fire.global_position += step


## HOST (MANIFEST bei GO): Aufbau-IDs aller zerstörten Straßenobjekte (ohne Möbel, ohne Spiel-IDs, ohne abgemeldete).
func net_manifest() -> Dictionary:
	var gone: Array = []
	for prop: Prop in _props:
		if not prop.destroyed or prop.removed:
			continue
		var id := _net_prop_id(prop)
		if id != 0:
			gone.append(id)
	return {"pdst": gone}


## MITSPIELER (MANIFEST, vor den ersten Ereignissen): was beim Host zerstört ist, hier still abschreiben (net_prop_destroy QUIET).
## Hier zerstört, beim Host heil: nur zählen (pdst_extra) – kein Rückbau. Eine [NET]-Zeile nur, wenn etwas zu tun war oder abweicht.
func net_apply_manifest(d) -> void:
	if not (d is Dictionary) or not (d as Dictionary).has("pdst"):
		return
	var host_gone := {}
	var applied := 0
	var unknown := 0
	for raw: Variant in (d as Dictionary)["pdst"]:
		var id := int(raw)
		host_gone[id] = true
		var obj: Object = NetIds.find(id)
		if not (obj is Prop):
			unknown += 1
			continue
		var p: Prop = obj
		if p.destroyed:
			continue
		net_prop_destroy(p, Vector3.ZERO, 0, true)
		applied += 1
	var extra := 0
	for prop: Prop in _props:
		if prop.destroyed and not prop.removed:
			var id := _net_prop_id(prop)
			if id != 0 and not host_gone.has(id):
				extra += 1
	net_manifest_stats = {"pdst_host": host_gone.size(), "pdst_applied": applied, "pdst_unknown": unknown, "pdst_extra": extra}
	if applied > 0 or unknown > 0 or extra > 0:
		print("[NET] props MANIFEST: %d beim Host zerstört, %d still nachgezogen, %d unbekannt, %d nur hier zerstört" % [
			host_gone.size(), applied, unknown, extra])
