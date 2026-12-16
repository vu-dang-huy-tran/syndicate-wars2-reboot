#!/usr/bin/env python3
"""swars_objects_render.py – Schritt 3: Vorher-/Nachher-Bilder und Vorschaubilder aller SW-Objekte.

Rendert jedes Objekt zweimal mit derselben Kamera und demselben Licht (Nachtszene: kühles Mondlicht von links
oben, violettes Gegenlicht, Neon-Skyline als Spiegelquelle, Glow + AgX wie im Spiel, nur heller):
  VORHER  = Originallook (SwarsObjects.instantiate(id, false): Pixelatlas, Nearest, Originalklassen)
  NACHHER = aufgewertet  (SwarsObjects.instantiate(id): shaders/swars_object*.gdshader, Nacht)
und setzt daraus zusammen:
  assets/swars_objects/compare/<id>.png   Vorher | Nachher nebeneinander mit Kopfzeile (id, Name DE/EN, Maße)
  assets/swars_objects/thumbs/<id>.png    256 px, Nachher-Bild, dunkler Hintergrund (Editor-Browser)

Godot rendert nur im Fenster (headless = schwarz). Das Skript legt dafür ein eigenes Wegwerf-Projekt an (Kopie von
swars_objects.gd und den Shadern, assets/swars_objects als Verzeichnisverbindung), startet Godot außerhalb des
Bildschirms und beendet es selbst. Nie zwei Godot-Läufe gleichzeitig starten.

Aufruf:  python tools/swars_objects_render.py                 (alle 1444, etwa 2 min Rendern + 1 min Bilder)
         python tools/swars_objects_render.py --ids swo_0020,swo_0001
         python tools/swars_objects_render.py --compose-only   (nur Bilder neu zusammensetzen)
"""

from __future__ import annotations

import argparse
import json
import os
import shutil
import subprocess
import sys
import tempfile
import time
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

GAME = Path(__file__).resolve().parent.parent
OBJ = GAME / "assets" / "swars_objects"
GODOT = os.environ.get("SW2_GODOT", "godot")
PANEL = 640
THUMB = 256

PROJECT = """config_version=5

[application]

config/name="swo_render"
run/main_scene="res://render.tscn"

[display]

window/size/viewport_width={size}
window/size/viewport_height={size}

[rendering]

rendering_device/driver.windows="d3d12"
anti_aliasing/quality/msaa_3d=2
"""

SCENE = """[gd_scene load_steps=2 format=3]

[ext_resource type="Script" path="res://render.gd" id="1"]

[node name="Render" type="Node3D"]
script = ExtResource("1")
"""

CONFIG_STUB = """extends RefCounted
## Nur für das Render-Projekt: swars_objects.gd braucht Config.LAYER_BUILDINGS
const LAYER_BUILDINGS := 2
"""

