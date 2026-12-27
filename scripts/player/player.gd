class_name Player
extends CharacterBody3D
## First-person player controller with realistic 3D flashlight viewmodel.

const WALK_SPEED := 3.6
const SPRINT_SPEED := 5.4
const CROUCH_SPEED := 1.9
const GRAVITY := 20.0
const JUMP_VELOCITY := 5.9
const STEP_HEIGHT := 0.36
const COYOTE_TIME := 0.12
const JUMP_BUFFER := 0.13
const EYE_STAND := 1.42
const EYE_CROUCH := 0.92
const HIDDEN_EYE := 1.40
const HIDDEN_CAM_BACK := 0.14
const MOUSE_SENS := 0.0021
const STAMINA_MAX := 100.0
const STAMINA_DRAIN := 7.0
const STAMINA_REGEN := 5.5
const STAMINA_REGEN_DELAY := 1.4
const STAMINA_RECOVER_LOCK := 25.0
const FLASH_ENERGY := 13.0
const VIEW_BASE := Vector3(0.17, -0.14, -0.40)
const VIEW_ROT := Vector3(-6.0, 12.0, -14.0)
const TORCH_PATH := "res://assets/models/props/small_plastic_torch/small_plastic_torch_1k.gltf"
const HAND_PATH := "res://assets/models/props/fp_hand/right.glb"
const TORCH_SCALE := 0.90
const HAND_SCALE := 1.12
const HAND_ROLL_DEG := 0.0
# diagonal grip: barrel axis in hand-local space = normalize(0, 1, -GRIP_TILT)
# passing through GRIP_OFFSET + axis * GRIP_U0; found by clearance search against finger joints
const GRIP_TILT := 0.40
const GRIP_OFFSET := Vector3(-0.029, 0.0, -0.066)
const GRIP_U0 := 0.010
const TORCH_TINT := 0.62
const SKIN_COLOR := Color(0.21, 0.142, 0.105)
const SLEEVE_COLOR := Color(0.10, 0.12, 0.16)
const CUFF_COLOR := Color(0.055, 0.068, 0.09)

var spawn_position: Vector3 = Vector3(9.75, 0.1, 41.25)
var spawn_yaw: float = 0.0
var head: Node3D
var cam: Camera3D
var flashlight: SpotLight3D
var fill_light: OmniLight3D
var ray: RayCast3D
var view_root: Node3D
var lens_mat: StandardMaterial3D
var battery: float = 100.0
var stamina: float = STAMINA_MAX
var stamina_locked: bool = false
var _stamina_delay: float = 0.0
var flashlight_on: bool = true
var crouching: bool = false
var sprinting: bool = false
var hidden: bool = false
var hiding_locker: Node = null
var bob_phase: float = 0.0
var trauma: float = 0.0
var _step_accum: float = 0.0
var _send_timer: float = 0.0
var _cam_y: float = EYE_STAND
var _sway: Vector2 = Vector2.ZERO
var _noise_tick: float = 0.0
var _coyote: float = 0.0
var _jump_buf: float = 0.0


