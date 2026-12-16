"""dict_typed_scan.py <out.json> – Typauflösung aller for-Schleifen (array / dict / obj / unknown) für die Hänger-Falle aus dict_stale_test.gd. Nur Lesen."""
import collections, json, os, re, sys
sys.stdout.reconfigure(encoding="utf-8", errors="replace")

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = sys.argv[1]
files = {}
for base in ("scripts",):
    for dp, dirs, fs in os.walk(os.path.join(ROOT, base)):
        for f in fs:
            if f.endswith(".gd"):
                p = os.path.join(dp, f)
                files[os.path.relpath(p, ROOT).replace(chr(92), "/")] = open(p, encoding="utf-8", errors="replace").read().replace("\r\n", "\n")
files["main.gd"] = open(os.path.join(ROOT, "main.gd"), encoding="utf-8", errors="replace").read().replace("\r\n", "\n")

FUNC_RE = re.compile(r"^(\s*)(?:static\s+)?func\s+(\w+)\s*\((.*?)\)\s*(?:->\s*([\w\.\[\], ]+?))?\s*:", re.M | re.S)
VAR_RE = re.compile(r"^(\s*)(?:@\w+(?:\([^)]*\))?\s+)*(?:static\s+)?(var|const)\s+(\w+)\s*(?::\s*([\w\.\[\], ]*?))?\s*(:=|=|$|#|:\s*$)\s*(.*)$")
FOR_RE = re.compile(r"^(\s*)for\s+(\w+)(?:\s*:\s*([\w\.\[\], ]+?))?\s+in\s+(.+)$")
PARAM_RE = re.compile(r"(\w+)\s*(?::\s*([\w\.\[\], ]*?))?\s*(?::=|=[^,]*|,|$)")
CLASSNAME_RE = re.compile(r"^class_name\s+(\w+)", re.M)
EXTENDS_RE = re.compile(r"^extends\s+(\S+)", re.M)
INNER_RE = re.compile(r"^(\s*)class\s+(\w+)(?:\s+extends\s+(\S+))?\s*:", re.M)
PRELOAD_RE = re.compile(r"^(?:const|var)\s+(\w+)\s*(?::=|=)\s*(?:pre)?load\(\"res://([^\"]+)\"\)", re.M)


def strip_comment(s):
    q = None
    i = 0
    while i < len(s):
        c = s[i]
        if q:
            if c == chr(92):
                i += 1
            elif c == q:
                q = None
        else:
            if c in "\"'":
                q = c
            elif c == "#":
                return s[:i]
        i += 1
    return s


class Info:
    pass


mods = {}          # rel -> Info
by_class = {}      # class_name -> rel
global_fields = collections.defaultdict(list)  # field -> [(rel, type, value)]
global_funcs = collections.defaultdict(list)   # func -> [(rel, rettype, line)]

