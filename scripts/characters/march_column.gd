extends RefCounted
## march_column.gd – MARSCHKOLONNE für jede Gruppe, die gemeinsam irgendwohin läuft (Nutzerwünsche 2026-09-30:
## „Agenten sollen möglichst zusammen laufen, sich am besten nicht trennen“ und „checke, dass jeder Squad zusammen
## läuft“). Zuerst für den Trupp des Spielers gebaut (squad.gd), dann herausgelöst, damit Fraktionstrupps, Polizei
## und andere Gruppen dieselbe Logik benutzen.
##
## Warum: Bekommt jede Figur ihr eigenes Ziel (einen Rasterplatz am Ziel) und damit ihre eigene Wegsuche, nimmt jede
## den Weg, der für IHREN Platz am kürzesten ist – um einen Block herum die eine links, die andere rechts, auf der
## freien Karte eine quer über den leeren Boden. Hier führt EINE Figur (der Führende läuft direkt auf seinen Platz),
## und die anderen laufen in SEINER Spur, als KEIL hinter ihm: Reihe 1 (zwei Figuren) GAP hinter ihm und je LATERAL
## links/rechts versetzt, Reihe 2 (die dritte) GAP weiter hinten in der Mitte. Liegt eine weiter als SLACK hinter ihrem
## Platz, bremst der Führende und wartet ab WAIT ganz. Ist der Führende da, gehen alle auf ihre Plätze.
##
## GLATT STATT ABGEHACKT (Nutzer 2026-10-01: „die Gruppe geht zwar zusammen, aber der Erste geht immer vor und die
## anderen gehen abgehackt hinterher“). Gemessen an der ersten Fassung (dead_end.json, 145 m, Echtzeit, je Bild): Der
## Führende lief mit 5,99 ± 0,20 m/s, die Folgenden mit ± 2,0–2,3 m/s – in 11–13 % der Bilder sprang das Tempo um mehr
## als 2 m/s, bis zu 11 % der Zeit standen sie, und der Letzte lag im Mittel 5,5 m hinter dem Ersten. Ursachen:
##   1. Das Ziel lag AUF dem Spurpunkt des Platzes, den der Folgende fast erreicht hatte: Er kam innerhalb von
##      nav_agent.target_desired_distance (0,4 m) an, "Weg zu Ende", Wunschtempo 0 – bis 0,2 s später das nächste
##      wandernde Ziel kam. Jetzt liegt das Ziel LOOKAHEAD VOR dem Platz auf der Spur. Reicht die Spur dafür nicht
##      (Reihe 1 und 2 liegen weniger als LOOKAHEAD hinter dem Führenden), verlängert es sich über den Führenden
##      hinaus in seine Laufrichtung, höchstens so weit, wie er in AHEAD_TIME Sekunden kommt (steht er, zeigt es auf
##      ihn). Die erste Fassung hörte am Führenden auf: Das Ziel war seine Stelle zur Zeit des Befehls, 0,2 s später
##      1,2 m hinter ihm – der Folgende holte es mit 7 m/s sofort ein und stand wieder (gemessen: dist_target 0,3 m,
##      "Weg zu Ende", Tempo 0,7 m/s, 72 Mal in 20 s bei den beiden Seitenfiguren).
##   2. Das Tempo schaltete zwischen zwei Stufen (1,0 / CATCH_UP 1,25) und stand die meiste Zeit auf 1,25 (7,5 m/s).
##      Jetzt regelt jedes Bild stufenlos: Faktor = 1 + GAIN · Rückstand entlang der Spur (geklemmt auf F_MIN..F_MAX)
##      und zieht nur mit FACTOR_RATE nach – wer vor seinem Platz liegt, bremst, wer dahinter liegt, schließt auf.
##   3. Eine einzige Reihe: 4 Figuren = 4 m Kolonne. Der Keil ist nur noch 2 GAP lang.
##   4. Alle Folgenden bekamen im selben Bild ein neues Ziel (und damit denselben Wegsuche-Takt). Jetzt je Folgendem
##      alle TICK Sekunden, gegeneinander um TICK / n versetzt.
##
## Tempo nur über speed_factor, und zwar RELATIV zu dem Wert, den die Gruppe beim Start gesetzt hat (Fraktionstrupps
## laufen mit RUN_SPEED/SEARCH_SPEED) – release() stellt genau diesen Wert wieder her.
## STARK VERLETZTE (Nutzer 2026-10-01: „wenn figuren stark verletzt sind können die nur noch gehen“): Sobald ein Mitglied nicht
## mehr rennen kann (walker.can_run), läuft die GANZE Kolonne höchstens im Tempo des Verletzten (_sync_pace, walker.pace_cap).
## Ohne das lief er weg von den anderen und das Warten des Führenden ging schief: Der Wartende hat bei RVO den niedrigsten
## Vorrang, die nachdrängenden Gesunden schoben ihn mit 4,9 m/s weiter (gemessen: speed_factor 0, trotzdem 4,9 m/s,
## Spreizung bis 80 m, kein Eintreffen in 140 s); mit verletztem Führenden schoben die Folgenden ihn über die Grenze.
## LEICHE SCHLEIFEN (Nutzer 2026-10-12: „Ich kann Leichen … ziehen und aus dem Sichtfeld von Zeugen schaffen“): Genauso
## bestimmt das Schleiftempo (walker.haul_cap, 1,4 m/s) die ganze Kolonne – _sync_pace nimmt das strengste walker.max_pace
## aller Mitglieder. Der Schleifende führt NIE und läuft ganz hinten (start): Die Leiche hängt ~1 m hinter ihm am Seil,
## Reihe 1 läuft nur GAP hinter dem Führenden – sie trampelte sonst mitten über die Leiche.
## FREMDE BEFEHLE: Die Kolonne merkt sich das Laufziel, das sie jeder Figur gegeben hat. Weicht das aktuelle Ziel
## davon ab (Kampf, Aufzug, Einsteigen, Aufheben, Einzelbefehl), gehört die Figur nicht mehr dazu und läuft frei.
## Fällt der Führende aus, ist die Kolonne vorbei (BROKEN): der Besitzer schickt die anderen dann selbst weiter.
## Nur auf der Stadtkarte – eine Figur auf der Etagenkarte (Innenraum eines Hochhauses) nimmt nicht teil.
##
## VORÜBERGEHEND AUSGEFALLEN IST NICHT ENTLASSEN (2026-11-16, Nutzer: „untersuche die wegfindung an zebrastreifen. mindetsens
## einer der agents bleibt dran hängen“ und „die wegfindung schlägt bei langen wegen fehl“; Regel vom 2026-09-30: „nicht
## trennen“). Gemessen im Lauf n2 (28 Wege, Free Roam, nach der Zebrastreifen-Behebung): Dreimal fiel ein Folgender aus der
## Kolonne und stand 14–21 s allein, während der Trupp weiterlief. Jedes Mal streifte er eine Hausfront – sein seitlich
## versetztes Spurziel lag im Türdurchgang. building_interiors._ground_map nimmt eine Figur im Erdgeschoss an die Hand:
## Laufziel für 0,1–0,5 s auf den Punkt vor der Tür und dann zurück auf das alte, oder (Ziel im Durchgang) Umstieg auf die
## Etagenkarte. Beides wertete _check als fremden Befehl, entließ ihn OHNE neues Ziel und nahm ihn nie wieder auf: Er lief
## sein letztes Vorhalteziel an und stand. Jetzt drei Zustände je Folgendem (_member_state): M_FOLLOWS, M_AWAY (liegt,
## Irrlauf, Haustür-Umweg: bleibt Mitglied, wird nicht geführt, bremst niemanden und schließt wieder auf; nach AWAY_MAX
## oder weiter als JOIN hinter dem Führenden geht er allein auf seinen Platz am Ziel) und M_GONE (tot, im/zum Wagen, im
## Gefecht, fremdes Laufziel = Befehl – der gewinnt wie bisher, niemand holt ihn zurück).
## DER FÜHRENDE WIRD NICHT WEGGESCHOBEN (derselbe Lauf, Weg 11: 60 m geradeaus, 52 s statt 10): 4 m vor dem Ziel wich er
## einem stehenden Wagen aus und musste zurück – gegen seine drei Folgenden, deren Ziele ÜBER ihn hinaus in SEINE
## Laufrichtung liegen (Punkt 1 oben). Gegen drei Gleichrangige gab ihm das Ausweichsystem 4,9 m/s in IHRE Richtung, die Spur
## folgte ihm, die Ziele wanderten mit: Der Trupp lief 20 s lang 100 m schnurgerade vom Ziel weg, bis eine Hauswand ihn
## aufhielt. In allen vier Läufen davor ebenso (9–34 s je Lauf, mit und ohne Verkehr, vor und nach der Zebra-Behebung).
## Läuft der Führende PUSH_TIME lang gegen seinen eigenen Wunsch, stehen die Folgenden PUSH_HOLD Sekunden: Wunschtempo 0
## gibt ihnen den niedrigen Ausweich-Vorrang der Stehenden (walker: „wer läuft, hat Vorrang vor dem, der steht“).
##
## Kosten: je Figur und Takt (TICK) eine Abstandsrechnung, ein Spurpunkt (binäre Suche) und ein move_to; die Bahn
## wächst um einen Punkt je TRAIL_STEP Meter des Führenden.

