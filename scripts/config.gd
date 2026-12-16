extends RefCounted
## config.gd – Alle Stellschrauben des Prototyps an einem Ort.
## Einbinden mit: const Config = preload("res://scripts/config.gd")

# --- Welt ----------------------------------------------------------------------
## BLOCKGRÖSSE. Ein Block war 33 m im Raster mit 27 m Gehwegplatte – abzüglich der 3,5 m Gehweg vor
## der Fassade blieben 20 x 20 m bebaubar. Darauf passt kein Hochhaus, nur eine Stange: Ein 35-m-Turm
## stand auf 10 m Fuß (3,5 : 1), und die Stadt wirkte dadurch klein. Der Block ist deshalb jetzt
## VIERMAL SO GROSS (66 m statt 33 m Raster) – bebaubar sind 53 x 53 m, also das Siebenfache, weil die
## 6 m Straße nur einmal statt zweimal abgehen.
## Das Gitter war bewusst 15 x 15: Viertel-Saatpunkte und Wahrzeichen stehen in BLOCK-Koordinaten
## (districts.gd), die sonst alle neu gesetzt werden müssten. Also wuchs die Stadt mit dem Block auf
## 990 x 990 m. Sichtweiten, Wach-Radien und Kameraabstände sind Meterangaben und bleiben unberührt –
## die Kamera sieht weiterhin denselben Ausschnitt, nur steht jetzt mehr darin.
## KLEINERE STADT (Nutzer 2026-10-04: „mache alle großen Maps kleiner, mein Rechner ruckelt“): 11 x 11 Blöcke = 726 x 726 m statt
## 15 x 15 (121 statt 225 Blöcke, rund 46 % weniger Häuser, Straßen, Lichter, Figuren). Alle Wahrzeichen und Viertel passen hinein
## (districts.gd: Tempel, Kaserne und Park sind einen Block nach innen gerückt, die Saatpunkte von Regierungs- und Tempelviertel
## ebenso); die Zahlen der Passanten, Autos, Drohnen und Posten sind im selben Verhältnis gesenkt, die Dichte bleibt. Wer die große
## Stadt zurückhaben will: FLOOR_SIZE wieder 15 x BLOCK_SPACING und die Zahlen unten (Kommentar „vorher“) – half_blocks() und
## city_size() folgen von selbst.
## BREITERE STRASSEN (Nutzer 2026-10-21: „straßen und gehwege werden breiter, städte und maps anpassen. editor anpassen. häuser
## bleiben gleich groß“, Bauplan roads_plan Variante B): Fahrbahn 9 statt 6 m (LANE_OFFSET 2,25 – zwei Spuren à 4,5 m, das
## skalierte Taxi mit 3,98 m hat je Seite 0,26 m Luft), Gehweg 5,5 statt 3,5 m, das Grundstück bleibt 53 m. Darum wächst das
## Raster von 66 auf 73 m und die Stadt von 726 auf 803 m. Fassade zu Fassade über die Straße: 20 statt 13 m. Wer zurück will:
## BLOCK_SPACING 66, SIDEWALK_SIZE 60, SIDEWALK_SETBACK 3,5, LANE_OFFSET 1,5 – alles andere leitet sich ab (die Rastermissionen
## wurden beim Umbau auf 73 m umgerechnet und müssten zurückgerechnet werden).
const BLOCK_SPACING := 73.0       # Rasterabstand: Grundstück 53 + 2 x Gehweg 5,5 + Fahrbahn 9 (vorher 66, davor 33)
const FLOOR_SIZE := 11.0 * BLOCK_SPACING   # Kantenlänge des Bodens: 11 x 11 Blöcke = 803 m (vorher 726 = 11 x 66, 990 = 15 x 66)
const SIDEWALK_SIZE := 64.0       # Gehwegplatte je Block (Rest = Fahrbahn 9 m; vorher 60 bei 6 m Fahrbahn)
## Abstand der Straßenlaternen am Blockrand. Früher standen zwei an gegenüberliegenden Ecken; auf
## einem 60-m-Block wäre das alle 60 m eine Laterne. Die Zahl wächst jetzt mit dem Block, der Abstand
## bleibt – und damit die Lichtdichte je Quadratmeter genau wie vorher (light_culler.gd hängt daran).
const STREET_LIGHT_SPACING := 30.0
const SIDEWALK_SETBACK := 5.5     # Gehweg zwischen Bordstein und Hausfassade (vorher 3,5)
const CROSSWALK_WIDTH := 3.0      # Breite der Zebrastreifen
const CROSSWALK_OFFSET := 1.0     # Abstand der Zebrastreifen von der Kreuzung
const SIDEWALK_HEIGHT := 0.1      # Niedrig genug, dass Figuren hochsteigen können
const SKYWALK_HEIGHT := 7.0       # Höhe der Hochbrücke
const CITY_SEED := 1337           # Fester Seed -> reproduzierbare Stadt
## ALLE stadtweiten Stückzahlen unten sind an die Stadtfläche gebunden. Mit dem Blockraster von 33 auf
## 66 m ist sie VIERMAL so groß geworden – dieselben Zahlen hätten eine viertel so dichte Stadt
## ergeben, und leere Straßen sind genau das, was sie klein wirken lässt.
## Die Bildrate hängt NICHT an diesen Zahlen, sondern an der Zahl WACHER Figuren im Kameraumkreis
## (activity_manager.gd). Dieselbe Dichte bedeutet also dieselbe Bildrate bei mehr Stadt – nur
## Bauzeit und Speicher wachsen mit.
## NICHT alles skaliert mit der Fläche: Passanten und Verkehr SCHLAFEN weit weg vom Bild
## (activity_manager.gd) und kosten deshalb nur in Kameranähe. Dampfgullis, fliegende Autos und
## Suchscheinwerfer laufen dagegen IMMER – sie werden nach Gefühl gesetzt, nicht nach Fläche.
## Gemessen: mit 220 Gullis, 90 fliegenden Autos und 18 Scheinwerfern fielen es 28 FPS statt 47.
const STEAM_VENT_COUNT := 60     # vorher 110 (15 x 15 Blöcke)
const FLYING_CAR_COUNT := 24     # vorher 42

# --- Straßenverkehr --------------------------------------------------------------
const CAR_COUNT := 124            # Autos auf den Straßen (11 x 11 Blöcke à 66 m; vorher 230 auf 15 x 15)
const LANE_OFFSET := 2.25         # Abstand der Fahrspur von der Mittellinie (Spur 4,5 m: Taxi 3,98 m; vorher 1,5)
const PARKED_CAR_COUNT := 80      # (vorher 150) abgestellte Wagen am Bordstein (stehen auf der Straße, schweben nicht)
## Müllwagen. Sie sind der EINZIGE Weg, auf dem Leichen, Blut, Trümmer und liegende Waffen wieder aus
## der Stadt verschwinden – alles davon bleibt sonst dauerhaft liegen. Drei reichen für 15 x 15 Blöcke:
## Sie räumen nicht nur ihr Fahrtziel, sondern alles, was ihnen unterwegs in Strahlreichweite kommt.
const GARBAGE_TRUCK_COUNT := 5

# --- Agenten im Fahrzeug (vehicle_control.gd) ---------------------------------------
## Einsteigen: Linksklick auf ein Auto unter der Maus (es hält an und wartet). Gefahren wird wie gelaufen:
## Linksklick = dorthin. Ein Klick auf den eigenen, stehenden Wagen lässt die Insassen wieder aussteigen.
## Aussteigen hat keine eigene Taste (E und Q drehen die Kamera): Klick auf den eigenen, stehenden Wagen.
## Schwelle zwischen „rollt noch aus“ und „fährt“. War 6,0 m/s – damit ließ sich praktisch jeder Wagen im
## fließenden Verkehr per Klick heranwinken, was wie ein Fehler aussah. Bei 2,0 m/s (7 km/h) steigt man nur
## noch in einen Wagen, der steht, im Stau kriecht oder gerade ausrollt.
const VEHICLE_BOARD_SPEED := 2.0
const VEHICLE_STANDING_SPEED := 0.4    # darunter gilt ein Wagen als stehend (Klick darauf = aussteigen)
const VEHICLE_DOOR_TIME := 0.35         # Türmoment: so lange steht der Agent an der Tür, bevor er verschwindet
const VEHICLE_DOOR_REACH := 1.4         # so nah an der Tür zählt er als angekommen
const VEHICLE_PLAYER_SPEED := 11.0      # Tempo des Spielerwagens (~40 km/h; Verkehr fährt 7–10 m/s)
const VEHICLE_SEATS_LONG_FROM := 4.6    # ab dieser Wagenlänge passen 4 statt 2 Leute hinein – nur ohne "seats" in VehicleBuilder.TYPES
const VEHICLE_OCCUPANT_DAMAGE := 0.15   # Anteil des Fahrzeugschadens, den die Insassen abbekommen
const VEHICLE_BURN_WARNING := 0.35      # ab so wenig Panzerung warnt die HUD zum Aussteigen
const VEHICLE_THEFT_NOTORIETY := 2.0    # Aufmerksamkeit fürs Wegnehmen eines normalen Wagens
const VEHICLE_THEFT_NOTORIETY_DUTY := 10.0  # ... eines Einsatzfahrzeugs (Polizei, Krankenwagen, Transporter)
const VEHICLE_RUN_OVER_HURT := 5.0      # Aufmerksamkeit fürs Umfahren einer Person (wie EVENT_HURT)
const VEHICLE_RUN_OVER_KILL := 20.0     # ... wenn sie dabei stirbt (wie EVENT_KILL_CIVILIAN)

# --- Durchsichtige Scheiben, Kabine, Insassen (vehicle_builder.gd, car_occupants.gd) ----------------------------
## Nutzer 2026-10-21: „fenster durchsichtiger, dass ich sehen kann wieviele leute im auto sitzen“. Die SW-Modelle
## bekommen in der Nähe durchsichtige Scheiben (Dach als Rauchglas) und eine dunkle Kabine mit Sitzlehnen; weiter weg
## als CAR_CABIN_RANGE bleibt die alte, opake Karosserie (keine Transparenz, keine Kabine – Bild wie früher).
## CAR_GLASS = false: alles wie vorher (keine Teilung beim Laden). CAR_OCCUPANTS: Insassen-Büsten (car_occupants.gd).
const CAR_GLASS := true
const CAR_CABIN_RANGE := 80.0           # m Kameraabstand; bei Zoom 36 liegt alles im Bild innerhalb von ~68 m
const CAR_OCCUPANTS := true
## GLEICHMÄSSIGER MASSSTAB (Nutzer 2026-10-21: „nicht nur in der höhe sondern gleich überall skallieren“): Streife,
## Limousinen, Taxi/Skycab und Schwebebike werden beim Laden je Modell in x, y und z gleich größer (Faktoren in
## vehicle_builder.CAR_SCALE, 1,17–1,30), damit Insassen in voller Menschengröße darin sitzen. Skaliert wird das Mesh,
## nie ein Knoten; TYPES-Maße, Anbaupunkte, Glas und Sitze folgen. false = Originalgröße (Insassen dann kleiner).
const CAR_SCALE := true
## ABGERUNDETE KAROSSERIEN (Nutzer 2026-10-21: „die autos sind noch echt kantig, bischen abrunden“): vehicle_builder lädt
## NN_name_round.glb (tools/swars_round_vehicles.py, Blender-Fase 12 cm, Hüllbox = Original) statt der kantigen .glb.
## false = überall die Originale. Fehlt eine runde Datei (Schwebebikes, Zelot), bleibt das Original.
const CAR_ROUND := true

# --- Fahrer-Panik, Wenden, Nie-Überfahren (traffic.gd) ---------------------------------
## Autos überfahren niemanden – außer der Fahrer ist wegen einer Schießerei in Panik (combat._alarm,
## Waffentreffer am Wagen, Explosion, Einsturz). Dann fährt er einfach: Figuren halten ihn nicht auf.
## Sitzt ein Agent am Steuer, gibt es statt Panik das "Durchfahren im Gefecht" (CAR_RUSH_TIME): Tempo und
## Route bleiben, aber stehende und laufende Figuren halten ihn nicht mehr auf (kostet Aufmerksamkeit).
const CAR_PANIC_TIME := 8.0             # so lange dauert die Panik nach dem letzten Alarm in der Nähe
const CAR_PANIC_RADIUS_FACTOR := 1.5    # Fahrer hören weiter als Fußgänger: Schuss 16 m -> 24 m, Explosion 36 m
const CAR_PANIC_SPEED := 1.4            # Tempofaktor in Panik (nur auf das Wunschtempo, nie auf max_speed)
const CAR_RUSH_TIME := 8.0              # Agent am Steuer: so lange nach einem Alarm wird durchgefahren
const CAR_UTURN_CHANCE := 0.05          # zufälliges Wenden an einer Kreuzung (nur kurze NPC-Wagen < 5,2 m)
const CAR_TURN_BACK_AFTER := 5.0        # so lange vor einem stehenden Hindernis, dann wird auf der Geraden gewendet

# --- Flugwagen (scripts/vehicles/sky_cars.gd) ---------------------------------------
## Flugwagen parken unten auf Landebuchten (Parkplatz-Blöcke, Platz am Agenten-Start). Agenten steigen ein,
## ein Klick schickt den Wagen senkrecht auf Reiseflughöhe und über das Straßennetz zum Ziel – dort bleibt er
## in der Luft stehen. Gelandet wird NUR, wenn die Insassen aussteigen wollen (Klick auf den eigenen Wagen).
const SKY_CAR_COUNT := 10               # (vorher 18) so viele Flugwagen stehen zu Beginn auf den Buchten
const SKY_SEED_OFFSET := 9811           # eigener Würfel (Modelle, Farben, Buchtenwahl) – die Stadt bleibt gleich
## Wagenmitte im Reiseflug. War 25 m – der Spieler: "autos sollen nicht mehr so hoch fliegen". 10 m liegen in
## den Straßenschluchten: knapp über dem Skywalk (Oberkante 8,4, Wagenunterkante ~9,3) und den Flugstreifen
## (<= 6,85), unter dem Deko-Flugverkehr (12-16 m). Durch die Himmelswerbung (7,8-17,7 m, Projektion ohne
## Kollision) fliegt er hindurch wie der Deko-Verkehr schon immer.
const SKY_CRUISE_ALTITUDE := 10.0
const SKY_LIFTOFF_CLEAR := 10.0         # erst ab dieser Höhe darf der Wagen waagerecht fliegen (Laternen, Skywalk)
const SKY_CRUISE_SPEED := 20.0          # Reisetempo (72 km/h)
const SKY_CORNER_SPEED := 10.0          # Tempo an Knicken im Straßennetz (Radius ~7 m in 20 m breiten Schluchten, vorher 13)
const SKY_ACCEL := 8.0
const SKY_BRAKE := 6.5
const SKY_BRAKE_RULE := 5.2             # Bremsregel v = sqrt(2·a·d) MUSS unter SKY_BRAKE liegen (dropship.gd)
const SKY_TURN_RATE := 1.4              # rad/s
const SKY_BANK_MAX := 0.45              # Kurvenlage – bewusst übertrieben, aus der Vogelperspektive wirkt es sonst nicht
const SKY_CLIMB := 6.0                  # m/s steigen und sinken
const SKY_CORRIDOR := 2.0               # höchstens so weit neben der Straßenmitte (Fassadenschmuck ohne Kollision)
const SKY_PROBE_RADIUS := 2.6           # Kugel für die Sicherheitsprüfung voraus
const SKY_PAD_SIZE := 8.0               # Kantenlänge einer Landebucht
const SKY_LAND_SEARCH := 80.0           # so weit wird beim Aussteigen nach einer freien Bucht/Fläche gesucht
const SKY_LAND_HOLD := 3.0              # Sinkflug hält auf dieser Höhe, solange unter dem Wagen jemand steht
const SKY_RESPAWN := 60.0               # zerstörte Flugwagen stehen nach so vielen Sekunden wieder auf einer Bucht
const SKY_RESPAWN_MIN_DISTANCE := 70.0  # ... und zwar außer Sicht (Kamera und Agenten)
const SKY_SIGNATURE := Color(0.15, 1.0, 0.75)   # EINE Leuchtfarbe für Flugwagen, Buchten und Kartensymbole

# --- Musik ---------------------------------------------------------------------
const MUSIC_TRACKS := [
	"res://audio/music/swars_audio_track_02_mq.mp3",
	"res://audio/music/swars_audio_track_03_mq.mp3",
	"res://audio/music/swars_audio_track_04_mq.mp3",
]
const MUSIC_VOLUME_DB := -16.0    # 0 = volle Lautstärke, -6 dB ≈ halb so laut; leise genug, dass man
                                  # Autos, Drohnen und Schritte darüber hört
const MUSIC_SHUFFLE := false      # true = zufällige Reihenfolge

# --- Soundeffekte --------------------------------------------------------------
const SFX_GO_THERE := "go_there"  # Laufbefehl bestätigt
const SFX_AGENT_SELECTED := "agent_selected"  # Agent ausgewählt (Originalklang „Selected“ aus dem Vorbild)
const SFX_DOOR := "building_door" # Agent betritt oder verlässt ein Gebäude
## VERBINDUNGSAUFBAU VOR DEM SPIEL (scripts/ui/intro_screen.gd). Beides sind Originalklänge aus dem
## Menü des Vorbilds: der Ruf einmal, das Rauschen als Schleife, solange die Stadt entsteht.
## PNG, nicht JPG: Das Bild ist fast durchgehend sehr dunkel, und genau dort erzeugt JPG sichtbare
## Streifen in den Verläufen – auf einem Schirm, der zwölf Sekunden lang steht, fällt das auf.
const INTRO_IMAGE_PATH := "res://assets/ui/intro_bridge.png"
const SFX_DRONE_CONNECT_PATH := "res://audio/sfx/initiating_drone_connection.wav"
const SFX_INTRO_BACKGROUND_PATH := "res://audio/ambience/intro_background.wav"
const INTRO_BACKGROUND_DB := -9.0   # Bett unter dem Ruf: hörbar, aber es soll ihn nicht zudecken

const SFX_WEAPON_HOLSTER_PATH := "res://audio/sfx/weapon_holster.wav"  # Waffe wegstecken (Rechtsklick)
const SFX_WEAPON_DRAW_PATH := "res://audio/sfx/weapon_draw.wav"        # Waffe ziehen (Rechtsklick)
const SFX_GLASS_BREAK_PATH := "res://audio/sfx/glass_break.wav"        # Fensterscheibe zerspringt
const SFX_TARGET_SCAN_PATH := "res://audio/sfx/target_scan.wav"        # Ziel unter der Maus wird gescannt
const SFX_TARGET_SCAN_DB := -4.0                                        # Lautstärke des Scan-Geräuschs
const SFX_DRONE_FLIGHT_PATH := "res://audio/sfx/drone_flight.wav"      # Rotorpfeifen. Wird seit dem Umbau der
                                                                       # Flugstreife zum AUTO nicht mehr gespielt;
                                                                       # sie klingt nach SFX_CAR_HOVER_PATH
const SFX_DRONE_FLIGHT_DB := -7.0                                       # Grundlautstärke der Flugstreife am Ohr der
                                                                        # Kamera. Deutlich über SFX_CAR_HOVER_DB (-15):
                                                                        # sie hängt über einem, nicht neben einem
const SFX_DRONE_FLIGHT_RANGE := 50.0                                    # so weit ist eine Flugstreife zu hören
## Abschuss einer Drohne: heulender Sturz, Knall am Boden, danach brennt das Wrack weiter.
const SFX_DRONE_FALL := "res://audio/sfx/drone_fall.wav"                # Sturzgeräusch (3,0 s), folgt der Drohne
const SFX_DRONE_FALL_DB := 3.0                                          # lauter als der Rotor: der Sturz ist das Ereignis
const SFX_DRONE_FALL_RANGE := 90.0                                      # weiter hörbar als der Rotor (50 m)
const SFX_CAR_HOVER_PATH := "res://audio/sfx/car_hover.wav"            # Schwebegeräusch der Autos (Schleife)
const SFX_CAR_HOVER_DB := -15.0                                         # leise: zwölf wache Autos laufen gleichzeitig
const SFX_CAR_HOVER_RANGE := 40.0                                       # so weit ist ein Auto zu hören
## Schreie: Passanten schreien, wenn sie in Panik wegrennen (Schüsse, Explosionen, gezogene Waffe, Diebstahl)
const SFX_SCREAM_FEMALE := "res://audio/sfx/scream_female.wav"
const SFX_SCREAM_MALE := "res://audio/sfx/scream_male.wav"
## SCHREIE EINES BRENNENDEN MENSCHEN (Originaltöne, audio/sfx). Sie laufen nicht in einer Schleife, sondern
## werden alle BURN_SCREAM_INTERVAL Sekunden an der JEWEILIGEN Position der Figur neu angestoßen – dadurch
## wandert der Schrei mit ihr, ohne dass es dafür einen eigenen Sprecher-Knoten je Figur braucht.
const SFX_SCREAM_BURN_MALE := "res://audio/sfx/scream_burn_male.wav"
const SFX_SCREAM_BURN_FEMALE := "res://audio/sfx/scream_burn_female.wav"
const BURN_SCREAM_INTERVAL := 1.9   # Länge der Aufnahmen: 1,75 s / 1,58 s
## Mindestabstand zwischen ZWEI Schreien in der ganzen Stadt. Ohne ihn belegt eine Gruppe, die von einem
## Flammenwerfer erwischt wird, in einem Frame alle zwanzig Weltstimmen (sound_effects.WORLD_VOICES) und
## der Rest des Gefechts verstummt.
const SCREAM_MIN_GAP := 0.3
## FEUERTOD (siehe combat._update_burning). 4,5 s sind lang genug, dass die Figur aus dem Bild in die Menge
## rennt, und kurz genug, dass sie nicht durch die halbe Stadt läuft. 0 schaltet den Lauf ab: Dann fällt sie
## wieder in dem Augenblick um, in dem das Feuer sie umbringt.
const BURN_DAMAGE_PER_SECOND := 12.0
const BURN_DEATH_RUN := 4.5
const BURN_RUN_REPANIC := 1.1   # so oft schlägt sie dabei einen Haken
const SFX_SCREAM_DB := -6.0
const SCREAM_COOLDOWN := 9.0      # so lange schreit dieselbe Person nicht erneut
const SCREAM_MAX_PER_SECOND := 3  # damit eine fliehende Menge nicht als Chor schreit
## Gebäudeeinsturz: das Grollen läuft während des Sturzes, der zweite Klang schlägt beim Aufprall auf
const SFX_THUNDER := "res://audio/sfx/thunder.wav"                   # Donner (naher Einschlag, 3,7 s)
const SFX_BUILDING_COLLAPSE := "res://audio/sfx/building_collapse.wav"
const SFX_BUILDING_COLLAPSE_END := "res://audio/sfx/building_collapse_end.wav"
const SFX_COLLAPSE_DB := 4.0      # ein einstürzendes Hochhaus ist das lauteste Ereignis im Spiel
const SFX_VISION_SWITCH := "vision_switch"  # Umschalten Normal/Röntgen/Infrarot
## Schmerzensschreie beim Verletzen, zufällig einer passend zum Geschlecht der Figur
const SFX_HURT_MALE := ["shot_man_1", "shot_man_2", "shot_man_3", "shot_man_4", "shot_man_5"]
const SFX_HURT_FEMALE := ["shot_woman_1", "shot_woman_2"]
## Polizei-Durchsagen bei Kontrollen, zufällig eine davon
const SFX_POLICE := ["police_0", "police_1", "police_2", "police_3", "police_9"]
## Waffe fällt zu Boden (abgelegt, aus der Hand eines Gefallenen, ausgelegtes Lager).
const SFX_WEAPON_DROP := "res://audio/sfx/weapon_drop.wav"
## Waffe vom Boden aufgenommen.
const SFX_WEAPON_TAKE := "res://audio/sfx/weapon_take.wav"
## Rauchgranate (Betäubungsgas) geht los: Knall und Zischen, ~5,9 s (vom Nutzer geliefert, 2026-09-25).
const SFX_SMOKE_GRENADE := "res://audio/sfx/combat/smoke_grenade.mp3"
## Der Strahl der Müllabfuhr.
const SFX_BEAM := "res://audio/sfx/combat/time_machine.wav"
## Alle Polizei-Durchsagen der Stadt teilen sich EINE Bremse (sound_effects.play_police_at). Sie kommen aus
## fünf Systemen – Kontrollen, Warnungen, Streifenwagen, Drohnen und dem Tatort-Einsatz –, und jedes für
## sich ist sparsam. Ohne die gemeinsame Pause redet die Polizei ununterbrochen.
const POLICE_VOICE_PAUSE := 9.0
const SOUND_EFFECTS := {
	SFX_GO_THERE: "res://audio/sfx/go_there.wav",
	SFX_AGENT_SELECTED: "res://audio/sfx/agent_selected.wav",
	SFX_DOOR: "res://audio/sfx/building_door.wav",
	SFX_VISION_SWITCH: "res://audio/sfx/vision_switch.wav",
	"shot_man_1": "res://audio/sfx/shot_man_1.wav",
	"shot_man_2": "res://audio/sfx/shot_man_2.wav",
	"shot_man_3": "res://audio/sfx/shot_man_3.wav",
	"shot_man_4": "res://audio/sfx/shot_man_4.wav",
	"shot_man_5": "res://audio/sfx/shot_man_5.wav",
	"shot_woman_1": "res://audio/sfx/shot_woman_1.wav",
	"shot_woman_2": "res://audio/sfx/shot_woman_2.wav",
	"police_0": "res://audio/sfx/police_0.wav",
	"police_1": "res://audio/sfx/police_1.wav",
	"police_2": "res://audio/sfx/police_2.wav",
	"police_3": "res://audio/sfx/police_3.wav",
	"police_9": "res://audio/sfx/police_9.wav",
}
const SFX_VOLUME_DB := 0.0

# --- Umgebungsgeräusche (Endlosschleifen) ------------------------------------------
const AMBIENT_CITY := "res://audio/ambience/city_rumor.wav"  # Grundrauschen der Stadt
const AMBIENT_RAIN := "res://audio/ambience/rain.wav"        # Lautstärke folgt der Regenstärke
const AMBIENT_CITY_VOLUME_DB := -10.0
const AMBIENT_RAIN_VOLUME_DB := -8.0

