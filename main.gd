extends Node
## SANCTUM - Backrooms: você não deveria estar aqui. Entry point, game flow, cameras, co-op glue.

const POSTFX_SHADER := "res://scripts/fx/post_process.gdshader"
const CHAR_SCENE := "res://assets/models/characters/security_guard.glb"
const PLAYER_SCRIPT := "res://scripts/player/player.gd"
const UI_SCRIPT := "res://scripts/ui/ui_root.gd"
const MENU_CAM_BASE := Vector3(-14.6, 0.85, 5.25)
const MENU_CAM_YAW := -90.0

var world: Node3D
var enemy: Enemy
var player: Player
var ui: CanvasLayer
var postfx_mat: ShaderMaterial
var menu_guard: CharacterVisual
var menu_cam: Camera3D
var menu_stage: Node3D
var env: WorldEnvironment
var remotes: Dictionary = {}
var net_ui_ready: bool = false
var _menu_t: float = 0.0
var _danger: float = 0.0
var _flash: float = 0.0
var _red_flash: float = 0.0
var _hidden_dark: float = 0.0
var _sting_timer: float = 12.0
var _room_timer: float = 0.0
var _is_coop_paused: bool = false
var _rng: RandomNumberGenerator
var _debug_frames: int = 0


func _ready() -> void:
	name = "Main"
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng = RandomNumberGenerator.new()
	_rng.seed = 130013
	_setup_environment()
	_build_postfx()
	Settings.settings_changed.connect(_apply_graphics_settings)
	_apply_graphics_settings()
	world = HospitalMap.build(self)
	_apply_world_quality(Settings.quality_settings())
	_build_menu_stage()
	enemy = Enemy.new()
	add_child(enemy)
	enemy.simulate = true
	_build_ui()
	_connect_net()
	GameState.power_changed.connect(_on_power_changed)
	GameState.mode_changed.connect(_on_mode_changed)
	AudioManager.start_ambience()
	GameState.set_mode(GameState.Mode.MENU)
	_setup_menu_camera()
	_check_cli()


var _shot_path: String = ""
var _shot_at: int = 120
var _frame_count: int = 0
var _auto_walk: bool = false
var _enemy_shot: bool = false
var _enemy_placed: bool = false
var _has_tp: bool = false
var _tp: Vector3 = Vector3.ZERO
var _tp_yaw: float = -90.0


func _check_cli() -> void:
	var args := OS.get_cmdline_user_args()
	var mode := ""
	for a in args:
		if a.begins_with("--shot="):
			_shot_path = a.substr(7)
		elif a.begins_with("--shot-at="):
			_shot_at = int(a.substr(10))
		elif a.begins_with("--tp="):
			var parts := a.substr(5).split(",")
			if parts.size() == 3:
				_tp = Vector3(float(parts[0]), float(parts[1]), float(parts[2]))
				_has_tp = true
		elif a.begins_with("--yaw="):
			_tp_yaw = float(a.substr(6))
		elif a == "--autostart":
			mode = "solo"
		elif a == "--walk":
			_auto_walk = true
		elif a == "--enemyshot":
			_enemy_shot = true
		elif a == "--host":
			mode = "host"
		elif a.begins_with("--join="):
			mode = "join:" + a.substr(7)
	if mode == "solo":
		start_solo.call_deferred()
	elif mode == "host":
		NetManager.host_game("Host", 7777)
		begin_coop_match.call_deferred()
	elif mode.begins_with("join:"):
		NetManager.join_game(mode.substr(5), "Cliente", 7777)


func _setup_environment() -> void:
	env = WorldEnvironment.new()
	env.name = "Env"
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.004, 0.004, 0.004)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.14, 0.11, 0.055)
	e.ambient_light_energy = 0.0045
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.tonemap_exposure = 0.84
	e.glow_enabled = true
	e.glow_intensity = 0.3
	e.glow_bloom = 0.05
	e.glow_hdr_threshold = 1.0
	e.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	e.fog_enabled = true
	e.fog_light_color = Color(0.032, 0.027, 0.011)
	e.fog_light_energy = 0.18
	e.fog_density = 0.05
	e.fog_sky_affect = 0.0
	e.volumetric_fog_enabled = false
	e.volumetric_fog_density = 0.06
	e.volumetric_fog_albedo = Color(0.2, 0.16, 0.08)
	e.volumetric_fog_emission = Color(0.004, 0.003, 0.001)
	e.volumetric_fog_emission_energy = 0.12
	e.volumetric_fog_length = 24.0
	e.volumetric_fog_detail_spread = 1.6
	e.volumetric_fog_ambient_inject = 0.03
	e.ssao_enabled = true
	e.ssao_radius = 1.0
	e.ssao_intensity = 2.2
	e.ssil_enabled = false
	e.adjustment_enabled = true
	e.adjustment_contrast = 1.22
	e.adjustment_saturation = 0.76
	e.adjustment_brightness = 0.78
	env.environment = e
	add_child(env)


