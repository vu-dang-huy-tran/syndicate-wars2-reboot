"""Stoppuhr-Instrumentierung einer PROJEKTKOPIE: jede Top-Level-Funktion aus HOOKS wird zu __pf_<name> umbenannt und
bekommt eine Hülle, die die Dauer an res://perf_counters.gd meldet. Zeilenenden je Datei bleiben erhalten."""
import os, re, sys

ROOT = sys.argv[1]
HOOKS = ["_process", "_physics_process", "_draw", "_on_velocity_computed", "_input", "_unhandled_input"]
EXTRA = {
    "scripts/characters/walker.gd": ["_animate_walk", "_animate_body", "_guard_ground"],
    "scripts/ui/target_info.gd": ["_pick", "_prop_under", "_visible", "_entrance_under", "_cursor_for", "_update_radar", "_update_pillar", "_collect_entrances", "_collect_bridges"],
    "scripts/combat/corpse_haul.gd": ["corpse_under"],
    "scripts/combat/destruction.gd": ["trace_props"],
    "scripts/combat/remote_bombs.gd": ["hover_at"],
    "scripts/combat/weapon_drops.gd": ["drop_under"],
}
def pat_for(rel):
    names = HOOKS + EXTRA.get(rel, [])
    return re.compile(r"^(static )?func (%s)\((.*?)\)\s*(->\s*[A-Za-z_][\w\.]*)?\s*:\s*(#.*)?$" % "|".join(names))

COUNTERS = '''extends RefCounted
static var t := {}
static var n := {}
static func add(key: String, usec: int) -> void:
	t[key] = int(t.get(key, 0)) + usec
	n[key] = int(n.get(key, 0)) + 1
static func reset() -> void:
	t.clear()
	n.clear()
'''

def params_call(ptext):
    names = []
    depth = 0
    cur = ""
    for ch in ptext:
        if ch in "([{":
            depth += 1
        elif ch in ")]}":
            depth -= 1
        if ch == "," and depth == 0:
            names.append(cur)
            cur = ""
        else:
            cur += ch
    if cur.strip():
        names.append(cur)
    out = []
    for p in names:
        p = p.strip()
        name = re.split(r"[:=]", p, 1)[0].strip()
        out.append(name)
    return ", ".join(out)

done = 0
for dirpath, dirs, files in os.walk(ROOT):
    rel = os.path.relpath(dirpath, ROOT).replace("\\", "/")
    if rel.startswith((".godot", "addons", "tools", "backups")):
        continue
    for f in files:
        if not f.endswith(".gd"):
            continue
        path = os.path.join(dirpath, f)
        raw = open(path, "rb").read().decode("utf-8")
        crlf = "\r\n" in raw
        text = raw.replace("\r\n", "\n")
        lines = text.split("\n")
        if any(l.startswith("@tool") for l in lines[:5]):
            continue
        respath = "res://" + os.path.relpath(path, ROOT).replace("\\", "/")
        key_base = respath[len("res://"):].replace("scripts/", "")
        wrappers = []
        relp = os.path.relpath(path, ROOT).replace("\\", "/")
        pat = pat_for(relp)
        for i, l in enumerate(lines):
            m = pat.match(l)
            if not m:
                continue
            static, name, ptext, ret = m.group(1) or "", m.group(2), m.group(3), m.group(4) or ""
            lines[i] = l.replace("func %s(" % name, "func __pf%s(" % name, 1)
            call = params_call(ptext)
            returns = ret and "void" not in ret
            w = ["", "", "%sfunc %s(%s) %s:" % (static, name, ptext, ret)]
            w.append("\tvar __t := Time.get_ticks_usec()")
            if returns:
                w.append("\tvar __r = __pf%s(%s)" % (name, call))
            else:
                w.append("\t__pf%s(%s)" % (name, call))
            w.append('\tpreload("res://perf_counters.gd").add("%s:%s", Time.get_ticks_usec() - __t)' % (key_base, name))
            if returns:
                w.append("\treturn __r")
            wrappers += w
        if not wrappers:
            continue
        text = "\n".join(lines).rstrip("\n") + "\n" + "\n".join(wrappers) + "\n"
        if crlf:
            text = text.replace("\n", "\r\n")
        open(path, "wb").write(text.encode("utf-8"))
        done += 1

open(os.path.join(ROOT, "perf_counters.gd"), "w", encoding="utf-8", newline="\n").write(COUNTERS)
print("instrumentiert:", done, "Dateien")