# --- Wetter (Zeiten in Sekunden, jeweils zufällig zwischen x und y) --------------------
const WEATHER_RAIN_DURATION := Vector2(60.0, 150.0)  # so lange regnet es am Stück
const WEATHER_DRY_DURATION := Vector2(40.0, 110.0)   # so lange bleibt es trocken
const WEATHER_FOG_BANKS := 3                         # gleichzeitig mögliche Nebelbänke (0 = aus)
## Gewitter: Bei kräftigem Regen zuckt das MONDLICHT kurz hoch – also das Licht, das ohnehin schon da
## ist und als einziges Schatten wirft. Kein neues Licht, keine neue Geometrie. Weil der Mond die
## Schatten der ganzen Stadt wirft, schlägt der Blitz sofort durch bis auf die Straße.
const LIGHTNING := true
const LIGHTNING_PAUSE := Vector2(20.0, 60.0)         # Sekunden zwischen zwei Blitzen bei vollem Regen
## DER BLITZ MACHT KURZ DIE GANZE STADT HELL. Dafür braucht es drei Hebel gleichzeitig – mit einem
## allein sieht man nur einen helleren Mond:
##   ENERGY   das Mondlicht. Gerichtet, und das EINZIGE Licht der Stadt, das Schatten wirft – daher
##            kommen die harten Schlagschatten, die den Blitz erst erkennbar machen.
##   AMBIENT  das Umgebungslicht. Hellt auch die Flächen auf, die vom Mond wegzeigen; ohne das bleibt
##            die halbe Stadt schwarz und es wirkt wie ein Scheinwerfer, nicht wie ein Blitz.
##   FOG      das Streulicht des Mondes im volumetrischen Nebel. Dadurch leuchtet die LUFT auf, und
##            mit ihr der Regen – der Teil, der es teuer aussehen lässt.
## Alle drei laufen auf derselben Kurve: sofort voll da, zwei bis drei Zuckungen, schnell weg.
## Dass große Flächen dabei nach AgX ins Weiß kippen, ist hier ausnahmsweise erwünscht – aber nur
## für den Bruchteil einer Sekunde.
const LIGHTNING_ENERGY := 9.0                        # Aufschlag auf das Mondlicht (Grundwert 0,45)
const LIGHTNING_AMBIENT := 1.5                       # Aufschlag auf das Umgebungslicht (Grundwert 0,28)
const LIGHTNING_FOG := 6.0                           # Aufschlag auf das Streulicht im Nebel
const LIGHTNING_SHEET := 0.45                        # Stärke des Wetterleuchtens ohne Einschlag
const LIGHTNING_TIME := 0.7                          # so lange dauert das Aufleuchten mit seinen Zuckungen
const LIGHTNING_BOLT_TIME := 0.5                     # so lange steht der Blitz selbst im Bild
## Ein Teil der Blitze schlägt sichtbar ein: gezackter Blitz vom Himmel auf ein Dach oder die Straße,
## kurzes grelles Licht am Einschlag, danach der Donner. Der Rest ist Wetterleuchten – nur der Schein
## am Himmel und fernes Grollen. Beides zusammen wirkt wie ein echtes Gewitter; lauter Einschläge
## direkt vor der Nase wären nach zwei Minuten lästig.
const LIGHTNING_STRIKE_CHANCE := 0.45                # Anteil sichtbarer Einschläge
## Der Einschlag muss INS BILD. Bei Zoom 45 zeigt die Kamera rund 30 m um den Pivot; ein Blitz 100 m
## weiter ist zwar da, aber niemand sieht ihn. Deshalb nah, und in Blickrichtung versetzt – dort ist
## auch nach oben am meisten Platz im Bild (siehe die Rechnung zur Kamerahöhe in dropship.gd).
## NACHGERECHNET für Zoom 45: Die Kamera steht 34,5 m hoch und 29 m hinter dem Pivot, ihr Bildausschnitt
## reicht am Boden von 16 m VOR bis 31 m HINTER den Pivot. Nach oben ist es noch enger – senkrecht über
## dem Pivot sind 17,8 m sichtbar, 20 m dahinter nur noch gut 6 m. Ein Einschlag 45 m entfernt liegt
## also komplett außerhalb des Bildes, und ein 70 m hoher Blitz ist ohnehin nur unten zu sehen.
## Deshalb: nah am Pivot einschlagen lassen. Der Rest des Blitzes läuft oben aus dem Bild – genau so,
## wie ein Blitz aussehen soll.
## Der Einschlag gehört in die UNTERE Bildhälfte, also zur Kamera hin oder seitlich – nur dort ist über
## ihm noch Platz für den Blitz. Schlägt er weiter vorn ein, liegt der Einschlag schon am oberen Rand
## und vom Blitz sieht man nur einen Stummel.
const LIGHTNING_STRIKE_RANGE := Vector2(8.0, 20.0)   # Abstand des Einschlags zum Kamera-Pivot
const LIGHTNING_STRIKE_SPREAD := 95.0                # Streuung um die Richtung ZUR Kamera in Grad
const LIGHTNING_HEIGHT := 70.0                       # so weit über dem Einschlag beginnt der Blitz
const LIGHTNING_WIDTH := 0.5                         # Breite des Hauptastes in Metern
const LIGHTNING_KINK := 7.0                          # seitlicher Ausschlag der Knicke in Metern
const LIGHTNING_FORKS := 3                           # abzweigende Äste, die in der Luft enden
## Das Licht am Einschlag muss KLEIN bleiben: Auf nassem Asphalt mit niedriger Rauheit brannte eine
## Energie von 34 bei 46 m Radius einen weißen Teller von 20 m Durchmesser in den Platz, in dem der
## Blitz selbst verschwand. Es soll den Einschlag betonen, nicht das Bild übernehmen.
const LIGHTNING_LIGHT_ENERGY := 11.0                 # Licht am Einschlagpunkt (ein Licht, 0,5 s lang)
const LIGHTNING_LIGHT_RANGE := 24.0
## Donner. Die Verzögerung ist die Laufzeit des Schalls – sie macht die Entfernung des Blitzes hörbar
## und ist der Grund, warum ein Gewitter überhaupt als Gewitter wahrgenommen wird.
## Die Aufnahme ist ein NAHER Einschlag. Entfernung wird über Tonhöhe und Lautstärke gemacht: tiefer
## gespielt klingt der Donner dumpfer und läuft länger aus – derselbe Trick wie beim Gebäudeeinsturz.
const THUNDER_SPEED := 340.0                         # m/s
const THUNDER_DB := -1.0                             # Lautstärke des nahen Donners
const THUNDER_FAR_DB := -16.0                        # Abschlag beim fernsten Grollen
const THUNDER_PITCH := Vector2(1.05, 0.70)           # Tonhöhe nah -> fern
const THUNDER_DISTANT := Vector2(200.0, 700.0)       # angenommene Entfernung beim Wetterleuchten
const WEATHER_FOG_HOLD := Vector2(40.0, 90.0)        # so lange hängt eine Nebelbank über der Stadt
const WEATHER_FOG_PAUSE := Vector2(30.0, 120.0)      # Pause, bis dieselbe Bank wieder aufzieht
const WEATHER_FOG_DENSITY := Vector2(1.2, 2.2)       # Dichte einer Nebelbank
## Regen prallt an Dächern, Vordächern, Autos und der Straße ab, statt durch alles hindurchzufallen.
## Dafür zeichnet ein Höhenfeld die Umgebung der Kamera von oben ab – aber nur, wenn es SICH BEWEGT.
## Darum hängt es nicht an der Kamera, sondern rastet auf ein grobes Gitter ein (weather.gd FIELD_STEP):
## statt in jedem Bild wird es nur alle paar Sekunden einmal neu gezeichnet.
const RAIN_COLLISION := true
const RAIN_SPLASHES := true                          # Spritzer beim Aufprall (braucht RAIN_COLLISION)
## REGEN NIMMT LICHT AN (Regennacht Teil 1, 2026-11-12; scripts/effects/rain.gd, shaders/rain_drop.gdshader).
## Vorher waren Tropfen und Spritzer ungeschattet und überall gleich blau. Jetzt streuen sie das Licht der Lichter um
## sich: Laternen, Neon-Rundumlichter, LED-Wand-Projektor, Scheinwerfer, Mündungs- und Explosionslicht, Blitz (über den
## Mond). Im Dunkeln bleibt die alte Grundfarbe. KEIN neues Licht, nur ein eigener Shader. false = altes Material.
## SW2_RAIN_LIT=0/1 schlägt den Schalter (Vergleichsläufe).
const RAIN_LIT := true
## Stärke des angenommenen Lichts. Laternen (Energie 10) laufen damit ohnehin in den Deckel; der Wert entscheidet, wie hell
## der Regen um die schwachen Neonlichter (Energie 1,2 bis 3) und im Scheinwerfer (4) wird.
const RAIN_LIT_GAIN := 2.8
## Fuß der Kurve: Licht, das am Ort des Tropfens schwächer ist als dieser Wert, zählt kaum (x -> x * x / (x + Wert), je Licht).
## Ohne ihn lag um jede Warnleuchte (Energie 4, 11 m) eine Glocke aus Hunderten matter Streifen und vor einem blassblauen
## Schild eine weiße Wolke (Probebilder) – viel Fläche, wenig Licht, „zu laut“. 0 = aus.
const RAIN_LIT_TOE := 1.2
const RAIN_LIT_FORWARD := 1.0                        # Zuschlag bei Gegenlicht (Kamera schaut durch den Tropfen zur Lampe)
## Weicher Deckel auf den stärksten Farbkanal (die Farbe bleibt). Mit der Deckkraft der Tropfen (0,22) kommt höchstens
## 0,22 x (Grundfarbe + Deckel) aufs Bild – unter GLOW_THRESHOLD 1,6, sonst blühte der Regen zum weißen Schleier.
const RAIN_LIT_CAP := 3.0
## Anteil des gerichteten Lichts beim BLITZ. Der Mond selbst (Stärke 0,31) zählt nicht (Schwelle im Shader, moon_floor 0,8):
## Er scheint überall, damit wäre der Regen im ganzen Bild heller. Erst der Blitz (Mond + LIGHTNING_ENERGY) lässt ihn aufleuchten.
const RAIN_LIT_MOON := 0.1
## LICHTREGEN (braucht RAIN_LIT): zweite, dichte Lage Tropfen dicht über der Straße, die NUR im Licht sichtbar ist
## (additiv, ohne Eigenfarbe – shaders/rain_veil.gdshader). Die 3000 sichtbaren Tropfen sind für einen Schleier unter
## einer Laterne zu dünn gesät (im Kegel im Mittel anderthalb – im Probebild war „nimmt Licht an“ allein nicht zu sehen);
## im Dunkeln bleibt der Regen damit so leise wie vorher. Läuft ganz auf der GPU (ein Partikelknoten, ein Draw Call).
const RAIN_VEIL := true
const RAIN_VEIL_AMOUNT := 18000                      # Tropfen im Feld vor der Kamera (84 x 60 m, RAIN_VEIL_HEIGHT hoch): rund 25 im Kegel einer Laterne
const RAIN_VEIL_HEIGHT := 14.0                       # so hoch über dem BODEN unter dem Pivot entsteht der Lichtregen (Laternen 3,8 m, Reklamen, LED-Wände)
## So weit UNTER den Boden unter dem Pivot fällt der Lichtregen noch (Gelände: Laternen hangabwärts stehen tiefer; auf ebener
## Karte endet er ohnehin am Boden). Die Tropfenzahl wächst im selben Verhältnis mit (rain.build_veil), die Dichte bleibt.
const RAIN_VEIL_REACH := 4.0
const RAIN_VEIL_ALPHA := 0.22                        # Anteil, mit dem sein Licht aufs Bild addiert wird (wie die Deckkraft der Tropfen)
const RAIN_VEIL_GAIN := 1.0                          # Lichtstärke relativ zu RAIN_LIT_GAIN
const RAIN_VEIL_WIDTH := 0.013                       # Maße eines Tropfens (wie der Regen)
const RAIN_VEIL_LENGTH := 1.1
## Herausgezoomt: Ab RAIN_VEIL_THIN_REF Metern zur Kamera wird ein Tropfen des Lichtregens breiter gezeichnet (im Bild bleibt er
## damit so breit wie bei Zoom 36, sonst ist er bei Zoom 60 ein Viertel Bildpunkt und der Schleier weg; 0 = aus). Und das Feld
## wächst mit dem Zoom: bei Zoom RAIN_VEIL_ZOOM_REF die Grundgröße, höchstens RAIN_VEIL_ZOOM_MAX-fach (die Dichte sinkt dabei).
const RAIN_VEIL_THIN_REF := 36.0
const RAIN_VEIL_ZOOM_REF := 36.0
const RAIN_VEIL_ZOOM_MAX := 1.8

## Neon-Palette für Leuchtreklamen, Laternen und Fenster.
const NEON_COLORS := [
	Color(0.0, 0.85, 1.0),   # Cyan
	Color(1.0, 0.1, 0.65),   # Magenta
	Color(1.0, 0.55, 0.1),   # Amber
	Color(0.55, 0.3, 1.0),   # Violett
	Color(0.2, 1.0, 0.45),   # Grün
]

## Schilder und Bildschirme: Englisch und Japanisch gemischt (futuristisches Neo-Tokio).
const SIGN_TEXTS := [
	"CYBERSMART", "DATANET", "EUROCORP", "NEURO-LINK",
	"SIMULATED REALITY", "ZERO-G HOTEL", "CHROME CLINIC", "DREAMWARE",
	"電脳街",          # Cyber-Viertel
	"義体クリニック",  # Klinik für Körperprothesen
	"無重力ホテル",    # Schwerelos-Hotel
	"記憶屋",          # Erinnerungs-Laden
	"ネオ東京",        # Neo-Tokio
	"新時代",          # Neue Ära
	"夢を買え",        # Kauf Träume
	"合成酒場",        # Bar mit synthetischem Alkohol
]

## Kurze Wörter für senkrechte Ausleger-Schilder (Zeichen werden untereinander gestapelt).
const BLADE_TEXTS := [
	"ホテル",      # Hotel
	"ラーメン",    # Ramen
	"カラオケ",    # Karaoke
	"居酒屋",      # Kneipe
	"寿司",        # Sushi
	"薬局",        # Apotheke
	"電脳",        # Cyber
	"義体",        # Prothesen
	"営業中",      # Geöffnet
	"二十四時間",  # 24 Stunden
	"麻雀",        # Mahjong
	"占い",        # Wahrsagerei
	"BAR", "24H", "CLUB", "HOTEL",
]

## Japanische Systemschriften (Windows zuerst). Fehlt alles, nutzt Godot seine Standardschrift.
const JAPANESE_FONTS := ["Yu Gothic UI", "Yu Gothic", "Meiryo", "MS Gothic", "Noto Sans CJK JP", "Noto Sans JP"]

# --- Agenten -------------------------------------------------------------------
const SQUAD_SIZE := 4
const AGENT_WEAPONS := ["minigun", "uzi", "pulse_laser", "flamer"]  # IDs aus scripts/data/weapons.gd
const SHOW_AGENT_PATHS := true   # Wegstrecke laufender Agenten als leuchtende Linie zum Ziel
const AGENT_SPEED := 6.0
const AGENT_RADIUS := 0.4
const AGENT_HEIGHT := 1.8
const AGENT_TURN_SPEED := 12.0
## Automatischer Nahscan: Die Implantate der Agenten erfassen Figuren und Autos von selbst, sobald ein Agent
## nah genug herangeht (agent_scanner.gd). Mit der Maus scannt man weiterhin über jede Entfernung und schneller.
const SCAN_AUTO_RANGE := 2.0      # Umkreis um jeden Agenten, in dem automatisch gescannt wird (Nutzer 2026-10-12: „auch meine
                                  # Scanner arbeiten bei 2 Meter“ – vorher 9; das EYES-Implantat legt weiter +2/+4/+6 m drauf)
const SCAN_AUTO_TIME := 2.2       # Dauer eines automatischen Scans in Sekunden (Maus: 1,6 s)

# --- Passanten -----------------------------------------------------------------
## Gemessen (RTX 3090, VSync aus, Kamera am Startpunkt): Jede WACHE Figur kostet rund 0,26 ms Bildzeit,
## und im Wachradius steht bei 400 etwa jede 13. Figur – also 30 statt 21 gleichzeitig. Das sind 55 FPS
## statt 64. Bezahlt wird das aus der Ersparnis der Minikarte (minimap.REDRAW_HZ, +9 FPS): Gegenüber dem
## Stand davor (300 Figuren, Karte in jedem Bild: 55 FPS) kostet ein Drittel mehr Stadtbevölkerung nichts.
## Wer weiter hochgeht, zahlt voll: 480 Figuren waren 50 FPS.
const NPC_COUNT := 320            # Passanten in der ganzen Stadt (11 x 11 Blöcke à 66 m; vorher 600 auf 15 x 15); weit weg ruhen sie
const HOSTESS_COUNT := 32         # (vorher 60) zusätzlich: Hostessen, die im Vergnügungsviertel vor den Häusern stehen
# Polizeikontrollen (police_patrol.gd)
const POLICE_CHECK_RADIUS := 14.0             # so weit schaut sich ein Polizist nach Opfern um
const POLICE_CHECK_CHANCE := 0.08             # Wahrscheinlichkeit pro halbe Sekunde für einen freien Polizisten
const POLICE_COOLDOWN := Vector2(10.0, 25.0)  # Pause eines Polizisten nach einer Kontrolle
const POLICE_SHOVE_CHANCE := 0.35             # Anteil der Kontrollen, die mit einem Stoß zu Boden enden
const POLICE_CAR_SCAN_RANGE := 12.0           # Polizeiautos scannen Passanten bis zu dieser Entfernung
const POLICE_CAR_COOLDOWN := Vector2(3.0, 8.0) # Pause eines Polizeiautos zwischen zwei Scans
## POLIZEI SCANNT AGENTEN (Wunsch 2026-09-26): Auch ein unauffälliger Agent – Waffe weggesteckt, Stufe 0 – wird
## kontrolliert, nur seltener als ein auffälliger. Trägt er eine erkennbare Waffe, ist er danach GESUCHT
## (notoriety.police_scan); mit dem Molecular Dissolver oder leerer Hand bleibt er sauber.
const POLICE_AGENT_SCAN_CHANCE := 0.2          # je Such-Takt (0,5 s): Streife/Streifenwagen/Drohne nimmt einen unauffälligen Agenten
const POLICE_AGENT_SCAN_COOLDOWN := 35.0       # so lange wird derselbe Agent danach nicht wieder kontrolliert
const NPC_SPEED := 2.2

# --- Polizeieinsatz an einem Tatort (police_response.gd) --------------------------
## Schüsse und Explosionen heizen die STELLE auf, an der sie passieren – gleich, wer schießt (Agenten,
## Punks, Miliz). Überschreitet eine Stelle die erste Schwelle, rückt die Polizei an; heizt sie weiter
## auf, kommen mehr Beamte, Streifenwagen und Drohnen dazu. Ohne neue Schüsse kühlt sie ab, die Beamten
## untersuchen den Tatort noch eine Weile mit dem Spurenlaser und rücken dann ab.
const RESPONSE_SHOT_HEAT := 1.0            # ein gemeldeter Schuss (combat meldet je Waffe höchstens alle 0,5 s)
const RESPONSE_KILL_HEAT := 3.0            # ein Toter an der Stelle
const RESPONSE_BLAST_HEAT := 9.0           # eine Explosion: allein schon über der zweiten Schwelle
const RESPONSE_COOL := 1.1                 # Abkühlung je Sekunde (ein einzelnes Dauerfeuer heizt mit 2,0/s)
const RESPONSE_HEAT_MAX := 26.0
const RESPONSE_STAGE_HEAT := [3.0, 8.0, 16.0]   # Schwellen für Streife / Einsatz / Großeinsatz
const RESPONSE_STAGE_NAMES := ["", "PATROL", "POLICE RESPONSE", "MAJOR RESPONSE"]
const RESPONSE_COLORS := [Color(0.35, 0.65, 1.0), Color(0.35, 0.65, 1.0), Color(0.45, 0.8, 1.0),
	Color(0.65, 0.9, 1.0)]   # Farbe der HUD-Meldung je Stufe (Polizeiblau, nach oben heller)
const RESPONSE_MERGE_RANGE := 16.0         # so nah beieinander gehören zwei Schüsse zur selben Stelle
const RESPONSE_CLEAR_TIME := 15.0          # so lange ohne Schuss, dann gilt der Tatort als abgekühlt
const RESPONSE_MAX_SPOTS := 3              # mehr gleichzeitige Tatorte verwaltet die Stadt nicht
const RESPONSE_OFFICERS := [0, 2, 4, 7]    # Beamte je Stufe (Index 0 = kein Einsatz)
const RESPONSE_CARS := [0, 1, 2, 3]        # Streifenwagen je Stufe (es gibt nur rund 10 in der Stadt,
                                           # und stehende Wagen stauen den Verkehr)
const RESPONSE_OFFICER_RANGE := [0.0, 55.0, 85.0, 130.0]  # so weit her kommen die Beamten
const RESPONSE_CAR_RANGE := [0.0, 90.0, 150.0, 210.0]     # ... und die Streifenwagen (sie sind schneller)
const RESPONSE_DRONE_RANGE := [0.0, 0.0, 95.0, 160.0]     # ab Stufe 2 werden Drohnen umgelenkt
const RESPONSE_RUN_SPEED := 1.6            # Tempo der anrückenden Beamten (im Gefecht: 1,5)
const RESPONSE_ARRIVE := 2.0               # so nah an seinem Platz gilt ein Beamter als angekommen
const RESPONSE_RING := 3.4                 # Radius, auf dem sich die Beamten um den Tatort verteilen
const RESPONSE_SEARCH_TIME := 25.0         # so lange untersuchen sie die abgekühlte Stelle noch
const RESPONSE_SCAN_TIME := 5.0            # Dauer einer Spurensuche mit dem Laser
const RESPONSE_SCANS_MAX := 2              # so viele Spurensuch-Laser gleichzeitig (Drohnen: ebenfalls 2)
const RESPONSE_CALL_PAUSE := 3.0           # Pause zwischen zwei Nachforderungen
const RESPONSE_WAKE := 25.0                # so lange bleiben angeforderte Kräfte mindestens wach

# --- Fliegende Polizeidrohnen (police_drones.gd) ------------------------------------
const POLICE_DRONE_COUNT := 8                       # (vorher 14) Drohnen über der ganzen Stadt; weit weg ruhen sie
## Größe der Flugstreife. Sie ist seit dem Umbau ein echter Streifenwagen (SW-Modell 4,6 x 2,22 x 1,0 m) und braucht
## darum keine Vergrößerung mehr – die alte Drohne war nur 1,3 m lang und bei Zoom 45 kaum 12 Pixel breit.
## Der Faktor bleibt als Stellschraube stehen und wirkt NUR auf den Wagen; Scanner, Scheinwerferkegel,
## Waffe und Trefferzone hängen unskaliert am Knoten. Wer ihn dreht, muss CAR_LIFT und HIT_RADIUS in
## police_drones.gd mitdrehen.
const POLICE_DRONE_SCALE := 1.0
const POLICE_DRONE_ALTITUDE := 5.8                  # Flughöhe der Wagenmitte = knapp zwei Stockwerke (3,0 m je
                                                    # Geschoss); darüber hängt der Skywalk (7,0 m).
                                                    # War 6,2, solange hier eine 0,6 m hohe Drohne flog. Der Wagen
                                                    # ist mit Leuchtbalken knapp 1,0 m hoch und legt sich in
                                                    # der Kurve schräg (BANK_MAX):
                                                    # 5,8 + 0,13 Wippen + 0,49 halbe Höhe + 0,24 Schräglage = 6,66 m
const POLICE_DRONE_SPEED := Vector2(5.0, 7.0)       # Patrouillentempo in m/s, je Drohne fest (fliegende Autos: 8–15)
const POLICE_DRONE_LANE_OFFSET := LANE_OFFSET       # Abstand von der Straßenmitte, rechts der Flugrichtung: über der
                                                    # Spurmitte des Bodenverkehrs (Fahrbahn 9 m, 2,25; bei 6 m waren es
                                                    # 1,55) – so fliegen Gegenläufer mit 1,6 m Luft aneinander vorbei.
                                                    # Freie Karten: je Strich (freeform_flight_net.build).
                                                    # War 1,2; die Flugstreife ist seit 2026-10-21 × 1,30 skaliert
                                                    # (2,89 m breit, CAR_SCALE): mit 1,2 überdeckten sich zwei
                                                    # Gegenläufer um 0,48 m (scale_plan §2.5)
const POLICE_DRONE_SKYWALK_LANE := 0                # Spurindex der Nord-Süd-Straße mit dem Skywalk (x = BLOCK_SPACING/2):
                                                    # Deck bei 7 m, Pfeiler auf jeder Kreuzung -> für Drohnen gesperrt
const POLICE_DRONE_VIEW_RANGE := 140.0              # Sichtweite der Drohnenteile; selbst gesetzt, damit
                                                    # level_of_detail.gd sie nicht auf 80 m kürzt (Drohne zerfiele)
const POLICE_DRONE_SCAN_RANGE := 10.0               # so weit scannt eine Drohne waagerecht (schräg also bis 11,8 m)
const POLICE_DRONE_SCAN_TIME := 2.6                 # Dauer eines Drohnen-Scans (Fußpolizei 4,5 / Streifenwagen 3,0)
const POLICE_DRONE_SCAN_PAUSE := Vector2(5.0, 11.0) # Pause einer Drohne zwischen zwei Scans
const POLICE_DRONE_SCANS_MAX := 2                   # so viele Drohnen-Scanlaser gleichzeitig in der ganzen Stadt
## Suchscheinwerfer: Die Drohne leuchtet den Boden unter sich ab und hält das Licht auf der Person, die sie scannt.
const POLICE_DRONE_BEAM_ENERGY := 5.0               # Lichtstärke des Kegels (Straßenlaterne 10, Suchscheinwerfer 40)
const POLICE_DRONE_BEAM_ANGLE := 12.0               # halber Öffnungswinkel: bei 6 m Höhe ein Lichtfleck von 2,6 m
const POLICE_DRONE_BEAM_SCAN := 1.7                 # Faktor, um den der Kegel beim Scannen heller wird
## Blaulicht: läuft NUR im Einsatz (Scannen, Gefecht). Ein Licht je Drohne, seine Farbe wechselt mit dem
## Takt zwischen Blau und Rot – zwei Lichter wären doppelt so teuer und man sähe keinen Unterschied.
const POLICE_DRONE_BEACON_ENERGY := 10.0            # Blitz auf Asphalt und Fassaden (Straßenlaterne 10);
                                                    # gemessen: darunter hebt sich der Boden um unter 10 % auf
const POLICE_DRONE_BEACON_RANGE := 13.0             # deckt aus 6,2 m Flughöhe die ganze Fahrbahnbreite ab
## Flugunruhe: Drohnen hängen nicht starr in der Luft, sie korrigieren dauernd (Wippen, Schlingern, Böen).
const POLICE_DRONE_WOBBLE := 1.0                    # Gesamtstärke der Unruhe (0 = ruhig wie auf Schienen)
const POLICE_DRONE_GUST := Vector2(2.5, 7.0)        # Abstand zwischen zwei Böen in Sekunden
## Gefecht: Die Drohne bleibt nicht über dem Ziel stehen, sie pendelt im Straßenkorridor an ihm vorbei und
## schießt dabei aus jedem Winkel. Ein echter Kreis würde sie über die Häuser tragen – dort darf sie nicht hin.
const POLICE_DRONE_ORBIT_RADIUS := 9.0              # so weit fliegt sie am Ziel vorbei, bevor sie umdreht
const POLICE_DRONE_ORBIT_SPEED := 4.2               # Tempo beim Umkreisen (Streifenflug 5–7 m/s)
const POLICE_DRONE_ORBIT_SWAY := 0.22               # seitliches Ausschwenken im Korridor (rad)
                                                    # (jeder Laser baut sein Mesh jeden Frame neu)
const POLICE_DRONE_RANGE := 26.0                    # Schussweite des Pulslasers (Streifenwagen 24, Fußpolizei 28)
const POLICE_DRONE_HEALTH := 150.0                  # Panzerung. War 45, also zwei Pulslaser-Treffer (Schaden 28) –
                                                    # eine Drohne war ein Wegwerfziel. Jetzt sind es sechs Treffer,
                                                    # 22 Uzi-Schüsse oder rund anderthalb Sekunden Minigun
## EINGREIFEN. Die Drohne ist kein Beobachter mehr, der zufällig in Schussweite gerät: Sie sucht sich ihr Ziel
## auf Sichtweite, fliegt hin und schießt ernsthaft. Heckenschützen an Fenstern und auf Dächern (lookouts.gd)
## sind ihr eigentlicher Auftrag – die erkennt sie weiter und bekämpft sie härter als alles andere.
const POLICE_DRONE_SIGHT := 38.0                    # so weit sucht sie sich ein Ziel (vorher = Schussweite, 16 m)
const POLICE_DRONE_SNIPER_SIGHT := 60.0             # ... und so weit Heckenschützen in den Hochhäusern
const POLICE_DRONE_STAGE := 1                       # ab dieser Fahndungsstufe greift sie einen Agenten an (war 2 bzw. 3)
const POLICE_DRONE_DAMAGE := 0.45                   # Schadensfaktor der Bordwaffe: aus 28 werden 12,6 je Impuls
                                                    # (war 0.18, also 5,0 – ein Nadelstich)
const POLICE_DRONE_DAMAGE_SNIPER := 2.2             # Faktor OBENDRAUF gegen Heckenschützen: 27,7 je Impuls, ein
                                                    # Posten (LOOKOUT_HEALTH 55) liegt damit nach zwei Treffern
const POLICE_DRONE_LOSE_TIME := 9.0                 # so lange sucht sie ohne Sicht weiter, bevor sie die Route fortsetzt
## KEINE FESTE FLUGHÖHE MEHR. Im Streifenflug hängt sie weiter auf POLICE_DRONE_ALTITUDE (darüber Skywalk und
## Himmelswerbung), im Gefecht steigt sie auf die Höhe ihres Ziels – vor das Fenster im 5. OG, über die
## Dachkante. Dabei darf sie den Straßenkorridor verlassen; damit sie nicht in einer Wand landet, wird jede
## Bewegung mit einer Kugelabfrage geprüft (police_drones._platz_frei).
const POLICE_DRONE_ALTITUDE_MAX := 46.0             # so hoch steigt sie höchstens
const POLICE_DRONE_CLIMB := 9.0                     # Steig- und Sinkgeschwindigkeit in m/s
const POLICE_DRONE_BODY_RADIUS := 3.35              # Kugel für die Freiraumprüfung. Der Wagen misst skaliert (#08 × 1,30)
                                                    # 5,98 x 2,89 m, seine halbe Diagonale ist 3,32 m – alles darunter
                                                    # ließe ihn im Gefecht (Breitseite quer) mit Nase oder Heck in einer
                                                    # Fassade stecken (vorher 2,6 für 4,6 x 2,22 m)
const POLICE_DRONE_TARGET_LIFT := 1.2               # so weit über dem Ziel schwebt sie, um von oben hineinzuschießen
const POLICE_DRONE_RESPAWN := Vector2(45.0, 90.0)   # so lange braucht die Zentrale, bis sie eine Drohne ersetzt
## Wrack: Nach dem Aufschlag explodiert die Drohne ein zweites Mal und brennt an der Stelle weiter.
## Sie kann seit dem freien Flug auch auf einem DACH liegen bleiben – dort brennt sie dann eben.
const DRONE_WRECK_FIRE := 1.15                      # Größe des Wrackfeuers (Autowrack 0,5 / brennende Bude 1,1)
const DRONE_WRECK_FIRE_TIME := 22.0                 # so lange brennt es, dann verlischt es weich
const DRONE_WRECK_BLAST := 2.1                      # Radius der zweiten Explosion am Boden (in der Luft 1,5)
const DRONE_WRECK_DAMAGE := 26.0                    # ... und ihr Schaden: wer danebensteht, merkt es

