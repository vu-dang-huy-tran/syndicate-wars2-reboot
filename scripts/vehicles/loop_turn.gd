extends RefCounted
## loop_turn.gd – SALTO-WENDE (voller Looping) als reine Geometrie. Nutzerwunsch 2026-09-28: „Autos wenden, indem sie
## in der Luft einen Looping schlagen und sich auf der Gegenfahrbahn einfädeln – so können sie ÜBERALL wenden.“ Der
## zwischenzeitliche Immelmann (halber Looping, Halbrolle oben, kurzer Abstieg) war dem Nutzer nach dem Ansehen „nicht
## schön“ (2026-09-29: „mach lieber einen Salto wie zuerst geplant“). Das hier ist der ERSTE Plan (Richterentwurf B mit
## seinen Korrekturen): Die Karosserie dreht einmal ganz um die Querachse (360°).
##   1. ABHEBEN mit dem Bauch zuerst (Hub nach der Zeit), die Nase taucht dabei sichtbar (Drohne gibt Gas –
##      Nutzerwunsch, nicht umdrehen); das Anfahrtempo trägt ihn gleitend weiter, die Bahn dreht erst langsam an.
##   2. STEIL HOCHZIEHEN und oben kurz kopfüber auf dem Dach „hängen“ (langsamster Punkt, gut 4 m/s).
##   3. SCHRAUBE IN ZWEI VIERTELN (Runde 4, siehe unten): Die erste Vierteldrehung um die Senkrechte beginnt schon beim
##      Hochziehen, oben überquert er kopfüber die Straße (quer zur Fahrbahn), die zweite dreht im Sturz. Der
##      Spurwechsel ergibt sich aus der Schraube selbst – er landet NEBEN seinem Startpunkt auf der Gegenspur.
##   4. ABFANGEN mit der Nase hoch (Drohne bremst, auch im Tempo: BRAKE) und AUFSETZEN auf der Mitte der Gegenspur MIT
##      Sinkrate VZ_LAND – traffic.gd übergibt an die Schwebefedern: das Kissen staucht sichtbar ein, federt nach, die
##      Nase nickt (LOOP_BOUNCE_*, LOOP_NOD_PER_HEAVE). Die Prüfung sah beim Immelmann „Kissen-Federn kaum sichtbar“.
## AUS DEM STAND (festgefahren, Figur direkt vor der Nase): senkrecht hoch und Rückwärtssalto auf der Stelle – die
## Nase kommt nie weiter nach vorn als im Stand (rollt er noch, bremst er dabei auf null: STOP_DECEL).
## HOLD (Landeplatz bei der Nachprüfung im Scheitel besetzt): Der Sturz endet in Schwebehöhe hold über dem Platz und
## bremst auf der Bahn bis fast zum Stillstand (Nase hoch). Schweben und Absetzen führt traffic.gd über plan.extra.
##
## SPURFREI: Diese Datei kennt weder Raster noch Kreuzungen – nur den flachen Startpunkt, die flache Fahrtrichtung, den
## Seitenversatz zur Zielspur und die Strecke zurück. Der spätere GraphTraffic (freie Straßen) nutzt sie unverändert;
## weicht dort die neue Richtung um delta (≤ 0,35 rad) von der Gegenrichtung ab, dreht die Schraube eben ±π + delta.
##
## PARAMETER ist der Loopingwinkel Θ (0 → 2π, die Neigung der BAHN), nicht die Zeit. Die Zeit bildet eine Tabelle ab
## (TIME_STEP, einmal je Plan): Tempo „schwebend“ – unten v_bot, oben v_top, dazwischen wie ein Pendel (g_eff), am
## Ende gebremst auf V_LAND. Mitte der Karosserie:
##   C(Θ) = p0 + f·(R·Sf(Θ) + Korrektur + Gleiten) + links·(R·Sl(Θ) + Spurwechsel) + oben·(Boden + hc + R(1 − cos Θ) + Hops)
## mit Sf/Sl = ∫ cos τ · (cos ψ, sin ψ) dτ: Die Bahnebene dreht mit der Schraube ψ mit (Tabelle nur über die Schraube).
## LAGE wird nur ZUSAMMENGESETZT, nie zerlegt: Basis.from_euler(Nicken, Gier, Rollen) in derselben Reihenfolge wie
## traffic._place (YXZ = Ry·Rx·Rz). Nicken läuft 0 → 2π, die Gier yaw0 → yaw0 ± π; weil Rx(2π + q) = Rx(q) gilt, ist
## die Endlage EXAKT die normale Fahrlage mit Gier + π, Nicken q und Rollen ρ – die Übergabe an _place springt nicht,
## ohne Slerp. Niemals node.rotation zurücklesen: Bei senkrechter Nase kippt jede Euler-Zerlegung.
## Kosten: ein Tabellenzugriff, ein paar sin/cos, EIN Basis.from_euler je Wagen im Manöver und Bild. Alle anderen Wagen
## zahlen nichts (gemessen ~8–19 µs je Bild). Neuer Plan: ~70 Tempo-Schritte für die Zeittabelle, ~110 µs (nur beim
## Abheben und bei der Nachprüfung).
## Formmaße je Typ/Radius (Kopffreiheit, Reichweite vorn, Seitenhöhe) rechnet shape() EINMAL und merkt sie sich.
##
## RUNDE 3 (Look-Prüfung des Saltos 2026-09-29): „oben hängt er 0,7 s fast still, Sturz, Rolle und Abfangen sind in
## 0,8 s am Boden zusammengedrängt“, „das Abfangen (+4,7°) ist aus der Spielkamera unsichtbar“, „der Transporter
## überschlägt sich wie ein Windrad, steht mit der Nase in 2 m Höhe und zeichnet über die Fassade“, „der Stand-Salto
## ist kein Salto auf der Stelle, er landet 7 m dahinter“. Darum:
##   - Scheitel kürzer (V_TOP_RATIO), Sturz ruhiger (DIVE_GAIN: die Drohne bremst im Fallen mit), Rolle früher und
##     höher (TWIST_MID 1,42 π – dort steht der Wagen noch 76° schräg und zeigt der Kamera Bauch oder Dach, senkrecht
##     war er nur ein „dunkler Splitter“), Abfangen kräftig (FLARE: ~12° Nase hoch, beim Aufsetzen noch ~9°).
##   - SPURWECHSEL NACH DER KAMERA (drift): Der Wagen hängt im hohen Teil immer über der Spur, die der Kamera NÄHER ist.
##     Hohe Punkte liegen im Bild „weiter hinten“ (LOOK_SHIFT) – über der fernen Spur zeichnete der Scheitel über
##     Gehweg und Fassade. Liegt die Zielspur vorn: früh hinüber (schon beim Abheben); liegt sie hinten: spät (im Sturz).
##   - KEIN WINDRAD: Radius mindestens R_WIND × Länge (der Weg der Mitte größer als der Schwung der Enden). Unter dem
##     Look-Deckel wird der Looping dafür flacher (senkrechter Radius bis SQUASH_MIN · r) statt enger.
##   - STAND: senkrecht hoch und Rückwärtssalto AUF DER STELLE (die Mitte bleibt fast über dem Startpunkt, nur
##     STAND_BACK zurück), gelandet wird neben sich auf der Gegenspur.
##
## RUNDE 4 (Nutzerwunsch 2026-09-29: „beim Salto: wenn die Nase hochzieht, auch schon rollen“): Die Halbrolle lag
## ganz im Sturz. Jetzt ist sie eine SCHRAUBE aus zwei Vierteldrehungen um die Senkrechte – die erste von 0,15 π bis
## 0,75 π (Hochziehen: mit steiler Nase ist die Drehung um die Senkrechte eine Rolle um die Längsachse), die zweite
## von 1,2 π bis 1,75 π im Sturz. Dazwischen hängt er kopfüber QUER zur Straße und fliegt dabei zur Gegenspur hinüber.
## Von außen dreht er die ganze Zeit in DIESELBE Richtung. Die Drehrichtung ist nicht mehr frei (vorher: Bauch zur
## Kamera): Nur mit Drehung zur Zielspur hin trägt die Bahn ihn dorthin (sonst schwenkte er erst 4 m über den Gehweg).
## Die Schraube trüge ihn r · 1,83 zur Seite (Limousine 5 m); lat_k staucht den Seitenweg auf genau die Spurbreite.
## Er landet neben dem Startpunkt – mit dem Gleiten beim Abheben sogar etwas VOR ihm (back_nat negativ).

