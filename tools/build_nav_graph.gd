extends SceneTree
## Offline tool: builds a walkable grid graph over the Sketchfab hospital parts.
## Output: res://assets/models/maps/nav_nodes.bin  { "nodes": PackedVector3Array, "edges": PackedInt32Array }
## Run: godot --headless --path <proj> --script res://tools/build_nav_graph.gd

const PART_DIR := "res://assets/models/maps/"
const PART_FILES := ["backrooms.glb"]
const OUT_PATH := "res://assets/models/maps/nav_nodes.bin"

const CELL := 0.25
const CLUSTER_Y := 0.32
const MAX_CLIMB := 0.46
const DIAG_CLIMB := 0.36
const MIN_NORMAL_Y := 0.72
const HEADROOM := 1.72
const WALL_CHECK_H := 0.9
const NODE_CLEARANCE := 0.36
const EDGE_CLEARANCE := 0.30

var holder: Node3D
var body: StaticBody3D
var frame := 0
var cells: Dictionary = {}  # Vector2i -> Array[float] (y clusters)
var nodes: PackedVector3Array = PackedVector3Array()
var cell_nodes: Dictionary = {}  # Vector2i -> PackedInt32Array
var edges: PackedInt32Array = PackedInt32Array()
var t0 := 0
var ray_count := 0


func _initialize() -> void:
	t0 = Time.get_ticks_msec()
	holder = Node3D.new()
	root.add_child(holder)
	for f in PART_FILES:
		var ps: PackedScene = load(PART_DIR + f)
		if ps == null:
			print("load failed ", f)
			continue
		var inst: Node3D = ps.instantiate()
		holder.add_child(inst)
	print("loaded in ", Time.get_ticks_msec() - t0, " ms")


func _is_door(n: Node) -> bool:
	var nm := str(n.name)
	if nm.begins_with("door") and nm.contains("_SM"):
		return true
	if nm == "Gate_SM":
		return true
	return false


func _walk_meshes(n: Node, xf: Transform3D) -> void:
	if _is_door(n):
		return
	var cur_xf := xf
	if n is Node3D:
		cur_xf = xf * (n as Node3D).transform
	if n is MeshInstance3D:
		var mi: MeshInstance3D = n
		if mi.mesh != null:
			_raster_mesh(mi.mesh, cur_xf)
	for ch in n.get_children():
		_walk_meshes(ch, cur_xf)


func _add_sample(cx: int, cz: int, y: float) -> void:
	var key := Vector2i(cx, cz)
	if not cells.has(key):
		cells[key] = [y]
		return
	var arr: Array = cells[key]
	for i in range(arr.size()):
		var cy: float = arr[i]
		if absf(cy - y) <= CLUSTER_Y:
			arr[i] = cy + (y - cy) * 0.15
			return
	arr.append(y)


