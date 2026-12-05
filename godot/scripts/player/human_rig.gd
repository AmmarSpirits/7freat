class_name HumanRig
extends Node3D
## Stylized humanoid: a real Skeleton3D (18 bones) driving a sculpted, seamless skinned mesh (see
## _build_mesh), an AnimationPlayer with authored clips (cubic-interpolated keys with overlap and
## follow-through) and an AnimationTree that blends locomotion, turning, airborne, full-body work
## actions and one-shots.

const BONES := [
	["root", -1, Vector3(0, 0, 0)],
	["hips", 0, Vector3(0, 0.95, 0)],
	["spine", 1, Vector3(0, 0.12, 0)],
	["chest", 2, Vector3(0, 0.22, 0)],
	["neck", 3, Vector3(0, 0.24, 0)],
	["head", 4, Vector3(0, 0.09, 0)],
	["upperarm.L", 3, Vector3(0.215, 0.19, 0)],
	["forearm.L", 6, Vector3(0, -0.29, 0)],
	["hand.L", 7, Vector3(0, -0.26, 0)],
	["upperarm.R", 3, Vector3(-0.215, 0.19, 0)],
	["forearm.R", 9, Vector3(0, -0.29, 0)],
	["hand.R", 10, Vector3(0, -0.26, 0)],
	["thigh.L", 1, Vector3(0.105, -0.04, 0)],
	["shin.L", 12, Vector3(0, -0.44, 0)],
	["foot.L", 13, Vector3(0, -0.42, 0)],
	["thigh.R", 1, Vector3(-0.105, -0.04, 0)],
	["shin.R", 15, Vector3(0, -0.44, 0)],
	["foot.R", 16, Vector3(0, -0.42, 0)],
]

const ACTIONS := ["dig", "swing", "jack", "measure", "place", "push", "rake", "twist", "hands", "weld", "climb", "talk", "drive",
	"sit_type", "sit_idle", "phone", "wave"]
const ONESHOTS := ["enter_vehicle", "exit_vehicle", "interact", "hurt", "land"]

var outfit := "engineer"
var skel: Skeleton3D
var player: AnimationPlayer
var tree: AnimationTree
var mesh_i: MeshInstance3D
var hand_r: BoneAttachment3D
var head_att: BoneAttachment3D
var held: Node3D = null
var aim_mod: AimModifier
var foot_lock: FootLock
var loco_speed := 0.0
static var foot_lock_disabled := false   # dev: compare with/without foot locking
var bone_idx := {}
var world_pos := {}
var variant := ""
var body_mat: ShaderMaterial
var action := ""
var action_w := 0.0
var _turn := 0.0
var _air := 0.0
var helmet_lamp: MeshInstance3D
var loco_scale_override := -1.0
var anim_speed := 1.0       # playback rate (NPCs walk slower than the player's gait)

## o: "engineer" (player), "citizen" (random citizen look) or any baked variant name
## (worker, security, receptionist, clerk_glasses, clerk_shemagh, officer_woman, manager, citizen_*)
func _init(o := "engineer", v := "") -> void:
	outfit = o
	variant = v

func _ready() -> void:
	_build_skeleton()
	_build_mesh()
	_build_animations()
	_build_tree()
	foot_lock = FootLock.new()
	foot_lock.rig = self
	skel.add_child(foot_lock)
	aim_mod = AimModifier.new()
	aim_mod.rig = self
	skel.add_child(aim_mod)

# ------------------------------------------------------------------ skeleton
func _build_skeleton() -> void:
	skel = Skeleton3D.new()
	skel.name = "Skeleton3D"
	add_child(skel)
	for b in BONES:
		var i := skel.get_bone_count()
		skel.add_bone(b[0])
		bone_idx[b[0]] = i
		if b[1] >= 0:
			skel.set_bone_parent(i, b[1])
		skel.set_bone_rest(i, Transform3D(Basis.IDENTITY, b[2]))
		skel.set_bone_pose_position(i, b[2])
		var parent_pos: Vector3 = world_pos[BONES[b[1]][0]] if b[1] >= 0 else Vector3.ZERO
		world_pos[b[0]] = parent_pos + b[2]
	hand_r = BoneAttachment3D.new()
	hand_r.bone_name = "hand.R"
	skel.add_child(hand_r)
	head_att = BoneAttachment3D.new()
	head_att.bone_name = "head"
	skel.add_child(head_att)

# ------------------------------------------------------------------ mesh
## Sculpted, seamless character meshes (tools/sculpt_characters.py → tools/bake_characters.gd):
## one smooth skinned surface per character with clothing layers, faces and hands, painted per
## triangle and drawn with assets/shaders/character.gdshader. Generated LODs keep crowds cheap.
const CITIZENS := ["citizen_elder", "citizen_young", "citizen_casual", "citizen_woman"]
const SHADER := preload("res://assets/shaders/character.gdshader")
static var _mesh_cache := {}

static func variant_mesh(v: String) -> Mesh:
	if not _mesh_cache.has(v):
		var path := "res://assets/characters/%s.res" % v
		_mesh_cache[v] = load(path) if ResourceLoader.exists(path) else load("res://assets/characters/engineer.res")
	return _mesh_cache[v]

func _build_mesh() -> void:
	if variant == "":
		variant = CITIZENS[randi() % CITIZENS.size()] if outfit == "citizen" else outfit
	mesh_i = MeshInstance3D.new()
	mesh_i.name = "Body"
	mesh_i.mesh = variant_mesh(variant)
	skel.add_child(mesh_i)
	mesh_i.skeleton = NodePath("..")
	mesh_i.skin = skel.create_skin_from_rest_transforms()
	body_mat = ShaderMaterial.new()
	body_mat.shader = SHADER
	mesh_i.material_override = body_mat
	if variant == "engineer":
		# helmet lamp (lights up with the flashlight)
		helmet_lamp = U.mesh_node(U.box(0.042, 0.024, 0.016), U.emissive(Color("#ffffee"), 0.0), Vector3(0, 0.172, 0.142), head_att)
		helmet_lamp.rotation.x = -0.3

func set_gloves(on: bool) -> void:
	body_mat.set_shader_parameter("gloves", 1.0 if on else 0.0)

func set_night(n: float) -> void:
	body_mat.set_shader_parameter("night", n)

func hold(tool_id: String) -> void:
	if held:
		held.queue_free()
		held = null
	set_gloves(tool_id == "gloves")
	if tool_id == "" or tool_id == "gloves":
		return
	held = ToolModels.model(tool_id)
	held.position = Vector3(0, -0.08, 0.02)
	hand_r.add_child(held)

# ------------------------------------------------------------------ animation authoring
## Pose = {bone: Vector3(pitch, yaw, roll)} in radians. Arms: pitch < 0 raises forward, roll > 0 spreads
## outward (mirrored automatically for the right side). Legs: pitch < 0 lifts the thigh forward,
## shin pitch > 0 bends the knee. "hipsY"/"hipsZ" move the pelvis (crouch, bob).
func _q(bone: String, e: Vector3) -> Quaternion:
	var roll := e.z
	var yaw := e.y
	if bone.ends_with(".R"):
		roll = -roll
		yaw = -yaw
	return Quaternion(Vector3.RIGHT, e.x) * Quaternion(Vector3.UP, yaw) * Quaternion(Vector3.BACK, roll)

func _mirror(p: Dictionary) -> Dictionary:
	var o := {}
	for k in p:
		var v = p[k]
		var nk: String = k
		if k.ends_with(".L"):
			nk = k.trim_suffix(".L") + ".R"
		elif k.ends_with(".R"):
			nk = k.trim_suffix(".R") + ".L"
		if v is Vector3 and not (nk.ends_with(".L") or nk.ends_with(".R")):
			v = Vector3(v.x, -v.y, -v.z)
		o[nk] = v
	return o