const HOVER := 0.58          # Schwebehöhe der Unterkante (traffic.HOVER_HEIGHT)
const R_MAX := 3.4           # größter (waagerechter) Radius (nur unter hohen Decken ohne Look-Deckel erreichbar)
## OVAL STATT KREIS: Der Looping ist SQUASH mal so hoch wie breit (senkrechter Radius rv = SQUASH · r). So bleibt er
## unter dem Look-Deckel breit und ruhig. Die Drehrate ist überall Bahntempo / r (die Zeittabelle rechnet mit r, auch
## an den Flanken – dort ist er dann eben etwas langsamer): Mit dem Kreis hieß „niedriger“ immer „enger und schneller“,
## genau das Stehaufmännchen, das die Prüfung am Transporter (R 1,84) sah, und mit dem echten Bahnmaß des Ovals drehte
## die Halbrolle im Sturz (Flanke, rv) mit 540°/s.
const SQUASH := 0.8
const SQUASH_MIN := 0.5      # ... flacher darf er nur für lange Kästen werden (Radius R_WIND über dem Look-Deckel)
const R_MIN_FACTOR := 0.44   # kleinster Radius = 0,44 × Länge (mind. R_MIN_ABS): darunter dreht ein langer Kasten wie
const R_MIN_ABS := 1.6       # ... ein Windrad um seine Mitte (0,37 zeigte die Prüfung am Transporter, R 1,78 bei 4,8 m)
const R_WIND := 0.5          # erwünschter Radius (× Länge): Transporter 2,4, Laster 2,16, Taxi 2,69, Coupé 2,39 m
## Längere Kästen wenden am Boden. War 5,8 m; seit die SW-Wagen gleichmäßig größer sind (vehicle_builder.CAR_SCALE,
## Nutzer 2026-10-21: „gleich überall skalieren“) sind Streife 5,98 m und Taxi 6,57 m lang – mit 5,8 bekamen beide r_min
## = INF und schlugen nie mehr einen Salto (Flussmessung: 8× „SIZE“). Die Feuerwehr (6,33 m) liegt jetzt darunter und
## bleibt trotzdem Bodenwende: VehicleBuilder.TYPES["fire"]["loop"] = false (traffic._loop_type_ok; erster Plan:
## „Feuerwehr kein Looping“, mit dem flacheren Oval wäre sie mit Ecke 8,2 m geflogen).
const MAX_LENGTH := 6.6
## LOOK-DECKEL FÜR ALLE (Prüfungen 2026-09-29: erst „große Wagen zu hoch, sie zeichnen über die Fassade“, dann nach dem
## ersten Salto-Test „Limousine, Streife, Müllwagen, Krankenwagen hängen im Scheitel 0,8 s über Gehweg und Schaufenstern“
## – der alte Deckel galt nur für breite Kästen, die schmalen flogen mit 8,7 m höchster Ecke). Die Spielkamera (40° über
## dem Horizont, 45° Gier zur Straße) zeigt einen Punkt in Höhe h dort, wo am Boden ein Punkt LOOK_SHIFT · h weiter quer
## zur Straße läge; die Hauswand steht LOOK_FACADE von der Straßenmitte. Im Scheitel steht die Kiste kopfüber über der
## Mittellinie: Ihre äußere obere Kante (halbe Breite hw daneben, halbe Höhe hh darüber) soll noch VOR der Hauswand im
## Bild liegen → höchste Lage der Mitte (LOOK_FACADE − LOOK_LANE − hw) / LOOK_SHIFT − hh − LOOK_MARGIN. Limousine und
## Streife 7,59 → 5,42 m (höchste Ecke 8,72 → 6,7 m, r 2,76 / rv 2,2), Müllwagen 5,44 m, Krankenwagen 5,17 m; Transporter
## (4,71 m) und Laster landen auf r_min. Nie unter r_min (dann lieber etwas über dem Deckel als die Bodenwende).
## Kopfrechnung Fassadenmaß (geo_test2, Anteil der Kistenpunkte hinter der Hauswand, ungünstigste Kamera): Limousine
## höchstens 44 %, im Mittel 17 % der Flugzeit (vorher 78 % / 29 %).
const LOOK_FACADE := 6.5
const LOOK_SHIFT := 0.84
const LOOK_LANE := 0.0       # im Scheitel steht die Mitte über der Mittellinie (Schraube: halber Seitenweg)
const LOOK_MARGIN := 0.05
const STAND_SPEED := 2.5     # darunter: Salto aus dem Stand (senkrecht hoch, dann rückwärts über das Dach)
const STOP_DECEL := 10.0     # ... rollt er dabei noch, bremst er so (m/s²) auf null, bevor er rückwärts dreht
const STAND_BACK := 0.8      # ... und so weit wandert die Mitte dabei nach hinten (ein Rückwärtssalto trägt ein Stück)
## ANFAHRT (Prüfung Salto-Test 2026-09-29, Transporter: „schnellt in 0,40 s von waagerecht auf senkrecht, 344°/s, Tempo
## 9,8 → 11,4 m/s, dann schwebt er mit 120°/s über den Scheitel – Stehaufmännchen statt Looping“). Ursache: Der ganze
## Überschuss des Anfahrtempos lief über den kleinen Radius (R 1,84) und damit in DREHUNG. Jetzt beginnt die Bahn
## langsam (ENTRY_PATH × Bahntempo unten), und der Rest des Anfahrtempos trägt ihn als GLEITEN geradeaus weiter. Beide
## blenden mit DERSELBEN Kurve s3(t / run_t) über: Bahntempo + Gleiten läuft so gleichmäßig vom Anfahrtempo auf das
## Bahntempo (nie darüber – erster Versuch mit linearer Rampe gegen weich abklingendes Gleiten: 9,8 → 11,3 m/s), die
## Drehrate steigt ohne Knick, und der Wagen hebt ab, bevor er sich aufstellt (Nase dabei hoch = Drohne bremst).
## run_t so, dass die größte Beschleunigung ENTRY_ACCEL nicht übersteigt (in DRIFT_T_MIN .. DRIFT_T_MAX).
const ENTRY_PATH := 0.3
const ENTRY_ACCEL := 14.0    # (12: das Hochziehen dauerte mit dem langen Scheitel 1,4 s – Prüfung Runde 3)
const DRIFT_T_MIN := 0.35
const DRIFT_T_MAX := 0.8
## Bahn und Lage
const HOP_BASE := 0.3        # Hub der Mitte beim Abheben (Bauch zuerst) und über dem unteren Teil der zweiten Hälfte:
const HOP_PER_HL := 0.3      # ... max(HOP_BASE, HOP_PER_HL · halbe Länge − HOP_OFF) – lange Kästen brauchen unten Luft
const HOP_OFF := 0.35
const HOP_PER_HH := 0.25     # ... beim ABHEBEN zusätzlich je Meter halber Höhe: Der Transporter stand sonst im
                             ## Aufstellen 0,36 m über der Fahrbahn auf dem Heck, direkt neben den Passanten (Prüfung)
const HOP_TIME := 0.35       # Hub beim Abheben nach der ZEIT (s5): Er hebt ab, bevor er sich aufstellt – „Bauch zuerst“
const HOP_TIME_STAND := 0.45 # ... aus dem Stand (doppelter Hub). Nach Θ hing der Hub am langsamen Anfang: 0,65 s Kriechen
const NOSE_LAG := 0.85       # Bauch zuerst: die Nase hinkt dem Bahnwinkel um NOSE_LAG·Θ·(1 − Θ/NOSE_LAG_END)² nach –
const NOSE_LAG_END := 1.7    # ... Nickrate dabei höchstens 1,28 × Bahnrate, am Anfang 0,15 × (kein Drehratensprung).
                             ## Spiegelbildlich am Ende: die Nase eilt vor, der Wagen liegt beim Abfangen früh flach.
