class_name CharacterVisual
extends Node3D
## Realistic Security Guard model (Mixamo rig): native idle animation + procedural walk/run.

const CHAR_SCENE := "res://assets/models/characters/security_guard.glb"

const WANTED := ["Hips", "Spine", "Spine2", "Head", "LeftArm", "RightArm", "LeftForeArm", "RightForeArm",
	"LeftUpLeg", "RightUpLeg", "LeftLeg", "RightLeg", "LeftShoulder", "RightShoulder"]

var fit: Node3D
var inst: Node3D
var skeleton: Skeleton3D
var anim_player: AnimationPlayer
var bones: Dictionary = {}        # short name -> bone index
var parent_global: Dictionary = {} # short name -> parent global rotation (model space, base pose)
var base_quat: Dictionary = {}    # bone index -> Quaternion local (idle pose)
var walk_phase: float = 0.0
var _built: bool = false
var _time: float = 0.0
var _has_idle_anim: bool = false
var _idle_playing: bool = false


func build(with_torch: bool = false, with_label: bool = false, label_text: String = "") -> void:
	_built = true
	fit = Node3D.new()
	fit.name = "Fit"
	add_child(fit)
	var ps := load(CHAR_SCENE) as PackedScene
	if ps != null:
		inst = ps.instantiate() as Node3D
		# skinned Mixamo rig: natural human scale, origin at feet.
		# (never auto-fit via AABB: MeshInstance AABB ignores skinning)
		fit.add_child(inst)
		fit.rotation.y = PI
		fit.scale = Vector3(0.88, 0.88, 0.88)
		skeleton = inst.find_child("Skeleton3D", true, false) as Skeleton3D
		if skeleton != null:
			_collect_bones()
			_capture_idle_pose()
			_compute_parent_globals()
			_apply_base_pose()
		else:
			push_warning("CharacterVisual: Skeleton3D not found")
		anim_player = inst.find_child("AnimationPlayer", true, false) as AnimationPlayer
		if anim_player != null and anim_player.has_animation("idle"):
			var idle_anim := anim_player.get_animation("idle")
			if idle_anim != null:
				idle_anim.loop_mode = Animation.LOOP_LINEAR
			anim_player.play("idle")
			_idle_playing = true
			_has_idle_anim = true
		elif anim_player != null:
			anim_player.stop()
			anim_player.playback_active = false
	else:
		push_warning("CharacterVisual: security_guard.glb missing")
	if with_torch:
		var torch := SpotLight3D.new()
		torch.name = "HandTorch"
		torch.position = Vector3(0.25, 1.13, -0.31)
		torch.rotation_degrees = Vector3(-4.0, 0.0, 0.0)
		torch.light_color = Color(1.0, 0.93, 0.80)
		torch.light_energy = 3.0
		torch.spot_range = 15.0
		torch.spot_angle = 25.0
		torch.shadow_enabled = false
		torch.visible = false
		add_child(torch)
	if with_label:
		var lbl := Label3D.new()
		lbl.name = "NameLabel"
		lbl.text = label_text
		lbl.position = Vector3(0, 1.86, 0)
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.font_size = 42
		lbl.pixel_size = 0.0035
		lbl.modulate = Color(0.92, 0.9, 0.84)
		lbl.outline_size = 10
		lbl.outline_modulate = Color(0.02, 0.02, 0.02)
		add_child(lbl)


func _collect_bones() -> void:
	var count := skeleton.get_bone_count()
	for w in WANTED:
		var prefix := "mixamorig_" + str(w) + "_"
		for i in count:
			if skeleton.get_bone_name(i).begins_with(prefix):
				bones[w] = i
				break


func _capture_idle_pose() -> void:
	for i in skeleton.get_bone_count():
		base_quat[i] = skeleton.get_bone_rest(i).basis.get_rotation_quaternion()
	var ap := inst.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if ap == null or not ap.has_animation("idle"):
		return
	var anim := ap.get_animation("idle")
	for t in anim.get_track_count():
		if anim.track_get_type(t) != Animation.TYPE_ROTATION_3D or anim.track_get_key_count(t) == 0:
			continue
		var path := str(anim.track_get_path(t))
		var colon := path.rfind(":")
		if colon < 0:
			continue
		var bname := path.substr(colon + 1)
		for i in skeleton.get_bone_count():
			if skeleton.get_bone_name(i) == bname:
				base_quat[i] = anim.track_get_key_value(t, 0)
				break


