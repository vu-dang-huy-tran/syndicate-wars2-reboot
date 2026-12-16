extends RefCounted
## npc_tactics.gd – STELLUNGSWECHSEL IM GEFECHT. Nutzer 2026-10-06: „warum tendieren npcs oft beim kampf stehen zu
## bleiben und zu schießen. die sollen ihre positionen verändern. das muss wie ein echter kampf aussehen“.
##
## WARUM SIE STANDEN: npc_combat._engage kannte genau eine Regel – heran bis 0,8 × Reichweite, dann alle 0,6 s
## move_to(eigene Stelle). Festgenagelt, und jedes dieser Anhalten war eine Wegsuche (~0,7 ms, gemessen 2026-09-25):
## 30 stehende Kämpfer kosteten ~50 Wegsuchen je Sekunde, ein gemeinsam gereizter Trupp alle im selben Bild.
##
## JETZT führt diese Datei jeden Kämpfer, der sein Ziel sieht und erreicht (npc_combat._engage ruft tick() je Bild):
##   PARKEN         walker.park() statt move_to: stehen ohne Wegsuche.
##   KAMPFSCHRITTE  walker.hop_to: gerade, ohne Navigation. Den Punkt prüft vorher _spot_ok (Gehweg, Hausgrundriss,
##                  Abstand zu Nachbarn, Schusslinien der Kameraden, Granaten) und danach höchstens RAYS_PER_DECISION
##                  Strahlen (Weg frei, Sicht vom neuen Platz).
##     DASH     in der Feuerpause 2,5–4,5 m zur Seite rennen, OHNE zu schießen – angekommen stehend weiter (Stehgenauigkeit)
##     STRAFE, BACK, ADVANCE  mit dem Feuerstoß gehen und dabei schießen (Gehstreuung, walker.aim_spread)
##     DODGE    nach einem Treffer zur Seite springen (DODGE_CHANCE, höchstens alle DODGE_GAP Sekunden)
##     CLEAR    Kamerad oder Wand in der Schusslinie: zur Seite treten statt ewig zu warten; nach CLEAR_TRIES heran
##     BOUND    Vorrücken im Sprung (Leapfrog): höchstens ein Drittel eines Trupps läuft, die anderen geben Feuerschutz
##     COVER    hinter HOHE Deckung – Automat, Litfaßsäule, Baum, Kiosk, hoher stehender Wagen, Hausecke – und dort im
##              Wechsel VERSTECKEN (HIDE, in der Feuerpause) und HERVORTRETEN (PEEK, für den Feuerstoß)
##     FLANK    der Hitzkopf eines Trupps ab FLANK_TEAM schlägt FLANK_TIME Sekunden lang einen Bogen um den Gegner
##     RETREAT  stark verletzt (RETREAT_HP) rückwärts gehend und feuernd zurück, zur Deckung oder zu den eigenen Leuten
##   HERANGEHEN     außer Sicht oder Reichweite: Sieht er das Ziel, kurze gerade Sprünge (CLOSE); sonst wie bisher über
##                  die Navigation – aber aus einer Warteschlange mit Marken (NAV_RATE), höchstens eine je Bild, und das
##                  Physikbild teilt sie mit der Befreiung festgesteckter Figuren (walker.claim_nav_query).
## LEHREN (DOCTRINES, nur Zahlen): Polizei und Miliz diszipliniert (selten Gehfeuer, viel Deckung, längere Pausen), Punks
## wild (viel Gehfeuer, kürzere Abstände, wenig Deckung), Zeloten drängen vor, Priester bleiben beim Kanalisieren stehen.
## JAGD+LEBEN (2026-11-24, Nutzer zu ONSLAUGHT: „die welle soll mich jagen, sie weiß wo ich bin. nicht ich gehe zu den gegner sie
## kommen zu mir“): Lehre „horde“ nach FIGURENART (Meta ons_wave, nur WaveDirector._spawn_foot setzt sie – solo und online gleich):
## keine Leine um den Gefechtsbeginn (begin), keine Deckung, kein Rückzug, keine Punk-Moral, Herangehen im Lauf (HORDE_SPEED),
## Ortswechsel = Vorrücken (BOUND) bis Bandanfang + 1 m, zu weit weg Gehfeuer vorwärts (on_burst_start).
## NUR HOHE DECKUNG (Nutzer): keine Hocke, keine kleineren Trefferkörper – Tonne, Kiste, Bank, Limousine sind keine.
## DAZU (Nutzer 2026-10-06):
##   GRANATEN  Wer eine geworfene Granate oder eine gelegte Zeitladung (High Explosive, Ion Mine) SIEHT, rennt nach
##             SCATTER_DELAY davon (combat.grenade_thrown) – die Stelle bleibt bis zur Zündung gesperrt (_danger).
##   MORAL     Punks (Unguided) brechen nach schweren Verlusten in der Nähe (oder schwer verletzt) aus und fliehen ein paar
##             Sekunden – die bekannte Panik, geradeaus weg ohne Navigation (Spielerentscheidung). Danach kommen sie
##             zurück, solange sie gereizt sind. Polizei, Miliz, Kirche und Syndikat halten.
## AUSGENOMMEN (tick gibt false, npc_combat nimmt den alten Weg, hält aber mit park statt move_to): Posten (lookout,
## hold_still), Sturmtrupps fremder Etagen, Psycho, Kontrollierte (hold_still), Insassen und wer in einem Haus, auf einer Etage oder
## einem Dach steht. Gezielt wird wie bisher: Zielwahl, Polizei nur gegen Schützen, Bund, Tarnung und die Gefolge-Regeln
## bleiben in npc_combat. Maschinen als Ziel: nur seitliche Sprünge (DASH) und Ausweichen – Deckung am Boden hilft gegen
## eine Drohne nicht.
## KOSTEN (Grundregel aus dem Gefecht vom 25.09.: nie closest_point oder Wegsuche je Kandidat, je Tick oder je Schuss):
## tick wenige µs je Kämpfer; höchstens DECISIONS_PER_FRAME Entscheidungen je Bild (≤ MAX_CAND Kandidaten analytisch,
## ≤ RAYS_PER_DECISION Strahlen); geparkte und springende Figuren fragen den NavigationServer gar nicht. Zähler: stats().
## Neue Zufallszahlen nur im Gefecht (begin, Entscheidungen, Granate, Moral) – ohne Kampf zieht diese Datei keine.

const Config = preload("res://scripts/config.gd")
const Terrain = preload("res://scripts/world/terrain.gd")
const Walker = preload("res://scripts/characters/walker.gd")
const VehicleBuilder = preload("res://scripts/vehicles/vehicle_builder.gd")
## Multiplayer Stufe 0 (2026-11-17): Register aller Trupps – der Seitenschlüssel der Spielerseite gilt je Team (_squad_key: Team 1
## wörtlich "squad" wie bisher, sonst "squad<Team>"), die Agenten im Nachbar-Zwischenspeicher kommen aus Squads.all_agents().
const Squads = preload("res://scripts/net/squads.gd")

## Hauptschalter (A/B-Vergleich): false = npc_combat legt kein NpcTactics an – das alte Verhalten.
const NPC_TACTICS := true
## Schießen im Gehen (STRAFE, BACK, ADVANCE, RETREAT). false: nur stehend feuern, dazwischen rennen.
const NPC_FIRE_ON_MOVE := true
## Laufbefehle über den NavigationServer (Herangehen) für ALLE Kämpfer zusammen: Marken je Sekunde und Vorrat.
## Höchstens einer je Bild; ein Ziel neben dem Gehweg kostet zwei (closest_point plus Wegsuche).
const NAV_RATE := 6.0
const NAV_BURST := 3.0
## So viele Manöver-Entscheidungen je Bild; wer leer ausgeht, behält seinen Wunsch fürs nächste Bild.
const DECISIONS_PER_FRAME := 2
const MAX_CAND := 6                 # Kandidaten je Entscheidung (alle analytisch geprüft; Deckungen stehen vorn) ...
const VALIDATE_MAX := 3             # ... davon bekommen höchstens so viele Strahlen ...
const RAYS_PER_DECISION := 4        # ... und alle zusammen höchstens so viele (Planbudget: p99 < 250 µs)

## Arten der Bewegung (Tac.kind, Tac.want)
const MOVE_NONE := 0
const MOVE_DASH := 1
const MOVE_STRAFE := 2
const MOVE_BACK := 3
const MOVE_ADVANCE := 4
const MOVE_DODGE := 5
const MOVE_CLEAR := 6
const MOVE_BOUND := 7
const MOVE_COVER := 8
const MOVE_FLANK := 9
const MOVE_RETREAT := 10
const MOVE_HIDE := 11
const MOVE_PEEK := 12
const MOVE_SCATTER := 13
const MOVE_CLOSE := 14
const WANT_RELOCATE := 20           # nur als Wunsch: „Stellung wechseln“ – welche Art, entscheidet _relocate_kind
## Läufe ohne Feuer (holds_fire): rennen, springen, in Deckung gehen
const HOLD_MASK := ((1 << MOVE_DASH) | (1 << MOVE_DODGE) | (1 << MOVE_BOUND) | (1 << MOVE_COVER) | (1 << MOVE_FLANK)
	| (1 << MOVE_HIDE) | (1 << MOVE_PEEK) | (1 << MOVE_SCATTER) | (1 << MOVE_CLOSE))
## Halb in die Laufrichtung gedreht (face_point); sonst bleibt der Blick auf dem Ziel und die Beine laufen seitlich/rückwärts
const RUN_FACE_MASK := ((1 << MOVE_DASH) | (1 << MOVE_DODGE) | (1 << MOVE_BOUND) | (1 << MOVE_COVER) | (1 << MOVE_FLANK)
	| (1 << MOVE_SCATTER) | (1 << MOVE_CLOSE))
## Freiwillige Ortswechsel, die der Trupp begrenzt (OVERWATCH_SHARE)
const GATED_MASK := ((1 << MOVE_DASH) | (1 << MOVE_BOUND) | (1 << MOVE_COVER) | (1 << MOVE_FLANK) | (1 << MOVE_ADVANCE))
## Nur in der Feuerpause (sie stellen das Feuer ein)
const PAUSE_MASK := ((1 << MOVE_DASH) | (1 << MOVE_BOUND) | (1 << MOVE_COVER) | (1 << MOVE_FLANK))
## Gehen mit dem Feuerstoß – der Wunsch verfällt, wenn der Stoß vorbei ist
const FIREWALK_MASK := ((1 << MOVE_STRAFE) | (1 << MOVE_BACK) | (1 << MOVE_ADVANCE))
## Laufen zu Ende, auch wenn das Ziel kurz aus Sicht oder Reichweite gerät
const FINISH_MASK := ((1 << MOVE_DODGE) | (1 << MOVE_SCATTER) | (1 << MOVE_RETREAT) | (1 << MOVE_CLOSE)
	| (1 << MOVE_COVER))
## Sicht vom neuen Platz aufs Ziel nötig (Strahl auf LAYER_BUILDINGS)
const SIGHT_MASK := ((1 << MOVE_DASH) | (1 << MOVE_STRAFE) | (1 << MOVE_ADVANCE) | (1 << MOVE_BOUND) | (1 << MOVE_FLANK)
	| (1 << MOVE_CLEAR))
## Seite danach mit SIDE_FLIP wechseln (Zickzack statt Kreisen um den Gegner)
const FLIP_MASK := ((1 << MOVE_DASH) | (1 << MOVE_STRAFE) | (1 << MOVE_DODGE) | (1 << MOVE_CLEAR) | (1 << MOVE_ADVANCE))

## Tempo je Art (m/s, absolut: speed_factor von Gefolge/Trupp ändert es nicht; Verletzte bremst walker._speed_cap)
const DASH_PACE := 4.4
const STRAFE_PACE := 1.4
const BACK_PACE := 1.4
const ADVANCE_PACE := 1.8
const DODGE_PACE := 4.8
const CLEAR_PACE := 2.2
const RETREAT_PACE := 2.0
const SHUFFLE_PACE := 1.8           # HIDE <-> PEEK
const SCATTER_PACE := 5.0
const CLOSE_PACE := 3.6
const NEAR_COVER_PACE := 2.2        # Deckung keine 2 m weit: hingehen statt sprinten
const HOP_TIME_FACTOR := 1.5        # Zeitlimit eines Schritts = Strecke / Tempo × das ...
const HOP_MAX_TIME_PAD := 0.8       # ... plus das
const ARRIVE_NEAR := 1.0            # so nah am Punkt zählt ein abgebrochener Schritt trotzdem als angekommen

## Strecken (m)
const DASH_LEN := Vector2(2.5, 4.5)
const DASH_BACK := 0.8              # dabei leicht zurück
const DASH_CORR_FWD := 1.2          # zu weit weg: der Seitensprung geht etwas nach vorn ...
const DASH_CORR_BACK := 1.8         # ... zu nah: etwas zurück
const STRAFE_SIDE := 1.6
const STRAFE_FWD := 0.9
const BACK_SIDE := 1.2
const BACK_LEN := Vector2(2.0, 3.0)
const ADVANCE_SIDE := 1.5
const ADVANCE_LEN := Vector2(3.0, 4.0)
const BOUND_LEN := Vector2(3.0, 4.5)
const DODGE_LEN := Vector2(2.0, 3.0)
const CLEAR_LEN := Vector2(1.2, 2.5)
const RETREAT_LEN := Vector2(5.0, 10.0)
const RETREAT_TURN := 0.6           # rad: schräg zurück
const APPROACH_HOP := 6.0           # Herangehen bei Sicht: so lang höchstens ein gerader Sprung
const CLOSE_TURN := 0.45
const FLANK_ARC := Vector2(25.0, 40.0)   # Grad je Flankensprung um den Gegner herum ...
const FLANK_MAX_DEG := 60.0              # ... bis so weit neben der Mitte des eigenen Trupps
const FLANK_HOP_MAX := 9.0
const SIDE_FLIP := 0.65

## Takt
const MOVE_COOLDOWN := Vector2(1.6, 3.4)    # nach einem freiwilligen Wechsel (mal Lehre "cooldown")
const BURSTS_PER_MOVE := Vector2i(1, 3)     # so viele Feuerstöße bis zum nächsten Wechsel ...
const COVER_BURSTS := Vector2i(2, 4)        # ... in Deckung mehr
const DODGE_CHANCE := 0.6
const DODGE_GAP := 1.5
const BACK_CHANCE := 0.6                    # viel zu nah: so oft mindestens rückwärts feuernd
const PLANTED_MAX := 5.0                    # länger steht keiner auf demselben Fleck, wenn er schießen könnte
const UNSEEN_GRACE := 0.5                   # kurz aus Sicht ist noch kein Herangehen
const APPROACH_FROM := 0.95                 # Anteil der Reichweite, ab dem herangegangen wird (vorher 0,8)
const APPROACH_RECHECK := Vector2(0.5, 0.8)
const APPROACH_REPLAN := 2.5                # Ziel so weit gewandert: neuer Laufbefehl
const APPROACH_MAX_AGE := 3.0               # spätestens dann neu
const APPROACH_SPEED := 1.5                 # speed_factor beim Herangehen (wie npc_combat.COMBAT_SPEED)
const HORDE_SPEED := 1.8                    # JAGD+LEBEN (2026-11-24), K3: ... Lehre „horde“ (Spiegel von OnslaughtPlan.RUN_FACTOR)
const HORDE_DOC := "horde"                  # JAGD+LEBEN (2026-11-24), K1: Schlüssel der Lehre der Wellenfiguren (Meta ons_wave)
const CLEAR_TRIES := 2
const CLOSE_IN_MS := 3000                   # nach CLEAR_TRIES vergeblichen Seitschritten so lange heran
const FIREWALK_TTL_MS := 600
const DEFER := Vector2(0.3, 0.6)            # Trupp gerade in Bewegung: so lange warten
const FAIL_COOLDOWN := Vector2(0.6, 1.0)    # kein Platz gefunden: stehen bleiben und weiter schießen
const DASH_LOOK := 0.8                      # beim Rennen so viel Blick zum Gegner (face_point)