for rel, src in files.items():
    m = Info()
    m.rel, m.src = rel, src
    m.lines = src.split("\n")
    m.members = {}
    m.funcs = {}
    m.func_ranges = []
    m.extends = None
    e = EXTENDS_RE.search(src)
    if e:
        m.extends = e.group(1)
    c = CLASSNAME_RE.search(src)
    if c:
        by_class[c.group(1)] = rel
    m.preloads = {x.group(1): x.group(2) for x in PRELOAD_RE.finditer(src)}
    # Funktionsbereiche
    for f in FUNC_RE.finditer(src):
        line = src.count("\n", 0, f.start()) + 1
        indent = len(f.group(1).expandtabs(1))
        m.func_ranges.append([line, None, indent, f.group(2), f.group(3), f.group(4)])
        m.funcs[f.group(2)] = (f.group(4), line, f.group(3))
        global_funcs[f.group(2)].append((rel, f.group(4), line))
    for i, fr in enumerate(m.func_ranges):
        # Ende: nächste Zeile mit gleicher oder kleinerer Einrückung (nicht leer, kein Kommentar)
        end = len(m.lines)
        for j in range(fr[0], len(m.lines)):
            l = m.lines[j]
            if not l.strip() or l.strip().startswith("#"):
                continue
            ind = len(l) - len(l.lstrip("\t "))
            if ind <= fr[2] and j + 1 > fr[0]:
                # mehrzeilige Parameter überspringen: erst nach Kopfzeile
                if ")" in m.lines[fr[0] - 1] or j > fr[0] + 6:
                    end = j
                    break
        fr[1] = end
    # Members: var außerhalb Funktionen
    infunc = [False] * (len(m.lines) + 2)
    for fr in m.func_ranges:
        for k in range(fr[0], (fr[1] or fr[0]) + 1):
            infunc[k] = True
    m.infunc = infunc
    for i, l in enumerate(m.lines):
        ln = i + 1
        if infunc[ln]:
            continue
        v = VAR_RE.match(strip_comment(l).rstrip())
        if v:
            t, val = v.group(4), v.group(6)
            m.members[v.group(3)] = (t, val, ln)
            global_fields[v.group(3)].append((rel, t, val, ln))
    mods[rel] = m

BUILTIN_ARR = {"get_children", "keys", "values", "split", "slice", "get_groups", "get_nodes_in_group", "get_meta_list", "duplicate_deep_arr", "get_overlapping_bodies", "get_overlapping_areas", "get_surface_override_material", "get_property_list", "get_files", "get_directories", "get_signal_list", "get_method_list", "get_collision_exceptions", "get_incoming_connections", "get_signal_connection_list", "to_utf8_buffer", "to_ascii_buffer", "find_all", "get_animation_list", "search_all", "get_strings", "get_used_cells", "bsearch", "reversed"}


SCALAR_CALLS = {"size", "length", "mini", "maxi", "int", "float", "randi_range", "randi", "floori", "ceili", "roundi", "clampi", "absi", "abs", "floor", "ceil", "round", "clamp", "min", "max", "signi", "sign", "get_child_count", "get_surface_count", "get_surface_count", "surface_get_array_len", "bit_length", "count", "find", "get_vertex_count", "instance_count", "posmod", "wrapi", "hash", "str", "ord", "get_slice_count", "get_bone_count", "lerp", "distance_to", "length_squared", "get_point_count", "get_item_count", "get_shape_count"}
ARRAY_CALLS = {"get_script_method_list", "intersect_polygons", "clip_polygons", "merge_polygons", "offset_polygon", "triangulate_polygon", "decompose_polygon_in_convex", "convex_hull", "clip_polyline_with_polygon", "intersect_polyline_with_polygon", "list_directory", "get_script_property_list", "get_script_signal_list", "get_cmdline_user_args", "get_cmdline_args", "surface_get_arrays", "get_faces", "intersect_shape", "get_contact_count_x", "get_bone_children", "get_stack", "get_rid_owner_x", "get_used_rect_x", "get_animation_list", "get_tile_x", "get_node_list", "get_connection_list", "get_rect_x"}


def norm_type(t):
    if t is None:
        return None
    t = t.strip()
    if not t:
        return None
    if t.startswith("Dictionary"):
        return "dict"
    if t.startswith("Array") or t.startswith("Packed"):
        return "array"
    if t in ("int", "float", "String", "StringName", "bool", "Vector2", "Vector3", "Vector2i", "Vector3i", "Color", "Transform3D", "Basis", "Rect2", "AABB", "NodePath"):
        return "scalar"
    if t == "Variant":
        return None
    return "obj:" + t


def infer_value(m, val, ln, depth):
    v = val.strip()
    if not v:
        return None
    if v.startswith("{"):
        return "dict"
    if v.startswith("["):
        return "array"
    if re.match(r"^(Array|Packed\w+Array)\b", v):
        return "array"
    if v.startswith("Dictionary("):
        return "dict"
    if v.startswith("range("):
        return "array"
    if re.match(r"^-?\d", v) or v[:1] in "\"'" or v in ("true", "false"):
        return "scalar"
    # X as T
    a = re.search(r"\bas\s+([\w\.\[\], ]+)$", v)
    if a:
        return norm_type(a.group(1))
    return eval_expr(m, v, ln, depth + 1)


