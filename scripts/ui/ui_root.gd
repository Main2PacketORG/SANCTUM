extends CanvasLayer
## Entire UI built in code: main menu (photo backdrop, settings, co-op lobby), HUD, pause, game over, win.

signal solo_requested
signal open_host_requested
signal open_join_requested
signal join_submitted(ip: String, pname: String)
signal host_start_requested(pname: String)
signal coop_cancel_requested
signal resume_requested
signal restart_requested
signal menu_requested
signal quit_requested
signal start_match_requested

const COL_BG := Color(0.045, 0.05, 0.06, 0.94)
const COL_RED := Color(0.72, 0.1, 0.09)
const COL_RED_BRIGHT := Color(0.95, 0.16, 0.12)
const COL_BONE := Color(0.9, 0.88, 0.82)
const COL_DIM := Color(0.62, 0.62, 0.6)
const COL_GLASS := Color(0.026, 0.028, 0.034, 0.965)
const COL_RED_SOFT := Color(0.86, 0.36, 0.3)
const COL_LINE := Color(0.32, 0.088, 0.076, 0.62)
const COL_TEXT_SOFT := Color(0.8, 0.78, 0.74)
const COL_TEXT_MUTE := Color(0.55, 0.55, 0.56)
const MENU_BG_TEX := "res://assets/ui/menu_bg.png"
const JSCARE_TEX := "res://assets/ui/death_jumpscare.png"
const JSCARE_HOLD := 1.55
const JSCARE_FADE := 0.35
const CONTROLS_LIST: Array = [
	["W A S D", "Mover"],
	["MOUSE", "Olhar"],
	["SHIFT", "Correr"],
	["ESPAÇO", "Pular"],
	["CTRL / C", "Agachar"],
	["E", "Interagir"],
	["F", "Lanterna"],
	["ESC", "Pausar"],
]
const VIGNETTE_SHADER := """
shader_type canvas_item;
void fragment() {
	vec2 c = UV - 0.5;
	float d = length(c * vec2(1.08, 1.22));
	float v = smoothstep(0.30, 0.86, d);
	float side = smoothstep(0.40, 0.52, abs(c.x)) * 0.10;
	float scan = (0.5 + 0.5 * sin(UV.y * 460.0 * 3.14159265)) * 0.022;
	float a = clamp(v * 0.86 + side + scan, 0.0, 0.97);
	COLOR = vec4(0.0, 0.0, 0.0, a);
}
"""
const GRAIN_SHADER := """
shader_type canvas_item;
render_mode blend_add, unshaded;
uniform float grain_strength : hint_range(0.0, 0.2) = 0.06;
uniform float flicker_strength : hint_range(0.0, 0.3) = 0.075;
float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}
void fragment() {
	vec2 px = floor(FRAGCOORD.xy);
	float t = floor(TIME * 22.0);
	float n = hash(px + vec2(t * 13.7, t * 7.3));
	float grain = max(n - 0.45, 0.0) * grain_strength;
	vec3 col = vec3(grain);
	float flick = 0.5 + 0.5 * sin(TIME * 2.1) * sin(TIME * 6.7 + 1.3);
	float burst = smoothstep(0.90, 1.0, sin(TIME * 11.0) * 0.5 + 0.5);
	float tube = smoothstep(0.62, 0.02, distance(UV, vec2(0.61, 0.19)));
	float amp = flicker_strength * (0.26 + 0.74 * (1.0 - flick)) + burst * 0.07;
	col += vec3(0.62, 0.055, 0.04) * amp * (0.42 + 0.58 * tube);
	col += vec3(0.16, 0.018, 0.018) * (0.5 + 0.5 * sin(TIME * 0.7)) * 0.05;
	COLOR = vec4(col, 1.0);
}
"""

# --- fonts ---------------------------------------------------------------
var _f_title: Font
var _f_head: Font
var _f_bold: Font
var _f_btn: Font
var _f_semi_sp: Font
var _f_body: Font
var _f_mono: Font

# --- menu state ----------------------------------------------------------
var menu_root: Control
var menu_main: Control
var menu_buttons: VBoxContainer
var menu_title_box: VBoxContainer
var bg_tex: TextureRect
var modal_dim: ColorRect
var menu_btn_solo: Button
var menu_btn_multiplayer: Button
var menu_btn_settings: Button
var menu_btn_quit: Button
var _top_dot: ColorRect
var _menu_bg_t: float = 0.0
var _modal: String = ""

# --- settings panel ------------------------------------------------------
var settings_center: CenterContainer
var settings_panel: PanelContainer
var _lbl_quality: Label
var _lbl_fullscreen: Label
var _lbl_vsync: Label
var _lbl_fps: Label
var _lbl_sens: Label
var _set_first_focus: Button

# --- co-op panel ---------------------------------------------------------
var coop_center: CenterContainer
var coop_panel: PanelContainer
var coop_title: Label
var coop_kicker: Label
var coop_name_row: HBoxContainer
var coop_body: Label
var name_edit: LineEdit
var ip_row: HBoxContainer
var ip_edit: LineEdit
var coop_status_box: PanelContainer
var coop_status: Label
var lobby_list: Label
var coop_primary: Button
var coop_join_btn: Button
var coop_back: Button
var coop_mode: String = ""

# --- HUD / pause / game over / win ---------------------------------------
var hud_root: Control
var pause_root: Control
var dead_root: Control
var win_root: Control
var objective_label: Label
var objective_counter: Label
var inventory_label: Label
var prompt_panel: PanelContainer
var prompt_label: Label
var message_panel: PanelContainer
var message_label: Label
var battery_fill: ColorRect
var battery_back: ColorRect
var battery_label: Label
var stamina_fill: ColorRect
var stamina_back: ColorRect
var stamina_label: Label
var room_label: Label
var crosshair: ColorRect
var hidden_label: Label
var hint_label: Label
var pause_coop_note: Label
var dead_sub: Label
var win_sub: Label
var _message_time: float = 0.0
var _prompt_cache: String = ""
var _battery_pct_cache: int = -999
var _battery_has_cache: bool = false
var _stamina_pct_cache: int = -999
var _room_cache: String = ""
var _dmg_flash: float = 0.0
var coop_mode_active: bool = false
var jumpscare_root: Control
var jumpscare_img: TextureRect
var jumpscare_flash: ColorRect
var _jumpscare_active: bool = false
var _jumpscare_t: float = 0.0


func _ready() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ensure_fonts()
	_build_menu()
	_build_settings()
	_build_coop()
	_build_hud()
	_build_pause()
	_build_dead()
	_build_win()
	_build_jumpscare()
	GameState.objective_changed.connect(_on_objective_changed)
	GameState.inventory_changed.connect(_on_inventory_changed)
	GameState.message_requested.connect(show_message)
	Settings.settings_changed.connect(_on_settings_changed)
	show_menu()


# =========================================================================
# Fonts / small builders
# =========================================================================

func _make_sys_font(names: Array[String], weight: int, stretch: int, glyph_spacing: int) -> Font:
	var sf := SystemFont.new()
	sf.font_names = PackedStringArray(names)
	sf.font_weight = weight
	sf.font_stretch = stretch
	sf.allow_system_fallback = true
	sf.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	sf.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_AUTO
	if glyph_spacing == 0:
		return sf
	var fv := FontVariation.new()
	fv.base_font = sf
	fv.spacing_glyph = glyph_spacing
	return fv


func _ensure_fonts() -> void:
	if _f_title != null:
		return
	var sans: Array[String] = ["Bahnschrift", "Segoe UI", "Arial", "DejaVu Sans", "Liberation Sans"]
	_f_body = _make_sys_font(sans, 400, 100, 0)
	_f_bold = _make_sys_font(sans, 700, 100, 0)
	_f_btn = _make_sys_font(sans, 700, 96, 2)
	_f_head = _make_sys_font(sans, 800, 92, 2)
	_f_semi_sp = _make_sys_font(sans, 600, 100, 2)
	_f_title = _make_sys_font(["Bahnschrift", "Impact", "Arial Black", "DejaVu Sans"], 800, 82, 4)
	_f_mono = _make_sys_font(["Consolas", "Cascadia Mono", "Lucida Console", "Courier New"], 700, 100, 1)


func _label_ex(text: String, size: int, col: Color, font: Font) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	return l


func _add_text_shadow(l: Label, col: Color = Color(0, 0, 0, 0.7), ox: int = 2, oy: int = 2) -> void:
	l.add_theme_color_override("font_shadow_color", col)
	l.add_theme_constant_override("shadow_offset_x", ox)
	l.add_theme_constant_override("shadow_offset_y", oy)


func _add_text_outline(l: Label, col: Color, size: int) -> void:
	l.add_theme_color_override("font_outline_color", col)
	l.add_theme_constant_override("outline_size", size)


