extends Node3D
## Dev harness: character lookbook. Renders every sculpted character in a studio (front, 3/4, back,
## face close-ups) plus animation poses, and saves screenshots.
## Run: godot --path . scenes/dev/rig_test.tscn -- --out=<dir> [--only=a,b]
var shots := []
var out_dir := "user://shots"
var t := 0.0
var idx := 0
var rigs := {}
var cam: Camera3D
const CAST := ["engineer", "worker", "security", "receptionist", "clerk_glasses", "clerk_shemagh", "officer_woman", "manager",
	"citizen_elder", "citizen_young", "citizen_casual", "citizen_woman"]

func _ready() -> void:
	var only := []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out_dir = a.substr(6)
		if a.begins_with("--only="):
			only = a.substr(7).split(",")
	DirAccess.make_dir_recursive_absolute(out_dir)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color("#cfd6dc")
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color("#c9d3e0")
	e.ambient_light_energy = 0.55
	e.tonemap_mode = Environment.TONE_MAPPER_AGX
	e.ssao_enabled = true
	env.environment = e
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.75, 0.5, 0)
	sun.light_energy = 1.6
	sun.shadow_enabled = true
	add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation = Vector3(-0.3, PI + 0.7, 0)
	fill.light_energy = 0.45
	fill.light_color = Color("#bcd2ff")
	add_child(fill)
	var floor_m := StandardMaterial3D.new()
	floor_m.albedo_color = Color("#9da3a6")
	var fl := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(40, 40)
	fl.mesh = pm
	fl.material_override = floor_m
	add_child(fl)
	var list: Array = CAST if only.is_empty() else only
	var x := 0.0
	for n in list:
		var r := HumanRig.new(n, n)
		add_child(r)
		r.position = Vector3(x, 0, 0)
		rigs[n] = r
		x += 1.1
	cam = Camera3D.new()
	cam.fov = 40
	add_child(cam)
	cam.current = true
	var mid := (x - 1.1) / 2.0
	shots.append(["lineup_front", Vector3(mid, 1.2, 9.5 + list.size() * 0.35), Vector3(mid, 0.95, 0), {}])
	shots.append(["lineup_back", Vector3(mid, 1.2, -9.5 - list.size() * 0.35), Vector3(mid, 0.95, 0), {}])
	for n in list:
		var p: Vector3 = rigs[n].position
		shots.append([n + "_34", p + Vector3(1.5, 1.35, 2.9), p + Vector3(0, 0.95, 0), {}])
		shots.append([n + "_face", p + Vector3(0.28, 1.76, 0.62), p + Vector3(0, 1.72, 0), {}])
	var e0: String = list[0]
	var p0: Vector3 = rigs[e0].position
	shots.append(["anim_walk", p0 + Vector3(2.4, 1.2, 1.2), p0 + Vector3(0, 0.95, 0), {"rig": e0, "speed": 1.6}])
	shots.append(["anim_run", p0 + Vector3(2.4, 1.2, 1.2), p0 + Vector3(0, 0.95, 0), {"rig": e0, "speed": 5.5}])
	shots.append(["anim_dig", p0 + Vector3(2.0, 1.4, 2.0), p0 + Vector3(0, 0.8, 0), {"rig": e0, "action": "dig", "tool": "shovel"}])
	shots.append(["anim_swing", p0 + Vector3(2.0, 1.4, 2.0), p0 + Vector3(0, 1.0, 0), {"rig": e0, "action": "swing", "tool": "pickaxe"}])
	shots.append(["anim_twist", p0 + Vector3(2.0, 1.3, 2.0), p0 + Vector3(0, 0.7, 0), {"rig": e0, "action": "twist", "tool": "wrench", "gloves": true}])
	# game-distance views (LODs active)
	for a in ["wave", "climb", "swing", "hands"]:
		var o2 := {"rig": e0, "action": a, "tool": "pickaxe" if a == "swing" else ""}
		shots.append(["far_" + a, p0 + Vector3(2.2, 2.6, 4.2), p0 + Vector3(0, 1.1, 0), o2])
	for a in ["hands", "twist", "wave"]:
		var og := {"rig": e0, "action": a, "tool": "wrench" if a == "twist" else "", "gloves": true}
		shots.append(["glove_" + a, p0 + Vector3(0.9, 1.5, 1.5), p0 + Vector3(0, 1.2, 0), og])
	# close-ups of arm-raising actions (clothing / skin colour consistency)
	for a in [["climb", ""], ["wave", ""], ["phone", ""], ["swing", "pickaxe"], ["jack", "jackhammer"], ["weld", "welder"], ["hands", ""], ["place", ""]]:
		var o := {"rig": e0, "action": a[0], "tool": a[1]}
		shots.append(["arm_" + a[0] + "_f", p0 + Vector3(0.9, 1.5, 1.5), p0 + Vector3(0, 1.25, 0), o])
		shots.append(["arm_" + a[0] + "_b", p0 + Vector3(-1.1, 1.6, -1.3), p0 + Vector3(0, 1.25, 0), o])
	# every character with both arms raised, front and back (clothing must follow the arms)
	for n in list:
		var pn: Vector3 = rigs[n].position
		shots.append([n + "_climb_b", pn + Vector3(-1.1, 1.6, -1.6), pn + Vector3(0, 1.2, 0), {"rig": n, "action": "climb"}])
		shots.append([n + "_wave_f", pn + Vector3(1.0, 1.5, 1.7), pn + Vector3(0, 1.25, 0), {"rig": n, "action": "wave"}])
		shots.append([n + "_phone_b", pn + Vector3(-0.9, 1.6, -1.5), pn + Vector3(0, 1.3, 0), {"rig": n, "action": "phone"}])
		shots.append([n + "_talk_b", pn + Vector3(0.9, 1.6, -1.5), pn + Vector3(0, 1.3, 0), {"rig": n, "action": "talk"}])
		shots.append([n + "_hands_f", pn + Vector3(0.6, 1.6, 1.6), pn + Vector3(0, 1.3, 0), {"rig": n, "action": "hands"}])
		shots.append([n + "_walk_s", pn + Vector3(1.6, 1.0, 0.4), pn + Vector3(0, 0.85, 0), {"rig": n, "speed": 1.6}])
	if rigs.size() > 1:
		var e1: String = list[min(8, list.size() - 1)]
		var p1: Vector3 = rigs[e1].position
		shots.append(["anim_walk_robe", p1 + Vector3(2.4, 1.2, 1.2), p1 + Vector3(0, 0.95, 0), {"rig": e1, "speed": 1.6}])
		shots.append(["anim_talk_robe", p1 + Vector3(1.6, 1.4, 2.2), p1 + Vector3(0, 1.1, 0), {"rig": e1, "action": "talk"}])

func _enter_tree() -> void:
	if "--nolod" in OS.get_cmdline_user_args():
		get_viewport().mesh_lod_threshold = 0.0

func _process(dt: float) -> void:
	t += dt
	if idx >= shots.size():
		get_tree().quit()
		return
	var s = shots[idx]
	cam.position = s[1]
	cam.look_at(s[2])
	var o: Dictionary = s[3]
	for n in rigs:
		var r: HumanRig = rigs[n]
		var mine: bool = o.get("rig", "") == n
		r.set_locomotion(o.get("speed", 0.0) if mine else 0.0, 0.0, 0.0, dt)
		r.set_action(o.get("action", "") if mine else "", dt)
	if o.has("rig") and t < dt * 1.5:
		var r: HumanRig = rigs[o.rig]
		r.hold(o.get("tool", ""))
		r.set_gloves(o.get("gloves", false))
	if t > 1.4:
		var img := get_viewport().get_texture().get_image()
		img.save_png(out_dir + "/" + s[0] + ".png")
		print("shot ", s[0])
		t = 0.0
		idx += 1
