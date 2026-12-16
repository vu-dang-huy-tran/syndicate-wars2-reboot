"""guard_whiles.py <projektkopie> – baut in JEDE while-Schleife der GDScripts einer PROJEKTKOPIE einen Zähler ein (2026-11-02).
Zählt je Bild über alle Schleifen (scripts/hang_guard_tmp.gd, per preload – eigene Hilfsfunktion je Datei findet GDScript in inneren Klassen nicht); alle 3 Mio. Durchläufe in einem Bild kommt push_warning mit Stelle und GDScript-Backtrace.
So zeigt ein hängendes Spiel die Schleife, ohne dass ein Debugger dranhängt. Nie im echten Projekt laufen lassen."""
import os, re, shutil, sys

ROOT = sys.argv[1]
if os.path.abspath(ROOT).replace("\\", "/").lower().endswith("documents/syndicate-wars-2"):
    sys.exit("nur in einer Kopie")
WHILE = re.compile(r"^(\s*)(?:while|for)\b.*:\s*(#.*)?$")
total = files = skipped = 0
for dp, dirs, fs in os.walk(ROOT):
    rel = os.path.relpath(dp, ROOT).replace("\\", "/")
    if rel.split("/")[0] in (".godot", "backups", "addons", "assets", "audio", "missions", "tools"):
        dirs[:] = []
        continue
    for f in fs:
        if not f.endswith(".gd"):
            continue
        p = os.path.join(dp, f)
        src = open(p, encoding="utf-8", newline="").read()
        nl = "\r\n" if "\r\n" in src else "\n"
        lines = src.split(nl)
        out, n = [], 0
        for i, line in enumerate(lines):
            out.append(line)
            m = WHILE.match(line)
            if not m:
                continue
            j = i + 1
            while j < len(lines) and (not lines[j].strip() or lines[j].lstrip().startswith("#")):
                j += 1
            if j >= len(lines):
                skipped += 1
                continue
            indent = lines[j][:len(lines[j]) - len(lines[j].lstrip())]
            if len(indent) <= len(m.group(1)):
                skipped += 1
                continue
            out.append('%spreload("res://scripts/hang_guard_tmp.gd").t("%s:%d")' % (indent, os.path.relpath(p, ROOT).replace("\\", "/"), i + 1))
            n += 1
        if not n:
            continue
        open(p, "w", encoding="utf-8", newline="").write(nl.join(out))
        total += n
        files += 1
shutil.copy(os.path.join(os.path.dirname(os.path.abspath(__file__)), "hang_guard_tmp.gd"), os.path.join(ROOT, "scripts", "hang_guard_tmp.gd"))
print("Schleifen", total, "Dateien", files, "übersprungen", skipped)