# --- Miliz-Spinne (spiders.gd + spider_model.gd) ------------------------------------------------------------------
## Nutzerwunsch 2026-10-04: „Neue Einheit Spinne – 8 LANGE Beine, läuft über Hochhäuser, von einem zum anderen, kann an
## Wänden laufen. Fraktion Militär, Pulslaser, 4 Ziele gleichzeitig.“ Seit 2026-10-05 (Nutzer): kleiner, seit 06.10. mit
## „etwas längeren Beinen“ (abends „mach die Beine kürzer“: 5,2 + 7,6 m, Reichweite 12,8 m; Fassaden klettert sie hinauf und kopfunter hinab), der Rumpf nah am
## Boden – und „der Schwachpunkt der Spinne ist, wenn man sie von OBEN erwischt.
## nicht am Bauch.“ Der Panzer schluckt einen Teil (ARMOR_FACTOR), die Beine sind massives Gestänge (LEG_FACTOR) – nur
## der RÜCKEN ist weich (TOP_FACTOR, die glühenden Schlitze um den Sensorturm): Wer von einem Dach steil auf sie
## herunterschießt oder Sprengstoff auf sie wirft, macht gut das Dreifache. Die Spinne weiß das: Steht ein Feind höher als
## ihr Rücken, klettert sie zu ihm hinauf (spiders.gd, Rückenwache), statt ihm den Rücken zu zeigen.
## Höhen zählen für die RUMPFMITTE über dem Boden bzw. Dach darunter: auf der Straße und auf Dächern geduckt (2,4–2,6 m),
## an Fassaden steigt und klettert sie an der Wand entlang.
const SPIDER_HEALTH := 500.0                        # Lebenspunkte (Drohne 150). Nutzer 05.10. zweimal „zu stark gepanzert“: 1600 -> 700 -> 500
const SPIDER_ARMOR_FACTOR := 0.7                    # Schadensfaktor auf dem Panzer (Seite, Bauch, schräg): Pulslaser 28 -> 19,6, ~26 Treffer bis zum Tod (anfangs 0,22: ~260)
const SPIDER_TOP_FACTOR := 2.5                      # ... auf den Rücken, steil von oben (Pulslaser 28 -> 70 je Treffer)
const SPIDER_LEG_FACTOR := 0.5                      # ... auf die Beine. Vorher 0,08: bei tiefem Rumpf fängt oft ein Bein den Schuss, und der verpuffte
const SPIDER_TOP_COS := 0.55                        # so steil von oben muss der Schuss kommen (cos ~57° zur Senkrechten)
const SPIDER_CRUSH_FACTOR := 0.05                   # Kern eines Schwarzen Lochs (Nutzer 05.10.: „sie nimmt darin kaum Schaden“): ~7 Schaden/s
const SPIDER_CRUSH_FLOOR := 1.0                     # ... und es tötet sie nie: tiefer zieht das Loch ihre Lebenspunkte nicht
const SPIDER_ION_STUN := 2.5                        # Ionenimpuls: so lange stehen Beine und Laserkapseln still (s)
const SPIDER_SIGHT := 60.0                          # so weit sucht sie sich Ziele
const SPIDER_RANGE := 46.0                          # Schussweite der Laserkapseln (Grundwert, von oben kommt Höhe dazu)
## Nutzer 05.10.: „die Laser der Spinne sind viel zu stark“ – vorher 0,6 / 0,4 s: gemessen ~90 Schaden je Sekunde auf den
## Trupp, ein Agent (100) in 4–5 s tot. Jetzt je Kapsel ~5 Schaden/s im Feuertakt; alle vier auf EIN Ziel ~20/s.
const SPIDER_DAMAGE := 0.2                          # Schadensfaktor der Kapseln: aus 28 werden 5,6 je Impuls, mal vier
const SPIDER_FIRE_INTERVAL := 0.6                   # Abstand zweier Impulse EINER Kapsel (s)
const SPIDER_SPEED := 4.0                           # Tempo im Streifengang (m/s)
const SPIDER_ENGAGE_SPEED := 5.0                    # Tempo im Gefecht (m/s)
const SPIDER_CLIMB := 5.0                           # so schnell steigt der Rumpf (m/s) – an der Fassade hoch
const SPIDER_DESCENT := 3.5                         # so schnell sinkt er (m/s)
const SPIDER_TURN := 1.0                            # Drehrate des Rumpfs (rad/s)
const SPIDER_PATROL_ALT := 2.6                      # Rumpfmitte über dem Boden (Nutzer 05.10.: „auf dem Boden soll der Rumpf nah am Boden sein“ – Unterkante 1,7 m, über Autodächern)
const SPIDER_ENGAGE_ALT := 2.4                      # ... im Gefecht (geduckt; die Knie ragen hoch darüber)
const SPIDER_CLEARANCE := 1.0                       # so viel Luft bleibt zwischen Bauch und dem höchsten Dach darunter (mindestens so viel, dass die Rumpfkugel frei ist)
const SPIDER_STANDOFF := 12.0                       # waagerechter Abstand zum Hauptziel im Gefecht (auf gleicher Höhe oder darüber)
const SPIDER_FREE_COUNT := 1                        # freies Spiel: so viele Spinnen bei der Milizkaserne
const SPIDER_PROVOKE_TIME := 45.0                   # so lange jagt sie, wer auf sie geschossen hat (s)
const SFX_SPIDER_PATH := "res://audio/sfx/spider.wav"  # Original-SW Spider.WAV: Servo-/Motorschleife, läuft beim Gehen
const SFX_SPIDER_DB := -1.0                         # Lautstärke der Schleife bei vollem Tempo (nah so laut wie vorher -4 + 3 dB max_db)
## Nutzer 05.10.: „warum höre ich die Spinne nicht richtig, nur wenn sie am Boden ist?“ – das Ohr sitzt am Kamera-Pivot
## auf der Straße; hoch in der Schlucht (30–40 m) dämpfte der Bezugsabstand 14 m sie um ~11 dB, der Tiefpass machte sie
## dumpf, und im Stand verstummte sie ganz. Jetzt: Bezug 28 m, kein Tiefpass, Leerlauf-Surren, Reichweite 160 m.
const SFX_SPIDER_RANGE := 160.0                     # so weit ist sie zu hören (sie ist riesig, und sie hängt hoch)
const SFX_SPIDER_REF := 28.0                        # bis zu diesem Abstand volle Lautstärke (unit_size, inverse Dämpfung)
const SFX_SPIDER_IDLE_DB := -18.0                   # Leerlauf: Servos surren leise weiter, auch wenn sie steht
## NAHKAMPF (Nutzer 05.10.: „die Spinne geht auch in den Nahkampf, und wenn sie über einem ist, schlägt sie mit ihren
## freien Füßen nach einem.“): Im Gefecht läuft sie auf ein Ziel ihrer Ebene zu, bis es unter ihr steht, und sticht mit
## einem freien Fuß nach ihm – ausholen (sichtbar, Servo), zustechen, zurück. Weicht er im Stich aus, fährt die Sichel in
## den Boden. Hoch in einer Schlucht steigt sie dafür nicht herab (spiders.gd, _melee).
const SPIDER_MELEE_REACH := 4.9                     # so nah (waagerecht an der Rumpfmitte) sticht sie zu – unter und neben ihr (4,5 bei 11,6-, 5,5 bei 14,8-m-Beinen)
const SPIDER_MELEE_APPROACH := 10.0                 # so nah (waagerecht, gleiche Ebene) läuft sie auf ihn zu, statt den Abstandsring zu halten
const SPIDER_MELEE_DAMAGE := 40.0                   # Schaden je Stich, mit Umstoßen; voll auch auf Agenten (eine Zwei-Tonnen-Klinge)
const SPIDER_MELEE_WINDUP := 0.35                   # Ausholen (s): der Fuß hebt sich – die Warnung, in der man noch ausweichen kann
const SPIDER_MELEE_STAB := 0.12                     # Stich (s)
const SPIDER_MELEE_RECOVER := 0.35                  # zurück (s), danach tritt der Fuß wieder auf
const SPIDER_MELEE_COOLDOWN := 0.9                  # Pause bis zum nächsten Stich (s); die Beine wechseln sich ab
## Mit den 14,8-m-Beinen 1,4 statt 1,2, seit den 12,8-m-Beinen (06.10. abends) 1,3 (Nachbau: 1 von 293 Zielfeldern ohne Stich): Die lange Sichel kann sich nicht bis knapp neben die Hüfte unter
## den Bauch biegen (die IK klemmt bei |5,2 - 7,6| + 0,05 = 2,45 m Hüfte–Fuß) – mit 1,2 blieb ein Ring um die Bauchmitte ohne Stich.
const SPIDER_MELEE_HIT_RADIUS := 1.3                # so nah muss die Fußspitze am Ende des Stichs an seinem Körper sein
const SFX_SPIDER_LEG_PATH := "res://audio/sfx/spider_leg.wav"  # Original-SW TankArmMove.WAV (1,32-s-Servo): beim Ausholen, schneller abgespielt
const SFX_SPIDER_LEG_DB := -3.0

# --- Rakete des Launchers: Rauchfahne, Düsenflamme, Lenkung (fx.rocket_trail, combat._rocket) ------
## Die Fahne ist der sichtbare Teil des Launchers und besteht aus drei Lagen. Nur die beiden
## Partikel-Lagen bleiben in der Welt stehen; die Düsenflamme fliegt mit.
## WARUM DER RAUCH SO DUNKEL EINGESTELLT IST: smoke_ball.gdshader multipliziert die Partikelfarbe mit
## höchstens (0,55 + 0,7) x 1,2 = 1,5. Über GLOW_THRESHOLD (1,6) fängt etwas an zu blühen, und eine
## große graue Wolke, die blüht, ist in der 40-Farben-Palette eine weiße Fläche. 0,55 x 1,5 = 0,83
## bleibt sicher darunter; der heiße Kern (1,15 x 1,5 = 1,73) darf gerade eben glimmen – direkt hinter
## der Düse gehört das hin. Wer die Fahne "kräftiger" will, erhöht die DECKKRAFT im Farbverlauf, nicht
## die Farbe.
const ROCKET_CORE_AMOUNT := 44      # heißer Kern: so viele Ballen gleichzeitig ...
const ROCKET_CORE_LIFE := 0.6       # ... so lange lebt einer. 44 / 0,6 = 73 je Sekunde, bei 28 m/s also
                                    # alle 0,38 m einer – bei 0,48 m Startdurchmesser überlappen sie sich
                                    # ab der Düse. Mit weniger wird daraus eine Perlenkette, und zwar
                                    # genau dort, wo man am meisten hinsieht
const ROCKET_PLUME_AMOUNT := 56     # kalte Fahne: sie macht die Optik und kostet am meisten
const ROCKET_PLUME_LIFE := 3.0      # so lange steht der Rauch nach dem Vorbeiflug noch. 56 / 3,0 = 19 je
                                    # Sekunde, bei 28 m/s alle 1,5 m einer; nach 0,33 s (9 m hinter der
                                    # Rakete) ist jeder 1,6 m dick und schließt die Lücke – bis dahin
                                    # trägt der heiße Kern
const ROCKET_TRAIL_BUDGET := 5      # so viele KALTE Fahnen gleichzeitig (fliegende UND nachhängende).
                                    # Darüber gibt es nur den heißen Kern: die Rakete bleibt sichtbar,
                                    # kostet aber ein Viertel
const ROCKET_MAX_LIGHTS := 4        # so viele Raketen tragen ein eigenes Schublicht
const ROCKET_LIGHT_ENERGY := 2.4    # vorher 3,0 und ohne jede Obergrenze
const ROCKET_LIGHT_RANGE := 4.5     # vorher 5,0. Klein halten: Licht war beim Ausbau auf 15x15 Blöcke
                                    # die teuerste Zutat überhaupt
const ROCKET_FLARE_LENGTH := 1.35   # Länge der Düsenflamme in Metern (nach hinten, +Z)
const ROCKET_FLARE_WIDTH := 0.40    # ... und ihre Breite
const ROCKET_FLARE_OFFSET := 0.26   # so weit hinter der Raketenmitte sitzt ihr Fuß (die Kapsel ist
                                    # 0,5 m lang, die Düse liegt also bei 0,25 m)
const ROCKET_FLARE_GLOW := 2.6      # Helligkeit der äußeren Karten ...
const ROCKET_FLARE_CORE := 1.35     # ... der innere Kern ist um diesen Faktor heller, aber nur
const ROCKET_FLARE_CORE_SIZE := 0.45 # so groß: additiv gemischt brennt eine große helle Fläche sofort
                                    # zu Weiß aus (gleiche Regel wie CONE_GAIN bei laser_cone)
const ROCKET_LAUNCH_PUFFS := 16     # Qualmballen des Rückstrahls (einmalig, hinter der Mündung)
const ROCKET_LAUNCH_FLASH := 7.0    # Lichtblitz beim Abschuss
## LENKUNG. Sie greift NUR, wenn ein Agent des Spielers auf ein Fahrzeug oder eine Drohne zielt – auf
## Fußgänger ausdrücklich nicht, und für NPC-Schützen gar nicht (siehe combat._rocket_lock).
const ROCKET_TURN_RATE := 2.6       # rad/s: bei 28 m/s ein Kurvenradius von 10,8 m. Ein Auto, das aus
                                    # 30 m quer wegfährt, verlangt 0,31 rad Korrektur – die hat sie in 0,12 s
const ROCKET_SEEKER_DEG := 55.0     # halber Öffnungswinkel des Suchers. FÄLLT DAS ZIEL HIER HERAUS, IST
                                    # DIE LENKUNG ENDGÜLTIG AUS. Das ist die Sicherung gegen die eigenen
                                    # Leute: ohne sie dürfte die Rakete beliebig weit herumziehen und mit
                                    # 4,5 m Sprengradius zurückkommen
const ROCKET_FUSE := 1.4            # Annäherungszünder: so nah am Ziel geht sie von selbst hoch. Nötig,
                                    # weil der Trefferzylinder einer Flugstreife zwar 1,75 m breit, aber
                                    # nur 1,10 m HOCH ist – ein steil von unten kommender Prüfstrahl
                                    # geht an dem flachen Band vorbei
const ROCKET_LOCK_REACH := 1.35     # Streckenzuschlag für eine gelenkte Rakete: Ihre Kurve ist länger als
                                    # die Gerade, sonst geht ihr genau vor dem ausweichenden Ziel die
                                    # Reichweite aus

# --- Kamera --------------------------------------------------------------------
## Neigung nach unten. 50 Grad war zu steil – die Stadt sah von oben herab betrachtet aus, Fassaden und
## Figuren standen kaum im Bild. 40 Grad legt die Kamera flacher: Bei ZOOM_DEFAULT (36 m) steht sie
## 23,1 statt 27,6 m über dem Pivot und dafür 27,6 statt 23,1 m dahinter, man schaut also mehr die
## Straße entlang als auf sie herunter. Die Konstante dreht die Kamera UND setzt ihre Position auf dem
## Pivot (camera_rig._init und _update_offset) – beides muss denselben Winkel benutzen.
const CAMERA_PITCH_DEG := 40.0
const CAMERA_YAW_DEG := 45.0      # Isometrische Drehung um Y
const CAMERA_FOV := 40.0          # Kleines FOV = fast isometrisch, aber mit Tiefe
const CAMERA_PAN_SPEED := 20.0
## Abstand Kamera <-> Pivot beim Start (und wohin der Zoom zurückspringt, wenn man ein Fahrzeug
## verlässt). 45 m war zu weit weg – die Agenten waren nur noch Figürchen. 36 m holt die Szene rund
## ein Fünftel näher heran, ohne den Überblick über den Block zu verlieren. Der Wert ist zugleich die
## BEZUGSGRÖSSE fürs Schieben (camera_rig: Tempo × distance / ZOOM_DEFAULT), beim Startzoom wird also
## weiter mit genau CAMERA_PAN_SPEED geschoben.
const ZOOM_DEFAULT := 36.0
const ZOOM_MIN := 12.0
const ZOOM_MAX := 70.0
const ZOOM_STEP := 3.0
## Steht die Auswahl oben, zieht der Kamera-Pivot mit – dann liegt die Straße aber unten aus dem Bild
## (bei Zoom 45 ist die halbe Bildhöhe nur rund 16 m). Also darf man von oben weiter weg, und beim weiten
## Zoom sinkt der Pivot wieder auf die Straße zurück. Siehe camera_rig._zoom_max / _pivot_ziel.
const ZOOM_HEIGHT_GAIN := 1.5     # Meter zusätzlicher Zoom-Reichweite je Meter Pivothöhe
const ZOOM_SINK_START := 0.55     # ab diesem Anteil des Zoombereichs sinkt der Pivot zur Straße zurück
const CAMERA_TURN_SPEED := 100.0   # Q/E gehalten: Grad je Sekunde, also gut 3,5 s für eine volle Umdrehung

## Weiche Kamera. Alle vier laufen über dieselbe bildratenunabhängige Dämpfung (camera_rig._zug):
## 1 - exp(-wert * delta). Die Zahl ist eine Rate, keine Geschwindigkeit – 9.0 heißt rund 0,26 s bis 90 %
## des Weges. Höher = schneller am Ziel und damit härter; zu niedrig fühlt sich schwammig an.
const CAMERA_ZOOM_SMOOTH := 9.0   # Mausrad
const CAMERA_TURN_SMOOTH := 8.0   # Q/E: Anfahren und Ausrollen der Drehgeschwindigkeit
const CAMERA_PAN_SMOOTH := 12.0   # WASD: Anfahren und Ausrollen der Schiebegeschwindigkeit
const CAMERA_FLOOR_SMOOTH := 4.0  # Heben/Senken auf die Etage (Aufzugsfahrt dauert ~1 s, das passt dazu)
const CAMERA_FOCUS_SMOOTH := 6.0  # Leertaste und Minimap-Klick
const CAMERA_FOLLOW_SMOOTH := 6.0 # Folgen des fahrenden Wagens
const RAY_LENGTH := 1000.0

# --- Cartoon-/Pixel-Look ---------------------------------------------------------
## WENIGER COMIC (gewaehlt am Bild, Variante „scharf“): Das 3D-Bild entsteht jetzt in VOLLER Aufloesung
## (PIXEL_SCALE 1 statt 2), die Palette rastet nur noch zu 55 statt 85 Prozent ein, die Umrisse sind
## duenner (0,32 statt 0,55), die Glanzlichter laufen weich statt in Stufen (TOON_SPECULAR aus) und das
## Hochlicht-Dithering ist halbiert. Die Neonfarben und die Stimmung bleiben, das grobe Pixelraster ist weg.
## Gemessen an derselben Kreuzung im Vergnuegungsviertel: 44 FPS vorher, 41 FPS danach (gefenstert,
## 1152 x 648, VSync aus) – die volle Aufloesung vervierfacht die 3D-Bildpunkte.
const TOON_SHADING := true        # Toon-Anteil im Licht (siehe TOON_DIFFUSE/TOON_SPECULAR)
## Weniger Cartoon: Das Licht verläuft weich (wie echt), nur die Glanzlichter bleiben in harten Stufen –
## das hält den Comic-Charakter, ohne dass jede Fläche in zwei Helligkeitsbänder zerfällt.
const TOON_DIFFUSE := false       # true = harte Licht/Schatten-Bänder auf allen Flächen
const TOON_SPECULAR := false       # true = Glanzlichter in Stufen (macht den Look, kostet keine Plastik)
const TOON_OUTLINES := true       # Schwarze Umrisslinien (Post-Process)
const OUTLINE_WIDTH := 1.0        # Linienstärke in (Render-)Pixeln
const OUTLINE_STRENGTH := 0.32    # Deckkraft der Umrisslinien (1 = wie gezeichnet, 0 = keine Linien)
const PIXEL_SCALE := 1            # 3D wird mit 1/PIXEL_SCALE Auflösung gerendert (1 = aus)
const DITHER_LEVELS := 16.0       # Farbstufen pro Kanal fürs Dithering (nur ohne Palette, 0 = aus)
const PALETTE := true             # Feste 40-Farben-Cyberpunk-Palette mit Dithering (braucht PIXEL_SCALE > 1)
## Wie streng die Palette gilt: 1.0 = jede Farbe rastet ein (starker Comic), darunter bleibt ein Teil der
## Originalfarbe stehen -> weichere Verläufe, der Pixel-Look bleibt.
const PALETTE_MIX := 0.55
const DITHER_SPREAD := 0.065      # Stärke des Paletten-Ditherings (0 = harte Farbflächen, mehr = weichere Übergänge)
const COLORED_OUTLINES := true    # Umrisse in dunkler Eigenfarbe statt Schwarz, blassen in der Ferne aus
const VIGNETTE := 0.35            # Abdunklung zum Bildrand (0 = aus); 0,45 drückte das Bild in einen Ton
const CHROMATIC_ABERRATION := 1.1 # Farbsaum am Bildrand in Pixeln (0 = aus)
const FILM_GRAIN := 0.02          # Filmkorn (0 = aus)
## Farbstimmung des Endbildes: Schatten Richtung Petrol, Lichter Richtung Magenta
const SHADOW_TINT := Color(0.02, 0.055, 0.085)
const HIGHLIGHT_TINT := Color(0.10, 0.02, 0.06)
const GRADE_STRENGTH := 1.0       # 0 = keine Farbstimmung
## Lichter: ab HIGHLIGHT_KNEE weich abrollen (1 = aus) und dort stärker dithern, damit
## Leuchtflächen farbig und pixelig bleiben statt zu einer weißen Fläche zu werden
const HIGHLIGHT_KNEE := 0.72
const HIGHLIGHT_DITHER := 1.4
## TIEFENSCHÄRFE (Tilt-Shift). Die Schärfeebene liegt auf dem Kamera-Pivot (look_director.gd reicht
## camera_rig.distance durch), alles deutlich davor oder dahinter wird weich. Gerechnet wird das im
## Umriss-Shader, also VOR dem Glow: Unscharfe Leuchtpunkte blühen dadurch zu weichen Kugeln auf, und
## genau das macht den Miniatur-Eindruck, der zu dieser Kamera gehört. Acht zusätzliche Abtastungen,
## und die nur dort, wo es wirklich unscharf ist.
const DOF_STRENGTH := 0.55   # 0 = aus
const DOF_RANGE := 26.0      # so viele Meter vor und hinter dem Pivot bleiben scharf
const DOF_MAX := 2.6         # größter Unschärferadius in Renderpixeln
## Farbstimmung je Viertel (look_director.gd): Die Lichter ziehen zur Kartenfarbe des Viertels, die
## Schatten zur Gegenfarbe. Kostet nichts und gibt der 495-m-Stadt zum ersten Mal ein Ortsgefühl.
const DISTRICT_GRADING := true

# --- Cyberpunk-Ausbau (2026-09-23) ------------------------------------------------
## SPIEGEL-HIMMEL. SSR findet auf der Straße fast nie etwas: Bei 50 Grad Kameraneigung geht der Spiegel-
## strahl einer Bodenfläche nach oben aus dem Bild, und der Fallback war die fast schwarze Hintergrund-
## farbe – Pfützen waren schwarze Löcher. Jetzt liefert shaders/reflection_sky.gdshader eine Neon-Skyline
## als Radiance-Map (nur für Reflexionen, der Himmel selbst ist bei dieser Kamera nie im Bild).
const REFLECTION_SKY := true
const REFLECTION_SKY_BRIGHTNESS := 1.0
## LICHTLACHEN. Nur 40 % der Neonstreifen tragen ein Licht (6 m Reichweite), SSIL reicht 3 m – der Gehweg
## unter einem Schild blieb dunkel. Jetzt liegt unter jeder Reklame, jedem Ladenfenster und Eingang ein
## additiver Leuchtfleck in Schildfarbe (mesh_factory.light_pool): kein Licht, ein Quad, kostet keine Render-CPU.
const LIGHT_POOLS := true
const LIGHT_POOL_ALPHA := 0.30
## LICHTSPUREN AUF NASSER STRASSE (Regennacht Teil 2). Die nasse Straße spiegelt die Lichter VOR ORT: Jedes vorhandene
## Light3D (Laterne, Neon-Omni, Scheinwerfer, LED-Projektor, Blaulicht, Mündungsfeuer, Explosion) zieht im nassen
## Belag eine zur Kamera gestreckte Lichtspur – schmal und kräftig in der Pfütze, breiter und schwächer auf dem
## Film, geschlängelt von den Wellen, gestanzt von den Regentropfen. Gerechnet in der light()-Funktion der vier
## Straßen-Shader (shaders/street_gloss.gdshaderinc + street_gloss_light.gdshaderinc): kein neuer Knoten, kein
## Light3D, kein GDScript je Bild. Trocken (Nässe <= weather.WET_FLOOR 0,22) ist das Bild wie vorher.
## false = Shader-Global sw2_gloss 0: Die Straßen rechnen dann wörtlich das eingebaute Licht (Lambert + Toon-Glanz).
const WET_LIGHT_STREAKS := true
## Stärke (Shader-Global sw2_gloss, Regler „Wet light trails“ im F10-Panel 0..2). Skaliert die Deckel unten.
const WET_LIGHT_STREAK_STRENGTH := 1.0
## Hellste Stelle der Spur EINES Lichts, linear vor Belichtung: in der Pfütze / auf dem nassen Belag daneben.
## Alle Lichter zusammen deckelt der Shader weich bei 1,25 (x Belichtung 1,15 = 1,44, unter GLOW_THRESHOLD 1,6 –
## darüber blüht die Spur zum weißen Teller). Die Palette schluckt Unterschiede unter 14 %: FILM nicht unter 0,4.
const WET_LIGHT_STREAK_POOL := 1.1
const WET_LIGHT_STREAK_FILM := 0.7
## Breite der Spur als Faktor (1 = rund 0,45 m in der Pfütze, 0,8 m auf dem Film bei 5 m Lichtabstand). Unter 0,6
## flimmert sie bei Zoom 70 im Dither.
const WET_LIGHT_STREAK_WIDTH := 1.0
## Wie stark die Wellen die Spur seitlich schlängeln lassen (0 = gerade; 1,6 gab Zickzack-Blitze in den Pfützen).
const WET_LIGHT_STREAK_WAVE := 0.9
## Weitere Formwerte (Länge der Keule, Sättigung, Weiß-Dämpfung, Summendeckel) stehen als GLOSS_* im Shader-Include.
## GESTRECKTE LICHTLACHEN (Ergänzung, shaders/light_pool_streak.gdshader). Die Lichtspuren oben brauchen ein echtes
## Light3D – 60 % der Neonstreifen, die Schaufenster und Fassadenbildschirme tragen keins. Deren gemalte Lichtlache
## (LIGHT_POOLS) zieht bei Nässe deshalb selbst eine Spur vom Fassadenfuß zur Kamera hin: dasselbe Quad, derselbe
## Draw Call, kein neuer Knoten (der Vertex-Shader zieht es auf). Trocken zeichnet der Shader die alte runde Lache.
## false = die Lachen sind wieder das schlichte StandardMaterial3D.
const WET_POOL_STREAKS := true
## Hellste Stelle in der Pfütze (additiv, linear; die Lache selbst hat LIGHT_POOL_ALPHA 0,30) und Anteil davon auf
## dem nassen Belag neben den Pfützen. Der Regler „Wet light trails“ skaliert PEAK mit.
const WET_POOL_STREAK_PEAK := 0.45
const WET_POOL_STREAK_FILM := 0.4
## NASSE WAGEN (Regennacht Teil 3; shaders/car_wet.gdshaderinc in car_paint, car_glass_textured, car_glass_clear). Im Regen
## stehen Wasserperlen auf Dach und Haube, an Türen und Scheiben laufen Rinnsale herunter (Logik der Fassadenscheiben, im
## Objektraum des Wagens – er trägt seine Tropfen mit). Der Wasserfilm macht den Lack glatt und dunkler (voller Klarlack,
## Glanzlichter der Laternen), und jede Perle spiegelt ein eigenes Stück der gemalten Neon-Stadt. Gilt für alle Wagen aus
## vehicle_builder (fahrend, geparkt, Flugwagen, Flugstreife): Sie teilen EIN Material je Flächenklasse, darum läuft die
## Nässe über die Shader-Globals sw2_wet / sw2_wet_tune (material_library.set_street_wetness, world_environment_builder) –
## kein Knoten, kein Licht, kein GDScript je Bild. Die Wagen folgen der Straßennässe (18 s nass, 75 s trocken).
## false = sw2_wet.z/w 0: Die drei Shader rechnen dann wörtlich wie vorher.
const WET_CARS := true
const WET_CAR_PAINT := 1.0        # Stärke auf Lack (0..1)
const WET_CAR_GLASS := 1.0        # Stärke auf Scheiben, Chrom und Rauchglasdach (0..1)
## Straßennässe, ab der die Wagen nass werden (= weather.WET_FLOOR, die Grundnässe) und ab der sie voll nass sind.
## Beim Trocknen (75 s von 1,0 auf 0,22) stehen die Perlen damit noch rund 45 s, dann verschwinden sie eine nach der anderen.
const WET_CAR_FROM := 0.22
const WET_CAR_FULL := 0.55
const WET_CAR_BEADS := 1.0        # Relief der Perlen (Neigung der Kuppel; 1 = am Rand rund 45°)
const WET_CAR_RIVULETS := 1.0     # Relief der Rinnsale
## Zuschlag der gemalten Neon-Spiegelung: Lack spiegelt nass (1 + Wert)-fach, auf Glas gilt der Zuschlag im Tropfen.
## Je Bildpunkt gedeckelt (Lack 1,45, Glas 1,55 – unter GLOW_THRESHOLD 1,6).
const WET_CAR_REFLECTION := 1.0
## Glanzsichel der Tropfen: Jeder Tropfen ist eine Linse mit dunklem Rand und einer kühlen, hellen Sichel am Rand, der von
## der Kamera wegzeigt (sonst wäre er auf dunklem Rauchglas ohne Spiegelbild unsichtbar); solange es regnet, blitzt eine
## Perle beim Einschlag eines neuen Tropfens kurz auf. Der Wert ist die Stärke von Sichel und Blitz (0 = keine).
## Flach gefüllte helle Scheiben statt der Sichel ließen die Wagen bereift aussehen, nicht nass.
const WET_CAR_DROP_LIGHT := 0.5
## FERNBILD der nassen Wagen (Nacharbeit 12.11.; shaders/car_wet.gdshaderinc, Shader-Global sw2_wet_far). Aus Spielhöhe
## (Startzoom 36: ein Wagen ist 60–100 Bildpunkte groß) blieben von Perlen und Rinnsalen nur Punkte von 2–4 Bildpunkten –
## der Wagen sah gesprenkelt aus, nicht nass. Ab rund Zoom 16 (voll ab rund Zoom 29) blendet darum ein eigenes Bild ein:
## stehendes Wasser auf Dach und Haube (Lachen von 25–60 cm: dunkler, spiegeln kräftiger, am kameraabgewandten Rand dieselbe
## helle Sichel wie auf den Perlen), dazu die dicken Tropfen dichter und heller und Einschlag-Funken des Regens.
## 0 = ohne (Wagen aus der Ferne wie vor der Nacharbeit), 1 = Vorgabe. Formwerte (Größe, Rand, Dichte) stehen als CW_FAR_*,
## CW_SHEET_*, CW_SPLASH_* im Include, die Stärken in den drei Wagen-Shadern als WET_SHEET_*.
const WET_CAR_FAR := 1.0
## BLUT GLÄNZT (Regennacht Teil 3; scripts/combat/marks.gd). Blut-Decals änderten bisher nur Farbe und Eigenleuchten des
## Bodens – eine Lache war so matt wie der Asphalt darunter. Jetzt trägt jedes Blut-Decal (Lachen, Spritzer, Streifen,
## Schleifspuren, Wandspritzer) eine Normalen-Textur (Wulst am Rand, leicht wellige Oberfläche) und eine ORM-Textur
## (mäßige Rauheit, etwas Metall als Kennung für die Straße): Auf Fahrbahn und Gehweg spiegelt es die Lichter wie eine
## Pfütze (street_gloss.gdshaderinc, braucht WET_LIGHT_STREAKS) – trocken als weiche, schwächere Spur, mit der Nässe der
## Straße schmal und kräftig. Kein Knoten, kein Licht; neun Normalen-Texturen und eine ORM-Textur im Decal-Atlas
## (einmalig rund 22 ms beim Vorwärmen). false = Decals wie vorher.
const BLOOD_GLOSS := true
## Rauheit, die ein Blut-Decal JEDER Fläche unter sich gibt (nicht nur der Straße: auch Innenböden, Möbeln, Leichen, Müll).
## Diese Flächen rechnen ihr Glanzlicht mit GGX (TOON_SPECULAR oben ist aus) – dessen Spitze wächst mit 1 / Rauheit hoch 4.
## NICHT UNTER ETWA 0,5: Mit 0,06 bis 0,22 (erste Fassung) lag sie unter einer Laterne beim Hundertfachen der Glow-Schwelle;
## mit 0,55 bleibt sie auf einer Leiche unter der Laterne gerechnet bei rund 0,9 (Rot), unter einer Raumlampe bei rund 0,3.
## Den Pfützenglanz auf der Straße macht nicht diese Rauheit, sondern der Straßen-Shader selbst (nächster Wert).
const BLOOD_GLOSS_ROUGH := 0.55
## Wie sehr Blut auf TROCKENER Straße als Pfütze spiegelt (0 = gar nicht, 1 = wie eine volle Pfütze). Mit der Nässe der
## Straße steigt es von selbst auf 1 – das rechnet der Straßen-Shader aus seiner eigenen Nässe; Blut im Haus, im Keller und
## an Wänden folgt dem Wetter draußen deshalb nicht.
const BLOOD_GLOSS_SLICK := 0.6
const BLOOD_GLOSS_RELIEF := 1.0   # Stärke von Randwulst und Wellen (Normalen-Textur); 0 = glatte Fläche
## BLUT WÄSCHT IM REGEN AUS (Nutzerwunsch 2026-11-12: „das Blut sollte auch im Regen sich mit dem Wasser vermischen und
## ausbleichen“; scripts/combat/marks.gd, Antrieb weather._process -> Marks.wash_step). Solange es REGNET (Regenstärke,
## nicht die Restnässe danach), läuft jedes Blut-Decal im Freien aus: Nach wenigen Sekunden bekommt es einen wässrig-roten
## Hof, der nach außen wandert, während der Kern dünner und fleckig wird; dann bleibt ein blasser Schleier mit Löchern;
## dann ist der Fleck weg und das Decal geht zurück in den Vorrat. Der Glanz bleibt bis zuletzt (verdünntes Blut spiegelt
## wie Wasser), in Pfützen geht alles schneller. Drinnen, auf Etagen, in Kellern/Tunneln, unter Brücken und Vordächern
## bleibt Blut, wie es ist (einmal beim Anlegen entschieden: Strahl nach oben + flache Platte über dem Fleck).
## Kein Knoten, kein Licht, keine Schleife je Bild über alle Decals (marks.WASH_RATE Flecken je Sekunde, gemessen rund
## 11 µs je Bild); ohne Regen und in der Pause keine Arbeit. Die verwaschenen Fassungen der neun Blut-Texturen (54 Texturen
## und 9 Normalen-Texturen) entstehen beim Vorwärmen (marks._ensure_wash, gemessen 55 bis 59 ms je Missionsstart).
## false = Blut bleibt wie bisher für immer liegen (keine Probe, keine zusätzlichen Texturen, kein Takt).
const BLOOD_RAIN_WASH := true
## Sekunden VOLLEN Regens vom frischen Fleck bis ganz weg (schwächerer Regen entsprechend länger; je Fleck 0,8- bis
## 1,25-mal so schnell, in Pfützen bis 1,3-mal, Lachen brauchen rund 1,4-mal, Wandspritzer doppelt so lang). Darin: Hof
## ab 6 % (4,5 s), breit ab 16 % (12 s), ausgelaufen bei 30 % (22 s), Schleier ab 55 % (41 s), ab 65 % (49 s) blendet er
## aus (marks.WASH_STAGE_* / WASH_SPREAD_END / WASH_VEIL_AT). Eine Lache wäscht erst, wenn sie ausgewachsen ist.
const BLOOD_WASH_TIME := 75.0
## HOFBREITE: wie weit das Blut ausläuft, als Anteil am Radius des Flecks (0,6 = rund 18 cm an einem 0,6-m-Spritzer,
## rund 50 cm an einer 2,5-m-Lache). Geht in die verwaschenen Texturen ein (wirkt nach einem Neustart der Mission).
## Über etwa 0,75 stößt der Hof an den Rand seiner Textur (marks.WASH_PAD) und wird dort weich abgeschnitten.
const BLOOD_WASH_HALO := 0.6
## Um so viel wächst das Decal selbst beim Auslaufen, gemessen an seiner schmalen Kante (x auf nassem Belag, y in einer
## Pfütze). Bewusst wenig: Den Rand schieben die Texturstufen nach außen – ein größer gezogener Fleck liest sich als
## „wird größer“, nicht als Verlaufen.
const BLOOD_WASH_GROW := Vector2(1.15, 1.25)
## Deckkraft der Farbe: x am Ende des Auslaufens, y als Schleier (mal Deckkraft der Schleier-Textur, höchstens 0,7).
## Unter etwa 0,2 wirksamer Deckung schluckt die Palette den Schleier – dann bliebe nur bloßes Ausblenden.
const BLOOD_WASH_MIX := Vector2(0.75, 0.5)
## Die Lache unter einer LIEGENDEN Leiche wäscht nur bis zu diesem Fortschritt aus (0..1: sie blutet nach und bleibt ein
## wässriger Hof), ganz erst, wenn die Leiche weg ist. 1.0 = wie jeder andere Fleck. Unter marks.WASH_STAGE_3 (0,55) halten.
const BLOOD_WASH_CORPSE_HOLD := 0.5
## Vordächer haben keine Kollision: Sie werden über die Bildgeometrie erkannt (flacher Quader 2 bis 5,5 m über dem Fleck,
## RenderingServer.instances_cull_aabb wie sky_cars._deco_in). false = nur der Strahl (Blut unter Vordächern wäscht mit aus).
const BLOOD_WASH_CANOPIES := true
## LICHTSTREIFEN (anamorpher Glow): waagerechte Streifen an jeder Leuchtquelle, gerechnet im Umriss-Shader
## (der sieht noch HDR). 0 = aus.
const STREAK_STRENGTH := 0.55
const STREAK_LENGTH := 26.0       # Länge je Seite in Renderpixeln
const STREAK_THRESHOLD := 2.0     # Laternenköpfe (6) und Neonleisten (4) streifen, Zebrastreifen (2,2) kaum
## SCHWEBESTAUB um den Kamera-Pivot (effects/dust_motes.gd): macht Lichtkegel und Nebel sichtbar.
const DUST_MOTES := true
const DUST_MOTE_COUNT := 120      # 260 war dem Nutzer zu viel
## REGEN AUF GLAS: Rinnsale laufen bei Nässe die Scheiben herunter (facade.gdshader, Uniform wetness).
const FACADE_RAIN := true
## HITZEFLIMMERN über Dampfgullis und Feuern (effects/heat_haze.gd).
const HEAT_HAZE := true
## BODENSCHWADEN (weather.gd): niedrige Nebelfetzen, die ständig um den Kamera-Pivot durch die Straßen
## ziehen – anders als die seltenen großen Nebelbänke (WEATHER_FOG_BANKS) immer da. Bei Regen dichter.
const GROUND_MIST_COUNT := 5
const GROUND_MIST_DENSITY := 0.9
const GROUND_MIST_SPEED := 1.4    # m/s Drift
## FARB-LUT (render/color_lut.gd): Teal-Orange-Kurve vor dem Paletten-Shader. Nimmt dem Bild den blauen
## Einheitston, weil die Lichter warm werden. 0 = Identität.
const COLOR_LUT := true
const LUT_STRENGTH := 0.55