func _ready() -> void:
	name = "Player"
	collision_layer = 1
	collision_mask = 10
	floor_max_angle = deg_to_rad(48.0)
	floor_snap_length = 0.3
	var shape := CapsuleShape3D.new()
	shape.radius = 0.30
	shape.height = 1.52
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.position = Vector3(0, 0.76, 0)
	add_child(cs)

	head = Node3D.new()
	head.name = "HeadPitch"
	head.position = Vector3(0, EYE_STAND, 0)
	add_child(head)

	cam = Camera3D.new()
	cam.name = "Camera"
	cam.fov = 78.0
	cam.near = 0.04
	cam.far = 130.0
	head.add_child(cam)

	flashlight = SpotLight3D.new()
	flashlight.name = "Flashlight"
	flashlight.position = Vector3(0.16, -0.12, -0.06)
	flashlight.rotation_degrees = Vector3(-0.8, -1.2, 0.0)
	flashlight.light_color = Color(1.0, 0.93, 0.80)
	flashlight.light_energy = FLASH_ENERGY
	flashlight.spot_range = 20.0
	flashlight.spot_angle = 28.0
	flashlight.spot_angle_attenuation = 0.85
	flashlight.spot_attenuation = 1.0
	flashlight.shadow_enabled = true
	flashlight.shadow_bias = 0.03
	flashlight.shadow_normal_bias = 1.5
	flashlight.visible = true
	cam.add_child(flashlight)

	# soft personal fill so the surroundings are never pitch black
	fill_light = OmniLight3D.new()
	fill_light.name = "Fill"
	fill_light.light_color = Color(0.45, 0.5, 0.62)
	fill_light.light_energy = 0.012
	fill_light.omni_range = 2.0
	fill_light.shadow_enabled = false
	fill_light.position = Vector3(0, 1.5, 0)
	add_child(fill_light)

	ray = RayCast3D.new()
	ray.name = "InteractRay"
	ray.target_position = Vector3(0, 0, -3.4)
	ray.collision_mask = 14
	ray.collide_with_areas = false
	ray.add_exception(self)
	cam.add_child(ray)

	_build_viewmodel()

	flashlight_on = true
	global_position = spawn_position
	rotation.y = spawn_yaw
	GameState.shake_requested.connect(_on_shake)


func _build_viewmodel() -> void:
	view_root = Node3D.new()
	view_root.name = "FlashlightView"
	view_root.position = VIEW_BASE
	view_root.rotation_degrees = VIEW_ROT
	cam.add_child(view_root)
	var grip := Node3D.new()
	grip.name = "Grip"
	view_root.add_child(grip)

	# --- flashlight (Poly Haven "Small Plastic Torch", CC0) ---
	# model: lens/bezel at +Z, tail cap at -Z. 180 deg yaw -> lens points to camera-forward (-Z).
	var torch_scene := load(TORCH_PATH) as PackedScene
	if torch_scene != null:
		var torch := torch_scene.instantiate() as Node3D
		var axis := Node3D.new()
		axis.name = "TorchAxis"
		axis.rotation_degrees = Vector3(0.0, 180.0, 0.0)
		axis.scale = Vector3(TORCH_SCALE, TORCH_SCALE, TORCH_SCALE)
		axis.add_child(torch)
		grip.add_child(axis)
		_tint_materials(torch, TORCH_TINT)
		_set_no_shadow(torch)
	else:
		push_warning("Player: flashlight model missing")

	# --- right hand + forearm gripping the barrel (Godot XR Tools hand, CC0) ---
	var hand_scene := load(HAND_PATH) as PackedScene
	if hand_scene != null:
		var hand := hand_scene.instantiate() as Node3D
		hand.name = "GripHand"
		grip.add_child(hand)
		_pose_hand(hand)
		_build_forearm(hand)
		var g := HAND_SCALE
		# diagonal barrel axis in hand-local space -> grip-space forward (-Z)
		var t_hand := Vector3(0.0, 1.0, -GRIP_TILT).normalized()
		var x_hand := Vector3(1.0, 0.0, 0.0)
		var v_hand := x_hand.cross(t_hand)
		var fwd := Vector3(0.0, 0.0, -1.0)
		var rc := Vector3(1.0, 0.0, 0.0)
		var vc := fwd.cross(rc)
		var r0 := Basis(rc, fwd, vc) * Basis(x_hand, t_hand, v_hand).inverse()
		var rot := Basis(fwd, deg_to_rad(HAND_ROLL_DEG)) * r0
		var p_axis := GRIP_OFFSET + t_hand * GRIP_U0
		hand.transform = Transform3D(rot.scaled(Vector3(g, g, g)), -(rot * p_axis * g))
		_set_no_shadow(hand)
	else:
		push_warning("Player: hand model missing")


func _tint_materials(root_node: Node, k: float) -> void:
	for ch in root_node.get_children():
		_tint_materials(ch, k)
	if root_node is MeshInstance3D:
		var mi := root_node as MeshInstance3D
		if mi.mesh == null:
			return
		for i in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(i)
			if m is StandardMaterial3D:
				var d := (m as StandardMaterial3D).duplicate() as StandardMaterial3D
				d.albedo_color = Color(d.albedo_color.r * k, d.albedo_color.g * k, d.albedo_color.b * k, d.albedo_color.a)
				d.roughness = minf(1.0, d.roughness + 0.12)
				mi.set_surface_override_material(i, d)


