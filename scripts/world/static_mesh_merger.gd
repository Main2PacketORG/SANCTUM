extends RefCounted
## Bakes static MeshInstance3D trees into a single multi-surface ArrayMesh.
##
## Rendering cost for static prop/room-dressing models is dominated by the
## number of draw calls: an editor prop such as doctor_office ships as 59
## separate MeshInstance3D nodes. Merging all surfaces sharing one material
## into a single mesh turns those into one node with a handful of surfaces.
## Merged meshes are cached per source model so repeated placements share one
## Mesh resource (and therefore one physics shape cache entry).

static var _scene_cache: Dictionary = {}
static var _scene_failed: Dictionary = {}


## Returns a cached merged mesh for a PackedScene in the scene root's parent
## space (root transform baked in). Returns null when the scene should keep its
## original imported nodes (single-mesh / near zero draw-call savings / high
## tri count where the importer's automatic LODs are worth more) or cannot be
## merged safely (skinned or skeletal content).
static func scene_mesh(ps: PackedScene, key: String) -> ArrayMesh:
	if _scene_cache.has(key):
		return _scene_cache[key] as ArrayMesh
	if _scene_failed.has(key):
		return null
	if ps == null:
		_scene_failed[key] = true
		return null
	var inst := ps.instantiate() as Node3D
	if inst == null:
		_scene_failed[key] = true
		return null
	var info := _analyze(inst)
	# Merge whenever a model is assembled from several MeshInstance3D nodes.
	# Single-mesh models keep their imported geometry (and generated LODs).
	if int(info["meshes"]) <= 1:
		_scene_failed[key] = true
		inst.free()
		return null
	var mesh := merge_subtree(inst)
	inst.free()
	if mesh == null:
		_scene_failed[key] = true
		return null
	_scene_cache[key] = mesh
	return mesh


static func _analyze(root: Node) -> Dictionary:
	var meshes := 0
	var tris := 0
	var mats: Dictionary = {}
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			if mi.mesh != null:
				meshes += 1
				for s in mi.mesh.get_surface_count():
					var mat: Material = mi.material_override
					if mat == null:
						mat = mi.mesh.surface_get_material(s)
					mats[mat.get_instance_id() if mat != null else 0] = true
					if mi.mesh is ArrayMesh:
						var am := mi.mesh as ArrayMesh
						var idx_len := am.surface_get_array_index_len(s)
						if idx_len > 0:
							tris += idx_len / 3
						else:
							tris += am.surface_get_array_len(s) / 3
					else:
						tris += 64
		for c in n.get_children():
			stack.append(c)
	return {"meshes": meshes, "materials": mats.size(), "tris": tris}


## Merges every MeshInstance3D under `root` into one ArrayMesh expressed in
## root's PARENT space (root.transform included). `root` is not modified.
static func merge_subtree(root: Node3D, exclude: Array = []) -> ArrayMesh:
	return _merge_nodes(root, true, exclude)


## Counts MeshInstance3D nodes that would be merged by merge_children_in_place.
static func count_mergable_meshes(root: Node3D, exclude: Array = []) -> int:
	return _count_meshes(root, exclude)


## Merges all MeshInstance3D descendants of `root` (excluding subtrees listed
## in `exclude`) into one MeshInstance3D parented to `root`. Original mesh
## nodes are removed. Returns the new MeshInstance3D, or null if nothing was
## merged or the tree contains unsupported skinned content.
static func merge_children_in_place(root: Node3D, exclude: Array = []) -> MeshInstance3D:
	var merged := _merge_nodes(root, false, exclude)
	if merged == null:
		return null
	_remove_meshes(root, exclude)
	var mi := MeshInstance3D.new()
	mi.name = "Merged"
	mi.mesh = merged
	root.add_child(mi)
	return mi


## Non-destructive local-space merge of `root`'s children (excludes root.transform).
static func merge_children_local(root: Node3D, exclude: Array = []) -> ArrayMesh:
	return _merge_nodes(root, false, exclude)


static func _merge_nodes(root: Node3D, include_root_xf: bool, exclude: Array) -> ArrayMesh:
	if root == null:
		return null
	# Never merge animated/skinned hierarchies.
	if root is Skeleton3D or root.find_children("*", "Skeleton3D", true, false).size() > 0:
		return null
	var acc: Dictionary = {}
	var state := {"aborted": false, "surfaces": 0}
	var xf := root.transform if include_root_xf else Transform3D.IDENTITY
	if root is MeshInstance3D:
		_collect(root as MeshInstance3D, xf, [], acc, state)
	for c in root.get_children():
		if c is Node3D:
			_collect(c as Node3D, xf * (c as Node3D).transform, exclude, acc, state)
		elif not exclude.has(c):
			_collect(c, xf, exclude, acc, state)
	if bool(state["aborted"]) or int(state["surfaces"]) == 0:
		return null
	var out := ArrayMesh.new()
	for key in acc.keys():
		var grp: Dictionary = acc[key]
		var mat: Material = grp["mat"]
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		if mat != null:
			st.set_material(mat)
		for item in grp["items"]:
			var entry: Array = item
			st.append_from(entry[0] as Mesh, int(entry[1]), entry[2] as Transform3D)
		st.commit(out)
	if out.get_surface_count() == 0:
		return null
	return out


static func _collect(node: Node, xf: Transform3D, exclude: Array, acc: Dictionary, state: Dictionary) -> void:
	if exclude.has(node) or bool(state["aborted"]):
		return
	if node is Skeleton3D:
		state["aborted"] = true
		return
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.skin != null or not mi.skeleton.is_empty():
			state["aborted"] = true
			return
		if mi.mesh != null:
			_collect_mesh(mi, xf, acc, state)
	for c in node.get_children():
		var cxf := xf
		if c is Node3D:
			cxf = xf * (c as Node3D).transform
		_collect(c, cxf, exclude, acc, state)


static func _collect_mesh(mi: MeshInstance3D, xf: Transform3D, acc: Dictionary, state: Dictionary) -> void:
	if mi.skin != null or not mi.skeleton.is_empty():
		state["aborted"] = true
		return
	if mi.mesh == null:
		return
	if mi.mesh is ArrayMesh and (mi.mesh as ArrayMesh).get_blend_shape_count() > 0:
		state["aborted"] = true
		return
	for s in mi.mesh.get_surface_count():
		var mat: Material = mi.material_override
		if mat == null:
			mat = mi.mesh.surface_get_material(s)
		var key: int = mat.get_instance_id() if mat != null else 0
		if not acc.has(key):
			acc[key] = {"mat": mat, "items": []}
		(acc[key]["items"] as Array).append([mi.mesh, s, xf])
		state["surfaces"] = int(state["surfaces"]) + 1


static func _remove_meshes(node: Node, exclude: Array) -> void:
	var doomed: Array = []
	_gather_meshes(node, exclude, doomed)
	for n in doomed:
		var mi := n as Node
		if is_instance_valid(mi):
			var p := mi.get_parent()
			if p != null:
				p.remove_child(mi)
			mi.free()


static func _gather_meshes(node: Node, exclude: Array, out: Array) -> void:
	for c in node.get_children():
		if exclude.has(c):
			continue
		if c is MeshInstance3D:
			out.append(c)
			continue
		_gather_meshes(c, exclude, out)


static func _count_meshes(node: Node, exclude: Array) -> int:
	var n := 0
	for c in node.get_children():
		if exclude.has(c):
			continue
		if c is MeshInstance3D:
			n += 1
		n += _count_meshes(c, exclude)
	return n
