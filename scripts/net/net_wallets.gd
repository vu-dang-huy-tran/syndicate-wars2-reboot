extends Node
## net_wallets.gd – KASSE JE SPIELER IM MEHRSPIELER (Multiplayer Stufe 4, 2026-11-18; VERTRAG mp4 5.3). Knoten "NetWallets" unter
## main, auf BEIDEN Rechnern, entsteht erst bei GO (main lädt das Skript per load(), nie preload – der Einzelspieler lädt es nie).
##
## Grundsatz (A7/A8): Der HOST entscheidet die Welt und schickt eine BUCHUNG; gebucht wird NUR beim Besitzer in SEIN Profil
## (Profiles.apply_booking), der quittiert mit seiner neuen Wallet. Der Host bucht seine eigenen Buchungen (Spieler 1) über
## dieselbe Funktion. Je Mitspieler hält der Host eine PROFIL-KOPIE (Profiles.wallet_profile, Merkmal net_copy – nie gespeichert)
## nur zum Prüfen; nach jeder Quittung ersetzt die mitgeschickte Wallet die Kopie. LAN-Vertrauen: kein Abgleich, kein Anti-Cheat.
##   Host:       book(player, b) vergibt die bid "<match_id>-<seq>". Spieler 1 → apply_booking(Profiles.active(), b) sofort.
##               Mitspieler → Partie-Kanal {"k": "book", "b": b} (send_match) + optimistische Rechnung auf der Kopie (persist false).
##   Mitspieler: hört match_message "book" → apply_booking ins EIGENE Profil (bid-Ring: nie doppelt) → Quittung
##               {"k": "booked", "bid", "ok", "why", "dup", "wallet"} über send_match_up → Signal booked.
## Transport: Ist eine Buchung tiefer verschachtelt, als die Prüfung der Sitzung sicher durchlässt (result: facts → agents → kit →
## belt), reist sie als JSON-Text {"k": "book", "bid", "j": "<b>"} – beide Formen werden angenommen (Zahlen kommen dann als float,
## Profiles liest jede Zahl über _int/_float).
## Zeitpunkt: nichts vor GO (die Kassen entstehen mit GO). Ohne Sitzung tut der Knoten nichts.

signal booked(b: Dictionary, res: Dictionary)          # beide Rollen: eine EIGENE Buchung ist durch (res wie apply_booking)
## ZUSATZ zum Vertrag (Host): Quittung eines Mitspielers ist da – d = {"bid", "ok", "why", "dup"}; die Kopie ist schon ersetzt
signal receipt(player: int, d: Dictionary)

const Profiles = preload("res://scripts/mission/profiles.gd")
const Armouries = preload("res://scripts/world/armouries.gd")
const NetIds = preload("res://scripts/net/net_ids.gd")
var _order := {}
var _deliveries := {}


## Nur eine vom lokalen Spieler angeforderte Buchung darf sein Profil belasten.
func order_item(agent, item: String) -> void:
	_order = {"agent": NetIds.of(agent), "weapon": item, "until": Time.get_ticks_msec() + 8000}

const NODE_NAME := "NetWallets"
const K_BOOK := "book"
const K_BOOKED := "booked"
const HOST_PLAYER := 1
## Verschachtelung (Dictionary/Array-Ebenen samt der Nachricht selbst), die als Dictionary reist; tiefer → JSON-Text
const DEPTH_SAFE := 5
## Host: so viele Quittungen merkt receipt_of
const RECEIPTS_MAX := 128
const ERR_HOST_ONLY := "HOST ONLY"
const ERR_NO_SESSION := "NO SESSION"
const ERR_BAD := "BAD BOOKING"

var is_host := false
var local_player := 1
var match_id := 0
## Zähler (Test/Bericht): Host verschickt/quittiert, Mitspieler angewandt/abgewehrt
var sent := 0
var receipts := 0
var applied := 0
var duplicates := 0

var _main_ref: WeakRef = null
var _net_ref: WeakRef = null
var _seq := 0
var _copies := {}                 # Host: Spieler -> Profil-Kopie (Profiles.wallet_profile, net_copy)
var _results := {}                # match_id -> Ergebnis der letzten EIGENEN result-Buchung dieser Partie
var _receipt_log := {}            # Host: bid -> {"player", "ok", "why", "dup"}
var _receipt_order: Array = []