const RELAX := {"upperarm.L": Vector3(0.04, 0, 0.13), "upperarm.R": Vector3(0.04, 0, 0.13), "forearm.L": Vector3(-0.18, 0, 0), "forearm.R": Vector3(-0.18, 0, 0),
	"hand.L": Vector3(0, 0, 0), "hand.R": Vector3(0, 0, 0), "spine": Vector3.ZERO, "chest": Vector3.ZERO, "neck": Vector3.ZERO, "head": Vector3.ZERO,
	"thigh.L": Vector3.ZERO, "thigh.R": Vector3.ZERO, "shin.L": Vector3(0.03, 0, 0), "shin.R": Vector3(0.03, 0, 0), "foot.L": Vector3.ZERO, "foot.R": Vector3.ZERO, "hips": Vector3.ZERO, "hipsY": 0.0, "hipsZ": 0.0}

func _full(p: Dictionary) -> Dictionary:
	var o := RELAX.duplicate()
	for k in p:
		o[k] = p[k]
	return o

## keys: [[time, pose], ...] → Animation (cubic interpolation, loops when loop=true)
func _clip(keys: Array, length: float, loop := true) -> Animation:
	var a := Animation.new()
	a.length = length
	a.loop_mode = Animation.LOOP_LINEAR if loop else Animation.LOOP_NONE
	var poses := []
	for k in keys:
		poses.append([k[0], _full(k[1])])
	for bone in RELAX:
		if bone == "hipsY" or bone == "hipsZ":
			continue
		var t := a.add_track(Animation.TYPE_ROTATION_3D)
		a.track_set_path(t, "Skeleton3D:" + bone)
		a.track_set_interpolation_type(t, Animation.INTERPOLATION_CUBIC)
		for p in poses:
			a.rotation_track_insert_key(t, p[0], _q(bone, p[1][bone]))
	var tp := a.add_track(Animation.TYPE_POSITION_3D)
	a.track_set_path(tp, "Skeleton3D:hips")
	a.track_set_interpolation_type(tp, Animation.INTERPOLATION_CUBIC)
	for p in poses:
		a.position_track_insert_key(tp, p[0], Vector3(0, 0.95 + float(p[1].hipsY), float(p[1].hipsZ)))
	return a

func _cycle(half: Array, length: float) -> Animation:
	## half-cycle keys (0..0.5 of the cycle) mirrored to build a symmetric gait
	var keys := []
	for k in half:
		keys.append([k[0] * length, k[1]])
	for k in half:
		keys.append([(k[0] + 0.5) * length, _mirror(k[1])])
	keys.append([length, half[0][1]])
	return _clip(keys, length)

