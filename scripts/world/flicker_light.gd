class_name FlickerLight
extends OmniLight3D
## Flickering light: emergency (always on, dims when power restored) or mains (only with power).

var base_energy: float = 1.2
var mode: String = "emergency"  # "emergency" | "mains"
var phase: float = 0.0
var _t: float = 0.0
var _dropout: float = 0.0
var _power: bool = false
var rng := RandomNumberGenerator.new()
var color_on: Color = Color(1.0, 0.93, 0.82)
var color_emergency: Color = Color(1.0, 0.22, 0.12)


func _ready() -> void:
	rng.seed = int(global_position.x * 131.0 + global_position.z * 17.0 + phase * 1000.0)
	_power = GameState.has_flag("power_on")
	GameState.power_changed.connect(_on_power)
	_apply(0.0)
	if mode == "mains":
		set_process(_power)


func _on_power(on: bool) -> void:
	_power = on
	if mode == "mains":
		set_process(on)
	_apply(0.0)


func _process(delta: float) -> void:
	_t += delta
	_apply(delta)


func _apply(_delta: float) -> void:
	if mode == "mains":
		if not _power:
			visible = false
			light_energy = 0.0
			return
		visible = true
		light_color = color_on
		_dropout = maxf(0.0, _dropout - _delta)
		if _dropout <= 0.0 and rng.randf() < 0.02:
			_dropout = rng.randf_range(0.05, 0.3)
		var f := 0.85 + 0.15 * sin(_t * 37.0 + phase * 9.0)
		if _dropout > 0.0:
			f *= 0.15
		light_energy = base_energy * f
	else:
		# emergency: always on, flickers, gets dimmer when power returns
		visible = true
		light_color = color_emergency
		var f2 := 0.75 + 0.25 * sin(_t * 2.3 + phase * 5.0) + 0.12 * sin(_t * 11.7 + phase)
		if rng.randf() < 0.004:
			_dropout = 0.25
		_dropout = maxf(0.0, _dropout - _delta)
		if _dropout > 0.0:
			f2 *= 0.2
		var mult := 0.45 if _power else 1.0
		light_energy = base_energy * mult * f2
