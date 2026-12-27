class_name HospitalMap
extends RefCounted
## Builds the game world from the Sketchfab "Backrooms VR" GLB
## (carlcapu9, CC BY 4.0) and populates it with mission objects and blood decals.

const MAP_SCENES: Array = [
	"res://assets/models/maps/backrooms.glb",
]

const BLOOD_SPOTS: Array = [
	# west hall
	Vector2(-64.0, 3.0), Vector2(-62.5, -1.8), Vector2(-66.5, 6.0),
	Vector2(-58.0, 2.0), Vector2(-57.5, 9.0), Vector2(-68.0, -2.5),
	# central hall
	Vector2(-52.0, 1.5), Vector2(-50.0, 6.5), Vector2(-43.0, 0.5),
	Vector2(-42.0, 9.5), Vector2(-48.0, 12.5), Vector2(-53.0, 11.5),
	# east hall + corridor
	Vector2(-34.0, -1.5), Vector2(-31.0, 2.5), Vector2(-28.0, 6.0),
	Vector2(-25.0, -2.0), Vector2(-24.0, 10.0), Vector2(-33.0, 10.5),
	Vector2(-15.0, 4.4), Vector2(-11.0, 6.0), Vector2(-7.5, 4.6),
	Vector2(-4.8, 5.8), Vector2(-1.0, 4.5), Vector2(2.0, 5.9), Vector2(4.4, 4.2),
	# rest room
	Vector2(-0.8, 0.2), Vector2(0.8, 1.0), Vector2(-2.0, 2.4),
]

const BLOOD_WALLS: Array = [
	# pos(x, y_floor_offset, z), yaw_deg, scale
	[-8.8, 1.2, 7.05, 180.0, 1.3],
	[-12.5, 0.8, 7.05, 180.0, 0.9],
	[-3.0, 1.1, 7.05, 180.0, 1.0],
	[-10.0, 1.0, 3.50, 0.0, 1.0],
	[-68.73, 1.0, -0.6, 90.0, 1.2],
	[-68.73, 0.9, 2.4, 90.0, 0.85],
	[2.36, 1.1, 0.5, -90.0, 1.1],
	[-20.72, 1.0, -1.5, -90.0, 1.2],
	[-20.72, 1.15, 5.2, -90.0, 0.9],
	[-36.77, 1.0, 1.0, 90.0, 1.1],
	[-55.34, 1.05, 8.5, 90.0, 1.0],
	[-55.34, 0.95, 1.0, 90.0, 0.8],
]

static var _blood_mat_floor: StandardMaterial3D
static var _blood_mat_wall: StandardMaterial3D
static var _map_offset_cache: Variant = null


## Offset of the Map node in scenes/map_editor.tscn. The map GLB's floor is
## at y=-0.12 in runtime, but if the Map node was moved in the editor,
## anything authored against the shifted view (props sitting on that floor,
## items placed on surfaces) lives in that shifted frame. Runtime keeps the
## map raw, so those editor-frame placements must be pulled back by -offset
## to line up with the real floor and walls. Untouched/raw placements stay.
static func _editor_map_offset() -> Vector3:
	if _map_offset_cache != null:
		return _map_offset_cache
	_map_offset_cache = Vector3.ZERO
	var ps := load("res://scenes/map_editor.tscn") as PackedScene
	if ps != null:
		var st := ps.get_state()
		for i in st.get_node_count():
			if str(st.get_node_path(i)) == "./Map":
				for k in st.get_node_property_count(i):
					if str(st.get_node_property_name(i, k)) == "transform":
						_map_offset_cache = (st.get_node_property_value(i, k) as Transform3D).origin
				break
	return _map_offset_cache


static func build(parent: Node) -> Node3D:
	NavGraph._ensure()
	var world := Node3D.new()
	world.name = "World"
	parent.add_child(world)

	var map_root := Node3D.new()
	map_root.name = "MapRoot"
	world.add_child(map_root)
	var _t0 := Time.get_ticks_msec()
	for p in MAP_SCENES:
		var ps := load(p) as PackedScene
		if ps == null:
			push_warning("HospitalMap: missing " + p)
			continue
		var inst := ps.instantiate() as Node3D
		map_root.add_child(inst)
	_tint_map_materials(map_root)
	_build_collision(world, map_root)
	_build_lights(world)
	_build_props(world)
	_build_lockers(world)
	_build_items(world)
	_build_gate(world)
	WorldOptimizer.apply(world)
	print("[Map] built world in ", Time.get_ticks_msec() - _t0, " ms")
	# Blood decals and item snapping query the physics space, so wait one
	# physics frame before projecting them onto real surfaces.
	_deferred_finish(world)
	return world