func _compute_parent_globals() -> void:
	# model-space global rotation of every bone's parent in the base pose
	var g: Dictionary = {}
	for i in skeleton.get_bone_count():
		var p := skeleton.get_bone_parent(i)
		var q: Quaternion = base_quat[i]
		g[i] = (g[p] * q) if p >= 0 else q
	for w in WANTED:
		if bones.has(w):
			var idx: int = bones[w]
			var p := skeleton.get_bone_parent(idx)
			parent_global[w] = g[p] if p >= 0 else Quaternion.IDENTITY


func _apply_base_pose() -> void:
	for i in base_quat.keys():
		skeleton.set_bone_pose_rotation(i, base_quat[i])


func set_torch(v: bool) -> void:
	var t := get_node_or_null("HandTorch") as SpotLight3D
	if t != null:
		t.visible = v


func get_torch() -> SpotLight3D:
	return get_node_or_null("HandTorch") as SpotLight3D


func set_name_text(t: String) -> void:
	var lbl := get_node_or_null("NameLabel") as Label3D
	if lbl != null:
		lbl.text = t


func update_pose(speed: float, delta: float, crouch: bool = false, hidden: bool = false) -> void:
	visible = not hidden
	if not _built:
		return
	_time += delta
	var fit_y := -0.32 if crouch else 0.0
	if fit != null:
		fit.position.y = lerpf(fit.position.y, fit_y, clampf(delta * 10.0, 0.0, 1.0))
	var walking := speed > 0.3
	if not walking and not crouch and _has_idle_anim and anim_player != null:
		# native 8s Mixamo idle clip (breathing / weight shift)
		if not _idle_playing or anim_player.current_animation != "idle" or not anim_player.is_playing():
			anim_player.play("idle")
			_idle_playing = true
		anim_player.speed_scale = 1.0
		return
	if _idle_playing and anim_player != null:
		anim_player.stop()
		_idle_playing = false
	if skeleton != null:
		_apply_base_pose()
	if walking:
		walk_phase += delta * clampf(speed * 2.15, 4.0, 12.0)
	var amt := clampf(speed / 3.5, 0.0, 1.15) if walking else 0.0
	var ck := 1.0 if crouch else 0.0

	var s := sin(walk_phase)
	var c := cos(walk_phase)
	# legs: negative X swings a limb forward (+Z model space)
	_pose_axis("LeftUpLeg", -s * 0.55 * amt - 0.55 * ck, 0.0)
	_pose_axis("RightUpLeg", s * 0.55 * amt - 0.55 * ck, 0.0)
	_pose_axis("LeftLeg", maxf(0.0, c) * 0.85 * amt + 1.05 * ck, 0.0)
	_pose_axis("RightLeg", maxf(0.0, -c) * 0.85 * amt + 1.05 * ck, 0.0)
	# arms: left swings opposite to left leg; right keeps the flashlight forward
	_pose_axis("LeftArm", s * 0.42 * amt, 0.0)
	_pose_axis("LeftForeArm", -0.22 - maxf(0.0, -s) * 0.35 * amt, 0.0)
	_pose_axis("RightArm", -0.32 - s * 0.10 * amt, 0.0)
	_pose_axis("RightForeArm", -0.88, 0.0)
	# torso / head
	_pose_axis("Spine", -0.04 - 0.02 * amt - 0.12 * ck, -s * 0.04 * amt)
	_pose_axis("Spine2", -0.02 + sin(_time * 1.5) * 0.012, 0.0)
	_pose_axis("Head", 0.05 + 0.02 * amt, s * 0.025 * amt)
	_pose_axis("Hips", 0.0, s * 0.045 * amt)


func _pose_axis(bname: String, x_angle: float, z_angle: float) -> void:
	if skeleton == null or not bones.has(bname):
		return
	var idx: int = bones[bname]
	var base: Quaternion = base_quat.get(idx, Quaternion.IDENTITY)
	var gp: Quaternion = parent_global.get(bname, Quaternion.IDENTITY)
	var d_model := Quaternion(Vector3.BACK, z_angle) * Quaternion(Vector3.RIGHT, x_angle)
	var d_local := gp.inverse() * d_model * gp
	skeleton.set_bone_pose_rotation(idx, d_local * base)
