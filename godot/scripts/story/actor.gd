class_name StoryActor
extends Node3D
## A character staged by a story cinematic (the mother, the toddler): the same sculpted, skinned rig and
## animation tree as everyone else, driven by the cinematic instead of an AI.
##   walk_to(p, speed)   walk (or run) there, turning on the way, the gait matched to the speed
##   act(name)           any rig action ("cry", "plead", "flail", "ride", ...); "" back to locomotion
##   carry(node, off)    held by something (the monster's fist, the engineer's shoulders): follows `node`
##                       at `off` in its frame; `spin` adds a tumble (the slow-motion fall)
## Toddler: a child's proportions from the adult skeleton: the rig scaled down, the limbs shortened
## (the sculpt already has the big head and round build), and the club kit swappable on the fly.

## the shirt print for each toddler kit: the recreated 2026-27 home shirts; a licensed official atlas
## (same layout, see tools/gen_story_art.py) dropped in at assets/kits/<club>_kit.png replaces it
const KITS := {"toddler_ahli": "res://assets/characters/kits/ahli_2627.png", "toddler_nassr": "res://assets/characters/kits/nassr_2627.png"}
const KIT_ART := "res://assets/kits/%s_kit.png"
## the trims (drawn per pixel by the character shader): from the same 2026-27 home shirts
const KIT_TRIMS := {
	"toddler_ahli": {"sleeve": "#f7f7f4", "stripe": "#0e7a4a", "collar": "#f7f7f4", "collar_line": "#0b5e3a", "cuff": "#0e7a4a", "cuff_line": "#f7f7f4"},
	"toddler_nassr": {"sleeve": "#f4cf1f", "stripe": "#14234d", "collar": "#14234d", "collar_line": "#d9b21c", "cuff": "#14234d", "cuff_line": "#d9b21c"},
}

var rig: HumanRig
var variant := ""
var yaw := 0.0
var target = null           # Vector3 to walk to
var speed := 1.3
var action := ""
var holder: Node3D = null
var hold_off := Transform3D.IDENTITY
var spin := Vector3.ZERO    # rad/s while airborne (thrown)
var vel := Vector3.ZERO     # m/s while airborne
var airborne := false
var head_first := false     # while thrown: the head leads along the flight path
var hang: Node3D = null     # held up by the collar: hangs `hang_drop` below this node, swinging
var hang_drop := 0.85
var frozen := false         # held exactly as it is (the impact frame's head-down pose)
var squash := 0.0           # 1 = squashed flat on landing, springs back (cartoon)
var impact := {}            # the cinematic's record of the head-contact frame (tests read it)
var _t := 0.0
var child := false
var child_scale := CHILD_SCALE   # schoolchildren are a little bigger than the toddler
var posed := false          # staged by hand: the cinematic sets the transform, the actor only animates
var _cur := 0.0

static func make(parent: Node, v: String, at: Vector3, face: float, is_child := false, scale := CHILD_SCALE) -> StoryActor:
	var a := StoryActor.new()
	a.variant = v
	a.child = is_child
	a.child_scale = scale
	a.name = "Actor_" + v
	parent.add_child(a)
	a.global_position = at
	a.yaw = face
	a.rotation.y = face
	return a

func _ready() -> void:
	rig = HumanRig.new(variant, variant)
	add_child(rig)
	if child:
		_make_child()

## child proportions: 0.52 scale, legs at 72 % and arms at 82 % of the adult bone lengths; the body is
## lowered by what the legs lost so the feet stay on the ground
const CHILD_SCALE := 0.52
const CHILD_LEG := 0.72
const CHILD_ARM := 0.82
func _make_child() -> void:
	rig.scale = Vector3.ONE * child_scale
	rig.anim_lod = false
	var sk := rig.skel
	for b in ["shin.L", "shin.R", "foot.L", "foot.R"]:
		var i := sk.find_bone(b)
		sk.set_bone_pose_position(i, sk.get_bone_rest(i).origin * CHILD_LEG)
	for b in ["forearm.L", "forearm.R", "hand.L", "hand.R"]:
		var i := sk.find_bone(b)
		sk.set_bone_pose_position(i, sk.get_bone_rest(i).origin * CHILD_ARM)
	rig.position.y = -(0.44 + 0.42) * (1.0 - CHILD_LEG) * child_scale
	if rig.foot_lock:
		rig.foot_lock.active = false
	_kit_for(variant)