static func _deferred_finish(world: Node3D) -> void:
	await world.get_tree().physics_frame
	if not is_instance_valid(world):
		return
	_build_blood(world)
	_snap_items(world)


static func _tint_map_materials(map_root: Node3D) -> void:
	# Grimy, darkened Backrooms: knock down the bright baked yellow.
	var skip := ["Emission_Red", "Exit_Sign", "Exit_Traslucent", "Translucent", "Traslucent", "Window_1"]
	var lamps := ["Ceiling_Lamp", "Lamp"]
	var done := {}
	var stack: Array = [map_root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			if mi.mesh != null:
				for s in range(mi.mesh.get_surface_count()):
					var m := mi.mesh.surface_get_material(s) as StandardMaterial3D
					if m == null:
						continue
					var key := m.get_instance_id()
					if done.has(key):
						continue
					done[key] = true
					if skip.has(m.resource_name):
						continue
					# The Sketchfab GLB ships with unshaded baked materials, so
					# dynamic lights (flashlight, emergency, mains) did nothing.
					m.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
					m.roughness = 0.84
					m.metallic = 0.0
					m.metallic_specular = 0.25
					if lamps.has(m.resource_name):
						m.emission_enabled = true
						m.emission = Color(0.55, 0.45, 0.26)
						m.emission_energy_multiplier = 0.35
						m.albedo_color = Color(0.5, 0.44, 0.3, 1.0)
						continue
					var c: Color = m.albedo_color
					m.albedo_color = Color(c.r * 0.55, c.g * 0.52, c.b * 0.44, c.a)
		for ch in cur.get_children():
			stack.append(ch)


static func _rel_transform(n: Node3D, stop: Node) -> Transform3D:
	var x := Transform3D.IDENTITY
	var cur: Node = n
	while cur != null and cur != stop and cur is Node3D:
		x = (cur as Node3D).transform * x
		cur = cur.get_parent()
	return x


static func _build_collision(world: Node3D, map_root: Node3D) -> void:
	var body := StaticBody3D.new()
	body.name = "MapCollision"
	body.collision_layer = 2
	body.collision_mask = 0
	world.add_child(body)
	var count := 0
	var stack: Array = [map_root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			var mi: MeshInstance3D = cur
			if mi.mesh != null:
				var shape := mi.mesh.create_trimesh_shape()
				if shape != null and shape.get_faces().size() > 0:
					var cs := CollisionShape3D.new()
					cs.shape = shape
					body.add_child(cs)
					cs.transform = _rel_transform(mi, map_root)
					count += 1
		for ch in cur.get_children():
			stack.append(ch)
	print("[Map] collision shapes: ", count)


static func _build_lights(world: Node3D) -> void:
	var holder := Node3D.new()
	holder.name = "Lights"
	world.add_child(holder)
	var ph := 0.0
	for p in HospitalData.LIGHT_EMERGENCY:
		var base: Vector3 = p
		var l := FlickerLight.new()
		l.mode = "emergency"
		l.base_energy = 0.28
		l.omni_range = 5.0
		l.omni_attenuation = 1.9
		l.phase = ph
		l.shadow_enabled = false
		l.color_emergency = Color(1.0, 0.16, 0.08)
		l.position = base + Vector3(0.0, 2.35, 0.0)
		holder.add_child(l)
		ph += 0.73
	for p in HospitalData.LIGHT_MAINS:
		var base2: Vector3 = p
		var l2 := FlickerLight.new()
		l2.mode = "mains"
		l2.base_energy = 0.85
		l2.omni_range = 6.5
		l2.omni_attenuation = 1.9
		l2.phase = ph
		l2.shadow_enabled = false
		l2.color_on = Color(1.0, 0.78, 0.42)
		l2.position = base2 + Vector3(0.0, 2.42, 0.0)
		holder.add_child(l2)
		ph += 0.61


static func _radial_blood_texture(dark: bool) -> GradientTexture2D:
	var g := Gradient.new()
	if dark:
		g.set_color(0, Color(0.36, 0.012, 0.008, 0.92))
		g.set_color(1, Color(0.16, 0.005, 0.003, 0.0))
	else:
		g.set_color(0, Color(0.46, 0.018, 0.012, 0.97))
		g.set_color(1, Color(0.22, 0.008, 0.005, 0.0))
	g.add_point(0.55, Color(0.36, 0.012, 0.008, 0.86) if not dark else Color(0.26, 0.008, 0.005, 0.72))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.width = 128
	t.height = 128
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	return t


static func _blood_material(wall: bool) -> StandardMaterial3D:
	if wall:
		if _blood_mat_wall != null:
			return _blood_mat_wall
	else:
		if _blood_mat_floor != null:
			return _blood_mat_floor
	var m := StandardMaterial3D.new()
	m.albedo_texture = _radial_blood_texture(wall)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 0.16
	m.metallic = 0.0
	m.metallic_specular = 0.7
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	m.emission_enabled = true
	m.emission = Color(0.18, 0.006, 0.004)
	m.emission_energy_multiplier = 0.025 if not wall else 0.015
	if wall:
		_blood_mat_wall = m
	else:
		_blood_mat_floor = m
	return m


static func _floor_hit(space: PhysicsDirectSpaceState3D, x: float, z: float) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, 1.55, z), Vector3(x, -4.0, z), 2)
	return space.intersect_ray(q)