## REICHWEITENBAND je Waffenart (Anteil der Reichweite): so weit möchte er vom Ziel stehen. Mit Flächenwirkung
## mindestens Wirkungsradius + 0,5 m, höchstens 0,85 × Reichweite und 0,85 × npc_combat.SIGHT_RANGE; Hitzköpfe
## (temper) stehen näher (BAND_TEMPER), stark Verletzte weiter (INJURED_BAND).
const BAND_BY_KIND := {
	"bullet": Vector2(0.40, 0.70), "laser": Vector2(0.40, 0.70), "lance": Vector2(0.40, 0.70),
	"flame": Vector2(0.35, 0.75), "mace": Vector2(0.35, 0.70), "rocket": Vector2(0.30, 0.48),
	"graviton": Vector2(0.40, 0.60), "explosive": Vector2(0.75, 0.95),
}
const SPLASH_KINDS := ["rocket", "graviton", "explosive"]
const MELEE_KINDS := ["flame", "mace"]
const BAND_TEMPER := Vector2(1.1, 0.85)
const BAND_SIGHT_CAP := 23.8
const BAND_MIN_WIDTH := 2.0
const BAND_LOW := 0.6               # ein neuer Platz darf bis auf so viel × Bandanfang heran
const BAND_REACH := 0.95            # ... und höchstens so viel × Reichweite weg sein
const MIN_RANGE := 1.5
const BOUND_CHANCE_FAR := 0.7       # zu weit weg: so oft Vorrücken statt Seitensprung
const BAND_FULL := 0
const BAND_UPPER := 1
const BAND_NONE := 2

## Platzprüfung
const STEP_CLEARANCE := 1.6         # Abstand zu jeder Figur und ihrem Sprungziel
const STEP_RAY_Y := 0.35            # Wegstrahl so hoch über den Füßen
const MUZZLE_Y := 1.3
const EYE_Y := 1.5
const CHEST_Y := 1.1
const ENEMY_EYE_Y := 1.4
const LINE_WIDTH := 1.2             # so nah an der Schusslinie eines Kameraden steht man ihm im Weg (combat: 0,9 + Rand)
const NEIGHBOUR_RANGE := 12.0
const WALKWAY_MARGIN := 0.6         # auch so weit hinter dem Ziel noch Gehweg (walker._hop_step bricht am Bordstein ab)
const MAX_STEP_RISE := 1.2
const LEASH_SPOT := 18.0            # Gefolge: Platz höchstens so weit vom eigenen Agenten (npc_combat.LEASH_RANGE − 2)
const GUARD_LEASH := 10.0           # Wachen (Mission, Garnison): höchstens so weit von der Stelle, an der das Gefecht begann
const WALK_MASK := Config.LAYER_BUILDINGS | Config.LAYER_RAILING | Config.LAYER_LOOSE
const CAR_NEAR := 6.0
const CAR_SCAN := 12.0             # Wagen so weit um ihn je Entscheidung sammeln (mindestens die Schrittlänge)

## DECKUNG – nur hohe (Nutzer): ein Stehender muss dahinter verschwinden
const COVER_NONE := 0
const COVER_PROP := 1
const COVER_CAR := 2
const COVER_CORNER := 3
const CS_NONE := 0
const CS_MOVING := 1
const CS_HIDE := 2
const CS_PEEK := 3
const COVER_ANY := 0
const COVER_CLOSER := 1
const COVER_FARTHER := 2
const COVER_MIN_HEIGHT := 1.25
const COVER_REACH := 8.0
const COVER_CAR_REACH := 10.0
const COVER_MAX := 3                # so viele Deckungen je Entscheidung (die besten nach Weg, Band und etwas Zufall)
const COVER_HIDE_GAP := 0.55        # Versteck so weit hinter der Kante
const COVER_PEEK_GAP := 0.45        # Ausguck so weit neben der Kante
const CAR_HIDE_GAP := 0.6
const COVER_ENEMY_MIN := 2.5        # steht der Gegner fast an der Deckung, taugt sie nicht
const CAR_STILL := 0.3              # m/s: so langsam zählt ein Wagen als stehend
const CAR_MOVED := 1.0              # so weit gerollt: Deckung weg
const STILL_CARS_MS := 500          # Vorauswahl der Deckungswagen so oft neu (_refresh_still_cars, im Trupp-Takt)
const STILL_CARS_STALE_MS := 1500   # älter: die Entscheidung baut sie selbst neu
const CORNER_MAX := 2
const CORNER_REACH := 10.0
const CORNER_OUT := 0.6             # Hausecke: so weit vor der Wand ...
const CORNER_BACK := 1.0            # ... so weit hinter der Ecke versteckt ...
const CORNER_PEEK := 0.5            # ... und so weit an ihr vorbei zum Feuern
const CORNER_ENEMY_OUT := 1.0
const CORNER_ENEMY_IN := 0.5
const HIDE_MAX := 2.0               # länger nie versteckt (weit unter npc_combat.LOSE_TIME)
## So lange ohne Sicht (f.unseen, zählt schon während des Wegs ins Versteck): hervortreten – sonst verlöre das Gefolge
## (npc_combat.FOLLOWER_LOSE_TIME 3 s) mitten im Zyklus sein Ziel, und die Gnadenfrist in tick liefe ab.
const HIDE_UNSEEN_PEEK := 1.0
const PEEK_LEAD := 0.6              # so viele Sekunden vor dem Feuerstoß tritt er hervor
const PEEK_FIX := 0.6               # die eigene Deckung im Schuss: so viel weiter hinaus
const COVER_PAUSE_ADD := Vector2(0.3, 0.8)
const FLANKED_DOT := 0.25           # Gegner so weit neben der Deckung: umgangen
const OWN_COVER_REACH := 2.5        # erster Treffer so nah an der Mündung und die eigene Deckung: nicht hineinschießen

## TRUPP (gleiche Seite, gleiches Ziel)
const TEAM_INTERVAL := 0.5
const OVERWATCH_SHARE := 0.34       # höchstens so ein Anteil läuft gleichzeitig (mindestens einer)
const FLANK_TEAM := 3
const FLANK_TIME := Vector2(10.0, 15.0)
const FLANK_REST_MS := 8000
const COVERING_FIRE := 2            # so viele Kameraden geben Feuerschutz, wenn einer läuft
const COVER_FIRE_PAUSE := Vector2(0.05, 0.2)

## VERLETZT
const RETREAT_HP := 0.35
const RETREAT_RECOVER := 0.5
const INJURED_BAND := 1.15

## GRANATEN (combat.grenade_thrown)
const SCATTER_MARGIN := 1.5
const SCATTER_DELAY := Vector2(0.15, 0.4)
const SCATTER_RAYS := 6             # Sichtstrahlen je Granate höchstens
const SCATTER_PER_FRAME := 3
const SCATTER_DY := 4.0
const SCATTER_LEN := Vector2(2.0, 7.0)
const SCATTER_TURN := [0.0, 0.6, -0.6]
const DANGER_MAX_S := 12.0
const DANGER_GRACE_MS := 500
const DANGER_PAD := 1.0

## MORAL (nur Unguided)
const MORALE_CHECK := 0.5
const MORALE_RANGE := 12.0
const MORALE_WINDOW_MS := 10000
const MORALE_LOSSES := 2
const MORALE_HURT := 0.3
const MORALE_HURT_CHANCE := 0.6
## Bestellte Panikdauer: pedestrian.panic streut sie noch mit PANIC_SPREAD (0,75–1,3) – so ergeben sich ~3–5 s
const MORALE_PANIC := 3.95
const MORALE_COOLDOWN := Vector2(15.0, 25.0)
const DEATHS_MAX := 32

const MODE_NONE := 0
const MODE_APPROACH := 1
const MODE_FIGHT := 2
const USEC_RING := 256

## LEHREN: strafe = Anteil der Feuerstöße im Gehen, cooldown = Faktor auf MOVE_COOLDOWN, advance = Neigung vorzurücken,
## pause = Faktor auf die Feuerpause, dodge/scatter = Anteil der Ausweichsprünge (Treffer/Granate), cover = Anteil der
## Wechsel, die zuerst Deckung suchen, flank = darf flankieren, retreat = weicht verletzt zurück.
## JAGD+LEBEN (2026-11-24), K1: "horde" = Wellenfiguren (ons_wave). advance 1,0 heißt: jeder Ortswechsel außerhalb von Bandanfang + 1 m
## ist ein Vorrücken (_relocate_kind), cover 0 = nie Deckung, retreat false = nie zurück; breaks gilt nur für "unguided".
const DOCTRINES := {
	"horde": {"strafe": 0.3, "cooldown": 0.6, "advance": 1.0, "pause": 0.9, "dodge": 0.6, "scatter": 0.6,
		"cover": 0.0, "flank": false, "retreat": false},
	"police": {"strafe": 0.12, "cooldown": 1.0, "advance": 0.0, "pause": 1.15, "dodge": 0.8, "scatter": 0.85,
		"cover": 0.8, "flank": true, "retreat": true},
	"militia": {"strafe": 0.12, "cooldown": 1.0, "advance": 0.0, "pause": 1.15, "dodge": 0.8, "scatter": 0.85,
		"cover": 0.8, "flank": true, "retreat": true},
	"unguided": {"strafe": 0.45, "cooldown": 0.7, "advance": 0.3, "pause": 1.0, "dodge": 1.0, "scatter": 0.7,
		"cover": 0.35, "flank": true, "retreat": true},
	"church": {"strafe": 0.35, "cooldown": 1.0, "advance": 0.6, "pause": 1.0, "dodge": 0.5, "scatter": 0.3,
		"cover": 0.1, "flank": false, "retreat": false},
	"priest": {"strafe": 0.0, "cooldown": 2.0, "advance": 0.0, "pause": 1.0, "dodge": 0.5, "scatter": 0.5,
		"cover": 0.5, "flank": false, "retreat": true},
	"syndicate": {"strafe": 0.15, "cooldown": 0.85, "advance": 0.0, "pause": 1.0, "dodge": 1.0, "scatter": 0.95,
		"cover": 0.9, "flank": true, "retreat": true},
	"follower": {"strafe": 0.2, "cooldown": 1.0, "advance": 0.0, "pause": 1.0, "dodge": 0.8, "scatter": 0.8,
		"cover": 0.6, "flank": false, "retreat": true},
	"civil": {"strafe": 0.25, "cooldown": 1.0, "advance": 0.1, "pause": 1.0, "dodge": 0.8, "scatter": 0.7,
		"cover": 0.5, "flank": false, "retreat": true},
}


## Taktik-Zustand eines Kämpfers (npc_combat.Fighter.tac)
class Tac:
	var mode := 0                   # MODE_*
	var kind := 0                   # laufende Bewegung (MOVE_*)
	var want := 0                   # gewünschte Bewegung (MOVE_* oder WANT_RELOCATE)
	var want_until := 0             # ms: so lange gilt der Wunsch
	var want_forced := false        # erzwungen (Deckung verloren, umgangen): ohne Abklingzeit und Truppgrenze
	var move_goal := Vector3.INF
	var step_dir := Vector3.ZERO
	var move_cd := 0.0
	var side := 1.0
	var bursts := 0
	var bursts_per_move := 2
	var planted := 0.0              # Sekunden auf demselben Fleck, während er schießen könnte
	var hit_ms := -100000
	var dodge_ms := -100000
	var clear_tries := 0
	var close_until := 0
	var approach_goal := Vector3.INF
	var approach_want := Vector3.INF
	var approach_age := 0.0
	var approach_timer := 0.0
	var queued := false
	var anchor := Vector3.INF       # Wachen: Leine um den Anfang des Gefechts
	var band := Vector2(8.0, 14.0)
	# Lage aus dem letzten tick
	var goal := Vector3.ZERO
	var aim := Vector3.ZERO
	var d := 0.0
	var reach := 20.0
	var min_flat := 0.0
	var machine := false
	# Lehre (DOCTRINES)
	var doc_key := ""
	var side_key := ""
	var strafe := 0.2
	var cd_scale := 1.0
	var advance := 0.0
	var pause_scale := 1.0
	var dodge := 1.0
	var scatter := 0.8
	var cover_aff := 0.5
	var flanks := false
	var retreats := true
	var breaks := false
	var walkway_only := true
	# Deckung
	var cover_kind := 0
	var cover_ref = null            # props.Prop oder traffic.Car (Hausecke: null)
	var cover_pos := Vector3.ZERO
	var cover_toward := Vector3.ZERO   # vom Versteck zur Gegnerseite, beim Beziehen (Umgehung: _flanked)
	var car_pos := Vector3.ZERO
	var hide := Vector3.INF
	var peek := Vector3.INF
	var cover_state := 0
	var cover_dest := 0
	var hide_time := 0.0
	var peek_fix := 0
	var own_cover_hit := false
	# Trupp
	var team_n := 1
	var team_center := Vector3.INF
	var flank_until := 0
	# Verletzung, Moral, Granate
	var retreated := false
	var retreat_fails := 0
	var morale_clock := 0.0
	var morale_cd := 0
	var scatter_from := Vector3.INF
	var scatter_until := 0


## Eine gefundene Deckung (Kandidat einer Entscheidung)
class CoverPick:
	var kind := 0
	var ref = null
	var center := Vector3.ZERO
	var hide := Vector3.ZERO
	var peek := Vector3.ZERO
	var toward := Vector3.ZERO
	var car_pos := Vector3.ZERO


var _npc            # npc_combat.gd
var _combat         # combat.gd
var _traffic        # traffic.gd
var _interiors      # building_interiors.gd (npc_combat.interiors gilt, sobald main.gd es setzt)
var _slots := DECISIONS_PER_FRAME
var _nav_tokens := NAV_BURST
var _nav_stamp := 0
var _approach_q: Array = []      # Fighter, FIFO (einer je Bild)
var _scatter_q: Array = []       # [Fighter, Restzeit, Ort, Radius]
var _free_hops: Array = []       # Fighter ohne Gefecht mitten im Granaten-Sprung (danach unpark)
var _danger: Array = []          # [Ort, Radius, bis ms]
var _deaths: Array = []          # [Ort, ms] gefallene Punks (Moral)
var _team_clock := 0.0
var _ray := PhysicsRayQueryParameters3D.new()
var _cover_buf: Array = []
var _fp_buf: Array = []
var _pick_pool: Array = []       # COVER_MAX wiederverwendete CoverPick (keine Zuteilung je Angebot)
var _pool_used := 0
var _car_buf: Array = []         # Wagen nahe der laufenden Entscheidung (einmal je Entscheidung, _near_cars) ...
var _car_pos := PackedVector3Array()   # ... und ihr Ort
var _car_buf_ok := false
var _scatter_src := Vector3.INF  # Granate, vor der gerade geflohen wird (ihre eigene Sperre zählt dabei nicht)
var _still_cars: Array = []      # stehende hohe Wagen (Vorauswahl, siehe _refresh_still_cars) ...
var _still_pos := PackedVector3Array()   # ... und ihr Ort dabei
var _still_ms := -100000
# Nachbarn: einmal je Bild, wenn eine Entscheidung ansteht (_build_cache)
var _nb_frame := -1
var _nb_n := 0
var _nb_f: Array = []
var _nb_target: Array = []
var _nb_pos := PackedVector3Array()
var _nb_goal := PackedVector3Array()
var _nb_aim := PackedVector3Array()
var _nb_side := PackedStringArray()
var _nb_moving := PackedByteArray()
var _near_n := 0
var _near_idx := PackedInt32Array()
var _near_ally := PackedByteArray()
# Kandidaten der laufenden Entscheidung
var _c_n := 0
var _c_spot := PackedVector3Array()
var _c_kind := PackedInt32Array()
var _c_cover: Array = []
var _pick_n := 0
var _picks: Array = []
var _pick_score := PackedFloat32Array()
# Lage der laufenden Entscheidung
var _me := Vector3.ZERO
var _me_ground := 0.0
var _fwd := Vector3.FORWARD
var _side_v := Vector3.RIGHT
var _pref := 1.0
var _bandv := Vector2(8.0, 14.0)
var _leash := Vector3.INF
var _blocked := Vector3.INF
var _my_gap := 0.0
var _mid_band := 10.0
var _space: PhysicsDirectSpaceState3D
var _rays_left := 0
## Zähler für Messungen (stats(), reset_stats())
var decisions := 0
var rays := 0
var hops := 0
var nav_orders := 0
var deferred := 0
var decide_usec := 0
var decide_max := 0
var movers := 0
var peak_team_movers := 0
var scatters := 0
var breaks := 0
var cover_moves := 0
var _usec_ring := PackedInt32Array()
var _usec_at := 0