func _spacer(h: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


func _h_line(soft: bool = false) -> ColorRect:
	var r := ColorRect.new()
	r.color = Color(0.24, 0.08, 0.07, 0.32) if soft else COL_LINE
	r.custom_minimum_size = Vector2(0, 1)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


func _v_line() -> ColorRect:
	var r := ColorRect.new()
	r.color = Color(0.26, 0.075, 0.065, 0.55)
	r.custom_minimum_size = Vector2(1, 0)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


func _accent_bar(w: float) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var b1 := ColorRect.new()
	b1.color = COL_RED_BRIGHT
	b1.custom_minimum_size = Vector2(w, 4)
	row.add_child(b1)
	var b2 := ColorRect.new()
	b2.color = Color(0.36, 0.07, 0.055, 0.9)
	b2.custom_minimum_size = Vector2(46, 4)
	row.add_child(b2)
	return row


func _sb(bg: Color, border_col: Color, bw: int, radius: int, pad_h: int, pad_v: int, glow_col: Color = Color(0, 0, 0, 0), glow_size: int = 0, pad_left: int = -1, pad_right: int = -1) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border_col
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad_h if pad_left < 0 else pad_left
	sb.content_margin_right = pad_h if pad_right < 0 else pad_right
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	if glow_size > 0:
		sb.shadow_color = glow_col
		sb.shadow_size = glow_size
		sb.shadow_offset = Vector2.ZERO
	return sb


func _panel_style() -> StyleBoxFlat:
	var sb := _sb(COL_GLASS, Color(0.34, 0.078, 0.066, 0.92), 1, 2, 0, 0, Color(0, 0, 0, 0.55), 26)
	sb.border_width_left = 3
	sb.shadow_offset = Vector2(0, 12)
	return sb


func _sub_panel_style() -> StyleBoxFlat:
	return _sb(Color(0.043, 0.045, 0.054, 0.9), Color(0.17, 0.13, 0.13, 0.85), 1, 2, 16, 14)


func _value_style() -> StyleBoxFlat:
	return _sb(Color(0.042, 0.044, 0.052, 0.96), Color(0.24, 0.1, 0.09, 0.9), 1, 2, 12, 6)


func _wire_btn_sfx(b: Button) -> void:
	b.pressed.connect(func(): AudioManager.play_2d("ui_click", -6.0))
	b.mouse_entered.connect(func(): AudioManager.play_2d("ui_hover", -14.0))
	b.focus_entered.connect(func(): AudioManager.play_2d("ui_hover", -14.0))


func _focus_later(ctrl: Control) -> void:
	if ctrl == null:
		return
	ctrl.call_deferred("grab_focus")


# =========================================================================
# Legacy helpers kept for HUD / pause / dead / win
# =========================================================================

func _style(bg: Color, border: Color = Color(0, 0, 0, 0), bw: int = 0, radius: int = 4, pad: int = 12) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad
	sb.content_margin_right = pad
	sb.content_margin_top = pad * 0.7
	sb.content_margin_bottom = pad * 0.7
	return sb


func _make_label(text: String, size: int, col: Color = COL_BONE) -> Label:
	var l := Label.new()
	l.text = text
	if _f_body != null:
		l.add_theme_font_override("font", _f_body)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	return l


func _style_button(b: Button, primary: bool = false, size: int = 22) -> void:
	var normal_bg: Color = Color(0.48, 0.05, 0.04, 0.97) if primary else Color(0.052, 0.054, 0.064, 0.94)
	var normal_bd: Color = Color(0.95, 0.34, 0.26, 0.62) if primary else Color(0.36, 0.1, 0.085, 0.92)
	var normal_glow: Color = Color(0.5, 0.04, 0.03, 0.3) if primary else Color(0, 0, 0, 0)
	var normal_glow_sz: int = 10 if primary else 0
	var hover_bg: Color = Color(0.68, 0.075, 0.055, 1.0) if primary else Color(0.16, 0.042, 0.036, 0.97)
	var hover_bd: Color = Color(1.0, 0.56, 0.46, 0.92) if primary else Color(0.95, 0.22, 0.17, 0.95)
	var hover_glow: Color = Color(0.72, 0.07, 0.05, 0.5) if primary else Color(0.55, 0.06, 0.05, 0.4)
	var press_bg: Color = Color(0.3, 0.03, 0.025, 1.0) if primary else Color(0.28, 0.04, 0.035, 0.98)
	b.add_theme_stylebox_override("normal", _sb(normal_bg, normal_bd, 1, 2, 22, 12, normal_glow, normal_glow_sz))
	b.add_theme_stylebox_override("hover", _sb(hover_bg, hover_bd, 1, 2, 22, 12, hover_glow, 16))
	b.add_theme_stylebox_override("pressed", _sb(press_bg, hover_bd, 1, 2, 22, 12))
	b.add_theme_stylebox_override("focus", _sb(hover_bg, hover_bd, 1, 2, 22, 12, hover_glow, 16))
	b.add_theme_stylebox_override("disabled", _sb(Color(0.04, 0.04, 0.046, 0.82), Color(0.16, 0.16, 0.17, 0.8), 1, 2, 22, 12))
	if _f_btn != null:
		b.add_theme_font_override("font", _f_btn)
	b.add_theme_font_size_override("font_size", size)
	b.add_theme_color_override("font_color", Color(0.98, 0.94, 0.88) if primary else COL_BONE)
	b.add_theme_color_override("font_hover_color", Color(1, 1, 1))
	b.add_theme_color_override("font_pressed_color", Color(1, 0.92, 0.88))
	b.add_theme_color_override("font_focus_color", Color(1, 1, 1))
	b.add_theme_color_override("font_hover_pressed_color", Color(1, 0.92, 0.88))
	b.add_theme_color_override("font_disabled_color", Color(0.42, 0.42, 0.44))
	b.custom_minimum_size = Vector2(360, 54)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND


func _make_button(text: String, primary: bool = false, size: int = 22) -> Button:
	var b := Button.new()
	b.text = text
	_style_button(b, primary, size)
	b.pressed.connect(func(): AudioManager.play_2d("ui_click", -6.0))
	b.mouse_entered.connect(func(): AudioManager.play_2d("ui_hover", -14.0))
	b.focus_entered.connect(func(): AudioManager.play_2d("ui_hover", -14.0))
	return b


func _input_style(le: LineEdit) -> void:
	if _f_bold != null:
		le.add_theme_font_override("font", _f_bold)
	le.add_theme_font_size_override("font_size", 20)
	le.add_theme_stylebox_override("normal", _sb(Color(0.04, 0.042, 0.05, 0.96), Color(0.26, 0.11, 0.1, 0.9), 1, 2, 14, 10))
	le.add_theme_stylebox_override("focus", _sb(Color(0.055, 0.055, 0.065, 0.98), Color(0.95, 0.22, 0.17, 0.95), 1, 2, 14, 10, Color(0.5, 0.05, 0.04, 0.35), 10))
	le.add_theme_color_override("font_color", COL_BONE)
	le.add_theme_color_override("font_placeholder_color", Color(0.45, 0.44, 0.46))
	le.add_theme_color_override("caret_color", Color(0.95, 0.35, 0.28))
	le.add_theme_color_override("selection_color", Color(0.55, 0.1, 0.08, 0.65))
	le.custom_minimum_size = Vector2(420, 48)


# =========================================================================
# Main menu
# =========================================================================

func _grad_tex(cols: Array, offs: Array, horizontal: bool, w: int, h: int) -> GradientTexture2D:
	var g := Gradient.new()
	g.colors = PackedColorArray(cols)
	g.offsets = PackedFloat32Array(offs)
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.width = w
	gt.height = h
	gt.fill_from = Vector2(0, 0)
	gt.fill_to = Vector2(1, 0) if horizontal else Vector2(0, 1)
	return gt


func _fx_rect(node_name: String, code: String) -> ColorRect:
	var r := ColorRect.new()
	r.name = node_name
	r.color = Color.WHITE
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = code
	var mat := ShaderMaterial.new()
	mat.shader = sh
	r.material = mat
	return r


func _build_menu() -> void:
	menu_root = Control.new()
	menu_root.name = "Menu"
	menu_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	menu_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(menu_root)

	# --- fullscreen photo backdrop with slow drift -------------------------
	var bg_clip := Control.new()
	bg_clip.name = "BgClip"
	bg_clip.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg_clip.clip_contents = true
	bg_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	menu_root.add_child(bg_clip)

	bg_tex = TextureRect.new()
	bg_tex.name = "BgPhoto"
	bg_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if MENU_BG_TEX != "" and ResourceLoader.exists(MENU_BG_TEX):
		bg_tex.texture = load(MENU_BG_TEX) as Texture2D
	bg_clip.add_child(bg_tex)
	var vp0: Vector2 = get_viewport().get_visible_rect().size
	if vp0.x < 1.0 or vp0.y < 1.0:
		vp0 = Vector2(1600, 900)
	bg_tex.size = vp0 * 1.10
	bg_tex.position = -vp0 * 0.05

	# --- film look: vignette + additive grain / red tube flicker -----------
	menu_root.add_child(_fx_rect("FxVignette", VIGNETTE_SHADER))
	menu_root.add_child(_fx_rect("FxGrain", GRAIN_SHADER))

	# --- readability gradients over the photo ------------------------------
	var left_grad := TextureRect.new()
	left_grad.name = "LeftShade"
	left_grad.texture = _grad_tex(
		[Color(0.008, 0.008, 0.012, 0.94), Color(0.008, 0.008, 0.012, 0.9), Color(0.008, 0.008, 0.012, 0.66), Color(0.008, 0.008, 0.012, 0.24), Color(0.008, 0.008, 0.012, 0.0)],
		[0.0, 0.3, 0.46, 0.6, 0.75], true, 256, 4)
	left_grad.stretch_mode = TextureRect.STRETCH_SCALE
	left_grad.set_anchors_preset(Control.PRESET_FULL_RECT)
	left_grad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	menu_root.add_child(left_grad)

	var top_grad := TextureRect.new()
	top_grad.texture = _grad_tex(
		[Color(0.006, 0.006, 0.01, 0.72), Color(0.006, 0.006, 0.01, 0.26), Color(0.006, 0.006, 0.01, 0.0)],
		[0.0, 0.5, 1.0], false, 4, 128)
	top_grad.stretch_mode = TextureRect.STRETCH_SCALE
	top_grad.anchor_right = 1.0
	top_grad.anchor_bottom = 0.0
	top_grad.offset_bottom = 170
	top_grad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	menu_root.add_child(top_grad)

	var bottom_grad := TextureRect.new()
	bottom_grad.texture = _grad_tex(
		[Color(0.006, 0.006, 0.01, 0.0), Color(0.006, 0.006, 0.01, 0.42), Color(0.006, 0.006, 0.01, 0.9)],
		[0.0, 0.55, 1.0], false, 4, 128)
	bottom_grad.stretch_mode = TextureRect.STRETCH_SCALE
	bottom_grad.anchor_top = 1.0
	bottom_grad.anchor_right = 1.0
	bottom_grad.anchor_bottom = 1.0
	bottom_grad.offset_top = -270
	bottom_grad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	menu_root.add_child(bottom_grad)

	# --- foreground menu layer (hidden while a modal panel is open) --------
	menu_main = Control.new()
	menu_main.name = "MenuMain"
	menu_main.set_anchors_preset(Control.PRESET_FULL_RECT)
	menu_main.mouse_filter = Control.MOUSE_FILTER_IGNORE
	menu_root.add_child(menu_main)

	# --- title block (top-left) ---------------------------------------------
	menu_title_box = VBoxContainer.new()
	menu_title_box.name = "TitleBox"
	menu_title_box.offset_left = 86
	menu_title_box.offset_top = 44
	menu_title_box.offset_right = 1010
	menu_title_box.offset_bottom = 400
	menu_title_box.add_theme_constant_override("separation", 4)
	menu_title_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	menu_main.add_child(menu_title_box)

	var kicker_row := HBoxContainer.new()
	kicker_row.add_theme_constant_override("separation", 10)
	kicker_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var kicker_sq := ColorRect.new()
	kicker_sq.color = COL_RED_BRIGHT
	kicker_sq.custom_minimum_size = Vector2(9, 9)
	kicker_sq.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	kicker_row.add_child(kicker_sq)
	var kicker := _label_ex("NÍVEL 0  //  ARQUIVO 013", 14, COL_RED_SOFT, _f_mono)
	_add_text_shadow(kicker, Color(0, 0, 0, 0.7), 1, 1)
	kicker_row.add_child(kicker)
	menu_title_box.add_child(kicker_row)

	var title := _label_ex("SANCTUM", 168, Color(0.94, 0.91, 0.85), _f_title)
	_add_text_outline(title, Color(0.17, 0.022, 0.02, 1.0), 14)
	_add_text_shadow(title, Color(0.4, 0.025, 0.02, 0.8), 6, 7)
	menu_title_box.add_child(title)

	var bar_holder := HBoxContainer.new()
	bar_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar_holder.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	menu_title_box.add_child(bar_holder)
	bar_holder.add_child(_accent_bar(372.0))

	menu_title_box.add_child(_spacer(6.0))

	var sub := _label_ex("VOCÊ NÃO DEVERIA ESTAR AQUI", 29, Color(0.91, 0.88, 0.82), _f_semi_sp)
	_add_text_shadow(sub, Color(0, 0, 0, 0.85), 2, 2)
	menu_title_box.add_child(sub)

	menu_title_box.add_child(_spacer(3.0))
	var tag := _label_ex("BACKROOMS INTERDITADO  •  TERROR EM CO-OP 1–4 JOGADORES", 14, Color(0.84, 0.42, 0.36), _f_mono)
	_add_text_shadow(tag, Color(0, 0, 0, 0.8), 1, 1)
	menu_title_box.add_child(tag)

	# --- top-right security readout -----------------------------------------
	var cam_row := HBoxContainer.new()
	cam_row.name = "CamReadout"
	cam_row.anchor_left = 1.0
	cam_row.anchor_right = 1.0
	cam_row.offset_left = -430
	cam_row.offset_right = -46
	cam_row.offset_top = 50
	cam_row.offset_bottom = 74
	cam_row.alignment = BoxContainer.ALIGNMENT_END
	cam_row.add_theme_constant_override("separation", 10)
	cam_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	menu_main.add_child(cam_row)
	var cam_lbl := _label_ex("CÂMERAS 03/12  •  SINAL INSTÁVEL", 13, Color(0.76, 0.4, 0.35, 0.9), _f_mono)
	cam_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_add_text_shadow(cam_lbl, Color(0, 0, 0, 0.8), 1, 1)
	cam_row.add_child(cam_lbl)
	_top_dot = ColorRect.new()
	_top_dot.color = Color(0.95, 0.18, 0.13)
	_top_dot.custom_minimum_size = Vector2(8, 8)
	_top_dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_top_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cam_row.add_child(_top_dot)

	# --- menu buttons (bottom-left) ------------------------------------------
	menu_buttons = VBoxContainer.new()
	menu_buttons.name = "MenuButtons"
	menu_buttons.anchor_left = 0.0
	menu_buttons.anchor_right = 0.0
	menu_buttons.anchor_top = 1.0
	menu_buttons.anchor_bottom = 1.0
	menu_buttons.offset_left = 86
	menu_buttons.offset_right = 566
	menu_buttons.offset_top = -412
	menu_buttons.offset_bottom = -112
	menu_buttons.grow_vertical = Control.GROW_DIRECTION_BEGIN
	menu_buttons.add_theme_constant_override("separation", 12)
	menu_buttons.mouse_filter = Control.MOUSE_FILTER_IGNORE
	menu_main.add_child(menu_buttons)

	menu_btn_solo = _make_menu_button("01", "UM JOGADOR", true)
	menu_btn_solo.pressed.connect(func(): solo_requested.emit())
	menu_buttons.add_child(menu_btn_solo)

	menu_btn_multiplayer = _make_menu_button("02", "MULTIPLAYER", false)
	menu_btn_multiplayer.pressed.connect(_open_coop_choose)
	menu_buttons.add_child(menu_btn_multiplayer)

	menu_btn_settings = _make_menu_button("03", "CONFIGURAÇÕES", false)
	menu_btn_settings.pressed.connect(_open_settings)
	menu_buttons.add_child(menu_btn_settings)

	menu_btn_quit = _make_menu_button("04", "SAIR", false)
	menu_btn_quit.pressed.connect(func(): quit_requested.emit())
	menu_buttons.add_child(menu_btn_quit)

	# --- footer hints ---------------------------------------------------------
	var foot_l := _label_ex("SETAS / MOUSE: NAVEGAR   •   ENTER: CONFIRMAR", 12, Color(0.55, 0.53, 0.53, 0.9), _f_mono)
	foot_l.anchor_top = 1.0
	foot_l.anchor_bottom = 1.0
	foot_l.offset_left = 88
	foot_l.offset_top = -44
	foot_l.offset_right = 760
	foot_l.offset_bottom = -24
	_add_text_shadow(foot_l, Color(0, 0, 0, 0.8), 1, 1)
	menu_main.add_child(foot_l)

	var foot_r := _label_ex("SANCTUM  //  PORTA 7777 UDP  //  REDE LOCAL", 12, Color(0.55, 0.53, 0.53, 0.9), _f_mono)
	_add_text_shadow(foot_r, Color(0, 0, 0, 0.8), 1, 1)
	foot_r.anchor_left = 1.0
	foot_r.anchor_right = 1.0
	foot_r.anchor_top = 1.0
	foot_r.anchor_bottom = 1.0
	foot_r.offset_left = -620
	foot_r.offset_right = -46
	foot_r.offset_top = -44
	foot_r.offset_bottom = -24
	foot_r.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	menu_main.add_child(foot_r)

	# --- modal dim (blocks the menu while a panel is open) -------------------
	modal_dim = ColorRect.new()
	modal_dim.name = "ModalDim"
	modal_dim.color = Color(0.006, 0.006, 0.01, 0.66)
	modal_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	modal_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	modal_dim.visible = false
	menu_root.add_child(modal_dim)


func _make_menu_button(idx: String, text: String, primary: bool = false) -> Button:
	var b := Button.new()
	b.text = text
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.focus_mode = Control.FOCUS_ALL
	b.custom_minimum_size = Vector2(0, 66)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_override("font", _f_btn)
	b.add_theme_font_size_override("font_size", 24)
	if primary:
		b.add_theme_stylebox_override("normal", _sb(Color(0.47, 0.045, 0.038, 0.97), Color(0.96, 0.34, 0.26, 0.6), 1, 2, 22, 8, Color(0.52, 0.04, 0.03, 0.34), 12, 74))
		b.add_theme_stylebox_override("hover", _sb(Color(0.68, 0.07, 0.052, 1.0), Color(1.0, 0.56, 0.46, 0.9), 1, 2, 22, 8, Color(0.75, 0.07, 0.05, 0.5), 22, 74))
		b.add_theme_stylebox_override("focus", _sb(Color(0.68, 0.07, 0.052, 1.0), Color(1.0, 0.56, 0.46, 0.9), 1, 2, 22, 8, Color(0.75, 0.07, 0.05, 0.5), 22, 74))
		b.add_theme_stylebox_override("pressed", _sb(Color(0.32, 0.03, 0.025, 1.0), Color(0.95, 0.34, 0.26, 0.6), 1, 2, 22, 8, Color(0, 0, 0, 0), 0, 74))
		b.add_theme_color_override("font_color", Color(1.0, 0.94, 0.88))
	else:
		b.add_theme_stylebox_override("normal", _sb(Color(0.028, 0.03, 0.037, 0.82), Color(0.34, 0.085, 0.072, 0.85), 1, 2, 22, 8, Color(0, 0, 0, 0), 0, 74))
		b.add_theme_stylebox_override("hover", _sb(Color(0.125, 0.036, 0.03, 0.95), Color(0.94, 0.22, 0.17, 0.95), 1, 2, 22, 8, Color(0.6, 0.06, 0.05, 0.42), 16, 74))
		b.add_theme_stylebox_override("focus", _sb(Color(0.125, 0.036, 0.03, 0.95), Color(0.94, 0.22, 0.17, 0.95), 1, 2, 22, 8, Color(0.6, 0.06, 0.05, 0.42), 16, 74))
		b.add_theme_stylebox_override("pressed", _sb(Color(0.3, 0.04, 0.035, 0.98), Color(0.94, 0.22, 0.17, 0.95), 1, 2, 22, 8, Color(0, 0, 0, 0), 0, 74))
		b.add_theme_color_override("font_color", COL_BONE)
	b.add_theme_stylebox_override("disabled", _sb(Color(0.035, 0.036, 0.042, 0.8), Color(0.16, 0.14, 0.14, 0.8), 1, 2, 22, 8, Color(0, 0, 0, 0), 0, 74))
	b.add_theme_color_override("font_hover_color", Color(1, 0.98, 0.95))
	b.add_theme_color_override("font_focus_color", Color(1, 0.98, 0.95))
	b.add_theme_color_override("font_pressed_color", Color(1, 0.93, 0.88))
	b.add_theme_color_override("font_hover_pressed_color", Color(1, 0.93, 0.88))
	b.add_theme_color_override("font_disabled_color", Color(0.45, 0.45, 0.45))

	var idx_col: Color = Color(1.0, 0.84, 0.78, 0.95) if primary else Color(0.86, 0.38, 0.32, 0.92)
	var il := Label.new()
	il.name = "Idx"
	il.text = idx
	il.mouse_filter = Control.MOUSE_FILTER_IGNORE
	il.add_theme_font_override("font", _f_mono)
	il.add_theme_font_size_override("font_size", 15)
	il.add_theme_color_override("font_color", idx_col)
	il.anchor_top = 0.5
	il.anchor_bottom = 0.5
	il.offset_left = 28
	il.offset_right = 64
	il.offset_top = -12
	il.offset_bottom = 12
	il.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	il.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	b.add_child(il)

	var bar := ColorRect.new()
	bar.name = "Accent"
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.color = Color(0.98, 0.36, 0.28) if primary else Color(0.7, 0.12, 0.1, 0.92)
	bar.anchor_left = 0.0
	bar.anchor_right = 0.0
	bar.anchor_top = 0.0
	bar.anchor_bottom = 1.0
	bar.offset_left = 0.0
	bar.offset_right = 5.0 if primary else 4.0
	b.add_child(bar)

	b.set_meta("primary", primary)
	b.set_meta("hovered", false)
	b.resized.connect(func(): b.pivot_offset = Vector2(0.0, b.size.y * 0.5))
	b.mouse_entered.connect(func():
		b.set_meta("hovered", true)
		_refresh_menu_btn(b)
		AudioManager.play_2d("ui_hover", -13.0)
	)
	b.mouse_exited.connect(func():
		b.set_meta("hovered", false)
		_refresh_menu_btn(b)
	)
	b.focus_entered.connect(func():
		_refresh_menu_btn(b)
		AudioManager.play_2d("ui_hover", -13.0)
	)
	b.focus_exited.connect(func(): _refresh_menu_btn(b))
	b.pressed.connect(func(): AudioManager.play_2d("ui_click", -6.0))
	return b


func _refresh_menu_btn(b: Button) -> void:
	if not is_instance_valid(b):
		return
	var primary: bool = bool(b.get_meta("primary", false))
	var hot: bool = bool(b.get_meta("hovered", false)) or b.has_focus()
	var old_tw: Variant = b.get_meta("tw") if b.has_meta("tw") else null
	if old_tw is Tween and (old_tw as Tween).is_valid():
		(old_tw as Tween).kill()
	if not b.is_inside_tree():
		return
	var tw := create_tween().set_parallel(true).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(b, "scale", Vector2(1.035, 1.035) if hot else Vector2.ONE, 0.16)
	var bar := b.get_node_or_null("Accent") as ColorRect
	if bar != null:
		var bar_w: float = 14.0 if primary else 12.0
		if not hot:
			bar_w = 5.0 if primary else 4.0
		var bar_col: Color
		if primary:
			bar_col = Color(1.0, 0.9, 0.82) if hot else Color(0.98, 0.36, 0.28)
		else:
			bar_col = Color(1.0, 0.34, 0.27) if hot else Color(0.7, 0.12, 0.1, 0.92)
		tw.tween_property(bar, "offset_right", bar_w, 0.16)
		tw.tween_property(bar, "color", bar_col, 0.16)
	var idx := b.get_node_or_null("Idx") as Label
	if idx != null:
		tw.tween_property(idx, "modulate", Color(1.35, 1.22, 1.15) if hot else Color.WHITE, 0.16)
	b.set_meta("tw", tw)


func _update_menu_bg(delta: float) -> void:
	_menu_bg_t += delta
	if bg_tex != null:
		var vp: Vector2 = get_viewport().get_visible_rect().size
		if vp.x < 1.0 or vp.y < 1.0:
			return
		var base: Vector2 = vp * 1.10
		bg_tex.size = base
		var k: float = 1.0 + 0.022 * (0.5 + 0.5 * sin(_menu_bg_t * 0.11))
		bg_tex.scale = Vector2(k, k)
		var slack: Vector2 = base * k - vp
		var drift := Vector2(sin(_menu_bg_t * 0.071) * vp.x * 0.012, cos(_menu_bg_t * 0.053) * vp.y * 0.010)
		bg_tex.position = -slack * 0.5 + drift
	if _top_dot != null:
		_top_dot.modulate.a = 0.3 + 0.7 * (0.5 + 0.5 * sin(_menu_bg_t * 3.1))


func _open_settings() -> void:
	_modal = "settings"
	coop_panel.visible = false
	coop_center.visible = false
	coop_mode = ""
	menu_main.visible = false
	menu_buttons.visible = false
	modal_dim.visible = true
	settings_center.visible = true
	settings_panel.visible = true
	_sync_settings_labels()
	_focus_later(_set_first_focus)


func _close_settings() -> void:
	settings_panel.visible = false
	settings_center.visible = false
	modal_dim.visible = false
	menu_main.visible = true
	menu_buttons.visible = true
	_modal = ""
	_focus_later(menu_btn_settings)


# =========================================================================
# Settings panel
# =========================================================================

func _section_label(text: String) -> Label:
	var l := _label_ex(text, 15, COL_RED_SOFT, _f_bold)
	return l


func _make_key_chip(text: String, min_w: float = 0.0) -> PanelContainer:
	var pc := PanelContainer.new()
	var sb := _sb(Color(0.095, 0.1, 0.115, 0.96), Color(0.34, 0.33, 0.34, 0.75), 1, 3, 10, 5)
	sb.border_width_bottom = 2
	pc.add_theme_stylebox_override("panel", sb)
	pc.custom_minimum_size = Vector2(min_w, 0)
	pc.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := _label_ex(text, 14, Color(0.88, 0.85, 0.8), _f_mono)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	pc.add_child(l)
	return pc


func _arrow_tex(step: int) -> ImageTexture:
	var s: int = 22
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	for y in s:
		for x in s:
			var fx: float = float(x) + 0.5 - float(s) * 0.5
			var fy: float = float(y) + 0.5 - float(s) * 0.5
			var tip_x: float = -6.4 if step < 0 else 6.4
			var base_x: float = 5.6 if step < 0 else -5.6
			var t: float = (fx - tip_x) / (base_x - tip_x)
			var cov: float = 0.0
			if t >= 0.0 and t <= 1.0:
				var hh: float = t * 6.4
				cov = clampf(hh - absf(fy) + 0.55, 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, cov))
	return ImageTexture.create_from_image(img)