func _build_postfx() -> void:
	var layer := CanvasLayer.new()
	layer.name = "PostFX"
	layer.layer = 1
	add_child(layer)
	var rect := ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	postfx_mat = ShaderMaterial.new()
	postfx_mat.shader = load(POSTFX_SHADER) as Shader
	postfx_mat.set_shader_parameter("danger", 0.0)
	rect.material = postfx_mat
	layer.add_child(rect)


func _build_ui() -> void:
	ui = CanvasLayer.new()
	ui.name = "UI"
	ui.set_script(load(UI_SCRIPT))
	add_child(ui)
	ui.solo_requested.connect(_on_ui_solo)
	ui.open_host_requested.connect(func(): ui.open_coop_host(NetManager.list_ips()))
	ui.open_join_requested.connect(func(): ui.open_coop_join())
	ui.host_start_requested.connect(_on_ui_host_start)
	ui.join_submitted.connect(_on_ui_join)
	ui.coop_cancel_requested.connect(_on_ui_coop_cancel)
	ui.start_match_requested.connect(func(): NetManager.start_match())
	ui.resume_requested.connect(_toggle_pause)
	ui.restart_requested.connect(_on_ui_restart)
	ui.menu_requested.connect(_on_ui_menu)
	ui.quit_requested.connect(func(): get_tree().quit())


func _build_menu_stage() -> void:
	menu_stage = Node3D.new()
	menu_stage.name = "MenuStage"
	add_child(menu_stage)
	menu_cam = Camera3D.new()
	menu_cam.name = "MenuCamera"
	menu_cam.fov = 64.0
	menu_cam.near = 0.05
	menu_cam.far = 120.0
	menu_cam.position = MENU_CAM_BASE
	menu_cam.rotation_degrees = Vector3(-2.0, MENU_CAM_YAW, 0.0)
	menu_stage.add_child(menu_cam)
	# Guard standing in the east corridor, back turned, flashlight pointed down the hall
	var holder := Node3D.new()
	holder.name = "MenuGuard"
	holder.position = Vector3(-10.4, -0.10, 5.25)
	holder.rotation_degrees = Vector3(0.0, MENU_CAM_YAW, 0.0)
	menu_stage.add_child(holder)
	var vis := CharacterVisual.new()
	vis.name = "Guard"
	holder.add_child(vis)
	vis.build(true, false, "")
	vis.set_torch(true)
	vis.update_pose(0.0, 0.0)
	menu_guard = vis
	var torch := vis.get_torch()
	if torch != null:
		torch.position = Vector3(0.25, 1.13, -0.31)
		torch.rotation_degrees = Vector3(-3.0, -2.0, 0.0)
		torch.light_color = Color(1.0, 0.9, 0.74)
		torch.light_energy = 4.0
		torch.spot_range = 17.0
		torch.spot_angle = 24.0
		torch.spot_attenuation = 1.2
		torch.shadow_enabled = bool(Settings.quality_settings()["flashlight_shadow"])
	# faint red fill near camera for silhouette + sickly yellow fill around the corridor
	var fill := OmniLight3D.new()
	fill.light_color = Color(0.85, 0.14, 0.08)
	fill.light_energy = 0.4
	fill.omni_range = 6.0
	fill.position = MENU_CAM_BASE + Vector3(-0.9, 0.7, 0.0)
	menu_stage.add_child(fill)
	var warm := OmniLight3D.new()
	warm.light_color = Color(1.0, 0.76, 0.4)
	warm.light_energy = 0.55
	warm.omni_range = 8.5
	warm.position = Vector3(-7.5, 2.25, 5.25)
	menu_stage.add_child(warm)


func _setup_menu_camera() -> void:
	if menu_cam != null:
		menu_cam.current = true
	if menu_stage != null:
		menu_stage.visible = true


