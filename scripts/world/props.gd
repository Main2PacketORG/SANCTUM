class_name PropLib
extends RefCounted
## GLB / glTF loading with auto-fit (height, center XZ, ground on y=0).

const StaticMeshMerger := preload("res://scripts/world/static_mesh_merger.gd")
static var _scene_cache: Dictionary = {}

## Props complex enough to keep exact triangle collision. Everything else
## uses a tight oriented box derived from the merged mesh AABB: the original
## per-submesh trimesh generation for 67 editor props cost ~1.2 s of load time.
const TRIMESH_MODELS: Array = ["reception_desk.glb", "autopsy_lab.glb", "doctor_office.glb"]


## Cached merged ArrayMesh for a model path (see StaticMeshMerger).
static func merged_scene_mesh(model: String) -> ArrayMesh:
	var ps := _resolve_scene(model)
	if ps == null:
		return null
	return StaticMeshMerger.scene_mesh(ps, model)


static func _resolve_scene(model: String) -> PackedScene:
	if _scene_cache.has(model):
		return _scene_cache[model]
	var path := ""
	if model.begins_with("props/"):
		var sub := model.substr(6)
		var dir_path := "res://assets/models/props/" + sub + "/"
		# Direct guesses first: imported scenes are remapped in exported builds,
		# where the source .gltf/.glb may not be listed by DirAccess.
		for cand in [
			dir_path + sub + "_1k.gltf", dir_path + sub + ".gltf",
			dir_path + sub + ".glb", dir_path + sub + "_1k.glb",
		]:
			if ResourceLoader.exists(cand):
				path = cand
				break
		if path == "":
			var da := DirAccess.open(dir_path)
			if da != null:
				for f in da.get_files():
					if f.ends_with(".gltf") or f.ends_with(".glb"):
						path = dir_path + f
						break
	elif model.begins_with("sketchfab/"):
		var n := model.substr(10)
		path = "res://assets/models/sketchfab/%s/%s.glb" % [n, n]
	elif model.begins_with("res://"):
		path = model
	if path != "" and ResourceLoader.exists(path):
		_scene_cache[model] = load(path) as PackedScene
	else:
		push_warning("PropLib: model not found " + model + " -> " + path)
		_scene_cache[model] = null
	return _scene_cache[model]


static func add_model(parent: Node, model: String, pos: Vector3, yaw_deg: float = 0.0, target_h: float = 0.0, ceil_height: float = 0.0, solid: bool = false, col_w: float = 0.0, col_d: float = 0.0) -> Node3D:
	var ps := _resolve_scene(model)
	if ps == null:
		return null
	var holder := Node3D.new()
	holder.name = "Prop_" + model.get_file()
	parent.add_child(holder)
	holder.position = pos
	holder.rotation_degrees = Vector3(0, yaw_deg, 0)

	var fit := Node3D.new()
	fit.name = "Fit"
	holder.add_child(fit)
	var aabb := AABB()
	var merged := merged_scene_mesh(model)
	if merged != null:
		var mmi := MeshInstance3D.new()
		mmi.name = "Model"
		mmi.mesh = merged
		fit.add_child(mmi)
		aabb = merged.get_aabb()
	else:
		var inst := ps.instantiate() as Node3D
		if inst == null:
			holder.queue_free()
			return null
		fit.add_child(inst)
		aabb = compute_aabb(inst)
	var s := 1.0
	if target_h > 0.0 and aabb.size.y > 0.0001:
		s = target_h / aabb.size.y
	fit.scale = Vector3(s, s, s)
	fit.position.x = -(aabb.position.x + aabb.size.x * 0.5) * s
	fit.position.z = -(aabb.position.z + aabb.size.z * 0.5) * s
	if ceil_height > 0.0:
		var top_desired := ceil_height - ceil_height * 0.1
		fit.position.y = top_desired - (aabb.position.y + aabb.size.y) * s
	else:
		fit.position.y = -aabb.position.y * s

	if solid:
		var body := StaticBody3D.new()
		body.collision_layer = 8
		body.collision_mask = 0
		holder.add_child(body)
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		var ew: float = aabb.size.x * s
		var eh: float = aabb.size.y * s
		var ed: float = aabb.size.z * s
		box.size = Vector3(
			col_w if col_w > 0.0 else clampf(ew, 0.4, 12.0),
			maxf(eh, 0.5),
			col_d if col_d > 0.0 else clampf(ed, 0.4, 12.0)
		)
		cs.shape = box
		cs.position = Vector3(0, box.size.y * 0.5, 0)
		body.add_child(cs)
	return holder


