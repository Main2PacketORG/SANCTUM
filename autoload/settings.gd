extends Node
## Persistent graphics settings (user://settings.cfg) + runtime application.

signal settings_changed

const CONFIG_PATH := "user://settings.cfg"
const CONFIG_SECTION := "graficos"
const QUALITY_OPTIONS: Array[String] = ["baixa", "media", "alta"]
const QUALITY_LABELS: Array[String] = ["Baixa", "Média", "Alta"]
const DEFAULT_QUALITY := "alta"
# Legacy aliases kept so older callers of the texture selector keep working.
const TEXTURE_OPTIONS: Array[String] = ["baixa", "media", "alta"]
const TEXTURE_LABELS: Array[String] = ["Baixa", "Média", "Alta"]
const TEXTURE_3D_SCALE: Dictionary = {"baixa": 0.6, "media": 0.8, "alta": 1.0}
const FPS_OPTIONS: Array[int] = [30, 60, 90, 120, 144, 165, 240]
const SENS_OPTIONS: Array[float] = [0.25, 0.5, 0.75, 1.0, 1.25, 1.5, 2.0, 2.5, 3.0]
const DEFAULT_TEXTURE := "alta"
const DEFAULT_VSYNC := true
const DEFAULT_FPS := 240
const DEFAULT_SENS := 1.0
const DEFAULT_FULLSCREEN := false
const WINDOWED_SIZE := Vector2i(1600, 900)

## Per-preset render configuration. `render_scale` is applied here; the rest is
## read by main.gd (`_apply_graphics_settings`) via `quality_settings()`.
const QUALITY_PRESETS: Dictionary = {
	"baixa": {
		"render_scale": 0.6,
		"msaa": Viewport.MSAA_DISABLED,
		"fxaa": false,
		"debanding": false,
		"ssao": false,
		"glow": false,
		"shadow_atlas_size": 512,
		"shadow_atlas_16_bits": true,
		"shadow_filter": RenderingServer.SHADOW_QUALITY_HARD,
		"directional_shadow_atlas_size": 1024,
		"flashlight_shadow": false,
		"postfx_grain": 0.0,
		"postfx_aberration": 0.0,
	},
	"media": {
		"render_scale": 0.8,
		"msaa": Viewport.MSAA_DISABLED,
		"fxaa": true,
		"debanding": true,
		"ssao": false,
		"glow": true,
		"shadow_atlas_size": 1024,
		"shadow_atlas_16_bits": true,
		"shadow_filter": RenderingServer.SHADOW_QUALITY_SOFT_LOW,
		"directional_shadow_atlas_size": 2048,
		"flashlight_shadow": true,
		"postfx_grain": 0.03,
		"postfx_aberration": 0.0006,
	},
	"alta": {
		"render_scale": 1.0,
		"msaa": Viewport.MSAA_2X,
		"fxaa": true,
		"debanding": true,
		"ssao": true,
		"glow": true,
		"shadow_atlas_size": 2048,
		"shadow_atlas_16_bits": false,
		"shadow_filter": RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM,
		"directional_shadow_atlas_size": 4096,
		"flashlight_shadow": true,
		"postfx_grain": 0.055,
		"postfx_aberration": 0.0012,
	},
}

var quality_preset: String = DEFAULT_QUALITY
var texture_quality: String = DEFAULT_QUALITY
var vsync_enabled: bool = DEFAULT_VSYNC
var fps_limit: int = DEFAULT_FPS
var mouse_sensitivity: float = DEFAULT_SENS
var fullscreen_enabled: bool = DEFAULT_FULLSCREEN


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	load_settings()
	apply_all()


func load_settings() -> void:
	var cfg := ConfigFile.new()
	var err := cfg.load(CONFIG_PATH)
	if err != OK:
		return
	# Migration: old configs only have [graficos] textura; same option names map 1:1.
	var q: String = ""
	if cfg.has_section_key(CONFIG_SECTION, "qualidade"):
		q = str(cfg.get_value(CONFIG_SECTION, "qualidade", DEFAULT_QUALITY))
	else:
		q = str(cfg.get_value(CONFIG_SECTION, "textura", DEFAULT_QUALITY))
	if not QUALITY_OPTIONS.has(q):
		q = DEFAULT_QUALITY
	quality_preset = q
	texture_quality = q
	vsync_enabled = bool(cfg.get_value(CONFIG_SECTION, "vsync", DEFAULT_VSYNC))
	var fps: int = int(cfg.get_value(CONFIG_SECTION, "limite_fps", DEFAULT_FPS))
	if not FPS_OPTIONS.has(fps):
		fps = DEFAULT_FPS
	fps_limit = fps
	var sens: float = float(cfg.get_value(CONFIG_SECTION, "sensibilidade", DEFAULT_SENS))
	mouse_sensitivity = clampf(sens, SENS_OPTIONS[0], SENS_OPTIONS[SENS_OPTIONS.size() - 1])
	fullscreen_enabled = bool(cfg.get_value(CONFIG_SECTION, "tela_cheia", DEFAULT_FULLSCREEN))