func _connect_net() -> void:
	NetManager.lobby_updated.connect(_on_lobby_updated)
	NetManager.connection_succeeded.connect(_on_net_connected)
	NetManager.connection_failed.connect(_on_net_failed)
	NetManager.match_started.connect(_on_match_started)
	NetManager.snapshot_received.connect(_on_snapshot)
	NetManager.session_ended.connect(_on_session_ended)
	NetManager.peer_left.connect(_on_peer_left)
	NetManager.game_over_received.connect(_on_game_over_received)
	NetManager.win_received.connect(_on_win_received)
	NetManager.fx_received.connect(_on_fx_received)


# --- Menu / co-op UI callbacks -------------------------------------------

func _on_ui_solo() -> void:
	AudioManager.play_2d("ui_start", -3.0)
	start_solo()


func _on_ui_host_start(pname: String) -> void:
	var err := NetManager.host_game(pname, NetManager.DEFAULT_PORT)
	if err != OK:
		ui.set_coop_status("Não foi possível abrir a sala (porta 7777 em uso?).", Color(0.95, 0.3, 0.25))
		return
	ui.set_lobby(NetManager.players, true)


func _on_ui_join(ip: String, pname: String) -> void:
	var err := NetManager.join_game(ip, pname, NetManager.DEFAULT_PORT)
	if err != OK:
		ui.set_coop_status("Falha ao iniciar conexão. Verifique o IP.", Color(0.95, 0.3, 0.25))
		return
	ui.set_coop_status("Conectando a " + ip + ":7777 ...", Color(0.95, 0.76, 0.32))


func _on_ui_coop_cancel() -> void:
	NetManager.close()


func _on_ui_restart() -> void:
	if NetManager.active:
		_on_ui_menu()
		return
	GameState.pending_autostart = true
	GameState.set_mode(GameState.Mode.MENU)
	get_tree().reload_current_scene()


func _on_ui_menu() -> void:
	NetManager.close()
	GameState.pending_autostart = false
	GameState.set_mode(GameState.Mode.MENU)
	get_tree().reload_current_scene()


func _on_net_connected() -> void:
	ui.set_coop_status("Conectado! Entrando na sala...", Color(0.55, 0.85, 0.6))


func _on_net_failed(reason: String) -> void:
	ui.set_coop_status(reason, Color(0.95, 0.3, 0.25))


func _on_lobby_updated(players: Dictionary) -> void:
	if ui.coop_mode != "":
		ui.set_lobby(players, NetManager.is_host)
	if NetManager.is_host and not NetManager.match_running:
		# host sees own lobby immediately
		pass


func _on_session_ended(reason: String) -> void:
	NetManager.close()
	GameState.set_mode(GameState.Mode.MENU)
	if ui.coop_mode == "":
		ui.open_coop_join()
	ui.set_coop_status(reason, Color(0.95, 0.3, 0.25))


func _on_match_started(_seed_value: int) -> void:
	begin_coop_match()


# --- Match start ----------------------------------------------------------

func start_solo() -> void:
	NetManager.close()
	GameState.reset_run()
	GameState.solo = true
	_clear_remotes()
	enemy.simulate = true
	enemy.targets = []
	enemy.reset_to_spawn()
	_spawn_local_player(1)
	player.add_to_group("player")
	enemy.targets = [player]
	GameState.set_mode(GameState.Mode.PLAYING)
	ui.show_hud()
	AudioManager.start_ambience()


func begin_coop_match() -> void:
	GameState.reset_run()
	GameState.solo = false
	GameState.apply_flags(GameState.snapshot_flags())
	_clear_remotes()
	var local_id := 1 if NetManager.is_host else multiplayer.get_unique_id()
	enemy.simulate = NetManager.is_host
	if NetManager.is_host:
		enemy.reset_to_spawn()
	else:
		enemy._has_snap = false
	_spawn_local_player(local_id)
	player.add_to_group("player")
	# spawn remote visuals for all other players
	for id in NetManager.players.keys():
		if id != local_id:
			_ensure_remote(id, str(NetManager.players[id].get("name", "Segurança")))
	if NetManager.is_host:
		enemy.targets = [player]
		for id in remotes.keys():
			enemy.targets.append(remotes[id])
		# make sure host state is registered
		NetManager.player_states[1] = {"p": player.global_position, "y": 0.0, "c": false, "f": false, "h": false}
	GameState.set_mode(GameState.Mode.PLAYING)
	ui.show_hud()
	AudioManager.start_ambience()


