class_name GameplayLayout
extends RefCounted
## Reads gameplay object placement from res://scenes/map_editor.tscn.
##
## Gameplay objects live under ./Gameplay/<name> and carry metadata/kind:
##   "generator", "padlock_cabinet", "lock_panel", "gate", "locker".
## Each holder's transform gives floor position (x, y, z) and yaw (degrees
## around Y). Any kind not present in the scene falls back to HospitalData.

const DEFAULT_SCENE := "res://scenes/map_editor.tscn"


static func load_layout(scene_path: String = DEFAULT_SCENE) -> Dictionary:
	var out := _default_layout()
	if scene_path == "" or not ResourceLoader.exists(scene_path):
		return out
	var ps := load(scene_path) as PackedScene
	if ps == null:
		return out
	var st := ps.get_state()
	if st == null:
		return out
	var map_offset := Vector3.ZERO
	for i in st.get_node_count():
		if str(st.get_node_path(i)) == "./Map":
			map_offset = _read_transform(st, i).origin
			break
	var lockers_from_scene := false
	for i in st.get_node_count():
		var path := str(st.get_node_path(i))
		if path.count("/") != 2 or not path.begins_with("./Gameplay/"):
			continue
		var kind := str(_attr(st, i, "metadata/kind"))
		if kind == "":
			continue
		var entry := _entry(st, i)
		if kind == "generator":
			# The generator visual is a GLB instance nested under the holder;
			# dragging it in the editor moves the visual, not the holder. Use
			# the visual's actual world bounds so the in-game generator lands
			# where it is seen in the editor.
			var ab := _generator_visual_aabb(st, path)
			if ab.size != Vector3.ZERO:
				entry["pos"] = Vector3(ab.position.x + ab.size.x * 0.5, ab.position.y, ab.position.z + ab.size.z * 0.5)
		if (entry["pos"] as Vector3).y > 0.0:
			# Editor-frame placement (on the shifted editor floor): bring it
			# back to the raw map frame used at runtime.
			entry["pos"] = (entry["pos"] as Vector3) - map_offset
		match kind:
			"generator":
				out["generator"] = entry
			"padlock_cabinet":
				out["cabinet"] = entry
			"lock_panel":
				out["panel"] = entry
			"gate":
				out["gate"] = entry
			"locker":
				if not lockers_from_scene:
					lockers_from_scene = true
					out["lockers"] = []
				var lockers: Array = out["lockers"]
				lockers.append({
					"pos": entry["pos"],
					"yaw": entry["yaw"],
					"id": str(lockers.size()),
				})
	return out


## World-space AABB (editor frame) of the meshes under ./Gameplay/<holder>,
## composing SceneState transforms down to instanced model roots.
static func _generator_visual_aabb(st: SceneState, gen_path: String) -> AABB:
	var idx_by_path: Dictionary = {}
	for i in st.get_node_count():
		var path := str(st.get_node_path(i))
		if path == gen_path or path.begins_with(gen_path + "/"):
			idx_by_path[path] = i
	if not idx_by_path.has(gen_path):
		return AABB()
	var world_xf: Dictionary = {}
	var result := AABB()
	var has_box := false
	for path in idx_by_path:
		var i: int = idx_by_path[path]
		var wxf := _compose_world_xf(st, idx_by_path, path, world_xf)
		if path == gen_path:
			continue
		var inst := st.get_node_instance(i)
		if inst != null and inst.resource_path != "":
			var sub := load(inst.resource_path) as PackedScene
			if sub == null:
				continue
			var inst_node := sub.instantiate() as Node3D
			if inst_node == null:
				continue
			var box := PropLib.compute_aabb(inst_node)
			inst_node.free()
			if box.size != Vector3.ZERO:
				var wbox: AABB = _compose_world_xf(st, idx_by_path, path, world_xf) * box
				if not has_box:
					result = wbox
					has_box = true
				else:
					result = result.merge(wbox)
	return result


static func _compose_world_xf(st: SceneState, idx_by_path: Dictionary, path: String, cache: Dictionary) -> Transform3D:
	if cache.has(path):
		return cache[path]
	var i: int = idx_by_path[path]
	var local := _read_transform(st, i)
	var parent := path.get_base_dir()
	if not idx_by_path.has(parent):
		cache[path] = local
		return local
	var wxf := _compose_world_xf(st, idx_by_path, parent, cache) * local
	cache[path] = wxf
	return wxf


static func _attr(st: SceneState, i: int, prop: String) -> Variant:
	for p in st.get_node_property_count(i):
		if str(st.get_node_property_name(i, p)) == prop:
			return st.get_node_property_value(i, p)
	return null


static func _entry(st: SceneState, i: int) -> Dictionary:
	var t := _read_transform(st, i)
	return {
		"pos": t.origin,
		"yaw": rad_to_deg(t.basis.get_euler().y),
	}


static func _read_transform(st: SceneState, i: int) -> Transform3D:
	var t := Transform3D.IDENTITY
	var has_xf := false
	for p in st.get_node_property_count(i):
		var pn := str(st.get_node_property_name(i, p))
		if pn == "transform":
			var tv: Variant = st.get_node_property_value(i, p)
			if tv is Transform3D:
				t = tv
				has_xf = true
		elif pn == "position" and not has_xf:
			var pv: Variant = st.get_node_property_value(i, p)
			if pv is Vector3:
				t.origin = pv
	return t


static func _default_layout() -> Dictionary:
	var lockers: Array = []
	for i in HospitalData.LOCKER_DEFS.size():
		var d: Dictionary = HospitalData.LOCKER_DEFS[i]
		lockers.append({
			"pos": d["pos"] as Vector3,
			"yaw": float(d.get("yaw", 0.0)),
			"id": str(i),
		})
	return {
		"generator": {"pos": HospitalData.GENERATOR_POS, "yaw": HospitalData.GENERATOR_YAW},
		"cabinet": {"pos": HospitalData.CABINET_POS, "yaw": HospitalData.CABINET_YAW},
		"panel": {"pos": HospitalData.LOCK_PANEL_POS, "yaw": HospitalData.LOCK_PANEL_YAW},
		"gate": {"pos": HospitalData.GATE_POS, "yaw": 0.0},
		"lockers": lockers,
	}