func _init(npc_combat, combat, traffic, interiors) -> void:
	_npc = npc_combat
	_combat = combat
	_traffic = traffic
	_interiors = interiors
	_ray.collide_with_areas = false
	_usec_ring.resize(USEC_RING)
	_c_spot.resize(MAX_CAND)
	_c_kind.resize(MAX_CAND)
	_c_cover.resize(MAX_CAND)
	_picks.resize(COVER_MAX)
	_pick_score.resize(COVER_MAX)
	for i in COVER_MAX:
		_pick_pool.append(CoverPick.new())
	if combat != null:
		if combat.has_signal("grenade_thrown"):
			combat.connect("grenade_thrown", _on_grenade_thrown)
		if combat.has_signal("person_killed"):
			combat.connect("person_killed", _on_person_killed)


# ==============================================================================
#  ÖFFENTLICH (npc_combat.gd)
# ==============================================================================

## Einmal je Bild vor der Kämpfer-Schleife: Entscheidungsplätze, Marken, ein Laufbefehl, Granaten-Reaktionen, Trupps.
func frame(delta: float) -> void:
	_slots = DECISIONS_PER_FRAME
	var now := Time.get_ticks_msec()
	_nav_tokens = minf(NAV_BURST, _nav_tokens + float(now - _nav_stamp) * 0.001 * NAV_RATE)
	_nav_stamp = now
	if not _approach_q.is_empty():
		_serve_approach()
	if not _scatter_q.is_empty():
		_update_scatter(delta)
	if not _free_hops.is_empty():
		_update_free_hops()
	_team_clock -= delta
	if _team_clock <= 0.0:
		_team_clock = TEAM_INTERVAL
		_team_pass(now)


## Neues Ziel (npc_combat._acquire): Band, Lehre, Leine und gestreute Takte. Ein laufender Sprung läuft zu Ende.
## Nur ein Zielwechsel MITTEN im Gefecht (zwischen den Agenten springt das nächste Ziel oft): Band und Lehre neu, Deckung,
## Abklingzeit, Stoßzähler und Standzeit bleiben – sonst wechselte er nie die Stellung, und wer im Versteck saß, verlor
## seine Deckung, blieb aber dort stehen und schoss in den eigenen Automaten. Ob die Deckung zum neuen Gegner passt,
## prüft _cover_step (_flanked).
func begin(f) -> void:
	var p = f.person
	var t: Tac = f.tac
	if t == null:
		t = Tac.new()
		f.tac = t
	_setup_doc(t, p)
	t.band = _band_for(f.stats, float(f.temper))
	if t.mode != MODE_NONE:
		return
	t.move_cd = randf_range(0.4, 1.4)
	t.bursts = 0
	t.bursts_per_move = randi_range(BURSTS_PER_MOVE.x, BURSTS_PER_MOVE.y)
	t.clear_tries = 0
	t.close_until = 0
	t.want = MOVE_NONE
	t.want_forced = false
	t.approach_goal = Vector3.INF
	t.approach_age = 0.0
	t.approach_timer = randf_range(0.0, 0.3)
	t.planted = 0.0
	t.mode = MODE_NONE
	t.side = 1.0 if randf() < 0.5 else -1.0
	t.morale_clock = randf() * MORALE_CHECK
	if t.cover_kind != COVER_NONE:
		_leave_cover(t)   # die Deckung galt dem alten Gegner
	# JAGD+LEBEN (2026-11-24), K2: Wellenfiguren (ons_wave) haben KEINE Leine – der Anker lag am Gefechtsbeginn bis 70 m vor dem
	# Trupp, Stellungswechsel nur 10 m darum: Sie parkten bei 0,95 × Reichweite, statt heranzukommen (auch Polizei der Welle: garrison).
	if not t.anchor.is_finite() and (p.has_meta("mission_team") or bool(p.get_meta("garrison", false))) \
			and not p.has_meta("ons_wave"):
		t.anchor = p.global_position


## Kampfschritt und Deckung beenden (Flucht, am Boden, Bekehrung, Gefecht vorbei). Die Figur bleibt geparkt –
## _disengage schickt sie danach mit move_to weiter, das Gefolge holt followers.gd. Billig genug für jedes Bild.
func end(f) -> void:
	var t: Tac = f.tac
	if t == null:
		return
	if t.kind != MOVE_NONE or t.want != MOVE_NONE or t.cover_kind != COVER_NONE:
		_drop(f, t)
	t.mode = MODE_NONE
	if f.target == null:
		t.anchor = Vector3.INF
		t.approach_goal = Vector3.INF
		t.retreated = false
		t.retreat_fails = 0
		t.clear_tries = 0
		t.close_until = 0


## Wie end, und dazu entparken: Ein anderes System führt jetzt (Sturmtrupp, police_response.gd). Geparkt bliebe er sonst
## stehen, wenn das schon gesetzte Laufziel nicht noch einmal geschrieben wird.
func release(f) -> void:
	end(f)
	var p = f.person
	if is_instance_valid(p) and bool(p.parked):
		p.unpark()


## Anhalten ohne Wegsuche (Posten und der alte Weg für Ausgenommene): ersetzt move_to(eigene Stelle).
## DRINNEN wie früher move_to(eigene Stelle): building_interiors._ground_map kennt kein Parken und schriebe zum alten
## Laufziel draußen die Tür oder den Rahmen ins Laufziel – das entparkte, und der Verteidiger träte in 0,6-s-Schüben aus
## dem Haus. Ein Ziel im Grundriss hält ihn auf der Etagenkarte (dieselben Kosten wie vor npc_tactics, nur drinnen).
func halt(f) -> void:
	var p = f.person
	if _indoors(p):
		p.move_to(p.global_position)
		return
	if not bool(p.parked) and not bool(p.is_hopping()):
		p.park()


## Je Bild aus npc_combat._engage. false: Ausgenommener (siehe Kopf) – npc_combat nimmt den alten Weg.
## min_flat = stand_off + push_back (waagerechter Mindestabstand zu einem Ziel über ihm).
func tick(f, walk_goal: Vector3, aim_point: Vector3, visible: bool, d: float, reach: float, min_flat: float,
		machine: bool, _in_car: bool, delta: float) -> bool:
	if f.tac == null:
		begin(f)
	var t: Tac = f.tac
	var p = f.person
	if _exempt(p):
		if t.kind != MOVE_NONE or t.want != MOVE_NONE or t.cover_kind != COVER_NONE:
			_drop(f, t)
		t.mode = MODE_NONE
		return false
	t.goal = walk_goal
	t.aim = aim_point
	t.d = d
	t.reach = reach
	t.min_flat = min_flat
	t.machine = machine
	t.move_cd -= delta
	var now := Time.get_ticks_msec()
	if t.breaks:
		t.morale_clock -= delta
		if t.morale_clock <= 0.0:
			t.morale_clock = MORALE_CHECK
			if _morale_break(f, t, now):
				return true
	var unseen: float = f.unseen
	# Im Versteck sieht er das Ziel oft nicht (Automat, Hausecke) – das ist Absicht, kein Anlass, die Deckung zu verlassen
	var hiding := t.cover_kind != COVER_NONE and unseen < HIDE_MAX + 1.0
	var lost := not visible and unseen >= UNSEEN_GRACE and not hiding
	var flat := _flat(p.global_position, walk_goal)
	if lost or d > reach * APPROACH_FROM or flat < min_flat or now < t.close_until:
		_approach(f, t, p, visible and not lost, now, delta)
	else:
		_fight(f, t, p, now, delta)
	return true


## Feuer halten? Beim Rennen, Springen, Deckung beziehen und im Versteck.
func holds_fire(f) -> bool:
	var t: Tac = f.tac
	if t == null:
		return false
	if t.kind != MOVE_NONE and _in(HOLD_MASK, t.kind):
		return true
	return t.cover_kind != COVER_NONE and t.cover_state == CS_HIDE


## Wohin er schaut: beim Rennen halb in die Laufrichtung (mit Blick zum Gegner, DASH_LOOK), sonst aufs Ziel – dann laufen
## die Beine seitlich oder rückwärts (walker: Hüftdrehung).
func face_point(f, aim: Vector3) -> Vector3:
	var t: Tac = f.tac
	if t == null or t.kind == MOVE_NONE or not _in(RUN_FACE_MASK, t.kind):
		return aim
	var at: Vector3 = f.person.global_position
	var to_aim := Vector3(aim.x - at.x, 0.0, aim.z - at.z)
	if to_aim.length_squared() > 0.0001:
		to_aim = to_aim.normalized()
	var look := t.step_dir + to_aim * DASH_LOOK
	if look.length_squared() < 0.01:
		look = t.step_dir
	if look.length_squared() < 0.0001:
		return aim
	return at + look.normalized() * 5.0 + Vector3.UP


## Ein Feuerstoß beginnt (freie Schussbahn): Mit dem Anteil der Lehre geht er dabei – seitlich, rückwärts (zu nah) oder
## vorwärts (zu weit, Hitzkopf). Flammenwerfer und Keule rücken im Zickzack vor, bis sie im Band sind. Nicht beim
## Kanalisieren (Plasmalanze, Ladestoß), nicht in Deckung und nicht gegen Maschinen.
func on_burst_start(f, d: float) -> void:
	var t: Tac = f.tac
	if t == null:
		return
	t.clear_tries = 0   # die Bahn war frei
	if not NPC_FIRE_ON_MOVE or t.mode != MODE_FIGHT or t.kind != MOVE_NONE or t.want != MOVE_NONE:
		return
	if t.cover_kind != COVER_NONE or t.machine or t.move_cd > 0.0 or float(f.charge_goal) > 0.0:
		return
	var weapon_kind := String(f.stats.get("kind", ""))
	if weapon_kind == "lance":
		return   # der Priester steht, solange der Strahl fließt
	var band := _band_now(f, t)
	var kind := MOVE_NONE
	if weapon_kind in MELEE_KINDS and d > band.y:
		kind = MOVE_ADVANCE
	elif d > band.y and t.doc_key == HORDE_DOC:
		kind = MOVE_ADVANCE   # JAGD+LEBEN (2026-11-24), K4: die Horde rückt im Feuer nach, gleich wie hitzköpfig (temper)
	elif d < band.x * 0.8 and randf() < maxf(t.strafe, BACK_CHANCE):
		kind = MOVE_BACK
	elif randf() < t.strafe:
		if d < band.x:
			kind = MOVE_BACK
		elif d > band.y and float(f.temper) > 0.5:
			kind = MOVE_ADVANCE
		else:
			kind = MOVE_STRAFE
	if kind != MOVE_NONE:
		_set_want(t, kind, Time.get_ticks_msec(), FIREWALK_TTL_MS)


## Ein Feuerstoß ist zu Ende (npc_combat hat die Pause gesetzt): Pause nach Lehre; nach BURSTS_PER_MOVE Stößen, beim
## Nachladen oder überhitzt den Platz wechseln. In Deckung: längere Pause und zurück ins Versteck.
func on_burst_end(f) -> void:
	var t: Tac = f.tac
	if t == null:
		return
	f.pause = float(f.pause) * t.pause_scale
	if t.mode != MODE_FIGHT:
		return   # Ausgenommene (drinnen, Posten): nur die Pause der Lehre
	t.bursts += 1
	var now := Time.get_ticks_msec()
	var gun = f.gun
	var reloading: bool = int(gun.reload_ms) > now or bool(gun.overheated)
	if t.cover_kind != COVER_NONE:
		f.pause = minf(float(f.pause) + randf_range(COVER_PAUSE_ADD.x, COVER_PAUSE_ADD.y), HIDE_MAX)
		if t.move_cd <= 0.0 and t.bursts >= t.bursts_per_move:
			_set_want(t, WANT_RELOCATE, now, 4000)
		elif t.cover_state == CS_PEEK:
			_set_want(t, MOVE_HIDE, now, 1500)
		return
	if t.move_cd <= 0.0 and (t.bursts >= t.bursts_per_move or reloading):
		_set_want(t, WANT_RELOCATE, now, 4000)


## Getroffen (npc_combat._on_attacked, je Treffer): im Ausguck sofort zurück ins Versteck, sonst mit DODGE_CHANCE
## (mal Lehre) zur Seite springen – höchstens alle DODGE_GAP Sekunden würfeln.
func on_hit(f) -> void:
	var t: Tac = f.tac
	if t == null or f.target == null or t.mode != MODE_FIGHT:
		return
	var now := Time.get_ticks_msec()
	t.hit_ms = now
	if t.cover_kind != COVER_NONE:
		if t.cover_state == CS_PEEK and t.kind == MOVE_NONE:
			_set_want(t, MOVE_HIDE, now, 800, true)
			f.pause = maxf(float(f.pause), PEEK_LEAD + 0.8)   # unter Beschuss etwas länger im Versteck
		return
	if t.kind != MOVE_NONE or now - t.dodge_ms < int(DODGE_GAP * 1000.0):
		return
	t.dodge_ms = now
	if randf() < DODGE_CHANCE * t.dodge:
		_set_want(t, MOVE_DODGE, now, 500, true)


## Schuss nicht frei (npc_combat._clear_shot false). Eigene Deckung im Weg: weiter hervortreten. Ziel oben (Brüstung): den
## Rückschritt regelt npc_combat über push_back, hier nur früher nachsehen. Sonst zur Seite treten (CLEAR), nach
## CLEAR_TRIES vergeblichen Versuchen CLOSE_IN_MS lang heran.
func on_blocked(f) -> void:
	var t: Tac = f.tac
	if t == null or t.mode != MODE_FIGHT:
		return
	var now := Time.get_ticks_msec()
	if t.own_cover_hit:
		t.own_cover_hit = false
		_fix_peek(f, t, now)
		return
	if t.min_flat > 0.0:
		t.approach_timer = 0.0
		return
	if t.kind != MOVE_NONE or t.want == MOVE_CLEAR:
		return
	if t.cover_kind != COVER_NONE:
		_leave_cover(t)
		_set_want(t, WANT_RELOCATE, now, 3000, true)
		return
	if t.clear_tries < CLEAR_TRIES:
		_set_want(t, MOVE_CLEAR, now, 1500, true)
	else:
		t.clear_tries = 0
		t.close_until = now + CLOSE_IN_MS
		t.approach_timer = 0.0


## npc_combat._clear_shot: Ist der erste Treffer der Prüfung die EIGENE Deckung (Automat, Baum, Wagen, Hausecke) dicht vor
## der Mündung? Dann nicht hineinschießen – on_blocked tritt weiter hervor.
func own_cover(f, hit: Dictionary) -> bool:
	var t: Tac = f.tac
	if t == null or t.cover_kind == COVER_NONE:
		return false
	if float(hit.get("distance", INF)) > OWN_COVER_REACH:
		return false
	var mine := false
	match t.cover_kind:
		COVER_PROP:
			mine = hit.get("prop") != null and hit.get("prop") == t.cover_ref
		COVER_CAR:
			mine = hit.get("car") != null and hit.get("car") == t.cover_ref
		COVER_CORNER:
			# Hausecke: eine Wand (kein Wagen, kein Objekt, keine Figur) dicht an der Ecke, hinter der er steht
			var point: Vector3 = hit.get("point", Vector3.INF)
			var wall: bool = hit.get("walker") == null and hit.get("car") == null and hit.get("prop") == null
			mine = wall and point.is_finite() and _flat(point, t.cover_pos) < 2.0
	if mine:
		t.own_cover_hit = true
	return mine


