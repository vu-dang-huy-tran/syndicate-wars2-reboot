extends RefCounted
## mode_plans.gd – METHODEN DER MODI ALS DATEN. VS PC 1.0 (E3) (2026-11-23), Vertrag scratchpad e3/VERTRAG.md 7.3, KONZEPT mp_ki
## 4.1/4.2 (Startwerte). Rein statisch: kein Knoten, kein class_name, keine Zufallszahl, kein Zugriff auf Figuren. Geladen NUR per
## load() (Vertrag 1.3) vom Kommandanten (skirmish_commander.gd) und vorgewärmt von bot_director.warm().
##
## Ein Eintrag je Methode {id, mode, min_level, base, max_s, roles}: min_level = kleinste Stufe (0 EASY … 3 IMPOSSIBLE, 99 = noch nicht
## gebaut), base = Nutzwert-Startwert, max_s = längste Laufzeit, roles = Rollenwörter, die der Kommandant an die Truppführer vergibt.
## Die LOGIK (Vorbedingung, Nutzwert, fertig, gescheitert) steht im Kommandanten unter _pre_<id>, _score_<id>, _done_<id>, _fail_<id>
## (Vertrag 7.3) – hier nur Zahlen und Wörter, damit jede Stellschraube ohne Planerwissen nachstellbar bleibt.
##
## Rollenwörter (ROLE-Einträge der Teamtafel, Feld "role"; der Truppführer liest sie über board.role_of):
##   MID / FLANK / LURK  Eröffnungen (OCOKA, Vertrag 7.2): Hauptweg zur Mitte bis zur Front · Flankenweg · Abfangort an der eigenen Front
##   REGROUP             zum Sammelpunkt (REGROUP-Punkt des Kartenlesers, sonst sicherster Ort ≤ 60 m)
##   SCOUT               kleinster Platz zum nächsten Front-Ort in Sprüngen, die übrigen HOLD dahinter
##   HOLD                Ort mit bestem Stellungswert halten (draußen oder GF, nie Dach/Aufzugs-Etage)
##   HUNTER              Achse kleinster Einsehbarkeit zur frischen Information (Sichtung, Ping, Gehörtes)
##   RETREAT             zum FALLBACK-Punkt der nächsten Front, sonst Richtung eigene Basis aus der Sicht der Bedrohung
##   THIRD               (nur FFA, HARD+) Drittpartei: an einem THIRD-Ort nahe dem gehörten/gemeldeten Gefecht zweier anderer Seiten
##                       warten (≤ third_wait_s), dann die Seite mit der kleineren Vorhersage angreifen – E4a (2026-11-23), Vertrag E4 3.5
## E4a (2026-11-23): Feld "ffa": true = Methode nur in Partien mit ≥ 3 Seiten (Regel nach SEITENZAHL, für jede CPU gleich).
## Gefechtsdrills (Deckung, Fokus, Salve, Medikit) entscheidet der Truppführer selbst – sie sind keine Methode.

const MODE_ELIMINATION := "elimination"

const LEVELS := ["easy", "medium", "hard", "impossible"]
const LEVEL_INDEX := {"easy": 0, "medium": 1, "hard": 2, "impossible": 3}

## KONZEPT 4.2 / Vertrag 7.3 (Startwerte). AMBUSH steht mit min_level 99 (E4, braucht den Kartenleser S10).
const METHODS := [
	{"id": "OPENING", "mode": MODE_ELIMINATION, "min_level": 0, "base": 1.0, "max_s": 40.0, "roles": ["MID", "FLANK", "LURK"]},
	{"id": "REGROUP", "mode": MODE_ELIMINATION, "min_level": 0, "base": 0.9, "max_s": 20.0, "roles": ["REGROUP"]},
	{"id": "SCOUT", "mode": MODE_ELIMINATION, "min_level": 0, "base": 0.5, "max_s": 30.0, "roles": ["SCOUT", "HOLD"]},
	{"id": "HOLD", "mode": MODE_ELIMINATION, "min_level": 0, "base": 0.4, "max_s": 60.0, "roles": ["HOLD"]},
	{"id": "HUNT", "mode": MODE_ELIMINATION, "min_level": 0, "base": 0.6, "max_s": 30.0, "roles": ["HUNTER"]},
	{"id": "PINCER", "mode": MODE_ELIMINATION, "min_level": 2, "base": 0.8, "max_s": 30.0, "roles": ["HOLD", "FLANK"]},
	{"id": "RETREAT", "mode": MODE_ELIMINATION, "min_level": 0, "base": 1.0, "max_s": 20.0, "roles": ["RETREAT"]},
	{"id": "AMBUSH", "mode": MODE_ELIMINATION, "min_level": 99, "base": 0.7, "max_s": 20.0, "roles": ["HOLD"]},
	# E4a (2026-11-23), Vertrag E4 3.5: Drittpartei ab HARD, nur FFA (die Lärmregel EASY/MEDIUM ist HUNT mit Grund SHOTS HEARD)
	{"id": "THIRD", "mode": MODE_ELIMINATION, "min_level": 2, "base": 0.75, "max_s": 30.0, "roles": ["THIRD"], "ffa": true},
]