## swap the toddler's kit (a second sculpt of the same child): mesh, and the crest art if it was dropped in
var kit_frame := -1         # the process frame the kit last changed on (tests compare it with impact.frame)
func set_kit(v: String) -> void:
	kit_frame = Engine.get_process_frames()
	variant = v
	rig.variant = v
	rig.mesh_i.mesh = HumanRig.variant_mesh(v)
	_kit_for(v)

static var _kit_cache := {}
func _kit_for(v: String) -> void:
	if not KITS.has(v):
		rig.set_kit_texture(null)
		return
	if not _kit_cache.has(v):
		var lic := KIT_ART % v.trim_prefix("toddler_")
		_kit_cache[v] = load(lic if ResourceLoader.exists(lic) else KITS[v])
	rig.set_kit_texture(_kit_cache[v], KIT_TRIMS[v])

## a plain shirt print (the schoolchildren's uniforms): the child's mesh stays, the torso takes `tex`
func dress(tex_path: String, trims: Dictionary) -> void:
	if not _kit_cache.has(tex_path):
		_kit_cache[tex_path] = load(tex_path)
	rig.set_kit_texture(_kit_cache[tex_path], trims)

## Cinematic Three's reveal: cartoon-dead. X marks over both eyes (found on the sculpt itself: the eye
## triangles carry material id 8), the tongue lolling out of the corner of the mouth and the skin gone
## pale (character.gdshader `lifeless`). No injury of any kind: a cartoon faint taken all the way.
var lifeless_parts: Array = []
func go_lifeless(k := 1.0) -> void:
	rig.body_mat.set_shader_parameter("lifeless", k)
	if not lifeless_parts.is_empty():
		for n in lifeless_parts:
			n.visible = k > 0.0
		return
	var eyes := eye_centres(rig)
	var head_rest: Vector3 = rig.world_pos["head"]
	var ink := U.mat(Color("#060607"), 0.7)
	for e in eyes:
		var x := Node3D.new()
		x.position = e.c - head_rest + Vector3(0, 0, 0.012)
		rig.head_att.add_child(x)
		var sz: float = clampf(e.w * 2.1, 0.03, 0.08)
		for a in [0.785, -0.785]:
			var bar := U.mesh_node(U.box(sz, sz * 0.26, 0.008), ink, Vector3.ZERO, x, false)
			bar.rotation.z = a
		lifeless_parts.append(x)
	# the tongue: out of the corner of the mouth and hanging over the beard
	var mouth := Vector3(0.0, -0.075, 0.1)
	if eyes.size() == 2:
		mouth = (eyes[0].c + eyes[1].c) * 0.5 - head_rest + Vector3(0.016, -0.088, 0.006)
	var t := Node3D.new()
	t.position = mouth
	t.rotation = Vector3(-0.45, 0.0, -0.3)
	rig.head_att.add_child(t)
	var tm := U.mat(Color("#ef6a86"), 0.4)
	var tongue := U.mesh_node(U.capsule(0.017, 0.075), tm, Vector3(0, -0.03, 0.0), t, false)
	tongue.scale = Vector3(1.3, 1.0, 0.5)
	var groove := U.mesh_node(U.box(0.003, 0.05, 0.004), U.mat(Color("#c04a62"), 0.5), Vector3(0, -0.032, 0.0085), t, false)
	groove.scale = Vector3.ONE
	lifeless_parts.append(t)

## the point between the eyes, in the world (follows the head)
var _eyes_mid = null
func face_point() -> Vector3:
	if _eyes_mid == null:
		var e := eye_centres(rig)
		_eyes_mid = (e[0].c + e[1].c) * 0.5 if e.size() == 2 else rig.world_pos["head"] + Vector3(0, 0.13, 0.09)
	return rig.head_att.global_transform * (_eyes_mid - rig.world_pos["head"])