const Config = preload("res://scripts/config.gd")

const MIN_DISTANCE := 12.0    # kürzere Wege lohnen keine Kolonne (Aufstellen, kurzes Umstellen)
const JOIN := 20.0            # wer weiter vom Führenden steht, läuft allein
const GAP := 1.25             # Reihenabstand im Keil (Ausweich-Radius 0,5 je Figur: Mitten nie unter 1,0 m)
const LATERAL := 0.65         # Reihe 1: je so weit links/rechts der Spur (wie das 2x2-Raster: 2 · 0,62 m Breite)
const LOOKAHEAD := 2.6        # das Ziel liegt so weit VOR dem Platz auf der Spur – nie erreichbar, nie "Weg zu Ende"
const AHEAD_TIME := 0.5       # ... und darf über den Führenden hinausreichen, so weit er in dieser Zeit läuft
const AHEAD_MAX := 2.5
const TRAIL_STEP := 0.4
const TICK := 0.2             # so oft bekommt EIN Folgender ein neues Ziel (unter walker.JAM_KEEP je Schritt)
const CHECK := 0.2            # so oft werden Mitgliedschaft, Verklemmung und Ankunft geprüft
const SLACK := 1.8            # ab so viel Rückstand (m entlang der Spur) bremst der Führende ...
const WAIT := 4.5             # ... und steht bei so viel ganz
const GAIN := 0.45            # Tempofaktor je Meter Rückstand
const F_MIN := 0.5
const F_MAX := 1.3
const FACTOR_RATE := 1.5      # Tempofaktor zieht höchstens so schnell nach (je Sekunde) – kein Umschalten
const STALL_LAG := 2.5        # Verklemmungsprüfung ab so viel Abstand zum Platz (siehe STALL_DROP)
const ARRIVE := 1.2           # so nah an seinem Platz gilt der Führende als angekommen
## KEINE VERKLEMMUNG: Wer über SLACK zurückliegt und sich STALL_DROP Sekunden lang nicht wenigstens STALL_GAIN von
## der Stelle bewegt, wird aus der Kolonne entlassen und läuft allein auf seinen Platz. Gemessen 2026-09-30
## (Fraktionstrupp Polizei, Rückweg): Ein Mitglied stand 6 m hinter seinem Spurpunkt fest, der Führende wartete
## deshalb über 100 s auf ihn, und keiner kam je zurück. Lieber einer getrennt als alle stehend. Gezählt wird
## BEWEGUNG, nicht Aufholen: Nachzügler auf der anderen Straßenseite laufen erst zum Zebrastreifen (vom Spurpunkt
## weg) – mit „aufholen“ als Maß wurden sie nach 5 s entlassen, und die Verstärkung lief 17 m gespreizt.
const STALL_DROP := 5.0
const STALL_GAIN := 0.5
const MIN_BASE_SPEED := 0.05  # wer beim Start absichtlich steht (speed_factor ~0), läuft nicht in der Kolonne mit
## 2026-11-16 (siehe Kopf, VORÜBERGEHEND AUSGEFALLEN und DER FÜHRENDE WIRD NICHT WEGGESCHOBEN)
const AWAY_MAX := 6.0         # so lange darf ein Folgender vorübergehend ausfallen, danach geht er allein auf seinen Platz
const PUSH_TIME := 0.25       # so lange läuft der Führende gegen seinen Wunsch, bevor die Folgenden Platz machen ...
const PUSH_HOLD := 0.6        # ... und so lange stehen sie nach dem letzten solchen Bild
const PUSH_COS := -0.3        # „gegen seinen Wunsch“: gelaufene gegen gewollte Richtung, Kosinus darunter (über ~107°)

