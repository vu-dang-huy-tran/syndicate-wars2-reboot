#!/usr/bin/env python3
"""swars_objects_catalog.py – Schritt 4: den durchsuchbaren Katalog assets/swars_objects/catalog.json schreiben.

Quellen:
  assets/swars_objects/scan.json      Maße, Dreiecke, Materialanteile, Farben, Kollision (swars_objects_scan.py)
  tools/swars_objects_labels.py       von Hand vergebene Namen und Beschreibungen: jedes Objekt wurde auf
                                      Kontaktbögen angesehen (Arten in KINDS, je Objekt LABELS)

Je Objekt entstehen name_en/name_de, category, description_en/description_de (was man sieht, dazu Größe und
Materialien) und tags auf Deutsch UND Englisch mit Synonymen (Mann/Figur/Statue, Kugel/Ball/Globus ...), damit
die Suche im Editor ("mann hält kugel") das Richtige findet. Die Suche selbst steht in scripts/world/swars_objects.gd.

Aufruf:  python tools/swars_objects_catalog.py
"""

from __future__ import annotations

import colorsys
import importlib
import json
import re
import sys
from pathlib import Path

GAME = Path(__file__).resolve().parent.parent
OUT = GAME / "assets" / "swars_objects"
RES = "res://assets/swars_objects/"
sys.path.insert(0, str(Path(__file__).resolve().parent))

## SW-Gebäudetyp -> (Kategorie, Name EN, Name DE, Stichwörter)
TYPE_INFO = {
    "standard": ("building", "Building", "Gebäude", "building gebaeude haus house"),
    "train_track": ("train track", "Train track piece", "Gleisstück", "train track rail railway monorail gleis schiene "
                    "bahn einschienenbahn zug"),
    "shuttle_loader": ("shuttle tube", "Shuttle tube piece", "Transportröhrenstück", "shuttle tube pipe transport "
                       "roehre rohr transportroehre"),
    "bezier_road": ("road piece", "Elevated road piece", "Hochstraßenstück", "road elevated highway bridge street "
                    "strasse hochstrasse bruecke fahrbahn"),
    "billboard": ("billboard", "Billboard", "Werbetafel", "billboard screen advert ad video werbung werbetafel "
                  "bildschirm videowand reklame"),
    "gate": ("gate", "Gate", "Tor", "gate barrier checkpoint tor schranke sperre kontrollpunkt"),
    "dome": ("dome", "Dome", "Kuppel", "dome cupola kuppel"),
    "mounted_gun": ("weapon mount", "Mounted gun", "Geschützstellung", "gun turret cannon weapon mounted geschuetz "
                    "kanone waffe turm stellung"),
    "rotor": ("rotor", "Rotor", "Rotor", "rotor fan propeller wind turbine windrad luefter propeller"),
    "train_station": ("train station", "Train station", "Bahnhof", "train station platform bahnhof bahnsteig "
                      "haltestelle"),
    "none": ("prop", "Object", "Objekt", "object prop objekt"),
    "object": ("prop", "Object", "Objekt", "object prop objekt"),
}

## Unbeschriftete Objekte dieser Typen bekommen die Art ihres Typs (alle Gleisstücke, Röhren, Hochstraßen sehen gleich aus)
FALLBACK_KIND = {"train_track": "track", "shuttle_loader": "tube", "bezier_road": "road", "billboard": "billboard",
                 "gate": "gate", "dome": "dome", "mounted_gun": "gun", "rotor": "rotor", "train_station": "station"}

## Material (material_map.json) -> (EN, DE, Stichwörter)
MATERIAL_WORDS = {
    "concrete": ("concrete", "Beton", "concrete beton stein stone"),
    "metal": ("metal", "Metall", "metal metall stahl steel"),
    "metal_polished": ("chrome", "Chrom", "chrome chrom polished"),
    "painted": ("painted panels", "lackierte Flächen", "painted lackiert farbig"),
    "wood": ("wood", "Holz", "wood holz"),
    "brick": ("brick", "Ziegel", "brick ziegel backstein klinker"),
    "rubble": ("rubble", "Trümmer", "rubble ruin damaged truemmer ruine kaputt beschaedigt"),
    "window": ("windows", "Fenster", "windows fenster"),
    "window_lit": ("lit windows", "beleuchtete Fenster", "windows lit fenster beleuchtet"),
    "sign_lit": ("neon sign", "Leuchtreklame", "neon sign lettering leuchtreklame leuchtschrift schild schrift"),
    "lamp": ("lights", "Lampen", "lights lamps lichter lampen leuchten"),
    "light_blink": ("blinking lights", "Blinklichter", "blinking lights blinklicht"),
    "glass": ("glass", "Glas", "glass glas transparent durchsichtig"),
    "grate": ("grating", "Gitter", "grating grille mesh fence gitter zaun"),
    "screen": ("video screen", "Videowand", "screen video bildschirm videowand"),
    "water": ("water", "Wasser", "water wasser"),
    "asphalt": ("asphalt", "Asphalt", "asphalt road strasse fahrbahn"),
    "pavement": ("paving", "Pflaster", "pavement paving pflaster gehweg platten"),
    "grass": ("greenery", "Grün", "grass plants green gras pflanzen gruen"),
    "dirt": ("earth", "Erde", "dirt earth soil erde boden"),
    "marking": ("markings", "Markierungen", "markings hazard stripes markierung warnstreifen"),
    "marking_lit": ("lit markings", "Leuchtmarkierungen", "markings lit leuchtmarkierung"),
    "dark": ("dark openings", "dunkle Öffnungen", "dark opening dunkel oeffnung"),
    "flat": ("plain panels", "glatte Flächen", ""),
}


