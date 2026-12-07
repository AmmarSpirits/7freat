extends RefCounted
## Combat tests and GPU capture tours: the AK-47 (model, handling, ballistics, ammo), the pipe creature
## and the speed-bump boss. Driven from autotest.gd (`at` = the AutoTest node: check/wait/shot helpers).
## Everything is played through the real input actions (use_tool, aim, reload, fire_mode, weapon) with the
## camera aimed like a player would: the crosshair ray is put on the target, the game does the rest.

var at
var main
var P: Player
var W: Weapon
var log_shots := false

func _init(a) -> void:
	at = a
	main = a.main
	P = a.P
	W = Game.weapon

# ------------------------------------------------------------------ helpers
## put the crosshair (camera centre ray) on world point p, accounting for the over-the-shoulder pivot
func aim_at(p: Vector3) -> void:
	var cam = main.cam
	for i in 4:
		var so: float = 0.5 + 0.18 * cam._ads
		var rx := cos(cam.yaw)
		var rz := -sin(cam.yaw)
		var piv: Vector3 = P.global_position + Vector3(rx * so, 1.62 - 0.04 * cam._ads, rz * so)
		var v := (p - piv).normalized()
		cam.yaw = atan2(-v.x, -v.z)
		cam.pitch = clampf(-asin(clampf(v.y, -1, 1)), -0.45, 1.25)

func hold(action: String, sec: float) -> void:
	Input.action_press(action)
	await at.wait(sec)
	Input.action_release(action)
	await at.frames(2)

func equip_rifle() -> void:
	if P.tool != "ak47":
		await at.tap("weapon")
	await at.wait(0.6)

## hand-on-grip error (metres) for one side: wrist bone vs the IK target the solver aims for
func grip_error(side: String) -> float:
	return float(P.rig.rifle.err[side])

func top_up() -> void:
	if P.hp < 60:
		P.hp = 100
	P.dead = false

func _dummy_hafar(at_p: Vector3) -> Dictionary:
	var c: Dictionary = Game.creatures.spawn("hafar", {"site": {"x": at_p.x, "z": at_p.z}, "home": at_p, "hide": at_p, "state": "idle"})
	c.mesh.visible = true
	c.wake = false
	c.speed = 0.0
	c.walk = 0.0
	return c

# ------------------------------------------------------------------ rifle motion quality
## Walks / strafes / runs with the rifle while sweeping the crosshair left and right, and measures what is
## actually rendered every frame (interpolated body + rifle node, so it is meaningful at any frame rate):
## hand-to-grip separation, upper-body jitter against the crosshair, leg-yaw jerk and planted-foot slide.
func rifle_motion(keys: Array, sec: float, sweep: float, aim: bool, tap := "") -> Dictionary:
	var ik = P.rig.rifle
	ik.record = true
	HumanRig.anim_lod = false
	for k in keys:
		Input.action_press(k)
	if tap != "":
		Input.action_press(tap)
	if aim:
		Input.action_press("aim")
	var y0: float = main.cam.yaw
	var t := 0.0
	var last_n := -1
	var acc_dt := 0.0
	var hist := []      # [dt, legs yaw, chest yaw]
	var feet := []      # [ankle height, lower of the two frames, horizontal speed]
	var r := {"frames": 0, "sep": 0.0, "sep_max": 0.0, "err": 0.0, "slide": 0.0, "slide_n": 0, "aim": 0.0, "time": 0.0}
	var prev := {}
	while t < sec:
		await at.get_tree().process_frame
		var dt: float = at.get_process_delta_time()
		t += dt
		acc_dt += dt
		main.cam.yaw = y0 + sweep * sin(TAU * 0.6 * t)
		if tap != "" and t > 0.1:
			Input.action_release(tap)
		var d: Dictionary = ik.dbg
		if d.is_empty() or int(d.n) == last_n:
			continue
		last_n = int(d.n)
		var fdt: float = maxf(float(d.dt), 0.0002)    # the delta of the frame this record belongs to
		acc_dt = 0.0
		if t < 0.6:
			prev = d
			continue      # let the gait and the ready blend settle
		var cam_f: Vector3 = -main.cam.cam.global_transform.basis.z
		var gf: Vector3 = d.gun
		r.aim += rad_to_deg(acos(clampf(Vector2(gf.x, gf.z).normalized().dot(Vector2(cam_f.x, cam_f.z).normalized()), -1, 1)))
		var sep := maxf(float(d.sepR), float(d.sepL))
		r.sep += sep
		r.sep_max = maxf(r.sep_max, sep)
		r.err += maxf(float(d.errR), float(d.errL))
		hist.append([fdt, float(d.legs), float(d.chest), t, P.rig.dir_w, float(P.rig.rifle.twist), float(P.rig.rifle.sprint)])
		if not prev.is_empty():
			for f in ["fL", "fR"]:
				var a: Vector3 = d[f]
				var b: Vector3 = prev[f]
				var bv: Vector3 = (d.root - prev.root) / fdt
				var fv: Vector3 = (a - b) / fdt
				var tdir := Vector2(bv.x, bv.z).normalized() if Vector2(bv.x, bv.z).length() > 0.2 else Vector2.ZERO
				# stance (gait-test definition): moving backwards relative to the body along the travel direction
				var stance := tdir == Vector2.ZERO or Vector2(fv.x - bv.x, fv.z - bv.z).dot(tdir) < -0.05
				feet.append([a.y, minf(a.y, b.y), Vector2(fv.x, fv.z).length(), bool(d["lk" + f.substr(1)]), stance])
		prev = d
		r.frames += 1
		r.time += fdt
	for k in keys:
		Input.action_release(k)
	Input.action_release("aim")
	ik.record = false
	HumanRig.anim_lod = true

	# ground reference: 10th percentile of ankle heights (one odd low sample must not shrink the planted set)
	var hs := []
	for f in feet:
		hs.append(f[0])
	hs.sort()
	var low: float = hs[int(hs.size() * 0.1)] if hs.size() > 0 else 0.0
	var lk_n := 0
	var lk_s := 0.0
	var un_s := 0.0
	for f in feet:
		if f[0] < low + 0.035 and f[1] < low + 0.035 and f[4]:
			r.slide += f[2]
			r.slide_n += 1
			if f[3]:
				lk_n += 1
				lk_s += f[2]
			else:
				un_s += f[2]
	if "--lockdbg" in OS.get_cmdline_user_args():
		print("   planted samples %d, locked %d (slide %.2f), unlocked slide %.2f" % [r.slide_n, lk_n, lk_s / maxi(1, lk_n), un_s / maxi(1, r.slide_n - lk_n)])
	# angular acceleration of the rendered legs and upper body (rad/s^2): smooth tracking of the sweep needs
	# about 9 on average; per-tick stair steps or snaps show up as large spikes
	var jl := 0.0
	var jc := 0.0
	var jc_max := 0.0
	var nj := 0
	for k in range(2, hist.size()):
		var a0: Array = hist[k - 2]
		var a1: Array = hist[k - 1]
		var a2: Array = hist[k]
		var w1l: float = wrapf(a1[1] - a0[1], -PI, PI) / a1[0]
		var w2l: float = wrapf(a2[1] - a1[1], -PI, PI) / a2[0]
		var w1c: float = wrapf(a1[2] - a0[2], -PI, PI) / a1[0]
		var w2c: float = wrapf(a2[2] - a1[2], -PI, PI) / a2[0]
		var h: float = (a1[0] + a2[0]) * 0.5
		jl += absf(w2l - w1l) / h
		var ac := absf(w2c - w1c) / h
		jc += ac
		if ac > jc_max and "--lockdbg" in OS.get_cmdline_user_args():
			r["spike"] = "dt %.4f %.4f t=%.2f dir_w %.2f twist %.2f->%.2f carry %.2f legs %.3f->%.3f chest %.3f->%.3f->%.3f" % [a1[0], a2[0], a2[3], a2[4], a1[5], a2[5], a2[6], a1[1], a2[1], a0[2], a1[2], a2[2]]
		jc_max = maxf(jc_max, ac)
		if ac > 300.0:
			r["pops"] = int(r.get("pops", 0)) + 1
		nj += 1
	if "--lockdbg" in OS.get_cmdline_user_args():
		print("   spike: ", r.get("spike", ""), "  frames over 300 rad/s2: ", r.get("pops", 0))
	var n := maxi(1, r.frames)
	return {"frames": r.frames, "fps": r.frames / maxf(r.time, 0.001), "sep": r.sep / n, "sep_max": r.sep_max, "err": r.err / n,
		"leg_acc": jl / maxi(1, nj), "body_acc": jc / maxi(1, nj), "body_acc_max": jc_max, "slide": r.slide / maxi(1, r.slide_n), "aim": r.aim / n}

