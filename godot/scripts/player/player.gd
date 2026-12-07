class_name Player
extends CharacterBody3D
## The municipal engineer: third-person controller (walk / run / jump / ladder climbing), health and
## stamina, tool in hand, flashlight, and the animation driver for HumanRig.

signal hurt_signal(dmg: float, kind: String)

const WALK := 3.3
const RUN := 6.4
const AIM_WALK := 2.4
var _idle_turn := false
var rifle_carry := false
var _yaw_vel := 0.0

## legs' yaw as a critically damped spring (rifle in hands): turns start and stop smoothly, no instant jumps
## in angular speed when the crosshair moves or an on-the-spot turn begins
func _legs_spring(err: float, w0: float, dt: float) -> void:
	_yaw_vel += (w0 * w0 * err - 2.0 * w0 * _yaw_vel) * dt
	yaw += _yaw_vel * dt   # moving with the rifle at low ready: carried along the body, legs face travel

## legs' yaw offset from the aim for travel direction th (relative to the aim): three quarters of the angle in
## the forward half (strafing at 90 degrees turns the hips 67 degrees), easing back to 0 for straight back-pedalling;
## continuous for all th, so changing direction never swings the legs round
static func hip_offset(th: float) -> float:
	var a := absf(th)
	var o := a * 0.75 if a <= PI / 2 else (PI * 0.375) * (PI - a) / (PI / 2)
	return o * signf(th)

var rig: HumanRig
var hp := 100.0
var st := 100.0
var tool := ""
var light_on := false
var using := false
var use_anim := ""
var in_vehicle := false
var climbing = null
var dead := false
var noise := 0.0
var last_hurt := 99.0
var fall_from := 0.0
var knock := Vector3.ZERO
var flicker := 0.0
var speed_now := 0.0
var yaw := 0.0
var was_floor := true
var spot: SpotLight3D
var crouch := 0.0
var _prev_yaw := 0.0
var _step_acc := 0.0
var controls := true
var auto_move = null      # cinematics: walk (or run, auto_run) to this point with the real gait
var auto_run := false
var cine_action := ""     # cinematics: a work action played in place ("dig", "swing", "hands", ...)

func _ready() -> void:
	collision_layer = 2
	collision_mask = 1 | 4 | 16 | 32
	floor_snap_length = 0.35
	floor_max_angle = deg_to_rad(50)
	safe_margin = 0.02
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.34
	cap.height = 1.8
	cs.shape = cap
	cs.position = Vector3(0, 0.9, 0)
	cs.name = "CollisionShape3D"
	add_child(cs)
	rig = HumanRig.new("engineer")
	rig.name = "Rig"
	add_child(rig)
	spot = SpotLight3D.new()
	spot.light_color = Color("#fff3d6")
	spot.spot_range = 34
	spot.spot_angle = 26
	spot.spot_attenuation = 1.1
	U.light_e(spot, 0)
	spot.shadow_enabled = true
	spot.light_volumetric_fog_energy = 2.0
	add_child(spot)
	spot.top_level = true

func pit_site():
	for s in Game.world.sites:
		if s.open and absf(global_position.x - s.x) < s.hx and absf(global_position.z - s.z) < s.hz:
			return s
	return null

func in_pit() -> bool:
	var s = pit_site()
	return s != null and global_position.y < s.surface - 0.6

func set_tool(id: String) -> void:
	tool = id
	rig.hold(id)
	light_on = id == "flashlight"
	Sfx.play("click", null, 0.3)

func hurt(dmg: float, from = null, kind := "") -> void:
	if dead or in_vehicle:
		return
	hp -= dmg
	last_hurt = 0.0
	Sfx.play("hurt", null, 0.8)
	if Game.hud:
		Game.hud.flash_hurt(minf(1.0, dmg / 25.0))
	if Game.cam:
		Game.cam.shake(minf(0.6, dmg / 30.0))
	if from is Vector3:
		var d: Vector3 = global_position - from
		d.y = 0
		if d.length() > 0.01:
			knock = d.normalized() * 5.0
	if not using:
		rig.play_oneshot("hurt")
	hurt_signal.emit(dmg, kind)
	if Game.missions:
		Game.missions.event("hurt", {"dmg": dmg, "kind": kind})
	if hp <= 0:
		hp = 0
		dead = true
		if Game.main:
			Game.main.knockout(kind)

func place_at(p: Vector3, face := 0.0) -> void:
	global_position = p
	velocity = Vector3.ZERO
	fall_from = p.y
	knock = Vector3.ZERO
	yaw = face
	rig.rotation.y = yaw
	reset_physics_interpolation()

func start_climb(from: Vector3, to: Vector3, dur: float, face: float) -> void:
	global_position = from
	climbing = {"from": from, "to": to, "t": 0.0, "dur": dur, "face": face}
	using = false
	$CollisionShape3D.disabled = true

