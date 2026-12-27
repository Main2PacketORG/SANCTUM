class_name LockerNode
extends StaticBody3D
## Metal locker where the player can hide from the enemy.

const StaticMeshMerger := preload("res://scripts/world/static_mesh_merger.gd")

var locker_id: String = ""
var occupied_by: Node = null


func setup(pos: Vector3, yaw_deg: float, id: String) -> void:
	locker_id = id
	name = "Locker_" + id
	position = pos
	rotation_degrees = Vector3(0, yaw_deg, 0)
	collision_layer = 6
	collision_mask = 0
	_build()


func _build() -> void:
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.72, 2.0, 0.58)
	cs.shape = shape
	cs.position = Vector3(0, 1.0, 0)
	add_child(cs)
	var metal := MaterialLibrary.flat(Color(0.24, 0.3, 0.3), 0.45, 0.7)
	var dark := MaterialLibrary.flat(Color(0.07, 0.08, 0.09), 0.5, 0.5)
	var inner_mat := MaterialLibrary.flat(Color(0.045, 0.055, 0.065), 0.92, 0.15)

	# Exterior shell (body + louvered door) baked into one mesh.
	var shell := Node3D.new()
	shell.name = "Shell"
	add_child(shell)
	var body := MeshInstance3D.new()
	var bb := BoxMesh.new()
	bb.size = Vector3(0.72, 2.0, 0.58)
	body.mesh = bb
	body.material_override = metal
	body.position = Vector3(0, 1.0, 0)
	shell.add_child(body)

	# door with louvered viewing slits (front face +Z). Window: x -0.28..0.28, y 1.30..1.90
	var door := Node3D.new()
	door.name = "Door"
	shell.add_child(door)
	_add_box(door, Vector3(0.72, 1.30, 0.02), Vector3(0, 0.65, 0.305), metal)   # bottom panel
	_add_box(door, Vector3(0.72, 0.10, 0.02), Vector3(0, 1.95, 0.305), metal)   # top rail
	_add_box(door, Vector3(0.08, 0.60, 0.02), Vector3(-0.32, 1.60, 0.305), metal) # left stile
	_add_box(door, Vector3(0.08, 0.60, 0.02), Vector3(0.32, 1.60, 0.305), metal)  # right stile
	# horizontal slats: central gap 1.514..1.686 keeps the eye line (y=1.60) open to the room
	for sy in [1.37, 1.50, 1.70, 1.83]:
		_add_box(door, Vector3(0.56, 0.028, 0.036), Vector3(0, float(sy), 0.305), dark)
	var seam := _add_box(door, Vector3(0.02, 1.90, 0.012), Vector3(0.30, 1.0, 0.318), dark)
	seam.name = "Seam"
	var handle := _add_box(door, Vector3(0.035, 0.22, 0.04), Vector3(0.25, 1.05, 0.325), dark)
	handle.name = "Handle"
	StaticMeshMerger.merge_children_in_place(shell)

	# hollow interior shell so the hidden camera is enclosed (only the door vents show the room)
	var interior := Node3D.new()
	interior.name = "Interior"
	add_child(interior)
	_add_box(interior, Vector3(0.70, 1.98, 0.02), Vector3(0, 1.0, -0.28), inner_mat)   # back
	_add_box(interior, Vector3(0.02, 1.98, 0.56), Vector3(-0.35, 1.0, -0.005), inner_mat) # left
	_add_box(interior, Vector3(0.02, 1.98, 0.56), Vector3(0.35, 1.0, -0.005), inner_mat)  # right
	_add_box(interior, Vector3(0.70, 0.02, 0.56), Vector3(0, 1.99, -0.005), inner_mat)    # ceiling
	_add_box(interior, Vector3(0.70, 0.02, 0.56), Vector3(0, 0.01, -0.005), inner_mat)    # floor
	var inner_mi := StaticMeshMerger.merge_children_in_place(interior)
	if inner_mi != null:
		inner_mi.name = "InteriorMesh"
		inner_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		inner_mi.set_meta("locker_interior", true)


func _add_box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mi.mesh = box
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi


func get_prompt() -> String:
	if occupied_by != null:
		return ""
	return "Esconder-se no armário"


func interact(player: Node) -> void:
	if occupied_by != null:
		return
	if player != null and player.has_method("enter_locker"):
		player.enter_locker(self)


func hide_player_inside() -> void:
	occupied_by = null


func set_occupied(p: Node) -> void:
	occupied_by = p
