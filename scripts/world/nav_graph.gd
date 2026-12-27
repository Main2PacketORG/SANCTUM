class_name NavGraph
extends RefCounted
## Walkable navigation graph baked from the Sketchfab hospital geometry.
## Loads res://assets/models/maps/nav_nodes.bin (built by tools/build_nav_graph.gd)
## and restricts gameplay to the playable wing component.

const BIN_PATH := "res://assets/models/maps/nav_nodes.bin"
const PLAY_ANCHOR := Vector3(-63.0, -0.10, 5.0)

static var _loaded: bool = false
static var _all_nodes: PackedVector3Array
static var _ids: PackedInt32Array            # global node ids in play component
static var _pos: PackedVector3Array           # local index -> position
static var _adj: Array = []                   # local index -> PackedInt32Array
static var _cell_size: float = 2.0
static var _grid: Dictionary = {}             # Vector2i -> PackedInt32Array local ids


static func _ensure() -> void:
	if _loaded:
		return
	_loaded = true
	var f := FileAccess.open(BIN_PATH, FileAccess.READ)
	if f == null:
		push_error("NavGraph: missing " + BIN_PATH)
		return
	var data: Dictionary = f.get_var()
	f.close()
	_all_nodes = data["nodes"] as PackedVector3Array
	var edges: PackedInt32Array = data["edges"] as PackedInt32Array
	var n := _all_nodes.size()
	var parent := PackedInt32Array()
	parent.resize(n)
	for i in range(n):
		parent[i] = i
	for k in range(0, edges.size(), 2):
		var ra := _root(parent, edges[k])
		var rb := _root(parent, edges[k + 1])
		if ra != rb:
			parent[rb] = ra
	# anchor -> component root
	var anchor_id := -1
	var best := 1e9
	for i in range(n):
		var d: float = _all_nodes[i].distance_squared_to(PLAY_ANCHOR)
		if d < best:
			best = d
			anchor_id = i
	var root_id := _root(parent, anchor_id)
	var remap := {}
	_ids = PackedInt32Array()
	_pos = PackedVector3Array()
	for i in range(n):
		if _root(parent, i) == root_id:
			remap[i] = _ids.size()
			_ids.append(i)
			_pos.append(_all_nodes[i])
	var count := _pos.size()
	_adj.resize(count)
	for i in range(count):
		_adj[i] = PackedInt32Array()
	for k in range(0, edges.size(), 2):
		var a: int = edges[k]
		var b: int = edges[k + 1]
		if not remap.has(a) or not remap.has(b):
			continue
		var la: int = remap[a]
		var lb: int = remap[b]
		var adj_a: PackedInt32Array = _adj[la]
		adj_a.append(lb)
		_adj[la] = adj_a
		var adj_b: PackedInt32Array = _adj[lb]
		adj_b.append(la)
		_adj[lb] = adj_b
	# spatial grid for nearest queries
	for i in range(count):
		var p := _pos[i]
		var key := Vector2i(int(floor(p.x / _cell_size)), int(floor(p.z / _cell_size)))
		if not _grid.has(key):
			_grid[key] = [i]
		else:
			(_grid[key] as Array).append(i)
	# dedupe adjacency (diagonal + axis passes can both add an edge)
	for i in range(count):
		var arr: PackedInt32Array = _adj[i]
		var seen := {}
		var out := PackedInt32Array()
		for j in arr:
			if not seen.has(j):
				seen[j] = true
				out.append(j)
		_adj[i] = out
	print("[NavGraph] play comp nodes=", count)


static func _root(parent: PackedInt32Array, x: int) -> int:
	var r: int = x
	while parent[r] != r:
		r = parent[r]
	var c: int = x
	while parent[c] != r:
		var nxt: int = parent[c]
		parent[c] = r
		c = nxt
	return r


static func node_count() -> int:
	_ensure()
	return _pos.size()


static func _local_nearest(pos: Vector3, y_tol: float = 2.5) -> int:
	_ensure()
	var cx := int(floor(pos.x / _cell_size))
	var cz := int(floor(pos.z / _cell_size))
	var best := -1
	var best_d := 1e18
	var best_y := y_tol * y_tol
	var max_ring := 60
	for ring in range(0, max_ring + 1):
		var found_in_ring := false
		for dx in range(-ring, ring + 1):
			for dz in range(-ring, ring + 1):
				if absi(dx) != ring and absi(dz) != ring:
					continue
				var key := Vector2i(cx + dx, cz + dz)
				if not _grid.has(key):
					continue
				found_in_ring = true
				var arr: Array = _grid[key]
				for id in arr:
					var p: Vector3 = _pos[id]
					var dy := p.y - pos.y
					if absf(dy) > 1.2 and dy * dy > best_y:
						continue
					var d := (p.x - pos.x) * (p.x - pos.x) + (p.z - pos.z) * (p.z - pos.z) + dy * dy * 6.0
					if d < best_d:
						best_d = d
						best = id
		if best >= 0 and (ring >= 1 or found_in_ring):
			break
	if best < 0:
		# global fallback
		return global_nearest(pos)
	return _ids[best]


