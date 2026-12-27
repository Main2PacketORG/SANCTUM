extends SceneTree
## Adds an editor-visible, editable "Gameplay" holder to a map scene.
## Runtime reads these nodes via GameplayLayout (metadata/kind + transform).
##
## Usage:
##   godot --headless --path <project> --script res://tools/_add_gameplay.gd
##   godot --headless --path <project> --script res://tools/_add_gameplay.gd -- --out=res://scenes/copy.tscn
##
## Idempotent: an existing root/Gameplay holder is replaced. Never runs on a
## scene that is open with unsaved changes in the editor - save/close first.

const DEFAULT_OUT := "res://scenes/map_editor.tscn"
const GATE_HEIGHT := 2.55


func _initialize() -> void:
	var target := DEFAULT_OUT
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			var v := a.substr(6).strip_edges()
			if v != "":
				target = v
	quit(_run(target))


func _run(target: String) -> int:
	var src := load(target) as PackedScene
	if src == null:
		push_error("_add_gameplay: could not load " + target)
		return 1
	var root := src.instantiate() as Node3D
	if root == null:
		push_error("_add_gameplay: root of " + target + " is not a Node3D")
		return 1
	var old := root.get_node_or_null("Gameplay")
	if old != null:
		root.remove_child(old)
		old.free()
	var gp := Node3D.new()
	gp.name = "Gameplay"
	root.add_child(gp)
	gp.owner = root

	_add_generator(gp, root)
	_add_cabinet(gp, root)
	_add_panel(gp, root)
	_add_lockers(gp, root)
	_add_gate(gp, root)

	var out_ps := PackedScene.new()
	var perr := out_ps.pack(root)
	if perr != OK:
		push_error("_add_gameplay: pack failed (%d)" % perr)
		root.free()
		return 1
	var old_uid := _uid_token(_first_line(target))
	var serr := ResourceSaver.save(out_ps, target)
	root.free()
	if serr != OK:
		push_error("_add_gameplay: save failed (%d) -> %s" % [serr, target])
		return 1
	_restore_header_uid(target, old_uid)
	print("gameplay added: generator,cabinet,panel,gate,lockers=%d out=%s" % [HospitalData.LOCKER_DEFS.size(), target])
	return 0


## Keeps the scene's existing header uid so references to the scene stay valid
## (ResourceSaver in --script runs writes a fresh header without it).
func _uid_token(header: String) -> String:
	var a := header.find("uid=\"")
	if a < 0:
		return ""
	var b := header.find("\"", a + 5)
	if b < 0:
		return ""
	return header.substr(a, b - a + 1)


func _first_line(path: String) -> String:
	if not FileAccess.file_exists(path):
		return ""
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return ""
	var line := f.get_line()
	f.close()
	return line


func _restore_header_uid(path: String, uid_token: String) -> void:
	if uid_token == "":
		return
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return
	var txt := f.get_as_text()
	f.close()
	var nl := txt.find("\n")
	var head: String = txt.substr(0, nl) if nl >= 0 else txt
	if head.find("uid=\"") >= 0:
		return
	var close := head.rfind("]")
	if close < 0:
		return
	head = head.substr(0, close) + " " + uid_token + head.substr(close)
	var body: String = txt.substr(nl) if nl >= 0 else ""
	var w := FileAccess.open(path, FileAccess.WRITE)
	if w == null:
		return
	w.store_string(head + body)
	w.close()


# --- Holders ----------------------------------------------------------------

func _holder(parent: Node3D, root: Node, node_name: String, kind: String, pos: Vector3, yaw: float) -> Node3D:
	var h := Node3D.new()
	h.name = node_name
	h.set_meta("kind", kind)
	h.position = pos
	h.rotation_degrees = Vector3(0.0, yaw, 0.0)
	parent.add_child(h)
	h.owner = root
	return h


## Sets owner=root on created descendants so they are saved by PackedScene.pack.
## Recursion stops at instanced-scene roots (GLB/PackedScene instances): they
## are packed as a compact instance reference, not baked as editable children.
func _own(n: Node, root: Node) -> void:
	if n == root:
		return
	n.owner = root
	if n.scene_file_path != "":
		return
	for c in n.get_children():
		_own(c, root)


# --- Objects ----------------------------------------------------------------

func _add_generator(gp: Node3D, root: Node) -> void:
	var h := _holder(gp, root, "Generator", "generator", HospitalData.GENERATOR_POS, HospitalData.GENERATOR_YAW)
	var model := PropLib.add_model(h, "sketchfab/generator", Vector3.ZERO, 180.0, 1.55)
	if model == null:
		_box(h, "FallbackBody", Vector3(1.0, 1.4, 0.7), Vector3(0, 0.7, 0), _mat(Color(0.35, 0.38, 0.3), 0.6, 0.4))
	_own(h, root)


