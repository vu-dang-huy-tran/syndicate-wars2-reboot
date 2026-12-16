# nav_stress_vergleich.py – vergleicht zwei Durchgänge von tools/nav/nav_stress.gd je Karte: Tags v_<karte> (vorher) und
# n_<karte> (nachher) im selben Ausgabeordner (siehe nav_stress.sh). Je Karte: Fehlabfragen, Kantenwarnungen beim Laden,
# gleiche Weltnetz-/Abfrage-Prüfsumme, map_get_path vorher == nachher, erreichte Ziele, Inseln, Weglängen, closest_point,
# Zeit bis spielbar und abweichende Log-Zahlen (Stromnetz, NavMesh, Zielpool, Einrast-Index). Entstanden 09.11.2026 beim
# Fix "Invalid navigation index or connection pointers" (walker.jam_path) und der Kantenwarnungen des Einrast-Index.
# Aufruf: python -I tools/nav/nav_stress_vergleich.py <ausgabeordner> [ergebnis.txt]
import os, re, sys, glob

D = sys.argv[1]
OUT = sys.argv[2] if len(sys.argv) > 2 else None
REACH = 0.5
lines_out = []


def say(s=""):
    lines_out.append(s)
    print(s)


def read(p):
    try:
        with open(p, encoding="utf-8", errors="replace") as f:
            return f.read()
    except OSError:
        return None


def status(tag):
    s = read(os.path.join(D, tag + "_status.txt")) or ""
    d = {}
    for k in ["exit", "s", "navindex_log", "warn_region", "warn_map", "script", "fertig"]:
        m = re.search(r"\b" + k + r"=(\S+)", s)
        d[k] = m.group(1) if m else "?"
    return d


def summ(tag):
    return read(os.path.join(D, tag + "_summary.txt")) or ""


def grab(text, pat, grp=1):
    m = re.search(pat, text)
    return m.group(grp) if m else "?"


def res(tag):
    p = os.path.join(D, tag + "_res.txt")
    out = {}
    if not os.path.exists(p):
        return out
    with open(p, encoding="utf-8") as f:
        for ln in f:
            parts = ln.strip().split(" | ")
            i = int(parts[0])
            vs = []
            for part in parts[1:]:
                e, n, le, d, h = part.split()
                vs.append((int(e), int(n), float(le), float(d), h))
            out[i] = vs
    return out


def kinds(tag):
    p = os.path.join(D, tag + "_abfragen.txt")
    out = {}
    if not os.path.exists(p):
        return out
    with open(p, encoding="utf-8") as f:
        for ln in f:
            a = ln.split()
            out[int(a[0])] = a[1] + "/" + a[2]
    return out


def logline(tag, pat):
    t = read(os.path.join(D, tag + ".log")) or ""
    m = re.search(pat, t)
    return m.group(0) if m else "-"


def maps():
    tags = sorted(os.path.basename(p)[2:-len("_status.txt")] for p in glob.glob(os.path.join(D, "v_*_status.txt")))
    return tags


total = {"q": 0, "errA_v": 0, "errN_n": 0, "errA_n": 0, "sameAA": 0, "reach_v": 0, "reach_n": 0, "isl_v": 0, "isl_n": 0,
         "closer": 0, "farther": 0, "same": 0, "len_v": 0.0, "len_n": 0.0, "both": 0, "wv": 0, "wn": 0, "cp_same": 0, "cp_n": 0}
say("Karte | Abfragen | Fehl vorher(A) -> nachher(N) [A im n-Lauf] | Kantenwarnungen Region/Karte (Meldungen/Summe) vorher -> nachher | "
    "Weltnetz gleich | Abfragen gleich | A vorher == A nachher | erreicht v->n | Inseln v->n | gleich/näher/weiter | Länge v->n (beide erreicht) | cp gleich | spielbar ms v->n")