enum { RUNNING, DONE, BROKEN }
enum { M_FOLLOWS, M_AWAY, M_GONE }   # Zustand eines Folgenden (_member_state)

var leader                    # walker.gd (Agent oder Pedestrian)
var members: Array = []       # Folgende, in Reihenfolge hinter dem Führenden
var slots := {}               # Figur -> Platz am Ziel
var final := false            # Führender angekommen: alle auf ihre Plätze
var issued := {}              # Figur -> zuletzt von der Kolonne gegebenes Laufziel
var base_speed := {}          # Figur -> speed_factor beim Start
var trail := PackedVector3Array()
var lens := PackedFloat32Array()
var tick := CHECK             # erst prüfen, wenn der Führende losgelaufen ist
var stall := {}               # Figur -> [Bezugspunkt, Sekunden ohne Bewegung]
var factor := {}              # Figur -> geglätteter Tempofaktor (Folgende: Regler, Führender: Warten)
var next_issue := {}          # Figur -> Zeit des nächsten Zielwechsels
var clock := 0.0
var away := {}                # Figur -> Sekunden, die sie vorübergehend ausgefallen ist (siehe AWAY_MAX)
var push_for := 0.0           # so lange läuft der Führende schon gegen seinen Wunsch (siehe PUSH_TIME)
var yield_left := 0.0         # so lange machen die Folgenden noch Platz (siehe PUSH_HOLD)


