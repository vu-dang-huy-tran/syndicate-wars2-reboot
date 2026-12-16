#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""rules_check.py – Wächter „ONE RULESET“. EIN REGELWERK (E-R) (2026-11-23), Vertrag scratchpad er/VERTRAG.md 8.

Grundsatz der Nutzer: Einzelspieler- und Mehrspieler-Mechaniken sind GLEICH. Spielregeln fragen höchstens nach MODUS, SEITE und
FIGURENART – nie nach Mensch/Computer, Netz/lokal, Host/Mitspieler. Dieses Skript prüft den Code darauf (nur lesen, nur
Standardbibliothek, < 2 s):

  1. VERBOTENE WÖRTER (Tabelle WORDS / HUMAN_WORDS, Regex mit Wortgrenzen) in jeder Codezeile jeder *.gd unter der Projektwurzel
     (ohne .godot, addons, backups, tools, assets, docs). Mensch/CPU-Wörter sind NUR in HUMAN_OK_FILES erlaubt, sonst immer FEHLER.
  2. FREILISTE: ganze Dateien (WHOLE_FILES: Replikation, Lobby, HUD-Anzeige, Puppen-Technik) dürfen die Netzwörter tragen; jede
     andere Datei nur je Eintrag in tools/rules_freelist.txt – Zeilen  datei|funktion|wort|max|kürzel|grund  (Kürzel Z, A, W, WO;
     wort = ein Name aus WORDS, auch der Regex selbst wird angenommen). Erlaubt, solange die Zahl dieses Worts in dieser Funktion
     ≤ max ist; jeder andere Treffer ist ein FEHLER. Fehlt die Datei: FAIL mit Hinweis.
  3. TEXTE: die vier Regel-Dateien gibt es, die drei alten Versus-Dateien nicht; in KEINER *.gd (auch nicht in der Freiliste)
     stehen in Codezeilen die alten Pfade, die alten Sperrtexte, _vs_cooldown, vs_keep_field_wall, versus.rules., versus ==/!= null,
     MACE_OWN_FACTOR, RECAP_WINDOW_MS (Tabelle BANNED_TEXT).
  4. modes.gd hat die Zeilen campaign/free_roam/elimination mit allen Schlüsseln (MODES_KEYS); followers/domes/time_bubbles/sentries
     lesen ihre Weltdeckel aus GameRules.*_WORLD bzw. SENTRY_PER_AGENT (const-Zeilen, CAP_CONSTS).

Codezeile und Funktion GENAU wie scratchpad er/_scan/scan_er.py: Zeile = strip(); beginnt sie mit '#', ist sie Kommentar; sonst
wird der Rest ab ' #' abgeschnitten. Funktion = Name der letzten Zeile 'func'/'static func' darüber (auch eingerückt), davor
'<top>' (Variablen nach einer Funktion zählen also zu ihr – wie im Scan, darum passen Scan und Freiliste zusammen).

Aufruf:  python -I tools/rules_check.py <projektwurzel> [-v] [--vorschlag]
Ausgabe: ONE RULESET OK (<n> Dateien, <m> Freilisten-Treffer)  → Exit 0
         ONE RULESET FAIL + je Fehler „Datei:Funktion:Zeile Wort“ → Exit 1
  -v           zusätzlich Freilisten-Zeilen ohne Treffer und die Zahl der erlaubten Treffer je Art
  --vorschlag  nur lesen und ausgeben: je (datei, funktion, wort) außerhalb der ganzen Dateien die heutige Zahl als
               Freilisten-Vorschlag  datei|funktion|wort|zahl||  (Kürzel und Grund trägt die Integration nach VERTRAG 3 ein –
               ein neuer Treffer wird nie durch eine neue Zeile „geheilt“). Exit 0.