## Liegt der Punkt auf dem Gehweg (Blockraster bzw. GroundIndex der freien Karte)? npc_combat._walk_point spart sich dann
## das Einrasten (closest_point, 0,7 ms): Der Weg rastet ohnehin auf die eigenen Ebenen ein.
static func on_walkway(point: Vector3) -> bool:
	return Walker._on_walkway(point)


## Zähler für Messungen (Testskripte). decide_ring: die letzten USEC_RING Entscheidungszeiten in µs.
func stats() -> Dictionary:
	return {
		"decisions": decisions, "rays": rays, "hops": hops, "nav_orders": nav_orders, "deferred": deferred,
		"decide_usec": decide_usec, "decide_max": decide_max,
		"decide_ring": _usec_ring.slice(0, mini(_usec_at, USEC_RING)),
		"movers": movers, "peak_team_movers": peak_team_movers, "scatters": scatters, "breaks": breaks,
		"cover_moves": cover_moves, "approach_queue": _approach_q.size(), "danger_zones": _danger.size(),
	}


func reset_stats() -> void:
	decisions = 0
	rays = 0
	hops = 0
	nav_orders = 0
	deferred = 0
	decide_usec = 0
	decide_max = 0
	movers = 0
	peak_team_movers = 0
	scatters = 0
	breaks = 0
	cover_moves = 0
	_usec_at = 0


# ==============================================================================
#  ZUSTAND JE KÄMPFER
# ==============================================================================

## Ausgenommen (siehe Kopf): Posten, Kontrollierte, Insassen, drinnen, auf Etage oder Dach.
## NICHT walker.controlled: Das tragen ALLE Missionsfiguren (mission_runner), Fraktionstrupps (crowd.spawn_unit) und
## Einsatzkräfte – damit war im Testgefecht (Fensterlauf 07.10.) jeder Kämpfer ausgenommen, 0 Entscheidungen. Wer bei
## einer Polizeikontrolle stillsteht, hat hold_still; eine Kontrolle endet ohnehin, sobald einer kämpft (police_patrol).
func _exempt(p) -> bool:
	if p.in_vehicle != null or bool(p.hold_still) or p.has_meta("lookout"):
		return true
	return _indoors(p)


## In einem Haus, auf einer Etage oder einem Dach (Etagenkarte bzw. building_interiors)?
func _indoors(p) -> bool:
	if bool(p._on_floor_map()):
		return true
	var inter = _inter()
	if inter == null:
		return false
	return inter.building_of(p) != null or int(inter.floor_of(p)) > 0


func _inter():
	var inter = _npc.interiors if _npc != null else null
	return inter if inter != null else _interiors


func _props():
	if _combat == null or _combat.destruction == null:
		return null
	return _combat.destruction.props


func _setup_doc(t: Tac, p) -> void:
	var key := _doc_key(p)
	var doc: Dictionary = DOCTRINES.get(key, DOCTRINES["civil"])
	t.doc_key = key
	t.strafe = float(doc["strafe"])
	t.cd_scale = float(doc["cooldown"])
	t.advance = float(doc["advance"])
	t.pause_scale = float(doc["pause"])
	t.dodge = float(doc["dodge"])
	t.scatter = float(doc["scatter"])
	t.cover_aff = float(doc["cover"])
	t.flanks = bool(doc["flank"])
	t.retreats = bool(doc["retreat"])
	t.breaks = key == "unguided"
	t.side_key = _side_of(p)
	t.walkway_only = (int(p.nav_agent.navigation_layers) & Config.NAV_LAYER_ROAD) == 0


## Schlüssel in DOCTRINES: Gefolge, Wellenfigur (horde), Priester (eigene Rolle der Kirche), sonst die Fraktion; bewaffnete
## Zivilisten "civil".
static func _doc_key(p) -> String:
	if p.get("persuaded_by") != null:
		return "follower"
	if p.has_meta("ons_wave"):
		return HORDE_DOC   # JAGD+LEBEN (2026-11-24), K1: Regel nach Figurenart, vor Rolle und Fraktion
	var role = p.get("role")
	if role == null:
		return "civil"
	if String(role) == Config.ROLE_PRIEST:
		return "priest"
	var faction: String = Config.FACTION_OF_ROLE.get(role, "")
	return faction if DOCTRINES.has(faction) else "civil"


## Seite für Trupp, Abstand und Schusslinien: Gefolge "squad", Missionsseite, Polizei und Miliz als EIN Bund
## (Config.ALLIED_FACTIONS), sonst die Fraktion; bewaffnete Zivilisten kämpfen allein.
static func _side_of(p) -> String:
	if p.get("persuaded_by") != null:
		return _squad_key(Squads.team_of(p))   # Multiplayer Stufe 0: Team seines Agenten (Team 1 = "squad" wie bisher)
	if p.has_meta("mission_team"):
		return "m:" + str(p.get_meta("mission_team"))
	var role = p.get("role")
	var faction: String = Config.FACTION_OF_ROLE.get(role, "") if role != null else ""
	if faction == "":
		return "solo:" + str(p.get_instance_id())
	var friends: Array = Config.ALLIED_FACTIONS.get(faction, [])
	if faction == "police" or friends.has("police"):
		return "bloc"
	return faction


static func _band_for(stats: Dictionary, temper: float) -> Vector2:
	var kind := String(stats.get("kind", "bullet"))
	var r := float(stats.get("range", 20.0))
	var frac: Vector2 = BAND_BY_KIND.get(kind, Vector2(0.4, 0.7))
	var shift := lerpf(BAND_TEMPER.x, BAND_TEMPER.y, clampf(temper, 0.0, 1.0))
	var lo := r * frac.x * shift
	var hi := minf(r * frac.y * shift, minf(r * 0.85, BAND_SIGHT_CAP))
	var splash := kind in SPLASH_KINDS
	if splash:
		var blast := maxf(float(stats.get("radius", 3.0)), float(stats.get("pull", 0.0)) * 0.5)
		lo = maxf(lo, blast + 0.5)
	if hi - lo < BAND_MIN_WIDTH:
		if splash:
			hi = lo + BAND_MIN_WIDTH
		else:
			lo = maxf(hi - BAND_MIN_WIDTH, MIN_RANGE)
	return Vector2(lo, hi)


func _band_now(f, t: Tac) -> Vector2:
	if float(f.person.health_fraction()) <= RETREAT_HP:
		return t.band * INJURED_BAND
	return t.band


static func _in(mask: int, kind: int) -> bool:
	return (mask >> kind) & 1 == 1


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


static func _priority(kind: int) -> int:
	match kind:
		MOVE_DODGE:
			return 5
		MOVE_RETREAT, MOVE_HIDE:
			return 4
		MOVE_CLEAR:
			return 3
		WANT_RELOCATE, MOVE_DASH, MOVE_BOUND, MOVE_COVER, MOVE_FLANK:
			return 2
	return 1


## Wunsch setzen – ein laufender, wichtigerer Wunsch bleibt (DODGE vor RETREAT/HIDE vor CLEAR vor Ortswechsel vor Gehfeuer).
func _set_want(t: Tac, kind: int, now: int, ttl_ms: int, forced := false) -> void:
	if t.want != MOVE_NONE and now <= t.want_until and _priority(t.want) > _priority(kind):
		return
	t.want = kind
	t.want_until = now + ttl_ms
	t.want_forced = forced


## Laufende Bewegung und Deckung aufgeben (die Figur bleibt geparkt stehen).
func _drop(f, t: Tac) -> void:
	var p = f.person
	if t.kind != MOVE_NONE and is_instance_valid(p) and bool(p.is_hopping()):
		p.end_hop()
	t.kind = MOVE_NONE
	t.move_goal = Vector3.INF
	t.want = MOVE_NONE
	t.want_forced = false
	if t.cover_kind != COVER_NONE:
		_leave_cover(t)


# ==============================================================================
#  HERANGEHEN UND GEFECHT
# ==============================================================================

## Außer Sicht oder Reichweite (oder zu nah unter einem Ziel oben): Sieht er das Ziel, ein gerader Sprung darauf zu (CLOSE,
## ohne Navigation); sonst ein Laufbefehl aus der Warteschlange – neu nur, wenn das Ziel APPROACH_REPLAN weiter steht, er
## geparkt oder am Ende seines Wegs ist, oder nach APPROACH_MAX_AGE.
func _approach(f, t: Tac, p, can_see: bool, now: int, delta: float) -> void:
	if t.mode != MODE_APPROACH:
		t.mode = MODE_APPROACH
		t.approach_timer = minf(t.approach_timer, 0.15)
	t.planted = 0.0
	t.approach_age += delta
	if t.kind != MOVE_NONE:
		if bool(p.is_hopping()) and _in(FINISH_MASK, t.kind):
			return
		var chained := t.kind == MOVE_CLOSE
		_end_move(f, t, now)
		if chained:
			t.approach_timer = 0.0   # gleich der nächste Sprung, keine Pause dazwischen
	if t.cover_kind != COVER_NONE:
		_leave_cover(t)
	if t.want != MOVE_NONE:
		t.want = MOVE_NONE
		t.want_forced = false
	t.approach_timer -= delta
	if t.approach_timer > 0.0:
		return
	t.approach_timer = randf_range(APPROACH_RECHECK.x, APPROACH_RECHECK.y)
	var me: Vector3 = p.global_position
	var spot: Vector3 = _npc._firing_spot(me, t.goal, t.min_flat)
	if _in_danger(spot):
		return   # dort liegt gleich eine Ladung: warten
	var idle: bool = bool(p.parked) or bool(p.nav_agent.is_navigation_finished())
	var far: bool = not t.approach_goal.is_finite() or _flat(spot, t.approach_goal) > APPROACH_REPLAN
	if not (far or idle or t.approach_age > APPROACH_MAX_AGE):
		return
	if can_see and _slots > 0 and _flat(me, spot) > 1.0:
		_slots -= 1
		if _decide(f, t, MOVE_CLOSE, spot):
			t.approach_goal = Vector3.INF
			return
	t.approach_want = spot
	if not t.queued:
		t.queued = true
		_approach_q.append(f)


## Ziel sichtbar und in Reichweite: geparkt feuern, und die Wünsche (Gehfeuer, Ortswechsel, Ausweichen, Seitschritt,
## Rückzug) über die Entscheidungsplätze ausführen. Deckung: Versteck/Ausguck im Takt der Feuerpause.
func _fight(f, t: Tac, p, now: int, delta: float) -> void:
	if t.mode != MODE_FIGHT:
		t.mode = MODE_FIGHT
		t.approach_goal = Vector3.INF
	var hopping: bool = p.is_hopping()
	if t.kind != MOVE_NONE and not hopping:
		_end_move(f, t, now)
	if not hopping and not bool(p.parked):
		p.park()   # mitten im Herangehen: stehen bleiben, ohne Wegsuche
	if t.want != MOVE_NONE and now > t.want_until:
		t.want = MOVE_NONE
		t.want_forced = false
	if hopping:
		t.planted = 0.0
		return
	t.planted += delta
	if t.cover_kind != COVER_NONE and _cover_step(f, t, now, delta):
		return
	var hp: float = p.health_fraction()
	if t.retreated and hp > RETREAT_RECOVER:
		t.retreated = false
		t.retreat_fails = 0
	if t.retreats and not t.retreated and hp <= RETREAT_HP and t.cover_kind == COVER_NONE:
		_set_want(t, MOVE_RETREAT, now, 4000, true)
	if t.want == MOVE_NONE and t.planted > PLANTED_MAX and t.move_cd <= 0.0:
		_set_want(t, WANT_RELOCATE, now, 3000)
	if t.want != MOVE_NONE:
		_consume_want(f, t, now)


## Den Wunsch ausführen, wenn es geht: Ortswechsel nur in der Feuerpause und nach der Abklingzeit, Gehfeuer nur während
## des Stoßes; die Truppgrenze (OVERWATCH_SHARE) schiebt freiwillige Wechsel auf; je Bild nur DECISIONS_PER_FRAME.
func _consume_want(f, t: Tac, now: int) -> void:
	var w := t.want
	if w == MOVE_HIDE:
		return   # erledigt _cover_step
	var paused := float(f.burst) <= 0.0
	if _in(FIREWALK_MASK, w):
		if paused:
			t.want = MOVE_NONE   # der Feuerstoß ist vorbei – im Stand geht es weiter
			return
	elif w == WANT_RELOCATE or _in(PAUSE_MASK, w):
		if not paused or (not t.want_forced and t.move_cd > 0.0):
			return
		if w == WANT_RELOCATE:
			w = _relocate_kind(f, t, now)
			t.want = w
	if _slots <= 0:
		deferred += 1   # vor der Truppzählung: Wer ohnehin keinen Platz bekommt, zählt den Trupp nicht je Bild neu
		return
	if _in(GATED_MASK, w) and not t.want_forced and _team_busy(f, t):
		t.move_cd = randf_range(DEFER.x, DEFER.y)
		deferred += 1
		if _in(FIREWALK_MASK, w):
			t.want = MOVE_NONE
		return
	_slots -= 1
	if _decide(f, t, w):
		return
	t.want = MOVE_NONE
	t.want_forced = false
	match w:
		MOVE_CLEAR:
			t.clear_tries += 1
		MOVE_RETREAT:
			t.retreat_fails += 1
			if t.retreat_fails >= 2:
				t.retreated = true
		MOVE_DODGE:
			pass
		_:
			# kein Platz: stehen bleiben und weiter schießen, bald noch einmal versuchen
			t.move_cd = randf_range(FAIL_COOLDOWN.x, FAIL_COOLDOWN.y)
			t.planted = minf(t.planted, PLANTED_MAX - 1.5)


## Welcher Ortswechsel? Flankierer des Trupps -> FLANK; zu weit weg -> meist BOUND (Leapfrog, Flammen/Keule immer);
## Lehre "advance" -> BOUND; Lehre "cover" -> erst Deckung suchen; sonst DASH (zur Seite, mit Bandkorrektur).
func _relocate_kind(f, t: Tac, now: int) -> int:
	if t.machine:
		return MOVE_DASH
	if t.flank_until > now and t.team_n >= FLANK_TEAM and _flank_room(t, f.person.global_position):
		return MOVE_FLANK
	var band := _band_now(f, t)
	var melee := String(f.stats.get("kind", "")) in MELEE_KINDS
	if t.d > band.y and (melee or randf() < maxf(t.advance, BOUND_CHANCE_FAR)):
		return MOVE_BOUND
	if t.d > band.x + 1.0 and randf() < t.advance:
		return MOVE_BOUND
	if not melee and randf() < t.cover_aff:
		return MOVE_COVER
	return MOVE_DASH


## Hat der Flankierer noch Platz? Er schlägt den Bogen nur bis FLANK_MAX_DEG neben der Mitte seines Trupps.
static func _flank_room(t: Tac, me: Vector3) -> bool:
	if not t.team_center.is_finite():
		return true
	var c := Vector3(t.team_center.x - t.goal.x, 0.0, t.team_center.z - t.goal.z)
	var m := Vector3(me.x - t.goal.x, 0.0, me.z - t.goal.z)
	if c.length_squared() < 1.0 or m.length_squared() < 1.0:
		return true
	return absf(wrapf(atan2(m.x, m.z) - atan2(c.x, c.z), -PI, PI)) < deg_to_rad(FLANK_MAX_DEG)


## Läuft schon ein Drittel des Trupps (gleiche Seite, gleiches Ziel)? Dann wartet der nächste (Feuerschutz statt Herde).
func _team_busy(f, t: Tac) -> bool:
	_build_cache()
	var n := 0
	var moving := 0
	for i in _nb_n:
		var g = _nb_f[i]
		if g == null or _nb_target[i] != f.target or _nb_side[i] != t.side_key:
			continue
		n += 1
		if g != f and _nb_moving[i] == 1:
			moving += 1
	return moving >= maxi(1, roundi(float(n) * OVERWATCH_SHARE))