# --- TURMFUSS: gemeinsame Schalter-Helfer (2026-11-12) ---------------------------------------------------------------
## Jeder neue Stadtbau-Schalter wird über switch_on gefragt (Muster rain.gd lit_enabled / SW2_RAIN_LIT): Für
## Vergleichsläufe schlägt die Umgebungsvariable "0"/"1" die Konstante, leer oder unbekannt = Konstante. Zahlen über
## switch_num. Je Variablenname EINMAL gelesen und gemerkt – die Abfragen stehen in Bauschleifen.
static var _switch_env: Dictionary = {}


## Text der Umgebungsvariable env (ohne Leerraum), je Name einmal gelesen
static func _switch_text(env: String) -> String:
	if not _switch_env.has(env):
		_switch_env[env] = OS.get_environment(env).strip_edges()
	return _switch_env[env]


## Schalter: Umgebungsvariable "0" = aus, "1" = an, sonst gilt wert (die Konstante)
static func switch_on(wert: bool, env: String) -> bool:
	var forced := _switch_text(env)
	if forced == "0":
		return false
	if forced == "1":
		return true
	return wert


## Stellwert: eine gültige Zahl in der Umgebungsvariable schlägt wert (die Konstante)
static func switch_num(wert: float, env: String) -> float:
	var forced := _switch_text(env)
	return forced.to_float() if forced.is_valid_float() else wert


# --- TURMFUSS: SOCKELSCHEIN ---
## Straßenschein auf dem Sockel der Türme (facade-Shader). Aus (oder SW2_TOWER_WASH=0) = Bild wie vorher.
const TOWER_STREET_WASH := true
## Hochhäuser (Baukörper ab 18 m, wie TowerDressing.MIN_HEIGHT) stehen unten im Neonlicht ihres Viertels: ein gemalter
## Farbverlauf vom Hausfuß 10 bis 16 m nach oben, alle 9 m entlang der Wand einer von zwei Tönen des Stadtteils
## (grime.gdshaderinc gr_street_tone). Kein Licht, kein Knoten, kein GDScript je Bild, kein Instanz-Parameter: Der Shader
## liest Fuß und Höhe des Hauses aus dem Quader selbst (vertex(), fb_house). Nur auf Wand (nie auf Glas), geht mit dem Strom
## des Hauses aus (signature) und unter Brandruß unter. Im Vergnügungsviertel ERSETZT er bei Türmen den alten Saum.
## Stärke: Faktor auf die WAHRGENOMMENE Wandhelligkeit (Luma hoch 0,5; Uniform street_wash der Fassadenmaterialien, Regler
## „Street glow on towers“ 0..0,8). 0,35 x Putz 0,17..0,26 = 0,06..0,09 linear, Deckel im Shader 0,25 – weit unter
## GLOW_THRESHOLD 1,6 und unter dem Fensterlicht (linear rund 0,3..2,0).
const TOWER_STREET_WASH_STRENGTH := 0.35
## Mit SSIL oder SDFGI (Voreinstellungen HIGH und ULTRA) färbt echtes Streulicht die Wand neben Reklamen ohnehin: Dort gilt
## Stärke x dieser Faktor (0,35 -> 0,30), damit der Fuß nicht doppelt angestrahlt wird. 1.0 = keine Dämpfung.
const TOWER_STREET_WASH_GI := 0.85


static func tower_wash_on() -> bool:
	return switch_on(TOWER_STREET_WASH, "SW2_TOWER_WASH")


## Wirksamer Wert des Fassaden-Uniforms street_wash: strength (Vorgabe oder Regler), mit Streulicht (bounce = SSIL oder
## SDFGI an) gedämpft; bei Schalter AUS immer 0.0 – dann rechnet die Fassade wörtlich wie vorher. Eine Rechnung für
## material_library._facade_material (Stadtbau) und graphics_settings (Regler).
static func tower_wash_level(strength: float, bounce: bool) -> float:
	if not tower_wash_on():
		return 0.0
	return strength * (TOWER_STREET_WASH_GI if bounce else 1.0)


# --- TURMFUSS: BAENDER ---
## Ringbänder im Sichtband der Türme (tower_dressing._bands). Aus (oder SW2_TOWER_BANDS=0) = Bänder wie vorher.
const TOWER_BANDS := true
## Sichtband der Spielkamera: Bei Zoom 36 endet das Bild auf Blickpunkt-Tiefe bei 13 m Höhe. Türme über 30 m setzten ihre
## Bänder alle DREI Etagen (5,7 / 14,7 / 23,7 m) – im Bild blieb eines. Unterhalb dieser Höhe über dem Hausfuß sitzt das
## Band auf jeder zweiten Etage (5,7 und 11,7 m), darüber im alten Schritt weiter (20,7 / 29,7 …). 0.0 = alter Takt;
## über 17,7 gäbe es ein drittes dichtes Band. Türme bis 30 m sind nicht betroffen. Vergleichslauf: SW2_TOWER_BANDS_DENSE.
const TOWER_BANDS_DENSE_BELOW := 15.0


static func tower_bands_on() -> bool:
	return switch_on(TOWER_BANDS, "SW2_TOWER_BANDS")


static func tower_bands_dense_below() -> float:
	return switch_num(TOWER_BANDS_DENSE_BELOW, "SW2_TOWER_BANDS_DENSE")


# --- TURMFUSS: VORDACH ---
## Leuchtendes Vordach am Turmfuß (tower_dressing._canopy). Aus (oder SW2_TOWER_CANOPY=0) = Vordach wie vorher.
const TOWER_LIT_CANOPY := true


static func tower_canopy_on() -> bool:
	return switch_on(TOWER_LIT_CANOPY, "SW2_TOWER_CANOPY")


# --- TURMFUSS: LEDWAND ---
## Lichtzunge und Lichtteppich der Riesenwand (advertising_builder). Aus (oder SW2_MEGA_POOL=0) = Wand wie vorher.
const MEGA_WALL_POOL := true
## LICHTZUNGE (advertising_builder._mega_spill, shaders/led_wall_spill.gdshader): additives Quad 3 cm vor der eigenen
## Fassade, von der Bildunterkante abwärts, in der Farbe der Leuchtleisten. Kein Licht, 1 Draw Call je Wand. Eigener
## Unterschalter: MEGA_WALL_GLOW aus (oder SW2_MEGA_GLOW=0) nimmt nur die Zunge weg, MEGA_WALL_POOL aus beide Teile.
const MEGA_WALL_GLOW := true
const MEGA_GLOW_STRENGTH := 0.3               # (13.11. von 0,4: las sich als flache Farbfläche) hellste Stelle, additiv: Scheibe 2,2 + 0,4 blüht kaum stärker als vorher; über 0,5 kippen Fenster ins Pfirsich
const MEGA_GLOW_LENGTH := Vector2(5.0, 8.0)   # Länge = 0,6 x Bildhöhe, in diesen Grenzen (endet spätestens über dem Vordach)
const MEGA_GLOW_HIGH_EDGE := 12.0             # hängt die Wand-Unterkante höher als so über dem Hausfuß (das Bild endet bei rund 13 m) …
const MEGA_GLOW_LENGTH_HIGH := 12.0           # … wird die Zunge so lang: Es soll mehr als ihr Schweif ins Bild reichen
const MEGA_GLOW_REACH_DIV := 3.0              # (13.11. von 2,2: steiler, damit der Verlauf durch die Palettenstufen läuft) Reichweite (noch 1/e der Stärke) = Länge / diesen Wert. Wird der Putz grau: größer = steiler
const MEGA_GLOW_STREAKS := 0.3                # senkrechte Bahnen gegen die Stufen der 40-Farben-Palette
## Ausbaustufe: Plakatwände mischen die unterste Bildzeile in die Zunge (textureLod, ein Material je Motiv). Video und
## Holo bleiben bei der Leistenfarbe. Bleibt AUS (Entscheidung 12.11.): eine Farbe je Wand.
const MEGA_GLOW_IMAGE := false
const MEGA_GLOW_IMAGE_MIX := 0.7
## LICHTTEPPICH: Lichtlache (LIGHT_POOLS) als Streifen auf Gehweg und Fahrbahn vor der Wand, in der Farbe der
## Leuchtleisten. Liegt weiter draußen als Schaufenster-, Eingangs- und Turm-Lache (der Wandfuß gehört denen) und ist
## die dunkelste. Wände ab 60 m² können zusätzlich den LED-Projektor tragen: dort noch dunkler, nie weiß.
const MEGA_POOL_DARKEN := 0.1                 # (13.11. von 0,35: der Teppich war kaum zu sehen) Abdunklung der Teppichfarbe
const MEGA_POOL_DARKEN_BIG := 0.2             # (13.11. von 0,5) Wände ab 60 m² (led_wall_light.MIN_AREA)


static func mega_pool_on() -> bool:
	return switch_on(MEGA_WALL_POOL, "SW2_MEGA_POOL")


static func mega_glow_on() -> bool:
	return mega_pool_on() and switch_on(MEGA_WALL_GLOW, "SW2_MEGA_GLOW")


# --- ZIVILKLEIDUNG „etwas futuristischer“ (2026-11-13) ----------------------------------------------------------
## Nutzer 2026-11-13: „kleidung der npc etwas futuristischer.“ – die ZIVILISTEN (Straße, Etagenbewohner, Insassen) tragen
## Regenstadt-Farben mit einem Signal, Farbblöcke, Stehkragen, höchstens EINE Linie (matte Paspel oder Leuchtlinie) und
## neue Muster statt Karo (humanoid_builder._civilian_future, shaders/body_skin.gdshader). Uniformen, Techniker, Arzt,
## Hostess und Punk bleiben. Aus (oder SW2_CIV_FUTURE=0) = Zivilisten wörtlich wie vorher. Stadtwürfel und Vielfalt-Würfel
## sind in beiden Stellungen dieselben: Körperbau, Frisur, Schnitt, Mantel ja/nein je Person gleich.
const CIV_FUTURE := true


static func civ_future_on() -> bool:
	return switch_on(CIV_FUTURE, "SW2_CIV_FUTURE")


# --- Verfall: die Stadt ist ein dreckiges Cyberpunk-Dystopia, keine Modellstadt (2026-10-08) ---------------------
## Nutzer: "die stadt ist viel zu sauber, es ist ein dystopischer cyberpunk". Eine Vorgabe fuer alles, was verwahrlost
## aussehen soll. DECAY ist der Shader-Global sw2_decay (shaders/grime.gdshaderinc): Dreck, Risse, Oel, Rost, Flicken,
## Muell und Graffiti auf Fassaden, Strassen, Gehwegen und Daechern, dazu vernagelte und zerbrochene Fenster.
## 0 = frisch geputzt wie frueher, 1 = Vorgabe, bis 1,6 im F10-Panel (FACADE, "City decay").
const DECAY := 1.0
## Kabelstraenge zwischen den Haeusern und Waescheleinen ueber die Strassen (world/street_wires.gd). Eigener Wuerfel,
## zieht nichts aus dem Stadt-RNG. DENSITY ist ein Faktor auf die Zahl (0 = nichts).
const STREET_WIRES := true
const STREET_WIRES_DENSITY := 1.0
## Kleinteile (Poller, Kisten, Aufbauten ... alles aus material_library.make()) tragen eine Schmutztextur in Weltkoordinaten.
const PROP_GRIME := true
## WOHLSTAND UND LICHT JE STADTTEIL (world/district_lighting.gd, data/district_decay.gd): Ärmere Viertel leuchten weniger – ein
## Teil der Straßenlaternen ist ausgefallen oder flackert, Neonreklame fällt weg oder ist gedimmt, weniger Fenster brennen,
## die Fahrbahnmarkierungen sind verblasst. false = überall gleich hell wie früher.
const DISTRICT_LIGHTING := true
## LICHTFARBEN DER EINGÄNGE UND BRÜCKEN je Stadtteil (Nutzer 2026-11-30: „die Tunneleingänge sehen noch nicht richtig aus pro
## District“): Kiosks und Brücken leuchten in den zwei Farben des Viertels (DistrictDecay.LIGHT_TONES = gr_street_tone in
## grime.gdshaderinc) statt im stadtweit gleichen Cyan bzw. gewürfelten Neon. false = alte Farben.
const UNDERGROUND_DISTRICT_COLORS := true

# --- Innenräume: Licht, Material, Oberflächen (2026-09-23) ------------------------
## WARUM DIESER BLOCK: Die Etagen waren heller als die Straße (Bildmitte 0,30–0,49 gegen 0,15–0,22) und
## völlig flach. Der Grund lag nicht bei den Lampen, sondern im MATERIAL: Boden, Wände und jedes Möbel
## trugen das Figuren-Material (material_library.character) mit Eigenleuchten 0,5 und Randlicht 0,7 – die
## Etage leuchtete aus sich selbst, und kein Kegel und kein Schatten konnte darin noch etwas modellieren.
## Dazu floss der Mond durch die fehlende Decke, kein einziges Möbel warf Schatten, und je Etage stand
## im Schnitt EIN Strahler. Die Werte hier hängen zusammen – einzeln verstellt kippt das Bild von
## Flutlicht in ein Kellerloch.
const INTERIOR_MATERIALS := true   # false = alter Zustand (character() für alles)
## Eigenleuchten der WÄNDE (senkrechte Flächen unter senkrechten Strahlern bekommen kaum Licht ab).
## Boden und Möbel haben KEINS – sie stehen im Kegel. 0,12 bleibt weit unter der Glow-Schwelle 1,6.
const INTERIOR_WALL_GLOW := 0.12
## Ab dieser Stückhöhe wirft ein Möbel Schatten (interior_kit.Floor.put). Darunter – Becher, Tastatur,
## Papier – lohnt es nicht: Man sieht den Schatten nicht, die Schattenkarte zahlt ihn trotzdem.
const INTERIOR_SHADOW_MIN := 0.75
## MOND AUS DEM INNENRAUM HALTEN. Beim Aufschneiden verliert die Hülle ihre Schatten und die Etage hat
## keine Decke – das kühle Mondlicht (0,45, 60 Grad hoch) lag danach schattenlos und gleichmäßig auf jeder
## Etage, in Bar, Klinik und Serverhalle derselbe Blauschleier. Statt einer Deckenplatte (die ihren Schatten
## auf die Straße geworfen hätte) laufen alle Etagenteile auf einer eigenen SICHTEBENE, die der Mond auslässt.
## Figuren bleiben auf der normalen Ebene: Sie bekommen weiter Mondlicht und heben sich damit ab.
const INTERIOR_NO_MOON := true
const INTERIOR_VISUAL_LAYER := 2   # Sichtebene 2 (1 ist die Stadt); nur der Mond lässt sie aus
## UNTERGRUND (Plan „Keller, Kellereingänge, Tunnel und Brücken“, 2026-10-19): Keller und Tunnel laufen auf einer DRITTEN
## Sichtebene (Levels.visual_layer). Sie lassen ALLE Lichter von oben aus – der Mond, die statischen Stadtlichter
## (light_culler), die Scheinwerfer von Wagen und Drohnen und die Suchscheinwerfer: Unter der Erde gibt es kein Mondlicht,
## und eine Straßenlaterne leuchtet nicht durch den Boden in den Keller. Unabhängig von INTERIOR_NO_MOON.
const UNDERGROUND_VISUAL_LAYER := 3
## Lichtmaske für alles, was nur OBEN leuchtet: alle 20 Sichtebenen außer dem Untergrund. Die Innenraum-Ebene 2 bleibt
## BEWUSST drin – Laternen und Leuchtreklamen fallen heute durch Fenster und Schnitt in die Etagen, das soll so bleiben.
## Der Mond lässt zusätzlich die Ebene 2 aus (world_environment_builder: SURFACE_LIGHT_MASK & ~Innenraum-Bit).
const SURFACE_LIGHT_MASK := 0xFFFFF & ~(1 << (UNDERGROUND_VISUAL_LAYER - 1))
## Oberflächen: Fliesen, Estrich, Gewebe, Dielen, Wandpaneele als nahtlose Graustufen-Textur über der
## Grundfarbe (procedural_textures.interior_surface). Ohne sie ist eine 53-m-Etage eine einzige glatte Fläche.
const INTERIOR_TEXTURES := true
const INTERIOR_TEXTURE_SCALE := 0.5   # Texturkachel = 2 m Welt (Fliese 0,5 m, Diele 0,25 m breit)
## LICHTLACHE unter jedem Deckenstrahler: ein additives Quad in Strahlerfarbe auf dem Fußboden. Es malt
## den Lichtfleck dorthin, wo die physikalische Abnahme ihn nur andeutet – derselbe Trick wie draußen
## unter den Leuchtreklamen (mesh_factory.light_pool).
const FLOOR_LIGHT_POOLS := true
## 0,19: Seit die Lichtkegel aus sind (INTERIOR_LIGHT_CONES), ist die Lache der EINZIGE gemalte Hinweis
## darauf, wo eine Lampe hängt. Mehr als 0,22 und der Fleck wird eine weiße Scheibe.
const FLOOR_LIGHT_POOL_ALPHA := 0.19

# --- Innenräume, zweiter Ausbau (2026-09-23) --------------------------------------
## WARUM DIESER BLOCK: Nach dem ersten Ausbau stimmten Material und Kegel, aber gemessen lagen 95,5 % aller
## farbigen Innenraum-Bildpunkte im 60-Grad-Fenster Cyan bis Blau (warme Töne: 2,7 %), in einer 2800-m²-Halle
## waren 21,5 % der Fläche unter Leuchtdichte 0,08 und die Hälfte unter 0,15, und es gab in der ganzen Stadt
## KEIN EINZIGES Deckenteil – das Licht kam sichtbar aus dem Nichts.

## 1. WARMES GEGENLICHT. Die Strahlerprofile sind fast alle kühl, der Mond ist raus, das Viertel zieht
## nochmal ins Kalte: Blau auf Blau. Jede zweite Lampe wird deshalb zur GEGENLAMPE und zieht zur warmen
## Farbe – der Standardgriff Schlüssellicht kalt, Fülllicht warm. Erst im Gegensatz liest sich Neon als Neon.
const INTERIOR_WARM_FILL := true
## 0,68/0,42 statt 0,60/0,28: Der gesättigtere Ton war ein Natriumorange und zog dem Raum Helligkeit ab
## (die Leuchtdichte der Farbe selbst ist niedriger). Dieser hier liest sich immer noch klar warm.
const INTERIOR_WARM_TINT := Color(1.0, 0.68, 0.42)
const INTERIOR_WARM_MIX := 0.8     # wie weit die Gegenlampe zur warmen Farbe gezogen wird
const INTERIOR_WARM_ENERGY := 0.85  # Anteil der Energie einer Hauptlampe (sie soll füllen, nicht führen)

## 2. SICHTBARER LICHTKEGEL. Der volumetrische Nebel zeigt die Innenkegel praktisch nicht (die Etage ist nur
## 3 m hoch). Ein additiver Kegel unter jedem Strahler macht sie sichtbar (shaders/interior_cone.gdshader –
## dort steht auch, warum der Shader der Suchscheinwerfer hier NICHT taugt und die Etage damit weiße Flecken
## bekam). Der sichtbare Schacht ist mit Absicht SCHMALER als der Lichtkegel selbst: So sieht eine
## Deckenleuchte aus – ein schlanker Strahl über einem weiten Lichtfleck. Ein Schacht in voller
## Kegelbreite deckte den ganzen Fleck ab und wurde zur milchigen Glocke.
## AUS. Gemessen und vom Spieler bestätigt: Aus 50 Grad Kameraneigung sieht man dem Schacht fast von oben
## zu. Sein helles Ende an der Lampe ist dann eine kleine, additiv gesättigte Fläche, aus der der Bloom eine
## weiße Scheibe von rund anderthalb Metern macht – acht davon je Etage, und sie erschlugen die Einrichtung.
## Der Nachweis lief über drei Läufe mit je einem abgeschalteten Teil: ohne Lichtlachen blieben die Scheiben,
## ohne Lampenkörper auch, ohne Kegel waren sie weg. Der Shader (shaders/interior_cone.gdshader) bleibt samt
## Begründung liegen; auf true sieht man die Schächte, mit dieser Nebenwirkung.
const INTERIOR_LIGHT_CONES := false
const INTERIOR_CONE_INTENSITY := 0.45
const INTERIOR_CONE_ANGLE := 26.0    # halber Öffnungswinkel des SICHTBAREN Schachts, in Grad

## 3. DECKENWELT. Über der Schnittkante (Wände 1,1 m) ist Luft bis 3 m. Ein Lampenkörper mit Linse an jedem
## Strahler, Schienen und Rohre darüber sowie ein schmales Gesims innen an der Wandkrone geben der Etage ein
## OBEN, ohne sie zuzudecken: Aus 50 Grad sieht man an ihnen vorbei auf den Boden.
const INTERIOR_CEILING := true
## LAMPENKÖRPER an jedem Strahler: AUS. Sie hingen als helle Felder über der Etage und nahmen ihr mehr
## Aufmerksamkeit, als sie ihr gaben ("die sehen eh doof aus"). Das Oben kommt jetzt allein aus Schienen,
## Rohren und Ventilatoren – die sind dünn, dunkel und stören den Blick auf den Boden nicht.
const INTERIOR_LAMP_BODIES := false
const INTERIOR_SOFFIT := true
const INTERIOR_SOFFIT_DEPTH := 0.22   # wie weit das Gesims in den Raum ragt

## 4. HALLENLICHT. FLOOR_LIGHT_MAX galt für die 200-m²-Etage wie für das 2800-m²-Erdgeschoss: eine Lampe je
## 280 m². Ab FLOOR_LIGHT_HALL_AREA gilt deshalb der größere Deckel. Mehr kostet Lichtzeit, darum steigt er
## nicht mit der Fläche weiter – der Rest kommt aus Reichweite und Lichtlachen.
## NICHT NUR DER DECKEL. Gemessen an einer 400-m²-Etage: Sie fordert bei 62 m² je Strahler nur SIEBEN an,
## der Deckel von 10 band also gar nicht – und trotzdem lagen 21,5 % ihrer Fläche unter Leuchtdichte 0,08.
## Ab FLOOR_LIGHT_HALL_AREA sinkt deshalb auch die Fläche je Strahler (DENSITY), erst dann stehen mehr.
const FLOOR_LIGHT_HALL_AREA := 240.0
const FLOOR_LIGHT_HALL_DENSITY := 0.62
const FLOOR_LIGHT_MAX_HALL := 20

## 5. BILDSCHIRME. Jeder Monitor, jedes Preisschild und jede Monitorwand war eine glatte Leuchtfläche.
## shaders/interior_screen.gdshader gibt ihnen Zeilen, wandernde Balken, Blöcke und gelegentliches Flackern.
const INTERIOR_SCREENS := true

## 6. BODENZONEN. Teppichinseln, aufgemalte Warnstreifen und Laufwege, Schmutzfahnen vor Türen. Der Boden war
## je Raum EIN Ton – draußen hat die Straße Pfützen und Abrieb, innen gab es nichts dergleichen.
const INTERIOR_FLOOR_ZONES := true

## 7. WANDBANDE. Sichtbar sind 1,1 m Wand, davon 6 cm Leuchtleiste. Waagerechte Rohre, Kabelkanäle, Kästen
## und Leuchtschrift füllen sie – alles unter 1,04 m, darüber hätte es nichts mehr hinter sich.
const INTERIOR_WALL_DETAIL := true

## 8. BEWEGUNG. Innen war alles starr, während draußen Regen, Nebel, Staub und Dampf laufen. Flackernde
## Röhren, drehende Ventilatoren und blinkende Statusdioden – alles ohne Physik, nur über _process.
const INTERIOR_MOTION := true
const INTERIOR_FLICKER_CHANCE := 0.14   # Anteil der Lampen mit Kontaktfehler