"""
import os
import re
import sys

SKIP_DIRS = ('.godot', 'addons', 'backups', 'tools', 'assets', 'docs')   # wie scan_er.py (Präfix des relativen Ordners)
FREELIST = 'tools/rules_freelist.txt'
KINDS = ('Z', 'A', 'W', 'WO')

# 1. Verbotene Wörter in Spielregeln (Name, Regex, Vorfilter-Texte) – Netz/Rolle/Modus-Kennwort. Der Vorfilter (ein Text, der in
#    jedem Treffer steckt) hält den Lauf unter 2 s: der Regex läuft nur auf Zeilen, die ihn enthalten.
WORDS = [
    ('net_game', r'\bnet_game\b', ('net_game',)),
    ('net_mode', r'\bnet_mode\b', ('net_mode',)),
    ('net_client', r'\bnet_client\b', ('net_client',)),
    ('net_match', r'\bnet_match\b', ('net_match',)),
    ('is_host', r'\bis_host\b', ('is_host',)),
    ('is_server', r'\bis_server\b', ('is_server',)),
    ('multiplayer.', r'\bmultiplayer\.', ('multiplayer.',)),
    ('get_unique_id', r'\bget_unique_id\b', ('get_unique_id',)),
    ('LOCAL_PLAYER', r'\bLOCAL_PLAYER\b', ('LOCAL_PLAYER',)),
    ('=="versus"', r'[!=]=\s*"versus"', ('"versus"',)),
    ('=="coop"', r'[!=]=\s*"coop"', ('"coop"',)),
    ('versus_calm', r'\bversus_calm\b', ('versus_calm',)),
    ('versus_caches', r'\bversus_caches\b', ('versus_caches',)),
    ('versus_game', r'\bversus_game\b', ('versus_game',)),
    ('versus_fog', r'\bversus_fog\b', ('versus_fog',)),
    ('VersusRules', r'\bVersusRules\b', ('VersusRules',)),
    ('versus_rules.gd', r'versus_rules\.gd', ('versus_rules.gd',)),
    ('versus_combat.gd', r'versus_combat\.gd', ('versus_combat.gd',)),
    ('versus_marks.gd', r'versus_marks\.gd', ('versus_marks.gd',)),
    ('net_local', r'\bnet_local\b', ('net_local',)),
]
# … Mensch/Computer: nur in HUMAN_OK_FILES, sonst IMMER Fehler (keine Freiliste)
HUMAN_WORDS = [
    ('is_cpu', r'\bis_cpu\b', ('is_cpu',)),
    ('is_bot', r'\bis_bot\b', ('is_bot',)),
    ('is_human', r'\bis_human\b', ('is_human',)),
    ('"CPU"', r'"CPU"', ('"CPU"',)),
    ('"HUMAN"', r'"HUMAN"', ('"HUMAN"',)),
    ('=="cpu/human"', r'[!=]=\s*"(?:cpu|human)"', ('"cpu"', '"human"')),
]
HUMAN_OK_FILES = {'scripts/net/net_session.gd', 'scripts/ui/net_lobby.gd', 'scripts/ui/net_menu.gd', 'scripts/ui/main_menu.gd'}

# 2. Ganze Dateien in der Freiliste (Netzwörter erlaubt): Replikation, Lobby, HUD-Anzeige, Puppen-Technik
WHOLE_FILES = {
    'scripts/net/replication_host.gd', 'scripts/net/replication_client.gd', 'scripts/net/net_snapshot.gd',
    'scripts/net/net_codec.gd', 'scripts/net/net_events.gd', 'scripts/net/event_host.gd', 'scripts/net/event_client.gd',
    'scripts/net/net_session.gd', 'scripts/net/net_maps.gd', 'scripts/net/net_wallets.gd', 'scripts/net/match_log.gd',
    'scripts/net/mp_tuning.gd', 'scripts/ui/net_hud.gd', 'scripts/ui/net_lobby.gd', 'scripts/ui/net_menu.gd',
}

# 3. Texte
MUST_EXIST = ['scripts/data/game_rules.gd', 'scripts/data/modes.gd', 'scripts/combat/combat_rules.gd', 'scripts/ui/combat_marks.gd']
MUST_NOT_EXIST = ['scripts/data/versus_rules.gd', 'scripts/net/versus_combat.gd', 'scripts/ui/versus_marks.gd']
BANNED_TEXT = [
    ('res://scripts/data/versus_rules.gd', r'res://scripts/data/versus_rules\.gd', ('versus_rules.gd',)),
    ('res://scripts/net/versus_combat.gd', r'res://scripts/net/versus_combat\.gd', ('versus_combat.gd',)),
    ('res://scripts/ui/versus_marks.gd', r'res://scripts/ui/versus_marks\.gd', ('versus_marks.gd',)),
    ('IS LOCKED IN VERSUS', r'IS LOCKED IN VERSUS', ('IS LOCKED IN VERSUS',)),
    ('VERSUS USES MATCH CREDITS', r'VERSUS USES MATCH CREDITS', ('VERSUS USES MATCH CREDITS',)),
    ('_vs_cooldown', r'(?<![\w.])_vs_cooldown\b', ('_vs_cooldown',)),
    ('vs_keep_field_wall', r'\bvs_keep_field_wall\b', ('vs_keep_field_wall',)),
    ('versus.rules.', r'(?<![\w.])versus\.rules\.', ('versus.rules.',)),
    ('versus ==/!= null', r'(?<![\w.])versus\s*[!=]=\s*null', ('null',)),
    ('MACE_OWN_FACTOR', r'\bMACE_OWN_FACTOR\b', ('MACE_OWN_FACTOR',)),
    ('RECAP_WINDOW_MS', r'\bRECAP_WINDOW_MS\b', ('RECAP_WINDOW_MS',)),
]

# 4. modes.gd und Weltdeckel
MODES_FILE = 'scripts/data/modes.gd'
# ONSLAUGHT (2026-11-24), Vertrag scratchpad onslaught/VERTRAG.md 9/11: vierte Zeile (Wellenmodus) mit allen MODES_KEYS
MODES_ROWS = [('CAMPAIGN', 'campaign'), ('FREE_ROAM', 'free_roam'), ('ELIMINATION', 'elimination'), ('ONSLAUGHT', 'onslaught')]
MODES_KEYS = ['title', 'hq', 'jobs', 'lab', 'pawnshop', 'floor_finds', 'deny_devices', 'deny_verbs', 'kit', 'ammo_caps',
              'cache_skip', 'cache_max', 'police', 'police_pick', 'penalties', 'fail_goals', 'mission_end', 'free_roam_rules', 'fog',
              # E4a (2026-11-23), Vertrag E4 11: neue Modus-Spalten (Posten, Stadt-Fraktion, Lobby-Wahl, H2 Schattenwache, H3 Mäntel) –
              # fehlt eine in CAMPAIGN/FREE ROAM, gäbe es im Einzelspieler einen Laufzeitfehler
              'lookouts', 'city_factions', 'factions_pick', 'city_pick', 'shadow_wake', 'coat_park',
              # PAKET BTS (2026-11-24): S2 Ruhekreis an den Startplätzen (m) und M2 Fahndung an/aus ("on"/"off") – jede Zeile trägt beide
              'start_calm_m', 'notoriety']
CAP_CONSTS = [
    ('scripts/characters/followers.gd', 'MAX_FOLLOWERS', 'FOLLOWERS_WORLD'),
    ('scripts/combat/domes.gd', 'MAX_DOMES', 'DOMES_WORLD'),
    ('scripts/combat/time_bubbles.gd', 'MAX_BUBBLES', 'BUBBLES_WORLD'),
    ('scripts/combat/sentries.gd', 'MAX_SENTRIES', 'SENTRIES_WORLD'),
    ('scripts/combat/sentries.gd', 'MAX_PER_OWNER', 'SENTRY_PER_AGENT'),
]

FUNC = re.compile(r'^\s*(static\s+)?func\s+([A-Za-z0-9_]+)')   # wie scan_er.py


def _compiled(table):
    """[(Name, Regex kompiliert, Vorfilter-Texte)]"""
    return [(name, re.compile(rx), lits) for name, rx, lits in table]


C_WORDS = _compiled(WORDS)
C_HUMAN = _compiled(HUMAN_WORDS)
C_BANNED = _compiled(BANNED_TEXT)
NAME_BY_ALIAS = {}
for _name, _rx, _lits in WORDS:
    NAME_BY_ALIAS[_name] = _name
    NAME_BY_ALIAS[_rx] = _name


def _present(table, text):
    """Die Einträge der Tabelle, deren Vorfilter-Text in text vorkommt (je Datei einmal)."""
    return [e for e in table if any(lit in text for lit in e[2])]


def _matches(present, code):
    """Name je Treffer in einer Codezeile – der Regex läuft nur, wenn ein Vorfilter-Text in der Zeile steht."""
    for name, rx, lits in present:
        if any(lit in code for lit in lits):
            for _m in rx.finditer(code):
                yield name


def gd_files(root):
    """Relative Pfade (mit /) aller geprüften *.gd, sortiert."""
    out = []
    for dp, dn, fn in os.walk(root):
        rel_dp = os.path.relpath(dp, root).replace(os.sep, '/')
        if rel_dp.startswith(SKIP_DIRS):
            dn[:] = []
            continue
        for f in fn:
            if f.endswith('.gd'):
                out.append(os.path.relpath(os.path.join(dp, f), root).replace(os.sep, '/'))
    out.sort()
    return out


def code_lines(text):
    """(Zeilennummer, Funktion, Code) je Codezeile – Kommentar- und Funktionsregel wie scan_er.py."""
    cur = '<top>'
    for i, ln in enumerate(text.split('\n'), 1):
        m = FUNC.match(ln)
        if m:
            cur = m.group(2)
        s = ln.strip()
        if not s or s.startswith('#'):
            continue
        code = s.split(' #')[0] if ' #' in s else s
        yield i, cur, code


def read_text(path):
    with open(path, encoding='utf-8', errors='replace') as f:
        return f.read()


def read_freelist(root, errors):
    """{(datei, funktion, wort): max}; None = Datei fehlt. Kaputte Zeilen sind Fehler."""
    path = os.path.join(root, FREELIST)
    if not os.path.isfile(path):
        return None
    entries = {}
    for n, raw in enumerate(read_text(path).split('\n'), 1):
        line = raw.strip()
        if not line or line.startswith('#'):
            continue
        parts = [p.strip() for p in line.split('|', 5)]
        if len(parts) < 6:
            errors.append('%s:-:%d kaputte Zeile (erwartet datei|funktion|wort|max|kürzel|grund)' % (FREELIST, n))
            continue
        datei, funktion, wort, mx, kuerzel, grund = parts
        name = NAME_BY_ALIAS.get(wort)
        if name is None:
            errors.append('%s:-:%d unbekanntes Wort %s (Namen: %s)' % (FREELIST, n, wort, ', '.join(e[0] for e in WORDS)))
            continue
        if not re.fullmatch(r'\d+', mx):
            errors.append('%s:-:%d max ist keine Zahl: %s' % (FREELIST, n, mx))
            continue
        if kuerzel not in KINDS:
            errors.append('%s:-:%d Kürzel %s (erlaubt: %s)' % (FREELIST, n, kuerzel, ', '.join(KINDS)))
            continue
        if not grund:
            errors.append('%s:-:%d ohne Grund' % (FREELIST, n))
            continue
        if datei in WHOLE_FILES:
            errors.append('%s:-:%d %s steht schon ganz in der Freiliste' % (FREELIST, n, datei))
            continue
        key = (datei, funktion, name)
        if key in entries:
            errors.append('%s:-:%d doppelt: %s|%s|%s' % (FREELIST, n, datei, funktion, name))
            continue
        entries[key] = int(mx)
    return entries


def block_after(text, start):
    """Inhalt zwischen der '{' ab start und der passenden '}' (Strings und #-Kommentare übersprungen) und die Startzeile."""
    i = text.find('{', start)
    if i < 0:
        return None, 0
    depth, j, n = 0, i, len(text)
    quote = ''
    while j < n:
        c = text[j]
        if quote:
            if c == '\\':
                j += 2
                continue
            if c == quote:
                quote = ''
        elif c == '"' or c == "'":
            quote = c
        elif c == '#':
            k = text.find('\n', j)
            j = n if k < 0 else k
            continue
        elif c == '{':
            depth += 1
        elif c == '}':
            depth -= 1
            if depth == 0:
                return text[i + 1:j], text.count('\n', 0, i) + 1
        j += 1
    return None, 0


def top_keys(block):
    """Schlüssel "x": auf der obersten Ebene eines Dictionary-Inhalts."""
    keys, depth, quote, j, n = set(), 0, '', 0, len(block)
    while j < n:
        c = block[j]
        if quote:
            if c == '\\':
                j += 2
                continue
            if c == quote:
                quote = ''
            j += 1
            continue
        if c == '#':
            k = block.find('\n', j)
            j = n if k < 0 else k
            continue
        if c in '{[(':
            depth += 1
        elif c in '}])':
            depth -= 1
        elif c == '"' and depth == 0:
            m = re.match(r'"([A-Za-z0-9_]+)"\s*:', block[j:])
            if m:
                keys.add(m.group(1))
                j += m.end()
                continue
            quote = c
        elif c == '"' or c == "'":
            quote = c
        j += 1
    return keys


def check_modes(root, errors):
    path = os.path.join(root, MODES_FILE)
    if not os.path.isfile(path):
        return   # fehlt schon unter 3
    text = read_text(path)
    m = re.search(r'^const\s+ROWS\s*(?::\s*\w+\s*)?:?=\s*\{', text, re.M)
    if not m:
        errors.append('%s:<top>:0 const ROWS fehlt' % MODES_FILE)
        return
    rows, row_line = block_after(text, m.start())
    if rows is None:
        errors.append('%s:<top>:%d ROWS ohne schließende Klammer' % (MODES_FILE, text.count('\n', 0, m.start()) + 1))
        return
    for const, value in MODES_ROWS:
        if not re.search(r'^const\s+%s\s*(?::\s*String\s*)?:?=\s*"%s"' % (const, value), text, re.M):
            errors.append('%s:<top>:0 const %s := "%s" fehlt' % (MODES_FILE, const, value))
        r = re.search(r'(?:^|[\s,{])(?:%s|"%s")\s*:\s*\{' % (const, value), rows)
        if not r:
            errors.append('%s:ROWS:%d Zeile %s fehlt' % (MODES_FILE, row_line, value))
            continue
        body, line = block_after(rows, r.end() - 1)
        if body is None:
            errors.append('%s:ROWS:%d Zeile %s ohne schließende Klammer' % (MODES_FILE, row_line, value))
            continue
        have = top_keys(body)
        for key in MODES_KEYS:
            if key not in have:
                errors.append('%s:ROWS:%d %s ohne Schlüssel "%s"' % (MODES_FILE, row_line + line - 1, value, key))


def check_caps(root, errors):
    for rel, const, src in CAP_CONSTS:
        path = os.path.join(root, rel)
        if not os.path.isfile(path):
            errors.append('%s:<top>:0 Datei fehlt (const %s := GameRules.%s)' % (rel, const, src))
            continue
        rx = re.compile(r'^const\s+%s\s*(?::\s*\w+\s*)?:?=\s*GameRules\.%s\b' % (const, src))
        line_of, ok = 0, False
        for i, fn, code in code_lines(read_text(path)):
            if re.match(r'const\s+%s\b' % const, code):
                line_of = i
                ok = ok or bool(rx.match(code))
        if not ok:
            errors.append('%s:<top>:%d const %s liest nicht GameRules.%s' % (rel, line_of, const, src))


def main(argv):
    try:
        sys.stdout.reconfigure(encoding='utf-8', errors='replace')   # Meldungen mit · – ä ö ü ß (Git-Bash/mintty: UTF-8)
    except (AttributeError, ValueError):
        pass
    args = [a for a in argv[1:] if not a.startswith('-')]
    verbose = '-v' in argv[1:]
    propose = '--vorschlag' in argv[1:]
    if not args:
        print('Aufruf: python -I tools/rules_check.py <projektwurzel> [-v] [--vorschlag]')
        return 1
    root = args[0]
    if not os.path.isdir(root):
        print('ONE RULESET FAIL')
        print('%s: keine Projektwurzel' % root)
        return 1
    errors = []
    files = gd_files(root)
    hits = {}          # (datei, funktion, wort) -> [Zeilen]
    allowed = {'whole': 0, 'list': 0, 'human_ok': 0}
    for rel in files:
        text = read_text(os.path.join(root, rel))
        whole = rel in WHOLE_FILES
        human_ok = rel in HUMAN_OK_FILES
        p_banned = _present(C_BANNED, text)
        p_human = _present(C_HUMAN, text)
        p_words = _present(C_WORDS, text)
        if not (p_banned or p_human or p_words):
            continue
        for i, fn, code in code_lines(text):
            for name in _matches(p_banned, code):
                errors.append('%s:%s:%d %s' % (rel, fn, i, name))
            for name in _matches(p_human, code):
                if human_ok:
                    allowed['human_ok'] += 1
                else:
                    errors.append('%s:%s:%d %s (Mensch/CPU: nur in Lobby/Sitzung/Menü)' % (rel, fn, i, name))
            for name in _matches(p_words, code):
                if whole:
                    allowed['whole'] += 1
                    continue
                hits.setdefault((rel, fn, name), []).append(i)
    if propose:
        for key in sorted(hits.keys()):
            print('%s|%s|%s|%d||' % (key[0], key[1], key[2], len(hits[key])))
        return 0
    entries = read_freelist(root, errors)
    if entries is None:
        errors.append('%s:-:0 fehlt – die Integration erzeugt sie aus einem frischen Scan (VERTRAG 8.2; Vorschlag: --vorschlag)'
                      % FREELIST)
        entries = {}
    for key in sorted(hits.keys()):
        lines = hits[key]
        mx = entries.get(key)
        if mx is not None and len(lines) <= mx:
            allowed['list'] += len(lines)
            continue
        why = '' if mx is None else ' (%d > max %d)' % (len(lines), mx)
        for ln in lines:
            errors.append('%s:%s:%d %s%s' % (key[0], key[1], ln, key[2], why))
    for rel in MUST_EXIST:
        if not os.path.isfile(os.path.join(root, rel)):
            errors.append('%s:<top>:0 Datei fehlt' % rel)
    for rel in MUST_NOT_EXIST:
        if os.path.exists(os.path.join(root, rel)):
            errors.append('%s:<top>:0 Datei gibt es noch' % rel)
    check_modes(root, errors)
    check_caps(root, errors)
    total = allowed['whole'] + allowed['list'] + allowed['human_ok']
    if errors:
        print('ONE RULESET FAIL')
        for e in errors:
            print(e)
        print('(%d Fehler · %d Dateien · %d Freilisten-Treffer)' % (len(errors), len(files), total))
    else:
        print('ONE RULESET OK (%d Dateien, %d Freilisten-Treffer)' % (len(files), total))
    if verbose:
        print('erlaubt: ganze Dateien %d, Freiliste %d, Mensch/CPU in Lobby/Sitzung/Menü %d'
              % (allowed['whole'], allowed['list'], allowed['human_ok']))
        for key in sorted(entries.keys()):
            if key not in hits:
                print('Hinweis: Freilisten-Zeile ohne Treffer: %s|%s|%s' % key)
    return 1 if errors else 0


if __name__ == '__main__':
    try:
        sys.exit(main(sys.argv))
    except Exception as exc:   # nie mit Spur abstürzen – der Aufrufer liest nur OK/FAIL
        print('ONE RULESET FAIL')
        print('rules_check.py: interner Fehler %s: %s' % (type(exc).__name__, exc))
        sys.exit(1)
