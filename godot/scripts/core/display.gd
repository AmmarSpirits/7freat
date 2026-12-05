class_name Display
## Display mode (windowed / borderless fullscreen / exclusive fullscreen) and windowed size.
## Applied immediately, saved in settings.cfg ("display" section) and restored at start-up.
## The UI uses the project's canvas_items stretch with "expand" aspect on a 1600 x 900 base, so every
## window size and aspect ratio keeps the HUD at its designed proportions (no stretching): wider
## screens get more horizontal room, taller ones more vertical room, anchors (incl. RTL) stay put.

const MODES := ["windowed", "borderless", "fullscreen"]
const MODE_NAMES := {"windowed": "Windowed", "borderless": "Borderless", "fullscreen": "Fullscreen"}
## windowed sizes offered (only those that fit the current screen are listed)
const SIZES := [Vector2i(1280, 720), Vector2i(1600, 900), Vector2i(1920, 1080), Vector2i(2560, 1440)]

## Small windows: the 1600 × 900 base would shrink text below ~10 px at 1024 × 768. The UI never drops below
## this fraction of its designed size; the logical canvas grows instead (the HUD has room up to 1280 × 720).
const MIN_UI_SCALE := 0.8
const BASE := Vector2(1600, 900)

static var mode := "windowed"
static var size := Vector2i(1600, 900)
static var _loaded := false

static func load_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.load(I18n.SETTINGS)
	mode = String(cfg.get_value("display", "mode", ""))
	if not mode in MODES:
		mode = ""
	size = Vector2i(int(cfg.get_value("display", "width", 1600)), int(cfg.get_value("display", "height", 900)))
	_loaded = true

static func save() -> void:
	var cfg := ConfigFile.new()
	cfg.load(I18n.SETTINGS)
	cfg.set_value("display", "mode", mode)
	cfg.set_value("display", "width", size.x)
	cfg.set_value("display", "height", size.y)
	cfg.save(I18n.SETTINGS)

## start-up: apply the saved choice (first run keeps the project default, a maximised window)
static func apply_saved() -> void:
	load_settings()
	if mode == "":
		mode = current_mode()
		return
	apply(mode, size, false)

## what the window is in right now
static func current_mode() -> String:
	match DisplayServer.window_get_mode():
		DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN:
			return "fullscreen"
		DisplayServer.WINDOW_MODE_FULLSCREEN:
			return "borderless"
	return "windowed"

static func screen_size() -> Vector2i:
	return DisplayServer.screen_get_usable_rect(DisplayServer.window_get_current_screen()).size

## windowed sizes that fit on this screen (always at least the smallest)
static func sizes() -> Array:
	var scr := screen_size()
	var out := []
	for s in SIZES:
		if s.x <= scr.x and s.y <= scr.y:
			out.append(s)
	if out.is_empty():
		out.append(SIZES[0])
	return out

static func set_mode(m: String) -> void:
	apply(m, size)

static func set_size(s: Vector2i) -> void:
	apply("windowed", s)

static func apply(m: String, s: Vector2i, persist := true) -> void:
	if not m in MODES:
		return
	mode = m
	size = s
	if DisplayServer.get_name() == "headless":
		if persist:
			save()
		return
	var win := DisplayServer.MAIN_WINDOW_ID
	match m:
		"windowed":
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED, win)
			DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false, win)
			var scr := DisplayServer.screen_get_usable_rect(DisplayServer.window_get_current_screen(win))
			var sz := Vector2i(mini(s.x, scr.size.x), mini(s.y, scr.size.y))
			DisplayServer.window_set_size(sz, win)
			DisplayServer.window_set_position(scr.position + (scr.size - sz) / 2, win)
		"borderless":
			# Godot's "fullscreen" is a borderless window covering the screen (fast alt-tab)
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN, win)
		"fullscreen":
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN, win)
	_restore_mouse.call_deferred(Input.mouse_mode)
	if persist:
		save()

## a mode switch can drop the OS cursor capture (Windows releases it when the window is recreated):
## put it back the way the game had it, and park the cursor in the middle of the new window
static func _restore_mouse(was: Input.MouseMode) -> void:
	var vp := (Engine.get_main_loop() as SceneTree).root
	vp.warp_mouse(vp.get_visible_rect().size / 2)
	if was == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE   # force a fresh capture on the new window
	Input.mouse_mode = was

## F11 / Alt+Enter: fullscreen <-> the last windowed state
static func toggle_fullscreen() -> void:
	apply("windowed" if current_mode() != "windowed" else "borderless", size)

## keeps 2D UI at least MIN_UI_SCALE of its designed size (3D is unaffected by canvas_items scaling)
static func fit_ui_scale() -> void:
	var root := (Engine.get_main_loop() as SceneTree).root
	var ws := Vector2(root.size)
	if ws.x < 1 or ws.y < 1:
		return
	var r := minf(ws.x / BASE.x, ws.y / BASE.y)
	var f := maxf(1.0, MIN_UI_SCALE / r)
	if absf(root.content_scale_factor - f) > 0.001:
		root.content_scale_factor = f

static func watch_ui_scale() -> void:
	var root := (Engine.get_main_loop() as SceneTree).root
	if not root.size_changed.is_connected(fit_ui_scale):
		root.size_changed.connect(fit_ui_scale)
	fit_ui_scale()
