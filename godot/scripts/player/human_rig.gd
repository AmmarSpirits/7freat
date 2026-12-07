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
	"sit_type", "sit_idle", "phone", "wave", "cry", "plead", "flail", "catch", "ride", "cling", "standoff",
	"drive_phone", "drive_shock", "leap", "land3", "lift_high", "lift_low", "hero", "dead_stiff", "sit_happy", "sit_scared", "sit_cheer"]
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
var rifle: RifleIK = null     # two-hand rifle handling (created on demand by Weapon)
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
	pose_mod = PoseOverride.new()
	pose_mod.rig = self
	skel.add_child(pose_mod)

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
	# weapon socket bones: the rifle (and its magazine / charging handle) is skinned to these
	for wb in [["weapon", "hand.R"], ["weapon_mag", "weapon"], ["weapon_handle", "weapon"]]:
		var wi := skel.get_bone_count()
		skel.add_bone(wb[0])
		bone_idx[wb[0]] = wi
		skel.set_bone_parent(wi, bone_idx[wb[1]])
		var rest := Transform3D.IDENTITY
		if wb[0] == "weapon_mag":
			rest.origin = AK47Model.MAG_AT
		elif wb[0] == "weapon_handle":
			rest.origin = AK47Model.HANDLE_AT
		skel.set_bone_rest(wi, rest)
		skel.set_bone_pose(wi, rest)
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

## a printed football shirt (kit atlas from tools/gen_story_art.py) on the mesh's mat-10/11 faces
## colours: sleeve, stripe, collar, collar_line, cuff, cuff_line (the trims drawn per pixel)
func set_kit_texture(tex: Texture2D, colours := {}) -> void:
	body_mat.set_shader_parameter("kit_tex", tex)
	body_mat.set_shader_parameter("has_kit", 1.0 if tex != null else 0.0)
	for k in colours:
		body_mat.set_shader_parameter("kit_" + k, Color(colours[k]))

func set_gloves(on: bool) -> void:
	body_mat.set_shader_parameter("gloves", 1.0 if on else 0.0)

func set_night(n: float) -> void:
	body_mat.set_shader_parameter("night", n)

func hold(tool_id: String) -> void:
	if held:
		held.queue_free()
		held = null
	set_gloves(tool_id == "gloves")
	if tool_id == "" or tool_id == "gloves" or tool_id == "ak47":
		return   # the rifle is carried by RifleIK (hands IK / sling), not parented to the hand
	held = ToolModels.model(tool_id)
	held.position = Vector3(0, -0.08, 0.02)
	hand_r.add_child(held)

# ------------------------------------------------------------------ animation authoring
## Pose = {bone: Vector3(pitch, yaw, roll)} in radians. Arms: pitch < 0 raises forward, roll > 0 spreads
## outward (mirrored automatically for the right side). Legs: pitch < 0 lifts the thigh forward,
## shin pitch > 0 bends the knee. "hipsY"/"hipsZ" move the pelvis (crouch, bob).
## Story Mode clips: the mother sobbing and pleading, the toddler flailing (held up by the monster),
## riding on the engineer's shoulders and clinging, the engineer's catch and his standoff stance.
func _story_clips(A: Dictionary) -> void:
	var sob := {"upperarm.L": Vector3(-0.72, 0.15, -0.12), "forearm.L": Vector3(-2.25, 0, 0), "hand.L": Vector3(0.3, 0, 0),
		"upperarm.R": Vector3(-0.72, 0.15, -0.12), "forearm.R": Vector3(-2.25, 0, 0), "hand.R": Vector3(0.3, 0, 0),
		"spine": Vector3(0.18, 0, 0), "chest": Vector3(0.14, 0, 0), "head": Vector3(0.42, 0, 0), "hipsY": -0.02}
	A.cry = _clip([
		[0.0, sob],
		[0.22, _with(sob, {"chest": Vector3(0.22, 0, 0), "head": Vector3(0.5, 0.05, 0), "hipsY": -0.035})],
		[0.42, _with(sob, {"chest": Vector3(0.1, 0, 0), "head": Vector3(0.38, -0.04, 0)})],
		[0.64, _with(sob, {"chest": Vector3(0.24, 0, 0), "head": Vector3(0.52, 0, 0), "hipsY": -0.035})],
		[1.1, _with(sob, {"chest": Vector3(0.05, 0, 0), "head": Vector3(0.3, 0.08, 0), "spine": Vector3(0.12, 0, 0)})],
		[1.6, sob],
	], 1.6)
	var reach := {"upperarm.L": Vector3(-1.85, 0, 0.28), "forearm.L": Vector3(-0.25, 0, 0), "upperarm.R": Vector3(-1.75, 0, 0.3), "forearm.R": Vector3(-0.35, 0, 0),
		"spine": Vector3(-0.06, 0, 0), "chest": Vector3(-0.1, 0, 0), "head": Vector3(-0.3, 0, 0), "thigh.L": Vector3(-0.25, 0, 0), "shin.L": Vector3(0.2, 0, 0)}
	A.plead = _clip([
		[0.0, reach],
		[0.45, _with(reach, {"upperarm.L": Vector3(-2.05, 0, 0.22), "upperarm.R": Vector3(-1.6, 0, 0.36), "forearm.R": Vector3(-0.6, 0, 0), "head": Vector3(-0.36, 0.08, 0)})],
		[0.9, _with(reach, {"upperarm.L": Vector3(-1.7, 0, 0.32), "upperarm.R": Vector3(-2.0, 0, 0.24), "head": Vector3(-0.26, -0.06, 0)})],
		[1.4, reach],
	], 1.4)
	var dangle := {"upperarm.L": Vector3(-0.5, 0, 1.25), "forearm.L": Vector3(-0.9, 0, 0), "upperarm.R": Vector3(-0.2, 0, 1.0), "forearm.R": Vector3(-0.4, 0, 0),
		"thigh.L": Vector3(-0.7, 0, 0.1), "shin.L": Vector3(0.9, 0, 0), "thigh.R": Vector3(0.15, 0, 0.05), "shin.R": Vector3(0.3, 0, 0), "head": Vector3(-0.2, 0, 0)}
	A.flail = _clip([
		[0.0, dangle],
		[0.2, _mirror(dangle)],
		[0.4, dangle],
	], 0.4)
	var cradle := {"upperarm.L": Vector3(-0.85, 0, -0.12), "forearm.L": Vector3(-1.05, 0.5, 0), "upperarm.R": Vector3(-0.95, 0, -0.1), "forearm.R": Vector3(-0.95, 0.5, 0),
		"spine": Vector3(0.12, 0, 0), "chest": Vector3(0.05, 0, 0), "head": Vector3(0.35, 0, 0),
		"thigh.L": Vector3(-0.35, 0, 0.12), "shin.L": Vector3(0.55, 0, 0), "foot.L": Vector3(-0.2, 0, 0), "thigh.R": Vector3(-0.25, 0, 0.12), "shin.R": Vector3(0.5, 0, 0), "foot.R": Vector3(-0.25, 0, 0), "hipsY": -0.1}
	A.catch = _clip([[0.0, cradle], [1.0, _with(cradle, {"chest": Vector3(0.08, 0.04, 0), "head": Vector3(0.38, 0.06, 0)})], [2.0, cradle]], 2.0)
	var straddle := {"thigh.L": Vector3(-1.35, 0, 0.62), "shin.L": Vector3(1.55, 0, 0), "foot.L": Vector3(-0.2, 0, 0), "thigh.R": Vector3(-1.35, 0, 0.62), "shin.R": Vector3(1.55, 0, 0), "foot.R": Vector3(-0.2, 0, 0),
		"upperarm.L": Vector3(-1.6, 0, 0.45), "forearm.L": Vector3(-1.1, 0, 0), "upperarm.R": Vector3(-1.6, 0, 0.45), "forearm.R": Vector3(-1.1, 0, 0),
		"spine": Vector3(0.1, 0, 0), "head": Vector3(0.1, 0, 0), "hipsY": -0.44}
	A.ride = _clip([
		[0.0, straddle],
		[0.35, _with(straddle, {"shin.L": Vector3(1.2, 0, 0), "head": Vector3(-0.05, 0.12, 0), "upperarm.R": Vector3(-1.8, 0, 0.6)})],
		[0.7, _with(straddle, {"shin.R": Vector3(1.2, 0, 0), "head": Vector3(-0.05, -0.12, 0), "upperarm.L": Vector3(-1.8, 0, 0.6)})],
		[1.05, straddle],
	], 1.05)
	var hug := {"thigh.L": Vector3(-1.5, 0, 0.5), "shin.L": Vector3(1.3, 0, 0), "thigh.R": Vector3(-1.5, 0, 0.5), "shin.R": Vector3(1.3, 0, 0),
		"upperarm.L": Vector3(-1.35, 0, 0.1), "forearm.L": Vector3(-0.8, 0.3, 0), "upperarm.R": Vector3(-1.35, 0, 0.1), "forearm.R": Vector3(-0.8, 0.3, 0),
		"head": Vector3(0.15, 0.4, 0.1), "hipsY": -0.4}
	A.cling = _clip([[0.0, hug], [1.2, _with(hug, {"head": Vector3(0.2, 0.45, 0.12), "chest": Vector3(0.04, 0, 0)})], [2.4, hug]], 2.4)
	var stance := {"thigh.L": Vector3(-0.12, 0, 0.2), "shin.L": Vector3(0.25, 0, 0), "foot.L": Vector3(-0.1, 0, -0.1), "thigh.R": Vector3(-0.08, 0, 0.2), "shin.R": Vector3(0.22, 0, 0), "foot.R": Vector3(-0.1, 0, -0.1),
		"upperarm.R": Vector3(0.12, 0, 0.36), "forearm.R": Vector3(-0.42, 0, 0), "hand.R": Vector3(0.2, 0, 0.1), "upperarm.L": Vector3(0.05, 0, 0.22), "forearm.L": Vector3(-0.3, 0, 0),
		"spine": Vector3(0.06, 0, 0), "chest": Vector3(-0.02, 0, 0), "head": Vector3(0.1, 0, 0), "hipsY": -0.07}
	A.standoff = _clip([
		[0.0, stance],
		[1.3, _with(stance, {"hand.R": Vector3(0.35, 0, 0.2), "forearm.R": Vector3(-0.5, 0, 0)})],
		[1.45, _with(stance, {"hand.R": Vector3(0.1, 0, -0.05)})],
		[2.6, stance],
	], 2.6)

