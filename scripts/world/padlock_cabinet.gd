class_name PadlockCabinet
extends StaticBody3D
## Supply cabinet in the east corridor secured by a padlock. Opening grants key + fuse.

const StaticMeshMerger := preload("res://scripts/world/static_mesh_merger.gd")

var opened: bool = false
var _open_t: float = 0.0
var _door_l: Node3D
var _door_r: Node3D
var _padlock: Node3D
var _cfg_pos := Vector3.ZERO
var _cfg_yaw := 0.0
var _has_cfg := false


func configure(pos: Vector3, yaw_deg: float) -> void:
	_cfg_pos = pos
	_cfg_yaw = yaw_deg
	_has_cfg = true


func _ready() -> void:
	name = "PadlockCabinet"
	position = _cfg_pos if _has_cfg else HospitalData.CABINET_POS
	rotation_degrees = Vector3(0.0, _cfg_yaw if _has_cfg else HospitalData.CABINET_YAW, 0.0)
	collision_layer = 6
	collision_mask = 0
	_build()
	if GameState.has_flag("padlock_open"):
		opened = true
		_open_t = 1.0
		_apply_visual()
	set_process(false)


func _build() -> void:
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.0, 1.95, 0.55)
	cs.shape = shape
	cs.position = Vector3(0, 0.98, 0)
	add_child(cs)
	var metal := MaterialLibrary.flat(Color(0.38, 0.42, 0.43), 0.5, 0.65)
	var dark := MaterialLibrary.flat(Color(0.1, 0.11, 0.12), 0.5, 0.4)
	var white := MaterialLibrary.flat(Color(0.78, 0.8, 0.77), 0.55, 0.3)
	# cabinet body
	var body := MeshInstance3D.new()
	var bb := BoxMesh.new()
	bb.size = Vector3(0.96, 1.9, 0.42)
	body.mesh = bb
	body.material_override = white
	body.position = Vector3(0, 0.96, -0.04)
	add_child(body)
	# inner shelves (visible when open)
	for i in 3:
		var sh := MeshInstance3D.new()
		var sb := BoxMesh.new()
		sb.size = Vector3(0.88, 0.03, 0.36)
		sh.mesh = sb
		sh.material_override = metal
		sh.position = Vector3(0, 0.45 + i * 0.55, -0.03)
		add_child(sh)
	# green cross sign
	var cross_h := MeshInstance3D.new()
	var ch := BoxMesh.new()
	ch.size = Vector3(0.26, 0.09, 0.02)
	cross_h.mesh = ch
	cross_h.material_override = MaterialLibrary.emissive(Color(0.15, 0.8, 0.35), 1.2)
	cross_h.position = Vector3(0, 1.98, 0.19)
	add_child(cross_h)
	var cross_v := MeshInstance3D.new()
	var cv := BoxMesh.new()
	cv.size = Vector3(0.09, 0.26, 0.02)
	cross_v.mesh = cv
	cross_v.material_override = cross_h.material_override
	cross_v.position = Vector3(0, 1.98, 0.19)
	add_child(cross_v)
	# doors hinged on left/right edges
	_door_l = Node3D.new()
	_door_l.position = Vector3(-0.47, 0.96, 0.19)
	add_child(_door_l)
	_door_r = Node3D.new()
	_door_r.position = Vector3(0.47, 0.96, 0.19)
	add_child(_door_r)
	_door_l.position.y = 0.96
	_door_r.position.y = 0.96
	for side in [-1, 1]:
		var pivot: Node3D = _door_l if side < 0 else _door_r
		var dm := MeshInstance3D.new()
		var db := BoxMesh.new()
		db.size = Vector3(0.465, 1.86, 0.045)
		dm.mesh = db
		dm.material_override = material_glass()
		dm.position = Vector3(-side * 0.235, 0, 0)
		pivot.add_child(dm)
		var handle := MeshInstance3D.new()
		var hb := BoxMesh.new()
		hb.size = Vector3(0.035, 0.22, 0.05)
		handle.mesh = hb
		handle.material_override = dark
		handle.position = Vector3(-side * 0.4, 0.0, 0.04)
		pivot.add_child(handle)
	# padlock + chain
	_padlock = Node3D.new()
	_padlock.position = Vector3(0, 0.98, 0.25)
	add_child(_padlock)
	var lock_body := MeshInstance3D.new()
	var lb := BoxMesh.new()
	lb.size = Vector3(0.14, 0.15, 0.06)
	lock_body.mesh = lb
	lock_body.material_override = MaterialLibrary.flat(Color(0.85, 0.65, 0.2), 0.3, 0.85)
	_padlock.add_child(lock_body)
	var shackle := MeshInstance3D.new()
	var sb2 := BoxMesh.new()
	sb2.size = Vector3(0.1, 0.14, 0.035)
	shackle.mesh = sb2
	shackle.material_override = metal
	shackle.position = Vector3(0, 0.125, 0)
	_padlock.add_child(shackle)
	# Static cabinet shell / shelves / signs into one mesh; doors + padlock
	# stay separate because they animate.
	StaticMeshMerger.merge_children_in_place(self, [_door_l, _door_r, _padlock])
	StaticMeshMerger.merge_children_in_place(_door_l)
	StaticMeshMerger.merge_children_in_place(_door_r)
	StaticMeshMerger.merge_children_in_place(_padlock)


func material_glass() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.55, 0.68, 0.7, 0.55)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 0.15
	m.metallic = 0.2
	return m


func get_prompt() -> String:
	if opened:
		return ""
	if GameState.has_flag("key_cadeado"):
		return "Abrir cadeado com a Chave do Cadeado"
	return "Armário trancado com cadeado — procure a chave na Sala de Descanso"


func interact(_player: Node) -> void:
	if opened:
		return
	NetManager.request_action(str(get_path()), "open_padlock", null)


func apply_action(action: String, _arg: Variant) -> void:
	if action != "open_padlock" or opened:
		return
	if not GameState.has_flag("key_cadeado"):
		AudioManager.play_3d("door_locked", global_position, -2)
		GameState.request_message("O cadeado não abre sem a Chave do Cadeado.")
		return
	opened = true
	set_process(true)
	AudioManager.play_3d("padlock_open", global_position, -1)
	AudioManager.play_3d("locker_open", global_position, -6)
	AudioManager.play_3d("key_jingle", global_position, -5)
	GameState.request_message("Cadeado aberto! Você pegou a Chave da Manutenção e um Fusível.")
	if (not NetManager.active or NetManager.is_host):
		GameState.set_flag("padlock_open", true)
		GameState.set_flag("key_manutencao", true)
		GameState.set_flag("fusivel", true)
		NetManager.sync_meta()


func _process(delta: float) -> void:
	if opened and _open_t < 1.0:
		_open_t = minf(1.0, _open_t + delta * 2.2)
		_apply_visual()
		if _open_t >= 1.0:
			set_process(false)


func _apply_visual() -> void:
	var a := ease(_open_t, 0.5) * deg_to_rad(105.0)
	if _door_l != null:
		_door_l.rotation.y = -a
	if _door_r != null:
		_door_r.rotation.y = a
	if _padlock != null:
		_padlock.visible = _open_t < 0.05