func _spawn_local_player(peer_id: int) -> void:
	if player != null and is_instance_valid(player):
		player.queue_free()
	var idx: int = clampi(peer_id - 1, 0, HospitalData.PLAYER_SPAWNS.size() - 1)
	var sp: Dictionary = HospitalData.PLAYER_SPAWNS[idx]
	player = Player.new()
	add_child(player)
	_apply_flashlight_quality(Settings.quality_settings())
	var base_pos: Vector3 = sp["pos"]
	player.spawn_position = base_pos + Vector3(0.0, 0.06, 0.0)
	player.spawn_yaw = deg_to_rad(float(sp["yaw"]))
	player.global_position = player.spawn_position
	player.rotation.y = player.spawn_yaw
	if _has_tp:
		player.global_position = _tp + Vector3(0, 0.08, 0)
		player.rotation.y = deg_to_rad(_tp_yaw)
	player.battery = 100.0
	player.cam.current = true
	if menu_stage != null:
		menu_stage.visible = false


func _clear_remotes() -> void:
	for id in remotes.keys():
		var rp: Node = remotes[id]
		if rp != null and is_instance_valid(rp):
			rp.queue_free()
	remotes.clear()


func _ensure_remote(id: int, pname: String) -> RemotePlayer:
	if remotes.has(id) and is_instance_valid(remotes[id]):
		return remotes[id]
	var rp := RemotePlayer.new()
	add_child(rp)
	rp.setup(id, pname)
	remotes[id] = rp
	return rp


func _on_peer_left(id: int) -> void:
	if remotes.has(id):
		var rp: RemotePlayer = remotes[id]
		if is_instance_valid(rp):
			rp.queue_free()
		remotes.erase(id)
	if enemy != null:
		enemy.targets.erase(remotes.get(id, null))


func _on_snapshot(snap: Dictionary) -> void:
	if GameState.mode != GameState.Mode.PLAYING and GameState.mode != GameState.Mode.PAUSED:
		return
	var ps: Dictionary = snap.get("players", {})
	var local_id := multiplayer.get_unique_id()
	for id in ps.keys():
		if id == local_id:
			continue
		var pname := str(NetManager.players.get(id, {}).get("name", "Segurança"))
		var rp := _ensure_remote(id, pname)
		rp.apply_state(ps[id])
	enemy.apply_snapshot(snap.get("enemy", {}))


func _on_fx_received(kind: String, data: Dictionary) -> void:
	if kind == "click":
		var pos: Vector3 = data.get("pos", Vector3.ZERO)
		AudioManager.play_3d("flashlight_click", pos, -8.0)


func _on_game_over_received() -> void:
	if GameState.mode == GameState.Mode.DEAD:
		return
	_red_flash = 1.0
	ui.hit_flash()
	GameState.set_mode(GameState.Mode.DEAD)


func _on_win_received() -> void:
	if GameState.mode == GameState.Mode.WON:
		return
	AudioManager.play_2d("win_sting", -3.0)
	GameState.set_mode(GameState.Mode.WON)


# --- Game loop ------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		if GameState.mode == GameState.Mode.PLAYING:
			_toggle_pause()
		elif GameState.mode == GameState.Mode.PAUSED:
			_toggle_pause()


func _toggle_pause() -> void:
	if GameState.mode == GameState.Mode.PLAYING:
		if NetManager.active:
			_is_coop_paused = true
			ui.show_pause(true, true)
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			if player != null:
				player.set_physics_process(false)
		else:
			GameState.set_mode(GameState.Mode.PAUSED)
			ui.show_pause(true, false)
	elif GameState.mode == GameState.Mode.PAUSED:
		GameState.set_mode(GameState.Mode.PLAYING)
		ui.show_pause(false, false)
	elif _is_coop_paused:
		_is_coop_paused = false
		ui.show_pause(false, true)
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		if player != null:
			player.set_physics_process(true)