## Methoden ohne Kartengraph (Rückfall 0, Vertrag 8.5): nur Sammeln, Jagen, Halten, Rückzug
const FALLBACK_METHODS := ["REGROUP", "HUNT", "HOLD", "RETREAT"]

## Eröffnung je Stufe (Vertrag 7.3 Zeile OPENING): Anteile MID/FLANK/LURK; IMPOSSIBLE wählt die beste nach OCOKA + Gegenzug (leer)
const OPENING_MIX := {
	"easy": {"MID": 1.0},
	"medium": {"MID": 0.6, "FLANK": 0.4},
	"hard": {"MID": 0.4, "FLANK": 0.35, "LURK": 0.25},
	"impossible": {},
}

## Grenzen der Methoden (Vertrag 7.3, KONZEPT 4.2; Startwerte)
const OPENING_UNTIL_S := 40.0        # Eröffnung höchstens bis zum ersten Kontakt oder so lange nach GO
const REGROUP_SPLIT_M := 25.0        # = BOT_FIXED.regroup_m (Spiegel nur als Rückfall, wenn mp_tuning fehlt)
const REGROUP_DONE_M := 15.0         # alle so nah beisammen → gesammelt
const REGROUP_REACH_M := 60.0        # Sammelpunkt höchstens so weit von der Gruppenmitte
const REGROUP_LP_SHARE := 0.5        # LP-Summe darunter → sammeln
const HOLD_REST_S := 90.0            # HOLD mit Vorsprung höchstens so lange vor Schluss
const FRESH_S := 10.0                # Information gilt so lange als frisch (Sichtung, Ping, Gehörtes)
const PINCER_FORECAST := 1.2         # Vorhersage mindestens
const PINCER_SYNC_S := 3.0           # Flanke mit Ankunft ± so viel
const PINCER_MISS_S := 6.0           # Ankunft verfehlt um mehr → gescheitert
const RETREAT_FORECAST := 0.7        # Vorhersage darunter → Rückzug
const RETREAT_LP := 0.35             # … oder ≥ 2 eigene Agenten mit höchstens diesem LP-Anteil
const RETREAT_SAFE_S := 6.0          # so lange ohne sichtbaren Feind = sicher
const SCOUT_BEHIND_M := 45.0         # die übrigen halten höchstens so weit hinter dem Späher
const COUNTER_BONUS := 0.1           # IMPOSSIBLE: Gegenzug (Methode schneidet die vorhergesagte Feindbewegung)
const TIME_PRESS_BONUS := 0.2        # Zeit im Rücken (MEDIUM+): hinten HUNT so viel höher
# PAKET BTS (2026-11-24), Vertrag 2.6: Nutzwert der stillen Jagd (QUIET-HUNT nach BOT_FIXED.quiet_hunt_s ohne Sichtung) – schlägt
# OPENING/RETREAT 1,0 und REGROUP 0,9
const QUIET_SCORE := 1.1
# JAGD+LEBEN (2026-11-24), F1 (SANCTUM 1v1 HARD gegen HARD: erster Kontakt 104,6 s, Ziel 25–60 s): Tempo im 1v1 und auf großen Karten.
# 1v1 = zwei Seiten mit je einem Spieler (öffentlich); dort keine LURK-Eröffnung und keine Verlegung über HOLD nach eigenem Ping
const DUEL_PING_FRESH_S := 30.0      # 1v1: fremder UPLINK PING gilt so lange als frisch (= Ping-Takt ELIMINATION)
const DUEL_PING_BONUS := 0.5         # 1v1: Jagd auf den frischen Ping schlägt Eröffnung (1,0 + Trägheit) und Halten
const DUEL_COURAGE := 0.9            # 1v1: Mut für die Ping-Jagd höchstens so hoch (ausgeglichene Vorhersage ≈ 1,0)
const BIG_MAP_M := 180.0             # große Karte: eigener und nächster fremder Startplatz mindestens so weit auseinander …
const QUIET_BIG_S := 25.0            # … dort beginnt die stille Jagd schon nach so langer Stille (sonst BOT_FIXED.quiet_hunt_s)
# JAGD+LEBEN (2026-11-24), K3 (STAR PLAZA FFA4: 7 von 9 Agententoden durch Polizei/Stadt): Polizei meiden – nur selbst gesehene
# Polizei (bot_sense.police_known) und die eigene Fahndungsanzeige (bot_sense.city)
const COP_W_WANTED := 1.0            # Polizei-Schicht des Einflusses: GESUCHT (Polizei schießt auf Sicht) – wie ein sichtbarer Uzi-Feind
const COP_W_CALM := 0.35             # … sonst (ein Gefecht dort machte GESUCHT)
const COP_KEEP_S := 20.0             # … verblasst über so viele Sekunden (bot_sense.POLICE_KEEP_MS hält ebenso lange)
const U_COP := 0.25                  # FFA-Zielwahl: Abzug je erinnertem Polizisten ≤ 25 m um die Zielseite (höchstens 2, MEDIUM+)