const NOSE_DIP := 0.16       # Nase taucht beim Abheben (Gasgeben wie eine Drohne, Nutzerwunsch – nicht umdrehen), nach
const DIP_IN := 0.15         # ... der ZEIT: rasch hinunter (DIP_IN), langsam zurück (DIP_OUT) – das Zurück fällt in das
const DIP_OUT := 0.45        # ... Aufstellen und soll dessen Drehrate nicht noch erhöhen. Mit 0,06 nach Θ war es
                             ## unsichtbar (Prüfung: Limousine tiefstes Nicken −0,4°, Transporter gar nicht)
const FLARE := 0.28          # Abfangen: Nase hoch (sin-Bogen über FLARE_FROM .. 2π), beim Aufsetzen noch 0,59·FLARE und
const FLARE_FROM := 1.76 * PI  # ... fallend – die Nickfeder übernimmt genau diese Rate und nickt danach sichtbar nach
const FLARE_SPAN := 0.24 * PI  # ... vorn. Mit 0,14 ab 1,8 π stand die Nase höchstens 4,7° hoch: „Drohne bremst“ war
                               ## aus der Spielkamera nicht zu sehen (Prüfung Runde 3). Jetzt gut 10° vor dem Aufsetzen.
const HOLD_FLARE := 0.22     # HOLD: Nase hoch beim Bremsen über dem besetzten Platz (Drehrate am Ende 0)
const LEAN := 0.18           # Stand: Rollen in den Spurwechsel hinein und wieder heraus (rad)
## SCHRAUBE (Runde 4, siehe oben): zwei Vierteldrehungen um die Senkrechte (smoothstep), TWIST_UP_SHARE davon beim
## Hochziehen, der Rest im Sturz. Spitzen ~190°/s (Limousine) bzw. ~210°/s (Transporter) – die alte Halbrolle im
## Sturz drehte bis 360°/s. Die Fenster liegen fest (kein Anpassen an die Drehrate mehr), die Bahntabelle je Gier.
const TWIST_UP_FROM := 0.15 * PI
const TWIST_UP_TO := 0.75 * PI
const TWIST_DOWN_FROM := 1.2 * PI
const TWIST_DOWN_TO := 1.75 * PI
const TWIST_UP_SHARE := 0.5
## Spurwechsel AUS DEM STAND (smootherstep; im Flug trägt ihn die Schraube, lat_k). Je nach Lage der Kamera (make:
## drift). Neutral (keine Kamera): fertig bei 1,35 π, bevor
## der Sturz tief kommt. Zielspur VORN (drift +1): früh, schon beim Abheben – er steigt über der vorderen Spur.
## Zielspur HINTEN (drift −1): spät, im Sturz – Scheitel über der eigenen (vorderen) Spur. Messung Kopftest Runde 2:
## Die Fassadenanteile (bis 44 %) entstanden fast nur im hohen Teil über der hinteren Spur.
const DRIFT_FROM := 0.35 * PI
const DRIFT_SPAN := PI
const DRIFT_EARLY_FROM := 0.04 * PI
const DRIFT_EARLY_SPAN := 0.76 * PI
const DRIFT_LATE_FROM := 1.0 * PI
const DRIFT_LATE_SPAN := 0.62 * PI
const CORR_FROM := 1.25 * PI    # Landekorrektur (weiter/näher landen) streckt nur den Sturz, nach der Nachprüfung im
const CORR_SPAN := 0.70 * PI    # ... Scheitel (traffic._loop_commit) – die Bahn davor springt nicht
const CORR_BACK := 4.0          # so viel weiter zurück (Spielerziel, besetzter Platz) ...
const CORR_FWD := 0.5           # ... bzw. so viel × R näher am Start (Haltelinie hinter ihm) darf er landen
const EXIT_FROM := 1.85 * PI    # Hangneigung der Landestelle blendet ein (Endlage = Fahrlage mit dieser Neigung)
const EXIT_SPAN := 0.15 * PI
const ENTRY_FADE := 0.25        # so lange blendet die Fahrlage beim Start aus (Nicken, Gier, Rollen, Mitte)
const GROUND_CLEAR := 0.05      # tiefste Ecke bleibt so hoch über dem Boden (guard)
const LIFT_RING := 0.15 * PI    # ab hier ist er in der Luft: Druckring am Boden (traffic)
const WARN_RING := 1.3 * PI     # ab hier (im Sturz, Limousine 1,1 s / Transporter 0,8 s vor dem Aufsetzen)
                                ## springen Figuren von der Landefläche (traffic._loop_dodge)
const LOW := 2.5                # „niedrig“ für die Reichweite nach vorn (Zebrastreifen, Figur, Vordermann)
## Tempo (m/s): schwebend, oben hängend. Unten v_bot = Anfahrtempo in [V_BOT_MIN, V_BOT_MAX], höchstens OMEGA_BOT·R:
## Kleine Radien (Transporter 1,84) drehten sonst mit über 300°/s um die Querachse – ein Windrad statt eines Loopings.
const V_BOT_MIN := 7.0
const V_BOT_MAX := 10.5
const V_BOT_PANIC := 12.0
const V_BOT_STAND := 8.0
const OMEGA_BOT := 2.6         # (vorher 3,2: der Transporter drehte unten mit 183°/s, Nase mit bis zu 235°/s)
## Kleine Radien (unter OMEGA_R_REF) dürfen bis OMEGA_BOOST-mal schneller drehen: gleiches Bahntempo wie die Limousine.
## Mit fester Drehrate brauchte der Transporter die 3,6 s der Limousine bei halbem Tempo – „langsam und schwebend statt
## zupackend“ (Prüfung Runde 3; erster Plan: Transporter 2,5 s).
const OMEGA_R_REF := 2.7
const OMEGA_BOOST := 1.25
const V_TOP := 5.0              # im Scheitel höchstens so schnell, und höchstens V_TOP_RATIO × unten. Mit 4,2 / 0,5 hing
const V_TOP_RATIO := 0.62       # ... die Limousine 0,7 s fast still im Scheitel (Prüfung Runde 3)
const V_TOP_PANIC := 5.5
## Im Sturz gewinnt er nur DIVE_GAIN der Pendelbeschleunigung (die Drohne bremst im Fallen mit): Vorher raste der Sturz
## samt Rolle und Abfangen in 0,8 s zum Boden, während das Hochziehen 1,4 s dauerte.
const DIVE_GAIN := 0.55
const RAMP_STAND := 9.0         # ... aus dem Stand ab RAMP_STAND0 (vorher 6 ab 0,3: die ersten 0,25 s regte sich nichts)
const RAMP_STAND0 := 1.5
const BRAKE := 7.0             # Abfangen: Bremsverzögerung auf der Bahn bis V_LAND (Drohne bremst, Nase hoch)
const V_LAND := 5.5             # waagerechtes Tempo beim Aufsetzen (traffic._loop_gap rechnet damit)
const VZ_LAND := 3.2            # Sinkrate beim Aufsetzen: das Kissen staucht ~0,32 m und federt ~0,2 m nach
const V_HOLD_END := 0.12        # HOLD: so langsam kommt er über dem Platz an (dann schwebt er; mit 0,35 sprang die
                                ## Mitte beim Übergang in den HOLD in einem Bild von 0,35 auf 0 m/s – 21 m/s² im Messlauf)
const TIME_STEP := 1.0 / 20.0   # Zeittabelle Θ(t): 20 Stützstellen je Sekunde mit Winkel UND Drehrate, dazwischen
                                ## kubisch (Hermite) – die Drehrate läuft ohne Knick, ein Schritt kostet eine Tempoauswertung