## Bewegung beendet (angekommen, gescheitert oder abgebrochen): Deckungszustand weiterschalten, Abklingzeit, Seite.
func _end_move(f, t: Tac, now: int) -> void:
	var p = f.person
	var k := t.kind
	var arrived := false
	if is_instance_valid(p):
		if bool(p.is_hopping()):
			p.end_hop()
		else:
			arrived = int(p.hop_result) == 1
		var near := 0.5 if (k == MOVE_HIDE or k == MOVE_PEEK) else ARRIVE_NEAR
		if not arrived and t.move_goal.is_finite():
			arrived = _flat(p.global_position, t.move_goal) < near
	t.kind = MOVE_NONE
	t.move_goal = Vector3.INF
	t.planted = 0.0
	match k:
		MOVE_COVER:
			if arrived and t.cover_kind != COVER_NONE:
				t.cover_state = t.cover_dest
				t.hide_time = 0.0
			else:
				_leave_cover(t)
			_after_voluntary(t)
		MOVE_HIDE:
			if arrived and t.cover_kind != COVER_NONE:
				t.cover_state = CS_HIDE
				t.hide_time = 0.0
			else:
				_leave_cover(t)
		MOVE_PEEK:
			if arrived and t.cover_kind != COVER_NONE:
				t.cover_state = CS_PEEK
			else:
				_leave_cover(t)
		MOVE_CLEAR:
			t.clear_tries += 1
			t.move_cd = maxf(t.move_cd, 0.5)
		MOVE_DODGE:
			t.dodge_ms = now
			t.move_cd = maxf(t.move_cd, 0.6)
		MOVE_RETREAT:
			t.retreated = true
			_after_voluntary(t)
		MOVE_SCATTER, MOVE_CLOSE:
			pass
		_:
			_after_voluntary(t)
	if _in(FLIP_MASK, k) and randf() < SIDE_FLIP:
		t.side = -t.side


func _after_voluntary(t: Tac) -> void:
	t.move_cd = randf_range(MOVE_COOLDOWN.x, MOVE_COOLDOWN.y) * t.cd_scale
	t.bursts = 0
	if t.cover_kind != COVER_NONE:
		t.bursts_per_move = randi_range(COVER_BURSTS.x, COVER_BURSTS.y)
	else:
		t.bursts_per_move = randi_range(BURSTS_PER_MOVE.x, BURSTS_PER_MOVE.y)


# ==============================================================================
#  DECKUNG: VERSTECK UND AUSGUCK
# ==============================================================================

## Zyklus in Deckung (geparkt, kein Sprung): Deckung weg oder umgangen -> neuer Platz. Im Versteck läuft die Feuerpause
## hier ab (npc_combat zählt sie nur, wenn er feuern darf); PEEK_LEAD vor dem Stoß (spätestens nach HIDE_MAX) tritt er
## hervor. Im Ausguck nach dem Stoß zurück, wenn die Pause lang genug ist – nach einem Treffer sofort.
## true: Dieses Bild ist erledigt.
func _cover_step(f, t: Tac, now: int, delta: float) -> bool:
	if _cover_lost(t) or _flanked(t):
		_leave_cover(t)
		_set_want(t, WANT_RELOCATE, now, 3000, true)
		return false
	match t.cover_state:
		CS_HIDE:
			t.hide_time += delta
			if float(f.burst) <= 0.0:
				f.pause = float(f.pause) - delta
			# Jeder Ortswechsel-Wunsch (auch der schon aufgelöste, den die Truppgrenze aufgeschoben hat)
			var relocating := _priority(t.want) == 2 and (t.want_forced or t.move_cd <= 0.0)
			if relocating:
				return false   # vom Versteck aus gleich weiter
			if float(f.pause) <= PEEK_LEAD or t.hide_time >= HIDE_MAX or float(f.unseen) >= HIDE_UNSEEN_PEEK:
				_shuffle(f, t, MOVE_PEEK)
			return true
		CS_PEEK:
			if t.want == MOVE_HIDE:
				if t.want_forced or (float(f.burst) <= 0.0 and float(f.pause) > PEEK_LEAD + 0.25):
					t.want = MOVE_NONE
					t.want_forced = false
					_npc._cease_fire(f)
					f.pause = maxf(float(f.pause), PEEK_LEAD + 0.4)
					_shuffle(f, t, MOVE_HIDE)
					return true
				if float(f.burst) <= 0.0:
					t.want = MOVE_NONE   # Pause zu kurz: gleich wieder feuern
	return false


## Kurzer Schritt zwischen Versteck und Ausguck (ohne Entscheidung, ohne Strahl: beide Punkte sind beim Beziehen geprüft).
func _shuffle(f, t: Tac, kind: int) -> void:
	var p = f.person
	var point: Vector3 = t.peek if kind == MOVE_PEEK else t.hide
	if not point.is_finite():
		_leave_cover(t)
		return
	var at: Vector3 = p.global_position
	var dist := _flat(at, point)
	if dist < 0.35:
		t.cover_state = CS_PEEK if kind == MOVE_PEEK else CS_HIDE
		t.hide_time = 0.0
		return
	var ok: bool = p.hop_to(point, SHUFFLE_PACE, dist / SHUFFLE_PACE * HOP_TIME_FACTOR + HOP_MAX_TIME_PAD)
	if not ok:
		_leave_cover(t)
		return
	hops += 1
	t.kind = kind
	t.move_goal = point
	t.step_dir = Vector3(point.x - at.x, 0.0, point.z - at.z).normalized()
	t.planted = 0.0
	if kind == MOVE_HIDE:
		_npc._cease_fire(f)


## Die eigene Deckung steht im Schuss: einmal weiter hinaustreten (PEEK_FIX), beim zweiten Mal einen neuen Platz suchen.
func _fix_peek(f, t: Tac, now: int) -> void:
	if t.cover_kind == COVER_NONE:
		return
	t.peek_fix += 1
	var out := Vector3(t.peek.x - t.hide.x, 0.0, t.peek.z - t.hide.z)
	if t.peek_fix > 1 or t.kind != MOVE_NONE or out.length_squared() < 0.01:
		_leave_cover(t)
		_set_want(t, WANT_RELOCATE, now, 3000, true)
		return
	var peek := t.peek + out.normalized() * PEEK_FIX
	if t.walkway_only and not Walker._on_walkway(peek):
		_leave_cover(t)
		_set_want(t, WANT_RELOCATE, now, 3000, true)
		return
	var inter = _inter()
	if inter != null and inter.footprint_normal(peek) != Vector3.ZERO:
		_leave_cover(t)
		_set_want(t, WANT_RELOCATE, now, 3000, true)
		return
	t.peek = peek
	_shuffle(f, t, MOVE_PEEK)


func _take_cover(t: Tac, pick: CoverPick, dest_state: int) -> void:
	t.cover_kind = pick.kind
	t.cover_ref = pick.ref
	t.cover_pos = pick.center
	t.cover_toward = pick.toward
	t.car_pos = pick.car_pos
	t.hide = pick.hide
	t.peek = pick.peek
	t.cover_state = CS_MOVING
	t.cover_dest = dest_state
	t.hide_time = 0.0
	t.peek_fix = 0
	t.own_cover_hit = false


static func _leave_cover(t: Tac) -> void:
	t.cover_kind = COVER_NONE
	t.cover_ref = null
	t.cover_state = CS_NONE
	t.hide = Vector3.INF
	t.peek = Vector3.INF
	t.own_cover_hit = false


## Deckung zerschossen, umgekippt, verschwunden – oder der Wagen ist weggefahren?
static func _cover_lost(t: Tac) -> bool:
	match t.cover_kind:
		COVER_PROP:
			var prop = t.cover_ref
			if prop == null or bool(prop.destroyed) or bool(prop.hidden) or bool(prop.toppled) or bool(prop.removed):
				return true
			var node = prop.node
			return node != null and not is_instance_valid(node)
		COVER_CAR:
			var car = t.cover_ref
			if car == null or bool(car.asleep) or float(car.health) <= 0.0:
				return true
			var node = car.node
			if node == null or not is_instance_valid(node):
				return true
			var at: Vector3 = node.global_position
			return _flat(at, t.car_pos) > CAR_MOVED
	return false


## Umgangen: Der Gegner steht nicht mehr hinter der Deckung (Richtung vom Versteck weicht mehr als ~75° ab).
static func _flanked(t: Tac) -> bool:
	var to_enemy := Vector3(t.goal.x - t.hide.x, 0.0, t.goal.z - t.hide.z)
	if to_enemy.length_squared() < 0.01:
		return true
	return t.cover_toward.dot(to_enemy.normalized()) < FLANKED_DOT


# ==============================================================================
#  ENTSCHEIDUNG: KANDIDATEN, PRÜFUNG, START
# ==============================================================================

## Einen Platz für die Bewegung kind suchen und den Sprung starten. Die Kandidaten (≤ MAX_CAND) prüft erst _spot_ok
## ohne Strahl, die ersten VALIDATE_MAX danach mit Strahlen (Weg frei, Sicht vom Platz, bei Hausecken das Versteck).
## target: Ziel des Herangehens (CLOSE). true: Der Sprung läuft.
func _decide(f, t: Tac, kind: int, target := Vector3.INF) -> bool:
	var started := Time.get_ticks_usec()
	decisions += 1
	var p = f.person
	_prepare(f, t, p)
	_generate(t, kind, target)
	var ok := _try(f, t, p)
	var used := Time.get_ticks_usec() - started
	decide_usec += used
	decide_max = maxi(decide_max, used)
	_usec_ring[_usec_at % USEC_RING] = used
	_usec_at += 1
	return ok


## Lage für eine Entscheidung: Ort, Richtungen zum Gegner, Band, Leine, Nachbarn (einmal je Bild gesammelt) und die Seite
## mit weniger Kameraden (sonst die gemerkte, die nach jedem Wechsel meist umspringt).
func _prepare(f, t: Tac, p) -> void:
	_me = p.global_position
	_me_ground = Terrain.ground_at(_me.x, _me.z) if Terrain.active else 0.0
	_space = p.get_world_3d().direct_space_state
	_rays_left = RAYS_PER_DECISION
	_c_n = 0
	_car_buf_ok = false
	_pick_n = 0
	_bandv = _band_now(f, t)
	_leash = _leash_of(p)
	_blocked = f.blocked_by
	var to := Vector3(t.goal.x - _me.x, 0.0, t.goal.z - _me.z)
	_fwd = to.normalized() if to.length_squared() > 0.01 else Vector3.FORWARD
	_side_v = Vector3(-_fwd.z, 0.0, _fwd.x)
	_build_cache()
	_gather(f, t)
	var plus := 0
	var minus := 0
	for k in _near_n:
		if _near_ally[k] == 0:
			continue
		var q := _nb_pos[_near_idx[k]]
		if _side_v.dot(q - _me) > 0.0:
			plus += 1
		else:
			minus += 1
	_pref = t.side
	if plus > minus:
		_pref = -1.0
	elif minus > plus:
		_pref = 1.0


## Schmale Lage für den Granaten-Sprung (ohne Nachbarn: Weg da ist wichtiger als Abstand).
func _prepare_light(t: Tac, p) -> void:
	_me = p.global_position
	_me_ground = Terrain.ground_at(_me.x, _me.z) if Terrain.active else 0.0
	_space = p.get_world_3d().direct_space_state
	_rays_left = SCATTER_TURN.size()
	_c_n = 0
	_car_buf_ok = false
	_near_n = 0
	_leash = Vector3.INF
	_bandv = t.band


func _generate(t: Tac, kind: int, target: Vector3) -> void:
	var side := _side_v * _pref
	match kind:
		MOVE_DASH:
			_add_dash(t, side)
		MOVE_COVER:
			_add_cover(t, COVER_ANY)
			_add_dash(t, side)
		MOVE_BOUND:
			if t.doc_key != HORDE_DOC:
				_add_cover(t, COVER_CLOSER)   # JAGD+LEBEN (2026-11-24), K1: die Horde springt nur vor, nie in eine Deckung
			_add(_me + side * ADVANCE_SIDE + _fwd * randf_range(BOUND_LEN.x, BOUND_LEN.y), MOVE_BOUND)
			_add(_me - side * ADVANCE_SIDE + _fwd * randf_range(BOUND_LEN.x, BOUND_LEN.y), MOVE_BOUND)
			_add(_me + _fwd * BOUND_LEN.x, MOVE_BOUND)
		MOVE_STRAFE:
			# diagonal: zu weit weg leicht nach vorn, sonst leicht zurück
			var lean := STRAFE_FWD if t.d > (_bandv.x + _bandv.y) * 0.5 else -STRAFE_FWD
			_add(_me + side * STRAFE_SIDE + _fwd * lean, MOVE_STRAFE)
			_add(_me + side * STRAFE_SIDE - _fwd * lean, MOVE_STRAFE)
			_add(_me - side * STRAFE_SIDE + _fwd * lean, MOVE_STRAFE)
			_add(_me - side * STRAFE_SIDE - _fwd * lean, MOVE_STRAFE)
		MOVE_BACK:
			_add(_me + side * BACK_SIDE - _fwd * randf_range(BACK_LEN.x, BACK_LEN.y), MOVE_BACK)
			_add(_me - side * BACK_SIDE - _fwd * randf_range(BACK_LEN.x, BACK_LEN.y), MOVE_BACK)
			_add(_me - _fwd * BACK_LEN.y, MOVE_BACK)
		MOVE_ADVANCE:
			_add(_me + side * ADVANCE_SIDE + _fwd * randf_range(ADVANCE_LEN.x, ADVANCE_LEN.y), MOVE_ADVANCE)
			_add(_me - side * ADVANCE_SIDE + _fwd * randf_range(ADVANCE_LEN.x, ADVANCE_LEN.y), MOVE_ADVANCE)
			_add(_me + _fwd * ADVANCE_LEN.x, MOVE_ADVANCE)
		MOVE_DODGE:
			_add(_me + side * randf_range(DODGE_LEN.x, DODGE_LEN.y), MOVE_DODGE)
			_add(_me - side * randf_range(DODGE_LEN.x, DODGE_LEN.y), MOVE_DODGE)
			_add(_me + side * DODGE_LEN.x * 0.8 - _fwd * 0.8, MOVE_DODGE)
		MOVE_CLEAR:
			# weg von dem, der im Weg steht (Kamerad, Wandkante), sonst zur bevorzugten Seite
			var away := side
			if _blocked.is_finite():
				var toward_block := _side_v.dot(_blocked - _me)
				if absf(toward_block) > 0.2:
					away = _side_v * (-signf(toward_block))
			_add(_me + away * CLEAR_LEN.x, MOVE_CLEAR)
			_add(_me + away * CLEAR_LEN.y, MOVE_CLEAR)
			_add(_me + away * (CLEAR_LEN.x + 0.6) + _fwd * 0.6, MOVE_CLEAR)
			_add(_me - away * (CLEAR_LEN.x + 0.3), MOVE_CLEAR)
		MOVE_FLANK:
			_add_flank(t)
			_add_dash(t, side)
		MOVE_RETREAT:
			_add_cover(t, COVER_FARTHER)
			_add_retreat(t)
		MOVE_CLOSE:
			var to := Vector3(target.x - _me.x, 0.0, target.z - _me.z)
			var length := minf(to.length(), APPROACH_HOP)
			if length > 0.5:
				var dir := to.normalized()
				_add(_me + dir * length, MOVE_CLOSE)
				_add(_me + dir.rotated(Vector3.UP, CLOSE_TURN) * length * 0.8, MOVE_CLOSE)
				_add(_me + dir.rotated(Vector3.UP, -CLOSE_TURN) * length * 0.8, MOVE_CLOSE)


func _add(spot: Vector3, kind: int, pick: CoverPick = null) -> void:
	if _c_n >= MAX_CAND:
		return
	_c_spot[_c_n] = _on_ground(spot)
	_c_kind[_c_n] = kind
	_c_cover[_c_n] = pick
	_c_n += 1