def colour_name(rgb):
    r, g, b = [c / 255.0 for c in rgb]
    h, s, v = colorsys.rgb_to_hsv(r, g, b)
    h *= 360.0
    if v < 0.2:
        return ("black", "schwarz")
    if s < 0.16:
        if v > 0.72:
            return ("white", "weiß")
        if v < 0.35:
            return ("dark grey", "dunkelgrau")
        return ("grey", "grau")
    if (h < 18 or h >= 345):
        return ("red", "rot") if v > 0.35 else ("dark red", "dunkelrot")
    if h < 45:
        return ("brown", "braun") if v < 0.62 else ("orange", "orange")
    if h < 70:
        return ("olive", "oliv") if v < 0.5 else ("yellow", "gelb")
    if h < 165:
        return ("green", "grün")
    if h < 200:
        return ("teal", "türkis")
    if h < 260:
        return ("blue", "blau")
    if h < 300:
        return ("purple", "lila")
    return ("pink", "pink")


def height_words(h):
    if h < 2.5:
        return ("tiny", "winzig", "small klein mini")
    if h < 6:
        return ("low", "niedrig", "low niedrig flach")
    if h < 15:
        return ("mid-size", "mittelhoch", "medium mittel")
    if h < 25:
        return ("tall", "hoch", "tall hoch")
    return ("very tall", "sehr hoch", "tall high-rise skyscraper hoch hochhaus wolkenkratzer")


## Suchindex wie scripts/world/swars_objects.gd (_fold, _stem): muss dort genau gleich gerechnet werden, damit die
## Stammformen der Suchwörter zu den vorberechneten passen.
SEARCH_PAIRS = [("ä", "a"), ("ö", "o"), ("ü", "u"), ("ß", "ss"), ("ae", "a"), ("oe", "o"), ("ue", "u"),
                ("é", "e"), ("è", "e"), ("á", "a"), ("à", "a"), ("ó", "o"), ("í", "i")]
SUFFIXES = ["ungen", "ung", "ern", "ing", "en", "er", "es", "em", "ed", "e", "n", "s"]


def search_stems(text: str) -> str:
    t = text.lower()
    for a, b in SEARCH_PAIRS:
        t = t.replace(a, b)
    t = re.sub(r"[^a-z0-9]+", " ", t)
    out = []
    for w in t.split():
        for suf in SUFFIXES:
            if len(w) - len(suf) >= 3 and w.endswith(suf):
                w = w[:-len(suf)]
                break
        out.append(w)
    return " " + " ".join(out) + " "


def fold(text: str) -> str:
    t = text.lower()
    for a, b in (("ä", "ae"), ("ö", "oe"), ("ü", "ue"), ("ß", "ss")):
        t = t.replace(a, b)
    return t