func _build_animations() -> void:
	player = AnimationPlayer.new()
	player.name = "AnimationPlayer"
	add_child(player)
	var lib := AnimationLibrary.new()
	var A := {}
	A.idle = _clip([
		[0.0, {"chest": Vector3(0.02, 0, 0), "upperarm.L": Vector3(0.04, 0, 0.13), "upperarm.R": Vector3(0.05, 0, 0.12)}],
		[1.6, {"chest": Vector3(-0.015, 0.02, 0), "head": Vector3(0.02, 0.1, 0), "upperarm.L": Vector3(0.07, 0, 0.15), "upperarm.R": Vector3(0.02, 0, 0.11), "hipsY": -0.006, "hips": Vector3(0, 0, 0.02), "spine": Vector3(0, 0, -0.02)}],
		[3.2, {"chest": Vector3(0.02, 0, 0), "head": Vector3(0.0, -0.06, 0), "upperarm.L": Vector3(0.04, 0, 0.13), "upperarm.R": Vector3(0.05, 0, 0.12)}],
		[4.8, {"chest": Vector3(0.02, 0, 0), "upperarm.L": Vector3(0.04, 0, 0.13), "upperarm.R": Vector3(0.05, 0, 0.12)}],
	], 4.8)
	# stroll (NPC pace, ~1.3 m/s): contact (L heel strikes forward) → passing, mirrored for the right leg
	A.stroll = _cycle([
		[0.0, {"thigh.L": Vector3(-0.48, 0, 0), "shin.L": Vector3(0.06, 0, 0), "foot.L": Vector3(-0.2, 0, 0), "thigh.R": Vector3(0.36, 0, 0), "shin.R": Vector3(0.32, 0, 0), "foot.R": Vector3(0.3, 0, 0),
			"upperarm.L": Vector3(0.38, 0, 0.12), "forearm.L": Vector3(-0.2, 0, 0), "upperarm.R": Vector3(-0.36, 0, 0.12), "forearm.R": Vector3(-0.45, 0, 0),
			"hips": Vector3(0, 0.09, 0), "chest": Vector3(0.05, -0.12, 0), "head": Vector3(-0.03, 0.03, 0), "hipsY": -0.035}],
		[0.25, {"thigh.L": Vector3(0.02, 0, 0), "shin.L": Vector3(0.1, 0, 0), "foot.L": Vector3(0.02, 0, 0), "thigh.R": Vector3(-0.22, 0, 0), "shin.R": Vector3(0.95, 0, 0), "foot.R": Vector3(0.1, 0, 0),
			"upperarm.L": Vector3(0.02, 0, 0.12), "forearm.L": Vector3(-0.26, 0, 0), "upperarm.R": Vector3(0.0, 0, 0.12), "forearm.R": Vector3(-0.3, 0, 0),
			"hips": Vector3(0, 0.0, 0.04), "chest": Vector3(0.05, 0.0, -0.02), "hipsY": 0.022}],
	], 1.0)
	# walk (player, 3.3 m/s – a brisk stride): longer swing, more knee lift and arm swing than the stroll
	A.walk = _cycle([
		[0.0, {"thigh.L": Vector3(-0.62, 0, 0), "shin.L": Vector3(0.08, 0, 0), "foot.L": Vector3(-0.25, 0, 0), "thigh.R": Vector3(0.46, 0, 0), "shin.R": Vector3(0.38, 0, 0), "foot.R": Vector3(0.36, 0, 0),
			"upperarm.L": Vector3(0.5, 0, 0.13), "forearm.L": Vector3(-0.3, 0, 0), "upperarm.R": Vector3(-0.5, 0, 0.13), "forearm.R": Vector3(-0.6, 0, 0),
			"hips": Vector3(0, 0.11, 0), "spine": Vector3(0.04, 0, 0), "chest": Vector3(0.06, -0.14, 0), "head": Vector3(-0.04, 0.04, 0), "hipsY": -0.045}],
		[0.25, {"thigh.L": Vector3(0.04, 0, 0), "shin.L": Vector3(0.12, 0, 0), "foot.L": Vector3(0.0, 0, 0), "thigh.R": Vector3(-0.3, 0, 0), "shin.R": Vector3(1.1, 0, 0), "foot.R": Vector3(0.12, 0, 0),
			"upperarm.L": Vector3(0.02, 0, 0.13), "forearm.L": Vector3(-0.35, 0, 0), "upperarm.R": Vector3(0.0, 0, 0.13), "forearm.R": Vector3(-0.4, 0, 0),
			"hips": Vector3(0, 0.0, 0.04), "spine": Vector3(0.04, 0, 0), "chest": Vector3(0.06, 0.0, -0.02), "hipsY": 0.02}],
	], 1.0)
	A.run = _cycle([
		[0.0, {"thigh.L": Vector3(-0.85, 0, 0), "shin.L": Vector3(0.3, 0, 0), "foot.L": Vector3(-0.1, 0, 0), "thigh.R": Vector3(0.5, 0, 0), "shin.R": Vector3(0.75, 0, 0), "foot.R": Vector3(0.35, 0, 0),
			"upperarm.L": Vector3(0.65, 0, 0.16), "forearm.L": Vector3(-1.0, 0, 0), "upperarm.R": Vector3(-0.85, 0, 0.14), "forearm.R": Vector3(-1.45, 0, 0),
			"hips": Vector3(0, 0.14, 0), "spine": Vector3(0.12, 0, 0), "chest": Vector3(0.12, -0.18, 0), "head": Vector3(-0.15, 0.05, 0), "hipsY": -0.05}],
		[0.25, {"thigh.L": Vector3(-0.05, 0, 0), "shin.L": Vector3(0.2, 0, 0), "foot.L": Vector3(0.1, 0, 0), "thigh.R": Vector3(-0.65, 0, 0), "shin.R": Vector3(1.75, 0, 0), "foot.R": Vector3(0.2, 0, 0),
			"upperarm.L": Vector3(0.0, 0, 0.16), "forearm.L": Vector3(-1.2, 0, 0), "upperarm.R": Vector3(-0.1, 0, 0.14), "forearm.R": Vector3(-1.25, 0, 0),
			"spine": Vector3(0.12, 0, 0), "chest": Vector3(0.12, 0, 0), "head": Vector3(-0.15, 0, 0), "hipsY": 0.045}],
	], 1.0)   # one cycle; the playback rate follows ground speed (see GAIT)
	# turn on the spot: upper-body sway only; FootLock places the feet with real steps
	A.turn = _cycle([
		[0.0, {"chest": Vector3(0.02, 0.06, 0), "upperarm.L": Vector3(0.15, 0, 0.14), "upperarm.R": Vector3(-0.1, 0, 0.14), "hipsY": -0.01}],
		[0.25, {"hipsY": -0.02}],
	], 0.7)
	A.jump = _clip([
		[0.0, {"thigh.L": Vector3(-0.8, 0, 0.05), "shin.L": Vector3(1.1, 0, 0), "thigh.R": Vector3(-0.15, 0, -0.05), "shin.R": Vector3(0.7, 0, 0), "foot.R": Vector3(0.4, 0, 0),
			"upperarm.L": Vector3(-0.6, 0, 0.55), "forearm.L": Vector3(-0.6, 0, 0), "upperarm.R": Vector3(-0.35, 0, 0.6), "forearm.R": Vector3(-0.4, 0, 0), "chest": Vector3(0.1, 0, 0)}],
		[0.5, {"thigh.L": Vector3(-0.7, 0, 0.05), "shin.L": Vector3(1.0, 0, 0), "thigh.R": Vector3(-0.25, 0, -0.05), "shin.R": Vector3(0.8, 0, 0), "foot.R": Vector3(0.3, 0, 0),
			"upperarm.L": Vector3(-0.5, 0, 0.7), "forearm.L": Vector3(-0.5, 0, 0), "upperarm.R": Vector3(-0.3, 0, 0.75), "forearm.R": Vector3(-0.5, 0, 0), "chest": Vector3(0.06, 0, 0)}],
		[1.0, {"thigh.L": Vector3(-0.8, 0, 0.05), "shin.L": Vector3(1.1, 0, 0), "thigh.R": Vector3(-0.15, 0, -0.05), "shin.R": Vector3(0.7, 0, 0), "foot.R": Vector3(0.4, 0, 0),
			"upperarm.L": Vector3(-0.6, 0, 0.55), "forearm.L": Vector3(-0.6, 0, 0), "upperarm.R": Vector3(-0.35, 0, 0.6), "forearm.R": Vector3(-0.4, 0, 0), "chest": Vector3(0.1, 0, 0)}],
	], 1.0)
	var knee := {"thigh.L": Vector3(-0.55, 0, 0.05), "shin.L": Vector3(0.85, 0, 0), "foot.L": Vector3(-0.25, 0, 0), "thigh.R": Vector3(-0.25, 0, -0.05), "shin.R": Vector3(0.6, 0, 0), "foot.R": Vector3(-0.3, 0, 0)}
	# shovel: drive the blade in, load, then lift and toss over the shoulder with a hip turn
	A.dig = _clip([
		[0.0, _with(knee, {"upperarm.R": Vector3(-0.55, 0.2, 0.1), "forearm.R": Vector3(-0.35, 0, 0), "upperarm.L": Vector3(-0.35, -0.3, 0.05), "forearm.L": Vector3(-0.3, 0, 0), "spine": Vector3(0.28, 0, 0), "chest": Vector3(0.25, 0.1, 0), "head": Vector3(0.1, 0, 0), "hipsY": -0.1, "hipsZ": -0.03})],
		[0.3, _with(knee, {"upperarm.R": Vector3(-0.42, 0.2, 0.1), "forearm.R": Vector3(-0.2, 0, 0), "upperarm.L": Vector3(-0.25, -0.3, 0.05), "forearm.L": Vector3(-0.2, 0, 0), "spine": Vector3(0.36, 0, 0), "chest": Vector3(0.3, 0.12, 0), "head": Vector3(0.15, 0, 0), "hipsY": -0.14, "hipsZ": -0.04})],
		[0.6, {"thigh.L": Vector3(-0.2, 0, 0.05), "shin.L": Vector3(0.3, 0, 0), "thigh.R": Vector3(-0.05, 0, -0.05), "shin.R": Vector3(0.25, 0, 0), "upperarm.R": Vector3(-1.25, 0.1, 0.25), "forearm.R": Vector3(-0.9, 0, 0), "upperarm.L": Vector3(-1.05, -0.4, 0.1), "forearm.L": Vector3(-0.7, 0, 0), "spine": Vector3(0.06, 0.25, 0), "chest": Vector3(0.0, 0.35, 0), "head": Vector3(-0.05, 0.2, 0), "hipsY": -0.03}],
		[0.9, _with(knee, {"upperarm.R": Vector3(-0.55, 0.2, 0.1), "forearm.R": Vector3(-0.35, 0, 0), "upperarm.L": Vector3(-0.35, -0.3, 0.05), "forearm.L": Vector3(-0.3, 0, 0), "spine": Vector3(0.28, 0, 0), "chest": Vector3(0.25, 0.1, 0), "head": Vector3(0.1, 0, 0), "hipsY": -0.1, "hipsZ": -0.03})],
	], 0.9)
	# pickaxe: wind up overhead, strike down with the body, recover
	var stance := {"thigh.L": Vector3(-0.35, 0, 0.08), "shin.L": Vector3(0.4, 0, 0), "thigh.R": Vector3(0.15, 0, -0.08), "shin.R": Vector3(0.3, 0, 0), "foot.L": Vector3(-0.05, 0, 0)}
	A.swing = _clip([
		[0.0, _with(stance, {"upperarm.R": Vector3(-0.55, 0, 0.05), "upperarm.L": Vector3(-0.5, 0, 0.05), "forearm.R": Vector3(-0.3, 0, 0), "forearm.L": Vector3(-0.35, 0, 0), "spine": Vector3(0.15, 0, 0), "chest": Vector3(0.1, 0, 0), "hipsY": -0.04})],
		[0.5, _with(stance, {"upperarm.R": Vector3(-2.85, 0, 0.05), "upperarm.L": Vector3(-2.7, 0, 0.05), "forearm.R": Vector3(-0.55, 0, 0), "forearm.L": Vector3(-0.6, 0, 0), "spine": Vector3(-0.12, 0, 0), "chest": Vector3(-0.15, 0, 0), "head": Vector3(-0.1, 0, 0), "hipsY": 0.0})],
		[0.62, _with(stance, {"upperarm.R": Vector3(-1.2, 0, 0.05), "upperarm.L": Vector3(-1.1, 0, 0.05), "forearm.R": Vector3(-0.15, 0, 0), "forearm.L": Vector3(-0.2, 0, 0), "spine": Vector3(0.35, 0, 0), "chest": Vector3(0.25, 0, 0), "head": Vector3(0.1, 0, 0), "hipsY": -0.1})],
		[0.7, _with(stance, {"upperarm.R": Vector3(-0.4, 0, 0.05), "upperarm.L": Vector3(-0.35, 0, 0.05), "forearm.R": Vector3(-0.1, 0, 0), "forearm.L": Vector3(-0.15, 0, 0), "spine": Vector3(0.42, 0, 0), "chest": Vector3(0.3, 0, 0), "head": Vector3(0.15, 0, 0), "hipsY": -0.12})],
		[1.0, _with(stance, {"upperarm.R": Vector3(-0.55, 0, 0.05), "upperarm.L": Vector3(-0.5, 0, 0.05), "forearm.R": Vector3(-0.3, 0, 0), "forearm.L": Vector3(-0.35, 0, 0), "spine": Vector3(0.15, 0, 0), "chest": Vector3(0.1, 0, 0), "hipsY": -0.04})],
	], 1.0)
	var jackp := _with(stance, {"upperarm.R": Vector3(-0.6, 0, 0.18), "upperarm.L": Vector3(-0.6, 0, 0.18), "forearm.R": Vector3(-0.45, 0, 0), "forearm.L": Vector3(-0.45, 0, 0), "spine": Vector3(0.18, 0, 0), "chest": Vector3(0.12, 0, 0), "head": Vector3(0.2, 0, 0), "hipsY": -0.06})
	A.jack = _clip([[0.0, jackp], [0.05, _with(jackp, {"hipsY": -0.085, "upperarm.R": Vector3(-0.55, 0, 0.2), "upperarm.L": Vector3(-0.55, 0, 0.2), "head": Vector3(0.24, 0, 0.02)})], [0.1, jackp]], 0.1)
	var squat := {"thigh.L": Vector3(-1.35, 0, 0.15), "shin.L": Vector3(2.0, 0, 0), "foot.L": Vector3(-0.6, 0, 0), "thigh.R": Vector3(-1.25, 0, -0.15), "shin.R": Vector3(2.0, 0, 0), "foot.R": Vector3(-0.7, 0, 0), "hipsY": -0.42, "hipsZ": -0.12}
	A.measure = _clip([
		[0.0, _with(squat, {"upperarm.R": Vector3(-1.15, 0, -0.15), "forearm.R": Vector3(-0.25, 0, 0), "upperarm.L": Vector3(-1.0, 0, -0.1), "forearm.L": Vector3(-0.35, 0, 0), "spine": Vector3(0.35, 0, 0), "chest": Vector3(0.2, 0, 0), "head": Vector3(0.35, 0, 0)})],
		[0.7, _with(squat, {"upperarm.R": Vector3(-1.1, 0.15, -0.1), "forearm.R": Vector3(-0.2, 0, 0), "upperarm.L": Vector3(-0.95, -0.1, -0.15), "forearm.L": Vector3(-0.45, 0, 0), "spine": Vector3(0.38, 0, 0), "chest": Vector3(0.22, 0.06, 0), "head": Vector3(0.38, 0.1, 0)})],
		[1.4, _with(squat, {"upperarm.R": Vector3(-1.15, 0, -0.15), "forearm.R": Vector3(-0.25, 0, 0), "upperarm.L": Vector3(-1.0, 0, -0.1), "forearm.L": Vector3(-0.35, 0, 0), "spine": Vector3(0.35, 0, 0), "chest": Vector3(0.2, 0, 0), "head": Vector3(0.35, 0, 0)})],
	], 1.4)
	var bend := {"thigh.L": Vector3(-0.5, 0, 0.1), "shin.L": Vector3(0.7, 0, 0), "thigh.R": Vector3(-0.4, 0, -0.1), "shin.R": Vector3(0.6, 0, 0), "foot.L": Vector3(-0.2, 0, 0), "foot.R": Vector3(-0.2, 0, 0), "hipsY": -0.14, "hipsZ": -0.1}
	A.place = _clip([
		[0.0, _with(bend, {"spine": Vector3(0.55, 0, 0), "chest": Vector3(0.35, 0, 0), "upperarm.R": Vector3(-0.7, 0, 0.1), "upperarm.L": Vector3(-0.6, 0, 0.1), "forearm.R": Vector3(-0.4, 0, 0), "forearm.L": Vector3(-0.4, 0, 0), "head": Vector3(0.2, 0, 0)})],
		[0.4, _with(bend, {"spine": Vector3(0.7, 0, 0), "chest": Vector3(0.45, 0, 0), "upperarm.R": Vector3(-1.1, 0, 0.12), "upperarm.L": Vector3(-1.0, 0, 0.12), "forearm.R": Vector3(-0.15, 0, 0), "forearm.L": Vector3(-0.2, 0, 0), "head": Vector3(0.25, 0, 0), "hipsY": -0.2})],
		[0.8, _with(bend, {"spine": Vector3(0.55, 0, 0), "chest": Vector3(0.35, 0, 0), "upperarm.R": Vector3(-0.7, 0, 0.1), "upperarm.L": Vector3(-0.6, 0, 0.1), "forearm.R": Vector3(-0.4, 0, 0), "forearm.L": Vector3(-0.4, 0, 0), "head": Vector3(0.2, 0, 0)})],
	], 0.8)
	var pushp := _with(stance, {"upperarm.R": Vector3(-0.8, 0, 0.12), "upperarm.L": Vector3(-0.8, 0, 0.12), "forearm.R": Vector3(-0.5, 0, 0), "forearm.L": Vector3(-0.5, 0, 0), "spine": Vector3(0.18, 0, 0), "chest": Vector3(0.1, 0, 0), "hipsY": -0.04})
	A.push = _clip([[0.0, pushp], [0.06, _with(pushp, {"hipsY": -0.055, "upperarm.R": Vector3(-0.76, 0, 0.13), "upperarm.L": Vector3(-0.76, 0, 0.13)})], [0.12, pushp]], 0.12)
	A.rake = _clip([
		[0.0, _with(stance, {"upperarm.R": Vector3(-1.2, 0, 0.1), "forearm.R": Vector3(-0.2, 0, 0), "upperarm.L": Vector3(-1.0, 0, 0.1), "forearm.L": Vector3(-0.3, 0, 0), "spine": Vector3(0.35, 0, 0), "chest": Vector3(0.12, 0, 0), "hipsY": -0.06, "hipsZ": 0.06})],
		[0.5, _with(stance, {"upperarm.R": Vector3(-0.45, 0, 0.1), "forearm.R": Vector3(-0.7, 0, 0), "upperarm.L": Vector3(-0.3, 0, 0.1), "forearm.L": Vector3(-0.8, 0, 0), "spine": Vector3(0.2, 0, 0), "chest": Vector3(0.06, 0, 0), "hipsY": -0.04, "hipsZ": -0.06})],
		[1.0, _with(stance, {"upperarm.R": Vector3(-1.2, 0, 0.1), "forearm.R": Vector3(-0.2, 0, 0), "upperarm.L": Vector3(-1.0, 0, 0.1), "forearm.L": Vector3(-0.3, 0, 0), "spine": Vector3(0.35, 0, 0), "chest": Vector3(0.12, 0, 0), "hipsY": -0.06, "hipsZ": 0.06})],
	], 1.0)
	var kneel := {"thigh.L": Vector3(-1.45, 0, 0.12), "shin.L": Vector3(1.5, 0, 0), "foot.L": Vector3(-0.05, 0, 0), "thigh.R": Vector3(0.2, 0, -0.08), "shin.R": Vector3(1.85, 0, 0), "foot.R": Vector3(0.6, 0, 0), "hipsY": -0.46, "hipsZ": -0.05}
	A.twist = _clip([
		[0.0, _with(kneel, {"upperarm.R": Vector3(-1.15, 0, -0.05), "forearm.R": Vector3(-0.45, -0.4, 0), "hand.R": Vector3(0, 0, -0.3), "upperarm.L": Vector3(-0.9, 0, -0.05), "forearm.L": Vector3(-0.55, 0, 0), "spine": Vector3(0.3, 0, 0), "chest": Vector3(0.15, 0, 0), "head": Vector3(0.25, 0, 0)})],
		[0.35, _with(kneel, {"upperarm.R": Vector3(-1.05, 0, 0.1), "forearm.R": Vector3(-0.55, 0.4, 0), "hand.R": Vector3(0, 0, 0.4), "upperarm.L": Vector3(-0.92, 0, -0.05), "forearm.L": Vector3(-0.55, 0, 0), "spine": Vector3(0.32, 0.05, 0), "chest": Vector3(0.16, 0.08, 0), "head": Vector3(0.25, 0, 0)})],
		[0.7, _with(kneel, {"upperarm.R": Vector3(-1.15, 0, -0.05), "forearm.R": Vector3(-0.45, -0.4, 0), "hand.R": Vector3(0, 0, -0.3), "upperarm.L": Vector3(-0.9, 0, -0.05), "forearm.L": Vector3(-0.55, 0, 0), "spine": Vector3(0.3, 0, 0), "chest": Vector3(0.15, 0, 0), "head": Vector3(0.25, 0, 0)})],
	], 0.7)
	var crouch := {"thigh.L": Vector3(-1.0, 0, 0.12), "shin.L": Vector3(1.45, 0, 0), "foot.L": Vector3(-0.4, 0, 0), "thigh.R": Vector3(-0.9, 0, -0.12), "shin.R": Vector3(1.45, 0, 0), "foot.R": Vector3(-0.5, 0, 0), "hipsY": -0.28, "hipsZ": -0.12}
	A.hands = _clip([
		[0.0, _with(crouch, {"upperarm.R": Vector3(-0.95, 0, 0.05), "upperarm.L": Vector3(-1.0, 0, 0.05), "forearm.R": Vector3(-0.7, 0, 0), "forearm.L": Vector3(-0.65, 0, 0), "spine": Vector3(0.4, 0, 0), "chest": Vector3(0.2, 0, 0), "head": Vector3(0.25, 0, 0)})],
		[0.45, _with(crouch, {"upperarm.R": Vector3(-1.15, 0, 0.0), "upperarm.L": Vector3(-0.85, 0, 0.1), "forearm.R": Vector3(-0.55, 0, 0), "forearm.L": Vector3(-0.8, 0, 0), "spine": Vector3(0.44, 0.05, 0), "chest": Vector3(0.22, 0.05, 0), "head": Vector3(0.3, 0, 0)})],
		[0.9, _with(crouch, {"upperarm.R": Vector3(-0.95, 0, 0.05), "upperarm.L": Vector3(-1.0, 0, 0.05), "forearm.R": Vector3(-0.7, 0, 0), "forearm.L": Vector3(-0.65, 0, 0), "spine": Vector3(0.4, 0, 0), "chest": Vector3(0.2, 0, 0), "head": Vector3(0.25, 0, 0)})],
	], 0.9)
	var weldp := _with(kneel, {"upperarm.R": Vector3(-1.1, 0, 0.0), "forearm.R": Vector3(-0.65, 0, 0), "upperarm.L": Vector3(-0.55, 0, 0.1), "forearm.L": Vector3(-1.2, 0, 0), "spine": Vector3(0.32, 0, 0), "chest": Vector3(0.18, 0, 0), "head": Vector3(0.35, 0, 0)})
	A.weld = _clip([[0.0, weldp], [0.08, _with(weldp, {"upperarm.R": Vector3(-1.07, 0.03, 0.02), "head": Vector3(0.37, 0.02, 0)})], [0.16, weldp]], 0.16)
	A.climb = _clip([
		[0.0, {"upperarm.R": Vector3(-2.9, 0, 0.15), "forearm.R": Vector3(-0.6, 0, 0), "upperarm.L": Vector3(-2.2, 0, 0.15), "forearm.L": Vector3(-1.1, 0, 0), "thigh.L": Vector3(-1.0, 0, 0), "shin.L": Vector3(1.3, 0, 0), "thigh.R": Vector3(-0.2, 0, 0), "shin.R": Vector3(0.5, 0, 0), "spine": Vector3(-0.05, 0, 0), "head": Vector3(-0.25, 0, 0)}],
		[0.35, {"upperarm.L": Vector3(-2.9, 0, 0.15), "forearm.L": Vector3(-0.6, 0, 0), "upperarm.R": Vector3(-2.2, 0, 0.15), "forearm.R": Vector3(-1.1, 0, 0), "thigh.R": Vector3(-1.0, 0, 0), "shin.R": Vector3(1.3, 0, 0), "thigh.L": Vector3(-0.2, 0, 0), "shin.L": Vector3(0.5, 0, 0), "spine": Vector3(-0.05, 0, 0), "head": Vector3(-0.25, 0, 0)}],
		[0.7, {"upperarm.R": Vector3(-2.9, 0, 0.15), "forearm.R": Vector3(-0.6, 0, 0), "upperarm.L": Vector3(-2.2, 0, 0.15), "forearm.L": Vector3(-1.1, 0, 0), "thigh.L": Vector3(-1.0, 0, 0), "shin.L": Vector3(1.3, 0, 0), "thigh.R": Vector3(-0.2, 0, 0), "shin.R": Vector3(0.5, 0, 0), "spine": Vector3(-0.05, 0, 0), "head": Vector3(-0.25, 0, 0)}],
	], 0.7)
	A.talk = _clip([
		[0.0, {"upperarm.R": Vector3(-0.6, 0.3, 0.3), "forearm.R": Vector3(-1.2, 0, 0), "head": Vector3(0.0, 0.1, 0)}],
		[0.5, {"upperarm.R": Vector3(-0.9, 0.2, 0.45), "forearm.R": Vector3(-1.0, 0, 0), "hand.R": Vector3(0.3, 0, 0), "head": Vector3(-0.05, -0.05, 0.05), "chest": Vector3(-0.03, 0.05, 0)}],
		[1.0, {"upperarm.R": Vector3(-0.6, 0.3, 0.3), "forearm.R": Vector3(-1.2, 0, 0), "head": Vector3(0.0, 0.1, 0)}],
	], 1.0)
	# office life: seated typing at a desk, seated idle (leaning back, looking around), phone call, wave
	var seat := {"thigh.L": Vector3(-1.45, 0, 0.06), "shin.L": Vector3(1.42, 0, 0), "foot.L": Vector3(0.02, 0, 0), "thigh.R": Vector3(-1.45, 0, -0.06), "shin.R": Vector3(1.42, 0, 0), "foot.R": Vector3(0.02, 0, 0), "hipsY": -0.44, "hipsZ": 0.0}
	var typing := {"upperarm.L": Vector3(-0.42, 0, 0.12), "forearm.L": Vector3(-1.12, 0.1, 0), "hand.L": Vector3(0.25, 0, 0), "upperarm.R": Vector3(-0.42, 0, 0.12), "forearm.R": Vector3(-1.12, 0.1, 0), "hand.R": Vector3(0.25, 0, 0), "spine": Vector3(0.06, 0, 0), "chest": Vector3(0.05, 0, 0), "head": Vector3(0.12, 0, 0)}
	A.sit_type = _clip([
		[0.0, _with(seat, typing)],
		[0.35, _with(seat, _with(typing, {"forearm.L": Vector3(-1.18, 0.12, 0), "hand.L": Vector3(0.32, 0, 0.05), "head": Vector3(0.14, 0.04, 0)}))],
		[0.7, _with(seat, _with(typing, {"forearm.R": Vector3(-1.18, 0.08, 0), "hand.R": Vector3(0.32, 0, -0.05)}))],
		[1.3, _with(seat, _with(typing, {"forearm.L": Vector3(-1.15, 0.12, 0), "head": Vector3(0.08, -0.05, 0)}))],
		[2.2, _with(seat, _with(typing, {"upperarm.R": Vector3(-0.3, 0, 0.2), "forearm.R": Vector3(-1.0, 0.3, 0), "head": Vector3(0.1, -0.1, 0)}))],
		[3.0, _with(seat, typing)],
	], 3.0)
	A.sit_idle = _clip([
		[0.0, _with(seat, {"upperarm.L": Vector3(-0.25, 0, 0.18), "forearm.L": Vector3(-0.9, 0, 0), "upperarm.R": Vector3(-0.25, 0, 0.18), "forearm.R": Vector3(-0.9, 0, 0), "spine": Vector3(-0.08, 0, 0), "head": Vector3(0.0, 0.2, 0)})],
		[2.5, _with(seat, {"upperarm.L": Vector3(-0.25, 0, 0.18), "forearm.L": Vector3(-0.95, 0, 0), "upperarm.R": Vector3(-0.2, 0, 0.18), "forearm.R": Vector3(-0.85, 0, 0), "spine": Vector3(-0.06, 0, 0), "head": Vector3(0.05, -0.25, 0)})],
		[5.0, _with(seat, {"upperarm.L": Vector3(-0.25, 0, 0.18), "forearm.L": Vector3(-0.9, 0, 0), "upperarm.R": Vector3(-0.25, 0, 0.18), "forearm.R": Vector3(-0.9, 0, 0), "spine": Vector3(-0.08, 0, 0), "head": Vector3(0.0, 0.2, 0)})],
	], 5.0)
	A.phone = _clip([
		[0.0, {"upperarm.R": Vector3(-0.35, 0.3, 0.55), "forearm.R": Vector3(-2.35, 0, 0), "hand.R": Vector3(0, 0, 0.3), "head": Vector3(0.05, 0, -0.12), "upperarm.L": Vector3(0.05, 0, 0.12), "forearm.L": Vector3(-0.4, 0, 0)}],
		[1.6, {"upperarm.R": Vector3(-0.35, 0.3, 0.55), "forearm.R": Vector3(-2.35, 0, 0), "hand.R": Vector3(0, 0, 0.3), "head": Vector3(0.0, 0.15, -0.1), "upperarm.L": Vector3(-0.4, 0, 0.2), "forearm.L": Vector3(-0.9, 0.4, 0), "hips": Vector3(0, 0.05, 0)}],
		[3.2, {"upperarm.R": Vector3(-0.35, 0.3, 0.55), "forearm.R": Vector3(-2.35, 0, 0), "hand.R": Vector3(0, 0, 0.3), "head": Vector3(0.05, 0, -0.12), "upperarm.L": Vector3(0.05, 0, 0.12), "forearm.L": Vector3(-0.4, 0, 0)}],
	], 3.2)
	A.wave = _clip([
		[0.0, {"upperarm.R": Vector3(-0.2, 0, 1.25), "forearm.R": Vector3(-1.4, 0, 0.3), "head": Vector3(0, 0.1, 0)}],
		[0.3, {"upperarm.R": Vector3(-0.2, 0, 1.3), "forearm.R": Vector3(-1.1, 0, -0.3), "head": Vector3(0, 0.1, 0)}],
		[0.6, {"upperarm.R": Vector3(-0.2, 0, 1.25), "forearm.R": Vector3(-1.4, 0, 0.3), "head": Vector3(0, 0.1, 0)}],
	], 0.6)
	A.drive = _clip([[0.0, {"thigh.L": Vector3(-1.5, 0, 0.1), "shin.L": Vector3(1.5, 0, 0), "thigh.R": Vector3(-1.5, 0, -0.1), "shin.R": Vector3(1.5, 0, 0), "upperarm.L": Vector3(-0.9, 0, 0.1), "upperarm.R": Vector3(-0.9, 0, 0.1), "forearm.L": Vector3(-0.6, 0, 0), "forearm.R": Vector3(-0.6, 0, 0), "hipsY": -0.45}], [1.0, {"thigh.L": Vector3(-1.5, 0, 0.1), "shin.L": Vector3(1.5, 0, 0), "thigh.R": Vector3(-1.5, 0, -0.1), "shin.R": Vector3(1.5, 0, 0), "upperarm.L": Vector3(-0.9, 0, 0.1), "upperarm.R": Vector3(-0.9, 0, 0.1), "forearm.L": Vector3(-0.6, 0, 0), "forearm.R": Vector3(-0.6, 0, 0), "hipsY": -0.45}]], 1.0)
	# one-shots
	A.enter_vehicle = _clip([
		[0.0, {}],
		[0.25, {"upperarm.R": Vector3(-1.5, 0.2, 0.2), "forearm.R": Vector3(-0.3, 0, 0), "chest": Vector3(0.1, 0.2, 0), "head": Vector3(0, 0.2, 0)}],
		[0.55, {"thigh.L": Vector3(-1.2, 0, 0.1), "shin.L": Vector3(1.2, 0, 0), "upperarm.R": Vector3(-1.9, 0.2, 0.25), "forearm.R": Vector3(-0.6, 0, 0), "upperarm.L": Vector3(-0.6, 0, 0.3), "chest": Vector3(0.25, 0.3, 0), "hipsY": 0.12}],
		[0.85, {"thigh.L": Vector3(-1.4, 0, 0.1), "shin.L": Vector3(1.4, 0, 0), "thigh.R": Vector3(-0.9, 0, 0), "shin.R": Vector3(1.2, 0, 0), "upperarm.R": Vector3(-1.2, 0, 0.2), "chest": Vector3(0.2, 0.2, 0), "hipsY": 0.25}],
	], 0.85, false)
	A.exit_vehicle = _clip([
		[0.0, {"thigh.L": Vector3(-1.2, 0, 0.1), "shin.L": Vector3(1.2, 0, 0), "thigh.R": Vector3(-0.8, 0, 0), "shin.R": Vector3(1.0, 0, 0), "upperarm.R": Vector3(-1.4, 0, 0.3), "chest": Vector3(0.25, -0.2, 0), "hipsY": 0.15}],
		[0.35, {"thigh.L": Vector3(-0.3, 0, 0.1), "shin.L": Vector3(0.6, 0, 0), "thigh.R": Vector3(-0.6, 0, 0), "shin.R": Vector3(0.9, 0, 0), "upperarm.R": Vector3(-0.8, 0, 0.3), "chest": Vector3(0.15, 0, 0), "hipsY": -0.08}],
		[0.65, {}],
	], 0.65, false)
	A.interact = _clip([
		[0.0, {}],
		[0.25, {"upperarm.R": Vector3(-1.25, 0, 0.0), "forearm.R": Vector3(-0.35, 0, 0), "chest": Vector3(0.12, 0.1, 0), "spine": Vector3(0.08, 0, 0), "head": Vector3(0.12, 0, 0)}],
		[0.45, {"upperarm.R": Vector3(-1.3, 0, 0.0), "forearm.R": Vector3(-0.2, 0, 0), "hand.R": Vector3(-0.3, 0, 0), "chest": Vector3(0.14, 0.1, 0), "spine": Vector3(0.1, 0, 0), "head": Vector3(0.12, 0, 0)}],
		[0.75, {}],
	], 0.75, false)
	A.hurt = _clip([
		[0.0, {}],
		[0.1, {"spine": Vector3(-0.25, 0.1, 0.1), "chest": Vector3(-0.3, 0.15, 0), "head": Vector3(-0.35, 0, 0.15), "upperarm.L": Vector3(-0.5, 0, 0.6), "upperarm.R": Vector3(-0.6, 0, 0.5), "forearm.L": Vector3(-1.0, 0, 0), "forearm.R": Vector3(-1.1, 0, 0), "hipsZ": -0.08, "thigh.R": Vector3(0.2, 0, 0)}],
		[0.45, {}],
	], 0.45, false)
	A.land = _clip([
		[0.0, {"thigh.L": Vector3(-0.9, 0, 0.1), "shin.L": Vector3(1.4, 0, 0), "thigh.R": Vector3(-0.8, 0, -0.1), "shin.R": Vector3(1.4, 0, 0), "foot.L": Vector3(-0.4, 0, 0), "foot.R": Vector3(-0.4, 0, 0), "spine": Vector3(0.3, 0, 0), "hipsY": -0.25, "upperarm.L": Vector3(-0.3, 0, 0.5), "upperarm.R": Vector3(-0.3, 0, 0.5)}],
		[0.35, {}],
	], 0.35, false)
	for k in A:
		lib.add_animation(k, A[k])
	player.add_animation_library("", lib)