## Story Mode, the final cinematics: the engineer reading his phone at the wheel and his shock, the
## superhero leap and three-point landing, the overhead bus lift down to the deep squat (blended by
## PoseOverride as the bus comes down), the hero pose (and the same pose rigid, for the reveal), and the
## schoolchildren on their seats: happy, scared (arms over their heads), cheering.
const LIFT_HIGH := {"thigh.L": Vector3(-0.3, 0, 0.32), "shin.L": Vector3(0.5, 0, 0), "foot.L": Vector3(-0.15, 0, -0.2), "thigh.R": Vector3(-0.3, 0, 0.32), "shin.R": Vector3(0.5, 0, 0), "foot.R": Vector3(-0.15, 0, -0.2),
	"upperarm.L": Vector3(-2.85, 0, 0.3), "forearm.L": Vector3(-0.3, 0, 0), "hand.L": Vector3(0.9, 0, 0), "upperarm.R": Vector3(-2.85, 0, 0.3), "forearm.R": Vector3(-0.3, 0, 0), "hand.R": Vector3(0.9, 0, 0),
	"spine": Vector3(-0.1, 0, 0), "chest": Vector3(-0.12, 0, 0), "head": Vector3(-0.45, 0, 0), "hipsY": -0.14}
const LIFT_LOW := {"thigh.L": Vector3(-1.3, 0, 0.42), "shin.L": Vector3(1.95, 0, 0), "foot.L": Vector3(-0.55, 0, -0.25), "thigh.R": Vector3(-1.3, 0, 0.42), "shin.R": Vector3(1.95, 0, 0), "foot.R": Vector3(-0.55, 0, -0.25),
	"upperarm.L": Vector3(-0.95, 0, 0.22), "forearm.L": Vector3(-0.35, 0, 0), "hand.L": Vector3(0.6, 0, 0), "upperarm.R": Vector3(-0.95, 0, 0.22), "forearm.R": Vector3(-0.35, 0, 0), "hand.R": Vector3(0.6, 0, 0),
	"spine": Vector3(0.38, 0, 0), "chest": Vector3(0.12, 0, 0), "head": Vector3(-0.4, 0, 0), "hipsY": -0.5, "hipsZ": -0.12}
const HERO := {"thigh.L": Vector3(0.0, 0, 0.12), "shin.L": Vector3(0.02, 0, 0), "thigh.R": Vector3(0.0, 0, 0.12), "shin.R": Vector3(0.02, 0, 0),
	"upperarm.L": Vector3(0.12, 0, 0.78), "forearm.L": Vector3(-0.15, 0, -1.75), "hand.L": Vector3(0.0, 0, -0.3), "upperarm.R": Vector3(0.12, 0, 0.78), "forearm.R": Vector3(-0.15, 0, -1.75), "hand.R": Vector3(0.0, 0, -0.3),
	"spine": Vector3(-0.06, 0, 0), "chest": Vector3(-0.14, 0, 0), "head": Vector3(-0.16, 0, 0)}
const SEAT := {"thigh.L": Vector3(-1.45, 0, 0.06), "shin.L": Vector3(1.42, 0, 0), "foot.L": Vector3(0.02, 0, 0), "thigh.R": Vector3(-1.45, 0, -0.06), "shin.R": Vector3(1.42, 0, 0), "foot.R": Vector3(0.02, 0, 0), "hipsY": -0.44, "hipsZ": 0.0}