static func _make_blood_multimesh(holder: Node3D, node_name: String, mesh: Mesh, mat: Material, xforms: Array) -> void:
	if xforms.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	holder.add_child(mmi)


static func _build_blood(world: Node3D) -> void:
	if world.has_node("Blood"):
		return
	var holder := Node3D.new()
	holder.name = "Blood"
	world.add_child(holder)
	var space := world.get_world_3d().direct_space_state
	if space == null:
		return
	var floor_mat := _blood_material(false)
	var wall_mat := _blood_material(true)
	var rng := RandomNumberGenerator.new()
	rng.seed = 424242
	var floor_xforms: Array = []
	var wall_xforms: Array = []

	for spot in BLOOD_SPOTS:
		var sp: Vector2 = spot
		var base_hit := _floor_hit(space, sp.x, sp.y)
		if base_hit.is_empty() or (base_hit["normal"] as Vector3).y < 0.6:
			continue
		var base: Vector3 = base_hit["position"]
		# main pool, projected onto the real floor
		floor_xforms.append(Transform3D(Basis(Vector3.UP, deg_to_rad(rng.randf_range(0.0, 360.0))) * Basis.from_scale(Vector3(rng.randf_range(0.9, 1.9), 1.0, rng.randf_range(0.6, 1.3))), base + Vector3(0, 0.006, 0)))
		# overlapping secondary shades
		for k in 2:
			var off := Vector2(rng.randf_range(-0.5, 0.5), rng.randf_range(-0.5, 0.5))
			var h := _floor_hit(space, sp.x + off.x, sp.y + off.y)
			if h.is_empty() or (h["normal"] as Vector3).y < 0.6:
				continue
			floor_xforms.append(Transform3D(Basis(Vector3.UP, deg_to_rad(rng.randf_range(0.0, 360.0))) * Basis.from_scale(Vector3(rng.randf_range(0.35, 0.8), 1.0, rng.randf_range(0.3, 0.6))), (h["position"] as Vector3) + Vector3(0, 0.009 + k * 0.002, 0)))
		# splatter droplets
		for k in rng.randi_range(3, 6):
			var ang := rng.randf_range(0.0, TAU)
			var rad := rng.randf_range(0.7, 1.6)
			var h2 := _floor_hit(space, sp.x + cos(ang) * rad, sp.y + sin(ang) * rad)
			if h2.is_empty() or (h2["normal"] as Vector3).y < 0.6:
				continue
			var ds := rng.randf_range(0.08, 0.26)
			floor_xforms.append(Transform3D(Basis(Vector3.UP, deg_to_rad(rng.randf_range(0.0, 360.0))) * Basis.from_scale(Vector3(ds, 1.0, ds * rng.randf_range(0.7, 1.4))), (h2["position"] as Vector3) + Vector3(0, 0.007, 0)))
		# drag mark on some spots
		if rng.randf() < 0.42:
			var dir := rng.randf_range(0.0, 360.0)
			var drad := deg_to_rad(dir)
			var h3 := _floor_hit(space, sp.x + cos(drad) * 1.4, sp.y + sin(drad) * 1.4)
			if not h3.is_empty() and (h3["normal"] as Vector3).y >= 0.6:
				floor_xforms.append(Transform3D(Basis(Vector3.UP, drad) * Basis.from_scale(Vector3(rng.randf_range(2.4, 3.8), 1.0, rng.randf_range(0.25, 0.45))), (h3["position"] as Vector3) + Vector3(0, 0.005, 0)))

	for w in BLOOD_WALLS:
		var entry := Vector3(float(w[0]), -0.10 + float(w[1]), float(w[2]))
		var yaw: float = float(w[3])
		var ws: float = float(w[4])
		var d := Vector3(sin(deg_to_rad(yaw)), 0.0, cos(deg_to_rad(yaw)))
		var q := PhysicsRayQueryParameters3D.create(entry + d * 0.75, entry - d * 0.5, 2)
		var wh := space.intersect_ray(q)
		if wh.is_empty():
			continue
		var n: Vector3 = wh["normal"]
		if absf(n.y) > 0.35:
			continue
		var wpos: Vector3 = wh["position"]
		var wn_yaw := atan2(n.x, n.z)
		var side := Vector3(cos(wn_yaw), 0.0, -sin(wn_yaw))
		wall_xforms.append(Transform3D(Basis(Vector3.UP, wn_yaw) * Basis.from_scale(Vector3(ws * 1.4, ws * 1.1, 1.0)), wpos + n * 0.012))
		# dripping streaks below the wall splash, projected onto the real wall
		for k in 3:
			var xoff := rng.randf_range(-ws * 0.5, ws * 0.5)
			var len := rng.randf_range(0.5, 1.3)
			var drop_y := wpos.y - 0.10 - len * 0.5
			var probe := Vector3(wpos.x, drop_y, wpos.z) + side * xoff
			var q2 := PhysicsRayQueryParameters3D.create(probe + n * 0.5, probe - n * 0.35, 2)
			var dh := space.intersect_ray(q2)
			if dh.is_empty() or absf((dh["normal"] as Vector3).y) > 0.35:
				continue
			var dpos: Vector3 = dh["position"]
			var fh := _floor_hit(space, dpos.x, dpos.z)
			var floor_y: float = (fh["position"] as Vector3).y if not fh.is_empty() else -0.12
			if drop_y - len * 0.5 < floor_y + 0.02:
				len = maxf(0.0, wpos.y - 0.10 - floor_y - 0.04)
				if len < 0.2:
					continue
			var center_y: float = wpos.y - 0.10 - len * 0.5
			wall_xforms.append(Transform3D(Basis(Vector3.UP, wn_yaw) * Basis.from_scale(Vector3(0.06, len, 1.0)), Vector3(dpos.x, center_y, dpos.z) + n * 0.014))

	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2(1.0, 1.0)
	_make_blood_multimesh(holder, "FloorBlood", floor_mesh, floor_mat, floor_xforms)
	var wall_mesh := QuadMesh.new()
	wall_mesh.size = Vector2(1.0, 1.0)
	_make_blood_multimesh(holder, "WallBlood", wall_mesh, wall_mat, wall_xforms)