func _raster_mesh(mesh: Mesh, xf: Transform3D) -> void:
	for s in range(mesh.get_surface_count()):
		var arrays := mesh.surface_get_arrays(s)
		if arrays.size() <= Mesh.ARRAY_INDEX:
			continue
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		if verts == null or verts.size() < 3:
			continue
		var idx = arrays[Mesh.ARRAY_INDEX]
		var has_idx: bool = idx != null and idx.size() >= 3
		var tri_count: int = (idx.size() if has_idx else verts.size()) / 3
		for t in range(tri_count):
			var i0: int
			var i1: int
			var i2: int
			if has_idx:
				i0 = idx[t * 3]
				i1 = idx[t * 3 + 1]
				i2 = idx[t * 3 + 2]
			else:
				i0 = t * 3
				i1 = t * 3 + 1
				i2 = t * 3 + 2
			var a: Vector3 = xf * verts[i0]
			var b: Vector3 = xf * verts[i1]
			var c: Vector3 = xf * verts[i2]
			var n := (b - a).cross(c - a)
			var nlen := n.length()
			if nlen < 1e-9:
				continue
			if absf(n.y) / nlen < MIN_NORMAL_Y:
				continue
			# xz bbox in cells
			var x0: float = minf(a.x, minf(b.x, c.x))
			var x1: float = maxf(a.x, maxf(b.x, c.x))
			var z0: float = minf(a.z, minf(b.z, c.z))
			var z1: float = maxf(a.z, maxf(b.z, c.z))
			var cx0: int = int(floor(x0 / CELL))
			var cx1: int = int(floor(x1 / CELL))
			var cz0: int = int(floor(z0 / CELL))
			var cz1: int = int(floor(z1 / CELL))
			# 2D barycentric denominators
			var area2: float = (b.x - a.x) * (c.z - a.z) - (c.x - a.x) * (b.z - a.z)
			if absf(area2) < 1e-7:
				# vertical triangle: sample centroid cell
				_add_sample(int(floor((a.x + b.x + c.x) / 3.0 / CELL)), int(floor((a.z + b.z + c.z) / 3.0 / CELL)), (a.y + b.y + c.y) / 3.0)
				continue
			var inv := 1.0 / area2
			for cz in range(cz0, cz1 + 1):
				var pz: float = (cz + 0.5) * CELL
				for cx in range(cx0, cx1 + 1):
					var px: float = (cx + 0.5) * CELL
					var w1: float = ((b.x - a.x) * (pz - a.z) - (px - a.x) * (b.z - a.z)) * inv
					var w2: float = ((px - a.x) * (c.z - a.z) - (c.x - a.x) * (pz - a.z)) * inv
					# solve: P = a + u*(b-a) + v*(c-a)
					var u: float = ((px - a.x) * (c.z - a.z) - (c.x - a.x) * (pz - a.z)) * inv
					var v: float = ((b.x - a.x) * (pz - a.z) - (px - a.x) * (b.z - a.z)) * inv
					if u < -0.01 or v < -0.01 or u + v > 1.01:
						continue
					var y: float = a.y + (b.y - a.y) * u + (c.y - a.y) * v
					_add_sample(cx, cz, y)


func _build_collision() -> void:
	body = StaticBody3D.new()
	root.add_child(body)
	body.collision_layer = 2
	body.collision_mask = 0
	var count := 0
	var stack: Array = [holder]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if _is_door(cur):
			continue
		if cur is MeshInstance3D:
			var mi: MeshInstance3D = cur
			if mi.mesh != null:
				var shape: ConcavePolygonShape3D = mi.mesh.create_trimesh_shape()
				if shape != null and shape.get_faces().size() > 0:
					var cs := CollisionShape3D.new()
					cs.shape = shape
					body.add_child(cs)
					cs.transform = _rel_xform(mi, holder)
					count += 1
		for ch in cur.get_children():
			stack.append(ch)
	print("collision shapes=", count)


func _rel_xform(n: Node3D, stop: Node) -> Transform3D:
	var x := Transform3D.IDENTITY
	var cur: Node = n
	while cur != null and cur != stop and cur is Node3D:
		x = (cur as Node3D).transform * x
		cur = cur.get_parent()
	return x


func _process(_delta: float) -> bool:
	frame += 1
	if frame == 2:
		_build_collision()
	if frame == 5:
		_walk_meshes(holder, Transform3D.IDENTITY)
		var raw := 0
		for k in cells:
			raw += cells[k].size()
		print("raster done in ", Time.get_ticks_msec() - t0, " ms; cells=", cells.size(), " raw nodes=", raw)
	if frame == 8:
		_filter_nodes()
		return true
	return false


