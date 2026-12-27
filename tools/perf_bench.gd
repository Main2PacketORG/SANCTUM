extends Node
## SANCTUM perf harness. Read-only diagnostic: never edits game scripts/scenes/settings.cfg.
##
## Structure pass (headless ok):
##   godot --headless --path . res://tools/perf_bench.tscn -- --mode=structure
## Windowed benchmark:
##   godot --path . res://tools/perf_bench.tscn -- --mode=windowed [--quality=baixa,media,alta]
##       [--views=all|name1,name2] [--secs=2.0] [--sweep=1] [--ab=1] [--out=C:\path\bench.json]
## Startup only:
##   godot --path . res://tools/perf_bench.tscn -- --mode=startup

const MAIN_SCENE := "res://main.tscn"
const MAP_GLB := "res://assets/models/maps/backrooms.glb"
const FLOOR_Y := -0.10

var _args: Dictionary = {}
var _main: Node
var _orig_quality: String = "alta"
var _orig_vsync: bool = true
var _orig_fps: int = 240
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--"):
			var kv := a.substr(2).split("=", true, 1)
			_args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var mode := str(_args.get("mode", "windowed"))
	if mode == "structure":
		await _run_structure()
	elif mode == "cold":
		await _run_cold()
	else:
		await _run_windowed(mode)


# ---------------------------------------------------------------- utilities

func _p(msg: String) -> void:
	print("[BENCH] " + msg)


func _yaw_to(from: Vector3, to: Vector3) -> float:
	var d := to - from
	return rad_to_deg(atan2(-d.x, -d.z))


func _make_views() -> Array:
	var views: Array = []
	views.append({"name": "spawn_east", "pos": Vector3(-64.8, FLOOR_Y, 4.2), "yaw": -90.0})
	views.append({"name": "spawn_wall", "pos": Vector3(-64.8, FLOOR_Y, 4.2), "yaw": 90.0})
	views.append({"name": "west_south", "pos": Vector3(-62.0, FLOOR_Y, 4.2), "yaw": 180.0})
	views.append({"name": "generator_nook", "pos": Vector3(-63.5, FLOOR_Y, -1.5), "yaw": 90.0})
	views.append({"name": "central_east", "pos": Vector3(-50.0, FLOOR_Y, 5.0), "yaw": -90.0})
	views.append({"name": "central_west", "pos": Vector3(-50.0, FLOOR_Y, 5.0), "yaw": 90.0})
	views.append({"name": "central_north", "pos": Vector3(-50.0, FLOOR_Y, 5.0), "yaw": 0.0})
	views.append({"name": "central_south", "pos": Vector3(-50.0, FLOOR_Y, 5.0), "yaw": 180.0})
	views.append({"name": "hall_leste_east", "pos": Vector3(-32.0, FLOOR_Y, 5.0), "yaw": -90.0})
	views.append({"name": "corridor_west", "pos": Vector3(-14.0, FLOOR_Y, 5.25), "yaw": 90.0})
	views.append({"name": "corridor_east", "pos": Vector3(-14.0, FLOOR_Y, 5.25), "yaw": -90.0})
	views.append({"name": "corridor_wall", "pos": Vector3(-14.0, FLOOR_Y, 5.25), "yaw": 180.0})
	var rest_n := Vector3(1.35, FLOOR_Y, -1.2)
	var rest_s := Vector3(1.5, FLOOR_Y, 2.7)
	var rest_pos := Vector3(0.0, FLOOR_Y, 1.2)
	views.append({"name": "rest_room_n", "pos": rest_pos, "yaw": _yaw_to(rest_pos, rest_n)})
	views.append({"name": "rest_room_s", "pos": rest_pos, "yaw": _yaw_to(rest_pos, rest_s)})
	views.append({"name": "gate_exit", "pos": Vector3(1.0, FLOOR_Y, 5.25), "yaw": -90.0})
	return views


func _pct(sorted_arr: Array, p: float) -> float:
	if sorted_arr.is_empty():
		return 0.0
	var i := clampi(int(round(p * float(sorted_arr.size() - 1))), 0, sorted_arr.size() - 1)
	return float(sorted_arr[i])


func _stats(arr: Array) -> Dictionary:
	if arr.is_empty():
		return {"n": 0}
	var s: Array = arr.duplicate()
	s.sort()
	var sum := 0.0
	for v in arr:
		sum += float(v)
	return {
		"n": arr.size(),
		"avg": sum / float(arr.size()),
		"p50": _pct(s, 0.50),
		"p95": _pct(s, 0.95),
		"p99": _pct(s, 0.99),
		"max": float(s[s.size() - 1]),
		"min": float(s[0]),
	}


# ---------------------------------------------------------------- structure

func _run_structure() -> void:
	var out: Dictionary = {}
	out["adapter"] = RenderingServer.get_video_adapter_name()
	out["driver"] = RenderingServer.get_current_rendering_driver_name()
	# GLB load/instantiate timing separately (cold in this process)
	var t0 := Time.get_ticks_usec()
	var glb_ps := load(MAP_GLB) as PackedScene
	var t_load := Time.get_ticks_usec()
	var glb_inst: Node = null
	if glb_ps != null:
		glb_inst = glb_ps.instantiate()
	var t_inst := Time.get_ticks_usec()
	out["glb_load_ms"] = float(t_load - t0) / 1000.0
	out["glb_instantiate_ms"] = float(t_inst - t_load) / 1000.0
	if glb_inst != null:
		out["glb_only"] = _walk_meshes(glb_inst)
		glb_inst.free()
		glb_inst = null
		glb_ps = null
		# let go of the scene cache so main build is not measuring a warm cache only
	var t_a := Time.get_ticks_usec()
	var ps := load(MAIN_SCENE) as PackedScene
	var t_b := Time.get_ticks_usec()
	_main = ps.instantiate()
	add_child(_main)
	var t_c := Time.get_ticks_usec()
	out["main_scene_load_ms"] = float(t_b - t_a) / 1000.0
	out["main_ready_build_ms"] = float(t_c - t_b) / 1000.0
	# wait for deferred finish (blood + item snap) on physics frame
	for i in 4:
		await get_tree().physics_frame
	var t_d := Time.get_ticks_usec()
	out["main_deferred_finish_ms"] = float(t_d - t_c) / 1000.0
	out["t_ready_total_ms"] = float(t_d - t_a) / 1000.0
	# solo spawn so player/viewmodel/enemy are counted too
	var t_e := Time.get_ticks_usec()
	_main.start_solo()
	await get_tree().physics_frame
	await get_tree().process_frame
	var t_f := Time.get_ticks_usec()
	out["start_solo_ms"] = float(t_f - t_e) / 1000.0

	out["world"] = _walk_meshes(_main.world)
	out["whole_scene"] = _walk_meshes(_main)
	out["lights"] = _collect_lights(_main.world)
	out["collision"] = _collect_collision(_main.world)
	out["groups"] = _collect_groups(_main.world)
	out["environment"] = _collect_env(_main)
	out["materials"] = _collect_materials(_main.world)
	out["textures"] = _collect_textures(_main.world)
	out["processors"] = {"cpu": OS.get_processor_name(), "cores": OS.get_processor_count()}
	out["memory_static_mb"] = Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0
	out["node_count_scene"] = _count_nodes(_main)
	out["node_count_world"] = _count_nodes(_main.world)

	var compact: Dictionary = out.duplicate(true)
	compact.erase("glb_only")
	for k in ["world", "whole_scene"]:
		if compact.has(k):
			compact[k].erase("materials_list")
			compact[k].erase("top_meshes")
			compact[k].erase("top_aabb")
	if compact.has("lights"):
		compact["lights"].erase("list")
	print("[BENCH-JSON-STRUCTURE]" + JSON.stringify(compact))
	var sp := str(_args.get("out", ""))
	if sp != "":
		var sf := FileAccess.open(sp, FileAccess.WRITE)
		if sf != null:
			sf.store_string(JSON.stringify(out, "  "))
			sf.close()
	_p("structure done. world tris=" + str(out["world"]["triangles"]) + " meshes=" + str(out["world"]["mesh_instances"]) + " lights=" + str(out["lights"]["total"]))
	get_tree().quit(0)