func _find_skeleton(n: Node) -> Skeleton3D:
	if n is Skeleton3D:
		return n as Skeleton3D
	for ch in n.get_children():
		var r := _find_skeleton(ch)
		if r != null:
			return r
	return null


func _curl_bone(sk: Skeleton3D, bone: String, axis: Vector3, degrees: float) -> void:
	var idx := sk.find_bone(bone)
	if idx < 0:
		return
	sk.set_bone_pose_rotation(idx, sk.get_bone_pose_rotation(idx) * Quaternion(axis, deg_to_rad(degrees)))


func _pose_hand(hand: Node3D) -> void:
	var sk := _find_skeleton(hand)
	if sk == null:
		return
	sk.reset_bone_poses()
	var flex := Vector3(0, 0, 1)
	# fingers wrap over the far side of the barrel
	for f in ["Index", "Middle", "Ring", "Little"]:
		_curl_bone(sk, f + "_Proximal_R", flex, 48.0)
		_curl_bone(sk, f + "_Intermediate_R", flex, 30.0)
		_curl_bone(sk, f + "_Distal_R", flex, 35.0)
	# thumb wraps under the near side of the barrel, clear of the cylinder
	_curl_bone(sk, "Thumb_Metacarpal_R", Vector3.RIGHT, 10.0)
	_curl_bone(sk, "Thumb_Proximal_R", Vector3.RIGHT, -60.0)
	_curl_bone(sk, "Thumb_Proximal_R", flex, 40.0)
	_curl_bone(sk, "Thumb_Distal_R", Vector3.RIGHT, -50.0)


func _skin_material() -> StandardMaterial3D:
	var skin := StandardMaterial3D.new()
	skin.albedo_color = SKIN_COLOR
	skin.roughness = 0.84
	skin.metallic_specular = 0.2
	# subtle mottling so the hand is not a flat plastic blob under the beam
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.085
	noise.fractal_octaves = 3
	noise.seed = 1337
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.72, 0.68, 0.66))
	ramp.set_color(1, Color(1.0, 1.0, 1.0))
	var ntex := NoiseTexture2D.new()
	ntex.width = 128
	ntex.height = 128
	ntex.seamless = true
	ntex.noise = noise
	ntex.color_ramp = ramp
	skin.albedo_texture = ntex
	skin.uv1_triplanar = true
	skin.uv1_scale = Vector3(6.0, 6.0, 6.0)
	return skin


func _build_forearm(hand: Node3D) -> void:
	var skin := _skin_material()
	var sleeve_mat := StandardMaterial3D.new()
	sleeve_mat.albedo_color = SLEEVE_COLOR
	sleeve_mat.roughness = 0.94
	var cuff_mat := StandardMaterial3D.new()
	cuff_mat.albedo_color = CUFF_COLOR
	cuff_mat.roughness = 0.9
	var hand_mesh := _find_mesh(hand)
	if hand_mesh != null:
		hand_mesh.material_override = skin
	var wrist := _add_cyl(hand, 0.029, 0.031, 0.05, 20, skin, Vector3(0, -0.004, 0.036), Vector3(90, 0, 0))
	wrist.name = "Wrist"
	var cuff := _add_cyl(hand, 0.039, 0.037, 0.045, 20, cuff_mat, Vector3(0, -0.004, 0.066), Vector3(90, 0, 0))
	cuff.name = "Cuff"
	var sleeve := _add_cyl(hand, 0.048, 0.041, 0.22, 20, sleeve_mat, Vector3(0, -0.006, 0.17), Vector3(90, 0, 0))
	sleeve.name = "Sleeve"


func _find_mesh(n: Node) -> MeshInstance3D:
	if n is MeshInstance3D:
		return n as MeshInstance3D
	for ch in n.get_children():
		var r := _find_mesh(ch)
		if r != null:
			return r
	return null