def split_top_chain(e):
    """a.b(c).d[e] -> Glieder ('a',None) ('b','call') ('d',None) ('[]',..)"""
    parts = []
    i = 0
    n = len(e)
    cur = ""
    while i < n:
        c = e[i]
        if c == "." :
            if cur:
                parts.append((cur, None))
                cur = ""
            i += 1
            continue
        if c in "([":
            depth = 0
            start = i
            op = c
            cl = ")" if c == "(" else "]"
            while i < n:
                if e[i] in "([{":
                    depth += 1
                elif e[i] in ")]}":
                    depth -= 1
                    if depth == 0:
                        break
                elif e[i] in "\"'":
                    q = e[i]
                    i += 1
                    while i < n and e[i] != q:
                        if e[i] == chr(92):
                            i += 1
                        i += 1
                i += 1
            inner = e[start + 1:i]
            if op == "(":
                if cur:
                    parts.append((cur, ("call", inner)))
                    cur = ""
                else:
                    parts.append(("()", ("paren", inner)))
            else:
                if cur:
                    parts.append((cur, None))
                    cur = ""
                parts.append(("[]", ("index", inner)))
            i += 1
            continue
        if c in " \t+-*/%<>=!&|,:?{}":
            return None  # komplexer Ausdruck
        cur += c
        i += 1
    if cur:
        parts.append((cur, None))
    return parts


def lookup_local(m, name, ln, depth):
    """Lokale Variable/Parameter/Schleifenvariable. Rückgabe: (gefunden, typ, quelle)"""
    fr = None
    for r in m.func_ranges:
        if r[0] <= ln <= (r[1] or r[0]):
            if fr is None or r[0] > fr[0]:
                fr = r
    if fr is None:
        return (False, None, None)
    # Rückwärts in der Funktion suchen
    for k in range(ln - 2, fr[0] - 1, -1):
        s = strip_comment(m.lines[k]).rstrip()
        v = VAR_RE.match(s)
        if v and v.group(3) == name:
            t = norm_type(v.group(4))
            if t:
                return (True, t, "local-typed")
            if v.group(6):
                return (True, infer_value(m, v.group(6), k + 1, depth), "local-inferred:" + v.group(6)[:60])
            return (True, None, "local-untyped")
        fo = FOR_RE.match(s)
        if fo and fo.group(2) == name:
            t = norm_type(fo.group(3))
            return (True, t, "for-var:" + fo.group(4)[:60])
    # Parameter
    params = fr[4]
    for p in re.split(r",(?![^()\[\]{}]*[)\]}])", params):
        p = strip_comment(p).strip()
        mm = re.match(r"(\w+)\s*(?::\s*([\w\.\[\], ]*?))?\s*(:=|=|$)\s*(.*)$", p, re.S)
        if mm and mm.group(1) == name:
            t = norm_type(mm.group(2))
            if t:
                return (True, t, "param-typed")
            if mm.group(4):
                return (True, infer_value(m, mm.group(4), ln, depth), "param-default:" + mm.group(4)[:40])
            return (True, None, "param-untyped")
    return (False, None, None)


def member_of(modrel, name, depth, seen=None):
    seen = seen or set()
    if modrel in seen or modrel not in mods:
        return None
    seen.add(modrel)
    m = mods[modrel]
    if name in m.members:
        t, val, ln = m.members[name]
        nt = norm_type(t)
        if nt:
            return (nt, "member-typed " + modrel + ":" + str(ln))
        if val:
            return (infer_value(m, val, ln, depth), "member-inferred " + modrel + ":" + str(ln) + " " + val[:60])
        return (None, "member-untyped " + modrel + ":" + str(ln))
    # Elternklasse
    if m.extends:
        ex = m.extends.strip('"')
        if ex.startswith("res://"):
            return member_of(ex[6:], name, depth, seen)
        if ex in by_class:
            return member_of(by_class[ex], name, depth, seen)
    return None