RENDER_GD = r'''extends Node3D
## Render-Harness (von tools/swars_objects_render.py erzeugt): je Objekt Vorher/Nachher, gleiche Kamera, gleiches Licht.

const SwarsObjects = preload("res://scripts/world/swars_objects.gd")
const SKY_SHADER := preload("res://shaders/reflection_sky.gdshader")

var ids: PackedStringArray = []
var modes: PackedStringArray = ["before", "after"]
var out_dir := ""
var wait := 4
var scan: Dictionary = {}
var cam: Camera3D
var holder: Node3D
var key: DirectionalLight3D
var cur := 0
var mode_i := 0
var frames := 0
var t_start := 0
var parse_ms: Array = []
var copy_ms: Array = []


func _ready() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	out_dir = OS.get_environment("SWO_OUT")
	for line in FileAccess.get_file_as_string(OS.get_environment("SWO_IDS")).split("\n", false):
		if line.strip_edges() != "":
			ids.append(line.strip_edges())
	for m in modes:
		DirAccess.make_dir_recursive_absolute(out_dir.path_join(m))
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/swars_objects/scan.json"))
	for o: Variant in data["objects"]:
		scan[String((o as Dictionary)["id"])] = o
	_build_stage()
	SwarsObjects.materials()
	t_start = Time.get_ticks_msec()
	print("render: %d ids" % ids.size())


func _build_stage() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.03, 0.03, 0.045)
	var sky := Sky.new()
	var skym := ShaderMaterial.new()
	skym.shader = SKY_SHADER
	sky.sky_material = skym
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.38, 0.42, 0.6)
	env.ambient_light_energy = 0.32
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.1
	env.glow_enabled = true
	env.glow_hdr_threshold = 1.2
	env.glow_intensity = 0.7
	env.glow_strength = 1.0
	env.glow_bloom = 0.0
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	env.ssao_enabled = true
	env.ssao_radius = 1.2
	env.ssao_intensity = 1.5
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	key = DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-38.0, -32.0, 0.0)
	key.light_color = Color(0.8, 0.86, 1.0)
	key.light_energy = 1.35
	key.shadow_enabled = true
	add_child(key)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-20.0, 145.0, 0.0)
	fill.light_color = Color(0.55, 0.45, 1.0)
	fill.light_energy = 0.5
	fill.light_specular = 0.25
	add_child(fill)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(1200.0, 1200.0)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.07, 0.07, 0.08)
	gm.roughness = 0.85
	ground.material_override = gm
	ground.position.y = -0.02
	add_child(ground)
	cam = Camera3D.new()
	cam.fov = 30.0
	cam.near = 0.1
	add_child(cam)
	cam.current = true
	holder = Node3D.new()
	add_child(holder)


func _frame_object(id: String) -> void:
	var e: Dictionary = scan[id]
	var b: Array = e["bounds"]
	var lo := Vector3(float(b[0][0]), float(b[0][1]), float(b[0][2]))
	var hi := Vector3(float(b[1][0]), float(b[1][1]), float(b[1][2]))
	var centre := (lo + hi) * 0.5
	var yaw := deg_to_rad(32.0)
	var pitch := deg_to_rad(28.0)
	var back := Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)).normalized()
	var right := Vector3.UP.cross(back).normalized()
	var upv := back.cross(right).normalized()
	var t := tan(deg_to_rad(cam.fov * 0.5)) * 0.9
	var d := 1.0
	for i in 8:
		var c := Vector3(lo.x if i & 1 else hi.x, lo.y if i & 2 else hi.y, lo.z if i & 4 else hi.z)
		var o := c - centre
		d = maxf(d, o.dot(back) + maxf(absf(o.dot(right)), absf(o.dot(upv))) / t)
	cam.global_position = centre + back * d
	cam.look_at(centre, Vector3.UP)
	cam.far = d * 4.0 + 100.0
	key.directional_shadow_max_distance = d * 2.5 + 20.0


func _place(id: String, mode: String) -> void:
	for c in holder.get_children():
		c.free()
	var t0 := Time.get_ticks_usec()
	var n := SwarsObjects.instantiate(id, mode != "before")
	var ms := (Time.get_ticks_usec() - t0) / 1000.0
	if mode == "before":
		parse_ms.append(ms)   # erstes Mal: glb lesen + Materialien tauschen
	else:
		copy_ms.append(ms)    # danach: nur kopieren
	if n != null:
		holder.add_child(n)


func _process(_delta: float) -> void:
	if cur >= ids.size():
		var a := 0.0
		for v: float in parse_ms:
			a += v
		var b := 0.0
		for v: float in copy_ms:
			b += v
		print("render: fertig %d Objekte in %.1f s; instantiate erstes Mal %.2f ms, danach %.2f ms (Mittel)" % [
			ids.size(), (Time.get_ticks_msec() - t_start) / 1000.0, a / maxf(1.0, parse_ms.size()),
			b / maxf(1.0, copy_ms.size())])
		for c in holder.get_children():
			c.free()
		SwarsObjects.release()
		get_tree().quit()
		return
	var id := ids[cur]
	if not scan.has(id):
		cur += 1
		return
	if frames == 0:
		_frame_object(id)
		_place(id, modes[mode_i])
	frames += 1
	if frames > wait:
		get_viewport().get_texture().get_image().save_png(out_dir.path_join(modes[mode_i]).path_join(id + ".png"))
		frames = 0
		mode_i += 1
		if mode_i >= modes.size():
			mode_i = 0
			cur += 1
			if cur % 200 == 0:
				print("render: %d/%d" % [cur, ids.size()])
'''


def make_project(work: Path, size: int):
    (work / "scripts" / "world").mkdir(parents=True, exist_ok=True)
    (work / "shaders").mkdir(parents=True, exist_ok=True)
    (work / "assets").mkdir(parents=True, exist_ok=True)
    (work / "project.godot").write_text(PROJECT.format(size=size), encoding="utf-8")
    (work / "render.tscn").write_text(SCENE, encoding="utf-8")
    (work / "render.gd").write_text(RENDER_GD, encoding="utf-8")
    (work / "scripts" / "config.gd").write_text(CONFIG_STUB, encoding="utf-8")
    shutil.copyfile(GAME / "scripts" / "world" / "swars_objects.gd", work / "scripts" / "world" / "swars_objects.gd")
    for f in list((GAME / "shaders").glob("swars_object*.gdshader*")) + [GAME / "shaders" / "reflection_sky.gdshader"]:
        if f.suffix != ".uid":
            shutil.copyfile(f, work / "shaders" / f.name)
    link = work / "assets" / "swars_objects"
    if not link.exists():
        # Verzeichnisverbindung statt Kopie (1444 glb); der Zielordner trägt eine .gdignore -> kein Import
        subprocess.run(["cmd", "/c", "mklink", "/J", str(link), str(OBJ)], check=True, capture_output=True)