## stride of each directional clip: planted-foot sweep against the travel direction per 1 s cycle (rate 1),
## sampled on a free-standing rig (animation only)
func calibrate_dir() -> void:
	var rig := HumanRig.new()
	main.add_child(rig)
	rig.global_position = Vector3(500, -50, 500)
	await at.frames(3)
	var sk: Skeleton3D = rig.skel
	var cases := []
	for k in 24:
		cases.append([str(k * 15), deg_to_rad(k * 15.0)])
	var table := []
	for c in cases:
		var phi: float = c[1]
		var dir := Vector3(sin(phi), 0, cos(phi))
		rig.tree.set("parameters/dir_mix/blend_amount", 1.0)
		rig.tree.set("parameters/dir/blend_position", HumanRig.dir_blend(phi))
		rig.tree.set("parameters/dir_ts/scale", 1.0)
		rig.tree.set("parameters/turn/blend_amount", 0.0)
		rig.tree.advance(2.0)
		var recs := []
		var min_gap := 9.0
		for k in 241:
			rig.tree.advance(1.0 / 240.0 if k > 0 else 0.0)
			var fl := sk.get_bone_global_pose(rig.bone_idx["foot.L"]).origin
			var fr := sk.get_bone_global_pose(rig.bone_idx["foot.R"]).origin
			min_gap = minf(min_gap, (fl - fr).x)
			recs.append([fl, fr])
		var miny := 9.0
		for q in recs:
			miny = minf(miny, minf(q[0].y, q[1].y))
		# same definition as GAIT: mean speed of a planted foot (within 3.5 cm of the ground, moving against
		# the travel direction) at rate 1 = body speed per unit playback rate
		var sum := 0.0
		var perp := 0.0
		var n := 0
		var side := Vector3(dir.z, 0, -dir.x)
		for f in 2:
			for k in range(1, recs.size()):
				var a: Vector3 = recs[k - 1][f]
				var b: Vector3 = recs[k][f]
				var v := -(b - a).dot(dir) * 240.0
				if v > 0.05 and b.y < miny + 0.035:
					sum += v
					perp += absf((b - a).dot(side)) * 240.0
					n += 1
		var sweep := sum / maxi(1, n)
		var lift := 0.0
		table.append(snappedf(sweep, 0.001))
		print("[GAITCAL] dir %s: stride %.3f m per cycle, sideways skid %.3f m per cycle, min L-R lateral gap %.3f m" % [c[0], sweep, perp / maxi(1, n), min_gap])
	print("[GAITCAL] STRIDE_TABLE := ", table)
	rig.queue_free()

