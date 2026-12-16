"""swars_round_vehicles.py - gerundete Fassung der SW-Stadtfahrzeuge erzeugen (Nutzer 2026-10-21: "die autos sind
noch echt kantig, bischen abrunden").

Je Modell ruft das Skript Blender 5.2 headless mit tools/blender/round_vehicle.py auf (Fase 12 cm, 2 Segmente, siehe
dort) und schreibt das Ergebnis als NN_name_round.glb NEBEN das Original in assets/models/swars_vehicles - alle teilen
so denselben Atlas swv_atlas.png. Danach:
  - Materialien (swv_*, samt Unlit-Erweiterung) und images/textures/samplers aus der Original-.glb in die
    Blender-Ausgabe zurueckschreiben (Blender exportiert ohne Bilder, Materialien per Name),
  - .import mit denselben Schluesseln wie swars_primveh_to_glb.ensure_import (meshes/generate_lods=false: Auto-LODs
    fressen Lichtleisten),
  - manifest_round.json mit Parametern, Dreiecken, Streckung und uebersprungenen Kanten.
vehicle_builder.gd laedt die _round.glb, wenn Config.CAR_ROUND an ist und die Datei da ist (sonst das Original). Die
Huellbox bleibt die des Originals (Streckung je Achse), Anbaupunkte und Masse misst der Builder weiter am Original.

Bewusst NICHT gerundet: die Schwebebikes #02/#28 (die Rundung schmolz den Keil um 8-12 % und legte die Schwebefelder
frei) und alles, was die Stadt nicht faehrt (Zelot #03 nur im Deko-Flugverkehr, Zuege, Boote, Mechs).

ACHTUNG: tools/swars_primveh_to_glb.py raeumt bei einem vollen Lauf alle NN_*.glb weg, die nicht im eigenen Manifest
stehen (remove_stale) - also auch die _round.glb. Nach einem Neulauf des Extraktors dieses Skript erneut starten.

Aufruf (nur Standardbibliothek; Blender-Pfad per --blender oder Umgebung BLENDER):
  python -I tools/swars_round_vehicles.py [--only 08,14] [--width 0.12] [--segments 2] [--angle 35]
Danach einmal importieren (Editor fokussieren oder: godot --headless --path <projekt> --import).
"""
import argparse
import json
import os
import re
import struct
import subprocess
import sys
import tempfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
PROJECT = HERE.parent
DEFAULT_DIR = PROJECT / "assets" / "models" / "swars_vehicles"
BLENDER_SCRIPT = HERE / "blender" / "round_vehicle.py"
DEFAULT_BLENDER = r"C:\Program Files\Blender Foundation\Blender 5.2\blender.exe"

## SW-Objektnummer -> Datei ohne ".glb" (= vehicle_builder.MODEL_FILES ohne Bikes und Zelot)
MODELS = {
    0: "00_civil_car_black", 1: "01_delorean_grey", 8: "08_police_car", 9: "09_police_van",
    10: "10_utility_small_yellow", 11: "11_truck_bullfrog", 12: "12_fire_truck", 13: "13_ambulance",
    14: "14_taxi_yellow", 21: "21_civil_car_red", 22: "22_delorean_yellow", 24: "24_taxi_red", 31: "31_truck_manga",
}
SKIPPED = {
    2: "Schwebebike: Rundung schmolz den Keil (-8..12 % Laenge), Schwebefelder lagen frei - bleibt original",
    28: "Schwebebike: wie #02 - bleibt original",
    3: "Zelot-Transporter: nur Deko-Flugverkehr - bleibt original",
}
SUFFIX = "_round"
## Grenze fuer die Rueckstreckung auf die Original-Huellbox (round_plan: gemessen 0,991-1,045)
STRETCH_MAX = 1.05

## = swars_primveh_to_glb.SCENE_IMPORT
SCENE_IMPORT = ("scene", "PackedScene", {
    "meshes/generate_lods": "false",
})


def ensure_import(path: Path, spec) -> bool:
    """= swars_primveh_to_glb.ensure_import: .import anlegen oder in einer bestehenden nur die eigenen
    [params]-Schluessel setzen (uid, [remap] und [deps] von Godot bleiben). True, wenn geschrieben wurde."""
    importer, typ, params = spec
    if not path.exists():
        lines = ["[remap]", "", f'importer="{importer}"', f'type="{typ}"', "", "[params]", ""]
        lines += [f"{k}={v}" for k, v in params.items()]
        path.write_text("\n".join(lines) + "\n", encoding="utf-8", newline="\n")
        return True
    old = path.read_text(encoding="utf-8")
    lines = old.splitlines()
    try:
        start = lines.index("[params]") + 1
    except ValueError:
        lines += ["", "[params]", ""]
        start = len(lines)
    end = next((j for j in range(start, len(lines)) if lines[j].startswith("[")), len(lines))
    todo = dict(params)
    for j in range(start, end):
        key = lines[j].split("=", 1)[0]
        if key in todo:
            lines[j] = f"{key}={todo.pop(key)}"
    insert_at = end
    while insert_at > start and not lines[insert_at - 1].strip():
        insert_at -= 1
    lines[insert_at:insert_at] = [f"{k}={v}" for k, v in todo.items()]
    new = "\n".join(lines) + "\n"
    if new != old:
        path.write_text(new, encoding="utf-8", newline="\n")
        return True
    return False