func _init() -> void:
	name = NODE_NAME


## Anschließen (main bei GO): Rolle, Spielernummer und match_id aus der Sitzung. Host: Kopien aus net.wallets, hört match_up
## (Quittungen); Mitspieler: hört match_message (Buchungen).
func setup(p_main, p_net) -> void:
	_main_ref = weakref(p_main) if p_main is Object and is_instance_valid(p_main) else null
	_net_ref = weakref(p_net) if p_net is Object and is_instance_valid(p_net) else null
	var net := _net()
	if net == null:
		push_warning("NetWallets: keine Netz-Sitzung – keine Kassen")
		return
	is_host = net.get("is_host") == true
	local_player = maxi(_num(net.get("local_player"), HOST_PLAYER if is_host else 2), 1)
	match_id = _match_id_of(net)
	if is_host:
		_load_copies(net)
		if net.has_signal("match_up") and not net.is_connected("match_up", _on_match_up):
			net.connect("match_up", _on_match_up)
	elif net.has_signal("match_message") and not net.is_connected("match_message", _on_match_message):
		net.connect("match_message", _on_match_message)
	print("[NET] Kassen: %s, Spieler %d, Partie %d, Kopien %s" % ["Host" if is_host else "Mitspieler", local_player, match_id,
		str(_copies.keys())])


# ==============================================================================
#  BUCHEN (Host)
# ==============================================================================

## Host: EINE Buchung für player (VERTRAG mp4 5.4) – vergibt die bid. Spieler 1 (Host) bucht sofort ins eigene Profil und bekommt
## das Ergebnis von apply_booking; ein Mitspieler bekommt sie über den Partie-Kanal, dazu rechnet der Host sie optimistisch auf
## seiner Kopie (nicht gespeichert). Rückgabe: eigene {"ok", "why", "dup", "result", …} bzw. {"ok": true, "sent", "bid", "copy"}.
## Mitspieler-Rechner: bucht nie selbst ({"ok": false, "why": HOST ONLY}).
func book(player: int, b: Dictionary) -> Dictionary:
	if not is_host:
		return {"ok": false, "why": ERR_HOST_ONLY, "dup": false, "result": {}}
	var entry: Dictionary = b.duplicate(true)
	_seq += 1
	var bid := "%d-%d" % [match_id, _seq]
	entry["bid"] = bid
	var kind := str(entry.get("k", ""))
	if player == local_player or player <= 0:
		var res: Dictionary = Profiles.apply_booking(Profiles.active(), entry)
		_note_result(entry, res)
		# VS PC 1.0 (E3) Nacharbeit (2026-11-23), K14: die Zeile nur noch, wenn die Buchung NICHT ok ist (Abrechnungsbild ohne print)
		if not bool(res.get("ok", false)):
			print("[NET] Buchung %s %s Spieler %d: %s" % [bid, kind, local_player, _res_text(res)])
		booked.emit(entry, res)
		return res
	var net := _net()
	var went := false
	if net != null and net.has_method("send_match"):
		net.call("send_match", player, _pack(entry))
		went = true
		sent += 1
	if kind == Profiles.BOOK_BUY and not went:
		return {"ok": false, "why": "NO CONNECTION"}
	if kind == Profiles.BOOK_BUY:
		_deliveries[bid] = {"player": player, "agent": entry["agent"], "weapon": entry["weapon"]}
	var copy := _copy_of(player)
	var guess := {"ok": false, "why": Profiles.ERR_NO_USER, "dup": false, "result": {}}
	if not copy.is_empty():
		guess = Profiles.apply_booking(copy, entry, false)
	print("[NET] Buchung %s %s → Spieler %d%s" % [bid, kind, player, "" if went else " (keine Sitzung)"])
	return {"ok": true, "sent": went, "bid": bid, "copy": guess}


## Host: Profil des Spielers zum PRÜFEN – lokaler Spieler = Profiles.active(), Mitspieler = Kopie aus seiner Wallet (nie speichern,
## nur lesen). Mitspieler-Rechner: das eigene Profil für den eigenen Spieler (0 = lokal), sonst {}.
func profile_of(player: int) -> Dictionary:
	if player == local_player or player <= 0:
		return Profiles.active()
	if not is_host:
		return {}
	return _copy_of(player)