const TABLE_N := 96             # Stützstellen der Bahntabelle über die Schraube (0,15 π .. 1,75 π)


## Ein geplantes Manöver (ein Objekt je Wagen im Manöver). Rahmen, Form, Übergänge und die Ausgabe von pose().
class Plan:
	# Rahmen (fest ab dem Start)
	var p0 := Vector3.ZERO        # flacher Startpunkt (y = 0)
	var f := Vector3.FORWARD      # flache Fahrtrichtung beim Start
	var left := Vector3.LEFT      # links davon – dort liegt bei Rechtsverkehr die Zielspur
	var side := 3.0               # Seitenversatz zur Zielspur (Meter nach links)
	var delta := 0.0              # Abweichung der neuen Richtung von −f (Gier, GraphTraffic; im Raster 0)
	var turn := -PI               # Gier der Schraube: −π (Zielspur links) bzw. +π (rechts), + delta
	var yaw0 := 0.0
	var g0 := 0.0                 # Boden am Start ...
	var g1 := 0.0                 # ... und an der Landestelle (ohne Gelände 0)
	# Maße des Wagens
	var hl := 2.0
	var hw := 1.0
	var hh := 0.5
	var hc := 1.08                # Höhe der Karosseriemitte im Schweben (HOVER + hh)
	# Form
	var standing := false
	var r := 3.0                  # Radius des Loopings (waagerecht; Reichweite, Landestelle, Drehrate unten/oben)
	var rv := 2.4                 # ... senkrecht (SQUASH · r; Höhe des Scheitels, Pendeltempo)
	var h_in := HOP_BASE          # Hub beim Abheben (Bauch zuerst, nach der Zeit)
	var h := HOP_BASE             # Hub über dem unteren Teil der zweiten Hälfte
	var h_out := HOP_BASE         # ... in der zweiten Hälfte (HOLD: die Schwebehöhe über dem Platz)
	var tab := PackedFloat32Array()   # Sf, Sl über die Schraube (verschränkt), geteilt je Gier
	var drift := 0                # Spurwechsel nach der Kamera: +1 Zielspur vorn (früh), −1 hinten (spät), 0 neutral
	var drift_a := DRIFT_FROM     # ... Fenster (Loopingwinkel)
	var drift_b := DRIFT_FROM + DRIFT_SPAN
	var lat_k := 1.0              # Seitenweg der Schraube × lat_k = genau side (im Flug; aus dem Stand fährt drift)
	var back_nat := 6.5           # natürliche Landestelle: so weit hinter p0 (ohne Korrektur)
	var back := 6.5               # tatsächliche Landestelle hinter p0 (= back_nat − corr)
	var corr := 0.0               # Landekorrektur entlang f (Sturz gestreckt: negativ = weiter zurück)
	var hold := 0.0               # HOLD: so hoch über der Schwebelage endet der Sturz (Landeplatz besetzt)
	var shift := 0.0              # HOLD/Absetzen: so weit (in neuer Fahrtrichtung) ist er über der Spur gerückt
	var stop_ts := 0.0            # Stand: Bremszeit, wenn er beim Abheben noch rollte ...
	var stop_d := 0.0             # ... und der Weg dabei nach vorn; rollend: der Gleitweg run_e · run_t / 2 (ANFAHRT)
	var run_e := 0.0              # rollend: Gleittempo zu Beginn (Anfahrtempo minus Bahntempo), klingt ab ...
	var run_t := 0.5              # ... in so vielen Sekunden
	# Tempo und Zeit
	var v0 := 0.0
	var vp0 := 2.0                # Bahntempo beim Start
	var v_bot := 8.0
	var v_top := 4.2
	var g_eff := 3.5
	var v_end := V_LAND
	var ths := PackedFloat32Array()   # Θ zur Zeit k · TIME_STEP, letzter Eintrag 2π zur Zeit total
	var oms := PackedFloat32Array()   # dΘ/dt an denselben Stellen
	var total := 3.5
	var t_top := 1.75             # Zeit im Scheitel (Θ = π): Nachprüfung des Landeplatzes
	var t_lift := 0.2             # Zeit bei LIFT_RING (Druckring)
	var t_warn := 2.5             # Zeit bei WARN_RING (Figuren springen weg)
	var v_fin := V_LAND           # Tempo beim Aufsetzen (Bahn)
	var vz_end := VZ_LAND         # Sinkrate beim Aufsetzen (0 im HOLD)
	var drop_w := 0.3             # Fenster (rad) des letzten Absinkens ins Kissen
	var flare_end := 0.08         # Nase hoch in der Endlage (ohne extra)
	var pitch_v_end := -0.5       # Nickrate in der Endlage (rad/s) – für die Übergabe an die Nickfeder
	# Übergänge
	var entry := Vector3.ZERO     # Nicken, Gier, Rollen der Fahrlage beim Start (blendet in ENTRY_FADE aus)
	var c_off := Vector3.ZERO     # Mitte der Fahrlage minus Bahnmitte beim Start (blendet mit aus)
	var exit_tilt := Vector2.ZERO # Hangneigung (Nicken, Rollen) an der Landestelle für die NEUE Richtung
	var extra := Vector3.ZERO     # nach dem Flug (HOLD, Absetzen): Nase hoch, Heben, Rollen in der NEUEN Richtung
	# Ausgabe von pose()
	var theta := 0.0              # Loopingwinkel
	var c := Vector3.ZERO         # Karosseriemitte (Welt)
	var b := Basis.IDENTITY
	var yaw := 0.0                # Gier der Karosserie (yaw0 + Schraube)
	var air := 0.0                # Höhe der Mitte über der Schwebelage
	var track := Vector3.FORWARD  # flache Bewegungsrichtung: vor dem Scheitel f, danach −f
	var thrust := 0.0             # 0..1 für Unterbodenlicht (traffic._loop_glow)


static var _tables := {}   # turn → Sf/Sl-Tabelle
static var _shapes := {}   # "Maße|R|Stand|Seite|turn" → Formmaße (shape)


static func s3(x: float) -> float:
	var v := clampf(x, 0.0, 1.0)
	return v * v * (3.0 - 2.0 * v)


static func s5(x: float) -> float:
	var v := clampf(x, 0.0, 1.0)
	return v * v * v * (v * (6.0 * v - 15.0) + 10.0)


## Nachlauf der Nase (Bauch zuerst) bzw. Vorlauf am Ende: 0 bei 0 und ab NOSE_LAG_END, Steigung höchstens NOSE_LAG.
static func _lag(x: float) -> float:
	if x >= NOSE_LAG_END:
		return 0.0
	var k := 1.0 - x / NOSE_LAG_END
	return NOSE_LAG * x * k * k


## Kleinster Radius, der noch wie ein Looping aussieht.
static func r_min(length: float) -> float:
	if length > MAX_LENGTH:
		return INF
	return maxf(R_MIN_ABS, R_MIN_FACTOR * length)


## Reicht der Radius r für einen Wagen dieser Länge? Mit 1 mm Spiel: fit_radius legt große Kästen GENAU auf r_min, und
## die Maße kommen mal als Vector3 (32 bit), mal als float (64 bit) an – 0,37 · 4,81 unterschied sich dann in der
## siebten Stelle, und kein einziger Transporter wendete mehr in der Luft (Messlauf: 6833 Ablehnungen).
static func loopable(r: float, length: float) -> bool:
	return r >= r_min(length) - 0.001


## Radius, bei dem die Karosseriemitte im Scheitel gerade den Look-Deckel erreicht (siehe LOOK_FACADE).
static func look_radius(dims: Vector3) -> float:
	return look_rv(dims) / SQUASH