func test_rifle_motion() -> void:
	at.log_("--- AK-47 motion (crosshair sweeping left/right while moving, measured on every rendered frame)")
	var base := Vector3(-140.0, 0.2, 35.0)
	P.place_at(base, -PI / 2)
	await at.clear_traffic(base, 60.0)
	await equip_rifle()
	Game.S.ak.mag = 30
	# [name, keys, camera yaw (street runs along X), aimed, tap]
	var cases := [["idle, aiming", [], PI / 2, true, ""], ["walk, low ready", ["move_forward"], PI / 2, false, ""],
		["walk, aiming", ["move_forward"], PI / 2, true, ""], ["strafe right, aiming", ["move_right"], 0.0, true, ""],
		["strafe left, aiming", ["move_left"], 0.0, true, ""], ["back-pedal, aiming", ["move_back"], PI / 2, true, ""],
		["back-right, aiming", ["move_back", "move_right"], PI / 4, true, ""], ["strafe, firing", ["move_right", "use_tool"], 0.0, true, ""],
		["walk, reloading", ["move_forward"], PI / 2, false, "reload"], ["strafe left, low ready", ["move_left"], 0.0, false, ""],
		["run", ["move_forward", "run"], PI / 2, false, ""]]
	var all := {}
	for c in cases:
		P.place_at(base, P.yaw)
		await at.clear_traffic(base, 60.0)
		P.st = 100.0
		P.knock = Vector3.ZERO
		Game.S.ak.mag = 30
		main.cam.yaw = c[2]
		await at.wait(0.5)
		var m: Dictionary = await rifle_motion(c[1], 2.6, 0.9, c[3], c[4])
		all[c[0]] = m
		print("[RIFLEMOTION] %-22s %4.0f fps | hands off grips %.4f m (max %.4f) | upper body ang.acc %5.1f (max %5.0f) rad/s2 | legs %5.1f | planted-foot slide %.2f m/s | gun vs crosshair %.1f deg" % [c[0], m.fps, m.sep, m.sep_max, m.body_acc, m.body_acc_max, m.leg_acc, m.slide, m.aim])
	await at.frames(3)
	Input.action_release("use_tool")
	var sep_ok := true
	var smooth_ok := true
	var slide_ok := true
	var aim_ok := true
	var worst := {"sep": "", "smooth": "", "slide": "", "aim": ""}
	for k in all:
		var m: Dictionary = all[k]
		if m.sep_max > 0.01:
			sep_ok = false
			worst.sep += "%s %.3f; " % [k, m.sep_max]
		if m.body_acc > 30.0 or m.body_acc_max > 800.0:
			smooth_ok = false
			worst.smooth += "%s %.0f/%.0f; " % [k, m.body_acc, m.body_acc_max]
		if m.slide > 0.35:
			slide_ok = false
			worst.slide += "%s %.2f; " % [k, m.slide]
		if k.ends_with("aiming") and m.aim > 12.0:
			aim_ok = false
			worst.aim += "%s %.1f; " % [k, m.aim]
	at.check("Rifle stays in both hands on every frame (walk, strafe, back-pedal, run, turn, fire, reload)", sep_ok, worst.sep if not sep_ok else "max %.4f m" % _max_of(all, "sep_max"))
	at.check("Sweeping the crosshair while moving: upper body turns smoothly (no snaps)", smooth_ok, worst.smooth if not smooth_ok else "worst frame %.0f rad/s2" % _max_of(all, "body_acc_max"))
	at.check("Planted feet don't slide in any direction with the rifle", slide_ok, worst.slide if not slide_ok else "worst %.2f m/s" % _max_of(all, "slide"))
	at.check("Aimed rifle stays on the crosshair while moving", aim_ok, worst.aim if not aim_ok else "worst aimed case %.1f deg" % _max_of(all, "aim", "aiming"))

func _max_of(all: Dictionary, f: String, suffix := "") -> float:
	var v := 0.0
	for k in all:
		if suffix == "" or String(k).ends_with(suffix):
			v = maxf(v, float(all[k][f]))
	return v