func _final_clips(A: Dictionary) -> void:
	var wheel := {"thigh.L": Vector3(-1.5, 0, 0.1), "shin.L": Vector3(1.5, 0, 0), "thigh.R": Vector3(-1.5, 0, -0.1), "shin.R": Vector3(1.5, 0, 0), "hipsY": -0.45,
		"upperarm.L": Vector3(-1.32, 0, -0.11), "forearm.L": Vector3(-0.1, 0, 0)}
	var read := _with(wheel, {"upperarm.R": Vector3(-0.62, 0.25, 0.08), "forearm.R": Vector3(-1.75, 0.35, 0), "hand.R": Vector3(-0.35, 0, 0.2),
		"chest": Vector3(0.06, 0, 0), "head": Vector3(0.42, 0.05, 0), "neck": Vector3(0.1, 0, 0)})
	A.drive_phone = _clip([[0.0, read], [1.4, _with(read, {"head": Vector3(0.46, 0.02, 0), "forearm.R": Vector3(-1.8, 0.35, 0)})], [2.8, read]], 2.8)
	var shock := _with(wheel, {"upperarm.R": Vector3(-0.75, 0.25, 0.12), "forearm.R": Vector3(-1.6, 0.35, 0), "hand.R": Vector3(-0.3, 0, 0.2),
		"upperarm.L": Vector3(-0.85, 0, 0.42), "forearm.L": Vector3(-1.45, 0.4, 0), "hand.L": Vector3(-0.4, 0, 0),
		"spine": Vector3(-0.1, 0, 0), "chest": Vector3(-0.08, 0, 0), "head": Vector3(-0.22, 0.12, 0)})
	A.drive_shock = _clip([[0.0, shock], [0.5, _with(shock, {"head": Vector3(-0.18, -0.1, 0)})], [1.0, _with(shock, {"head": Vector3(-0.24, 0.15, 0)})], [1.5, shock]], 1.5)
	var fly := {"thigh.L": Vector3(-1.25, 0, 0.1), "shin.L": Vector3(1.7, 0, 0), "foot.L": Vector3(-0.3, 0, 0), "thigh.R": Vector3(0.4, 0, 0.05), "shin.R": Vector3(0.55, 0, 0), "foot.R": Vector3(0.4, 0, 0),
		"upperarm.R": Vector3(-2.7, 0, 0.12), "forearm.R": Vector3(-0.15, 0, 0), "upperarm.L": Vector3(0.55, 0, 0.35), "forearm.L": Vector3(-0.3, 0, 0),
		"spine": Vector3(0.22, 0, 0), "chest": Vector3(0.1, 0, 0), "head": Vector3(-0.35, 0, 0)}
	A.leap = _clip([[0.0, fly], [0.4, _with(fly, {"thigh.L": Vector3(-1.35, 0, 0.1), "upperarm.L": Vector3(0.65, 0, 0.42)})], [0.8, fly]], 0.8)
	var three := {"thigh.L": Vector3(-1.55, 0, 0.25), "shin.L": Vector3(2.25, 0, 0), "foot.L": Vector3(-0.6, 0, 0), "thigh.R": Vector3(0.15, 0, 0.12), "shin.R": Vector3(2.3, 0, 0), "foot.R": Vector3(0.6, 0, 0),
		"upperarm.R": Vector3(-0.55, 0, 0.18), "forearm.R": Vector3(-0.15, 0, 0), "hand.R": Vector3(0.4, 0, 0), "upperarm.L": Vector3(0.7, 0, 0.55), "forearm.L": Vector3(-0.4, 0, 0),
		"spine": Vector3(0.55, 0, 0), "chest": Vector3(0.15, 0, 0), "head": Vector3(-0.55, 0, 0), "hipsY": -0.62, "hipsZ": -0.05}
	A.land3 = _clip([[0.0, three], [1.5, _with(three, {"chest": Vector3(0.12, 0, 0), "head": Vector3(-0.6, 0.05, 0)})], [3.0, three]], 3.0)
	# straining under the bus: a fast tremble through the arms and the back
	A.lift_high = _clip([[0.0, LIFT_HIGH], [0.07, _with(LIFT_HIGH, {"spine": Vector3(-0.08, 0, 0.02), "upperarm.L": Vector3(-2.82, 0, 0.31)})], [0.14, LIFT_HIGH]], 0.14)
	A.lift_low = _clip([[0.0, LIFT_LOW], [0.07, _with(LIFT_LOW, {"spine": Vector3(0.4, 0, 0.02), "upperarm.R": Vector3(-0.92, 0, 0.23)})], [0.14, LIFT_LOW]], 0.14)
	A.hero = _clip([[0.0, HERO], [1.8, _with(HERO, {"chest": Vector3(-0.17, 0, 0), "head": Vector3(-0.2, 0.04, 0)})], [3.6, HERO]], 3.6)
	A.dead_stiff = _clip([[0.0, HERO], [1.0, HERO]], 1.0)
	A.sit_happy = _clip([
		[0.0, _with(SEAT, {"upperarm.R": Vector3(-0.2, 0, 1.3), "forearm.R": Vector3(-1.4, 0, 0.3), "upperarm.L": Vector3(-0.3, 0, 0.1), "forearm.L": Vector3(-1.1, 0, 0), "head": Vector3(0.0, 0.5, 0)})],
		[0.35, _with(SEAT, {"upperarm.R": Vector3(-0.2, 0, 1.35), "forearm.R": Vector3(-1.1, 0, -0.3), "upperarm.L": Vector3(-0.3, 0, 0.1), "forearm.L": Vector3(-1.1, 0, 0), "head": Vector3(0.05, 0.55, 0)})],
		[0.7, _with(SEAT, {"upperarm.R": Vector3(-0.2, 0, 1.3), "forearm.R": Vector3(-1.4, 0, 0.3), "upperarm.L": Vector3(-0.3, 0, 0.1), "forearm.L": Vector3(-1.1, 0, 0), "head": Vector3(0.0, 0.5, 0)})],
	], 0.7)
	var scared := _with(SEAT, {"upperarm.L": Vector3(-2.55, 0, 0.45), "forearm.L": Vector3(-0.9, 0, 0), "upperarm.R": Vector3(-2.55, 0, 0.45), "forearm.R": Vector3(-0.9, 0, 0),
		"spine": Vector3(-0.15, 0, 0), "head": Vector3(-0.35, 0, 0)})
	A.sit_scared = _clip([[0.0, scared], [0.12, _with(scared, {"upperarm.L": Vector3(-2.75, 0, 0.6), "upperarm.R": Vector3(-2.4, 0, 0.35), "head": Vector3(-0.3, 0.1, 0)})],
		[0.24, _with(scared, {"upperarm.L": Vector3(-2.4, 0, 0.35), "upperarm.R": Vector3(-2.75, 0, 0.6), "head": Vector3(-0.38, -0.1, 0)})], [0.36, scared]], 0.36)
	var cheer := _with(SEAT, {"upperarm.L": Vector3(-2.9, 0, 0.3), "forearm.L": Vector3(-0.25, 0, 0), "upperarm.R": Vector3(-2.9, 0, 0.3), "forearm.R": Vector3(-0.25, 0, 0), "head": Vector3(-0.2, 0, 0)})
	A.sit_cheer = _clip([[0.0, cheer], [0.22, _with(cheer, {"upperarm.L": Vector3(-2.35, 0, 0.5), "forearm.L": Vector3(-1.0, 0, 0), "upperarm.R": Vector3(-2.35, 0, 0.5), "forearm.R": Vector3(-1.0, 0, 0), "spine": Vector3(0.08, 0, 0)})], [0.44, cheer]], 0.44)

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
	var walk_half := [
		[0.0, {"thigh.L": Vector3(-0.62, 0, 0), "shin.L": Vector3(0.08, 0, 0), "foot.L": Vector3(-0.25, 0, 0), "thigh.R": Vector3(0.46, 0, 0), "shin.R": Vector3(0.38, 0, 0), "foot.R": Vector3(0.36, 0, 0),
			"upperarm.L": Vector3(0.5, 0, 0.13), "forearm.L": Vector3(-0.3, 0, 0), "upperarm.R": Vector3(-0.5, 0, 0.13), "forearm.R": Vector3(-0.6, 0, 0),
			"hips": Vector3(0, 0.11, 0), "spine": Vector3(0.04, 0, 0), "chest": Vector3(0.06, -0.14, 0), "head": Vector3(-0.04, 0.04, 0), "hipsY": -0.045}],
		[0.25, {"thigh.L": Vector3(0.04, 0, 0), "shin.L": Vector3(0.12, 0, 0), "foot.L": Vector3(0.0, 0, 0), "thigh.R": Vector3(-0.3, 0, 0), "shin.R": Vector3(1.1, 0, 0), "foot.R": Vector3(0.12, 0, 0),
			"upperarm.L": Vector3(0.02, 0, 0.13), "forearm.L": Vector3(-0.35, 0, 0), "upperarm.R": Vector3(0.0, 0, 0.13), "forearm.R": Vector3(-0.4, 0, 0),
			"hips": Vector3(0, 0.0, 0.04), "spine": Vector3(0.04, 0, 0), "chest": Vector3(0.06, 0.0, -0.02), "hipsY": 0.02}],
	]
	A.walk = _cycle(walk_half, 1.0)
	# --- directional gait for moving while facing the crosshair with the rifle (BlendSpace2D "dir")
	# back-pedal: the walk cycle run in reverse with the phase shifted so the LEFT foot touches down (behind)
	# at t = 0 like every other directional clip; walking backwards lands toe-first, which reversal gives
	var wk := [[0.0, _full(walk_half[0][1])], [0.25, _full(walk_half[1][1])], [0.5, _full(_mirror(walk_half[0][1]))], [0.75, _full(_mirror(walk_half[1][1]))]]
	var bk := []
	for k in wk:
		bk.append([fposmod(0.55 - k[0], 1.0), k[1]])
	bk.sort_custom(func(a, b): return a[0] < b[0])
	var p55 := _lerp_pose(wk[2][1], wk[3][1], 0.2)       # walk pose at t = 0.55 (= back-pedal t = 0)
	A.walk_back = _clip([[0.0, p55]] + bk + [[1.0, p55]], 1.0)
	# side-step to the LEFT (+X). Thigh roll > 0 spreads a leg outward, the foot rolls back to stay flat.
	# The leading (left) foot lands wide at t = 0 and is swept under the body while planted (0 - 0.55); the
	# trailing (right) foot lands next to it at t = 0.5 and is swept out to the right (0.5 - 1.05).
	# Feet never cross; stride (body travel per cycle) is calibrated in STRIDE_DIR.
	# Combat stance: hips ~8 cm lower and knees flexed in stance, which gives the planted leg the reach to
	# stay on its spot while the body moves sideways over it.
	var sl := [
		[0.0, {"thigh.L": Vector3(-0.2, 0, 0.38), "shin.L": Vector3(0.32, 0, 0), "foot.L": Vector3(-0.14, 0, -0.38), "thigh.R": Vector3(-0.15, 0, 0.36), "shin.R": Vector3(0.36, 0, 0), "foot.R": Vector3(-0.12, 0, -0.36),
			"hips": Vector3(0, 0, 0.03), "spine": Vector3(0.08, 0, -0.03), "chest": Vector3(0.05, 0, 0), "hipsY": -0.105}],
		[0.25, {"thigh.L": Vector3(-0.17, 0, 0.18), "shin.L": Vector3(0.32, 0, 0), "foot.L": Vector3(-0.15, 0, -0.18), "thigh.R": Vector3(-0.52, 0, 0.17), "shin.R": Vector3(1.0, 0, 0), "foot.R": Vector3(0.25, 0, -0.17),
			"hips": Vector3(0, 0, -0.02), "spine": Vector3(0.08, 0, 0.02), "chest": Vector3(0.05, 0, 0), "hipsY": -0.075}],
		[0.5, {"thigh.L": Vector3(-0.15, 0, -0.02), "shin.L": Vector3(0.32, 0, 0), "foot.L": Vector3(-0.15, 0, 0.02), "thigh.R": Vector3(-0.18, 0, -0.045), "shin.R": Vector3(0.32, 0, 0), "foot.R": Vector3(-0.14, 0, 0.045),
			"hips": Vector3(0, 0, 0.0), "spine": Vector3(0.08, 0, 0.0), "chest": Vector3(0.05, 0, 0), "hipsY": -0.1}],
		[0.75, {"thigh.L": Vector3(-0.5, 0, 0.16), "shin.L": Vector3(0.95, 0, 0), "foot.L": Vector3(0.25, 0, -0.16), "thigh.R": Vector3(-0.17, 0, 0.155), "shin.R": Vector3(0.32, 0, 0), "foot.R": Vector3(-0.15, 0, -0.155),
			"hips": Vector3(0, 0, 0.02), "spine": Vector3(0.08, 0, -0.02), "chest": Vector3(0.05, 0, 0), "hipsY": -0.07}],
	]
	A.strafe_l = _clip(sl + [[1.0, sl[0][1]]], 1.0)
	# side-step to the RIGHT: the mirror image, shifted half a cycle so the left foot again lands at t = 0
	var sr := []
	for k in sl:
		sr.append([fposmod(k[0] + 0.5, 1.0), _mirror(k[1])])
	sr.sort_custom(func(a, b): return a[0] < b[0])
	A.strafe_r = _clip(sr + [[1.0, sr[0][1]]], 1.0)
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
	# jackhammer: feet square and apart, knees soft, both hands on the T-handle at waist height
	var jack_legs := {"thigh.L": Vector3(-0.16, 0, 0.12), "shin.L": Vector3(0.3, 0, 0), "foot.L": Vector3(-0.12, 0, 0), "thigh.R": Vector3(-0.16, 0, 0.12), "shin.R": Vector3(0.3, 0, 0), "foot.R": Vector3(-0.12, 0, 0)}
	var jackp := _with(jack_legs, {"upperarm.R": Vector3(-0.38, 0, -0.12), "upperarm.L": Vector3(-0.38, 0, -0.12), "forearm.R": Vector3(-0.95, 0, 0), "forearm.L": Vector3(-0.95, 0, 0), "spine": Vector3(0.2, 0, 0), "chest": Vector3(0.12, 0, 0), "head": Vector3(0.25, 0, 0), "hipsY": -0.07})
	A.jack = _clip([[0.0, jackp], [0.05, _with(jackp, {"hipsY": -0.085, "upperarm.R": Vector3(-0.35, 0, -0.1), "upperarm.L": Vector3(-0.35, 0, -0.1), "head": Vector3(0.28, 0, 0.02)})], [0.1, jackp]], 0.1)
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
	_story_clips(A)
	_final_clips(A)
	# hands at a quarter to three on the rim (measured by the story autotest against the cab's wheel)
	A.drive = _clip([[0.0, {"thigh.L": Vector3(-1.5, 0, 0.1), "shin.L": Vector3(1.5, 0, 0), "thigh.R": Vector3(-1.5, 0, -0.1), "shin.R": Vector3(1.5, 0, 0), "upperarm.L": Vector3(-1.32, 0, -0.11), "upperarm.R": Vector3(-1.32, 0, -0.11), "forearm.L": Vector3(-0.1, 0, 0), "forearm.R": Vector3(-0.1, 0, 0), "hipsY": -0.45}], [1.0, {"thigh.L": Vector3(-1.5, 0, 0.1), "shin.L": Vector3(1.5, 0, 0), "thigh.R": Vector3(-1.5, 0, -0.1), "shin.R": Vector3(1.5, 0, 0), "upperarm.L": Vector3(-1.32, 0, -0.11), "upperarm.R": Vector3(-1.32, 0, -0.11), "forearm.L": Vector3(-0.1, 0, 0), "forearm.R": Vector3(-0.1, 0, 0), "hipsY": -0.45}]], 1.0)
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

