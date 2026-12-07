class_name Cinematic
extends CanvasLayer
## Reusable in-engine cinematic player.
##
## A cinematic is a coroutine `func(c: Cinematic)` that stages the real game (the city, the truck, the
## player's rig, the sites) and frames it with camera shots:
##   c.cut(pos, look)                      a fixed camera
##   c.move(p0, l0, p1, l1, dur)           a dolly / crane between two framings (eased)
##   c.track(node, off, look_off)          follow a node in its own frame (tracking shots, interiors)
##   c.watch(pos, node, look_off)          a fixed camera that pans to keep a node framed
## and paces itself with `if not await c.wait(sec): return` (wait returns false once skipped).
## Also: letterbox, title card, subtitles, slow motion, camera shake, fades.
##
## ENTER skips. Skipping only stops the staging: the `finish(skipped)` callback that every cinematic
## is played with always runs and puts the world in the gameplay state the cinematic ends on, so a
## skipped and a watched cinematic hand over identically.

signal finished(skipped: bool)

var skipped := false
var running := false
var elapsed := 0.0          # game seconds since the cinematic started (pauses with the pause menu)
var shot := {}              # the current camera shot (see _eval_shot)
var fov := 58.0             # current lens; shots may set "fov"
var shake_amp := 0.0

var _bars: Array[ColorRect] = []
var _box := 0.0             # letterbox 0..1
var _box_to := 1.0
var _fade: ColorRect
var _flash: ColorRect
var _fade_to := 0.0
var _fade_rate := 2.0
var _title: Label
var _title_sub: Label
var _title_a := 0.0
var _title_to := 0.0
var _sub_box: PanelContainer
var _sub_who: Label
var _sub_text: Label
var _sub_t := 0.0
var _hint: Label
var _slow_to := 1.0
var _slow_rate := 4.0
var _hud_was := true

func _init() -> void:
	layer = 30
	process_mode = Node.PROCESS_MODE_ALWAYS

func _ready() -> void:
	for top in [true, false]:
		var r := ColorRect.new()
		r.color = Color(0, 0, 0)
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		r.anchor_left = 0.0
		r.anchor_right = 1.0
		r.anchor_top = 0.0 if top else 1.0
		r.anchor_bottom = 0.0 if top else 1.0
		add_child(r)
		_bars.append(r)
	_fade = ColorRect.new()
	_fade.color = Color(0, 0, 0, 0)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_fade)
	_flash = ColorRect.new()
	_flash.color = Color(1, 1, 1, 0)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_flash)
	var tb := VBoxContainer.new()
	tb.set_anchors_preset(Control.PRESET_CENTER)
	tb.grow_horizontal = Control.GROW_DIRECTION_BOTH
	tb.grow_vertical = Control.GROW_DIRECTION_BOTH
	tb.alignment = BoxContainer.ALIGNMENT_CENTER
	tb.add_theme_constant_override("separation", 2)
	_title = UIKit.raw("", 96, Color(1, 1, 1), true)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.55))
	_title.add_theme_constant_override("shadow_offset_y", 3)
	_title_sub = UIKit.raw("", 22, Color(0.95, 0.86, 0.62), true)
	_title_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tb.add_child(_title)
	tb.add_child(_title_sub)
	tb.modulate.a = 0.0
	add_child(tb)
	# subtitles: speaker over the line, centred above the lower bar
	_sub_box = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0.0)
	_sub_box.add_theme_stylebox_override("panel", sb)
	_sub_box.anchor_left = 0.15
	_sub_box.anchor_right = 0.85
	_sub_box.anchor_top = 1.0
	_sub_box.anchor_bottom = 1.0
	var sv := VBoxContainer.new()
	sv.alignment = BoxContainer.ALIGNMENT_CENTER
	_sub_who = UIKit.raw("", 15, UIKit.SAND, true)
	_sub_who.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sub_text = UIKit.raw("", 22, Color(1, 1, 1), false)
	_sub_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sub_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_sub_text.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	_sub_text.add_theme_constant_override("shadow_offset_y", 2)
	sv.add_child(_sub_who)
	sv.add_child(_sub_text)
	_sub_box.add_child(sv)
	_sub_box.modulate.a = 0.0
	add_child(_sub_box)
	_hint = UIKit.raw(I18n.t("Enter — skip"), 13, Color(1, 1, 1, 0.55), false)
	_hint.anchor_left = 1.0
	_hint.anchor_right = 1.0
	_hint.anchor_top = 1.0
	_hint.anchor_bottom = 1.0
	_hint.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_hint.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(_hint)
	_layout()