## Senkrechter Radius, bei dem die Karosseriemitte im Scheitel gerade den Look-Deckel erreicht.
static func look_rv(dims: Vector3) -> float:
	# Im Scheitel hängt er QUER zur Straße (Schraube): zur Hauswand hin ragt die halbe Länge, nicht die halbe Breite.
	# Voll angerechnet flöge die Limousine gut 1 m tiefer – der Mittelwert, weil nur ein Ende zur fernen Wand zeigt
	# und die Kamera schräg (45°) auf die Straße blickt.
	var hw := 0.25 * (dims.x + dims.y)
	var hh := dims.z * 0.5
	var cap := (LOOK_FACADE - LOOK_LANE - hw) / LOOK_SHIFT - hh - LOOK_MARGIN
	return (cap - HOVER - hh) * 0.5


## Senkrechter Radius zum waagerechten r: SQUASH · r, aber nie über dem Look-Deckel – lange Kästen (r = R_WIND · Länge
## liegt über look_radius) fliegen dafür ein flacheres Oval, höchstens bis SQUASH_MIN · r.
static func rv_for(dims: Vector3, r: float) -> float:
	return clampf(look_rv(dims), SQUASH_MIN * r, SQUASH * r)


## Größter Radius, bei dem die höchste Ecke unter ceiling (über der Fahrbahn) bleibt: erst geschlossen (Richterformel,
## oben ragt die schräg stehende Länge hoch), dann über dieselbe Lagefunktion nachgeprüft und in 5-cm-Schritten gesenkt;
## dazu der Look-Deckel für große Kästen. Kosten: bis zu einige Dutzend × 91 Lagen – traffic.gd merkt sich das Ergebnis
## je Typ, Deckenstufe und Stand.
static func fit_radius(dims: Vector3, ceiling: float, standing: bool) -> float:
	var hl := dims.x * 0.5
	var hh := dims.z * 0.5
	var a := ceiling - (0.20 if standing else 0.15) - HOVER - hh
	# Kreisformel als Obergrenze für den flacheren Looping (÷ SQUASH), dann schrittweise gesenkt
	var r := minf(R_MAX, (a * a - hh * hh - hl * hl) / maxf(2.0 * a + 2.0 * hh, 0.1) / SQUASH)
	for i in 90:
		if r < 0.8:
			break
		var probe := make(Vector3.ZERO, Vector3.FORWARD, 3.0, dims, 0.0 if standing else 8.0, r, standing, 0.0, 0.0)
		if _top(probe, 91) <= ceiling:
			break
		r -= 0.05
	# Look-Deckel: nicht höher als nötig – aber nie enger als R_WIND · Länge (dafür flacher, rv_for), sonst kein Windrad
	var look := look_radius(dims)
	if look < r:
		r = maxf(look, minf(r, maxf(R_WIND * dims.x, r_min(dims.x))))
	return r


## Plan anlegen. p0/f flach, side = Seitenversatz zur Zielspur nach links, dims = (Länge, Breite, Höhe), v0 = Tempo
## beim Start, r = Radius (fit_radius), g0/g1 = Boden an Start und Landestelle, panic = schneller und höher im Scheitel,
## drift = Spurwechsel aus dem Stand nach der Kamera (+1: Zielspur liegt der Kamera näher – früh hinüber; −1: ferner – spät; 0 neutral).
## Landet zunächst an der natürlichen Stelle (back_nat); set_landing verschiebt sie.
static func make(p0: Vector3, f: Vector3, side: float, dims: Vector3, v0: float, r: float, standing: bool,
		g0: float, g1: float, panic := false, delta := 0.0, drift := 0) -> Plan:
	var plan := Plan.new()
	var flat := Vector3(f.x, 0.0, f.z)
	plan.f = flat.normalized() if flat.length_squared() > 0.0001 else Vector3.FORWARD
	plan.p0 = Vector3(p0.x, 0.0, p0.z)
	plan.left = Vector3.UP.cross(plan.f)
	plan.side = side
	plan.delta = delta
	# Drehrichtung zur Zielspur hin (Runde 4): Mit Gier −π trägt die Schraube ihn nach links, mit +π nach rechts
	plan.turn = (-PI if side >= 0.0 else PI) + delta
	plan.yaw0 = atan2(-plan.f.x, -plan.f.z)
	plan.hl = dims.x * 0.5
	plan.hw = dims.y * 0.5
	plan.hh = dims.z * 0.5
	plan.hc = HOVER + plan.hh
	plan.g0 = g0
	plan.g1 = g1
	plan.standing = standing
	plan.r = maxf(r, 0.5)
	plan.rv = rv_for(dims, plan.r)
	plan.drift = signi(drift)
	if plan.drift > 0:
		plan.drift_a = DRIFT_EARLY_FROM
		plan.drift_b = DRIFT_EARLY_FROM + DRIFT_EARLY_SPAN
	elif plan.drift < 0:
		plan.drift_a = DRIFT_LATE_FROM
		plan.drift_b = DRIFT_LATE_FROM + DRIFT_LATE_SPAN
	plan.h = maxf(HOP_BASE, HOP_PER_HL * plan.hl - HOP_OFF)
	plan.h_in = maxf(HOP_BASE, HOP_PER_HL * plan.hl + HOP_PER_HH * plan.hh - HOP_OFF)
	plan.h_out = plan.h
	plan.v0 = maxf(v0, 0.0)
	var vb := V_BOT_STAND if standing else (V_BOT_PANIC if panic else clampf(plan.v0, V_BOT_MIN, V_BOT_MAX))
	plan.v_bot = minf(vb, OMEGA_BOT * clampf(OMEGA_R_REF, plan.r, OMEGA_BOOST * plan.r))
	plan.v_top = minf(V_TOP_PANIC if panic else V_TOP, V_TOP_RATIO * plan.v_bot)
	plan.g_eff = (plan.v_bot * plan.v_bot - plan.v_top * plan.v_top) / (4.0 * plan.rv)
	if standing:
		plan.vp0 = RAMP_STAND0
		plan.stop_ts = plan.v0 / STOP_DECEL
		plan.stop_d = 0.5 * plan.v0 * plan.stop_ts
	else:
		# ANFAHRT: Die Bahn beginnt langsam, den Rest des Anfahrtempos trägt das Gleiten (siehe ENTRY_PATH)
		plan.vp0 = minf(ENTRY_PATH * plan.v_bot, plan.v0)
		plan.run_e = maxf(0.0, plan.v0 - plan.vp0)
		plan.run_t = clampf(1.5 * maxf(plan.run_e, plan.v_bot - plan.vp0) / ENTRY_ACCEL, DRIFT_T_MIN, DRIFT_T_MAX)
		plan.stop_d = 0.5 * plan.run_e * plan.run_t
	plan.tab = _table(plan.turn)
	if standing:
		# Auf der Stelle: die Mitte folgt nicht der Bahn, nur dem Bremsweg und STAND_BACK (siehe pose_theta)
		plan.back_nat = STAND_BACK - plan.stop_d
	else:
		var end := _path(plan, TAU)
		plan.lat_k = plan.side / (plan.r * end.y) if absf(plan.r * end.y) > 0.5 else 0.0
		plan.back_nat = -plan.r * end.x - plan.stop_d
	plan.back = plan.back_nat
	_timing(plan)
	return plan


## Landestelle festlegen: back = so weit hinter p0 (entlang f), hold = Höhe über der Schwebelage am Ende (HOLD über
## einem besetzten Platz, dann bremst er dort fast auf 0). Darf bis zum Scheitel geändert werden – die Korrektur wirkt
## erst ab CORR_FROM, die Schwebehöhe ab 1,2 π, die Bremsung erst im Abfangen: Die Zeittabelle bis zum Scheitel bleibt
## Bild für Bild dieselbe (traffic: Nachprüfung im Scheitel).
static func set_landing(plan: Plan, back: float, hold: float) -> void:
	plan.corr = clampf(plan.back_nat - back, -CORR_BACK, CORR_FWD * plan.r)
	plan.back = plan.back_nat - plan.corr
	var h := maxf(hold, 0.0)
	if h == plan.hold:
		return   # nur weiter/näher: das Tempo hängt nicht davon ab (die Zeittabelle bleibt)
	plan.hold = h
	plan.h_out = plan.hold if plan.hold > 0.0 else plan.h
	plan.v_end = V_HOLD_END if plan.hold > 0.0 else V_LAND
	_timing(plan)