func _add_cabinet(gp: Node3D, root: Node) -> void:
	var h := _holder(gp, root, "PadlockCabinet", "padlock_cabinet", HospitalData.CABINET_POS, HospitalData.CABINET_YAW)
	var white := _mat(Color(0.78, 0.8, 0.77), 0.55, 0.3)
	var dark := _mat(Color(0.1, 0.11, 0.12), 0.5, 0.4)
	var metal := _mat(Color(0.38, 0.42, 0.43), 0.5, 0.65)
	var glass := _glass(Color(0.55, 0.68, 0.7, 0.55))
	var green := _emissive(Color(0.15, 0.8, 0.35), 1.2)
	var gold := _mat(Color(0.85, 0.65, 0.2), 0.3, 0.85)
	# body
	_box(h, "Body", Vector3(0.96, 1.9, 0.42), Vector3(0, 0.96, -0.04), white)
	# glass doors
	_box(h, "DoorL", Vector3(0.46, 1.86, 0.045), Vector3(-0.235, 0.96, 0.19), glass)
	_box(h, "DoorR", Vector3(0.46, 1.86, 0.045), Vector3(0.235, 0.96, 0.19), glass)
	# handles
	_box(h, "HandleL", Vector3(0.035, 0.22, 0.05), Vector3(-0.07, 0.96, 0.23), dark)
	_box(h, "HandleR", Vector3(0.035, 0.22, 0.05), Vector3(0.07, 0.96, 0.23), dark)
	# green cross sign
	_box(h, "CrossH", Vector3(0.26, 0.09, 0.02), Vector3(0, 1.98, 0.19), green)
	_box(h, "CrossV", Vector3(0.09, 0.26, 0.02), Vector3(0, 1.98, 0.19), green)
	# padlock + shackle
	_box(h, "Padlock", Vector3(0.14, 0.15, 0.06), Vector3(0, 0.98, 0.25), gold)
	_box(h, "Shackle", Vector3(0.1, 0.14, 0.035), Vector3(0, 1.105, 0.25), metal)
	_own(h, root)


func _add_panel(gp: Node3D, root: Node) -> void:
	var h := _holder(gp, root, "LockPanel", "lock_panel", HospitalData.LOCK_PANEL_POS, HospitalData.LOCK_PANEL_YAW)
	var model := PropLib.add_model(h, "sketchfab/electrical_panel", Vector3(0.0, 0.86, 0.06), 90.0, 0.84)
	if model == null:
		_box(h, "FallbackBody", Vector3(0.58, 0.82, 0.14), Vector3(0, 1.25, 0), _mat(Color(0.32, 0.34, 0.36), 0.5, 0.5))
	var plate := _mat(Color(0.95, 0.82, 0.2), 0.4, 0.3)
	var dark := _mat(Color(0.08, 0.09, 0.1), 0.5, 0.4)
	var led := _emissive(Color(1.0, 0.15, 0.1), 1.2)
	_box(h, "Plate", Vector3(0.3, 0.12, 0.02), Vector3(0, 1.52, 0.36), plate)
	_box(h, "Keyhole", Vector3(0.08, 0.08, 0.04), Vector3(0, 1.26, 0.36), dark)
	_box(h, "Led", Vector3(0.09, 0.04, 0.03), Vector3(0, 1.12, 0.36), led)
	_own(h, root)


func _add_lockers(gp: Node3D, root: Node) -> void:
	var metal := _mat(Color(0.24, 0.3, 0.3), 0.45, 0.7)
	var door_mat := _mat(Color(0.19, 0.24, 0.24), 0.5, 0.65)
	var dark := _mat(Color(0.07, 0.08, 0.09), 0.5, 0.5)
	for i in HospitalData.LOCKER_DEFS.size():
		var d: Dictionary = HospitalData.LOCKER_DEFS[i]
		var pos: Vector3 = d["pos"]
		var h := _holder(gp, root, "Locker%d" % i, "locker", pos, float(d.get("yaw", 0.0)))
		_box(h, "Body", Vector3(0.72, 2.0, 0.58), Vector3(0, 1.0, 0), metal)
		_box(h, "Door", Vector3(0.66, 1.9, 0.02), Vector3(0, 1.0, 0.3), door_mat)
		var sy := 0
		for y in [1.37, 1.50, 1.70, 1.83]:
			_box(h, "Slat%d" % sy, Vector3(0.56, 0.028, 0.036), Vector3(0, float(y), 0.305), dark)
			sy += 1
		_own(h, root)


func _add_gate(gp: Node3D, root: Node) -> void:
	var h := _holder(gp, root, "Gate", "gate", HospitalData.GATE_POS, 0.0)
	var width: float = HospitalData.GATE_WIDTH
	var height := GATE_HEIGHT
	var half := width * 0.5
	var steel := _mat(Color(0.16, 0.17, 0.18), 0.45, 0.85)
	var rust := _mat(Color(0.3, 0.23, 0.18), 0.75, 0.5)
	var sign_mat := _emissive(Color(0.9, 0.12, 0.08), 1.2)
	# frame: two posts + top bar
	for side in [-1, 1]:
		_box(h, "Post%s" % ("L" if side < 0 else "R"), Vector3(0.35, height + 0.2, 0.35), Vector3(0, (height + 0.2) * 0.5, side * (half + 0.12)), steel)
	_box(h, "TopBar", Vector3(0.35, 0.35, width + 0.6), Vector3(0, height + 0.1, 0), steel)
	# two gate panels + horizontal bars
	for side in [-1, 1]:
		var tag: String = "L" if side < 0 else "R"
		var zc: float = side * half * 0.5
		_box(h, "Panel" + tag, Vector3(0.10, height, half - 0.02), Vector3(0, height * 0.5, zc), rust)
		for i in 4:
			_box(h, "Bar%s%d" % [tag, i], Vector3(0.16, 0.09, half - 0.04), Vector3(0, 0.35 + i * 0.62, zc), steel)
	# red warning sign
	_box(h, "Sign", Vector3(0.06, 0.3, 0.9), Vector3(-0.2, 1.85, 0), sign_mat)
	_own(h, root)


# --- Build helpers ----------------------------------------------------------

func _box(parent: Node3D, node_name: String, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi


func _mat(color: Color, roughness: float = 0.6, metallic: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	m.metallic = metallic
	return m


func _glass(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 0.15
	m.metallic = 0.2
	return m


func _emissive(color: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m