func _on_mode_changed(m: int) -> void:
	match m:
		GameState.Mode.PLAYING:
			ui.show_hud()
			if player != null and is_instance_valid(player):
				player.cam.current = true
			if menu_stage != null:
				menu_stage.visible = false
			AudioManager.set_buzz(GameState.has_flag("power_on"))
		GameState.Mode.PAUSED:
			ui.show_pause(true, false)
		GameState.Mode.DEAD:
			ui.show_dead()
			AudioManager.play_2d("lose_sting", -3.0)
			_red_flash = 1.0
			AudioManager.set_heartbeat(0.0)
		GameState.Mode.WON:
			ui.show_win()
		GameState.Mode.MENU:
			if menu_stage != null:
				menu_stage.visible = true
			if menu_cam != null:
				menu_cam.current = true
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			AudioManager.set_heartbeat(0.0)


func _on_power_changed(on: bool) -> void:
	AudioManager.set_buzz(on)
	for n in get_tree().get_nodes_in_group("mains_fixture"):
		pass


func _maybe_screenshot() -> void:
	if _shot_path == "":
		return
	_frame_count += 1
	if _frame_count == _shot_at:
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		if img != null:
			img.save_png(_shot_path)
			print("[Shot] saved ", _shot_path)
		get_tree().quit()


func _process(delta: float) -> void:
	_maybe_screenshot()
	_menu_t += delta
	if menu_guard != null and menu_guard.is_visible_in_tree():
		menu_guard.update_pose(0.0, delta)
	if _auto_walk and GameState.mode == GameState.Mode.PLAYING:
		Input.action_press("move_forward")
	if _enemy_shot and not _enemy_placed and GameState.mode == GameState.Mode.PLAYING and enemy != null and player != null:
		_enemy_placed = true
		enemy.simulate = false
		enemy.set_physics_process(false)
		var fwd: Vector3 = -player.global_transform.basis.z
		enemy.global_position = player.global_position + fwd * 3.4 + Vector3(0, 0.05, 0)
		enemy.rotation.y = player.rotation.y + PI
	if GameState.mode == GameState.Mode.MENU:
		# slow cinematic drift of the menu camera
		if menu_cam != null:
			var base := MENU_CAM_BASE
			menu_cam.position = Vector3(base.x + sin(_menu_t * 0.18) * 0.35, base.y + sin(_menu_t * 0.4) * 0.035, base.z + sin(_menu_t * 0.23 + 1.0) * 0.16)
			menu_cam.rotation_degrees = Vector3(-2.0 + sin(_menu_t * 0.3) * 0.6, MENU_CAM_YAW + sin(_menu_t * 0.2) * 1.6, 0.0)
		_update_postfx(delta)
		return

	if GameState.mode == GameState.Mode.PLAYING or GameState.mode == GameState.Mode.PAUSED:
		# Host: apply client states to remote visuals
		if NetManager.active and NetManager.is_host and GameState.mode == GameState.Mode.PLAYING:
			for id in NetManager.player_states.keys():
				if id == 1:
					continue
				var pname := str(NetManager.players.get(id, {}).get("name", "Segurança"))
				var rp := _ensure_remote(id, pname)
				rp.apply_state(NetManager.player_states[id])
				if not enemy.targets.has(rp):
					enemy.targets.append(rp)
		if GameState.mode == GameState.Mode.PLAYING and player != null and is_instance_valid(player):
			_update_hud()
			_sting_timer -= delta
			if _sting_timer <= 0.0:
				_sting_timer = _rng.randf_range(14.0, 32.0)
				if _rng.randf() < 0.55:
					AudioManager.play_2d("whisper_1", -20.0)
				else:
					AudioManager.play_2d("drip", -16.0)
			_check_win()
		_update_postfx(delta)
	elif GameState.mode == GameState.Mode.DEAD or GameState.mode == GameState.Mode.WON:
		_update_postfx(delta)


func _update_hud() -> void:
	if player == null or not is_instance_valid(player):
		return
	ui.set_prompt(player.get_target_prompt())
	ui.set_battery(player.battery, GameState.has_flag("has_flashlight"))
	ui.set_stamina(player.stamina)
	ui.set_hidden(player.hidden)
	_room_timer += get_process_delta_time()
	if _room_timer > 0.25:
		_room_timer = 0.0
		ui.set_room(HospitalData.room_name_at(player.global_position))