## Seitensprung: zwei Längen zur bevorzugten Seite, eine zur anderen – mit Korrektur zum Band (zu weit: etwas vor,
## zu nah: etwas zurück).
func _add_dash(t: Tac, side: Vector3) -> void:
	var corr := 0.0
	if t.d > _bandv.y:
		corr = DASH_CORR_FWD
	elif t.d < _bandv.x:
		corr = -DASH_CORR_BACK
	var a := randf_range(DASH_LEN.x, DASH_LEN.y)
	_add(_me + side * a + _fwd * (corr - randf_range(0.0, DASH_BACK)), MOVE_DASH)
	_add(_me + side * (DASH_LEN.x + DASH_LEN.y - a) + _fwd * corr, MOVE_DASH)
	_add(_me - side * randf_range(DASH_LEN.x, DASH_LEN.y) + _fwd * (corr - randf_range(0.0, DASH_BACK)), MOVE_DASH)
	# Schmaler Gehweg, Gegner längs der Straße: quer ist nach zwei Metern Bordstein oder Fassade – dann schräg längs
	_add(_me + _fwd * (DASH_LEN.x if corr > 0.0 else -DASH_LEN.x) + side * 0.8, MOVE_DASH)


## Flankensprung: auf dem Kreis um den Gegner (Abstand im Band) weg von der Mitte des eigenen Trupps.
func _add_flank(t: Tac) -> void:
	var from_goal := Vector3(_me.x - t.goal.x, 0.0, _me.z - t.goal.z)
	var gap := from_goal.length()
	if gap < 1.0:
		return
	var radius := clampf(gap, _bandv.x, _bandv.y)
	var base := atan2(from_goal.x, from_goal.z)
	var turn := _pref
	if t.team_center.is_finite():
		var c := Vector3(t.team_center.x - t.goal.x, 0.0, t.team_center.z - t.goal.z)
		if c.length_squared() > 1.0:
			var diff := wrapf(base - atan2(c.x, c.z), -PI, PI)
			if absf(diff) >= deg_to_rad(FLANK_MAX_DEG):
				return
			if absf(diff) > 0.05:
				turn = signf(diff)
	for deg: float in [randf_range(FLANK_ARC.x, FLANK_ARC.y), FLANK_ARC.x * 0.6]:
		var angle := base + turn * deg_to_rad(deg)
		var spot := t.goal + Vector3(sin(angle), 0.0, cos(angle)) * radius
		if _flat(spot, _me) <= FLANK_HOP_MAX:
			_add(spot, MOVE_FLANK)


## Rückzug: zur Mitte der eigenen Leute, wenn sie hinter ihm liegt, sonst gerade oder schräg zurück.
func _add_retreat(t: Tac) -> void:
	var back := -_fwd
	if t.team_center.is_finite() and t.team_n > 1:
		var to_c := Vector3(t.team_center.x - _me.x, 0.0, t.team_center.z - _me.z)
		var gap := to_c.length()
		if gap > 3.0 and to_c.dot(back) > 0.0:
			_add(_me + to_c / gap * minf(gap, RETREAT_LEN.y), MOVE_RETREAT)
	var length := randf_range(RETREAT_LEN.x, RETREAT_LEN.y)
	_add(_me + back * length, MOVE_RETREAT)
	_add(_me + back.rotated(Vector3.UP, RETREAT_TURN) * length, MOVE_RETREAT)
	_add(_me + back.rotated(Vector3.UP, -RETREAT_TURN) * length, MOVE_RETREAT)
	_add(_me + back * RETREAT_LEN.x, MOVE_RETREAT)


## Deckungen in der Nähe (höchstens COVER_MAX, die besten nach Weg, Band und etwas Zufall) als Kandidaten vorn anstellen.
## mode: COVER_CLOSER nur näher am Gegner (Vorrücken), COVER_FARTHER nur weiter weg (Rückzug).
func _add_cover(t: Tac, mode: int) -> void:
	if t.machine:
		return
	_pick_n = 0
	_pool_used = 0
	_my_gap = _flat(_me, t.goal)
	_mid_band = (_bandv.x + _bandv.y) * 0.5
	var eye := t.goal + Vector3.UP * ENEMY_EYE_Y
	_cover_props(t, mode, eye)
	_cover_cars(t, mode, eye)
	_cover_corners(t, mode)
	for i in _pick_n:
		var pick: CoverPick = _picks[i]
		_add(pick.hide, MOVE_COVER, pick)


## Hohe Straßenobjekte (props.cover_near: Automat, Litfaßsäule, Baum, Kiosk, Kasten ...): Versteck genau hinter dem
## Objekt auf der Linie vom Gegner, Ausguck daneben auf der Seite, auf der er schon steht.
func _cover_props(t: Tac, mode: int, eye: Vector3) -> void:
	var props = _props()
	if props == null:
		return
	props.cover_near(_me, COVER_REACH, COVER_MIN_HEIGHT, _cover_buf)
	for prop in _cover_buf:
		if prop == t.cover_ref:
			continue
		var c: Vector3 = prop.position
		var r: float = prop.radius
		if String(prop.kind) == "furniture":
			var rect: Rect2 = prop.rect
			var middle := rect.get_center()
			c = Vector3(middle.x, c.y, middle.y)
			r = maxf(rect.size.x, rect.size.y) * 0.5
		var away := Vector3(c.x - t.goal.x, 0.0, c.z - t.goal.z)
		var gap := away.length()
		if gap < r + COVER_ENEMY_MIN:
			continue
		away /= gap
		var perp := Vector3(-away.z, 0.0, away.x)
		if perp.dot(_me - c) < 0.0:
			perp = -perp
		var hide := _on_ground(c + away * (r + COVER_HIDE_GAP))
		var peek := _on_ground(hide + perp * (r + COVER_PEEK_GAP))
		var foot := c.y
		var top := foot + float(prop.height)
		# Versteck: Die Linie vom Auge des Gegners zur Brust geht durch das Objekt (bei einem Ziel weit oben nicht immer)
		if not _seg_cyl(eye, hide + Vector3.UP * CHEST_Y, c, r, foot, top):
			continue
		# Ausguck: Die eigene Schussbahn streift das Objekt nicht – sonst ein Stück weiter hinaus
		if _seg_cyl(peek + Vector3.UP * MUZZLE_Y, t.aim, c, r, foot, top):
			peek = _on_ground(peek + perp * PEEK_FIX)
			if _seg_cyl(peek + Vector3.UP * MUZZLE_Y, t.aim, c, r, foot, top):
				continue
		_offer(t, mode, COVER_PROP, prop, c, hide, peek, -away, Vector3.ZERO)


## Hohe STEHENDE Wagen (Transporter, Laster, Taxi, Coupé ...; Höhe aus VehicleBuilder.TYPES): Versteck auf der Seite
## gegenüber dem Gegner, Ausguck neben dem Heck oder der Front. Geprüft mit dem Trefferkasten (combat._car_box_hit).
func _cover_cars(t: Tac, mode: int, eye: Vector3) -> void:
	if _traffic == null or _combat == null:
		return
	if Time.get_ticks_msec() - _still_ms > STILL_CARS_STALE_MS:
		_refresh_still_cars()   # sonst frisch genug aus dem Trupp-Takt (_team_pass)
	for i in _still_cars.size():
		# Vorauswahl (höchstens STILL_CARS_MS alt): erst der Abstand am gemerkten Ort, dann frisch nachprüfen
		var was := _still_pos[i]
		if _flat(was, _me) > COVER_CAR_REACH + CAR_MOVED or absf(was.y - _me.y) > 2.0:
			continue
		var car = _still_cars[i]
		if car == t.cover_ref or bool(car.asleep) or float(car.health) <= 0.0 or not car.occupants.is_empty():
			continue
		if not (bool(car.parked) or bool(car.at_curb) or absf(float(car.speed)) < CAR_STILL):
			continue
		var node = car.node
		if node == null or not is_instance_valid(node):
			continue
		var c: Vector3 = node.global_position
		if _flat(c, _me) > COVER_CAR_REACH or absf(c.y - _me.y) > 1.5:
			continue
		var head: Vector3 = car.heading
		head.y = 0.0
		if head.length_squared() < 0.0001:
			continue
		head = head.normalized()
		var across := head.cross(Vector3.UP)
		var half_l: float = car.half_length
		var half_w: float = car.half_width
		var away := Vector3(c.x - t.goal.x, 0.0, c.z - t.goal.z)
		var gap := away.length()
		if gap < half_l + COVER_ENEMY_MIN:
			continue
		away /= gap
		var perp := Vector3(-away.z, 0.0, away.x)
		if perp.dot(_me - c) < 0.0:
			perp = -perp
		var depth := absf(away.dot(head)) * half_l + absf(away.dot(across)) * half_w
		var width := absf(perp.dot(head)) * half_l + absf(perp.dot(across)) * half_w
		var hide := _on_ground(c + away * (depth + CAR_HIDE_GAP))
		var peek := _on_ground(hide + perp * (width + COVER_PEEK_GAP))
		var seg := hide + Vector3.UP * CHEST_Y - eye
		var length := seg.length()
		if length < 0.5:
			continue
		var hidden: float = _combat._car_box_hit(car, eye, seg / length, length)
		if hidden >= length:
			continue   # über das Dach hinweg zu sehen (Ziel hoch oben)
		if _car_in_shot(car, peek, t.aim):
			peek = _on_ground(peek + perp * PEEK_FIX)
			if _car_in_shot(car, peek, t.aim):
				continue
		_offer(t, mode, COVER_CAR, car, c, hide, peek, -away, c)


## Vorauswahl der Deckungswagen: alle STILL_CARS_MS einmal die wachen Wagen durchgehen (stehend, leer, heil, hoch genug)
## und ihren Ort merken. Gemessen: die volle Schleife je Entscheidung kostete ~60 µs bei 56 wachen Wagen.
func _refresh_still_cars() -> void:
	if _traffic == null:
		return
	_still_ms = Time.get_ticks_msec()
	_still_cars.clear()
	_still_pos.clear()
	for car in _traffic.awake:
		if bool(car.asleep) or float(car.health) <= 0.0 or not car.occupants.is_empty():
			continue
		if not (bool(car.parked) or bool(car.at_curb) or absf(float(car.speed)) < CAR_STILL):
			continue
		var node = car.node
		if node == null or not is_instance_valid(node):
			continue
		var spec: Dictionary = VehicleBuilder.TYPES.get(car.type_name, {})
		if float(spec.get("height", 1.2)) < COVER_MIN_HEIGHT:
			continue
		_still_cars.append(car)
		_still_pos.append(node.global_position)


func _forget_still_cars() -> void:
	if _still_cars.is_empty():
		return
	_still_cars.clear()
	_still_pos.clear()
	_still_ms = -100000


## Läge der eigene Deckungswagen in der Schussbahn vom Ausguck?
func _car_in_shot(car, peek: Vector3, aim: Vector3) -> bool:
	var muzzle := peek + Vector3.UP * MUZZLE_Y
	var shot := aim - muzzle
	var length := shot.length()
	if length < 0.5:
		return false
	var hit: float = _combat._car_box_hit(car, muzzle, shot / length, length)
	return hit < length


## Hausecken (building_interiors.footprints_near, höchstens CORNER_MAX): Steht der Gegner jenseits der einen Hauswand und
## hinter der Flucht der anderen, versteckt er sich an der anderen Wand hinter der Ecke und tritt zum Feuern an ihr vorbei.
## Ob das Haus ihn wirklich verdeckt, prüft später ein Strahl (_corner_hidden).
func _cover_corners(t: Tac, mode: int) -> void:
	var inter = _inter()
	if inter == null or not inter.has_method("footprints_near"):
		return
	_fp_buf.clear()
	inter.footprints_near(_me, _fp_buf, CORNER_REACH)   # eine Ecke in CORNER_REACH liegt auf einem Grundriss in CORNER_REACH
	var found := 0
	for fp in _fp_buf:
		if found >= CORNER_MAX:
			return
		var center: Vector3 = fp[0]
		var half: Vector2 = fp[1]
		var yaw: float = fp[2]
		var ax := Vector3(cos(yaw), 0.0, -sin(yaw))   # Achsen des Hauses (wie Vector3.rotated um UP)
		var az := Vector3(sin(yaw), 0.0, cos(yaw))
		for corner_i in 4:
			var sx := -1.0 if corner_i & 1 == 0 else 1.0
			var sz := -1.0 if corner_i & 2 == 0 else 1.0
			var corner := center + ax * (sx * half.x) + az * (sz * half.y)
			if _flat(corner, _me) > CORNER_REACH:
				continue
			var nx := ax * sx
			var nz := az * sz
			var e := Vector3(t.goal.x - corner.x, 0.0, t.goal.z - corner.z)
			var face := Vector3.ZERO
			var other := Vector3.ZERO
			if e.dot(nz) > CORNER_ENEMY_OUT and e.dot(nx) < -CORNER_ENEMY_IN:
				face = nx
				other = nz
			elif e.dot(nx) > CORNER_ENEMY_OUT and e.dot(nz) < -CORNER_ENEMY_IN:
				face = nz
				other = nx
			else:
				continue
			var hide := _on_ground(corner + face * CORNER_OUT - other * CORNER_BACK)
			var peek := _on_ground(corner + face * CORNER_OUT + other * CORNER_PEEK)
			_offer(t, mode, COVER_CORNER, null, _on_ground(corner), hide, peek, e.normalized(), Vector3.ZERO)
			found += 1
			break   # eine Ecke je Haus


## Deckung bewerten und einsortieren (aufsteigend, höchstens COVER_MAX): kurzer Weg, Ausguck nah an der Bandmitte, Zufall.
func _offer(t: Tac, mode: int, kind: int, ref, center: Vector3, hide: Vector3, peek: Vector3, toward: Vector3,
		car_pos: Vector3) -> void:
	var peek_gap := _flat(peek, t.goal)
	var hide_gap := _flat(hide, t.goal)
	if mode == COVER_CLOSER and peek_gap > _my_gap - 1.0:
		return
	if mode == COVER_FARTHER and hide_gap < _my_gap + 1.5:
		return
	var score := _flat(_me, hide) * 0.6 + absf(peek_gap - _mid_band) * 0.3 + randf() * 1.5
	if mode == COVER_CLOSER:
		score += peek_gap * 0.2
	elif mode == COVER_FARTHER:
		score -= hide_gap * 0.2
	if _pick_n >= COVER_MAX and score >= _pick_score[COVER_MAX - 1]:
		return
	# Aus dem Vorrat: frei, solange die Liste nicht voll ist – sonst das verdrängte letzte
	var pick: CoverPick
	if _pick_n < COVER_MAX:
		pick = _pick_pool[_pool_used]
		_pool_used += 1
	else:
		pick = _picks[COVER_MAX - 1]
	pick.kind = kind
	pick.ref = ref
	pick.center = center
	pick.hide = hide
	pick.peek = peek
	pick.toward = toward
	pick.car_pos = car_pos
	if _pick_n < COVER_MAX:
		_pick_n += 1
	var at := _pick_n - 1
	while at > 0 and _pick_score[at - 1] > score:
		_picks[at] = _picks[at - 1]
		_pick_score[at] = _pick_score[at - 1]
		at -= 1
	_picks[at] = pick
	_pick_score[at] = score


## Kandidaten der Reihe nach: erst ohne Strahl prüfen, dann höchstens VALIDATE_MAX mit Strahlen. Der erste, der passt, wird
## angelaufen.
func _try(f, t: Tac, p) -> bool:
	var tested := 0
	for i in _c_n:
		var kind := _c_kind[i]
		var pick: CoverPick = _c_cover[i]
		if pick != null:
			if not _spot_ok(t, pick.peek, MOVE_COVER, BAND_FULL) or not _spot_ok(t, pick.hide, MOVE_COVER, BAND_UPPER):
				continue
		elif not _spot_ok(t, _c_spot[i], kind, _band_mode(kind)):
			continue
		if tested >= VALIDATE_MAX or _rays_left <= 0:
			return false
		tested += 1
		if pick != null:
			if _try_cover(f, t, p, pick):
				return true
			continue
		var spot := _c_spot[i]
		if not _path_clear(t, spot):
			continue
		if _in(SIGHT_MASK, kind) and not _sees_from(spot, t.aim):
			continue
		return _start(f, t, p, kind, spot)
	return false


