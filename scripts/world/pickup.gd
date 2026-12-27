class_name PickupNode
extends StaticBody3D
## Shared or local pickup. Shared pickups go through NetManager for co-op sync.

const StaticMeshMerger := preload("res://scripts/world/static_mesh_merger.gd")

var item_kind: String = "flashlight"  # flashlight | key_cadeado | key_portao | battery | note
var item_label: String = "Item"
var local_only: bool = false
var picked: bool = false
var extra: Dictionary = {}
var visual: Node3D
var _t: float = 0.0
var _base_y: float = 0.0


func setup(kind: String, label: String, pos: Vector3) -> void:
	item_kind = kind
	item_label = label
	position = pos
	_base_y = pos.y
	name = "Pickup_" + kind + "_" + str(int(pos.x)) + "_" + str(int(pos.z))
	collision_layer = 4
	collision_mask = 0
	if kind == "battery" or kind == "note":
		local_only = true
	_build()


func _build() -> void:
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.42, 0.42, 0.42)
	cs.shape = box
	cs.position = Vector3(0, 0.16, 0)
	add_child(cs)
	visual = Node3D.new()
	add_child(visual)
	match item_kind:
		"flashlight":
			_build_flashlight()
		"key_cadeado", "key_portao":
			_build_key(Color(0.95, 0.75, 0.22) if item_kind == "key_cadeado" else Color(0.9, 0.55, 0.18))
		"battery":
			_build_battery()
		"note":
			_build_note()
	if StaticMeshMerger.count_mergable_meshes(visual) > 1:
		StaticMeshMerger.merge_children_in_place(visual)


func _build_flashlight() -> void:
	var dark := MaterialLibrary.flat(Color(0.09, 0.09, 0.1), 0.35, 0.6)
	var body := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.035
	cyl.bottom_radius = 0.035
	cyl.height = 0.24
	cyl.radial_segments = 14
	body.mesh = cyl
	body.material_override = dark
	body.rotation_degrees = Vector3(0, 0, 90)
	body.position = Vector3(0, 0.06, 0)
	visual.add_child(body)
	var head := MeshInstance3D.new()
	var hc := CylinderMesh.new()
	hc.top_radius = 0.06
	hc.bottom_radius = 0.04
	hc.height = 0.08
	hc.radial_segments = 14
	head.mesh = hc
	head.material_override = dark
	head.rotation_degrees = Vector3(0, 0, 90)
	head.position = Vector3(0.15, 0.06, 0)
	visual.add_child(head)
	var lens := MeshInstance3D.new()
	var lm := CylinderMesh.new()
	lm.top_radius = 0.055
	lm.bottom_radius = 0.055
	lm.height = 0.012
	lens.mesh = lm
	lens.material_override = MaterialLibrary.emissive(Color(1.0, 0.95, 0.75), 2.5)
	lens.rotation_degrees = Vector3(0, 0, 90)
	lens.position = Vector3(0.192, 0.06, 0)
	visual.add_child(lens)


func _build_key(col: Color) -> void:
	var key_model := PropLib.add_model(visual, "sketchfab/padlock_key", Vector3.ZERO, 0.0, 0.18)
	if key_model != null:
		# soft emissive halo so the key reads in the dark halls
		var halo := OmniLight3D.new()
		halo.light_color = col
		halo.light_energy = 0.5
		halo.omni_range = 1.4
		halo.position = Vector3(0.0, 0.08, 0.0)
		visual.add_child(halo)
		return
	var gold := MaterialLibrary.flat(col, 0.25, 0.9)
	gold.emission_enabled = true
	gold.emission = col
	gold.emission_energy_multiplier = 1.4
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.045
	tm.outer_radius = 0.075
	tm.rings = 16
	tm.ring_segments = 10
	ring.mesh = tm
	ring.material_override = gold
	ring.rotation_degrees = Vector3(90, 0, 0)
	ring.position = Vector3(-0.08, 0, 0)
	visual.add_child(ring)
	var shaft := MeshInstance3D.new()
	var sb := BoxMesh.new()
	sb.size = Vector3(0.18, 0.028, 0.028)
	shaft.mesh = sb
	shaft.material_override = gold
	shaft.position = Vector3(0.05, 0, 0)
	visual.add_child(shaft)
	var bit := MeshInstance3D.new()
	var bb := BoxMesh.new()
	bb.size = Vector3(0.035, 0.07, 0.028)
	bit.mesh = bb
	bit.material_override = gold
	bit.position = Vector3(0.1, -0.03, 0)
	visual.add_child(bit)