static func _build_props(world: Node3D) -> void:
	var holder := Node3D.new()
	holder.name = "Props"
	world.add_child(holder)
	var placed := false
	var shapes: Dictionary = {}
	for p in _editor_props():
		var model := str(p["model"])
		var ps_res := PropLib._resolve_scene(model)
		if ps_res == null:
			continue
		var mesh := PropLib.merged_scene_mesh(model)
		var base_name := model.get_file().get_basename()
		if base_name.ends_with("_1k"):
			base_name = base_name.substr(0, base_name.length() - 3)
		var child_xf: Transform3D = p["child_xf"]
		var use_trimesh: bool = PropLib.TRIMESH_MODELS.has(model.get_file())
		var h := Node3D.new()
		h.name = "Prop_" + base_name
		holder.add_child(h)
		h.transform = p["holder_xf"]
		if mesh != null:
			var mi := MeshInstance3D.new()
			mi.name = "Mesh"
			mi.mesh = mesh
			mi.transform = child_xf
			h.add_child(mi)
			if use_trimesh:
				PropLib.add_trimesh_body(h, 8, shapes)
			else:
				PropLib.add_box_body(h, mesh.get_aabb(), child_xf, 8)
		else:
			# Keep original imported nodes (and their generated LODs) for models
			# where merging would not pay off.
			var inst := ps_res.instantiate() as Node3D
			if inst == null:
				h.queue_free()
				continue
			h.add_child(inst)
			inst.transform = child_xf
			if use_trimesh:
				PropLib.add_trimesh_body(h, 8, shapes)
			else:
				PropLib.add_box_body_aabb(h, PropLib.compute_aabb(inst), 8)
		placed = true
	if placed:
		return
	for p in HospitalData.PROP_DEFS:
		var pos: Vector3 = p["pos"]
		PropLib.add_model(holder, str(p["model"]), pos, float(p.get("yaw", 0.0)), float(p.get("h", 1.0)), 0.0, bool(p.get("solid", false)), float(p.get("w", 0.0)), float(p.get("d", 0.0)))