rows = []
for m in maps():
    sv, sn = status("v_" + m), status("n_" + m)
    tv, tn = summ("v_" + m), summ("n_" + m)
    rv, rn = res("v_" + m), res("n_" + m)
    kd = kinds("n_" + m) or kinds("v_" + m)
    hv = grab(tv, r"Weltnetz-Prüfsumme: (\w+)")
    hn = grab(tn, r"Weltnetz-Prüfsumme: (\w+)")
    qv = grab(tv, r"Abfragen: \d+, Prüfsumme (\w+)")
    qn = grab(tn, r"Abfragen: \d+, Prüfsumme (\w+)")
    q = len(rv)
    errA_v = sum(1 for v in rv.values() if v[0][0] > 0)
    errA_n = sum(1 for v in rn.values() if v and v[0][0] > 0)
    errN_n = sum(1 for v in rn.values() if len(v) > 1 and v[1][0] > 0)
    sameAA = sum(1 for i, v in rv.items() if i in rn and rn[i][0][4] == v[0][4])
    reach_v = sum(1 for v in rv.values() if v[0][1] > 0 and v[0][3] <= REACH)
    reach_n = sum(1 for v in rn.values() if len(v) > 1 and v[1][1] > 0 and v[1][3] <= REACH)
    isl_v = sum(1 for v in rv.values() if v[0][1] > 0 and v[0][3] > REACH)
    isl_n = sum(1 for v in rn.values() if len(v) > 1 and v[1][1] > 0 and v[1][3] > REACH)
    same = closer = farther = 0
    len_v = len_n = 0.0
    both = 0
    for i, v in rv.items():
        if i not in rn or len(rn[i]) < 2:
            continue
        a, b = v[0], rn[i][1]
        if a[4] == b[4]:
            same += 1
        elif b[3] < a[3] - 0.01:
            closer += 1
        elif b[3] > a[3] + 0.01:
            farther += 1
        if a[3] <= REACH and b[3] <= REACH:
            both += 1
            len_v += a[2]
            len_n += b[2]
    cpv = (read(os.path.join(D, "v_" + m + "_cp.txt")) or "").splitlines()
    cpn = (read(os.path.join(D, "n_" + m + "_cp.txt")) or "").splitlines()
    cp_same = sum(1 for a, b in zip(cpv, cpn) if a == b)
    pv = grab(tv + (read(os.path.join(D, "v_" + m + ".log")) or ""), r"NS spielbar bei Bild \d+, (\d+) ms")
    pn = grab(tn + (read(os.path.join(D, "n_" + m + ".log")) or ""), r"NS spielbar bei Bild \d+, (\d+) ms")
    say("%s | %d | %d -> %d [%d] | %s %s -> %s %s | %s | %s | %d/%d | %d -> %d | %d -> %d | %d/%d/%d | %.1f -> %.1f (%d) | %d/%d | %s -> %s" % (
        m, q, errA_v, errN_n, errA_n, sv["warn_region"], sv["warn_map"], sn["warn_region"], sn["warn_map"],
        "ja" if hv == hn and hv != "?" else "NEIN (%s/%s)" % (hv, hn), "ja" if qv == qn and qv != "?" else "NEIN",
        sameAA, q, reach_v, reach_n, isl_v, isl_n, same, closer, farther,
        len_v / max(1, both), len_n / max(1, both), both, cp_same, len(cpv), pv, pn))
    for k, v in [("q", q), ("errA_v", errA_v), ("errN_n", errN_n), ("errA_n", errA_n), ("sameAA", sameAA), ("reach_v", reach_v),
                 ("reach_n", reach_n), ("isl_v", isl_v), ("isl_n", isl_n), ("closer", closer), ("farther", farther), ("same", same),
                 ("len_v", len_v), ("len_n", len_n), ("both", both), ("cp_same", cp_same), ("cp_n", len(cpv))]:
        total[k] += v
    def wsum(s):
        a = s.split("/")
        return int(a[0]) if a and a[0].isdigit() else 0
    total["wv"] += wsum(sv["warn_region"]) + wsum(sv["warn_map"])
    total["wn"] += wsum(sn["warn_region"]) + wsum(sn["warn_map"])
    # Fehlabfragen nach Art
    if errA_v or errN_n:
        per = {}
        for i, v in rv.items():
            if v[0][0] > 0:
                per[kd.get(i, "?")] = per.get(kd.get(i, "?"), 0) + 1
        say("   Fehl vorher nach Art: " + ", ".join("%s %d" % kv for kv in sorted(per.items())))
    for pat in [r"Stromnetz: [^\n]*erzwungen\)", r"NavMesh gebacken: [^\n]*", r"Freie Navigation: Gehweg aus [^\n]*", r"Freie Navigation: \d+ Gehweg-Polygone[^\n]*", r"Einrast-Index: \d+ Polygone[^\n]*"]:
        a, b = logline("v_" + m, pat), logline("n_" + m, pat)
        a2 = re.sub(r"\(\d+(\.\d+)? ms\)|in \d+(\.\d+)? ms", "", a)
        b2 = re.sub(r"\(\d+(\.\d+)? ms\)|in \d+(\.\d+)? ms|, \d+ Karten", "", b)
        if a2.strip() != b2.strip():
            say("   LOG ANDERS: vorher '%s' | nachher '%s'" % (a, b))
say("")
say("GESAMT: %d Abfragen; Fehlabfragen vorher (map_get_path) %d, nachher (jam_path) %d, map_get_path im n-Lauf %d" % (
    total["q"], total["errA_v"], total["errN_n"], total["errA_n"]))
say("        A vorher == A nachher: %d von %d; jam_path == map_get_path: %d, näher am Ziel %d, weiter weg %d" % (
    total["sameAA"], total["q"], total["same"], total["closer"], total["farther"]))
say("        erreicht (Ende <= %.1f m vom Ziel) %d -> %d; Inseln (Ende weiter weg) %d -> %d; mittlere Länge (beide erreicht, %d) %.2f -> %.2f m" % (
    REACH, total["reach_v"], total["reach_n"], total["isl_v"], total["isl_n"], total["both"], total["len_v"] / max(1, total["both"]), total["len_n"] / max(1, total["both"])))
say("        Kantenwarnungen (Meldungen Region+Karte) %d -> %d; closest_point gleich %d von %d" % (total["wv"], total["wn"], total["cp_same"], total["cp_n"]))
if OUT:
    with open(OUT, "w", encoding="utf-8") as f:
        f.write("\n".join(lines_out) + "\n")