## Play `seq` (a coroutine taking this Cinematic), then `finish(skipped)`. Returns when both are done.
func play(seq: Callable, finish: Callable) -> void:
	running = true
	skipped = false
	Game.cinematic = self
	var P: Player = Game.player
	P.controls = false
	Game.truck.controls = false
	if Game.hud:
		_hud_was = Game.hud.visible
		Game.hud.visible = false
	if not Game.autotest:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	await seq.call(self)
	Engine.time_scale = 1.0
	_slow_to = 1.0
	# the gameplay state this cinematic hands over to (identical whether watched or skipped)
	finish.call(skipped)
	shot = {}
	Game.cam.free_cam = null
	Game.cam.cam.fov = 62
	P.auto_move = null
	P.auto_run = false
	P.cine_action = ""
	P.controls = true
	Game.truck.controls = true
	Game.truck.auto = null
	if Game.hud:
		Game.hud.visible = _hud_was
	running = false
	Game.cinematic = null
	# the bars retract over the first moment of play
	_box_to = 0.0
	_title_to = 0.0
	_sub_t = 0.0
	_hint.visible = false
	finished.emit(skipped)
	# freed once the bars are gone; play() itself returns now, so the next cinematic can start at once
	get_tree().create_timer(0.8).timeout.connect(queue_free)

func skip() -> void:
	if running and not skipped:
		skipped = true
		Engine.time_scale = 1.0
		_slow_to = 1.0
		Sfx.play("ui", null, 0.5)

func _input(e: InputEvent) -> void:
	if not running:
		return
	if e is InputEventKey and e.pressed and not e.echo and (e.keycode == KEY_ENTER or e.keycode == KEY_KP_ENTER):
		get_viewport().set_input_as_handled()
		skip()

## wait `sec` game seconds; false once the cinematic was skipped (stop staging then)
func wait(sec: float) -> bool:
	var t := 0.0
	while t < sec and not skipped:
		await get_tree().process_frame
		if not Game.ui_open:
			t += get_process_delta_time()
	return not skipped

## wait until `cond` is true (or `limit` seconds pass); false once skipped
func wait_until(cond: Callable, limit := 15.0) -> bool:
	var t := 0.0
	while not skipped and t < limit and not cond.call():
		await get_tree().process_frame
		if not Game.ui_open:
			t += get_process_delta_time()
	return not skipped

# ---------------------------------------------------------------- shots
func cut(pos: Vector3, look: Vector3, f := 58.0) -> void:
	shot = {"k": "fixed", "p": pos, "l": look, "fov": f, "t": 0.0}
	fov = f

func move(p0: Vector3, l0: Vector3, p1: Vector3, l1: Vector3, dur: float, f := 58.0, f1 := -1.0) -> void:
	shot = {"k": "move", "p0": p0, "l0": l0, "p1": p1, "l1": l1, "dur": maxf(0.01, dur), "fov": f, "fov1": f if f1 < 0 else f1, "t": 0.0}
	fov = f

## follow `node` in its own frame: camera at node * off, looking at node * look_off. `lag` > 0 lets the
## camera trail a little (hand-held tracking feel) instead of being bolted on.
func track(node: Node3D, off: Vector3, look_off: Vector3, f := 58.0, lag := 0.0) -> void:
	shot = {"k": "track", "n": node, "off": off, "lo": look_off, "fov": f, "lag": lag, "t": 0.0, "pos": null}
	fov = f

## a fixed (or slowly drifting) camera that pans to keep `node` (+ look_off in world) framed
func watch(pos: Vector3, node: Node3D, look_off := Vector3(0, 1.0, 0), f := 58.0, drift := Vector3.ZERO) -> void:
	shot = {"k": "watch", "p": pos, "n": node, "lo": look_off, "fov": f, "drift": drift, "t": 0.0, "look": null}
	fov = f

## follow a moving subject along its path: `aim` (a Callable, read every frame) gives the world point to
## keep in the centre of the frame, `off` (a Callable) the camera's world offset from it. The camera eases
## after its target at `lag` per game second (so it keeps up in slow motion as well) and never goes
## lower than `clear` above the ground beneath it.
func follow(aim: Callable, off: Callable, f := 50.0, lag := 12.0, clear := 0.3) -> void:
	shot = {"k": "follow", "aim": aim, "off": off, "fov": f, "lag": lag, "clear": clear, "t": 0.0, "pos": null}
	fov = f

func shake(v: float) -> void:
	shake_amp = minf(1.0, shake_amp + v)

## slow motion: ease the game clock towards `scale`
func slowmo(scale: float, rate := 4.0) -> void:
	_slow_to = scale
	_slow_rate = rate

func letterbox(on: bool) -> void:
	_box_to = 1.0 if on else 0.0

func fade(to_black: bool, rate := 2.0) -> void:
	_fade_to = 1.0 if to_black else 0.0
	_fade_rate = rate

