extends Node
## Global game state: mode, shared mission flags, objectives, input map.

signal mode_changed(mode: int)
signal objective_changed(index: int, text: String)
signal inventory_changed
signal noise_emitted(pos: Vector3, radius: float)
signal message_requested(text: String)
signal power_changed(on: bool)
signal shake_requested(amount: float)

enum Mode { MENU, PLAYING, PAUSED, DEAD, WON }

const OBJECTIVE_TEXTS: Array[String] = [
	"Encontre a Chave do Cadeado na Sala de Descanso",
	"Abra o cadeado no armário do Corredor Leste",
	"Destrave o painel de energia no Galpão Oeste com a Chave da Manutenção",
	"Instale o fusível e ligue o gerador no Galpão Oeste",
	"Pegue a Chave do Portão ao lado do gerador",
	"Abra o Portão Leste",
	"Atravesse o portão e saia do Nível 0",
]

const ITEM_LABELS := {
	"has_flashlight": "Lanterna",
	"key_cadeado": "Chave do Cadeado",
	"key_manutencao": "Chave da Manutenção",
	"fusivel": "Fusível",
	"key_portao": "Chave do Portão",
}

var mode: int = Mode.MENU
var flags: Dictionary = {}
var objective_index: int = 0
var solo: bool = true
var local_peer_id: int = 1
var pending_autostart: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_setup_input()


func _setup_input() -> void:
	var actions := {
		"move_forward": [KEY_W, KEY_UP],
		"move_back": [KEY_S, KEY_DOWN],
		"move_left": [KEY_A, KEY_LEFT],
		"move_right": [KEY_D, KEY_RIGHT],
		"sprint": [KEY_SHIFT],
		"jump": [KEY_SPACE],
		"crouch": [KEY_CTRL, KEY_C],
		"interact": [KEY_E],
		"flashlight": [KEY_F],
		"pause": [KEY_ESCAPE],
		"drop": [KEY_Q],
	}
	for action in actions.keys():
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		for key in actions[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = key
			InputMap.action_add_event(action, ev)


func reset_run() -> void:
	flags = {
		"has_flashlight": true,
		"key_cadeado": false,
		"padlock_open": false,
		"key_manutencao": false,
		"fusivel": false,
		"manutencao_open": false,
		"generator_fuelled": false,
		"power_on": false,
		"key_portao": false,
		"gate_open": false,
	}
	objective_index = 0


func refresh() -> void:
	objective_index = compute_objective_index()
	objective_changed.emit(objective_index, OBJECTIVE_TEXTS[objective_index])
	inventory_changed.emit()


func set_flag(flag: String, value: bool = true) -> void:
	var old_val: bool = bool(flags.get(flag, false))
	flags[flag] = value
	refresh()
	if flag == "power_on" and old_val != value:
		power_changed.emit(value)


func has_flag(flag: String) -> bool:
	return bool(flags.get(flag, false))


func compute_objective_index() -> int:
	if not has_flag("key_cadeado"):
		return 0
	if not has_flag("padlock_open"):
		return 1
	if not has_flag("manutencao_open"):
		return 2
	if not has_flag("power_on"):
		return 3
	if not has_flag("key_portao"):
		return 4
	if not has_flag("gate_open"):
		return 5
	return 6


func get_objective_text() -> String:
	return OBJECTIVE_TEXTS[clampi(objective_index, 0, OBJECTIVE_TEXTS.size() - 1)]


func owned_items() -> Array[String]:
	var out: Array[String] = []
	for key in ITEM_LABELS.keys():
		if has_flag(key):
			out.append(ITEM_LABELS[key])
	if has_flag("padlock_open"):
		out.append("Armário aberto")
	if has_flag("power_on"):
		out.append("Energia ligada")
	return out


func set_mode(new_mode: int) -> void:
	if mode == new_mode:
		return
	mode = new_mode
	mode_changed.emit(mode)
	if mode == Mode.PLAYING:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif mode == Mode.MENU or mode == Mode.PAUSED or mode == Mode.DEAD or mode == Mode.WON:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func emit_noise(pos: Vector3, radius: float) -> void:
	noise_emitted.emit(pos, radius)


func request_message(text: String) -> void:
	message_requested.emit(text)


func snapshot_flags() -> Dictionary:
	return flags.duplicate()


func apply_flags(new_flags: Dictionary) -> void:
	var old_power: bool = bool(flags.get("power_on", false))
	flags = new_flags.duplicate()
	refresh()
	if bool(flags.get("power_on", false)) != old_power:
		power_changed.emit(bool(flags.get("power_on", false)))