def func_of(modrel, name, seen=None):
    seen = seen or set()
    if modrel in seen or modrel not in mods:
        return None
    seen.add(modrel)
    m = mods[modrel]
    if name in m.funcs:
        return (m.funcs[name][0], m.funcs[name][1], modrel)
    if m.extends:
        ex = m.extends.strip('"')
        if ex.startswith("res://"):
            return func_of(ex[6:], name, seen)
        if ex in by_class:
            return func_of(by_class[ex], name, seen)
    return None


def return_type(modrel, name, depth):
    """Rückgabetyp, ggf. aus return-Anweisungen abgeleitet"""
    f = func_of(modrel, name)
    if not f:
        return None
    t = norm_type(f[0])
    if t:
        return t
    if depth > 3:
        return None
    m = mods[f[2]]
    for r in m.func_ranges:
        if r[0] == f[1]:
            kinds = set()
            for k in range(r[0], r[1] or r[0]):
                st = strip_comment(m.lines[k]).strip()
                if st.startswith("return "):
                    kinds.add(eval_expr(m, st[7:], k + 1, depth + 2))
            return collapse(kinds) if kinds else None
    return None


def class_rel(tname):
    if tname in by_class:
        return by_class[tname]
    return None


def field_global(name, depth):
    """Feld irgendeines Objekts: Vereinigung aller Deklarationen dieses Namens im Projekt"""
    kinds = set()
    srcs = []
    for rel, t, val, ln in global_fields.get(name, []):
        nt = norm_type(t)
        if nt is None and val:
            nt = infer_value(mods[rel], val, ln, depth + 1)
        kinds.add(nt)
        srcs.append(rel + ":" + str(ln))
    return kinds, srcs


def func_global(name):
    kinds = set()
    srcs = []
    for rel, t, ln in global_funcs.get(name, []):
        kinds.add(norm_type(t))
        srcs.append(rel + ":" + str(ln))
    return kinds, srcs


def collapse(kinds):
    if not kinds:
        return None
    kinds = set(kinds)
    if len(kinds) > 1:
        kinds.discard("scalar")
    objs = {k for k in kinds if k and (k.startswith("obj:") or k.startswith("class:") or k.startswith("file:") or k == "res")}
    if len(kinds) > 1 and objs:
        kinds -= objs
    if not kinds:
        return None
    if len(kinds) == 1:
        return next(iter(kinds))
    if all(k == "array" for k in kinds):
        return "array"
    if "dict" in kinds:
        return "dict?"
    if None in kinds:
        return None
    if "array" in kinds:
        return "array?"
    return None


