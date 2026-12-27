class_name GeneratorNode
extends StaticBody3D
## Generator in the west hall. Install fuse -> start -> power_on.

var _lamp: MeshInstance3D
var _cfg_pos := Vector3.ZERO
var _cfg_yaw := 0.0
var _has_cfg := false


func configure(pos: Vector3, yaw_deg: float) -> void:
	_cfg_pos = pos
	_cfg_yaw = yaw_deg
	_has_cfg = true


func _ready() -> void:
	name = "Generator"
	position = _cfg_pos if _has_cfg else HospitalData.GENERATOR_POS
	rotation_degrees = Vector3(0.0, _cfg_yaw if _has_cfg else HospitalData.GENERATOR_YAW, 0.0)
	collision_layer = 6
	collision_mask = 0
	_build()
	GameState.power_changed.connect(_on_power)
	_refresh_lamp()


func _build() -> void:
	PropLib.add_model(self, "sketchfab/generator", Vector3.ZERO, 180.0, 1.55, 0.0, false)
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.55, 1.5, 1.0)
	cs.shape = shape
	cs.position = Vector3(0, 0.75, 0)
	add_child(cs)
	# status lamp mounted on top of generator
	_lamp = MeshInstance3D.new()
	var lm := BoxMesh.new()
	lm.size = Vector3(0.16, 0.1, 0.1)
	_lamp.mesh = lm
	_lamp.position = Vector3(0, 1.62, 0.0)
	_lamp.material_override = MaterialLibrary.emissive(Color(0.9, 0.1, 0.08), 1.8)
	add_child(_lamp)


func _on_power(_on: bool) -> void:
	_refresh_lamp()


func _refresh_lamp() -> void:
	if _lamp == null:
		return
	if GameState.has_flag("power_on"):
		_lamp.material_override = MaterialLibrary.emissive(Color(0.2, 0.95, 0.35), 2.2)
	elif GameState.has_flag("generator_fuelled"):
		_lamp.material_override = MaterialLibrary.emissive(Color(0.95, 0.7, 0.15), 1.8)
	else:
		_lamp.material_override = MaterialLibrary.emissive(Color(0.9, 0.1, 0.08), 1.4)


func get_prompt() -> String:
	if GameState.has_flag("power_on"):
		return ""
	if GameState.has_flag("generator_fuelled"):
		return "Ligar o gerador"
	if GameState.has_flag("fusivel"):
		return "Instalar Fusível no gerador"
	return "Gerador sem fusível"


func interact(_player: Node) -> void:
	if GameState.has_flag("power_on"):
		return
	NetManager.request_action(str(get_path()), "use_generator", null)


func apply_action(action: String, _arg: Variant) -> void:
	if action != "use_generator" or GameState.has_flag("power_on"):
		return
	var is_authority: bool = (not NetManager.active) or NetManager.is_host
	if not GameState.has_flag("generator_fuelled"):
		if not GameState.has_flag("fusivel"):
			AudioManager.play_3d("door_locked", global_position, -2)
			GameState.request_message("Falta um fusível. Procure no armário do Corredor Leste.")
			return
		AudioManager.play_3d("breaker", global_position, 0.0)
		GameState.request_message("Fusível instalado! Pressione E novamente para ligar o gerador.")
		if is_authority:
			GameState.set_flag("generator_fuelled", true)
			NetManager.sync_meta()
		_refresh_lamp()
		return
	# start generator
	AudioManager.play_3d("generator_start", global_position, 2.0)
	AudioManager.play_3d("power_on", global_position, 0.0)
	GameState.request_message("Energia restaurada! As luzes do Nível 0 acenderam.")
	if is_authority:
		GameState.set_flag("power_on", true)
		NetManager.sync_meta()
	_refresh_lamp()