## 9. MÖBEL. Alles stand achsparallel auf dem Raster. Ein knappes Grad Drehung und ein paar Zentimeter
## Versatz nehmen den Rasterblick, ohne dass ein Möbel in der Wand steckt.
const INTERIOR_FURNITURE_JITTER := true
const INTERIOR_FURNITURE_YAW := 0.04    # Bogenmaß (2,3 Grad) – mehr sieht nach Erdbeben aus
const INTERIOR_FURNITURE_SHIFT := 0.06  # Meter

## 10. TÜRLICHT UND SPIEGELBODEN. Aus jeder Ladentür fällt ein Lichtfleck auf den Gehweg. Böden in Läden und
## Lobbys bekommen niedrige Rauheit: Draußen war die Spiegelung bei 50 Grad Kameraneigung nutzlos, weil nichts
## zum Spiegeln dastand – innen steht das Spiegelbild (Möbel, Leuchtleisten) direkt daneben.
const INTERIOR_DOOR_SPILL := true
const INTERIOR_DOOR_SPILL_ALPHA := 0.20
const INTERIOR_GLOSSY_FLOOR := true
const INTERIOR_FLOOR_ROUGHNESS := 0.42  # nur für glänzende Nutzungen; matte Böden bleiben bei 0,85

# --- Helligkeit und Licht ---------------------------------------------------------
const BRIGHTNESS := 1.15          # Belichtung beim Start (1.0 = neutral)
const BRIGHTNESS_MIN := 0.6
const BRIGHTNESS_MAX := 4.0
const BRIGHTNESS_STEP := 0.2      # pro Tastendruck +/-
const AMBIENT_LIGHT_ENERGY := 0.28 # Grundhelligkeit; niedrig = mehr Hell-Dunkel, das Licht kommt von Lampen und Neon
const MOON_ENERGY := 0.45

## Glow (Leuchten um helle Stellen). Die Schwelle ist der wichtigste Wert: alles darüber blüht.
## Bei 1.0 (Godot-Standard) blüht die gesamte Fläche jedes Leuchtschildes und brennt zu Weiß aus.
const GLOW_THRESHOLD := 1.6       # ab welcher Helligkeit etwas blüht (nur die Spitzen, nicht die Fläche)
const GLOW_SCALE := 1.2           # wie steil es über der Schwelle zunimmt (Godot-Standard 2.0)
const GLOW_INTENSITY := 0.7       # Stärke des Scheins (additiv, darum weniger als vorher)
const GLOW_STRENGTH := 1.1
## Gewichte der Glow-Stufen: kleine Stufen = enger, pixeliger Schein; große = weiches Verschmieren
const GLOW_LEVELS := [0.4, 0.9, 0.7, 0.0, 0.0, 0.0, 0.0]

## Leuchtstärken der großen Flächen. Dünne Neonleisten dürfen hell sein, ganze Bildschirme nicht –
## sonst kippen sie nach Tonemapping und Palette ins Weiß und ziehen einen breiten Halo.
const SCREEN_BRIGHTNESS := 1.15   # Holo-Werbeflächen (holo_billboard)
const VIDEO_BRIGHTNESS := 1.3     # Bildschirme mit Videowerbung (video_screen)
const PROJECTION_FACTOR := 0.72   # Dämpfung aller Holo-Projektionen (addieren sich in dichten Vierteln mehrfach)
const PROJECTION_VIDEO := 0.9     # Videohelligkeit in Projektionen
const NEON_LABEL_BOOST := 1.8     # HDR-Faktor der Leuchtschriften (Label3D-modulate)

## Figuren in der dunklen Stadt lesbar halten (material_library.character):
const CHARACTER_GLOW := 0.5       # Eigenleuchten der Kleidung/Haut (0 = aus, bleibt unter der Glow-Schwelle)
## Weicher Mantel der Agenten (SoftBody3D, soft_coat.gd) statt der zwei starren Schöße. false = wie früher.
const SOFT_COAT := true
## Weicher Stoff (Mäntel, Capes, lange Haare) – Vorgabe des Menüschalters SOFT BODIES (graphics_settings „soft_bodies“).
## Passanten (Polizei, Zeloten, Langhaarige): nur die nächsten SOFT_COAT_NPC_MAX (Vorgabe des Reglers „soft_npc_max“, je Capes
## und Haare) innerhalb von SOFT_COAT_NPC_RANGE Metern um den Kamera-Pivot simulieren wirklich, alle anderen bleiben starr.
const SOFT_COAT_NPC_MAX := 16
const SOFT_COAT_NPC_RANGE := 36.0
## LASTREGLER des Passanten-Stoffs (soft_coat_governor.gd, Stufe 1 2026-10-26): Steigt die geglättete ECHTE Bildzeit über
## SOFT_LOAD_HIGH_MS, bleiben nur die SOFT_LOAD_CAP nächsten Passanten-Stoffe weich; unter SOFT_LOAD_LOW_MS für SOFT_LOAD_HOLD
## Sekunden kommt der Menüwert zurück. In Ruhe ändert sich nichts (ruhige 11x11-Stadt: 13-20 ms).
const SOFT_LOAD_HIGH_MS := 23.0   # ruhige 11x11-Stadt liegt im Mittel bei 18-20 ms: dort soll nichts greifen
const SOFT_LOAD_LOW_MS := 19.0
const SOFT_LOAD_CAP := 4
const SOFT_LOAD_HOLD := 3.0
const CHARACTER_LIGHTEN := 0.12   # Aufhellung sehr dunkler Kleidungsfarben
## ECHTE KÖPFE (Nutzer 2026-10-26: „okay nimm den kopf für männer aus dem intro, und den kopf für frauen von der tänzerin“):
## Kopf mit Hals, Augäpfeln, Brauen und Lippen aus assets/models/heads (tools/heads/build_heads.py), Haarschalen und Leuchtbrille
## darauf angepasst, Helme/Kapuzen/Mützen unverändert. false = sofort zurück zum alten Loft-Kopf mit gemaltem Gesicht (face_marks).
const REAL_HEADS := true
## ECHTE KÖRPER (Nutzer 2026-10-26: „okay nur der kopf aleine sieht schelcht aus, der kröper muss eigentlich übernommen werden, grad
## die figuren die leicht bekleidet sind“): Rumpf, Oberschenkel, Unterschenkel, Ober- und Unterarm mit Hand aus assets/models/bodies
## (tools/heads/build_bodies.py: Frau = Holo-Tänzerin, Mann = MPFB-Mann, beide CC0) als starre Teile an den Gelenken des Rigs;
## Kleidung malt shaders/body_skin.gdshader aus Zonen. Gelenkmaße, Größen, Animation, Abtrennen, Sitzen bleiben. false = Lofts.
const REAL_BODIES := true
## FIGUREN BILLIGER ZEICHNEN (Leistung Stufe 3, Hebel 11, 2026-10-27): Der Körperkern der Passanten (Rumpf, Kopf, Ober-/Unterschenkel,
## Ober-/Unterarme samt Händen) wird als EIN Mesh im Vertex-Shader gehäutet (scripts/characters/figure_skin.gd,
## shaders/figure_skin.gdshaderinc) statt elf starrer Teile; die starren Teile bleiben unsichtbar als Rückfall im Rig. Aussehen gleich,
## gemessen ~1/3 weniger Figurenkosten. false (oder Env SW2_NO_FIGURE_SKIN=1) = starre Teile wie bisher.
const FIGURE_SKIN := true
## LEISTUNGSUMBAU WELLE B (2026-10-27): je Hebel ein Schalter, zur Laufzeit umschaltbar (der Messtreiber schaltet ihn im selben Lauf
## ab und an – Lauf-gegen-Lauf streut zu stark). Umgebung SW2_<NAME>=0 schaltet ab, =1 an.
## AI_LOD: Wache Passanten AUSSERHALB des Bilds (walker.anim_stride_self > 1, vom Aktivitätsmanager gesetzt), die nicht kämpfen,
##   fliehen, folgen oder springen, entscheiden nur jeden walker.LOD_STRIDE-ten Physikschritt (Ziel erreicht? Wartezeit? Festgesteckt?
##   nächster Wegpunkt) – die aufgelaufene Zeit kommt mit. Bewegung, move_and_slide und Animationstakt bleiben unverändert.
static var AI_LOD := OS.get_environment("SW2_AI_LOD") == "1"
## RVO_LOD: Dieselben Figuren außerhalb des Bilds rechnen ohne Ausweichen (RVO), solange kein anderer wacher Mensch näher als
##   walker.RVO_NEAR ist – sie bewegen sich dann direkt im eigenen Physikschritt (walker._rvo_lod).
static var RVO_LOD := OS.get_environment("SW2_RVO_LOD") == "1"
## PATH_DEDUPE: Ein Laufbefehl (walker.move_to) an fast dieselbe Stelle wie das laufende Ziel (walker.DEDUPE_DIST, gleiche Höhe,
##   gleiche Ebenen), kurz nach dem letzten (DEDUPE_AGE_MS), solange der Weg noch läuft, sucht KEINEN neuen Weg – der
##   NavigationAgent rechnet sonst bei JEDER Zuweisung von target_position neu (auch bei gleichem Wert). Halte-Befehle, Ziele in
##   Reichweite, Agenten des Spielers und alles nach einer Ankunft gelten immer.
static var PATH_DEDUPE := OS.get_environment("SW2_PATH_DEDUPE") != "0"
## COAT_PACING: Gemessen (Schwenk 11x11, 2026-10-27): Die Ruckler beim Kameraschwenk sind NICHT das Aufwachen (3,5 Weckungen/s,
##   5 Wegsuchen/s), sondern der Neuaufbau weicher Passanten-Stoffe – 83 Aufbauten in 32 s Schwenk zu je 7,8 ms (SoftBody3D
##   anlegen, Jolt backt die Kanten), oft zwei im selben Physikschritt (Physik-Skripte 12–20 ms in einem Bild). Mit dem Schalter:
##   Passanten-Stoffe (budgetiert) bauen höchstens einen je soft_coat.BUILD_GAP Physikschritte, und solange die Kamera schneller
##   als soft_coat.PAN_HOLD_SPEED (m/s) schwenkt, gar keinen – wer gerade dran wäre, zeigt so lange seine starren Teile (wie bei
##   vollem Budget). Agentenmäntel sind nicht betroffen.
static var COAT_PACING := OS.get_environment("SW2_COAT_PACING") != "0"
## PHYS_30HZ (VERSUCH, Vorgabe AUS – nur über Umgebung SW2_PHYS30=1): Physik mit 30 statt 60 Schritten je Sekunde und
##   Physik-Interpolation (main._ready). Gemessen 2026-10-27: Physik-Anteil halbiert (Gefecht bis −4..−10 ms), Figuren laufen
##   sogar GLATTER (sichtbares Tempo schwankt 13 % statt 70–79 % bei > 60 FPS). ABER: der weiche Stoff (SoftBody3D) wird nicht
##   interpoliert – der Agentenmantel zittert gegen den Körper (Abweichung 6 cm statt 1 cm, Spitzen 0,85 m), und Stoff mit
##   halber Schrittzahl verhält sich weicher (Kanten bei 60 Hz gebacken). Offen außerdem: reset_physics_interpolation bei allen
##   Versetzungen (Fahrzeug, Aufzug, Etage, Beam, Klon, Neuaufbau), Verkehr bewegt sich in _process, Taktzähler in Physikschritten
##   (Wachen, Rang, Aufbau-Takt) laufen halb so oft. Siehe Gedächtnis firefight-performance.
static var PHYS_30HZ := OS.get_environment("SW2_PHYS30") == "1"
const GLOBAL_ILLUMINATION := true # SDFGI: Neonschilder und Fenster werfen farbiges Licht auf Boden und Wände
## SSIL (Screen-Space Indirect Lighting): das FEINE Streulicht, das SDFGI mit seinen 0,25-m-Zellen nicht
## auflöst – ein Neonschild färbt die Wand direkt daneben, eine Laterne den Bordstein unter sich.
## Kostet Bildzeit statt Render-CPU, und genau davon ist hier Luft (GPU 2–6 ms von 16,6 ms).
## Ersetzt zusammen mit SDFGI die Füll-Rundumlichter der Laternen (STREET_LIGHT_FILL).
const SSIL := true
const SSIL_INTENSITY := 0.9
const SSIL_RADIUS := 3.0
const GROUND_HAZE := false        # Bodennebel, der die Neonfarben aufnimmt (kostet etwa 5 FPS)
const FOG_VOLUME_RESOLUTION := 128 # Auflösung des volumetrischen Nebels (Godot-Standard 64)
const FOG_VOLUME_DEPTH := 96       # Tiefenschichten des Nebels (Godot-Standard 64)
const STREET_LIGHT_ENERGY := 10.0 # Lichtkegel der Straßenlaternen
## Jede Laterne trug zusätzlich ein schwaches Rundumlicht (Energie 0,5, Reichweite 6 m) für die Fassaden
## daneben – bei rund 450 Laternen also 450 Lichter extra. Lichter sind in dieser Stadt der teuerste
## Posten überhaupt (gemessen bei Zoom max: mit allem an 46 FPS, ohne die Omnis 104 FPS). Die Wand neben
## der Laterne hellt jetzt SSIL auf, das kostet GPU statt Render-CPU.
const STREET_LIGHT_FILL := false  # true = das alte Rundumlicht je Laterne zurückholen
## WIND. Baumkronen und Dachfahnen schwingen im VERTEX-Shader (shaders/wind_sway.gdshader): kein bewegter
## Knoten, keine Zeile GDScript je Bild. Bei Regen weht es stärker (weather.gd).
const WIND_STRENGTH := 1.0
const WIND_SPEED := 1.1
const WIND_RAIN_FACTOR := 2.1    # so viel stärker bei vollem Regen
## Dachaufbauten: Wassertanks, Lüfterhauben, Satellitenschüsseln, auf hohen Häusern ein Banner. Bei
## Kameraneigung 50 Grad sieht man Dächer dauernd, und sie trugen bisher nur eine Platte und ein paar
## Klimakästen. Alles aus dem geteilten Mesh- und Material-Cache, also wenige zusätzliche Draw Calls.
const ROOF_CLUTTER := true
const SEARCHLIGHT_COUNT := 10     # schwenkende Suchscheinwerfer (0 = aus)
## ECHTE SCHATTEN VON LATERNEN. Bisher warf kein einziges Positionslicht der Stadt Schatten (bei mehreren
## tausend Lichtern zu teuer), deshalb sah eine Figur unter der Laterne aus wie aufgeklebt und der Fleck
## aus contact_shadows.gd war nur ein Pflaster. Jetzt bekommen die NÄCHSTEN Laternen im Bild einen echten
## Schatten – light_culler.gd sucht sie jeden Takt neu. Die Zahl ist eine harte Obergrenze: Schatten sind
## der einzige Posten dieser Ausbaustufe, der Render-CPU kostet (und die ist hier der Flaschenhals).
## Im Grafik-Panel (F10) regelbar, daneben stehen FPS und Render-CPU-Zeit.
const SHADOW_LIGHT_COUNT := 6     # so viele Laternen werfen gleichzeitig Schatten (0 = aus wie früher)
const SHADOW_LIGHT_RANGE := 55.0  # nur Laternen so nah an der Kamera kommen überhaupt infrage
const SHADOW_ATLAS_SIZE := 4096   # Schattenkarte des 3D-Viewports (SubViewport-Standard wäre 2048)
## LED-WAND ALS LICHTPROJEKTOR (Godot 4.8, scripts/world/led_wall_light.gd): Die 1–2 nächsten GROSSEN Wände im Bild (ab 60 m²) werfen ihr
## Bild als weichen Farbschein auf die Straße. Standard AN seit 05.11.2026. Es kostet, sobald eine erfasste Wand leuchtet, also auch auf der normalen Straße, nicht nur davor (gemessen, Median: vor großer Wand +0,2 ms, tools/bench/bench.gd-Straße +0,49 ms mit stark streuenden Paaren +0,03/+0,76/+0,68, leerer Platz ohne leuchtende Wand −0,03 ms). Bei false werden
## Skript und Shader nicht geladen. SW2_LED_LIGHT=1 oder 0 schlägt diese Konstante.
const LED_WALL_LIGHT := true

# --- Große Stadt: Sichtweiten und Ruhezonen --------------------------------------
## Sichtweiten (Abstand zur Kamera, nicht zum Pivot – bei Zoom max steht die Kamera 70 m vom Pivot entfernt)
const DETAIL_RANGE_TINY := 80.0     # Meshes unter 1 m (Körperteile, Kisten, Laternenköpfe)
const DETAIL_RANGE_SMALL := 110.0   # unter 2,5 m (Automaten, Bänke, Schilder)
const DETAIL_RANGE_MEDIUM := 150.0  # unter 6 m (Litfaßsäulen, Bildschirme, Vordächer)
const LABEL_RANGE := 110.0          # Leuchtschriften (Label3D)
## Lichter: sichtbar bis Reichweite x Faktor (Neon 4 m -> 90 m, Laterne 11 m -> 132 m), davor weich ausblenden
const LIGHT_RANGE_FACTOR := 12.0
const LIGHT_RANGE_MIN := 90.0
const LIGHT_RANGE_MAX := 170.0
const LIGHT_FADE := 20.0
## Ruhezonen: Passanten und Autos außerhalb dieser Abstände zum Kamera-Pivot bzw. zu jedem Agenten ruhen
## (keine Physik, kein Ausweichen, kein Verkehr) – erst in der Nähe wachen sie wieder auf
const ACTIVE_RADIUS_CAMERA_BASE := 30.0   # Wach-Radius um den Kamera-Pivot = BASE + PER_ZOOM x Kameraabstand
const ACTIVE_RADIUS_PER_ZOOM := 0.8      # (Zoom 45 -> 66 m, Zoom max 70 -> 86 m; fernste Bildecke: 52 bzw. 81 m)
const ACTIVE_RADIUS_AGENT := 45.0        # um jeden Agenten (größer als jede Sicht-, Zeugen- und Kontrollweite)
const ACTIVE_HYSTERESIS := 15.0          # einschlafen erst so weit außerhalb der Wach-Radien
const ACTIVITY_TICK := 0.3
const WALK_TARGET_RADIUS := 60.0         # Passanten suchen sich Ziele in dieser Nähe (nicht quer durch die Stadt)
const CAMERA_MARGIN := 6.0          # Kamera-Pivot bleibt so weit innerhalb des Stadtrands
const AD_VIDEO_CHANCE := 0.5      # Anteil der passenden Werbebildschirme, die ein Video statt Holo-Grafik zeigen
## PLAKATE (ad_posters.gd): Anteil der großen Fassaden-Videowände, die statt Holo-Grafik oder Video ein
## festes Werbeplakat zeigen – ein echtes Bild, das über mehrere Etagen geht. Der Wurf kommt aus einem
## eigenen, aus der Hausposition geseedeten Würfel, nicht aus dem Stadt-RNG.
const AD_POSTER_CHANCE := 0.38
const POSTER_BRIGHTNESS := 2.0    # LED-Wand: heller als die Videowände (1,3), damit sie nachts trägt (Kurve im Shader)
## Plakate mit Heimat (ad_posters.gd "districts"/"near_types"): Dort trägt eine Riesenwand öfter ein Plakat, und
## meist das Heimat-Plakat – sonst ginge ein Bild für EIN Viertel unter den allgemeinen unter.
const AD_POSTER_HOME_CHANCE := 0.75
const AD_POSTER_HOME_SHARE := 0.7
const POSTER_NEAR_RADIUS := 100.0  # "in der Nähe von": gut ein Block (BLOCK_SPACING 73) in jede Richtung (vorher 90 bei 66)
const POSTER_MIN_WIDTH := 7.0     # Querformat: so breit muss es mindestens werden (Höhe folgt aus dem Format)
const POSTER_MAX_WIDTH := 22.0    # ein Querformat an einer 48-m-Front würde sonst 46 m breit
## Kleine Werbeflächen (Fassaden-Bildschirm, Dachtafel, Club-Tafel, Litfaßsäule, Riesenwand ohne Plakat) zeigen
## ebenfalls ein Plakatbild statt der Holo-Platzhalter (advertising_builder.image_for). Ein Bild passt, wenn sein
## Format höchstens so weit vom Format der Fläche abweicht (|ln(Verhältnis)|; 0,4 = Faktor 1,5) – der Shader
## schneidet den Rest ab ("cover"). Heimat-Bilder nehmen hier seltener den Platz ein als auf den Riesenwänden,
## sonst trüge im Rotlichtviertel jeder kleine Bildschirm dieselbe Geisha.
const SCREEN_IMAGE_ASPECT_TOLERANCE := 0.4
const SCREEN_HOME_SHARE := 0.35
## Dasselbe Motiv nicht zweimal in diesem Umkreis (m), solange es eine Alternative gibt. Gemessen vorher: 315 von
## 890 Bildern hatten dasselbe Motiv in 20 m, eine Dachtafel-Dose stand dreimal in einem Bild.
const IMAGE_REPEAT_RADIUS := 40.0
## Breite Tafeln (Format >= PANEL_ASPECT) zeigen eine REIHE hochformatiger Plakate (je etwa PANEL_TARGET breit/hoch)
## statt eines Querformats – es gibt kaum allgemeine Querformate, Neo-Kola stand auf 52 % aller Flächen. Ein
## Heimat-Querformat (Neon Pulse, Gene Pulse) bekommt die Tafel immer, ein allgemeines mit PANEL_SINGLE_SHARE.
const PANEL_ASPECT := 1.55
const PANEL_TARGET := 0.85
const PANEL_SINGLE_SHARE := 0.3
## HIMMELSWERBUNG MIT PROJEKTOR (advertising_builder.sky_projector): ein Projektor am Boden strahlt ein Hologramm
## hoch über die Stadt. Die Kamera schaut fest 40° nach unten (obere Bildkante 20° unter dem Horizont): Was höher
## hängt als sie, ist bei KEINEM Zoom sichtbar. Sie hängt beim Startzoom 36 etwa 23 m, bei Zoom 70 etwa 45 m hoch –
## die Werbung beginnt deshalb bei SKY_PROJECTOR_BOTTOM und kommt beim Herauszoomen oben ins Bild, im normalen Zoom
## sieht man Projektor und Strahl.
const SKY_PROJECTOR_BOTTOM := 22.0     # Unterkante der Werbung über dem Boden (m)
## Größe: Was hoch hängt, hängt nah an der Kamera (bei Zoom 70 zwei- bis dreimal näher als der Boden) und wirkt
## entsprechend größer – mit 18 m füllte die Geisha die halbe Bildfläche.
const SKY_AD_SIZE := 12.0              # längere Kante eines Plakats am Himmel (m)
const SKY_FIGURE_HEIGHT := 11.0        # Höhe der Hologramm-Figur über dem Startplatz (m)
const SKY_IMAGE_INTENSITY := 0.9       # additiv: große Fläche, unter der Glow-Schwelle bleiben
const SKY_NEAR_FADE := 20.0            # näher an der Kamera blendet das Himmelsbild aus (m)
## Ein dünner Strahl schreibt das Bild zeilen- und reihenweise (Wunsch 26.09.): alle SKY_WRITE_PERIOD s in
## SKY_WRITE_TIME s, SKY_WRITE_LINES Zeilen zu SKY_WRITE_COLS Zellen – je Zeile ~0,07 s (Nutzer: "schneller"; mit
## 6 s / 0,17 s je Zeile war es zu gemächlich). Strahl (sky_write_beam.gdshader) und Bild laufen auf derselben Uhr.
const SKY_WRITE_PERIOD := 7.0
const SKY_WRITE_TIME := 2.4
const SKY_WRITE_LINES := 36.0
const SKY_WRITE_COLS := 48.0
const SKY_BEAM_WIDTH := 0.14
## Zeichengeräusch des Schreibstrahls (DrawLong1.WAV aus dem Menü von Syndicate Wars, Wunsch 26.09.): läuft während der
## Schreibphase, leise und nur in der Nähe – das Ohr sitzt am Kamera-Pivot (camera_rig), also dort, wo man hinschaut.
const SFX_SKY_DRAW_PATH := "res://audio/sfx/sky_projector_draw.wav"
const SFX_SKY_DRAW_DB := -14.0
const SFX_SKY_DRAW_RANGE := 35.0
const SKY_PROJECTOR_CHANCE := 0.4      # Anteil der Grünanlagen und Wasserplätze mit Himmelsprojektor …
const SKY_PROJECTOR_SPACING := 150.0   # … mit so viel Abstand zum nächsten ("ein paar", nicht über jedem Platz)
## Höhe, die ein Plakat auf einer Fassade haben darf (m). Die Holo- und Videowände hören bei 15 m auf,
## ein Plakat darf höher: Es ist das eine Bild, das man aus der Ferne lesen soll.
const POSTER_MAX_HEIGHT := 26.0
## Anteil der Häuser im Vergnügungsviertel mit passender Fassade, vor denen eine freigestellte
## Holo-Figur steht (ad_posters.HOLO_FIGURES).
const HOLO_FIGURE_CHANCE := 0.45
## Holo-Tänzerinnen auf dem GEHWEG (vor Strip-Clubs, vor Rotlicht-Schildern, oben auf Litfaßsäulen): aus. Nutzer 2026-10-14:
## „bitte nicht auf dem Gehweg“. Dächer, Fassaden, Innenräume und die Vorplätze der Wahrzeichen bleiben.
const HOLO_DANCERS_ON_SIDEWALK := false
## Dasselbe im Pleasure District selbst (Nutzer 2026-10-14): Vor fast jedem Strip Club tanzt eine 3D-Holo-Tänzerin. Nur die
## bisherigen HOLO_FIGURE_CHANCE bekommen das Licht am Fuß (OmniLight-Budget), die übrigen leuchten nur selbst.
const HOLO_FIGURE_CHANCE_PLEASURE := 0.9
## NEBEL UND DISCOLICHT um die Holo-Tänzerinnen (effects/dancer_stage_fx.gd, Nutzer 2026-10-20: „auch nebel und discolichter für
## die tänzerinnen einbauen“): Bodennebel, farbige Strahlen, Lichtflecken, Spiegelkugel-Punkte und EIN echtes Licht je Anlage.
## Nur in Kameranähe und nur im Bild; Tänzerinnen dicht beieinander (eine Bühne) teilen sich eine Anlage. Env SW2_NO_STAGE_FX=1
## schaltet für Vergleichsläufe ab.
const STAGE_FX := true
const STAGE_FX_MAX_RIGS := 4           # so viele Anlagen gleichzeitig (die nächsten zum Kamera-Pivot)
const STAGE_FX_RANGE := 45.0           # draußen: waagerechter Abstand Tänzerin – Kamera-Pivot (m)
const STAGE_FX_RANGE_INSIDE := 32.0    # in einer gezeigten Etage
const STAGE_FX_CLUSTER := 3.5          # näher beieinander: eine gemeinsame Anlage (eine Bühne, m)
const STAGE_FX_BEAMS := 4              # Strahlen je Anlage (höchstens 6)
const STAGE_FX_FOG_PUFFS := 12         # Nebelschwaden je Anlage (draußen 1,4-mal so viele, größer und dünner)
const STAGE_FX_BEAM_GLOW := 1.0        # Kernhelligkeit der Strahlen (1,0 ≈ Kern 1,0 – unter der Glow-Schwelle 1,6)
const STAGE_FX_FOG := 1.0              # Deckkraft des Nebels
const STAGE_FX_SPOT_ENERGY := 1.0      # Leuchtkraft der Lichtflecken am Boden (Decals)
const STAGE_FX_MIRROR := 0.8           # Spiegelkugel-Punkte
const STAGE_FX_LIGHT_ENERGY := 2.6     # das eine echte Licht je Anlage (SpotLight3D, ohne Schatten)
const STAGE_FX_STROBE := 0.35          # Stroboskop am Ende jeder 32er-Phrase (0 = aus)
const STAGE_FX_GIANT := 8.0            # größere Figuren (Holo-Plaza 22 m) bekommen keine Anlage – sie haben ihre Säulen
const AD_VIDEO_ASPECT_TOLERANCE := 0.45  # so weit darf das Bildschirmformat von 3:2 abweichen
const SKY_AD_VIDEO_CHANCE := 0.75 # Anteil der Himmels-Werbungen über Kreuzungen, die ein Video zeigen

# --- Waffen: Magazin, Nachladen, Hitze (combat.gd, Werte je Waffe in weapon_stats.gd) ----
## Eine Waffe hat ein Magazin ("mag") und einen Vorrat ("ammo"). Ist das Magazin leer, legt sie "reload"
## Sekunden Pause ein und füllt aus dem Vorrat nach; ist der Vorrat leer, schweigt sie – bei den AGENTEN.
## Passanten bekommen am Ende des Nachladens immer ein volles Magazin: Eine Stadt, in der nach zehn Minuten
## niemand mehr schießt, wäre kein Gewinn (siehe combat._weapon_ready).
const WEAPON_HEAT_COOL := 0.30    # Hitze, die je Sekunde abfließt, wenn nicht gefeuert wird
const WEAPON_HEAT_READY := 0.35   # so weit muss eine überhitzte Waffe abkühlen, bis sie wieder feuert
const WEAPON_HEAT_WARN := 0.7     # ab hier färbt sich die Anzeige (agent_panel.gd)