## Kolonne für eine Gruppe, deren Plätze am Ziel schon feststehen (slots: Figur -> Punkt). Führender ist die dem
## Ziel nächste Figur, mitgenommen wird nur, wer höchstens JOIN von ihr steht. Liefert null, wenn es sich nicht lohnt
## (Weg kürzer als MIN_DISTANCE, weniger als zwei Figuren, jemand in einem Innenraum) – dann schickt der Besitzer
## alle wie bisher direkt. Figuren, die nicht mitkommen (zu weit weg), schickt start() selbst direkt los.
static func start(group: Array, target: Vector3, slot_of: Dictionary):
	if group.size() < 2:
		return null
	var center := Vector3.ZERO
	for w in group:
		if not usable(w):
			return null
		center += w.global_position
	center /= float(group.size())
	if flat(center, target) < MIN_DISTANCE:
		return null
	# Führender: der dem Ziel Nächste, aber nie einer, der eine Leiche schleift (siehe Kopf) – es sei denn, alle schleifen
	var first = null
	for w in group:
		if _hauls(w):
			continue
		if first == null or flat(w.global_position, target) < flat(first.global_position, target):
			first = w
	if first == null:
		first = group[0]
		for w in group:
			if flat(w.global_position, target) < flat(first.global_position, target):
				first = w
	var chosen: Array = []
	for w in group:
		if w != first and flat(w.global_position, first.global_position) <= JOIN 				and float(w.speed_factor) >= MIN_BASE_SPEED:
			chosen.append(w)
	if chosen.is_empty():
		return null
	var lead_pos: Vector3 = first.global_position
	chosen.sort_custom(func(a, b) -> bool: return _column_order(a, b, lead_pos))
	var c = new()
	c.leader = first
	c.members = chosen
	c.slots = slot_of
	c.trail.append(lead_pos)
	c.lens.append(0.0)
	for w in [first] + chosen:
		c.base_speed[w] = float(w.speed_factor)
		c.factor[w] = 1.0
	c._issue(first, slot_of[first])
	for w in group:
		if w != first and not chosen.has(w):
			w.move_to(slot_of[w])
	for i in chosen.size():
		c._issue(chosen[i], lead_pos)
		c.next_issue[chosen[i]] = TICK * (1.0 + float(i) / float(chosen.size()))
	c._sync_pace()
	return c


