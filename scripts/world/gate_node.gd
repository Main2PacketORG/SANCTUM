class_name GateNode
extends Node3D
## Double sliding steel gate at the east corridor exit. Opens with the Chave do Portão.

const StaticMeshMerger := preload("res://scripts/world/static_mesh_merger.gd")

var is_open: bool = false
var _open_t: float = 0.0
var _left: StaticBody3D
var _right: StaticBody3D
var _left_mesh: Node3D
var _right_mesh: Node3D
var width: float = 3.0
var height: float = 2.55
var _sign: MeshInstance3D
var _cfg_pos := Vector3.ZERO
var _cfg_yaw := 0.0
var _has_cfg := false


func configure(pos: Vector3, yaw_deg: float) -> void:
	_cfg_pos = pos
	_cfg_yaw = yaw_deg
	_has_cfg = true


func _ready() -> void:
	name = "Gate"
	position = _cfg_pos if _has_cfg else HospitalData.GATE_POS
	rotation_degrees = Vector3(0.0, _cfg_yaw, 0.0)
	_build()
	if GameState.has_flag("gate_open"):
		is_open = true
		_open_t = 1.0
		_apply_visual()
	set_process(false)


func _build() -> void:
	var mat := MaterialLibrary.metal_rust()
	var mat_bars := MaterialLibrary.flat(Color(0.16, 0.17, 0.18), 0.45, 0.85)
	var half := width * 0.5
	for side in [-1, 1]:
		var body := StaticBody3D.new()
		body.collision_layer = 6
		body.collision_mask = 0
		body.set_meta("gate", self)
		body.set_script(load("res://scripts/world/gate_body.gd"))
		add_child(body)
		var holder := Node3D.new()
		holder.position = Vector3(0, 0, side * half * 0.5)
		body.add_child(holder)
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.1, height, half - 0.02)
		mi.mesh = bm
		mi.position = Vector3(0, height * 0.5, 0)
		mi.material_override = mat
		holder.add_child(mi)
		# horizontal bars
		for i in 4:
			var bar := MeshInstance3D.new()
			var bb := BoxMesh.new()
			bb.size = Vector3(0.16, 0.09, half - 0.04)
			bar.mesh = bb
			bar.material_override = mat_bars
			bar.position = Vector3(0, 0.35 + i * 0.62, 0)
			holder.add_child(bar)
		# vertical bars
		for i in 3:
			var vb := MeshInstance3D.new()
			var vbm := BoxMesh.new()
			vbm.size = Vector3(0.13, height - 0.1, 0.08)
			vb.mesh = vbm
			vb.material_override = mat_bars
			vb.position = Vector3(0, height * 0.5, (i - 1) * (half * 0.28))
			holder.add_child(vb)
		var cs := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(0.28, height, half)
		cs.shape = shape
		cs.position = Vector3(0, height * 0.5, 0)
		body.add_child(cs)
		if side < 0:
			_left = body
			_left_mesh = holder
		else:
			_right = body
			_right_mesh = holder
		StaticMeshMerger.merge_children_in_place(holder)
	# frame: two heavy pillars + lintel + warning sign baked into one mesh
	var frame := Node3D.new()
	frame.name = "Frame"
	add_child(frame)
	var post := BoxMesh.new()
	post.size = Vector3(0.35, height + 0.2, 0.35)
	for zs in [-half - 0.12, half + 0.12]:
		var p := MeshInstance3D.new()
		p.mesh = post
		p.material_override = mat_bars
		p.position = Vector3(0, (height + 0.2) * 0.5, zs)
		frame.add_child(p)
	var top := MeshInstance3D.new()
	var tb := BoxMesh.new()
	tb.size = Vector3(0.35, 0.35, width + 0.6)
	top.mesh = tb
	top.material_override = mat_bars
	top.position = Vector3(0, height + 0.1, 0)
	frame.add_child(top)
	# red warning sign
	_sign = MeshInstance3D.new()
	var sb := BoxMesh.new()
	sb.size = Vector3(0.06, 0.3, 0.9)
	_sign.mesh = sb
	_sign.material_override = MaterialLibrary.emissive(Color(0.9, 0.12, 0.08), 1.2)
	_sign.position = Vector3(-0.2, 1.85, 0)
	frame.add_child(_sign)
	StaticMeshMerger.merge_children_in_place(frame)


func get_prompt() -> String:
	if is_open:
		return ""
	if GameState.has_flag("key_portao"):
		return "Abrir Portão Leste"
	return "Portão trancado — requer Chave do Portão"


func interact(_player: Node) -> void:
	if is_open:
		return
	NetManager.request_action(str(get_path()), "unlock_gate", null)


func apply_action(action: String, _arg: Variant) -> void:
	if action != "unlock_gate" or is_open:
		return
	if not GameState.has_flag("key_portao"):
		AudioManager.play_3d("door_locked", global_position, 0.0)
		GameState.request_message("O portão está trancado. A Chave do Portão fica no Galpão Oeste.")
		return
	is_open = true
	set_process(true)
	AudioManager.play_3d("padlock_open", global_position, 0.0)
	AudioManager.play_3d("door_open", global_position, 0.0)
	GameState.request_message("O portão se abriu. Atravesse para escapar!")
	if (not NetManager.active or NetManager.is_host) and not GameState.has_flag("gate_open"):
		GameState.set_flag("gate_open", true)
		NetManager.sync_meta()


func _process(delta: float) -> void:
	if is_open and _open_t < 1.0:
		_open_t = minf(1.0, _open_t + delta * 0.55)
		_apply_visual()
		if _open_t >= 1.0:
			set_process(false)


func _apply_visual() -> void:
	var half := width * 0.5
	var slide := (half - 0.06) * ease(_open_t, 0.4)
	if _left_mesh != null:
		_left_mesh.position.z = -half * 0.5 - slide
	if _right_mesh != null:
		_right_mesh.position.z = half * 0.5 + slide
	if _left != null and _open_t > 0.25:
		_left.collision_layer = 0
	if _right != null and _open_t > 0.25:
		_right.collision_layer = 0
