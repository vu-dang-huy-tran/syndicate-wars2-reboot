extends SceneTree
## dict_stale_test.gd – Minimaltest (2026-11-03): Läuft "for k in dict" endlos, wenn zwei freigegebene Objekte mit DERSELBEN Adresse als Schlüssel
## im Dictionary liegen? Verdacht: Hash = Zeiger (gleich), Vergleich = validiertes Objekt (beide null = gleich). Dann findet Dictionary.next(B)
## den Eintrag A, sein Nachfolger ist wieder B – die Schleife kommt nie zum Ende. Abbruch nach 1000 Durchläufen.


func _initialize() -> void:
	var hits := 0
	var endless := 0
	var keys_ok := 0
	for attempt in 200:
		var d := {}
		var a := Node.new()
		var addr_a := str(a)
		d[a] = 1
		a.free()
		# gleiche Größe: der Allokator gibt meist dieselbe Adresse zurück – Ausgabe des Hashs zeigt, ob es geklappt hat
		var b := Node.new()
		d[b] = 2
		var same_slot := d.size() == 2
		b.free()
		if not same_slot:
			continue
		hits += 1
		var n := 0
		for k in d:
			n += 1
			if n > 1000:
				break
		if n > 1000:
			endless += 1
			if endless == 1:
				print("ENDLOS bei Versuch ", attempt, " d.size()=", d.size(), " erster Schlüssel war ", addr_a)
		var m := 0
		for k in d.keys():
			m += 1
			if m > 1000:
				break
		if m == d.size():
			keys_ok += 1
	print("STALETEST Versuche mit 2 Einträgen: ", hits, " | endlos mit for k in d: ", endless, " | keys() sauber: ", keys_ok)
	quit()