func _make_arrow_button(step: int) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_ALL
	b.custom_minimum_size = Vector2(44, 44)
	b.icon = _arrow_tex(step)
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_stylebox_override("normal", _sb(Color(0.055, 0.057, 0.066, 0.96), Color(0.3, 0.1, 0.09, 0.9), 1, 2, 4, 4))
	b.add_theme_stylebox_override("hover", _sb(Color(0.2, 0.05, 0.045, 0.98), Color(0.95, 0.25, 0.2, 0.95), 1, 2, 4, 4, Color(0.6, 0.06, 0.05, 0.45), 12))
	b.add_theme_stylebox_override("pressed", _sb(Color(0.32, 0.045, 0.04, 1.0), Color(0.95, 0.25, 0.2, 0.95), 1, 2, 4, 4))
	b.add_theme_stylebox_override("focus", _sb(Color(0.2, 0.05, 0.045, 0.98), Color(0.95, 0.25, 0.2, 0.95), 1, 2, 4, 4, Color(0.6, 0.06, 0.05, 0.45), 12))
	b.add_theme_stylebox_override("disabled", _sb(Color(0.04, 0.04, 0.045, 0.8), Color(0.16, 0.16, 0.17, 0.8), 1, 2, 4, 4))
	b.add_theme_color_override("icon_normal_color", Color(0.86, 0.82, 0.78))
	b.add_theme_color_override("icon_hover_color", Color(1, 1, 1))
	b.add_theme_color_override("icon_focus_color", Color(1, 1, 1))
	b.add_theme_color_override("icon_pressed_color", Color(1, 0.86, 0.8))
	b.add_theme_color_override("icon_hover_pressed_color", Color(1, 0.86, 0.8))
	b.add_theme_color_override("icon_disabled_color", Color(0.4, 0.4, 0.42))
	b.add_theme_constant_override("icon_max_width", 22)
	_wire_btn_sfx(b)
	return b