## AABB of all meshes under root, expressed in root's PARENT space
## (root's own transform included).
static func compute_aabb(root: Node3D) -> AABB:
	var has := false
	var result := AABB()
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			if mi.mesh != null:
				var local := mi.get_aabb()
				var xf := _transform_up_to(mi, root)
				var box := xf * local
				if not has:
					result = box
					has = true
				else:
					result = result.merge(box)
		for c in n.get_children():
			stack.append(c)
	return result


static func _transform_up_to(node: Node3D, root: Node3D) -> Transform3D:
	# accumulates from node up to and INCLUDING root.transform
	var t := Transform3D.IDENTITY
	var cur: Node = node
	var guard := 0
	while cur != null and cur is Node3D and guard < 200:
		guard += 1
		t = (cur as Node3D).transform * t
		if cur == root:
			break
		cur = cur.get_parent()
	return t


## Transform of `node` relative to `stop` (excludes stop's own transform).
static func rel_transform(node: Node3D, stop: Node) -> Transform3D:
	var x := Transform3D.IDENTITY
	var cur: Node = node
	var guard := 0
	while cur != null and cur != stop and cur is Node3D and guard < 200:
		guard += 1
		x = (cur as Node3D).transform * x
		cur = cur.get_parent()
	return x


## Single oriented box collision from an AABB already expressed in holder space.
static func add_box_body_aabb(holder: Node3D, holder_aabb: AABB, layer: int = 8) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = "Collision"
	body.collision_layer = layer
	body.collision_mask = 0
	holder.add_child(body)
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(maxf(holder_aabb.size.x, 0.02), maxf(holder_aabb.size.y, 0.02), maxf(holder_aabb.size.z, 0.02))
	cs.shape = box
	cs.position = holder_aabb.get_center()
	body.add_child(cs)
	return body


## Single tight oriented box collision for a prop visual mesh.
## `mesh_aabb` is in mesh-local space; `mesh_xf` places the MeshInstance3D
## under `holder`.
static func add_box_body(holder: Node3D, mesh_aabb: AABB, mesh_xf: Transform3D, layer: int = 8) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = "Collision"
	body.collision_layer = layer
	body.collision_mask = 0
	holder.add_child(body)
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(maxf(mesh_aabb.size.x, 0.02), maxf(mesh_aabb.size.y, 0.02), maxf(mesh_aabb.size.z, 0.02))
	cs.shape = box
	cs.transform = Transform3D(mesh_xf.basis, mesh_xf * mesh_aabb.get_center())
	body.add_child(cs)
	return body


## Solid trimesh collision for every mesh under `holder`, in holder-local
## space. One shape is shared per Mesh resource through `shape_cache`.
static func add_trimesh_body(holder: Node3D, layer: int = 2, shape_cache: Dictionary = {}) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = "Collision"
	body.collision_layer = layer
	body.collision_mask = 0
	holder.add_child(body)
	var stack: Array = [holder]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur != holder and cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			if mi.mesh != null:
				var key := mi.mesh.get_instance_id()
				if not shape_cache.has(key):
					var sh: Shape3D = mi.mesh.create_trimesh_shape()
					if sh is ConcavePolygonShape3D:
						(sh as ConcavePolygonShape3D).backface_collision = true
					shape_cache[key] = sh
				var shape: Shape3D = shape_cache[key]
				if shape != null:
					var cs := CollisionShape3D.new()
					cs.shape = shape
					cs.transform = rel_transform(mi, holder)
					body.add_child(cs)
		for ch in cur.get_children():
			stack.append(ch)
	return body


## Kept for compatibility: legacy helper name used by RemotePlayer.
static func _compute_aabb(root: Node3D) -> AABB:
	return compute_aabb(root)


## Wraps a character root under a new fit node inside `parent` and scales it to target_h.
static func add_character(parent: Node3D, ps: PackedScene, target_h: float, face_fix_pi: bool = true) -> Dictionary:
	var fit := Node3D.new()
	fit.name = "Fit"
	parent.add_child(fit)
	var inst := ps.instantiate() as Node3D
	fit.add_child(inst)
	var aabb := compute_aabb(inst)
	var s := 1.0
	if aabb.size.y > 0.0001:
		s = target_h / aabb.size.y
	fit.scale = Vector3(s, s, s)
	fit.position = Vector3(
		-(aabb.position.x + aabb.size.x * 0.5) * s,
		-aabb.position.y * s,
		-(aabb.position.z + aabb.size.z * 0.5) * s
	)
	if face_fix_pi:
		fit.rotation.y = PI
	return {"fit": fit, "inst": inst, "scale": s, "aabb": aabb}