## Einmal je Physikbild vom Besitzer. RUNNING, DONE (alle auf ihren Plätzen – release() ist schon gelaufen) oder
## BROKEN (Führender ausgefallen oder anderer Befehl – release() ist gelaufen, die Folgenden haben ihren Platz als Ziel).
func step(delta: float) -> int:
	if not _belongs(leader):
		_send_home()
		release()
		return BROKEN
	clock += delta
	var head: Vector3 = leader.global_position
	var last := trail[trail.size() - 1]
	var moved := flat(head, last)
	if moved >= TRAIL_STEP:
		trail.append(head)
		lens.append(lens[lens.size() - 1] + moved)
	var head_len := lens[lens.size() - 1] + flat(head, trail[trail.size() - 1])
	tick -= delta
	if tick <= 0.0:
		tick = CHECK
		var verdict := _check(head, head_len)
		if verdict != RUNNING:
			return verdict
	if not final:
		_control(delta, head_len)
	return RUNNING


## Alle CHECK Sekunden: Mitgliedschaft, Verklemmte entlassen, Ankunft des Führenden.
func _check(head: Vector3, head_len: float) -> int:
	for w in members.duplicate():
		var state := _member_state(w)
		if state == M_FOLLOWS:
			if away.has(w):
				_rejoin(w, head)
			continue
		if state == M_AWAY:
			# VORÜBERGEHEND AUSGEFALLEN (siehe Kopf): bleibt Mitglied und behält seinen Platz im Keil, wird aber nicht geführt
			if not away.has(w):
				w.speed_factor = float(base_speed.get(w, 1.0))
				w.pace_cap = INF
				stall.erase(w)
			away[w] = float(away.get(w, 0.0)) + CHECK
			if float(away[w]) <= AWAY_MAX:
				continue
		# M_GONE (wie bisher, ohne neues Ziel: sein Befehl gilt) – oder zu lange weg: dann allein auf seinen Platz (wie STALL_DROP)
		var home := state == M_AWAY
		members.erase(w)
		away.erase(w)
		issued.erase(w)
		factor.erase(w)
		next_issue.erase(w)
		if is_instance_valid(w):
			w.speed_factor = float(base_speed.get(w, 1.0))
			w.pace_cap = INF
			if home:
				w.move_to(slots[w])
	_sync_pace()
	if final:
		for w in members:
			if flat(w.global_position, slots[w]) > ARRIVE:
				return RUNNING
		release()
		return DONE
	# Festhängende entlassen (siehe STALL_DROP), bevor sie den Führenden bremsen
	for i in range(members.size() - 1, -1, -1):
		var w = members[i]
		if away.has(w):
			continue   # vorübergehend ausgefallen: für ihn zählt AWAY_MAX, nicht die Verklemmung
		var lag_now := flat(w.global_position, _spot(i, members.size(), head_len))
		if lag_now <= STALL_LAG:
			stall.erase(w)
			continue
		var here: Vector3 = w.global_position
		var st: Array = stall.get(w, [here, 0.0])
		if flat(here, st[0]) > STALL_GAIN:
			st = [here, 0.0]
		else:
			st[1] = float(st[1]) + CHECK
		stall[w] = st
		if float(st[1]) >= STALL_DROP:
			members.remove_at(i)
			issued.erase(w)
			stall.erase(w)
			factor.erase(w)
			next_issue.erase(w)
			w.speed_factor = float(base_speed.get(w, 1.0))
			w.pace_cap = INF
			base_speed.erase(w)
			w.move_to(slots[w])
	if flat(head, slots[leader]) <= ARRIVE or leader.nav_agent.is_navigation_finished():
		final = true
		leader.speed_factor = float(base_speed.get(leader, 1.0))
		for w in members:
			if away.has(w):
				continue   # bekommt seinen Platz, sobald er wieder da ist (_rejoin)
			w.speed_factor = float(base_speed.get(w, 1.0))
			_issue(w, slots[w])
	return RUNNING