def render(ids, work: Path, raw: Path, size: int, godot: str):
    make_project(work, size)
    id_file = work / "ids.txt"
    id_file.write_text("\n".join(ids), encoding="utf-8")
    env = dict(os.environ, SWO_IDS=str(id_file), SWO_OUT=str(raw))
    t0 = time.time()
    proc = subprocess.run([godot, "--path", str(work), "--position", "-4000,-4000", "--resolution", f"{size}x{size}"],
                          env=env, capture_output=True, text=True, errors="replace", timeout=3600)
    for line in (proc.stdout + proc.stderr).splitlines():
        if line.startswith("render:") or "SCRIPT ERROR" in line or "SHADER ERROR" in line:
            print("  " + line)
    print(f"Godot-Lauf: {time.time() - t0:.1f} s, exit {proc.returncode}")


def font(size, bold=False):
    for name in (("arialbd.ttf" if bold else "arial.ttf"), "DejaVuSans.ttf"):
        try:
            return ImageFont.truetype(name, size)
        except OSError:
            continue
    return ImageFont.load_default()


def compose(ids, raw: Path, catalog: dict):
    (OBJ / "compare").mkdir(exist_ok=True)
    (OBJ / "thumbs").mkdir(exist_ok=True)
    f_title, f_sub, f_tag = font(22, True), font(16), font(18, True)
    head = 64
    for oid in ids:
        a = raw / "before" / f"{oid}.png"
        b = raw / "after" / f"{oid}.png"
        if not (a.exists() and b.exists()):
            continue
        e = catalog.get(oid, {})
        before = Image.open(a).convert("RGB")
        after = Image.open(b).convert("RGB")
        w, h = before.size
        im = Image.new("RGB", (w * 2 + 4, h + head), (14, 14, 20))
        im.paste(before, (0, head))
        im.paste(after, (w + 4, head))
        d = ImageDraw.Draw(im)
        d.rectangle([w, head, w + 3, head + h], fill=(255, 60, 170))
        d.text((12, 8), f"{oid}   {e.get('name_de', '')}", fill=(255, 235, 120), font=f_title)
        s = e.get("size", [0, 0, 0])
        d.text((12, 38), f"{e.get('name_en', '')}   ·   {s[0]:.1f} x {s[2]:.1f} x {s[1]:.1f} m   ·   "
                         f"{e.get('triangles', 0)} tris   ·   {e.get('category', '')}", fill=(190, 200, 225), font=f_sub)
        for x, label in ((0, "VORHER / BEFORE  (Original 1996)"), (w + 4, "NACHHER / AFTER  (aufgewertet)")):
            tw = d.textlength(label, font=f_tag)
            d.rectangle([x + 8, head + 8, x + 20 + tw, head + 36], fill=(0, 0, 0))
            d.text((x + 14, head + 11), label, fill=(255, 255, 255) if x == 0 else (120, 255, 230), font=f_tag)
        im.save(OBJ / "compare" / f"{oid}.png", optimize=True)
        after.resize((THUMB, THUMB), Image.LANCZOS).save(OBJ / "thumbs" / f"{oid}.png", optimize=True)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--ids", default="all")
    ap.add_argument("--godot", default=GODOT)
    ap.add_argument("--size", type=int, default=PANEL)
    ap.add_argument("--work", default=None, help="Ordner für das Wegwerf-Projekt und die Rohbilder")
    ap.add_argument("--compose-only", action="store_true")
    args = ap.parse_args()
    cat = json.loads((OBJ / "catalog.json").read_text(encoding="utf-8"))
    catalog = {o["id"]: o for o in cat["objects"]}
    ids = list(catalog) if args.ids == "all" else [s.strip() for s in args.ids.split(",") if s.strip()]
    work = Path(args.work) if args.work else Path(tempfile.gettempdir()) / "swo_render"
    raw = work / "raw"
    if not args.compose_only:
        render(ids, work / "project", raw, args.size, args.godot)
    t0 = time.time()
    compose(ids, raw, catalog)
    print(f"{len(ids)} Vergleichs- und Vorschaubilder in {time.time() - t0:.1f} s")


if __name__ == "__main__":
    sys.exit(main())
