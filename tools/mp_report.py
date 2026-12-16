#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""mp_report.py – Auswertung der Versus-Partieprotokolle (Versus 0.9 (E1) (2026-11-22); VERTRAG e1 9.2, DESIGN 15.2).

Aufruf:   python tools/mp_report.py <ordner> [--json]

Liest alle *.jsonl im Ordner (scripts/net/match_log.gd schreibt sie beim Host nach Profiles.root/mp_logs, im Spiel der Nutzer
also user://mp_logs = %APPDATA%/Godot/app_userdata/SyndicateWars2/mp_logs) und druckt je Messgröße Wert, Ziel und Ampel:
GRÜN im Ziel, GELB knapp daneben (Anteile ±5 Prozentpunkte, Zeiten und Raten ±25 %), ROT darüber, "–" ohne Daten.
Dazu die Partiezahl – Siegquoten sind erst ab ~40 Partien belastbar, bis dahin zählt der Trend. --json gibt dasselbe als JSON aus.

Zeilenformat (match_log.gd): je Zeile ein JSON-Objekt, "e" = Art, "t" = ms seit GO. Eine Datei kann mehrere Partien enthalten
(jede beginnt mit "start"); kaputte Zeilen werden übersprungen und gezählt. Nur Standardbibliothek.

Messgrößen (Ziele aus DESIGN 15.2 / VERTRAG 9.2):
  M1  Host-Siegquote (Spieler 1, ohne DRAW)                        45–55 %
  M2  Siegquote je Startplatz und Karte (Platz 1, ohne DRAW)       45–55 %
  M4  Spieldauer Median (ELIMINATION) 3–5 min; 90-%-Wert ≤ 6 min (Lesart wie DESIGN „10–15 / ≤ 18 min“)
  M5  erster Kontakt (Median)                                      25–60 s
  M6  TTK: Tod, dem in den 6 s davor nur Treffer EINES Schützen mit EINER Hauptwaffe vorausgingen – erster dieser Treffer → Tod
      (Gewehr ab LOCK-Beginn, Launcher ab dem Abschuss, falls im Protokoll); Median 3–6 s, Anteil < 1,5 s ≤ 10 %
  M7  angekündigter Tod (letzter Treffer des Täters: seen1 oder warned, bzw. LOCK/MISSILE vorher)  ≥ 85 %
  M8  Abschussanteil je Waffe (Uzi in den ersten 4 min ausgenommen) keine > 30 %
  M9  Anteil cause npc/city an den Agenten-Toden                   5–15 %
  M10 GESUCHT-Zeit (heat, Stufe ≥ 2) je Agentenzeit, nur Karten mit Polizei (map ≠ tycho_duel)   10–30 %
  M12 DRAW                                                         ≤ 5 %
  M15 Host p95 ≤ 16,7 ms und kb_s ≤ 30 (Median der 5-s-Fenster; Spitze daneben)
VS PC 1.0 (E3) (2026-11-23), Vertrag e3 10.12: dazu der Abschnitt BOTS je Stufe (Reaktion Z3, Ausweichen Z6, Befehlsraten Z14,
Gangart Z15, Deckung Z20, Kopfquote Z21, M23, M24, bot_fog_reject, Siegquote, M25, M10 je Seite, M17, Befehlsraten Mensch gegen CPU,
Kopfquote Mensch gegen CPU, M19 BOT FELT) – Stufenwerte aus scripts/net/mp_tuning.gd (nur gelesen). Siehe Kommentar über bots().
E4a (2026-11-23), Vertrag scratchpad e4/VERTRAG.md 7.4/7.6 und 2 (1)/(3)/(6), 3, 4 (Trupp KARTE): Abschnitt E4A aus den Feldern 7.6 –
  Z2   Hauptwert je CPU-Platz: Median „sichtbar nach dem Reaktionsverzug (first_seen_ms) → erster Treffer (first_hit_ms)“, nur Kontakte
       mit first_public < 0,3; MEDIUM+ ≤ 3,0 s (GELB ≤ 4,5), EASY ≤ 4,0 s (GELB ≤ 5,5), < 3 Kontakte je Platz GELB; Wert der Stufe = der
       schlechteste Platz; nur 1v3-Partien, wenn es welche gibt. Aufschlüsselung: Linie in Reichweite → Treffer (first_line_ms),
       Teamsicht → Treffer (first_team_ms), öffentliche Kontakte (≥ 0,3) getrennt, Kontakte ohne Treffer gezählt
  Z5   Stehanteil aller Salven je Stufe (EASY 25–45 %, MEDIUM 50–70, HARD 65–85, IMPOSSIBLE 80–100; n < 40 GELB)
  Z6S  rates.peak_2s ≤ apm_peak_allowed für ALLE CPU-Plätze (cmd_rates gegen bot_end)
  SIDE Seitensumme der Befehlsraten je CPU-Team (bot_end.side_rates; sonst Summe aus cmd_rates): mean ≤ 2,5/s, Spitze ≤ 5 je 2 s
  M18  FFA: Anteil der CPU-Treffer auf Menschen gegen den fairen Anteil (Menschen-Seiten / Gegnerseiten, KONZEPT M18) ± 10 Punkte
  FFA  Plätze (end.places), Platzbonus je Spieler gegen place_bonus(Platz, Seiten), LAST TWO (Zeile last_two, Restzeit ≤ 90 s)
  HCP  HANDICAP: jede Partie mit HANDICAP UNRANKED; PAY-Faktor end.pay[p].hcp = handicap_pay(h, max(1, Agenten − k), k)
Z14 (BOTS) nimmt ab E4a die erlaubte Spitze aus bot_end.apm_peak_allowed (sonst max(peak_floor 2, floor(apm_peak2 · s))).
"""
import glob
import json
import math
import os
import re
import statistics
import sys

NOTE = "ab ~40 Partien belastbar"
WINDOW_MS = 6000            # M6/M7: Treffer der letzten 6 s vor dem Tod (VERTRAG 4.2 RECAP_WINDOW_MS)
LOOKBACK_MS = 10000         # M6: LOCK-Beginn bzw. Abschuss höchstens so lange vor dem ersten Treffer
UZI_FREE_MS = 240000        # M8: Uzi-Abschüsse der ersten 4 min zählen nicht
MAIN_WEAPONS = ("uzi", "minigun", "pulse_laser", "plasma_lance", "electron_mace", "flamer", "long_range_rifle", "launcher")
NO_POLICE_MAPS = ("tycho_duel",)
PLAYER_KILL = ("agent", "follower")
CITY_DEATH = ("npc", "city")


# ----------------------------------------------------------------------------------------------------------------------
#  Einlesen
# ----------------------------------------------------------------------------------------------------------------------

def num(v):
    """Zahl oder None (bool zählt nicht als Zahl)."""
    if isinstance(v, bool) or v is None:
        return None
    if isinstance(v, (int, float)):
        return v
    try:
        return float(v)
    except (TypeError, ValueError):
        return None


def ival(v, default=0):
    n = num(v)
    return int(n) if n is not None else default


class Game:
    def __init__(self, path, start):
        self.path = path
        self.start = start or {}
        self.lines = []

    def add(self, d):
        self.lines.append(d)

    def of(self, kind):
        return [d for d in self.lines if d.get("e") == kind]

    def first(self, kind):
        for d in self.lines:
            if d.get("e") == kind:
                return d
        return None

    # --- abgeleitet ---
    def finalize(self):
        self.lines.sort(key=lambda d: ival(d.get("t"), 0))   # stabil: gleiche t behalten ihre Reihenfolge
        s = self.start
        self.map = str(s.get("map") or "?")
        self.mode = str(s.get("mode") or "?")
        self.open_city = bool(s.get("open_city"))
        self.ranked = s.get("ranked")
        self.gear = str(s.get("gear") or "")
        self.game_no = ival(s.get("game"), 1)
        self.players = {}
        for p in s.get("players") or []:
            if isinstance(p, dict):
                self.players[ival(p.get("p"))] = p
        self.agents = {}   # Netz-ID -> Spieler
        sp = self.first("spawn")
        if sp:
            for row in sp.get("agents") or []:
                if isinstance(row, list) and len(row) >= 2:
                    self.agents[ival(row[0])] = ival(row[1])
        if not self.agents:
            kit = self.first("kit")
            for a in (kit or {}).get("agents") or []:
                if isinstance(a, dict):
                    self.agents[ival(a.get("id"))] = ival(a.get("p"))
        self.end = self.first("end")
        self.quit = self.first("quit")
        self.finished = self.end is not None
        self.last_t = max([ival(d.get("t"), 0) for d in self.lines] + [0])
        self.end_t = ival(self.end.get("t"), self.last_t) if self.end else self.last_t
        w = self.end.get("winner") if self.end else None
        self.winner = ival(w) if num(w) is not None else None   # None = unbekannt (kein Ende oder Feld fehlt), 0 = DRAW
        self.hits = self.of("hit")
        for h in self.hits:
            h["_t"] = ival(h.get("t"), 0)
            h["_te"] = ival(h.get("t_end"), h["_t"])
        self.deaths = self.of("death")
        self.deaths_from_hits = False
        if not self.deaths:
            # Rückfall: Tode aus tödlichen Treffern (ohne kill_feed im Protokoll)
            seen = set()
            for h in self.hits:
                if h.get("lethal") is True and ival(h.get("victim")) not in seen:
                    seen.add(ival(h.get("victim")))
                    sp_ = ival(h.get("sp"))
                    cause = ("follower" if h.get("follower") else "agent") if sp_ >= 1 else ("npc" if h.get("role") else "city")
                    self.deaths.append({"e": "death", "t": h["_te"], "victim": h.get("victim"), "vp": h.get("vp"),
                                        "killer": h.get("shooter"), "kp": sp_, "w": h.get("w"), "cause": cause})
            self.deaths_from_hits = bool(self.deaths)
        self.locks = self.of("lock")
        self.warns = self.of("warn")
        return self

    def duration_s(self):
        if not self.end:
            return None
        t = num(self.end.get("time"))
        return float(t) if t is not None else self.end_t / 1000.0


def read_games(folder):
    files = sorted(glob.glob(os.path.join(folder, "*.jsonl")))
    games, bad, lines = [], 0, 0
    for path in files:
        cur = None
        with open(path, encoding="utf-8", errors="replace") as fh:
            for raw in fh:
                raw = raw.strip()
                if not raw:
                    continue
                try:
                    d = json.loads(raw)
                except ValueError:
                    bad += 1
                    continue
                if not isinstance(d, dict):
                    bad += 1
                    continue
                lines += 1
                if d.get("e") == "start":
                    cur = Game(path, d)
                    games.append(cur)
                    continue
                if cur is None:
                    cur = Game(path, None)   # Datei ohne Kopf: trotzdem auswerten
                    games.append(cur)
                cur.add(d)
    games = [g.finalize() for g in games]
    games.sort(key=lambda g: (ival(g.start.get("unix_ms"), 0), g.path))
    return files, games, bad, lines


# ----------------------------------------------------------------------------------------------------------------------
#  Ampel und Statistik
# ----------------------------------------------------------------------------------------------------------------------

def light(v, lo=None, hi=None, kind="pct"):
    """GRÜN im Ziel; GELB: Anteile ±5 Prozentpunkte (kind pct), Zeiten/Raten ±25 % (kind rel); sonst ROT."""
    if v is None:
        return "–"
    inside = (lo is None or v >= lo) and (hi is None or v <= hi)
    if inside:
        return "GRÜN"
    ylo = None if lo is None else (lo - 5.0 if kind == "pct" else lo * 0.75)
    yhi = None if hi is None else (hi + 5.0 if kind == "pct" else hi * 1.25)
    if (ylo is None or v >= ylo) and (yhi is None or v <= yhi):
        return "GELB"
    return "ROT"


def median(vals):
    return statistics.median(vals) if vals else None


def quantile(vals, q):
    """Wert nach Rangplatz (wie match_log.gd: ceil(q·n) − 1)."""
    if not vals:
        return None
    s = sorted(vals)
    k = max(0, min(len(s) - 1, math.ceil(q * len(s) - 1e-9) - 1))
    return s[k]


def pct(a, b):
    return 100.0 * a / b if b else None


# ----------------------------------------------------------------------------------------------------------------------
#  Messgrößen
# ----------------------------------------------------------------------------------------------------------------------

def metric(mid, name, value, unit, target, lt, n, note="", extra=None):
    m = {"id": mid, "name": name, "value": None if value is None else round(value, 3), "unit": unit, "target": target,
         "light": lt, "n": n, "note": note}
    if extra:
        m.update(extra)
    return m


def m1(games):
    dec = [g for g in games if g.finished and (g.winner or 0) > 0]
    wins = sum(1 for g in dec if g.winner == 1)
    v = pct(wins, len(dec))
    return [metric("M1", "Host-Siegquote (Spieler 1)", v, "%", "45–55 %", light(v, 45, 55), len(dec),
                   "%d Siege von %d entschiedenen Partien, ohne DRAW" % (wins, len(dec)))]


def m2(games):
    out = []
    by_map = {}
    for g in games:
        if not g.finished or not g.winner:
            continue
        side = ival((g.players.get(g.winner) or {}).get("side"), -1)
        if side < 0:
            continue
        by_map.setdefault(g.map, []).append(side)
    for mp in sorted(by_map):
        sides = by_map[mp]
        w0 = sum(1 for s in sides if s == 0)
        v = pct(w0, len(sides))
        out.append(metric("M2", "Siegquote Platz 1 auf %s" % mp, v, "%", "45–55 %", light(v, 45, 55), len(sides),
                          "Platz 1 %d / Platz 2 %d Siege" % (w0, len(sides) - w0), {"map": mp}))
    if not out:
        out.append(metric("M2", "Siegquote je Startplatz und Karte", None, "%", "45–55 %", "–", 0, "keine entschiedene Partie"))
    return out


def m4(games):
    durs = [g.duration_s() for g in games if g.finished and g.mode in ("elimination", "?")]
    durs = [d for d in durs if d is not None]
    med = median(durs)
    p90 = quantile(durs, 0.9)
    return [metric("M4", "Spieldauer Median", med, "s", "3:00–5:00", light(med, 180, 300, "rel"), len(durs),
                   "ELIMINATION-Spiele mit Ende"),
            metric("M4", "Spieldauer 90-%-Wert", p90, "s", "≤ 6:00", light(p90, None, 360, "rel"), len(durs),
                   "Lesart wie DESIGN 10–15 / ≤ 18 min")]


def first_contact_s(g):
    c = g.first("contact")
    if c is not None:
        return ival(c.get("t"), 0) / 1000.0, "contact"
    for h in g.hits:   # Rückfall: erster Treffer zwischen zwei Spielern
        sp, vp = ival(h.get("sp")), ival(h.get("vp"))
        if sp >= 1 and vp >= 1 and sp != vp:
            return h["_t"] / 1000.0, "hit"
    return None, ""


def m5(games):
    vals, fallback = [], 0
    for g in games:
        v, src = first_contact_s(g)
        if v is not None:
            vals.append(v)
            fallback += src == "hit"
    med = median(vals)
    note = "Median je Partie" + (", %d davon aus dem ersten Treffer (kein contact)" % fallback if fallback else "")
    return [metric("M5", "erster Kontakt", med, "s", "25–60 s", light(med, 25, 60, "rel"), len(vals), note)]


def window_hits(g, victim, t_death):
    return [h for h in g.hits if ival(h.get("victim")) == victim and h["_t"] <= t_death and h["_te"] >= t_death - WINDOW_MS]


def ttk_of(g, d):
    """(ttk_s, waffe) oder (None, grund)"""
    victim, t_death = ival(d.get("victim")), ival(d.get("t"))
    hs = window_hits(g, victim, t_death)
    if not hs:
        return None, "ohne Treffer"
    shooters = {ival(h.get("shooter")) for h in hs}
    weapons = {str(h.get("w") or "") for h in hs}
    if len(shooters) != 1 or 0 in shooters:
        return None, "mehrere/kein Schütze"
    w = next(iter(weapons))
    if len(weapons) != 1 or w not in MAIN_WEAPONS:
        return None, "mehrere/keine Hauptwaffe"
    shooter = next(iter(shooters))
    first = min(max(h["_t"], t_death - WINDOW_MS) for h in hs)
    start = first
    if w == "long_range_rifle":
        ons = [ival(x.get("t")) for x in g.locks if x.get("on") is True and ival(x.get("shooter")) == shooter
               and ival(x.get("target")) == victim and first - LOOKBACK_MS <= ival(x.get("t")) <= first]
        if ons:
            start = max(ons)
    elif w == "launcher":
        ons = [ival(x.get("t")) for x in g.warns if x.get("on") is True and str(x.get("kind")) == "missile"
               and ival(x.get("agent")) == victim and first - LOOKBACK_MS <= ival(x.get("t")) <= first]
        if ons:
            start = max(ons)
    return max(0.0, (t_death - start) / 1000.0), w


def m6(games):
    vals, per_w, skipped = [], {}, {}
    for g in games:
        for d in g.deaths:
            v, w = ttk_of(g, d)
            if v is None:
                skipped[w] = skipped.get(w, 0) + 1
                continue
            vals.append(v)
            per_w.setdefault(w, []).append(v)
    med = median(vals)
    fast = pct(sum(1 for v in vals if v < 1.5), len(vals))
    note = ", ".join("%s %d" % (k, n) for k, n in sorted(skipped.items())) or "alle Tode gezählt"
    weap = {w: {"n": len(v), "median_s": round(median(v), 2)} for w, v in sorted(per_w.items())}
    return [metric("M6", "TTK Median", med, "s", "3–6 s", light(med, 3, 6, "rel"), len(vals), "nicht gezählt: " + note,
                   {"per_weapon": weap}),
            metric("M6", "TTK-Anteil < 1,5 s", fast, "%", "≤ 10 %", light(fast, None, 10), len(vals), "Anteil der gezählten Tode")]


def killer_of(g, d):
    """Täter-ID: killer, sonst killer_log (match_log: dem Host verborgener Täter kommt im kill_feed als 0), sonst der letzte
    Schütze desselben Spielers (kp) in den Treffern vor dem Tod; 0 = unbekannt."""
    k = ival(d.get("killer")) or ival(d.get("killer_log"))
    if k:
        return k
    kp = ival(d.get("kp"))
    if kp >= 1:
        hs = [h for h in window_hits(g, ival(d.get("victim")), ival(d.get("t"))) if ival(h.get("sp")) == kp]
        if hs:
            return ival(max(hs, key=lambda h: h["_te"]).get("shooter"))
    return 0


def announced(g, d):
    """True/False oder None (kein Treffer des Täters)"""
    victim, t_death, killer = ival(d.get("victim")), ival(d.get("t")), killer_of(g, d)
    hs = [h for h in window_hits(g, victim, t_death) if ival(h.get("shooter")) == killer]
    if not hs:
        return None
    last = max(hs, key=lambda h: h["_te"])
    if last.get("seen1") is True or last.get("warned") is True:
        return True
    for x in g.locks:
        if x.get("on") is True and ival(x.get("shooter")) == killer and ival(x.get("target")) == victim \
                and t_death - WINDOW_MS <= ival(x.get("t")) <= t_death:
            return True
    for x in g.warns:
        if x.get("on") is True and ival(x.get("agent")) == victim and t_death - WINDOW_MS <= ival(x.get("t")) <= t_death:
            return True
    return False


def m7(games):
    yes = n = none = 0
    for g in games:
        for d in g.deaths:
            if str(d.get("cause")) not in PLAYER_KILL:
                continue
            a = announced(g, d)
            if a is None:
                none += 1
                continue
            n += 1
            yes += a
    v = pct(yes, n)
    return [metric("M7", "angekündigter Tod", v, "%", "≥ 85 %", light(v, 85, None), n,
                   "%d von %d Abschüssen%s" % (yes, n, ", %d ohne Täter/Treffer nicht gezählt" % none if none else ""))]


def m8(games):
    counts, total, uzi_early = {}, 0, 0
    for g in games:
        for d in g.deaths:
            if str(d.get("cause")) not in PLAYER_KILL:
                continue
            w = str(d.get("w") or "?")
            if w == "uzi" and ival(d.get("t")) < UZI_FREE_MS:
                uzi_early += 1
                continue
            counts[w] = counts.get(w, 0) + 1
            total += 1
    shares = {w: round(pct(c, total), 1) for w, c in sorted(counts.items(), key=lambda x: -x[1])}
    top_w, top = (next(iter(shares.items())) if shares else (None, None))
    note = " · ".join("%s %s %%" % (w, fmt(s)) for w, s in shares.items()) or "keine Abschüsse"
    if uzi_early:
        note += " (Uzi in den ersten 4 min: %d nicht gezählt)" % uzi_early
    return [metric("M8", "Abschussanteil max: %s" % (top_w or "–"), top, "%", "≤ 30 %", light(top, None, 30), total, note,
                   {"shares": shares})]


def m9(games):
    deaths = [d for g in games for d in g.deaths]
    city = sum(1 for d in deaths if str(d.get("cause")) in CITY_DEATH)
    v = pct(city, len(deaths))
    return [metric("M9", "Tode durch Stadt/NPC", v, "%", "5–15 %", light(v, 5, 15), len(deaths),
                   "%d von %d Agenten-Toden" % (city, len(deaths)))]


def m10(games):
    wanted = alive = 0
    n_games = 0
    for g in games:
        if g.map in NO_POLICE_MAPS or not g.agents:
            continue
        n_games += 1
        died = {}
        for d in g.deaths:
            v = ival(d.get("victim"))
            if v not in died:
                died[v] = ival(d.get("t"))
        for aid in g.agents:
            end = died.get(aid, g.end_t)
            alive += max(0, end)
            stage, since = 0, 0
            for h in [x for x in g.of("heat") if ival(x.get("agent")) == aid]:
                t = min(ival(h.get("t")), end)
                if stage >= 2:
                    wanted += max(0, t - since)
                stage, since = ival(h.get("stage")), t
            if stage >= 2:
                wanted += max(0, end - since)
    v = pct(wanted, alive)
    return [metric("M10", "GESUCHT-Zeit je Agentenzeit", v, "%", "10–30 %", light(v, 10, 30), n_games,
                   "nur Karten mit Polizei (nicht %s)" % ", ".join(NO_POLICE_MAPS))]


def m12(games):
    fin = [g for g in games if g.finished and g.winner is not None]
    draws = sum(1 for g in fin if g.winner == 0)
    v = pct(draws, len(fin))
    return [metric("M12", "DRAW", v, "%", "≤ 5 %", light(v, None, 5), len(fin), "%d von %d beendeten Partien" % (draws, len(fin)))]


def m15(games):
    p95 = [float(num(d.get("host_ms_p95"))) for g in games for d in g.of("perf") if num(d.get("host_ms_p95")) is not None]
    kbs = [float(num(d.get("kb_s"))) for g in games for d in g.of("perf") if num(d.get("kb_s")) is not None]
    a, b = median(p95), median(kbs)
    return [metric("M15", "Host-Bildzeit p95", a, "ms", "≤ 16,7 ms", light(a, None, 16.7, "rel"), len(p95),
                   "Median der 5-s-Fenster, Spitze %s ms" % fmt(max(p95) if p95 else None)),
            metric("M15", "Bandbreite Host", b, "KB/s", "≤ 30 KB/s", light(b, None, 30, "rel"), len(kbs),
                   "Median der 5-s-Fenster, Spitze %s KB/s" % fmt(max(kbs) if kbs else None))]



# ----------------------------------------------------------------------------------------------------------------------
#  VS PC 1.0 (E3) (2026-11-23): Abschnitt BOTS (Vertrag scratchpad e3/VERTRAG.md 10.12; KONZEPT 11.2/11.3)
# ----------------------------------------------------------------------------------------------------------------------
# Je Stufe mit Ampel – sinnvoll nach je ~10 Partien, läuft aber immer (ohne CPU-Zeilen stehen „–“):
#   Z3   Reaktion: GRÜN, wenn p10 ≥ max(react_floor_s, react_s·(1 − react_jitter)) − 0,02 und p90 ≤ react_s·(1 + react_jitter)
#        + 1/lead_hz + lag + 0,05; ROT erst ab n ≥ 10, darunter GELB; react_violations > 0 immer ROT
#   Z6   Ausweichen (dodge_p) – berichtet, sofern bot_end es trägt
#   Z14  cmd_rates der CPU-Plätze (DERSELBE Zähler wie bei Menschen): mean_s ≤ apm_mean·s, peak_2s ≤ apm_peak2·s, s = max(0,5; Agenten/4)
#        (VS PC 1.0 (E3) Nacharbeit (2026-11-23), Integration: Untergrenze 0,5 seit K8)
#   Z15  Stehanteil je Salve gegen gait_mix: ±10 Punkte ab n ≥ 100, ±15 ab n ≥ 40, sonst GELB; „alle“ und „nach Stillstand“ getrennt
#   Z20  Deckungsanteil gegen cover_band
#   Z21  Kopfquote (Gewehrtreffer mit head) gegen P(h ≥ 1,44) = 0,4 / 15,9 / 29,5 / 43,4 % ± 10 Punkte ab n ≥ 100, sonst GELB
#   M23  Planwechsel je Minute je CPU ≤ 4 · M24 Festhänger ≤ 1 je Partie · AUDIT bot_fog_reject = 0 · fog_drop (berichtet)
#   Siegquote je Stufe (VS PC: alle Gegner CPU) · M25 = M7 nur für Schützen auf CPU-Plätzen ≥ 85 % · M10 je Seite (CPU/Mensch ±10
#   Punkte) · M17 Siegquote der kleineren Seite 40–60 % · Befehlsraten Mensch p50/p90 gegen CPU (→ Vorschlag Z14) · Kopfquote Mensch
#   gegen CPU + 90. Perzentil der Menschen (→ HEAD_CAP_RATE ab 200 Treffern) · M19 BOT FELT „RIGHT“ je Stufe ≥ 60 %.
# Stufenwerte aus scripts/net/mp_tuning.gd (BOT_BASE + BOT_LEVELS, nur gelesen); fehlt die Datei: der Spiegel BOT_MIRROR (Vertrag 3).
# Zeilen von match_log.gd: "bot", "bot_plan", "bot_end" (je CPU-Platz bei „end“), "cmd_rates", "bot_felt", start.ai_map, start.players[i]
# .cpu/.level/.agents. Schlüsselnamen werden tolerant gelesen (pick).

LEVELS = ("easy", "medium", "hard", "impossible")
PRECISION = ("long_range_rifle",)
HEAD_LINE_M = 1.44
BOT_MIRROR = {
    "easy": {"react_s": 0.9, "react_jitter": 0.2, "react_floor_s": 0.35, "lead_hz": 2, "apm_mean": 0.7, "apm_peak2": 2.0,
             "gait_mix": [0.35, 0.45, 0.20], "cover_band": [0.10, 0.25], "head_mu": 1.12, "head_sigma": 0.12, "dodge_p": 0.3},
    "medium": {"react_s": 0.6, "react_jitter": 0.2, "react_floor_s": 0.35, "lead_hz": 4, "apm_mean": 1.2, "apm_peak2": 3.0,
               "gait_mix": [0.60, 0.32, 0.08], "cover_band": [0.25, 0.40], "head_mu": 1.30, "head_sigma": 0.14, "dodge_p": 0.6},
    "hard": {"react_s": 0.45, "react_jitter": 0.2, "react_floor_s": 0.35, "lead_hz": 4, "apm_mean": 1.8, "apm_peak2": 4.0,
             "gait_mix": [0.75, 0.25, 0.0], "cover_band": [0.40, 0.55], "head_mu": 1.37, "head_sigma": 0.13, "dodge_p": 0.9},
    "impossible": {"react_s": 0.35, "react_jitter": 0.2, "react_floor_s": 0.35, "lead_hz": 4, "apm_mean": 2.5, "apm_peak2": 5.0,
                   "gait_mix": [0.90, 0.10, 0.0], "cover_band": [0.55, 0.70], "head_mu": 1.42, "head_sigma": 0.12, "dodge_p": 1.0},
}
_TOK = re.compile(r'''\s+|\#[^\n]*|"(?:[^"\\]|\\.)*"|'(?:[^'\\]|\\.)*'|-?\d+\.\d*(?:[eE][-+]?\d+)?|-?\.\d+|-?\d+|[A-Za-z_]\w*|[{}\[\]:,]''')


def _gd_literal(text, start):
    """GDScript-Wörterbuch/Liste ab start als Python-Wert (Kommentare, Komma am Ende erlaubt; Namen bleiben Text)."""
    toks, pos, depth = [], start, 0
    while pos < len(text):
        m = _TOK.match(text, pos)
        if not m:
            raise ValueError("unlesbar")
        t, pos = m.group(0), m.end()
        if t.isspace() or t.startswith("#"):
            continue
        toks.append(t)
        depth += t in "{[" and len(t) == 1
        depth -= t in "}]" and len(t) == 1
        if depth == 0:
            break
    it = iter(toks)

    def val(t):
        if t == "{":
            out = {}
            k = next(it)
            while k != "}":
                if k == ",":
                    k = next(it)
                    continue
                next(it)   # ":"
                out[k.strip("\"'")] = val(next(it))
                k = next(it)
            return out
        if t == "[":
            out = []
            k = next(it)
            while k != "]":
                if k != ",":
                    out.append(val(k))
                k = next(it)
            return out
        if t[:1] in "\"'":
            return t[1:-1]
        if t in ("true", "false"):
            return t == "true"
        try:
            return float(t) if any(c in t for c in ".eE") else int(t)
        except ValueError:
            return t
    return val(next(it))


def load_levels():
    """{Stufe: Zeile} aus mp_tuning.gd (BOT_BASE + BOT_LEVELS[Stufe]), sonst der Spiegel; dazu die Quelle"""
    rows = {lv: dict(BOT_MIRROR[lv]) for lv in LEVELS}
    path = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "scripts", "net", "mp_tuning.gd")
    try:
        with open(path, encoding="utf-8", errors="replace") as fh:
            text = fh.read()
        mb = re.search(r"^const\s+BOT_BASE\s*(?::\s*\w+\s*)?:?=\s*", text, re.M)
        ml = re.search(r"^const\s+BOT_LEVELS\s*(?::\s*\w+\s*)?:?=\s*", text, re.M)
        base = _gd_literal(text, mb.end())
        dev = _gd_literal(text, ml.end())
        for lv in LEVELS:
            row = dict(base)
            row.update(dev.get(lv) or {})
            rows[lv] = row
        return rows, "mp_tuning.gd"
    except Exception:   # Datei fehlt oder Block noch nicht da: Spiegel des Vertrags
        return rows, "Spiegel Vertrag 3"


def head_soll(row):
    mu, sigma = float(row.get("head_mu", 1.3)), float(row.get("head_sigma", 0.14))
    if sigma <= 0:
        return 100.0 if mu >= HEAD_LINE_M else 0.0
    return 100.0 * 0.5 * (1.0 - math.erf((HEAD_LINE_M - mu) / (sigma * math.sqrt(2.0))))


def pick(d, *names):
    """Erste vorhandene Zahl unter den Namen (auch „a.b“ für verschachtelt) oder None"""
    for name in names:
        cur = d
        for part in name.split("."):
            cur = cur.get(part) if isinstance(cur, dict) else None
        if num(cur) is not None:
            return float(num(cur))
    return None


def seat_level(g, p, d=None):
    lv = str((d or {}).get("lvl") or (d or {}).get("level") or (g.players.get(p) or {}).get("level") or "").lower()
    return lv if lv in LEVELS else ""


def is_cpu(g, p):
    return bool((g.players.get(p) or {}).get("cpu"))


def team_of(g, p):
    return ival((g.players.get(p) or {}).get("team"), p)


def has_bots(g):
    """Lief in der Partie ein Director (Zeilen bot/bot_plan/bot_end)? E2-Platzhalter ohne Director zählen nicht."""
    return any(d.get("e") in ("bot", "bot_plan", "bot_end") for d in g.lines)


def band(ok, n, n_red):
    """GRÜN im Band; daneben ROT erst ab n_red Proben, sonst GELB; ohne Wert „–“"""
    if ok is None:
        return "–"
    if ok:
        return "GRÜN"
    return "ROT" if n >= n_red else "GELB"


def bot_ends(games):
    """[(Spiel, Platz, Stufe, Zeile)] aller bot_end-Zeilen"""
    out = []
    for g in games:
        for d in g.of("bot_end"):
            p = ival(d.get("p"))
            out.append((g, p, seat_level(g, p, d), d))
    return out


def cmd_rate_rows(g):
    """[(Platz, cpu, Werte)] aus den cmd_rates-Zeilen eines Spiels (je Spieler eine Zeile oder ein Wörterbuch/eine Liste darin)"""
    out = []
    for d in g.of("cmd_rates"):
        if num(d.get("p")) is not None:
            p = ival(d.get("p"))
            out.append((p, bool(d.get("cpu", is_cpu(g, p))), d))
            continue
        for key in ("players", "rates", "r"):
            v = d.get(key)
            if isinstance(v, dict):
                for k, e in v.items():
                    if isinstance(e, dict):
                        p = ival(k)
                        out.append((p, bool(e.get("cpu", is_cpu(g, p))), e))
            elif isinstance(v, list):
                for e in v:
                    if isinstance(e, dict):
                        p = ival(e.get("p", e.get("player")))
                        out.append((p, bool(e.get("cpu", is_cpu(g, p))), e))
    return out


def react_stats(entries):
    """(p10, p50, p90, n, violations, lag_s) über die bot_end-Zeilen einer Stufe – Rohwerte, wenn da, sonst die Platzquantile"""
    raw, p10s, p50s, p90s, n, viol, lag = [], [], [], [], 0, 0, 0.0
    for _g, _p, _lv, d in entries:
        r = d.get("react")
        if isinstance(r, list):
            raw.extend(float(x) for x in r if num(x) is not None)
        else:
            a, b, c = pick(d, "react_p10", "react.p10"), pick(d, "react_p50", "react.p50"), pick(d, "react_p90", "react.p90")
            k = pick(d, "react_n", "react.n")
            if a is not None and c is not None:
                p10s.append(a)
                p90s.append(c)
                if b is not None:
                    p50s.append(b)
                n += int(k or 0)
        viol += int(pick(d, "react_violations", "react.violations") or 0)
        lag = max(lag, (pick(d, "lag_s") or 0.0) + (pick(d, "lag_ms") or 0.0) / 1000.0)
    if raw:
        return quantile(raw, 0.1), quantile(raw, 0.5), quantile(raw, 0.9), len(raw), viol, lag
    if p10s:
        return min(p10s), median(p50s) if p50s else None, max(p90s), n, viol, lag
    return None, None, None, 0, viol, lag


def gait_stats(entries, which):
    """(Anteile [stehen, gehen, rennen] in %, n) für „all“ bzw. „settled“"""
    tot, n = [0.0, 0.0, 0.0], 0
    for _g, _p, _lv, d in entries:
        v = None
        gd = d.get("gait")
        if isinstance(gd, dict):
            v = gd.get(which)
        if v is None:
            v = d.get("gait_" + which)
        if isinstance(v, dict):
            v = [v.get("stand", v.get("s")), v.get("walk", v.get("g")), v.get("run", v.get("r"))]
        if not isinstance(v, list) or len(v) < 3 or any(num(x) is None for x in v[:3]):
            continue
        vals = [float(num(x)) for x in v[:3]]
        k = pick(d, "gait_n_" + which, "gait.n_" + which, "gait_n")
        s = sum(vals)
        if s > 1.5 and k is None:   # Zählungen
            k = s
        if not k:
            continue
        frac = [x / s for x in vals] if s > 0 else [0.0, 0.0, 0.0]
        for i in range(3):
            tot[i] += frac[i] * k
        n += int(k)
    if n <= 0:
        return None, 0
    return [100.0 * x / n for x in tot], n


def bots(games):
    rows, src = load_levels()
    out = []
    ends = bot_ends(games)
    for lv in LEVELS:
        row = rows[lv]
        mine = [e for e in ends if e[2] == lv]
        seats_n = len(mine)
        word = lv.upper()
        # Z3 Reaktion
        p10, p50, p90, n, viol, lag = react_stats(mine)
        rs, jit, flo = float(row.get("react_s", 0.6)), float(row.get("react_jitter", 0.2)), float(row.get("react_floor_s", 0.35))
        hz = max(float(row.get("lead_hz", 4)), 0.1)
        lo = max(flo, rs * (1.0 - jit)) - 0.02
        hi = rs * (1.0 + jit) + 1.0 / hz + lag + 0.05
        ok = None if p10 is None else (p10 >= lo and p90 <= hi)
        lt = band(ok, n, 10)
        if viol > 0:
            lt = "ROT"
        out.append(metric("Z3", "%s Reaktion p10/p90" % word, p10, "s", "%s–%s s" % (fmt(lo, 2), fmt(hi, 2)), lt, n,
                          "p10 %s · p50 %s · p90 %s s · react_violations %d (Soll 0)%s" % (fmt(p10, 2), fmt(p50, 2), fmt(p90, 2), viol,
                                                                                          " · lag %s s" % fmt(lag, 2) if lag else ""),
                          {"level": lv, "p90": p90}))
        # Z6 Ausweichen
        dod = [pick(d, "dodge_p", "dodges.p", "dodge_share") for _g, _p, _lv, d in mine]
        dod = [x * 100.0 if x <= 1.0 else x for x in dod if x is not None]
        dv = median(dod)
        out.append(metric("Z6", "%s Ausweichen vor dem 2. Schuss" % word, dv, "%", "%d %%" % round(100 * float(row.get("dodge_p", 0))),
                          "–" if dv is None else "GELB", len(dod), "berichtet (LOCK-Proben im Lauf wenige)", {"level": lv}))
        # Z14 Befehlsraten der CPU-Plätze (gleicher Zähler wie Menschen)
        worst, windows, over = None, 0, []
        for g in games:
            for p, cpu, e in cmd_rate_rows(g):
                if not cpu or seat_level(g, p) != lv:
                    continue
                s = max(0.5, ival((g.players.get(p) or {}).get("agents"), 4) / 4.0)   # wie bot_hand.set_base (Nacharbeit K8)
                mean_s, peak = pick(e, "mean_s"), pick(e, "peak_2s")
                windows += int(pick(e, "windows") or 0)
                if mean_s is None or peak is None:
                    continue
                # VS PC 1.0 (E3) (2026-11-23), Integration: Spitzen-Budget wie die Hand (bot_hand._peak = max(1, floor(apm_peak2·s)),
                # SINNE-Abweichung 1) – sonst wäre jeder einzelne Befehl eines 1-Agenten-Platzes (s = 0,5 seit Nacharbeit K8) „drüber“
                # E4a (2026-11-23), Vertrag 2 (1a): die Hand meldet ihre Spitze (apm_peak_allowed = max(peak_floor 2, floor(peak2·s)))
                allowed = peak_allowed(g, p, row, s)
                q = max(mean_s / (float(row.get("apm_mean", 1.2)) * s), peak / allowed)
                worst = q if worst is None else max(worst, q)
                if q > 1.0 + 1e-9:
                    over.append("P%d %s/s · Spitze %s" % (p, fmt(mean_s, 2), fmt(peak, 0)))
        out.append(metric("Z14", "%s Befehlsraten (Anteil am Budget)" % word, None if worst is None else 100.0 * worst, "%", "≤ 100 %",
                          band(None if worst is None else worst <= 1.0 + 1e-9, windows, 30), windows,
                          "mean_s ≤ %s·s, peak_2s ≤ %s·s (s = Agenten/4)%s" % (fmt(float(row.get("apm_mean", 0)), 1),
                                                                             fmt(float(row.get("apm_peak2", 0)), 1),
                                                                             " · drüber: " + ", ".join(over[:4]) if over else ""),
                          {"level": lv}))
        # Z15 Stehanteil je Salve
        mix = row.get("gait_mix") if isinstance(row.get("gait_mix"), list) else [0.6, 0.32, 0.08]
        for which, label in (("all", "alle"), ("settled", "nach Stillstand")):
            shares, gn = gait_stats(mine, which)
            if shares is None:
                out.append(metric("Z15", "%s Gangart je Salve (%s)" % (word, label), None, "%", "%s/%s/%s %%" % tuple(
                    fmt(100.0 * float(x), 0) for x in mix[:3]), "–", 0, "keine Salven gezählt", {"level": lv}))
                continue
            dev = max(abs(shares[i] - 100.0 * float(mix[i])) for i in range(3))
            tol = 10.0 if gn >= 100 else (15.0 if gn >= 40 else None)
            lt = "GELB" if tol is None else ("GRÜN" if dev <= tol else "ROT")
            out.append(metric("Z15", "%s Gangart je Salve (%s)" % (word, label), shares[0], "%",
                              "%s/%s/%s %%" % tuple(fmt(100.0 * float(x), 0) for x in mix[:3]), lt, gn,
                              "stehen/gehen/rennen %s/%s/%s %% · größte Abweichung %s Punkte%s" % (
                                  fmt(shares[0]), fmt(shares[1]), fmt(shares[2]), fmt(dev),
                                  "" if tol is not None else " (unter 40 Salven: GELB)"), {"level": lv}))
        # Z20 Deckungsanteil
        cov = [pick(d, "cover_share", "cover") for _g, _p, _lv, d in mine]
        cov = [x * 100.0 if x <= 1.0 else x for x in cov if x is not None]
        cb = row.get("cover_band") if isinstance(row.get("cover_band"), list) else [0.25, 0.40]
        cv = median(cov)
        out.append(metric("Z20", "%s Deckungsanteil" % word, cv, "%", "%s–%s %%" % (fmt(100 * float(cb[0]), 0), fmt(100 * float(cb[1]), 0)),
                          band(None if cv is None else 100 * float(cb[0]) <= cv <= 100 * float(cb[1]), len(cov), 10), len(cov),
                          "Median je CPU-Platz", {"level": lv}))
        # Z21 Kopfquote
        heads = n_h = 0
        for g in games:
            for h in g.hits:
                sp = ival(h.get("sp"))
                if str(h.get("w") or "") in PRECISION and is_cpu(g, sp) and seat_level(g, sp) == lv:
                    n_h += 1
                    heads += h.get("head") is True
        hv = pct(heads, n_h)
        soll = head_soll(row)
        out.append(metric("Z21", "%s Kopfquote Gewehr" % word, hv, "%", "%s %% ± 10" % fmt(soll), band(
            None if hv is None else abs(hv - soll) <= 10.0, n_h, 100), n_h, "Soll P(h ≥ 1,44) aus head_mu/head_sigma; unter 100 GELB",
            {"level": lv}))
        # M23 Planwechsel je Minute je CPU, M24 Festhänger je Partie
        rates = []
        for g in games:
            if not has_bots(g):
                continue   # E2-Platzhalter ohne Director: keine Aussage über Planwechsel
            mins = max((g.duration_s() or g.end_t / 1000.0 or 0.0) / 60.0, 1e-6)
            for p, info in g.players.items():
                if info.get("cpu") and seat_level(g, p) == lv:
                    k = sum(1 for d in g.of("bot_plan") if ival(d.get("p")) == p)
                    rates.append(k / mins)
        for _g, _p, _lv, d in mine:
            v = pick(d, "plan_changes_min", "plan_changes_per_min", "plan_changes")
            if v is not None and not rates:
                rates.append(v)
        mx = max(rates) if rates else None
        out.append(metric("M23", "%s Planwechsel je Minute (max)" % word, mx, "/min", "≤ 4", band(None if mx is None else mx <= 4.0,
                          len(rates), 1), len(rates), "je CPU-Platz und Partie aus bot_plan", {"level": lv}))
        stuck_by_game = {}
        for g, _p, _lv, d in mine:
            stuck_by_game[id(g)] = stuck_by_game.get(id(g), 0) + int(pick(d, "stuck") or 0)
        sm = max(stuck_by_game.values()) if stuck_by_game else None
        out.append(metric("M24", "%s Festhänger je Partie (max)" % word, sm, "", "≤ 1", band(None if sm is None else sm <= 1,
                          len(stuck_by_game), 1), len(stuck_by_game), "Summe stuck der CPU-Plätze je Partie", {"level": lv}))
        # AUDIT bot_fog_reject = 0, fog_drop berichtet
        rej = sum(int(pick(d, "fog_rej", "bot_fog_reject") or 0) for _g, _p, _lv, d in mine)
        drop = sum(int(pick(d, "fog_drop") or 0) for _g, _p, _lv, d in mine)
        out.append(metric("AUDIT", "%s bot_fog_reject" % word, None if not mine else float(rej), "", "= 0",
                          "–" if not mine else ("GRÜN" if rej == 0 else "ROT"), seats_n, "fog_drop %d (berichtet)" % drop,
                          {"level": lv}))
        # Siegquote je Stufe (VS PC: alle Gegner von P1 sind CPU, stärkste Stufe)
        w = l_ = dr = 0
        for g in games:
            if not g.finished or not g.end or not has_bots(g):
                continue
            mine_t = team_of(g, 1)
            foes = [p for p in g.players if team_of(g, p) != mine_t]
            if not foes or not all(is_cpu(g, p) for p in foes):
                continue
            top = max((LEVELS.index(seat_level(g, p)) for p in foes if seat_level(g, p)), default=-1)
            if top < 0 or LEVELS[top] != lv:
                continue
            wt = num(g.end.get("winner_team"))
            if wt is None:
                continue
            if int(wt) == 0:
                dr += 1
            elif int(wt) == mine_t:
                w += 1
            else:
                l_ += 1
        wr = pct(w, w + l_ + dr)
        out.append(metric("WIN", "%s Siegquote Mensch (VS PC)" % word, wr, "%", "berichtet", "–" if wr is None else "GELB",
                          w + l_ + dr, "%d Siege · %d Niederlagen · %d DRAW (Ziele L2/L3/M20/M21 erst ab ~40 Partien)" % (w, l_, dr),
                          {"level": lv}))
        # M19 BOT FELT
        felt = [str(d.get("v") or "") for g in games for d in g.of("bot_felt") if str(d.get("lvl") or d.get("level") or "").lower() == lv]
        right = pct(sum(1 for v in felt if v == "right"), len(felt))
        out.append(metric("M19", "%s BOT FELT „RIGHT“" % word, right, "%", "≥ 60 %", band(None if right is None else right >= 60.0,
                          len(felt), 10), len(felt), "TOO EASY %d · RIGHT %d · TOO HARD %d" % (
                              felt.count("too_easy"), felt.count("right"), felt.count("too_hard")), {"level": lv}))
    # M25 = M7 nur für Schützen auf CPU-Plätzen
    yes = n = 0
    for g in games:
        for d in g.deaths:
            if str(d.get("cause")) not in PLAYER_KILL or not is_cpu(g, ival(d.get("kp"))):
                continue
            a = announced(g, d)
            if a is None:
                continue
            n += 1
            yes += a
    v = pct(yes, n)
    out.append(metric("M25", "angekündigter Tod, Schütze CPU", v, "%", "≥ 85 %", light(v, 85, None), n, "%d von %d" % (yes, n)))
    # M10 je Seite (GESUCHT-Zeit CPU gegen Mensch, ±10 Punkte)
    side = {True: [0, 0], False: [0, 0]}
    for g in games:
        if g.map in NO_POLICE_MAPS or not g.agents:
            continue
        died = {}
        for d in g.deaths:
            died.setdefault(ival(d.get("victim")), ival(d.get("t")))
        heat = g.of("heat")
        for aid, p in g.agents.items():
            end = died.get(aid, g.end_t)
            cpu = is_cpu(g, p)
            side[cpu][1] += max(0, end)
            stage, since = 0, 0
            for h in [x for x in heat if ival(x.get("agent")) == aid]:
                t = min(ival(h.get("t")), end)
                if stage >= 2:
                    side[cpu][0] += max(0, t - since)
                stage, since = ival(h.get("stage")), t
            if stage >= 2:
                side[cpu][0] += max(0, end - since)
    vc, vh = pct(side[True][0], side[True][1]), pct(side[False][0], side[False][1])
    gap = None if vc is None or vh is None else abs(vc - vh)
    out.append(metric("M10S", "GESUCHT-Zeit CPU gegen Mensch", gap, "Punkte", "≤ 10", light(gap, None, 10), 0,
                      "CPU %s %% · Mensch %s %% (nur Karten mit Polizei)" % (fmt(vc), fmt(vh))))
    # M17 kleinere Seite (2 Teams mit verschieden vielen Plätzen)
    w = n = 0
    for g in games:
        if not g.finished or not g.end or num(g.end.get("winner_team")) is None:
            continue
        sizes = {}
        for p in g.players:
            sizes[team_of(g, p)] = sizes.get(team_of(g, p), 0) + 1
        if len(sizes) != 2 or len(set(sizes.values())) != 2:
            continue
        small = min(sizes, key=lambda t: sizes[t])
        wt = int(num(g.end.get("winner_team")))
        if wt == 0:
            continue
        n += 1
        w += wt == small
    v = pct(w, n)
    out.append(metric("M17", "Siegquote der kleineren Seite", v, "%", "40–60 %", light(v, 40, 60), n,
                      "Partien mit 2 Teams verschiedener Platzzahl, ohne DRAW"))
    # Befehlsraten Mensch gegen CPU (gleicher Zähler) → Vorschlag Z14
    hum, cpu_by = [], {}
    for g in games:
        for p, cpu, e in cmd_rate_rows(g):
            s = max(0.5, ival((g.players.get(p) or {}).get("agents"), 4) / 4.0)   # wie bot_hand.set_base (Nacharbeit K8)
            m_ = pick(e, "mean_s")
            if m_ is None:
                continue
            if cpu:
                cpu_by.setdefault(seat_level(g, p) or "?", []).append(m_ / s)
            else:
                hum.append(m_ / s)
    h50, h90 = median(hum), quantile(hum, 0.9)
    cpu_txt = " · ".join("%s %s" % (k.upper(), fmt(median(v), 2)) for k, v in sorted(cpu_by.items())) or "keine CPU-Zeilen"
    out.append(metric("RATES", "Befehle/s je 4 Agenten: Mensch p50", h50, "/s", "berichtet", "–" if h50 is None else "GELB", len(hum),
                      "Mensch p90 %s · CPU (Median) %s · Vorschlag Z14: MEDIUM apm_mean ≈ %s, IMPOSSIBLE ≈ %s" % (
                          fmt(h90, 2), cpu_txt, fmt(h50, 2), fmt(h90, 2))))
    # Kopfquote Mensch gegen CPU + 90. Perzentil der Menschen (→ HEAD_CAP_RATE ab 200 Treffern)
    per_h, hh, hn, ch, cn = [], 0, 0, 0, 0
    for g in games:
        by_p = {}
        for h in g.hits:
            if str(h.get("w") or "") not in PRECISION:
                continue
            sp = ival(h.get("sp"))
            if sp < 1:
                continue
            if is_cpu(g, sp):
                cn += 1
                ch += h.get("head") is True
            else:
                hn += 1
                hh += h.get("head") is True
                b = by_p.setdefault(sp, [0, 0])
                b[0] += h.get("head") is True
                b[1] += 1
        per_h.extend(100.0 * a / b for a, b in by_p.values() if b >= 10)
    q90 = quantile(per_h, 0.9)
    out.append(metric("HEAD", "Kopfquote Gewehr Mensch", pct(hh, hn), "%", "berichtet", "–" if not hn else "GELB", hn,
                      "CPU %s %% (n %d) · 90. Perzentil Mensch %s %% → HEAD_CAP_RATE %s" % (
                          fmt(pct(ch, cn)), cn, fmt(q90), ("≈ %s" % fmt(q90 / 100.0, 3)) if hn >= 200 and q90 is not None
                          else "noch nicht (ab 200 Menschentreffern)")))
    ai_maps = sorted({str(g.start.get("ai_map")) for g in games if g.start.get("ai_map") is not None})
    return out, {"levels_from": src, "bot_end_rows": len(ends), "ai_map": ai_maps}


# ----------------------------------------------------------------------------------------------------------------------
#  E4A (2026-11-23), Vertrag e4 7.4/7.6 – Felder: bot_end.first_seen_ms/first_team_ms/first_line_ms/first_hit_ms/first_public (Bot-Uhr
#  ms, −1 = keiner), bot_end.apm_peak_allowed, bot_end.side_rates {Team: {mean, peak2}}, cmd_rates.peak_2s, start.sides/ranked,
#  start.players[i].handicap {health, agents}, hit.sp/vp, end.places {Team: Platz}, end.pay {"<p>": {base, place_bonus, kills, factor,
#  hcp}}, Zeile last_two {left_s}
# ----------------------------------------------------------------------------------------------------------------------

PEAK_FLOOR = 2                                    # BOT_FIXED.peak_floor (Spiegel, falls bot_end kein apm_peak_allowed trägt)
PUBLIC_HIDE = 0.3                                 # BOT_FIXED.public_hide: Kontakte darüber zählen getrennt (Stadtregel)
Z2_BAND = {"easy": (4.0, 5.5), "medium": (3.0, 4.5), "hard": (3.0, 4.5), "impossible": (3.0, 4.5)}
Z5_BAND = {"easy": (25.0, 45.0), "medium": (50.0, 70.0), "hard": (65.0, 85.0), "impossible": (80.0, 100.0)}
SIDE_CAP = (2.5, 5.0)                             # BOT_FIXED.side_apm_cap / side_peak_cap
LAST_TWO_S = 90
PLACE_BONUS = [1000, 600, 350, 200]               # Spiegel von MpTuning.PLACE_BONUS (letzter Platz immer 200)


def bot_end_of(g, p):
    for d in g.of("bot_end"):
        if ival(d.get("p")) == p:
            return d
    return None


def peak_allowed(g, p, row, s):
    """Erlaubte Befehlsspitze je 2 s eines CPU-Platzes: bot_end.apm_peak_allowed, sonst max(peak_floor, floor(apm_peak2 · s))"""
    be = bot_end_of(g, p)
    v = num((be or {}).get("apm_peak_allowed"))
    if v is not None and v > 0:
        return float(v)
    return float(max(PEAK_FLOOR, math.floor(float(row.get("apm_peak2", 3.0)) * s + 1e-4)))


def sides_of(g):
    n = ival(g.start.get("sides"), 0)
    if n <= 0:
        n = len({team_of(g, p) for p in g.players})
    return n


def is_1v3(g):
    sizes = {}
    for p in g.players:
        sizes[team_of(g, p)] = sizes.get(team_of(g, p), 0) + 1
    return sorted(sizes.values()) == [1, 3]


def hcp_of(g, p):
    """(Gesundheit %, Zusatzagenten) des Platzes aus start.players[i].handicap; ohne {100, 0}"""
    h = (g.players.get(p) or {}).get("handicap")
    if not isinstance(h, dict):
        return 100, 0
    return ival(h.get("health"), 100) or 100, ival(h.get("agents"), 0)


def place_bonus(place, sides):
    if place < 1 or place >= sides or place > len(PLACE_BONUS):
        return PLACE_BONUS[-1]
    return PLACE_BONUS[place - 1]


def handicap_pay(h, n, k):
    hh = h if h > 0 else 100
    share = float(max(n, 0)) / float(max(n, 0) + max(k, 0)) if max(n, 0) + max(k, 0) > 0 else 1.0
    return min(1.0, 100.0 / hh) * share


def _ms_list(d, key):
    v = d.get(key)
    return [ival(x, -1) for x in v] if isinstance(v, list) else []


def contacts(d):
    """[(seen, team, line, hit, public)] eines bot_end (Listen gleich lang; −1 = keiner)"""
    seen, team, line, hit = (_ms_list(d, k) for k in ("first_seen_ms", "first_team_ms", "first_line_ms", "first_hit_ms"))
    pub = d.get("first_public") if isinstance(d.get("first_public"), list) else []
    out = []
    for i in range(len(seen)):
        out.append((seen[i], team[i] if i < len(team) else -1, line[i] if i < len(line) else -1,
                    hit[i] if i < len(hit) else -1, float(num(pub[i]) or 0.0) if i < len(pub) else 0.0))
    return out


def e4a(games):
    rows, _src = load_levels()
    out = []
    # --- Z2 je Stufe: schlechtester Platz; nur 1v3, wenn vorhanden
    pool = [g for g in games if is_1v3(g)] or games
    only = "nur 1v3" if pool is not games else "alle Partien (kein 1v3 im Ordner)"
    for lv in LEVELS:
        word = lv.upper()
        seats, notes = [], []
        line_d, team_d, pub_d, no_hit, few = [], [], [], 0, 0
        for g in pool:
            for d in g.of("bot_end"):
                p = ival(d.get("p"))
                if seat_level(g, p, d) != lv:
                    continue
                vals = []
                for seen, team, line, hit, pub in contacts(d):
                    if seen < 0:
                        continue
                    if hit < 0:
                        no_hit += 1
                        continue
                    if pub >= PUBLIC_HIDE:
                        pub_d.append(max(0, hit - seen) / 1000.0)
                        continue
                    vals.append(max(0, hit - seen) / 1000.0)
                    if line >= 0 and hit >= line:
                        line_d.append((hit - line) / 1000.0)
                    if team >= 0 and hit >= team:
                        team_d.append((hit - team) / 1000.0)
                if vals:
                    seats.append(median(vals))
                    notes.append("P%d %s s (n %d)" % (p, fmt(median(vals), 2), len(vals)))
                if len(vals) < 3:
                    few += 1
        grn, yel = Z2_BAND[lv]
        worst = max(seats) if seats else None
        lt = "–" if worst is None else ("GRÜN" if worst <= grn else ("GELB" if worst <= yel else "ROT"))
        if lt == "GRÜN" and few:
            lt = "GELB"
        out.append(metric("Z2", "%s Sicht → Treffer (schlechtester Platz)" % word, worst, "s", "≤ %s s" % fmt(grn, 1), lt, len(seats),
                          "%s · %s · Linie→Treffer %s s · Teamsicht→Treffer %s s · öffentlich (≥ %s) %s s n %d · ohne Treffer %d%s" % (
                              only, ", ".join(notes) or "keine Kontakte", fmt(median(line_d), 2), fmt(median(team_d), 2),
                              fmt(PUBLIC_HIDE, 1), fmt(median(pub_d), 2), len(pub_d), no_hit,
                              " · %d Plätze < 3 Kontakte (GELB)" % few if few else ""), {"level": lv}))
    # --- Z5 Stehanteil je Stufe (alle Salven)
    ends = bot_ends(games)
    for lv in LEVELS:
        mine = [e for e in ends if e[2] == lv]
        shares, gn = gait_stats(mine, "all")
        lo, hi = Z5_BAND[lv]
        v = None if shares is None else shares[0]
        lt = "–" if v is None else ("GELB" if gn < 40 else ("GRÜN" if lo <= v <= hi else "ROT"))
        out.append(metric("Z5", "%s Stehanteil (alle Salven)" % lv.upper(), v, "%", "%s–%s %%" % (fmt(lo, 0), fmt(hi, 0)), lt, gn,
                          "stehen/gehen/rennen %s %%%s" % ("/".join(fmt(x) for x in shares) if shares else "–",
                                                          " · n < 40: GELB" if shares is not None and gn < 40 else ""),
                          {"level": lv}))
    # --- Z6S Spitze gegen erlaubte Spitze, alle CPU-Plätze
    over, n_seats = [], 0
    for g in games:
        for p, cpu, e in cmd_rate_rows(g):
            if not cpu:
                continue
            peak = pick(e, "peak_2s")
            be = bot_end_of(g, p)
            allowed = num((be or {}).get("apm_peak_allowed"))
            if peak is None or allowed is None:
                continue
            n_seats += 1
            if peak > float(allowed) + 1e-9:
                over.append("%s P%d %s > %s" % (g.map, p, fmt(peak, 0), fmt(float(allowed), 0)))
    out.append(metric("Z6S", "Spitze ≤ apm_peak_allowed (alle CPU-Plätze)", None if not n_seats else float(len(over)), "Plätze drüber",
                      "= 0", "–" if not n_seats else ("GRÜN" if not over else "ROT"), n_seats,
                      ", ".join(over[:6]) or "alle im Budget"))
    # --- SIDE Seitensumme je CPU-Team
    worst_m = worst_p = None
    txt, src, fb_used, fb_mean_bad = [], "side_rates", False, False
    for g in games:
        teams = {}
        fb = False
        for d in g.of("bot_end"):
            sr = d.get("side_rates")
            if isinstance(sr, dict):
                for t, v in sr.items():
                    if isinstance(v, dict):
                        m_, pk = pick(v, "mean", "mean_s"), pick(v, "peak2", "peak_2s")
                        old = teams.get(str(t), (None, None))
                        teams[str(t)] = (m_ if old[0] is None else max(old[0], m_ or 0.0),
                                         pk if old[1] is None else max(old[1], pk or 0.0))
        if not teams:   # Rückfall: Summe aus cmd_rates (Spitzen-Summe ist eine Obergrenze)
            for p, cpu, e in cmd_rate_rows(g):
                if not cpu:
                    continue
                t = str(team_of(g, p))
                m_, pk = pick(e, "mean_s") or 0.0, pick(e, "peak_2s") or 0.0
                old = teams.get(t, (0.0, 0.0))
                teams[t] = ((old[0] or 0.0) + m_, (old[1] or 0.0) + pk)
                fb = True
        for t, (m_, pk) in sorted(teams.items()):
            if fb:
                # die Spitzen-Summe ist nur eine Obergrenze – sie entscheidet nicht, das Mittel schon
                fb_used = True
                fb_mean_bad = fb_mean_bad or (m_ or 0.0) > SIDE_CAP[0] + 1e-9
            else:
                if m_ is not None:
                    worst_m = m_ if worst_m is None else max(worst_m, m_)
                if pk is not None:
                    worst_p = pk if worst_p is None else max(worst_p, pk)
            txt.append("%s T%s %s/s · %s%s" % (g.map, t, fmt(m_, 2), fmt(pk, 0), " (cmd_rates-Summe)" if fb else ""))
    ok = None if worst_m is None else (worst_m <= SIDE_CAP[0] + 1e-9 and (worst_p or 0.0) <= SIDE_CAP[1] + 1e-9)
    lt = "–" if ok is None else ("GRÜN" if ok else "ROT")
    if fb_used:
        src = "side_rates + cmd_rates-Summe (Spitze dort nur Obergrenze)" if worst_m is not None else "cmd_rates-Summe (Spitze nur Obergrenze)"
        lt = "ROT" if fb_mean_bad or lt == "ROT" else "GELB"
    out.append(metric("SIDE", "Seitensumme Befehle je CPU-Team (max)", worst_m, "/s", "≤ 2,5/s · ≤ 5 je 2 s", lt, len(txt),
                      "Spitze max %s · Quelle %s · %s" % (fmt(worst_p, 0), src, ", ".join(txt[:6]))))
    # --- M18 FFA: CPU-Treffer auf Menschen gegen den fairen Anteil
    hum = tot = 0
    exp_sum = 0.0
    for g in games:
        if sides_of(g) < 3:
            continue
        for h in g.hits:
            sp, vp = ival(h.get("sp")), ival(h.get("vp"))
            if sp < 1 or vp < 1 or not is_cpu(g, sp) or team_of(g, vp) == team_of(g, sp):
                continue
            opp = {team_of(g, q) for q in g.players if team_of(g, q) != team_of(g, sp)}
            hum_t = {team_of(g, q) for q in g.players if team_of(g, q) != team_of(g, sp) and not is_cpu(g, q)}
            if not opp:
                continue
            tot += 1
            hum += not is_cpu(g, vp)
            exp_sum += float(len(hum_t)) / float(len(opp))
    v = pct(hum, tot)
    expv = 100.0 * exp_sum / tot if tot else None
    dev = None if v is None else abs(v - expv)
    out.append(metric("M18", "FFA: CPU-Treffer auf Menschen", v, "%", "fair ± 10", "–" if dev is None else
                      ("GRÜN" if dev <= 10.0 else ("GELB" if dev <= 15.0 else "ROT")), tot,
                      "fairer Anteil %s %% · Abweichung %s Punkte · berichtet; verzerrt, wenn die Menschen passiv sind (Notwehr im Treiber)" % (
                          fmt(expv), fmt(dev))))
    # --- FFA Plätze, Platzbonus, LAST TWO
    ffa = [g for g in games if sides_of(g) >= 3]
    bad_bonus, n_pay, lt_rows, lt_bad, place_txt = [], 0, 0, 0, []
    for g in ffa:
        places = (g.end or {}).get("places") if g.end else None
        sides = sides_of(g)
        if isinstance(places, dict):
            place_txt.append("%s %s" % (g.map, " · ".join("T%s %s" % (t, pl) for t, pl in sorted(places.items(), key=lambda kv: ival(kv[1])))))
            pay = (g.end or {}).get("pay")
            if isinstance(pay, dict):
                for ps, parts in pay.items():
                    if not isinstance(parts, dict):
                        continue
                    p = ival(ps)
                    pl = ival(places.get(str(team_of(g, p))), 0)
                    want = place_bonus(pl, sides)
                    n_pay += 1
                    if ival(parts.get("place_bonus"), -1) != want:
                        bad_bonus.append("%s P%d Platz %d: %s statt %d" % (g.map, p, pl, parts.get("place_bonus"), want))
        for d in g.of("last_two"):
            lt_rows += 1
            if ival(d.get("left_s"), 999) > LAST_TWO_S:
                lt_bad += 1
    out.append(metric("FFA", "Platzbonus je Spieler stimmt", None if not n_pay else 100.0 * (n_pay - len(bad_bonus)) / n_pay, "%",
                      "100 %", "–" if not n_pay else ("GRÜN" if not bad_bonus else "ROT"), n_pay,
                      "%d FFA-Partien · %s%s" % (len(ffa), " | ".join(place_txt[:4]) or "keine Plätze",
                                                 " · falsch: " + ", ".join(bad_bonus[:4]) if bad_bonus else "")))
    out.append(metric("L2", "LAST TWO: Restzeit ≤ 90 s", None if not lt_rows else float(lt_rows - lt_bad), "Zeilen", "alle",
                      "–" if not lt_rows else ("GRÜN" if not lt_bad else "ROT"), lt_rows,
                      "left_s %s" % ", ".join(str(ival(d.get("left_s"), -1)) for g in ffa for d in g.of("last_two")) if lt_rows else
                      "keine Zeile last_two"))
    # --- HCP: UNRANKED und PAY-Faktor
    n_g = unr = 0
    n_f = 0
    bad_f = []
    for g in games:
        hc = [p for p in g.players if hcp_of(g, p) != (100, 0)]
        if not hc:
            continue
        n_g += 1
        unr += g.ranked is not True
        pay = (g.end or {}).get("pay") if g.end else None
        if not isinstance(pay, dict):
            continue
        for p in g.players:
            parts = pay.get(str(p))
            if not isinstance(parts, dict) or num(parts.get("hcp")) is None:
                continue
            h, k = hcp_of(g, p)
            agents = ival((g.players.get(p) or {}).get("agents"), 4)
            want = handicap_pay(h, max(1, agents - k), k)
            n_f += 1
            if abs(float(num(parts.get("hcp"))) - want) > 0.005:
                bad_f.append("P%d %s statt %s" % (p, fmt(float(num(parts.get("hcp"))), 2), fmt(want, 2)))
    ok = None if not n_g else (unr == n_g and not bad_f)
    out.append(metric("HCP", "HANDICAP: UNRANKED + PAY-Faktor", None if not n_g else 100.0 * unr / n_g, "% UNRANKED", "100 %",
                      "–" if ok is None else ("GRÜN" if ok else "ROT"), n_g,
                      "%d/%d Partien UNRANKED · PAY-Faktor %d/%d richtig%s" % (unr, n_g, n_f - len(bad_f), n_f,
                                                                           " · falsch: " + ", ".join(bad_f[:4]) if bad_f else "")))
    return out


def report(folder):
    files, games, bad, lines = read_games(folder)
    fin = [g for g in games if g.finished]
    metrics = []
    for f in (m1, m2, m4, m5, m6, m7, m8, m9, m10, m12, m15):
        metrics.extend(f(games))
    glist = []
    for g in games:
        glist.append({"file": os.path.basename(g.path), "map": g.map, "mode": g.mode, "game": g.game_no,
                      "ranked": g.ranked, "open_city": g.open_city, "gear": g.gear,
                      "winner": g.winner, "why": (g.end or {}).get("why"), "time_s": g.duration_s(),
                      "deaths": len(g.deaths), "hits": len(g.hits), "ended": g.finished, "quit": g.quit is not None,
                      "deaths_from_hits": g.deaths_from_hits,
                      # E4a (2026-11-23): Seiten, Plätze, LAST TWO, HANDICAP
                      "sides": sides_of(g), "places": (g.end or {}).get("places") if g.end else None,
                      "last_two": bool(g.of("last_two")), "handicap": any(hcp_of(g, p) != (100, 0) for p in g.players)})
    bots_metrics, bots_info = bots(games)   # VS PC 1.0 (E3) (2026-11-23): Abschnitt BOTS (Vertrag e3 10.12)
    return {"folder": os.path.abspath(folder), "files": len(files), "lines": lines, "bad_lines": bad, "games": len(games),
            "finished": len(fin), "ranked": sum(1 for g in games if g.ranked is True), "note": NOTE,
            "metrics": metrics, "game_list": glist, "bots": bots_metrics, "bots_info": bots_info,
            "e4a": e4a(games)}   # E4a (2026-11-23): Abschnitt E4A (Vertrag e4 7.4)


# ----------------------------------------------------------------------------------------------------------------------
#  Ausgabe
# ----------------------------------------------------------------------------------------------------------------------

def fmt(v, digits=1):
    if v is None:
        return "–"
    return ("%.*f" % (digits, v)).replace(".", ",")


def fmt_value(m):
    v, u = m["value"], m["unit"]
    if v is None:
        return "–"
    if u == "s" and m["id"] == "M4":
        s = int(round(v))
        return "%d:%02d min" % (s // 60, s % 60)
    if u == "%":
        return fmt(v) + " %"
    if u == "s":
        return fmt(v, 2) + " s"
    return fmt(v, 2) + " " + u


def print_text(r):
    print("MP-REPORT · %s" % r["folder"])
    print("%d Dateien, %d Partien (%d beendet, %d RANKED), %d Zeilen%s · Hinweis: %s" % (
        r["files"], r["games"], r["finished"], r["ranked"], r["lines"],
        ", %d kaputte Zeilen übersprungen" % r["bad_lines"] if r["bad_lines"] else "", r["note"]))
    print()
    print("%-4s %-40s %-13s %-12s %-6s %5s  %s" % ("", "Messgröße", "Wert", "Ziel", "Ampel", "n", "Basis"))
    for m in r["metrics"]:
        print("%-4s %-40s %-13s %-12s %-6s %5d  %s" % (m["id"], m["name"][:40], fmt_value(m), m["target"], m["light"], m["n"],
                                                     m["note"]))
        if m.get("per_weapon"):
            print("     %s" % " · ".join("%s %s s (%d)" % (w, fmt(x["median_s"], 2), x["n"]) for w, x in m["per_weapon"].items()))
    print()
    # VS PC 1.0 (E3) (2026-11-23): Abschnitt BOTS je Stufe (Vertrag e3 10.12)
    info = r.get("bots_info") or {}
    print("BOTS · Stufenwerte aus %s · %d bot_end-Zeilen · ai_map %s · sinnvoll nach je ~10 Partien" % (
        info.get("levels_from", "–"), int(info.get("bot_end_rows", 0)), ", ".join(info.get("ai_map") or []) or "–"))
    print("%-5s %-40s %-13s %-14s %-6s %5s  %s" % ("", "Messgröße", "Wert", "Ziel", "Ampel", "n", "Basis"))
    for m in r.get("bots") or []:
        print("%-5s %-40s %-13s %-14s %-6s %5d  %s" % (m["id"], m["name"][:40], fmt_value(m), m["target"][:14], m["light"], m["n"],
                                                     m["note"]))
    print()
    # E4a (2026-11-23): Abschnitt E4A (Z2-Hauptwert, Z5, Z6S, Seitensumme, M18, FFA, LAST TWO, HANDICAP)
    print("E4A · Kontakte, Stehanteil, Spitzen, Seitendeckel, jeder gegen jeden, HANDICAP")
    print("%-5s %-40s %-13s %-14s %-6s %5s  %s" % ("", "Messgröße", "Wert", "Ziel", "Ampel", "n", "Basis"))
    for m in r.get("e4a") or []:
        print("%-5s %-40s %-13s %-14s %-6s %5d  %s" % (m["id"], m["name"][:40], fmt_value(m), m["target"][:14], m["light"], m["n"],
                                                     m["note"]))
    print()
    print("Partien:")
    for i, g in enumerate(r["game_list"]):
        if i >= 30:
            print("  … %d weitere" % (len(r["game_list"]) - 30))
            break
        t = g["time_s"]
        print("  %-28s %-12s Spiel %d %-8s %-12s Sieger %-4s %-12s %-9s Tode %d%s%s" % (
            g["file"][:28], g["map"][:12], g["game"], "RANKED" if g["ranked"] is True else "UNRANKED",
            "OPEN CITY" if g["open_city"] else g["mode"], "–" if g["winner"] is None else ("DRAW" if g["winner"] == 0 else "P%d" % g["winner"]),
            str(g["why"] or ("ohne Ende" if not g["ended"] else "–"))[:12],
            "–" if t is None else "%d:%02d" % (int(t) // 60, int(t) % 60), g["deaths"],
            " (aus Treffern)" if g["deaths_from_hits"] else "",
            # E4a (2026-11-23): FFA-Plätze, LAST TWO, HANDICAP
            ("" if g.get("sides", 2) < 3 else " · %d SEITEN Plätze %s%s" % (g["sides"], g.get("places") or "–",
                                                                         " · LAST TWO" if g.get("last_two") else ""))
            + (" · HANDICAP" if g.get("handicap") else "")))


def main(argv):
    args = [a for a in argv[1:] if not a.startswith("--")]
    as_json = "--json" in argv[1:]
    if len(args) != 1 or not os.path.isdir(args[0]):
        print("Aufruf: python tools/mp_report.py <ordner mit *.jsonl> [--json]", file=sys.stderr)
        return 2
    r = report(args[0])
    if as_json:
        json.dump(r, sys.stdout, ensure_ascii=False, indent=1)
        print()
    else:
        print_text(r)
    return 0


if __name__ == "__main__":
    try:
        sys.stdout.reconfigure(encoding="utf-8")
    except (AttributeError, ValueError):
        pass
    sys.exit(main(sys.argv))