func _make_cycle_row(title_text: String, caption_text: String, on_prev: Callable, on_next: Callable) -> Dictionary:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.custom_minimum_size = Vector2(0, 66)
	var texts := VBoxContainer.new()
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texts.add_theme_constant_override("separation", 1)
	texts.alignment = BoxContainer.ALIGNMENT_CENTER
	texts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(texts)
	var t := _label_ex(title_text, 21, COL_BONE, _f_bold)
	texts.add_child(t)
	var c := _label_ex(caption_text, 13, COL_TEXT_MUTE, _f_body)
	texts.add_child(c)
	var prev := _make_arrow_button(-1)
	prev.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	prev.pressed.connect(on_prev)
	row.add_child(prev)
	var val_box := PanelContainer.new()
	val_box.add_theme_stylebox_override("panel", _value_style())
	val_box.custom_minimum_size = Vector2(146, 42)
	val_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	val_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(val_box)
	var val := _label_ex("", 19, Color(1.0, 0.93, 0.87), _f_bold)
	val.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	val.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	val_box.add_child(val)
	var nxt := _make_arrow_button(1)
	nxt.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	nxt.pressed.connect(on_next)
	row.add_child(nxt)
	return {"row": row, "value": val, "prev": prev, "next": nxt}


func _build_settings() -> void:
	settings_center = CenterContainer.new()
	settings_center.name = "SettingsCenter"
	settings_center.set_anchors_preset(Control.PRESET_FULL_RECT)
	settings_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	settings_center.visible = false
	menu_root.add_child(settings_center)

	settings_panel = PanelContainer.new()
	settings_panel.name = "SettingsPanel"
	settings_panel.add_theme_stylebox_override("panel", _panel_style())
	settings_panel.visible = false
	settings_center.add_child(settings_panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 46)
	margin.add_theme_constant_override("margin_right", 46)
	margin.add_theme_constant_override("margin_top", 30)
	margin.add_theme_constant_override("margin_bottom", 28)
	settings_panel.add_child(margin)

	var root_v := VBoxContainer.new()
	root_v.add_theme_constant_override("separation", 12)
	margin.add_child(root_v)

	root_v.add_child(_label_ex("SISTEMA  //  CONFIGURAÇÕES", 13, COL_RED_SOFT, _f_mono))
	var title := _label_ex("CONFIGURAÇÕES", 44, COL_BONE, _f_head)
	_add_text_shadow(title, Color(0.3, 0.02, 0.02, 0.7), 3, 3)
	root_v.add_child(title)
	root_v.add_child(_accent_bar(92.0))
	root_v.add_child(_h_line())
	root_v.add_child(_spacer(2.0))

	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 32)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_v.add_child(body)

	# left column: graphics options
	var col_l := VBoxContainer.new()
	col_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col_l.size_flags_stretch_ratio = 1.08
	col_l.custom_minimum_size = Vector2(470, 0)
	col_l.add_theme_constant_override("separation", 0)
	body.add_child(col_l)
	col_l.add_child(_section_label("GRÁFICOS"))
	col_l.add_child(_spacer(6.0))

	var r_qual := _make_cycle_row("QUALIDADE", "Preset gráfico: 3D, sombras, SSAO e efeitos", func(): _cycle_quality(-1), func(): _cycle_quality(1))
	col_l.add_child(r_qual["row"])
	_lbl_quality = r_qual["value"]
	_set_first_focus = r_qual["prev"]
	col_l.add_child(_h_line(true))

	var r_full := _make_cycle_row("TELA CHEIA", "Modo de exibição: janela ou tela cheia", func(): _cycle_fullscreen(), func(): _cycle_fullscreen())
	col_l.add_child(r_full["row"])
	_lbl_fullscreen = r_full["value"]
	col_l.add_child(_h_line(true))

	var r_vsync := _make_cycle_row("V-SYNC", "Sincronização vertical (evita rasgos de imagem)", func(): _cycle_vsync(), func(): _cycle_vsync())
	col_l.add_child(r_vsync["row"])
	_lbl_vsync = r_vsync["value"]
	col_l.add_child(_h_line(true))

	var r_fps := _make_cycle_row("LIMITE DE FPS", "Taxa máxima de quadros por segundo", func(): _cycle_fps(-1), func(): _cycle_fps(1))
	col_l.add_child(r_fps["row"])
	_lbl_fps = r_fps["value"]
	col_l.add_child(_h_line(true))

	var r_sens := _make_cycle_row("SENSIBILIDADE", "Velocidade de rotação da câmera com o mouse", func(): _cycle_sens(-1), func(): _cycle_sens(1))
	col_l.add_child(r_sens["row"])
	_lbl_sens = r_sens["value"]
	col_l.add_child(_h_line(true))
	col_l.add_child(_spacer(10.0))
	var note := _label_ex("As alterações são aplicadas na hora e salvas automaticamente.", 13, COL_TEXT_MUTE, _f_body)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col_l.add_child(note)

	body.add_child(_v_line())

	# right column: controls
	var col_r := VBoxContainer.new()
	col_r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col_r.size_flags_stretch_ratio = 0.92
	col_r.custom_minimum_size = Vector2(420, 0)
	col_r.add_theme_constant_override("separation", 0)
	body.add_child(col_r)
	col_r.add_child(_section_label("CONTROLES DO JOGO"))
	col_r.add_child(_spacer(6.0))
	var ctrl_box := PanelContainer.new()
	ctrl_box.add_theme_stylebox_override("panel", _sub_panel_style())
	col_r.add_child(ctrl_box)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 9)
	ctrl_box.add_child(grid)
	for pair in CONTROLS_LIST:
		var keys: String = str(pair[0])
		var action: String = str(pair[1])
		grid.add_child(_make_key_chip(keys, 126.0))
		var al := _label_ex(action, 19, COL_TEXT_SOFT, _f_body)
		al.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		al.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		grid.add_child(al)

	root_v.add_child(_spacer(4.0))
	root_v.add_child(_h_line())
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 12)
	root_v.add_child(footer)
	var back := _make_button("VOLTAR", true, 21)
	back.custom_minimum_size = Vector2(250, 54)
	back.pressed.connect(_close_settings)
	footer.add_child(back)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(sp)
	footer.add_child(_make_key_chip("ESC", 56.0))
	var esc_lbl := _label_ex("Fechar", 14, COL_TEXT_MUTE, _f_body)
	esc_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	footer.add_child(esc_lbl)