func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value(CONFIG_SECTION, "qualidade", quality_preset)
	cfg.set_value(CONFIG_SECTION, "textura", quality_preset)
	cfg.set_value(CONFIG_SECTION, "vsync", vsync_enabled)
	cfg.set_value(CONFIG_SECTION, "limite_fps", fps_limit)
	cfg.set_value(CONFIG_SECTION, "sensibilidade", mouse_sensitivity)
	cfg.set_value(CONFIG_SECTION, "tela_cheia", fullscreen_enabled)
	var err := cfg.save(CONFIG_PATH)
	if err != OK:
		push_warning("Settings: não foi possível salvar %s (erro %d)" % [CONFIG_PATH, err])


func quality_level() -> int:
	var idx: int = QUALITY_OPTIONS.find(quality_preset)
	if idx < 0:
		idx = QUALITY_OPTIONS.size() - 1
	return clampi(idx, 0, QUALITY_OPTIONS.size() - 1)


func quality_settings() -> Dictionary:
	var idx: int = QUALITY_OPTIONS.find(quality_preset)
	if idx < 0:
		idx = QUALITY_OPTIONS.size() - 1
	return QUALITY_PRESETS[QUALITY_OPTIONS[idx]]


func set_quality_preset(q: String) -> void:
	if not QUALITY_OPTIONS.has(q):
		return
	quality_preset = q
	texture_quality = q
	apply_quality_preset()
	save_settings()
	settings_changed.emit()


func set_texture_quality(q: String) -> void:
	# Legacy entry point: the texture selector is merged into the quality preset.
	set_quality_preset(q)


func set_vsync(on: bool) -> void:
	vsync_enabled = on
	apply_vsync()
	save_settings()
	settings_changed.emit()


func set_fps_limit(fps: int) -> void:
	if not FPS_OPTIONS.has(fps):
		return
	fps_limit = fps
	apply_fps()
	save_settings()
	settings_changed.emit()


func set_mouse_sensitivity(value: float) -> void:
	mouse_sensitivity = clampf(value, SENS_OPTIONS[0], SENS_OPTIONS[SENS_OPTIONS.size() - 1])
	save_settings()
	settings_changed.emit()


func set_fullscreen(on: bool) -> void:
	fullscreen_enabled = on
	apply_fullscreen()
	save_settings()
	settings_changed.emit()


func apply_all() -> void:
	apply_vsync()
	apply_fps()
	apply_fullscreen()
	apply_quality_preset()


func apply_fullscreen() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var current: DisplayServer.WindowMode = DisplayServer.window_get_mode()
	if fullscreen_enabled:
		if current != DisplayServer.WINDOW_MODE_FULLSCREEN:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		return
	var was_fullscreen: bool = current == DisplayServer.WINDOW_MODE_FULLSCREEN or current == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
	if current != DisplayServer.WINDOW_MODE_WINDOWED:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	if was_fullscreen:
		_restore_windowed_geometry()


func _restore_windowed_geometry() -> void:
	var screen: int = DisplayServer.window_get_current_screen()
	var usable: Rect2i = DisplayServer.screen_get_usable_rect(screen)
	var target: Vector2i = WINDOWED_SIZE
	if usable.size.x > 0 and usable.size.y > 0:
		target = Vector2i(mini(target.x, usable.size.x), mini(target.y, usable.size.y))
	DisplayServer.window_set_size(target)
	if usable.size.x > 0 and usable.size.y > 0:
		DisplayServer.window_set_position(usable.position + (usable.size - target) / 2)


func apply_vsync() -> void:
	var mode: DisplayServer.VSyncMode = DisplayServer.VSYNC_ENABLED if vsync_enabled else DisplayServer.VSYNC_DISABLED
	DisplayServer.window_set_vsync_mode(mode)


func apply_fps() -> void:
	Engine.max_fps = fps_limit


func apply_quality_preset() -> void:
	var vp: Viewport = get_viewport()
	if vp == null:
		return
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	vp.scaling_3d_scale = float(quality_settings()["render_scale"])


func apply_texture_quality() -> void:
	# Legacy alias for the merged quality preset.
	apply_quality_preset()