## Bereich, in dem set_landing die Landestelle legen kann (hinter p0).
static func back_min(plan: Plan) -> float:
	return plan.back_nat - CORR_FWD * plan.r


static func back_max(plan: Plan) -> float:
	return plan.back_nat + CORR_BACK


## Lage beim Start festhalten, damit t = 0 exakt die Lage aus traffic._place ergibt: pitch0/yaw_off/roll0 sind die
## Euler-Anteile der Fahrlage (Nicken + Federnicken, Gierabweichung zu yaw0 + Drift, Rollen + Kurvenneigung), xf der
## aktuelle Knoten. Beides blendet in ENTRY_FADE aus – kein Sprung, kein Slerp.
static func set_entry(plan: Plan, xf: Transform3D, pitch0: float, yaw_off: float, roll0: float) -> void:
	plan.entry = Vector3(pitch0, yaw_off, roll0)
	var node_centre := xf.origin + xf.basis.y * plan.hh
	var path_centre := plan.p0 + Vector3.UP * (plan.g0 + plan.hc)
	plan.c_off = node_centre - path_centre


## Flache Landestelle (Mitte der Zielspur).
static func land_point(plan: Plan) -> Vector3:
	return plan.p0 + plan.f * (-plan.back - plan.shift) + plan.left * plan.side


## So weit vor p0 kommt die Karosserie in niedriger Höhe (unter LOW) höchstens (Mitte + Ausdehnung).
static func front_reach(plan: Plan) -> float:
	return float(shape(plan)["front_low"]) + plan.stop_d


## Nase hoch (rad, in der neuen Richtung) in der Endlage samt extra – für die Übergabe an die Nickfeder.
static func end_pitch(plan: Plan) -> float:
	return plan.flare_end + plan.extra.x


## Loopingwinkel zur Zeit t (Zeittabelle, Hermite zwischen den Stützstellen).
static func theta_at(plan: Plan, t: float) -> float:
	if t <= 0.0:
		return 0.0
	if t >= plan.total:
		return TAU
	var n := plan.ths.size() - 1
	var i := mini(int(t / TIME_STEP), n - 1)
	var t0 := float(i) * TIME_STEP
	var h := (plan.total - t0) if i == n - 1 else TIME_STEP
	var u := clampf((t - t0) / maxf(h, 0.00001), 0.0, 1.0)
	var u2 := u * u
	var u3 := u2 * u
	return (2.0 * u3 - 3.0 * u2 + 1.0) * plan.ths[i] + (u3 - 2.0 * u2 + u) * h * plan.oms[i] 		+ (3.0 * u2 - 2.0 * u3) * plan.ths[i + 1] + (u3 - u2) * h * plan.oms[i + 1]


## Zeit, zu der Θ = theta erreicht ist (Umkehrung der Zeittabelle).
static func time_at(plan: Plan, theta: float) -> float:
	var n := plan.ths.size() - 1
	if theta <= 0.0 or n < 1:
		return 0.0
	if theta >= TAU:
		return plan.total
	var lo := 0
	var hi := n
	while hi - lo > 1:
		var mid := (lo + hi) >> 1
		if plan.ths[mid] < theta:
			lo = mid
		else:
			hi = mid
	var t_lo := float(lo) * TIME_STEP
	var t_hi := plan.total if hi == n else float(hi) * TIME_STEP
	var span := plan.ths[hi] - plan.ths[lo]
	return lerpf(t_lo, t_hi, (theta - plan.ths[lo]) / span) if span > 0.0 else t_lo


## Lage zur Zeit t (0 .. total): setzt plan.theta, c, b, yaw, air, track, thrust. Danach guard() mit dem Boden unter
## plan.c und transform() für den Knoten.
static func pose(plan: Plan, t: float) -> void:
	pose_theta(plan, theta_at(plan, t), t)


## Lage bei Loopingwinkel th; t = Manöverzeit (Eintritt, Hub und Nasetauchen beim Abheben, Gleiten bzw. Bremsen aus
## dem Stand; groß = alles davon abgeschlossen). Proben ohne echte Zeit (shape, fit_radius) übergeben 1000.
static func pose_theta(plan: Plan, th: float, t: float) -> void:
	plan.theta = th
	var psi := plan.turn * _twist(th)
	var along := plan.corr * s5((th - CORR_FROM) / CORR_SPAN) - plan.shift
	var drift_u := clampf((th - plan.drift_a) / (plan.drift_b - plan.drift_a), 0.0, 1.0)
	var lat := 0.0
	var phi := 0.0
	if plan.standing:
		lat = plan.side * s5(drift_u)
		phi = LEAN * sin(TAU * drift_u)
		# Aus dem Stand AUF DER STELLE: Die Mitte folgt nicht der Bahn – sie steigt senkrecht, dreht rückwärts über das
		# Dach und kommt fast am selben Fleck (STAND_BACK dahinter) auf der Gegenspur herunter. Rollte er noch, bremst er
		# dabei auf null (Weg stop_d nach vorn). Vorher lief die Mitte die Looping-Bahn rückwärts und landete 7–9 m
		# hinter dem Start: aus der Kamera derselbe Salto wie aus der Fahrt (Prüfung Runde 3).
		if t < plan.stop_ts:
			along += plan.v0 * t - plan.v0 * t * t / (2.0 * plan.stop_ts)
		else:
			along += plan.stop_d
		along -= STAND_BACK * s5(th / TAU)
	else:
		var s := _path(plan, th)
		along += plan.r * s.x + _run(plan, t)
		lat = plan.r * s.y * plan.lat_k
	# Hub: beim Abheben nach der ZEIT (Bauch zuerst, aus dem Stand doppelt), abgebaut ab 0,45 π, und über dem unteren Teil
	# der zweiten Hälfte – lange Kästen stehen im Abfangen schräg und brauchen dort Luft. Am Ende sinkt er in drop_w mit
	# VZ_LAND ins Kissen (nicht im HOLD).
	var lift_in := s5(t / (HOP_TIME_STAND if plan.standing else HOP_TIME))
	var bump_in := lift_in * (1.0 - s5((th - 0.45 * PI) / (0.45 * PI)))
	var out := plan.h_out * s5((th - 1.2 * PI) / (0.6 * PI))
	if plan.drop_w > 0.0:
		var u := clampf((th - (TAU - plan.drop_w)) / plan.drop_w, 0.0, 1.0)
		out -= plan.h_out * u * u
	var up := plan.rv * (1.0 - cos(th)) + plan.h_in * bump_in * (2.0 if plan.standing else 1.0) + out
	var thb := _body_pitch(plan, th, t)
	# Übergänge: Fahrlage blendet aus, Hangneigung der Landestelle ein (Endlage = Fahrlage mit Gier + π, s. oben).
	# extra (HOLD, Absetzen; sonst 0): Nase hoch, Heben und Rollen in der NEUEN Richtung
	var w := 1.0 - s3(t / ENTRY_FADE)
	var e := s3((th - EXIT_FROM) / EXIT_SPAN)
	thb += w * plan.entry.x + e * plan.exit_tilt.x + plan.extra.x
	phi += w * plan.entry.z + e * plan.exit_tilt.y + plan.extra.z
	up += plan.extra.y
	# Boden unter der Bahn: bis zum Scheitel der am Start, danach gleitend der an der Landestelle. So springt nichts,
	# wenn traffic im Scheitel die Landestelle (und damit g1) festlegt.
	var base := plan.g0
	if th > PI:
		base = lerpf(plan.g0, plan.g1, s5((th - PI) / PI))
	plan.c = plan.p0 + plan.f * along + plan.left * lat + Vector3.UP * (base + plan.hc + up) + plan.c_off * w
	plan.yaw = plan.yaw0 + psi
	plan.b = Basis.from_euler(Vector3(thb, plan.yaw + w * plan.entry.y, phi))
	# Drehpunkt zum Ende hin von der Karosseriemitte auf den Ursprung (Unterseite) legen: _place dreht um den Ursprung.
	# Sonst stünde die Mitte beim Aufsetzen mit der Nase hoch um hh·sin(Nicken) woanders als im nächsten _place –
	# Testlauf: Transporter 10 cm Sprung im Übergabebild (63 m/s² „Beschleunigung“ in einem Bild).
	plan.c += (plan.b.y - Vector3.UP) * (plan.hh * e)
	plan.air = up
	plan.track = plan.f if th < PI else -plan.f
	plan.thrust = _thrust(th)