## Driving: the engineer sits in the driver's seat (left-hand drive, truck +x side) in the rig's "drive"
## pose, following the cab's pitch and roll. The held tool is hidden (it would cut through the seat;
## Weapon already hides the rifle in the vehicle). Collision stays off; the body simply rides at the seat.
const SEAT := Vector3(0.45, 0.47, 0.66)
var _seated := false
var _shadow_casters: Array = []

func _sit(dt: float) -> void:
	var T = Game.truck
	if T == null or T.body == null:
		visible = false
		return
	visible = true
	if not _seated:
		# under the cab roof the driver's shadow is all but invisible; skip the shadow passes while seated
		_shadow_casters = []
		for g in rig.find_children("*", "GeometryInstance3D", true, false):
			if g.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
				_shadow_casters.append([g, g.cast_shadow])
				g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_seated = true
	var b: Node3D = T.body
	global_position = b.to_global(SEAT)
	velocity = Vector3.ZERO
	rig.global_basis = b.global_basis.orthonormalized()
	rig.set_locomotion(0.0, 0.0, 0.0, dt)
	rig.set_action(cine_action if cine_action != "" else "drive", dt)   # a cinematic can play a seated action (the phone)
	rig.aim_mod.aim = 0.0
	if rig.held:
		rig.held.visible = false

func _unseat() -> void:
	_seated = false
	rig.rotation = Vector3(0.0, yaw, 0.0)
	for e in _shadow_casters:
		if is_instance_valid(e[0]):
			e[0].cast_shadow = e[1]
	_shadow_casters = []
	if rig.held:
		rig.held.visible = true