func _on_settings_changed() -> void:
	if _lbl_quality != null:
		_sync_settings_labels()


func _sync_settings_labels() -> void:
	if _lbl_quality == null or _lbl_fullscreen == null or _lbl_vsync == null or _lbl_fps == null or _lbl_sens == null:
		return
	var opts: Array[String] = Settings.QUALITY_OPTIONS
	var qi: int = opts.find(Settings.quality_preset)
	if qi < 0:
		qi = opts.size() - 1
	_lbl_quality.text = Settings.QUALITY_LABELS[qi]
	_lbl_fullscreen.text = "Tela Cheia" if Settings.fullscreen_enabled else "Janela"
	_lbl_vsync.text = "Ativado" if Settings.vsync_enabled else "Desativado"
	_lbl_fps.text = str(Settings.fps_limit) + " FPS"
	var s := "%.2f" % Settings.mouse_sensitivity
	while s.ends_with("0"):
		s = s.substr(0, s.length() - 1)
	if s.ends_with("."):
		s += "0"
	_lbl_sens.text = s + "x"


func _flash_value(lbl: Label) -> void:
	if lbl == null:
		return
	lbl.modulate = Color(1.0, 0.68, 0.58)
	var tw := create_tween()
	tw.tween_property(lbl, "modulate", Color.WHITE, 0.32).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _cycle_quality(step: int) -> void:
	var opts: Array[String] = Settings.QUALITY_OPTIONS
	var i: int = wrapi(opts.find(Settings.quality_preset) + step, 0, opts.size())
	Settings.set_quality_preset(opts[i])
	_flash_value(_lbl_quality)


func _cycle_fullscreen() -> void:
	Settings.set_fullscreen(not Settings.fullscreen_enabled)
	_flash_value(_lbl_fullscreen)


func _cycle_vsync() -> void:
	Settings.set_vsync(not Settings.vsync_enabled)
	_flash_value(_lbl_vsync)


func _cycle_fps(step: int) -> void:
	var opts: Array[int] = Settings.FPS_OPTIONS
	var i: int = wrapi(opts.find(Settings.fps_limit) + step, 0, opts.size())
	Settings.set_fps_limit(opts[i])
	_flash_value(_lbl_fps)


func _cycle_sens(step: int) -> void:
	var opts: Array[float] = Settings.SENS_OPTIONS
	var best_i := 0
	var best_d := 1e9
	for j in range(opts.size()):
		var d: float = absf(opts[j] - Settings.mouse_sensitivity)
		if d < best_d:
			best_d = d
			best_i = j
	var i: int = wrapi(best_i + step, 0, opts.size())
	Settings.set_mouse_sensitivity(opts[i])
	_flash_value(_lbl_sens)


# =========================================================================
# Co-op / multiplayer panel
# =========================================================================