func _lerp_pose(a: Dictionary, b: Dictionary, k: float) -> Dictionary:
	var o := {}
	for key in a:
		var va = a[key]
		var vb = b.get(key, va)
		o[key] = va.lerp(vb, k) if va is Vector3 else lerpf(float(va), float(vb), k)
	return o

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
	var dir2 := AnimationNodeBlendSpace2D.new()
	dir2.add_blend_point(_anim_node("idle"), Vector2.ZERO, -1, "idle")
	dir2.add_blend_point(_anim_node("walk"), Vector2(0, 1), -1, "walk")
	dir2.add_blend_point(_anim_node("walk_back"), Vector2(0, -1), -1, "walk_back")
	dir2.add_blend_point(_anim_node("strafe_l"), Vector2(1, 0), -1, "strafe_l")
	dir2.add_blend_point(_anim_node("strafe_r"), Vector2(-1, 0), -1, "strafe_r")
	dir2.min_space = Vector2(-1, -1)
	dir2.max_space = Vector2(1, 1)
	dir2.sync = true      # all directional cycles are 1 s long with the left foot landing at t = 0
	bt.add_node("dir", dir2, Vector2(0, -200))
	bt.add_node("dir_ts", AnimationNodeTimeScale.new(), Vector2(120, -200))
	bt.connect_node("dir_ts", 0, "dir")
	bt.add_node("dir_mix", AnimationNodeBlend2.new(), Vector2(200, -100))
	bt.connect_node("dir_mix", 0, "loco_ts")
	bt.connect_node("dir_mix", 1, "dir_ts")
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
	bt.connect_node("turn", 0, "dir_mix")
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
	_upright_tool()
	# reflective tape on vests lights up at night
	if Game.sky and body_mat and absf(Game.sky.night - _night) > 0.02:
		_night = Game.sky.night
		body_mat.set_shader_parameter("night", _night)