func update(dt: float, cam_yaw: float, cam_pitch: float, cam_dir: Vector3) -> void:
	last_hurt += dt
	if hp < 100 and last_hurt > 6 and not dead:
		hp = minf(100, hp + dt * 1.2)
	if in_vehicle:
		U.light_e(spot, 0)
		_sit(dt)
		return
	if _seated:
		_unseat()
	visible = true
	# ---- ladder climb tween ----
	if climbing != null:
		var c: Dictionary = climbing
		c.t += dt / c.dur
		var t := minf(1.0, c.t)
		var up: bool = c.to.y > c.from.y
		var k := minf(1.0, t * 1.25) if up else maxf(0.0, t * 1.25 - 0.25)
		var h := maxf(0.0, (t - 0.75) * 4) if up else minf(1.0, t * 4)
		global_position = Vector3(lerpf(c.from.x, c.to.x, h), lerpf(c.from.y, c.to.y, k), lerpf(c.from.z, c.to.z, h))
		yaw = c.face
		rig.rotation.y = yaw
		rig.set_locomotion(0, 0, 0, dt)
		rig.set_action("climb", dt)
		if c.t >= 1.0:
			climbing = null
			velocity = Vector3.ZERO
			$CollisionShape3D.disabled = false
			fall_from = global_position.y
		_update_light(cam_dir, cam_pitch)
		return
	var mv := Vector3.ZERO
	var run := false
	if controls and not dead and not Game.ui_open:
		var f := Input.get_action_strength("move_forward") - Input.get_action_strength("move_back")
		var s := Input.get_action_strength("move_right") - Input.get_action_strength("move_left")
		var fwd := Vector3(-sin(cam_yaw), 0, -cos(cam_yaw))
		var right := Vector3(cos(cam_yaw), 0, -sin(cam_yaw))
		mv = fwd * f + right * s
		if mv.length() > 1:
			mv = mv.normalized()
		run = Input.is_action_pressed("run") and mv.length() > 0.1 and st > 2 and not using
	elif auto_move != null and not dead:
		var to: Vector3 = auto_move - global_position
		to.y = 0.0
		if to.length() > 0.08:
			# ease into the stop over the last half metre so the gait settles instead of snapping
			mv = to.normalized() * clampf(to.length() / 0.6, 0.25, 1.0)
		run = auto_run and to.length() > 0.8
	var moving := mv.length() > 0.1
	var speed := (1.1 if tool == "compactor" else 0.0) if using else (RUN if run else WALK)
	var Wp = Game.weapon
	if tool == "ak47" and Wp != null and Wp.equip > 0.5 and not run and not using and moving and (Wp.aiming or Wp.ready_k > 0.5):
		# shouldered rifle: combat walk facing the crosshair; side-steps and back-pedalling are slower
		var th := U.ang_diff(cam_yaw + PI, atan2(mv.x, mv.z))
		speed = minf(speed, AIM_WALK) * (1.0 - 0.25 * absf(sin(th)) - 0.3 * maxf(0.0, -cos(th)))
	if run:
		st = maxf(0, st - dt * 18)
	else:
		st = minf(100, st + dt * (9 if moving else 16))
	speed_now = U.damp(speed_now, speed * minf(1.0, mv.length()) if moving else 0.0, 12, dt)
	var hv := (mv.normalized() if moving else Vector3.ZERO) * speed_now + knock
	knock = knock * exp(-6 * dt)
	velocity.x = hv.x
	velocity.z = hv.z
	# jump
	if controls and not dead and not Game.ui_open and Input.is_action_just_pressed("jump") and is_on_floor() and not using:
		velocity.y = 4.6
	velocity.y -= 18.0 * dt
	move_and_slide()
	var on_floor := is_on_floor()
	if on_floor:
		if not was_floor:
			var drop := fall_from - global_position.y
			if drop > 1.3:
				hurt(round(6 + drop * 3), null, "fall")
				if Game.hud:
					Game.hud.toast("You fell into the excavation. Use the ladder!", "warn")
				rig.play_oneshot("land")
			elif drop > 0.4:
				Sfx.play("step", null, 0.8)
				rig.play_oneshot("land")
		fall_from = global_position.y
	else:
		fall_from = maxf(fall_from, global_position.y)
	was_floor = on_floor
	# facing
	var aim := tool == "flashlight" and light_on
	# rifle in hands (not sprinting): the character faces the crosshair and the gait follows the travel
	# direction (forward / back-pedal / side-steps, BlendSpace2D). The legs turn part of the way towards the
	# travel direction (hip offset, at most 45 degrees, continuous all round so it never flips) and the torso
	# twists the rest of the way to the aim in RifleIK.
	var W = Game.weapon
	var held: bool = tool == "ak47" and W != null and W.equip > 0.5 and not using
	var shoulder: bool = held and (W.aiming or W.ready_k > 0.5) and not run
	# shouldered: strafe facing the crosshair; standing: turn to the crosshair; moving at low ready: the legs
	# face the travel direction and the rifle is carried along the body (rifle_carry → RifleIK)
	var rifle_mode: bool = held and (shoulder or not moving)
	rifle_carry = held and moving and not shoulder
	var phi := 0.0
	if rifle_mode:
		var ay := cam_yaw + PI
		if moving:
			var th := U.ang_diff(ay, atan2(mv.x, mv.z))      # travel relative to the aim (constant while keys held)
			# the further the torso is wound up, the faster the legs come round (it eases off the torso limit)
			var e := U.ang_diff(yaw, ay + Player.hip_offset(th))
			_legs_spring(e, 12.0 * (1.0 + 1.5 * maxf(0.0, absf(e) - 0.3)), dt)
			_idle_turn = false
		else:
			# standing: let the torso take the aim inside a +-40 degree cone, then step round to face it
			var d := U.ang_diff(yaw, ay)
			if absf(d) > 0.7:
				_idle_turn = true
			if absf(d) < 0.06 and absf(_yaw_vel) < 0.5:
				_idle_turn = false
			_legs_spring(d if _idle_turn else 0.0, 10.0, dt)
		if moving:
			phi = U.ang_diff(yaw, atan2(mv.x, mv.z))
	if not rifle_mode:
		if using or (aim and not moving):
			yaw += U.ang_diff(yaw, cam_yaw + PI) * minf(1.0, dt * 12)
		elif moving:
			yaw += U.ang_diff(yaw, atan2(mv.x, mv.z)) * minf(1.0, dt * 12)
		_yaw_vel = U.ang_diff(_prev_yaw, yaw) / maxf(dt, 0.001)   # hand over smoothly to the spring
	rig.set_direction(Vector2(velocity.x, velocity.z).length() if on_floor else speed_now, phi, 1.0 if rifle_mode else 0.0, dt)
	var turn_rate := absf(U.ang_diff(_prev_yaw, yaw)) / maxf(dt, 0.001)
	_prev_yaw = yaw
	rig.rotation.y = yaw
	noise = (0.18 if run else 0.06) if moving else 0.01
	# animation
	var real_speed := Vector2(velocity.x, velocity.z).length() if on_floor else speed_now
	rig.set_locomotion(real_speed if not using else 0.0, clampf(turn_rate / 4.0, 0, 1), 0.0 if on_floor else 1.0, dt)
	rig.set_action(cine_action if cine_action != "" else (use_anim if using and use_anim != "aim" else ""), dt)
	rig.aim_mod.aim = 1.0 if (aim and not using) or (using and use_anim == "aim") else 0.0
	rig.aim_mod.pitch = cam_pitch
	if moving and on_floor:
		_step_acc += dt * real_speed
		if _step_acc > (1.9 if run else 1.6):
			_step_acc = 0
			Sfx.play("step", null, 0.45 if run else 0.25)
	_update_light(cam_dir, cam_pitch)

func _update_light(cam_dir: Vector3, _pitch: float) -> void:
	var on := tool == "flashlight" and light_on and not in_vehicle
	var e := 3.2 if on else 0.0
	if on and flicker > 0 and randf() < flicker * 0.5:
		e *= 0.05
	U.light_e(spot, e)
	if rig.helmet_lamp:
		var hm: StandardMaterial3D = rig.helmet_lamp.material_override
		hm.emission_energy_multiplier = 4.0 if on else 0.0
	var p := global_position + Vector3(cam_dir.x * 0.4, 1.55, cam_dir.z * 0.4)
	spot.global_position = p
	var tgt := global_position + Vector3(cam_dir.x * 12, 1.4 + cam_dir.y * 12, cam_dir.z * 12)
	if (tgt - p).length() > 0.1:
		spot.look_at(tgt, Vector3.UP)
