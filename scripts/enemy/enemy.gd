class_name Enemy
extends CharacterBody3D
## Creeping Shadow — relentless stalker (Creeping Shadow Creature, Purple.Point, CC BY 4.0). Host-authoritative in co-op.

enum State { PATROL, INVESTIGATE, CHASE, SEARCH, ATTACK }

const SPEED_PATROL := 2.05
const SPEED_INVESTIGATE := 2.9
const SPEED_CHASE := 4.3
const SPEED_SEARCH := 3.0
const CATCH_DIST := 1.3
const EYE_HEIGHT := 1.55
const STEP_HEIGHT := 0.36

var state: int = State.PATROL
var state_time: float = 0.0
var simulate: bool = true
var targets: Array = []
var path_pts: PackedVector3Array = PackedVector3Array()
var path_idx: int = 0
var path_target: Vector3 = Vector3.ZERO
var repath_timer: float = 0.0
var model_fit: Node3D
var model: Node3D
var anim_player: AnimationPlayer
var anim_name: String = ""
var eye_light: OmniLight3D
var last_known: Vector3 = Vector3.ZERO
var last_seen_time: float = 99.0
var patrol_target: Vector3 = Vector3.ZERO
var patrol_timer: float = 0.0
var search_timer: float = 0.0
var step_timer: float = 0.0
var growl_timer: float = 5.0
var door_timer: float = 0.0
var _t: float = 0.0
var _bob_phase: float = 0.0
var _caught: bool = false
var _model_yaw: float = PI
var _rng: RandomNumberGenerator
var _snap_pos: Vector3 = Vector3.ZERO
var _snap_yaw: float = 0.0
var _has_snap: bool = false
var _stuck_time: float = 0.0
var _last_target_pos: Vector3 = Vector3.ZERO
var _has_target_pos: bool = false


func _ready() -> void:
	name = "Enemy"
	add_to_group("enemy")
	collision_layer = 4
	collision_mask = 2
	floor_snap_length = 0.4
	floor_max_angle = deg_to_rad(50.0)
	var cs := CollisionShape3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = 0.36
	shape.height = 1.98
	cs.shape = shape
	cs.position = Vector3(0, 0.99, 0)
	add_child(cs)

	model_fit = Node3D.new()
	model_fit.name = "ModelFit"
	add_child(model_fit)
	var ps := load("res://assets/models/sketchfab/creeping_shadow/creeping_shadow.glb") as PackedScene
	if ps != null:
		model = ps.instantiate() as Node3D
		model_fit.add_child(model)
		# Creeping Shadow Creature: native skinned mesh ~2 m tall, origin at the feet
		model_fit.scale = Vector3(1.05, 1.05, 1.05)
		anim_player = _find_anim_player(model)
		if anim_player != null and anim_player.get_animation_list().size() > 0:
			anim_name = str(anim_player.get_animation_list()[0])
			var anim := anim_player.get_animation(anim_name)
			if anim != null:
				anim.loop_mode = Animation.LOOP_LINEAR
				_strip_root_motion(anim)
			anim_player.play(anim_name)
			anim_player.speed_scale = 0.15
	else:
		push_warning("Enemy: creeping_shadow.glb missing")

	eye_light = OmniLight3D.new()
	eye_light.light_color = Color(1.0, 0.16, 0.1)
	eye_light.light_energy = 0.55
	eye_light.omni_range = 2.8
	eye_light.shadow_enabled = false
	eye_light.position = Vector3(0, 1.78, -0.18)
	add_child(eye_light)

	_rng = RandomNumberGenerator.new()
	_rng.seed = 130013
	reset_to_spawn()
	GameState.noise_emitted.connect(_on_noise)
	GameState.mode_changed.connect(_on_mode_changed)


func reset_to_spawn() -> void:
	global_position = HospitalData.ENEMY_SPAWN + Vector3(0, 0.05, 0)
	velocity = Vector3.ZERO
	state = State.PATROL
	state_time = 0.0
	_caught = false
	last_known = global_position
	last_seen_time = 99.0
	_has_target_pos = false
	_has_snap = false
	patrol_target = global_position
	patrol_timer = 0.0
	path_pts = PackedVector3Array()
	path_idx = 0
	_pick_patrol_target()


func _set_destination(pos: Vector3) -> void:
	path_target = pos
	path_pts = NavGraph.find_path(global_position, pos)
	path_idx = 0
	if path_pts.size() > 1:
		var d0: float = Vector2(global_position.x - path_pts[0].x, global_position.z - path_pts[0].z).length()
		if d0 < 0.5:
			path_idx = 1