# ------------------------------------------------------------------ weapon
func test_weapon() -> void:
	at.log_("--- AK-47")
	var S: Dictionary = Game.S.ak
	var D: Dictionary = Game.default_state().ak
	at.check("New careers own the AK-47 with a full 30-round magazine", int(D.owned) == 1 and int(D.mag) == 30 and not D.has("reserve"), str(D))
	S.mag = 30
	S.mode = "auto"
	# open street west of the HQ block, clear of traffic
	var base := Vector3(-140.0, 0.2, 35.0)
	P.place_at(base, -PI / 2)
	await at.clear_traffic(base, 60.0)
	await at.wait(0.5)
	await at.tap("weapon")
	at.check("Key 7 equips the rifle", P.tool == "ak47")
	await at.wait(0.7)
	at.check("Rifle drawn from the sling into both hands", W.equip >= 0.99 and W.model.root.visible and W.model.root.get_parent() == P.rig.skel, "equip %.2f" % W.equip)
	var sk: Skeleton3D = P.rig.skel
	var wb: int = P.rig.bone_idx["weapon"]
	var skinned_ok: bool = W.model.skinned.size() >= 4
	for m in W.model.skinned:
		skinned_ok = skinned_ok and (m as MeshInstance3D).skin != null and (m as MeshInstance3D).get_node_or_null((m as MeshInstance3D).skeleton) == sk and m.visible
	at.check("Rifle is skinned to a weapon socket bone under the right hand (magazine and charging handle bones under it)",
		sk.get_bone_parent(wb) == P.rig.bone_idx["hand.R"] and sk.get_bone_parent(P.rig.bone_idx["weapon_mag"]) == wb and sk.get_bone_parent(P.rig.bone_idx["weapon_handle"]) == wb and skinned_ok,
		"%d skinned meshes" % W.model.skinned.size())
	var hs = main.hud
	var tex: Texture2D = Items.icon("ak47")
	at.check("Hotbar has a weapon slot (7) with the AK-47 icon, shown selected while equipped", hs.weapon_slot != null and is_instance_valid(hs.weapon_slot) and bool(hs.weapon_slot.get_meta("selected")) and tex != null and tex.get_width() == 96 and tex.get_height() == 96,
		"icon %s" % (str(tex.get_size()) if tex else "missing"))
	var er := grip_error("R")
	var el := grip_error("L")
	at.check("IK: right hand on the pistol grip, left hand on the handguard (low ready)", er < 0.03 and el < 0.03, "R %.3f m, L %.3f m" % [er, el])
	# aim down the street at a point 30 m away
	var tgt := base + Vector3(-30, 1.4, 0)
	aim_at(tgt)
	Input.action_press("aim")
	await at.wait(0.6)
	aim_at(tgt)
	await at.wait(0.2)
	er = grip_error("R")
	el = grip_error("L")
	at.check("Aiming shoulders the rifle (ADS camera, hands stay on it)", W.aiming and W.ready_k > 0.95 and main.cam._ads > 0.8 and er < 0.03 and el < 0.03, "ready %.2f ads %.2f R %.3f L %.3f" % [W.ready_k, main.cam._ads, er, el])
	var muzzle_dir: Vector3 = W.model.root.global_transform.basis.z.normalized()
	var want: Vector3 = (W.crosshair_point() - W.model.muzzle.global_position).normalized()
	at.check("Shouldered rifle points at the crosshair", muzzle_dir.dot(want) > 0.985, "dot %.4f" % muzzle_dir.dot(want))
	await at.shot("ak_aim")
	# semi-automatic: one shot per trigger pull
	S.mode = "auto"
	await at.tap("fire_mode")
	at.check("V switches to semi-automatic", S.mode == "semi")
	var n0: int = W.shots_fired
	await hold("use_tool", 0.6)
	at.check("Semi-auto: holding the trigger fires exactly one round", W.shots_fired - n0 == 1 and int(S.mag) == 29, "%d shots" % (W.shots_fired - n0))
	await at.tap("fire_mode")
	at.check("V switches back to automatic", S.mode == "auto")
	await at.wait(0.5)
	# automatic: ~600 rpm, recoil climbs the view, spread grows, tracers / brass / muzzle flash
	aim_at(tgt)
	var pitch0: float = main.cam.pitch
	n0 = W.shots_fired
	var mag0 := int(S.mag)
	Input.action_press("use_tool")
	var flash_seen := false
	for i in 60:          # exactly one second of trigger time
		await at.frames(1)
		if W.flash.visible:
			flash_seen = true
	var fired: int = W.shots_fired - n0
	var climb: float = pitch0 - main.cam.pitch
	var spread_hi: float = W.spread
	await at.shot("ak_fire")
	Input.action_release("use_tool")
	await at.frames(2)
	fired = maxi(fired, 0)
	mag0 = mag0 - (W.shots_fired - n0 - fired)   # rounds fired while the screenshot was taken
	at.check("Automatic fire at ~600 rpm (1 s burst)", fired >= 9 and fired <= 11 and int(S.mag) == mag0 - fired, "%d rounds, mag %d" % [fired, int(S.mag)])
	at.check("Recoil climbs the view during the burst", climb > 0.04, "%.3f rad" % climb)
	at.check("Spread grows with sustained fire", spread_hi > 0.03, "%.4f rad" % spread_hi)
	var brass := 0
	for s in W.shells:
		brass += 1 if s.t > 0.0 else 0
	var holes := 0
	for d in W.holes:
		holes += 1 if d.visible else 0
	at.check("Muzzle flash, ejected brass and bullet-hole decals", flash_seen and brass >= 5 and holes >= 5, "flash %s, brass %d, holes %d" % [flash_seen, brass, holes])
	await at.wait(1.2)
	at.check("Recoil recovers and spread settles after the burst", main.cam.pitch > pitch0 - climb * 0.5 and W.spread < spread_hi * 0.5, "pitch %.3f→%.3f spread %.4f" % [pitch0, main.cam.pitch, W.spread])
	# hit zones on a Hafar in the open: head (weak) vs body
	Game.creatures.clear()
	var hpos := base + Vector3(-12, 0, 0)
	var c := _dummy_hafar(Vector3(hpos.x, 0, hpos.z))
	c.yaw = PI / 2
	await at.wait(0.3)
	var head: Vector3 = c.parts.head.global_transform * Vector3(0, 0, 0.12)
	aim_at(head)
	await at.wait(0.15)
	aim_at(head)
	W.spread = 0.0
	n0 = W.shots_fired
	await at.tap("fire_mode")
	var bhp0 := 110.0
	await hold("use_tool", 0.1)
	var head_dmg := bhp0 - float(c.get("bhp", bhp0))
	at.check("Head shot hits the weak zone (x2.2 damage)", W.last_shot.get("zone", "") == "weak" and head_dmg > 26.0, "zone %s, %.1f dmg" % [W.last_shot.get("zone", "-"), head_dmg])
	await at.wait(0.4)
	var chest: Vector3 = c.parts.torso.global_transform * Vector3(0, 0.3, 0.05)
	aim_at(chest)
	await at.wait(0.15)
	aim_at(chest)
	W.spread = 0.0
	var b1 := float(c.bhp)
	await hold("use_tool", 0.1)
	var body_dmg := b1 - float(c.bhp)
	at.check("Body shot hits the body zone (base damage)", W.last_shot.get("zone", "") == "body" and body_dmg > 11.0 and body_dmg < 17.0, "zone %s, %.1f dmg" % [W.last_shot.get("zone", "-"), body_dmg])
	await at.tap("fire_mode")   # back to auto
	# kill it
	var k := 0
	Input.action_press("use_tool")
	while not c.dead and k < 300:
		aim_at(c.parts.torso.global_transform * Vector3(0, 0.3, 0.05))
		await at.frames(1)
		k += 1
		if int(S.mag) == 0:
			Input.action_release("use_tool")
			await at.wait(2.6)
			Input.action_press("use_tool")
	Input.action_release("use_tool")
	at.check("A Hafar can be killed with the rifle", c.dead, "bhp %.0f" % float(c.bhp))
	await at.wait(3.2)
	Game.creatures.clear()
	# bullets never pass through obstacles: a concrete wall between the rifle and a Hafar
	var wall := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(0.3, 3, 4)
	cs.shape = bs
	wall.add_child(cs)
	var wm := MeshInstance3D.new()
	wm.mesh = U.box(0.3, 3, 4)
	wall.add_child(wm)
	main.add_child(wall)
	wall.global_position = base + Vector3(-6, 1.5, 0)
	var c2 := _dummy_hafar(Vector3(hpos.x, 0, hpos.z))
	await at.wait(0.3)
	var behind: Vector3 = c2.parts.torso.global_transform * Vector3(0, 0.3, 0.05)
	aim_at(behind)
	W.spread = 0.0
	await hold("use_tool", 0.35)
	at.check("Walls stop bullets (enemy behind cover takes no damage)", not c2.has("bhp") and W.last_shot.get("hit", "") == "world" and W.last_shot.end.x > wall.global_position.x - 0.2, "last hit %s at %s" % [W.last_shot.get("hit", "-"), str(W.last_shot.get("end", Vector3.ZERO))])
	wall.queue_free()
	Game.creatures.clear()
	Input.action_release("aim")
	await at.wait(0.3)
	# reload: tactical (rounds left, no rack) and empty (dry click, auto reload with the rack)
	S.mag = 12
	await at.tap("reload")
	at.check("R starts a reload", W.reload_t >= 0.0 and W.reload_len < 2.0)
	await at.wait(0.5)
	var mag_out: bool = not W.model.mag.visible or W.model.mag.position.distance_to(AK47Model.MAG_AT) > 0.05
	await at.shot("ak_reload")
	await at.wait(1.6)
	at.check("Tactical reload: magazine out → in, back to 30", W.reload_t < 0.0 and int(S.mag) == 30 and mag_out, "mag %d" % int(S.mag))
	S.mag = 0
	aim_at(tgt)
	Input.action_press("aim")
	await at.wait(0.4)
	await at.tap("use_tool")
	at.check("Empty magazine: dry click and automatic reload", W.reload_t >= 0.0 and W.reload_len >= 2.4)
	await at.wait(2.6)
	at.check("Empty reload racks the charging handle and refills to 30", int(S.mag) == 30 and W._reload_snd == 3, "mag %d sounds %d" % [int(S.mag), W._reload_snd])
	# unlimited reserve: empty the magazine three times in a row with the trigger, each reload gives 30 again
	S.mode = "auto"
	var cycles_ok := true
	var detail := ""
	for cyc in 3:
		aim_at(tgt)
		var fired0: int = W.shots_fired
		var kk := 0
		Input.action_press("use_tool")
		while int(S.mag) > 0 and kk < 60 * 6:
			await at.frames(1)
			kk += 1
		var emptied: int = W.shots_fired - fired0
		await at.frames(20)          # dry click → automatic reload
		Input.action_release("use_tool")
		var started: bool = W.reload_t >= 0.0
		await at.wait(2.7)
		detail += "[%d fired, reload %s, mag %d] " % [emptied, str(started), int(S.mag)]
		cycles_ok = cycles_ok and emptied == 30 and started and int(S.mag) == 30
	at.check("Unlimited reserve: 3 × (fire all 30 → reload → 30 again), never runs out", cycles_ok and not S.has("reserve"), detail)
	at.check("Ammo HUD reads 30 / ∞ after the reload", Game.combat_hud.ammo_label() == "30 / ∞", Game.combat_hud.ammo_label())
	Input.action_release("aim")
	S.mag = 30
	# running lowers the rifle; holster with 7 slings it on the back
	Input.action_press("move_forward")
	Input.action_press("run")
	await at.wait(0.8)
	n0 = W.shots_fired
	await hold("use_tool", 0.3)
	Input.action_release("run")
	Input.action_release("move_forward")
	at.check("No firing while sprinting (rifle at low ready)", W.shots_fired == n0 and W.ready_k < 0.3)
	await at.wait(0.4)
	await at.tap("weapon")
	await at.wait(0.6)
	at.check("Key 7 again slings the rifle on the back", P.tool == "" and W.equip <= 0.01 and W.model.root.visible)
	await at.frames(3)
	at.check("Weapon slot is no longer highlighted once the rifle is slung", main.hud.weapon_slot != null and is_instance_valid(main.hud.weapon_slot) and not bool(main.hud.weapon_slot.get_meta("selected")))
	# save round-trip of the ammo state
	var js := JSON.stringify(Game.S)
	var back = JSON.parse_string(js)
	at.check("Ammo state is part of the save", back is Dictionary and back.has("ak") and int(back.ak.mag) == 30)