func _build_coop() -> void:
	coop_center = CenterContainer.new()
	coop_center.name = "CoopCenter"
	coop_center.set_anchors_preset(Control.PRESET_FULL_RECT)
	coop_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	coop_center.visible = false
	menu_root.add_child(coop_center)

	coop_panel = PanelContainer.new()
	coop_panel.name = "CoopPanel"
	coop_panel.add_theme_stylebox_override("panel", _panel_style())
	coop_panel.custom_minimum_size = Vector2(920, 0)
	coop_panel.visible = false
	coop_center.add_child(coop_panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 46)
	margin.add_theme_constant_override("margin_right", 46)
	margin.add_theme_constant_override("margin_top", 30)
	margin.add_theme_constant_override("margin_bottom", 28)
	coop_panel.add_child(margin)

	var root_v := VBoxContainer.new()
	root_v.add_theme_constant_override("separation", 12)
	margin.add_child(root_v)

	coop_kicker = _label_ex("REDE LOCAL  //  CO-OP 1–4 JOGADORES", 13, COL_RED_SOFT, _f_mono)
	root_v.add_child(coop_kicker)
	coop_title = _label_ex("MULTIPLAYER", 44, COL_BONE, _f_head)
	_add_text_shadow(coop_title, Color(0.3, 0.02, 0.02, 0.7), 3, 3)
	root_v.add_child(coop_title)
	root_v.add_child(_accent_bar(92.0))
	root_v.add_child(_h_line())
	root_v.add_child(_spacer(2.0))

	coop_name_row = HBoxContainer.new()
	coop_name_row.add_theme_constant_override("separation", 14)
	root_v.add_child(coop_name_row)
	var nl := _label_ex("SEU NOME", 14, Color(0.82, 0.62, 0.57), _f_bold)
	nl.custom_minimum_size = Vector2(124, 0)
	nl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	coop_name_row.add_child(nl)
	name_edit = LineEdit.new()
	_input_style(name_edit)
	name_edit.text = "Segurança"
	name_edit.max_length = 16
	name_edit.custom_minimum_size = Vector2(0, 48)
	name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	coop_name_row.add_child(name_edit)

	ip_row = HBoxContainer.new()
	ip_row.add_theme_constant_override("separation", 14)
	root_v.add_child(ip_row)
	var il := _label_ex("IP DO HOST", 14, Color(0.82, 0.62, 0.57), _f_bold)
	il.custom_minimum_size = Vector2(124, 0)
	il.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	ip_row.add_child(il)
	ip_edit = LineEdit.new()
	_input_style(ip_edit)
	ip_edit.placeholder_text = "ex: 26.12.34.56"
	ip_edit.custom_minimum_size = Vector2(0, 48)
	ip_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ip_row.add_child(ip_edit)

	coop_body = _label_ex("", 18, COL_TEXT_SOFT, _f_body)
	coop_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	coop_body.custom_minimum_size = Vector2(820, 0)
	coop_body.add_theme_constant_override("line_spacing", 4)
	root_v.add_child(coop_body)

	coop_status_box = PanelContainer.new()
	var st_sb := _sb(Color(0.075, 0.03, 0.028, 0.84), Color(0.42, 0.1, 0.08, 0.82), 1, 2, 14, 10)
	coop_status_box.add_theme_stylebox_override("panel", st_sb)
	coop_status_box.visible = false
	root_v.add_child(coop_status_box)
	coop_status = _label_ex("", 18, Color(0.95, 0.76, 0.32), _f_bold)
	coop_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	coop_status.custom_minimum_size = Vector2(790, 0)
	coop_status_box.add_child(coop_status)

	lobby_list = _label_ex("", 19, COL_BONE, _f_bold)
	lobby_list.add_theme_constant_override("line_spacing", 6)
	lobby_list.visible = false
	root_v.add_child(lobby_list)

	var btns := HBoxContainer.new()
	btns.add_theme_constant_override("separation", 12)
	root_v.add_child(btns)
	coop_primary = _make_button("CRIAR SALA", true, 21)
	coop_primary.custom_minimum_size = Vector2(270, 54)
	btns.add_child(coop_primary)
	coop_join_btn = _make_button("ENTRAR EM SALA", false, 20)
	coop_join_btn.custom_minimum_size = Vector2(250, 54)
	btns.add_child(coop_join_btn)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btns.add_child(sp)
	coop_back = _make_button("VOLTAR", false, 20)
	coop_back.custom_minimum_size = Vector2(180, 54)
	btns.add_child(coop_back)

	coop_primary.pressed.connect(_on_coop_primary)
	coop_join_btn.pressed.connect(func(): open_join_requested.emit())
	coop_back.pressed.connect(func():
		coop_cancel_requested.emit()
		_close_coop()
	)
	ip_edit.text_submitted.connect(func(_t): _on_coop_primary())


func _show_coop_panel() -> void:
	_modal = "coop"
	settings_panel.visible = false
	settings_center.visible = false
	modal_dim.visible = true
	menu_main.visible = false
	menu_buttons.visible = false
	coop_center.visible = true
	coop_panel.visible = true


func _open_coop_choose() -> void:
	_show_coop_panel()
	coop_mode = "choose"
	coop_kicker.text = "REDE LOCAL  //  CO-OP 1–4 JOGADORES"
	coop_title.text = "MULTIPLAYER"
	coop_name_row.visible = true
	ip_row.visible = false
	coop_join_btn.visible = true
	coop_join_btn.disabled = false
	coop_body.text = "Jogue com até 4 sobreviventes no mesmo Nível 0.\nCrie uma sala para ser o anfitrião ou entre na sala de um amigo pelo Radmin VPN (porta 7777 UDP)."
	set_coop_status("")
	lobby_list.text = ""
	lobby_list.visible = false
	coop_primary.text = "CRIAR SALA"
	coop_primary.disabled = false
	_focus_later(coop_primary)


func open_coop_host(ips: Array[String]) -> void:
	_show_coop_panel()
	coop_mode = "host"
	coop_kicker.text = "REDE LOCAL  //  ANFITRIÃO"
	coop_title.text = "CRIAR SALA CO-OP"
	coop_name_row.visible = true
	ip_row.visible = false
	coop_join_btn.visible = false
	var lines := "Compartilhe seu IP do Radmin VPN com seus amigos (porta 7777 UDP):\n"
	if ips.is_empty():
		lines += "  • 127.0.0.1 (rede local)"
	else:
		for a in ips:
			var tag := "  ← Radmin VPN" if a.begins_with("26.") else ""
			lines += "  • " + a + tag + "\n"
	lines += "\nRede: Radmin VPN. Todos precisam estar conectados na mesma rede."
	coop_body.text = lines
	set_coop_status("")
	lobby_list.text = ""
	lobby_list.visible = false
	coop_primary.text = "ABRIR SALA"
	coop_primary.disabled = false
	_focus_later(coop_primary)


func open_coop_join() -> void:
	_show_coop_panel()
	coop_mode = "join"
	coop_kicker.text = "REDE LOCAL  //  CLIENTE"
	coop_title.text = "ENTRAR EM SALA"
	coop_name_row.visible = true
	ip_row.visible = true
	coop_join_btn.visible = false
	coop_body.text = "Digite o IP do Radmin VPN do anfitrião (aquele mostrado por ele ao criar a sala)."
	set_coop_status("")
	lobby_list.text = ""
	lobby_list.visible = false
	coop_primary.text = "CONECTAR"
	coop_primary.disabled = false
	ip_edit.grab_focus.call_deferred()


func _on_coop_primary() -> void:
	var pname := name_edit.text.strip_edges()
	if pname == "":
		pname = "Segurança"
	if coop_mode == "choose":
		open_host_requested.emit()
	elif coop_mode == "host":
		if coop_primary.text == "ABRIR SALA":
			host_start_requested.emit(pname)
		elif coop_primary.text.begins_with("INICIAR"):
			AudioManager.play_2d("ui_start", -4.0)
			start_match_requested.emit()
		else:
			coop_cancel_requested.emit()
			_close_coop()
	elif coop_mode == "join":
		var ip := ip_edit.text.strip_edges()
		if ip == "":
			set_coop_status("Digite o IP do anfitrião.", Color(0.95, 0.3, 0.25))
			return
		join_submitted.emit(ip, pname)


func _close_coop() -> void:
	coop_panel.visible = false
	coop_center.visible = false
	modal_dim.visible = settings_panel.visible
	menu_main.visible = not settings_panel.visible
	menu_buttons.visible = not settings_panel.visible
	coop_mode = ""
	_modal = "settings" if settings_panel.visible else ""
	_focus_later(menu_btn_multiplayer)


func set_coop_status(text: String, color: Color = Color(0.95, 0.76, 0.32)) -> void:
	coop_status.add_theme_color_override("font_color", color)
	coop_status.text = text
	coop_status_box.visible = text != ""


func set_lobby(players: Dictionary, is_host: bool) -> void:
	if coop_mode == "" or coop_mode == "choose":
		return
	var lines := "JOGADORES NA SALA (" + str(players.size()) + "/4):\n"
	for id in players.keys():
		var nm := str(players[id].get("name", "?"))
		var you := "  (você)" if id == 1 and is_host else ""
		lines += "  • " + nm + you + "\n"
	lobby_list.text = lines
	lobby_list.visible = true
	if coop_mode == "host":
		coop_primary.disabled = false
		coop_primary.text = "INICIAR PARTIDA (" + str(players.size()) + ")"
	else:
		coop_primary.disabled = true
		coop_primary.text = "AGUARDANDO ANFITRIÃO..."
	set_coop_status("Sala aberta na porta 7777. Aguardando jogadores..." if is_host else "Conectado! Aguardando o anfitrião iniciar...", Color(0.55, 0.85, 0.6))


func _unhandled_input(event: InputEvent) -> void:
	if menu_root == null or not menu_root.visible:
		return
	if event.is_action_pressed("ui_cancel") and _modal != "":
		get_viewport().set_input_as_handled()
		if _modal == "settings":
			_close_settings()
		elif _modal == "coop":
			coop_cancel_requested.emit()
			_close_coop()


# =========================================================================
# HUD
# =========================================================================