## Jedes Bild: Tempo der Folgenden stufenlos nach dem Rückstand entlang der Spur, Warten des Führenden, und der
## versetzte Zielwechsel (siehe Kopf, Punkt 1 und 4).
func _control(delta: float, head_len: float) -> void:
	var worst := 0.0
	var n := members.size()
	var lead_v := Vector2(leader.velocity.x, leader.velocity.z).length()
	var ext_cap := minf(lead_v * AHEAD_TIME, AHEAD_MAX)
	var head_tan: Vector3 = _tangent(head_len)
	# GESCHOBEN? (siehe Kopf, DER FÜHRENDE WIRD NICHT WEGGESCHOBEN) nav_agent.velocity ist der Wunsch, den walker dem
	# Ausweichsystem gemeldet hat, leader.velocity das, was er wirklich läuft.
	var wish: Vector3 = leader.nav_agent.velocity
	var wish_v := Vector2(wish.x, wish.z).length()
	yield_left = maxf(yield_left - delta, 0.0)
	if wish_v > 1.0 and lead_v > 1.5 \
			and leader.velocity.x * wish.x + leader.velocity.z * wish.z < PUSH_COS * lead_v * wish_v:
		push_for += delta
		if push_for >= PUSH_TIME:
			yield_left = PUSH_HOLD
	else:
		push_for = 0.0
	for i in n:
		var w = members[i]
		if away.has(w):
			continue   # vorübergehend ausgefallen: nicht führen, nicht auf ihn warten (siehe AWAY_MAX)
		if yield_left > 0.0:
			# Platz machen: stehen, kein neues Ziel hinter dem Geschobenen her; danach zieht FACTOR_RATE das Tempo wieder an
			factor[w] = 0.0
			w.speed_factor = 0.0
			continue
		var at := head_len - float(_row(i)) * GAP
		var tan: Vector3 = _tangent(at)
		var spot: Vector3 = _on_trail(at, _lateral(i, n), tan)
		var behind: float = (spot - w.global_position).dot(tan)   # + = liegt hinter seinem Platz
		worst = maxf(worst, behind)
		var goal := clampf(1.0 + GAIN * behind, F_MIN, F_MAX)
		var cur := move_toward(float(factor.get(w, 1.0)), goal, FACTOR_RATE * delta)
		factor[w] = cur
		w.speed_factor = float(base_speed.get(w, 1.0)) * cur
		# _own_target: Hat seit dem letzten Takt jemand anderes sein Laufziel gesetzt (Befehl, Haustür-Umweg), wird es nicht
		# überschrieben – _check entscheidet binnen CHECK Sekunden, was es war (vorher gewann hier manchmal die Kolonne)
		if clock >= float(next_issue.get(w, 0.0)) and _own_target(w):
			next_issue[w] = clock + TICK
			# Ziel VOR dem Platz auf der Spur, über den Führenden hinaus verlängert (siehe Kopf, Punkt 1)
			var want := at + LOOKAHEAD
			var lat := _lateral(i, n)
			if want <= head_len:
				_issue(w, _on_trail(want, lat, _tangent(want)))
			else:
				var beyond := minf(want - head_len, ext_cap)
				_issue(w, _on_trail(head_len, lat, head_tan) + head_tan * beyond)
	var lead_goal := 1.0 - clampf((worst - SLACK) / (WAIT - SLACK), 0.0, 1.0)
	var lead_f := move_toward(float(factor.get(leader, 1.0)), lead_goal, FACTOR_RATE * delta)
	factor[leader] = lead_f
	leader.speed_factor = float(base_speed.get(leader, 1.0)) * lead_f


## Reihe der i-ten Folgenden im Keil: 0, 1 -> Reihe 1; 2, 3 -> Reihe 2 ...
static func _row(i: int) -> int:
	return i / 2 + 1


## Seitlicher Versatz der i-ten Folgenden (n = Zahl der Folgenden): zwei je Reihe links/rechts, eine allein in der
## Reihe: Reihe 1 rechts versetzt (zu zweit läuft einer schräg hinter dem anderen), weiter hinten in der Mitte.
static func _lateral(i: int, n: int) -> float:
	var first_in_row := (i / 2) * 2
	var in_row := mini(2, n - first_in_row)
	if in_row == 2:
		return -LATERAL if i % 2 == 0 else LATERAL
	return LATERAL if i < 2 else 0.0


## Platz der i-ten Folgenden jetzt (auf der Spur, seitlich versetzt)
func _spot(i: int, n: int, head_len: float) -> Vector3:
	var at := head_len - float(_row(i)) * GAP
	return _on_trail(at, _lateral(i, n), _tangent(at))


## Punkt auf der Spur bei Länge at, seitlich um lateral versetzt
func _on_trail(at: float, lateral: float, tan: Vector3) -> Vector3:
	return trail_point(at) + Vector3(tan.z, 0.0, -tan.x) * lateral