## Props placed in the editor under MapEditor/Props (any GLB/glTF instance)
## become live scene props in-game. Read from the PackedScene state so the
## map GLB is not instantiated twice.
static func _editor_props() -> Array:
	var out: Array = []
	var ps := load("res://scenes/map_editor.tscn") as PackedScene
	if ps == null:
		return out
	var st := ps.get_state()
	var map_off := _editor_map_offset()
	# Props live under ./Props/<holder>. A holder can own several model
	# children (Model, Model2, ... after duplicating inside the holder), or
	# be a direct scene instance itself. Keep the exact editor transforms so
	# what is placed in the editor is what the game renders.
	for i in st.get_node_count():
		var path := str(st.get_node_path(i))
		if not path.begins_with("./Props/") or path.count("/") != 2:
			continue
		var xf := Transform3D.IDENTITY
		for p in st.get_node_property_count(i):
			if str(st.get_node_property_name(i, p)) == "transform":
				xf = st.get_node_property_value(i, p)
		var kids := _child_xforms(st, path)
		var emitted := false
		for k in kids:
			if not k.has("model"):
				continue
			var xf_m: Transform3D = k["xf"]
			var rest: Vector3 = k["rest"]
			var centro := xf_m.origin - xf_m.basis * rest
			var pos := xf * centro
			var hxf := xf
			if pos.y > 0.0:
				pos -= map_off
				hxf.origin -= map_off
			out.append({
				"model": str(k["model"]),
				"holder_xf": hxf,
				"child_xf": xf_m,
				"pos": pos,
				"yaw": rad_to_deg(xf.basis.get_euler().y),
				"scale": xf.basis.get_scale().x,
			})
			emitted = true
		if emitted:
			continue
		var inst := st.get_node_instance(i)
		if inst != null and inst.resource_path != "":
			var pos := xf.origin
			var hxf := xf
			if pos.y > 0.0:
				pos -= map_off
				hxf.origin -= map_off
			out.append({
				"model": str(inst.resource_path),
				"holder_xf": hxf,
				"child_xf": Transform3D.IDENTITY,
				"pos": pos,
				"yaw": rad_to_deg(xf.basis.get_euler().y),
				"scale": xf.basis.get_scale().x,
			})
	return out