func _count_nodes(root: Node) -> int:
	var n := 0
	var stack: Array = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		n += 1
		for ch in cur.get_children():
			stack.append(ch)
	return n


func _mesh_tris(m: Mesh, s: int) -> int:
	if m is ArrayMesh:
		var am := m as ArrayMesh
		var idx := am.surface_get_array_index_len(s)
		if idx > 0:
			return int(idx / 3)
		return int(am.surface_get_array_len(s) / 3)
	if s == 0:
		return int(m.get_faces().size() / 3)
	return 0


func _walk_meshes(root: Node) -> Dictionary:
	var out: Dictionary = {}
	var node_count := 0
	var geo_count := 0
	var mesh_instances := 0
	var mm_instances := 0
	var mm_total_instances := 0
	var total_surfaces := 0
	var total_tris := 0
	var multi_surface := 0
	var max_surfaces := 0
	var unique_meshes: Dictionary = {}
	var unique_mats: Dictionary = {}
	var mat_override_count := 0
	var surf_override_count := 0
	var shadow_cast_on := 0
	var shadow_cast_off := 0
	var shadow_cast_double := 0
	var shadow_cast_only := 0
	var vis_range_set := 0
	var gi_disabled := 0
	var gi_enabled := 0
	var no_mesh := 0
	var transparent := 0
	var unshaded := 0
	var heavy: Array = []
	var big_aabb: Array = []
	var skipped_shapes: Array = []
	var group_tris: Dictionary = {}
	var stack: Array = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		node_count += 1
		if cur is GeometryInstance3D:
			geo_count += 1
			var gi := cur as GeometryInstance3D
			if gi.gi_mode == GeometryInstance3D.GI_MODE_DISABLED:
				gi_disabled += 1
			else:
				gi_enabled += 1
			if gi.visibility_range_end > 0.0:
				vis_range_set += 1
			match gi.cast_shadow:
				GeometryInstance3D.SHADOW_CASTING_SETTING_ON: shadow_cast_on += 1
				GeometryInstance3D.SHADOW_CASTING_SETTING_OFF: shadow_cast_off += 1
				GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED: shadow_cast_double += 1
				GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY: shadow_cast_only += 1
			if cur is MultiMeshInstance3D:
				mm_instances += 1
				var mmi := cur as MultiMeshInstance3D
				if mmi.multimesh != null and mmi.multimesh.mesh != null:
					mm_total_instances += mmi.multimesh.instance_count
					var mm_mesh := mmi.multimesh.mesh
					var mm_surfs := mm_mesh.get_surface_count()
					var mm_tris := 0
					for s in mm_surfs:
						mm_tris += _mesh_tris(mm_mesh, s)
					total_surfaces += mm_surfs
					total_tris += mm_tris * mmi.multimesh.instance_count
					var gname := _top_group(cur, root)
					group_tris[gname] = int(group_tris.get(gname, 0)) + mm_tris * mmi.multimesh.instance_count
			if cur is MeshInstance3D:
				mesh_instances += 1
				var mi := cur as MeshInstance3D
				var m: Mesh = mi.mesh
				if m == null:
					no_mesh += 1
				else:
					var mid := m.get_instance_id()
					if not unique_meshes.has(mid):
						var mt := 0
						for s in m.get_surface_count():
							mt += _mesh_tris(m, s)
						unique_meshes[mid] = {"tris": mt, "surfaces": m.get_surface_count(), "path": m.resource_path}
					var sc := m.get_surface_count()
					total_surfaces += sc
					if sc > 1:
						multi_surface += 1
					max_surfaces = maxi(max_surfaces, sc)
					var tris := 0
					for s in sc:
						tris += _mesh_tris(m, s)
						var mat: Material = mi.get_active_material(s)
						if mat != null:
							var key := mat.get_instance_id()
							if not unique_mats.has(key):
								unique_mats[key] = _mat_info(mat)
							if mat is BaseMaterial3D:
								var bm := mat as BaseMaterial3D
								if bm.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
									transparent += 1
								if bm.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED:
									unshaded += 1
						if mi.get_surface_override_material(s) != null:
							surf_override_count += 1
					if mi.material_override != null:
						mat_override_count += 1
					total_tris += tris
					var gname := _top_group(cur, root)
					group_tris[gname] = int(group_tris.get(gname, 0)) + tris
					heavy.append({"path": str(root.get_path_to(cur)), "tris": tris, "surfaces": sc, "mesh": m.resource_path})
					var box: AABB = (mi.global_transform if mi.is_inside_tree() else mi.transform) * mi.get_aabb()
					var ext := box.size
					big_aabb.append({"path": str(root.get_path_to(cur)), "size": [snappedf(ext.x, 0.01), snappedf(ext.y, 0.01), snappedf(ext.z, 0.01)], "tris": tris})
		for ch in cur.get_children():
			stack.append(ch)
	heavy.sort_custom(func(a, b): return int(a["tris"]) > int(b["tris"]))
	big_aabb.sort_custom(func(a, b): return (float(a["size"][0]) * float(a["size"][1]) * float(a["size"][2])) > (float(b["size"][0]) * float(b["size"][1]) * float(b["size"][2])))
	out["nodes"] = node_count
	out["geometry_instances"] = geo_count
	out["mesh_instances"] = mesh_instances
	out["multimesh_instances"] = mm_instances
	out["multimesh_total_instances"] = mm_total_instances
	out["mesh_without_mesh"] = no_mesh
	out["unique_meshes"] = unique_meshes.size()
	out["total_surfaces"] = total_surfaces
	out["surfaces_per_mesh_avg"] = float(total_surfaces) / maxf(1.0, float(mesh_instances))
	out["multi_surface_meshes"] = multi_surface
	out["max_surfaces_on_a_mesh"] = max_surfaces
	out["triangles"] = total_tris
	out["unique_materials"] = unique_mats.size()
	out["material_override_count"] = mat_override_count
	out["surface_override_count"] = surf_override_count
	out["shadow_cast_on"] = shadow_cast_on
	out["shadow_cast_off"] = shadow_cast_off
	out["shadow_cast_double"] = shadow_cast_double
	out["shadow_cast_only"] = shadow_cast_only
	out["visibility_range_set"] = vis_range_set
	out["gi_disabled"] = gi_disabled
	out["gi_enabled"] = gi_enabled
	out["transparent_surface_refs"] = transparent
	out["unshaded_surface_refs"] = unshaded
	out["group_triangles"] = group_tris
	out["top_meshes"] = heavy.slice(0, 12)
	out["top_aabb"] = big_aabb.slice(0, 8)
	out["materials_list"] = unique_mats.values()
	return out