def main():
    scan = json.loads((OUT / "scan.json").read_text(encoding="utf-8"))
    try:
        labels_mod = importlib.import_module("swars_objects_labels")
        kinds = getattr(labels_mod, "KINDS", {})
        labels = getattr(labels_mod, "LABELS", {})
    except ModuleNotFoundError:
        kinds, labels = {}, {}
    objects = []
    missing = 0
    for o in scan["objects"]:
        oid = o["id"]
        typ = o["type"]
        cat, tname_en, tname_de, ttags = TYPE_INFO.get(typ, TYPE_INFO["object"])
        size = o["size"]
        col_en, col_de = colour_name(o["colour"])
        hw_en, hw_de, hw_tags = height_words(size[1])
        mats = [m for m in o["materials"] if m not in ("flat",)][:4]
        mat_en = [MATERIAL_WORDS[m][0] for m in mats if m in MATERIAL_WORDS]
        mat_de = [MATERIAL_WORDS[m][1] for m in mats if m in MATERIAL_WORDS]
        mat_tags = " ".join(MATERIAL_WORDS[m][2] for m in o["materials"] if m in MATERIAL_WORDS)
        lab = labels.get(oid)
        if lab is None and typ in FALLBACK_KIND and FALLBACK_KIND[typ] in kinds:
            # Gleise, Röhren, Hochstraßen ... sehen alle gleich aus: Art aus dem SW-Typ (auf den Bögen geprüft)
            lab = (FALLBACK_KIND[typ], "", "", "", "", "")
        if lab:
            kind = kinds.get(lab[0])
            if kind is None:
                raise KeyError(f"{oid}: Art {lab[0]} fehlt in KINDS")
            k_en, k_de, k_cat, k_den, k_dde, k_tags = kind
            name_en = lab[1] or k_en
            name_de = lab[2] or k_de
            d_en = lab[3] or k_den
            d_de = lab[4] or k_dde
            extra_tags = lab[5] if len(lab) > 5 else ""
            cat = k_cat or cat
        else:
            missing += 1
            name_en = f"{col_en.capitalize()} {tname_en.lower() if tname_en != 'Building' else 'building'}"
            name_de = f"{tname_de} ({col_de})"
            d_en, d_de, k_tags, extra_tags = "", "", "", ""
        dims = f"{size[0]:.1f} x {size[2]:.1f} m, {size[1]:.1f} m"
        auto_en = f"About {dims} tall" + (f"; {', '.join(mat_en)}." if mat_en else ".")
        auto_de = f"Etwa {dims.replace('.', ',')} hoch" + (f"; {', '.join(mat_de)}." if mat_de else ".")
        desc_en = (d_en.rstrip(".") + ". " if d_en else "") + auto_en
        desc_de = (d_de.rstrip(".") + ". " if d_de else "") + auto_de
        # Typ-Stichwörter nur, wenn der Typ etwas sagt ("standard" ist im Original alles vom Haus bis zur Statue)
        type_tags = ttags if (typ != "standard" or not lab) else ""
        tag_text = " ".join([k_tags, extra_tags, type_tags, mat_tags, hw_tags, col_en, col_de, hw_en, hw_de,
                             "original syndicate wars sw"])
        tags = []
        seen = set()
        for t in tag_text.replace(",", " ").split():
            f = fold(t)
            if f and f not in seen:
                seen.add(f)
                tags.append(t)
        entry = {
            "id": oid,
            "name_en": name_en,
            "name_de": name_de,
            "category": cat,
            "description_en": desc_en,
            "description_de": desc_de,
            "tags": tags,
            "size": size,
            "triangles": o["triangles"],
            "thumb": f"{RES}thumbs/{oid}.png",
            "compare": f"{RES}compare/{oid}.png",
            "model": f"{RES}models/{oid}.glb",
            "maps": o["maps"],
            "placements": o["placements"],
            "type": typ,
            "family": o["family"],
            "colour": o["colour"],
            "materials": o["materials"],
            "classes": sorted(o["classes"]),
            "floating": o["floating"],
            "elevation": o.get("elevation", 0.0),
            "collision": o["collision"],
            "screen_rect": o.get("screen_rect"),
            "source": o["source"],
        }
        objects.append(entry)
    # gleiche Namen unterscheidbar machen: Maße anhängen (Breite x Tiefe x Höhe)
    seen_names = {}
    for e in objects:
        seen_names.setdefault(e["name_en"], []).append(e)
    for name, group in seen_names.items():
        if len(group) < 2:
            continue
        for e in group:
            sx, sy, sz = e["size"]
            dims = f"{sx:.0f}x{sz:.0f}x{sy:.0f} m" if max(sx, sy, sz) >= 2 else f"{sx:.1f}x{sz:.1f}x{sy:.1f} m"
            e["name_en"] = f"{e['name_en']} ({dims})"
            e["name_de"] = f"{e['name_de']} ({dims.replace('.', ',')})"
    for e in objects:
        e["search"] = [search_stems(f"{e['name_en']} {e['name_de']}"), search_stems(" ".join(e["tags"])),
                       search_stems(f"{e['description_en']} {e['description_de']}"),
                       search_stems(f"{e['category']} {e['id']} {e['type']}")]
    stats = dict(scan["stats"])
    stats["labelled"] = len(objects) - missing
    cats = {}
    for e in objects:
        cats[e["category"]] = cats.get(e["category"], 0) + 1
    stats["by_category"] = dict(sorted(cats.items(), key=lambda kv: -kv[1]))
    data = {
        "generator": "tools/swars_objects_catalog.py",
        "note": "Objekte aus dem Original-Syndicate-Wars (Bullfrog/EA 1996, GOG-Kopie des Nutzers) - nur für das "
                "eigene Projekt, nicht weitergeben. Maße in Metern, Ursprung = Mitte der Grundfläche am Boden, "
                "Vorderseite +Z. collision = Quader [Mitte x, y, z, Größe x, y, z].",
        "stats": stats,
        "objects": objects,
    }
    (OUT / "catalog.json").write_text(json.dumps(data, ensure_ascii=False, indent=1), encoding="utf-8")
    print(f"{len(objects)} Objekte, {missing} ohne Handbeschriftung, Kategorien: {stats['by_category']}")


if __name__ == "__main__":
    main()