# ------------------------------------------------------------------ pipe creature (inside the real pipe mission)
func fight_pipe_beast(m: Dictionary) -> bool:
	var b: PipeBeast = m.pipe_beast
	var step_i: int = m.i
	var s = m.site
	at.log_("  Abu Mawasir: fight")
	P.place_at(Vector3(s.x + s.hx + 6, 0.2, s.z + s.hz + 4), 0)
	await equip_rifle()
	var seen := {}
	var atk := {}
	var tele_max := 0
	var hp0 := 0.0
	var hurt_acc := {"v": 0.0}
	var on_hurt := func(dmg, _k): hurt_acc.v += dmg
	P.hurt_signal.connect(on_hurt)
	var money0 := int(Game.S.money)
	var k := 0
	var shot_emerge := false
	var shot_atk := false
	Input.action_press("aim")
	while m.i == step_i and k < 60 * 120 and is_instance_valid(b):
		await at.frames(1)
		k += 1
		top_up()
		seen[b.state] = true
		if b._atk != "":
			atk[b._atk] = true
		tele_max = maxi(tele_max, b._tele.size())
		if b.state == "emerge" and b.st_t > 1.4 and not shot_emerge:
			shot_emerge = true
			aim_at(b.P.head.global_position)
			await at.shot("pipe_emerge")
		if b.state == "attack" and b._atk == "blast" and b.st_t > 0.7 and not shot_atk:
			shot_atk = true
			await at.shot("pipe_blast_telegraph")
		# hold fire for the first 25 s so every attack gets used on us, then shoot the gauges
		if b.alive_visible() and b.state != "emerge":
			var tgt: Vector3 = b.P.head.global_position + Vector3(0, 0.1, 0) if k % 120 < 80 else b.P.chest.global_position
			aim_at(tgt)
			var fire := k > 60 * 25 or (atk.size() >= 3 and k > 60 * 8)
			if fire and not Input.is_action_pressed("use_tool"):
				Input.action_press("use_tool")
			if not fire and Input.is_action_pressed("use_tool"):
				Input.action_release("use_tool")
			# keep some distance so the blast and puddles get used
			var d := Vector2(P.global_position.x - b.global_position.x, P.global_position.z - b.global_position.z).length()
			if not atk.has("strike") and atk.size() >= 2 and k % 200 == 0 and b.state == "chase":
				# step up close so it has to swing at us
				P.place_at(b.global_position + b._fwd() * 2.4 + Vector3(0, 0.2, 0), P.yaw)
			elif d < 4.5 and k % 300 == 0 and not fire and atk.has("strike"):
				P.place_at(b.global_position + (P.global_position - b.global_position).normalized() * 8.0 + Vector3(0, 0.2, 0), P.yaw)
		else:
			Input.action_release("use_tool")
	Input.action_release("use_tool")
	Input.action_release("aim")
	P.hurt_signal.disconnect(on_hurt)
	var hurt: float = hurt_acc.v
	at.log_("  states %s, attacks %s, damage taken %.0f" % [str(seen.keys()), str(atk.keys()), hurt])
	at.check("Abu Mawasir climbs out of the excavation and hunts the player", seen.has("emerge") and seen.has("chase"), str(seen.keys()))
	at.check("Abu Mawasir uses strike, pressure blast and leak puddles", atk.has("strike") and atk.has("blast") and atk.has("puddle"), str(atk.keys()))
	at.check("Its attacks are telegraphed on the ground and hurt the player", tele_max >= 1 and hurt > 0.0, "%d telegraphs, %.0f damage" % [tele_max, hurt])
	at.check("Staggers under fire (every 60 damage)", seen.has("stagger"))
	at.check("Destroyed with the rifle; bounty paid; step completes", is_instance_valid(b) and b.dead and m.i != step_i and int(Game.S.money) >= money0 + PipeBeast.REWARD_MONEY, "hp %.0f, money +%d" % [b.hp if is_instance_valid(b) else -1.0, int(Game.S.money) - money0])
	await at.wait(1.0)
	await at.shot("pipe_dead")
	return m.i != step_i