func _with(base: Dictionary, over: Dictionary) -> Dictionary:
	var o := base.duplicate()
	for k in over:
		o[k] = over[k]
	return o

# ------------------------------------------------------------------ blend tree
func _anim_node(name: String) -> AnimationNodeAnimation:
	var n := AnimationNodeAnimation.new()
	n.animation = name
	return n

func _build_tree() -> void:
	var bt := AnimationNodeBlendTree.new()
	var loco := AnimationNodeBlendSpace1D.new()
	loco.add_blend_point(_anim_node("idle"), 0.0, -1, &"idle")
	for g in GAIT:
		loco.add_blend_point(_anim_node(g[0]), g[1], -1, StringName(g[0]))
	loco.min_space = 0.0
	loco.max_space = 7.0
	loco.sync = true      # gait cycles share one length and stay phase-locked while blending
	bt.add_node("loco", loco, Vector2(0, 0))
	bt.add_node("loco_ts", AnimationNodeTimeScale.new(), Vector2(120, 0))
	bt.connect_node("loco_ts", 0, "loco")
	bt.add_node("turn_anim", _anim_node("turn"), Vector2(0, 200))
	var turn := AnimationNodeBlend2.new()
	bt.add_node("turn", turn, Vector2(250, 0))
	bt.add_node("jump_anim", _anim_node("jump"), Vector2(250, 200))
	var air := AnimationNodeBlend2.new()
	bt.add_node("air", air, Vector2(500, 0))
	var sel := AnimationNodeTransition.new()
	sel.xfade_time = 0.22
	sel.input_count = ACTIONS.size()
	for i in ACTIONS.size():
		sel.set_input_name(i, ACTIONS[i])
		bt.add_node("a_" + ACTIONS[i], _anim_node(ACTIONS[i]), Vector2(500, 200 + i * 60))
	bt.add_node("action_sel", sel, Vector2(750, 200))
	var act := AnimationNodeBlend2.new()
	bt.add_node("action", act, Vector2(1000, 0))
	var osel := AnimationNodeTransition.new()
	osel.input_count = ONESHOTS.size()
	for i in ONESHOTS.size():
		osel.set_input_name(i, ONESHOTS[i])
		bt.add_node("o_" + ONESHOTS[i], _anim_node(ONESHOTS[i]), Vector2(1000, 300 + i * 60))
	bt.add_node("oneshot_sel", osel, Vector2(1250, 300))
	var one := AnimationNodeOneShot.new()
	one.fadein_time = 0.12
	one.fadeout_time = 0.18
	bt.add_node("oneshot", one, Vector2(1250, 0))
	bt.connect_node("turn", 0, "loco_ts")
	bt.connect_node("turn", 1, "turn_anim")
	bt.connect_node("air", 0, "turn")
	bt.connect_node("air", 1, "jump_anim")
	for i in ACTIONS.size():
		bt.connect_node("action_sel", i, "a_" + ACTIONS[i])
	bt.connect_node("action", 0, "air")
	bt.connect_node("action", 1, "action_sel")
	for i in ONESHOTS.size():
		bt.connect_node("oneshot_sel", i, "o_" + ONESHOTS[i])
	bt.connect_node("oneshot", 0, "action")
	bt.connect_node("oneshot", 1, "oneshot_sel")
	bt.connect_node("output", 0, "oneshot")
	tree = AnimationTree.new()
	tree.name = "AnimationTree"
	add_child(tree)
	tree.tree_root = bt
	tree.anim_player = tree.get_path_to(player)
	tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	tree.active = true
	tree.set("parameters/action_sel/transition_request", "dig")

