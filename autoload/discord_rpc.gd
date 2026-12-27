extends Node
## Discord Rich Presence (local IPC pipe). All IPC work happens on a detached
## worker object + thread, so closing the game never touches freed nodes and
## the game loop never blocks. Silently does nothing if Discord is off.

const APP_ID := "1581720847734014026"
const PIPE_PATTERN := "\\\\localhost\\pipe\\discord-ipc-%d"
const RETRY_MS := 8000
const UPDATE_INTERVAL := 0.7
const MAX_FIELD := 128

var enabled: bool = true
var _debug: bool = false
var _start_ms: int = 0
var _worker: Worker
var _last_key := ""
var _timer := 0.0


class Worker extends RefCounted:
	const APP_ID := "1581720847734014026"
	const PIPE_PATTERN := "\\\\localhost\\pipe\\discord-ipc-%d"
	const RETRY_MS := 8000

	var debug: bool = false
	var start_ms: int = 0
	var mtx := Mutex.new()
	var thread: Thread
	var stop: bool = false
	var connected: bool = false
	var has_pending: bool = false
	var pending: Dictionary = {}
	var latest: Dictionary = {}
	var _conn_logged := false

	func launch() -> void:
		thread = Thread.new()
		thread.start(_run)

	func submit(act: Dictionary) -> void:
		mtx.lock()
		latest = act
		pending = act
		has_pending = true
		mtx.unlock()

	func request_stop() -> void:
		mtx.lock()
		stop = true
		has_pending = false
		mtx.unlock()

	func shutdown() -> void:
		request_stop()
		if thread != null and thread.is_started():
			thread.wait_to_finish()

	func _run() -> void:
		var pipe: FileAccess = null
		var next_retry := 0
		var nonce := 0
		while true:
			mtx.lock()
			var stopping := stop
			mtx.unlock()
			if stopping:
				break
			if pipe == null:
				if Time.get_ticks_msec() < next_retry:
					OS.delay_msec(150)
					continue
				pipe = _open_pipe()
				if pipe == null or not _handshake(pipe):
					if pipe != null:
						pipe.close()
						pipe = null
					_set_connected(false)
					next_retry = Time.get_ticks_msec() + RETRY_MS
					continue
				_set_connected(true)
				mtx.lock()
				pending = latest.duplicate(true)
				has_pending = true
				mtx.unlock()
			mtx.lock()
			var has := has_pending
			var act: Dictionary = pending.duplicate(true)
			if has:
				has_pending = false
			mtx.unlock()
			if not has:
				OS.delay_msec(50)
				continue
			nonce += 1
			var args := {"pid": OS.get_process_id()}
			if not act.is_empty():
				args["activity"] = act
			if not _write_frame(pipe, 1, {"cmd": "SET_ACTIVITY", "args": args, "nonce": str(nonce)}):
				pipe.close()
				pipe = null
				_set_connected(false)
				next_retry = Time.get_ticks_msec() + 1500
				continue
			var resp := _read_frame(pipe)
			if resp.is_empty():
				pipe.close()
				pipe = null
				_set_connected(false)
				next_retry = Time.get_ticks_msec() + 1500
				continue
			if debug:
				print("[DiscordRPC] SET_ACTIVITY -> ", str(act.get("details", "(limpar)")), " | nonce=", nonce, " evt=", str(resp.get("evt", "null")))

	func _set_connected(v: bool) -> void:
		connected = v
		if _conn_logged != v:
			_conn_logged = v
			print("[DiscordRPC] ", "conectado ao Discord" if v else "fora do ar (tentando de novo)")

	func _open_pipe() -> FileAccess:
		for i in 10:
			var f := FileAccess.open(PIPE_PATTERN % i, FileAccess.READ_WRITE)
			if f != null:
				return f
		return null

	func _handshake(pipe: FileAccess) -> bool:
		if not _write_frame(pipe, 0, {"v": 1, "client_id": APP_ID}):
			return false
		var resp := _read_frame(pipe)
		return str(resp.get("evt", "")) == "READY"

	func _write_frame(pipe: FileAccess, op: int, obj: Dictionary) -> bool:
		var payload := JSON.stringify(obj).to_utf8_buffer()
		var hdr := PackedByteArray()
		hdr.resize(8)
		hdr.encode_u32(0, op)
		hdr.encode_u32(4, payload.size())
		pipe.store_buffer(hdr)
		pipe.store_buffer(payload)
		pipe.flush()
		return pipe.get_error() == OK

	func _read_frame(pipe: FileAccess) -> Dictionary:
		var h := pipe.get_buffer(8)
		if h.size() < 8:
			return {}
		var ln := h.decode_u32(4)
		if ln > 65536:
			return {}
		var body := pipe.get_buffer(ln)
		if body.size() < ln:
			return {}
		var j: Variant = JSON.parse_string(body.get_string_from_utf8())
		if j is Dictionary:
			return j as Dictionary
		return {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var args := OS.get_cmdline_user_args()
	enabled = DisplayServer.get_name() != "headless"
	if "--no-rpc" in args:
		enabled = false
	if "--rpc-force" in args:
		enabled = true
	_debug = "--rpc-debug" in args
	if not enabled:
		set_process(false)
		return
	_start_ms = int(Time.get_unix_time_from_system() * 1000.0)
	_worker = Worker.new()
	_worker.debug = _debug
	_worker.start_ms = _start_ms
	_worker.launch()


func _exit_tree() -> void:
	if _worker != null:
		_worker.shutdown()
		_worker = null


func _process(delta: float) -> void:
	if not enabled or _worker == null:
		return
	_timer -= delta
	if _timer > 0.0:
		return
	_timer = UPDATE_INTERVAL
	_refresh()


func _clip(s: String) -> String:
	if s.length() > MAX_FIELD:
		return s.substr(0, MAX_FIELD - 1) + "…"
	return s


func _refresh() -> void:
	var act := _build_activity()
	var key := JSON.stringify(act)
	if key == _last_key:
		return
	_last_key = key
	_worker.submit(act)


func _build_activity() -> Dictionary:
	var mode := GameState.mode
	if mode == GameState.Mode.PLAYING or mode == GameState.Mode.PAUSED:
		var total := GameState.OBJECTIVE_TEXTS.size()
		var idx: int = clampi(GameState.objective_index + 1, 1, total)
		var obj: String = GameState.get_objective_text()
		var solo := not NetManager.active
		var details := "Um Jogador"
		if not solo:
			var n: int = maxi(1, NetManager.players.size())
			details = "Co-op • %d jogador%s" % [n, "" if n == 1 else "es"]
		if mode == GameState.Mode.PAUSED:
			details = "Jogo pausado • " + details
		var state := "Objetivo %d/%d • %s" % [idx, total, obj]
		return {
			"details": _clip(details),
			"state": _clip(state),
			"assets": {
				"large_image": "hospital",
				"large_text": "Sanatório Santa Lúcia",
				"small_image": "creature",
				"small_text": "Cuidado com o que anda nos corredores",
			},
			"timestamps": {"start": _start_ms},
		}
	if mode == GameState.Mode.DEAD:
		return {
			"details": "Morto no Sanatório",
			"state": "A criatura te pegou. Tente de novo.",
			"assets": {
				"large_image": "creature",
				"large_text": "A Criatura das Sombras",
				"small_image": "sanctum",
				"small_text": "SANCTUM",
			},
			"timestamps": {"start": _start_ms},
		}
	if mode == GameState.Mode.WON:
		return {
			"details": "Escapou do Sanatório!",
			"state": "7/7 objetivos concluídos",
			"assets": {
				"large_image": "sanctum",
				"large_text": "SANCTUM — Um hospital onde ninguém deveria entrar",
				"small_image": "hospital",
				"small_text": "Sanatório Santa Lúcia",
			},
			"timestamps": {"start": _start_ms},
		}
	# MENU
	if NetManager.active and not NetManager.match_running:
		var count: int = maxi(1, NetManager.players.size())
		var role := "Anfitrião" if NetManager.is_host else "Conectado"
		return {
			"details": "Sala de espera (co-op)",
			"state": "%s • %d jogador%s na sala" % [role, count, "" if count == 1 else "es"],
			"assets": {
				"large_image": "sanctum",
				"large_text": "SANCTUM — Um hospital onde ninguém deveria entrar",
				"small_image": "creature",
				"small_text": "O Sanatório Santa Lúcia espera",
			},
			"timestamps": {"start": _start_ms},
		}
	return {
		"details": "No menu principal",
		"state": "SANCTUM — Um hospital onde ninguém deveria entrar",
		"assets": {
			"large_image": "sanctum",
			"large_text": "SANCTUM — Um hospital onde ninguém deveria entrar",
			"small_image": "hospital",
			"small_text": "Sanatório Santa Lúcia",
		},
		"timestamps": {"start": _start_ms},
	}