## External scene instances (Model, Model2, ...) under a holder, with their
## local transform and the rest_pos metadata written when the holder was
## built. Mesh children without a scene (battery markers) are included too.
static func _child_xforms(st: SceneState, holder_path: String) -> Array:
	var out: Array = []
	for i in st.get_node_count():
		var p := str(st.get_node_path(i))
		if not p.begins_with(holder_path + "/") or p.count("/") != 3:
			continue
		var inst := st.get_node_instance(i)
		var model_path := str(inst.resource_path) if inst != null else ""
		var xf := Transform3D.IDENTITY
		var rest := Vector3.ZERO
		var has_rest := false
		for k in st.get_node_property_count(i):
			var pn := str(st.get_node_property_name(i, k))
			if pn == "transform":
				xf = st.get_node_property_value(i, k)
			elif pn == "metadata/rest_pos":
				rest = st.get_node_property_value(i, k)
				has_rest = true
		if model_path == "" and not has_rest:
			continue
		var entry := {"name": str(p.get_file()), "xf": xf, "rest": rest}
		if model_path != "":
			entry["model"] = model_path
		out.append(entry)
	return out


static func _child_xform(st: SceneState, holder_path: String) -> Dictionary:
	var kids := _child_xforms(st, holder_path)
	if kids.is_empty():
		return {}
	return kids[0]


## Effective center-bottom placement of a holder (and its Model child, if it
## was moved/rotated/scaled in the editor). Keeps editing the child node
## equivalent to editing the holder.
static func _compose_xf(xf_h: Transform3D, child: Dictionary) -> Dictionary:
	var s_h := xf_h.basis.get_scale().x
	var yaw_h := xf_h.basis.get_euler().y
	if child.is_empty():
		return {
			"pos": xf_h.origin,
			"yaw": rad_to_deg(yaw_h),
			"scale": s_h,
			"py": xf_h.origin.y,
		}
	var xf_m: Transform3D = child["xf"]
	var rest: Vector3 = child["rest"]
	var s_m := xf_m.basis.get_scale().x
	var yaw_m := xf_m.basis.get_euler().y
	var c_local := Vector3(-rest.x * s_m, 0.0, -rest.z * s_m)
	var centro_local := xf_m.origin + (Basis(Vector3.UP, yaw_m) * c_local)
	var centro := xf_h * centro_local
	# Vertical lift of the child relative to its rest position (scaling pivot
	# included), so props/items placed on top of something keep that height.
	var lift_local := xf_m.origin.y - rest.y * s_m
	var py := xf_h.origin.y + (xf_h.basis * Vector3(0.0, lift_local, 0.0)).y
	return {
		"pos": Vector3(centro.x, py, centro.z),
		"yaw": rad_to_deg(yaw_h + yaw_m),
		"scale": s_h * s_m,
		"py": centro.y,
	}


static func _build_lockers(world: Node3D) -> void:
	var holder := Node3D.new()
	holder.name = "Lockers"
	world.add_child(holder)
	var layout := GameplayLayout.load_layout()
	var i := 0
	for d in layout["lockers"]:
		var n := LockerNode.new()
		holder.add_child(n)
		var pos: Vector3 = d["pos"]
		n.setup(pos, float(d["yaw"]), str(d.get("id", str(i))))
		i += 1


static func _build_items(world: Node3D) -> void:
	var holder := Node3D.new()
	holder.name = "Items"
	world.add_child(holder)
	var layout := GameplayLayout.load_layout()
	for m in _marker_items():
		var kind := str(m["kind"])
		var pos := Vector3(float(m["x"]), float(m.get("y", -0.08)), float(m["z"]))
		var node := PickupNode.new()
		holder.add_child(node)
		match kind:
			"key_cadeado":
				node.setup(kind, "Chave do Cadeado", pos)
			"key_portao":
				node.setup(kind, "Chave do Portão", pos)
			"battery":
				node.setup(kind, "Pilhas", pos)
			"note":
				var title := str(m.get("title", "Nota"))
				node.setup("note", title, pos)
				node.extra = {"title": title, "text": str(m.get("text", ""))}
			_:
				holder.remove_child(node)
				node.queue_free()
				continue
		node.set_meta("snap_xz", Vector2(pos.x, pos.z))
		node.set_meta("snap_y", pos.y)
	var cab_cfg: Dictionary = layout["cabinet"]
	var cab := PadlockCabinet.new()
	cab.configure(cab_cfg["pos"], float(cab_cfg["yaw"]))
	holder.add_child(cab)
	var gen_cfg: Dictionary = layout["generator"]
	var gen := GeneratorNode.new()
	gen.configure(gen_cfg["pos"], float(gen_cfg["yaw"]))
	holder.add_child(gen)
	var panel_cfg: Dictionary = layout["panel"]
	var panel := LockPanel.new()
	panel.configure(panel_cfg["pos"], float(panel_cfg["yaw"]))
	holder.add_child(panel)