# ------------------------------------------------------------------ runtime control
var _night := -1.0
static var anim_lod := true   # tests that measure motion turn this off
var _anim_acc := 0.0
var _anim_skip := 0
var _lod_every := 1   # foot locking needs every-frame animation; off beyond 20 m (slip isn't visible there)
func _process(dt: float) -> void:
	if tree:
		# animation LOD: distant characters update every 2nd / 4th frame (time is accumulated)
		_anim_acc += dt * anim_speed
		var every := 1
		var cam := get_viewport().get_camera_3d()
		if cam and anim_lod:
			var d := cam.global_position.distance_squared_to(global_position)
			every = 1 if d < 400.0 else (2 if d < 2025.0 else 4)
		_lod_every = every
		_anim_skip += 1
		if _anim_skip >= every:
			tree.advance(_anim_acc)
			_anim_acc = 0.0
			_anim_skip = 0
	# reflective tape on vests lights up at night
	if Game.sky and body_mat and absf(Game.sky.night - _night) > 0.02:
		_night = Game.sky.night
		body_mat.set_shader_parameter("night", _night)

## speed in m/s, turn 0..1 (turning on the spot), airborne 0..1
## Gait clips: [name, blend speed (m/s), stride (m of planted-foot sweep per cycle at rate 1)].
## Stride values are measured by the autotest (test_gait, stationary rig); the playback rate is
## ground speed / stride, so a planted foot moves backwards exactly as fast as the body moves forwards.
const GAIT := [["stroll", 1.3, 1.55], ["walk", 3.3, 2.151], ["run", 6.4, 2.943]]