func _filter_nodes() -> void:
	var space: PhysicsDirectSpaceState3D = root.world_3d.direct_space_state
	var kept: PackedVector3Array = PackedVector3Array()
	var keys: Array = cells.keys()
	keys.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.x < b.x if a.x != b.x else a.y < b.y)
	var rejected_head := 0
	var rejected_floor := 0
	var rejected_clear := 0
	for key in keys:
		var ck: Vector2i = key
		var arr: Array = cells[ck]
		for yv in arr:
			var yy: float = yv
			var px: float = (ck.x + 0.5) * CELL
			var pz: float = (ck.y + 0.5) * CELL
			# floor must exist slightly below
			var q_down := PhysicsRayQueryParameters3D.create(Vector3(px, yy + 0.15, pz), Vector3(px, yy - 0.35, pz))
			q_down.hit_from_inside = false
			var hit_down := space.intersect_ray(q_down)
			ray_count += 1
			if hit_down.is_empty():
				rejected_floor += 1
				continue
			var floor_y: float = hit_down["position"].y
			# headroom
			var q_up := PhysicsRayQueryParameters3D.create(Vector3(px, floor_y + 0.15, pz), Vector3(px, floor_y + 0.15 + HEADROOM, pz))
			var hit_up := space.intersect_ray(q_up)
			ray_count += 1
			if not hit_up.is_empty():
				rejected_head += 1
				continue
			# body clearance: radial horizontal rays (robust on ramps, unlike capsules)
			var blocked := false
			for k in 8:
				var ang := float(k) * TAU / 8.0
				var off := Vector3(cos(ang) * NODE_CLEARANCE, 0.0, sin(ang) * NODE_CLEARANCE)
				for h in [0.4, 1.0, 1.5]:
					var from := Vector3(px, floor_y + h, pz)
					var q_side := PhysicsRayQueryParameters3D.create(from, from + off)
					if not space.intersect_ray(q_side).is_empty():
						blocked = true
						break
					ray_count += 1
				if blocked:
					break
			if blocked:
				rejected_clear += 1
				continue
			var id: int = kept.size()
			kept.append(Vector3(px, floor_y, pz))
			if not cell_nodes.has(ck):
				cell_nodes[ck] = [id]
			else:
				(cell_nodes[ck] as Array).append(id)
	nodes = kept
	print("nodes kept=", nodes.size(), " rejected_floor=", rejected_floor, " rejected_head=", rejected_head, " rejected_clear=", rejected_clear, " rays=", ray_count, " t=", Time.get_ticks_msec() - t0)
	_build_edges()


func _node_in_cell(key: Vector2i, y: float, tol: float) -> int:
	if not cell_nodes.has(key):
		return -1
	var arr: Array = cell_nodes[key]
	var best := -1
	var best_d := tol
	for id in arr:
		var dy: float = absf(nodes[id].y - y)
		if dy <= best_d:
			best_d = dy
			best = id
	return best


func _wall_between(a: Vector3, b: Vector3) -> bool:
	var space: PhysicsDirectSpaceState3D = root.world_3d.direct_space_state
	var dir := b - a
	dir.y = 0.0
	var perp := Vector3(-dir.z, 0.0, dir.x)
	if perp.length() > 1e-6:
		perp = perp.normalized() * EDGE_CLEARANCE
	else:
		perp = Vector3.ZERO
	for off in [-perp, Vector3.ZERO, perp]:
		var from: Vector3 = a + off + Vector3(0, WALL_CHECK_H, 0)
		var to: Vector3 = b + off + Vector3(0, WALL_CHECK_H, 0)
		var q := PhysicsRayQueryParameters3D.create(from, to)
		var hit := space.intersect_ray(q)
		ray_count += 1
		if not hit.is_empty():
			return true
	return false