## Laufrichtung der Spur bei Länge at (waagerecht). Am Anfang, wo die Spur noch kein Stück hat: Blickrichtung des
## Führenden.
func _tangent(at: float) -> Vector3:
	var d := trail_point(at + 0.6) - trail_point(at - 0.6)
	d.y = 0.0
	if d.length_squared() < 0.0001:
		d = -leader.global_transform.basis.z
		d.y = 0.0
	return d.normalized()


## Läuft w noch in der Spur (und nicht schon auf seinen Platz)? Für den Besitzer: "arrived" solcher Figuren zählt
## noch nicht als Ankunft.
func trailing(w) -> bool:
	return not final and members.has(w)


## Tempo zurück auf den Startwert (auch beim Abbruch durch den Besitzer). Nur speed_factor und pace_cap gehören der
## Kolonne – walker.haul_cap gehört corpse_haul.gd und bleibt, wie es ist (sonst rennte der Schleifende danach los).
func release() -> void:
	for w in base_speed.keys():  # .keys(): freigegebene Schlüssel derselben Adresse machen 'for in dict' endlos
		if is_instance_valid(w):
			w.speed_factor = float(base_speed[w])
			w.pace_cap = INF
	base_speed.clear()


## Gruppentempo (siehe Kopf): Das strengste Höchsttempo der Mitglieder (walker.max_pace: stark verletzt, Leiche
## schleifen) gilt für alle, sonst keine Grenze (INF). Alle CHECK Sekunden und beim Start – ein paar Abfragen je Kolonne,
## nicht je Bild.
func _sync_pace() -> void:
	var cap: float = leader.max_pace()
	for w in members:
		if not away.has(w):
			cap = minf(cap, float(w.max_pace()))
	if base_speed.has(leader):
		leader.pace_cap = cap
	for w in members:
		if not away.has(w):
			w.pace_cap = cap


## Abbruch durch den Besitzer (neuer Befehl): Tempo zurück; send_home = wer noch in der Spur lief, geht direkt auf
## seinen Platz, statt mitten auf dem Weg stehen zu bleiben.
func cancel(send_home: bool) -> void:
	if send_home:
		_send_home()
	release()


func _send_home() -> void:
	if final:
		return
	for w in members:
		if _member_state(w) != M_GONE:   # auch wer gerade vorübergehend ausgefallen ist – nur ein Befehl hält ihn ab
			w.move_to(slots[w])


func _issue(w, point: Vector3) -> void:
	w.move_to(point)
	issued[w] = w.nav_agent.target_position


func _belongs(w) -> bool:
	if not usable(w):
		return false
	var given: Variant = issued.get(w)
	if given == null:
		return false
	var now: Vector3 = w.nav_agent.target_position
	return Vector2(now.x - (given as Vector3).x, now.z - (given as Vector3).z).length() < 0.05


## Zustand eines FOLGENDEN (2026-11-16, siehe Kopf: VORÜBERGEHEND AUSGEFALLEN). M_GONE = endgültig, wie bisher: tot, im oder
## zum Wagen, im Gefecht (npc_combat steuert) oder ein FREMDES Laufziel – ein Befehl, der gewinnt. M_AWAY = liegt/betäubt,
## Irrlauf oder der Haustür-Umweg des Hauses (_house_leg): Das Ziel der Kolonne gilt weiter, nur kann er ihm gerade nicht
## folgen. M_FOLLOWS auch auf der ETAGENKARTE, solange das Ziel der Kolonne steht: Dorthin gerät ein Folgender unterwegs nur
## über einen Türdurchgang im Erdgeschoss (Aufzug, Aufheben, Einzelbefehl setzen ein fremdes Ziel), und erst das nächste
## Spurziel draußen holt ihn wieder heraus (building_interiors._ground_map führt ihn dann zur Tür).
func _member_state(w) -> int:
	if w == null or not is_instance_valid(w) or bool(w.is_dead) or w.in_vehicle != null or w.boarding != null:
		return M_GONE
	if w.get("in_combat") == true:
		return M_GONE
	var given: Variant = issued.get(w)
	if given == null:
		return M_GONE
	var now: Vector3 = w.nav_agent.target_position
	if flat(now, given as Vector3) >= 0.05:
		return M_AWAY if _house_leg(w, given as Vector3, now) else M_GONE
	if bool(w.is_down) or float(w.psycho_time) > 0.0:
		return M_AWAY
	return M_FOLLOWS