## Tools worked upright (jackhammer): while the action plays the tool stands vertical under the hands
## with its bit on the ground, instead of following the wrist angle (it used to hang diagonally,
## bit in the air). Blends with the action weight, so picking up / putting down stays smooth.
const UPRIGHT_TOOLS := {"jack": true}
func _upright_tool() -> void:
	if held == null or not is_instance_valid(held):
		return
	var w := action_w if UPRIGHT_TOOLS.has(action) else 0.0
	var hand_b := hand_r.global_basis.orthonormalized()
	var up := Basis(Vector3.UP, global_rotation.y)
	var want := hand_b.slerp(up, clampf(w, 0.0, 1.0)) if w > 0.001 else hand_b
	held.basis = hand_b.inverse() * want
	# grip: the T-handle's centre sits between both hands (each hand on one end of the bar)
	var grip_local := Vector3(0, -0.08, 0.02)
	if w > 0.001 and bone_idx.has("hand.L"):
		var sx := skel.global_transform
		var hl := sx * skel.get_bone_global_pose(bone_idx["hand.L"]).origin
		var hr := sx * skel.get_bone_global_pose(bone_idx["hand.R"]).origin
		var mid := (hl + hr) * 0.5 + Vector3(0, -0.03, 0)
		grip_local = grip_local.lerp(hand_r.global_transform.affine_inverse() * mid, clampf(w, 0.0, 1.0))
	held.position = grip_local - held.basis * Vector3(0, 0, 0.1)   # bar sits 0.1 in front of the model origin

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
	tree.set("parameters/loco_ts/scale", (loco_scale_override if loco_scale_override > 0 else gait_rate(speed)))
	tree.set("parameters/turn/blend_amount", _turn * (1.0 - clampf(speed / 1.5, 0, 1)))
	tree.set("parameters/air/blend_amount", _air)

## Directional locomotion (rifle: legs face the crosshair, the gait follows the travel direction).
## Planted-foot speed at rate 1 (m per 1 s cycle) for travel directions every 15 degrees relative to the legs
## (0 = forward, 90 = left, 180 = back, 270 = right), measured on the blended clips with
## `--autotest --combat --riflemotion --gaitcal`. Blending is not linear (45 degrees is not the mean of
## forward and side), hence a table.
const STRIDE_TABLE := [2.578, 1.046, 0.796, 0.681, 0.611, 0.619, 0.623, 0.587, 0.523, 0.564, 0.699, 0.979, 2.507, 0.983, 0.696, 0.602, 0.542, 0.56, 0.627, 0.607, 0.628, 0.722, 0.801, 1.049]
static var STRIDE_K := 1.0
var dir_w := 0.0          # 0 = speed-based gait (legs face travel), 1 = directional gait
var loco_dir := Vector3(0, 0, 1)   # travel direction in skeleton space (FootLock stance detection)
var _dir_pos := Vector2.ZERO

## Blend weights for travel angle phi relative to the legs (0 = forward, +PI/2 = left), mixing at most two
## neighbouring clips. Chosen in velocity space: each clip's planted foot sweeps at its own speed (forward
## ~2.6 m/cycle, side-step ~0.6), so the weights are set so that the blended sweep points exactly against the
## travel direction; an angle-proportional mix would make the planted foot skid sideways.
const STRIDE_AXIS := {"F": 2.578, "B": 2.507, "L": 0.623, "R": 0.627}
static func dir_blend(phi: float) -> Vector2:
	var sx: float = STRIDE_AXIS.L if sin(phi) >= 0.0 else STRIDE_AXIS.R
	var sz: float = STRIDE_AXIS.F if cos(phi) >= 0.0 else STRIDE_AXIS.B
	var v := Vector2(sin(phi) / sx, cos(phi) / sz)
	return v / maxf(absf(v.x) + absf(v.y), 0.0001)

static func dir_stride(phi: float) -> float:
	var x := fposmod(rad_to_deg(phi), 360.0) / 15.0
	var i0 := int(x) % 24
	var i1 := (i0 + 1) % 24
	return lerpf(STRIDE_TABLE[i0], STRIDE_TABLE[i1], x - floorf(x)) * STRIDE_K