func _top_group(n: Node, root: Node) -> String:
	var cur := n
	while cur != null and cur.get_parent() != root and cur.get_parent() != null:
		cur = cur.get_parent()
	if cur == null:
		return "?"
	return str(cur.name)


func _mat_info(mat: Material) -> Dictionary:
	var d: Dictionary = {"name": mat.resource_name, "class": mat.get_class()}
	if mat.resource_path != "":
		d["path"] = mat.resource_path
	if mat is BaseMaterial3D:
		var bm := mat as BaseMaterial3D
		d["transparency"] = bm.transparency
		d["shading_mode"] = bm.shading_mode
		d["cull_mode"] = bm.cull_mode
		d["has_albedo_tex"] = bm.albedo_texture != null
		d["has_normal_tex"] = bm.normal_enabled and bm.normal_texture != null
		d["has_rough_tex"] = bm.roughness_texture != null
		d["has_emission"] = bm.emission_enabled
	return d


func _collect_materials(root: Node) -> Dictionary:
	# aggregate material classes + texture slots across unique materials
	var mats: Dictionary = {}
	var stack: Array = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D and (cur as MeshInstance3D).mesh != null:
			var mi := cur as MeshInstance3D
			for s in mi.mesh.get_surface_count():
				var m: Material = mi.get_active_material(s)
				if m != null:
					mats[m.get_instance_id()] = m
		for ch in cur.get_children():
			stack.append(ch)
	var classes: Dictionary = {}
	var tex_refs: Dictionary = {}
	var std_count := 0
	for m in mats.values():
		var mat := m as Material
		classes[mat.get_class()] = int(classes.get(mat.get_class(), 0)) + 1
		if mat is StandardMaterial3D:
			std_count += 1
	return {"unique": mats.size(), "classes": classes, "standard": std_count}


func _collect_textures(root: Node) -> Dictionary:
	var mats: Dictionary = {}
	var stack: Array = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D and (cur as MeshInstance3D).mesh != null:
			var mi := cur as MeshInstance3D
			for s in mi.mesh.get_surface_count():
				var m: Material = mi.get_active_material(s)
				if m != null:
					mats[m.get_instance_id()] = m
		for ch in cur.get_children():
			stack.append(ch)
	var texs: Dictionary = {}
	for m in mats.values():
		var mat := m as Material
		for p in mat.get_property_list():
			if int(p["type"]) != TYPE_OBJECT:
				continue
			var pn := str(p["name"])
			if not (pn.ends_with("_texture") or pn.begins_with("detail_") or pn == "albedo_texture"):
				continue
			var v: Variant = mat.get(pn)
			if v is Texture2D:
				var t := v as Texture2D
				var key := t.get_instance_id()
				if not texs.has(key):
					var sz := t.get_size()
					texs[key] = {"w": int(sz.x), "h": int(sz.y), "class": t.get_class(), "name": t.resource_path if t.resource_path != "" else str(t.get_class()), "slot": pn}
	# shader params on ShaderMaterial
	for m in mats.values():
		if m is ShaderMaterial:
			var sm := m as ShaderMaterial
			for sp in sm.shader.get_shader_uniform_list():
				var pn2 := str(sp["name"])
				var v2: Variant = sm.get_shader_parameter(pn2)
				if v2 is Texture2D:
					var t2 := v2 as Texture2D
					var key2 := t2.get_instance_id()
					if not texs.has(key2):
						var sz2 := t2.get_size()
						texs[key2] = {"w": int(sz2.x), "h": int(sz2.y), "class": t2.get_class(), "name": t2.resource_path if t2.resource_path != "" else str(t2.get_class()), "slot": "shader:" + pn2}
	var total_px := 0
	var total_vram := 0.0
	var sizes: Dictionary = {}
	var list: Array = []
	for t in texs.values():
		var d: Dictionary = t
		var px := int(d["w"]) * int(d["h"])
		total_px += px
		# RGBA8 + mip chain estimate
		total_vram += float(px) * 4.0 * 1.3333
		var k := str(d["w"]) + "x" + str(d["h"])
		sizes[k] = int(sizes.get(k, 0)) + 1
		list.append(d)
	return {"unique_textures": texs.size(), "total_pixels": total_px, "est_vram_mb_rgba8_mips": total_vram / 1048576.0, "size_histogram": sizes}