static func gait_rate(v: float) -> float:
	if v <= GAIT[0][1]:
		# below stroll speed the stroll blends with idle, which shortens the stride in proportion
		return lerpf(1.0, GAIT[0][1] / GAIT[0][2], clampf(v / 0.25, 0.0, 1.0))
	for i in range(1, GAIT.size()):
		if v <= GAIT[i][1] or i == GAIT.size() - 1:
			var t := clampf((v - GAIT[i - 1][1]) / (GAIT[i][1] - GAIT[i - 1][1]), 0.0, 1.0)
			return v / lerpf(GAIT[i - 1][2], GAIT[i][2], t)
	return 1.0

func set_locomotion(speed: float, turn: float, airborne: float, dt: float) -> void:
	_turn = U.damp(_turn, turn, 8, dt)
	_air = U.damp(_air, airborne, 10, dt)
	tree.set("parameters/loco/blend_position", speed)
	loco_speed = speed
	if foot_lock:
		foot_lock.enabled_w = 1.0 if not foot_lock_disabled and _lod_every == 1 and _air < 0.1 and action_w < 0.05 and not oneshot_active() else 0.0
	tree.set("parameters/loco_ts/scale", loco_scale_override if loco_scale_override > 0 else gait_rate(speed))
	tree.set("parameters/turn/blend_amount", _turn * (1.0 - clampf(speed / 1.5, 0, 1)))
	tree.set("parameters/air/blend_amount", _air)