## speed in m/s, phi = travel direction relative to the legs, w = weight of the directional gait
func set_direction(speed: float, phi: float, w: float, dt: float) -> void:
	dir_w = U.damp(dir_w, w, 10.0, dt)
	var mag := clampf(speed / 1.3, 0.0, 1.0)       # below 1.3 m/s the step shortens towards idle
	var want := dir_blend(phi) * mag
	# smooth the blend position so direction changes roll through the neighbouring clips instead of popping
	_dir_pos = _dir_pos.lerp(want, minf(1.0, dt * 12.0))
	tree.set("parameters/dir/blend_position", _dir_pos)
	tree.set("parameters/dir_mix/blend_amount", dir_w)
	var ph := phi
	if _dir_pos.length() > 0.05:
		var sx: float = STRIDE_AXIS.L if _dir_pos.x >= 0.0 else STRIDE_AXIS.R
		var sz: float = STRIDE_AXIS.F if _dir_pos.y >= 0.0 else STRIDE_AXIS.B
		ph = atan2(_dir_pos.x * sx, _dir_pos.y * sz)
	var mag_now := absf(_dir_pos.x) + absf(_dir_pos.y)
	tree.set("parameters/dir_ts/scale", speed / (maxf(mag_now, 0.25) * dir_stride(ph)) if speed > 0.05 else 1.0)
	loco_dir = Vector3(sin(ph), 0, cos(ph)) if w > 0.5 and speed > 0.05 else Vector3(0, 0, 1)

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


## Continuous blend between two authored poses, over whatever the AnimationTree played: the engineer's
## squat under the bus follows the bus nose down (k from 0 = pose a to 1 = pose b), weight w.
var pose_mod: PoseOverride
var pose_over := {"w": 0.0, "a": {}, "b": {}, "k": 0.0}
## where the palms are once every modifier has run (world space; the midpoint of both palms): what is drawn
var palms := Vector3.ZERO
func set_pose_blend(a: Dictionary, b: Dictionary, k: float, w := 1.0) -> void:
	pose_over = {"w": w, "a": _full(a), "b": _full(b), "k": clampf(k, 0.0, 1.0)}

func clear_pose_blend() -> void:
	pose_over.w = 0.0

class PoseOverride:
	extends SkeletonModifier3D
	var rig: HumanRig

	func _process_modification() -> void:
		var sk := get_skeleton()
		if sk == null or rig == null:
			return
		_apply(sk)
		var acc := Vector3.ZERO
		for side in ["L", "R"]:
			var wr: Vector3 = sk.get_bone_global_pose(rig.bone_idx["hand." + side]).origin
			var el: Vector3 = sk.get_bone_global_pose(rig.bone_idx["forearm." + side]).origin
			acc += wr + (wr - el).normalized() * 0.07
		rig.palms = sk.global_transform * (acc * 0.5)

	func _apply(sk: Skeleton3D) -> void:
		var o: Dictionary = rig.pose_over
		var w: float = o.w
		if w <= 0.001:
			return
		var k: float = o.k
		for bone in o.a:
			if bone == "hipsY" or bone == "hipsZ" or not rig.bone_idx.has(bone):
				continue
			var i: int = rig.bone_idx[bone]
			var q: Quaternion = rig._q(bone, o.a[bone]).slerp(rig._q(bone, o.b[bone]), k)
			sk.set_bone_pose_rotation(i, sk.get_bone_pose_rotation(i).slerp(q, w))
		var hi: int = rig.bone_idx["hips"]
		var hy: float = lerpf(float(o.a.hipsY), float(o.b.hipsY), k)
		var hz: float = lerpf(float(o.a.hipsZ), float(o.b.hipsZ), k)
		sk.set_bone_pose_position(hi, sk.get_bone_pose_position(hi).lerp(Vector3(0, 0.95 + hy, hz), w))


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
		# the body renders at its interpolated transform; locking feet against the physics-tick transform
		# made planted feet jitter by up to one tick of movement at frame rates above 60
		var gx := sk.get_global_transform_interpolated()
		var root := gx.origin
		var jumped := root.distance_to(_prev_root) > 1.0
		_prev_root = root
		_en = U.damp(_en, enabled_w, 12, dt)
		var idle: bool = rig.loco_speed <= 0.3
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
				var stance: bool = (A - prev_a).dot(rig.loco_dir) / dt < -0.1 and A.y < 0.16 and _en > 0.5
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