func _subtree_aabb(root_node: Node3D) -> AABB:
	var first := true
	var out := AABB()
	var stack: Array = []
	for ch in root_node.get_children():
		if ch is Node3D:
			stack.append([ch, (ch as Node3D).transform])
	while not stack.is_empty():
		var item: Array = stack.pop_back()
		var node: Node = item[0]
		var xf: Transform3D = item[1]
		if node is MeshInstance3D:
			var mi: MeshInstance3D = node
			if mi.mesh != null:
				var box: AABB = xf * mi.mesh.get_aabb()
				if first:
					out = box
					first = false
				else:
					out = out.merge(box)
		for ch in node.get_children():
			if ch is Node3D:
				stack.append([ch, xf * (ch as Node3D).transform])
	return out


func _set_no_shadow(n: Node) -> void:
	if n is GeometryInstance3D:
		(n as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for ch in n.get_children():
		_set_no_shadow(ch)


func _add_cyl(parent: Node3D, top_r: float, bot_r: float, h: float, segs: int, mat: Material, pos: Vector3, rot_deg: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = top_r
	mesh.bottom_radius = bot_r
	mesh.height = h
	mesh.radial_segments = segs
	mesh.rings = 1
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _on_shake(amount: float) -> void:
	trauma = minf(1.0, trauma + amount)


func _unhandled_input(event: InputEvent) -> void:
	if GameState.mode != GameState.Mode.PLAYING:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not hidden:
		var mm := event as InputEventMouseMotion
		var sens: float = MOUSE_SENS * Settings.mouse_sensitivity
		rotate_y(-mm.relative.x * sens)
		head.rotation.x = clampf(head.rotation.x - mm.relative.y * sens, deg_to_rad(-80.0), deg_to_rad(80.0))
		_sway.x = clampf(_sway.x - mm.relative.x * 0.0011, -0.075, 0.075)
		_sway.y = clampf(_sway.y - mm.relative.y * 0.0011, -0.05, 0.05)
	elif event.is_action_pressed("interact"):
		_do_interact()


func _toggle_flashlight() -> void:
	if hidden:
		return
	if battery <= 0.0:
		AudioManager.play_2d("flashlight_click", -6.0)
		GameState.request_message("Bateria descarregada. Procure pilhas.")
		return
	flashlight_on = not flashlight_on
	flashlight.visible = flashlight_on
	AudioManager.play_2d("flashlight_click", -5.0)
	NetManager.broadcast_fx("click", {"pos": global_position})


func _do_interact() -> void:
	if hidden:
		exit_locker()
		return
	var col := ray.get_collider()
	if col != null and col.has_method("interact"):
		col.call("interact", self)


func get_target_prompt() -> String:
	if hidden:
		return "E — Sair do armário"
	if GameState.mode != GameState.Mode.PLAYING:
		return ""
	if ray.is_colliding():
		var col := ray.get_collider()
		if col != null and col.has_method("get_prompt"):
			return str(col.call("get_prompt"))
	return ""


func add_battery(amount: float) -> void:
	battery = clampf(battery + amount, 0.0, 100.0)


func enter_locker(locker: Node) -> void:
	if hidden or locker == null:
		return
	hidden = true
	hiding_locker = locker
	flashlight_on = false
	flashlight.visible = false
	collision_layer = 0
	collision_mask = 0
	velocity = Vector3.ZERO
	var lk := locker as Node3D
	# face out of the locker (+Z local) and sit back from the door, aligned with the vent gap
	rotation.y = lk.global_rotation.y + PI
	global_position = lk.global_position - lk.global_transform.basis.z * HIDDEN_CAM_BACK
	_cam_y = EYE_STAND
	head.position.y = HIDDEN_EYE
	head.rotation.x = 0.0
	if locker.has_method("set_occupied"):
		locker.call("set_occupied", self)
	AudioManager.play_3d("locker_open", global_position, -6)
	GameState.request_message("Escondido no armário. Pressione E para sair.")


func exit_locker() -> void:
	if not hidden:
		return
	var locker := hiding_locker
	hidden = false
	hiding_locker = null
	collision_layer = 1
	collision_mask = 10
	if locker != null and is_instance_valid(locker):
		if locker.has_method("set_occupied"):
			locker.call("set_occupied", null)
		var fwd: Vector3 = (locker as Node3D).global_transform.basis.z
		global_position = (locker as Node3D).global_position + fwd * 1.0 + Vector3(0, 0.05, 0)
		head.position.y = _cam_y
	AudioManager.play_3d("locker_close", global_position, -6)


func _physics_process(delta: float) -> void:
	if GameState.mode != GameState.Mode.PLAYING or hidden:
		return
	var input_vec := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	crouching = Input.is_action_pressed("crouch")
	if not stamina_locked and stamina <= 0.0:
		stamina_locked = true
	elif stamina_locked and stamina >= STAMINA_RECOVER_LOCK:
		stamina_locked = false
	var wants_sprint := Input.is_action_pressed("sprint") and not crouching and input_vec.y < 0.1 and input_vec.length() > 0.1
	sprinting = wants_sprint and not stamina_locked and stamina > 0.0
	if sprinting:
		stamina = maxf(0.0, stamina - STAMINA_DRAIN * delta)
		_stamina_delay = STAMINA_REGEN_DELAY
		if stamina <= 0.0:
			stamina_locked = true
			sprinting = false
	else:
		_stamina_delay = maxf(0.0, _stamina_delay - delta)
		if _stamina_delay <= 0.0:
			stamina = minf(STAMINA_MAX, stamina + STAMINA_REGEN * delta)
	var speed := WALK_SPEED
	if crouching:
		speed = CROUCH_SPEED
	elif sprinting:
		speed = SPRINT_SPEED
	var dir := (global_transform.basis * Vector3(input_vec.x, 0.0, input_vec.y))
	dir.y = 0.0
	if dir.length() > 1.0:
		dir = dir.normalized()
	var target := dir * speed
	var accel := 12.0 if is_on_floor() else 4.5
	velocity.x = lerpf(velocity.x, target.x, clampf(delta * accel, 0.0, 1.0))
	velocity.z = lerpf(velocity.z, target.z, clampf(delta * accel, 0.0, 1.0))
	if is_on_floor():
		_coyote = COYOTE_TIME
	else:
		_coyote = maxf(0.0, _coyote - delta)
	if Input.is_action_just_pressed("jump"):
		_jump_buf = JUMP_BUFFER
	else:
		_jump_buf = maxf(0.0, _jump_buf - delta)
	var jumped := false
	if _jump_buf > 0.0 and _coyote > 0.0 and not crouching:
		velocity.y = JUMP_VELOCITY
		jumped = true
		_jump_buf = 0.0
		_coyote = 0.0
	if not jumped:
		if is_on_floor():
			velocity.y = -0.5
		else:
			velocity.y -= GRAVITY * delta
	var move_intent := Vector3(target.x, 0.0, target.z) * delta
	move_and_slide()
	if not jumped and velocity.y <= 0.6 and is_on_floor():
		_try_step_up(move_intent)

	var hspeed := Vector2(velocity.x, velocity.z).length()
	var moving := hspeed > 0.8
	var on_floor := is_on_floor()
	var target_y := EYE_CROUCH if crouching else EYE_STAND
	_cam_y = lerpf(_cam_y, target_y, clampf(delta * 9.0, 0.0, 1.0))
	head.position.y = _cam_y
	var bob := 0.0
	if moving and on_floor:
		var step_rate := 12.0 if sprinting else (6.5 if crouching else 8.5)
		bob_phase += delta * step_rate
		bob = sin(bob_phase) * (0.018 if crouching else 0.030)
		_step_accum += hspeed * delta
		var stride := 2.5 if sprinting else (1.35 if crouching else 2.0)
		if _step_accum >= stride:
			_step_accum = 0.0
			_footstep()
	else:
		_step_accum = 0.0
	trauma = maxf(0.0, trauma - delta * 1.8)

	# flashlight battery drain
	if flashlight_on:
		battery -= delta * (100.0 / 170.0)
		if battery <= 0.0:
			battery = 0.0
			flashlight_on = false
			flashlight.visible = false
			AudioManager.play_2d("flashlight_click", -8.0)
			GameState.request_message("A bateria acabou. Procure pilhas.")
		else:
			var e := FLASH_ENERGY
			if battery < 20.0:
				e *= 0.72 + 0.28 * sin(Time.get_ticks_msec() * 0.021)
			flashlight.light_energy = e

	_update_view(delta, bob, hspeed)

	_send_timer += delta
	if _send_timer >= 0.05:
		_send_timer = 0.0
		NetManager.submit_state({
			"p": global_position,
			"y": rotation.y,
			"c": crouching,
			"f": flashlight_on,
			"h": hidden,
			"bob": bob_phase,
		})


func _update_view(delta: float, bob: float, hspeed: float) -> void:
	_sway = _sway.lerp(Vector2.ZERO, clampf(delta * 7.0, 0.0, 1.0))
	# camera shake from trauma
	var t := trauma * trauma
	var tt := Time.get_ticks_msec() * 0.001
	var sx := sin(tt * 43.0) * 0.045 * t
	var sy := cos(tt * 37.0) * 0.035 * t
	cam.position = Vector3(0, bob * 0.55 + sy * 0.25, 0)
	cam.rotation = Vector3(sy * 0.6, sx * 0.6, sin(tt * 29.0) * 0.05 * t + (-0.012 if sprinting else 0.0))
	if view_root == null:
		return
	var show_view := flashlight_on and not hidden
	view_root.visible = show_view
	if lens_mat != null:
		lens_mat.emission_energy_multiplier = 3.2 if flashlight_on else 0.0
	# walk bob + look sway on the flashlight
	var bob_x := sin(bob_phase * 0.5) * 0.014
	var bob_y := absf(cos(bob_phase)) * 0.012
	var sprint_dip := -0.035 if sprinting else 0.0
	view_root.position = VIEW_BASE + Vector3(bob_x + _sway.x * 0.35, bob_y * 0.8 + _sway.y * 0.3 + sprint_dip, 0.0)
	view_root.rotation = Vector3(deg_to_rad(VIEW_ROT.x) - _sway.y * 1.4, deg_to_rad(VIEW_ROT.y) + _sway.x * 1.6, deg_to_rad(VIEW_ROT.z) + sin(bob_phase) * 0.012)


func _try_step_up(motion: Vector3) -> void:
	if motion.length() < 0.0005:
		return
	if not test_move(global_transform, motion):
		return
	var up_motion := Vector3(0.0, STEP_HEIGHT, 0.0)
	if test_move(global_transform, up_motion):
		return
	var up_t := global_transform.translated(up_motion)
	if test_move(up_t, motion):
		return
	var ahead_t := up_t.translated(motion)
	var col := KinematicCollision3D.new()
	if test_move(ahead_t, Vector3(0.0, -(STEP_HEIGHT + 0.06), 0.0), col):
		if col.get_normal().y > 0.55:
			global_position = ahead_t.origin + col.get_travel()
			velocity.y = 0.0
			apply_floor_snap()


func _footstep() -> void:
	var names: Array = ["footstep_1", "footstep_2", "footstep_3", "footstep_4", "footstep_5", "footstep_6"]
	AudioManager.play_3d_rand(names, global_position + Vector3(0, 0.1, 0), -10.0 if crouching else (-5.0 if sprinting else -7.5), 0.1)
	var radius := 2.4 if crouching else (11.5 if sprinting else 6.5)
	GameState.emit_noise(global_position, radius)


func _process(delta: float) -> void:
	if GameState.mode != GameState.Mode.PLAYING:
		return
	if not hidden and Input.is_action_just_pressed("flashlight"):
		_toggle_flashlight()
	if hidden:
		flashlight.visible = false
		if view_root != null:
			view_root.visible = false
		cam.position = Vector3(0, 0, 0)
		cam.rotation = Vector3.ZERO
		_send_timer += delta
		if _send_timer >= 0.05:
			_send_timer = 0.0
			NetManager.submit_state({
				"p": global_position,
				"y": rotation.y,
				"c": true,
				"f": false,
				"h": true,
				"bob": 0.0,
			})
		return
	if not flashlight_on:
		flashlight.visible = false
