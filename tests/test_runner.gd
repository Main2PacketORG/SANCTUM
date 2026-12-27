extends Node
## Headless test runner. Usage: godot --headless --path . res://tests/test_runner.tscn -- --case=mission

var main: Node
var failures: Array[String] = []
var case_name: String = "mission"


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--case="):
			case_name = a.substr(7)
	await get_tree().process_frame
	var ps := load("res://main.tscn") as PackedScene
	main = ps.instantiate()
	add_child(main)
	await get_tree().process_frame
	await get_tree().process_frame
	match case_name:
		"mission":
			await test_mission()
		"catch":
			await test_catch()
		"locker":
			await test_locker()
		"nav":
			await test_nav()
		"layout":
			test_layout()
		"stamina":
			await test_stamina()
		_:
			failures.append("unknown case " + case_name)
	_finish()


func check(cond: bool, msg: String) -> void:
	if cond:
		print("[PASS] " + msg)
	else:
		failures.append(msg)
		print("[FAIL] " + msg)


func _finish() -> void:
	if failures.is_empty():
		print("ALL TESTS PASSED (" + case_name + ")")
		get_tree().quit(0)
	else:
		print("FAILURES (" + case_name + "): " + str(failures))
		get_tree().quit(1)


func _items() -> Array:
	return main.world.get_node("Items").get_children()


func find_pickup(kind: String, nth: int = 0) -> PickupNode:
	var n := 0
	for c in _items():
		if c is PickupNode and (c as PickupNode).item_kind == kind:
			if n == nth:
				return c as PickupNode
			n += 1
	return null


func find_generator() -> GeneratorNode:
	for c in _items():
		if c is GeneratorNode:
			return c as GeneratorNode
	return null


func find_cabinet() -> PadlockCabinet:
	for c in _items():
		if c is PadlockCabinet:
			return c as PadlockCabinet
	return null


func find_panel() -> LockPanel:
	for c in _items():
		if c is LockPanel:
			return c as LockPanel
	return null


func wait_frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func mission_targets() -> Array:
	# [label, world_pos] pairs for every gameplay point that lives on the nav graph
	var out: Array = []
	out.append(["KEY_CADEADO_POS", HospitalData.KEY_CADEADO_POS])
	out.append(["CABINET_POS", HospitalData.CABINET_POS])
	out.append(["GENERATOR_POS", HospitalData.GENERATOR_POS])
	out.append(["LOCK_PANEL_POS", HospitalData.LOCK_PANEL_POS])
	out.append(["KEY_PORTAO_POS", HospitalData.KEY_PORTAO_POS])
	out.append(["GATE_POS", HospitalData.GATE_POS])
	out.append(["ENEMY_SPAWN", HospitalData.ENEMY_SPAWN])
	var li := 0
	for d in HospitalData.LOCKER_DEFS:
		out.append(["LOCKER_" + str(li), d["pos"]])
		li += 1
	var bi := 0
	for bp in HospitalData.BATTERY_POS:
		out.append(["BATTERY_" + str(bi), bp])
		bi += 1
	var ni := 0
	for note in HospitalData.NOTE_DEFS:
		out.append(["NOTE_" + str(ni), note["pos"]])
		ni += 1
	return out


