extends SceneTree
## ug_parse_all.gd – SAMMEL-PARSEPRÜFUNG für die Untergrund-Etappen: lädt in EINEM Godot-Lauf jede .gd-Datei und jeden
## Shader aus der Liste (UG_FILES = Komma-Liste von res://-Pfaden, sonst die Vorgabeliste unten). Ein Skript mit
## Parse-Fehler druckt dabei „SCRIPT ERROR“/„Parse Error“ samt Zeile und lässt sich nicht instanzieren; ein Shader wird an
## ein Mesh gehängt, damit der Dummy-Renderer ihn kompiliert („SHADER ERROR“). Ein --check-only-Lauf je Datei kostet
## ~8 s, 50 Dateien also ~7 min – dieser Lauf braucht einmal Projektstart.
## Aufruf über den Sperr-Läufer (nie zwei Godot gleichzeitig):
##   python -I <scratchpad>/godot_run.py --timeout 180 -- --headless --path . \
##       --script res://tools/underground_tests/ug_parse_all.gd
## Ergebnis: „UG_PARSE_ALL DONE scripts=N shaders=M bad=K“; bad > 0 nennt die Dateien in „UG_PARSE_ALL BAD …“.

const DEFAULT_FILES := [
	"res://main.gd",
	"res://scripts/config.gd",
	"res://scripts/world/levels.gd",
	"res://scripts/world/building_interiors.gd",
	"res://scripts/world/interior_kit.gd",
	"res://scripts/world/interior_detail.gd",
	"res://scripts/world/interior_zones.gd",
	"res://scripts/world/interior_vignettes_work.gd",
	"res://scripts/world/interior_vignettes_life.gd",
	"res://scripts/world/elevator_control.gd",
	"res://scripts/world/building_builder.gd",
	"res://scripts/world/city_builder.gd",
	"res://scripts/world/light_culler.gd",
	"res://scripts/world/world_environment_builder.gd",
	"res://scripts/world/freeform/city_model.gd",
	"res://scripts/world/freeform/freeform_builder.gd",
	"res://scripts/world/freeform/house_builder.gd",
	"res://scripts/world/underground/city_underground.gd",
	"res://scripts/world/underground/passages.gd",
	"res://scripts/world/underground/skybridge_kit.gd",
	"res://scripts/world/underground/underground_kit.gd",
	"res://scripts/world/underground/underground_plan.gd",
	"res://scripts/world/underground/underground_view.gd",
	"res://scripts/camera/camera_rig.gd",
	"res://scripts/characters/faction_squads.gd",
	"res://scripts/characters/bystanders.gd",
	"res://scripts/characters/police_drones.gd",
	"res://scripts/characters/police_landing.gd",
	"res://scripts/characters/police_crews.gd",
	"res://scripts/characters/spiders.gd",
	"res://scripts/combat/combat.gd",
	"res://scripts/combat/fx.gd",
	"res://scripts/combat/impacts.gd",
	"res://scripts/combat/marks.gd",
	"res://scripts/combat/npc_combat.gd",
	"res://scripts/combat/props.gd",
	"res://scripts/combat/weapon_drops.gd",
	"res://scripts/editor/editor_bridges.gd",
	"res://scripts/editor/editor_underground.gd",
	"res://scripts/effects/dropship.gd",
	"res://scripts/effects/searchlights.gd",
	"res://scripts/mission/briefing_data.gd",
	"res://scripts/mission/mission_data.gd",
	"res://scripts/mission/orders_data.gd",
	"res://scripts/mission/session.gd",
	"res://scripts/ui/briefing_map.gd",
	"res://scripts/ui/briefing_screen.gd",
	"res://scripts/ui/floor_picker.gd",
	"res://scripts/ui/target_info.gd",
	"res://scripts/ui/minimap.gd",
	"res://tools/underground_tests/ug_stage1_driver.gd",
	"res://tools/underground_tests/ug_stage2_driver.gd",
	"res://tools/underground_tests/ug_stage3_driver.gd",
	"res://scripts/world/power_grid.gd",
	"res://scripts/world/freeform/freeform_dressing.gd",
	"res://scripts/world/street_wires.gd",
	"res://scripts/vehicles/garbage_truck.gd",
	"res://scripts/vehicles/traffic.gd",
	"res://scripts/vehicles/vehicle_builder.gd",
	"res://scripts/editor/mission_editor.gd",
	"res://scripts/world/underground/sealed_door_kit.gd",
	"res://scripts/characters/walker.gd",
	"res://scripts/characters/police_response.gd",
	"res://scripts/characters/clone_orders.gd",
	"res://scripts/characters/hack_orders.gd",
	"res://scripts/editor/editor_city_live.gd",
	"res://scripts/editor/editor_houses.gd",
	"res://scripts/editor/editor_inspector.gd",
	"res://scripts/editor/editor_markers.gd",
	"res://scripts/editor/editor_script_panel.gd",
	"res://scripts/editor/editor_tool_panel.gd",
	"res://scripts/editor/editor_ui.gd",
	"res://scripts/editor/editor_world.gd",
	"res://scripts/editor/editor_police_tool.gd",
	"res://scripts/mission/mission_runner.gd",
	"res://scripts/mission/unit_orders.gd",
	"res://scripts/world/breaks.gd",
	"res://scripts/world/city_edits.gd",
	"res://scripts/world/city_size.gd",
	"res://scripts/world/floor_life.gd",
	"res://tools/underground_tests/ug_stage4_driver.gd",
	"res://scripts/world/underground/pillar_kit.gd",
	"res://scripts/combat/destruction.gd",
	"res://scripts/combat/building_collapse.gd",
	"res://scripts/combat/remote_bombs.gd",
	"res://scripts/combat/notoriety.gd",
	"res://tools/underground_tests/ug_pillar_driver.gd",
	"res://tools/underground_tests/ug_destroy_driver.gd",
	"res://scripts/combat/gore.gd",
	"res://scripts/characters/soft_coat.gd",
	"res://scripts/effects/holo_dancer.gd",
	"res://scripts/world/landmarks/holo_plaza.gd",
	"res://scripts/effects/dancer_stage_fx.gd",
	"res://scripts/world/life_seed.gd",
	"res://scripts/world/life_pois.gd",
	"res://scripts/world/activity_manager.gd",
	"res://scripts/characters/city_life.gd",
	"res://scripts/characters/life_groups.gd",
	"res://scripts/characters/life_kiosks.gd",
	"res://scripts/characters/break_poses.gd",
	"res://scripts/characters/pedestrian.gd",
	"res://scripts/characters/crowd_spawner.gd",
	"res://scripts/characters/street_crime.gd",
	"res://scripts/characters/break_roles.gd",
	"res://scripts/world/floor_crowd.gd",
	"res://scripts/characters/police_patrol.gd",
	"res://scripts/vehicles/graph_traffic.gd",
	"res://tools/life_tests/ap2_probe.gd",
	"res://tools/life_tests/lg_probe.gd",
	"res://tools/underground_tests/life_probe.gd",
	"res://shaders/disco_beam.gdshader",
	"res://shaders/stage_haze.gdshader",
	"res://shaders/holo_dancer.gdshader",
	"res://shaders/holo_dancer_hair.gdshader",
	"res://shaders/kiosk.gdshader",
	"res://shaders/outline_dither.gdshader",
	"res://shaders/grass_tuft.gdshader",
	"res://shaders/lawn_surface.gdshader",
	"res://shaders/open_ground.gdshader",
	"res://shaders/park_path.gdshader",
	"res://shaders/paving_surface.gdshader",
	"res://shaders/road_surface.gdshader",
	"res://shaders/skybridge.gdshader",
	"res://shaders/skybridge_glass.gdshader",
	"res://shaders/street_surface.gdshader",
	"res://shaders/underground_glass.gdshader",
	"res://shaders/underground_liner.gdshader",
	"res://shaders/water_surface.gdshader",
	"res://scripts/world/cyborg_line.gd",
	"res://scripts/world/lab_conveyor.gd",
	"res://scripts/world/specimen_tanks.gd",
	"res://shaders/conveyor_belt.gdshader",
	"res://shaders/cyborg_body.gdshader",
	"res://shaders/weld_spark.gdshader",
	"res://tools/glass_tests/glass_g1_test.gd",
	"res://tools/glass_tests/glass_g1_view.gd",
	"res://shaders/car_glass_clear.gdshader",
	"res://shaders/car_cabin.gdshader",
	"res://scripts/vehicles/car_occupants.gd",
	"res://scripts/characters/humanoid_builder.gd",
	"res://tools/glass_tests/glass_g2_test.gd",
	"res://tools/glass_tests/glass_g2_view.gd",
	"res://tools/glass_tests/glass_g2_perf.gd",
	"res://tools/glass_tests/glass_g2_close.gd",
	# Fahrzeug-Gesamtbau 2 (V1–V6, Integration 2026-10-21): alle geänderten bzw. neuen Dateien ausdrücklich
	"res://scripts/combat/vehicle_guns.gd",
	"res://scripts/characters/vision.gd",
	"res://scripts/ui/vision_cones.gd",
	"res://scripts/vehicles/sky_cars.gd",
	"res://scripts/vehicles/loop_turn.gd",
	"res://scripts/vehicles/vehicle_control.gd",
	"res://scripts/characters/conspicuous.gd",
	"res://scripts/characters/sweep_scans.gd",
	"res://scripts/effects/contact_shadows.gd",
	"res://scripts/characters/freeform_flight_net.gd",
	"res://scripts/world/block_builder.gd",
	# Straßenumbau 2026-10-21 (9 m Fahrbahn / 5,5 m Gehweg, Raster 73): bisher nur indirekt geladene Dateien der Pakete R1–R3
	"res://scripts/util/material_library.gd",
	"res://scripts/world/surface_paint.gd",
	"res://scripts/world/terrain.gd",
	"res://scripts/world/terrain_builder.gd",
	"res://scripts/world/city_navigation.gd",
	"res://scripts/world/freeform/road_geometry.gd",
	"res://scripts/world/freeform/road_faces.gd",
	"res://scripts/world/freeform/ground_index.gd",
	"res://scripts/vehicles/road_graph.gd",
	"res://scripts/editor/editor_roads.gd",
	"res://scripts/editor/editor_districts.gd",
]

var _frames := 0
var _scripts := 0
var _shaders := 0
var _bad: Array[String] = []


func _initialize() -> void:
	var paths: Array = DEFAULT_FILES.duplicate()
	var env := OS.get_environment("UG_FILES").strip_edges()
	if env != "":
		paths = Array(env.split(",", false))
	for item: Variant in paths:
		var p := String(item).strip_edges()
		if not FileAccess.file_exists(p):
			_bad.append(p + " (missing)")
			continue
		var res: Variant = load(p)
		if p.ends_with(".gd"):
			_scripts += 1
			if not (res is Script) or not (res as Script).can_instantiate():
				_bad.append(p)
		else:
			_shaders += 1
			if not (res is Shader):
				_bad.append(p + " (not a shader)")
				continue
			var material := ShaderMaterial.new()
			material.shader = res as Shader
			var mesh := MeshInstance3D.new()
			mesh.mesh = BoxMesh.new()
			mesh.material_override = material
			root.add_child(mesh)


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames == 5:
		for b: String in _bad:
			print("UG_PARSE_ALL BAD %s" % b)
		print("UG_PARSE_ALL DONE scripts=%d shaders=%d bad=%d" % [_scripts, _shaders, _bad.size()])
		quit()
	return false