## Two-hand rifle handling, applied after the AnimationTree, the aim layer and foot locking.
## The rifle is mounted on a weapon socket on the RIGHT HAND bone: every frame the right arm is solved so the
## palm closes on the pistol grip of the rifle's target pose (stock in the shoulder pocket, aimed at the
## crosshair), then the rifle is re-derived from where the right hand bone actually ended up
## (gun = hand * SOCKET). The rifle therefore can never drift off the hand, even when the arm cannot fully
## reach. The left (support) hand is then solved onto the handguard of that final rifle pose; if it cannot
## reach, the rifle slides back along its axis first. Everything is computed from the rendered
## (interpolated) body transform and the crosshair point of the current frame, so aiming stays smooth at any
## frame rate. Also drives the torso twist / blade, reload choreography (magazine out / in, charging handle),
## the equip blend from the sling on the back, recoil kick and the cheek weld.
class RifleIK:
	extends SkeletonModifier3D
	var rig: HumanRig
	var gun: Node3D             # AK47Model root (child of the skeleton)
	var mag: Node3D
	var handle: Node3D
	var equip := 0.0            # 0 = slung on the back, 1 = in both hands
	var ready_k := 0.0          # 0 = low ready, 1 = shouldered (aiming / firing)
	var aim_world := Vector3.ZERO   # crosshair point (world), refreshed every rendered frame by Weapon
	var has_aim := false
	var sprint := 0.0           # 0..1: sprinting, rifle carried at low ready along the run direction
	var aim_dir := Vector3(0, 0, 1) # derived each frame (skeleton space, from the right shoulder)
	var twist := 0.0            # derived each frame: torso yaw towards the aim relative to the legs
	var recoil := 0.0           # 0..1 kick, decays in Weapon
	var reload_t := -1.0        # seconds into the reload, -1 = none
	var mag_visible := true
	var err := {"R": -1.0, "L": -1.0}   # wrist-to-target error measured after solving (tests)
	const RELOAD_LEN := 2.4
	const UA := 0.29            # upper arm length (forearm offset)
	const FA := 0.26            # forearm length (hand offset)
	const PALM := 0.065         # wrist to palm centre
	## right hand on the pistol grip, in rifle space: fingers run down and forward along the raked grip
	## (hand -Y = finger direction), rolled 0.4 rad so the palm wraps the grip from the right
	static var HAND_R_IN_GUN := Transform3D()
	static var SOCKET := Transform3D()   # hand.R bone → rifle

	static func _init_socket() -> void:
		var hb := Basis(Vector3.BACK, 0.4) * Basis(Vector3.RIGHT, -0.9)
		var wrist := AK47Model.GRIP_R + hb.y.normalized() * PALM
		HAND_R_IN_GUN = Transform3D(hb, wrist)
		SOCKET = HAND_R_IN_GUN.affine_inverse()

	func _init() -> void:
		if SOCKET == Transform3D():
			_init_socket()

	func _w(a: float, b: float, t: float) -> float:
		return clampf((t - a) / (b - a), 0.0, 1.0)

	func _smooth(x: float) -> float:
		return x * x * (3.0 - 2.0 * x)

	## rifle target transform in skeleton space for the current state
	func gun_xform(chest: Transform3D) -> Transform3D:
		var f := aim_dir.normalized()
		# low ready: muzzle down ~40 degrees and across the body
		var f_low := (Basis(Vector3.UP, 0.4) * f)
		f_low.y = f_low.y - 0.75
		f_low = f_low.normalized()
		var r := _smooth(ready_k)
		var fwd := f_low.lerp(f, r).normalized()
		var b := Basis.looking_at(-fwd, Vector3.UP)     # looking_at points -Z at the target; model forward is +Z
		# reload: cant the rifle to the right and tip the muzzle down while the support hand works
		if reload_t >= 0.0:
			var k := _w(0.0, 0.25, reload_t) * (1.0 - _w(2.15, 2.4, reload_t))
			b = b * Basis(Vector3.BACK, -0.5 * k) * Basis(Vector3.RIGHT, 0.28 * k)
		# recoil: muzzle climbs, rifle comes back into the shoulder
		b = b * Basis(Vector3.RIGHT, -0.09 * recoil)
		var pocket := chest * Vector3(-0.115, 0.15, 0.11)
		var pocket_low := chest * Vector3(-0.07, 0.03, 0.16)
		var butt_at := pocket_low.lerp(pocket, r) - fwd * 0.05 * recoil
		var xf := Transform3D(b, Vector3.ZERO)
		xf.origin = butt_at - b * AK47Model.BUTT
		return xf

	func sling_xform(chest: Transform3D) -> Transform3D:
		# slung diagonally across the back, muzzle up over the right shoulder, ejection side out
		var f := (chest.basis * Vector3(-0.42, 0.9, -0.05)).normalized()
		var back := (chest.basis * Vector3(0, 0, -1)).normalized()
		var b := Basis.looking_at(-f, back)
		var xf := Transform3D(b, Vector3.ZERO)
		xf.origin = chest * Vector3(0.0, 0.06, -0.17) - b * Vector3(0, -0.02, 0.05)
		return xf

	## analytic two-bone IK; hand_w = how much of hand_basis the hand takes (1 = exactly, for the socket hand)
	func _solve_arm(sk: Skeleton3D, side: String, target: Vector3, pole: Vector3, hand_basis: Basis, hand_w := 0.5) -> void:
		var iu: int = rig.bone_idx["upperarm." + side]
		var if_: int = rig.bone_idx["forearm." + side]
		var ih: int = rig.bone_idx["hand." + side]
		var S := sk.get_bone_global_pose(iu).origin
		var to := target - S
		var d := clampf(to.length(), 0.05, (UA + FA) * 0.999)
		var dir := to.normalized()
		# elbow on the circle of the two-bone solution, pushed towards the pole
		var a := clampf((UA * UA + d * d - FA * FA) / (2.0 * UA * d), -1.0, 1.0)
		var along := UA * a
		var h := sqrt(maxf(0.0, UA * UA - along * along))
		var pl := (pole - dir * pole.dot(dir))
		if pl.length() < 0.001:
			pl = Vector3.DOWN - dir * Vector3.DOWN.dot(dir)
		pl = pl.normalized()
		var E := S + dir * along + pl * h
		var T := S + dir * d
		var u := (E - S).normalized()
		var fv := (T - E).normalized()
		# upper arm frame: -Y along the bone, +Z towards the forearm bend, +X the elbow hinge
		var zu := fv - u * fv.dot(u)
		if zu.length() < 0.001:
			zu = -pl
		zu = zu.normalized()
		var yu := -u
		var xu := yu.cross(zu).normalized()
		var bu := Basis(xu, yu, xu.cross(yu))
		var yf := -fv
		var zf := xu.cross(yf).normalized()
		var bf := Basis(xu, yf, zf)
		var gu := sk.get_bone_global_pose(iu)
		sk.set_bone_global_pose(iu, Transform3D(bu.orthonormalized(), gu.origin))
		sk.set_bone_global_pose(if_, Transform3D(bf.orthonormalized(), E))
		var hb := Basis(Quaternion(bf.orthonormalized()).slerp(Quaternion(hand_basis.orthonormalized()), hand_w))
		sk.set_bone_global_pose(ih, Transform3D(hb, T))

	## aim from the rendered body towards this frame's crosshair point
	func _update_aim(sk: Skeleton3D) -> void:
		var fwd := Vector3(0, -0.12, 1).normalized()
		var d := fwd
		if has_aim:
			var skw := sk.get_global_transform_interpolated()
			var sh := sk.get_bone_global_pose(rig.bone_idx["upperarm.R"]).origin
			var v := skw.affine_inverse() * aim_world - sh
			if v.length() > 0.3:
				d = v.normalized()
		# the torso can turn about 80 degrees each way; beyond that the legs step round (Player). While the aim is
		# behind the body, the torso stays turned to the side the aim went out on instead of flipping across
		# the back, and the muzzle stays inside the reachable arc.
		const LIM := 1.4
		var yaw := atan2(d.x, d.z)
		if absf(yaw) > LIM and absf(_tw_prev) > 0.7 and signf(yaw) != signf(_tw_prev):
			yaw = signf(_tw_prev) * LIM
		_tw_prev = yaw
		# soft limit: linear up to 1.0 rad, then eases into 1.4 (no corner, so no jolt when it engages)
		var ay := absf(yaw)
		var yc := yaw if ay <= 1.0 else signf(yaw) * (1.0 + (LIM - 1.0) * tanh((ay - 1.0) / (LIM - 1.0)))
		if yc != yaw:
			var hz := Vector2(d.x, d.z).length()
			d = Vector3(sin(yc) * hz, d.y, cos(yc) * hz)
		var s := _smooth(clampf(sprint, 0.0, 1.0))
		aim_dir = d.slerp(fwd, s) if s > 0.0 else d
		twist = atan2(aim_dir.x, aim_dir.z)

	func _process_modification() -> void:
		var sk := get_skeleton()
		if sk == null or rig == null or gun == null:
			return
		_update_aim(sk)
		var e := _smooth(clampf(equip, 0.0, 1.0))
		# torso: twist towards the aim (split spine / chest) and blade the shoulders when shouldered
		var isp: int = rig.bone_idx["spine"]
		var ich: int = rig.bone_idx["chest"]
		var blade := -0.45 * _smooth(ready_k) * e
		var tw := clampf(twist, -1.4, 1.4) * e
		sk.set_bone_pose_rotation(isp, Quaternion(Vector3.UP, tw * 0.45 + blade * 0.4) * sk.get_bone_pose_rotation(isp))
		sk.set_bone_pose_rotation(ich, Quaternion(Vector3.UP, tw * 0.55 + blade * 0.6) * sk.get_bone_pose_rotation(ich))
		var chest := sk.get_bone_global_pose(ich)
		var held := gun_xform(chest)
		var slung := sling_xform(chest)
		var g: Transform3D
		if e >= 0.999:
			g = held
		else:
			g = Transform3D(slung.basis.slerp(held.basis, e), slung.origin.lerp(held.origin, e))
		# support hand reach: slide the rifle back along its axis if the left palm cannot get there
		var iLs: int = rig.bone_idx["upperarm.L"]
		var SL := sk.get_bone_global_pose(iLs).origin
		var reach := (UA + FA + PALM) * 0.95
		var over := ((g * AK47Model.GRIP_L) - SL).length() - reach
		if over > 0.0 and e > 0.5:
			g.origin -= g.basis.z.normalized() * over
		if e >= 0.02:
			# --- right hand: solve onto the grip, then mount the rifle on the hand (weapon socket)
			var cb := chest.basis
			var want_hand := g * HAND_R_IN_GUN
			var r_now := sk.get_bone_global_pose(rig.bone_idx["hand.R"]).origin
			_solve_arm(sk, "R", r_now.lerp(want_hand.origin, e), cb * Vector3(-0.8, -1.0, -0.2), want_hand.basis, e)
			var hand := sk.get_bone_global_pose(rig.bone_idx["hand.R"])
			err.R = hand.origin.distance_to(want_hand.origin)
			var mounted := Transform3D(hand.basis.orthonormalized(), hand.origin) * SOCKET
			if e >= 0.999:
				g = mounted
			else:
				g = Transform3D(Basis(Quaternion(g.basis.orthonormalized()).slerp(Quaternion(mounted.basis.orthonormalized()), e)), g.origin.lerp(mounted.origin, e))
		gun.transform = g      # gameplay node (muzzle / ejection points)
		sk.set_bone_global_pose(rig.bone_idx["weapon"], Transform3D(g.basis.orthonormalized(), g.origin))
		# --- reload choreography (magazine and charging handle, relative to the rifle)
		var t := reload_t
		var mag_off := Vector3.ZERO
		var mag_rot := 0.0
		var handle_z := 0.0
		mag_visible = true
		if t >= 0.0:
			# 0.30-0.75 old magazine rocked forward and pulled down; 0.75-1.0 dropped; 1.0-1.35 new one from the
			# pouch; 1.35-1.6 hooked in front and rocked back until it clicks; 1.95-2.15 charging handle
			var out_k := _smooth(_w(0.3, 0.75, t))
			var in_k := _smooth(_w(1.35, 1.6, t))
			if t < 0.75:
				mag_rot = 0.35 * _smooth(_w(0.3, 0.45, t))
				mag_off = Vector3(0, -0.16, 0.06) * out_k
			elif t < 1.35:
				mag_visible = t > 1.0
				mag_off = Vector3(0.03, -0.24, 0.04)
				mag_rot = 0.35
			else:
				mag_off = Vector3(0, -0.12, 0.05).lerp(Vector3.ZERO, in_k)
				mag_rot = 0.35 * (1.0 - _smooth(_w(1.45, 1.6, t)))
			handle_z = -0.1 * _smooth(_w(1.95, 2.05, t)) * (1.0 - _smooth(_w(2.08, 2.15, t)))
		handle_z -= 0.07 * recoil      # the carrier cycles on every shot
		if mag:
			mag.position = AK47Model.MAG_AT + mag_off
			mag.rotation = Vector3(mag_rot, 0, 0)
			mag.visible = mag_visible
		if handle:
			handle.position = AK47Model.HANDLE_AT + Vector3(0, 0, handle_z)
		var imag: int = rig.bone_idx["weapon_mag"]
		sk.set_bone_pose_position(imag, AK47Model.MAG_AT + mag_off)
		sk.set_bone_pose_rotation(imag, Quaternion(Vector3.RIGHT, mag_rot))
		sk.set_bone_pose_scale(imag, Vector3.ONE if mag_visible else Vector3.ONE * 0.001)
		sk.set_bone_pose_position(rig.bone_idx["weapon_handle"], AK47Model.HANDLE_AT + Vector3(0, 0, handle_z))
		if e < 0.02:
			if record:
				_record(sk, g)
			return
		# --- left (support) hand on the handguard of the mounted rifle, or working the magazine / handle
		var L_grip := g * AK47Model.GRIP_L
		if t >= 0.0:
			var mag_w := g * (AK47Model.MAG_AT + Vector3(0, -0.11, 0.04) + mag_off)
			var pouch := chest * Vector3(0.16, -0.32, 0.12)
			var hnd := g * (AK47Model.HANDLE_AT + Vector3(-0.03, 0, handle_z))
			var pts := [[0.0, L_grip], [0.3, mag_w], [0.75, g * (AK47Model.MAG_AT + Vector3(0.03, -0.35, 0.08))], [1.0, pouch], [1.2, pouch],
				[1.35, g * (AK47Model.MAG_AT + Vector3(0, -0.23, 0.09))], [1.6, mag_w], [1.85, hnd], [2.15, hnd], [2.4, L_grip]]
			for i in pts.size() - 1:
				if t >= pts[i][0] and t <= pts[i + 1][0]:
					L_grip = (pts[i][1] as Vector3).lerp(pts[i + 1][1], _smooth(_w(pts[i][0], pts[i + 1][0], t)))
					break
		var gb := g.basis.orthonormalized()
		var l_wrist := L_grip - (L_grip - SL).normalized() * PALM
		_l_in_gun = g.affine_inverse() * l_wrist
		var l_now := sk.get_bone_global_pose(rig.bone_idx["hand.L"]).origin
		_solve_arm(sk, "L", l_now.lerp(l_wrist, e), chest.basis * Vector3(0.5, -1.0, 0.0), gb * Basis(Vector3.BACK, -1.2))
		err.L = sk.get_bone_global_pose(rig.bone_idx["hand.L"]).origin.distance_to(l_wrist)
		# cheek weld: head tips onto the stock when shouldered
		var ih: int = rig.bone_idx["head"]
		var r := _smooth(ready_k) * e
		sk.set_bone_pose_rotation(ih, sk.get_bone_pose_rotation(ih) * Quaternion(Vector3.BACK, -0.16 * r) * Quaternion(Vector3.RIGHT, 0.08 * r))
		if record:
			_record(sk, g)

	## test instrumentation: what is actually rendered this frame (interpolated skeleton and rifle node)
	var record := false
	var _l_in_gun := Vector3.ZERO
	var _tw_prev := 0.0
	var dbg := {}
	func _record(sk: Skeleton3D, g: Transform3D) -> void:
		var skw := sk.get_global_transform_interpolated()
		# the rifle as drawn: the weapon socket bone (the skinned meshes follow it)
		var wb := sk.get_bone_global_pose(rig.bone_idx["weapon"])
		var gw := skw * wb
		var hr := sk.get_bone_global_pose(rig.bone_idx["hand.R"])
		var hl := sk.get_bone_global_pose(rig.bone_idx["hand.L"]).origin
		var cb := skw.basis * sk.get_bone_global_pose(rig.bone_idx["chest"]).basis
		# where the drawn rifle puts the grips vs where the drawn hands are
		dbg = {"sepR": (skw * hr.origin).distance_to(gw * HAND_R_IN_GUN.origin), "sepL": (skw * hl).distance_to(gw * _l_in_gun) if reload_t < 0.0 else 0.0,
			"errR": err.R, "errL": err.L, "legs": atan2(skw.basis.z.x, skw.basis.z.z), "chest": atan2(cb.z.x, cb.z.z),
			"gun": gw.basis.z.normalized(), "fL": skw * sk.get_bone_global_pose(rig.bone_idx["foot.L"]).origin,
			"fR": skw * sk.get_bone_global_pose(rig.bone_idx["foot.R"]).origin, "us": Time.get_ticks_usec(), "n": int(dbg.get("n", 0)) + 1, "dt": get_process_delta_time(),
			"lkL": bool(rig.foot_lock._st[0].get("locked", false)), "lkR": bool(rig.foot_lock._st[1].get("locked", false)), "en": rig.foot_lock._en, "ldir": rig.loco_dir, "root": skw.origin}