func _build_edges() -> void:
	var out: PackedInt32Array = PackedInt32Array()
	var parent: PackedInt32Array = PackedInt32Array()
	parent.resize(nodes.size())
	for i in range(nodes.size()):
		parent[i] = i
	var find_root := func(x: int) -> int:
		var r: int = x
		while parent[r] != r:
			r = parent[r]
		var c: int = x
		while parent[c] != r:
			var nxt: int = parent[c]
			parent[c] = r
			c = nxt
		return r
	# axis neighbors: +x, +z ; diagonals: (+1,+1), (+1,-1) only when both axis links exist
	for i in range(nodes.size()):
		var p: Vector3 = nodes[i]
		var cx: int = int(floor(p.x / CELL))
		var cz: int = int(floor(p.z / CELL))
		for d in [Vector2i(1, 0), Vector2i(0, 1)]:
			var nb := Vector2i(cx + d.x, cz + d.y)
			var j := _node_in_cell(nb, p.y, MAX_CLIMB)
			if j < 0:
				continue
			var pj: Vector3 = nodes[j]
			if absf(pj.y - p.y) > MAX_CLIMB:
				continue
			if _wall_between(p, pj):
				continue
			out.append(i)
			out.append(j)
	# diagonals need axis nodes; add after axis edges recorded: check directly using cell_nodes existence
	var axis_set := {}
	for k in range(0, out.size(), 2):
		var a: int = out[k]
		var b: int = out[k + 1]
		axis_set[a * 1000000 + b] = true
		axis_set[b * 1000000 + a] = true
	for i in range(nodes.size()):
		var p: Vector3 = nodes[i]
		var cx: int = int(floor(p.x / CELL))
		var cz: int = int(floor(p.z / CELL))
		for d in [Vector2i(1, 1), Vector2i(1, -1)]:
			var n1 := Vector2i(cx + d.x, cz)
			var n2 := Vector2i(cx, cz + d.y)
			var j1 := _node_in_cell(n1, p.y, MAX_CLIMB)
			var j2 := _node_in_cell(n2, p.y, MAX_CLIMB)
			if j1 < 0 or j2 < 0:
				continue
			var nb := Vector2i(cx + d.x, cz + d.y)
			var j := _node_in_cell(nb, p.y, DIAG_CLIMB)
			if j < 0:
				continue
			var pj: Vector3 = nodes[j]
			if axis_set.get(i * 1000000 + j1, false) == false or axis_set.get(i * 1000000 + j2, false) == false:
				continue
			if _wall_between(p, pj):
				continue
			out.append(i)
			out.append(j)
	# union-find for components
	for k in range(0, out.size(), 2):
		var ra: int = find_root.call(out[k])
		var rb: int = find_root.call(out[k + 1])
		if ra != rb:
			parent[rb] = ra
	var comps := {}
	for i in range(nodes.size()):
		var r: int = find_root.call(i)
		if not comps.has(r):
			comps[r] = []
		(comps[r] as Array).append(i)
	var infos: Array = []
	for r in comps:
		var arr: Array = comps[r]
		var c := Vector3.ZERO
		var ymin := 999.0
		var ymax := -999.0
		for id in arr:
			var p: Vector3 = nodes[id]
			c += p
			ymin = minf(ymin, p.y)
			ymax = maxf(ymax, p.y)
		c /= float(arr.size())
		infos.append({"r": r, "n": arr.size(), "c": c, "y": [ymin, ymax], "ids": arr})
	infos.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["n"] > b["n"])
	print("edges=", out.size() / 2, " components=", infos.size())
	for ci in range(mini(15, infos.size())):
		var info: Dictionary = infos[ci]
		print("  comp %d nodes=%d center=(%.1f, %.1f, %.1f) y=%.1f..%.1f" % [ci, info["n"], info["c"].x, info["c"].y, info["c"].z, info["y"][0], info["y"][1]])
	# save all (runtime uses largest + others for reference)
	var f := FileAccess.open(OUT_PATH, FileAccess.WRITE)
	if f == null:
		print("cannot write ", OUT_PATH)
		return
	f.store_var({"nodes": nodes, "edges": out})
	f.close()
	print("saved ", OUT_PATH, " nodes=", nodes.size(), " edges=", out.size() / 2, " total_ms=", Time.get_ticks_msec() - t0)
	quit()


func _pick(arr: Array, cx: float, cz: float) -> void:
	pass