## Gleitweg geradeaus beim rollenden Abheben (siehe ENTRY_PATH): Tempo run_e · (1 − s3(t / run_t)), also Weg
## run_e · run_t · (x − x³ + x⁴/2) mit x = t / run_t, danach fest stop_d (= run_e · run_t / 2, in back_nat enthalten).
static func _run(plan: Plan, t: float) -> float:
	if plan.run_e <= 0.0:
		return 0.0
	var x := t / plan.run_t
	if x >= 1.0:
		return plan.stop_d
	var x3 := x * x * x
	return plan.run_e * plan.run_t * (x - x3 + 0.5 * x3 * x)


## Nicken der Karosserie (+ = Nase hoch, 0 → 2π): Bahnwinkel, am Anfang Nachlauf (Bauch zuerst, nicht aus dem Stand),
## am Ende Vorlauf (liegt früh flach), Nase taucht beim Abheben (nach der Zeit t), hoch beim Abfangen.
static func _body_pitch(plan: Plan, th: float, t: float) -> float:
	var thb := th
	var rest := TAU - th
	if not plan.standing and th < NOSE_LAG_END:
		thb -= _lag(th)
	elif rest < NOSE_LAG_END:
		thb += _lag(rest)
	thb -= NOSE_DIP * (s3(t / DIP_IN) if t < DIP_IN else 1.0 - s3((t - DIP_IN) / DIP_OUT))
	if plan.hold > 0.0:
		thb += HOLD_FLARE * s3((th - 1.75 * PI) / (0.25 * PI))
	else:
		thb += FLARE * sin(0.8 * PI * clampf((th - FLARE_FROM) / FLARE_SPAN, 0.0, 1.0))
	return thb


## Schub (Unterbodenlicht): voll beim Abheben, matt im Scheitel, kräftig im Abfangen hoch über der Fahrbahn – und zum
## Aufsetzen hin wieder matt. Die Prüfung sah den Müllwagen beim Aufsetzen im eigenen blauen Licht samt Spiegelung auf
## der nassen Fahrbahn „verschwimmen“: Je näher das Licht dem Boden kommt, desto heller wird sein Fleck ohnehin.
static func _thrust(th: float) -> float:
	if th <= PI:
		var k := 0.5 + 0.5 * cos(th)
		return 0.2 + 0.8 * k * k
	var brake := 0.5 * sin(PI * clampf((th - 1.55 * PI) / (0.35 * PI), 0.0, 1.0))
	return (0.2 + brake) * (1.0 - s3((th - 1.86 * PI) / (0.14 * PI)))


## Anteil der Schraube (0 → 1) bei Loopingwinkel th: zwei Vierteldrehungen (Hochziehen, Sturz).
static func _twist(th: float) -> float:
	return TWIST_UP_SHARE * s3((th - TWIST_UP_FROM) / (TWIST_UP_TO - TWIST_UP_FROM)) \
		+ (1.0 - TWIST_UP_SHARE) * s3((th - TWIST_DOWN_FROM) / (TWIST_DOWN_TO - TWIST_DOWN_FROM))


## Bahntabelle: (Sf, Sl) = ∫ cos τ · (cos ψ, sin ψ) dτ. Außerhalb der Schraube geschlossen, darin TABLE_N Stützstellen.
static func _path(plan: Plan, th: float) -> Vector2:
	if th <= TWIST_UP_FROM:
		return Vector2(sin(th), 0.0)
	var n := TABLE_N
	if th >= TWIST_DOWN_TO:
		var ds := sin(th) - sin(TWIST_DOWN_TO)
		return Vector2(plan.tab[2 * n] + cos(plan.turn) * ds, plan.tab[2 * n + 1] + sin(plan.turn) * ds)
	var x := (th - TWIST_UP_FROM) / (TWIST_DOWN_TO - TWIST_UP_FROM) * float(n)
	var i := mini(int(x), n - 1)
	var k := x - float(i)
	return Vector2(lerpf(plan.tab[2 * i], plan.tab[2 * i + 2], k), lerpf(plan.tab[2 * i + 1], plan.tab[2 * i + 3], k))


static func _table(turn: float) -> PackedFloat32Array:
	var key := "%.4f" % turn
	if _tables.has(key):
		return _tables[key]
	var a := TWIST_UP_FROM
	var bb := TWIST_DOWN_TO
	var tab := PackedFloat32Array()
	tab.resize(2 * (TABLE_N + 1))
	var sf := sin(a)
	var sl := 0.0
	tab[0] = sf
	tab[1] = 0.0
	var step := (bb - a) / float(TABLE_N)
	var sub := 8
	var hs := step / float(sub)
	for i in TABLE_N:
		for k in sub:
			# Simpson je Teilschritt
			var t0 := a + step * float(i) + hs * float(k)
			var q0 := _integrand(t0, turn)
			var q1 := _integrand(t0 + 0.5 * hs, turn)
			var q2 := _integrand(t0 + hs, turn)
			sf += hs / 6.0 * (q0.x + 4.0 * q1.x + q2.x)
			sl += hs / 6.0 * (q0.y + 4.0 * q1.y + q2.y)
		tab[2 * i + 2] = sf
		tab[2 * i + 3] = sl
	_tables[key] = tab
	return tab


static func _integrand(tau: float, turn: float) -> Vector2:
	var psi := turn * _twist(tau)
	return Vector2(cos(tau) * cos(psi), cos(tau) * sin(psi))


## Bahntempo (m/s) bei Θ und Manöverzeit t: Pendel zwischen v_bot und v_top, am Anfang von vp0 aus hochgefahren
## (rollend mit derselben Kurve, mit der das Gleiten _run abklingt; aus dem Stand linear), am Ende auf v_end gebremst.
static func _speed(plan: Plan, th: float, t: float) -> float:
	var y := plan.rv * (1.0 - cos(th))
	var v2 := plan.v_bot * plan.v_bot - 2.0 * plan.g_eff * y
	if th > PI:
		v2 = plan.v_top * plan.v_top + DIVE_GAIN * 2.0 * plan.g_eff * (2.0 * plan.rv - y)   # Sturz: gebremst (DIVE_GAIN)
	var v := sqrt(maxf(plan.v_top * plan.v_top, v2))
	if plan.standing:
		v = minf(v, plan.vp0 + RAMP_STAND * t)
	else:
		v = minf(v, plan.vp0 + (plan.v_bot - plan.vp0) * s3(t / plan.run_t))
	return minf(v, sqrt(plan.v_end * plan.v_end + 2.0 * BRAKE * plan.r * maxf(0.0, TAU - th)))