## Pings (Vertrag 7.3, KONZEPT 4.2): HARD verlegt nach eigenem Ping binnen within_s um ≥ min_m; IMPOSSIBLE direkt nach jedem eigenen
## Ping/Sweep um ≥ min_m (damit die nächste Anzeige veraltet ist); EASY und MEDIUM bleiben stehen (EASY: lehrreicher Fehler)
## PAKET BTS (2026-11-24): verlegt wird nur nach eigenem UPLINK PING, nicht nach Sweeps (SD, LAST TWO, LAST AGENT – bot_sense.own_swept_ms);
## das Verlegefenster verlängert der Kommandant um plan_hold_s
const PING_MOVE := {
	"hard": {"within_s": 5.0, "min_m": 40.0},
	"impossible": {"within_s": 0.0, "min_m": 20.0},
}

## Haltung je Rolle (Z. 25 stance_by_role, nur IMPOSSIBLE; alle Werte < 0,6 – die Hand klemmt ohnehin auf 0,5)
const STANCE_BY_ROLE := {"MID": -0.6, "FLANK": 0.4, "LURK": -0.8, "REGROUP": -0.8, "SCOUT": -0.5, "HOLD": -0.8,
		"HUNTER": 0.4, "RETREAT": -0.8, "THIRD": -0.8}
## Rollen, die vorrücken (stance_push); alle übrigen halten (stance_hold)
const PUSH_ROLES := ["FLANK", "HUNTER"]


## E4a (2026-11-23), Vertrag E4 3.5: Zielwahl je Seite (FFA) – Takt und Gewichte stehen in BOT_FIXED (target_hz, u_*), hier nur
## die Rollenwörter, unter denen ein Angriff auf die Zielseite läuft (die Drills fokussieren dann nur diese Seite)
const ATTACK_METHODS := ["HUNT", "PINCER"]
const THIRD_ARRIVE_S := 10.0         # THIRD-Ort: Ankunft höchstens so lange nach dem Treffen der beiden anderen (Leser 5.1)


## Ist die Methode in dieser Partie erlaubt? (FFA-Methoden nur mit ≥ 3 Seiten bei GO)
static func allowed(method: Dictionary, ffa: bool) -> bool:
	return ffa or not bool(method.get("ffa", false))


## Methoden eines Modus (Kopien der Einträge, Reihenfolge wie METHODS)
static func for_mode(mode) -> Array:
	var out: Array = []
	var m := str(mode)
	for e in METHODS:
		if str((e as Dictionary).get("mode", "")) == m:
			out.append((e as Dictionary).duplicate(true))
	return out


## Eintrag einer Methode oder {}
static func method_of(id: String) -> Dictionary:
	for e in METHODS:
		if str((e as Dictionary).get("id", "")) == id:
			return (e as Dictionary).duplicate(true)
	return {}


## Stufe als Zahl 0..3 (unbekannt → 1 = MEDIUM, wie MpTuning.bot_level)
static func level_index(level) -> int:
	return int(LEVEL_INDEX.get(str(level).to_lower(), 1))


## Haltungswert einer Rolle nach Zeile 25 der Stufe (row: MpTuning.bot_level); nie ≥ 0,6
static func stance_for(role: String, row: Dictionary) -> float:
	var v := float(row.get("stance_push", 0.3)) if PUSH_ROLES.has(role) else float(row.get("stance_hold", -0.7))
	if bool(row.get("stance_by_role", false)) and STANCE_BY_ROLE.has(role):
		v = float(STANCE_BY_ROLE[role])
	return minf(v, 0.5)