func credits_of(player: int) -> int:
	return _num(profile_of(player).get("credits", 0), 0)


## Ergebnis der letzten EIGENEN result-Buchung dieser Partie ({} = keine) – beim Mitspieler kommt die Buchung vor "over" an
## (gleicher Kanal, geordnet), beim Host gilt die Rückgabe von book(1, …)
func last_result(p_match_id: int) -> Dictionary:
	var res: Variant = _results.get(p_match_id)
	return res if res is Dictionary else {}


## Host: Quittung zu einer bid ({} = noch keine): {"player", "ok", "why", "dup"}
func receipt_of(bid: String) -> Dictionary:
	var d: Variant = _receipt_log.get(bid)
	return (d as Dictionary).duplicate() if d is Dictionary else {}


# ==============================================================================
#  PARTIE-KANAL
# ==============================================================================

## Mitspieler: Buchung des Hosts ins eigene Profil, Quittung mit der neuen Wallet zurück
func _on_match_message(d: Dictionary) -> void:
	if str(d.get("k", "")) != K_BOOK:
		return
	var b := _unpack(d)
	if b.is_empty():
		push_warning("NetWallets: unlesbare Buchung %s" % str(d.get("bid", "")))
		return
	var res: Dictionary
	if b.get("k") == Profiles.BOOK_BUY:
		var item := str(b.get("weapon", ""))
		var buyer
		var why := "ORDER EXPIRED"
		if item == _order.get("weapon") and b.get("agent") == _order.get("agent") and Time.get_ticks_msec() <= int(_order.get("until", 0)):
			buyer = NetIds.find(int(_order["agent"]))
			_order.clear()
			why = Armouries.problem(buyer, item)
		if why != "":
			res = {"ok": false, "why": why}
		else:
			res = Profiles.apply_booking(Profiles.active(), b)
			if res.get("ok") and not res.get("dup"):
				res["issued"] = Armouries.issue(buyer, item)
	else:
		res = Profiles.apply_booking(Profiles.active(), b)
	applied += 1
	if bool(res.get("dup", false)):
		duplicates += 1
	_note_result(b, res)
	var bid := str(b.get("bid", ""))
	print("[NET] Buchung %s %s: %s" % [bid, str(b.get("k", "")), _res_text(res)])
	var net := _net()
	if net != null and net.has_method("send_match_up"):
		net.call("send_match_up", {"k": K_BOOKED, "bid": bid, "ok": bool(res.get("ok", false)), "why": str(res.get("why", "")),
			"dup": bool(res.get("dup", false)), "wallet": Profiles.wallet_of(Profiles.active())})
	booked.emit(b, res)


## Host: Quittung eines Mitspielers – seine Wallet ersetzt die Kopie
func _on_match_up(player: int, d: Dictionary) -> void:
	if str(d.get("k", "")) != K_BOOKED:
		return
	receipts += 1
	var wallet: Variant = d.get("wallet")
	if wallet is Dictionary and not (wallet as Dictionary).is_empty():
		_copies[player] = Profiles.wallet_profile(wallet)
	var bid := str(d.get("bid", ""))
	var info := {"player": player, "ok": d.get("ok") == true, "why": str(d.get("why", "")), "dup": d.get("dup") == true}
	if bid != "":
		if not _receipt_log.has(bid):
			_receipt_order.append(bid)
		_receipt_log[bid] = info
		while _receipt_order.size() > RECEIPTS_MAX:
			_receipt_log.erase(_receipt_order.pop_front())
	if not bool(info["ok"]):
		push_warning("NetWallets: Buchung %s bei Spieler %d abgelehnt – %s" % [bid, player, str(info["why"])])
	var order: Dictionary = _deliveries.get(bid, {})
	if order.get("player") == player:
		_deliveries.erase(bid)
		if info["ok"] and not info["dup"]:
			Armouries.issue(NetIds.find(int(order["agent"])), str(order["weapon"]))
	receipt.emit(player, info)