func _collect_lights(root: Node) -> Dictionary:
	var omni := 0
	var spot := 0
	var dir := 0
	var shadow_omni := 0
	var shadow_spot := 0
	var visible_lights := 0
	var omni_ranges: Array = []
	var total_omni_range := 0.0
	var lights: Array = []
	var stack: Array = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is Light3D:
			var l := cur as Light3D
			var typ := "other"
			if l is OmniLight3D:
				omni += 1
				typ = "omni"
				omni_ranges.append((l as OmniLight3D).omni_range)
				total_omni_range += (l as OmniLight3D).omni_range
			elif l is SpotLight3D:
				spot += 1
				typ = "spot"
			elif l is DirectionalLight3D:
				dir += 1
				typ = "dir"
			if l.shadow_enabled:
				if typ == "omni":
					shadow_omni += 1
				elif typ == "spot":
					shadow_spot += 1
			if l.is_visible_in_tree():
				visible_lights += 1
			lights.append({"type": typ, "shadow": l.shadow_enabled, "visible": l.is_visible_in_tree(), "path": str(root.get_path_to(cur))})
		for ch in cur.get_children():
			stack.append(ch)
	omni_ranges.sort()
	return {
		"total": omni + spot + dir,
		"omni": omni, "spot": spot, "directional": dir,
		"shadow_casting": shadow_omni + shadow_spot,
		"shadow_omni": shadow_omni, "shadow_spot": shadow_spot,
		"visible_lights": visible_lights,
		"omni_range_min": float(omni_ranges[0]) if not omni_ranges.is_empty() else 0.0,
		"omni_range_max": float(omni_ranges[omni_ranges.size() - 1]) if not omni_ranges.is_empty() else 0.0,
		"omni_range_avg": total_omni_range / maxf(1.0, float(omni)),
		"list": lights,
	}


func _collect_collision(root: Node) -> Dictionary:
	var bodies := 0
	var shapes := 0
	var concave := 0
	var other_shapes: Dictionary = {}
	var tris := 0
	var stack: Array = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is StaticBody3D or cur is AnimatableBody3D or cur is RigidBody3D or cur is CharacterBody3D:
			bodies += 1
		if cur is CollisionShape3D:
			shapes += 1
			var sh: Shape3D = (cur as CollisionShape3D).shape
			if sh is ConcavePolygonShape3D:
				concave += 1
				tris += int((sh as ConcavePolygonShape3D).get_faces().size() / 3)
			elif sh != null:
				other_shapes[sh.get_class()] = int(other_shapes.get(sh.get_class(), 0)) + 1
		for ch in cur.get_children():
			stack.append(ch)
	return {"bodies": bodies, "collision_shapes": shapes, "concave_shapes": concave, "concave_triangles": tris, "other_shapes": other_shapes}


func _collect_groups(root: Node) -> Array:
	var out: Array = []
	for ch in root.get_children():
		var d := {"name": str(ch.name), "class": ch.get_class(), "nodes": _count_nodes(ch), "mesh_instances": 0, "lights": 0}
		var stack: Array = [ch]
		while not stack.is_empty():
			var cur: Node = stack.pop_back()
			if cur is MeshInstance3D:
				d["mesh_instances"] = int(d["mesh_instances"]) + 1
			if cur is Light3D:
				d["lights"] = int(d["lights"]) + 1
			for c2 in cur.get_children():
				stack.append(c2)
		out.append(d)
	return out


func _collect_env(main: Node) -> Dictionary:
	var d: Dictionary = {}
	if main.env != null and main.env.environment != null:
		var e: Environment = main.env.environment
		d["glow"] = e.glow_enabled
		d["ssao"] = e.ssao_enabled
		d["ssil"] = e.ssil_enabled
		d["fog"] = e.fog_enabled
		d["volumetric_fog"] = e.volumetric_fog_enabled
		d["tonemap"] = e.tonemap_mode
	var vp := get_viewport()
	d["msaa_3d"] = vp.msaa_3d
	d["screen_space_aa"] = vp.screen_space_aa
	d["positional_shadow_atlas_size"] = vp.positional_shadow_atlas_size
	d["scaling_3d_scale"] = vp.scaling_3d_scale
	return d


# ---------------------------------------------------------------- windowed

func _apply_quality(q: String) -> void:
	if not Settings.TEXTURE_OPTIONS.has(q):
		return
	Settings.texture_quality = q
	if "quality_preset" in Settings:
		Settings.quality_preset = q
	if Settings.has_method("apply_quality_preset"):
		Settings.apply_quality_preset()
	else:
		Settings.apply_texture_quality()
	Settings.settings_changed.emit()


func _set_view(v: Dictionary) -> void:
	var p: Player = _main.player
	if p == null:
		return
	var pos: Vector3 = v["pos"]
	p.global_position = pos + Vector3(0.0, 0.08, 0.0)
	p.rotation.y = deg_to_rad(float(v["yaw"]))
	p.head.rotation.x = deg_to_rad(float(v.get("pitch", 0.0)))
	p.velocity = Vector3.ZERO
	p.battery = 100.0


func _read_counters() -> Dictionary:
	var rs := RenderingServer
	var vp := get_viewport()
	var d: Dictionary = {}
	d["draw_calls"] = rs.get_rendering_info(rs.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	d["primitives"] = rs.get_rendering_info(rs.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	d["objects"] = rs.get_rendering_info(rs.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME)
	d["video_mem_mb"] = float(rs.get_rendering_info(rs.RENDERING_INFO_VIDEO_MEM_USED)) / 1048576.0
	d["texture_mem_mb"] = float(rs.get_rendering_info(rs.RENDERING_INFO_TEXTURE_MEM_USED)) / 1048576.0
	d["buffer_mem_mb"] = float(rs.get_rendering_info(rs.RENDERING_INFO_BUFFER_MEM_USED)) / 1048576.0
	d["pipe_canvas"] = rs.get_rendering_info(rs.RENDERING_INFO_PIPELINE_COMPILATIONS_CANVAS)
	d["pipe_mesh"] = rs.get_rendering_info(rs.RENDERING_INFO_PIPELINE_COMPILATIONS_MESH)
	d["pipe_surface"] = rs.get_rendering_info(rs.RENDERING_INFO_PIPELINE_COMPILATIONS_SURFACE)
	d["pipe_draw"] = rs.get_rendering_info(rs.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW)
	d["pipe_spec"] = rs.get_rendering_info(rs.RENDERING_INFO_PIPELINE_COMPILATIONS_SPECIALIZATION)
	d["vp_vis_draw"] = vp.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)
	d["vp_vis_prim"] = vp.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)
	d["vp_vis_obj"] = vp.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_OBJECTS_IN_FRAME)
	d["vp_shadow_draw"] = vp.get_render_info(Viewport.RENDER_INFO_TYPE_SHADOW, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)
	d["vp_shadow_prim"] = vp.get_render_info(Viewport.RENDER_INFO_TYPE_SHADOW, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)
	d["vp_shadow_obj"] = vp.get_render_info(Viewport.RENDER_INFO_TYPE_SHADOW, Viewport.RENDER_INFO_OBJECTS_IN_FRAME)
	d["vp_canvas_draw"] = vp.get_render_info(Viewport.RENDER_INFO_TYPE_CANVAS, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)
	d["vp_canvas_prim"] = vp.get_render_info(Viewport.RENDER_INFO_TYPE_CANVAS, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)
	d["time_process_ms"] = Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	d["time_physics_ms"] = Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
	d["mem_static_mb"] = Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0
	d["obj_count"] = Performance.get_monitor(Performance.OBJECT_COUNT)
	d["node_count"] = Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
	return d