func test_layout() -> void:
	var count: int = NavGraph.node_count()
	check(count > 3000, "nav graph node count > 3000 (" + str(count) + ")")
	var spawn: Vector3 = HospitalData.PLAYER_SPAWNS[0]["pos"]
	var spawn_snap: Vector3 = NavGraph.snap(spawn)
	check(spawn_snap.distance_to(spawn) < 3.5, "player spawn snaps close (d=" + str(snapped(spawn_snap.distance_to(spawn), 0.01)) + ")")
	var targets: Array = mission_targets()
	for it in targets:
		var label: String = str(it[0])
		var p: Vector3 = it[1]
		var sp: Vector3 = NavGraph.snap(p)
		var snap_d: float = sp.distance_to(p)
		check(snap_d < 3.5, label + " snaps close (d=" + str(snapped(snap_d, 0.01)) + ")")
		var path: PackedVector3Array = NavGraph.find_path(spawn, p)
		var end_d: float = 1e9
		if path.size() > 0:
			end_d = path[path.size() - 1].distance_to(sp)
		var ok: bool = path.size() >= 2 and end_d < 1.5
		check(ok, label + " reachable from spawn (points=" + str(path.size()) + ", end_d=" + str(snapped(end_d, 0.01)) + ")")
	var blood: Node = main.world.get_node_or_null("Blood")
	if blood != null:
		for ch in blood.get_children():
			if ch is MultiMeshInstance3D:
				var mm: MultiMesh = (ch as MultiMeshInstance3D).multimesh
				var cnt: int = mm.instance_count if mm != null else 0
				check(mm != null and cnt > 0, "blood multimesh " + str(ch.name) + " count=" + str(cnt))
	else:
		check(false, "blood multimesh built on first physics frame")
	for c in _items():
		if c is PickupNode:
			var pn := c as PickupNode
			var py: float = pn.global_position.y
			check(py > -0.4 and py < 2.2, pn.item_kind + " sits on surface (y=" + str(snapped(py, 0.01)) + ", x=" + str(snapped(pn.global_position.x, 0.1)) + ", z=" + str(snapped(pn.global_position.z, 0.1)) + ")")


func test_mission() -> void:
	main.start_solo()
	await wait_frames(3)
	check(GameState.mode == GameState.Mode.PLAYING, "solo starts in PLAYING")
	check(GameState.objective_index == 0, "objective starts at 0")
	main.enemy.simulate = false  # freeze enemy for deterministic mission test
	main.enemy.set_physics_process(false)

	# locked things before keys
	var cab := find_cabinet()
	check(cab != null, "cabinet exists")
	cab.apply_action("open_padlock", null)
	check(not GameState.has_flag("padlock_open"), "cabinet locked without key")
	var panel := find_panel()
	check(panel != null, "lock panel exists")
	panel.apply_action("unlock_panel", null)
	check(not panel.unlocked and not GameState.has_flag("manutencao_open"), "lock panel locked without key_manutencao")
	var gen := find_generator()
	check(gen != null, "generator exists")
	gen.apply_action("use_generator", null)
	check(not GameState.has_flag("generator_fuelled") and not GameState.has_flag("power_on"), "generator needs fusible")
	var gate := main.world.get_node("Gate") as GateNode
	check(gate != null, "gate exists")
	gate.apply_action("unlock_gate", null)
	check(not gate.is_open and not GameState.has_flag("gate_open"), "gate locked without key_portao")
	check(GameState.objective_index == 0, "objective stays at 0 after failed actions")

	check(GameState.has_flag("has_flashlight"), "player starts with flashlight")
	check(main.player.flashlight_on, "flashlight starts on")
	check(main.player.flashlight.visible and main.player.flashlight.light_energy > 0.0, "flashlight light is active")
	main.player._toggle_flashlight()
	check(not main.player.flashlight_on and not main.player.flashlight.visible, "flashlight toggles off")
	main.player._toggle_flashlight()
	check(main.player.flashlight_on and main.player.flashlight.visible, "flashlight toggles back on")

	var key1 := find_pickup("key_cadeado")
	check(key1 != null, "key_cadeado pickup exists")
	key1.apply_action("pickup", null)
	check(GameState.has_flag("key_cadeado"), "key_cadeado picked")
	check(GameState.objective_index == 1, "objective advanced to 1")

	cab.apply_action("open_padlock", null)
	check(GameState.has_flag("padlock_open"), "cabinet opened")
	check(GameState.has_flag("key_manutencao"), "got key_manutencao")
	check(GameState.has_flag("fusivel"), "got fusivel")
	check(cab.opened, "cabinet visual opened")
	check(GameState.objective_index == 2, "objective advanced to 2")

	panel.apply_action("unlock_panel", null)
	check(panel.unlocked and GameState.has_flag("manutencao_open"), "lock panel unlocked")
	check(GameState.objective_index == 3, "objective advanced to 3")

	gen.apply_action("use_generator", null)
	check(GameState.has_flag("generator_fuelled") and not GameState.has_flag("power_on"), "fusible installed")
	check(GameState.objective_index == 3, "objective waits for power_on")
	gen.apply_action("use_generator", null)
	check(GameState.has_flag("power_on"), "power is on")
	check(GameState.objective_index == 4, "objective advanced to 4")

	var key2 := find_pickup("key_portao")
	check(key2 != null, "key_portao pickup exists")
	key2.apply_action("pickup", null)
	check(GameState.has_flag("key_portao"), "key_portao picked")
	check(GameState.objective_index == 5, "objective advanced to 5")

	gate.apply_action("unlock_gate", null)
	check(gate.is_open and GameState.has_flag("gate_open"), "gate opened")
	check(GameState.objective_index == 6, "objective advanced to 6")
	await get_tree().create_timer(2.2).timeout
	check(gate._open_t > 0.9, "gate slid open visually (open_t=" + str(snapped(gate._open_t, 0.01)) + ")")

	# exit trigger
	var win_center: Vector3 = (HospitalData.WIN_MIN + HospitalData.WIN_MAX) * 0.5
	main.player.global_position = win_center
	await wait_frames(4)
	main._check_win()
	check(GameState.mode == GameState.Mode.WON, "escaping through gate wins (mode=" + str(GameState.mode) + ")")

	# battery pickup local
	var bat := find_pickup("battery")
	check(bat != null, "battery exists")
	main.player.battery = 30.0
	bat._local_pickup(main.player)
	check(main.player.battery > 60.0, "battery refills (battery=" + str(snapped(main.player.battery, 0.1)) + ")")
	# locker enter/exit
	var locker := main.world.get_node("Lockers").get_child(0) as LockerNode
	main.player.enter_locker(locker)
	check(main.player.hidden, "player hidden in locker")
	main.player.exit_locker()
	check(not main.player.hidden, "player left locker")