def read_glb(path: Path):
    data = path.read_bytes()
    magic, version, _total = struct.unpack("<III", data[:12])
    if magic != 0x46546C67 or version != 2:
        raise ValueError(f"{path.name}: keine GLB 2.0")
    json_len, json_type = struct.unpack("<II", data[12:20])
    if json_type != 0x4E4F534A:
        raise ValueError(f"{path.name}: erster Block ist kein JSON")
    doc = json.loads(data[20:20 + json_len])
    return doc, data[20 + json_len:]


def glb_bytes(doc: dict, rest: bytes) -> bytes:
    js = json.dumps(doc, separators=(",", ":")).encode("utf-8")
    js += b" " * ((4 - len(js) % 4) % 4)
    total = 12 + 8 + len(js) + len(rest)
    return struct.pack("<III", 0x46546C67, 2, total) + struct.pack("<II", len(js), 0x4E4F534A) + js + rest


def position_box(doc: dict):
    """Huellbox aller POSITION-Accessoren (glTF verlangt min/max dort)."""
    lo, hi = [float("inf")] * 3, [float("-inf")] * 3
    for mesh in doc.get("meshes", []):
        for prim in mesh.get("primitives", []):
            acc = doc["accessors"][prim["attributes"]["POSITION"]]
            for i in range(3):
                lo[i] = min(lo[i], acc["min"][i])
                hi[i] = max(hi[i], acc["max"][i])
    return lo, hi


def triangles(doc: dict) -> int:
    n = 0
    for mesh in doc.get("meshes", []):
        for prim in mesh.get("primitives", []):
            if "indices" in prim:
                n += doc["accessors"][prim["indices"]]["count"] // 3
            else:
                n += doc["accessors"][prim["attributes"]["POSITION"]]["count"] // 3
    return n


def patch_materials(orig: dict, rounded: dict) -> list:
    """Materialien per Name aus dem Original (swv_* mit KHR_materials_unlit), Atlas-Verweise uebernehmen."""
    warnings = []
    by_name = {m.get("name"): m for m in orig.get("materials", [])}
    for i, m in enumerate(rounded.get("materials", [])):
        src = by_name.get(m.get("name"))
        if src is None:
            warnings.append(f"Material {m.get('name')!r} fehlt im Original")
            continue
        rounded["materials"][i] = json.loads(json.dumps(src))
    for key in ("images", "textures", "samplers"):
        if key in orig:
            rounded[key] = json.loads(json.dumps(orig[key]))
        else:
            rounded.pop(key, None)
    ext = set(rounded.get("extensionsUsed", [])) | set(orig.get("extensionsUsed", []))
    if ext:
        rounded["extensionsUsed"] = sorted(ext)
    return warnings


def write_if_changed(path: Path, data: bytes) -> bool:
    if path.exists() and path.read_bytes() == data:
        return False
    path.write_bytes(data)
    return True


def run_blender(blender: str, src: Path, out: Path, args) -> dict:
    cmd = [blender, "--background", "--factory-startup", "-t", str(args.threads), "--python", str(BLENDER_SCRIPT), "--",
           str(src), str(out), f"{args.width}", f"{args.segments}", f"{args.angle}", f"{args.profile}", f"{args.blade}",
           f"{args.frac}", "1"]
    p = subprocess.run(cmd, capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=600)
    text = (p.stdout or "") + (p.stderr or "")
    m = re.search(r"^ROUND_STAT (\{.*\})\s*$", text, re.M)
    if p.returncode != 0 or m is None or not out.exists():
        tail = "\n".join(text.splitlines()[-25:])
        raise RuntimeError(f"Blender scheiterte an {src.name} (exit {p.returncode}):\n{tail}")
    return json.loads(m.group(1))