## leave and come back: it sinks into the pipes and re-emerges
func test_pipe_retreat() -> void:
	at.log_("--- Abu Mawasir: retreat underground")
	var s = Game.world.site_by_id("S3")
	var b: PipeBeast = Game.creatures.spawn_pipe(s, Vector3(s.x, 0.0, s.z))
	P.place_at(Vector3(s.x + 6, 0.2, s.z + 6), 0)
	var k := 0
	while b.state != "chase" and k < 60 * 6:
		await at.frames(1)
		k += 1
	P.place_at(Vector3(s.x + 45, 0.2, s.z + 6), 0)
	k = 0
	while b.state != "hidden" and k < 60 * 20:
		await at.frames(1)
		k += 1
	var sank: bool = b.state == "hidden" and b.retreats == 1
	P.place_at(Vector3(s.x + 6, 0.2, s.z + 6), 0)
	k = 0
	while b.state != "chase" and k < 60 * 8:
		await at.frames(1)
		k += 1
	at.check("Abu Mawasir sinks back underground when you leave and re-emerges when you return", sank and b.state == "chase", "state %s retreats %d" % [b.state, b.retreats])
	Game.creatures.clear_pipes()
	await at.wait(0.2)

# ------------------------------------------------------------------ boss
## story: Mission 3's fight (the bump ends "slain" and the finale takes over; no shattering, no title card)
func fight_boss(m: Dictionary, story := false) -> bool:
	var B: SpeedBumpBoss = m.bump
	var C := SpeedBumpBoss.C
	at.log_("  مطب الحارة: walking in")
	await equip_rifle()
	# walk in through the east gate like a player
	var ok: bool = await at.walk_to(Vector3(C.x + 24, 0, C.z), 0.6, 15.0)
	# keep walking in until the cutscene takes over
	aim_at(Vector3(C.x, 1.4, C.z))
	Input.action_press("move_forward")
	var kk := 0
	while B.state == "dormant" and kk < 60 * 8:
		await at.frames(1)
		kk += 1
	Input.action_release("move_forward")
	ok = ok and B.state == "intro"
	await at.wait(0.5)
	at.check("Boss intro: entering the yard starts the cutscene (letterbox, camera, controls locked)", B.state == "intro" and Game.combat_hud.letterbox > 0.5 and main.cam.free_cam != null and not P.controls, "state %s walked %s" % [B.state, ok])
	await at.wait(2.9)
	await at.shot("boss_intro_rise")
	await at.wait(1.2)
	await at.shot("boss_intro_title")
	var k := 0
	while B.state == "intro" and k < 60 * 6:
		await at.frames(1)
		k += 1
	at.check("Intro ends: boss bar with the Arabic name, music, controls back", B.state == "fight" and Game.combat_hud.boss_frac > 0.99 and Game.combat_hud.boss_name_ar == "مطب الحارة" and P.controls and (Sfx.music_p[0].playing or Sfx.music_p[1].playing))
	# a toast during the fight sits below the boss bar (name, bar, phase title), not over the name
	await at.wait(0.6)
	Game.hud.toast("You fell into the excavation. Use the ladder!", "warn")
	await at.frames(3)
	var tp: Control = Game.hud.toasts.get_child(Game.hud.toasts.get_child_count() - 1)
	var bar_bottom: float = Game.combat_hud.top_reserved()
	# both are full-screen canvas items on the same layer setup: compare in screen space
	var t_top: float = tp.get_global_rect().position.y - Game.combat_hud.get_global_rect().position.y
	at.check("Toast during a boss fight sits below the boss bar", bar_bottom > 0.0 and t_top >= bar_bottom, "toast top %.0f, bar block ends %.0f" % [t_top, bar_bottom])
	await at.shot("boss_toast")
	var step_i: int = m.i
	var phases := {}
	var atk := {}
	var hurt_acc := {"v": 0.0}
	var on_hurt := func(dmg, _k): hurt_acc.v += dmg
	P.hurt_signal.connect(on_hurt)
	var core_hits := 0
	var armor_hits := 0
	var hits0 := 0
	var shots := {}
	var money0 := int(Game.S.money)
	Input.action_press("aim")
	k = 0
	while not B.defeated and k < 60 * 300:
		await at.frames(1)
		k += 1
		top_up()
		phases[B.phase] = true
		if B._atk != "":
			atk[B._atk] = true
		# stay a sensible distance away; dodge to the side every few seconds
		var rel: Vector3 = P.global_position - B.pos
		rel.y = 0
		if B._atk == "wave" and B._atk_data.has("gap") and int(B._atk_data.stage) == 1:
			P.place_at(Vector3(C.x + float(B._atk_data.gap), 0.2, P.global_position.z), P.yaw)
		elif rel.length() < 6.0 or rel.length() > 17.0 or not B._in_arena(P.global_position, -2.0):
			var want: Vector3 = B.pos + (rel.normalized() if rel.length() > 0.1 else Vector3.RIGHT) * 10.0
			want.x = clampf(want.x, C.x - 17, C.x + 17)
			want.z = clampf(want.z, C.z - 17, C.z + 17)
			P.place_at(Vector3(want.x, 0.2, want.z), P.yaw)
		# jump the shockwave rings
		for r in B.rings:
			var d := Vector2(P.global_position.x - r.c.x, P.global_position.z - r.c.z).length()
			if d - r.r < 1.6 and d - r.r > 0.6 and P.is_on_floor():
				await at.tap("jump")
		var tgt: Vector3
		if B.core_exposed():
			tgt = B.core.global_position + Vector3(0, 0.25, 0)
		else:
			var sg: Dictionary = B.segs[(k / 30) % SpeedBumpBoss.SEGS]
			tgt = (sg.piv as Node3D).global_transform * Vector3(0, SpeedBumpBoss.HH * 0.45, 0)
		aim_at(tgt)
		# like a careful player: pour fire into the core, only short bursts at the asphalt shell
		var fire: bool = B.is_vulnerable() and B.state == "fight" and (B.core_exposed() or k % 240 < 25)
		if fire != Input.is_action_pressed("use_tool"):
			if fire:
				Input.action_press("use_tool")
			else:
				Input.action_release("use_tool")
		if W.shots_fired != hits0:
			hits0 = W.shots_fired
			if W.last_shot.get("hit", "") == "enemy":
				if W.last_shot.get("zone", "") == "weak":
					core_hits += 1
				else:
					armor_hits += 1
		# screenshots of each signature moment
		for key in ["launch", "ridge", "slam", "traffic", "potholes", "wave"]:
			if B._atk == key and B._atk_t > 0.5 and not shots.has(key):
				shots[key] = true
				await at.shot("boss_" + key)
		if B.core_exposed() and not shots.has("core"):
			shots.core = true
			await at.shot("boss_core_open")
		if B.cars.size() > 0 and B.cars[-1].stage == "air" and not shots.has("car_air"):
			shots.car_air = true
			await at.shot("boss_car_launch")
	Input.action_release("use_tool")
	var hurt: float = hurt_acc.v
	at.log_("  fight lasted %.0f s of game time" % (k / 60.0))
	at.log_("  phases %s attacks %s core hits %d armour hits %d openings %d car hits %d damage taken %.0f" % [str(phases.keys()), str(atk.keys()), core_hits, armor_hits, B.stats.openings, B.stats.car_hits, hurt])
	at.check("Boss goes through all three phases", phases.has(1) and phases.has(2) and phases.has(3), str(phases.keys()))
	at.check("Phase 1 attacks: asphalt launch, ridge, slam", atk.has("launch") and atk.has("ridge") and atk.has("slam"), str(atk.keys()))

	at.check("Phase 3: the Rolling Wave", atk.has("wave"))
	at.check("Openings expose the core; core shots do double damage", B.stats.openings >= 2 and core_hits > 0 and armor_hits > 0, "openings %d core %d armour %d" % [B.stats.openings, core_hits, armor_hits])
	at.check("Boss attacks hurt the player", hurt > 0.0, "%.0f" % hurt)
	if story:
		P.hurt_signal.disconnect(on_hurt)
		Input.action_release("aim")
		return B.defeated
	var k2 := 0
	while m.i == step_i and k2 < 60 * 4:
		await at.frames(1)
		k2 += 1
	await at.wait(3.0)
	at.check("Phase 2: traffic chaos (car hits the bump and crashes into the tyre stacks), potholes", atk.has("traffic") and B.stats.car_hits >= 1 and B.wrecks.size() >= 1 and atk.has("potholes"), "car hits %d wrecks %d" % [B.stats.car_hits, B.wrecks.size()])
	at.check("Boss defeated: crumbles, reward paid, mission step complete", B.state == "dead" and B.pieces.size() == SpeedBumpBoss.SEGS and int(Game.S.money) >= money0 + SpeedBumpBoss.REWARD_MONEY and m.i != step_i)
	await at.wait(1.5)
	await at.shot("boss_dead")
	P.hurt_signal.disconnect(on_hurt)
	Input.action_release("aim")
	return m.i != step_i