func _build_battery() -> void:
	# AA cell: dark steel body, copper band, silver cap and terminal nub.
	var body_mat := MaterialLibrary.flat(Color(0.075, 0.08, 0.09), 0.32, 0.78)
	var band_mat := MaterialLibrary.flat(Color(0.62, 0.34, 0.06), 0.48, 0.45)
	band_mat.emission_enabled = true
	band_mat.emission = Color(0.55, 0.3, 0.04)
	band_mat.emission_energy_multiplier = 0.4
	var cap_mat := MaterialLibrary.flat(Color(0.6, 0.62, 0.66), 0.28, 0.92)
	var parts := [
		[0.026, 0.105, 0.0525, body_mat],
		[0.0268, 0.052, 0.055, band_mat],
		[0.026, 0.012, 0.111, cap_mat],
		[0.009, 0.011, 0.1225, cap_mat],
	]
	for part in parts:
		var m := MeshInstance3D.new()
		var c := CylinderMesh.new()
		c.top_radius = float(part[0])
		c.bottom_radius = float(part[0])
		c.height = float(part[1])
		c.radial_segments = 18
		c.rings = 1
		m.mesh = c
		m.material_override = part[3]
		m.position = Vector3(0, float(part[2]), 0)
		visual.add_child(m)


func _build_note() -> void:
	var pad_model := PropLib.add_model(visual, "props/office_notepads", Vector3.ZERO, 22.0, 0.055)
	if pad_model != null:
		return
	var paper := MeshInstance3D.new()
	var pb := BoxMesh.new()
	pb.size = Vector3(0.3, 0.008, 0.22)
	paper.mesh = pb
	var pm := MaterialLibrary.flat(Color(0.86, 0.82, 0.68), 0.95, 0.0)
	pm.emission_enabled = true
	pm.emission = Color(0.85, 0.8, 0.64)
	pm.emission_energy_multiplier = 0.3
	paper.material_override = pm
	paper.rotation_degrees = Vector3(0, 14, 0)
	paper.position = Vector3(0, 0.005, 0)
	visual.add_child(paper)
	var line := MeshInstance3D.new()
	var lb := BoxMesh.new()
	lb.size = Vector3(0.22, 0.002, 0.015)
	line.mesh = lb
	line.material_override = MaterialLibrary.flat(Color(0.15, 0.14, 0.13), 0.9, 0.0)
	line.position = Vector3(0, 0.009, -0.04)
	line.rotation_degrees = Vector3(0, 14, 0)
	visual.add_child(line)
	var line2 := MeshInstance3D.new()
	line2.mesh = lb
	line2.material_override = line.material_override
	line2.position = Vector3(0.0, 0.009, 0.02)
	line2.rotation_degrees = Vector3(0, 14, 0)
	visual.add_child(line2)


func get_prompt() -> String:
	if picked:
		return ""
	match item_kind:
		"flashlight":
			return "Pegar Lanterna"
		"key_cadeado":
			return "Pegar Chave do Cadeado"
		"key_portao":
			return "Pegar Chave do Portão"
		"battery":
			return "Pegar Pilhas"
		"note":
			return "Ler: " + str(extra.get("title", "Bilhete"))
	return "Pegar " + item_label


func interact(player: Node) -> void:
	if picked:
		return
	if local_only:
		_local_pickup(player)
	else:
		NetManager.request_action(str(get_path()), "pickup", null)


func _local_pickup(player: Node) -> void:
	if picked:
		return
	if item_kind == "battery":
		picked = true
		visible = false
		collision_layer = 0
		AudioManager.play_3d("battery_pickup", global_position, -4)
		if player != null and player.has_method("add_battery"):
			player.add_battery(45.0)
		GameState.request_message("Pilhas encontradas (+45% de bateria).")
		queue_free()
	elif item_kind == "note":
		AudioManager.play_3d("pickup", global_position, -8)
		GameState.request_message(str(extra.get("title", "Bilhete")) + " — " + str(extra.get("text", "")))


func apply_action(action: String, _arg: Variant) -> void:
	if action != "pickup" or picked:
		return
	picked = true
	visible = false
	collision_layer = 0
	picked = true
	_do_shared_pickup()


func _do_shared_pickup() -> void:
	var is_authority: bool = (not NetManager.active) or NetManager.is_host
	match item_kind:
		"flashlight":
			AudioManager.play_3d("pickup", global_position, -2)
			AudioManager.play_3d("flashlight_click", global_position, -4)
			if is_authority:
				GameState.set_flag("has_flashlight", true)
				NetManager.sync_meta()
			GameState.request_message("Lanterna encontrada! Pressione F para ligar.")
		"key_cadeado":
			AudioManager.play_3d("pickup", global_position, -2)
			AudioManager.play_3d("key_jingle", global_position, -4)
			if is_authority:
				GameState.set_flag("key_cadeado", true)
				NetManager.sync_meta()
			GameState.request_message("Chave do Cadeado encontrada.")
		"key_portao":
			AudioManager.play_3d("pickup", global_position, -2)
			AudioManager.play_3d("key_jingle", global_position, -4)
			if is_authority:
				GameState.set_flag("key_portao", true)
				NetManager.sync_meta()
			GameState.request_message("Chave do Portão encontrada. Vá até o portão da saída!")