func test_catch() -> void:
	main.start_solo()
	await wait_frames(3)
	var spawn: Vector3 = NavGraph.snap(Vector3(-30.0, -0.10, 5.0))
	main.player.global_position = spawn
	main.enemy.global_position = spawn + Vector3(1.0, 0.0, 0.0)
	main.enemy.velocity = Vector3.ZERO
	main.enemy.path_pts = PackedVector3Array()
	main.enemy.last_known = spawn
	main.enemy.state = Enemy.State.CHASE
	await wait_frames(20)
	check(GameState.mode == GameState.Mode.DEAD, "enemy catch triggers DEAD (mode=" + str(GameState.mode) + ")")


func test_locker() -> void:
	main.start_solo()
	await wait_frames(3)
	var locker := main.world.get_node("Lockers").get_child(0) as LockerNode
	check(locker != null, "locker exists")
	main.player.global_position = locker.global_position
	main.player.enter_locker(locker)
	check(main.player.hidden, "player hidden in locker")
	main.enemy.global_position = locker.global_position + Vector3(0.9, 0.0, 0.2)
	main.enemy.velocity = Vector3.ZERO
	main.enemy.last_known = main.player.global_position
	main.enemy.state = Enemy.State.CHASE
	await wait_frames(30)
	check(GameState.mode == GameState.Mode.PLAYING, "hidden player is not caught (mode=" + str(GameState.mode) + ")")
	# leave the locker; place enemy right next to the exit spot so the catch is deterministic
	main.player.exit_locker()
	check(not main.player.hidden, "player left locker")
	var exit_pos: Vector3 = main.player.global_position
	main.enemy.global_position = exit_pos + Vector3(0.9, 0.0, 0.0)
	main.enemy.velocity = Vector3.ZERO
	main.enemy.path_pts = PackedVector3Array()
	main.enemy.last_known = exit_pos
	main.enemy.state = Enemy.State.CHASE
	await wait_frames(40)
	check(GameState.mode == GameState.Mode.DEAD, "leaving locker gets caught (mode=" + str(GameState.mode) + ")")


