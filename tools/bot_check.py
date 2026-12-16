#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""bot_check.py – Wächter „AI HONESTY“. VS PC 1.0 (E3) (2026-11-23), Vertrag scratchpad e3/VERTRAG.md 14 (Regeln B1–B10).

Grundsatz der Nutzer: Die Computergegner sind Spieler ohne Bildschirm – sie sehen nur, was ihr Team sieht (Teamnebel, Reaktionsverzug),
handeln nur über Commands.execute und bekommen KEINE Sonderregeln, Sonderwerte oder Sonderinformationen (IMPOSSIBLE schummelt nie).
Dieses Skript prüft den Code darauf – nur lesen, nur Standardbibliothek, kein Import von Projektdateien, < 2 s:

  Entscheider = scripts/ai/*.gd ohne map_reader.gd und tac_graph.gd (Kartendaten).
  B1   Entscheider außer bot_sense.gd: Squads. nur hostile( same_side( team_of( player_of( team_of_player( side_count(, NetIds. nur of(;
       verboten hostile_agents, fog_hidden, hidden_ids, visible_since, obj_hidden, net_fog, all_agents(, _hidden, team_agents(,
       squads_of_team(, squad_of_player(, local_squad(, squad_of(, mates_of(, remote_players, followers, .awake, notoriety,
       get_nodes_in_group(, get_tree(, get_viewport(, camera, views, match_log, combat., combat_rules, _crowd, props., interiors.;
       MatchVersus nur in bot_director.gd; Commands. nur Commands.execute( (Director zusätzlich Commands.fog_rejects(), E4a: bot_hand.gd
       zusätzlich Commands.last_counted( – Spiegel des Ratenzählers, Vertrag E4a 2 (6)); .get("_ / .call("_
  B1b  ganz scripts/ai/ außer bot_self.gd: keine Felder health, max_health, stamina, ammo, inventory, carried_weapons, damage_taken_mult
  B2   Entscheider außer bot_sense.gd: keine Signalnamen shots_fired, hit_recorded, lock_changed, warned, grenade_thrown, kill_feed,
       kill_feed_seat, ping_shown (Wortgrenzen – _warned_ids ist erlaubt)
  B3   ganz scripts/ai/: keine Steuerung vorbei an Commands (move_to(, hop_to(, .park(, unpark(, Lagen-Zuweisungen, set_fog_hidden, …)
  B4   ganz scripts/ai/: kein globaler Zufall (randf( randi( randf_range( randi_range( randfn( seed( als freie Funktion, randomize(,
       .shuffle(, .pick_random(, ctx.rng); RandomNumberGenerator.new( nur in bot_director.gd. LESART: rng.randf() & Co. auf dem
       eigenen RandomNumberGenerator sind erlaubt (Vertrag 2.4: jede CPU-Entscheidung zieht aus dem RNG ihres Platzes) – verboten sind
       nur die globalen Aufrufe, darum hier „nicht nach . oder einem Namenszeichen“ statt \\b.
  B5   ganzes Projekt (ohne tools/backups/addons/.godot): ["']bot["'] nur in main.gd, match_versus.gd, match_log.gd, mission_hud.gd,
       net_session.gd, net_lobby.gd, net_menu.gd, main_menu.gd, scripts/ai/bot_director.gd
  B6   ganzes Projekt: kein preload("res://scripts/ai/; load bzw. Pfadtexte "res://scripts/ai/ außerhalb scripts/ai/ nur in main.gd
  B7   mp_tuning.gd, Block „VS PC 1.0 (E3)“: ganze Schlüssel von BOT_BASE/BOT_LEVELS/BOT_FIXED/BOT_PERF nicht GLEICH hp, health, damage,
       hit, see, sight, range, spread, accuracy, aimbot, reveal, xray, cheat (Werte werden nicht gelesen); je Stufe (BOT_BASE + Abweichung)
       react_s ≥ 0,35, react_floor_s ≥ 0,35, react_jitter ≤ 0,2, apm_mean ≤ 2,5, apm_peak2 ≤ 5, head_mu ≤ 1,42, Kopfquote
       P(N(head_mu, head_sigma) ≥ 1,44) ≤ 0,44 (math.erf), stance_push < 0,6, pay = BOT_PAY, elo = LEVEL_ELO; alle vier Stufen da
  B8   commands.gd: in _check eine Codezeile mit fog_hidden (über _fog_gate), ≥ 2 Zuweisungen aim.walker = null, Zählung _fog_rej;
       static func set_fog_gate und static func fog_rejects; match_versus.gd enthält set_fog_gate(self)
  B9   Entscheider außer bot_director.gd: kein get_parent( get_children( get_node( get_node_or_null( find_child( net_start, kein Text
       BotTeam_ / Bot_P, keine Aufrufe report( probe( log_rows( plan_log( (eine Definition „func probe(“ ist kein Aufruf); bot_sense.gd
       darf get_node_or_null("MatchVersus")
  B10  Entscheider außer bot_sense.gd: kein \\bfoes\\( und kein _foes – Feindsicht nur über foes_for(

E4a (2026-11-23), Vertrag scratchpad e4/VERTRAG.md 11 (Trupp KARTE) – jeder gegen jeden, Stadt, HANDICAP:
  B11  FFA-Ehrlichkeit: ganz scripts/ai/ keine Wörter seat_tag, summary(, vspc_, is_local, local_player, remote_players (außer
       bot_sense.gd, E3); Entscheider außer bot_director.gd ohne _start/start_dict (START liest nur der Director); in bot_director.gd
       lesen "style"/"faction" (.get("…") bzw. ["…"]) nur Funktionen, die zugleich nach has("bot") filtern (die Funktion, die die
       CPU-Plätze sammelt); in bot_sense.gd setzt foes_for() keinen Schlüssel "level", "cpu", "style", "seat", "lag_ms"
  B12  func fights( nur in bot_sense.gd; dort in fights() und _on_kill_seat() kein foe_node(, kein global_position, kein "dist";
       Entscheider außer bot_sense.gd rufen fights( nur über die Sinne (Empfänger mit „sense“ im Namen, auch call("fights"))
  B13  Stadt: Entscheider rufen public_of(/danger_of( nur über graph/infl/sense (Empfängername enthält graph, infl oder sense; auch
       call/has_method("…")); ohne Empfänger nur, wenn die Datei die Funktion selbst definiert. .awake, _crowd, notoriety: B1 gilt.
  B14  Entscheider: kein faction_of(, kein look_faction_of(, kein faction_of_player(, PlayerFaction. nur ENEMIES/ALLIES (Fraktion fremder Seiten fragt
       niemand; die eigene Platz-Fraktion gibt der Director weiter)
  B15  ganz scripts/ai/: kein Wort handicap (Groß/klein egal); mp_tuning.gd BOT_BASE/BOT_LEVELS ohne Schlüssel health/agents
       (HANDICAP ist ein sichtbarer Platzwert, nie ein Stufenwert). B7 erweitert: die E4a-Schlüssel stehen IN BOT_FIXED des
       E3-Blocks (genau eine const BOT_FIXED, keine Zweittabelle BOT_FIXED_*/BOT_LEVELS_*), Seitendeckel side_apm_cap ≤ 2,5,
       side_peak_cap ≤ 5, peak_floor ≤ 2.

