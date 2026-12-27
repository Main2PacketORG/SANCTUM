class_name RemotePlayer
extends Node3D
## Co-op teammate visual: realistic Security Guard model, procedural walk, flashlight.

var peer_id: int = 0
var player_name: String = "Segurança"
var visual: CharacterVisual
var torch: SpotLight3D
var target_pos: Vector3 = Vector3.ZERO
var target_yaw: float = 0.0
var target_crouch: bool = false
var target_flash: bool = false
var target_hidden: bool = false
var _last_pos: Vector3 = Vector3.ZERO
var _time_since: float = 0.0
var _has_state: bool = false
var _torch_flicker: float = 0.0
var _prev_visual_pos: Vector3 = Vector3.ZERO
var _anim_speed: float = 0.0


func setup(id: int, pname: String) -> void:
	peer_id = id
	player_name = pname
	name = "RemotePlayer_" + str(id)
	_build()


func _build() -> void:
	visual = CharacterVisual.new()
	visual.name = "Visual"
	add_child(visual)
	visual.build(true, true, player_name)
	torch = visual.get_torch()


func apply_state(st: Dictionary) -> void:
	_has_state = true
	_time_since = 0.0
	if st.has("p"):
		target_pos = st["p"]
	if st.has("y"):
		target_yaw = float(st["y"])
	target_crouch = bool(st.get("c", false))
	target_flash = bool(st.get("f", false))
	target_hidden = bool(st.get("h", false))


func _process(delta: float) -> void:
	_time_since += delta
	if not _has_state:
		visible = false
		return
	visible = not target_hidden
	if _time_since > 2.5 and peer_id != 1:
		visible = false
		return
	if not visible:
		_anim_speed = 0.0
		return
	var before := global_position
	global_position = global_position.lerp(target_pos, clampf(delta * 12.0, 0.0, 1.0))
	rotation.y = lerp_angle(rotation.y, target_yaw, clampf(delta * 10.0, 0.0, 1.0))
	if torch != null:
		torch.visible = target_flash
		if target_flash:
			_torch_flicker += delta
			torch.light_energy = 3.0 + sin(_torch_flicker * 23.0) * 0.15
	# speed estimate from the interpolated visual itself (snapshots arrive at ~12 Hz)
	var moved_s := before.distance_to(global_position) / maxf(delta, 0.0001)
	_anim_speed = lerpf(_anim_speed, clampf(moved_s, 0.0, 8.0), clampf(delta * 9.0, 0.0, 1.0))
	_last_pos = target_pos
	if visual != null:
		visual.update_pose(_anim_speed, delta, target_crouch, false)