static func global_nearest(pos: Vector3) -> int:
	_ensure()
	var best := -1
	var best_d := 1e18
	for i in range(_pos.size()):
		var d := _pos[i].distance_squared_to(pos)
		if d < best_d:
			best_d = d
			best = i
	return _ids[best] if best >= 0 else -1


## Snap an arbitrary world position to the nearest walkable node of the play wing.
static func snap(pos: Vector3) -> Vector3:
	_ensure()
	if _pos.is_empty():
		return pos
	var id := _local_nearest(pos)
	if id < 0:
		return pos
	var idx := _ids.find(id)
	if idx < 0:
		return _pos[0]
	return _pos[idx]


static func random_near(center: Vector3, min_r: float, max_r: float, rng: RandomNumberGenerator) -> Vector3:
	_ensure()
	if _pos.is_empty():
		return center
	for attempt in 60:
		var ang := rng.randf_range(0.0, TAU)
		var rad := rng.randf_range(min_r, max_r)
		var cand := center + Vector3(cos(ang) * rad, 0.0, sin(ang) * rad)
		var key := Vector2i(int(floor(cand.x / _cell_size)), int(floor(cand.z / _cell_size)))
		if not _grid.has(key):
			continue
		var arr: Array = _grid[key]
		var best := -1
		var best_d := 9.0
		for id in arr:
			var p: Vector3 = _pos[id]
			var d := Vector2(p.x - cand.x, p.z - cand.z).length()
			if d < best_d and absf(p.y - center.y) < 1.6:
				best_d = d
				best = id
		if best >= 0:
			return _pos[best]
	return snap(center)


static func _astar(start_key: int, goal_key: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	var goal_local := _ids.find(goal_key)
	var start_local := _ids.find(start_key)
	if goal_local < 0 or start_local < 0:
		return out
	var start := start_local
	var goal := goal_local
	var count := _pos.size()
	var g := PackedFloat32Array()
	g.resize(count)
	g.fill(1e9)
	var came := PackedInt32Array()
	came.resize(count)
	came.fill(-1)
	var closed := PackedByteArray()
	closed.resize(count)
	closed.fill(0)
	var gscore := _pos[goal]
	g[start] = 0.0
	# binary heap of [f, local_id]
	var heap: Array = [[_pos[start].distance_to(gscore), start]]
	var ok := false
	while not heap.is_empty():
		var top: Array = heap.pop_front()
		var cur: int = top[1]
		if closed[cur] == 1:
			continue
		closed[cur] = 1
		if cur == goal:
			ok = true
			break
		var pc: Vector3 = _pos[cur]
		var arr: PackedInt32Array = _adj[cur]
		for nb in arr:
			if closed[nb] == 1:
				continue
			var pn: Vector3 = _pos[nb]
			var step := pc.distance_to(pn)
			var tentative := g[cur] + step
			if tentative < g[nb]:
				g[nb] = tentative
				came[nb] = cur
				var f := tentative + pn.distance_to(gscore)
				_heap_push(heap, [f, nb])
	if not ok:
		return out
	var chain: Array[int] = []
	var c := goal
	var guard := 0
	while c != -1 and guard < 20000:
		guard += 1
		chain.append(c)
		if c == start:
			break
		c = came[c]
	chain.reverse()
	for local_id in chain:
		out.append(_ids[local_id])
	return out


static func _heap_push(heap: Array, item: Array) -> void:
	heap.append(item)
	var i := heap.size() - 1
	while i > 0:
		var p := (i - 1) / 2
		if float(heap[p][0]) <= float(heap[i][0]):
			break
		var tmp: Array = heap[p]
		heap[p] = heap[i]
		heap[i] = tmp
		i = p


static func find_path(from: Vector3, to: Vector3) -> PackedVector3Array:
	_ensure()
	var out := PackedVector3Array()
	if _pos.is_empty():
		return out
	var s := _local_nearest(from)
	var t := _local_nearest(to)
	if s < 0 or t < 0:
		return out
	if s == t:
		out.append(snap(from))
		out.append(snap(to))
		return out
	var ids := _astar(s, t)
	if ids.is_empty():
		return out
	for id in ids:
		var local := _ids.find(id)
		if local >= 0:
			out.append(_pos[local])
	return out