func _build_hud() -> void:
	hud_root = Control.new()
	hud_root.name = "HUD"
	hud_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(hud_root)

	crosshair = ColorRect.new()
	crosshair.color = Color(0.92, 0.9, 0.85, 0.55)
	crosshair.set_anchors_preset(Control.PRESET_CENTER)
	crosshair.custom_minimum_size = Vector2(4, 4)
	crosshair.size = Vector2(4, 4)
	crosshair.offset_left = -2
	crosshair.offset_top = -2
	crosshair.offset_right = 2
	crosshair.offset_bottom = 2
	crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_root.add_child(crosshair)

	# Objective panel (top-left)
	var obj_panel := PanelContainer.new()
	obj_panel.add_theme_stylebox_override("panel", _style(Color(0.03, 0.035, 0.045, 0.78), Color(0.42, 0.07, 0.06), 1, 3, 14))
	obj_panel.position = Vector2(24, 22)
	obj_panel.custom_minimum_size = Vector2(520, 0)
	obj_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_root.add_child(obj_panel)
	var ov := VBoxContainer.new()
	ov.add_theme_constant_override("separation", 2)
	obj_panel.add_child(ov)
	objective_counter = _make_label("OBJETIVO 1/8", 15, Color(0.85, 0.22, 0.18))
	ov.add_child(objective_counter)
	objective_label = _make_label("", 22, COL_BONE)
	objective_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	objective_label.custom_minimum_size = Vector2(490, 0)
	ov.add_child(objective_label)

	# Inventory (top-right)
	var inv_panel := PanelContainer.new()
	inv_panel.add_theme_stylebox_override("panel", _style(Color(0.03, 0.035, 0.045, 0.72), Color(0.2, 0.2, 0.22), 1, 3, 12))
	inv_panel.anchor_left = 1.0
	inv_panel.anchor_right = 1.0
	inv_panel.offset_left = -330
	inv_panel.offset_right = -24
	inv_panel.offset_top = 22
	inv_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_root.add_child(inv_panel)
	var iv := VBoxContainer.new()
	inv_panel.add_child(iv)
	iv.add_child(_make_label("ITENS", 14, Color(0.85, 0.22, 0.18)))
	inventory_label = _make_label("Nenhum item", 18, COL_BONE)
	inventory_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	inventory_label.custom_minimum_size = Vector2(270, 0)
	iv.add_child(inventory_label)

	# Bottom-left: room + battery
	var bl := VBoxContainer.new()
	bl.anchor_top = 1.0
	bl.anchor_bottom = 1.0
	bl.offset_left = 28
	bl.offset_top = -160
	bl.offset_right = 520
	bl.offset_bottom = -24
	bl.add_theme_constant_override("separation", 8)
	bl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_root.add_child(bl)
	room_label = _make_label("Sala de Espera", 20, Color(0.78, 0.76, 0.7))
	bl.add_child(room_label)
	var b_row := HBoxContainer.new()
	b_row.add_theme_constant_override("separation", 10)
	bl.add_child(b_row)
	b_row.add_child(_make_label("BATERIA", 14, COL_DIM))
	battery_back = ColorRect.new()
	battery_back.color = Color(0.12, 0.12, 0.14, 0.9)
	battery_back.custom_minimum_size = Vector2(200, 14)
	battery_back.size = Vector2(200, 14)
	b_row.add_child(battery_back)
	battery_fill = ColorRect.new()
	battery_fill.color = Color(0.92, 0.78, 0.3)
	battery_fill.position = Vector2(2, 2)
	battery_fill.size = Vector2(196, 10)
	battery_back.add_child(battery_fill)
	battery_label = _make_label("100%", 15, COL_BONE)
	b_row.add_child(battery_label)

	# stamina row
	var s_row := HBoxContainer.new()
	s_row.add_theme_constant_override("separation", 10)
	bl.add_child(s_row)
	s_row.add_child(_make_label("STAMINA", 14, COL_DIM))
	stamina_back = ColorRect.new()
	stamina_back.color = Color(0.12, 0.12, 0.14, 0.9)
	stamina_back.custom_minimum_size = Vector2(200, 14)
	stamina_back.size = Vector2(200, 14)
	s_row.add_child(stamina_back)
	stamina_fill = ColorRect.new()
	stamina_fill.color = Color(0.62, 0.78, 0.86)
	stamina_fill.position = Vector2(2, 2)
	stamina_fill.size = Vector2(196, 10)
	stamina_back.add_child(stamina_fill)
	stamina_label = _make_label("100%", 15, COL_BONE)
	s_row.add_child(stamina_label)

	# Interaction prompt (bottom-center)
	prompt_panel = PanelContainer.new()
	prompt_panel.add_theme_stylebox_override("panel", _style(Color(0.04, 0.04, 0.05, 0.86), COL_RED, 2, 4, 14))
	prompt_panel.anchor_left = 0.5
	prompt_panel.anchor_right = 0.5
	prompt_panel.anchor_top = 1.0
	prompt_panel.anchor_bottom = 1.0
	prompt_panel.offset_left = -280
	prompt_panel.offset_right = 280
	prompt_panel.offset_top = -190
	prompt_panel.offset_bottom = -138
	prompt_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	prompt_panel.visible = false
	hud_root.add_child(prompt_panel)
	prompt_label = _make_label("", 21, COL_BONE)
	prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt_panel.add_child(prompt_label)

	# Message box
	message_panel = PanelContainer.new()
	message_panel.add_theme_stylebox_override("panel", _style(Color(0.04, 0.04, 0.05, 0.88), Color(0.5, 0.42, 0.25), 1, 4, 16))
	message_panel.anchor_left = 0.5
	message_panel.anchor_right = 0.5
	message_panel.anchor_top = 1.0
	message_panel.anchor_bottom = 1.0
	message_panel.offset_left = -460
	message_panel.offset_right = 460
	message_panel.offset_top = -300
	message_panel.offset_bottom = -210
	message_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	message_panel.visible = false
	hud_root.add_child(message_panel)
	message_label = _make_label("", 20, Color(0.93, 0.9, 0.82))
	message_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	message_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	message_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	message_panel.add_child(message_label)

	hidden_label = _make_label("ESCONDIDO — E para sair", 22, Color(0.8, 0.78, 0.7))
	hidden_label.anchor_left = 0.5
	hidden_label.anchor_right = 0.5
	hidden_label.anchor_top = 1.0
	hidden_label.anchor_bottom = 1.0
	hidden_label.offset_left = -200
	hidden_label.offset_right = 200
	hidden_label.offset_top = -70
	hidden_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hidden_label.visible = false
	hud_root.add_child(hidden_label)

	hint_label = _make_label("WASD mover  •  Shift correr  •  Espaço pular  •  Ctrl agachar  •  E interagir  •  F lanterna  •  Esc pausa", 14, Color(0.55, 0.55, 0.56))
	hint_label.anchor_left = 1.0
	hint_label.anchor_right = 1.0
	hint_label.anchor_top = 1.0
	hint_label.anchor_bottom = 1.0
	hint_label.offset_left = -720
	hint_label.offset_right = -24
	hint_label.offset_top = -40
	hint_label.offset_bottom = -18
	hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hud_root.add_child(hint_label)


# =========================================================================
# Pause / dead / win / jumpscare
# =========================================================================

func _build_pause() -> void:
	pause_root = Control.new()
	pause_root.name = "Pause"
	pause_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	pause_root.visible = false
	add_child(pause_root)
	var dim := ColorRect.new()
	dim.color = Color(0.01, 0.01, 0.014, 0.78)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	pause_root.add_child(dim)
	var vb := VBoxContainer.new()
	vb.position = Vector2(620, 220)
	vb.custom_minimum_size = Vector2(360, 0)
	vb.add_theme_constant_override("separation", 14)
	pause_root.add_child(vb)
	var t := _make_label("PAUSADO", 64, COL_BONE)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(t)
	var bar := ColorRect.new()
	bar.color = COL_RED
	bar.custom_minimum_size = Vector2(360, 4)
	vb.add_child(bar)
	pause_coop_note = _make_label("", 17, COL_DIM)
	pause_coop_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pause_coop_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pause_coop_note.custom_minimum_size = Vector2(360, 0)
	vb.add_child(pause_coop_note)
	var b1 := _make_button("CONTINUAR", true, 22)
	b1.pressed.connect(func(): resume_requested.emit())
	vb.add_child(b1)
	var b2 := _make_button("REINICIAR PARTIDA", false, 21)
	b2.pressed.connect(func(): restart_requested.emit())
	vb.add_child(b2)
	var b3 := _make_button("VOLTAR AO MENU", false, 21)
	b3.pressed.connect(func(): menu_requested.emit())
	vb.add_child(b3)
	var b4 := _make_button("SAIR DO JOGO", false, 21)
	b4.pressed.connect(func(): quit_requested.emit())
	vb.add_child(b4)


func _build_dead() -> void:
	dead_root = Control.new()
	dead_root.name = "Dead"
	dead_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	dead_root.visible = false
	add_child(dead_root)
	var dim := ColorRect.new()
	dim.color = Color(0.16, 0.008, 0.008, 0.86)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dead_root.add_child(dim)
	var ghost := _make_cover_tex()
	ghost.modulate = Color(0.9, 0.35, 0.3, 0.17)
	dead_root.add_child(ghost)
	var vb := VBoxContainer.new()
	vb.position = Vector2(500, 200)
	vb.custom_minimum_size = Vector2(600, 0)
	vb.add_theme_constant_override("separation", 16)
	dead_root.add_child(vb)
	var t := _make_label("ELE TE PEGOU", 92, Color(0.95, 0.12, 0.1))
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_color_override("font_outline_color", Color(0.1, 0, 0))
	t.add_theme_constant_override("outline_size", 12)
	vb.add_child(t)
	dead_sub = _make_label("O Nível 0 reivindicou mais uma alma.", 24, Color(0.9, 0.82, 0.78))
	dead_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(dead_sub)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 24)
	vb.add_child(gap)
	var b1 := _make_button("TENTAR NOVAMENTE", true, 24)
	b1.pressed.connect(func(): restart_requested.emit())
	vb.add_child(b1)
	var b2 := _make_button("VOLTAR AO MENU", false, 21)
	b2.pressed.connect(func(): menu_requested.emit())
	vb.add_child(b2)
	var b3 := _make_button("SAIR DO JOGO", false, 21)
	b3.pressed.connect(func(): quit_requested.emit())
	vb.add_child(b3)