## HAUSTÜR-UMWEG? building_interiors._ground_map setzt einer Figur, die im Erdgeschoss eines Hauses steht und hinaus will, das
## Laufziel vorübergehend auf die Tür oder den Punkt davor ("aim") und danach wieder auf das alte ("target") – Eintrag in
## _exits. Das ist kein Befehl: Stimmt "target" mit dem Ziel der Kolonne und "aim" mit dem jetzigen überein, führt das Haus
## ihn nur hinaus. Nur gelesen; ohne Innenräume (walker.interiors == null) oder ohne Eintrag gilt wie bisher „fremdes Ziel“.
func _house_leg(w, given: Vector3, now: Vector3) -> bool:
	var house: Variant = w.get("interiors")
	if house == null or not is_instance_valid(house):
		return false
	var legs: Variant = house.get("_exits")
	if not (legs is Dictionary) or not (legs as Dictionary).has(w):
		return false
	var leg: Variant = (legs as Dictionary)[w]
	if not (leg is Dictionary):
		return false
	var aim: Variant = (leg as Dictionary).get("aim")
	var goal: Variant = (leg as Dictionary).get("target")
	if not (aim is Vector3) or not (goal is Vector3):
		return false
	return flat(goal as Vector3, given) < 0.05 and flat(aim as Vector3, now) < 0.05


## Steht noch das Laufziel, das die Kolonne dieser Figur zuletzt gegeben hat (waagerecht auf 5 cm)?
func _own_target(w) -> bool:
	var given: Variant = issued.get(w)
	if given == null:
		return false
	var now: Vector3 = w.nav_agent.target_position
	return flat(now, given as Vector3) < 0.05


## Wieder da (siehe Kopf, VORÜBERGEHEND AUSGEFALLEN): zurück in die Spur – oder, wenn der Führende inzwischen weiter als JOIN
## weg ist (dieselbe Grenze wie beim Start), allein auf seinen Platz am Ziel, statt den Trupp auf sich warten zu lassen.
func _rejoin(w, head: Vector3) -> void:
	away.erase(w)
	if final:
		_issue(w, slots[w])
	elif flat(w.global_position, head) > JOIN:
		members.erase(w)
		issued.erase(w)
		factor.erase(w)
		next_issue.erase(w)
		w.move_to(slots[w])
	else:
		factor[w] = 1.0
		next_issue[w] = clock   # gleich ein Spurziel, nicht erst im nächsten Takt


## Punkt auf der Bahn des Führenden bei Länge at (vor dem Anfang: der Anfang)
func trail_point(at: float) -> Vector3:
	if at <= 0.0 or trail.size() == 1:
		return trail[0]
	var lo := 0
	var hi := lens.size() - 1
	if at >= lens[hi]:
		return trail[hi]
	while hi - lo > 1:
		var mid := (lo + hi) >> 1
		if lens[mid] < at:
			lo = mid
		else:
			hi = mid
	var span := lens[hi] - lens[lo]
	return trail[lo].lerp(trail[hi], (at - lens[lo]) / span if span > 0.0 else 0.0)


## Kann diese Figur in einer Kolonne laufen? (lebt, steht, zu Fuß, kein Irrlauf, nicht auf der Etagenkarte)
static func usable(w) -> bool:
	if w == null or not is_instance_valid(w) or bool(w.is_dead) or bool(w.is_down):
		return false
	if w.in_vehicle != null or w.boarding != null or float(w.psycho_time) > 0.0:
		return false
	# IM GEFECHT steuert npc_combat/npc_tactics (Kampfschritte, Parken). Ein geparkter Kämpfer behält sein altes
	# Laufziel und gehörte nach _belongs weiter zur Kolonne – die ihn dann mitten im Gefecht weiterzöge.
	if w.get("in_combat") == true:
		return false
	return not w._on_floor_map()


## Schleift w gerade eine Leiche (walker.hauling, gesetzt von corpse_haul.gd)?
static func _hauls(w) -> bool:
	return w.get("hauling") == true


## Reihenfolge der Folgenden: wer eine Leiche schleift, ganz nach hinten (siehe Kopf), sonst nach Abstand zum Führenden.
static func _column_order(a, b, lead_pos: Vector3) -> bool:
	var ha := _hauls(a)
	var hb := _hauls(b)
	if ha != hb:
		return hb
	return flat(a.global_position, lead_pos) < flat(b.global_position, lead_pos)


static func flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