func _check_win() -> void:
	if GameState.mode != GameState.Mode.PLAYING:
		return
	if not GameState.has_flag("gate_open"):
		return
	if not (NetManager.active and not NetManager.is_host):
		var pts: Array[Vector3] = []
		if player != null and is_instance_valid(player):
			pts.append(player.global_position)
		if NetManager.active and NetManager.is_host:
			for id in NetManager.player_states.keys():
				if id != 1:
					pts.append(NetManager.player_states[id].get("p", Vector3.ZERO))
		for p in pts:
			if p.x > HospitalData.WIN_MIN.x and p.x < HospitalData.WIN_MAX.x and p.y > HospitalData.WIN_MIN.y and p.y < HospitalData.WIN_MAX.y and p.z > HospitalData.WIN_MIN.z and p.z < HospitalData.WIN_MAX.z:
				NetManager.trigger_win()
				return


func _update_postfx(delta: float) -> void:
	var danger_target := 0.0
	var hidden_target := 0.0
	if GameState.mode == GameState.Mode.DEAD:
		danger_target = 1.0
	elif GameState.mode == GameState.Mode.PLAYING and player != null and is_instance_valid(player) and enemy != null:
		hidden_target = 1.0 if player.hidden else 0.0
		var d: float = player.global_position.distance_to(enemy.global_position)
		var prox: float = clampf((15.0 - d) / 13.0, 0.0, 1.0)
		if enemy.state == Enemy.State.CHASE or enemy.state == Enemy.State.ATTACK:
			prox = clampf(prox + clampf((22.0 - d) / 22.0, 0.0, 1.0) * 0.25, 0.0, 1.0)
		danger_target = prox
	_danger = lerpf(_danger, danger_target, clampf(delta * 2.5, 0.0, 1.0))
	_hidden_dark = lerpf(_hidden_dark, hidden_target, clampf(delta * 5.0, 0.0, 1.0))
	_flash = maxf(0.0, _flash - delta * 2.4)
	_red_flash = maxf(0.0, _red_flash - delta * 0.85)
	if GameState.mode == GameState.Mode.DEAD:
		_red_flash = maxf(_red_flash, 0.35)
	if postfx_mat != null:
		postfx_mat.set_shader_parameter("danger", _danger)
		postfx_mat.set_shader_parameter("hidden_dark", _hidden_dark)
		postfx_mat.set_shader_parameter("flash", _flash)
		postfx_mat.set_shader_parameter("red_flash", _red_flash)
	AudioManager.set_heartbeat(_danger)


func _apply_graphics_settings() -> void:
	var q: Dictionary = Settings.quality_settings()
	if env != null and env.environment != null:
		var e: Environment = env.environment
		e.glow_enabled = bool(q["glow"])
		e.ssao_enabled = bool(q["ssao"])
		e.volumetric_fog_enabled = false
	var vp: Viewport = get_viewport()
	if vp != null:
		vp.use_debanding = bool(q["debanding"])
		vp.msaa_3d = int(q["msaa"])
		vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if bool(q["fxaa"]) else Viewport.SCREEN_SPACE_AA_DISABLED
		vp.positional_shadow_atlas_size = int(q["shadow_atlas_size"])
		vp.positional_shadow_atlas_16_bits = bool(q["shadow_atlas_16_bits"])
		RenderingServer.directional_shadow_atlas_set_size(int(q["directional_shadow_atlas_size"]), false)
		RenderingServer.positional_soft_shadow_filter_set_quality(int(q["shadow_filter"]))
	_apply_postfx_quality(q)
	_apply_flashlight_quality(q)
	_apply_world_quality(q)


func _apply_postfx_quality(q: Dictionary) -> void:
	if postfx_mat == null:
		return
	postfx_mat.set_shader_parameter("grain", float(q["postfx_grain"]))
	postfx_mat.set_shader_parameter("aberration", float(q["postfx_aberration"]))


func _apply_flashlight_quality(q: Dictionary) -> void:
	var shadows_on: bool = bool(q["flashlight_shadow"])
	if player != null and is_instance_valid(player) and player.flashlight != null:
		player.flashlight.shadow_enabled = shadows_on
	if menu_guard != null and is_instance_valid(menu_guard):
		var torch: SpotLight3D = menu_guard.get_torch()
		if torch != null:
			torch.shadow_enabled = shadows_on


func _apply_world_quality(_q: Dictionary) -> void:
	if world == null or not is_instance_valid(world):
		return
	# WorldOptimizer is a class_name static script; dynamic dispatch keeps this
	# callable even if apply_quality() is not defined in the current build.
	var wo_script: Script = load("res://scripts/world/world_optimizer.gd") as Script
	if wo_script != null and wo_script.has_method("apply_quality"):
		wo_script.call("apply_quality", world, Settings.quality_level())