## Nachricht "book": als Dictionary, solange es flach genug ist (DEPTH_SAFE), sonst als JSON-Text
func _pack(entry: Dictionary) -> Dictionary:
	var msg := {"k": K_BOOK, "bid": str(entry.get("bid", ""))}
	if 1 + _depth(entry) <= DEPTH_SAFE:
		msg["b"] = entry
	else:
		msg["j"] = JSON.stringify(entry)
	return msg


func _unpack(d: Dictionary) -> Dictionary:
	var b: Variant = d.get("b")
	if b is Dictionary:
		return b
	var text: Variant = d.get("j")
	if text is String:
		var parsed: Variant = JSON.parse_string(text)
		if parsed is Dictionary:
			return parsed
	return {}


# ==============================================================================
#  HILFEN
# ==============================================================================

func _note_result(b: Dictionary, res: Dictionary) -> void:
	if str(b.get("k", "")) != Profiles.BOOK_RESULT or bool(res.get("dup", false)):
		return
	var result: Variant = res.get("result")
	if result is Dictionary and not (result as Dictionary).is_empty():
		_results[_match_of(str(b.get("bid", "")))] = result


## match_id aus der bid ("<match_id>-<seq>"), sonst die der Partie
func _match_of(bid: String) -> int:
	var head := bid.get_slice("-", 0)
	return head.to_int() if head.is_valid_int() else match_id


## Host: Kopien aus den Wallets der Lobby (net.wallets, Spieler -> Rohdaten)
func _load_copies(net: Node) -> void:
	var w: Variant = net.get("wallets")
	if not (w is Dictionary):
		return
	for key: Variant in (w as Dictionary).keys():
		var player := _num(key, 0)
		var raw: Variant = (w as Dictionary)[key]
		if player > 0 and player != local_player and raw is Dictionary and not (raw as Dictionary).is_empty():
			_copies[player] = Profiles.wallet_profile(raw)


## Kopie eines Mitspielers; fehlt sie (Wallet kam erst nach GO), aus net.wallets nachladen
func _copy_of(player: int) -> Dictionary:
	var copy: Variant = _copies.get(player)
	if copy is Dictionary:
		return copy
	var net := _net()
	if net != null:
		_load_copies(net)
	copy = _copies.get(player)
	return copy if copy is Dictionary else {}


## match_id der Partie (net.match_id, sonst START); fehlt sie, eine aus der Uhr (Host) – eine 0 ließe die bids zweier Partien
## gleich aussehen, die zweite gälte dann als schon gebucht
func _match_id_of(net: Node) -> int:
	var m := _num(net.get("match_id"), 0)
	if m == 0:
		var start: Variant = net.get("start")
		if start is Dictionary:
			m = _num((start as Dictionary).get("match_id", 0), 0)
	if m == 0 and is_host:
		m = maxi(int(Time.get_unix_time_from_system() * 1000.0) & 0x7FFFFFFF, 1)
	return m


func _net() -> Node:
	if _net_ref != null:
		var held: Variant = _net_ref.get_ref()
		if held is Node and is_instance_valid(held) and not (held as Node).is_queued_for_deletion():
			return held as Node
	var main: Variant = _main_ref.get_ref() if _main_ref != null else null
	if main is Node and is_instance_valid(main) and (main as Node).has_method("net_session"):
		var n: Variant = (main as Node).call("net_session")
		if n is Node and is_instance_valid(n):
			_net_ref = weakref(n)
			return n as Node
	return null


## Verschachtelungstiefe (Dictionary/Array-Ebenen); einfache Werte 0
static func _depth(v: Variant, level := 0) -> int:
	if level > 16:
		return level
	var deepest := 0
	if v is Dictionary:
		for k: Variant in (v as Dictionary).keys():
			deepest = maxi(deepest, _depth((v as Dictionary)[k], level + 1))
		return 1 + deepest
	if v is Array:
		for item: Variant in v:
			deepest = maxi(deepest, _depth(item, level + 1))
		return 1 + deepest
	return 0


static func _num(v: Variant, fallback: int) -> int:
	if v is int:
		return v
	if v is float:
		return int(v)
	if v is String and (v as String).is_valid_int():
		return (v as String).to_int()
	return fallback


static func _res_text(res: Dictionary) -> String:
	if bool(res.get("dup", false)):
		return "schon gebucht"
	if bool(res.get("ok", false)):
		return "ok"
	return "abgelehnt (%s)" % str(res.get("why", ""))