func _build_win() -> void:
	win_root = Control.new()
	win_root.name = "Win"
	win_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	win_root.visible = false
	add_child(win_root)
	var dim := ColorRect.new()
	dim.color = Color(0.015, 0.03, 0.028, 0.9)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	win_root.add_child(dim)
	var vb := VBoxContainer.new()
	vb.position = Vector2(480, 190)
	vb.custom_minimum_size = Vector2(640, 0)
	vb.add_theme_constant_override("separation", 16)
	win_root.add_child(vb)
	var t := _make_label("VOCÊ ESCAPOU", 88, Color(0.86, 0.9, 0.82))
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_color_override("font_outline_color", Color(0.02, 0.08, 0.05))
	t.add_theme_constant_override("outline_size", 12)
	vb.add_child(t)
	win_sub = _make_label("O portão se fechou atrás de você. O Nível 0 ficou para trás.", 23, Color(0.72, 0.8, 0.74))
	win_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	win_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(win_sub)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 24)
	vb.add_child(gap)
	var b1 := _make_button("JOGAR NOVAMENTE", true, 24)
	b1.pressed.connect(func(): restart_requested.emit())
	vb.add_child(b1)
	var b2 := _make_button("VOLTAR AO MENU", false, 21)
	b2.pressed.connect(func(): menu_requested.emit())
	vb.add_child(b2)
	var b3 := _make_button("SAIR DO JOGO", false, 21)
	b3.pressed.connect(func(): quit_requested.emit())
	vb.add_child(b3)


func _make_cover_tex() -> TextureRect:
	var tr := TextureRect.new()
	tr.texture = load(JSCARE_TEX) as Texture2D
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	tr.set_anchors_preset(Control.PRESET_FULL_RECT)
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return tr


func _build_jumpscare() -> void:
	# Fullscreen death jumpscare: sits above everything (added last).
	jumpscare_root = Control.new()
	jumpscare_root.name = "Jumpscare"
	jumpscare_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	jumpscare_root.visible = false
	add_child(jumpscare_root)
	jumpscare_img = _make_cover_tex()
	jumpscare_root.add_child(jumpscare_img)
	jumpscare_flash = ColorRect.new()
	jumpscare_flash.color = Color(1.0, 0.08, 0.05, 0.0)
	jumpscare_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	jumpscare_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	jumpscare_root.add_child(jumpscare_flash)


func _stop_jumpscare() -> void:
	_jumpscare_active = false
	_jumpscare_t = 0.0
	if jumpscare_root != null:
		jumpscare_root.visible = false
	if jumpscare_img != null:
		jumpscare_img.scale = Vector2.ONE
		jumpscare_img.position = Vector2.ZERO
		jumpscare_img.rotation = 0.0
		jumpscare_img.modulate = Color.WHITE


func _start_jumpscare() -> void:
	_stop_jumpscare()
	_jumpscare_active = true
	_jumpscare_t = 0.0
	jumpscare_root.visible = true
	var vsize := get_viewport().get_visible_rect().size
	jumpscare_img.size = vsize
	jumpscare_img.pivot_offset = vsize * 0.5
	jumpscare_img.scale = Vector2(1.04, 1.04)
	jumpscare_img.modulate = Color.WHITE


func show_menu() -> void:
	_stop_jumpscare()
	menu_root.visible = true
	menu_main.visible = true
	menu_buttons.visible = true
	settings_panel.visible = false
	settings_center.visible = false
	coop_panel.visible = false
	coop_center.visible = false
	modal_dim.visible = false
	hud_root.visible = false
	pause_root.visible = false
	dead_root.visible = false
	win_root.visible = false
	coop_mode = ""
	_modal = ""
	_sync_settings_labels()
	_focus_later(menu_btn_solo)


func show_hud() -> void:
	_stop_jumpscare()
	menu_root.visible = false
	pause_root.visible = false
	dead_root.visible = false
	win_root.visible = false
	hud_root.visible = true
	_on_objective_changed(GameState.objective_index, GameState.get_objective_text())
	_on_inventory_changed()


func show_pause(paused: bool, coop: bool) -> void:
	pause_root.visible = paused
	pause_coop_note.text = "Co-op: a partida continua em andamento para os outros jogadores." if coop else ""


func show_dead() -> void:
	hud_root.visible = false
	pause_root.visible = false
	win_root.visible = false
	dead_root.visible = false
	_start_jumpscare()
	AudioManager.set_heartbeat(0.0)


func show_win() -> void:
	_stop_jumpscare()
	hud_root.visible = false
	pause_root.visible = false
	dead_root.visible = false
	win_root.visible = true
	win_sub.text = "O portão se fechou atrás de você. O Nível 0 ficou para trás.\nTempo: " + str(int(Time.get_ticks_msec() / 1000)) + "s - jogadores: " + str(maxi(1, NetManager.players.size()))
	AudioManager.set_heartbeat(0.0)


func _on_objective_changed(index: int, text: String) -> void:
	objective_counter.text = "OBJETIVO %d/%d" % [index + 1, GameState.OBJECTIVE_TEXTS.size()]
	objective_label.text = text


func _on_inventory_changed() -> void:
	var items := GameState.owned_items()
	if items.is_empty():
		inventory_label.text = "Nenhum item"
	else:
		inventory_label.text = "\n".join(items)


func show_message(text: String) -> void:
	message_label.text = text
	message_panel.visible = true
	message_panel.modulate.a = 1.0
	_message_time = 8.0
	AudioManager.play_2d("ui_hover", -12.0)


func set_prompt(text: String) -> void:
	if text == _prompt_cache:
		return
	_prompt_cache = text
	if text == "":
		prompt_panel.visible = false
	else:
		prompt_label.text = "[ E ]  " + text
		prompt_panel.visible = true


func set_battery(pct: float, has_flashlight: bool) -> void:
	var ip := int(pct)
	if ip == _battery_pct_cache and has_flashlight == _battery_has_cache:
		return
	_battery_pct_cache = ip
	_battery_has_cache = has_flashlight
	battery_fill.size.x = 196.0 * clampf(pct / 100.0, 0.0, 1.0)
	battery_fill.color = Color(0.92, 0.78, 0.3) if pct > 25.0 else Color(0.92, 0.22, 0.16)
	battery_label.text = ("%d%%" % ip) if has_flashlight else "—"


func set_stamina(pct: float) -> void:
	pct = clampf(pct, 0.0, 100.0)
	var ip := int(pct)
	if ip == _stamina_pct_cache:
		return
	_stamina_pct_cache = ip
	stamina_fill.size.x = 196.0 * (pct / 100.0)
	if pct <= 25.0:
		stamina_fill.color = Color(0.92, 0.22, 0.16)
	elif pct <= 50.0:
		stamina_fill.color = Color(0.88, 0.68, 0.3)
	else:
		stamina_fill.color = Color(0.62, 0.78, 0.86)
	stamina_label.text = "%d%%" % ip


func set_room(room: String) -> void:
	if room == _room_cache:
		return
	_room_cache = room
	room_label.text = room


func set_hidden(v: bool) -> void:
	hidden_label.visible = v


func hit_flash() -> void:
	_dmg_flash = 1.0


func _process(delta: float) -> void:
	if _message_time > 0.0:
		_message_time -= delta
		if _message_time < 1.0:
			message_panel.modulate.a = clampf(_message_time, 0.0, 1.0)
		if _message_time <= 0.0:
			message_panel.visible = false
	_dmg_flash = maxf(0.0, _dmg_flash - delta * 1.5)
	if menu_root != null and menu_root.visible:
		_update_menu_bg(delta)
	if _jumpscare_active:
		_jumpscare_t += delta
		var t := _jumpscare_t
		var vsize := get_viewport().get_visible_rect().size
		jumpscare_img.size = vsize
		jumpscare_img.pivot_offset = vsize * 0.5
		if t < JSCARE_HOLD:
			var k := t / JSCARE_HOLD
			var zoom := 1.04 + 0.42 * pow(k, 0.55)
			jumpscare_img.scale = Vector2(zoom, zoom)
			var amp := 34.0 * (1.0 - 0.45 * k)
			jumpscare_img.position = Vector2(
				sin(t * 71.0) * amp + sin(t * 137.0) * amp * 0.45,
				cos(t * 63.0) * amp + cos(t * 151.0) * amp * 0.45
			)
			jumpscare_img.rotation = sin(t * 47.0) * 0.03
			var flick := 0.5 + 0.5 * sin(t * 58.0)
			jumpscare_img.modulate = Color(1.0, 0.94 + 0.06 * flick, 0.94 + 0.06 * flick, 0.86 + 0.14 * flick)
			jumpscare_flash.color = Color(1.0, 0.1, 0.06, 0.22 * maxf(0.0, sin(t * 43.0)))
		else:
			if not dead_root.visible:
				dead_root.visible = true
			var f := clampf((t - JSCARE_HOLD) / JSCARE_FADE, 0.0, 1.0)
			jumpscare_img.scale = Vector2(1.46 + 0.08 * f, 1.46 + 0.08 * f)
			jumpscare_img.position = Vector2.ZERO
			jumpscare_img.rotation = 0.0
			jumpscare_img.modulate = Color(1, 1, 1, 1.0 - f)
			jumpscare_flash.color = Color(1.0, 0.1, 0.06, 0.0)
			if f >= 1.0:
				_stop_jumpscare()