## Zeittabelle Θ(t) und alles, was davon abhängt: Dauer, Scheitelzeit, Tempo und Sinkrate beim Aufsetzen, Nickrate in
## der Endlage. Adams-Bashforth 2 (erster Schritt Heun): EINE Tempoauswertung je Schritt – ein neuer Plan kostet so
## ~70 Auswertungen statt 220 (Messung: make + set_landing 490 µs, das zahlte jeder Versuch).
static func _timing(plan: Plan) -> void:
	var ths := PackedFloat32Array()
	var oms := PackedFloat32Array()
	var inv_r := 1.0 / plan.r
	var th := 0.0
	var t := 0.0
	var om := maxf(_speed(plan, 0.0, 0.0), 0.05) * inv_r
	var om_prev := om
	ths.append(0.0)
	oms.append(om)
	var done := false
	for i in 1200:
		var nxt := 0.0
		if i == 0:
			var om_e := maxf(_speed(plan, th + TIME_STEP * om, TIME_STEP), 0.05) * inv_r
			nxt = th + TIME_STEP * 0.5 * (om + om_e)
		else:
			nxt = th + TIME_STEP * (1.5 * om - 0.5 * om_prev)
		if nxt >= TAU:
			plan.total = t + TIME_STEP * (TAU - th) / maxf(nxt - th, 0.00001)
			ths.append(TAU)
			oms.append(maxf(_speed(plan, TAU, plan.total), 0.05) * inv_r)
			done = true
			break
		t += TIME_STEP
		th = nxt
		om_prev = om
		om = maxf(_speed(plan, th, t), 0.05) * inv_r
		ths.append(th)
		oms.append(om)
	if not done:
		plan.total = t + TIME_STEP
		ths.append(TAU)
		oms.append(om)
	plan.ths = ths
	plan.oms = oms
	plan.t_top = time_at(plan, PI)
	plan.t_lift = time_at(plan, LIFT_RING)
	plan.t_warn = time_at(plan, WARN_RING)
	plan.v_fin = _speed(plan, TAU, plan.total)
	var om_end := plan.v_fin * inv_r
	if plan.hold > 0.0:
		plan.drop_w = 0.0
		plan.vz_end = 0.0
		plan.flare_end = HOLD_FLARE
		plan.pitch_v_end = (1.0 - NOSE_LAG) * om_end
	else:
		# Letztes Absinken ins Kissen: h_out in drop_w (quadratisch, oben ohne Knick) mit Endsinkrate VZ_LAND
		plan.drop_w = clampf(2.0 * plan.h_out * om_end / VZ_LAND, 0.06 * PI, 0.3 * PI)
		plan.vz_end = 2.0 * plan.h_out * om_end / plan.drop_w
		plan.flare_end = FLARE * sin(0.8 * PI)
		plan.pitch_v_end = (1.0 - NOSE_LAG + 0.8 * PI / FLARE_SPAN * FLARE * cos(0.8 * PI)) * om_end


## Bodenschutz: Die tiefste Ecke der Kiste (exakt: hw·|x.y| + hh·|y.y| + hl·|z.y| unter der Mitte) bleibt
## GROUND_CLEAR über ground. Wirkt nur am Hang und in der flachen Stufe (wenige Zentimeter). Liefert den Hub.
static func guard(plan: Plan, ground: float) -> float:
	var bb := plan.b
	var reach := plan.hw * absf(bb.x.y) + plan.hh * absf(bb.y.y) + plan.hl * absf(bb.z.y)
	var lift := ground + GROUND_CLEAR - (plan.c.y - reach)
	if lift > 0.0:
		plan.c.y += lift
		plan.air += lift
		return lift
	return 0.0


## Knotentransformation: Der Ursprung eines Wagens ist die Mitte der Unterseite, gedreht wird um die Karosseriemitte.
static func transform(plan: Plan) -> Transform3D:
	return Transform3D(plan.b, plan.c - plan.b.y * plan.hh)


## Höchste Ecke über flachem Boden (samples Loopingwinkel, ohne Eintritt) – für fit_radius.
static func _top(plan: Plan, samples: int) -> float:
	var top := -INF
	for i in samples + 1:
		pose_theta(plan, TAU * float(i) / float(samples), 1000.0)
		var bb := plan.b
		var ry := plan.hw * absf(bb.x.y) + plan.hh * absf(bb.y.y) + plan.hl * absf(bb.z.y)
		top = maxf(top, plan.c.y + maxf(0.0, GROUND_CLEAR - (plan.c.y - ry)) + ry)
	return top


## Prüfen (Tests): Vector3(höchste Ecke, tiefste Ecke vor dem Bodenschutz, größter Hub durch ihn) über samples Zeitpunkte.
static func scan(plan: Plan, samples: int) -> Vector3:
	var top := -INF
	var low := INF
	var most := 0.0
	for i in samples + 1:
		pose(plan, plan.total * float(i) / float(samples))
		var bb := plan.b
		var reach_y := plan.hw * absf(bb.x.y) + plan.hh * absf(bb.y.y) + plan.hl * absf(bb.z.y)
		var lo := plan.c.y - reach_y
		var lift := maxf(0.0, GROUND_CLEAR - lo)
		low = minf(low, lo)
		most = maxf(most, lift)
		top = maxf(top, plan.c.y + lift + reach_y)
	return Vector3(top, low, most)


## FORMMASSE je Maße, Radius, Stand, Seitenversatz (einmal gerechnet, dann gemerkt; ~2 ms beim ersten Mal). Relativ zu
## p0, flacher Boden, Landung ohne Korrektur:
##   top        höchste Ecke
##   front_low  so weit vorn (entlang f) reicht die Karosserie, solange ihre Unterkante unter LOW liegt
##   front_all / back_all  vorderster / hinterster Punkt überhaupt (Kopffreiheit)
##   side_h     tiefste Höhe, in der die Karosserie nach dem Scheitel in die EIGENE Spur ragt – weiter als die
##              Mittellinie (0,15 m Spiel) bzw. weiter als im Stand auf der Zielspur. Lange/breite Kästen (Transporter
##              1,7 m, Laster 1,9 m, Taxi 1,9 m) tun das tief im Sturz; traffic sperrt dann Hohe dahinter (SIDE).
##   side_from / side_to  entlang f von wo bis wo das geschieht
static func shape(plan: Plan) -> Dictionary:
	var key := "%.3f|%.3f|%.3f|%.3f|%d|%.2f|%.3f|%d" % [plan.hl, plan.hw, plan.hh, plan.r, 1 if plan.standing else 0,
		plan.side, plan.turn, plan.drift]
	if _shapes.has(key):
		return _shapes[key]
	var probe := make(Vector3.ZERO, Vector3.FORWARD, plan.side, Vector3(plan.hl, plan.hw, plan.hh) * 2.0, 0.0, plan.r,
		plan.standing, 0.0, 0.0, false, plan.delta, plan.drift)
	var top := -INF
	var front_low := -INF
	var front_all := -INF
	var back_all := INF
	var side_h := INF
	var side_from := INF
	var side_to := -INF
	var thr := minf(0.5 * probe.side - 0.15, probe.side - probe.hw - 0.05)
	var n := 120
	for i in n + 1:
		var th := TAU * float(i) / float(n)
		pose_theta(probe, th, 1000.0)
		var bb := probe.b
		var c := probe.c
		var ry := probe.hw * absf(bb.x.y) + probe.hh * absf(bb.y.y) + probe.hl * absf(bb.z.y)
		var ra := probe.hw * absf(bb.x.z) + probe.hh * absf(bb.y.z) + probe.hl * absf(bb.z.z)
		var lift := maxf(0.0, GROUND_CLEAR - (c.y - ry))
		var along := -c.z   # f = FORWARD = −Z
		top = maxf(top, c.y + lift + ry)
		front_all = maxf(front_all, along + ra)
		back_all = minf(back_all, along - ra)
		if c.y + lift - ry < LOW:
			front_low = maxf(front_low, along + ra)
		if th > PI:
			# Gitter 3 × 3 × 3 über die Kiste: links = −x (f = −Z)
			for ix in 3:
				for iy in 3:
					for iz in 3:
						var p := c + bb.x * (probe.hw * float(ix - 1)) + bb.y * (probe.hh * float(iy - 1)) \
							+ bb.z * (probe.hl * float(iz - 1))
						if -p.x < thr:
							side_h = minf(side_h, p.y + lift)
							side_from = minf(side_from, -p.z)
							side_to = maxf(side_to, -p.z)
	var result := {"top": top, "front_low": front_low, "front_all": front_all, "back_all": back_all,
		"side_h": side_h, "side_from": side_from, "side_to": side_to}
	_shapes[key] = result
	return result