## name = one of ACTIONS, or "" for none. Blends in/out smoothly.
func set_action(name: String, dt: float) -> void:
	if name != "" and name != action:
		tree.set("parameters/action_sel/transition_request", name)
		action = name
	var target := 1.0 if name != "" else 0.0
	action_w = U.damp(action_w, target, 9.0 if name != "" else 7.0, dt)
	if name == "" and action_w < 0.01:
		action = ""
	tree.set("parameters/action/blend_amount", action_w)

func play_oneshot(name: String) -> void:
	tree.set("parameters/oneshot_sel/transition_request", name)
	tree.set("parameters/oneshot/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)

func oneshot_active() -> bool:
	return bool(tree.get("parameters/oneshot/active"))


## Procedural layer applied after the AnimationTree: flashlight aiming (arm + head follow the camera
## pitch), head look-at, and a crouch offset. Keeps aiming smooth instead of snapping a block.
class AimModifier:
	extends SkeletonModifier3D
	var rig: HumanRig
	var aim := 0.0          # 0..1 weight of the flashlight aim pose
	var pitch := 0.0        # camera pitch (positive looks down)
	var look_yaw := 0.0     # head yaw relative to body
	var _a := 0.0
	var _y := 0.0

	func _process_modification() -> void:
		var sk := get_skeleton()
		if sk == null or rig == null:
			return
		var dt := get_process_delta_time()
		_a = U.damp(_a, aim, 10, dt)
		_y = U.damp(_y, look_yaw, 6, dt)
		if _a > 0.001:
			var ua: int = rig.bone_idx["upperarm.R"]
			var fa: int = rig.bone_idx["forearm.R"]
			var target := Quaternion(Vector3.RIGHT, -1.45 + pitch * 0.9) * Quaternion(Vector3.BACK, -0.05)
			sk.set_bone_pose_rotation(ua, sk.get_bone_pose_rotation(ua).slerp(target, _a))
			sk.set_bone_pose_rotation(fa, sk.get_bone_pose_rotation(fa).slerp(Quaternion(Vector3.RIGHT, -0.05), _a))
		var hb: int = rig.bone_idx["head"]
		var hq := sk.get_bone_pose_rotation(hb)
		var extra := Quaternion(Vector3.UP, clampf(_y, -0.9, 0.9)) * Quaternion(Vector3.RIGHT, clampf(pitch * 0.45 * (1.0 if _a > 0.2 else 0.5), -0.4, 0.5))
		sk.set_bone_pose_rotation(hb, hq * extra)


## Foot locking. Walking: a foot in stance (moving backwards relative to the body, near the ground)
## is pinned horizontally where it landed. Standing / turning / starting / stopping: each foot stays
## planted (position and heading) until the body has turned or moved too far from it, then takes a
## short arcing step to where the animation wants it, one foot at a time. Legs are re-solved with
## analytic two-bone IK (animated knee direction kept); blends out for actions, jumps and teleports.
class FootLock:
	extends SkeletonModifier3D
	const STEP_TIME := 0.26
	const STEP_LIFT := 0.07
	const STEP_DIST := 0.13
	const STEP_YAW := 0.45
	var rig: HumanRig
	var enabled_w := 0.0
	var _en := 0.0
	var _st := [{}, {}]
	var _prev_root := Vector3.ZERO
	var _stepping := -1

	static func _yaw_of(b: Basis) -> float:
		return atan2(b.z.x, b.z.z)

	func _process_modification() -> void:
		var sk := get_skeleton()
		if sk == null or rig == null:
			return
		var dt := maxf(get_process_delta_time(), 0.001)
		var root := sk.global_position
		var jumped := root.distance_to(_prev_root) > 1.0
		_prev_root = root
		_en = U.damp(_en, enabled_w, 12, dt)
		var idle: bool = rig.loco_speed <= 0.3
		var gx := sk.global_transform
		var inv := gx.affine_inverse()
		var sides := [["thigh.L", "shin.L", "foot.L"], ["thigh.R", "shin.R", "foot.R"]]
		for f in 2:
			var it: int = rig.bone_idx[sides[f][0]]
			var is_: int = rig.bone_idx[sides[f][1]]
			var iff: int = rig.bone_idx[sides[f][2]]
			var Tg := sk.get_bone_global_pose(it)
			var Sg := sk.get_bone_global_pose(is_)
			var Fg := sk.get_bone_global_pose(iff)
			var T := Tg.origin
			var K := Sg.origin
			var A := Fg.origin
			var aw := gx * A
			var abw := (gx.basis * Fg.basis).orthonormalized()
			var st: Dictionary = _st[f]
			var prev_a: Vector3 = st.get("pa", A)
			st.pa = A
			var locked: bool = st.get("locked", false)
			var step_t: float = st.get("step_t", -1.0)
			if jumped or _en < 0.05:
				locked = false
				st.w = 0.0
				step_t = -1.0
				if _stepping == f:
					_stepping = -1
			elif not idle:
				if step_t >= 0.0:
					step_t = -1.0
					_stepping = -1
				var stance := (A.z - prev_a.z) / dt < -0.1 and A.y < 0.16 and _en > 0.5
				if stance and not locked:
					locked = true
					st.lock = aw
					st.lb = abw
					# the lock target equals the foot's own position at touchdown, so full weight
					# at once is seamless; easing in would let short running stances slide
					st.w = 1.0
				elif locked and (not stance or Vector2(aw.x - st.lock.x, aw.z - st.lock.z).length() > 0.45):
					locked = false
			else:
				if not locked:
					if A.y < 0.12:
						locked = true
						st.lock = aw
						st.lb = abw
				elif step_t >= 0.0:
					step_t += dt / STEP_TIME
					if step_t >= 1.0:
						step_t = -1.0
						st.lock = aw
						st.lb = abw
						_stepping = -1
				else:
					var err := Vector2(aw.x - st.lock.x, aw.z - st.lock.z).length()
					var yerr := absf(wrapf(_yaw_of(abw) - _yaw_of(st.lb), -PI, PI))
					if err > 0.6:
						# moved far without stepping (vehicle, scripted placement): re-plant, don't fly
						st.lock = aw
						st.lb = abw
						err = 0.0
						yerr = 0.0
					if (err > STEP_DIST or yerr > STEP_YAW) and _stepping == -1:
						# the foot further from where it should be steps first
						var other: Dictionary = _st[1 - f]
						var other_err := 0.0
						if other.get("locked", false) and other.has("err"):
							other_err = other.err
						if err + yerr * 0.3 >= other_err:
							step_t = 0.0
							_stepping = f
							st.from = st.lock
							st.fromb = st.lb
					st.err = err + yerr * 0.3
			st.locked = locked
			st.step_t = step_t
			st.w = U.damp(float(st.get("w", 0.0)), 1.0 if locked else 0.0, 30 if locked else 18, dt)
			if st.w < 0.002 or not st.has("lock"):
				continue
			var tgt: Vector3
			var tb: Basis
			if idle and step_t >= 0.0:
				var e := step_t * step_t * (3.0 - 2.0 * step_t)
				var fr: Vector3 = st.from
				tgt = Vector3(lerpf(fr.x, aw.x, e), aw.y + STEP_LIFT * sin(PI * step_t), lerpf(fr.z, aw.z, e))
				tb = Basis(Quaternion(st.fromb).slerp(Quaternion(abw), e))
			else:
				var lk: Vector3 = st.lock
				tgt = Vector3(lk.x, aw.y, lk.z)
				tb = st.lb if idle else abw
			var wk := float(st.w) * _en
			var P: Vector3 = inv * aw.lerp(tgt, wk)
			var fb := Basis(Quaternion(abw).slerp(Quaternion(tb.orthonormalized()), wk))
			var l1 := T.distance_to(K)
			var l2 := K.distance_to(A)
			var d := P - T
			var dist := clampf(d.length(), 0.05, (l1 + l2) * 0.999)
			var dir := d.normalized()
			var bend := (K - T) - (A - T).normalized() * (K - T).dot((A - T).normalized())
			if bend.length() < 0.001:
				bend = Vector3(0, 0, 1)
			bend = (bend - dir * bend.dot(dir)).normalized()
			var ca := clampf((l1 * l1 + dist * dist - l2 * l2) / (2.0 * l1 * dist), -1.0, 1.0)
			var a := acos(ca)
			var k_new := T + dir * ca * l1 + bend * sin(a) * l1
			var p_new := T + dir * dist
			var q1 := Quaternion((K - T).normalized(), (k_new - T).normalized())
			sk.set_bone_global_pose(it, Transform3D(Basis(q1) * Tg.basis, T))
			var shin_dir: Vector3 = (q1 * (A - K)).normalized()
			var q2 := Quaternion(shin_dir, (p_new - k_new).normalized())
			sk.set_bone_global_pose(is_, Transform3D(Basis(q2) * Basis(q1) * Sg.basis, k_new))
			sk.set_bone_global_pose(iff, Transform3D(inv.basis * fb, p_new))