## an impact frame: the screen flashes white and fades back over ~0.3 s (real time)
func flash(a := 0.85) -> void:
	_flash.color.a = a

## start from black (no fade-in frame of whatever was on screen before)
func black() -> void:
	_fade.color.a = 1.0
	_fade_to = 1.0

func title(big: String, small := "") -> void:
	_title.text = big
	_title_sub.text = small
	_title_to = 1.0

func hide_title() -> void:
	_title_to = 0.0

## a subtitle: speaker (translated) and line (translated), for `dur` seconds
func say(who: String, text: String, dur := 3.5) -> void:
	_sub_who.text = I18n.t(who)
	_sub_text.text = I18n.t(text)
	_sub_t = dur

# ---------------------------------------------------------------- frame
func _layout() -> void:
	var vs := get_viewport().get_visible_rect().size if is_inside_tree() else Vector2(1920, 1080)
	var h := vs.y * 0.11 * _box
	_bars[0].offset_top = 0
	_bars[0].offset_bottom = h
	_bars[1].offset_top = -h
	_bars[1].offset_bottom = 0
	_sub_box.offset_top = -(vs.y * 0.11 + 96)
	_sub_box.offset_bottom = -(vs.y * 0.11 + 8)
	_hint.offset_right = -24
	_hint.offset_bottom = -maxf(12.0, h * 0.5 - 8)

func _process(dt: float) -> void:
	var rdt := dt / maxf(0.05, Engine.time_scale)       # real seconds (UI and lens don't slow down)
	if running and not Game.ui_open:
		elapsed += dt
	_box = move_toward(_box, _box_to, rdt * 1.6)
	_fade.color.a = move_toward(_fade.color.a, _fade_to, rdt * _fade_rate)
	_flash.color.a = move_toward(_flash.color.a, 0.0, rdt * 3.0)
	_title_a = move_toward(_title_a, _title_to, rdt * 1.2)
	_title.get_parent().modulate.a = _title_a
	_sub_t -= rdt
	_sub_box.modulate.a = move_toward(_sub_box.modulate.a, 1.0 if _sub_t > 0.0 else 0.0, rdt * 5.0)
	if running and not skipped:
		Engine.time_scale = move_toward(Engine.time_scale, _slow_to, rdt * _slow_rate)
	_layout()
	if running and not shot.is_empty() and not skipped:
		_eval_shot(dt, rdt)

func _eval_shot(dt: float, rdt: float) -> void:
	shot.t += dt
	var pos: Vector3
	var look: Vector3
	var f: float = shot.fov
	match shot.k:
		"fixed":
			pos = shot.p
			look = shot.l
		"move":
			var k := smoothstep(0.0, 1.0, minf(1.0, shot.t / shot.dur))
			pos = shot.p0.lerp(shot.p1, k)
			look = shot.l0.lerp(shot.l1, k)
			f = lerpf(shot.fov, shot.fov1, k)
		"track":
			var n: Node3D = shot.n
			if not is_instance_valid(n):
				return
			var xf := n.global_transform.orthonormalized()
			var want: Vector3 = xf * shot.off
			if shot.lag > 0.0 and shot.pos != null:
				pos = (shot.pos as Vector3).lerp(want, minf(1.0, dt * shot.lag))
			else:
				pos = want
			shot.pos = pos
			look = xf * shot.lo
		"watch":
			var n2: Node3D = shot.n
			if not is_instance_valid(n2):
				return
			pos = shot.p + shot.drift * shot.t
			var lw: Vector3 = n2.global_position + shot.lo
			look = lw if shot.look == null else (shot.look as Vector3).lerp(lw, minf(1.0, dt * 6.0))
			shot.look = look
		"follow":
			var a: Vector3 = shot.aim.call()
			var want: Vector3 = a + shot.off.call()
			want.y = maxf(want.y, Game.world.ground_height(want.x, want.z) + float(shot.clear))
			pos = want if shot.pos == null else (shot.pos as Vector3).lerp(want, minf(1.0, dt * float(shot.lag)))
			pos.y = maxf(pos.y, Game.world.ground_height(pos.x, pos.z) + float(shot.clear))
			shot.pos = pos
			look = a
	if shake_amp > 0.0:
		var s := shake_amp * 0.12
		pos += Vector3(randf_range(-s, s), randf_range(-s, s), randf_range(-s, s))
		shake_amp = maxf(0.0, shake_amp - rdt * 2.5)
	Game.cam.free_cam = [pos, look]
	# place the lens now as well: the camera rig may already have run this frame, and a cut would
	# otherwise show one frame of the previous shot
	if pos.distance_squared_to(look) > 1e-6:
		Game.cam.cam.global_position = pos
		Game.cam.cam.look_at(look)
	Game.cam.cam.fov = f