func _follow_path() -> Vector3:
	while path_idx < path_pts.size():
		var p: Vector3 = path_pts[path_idx]
		var d: Vector3 = p - global_position
		d.y = 0.0
		if d.length() < 0.28:
			path_idx += 1
			continue
		return d.normalized()
	return Vector3.ZERO


func _on_mode_changed(m: int) -> void:
	if m == GameState.Mode.PLAYING:
		_caught = false
		state = State.PATROL
		state_time = 0.0
		_pick_patrol_target()


func _on_noise(pos: Vector3, radius: float) -> void:
	if not simulate or _caught:
		return
	if GameState.mode != GameState.Mode.PLAYING:
		return
	var d := global_position.distance_to(pos)
	if d <= radius + 1.5:
		last_known = pos
		if state != State.CHASE and state != State.ATTACK:
			state = State.INVESTIGATE
			state_time = 0.0
			_set_destination(pos)


func _target_info(t: Variant) -> Dictionary:
	if t == null or not is_instance_valid(t):
		return {}
	if t is Player:
		var p := t as Player
		var aim: Vector3 = p.global_position + Vector3(0, 1.05 if p.crouching else 1.55, 0)
		return {"pos": p.global_position, "aim": aim, "hidden": p.hidden, "crouch": p.crouching, "light": p.flashlight_on, "node": p}
	if t is RemotePlayer:
		var rp := t as RemotePlayer
		var aim2: Vector3 = rp.target_pos + Vector3(0, 1.05 if rp.target_crouch else 1.55, 0)
		return {"pos": rp.target_pos, "aim": aim2, "hidden": rp.target_hidden, "crouch": rp.target_crouch, "light": rp.target_flash, "node": rp}
	return {}


func _eye_pos() -> Vector3:
	return global_position + Vector3(0, EYE_HEIGHT, 0)


func _can_see(info: Dictionary) -> bool:
	if info.is_empty() or bool(info["hidden"]):
		return false
	var eye := _eye_pos()
	var target: Vector3 = info["aim"]
	var to := target - eye
	var dist := to.length()
	if dist > 36.0:
		return false
	var crouched: bool = info["crouch"]
	var light_on: bool = info["light"]
	var max_dist := 26.0
	if crouched and not light_on:
		max_dist = 14.0
	if light_on and dist <= 30.0:
		max_dist = 32.0
	else:
		var fwd := -global_transform.basis.z
		var flat_dir := Vector3(to.x, 0, to.z).normalized()
		var flat_fwd := Vector3(fwd.x, 0, fwd.z).normalized()
		if dist > 4.0 and flat_fwd.dot(flat_dir) < 0.42:
			return false
	if dist > max_dist:
		return false
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(eye, target, 2)
	q.exclude = [get_rid()]
	var hit := space.intersect_ray(q)
	if not hit.is_empty():
		return false
	return true


func _nearest_target_info() -> Dictionary:
	var best := {}
	var best_d := 1e9
	for t in targets:
		var info := _target_info(t)
		if info.is_empty():
			continue
		var d: float = global_position.distance_to(info["pos"])
		if d < best_d:
			best_d = d
			best = info
	return best


func _pick_patrol_target() -> void:
	var base: Vector3 = global_position
	var near := _nearest_target_info()
	if not near.is_empty() and _rng.randf() < 0.5:
		base = near["pos"]
	var target := NavGraph.random_near(base, 5.0, 15.0, _rng)
	patrol_target = target
	patrol_timer = _rng.randf_range(14.0, 24.0)
	_set_destination(patrol_target)


func _pick_search_target() -> void:
	var t := NavGraph.random_near(last_known, 1.5, 6.0, _rng)
	_set_destination(t)
	search_timer = _rng.randf_range(2.0, 3.5)


