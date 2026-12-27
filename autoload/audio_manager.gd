extends Node
## Sound pool + ambience / heartbeat / power loops.

const AUDIO_DIR := "res://assets/audio/"
const POOL_2D := 8
const POOL_3D := 14

var _cache: Dictionary = {}
var _pool2d: Array[AudioStreamPlayer] = []
var _pool3d: Array[AudioStreamPlayer3D] = []
var _i2d: int = 0
var _i3d: int = 0
var _amb: AudioStreamPlayer
var _heart: AudioStreamPlayer
var _buzz: AudioStreamPlayer
var _heart_target: float = 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ensure_bus()
	for i in POOL_2D:
		var p := AudioStreamPlayer.new()
		p.bus = "Master"
		add_child(p)
		_pool2d.append(p)
	for i in POOL_3D:
		var p3 := AudioStreamPlayer3D.new()
		p3.bus = "Master"
		p3.unit_size = 7.0
		p3.max_distance = 34.0
		p3.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		add_child(p3)
		_pool3d.append(p3)
	_amb = _make_loop("amb_hospital", -12.0)
	_heart = _make_loop("heartbeat", -60.0)
	_buzz = _make_loop("electric_buzz", -60.0)


func _ensure_bus() -> void:
	if AudioServer.get_bus_index("SFX") == -1:
		AudioServer.add_bus()
		AudioServer.set_bus_name(AudioServer.bus_count - 1, "SFX")
		AudioServer.set_bus_send(AudioServer.bus_count - 1, "Master")


func _make_loop(sname: String, db: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = _load_stream(sname)
	if p.stream is AudioStreamWAV:
		(p.stream as AudioStreamWAV).loop_mode = AudioStreamWAV.LOOP_FORWARD
		(p.stream as AudioStreamWAV).loop_end = int((p.stream as AudioStreamWAV).get_length() * (p.stream as AudioStreamWAV).mix_rate)
	p.volume_db = db
	p.bus = "Master"
	add_child(p)
	return p


func _load_stream(sname: String) -> AudioStream:
	if _cache.has(sname):
		return _cache[sname]
	var path := AUDIO_DIR + sname + ".wav"
	var st: AudioStream = null
	if ResourceLoader.exists(path):
		st = load(path) as AudioStream
	if st == null:
		push_warning("AudioManager: missing stream " + path)
	_cache[sname] = st
	return st


func start_ambience() -> void:
	if _amb.stream != null and not _amb.playing:
		_amb.play()


func stop_ambience() -> void:
	if _amb.playing:
		_amb.stop()


func set_heartbeat(level: float) -> void:
	_heart_target = clampf(level, 0.0, 1.0)


func set_buzz(on: bool) -> void:
	if on:
		if _buzz.stream != null and not _buzz.playing:
			_buzz.play()
		_buzz.volume_db = -24.0
	else:
		_buzz.volume_db = -60.0
		if _buzz.playing:
			_buzz.stop()


func _process(delta: float) -> void:
	if _heart == null:
		return
	var cur := _heart.volume_db
	var target := -60.0
	if _heart_target > 0.02:
		target = lerpf(-32.0, -6.0, _heart_target)
	var next := lerpf(cur, target, clampf(delta * 3.0, 0.0, 1.0))
	_heart.volume_db = next
	if _heart_target > 0.02 and _heart.stream != null and not _heart.playing:
		_heart.play()
	elif _heart_target <= 0.02 and next < -50.0 and _heart.playing:
		_heart.stop()


func play_2d(sname: String, volume_db: float = 0.0, pitch: float = 1.0) -> void:
	var st := _load_stream(sname)
	if st == null:
		return
	var p := _pool2d[_i2d]
	_i2d = (_i2d + 1) % POOL_2D
	p.stream = st
	p.volume_db = volume_db
	p.pitch_scale = pitch
	p.play()


func play_3d(sname: String, pos: Vector3, volume_db: float = 0.0, pitch: float = 1.0) -> void:
	var st := _load_stream(sname)
	if st == null:
		return
	var p := _pool3d[_i3d]
	_i3d = (_i3d + 1) % POOL_3D
	p.stream = st
	p.global_position = pos
	p.volume_db = volume_db
	p.pitch_scale = pitch
	p.play()


func play_3d_rand(snames: Array, pos: Vector3, volume_db: float = 0.0, pitch_jitter: float = 0.08) -> void:
	if snames.is_empty():
		return
	var sname: String = str(snames[randi() % snames.size()])
	play_3d(sname, pos, volume_db, randf_range(1.0 - pitch_jitter, 1.0 + pitch_jitter))