## Item positions come from res://scenes/map_editor.tscn (markers the level
## designer drags in the Godot editor). Reads the PackedScene state without
## instantiating the heavy map GLB. Falls back to HospitalData if missing.
static func _marker_items() -> Array:
	var out: Array = []
	var ps := load("res://scenes/map_editor.tscn") as PackedScene
	if ps != null:
		var st := ps.get_state()
		for i in st.get_node_count():
			var path := str(st.get_node_path(i))
			if not path.begins_with("./Items/") or path.count("/") != 2:
				continue
			var kind := ""
			var x := 0.0
			var z := 0.0
			var title := ""
			var text := ""
			var t_xf := Transform3D.IDENTITY
			for p in st.get_node_property_count(i):
				var pname := str(st.get_node_property_name(i, p))
				var pval: Variant = st.get_node_property_value(i, p)
				match pname:
					"metadata/kind":
						kind = str(pval)
					"metadata/title":
						title = str(pval)
					"metadata/text":
						text = str(pval)
					"transform":
						t_xf = pval
					"position":
						t_xf.origin = pval
			if kind != "":
				var world_pos := t_xf.origin
				var kids := _child_xforms(st, path)
				if not kids.is_empty():
					var k: Dictionary = kids[0]
					var cm: Transform3D = k["xf"]
					var rest: Vector3 = k["rest"]
					world_pos = t_xf * (cm.origin - cm.basis * rest)
				if world_pos.y > 0.05:
					world_pos -= _editor_map_offset()
				x = world_pos.x
				z = world_pos.z
				out.append({"kind": kind, "x": x, "y": world_pos.y, "z": z, "title": title, "text": text})
	if not out.is_empty():
		return out
	out.append({"kind": "key_cadeado", "x": HospitalData.KEY_CADEADO_POS.x, "y": -0.08, "z": HospitalData.KEY_CADEADO_POS.z})
	out.append({"kind": "key_portao", "x": HospitalData.KEY_PORTAO_POS.x, "y": -0.08, "z": HospitalData.KEY_PORTAO_POS.z})
	for bp in HospitalData.BATTERY_POS:
		out.append({"kind": "battery", "x": bp.x, "y": -0.08, "z": bp.z})
	for note in HospitalData.NOTE_DEFS:
		var np: Vector3 = note["pos"]
		out.append({"kind": "note", "x": np.x, "y": -0.08, "z": np.z, "title": str(note["title"]), "text": str(note["text"])})
	return out


static func _snap_items(world: Node3D) -> void:
	var items := world.get_node_or_null("Items")
	if items == null:
		return
	var space := world.get_world_3d().direct_space_state
	if space == null:
		return
	for c in items.get_children():
		if not (c is PickupNode):
			continue
		var pn := c as PickupNode
		if not pn.has_meta("snap_xz"):
			continue
		var xz: Vector2 = pn.get_meta("snap_xz")
		var my: float = pn.get_meta("snap_y") if pn.has_meta("snap_y") else -0.08
		pn.remove_meta("snap_xz")
		if pn.has_meta("snap_y"):
			pn.remove_meta("snap_y")
		# Ground/default markers scan from above (so an item dragged over a
		# table lands on it); elevated markers scan just above their height.
		var start_y := 1.55 if my <= 0.15 else minf(my + 0.15, 2.4)
		var q := PhysicsRayQueryParameters3D.create(Vector3(xz.x, start_y, xz.y), Vector3(xz.x, -1.5, xz.y), 10)
		var hit := space.intersect_ray(q)
		var y: float = (hit["position"] as Vector3).y if not hit.is_empty() else -0.10
		pn.position = Vector3(xz.x, y + 0.004, xz.y)


static func _build_gate(world: Node3D) -> void:
	var gate_cfg: Dictionary = GameplayLayout.load_layout()["gate"]
	var gate := GateNode.new()
	gate.configure(gate_cfg["pos"], float(gate_cfg["yaw"]))
	gate.width = HospitalData.GATE_WIDTH
	world.add_child(gate)