# ------------------------------------------------------------------ captures
## --akmodel: the rifle on its own, studio views by day
func ak_model_shots() -> void:
	main.hud.hud_layer.visible = false
	Game.S.clock = 12 * 60
	var base := Vector3(-102.0, 1.2, -160.0)
	P.place_at(Vector3(-96.0, 0.2, -150.0), 0.0)
	var g: Dictionary = AK47Model.build()
	main.add_child(g.root)
	g.root.position = base
	g.root.rotation.y = PI / 2       # muzzle towards +x
	await at.wait(1.0)
	var views := [["ak01_right", Vector3(0.1, 0.05, -1.0), Vector3(0.1, 0.0, 0.0)], ["ak02_left", Vector3(0.1, 0.05, 1.0), Vector3(0.1, 0.0, 0.0)],
		["ak03_front34", Vector3(1.0, 0.35, -0.6), Vector3(0.2, 0.0, 0.0)], ["ak04_rear34", Vector3(-0.9, 0.3, 0.6), Vector3(-0.1, -0.02, 0.0)],
		["ak05_top", Vector3(0.1, 1.0, -0.05), Vector3(0.1, 0.0, 0.0)], ["ak06_receiver", Vector3(0.05, 0.05, -0.38), Vector3(0.05, -0.02, 0.0)]]
	for v in views:
		main.cam.free_cam = [base + v[1], base + v[2]]
		await at.wait(0.4)
		await at.shot(v[0])
	main.cam.free_cam = null
	g.root.queue_free()

