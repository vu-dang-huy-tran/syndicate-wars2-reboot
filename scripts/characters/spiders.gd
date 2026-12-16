extends Node3D
## spiders.gd – Die MILIZ-SPINNE: achtbeiniger Kampfläufer der Miliz (Fraktion militia, Config.ROLE_SOLDIER).
## Nutzerwunsch 2026-10-04: „Orientier dich am gif. Anders als im gif hat sie 8 LANGE Beine; sie ist dafür gebaut, über
## Hochhäuser zu laufen – lange Spinnenbeine, die von einem Hochhaus zum anderen reichen, sie kann an Wänden laufen. Sie
## gehört zur Fraktion Militär, schießt mit dem Pulslaser, auf 4 Ziele gleichzeitig.“ Seit 2026-10-05 kleiner, seit 06.10.
## mit „etwas längeren Beinen“, am Abend wieder „mach die Beine kürzer“ (5,2 + 7,6 m), der Rumpf geduckt nah am Boden,
## und die Schwachstelle ist der RÜCKEN („wenn man sie von OBEN erwischt“).
## Das Modell baut spider_model.gd (Panzerplatten, 8 Beine aus Oberschenkel + Sichelschiene, 4 Laserkapseln, glühende
## Rückenschlitze); hier lebt alles Verhalten. Ein Verwalter-Knoten für alle Spinnen wie police_drones.gd, jede Spinne ist
## ein RefCounted (class Spider), ihr Wurzelknoten trägt spider_body.gd.
##
##   RUMPF:     Ein „magischer“ Läufer ohne Navigationsnetz. Die Höhe kommt aus einem kleinen Fächer senkrechter Strahlen
##              (Mitte, Scheibe DISK, zwei Punkte knapp voraus – alle 0,2 s): Rumpfmitte = höchstes Dach darunter +
##              SPIDER_CLEARANCE + halbe Rumpfhöhe (über Häusern mindestens so hoch, dass die Rumpfkugel frei ist),
##              mindestens Boden + SPIDER_PATROL_ALT (Gefecht: SPIDER_ENGAGE_ALT).
##              Waagerecht hält EINE Kugelabfrage je Bild den Rumpf aus den Fassaden; stößt er an, gleitet er an der
##              Wand entlang (nur x, nur z) oder bleibt stehen – und weil der Blick voraus das Dach schon sieht, STEIGT er
##              dort an der Fassade hoch: Das ist das Wandlaufen – vor einer hohen Fassade klettert sie seit 06.10. wie eine
##              Spinne hinauf (AUFSTIEG, Bauch zur Wand, Kopf oben). HINUNTER klettert sie kopfunter (WANDABSTIEG unten);
##              hängt der Rumpf ohne Fassade in der Nähe hoch über seiner Sollhöhe, läuft er kaum noch waagerecht und
##              sinkt, statt über die Straße hinauszuschweben. Die Lenkung (alle 0,5 s) prüft fünf Kurse (0, ±30, ±60°)
##              auf die höchste Dachkante entlang 8/16/24 m und nimmt den niedrigsten – so fädelt sie sich durch die
##              Straßenschluchten, statt über jeden 60-m-Turm zu klettern.
##   SCHLUCHT:  Zwischen Häusern nutzt sie die Höhe (_canyon): Querstrahlen finden Fassaden links UND rechts, die Beine
##              spreizen sich an beide Wände, der Rumpf steigt bis 2,5 m unter die niedrigere Dachkante und überspannt
##              Kreuzungen, hinter denen die Schlucht weitergeht. Endet sie ins Freie, klettert sie an der näheren Fassade
##              kopfunter hinunter (WANDABSTIEG). Auf freiem Feld bleibt der Rumpf unten.
##   WANDABSTIEG: Nutzer 06.10.: „das muss gut aussehen, wenn sie die Wand runter klettert.“ Wie eine echte Spinne: Die
##              Vorderbeine greifen über die Dachkante an die Fassade, der Rumpf kippt über die Kante und hängt fast parallel
##              zur Wand (Bauch zur Wand, eine Handbreit Luft, Kopf nach unten), die oberen Beine halten oben, die unteren
##              greifen die Wand hinunter, Schritt für Schritt; erreichen die Vorderfüße den Boden, richtet sie sich auf und
##              tritt von der Wand weg. Lage und Wandabstand kommen aus der Geometrie (Kante, Wand, Boden: _clamber_frame),
##              die Fußziele aus dem über die Kante „abgerollten“ Ruhering (_clamber_aim) – nicht aus Fußnormalen, darum
##              zittert die Lage nicht mit jedem Schritt.
##   AUFSTIEG:  Nutzer 06.10.: „die Spinne will aufs Dach, aber kurz davor kippt sie wieder runter, und sie versucht es dann
##              wieder.“ Gespiegelter Wandabstieg (clamber_up): Läuft sie auf eine hohe Fassade zu, deren Dach sie will,
##              dreht sie den Bauch zur Wand, klettert Kopf voran hinauf, rollt über die Kante und richtet sich oben auf.
##              Der Abstieg darf dabei nie starten (_clamber_update) – er tat es auf dem letzten halben Meter vor der Kante.
##   WACHHUND:  Sicherheitsnetz wie walker._watch_jam (_watch): kein Fortschritt zum Ziel oder Höhe pendelt -> 15 s auf der
##              Straße bleiben (keine Schlucht, kein Aufstieg), danach den Wegpunkt überspringen.
##   GRAVITON:  black_holes.gd zieht sie (gravity_pull: der Sog übersteuert ihr Lenken, die Füße rutschen und scharren)
##              und zermalmt sie im Kern (crush: voller Schaden, der Panzer hilft nicht). Gezogen werden reizt sie.
##   BEINE:     Prozedural (2-Gelenk-IK, eigenes _knee, gestellt über SpiderModel.pose_segment), Tetrapodengang: Gruppe A
##              {0,2,5,7} und B {1,3,4,6} wechseln sich ab (links/rechts versetzt). Ein Fuß STEHT, bis sein Idealpunkt
##              (Ruhering FOOT_RING um den Rumpf, nur mit dem Gieren gedreht) mehr als STEP_DRIFT weitergewandert ist – er
##              rutscht nie, er wird nur am Stück umgesetzt. Fußsuche erst beim Anheben, höchstens drei Strahlen:
##              1) senkrecht auf den vorhergesagten Idealpunkt (Dach oder Boden), 2) von der Hüfte zum Idealpunkt
##              (Fassade – Fuß an der Wand, oder die Dachkante), 3) zur Kletterwand bzw. senkrecht unter die Hüfte.
##              Ein Tritt, für den das Knie über den Rumpf nach innen klappen müsste (zu nah und zu waagerecht an der
##              Hüfte, _folds), zählt nicht. Nichts gefunden: Das Bein hängt und sucht alle 0,15 s neu. Stürzt das Haus
##              oder die Struktur unter einem Fuß ein (destruction Building/Struct), wird er sofort umgesetzt.
##              Stehen mehrere Füße an einer Wand, kippt der Rumpf ihr entgegen (Summe der Flächennormalen) – sichtbar
##              läuft sie die Wand hinauf (hinunter: WANDABSTIEG). Die Knie stehen hoch über dem Rumpf (Pol = oben +
##              außen): die Spinnen-Silhouette aus der Vogelperspektive.
##   GEFECHT:   Denktakt 0,3 s. Ziele: Agenten (Mission: Alarmradius / Alarm, freies Spiel: Fahndungsregeln der Miliz),
##              wer auf sie geschossen hat, im freien Spiel bewaffnete Feinde der Miliz (Punks, fremde Syndikate) und das
##              Gefolge eines feindlichen Trupps. Nie Polizei, Kirche, Zivilisten. Die besten VIER sichtbaren werden auf die
##              vier Laserkapseln verteilt (linke Kapseln nehmen linke Ziele); jede Kapsel hat ihren eigenen Feuertakt
##              (Schwenken, Feuerstoß, Pause, ggf. Aufladen mit eigener Leuchtkugel) – vier Strahlen, vier Rhythmen.
##              Geschossen wird mit combat._laser wie bei den Polizeidrohnen; vorher prüft je Schuss ein Strahl, ob ein
##              Milizionär im Weg steht. Missionsalarm (ALARM, wake): Solange hunt_time läuft, kennt sie den Platz des
##              nächsten Agenten auch ohne Sicht und geht im Gefecht auf ihn zu, gleich wie weit er weg ist.
##   KAMERA:    Die Spielkamera (40° Neigung, FOV 40) sieht über dem Bildmittelpunkt nur bis 0,364 x Zoom hoch. Läuft eine
##              wache Spinne in der Nähe über die Dächer, gibt _camera_zoom der Kamera mehr Zoomreichweite (extra_zoom).
##              Im GEFECHT sucht sie sich auf dem Abstandsring um ihr Ziel eine Stelle über der Straße.
##   RÜCKEN:    Von oben ist sie weich (damage: SPIDER_TOP_FACTOR – steiler Schuss nach unten auf die obere Rumpfhälfte,
##              Explosion über dem Rücken), sonst schluckt der Panzer einen Teil. Sie weiß das: Steht im Gefecht ein Feind
##              höher als ihr Rücken (Dach, Obergeschoss), geht sie auf sein Haus zu, klettert die Fassade hinauf bis auf
##              seine Höhe und richtet die zwei nächsten Kapseln auf ihn (_top_guard, RÜCKENWACHE).
##   NAHKAMPF:  Nutzer 05.10.: „die Spinne geht auch in den Nahkampf, und wenn sie über einem ist, schlägt sie mit ihren
##              freien Füßen nach einem.“ Steht ein Ziel auf ihrer Ebene nah (SPIDER_MELEE_APPROACH), läuft sie im Gefecht
##              auf ihn zu, bis er unter ihr ist (nicht hoch in der Schlucht: dort zählt nur, was die Beine von oben
##              erreichen). Unter/neben ihr (SPIDER_MELEE_REACH) holt der stehende Fuß, der ihm am nächsten ist, aus und
##              sticht zu (_melee, _advance_strike) – nur einer zur Zeit, die übrigen fünf und mehr bleiben stehen.
##   TOD:      Funken, Rauch, kleine Explosionen, die Beine knicken nach außen weg, der Rumpf sackt – dann fällt sie auf das,
##              was darunter liegt (Dach oder Straße), explodiert (combat._explode) und bleibt als verkohltes Wrack liegen.
##   RUHE:      Wie die Drohnen: außerhalb der Wach-Radien (Kamera, Agenten – hier WAKE_EXTRA größer) unsichtbar,
##              ohne KI, ohne Strahlen, stumm.
##   BRÜCKEN:   Nutzer 2026-10-21: „checke ob spider an den brücken gehindert werden können“. Skybridges (passages.gd) sind für
##              sie DECKEN, nie Dächer: Höhenstrahlen und Fußsuche sehen durch Brückendecks hindurch (_ray_solid, _flat_hold),
##              sie steigt nie auf eine Brücke und tritt nie auf eine. Liegt ein Deck in ihrem Beinkreis (BRIDGE_FOOT), müssen
##              Knie und Rumpf darunter passen: Die Sollhöhe sinkt rechtzeitig unter das Deck (_bridge_scan – oben in der
##              Schlucht klettert sie vor der Brücke hinunter, geht drunter durch und steigt dahinter wieder). Passt sie nicht
##              darunter (Unterkante unter ~8,8 m über ihrem Boden: Etage 2 und 3, Fachwerk langer Brücken, Brücke über einem
##              niedrigen Dach), ist die Brücke eine SPERRE: _bridge_guard hält sie am Beinkreis an wie an einer Wand (gleiten,
##              sonst stehen; nie hinauf durch das Deck), Lenkung, Abstandsring und Umherstreifen meiden die Stelle
##              (_bridge_barrier, auch ein Dach, an dessen Fassade die Brücke hängt), an einer Fassade mit Brücke klettert sie
##              nicht (_bridge_lane_free). Führt kein Kurs vorbei, gibt sie den Wegpunkt auf (bridge_walled) bzw. nach
##              BRIDGE_GIVE_UP am Beinkreis (Wachhund) – sie kehrt um oder nimmt den Weg über die Dächer. Auf einem Dach höher
##              als die Röhre läuft sie über eine Brücke daneben hinweg. Stürzt eine Brücke (gesprengt oder mit ihrem Haus),
##              ist eine Spinne darunter beim Aufschlag sofort zerstört (passages.gd „UNTER DER BRÜCKE“; bis dahin bleibt das
##              fallende Deck ihre Decke, _on_bridge_destroyed/_falling); fällt ihr Wrack auf ein Deck, bricht es durch
##              (passages.blast). Rammen tut sie Brücken nicht – sie sollen sie aufhalten.
## Kein Physikkörper: Getroffen wird sie analytisch über trace() (Rumpf-Ellipsoid im Wurzelraum, 16 Beinkapseln) – ein
## Körper auf LAYER_BUILDINGS stünde jedem Sicht- und Schussstrahl der Stadt im Weg, auch ihren eigenen.

const Config = preload("res://scripts/config.gd")
const LifeSeed = preload("res://scripts/world/life_seed.gd")   # Saat des Stadtlebens (je Karte, im Editor änderbar)
const Levels = preload("res://scripts/world/levels.gd")   # Keller (28/29) sind keine Fensterplätze: is_upper
const SpiderModel = preload("res://scripts/characters/spider_model.gd")
const SpiderBody = preload("res://scripts/characters/spider_body.gd")
const WeaponStats = preload("res://scripts/combat/weapon_stats.gd")
const CombatScript = preload("res://scripts/combat/combat.gd")
const NpcCombat = preload("res://scripts/combat/npc_combat.gd")
const Notoriety = preload("res://scripts/combat/notoriety.gd")
const AudioLoader = preload("res://scripts/audio/audio_loader.gd")
const Fx = preload("res://scripts/combat/fx.gd")
const Terrain = preload("res://scripts/world/terrain.gd")
const FreeformRuntime = preload("res://scripts/world/freeform/freeform_runtime.gd")
const SkybridgeKit = preload("res://scripts/world/underground/skybridge_kit.gd")   # Brücken: Deckdicke, Fachwerk (Kopf BRÜCKEN)
## Multiplayer Stufe 0 (2026-11-17): Agenten ALLER Trupps, Zusatzsichten (Wachzone), Netz-IDs der Spinnen
const Squads = preload("res://scripts/net/squads.gd")
const Views = preload("res://scripts/net/views.gd")
const NetIds = preload("res://scripts/net/net_ids.gd")

const SEED_OFFSET := 7417          # eigener Zufall (7103 = Drohnen): der Stadtzufall ctx.rng bleibt unberührt
const WEAPON := "pulse_laser"

# --- Gefecht ---------------------------------------------------------------------------------------------------------
const SPREAD_BONUS := 1.0          # Streuung obendrauf (Grad): ruhige Plattform, aber vier Kapseln gleichzeitig
const AIM_ERROR := 0.03            # Zielfehler je Meter Abstand (Drohne 0,03, Fußkämpfer 0,035)
const THINK_INTERVAL := 0.3
const MAX_SIGHT_RAYS := 8          # höchstens so viele Sichtstrahlen je Denktakt (nach Rang geordnet)
const POD_COUNT := 4               # so viele Ziele gleichzeitig
const AGENT_WEIGHT := 0.8          # Rang = Abstand x Gewicht: Agenten zuerst ...
const PROVOKED_WEIGHT := 0.6       # ... und wer auf sie geschossen hat, noch eher
const FREE_NEAR := 30.0            # freies Spiel: ab Fahndungsstufe 2 greift sie Agenten in diesem Umkreis an
const EYE_LEAN := 2.5              # Sichtstrahl beginnt so weit zum Ziel hin vom Bauch: sie beugt sich über die Dachkante
const RIDER_AIM_LIFT := 0.3        # Sichtstrahl auf einen Insassen: so weit über presence_point (Wagendach)
const LOSE_TIME := 9.0             # so lange ohne Sicht, dann zurück in den Streifengang
const DRAW_TIME := 0.5             # Kapsel schwenkt auf ein neues Ziel, bevor sie schießt
const RETARGET_TIME := 0.2         # ... beim Wechsel von einem Ziel zum nächsten
const BURST_TIME := Vector2(0.8, 1.5)
const BURST_PAUSE := Vector2(0.4, 0.9)
const SHOT_SOUND_MS := 70          # Schussgeräusch höchstens so oft je Spinne (vier Kapseln, sonst ein Brei)
const SHOT_DB := -3.0
const ALARM_GAP := 0.5             # Passanten-Panik (combat._alarm) höchstens so oft je Spinne
const BANNER_MS := 8000            # HUD-Meldung „eröffnet das Feuer“ höchstens so oft je Agent
const ALARM_WAKE := 60.0           # Missionsalarm: so lange bleibt sie mindestens wach
const POD_TRACK := 7.0             # so schnell schwenken die Kapseln einem Ziel nach (Annäherung je Sekunde)
const POD_REST := 3.0              # ... und ohne Ziel zurück in die Ruhelage
# Rückenwache: ein Feind, dessen Augen (Füße + TOP_EYE) höher stehen als ihr Rücken + TOP_MARGIN, ist eine Gefahr ...
const TOP_EYE := 1.5
const TOP_MARGIN := 0.5
const TOP_HOLD := 4.0              # ... und bleibt es, bis er so viel tiefer steht (sonst stiege sie auf sein Dach, sähe
								   # ihn nicht mehr als Gefahr, kehrte zum Abstandsring auf die Straße zurück – Pendeln)
const TOP_NEAR := 10.0             # so nah (waagerecht): Sollhöhe auf seine Höhe heben – hinauf an der Fassade
const TOP_STOP := 6.0              # so nah (waagerecht) bleibt sie bei ihm stehen – aber erst auf seiner Ebene (TOP_FLOOR):
								   # Stand er an der Dachkante, schwebte sie sonst 45 s neben dem Dach, Beine in der Luft
const TOP_FLOOR := 1.5             # ... d. h. unter ihrer Mitte liegt höchstens so viel tiefer als seine Füße Dach

# --- Nahkampf (_melee; Nutzer 05.10.: „wenn sie über einem ist, schlägt sie mit ihren freien Füßen nach einem“) ---------
# Weite, Schaden und Takt stehen in config.gd (SPIDER_MELEE_*); hier nur Form und Ablauf des Stichs.
const MELEE_ABOVE := 0.3           # Ziel steht höchstens so hoch über der Rumpfmitte (darunter oder daneben, nie darüber)
const MELEE_LEG_REACH := 0.85      # x LEG_REACH: so weit darf seine Brust höchstens von der zustechenden Hüfte sein
const MELEE_CHEST := 1.2           # Brust über den Füßen (Reichweite, Sichtstrahl von der Hüfte)
const MELEE_LEVEL := 3.0           # Hinlaufen nur auf ihrer Ebene: seine Füße höchstens so weit über/unter ihrem Boden
const MELEE_APPROACH_HOLD := 3.0   # wer schon angelaufen wird, bleibt es bis SPIDER_MELEE_APPROACH + so viel (kein Pendeln)
const MELEE_CLOSE := 2.5           # so nah (waagerecht an der Mitte) bleibt sie stehen: Er steht unter ihr, außen an den Hüften
const MELEE_STEER := 0.15          # Lenktakt beim Hinlaufen (sonst STEER_TICK 0,5 s: 2,5 m blind – sie liefe über ihn hinweg)
const MELEE_BRAKE := 0.8           # Anlauftempo = Bremsweg aus ACCEL x so viel Reserve: Sie hält bei MELEE_CLOSE an
const MELEE_MIN_PLANTED := 5       # so viele Füße stehen weiter, während einer zusticht
const MELEE_MOVE := 0.25           # Tempoanteil, solange ein Fuß zusticht – die anderen setzen dann nicht um (_legs)
const MELEE_SAME_LEG := 2.0        # Meter Aufschlag für dasselbe Bein wie zuletzt ...
const MELEE_SAME_SIDE := 0.75      # ... und für dieselbe Seite: Sie sticht abwechselnd
## Wand zwischen Hüfte und Ziel oder vor dem Ausholpunkt: Dieses Bein setzt so lange (ms) aus, im nächsten Bild versucht
## es das nächstbeste. Vorher setzte die ganze Spinne aus und wählte danach wieder dasselbe Bein – wer 0,5 m vor einer
## Fassade stand, auf die sie zulief, war unverwundbar (die vorderen Beine holten immer in die Wand aus).
const MELEE_BLOCK_MS := 1000
## Nur Beine, deren Stichpunkt (geklemmt, _strike_point) höchstens so viel x SPIDER_MELEE_HIT_RADIUS neben ihm liegt:
## Sonst wählte der Seitenwechsel für einen knapp neben der Mitte Stehenden die ferne Seite, und jeder zweite Stich ging
## sicher daneben. Seit den längeren Beinen (06.10.) erreicht keine Sichel mehr den Fleck ~1 m um die Bauchmitte (dort
## stünde man ohnehin im Bauch); das Anlaufen hält bei MELEE_CLOSE, da steht er neben den Hüften.
const MELEE_SURE := 0.9
const MELEE_AIM_UNTIL := 0.5       # Anteil des Ausholens, in dem der Stichpunkt noch mitzielt – danach steht er: ausweichbar
## AUSHOLEN: Der Fuß hebt sich ~2,7 m (von der Straße bis knapp über die Hüfte) und rückt etwas nach außen, das Knie zieht
## hoch über die Hüfte zurück – die sichtbare Warnung. Näher an die Hüfte geht nicht: Unter sqrt(TIBIA² - FEMUR²) = 5,5 m
## Hüfte–Fuß (mit den 5,2 + 7,6-m-Beinen seit 06.10. abends; 6,4 m bei 14,8, 4,8 m bei 11,6) und dabei waagerecht klappte
## die IK das Knie über den Rumpf nach innen (_folds). Von dort dreht die Sichel um das fast stillstehende Knie hinunter
## aufs Ziel (_strike_path) – ein Hieb, kein Schieben.
const MELEE_COCK_OUT := 6.35       # Ausholpunkt: so weit waagerecht vor der Hüfte (Hüftrichtung; 7,3 bei 14,8-m-Beinen) ...
const MELEE_COCK_UP := 0.45        # ... und so hoch über ihr (Rumpf-oben). Knie dann ~0,8 m außen, 5,1 m über der Hüfte
const MELEE_COCK_TURNS := [0.0, 0.6, -0.6]   # Ausholrichtung (rad neben der Hüftrichtung): die erste ohne Wand davor
## Stichpunkt so hoch über seinen Füßen: Die Sichel fährt durch ihn bis auf den Boden. 0,05 statt 0,2: Die lange Sichel
## erreicht so (tiefer = weiter von der Hüfte) auch Ziele knapp neben dem Bauch.
const MELEE_AIM_Y := 0.05
## Stichpunkt höchstens so weit innen (unter dem Rumpf) neben der Hüfte (_strike_point). 0,6 bei der 8,8-m-Sichel (weiter
## innen führe sie schräg durch den Panzer), mit der 7,6-m-Sichel 0,7 (Python-Nachbau 06.10. abends: 0 von 293 Stichwegen
## durch den Rumpf, 1 Zielfeld ohne Stich – mit 0,6 waren es 5).
const MELEE_INWARD := 0.7
const MELEE_MIN_SPAN := 2.55       # Hüfte -> Stichpunkt mindestens (die IK klemmt bei |5,2 - 7,6| + 0,05 = 2,45 m)
const MELEE_STAB_REACH := 0.97     # x LEG_REACH: weiter sticht sie nicht
const MELEE_PUSH_FLAT := 0.8       # Stoßrichtung: nach unten + so viel von ihr weg (Rückstoß, Ragdoll)
const MELEE_SOUND_MS := 500        # Servogeräusch höchstens so oft je Spinne
const MELEE_WINDUP_PITCH := 1.3    # der 1,32-s-Servo schneller abgespielt: passt ins Ausholen
const MELEE_HIT_PITCH := 0.55      # Einschlag: weapon_drop.wav tief = schwerer Stahlschlag
const MELEE_HIT_DB := 0.0
const MELEE_MISS_DB := -4.0        # Fehlstich: Abpraller auf dem Boden

# --- Treffer ---------------------------------------------------------------------------------------------------------
const FEMUR_RADIUS := 0.32         # Trefferkapsel Oberschenkel (Modell: 0,45 -> 0,3, mal SpiderModel.SCALE)
const TIBIA_RADIUS := 0.24         # Trefferkapsel Schiene (Modell: 0,35 -> Spitze, mal SpiderModel.SCALE)
const FLAME_FACTOR := 0.5          # Flammen: der Panzer hält die Hälfte ab
const TOP_HIT_Y := -0.15           # x BODY_HALF.y: Schuss von oben zählt nur, wenn er über dieser Ebene (Wurzelraum) trifft
const BLAST_TOP_Y := 0.5           # Explosion zählt als „von oben“, wenn der Hautpunkt über dieser Ebene (Wurzelraum) liegt
const BLAST_TOP_REACH := 1.6       # ... und waagerecht höchstens so viele Rumpfbreiten (BODY_HALF.x) von der Mitte
const HIT_EFFECT_MS := 90          # Funken höchstens so oft je Spinne
const RICOCHET_MS := 250           # Abprallgeräusch höchstens so oft
const WEAK_FLASH_MS := 200         # Lichtblitz an der Schwachstelle höchstens so oft (Fx-Lichtbudget: 10)
const REPORT_MS := 600             # Fahndungsmeldung höchstens so oft
const EVENT_HIT := 4.0             # auf die Spinne geschossen (wie Drohne)
const EVENT_DESTROYED := 25.0      # Spinne zerstört (Drohne 18, Polizist getötet 30)
const HELP_RANGE := 30.0           # Milizionäre in dieser Nähe gehen nach dem Abschuss auf den Schützen los

# --- Graviton (black_holes.gd: gravity_pull, crush) ------------------------------------------------------------------
const PULL_HOLD := 0.15            # so lange wirkt ein Sog nach (black_holes setzt ihn jeden Physikschritt neu)
const HOLE_BLAST_MS := 1200     # so kurz nach dem letzten Sog gilt eine Explosion als die des zerfallenden Lochs
const PULL_FULL := 6.0             # ab so viel Sog (m/s) lenkt sie gar nicht mehr selbst, darunter anteilig
const PULL_ACCEL := 12.0           # waagerechte Beschleunigung unter vollem Sog (sonst ACCEL – der Sog soll sie mitreißen)
const PULL_SLIP := 4.0             # ab so viel Sog verlieren die Füße den Halt: rutschen mit und setzen hastig nach
const PULL_FOOT_SLIDE := 0.6       # ... stehende Füße rutschen mit diesem Anteil des Sogs
const PULL_PROVOKE_MS := 250       # gezogen werden reizt sie wie ein Treffer – höchstens so oft ausgewertet

# --- Fortbewegung ----------------------------------------------------------------------------------------------------
const SOLID_MASK := Config.LAYER_BUILDINGS | Config.LAYER_GROUND   # Füße und Höhenfächer: Dächer, Fassaden, Boden
const ALT_TICK := 0.2              # so oft wird die Sollhöhe neu abgetastet
const STEER_TICK := 0.5            # so oft wird der Kurs neu gewählt
const REST_TICK := 0.3             # = Config.ACTIVITY_TICK
const WAKE_EXTRA := 26.0           # Wach-Radien größer als für Figuren: Beine 12,8 m (Fußkreis 7,8 m), ein Rumpf, den man von weit sieht
const PROBE_UP := 80.0             # Höhenstrahlen beginnen so weit über dem Rumpf ...
const PROBE_TOP := 170.0           # ... mindestens aber so hoch über der Fahrbahn (Editor-Häuser bis 150 m)
const DISK := 2.6                  # Radius der Scheibe aus vier Höhenproben um die Mitte
## Blick voraus im Streifengang (früh steigen = schräg die Fassade hoch). Nutzer 05.10.: „die Beine sind nun kürzer; wenn
## die Spinne ein Hochhaus runter geht, ist der Abstand immer noch wie vorher mit langen Beinen“ – 6/12 m waren für
## 25-m-Beine; 11,6-m-Beine überbrücken keine 12 m mehr.
const LOOK_PATROL := [2.5, 5.0]
const LOOK_ENGAGE := [2.0]         # ... im Gefecht nur knapp: sie soll unten bleiben, nicht über Häuser steigen
## Kommt die Sollhöhe von einem Dach NEBEN oder VOR ihr (die Mitte steht noch nicht darüber), liegt sie so viel höher
## (Nutzer 06.10.: „sie will aufs Dach, aber kurz davor kippt sie wieder runter“): Dach + 2,62 lag nur 0,10 m über der
## Höhe, ab der die Rumpfkugel (2,52 m) über die Kante darf – der Höhenregler kroch über eine Sekunde an der Lippe, und
## dort startete der Wandabstieg. Im Nachstellungslauf brachte +0,8 sie an allen drei Dächern im ersten Versuch hinauf.
const MOUNT_LIFT := 0.6
## Gemessen (spider_test, B008 15 m): 1,5 / 3,0 / 0,15 hielten den Rumpf 2,7–4,1 m vor der Fassade, auf den letzten
## Metern über dem Boden lief sie aber schon wieder an (5,6 m). Jetzt enger. Seit 06.10. gilt das nur noch, wenn KEINE
## Fassade in der Nähe ist – an einer Wand klettert sie im WANDABSTIEG hinunter (CLAMBER_*).
const DESCEND_EXCESS := 0.8        # Rumpf so weit über der Sollhöhe: ab hier läuft sie langsamer (klettert hinunter) ...
const DESCEND_SPAN := 2.0          # ... und so viel weiter darüber nur noch mit DESCEND_MIN des Tempos
const DESCEND_MIN := 0.05
const LEDGE_DROP := 4.0            # liegt voraus so viel tiefer als unter ihr (Dachkante): vorher abbremsen ...
const LEDGE_SLOW := 0.35           # ... auf diesen Anteil des Tempos – an der Kante kommt sie dann nicht in Fahrt an
## WANDABSTIEG (Nutzer 06.10.: „das muss gut aussehen, wenn sie die Wand runter klettert“; siehe Kopf, _clamber_*). Im
## Python-Nachbau (Haus 15 m, Bewegung, Kugelprüfung und Ellipsoid je Bild) rollt der Rumpf in ~2 s über die Kante, hängt
## 1,35 m vor der Wand (0,45 m Luft unter dem Bauch), klettert mit 2 m/s und steht ~2,5 s nach dem Wandfuß wieder
## aufrecht 2,9 m vor ihr – ohne dass der Panzer je in Wand, Kante oder Boden schneidet.
const CLAMBER_START := 3.0         # so viel tiefer will sie (Wunschhöhe), als sie hängt: an der Fassade hinunter
const CLAMBER_EDGE_LOOK := 6.0     # Dachkante so weit voraus suchen (die Vorderfüße greifen ~6,6 m voraus über sie; 7 bei 14,8-m-Beinen)
const CLAMBER_EDGE_DROP := 2.0     # Fassadenstrahl so tief unter der Dachkante (von außen zurück auf das Haus)
const CLAMBER_FACE_COS := 0.3      # ... die Fassade muss so sehr in ihre Laufrichtung zeigen (sie geht über DIESE Kante)
const CLAMBER_PROBE := 6.0         # hoch in der Luft ohne Kante: Rundum-Strahlen nach der nächsten Fassade, so lang (7 bei 14,8)
## AUFSTIEG (clamber_up, siehe Kopf): Fassade so weit voraus (Strahl auf Rumpfhöhe entlang des Kurses), ihr zugewandt
## (CLAMBER_FACE_COS) und mindestens CLAMBER_UP_RISE höher als der Rumpf – und ihr Dach ist das Ziel (Wegpunkt, Rückenwache,
## Blick voraus): Dann klettert sie wie eine Spinne hinauf, statt aufrecht 2,5 m vor der Wand hochzuschweben, 7 von 8 Füßen
## auf der Straße (so sah das Wandlaufen bis 06.10. aus). Im Python-Nachbau (Haus 15 m) schneidet der Panzer nie die Wand
## oder die Kante; ~5 s die Wand hinauf, ~2,5 s über die Kante, aufrecht ~1,2 m hinter ihr.
const CLAMBER_UP_LOOK := 4.5       # Rumpfkugel 2,52 m + 2 m: hier steht sie, wenn der Blick voraus das Dach erst sieht
const CLAMBER_UP_RISE := 3.0       # niedrigere Kanten (Mauer, Kiosk) nimmt sie wie bisher im Wandlaufen
const CLAMBER_CLIMB := 2.5         # so schnell klettert sie hinauf (m/s; frei steigt sie SPIDER_CLIMB 5) – sichtbar Schritt für Schritt
const CLAMBER_GOAL_MOVE := 8.0     # ihr Ziel springt so weit weg UND der Kurs zeigt vom Haus weg: doch nicht hinauf (Abstieg)
const CLAMBER_ROOF_NEAR := 30.0    # Ziel „auf diesem Dach“: gleiche Höhe (±1,5 m) und höchstens so weit von der Fassade
const CLAMBER_SKIP := 0.3          # Höhenproben näher als so viel vor der Fassade (oder dahinter, im Haus) zählen nicht
const CLAMBER_FLOOR_OUT := 3.0     # Boden unter der Kante: so weit vor der Fassade gemessen, solange sie noch oben ist
const CLAMBER_LOST := 0.6          # so lange (s) keine Fassade mehr gefunden: Abstieg beenden
const CLAMBER_PITCH := 1.4835      # 85°: so steil hängt der Rumpf an der Wand (Bauch zur Wand, Kopf nach unten)
const CLAMBER_PIVOT := 1.2         # Kippen beginnt, wenn die Rumpfmitte so weit vor der Dachkante steht
const CLAMBER_LEVEL := 4.5         # auf den letzten so vielen Metern über der Sollhöhe richtet sie sich auf ...
const CLAMBER_LEVEL_LOW := 0.3     # ... ganz aufrecht schon so knapp darüber
const CLAMBER_GAP := 0.45          # Luft zwischen Panzer (Ellipsoid BODY_HALF) und Fassade
const CLAMBER_MARGIN := 0.3        # Kugelprüfung an der Wand: Panzerdicke zur Wand + so viel (kleiner als CLAMBER_GAP)
const CLAMBER_GAIN := 1.5          # Wandabstand halten: m/s je Meter Abweichung ...
const CLAMBER_PUSH := 1.2          # ... höchstens so schnell
const CLAMBER_DESCENT := 2.0       # so schnell klettert sie hinunter (m/s; frei sinkt sie SPIDER_DESCENT) – bedächtig
const CLAMBER_HEAD := 0.5          # der gekippte Panzer (Kopf) bleibt mindestens so hoch über dem Boden
const CLAMBER_TILT_RATE := 1.6     # so schnell folgt die Lage der Soll-Neigung (Annäherung je Sekunde)
const CLAMBER_EXIT := 0.4          # so nah an der Sollhöhe (unten, bzw. über der Kante, wenn sie wieder hinauf will) ...
const CLAMBER_EXIT_TILT := 0.21    # ... und so aufrecht (12°): wieder gewöhnlich laufen
const CLAMBER_LOW_MAX := 5.0       # hängt sie so lange (s) unten fest (Laterne, Mast vor der Wand), endet der Abstieg trotzdem
const CLAMBER_LANDING := 5.6       # vor der Fassade so weit frei (Boden tief): sonst kein Abstieg – unten käme sie nicht los
const CLAMBER_RAY_OUT := 2.0       # Wandstrahlen beginnen so weit vor der Fassade
const CLAMBER_MIN_SPAN := 5.9      # Wandtritt mindestens so weit von der Hüfte (näher und flach klappt das Knie, ab 5,5 m)
const CLAMBER_SHIN_SLACK := 0.6    # trifft die Sichel (Knie -> Fuß) das Haus früher als so weit vor dem Fuß: kein Tritt
const CLAMBER_HANG_LIFT := 1.3     # hängendes Bein: zu seinem Zielpunkt, so weit vor der Fläche (1,5 bei 14,8-m-Beinen)
## Gemessen im Prüflauf 06.10. (B006, Fassade 14 m breit, 36 m hoch): Der Fußring (18 m Durchmesser) ist breiter als eine
## Turmfassade – die vier mittleren Beine griffen 8,5 m seitlich über die Hausecken ins Leere und hingen fast den ganzen
## Abstieg (Stockschritte mit 0,6 m/s, 20 s für 30 m), die hinteren blieben auf dem Dach und stachen durch die Kante (bis
## 3,5 m tief). Darum: Fassadenenden messen, den Ring seitlich stauchen (die Beine spreizen dafür weiter hinauf/hinunter)
## und einen Dachtritt, der durch die Kante stäche, auf die Lippe der Dachkante setzen.
const CLAMBER_EXTENT_STEP := 1.0   # Fassadenende suchen: Wandstrahlen im Meterabstand seitlich der Rumpfmitte
const CLAMBER_SIDE_MARGIN := 0.9   # Wandfüße mindestens so weit vor dem Fassadenende (Hausecke)
const CLAMBER_SIDE_SPAN := 0.95    # weiteste seitliche Auslage des Rings (sin 1,25 rad) als Anteil von FOOT_RING
const CLAMBER_SQUEEZE_MIN := 0.3   # stärker staucht der Ring seitlich nicht (sehr schmale Pfeiler)
const CLAMBER_LIP := 0.35          # Dachtritt, der durch die Kante stäche: statt dessen so knapp hinter der Kante
## SCHLUCHT (Nutzer 05.10.: „zwischen Häusern soll die Spinne immer versuchen die Höhe zu nutzen“; auf freiem Feld bleibt
## der Rumpf unten): Fassaden links UND rechts quer zum Kurs -> Beine an beide Wände, Rumpf bis knapp unter die niedrigere
## Dachkante (_canyon).
## So weit tasten die Querstrahlen je Seite: halbe Straßenschlucht (Straßenachse -> Fassade, 10 m seit der 9-m-Fahrbahn)
## plus 3,5 – Schluchten bis 27 m (vorher 10: bis 20 m; Bein 12,8; 11,5 bei 14,8, 9 bei 11,6)
const CANYON_RAY := (Config.BLOCK_SPACING - Config.SIDEWALK_SIZE) / 2.0 + Config.SIDEWALK_SETBACK + 3.5
const CANYON_LOW := 3.0            # verfehlt der Strahl auf Rumpfhöhe (niedrigeres Haus): noch einmal so hoch über dem Boden
const CANYON_TOP_MARGIN := 2.5     # Rumpfmitte so weit unter der niedrigeren Dachkante
const CANYON_ALT_MAX := 50.0       # ... höchstens so hoch über dem Boden (darüber reicht auch der Spinnen-Zoom nicht mehr)
const CANYON_MIN_WALL := 8.0       # ohne Zerstörungs-Verwalter: Wände erst ab dieser Höhe (Laternen, Masten: LAYER_BUILDINGS)
const CANYON_HOLD := 1.0           # verliert die Mitte eine Wand (Tor, Gasse, Hauslücke): so lange (s) bleibt sie oben
const CANYON_LOOK := 8.75          # Blick voraus: Geht die Schlucht hier weiter ... (wächst mit den Beinen: 8 / 10 bei 11,6 / 14,8 m)
const CANYON_BRIDGE := 15.5        # ... oder so viel weiter dahinter (über eine Kreuzung hinweg)? Eine Fassade quer davor zählt auch
const CANYON_T_COS := 0.7          # ... aber nur, wenn sie ihr zugewandt ist und höchstens CANYON_LOOK + Straßenbreite entfernt
const CANYON_GAP := 4.0            # so viele Meter Lauf, auf denen voraus nichts weitergeht: Die Schlucht endet – hinunter
const CANYON_INSET := 0.5          # Fußpunkt der Beine so weit HINTER die Fassade gelegt (die Fußsuche trifft dann die Wand)
const CANYON_LEG_COS := 0.3        # ... nur für Beine, die mindestens so sehr zur Wand zeigen (die anderen: Ruhering)
const CANYON_CENTER_GAIN := 0.8    # mittig zwischen den Wänden halten: m/s je Meter Versatz ...
const CANYON_CENTER_MAX := 1.5     # ... höchstens so schnell
const STEER_ANGLES := [0.0, 30.0, -30.0, 60.0, -60.0]
const STEER_SAMPLES := [8.0, 16.0, 24.0]
const DEVIATION_WEIGHT := 0.25     # Meter Dachhöhe, die ein Grad Umweg wert ist
const STEER_NEAR := 8.0            # näher am Ziel: geradewegs hin, ohne Strahlen
const OUT_OF_AREA := 1000.0        # Strafwert für Proben außerhalb des Spielfelds
const AREA_MARGIN := 10.0          # Abstand zum Rand des Spielfelds
const ARRIVE := 4.0                # so nah (waagerecht) gilt ein Wegpunkt als erreicht
const ROOF_GOAL := 3.0             # Wegpunkt so hoch über dem Boden = auf einem Dach: geradewegs hin (klettern)
const STANDOFF_SLACK := 3.0        # um so viel darf der Gefechtsabstand schwanken, bevor sie sich bewegt
const RING_STEPS := 8              # Kandidaten auf dem Abstandsring um das Ziel (alle 45°)
const RING_WEIGHT := 0.05          # Meter Hindernishöhe je Grad Umweg auf dem Abstandsring
const ACCEL := 3.0                 # waagerechte Beschleunigung (m/s²): ein schweres Gerät, kein Sprinter
const VERT_ACCEL := 8.0            # senkrechte Beschleunigung
const ALT_GAIN := 1.2              # Höhenregler: Sollsteiggeschwindigkeit je Meter Abweichung
const ALT_MAX := 220.0
const BLOCK_CLIMB_AFTER := 0.6     # so lange waagerecht festgefahren, dann klettert sie in jedem Fall die Wand hoch
const CLIMB_BONUS_MAX := 80.0
const TURN_SLOW := 0.35            # Streifengang: so langsam, solange sie noch quer zum Kurs steht
const WANDER_WAIT := Vector2(2.0, 6.0)
const DEFAULT_HOME_RADIUS := 70.0
const GOAL_TIMEOUT := 45.0         # so lange Laufen ohne Ankunft: Wegpunkt überspringen (verkeilt)
## WACHHUND (_watch; Nutzer 06.10.: „sie klettert hoch und wieder runter, und wieder“ / „hängt zwischen Häusern fest“) –
## ein Sicherheitsnetz wie walker._watch_jam, falls eine Regel doch wieder gegen eine andere arbeitet: Kommt sie WATCH_STALL
## Sekunden lang ihrem Ziel nicht WATCH_GAIN Meter näher (Klettern zählt als Fortschritt), oder kehrt ihre Höhe in
## WATCH_WINDOW Sekunden WATCH_FLIPS-mal an einer Stelle um (je WATCH_FLIP Meter Gegenrichtung), bleibt sie WATCH_LOCK Sekunden auf der
## Straße: keine Schlucht, kein Aufstieg, kein Blick voraus, kein Hochklettern bei Blockade, Kurs um die Häuser herum. Geht
## es danach immer noch nicht voran, überspringt sie den Wegpunkt (bzw. wählt ein neues Streifziel).
const WATCH_STALL := 6.0
const WATCH_GAIN := 1.0
const WATCH_FLIP := 3.0
const WATCH_FLIPS := 3
const WATCH_WINDOW := 15.0
const WATCH_SPOT := 10.0           # ... und nur Umkehrungen an EINER Stelle (so nah beieinander): Schluchtstufe, Dach und
								   # Abstieg nacheinander an verschiedenen Häusern sind kein Pendeln (Prüflauf 06.10.)
const WATCH_LOCK := 15.0
const DEBUG_WATCH := false         # true: jede Auslösung in die Konsole
const TILT_MAX := 1.2217           # 70°: so weit kippt der Rumpf an der Wand höchstens
const TILT_RATE := 2.0
const UP_WEIGHT := 1.5             # Kippen: Hochachse = normalize(UP x 1,5 + Summe Fußnormalen x 0,35)
const NORMAL_WEIGHT := 0.35
const BOB := 0.2                   # so weit taucht der Panzer ein, wenn eine Beingruppe anhebt
# Spinnen-Zoom (camera_rig.extra_zoom): Spinnen in diesem Umkreis um den Kamerapivot zählen ...
const ZOOM_REACH := 70.0
const ZOOM_HEADROOM := 4.6         # ... Rumpf + so viel muss unter den oberen Bildrand passen (die Knie: seit 06.10. abends 4,3 m darüber) ...
const ZOOM_SLOPE := 0.364          # ... der bei 40° Neigung / FOV 40 so hoch je Meter Zoom über dem Pivot liegt (tan 20°)
const ZOOM_EXTRA_MAX := 100.0
const ZOOM_EASE := 12.0            # Meter Zoomreichweite je Sekunde, um die die Grenze wieder schrumpft

# --- Brücken (Nutzer 2026-10-21: „checke ob spider an den brücken gehindert werden können“; Kopf BRÜCKEN) -----------------
## Gemessen 21.10. (ug_test, Probe b2_spider_bridge_probe): Die Höhenstrahlen trafen das Brückendeck wie ein Dach – die
## Spinne stieg unter einer 15-m-Brücke senkrecht DURCH das Deck (Steigen prüft _move nicht) und lief oben auf ihr; in der
## Schlucht hing der Rumpf in der Glasröhre, die Beine stachen 3000+ Bilder lang durch Deck und Röhre.
const BRIDGE_REFRESH_MS := 1000    # so oft wird die Brückenliste aus passages.gd nachgelesen (bridge_destroyed: sofort)
## Knie (samt Nabe) höchstens so weit über der Rumpfmitte. Gemessen im Gang auf der Straße: Mitte 2,6 m, Knie bis 7,7 m
## (+5,1) – dazu Nabe 0,32 und Reserve. Gespreizt in der Schlucht 4,4, an der Wand bis 5,9 (BRIDGE_CLAMBER_SPAN).
const BRIDGE_TOP_RISE := 5.6
## Luft zur Deckunterkante (samt Fachwerk) bzw. über der Röhre. Etage-3-Decks (Unterkante 8,65 m) liegen genau auf
## Kniehöhe (Knie samt Nabe gemessen bis 8,2 m): Mit 0,25–0,4 entschied die Bordsteinkante (Rumpf 2,6–2,9 m), ob sie
## durchkam – ein Flackern zwischen Sperre und Durchgang (Probe 21.10.). 0,6: Etage 2 und 3 sperren immer, ab Etage 4
## (Unterkante 11,65 m) geht sie immer darunter durch.
const BRIDGE_MARGIN := 0.6
const BRIDGE_TUBE := 3.2           # Röhre/Portal über dem Deck (SkybridgeKit.TUBE_HEIGHT 2,9 + Rippe; Steg-Portal 2,6 + 0,3)
## Beinkreis für die Prüfung: Liegt der Deckrand höchstens so weit (waagerecht) von der Rumpfmitte, müssen Knie und Rumpf
## unter das Deck passen (oder sie steht auf einem Dach höher als die Röhre). Im Gang stehen die Knie ~4,5 m aus der Mitte,
## aber steht ein Fuß fast unter seiner Hüfte (an der Wand hochsteigen), klappt das Knie bis Hüfte (2,1) + Oberschenkel (5,2)
## hinaus – gemessen 21.10.: Knie 4,7 m hinter der Hüfte in der Röhre einer 7 m entfernten Brücke. Darum 7,6 statt 5,6.
const BRIDGE_FOOT := 7.6
## Blick voraus der Sollhöhe: So weit vor dem Beinkreis zählt eine Brücke schon – oben in der Schlucht sinkt sie, BEVOR die
## Beine das Deck erreichen (Bremsweg 5 m/s bei ACCEL 3: 4,2 m, dazu ein Höhentakt).
const BRIDGE_LOOK := 7.0
const BRIDGE_BRACE_DROP := 7.0     # gespreizt in der Schlucht: die Wandtritte so tief unter der Mitte (WALL_AIM_DROP + Hüfte)
const BRIDGE_CLAMBER_SPAN := 6.8   # an der Wand (Abstieg/Aufstieg): Beine so weit über und unter dem Rumpf
const BRIDGE_BODY_GAP := 2.6       # Rumpf (BODY_HALF.z) über dem Deck: so nah am Deckrand sinkt bzw. steigt sie nie hindurch
const BRIDGE_LANE := 8.3           # Kletterbahn (Wandabstieg/Aufstieg): Brücke so nah daneben -> dort nicht klettern (FOOT_RING + 0,5)
const BRIDGE_BARRIER := 500.0      # Lenkung/Abstandsring: Probe in einer Brückensperre zählt wie eine so hohe Dachkante
const BRIDGE_STEER_NEAR := 4.0     # zusätzliche Lenkprobe so weit voraus (nur Sperre): eine Brücke gleich vor ihr
const BRIDGE_ON_DECK := 1.2        # Figur steht auf einer Brücke: Füße höchstens so weit über/unter dem Deck (Rückenwache)
const BRIDGE_CRASH_DAMAGE := 1000.0   # Wrack fällt durch ein Deck: so viel Schaden (passages.blast) – die Brücke bricht
const BRIDGE_SKIP := 3             # Strahl an so vielen Brückendecks übereinander vorbei
const BRIDGE_GIVE_UP := 4.0        # so lange (s) am Stück von einer Brücke aufgehalten: Wachhund auslösen (umkehren)
const BRIDGE_CLIMB_STEP := 2.0     # Lenkung: Kletterweg zu einem höheren Dach in solchen Schritten auf Brücken geprüft
const FALL_CEILING_MS := 6000      # stürzende Brücke bleibt höchstens so lange eine Decke (Sturz 2–2,5 s; sonst bis bridge_crushed)

# --- Beine -----------------------------------------------------------------------------------------------------------
const GROUP_A := [0, 2, 5, 7]      # Tetrapodengang: diese vier heben zusammen ab, die anderen vier im Wechsel
## Idealpunkt: so weit waagerecht von der Rumpfmitte (= SpiderModel.REST_RADIUS). Mit den 12,8-m-Beinen (06.10. abends)
## 7,8 (14,8-m-Beine: 9,0, 11,6-m-Beine: 6,4): Auf der Straße stehen die Knie ~6,9 m hoch (3,4 m über dem Rücken), die
## Sichel ~25° schräg nach außen – die Spinnen-Silhouette, keine senkrechten Tischbeine. Hüfte–Fuß 6,2–6,5 m (wie zuvor
## rund die halbe Beinlänge), sicher über den 5,5 m, unter denen das Knie klappt.
const FOOT_RING := 7.8
const STEP_TIME := 0.42            # Dauer eines Schritts bei Streifentempo (schneller: kürzer)
const STEP_SPEED_MIN := 0.8
const STEP_SPEED_MAX := 1.8
const STEP_LIFT := 1.0             # Schrittbogen: so hoch hebt der Fuß ab ... (wächst mit den Beinen: 0,9 / 1,15 bei 11,6 / 14,8 m)
const STEP_LIFT_PER_M := 0.15      # ... plus so viel je Meter Schrittweite
const STEP_DRIFT := 2.9            # so weit darf der Idealpunkt wandern, bevor der Fuß umgesetzt wird (2,6 / 3,3 bei 11,6 / 14,8 m)
const SOFT_DRIFT := 0.5            # Gruppe „ist dran“: schon ab diesem Anteil (hält den Wechseltakt)
const JOIN_DRIFT := 1.0            # ... und ein Bein der Gruppe geht nur mit, wenn es selbst so weit gewandert ist
const VERTICAL_DRIFT := 0.7        # Steigen/Sinken des Rumpfs zählt so stark wie waagerechtes Wandern
const REACH_STEP := 0.97           # x Beinlänge: so gestreckt, dann wird umgesetzt
const EMERGENCY_REACH := 0.995     # ... so gestreckt: Notschritt, ohne auf die andere Gruppe zu warten
const PLANT_REACH := 0.95          # x Beinlänge: so weit darf ein neuer Fußpunkt höchstens weg sein
const HANG_REACH := 0.8            # hängendes Bein: so lang ausgestreckt Richtung Idealpunkt
const HANG_RATE := 4.0
const SEARCH_GAP := 0.15           # höchstens eine Fußsuche je Bein in dieser Zeit
const PREDICT := 0.35              # Fußsuche zielt so viele Sekunden voraus (Rumpftempo)
const MIN_PLANTED := 3             # weniger stehende Füße: nur noch SLOW_UNPLANTED Tempo
const SLOW_UNPLANTED := 0.3
const FLAT_NORMAL := 0.6           # Normale so steil nach oben: Dach oder Boden
const WALL_NORMAL := 0.4           # Normale so flach: Fassade
const WALL_OFFSET := 0.15          # Wandfuß so weit vor der Fassade (Balkone und Schilder haben keine Kollision)
const WALL_TOP_MARGIN := 1.5       # Wandfuß mindestens so weit unter der Dachkante (Kronen-Verkleidung der Türme)
const DECK_LIFT := 0.25            # sichtbares Dach liegt so weit über dem Kollisionskörper (Rooftop.DECK_HEIGHT)
const WALL_AIM_DROP := 6.4         # Wandstrahl zielt höchstens so tief unter die Hüfte (auf dem Dach: an die Kante; 5,8 / 7,4 bei 11,6 / 14,8 m)
const CLIMB_REACH := 1.0           # beim Steigen zielt der Wandstrahl um Steigtempo x so viel höher (Füße klettern mit)
const SAME_SPOT := 0.5             # neuer Fußpunkt so nah am alten: kein Schritt, nur neu verankern
const POLE_OUT := 0.6              # Kniepol: oben + außen x 0,6
const FOLD_INBOARD := 0.3          # Knie läge so weit innen (zur Rumpfmitte) als die Hüfte: Tritt verwerfen (_folds)

# --- Tod -------------------------------------------------------------------------------------------------------------
const DYING_TIME := 1.6
const DYING_FLASHES := [0.25, 0.8, 1.35]
const BUCKLE_SLIDE := 1.8          # Füße rutschen beim Zusammenbrechen so schnell nach außen (m/s)
const BUCKLE_SINK := 0.55          # ... und der Rumpf sackt so schnell (m/s) – 0,9 m: geduckt hängt er nur 2,6 m hoch
const GRAVITY := 16.0
const REST_LIFT := 0.75            # Wrack: Rumpfmitte so hoch über dem, worauf es liegt
## Tote Beine liegen gespreizt auf diesem Ring. Hüfte -> Fuß muss mehr als sqrt(TIBIA² - FEMUR²) = 5,5 m sein, sonst
## klappt das Knie über den Rumpf nach innen (4,2 gab 2,1–2,5 m: alle Oberschenkel gekreuzt über dem Wrack). Mit den
## 12,8-m-Beinen 9,5 (10,5 bei 14,8 m): Hüfte–Fuß ≥ 7,4 m, jedes Knie ≥ 1,5 m außen und ≥ 4,3 m über der Hüfte (auch gekippt).
const LIMP_RING := 9.5
const WRECK_BLAST := 5.0
const WRECK_DAMAGE := 90.0
const WRECK_FIRE := 1.6
const WRECK_FIRE_TIME := 35.0
const WRECK_SMOKE_TIME := 45.0

enum State { PATROL, ENGAGE, DYING, DEAD }


## Ein Bein: Oberschenkel- und Schienen-Pivot aus spider_model.gd plus Gangzustand.
class Leg:
	var femur: Node3D
	var tibia: Node3D
	var hip := Vector3.ZERO          # Hüftgelenk im Wurzelraum (SpiderModel)
	var angle := 0.0                 # Ruherichtung in der Rumpfebene (rad, 0 = vorn)
	var side := 1                    # -1 links, +1 rechts
	var group := 0                   # 0 = Gruppe A, 1 = Gruppe B
	var foot := Vector3.ZERO         # Fußspitze (Welt)
	var normal := Vector3.UP         # Fläche unter dem stehenden Fuß
	var building = null              # destruction.gd Building unter dem Fuß (Einsturz!) oder null
	var collider = null              # Kollisionskörper unter dem Fuß (Strukturen: Kaserne, Mauer, Mast – Einsturz!)
	var wall := false                # Fuß steht an einer Fassade
	var planted := false
	var stepping := false
	var hanging := false
	var from := Vector3.ZERO         # Schritt: von ...
	var to := Vector3.ZERO           # ... nach
	var from_n := Vector3.UP
	var to_n := Vector3.UP
	var to_building = null
	var to_collider = null
	var to_wall := false
	var t := 0.0
	var dur := 0.42
	var lift := 2.0
	var ideal := Vector3.ZERO        # Idealpunkt in diesem Bild (nur x/z)
	var anchor := Vector3.ZERO       # Idealpunkt, für den der Fuß gesetzt wurde (nur x/z)
	var anchor_y := 0.0              # Rumpfhöhe dabei
	var search_cd := 0.0
	var hip_w := Vector3.ZERO        # zuletzt gestellt (Welt) – für die Trefferkapseln
	var knee_w := Vector3.ZERO
	var tip_w := Vector3.ZERO
	# Nahkampf (_melee): Das Bein sticht zu – außerhalb des Gangs, es zählt nicht als stehend
	var striking := false
	var strike_phase := 0            # 0 Ausholen, 1 Stich, 2 zurück
	var strike_t := 0.0
	var strike_from := Vector3.ZERO  # Ausholen: hier stand der Fuß
	var strike_to := Vector3.ZERO    # Stichpunkt (Welt; zielt beim Ausholen mit, mit dem Stich eingefroren)
	var strike_floor := 0.0          # Boden unter dem Ziel (Funken beim Fehlstich)
	var strike_turn := 0.0           # Ausholrichtung: so weit (rad) neben der Hüftrichtung – frei von Wänden
	var strike_knee := Vector3.ZERO  # geplantes Knie (_strike_path): _pose_legs stellt genau dieses, statt es neu zu lösen
	var melee_block_ms := 0          # bis dahin sticht dieses Bein nicht (Wand vor Hüfte oder Ausholpunkt, _melee)


## Eine Brücke aus passages.gd (nur gelesen): Deck als Rechteck von a nach b (Deckoberkante y_a .. y_b), quer ±hw.
class BridgeSpan:
	var id := ""
	var a := Vector3.ZERO            # Ende a (Fassade, y = Deckoberkante)
	var dir := Vector3.FORWARD       # waagerecht a -> b
	var perp := Vector3.RIGHT
	var span := 0.0                  # waagerechte Länge
	var hw := 1.34                   # halbe Deckbreite samt Borden
	var y_a := 0.0
	var y_b := 0.0
	var under := 0.35                # Deck + Fachwerk unter der Oberkante


## Eine Laserkapsel mit eigenem Ziel und eigenem Feuertakt.
class Pod:
	var pivot: Node3D
	var muzzle: Node3D
	var mount := Vector3.ZERO        # Wurzelraum
	var rest := Quaternion.IDENTITY  # Ruhelage des Pivots (lokal)
	var target = null
	var forced := false              # Rückenwache: zielt auf den Feind, der höher steht als ihr Rücken
	var draw := 0.0
	var burst := 0.0
	var pause := 0.0
	var cooldown := 0.0
	var charge_goal := 0.0
	var temper := 0.5
	var gun = null                   # combat.gd Gun: Ladung und Leuchtkugel dieser Kapsel


class Spider:
	var node: Node3D                 # Wurzel mit spider_body.gd; Ursprung = Rumpfmitte, vorn = -Z
	var model: Dictionary            # SpiderModel.build()
	var id := ""                     # Missions-Kennung ("" im freien Spiel)
	var state := State.PATROL
	var asleep := false
	var health := 0.0
	var max_health := 0.0
	var manager = null               # der Verwalter (spiders.gd), für spider_body.gd
	var body: Node3D
	var body_rest := Vector3.ZERO
	var legs: Array = []             # Leg
	var pods: Array = []             # Pod
	var eyes: Array = []
	var meshes: Array = []
	var belly_light: OmniLight3D
	var belly_energy := 1.2
	var weak_glow := 0.0             # Treffer auf die Schwachstelle: das rote Licht flammt auf und klingt ab
	var motor: AudioStreamPlayer3D
	var motor_db := -40.0
	# Auftrag
	var team := ""                   # "" freies Spiel, "hostile", "neutral"
	var alert := 0.0
	var alarm_raised := false
	var hunt_time := 0.0
	var wake_time := 0.0
	var patrol: Array[Vector3] = []
	var waits: Array[float] = []
	var mode := "loop"
	var home := Vector3.ZERO
	var home_radius := 70.0
	var guard_yaw := 0.0
	var wp := 0
	var wp_dir := 1
	var wait := 0.0
	var arrived := false
	var route_done := false
	var goal := Vector3.ZERO
	var has_goal := false
	var goal_time := 0.0             # so lange läuft sie schon auf den aktuellen Wegpunkt zu
	# Bewegung
	var pos := Vector3.ZERO          # Rumpfmitte (ohne Wippen)
	var yaw := 0.0
	var yaw_rate := 0.0              # rad/s im letzten Bild (Drehen auf der Stelle braucht schnellere Schritte)
	var up := Vector3.UP
	var vel := Vector3.ZERO          # waagerecht
	var vy := 0.0
	var heading := Vector3.FORWARD
	var speed_goal := 0.0
	var alt_base := 0.0
	var alt_need := 0.0
	var alt_pref := 0.0
	var climb_bonus := 0.0
	var blocked_time := 0.0
	var wall_normal := Vector3.ZERO
	var alt_tick := 0.0
	var steer_tick := 0.0
	var think := 0.0
	var rest := 0.0
	var next_group := 0
	var bob := 0.0
	var settled := false
	var settle_frames := 0
	# Schlucht (_canyon)
	var canyon_top := -INF           # niedrigere Dachkante der Schlucht, an der die Sollhöhe hängt (-INF = keine)
	var canyon_hold := 0.0           # Nachlauf, nachdem die Mitte eine Wand verloren hat (s)
	var canyon_open := 0.0           # Meter Lauf, auf denen voraus keine Schlucht weitergeht
	var braced := false              # beide Fassaden bekannt: Beine an die Wände, mittig halten
	var brace_live := false          # ... in DIESEM Takt gemessen (nur dann mittig halten – nicht über der Kreuzung)
	var wall_r := Vector3.ZERO       # rechte Fassade: Punkt ...
	var wall_r_n := Vector3.ZERO     # ... und Normale (waagerecht, zur Schlucht hin)
	var wall_l := Vector3.ZERO       # linke Fassade
	var wall_l_n := Vector3.ZERO
	var canyon_ban := false          # nach einem Abstieg: in DIESER Straße nicht wieder hinauf (erst nach dem Verlassen)
	var canyon_free := 0.0           # ... so lange (s) schon keine zwei Wände mehr um die Mitte
	var under_top := 0.0             # Oberkante unter der Rumpfmitte (Dach oder Straße; _sample_altitude)
	var look_prev := -INF            # Blick voraus im letzten Höhentakt (erst zwei Takte hintereinander zählen)
	# Wandabstieg (_clamber_*): kopfunter an einer Fassade hinunter
	var clamber := false
	var clamber_n := Vector3.ZERO    # Fassadennormale (waagerecht, aus dem Haus heraus)
	var clamber_p := Vector3.ZERO    # ein Punkt auf der Fassade
	var clamber_top := 0.0           # ihre Dachkante
	var clamber_floor := 0.0         # Boden davor (Straße, tieferes Dach): dorthin will sie
	var clamber_lost := 0.0          # so lange (s) ist die Fassade schon nicht mehr gefunden
	var clamber_low := 0.0           # so lange (s) hängt sie schon unten, ohne von der Wand freizukommen (Laterne, Gasse)
	var clamber_pitch := 0.0         # Soll-Neigung zur Wand (rad, 0 = aufrecht); _tilt dreht die Hochachse dorthin
	var clamber_radius := 0.0        # Kugelradius der Fassadenprüfung in diesem Bild (_move)
	var clamber_hold := -INF         # Rumpfmitte mindestens so hoch: der gekippte Kopf bleibt über dem Boden
	var clamber_ends := Vector2(-INF, INF)   # Fassadenenden entlang der Wand (UP x Normale); ±INF = breiter als der Ring
	var clamber_up := false          # AUFSTIEG: hinauf aufs Dach (Kopf oben) statt hinunter
	var clamber_roof := 0.0          # ... Oberkante des Dachs hinter der Kante (Kollision), darüber will sie
	var clamber_goal := Vector3.ZERO # ... ihr Ziel beim Beginn (springt es weit weg und zeigt der Kurs vom Haus: Abstieg)
	var clamber_bump := 0.0          # ... so viel höher, weil hinter der Kante etwas im Weg stand (Radarmast, Aufbau)
	# Wachhund (_watch)
	var steer_goal := Vector3.ZERO   # Ziel des letzten Lenktakts (Wegpunkt, Abstandsring, Feind)
	var wd_goal := Vector3.INF       # ... dessen Fortschritt gerade gemessen wird
	var wd_best := INF               # nächster waagerechter Abstand bisher
	var wd_time := 0.0               # so lange (s) schon kein Fortschritt
	var wd_dir := 0                  # Höhe: zuletzt steigend (+1) oder sinkend (-1)
	var wd_ext := 0.0                # ... höchster bzw. tiefster Punkt seitdem
	var wd_flips: Array[Vector3] = []   # Höhenumkehr: (x, z, wd_clock)
	var wd_clock := 0.0
	var wd_lock := 0.0               # so lange (s) noch auf der Straße bleiben
	var wd_strikes := 0              # Auslösungen für dasselbe Ziel
	# Brücken (_bridge_scan, _bridge_guard)
	var bridge_near: Array = []      # BridgeSpan in Reichweite (Höhentakt), leer = keine Prüfung je Bild
	var bridge_cap := INF            # Sollhöhe höchstens so hoch: unter dem Deck durch (INF = keine Brücke)
	var bridge_stop := 0.0           # so lange (s) hält eine Brücke sie gerade auf (Lenkung neu wählen)
	var bridge_walled := false       # letzter Lenktakt: jeder Kurs zum Ziel endet an einer Brückensperre
	var bridge_crashed: Array = []   # Wrack: durch diese Decks schon gebrochen (ids)
	# Schwarzes Loch (gravity_pull)
	var pull_vel := Vector3.ZERO     # waagerechter Sog (m/s)
	var pull_time := 0.0
	var pull_ms := 0                 # zuletzt als Reizung ausgewertet
	var pulled_ms := -100000         # zuletzt überhaupt gezogen (Schlussexplosion des Lochs erkennen)
	# Gefecht
	var targets: Array = []
	var primary = null
	var hunt = null
	var top_threat = null            # Rückenwache: Feind, der höher steht als ihr Rücken (oder null)
	var drop_ahead := false          # voraus geht es tief hinunter (Dachkante): langsamer anlaufen
	var last_seen := Vector3.ZERO
	var unseen := 0.0
	var provoked := {}
	var stun := 0.0
	var stun_fx := 0.0
	var culprit = null
	var hit_ms := 0
	var ricochet_ms := 0
	var flash_ms := 0
	var report_ms := 0
	var shot_ms := 0
	var alarm_cd := 0.0
	# Nahkampf (_melee)
	var strike_leg := -1             # Bein, das gerade zusticht (-1 = keins)
	var strike_target = null         # ... und wen es treffen soll
	var strike_last := -1            # zuletzt zustechendes Bein ...
	var strike_side := 0             # ... und seine Seite: abwechselnd zustechen
	var melee_cd := 0.0              # Pause bis zum nächsten Stich (s)
	var melee_mark = null            # auf ihn läuft sie im Gefecht zu (Halteschwelle MELEE_APPROACH_HOLD)
	var leg_ms := -100000            # Servogeräusch zuletzt (ms)
	# Tod
	var dying := 0.0
	var falling := false
	var fall_v := 0.0
	var floor_y := 0.0
	var spark_cd := 0.0
	var flash_at: Array = []
	var lean := Vector3.UP
	var plume: GPUParticles3D
	## Multiplayer Stufe 0 (2026-11-17): Netz-ID (net_ids.gd) – freie Spinnen des Aufbaus KIND_SPIDER + laufender Index, sonst
	## Spiel-ID (Missionsspinnen; ihre Kennung bleibt id)
	var net_id := 0
	## Multiplayer Stufe 3b (2026-11-18): nur als PUPPE beim Mitspieler (puppet_pose/puppet_step am Dateiende) – letzte Lage und
	## Gier fürs Tempo (vel/yaw_rate aus der Lageänderung), Zeitpunkt der letzten Probe, Bits und Kapselwinkel der Nutzlast,
	## Sterben ohne Bild (QUIET)
	var net_prev := Vector3.INF
	var net_prev_yaw := 0.0
	var net_ms := 0
	var net_flags := 0
	var net_pods := PackedVector2Array()
	var net_quiet := false


var spiders: Array[Spider] = []

var _ctx
var _squad
var _crowd
var _combat
var _notoriety
var _interiors
var _camera_rig
var _sfx
var _npc_combat
var _banner
var _mats
var _stats := {}
var _rng := RandomNumberGenerator.new()
var _by_node := {}              # Wurzelknoten -> Spider (Schützen-Erkennung)
var _banner_ms := {}            # Agent -> Zeitpunkt der letzten HUD-Meldung
var _ray_q := PhysicsRayQueryParameters3D.new()      # EIN Strahl für alles (Felder je Aufruf gesetzt)
var _shape_q := PhysicsShapeQueryParameters3D.new()  # EINE Kugelabfrage für den Rumpf
var _sphere := SphereShape3D.new()
var _wall_sphere := SphereShape3D.new()   # ... an der Wand (WANDABSTIEG): so groß, wie der gekippte Panzer zur Wand reicht
var _motor_stream: AudioStream
var _motor_loaded := false
var _wreck_mat: Material
var _area := Rect2()
var _area_ready := false
var _spawned := 0
## Multiplayer Stufe 0 (2026-11-17): so viele freie Spinnen des Aufbaus (spawn ohne opts, main._spawn_free_spiders) gibt es
## schon – ihr laufender Index ist die Aufbau-ID KIND_SPIDER. Missionsspinnen (opts mit "id") zählen nicht mit.
var _built_free := 0
var _bridges: Array = []        # BridgeSpan (_bridge_spans, gelesen aus passages.gd)
var _bridges_ms := -100000      # zuletzt nachgesehen
var _bridges_count := -1        # so viele Durchgänge beim letzten Lesen (passage_ids)
var _bridges_dirty := true      # neu lesen (erster Blick, bridge_destroyed)
var _bridges_hooked = null      # passages-Knoten, an dessen bridge_destroyed wir hängen (_hook_bridges)
var _hook_ms := -100000         # zuletzt danach gesucht
var _falling := {}              # id -> {"span": BridgeSpan, "left": Hälften bis zum Aufschlag, "until": ms} (_on_bridge_destroyed)
var _no_exclude: Array[RID] = []
## Multiplayer Stufe 3b (2026-11-18): Host im Mehrspieler: net_bus = EventHost (ReplicationHost setzt es) – je EINE Zeile in den
## Ereignis-Funktionen spawn (nur Spiel-ID), _strike_begin, _start_death, _forget. Mitspieler: net_puppet = true – die Spinnen
## sind Puppen (puppet_pose/puppet_step am Dateiende, _process bleibt aus), _strike_hit trifft dort nie.
var net_bus = null
var net_puppet := false


func _init() -> void:
	name = "Spiders"
	_rng.seed = LifeSeed.mix(["spiders", SEED_OFFSET])   # Saat des Stadtlebens (life_seed.gd), steht vor dem Stadtbau
	_sphere.radius = SpiderModel.BODY_HALF.x + 0.6
	_wall_sphere.radius = _sphere.radius
	_shape_q.shape = _sphere
	_shape_q.collision_mask = Config.LAYER_BUILDINGS


func setup(ctx, squad, crowd, combat, notoriety, interiors, camera_rig, sfx, npc_combat = null, banner = null) -> void:
	_ctx = ctx
	_squad = squad
	_crowd = crowd
	_combat = combat
	_notoriety = notoriety
	_interiors = interiors
	_camera_rig = camera_rig
	_sfx = sfx
	_npc_combat = npc_combat
	_banner = banner
	_mats = ctx.materials if ctx != null else null
	# Pulslaser als Bordwaffe, eine Kopie für alle vier Kapseln (combat._laser liest nur aus dem Wörterbuch)
	_stats = WeaponStats.of(WEAPON).duplicate()
	_stats["damage"] = float(_stats["damage"]) * Config.SPIDER_DAMAGE
	_stats["spread"] = float(_stats.get("spread", 0.0)) + SPREAD_BONUS
	_stats["range"] = Config.SPIDER_RANGE
	_stats["interval"] = Config.SPIDER_FIRE_INTERVAL


## Geteilte Meshes und Materialien des Modells freigeben (combat._exit_tree).
static func release() -> void:
	SpiderModel.release()


func _exit_tree() -> void:
	# Leuchtkugeln der Ladeschüsse hängen unter combat – beim Abbau der Stadt direkt weg
	for s in spiders:
		for pod: Pod in s.pods:
			if pod.gun != null and pod.gun.orb != null and is_instance_valid(pod.gun.orb):
				pod.gun.orb.queue_free()


# ==============================================================================
#  EINSETZEN
# ==============================================================================

## Eine Spinne bei pos (Dach- oder Straßenpunkt) mit Blick yaw. opts: "id", "health" (Faktor), "team" ("" | "hostile" |
## "neutral"), "alert" (Alarmradius), "patrol" (Wegpunkte, nicht eingerastet), "waits", "mode" ("loop" | "pingpong" |
## "once"), "home_radius" (Umherstreifen, 0 = Wache an der Stelle).
## Sie steht sofort fertig da: Rumpf auf der Sollhöhe über dem, was unter pos liegt, alle Füße gesetzt. Antwortet der
## Physikraum noch nicht (Einsetzen beim Stadtbau), holt _settle das im ersten Bild nach, in dem ein Strahl trifft.
func spawn(pos: Vector3, yaw: float, opts := {}) -> Spider:
	if _mats == null:
		push_warning("Spinne: kein Materialverwalter (setup fehlt) – keine Spinne eingesetzt")
		return null
	var model: Dictionary = SpiderModel.build(_mats)
	var root: Node3D = model.get("root")
	if root == null:
		push_warning("Spinne: spider_model.gd lieferte keine Wurzel")
		return null
	root.set_script(SpiderBody)
	_spawned += 1
	root.name = "MilitiaSpider_%d" % _spawned
	var s := Spider.new()
	s.manager = self
	s.node = root
	s.model = model
	s.id = str(opts.get("id", ""))
	s.max_health = Config.SPIDER_HEALTH * maxf(float(opts.get("health", 1.0)), 0.05)
	s.health = s.max_health
	s.team = str(opts.get("team", ""))
	s.alert = maxf(float(opts.get("alert", 0.0)), 0.0)
	var route = opts.get("patrol", [])
	if route is Array:
		for p in route:
			if p is Vector3:
				s.patrol.append(p)
	var pauses = opts.get("waits", [])
	if pauses is Array:
		for w in pauses:
			s.waits.append(float(w))
	s.mode = str(opts.get("mode", "loop"))
	s.home = pos
	# Ohne Angabe: im freien Spiel umherstreifen (70 m), in einer Mission ist „keine Route, kein Radius“ die WACHE
	# (mission_runner übergibt home_radius nur beim Verhalten wander)
	var roam: float = DEFAULT_HOME_RADIUS if s.team == "" else 0.0
	s.home_radius = maxf(float(opts.get("home_radius", roam)), 0.0)
	s.guard_yaw = yaw
	s.yaw = yaw
	s.heading = Basis(Vector3.UP, yaw) * Vector3.FORWARD   # Blickrichtung: _canyon tastet auch im Stehen quer dazu
	s.think = _rng.randf() * THINK_INTERVAL
	s.rest = _rng.randf() * REST_TICK
	var body_script := root as SpiderBody
	if body_script != null:
		body_script.spider = s
	if s.team != "":
		root.set_meta("mission_team", s.team)   # npc_combat._same_faction: dieselbe Missionsseite schießt nicht durcheinander
	add_child(root)

	# Teile aus dem Modell übernehmen
	var body_node = model.get("body")
	if body_node is Node3D:
		s.body = body_node
		s.body_rest = s.body.position
	var legs_data: Array = model.get("legs", [])
	for i in legs_data.size():
		var ld = legs_data[i]
		if not (ld is Dictionary):
			continue
		var leg := Leg.new()
		leg.femur = ld.get("femur")
		leg.tibia = ld.get("tibia")
		leg.hip = ld.get("hip", Vector3.ZERO)
		leg.angle = float(ld.get("angle", 0.0))
		leg.side = int(ld.get("side", 1))
		leg.group = 0 if GROUP_A.has(i) else 1
		s.legs.append(leg)
	var pods_data: Array = model.get("pods", [])
	for k in pods_data.size():
		var pd = pods_data[k]
		if not (pd is Dictionary):
			continue
		var pod := Pod.new()
		pod.pivot = pd.get("pivot")
		pod.muzzle = pd.get("muzzle")
		pod.mount = pd.get("mount", Vector3.ZERO)
		if pod.pivot != null:
			pod.rest = pod.pivot.quaternion
		pod.temper = _rng.randf()
		pod.gun = CombatScript.Gun.new()
		s.pods.append(pod)
	for e in model.get("eyes", []):
		s.eyes.append(e)
	for m in model.get("meshes", []):
		s.meshes.append(m)
	var light = model.get("belly_light")
	if light is OmniLight3D:
		s.belly_light = light
		s.belly_energy = (light as OmniLight3D).light_energy
	_add_motor(s)

	# Vorläufig: so hoch, wie die Spezifikation es für den Start verlangt, Füße auf dem Boden. _settle setzt das richtig,
	# sobald der Physikraum antwortet (meist sofort).
	var ground := Terrain.ground_at(pos.x, pos.z)
	s.pos = Vector3(pos.x, maxf(pos.y, ground) + Config.SPIDER_PATROL_ALT, pos.z)
	s.alt_base = s.pos.y
	_apply_transform(s)
	_rest_legs(s)
	_pose_legs(s)
	spiders.append(s)
	_by_node[root] = s
	# Multiplayer Stufe 0 (2026-11-17): Netz-ID ohne Zufallszug – freie Spinne des Aufbaus (keine opts) = KIND_SPIDER + Index
	if opts.is_empty():
		NetIds.assign(s, NetIds.build_id(NetIds.KIND_SPIDER, _built_free))
		_built_free += 1
	else:
		NetIds.assign(s)
	_settle(s)
	if net_bus != null and NetIds.is_runtime(s.net_id): net_bus.call("spider_spawn", s, pos, yaw, maxi(0, ["", "hostile", "neutral"].find(s.team)))   # Multiplayer Stufe 3b: SPIDER_SPAWN (nur Spiel-IDs)
	return s


## Fahrgeräusch: Original-SW Spider.WAV, eine durchgehende Motor-/Servoschleife. Einmal geladen und geteilt; looped()
## verändert den Stream, darum eine Kopie (load_stream liefert bei importierten Dateien die geteilte Ressource).
func _motor_stream_get() -> AudioStream:
	if not _motor_loaded:
		_motor_loaded = true
		var loaded := AudioLoader.load_stream(Config.SFX_SPIDER_PATH)
		if loaded != null:
			var copy := loaded.duplicate() as AudioStream
			_motor_stream = AudioLoader.looped(copy if copy != null else loaded)
	return _motor_stream


func _add_motor(s: Spider) -> void:
	var stream := _motor_stream_get()
	if stream == null:
		push_warning("Spinnengeräusch nicht gefunden: %s" % Config.SFX_SPIDER_PATH)
		return
	var player := AudioStreamPlayer3D.new()
	player.name = "Motor"
	player.stream = stream
	player.volume_db = -40.0
	player.max_distance = Config.SFX_SPIDER_RANGE
	# Bezugsabstand 14 m und lineare Dämpfung: Die Spielkamera hängt 40–70 m entfernt (über Dächern weiter, Spinnen-Zoom);
	# quadratisch gedämpft wäre sie dort kaum noch zu hören
	player.unit_size = Config.SFX_SPIDER_REF
	player.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	# Nah nicht lauter als eingestellt (sonst +9 dB direkt neben ihr), fern ohne Godots Tiefpass – der machte das Surren
	# einer Spinne hoch in der Schlucht dumpf (Nutzer: „ich höre sie nur richtig, wenn sie am Boden ist“)
	player.max_db = 0.0
	player.attenuation_filter_db = 0.0
	player.panning_strength = 0.6
	s.node.add_child(player)
	player.play(_rng.randf() * maxf(stream.get_length() - 0.05, 0.0))   # jede an anderer Stelle der Schleife
	player.stream_paused = true
	s.motor = player


## Startaufstellung: Sollhöhe über dem, was unter dem Einsetzpunkt liegt, und alle Füße auf echte Tritte – ohne
## Schrittanimation. false = der Physikraum antwortet noch nicht (im nächsten Bild wieder).
func _settle(s: Spider) -> bool:
	if s.settled:
		return true
	var space := _space()
	if space == null:
		return false
	s.settle_frames += 1
	var probe := _ray(space, Vector3(s.pos.x, s.pos.y + 300.0, s.pos.z),
		Vector3(s.pos.x, Terrain.height_at(s.pos.x, s.pos.z) - 60.0, s.pos.z), SOLID_MASK, false)
	if probe.is_empty() and s.settle_frames < 120:
		return false   # Boden fehlt noch im Physikraum (gerade erst gebaut) – sonst gäbe es keine Tritte
	s.settled = true
	_sample_altitude(s, space, false)
	s.pos.y = s.alt_base
	s.wd_ext = s.pos.y   # Wachhund: die Starthöhe ist kein Höhenwechsel
	s.vy = 0.0
	_apply_transform(s)
	var xform := s.node.global_transform
	var yaw_basis := Basis(Vector3.UP, s.yaw)
	for leg: Leg in s.legs:
		leg.hip_w = xform * leg.hip
		leg.ideal = _ideal(s, leg, yaw_basis)
		var aim := Vector3(leg.ideal.x, Terrain.ground_at(leg.ideal.x, leg.ideal.z), leg.ideal.z)
		var found := _foothold(s, leg, aim, space)
		if found.is_empty():
			leg.planted = false
			leg.hanging = true
			_hang(s, leg, 1.0)
			continue
		_plant(leg, found)
		leg.anchor = aim
		leg.anchor_y = s.pos.y
	_pose_legs(s)
	return true


## Vorläufige Füße (vor _settle): auf dem Boden des Ruherings, damit nichts als Knäuel im Ursprung hängt.
func _rest_legs(s: Spider) -> void:
	var yaw_basis := Basis(Vector3.UP, s.yaw)
	for leg: Leg in s.legs:
		leg.ideal = _ideal(s, leg, yaw_basis)
		leg.foot = Vector3(leg.ideal.x, Terrain.ground_at(leg.ideal.x, leg.ideal.z), leg.ideal.z)
		leg.normal = Vector3.UP
		leg.planted = false
		leg.hanging = false


# ==============================================================================
#  ÖFFENTLICH (combat.gd, combat_mode.gd, minimap.gd, mission_runner.gd, spider_body.gd)
# ==============================================================================

## Trefferprüfung für combat._trace: Rumpf-Ellipsoid (BODY_HALF, im Wurzelraum – Schräglage an der Wand zählt mit) und
## 16 Beinkapseln, Letztere nur, wenn der Strahl überhaupt in Beinreichweite am Rumpf vorbeigeht. Schießt eine Spinne
## selbst (oder irgendein Kind von ihr), wird nichts getroffen – ihre Mündungen sitzen am eigenen Rumpf.
func trace(from: Vector3, dir: Vector3, max_dist: float, shooter) -> Dictionary:
	if spiders.is_empty():
		return {}
	if shooter != null and is_spider_node(shooter):
		return {}
	var best := {}
	var best_dist := minf(max_dist, 5000.0)   # endlich halten: die Kapselprobe rechnet mit dem Strahlende
	var bound: float = SpiderModel.LEG_REACH + 4.0
	for s in spiders:
		if not _hittable(s):
			continue
		var center := s.node.global_position
		var rel := center - from
		var along := rel.dot(dir)
		if along < -bound or along > best_dist + bound:
			continue
		if (rel - dir * along).length() > bound:
			continue
		var t_body := _hit_body(s, from, dir)
		if t_body >= 0.0 and t_body < best_dist:
			best_dist = t_body
			var p := from + dir * t_body
			best = {"distance": t_body, "point": p, "normal": _body_normal(s, p), "spider": s, "spider_part": "body"}
		for leg: Leg in s.legs:
			# Grobtest je Bein: Kugel um das Knie, die beide Segmente umschließt (spart die Kapselrechnung für die meisten)
			var to_knee := leg.knee_w - from
			var t_knee := to_knee.dot(dir)
			var leg_r: float = SpiderModel.TIBIA_LEN + 1.0
			if t_knee < -leg_r or t_knee > best_dist + leg_r or to_knee.length_squared() - t_knee * t_knee > leg_r * leg_r:
				continue
			for seg in 2:
				var a: Vector3 = leg.hip_w if seg == 0 else leg.knee_w
				var b: Vector3 = leg.knee_w if seg == 0 else leg.tip_w
				var t_leg := _hit_capsule(from, dir, best_dist, a, b, FEMUR_RADIUS if seg == 0 else TIBIA_RADIUS)
				if t_leg >= 0.0 and t_leg < best_dist:
					best_dist = t_leg
					var q := from + dir * t_leg
					best = {"distance": t_leg, "point": q, "normal": _capsule_normal(q, a, b, dir), "spider": s,
						"spider_part": "leg"}
	return best


## Mauszielhilfe: Spinne, deren Rumpfmitte höchstens Rumpfradius + max_offset neben dem Strahl liegt (die nächste).
## max_t: so weit trägt der Mausstrahl, bevor er auf ein Haus trifft (combat._resolve_aim) – eine Spinne hinter dem Turm,
## auf dessen Fassade man zeigt, übernimmt sonst den Zeiger.
func pick(from: Vector3, dir: Vector3, max_offset: float, max_t := INF) -> Spider:
	var best: Spider = null
	var best_offset := INF
	var radius: float = maxf(SpiderModel.BODY_HALF.x, SpiderModel.BODY_HALF.z)
	for s in spiders:
		if not _hittable(s):
			continue
		var center := s.node.global_position
		var t := (center - from).dot(dir)
		if t <= 0.0 or t > max_t + radius:
			continue
		var offset := (from + dir * t).distance_to(center)
		if offset <= radius + max_offset and offset < best_offset:
			best_offset = offset
			best = s
	return best


## Zielpunkt der Agenten: Rumpfmitte, 0,3 m angehoben – wer von oben (Dach) schießt, trifft damit zuerst den Rücken.
func aim_point(s) -> Vector3:
	var sp := s as Spider
	if sp == null or not is_instance_valid(sp.node):
		return Vector3.ZERO
	return sp.node.global_position + Vector3.UP * 0.3


## Punkt knapp über dem Rücken (in der Schräglage mitgedreht): Dort geht eine auf die Spinne geworfene Granate hoch
## (combat._throw) – von oben, auf die Schwachstelle.
func top_point(s) -> Vector3:
	var sp := s as Spider
	if sp == null or not is_instance_valid(sp.node):
		return Vector3.ZERO
	return sp.node.global_transform * Vector3(0.0, SpiderModel.BODY_HALF.y + 0.15, 0.0)


func alive(s) -> bool:
	if s == null or not (s is Spider):
		return false
	var sp := s as Spider
	return spiders.has(sp) and is_instance_valid(sp.node) and sp.state != State.DYING and sp.state != State.DEAD


## Treffer. part: "body" | "leg" (aus trace), "blast" (Explosion; dir = von der Sprengmitte zur Haut), "flame", "ion".
## PANZERREGEL (Nutzer 05.10.: „der Schwachpunkt der Spinne ist, wenn man sie von OBEN erwischt. nicht am Bauch.“):
## Schussrichtung und Trefferpunkt im Wurzelraum. Kommt der Schuss steil von oben (lokal dir.y < -SPIDER_TOP_COS) und
## trifft er die obere Rumpfhälfte, zählt der Rückenfaktor; eine Explosion zählt, wenn sie über dem Rücken liegt und nach
## unten auf ihn drückt. Beine, Flammen und alles andere: ihr eigener Faktor bzw. der Panzerfaktor. Ionen lähmen Beine
## und Kapseln kurz (mit Panzerfaktor).
func damage(s, amount: float, point: Vector3, dir: Vector3, shooter, part := "body") -> void:
	var sp := s as Spider
	if sp == null or sp.state == State.DYING or sp.state == State.DEAD or not is_instance_valid(sp.node):
		return
	var node := sp.node
	var local_dir: Vector3 = node.global_basis.inverse() * dir
	var local_point := node.to_local(point)
	var half: Vector3 = SpiderModel.BODY_HALF
	var factor: float = Config.SPIDER_ARMOR_FACTOR
	var kind := "armour"
	# Die Explosion, mit der ein Schwarzes Loch zerfällt (black_holes._detonate -> combat._explode), trifft eine Spinne,
	# die eben noch im Sog hing: Sie zählt wie sein Kern – kaum Schaden und nie tödlich (Nutzerwunsch, siehe crush).
	if part == "blast" and Time.get_ticks_msec() - sp.pulled_ms < HOLE_BLAST_MS:
		part = "crush"
		amount = minf(amount, maxf(sp.health - Config.SPIDER_CRUSH_FLOOR, 0.0) / maxf(Config.SPIDER_CRUSH_FACTOR, 0.0001))
	match part:
		"leg":
			factor = Config.SPIDER_LEG_FACTOR
			kind = "leg"
		"flame":
			factor = FLAME_FACTOR
			kind = "flame"
		"ion":
			kind = "ion"
		"crush":
			factor = Config.SPIDER_CRUSH_FACTOR   # Kern eines Schwarzen Lochs: sie wird durchgeschüttelt, kaum verletzt
			kind = "crush"
		"blast":
			# Explosion: Hautpunkt über der Rückenebene, waagerecht über dem Rumpf, und die Richtung zeigt von oben herab
			var over := Vector2(local_point.x, local_point.z).length() <= BLAST_TOP_REACH * half.x
			if local_point.y > BLAST_TOP_Y and over and local_dir.y < -Config.SPIDER_TOP_COS:
				factor = Config.SPIDER_TOP_FACTOR
				kind = "top"
		_:
			if local_dir.y < -Config.SPIDER_TOP_COS and local_point.y > TOP_HIT_Y * half.y:
				factor = Config.SPIDER_TOP_FACTOR
				kind = "top"
	sp.health -= amount * factor
	_hit_feedback(sp, kind, point)
	if kind == "ion":
		sp.stun = maxf(sp.stun, Config.SPIDER_ION_STUN)
		for pod: Pod in sp.pods:
			_pod_charge_end(pod)
	var agent = _provoke(sp, shooter)
	if sp.health <= 0.0:
		_start_death(sp, agent)
		return
	_answer(sp, agent, shooter)


## REIZUNG durch einen Treffer – oder durch den Sog eines Schwarzen Lochs (gravity_pull): Ein Agent (auch über sein
## Gefolge) wird ihr Ziel und gemeldet; wer selbst geschossen hat (Passant, Gefolgsmann), bekommt die Antwort direkt.
## Gibt den verantwortlichen Agenten zurück (oder null).
func _provoke(sp: Spider, shooter):
	var now := Time.get_ticks_msec()
	var agent = _responsible(shooter)
	# Gleich neu denken – aber höchstens alle 0,1 s: Unter Dauerfeuer (Minigun, Lanze: ein Treffer je Bild) liefe sonst der
	# ganze Denktakt (Menge, bis zu 8 Sichtstrahlen) in jedem Bild
	if agent != null:
		sp.provoked[agent] = Config.SPIDER_PROVOKE_TIME
		sp.culprit = agent
		sp.think = minf(sp.think, 0.1)
		if _notoriety != null and now - sp.report_ms > REPORT_MS:
			sp.report_ms = now
			_notoriety.report(agent, EVENT_HIT, sp.node.global_position, false, false)   # laut: rundum, kein Sichtkegel
	# Wer selbst geschossen hat (Passant, Gefolgsmann), bekommt die Antwort direkt – außer denen, auf die sie nie schießt
	# (Polizei, Kirche, eigene Leute: die feuern durch sie hindurch auf Agenten; sonst liefe sie ins Gefecht und schösse nie)
	if shooter != null and is_instance_valid(shooter) and shooter is Node3D and not is_spider_node(shooter) \
			and not shooter.has_method("set_disguised") and shooter.get("weapon_name") != null \
			and not _never_shoot(sp, shooter):
		sp.provoked[shooter] = Config.SPIDER_PROVOKE_TIME
		sp.think = minf(sp.think, 0.1)
	return agent


## Getroffen (oder gezogen) im Streifengang: sofort ins Gefecht und dorthin, woher es kam – auch ohne Sicht.
func _answer(sp: Spider, agent, shooter) -> void:
	var attacker = agent if agent != null else (shooter if sp.provoked.has(shooter) else null)
	if attacker != null and sp.state == State.PATROL and not sp.asleep:
		sp.hunt = attacker
		sp.last_seen = _presence(attacker)
		sp.unseen = 0.0
		_enter_engage(sp)


## SOG eines Schwarzen Lochs (black_holes._pull_spiders, jeden Physikschritt; Nutzer 05.10.: „warum wird die Spinne nicht
## vom Graviton Gun angezogen?“): waagerechte Geschwindigkeit, Summe aller Löcher, schon auf ihr Gewicht gedämpft. _move
## mischt sie ein (eigenes Lenken anteilig weniger, PULL_FULL), _legs lässt die Füße rutschen und hastig nachsetzen.
## Gezogen werden reizt sie wie ein Treffer: Schuld ist der Schütze des nächsten Lochs.
func gravity_pull(s, velocity: Vector3) -> void:
	var sp := s as Spider
	if sp == null or sp.state == State.DYING or sp.state == State.DEAD or not is_instance_valid(sp.node):
		return
	sp.pull_vel = Vector3(velocity.x, 0.0, velocity.z)
	sp.pull_time = PULL_HOLD
	var now := Time.get_ticks_msec()
	sp.pulled_ms = now
	if now - sp.pull_ms < PULL_PROVOKE_MS:
		return
	sp.pull_ms = now
	var shooter = _hole_shooter(sp)
	if shooter != null:
		_answer(sp, _provoke(sp, shooter), shooter)


## KERN eines Schwarzen Lochs (black_holes._crush_spiders, alle 0,1 s, solange der Rumpf im Kern hängt). Nutzer 05.10.:
## „Spider sollen nicht im Schwarzen Loch sterben. Sie nimmt darin kaum Schaden.“ – Faktor SPIDER_CRUSH_FACTOR, und der
## Kern zieht sie nie unter SPIDER_CRUSH_FLOOR Lebenspunkte. Funken unter dem Bauch zeigen, dass sie drinhängt.
func crush(s, amount: float, point: Vector3, shooter) -> void:
	var sp := s as Spider
	if sp == null:
		return
	var room := maxf(sp.health - Config.SPIDER_CRUSH_FLOOR, 0.0)
	damage(s, minf(amount, room / maxf(Config.SPIDER_CRUSH_FACTOR, 0.0001)), point, Vector3.DOWN, shooter, "crush")


## Nächster Punkt der Rumpfhaut zu pos (Näherung: Strahl von der Mitte durch pos auf das Ellipsoid). Liegt pos im Rumpf,
## kommt pos selbst zurück. Für Explosions-, Flammen- und Ionenschleifen in combat.gd.
func nearest_point(s, pos: Vector3) -> Vector3:
	var sp := s as Spider
	if sp == null or not is_instance_valid(sp.node):
		return pos
	var local := sp.node.to_local(pos)
	var half: Vector3 = SpiderModel.BODY_HALF
	var k := Vector3(local.x / half.x, local.y / half.y, local.z / half.z).length()
	if k <= 1.0:
		return pos
	return sp.node.to_global(local / k)


## Halbe Kantenlängen für die Klammern im Kampfmodus (nur der Rumpf; x und z gleich, weil er giert).
func screen_half(_s) -> Vector3:
	var half: Vector3 = SpiderModel.BODY_HALF
	var flat := maxf(half.x, half.z) + 0.5
	return Vector3(flat, half.y + 0.5, flat)


## Gehört dieser Knoten zu einer Spinne (Wurzel oder irgendein Kind, auch ein Wrack unter dem Verwalter)?
func is_spider_node(n) -> bool:
	if n == null or not is_instance_valid(n) or not (n is Node):
		return false
	var current: Node = n
	while current != null:
		if current == self or _by_node.has(current):
			return true
		current = current.get_parent()
	return false


## spider_body.wake: wach bleiben und den Trupp jagen (Missionsablauf).
func wake_spider(s, seconds: float) -> void:
	var sp := s as Spider
	if sp == null or sp.state == State.DYING or sp.state == State.DEAD:
		return
	sp.wake_time = maxf(sp.wake_time, seconds)
	sp.hunt_time = maxf(sp.hunt_time, seconds)
	if sp.asleep:
		_wake(sp)
	sp.think = 0.0


## spider_body.raise_alarm: Missionsaktion ALARM – ab jetzt feindlich (auch eine bisher neutrale Spinne) und ALARM_WAKE
## Sekunden lang den Trupp jagen, gleich wie weit er weg ist (_think: Jagd ohne Sicht).
## Missionsaktion REMOVE (mission_runner, Sitzung „Cutscene und Event-System“ 2026-10-05): Die Spinne verschwindet
## ohne Wrack, Explosion und Meldung – Gefecht, Stich und Ladekugeln enden, sie fällt aus allen Listen (Treffer, Minikarte,
## Kampfmodus, Lebensbalken), der Knoten geht mit queue_free. Für die Mission gilt sie danach als nicht mehr lebend.
func despawn(s) -> void:
	var sp := s as Spider
	if sp == null or not spiders.has(sp):
		return
	_end_combat(sp)
	var node := sp.node
	_forget(sp)
	if is_instance_valid(node):
		node.queue_free()


func alarm_spider(s) -> void:
	var sp := s as Spider
	if sp == null or sp.state == State.DYING or sp.state == State.DEAD:
		return
	sp.alarm_raised = true
	sp.wake_time = maxf(sp.wake_time, ALARM_WAKE)
	sp.hunt_time = maxf(sp.hunt_time, ALARM_WAKE)
	if sp.asleep:
		_wake(sp)
	sp.think = 0.0


## Missionsablauf (_prepare): das Modell einmal hinter dem Ladeschirm bauen und wegwerfen. Der erste Bau füllt den
## Mesh-Cache von spider_model.gd (generate_lods je Teil, ~0,2 s) – sonst ruckelte das Spiel, wenn eine Spinne erst per
## Regel mitten im Gefecht erscheint. Die Wurzel hängt nirgends im Baum, free() ist hier sicher.
func prewarm() -> void:
	if _mats == null:
		return
	var model: Dictionary = SpiderModel.build(_mats)
	var root = model.get("root")
	if root is Node:
		(root as Node).free()


## Bauchpunkt (spider_body.presence_point): Mitte der Rumpfunterseite, in der Schräglage mitgedreht.
func belly_point(s) -> Vector3:
	var sp := s as Spider
	if sp == null or not is_instance_valid(sp.node):
		return Vector3.ZERO
	return sp.node.global_transform * Vector3(0.0, -SpiderModel.BODY_HALF.y, 0.0)


# ==============================================================================
#  ABLAUF
# ==============================================================================

func _process(delta: float) -> void:
	_camera_zoom(delta)   # auch ohne Spinne: die Zoomgrenze schrumpft dann weich zurück
	if spiders.is_empty() or _squad == null:
		return
	_hook_bridges()
	var space := _space()
	for s in spiders.duplicate():
		_update(s, delta, space)


## SPINNEN-ZOOM (Nutzer: „die Kamera muss weiter rauszoomen können, wenn die Spinne über den Dächern ist“): Für jede wache,
## lebende Spinne bis ZOOM_REACH um den Kamerapivot so viel Zoomreichweite, dass ihr Rumpf (+ ZOOM_HEADROOM) noch unter
## den oberen Bildrand passt. Steigt der Bedarf, gilt er sofort; fällt er, schrumpft die Grenze um höchstens ZOOM_EASE m/s
## (camera_rig klemmt den Zoom daran – er fährt weich zurück, statt zu springen).
func _camera_zoom(delta: float) -> void:
	if _camera_rig == null or not is_instance_valid(_camera_rig) or not ("extra_zoom" in _camera_rig):
		return
	var cam: Vector3 = _camera_rig.global_position
	var ground := 0.0
	if "ground_y" in _camera_rig:
		ground = float(_camera_rig.ground_y)
	var need := 0.0
	for s in spiders:
		if s.asleep or s.state == State.DYING or s.state == State.DEAD or not is_instance_valid(s.node):
			continue
		if _flat(s.pos, cam) > ZOOM_REACH:
			continue
		need = maxf(need, (s.pos.y - ground + ZOOM_HEADROOM) / ZOOM_SLOPE - Config.ZOOM_MAX)
	var extra := clampf(need, 0.0, ZOOM_EXTRA_MAX)
	var current := float(_camera_rig.extra_zoom)
	if extra >= current:
		if extra != current:
			_camera_rig.extra_zoom = extra
	else:
		_camera_rig.extra_zoom = maxf(extra, current - ZOOM_EASE * delta)


func _update(s: Spider, delta: float, space: PhysicsDirectSpaceState3D) -> void:
	if not is_instance_valid(s.node):
		_end_combat(s)
		_forget(s)
		return
	if not s.settled and not _settle(s):
		return
	if s.state == State.DYING:
		_dying(s, delta, space)
		return
	_rest(s, delta)
	if s.asleep or space == null:
		return
	_count_down(s.provoked, delta)
	s.wake_time = maxf(s.wake_time - delta, 0.0)
	s.hunt_time = maxf(s.hunt_time - delta, 0.0)
	s.alarm_cd -= delta
	if s.pull_time > 0.0:
		s.pull_time -= delta
		if s.pull_time <= 0.0:
			s.pull_vel = Vector3.ZERO   # kein Nachschub mehr aus black_holes: das Loch ist weg oder sie ist draußen
	if s.stun > 0.0:
		s.stun -= delta
		_stun_fx(s, delta)
	_think(s, delta, space)
	_top_guard(s)
	_melee(s, delta, space)
	_steer(s, delta, space)
	_altitude(s, delta, space)
	_move(s, delta, space)
	_watch(s, delta)
	_legs(s, delta, space)
	_pods(s, delta)
	_sound(s, delta)
	_glow(s, delta)


## Ruhezone wie bei den Drohnen, nur WAKE_EXTRA weiter: Die Beine ragen ins Bild, bevor der Rumpf drin ist.
func _rest(s: Spider, delta: float) -> void:
	s.rest -= delta
	if s.rest > 0.0:
		return
	s.rest = REST_TICK
	var margin := _wake_margin(s.pos)
	if s.asleep:
		if margin < 0.0 or s.wake_time > 0.0:
			_wake(s)
	elif margin > Config.ACTIVE_HYSTERESIS and s.wake_time <= 0.0:
		_sleep(s)


## Abstand zum nächsten Wach-Radius (negativ = wach).
func _wake_margin(pos: Vector3) -> float:
	var margin := INF
	if _camera_rig != null:
		var radius: float = Config.ACTIVE_RADIUS_CAMERA_BASE + Config.ACTIVE_RADIUS_PER_ZOOM * float(_camera_rig.distance) \
			+ WAKE_EXTRA
		var cam: Vector3 = _camera_rig.position
		margin = Vector2(pos.x - cam.x, pos.z - cam.z).length() - radius
	# Multiplayer Stufe 0 (2026-11-17): Zusatzsichten mit derselben Formel (ungedeckelt + WAKE_EXTRA); Agenten aller Trupps.
	# _camera_zoom (Spinnen-Zoom der eigenen Kamera) bleibt lokal.
	if Views.extra_count() > 0:
		margin = minf(margin, Views.extra_pivot_margin(pos, Config.ACTIVE_RADIUS_CAMERA_BASE, Config.ACTIVE_RADIUS_PER_ZOOM,
			WAKE_EXTRA, false))
	for agent in Squads.all_agents():
		if agent.is_alive():
			var at: Vector3 = agent.global_position
			margin = minf(margin, Vector2(pos.x - at.x, pos.z - at.z).length()
				- (Config.ACTIVE_RADIUS_AGENT + WAKE_EXTRA))
	return margin


func _sleep(s: Spider) -> void:
	s.asleep = true
	s.node.visible = false
	if s.motor != null and is_instance_valid(s.motor):
		s.motor.stream_paused = true
	if s.state == State.ENGAGE:
		_leave_engage(s)
	else:
		_end_combat(s)
	s.vel = Vector3.ZERO
	s.vy = 0.0
	s.speed_goal = 0.0


func _wake(s: Spider) -> void:
	s.asleep = false
	s.node.visible = true
	s.think = 0.0
	s.steer_tick = 0.0
	s.alt_tick = 0.0
	_pose_legs(s)


# ==============================================================================
#  ZIELWAHL
# ==============================================================================

## Denktakt: Wer ist feindlich, wer ist zu sehen? Die besten vier sichtbaren (nach Rang) gehen an die Kapseln.
## Höchstens MAX_SIGHT_RAYS Sichtstrahlen – geprüft wird in Rangfolge, bis vier gefunden sind.
func _think(s: Spider, delta: float, space: PhysicsDirectSpaceState3D) -> void:
	# Ohne Sicht im Gefecht: in echter Zeit zählen, nicht je Denktakt – ein Treffer erzwingt einen Denktakt (damage), und
	# unter Dauerfeuer eines verborgenen Schützen wäre LOSE_TIME sonst nach einer halben Sekunde um
	if s.state == State.ENGAGE and s.primary == null:
		s.unseen += delta
	s.think -= delta
	if s.think > 0.0:
		return
	s.think = THINK_INTERVAL
	var eye := belly_point(s)
	var cands: Array = []
	var squad_hostile := false
	for agent in Squads.all_agents():   # Multiplayer Stufe 0 (2026-11-17): alle Trupps
		if not _target_ok(agent):
			continue
		var d := eye.distance_to(_presence(agent))
		if d > Config.SPIDER_SIGHT or not _agent_hostile(s, agent, d):
			continue
		squad_hostile = true
		var score := d * AGENT_WEIGHT * (PROVOKED_WEIGHT if s.provoked.has(agent) else 1.0)
		cands.append([score, agent])
	for key in s.provoked.keys():
		if key.has_method("set_disguised") or not _target_ok(key) or _never_shoot(s, key):
			continue   # Agenten sind oben schon dabei
		var d2 := eye.distance_to(_presence(key))
		if d2 <= Config.SPIDER_SIGHT:
			cands.append([d2 * PROVOKED_WEIGHT, key])
	if s.team != "neutral" and _crowd != null:
		var enemies: Array = Config.FACTION_ENEMIES.get("militia", [])
		for person in _crowd.awake:
			if s.provoked.has(person) or person.is_dead:
				continue
			if person.persuaded_by != null:
				if not squad_hostile:
					continue   # Gefolge nur, wenn sie den Trupp ohnehin bekämpft
			elif s.team != "":
				continue       # Mission: keine Stadtfehden
			elif person.weapon_name == "" or person.has_meta("mission_team") \
					or not enemies.has(Config.FACTION_OF_ROLE.get(person.role, "")):
				continue
			if not _target_ok(person):
				continue
			var d3 := eye.distance_to(_presence(person))
			if d3 <= Config.SPIDER_SIGHT:
				cands.append([d3, person])
	cands.sort_custom(func(a, b) -> bool: return float(a[0]) < float(b[0]))
	var seen: Array = []
	var rays := 0
	for c in cands:
		if seen.size() >= POD_COUNT or rays >= MAX_SIGHT_RAYS:
			break
		rays += 1
		if _sees(s, space, eye, c[1]):
			seen.append(c[1])

	if not seen.is_empty():
		if s.state != State.ENGAGE:
			_enter_engage(s)
		s.targets.clear()
		s.targets.append_array(seen)
		s.primary = seen[0]
		s.hunt = s.primary
		s.last_seen = _presence(s.primary)
		s.unseen = 0.0
		_assign_pods(s)
		return
	s.targets.clear()
	s.primary = null
	for pod: Pod in s.pods:
		if not pod.forced:
			pod.target = null
	# Missionsalarm (ALARM, wake): Sie kennt den Platz des nächsten Agenten auch ohne Sicht und geht auf ihn zu – wie die
	# Fußtruppen über mission_runner._hunt. Die Jagd endet mit hunt_time (danach LOSE_TIME wie sonst).
	if s.hunt_time > 0.0:
		var near = _nearest_agent(s)
		if near != null:
			if s.state != State.ENGAGE:
				_enter_engage(s)
			s.hunt = near
			s.last_seen = _presence(near)
			s.unseen = 0.0
			s.wake_time = maxf(s.wake_time, s.hunt_time)
			return
	if s.state != State.ENGAGE:
		return
	if s.unseen >= LOSE_TIME:
		_leave_engage(s)


## Nächster lebender Agent (waagerecht) – für die Jagd nach einem Missionsalarm. Ohne die, die eine Missionsspinne für
## einen der Ihren hält (_fooled) – wie die Fußwachen (mission_runner._nearest_agent).
func _nearest_agent(s: Spider):
	var best = null
	var best_d := INF
	for agent in Squads.all_agents():   # Multiplayer Stufe 0 (2026-11-17): alle Trupps
		if not _target_ok(agent):
			continue
		if s.team != "" and _fooled(s, agent):
			continue
		var d := _flat(s.pos, agent.global_position)
		if d < best_d:
			best_d = d
			best = agent
	return best


## Ist dieser Agent ein Ziel? Wer auf sie geschossen hat, immer. Mission „hostile“: im Alarmradius (einmal im Gefecht
## bis Sichtweite) oder nach Alarm. „neutral“: nur wer schießt. Freies Spiel: die Regeln der Miliz zu Fuß
## (npc_combat._attitude, Standardzweig): Fahndungsstufe 3 immer, Stufe 2 in der Nähe, getarnt erst ab Stufe 3.
func _agent_hostile(s: Spider, agent, dist: float) -> bool:
	if s.provoked.has(agent):
		return true
	# Missionsalarm macht auch eine neutrale Spinne feindlich (mission_runner._alarm: „Wer genannt ist, ist ab jetzt
	# feindlich – auch eine bisher neutrale Figur“)
	# TARNUNG (Nutzer 2026-10-06): Eine Missionsspinne gehört zur Miliz – einen als Soldaten getarnten Agenten hält sie
	# für einen der Ihren, auch unter Alarm (wie die Fußwachen). Wer sie beschossen hat, steht oben schon fest.
	if s.team != "" and _fooled(s, agent):
		return false
	if s.team != "" and (s.alarm_raised or s.hunt_time > 0.0):
		return true
	if s.team == "neutral":
		return false
	if s.team != "":
		if s.alert <= 0.0:
			return false
		var reach := s.alert
		if agent == s.hunt or s.targets.has(agent):
			reach = maxf(reach, Config.SPIDER_SIGHT)
		return dist <= reach
	if s.hunt_time > 0.0:
		return true
	var stage: int = _notoriety.stage(agent) if _notoriety != null else 0
	if float(agent.disguise_time) > 0.0 and stage < 3:
		return false
	return stage >= 3 or (stage >= 2 and dist <= FREE_NEAR)


## Hält die Spinne diesen Agenten für einen der Ihren? Tarnung als Miliz (NpcCombat.fooled_by) bis HÖCHSTE FAHNDUNG;
## wer sie beschossen hat (provoked), wird durchschaut.
func _fooled(s: Spider, agent) -> bool:
	if s.provoked.has(agent):
		return false
	return NpcCombat.fooled_by(s.node, agent) and (_notoriety == null or _notoriety.stage(agent) < 3)


## Auf wen schießt die Spinne nie – auch nicht, wenn er sie beschossen hat? Polizei, Kirche, Zivilisten und die eigenen
## Leute (Miliz bzw. dieselbe Missionsseite). Agenten und Gefolgsleute sind immer erlaubt.
func _never_shoot(s: Spider, person) -> bool:
	if person.has_method("set_disguised") or person.get("persuaded_by") != null:
		return false
	if NpcCombat._same_faction(person, s.node):
		return true
	var role = person.get("role")
	var faction: String = Config.FACTION_OF_ROLE.get(String(role) if role != null else "", "")
	return faction == "" or faction == "police" or faction == "church"


## Sieht die Spinne dieses Ziel? Innenraum-Regel wie bei den Drohnen (wer im Haus steht, ist verborgen – außer oben am
## Fenster oder auf dem Dach), dann ein Strahl gegen die Gebäude. Er beginnt am Bauch, etwas zum Ziel hin versetzt: Sie
## beugt sich über die Dachkante, statt durch ihr eigenes Dach zu schauen.
func _sees(_s: Spider, space: PhysicsDirectSpaceState3D, eye: Vector3, target) -> bool:
	if _interiors != null and not _riding(target) and not _high_outside(target) \
			and not _interiors.visible_inside(target, null, 9999.0):
		return false
	var to: Vector3
	if _riding(target):
		to = _presence(target) + Vector3.UP * RIDER_AIM_LIFT
	else:
		var tp: Vector3 = target.global_position
		to = tp + Vector3.UP * float(target.body_height) * 0.6
	var lean := Vector3(to.x - eye.x, 0.0, to.z - eye.z)
	var from := eye
	if lean.length() > EYE_LEAN + 1.0:
		from += lean.normalized() * EYE_LEAN
	return _ray(space, from, to, _sight_mask(), false).is_empty()


func _enter_engage(s: Spider) -> void:
	s.state = State.ENGAGE
	s.steer_tick = 0.0
	s.alt_tick = 0.0
	for k in s.pods.size():
		var pod: Pod = s.pods[k]
		pod.draw = DRAW_TIME + 0.1 * float(k)
		pod.burst = 0.0
		pod.pause = _rng.randf_range(0.0, 0.6)   # versetzter Takt: vier Kapseln, vier Rhythmen


func _leave_engage(s: Spider) -> void:
	s.state = State.PATROL
	s.hunt = null
	s.unseen = 0.0
	s.steer_tick = 0.0
	s.alt_tick = 0.0
	s.arrived = false
	s.goal_time = 0.0
	_end_combat(s)


func _end_combat(s: Spider) -> void:
	_strike_abort(s)   # Ende des Gefechts, Ruhe, Tod: ein laufender Stich bricht ab, das Bein tritt neu auf
	s.melee_mark = null
	s.targets.clear()
	s.primary = null
	s.top_threat = null
	for pod: Pod in s.pods:
		pod.target = null
		pod.forced = false
		_pod_charge_end(pod)


## Kapseln verteilen: Jedes Ziel bekommt erst eine Kapsel (gierig nach Richtung – die linke vordere nimmt, was links vorn
## steht), übrige Kapseln teilen sich das am besten liegende Ziel. Wer schon auf ein Ziel zielt, behält es bevorzugt –
## sonst risse jeder Denktakt laufende Ladungen ab.
func _assign_pods(s: Spider) -> void:
	var n := mini(s.targets.size(), POD_COUNT)
	var count := s.pods.size()
	if n == 0 or count == 0:
		return
	var center := s.pos
	var xform := s.node.global_transform
	var outs: Array[Vector3] = []
	for pod: Pod in s.pods:
		var m: Vector3 = xform * pod.mount
		var o := Vector3(m.x - center.x, 0.0, m.z - center.z)
		outs.append(o.normalized() if o.length_squared() > 0.0001 else Vector3.ZERO)
	var dirs: Array[Vector3] = []
	for j in n:
		var at := _presence(s.targets[j])
		var d := Vector3(at.x - center.x, 0.0, at.z - center.z)
		dirs.append(d.normalized() if d.length_squared() > 0.0001 else Vector3.ZERO)
	var chosen: Array[int] = []
	chosen.resize(count)
	chosen.fill(-1)
	var covered: Array[bool] = []
	covered.resize(n)
	covered.fill(false)
	# Rückenwache hat Vorrang: diese Kapseln bleiben, wo sie sind
	for k in count:
		var held: Pod = s.pods[k]
		if held.forced and s.top_threat != null:
			chosen[k] = -2
	for _round in mini(n, count):
		var best := -INF
		var bk := -1
		var bj := -1
		for k in count:
			if chosen[k] != -1:
				continue
			var pod_k: Pod = s.pods[k]
			for j in n:
				if covered[j]:
					continue
				var score := outs[k].dot(dirs[j]) + (0.5 if pod_k.target == s.targets[j] else 0.0)
				if score > best:
					best = score
					bk = k
					bj = j
		if bk < 0:
			break
		chosen[bk] = bj
		covered[bj] = true
	for k in count:
		if chosen[k] != -1:
			continue
		var best2 := -INF
		var pod_k2: Pod = s.pods[k]
		for j in n:
			var score2 := outs[k].dot(dirs[j]) + (0.5 if pod_k2.target == s.targets[j] else 0.0)
			if score2 > best2:
				best2 = score2
				chosen[k] = j
	for k in count:
		if chosen[k] >= 0:
			_set_pod_target(s.pods[k], s.targets[chosen[k]])


func _set_pod_target(pod: Pod, target) -> void:
	pod.forced = false
	if pod.target == target:
		return
	if pod.target == null:
		pod.draw = maxf(pod.draw, DRAW_TIME)
	else:
		pod.draw = maxf(pod.draw, RETARGET_TIME)
	_pod_charge_end(pod)
	pod.burst = 0.0
	pod.target = target


## RÜCKENWACHE (jedes Bild, nur im Gefecht; Nutzer 05.10.: Schwachstelle oben): Steht ein Feind höher als ihr Rücken
## (Dach, Obergeschoss am Fenster) und waagerecht in Schussweite, ist er die Gefahr – von dort trifft er die glühenden
## Rückenschlitze. Sie geht auf ihn zu (auf sein Haus – die Fassade klettert sie wie sonst hinauf, _move), hebt in
## TOP_NEAR ihre Sollhöhe auf seine Höhe (_sample_altitude) und richtet die zwei nächsten Kapseln auf ihn. Wer direkt
## unter ihr steht, ist keine besondere Gefahr mehr. Einmal erkannt, bleibt er es, bis er TOP_HOLD tiefer steht.
func _top_guard(s: Spider) -> void:
	var threat = null
	if s.state == State.ENGAGE and s.stun <= 0.0:
		var back: float = s.pos.y + SpiderModel.BODY_HALF.y + TOP_MARGIN
		var best: float = Config.SPIDER_RANGE
		for agent in Squads.all_agents():   # Multiplayer Stufe 0 (2026-11-17): alle Trupps
			if not _target_ok(agent) or _riding(agent):
				continue
			var pa: Vector3 = agent.global_position
			var da := Vector2(pa.x - s.pos.x, pa.z - s.pos.z).length()
			if da < best and _above_back(s, agent, back) and _agent_hostile(s, agent, s.pos.distance_to(pa)):
				best = da
				threat = agent
		for key in s.provoked.keys():
			if key.has_method("set_disguised") or not _target_ok(key) or _riding(key) or _never_shoot(s, key):
				continue   # Agenten sind oben schon dabei
			var pk: Vector3 = key.global_position
			var dk := Vector2(pk.x - s.pos.x, pk.z - s.pos.z).length()
			if dk < best and _above_back(s, key, back):
				best = dk
				threat = key
		for t in s.targets:
			if not _target_ok(t) or _riding(t):
				continue
			var pt: Vector3 = t.global_position
			var dt := Vector2(pt.x - s.pos.x, pt.z - s.pos.z).length()
			if dt < best and _above_back(s, t, back):
				best = dt
				threat = t
	var had = s.top_threat
	s.top_threat = threat
	if threat != had:
		s.steer_tick = 0.0   # gleich neu lenken: zu ihm hin bzw. zurück auf den Abstandsring
		s.alt_tick = 0.0
		if had != null:
			for pod: Pod in s.pods:
				if pod.forced:
					pod.forced = false
					pod.target = null
			if threat == null:
				_assign_pods(s)
	if threat == null or not (s.targets.has(threat) or s.provoked.has(threat)):
		return
	# die zwei Kapseln, die ihm am nächsten sitzen
	var at: Vector3 = threat.global_position
	var xform := s.node.global_transform
	var order: Array = []
	for pod: Pod in s.pods:
		order.append([(xform * pod.mount).distance_to(at), pod])
	order.sort_custom(func(a, b) -> bool: return float(a[0]) < float(b[0]))
	for k in mini(2, order.size()):
		var pod: Pod = order[k][1]
		if pod.target != threat:
			_set_pod_target(pod, threat)
			pod.draw = minf(pod.draw, 0.15)
		pod.forced = true


## Stehen seine Augen höher als ihr Rücken (+ TOP_MARGIN)? Wer schon die Gefahr ist, bleibt es bis TOP_HOLD darunter –
## sonst sähe sie ihn nicht mehr als Gefahr, sobald sie oben ist, und kehrte auf die Straße zurück (Pendeln).
## Wer auf einer BRÜCKE steht, ist keine Rückenwache: Hinauf kommt sie dort nie (Kopf BRÜCKEN) – sie bliebe unter dem Deck
## stehen, das ihr die Sicht nimmt. Der gewohnte Abstandsring stellt sie auf die Straße daneben, von dort trifft sie ihn.
func _above_back(s: Spider, person, back: float) -> bool:
	var eye: float = float(person.global_position.y) + TOP_EYE
	var hold := 0.0
	if person == s.top_threat:
		hold = TOP_HOLD
		# Im AUFSTIEG über einen Dachaufbau hinweg (clamber_bump) steht sie zeitweise höher als seine Ebene: um diese
		# Überhöhung länger halten – sonst verlöre sie ihn mitten im Abrollen und kehrte auf die Straße zurück
		var lvl := _top_level(s)
		if s.clamber and s.clamber_up and lvl > -INF:
			hold += maxf(s.pos.y - lvl, 0.0)
	return eye > back - hold and not _on_bridge(person.global_position)


## Sollhöhe auf der Höhe der Rückenwache: Rumpf über seinen Füßen (mindestens so hoch, dass die Rumpfkugel über seinem
## Dach frei ist). -INF ohne Gefahr.
func _top_level(s: Spider) -> float:
	if s.top_threat == null or not _target_ok(s.top_threat):
		return -INF
	var y: float = float(s.top_threat.global_position.y)
	return y + maxf(SpiderModel.BODY_HALF.y + 1.0, _sphere.radius + 0.1)


## Steht er unter einem Dach (im Haus, Obergeschoss)? Dann liegt die Oberkante über ihm deutlich über seinen Füßen.
func _roofed(space: PhysicsDirectSpaceState3D, at: Vector3) -> bool:
	var from_y := maxf(at.y + PROBE_UP, Terrain.height_at(at.x, at.z) + PROBE_TOP)
	return _top_at(space, at.x, at.z, from_y) > at.y + 1.0


# ==============================================================================
#  LENKUNG UND HÖHE
# ==============================================================================

## Lenktakt (0,5 s): Ziel und Tempo nach Zustand, dann der Kurs mit der niedrigsten Dachkante.
func _steer(s: Spider, delta: float, space: PhysicsDirectSpaceState3D) -> void:
	s.wait = maxf(s.wait - delta, 0.0)
	# An der Wand (Aufstieg/Abstieg mit 2,5 bzw. 2 m/s) zählt GOAL_TIMEOUT nicht: Ein 72-m-Turm dauert ~31 s, sonst sprang
	# der Wegpunkt mitten in der Wand weiter, und _up_abandoned machte daraus einen Abstieg – genau das „will aufs Dach,
	# kurz davor kippt sie wieder runter“ (Nutzer). Echtes Feststecken an der Wand fängt der Wachhund
	if s.state == State.PATROL and s.speed_goal > 0.0 and not s.clamber:
		s.goal_time += delta
	s.steer_tick -= delta
	if s.steer_tick > 0.0:
		return
	s.steer_tick = STEER_TICK
	var goal := Vector3.ZERO
	var speed := 0.0
	var direct := false
	var close = _melee_approach(s)   # Nahkampf: ein Ziel auf ihrer Ebene in SPIDER_MELEE_APPROACH (oder null)
	if s.state == State.ENGAGE and s.top_threat != null and _target_ok(s.top_threat):
		# Rückenwache: geradewegs zu ihm (auf sein Haus, die Fassade hinauf), bis TOP_STOP neben ihm
		s.melee_mark = null   # die Rückenwache geht vor – und sie darf dafür die Wand hinauf (_move: kein Nahkampf-Anlauf)
		var at: Vector3 = s.top_threat.global_position
		# Stehen bleiben erst auf SEINER Ebene (unter ihrer Mitte liegt sein Dach, höchstens TOP_FLOOR tiefer) – oder wenn
		# er IM Haus steht (Obergeschoss, über ihm noch das Dach): dorthin kommt sie ohnehin nicht. Sonst stand er an der
		# Dachkante, und sie schwebte 45 s 2,4 m neben dem Dach, die Beine in der Luft (Nachstellung 06.10.)
		if _flat(s.pos, at) <= TOP_STOP and (s.under_top >= at.y - TOP_FLOOR or _roofed(space, at)):
			s.speed_goal = 0.0
			return
		goal = at
		speed = Config.SPIDER_ENGAGE_SPEED
		direct = s.wd_lock <= 0.0   # Wachhund: um die Häuser herum statt geradewegs die Fassade hinauf
	elif close != null:
		# NAHKAMPF: statt den Abstandsring zu halten, geradewegs auf ihn – sie will ihn unter sich (MELEE_CLOSE). Kurzer
		# Lenktakt und Anlauf nach Bremsweg: Mit 5 m/s und ACCEL 3 m/s² bräuchte sie 4 m zum Anhalten und stünde hinter ihm
		s.steer_tick = MELEE_STEER
		var cp: Vector3 = close.global_position
		var gap := _flat(s.pos, cp) - MELEE_CLOSE
		# Stößt der Rumpf an (er steht in einer Hausecke, einer Türnische) und reicht der Stich schon: stehen bleiben.
		# Sonst drückte sie weiter, kletterte die Ecke hoch (WANDLAUFEN), verlöre ihn über MELEE_LEVEL, wiche zum
		# Abstandsring zurück, sänke und liefe wieder an – ein Pumpen im Sekundentakt
		if gap <= 0.0 or (s.blocked_time > 0.0 and _flat(s.pos, cp) <= Config.SPIDER_MELEE_REACH - 0.5):
			s.speed_goal = 0.0
			return
		goal = cp
		speed = minf(Config.SPIDER_ENGAGE_SPEED, sqrt(2.0 * ACCEL * MELEE_BRAKE * gap))
		direct = true
	elif s.state == State.ENGAGE:
		var ring := _engage_goal(s, space)
		if ring.is_empty():
			s.speed_goal = 0.0
			return
		goal = ring["point"]
		speed = Config.SPIDER_ENGAGE_SPEED
	else:
		_patrol_goal(s)
		if not s.has_goal or s.wait > 0.0:
			s.speed_goal = 0.0
			return
		goal = s.goal
		speed = Config.SPIDER_SPEED
		# Wegpunkt auf einem Dach: hin und hoch (nicht, solange der Wachhund sie auf der Straße hält)
		direct = goal.y > Terrain.ground_at(goal.x, goal.z) + ROOF_GOAL and s.wd_lock <= 0.0
	goal = _clamp_area(goal)
	var to_goal := Vector3(goal.x - s.pos.x, 0.0, goal.z - s.pos.z)
	var dist := to_goal.length()
	if dist < 1.0:
		s.speed_goal = 0.0
		return
	var gdir := to_goal / dist
	if direct or dist < STEER_NEAR:
		s.heading = gdir
		s.bridge_walled = false
	else:
		s.heading = _best_heading(s, space, gdir)
		# BRÜCKEN (Kopf): Liegt das Streifziel hinter einer Brücke, unter die sie nicht passt, und führt kein Kurs vorbei –
		# umkehren: Wegpunkt überspringen bzw. ein neues Streifziel (_patrol_goal: GOAL_TIMEOUT), statt am Beinkreis zu warten
		if s.bridge_walled and s.state == State.PATROL:
			s.goal_time = GOAL_TIMEOUT + 1.0
			s.steer_tick = 0.0
	s.speed_goal = speed
	s.steer_goal = goal


## Gefechtsziel: ein Punkt auf dem Abstandsring (SPIDER_STANDOFF) um das Hauptziel, über der STRASSE – dort ist sie im
## Bild. Steht ein Feind höher als ihr Rücken, lenkt statt dessen die Rückenwache (_top_guard, _steer): Sie steigt zu ihm
## hinauf, statt ihm von unten den Rücken zu zeigen. Leer = stehen bleiben (Abstand passt, und unter ihr liegt kein Dach).
func _engage_goal(s: Spider, space: PhysicsDirectSpaceState3D) -> Dictionary:
	var p := s.last_seen
	var away := Vector3(s.pos.x - p.x, 0.0, s.pos.z - p.z)
	var flat := away.length()
	var lifted := s.alt_need > s.alt_pref + 0.5   # ein Dach hebt sie über die Gefechtshöhe
	if absf(flat - Config.SPIDER_STANDOFF) <= STANDOFF_SLACK and not lifted:
		return {}
	var base := atan2(away.x, away.z) if flat > 0.5 else s.yaw
	var from_y := maxf(s.pos.y + PROBE_UP, Terrain.height_at(s.pos.x, s.pos.z) + PROBE_TOP)
	var best := p + Vector3(sin(base), 0.0, cos(base)) * Config.SPIDER_STANDOFF
	var best_score := INF
	var spans := _bridges_around(p, Config.SPIDER_STANDOFF + BRIDGE_FOOT)   # BRÜCKEN: nie unter eine, die sie sperrt
	for k in RING_STEPS:
		var off := wrapf(float(k) * TAU / float(RING_STEPS), -PI, PI)
		var th := base + off
		var q := _clamp_area(p + Vector3(sin(th), 0.0, cos(th)) * Config.SPIDER_STANDOFF)
		var top_q := _top_at(space, q.x, q.z, from_y)
		var height := top_q - Terrain.ground_at(q.x, q.z)
		var score := maxf(height, 0.0) + RING_WEIGHT * absf(rad_to_deg(off))
		if not spans.is_empty() and _bridge_barrier(null, q, top_q, spans):
			score += BRIDGE_BARRIER
		if score < best_score:
			best_score = score
			best = q
	return {"point": best}


## Streifengang: Route, Umherstreifen oder Wache. Setzt s.goal / s.has_goal und die Wartezeiten.
## Sicherheitsnetz: Ein Wegpunkt, der nach GOAL_TIMEOUT Sekunden Laufen nicht erreicht ist (Spielfeldrand, Ecke, in der
## sie sich verkeilt), wird übersprungen – sonst stünde sie dort für immer.
func _patrol_goal(s: Spider) -> void:
	var stale := s.goal_time > GOAL_TIMEOUT
	if not s.patrol.is_empty():
		if s.route_done:
			s.has_goal = false
			return
		s.wp = clampi(s.wp, 0, s.patrol.size() - 1)
		s.goal = s.patrol[s.wp]
		s.has_goal = true
		# Ankunft am ERREICHBAREN Punkt messen (_steer läuft auf _clamp_area(goal) zu und bleibt dort stehen – ein Wegpunkt
		# auf dem äußersten Gehweg läge sonst ewig 5 m entfernt, und GOAL_TIMEOUT zählt im Stehen nicht). Mitten im
		# AUFSTIEG ist sie noch nicht oben, auch wenn der Wegpunkt waagerecht nah hinter der Kante liegt
		if (_flat(s.pos, _clamp_area(s.goal)) > ARRIVE or (s.clamber and s.clamber_up)) and not stale:
			s.arrived = false
			return
		if not s.arrived and not stale:
			s.arrived = true
			s.wait = s.waits[s.wp] if s.wp < s.waits.size() else 0.0
		if s.wait > 0.0:
			return
		s.arrived = false
		s.goal_time = 0.0
		_next_waypoint(s)
		if s.route_done:
			s.has_goal = false
		else:
			s.goal = s.patrol[s.wp]
		return
	if s.home_radius > 0.0:
		if not s.has_goal or stale:
			_pick_wander(s)
			return
		if _flat(s.pos, s.goal) > ARRIVE:
			s.arrived = false
			return
		if not s.arrived:
			s.arrived = true
			s.wait = _rng.randf_range(WANDER_WAIT.x, WANDER_WAIT.y)
			return
		if s.wait <= 0.0:
			s.arrived = false
			_pick_wander(s)
		return
	# Wache: zurück an den Posten (nach einem Gefecht), dann still stehen
	s.goal = s.home
	s.has_goal = _flat(s.pos, _clamp_area(s.home)) > ARRIVE


func _next_waypoint(s: Spider) -> void:
	var n := s.patrol.size()
	if n <= 1:
		s.route_done = true   # ein einziger Punkt: dort bleiben
		return
	match s.mode:
		"pingpong":
			var nxt := s.wp + s.wp_dir
			if nxt < 0 or nxt >= n:
				s.wp_dir = -s.wp_dir
				nxt = s.wp + s.wp_dir
			s.wp = clampi(nxt, 0, n - 1)
		"once":
			if s.wp + 1 >= n:
				s.route_done = true
			else:
				s.wp += 1
		_:
			s.wp = (s.wp + 1) % n


## BRÜCKEN (Kopf): Ein Streifziel in einer Brückensperre (dort passt sie nicht hin) wird höchstens dreimal neu gewürfelt.
func _pick_wander(s: Spider) -> void:
	var spans := _bridges_around(s.home, s.home_radius + BRIDGE_FOOT)
	var goal := s.home
	for _attempt in 4:
		var angle := _rng.randf() * TAU
		var radius := sqrt(_rng.randf()) * s.home_radius
		goal = _clamp_area(s.home + Vector3(cos(angle), 0.0, sin(angle)) * radius)
		goal.y = Terrain.ground_at(goal.x, goal.z)
		if spans.is_empty() or not _bridge_barrier(null, goal, goal.y, spans):
			break
	s.goal = goal
	s.has_goal = true
	s.arrived = false
	s.goal_time = 0.0


## Kurs mit der niedrigsten Dachkante: fünf Richtungen um die Zielrichtung, je drei Proben (8/16/24 m), Umweg kostet
## DEVIATION_WEIGHT Meter je Grad. So läuft sie die Straßenschlucht entlang, statt über jeden Turm zu klettern.
## BRÜCKEN (Kopf): Eine Probe in einer Brückensperre (_bridge_barrier – passt nicht darunter) zählt wie eine BRIDGE_BARRIER
## hohe Kante; dazu eine Probe BRIDGE_STEER_NEAR voraus, damit eine Brücke gleich vor ihr nicht zwischen den Proben liegt.
func _best_heading(s: Spider, space: PhysicsDirectSpaceState3D, gdir: Vector3) -> Vector3:
	var from_y := maxf(s.pos.y + PROBE_UP, Terrain.height_at(s.pos.x, s.pos.z) + PROBE_TOP)
	var best := gdir
	var best_score := INF
	var spans := _bridges_around(s.pos, float(STEER_SAMPLES[STEER_SAMPLES.size() - 1]) + BRIDGE_FOOT)
	var bridged := false   # irgendein Kurs lief in eine Brückensperre
	for deg: float in STEER_ANGLES:
		var dir := gdir.rotated(Vector3.UP, deg_to_rad(deg))
		var peak := -INF
		if not spans.is_empty():
			var near := s.pos + dir * BRIDGE_STEER_NEAR
			if _bridge_barrier(s, near, _top_at(space, near.x, near.z, from_y), spans):
				peak = BRIDGE_BARRIER
				bridged = true
		var prev := s.pos
		for dist: float in STEER_SAMPLES:
			var p := s.pos + dir * dist
			if not _in_area(p):
				peak = maxf(peak, OUT_OF_AREA)
				continue
			var top := _top_at(space, p.x, p.z, from_y)
			peak = maxf(peak, top)
			# ... und ein Dach, auf das sie dort klettern müsste, an dessen Fassade eine Brücke hängt (Aufstieg gesperrt)
			if not spans.is_empty() and (_bridge_barrier(s, p, top, spans) or (top > s.under_top + CLAMBER_UP_RISE
					and _bridge_on_climb(prev, p, s.under_top, top, spans))):
				peak = maxf(peak, BRIDGE_BARRIER)
				bridged = true
			prev = p
		var score := peak + DEVIATION_WEIGHT * absf(deg)
		if score < best_score:
			best_score = score
			best = dir
	# Jeder Kurs zum Ziel führt in eine Brücke, unter die sie nicht passt: _steer gibt den Wegpunkt auf (umkehren)
	s.bridge_walled = bridged and best_score >= BRIDGE_BARRIER
	return best


## Höhe: alle ALT_TICK den Strahlenfächer abtasten (Sollhöhe), sonst nur nachführen (in _move).
func _altitude(s: Spider, delta: float, space: PhysicsDirectSpaceState3D) -> void:
	s.alt_tick -= delta
	if s.alt_tick <= 0.0:
		s.alt_tick = ALT_TICK
		_sample_altitude(s, space, true)


## Sollhöhe der Rumpfmitte: höchstes Dach unter Mitte, Scheibe und Blick voraus + Luft + halbe Rumpfhöhe, mindestens
## Boden + Streifen- bzw. Gefechtshöhe. Strahlen starten hoch über dem Rumpf und ohne hit_from_inside: Sie finden die
## OBERKANTE dessen, was darunter steht. Über einem HAUS liegt die Sollhöhe mindestens so hoch, dass die Rumpfkugel der
## Fassadenprüfung (_blocked_at, Radius 2,52 m) frei ist – sonst sänke sie über jedem Dach in die Kugelsperre und kröche
## (Dach + 1,88 lag darunter). Auf der Straße zählt das nicht: Die Kugel prüft nur Gebäude, nicht den Boden.
## drop_ahead: Der weiteste Blick voraus liegt mehr als LEDGE_DROP tiefer als unter ihr – eine Dachkante; _move bremst.
## Schlucht (_canyon, nur im Takt mit look): Zwischen zwei Fassaden liegt die Sollhöhe knapp unter der niedrigeren
## Dachkante. Rückenwache (_top_guard): In TOP_NEAR um den Feind über ihr steigt die Sollhöhe auf seine Höhe – das gilt
## auch in der Schlucht (es ist das Maximum). Wandabstieg (nur im Takt mit look): _clamber_update beginnt, misst oder
## beendet ihn; solange er läuft, zählen Proben im Haus hinter der Fassade nicht.
func _sample_altitude(s: Spider, space: PhysicsDirectSpaceState3D, look: bool) -> void:
	var engage := s.state == State.ENGAGE
	var x := s.pos.x
	var z := s.pos.z
	var ground := Terrain.ground_at(x, z)
	var from_y := maxf(s.pos.y + PROBE_UP, Terrain.height_at(x, z) + PROBE_TOP)
	var top := _top_at(space, x, z, from_y)
	var center_top := top
	s.under_top = center_top
	var front := -INF   # höchstes Dach VOR ihr (Scheibe in Laufrichtung, Blick voraus): dorthin steigt sie gerade
	var yaw_basis := Basis(Vector3.UP, s.yaw)
	for k in 4:
		var off: Vector3 = yaw_basis * (Vector3.RIGHT.rotated(Vector3.UP, float(k) * PI * 0.5) * DISK)
		# WANDABSTIEG: Proben hinter der Fassade (im Haus, an dem sie hinunterklettert) zählen nicht – dessen Dach hielte
		# sie sonst DISK vor der Wand fest in der Luft (bis 06.10. hing sie darum 2,6–3,6 m vor der Fassade). Beim AUFSTIEG
		# ist genau dieses Dach das Ziel
		if s.clamber and not s.clamber_up and (s.pos + off - s.clamber_p).dot(s.clamber_n) < CLAMBER_SKIP:
			continue
		var side_top := _top_at(space, x + off.x, z + off.z, from_y)
		if s.wd_lock > 0.0 and side_top > center_top + 0.5:
			continue   # Wachhund: ein Dach neben ihr hebt sie nicht (an der Wand entlang schrammend stiege sie sonst hinauf)
		top = maxf(top, side_top)
		if s.speed_goal > 0.05 and off.dot(s.heading) > 0.3 * DISK:
			front = maxf(front, side_top)
	var here := top
	s.drop_ahead = false
	var edge_far := INF   # Probe CLAMBER_EDGE_LOOK voraus (Dachkante für den WANDABSTIEG), INF = nicht gemessen
	if look and s.speed_goal > 0.05 and not s.clamber:
		var ahead: Array = LOOK_ENGAGE if engage else LOOK_PATROL
		var far := here
		var seen := -INF
		for dist: float in ahead:
			far = _top_at(space, x + s.heading.x * dist, z + s.heading.z * dist, from_y)
			seen = maxf(seen, far)
		# Der Blick voraus zählt erst, wenn er zwei Höhentakte hintereinander (0,2 s) ein Dach sieht: Streifte die Probe nur
		# einen Takt lang eine Hausecke, sprang die Sollhöhe um 18 m, sie stieg 3 m und kletterte gleich wieder hinunter
		# (Nachstellung 06.10., Ecke B007). Hält der Wachhund sie auf der Straße, zählt er gar nicht
		if s.wd_lock <= 0.0:
			top = maxf(top, minf(seen, s.look_prev))
			front = maxf(front, minf(seen, s.look_prev))
		s.look_prev = seen
		s.drop_ahead = here - far > LEDGE_DROP
		edge_far = _top_at(space, x + s.heading.x * CLAMBER_EDGE_LOOK, z + s.heading.z * CLAMBER_EDGE_LOOK, from_y)
	elif look:
		s.look_prev = -INF
	var clear: float = Config.SPIDER_CLEARANCE + SpiderModel.BODY_HALF.y
	if top > ground + 0.5:
		clear = maxf(clear, _sphere.radius + 0.1)
		# Das Dach liegt VOR ihr, nicht unter der Mitte (sie steigt gerade hinauf): MOUNT_LIFT höher, damit die Rumpfkugel
		# sicher frei über die Lippe kommt, statt an ihr entlangzukriechen. Nicht beim Weggehen von einem Dach – dort hob
		# es sie sonst beim Abtreten 0,6 m an (Prüflauf 06.10.)
		if front > center_top + 0.5:
			clear += MOUNT_LIFT
	s.alt_need = top + clear
	# AUFSTIEG an der Wand: Ziel ist das Dach hinter der Kante – unten an der Wand sehen die Höhenproben es noch nicht
	if s.clamber and s.clamber_up and (s.pos - s.clamber_p).dot(s.clamber_n) > -CLAMBER_PIVOT:
		s.alt_need = maxf(s.alt_need, s.clamber_roof + _sphere.radius + 0.1 + MOUNT_LIFT)
	s.alt_pref = ground + (Config.SPIDER_ENGAGE_ALT if engage else Config.SPIDER_PATROL_ALT)
	if look:
		_canyon(s, space, ground)
	if s.canyon_top > -INF:
		s.alt_pref = maxf(s.alt_pref, minf(s.canyon_top - CANYON_TOP_MARGIN, ground + CANYON_ALT_MAX))
	if engage and s.top_threat != null and _target_ok(s.top_threat) and s.wd_lock <= 0.0 \
			and _flat(s.pos, s.top_threat.global_position) <= TOP_NEAR:
		s.alt_pref = maxf(s.alt_pref, _top_level(s))
	s.alt_base = minf(maxf(s.alt_pref, s.alt_need), ALT_MAX)
	# BRÜCKEN (Kopf): ein Deck im Beinkreis voraus -> mit den Knien darunter (nie tiefer als Gehhöhe bzw. das Dach unter ihr)
	_bridge_scan(s, center_top, maxf(ground + (Config.SPIDER_ENGAGE_ALT if engage else Config.SPIDER_PATROL_ALT), s.alt_need))
	if look:
		_clamber_update(s, space, center_top, edge_far, ground, from_y)


## SCHLUCHT (alle ALT_TICK): Stehen links UND rechts quer zum Kurs Hausfassaden (_canyon_probe), ist sie zwischen Häusern:
## Die Beine spreizen sich an beide Wände (braced: _ideal legt die Fußpunkte auf die Wandebenen, _move hält sie mittig –
## die Rumpfkugel bleibt so auch in 8 m engen Gassen frei), und die Sollhöhe steigt bis CANYON_TOP_MARGIN unter die
## niedrigere Dachkante (canyon_top; _sample_altitude). Unterwegs blickt sie voraus (_canyon_ahead):
##   - geht die Schlucht weiter (auch niedriger: dann sinkt sie schon vorher), bleibt sie oben;
##   - liegt voraus CANYON_GAP Meter Lauf lang nur freies Feld, endet die Schlucht: Die Sollhöhe fällt, und hängt sie noch
##     hoch, klettert sie an der näheren Fassade kopfunter hinunter (WANDABSTIEG, seit 06.10.; bis dahin rutschte sie
##     aufrecht zwischen beiden Wänden hinab) und tritt unten hinaus.
## Verliert die Mitte eine Wand (Tor, Gasse, Kreuzung), bleibt sie CANYON_HOLD Sekunden oben – oder solange dahinter die
## Schlucht weitergeht: dann überspannt sie die Kreuzung oben, die Füße greifen von den alten Wänden zu den neuen.
func _canyon(s: Spider, space: PhysicsDirectSpaceState3D, ground: float) -> void:
	if s.clamber:
		# WANDABSTIEG: nicht mitten an der Wand zwischen zwei Fassaden spreizen (der Rumpf hängt kopfunter 1,35 m vor der
		# einen – aufgerichtet stäke er in ihr). Am Ende einer Schlucht ist die Schlucht ohnehin vorbei; unten prüft _canyon
		# wieder (canyon_open bleibt, sie steigt dort nicht gleich wieder hinauf)
		return
	var fwd := Vector3(s.heading.x, 0.0, s.heading.z)
	if fwd.length_squared() < 0.0001:
		fwd = Basis(Vector3.UP, s.yaw) * Vector3.FORWARD
	fwd = fwd.normalized()
	var across := fwd.cross(Vector3.UP)   # nach rechts
	var moving := s.speed_goal > 0.05 and s.stun <= 0.0
	var here := _canyon_probe(space, s.pos, across, ground)
	if here.is_empty() and not moving:
		# Im Stehen ist heading nur der letzte Kurs (bzw. die Postenrichtung): quer zur bekannten Schlucht tasten, sonst
		# quer zur anderen Achse – eine Wache, die die Straße entlang blickt, findet ihre Wände so auch
		var axes: Array[Vector3] = [fwd]
		if s.braced:
			axes.push_front(-s.wall_r_n)
		for axis: Vector3 in axes:
			if absf(axis.dot(across)) < 0.9:
				here = _canyon_probe(space, s.pos, axis, ground)
				if not here.is_empty():
					break
	# Nach einem Abstieg in diese Straße (canyon_ban, _clamber_start) oder solange der Wachhund sie unten hält: keine
	# Schlucht – sie hat sich für unten entschieden (Nutzer 06.10.: „sie klettert hoch und wieder runter, und wieder“). Der
	# Bann fällt erst, wenn die Mitte CANYON_HOLD lang keine zwei Wände mehr hat: Dann hat sie die Straße verlassen.
	if s.canyon_ban or s.wd_lock > 0.0:
		s.canyon_free = 0.0 if not here.is_empty() else s.canyon_free + ALT_TICK
		if s.canyon_free >= CANYON_HOLD:
			s.canyon_ban = false
		_canyon_off(s)
		return
	if not here.is_empty():
		s.braced = true
		s.brace_live = true
		s.canyon_hold = CANYON_HOLD
		s.wall_r = here["r"]
		s.wall_r_n = here["rn"]
		s.wall_l = here["l"]
		s.wall_l_n = here["ln"]
		var top: float = here["top"]
		if moving:
			var ahead := _canyon_ahead(s, space, fwd, across, _brace_width(s))
			if ahead == -INF and s.canyon_top == -INF:
				# Eintritt, aber voraus liegt schon freies Feld (der Rest der Schlucht ist kürzer als CANYON_LOOK): gar nicht
				# erst hinauf. Sonst stieg sie die CANYON_GAP Meter Lauf lang mit 5 m/s ~6 m und kletterte gleich wieder
				# hinunter (Nachstellung 06.10.: nach dem Abstieg von B006 und an B007/B005)
				s.canyon_open = maxf(s.canyon_open, CANYON_GAP)
			elif ahead == -INF or (ahead == INF and s.canyon_open >= CANYON_GAP):
				# Freies Feld voraus – oder der Abstieg ist schon beschlossen und erst beim Kriechen rückt eine Fassade
				# jenseits des Platzes in Sicht: Sie klettert trotzdem weiter hinunter, statt wieder hinauf
				s.canyon_open += Vector2(s.vel.x, s.vel.z).length() * ALT_TICK
			else:
				s.canyon_open = 0.0
				top = minf(top, ahead)
		s.canyon_top = top if s.canyon_open < CANYON_GAP else -INF
		var alt: float = Config.SPIDER_ENGAGE_ALT if s.state == State.ENGAGE else Config.SPIDER_PATROL_ALT
		if s.canyon_open >= CANYON_GAP and not s.clamber and s.pos.y - (ground + alt) >= CLAMBER_START:
			# ENDE DER SCHLUCHT, noch hoch zwischen den Wänden: an der näheren Fassade kopfunter hinunter (WANDABSTIEG),
			# statt aufrecht zwischen beiden Wänden hinunterzurutschen
			var right := (s.pos - s.wall_r).dot(s.wall_r_n) <= (s.pos - s.wall_l).dot(s.wall_l_n)
			var wall := {"pos": here["r"] if right else here["l"], "normal": here["rn"] if right else here["ln"],
				"top": here["rt"] if right else here["lt"]}
			# BRÜCKEN (Kopf): hängt an der näheren Wand eine Brücke, die andere – an beiden: gespreizt weiter sinken
			if not _bridge_lane_free(wall["pos"], wall["normal"], ground, float(wall["top"])):
				right = not right
				wall = {"pos": here["r"] if right else here["l"], "normal": here["rn"] if right else here["ln"],
					"top": here["rt"] if right else here["lt"]}
				if not _bridge_lane_free(wall["pos"], wall["normal"], ground, float(wall["top"])):
					return
			s.braced = false
			s.brace_live = false
			s.canyon_hold = 0.0
			_clamber_start(s, wall, ground)
		return
	s.brace_live = false
	# Die Mitte hat keine zwei Wände mehr: oben bleiben, wenn die Schlucht dahinter weitergeht (Kreuzung überspannen) –
	# auch im Stehen (Wartepunkt, Gefechtsposten auf der Kreuzung: sonst stiege sie dort ab und gleich wieder hinauf)
	if s.canyon_top > -INF:
		var bridge := _canyon_ahead(s, space, fwd, across, _brace_width(s))
		if bridge > -INF:
			s.canyon_hold = CANYON_HOLD
			s.canyon_top = minf(s.canyon_top, bridge)
			return
	s.canyon_hold -= ALT_TICK
	if s.canyon_hold <= 0.0:
		s.canyon_top = -INF
		s.canyon_open = 0.0
		s.braced = false


## Schlucht aus: keine Sollhöhe aus den Wänden, Beine nicht an die Wände (Bann, Wachhund, Aufstieg).
static func _canyon_off(s: Spider) -> void:
	s.canyon_top = -INF
	s.canyon_open = 0.0
	s.canyon_hold = 0.0
	s.braced = false
	s.brace_live = false


## Geht die Schlucht voraus weiter? INF: eine Hausfassade steht quer davor (T-Kreuzung, Sackgasse – gleich biegt sie ab,
## oben bleiben) – nur, wenn sie ihr zugewandt ist (CANYON_T_COS) und höchstens CANYON_LOOK + width (Straßenbreite)
## entfernt; ein Turm jenseits eines Platzes hält sie nicht über dem Platz oben. Sonst die Dachkante der Schlucht
## CANYON_LOOK voraus oder – über eine Kreuzung hinweg – CANYON_BRIDGE dahinter. -INF: voraus liegt freies Feld.
## Der Frontstrahl zuerst: Hinter einer getroffenen Fassade wird nicht mehr geprobt (die Probe läge im Haus).
func _canyon_ahead(s: Spider, space: PhysicsDirectSpaceState3D, fwd: Vector3, across: Vector3, width: float) -> float:
	var reach := CANYON_LOOK + CANYON_BRIDGE
	var stop := INF
	var front := _ray(space, s.pos, s.pos + fwd * reach, Config.LAYER_BUILDINGS, false)
	if not front.is_empty():
		var fn: Vector3 = front["normal"]
		if absf(fn.y) < WALL_NORMAL and _building_of(front.get("collider")) != null:
			var fp: Vector3 = front["position"]
			stop = s.pos.distance_to(fp)
			if -fn.dot(fwd) > CANYON_T_COS and stop <= CANYON_LOOK + width:
				return INF
	for dist: float in [CANYON_LOOK, reach]:
		if dist >= stop:
			break
		var at := s.pos + fwd * dist
		var probe := _canyon_probe(space, at, across, Terrain.ground_at(at.x, at.z))
		if not probe.is_empty():
			return float(probe["top"])
	return -INF


## Querschnitt bei at: je ein waagerechter Strahl nach rechts (across) und links. Beide treffen eine Hausfassade:
## {"top": niedrigere Dachkante, "r"/"rn", "l"/"ln": Wandpunkte und Normalen}; sonst leer.
func _canyon_probe(space: PhysicsDirectSpaceState3D, at: Vector3, across: Vector3, ground: float) -> Dictionary:
	var right := _canyon_wall(space, at, across, ground)
	if right.is_empty():
		return {}
	var left := _canyon_wall(space, at, -across, ground)
	if left.is_empty():
		return {}
	return {"top": minf(float(right["top"]), float(left["top"])), "r": right["pos"], "rn": right["normal"],
		"rt": right["top"], "l": left["pos"], "ln": left["normal"], "lt": left["top"]}


## Eine Seite: Strahl auf Höhe at.y (CANYON_RAY lang, nur Gebäude, nicht von innen); verfehlt er – das Haus auf der Seite
## ist niedriger als der Rumpf –, noch einmal CANYON_LOW über dem Boden. Nur Fassaden (|n.y| < WALL_NORMAL) von Häusern.
func _canyon_wall(space: PhysicsDirectSpaceState3D, at: Vector3, dir: Vector3, ground: float) -> Dictionary:
	var heights: Array[float] = [at.y]
	if absf(at.y - (ground + CANYON_LOW)) > 1.0:
		heights.append(ground + CANYON_LOW)
	for y: float in heights:
		var from := Vector3(at.x, y, at.z)
		# Die niedrige Probe nur von der Straße aus, nicht IN einem Haus unter ihr: Von innen traf sie die Innenseiten seiner
		# Wände – das Dach, auf dem sie stand, wurde zur „Schlucht“ (Prüflauf 06.10., B008: gespreizt, kein Wandabstieg)
		if y < at.y - 0.5 and not _ray(space, at, from, Config.LAYER_BUILDINGS, false).is_empty():
			continue
		var hit := _ray(space, from, from + dir * CANYON_RAY, Config.LAYER_BUILDINGS, false)
		if hit.is_empty():
			continue
		var n: Vector3 = hit["normal"]
		if absf(n.y) >= WALL_NORMAL:
			continue
		var flat_n := Vector3(n.x, 0.0, n.z).normalized()
		var p: Vector3 = hit["position"]
		var top := _facade_top(space, p, flat_n, hit.get("collider"), ground)
		if top == -INF:
			continue
		return {"pos": p, "normal": flat_n, "top": top}
	return {}


## Dachkante der Fassade bei p: ein Haus (destruction Building) -> sein Hauptdach bzw. die Oberkante des Aufbaus, wenn der
## Treffer schon darüber liegt (wie _wall_hold); einstürzende Häuser zählen nicht. Alles andere auf LAYER_BUILDINGS
## (Laterne, Mast, Mauer, Wahrzeichen) ist keine Hauswand: -INF. Ohne Zerstörungs-Verwalter: Strahl von oben knapp hinter
## die Fassade, und erst ab CANYON_MIN_WALL über dem Boden.
func _facade_top(space: PhysicsDirectSpaceState3D, p: Vector3, n: Vector3, collider, ground: float) -> float:
	var building = _building_of(collider)
	if building != null:
		if building.collapsing or building.collapsed:
			return -INF
		var roof: float = float(building.roof_y)
		if p.y > roof + 0.05:
			return float(building.base.y) + float(building.size.y)
		return roof
	if _combat != null and _combat.get("destruction") != null:
		return -INF
	var inside := p - n * 0.3
	var hit := _ray(space, Vector3(inside.x, p.y + PROBE_UP, inside.z), Vector3(inside.x, p.y - 0.5, inside.z),
		Config.LAYER_BUILDINGS, false)
	if hit.is_empty():
		return -INF
	var hp: Vector3 = hit["position"]
	return hp.y if hp.y >= ground + CANYON_MIN_WALL else -INF


## Zeigt dir eher zur rechten Fassade als zur linken?
static func _toward_right(s: Spider, dir: Vector3) -> bool:
	return -dir.dot(s.wall_r_n) >= -dir.dot(s.wall_l_n)


## Mittig halten (braced): quer auf die Mitte zwischen beiden Fassaden zu, höchstens CANYON_CENTER_MAX. So bleibt die
## Rumpfkugel (2,5 m) von beiden Wänden frei – auch in 8 m engen Gassen friert die Kugelprüfung sie nicht ein –, und beide
## Beinreihen reichen gleich weit an ihre Wand.
## Nur mit frisch gemessenen Wänden (brace_live): Über der Kreuzung oder nach dem Abbiegen lägen die alten Wände quer zum
## Kurs, und sie zöge zurück auf die alte Mittellinie. Unterwegs zählt nur der Anteil quer zum Kurs – nie gegen das Laufen.
static func _brace_center(s: Spider) -> Vector3:
	if not s.braced or not s.brace_live:
		return Vector3.ZERO
	var axis := s.wall_r_n - s.wall_l_n   # von der rechten Wand weg, auf die linke zu
	if axis.length_squared() < 0.01:
		return Vector3.ZERO
	var dr := (s.pos - s.wall_r).dot(s.wall_r_n)
	var dl := (s.pos - s.wall_l).dot(s.wall_l_n)
	var c := axis.normalized() * clampf((dl - dr) * 0.5 * CANYON_CENTER_GAIN, -CANYON_CENTER_MAX, CANYON_CENTER_MAX)
	if s.speed_goal > 0.05:
		c -= s.heading * c.dot(s.heading)
	return c


## Straßenbreite zwischen den gespeicherten Fassaden (Abstand der rechten Wand von der linken, längs ihrer Normalen).
static func _brace_width(s: Spider) -> float:
	return absf((s.wall_l - s.wall_r).dot(s.wall_r_n))


# ==============================================================================
#  BEWEGUNG
# ==============================================================================

## Rumpf bewegen: waagerecht mit Kugelprüfung (Gleiten an der Wand, sonst stehen und an der Fassade hochsteigen),
## senkrecht zur Sollhöhe (Steigen frei, Sinken nur, wo Platz ist). Dann Gieren, Kippen, Knoten setzen.
func _move(s: Spider, delta: float, space: PhysicsDirectSpaceState3D) -> void:
	var stunned := s.stun > 0.0
	# WANDABSTIEG: Soll-Neigung, Wandabstand und Kugelgröße aus der Geometrie (_clamber_frame – unten beendet es ihn)
	var clamb := Vector3.ZERO
	if s.clamber:
		clamb = _clamber_frame(s, delta)
	var target := minf(s.alt_base + s.climb_bonus, ALT_MAX)
	var descent: float = Config.SPIDER_DESCENT
	var climb: float = Config.SPIDER_CLIMB
	var probe_r := -1.0                     # Kugel der Fassadenprüfung (-1: die gewohnte, BODY_HALF.x + 0,6)
	if s.clamber:
		target = maxf(target, s.clamber_hold)   # der gekippte Kopf nie in den Boden
		descent = CLAMBER_DESCENT
		if s.clamber_up:
			climb = CLAMBER_CLIMB   # AUFSTIEG: Schritt für Schritt die Wand hinauf, nicht mit 5 m/s hochgeschoben
			target = minf(target + s.clamber_bump, ALT_MAX)   # über ein Hindernis hinter der Kante hinweg
		if _planted_count(s) < MIN_PLANTED:
			descent *= SLOW_UNPLANTED   # greifen gerade zu wenige Füße: kaum weiter – nie mit baumelnden Beinen hinab
			if s.clamber_up:
				climb *= SLOW_UNPLANTED   # ... und nicht hinauf
		probe_r = s.clamber_radius
	elif s.bridge_cap < INF:
		target = minf(target, s.bridge_cap)   # BRÜCKE voraus: auch das Hochklettern (climb_bonus) bleibt unter dem Deck
	var want_vy := clampf((target - s.pos.y) * ALT_GAIN, -descent, climb)
	var want_v := s.heading * s.speed_goal
	if _planted_count(s) < MIN_PLANTED:
		want_v *= SLOW_UNPLANTED
	if s.state == State.PATROL and s.speed_goal > 0.0:
		# Streifengang: erst herumdrehen, dann laufen (quer zum Kurs nur langsam)
		var facing := Basis(Vector3.UP, s.yaw) * Vector3.FORWARD
		want_v *= clampf(0.5 + 0.5 * facing.dot(s.heading), TURN_SLOW, 1.0)
	# HINUNTERKLETTERN (Nutzer 05.10.: „wenn die Spinne ein Hochhaus runter geht, ist der Abstand immer noch wie vorher mit
	# langen Beinen“): Hängt der Rumpf deutlich über der Sollhöhe, läuft er kaum noch waagerecht – er sinkt, statt über die
	# Straße hinauszuschweben. Vor einer tiefen Kante bremst sie schon (drop_ahead), damit sie nicht in voller Fahrt über die
	# Straße hinausschießt. An einer Fassade übernimmt seit 06.10. der WANDABSTIEG (clamb): kopfunter an der Wand hinunter.
	var pace := LEDGE_SLOW if s.drop_ahead else 1.0
	var excess := s.pos.y - target
	if excess > DESCEND_EXCESS:
		pace = minf(pace, clampf(1.0 - (excess - DESCEND_EXCESS) / DESCEND_SPAN, DESCEND_MIN, 1.0))
	if s.strike_leg >= 0:
		pace *= MELEE_MOVE   # ein Fuß sticht zu: kaum laufen – die anderen setzen solange nicht um (_legs), sie reißen sonst
	want_v *= pace
	if s.clamber:
		want_v = clamb   # nur senkrecht zur Fassade auf den Wandabstand zu – kein Laufen an ihr entlang
	if stunned:
		want_v = Vector3.ZERO
		want_vy = 0.0
		s.vy = 0.0
	else:
		want_v += _brace_center(s)   # Schlucht: mittig zwischen den Fassaden
	# SOG (Graviton, gravity_pull): übersteuert das eigene Lenken anteilig – ab PULL_FULL ganz – und reißt sie schneller
	# mit, als sie selbst beschleunigt. Die Kugelprüfung unten gilt weiter: Gegen eine Fassade zieht es sie nicht hinein.
	var accel := ACCEL
	var dragged := s.pull_time > 0.0
	if dragged:
		var k := clampf(s.pull_vel.length() / PULL_FULL, 0.0, 1.0)
		want_v = want_v * (1.0 - k) + s.pull_vel
		accel = lerpf(ACCEL, PULL_ACCEL, k)
	elif Vector2(s.vel.x, s.vel.z).length() > Config.SPIDER_ENGAGE_SPEED + 0.5:
		accel = PULL_ACCEL   # nach dem Sog (Loch fällt zusammen): die Füße greifen sofort, kein Weitergleiten wie ein Puck
	s.vel = s.vel.move_toward(want_v, accel * delta)
	s.vy = move_toward(s.vy, want_vy, VERT_ACCEL * delta)
	var step := s.vel * delta
	var cand := _clamp_area(Vector3(s.pos.x + step.x, s.pos.y + s.vy * delta, s.pos.z + step.z))
	var moved_h := Vector2(cand.x - s.pos.x, cand.z - s.pos.z).length_squared() > 1e-10
	var blocked := false
	# An der Wand ist die Kugel so groß, wie der gekippte Panzer zur Wand reicht (probe_r). Steckt sie schon jetzt (die Lage
	# hat sich eben geändert), prüft dieses Bild nicht: Sonst wäre jeder Schritt „blockiert“, und sie fröre an der Wand fest –
	# der Wandabstand (clamb) führt sie ohnehin von der Fassade weg.
	# AUFSTIEG über die Kante: Schiebt sie sich aufs Dach (zur Wand hin), prüft die Kugel auch dann – sonst glitte der Panzer
	# durch die Lippe; sie steigt dann erst, bis die Kugel frei ist (Steigen allein prüft _move nicht)
	var stuck := s.clamber and _blocked_at(space, s.pos, probe_r) \
		and not (s.clamber_up and clamb.dot(s.clamber_n) < 0.0)
	var hit_cand := not stuck and (moved_h or cand.y < s.pos.y) and _blocked_at(space, cand, probe_r)
	# Steckt die gewohnte Kugel schon jetzt (Ende eines Kletterns mit kleinerer Kugel neben einem Dachaufbau, ein Sog): Ein
	# Schritt vom Berührpunkt WEG (oder an ihm entlang) gilt – sonst fröre sie dort für immer ein (Prüflauf 06.10.: 90 s
	# reglos neben dem Radarmast auf B007)
	if hit_cand and not s.clamber:
		var touch := _touch_point(space, s.pos)
		if touch != Vector3.INF and cand.distance_to(touch) >= s.pos.distance_to(touch) - 0.002:
			hit_cand = false
			blocked = true   # steckt trotzdem: zählt fürs Hochklettern (über den Mast hinweg), statt es jedes Bild zu löschen
	if hit_cand:
		if moved_h and cand.y < s.pos.y and not _blocked_at(space, Vector3(cand.x, s.pos.y, cand.z), probe_r):
			# Waagerecht frei, nur das Sinken stößt an (Dachkante unter dem Rumpf): weiter, nur nicht tiefer
			cand.y = s.pos.y
			s.vy = 0.0
		else:
			blocked = true
			var slid := false
			# UM DIE HAUSECKE (Prüflauf 21.10., Umweg um eine Brückensperre): Berührt die Kugel eine Kante schräg (Hausecke, schräge
			# Fassade), zuerst längs der Berührung (Tangente) – genau parallel zu einer Fassade gelenkt, kroch sie sonst an deren Ecke
			# in die Kugelsperre und stand: der x-Schritt blockiert, der z-Schritt nur ein Rest, der jedes Bild kleiner wurde. An einer
			# Kante wird der Abstand längs der Tangente nie kleiner. Achsparallele Wände wie bisher (x- bzw. z-Schritt).
			if moved_h and not s.clamber:
				var tangent := _tangent_step(s, cand, space, probe_r)
				if tangent != Vector3.INF:
					cand = tangent
					slid = true
			if moved_h and not slid:
				for slide: Vector3 in [Vector3(cand.x, cand.y, s.pos.z), Vector3(s.pos.x, cand.y, cand.z)]:
					if Vector2(slide.x - s.pos.x, slide.z - s.pos.z).length_squared() > 1e-10 \
							and not _blocked_at(space, slide, probe_r):
						cand = slide
						slid = true
						break
			if not slid:
				cand = Vector3(s.pos.x, cand.y, s.pos.z)
				if cand.y < s.pos.y and _blocked_at(space, cand, probe_r):
					cand.y = s.pos.y   # sinken geht hier nicht (Dachkante, Gesims unter dem Rumpf)
					s.vy = 0.0
	# BRÜCKEN (Kopf): kein Schritt in eine Brücke, nie hinauf oder hinunter durch ihr Deck. Hält sie eine Brücke länger auf,
	# gleich neu lenken (_best_heading meidet die Sperre)
	if not s.bridge_near.is_empty():
		var was_stop := s.bridge_stop
		cand = _bridge_guard(s, cand, space)
		if was_stop <= 0.5 and s.bridge_stop > 0.5:
			s.steer_tick = 0.0
		elif s.bridge_stop > BRIDGE_GIVE_UP and s.speed_goal > 0.05:
			# kein Weg an der Brücke vorbei: wie beim Wachhund auf der Straße bleiben, beim zweiten Mal den Wegpunkt aufgeben
			s.bridge_stop = 0.0
			_watch_trip(s)
	else:
		s.bridge_stop = 0.0
	# Festgefahren, obwohl sie laufen will: dann klettert sie in jedem Fall an der Wand hoch (WANDLAUFEN). Der Blick voraus
	# sieht das Dach meist schon vorher – das hier fängt die schrägen Ecken ab, an denen er vorbeischaut. Der Zuschlag wächst
	# nur, solange die Sollhöhe noch NICHT über dem Rumpf zieht (sonst wüchse er die ganze Fassade hinauf weiter, und der
	# Rumpf schösse 25–30 m über das Dach), und sobald sie frei ist, liegt die Sollhöhe höchstens 0,5 m über dem Rumpf.
	# Steht sie bei der Rückenwache schon auf der Höhe ihres Feinds, klettert sie nicht weiter (er steht hinter der Wand).
	# Zieht ein Schwarzes Loch sie gegen eine Wand, klettert sie auch nicht: Der Sog drückt, nicht sie.
	var pulling := s.pos.y < target - 2.0   # Sollhöhe zieht schon nach oben (mit ~2,4 m/s und mehr)
	var at_level := s.top_threat != null and s.pos.y >= _top_level(s) - 0.3
	# Beim Wandabstieg stößt sie absichtlich an (die Kante hält den Rumpf, bis er über sie gerollt ist): kein Hochklettern.
	# Beim AUFSTIEG über der Kante dagegen schon: Stößt sie dort an (Radarmast, Aufbau, Schild auf dem Dach), steigt sie
	# Stück für Stück höher (clamber_bump, gilt bis zum Ende des Aufstiegs), statt an der Lippe festzuhängen (Prüflauf
	# 06.10.: Radar auf B007, 17 s fest – der gewohnte climb_bonus fiel in jedem freien Bild auf +0,5 m zurück)
	# Nur, solange die Sollhöhe sie nicht ohnehin noch hinaufzieht (Rumpf höchstens 0,5 m darunter): Beim gewohnten Abrollen
	# hält die Lippe die kleine Kugel absichtlich auf, während sie noch auf Dach + 2,6 steigt – dort wuchs der Zuschlag mit
	# und sie schoss 1,4–1,6 m (mit < 3 Füßen mehrere Meter) übers Ziel; die Rückenwache verlor den Feind (Pendeln)
	if blocked and s.clamber and s.clamber_up and s.pos.y > s.clamber_top and s.pos.y > target - 0.5:
		s.clamber_bump = minf(s.clamber_bump + CLAMBER_CLIMB * delta, CLIMB_BONUS_MAX)
	if blocked and s.speed_goal > 0.05 and not pulling and not at_level and not dragged and not s.clamber:
		s.blocked_time += delta
	elif not blocked:
		s.blocked_time = 0.0
	else:
		s.blocked_time = maxf(s.blocked_time - 2.0 * delta, 0.0)
	# Beim Nahkampf-Anlauf (melee_mark) klettert sie nicht: Er steht auf ihrer Ebene, hinauf verlöre sie ihn (MELEE_LEVEL).
	# Auch nicht, solange der Wachhund sie auf der Straße hält
	if s.blocked_time > BLOCK_CLIMB_AFTER and s.melee_mark == null and s.wd_lock <= 0.0:
		s.climb_bonus = minf(s.climb_bonus + Config.SPIDER_CLIMB * delta, CLIMB_BONUS_MAX)
	elif not blocked:
		s.climb_bonus = clampf(s.climb_bonus - Config.SPIDER_DESCENT * 0.5 * delta, 0.0,
			maxf(s.pos.y + 0.5 - s.alt_base, 0.0))
	if delta > 0.0:
		s.vel = Vector3(cand.x - s.pos.x, 0.0, cand.z - s.pos.z) / delta   # echtes Tempo (Schrittvorhersage, Geräusch)
	s.pos = cand
	s.yaw_rate = 0.0
	if not stunned:
		_face(s, delta)
	_tilt(s, delta)
	_apply_transform(s)


## Schritt längs einer SCHRÄGEN Berührung (Hausecke, schräge Fassade – _move, UM DIE HAUSECKE): der Schritt ohne seinen Anteil
## in die Kante hinein. Vector3.INF, wenn die Kugel achsparallel anliegt (das können die x-/z-Schritte), frontal anläuft
## (unter ~6° schräg: stehen, hochklettern) oder auch der Tangentenschritt stößt.
func _tangent_step(s: Spider, cand: Vector3, space: PhysicsDirectSpaceState3D, probe_r: float) -> Vector3:
	var touch := _touch_point(space, cand)
	if touch == Vector3.INF:
		return Vector3.INF
	var away := Vector3(cand.x - touch.x, 0.0, cand.z - touch.z)
	if away.length_squared() < 1e-6:
		return Vector3.INF
	away = away.normalized()
	if minf(absf(away.x), absf(away.z)) < 0.2:
		return Vector3.INF
	var step_h := Vector3(cand.x - s.pos.x, 0.0, cand.z - s.pos.z)
	var into := step_h.dot(away)
	var along := step_h - away * into
	if into >= 0.0 or along.length() < 0.1 * step_h.length():
		return Vector3.INF
	var tangent := Vector3(s.pos.x + along.x, cand.y, s.pos.z + along.z)
	return Vector3.INF if _blocked_at(space, tangent, probe_r) else tangent


## Gieren: im Gefecht zum Hauptziel (Rückenwache: zum Feind über ihr – die Scheibe der Höhenproben dreht mit und sieht
## sein Dach), sonst in Laufrichtung, als Wache in Postenrichtung – höchstens SPIDER_TURN.
func _face(s: Spider, delta: float) -> void:
	var dir := Vector3.ZERO
	if s.clamber:
		# WANDABSTIEG: Blick von der Fassade weg – nach dem Kippen zur Wand zeigt der Kopf damit nach UNTEN (die Kapseln
		# zielen frei, sie schießt weiter). AUFSTIEG: Blick zur Fassade – dieselbe Kippung stellt den Kopf nach OBEN
		dir = -s.clamber_n if s.clamber_up else s.clamber_n
	elif s.state == State.ENGAGE and s.top_threat != null and _target_ok(s.top_threat):
		var tp: Vector3 = s.top_threat.global_position
		dir = Vector3(tp.x - s.pos.x, 0.0, tp.z - s.pos.z)
	elif s.state == State.ENGAGE:
		dir = Vector3(s.last_seen.x - s.pos.x, 0.0, s.last_seen.z - s.pos.z)
	elif s.speed_goal > 0.05:
		dir = s.heading
	elif s.patrol.is_empty() and s.home_radius <= 0.0:
		dir = Basis(Vector3.UP, s.guard_yaw) * Vector3.FORWARD
	if dir.length_squared() < 0.01:
		return
	var want := atan2(-dir.x, -dir.z)
	var diff := wrapf(want - s.yaw, -PI, PI)
	var turn: float = Config.SPIDER_TURN * delta
	var applied := clampf(diff, -turn, turn)
	s.yaw = wrapf(s.yaw + applied, -PI, PI)
	if delta > 0.0:
		s.yaw_rate = applied / delta


## Kippen: Hochachse aus der Senkrechten und den Normalen der stehenden Füße. Stehen Füße an einer Wand, neigt sich der
## Rumpf ihr entgegen (Nase hoch, Bauch zur Wand) – man sieht sie die Fassade hinauflaufen. Höchstens TILT_MAX.
## In der Schlucht (braced) zählen die Wandfüße nicht: Zwischen zwei Fassaden hängt sie aufrecht, wall_normal bleibt null.
## WANDABSTIEG: Die Hochachse dreht um clamber_pitch zur Fassadennormalen (bis 85°, Bauch zur Wand) – aus der Geometrie,
## nicht aus den Füßen: Die Summe der Fußnormalen sprang mit jedem Schritt (2 oder 4 Wandfüße: 14° oder 43°).
func _tilt(s: Spider, delta: float) -> void:
	if s.clamber:
		var lean := (Vector3.UP * cos(s.clamber_pitch) + s.clamber_n * sin(s.clamber_pitch)).normalized()
		s.wall_normal = s.clamber_n
		if s.up.angle_to(lean) < 0.002:
			s.up = lean
		else:
			s.up = s.up.slerp(lean, minf(1.0, CLAMBER_TILT_RATE * delta)).normalized()
		return
	var sum := Vector3.UP * UP_WEIGHT
	var walls := Vector3.ZERO
	var wall_count := 0
	for leg: Leg in s.legs:
		if not leg.planted:
			continue
		if leg.wall and s.braced:
			continue   # Schlucht: Wände links UND rechts – aufrecht bleiben, nicht mit jedem Schritt zur einen Seite pendeln
		sum += leg.normal * NORMAL_WEIGHT
		if leg.wall:
			walls += leg.normal
			wall_count += 1
	s.wall_normal = walls.normalized() if wall_count > 0 and walls.length_squared() > 0.01 else Vector3.ZERO
	var want := sum.normalized() if sum.length_squared() > 0.0001 else Vector3.UP
	var angle := want.angle_to(Vector3.UP)
	if angle > TILT_MAX:
		want = Vector3.UP.slerp(want, TILT_MAX / angle).normalized()
	# Fast schon da: einrasten. slerp mit winzigem Kreuzprodukt normiert die Drehachse in float32 nicht sauber (Fehler
	# „axis must be normalized“ in jedem Bild) – gemessen, als im Sog alle acht Füße zugleich in der Luft waren (want
	# genau UP) und die Hochachse sich ihr nur noch um Haaresbreite näherte
	if s.up.angle_to(want) < 0.002:
		s.up = want
	else:
		s.up = s.up.slerp(want, minf(1.0, TILT_RATE * delta)).normalized()


func _apply_transform(s: Spider) -> void:
	var tilt := Basis(Quaternion(Vector3.UP, s.up)) if not s.up.is_equal_approx(Vector3.UP) else Basis.IDENTITY
	s.node.global_transform = Transform3D(tilt * Basis(Vector3.UP, s.yaw), s.pos)
	if s.body != null and is_instance_valid(s.body):
		s.body.position = s.body_rest + Vector3(0.0, s.bob, 0.0)


## WACHHUND (jedes Bild nach _move): ein Sicherheitsnetz wie walker._watch_jam, falls doch wieder eine Regel gegen eine
## andere arbeitet (Nutzer 06.10.: „sie klettert hoch und wieder runter, und wieder“, „die Spinne hängt zwischen Häusern
## fest“). Zwei Zeichen, dann _watch_trip:
##   - kein Fortschritt: WATCH_STALL Sekunden lang ihrem Ziel (steer_goal) nicht WATCH_GAIN Meter näher, obwohl sie laufen
##     will. Steigen und Sinken zählen nicht als Stillstand – die Wand hinauf geht es nicht waagerecht voran;
##   - Pendeln: Ihre Höhe kehrt in WATCH_WINDOW Sekunden WATCH_FLIPS-mal um (je WATCH_FLIP Meter Gegenrichtung), und zwar
##     an einer Stelle (WATCH_SPOT) – die Original-Schleife an B008 lag auf 2 m genau übereinander.
func _watch(s: Spider, delta: float) -> void:
	s.wd_clock += delta
	s.wd_lock = maxf(s.wd_lock - delta, 0.0)
	var y := s.pos.y
	if s.wd_dir == 0:
		if absf(y - s.wd_ext) > WATCH_FLIP:
			s.wd_dir = 1 if y > s.wd_ext else -1
			s.wd_ext = y
	elif (y - s.wd_ext) * float(s.wd_dir) >= 0.0:
		s.wd_ext = y   # weiter in dieselbe Richtung: neuer Scheitel
	elif absf(y - s.wd_ext) > WATCH_FLIP:
		s.wd_dir = -s.wd_dir
		s.wd_ext = y
		s.wd_flips.append(Vector3(s.pos.x, s.pos.z, s.wd_clock))
	while not s.wd_flips.is_empty() and s.wd_clock - s.wd_flips[0].z > WATCH_WINDOW:
		s.wd_flips.pop_front()
	var trip := false
	if s.wd_flips.size() >= WATCH_FLIPS:
		var spot := 0
		var last: Vector3 = s.wd_flips[s.wd_flips.size() - 1]
		for f: Vector3 in s.wd_flips:
			if Vector2(f.x - last.x, f.y - last.y).length() <= WATCH_SPOT:
				spot += 1
		trip = spot >= WATCH_FLIPS
	if s.speed_goal > 0.05 and s.stun <= 0.0 and s.pull_time <= 0.0 and s.strike_leg < 0:
		if s.steer_goal.distance_to(s.wd_goal) > ARRIVE:
			s.wd_goal = s.steer_goal   # neues Ziel: neu messen
			s.wd_best = INF
			s.wd_time = 0.0
			s.wd_strikes = 0
		var d := _flat(s.pos, s.wd_goal)
		if d < s.wd_best - WATCH_GAIN:
			s.wd_best = d
			s.wd_time = 0.0
		elif absf(s.vy) < 0.3 and (s.wd_lock <= 0.0 or s.wd_goal.y <= Terrain.ground_at(s.wd_goal.x, s.wd_goal.z) + ROOF_GOAL):
			# Hält die Sperre sie von einem Ziel auf einem Dach fern (Wegpunkt, Rückenwache), ist SIE der Stillstand: nicht
			# zählen – sonst löste die Sperre den Wachhund erneut aus (Wegpunkt übersprungen, im Gefecht Dauersperre unter ihm)
			s.wd_time += delta
		trip = trip or s.wd_time > WATCH_STALL
	if trip:
		_watch_trip(s)


## Wachhund ausgelöst: WATCH_LOCK Sekunden auf der Straße – keine Schlucht, kein Aufstieg (ein laufender wird zum Abstieg,
## unten endet er gleich), kein Blick voraus, kein Hochklettern bei Blockade, Kurs um die Häuser herum. Ging es schon nach
## der vorigen Auslösung für dasselbe Ziel nicht voran: Wegpunkt überspringen bzw. neues Streifziel.
func _watch_trip(s: Spider) -> void:
	s.wd_flips.clear()
	s.wd_time = 0.0
	s.wd_best = INF
	s.wd_strikes += 1
	if DEBUG_WATCH:
		print("Spinne %s: Wachhund (%d) bei %s, Ziel %s" % [s.id, s.wd_strikes, str(s.pos), str(s.wd_goal)])
	if s.wd_strikes >= 2:
		s.wd_strikes = 0
		if s.state == State.PATROL and (not s.patrol.is_empty() or s.home_radius > 0.0):
			s.goal_time = GOAL_TIMEOUT + 1.0   # _patrol_goal überspringt ihn im nächsten Lenktakt
	s.wd_lock = WATCH_LOCK
	_canyon_off(s)
	s.climb_bonus = 0.0
	s.blocked_time = 0.0
	s.look_prev = -INF
	if s.clamber and s.clamber_up and s.pos.y <= s.clamber_top + 0.5:   # über der Kante: oben fertig klettern
		s.clamber_up = false
		s.canyon_ban = true
		s.canyon_free = 0.0
	s.steer_tick = 0.0
	s.alt_tick = 0.0


# ==============================================================================
#  WANDABSTIEG
# ==============================================================================

## WANDABSTIEG (alle ALT_TICK, aus _sample_altitude): beginnen, die Fassade nachmessen, abbrechen.
## center_top = Probe genau unter der Rumpfmitte (worauf sie steht), edge_far = Probe CLAMBER_EDGE_LOOK voraus (INF: nicht
## gemessen – sie läuft nicht, oder der Abstieg läuft schon). Er beginnt, wenn
##   A) sie auf einem Dach auf eine Kante zuläuft, hinter der es mehr als LEDGE_DROP hinuntergeht: Ein Strahl von jenseits
##      der Kante (CLAMBER_EDGE_DROP unter dem Dach) zurück auf das Haus findet die Fassade, über deren Kante sie geht.
##      Schon CLAMBER_EDGE_LOOK vorher – so greifen die Vorderbeine über die Kante, bevor der Rumpf sie erreicht;
##   B) sie ohne Dach unter sich hoch über ihrer Wunschhöhe hängt und nicht steigen will: Acht Rundum-Strahlen suchen die
##      nächste Fassade (nach der Rückenwache, nach einem Sog, wenn die Kante zu schräg lag).
##   (Am Ende einer Schlucht startet ihn _canyon.)
## Er bricht ab, solange sie noch auf dem Dach steht und doch nicht über die Kante geht (Ziel erreicht, Kurs zurück, die
## Rückenwache hält sie oben), oder wenn die Fassade CLAMBER_LOST lang fehlt (Einsturz, Sog). Mitten an der Wand bricht er
## NICHT ab – aufgerichtet stäke der Rumpf dort in der Fassade: Will sie wieder hinauf (Rückenwache), klettert sie im
## Wandabstieg hinauf und richtet sich über der Kante auf (_clamber_frame). Unten beendet ihn _clamber_frame.
func _clamber_update(s: Spider, space: PhysicsDirectSpaceState3D, center_top: float, edge_far: float, ground: float,
		from_y: float) -> void:
	if s.clamber:
		var x := (s.pos - s.clamber_p).dot(s.clamber_n)
		if s.clamber_up:
			# AUFSTIEG doch nicht mehr gewollt (_up_abandoned): noch unten -> einfach aufhören, an der Wand -> als Abstieg
			# hinunter (der Kopf dreht nach unten). Sonst endet er oben über der Kante (_clamber_up_frame)
			if _up_abandoned(s):
				var walk: float = Config.SPIDER_ENGAGE_ALT if s.state == State.ENGAGE else Config.SPIDER_PATROL_ALT
				if s.pos.y - s.clamber_floor < walk + CLAMBER_LEVEL_LOW + 0.5:
					_clamber_end(s)
					return
				s.clamber_up = false
				s.canyon_ban = true
				s.canyon_free = 0.0
		else:
			# noch über dem Dach (die Mitte höchstens knapp über der Kante und noch hoch): dort ist Abbrechen gefahrlos
			var on_roof := x < -0.5 or (x < CLAMBER_SKIP and s.pos.y > s.clamber_top + 2.4)
			# Gleich hinter der Kante begonnen, an der sie gerade HINAUF will (Kurs in die Fassade): abbrechen, solange sie
			# erst wenig gekippt ist – sonst kippte sie wieder hinunter (Nutzer 06.10.: „die Spinne will aufs Dach, aber kurz
			# davor kippt sie wieder runter“). Ein Fangnetz: Auslöser B startet dort seit 06.10. ohnehin nicht mehr
			var back := x < DISK + 0.5 and s.pos.y > s.clamber_top + 1.0 and s.speed_goal > 0.05 \
				and s.heading.dot(s.clamber_n) < -0.3
			if back or (on_roof and (s.speed_goal <= 0.05 or s.heading.dot(s.clamber_n) < -0.3
					or s.alt_pref > s.pos.y - CLAMBER_START)):
				_clamber_end(s)
				return
		var wall := _clamber_wall(space, s, ground)
		if wall.is_empty():
			s.clamber_lost += ALT_TICK
			if s.clamber_lost >= CLAMBER_LOST:
				_clamber_end(s)
			return
		s.clamber_lost = 0.0
		_clamber_take(s, wall)
		_clamber_extent(space, s)
		# Boden davor: unter der Mitte, sobald sie vor der Fassade hängt – solange sie oben ist, CLAMBER_FLOOR_OUT vor ihr
		if x > CLAMBER_SKIP:
			s.clamber_floor = center_top
		else:
			var front := s.clamber_p + s.clamber_n * CLAMBER_FLOOR_OUT
			s.clamber_floor = _top_at(space, front.x, front.z, from_y)
		return
	if s.stun > 0.0 or s.pull_time > 0.0:
		return
	if _clamber_up_check(s, space, center_top, ground):
		return   # C) AUFSTIEG: eine hohe Fassade voraus, und ihr Dach ist das Ziel
	if s.braced or s.alt_pref > s.pos.y - CLAMBER_START:
		return
	if edge_far < INF and center_top - edge_far > LEDGE_DROP:
		# A) Dachkante voraus – außer ihr Wegpunkt liegt auf diesem Dach (dann läuft sie nur bis zu ihm, nicht hinunter)
		if s.state == State.PATROL and s.has_goal \
				and absf(_top_at(space, s.goal.x, s.goal.z, from_y) - center_top) < 1.0:
			return
		var ahead := Vector3(s.heading.x, 0.0, s.heading.z).normalized()
		var beyond := Vector3(s.pos.x, center_top - CLAMBER_EDGE_DROP, s.pos.z) + ahead * CLAMBER_EDGE_LOOK
		var edge := _facade_hit(space, beyond, -ahead, CLAMBER_EDGE_LOOK + 1.0, ground)
		if not edge.is_empty() and (edge["normal"] as Vector3).dot(ahead) >= CLAMBER_FACE_COS \
				and absf(float(edge["top"]) - center_top) <= 1.0:   # die Kante DIESES Dachs, kein Aufbau, kein Nachbar
			# Unten muss Platz sein (Boden bis CLAMBER_LANDING vor der Fassade tief): In einer engen Gasse käme sie am
			# Wandfuß nicht frei – dort bleibt es beim gewohnten Sinken
			var en: Vector3 = edge["normal"]
			var ep: Vector3 = edge["pos"]
			var near := ep + en * CLAMBER_FLOOR_OUT
			var land := ep + en * CLAMBER_LANDING
			var floor_y := maxf(_top_at(space, near.x, near.z, from_y), _top_at(space, land.x, land.z, from_y))
			if center_top - floor_y > LEDGE_DROP and _bridge_lane_free(ep, en, floor_y, center_top):   # BRÜCKEN: nicht an ihr hinab
				_clamber_start(s, edge, floor_y)
		return
	# B) hoch in der Luft ohne Dach unter sich, und sie will nicht steigen: die nächste Fassade. Erst ab CLAMBER_START +
	# CLAMBER_LEVEL über der Gehhöhe (darunter sinkt sie einfach – eine gestreifte Dachecke gab sonst einen 3-m-Mini-
	# Abstieg) und nicht, solange sie noch steigt. Nutzer 06.10.: „die Spinne will aufs Dach, aber kurz davor kippt sie
	# wieder runter, und sie versucht es dann wieder“ – genau hier startete der Abstieg, auf dem letzten halben Meter vor der
	# Kante (die Wunschhöhe Dach + 2,62 war fast erreicht, „will steigen“ galt nicht mehr, und die Rundum-Strahlen fanden
	# die Fassade, an der sie gerade HINAUFkletterte). 8 von 8 Versuchen, an allen drei Dach-Wegpunkten.
	var alt: float = Config.SPIDER_ENGAGE_ALT if s.state == State.ENGAGE else Config.SPIDER_PATROL_ALT
	if s.pos.y - (center_top + alt) < CLAMBER_START + CLAMBER_LEVEL or s.alt_base + s.climb_bonus > s.pos.y + 0.5 \
			or s.vy > 0.3:
		return
	var moving := s.speed_goal > 0.05
	var course := Vector3(s.heading.x, 0.0, s.heading.z).normalized()
	# Strahlen CLAMBER_EDGE_DROP tiefer als bisher: Hängt sie auf Dachhöhe (+2,6) neben dem Haus, streiften sie in 3 m
	# Tiefe gerade die Dachkante, fanden etwas auf dem Dach – und die Wand ging nach 0,65 s verloren (Prüflauf 06.10.)
	var y := maxf(s.pos.y - CLAMBER_START - CLAMBER_EDGE_DROP, center_top + 1.5)
	var yaw_basis := Basis(Vector3.UP, s.yaw)
	var best := {}
	var best_d := INF
	for k in 8:
		var dir: Vector3 = yaw_basis * Vector3.FORWARD.rotated(Vector3.UP, float(k) * PI * 0.25)
		var hit := _facade_hit(space, Vector3(s.pos.x, y, s.pos.z), dir, CLAMBER_PROBE, ground)
		if hit.is_empty() or float(hit["top"]) < center_top + CLAMBER_START:
			continue
		var hp: Vector3 = hit["pos"]
		if not _bridge_lane_free(hp, hit["normal"], center_top, float(hit["top"])):
			continue   # BRÜCKEN: an dieser Wand hängt eine Brücke

		# ... nie an der Fassade, auf die sie zuläuft, oder deren Dach ihr Ziel ist: dort will sie HINAUF
		if (moving and (hit["normal"] as Vector3).dot(course) < -CLAMBER_FACE_COS) or _roof_goal(s, float(hit["top"]), hp, hit["normal"]):
			continue
		var d := _flat(hp, s.pos)
		if d < best_d:
			best_d = d
			best = hit
	if not best.is_empty():
		_clamber_start(s, best, center_top)


## Wandabstieg (up: AUFSTIEG) beginnen. Füße, die schon nah an ihrem neuen Zielpunkt stehen (_clamber_aim), gelten als
## richtig gesetzt; die anderen – die Vorderbeine, deren Ziel jetzt an der Fassade unter der Kante (beim Aufstieg: über
## dem Boden) liegt – greifen gleich um.
func _clamber_start(s: Spider, wall: Dictionary, floor_y: float, up := false) -> void:
	s.clamber = true
	s.clamber_up = up
	s.clamber_bump = 0.0
	s.clamber_lost = 0.0
	s.clamber_floor = floor_y
	s.climb_bonus = 0.0
	s.blocked_time = 0.0
	_clamber_take(s, wall)
	var space := _space()
	if up:
		# Kollisionsdach hinter der Kante: darüber muss die gewohnte Rumpfkugel frei sein, bevor sie wieder läuft. Und das
		# Ziel, für das sie hinaufsteigt (springt es weit weg, _up_abandoned). Zwischen zwei Fassaden gespreizt klettert
		# sie nicht – die Schlucht ist aus
		var inside: Vector3 = (wall["pos"] as Vector3) - (wall["normal"] as Vector3) * 1.5
		s.clamber_roof = s.clamber_top
		if space != null:
			s.clamber_roof = maxf(_top_at(space, inside.x, inside.z, s.clamber_top + PROBE_UP), s.clamber_top)
		s.clamber_goal = s.steer_goal
		_canyon_off(s)
	else:
		# unten angekommen nicht gleich wieder in derselben Straße als Schlucht hinauf (Nutzer 06.10.: „sie klettert hoch
		# und wieder runter, und wieder“) – der Bann fällt, sobald sie die Straße verlassen hat (_canyon)
		s.canyon_ban = true
		s.canyon_free = 0.0
	if space != null:
		_clamber_extent(space, s)   # vor den Zielpunkten unten: die messen sich an den Fassadenenden
	var yaw_basis := Basis(Vector3.UP, s.yaw)
	for leg: Leg in s.legs:
		if leg.planted:
			var aim := _clamber_aim(s, leg, yaw_basis, 0.0)
			if leg.foot.distance_to(aim) < STEP_DRIFT:
				leg.anchor = aim


func _clamber_take(s: Spider, wall: Dictionary) -> void:
	s.clamber_n = wall["normal"]
	s.clamber_p = wall["pos"]
	s.clamber_top = float(wall["top"])


func _clamber_end(s: Spider) -> void:
	s.clamber = false
	s.clamber_up = false
	s.clamber_bump = 0.0
	s.clamber_lost = 0.0
	s.clamber_low = 0.0
	s.clamber_hold = -INF
	s.clamber_ends = Vector2(-INF, INF)


## C) AUFSTIEG beginnen? (alle ALT_TICK, solange kein Wandabstieg läuft) Sie läuft auf eine Hausfassade zu – Strahl auf
## Rumpfhöhe entlang des Kurses, höchstens CLAMBER_UP_LOOK, ihr zugewandt (CLAMBER_FACE_COS) –, deren Dachkante mindestens
## CLAMBER_UP_RISE über dem Rumpf liegt, und sie WILL dort hinauf: Wegpunkt bzw. Rückenwache auf diesem Dach (_roof_goal),
## der Blick voraus hebt die Sollhöhe über die Kante, oder sie ist an der Wand festgefahren (BLOCK_CLIMB_AFTER). Nicht im
## Nahkampf-Anlauf (er steht auf ihrer Ebene) und nicht, solange der Wachhund sie auf der Straße hält.
func _clamber_up_check(s: Spider, space: PhysicsDirectSpaceState3D, center_top: float, ground: float) -> bool:
	if s.wd_lock > 0.0 or s.melee_mark != null or s.speed_goal <= 0.05:
		return false
	var course := Vector3(s.heading.x, 0.0, s.heading.z)
	if course.length_squared() < 0.0001:
		return false
	course = course.normalized()
	var wall := _facade_hit(space, s.pos, course, CLAMBER_UP_LOOK, ground)
	if wall.is_empty() or (wall["normal"] as Vector3).dot(course) > -CLAMBER_FACE_COS:
		return false
	var top: float = wall["top"]
	if top - s.pos.y < CLAMBER_UP_RISE:
		return false
	if not (_roof_goal(s, top, wall["pos"], wall["normal"]) or s.alt_base + s.climb_bonus >= top + 1.0
			or s.blocked_time > BLOCK_CLIMB_AFTER):
		return false
	# Die Rumpfmitte muss VOR dieser Fassade stehen (senkrechter Strahl trifft dieselbe Wand): An der Wand klettert sie nur
	# senkrecht zu ihr. Schräg auf eine Hausecke zu traf der Kursstrahl die Fassade, die Mitte stand aber neben ihr – die
	# Wand ging jede 0,65 s verloren, und der Aufstieg begann von vorn (Prüflauf 06.10., B006 aus der Schlucht)
	var n: Vector3 = wall["normal"]
	var square := _facade_hit(space, s.pos, -n, CLAMBER_UP_LOOK + 1.5, ground)
	if square.is_empty() or (square["normal"] as Vector3).dot(n) < 0.9:
		return false
	# BRÜCKEN (Kopf): neben einer Brückentür nicht die Fassade hinauf – die Beine stächen durch die Brücke
	if not _bridge_lane_free(square["pos"], n, center_top, top):
		return false
	_clamber_start(s, square, center_top, true)
	return true


## AUFSTIEG doch nicht mehr gewollt? Der Wachhund hält sie unten – oder ihr Ziel sprang weit weg (anderer Wegpunkt, Gefecht
## auf der Straße) UND der Kurs zeigt vom Haus weg. Ein Lenktakt, der kurz anders wählt, ändert nichts: Sie entscheidet
## einmal (Nutzer 06.10.: „sie klettert hoch und wieder runter, und wieder“).
func _up_abandoned(s: Spider) -> bool:
	# Schon über der Kante: oben fertig klettern (zwei Sekunden) und erst dann gewohnt weiter – kehrte sie hier um, sähe es
	# genau wie das alte „kurz davor kippt sie wieder runter“ aus
	if s.pos.y > s.clamber_top + 0.5:
		return false
	if s.wd_lock > 0.0:
		return true
	if s.speed_goal <= 0.05:
		return false
	return s.steer_goal.distance_to(s.clamber_goal) > CLAMBER_GOAL_MOVE and s.heading.dot(s.clamber_n) > CLAMBER_FACE_COS


## Liegt ihr Ziel auf dem Dach mit dieser Kante (top) nahe at? Streifengang: der Wegpunkt; Gefecht: der Feind der Rückenwache.
## Und HINTER dieser Fassade (n zeigt aus dem Haus heraus): Sonst galt auch die Wand eines gleich hohen Nachbarhauses über
## die Straße als Zieldach, Auslöser B nahm sie nicht, und sie sank frei vor ihr hinab statt an ihr hinunterzuklettern.
func _roof_goal(s: Spider, top: float, at: Vector3, n: Vector3) -> bool:
	var goal := Vector3.INF
	if s.state == State.PATROL and s.has_goal and s.goal.y > Terrain.ground_at(s.goal.x, s.goal.z) + ROOF_GOAL:
		goal = s.goal
	elif s.state == State.ENGAGE and s.top_threat != null and _target_ok(s.top_threat):
		goal = s.top_threat.global_position
	if goal == Vector3.INF:
		return false
	return absf(goal.y - top) < 1.5 and _flat(goal, at) < CLAMBER_ROOF_NEAR \
		and Vector3(goal.x - at.x, 0.0, goal.z - at.z).dot(n) < 1.0


## Die Fassade nachmessen: ein waagerechter Strahl von CLAMBER_RAY_OUT vor der Wandebene zurück auf sie, auf Höhe der
## Rumpfmitte (höchstens CLAMBER_EDGE_DROP unter der Dachkante – darüber träfe er nichts). Nur dieselbe Wand (Normale kaum
## gedreht): An einer Hausecke soll sie nicht plötzlich um 90° herumschwenken.
func _clamber_wall(space: PhysicsDirectSpaceState3D, s: Spider, ground: float) -> Dictionary:
	var n := s.clamber_n
	var on_plane := s.pos - n * (s.pos - s.clamber_p).dot(n)
	var from := Vector3(on_plane.x, minf(s.pos.y, s.clamber_top - CLAMBER_EDGE_DROP), on_plane.z) + n * CLAMBER_RAY_OUT
	var wall := _facade_hit(space, from, -n, CLAMBER_RAY_OUT + 1.5, ground)
	if wall.is_empty() or (wall["normal"] as Vector3).dot(n) < 0.9:
		return {}
	return wall


## Wie weit reicht die Fassade links und rechts der Rumpfmitte? Wandstrahlen im Abstand CLAMBER_EXTENT_STEP auf Höhe der
## Rumpfmitte (wie _clamber_wall), bis einer daneben geht oder eine andere Wand trifft: Dort ist die Hausecke. Ergebnis in
## s.clamber_ends (Lage entlang along = UP x Normale); ±INF, wo die Wand weiter reicht als der Fußring. _clamber_aim staucht
## damit den Ring, _clamber_spread rückt keinen Tritt über die Ecke hinaus (Prüflauf 06.10.: Beine griffen ins Leere).
func _clamber_extent(space: PhysicsDirectSpaceState3D, s: Spider) -> void:
	var n := s.clamber_n
	var along := Vector3.UP.cross(n)
	var on_plane := s.pos - n * (s.pos - s.clamber_p).dot(n)
	var base := Vector3(on_plane.x, minf(s.pos.y, s.clamber_top - CLAMBER_EDGE_DROP), on_plane.z)
	var center := base.dot(along)
	var ends := Vector2(-INF, INF)
	for side: float in [-1.0, 1.0]:
		var last := 0.0
		var k := CLAMBER_EXTENT_STEP
		while k <= FOOT_RING + CLAMBER_EXTENT_STEP:
			var from := base + along * (side * k) + n * CLAMBER_RAY_OUT
			var hit := _ray(space, from, from - n * (CLAMBER_RAY_OUT + 1.0), Config.LAYER_BUILDINGS, false)
			if hit.is_empty() or (hit["normal"] as Vector3).dot(n) < 0.9:
				break
			last = k
			k += CLAMBER_EXTENT_STEP
		if last <= FOOT_RING:
			if side < 0.0:
				ends.x = center - last
			else:
				ends.y = center + last
	s.clamber_ends = ends


## Waagerechter Strahl auf eine Hausfassade: {"pos", "normal" (waagerecht, zum Strahl hin), "top" (ihre Dachkante,
## _facade_top)} oder leer. Nur Häuser (wie die Schlucht): Laternen, Masten und Mauern sind keine Wand zum Hinunterklettern.
func _facade_hit(space: PhysicsDirectSpaceState3D, from: Vector3, dir: Vector3, length: float, ground: float) -> Dictionary:
	var hit := _ray(space, from, from + dir * length, Config.LAYER_BUILDINGS, false)
	if hit.is_empty():
		return {}
	var n: Vector3 = hit["normal"]
	if absf(n.y) >= WALL_NORMAL:
		return {}
	var flat_n := Vector3(n.x, 0.0, n.z).normalized()
	var p: Vector3 = hit["position"]
	var top := _facade_top(space, p, flat_n, hit.get("collider"), ground)
	if top == -INF:
		return {}
	return {"pos": p, "normal": flat_n, "top": top}


## 1 an der Wand, 0 aufgerichtet: Auf den letzten CLAMBER_LEVEL Metern über der Sollhöhe (Boden davor + Streifen- bzw.
## Gefechtshöhe) richtet sie sich auf.
func _clamber_level(s: Spider, y: float) -> float:
	var alt: float = Config.SPIDER_ENGAGE_ALT if s.state == State.ENGAGE else Config.SPIDER_PATROL_ALT
	var low := s.clamber_floor + alt
	return smoothstep(low + CLAMBER_LEVEL_LOW, low + CLAMBER_LEVEL, y)


## Ein Bild WANDABSTIEG (aus _move): setzt clamber_pitch (_tilt), clamber_radius (Kugelprüfung), clamber_hold (Mindesthöhe)
## und gibt die waagerechte Sollgeschwindigkeit zurück – nur senkrecht zur Fassade, auf den Wandabstand zu.
##   Kippen über die Kante: die Neigung ist der Winkel der Rumpfmitte um die Dachkante, atan2(Abstand vor der Wand +
##   CLAMBER_PIVOT, Höhe über der Kante) – auf dem Dach 0, ab knapp vor der Kante wachsend, an der Wand CLAMBER_PITCH.
##   Unten richtet sie sich auf (_clamber_level).
##   Wandabstand: so weit, wie der Panzer bei der gewünschten Neigung zur Wand reicht, + CLAMBER_GAP (hängend 1,35 m,
##   aufrecht ~3 m – dort sind Rumpfkugel und Höhenscheibe frei). Kippt sie unten zurück, darf die tatsächliche Neigung
##   nur so weit sinken, wie der Abstand schon Platz lässt (_clamber_min_pitch) – das Heck schwenkt nie in die Fassade.
##   Kugelprüfung: so groß, wie der gekippte Panzer zur nächsten Hauskante reicht (+ CLAMBER_MARGIN) – sie lässt den
##   Rumpf um die Dachkante rollen und dicht an die Wand, ohne dass der Panzer sie schneidet.
## Unten, aufrecht und frei von der Fassade endet der Abstieg hier (dann gilt wieder das gewohnte Laufen).
func _clamber_frame(s: Spider, delta: float) -> Vector3:
	var n := s.clamber_n
	var x := (s.pos - s.clamber_p).dot(n)
	var rise := s.pos.y - s.clamber_top
	var tip := clampf(atan2(x + CLAMBER_PIVOT, rise), 0.0, CLAMBER_PITCH)
	var lev := _clamber_level(s, s.pos.y)
	if s.alt_pref > s.clamber_top and not s.clamber_up:
		# sie will wieder über die Kante hinauf (Rückenwache): an der Wand bleiben, erst knapp unter der Sollhöhe aufrichten
		# – über der Kante, von wo sie danach aufs Dach tritt
		lev = smoothstep(CLAMBER_LEVEL_LOW, CLAMBER_LEVEL, s.alt_base - s.pos.y)
	var wish := minf(tip, CLAMBER_PITCH * lev)
	var long := _level_reach(s, n)
	var pitch := wish
	if rise < 0.0:
		pitch = maxf(pitch, _clamber_min_pitch(long, x))
	s.clamber_pitch = minf(pitch, CLAMBER_PITCH)
	# Frei heißt: auch die Höhenprobe der Scheibe zur Wand hin (DISK) liegt vor der Fassade – sonst höbe deren Dach sie
	# gleich wieder die Wand hinauf
	var clear := maxf(_sphere.radius, DISK)
	if s.clamber_up:
		return _clamber_up_frame(s, x, rise, wish, long, clear)
	if absf(s.pos.y - s.alt_base) <= CLAMBER_EXIT and s.up.angle_to(Vector3.UP) <= CLAMBER_EXIT_TILT and x >= clear + 0.15:
		_clamber_end(s)
		return Vector3.ZERO
	# Unten, aber nicht frei (eine Laterne vor der Wand hält die Kugelprüfung auf): nach CLAMBER_LOW_MAX trotzdem gewohnt
	# weiterlaufen, statt ewig gekippt am Wandfuß zu hängen
	s.clamber_low = s.clamber_low + delta if lev < 0.05 and s.alt_pref <= s.clamber_top else 0.0
	if s.clamber_low > CLAMBER_LOW_MAX:
		_clamber_end(s)
		return Vector3.ZERO
	if x < -CLAMBER_PIVOT:
		# noch auf dem Dach: gewohnt auf ihr Ziel zu, zur Kante hin langsamer (0,8 m/s je Meter, ~ACCEL). Liegt das Ziel
		# doch auf dem Dach, kommt sie dort an, und _clamber_update bricht ab – sie läuft nicht stur über die Kante
		s.clamber_radius = _sphere.radius
		s.clamber_hold = -INF
		return s.heading * minf(s.speed_goal, CLAMBER_PUSH + (-x - CLAMBER_PIVOT) * 0.8)
	var goal := maxf(_pitched_reach(long, wish) + CLAMBER_GAP, (clear + CLAMBER_GAP) * cos(wish))
	var toward := Vector3.UP
	if x > 0.0:
		toward = n if rise <= 0.0 else (n * x + Vector3.UP * rise).normalized()
	s.clamber_radius = minf(_sphere.radius, _body_reach(s, toward) + CLAMBER_MARGIN)
	s.clamber_hold = s.clamber_floor + _body_reach(s, Vector3.UP) + CLAMBER_HEAD if x > 0.0 else -INF
	return n * clampf((goal - x) * CLAMBER_GAIN, -CLAMBER_PUSH, CLAMBER_PUSH)


## Ein Bild AUFSTIEG (aus _clamber_frame, die Neigung ist schon gesetzt: unten richtet _clamber_level sie aus dem Stand an
## die Wand, an der Wand 85° Bauch zur Wand, Kopf oben – über der Kante rollt tip sie über die Lippe aufs Dach zurück).
##   Unter der Kante: den Wandabstand halten wie beim Abstieg (hängend 1,35 m, unten aufrecht ~3 m) und hinauf.
##   Über der Kante: aufs Dach schieben (CLAMBER_PUSH). Die Kugel (so groß, wie der gekippte Panzer zur Lippe reicht) hält
##   sie zurück, bis der Bauch frei über die Kante kommt – im Python-Nachbau ~1,8 m über ihr –, dann rollt sie hinüber,
##   während sie weiter auf Dach + 2,62 + MOUNT_LIFT steigt.
## Fertig, wenn die Mitte CLAMBER_PIVOT hinter der Kante steht, aufrecht, und die gewohnte Rumpfkugel frei ist – über dem
## Dach und neben allem, was darauf steht (sonst stäke sie nach dem Ende im Radarmast fest: Prüflauf 06.10., B007).
func _clamber_up_frame(s: Spider, x: float, rise: float, wish: float, long: float, clear: float) -> Vector3:
	var n := s.clamber_n
	# ... spätestens 3 m weiter auf dem Dach: dann übernimmt das gewohnte Laufen (es steigt selbst über Aufbauten)
	if x <= -CLAMBER_PIVOT - 3.0 or (x <= -CLAMBER_PIVOT and s.up.angle_to(Vector3.UP) <= CLAMBER_EXIT_TILT
			and s.pos.y >= s.clamber_roof + _sphere.radius + 0.05 and not _blocked_at(_space(), s.pos)):
		_clamber_end(s)
		return Vector3.ZERO
	var toward := Vector3.UP
	if x > 0.0:
		toward = n if rise <= 0.0 else (n * x + Vector3.UP * rise).normalized()
	s.clamber_radius = minf(_sphere.radius, _body_reach(s, toward) + CLAMBER_MARGIN)
	s.clamber_hold = s.clamber_floor + _body_reach(s, Vector3.UP) + CLAMBER_HEAD if x > 0.0 else -INF
	if rise < 0.0:
		var goal := maxf(_pitched_reach(long, wish) + CLAMBER_GAP, (clear + CLAMBER_GAP) * cos(wish))
		return n * clampf((goal - x) * CLAMBER_GAIN, -CLAMBER_PUSH, CLAMBER_PUSH)
	return -n * CLAMBER_PUSH


## Halbe Dicke des Panzer-Ellipsoids (BODY_HALF, so wie er gerade gegiert und gekippt steht) entlang dir (Einheitsvektor).
func _body_reach(s: Spider, dir: Vector3) -> float:
	var b := s.node.global_basis
	var h: Vector3 = SpiderModel.BODY_HALF
	return Vector3(h.x * b.x.normalized().dot(dir), h.y * b.y.normalized().dot(dir), h.z * b.z.normalized().dot(dir)).length()


## Waagerechte Ausdehnung des aufrechten Panzers zur Wand (n) – je nach Gieren 1,9 (quer) bis 2,6 m (Kopf voran).
func _level_reach(s: Spider, n: Vector3) -> float:
	var yaw_basis := Basis(Vector3.UP, s.yaw)
	var h: Vector3 = SpiderModel.BODY_HALF
	return Vector2(h.x * yaw_basis.x.dot(n), h.z * yaw_basis.z.dot(n)).length()


## ... und um pitch zur Wand gekippt (Kopf bzw. Heck schwenken weg, es bleibt die Rumpfhöhe).
static func _pitched_reach(long: float, pitch: float) -> float:
	return Vector2(long * cos(pitch), SpiderModel.BODY_HALF.y * sin(pitch)).length()


## Kleinste Neigung, bei der der Panzer x Meter vor der Fassade (minus CLAMBER_MARGIN) noch Platz hat.
static func _clamber_min_pitch(long: float, x: float) -> float:
	var hy: float = SpiderModel.BODY_HALF.y
	var room := x - CLAMBER_MARGIN
	if room <= hy:
		return CLAMBER_PITCH
	if room >= long:
		return 0.0
	return acos(clampf(sqrt((room * room - hy * hy) / maxf(long * long - hy * hy, 0.0001)), 0.0, 1.0))


## WANDABSTIEG: Zielpunkt eines Beins auf der „abgerollten“ Hausfläche – Dach, Fassade und Boden davor als EIN Band, auf
## das sich der Ruhering (FOOT_RING, nur gegiert) legt. u = Weg entlang des Bands ab der Dachkante (negativ: aufs Dach
## hinein, bis zur Fassadenhöhe: die Wand hinunter, darüber hinaus: auf den Boden vor ihr), t = entlang der Fassade.
## Die Rumpfmitte steht bei u = ihr Abstand vor der Kante (noch auf dem Dach), 0 (über der Kante: die Füße bleiben, der
## Rumpf rollt über sie) bzw. ihre Tiefe unter der Kante (an der Wand; beim Aufrichten unten zählt anteilig der Abstand vor
## der Wand auf dem Boden). So greifen auf dem Dach die Vorderbeine schon über die Kante die Wand hinunter, während die
## hinteren noch oben stehen; an der Wand halten die oberen Beine über, die unteren unter dem Rumpf (oben notfalls auf dem
## Dach hinter der Kante), unten treten die Vorderbeine auf den Boden. ahead: so viele Sekunden vorausgerechnet (PREDICT).
func _clamber_aim(s: Spider, leg: Leg, yaw_basis: Basis, ahead: float) -> Vector3:
	var n := s.clamber_n
	var along := Vector3.UP.cross(n)
	var c := s.pos + Vector3(s.vel.x, s.vy, s.vel.z) * ahead
	var x := (c - s.clamber_p).dot(n)
	var depth := maxf(s.clamber_top - s.clamber_floor, 0.0)
	var u_c := x
	if x > 0.0:
		u_c = maxf(s.clamber_top - c.y, 0.0) \
			+ (1.0 - _clamber_level(s, c.y)) * (x + c.y - s.clamber_floor) * minf(x, 1.0)
	var ring: Vector3 = yaw_basis * Vector3(sin(leg.angle), 0.0, -cos(leg.angle)) * FOOT_RING
	var u_off := ring.dot(n)
	var t_off := ring.dot(along)
	# Schmale Fassade (Prüflauf 06.10.: die mittleren Beine griffen über die Hausecken ins Leere und hingen): Der Ring wird
	# seitlich gestaucht, bis jeder Fuß CLAMBER_SIDE_MARGIN vor der Ecke bleibt – je Seite für sich, alle vier Beine im
	# selben Verhältnis (sie bleiben gefächert). Was seitlich fehlt, spreizt das Bein weiter hinauf bzw. hinunter (der Abstand
	# zur Mitte bleibt FOOT_RING): an einem schmalen Turm umgreift sie ihn wie einen Pfeiler, oben halten, unten tasten.
	var c_t := c.dot(along)
	var room := (s.clamber_ends.y - c_t) if t_off > 0.0 else (c_t - s.clamber_ends.x)
	var widest := FOOT_RING * CLAMBER_SIDE_SPAN
	if room - CLAMBER_SIDE_MARGIN < widest:
		var squeeze := clampf((room - CLAMBER_SIDE_MARGIN) / widest, CLAMBER_SQUEEZE_MIN, 1.0)
		t_off *= squeeze
		u_off = signf(u_off) * sqrt(maxf(FOOT_RING * FOOT_RING - t_off * t_off, u_off * u_off))
	var u := u_c + u_off
	var base := Vector3(s.clamber_p.x, 0.0, s.clamber_p.z) + along * ((c - s.clamber_p).dot(along) + t_off)
	if u < 0.0:
		return base + n * u + Vector3.UP * s.clamber_top
	if u <= depth:
		return base + n * WALL_OFFSET + Vector3.UP * (s.clamber_top - u)
	return base + n * (u - depth) + Vector3.UP * s.clamber_floor


## WANDABSTIEG: Tritt am Zielpunkt (_clamber_aim) – EIN Strahl je nach Fläche: aufs Dach und auf den Boden senkrecht, an
## die Fassade waagerecht von CLAMBER_RAY_OUT davor. Ein Dachtritt, den das Bein nur durch die Kante hindurch erreichte
## (Hüfte tief unter ihr), wird ein Wandtritt knapp unter der Kante; Wandtritte zu nah an der Hüfte rücken seitlich
## (_clamber_spread). Leer: _foothold sucht mit den gewohnten Strahlen weiter.
func _clamber_hold(s: Spider, leg: Leg, aim: Vector3, space: PhysicsDirectSpaceState3D) -> Dictionary:
	var n := s.clamber_n
	var x := (aim - s.clamber_p).dot(n)
	if x < -0.05:
		var roof := _clamber_check(s, leg, _accept(_ray(space, Vector3(aim.x, s.clamber_top + 2.0, aim.z),
			Vector3(aim.x, s.clamber_top - 2.0, aim.z), SOLID_MASK, false)), space)
		if not roof.is_empty():
			return roof
		# Stäche das Bein durch die Kante: auf die Lippe der Dachkante (Prüflauf 06.10.: sonst fand der hintere Fuß weder
		# hinten auf dem Dach noch an der Wand knapp unter der Kante einen Tritt, blieb stehen und stach bis 3,5 m ins Haus).
		# Die Sichel kommt dann von außen über die Kante – wie eine Spinne, die sich oben an der Brüstung festhält.
		if x < -CLAMBER_LIP:
			var lip := aim + n * (-CLAMBER_LIP - x)
			var edge := _clamber_check(s, leg, _accept(_ray(space, Vector3(lip.x, s.clamber_top + 2.0, lip.z),
				Vector3(lip.x, s.clamber_top - 2.0, lip.z), SOLID_MASK, false)), space)
			if not edge.is_empty():
				return edge
		aim += n * (WALL_OFFSET - x) + Vector3.DOWN * WALL_TOP_MARGIN   # statt dessen an die Fassade unter der Kante
	elif aim.y <= s.clamber_floor + 0.1:
		return _clamber_check(s, leg, _accept(_ray(space, Vector3(aim.x, s.clamber_floor + 2.5, aim.z),
			Vector3(aim.x, s.clamber_floor - 2.0, aim.z), SOLID_MASK, false)), space)
	aim = _clamber_spread(s, leg, aim)
	var on_wall := aim - n * (aim - s.clamber_p).dot(n)
	return _clamber_check(s, leg, _accept(_ray(space, on_wall + n * CLAMBER_RAY_OUT, on_wall - n, SOLID_MASK, false)),
		space)


## Taugt der Tritt? In Reichweite (PLANT_REACH), das Knie klappt nicht über den Rumpf (_folds), und weder Oberschenkel
## (Hüfte -> Knie) noch Sichel (Knie -> Fuß, bis CLAMBER_SHIN_SLACK vor dem Fuß) stecken im Haus – sonst stäche das Bein
## durch die Dachkante oder die Fassade.
func _clamber_check(s: Spider, leg: Leg, found: Dictionary, space: PhysicsDirectSpaceState3D) -> Dictionary:
	if found.is_empty():
		return {}
	var foot: Vector3 = found["pos"]
	var hip := leg.hip_w
	if foot.distance_to(hip) > SpiderModel.LEG_REACH * PLANT_REACH or _folds(s, leg, foot):
		return {}
	var knee := _knee(hip, foot, _leg_pole(s, leg))
	if not _ray(space, hip, knee, Config.LAYER_BUILDINGS, false).is_empty():
		return {}
	var shin := _ray(space, knee, foot, Config.LAYER_BUILDINGS, false)
	if not shin.is_empty() and (shin["position"] as Vector3).distance_to(foot) > CLAMBER_SHIN_SLACK:
		return {}
	return found


## Wandtritt mindestens CLAMBER_MIN_SPAN von der Hüfte: näher und dabei flach an der Wand klappte die IK das Knie über den
## Rumpf (unter sqrt(TIBIA² - FEMUR²) = 5,5 m mit den 12,8-m-Beinen). Dann rückt er entlang der Fassade von der Hüfte weg – das Bein spreizt
## sich zur Seite, statt einzuknicken (z. B. die oberen Beine knapp unter der Dachkante).
func _clamber_spread(s: Spider, leg: Leg, aim: Vector3) -> Vector3:
	var rel := aim - leg.hip_w
	if rel.length_squared() >= CLAMBER_MIN_SPAN * CLAMBER_MIN_SPAN:
		return aim
	var along := Vector3.UP.cross(s.clamber_n)
	var side := rel.dot(along)
	var rest := rel - along * side
	var need := sqrt(maxf(CLAMBER_MIN_SPAN * CLAMBER_MIN_SPAN - rest.length_squared(), 0.0))
	var away := signf(side)
	if absf(side) < 0.05:
		away = signf((leg.hip_w - s.pos).dot(along))
		if away == 0.0:
			away = float(leg.side)
	var pushed := aim + along * (away * need - side)
	# ... aber nie über die Hausecke hinaus (Prüflauf 06.10.: dort griff das Bein ins Leere). Reicht die Fassade seitlich
	# nicht, rückt der Tritt an der Ecke die Wand hinauf bzw. hinunter (weg von der Hüfte) – höchstens bis knapp unter die
	# Kante und nicht unter den Boden; was dann noch zu nah ist, verwirft _clamber_check (das Knie klappte).
	var t := pushed.dot(along)
	var lo := s.clamber_ends.x + CLAMBER_SIDE_MARGIN
	var hi := s.clamber_ends.y - CLAMBER_SIDE_MARGIN
	if lo > hi or (t >= lo and t <= hi):
		return pushed
	var clamped := pushed + along * (clampf(t, lo, hi) - t)
	var rel2 := clamped - leg.hip_w
	var flat2 := rel2 - Vector3.UP * rel2.y
	var rise := sqrt(maxf(CLAMBER_MIN_SPAN * CLAMBER_MIN_SPAN - flat2.length_squared(), 0.0))
	var up_down := signf(rel2.y) if absf(rel2.y) > 0.05 else signf(aim.y - s.pos.y)
	if up_down == 0.0:
		up_down = -1.0
	clamped.y = clampf(leg.hip_w.y + up_down * maxf(absf(rel2.y), rise), s.clamber_floor + 0.5,
		s.clamber_top - WALL_TOP_MARGIN)
	return clamped


## Kniepol wie _pose_legs und _folds: Rumpf-oben + waagerechte Hüftrichtung x POLE_OUT.
func _leg_pole(s: Spider, leg: Leg) -> Vector3:
	var body_up := s.node.global_basis.y.normalized() if is_instance_valid(s.node) else Vector3.UP
	var out := Vector3(leg.hip_w.x - s.pos.x, 0.0, leg.hip_w.z - s.pos.z)
	if out.length_squared() < 0.0001:
		return body_up
	return (body_up + out.normalized() * POLE_OUT).normalized()


# ==============================================================================
#  BEINE
# ==============================================================================

## Gang: Schritte animieren, hängende Beine neu suchen, Notschritte (Einsturz, überstreckt) sofort, sonst die Gruppen im
## Wechsel. Am Ende alle 16 Segmente stellen.
func _legs(s: Spider, delta: float, space: PhysicsDirectSpaceState3D) -> void:
	var xform := s.node.global_transform
	var yaw_basis := Basis(Vector3.UP, s.yaw)
	var reach: float = SpiderModel.LEG_REACH
	# Schritttempo: Laufen ODER Drehen – dreht sie auf der Stelle (1 rad/s), wandern die Idealpunkte am Ruhering (FOOT_RING) schneller
	# als beim Gehen; dann werden auch die Schritte kürzer
	var travel := maxf(Vector2(s.vel.x, s.vel.z).length(), absf(s.yaw_rate) * FOOT_RING * 0.5)
	if s.clamber:
		travel = maxf(travel, absf(s.vy))   # an der Wand zählt das Hinunterklettern
	var speed_factor := clampf(travel / Config.SPIDER_SPEED, STEP_SPEED_MIN, STEP_SPEED_MAX)
	var stunned := s.stun > 0.0
	var stepping := [0, 0]
	var want := [false, false]
	var soft := [false, false]
	var dip := 0.0
	# Schwarzes Loch: Ab PULL_SLIP verlieren die Füße den Halt (unten je Bein)
	var slip: Vector3 = s.pull_vel if s.pull_time > 0.0 and s.pull_vel.length() > PULL_SLIP else Vector3.ZERO
	for leg: Leg in s.legs:
		leg.hip_w = xform * leg.hip
		leg.ideal = _ideal(s, leg, yaw_basis)
		leg.search_cd -= delta
		if leg.striking:
			_advance_strike(s, leg, delta)   # Nahkampf: außerhalb des Gangs (_melee bricht ab, wenn sie gelähmt wird)
			continue
		if leg.stepping:
			if not stunned:
				_advance_step(leg, delta)
			if leg.stepping:
				stepping[leg.group] += 1
				dip += sin(PI * clampf(leg.t, 0.0, 1.0))
			continue
		if leg.hanging:
			if not stunned:
				_hang(s, leg, delta)
			if not stunned and leg.search_cd <= 0.0:
				_begin_step(s, leg, space, speed_factor, true)
				if leg.stepping:
					stepping[leg.group] += 1
			continue
		if slip != Vector3.ZERO and leg.planted:
			# SOG: Der stehende Fuß rutscht mit (an der Wand nur in der Wandebene) ...
			var slide := slip * (PULL_FOOT_SLIDE * delta)
			if leg.wall:
				slide -= leg.normal * slide.dot(leg.normal)
			leg.foot += slide
			# ... und setzt hastig nach, ohne auf die andere Gruppe zu warten (Notschritt; ohne Tritt hängt das Bein) – die
			# Beine scharren sichtbar
			if not stunned and leg.search_cd <= 0.0 and _drift(s, leg) > STEP_DRIFT * SOFT_DRIFT:
				_begin_step(s, leg, space, speed_factor, true)
				if leg.stepping:
					stepping[leg.group] += 1
				continue
		if stunned:
			continue
		var stretch := leg.foot.distance_to(leg.hip_w)
		var gone: bool = (leg.building != null and (leg.building.collapsing or leg.building.collapsed)) \
			or _support_gone(leg.collider)
		if gone or stretch > reach * EMERGENCY_REACH:
			# Notschritt: Haus stürzt ein oder das Bein reißt gleich – ohne auf die andere Gruppe zu warten
			if leg.search_cd <= 0.0 or gone:
				_begin_step(s, leg, space, speed_factor, true)
				if leg.stepping:
					stepping[leg.group] += 1
			continue
		var drift := _drift(s, leg)
		if drift > STEP_DRIFT or stretch > reach * REACH_STEP:
			want[leg.group] = true
		elif drift > STEP_DRIFT * SOFT_DRIFT:
			soft[leg.group] = true
	# Wechseltakt: Eine Gruppe hebt nur ab, wenn die andere steht. Die Gruppe, die „dran“ ist, geht schon bei halber
	# Drift – so bleibt der Rhythmus A, B, A, B, statt dass beide gleichzeitig fällig werden.
	# Sticht ein Fuß zu (_melee), hebt keine Gruppe ab: Es bleiben MELEE_MIN_PLANTED stehen (nur Notschritte gehen vor).
	if not stunned and s.strike_leg < 0:
		for k in 2:
			var g: int = s.next_group if k == 0 else 1 - s.next_group
			if stepping[1 - g] > 0:
				continue
			if not (want[g] or (soft[g] and s.next_group == g)):
				continue
			var started := 0
			for leg: Leg in s.legs:
				if leg.group != g or not leg.planted or leg.stepping or leg.search_cd > 0.0:
					continue
				var stretch2 := leg.foot.distance_to(leg.hip_w)
				if _drift(s, leg) < JOIN_DRIFT and stretch2 <= reach * REACH_STEP:
					continue
				_begin_step(s, leg, space, speed_factor, false)
				if leg.stepping:
					started += 1
			if started > 0:
				s.next_group = 1 - g
				break
	# Wippen: Hebt eine Gruppe ab, taucht der Panzer kurz ein
	var bob_goal := -BOB * clampf(dip / 4.0, 0.0, 1.0)
	s.bob = lerpf(s.bob, bob_goal, minf(1.0, 8.0 * delta))
	_pose_legs(s)


## Idealpunkt eines Beins (nur x/z): Rumpfmitte + Ruherichtung (nur gegiert) x FOOT_RING.
## SCHLUCHT (braced): Der Ruhering läge mitten über der Straße – die vorderen und hinteren Beine (3,4 m quer) griffen hoch
## oben ins Leere. Darum wandert der Idealpunkt jedes Beins, das zu einer Fassade zeigt, quer auf deren Ebene (CANYON_INSET
## dahinter): Die Fußsuche (_foothold: Strahl von der Hüfte) trifft so die Wand auf seiner Seite, alle acht Beine spreizen
## sich an beide Wände, auch wenn sie quer in der Schlucht steht.
## WANDABSTIEG: der Punkt auf Dach, Fassade oder Boden davor (3D, _clamber_aim) – der Ring über die Kante gelegt.
func _ideal(s: Spider, leg: Leg, yaw_basis: Basis) -> Vector3:
	if s.clamber:
		return _clamber_aim(s, leg, yaw_basis, 0.0)
	var dir := yaw_basis * Vector3(sin(leg.angle), 0.0, -cos(leg.angle))
	var p := Vector3(s.pos.x + dir.x * FOOT_RING, 0.0, s.pos.z + dir.z * FOOT_RING)
	if s.braced:
		var right := _toward_right(s, dir)
		var n := s.wall_r_n if right else s.wall_l_n
		if -dir.dot(n) > CANYON_LEG_COS:
			var wall := s.wall_r if right else s.wall_l
			p -= n * ((p - wall).dot(n) + CANYON_INSET)
			p.y = 0.0
	return p


## Wie weit ist der Idealpunkt seit dem Aufsetzen gewandert? Waagerecht plus das Steigen/Sinken des Rumpfs (an der Wand
## wandert der Idealpunkt waagerecht kaum – trotzdem muss sie nachgreifen).
func _drift(s: Spider, leg: Leg) -> float:
	if s.clamber:
		return leg.ideal.distance_to(leg.anchor)   # WANDABSTIEG: die Zielpunkte wandern die Fassade hinunter (3D)
	return Vector2(leg.ideal.x - leg.anchor.x, leg.ideal.z - leg.anchor.z).length() \
		+ absf(s.pos.y - leg.anchor_y) * VERTICAL_DRIFT


## Schritt beginnen: Tritt suchen (vorhergesagter Idealpunkt), dann im Bogen hinübersetzen. Ohne Tritt bleibt ein
## stehender Fuß stehen (nächster Versuch nach SEARCH_GAP) – nur ein Notschritt lässt los und das Bein hängt.
func _begin_step(s: Spider, leg: Leg, space: PhysicsDirectSpaceState3D, speed_factor: float, emergency: bool) -> void:
	leg.search_cd = SEARCH_GAP
	if space == null:
		return
	var aim := leg.ideal + Vector3(s.vel.x, 0.0, s.vel.z) * PREDICT
	aim.y = Terrain.ground_at(aim.x, aim.z)
	if s.clamber:
		aim = _clamber_aim(s, leg, Basis(Vector3.UP, s.yaw), PREDICT)   # dorthin, wo der Rumpf gleich hängt
	var found := _foothold(s, leg, aim, space)
	if found.is_empty():
		if emergency or leg.hanging:
			leg.planted = false
			leg.hanging = true
			leg.building = null
			leg.collider = null
			leg.wall = false
		return
	var to: Vector3 = found["pos"]
	if leg.planted and to.distance_to(leg.foot) < SAME_SPOT:
		# steht schon richtig: nur neu verankern, kein Schritt
		_plant(leg, found)
		leg.anchor = aim
		leg.anchor_y = s.pos.y
		return
	leg.from = leg.foot
	leg.from_n = Vector3.UP if leg.hanging else leg.normal
	leg.to = to
	leg.to_n = found["normal"]
	leg.to_building = found["building"]
	leg.to_collider = found.get("collider")
	leg.to_wall = bool(found["wall"])
	leg.t = 0.0
	leg.dur = STEP_TIME / maxf(speed_factor, 0.1)
	leg.lift = STEP_LIFT + STEP_LIFT_PER_M * leg.from.distance_to(leg.to)
	leg.stepping = true
	leg.planted = false
	leg.hanging = false
	leg.building = null
	leg.collider = null
	leg.wall = false
	leg.anchor = aim
	leg.anchor_y = s.pos.y + s.vy * PREDICT


## Ein Bild Schrittbogen: glatt hinüber, angehoben entlang der gemittelten Normalen von Start- und Zielfläche (von der
## Straße an die Wand hebt der Fuß schräg ab, nicht senkrecht durch das Gesims).
func _advance_step(leg: Leg, delta: float) -> void:
	leg.t += delta / maxf(leg.dur, 0.05)
	var k := minf(leg.t, 1.0)
	var e := k * k * (3.0 - 2.0 * k)
	var lift_dir := leg.from_n + leg.to_n
	lift_dir = lift_dir.normalized() if lift_dir.length_squared() > 0.01 else Vector3.UP
	leg.foot = leg.from.lerp(leg.to, e) + lift_dir * (leg.lift * sin(PI * k))
	if leg.t >= 1.0:
		leg.foot = leg.to
		leg.normal = leg.to_n
		leg.building = leg.to_building
		leg.collider = leg.to_collider
		leg.wall = leg.to_wall
		leg.stepping = false
		leg.planted = true
		leg.hanging = false


func _plant(leg: Leg, found: Dictionary) -> void:
	leg.foot = found["pos"]
	leg.normal = found["normal"]
	leg.building = found["building"]
	leg.collider = found.get("collider")
	leg.wall = bool(found["wall"])
	leg.planted = true
	leg.stepping = false
	leg.hanging = false


## Hängendes Bein: ausgestreckt Richtung Idealpunkt unter dem Rumpf, weich nachgeführt. Hängt sie hoch an einer Fassade
## (Wandfüße, Rumpf weit über dem Boden), liegt der Idealpunkt der wandseitigen Beine IN der Wand – dann tastet das Bein
## an der Wand entlang nach oben und ein Stück von ihr weg, statt die Sichel in die Fassade zu stechen.
func _hang(s: Spider, leg: Leg, delta: float) -> void:
	if s.clamber:
		# WANDABSTIEG: zum eigenen Zielpunkt (Dach, Fassade, Boden), CLAMBER_HANG_LIFT vor der Fläche – das Bein tastet an
		# der Wand entlang, statt in die Straße zu baumeln oder die Sichel in die Fassade zu stechen
		var aim := leg.ideal
		var lift := Vector3.UP
		if (aim - s.clamber_p).dot(s.clamber_n) > -0.05 and aim.y > s.clamber_floor + 0.1:
			lift = s.clamber_n
		var to := aim + lift * CLAMBER_HANG_LIFT - leg.hip_w
		var span := minf(SpiderModel.LEG_REACH * HANG_REACH, to.length())
		var spot := leg.hip_w + (to.normalized() if to.length_squared() > 0.0001 else s.clamber_n) * span
		leg.foot = leg.foot.lerp(spot, minf(1.0, HANG_RATE * delta))
		leg.normal = Vector3.UP
		return
	var goal := Vector3(leg.ideal.x, s.pos.y - Config.SPIDER_PATROL_ALT, leg.ideal.z)
	var length: float = SpiderModel.LEG_REACH * HANG_REACH
	if s.braced:
		# Schlucht: Der Idealpunkt liegt HINTER der Fassade – vor ihr tasten (CANYON_INSET davor, WALL_AIM_DROP unter der
		# Hüfte), nicht die Sichel durch die Wand stechen
		var right := _toward_right(s, Vector3(leg.ideal.x - s.pos.x, 0.0, leg.ideal.z - s.pos.z))
		var wn := s.wall_r_n if right else s.wall_l_n
		var wall := s.wall_r if right else s.wall_l
		goal -= wn * ((goal - wall).dot(wn) - CANYON_INSET)
		goal.y = leg.hip_w.y - WALL_AIM_DROP
		length = minf(length, goal.distance_to(leg.hip_w))
	var dir := goal - leg.hip_w
	var n := s.wall_normal
	if n != Vector3.ZERO and s.pos.y - Terrain.ground_at(s.pos.x, s.pos.z) > Config.SPIDER_PATROL_ALT + 2.0 \
			and Vector3(dir.x, 0.0, dir.z).dot(n) < 0.0:
		var out := Vector3(leg.hip_w.x - s.pos.x, 0.0, leg.hip_w.z - s.pos.z)
		var along := out - n * out.dot(n)   # Beinrichtung in der Wandebene
		dir = (along.normalized() * 0.6 if along.length_squared() > 0.0001 else Vector3.ZERO) \
			+ Vector3.UP * 0.7 + n * 0.35
	if dir.length_squared() < 0.01:
		dir = Vector3.DOWN
	var hang: Vector3 = leg.hip_w + dir.normalized() * length
	leg.foot = leg.foot.lerp(hang, minf(1.0, HANG_RATE * delta))
	leg.normal = Vector3.UP


## Tritt suchen, höchstens drei Strahlen. aim = vorhergesagter Idealpunkt, y = Boden dort.
##   1) senkrecht von über Hüfthöhe auf aim (hit_from_inside: Beginnt der Strahl IN einem Haus, ist die Normale null –
##      dann steht dort eine Fassade, weiter mit 2). Flach und in Reichweite: Dach oder Boden.
##   2) von der Hüfte Richtung aim (höchstens WALL_AIM_DROP tief, beim Steigen höher): Fassade -> Wandfuß; trifft er
##      eine flache Fläche (Dachkante, tieferes Nachbardach), ist auch das ein Tritt.
##   3) zur Kletterwand (gemittelte Normale der Wandfüße) bzw. schräg nach unten-außen unter die Hüfte; in der Schlucht
##      quer an die Fassade auf der Seite der Hüfte.
## Jeder Treffer, für den das Knie über den Rumpf nach innen klappen müsste (_folds), fällt durch zum nächsten Strahl.
func _foothold(s: Spider, leg: Leg, aim: Vector3, space: PhysicsDirectSpaceState3D) -> Dictionary:
	if s.clamber:
		# WANDABSTIEG: erst der Punkt auf der abgerollten Hausfläche, sonst die gewohnten Strahlen – aber auch die nie so,
		# dass Oberschenkel oder Sichel durch die Dachkante stäken
		var held_wall := _clamber_hold(s, leg, aim, space)
		if not held_wall.is_empty():
			return held_wall
		return _clamber_check(s, leg, _foothold_rays(s, leg, aim, space), space)
	return _foothold_rays(s, leg, aim, space)


## Die gewohnten drei Strahlen (siehe _foothold).
func _foothold_rays(s: Spider, leg: Leg, aim: Vector3, space: PhysicsDirectSpaceState3D) -> Dictionary:
	var hip := leg.hip_w
	var reach: float = SpiderModel.LEG_REACH
	var top := maxf(hip.y, aim.y) + 2.0
	# durch Brückendecks hindurch: auf eine Brücke tritt sie nie (Kopf BRÜCKEN)
	var hit := _ray_solid(space, Vector3(aim.x, top, aim.z), Vector3(aim.x, hip.y - reach, aim.z), SOLID_MASK, true)
	if not hit.is_empty():
		var n: Vector3 = hit["normal"]
		var p: Vector3 = hit["position"]
		if n != Vector3.ZERO and n.y > FLAT_NORMAL and p.distance_to(hip) <= reach * PLANT_REACH:
			var held := _flat_hold(p, n, hit.get("collider"))
			if not held.is_empty() and not _folds(s, leg, held["pos"]):
				return held
	var goal := Vector3(aim.x, maxf(aim.y, hip.y - WALL_AIM_DROP), aim.z)
	goal.y += clampf(s.vy, 0.0, Config.SPIDER_CLIMB) * CLIMB_REACH
	var dir := goal - hip
	if dir.length_squared() > 0.01:
		var found := _accept(_ray(space, hip, hip + dir.normalized() * reach * PLANT_REACH, SOLID_MASK, false))
		if not found.is_empty() and not _folds(s, leg, found["pos"]):
			return found
	var out := Vector3(hip.x - s.pos.x, 0.0, hip.z - s.pos.z)
	out = out.normalized() if out.length_squared() > 0.0001 else Vector3.ZERO
	var dir3: Vector3
	if s.braced:
		# Schlucht: quer an die Fassade auf der Seite der Hüfte, schräg hinunter
		dir3 = (-(s.wall_r_n if _toward_right(s, out) else s.wall_l_n) + Vector3.DOWN * 0.6).normalized()
	elif s.wall_normal != Vector3.ZERO:
		dir3 = (-s.wall_normal + out * 0.4 + Vector3.DOWN * 0.3).normalized()
	else:
		dir3 = (Vector3.DOWN + out * 0.35).normalized()
	var last := _accept(_ray(space, hip, hip + dir3 * reach * PLANT_REACH, SOLID_MASK, false))
	if not last.is_empty() and _folds(s, leg, last["pos"]):
		return {}
	return last


## Müsste das Knie für diesen Tritt nach INNEN klappen? Liegt der Fuß näher an der Hüfte als sqrt(TIBIA² - FEMUR²)
## (5,5 m mit den 12,8-m-Beinen, 6,4 m bei 14,8, 4,8 m bei 11,6) und dabei eher waagerecht (an der Fassade, an der sie klettert: ~1 m vor den vorderen Hüften), knickt die IK das
## Knie hinter die Hüfte – über den Rumpf auf die andere Seite, die Sichel stäke in der Wand. Kurze Tritte steil nach unten
## sind kein Problem: Dort steht das Knie hoch über der Hüfte. Gleicher Pol wie _pose_legs.
func _folds(s: Spider, leg: Leg, p: Vector3) -> bool:
	var hip := leg.hip_w
	var out := Vector3(hip.x - s.pos.x, 0.0, hip.z - s.pos.z)
	if out.length_squared() < 0.0001:
		return false
	out = out.normalized()
	var body_up := s.node.global_basis.y.normalized() if is_instance_valid(s.node) else Vector3.UP
	var knee := _knee(hip, p, (body_up + out * POLE_OUT).normalized())
	return (knee - hip).dot(out) < -FOLD_INBOARD


## Strahltreffer als Tritt annehmen: flach (Dach/Boden) oder Fassade; Unterseiten und Schrägen nicht.
func _accept(hit: Dictionary) -> Dictionary:
	if hit.is_empty():
		return {}
	var n: Vector3 = hit["normal"]
	var p: Vector3 = hit["position"]
	if n == Vector3.ZERO:
		return {}
	if n.y > FLAT_NORMAL:
		return _flat_hold(p, n, hit.get("collider"))
	if absf(n.y) < WALL_NORMAL:
		return _wall_hold(p, n, hit.get("collider"))
	return {}


## Fuß auf Dach oder Boden. Auf einem geschlossenen Hausdach liegt die sichtbare Dachplatte DECK_LIFT über dem
## Kollisionskörper – ohne den Zuschlag stünde die Spitze im Dach. Ein Haus, das gerade einstürzt, ist kein Tritt.
func _flat_hold(p: Vector3, n: Vector3, collider) -> Dictionary:
	if _is_bridge_body(collider):
		return {}   # auf eine Brücke tritt sie nie – die Sichel stäche durch die Glasröhre (Kopf BRÜCKEN)
	var building = _building_of(collider)
	if building != null and (building.collapsing or building.collapsed):
		return {}
	if building != null:
		var top: float = float(building.base.y) + float(building.size.y)
		if absf(p.y - float(building.roof_y)) < 0.1 or absf(p.y - top) < 0.1:
			p.y += DECK_LIFT
	return {"pos": p, "normal": n, "building": building, "wall": false, "collider": collider}


## Fuß an der Fassade: ein Stück davor (Balkone, Schilder, LED-Wände haben keine Kollision) und mindestens
## WALL_TOP_MARGIN unter der Dachkante (Kronen-Verkleidung der Türme hängt davor).
func _wall_hold(p: Vector3, n: Vector3, collider) -> Dictionary:
	if _is_bridge_body(collider):
		return {}   # Deckkante einer Brücke: kein Wandtritt (Kopf BRÜCKEN)
	var building = _building_of(collider)
	if building != null and (building.collapsing or building.collapsed):
		return {}
	var foot := p + Vector3(n.x, 0.0, n.z).normalized() * WALL_OFFSET
	if building != null:
		var roof: float = float(building.roof_y)
		var top := roof
		var bottom: float = float(building.base.y)
		if p.y > roof + 0.05:
			top = float(building.base.y) + float(building.size.y)   # Treffer am Aufbau (Staffelgeschoss)
			bottom = roof
		var limit := top - WALL_TOP_MARGIN
		if foot.y > limit and limit > bottom + 0.3:
			foot.y = limit
	return {"pos": foot, "normal": Vector3(n.x, 0.0, n.z).normalized(), "building": building, "wall": true,
		"collider": collider}


## Alle Beine stellen: Knie per Zwei-Gelenk-IK, Pol = Rumpf-oben + außen (Knie hoch über dem Rumpf), Segmente über
## SpiderModel.pose_segment. Hält nebenbei Hüfte/Knie/Spitze für die Trefferkapseln fest.
func _pose_legs(s: Spider) -> void:
	if not is_instance_valid(s.node):
		return
	var xform := s.node.global_transform
	var center := xform.origin
	var body_up := xform.basis.y.normalized()
	var tibia_len: float = SpiderModel.TIBIA_LEN
	for leg: Leg in s.legs:
		if leg.femur == null or leg.tibia == null or not is_instance_valid(leg.femur) or not is_instance_valid(leg.tibia):
			continue
		leg.hip_w = xform * leg.hip
		var out := Vector3(leg.hip_w.x - center.x, 0.0, leg.hip_w.z - center.z)
		if out.length_squared() < 0.0001:
			out = xform.basis.x * float(leg.side)
		var pole := (body_up + out.normalized() * POLE_OUT).normalized()
		# Stich: Pol = Richtung des geplanten Knies (_strike_path) – die IK findet genau dieses wieder, statt es unter der
		# Bauchmitte (fast singulär) neu und sprunghaft zu lösen
		var bend := pole
		if leg.striking and leg.strike_knee.distance_squared_to(leg.hip_w) > 0.01:
			bend = (leg.strike_knee - leg.hip_w).normalized()
		var knee := _knee(leg.hip_w, leg.foot, bend)
		var shin := leg.foot - knee
		leg.knee_w = knee
		leg.tip_w = knee + shin.normalized() * minf(shin.length(), tibia_len) if shin.length_squared() > 0.0001 else knee
		SpiderModel.pose_segment(leg.femur, leg.hip_w, knee, pole)
		var hint := pole
		if shin.length_squared() > 0.0001 and absf(shin.normalized().dot(pole)) > 0.95:
			hint = -xform.basis.z
		SpiderModel.pose_segment(leg.tibia, knee, leg.foot, hint)


## Zwei-Gelenk-IK (Oberschenkel FEMUR_LEN, Schiene TIBIA_LEN): Knie in der Ebene aus Hüfte-Fuß-Achse und Pol, zum Pol hin
## geknickt. Abstand wie spider_model.knee geklemmt; ist der Fuß außer Reichweite, zeigt die Schiene nur auf ihn.
static func _knee(hip: Vector3, foot: Vector3, pole: Vector3) -> Vector3:
	var a: float = SpiderModel.FEMUR_LEN
	var b: float = SpiderModel.TIBIA_LEN
	var span := foot - hip
	var raw := span.length()
	var axis := span / raw if raw > 0.001 else Vector3.DOWN
	var d := clampf(raw, absf(a - b) + 0.05, a + b - 0.05)
	var x := (a * a - b * b + d * d) / (2.0 * d)
	var h := sqrt(maxf(a * a - x * x, 0.0))
	var bend := pole - axis * pole.dot(axis)
	if bend.length_squared() < 0.000001:
		bend = axis.cross(Vector3.RIGHT)
		if bend.length_squared() < 0.000001:
			bend = axis.cross(Vector3.FORWARD)
	return hip + axis * x + bend.normalized() * h


func _planted_count(s: Spider) -> int:
	var count := 0
	for leg: Leg in s.legs:
		if leg.planted:
			count += 1
	return count


# ==============================================================================
#  NAHKAMPF
# ==============================================================================

## NAHKAMPF (jedes Bild, nur im Gefecht; Nutzer 05.10.: „die Spinne geht auch in den Nahkampf, und wenn sie über einem
## ist, schlägt sie mit ihren freien Füßen nach einem“): Steht ein Ziel (dieselben Feinde wie für die Kapseln: s.targets)
## unter oder neben ihr – höchstens SPIDER_MELEE_REACH waagerecht von der Rumpfmitte, nicht höher als der Rumpf, die Brust
## in Reichweite der Hüfte, keine Wand dazwischen –, sticht der stehende Fuß, dessen Hüfte ihm am nächsten ist. Nur einer
## zur Zeit und nur, wenn danach noch MELEE_MIN_PLANTED Füße stehen; abwechselnd Bein und Seite (MELEE_SAME_*).
## Gelähmt (Ion), im Sog eines Schwarzen Lochs oder außerhalb des Gefechts: kein Stich, ein laufender bricht ab (das Bein
## hängt und tritt neu auf). Schlafend oder sterbend kommt sie gar nicht hierher (_update), _end_combat bricht ab.
func _melee(s: Spider, delta: float, space: PhysicsDirectSpaceState3D) -> void:
	s.melee_cd = maxf(s.melee_cd - delta, 0.0)
	# ... und nicht kopfunter an der Wand (WANDABSTIEG): Ausholen und Stich sind für den aufrechten Rumpf gebaut
	var barred := s.state != State.ENGAGE or s.stun > 0.0 or s.pull_time > 0.0 or s.clamber
	if s.strike_leg >= 0:
		if barred:
			_strike_abort(s)
		return
	if barred or s.melee_cd > 0.0 or s.targets.is_empty() or _planted_count(s) <= MELEE_MIN_PLANTED:
		return
	var reach: float = SpiderModel.LEG_REACH * MELEE_LEG_REACH
	var now := Time.get_ticks_msec()
	var best_score := INF
	var best_leg := -1
	var best_target = null
	for t in s.targets:
		if not _target_ok(t) or _riding(t):
			continue
		var tp: Vector3 = t.global_position
		if tp.y >= s.pos.y + MELEE_ABOVE or _flat(tp, s.pos) > Config.SPIDER_MELEE_REACH:
			continue
		var chest := tp + Vector3.UP * MELEE_CHEST
		for i in s.legs.size():
			var leg: Leg = s.legs[i]
			if not leg.planted or now < leg.melee_block_ms or leg.hip_w.distance_to(chest) > reach:
				continue
			# Nur ein Bein, das ihn auch trifft (MELEE_SURE) und dessen Knie dafür außen bleibt (_folds): Steht er etwas
			# höher als ihr Boden (Stufe, Hang) dicht neben ihr, schöbe _strike_point den Punkt auf MELEE_MIN_SPAN, und die
			# IK klappte das Knie über den Panzer – der Oberschenkel führe durch den Rumpf. Ein anderes Bein erreicht ihn.
			var point := _strike_point(s, leg, t)
			if point.distance_to(_on_segment(point, tp, chest)) > Config.SPIDER_MELEE_HIT_RADIUS * MELEE_SURE \
					or _folds(s, leg, point):
				continue
			var score := _flat(leg.hip_w, tp)
			if i == s.strike_last:
				score += MELEE_SAME_LEG
			elif leg.side == s.strike_side:
				score += MELEE_SAME_SIDE
			if score < best_score:
				best_score = score
				best_leg = i
				best_target = t
	if best_leg < 0:
		return
	var striker: Leg = s.legs[best_leg]
	var feet: Vector3 = best_target.global_position
	# EIN Sichtstrahl von der Hüfte: keine Wand zwischen Fuß und Ziel (er steht hinter der Hauskante). Scheitert er oder
	# das Ausholen, setzt nur DIESES Bein aus (MELEE_BLOCK_MS) – im nächsten Bild versucht es das nächstbeste
	if not _ray(space, striker.hip_w, feet + Vector3.UP * MELEE_CHEST, Config.LAYER_BUILDINGS, false).is_empty():
		striker.melee_block_ms = now + MELEE_BLOCK_MS
		return
	# Ausholen nur dorthin, wo keine Fassade steht (neben einem Haus: etwas zur Seite gedreht)
	var open := false
	for turn: float in MELEE_COCK_TURNS:
		striker.strike_turn = turn
		if _ray(space, striker.hip_w, _strike_cock(s, striker), Config.LAYER_BUILDINGS, false).is_empty():
			open = true
			break
	if not open:
		striker.strike_turn = 0.0
		striker.melee_block_ms = now + MELEE_BLOCK_MS
		return
	_strike_begin(s, best_leg, best_target)


## Stich beginnen: Das Bein verlässt den Gang (zählt nicht mehr als stehend: _planted_count, _tilt, _move), das Servo
## surrt, Passanten fliehen, und auf einen Agenten zählt es als Angriff wie die Laser (Missionsalarm, HUD-Meldung).
func _strike_begin(s: Spider, index: int, target) -> void:
	var leg: Leg = s.legs[index]
	var feet: Vector3 = target.global_position
	leg.striking = true
	leg.strike_phase = 0
	leg.strike_t = 0.0
	leg.strike_from = leg.foot
	leg.strike_to = _strike_point(s, leg, target)
	leg.strike_floor = feet.y
	leg.planted = false
	leg.stepping = false
	leg.hanging = false
	leg.building = null
	leg.collider = null
	leg.wall = false
	s.strike_leg = index
	s.strike_target = target
	s.strike_last = index
	s.strike_side = leg.side
	var now := Time.get_ticks_msec()
	if _sfx != null and _sfx.has_method("play_file_at") and now - s.leg_ms >= MELEE_SOUND_MS:
		s.leg_ms = now
		_sfx.play_file_at(Config.SFX_SPIDER_LEG_PATH, leg.hip_w, 0.05, Config.SFX_SPIDER_LEG_DB, MELEE_WINDUP_PITCH)
	if s.alarm_cd <= 0.0 and _combat != null:
		s.alarm_cd = ALARM_GAP
		_combat._alarm(leg.hip_w, CombatScript.PANIC_RADIUS)
	if target.has_method("set_disguised"):
		_opened_fire(s, target, "ATTACKS")
	if net_bus != null: net_bus.call("spider_strike", s, index, leg.strike_to)   # Multiplayer Stufe 3b: SPIDER_STRIKE (Stichbild beim Mitspieler)


## Ein Bild Stich (_legs, statt Schritt): AUSHOLEN (SPIDER_MELEE_WINDUP, weich) vom Standpunkt zum Ausholpunkt – der
## Stichpunkt zielt dabei mit –, STICH (SPIDER_MELEE_STAB, beschleunigt) auf den eingefrorenen Stichpunkt, am Ende die
## Trefferprüfung (_strike_hit), ZURÜCK (SPIDER_MELEE_RECOVER) zum Ausholpunkt; dann hängt das Bein, und die gewohnte
## Fußsuche setzt es wieder auf. Ausholpunkt und Pfad werden jedes Bild neu aus der Hüfte gerechnet: Er läuft mit dem Rumpf.
func _advance_strike(s: Spider, leg: Leg, delta: float) -> void:
	leg.strike_t += delta
	var cock := _strike_cock(s, leg)
	match leg.strike_phase:
		0:
			var k := minf(leg.strike_t / maxf(Config.SPIDER_MELEE_WINDUP, 0.01), 1.0)
			var target = s.strike_target
			# Nur in der ersten Hälfte zielt sie mit (MELEE_AIM_UNTIL): Zielte sie bis zum Stich, liefe auch ein Rennender
			# (6 m/s x 0,12 s = 0,7 m) nie aus SPIDER_MELEE_HIT_RADIUS – die Warnung wäre keine. Ein Punkt, für den das
			# Knie über den Rumpf klappte (_folds), wird nicht übernommen.
			if k < MELEE_AIM_UNTIL and _target_ok(target) and not _riding(target):
				var feet: Vector3 = target.global_position
				var aim := _strike_point(s, leg, target)
				if not _folds(s, leg, aim):
					leg.strike_to = aim
					leg.strike_floor = feet.y
			leg.foot = _strike_path(s, leg, leg.strike_from, cock, k * k * (3.0 - 2.0 * k))
			if k >= 1.0:
				leg.strike_phase = 1
				leg.strike_t = 0.0
		1:
			var k1 := minf(leg.strike_t / maxf(Config.SPIDER_MELEE_STAB, 0.01), 1.0)
			leg.foot = _strike_path(s, leg, cock, leg.strike_to, k1 * k1)
			if k1 >= 1.0:
				_strike_hit(s, leg)
				leg.strike_phase = 2
				leg.strike_t = 0.0
		_:
			var k2 := minf(leg.strike_t / maxf(Config.SPIDER_MELEE_RECOVER, 0.01), 1.0)
			leg.foot = _strike_path(s, leg, leg.strike_to, cock, k2 * k2 * (3.0 - 2.0 * k2), true)
			if k2 >= 1.0:
				_strike_end(s, leg)


## Fußweg zwischen zwei Punkten, als DREHUNG: Knie (Oberschenkelrichtung um die Hüfte) und Sichel (Richtung um das Knie)
## werden je für sich gedreht, nicht der Fuß geradlinig geschoben. Geradlinig führte der Weg vom Ausholpunkt zum Ziel unter
## der Hüfte mitten durch den Bereich, in dem die IK das Knie nach innen über den Rumpf klappt (Fuß < 5,5 m von der
## Hüfte, eher waagerecht) – das Knie schnappte im Stich hin und her. So steht es fast still, und die Sichel schwingt.
## Beide Enden sind IK-Lösungen mit demselben Pol wie _pose_legs: _pose_legs findet unterwegs dieselben Knie wieder.
## Nie tiefer als das tiefere Ende: Schwingt das Knie beim Stich unter den Rumpf nach außen, während die Sichel durch die
## Senkrechte geht, läge die Spitze unterwegs sonst ~0,3 m in der Straße. Dann dreht die SICHEL um das Knie hoch (Länge
## bleibt) – den Fuß nur anzuheben schob ihn aus der Drehung, und neu gelöst schnappte das Knie unter der Bauchmitte (dort
## zeigt die Hüfte–Fuß-Achse fast gegen den Pol) im letzten Stichbild 3 m weit und schwang beim Zurückziehen wieder zurück.
## Das geplante Knie steht in leg.strike_knee; _pose_legs und _strike_tip stellen genau dieses.
func _strike_path(s: Spider, leg: Leg, from: Vector3, to: Vector3, e: float, knee_first := false) -> Vector3:
	var hip := leg.hip_w
	var pole := _strike_pole(s, leg)
	var a: float = SpiderModel.FEMUR_LEN
	var k0 := _knee(hip, from, pole)
	var k1 := _knee(hip, to, pole)
	var v0 := from - k0
	var v1 := to - k1
	var l0 := v0.length()
	var l1 := v1.length()
	if l0 < 0.001 or l1 < 0.001:
		var mid := from.lerp(to, e)
		leg.strike_knee = _knee(hip, mid, pole)
		return mid
	# Zurückziehen (knee_first): Das Knie hebt voraus (sqrt), sonst schleifte die Spitze ~0,2 s über die Straße, bevor sie abhebt
	var u := ((k0 - hip) / a).slerp((k1 - hip) / a, sqrt(e) if knee_first else e)
	var knee := hip + (u.normalized() if u.length_squared() > 0.000001 else Vector3.UP) * a
	var v := (v0 / l0).slerp(v1 / l1, e)
	var dir := v.normalized() if v.length_squared() > 0.000001 else Vector3.DOWN
	var length := lerpf(l0, l1, e)
	var low := minf(from.y, to.y)
	if knee.y + dir.y * length < low:
		var rise := clampf((low - knee.y) / length, -1.0, 1.0)
		var across := Vector3(dir.x, 0.0, dir.z)
		if across.length_squared() < 0.000001:
			across = Vector3(hip.x - s.pos.x, 0.0, hip.z - s.pos.z)
		across = across.normalized() if across.length_squared() > 0.000001 else Vector3.RIGHT * float(leg.side)
		dir = across * sqrt(1.0 - rise * rise) + Vector3.UP * rise
	leg.strike_knee = knee
	return knee + dir * length


## Kniepol wie _pose_legs: Rumpf-oben + Hüftrichtung (waagerecht) x POLE_OUT.
func _strike_pole(s: Spider, leg: Leg) -> Vector3:
	var frame := s.node.global_basis
	var out := Vector3(leg.hip_w.x - s.pos.x, 0.0, leg.hip_w.z - s.pos.z)
	if out.length_squared() < 0.0001:
		out = frame.x * float(leg.side)
	return (frame.y.normalized() + out.normalized() * POLE_OUT).normalized()


## Ausholpunkt: MELEE_COCK_OUT waagerecht vor der Hüfte (Hüftrichtung, um strike_turn gedreht), MELEE_COCK_UP darüber.
func _strike_cock(s: Spider, leg: Leg) -> Vector3:
	var out := Vector3(leg.hip_w.x - s.pos.x, 0.0, leg.hip_w.z - s.pos.z)
	out = out.normalized() if out.length_squared() > 0.0001 else Vector3.RIGHT * float(leg.side)
	if leg.strike_turn != 0.0:
		out = out.rotated(Vector3.UP, leg.strike_turn)
	return leg.hip_w + out * MELEE_COCK_OUT + s.node.global_basis.y.normalized() * MELEE_COCK_UP


## Stichpunkt: seine Füße + MELEE_AIM_Y (die Sichel fährt durch ihn hindurch bis auf den Boden), höchstens
## MELEE_STAB_REACH x Beinlänge weit. Zwei Grenzen für die IK mit dem gewohnten Pol (oben + außen):
##   - höchstens MELEE_INWARD innen (unter dem Rumpf) neben der Hüfte. Weiter innen zeigt die Hüfte–Fuß-Achse fast genau
##     gegen den Pol (bei ~1,2 m), das Knie kippt dann über den Rumpf und die Sichel stäke durch den Panzer. Bis dahin steht
##     das Knie weit außen, und die Sichel fährt schräg unter den Bauch. (Mit den 11,6-m-Beinen erreichte sie so noch die
##     Bauchmitte; die 14,8- und 12,8-m-Beine seit 06.10. lassen einen kleinen Fleck darunter frei, siehe MELEE_SURE.)
##   - mindestens MELEE_MIN_SPAN von der Hüfte: Darunter klemmt die IK, und die Sichel stäke über ihre Spitze hinaus im Boden.
##     Seit den längeren Beinen (06.10., MELEE_MIN_SPAN 2,95 bzw. jetzt 2,55 m) wird der Punkt dafür ENTLANG der Rumpfseite (quer zur
##     Hüftrichtung) verschoben, nicht weiter nach innen: Radial schob er ihn unter den Bauch, die 8,8-m-Sichel fuhr dann
##     schräg durch den Panzer (Python-Nachbau: 26 von 253 Zielfeldern).
func _strike_point(s: Spider, leg: Leg, target) -> Vector3:
	var feet: Vector3 = target.global_position
	var p := feet + Vector3.UP * MELEE_AIM_Y
	var hip := leg.hip_w
	var span := p - hip
	var out := Vector3(hip.x - s.pos.x, 0.0, hip.z - s.pos.z)
	out = out.normalized() if out.length_squared() > 0.0001 else Vector3.RIGHT * float(leg.side)
	var flat := Vector3(span.x, 0.0, span.z)
	var inward := -flat.dot(out)
	if inward > MELEE_INWARD:
		flat += out * (inward - MELEE_INWARD)
	var need := sqrt(maxf(MELEE_MIN_SPAN * MELEE_MIN_SPAN - span.y * span.y, 0.0))
	if flat.length() < need:
		var o := flat.dot(out)
		var side := flat - out * o
		if side.length_squared() < 0.0001:
			# genau auf der Hüftrichtung: zur Rumpfmitte hin entlang der Seite (vordere Hüften nach hinten, hintere nach vorn)
			side = Vector3(s.pos.x - hip.x, 0.0, s.pos.z - hip.z)
			side -= out * side.dot(out)
			if side.length_squared() < 0.0001:
				side = Vector3.UP.cross(out)
		flat = out * o + side.normalized() * sqrt(maxf(need * need - o * o, 0.0))
	p = Vector3(hip.x + flat.x, p.y, hip.z + flat.z)
	var reach: float = SpiderModel.LEG_REACH * MELEE_STAB_REACH
	if p.distance_to(hip) > reach:
		p = hip + (p - hip).normalized() * reach
	return p


## Wo die Sichelspitze wirklich ist (wie _pose_legs: das geplante Knie, Spitze höchstens TIBIA_LEN vom Knie).
func _strike_tip(leg: Leg) -> Vector3:
	var knee := leg.strike_knee
	var shin := leg.foot - knee
	if shin.length_squared() < 0.0001:
		return knee
	return knee + shin.normalized() * minf(shin.length(), SpiderModel.TIBIA_LEN)


## Ende des Stichs: Liegt die Spitze höchstens SPIDER_MELEE_HIT_RADIUS neben seinem Körper (Strecke Füße – Brust bzw.
## liegend knapp über dem Boden), trifft sie (_melee_damage). Sonst ist er ausgewichen: Die Sichel fährt in den Boden,
## Funken und ein Abpraller.
func _strike_hit(s: Spider, leg: Leg) -> void:
	if net_puppet:
		return   # Multiplayer Stufe 3b: Puppe beim Mitspieler – Treffer oder Fehlstich entscheidet der Host (Blut kommt als HIT/DEATH)
	var tip := _strike_tip(leg)
	var target = s.strike_target
	if _target_ok(target) and not _riding(target):
		var feet: Vector3 = target.global_position
		var tall := 1.8
		var height = target.get("body_height")
		if height != null:
			tall = float(height)
		var top := feet + Vector3.UP * (0.4 if target.get("is_down") == true else tall * 0.85)
		# ... und nur, wenn er nicht ins Haus getreten ist (Innenraum-Regel wie _sees) und keine Wand zwischen Hüfte und
		# ihm steht: Sonst träfe die Sichel durch die Fassade jemanden, der gerade durch die Tür ging
		if tip.distance_to(_on_segment(tip, feet, top)) <= Config.SPIDER_MELEE_HIT_RADIUS \
				and (_interiors == null or _interiors.visible_inside(target, null, 9999.0)) \
				and _ray(_space(), leg.hip_w, feet + Vector3.UP * MELEE_CHEST, Config.LAYER_BUILDINGS, false).is_empty():
			_melee_damage(s, target, tip)
			return
	var spark := tip
	if tip.y - leg.strike_floor < 1.0:
		spark.y = leg.strike_floor + 0.05
	Fx.sparks(self, spark, Color(1.0, 0.85, 0.5), 10, 5.0)
	if _combat != null:
		_combat._play(["ricochet", "ricochet_3"], spark, MELEE_MISS_DB)


## Treffer: SPIDER_MELEE_DAMAGE mit Umstoßen über den Personen-Schadenspfad von combat (wie _blast: erst die Trefferinfo
## „collapse“ – Ragdoll-Impuls, Rückstoß –, dann _damage_walker, Blut, beim Tod der Schwall). Voller Schaden auch auf
## Agenten (kein _blast_factor: Das ist eine Zwei-Tonnen-Klinge). Richtung: nach unten und von ihr weg.
## „collapse“ statt „blast“: Eine Explosion wirft die Ragdoll steil nach oben (gore: BLAST_LAUNCH_UP) – ein Stich von oben
## drückt den Körper weg und in die Straße.
func _melee_damage(s: Spider, walker, tip: Vector3) -> void:
	if _combat == null:
		return
	var feet: Vector3 = walker.global_position
	var chest := feet + Vector3.UP * 1.0
	var away := Vector3(feet.x - s.pos.x, 0.0, feet.z - s.pos.z)
	if away.length_squared() < 0.01:
		away = Vector3(tip.x - s.pos.x, 0.0, tip.z - s.pos.z)
	var dir := Vector3.DOWN
	if away.length_squared() > 0.0001:
		dir = (away.normalized() * MELEE_PUSH_FLAT + Vector3.DOWN).normalized()
	var amount: float = Config.SPIDER_MELEE_DAMAGE
	var was_dead: bool = walker.get("is_dead") == true
	if walker.has_method("set_last_hit"):
		walker.set_last_hit(amount, chest, "collapse")
	_combat._damage_walker(walker, amount, dir, true, s.node)
	_combat._bleed(walker, chest, dir, amount)
	if walker.get("is_dead") == true and not was_dead:
		_combat._death_blood(walker, chest, dir, amount)
	if _sfx != null and _sfx.has_method("play_file_at"):
		_sfx.play_file_at(Config.SFX_WEAPON_DROP, tip, 0.05, MELEE_HIT_DB, MELEE_HIT_PITCH)


## Stich zu Ende (oder abgebrochen): Das Bein hängt, die gewohnte Fußsuche (_legs: hängendes Bein) setzt es sofort wieder
## auf. Dann SPIDER_MELEE_COOLDOWN Pause.
func _strike_end(s: Spider, leg: Leg) -> void:
	leg.striking = false
	leg.hanging = true
	leg.search_cd = 0.0
	s.strike_leg = -1
	s.strike_target = null
	s.melee_cd = maxf(s.melee_cd, Config.SPIDER_MELEE_COOLDOWN)


func _strike_abort(s: Spider) -> void:
	if s.strike_leg >= 0 and s.strike_leg < s.legs.size():
		_strike_end(s, s.legs[s.strike_leg])
	s.strike_leg = -1
	s.strike_target = null


## Ziel zum Hinlaufen (_steer, Lenktakt): im Gefecht das nächste sichtbare Ziel auf ihrer Ebene (seine Füße höchstens
## MELEE_LEVEL über/unter ihrem Boden) in SPIDER_MELEE_APPROACH – wer schon angelaufen wird, bis MELEE_APPROACH_HOLD
## weiter. Hoch in der Schlucht (canyon_top) steigt sie dafür nicht herab: Dort sticht sie nur, was die Beine von oben
## erreichen (_melee). null = keins.
func _melee_approach(s: Spider):
	var best = null
	if s.state == State.ENGAGE and s.canyon_top == -INF:
		var level := s.pos.y - Config.SPIDER_ENGAGE_ALT   # worauf sie steht (Straße bzw. Dach)
		var best_d := INF
		for t in s.targets:
			if not _target_ok(t) or _riding(t):
				continue
			var tp: Vector3 = t.global_position
			if absf(tp.y - level) >= MELEE_LEVEL:
				continue
			var d := _flat(s.pos, tp)
			var limit: float = Config.SPIDER_MELEE_APPROACH + (MELEE_APPROACH_HOLD if t == s.melee_mark else 0.0)
			if d <= limit and d < best_d:
				best_d = d
				best = t
	s.melee_mark = best
	return best


## Nächster Punkt der Strecke a-b zu p.
static func _on_segment(p: Vector3, a: Vector3, b: Vector3) -> Vector3:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.000001), 0.0, 1.0)
	return a + ab * t


# ==============================================================================
#  LASERKAPSELN
# ==============================================================================

## Jede Kapsel für sich: schwenken, Feuerstoß/Pause, Schnellfeuer oder Ladeschuss (wie die Drohne, combat.choose_charge).
func _pods(s: Spider, delta: float) -> void:
	var engaged := s.state == State.ENGAGE and s.stun <= 0.0
	for pod: Pod in s.pods:
		if pod.pivot == null or not is_instance_valid(pod.pivot):
			continue
		pod.cooldown -= delta
		var target = pod.target if engaged else null
		if target != null and not _target_ok(target):
			pod.target = null
			target = null
		if target == null:
			_pod_charge_end(pod)
			_pod_idle(pod, delta)
			continue
		var aim := _aim_of(target)
		_point_pod(s, pod, aim, delta)
		pod.draw -= delta
		if pod.draw > 0.0:
			continue
		var muzzle := _muzzle_of(pod)
		var dist := muzzle.distance_to(aim)
		var reach := WeaponStats.range_with_height(_stats, muzzle, aim)
		if dist > reach:
			_pod_charge_end(pod)
			continue
		if pod.burst <= 0.0:
			pod.pause -= delta
			if pod.pause > 0.0:
				continue
			pod.burst = _rng.randf_range(BURST_TIME.x, BURST_TIME.y)
			# Sie entscheidet je Feuerstoß selbst: Impulse streuen oder einen dicken Schuss aufladen
			pod.charge_goal = _combat.choose_charge(_stats, dist, reach, _riding(target), pod.temper)
			if pod.charge_goal > 0.0:
				pod.burst = pod.charge_goal * float(_stats["charge"]["time"])
		pod.burst -= delta
		var released := pod.burst <= 0.0
		if released:
			pod.pause = _rng.randf_range(BURST_PAUSE.x, BURST_PAUSE.y)
		if pod.charge_goal > 0.0:
			_pod_charge(s, pod, muzzle, aim, target, delta, released)
			continue
		if pod.cooldown > 0.0:
			continue
		pod.cooldown = float(_stats["interval"])
		_pod_fire(s, pod, _stats, muzzle, aim, target)


## Ein Impuls (normal oder aufgeladen: stats ist dann die skalierte Kopie). Vorher die Schusslinie: steht ein Milizionär
## oder Polizist (Bund) bzw. dieselbe Missionsseite im Weg, oder liegt eine Wand davor, hält diese Kapsel.
func _pod_fire(s: Spider, _pod: Pod, stats: Dictionary, muzzle: Vector3, aim: Vector3, target) -> void:
	if not _clear_line(s, muzzle, aim, target):
		return
	var e := muzzle.distance_to(aim) * AIM_ERROR
	var goal := aim + Vector3(_rng.randf_range(-e, e), _rng.randf_range(-e, e) * 0.5, _rng.randf_range(-e, e))
	# Nie exakt lotrecht: combat._spread dreht um dir x UP – senkrecht wäre die Achse null
	if Vector2(goal.x - muzzle.x, goal.z - muzzle.z).length() < 0.05:
		goal.x += 0.06
	_combat._laser(s.node, stats, muzzle, goal)
	var now := Time.get_ticks_msec()
	if now - s.shot_ms >= SHOT_SOUND_MS:
		s.shot_ms = now
		_combat._play(stats.get("sounds", []), muzzle, SHOT_DB)
	if s.alarm_cd <= 0.0:
		s.alarm_cd = ALARM_GAP
		_combat._alarm(muzzle, CombatScript.PANIC_RADIUS)   # Passanten fliehen
	if target.has_method("set_disguised"):
		_opened_fire(s, target)


## Ladestoß einer Kapsel (Vorbild police_drones._charge_step): laden mit Leuchtkugel und Ladeton, beim Loslassen EIN dicker
## Impuls. Jede Kapsel hat ihre eigene Gun – vier Kugeln, nicht eine geteilte.
func _pod_charge(s: Spider, pod: Pod, muzzle: Vector3, aim: Vector3, target, delta: float, release: bool) -> void:
	if pod.gun == null:
		pod.gun = CombatScript.Gun.new()
	var gun = pod.gun
	if not release:
		if not gun.charging:
			gun.charging = true
			gun.charge = 0.0
			gun.charged_played = false
		gun.charge = minf(gun.charge + delta / maxf(float(_stats["charge"]["time"]), 0.1), 1.0)
		_combat._charge_feedback(gun, _stats, muzzle)
		return
	var level: float = gun.charge if gun.charging else 0.0
	var fire: bool = gun.charging and pod.cooldown <= 0.0
	_pod_charge_end(pod)
	if not fire:
		return
	pod.cooldown = float(_stats["interval"])
	_pod_fire(s, pod, _combat.scaled_shot(_stats, level), muzzle, aim, target)


func _pod_charge_end(pod: Pod) -> void:
	pod.charge_goal = 0.0
	if pod.gun != null and _combat != null and (pod.gun.charging or pod.gun.orb != null):
		_combat._charge_cancel(pod.gun)


## Freie Schusslinie? combat._trace mit der Spinne als Schützin (sie selbst wird übersprungen).
func _clear_line(s: Spider, muzzle: Vector3, aim: Vector3, target) -> bool:
	var to := aim - muzzle
	var d := to.length()
	if d < 0.1:
		return true
	var hit: Dictionary = _combat._trace(muzzle, to / d, d + 1.0, s.node)
	var walker = hit.get("walker")
	if walker != null:
		# BUND (Config.ALLIED_FACTIONS): auch kein Laser durch Polizisten hindurch (NpcCombat._allied)
		return walker == target or not NpcCombat._allied(walker, s.node)
	var car = hit.get("car")
	if car != null:
		# BUND: nicht durch einen Streifenwagen – außer, das Ziel sitzt selbst darin. Eine Missionsspinne gehört zu
		# ihrer Missionsseite, nicht zum Bund der Stadt.
		if car.type_name == "police" and s.team == "" and (target == null or not is_instance_valid(target) or target.get("in_vehicle") != car):
			return false
		return true
	return not (bool(hit.get("hit", false)) and float(hit.get("distance", d)) < d - 1.5)


## Kapsel auf einen Punkt richten (-Z = Lauf), weich nachgeführt. Up-Vektor = Rumpf-oben; zielt sie (fast) senkrecht
## daran entlang – ein Agent direkt unter dem Bauch –, nimmt sie die Rumpf-Vorwärtsachse (sonst bricht looking_at ab).
func _point_pod(s: Spider, pod: Pod, aim: Vector3, delta: float) -> void:
	var from: Vector3 = pod.pivot.global_position
	var dir := aim - from
	if dir.length_squared() < 0.01:
		return
	dir = dir.normalized()
	var frame := s.node.global_basis
	var up: Vector3 = frame.y.normalized()
	if absf(dir.dot(up)) > 0.97:
		up = -frame.z.normalized()
	var want := Quaternion(Basis.looking_at(dir, up))
	var cur := Quaternion(pod.pivot.global_basis.orthonormalized())
	pod.pivot.global_basis = Basis(cur.slerp(want, minf(1.0, POD_TRACK * delta)))


func _pod_idle(pod: Pod, delta: float) -> void:
	var cur := pod.pivot.quaternion
	if cur.is_equal_approx(pod.rest):
		return
	pod.pivot.quaternion = cur.slerp(pod.rest, minf(1.0, POD_REST * delta))


func _muzzle_of(pod: Pod) -> Vector3:
	if pod.muzzle != null and is_instance_valid(pod.muzzle):
		return pod.muzzle.global_position
	return pod.pivot.global_position


## Wohin auf ein Ziel geschossen wird: Insassen auf den Wagen, Liegende tief, sonst Brusthöhe.
func _aim_of(target) -> Vector3:
	if _riding(target):
		return _presence(target)
	var pos: Vector3 = target.global_position
	return pos + Vector3.UP * (0.4 if target.get("is_down") == true else 1.0)


## Feuereröffnung auf einen Agenten: Missionsalarm (spider_body.alarmed) und HUD-Meldung (je Agent höchstens alle 8 s).
## Ein Stich mit dem Fuß (_strike_begin) zählt genauso – nur mit verb "ATTACKS" (dieselbe Bremse je Agent).
func _opened_fire(s: Spider, agent, verb := "OPENS FIRE ON") -> void:
	var body_script := s.node as SpiderBody
	if body_script != null:
		body_script.alarmed = true
	if _banner == null:
		return
	var now := Time.get_ticks_msec()
	if now - int(_banner_ms.get(agent, -BANNER_MS * 2)) < BANNER_MS:
		return
	_banner_ms[agent] = now
	_banner.post_for(agent, "MILITIA SPIDER %s AGENT %d" % [verb, int(agent.number)], Notoriety.stage_color(2))   # Stufe 3: Besitzer


# ==============================================================================
#  TREFFER-RÜCKMELDUNG, GERÄUSCH, LICHT
# ==============================================================================

## Panzer: kurze weiß-gelbe Funken und ein Abpraller. Rücken (von oben): orange Funken, Lichtblitz, das rote Licht flammt
## auf – daran erkennt der Spieler, dass er die Schwachstelle trifft. Ionen: blaue Funken.
func _hit_feedback(s: Spider, kind: String, point: Vector3) -> void:
	var now := Time.get_ticks_msec()
	if kind == "flame":
		return   # die Flamme selbst ist Rückmeldung genug
	if kind == "top":
		s.weak_glow = 1.0
		if now - s.hit_ms >= HIT_EFFECT_MS:
			s.hit_ms = now
			Fx.sparks(self, point, Color(1.0, 0.45, 0.1), 14, 6.0)
		if now - s.flash_ms >= WEAK_FLASH_MS:
			s.flash_ms = now
			Fx.flash(self, point, Color(1.0, 0.4, 0.1), 3.0, 6.0, 0.18)
		return
	if kind == "crush":
		# Kern eines Schwarzen Lochs: violette Funken unter dem Bauch (dort reißt es), kein Abpraller
		if now - s.hit_ms >= HIT_EFFECT_MS:
			s.hit_ms = now
			Fx.sparks(self, belly_point(s), Color(0.8, 0.6, 1.0), 10, 5.0)
		return
	if now - s.hit_ms < HIT_EFFECT_MS:
		return
	s.hit_ms = now
	match kind:
		"ion":
			Fx.sparks(self, point, Color(0.45, 0.7, 1.0), 12, 5.0)
		"leg":
			Fx.sparks(self, point, Color(0.95, 0.92, 0.8), 4, 3.5)
		_:
			Fx.sparks(self, point, Color(1.0, 0.92, 0.6), 6, 4.5)
	if kind != "ion" and _combat != null and now - s.ricochet_ms >= RICOCHET_MS:
		s.ricochet_ms = now
		_combat._play(["ricochet", "ricochet_3"], point, -6.0)


## Gelähmt (Ion): bläuliche Funken am Rumpf, solange der Impuls nachwirkt.
func _stun_fx(s: Spider, delta: float) -> void:
	s.stun_fx -= delta
	if s.stun_fx > 0.0:
		return
	s.stun_fx = 0.2
	var half: Vector3 = SpiderModel.BODY_HALF
	var off := Vector3(_rng.randf_range(-1.0, 1.0) * half.x, _rng.randf_range(-0.8, 0.8) * half.y,
		_rng.randf_range(-1.0, 1.0) * half.z)
	Fx.sparks(self, s.node.global_transform * off, Color(0.45, 0.7, 1.0), 6, 3.0)


## Motorschleife: Lautstärke und Tonhöhe folgen dem Tempo (Laufen, Steigen, Schritte); steht sie, blendet die Schleife
## auf -40 dB aus und pausiert.
func _sound(s: Spider, delta: float) -> void:
	if s.motor == null or not is_instance_valid(s.motor):
		return
	var steps := 0
	for leg: Leg in s.legs:
		if leg.stepping:
			steps += 1
	var activity := maxf(Vector2(s.vel.x, s.vel.z).length() / Config.SPIDER_SPEED, absf(s.vy) / Config.SPIDER_CLIMB)
	activity = clampf(maxf(activity, float(steps) / 6.0), 0.0, 1.0)
	var want := lerpf(Config.SFX_SPIDER_IDLE_DB, Config.SFX_SPIDER_DB, activity)   # im Stand leises Leerlauf-Surren
	s.motor_db = move_toward(s.motor_db, want, 30.0 * delta)
	if s.motor_db <= -39.5:
		if not s.motor.stream_paused:
			s.motor.stream_paused = true
		return
	if s.motor.stream_paused:
		s.motor.stream_paused = false
	s.motor.volume_db = s.motor_db
	s.motor.pitch_scale = lerpf(0.78, 1.1, activity)


## Rotes Licht (hängt unter dem Bauch): flammt bei einem Treffer auf die Schwachstelle auf und klingt ab.
func _glow(s: Spider, delta: float) -> void:
	if s.belly_light == null or not is_instance_valid(s.belly_light):
		return
	s.weak_glow = maxf(s.weak_glow - 2.5 * delta, 0.0)
	var energy := s.belly_energy * (1.0 + 2.5 * s.weak_glow)
	if absf(s.belly_light.light_energy - energy) > 0.01:
		s.belly_light.light_energy = energy


# ==============================================================================
#  TOD
# ==============================================================================

func _start_death(s: Spider, agent) -> void:
	if s.state == State.DYING or s.state == State.DEAD:
		return
	s.state = State.DYING
	if net_bus != null: net_bus.call("spider_die", s)   # Multiplayer Stufe 3b: SPIDER_DIE (Sterbebild beim Mitspieler)
	if agent != null:
		s.culprit = agent
	var body_script := s.node as SpiderBody
	if body_script != null:
		body_script.is_dead = true
	_end_combat(s)
	s.asleep = false
	s.node.visible = true
	s.dying = DYING_TIME
	s.falling = false
	s.flash_at.clear()
	s.flash_at.append_array(DYING_FLASHES)
	var side := Vector3(_rng.randf_range(-1.0, 1.0), 0.0, _rng.randf_range(-1.0, 1.0))
	if s.clamber:
		side = s.clamber_n   # an der Wand getroffen: rücklings von ihr weg, nicht in die Fassade kippen
		s.clamber = false
		s.clamber_up = false
	s.lean = (Vector3.UP + (side.normalized() if side.length_squared() > 0.01 else Vector3.RIGHT) * 0.45).normalized()
	s.plume = Fx.smoke_plume(s.node, Vector3.ZERO, 1.3)   # am Knoten: fällt mit und qualmt am Wrack weiter
	var culprit = s.culprit
	if culprit != null and is_instance_valid(culprit) and _notoriety != null:
		_notoriety.report(culprit, EVENT_DESTROYED, s.pos, false, false)   # laut: rundum, kein Sichtkegel
	if _banner != null:
		_banner.post_for(null, "MILITIA SPIDER DESTROYED", Notoriety.stage_color(2))   # Multiplayer Stufe 3: Weltmeldung an alle
	# Milizionäre in der Nähe gehen auf den Schützen los
	if culprit != null and is_instance_valid(culprit) and _npc_combat != null and _crowd != null:
		for person in _crowd.awake:
			if person.role == Config.ROLE_SOLDIER and not person.is_dead and person.persuaded_by == null \
					and person.weapon_name != "" and _flat(person.global_position, s.pos) < HELP_RANGE:
				_npc_combat.provoke(person, culprit)


## Zusammenbrechen (DYING_TIME): Funken, kleine Explosionen, Füße rutschen nach außen, der Rumpf sackt. Danach freier Fall
## auf das, was darunter liegt (Dach oder Straße), die Beine schlaff gespreizt.
func _dying(s: Spider, delta: float, space: PhysicsDirectSpaceState3D) -> void:
	if s.motor != null and is_instance_valid(s.motor):
		s.motor.stream_paused = false
		s.motor.pitch_scale = maxf(s.motor.pitch_scale - 0.35 * delta, 0.45)
		s.motor.volume_db = move_toward(s.motor.volume_db, Config.SFX_SPIDER_DB, 20.0 * delta)
	var half: Vector3 = SpiderModel.BODY_HALF
	s.spark_cd -= delta
	if s.spark_cd <= 0.0:
		s.spark_cd = 0.09
		var off := Vector3(_rng.randf_range(-1.0, 1.0) * half.x, _rng.randf_range(-0.6, 0.6) * half.y,
			_rng.randf_range(-1.0, 1.0) * half.z)
		Fx.sparks(self, s.node.global_transform * off, Color(1.0, 0.6, 0.2), 8, 5.0)
	var center := s.pos
	if not s.falling:
		s.dying -= delta
		var elapsed := DYING_TIME - s.dying
		for k in s.flash_at.size():
			var at: float = s.flash_at[k]
			if at >= 0.0 and elapsed >= at:
				s.flash_at[k] = -1.0
				var off2 := Vector3(_rng.randf_range(-1.0, 1.0) * half.x, 0.0, _rng.randf_range(-1.0, 1.0) * half.z)
				var where: Vector3 = s.node.global_transform * off2
				Fx.flash(self, where, Color(1.0, 0.55, 0.2), 6.0, 10.0, 0.25)
				Fx.sparks(self, where, Color(1.0, 0.7, 0.3), 18, 7.0)
				if _combat != null:
					_combat._play(["lampost_blown"], where, -6.0)
		for leg: Leg in s.legs:
			if leg.hanging:
				# Hängende Beine sinken schlaff nach außen-unten (7 m vor, 1,4 m unter die Hüfte: Knie bleibt ≥ 2,3 m außen; mit
				# den 12,8-m-Beinen seit 06.10. abends, 8/1,5 bei 14,8 m – unter 5,5 m Hüfte–Fuß klappte das Knie) – auch ein im
				# Stich abgebrochenes, dessen Fuß sonst 1,6 s starr über der Hüfte stünde, während der Rumpf sackt
				var away := Vector3(leg.hip_w.x - center.x, 0.0, leg.hip_w.z - center.z)
				if away.length_squared() < 0.0001:
					away = Vector3.RIGHT * float(leg.side)
				var droop := leg.hip_w + away.normalized() * 7.0 + Vector3.DOWN * 1.4
				leg.foot = leg.foot.lerp(droop, minf(1.0, 2.5 * delta))
				continue
			var out := Vector3(leg.foot.x - center.x, 0.0, leg.foot.z - center.z)
			if out.length_squared() > 0.01:
				leg.foot += out.normalized() * BUCKLE_SLIDE * delta
		s.pos.y -= BUCKLE_SINK * delta
		if s.dying <= 0.0:
			s.falling = true
			s.fall_v = 0.0
	else:
		var was_y := s.pos.y
		s.fall_v += GRAVITY * delta
		s.pos.y -= s.fall_v * delta
		_bridge_crash(s, was_y)   # durch ein Brückendeck: es bricht (Kopf BRÜCKEN)
		s.floor_y = _floor_under(space, s.pos)
		for leg: Leg in s.legs:
			var out2 := Vector3(leg.hip_w.x - center.x, 0.0, leg.hip_w.z - center.z)
			if out2.length_squared() < 0.0001:
				out2 = Vector3.RIGHT * float(leg.side)
			var limp := center + out2.normalized() * LIMP_RING
			limp.y = s.floor_y + 0.25
			leg.foot = leg.foot.lerp(limp, minf(1.0, 2.5 * delta))
		if s.pos.y - REST_LIFT <= s.floor_y:
			_impact(s)
			return
	s.up = s.up.slerp(s.lean, minf(1.0, 0.9 * delta)).normalized()
	_apply_transform(s)
	_pose_legs(s)


## Aufschlag: Explosion, verkohltes Wrack (Panzer, Beine, Kapseln: ein dunkles Material, Augen und Bauchlicht aus),
## Feuer. Das Wrack bleibt als gewöhnlicher Knoten unter dem Verwalter liegen; die Spinne ist aus der Liste.
func _impact(s: Spider) -> void:
	s.pos.y = s.floor_y + REST_LIFT
	_apply_transform(s)
	var center := s.pos
	var xform := s.node.global_transform
	for leg: Leg in s.legs:
		leg.hip_w = xform * leg.hip
		var out := Vector3(leg.hip_w.x - center.x, 0.0, leg.hip_w.z - center.z)
		if out.length_squared() < 0.0001:
			out = Vector3.RIGHT * float(leg.side)
		var p := center + out.normalized() * LIMP_RING
		p.y = s.floor_y + 0.25
		leg.foot = p
	_pose_legs(s)
	s.state = State.DEAD
	_forget(s)
	if _combat != null:
		# Flächenschaden auch auf eigene Agenten: wer darunter steht, wenn sie fällt, merkt es
		_combat._explode(center, WRECK_BLAST, WRECK_DAMAGE, s.culprit, true, 1)
	_char(s)
	Fx.fire(self, Vector3(center.x, s.floor_y + 0.2, center.z), WRECK_FIRE, WRECK_FIRE_TIME, true)
	if s.plume != null and is_instance_valid(s.plume):
		var plume := s.plume
		var tween := plume.create_tween()
		tween.tween_interval(WRECK_SMOKE_TIME)
		tween.tween_callback(plume.set.bind("emitting", false))
		tween.tween_interval(6.0)
		tween.tween_callback(plume.queue_free)
	if s.motor != null and is_instance_valid(s.motor):
		s.motor.stop()
		s.motor.queue_free()
	s.motor = null


func _char(s: Spider) -> void:
	if _wreck_mat == null and _mats != null:
		_wreck_mat = _mats.make(Color(0.05, 0.05, 0.05), 0.9, 0.3)
	if _wreck_mat != null:
		for m in s.meshes:
			if m is MeshInstance3D and is_instance_valid(m):
				(m as MeshInstance3D).material_override = _wreck_mat
	for e in s.eyes:
		if e is Node3D and is_instance_valid(e):
			(e as Node3D).visible = false
	if s.belly_light != null and is_instance_valid(s.belly_light):
		s.belly_light.visible = false


func _forget(s: Spider) -> void:
	if net_bus != null and spiders.has(s): net_bus.call("spider_gone", s.net_id)   # Multiplayer Stufe 3b: SPIDER_GONE (Aufschlag, REMOVE, Knoten weg)
	spiders.erase(s)
	if is_instance_valid(s.node):
		_by_node.erase(s.node)
	else:
		for key in _by_node.keys():
			if _by_node[key] == s:
				_by_node.erase(key)


# ==============================================================================
#  TREFFERGEOMETRIE
# ==============================================================================

func _hittable(s: Spider) -> bool:
	return not s.asleep and (s.state == State.PATROL or s.state == State.ENGAGE) and is_instance_valid(s.node) \
		and s.node.visible


## Strahl gegen das Rumpf-Ellipsoid im Wurzelraum (Schräglage zählt). -1 = vorbei, sonst Abstand bis zur Haut.
func _hit_body(s: Spider, from: Vector3, dir: Vector3) -> float:
	var inv := s.node.global_transform.affine_inverse()
	var o: Vector3 = inv * from
	var d: Vector3 = inv.basis * dir
	var half: Vector3 = SpiderModel.BODY_HALF
	var os := Vector3(o.x / half.x, o.y / half.y, o.z / half.z)
	var ds := Vector3(d.x / half.x, d.y / half.y, d.z / half.z)
	var a := ds.dot(ds)
	if a < 0.000000001:
		return -1.0
	var b := 2.0 * os.dot(ds)
	var c := os.dot(os) - 1.0
	var disc := b * b - 4.0 * a * c
	if disc < 0.0:
		return -1.0
	var root := sqrt(disc)
	var t1 := (-b + root) / (2.0 * a)
	if t1 < 0.0:
		return -1.0
	return maxf((-b - root) / (2.0 * a), 0.0)


func _body_normal(s: Spider, p: Vector3) -> Vector3:
	var local := s.node.to_local(p)
	var half: Vector3 = SpiderModel.BODY_HALF
	var n := Vector3(local.x / (half.x * half.x), local.y / (half.y * half.y), local.z / (half.z * half.z))
	if n.length_squared() < 0.000000001:
		return Vector3.UP
	return (s.node.global_basis * n).normalized()


## Strahl (from, dir, bis max_t) gegen eine Kapsel a-b mit Radius r. -1 = vorbei, sonst Abstand bis zur Haut (genähert:
## nächster Punkt minus Sehnenhälfte – bei 0,3–0,4 m Radius genau genug).
static func _hit_capsule(from: Vector3, dir: Vector3, max_t: float, a: Vector3, b: Vector3, r: float) -> float:
	var q := from + dir * max_t
	var st := _closest_params(from, q, a, b)
	var on_ray := from.lerp(q, st.x)
	var on_axis := a.lerp(b, st.y)
	var gap := on_ray.distance_to(on_axis)
	if gap > r:
		return -1.0
	return maxf(st.x * max_t - sqrt(maxf(r * r - gap * gap, 0.0)), 0.0)


static func _capsule_normal(p: Vector3, a: Vector3, b: Vector3, dir: Vector3) -> Vector3:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.000001), 0.0, 1.0)
	var n := p - a.lerp(b, t)
	return n.normalized() if n.length_squared() > 0.000001 else -dir


## Parameter (s, t) der nächsten Punkte zweier Strecken p1-q1 und p2-q2 (Ericson, Real-Time Collision Detection 5.1.9).
static func _closest_params(p1: Vector3, q1: Vector3, p2: Vector3, q2: Vector3) -> Vector2:
	var d1 := q1 - p1
	var d2 := q2 - p2
	var r := p1 - p2
	var a := d1.dot(d1)
	var e := d2.dot(d2)
	var f := d2.dot(r)
	var eps := 0.000001
	if a <= eps and e <= eps:
		return Vector2.ZERO
	var s := 0.0
	var t := 0.0
	if a <= eps:
		t = clampf(f / e, 0.0, 1.0)
	else:
		var c := d1.dot(r)
		if e <= eps:
			s = clampf(-c / a, 0.0, 1.0)
		else:
			var b := d1.dot(d2)
			var denom := a * e - b * b
			s = clampf((b * f - c * e) / denom, 0.0, 1.0) if absf(denom) > eps else 0.0
			t = (b * s + f) / e
			if t < 0.0:
				t = 0.0
				s = clampf(-c / a, 0.0, 1.0)
			elif t > 1.0:
				t = 1.0
				s = clampf((b - c) / a, 0.0, 1.0)
	return Vector2(s, t)


# ==============================================================================
#  BRÜCKEN (Kopf BRÜCKEN)
# ==============================================================================

## Brücken der Stadt aus passages.gd (nur gelesen, Gruppe "passages"). Ganz neu gelesen nur beim ersten Blick, nach
## bridge_destroyed und wenn sich die Zahl der Durchgänge ändert (Editor) – das kostet ~1,2 ms für 78 Brücken (info() je
## Brücke, gemessen 21.10.); sonst höchstens alle BRIDGE_REFRESH_MS ein Blick auf passage_ids(). Gesprengte und mit ihrem
## Haus gefallene fehlen. Ohne passages (Editor, Tests): leer.
func _bridge_spans() -> Array:
	var now := Time.get_ticks_msec()
	if now - _bridges_ms < BRIDGE_REFRESH_MS:
		return _bridges
	_bridges_ms = now
	var passages = _passages_node()
	if passages == null:
		_bridges.clear()
		_bridges_count = -1
		return _bridges
	var ids: Array = passages.passage_ids()
	for id: String in _falling.keys():
		if now > int(_falling[id]["until"]):
			_falling.erase(id)   # Notbremse, falls ein Aufschlag nie gemeldet wird (zu kurze Hälfte)
			_bridges_dirty = true
	if ids.size() == _bridges_count and not _bridges_dirty:
		return _bridges
	_bridges_count = ids.size()
	_bridges_dirty = false
	_bridges.clear()
	for id in ids:
		var bs := _span_of(passages.info(id))
		if bs != null:
			_bridges.append(bs)
	for id: String in _falling:
		_bridges.append(_falling[id]["span"])
	return _bridges


## An passages.bridge_destroyed hängen (_process, höchstens einmal je BRIDGE_REFRESH_MS gesucht, bis es klappt) – auch wenn
## noch keine Spinne nach Brücken gefragt hat: Eine schlafende Spinne unter einer stürzenden Brücke stirbt genauso.
func _hook_bridges() -> void:
	if is_instance_valid(_bridges_hooked):
		return
	var now := Time.get_ticks_msec()
	if now - _hook_ms < BRIDGE_REFRESH_MS:
		return
	_hook_ms = now
	var passages = _passages_node()
	if passages == null or not passages.has_signal("bridge_destroyed"):
		return
	if not passages.is_connected("bridge_destroyed", _on_bridge_destroyed):
		passages.connect("bridge_destroyed", _on_bridge_destroyed)
	_bridges_hooked = passages


func _passages_node():
	if not is_inside_tree():
		return null
	var passages = get_tree().get_first_node_in_group("passages")
	if passages == null or not is_instance_valid(passages) or not passages.has_method("info") \
			or not passages.has_method("passage_ids"):
		return null
	return passages


## BridgeSpan aus passages.info(id); null = keine (stehende) Brücke. dead = auch gesprengte (für _on_bridge_destroyed).
static func _span_of(info: Dictionary, dead := false) -> BridgeSpan:
	if String(info.get("kind", "")) != "bridge":
		return null
	if not dead:
		if bool(info.get("destroyed", false)):
			return null
		var alive = info.get("alive", [true, true])
		if alive is Array and (alive as Array).size() >= 2 and not (bool(alive[0]) or bool(alive[1])):
			return null
	var pts = info.get("pts")
	if not (pts is PackedVector3Array) or (pts as PackedVector3Array).size() < 2:
		return null
	var a: Vector3 = pts[0]
	var b: Vector3 = pts[(pts as PackedVector3Array).size() - 1]
	var flat := Vector3(b.x - a.x, 0.0, b.z - a.z)
	var span := flat.length()
	if span < 0.2:
		return null
	var bs := BridgeSpan.new()
	bs.id = String(info.get("id", ""))
	bs.a = a
	bs.dir = flat / span
	bs.perp = Vector3(-bs.dir.z, 0.0, bs.dir.x)
	bs.span = span
	bs.hw = float(info.get("width", Config.PASSAGE_BRIDGE_WIDTH)) / 2.0 + SkybridgeKit.KERB
	bs.y_a = a.y
	bs.y_b = b.y
	var truss := SkybridgeKit.truss_depth(span)
	bs.under = SkybridgeKit.DECK_T + truss + (0.12 if truss > 0.0 else 0.0)   # Untergurt mit Leuchtlinie
	return bs


## BRÜCKE GESTÜRZT (passages.bridge_destroyed – gesprengt oder mit ihrem Haus; Nutzer 2026-10-21: „wenn eine brücke einstürzt
## und unter ihr was ist, ist das objekt sofort kaputt wie auto, spider, menschen“): Jede Spinne, deren Rumpf unter dem Deck
## steht (Rumpfmitte bis BRIDGE_BODY_GAP neben dem Deckrand, tiefer als das Deck), ist sofort zerstört – Zusammenbruch, Absturz,
## Wrack wie nach einem tödlichen Treffer. Danach die Brückenliste neu lesen.
## ABSTIMMUNG MIT passages.gd (Abnahme 2026-10-21): Meldet passages den Aufschlag selbst (Signal bridge_crushed – „UNTER DER BRÜCKE“:
## Spinnen, Autos, Menschen in der Säule einer Hälfte sterben beim AUFSCHLAG, über spiders.damage), tötet diese Liste NICHT schon hier,
## 2 s früher: Sonst explodierte die Spinne vor dem Deck, und ihre Todesexplosion riss Müll und Autos vor dem Aufschlag mit (gemessen
## B3, Hausfall). Stattdessen bleibt die stürzende Brücke bis zum Aufschlag beider Hälften eine DECKE (_falling): Die Spinne darunter
## klettert in der Zwischenzeit nicht durch das fallende Deck hinauf aus der Säule. Nur ohne diesen Weg tötet die Liste selbst.
func _on_bridge_destroyed(id: String) -> void:
	var span: BridgeSpan = null
	for b: BridgeSpan in _bridges:
		if b.id == id:
			span = b
			break
	var passages = _passages_node()
	if span == null and passages != null:
		span = _span_of(passages.info(id), true)
	_bridges_ms = -100000
	_bridges_dirty = true
	if span == null:
		return
	if passages != null and passages.has_signal("bridge_crushed"):
		_falling[id] = {"span": span, "left": 2, "until": Time.get_ticks_msec() + FALL_CEILING_MS}
		if not passages.is_connected("bridge_crushed", _on_bridge_crushed):
			passages.connect("bridge_crushed", _on_bridge_crushed)
		return
	for sp in spiders.duplicate():
		if sp.state == State.DYING or sp.state == State.DEAD or not is_instance_valid(sp.node):
			continue
		if _span_gap(span, sp.pos) > BRIDGE_BODY_GAP or _span_local(span, sp.pos).y >= 0.0:
			continue
		sp.health = 0.0
		_start_death(sp, null)


## passages.bridge_crushed: eine Hälfte liegt (wer darunter stand, ist schon tot). Nach der zweiten ist die Decke weg.
func _on_bridge_crushed(id: String, _half: int, _counts: Dictionary) -> void:
	if not _falling.has(id):
		return
	_falling[id]["left"] = int(_falling[id]["left"]) - 1
	if int(_falling[id]["left"]) <= 0:
		_falling.erase(id)
		_bridges_ms = -100000
		_bridges_dirty = true


## Punkt in Brückenkoordinaten: x längs ab Ende a, y über der Deckoberkante dort, z quer.
static func _span_local(b: BridgeSpan, p: Vector3) -> Vector3:
	var rel := p - b.a
	var along := rel.x * b.dir.x + rel.z * b.dir.z
	return Vector3(along, p.y - _span_deck(b, along), rel.x * b.perp.x + rel.z * b.perp.z)


## Deckoberkante bei along (die Enden dürfen bis 0,3 m verschieden hoch liegen).
static func _span_deck(b: BridgeSpan, along: float) -> float:
	return lerpf(b.y_a, b.y_b, clampf(along / b.span, 0.0, 1.0))


## Waagerechter Abstand von p zum Deckrechteck (0 = über oder unter dem Deck).
static func _span_gap(b: BridgeSpan, p: Vector3) -> float:
	var rel := p - b.a
	var along := rel.x * b.dir.x + rel.z * b.dir.z
	var side := rel.x * b.perp.x + rel.z * b.perp.z
	var da := maxf(maxf(-along, along - b.span), 0.0)
	var ds := maxf(absf(side) - b.hw, 0.0)
	return sqrt(da * da + ds * ds)


## Nächster Punkt des Decks (Oberkante) zu p.
static func _span_point(b: BridgeSpan, p: Vector3) -> Vector3:
	var rel := p - b.a
	var along := clampf(rel.x * b.dir.x + rel.z * b.dir.z, 0.0, b.span)
	var side := clampf(rel.x * b.perp.x + rel.z * b.perp.z, -b.hw, b.hw)
	var q := b.a + b.dir * along + b.perp * side
	q.y = _span_deck(b, along)
	return q


## Höhenband der Spinne bei Rumpfmitte y: x = unterster Punkt (worauf die Füße stehen – support; gespreizt in der Schlucht die
## Wandtritte, an der Wand die unteren Beine), y = oberster (Knie samt Nabe; an der Wand die oberen Beine).
static func _bridge_band(s: Spider, y: float, support: float) -> Vector2:
	if s.clamber:
		return Vector2(y - BRIDGE_CLAMBER_SPAN, y + BRIDGE_CLAMBER_SPAN)
	if s.braced:
		return Vector2(maxf(support, y - BRIDGE_BRACE_DROP), y + BRIDGE_TOP_RISE)
	return Vector2(minf(support, y), y + BRIDGE_TOP_RISE)


## Passt das Band an dieser Brücke (Deckoberkante deck)? Knie unter der Unterkante (samt Fachwerk) oder Füße über der Röhre.
static func _band_clear(b: BridgeSpan, deck: float, band: Vector2) -> bool:
	return band.y <= deck - b.under - BRIDGE_MARGIN or band.x >= deck + BRIDGE_TUBE + BRIDGE_MARGIN


## Höhentakt (_sample_altitude, nach der Sollhöhe): Brücken in Reichweite merken (bridge_near – nur dann prüft _move je Bild)
## und die Sollhöhe deckeln. Liegt ein Deck bis BRIDGE_FOOT + BRIDGE_LOOK von ihr und steht sie nicht auf einem Dach höher als
## die Röhre, müssen die Knie darunter: Oben in der Schlucht sinkt sie so VOR der Brücke (das Tempo fällt mit, DESCEND_*),
## geht darunter durch und steigt dahinter wieder. Passt sie gar nicht darunter, bleibt es bei floor_y (Gehhöhe, Dach): Dann
## hält _bridge_guard sie am Beinkreis an – die Brücke ist eine Sperre.
func _bridge_scan(s: Spider, support: float, floor_y: float) -> void:
	s.bridge_near.clear()
	s.bridge_cap = INF
	var spans := _bridge_spans()
	if spans.is_empty():
		return
	var reach := BRIDGE_FOOT + BRIDGE_LOOK
	var band := _bridge_band(s, s.pos.y, support)
	var rise := BRIDGE_CLAMBER_SPAN if s.clamber else BRIDGE_TOP_RISE
	for b: BridgeSpan in spans:
		var gap := _span_gap(b, s.pos)
		if gap > reach + 3.0:
			continue
		s.bridge_near.append(b)
		if gap > reach:
			continue
		var deck := _span_deck(b, _span_local(b, s.pos).x)
		if band.x >= deck + BRIDGE_TUBE + BRIDGE_MARGIN:
			continue   # sie steht auf einem Dach höher als die Röhre: darüber hinweg
		s.bridge_cap = minf(s.bridge_cap, deck - b.under - BRIDGE_MARGIN - rise)
	if s.bridge_cap < INF:
		s.bridge_cap = maxf(s.bridge_cap, floor_y)
		s.alt_base = minf(s.alt_base, s.bridge_cap)


## Je Bild (_move), nur mit Brücken in Reichweite: kein Schritt in eine Brücke hinein. Liegt ein Deck im Beinkreis der neuen
## Lage und passt das Höhenband weder darunter noch darüber (_band_clear), gilt die Brücke wie eine Wand: kein Schritt näher an
## ihr Deck (an ihr entlang gleiten, sonst stehen), unter ihr nicht höher, und der Rumpf nie von oben durch das Deck (bis
## BRIDGE_BODY_GAP am Deckrand nicht tiefer). Weg von ihr geht immer – wer schon drin steckt (Einsetzen, Sog), kommt heraus.
## Zählt NICHT als Blockade (blocked_time): Hochklettern hülfe hier nie. bridge_stop zählt mit, _move lässt neu lenken.
func _bridge_guard(s: Spider, cand: Vector3, space: PhysicsDirectSpaceState3D) -> Vector3:
	var out := cand
	var held := false
	for b: BridgeSpan in s.bridge_near:
		var gap_new := _span_gap(b, out)
		if gap_new > BRIDGE_FOOT:
			continue
		var deck := _span_deck(b, _span_local(b, out).x)
		if _band_clear(b, deck, _bridge_band(s, out.y, s.under_top)):
			continue
		var gap_old := _span_gap(b, s.pos)
		if gap_new < gap_old - 0.001:
			held = true
			var slid := false
			for slide: Vector3 in [Vector3(out.x, out.y, s.pos.z), Vector3(s.pos.x, out.y, out.z)]:
				if Vector2(slide.x - s.pos.x, slide.z - s.pos.z).length_squared() > 1e-10 \
						and _span_gap(b, slide) >= gap_old - 0.001 and not _blocked_at(space, slide):
					out = slide
					slid = true
					break
			if not slid:
				out = Vector3(s.pos.x, out.y, s.pos.z)
		if s.pos.y < deck:
			if out.y > s.pos.y:
				out.y = s.pos.y   # unter ihr: nicht höher
				held = true
		elif out.y < s.pos.y and gap_new <= BRIDGE_BODY_GAP:
			out.y = s.pos.y   # über ihr: der Rumpf nie durch das Deck
			held = true
	if held and out.y != cand.y:
		s.vy = 0.0
	if held:
		s.bridge_stop += get_process_delta_time()
	else:
		s.bridge_stop = 0.0
	return out


## Brücken bis radius (waagerecht) um p – Vorauswahl für Lenkung und Abstandsring.
func _bridges_around(p: Vector3, radius: float) -> Array:
	var out: Array = []
	for b: BridgeSpan in _bridge_spans():
		if _span_gap(b, p) <= radius:
			out.append(b)
	return out


## Lenkung, Abstandsring, Umherstreifen: Wäre die Spinne bei p in einer Brückensperre? Sie ginge dort auf Gehhöhe über support
## (Boden oder Dach bei p): Sperre, wenn ein Deck im Beinkreis die Knie nicht darunter lässt und support nicht höher als die
## Röhre ist. Mit s: Steht sie gerade höher als das Deck (Dach daneben, nicht gespreizt), ist auch eine Brücke, unter die sie
## passte, eine Sperre – hinunter ginge es dort nur durch das Deck (in der Schlucht dagegen sinkt sie vor der Brücke).
func _bridge_barrier(s: Spider, p: Vector3, support: float, spans: Array) -> bool:
	for b: BridgeSpan in spans:
		if _span_gap(b, p) > BRIDGE_FOOT:
			continue
		var deck := _span_deck(b, _span_local(b, p).x)
		if support >= deck + BRIDGE_TUBE + BRIDGE_MARGIN:
			continue
		if support + Config.SPIDER_PATROL_ALT + BRIDGE_TOP_RISE > deck - b.under - BRIDGE_MARGIN:
			return true
		if s != null and not s.braced and s.pos.y - SpiderModel.BODY_HALF.y > deck:
			return true
	return false


## Lenkung: Hängt am Kletterweg von a nach b (dort steigt es von y_lo auf das Dach y_hi) eine Brücke im Beinkreis? Dann käme sie
## dort nicht hinauf (_bridge_guard hielte sie unter dem Deck an der Wand fest) – der Kurs zählt als Sperre.
func _bridge_on_climb(a: Vector3, b: Vector3, y_lo: float, y_hi: float, spans: Array) -> bool:
	var steps := maxi(int(ceil(_flat(a, b) / BRIDGE_CLIMB_STEP)), 1)
	for k in range(1, steps + 1):
		var q := a.lerp(b, float(k) / float(steps))
		for bs: BridgeSpan in spans:
			if _span_gap(bs, q) > BRIDGE_FOOT:
				continue
			var deck := _span_deck(bs, _span_local(bs, q).x)
			if deck - bs.under - BRIDGE_MARGIN < y_hi + Config.SPIDER_PATROL_ALT + BRIDGE_TOP_RISE 					and deck + BRIDGE_TUBE + BRIDGE_MARGIN > y_lo:
				return true
	return false


## Kletterbahn frei? (Aufstieg bzw. Wandabstieg an der Fassade bei p, Normale n, von y_lo bis zur Kante y_hi) Keine Brücke bis
## BRIDGE_LANE neben der Bahn, deren Deck samt Röhre im Bereich der Beine hängt – sonst stächen die Beine an der Wand durch sie
## hindurch. Brücken hängen an den Fassaden ihrer Häuser: Neben einer Brückentür klettert sie nicht, sie nimmt eine andere Wand.
func _bridge_lane_free(p: Vector3, n: Vector3, y_lo: float, y_hi: float) -> bool:
	var c := p + Vector3(n.x, 0.0, n.z) * 1.5
	for b: BridgeSpan in _bridge_spans():
		if _span_gap(b, c) > BRIDGE_LANE:
			continue
		var deck := _span_deck(b, _span_local(b, c).x)
		if deck - b.under - BRIDGE_MARGIN > y_hi + Config.SPIDER_PATROL_ALT + BRIDGE_CLAMBER_SPAN \
				or deck + BRIDGE_TUBE + BRIDGE_MARGIN < y_lo:
			continue
		return false
	return true


## Steht p auf einer Brücke (im Deckrechteck, Füße höchstens BRIDGE_ON_DECK über bzw. unter dem Deck)?
func _on_bridge(p: Vector3) -> bool:
	for b: BridgeSpan in _bridge_spans():
		if _span_gap(b, p) <= 0.3 and absf(_span_local(b, p).y) <= BRIDGE_ON_DECK:
			return true
	return false


## WRACK im freien Fall (_dying): Fällt der Rumpf von oben durch die Ebene eines Decks, solange er bis BRIDGE_BODY_GAP an ihm
## steht, bricht die Brücke (passages.blast, BRIDGE_CRASH_DAMAGE: ganze Brücke, wer darauf steht, stürzt mit) – das Wrack fällt
## weiter bis auf Straße oder Dach (_floor_under sieht keine Brücken). Je Brücke einmal.
func _bridge_crash(s: Spider, was_y: float) -> void:
	var low: float = SpiderModel.BODY_HALF.y
	for b: BridgeSpan in _bridge_spans():
		if s.bridge_crashed.has(b.id) or _span_gap(b, s.pos) > BRIDGE_BODY_GAP:
			continue
		var deck := _span_deck(b, _span_local(b, s.pos).x)
		if was_y - low < deck - 0.3 or s.pos.y - low >= deck:
			continue
		s.bridge_crashed.append(b.id)
		var passages = _passages_node()
		if passages != null and passages.has_method("blast"):
			passages.blast(_span_point(b, s.pos), 1.0, BRIDGE_CRASH_DAMAGE)


## Wie _ray, aber durch Brückendecks hindurch (Kopf BRÜCKEN): Höhenproben und Fußsuche sehen sie nie als Dach. Trifft der Strahl
## eine Brückenhälfte, läuft er an ihr vorbei weiter (höchstens BRIDGE_SKIP übereinander, dann: kein Treffer).
func _ray_solid(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3, mask: int, inside: bool) -> Dictionary:
	var hit := _ray(space, from, to, mask, inside)
	if hit.is_empty() or not _is_bridge_body(hit.get("collider")):
		return hit
	var skip: Array[RID] = []
	for k in BRIDGE_SKIP:
		skip.append(hit["rid"])
		_ray_q.exclude = skip
		hit = space.intersect_ray(_ray_q)
		if hit.is_empty() or not _is_bridge_body(hit.get("collider")):
			_ray_q.exclude = _no_exclude
			return hit
	_ray_q.exclude = _no_exclude
	return {}


## Ist dieser Kollisionskörper eine Brückenhälfte (skybridge_kit: Meta "bridge"; passages.gd: "passage" + Name BridgeHalf…)?
static func _is_bridge_body(c) -> bool:
	if c == null or not is_instance_valid(c) or not (c is Node):
		return false
	var node := c as Node
	return node.has_meta("bridge") or (node.has_meta("passage") and String(node.name).begins_with("BridgeHalf"))


# ==============================================================================
#  HILFEN
# ==============================================================================

func _space() -> PhysicsDirectSpaceState3D:
	if not is_inside_tree():
		return null
	var world := get_world_3d()
	return world.direct_space_state if world != null else null


## EIN wiederverwendeter Strahl (wie walker._guard_query): nur die Felder werden je Aufruf gesetzt.
func _ray(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3, mask: int, inside: bool) -> Dictionary:
	if space == null:
		return {}
	_ray_q.from = from
	_ray_q.to = to
	_ray_q.collision_mask = mask
	_ray_q.hit_from_inside = inside
	return space.intersect_ray(_ray_q)


## Steckt die Rumpfkugel (BODY_HALF.x + 0,6) an dieser Stelle in einem Gebäude? radius > 0: eine andere Kugel (WANDABSTIEG:
## so groß, wie der gekippte Panzer zur Wand reicht) – ihr Radius wird nur bei merklicher Änderung neu gesetzt.
func _blocked_at(space: PhysicsDirectSpaceState3D, center: Vector3, radius := -1.0) -> bool:
	if space == null:
		return false
	if radius > 0.0 and absf(radius - _sphere.radius) > 0.01:
		if absf(_wall_sphere.radius - radius) > 0.02:
			_wall_sphere.radius = radius
		_shape_q.shape = _wall_sphere
	else:
		_shape_q.shape = _sphere
	_shape_q.transform = Transform3D(Basis.IDENTITY, center)
	return not space.intersect_shape(_shape_q, 1).is_empty()


## Wo berührt die gewohnte Rumpfkugel an dieser Stelle ein Gebäude? Vector3.INF, wenn sie frei ist.
func _touch_point(space: PhysicsDirectSpaceState3D, center: Vector3) -> Vector3:
	if not _blocked_at(space, center):   # stellt dabei auch Form und Lage der Abfrage ein
		return Vector3.INF
	var info: Dictionary = space.get_rest_info(_shape_q)
	if info.is_empty():
		return Vector3.INF
	var p: Vector3 = info["point"]
	return p


## Oberkante dessen, was bei (x, z) steht: Dach, Aufbau, Boden. Ohne Treffer der Boden aus dem Gelände.
## Brückendecks zählen nicht (_ray_solid, Kopf BRÜCKEN): Sie sind Decken, keine Dächer.
func _top_at(space: PhysicsDirectSpaceState3D, x: float, z: float, from_y: float) -> float:
	var hit := _ray_solid(space, Vector3(x, from_y, z), Vector3(x, Terrain.height_at(x, z) - 5.0, z), SOLID_MASK, false)
	if hit.is_empty():
		return Terrain.ground_at(x, z)
	var p: Vector3 = hit["position"]
	return p.y


## Worauf ein fallender Rumpf aufschlägt (Dach, Vordach, Straße). Durch Brückendecks bricht er durch (_bridge_crash).
func _floor_under(space: PhysicsDirectSpaceState3D, pos: Vector3) -> float:
	var hit := _ray_solid(space, pos + Vector3.UP * 0.5, pos + Vector3.DOWN * 400.0, SOLID_MASK, false)
	if hit.is_empty():
		return Terrain.ground_at(pos.x, pos.z)
	var p: Vector3 = hit["position"]
	return p.y


## Sicht: Gebäude – mit Gelände auch der Boden (Kuppe zwischen Spinne und Ziel), wie bei den Drohnen.
static func _sight_mask() -> int:
	return Config.LAYER_BUILDINGS | (Config.LAYER_GROUND if Terrain.active else 0)


## Spielfeld: freie Karte = FreeformRuntime.play_field(), Rasterstadt = Config.city_size() um die Mitte. Einmal bestimmt.
func _area_rect() -> Rect2:
	if not _area_ready:
		_area_ready = true
		var field := FreeformRuntime.play_field() if FreeformRuntime.is_freeform() else Rect2()
		if field.size.x > 1.0 and field.size.y > 1.0:
			_area = field
		else:
			var half := Config.city_size() * 0.5
			_area = Rect2(-half, -half, half * 2.0, half * 2.0)
	return _area


func _clamp_area(p: Vector3) -> Vector3:
	var r := _area_rect()
	var mx := minf(AREA_MARGIN, r.size.x * 0.5)
	var mz := minf(AREA_MARGIN, r.size.y * 0.5)
	return Vector3(clampf(p.x, r.position.x + mx, r.end.x - mx), p.y, clampf(p.z, r.position.y + mz, r.end.y - mz))


func _in_area(p: Vector3) -> bool:
	var r := _area_rect()
	return p.x >= r.position.x + AREA_MARGIN and p.x <= r.end.x - AREA_MARGIN \
		and p.z >= r.position.y + AREA_MARGIN and p.z <= r.end.y - AREA_MARGIN


## Haus (destruction.gd Building) zu einem Kollisionskörper – null ohne Zerstörungs-Verwalter oder für Nicht-Häuser.
func _building_of(collider):
	if collider == null or _combat == null:
		return null
	var destruction = _combat.get("destruction")
	if destruction == null or not destruction.has_method("_building_of"):
		return null
	return destruction._building_of(collider)


## Steht ein Fuß auf etwas, das gerade fällt oder schon weg ist? Häuser prüft leg.building; das hier deckt die übrigen
## Körper ab (Wahrzeichen, Kasernenmauern, Masten, Originalobjekte): freigegeben, Kollision abgeschaltet (_release) oder
## eine Struktur der Zerstörung, die einstürzt bzw. abstürzt. Eine Ruine (bleibt stehen) trägt weiter.
func _support_gone(c) -> bool:
	if c == null:
		return false
	if not is_instance_valid(c):
		return true
	var body := c as CollisionObject3D
	if body != null and (body.collision_layer & SOLID_MASK) == 0:
		return true
	if _combat == null:
		return false
	var destruction = _combat.get("destruction")
	if destruction == null or not destruction.has_method("structure_of"):
		return false
	var st = destruction.structure_of(c)
	return st != null and (st.collapsing or st.sinking or (st.destroyed and not st.ruin))


## Wem wird ein Treffer zugerechnet? Dem Agenten selbst oder dem Agenten, dem ein Gefolgsmann folgt.
func _responsible(shooter):
	if shooter == null or not is_instance_valid(shooter):
		return null
	if shooter.has_method("set_disguised"):
		return shooter
	var owner_agent = shooter.get("persuaded_by")
	return owner_agent if owner_agent != null and is_instance_valid(owner_agent) else null


## Schütze des Schwarzen Lochs, das ihr am nächsten ist (black_holes.gd: combat.holes._holes, Hole.shooter) – oder null.
## gravity_pull bekommt nur den Sog, nicht das Loch; einmal je PULL_PROVOKE_MS ist das Nachschlagen billig.
func _hole_shooter(s: Spider):
	if _combat == null:
		return null
	var holes = _combat.get("holes")
	if holes == null or not is_instance_valid(holes):
		return null
	var list = holes.get("_holes")
	if not (list is Array):
		return null
	var best = null
	var best_d := INF
	for h in list:
		if h == null:
			continue
		var shooter = h.get("shooter")
		var at = h.get("pos")
		if shooter == null or not is_instance_valid(shooter) or not (at is Vector3):
			continue
		var hole_pos: Vector3 = at
		var d := _flat(s.pos, hole_pos)
		if d < best_d:
			best_d = d
			best = shooter
	return best


## Steht das Ziel oben im Gebäude (Obergeschoss, Dach)? Dann ist es am Fenster bzw. an der Brüstung zu sehen.
func _high_outside(target) -> bool:
	if _interiors == null:
		return false
	if _interiors.has_method("is_rooftop") and _interiors.is_rooftop(target):
		return true
	# Levels.is_upper statt „>= 1“: Keller (intern 28/29) liegen unter der Erde, nicht am Fenster
	return _interiors.has_method("floor_of") and Levels.is_upper(int(_interiors.floor_of(target)))


static func _target_ok(t) -> bool:
	if t == null or not is_instance_valid(t):
		return false
	if t.get("is_dead") == true or t.get("displaced") == true:
		return false
	if t.has_method("is_alive") and not t.is_alive():
		return false
	return true


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## Wo ein Ziel für Sicht, Abstand und Zielen steht: presence_point() – für Insassen der Wagen, sonst die Füße.
static func _presence(target) -> Vector3:
	if target.has_method("presence_point"):
		var at: Vector3 = target.presence_point()
		return at
	var pos: Vector3 = target.global_position
	return pos


static func _riding(target) -> bool:
	return target.get("in_vehicle") != null


static func _count_down(timers: Dictionary, delta: float) -> void:
	for key in timers.keys():
		if not is_instance_valid(key):
			timers.erase(key)
			continue
		timers[key] -= delta
		if timers[key] <= 0.0:
			timers.erase(key)


# ==============================================================================
#  MULTIPLAYER STUFE 3b (2026-11-18): Spinnen über Netz
# ==============================================================================
## HOST: net_rows (O_SPIDER je Takt für FORMAT), net_alive_ids (MANIFEST "obj"), net_snapshot_start (Startpaket); die Haken sitzen
## als EINE Zeile in spawn (Spiel-ID), _strike_begin, _start_death und _forget.
## MITSPIELER: Die Spinnen sind Puppen. _process bleibt aus (NET_CLIENT_OFF), der ReplicationClient ruft je Bild puppet_pose (Lage,
## Drehung, Nutzlast je Spinne) und danach einmal puppet_step. Dort läuft NUR Bild: Beine (_legs/_pose_legs mit eigener Fußsuche –
## nicht deckungsgleich mit dem Host, offen für 4), Rumpf (_apply_transform), Kapseln auf die gemeldeten Winkel, Motor (_sound),
## Bauchlicht (_glow), Ion-Funken (_stun_fx) und die eigene Kamera (_camera_zoom). Kein Denken, Lenken, Schießen, kein Schaden,
## kein Brückenbruch; der Stich ist nur ein Bild (_strike_hit kehrt bei net_puppet sofort zurück), das Sterben auch (die
## Aufschlag-Explosion kommt als EXPLODE vom Host). Ohne Netz-Sitzung wird hier nichts aufgerufen.

const NET_O_SPIDER := 2            # NetSnapshot O_SPIDER (net_snapshot.gd, FORMAT)
const NET_PAYLOAD := 12            # Nutzlast O_SPIDER: state, Bits, Leben, Wippen, 4 x (Gier, Neigung) – Kopf 18 B + 12 = 30 B
const NET_F_CLAMBER := 1
const NET_F_CLAMBER_UP := 2
const NET_F_STUN := 4
const NET_F_ENGAGE := 8
const NET_F_GLOW := 16
const NET_HIDE_MS := 3000          # Puppe so lange ohne Probe: ausblenden (außerhalb des Interessenbereichs, Host schläft sie)
const NET_JUMP := 6.0              # Lagesprung über so viele Meter: Beine neu aufsetzen statt nachtreten
const NET_VEL_EASE := 10.0         # Tempo aus der Lageänderung geglättet (je Sekunde)
const NET_STUN_HOLD := 0.25        # Bit gelähmt: so lange hält die Puppe still (wird mit jeder Probe erneuert)


## HOST, je Takt (FORMAT): [Art, ID, Lage+Drehung, Nutzlast] je wacher Spinne mit Netz-ID. Drehung = Knoten (Neigung up × Gier,
## ohne Wippen – das sitzt am Rumpf-Kind).
func net_rows(out: Array) -> void:
	for s in spiders:
		if s.asleep or s.net_id == 0 or not is_instance_valid(s.node):
			continue
		out.append([NET_O_SPIDER, s.net_id, s.node.global_transform, _net_payload(s)])


func _net_payload(s: Spider) -> PackedByteArray:
	var p := PackedByteArray()
	p.resize(NET_PAYLOAD)
	p[0] = int(s.state) & 0xFF
	var flags := 0
	if s.clamber:
		flags |= NET_F_CLAMBER
	if s.clamber_up:
		flags |= NET_F_CLAMBER_UP
	if s.stun > 0.0:
		flags |= NET_F_STUN
	if s.state == State.ENGAGE:
		flags |= NET_F_ENGAGE
	if s.weak_glow > 0.1:
		flags |= NET_F_GLOW
	p[1] = flags
	p[2] = clampi(roundi(s.health / maxf(s.max_health, 0.001) * 255.0), 0, 255)
	p.encode_s8(3, clampi(roundi(s.bob * 100.0), -127, 127))
	for k in mini(s.pods.size(), 4):
		var pod: Pod = s.pods[k]
		if pod.pivot == null or not is_instance_valid(pod.pivot):
			continue
		var dir := -pod.pivot.global_basis.z.normalized()
		var yaw := atan2(-dir.x, -dir.z)
		p[4 + 2 * k] = roundi(wrapf(yaw, 0.0, TAU) / TAU * 256.0) & 0xFF
		p.encode_s8(5 + 2 * k, clampi(roundi(asin(clampf(dir.y, -1.0, 1.0)) * 80.0), -127, 127))
	return p


## HOST (MANIFEST "obj"): IDs aller Spinnen in der Liste (auch sterbende – ihr DIE kommt im Startpaket nach).
func net_alive_ids() -> Array:
	var ids := []
	for s in spiders:
		if s.net_id != 0 and s.state != State.DEAD:
			ids.append(s.net_id)
	return ids


## HOST (Startpaket nach dem MANIFEST): SPIDER_SPAWN für jede Spinne mit Spiel-ID, SPIDER_DIE für jede, die gerade stirbt.
func net_snapshot_start() -> void:
	if net_bus == null:
		return
	for s in spiders:
		if s.net_id == 0 or s.state == State.DEAD:
			continue
		if NetIds.is_runtime(s.net_id):
			net_bus.call("spider_spawn", s, Vector3(s.pos.x, s.pos.y - Config.SPIDER_PATROL_ALT, s.pos.z), s.yaw,
				maxi(0, ["", "hostile", "neutral"].find(s.team)))
		if s.state == State.DYING:
			net_bus.call("spider_die", s)


## MITSPIELER (main beim GO): Puppen-Modus. Alle Spinnen ruhen und sind unsichtbar, bis ihre erste Probe kommt (Lage vom Host).
func set_puppet_mode(on: bool) -> void:
	net_puppet = on
	if not on:
		return
	for s in spiders:
		_end_combat(s)
		_net_hide(s)
		s.vel = Vector3.ZERO
		s.vy = 0.0
		s.yaw_rate = 0.0
		s.stun = 0.0
		s.net_ms = 0
		s.net_prev = Vector3.INF


## MITSPIELER, je Bild und Spinne (ReplicationClient, geglättet): Lage = Rumpfmitte, Drehung = Neigung (up) × Gier, Nutzlast siehe
## _net_payload. Zustände DYING/DEAD kommen als Ereignis (SPIDER_DIE/GONE); steht DYING schon in der Nutzlast, beginnt das Bild hier.
func puppet_pose(obj, pos: Vector3, rot: Quaternion, payload: PackedByteArray) -> void:
	var s := _net_spider(obj)
	if s == null or s.state == State.DEAD or not is_instance_valid(s.node):
		return
	s.pos = pos
	var q := rot.normalized()
	var up := (q * Vector3.UP).normalized()
	var flat := q
	if up.y > -0.9 and not up.is_equal_approx(Vector3.UP):
		flat = Quaternion(up, Vector3.UP) * q   # Neigung herausdrehen, übrig bleibt die Gier
	var fwd := flat * Vector3.FORWARD
	s.up = up if up.y > -0.9 else Vector3.UP
	s.yaw = atan2(-fwd.x, -fwd.z)
	if payload.size() >= NET_PAYLOAD:
		var st := int(payload[0])
		var flags := int(payload[1])
		if st == State.DYING and s.state != State.DYING:
			net_die(s, false)
		elif s.state != State.DYING and (st == State.PATROL or st == State.ENGAGE):
			s.state = st as State
		s.health = float(payload[2]) / 255.0 * s.max_health
		if (flags & NET_F_STUN) != 0:
			s.stun = maxf(s.stun, NET_STUN_HOLD)
		if (flags & NET_F_GLOW) != 0:
			s.weak_glow = 1.0 if (s.net_flags & NET_F_GLOW) == 0 else maxf(s.weak_glow, 0.15)
		s.net_flags = flags
		if s.net_pods.size() != 4:
			s.net_pods.resize(4)
		for k in 4:
			s.net_pods[k] = Vector2(float(payload[4 + 2 * k]) / 256.0 * TAU, float(payload.decode_s8(5 + 2 * k)) / 80.0)
	if s.asleep:
		s.asleep = false
		s.node.visible = true
		s.net_prev = Vector3.INF   # erst im Bild: Beine neu aufsetzen (puppet_step)
	s.net_ms = Time.get_ticks_msec()


## MITSPIELER, je Bild einmal nach allen puppet_pose: Bild aller sichtbaren Puppen (siehe Abschnittskopf).
func puppet_step(delta: float) -> void:
	_camera_zoom(delta)
	if spiders.is_empty():
		return
	var space := _space()
	var now := Time.get_ticks_msec()
	for s in spiders.duplicate():
		if not is_instance_valid(s.node):
			_forget(s)
			continue
		if s.state == State.DYING:
			_net_dying(s, delta, space)
			continue
		if s.asleep or s.state == State.DEAD:
			continue
		if now - s.net_ms > NET_HIDE_MS:
			_net_hide(s)
			continue
		if not s.net_prev.is_finite() or s.net_prev.distance_to(s.pos) > NET_JUMP:
			# erste Probe oder Sprung: Beine sofort auf echte Tritte, kein Nachtreten über die halbe Straße
			s.vel = Vector3.ZERO
			s.vy = 0.0
			s.yaw_rate = 0.0
			_apply_transform(s)
			_net_plant(s, space)
		elif delta > 0.0:
			var v: Vector3 = (s.pos - s.net_prev) / delta
			var k := minf(1.0, NET_VEL_EASE * delta)
			s.vel = s.vel.lerp(Vector3(v.x, 0.0, v.z), k)
			s.vy = lerpf(s.vy, v.y, k)
			s.yaw_rate = lerpf(s.yaw_rate, angle_difference(s.net_prev_yaw, s.yaw) / delta, k)
		s.net_prev = s.pos
		s.net_prev_yaw = s.yaw
		if s.stun > 0.0:
			s.stun -= delta
			_stun_fx(s, delta)
		_net_wall_normal(s)
		_apply_transform(s)
		if space != null:
			_legs(s, delta, space)
		else:
			_pose_legs(s)
		_net_pods(s, delta)
		_sound(s, delta)
		_glow(s, delta)


## MITSPIELER (SPIDER_SPAWN): Spinne mit der Spiel-ID des Hosts einsetzen (gleicher Bau wie spawn; die lokale ID wird ersetzt).
## d: id, pos, yaw, team (0 frei, 1 hostile, 2 neutral – oder schon der Text).
func net_spawn(d: Dictionary) -> void:
	var id := int(d.get("id", 0))
	if id == 0:
		return
	var have = NetIds.find(id)
	if have is Spider and spiders.has(have):
		return   # schon da (doppeltes SPAWN, z. B. Startpaket und NEED)
	var team_v = d.get("team", 0)
	var team := ""
	if team_v is String:
		team = team_v
	else:
		team = ["", "hostile", "neutral"][clampi(int(team_v), 0, 2)]
	var at: Vector3 = d.get("pos", Vector3.ZERO)
	# opts nie leer: sonst zählte spawn die Spinne als freie Spinne des Aufbaus (KIND_SPIDER + Index)
	var s := spawn(at, float(d.get("yaw", 0.0)), {"team": team, "home_radius": 0.0})
	if s == null:
		return
	NetIds.release(s)
	s.net_id = 0
	NetIds.assign(s, id)
	s.net_ms = Time.get_ticks_msec()
	s.net_prev = Vector3.INF


## MITSPIELER (SPIDER_STRIKE, unzuverlässig): Bein leg sticht auf tip – Ausholen, Stich, Zurück wie _strike_begin/_advance_strike,
## ohne Ziel, Alarm, Meldung und Treffer.
func net_strike(obj, leg: int, tip: Vector3) -> void:
	var s := _net_spider(obj)
	if s == null or s.asleep or (s.state != State.PATROL and s.state != State.ENGAGE) or leg < 0 or leg >= s.legs.size():
		return
	if s.strike_leg >= 0:
		_strike_abort(s)
	var l: Leg = s.legs[leg]
	var space := _space()
	l.strike_turn = 0.0
	if space != null:
		for turn: float in MELEE_COCK_TURNS:
			l.strike_turn = turn
			if _ray(space, l.hip_w, _strike_cock(s, l), Config.LAYER_BUILDINGS, false).is_empty():
				break
	l.striking = true
	l.strike_phase = 0
	l.strike_t = 0.0
	l.strike_from = l.foot
	l.strike_to = tip
	l.strike_floor = tip.y - MELEE_AIM_Y
	l.planted = false
	l.stepping = false
	l.hanging = false
	l.building = null
	l.collider = null
	l.wall = false
	s.strike_leg = leg
	s.strike_target = null
	s.strike_last = leg
	s.strike_side = l.side
	var now := Time.get_ticks_msec()
	if _sfx != null and _sfx.has_method("play_file_at") and now - s.leg_ms >= MELEE_SOUND_MS:
		s.leg_ms = now
		_sfx.play_file_at(Config.SFX_SPIDER_LEG_PATH, l.hip_w, 0.05, Config.SFX_SPIDER_LEG_DB, MELEE_WINDUP_PITCH)


## MITSPIELER (SPIDER_DIE): Sterbebild wie _start_death – ohne Fahndung, Meldung, Milizhilfe. Lage und Neigung kommen weiter vom Host
## (er sendet die sterbende Spinne, bis sie aufschlägt); quiet = außerhalb Sicht: kein Rauch, keine Blitze.
func net_die(obj, quiet := false) -> void:
	var s := _net_spider(obj)
	if s == null or s.state == State.DYING or s.state == State.DEAD or not is_instance_valid(s.node):
		return
	s.state = State.DYING
	var body_script := s.node as SpiderBody
	if body_script != null:
		body_script.is_dead = true
	_end_combat(s)
	s.asleep = false
	s.node.visible = true
	s.dying = DYING_TIME
	s.falling = false
	s.flash_at.clear()
	if not quiet:
		s.flash_at.append_array(DYING_FLASHES)
	s.clamber = false
	s.clamber_up = false
	s.net_quiet = quiet
	if not quiet and (s.plume == null or not is_instance_valid(s.plume)):
		s.plume = Fx.smoke_plume(s.node, Vector3.ZERO, 1.3)


## MITSPIELER (SPIDER_GONE; MANIFEST: Aufbau-Spinne fehlt beim Host): sterbend -> Aufschlagbild (Wrack, Feuer; die Explosion kam
## als EXPLODE), sonst (REMOVE, Knoten weg, MANIFEST) ohne Wrack entfernen. why/quiet für die Drohnen-Signatur (MANIFEST ruft
## net_gone(id, 0, true)).
func net_gone(id, _why := 0, quiet := false) -> void:
	var s := _net_spider(id)
	if s == null:
		return
	if s.state == State.DYING:
		if quiet:
			s.net_quiet = true
		_net_impact(s)
	elif s.state != State.DEAD:
		despawn(s)


func _net_spider(obj) -> Spider:
	if obj is int:
		obj = NetIds.find(obj)
	return obj as Spider if obj is Spider else null


func _net_hide(s: Spider) -> void:
	s.asleep = true
	_strike_abort(s)
	if is_instance_valid(s.node):
		s.node.visible = false
	if s.motor != null and is_instance_valid(s.motor):
		s.motor.stream_paused = true


## Alle Füße sofort auf Tritte (wie _settle, ohne die Sollhöhe zu ändern – die kommt vom Host).
func _net_plant(s: Spider, space: PhysicsDirectSpaceState3D) -> void:
	s.strike_leg = -1
	s.strike_target = null
	if space == null:
		_rest_legs(s)
		_pose_legs(s)
		return
	var xform := s.node.global_transform
	var yaw_basis := Basis(Vector3.UP, s.yaw)
	for leg: Leg in s.legs:
		leg.striking = false
		leg.stepping = false
		leg.hip_w = xform * leg.hip
		leg.ideal = _ideal(s, leg, yaw_basis)
		var aim := Vector3(leg.ideal.x, Terrain.ground_at(leg.ideal.x, leg.ideal.z), leg.ideal.z)
		var found := _foothold(s, leg, aim, space)
		if found.is_empty():
			leg.planted = false
			leg.hanging = true
			_hang(s, leg, 1.0)
			continue
		_plant(leg, found)
		leg.anchor = aim
		leg.anchor_y = s.pos.y
	_pose_legs(s)


## Kletterwand aus den stehenden Wandfüßen (erster Teil von _tilt, ohne die Hochachse zu drehen – die kommt vom Host): Fußsuche
## und hängende Beine tasten so an der Fassade entlang.
func _net_wall_normal(s: Spider) -> void:
	var walls := Vector3.ZERO
	var count := 0
	for leg: Leg in s.legs:
		if leg.planted and leg.wall:
			walls += leg.normal
			count += 1
	s.wall_normal = walls.normalized() if count > 0 and walls.length_squared() > 0.01 else Vector3.ZERO


## Kapseln auf die gemeldeten Weltwinkel (weich wie beim Host, _point_pod).
func _net_pods(s: Spider, delta: float) -> void:
	for k in s.pods.size():
		var pod: Pod = s.pods[k]
		if pod.pivot == null or not is_instance_valid(pod.pivot):
			continue
		if k >= s.net_pods.size():
			_pod_idle(pod, delta)
			continue
		var a: Vector2 = s.net_pods[k]
		var dir := Vector3(-sin(a.x) * cos(a.y), sin(a.y), -cos(a.x) * cos(a.y))
		_point_pod(s, pod, pod.pivot.global_position + dir * 10.0, delta)


## Sterbebild der Puppe (wie _dying, ohne eigene Rumpfbewegung, Brückenbruch und Aufschlag – den meldet SPIDER_GONE).
func _net_dying(s: Spider, delta: float, space: PhysicsDirectSpaceState3D) -> void:
	if s.motor != null and is_instance_valid(s.motor):
		s.motor.stream_paused = false
		s.motor.pitch_scale = maxf(s.motor.pitch_scale - 0.35 * delta, 0.45)
		s.motor.volume_db = move_toward(s.motor.volume_db, Config.SFX_SPIDER_DB, 20.0 * delta)
	var half: Vector3 = SpiderModel.BODY_HALF
	if not s.net_quiet:
		s.spark_cd -= delta
		if s.spark_cd <= 0.0:
			s.spark_cd = 0.09
			var off := Vector3(_rng.randf_range(-1.0, 1.0) * half.x, _rng.randf_range(-0.6, 0.6) * half.y,
				_rng.randf_range(-1.0, 1.0) * half.z)
			Fx.sparks(self, s.node.global_transform * off, Color(1.0, 0.6, 0.2), 8, 5.0)
	var center := s.pos
	_apply_transform(s)
	var xform := s.node.global_transform
	if not s.falling:
		s.dying -= delta
		var elapsed := DYING_TIME - s.dying
		for k in s.flash_at.size():
			var at: float = s.flash_at[k]
			if at >= 0.0 and elapsed >= at:
				s.flash_at[k] = -1.0
				var where: Vector3 = xform * Vector3(_rng.randf_range(-1.0, 1.0) * half.x, 0.0, _rng.randf_range(-1.0, 1.0) * half.z)
				Fx.flash(self, where, Color(1.0, 0.55, 0.2), 6.0, 10.0, 0.25)
				Fx.sparks(self, where, Color(1.0, 0.7, 0.3), 18, 7.0)
				if _combat != null:
					_combat._play(["lampost_blown"], where, -6.0)
		for leg: Leg in s.legs:
			leg.hip_w = xform * leg.hip
			if leg.hanging or leg.striking:
				leg.striking = false
				leg.hanging = true
				var away := Vector3(leg.hip_w.x - center.x, 0.0, leg.hip_w.z - center.z)
				if away.length_squared() < 0.0001:
					away = Vector3.RIGHT * float(leg.side)
				var droop := leg.hip_w + away.normalized() * 7.0 + Vector3.DOWN * 1.4
				leg.foot = leg.foot.lerp(droop, minf(1.0, 2.5 * delta))
				continue
			var out := Vector3(leg.foot.x - center.x, 0.0, leg.foot.z - center.z)
			if out.length_squared() > 0.01:
				leg.foot += out.normalized() * BUCKLE_SLIDE * delta
		if s.dying <= 0.0:
			s.falling = true
			s.fall_v = 0.0
	else:
		if space != null:
			s.floor_y = _floor_under(space, s.pos)
		for leg: Leg in s.legs:
			leg.hip_w = xform * leg.hip
			var out2 := Vector3(leg.hip_w.x - center.x, 0.0, leg.hip_w.z - center.z)
			if out2.length_squared() < 0.0001:
				out2 = Vector3.RIGHT * float(leg.side)
			var limp := center + out2.normalized() * LIMP_RING
			limp.y = s.floor_y + 0.25
			leg.foot = leg.foot.lerp(limp, minf(1.0, 2.5 * delta))
	_pose_legs(s)


## Aufschlagbild der Puppe (wie _impact ohne Explosion): Wrack am Boden, verkohlt, Feuer, Rauch läuft aus, Motor aus.
func _net_impact(s: Spider) -> void:
	if not is_instance_valid(s.node):
		_forget(s)
		return
	var space := _space()
	if space != null:
		s.floor_y = _floor_under(space, s.pos + Vector3.UP * 1.0)
	s.pos.y = s.floor_y + REST_LIFT
	_apply_transform(s)
	var center := s.pos
	var xform := s.node.global_transform
	for leg: Leg in s.legs:
		leg.striking = false
		leg.hip_w = xform * leg.hip
		var out := Vector3(leg.hip_w.x - center.x, 0.0, leg.hip_w.z - center.z)
		if out.length_squared() < 0.0001:
			out = Vector3.RIGHT * float(leg.side)
		var p := center + out.normalized() * LIMP_RING
		p.y = s.floor_y + 0.25
		leg.foot = p
	_pose_legs(s)
	s.state = State.DEAD
	_forget(s)
	_char(s)
	if not s.net_quiet:
		Fx.fire(self, Vector3(center.x, s.floor_y + 0.2, center.z), WRECK_FIRE, WRECK_FIRE_TIME, true)
	if s.plume != null and is_instance_valid(s.plume):
		var plume := s.plume
		var tween := plume.create_tween()
		tween.tween_interval(WRECK_SMOKE_TIME)
		tween.tween_callback(plume.set.bind("emitting", false))
		tween.tween_interval(6.0)
		tween.tween_callback(plume.queue_free)
	if s.motor != null and is_instance_valid(s.motor):
		s.motor.stop()
		s.motor.queue_free()
	s.motor = null