## Captures one frame (after post-draw) and returns ms + counters.
var _last_pipe_total: float = -1.0

func _next_frame(t_prev: int) -> Dictionary:
	await RenderingServer.frame_post_draw
	var now := Time.get_ticks_usec()
	var d := _read_counters()
	var pt: float = float(d["pipe_canvas"]) + float(d["pipe_mesh"]) + float(d["pipe_surface"]) + float(d["pipe_draw"]) + float(d["pipe_spec"])
	d["pipe_total"] = pt
	d["pipe_delta"] = maxf(0.0, pt - _last_pipe_total) if _last_pipe_total >= 0.0 else 0.0
	_last_pipe_total = pt
	d["ms"] = float(now - t_prev) / 1000.0
	d["us"] = now
	return d


## Samples frames. Returns {steady: {...}, trace: [...], warm: {...}}
func _sample(frames: int, warm_frames: int, max_seconds: float = 30.0, keep_trace: bool = false) -> Dictionary:
	var ms_all: Array = []
	var trace: Array = []
	var sum_keys := ["draw_calls", "primitives", "objects", "video_mem_mb", "texture_mem_mb", "buffer_mem_mb", "vp_vis_draw", "vp_vis_prim", "vp_vis_obj", "vp_shadow_draw", "vp_shadow_prim", "vp_shadow_obj", "vp_canvas_draw", "vp_canvas_prim", "time_process_ms", "time_physics_ms", "mem_static_mb", "obj_count", "node_count"]
	var sums: Dictionary = {}
	var maxes: Dictionary = {}
	for k in sum_keys:
		sums[k] = 0.0
		maxes[k] = 0.0
	var n_steady := 0
	var n_warm := 0
	var warm_ms: Array = []
	var pipe_sum := 0.0
	var t_prev := Time.get_ticks_usec()
	var start := t_prev
	var total := frames + warm_frames
	var i := 0
	while i < total:
		var f: Dictionary = await _next_frame(t_prev)
		t_prev = int(f["us"])
		var ms: float = f["ms"]
		ms_all.append(ms)
		var pipe_frame: float = float(f["pipe_delta"])
		pipe_sum += pipe_frame
		if i < warm_frames:
			n_warm += 1
			warm_ms.append(ms)
		else:
			n_steady += 1
			for k in sum_keys:
				sums[k] += float(f[k])
				if float(f[k]) > float(maxes[k]):
					maxes[k] = float(f[k])
		if keep_trace:
			trace.append({"i": i, "ms": snappedf(ms, 0.01), "dc": int(f["draw_calls"]), "prim": int(f["primitives"]), "obj": int(f["objects"]), "pipe": int(pipe_frame), "vis_dc": int(f["vp_vis_draw"]), "sh_dc": int(f["vp_shadow_draw"])})
		i += 1
		if (t_prev - start) > int(max_seconds * 1000000.0):
			break
	var steady: Dictionary = {"n": n_steady}
	if n_steady > 0:
		for k in sum_keys:
			steady[k] = sums[k] / float(n_steady)
		steady["max_time_process_ms"] = maxes["time_process_ms"]
		steady["max_time_physics_ms"] = maxes["time_physics_ms"]
	var steady_ms: Array = ms_all.slice(warm_frames)
	var st := _stats(steady_ms)
	var res: Dictionary = {"steady": steady, "steady_ms": st, "warm": _stats(warm_ms), "pipe_total": pipe_sum}
	if keep_trace:
		res["trace"] = trace
	return res