## Deckung anlaufen: ins Versteck, oder – steht die Deckung selbst im Weg (er steht noch auf der Gegnerseite) – zum
## Ausguck. Vom Ausguck muss er das Ziel sehen; bei einer Hausecke muss das Haus das Versteck wirklich verdecken.
func _try_cover(f, t: Tac, p, pick: CoverPick) -> bool:
	var dest := pick.hide
	var state := CS_HIDE
	if not _path_clear(t, pick.hide):
		if not _path_clear(t, pick.peek):
			return false
		dest = pick.peek
		state = CS_PEEK
	if not _sees_from(pick.peek, t.aim):
		return false
	if pick.kind == COVER_CORNER and not _corner_hidden(t, pick.hide):
		return false
	return _start(f, t, p, MOVE_COVER, dest, pick, state)


static func _band_mode(kind: int) -> int:
	match kind:
		MOVE_DODGE, MOVE_RETREAT:
			return BAND_UPPER
		MOVE_SCATTER, MOVE_CLOSE:
			return BAND_NONE
	return BAND_FULL


## Taugt der Platz? Ohne Strahl, in dieser Reihenfolge: Band und Reichweite, Leine (Gefolge, Wachen), Gehweg (wer nur den
## Gehweg kennt: Ziel, Mitte und ein Stück dahinter), Hausgrundriss (Ziel, Mitte, drei Viertel – keine Türdurchgänge,
## kein Einbruch), Höhe, gesperrte Granatenstellen, Abstand zu jeder Figur und ihrem Sprungziel, nicht in der Schusslinie
## eines Kameraden und kein Kamerad in der eigenen.
func _spot_ok(t: Tac, spot: Vector3, kind: int, band_mode: int) -> bool:
	var step := Vector3(spot.x - _me.x, 0.0, spot.z - _me.z)
	var length := step.length()
	if length < 0.3:
		return false
	var dir := step / length
	if band_mode != BAND_NONE:
		if _flat(spot, t.goal) < t.min_flat + 0.3:
			return false
		var dd := (spot + Vector3.UP * MUZZLE_Y).distance_to(t.aim)
		if dd > t.reach * BAND_REACH:
			return false
		if band_mode == BAND_FULL and dd < maxf(_bandv.x * BAND_LOW, MIN_RANGE):
			return false
	if kind != MOVE_SCATTER:
		# Leine nur EINWÄRTS streng: Wer schon draußen steht (das Herangehen kennt keine Leine), darf jeden Platz nehmen,
		# der ihn mindestens 0,5 m zurückbringt – sonst fiele jeder Kandidat durch, und er stünde festgenagelt.
		if _leash.is_finite():
			var out_l := _flat(spot, _leash)
			if out_l > LEASH_SPOT and out_l > _flat(_me, _leash) - 0.5:
				return false
		if t.anchor.is_finite():
			var out_a := _flat(spot, t.anchor)
			if out_a > GUARD_LEASH and out_a > _flat(_me, t.anchor) - 0.5:
				return false
	var mid := _me.lerp(spot, 0.5)
	if t.walkway_only:
		if not Walker._on_walkway(spot) or not Walker._on_walkway(mid):
			return false
		if not Walker._on_walkway(spot + dir * WALKWAY_MARGIN):
			return false
	var inter = _inter()
	if inter != null:
		if inter.footprint_normal(spot) != Vector3.ZERO or inter.footprint_normal(mid) != Vector3.ZERO:
			return false
		if inter.footprint_normal(_me.lerp(spot, 0.75)) != Vector3.ZERO:
			return false
	if absf(spot.y - _me.y) > MAX_STEP_RISE:
		return false
	# Granatensprung: nur die Sperre der Granate, vor der er flieht, zählt nicht – nie in eine zweite Ladung hinein
	if _in_danger(spot, _scatter_src if kind == MOVE_SCATTER else Vector3.INF):
		return false
	var muzzle := spot + Vector3.UP * MUZZLE_Y
	for k in _near_n:
		var i := _near_idx[k]
		var q := _nb_pos[i]
		if _flat(spot, q) < STEP_CLEARANCE or _flat(spot, _nb_goal[i]) < STEP_CLEARANCE:
			return false
		if _near_ally[k] == 0:
			continue
		var their_aim := _nb_aim[i]
		if their_aim.is_finite() and _on_line(q + Vector3.UP * MUZZLE_Y, their_aim, spot):
			return false   # er stünde dem Kameraden in der Schusslinie
		if _on_line(muzzle, t.aim, q):
			return false   # der Kamerad stünde in seiner
	return true


## Wegstrahl knapp über den Füßen (Wände, Geländer, Möbel, loser Müll), für Figuren, die auf die Fahrbahn dürfen, dazu
## die Wagen (sie haben keinen Physikkörper: Trefferkasten combat._car_box_hit).
func _path_clear(t: Tac, spot: Vector3) -> bool:
	if _flat(_me, spot) < 0.5:
		return true
	if _rays_left <= 0:
		return false
	_rays_left -= 1
	rays += 1
	var from := _me + Vector3.UP * STEP_RAY_Y
	var to := spot + Vector3.UP * STEP_RAY_Y
	_ray.from = from
	_ray.to = to
	_ray.collision_mask = WALK_MASK
	if not _space.intersect_ray(_ray).is_empty():
		return false
	return t.walkway_only or not _cars_block(from, to)


## Sieht er vom Platz aus das Ziel (Gebäude im Weg)?
func _sees_from(spot: Vector3, aim: Vector3) -> bool:
	if _rays_left <= 0:
		return false
	_rays_left -= 1
	rays += 1
	_ray.from = spot + Vector3.UP * EYE_Y
	_ray.to = aim
	_ray.collision_mask = Config.LAYER_BUILDINGS
	return _space.intersect_ray(_ray).is_empty()


## Verdeckt das Haus das Versteck an der Ecke wirklich (Strahl vom Auge des Gegners)?
func _corner_hidden(t: Tac, hide: Vector3) -> bool:
	if _rays_left <= 0:
		return false
	_rays_left -= 1
	rays += 1
	_ray.from = t.goal + Vector3.UP * ENEMY_EYE_Y
	_ray.to = hide + Vector3.UP * CHEST_Y
	_ray.collision_mask = Config.LAYER_BUILDINGS
	return not _space.intersect_ray(_ray).is_empty()


func _cars_block(from: Vector3, to: Vector3) -> bool:
	if _traffic == null or _combat == null:
		return false
	var seg := to - from
	var length := seg.length()
	if length < 0.1:
		return false
	var dir := seg / length
	if not _car_buf_ok:
		_near_cars(maxf(length, CAR_SCAN))
	for i in _car_buf.size():
		var at := _car_pos[i]
		if absf(at.x - from.x) > length + CAR_NEAR or absf(at.z - from.z) > length + CAR_NEAR:
			continue
		var hit: float = _combat._car_box_hit(_car_buf[i], from, dir, length)
		if hit < length:
			return true
	return false


## Wagen um den Platz der laufenden Entscheidung einmal sammeln (auch fahrende – sie blocken den Weg ebenso); jeder
## Wegstrahl danach geht nur diese Liste durch statt aller wachen Wagen mit je einem Knotenaufruf.
func _near_cars(reach: float) -> void:
	_car_buf_ok = true
	_car_buf.clear()
	_car_pos.clear()
	var span := reach + CAR_NEAR
	for car in _traffic.awake:
		var node = car.node
		if node == null or not is_instance_valid(node):
			continue
		var at: Vector3 = node.global_position
		if absf(at.x - _me.x) > span or absf(at.z - _me.z) > span:
			continue
		_car_buf.append(car)
		_car_pos.append(at)


## Sprung starten. Läufe ohne Feuer stellen das Feuer sofort ein; ein freiwilliger Wechsel ruft Feuerschutz.
func _start(f, t: Tac, p, kind: int, spot: Vector3, pick: CoverPick = null, dest_state := CS_NONE) -> bool:
	var at: Vector3 = p.global_position
	var dist := _flat(at, spot)
	var pace := _pace_of(kind)
	if kind == MOVE_COVER and dist < 2.0:
		pace = NEAR_COVER_PACE
	var cap := pace if bool(p.can_run()) else minf(pace, Config.INJURED_MAX_SPEED)
	var ok: bool = p.hop_to(spot, pace, dist / maxf(cap, 0.5) * HOP_TIME_FACTOR + HOP_MAX_TIME_PAD)
	if not ok:
		return false
	hops += 1
	_note_move(f, kind, spot)
	t.kind = kind
	t.move_goal = spot
	var step := Vector3(spot.x - at.x, 0.0, spot.z - at.z)
	t.step_dir = step.normalized() if step.length_squared() > 0.0001 else Vector3.ZERO
	t.planted = 0.0
	t.want = MOVE_NONE
	t.want_forced = false
	if pick != null:
		_take_cover(t, pick, dest_state)
		cover_moves += 1
	elif t.cover_kind != COVER_NONE:
		_leave_cover(t)   # aus der Deckung auf einen freien Platz
	if _in(HOLD_MASK, kind):
		f.pause = maxf(float(f.pause), 0.25)
		_npc._cease_fire(f)
	if _in(GATED_MASK, kind) and kind != MOVE_ADVANCE:
		_covering_fire(f, t)
	return true


static func _pace_of(kind: int) -> float:
	match kind:
		MOVE_DASH, MOVE_BOUND, MOVE_COVER, MOVE_FLANK:
			return DASH_PACE
		MOVE_BACK:
			return BACK_PACE
		MOVE_ADVANCE:
			return ADVANCE_PACE
		MOVE_DODGE:
			return DODGE_PACE
		MOVE_CLEAR:
			return CLEAR_PACE
		MOVE_RETREAT:
			return RETREAT_PACE
		MOVE_HIDE, MOVE_PEEK:
			return SHUFFLE_PACE
		MOVE_SCATTER:
			return SCATTER_PACE
		MOVE_CLOSE:
			return CLOSE_PACE
	return STRAFE_PACE


## FEUERSCHUTZ: Läuft einer, kürzen bis zu COVERING_FIRE stehende Kameraden desselben Trupps ihre Feuerpause.
func _covering_fire(f, t: Tac) -> void:
	_build_cache()
	var given := 0
	for i in _nb_n:
		var g = _nb_f[i]
		if g == null or g == f or _nb_target[i] != f.target or _nb_side[i] != t.side_key or _nb_moving[i] == 1:
			continue
		if float(g.burst) > 0.0 or float(g.pause) <= COVER_FIRE_PAUSE.y:
			continue
		var gt = g.tac
		if gt == null or int(gt.kind) != MOVE_NONE:
			continue
		g.pause = randf_range(COVER_FIRE_PAUSE.x, COVER_FIRE_PAUSE.y)
		given += 1
		if given >= COVERING_FIRE:
			return


# ==============================================================================
#  NACHBARN UND TRUPPS
# ==============================================================================

## Alle kämpfenden Figuren (Ort, Sprungziel, Ziel ihrer Schüsse, Seite, ob sie gerade laufen) und die Agenten – höchstens
## einmal je Bild, und nur, wenn in diesem Bild eine Entscheidung ansteht.
func _build_cache() -> void:
	var frame_no := Engine.get_process_frames()
	if frame_no == _nb_frame:
		return
	_nb_frame = frame_no
	var fighters: Dictionary = _npc._fighters
	_nb_reserve(fighters.size() + 4)
	var n := 0
	for person in fighters.keys():   # .keys(): freigegebene Schlüssel derselben Adresse machen 'for in dict' endlos
		var g = fighters[person]
		if g.target == null or not is_instance_valid(person) or bool(person.is_dead):
			continue
		if person.process_mode == Node.PROCESS_MODE_DISABLED:
			continue
		var pos: Vector3 = person.global_position
		var hop: Vector3 = person.hop_goal
		var last: Vector3 = g.last_seen
		var gt = g.tac
		_nb_f[n] = g
		_nb_target[n] = g.target
		_nb_pos[n] = pos
		_nb_goal[n] = hop if hop.is_finite() else pos
		_nb_aim[n] = last + Vector3.UP
		_nb_side[n] = String(gt.side_key) if gt != null else _side_of(person)
		_nb_moving[n] = 1 if gt != null and hop.is_finite() and _in(GATED_MASK, int(gt.kind)) else 0
		n += 1
	var squad = _npc._squad
	if squad != null:
		for agent in Squads.all_agents():
			if agent == null or not is_instance_valid(agent) or bool(agent.is_dead) or agent.in_vehicle != null:
				continue
			_nb_reserve(n + 1)
			var at: Vector3 = agent.global_position
			_nb_f[n] = null
			_nb_target[n] = null
			_nb_pos[n] = at
			_nb_goal[n] = at
			_nb_aim[n] = Vector3.INF
			_nb_side[n] = _squad_key(Squads.team_of(agent))   # Multiplayer Stufe 0: je Team (Team 1 wörtlich "squad")
			_nb_moving[n] = 0
			n += 1
	_nb_n = n


## Multiplayer Stufe 0 (2026-11-17): Seitenschlüssel der Spielerseite je Team – Team 1 (und ohne Register) wörtlich "squad" wie bisher,
## sonst "squad<Team>" (Versus: die Trupps sind verschiedene Seiten, Koop: alle "squad").
static func _squad_key(team: int) -> String:
	return "squad" if team <= 1 else "squad%d" % team


## Die zweite Entscheidung im selben Bild soll den eben gestarteten Sprung schon kennen (Sprungziel, Truppgrenze).
func _note_move(f, kind: int, spot: Vector3) -> void:
	if _nb_frame != Engine.get_process_frames():
		return
	for i in _nb_n:
		if _nb_f[i] == f:
			_nb_goal[i] = spot
			if _in(GATED_MASK, kind):
				_nb_moving[i] = 1
			return


func _nb_reserve(size: int) -> void:
	if _nb_pos.size() >= size:
		return
	var grow := size + 8
	_nb_f.resize(grow)
	_nb_target.resize(grow)
	_nb_pos.resize(grow)
	_nb_goal.resize(grow)
	_nb_aim.resize(grow)
	_nb_side.resize(grow)
	_nb_moving.resize(grow)


## Nachbarn in NEIGHBOUR_RANGE um ihn; Kameraden = dieselbe Seite (Bund, Missionsseite, Gefolge mit den Agenten).
func _gather(f, t: Tac) -> void:
	_near_n = 0
	for i in _nb_n:
		if _nb_f[i] == f:
			continue
		var q := _nb_pos[i]
		if absf(q.x - _me.x) > NEIGHBOUR_RANGE or absf(q.z - _me.z) > NEIGHBOUR_RANGE:
			continue
		if _near_idx.size() <= _near_n:
			_near_idx.resize(_near_n + 16)
			_near_ally.resize(_near_n + 16)
		_near_idx[_near_n] = i
		_near_ally[_near_n] = 1 if _nb_side[i] == t.side_key else 0
		_near_n += 1