# --- Kellerpfeiler unter Beschuss (combat._hit_pillar, destruction.pillar_hit) ----------------
## JEDE WAFFE BRICHT BETON (Nutzer 2026-10-20: „jede waffen können pfeiler zerstören, es bruacht nur länger als explossives“):
## Kugel, Laserschuss, Plasmalanze, Flammenstrahl, Blitz der Electron Mace und die Klinge des MD-9 nehmen einem Kellerpfeiler
## (pillar_kit.HEALTH = 100) Lebenspunkte – den Waffenschaden mal diesem Faktor. Sprengstoff bleibt der schnelle Weg (eine HE
## oder Remote am Pfeiler: sofort, destruction._pillar_blast). Gerechnet für EINEN Agenten im Dauerfeuer aus der Nähe, mit
## Magazin, Nachladen, Überhitzung und Feuertakt bei 60 Bildern (combat._weapon_ready / _spend_shot):
##   Uzi 0,10 -> 143 Treffer, ~22 s (fast der ganze Vorrat von 180)   Minigun 0,22 -> 75 Treffer, ~7 s (Überhitzung inklusive)
##   Scharfschützengewehr 0,16 -> 7 Treffer, ~10,5 s                  Pulse Laser 0,15 -> 24 Schuss, ~12 s (geladen schneller)
##   Electron Mace 0,18 -> 24 Schläge, ~14 s (geladen schneller)       Plasma Lance 0,30 -> ~5,5 s Strahl
##   Flammenwerfer 0,30 -> ~11 s (Takt je Feuerstoß, combat._flame)    MD-9 0,18 auf "flank_damage" 22 -> 26 Stiche, ~16 s
## Fehlschüsse verlängern das (Uzi-Streuung 4°: aus mehr als ~6 m geht ein Teil am 0,9-m-Schaft vorbei). Waffen ohne Eintrag
## (Cerberus-Turm über sentries.gd, Polizeiwagen, Drohnen) nehmen den Standardwert. Ohne Wirkung: Repulsor, Persuadertron,
## Clone Shield, Scanner, Medikits, Zeitblase, Kuppel, Stasis – sie richten keinen Schaden an.
const PILLAR_WEAPON_FACTOR := {
	"uzi": 0.10,
	"minigun": 0.22,
	"long_range_rifle": 0.16,
	"pulse_laser": 0.15,
	"electron_mace": 0.18,
	"plasma_lance": 0.30,
	"flamer": 0.30,
	"molecular_dissolver": 0.18,
}
const PILLAR_WEAPON_FACTOR_DEFAULT := 0.10
## ION MINE: Der Impuls bricht keinen Beton wie eine Sprengladung (destruction.explosion mit push_loose = false), schlägt aber
## Splitter heraus – sein Schaden mal diesem Faktor, mit derselben Abnahme wie eine Explosion im Keller (destruction.pillar_blast).
## 0,5: direkt am Pfeiler 25 – vier Minen.
const PILLAR_ION_FACTOR := 0.5

# --- Figuren-Rollen ---------------------------------------------------------------
const ROLE_AGENT := "agent"
const ROLE_CIVILIAN := "civilian"        # Zivilbevölkerung – unbewaffnet
const ROLE_DOCTOR := "doctor"            # Wissenschaftler (weißer Kittel) – unbewaffnet
const ROLE_PUNK := "punk"                # Unguided: Utopia-Chip defekt, langhaarige Punks in Lederjacken – schwer bewaffnet
const ROLE_POLICE := "police"            # Polizei: violetter Langmantel, silberner Helm und Schulterstücke, Uzi
const ROLE_SOLDIER := "soldier"          # Miliz-Operative: Tarnanzug, getarnte Weste und Schulterplatten, Feldmütze, Minigun / Pulse Laser
const ROLE_ZEALOT := "zealot"            # Zeloten der Church of the New Epoch: lavendelfarbener Überwurf, rote Kapuze und Schulterkuppeln, Electron Mace
const ROLE_PRIEST := "priest"            # Hohepriester der Church: Umhang mit Kapuze, Plasmalanze
const ROLE_RIVAL_AGENT := "rival_agent"  # EuroCorp-Agent (fremdes Syndikat): schwarzer Mantel – bewaffnet
const ROLE_HOSTESS := "hostess"          # Hostessen im Vergnügungsviertel: stehen vor ihren Häusern – unbewaffnet
## Zivilbevölkerung: unbewaffnet, gehört keiner Fraktion an – und tritt keine Möbel kaputt, die im Weg
## stehen (walker.kicks_furniture). Alle übrigen Rollen tun es.
const CIVIL_ROLES := [ROLE_CIVILIAN, ROLE_DOCTOR, ROLE_HOSTESS]
## FRAUEN NUR BEI ZIVILISTEN UND PUNKS (Nutzer 2026-10-13: „Nur Zivilisten können Frauen sein.“, gleich danach „Doch, Punks
## gibt es weibliche. Und Hostessen. Und Zivilisten.“ – davor schon „keine Polizistinnen“, 2026-09-24): Frauen gibt es in den
## zivilen Rollen (Zivilisten, Wissenschaftler, Hostessen) und bei den Unguided. Alle übrigen – Polizei, Miliz, Zeloten,
## Hohepriester, EuroCorp- und eigene Agenten, auch jede künftige Rolle – sind Männer, ebenso die Techniker (Kleidung eines Zivilisten, humanoid_builder.LOOK_TECHNICIAN) und damit jeder, der
## als Techniker startet oder einen klont. Die Spawner ziehen den Zufallswert fürs Geschlecht trotzdem und wenden erst
## danach diese Regel an; den Rest der Zufallsfolge hält humanoid_builder.build (FORMERLY_FEMALE_ROLES).
const FEMALE_ROLES := [ROLE_CIVILIAN, ROLE_DOCTOR, ROLE_HOSTESS, ROLE_PUNK]
## Rollen mit Waffen, die sich nicht mit dem einfachen Persuadertron überzeugen lassen
const HARD_ROLES := [ROLE_POLICE, ROLE_SOLDIER, ROLE_RIVAL_AGENT, ROLE_ZEALOT, ROLE_PRIEST]

# --- Fraktionen: wer bekämpft wen (npc_combat.gd, street_crime.gd) ----------------
## Fraktion je Rolle. Rollen ohne Eintrag (Zivilisten, Ärzte, Hostessen) gehören zu keiner Fraktion
## und kämpfen nie – sie rennen weg.
const FACTION_OF_ROLE := {
	ROLE_POLICE: "police", ROLE_PUNK: "unguided", ROLE_SOLDIER: "militia",
	ROLE_ZEALOT: "church", ROLE_PRIEST: "church", ROLE_RIVAL_AGENT: "syndicate",
}
## Wen eine Fraktion von sich aus angreift, sobald sie ihn nah und in freier Sicht hat.
## Die Polizei steht bewusst NICHT hier: Sie greift nur NPC an, die gerade GESCHOSSEN haben (npc_combat.has_fired,
## POLICE_SHOOTER_MEMORY_MS) oder ein Verbrechen begangen haben – eine gezogene Waffe allein reicht seit 2026-10-06
## nicht mehr (Nutzer: „Polizei schießt nur auf Einheiten, die schießen“). Für Agenten gelten die Fahndungsstufen.
const FACTION_ENEMIES := {
	"unguided": ["militia", "syndicate", "church"],
	"militia": ["unguided", "syndicate"],
	"syndicate": ["militia", "unguided"],
	"church": ["unguided"],
	"police": [],
}
## BUND (Nutzer 2026-10-06: „Militär und Polizei arbeiten zusammen“) – nur im Gefecht (npc_combat._allied,
## police_drones._feind, spiders._clear_line): kein Beschuss untereinander, nicht durcheinander hindurch (auch nicht
## durch Drohnen, Streifenwagen oder Spinnen), keine Vergeltung untereinander, gegenseitige Hilfe bei Beschuss.
## NICHT dazu: gemeinsame Fahndungstrupps, Spinnen-/Drohnenhilfe, gemeinsame Tarnung. Bei Figuren einer Mission
## entscheidet allein die Missionsseite.
const ALLIED_FACTIONS := {"police": ["militia"], "militia": ["police"]}
## So lange (ms) gilt ein NPC nach seinem letzten lauten Schuss als Schütze, gegen den die Polizei einschreitet
## (npc_combat.has_fired; combat.shots_fired meldet höchstens alle 0,5 s je Waffe, leise Waffen gar nicht).
const POLICE_SHOOTER_MEMORY_MS := 8000
const FACTION_SIGHT := 15.0       # so weit sehen sich verfeindete Fraktionen auf der Straße
const POLICE_DRAWN_RANGE := 17.0  # so weit schreitet die Polizei gegen einen NPC-Schützen ein (Name von früher)
const FIGHT_FLEE_RANGE := 11.0    # so nah an einem Gefecht rennen Zivilisten weg (bystanders.gd)

# --- Verbrechen der Unguided (street_crime.gd) -----------------------------------
const CRIME_INTERVAL := Vector2(20.0, 45.0)  # Abstand zwischen zwei Verbrechen in der ganzen Stadt
const CRIME_NEAR_CAMERA := 75.0   # nur dort, wo der Spieler es auch sehen kann
const CRIME_SHOOT_RANGE := 13.0   # so weit sucht sich ein Punk sein Opfer
const CRIME_CAR_RANGE := 15.0     # so weit sucht sich ein Punk einen abgestellten Wagen
const CRIME_CAR_JOYRIDE := Vector2(25.0, 50.0)  # so lange fährt er damit herum
const CRIME_CHANCE_CAR := 0.45    # sonst knallt er jemanden ab

# --- Gebäudeeinsturz: Wirkung auf die Umgebung ----------------------------------
## Unter dem Grundriss wird alles zermalmt (destruction.CRUSH_MARGIN). Darüber hinaus fliegen Trümmer:
## Wer im Umkreis steht, nimmt Schaden, der mit dem Abstand abfällt – ein Einsturz ist damit auch für den
## Trupp gefährlich, nicht nur für den, der darunter steht.
const COLLAPSE_BLAST_RANGE := 14.0   # so weit über den Grundriss hinaus reichen die Trümmer
const COLLAPSE_BLAST_DAMAGE := 55.0  # Schaden direkt an der Kante, linear bis 0 am Rand des Umkreises
const COLLAPSE_CAR_DAMAGE := 90.0    # Autos im Umkreis nehmen mehr ab (Blech statt Mensch)
## Kettenreaktion: Der Einsturz reißt Nachbargebäude an. Wer dadurch selbst einstürzt, reißt schwächer
## weiter (COLLAPSE_CHAIN_DECAY), sonst legt ein einziger Treffer die halbe Stadt um.
const COLLAPSE_CHAIN_RANGE := 16.0   # so weit über den Grundriss hinaus wird ein Nachbar angerissen
const COLLAPSE_CHAIN_DAMAGE := 700.0 # Strukturschaden an der Kante (Gebäude haben 260 bis 1500 Lebenspunkte)
const COLLAPSE_CHAIN_DECAY := 0.45   # so viel gibt ein mitgerissenes Gebäude noch weiter
const COLLAPSE_CHAIN_DELAY := Vector2(0.6, 1.8)  # Sekunden, bis der Nachbar nachgibt (gestaffelt, nicht gleichzeitig)
const COLLAPSE_CHAIN_MAX := 4        # so viele Nachbarn reißt ein Einsturz höchstens mit
## Staub: Ein Einsturz ist das größte Ereignis im Spiel und soll auch so aussehen. Die Ballen sind
## durchsichtige Flächen – viele große übereinander kosten Füllrate, deshalb die Obergrenze.
const COLLAPSE_DUST := 3.2           # Staubmenge (1 = sparsam, 3 = Staubwalze durch die ganze Straße)
const COLLAPSE_DUST_MAX := 260       # so viele Ballen höchstens je Einsturz (klein, sie überlappen sich)
const COLLAPSE_DUST_REACH := 2.4     # so viel weiter rollt der Staub in die Straßen als früher
const COLLAPSE_DUST_TIME := 9.0      # Sekunden, die der Staub nach dem Einsturz noch steht
## Kamerawackeln: Ein Einsturz bebt DURCHGEHEND – erst leise, während das Haus zittert, dann stärker,
## während es fällt, und ein harter Schlag beim Aufprall. Ein einzelner Stoß geht im Getöse unter.
const COLLAPSE_SHAKE := 1.0          # Gesamtstärke (0 = aus, 2 = Zahnplomben)
const COLLAPSE_SHAKE_TICK := 0.08    # so oft wird während des Sturzes nachgelegt (Sekunden)
## Wie stark je Stoß nachgelegt wird. Das Wackeln klingt mit 2,2 je Sekunde ab, ein Stoß von 0,18 wird
## also gerade wieder aufgezehrt – so entsteht ein gleichmäßiges Grollen statt eines Dauerausschlags.
## Größere Werte als etwa 0,4 lassen die Kamera am Anschlag kleben und machen den Einsturz unspielbar.
const COLLAPSE_SHAKE_TREMBLE := Vector2(0.20, 0.30)  # während das Haus zittert
const COLLAPSE_SHAKE_FALL := Vector2(0.30, 0.65)     # während es fällt (wird nach unten hin stärker)
const COLLAPSE_SHAKE_BREAK := 0.6                    # einmaliger Stoß, wenn es losbricht
const COLLAPSE_SHAKE_IMPACT := 1.2                   # einmaliger Schlag beim Aufprall
## GRÖSSE DES EINSTURZES (Nutzer 2026-10-08: „kleine Häuser wie Imbissbuden sollen nicht mit einem großen Grollen einstürzen, nur
## bei großen“): Das Gewicht 0..1 kommt aus dem Rauminhalt des Hauses (Grundfläche x Höhe, m³). Gemessene Größen: Kiosk 54, Nudelbar
## ~80, Ripperdoc 100–200, Stripclub 250–380, Arkade 300–600, Reihenhaus ~900, Turm weit darüber. Unter SMALL gibt es KEIN langes
## Grollen (nur ein leises Krachen beim Aufprall und kaum Kamerabeben), ab BIG die volle Wucht; dazwischen wächst alles gleitend.
const COLLAPSE_SMALL_VOLUME := 150.0
const COLLAPSE_BIG_VOLUME := 900.0
const COLLAPSE_RUMBLE_MIN := 0.2     # erst ab diesem Gewicht läuft das lange Grollen überhaupt (≈ 300 m³)
const COLLAPSE_RUMBLE_QUIET_DB := -8.0    # Grollen eines gerade noch „großen“ Einsturzes: so viel leiser als das volle
const COLLAPSE_IMPACT_QUIET_DB := -14.0   # Aufprall eines winzigen Einsturzes: so viel leiser als der volle
const COLLAPSE_SMALL_GAIN := 0.15    # Kamerabeben eines winzigen Einsturzes im Verhältnis zum vollen
## EINSTURZ IN PAKETEN (building_collapse.gd, Nutzer 2026-10-08: „der Einsturz von großen Gebäuden ist sehr starr“): Große Häuser
## brechen etagenweise ein oder kippen oben ab, statt als ein Block zu sinken. false = überall der alte starre Einsturz.
## MIN_WEIGHT: ab diesem Gewicht (collapse_weight, ≈ 525 m³) wird zerlegt; MAX_ACTIVE: so viele zugleich – bei einer Kettenreaktion
## oder Atombombe (bis 19 Einstürze) fallen die übrigen als Block, das Zerlegen kostet einmalig Bildzeit (Anbauten umhängen).
const COLLAPSE_PIECES := true
const COLLAPSE_PIECES_MIN_WEIGHT := 0.5
const COLLAPSE_PIECES_MAX_ACTIVE := 3

# --- Nachschub: Bürger und Fraktionsleute kommen aus den Gebäuden ----------------
## Wer stirbt, wird ersetzt – aber nicht aus dem Nichts mitten auf dem Gehweg: Zivilisten kommen aus einer Tür
## eines normalen Gebäudes, Fraktionsleute bringt das Space-Shuttle zu ihrer Zentrale (Block darunter). Obergrenzen: NPC_COUNT für
## die Stadtbevölkerung, HOSTESS_COUNT für die Hostessen, dazu eine Rate, damit nach einem Massaker nicht
## schlagartig eine Menschenmenge aus den Häusern strömt.
const REPOP_INTERVAL := Vector2(7.0, 15.0)       # Abstand zwischen zwei Nachrückern
const REPOP_MAX_PER_MINUTE := 6                  # Obergrenze je Minute
## Nach so langer Zeit bestellt die Stadt Ersatz für eine gefallene Figur. Die LEICHE bleibt davon
## unberührt liegen – sie verschwindet erst, wenn die Müllabfuhr sie holt (garbage_truck.gd) oder die
## Obergrenze CORPSE_LIMIT erreicht ist. Vorher war beides dasselbe: Nach 30 s löste sich die Leiche
## einfach auf, und ein Schlachtfeld war nach einer halben Minute wieder blitzsauber.
const REPOP_CORPSE_TIME := 30.0
const CORPSE_LIMIT := 70                        # mehr Leichen hält die Stadt nicht vor (älteste zuerst weg)
const REPOP_CAMERA_RANGE := Vector2(20.0, 90.0)  # Türen in diesem Abstand zur Kamera werden bevorzugt
const GARRISON_RESPAWN := 90.0                   # so oft rückt eine Zentrale eine gefallene Wache nach

# --- Gewalt: Blut, Ragdoll, Zerstückelung, Rückstoß (combat/marks.gd, combat/gore.gd, walker.gd) ---------
## Mengenfaktor aller Blutspuren (F10-Regler 0..4). 1,0 = Stand vor dem Umbau vom 2026-09-24; 0 = kein Blut.
const BLOOD_AMOUNT := 2.2
## Deckel der Blut-Decals (war 450). Braucht rendering/limits/cluster_builder/max_clustered_elements=2048
## in project.godot: Der Standard 512 gilt JE TYP im Bild, und 500 Löcher + 450 Blut + 120 Brandflecken
## lagen schon darüber – Decals verschwanden still.
## LEISTUNG (Stufe 1, 2026-10-26, Leistungsplan des Nutzers): 150 statt 1400. Im langen Gefecht lagen 641+ Decals in der Stadt und
## die Knotenzahl wuchs mit; jetzt blenden die ältesten Flecken aus und werden wiederverwendet (marks.gd _blood_spare).
## Blutlachen unter Toten zählen NICHT mehr hier, sondern in BLOOD_POOL_MAX. Zurück zum alten Bild: 1400.
const BLOOD_DECAL_MAX := 150
const BLOOD_POOL_MAX := 48                  # Blutlachen unter Toten (eigenes Budget, marks.gd MAX_POOLS)
const BLOOD_WALL_SPLATS := Vector2i(2, 4)   # Spritzer je getroffener Wand (war 1..3)
const BLOOD_FADE := Vector2(90.0, 30.0)     # Decal-Entfernungsblende: Beginn / Länge in Metern (Cluster-Limit)
const BLOOD_POOL_SIZE := Vector2(2.0, 3.0)  # Blutlache unter einer Leiche, voller Durchmesser (war 1,3..1,9)
const BLOOD_POOL_GROW := 6.0                # Sekunden bis zur vollen Lache (war 4)
const BLOOD_GIB_POOL_SIZE := Vector2(0.5, 0.9)  # Lache unter einem abgetrennten Teil
const BLOOD_MIST := true                    # roter Nebelstoß am Treffer
const BLOOD_MIST_RANGE := 70.0              # nur so nah an der Kamera entsteht Nebel (Überzeichnung)
const BLOOD_MIST_MAX := 24                  # Nebel-Knoten zugleich
const BLOOD_SPRAY_MAX := 32                 # Tropfen-Knoten zugleich
const BLOOD_SPURT_MAX := 16                 # laufende Stumpf-Fontänen zugleich
const BLOOD_STREAK := true                  # Austrittsstreifen hinter dem Getroffenen
const BLOOD_TRAIL_TIME := 8.0               # Sekunden Blutspur eines Verwundeten
const BLOOD_TRAIL_SPACING := 0.6            # Meter Weg je Tropfen
const BLOOD_TRAIL_MAX := 10                 # verfolgte Verwundete zugleich
const BLOOD_TRAIL_HEALTH := 0.6             # unter diesem Anteil der Lebenspunkte tropft es
## Zerstückelung: ab so viel Schaden je Treffer fliegt ein Körperteil (Gewehr 95, Graviton 90, Explosionen
## nach Abfall); ab GIB_DAMAGE bei einem Explosionstod fliegt alles. Verkohlt wird erst ab CHAR_BLAST_DAMAGE
## (war 40 – damit verkohlte jeder Raketentote und blutete nicht) oder durch Feuer und Atombombe.
const DISMEMBER_DAMAGE := 50.0
const GIB_DAMAGE := 100.0
const CHAR_BLAST_DAMAGE := 120.0
## Ragdolls (echte Jolt-Körper) für Tote in Kameranähe. Gemessener Preis einer wachen Figur: 0,26 ms;
## eine simulierende Ragdoll kostet grob so viel und ist nach spätestens RAGDOLL_MAX_TIME eingebacken.
const RAGDOLL_MAX_ACTIVE := 12
const RAGDOLL_RANGE := 70.0                 # Meter zur Kamera (Fx.eye_position), weiter weg: Zusammensacken
## So lange bleibt eine Ragdoll mindestens Physik (F10 "Ragdoll-Zeit"): In dieser Zeit schleudern Explosionen
## sie herum. Schlafende Körper kosten dabei fast nichts. Erst danach wird bei Stillstand eingebacken,
## spätestens RAGDOLL_MAX_TIME später. Explosionen wecken auch schon eingebackene Leichen wieder auf.
const RAGDOLL_LIVE_TIME := 6.0
const RAGDOLL_MAX_TIME := 3.5               # nach der Lebenszeit spätestens dann eingebacken
const RAGDOLL_MIN_TIME := 0.8               # frühestens dann (Stillstandsprüfung)
const RAGDOLL_STILL_SPEED := 0.15           # m/s: darunter gilt der Körper als liegend …
const RAGDOLL_STILL_TIME := 0.4             # … wenn es so lange anhält
const RAGDOLL_GRAVITY_SCALE := 1.5          # Trümmer fallen mit 22 m/s² (props.GRAVITY), 9,8 wirkte schwerelos
const RAGDOLL_LINEAR_DAMP := 0.4
const RAGDOLL_ANGULAR_DAMP := 3.0
const GIB_MAX_ACTIVE := 24                  # fliegende Körperteile zugleich (ältestes wird eingebacken)
const GIB_MAX_TIME := 3.0
## EXPLOSIONEN WERFEN NACH OBEN (Wunsch 2026-09-25, "bei jeglicher Explosion"): Ragdolls, liegende Leichen,
## Körperteile und Waffen am Boden fliegen steil hoch statt über den Boden zu rutschen. Vorher: Richtung
## flach + oben·0,45 (24 Grad), 3–7 m/s – bei 1,5-facher Schwerkraft stiegen sie 5 bis 28 cm.
## Jetzt: flach·0,55 + oben·0,85 (57 Grad), Tempo 3,5 + 0,06·Schaden, 5..10 m/s. Mit 10 m/s steigt ein Körper
## rund 2,4 m und ist gut eine Sekunde in der Luft. Nicht schneller: 10 m/s sind 0,17 m je Physiktakt, mehr
## fängt speculative_contact_distance (0,12) ohne CCD nicht zuverlässig ab (siehe gore.gd _impulse).
## Überlebende (walker._throw) bleiben beim flachen Wurf – sie flögen sonst über Fensterbänke und Brüstungen.
const BLAST_LAUNCH_FLAT := 0.55
const BLAST_LAUNCH_UP := 0.85
const BLAST_LAUNCH_BASE := 3.5
const BLAST_LAUNCH_PER_DAMAGE := 0.06
const BLAST_LAUNCH_MIN := 5.0
const BLAST_LAUNCH_MAX := 10.0
## Wurf (Überlebende einer Explosion fliegen im Bogen): ab diesem Stoß, höchstens so lange in der Luft.
const THROW_MIN_DAMAGE := 25.0
const THROW_MAX_AIR := 3.0
## Rückstoß je Treffer (walker.stagger): Deckel der Schubgeschwindigkeit und Abbau in m/s².
const STAGGER_MAX := 3.0
const STAGGER_DECAY := 6.0
## Schmerzlaute stadtweit höchstens so oft: Eine Explosion wirft 20 Figuren um, und jede meldet hurt –
## das belegte alle 20 Weltstimmen (sound_effects.gd WORLD_VOICES) auf einen Schlag.
const HURT_SOUND_MIN_GAP_MS := 80

# --- Space-Shuttle: Fraktionsleute kommen von oben (effects/dropship.gd) ----------------
## Polizei, Punks, Miliz, Church und das fremde Syndikat treten nicht aus einer Tür: Ein weißes Shuttle fliegt in
## Reiseflughöhe an, sinkt über einen Beampunkt neben der Tür der Zentrale, SCHWEBT dort und beamt die Figur
## herunter – es landet nie. Bestellt von faction_squads.gd (gefallene Wachen, Takt GARRISON_RESPAWN) und
## crowd_spawner.gd (Fraktionsleute der Stadtbevölkerung). Höchstens SHUTTLE_MAX_ACTIVE zugleich – wird ein
## Auftrag abgelehnt, versucht es der Auftraggeber beim nächsten Takt wieder; einen Ersatzweg gibt es nicht.
const SHUTTLE_MAX_ACTIVE := 2            # so viele Shuttles zugleich in der ganzen Stadt (je 53 Meshes, ein Licht)
const SHUTTLE_SCALE := 1.0               # Gesamtgröße; das Modell ist in Metern gebaut (Rumpf 12 m, Spannweite 10 m)
const SHUTTLE_HOVER_ALTITUDE := 12.0     # Schwebehöhe der Rumpfmitte über dem Beampunkt. Höher ist NICHT im Bild: Die
                                         # Kamera (40° bei 50° Neigung) sieht senkrecht über dem Pivot nur bis 0,395·Zoom,
                                         # bei Zoom 45 also 17,8 m, bei Zoom 25 nur 9,9 m (Rechnung in dropship.gd)
const SHUTTLE_CRUISE_ALTITUDE := 72.0    # Anflug- und Abflughöhe: über allem, auch über der Turmspitze (58,6 m)
const SHUTTLE_SPAWN_DISTANCE := 58.0     # so weit vom Beampunkt entsteht das Shuttle (außerhalb des Bildes bei Zoom 45)
const SHUTTLE_CRUISE_SPEED := 24.0       # Reisefahrt in m/s; mit dem Abstand oben dauert der Anflug etwa 5,4 s
const SHUTTLE_SINK_MAX := 16.0           # schnellster Sinkflug in m/s (60 m Sinkflug mit Ausflaren etwa 6 s)
const SHUTTLE_HOVER_LEAVE := 0.7         # Ruhe nach dem Beam, dann Start (Schweben insgesamt gut 4 s)
const SHUTTLE_MAX_FLIGHT := 45.0         # Frist bis zum Start, was auch immer klemmt (ein laufender Beam bricht ab)
const SHUTTLE_MAX_LIFE := 70.0           # Frist bis zum Entfernen (unter dem Verfall der Aufträge: 60 s je Auftraggeber
                                         # ab Bestellung – ein Flug, der so lange dauert, gilt dort als verloren)
## Beam, Sekunden ab Schwebebeginn: Ruhe -> Aufbau (Strahl schießt zum Boden) -> Stehen (darin erscheint die
## Figur) -> Abbau. Auftrag bis Figur dauert damit etwa 14,2 s.
const SHUTTLE_BEAM_START := 1.0          # Ruhe, die Beamlinse leuchtet auf
const SHUTTLE_BEAM_RISE := 0.45          # Aufbau
const SHUTTLE_BEAM_HOLD := 1.7           # so lange steht der Strahl
const SHUTTLE_BEAM_MATERIALIZE := 1.3    # so lange nach dem vollen Aufbau erscheint die Figur (on_arrival). Spät im
                                         # Stehen, weil die Figur sofort losläuft (Wache zum Posten, Passant zum Ziel):
                                         # bei 0,8 s stand der Strahl noch eine Sekunde über dem leeren Beampunkt
const SHUTTLE_BEAM_FADE := 0.5           # Abbau, der Strahl zieht sich zum Rumpf zurück
## Beampunkt-Suche: Ringe um die Tür der Zentrale (der erste zuerst) in so vielen Richtungen; der Punkt muss auf
## Gehweg oder Zebrastreifen liegen und die Luft darüber bis zur Reiseflughöhe frei sein
const SHUTTLE_PAD_RADII: Array[float] = [13.0, 9.0, 17.0]
const SHUTTLE_PAD_ANGLES := 12

# --- Gebäude gehören jemandem (bystanders.gd, building_interiors.gd) -------------
## Läden (Schaufenster) und Wahrzeichen sind öffentlich, Wohnhäuser (schlichte Tür) privat.
## In ein privates Haus zu gehen ist wie ein Autodiebstahl: Sieht es jemand, ruft er die Polizei.
const TRESPASS_NOTORIETY := 12.0  # Aufmerksamkeit fürs Eindringen (Autodiebstahl: 2)
const TRESPASS_RANGE := 20.0      # so weit sieht ein Nachbar den Einbruch
const PRIVATE_DOOR_COLOR := Color(1.0, 0.32, 0.22)   # rote Türlampe: Privatbesitz
const PUBLIC_DOOR_COLOR := Color(0.4, 1.0, 0.85)     # grüne Türlampe: öffentlich, hier darf man rein