def main(argv=None) -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--dir", type=Path, default=DEFAULT_DIR, help="Ordner der SW-Fahrzeug-.glb")
    ap.add_argument("--blender", default=os.environ.get("BLENDER", DEFAULT_BLENDER))
    ap.add_argument("--only", default="", help="nur diese Nummern, z. B. 08,14")
    ap.add_argument("--width", type=float, default=0.12, help="Fasenbreite in m (am UNSKALIERTEN Modell)")
    ap.add_argument("--segments", type=int, default=2)
    ap.add_argument("--angle", type=float, default=35.0, help="Kanten mit Knick ueber diesem Winkel werden gefast")
    ap.add_argument("--profile", type=float, default=0.5)
    ap.add_argument("--blade", type=float, default=130.0, help="Knick ueber diesem Winkel (Klingen) bleibt hart")
    ap.add_argument("--frac", type=float, default=0.3, help="Fase hoechstens frac x Ausdehnung der Nachbarflaeche")
    ap.add_argument("--threads", type=int, default=4)
    args = ap.parse_args(argv)

    out_dir: Path = args.dir.resolve()
    if not BLENDER_SCRIPT.exists():
        print("FEHLT:", BLENDER_SCRIPT, file=sys.stderr)
        return 2
    if not Path(args.blender).exists():
        print("Blender nicht gefunden:", args.blender, file=sys.stderr)
        return 2
    wanted = sorted(MODELS)
    if args.only:
        pick = {int(x) for x in args.only.split(",") if x.strip()}
        wanted = [k for k in wanted if k in pick]

    manifest_path = out_dir / "manifest_round.json"
    old_entries = {}
    if manifest_path.exists():
        try:
            for e in json.loads(manifest_path.read_text(encoding="utf-8")).get("models", []):
                old_entries[int(e["model"])] = e
        except (ValueError, KeyError):
            old_entries = {}
    entries = dict(old_entries)
    warnings = []
    total_bytes = 0
    with tempfile.TemporaryDirectory(prefix="sw_round_") as tmp:
        for model in wanted:
            stem = MODELS[model]
            src = out_dir / (stem + ".glb")
            if not src.exists():
                warnings.append(f"#{model:02d}: {src.name} fehlt - uebersprungen")
                continue
            raw = Path(tmp) / (stem + SUFFIX + ".glb")
            stat = run_blender(args.blender, src, raw, args)
            orig_doc, _ = read_glb(src)
            doc, rest = read_glb(raw)
            for w in patch_materials(orig_doc, doc):
                warnings.append(f"#{model:02d}: {w}")
            data = glb_bytes(doc, rest)
            dst = out_dir / (stem + SUFFIX + ".glb")
            changed = write_if_changed(dst, data)
            ensure_import(dst.with_name(dst.name + ".import"), SCENE_IMPORT)
            lo0, hi0 = position_box(orig_doc)
            lo1, hi1 = position_box(doc)
            box_err = max(max(abs(a - b) for a, b in zip(lo0, lo1)), max(abs(a - b) for a, b in zip(hi0, hi1)))
            stretch = stat.get("stretch", [1.0, 1.0, 1.0])
            if max(stretch) > STRETCH_MAX or min(stretch) < 1.0 / STRETCH_MAX:
                warnings.append(f"#{model:02d}: Streckung {stretch} ausserhalb 1/{STRETCH_MAX}..{STRETCH_MAX}")
            if box_err > 0.002:
                warnings.append(f"#{model:02d}: Huellbox weicht {box_err * 1000:.1f} mm vom Original ab")
            total_bytes += len(data)
            entries[model] = {
                "model": model, "source": src.name, "file": dst.name, "bytes": len(data),
                "tris_before": triangles(orig_doc), "tris_after": triangles(doc),
                "bevel_edges": stat.get("bevel_edges"), "new_faces": stat.get("new_faces"),
                "uv_fixed": stat.get("uv_fixed"), "sharp_left": stat.get("sharp_left"),
                "skipped_nonmanifold": stat.get("skipped_nonmanifold"), "stretch": stretch,
                "box_error_m": round(box_err, 6), "materials": [m.get("name") for m in doc.get("materials", [])],
            }
            print(f"#{model:02d} {dst.name}: {entries[model]['tris_before']} -> {entries[model]['tris_after']} Dreiecke, "
                  f"{stat.get('bevel_edges')} Kanten, Streckung {stretch}, Huellbox {box_err * 1000:.2f} mm"
                  f"{'' if changed else ' (unveraendert)'}")
    meta = {
        "tool": "tools/swars_round_vehicles.py + tools/blender/round_vehicle.py",
        "params": {"width_m": args.width, "segments": args.segments, "angle_deg": args.angle, "profile": args.profile,
                   "blade_deg": args.blade, "frac": args.frac, "keep_box": True, "min_extent_m": 0.03},
        "note": "Fase am UNSKALIERTEN Modell; vehicle_builder skaliert Original und _round mit demselben Faktor "
                "(Config.CAR_SCALE). Huellbox = Original.",
        "skipped": {f"{k:02d}": v for k, v in sorted(SKIPPED.items())},
        "models": [entries[k] for k in sorted(entries)],
    }
    write_if_changed(manifest_path, (json.dumps(meta, indent=1, ensure_ascii=False) + "\n").encode("utf-8"))
    print(f"{len(wanted)} Modelle, {total_bytes / 1024:.0f} KB -> {out_dir}")
    for w in warnings:
        print("WARNUNG:", w, file=sys.stderr)
    return 1 if any("Streckung" in w or "Huellbox" in w for w in warnings) else 0


if __name__ == "__main__":
    sys.exit(main())