func _run_windowed(mode: String) -> void:
	_orig_quality = Settings.texture_quality
	_orig_vsync = Settings.vsync_enabled
	_orig_fps = Settings.fps_limit
	_rng.seed = 7
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0

	var out: Dictionary = {}
	out["adapter"] = RenderingServer.get_video_adapter_name()
	out["vendor"] = RenderingServer.get_video_adapter_vendor()
	out["api"] = RenderingServer.get_video_adapter_api_version()
	out["driver"] = RenderingServer.get_current_rendering_driver_name()
	out["method"] = RenderingServer.get_current_rendering_method()
	out["display"] = DisplayServer.get_name()
	out["window_size"] = DisplayServer.window_get_size()
	out["cpu"] = OS.get_processor_name()
	out["cores"] = OS.get_processor_count()
	out["orig_settings"] = {"quality": _orig_quality, "vsync": _orig_vsync, "fps_limit": _orig_fps}

	var t_ready := Time.get_ticks_msec()
	var t_a := Time.get_ticks_usec()
	var ps := load(MAIN_SCENE) as PackedScene
	var t_b := Time.get_ticks_usec()
	_main = ps.instantiate()
	add_child(_main)
	var t_c := Time.get_ticks_usec()
	# first rendered frame
	await RenderingServer.frame_post_draw
	var t_first := Time.get_ticks_msec()
	await get_tree().process_frame
	await get_tree().physics_frame
	await get_tree().physics_frame
	await get_tree().physics_frame
	await RenderingServer.frame_post_draw
	var t_after_phys := Time.get_ticks_msec()
	var startup: Dictionary = {
		"engine_start_to_bench_ready_ms": t_ready,
		"main_scene_load_ms": float(t_b - t_a) / 1000.0,
		"main_ready_build_ms": float(t_c - t_b) / 1000.0,
		"build_done_to_first_frame_post_draw_ms": float(t_first - int(t_c / 1000)),
		"bench_ready_to_first_frame_ms": t_first - t_ready,
		"bench_ready_to_3_physics_frames_ms": t_after_phys - t_ready,
	}
	out["startup"] = startup
	_p("startup: " + JSON.stringify(startup))

	var t_solo := Time.get_ticks_usec()
	_main.start_solo()
	await get_tree().physics_frame
	await get_tree().physics_frame
	var t_solo_end := Time.get_ticks_usec()
	startup["start_solo_ms"] = float(t_solo_end - t_solo) / 1000.0
	# freeze enemy AI so views are deterministic
	if _main.enemy != null:
		_main.enemy.simulate = false
		_main.enemy.set_physics_process(false)
	# first-look trace right after start_solo (player at spawn)
	var first_trace: Array = []
	var tp := Time.get_ticks_usec()
	for i in 40:
		var f: Dictionary = await _next_frame(tp)
		tp = int(f["us"])
		first_trace.append({"i": i, "ms": snappedf(float(f["ms"]), 0.01), "dc": int(f["draw_calls"]), "prim": int(f["primitives"]), "obj": int(f["objects"]), "pipe": int(f["pipe_delta"])})
	out["first_look_trace"] = first_trace

	if mode == "startup":
		print("[BENCH-JSON]" + JSON.stringify(out))
		_restore()
		get_tree().quit(0)
		return

	var qualities: Array = []
	for q in str(_args.get("quality", "baixa,media,alta")).split(","):
		if Settings.TEXTURE_OPTIONS.has(q):
			qualities.append(q)
	var views := _make_views()
	var want_views := str(_args.get("views", "all"))
	var selected: Array = []
	if want_views == "all":
		selected = views
	else:
		for n in want_views.split(","):
			for v in views:
				if str(v["name"]) == n:
					selected.append(v)
	var secs := float(_args.get("secs", "2.0"))
	var target_frames := int(round(secs * 120.0))
	target_frames = clampi(target_frames, 40, 400)

	var quality_results: Dictionary = {}
	for q in qualities:
		var qr: Dictionary = {}
		# switch quality, measure the recompile hitch of the switch itself
		var t_sw := Time.get_ticks_usec()
		_apply_quality(q)
		var sw_ms: Array = []
		for i in 40:
			var f2: Dictionary = await _next_frame(t_sw)
			t_sw = int(f2["us"])
			sw_ms.append(float(f2["ms"]))
		qr["switch_warm"] = _stats(sw_ms)
		var vres: Dictionary = {}
		for v in selected:
			_set_view(v)
			# transition frames (teleport + first look at this direction)
			var tr_ms: Array = []
			var tr_pipe := 0.0
			var tr_dc: Array = []
			var tr_vis: Array = []
			var tp2 := Time.get_ticks_usec()
			for i in 14:
				var f3: Dictionary = await _next_frame(tp2)
				tp2 = int(f3["us"])
				tr_ms.append(float(f3["ms"]))
				tr_pipe += float(f3["pipe_delta"])
				tr_dc.append(int(f3["draw_calls"]))
				tr_vis.append(int(f3["vp_vis_draw"]))
			var s: Dictionary = await _sample(target_frames, 4, 20.0, false)
			var st: Dictionary = s["steady"]
			var sms: Dictionary = s["steady_ms"]
			vres[str(v["name"])] = {
				"fps": 1000.0 / maxf(0.001, float(sms["avg"])),
				"frame_ms": sms,
				"transition": {"max_ms": float(_stats(tr_ms)["max"]), "avg_ms": float(_stats(tr_ms)["avg"]), "pipe": tr_pipe, "dc_first": tr_dc[0], "dc_last": tr_dc[tr_dc.size() - 1], "vis_dc_first": tr_vis[0], "vis_dc_last": tr_vis[tr_vis.size() - 1]},
				"steady": st,
			}
		qr["views"] = vres

		# sweep test: rotate 360 deg at fixed rate, catch hitches
		if str(_args.get("sweep", "1")) != "0":
			var sweep_spots: Array = [
				{"name": "spawn", "pos": Vector3(-64.8, FLOOR_Y, 4.2)},
				{"name": "central", "pos": Vector3(-50.0, FLOOR_Y, 5.0)},
				{"name": "corridor", "pos": Vector3(-14.0, FLOOR_Y, 5.25)},
			]
			var sw_res: Dictionary = {}
			for sp in sweep_spots:
				_set_view({"pos": sp["pos"], "yaw": 0.0})
				for i in 6:
					await RenderingServer.frame_post_draw
				var frames_trace: Array = []
				var hitch: Array = []
				var t_s := Time.get_ticks_usec()
				var prev := t_s
				var yaw := 0.0
				var dur_us := 5_000_000
				var max_ms := 0.0
				var sum_ms := 0.0
				var n := 0
				var pipes := 0.0
				while (prev - t_s) < dur_us:
					await RenderingServer.frame_post_draw
					var now := Time.get_ticks_usec()
					var ms := float(now - prev) / 1000.0
					var frac := float(now - t_s) / float(dur_us)
					yaw = fmod(frac * 360.0, 360.0)
					_main.player.rotation.y = deg_to_rad(yaw)
					prev = now
					var c := _read_counters()
					var pt_now: float = float(c["pipe_canvas"]) + float(c["pipe_mesh"]) + float(c["pipe_surface"]) + float(c["pipe_draw"]) + float(c["pipe_spec"])
					var pipe_frame: float = maxf(0.0, pt_now - _last_pipe_total) if _last_pipe_total >= 0.0 else 0.0
					_last_pipe_total = pt_now
					pipes += pipe_frame
					sum_ms += ms
					max_ms = maxf(max_ms, ms)
					n += 1
					if ms > 25.0 or pipe_frame > 0.0:
						var rec := {"yaw": snappedf(yaw, 0.1), "ms": snappedf(ms, 0.01), "dc": int(c["draw_calls"]), "prim": int(c["primitives"]), "obj": int(c["objects"]), "pipe": int(pipe_frame)}
						hitch.append(rec)
					frames_trace.append(ms)
				sw_res[str(sp["name"])] = {"frames": n, "avg_ms": sum_ms / maxf(1.0, float(n)), "max_ms": max_ms, "pipe_total": pipes, "hitch_frames": hitch, "ms_series": frames_trace.map(func(x): return snappedf(float(x), 0.01))}
			qr["sweep"] = sw_res
		quality_results[q] = qr
		_p("quality " + q + " done")

	out["qualities"] = quality_results

	# A/B cost isolation at heaviest view, alta quality
	if str(_args.get("ab", "1")) != "0":
		_apply_quality("alta")
		var ab_view_name := str(_args.get("ab_view", "spawn_east"))
		var ab_view: Dictionary = {}
		for v in views:
			if str(v["name"]) == ab_view_name:
				ab_view = v
		if ab_view.is_empty():
			ab_view = views[0]
		_set_view(ab_view)
		for i in 30:
			await RenderingServer.frame_post_draw
		var ab: Dictionary = {}
		var env: Environment = _main.env.environment
		var p: Player = _main.player
		var vp := get_viewport()
		var world: Node3D = _main.world
		var names: Array = ["baseline", "no_flashlight_shadow", "no_flashlight", "no_world_lights", "no_ssao", "no_glow", "no_postfx", "no_msaa", "scale_0.5", "no_props_items_lockers", "map_only", "map_hidden"]
		for cfg_name in names:
			_apply_ab(str(cfg_name), true)
			for i in 6:
				await RenderingServer.frame_post_draw
			var s2: Dictionary = await _sample(140, 4, 10.0, false)
			var st2: Dictionary = s2["steady"]
			var sms2: Dictionary = s2["steady_ms"]
			ab[str(cfg_name)] = {
				"fps": 1000.0 / maxf(0.001, float(sms2["avg"])),
				"avg_ms": float(sms2["avg"]), "p95_ms": float(sms2["p95"]), "max_ms": float(sms2["max"]),
				"draw_calls": st2.get("draw_calls", 0.0), "primitives": st2.get("primitives", 0.0), "objects": st2.get("objects", 0.0),
				"vis_draw": st2.get("vp_vis_draw", 0.0), "shadow_draw": st2.get("vp_shadow_draw", 0.0), "shadow_prim": st2.get("vp_shadow_prim", 0.0),
				"canvas_draw": st2.get("vp_canvas_draw", 0.0), "video_mem_mb": st2.get("video_mem_mb", 0.0),
				"time_process_ms": st2.get("time_process_ms", 0.0), "time_physics_ms": st2.get("time_physics_ms", 0.0),
			}
			_apply_ab(str(cfg_name), false)
		out["ab"] = {"view": str(ab_view["name"]), "results": ab}

	_restore()
	var out_path := str(_args.get("out", ""))
	if out_path != "":
		var f := FileAccess.open(out_path, FileAccess.WRITE)
		if f != null:
			f.store_string(JSON.stringify(out, "  "))
			f.close()
			_p("wrote " + out_path)
	print("[BENCH-JSON]" + JSON.stringify(out))
	get_tree().quit(0)


