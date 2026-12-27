extends Node
## Co-op networking (ENet, LAN / Radmin VPN). Host authoritative.

signal lobby_updated(players: Dictionary)
signal connection_failed(reason: String)
signal connection_succeeded
signal peer_left(id: int)
signal match_started(seed_value: int)
signal snapshot_received(snap: Dictionary)
signal session_ended(reason: String)
signal game_over_received
signal win_received
signal sfx_received(sname: String, pos: Vector3, volume_db: float)
signal fx_received(kind: String, data: Dictionary)

const DEFAULT_PORT := 7777
const MAX_PLAYERS := 4
const SNAP_INTERVAL := 0.08

var active: bool = false
var is_host: bool = false
var match_running: bool = false
var players: Dictionary = {}
var player_states: Dictionary = {}
var local_name: String = "Segurança"
var world_seed: int = 0
var enemy_snapshot: Dictionary = {}
var _snap_timer: float = 0.0
var _closing: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)


func host_game(pname: String, port: int = DEFAULT_PORT) -> int:
	close()
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(port, MAX_PLAYERS - 1)
	if err != OK:
		return err
	multiplayer.multiplayer_peer = peer
	active = true
	is_host = true
	match_running = false
	local_name = pname
	players = {1: {"name": pname}}
	player_states.clear()
	enemy_snapshot.clear()
	lobby_updated.emit(players)
	return OK


func join_game(ip: String, pname: String, port: int = DEFAULT_PORT) -> int:
	close()
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(ip, port)
	if err != OK:
		return err
	multiplayer.multiplayer_peer = peer
	active = true
	is_host = false
	match_running = false
	local_name = pname
	return OK


func close() -> void:
	_closing = true
	if active:
		active = false
		match_running = false
		var peer := multiplayer.multiplayer_peer
		if peer != null:
			peer.close()
		multiplayer.multiplayer_peer = null
	players.clear()
	player_states.clear()
	enemy_snapshot.clear()
	_closing = false


func _on_peer_connected(id: int) -> void:
	if is_host:
		players[id] = {"name": "Segurança " + str(id)}
		lobby_updated.emit(players)


func _on_peer_disconnected(id: int) -> void:
	if _closing:
		return
	if is_host:
		players.erase(id)
		player_states.erase(id)
		lobby_updated.emit(players)
		peer_left.emit(id)
		_sync_lobby.rpc(players)


func _on_connected_to_server() -> void:
	connection_succeeded.emit()
	_register_player_rpc.rpc_id(1, local_name)


func _on_connection_failed() -> void:
	active = false
	connection_failed.emit("Não foi possível conectar. Verifique o IP e o Radmin VPN.")


func _on_server_disconnected() -> void:
	if _closing:
		return
	active = false
	match_running = false
	session_ended.emit("O anfitrião desconectou.")


@rpc("any_peer", "call_remote", "reliable")
func _register_player_rpc(pname: String) -> void:
	if not is_host:
		return
	var id: int = multiplayer.get_remote_sender_id()
	if match_running:
		return
	players[id] = {"name": pname}
	_broadcast_lobby()


func _broadcast_lobby() -> void:
	if is_host and active:
		_sync_lobby.rpc(players)


@rpc("authority", "call_local", "reliable")
func _sync_lobby(p: Dictionary) -> void:
	players = p.duplicate(true)
	lobby_updated.emit(players)


func start_match() -> void:
	if not is_host or not active:
		return
	world_seed = randi()
	match_running = true
	_sync_lobby.rpc(players)
	_start_match.rpc(world_seed)


@rpc("authority", "call_local", "reliable")
func _start_match(seed_value: int) -> void:
	world_seed = seed_value
	match_running = true
	match_started.emit(seed_value)


func submit_state(state: Dictionary) -> void:
	if not active or not match_running:
		return
	if is_host:
		player_states[1] = state
	else:
		_send_player_state.rpc_id(1, state)


@rpc("any_peer", "call_remote", "unreliable_ordered")
func _send_player_state(state: Dictionary) -> void:
	if not is_host:
		return
	var id: int = multiplayer.get_remote_sender_id()
	player_states[id] = state


func _process(delta: float) -> void:
	if not active or not is_host or not match_running:
		return
	_snap_timer += delta
	if _snap_timer < SNAP_INTERVAL:
		return
	_snap_timer = 0.0
	var ps: Dictionary = {}
	for id in player_states.keys():
		ps[id] = player_states[id]
	var snap := {"players": ps, "enemy": enemy_snapshot.duplicate(true)}
	for id in players.keys():
		if id != 1:
			_cl_snapshot.rpc_id(id, snap)