## --combatshots: the rifle in the hands (third person views) — fast visual check of the IK
func rifle_pose_shots() -> void:
	Game.S.clock = 12 * 60
	var base := Vector3(-140.0, 0.2, 35.0)
	P.place_at(base, -PI / 2)
	await at.clear_traffic(base, 60.0)
	await at.wait(0.5)
	await equip_rifle()
	main.hud.hud_layer.visible = false
	var pr := P.global_position
	var views := [["rifle_lowready_side", Vector3(-2.2, 1.3, -0.3)], ["rifle_lowready_front", Vector3(0.4, 1.4, -2.4)]]
	for v in views:
		main.cam.free_cam = [pr + P.rig.global_transform.basis * v[1], pr + Vector3(0, 1.2, 0)]
		await at.wait(0.5)
		await at.shot(v[0])
	main.cam.free_cam = null
	aim_at(base + Vector3(-30, 1.4, 0))
	Input.action_press("aim")
	await at.wait(0.8)
	views = [["rifle_aim_side", Vector3(-2.0, 1.5, -0.4)], ["rifle_aim_front", Vector3(0.8, 1.6, -2.2)], ["rifle_aim_back", Vector3(1.6, 1.7, 1.6)]]
	for v in views:
		main.cam.free_cam = [pr + P.rig.global_transform.basis * v[1], pr + P.rig.global_transform.basis * Vector3(0, 1.3, -0.2)]
		await at.wait(0.3)
		await at.shot(v[0])
	main.cam.free_cam = null
	Input.action_release("aim")
	Game.S.ak.mag = 4
	await at.tap("reload")
	await at.wait(0.6)
	main.cam.free_cam = [pr + P.rig.global_transform.basis * Vector3(-1.6, 1.4, -1.0), pr + Vector3(0, 1.1, 0)]
	await at.wait(0.05)
	await at.shot("rifle_reload_magout")
	await at.wait(1.4)
	await at.shot("rifle_reload_rack")
	main.cam.free_cam = null
	main.hud.hud_layer.visible = true
	await at.wait(1.0)
	await at.tap("weapon")
	await at.wait(0.8)
	main.hud.hud_layer.visible = false
	main.cam.free_cam = [pr + Vector3(1.6, 1.5, 1.8), pr + Vector3(0, 1.2, 0)]
	await at.wait(0.3)
	await at.shot("rifle_slung")
	main.cam.free_cam = null
	main.hud.hud_layer.visible = true
	# gameplay camera (what the player sees), HUD on: hotbar weapon slot + "30 / ∞"
	await at.tap("weapon")
	await at.wait(0.8)
	Game.S.ak.mag = 30
	await at.wait(0.3)
	await at.shot("rifle_hud_equipped")
	# moving with the rifle: side views mid-stride from a free camera beside the player
	for mv in [["rifle_strafe_aim", ["move_right"], 0.0, true], ["rifle_backpedal_aim", ["move_back"], PI / 2, true], ["rifle_walk_lowready", ["move_forward"], PI / 2, false]]:
		P.place_at(base, P.yaw)
		main.cam.yaw = mv[2]
		await at.wait(0.3)
		if mv[3]:
			Input.action_press("aim")
		for k in mv[1]:
			Input.action_press(k)
		await at.wait(1.1)
		await at.shot(mv[0] + "_view")
		var pp := P.global_position
		var side := Vector3(cos(main.cam.yaw), 0, -sin(main.cam.yaw))
		var fwd := Vector3(-sin(main.cam.yaw), 0, -cos(main.cam.yaw))
		main.hud.hud_layer.visible = false
		main.cam.free_cam = [pp + fwd * 2.6 + side * 1.4 + Vector3(0, 1.5, 0), pp + Vector3(0, 1.0, 0)]
		await at.frames(2)
		await at.shot(mv[0])
		main.cam.free_cam = null
		main.hud.hud_layer.visible = true
		for k in mv[1]:
			Input.action_release(k)
		Input.action_release("aim")
		await at.wait(0.3)
	await at.tap("weapon")
	await at.wait(0.6)
	await at.shot("rifle_hud_slung")
	if "--rifleonly" in OS.get_cmdline_user_args():
		return
	# pipe beast model studio views
	var s = Game.world.site_by_id("S3")
	var b: PipeBeast = Game.creatures.spawn_pipe(s, Vector3(s.x, 0.0, s.z))
	b.awake_r = 0.0
	b.visible = true
	b.state = "idle"
	b.global_position = Vector3(s.x, 0.0, s.z)
	P.place_at(Vector3(s.x + 30, 0.2, s.z + 30), 0)
	main.hud.hud_layer.visible = false
	await at.wait(0.5)
	var bp: Vector3 = b.global_position
	for v in [["pipe_model_front", Vector3(0.8, 2.0, 4.2)], ["pipe_model_side", Vector3(4.2, 1.8, 0.6)], ["pipe_model_back", Vector3(-1.5, 2.6, -3.8)], ["pipe_model_head", Vector3(0.4, 2.4, 1.8)]]:
		main.cam.free_cam = [bp + v[1], bp + Vector3(0, 1.4 if v[0] != "pipe_model_head" else 2.1, 0)]
		await at.wait(0.4)
		await at.shot(v[0])
	main.cam.free_cam = null
	main.hud.hud_layer.visible = true
	Game.creatures.clear_pipes()