func _apply_ab(cfg_name: String, on: bool) -> void:
	var env: Environment = _main.env.environment
	var p: Player = _main.player
	var vp := get_viewport()
	var world: Node3D = _main.world
	match cfg_name:
		"no_flashlight_shadow":
			p.flashlight.shadow_enabled = not on
		"no_flashlight":
			p.flashlight.visible = not on
		"no_world_lights":
			(world.get_node("Lights") as Node3D).visible = not on
		"no_ssao":
			env.ssao_enabled = not on
		"no_glow":
			env.glow_enabled = not on
		"no_postfx":
			(_main.get_node("PostFX") as CanvasLayer).visible = not on
		"no_msaa":
			vp.msaa_3d = Viewport.MSAA_DISABLED if on else Viewport.MSAA_2X
		"scale_0.5":
			vp.scaling_3d_scale = 0.5 if on else 1.0
		"no_props_items_lockers":
			for n in ["Props", "Items", "Lockers", "Gate", "Blood"]:
				var nn := world.get_node_or_null(n)
				if nn != null and nn is Node3D:
					(nn as Node3D).visible = not on
		"map_only":
			for n in ["Props", "Items", "Lockers", "Gate", "Blood", "Lights"]:
				var nn2 := world.get_node_or_null(n)
				if nn2 != null and nn2 is Node3D:
					(nn2 as Node3D).visible = not on
		"map_hidden":
			(world.get_node("MapRoot") as Node3D).visible = not on


func _trace_frames(n: int) -> Array:
	var out: Array = []
	var t_prev := Time.get_ticks_usec()
	for i in n:
		var f: Dictionary = await _next_frame(t_prev)
		t_prev = int(f["us"])
		out.append({"i": i, "ms": snappedf(float(f["ms"]), 0.01), "pipe": int(f["pipe_delta"]), "dc": int(f["draw_calls"]), "prim": int(f["primitives"]), "obj": int(f["objects"]), "vis_dc": int(f["vp_vis_draw"]), "sh_dc": int(f["vp_shadow_draw"]), "sh_prim": int(f["vp_shadow_prim"])})
	return out


func _trace_summary(tr: Array) -> Dictionary:
	var ms: Array = []
	var pipe := 0.0
	var max_dc := 0
	var min_dc := 999999
	var max_prim := 0
	for f in tr:
		ms.append(float(f["ms"]))
		pipe += float(f["pipe"])
		max_dc = maxi(max_dc, int(f["dc"]))
		min_dc = mini(min_dc, int(f["dc"]))
		max_prim = maxi(max_prim, int(f["prim"]))
	var st := _stats(ms)
	st["pipe"] = pipe
	st["dc_min"] = min_dc
	st["dc_max"] = max_dc
	st["prim_max"] = max_prim
	st["frames_over_16ms"] = ms.filter(func(x): return float(x) > 16.7).size()
	st["frames_over_33ms"] = ms.filter(func(x): return float(x) > 33.4).size()
	return st