def eval_expr(m, expr, ln, depth=0):
    if depth > 6:
        return None
    e = expr.strip()
    while e.startswith("(") and e.endswith(")"):
        # ganzer Ausdruck in Klammern?
        d = 0
        whole = True
        for i, c in enumerate(e):
            if c == "(":
                d += 1
            elif c == ")":
                d -= 1
                if d == 0 and i != len(e) - 1:
                    whole = False
                    break
        if not whole:
            break
        e = e[1:-1].strip()
    a = re.search(r"\bas\s+([\w\.\[\], ]+)$", e)
    if a:
        return norm_type(a.group(1))
    if e.startswith("["):
        return "array"
    if e.startswith("{"):
        return "dict"
    if re.fullmatch(r"-?\d+", e):
        return "scalar"
    if e[:1] in "\"'":
        return "scalar"
    # Ternär: X if C else Y
    t = re.match(r"^(.*?)\s+if\s+.*\s+else\s+(.*)$", e)
    if t:
        a1 = eval_expr(m, t.group(1), ln, depth + 1)
        a2 = eval_expr(m, t.group(2), ln, depth + 1)
        if a1 == a2:
            return a1
        if "dict" in (a1, a2):
            return "dict"
        if a1 == "array" or a2 == "array":
            return a1 if a2 == "array" else a2
        return None
    # Rechenausdruck auf oberster Ebene
    if split_top_chain(e) is None:
        d = 0
        q = None
        ops = []
        for i, c in enumerate(e):
            if q:
                if c == q:
                    q = None
                continue
            if c in "\"'":
                q = c
            elif c in "([{":
                d += 1
            elif c in ")]}":
                d -= 1
            elif d == 0 and e[i:i + 3] in (" + ", " - ", " * ", " / ", " % "):
                ops.append((i, e[i + 1]))
        if ops:
            if any(o[1] in "-*/%" for o in ops):
                return "scalar"
            return eval_expr(m, e[:ops[0][0]], ln, depth + 1)
    chain = split_top_chain(e)
    if not chain:
        return None
    cur = None      # Typ
    first = True
    for name, extra in chain:
        if first:
            first = False
            if extra and extra[0] == "paren":
                cur = eval_expr(m, extra[1], ln, depth + 1)
                continue
            if extra and extra[0] == "call":
                if name in ("range", "Array"):
                    cur = "array"
                    continue
                if re.match(r"Packed\w+Array", name):
                    cur = "array"
                    continue
                if name in ("str", "String") or name in SCALAR_CALLS:
                    cur = "scalar"
                    continue
                if name == "preload" or name == "load":
                    cur = "res"
                    continue
                cur = return_type(m.rel, name, depth)
                if cur is None and name[0].isupper() and name not in by_class:
                    cur = "scalar"  # Vector3(...) o. ä.
                continue
            found, t, src = lookup_local(m, name, ln, depth)
            if found:
                cur = t
                continue
            mt = member_of(m.rel, name, depth)
            if mt is not None:
                cur = mt[0]
                continue
            if name == "self":
                cur = "obj:self"
                continue
            if name in by_class:
                cur = "class:" + name
                continue
            if name in m.preloads:
                cur = "file:" + m.preloads[name]
                continue
            cur = None
            continue
        # Folgeglieder
        if name == "[]":
            lit = re.fullmatch(r"\"(\w+)\"", extra[1].strip())
            cur = literal_kind(lit.group(1)) if lit else None
            continue
        if extra and extra[0] == "call":
            if name in BUILTIN_ARR or name in ARRAY_CALLS:
                cur = "array"
                continue
            if name in SCALAR_CALLS:
                cur = "scalar"
                continue
            if name == "duplicate":
                continue
            if name in ("as_dict",):
                cur = "dict"
                continue
            if name == "get" or name == "get_or_add":
                # d.get(k, DEFAULT) -> Art des Standards
                args = extra[1]
                dm = re.search(r",\s*(\[|\{|Array\(|Packed\w+Array\()", args)
                lit = re.match(r"\s*\"(\w+)\"", args)
                if dm:
                    cur = "array" if dm.group(1)[0] != "{" else "dict"
                elif lit:
                    cur = literal_kind(lit.group(1))
                else:
                    cur = None
                continue
            if cur and cur.startswith("class:"):
                rel = class_rel(cur[6:])
                rt = func_of(rel, name) if rel else None
                cur = norm_type(rt[0]) if rt else None
                continue
            if cur and cur.startswith("file:"):
                rt = func_of(cur[5:], name)
                cur = norm_type(rt[0]) if rt else None
                continue
            if cur and cur.startswith("obj:"):
                tn = cur[4:]
                rel = class_rel(tn)
                if tn == "self":
                    rel = m.rel
                if rel:
                    rt = func_of(rel, name)
                    if rt:
                        cur = norm_type(rt[0])
                        continue
            kinds, _ = func_global(name)
            cur = collapse(kinds)
            continue
        # Feld
        if cur and (cur.startswith("class:") or cur.startswith("obj:") or cur.startswith("file:")):
            if cur.startswith("class:"):
                rel = class_rel(cur[6:])
            elif cur.startswith("file:"):
                rel = cur[5:]
            else:
                rel = m.rel if cur == "obj:self" else class_rel(cur[4:])
            if rel:
                mt = member_of(rel, name, depth)
                if mt is not None:
                    cur = mt[0]
                    continue
        kinds, _ = field_global(name, depth)
        cur = collapse(kinds)
    return cur