@rpc("authority", "call_remote", "unreliable_ordered")
func _cl_snapshot(snap: Dictionary) -> void:
	snapshot_received.emit(snap)


# --- Interactions ---------------------------------------------------------

func request_action(node_path: String, action: String, arg: Variant = null) -> void:
	if not active:
		_apply_local(node_path, action, arg)
		return
	if is_host:
		_host_interact(1, node_path, action, arg)
	else:
		_srv_interact.rpc_id(1, node_path, action, arg)


@rpc("any_peer", "call_remote", "reliable")
func _srv_interact(node_path: String, action: String, arg: Variant) -> void:
	if not is_host:
		return
	var sender: int = multiplayer.get_remote_sender_id()
	_host_interact(sender, node_path, action, arg)


func _host_interact(sender: int, node_path: String, action: String, arg: Variant) -> void:
	if player_states.has(sender):
		var st: Dictionary = player_states[sender]
		var ppos: Vector3 = st.get("p", Vector3.ZERO)
		var node := get_node_or_null(NodePath(node_path))
		if node is Node3D:
			var npos: Vector3 = (node as Node3D).global_position
			if Vector2(ppos.x - npos.x, ppos.z - npos.z).length() > 5.5:
				return
	_cl_apply.rpc(node_path, action, arg)


@rpc("authority", "call_local", "reliable")
func _cl_apply(node_path: String, action: String, arg: Variant) -> void:
	_apply_local(node_path, action, arg)


func _apply_local(node_path: String, action: String, arg: Variant) -> void:
	var node := get_node_or_null(NodePath(node_path))
	if node != null and node.has_method("apply_action"):
		node.call("apply_action", action, arg)


func host_force_action(node_path: String, action: String, arg: Variant = null) -> void:
	if active and is_host:
		_cl_apply.rpc(node_path, action, arg)
	else:
		_apply_local(node_path, action, arg)


func sync_meta() -> void:
	if not active:
		return
	if is_host:
		_cl_meta.rpc(GameState.snapshot_flags())


@rpc("authority", "call_local", "reliable")
func _cl_meta(flags: Dictionary) -> void:
	GameState.apply_flags(flags)


# --- FX / audio / end states ----------------------------------------------

func broadcast_sfx(sname: String, pos: Vector3, volume_db: float = -4.0) -> void:
	AudioManager.play_3d(sname, pos, volume_db)
	if active and is_host and match_running:
		_cl_sfx.rpc(sname, pos, volume_db)


@rpc("authority", "call_remote", "unreliable")
func _cl_sfx(sname: String, pos: Vector3, volume_db: float) -> void:
	AudioManager.play_3d(sname, pos, volume_db)


func broadcast_fx(kind: String, data: Dictionary) -> void:
	_apply_fx(kind, data)
	if active and is_host and match_running:
		_cl_fx.rpc(kind, data)


@rpc("authority", "call_remote", "reliable")
func _cl_fx(kind: String, data: Dictionary) -> void:
	_apply_fx(kind, data)


func _apply_fx(kind: String, data: Dictionary) -> void:
	fx_received.emit(kind, data)


func trigger_game_over() -> void:
	if active:
		if is_host:
			_cl_game_over.rpc()
	else:
		GameState.set_mode(GameState.Mode.DEAD)


@rpc("authority", "call_local", "reliable")
func _cl_game_over() -> void:
	game_over_received.emit()


func trigger_win() -> void:
	if active:
		if is_host:
			_cl_win.rpc()
	else:
		GameState.set_mode(GameState.Mode.WON)


@rpc("authority", "call_local", "reliable")
func _cl_win() -> void:
	win_received.emit()


# --- Helpers --------------------------------------------------------------

func get_radmin_ip() -> String:
	var fallback := "127.0.0.1"
	for addr in IP.get_local_addresses():
		if addr.begins_with("26."):
			return addr
	for addr in IP.get_local_addresses():
		if addr.begins_with("192.168.") or addr.begins_with("10."):
			fallback = addr
			break
	return fallback


func list_ips() -> Array[String]:
	var out: Array[String] = []
	for addr in IP.get_local_addresses():
		if addr.begins_with("26.") or addr.begins_with("192.168.") or addr.begins_with("10.") or addr.begins_with("172."):
			if not out.has(addr):
				out.append(addr)
	return out