## the two eye centres (sculpt rest pose, rig space) with their widths, left (+x) first
static func eye_centres(r: HumanRig) -> Array:
	var arr: Array = r.mesh_i.mesh.surface_get_arrays(0)
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var uvs: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
	var side := {1.0: [], -1.0: []}
	for i in vs.size():
		if absf(uvs[i].y * 10.0 - 8.0) < 0.3:
			side[1.0 if vs[i].x >= 0.0 else -1.0].append(vs[i])
	var out := []
	for sd in [1.0, -1.0]:
		var pts: Array = side[sd]
		if pts.is_empty():
			continue
		var lo := Vector3(INF, INF, INF)
		var hi := -lo
		var front := -INF
		for v in pts:
			lo = lo.min(v)
			hi = hi.max(v)
			front = maxf(front, v.z)
		var c := (lo + hi) * 0.5
		c.z = front
		out.append({"c": c, "w": hi.x - lo.x})
	return out

func walk_to(p: Vector3, spd := 1.3) -> void:
	target = p
	speed = spd

func act(name: String) -> void:
	action = name

func carry(node: Node3D, off := Transform3D.IDENTITY) -> void:
	hang = null
	frozen = false
	holder = node
	hold_off = off
	airborne = false

func release() -> void:
	holder = null

## thrown: ballistic from where it is now, tumbling at `spin`
func throw(v: Vector3, sp: Vector3) -> void:
	holder = null
	hang = null
	frozen = false
	airborne = true
	vel = v
	spin = sp

func arrived() -> bool:
	return target == null

func _process(dt: float) -> void:
	_t += dt
	if child and squash > 0.0:
		squash = maxf(0.0, squash - dt * 6.0)
		var w := sin(squash * PI * 1.5) * squash
		rig.scale = Vector3(1.0 + 0.22 * w, 1.0 - 0.3 * w, 1.0 + 0.22 * w) * child_scale
	if frozen:
		rig.set_locomotion(0.0, 0.0, 1.0, dt)
		rig.set_action(action, dt)
		return
	if posed:
		rig.set_locomotion(0.0, 0.0, 0.0, dt)
		rig.set_action(action, dt)
		return
	if hang != null and is_instance_valid(hang):
		var sw := sin(_t * 5.5) * 0.18
		global_position = hang.global_position - Vector3(0, hang_drop, 0) * cos(sw) + Vector3(cos(yaw), 0, -sin(yaw)) * sin(sw) * hang_drop
		rotation = Vector3(0, yaw, sw)
		rig.set_locomotion(0.0, 0.0, 1.0, dt)
		rig.set_action(action, dt)
		return
	if holder != null:
		if not is_instance_valid(holder):
			holder = null
		else:
			global_transform = holder.global_transform.orthonormalized() * hold_off
			yaw = rotation.y
			rig.set_locomotion(0.0, 0.0, 0.0, dt)
			rig.set_action(action, dt)
			return
	if airborne:
		vel.y -= 9.8 * dt
		global_position += vel * dt
		if head_first and vel.length() > 0.5:
			# head along the velocity, belly down, plus a slow comic roll
			var up := vel.normalized()
			var side := up.cross(Vector3.UP)
			if side.length() < 0.01:
				side = Vector3.RIGHT
			side = side.normalized()
			var fwd := side.cross(up).normalized()
			basis = Basis(side, up, fwd).rotated(up, _t * spin.y)
		else:
			rotation += spin * dt
		rig.set_locomotion(0.0, 0.0, 1.0, dt)
		rig.set_action(action, dt)
		return
	var want := 0.0
	var turn := 0.0
	if target != null:
		var to: Vector3 = target - global_position
		to.y = 0.0
		var d := to.length()
		if d < 0.08:
			target = null
		else:
			var want_yaw := atan2(to.x, to.z)
			var dy := U.ang_diff(yaw, want_yaw)
			yaw += clampf(dy, -dt * 7.0, dt * 7.0)
			turn = dy
			want = speed * clampf(d / 0.6, 0.25, 1.0)
	_cur = move_toward(_cur, want, dt * 6.0)
	if _cur > 0.0 and target != null:
		var fwd := Vector3(sin(yaw), 0, cos(yaw))
		global_position += fwd * _cur * dt
		var g: float = Game.world.ground_height(global_position.x, global_position.z)
		global_position.y = g
	rotation = Vector3(0, yaw, 0)
	rig.set_locomotion(_cur / (child_scale if child else 1.0), turn, 0.0, dt)
	rig.set_action(action if target == null else "", dt)