# --- Laufen: Hang, Kante, Sturz (city_navigation.gd, walker.gd, Gelände-Vorschau im Editor) ------------
## EIN HANG-GRENZWERT FÜR ALLES, WAS LÄUFT: jedes Recast-Backen (Gehweg, Fahrbahn und jedes begehbare Original-Objekt),
## der Hang-Wächter der Figuren abseits des NavMesh (Panikflucht, Psycho-Irrlauf, Umwege, gerade Linie) und die volle
## rote Fläche der Gelände-Vorschau im Editor. Vorher stand er nirgends ausdrücklich: Recast bekam Godots Vorgabe 45°,
## begrenzt hat allein das Backraster (Zelle 0,5 m, Stufe 0,25 m) – gemessen 27° begehbar, 28° nicht. Ausdrücklich 25:
## 25° ja, 26° nein. Wer den Wert ändert, ändert Navigation, Wächter und Editor-Anzeige zusammen.
const WALK_MAX_SLOPE_DEG := 25.0
const WALK_MAX_GRADE := tan(deg_to_rad(WALK_MAX_SLOPE_DEG))      # Steigung an der Grenze (Höhe je Meter waagerecht): 0,466
const WALK_MIN_NORMAL_Y := cos(deg_to_rad(WALK_MAX_SLOPE_DEG))   # flachste noch begehbare Flächennormale (y-Anteil): 0,906
## GEBAUTE RAMPEN UND TREPPEN der Original-Objekte (Decks) sind zum Begehen gemacht und dürfen steiler sein als ein
## Hang: Die Original-Rampen von Syndicate Wars haben 26–28° (56 Objekte, 2.400 m² Lauffläche), sieben bis 34°.
## Mit 25° fielen sie alle aus dem Deck-Netz – Brücke und Steg waren nur noch per Teleport zu erreichen
## (Integrationstest). Gilt NUR für Decks (city_navigation._bake_deck) und für den Wächter auf einem Deck; Gelände,
## Gehwege und Fahrbahn bleiben bei WALK_MAX_SLOPE_DEG. Steilere Treppen (35–45°, 30 Objekte) bleiben ohne Weg.
const DECK_MAX_SLOPE_DEG := 35.0
const DECK_MAX_GRADE := tan(deg_to_rad(DECK_MAX_SLOPE_DEG))      # 0,700
const DECK_MIN_NORMAL_Y := cos(deg_to_rad(DECK_MAX_SLOPE_DEG))   # 0,819
## Gelände-Vorschau im Editor: ab hier schraffiert (zu steil für Häuser: vor den Türen entstünden unbegehbare Rampen),
## ab WALK_MAX_SLOPE_DEG voll rot (kein Weg mehr).
const TERRAIN_HATCH_SLOPE_DEG := 15.0
## KANTE: Niemand steigt FREIWILLIG tiefer als diese Höhe hinunter – nicht vom Brückendeck, nicht vom Dach ohne
## Brüstung, nicht über den Rand einer Hausfläche am Hang, nicht in eine Geländestufe. Werfen dürfen ihn trotzdem
## Explosion, Rückstoß, Ragdoll und Graviton: Der Wächter (walker.gd) bremst nur die eigene Laufbewegung.
const WALK_MAX_DROP := 1.0
## KOPFFREIHEIT unter begehbaren Objekten: Recast rechnet mit agent_height 2,0, dazu 0,2 m Luft. Wo ein Deck oder
## Pfeiler tiefer über dem Boden liegt, wird der Boden aus der Navigation ausgespart; darüber bleibt er – man läuft
## UNTER der Brücke durch.
const WALK_UNDER_CLEARANCE := 2.2
## STURZSCHADEN: Wer tiefer als FALL_DAMAGE_FROM fällt (höchster Punkt bis Boden), verliert je weiteren Meter FALL_DAMAGE_PER_M
## Gesundheit und taumelt (walker.stagger über apply_damage) – 3 m kosten 12, 4 m 24, 5 m 36, knapp unter FALL_LETHAL 47. Ab
## FALL_LETHAL ist der Sturz TÖDLICH. FALL_DAMAGE_PER_M = 0 schaltet Sturzschaden samt tödlichem Sturz ab (Spielregel, kein Zwang).
## STURZ ALS PUPPE (Nutzer 2026-10-20: „ab einer gewissen Fallhöhe ganz in den Puppet-Modus schalten, sonst fallen sie statisch aus dem
## Stand auf den Boden“): Wer FALL_RAGDOLL_AFTER tief frei gefallen ist, schaut EINMAL nach unten (walker._fall_plunge, ein Strahl).
## Wird der ganze Sturz FALL_LETHAL oder tiefer, stirbt die Figur schon jetzt und fällt den Rest als Ragdoll (Überschlag, schlaffe
## Glieder, Aufschlag mit Blut und abgerissenen Gliedern in gore.gd). Niedrigere Stürze landen wie bisher auf den Füßen (nur Tote
## fallen um, Nutzerregel 2026-09-25). Dieselbe Höhe macht aus einer Ragdoll, die über eine Kante kippt, einen Sturz (gore._sync).
const FALL_DAMAGE_FROM := 2.0
const FALL_DAMAGE_PER_M := 12.0
const FALL_RAGDOLL_AFTER := 2.0
const FALL_LETHAL := 6.0

# --- Physik-Layer (Bitmasken) --------------------------------------------------
const LAYER_GROUND := 1           # Layer 1: Boden + Bürgersteige (Ziel für Klick-Raycast)
const LAYER_BUILDINGS := 2        # Layer 2: Gebäude, Pfeiler, feste Requisiten (loser Müll: LAYER_LOOSE)
const LAYER_AGENTS := 4           # Layer 3: Figuren
## Layer 4: Geländer – Fensterbank und Dachbrüstung. Es hält FIGUREN auf (niemand fällt vom Dach), aber
## KEINE KUGELN und KEINEN BLICK: Alles, was schießt oder sieht, fragt LAYER_BUILDINGS | LAYER_GROUND ab und
## sieht dieses Layer nicht. Genau das ist die Regel hinter den drei Wünschen – ein Geländer ist Absturz-
## sicherung, keine Deckung. Deckung oben geben die Dinge, die man auch als Deckung erkennt: Aufzugshaus,
## Lüfterkästen, Sandsackstellungen und die Zwischenwände der Etage. Wer in Deckung will, tritt zurück,
## dann schirmt die Fußbodenplatte ihn ab (sie liegt auf LAYER_BUILDINGS).
const LAYER_RAILING := 8
## Layer 5: Ragdoll-Körper und abgetrennte Körperteile (combat/gore.gd). Sie stoßen nur an Boden, Gebäude
## und Geländer – nie an Figuren (die weichen per RVO aus, nicht per Kollision), und kein Schuss, kein Blick
## und keine Landeplatzsuche (sky_cars fragt LAYER_AGENTS) sieht sie. Deshalb ein eigenes Bit statt LAYER_AGENTS.
const LAYER_GORE := 16
## Layer 6: loser Straßenmüll – Kisten, Tonnen, Säcke als RigidBody3D (combat/props.gd, Wunsch 2026-09-27). Die
## Figuren haben das Bit NICHT in ihrer Maske: Sie laufen nicht dagegen, Jolt schiebt den Müll vor ihnen weg. Kein
## Schuss und kein Blick fragt es ab (getroffen wird über props.trace wie bisher), und Ragdolls/Waffen (LAYER_GORE)
## stoßen nicht daran – eine Leiche, die auf einem Sack eingebacken wird, hinge sonst in der Luft, sobald ihn
## jemand wegschiebt.
const LAYER_LOOSE := 32
## Layer 7: BEGEHBARE Oberseiten der Original-Objekte (Brückendeck, Rampe, Plattform – der Körper „Deck“ aus
## swars_objects.gd). IMMER ZUSAMMEN mit LAYER_BUILDINGS gesetzt: Kugeln, Blick, Figuren und Fahrzeuge sehen das
## Deck wie jedes Gebäude. NUR der Bewegungsklick (main._handle_move_click) fragt dieses Bit ab – so landet ein Klick
## auf der Brücke auf dem Deck, ein Klick auf eine Hauswand dagegen weiterhin auf dem Boden davor.
const LAYER_WALKABLE := 64
## OBERE WANDHÄLFTE der Trennwände in Etagen (building_interiors, Körper "WandOben" am Haus): Die Trennwand eines Raums ist als Kollision nur
## so hoch, wie man sie sieht (RAIL_HEIGHT, die Schnittkante von oben) – darüber ginge ein Schuss über sie hinweg. Wer von DRAUSSEN in ein Haus
## schießt (Wunsch 2026-10-04: „möbel und wände sollen die leute schützen, ausser fenster“), trifft bis zur Decke eine Wand: Diese Ebene
## fragen nur Schüsse ab (combat._trace, laser_sight) – und nie die des eigenen Hauses. Figuren, Blicke, Navigation und Ragdolls kennen sie nicht.
const LAYER_WALL_UPPER := 128
## Layer 9: EIGENE Ebene des weichen Agentenmantels (soft_coat.gd, SoftBody3D). Kein Strahl, kein Klick, keine Navigation und
## keine Figur fragt dieses Bit ab; der Mantel selbst sieht nur Boden und Gebäude (Maske LAYER_GROUND | LAYER_BUILDINGS).
const LAYER_COAT := 256
## Layer 10: WAGEN-KÄSTEN (traffic.gd, _sync_bodies – Nutzer 2026-11-11: „warum kann man durch autos laufen?“). Bis dahin hatten Wagen
## gar keinen Körper. Jetzt trägt jeder wache Bodenwagen (fahrend, geparkt, Streife, gelandeter Flugwagen) und jedes Wrack einen
## kinematischen Kasten auf diesem Bit – OHNE Szenenknoten (PhysicsServer3D), damit keine Haus-/Strukturen-Suche ihn für ein Gebäude
## hält. NUR die Figuren (walker.gd) haben das Bit in der Maske: Schüsse, Blicke, Deckung, Klick, NavMesh-Backen, Ragdolls, Waffen und
## loser Müll sehen es NICHT – dafür gibt es die eigenen Wagen-Regeln (vision.gd, combat, props.ram). Den Laufweg führt walker._car_steer
## am Kasten vorbei (das NavMesh kennt die Wagen weiterhin nicht). VEHICLE_BODIES = false: alles wie vor dem 11.11.
const LAYER_VEHICLE := 512
const VEHICLE_BODIES := true

# --- Navigation-Layer (wer darf wo laufen) ---------------------------------------
const NAV_LAYER_WALKWAY := 1      # Gehwege, Plätze, Zebrastreifen
const NAV_LAYER_ROAD := 2         # Fahrbahn – seit 2026-11-15 trägt auch die Gehweg-Region dieses Bit (nur Agenten/Gefolge)
const NAV_LAYER_INTERIOR := 4     # Innenräume von Gebäuden (nur Agenten)
## ÜBERALL LAUFEN (Agenten des Spielers, Gefolge): Fahrbahn + Innenräume, OHNE WALKWAY. Die Gehweg-Region trägt WALKWAY UND ROAD
## (city_navigation._init), die Zebrastreifen nur WALKWAY: Ihre Polygone liegen über der Fahrbahn, und wer beide Ebenen hatte,
## blieb an ihren Enden hängen (2026-11-15, Kopf von city_navigation.gd). Wer einer Figur „alles“ geben will, nimmt DIESE
## Konstante, nie WALKWAY | ROAD.
const NAV_LAYERS_FREE := NAV_LAYER_ROAD | NAV_LAYER_INTERIOR
## BEGEHBARE ORIGINAL-OBJEKTE (city_navigation.add_deck): Jedes bekommt ein EIGENES Navigations-Bit (Bits 3..30), damit
## es beim Zerstören SOFORT aus allen Wegen fällt – über die Layer der Figuren (city_navigation.object_layers), nicht
## über die Karte: Jede Änderung an einer Region der Weltkarte kostete 5,2 bis 6,5 s Standbild. Ab dem 29. Objekt
## teilen sich alle weiteren das Überlauf-Bit 31, das nie abgeschaltet wird; dort fängt der Kanten-Wächter die Figuren.
const NAV_LAYER_OBJECT_FIRST_BIT := 3
const NAV_OBJECT_SLOTS := 28
const NAV_LAYER_OBJECT_SHARED := 1 << 31
const NAV_LAYER_OBJECTS := 0xFFFFFFF8   # alle Objekt-Bits 3..31 zusammen (object_layers tauscht genau diese aus)

# --- Begehbare Gebäude --------------------------------------------------------------
const WALL_THICKNESS := 0.3
const DOOR_WIDTH := 2.0
const INDOOR_SIGHT := 7.0         # so nah muss man sein, um von draußen jemanden im Innenraum zu erkennen

# --- Etagen und Fahrstühle (building_interiors.gd, elevator_control.gd, ui/floor_picker.gd) -----
## Hochhäuser (ab zwei Etagen) haben einen Fahrstuhl an einer Innenwand abseits der Tür. Taste F oder ein Klick
## auf den Aufzug öffnet den Stockwerkswähler; jede Etage wird erst beim ersten Betreten gebaut und eingerichtet
## (interior_kit.gd). Die Etagenhöhe ist EINE Zahl für alles: Fensterreihen der Fassade (building_builder.gd),
## Lage der Etagen, Kollision und Fahrtdauer – wer sie ändert, ändert alles zusammen.
const FLOOR_HEIGHT := 3.0         # Etagenhöhe in Metern (Erdgeschoss wie Obergeschosse)
const MAX_FLOORS := 24            # höchstens so viele Etagen sind wählbar (Erdgeschoss mitgezählt). Seit 2026-09-27
                                  # (Nutzerwunsch: „bei den großen Hochhäusern bis aufs Dach hoch“) ist JEDE Etage
                                  # begehbar – der höchste Turm der Stadt hat 66 m = 22 Etagen. Vorher 8: darüber war
                                  # das Haus massiv. Gebaut wird trotzdem nur, was ein Agent betritt (floor_life:
                                  # NEAR_FLOORS um ihn herum), die Tafel bekommt Spalten, lange Fahrten fahren Express.
const BUILD_FLOORS_MAX := 8       # Bauhöhe normaler Häuser in Etagen (block_builder). Früher dieselbe Zahl wie
                                  # MAX_FLOORS – getrennt, damit das Stadtbild bitgleich bleibt (Finanzviertel mit
                                  # Höhe x 1,45 würde sonst höher würfeln)
const LIFT_REACH := 2.5           # so nah (Meter, waagerecht) an der Kabinenmitte muss ein Agent stehen, um zu fahren
const LIFT_TIME_PER_FLOOR := 0.25 # Fahrzeit je Etage in Sekunden (die Anfahrt einer anderswo stehenden Kabine zählt mit)
const LIFT_DOOR_TIME := 0.5       # Türzeit je Fahrt: so lange nach dem Einsteigen setzt sich die Kabine in Bewegung
## EXPRESS: Die ersten LIFT_EXPRESS_FROM Etagen einer Fahrt kosten LIFT_TIME_PER_FLOOR, jede weitere nur noch
## LIFT_EXPRESS_TIME. Vom Erdgeschoss aufs Dach des 66-m-Turms (22 Etagen) sind das 3,6 s statt 6,0 s – lang
## genug, dass man die Fahrt spürt, kurz genug, dass niemand wartet.
const LIFT_EXPRESS_FROM := 8
const LIFT_EXPRESS_TIME := 0.08

# --- Keller, Tunnel, Brücken, Kellereingänge (2026-10-19) ------------------------
## Plan „Keller, Kellereingänge, Tunnel und Brücken“. Das Ebenenmodell (Keller intern 28/29, auf Platte -1/-2) steht in
## scripts/world/levels.gd, die Sichtebene oben bei INTERIOR_VISUAL_LAYER (UNDERGROUND_VISUAL_LAYER, SURFACE_LIGHT_MASK).
## SCHNITT IN DEN BODEN (shaders/underground_cut.gdshaderinc, scripts/world/underground/underground_view.gd): so viele
## gedrehte Schnittvolumen gleichzeitig. Jedes kostet je Bodenpixel rund 35 ALU, solange es aktiv ist; die Globals
## sw2_cut0..3 in project.godot sind genau vier – wer die Zahl erhöht, legt dort weitere an.
const UNDERGROUND_MAX_CUTS := 4
## So viel Luft (m) hält die Kamera über dem gezeigten Kellerboden ein: Die Zoom-Untergrenze unter der Erde ist
## (Tiefe + das hier) / sin(Neigung) – sonst schöbe sich die Kamera beim Heranzoomen in die Erde über dem Keller.
const UNDERGROUND_CAMERA_CLEAR := 3.0
## ANKUNFT UNTEN (Nutzer 2026-10-19 zum ersten Kellerbild: „sehr schwer zu erkennen“): Kommt die Auswahl in einem Keller an,
## zoomt camera_rig von selbst auf diesen Abstand heran (nie unter die Zoom-Untergrenze, nie hinaus, wenn man schon näher
## war) und stellt beim Auftauchen den alten Zoom wieder her – außer, man hat unten selbst gezoomt. Die Neigung bleibt 40°.
const UNDERGROUND_ZOOM := 25.0
## BLICKFÜHRUNG: Solange ein Keller aufgeschnitten gezeigt wird, dunkelt der Umriss-Post-Process (outline_dither) alles
## außerhalb der Grube ab und entsättigt es – Straße, Laternen, Figuren oben auf dem „Glas“. Anteile 0..1:
const UNDERGROUND_DIM := 0.5        # so viel dunkler direkt neben der Grube
const UNDERGROUND_DIM_FAR := 0.22   # so viel zusätzlich zum Bildrand hin (ab ~28 m Abstand zur Grube)
const UNDERGROUND_DESAT := 0.7      # so weit zu einem kühlen Grau entsättigt
const UNDERGROUND_DIM_FADE := 0.35  # so lange (s) blendet die Abdunklung beim Öffnen ein
## LEUCHTKANTEN DES UNTERGRUNDS (Nutzer 2026-10-20 zum Pfeilerbild: „die outlines sind viel zu stark am leuchten“): Schnittkante
## der Grube, Kanten der Tunnelgräben, Ecklinien, Kronen der geschnittenen Wände, Stufenkanten und Handläufe der Kiosktreppe,
## Portal- und Schottrahmen. Vorher lagen die Kanten bei 2,2 bis 3,6 – weit über der Glow-Schwelle (GLOW_THRESHOLD 1,6), jede
## Linie trug einen breiten Hof, und die Grube stand als blendender Rahmen im Bild. Jetzt etwa ein Drittel, alle unter der
## Schwelle: dünne, lesbare Linien OHNE Hof. Gelesen von shaders/underground_liner.gdshader und kiosk.gdshader (gesetzt beim
## Anlegen der Materialien in underground_kit.gd) und underground_glass.gdshader (UndergroundKit.tune_glass); die Vorgaben in
## den Shadern sind dieselben Zahlen. Wer hier dreht: über 1,6 blüht es wieder.
const UNDERGROUND_RIM_GLOW := 1.1     # Schnittkante auf Straßenhöhe (Glaskante, Oberkante der Grubenwände) – vorher 3,3 / 3,6
const UNDERGROUND_RIM_WIDTH := 0.05   # ... ihre Breite (m) – vorher 0,13 (Glas) / 0,07 (Wand)
const UNDERGROUND_RIM_SPILL := 0.05   # Nachschein innen an der Glaskante (Deckkraft auf 0,2 m, 0 = keiner) – vorher 0,16 auf 0,55 m
const UNDERGROUND_LINE_GLOW := 0.75   # Leuchtlinien: Ecken, Kronenlinie, Stufenkanten, Handläufe, Portal-/Schottrahmen – vorher 1,6..2,6
const UNDERGROUND_CROWN_GLOW := 0.3   # Eigenleuchten der hellen Kronen (Schnittkappe, Deckenkante des Raums) – vorher 0,45 / 0,75
## VERFALL unter Tage, auf Brücken und in Etagen (Nutzer 2026-11-30: „Tunnel, Etagen, Brücken sehen viel zu clean aus“):
## Stärke des Schmutzes aus grime.gdshaderinc (gr_ug_wall/gr_ug_floor/gr_ug_metal) – wirkt zusätzlich zum Stadtteil-Profil und
## zum F10-Regler „City decay“ (sw2_decay). 0 = sauber wie vorher, 1 = wie draußen, bis 1,5 sinnvoll.
const UNDERGROUND_GRIME := 1.2   # Tunnel, Keller, Kiosktreppe, Schott (underground_liner, kiosk; underground_kit)
const BRIDGE_GRIME := 1.0        # Brückendeck, Blende, Unterseite, Tragwerk, Glas (skybridge*, skybridge_kit)
const INTERIOR_GRIME := 0.8      # Etagenböden (interior_floor) und Innenwände/Möbel (Detail-Schmutz in material_library)
## Lichte Breite eines Tunnels (m). 3 m: zwei Figuren kommen aneinander vorbei, und der Graben bleibt im Bild schmaler als
## eine Fahrbahn (9 m, freie Karten ab 6 m) – man liest ihn als Gang, nicht als zweite Straße.
const PASSAGE_TUNNEL_WIDTH := 3.0
## Lichte Breite einer Brücke zwischen zwei Häusern (m): Deck 2,4 m, gerade so breit wie die Türlücke (DOOR_WIDTH) plus
## Geländer – breiter, und sie verdeckte von oben die Gasse darunter.
const PASSAGE_BRIDGE_WIDTH := 2.4
## Brücken erst ab dieser Etage (Plan-Entscheidung 9). Etage 1 hinge nur 3 m über dem Gehweg zwischen Laternen, Markisen
## und Wagendächern; ab Etage 2 (6 m) bleibt der Raum darunter frei.
const BRIDGE_MIN_LEVEL := 2
## Über einer STRASSE (Fahrbahn) nur mit Deck ab dieser Höhe (m über dem Boden) und mindestens 14 m von Kreuzungen:
## Flugwagen kreuzen die Straßenschluchten mit Wagenmitte SKY_CRUISE_ALTITUDE 10 m (± 2 m in Steigflug und Kurven), die
## Streifendrohnen ebenfalls über den Straßen. In Gassen und Höfen (2,4–12 m) gilt nur BRIDGE_MIN_LEVEL.
const BRIDGE_STREET_MIN_DECK := 15.0
## KELLEREINGANG (Kiosk auf dem Gehweg): So nah (m, waagerecht) an der Kiosktür muss eine Figur stehen, um hineinzugehen –
## wie LIFT_REACH ein wenig kürzer, weil die Tür an einer Front liegt und nicht in einer Kabinenmitte.
const ENTRANCE_REACH := 2.0
## Klickradius um den Kiosk (m): Ein Klick so nah daran ist „hinein“, kein Marschbefehl auf den Gehweg davor.
const ENTRANCE_CLICK_RADIUS := 1.8
## Transitzeit im Kiosk (s): Die Figur verschwindet hinter der Tür und steht danach unten – wie eine kurze Aufzugsfahrt
## (LIFT_DOOR_TIME + ein paar Etagen), lang genug, dass es nach Treppe aussieht, kurz genug, dass niemand wartet.
const ENTRANCE_TIME := 1.2

## RAZZIA ÜBER ALLE ETAGEN (faction_squads.gd). Gilt für JEDE Fraktion, nicht nur für die Polizei: Ein
## Suchtrupp arbeitet ein Hochhaus von unten nach oben ab und benutzt dazu denselben Fahrstuhl wie der
## Spieler. Weiß er aus einer frischen Sichtung, in welcher Etage der Gesuchte steht, fährt er direkt hin.
## Die Zahlen sind gerechnet: Eine Fahrt dauert LIFT_DOOR_TIME + LIFT_TIME_PER_FLOOR x (Anfahrt der Kabine +
## Strecke) – eine Etage höher mit stehender Kabine 0,75 s, vom Dach herunter 2,50 s. Quer über eine
## 20-m-Etage sind es bei SEARCH_SPEED rund 9 s.
const SQUAD_RAID_FLOORS := 8       # so viele Etagen über dem Erdgeschoss werden abgesucht. Bis 2026-09-27 war das
                                   # jede (MAX_FLOORS 8); in den großen Türmen (bis 22 Etagen) bleiben die oberen
                                   # Etagen OHNE frische Sichtung ungesucht – mit Sichtung fährt der Trupp direkt
                                   # hin. Alle 22 abzusuchen hieße gut 7 Minuten je Turm (SQUAD_FLOOR_TIME)
const SQUAD_FLOOR_POINTS := 3      # Suchpunkte je Obergeschoss. Ein Obergeschoss hat je nach Grundriss 2 bis
                                   # 4 Räume; drei Punkte decken fast jede Etage, und ein Dreierteam schafft
                                   # sie in EINER Runde – genau die Mannschaft nach Abzug der Türwache
const SQUAD_FLOOR_TIME := 20.0     # höchstens so lange je Obergeschoss: 9 s Weg + 5 s je Punktrunde + Puffer
const SQUAD_LIFT_GATHER := 10.0    # so lange wartet der Trupp an der Kabine auf Nachzügler, dann fährt, wer
                                   # da ist. Länger hieße, den ganzen Trupp wegen eines Hängengebliebenen
                                   # stehen zu lassen – und ein stehender Trupp ist das Einzige, was man an
                                   # einer Razzia nicht sehen darf
const SQUAD_RAID_TIMEOUT := 180.0  # Notbremse je Gebäude, danach nur noch hinunter und hinaus. Gerechnet sind
                                   # rund 110 s für ein volles Hochhaus. Wichtig, weil das Gebäude für alle
                                   # anderen Trupps gesperrt ist, solange die Razzia läuft
const SQUAD_STRAY_TIME := 25.0     # so lange bekommt ein Zurückgebliebener Zeit, selbst herunterzufahren.
                                   # Danach wird er vor die Tür gesetzt – eine Teleportation, aber die
                                   # Alternative ist ein Polizist, der für immer in einem leeren Büro steht

# --- Höhe ist ein Vorteil: Dach, Fenster, Schussweite, Posten -------------------
## Drei Dinge gehören zusammen: auf das Dach fahren, aus dem Fenster auf die Straße schießen (und von unten
## zurück), und oben stehen Wachen. Alle Stellschrauben dafür an EINER Stelle – wer hier dreht, ändert den
## Dachbau (world/rooftop.gd), die Etagenkollision (world/building_interiors.gd), die Reichweite
## (combat/weapon_stats.gd) und die Posten (characters/lookouts.gd) gemeinsam.

## Wer bekommt ein begehbares Dach (rooftop.wants_access)? Gewürfelt wird nur unter den Hochhäusern mit
## Aufzug und freier Dachfläche; gemessen bleiben davon 34 von 1008 begehbaren Häusern übrig. Mehr wäre kein
## Vorteil mehr, sondern Normalzustand: Wer ein Dach sucht, soll zwischen den Häusern wählen müssen.
const ROOF_ACCESS_CHANCE := 0.45
const ROOF_MIN_HEIGHT := 15.0     # darunter ist es kein Hochhaus, und die Höhe brächte im Kampf nichts
const ROOF_MIN_DECK := 6.0        # kleinste Grundrissseite: darunter bleibt neben Brüstung und Schacht kein Deck
## JEDES HAUS MIT AUFZUG HAT EIN BEGEHBARES DACH (Nutzerwunsch 2026-09-27: „alle Gebäude sollen begehbar sein“),
## sofern die Deckfläche reicht (ROOF_MIN_DECK, rooftop.MIN_RING) und keine Werbe- oder Typtafel darauf steht.
## ROOF_ACCESS_CHANCE und ROOF_MIN_HEIGHT entscheiden seitdem nur noch, welche Dächer der Stadtbau FREI hält
## (keine Klimageräte, volles Deckprogramm mit Landekreis, Solarreihe, Bänken). Alle übrigen Dächer behalten
## ihre Aufbauten – das Stadtbild bleibt bitgleich – und bekommen beim ersten Betreten ein SCHLANKES Dach:
## Brüstung und Aufzugshaus, die Navigation führt um die Aufbauten herum (rooftop.deck_blockers).

## GELÄNDER UND FENSTERBANK – die wichtigste Zahl des ganzen Vorhabens.
## Die Mündung liegt gemessen 1,39 m über den Füßen. Eine hüfthohe Mauer MIT Kollision steht damit nur 29 cm
## unter dem Lauf: Der Schuss nach unten schlägt in der eigenen Brüstung ein (gemessen: aus 12 m Höhe wird es
## erst ab 25 m Abstand frei), und von der Straße trifft niemand zurück. Darum ist die OPTIK von der
## KOLLISION getrennt: Zu sehen ist ein hüfthohes Geländer aus Sockel, Pfosten und Handlauf (RAIL_HEIGHT);
## aufgehalten wird man nur vom SOCKEL. Über den schießt man hinweg, hinter dem duckt man sich weg – und
## zwischen Sockel und Handlauf fliegt die Kugel in beide Richtungen.
const RAIL_HEIGHT := 1.1          # Sichthöhe von Brüstung und Fensterfront (zugleich die Schnittkante der Wände)
## Beide Sockel liegen auf LAYER_RAILING (siehe unten): Sie halten Figuren auf, aber keine Kugeln. Ihre Höhe
## entscheidet trotzdem, wie ehrlich das Bild ist – ein Schuss soll nicht durch etwas hindurchgehen, das man
## als massiv sieht. Deshalb bleiben beide unter der Unterkante des Trefferkörpers (combat.BODY_LOW = 0,45 m):
## Was man von einer Figur sieht, kann man auch treffen.
## NIEDRIGERER SOCKEL (Nutzer 2026-10-04: „die Brüstungen an Gebäuden und Etagen niedriger, damit man leichter rausfallen kann“): früher
## 0,45 / 0,35 m, jetzt 0,3 / 0,28 m. Wer weggestoßen wird (Repulsor Rifle: Hüpfer 3,5 m/s = 0,62 m), fliegt darüber und stürzt ab.
## NICHT TIEFER: Mit 0,2 / 0,18 m (gemessen mit dem ganzen Trupp, Gruppenbefehl, Etage 2) verließen alle 16 Figuren (4 Richtungen x
## 4 Agenten) die Etage zu FUSS, 6 stürzten dabei auf die Straße – die Kapsel steigt über einen so niedrigen Absatz. Ab 0,25 m: 0 von 16
## (gehen und rennen), 0,3 m lässt Spielraum. Optik: Pfosten und Handlauf stehen darüber bis RAIL_HEIGHT, geändert ist nur der feste Sockel.
const WINDOW_SILL := 0.3          # Fensterbank einer geöffneten Etage
const PARAPET_SOLID := 0.28       # Dachbrüstung – flacher, damit von der Straße auch die Füße zu sehen sind
const RAIL_POST_SPACING := 1.8    # Abstand der Geländerpfosten (reine Optik, keine Kollision)

## Dach-Navigation: Wie nah man an die Brüstung herankommt, entscheidet über den Schusswinkel nach unten –
## jeder halbe Meter Rückversetzung kostet aus 12 m Höhe rund 20 m Mindestschussabstand. An der Brüstung
## reicht deshalb der Agentenradius; um Dachaufbauten (Aufzugshaus, Antennenmast) bleibt mehr Platz, sonst
## schneidet der geglättete Weg die Hausecke ab und der Agent läuft in die Wand (gemessen: 8 s Stillstand).
const ROOF_EDGE_INSET := AGENT_RADIUS   # begehbar bis dicht vor die Brüstung
const ROOF_NAV_INSET := 0.55            # Sicherheitsabstand um Dachaufbauten

## SICH ÜBER DIE KANTE LEHNEN (combat.lean_out). Die getrennte Kollision oben reicht NICHT: Gemessen an
## Building_609 (Deck 17,0 m über dem Gehweg) schlug jeder Schuss nach unten schon nach 1,4 m ein – und zwar
## nicht in der Brüstung, sondern GENAU auf Deckhöhe im eigenen Fußboden. Grund: Die Mündung liegt 1,25 m
## hinter der Fassade, obwohl der Agent nur 0,70 m dahinter stehen darf (die Waffe wird seitlich am Körper
## geführt), und sie ragt nur 1,29 m über das Deck. Wer 6 m vor dem Haus auf die Straße zielt, zielt 67 Grad
## steil nach unten – der Strahl ist unter Deckhöhe, bevor er die Kante erreicht. Ohne Gegenmaßnahme ist
## Wunsch „vom Dach auf die Straße schießen“ schlicht unmöglich: gemessen 0 Treffer auf 6, 10, 16, 22 und 28 m.
## Gegenmaßnahme: Wer schon nach LEAN_PROBE Metern in eine WAAGERECHTE Fläche (Deck, Fenstersims, Gesims)
## schießen würde und dessen Ziel unter ihm liegt, LEHNT SICH DARÜBER – der Ausgangspunkt wandert waagerecht
## zum Ziel hin, bis die Bahn frei ist. Neu gezielt wird dabei, der Schuss bleibt also genau. Nur waagerechte
## Flächen zählen: Durch eine WAND (senkrechte Normale) lehnt sich niemand, sonst wäre es ein Freibrief.
## LEAN_MAX ist so gewählt, dass die Mündung notfalls knapp vor die Fassade kommt (1,25 m dahinter + Gesims).
const LEAN_MAX := 1.6             # so weit höchstens (Meter, waagerecht) – darüber hinaus bleibt die Kante im Weg
const LEAN_PROBE := 2.5           # nur ein Einschlag so dicht vor der Mündung gilt als eigene Kante
const LEAN_STEPS := 6             # so viele Proben bis LEAN_MAX (0,27 m je Schritt); kostet nur im Kantenfall
const LEAN_MIN_DROP := 2.0        # erst ab so viel Höhenunterschied zum Ziel wird gelehnt (sonst: normaler Schuss)