func _physics_process(delta: float) -> void:
	if not simulate:
		return
	if GameState.mode != GameState.Mode.PLAYING:
		velocity = Vector3.ZERO
		return
	state_time += delta
	_t += delta
	growl_timer -= delta
	door_timer -= delta

	# perception across all players
	var seen := false
	var seen_info := {}
	var nearest := {}
	var nearest_d := 1e9
	for t in targets:
		var info := _target_info(t)
		if info.is_empty():
			continue
		var d: float = global_position.distance_to(info["pos"])
		if d < nearest_d:
			nearest_d = d
			nearest = info
		if _can_see(info):
			seen = true
			seen_info = info
			last_known = info["pos"]
			last_seen_time = 0.0
	if seen:
		if state != State.CHASE and state != State.ATTACK:
			state = State.CHASE
			state_time = 0.0
	else:
		last_seen_time += delta
		if state == State.CHASE and not nearest.is_empty():
			if nearest_d < 4.2 and not bool(nearest["hidden"]):
				last_known = nearest["pos"]

	var speed := SPEED_PATROL
	match state:
		State.PATROL:
			speed = SPEED_PATROL
			patrol_timer -= delta
			if patrol_timer <= 0.0 or global_position.distance_to(patrol_target) < 1.3:
				_pick_patrol_target()
		State.INVESTIGATE:
			speed = SPEED_INVESTIGATE
			if global_position.distance_to(last_known) < 1.6 or state_time > 18.0:
				state = State.SEARCH
				state_time = 0.0
				search_timer = 0.0
		State.CHASE:
			speed = SPEED_CHASE
			repath_timer -= delta
			if repath_timer <= 0.0 or path_pts.is_empty():
				repath_timer = 0.3
				_set_destination(last_known)
			if last_seen_time > 1.6 and global_position.distance_to(last_known) < 1.8:
				state = State.SEARCH
				state_time = 0.0
				search_timer = 0.0
			if last_seen_time > 12.0:
				state = State.SEARCH
				state_time = 0.0
				search_timer = 0.0
		State.SEARCH:
			speed = SPEED_SEARCH
			search_timer -= delta
			if search_timer <= 0.0:
				_pick_search_target()
			if state_time > 14.0:
				state = State.PATROL
				state_time = 0.0
				_pick_patrol_target()
		State.ATTACK:
			speed = 0.0
			velocity = Vector3.ZERO

	# catch check
	if state != State.ATTACK and not _caught:
		for t in targets:
			var info := _target_info(t)
			if info.is_empty() or bool(info["hidden"]):
				continue
			var ppos: Vector3 = info["pos"]
			var pd: float = Vector2(global_position.x - ppos.x, global_position.z - ppos.z).length()
			if pd < CATCH_DIST:
				_do_catch(info)
				break

	# movement
	if state != State.ATTACK:
		var dir := _follow_path()
		if dir.length() > 0.08:
			velocity.x = lerpf(velocity.x, dir.x * speed, clampf(delta * 9.0, 0.0, 1.0))
			velocity.z = lerpf(velocity.z, dir.z * speed, clampf(delta * 9.0, 0.0, 1.0))
			var target_yaw := atan2(-dir.x, -dir.z)
			rotation.y = lerp_angle(rotation.y, target_yaw, clampf(delta * 8.0, 0.0, 1.0))
		else:
			velocity.x = lerpf(velocity.x, 0.0, clampf(delta * 10.0, 0.0, 1.0))
			velocity.z = lerpf(velocity.z, 0.0, clampf(delta * 10.0, 0.0, 1.0))
	if is_on_floor():
		velocity.y = -0.5
	else:
		velocity.y -= 18.0 * delta
	move_and_slide()
	if is_on_floor() and state != State.ATTACK:
		_try_step_up(Vector3(velocity.x, 0.0, velocity.z) * delta)

	if state != State.ATTACK and speed > 0.5:
		if Vector2(velocity.x, velocity.z).length() < speed * 0.25:
			_stuck_time += delta
			if _stuck_time > 1.2:
				_stuck_time = 0.0
				_set_destination(last_known if state != State.PATROL else patrol_target)
		else:
			_stuck_time = 0.0

	var hspeed := Vector2(velocity.x, velocity.z).length()
	_bob_phase += delta * (3.0 + hspeed * 2.1)
	_animate_model(hspeed)

	if door_timer <= 0.0 and hspeed > 0.4:
		door_timer = 0.35
		_try_open_door()

	if hspeed > 0.5:
		step_timer -= delta
		if step_timer <= 0.0:
			step_timer = clampf(0.72 - hspeed * 0.07, 0.32, 0.7)
			NetManager.broadcast_sfx("enemy_step_%d" % (1 + _rng.randi() % 3), global_position, -7.0)
	if growl_timer <= 0.0:
		growl_timer = _rng.randf_range(5.0, 10.0) if state == State.CHASE else _rng.randf_range(9.0, 18.0)
		NetManager.broadcast_sfx("enemy_growl_%d" % (1 + _rng.randi() % 3), global_position, -2.0 if state == State.CHASE else -9.0)
	if state == State.CHASE and _rng.randf() < delta * 0.25:
		NetManager.broadcast_sfx("enemy_scream", global_position, -6.0)

	NetManager.enemy_snapshot = {
		"p": global_position,
		"y": rotation.y,
		"s": state,
		"b": _bob_phase,
	}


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


