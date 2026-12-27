class_name LockPanel
extends StaticBody3D
## Wall-mounted power panel in the west hall. Unlocked with the Chave da Manutenção.

const StaticMeshMerger := preload("res://scripts/world/static_mesh_merger.gd")

var unlocked: bool = false
var _led: MeshInstance3D
var _cfg_pos := Vector3.ZERO
var _cfg_yaw := 0.0
var _has_cfg := false


func configure(pos: Vector3, yaw_deg: float) -> void:
	_cfg_pos = pos
	_cfg_yaw = yaw_deg
	_has_cfg = true


func _ready() -> void:
	name = "LockPanel"
	position = _cfg_pos if _has_cfg else HospitalData.LOCK_PANEL_POS
	rotation_degrees = Vector3(0.0, _cfg_yaw if _has_cfg else HospitalData.LOCK_PANEL_YAW, 0.0)
	collision_layer = 6
	collision_mask = 0
	_build()
	unlocked = GameState.has_flag("manutencao_open")
	_refresh_led()


func _build() -> void:
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.62, 0.86, 0.18)
	cs.shape = shape
	cs.position = Vector3(0, 1.25, 0.03)
	add_child(cs)
	var metal := MaterialLibrary.flat(Color(0.34, 0.37, 0.38), 0.5, 0.6)
	var dark := MaterialLibrary.flat(Color(0.09, 0.1, 0.11), 0.5, 0.4)
	var panel_model := PropLib.add_model(self, "sketchfab/electrical_panel", Vector3(0.0, 0.86, 0.06), 90.0, 0.84)
	if panel_model == null:
		var body := MeshInstance3D.new()
		var bb := BoxMesh.new()
		bb.size = Vector3(0.58, 0.82, 0.14)
		body.mesh = bb
		body.material_override = metal
		body.position = Vector3(0, 1.25, 0)
		add_child(body)
	# warning stripes plate
	var plate := MeshInstance3D.new()
	var pb := BoxMesh.new()
	pb.size = Vector3(0.3, 0.12, 0.02)
	plate.mesh = pb
	plate.material_override = MaterialLibrary.flat(Color(0.86, 0.7, 0.12), 0.6, 0.4)
	plate.position = Vector3(0, 1.52, 0.36)
	add_child(plate)
	# keyhole
	var hole := MeshInstance3D.new()
	var hb := BoxMesh.new()
	hb.size = Vector3(0.08, 0.08, 0.04)
	hole.mesh = hb
	hole.material_override = dark
	hole.position = Vector3(0, 1.26, 0.36)
	add_child(hole)
	# LED
	_led = MeshInstance3D.new()
	var lb := BoxMesh.new()
	lb.size = Vector3(0.09, 0.04, 0.03)
	_led.mesh = lb
	_led.position = Vector3(0, 1.12, 0.36)
	add_child(_led)
	# Static panel shell/plate/keyhole into one mesh; LED stays separate (material changes).
	StaticMeshMerger.merge_children_in_place(self, [_led])


func _refresh_led() -> void:
	if _led == null:
		return
	if unlocked:
		_led.material_override = MaterialLibrary.emissive(Color(0.2, 0.95, 0.35), 2.2)
	else:
		_led.material_override = MaterialLibrary.emissive(Color(0.95, 0.12, 0.08), 1.8)


func get_prompt() -> String:
	if unlocked:
		return ""
	if GameState.has_flag("key_manutencao"):
		return "Destravar painel de energia"
	return "Painel trancado — requer Chave da Manutenção"


func interact(_player: Node) -> void:
	if unlocked:
		return
	NetManager.request_action(str(get_path()), "unlock_panel", null)


func apply_action(action: String, _arg: Variant) -> void:
	if action != "unlock_panel" or unlocked:
		return
	if not GameState.has_flag("key_manutencao"):
		AudioManager.play_3d("door_locked", global_position, -2)
		GameState.request_message("O painel está trancado. Precisa da Chave da Manutenção.")
		return
	unlocked = true
	_refresh_led()
	AudioManager.play_3d("breaker", global_position, 0.0)
	AudioManager.play_3d("key_jingle", global_position, -4)
	GameState.request_message("Painel destravado! Ligue o gerador com o fusível.")
	if (not NetManager.active) or NetManager.is_host:
		GameState.set_flag("manutencao_open", true)
		NetManager.sync_meta()
