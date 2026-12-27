class_name DoorNode
extends Node3D
## Hinged door with shared co-op state. Collision layer 2 (world) + 4 (interactable).

const OPEN_DEG := 100.0

var door_id: String = ""
var kind: String = "normal"
var along_z: bool = true
var requires_flag: String = ""
var unlock_flag: String = ""
var width: float = 1.5
var height: float = 2.25
var is_open: bool = false
var locked: bool = false

var pivot: Node3D
var mesh_inst: MeshInstance3D
var body: StaticBody3D
var _target_angle: float = 0.0
var _half_len: float = 0.72


func _ready() -> void:
	add_to_group("doors")
	set_process(false)


func setup(cfg: Dictionary) -> void:
	door_id = str(cfg.get("id", "door"))
	kind = str(cfg.get("kind", "normal"))
	along_z = bool(cfg.get("along_z", true))
	requires_flag = str(cfg.get("requires", ""))
	unlock_flag = str(cfg.get("flag", ""))
	locked = kind == "locked"
	name = door_id
	position = cfg.get("center", Vector3.ZERO)
	_build()


func _build() -> void:
	var L := width - 0.07
	_half_len = L * 0.5
	var mat_frame := MaterialLibrary.metal_rust()
	var mat_door := MaterialLibrary.door_wood()
	if kind == "locked":
		mat_door = MaterialLibrary.door_metal()
	pivot = Node3D.new()
	pivot.name = "Pivot"
	add_child(pivot)

	body = StaticBody3D.new()
	body.name = "DoorBody"
	body.collision_layer = 6
	body.collision_mask = 0
	body.set_meta("door", self)
	body.set_script(load("res://scripts/world/door_body.gd"))
	pivot.add_child(body)

	mesh_inst = MeshInstance3D.new()
	var bm := BoxMesh.new()
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	if along_z:
		bm.size = Vector3(0.075, height - 0.04, L)
		shape.size = bm.size
		mesh_inst.position = Vector3(0, height * 0.5, _half_len)
		cs.position = mesh_inst.position
		pivot.position = Vector3(0, 0, -_half_len)
	else:
		bm.size = Vector3(L, height - 0.04, 0.075)
		shape.size = bm.size
		mesh_inst.position = Vector3(_half_len, height * 0.5, 0)
		cs.position = mesh_inst.position
		pivot.position = Vector3(-_half_len, 0, 0)
	mesh_inst.mesh = bm
	mesh_inst.material_override = mat_door
	mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	# door panel belongs to body so raycast hits it
	body.add_child(mesh_inst)
	cs.shape = shape
	body.add_child(cs)

	# handle
	var handle := MeshInstance3D.new()
	var hb := BoxMesh.new()
	hb.size = Vector3(0.05, 0.05, 0.16) if along_z else Vector3(0.16, 0.05, 0.05)
	handle.mesh = hb
	handle.material_override = MaterialLibrary.flat(Color(0.55, 0.5, 0.35), 0.35, 0.9)
	if along_z:
		handle.position = mesh_inst.position + Vector3(0.07, 0.02, L * 0.34)
	else:
		handle.position = mesh_inst.position + Vector3(L * 0.34, 0.02, 0.07)
	handle.name = "Handle"
	pivot.add_child(handle)

	# frame posts + lintel
	var p1 := MeshInstance3D.new()
	var p2 := MeshInstance3D.new()
	var pl := MeshInstance3D.new()
	var post := BoxMesh.new()
	post.size = Vector3(0.13, height, 0.13)
	for p in [p1, p2]:
		(p as MeshInstance3D).mesh = post
		(p as MeshInstance3D).material_override = mat_frame
		add_child(p as MeshInstance3D)
	var lintel := BoxMesh.new()
	if along_z:
		p1.position = Vector3(0, height * 0.5, -width * 0.5 + 0.065)
		p2.position = Vector3(0, height * 0.5, width * 0.5 - 0.065)
		lintel.size = Vector3(0.13, 0.13, width)
		pl.position = Vector3(0, height + 0.04, 0)
	else:
		p1.position = Vector3(-width * 0.5 + 0.065, height * 0.5, 0)
		p2.position = Vector3(width * 0.5 - 0.065, height * 0.5, 0)
		lintel.size = Vector3(width, 0.13, 0.13)
		pl.position = Vector3(0, height + 0.04, 0)
	pl.mesh = lintel
	pl.material_override = mat_frame
	add_child(pl)

	# small sign plate on locked door
	if kind == "locked":
		var sign_mi := MeshInstance3D.new()
		var sb := BoxMesh.new()
		sb.size = Vector3(0.34, 0.2, 0.03) if along_z else Vector3(0.03, 0.2, 0.34)
		sign_mi.mesh = sb
		sign_mi.material_override = MaterialLibrary.emissive(Color(0.85, 0.1, 0.08), 0.6)
		if along_z:
			sign_mi.position = Vector3(0.05, 1.75, 0)
		else:
			sign_mi.position = Vector3(0, 1.75, 0.05)
		sign_mi.name = "LockSign"
		add_child(sign_mi)


func get_prompt() -> String:
	if kind == "locked" and locked:
		if GameState.has_flag(requires_flag):
			return "Usar Chave da Manutenção"
		return "Trancada — requer Chave da Manutenção"
	return "Fechar porta" if is_open else "Abrir porta"


func interact(_player: Node) -> void:
	if kind == "locked" and locked:
		NetManager.request_action(str(get_path()), "unlock", null)
	else:
		NetManager.request_action(str(get_path()), "toggle", null)


func apply_action(action: String, _arg: Variant) -> void:
	if action == "toggle":
		if locked:
			AudioManager.play_3d("door_locked", global_position, -3)
			return
		_set_open(not is_open)
		AudioManager.play_3d("door_open" if is_open else "door_close", global_position, -4)
	elif action == "unlock":
		if not locked:
			_set_open(true)
			return
		if GameState.has_flag(requires_flag):
			locked = false
			_set_open(true)
			AudioManager.play_3d("key_jingle", global_position, -3)
			AudioManager.play_3d("door_open", global_position, -3)
			if unlock_flag != "" and (not NetManager.active or NetManager.is_host):
				GameState.set_flag(unlock_flag, true)
				NetManager.sync_meta()
			GameState.request_message("Porta de Manutenção destrancada.")
		else:
			AudioManager.play_3d("door_locked", global_position, -3)
			GameState.request_message("Trancada. Precisa da Chave da Manutenção.")


func _set_open(v: bool) -> void:
	is_open = v
	_target_angle = deg_to_rad(-OPEN_DEG if is_open else 0.0)
	set_process(true)


func _process(delta: float) -> void:
	if pivot != null:
		pivot.rotation.y = lerp_angle(pivot.rotation.y, _target_angle, clampf(delta * 7.0, 0.0, 1.0))
		if is_equal_approx(pivot.rotation.y, _target_angle):
			pivot.rotation.y = _target_angle
			set_process(false)