func _try_open_door() -> void:
	var fwd := -global_transform.basis.z
	var flat_fwd := Vector3(fwd.x, 0, fwd.z).normalized()
	for d in get_tree().get_nodes_in_group("doors"):
		var door := d as DoorNode
		if door == null or door.is_open or door.locked:
			continue
		var diff := door.global_position - global_position
		diff.y = 0.0
		if diff.length() < 1.75 and diff.normalized().dot(flat_fwd) > 0.3:
			NetManager.host_force_action(str(door.get_path()), "toggle", null)
			break


func _do_catch(info: Dictionary) -> void:
	_caught = true
	state = State.ATTACK
	state_time = 0.0
	NetManager.broadcast_sfx("enemy_scream", global_position, 4.0)
	NetManager.broadcast_sfx("jumpscare", global_position, 3.0)
	var ppos: Vector3 = info.get("pos", global_position)
	var to := ppos - global_position
	rotation.y = atan2(-to.x, -to.z)
	if not NetManager.active or NetManager.is_host:
		NetManager.trigger_game_over()


func _strip_root_motion(anim: Animation) -> void:
	# The Mixamo walk clip carries ~2.3 m of forward root motion on Hips (local Y).
	# Remove the linear drift so the creature walks in place; the body follows the nav path.
	for t in range(anim.get_track_count()):
		if anim.track_get_type(t) != Animation.TYPE_POSITION_3D:
			continue
		var tp := str(anim.track_get_path(t))
		if not tp.ends_with("mixamorig_Hips"):
			continue
		var kc := anim.track_get_key_count(t)
		if kc < 2:
			continue
		var v0: Vector3 = anim.track_get_key_value(t, 0)
		var vn: Vector3 = anim.track_get_key_value(t, kc - 1)
		var t0 := anim.track_get_key_time(t, 0)
		var tn := anim.track_get_key_time(t, kc - 1)
		var span := tn - t0
		if span <= 0.0001:
			continue
		var drift := vn - v0
		for k in range(kc):
			var f := (anim.track_get_key_time(t, k) - t0) / span
			var v: Vector3 = anim.track_get_key_value(t, k) - drift * f
			anim.track_set_key_value(t, k, v)


func _animate_model(hspeed: float) -> void:
	if model_fit == null:
		return
	var move_amt := clampf(hspeed / SPEED_CHASE, 0.0, 1.0)
	if anim_player != null and anim_name != "":
		# Native clip stride is ~1 m/s; keep feet near the ground speed, cap chase.
		var sp := clampf(hspeed * 0.95, 0.12, 2.7)
		if state == State.CHASE:
			sp = maxf(sp, 1.5)
		anim_player.speed_scale = sp
		model_fit.rotation = Vector3(deg_to_rad(-6.0 * move_amt), _model_yaw, 0.0)
		model_fit.position = Vector3.ZERO
	else:
		var sway := sin(_bob_phase) * 0.05 * (0.4 + move_amt)
		var tilt := sin(_bob_phase * 0.5) * 0.08 + 0.05 * move_amt
		model_fit.rotation = Vector3(deg_to_rad(-4.0 * move_amt), _model_yaw, tilt)
		model_fit.position = Vector3(sway * 0.5, absf(sin(_bob_phase)) * 0.035 * move_amt, 0.0)
	if eye_light != null:
		eye_light.light_energy = 0.45 + 0.35 * clampf(move_amt + (0.5 if state == State.CHASE else 0.0), 0.0, 1.0)


func _find_anim_player(root: Node) -> AnimationPlayer:
	var stack: Array = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is AnimationPlayer:
			return cur as AnimationPlayer
		for ch in cur.get_children():
			stack.append(ch)
	return null


func _process(delta: float) -> void:
	_t += delta
	if simulate:
		return
	if GameState.mode == GameState.Mode.PLAYING or GameState.mode == GameState.Mode.PAUSED:
		pass
	if not _has_snap:
		return
	global_position = global_position.lerp(_snap_pos, clampf(delta * 12.0, 0.0, 1.0))
	rotation.y = lerp_angle(rotation.y, _snap_yaw, clampf(delta * 10.0, 0.0, 1.0))
	_bob_phase += delta * 5.0
	if model_fit != null:
		model_fit.rotation = Vector3(0.0, _model_yaw, sin(_bob_phase * 0.5) * 0.08)
		model_fit.position = Vector3(sin(_bob_phase) * 0.03, absf(sin(_bob_phase)) * 0.03, 0.0)


func apply_snapshot(snap: Dictionary) -> void:
	if simulate:
		return
	if snap.is_empty():
		return
	_has_snap = true
	_snap_pos = snap.get("p", global_position)
	_snap_yaw = float(snap.get("y", rotation.y))
	state = int(snap.get("s", state))
	_bob_phase = float(snap.get("b", _bob_phase))