func test_nav() -> void:
	main.start_solo()
	await wait_frames(5)
	var from: Vector3 = NavGraph.snap(HospitalData.ENEMY_SPAWN)
	var targets: Array = mission_targets()
	for it in targets:
		var label: String = str(it[0])
		var t: Vector3 = it[1]
		var snap_t: Vector3 = NavGraph.snap(t)
		var path: PackedVector3Array = NavGraph.find_path(from, t)
		var end_d: float = 1e9
		if path.size() > 0:
			end_d = path[path.size() - 1].distance_to(snap_t)
		var ok: bool = path.size() >= 2 and end_d < 1.5
		check(ok, "path from enemy spawn to " + label + " (points=" + str(path.size()) + ", end_d=" + str(snapped(end_d, 0.01)) + ")")
	# enemy follows an investigate path along the west corridor
	main.player.global_position = NavGraph.snap(Vector3(-64.0, -0.10, 5.0))  # far away, out of sight
	var start_pos: Vector3 = NavGraph.snap(Vector3(-18.0, -0.10, 5.0)) + Vector3(0.0, 0.05, 0.0)
	var dest: Vector3 = NavGraph.snap(start_pos + Vector3(-10.0, 0.0, 0.0))
	var dest_d: float = start_pos.distance_to(dest)
	check(dest_d > 8.0 and dest_d < 12.0, "investigate target ~10 m away (d=" + str(snapped(dest_d, 0.01)) + ")")
	var test_path: PackedVector3Array = NavGraph.find_path(start_pos, dest)
	check(test_path.size() >= 2, "investigate path exists (points=" + str(test_path.size()) + ")")
	main.enemy.global_position = start_pos
	main.enemy.velocity = Vector3.ZERO
	main.enemy.path_pts = PackedVector3Array()
	main.enemy.last_known = dest
	main.enemy.state = Enemy.State.INVESTIGATE
	main.enemy.state_time = 0.0
	main.enemy._stuck_time = 0.0
	main.enemy._set_destination(dest)
	await wait_frames(120)
	var moved: float = start_pos.distance_to(main.enemy.global_position)
	check(moved > 2.0, "enemy follows nav path (moved=" + str(snapped(moved, 0.01)) + " m)")
	check(main.enemy.state == Enemy.State.INVESTIGATE, "enemy stayed in INVESTIGATE (state=" + str(main.enemy.state) + ")")
	check(GameState.mode == GameState.Mode.PLAYING, "enemy did not catch player during nav run (mode=" + str(GameState.mode) + ")")


func test_stamina() -> void:
	main.start_solo()
	await wait_frames(3)
	var p: Player = main.player
	check(is_equal_approx(p.stamina, Player.STAMINA_MAX), "stamina starts full")
	p.stamina = 10.0
	Input.action_press("move_forward")
	Input.action_press("sprint")
	await wait_frames(20)
	check(p.sprinting, "sprint active while stamina remains")
	for i in 200:
		await wait_frames(1)
		if p.stamina <= 0.001:
			break
	Input.action_release("sprint")
	Input.action_release("move_forward")
	check(p.stamina <= 0.01 and p.stamina_locked, "sprint drains stamina to zero and locks")
	var low: float = p.stamina
	await wait_frames(10)
	check(p.stamina <= low + 0.01, "stamina regen waits for delay")
	await wait_frames(160)
	check(p.stamina > low + 4.0, "stamina recovers slowly after delay (=" + str(snapped(p.stamina, 0.1)) + ")")
	check(p.stamina < 25.0, "recovery is slow, still below lock threshold (=" + str(snapped(p.stamina, 0.1)) + ")")
	p.stamina = 24.0
	await wait_frames(20)
	check(not p.stamina_locked, "stamina unlocks after threshold")


func _on_physics_frame_nop() -> void:
	pass