MP-PRÜFUNG (2026-11-30) – Lücken geschlossen (keine neuen Regelnamen, die Regeln oben gelten weiter):
  Text-Aufrufe  B3/B9/B10/B12/B13 gelten auch für Methodennamen als Text: x.call("m"/callv("m"/call_deferred("m" (Empfänger auch
       „(x as Object)“) und die Hilfen, die ihr Objekt per callv/call mit einem Parameter-Namen rufen (squad_lead/squad_drills
       _arr(obj, "m", …)/_dict(obj, "m", …), je Datei erkannt; _arr/_dict immer). Empfänger = erstes Argument der Hilfe.
  B1   zusätzlich (Entscheider MIT bot_sense.gd): net_match, get_main_loop, current_scene (Wege an der Szene vorbei zur Partie)
  B1b  zusätzlich: Feld "hp" (Wertung main.net_match.score() / MatchVersus.score(): .get("hp" / ["hp"] / .has("hp" / .hp) – nur
       bot_sense.gd hp_of() (nur das EIGENE Team) liest es
  B10  zusätzlich: kein foe_node(…)-Ergebnis in einem Feld (Klassenvariable) – direkt, über weakref() oder über eine lokale Variable
       (x = node, x[k] = node, x.append(node) …); Lage/Eigenschaften davon (node.global_position) bleiben erlaubt

Codezeile wie tools/rules_check.py: Zeile = strip(); beginnt sie mit '#', ist sie Kommentar; sonst wird der Rest ab ' #' abgeschnitten.
Wörter mit Wortgrenzen \\b…\\b, _hidden und Muster mit '(' als Teilwort (Vertrag 14).

Aufruf:  python -I -B tools/bot_check.py <projektwurzel> [-v]
Ausgabe: AI HONESTY OK (<n> Dateien in scripts/ai, <m> Regeln)  → Exit 0
         AI HONESTY FAIL + je Fund „Datei:Zeile Regel …“          → Exit 1
  -v     zusätzlich je Regel die Zahl der geprüften Dateien und die Stufenwerte aus B7
"""
import math
import os
import re
import sys

AI_DIR = 'scripts/ai'
DATA_FILES = ('map_reader.gd', 'tac_graph.gd')          # Kartendaten, keine Entscheider
SKIP_DIRS = ('.godot', 'addons', 'backups', 'tools')     # B5/B6: ganzes Projekt ohne diese Ordner (Vertrag 14)
TUNING = 'scripts/net/mp_tuning.gd'
COMMANDS = 'scripts/net/commands.gd'
MATCH_VERSUS = 'scripts/net/match_versus.gd'
BLOCK_MARK = 'VS PC 1.0 (E3)'
LEVELS = ('easy', 'medium', 'hard', 'impossible')
RULES = ('B1', 'B1b', 'B2', 'B3', 'B4', 'B5', 'B6', 'B7', 'B8', 'B9', 'B10',
         'B11', 'B12', 'B13', 'B14', 'B15')   # E4a (2026-11-23), Vertrag E4 11

# --- B1 ---
SQUADS_OK = {'hostile', 'same_side', 'team_of', 'player_of', 'team_of_player', 'side_count'}
NETIDS_OK = {'of'}
B1_WORDS = ['hostile_agents', 'fog_hidden', 'hidden_ids', 'visible_since', 'obj_hidden', 'net_fog', 'remote_players', 'followers',
            'notoriety', 'camera', 'views', 'match_log', 'combat_rules', '_crowd',
            # VS PC 1.0 (E3) (2026-11-23), Integration (Prüferbefund ehrlichkeit 3): Partie-/Sitzungsgriffe, Sitzart fremder Plätze
            'versus_combat', 'net_session', 'seat_tag']
# MP-PRÜFUNG (2026-11-30): Wege an der Szene vorbei zur Partie – auch in bot_sense.gd (Entscheider insgesamt)
B1_ALL_WORDS = ['net_match', 'get_main_loop', 'current_scene']
B1_PARTS = ['all_agents(', '_hidden', 'team_agents(', 'squads_of_team(', 'squad_of_player(', 'local_squad(', 'squad_of(', 'mates_of(',
            'get_nodes_in_group(', 'get_tree(', 'get_viewport(', '.get("_', ".get('_", '.call("_', ".call('_"]
B1_REGEX = [('.awake', r'\.awake\b'), ('combat.', r'\bcombat\.'), ('props.', r'\bprops\.'), ('interiors.', r'\binteriors\.'),
            # VS PC 1.0 (E3) (2026-11-23), Integration (Prüferbefund ehrlichkeit 3): Griff in Privates eines anderen Objekts (obj._feld)
            # und dieselben Quellen über get("…") statt über den Punkt
            ('obj._private', r'(?<![A-Za-z0-9_])[A-Za-z_][A-Za-z0-9_]*\._[A-Za-z]'),
            ('get("combat|crowd|awake|interiors|followers|notoriety|versus_combat|net_match")',
             r'''get\(\s*["'](combat|crowd|awake|interiors|followers|notoriety|versus_combat|net_match)["']''')]
# --- B1b ---
B1B_WORDS = ['health', 'max_health', 'stamina', 'ammo', 'inventory', 'carried_weapons', 'damage_taken_mult']
# MP-PRÜFUNG (2026-11-30): Feld "hp" der Wertung lesen (fremde LP) – nur bot_sense.gd in hp_of() (eigenes Team)
B1B_HP_RX = re.compile(r'''(?:\.get\(\s*|\.has\(\s*|\[\s*)["']hp["']|\.hp\b''')
B1B_HP_OK = {('bot_sense.gd', 'hp_of')}
# --- B2 ---
B2_WORDS = ['shots_fired', 'hit_recorded', 'lock_changed', 'warned', 'grenade_thrown', 'kill_feed', 'kill_feed_seat', 'ping_shown']
# --- B3 ---
B3_PARTS = ['move_to(', 'hop_to(', '.park(', 'unpark(', 'set_fog_hidden', 'apply_damage(', 'take_hit(', 'set_trigger(',
            'copy_input_from(', 'aim_of(', '_rescue_stragglers', 'Commands.register', 'set_denied', 'set_fog_gate', 'map_get_path']
B3_REGEX = [('global_position =', r'global_position\s*=(?!=)'), ('global_transform =', r'global_transform\s*=(?!=)'),
            ('.health =', r'\.health\s*=(?!=)'), ('.stance =', r'\.stance\s*=(?!=)'), ('.weapon_drawn =', r'\.weapon_drawn\s*=(?!=)'),
            ('.press(', r'\.press\('), ('.release(', r'\.release\(')]
# --- B4 ---
B4_FREE = ['randf', 'randi', 'randf_range', 'randi_range', 'randfn', 'seed']   # nur als freie Funktion (nicht nach . oder Namenszeichen)
B4_PARTS = ['randomize(', '.shuffle(', '.pick_random(', 'ctx.rng']
# --- B5 ---
B5_OK = {'main.gd', 'scripts/net/match_versus.gd', 'scripts/net/match_log.gd', 'scripts/mission/mission_hud.gd',
         'scripts/net/net_session.gd', 'scripts/ui/net_lobby.gd', 'scripts/ui/net_menu.gd', 'scripts/ui/main_menu.gd',
         'scripts/ai/bot_director.gd'}
B5_RX = re.compile(r'''["']bot["']''')
# --- B7 ---
B7_KEYS = {'hp', 'health', 'damage', 'hit', 'see', 'sight', 'range', 'spread', 'accuracy', 'aimbot', 'reveal', 'xray', 'cheat'}
B7_CONSTS = ('BOT_BASE', 'BOT_LEVELS', 'BOT_FIXED', 'BOT_PERF')
HEAD_LINE = 1.44
HEAD_CAP = 0.44
# --- B9 ---
B9_PARTS = ['get_parent(', 'get_children(', 'get_node(', 'get_node_or_null(', 'find_child(', 'BotTeam_', 'Bot_P']
B9_CALLS = ['report', 'probe', 'log_rows', 'plan_log']
B9_SENSE_OK = re.compile(r'''get_node_or_null\(\s*["']MatchVersus["']\s*\)''')
# VS PC 1.0 (E3) (2026-11-23), Integration (Prüferbefund ehrlichkeit 3): dieselben Aufrufe über call("…") – MP-PRÜFUNG (2026-11-30):
# jetzt über TEXT_CALL_RX/text_calls (auch callv/call_deferred und Hilfen wie _arr/_dict)
# --- E4a (2026-11-23), Vertrag E4 11: B11–B15 ---
B11_WORDS = ['seat_tag', 'is_local', 'local_player']            # ganz scripts/ai (Wortgrenzen)
B11_REMOTE = 'remote_players'                                    # ganz scripts/ai außer bot_sense.gd (E3)
B11_REGEX = [('summary(', r'(?<![A-Za-z0-9_])summary\('), ('vspc_', r'(?<![A-Za-z0-9_])vspc_')]
B11_START_RX = re.compile(r'(?<![A-Za-z0-9_.])_start\b|\bstart_dict\b')        # Entscheider außer Director
B11_START_FN_RX = re.compile(r'(?<![A-Za-z0-9_.])_start\b|\b_start_entry\(')   # Director: Funktion liest START
B11_KEY_RX = re.compile(r'''(?:\.get\(\s*|\[\s*)["'](style|faction)["']''')
B11_GUARD_RX = re.compile(r'''has\(\s*["']bot["']\s*\)''')
B11_FOES_RX = re.compile(r'''["'](level|cpu|style|seat|lag_ms)["']''')   # E4a (2026-11-23), Integration: + lag_ms („ist entfernter Mensch“)
B12_DEF_RX = re.compile(r'^\s*(static\s+)?func\s+fights\s*\(', re.M)
B12_BODY = [('foe_node(', re.compile(r'\bfoe_node\(')), ('global_position', re.compile(r'\bglobal_position\b')),
            ('"dist"', re.compile(r'''["']dist["']'''))]
B13_FUNCS = ('public_of', 'danger_of')
B13_OK_RX = re.compile(r'graph|infl|sense', re.I)
B14_REGEX = [('faction_of(', r'(?<![A-Za-z0-9_])faction_of\('), ('look_faction_of(', r'(?<![A-Za-z0-9_])look_faction_of\('),
             ('faction_of_player(', r'(?<![A-Za-z0-9_])faction_of_player\(')]   # E4a (2026-11-23), Integration (Gegenleser ehrlichkeit 3)
B14_PF_RX = re.compile(r'\bPlayerFaction\.([A-Za-z0-9_]+)')
B14_PF_OK = {'ENEMIES', 'ALLIES'}
B15_RX = re.compile(r'handicap', re.I)
B15_LEVEL_KEYS = {'health', 'agents'}                            # in BOT_BASE/BOT_LEVELS
# B7 erweitert: die E4a-Schlüssel stehen IN BOT_FIXED des E3-Blocks (bot_hand/bot_sense lesen nur "BOT_FIXED", Vertrag E4 1.13)
E4A_FIXED = ['peak_floor', 'kit_cover_wait_s', 'kit_emergency_hp', 'step_walk_m', 'step_run_m', 'friend_step_gap_s', 'range_seek_m',
             'team_draw_m', 'side_apm_cap', 'side_peak_cap', 'target_hz', 'u_attack', 'u_selfdef', 'u_opp', 'u_per_50m', 'u_weak',
             'u_loyal', 'third_wait_s', 'third_radius_m', 'fight_window_s', 'public_hide', 'public_busy', 'city_factor',
             'aligned_halo']
FIXED_CAPS = [('side_apm_cap', 2.5), ('side_peak_cap', 5.0), ('peak_floor', 2.0)]   # Seitendeckel nur nach oben (Vertrag E4 2 (1e))
RECV_RX = re.compile(r'([A-Za-z_][A-Za-z0-9_]*)\s*\.\s*$')
# MP-PRÜFUNG (2026-11-30): Methodennamen als Text (Regeln B3/B9/B10/B12/B13)
TEXT_CALL_RX = re.compile(r'''(?<![A-Za-z0-9_])(call|callv|call_deferred)\(\s*["']([A-Za-z0-9_]+)["']''')
HELPERS_ALWAYS = {'_arr': (0, 1), '_dict': (0, 1)}               # Hilfe -> (Stelle Empfänger, Stelle Methodenname)
B3_TEXT = {p[:-1].lstrip('.') for p in B3_PARTS if p.endswith('(')} | {'map_get_path', 'set_fog_hidden', 'set_fog_gate',
                                                                        'set_denied'}
FIELD_RX = re.compile(r'^(?:@[A-Za-z_]+(?:\([^)]*\))?\s+)*(?:static\s+)?var\s+([A-Za-z_][A-Za-z0-9_]*)')
LHS_RX = re.compile(r'^(var\s+)?(self\s*\.\s*)?([A-Za-z_][A-Za-z0-9_]*)((?:\s*\[[^\]]*\])*)\s*(?::\s*[A-Za-z0-9_\[\]]*\s*)?'
                    r'(?::=|=(?!=))\s*(.*)$')
STORE_RX = re.compile(r'(?<![A-Za-z0-9_.])(?:self\s*\.\s*)?([A-Za-z_][A-Za-z0-9_]*)\s*\.\s*(append|push_back|push_front|insert)\('
                      r'(.*)\)\s*$')


# ----------------------------------------------------------------------------------------------------------------------
#  Lesen
# ----------------------------------------------------------------------------------------------------------------------

def read_text(path):
    with open(path, encoding='utf-8', errors='replace') as f:
        return f.read()


def code_lines(text):
    """(Zeilennummer, Code) je Codezeile – Kommentarregel wie rules_check.py"""
    for i, ln in enumerate(text.split('\n'), 1):
        s = ln.strip()
        if not s or s.startswith('#'):
            continue
        yield i, (s.split(' #')[0] if ' #' in s else s)


FUNC = re.compile(r'^\s*(static\s+)?func\s+([A-Za-z0-9_]+)')


def func_body(text, name):
    """Codezeilen (Nummer, Code) der Funktion name – von ihrer func-Zeile bis zur nächsten func-Zeile"""
    out, inside = [], False
    for i, ln in enumerate(text.split('\n'), 1):
        m = FUNC.match(ln)
        if m:
            inside = m.group(2) == name
        if not inside:
            continue
        s = ln.strip()
        if not s or s.startswith('#'):
            continue
        out.append((i, s.split(' #')[0] if ' #' in s else s))
    return out


def functions_of(text):
    """E4a (2026-11-23): [(Funktionsname, [(Nummer, Code)])] – Codezeilen je Funktion (von ihrer func-Zeile bis zur nächsten)"""
    out = []
    cur = None
    for i, ln in enumerate(text.split('\n'), 1):
        m = FUNC.match(ln)
        if m:
            cur = (m.group(2), [])
            out.append(cur)
        if cur is None:
            continue
        s = ln.strip()
        if not s or s.startswith('#'):
            continue
        cur[1].append((i, s.split(' #')[0] if ' #' in s else s))
    return out


def gd_files(root):
    """Relative Pfade (mit /) aller *.gd ohne SKIP_DIRS, sortiert"""
    out = []
    for dp, dn, fn in os.walk(root):
        rel = os.path.relpath(dp, root).replace(os.sep, '/')
        if rel != '.' and rel.split('/')[0] in SKIP_DIRS:
            dn[:] = []
            continue
        for f in fn:
            if f.endswith('.gd'):
                out.append(os.path.relpath(os.path.join(dp, f), root).replace(os.sep, '/'))
    out.sort()
    return out


def word_rx(words):
    return [(w, re.compile(r'(?<![A-Za-z0-9_])' + re.escape(w) + r'(?![A-Za-z0-9_])')) for w in words]


# ----------------------------------------------------------------------------------------------------------------------
#  B7: Literale aus mp_tuning.gd (GDScript-Wörterbücher/Listen; Kommentare und Komma am Ende erlaubt)
# ----------------------------------------------------------------------------------------------------------------------

TOKEN = re.compile(r'''\s+|\#[^\n]*|"(?:[^"\\]|\\.)*"|'(?:[^'\\]|\\.)*'|-?\d+\.\d*(?:[eE][-+]?\d+)?|-?\.\d+|-?\d+(?:[eE][-+]?\d+)?|[A-Za-z_][A-Za-z0-9_]*|[{}\[\]:,]''')


class Lit:
    def __init__(self, text):
        self.toks = []
        pos = 0
        while pos < len(text):
            m = TOKEN.match(text, pos)
            if not m:
                raise ValueError('unlesbar bei %r' % text[pos:pos + 20])
            t = m.group(0)
            pos = m.end()
            if t.isspace() or t.startswith('#'):
                continue
            self.toks.append(t)
        self.i = 0

    def peek(self):
        return self.toks[self.i] if self.i < len(self.toks) else None

    def take(self):
        t = self.peek()
        self.i += 1
        return t

    def value(self, keys):
        """Wert lesen; keys sammelt (Pfad, Schlüssel) aller Wörterbuch-Schlüssel"""
        t = self.take()
        if t == '{':
            out = {}
            while self.peek() != '}':
                k = self.take()
                if k is None:
                    raise ValueError('Wörterbuch ohne Ende')
                key = k[1:-1] if k[:1] in ('"', "'") else k
                if self.take() != ':':
                    raise ValueError('":" fehlt nach %s' % k)
                keys.append(key)
                out[key] = self.value(keys)
                if self.peek() == ',':
                    self.take()
            self.take()
            return out
        if t == '[':
            out = []
            while self.peek() != ']':
                if self.peek() is None:
                    raise ValueError('Liste ohne Ende')
                out.append(self.value(keys))
                if self.peek() == ',':
                    self.take()
            self.take()
            return out
        if t is None:
            raise ValueError('Wert fehlt')
        if t[:1] in ('"', "'"):
            return t[1:-1]
        if t == 'true':
            return True
        if t == 'false':
            return False
        if t == 'null':
            return None
        try:
            return float(t) if any(c in t for c in '.eE') else int(t)
        except ValueError:
            return t   # Name (Konstante) – Wert wird nicht ausgewertet


def tuning_consts(text, names):
    """{Name: (Wert, Schlüsselliste, Zeile)} der Konstanten names, die NACH der Markierung BLOCK_MARK stehen; dazu die Zeile der
    Markierung (0 = fehlt)"""
    mark = text.find(BLOCK_MARK)
    out = {}
    if mark < 0:
        return out, 0
    mark_line = text.count('\n', 0, mark) + 1
    for name in names:
        m = re.compile(r'^const\s+%s\s*(?::\s*\w+\s*)?:?=\s*' % re.escape(name), re.M).search(text, mark)
        if not m:
            continue
        lit = Lit(text[m.end():_literal_end(text, m.end())])
        keys = []
        out[name] = (lit.value(keys), keys, text.count('\n', 0, m.start()) + 1)
    return out, mark_line


def _literal_end(text, start):
    """Ende des Literals ab start (passende Klammer; Texte und Kommentare übersprungen)"""
    depth, j, n, quote = 0, start, len(text), ''
    while j < n:
        c = text[j]
        if quote:
            if c == '\\':
                j += 2
                continue
            if c == quote:
                quote = ''
        elif c in '"\'':
            quote = c
        elif c == '#':
            k = text.find('\n', j)
            j = n if k < 0 else k
            continue
        elif c in '{[':
            depth += 1
        elif c in '}]':
            depth -= 1
            if depth == 0:
                return j + 1
        elif c == '\n' and depth == 0 and j > start:
            return j
        j += 1
    return n


def head_quota(mu, sigma):
    """P(N(mu, sigma) ≥ HEAD_LINE)"""
    if sigma <= 0:
        return 1.0 if mu >= HEAD_LINE else 0.0
    return 0.5 * (1.0 - math.erf((HEAD_LINE - mu) / (sigma * math.sqrt(2.0))))


# ----------------------------------------------------------------------------------------------------------------------
#  MP-PRÜFUNG (2026-11-30): Text-Aufrufe und foe_node in Feldern
# ----------------------------------------------------------------------------------------------------------------------

def split_args(text):
    """Argumente ab text (direkt nach '(') bis zur passenden ')' – Liste der Argumenttexte (Texte/Klammern beachtet)"""
    out, depth, quote, cur = [], 0, '', ''
    for c in text:
        if quote:
            cur += c
            if c == quote:
                quote = ''
            continue
        if c in '"\'':
            quote = c
        elif c in '([{':
            depth += 1
        elif c in ')]}':
            if depth == 0:
                out.append(cur.strip())
                return out
            depth -= 1
        elif c == ',' and depth == 0:
            out.append(cur.strip())
            cur = ''
            continue
        cur += c
    out.append(cur.strip())
    return out


def receiver_before(code, idx):
    """Empfänger vor einem 'call(' an Stelle idx: Name/Kette oder Inhalt einer Klammer davor; None = ohne Empfänger"""
    j = idx - 1
    while j >= 0 and code[j] == ' ':
        j -= 1
    if j < 0 or code[j] != '.':
        return None
    j -= 1
    while j >= 0 and code[j] == ' ':
        j -= 1
    if j >= 0 and code[j] == ')':
        depth, k = 0, j
        while k >= 0:
            if code[k] == ')':
                depth += 1
            elif code[k] == '(':
                depth -= 1
                if depth == 0:
                    return code[k + 1:j]
            k -= 1
        return code[:j]
    m = re.search(r'[A-Za-z0-9_.]+$', code[:j + 1])
    return m.group(0) if m else ''


def helpers_of(text):
    """Hilfen der Datei, die ein Parameter-Objekt per call/callv mit einem Parameter als Methodennamen rufen:
    {Name: (Stelle Empfänger, Stelle Methodenname)} – dazu immer _arr/_dict (squad_lead/squad_drills)"""
    out = dict(HELPERS_ALWAYS)
    for fname, body in functions_of(text):
        if not body:
            continue
        sig = re.match(r'^\s*(?:static\s+)?func\s+[A-Za-z0-9_]+\s*\(([^)]*)\)', body[0][1])
        if not sig:
            continue
        params = [re.split(r'[:=]', p)[0].strip() for p in sig.group(1).split(',') if p.strip()]
        for _i, c in body[1:]:
            m = re.search(r'([A-Za-z_][A-Za-z0-9_]*)\s*\.\s*(?:call|callv|call_deferred)\(\s*([A-Za-z_][A-Za-z0-9_]*)\s*[,)]', c)
            if m and m.group(1) in params and m.group(2) in params:
                out[fname] = (params.index(m.group(1)), params.index(m.group(2)))
                break
    return out


def text_calls(code, helpers):
    """[(Empfänger oder None, Methodenname, Fundtext)] – call("m"/callv("m"/call_deferred("m" und Hilfen helper(obj, "m", …)"""
    out = []
    for m in TEXT_CALL_RX.finditer(code):
        out.append((receiver_before(code, m.start()), m.group(2), m.group(0)))
    for name, (ri, mi) in helpers.items():
        if name + '(' not in code:
            continue
        for m in re.finditer(r'(?<![A-Za-z0-9_.])' + re.escape(name) + r'\(', code):
            if re.search(r'\bfunc\s+$', code[:m.start()]):
                continue   # Definition, kein Aufruf
            args = split_args(code[m.end():])
            if len(args) > max(ri, mi):
                lit = re.fullmatch(r'''["']([A-Za-z0-9_]+)["']''', args[mi])
                if lit:
                    out.append((args[ri], lit.group(1), '%s(%s, "%s"' % (name, args[ri], lit.group(1))))
    return out


def _node_rhs(rhs, nodes):
    """Ist der Ausdruck rhs (rechte Seite) ein foe_node-Knoten – der Aufruf selbst, weakref davon oder eine Knoten-Variable aus
    nodes, auch als Zweig von „A if B else C“ und mit „as Typ“/Klammern? Lage/Eigenschaften (node.global_position) zählen nicht."""
    rhs = rhs.strip()
    parts = [rhs]
    m = re.match(r'^(.*?)\s+if\s+.*?\s+else\s+(.*)$', rhs)
    if m:
        parts = [m.group(1), m.group(2)]
    for p in parts:
        p = p.strip()
        while True:
            q = re.sub(r'^\((.*)\)$', r'\1', p).strip()
            q = re.sub(r'^weakref\((.*)\)$', r'\1', q).strip()
            q = re.sub(r'\s+as\s+[A-Za-z0-9_]+$', '', q).strip()
            if q == p:
                break
            p = q
        if re.fullmatch(r'(?:[A-Za-z_][A-Za-z0-9_]*\s*\.\s*)*foe_node\([^()]*(?:\([^()]*\)[^()]*)*\)', p):
            return True
        if p in nodes:
            return True
    return False


def foe_node_fields(text):
    """[(Zeile, Feld)] – foe_node(…)-Ergebnisse, die in einem Feld (Klassenvariable, Spalte 0) landen"""
    fields = {m.group(1) for m in (FIELD_RX.match(ln) for ln in text.split('\n')) if m}
    out = []
    for _fname, body in functions_of(text):
        nodes = set()
        for i, c in body:
            if FUNC.match(c):
                continue
            mm = LHS_RX.match(c)
            if mm:
                is_var, is_self, name, idx, rhs = bool(mm.group(1)), bool(mm.group(2)), mm.group(3), mm.group(4), mm.group(5)
                if _node_rhs(rhs, nodes):
                    if not is_var and (is_self or name in fields):
                        out.append((i, name))
                    elif not idx:
                        nodes.add(name)   # lokale Knoten-Variable (eine Zuweisung an sie danach in ein Feld wird gefunden)
                continue
            ms = STORE_RX.search(c)
            if ms and ms.group(1) in fields:
                args = split_args(ms.group(3) + ')')
                if args and _node_rhs(args[-1], nodes):
                    out.append((i, ms.group(1)))
    return out


# ----------------------------------------------------------------------------------------------------------------------
#  Prüfung
# ----------------------------------------------------------------------------------------------------------------------

def check(root, verbose):
    errors = []      # (datei, zeile, regel, was)
    info = []
    ai_dir = os.path.join(root, AI_DIR)
    ai_files = sorted(f for f in os.listdir(ai_dir) if f.endswith('.gd')) if os.path.isdir(ai_dir) else []
    texts = {f: read_text(os.path.join(ai_dir, f)) for f in ai_files}
    deciders = [f for f in ai_files if f not in DATA_FILES]
    w_b1 = word_rx(B1_WORDS)
    w_b1b = word_rx(B1B_WORDS)
    w_b2 = word_rx(B2_WORDS)
    r_b1 = [(n, re.compile(rx)) for n, rx in B1_REGEX]
    r_b3 = [(n, re.compile(rx)) for n, rx in B3_REGEX]
    r_b4 = [(w, re.compile(r'(?<![A-Za-z0-9_.])' + re.escape(w) + r'\s*\(')) for w in B4_FREE]
    r_squads = re.compile(r'\bSquads\.([A-Za-z0-9_]+)(\s*\()?')
    r_netids = re.compile(r'\bNetIds\.([A-Za-z0-9_]+)(\s*\()?')
    r_mv = re.compile(r'\bMatchVersus\b')
    r_cmds = re.compile(r'\bCommands\.([A-Za-z0-9_]+)(\s*\()?')
    r_foes = re.compile(r'\bfoes\(')
    r_net_start = re.compile(r'\bnet_start\b')
    r_calls = [(w, re.compile(r'([A-Za-z0-9_]*)' + re.escape(w) + r'\(')) for w in B9_CALLS]
    r_rng_new = re.compile(r'RandomNumberGenerator\.new\(')
    rel = lambda f: AI_DIR + '/' + f
    # E4a (2026-11-23): B11–B15
    w_b11 = word_rx(B11_WORDS)
    rx_remote = word_rx([B11_REMOTE])[0][1]
    r_b11 = [(n, re.compile(rx)) for n, rx in B11_REGEX]
    r_fights = re.compile(r'(?<![A-Za-z0-9_])fights\(')
    r_b13 = {fn: (re.compile(r'(?<![A-Za-z0-9_])' + fn + r'\('),
                  re.compile(r'''([A-Za-z_][A-Za-z0-9_]*)\s*\.\s*has_method\(\s*["']''' + fn + r'''["']'''))   # call/callv: Text-Aufrufe
             for fn in B13_FUNCS}
    r_b14 = [(n, re.compile(rx)) for n, rx in B14_REGEX]
    own_defs = {f: {m.group(2) for m in (FUNC.match(ln) for ln in texts[f].split('\n')) if m} for f in ai_files}
    # MP-PRÜFUNG (2026-11-30): B1 für alle Entscheider, Hilfen der Text-Aufrufe, Funktion je Zeile (B1b "hp")
    w_b1_all = word_rx(B1_ALL_WORDS)
    helpers = {f: helpers_of(texts[f]) for f in ai_files}
    line_fn = {}
    for f in ai_files:
        for fname, body in functions_of(texts[f]):
            for i, _c in body:
                line_fn[(f, i)] = fname

    for f in ai_files:
        decider = f in deciders
        for i, code in code_lines(texts[f]):
            where = (rel(f), i)
            # B1 (Entscheider außer bot_sense.gd)
            if decider and f != 'bot_sense.gd':
                for m in r_squads.finditer(code):
                    if m.group(1) not in SQUADS_OK or not m.group(2):
                        errors.append(where + ('B1', 'Squads.%s (erlaubt nur %s)' % (m.group(1), ', '.join(sorted(SQUADS_OK)))))
                for m in r_netids.finditer(code):
                    if m.group(1) not in NETIDS_OK or not m.group(2):
                        errors.append(where + ('B1', 'NetIds.%s (erlaubt nur of)' % m.group(1)))
                for w, rx in w_b1:
                    if w in code and rx.search(code):
                        errors.append(where + ('B1', w))
                for p in B1_PARTS:
                    if p in code:
                        errors.append(where + ('B1', p))
                for n, rx in r_b1:
                    if rx.search(code):
                        errors.append(where + ('B1', n))
                if f != 'bot_director.gd' and r_mv.search(code):
                    errors.append(where + ('B1', 'MatchVersus (nur bot_director.gd)'))
                for m in r_cmds.finditer(code):
                    ok = {'execute'} | ({'fog_rejects'} if f == 'bot_director.gd' else set())
                    # E4a (2026-11-23), Vertrag 2 (6d): die Hand spiegelt den Ratenzähler (nur Zählen, keine Feindinfo)
                    if f == 'bot_hand.gd':
                        ok = ok | {'last_counted'}
                    if m.group(1) not in ok or not m.group(2):
                        errors.append(where + ('B1', 'Commands.%s (erlaubt nur %s)' % (m.group(1), ', '.join(sorted(ok)))))
            # MP-PRÜFUNG (2026-11-30): B1 zusätzlich für alle Entscheider (auch bot_sense.gd)
            if decider:
                for w, rx in w_b1_all:
                    if w in code and rx.search(code):
                        errors.append(where + ('B1', w))
            # B1b (ganz scripts/ai außer bot_self.gd)
            if f != 'bot_self.gd':
                for w, rx in w_b1b:
                    if w in code and rx.search(code):
                        errors.append(where + ('B1b', w))
            # MP-PRÜFUNG (2026-11-30): B1b Feld "hp" der Wertung (ganz scripts/ai) – nur bot_sense.gd hp_of() (eigenes Team)
            if 'hp' in code and B1B_HP_RX.search(code) and (f, line_fn.get((f, i), '')) not in B1B_HP_OK:
                errors.append(where + ('B1b', '"hp" (Wertung: LP nur über sense.hp_of(eigenes Team))'))
            # MP-PRÜFUNG (2026-11-30): Methodennamen als Text (call/callv/call_deferred, Hilfen wie _arr/_dict)
            for recv, meth, shown in text_calls(code, helpers[f]) if 'call' in code or '(' in code else []:
                if meth in B3_TEXT:
                    errors.append(where + ('B3', 'Text-Aufruf %s' % shown))
                if decider and f != 'bot_director.gd' and meth in B9_CALLS:
                    errors.append(where + ('B9', 'Text-Aufruf %s' % shown))
                if decider and f != 'bot_sense.gd' and meth == 'foes':
                    errors.append(where + ('B10', 'Text-Aufruf %s' % shown))
                if decider and f != 'bot_sense.gd' and meth == 'fights' and 'sense' not in (recv or '').lower():
                    errors.append(where + ('B12', '"fights" nur über die Sinne (Empfänger %s)' % (recv or '–')))
                if decider and meth in B13_FUNCS:
                    if recv is None:
                        if meth not in own_defs[f]:
                            errors.append(where + ('B13', '"%s" ohne graph/infl/sense' % meth))
                    elif not B13_OK_RX.search(recv):
                        errors.append(where + ('B13', '"%s" nur über graph/infl/sense (Empfänger %s)' % (meth, recv)))
            # B2 (Entscheider außer bot_sense.gd)
            if decider and f != 'bot_sense.gd':
                for w, rx in w_b2:
                    if w in code and rx.search(code):
                        errors.append(where + ('B2', w))
            # B3 (ganz scripts/ai)
            for p in B3_PARTS:
                if p in code:
                    errors.append(where + ('B3', p))
            for n, rx in r_b3:
                if rx.search(code):
                    errors.append(where + ('B3', n))
            # B4 (ganz scripts/ai)
            for w, rx in r_b4:
                if w in code and rx.search(code):
                    errors.append(where + ('B4', w + '( (global)'))
            for p in B4_PARTS:
                if p in code:
                    errors.append(where + ('B4', p))
            if f != 'bot_director.gd' and r_rng_new.search(code):
                errors.append(where + ('B4', 'RandomNumberGenerator.new( (nur bot_director.gd)'))
            # B9 (Entscheider außer bot_director.gd)
            if decider and f != 'bot_director.gd':
                probe = B9_SENSE_OK.sub('', code) if f == 'bot_sense.gd' else code
                for p in B9_PARTS:
                    if p in probe:
                        errors.append(where + ('B9', p))
                if r_net_start.search(code):
                    errors.append(where + ('B9', 'net_start'))
                for w, rx in r_calls:
                    for m in rx.finditer(code):
                        if re.search(r'\bfunc\s+$', code[:m.start()]):
                            continue   # Definition, kein Aufruf
                        errors.append(where + ('B9', m.group(0)))
            # B10 (Entscheider außer bot_sense.gd)
            if decider and f != 'bot_sense.gd':
                if r_foes.search(code):
                    errors.append(where + ('B10', 'foes('))
                if '_foes' in code:
                    errors.append(where + ('B10', '_foes'))
            # E4a (2026-11-23), Vertrag E4 11 – B11 (ganz scripts/ai; START nur im Director)
            for w, rx in w_b11:
                if w in code and rx.search(code):
                    errors.append(where + ('B11', w))
            if f != 'bot_sense.gd' and B11_REMOTE in code and rx_remote.search(code):
                errors.append(where + ('B11', B11_REMOTE + ' (nur bot_sense.gd)'))
            for n, rx in r_b11:
                if rx.search(code):
                    errors.append(where + ('B11', n))
            if decider and f != 'bot_director.gd' and B11_START_RX.search(code):
                errors.append(where + ('B11', '_start/start_dict (START liest nur bot_director.gd)'))
            # B12: Gefechte anderer Seiten nur über die Sinne (Entscheider außer bot_sense.gd)
            if decider and f != 'bot_sense.gd' and 'fights' in code:
                for m in r_fights.finditer(code):
                    before = code[:m.start()]
                    if re.search(r'\bfunc\s+$', before):
                        continue
                    mr = RECV_RX.search(before)
                    if not mr or 'sense' not in mr.group(1).lower():
                        errors.append(where + ('B12', 'fights( nur über sense.fights( (Empfänger %s)' % (mr.group(1) if mr else '–')))
            # B13: Öffentlichkeit/Gefahr nur über graph/infl/sense
            if decider:
                for fn in B13_FUNCS:
                    if fn not in code:
                        continue
                    for m in r_b13[fn][0].finditer(code):
                        before = code[:m.start()]
                        if re.search(r'\bfunc\s+$', before):
                            continue
                        mr = RECV_RX.search(before)
                        if mr:
                            if not B13_OK_RX.search(mr.group(1)):
                                errors.append(where + ('B13', '%s( nur über graph/infl/sense (Empfänger %s)' % (fn, mr.group(1))))
                        elif fn not in own_defs[f]:
                            errors.append(where + ('B13', '%s( ohne graph/infl/sense' % fn))
                    for m in r_b13[fn][1].finditer(code):
                        if not B13_OK_RX.search(m.group(1)):
                            errors.append(where + ('B13', '"%s" nur über graph/infl/sense (Empfänger %s)' % (fn, m.group(1))))
            # B14: keine Fraktion fremder Seiten
            if decider:
                for n, rx in r_b14:
                    if rx.search(code):
                        errors.append(where + ('B14', n))
                for m in B14_PF_RX.finditer(code):
                    if m.group(1) not in B14_PF_OK:
                        errors.append(where + ('B14', 'PlayerFaction.%s (nur ENEMIES/ALLIES)' % m.group(1)))
            # B15 (ganz scripts/ai)
            if B15_RX.search(code):
                errors.append(where + ('B15', 'handicap (HANDICAP liest scripts/ai/ nie)'))

    # E4a (2026-11-23), B11: in bot_director.gd lesen "style"/"faction" nur Funktionen, die START lesen UND nach has("bot") filtern
    if 'bot_director.gd' in texts:
        for fname, body in functions_of(texts['bot_director.gd']):
            if not any(B11_START_FN_RX.search(c) for _, c in body):
                continue
            if any(B11_GUARD_RX.search(c) for _, c in body):
                continue
            for i, c in body:
                for m in B11_KEY_RX.finditer(c):
                    errors.append((rel('bot_director.gd'), i, 'B11', '"%s" aus START nur in der Funktion, die die CPU-Plätze sammelt '
                                   '(has("bot")) – %s()' % (m.group(1), fname)))
    # B11: foes_for-Einträge ohne Stufe/Sitzart
    if 'bot_sense.gd' in texts:
        for i, c in func_body(texts['bot_sense.gd'], 'foes_for'):
            for m in B11_FOES_RX.finditer(c):
                errors.append((rel('bot_sense.gd'), i, 'B11', 'foes_for setzt "%s"' % m.group(1)))
    # B12: fights() nur in bot_sense.gd; dort ohne Knoten, Lage und Abstand fremder Abschüsse
    for f in ai_files:
        if f == 'bot_sense.gd':
            continue
        for i, c in code_lines(texts[f]):
            if B12_DEF_RX.match(c):
                errors.append((rel(f), i, 'B12', 'func fights( nur in bot_sense.gd'))
    if 'bot_sense.gd' in texts:
        for fn in ('fights', '_on_kill_seat'):
            for i, c in func_body(texts['bot_sense.gd'], fn):
                for n, rx in B12_BODY:
                    if rx.search(c):
                        errors.append((rel('bot_sense.gd'), i, 'B12', '%s in %s()' % (n, fn)))

    # MP-PRÜFUNG (2026-11-30): B10 – kein foe_node(…)-Ergebnis in einem Feld (der Knoten gilt nur JETZT, Vertrag 1.12)
    for f in deciders:
        if 'foe_node' not in texts[f]:
            continue
        for i, field in foe_node_fields(texts[f]):
            errors.append((rel(f), i, 'B10', 'foe_node(…) im Feld %s (nur lokal, jedes Mal frisch holen)' % field))

    # B5 / B6 (ganzes Projekt ohne SKIP_DIRS)
    all_gd = gd_files(root)
    for path in all_gd:
        text = read_text(os.path.join(root, path))
        has_bot = 'bot' in text
        has_ai = 'res://scripts/ai/' in text
        if not (has_bot or has_ai):
            continue
        in_ai = path.startswith(AI_DIR + '/')
        for i, code in code_lines(text):
            if has_bot and path not in B5_OK and B5_RX.search(code):
                errors.append((path, i, 'B5', '"bot" (Leser nur Vertrag 1.2)'))
            if has_ai and 'res://scripts/ai/' in code:
                if re.search(r'preload\(\s*["\']res://scripts/ai/', code):
                    errors.append((path, i, 'B6', 'preload("res://scripts/ai/'))
                elif not in_ai and path != 'main.gd':
                    errors.append((path, i, 'B6', '"res://scripts/ai/ außerhalb scripts/ai/ (nur main.gd)'))

    # B7 (mp_tuning.gd)
    tpath = os.path.join(root, TUNING)
    if not os.path.isfile(tpath):
        errors.append((TUNING, 0, 'B7', 'Datei fehlt'))
    else:
        ttext = read_text(tpath)
        try:
            consts, mark_line = tuning_consts(ttext, B7_CONSTS + ('BOT_PAY', 'LEVEL_ELO'))
        except ValueError as exc:
            consts, mark_line = {}, -1
            errors.append((TUNING, 0, 'B7', 'Literal unlesbar: %s' % exc))
        if mark_line == 0:
            errors.append((TUNING, 0, 'B7', 'Block „%s“ fehlt' % BLOCK_MARK))
        elif mark_line > 0:
            for name in B7_CONSTS:
                if name not in consts:
                    errors.append((TUNING, mark_line, 'B7', 'const %s fehlt im Block' % name))
                    continue
                val, keys, line = consts[name]
                for k in keys:
                    if k in B7_KEYS:
                        errors.append((TUNING, line, 'B7', '%s: Schlüssel "%s" verboten' % (name, k)))
            base = consts.get('BOT_BASE', ({}, [], 0))[0]
            levels = consts.get('BOT_LEVELS', ({}, [], 0))[0]
            pay = consts.get('BOT_PAY', ({}, [], 0))[0]
            elo = consts.get('LEVEL_ELO', ({}, [], 0))[0]
            lline = consts.get('BOT_LEVELS', ({}, [], mark_line))[2]
            if not isinstance(base, dict) or not isinstance(levels, dict):
                errors.append((TUNING, lline, 'B7', 'BOT_BASE/BOT_LEVELS sind keine Wörterbücher'))
            else:
                for lv in LEVELS:
                    if lv not in levels or not isinstance(levels.get(lv), dict):
                        errors.append((TUNING, lline, 'B7', 'Stufe %s fehlt in BOT_LEVELS' % lv))
                        continue
                    row = dict(base)
                    row.update(levels[lv])
                    errors.extend((TUNING, lline, 'B7', '%s: %s' % (lv, e)) for e in level_limits(row, lv, pay, elo))
                    if verbose:
                        info.append('B7 %-10s react %s floor %s jitter %s · apm %s/%s · head %s/%s → %.1f %% · push %s · pay %s · elo %s'
                                    % (lv, row.get('react_s'), row.get('react_floor_s'), row.get('react_jitter'), row.get('apm_mean'),
                                       row.get('apm_peak2'), row.get('head_mu'), row.get('head_sigma'),
                                       100.0 * head_quota(_f(row.get('head_mu')), _f(row.get('head_sigma'))), row.get('stance_push'),
                                       row.get('pay'), row.get('elo')))
            # E4a (2026-11-23), Vertrag E4 11 – B15: kein Schlüssel health/agents in BOT_BASE/BOT_LEVELS (HANDICAP ist ein Platzwert)
            for name in ('BOT_BASE', 'BOT_LEVELS'):
                if name in consts:
                    for k in consts[name][1]:
                        if k in B15_LEVEL_KEYS:
                            errors.append((TUNING, consts[name][2], 'B15', '%s: Schlüssel "%s" verboten (HANDICAP ist ein sichtbarer '
                                                                           'Platzwert, nie ein Stufenwert)' % (name, k)))
            # B7 erweitert: die E4a-Schlüssel stehen IN BOT_FIXED des E3-Blocks, Seitendeckel nur nach oben begrenzt
            fixed, _fk, fline = consts.get('BOT_FIXED', ({}, [], mark_line))
            if isinstance(fixed, dict):
                missing = [k for k in E4A_FIXED if k not in fixed]
                if missing:
                    errors.append((TUNING, fline, 'B7', 'BOT_FIXED (E3-Block) ohne E4a-Schlüssel: %s' % ', '.join(missing)))
                for key, cap in FIXED_CAPS:
                    if key in fixed and not (_f(fixed[key]) <= cap + 1e-9):
                        errors.append((TUNING, fline, 'B7', 'BOT_FIXED.%s = %s (Grenze ≤ %s)' % (key, fixed[key], cap)))
                if verbose:
                    info.append('B7 BOT_FIXED E4a: %d/%d Schlüssel · %s' % (len(E4A_FIXED) - len(missing), len(E4A_FIXED),
                                ' · '.join('%s %s' % (k, fixed.get(k)) for k, _c in FIXED_CAPS)))
        # B7 erweitert: genau eine Tabelle je Name, keine Zweittabelle (BOT_FIXED_E4A sähe die CPU nie, Vertrag E4 1.13)
        for name in B7_CONSTS:
            n_def = len(re.findall(r'^const\s+%s\b(?!_)' % name, ttext, re.M))
            if n_def > 1:
                errors.append((TUNING, 0, 'B7', 'const %s %d-mal (eine Tabelle, an Ort und Stelle erweitern)' % (name, n_def)))
            for m2 in re.finditer(r'^const\s+(%s_[A-Za-z0-9_]+)' % name, ttext, re.M):
                errors.append((TUNING, ttext.count('\n', 0, m2.start()) + 1, 'B7',
                               'Zweittabelle %s (die CPU liest nur "%s")' % (m2.group(1), name)))

    # B8 (commands.gd, match_versus.gd)
    cpath = os.path.join(root, COMMANDS)
    if not os.path.isfile(cpath):
        errors.append((COMMANDS, 0, 'B8', 'Datei fehlt'))
    else:
        ctext = read_text(cpath)
        body = func_body(ctext, '_check')
        first = body[0][0] if body else 0
        if not body:
            errors.append((COMMANDS, 0, 'B8', 'func _check fehlt'))
        else:
            if not any('fog_hidden' in c for _, c in body):
                errors.append((COMMANDS, first, 'B8', '_check ohne Codezeile mit fog_hidden'))
            if not any('_fog_gate' in c for _, c in body):
                errors.append((COMMANDS, first, 'B8', '_check fragt fog_hidden nicht über _fog_gate'))
            walker_null = sum(len(re.findall(r'\baim\.walker\s*=\s*null\b', c)) for _, c in body)
            if walker_null < 2:
                errors.append((COMMANDS, first, 'B8', '_check: %d Zuweisungen aim.walker = null (≥ 2: KOOP + Nebel)' % walker_null))
            if not any('_fog_rej' in c for _, c in body):
                errors.append((COMMANDS, first, 'B8', '_check ohne Zählung _fog_rej'))
        for fn in ('set_fog_gate', 'fog_rejects'):
            if not re.search(r'^\s*static\s+func\s+%s\s*\(' % fn, ctext, re.M):
                errors.append((COMMANDS, 0, 'B8', 'static func %s fehlt' % fn))
    mpath = os.path.join(root, MATCH_VERSUS)
    if not os.path.isfile(mpath):
        errors.append((MATCH_VERSUS, 0, 'B8', 'Datei fehlt'))
    elif not any(re.search(r'set_fog_gate\(\s*self\s*\)', c) for _, c in code_lines(read_text(mpath))):
        errors.append((MATCH_VERSUS, 0, 'B8', 'set_fog_gate(self) fehlt'))

    if verbose:
        info.insert(0, 'Entscheider: %s' % (', '.join(deciders) or '–'))
        info.insert(1, 'Kartendaten: %s · Projektdateien für B5/B6: %d' % (', '.join(f for f in ai_files if f in DATA_FILES) or '–',
                                                                           len(all_gd)))
    return ai_files, errors, info


def _f(v):
    try:
        return float(v)
    except (TypeError, ValueError):
        return float('nan')


def level_limits(row, lv, pay, elo):
    """Grenzen aus Vertrag 3 für die Zeile einer Stufe – Liste der Verstöße"""
    out = []
    checks = [('react_s', '>=', 0.35), ('react_floor_s', '>=', 0.35), ('react_jitter', '<=', 0.2), ('apm_mean', '<=', 2.5),
              ('apm_peak2', '<=', 5.0), ('head_mu', '<=', 1.42), ('stance_push', '<', 0.6)]
    for key, op, lim in checks:
        if key not in row:
            out.append('%s fehlt' % key)
            continue
        v = _f(row[key])
        ok = (v >= lim - 1e-9) if op == '>=' else ((v <= lim + 1e-9) if op == '<=' else (v < lim))
        if not ok or math.isnan(v):
            out.append('%s = %s (Grenze %s %s)' % (key, row[key], op, lim))
    if 'head_mu' in row and 'head_sigma' in row:
        q = head_quota(_f(row['head_mu']), _f(row['head_sigma']))
        if not (q <= HEAD_CAP + 1e-9):
            out.append('Kopfquote P(h ≥ %.2f) = %.1f %% (Grenze ≤ %d %%)' % (HEAD_LINE, 100.0 * q, int(HEAD_CAP * 100)))
    else:
        out.append('head_mu/head_sigma fehlen')
    if not isinstance(pay, dict) or lv not in pay:
        out.append('BOT_PAY ohne %s' % lv)
    elif 'pay' not in row or abs(_f(row['pay']) - _f(pay[lv])) > 1e-9:
        out.append('pay = %s ≠ BOT_PAY %s' % (row.get('pay'), pay[lv]))
    if not isinstance(elo, dict) or lv not in elo:
        out.append('LEVEL_ELO ohne %s' % lv)
    elif 'elo' not in row or abs(_f(row['elo']) - _f(elo[lv])) > 1e-9:
        out.append('elo = %s ≠ LEVEL_ELO %s' % (row.get('elo'), elo[lv]))
    return out


def main(argv):
    try:
        sys.stdout.reconfigure(encoding='utf-8', errors='replace')
    except (AttributeError, ValueError):
        pass
    args = [a for a in argv[1:] if not a.startswith('-')]
    verbose = '-v' in argv[1:]
    if not args or not os.path.isdir(args[0]):
        print('AI HONESTY FAIL')
        print('Aufruf: python -I -B tools/bot_check.py <projektwurzel> [-v]')
        return 1
    ai_files, errors, info = check(args[0], verbose)
    if errors:
        print('AI HONESTY FAIL')
        for path, line, rule, what in errors:
            print('%s:%d %s %s' % (path, line, rule, what))
        print('(%d Funde · %d Dateien in %s · %d Regeln)' % (len(errors), len(ai_files), AI_DIR, len(RULES)))
    else:
        print('AI HONESTY OK (%d Dateien in %s, %d Regeln)' % (len(ai_files), AI_DIR, len(RULES)))
    for line in info:
        print(line)
    return 1 if errors else 0


if __name__ == '__main__':
    try:
        sys.exit(main(sys.argv))
    except Exception as exc:   # nie mit Spur abstürzen – der Aufrufer liest nur OK/FAIL
        print('AI HONESTY FAIL')
        print('bot_check.py: interner Fehler %s: %s' % (type(exc).__name__, exc))
        sys.exit(1)