## Cold-look test: fresh process, measures first-time view hitches + pipeline compiles.
func _run_cold() -> void:
	_orig_quality = Settings.texture_quality
	_orig_vsync = Settings.vsync_enabled
	_orig_fps = Settings.fps_limit
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var out: Dictionary = {}
	out["adapter"] = RenderingServer.get_video_adapter_name()
	out["api"] = RenderingServer.get_video_adapter_api_version()
	out["driver"] = RenderingServer.get_current_rendering_driver_name()
	out["quality_requested"] = str(_args.get("quality", "alta"))
	var t_ready := Time.get_ticks_msec()
	var t_a := Time.get_ticks_usec()
	var ps := load(MAIN_SCENE) as PackedScene
	_main = ps.instantiate()
	add_child(_main)
	var t_b := Time.get_ticks_usec()
	await RenderingServer.frame_post_draw
	var t_first := Time.get_ticks_msec()
	out["startup"] = {"engine_start_to_bench_ready_ms": t_ready, "main_build_ms": float(t_b - t_a) / 1000.0, "bench_ready_to_first_frame_ms": t_first - t_ready}
	var q := str(_args.get("quality", "alta"))
	_apply_quality(q)
	out["quality_applied"] = q
	# let the viewport reconfigure settle on the menu camera
	for i in 6:
		await RenderingServer.frame_post_draw
	# start solo, but immediately face the wall so the east hall stays cold
	_main.start_solo()
	if _main.enemy != null:
		_main.enemy.simulate = false
		_main.enemy.set_physics_process(false)
	var spawn_pos := Vector3(-64.8, FLOOR_Y, 4.2)
	_set_view({"pos": spawn_pos, "yaw": 90.0})
	var p: Player = _main.player
	for i in 24:
		await RenderingServer.frame_post_draw
	# init pipeline baseline
	var c0 := _read_counters()
	_last_pipe_total = float(c0["pipe_canvas"]) + float(c0["pipe_mesh"]) + float(c0["pipe_surface"]) + float(c0["pipe_draw"]) + float(c0["pipe_spec"])
	out["pipe_total_after_wall"] = _last_pipe_total
	out["flashlight"] = {"shadow_enabled": p.flashlight.shadow_enabled, "visible": p.flashlight.visible, "light_energy": p.flashlight.light_energy, "spot_range": p.flashlight.spot_range}
	var vp := get_viewport()
	out["render_cfg"] = {"msaa": vp.msaa_3d, "ssaa": vp.screen_space_aa, "atlas": vp.positional_shadow_atlas_size, "scale": vp.scaling_3d_scale, "glow": _main.env.environment.glow_enabled, "ssao": _main.env.environment.ssao_enabled}

	# 1) cold first look east from wall
	_set_view({"pos": spawn_pos, "yaw": -90.0})
	var cold_spawn := await _trace_frames(45)
	out["cold_look_spawn_east"] = {"summary": _trace_summary(cold_spawn), "trace": cold_spawn}
	# 2) wall again, then repeat east (warm)
	_set_view({"pos": spawn_pos, "yaw": 90.0})
	for i in 20:
		await RenderingServer.frame_post_draw
	_set_view({"pos": spawn_pos, "yaw": -90.0})
	var warm_spawn := await _trace_frames(45)
	out["warm_look_spawn_east"] = {"summary": _trace_summary(warm_spawn), "trace": warm_spawn}

	# 3) cold 360 sweep at each spot (fresh directions)
	var spots: Array = [
		{"name": "spawn", "pos": spawn_pos},
		{"name": "central", "pos": Vector3(-50.0, FLOOR_Y, 5.0)},
		{"name": "corridor", "pos": Vector3(-14.0, FLOOR_Y, 5.25)},
		{"name": "rest_room", "pos": Vector3(0.0, FLOOR_Y, 1.2)},
	]
	var sweeps: Dictionary = {}
	for sp in spots:
		_set_view({"pos": sp["pos"], "yaw": 0.0})
		# teleport frames: first sight of the new area
		var tp_tr := await _trace_frames(24)
		var dur_us := 6_000_000
		var t_s := Time.get_ticks_usec()
		var prev := t_s
		var hitch: Array = []
		var n := 0
		var sum_ms := 0.0
		var max_ms := 0.0
		var pipe_sum := 0.0
		while (prev - t_s) < dur_us:
			await RenderingServer.frame_post_draw
			var now := Time.get_ticks_usec()
			var ms := float(now - prev) / 1000.0
			var frac := float(now - t_s) / float(dur_us)
			var yaw := fmod(frac * 360.0, 360.0)
			_main.player.rotation.y = deg_to_rad(yaw)
			prev = now
			var c := _read_counters()
			var pt_now: float = float(c["pipe_canvas"]) + float(c["pipe_mesh"]) + float(c["pipe_surface"]) + float(c["pipe_draw"]) + float(c["pipe_spec"])
			var pipe_frame: float = maxf(0.0, pt_now - _last_pipe_total) if _last_pipe_total >= 0.0 else 0.0
			_last_pipe_total = pt_now
			pipe_sum += pipe_frame
			sum_ms += ms
			max_ms = maxf(max_ms, ms)
			n += 1
			if ms > 16.7 or pipe_frame > 0.0:
				hitch.append({"yaw": snappedf(yaw, 0.1), "ms": snappedf(ms, 0.01), "pipe": int(pipe_frame), "dc": int(c["draw_calls"]), "prim": int(c["primitives"]), "obj": int(c["objects"])})
		sweeps[str(sp["name"])] = {"teleport": _trace_summary(tp_tr), "teleport_trace": tp_tr, "sweep": {"frames": n, "avg_ms": sum_ms / maxf(1.0, float(n)), "max_ms": max_ms, "pipe_total": pipe_sum, "hitch_frames": hitch}}
	out["cold_sweeps"] = sweeps

	# 4) flashlight shadow on/off at spawn east
	_set_view({"pos": spawn_pos, "yaw": -90.0})
	for i in 20:
		await RenderingServer.frame_post_draw
	var sh_test: Dictionary = {}
	for mode_name in ["on", "off", "on2"]:
		p.flashlight.shadow_enabled = (mode_name != "off")
		for i in 4:
			await RenderingServer.frame_post_draw
		var tr := await _trace_frames(40)
		sh_test[str(mode_name)] = _trace_summary(tr)
	p.flashlight.shadow_enabled = bool(out["flashlight"]["shadow_enabled"])
	out["shadow_toggle"] = sh_test

	# 5) power on: 20 mains lights activate at once
	GameState.set_flag("power_on", true)
	var power_tr := await _trace_frames(60)
	out["power_on_trace"] = {"summary": _trace_summary(power_tr), "trace": power_tr}
	var power_steady := await _trace_frames(90)
	out["power_on_steady"] = _trace_summary(power_steady)

	# 6) enemy AI active (patrol + nav + skinning) while looking at spawn east
	_main.enemy.simulate = true
	_main.enemy.set_physics_process(true)
	var enemy_tr := await _trace_frames(180)
	out["enemy_active"] = _trace_summary(enemy_tr)

	_restore()
	var out_path := str(_args.get("out", ""))
	if out_path != "":
		var f := FileAccess.open(out_path, FileAccess.WRITE)
		if f != null:
			f.store_string(JSON.stringify(out, "  "))
			f.close()
			_p("wrote " + out_path)
	_p("cold summary q=" + q + " coldSpawn=" + JSON.stringify(out["cold_look_spawn_east"]["summary"]) + " warmSpawn=" + JSON.stringify(out["warm_look_spawn_east"]["summary"]))
	print("[BENCH-JSON]" + JSON.stringify(out))
	get_tree().quit(0)


func _restore() -> void:
	# restore in-memory settings without touching user://settings.cfg
	Settings.texture_quality = _orig_quality
	if "quality_preset" in Settings:
		Settings.quality_preset = _orig_quality
	if Settings.has_method("apply_quality_preset"):
		Settings.apply_quality_preset()
	else:
		Settings.apply_texture_quality()
	Settings.settings_changed.emit()
	Settings.vsync_enabled = _orig_vsync
	Settings.fps_limit = _orig_fps
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if _orig_vsync else DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = _orig_fps