_lit_cache = {}


def literal_kind(key):
    """Was steht projektweit unter dem Literal-Schlüssel key? {"k": [..]} oder d["k"] = {..}"""
    if key in _lit_cache:
        return _lit_cache[key]
    _lit_cache[key] = None
    kinds = set()
    pat = re.compile(r"\"" + re.escape(key) + r"\"\]?\s*[:=]=?\s*([^\n,]{0,40})")
    for rel, m in mods.items():
        for x in pat.finditer(m.src):
            v = x.group(1).strip()
            if not v:
                continue
            if v[0] == "[" or v.startswith(("Array", "Packed")):
                kinds.add("array")
            elif v[0] == "{":
                kinds.add("dict")
            elif re.match(r"^-?\d", v) or v[0] in "\"'" or v.startswith(("true", "false", "str(", "int(", "float(", "Vector", "Color")):
                kinds.add("scalar")
            else:
                kinds.add(None)
    r = collapse(kinds) if kinds else None
    _lit_cache[key] = r
    return r


FOR_LINE = re.compile(r"^\s*for\s+(\w+)(?:\s*:\s*([\w\.\[\], ]+?))?\s+in\s+(.*)$")


def loop_expr(line):
    """EXPR bis zum Doppelpunkt der for-Kopfzeile, Klammern beachtet. Rest = einzeiliger Rumpf."""
    m = FOR_LINE.match(line)
    if not m:
        return None
    rest = m.group(3)
    d = 0
    q = None
    i = 0
    while i < len(rest):
        c = rest[i]
        if q:
            if c == chr(92):
                i += 1
            elif c == q:
                q = None
        elif c in "\"'":
            q = c
        elif c in "([{":
            d += 1
        elif c in ")]}":
            d -= 1
        elif c == ":" and d == 0:
            return m.group(1), m.group(2), rest[:i].strip(), rest[i + 1:].strip()
        i += 1
    return m.group(1), m.group(2), rest.strip(), None


rows = []
tally = collections.Counter()
for rel, m in mods.items():
    for i, raw in enumerate(m.lines):
        line = strip_comment(raw).rstrip()
        if not re.match(r"^\s*for\s", line):
            continue
        r = loop_expr(line)
        if not r:
            tally["unparsed"] += 1
            rows.append({"file": rel, "line": i + 1, "kind": "unparsed", "code": raw.strip()})
            continue
        var, vtype, expr, tail = r
        if re.search(r"\.(keys|values)\(\)\s*$", expr):
            kind = "array"
        else:
            kind = eval_expr(m, expr, i + 1)
        kk = kind if kind in ("array", "dict", "dict?", "array?", "scalar") else ("unknown" if kind is None else "obj")
        tally[kk] += 1
        rows.append({"file": rel, "line": i + 1, "kind": kk, "raw": kind, "var": var, "vtype": vtype, "expr": expr, "code": raw.strip()[:170]})
json.dump(rows, open(OUT, "w", encoding="utf-8"), ensure_ascii=False, indent=0)
print(tally, "gesamt", sum(tally.values()))
for k in ("dict", "dict?", "array?", "obj", "scalar", "unknown"):
    c = collections.Counter(r["expr"].split("(")[0][:40] for r in rows if r["kind"] == k)
    print("==", k, sum(c.values()), c.most_common(40))