## Alle TEAM_INTERVAL: Trupps (gleiche Seite, gleiches Ziel) zählen, ihre Mitte merken, laufende zählen und einen
## Flankierer bestimmen (der Hitzigste, der nicht gerade erst flankiert hat und nicht schwer verletzt ist).
func _team_pass(now: int) -> void:
	movers = 0
	var fighters: Dictionary = _npc._fighters
	if fighters.is_empty():
		_forget_still_cars()
		return
	var teams := {}
	for person in fighters.keys():
		var g = fighters[person]
		var gt = g.tac
		if gt == null or g.target == null or int(gt.mode) == MODE_NONE:
			continue
		if not is_instance_valid(person) or bool(person.is_dead) or not is_instance_valid(g.target):
			continue
		var key: String = String(gt.side_key) + "#" + str(g.target.get_instance_id())
		if teams.has(key):
			teams[key].append(g)
		else:
			teams[key] = [g]
	if teams.is_empty():
		_forget_still_cars()   # kein Gefecht: keine Verweise auf (womöglich längst abgeräumte) Wagen halten
	elif now - _still_ms >= STILL_CARS_MS:
		_refresh_still_cars()   # Deckungswagen hier vorauswählen, nicht in einer Entscheidung (Spitzen)
	for key in teams:
		var members: Array = teams[key]
		var n := members.size()
		var center := Vector3.ZERO
		var moving := 0
		var flanking := false
		var best = null
		var best_temper := -1.0
		for g in members:
			var person = g.person
			var gt: Tac = g.tac
			var pos: Vector3 = person.global_position
			center += pos
			if _in(GATED_MASK, gt.kind) and bool(person.is_hopping()):
				moving += 1
			if gt.flank_until > now:
				flanking = true
			elif gt.flanks and now > gt.flank_until + FLANK_REST_MS and float(g.temper) > best_temper:
				if float(person.health_fraction()) > RETREAT_HP:
					best = g
					best_temper = float(g.temper)
		center /= float(n)
		for g in members:
			var gt: Tac = g.tac
			gt.team_n = n
			gt.team_center = center
		movers += moving
		peak_team_movers = maxi(peak_team_movers, moving)
		if n >= FLANK_TEAM and not flanking and best != null:
			var bt: Tac = best.tac
			bt.flank_until = now + int(randf_range(FLANK_TIME.x, FLANK_TIME.y) * 1000.0)


# ==============================================================================
#  HERANGEHEN ÜBER DIE NAVIGATION (Warteschlange)
# ==============================================================================

## Einen wartenden Laufbefehl ausgeben: höchstens einer je Bild, NAV_RATE Marken je Sekunde, und nur in einem Physikbild,
## das noch keine andere Abfrage hat (walker.claim_nav_query, geteilt mit der Befreiung). Veraltete Einträge fallen raus.
func _serve_approach() -> void:
	while not _approach_q.is_empty():
		var f = _approach_q[0]
		if not _approach_valid(f):
			_approach_q.pop_front()
			if f.tac != null:
				f.tac.queued = false
			continue
		if _nav_tokens < 1.0 or not Walker.claim_nav_query():
			return
		_approach_q.pop_front()
		var t: Tac = f.tac
		t.queued = false
		var p = f.person
		var spot := t.approach_want
		var snap: bool = p.get("persuaded_by") == null and not Walker._on_walkway(spot)
		_nav_tokens -= 2.0 if snap else 1.0
		p.speed_factor = HORDE_SPEED if t.doc_key == HORDE_DOC else APPROACH_SPEED   # JAGD+LEBEN (2026-11-24), K3: im Lauf
		p.move_to(_npc._walk_point(p, spot))
		t.approach_goal = spot
		t.approach_age = 0.0
		nav_orders += 1
		return


func _approach_valid(f) -> bool:
	var t = f.tac
	var p = f.person
	if t == null or not is_instance_valid(p) or f.target == null or int(t.mode) != MODE_APPROACH:
		return false
	if _npc._fighters.get(p) != f:
		return false   # Eintrag neu angelegt (rearm)
	if bool(p.is_dead) or bool(p.is_down) or bool(p.displaced) or float(p.panic_time) > 0.0:
		return false
	if p.process_mode == Node.PROCESS_MODE_DISABLED or float(p.psycho_time) > 0.0 or p.in_vehicle != null:
		return false
	if bool(p.is_hopping()):
		return false   # mitten im Ausweich- oder Granatensprung: _approach bestellt danach neu
	var want: Vector3 = t.approach_want
	return want.is_finite()


# ==============================================================================
#  GRANATEN: AUSEINANDERLAUFEN
# ==============================================================================

## combat.grenade_thrown: Die Stelle bis zur Zündung sperren; wer im Umkreis (Radius + SCATTER_MARGIN) steht und sie SIEHT
## (ein Strahl je Figur, höchstens SCATTER_RAYS), rennt nach SCATTER_DELAY mit dem Anteil seiner Lehre davon. Eine
## geworfene Ladung meldet sich zweimal (Wurf und Aufsetzen) – wer schon reagiert, reagiert nicht noch einmal.
func _on_grenade_thrown(pos: Vector3, radius: float, fuse: float, _thrower) -> void:
	if _npc == null:
		return
	var now := Time.get_ticks_msec()
	_mark_danger(pos, radius, now + int(clampf(fuse, 0.3, DANGER_MAX_S) * 1000.0) + DANGER_GRACE_MS)
	var reach := radius + SCATTER_MARGIN
	var fighters: Dictionary = _npc._fighters
	var space: PhysicsDirectSpaceState3D = null
	var looked := 0
	for person in fighters.keys():
		if looked >= SCATTER_RAYS:
			return
		if not is_instance_valid(person) or bool(person.is_dead) or bool(person.is_down) or bool(person.displaced):
			continue
		if person.process_mode == Node.PROCESS_MODE_DISABLED or float(person.panic_time) > 0.0:
			continue
		if float(person.psycho_time) > 0.0 or float(person.convert_time) > 0.0:
			continue
		var at: Vector3 = person.global_position
		if _flat(at, pos) > reach or absf(at.y - pos.y) > SCATTER_DY:
			continue
		if _exempt(person):
			continue
		var f = fighters[person]
		var t := _tac_of(f)
		if t.scatter_from.is_finite() and now < t.scatter_until and _flat(t.scatter_from, pos) < 2.0:
			continue
		if space == null:
			space = person.get_world_3d().direct_space_state
		looked += 1
		rays += 1
		_ray.from = at + Vector3.UP * EYE_Y
		_ray.to = pos + Vector3.UP * 0.3
		_ray.collision_mask = Config.LAYER_BUILDINGS
		if not space.intersect_ray(_ray).is_empty():
			continue   # nicht gesehen
		t.scatter_from = pos
		t.scatter_until = now + 3000
		if randf() >= t.scatter:
			continue
		_scatter_q.append([f, randf_range(SCATTER_DELAY.x, SCATTER_DELAY.y), pos, radius])


func _tac_of(f) -> Tac:
	var t: Tac = f.tac
	if t == null:
		t = Tac.new()
		_setup_doc(t, f.person)
		f.tac = t
	return t


## Fällige Granaten-Sprünge starten – sie teilen die DECISIONS_PER_FRAME Plätze (frame setzt sie vorher neu) und gehen
## den Entscheidungen der Kämpfer vor; wer leer ausgeht, springt im nächsten Bild.
func _update_scatter(delta: float) -> void:
	var started := 0
	var i := 0
	while i < _scatter_q.size():
		var entry: Array = _scatter_q[i]
		entry[1] = float(entry[1]) - delta
		if float(entry[1]) > 0.0 or started >= mini(SCATTER_PER_FRAME, _slots):
			i += 1
			continue
		_scatter_q.remove_at(i)
		started += 1
		_scatter_now(entry[0], entry[2], float(entry[3]))
	_slots -= started


## Weg von der Granate: geradeaus, sonst schräg (±SCATTER_TURN), bis knapp aus dem Wirkungsradius (SCATTER_LEN).
func _scatter_now(f, pos: Vector3, radius: float) -> void:
	var p = f.person
	if not is_instance_valid(p) or bool(p.is_dead) or bool(p.is_down) or float(p.panic_time) > 0.0:
		return
	if _npc._fighters.get(p) != f or _exempt(p):
		return
	var t := _tac_of(f)
	if t.kind != MOVE_NONE or t.cover_kind != COVER_NONE:
		_drop(f, t)
	_prepare_light(t, p)
	var away := Vector3(_me.x - pos.x, 0.0, _me.z - pos.z)
	var gap := away.length()
	if gap > 0.2:
		away /= gap
	else:
		away = Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU)
	# bis knapp aus dem Wirkungsradius – bei großem Radius (Atomgranate) auch weiter als SCATTER_LEN.y
	var run := clampf(radius + SCATTER_MARGIN - gap, SCATTER_LEN.x, maxf(SCATTER_LEN.y, radius + SCATTER_MARGIN))
	_scatter_src = pos
	for turn: float in SCATTER_TURN:
		var spot := _on_ground(_me + away.rotated(Vector3.UP, turn) * run)
		if not _spot_ok(t, spot, MOVE_SCATTER, BAND_NONE) or not _path_clear(t, spot):
			continue
		if _start(f, t, p, MOVE_SCATTER, spot):
			scatters += 1
			if f.target == null and not _free_hops.has(f):
				_free_hops.append(f)
		break
	_scatter_src = Vector3.INF


## Kämpfer ohne Gefecht, die vor einer Granate weggesprungen sind: danach entparken, ihr Alltag (Umherlaufen, Gefolge)
## geht weiter. Im Gefecht übernimmt tick.
func _update_free_hops() -> void:
	var i := 0
	while i < _free_hops.size():
		var f = _free_hops[i]
		var p = f.person
		if not is_instance_valid(p) or f.target != null:
			_free_hops.remove_at(i)
			continue
		if bool(p.is_hopping()):
			i += 1
			continue
		var resume: bool = bool(p.parked) and not bool(p.in_combat)
		if resume and not Walker.claim_nav_query():
			i += 1   # das Entparken sucht den alten Weg neu: nur in einem Physikbild ohne andere Abfrage
			continue
		_free_hops.remove_at(i)
		var t = f.tac
		if t != null:
			t.kind = MOVE_NONE
			t.move_goal = Vector3.INF
		if resume:
			p.unpark()


## Stelle sperren (abgelaufene Sperren fallen dabei raus – auch ohne Gefecht wächst die Liste so nicht).
func _mark_danger(pos: Vector3, radius: float, until: int) -> void:
	var now := Time.get_ticks_msec()
	var i := 0
	while i < _danger.size():
		var zone: Array = _danger[i]
		if now > int(zone[2]):
			_danger.remove_at(i)
			continue
		var at: Vector3 = zone[0]
		if at.distance_to(pos) < 1.5:
			zone[0] = pos
			zone[1] = maxf(float(zone[1]), radius)
			zone[2] = maxi(int(zone[2]), until)
			return
		i += 1
	_danger.append([pos, radius, until])


## Liegt spot in einer gesperrten Stelle? skip: die Sperre um diesen Ort nicht mitzählen (Granatensprung).
func _in_danger(spot: Vector3, skip := Vector3.INF) -> bool:
	if _danger.is_empty():
		return false
	var now := Time.get_ticks_msec()
	var i := 0
	while i < _danger.size():
		var zone: Array = _danger[i]
		if now > int(zone[2]):
			_danger.remove_at(i)
			continue
		var at: Vector3 = zone[0]
		if skip.is_finite() and _flat(at, skip) < 1.5:
			i += 1
			continue
		if _flat(spot, at) < float(zone[1]) + DANGER_PAD:
			return true
		i += 1
	return false


# ==============================================================================
#  MORAL DER PUNKS
# ==============================================================================

## combat.person_killed: gefallene Punks merken (Ort, Zeit) – Gefolgsleute zählen nicht (ihre Lehre ist "follower").
func _on_person_killed(_shooter, victim) -> void:
	if victim == null or not is_instance_valid(victim) or not (victim is Node3D):
		return
	if victim.get("role") != Config.ROLE_PUNK:
		return
	# Ein ungesehener MD-9-Stich (combat.dissolve_now, Meta unseen_kill): Niemand hat es gesehen – die Bande merkt
	# nichts und bricht darüber auch nicht aus (Sichtkegel, Nutzer 2026-10-11).
	if victim.has_meta("unseen_kill"):
		return
	if victim.has_meta("ons_wave"):
		return   # JAGD+LEBEN (2026-11-24), K1: gefallene Wellenfiguren (Lehre horde) zählen nicht für die Punk-Moral
	var vf = _npc._fighters.get(victim) if _npc != null else null
	if vf != null and vf.tac != null and String(vf.tac.doc_key) != "unguided":
		return
	if _deaths.size() >= DEATHS_MAX:
		_deaths.pop_front()
	var at: Vector3 = victim.global_position
	_deaths.append([at, Time.get_ticks_msec()])


## Bricht er aus? MORALE_LOSSES gefallene Punks in MORALE_RANGE binnen MORALE_WINDOW_MS – oder er selbst schwer verletzt
## (mit MORALE_HURT_CHANCE). Dann die erzwungene Panik (pedestrian.panic: geradeaus weg, ohne Navigation) für
## MORALE_PANIC Sekunden; danach kämpft er weiter, solange er gereizt ist. Höchstens alle MORALE_COOLDOWN.
func _morale_break(f, t: Tac, now: int) -> bool:
	if now < t.morale_cd:
		return false
	var p = f.person
	var me: Vector3 = p.global_position
	var losses := 0
	var i := 0
	while i < _deaths.size():
		var entry: Array = _deaths[i]
		if now - int(entry[1]) > MORALE_WINDOW_MS:
			_deaths.remove_at(i)
			continue
		var at: Vector3 = entry[0]
		if _flat(at, me) <= MORALE_RANGE:
			losses += 1
		i += 1
	var hurt := float(p.health_fraction()) < MORALE_HURT
	if losses < MORALE_LOSSES and not hurt:
		return false
	t.morale_cd = now + int(randf_range(MORALE_COOLDOWN.x, MORALE_COOLDOWN.y) * 1000.0)
	if losses < MORALE_LOSSES and randf() >= MORALE_HURT_CHANCE:
		return false
	_drop(f, t)
	t.approach_goal = Vector3.INF
	_npc._cease_fire(f)
	f.pause = maxf(float(f.pause), 1.0)
	p.panic(t.goal, MORALE_PANIC, true)
	breaks += 1
	return true


# ==============================================================================
#  GEOMETRIE
# ==============================================================================

func _on_ground(v: Vector3) -> Vector3:
	if Terrain.active:
		return Vector3(v.x, _me.y + Terrain.ground_at(v.x, v.z) - _me_ground, v.z)
	return Vector3(v.x, _me.y, v.z)


## Steht point in der Schusslinie from -> aim (waagerecht LINE_WIDTH, Höhe der Bahn dort passt)? Wie combat._along_line,
## als Ja/Nein und ohne Aufruf über die Knotengrenze.
static func _on_line(from: Vector3, aim: Vector3, point: Vector3) -> bool:
	var dir := Vector3(aim.x - from.x, 0.0, aim.z - from.z)
	var length := dir.length()
	if length < 0.8:
		return false
	dir /= length
	var rel := Vector3(point.x - from.x, 0.0, point.z - from.z)
	var along := rel.dot(dir)
	if along <= 0.15 or along >= length - 0.4:
		return false
	if (rel - dir * along).length() >= LINE_WIDTH:
		return false
	var line_y := from.y + (aim.y - from.y) * (along / length)
	return line_y >= point.y - 0.3 and line_y <= point.y + 2.0


## Kreuzt die Strecke a-b den stehenden Zylinder (Mitte c waagerecht, Radius r, von foot bis top)?
static func _seg_cyl(a: Vector3, b: Vector3, c: Vector3, r: float, foot: float, top: float) -> bool:
	var ab := Vector2(b.x - a.x, b.z - a.z)
	var ac := Vector2(c.x - a.x, c.z - a.z)
	var len2 := ab.length_squared()
	var s := 0.0
	if len2 > 0.0001:
		s = clampf(ac.dot(ab) / len2, 0.0, 1.0)
	var closest := Vector2(a.x, a.z) + ab * s
	if closest.distance_to(Vector2(c.x, c.z)) > r:
		return false
	var y := lerpf(a.y, b.y, s)
	return y >= foot and y <= top


## Mitte der Leine eines Gefolgsmanns (wie npc_combat._leash_center): sein Agent, im Wagen er selbst; INF für alle anderen.
static func _leash_of(p) -> Vector3:
	var leader = p.get("persuaded_by")
	if leader == null or not is_instance_valid(leader) or bool(leader.is_dead):
		return Vector3.INF
	if leader.get("in_vehicle") != null:
		var here: Vector3 = p.global_position
		return here
	if leader.has_method("presence_point"):
		var at: Vector3 = leader.presence_point()
		return at
	var pos: Vector3 = leader.global_position
	return pos