## REICHWEITE DURCH HÖHE (weapon_stats.range_with_height, benutzt von combat.gd und npc_combat.gd):
## Zuschlag = (Höhenunterschied - HEIGHT_RANGE_MIN) x HEIGHT_RANGE_FACTOR, gedeckelt auf HEIGHT_RANGE_CAP der
## Grundreichweite, und nur nach unten. Ohne ihn wäre Höhe ein NACHTEIL: Eine Uzi mit 22 m käme aus 24 m Höhe
## waagerecht gar nicht mehr bis zum Gehweg. Mit ihm: 22 m -> 29,9 m aus 12 m Höhe (27,4 m waagerecht),
## 35,2 m aus 24 m (da greift der Deckel). Wer von unten hinaufschießt, behält seine 22 m und muss näher ran.
const HEIGHT_RANGE_FACTOR := 0.75 # Meter zusätzliche Reichweite je Meter Höhenvorteil
const HEIGHT_RANGE_CAP := 0.6     # höchstens dieser Anteil der Grundreichweite kommt dazu
const HEIGHT_RANGE_MIN := 1.5     # halbe Etage Vorsprung zählt noch nicht (Bordstein, Mündungshöhe)
const MAX_UP_ANGLE := 60.0        # steiler zielt kein NPC hinauf: Mindestabstand = Höhe / tan(60) = 0,577 x Höhe

## MITFAHREN IM AUFZUG: LIFT_REACH gilt für den, der die Tafel aufmacht – der steht am Aufzug. Mitfahrer
## dürfen weiter weg stehen, sie werden ohnehin in die Kabine versetzt, und die Formation zieht eine
## Vierergruppe auseinander (gemessen 2,44 m Spreizung). Gemessen über 12 Häuser bei einem Klick 1,8 m neben
## die Kabine: mit LIFT_REACH fuhren 2,33 von 4 mit, mit COMPANION_REACH 3,00 von 4.
const COMPANION_REACH := 6.0

## POSTEN AN FENSTERN UND DÄCHERN (characters/lookouts.gd): Sie stehen still an einem festen Platz und
## schießen nach unten. Gebaut werden alle Simse und Stellungen einmal (rund 6 Meshes je Posten), BESETZT
## werden nur die in der Nähe des Spielers – eine wache Figur kostet gemessen 0,21 ms, so viel wie ein
## Passant. Höchstens ein Posten je Häuserblock, dazu je Fraktionszentrale zwei (eine je Straßenseite).
const LOOKOUT_MAX_POSTS := 18     # (vorher 34) so viele Plätze gibt es in der ganzen Stadt
const LOOKOUT_MAX_MANNED := 6     # so viele davon sind gleichzeitig besetzt (Decke gegen Ballungsgebiete)
const LOOKOUT_ROOF_SHARE := 0.45  # Anteil Dachposten, der Rest steht an Fenstersimsen
const LOOKOUT_HEALTH := 55.0      # zwischen Passant (40) und gepanzerter Zentralenwache
const LOOKOUT_RESPAWN := 180.0    # so lange bleibt ein gefallener Posten leer



## TESTKARTE (Nutzerwunsch 2026-09-28: „mach ne kleine Testmap, damit das Laden schneller geht“): Die
## Umgebungsvariable SW2_CITY_HALF=n baut nur die (2n+1)² Blöcke um die Stadtmitte – 1 = 3x3, 2 = 5x5 – samt
## passend kleinerem Boden und kürzeren Straßen (city_size). Ohne Variable bleibt alles wie im Spiel (15x15).
## Die Blöcke der Mitte sehen genauso aus wie in der großen Stadt (Würfel je Block). Einmal gelesen, dann gemerkt.
static var _half_override := -2
## STADTGRÖSSE JE MISSION (Nutzer 2026-10-13: „Mach die Free-Roam-Map etwas kleiner. Es ruckelt auf meiner Kiste.“): Eine
## Mission kann mit city.size_blocks (5, 7 oder 9; fehlt = 11) eine kleinere Rasterstadt verlangen – CitySize
## (scripts/world/city_size.gd) setzt sie hier VOR dem Stadtbau, Session.reset nimmt sie bei jedem Szenenwechsel zurück.
## Anders als die Testkarte rücken dann die Wahrzeichen und Viertel nach innen (districts.gd), und die stadtweiten
## Stückzahlen schrumpfen mit der Fläche (city_scale) – sonst stünde dieselbe Bevölkerung auf halber Fläche, und genau die
## Zahl der Figuren, Wagen und Lichter ist es, was auf schwächeren Rechnern ruckelt. SW2_CITY_HALF hat Vorrang: Testläufe
## behalten ihre gewohnte Stadt und ihre gewohnten Zahlen.
static var _mission_half := -1


## Darf eine Figur dieser Rolle eine Frau sein? Nur die zivilen Rollen und Unguided (FEMALE_ROLES, Nutzer 2026-10-13).
static func can_be_female(role: String) -> bool:
	return role in FEMALE_ROLES


## Anzahl Blöcke vom Zentrum bis zum Rand (Raster läuft von -n bis +n).
static func half_blocks() -> int:
	if _env_half() >= 0:
		return _half_override
	if _mission_half >= 0:
		return _mission_half
	return full_half()


## Rasterhälfte der vollen Stadt (FLOOR_SIZE) – dafür sind Wahrzeichen und Saatpunkte in districts.gd geschrieben.
static func full_half() -> int:
	return int(FLOOR_SIZE / BLOCK_SPACING / 2.0)


## Testkarte aus der Umgebung (SW2_CITY_HALF), einmal gelesen; -1 = keine
static func _env_half() -> int:
	if _half_override == -2:
		var env := OS.get_environment("SW2_CITY_HALF")
		_half_override = clampi(int(env), 0, full_half()) if env.is_valid_int() else -1
	return _half_override


## Kleinere Stadt für die nächste Mission (siehe _mission_half). half = Blöcke von der Mitte bis zum Rand (4 = 9 x 9);
## -1 oder die volle Größe = keine Vorgabe, alles wie bisher.
static func set_city_half(half: int) -> void:
	_mission_half = clampi(half, 2, full_half()) if half >= 0 and half < full_half() else -1


## Raster, nach dem Wahrzeichen und Viertel-Saatpunkte liegen (districts.gd): nur eine MISSION rückt sie nach innen. Die
## Testkarte schneidet dagegen nur die Mitte aus – was außen liegt, fehlt dort wie bisher.
static func layout_half() -> int:
	if _env_half() >= 0 or _mission_half < 0:
		return full_half()
	return _mission_half


## Anteil der Fläche gegenüber der vollen Stadt (9 x 9: 81/121 = 0,67) – nur bei einer Missionsgröße, sonst 1.
## Stadtweite Stückzahlen laufen über scaled(): Die Dichte bleibt, die Zahl schrumpft.
static func city_scale() -> float:
	var half := layout_half()
	if half >= full_half():
		return 1.0
	var side := 2.0 * float(half) + 1.0
	var full := 2.0 * float(full_half()) + 1.0
	return (side * side) / (full * full)


## Stadtweite Stückzahl (Passanten, Wagen, Drohnen, Gullis …) für die gebaute Stadt: unverändert bei voller Größe und auf
## der Testkarte, sonst mit der Fläche verkleinert – aber nie unter 1, wenn es vorher welche gab.
static func scaled(count: int) -> int:
	var k := city_scale()
	if k >= 1.0 or count <= 0:
		return count
	return maxi(roundi(float(count) * k), 1)


## Kantenlänge der gebauten Stadt (Boden, Straßenlängen): im Spiel FLOOR_SIZE, auf der Testkarte nur die Blöcke plus
## eine halbe Straße rundum.
static func city_size() -> float:
	if half_blocks() == full_half():
		return FLOOR_SIZE
	return (2.0 * float(half_blocks()) + 1.0) * BLOCK_SPACING


# --- Polizeidrohnen auf der FREIEN KARTE (police_drones.gd + freeform_flight_net.gd) -------------------------------
## Wie viele Streifen über einer selbst gezeichneten Stadt fliegen, richtet sich nach der Länge des Flugnetzes
## (Mittellinien der befliegbaren Straßen). 0,6 je km ist die Dichte der Rasterstadt: POLICE_DRONE_COUNT (14) auf gut
## 22 km befliegbarer Straße (14 Achsen je Richtung zu 858 m, ohne Skywalk-Achse und Superblöcke). Obergrenze bleibt
## POLICE_DRONE_COUNT.
const POLICE_DRONE_PER_KM := 0.6
const POLICE_DRONE_NET_MIN := 150.0                 # darunter (ein Stummel) keine Streife, ab hier mindestens eine


# --- AUFFÄLLIGKEIT (conspicuous.gd, Nutzerwunsch 2026-10-01) ------------------------------------------------------------
## „Polizei prüft häufiger, wenn Menschen vor ihnen rennen. Am unauffälligsten ist man, wenn man einzeln geht, unbewaffnet.
## Panik: man rennt in einer bewaffneten Gruppe.“ Gemessen wird nach der ECHTEN Geschwindigkeit am Boden, nicht nach
## Befehlsfeldern. Stufen und Faktoren: siehe Kopf von scripts/characters/conspicuous.gd.
const CONSPICUOUS_RUN_SPEED := 4.2        # waagerecht ab so viel m/s gilt jemand als rennend (Gehen 2,2–3,0; Panik ~5,7; Agent 6,0)
const CONSPICUOUS_GROUP_RADIUS := 8.0     # so nah beieinander bilden bewaffnete Rennende eine Gruppe (mindestens zwei)
const CONSPICUOUS_ARMED_FACTOR := 1.5     # Kontrollrate bei Bewaffneten (auch weggesteckt, auch gehend)
const CONSPICUOUS_RUN_FACTOR := 3.0       # ... bei Rennenden (Einzelne, unbewaffnet)
const CONSPICUOUS_GROUP_FACTOR := 1.6     # ... zusätzlich, wenn bewaffnete Rennende in einer Gruppe laufen (1,5 x 3 x 1,6 = 7,2)
const CONSPICUOUS_FACTOR_MAX := 8.0       # Obergrenze des Faktors
const CONSPICUOUS_REACH_RUN := 1.6        # Rennende sieht die Polizei so viel weiter (Fußstreife 14 m -> 22 m, Wagen 12 -> 19, Drohne 10 -> 16)
const CONSPICUOUS_REACH_GROUP := 1.85     # ... bewaffnete Rennende in Gruppe noch weiter (Fußstreife 26 m)
const CONSPICUOUS_CONE_DEG := 75.0        # seit 2026-10-11 ungenutzt: Die Fußstreife sieht mit dem Vision-Kegel (VISION_CONE_DEG_ARMED)
const CONSPICUOUS_CLOSE := 3.0            # seit 2026-10-11 ungenutzt: rundum nur noch VISION_CLOSE, Länge VISION_RANGE (vision.gd)
# --- SICHTKEGEL (scripts/characters/vision.gd, Nutzerwunsch 2026-10-11: „führe sichtkegel ein“) ---------------------------
## Figuren bemerken nur, was VOR ihnen liegt. Blickrichtung = Körper + Oberkörper + Kopf (die Idle-Drehung schwenkt den
## Kegel mit). Wer schon im Gefecht ist (in_combat), sieht rundum. Laute Dinge (Schüsse, Explosionen) hört man trotzdem.
const VISION_CONE_DEG := 60.0             # halber Öffnungswinkel für Passanten: 120° vor sich
const VISION_CONE_DEG_ARMED := 70.0       # Polizei, Soldaten, Banden, Wachen (wer eine Waffe trägt): 140°
const VISION_CLOSE := 0.5                 # so nah bemerkt jeder jeden, auch hinter sich (Anrempeln). Klein, weil der MD-9-Agent
                                          # beim Ausholen oft schon 0,5–1,0 m hinter dem Opfer steht: Sonst bemerkte das Opfer
                                          # die gezogene Klinge im Rücken (Panik, Aufmerksamkeit, Fahndungsmeldung)
const VISION_RANGE := 16.0                # Zeugen-Reichweite (= notoriety.WITNESS_RANGE); so lang wird der Kegel gezeichnet
const VISION_EYE := 1.6                   # Augenhöhe über den Füßen (wie bisher in notoriety/bystanders)
const VISION_AIM := 1.0                   # Zielhöhe am Beobachteten (Brust; Sichtstrahl Auge -> Füße + 1,0)
## SICHTWEITE NACH HÖHE (Nutzer 2026-10-21: „je höher man ist desto weiter ist die sichtweite vom sichtkegel“), für ALLE
## Kegel (auch Insassen am Wagenfenster): Reichweite × (1 + VISION_HEIGHT_GAIN × (h − 0,5)), höchstens × VISION_HEIGHT_MAX.
## h = Höhe über dem Boden darunter (vision.height_factor: Terrain.ground_at, Totzone 0,5 m). Straße × 1,0, Flugstreife
## (~5,5 m) × 1,15, 10 m × 1,29, 20 m × 1,59. VISION_HEIGHT_MAX bis 4 ist ein Faktor, darüber Meter (siehe vision.gd).
const VISION_HEIGHT_GAIN := 0.03          # je Meter Höhe +3 % Sichtweite
const VISION_HEIGHT_MAX := 2.0            # höchstens doppelte Sichtweite (ab gut 33 m Höhe)
const POLICE_CHECK_CHANCE_MAX := 0.9      # Obergrenze des Wurfs je Takt (POLICE_CHECK_CHANCE x Faktor)
const POLICE_HURRY_PACE := 1.7            # Tempofaktor eines Beamten auf dem Weg zu einem Rennenden (2,2 x 1,7 = 3,7 m/s, selbst unter dem Renn-Schwellwert)
## PANIK einer bewaffneten rennenden Gruppe (bystanders.gd): unbewaffnete Passanten in Reichweite UND Sicht fliehen (pedestrian.panic).
const GROUP_PANIC_RANGE := 12.0           # so weit reicht der Schreck der Gruppe (waagerecht, Sicht nötig)
const GROUP_PANIC_RAYS := 8               # höchstens so viele Sichtstrahlen je Takt (0,5 s); der Rest kommt im nächsten


# --- SCHIESSGENAUIGKEIT, AUSDAUER, VERLETZUNG (Nutzer 2026-10-01) -------------------------------------------------
## „schießgenauigkeit einführen: stehen und schießen = sehr genau, gehen und schießen = okay, rennen und schießen = mittel.
## bitte als konstante festlegen. die genauigkeit kann durch verletzung/ausdauer herabgesetzt werden.“ – „wenn figuren stark
## verletzt sind können die nur noch gehen, rennen geht da nicht mehr.“
## RECHNUNG (walker.aim_spread, eingesetzt in combat._aimed_dir für Kugel und Laser – Agenten, Passanten, Polizei,
## Wachen, Gefolge): Streuung je Schuss = (Waffenstreuung x AIM_SPREAD_x + AIM_ADD_x) x Ausdauerfaktor x Verletzungsfaktor,
## höchstens AIM_SPREAD_MAX Grad. x = Bewegungsstufe nach dem geglätteten ECHTEN Tempo der Figur (walker.aim_speed), stufenlos
## überblendet: stehen (bis AIM_STAND_SPEED) -> gehen (ab AIM_WALK_SPEED_FROM, bis AIM_WALK_SPEED_TO eben) -> rennen (ab
## AIM_RUN_SPEED). NPC_SPREAD/FOLLOWER_SPREAD stecken schon in der Waffenstreuung (npc_combat._npc_stats) und werden mit
## multipliziert. NICHT betroffen: Flamme/Gas (dort ist "spread" die Kegelbreite), Raketen, Granaten (kein Streuwert),
## Wagen und Drohnen als Schützen (keine Figur: keine Bewegungsstufe).
const AIM_STAND_SPEED := 0.5              # darunter gilt die Figur als stehend (m/s, geglättetes echtes Tempo)
const AIM_WALK_SPEED_FROM := 2.0          # ab hier volle Geh-Stufe (Passanten gehen mit 2,2 m/s) ...
const AIM_WALK_SPEED_TO := 3.3            # ... bis hier (Agenten gehen mit 3,0, NPC im Gefecht 2,2 x 1,5 = 3,3)
const AIM_RUN_SPEED := CONSPICUOUS_RUN_SPEED   # ab hier volle Renn-Stufe: dieselbe Schwelle wie die Auffälligkeit (4,2 m/s)
const AIM_SPREAD_STAND := 1.0             # Faktor auf die Waffenstreuung: stehen = heutige Genauigkeit, „sehr genau“
const AIM_SPREAD_WALK := 2.0              # gehen = doppelt so breit ...
const AIM_SPREAD_RUN := 3.5               # ... rennen = dreieinhalbfach
const AIM_ADD_STAND := 0.0                # fester Zuschlag in Grad je Stufe: damit auch Präzisionswaffen (Gewehr 0,2°, Laser 0,5°)
const AIM_ADD_WALK := 0.4                 # beim Gehen und Rennen spürbar schlechter werden (der Faktor allein
const AIM_ADD_RUN := 1.2                  # ergäbe beim Gewehr nur 0,4° / 0,7°)
const AIM_SPREAD_MAX := 30.0              # Obergrenze der Gesamtstreuung (Grad); nie unter die Waffenstreuung selbst
## AUSDAUER (walker.stamina 0..1, Start 1): sinkt beim Rennen (echtes Tempo >= AIM_RUN_SPEED), steigt beim Gehen und Stehen.
## Gerechnet im gestreuten 0,5-s-Takt der Festsitz-Prüfung (walker._watch_jam), kein eigenes System je Bild. Wirkt NUR auf die
## Genauigkeit: Streuung x (1 + AIM_STAMINA_PENALTY x (1 - stamina)^2) – leer = fast doppelt so breit. Aufs Rennen selbst nicht.
const STAMINA_RUN_DRAIN := 1.0 / 30.0     # Anteil je Sekunde beim Rennen (30 s Dauerlauf = leer)
const STAMINA_REGEN_STAND := 1.0 / 8.0    # ... je Sekunde im Stehen (8 s bis voll)
const STAMINA_REGEN_WALK := 1.0 / 20.0    # ... je Sekunde beim Gehen (20 s bis voll)
const AIM_STAMINA_PENALTY := 0.8
## VERLETZUNG: unter AIM_INJURY_FROM (Anteil der Lebenspunkte) wird die Streuung größer, linear bis AIM_INJURY_MAX bei 0 Leben.
const AIM_INJURY_FROM := 0.7
const AIM_INJURY_MAX := 2.2
## STARK VERLETZT = NUR NOCH GEHEN (walker._refresh_injury, Begrenzung der Wunschgeschwindigkeit in walker._physics_process):
## Bei höchstens INJURED_FRACTION der Lebenspunkte läuft die Figur höchstens INJURED_MAX_SPEED (= Gehtempo der Agenten, agent.WALK_SPEED);
## erst ab INJURED_RECOVER (z. B. nach einem Medikit) wieder voll – die kleine Lücke dazwischen verhindert das Flackern.
## Gilt für jede Figur und jede Art zu laufen (Weg, Umweg, Folgen, Flucht, Psycho); Navigation und Ziele bleiben unberührt.
## Eine Marschkolonne (march_column._sync_pace) läuft dann im Tempo des Verletzten, sonst liefe er der Gruppe davon; die Agenten-Auswahl
## zeigt beim Doppelklick den Geh-Ring, solange einer stark verletzt ist (squad.selection_can_run).
const INJURED_FRACTION := 0.30
const INJURED_RECOVER := 0.35
const INJURED_MAX_SPEED := 3.0
const INJURED_BRAKE := 8.0                # m/s je Sekunde, mit der das Tempo auf INJURED_MAX_SPEED fällt (6 -> 3 in 0,4 s statt Ruck)
const INJURED_BURN_RUNS := true           # der Todeslauf einer brennenden Figur (BURN_DEATH_RUN, Leben 0,001) bleibt ein Rennen
const INJURED_LIMP_FORWARD := 0.08        # Hinken: Oberkörper zusätzlich nach vorn (rad, Gehen selbst -0,07 bis -0,10) ...
const INJURED_LIMP_LEAN := 0.07           # ... und zur Seite geneigt (rad, die Seite wird je Verletzung gewürfelt)
## MEDIKITS (Nutzer 2026-10-04: „medikits nicht mehr im waffenmenü, sondern als klickbares icon neben der gewählten waffe, um
## sofort eins zu verbrauchen“): Gürtelausrüstung, kein Waffenslot (weapons.gd "item"). Der Knopf sitzt in der Agentenkachel
## (agent_panel.gd), benutzt wird über combat.use_medikit. Der Vorrat liegt wie bei Waffen in agent.ammo (Start = volle Ladungen).
const MEDIKIT_CARRY_MAX := 9              # mehr Ladungen trägt ein Agent nicht (Aufheben darüber hinaus verfällt)
const AUTO_MEDIKIT_BELOW := 35.0          # Auto Medikit zündet von selbst unter so vielen Lebenspunkten (Pause: sein "interval")
## DOPPELKLICK = RENNEN (Nutzer 2026-10-04: „doppelklick fürs rennen ist zu schnell, dem user mehr Zeit lassen“): Godots
## double_click ist der des Betriebssystems (Windows: meist 500 ms, ein paar Pixel Toleranz). main._handle_move_click zählt
## deshalb selbst: Ein Bodenklick, der höchstens RUN_DOUBLE_CLICK_MS nach dem vorigen und höchstens RUN_DOUBLE_CLICK_PX daneben
## liegt, ist der zweite eines Doppelklicks (der Doppelklick des Systems gilt zusätzlich – es zählt, was länger lässt). Auch ein
## dritter, vierter … Klick in dieser Frist bleibt Rennen. Pixel in den Koordinaten der Mausereignisse (Oberflächeneinheiten);
## squad.RUN_UPGRADE_RADIUS (1,5 m) hält den Befehl dabei „derselbe“.
const RUN_DOUBLE_CLICK_MS := 800
const RUN_DOUBLE_CLICK_PX := 12.0
## NPC-SCHÜSSE MIT LADUNG (Nutzer 2026-10-04: „NPCs und Polizei sollen selbst entscheiden, wie sie schießen“): Waffen mit stats
## "charge" (Pulslaser, Electron Mace) feuern NPCs, Fraktionen, Gefolge und die Polizeidrohnen je Feuerstoß entweder wie bisher
## als Schnellfeuer ODER laden sichtbar auf (Leuchtkugel, Ladeton – der Spieler sieht es kommen) und lassen EINEN dicken Schuss
## los. combat.choose_charge würfelt es aus: Wahrscheinlichkeit = BASE + (Ferne - 0,5) x RANGE_WEIGHT + TOUGH (hartes Ziel)
## + (Charakter - 0,5) x TEMPER, höchstens MAX_CHANCE; "Ferne" 0 = nah (unter NEAR_FRAC der Reichweite), 1 = am Rand der Reichweite.
## Gewählte Ladung: MIN_LEVEL (nah) bis 1 (weit), Charakter und Zufall verschieben sie.
## EIGENBESCHUSS (Nutzer 2026-10-04: „mit allen Waffen können sich meine Agents auch selbst verletzen, durch Eigenbeschuss oder
## weil der Blitz zurückkommt, wenn man zu nah steht“): true = Kugeln, Laser, Lanze und Flamme eines AGENTEN treffen auch seine
## Kameraden in der Schusslinie (bisher flogen sie durch sie hindurch; Gefolgsleute in der Linie traf es schon), der Blitz der
## Electron Mace springt auch auf den Schützen und seine Kameraden zurück (combat._chain_next), und das Wasser leitet ihn auch
## zu ihnen (_mace_water). Der Schütze tritt wie bisher erst zur Seite, wenn ein Kamerad im Weg steht (combat._has_clear_line) –
## es trifft also, wer trotzdem in die Linie läuft oder zu nah am Ziel steht. false = wie vorher. Schüsse des GEFOLGES gehen
## weiter durch die eigenen Leute (ein Bekehrter soll dem Trupp nie in den Rücken schießen).
const FRIENDLY_FIRE := true
const NPC_CHARGE_BASE := 0.35
const NPC_CHARGE_RANGE_WEIGHT := 0.7
const NPC_CHARGE_TOUGH := 0.3
const NPC_CHARGE_TEMPER := 0.4
const NPC_CHARGE_MAX_CHANCE := 0.9
const NPC_CHARGE_NEAR_FRAC := 0.3
const NPC_CHARGE_MIN_LEVEL := 0.4
## CLONE SHIELD (Nutzer 2026-10-06): Eine GEZOGENE Waffe ist auch in der Hand des Klons sichtbar – das Mündungsfeuer kommt
## nicht mehr aus der leeren Hand. Am Spiel ändert das nichts: Passanten, Auffälligkeit und Fahndung behandeln einen
## getarnten Agenten weiter als unbewaffnet. false = wie vorher (Waffe getarnt unsichtbar).
const CLONE_SHOWS_WEAPON := true


# --- AGGRESSIONS-REGLER je Agent (agent_stance.gd, agent_panel.gd; Nutzer 2026-11-10, Plan docs/PLAN_AGGRESSIONS_REGLER.md) ----
## agent.stance -1..+1. |Wert| < STANCE_NEUTRAL = NEUTRAL (wie vorher: nie selbst). Links DEFENSIVE (nur Notwehr, Deckung, zurück
## zum Platz), rechts ASSERTIVE (verlässt den Platz), ab STANCE_ALL_ARMED AGGRESSIVE (alle Bewaffneten). Die Vector2 je Seite sind
## (innen am Rand der Mitte, ganz außen) – dazwischen wird gemischt (agent_stance.intensity).
const STANCE_NEUTRAL := 0.1
const STANCE_ALL_ARMED := 0.6
const STANCE_SNAP := 0.07            # so nah an 0 rastet der Regler auf die Mitte
const STANCE_WHEEL_STEP := 0.1       # Mausrad über dem Regler
const STANCE_THINK := 0.25           # Zielwahl so oft je Agent (versetzt)
const STANCE_REPATH := 0.6           # eigener Laufweg frühestens so oft neu
const STANCE_REACT_LEFT := Vector2(1.0, 0.5)     # Reaktionszeit (s) bis zum ersten Schuss auf ein neues Ziel
const STANCE_REACT_RIGHT := Vector2(0.6, 0.2)
const STANCE_REACH_LEFT := Vector2(0.8, 1.0)     # Anteil der Waffenreichweite
const STANCE_REACH_RIGHT := Vector2(0.9, 1.0)
const STANCE_COVER_LEFT := Vector2(0.0, 4.0)     # links: hohe Deckung in so viel Metern suchen (innen gar nicht)
const STANCE_LEASH_LEFT := Vector2(1.5, 4.0)     # so weit (m) vom Platz weg darf er links ...
const STANCE_LEASH_RIGHT := Vector2(4.0, 40.0)   # ... und rechts
const STANCE_RETURN_LEFT := Vector2(3.0, 1.5)    # links: so lange ruhig (s), dann zurück auf den Platz
const STANCE_CHASE_RIGHT := Vector2(2.0, 10.0)   # rechts: so lange (s) zum letzten gesehenen Ort
const STANCE_BURST_LEFT := Vector2(0.4, 0.6)     # Feuerstoß (s)
const STANCE_BURST_RIGHT := Vector2(0.7, 1.0)
const STANCE_PAUSE_LEFT := Vector2(0.6, 0.5)     # Pause zwischen Feuerstößen (s)
const STANCE_PAUSE_RIGHT := Vector2(0.45, 0.25)
const STANCE_FOLLOWER_LEASH := Vector2(8.0, 35.0) # Leine des Gefolges ganz links / ganz rechts (Mitte: npc_combat.LEASH_RANGE 20)
## Abstandsband je Waffenart (Anteil der Reichweite), wie npc_tactics.BAND_BY_KIND: dorthin geht er rechts, wenn er näher muss
const STANCE_BAND_BY_KIND := {
	"bullet": Vector2(0.40, 0.70), "laser": Vector2(0.40, 0.70), "lance": Vector2(0.40, 0.70),
	"flame": Vector2(0.35, 0.75), "mace": Vector2(0.35, 0.70), "rocket": Vector2(0.30, 0.48), "graviton": Vector2(0.40, 0.60),
}
const STANCE_HIT_MEMORY_MS := 8000   # so lange zählt ein Treffer: der Schütze bleibt sein Angreifer
const STANCE_SHOT_MS := 2000         # wer ihn im Ziel hat und so kurz zuvor laut geschossen hat, „feuert auf ihn“
const STANCE_PLAYER_OVERRIDE := 1.5  # nach einem Spielerschuss ruht das Selbstfeuer so lange (s)
const STANCE_RUN_SPEED := 4.2        # schneller (m/s) und nicht im Gehtempo = er rennt: kein Selbstfeuer
const STANCE_SAVE_DELAY := 1.5       # so lange (s) nach dem letzten Ziehen wird der Wert ins Profil geschrieben
## Waffenarten, mit denen ein Agent von selbst feuert (Rakete und Graviton nur rechts und nur ohne Eigene im Wirkungsbereich)
const AUTO_FIRE_KINDS := ["bullet", "laser", "lance", "flame", "mace", "rocket", "graviton"]
## Ganz rechts (AGGRESSIVE) JEDER in Reichweite: auch Unbewaffnete, Polizei und Zivilisten – Agenten und Gefolge (Nutzer 2026-11-11:
## „bei aggression alle in reichweite angreifen“). false = wie zuerst geplant nur Bewaffnete, nie Zivilisten.
const STANCE_ALL_EVERYONE := true
