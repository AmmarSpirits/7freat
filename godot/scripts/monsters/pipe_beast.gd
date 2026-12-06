class_name PipeBeast
extends Node3D
## "أبو مواسير" — Abu Mawasir, a living knot of municipal water pipes that climbs out of a flooded excavation.
## Built procedurally from real plumbing parts: a gate-valve head with a red hand wheel and two pressure-gauge
## eyes, a flanged-pipe mouth, a valve-body chest, PVC and cast-iron limbs joined by elbow fittings, union nuts
## and bolted flanges, rubber hoses, and broken stubs on its back that leak water.
##
## AI: hidden → emerge (out of the pit) → idle / chase → attack (strike, pressure blast, scalding leak puddles)
## with stagger every 60 damage, retreat underground when the player leaves (re-emerges when they come back),
## and a collapse death that sinks into the excavation. Every attack is telegraphed on the ground (Telegraph)
## and by sound (hiss / groan / telegraph sting) before it lands.

const MAX_HP := 260.0
const STAGGER_EVERY := 60.0
const REWARD_MONEY := 400
const REWARD_XP := 150
const SPEED := 2.6
const NAME_AR := "أبو مواسير"
const NAME_EN := "Abu Mawasir"

var site
var home: Vector3            # pit floor point it climbs out of / sinks back into
var hp := MAX_HP
var state := "hidden"
var st_t := 0.0
var dead := false
var gone := false
var retreats := 0
var yaw := 0.0
var ph := 0.0
var _stag_acc := 0.0
var _cd := {"strike": 1.0, "blast": 4.0, "puddle": 7.0}
var _atk := ""
var _atk_dir := Vector3.FORWARD
var _atk_at := Vector3.ZERO
var _hit_done := false
var _tele: Array = []
var _snd_t := 2.0
var _step_t := 0.0
var _far_t := 0.0
var _flinch := 0.0
var _jet_t := 0.0
var puddles: Array = []      # {"node", "p", "t", "tick"}
var _pending_puddles: Array = []
var awake_r := 18.0
var damage_taken := 0.0
## Story cinematics drive it as a puppet: no AI, no rewards; `pose` overrides the animation targets
## (arm_l / arm_r / fore_l / fore_r / spr_l / spr_r / spine / neck / jaw / wheel_spd / needle / head_y /
## hip_y / moving) while state is "cine"; shots still flinch it and a kill plays the full collapse.
var puppet := false
var pose := {}

var P := {}                  # parts
var M := {}                  # materials
var leaks: Array = []
var jet: MeshInstance3D
var steam: CPUParticles3D
var _death_v := {}

# ------------------------------------------------------------------ build
static var _rust_tex: ImageTexture

static func _rust() -> ImageTexture:
	if _rust_tex:
		return _rust_tex
	var n := 128
	var img := Image.create(n, n, false, Image.FORMAT_RGB8)
	var a := FastNoiseLite.new()
	a.frequency = 0.035
	a.fractal_octaves = 4
	var b := FastNoiseLite.new()
	b.frequency = 0.2
	b.seed = 7
	for y in n:
		for x in n:
			var r := clampf(a.get_noise_2d(x, y) * 1.4 + 0.25 + b.get_noise_2d(x, y) * 0.3, 0, 1)
			var iron := Color(0.30, 0.28, 0.27)
			var rust := Color(0.50, 0.24, 0.10).lerp(Color(0.66, 0.38, 0.16), clampf(b.get_noise_2d(y, x) + 0.5, 0, 1))
			img.set_pixel(x, y, iron.lerp(rust, smoothstep(0.35, 0.75, r)))
	img.generate_mipmaps()
	_rust_tex = ImageTexture.create_from_image(img)
	return _rust_tex

func _mats() -> void:
	var iron := StandardMaterial3D.new()
	iron.albedo_texture = _rust()
	iron.uv1_triplanar = true
	iron.uv1_scale = Vector3(1.6, 1.6, 1.6)
	iron.metallic = 0.55
	iron.roughness = 0.62
	iron.rim_enabled = true
	iron.rim = 0.25
	var pvc := U.mat(Color("#2d69a8"), 0.38)
	pvc.clearcoat_enabled = true
	pvc.clearcoat = 0.6
	pvc.clearcoat_roughness = 0.2
	var pvc_dirty := pvc.duplicate()
	pvc_dirty.albedo_color = Color("#3a6390")
	M = {"iron": iron, "pvc": pvc, "pvc2": pvc_dirty, "brass": U.mat(Color("#b38a3c"), 0.32, 0.9),
		"red": U.mat(Color("#a8231a"), 0.45, 0.2), "rubber": U.mat(Color("#18181a"), 0.75),
		"face": U.emissive(Color("#f4eedc"), 1.4), "needle": U.emissive(Color("#ff2a10"), 3.0),
		"dark": U.mat(Color("#0b0c0d"), 0.9), "water": _water_mat()}

func _water_mat() -> StandardMaterial3D:
	var w := StandardMaterial3D.new()
	w.albedo_color = Color(0.55, 0.68, 0.78, 0.55)
	w.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	w.roughness = 0.04
	w.metallic = 0.2
	w.cull_mode = BaseMaterial3D.CULL_DISABLED
	return w

static func _piv(p: Node3D, pos: Vector3) -> Node3D:
	var g := Node3D.new()
	g.position = pos
	p.add_child(g)
	return g

func _m(p: Node3D, mesh: Mesh, mat: String, pos := Vector3.ZERO, rot := Vector3.ZERO, sc := Vector3.ONE) -> MeshInstance3D:
	var mi := U.mesh_node(mesh, M[mat], pos, p)
	mi.rotation = rot
	mi.scale = sc
	return mi

## a straight pipe from y0 down to y1 (local -Y), with flanges and bolt heads at both ends
func _pipe(p: Node3D, r: float, length: float, mat: String, flange := true, axis := Vector3.DOWN) -> void:
	var b := Basis.IDENTITY if axis == Vector3.UP or axis == Vector3.DOWN else Basis(Quaternion(Vector3.UP, axis.normalized()))
	var c := _m(p, U.cyl(r, r, length, 14), mat, axis * length * 0.5)
	c.basis = b
	if flange:
		for e in [0.04, length - 0.04]:
			var f := _m(p, U.cyl(r * 1.35, r * 1.35, 0.07, 16), "iron", axis * e)
			f.basis = b
			if axis == Vector3.DOWN or axis == Vector3.UP:
				for k in 6:
					var a := TAU * k / 6.0
					_m(p, U.cyl(0.022, 0.022, 0.1, 6), "brass", axis * e + Vector3(cos(a) * r * 1.18, 0, sin(a) * r * 1.18))

## tube along a Catmull-Rom curve through pts (hoses)
func _hose(p: Node3D, pts: Array, r: float, mat := "rubber") -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var path := []
	for i in pts.size() - 1:
		var p0: Vector3 = pts[maxi(i - 1, 0)]
		var p1: Vector3 = pts[i]
		var p2: Vector3 = pts[i + 1]
		var p3: Vector3 = pts[mini(i + 2, pts.size() - 1)]
		for k in 8:
			var t := k / 8.0
			path.append(0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t + (-p0 + 3 * p1 - 3 * p2 + p3) * t * t * t))
	path.append(pts[-1])
	var seg := 8
	var rings := []
	for i in path.size():
		var tg: Vector3 = (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]).normalized()
		var n := tg.cross(Vector3.UP if absf(tg.y) < 0.95 else Vector3.RIGHT).normalized()
		var bn := tg.cross(n).normalized()
		var ring := []
		for k in seg:
			var a := TAU * k / seg
			var d := n * cos(a) + bn * sin(a)
			ring.append([path[i] + d * r, d])
		rings.append(ring)
	for i in rings.size() - 1:
		for k in seg:
			var a: Array = rings[i][k]
			var b: Array = rings[i][(k + 1) % seg]
			var c: Array = rings[i + 1][(k + 1) % seg]
			var d: Array = rings[i + 1][k]
			for v in [a, c, b, a, d, c]:
				st.set_normal(v[1])
				st.add_vertex(v[0])
	_m(p, st.commit(), mat)

func _gauge(p: Node3D, pos: Vector3, r: float) -> Node3D:
	var g := _piv(p, pos)
	_m(g, U.cyl(r, r, 0.05, 18), "brass", Vector3.ZERO, Vector3(PI / 2, 0, 0))
	_m(g, U.cyl(r * 0.86, r * 0.86, 0.012, 18), "face", Vector3(0, 0, 0.026), Vector3(PI / 2, 0, 0))
	for k in 7:      # dial ticks
		var a := lerpf(-2.3, 2.3, k / 6.0)
		_m(g, U.box(0.006, r * 0.16, 0.004), "dark", Vector3(sin(a) * r * 0.66, cos(a) * r * 0.66, 0.034), Vector3(0, 0, -a))
	var nd := _piv(g, Vector3(0, 0, 0.036))
	_m(nd, U.box(0.012, r * 0.72, 0.006), "needle", Vector3(0, r * 0.3, 0))
	_m(g, U.cyl(0.03, 0.03, 0.08, 8), "brass", Vector3(0, -r - 0.03, 0))    # stem into the body
	var l := OmniLight3D.new()
	l.light_color = Color("#ff6a3a")
	l.omni_range = 1.6
	l.light_energy = 0.4
	l.position = Vector3(0, 0, 0.1)
	g.add_child(l)
	g.set_meta("needle", nd)
	return g

func _leak(p: Node3D, pos: Vector3, dir: Vector3, amount := 18) -> CPUParticles3D:
	var e := CPUParticles3D.new()
	e.position = pos
	e.amount = amount
	e.lifetime = 0.9
	e.local_coords = false
	e.direction = dir
	e.spread = 18.0
	e.initial_velocity_min = 0.6
	e.initial_velocity_max = 1.8
	e.gravity = Vector3(0, -9.8, 0)
	e.scale_amount_min = 0.5
	e.scale_amount_max = 1.2
	var q := SphereMesh.new()
	q.radius = 0.022
	q.height = 0.05
	q.radial_segments = 6
	q.rings = 3
	e.mesh = q
	e.material_override = M.water
	p.add_child(e)
	leaks.append(e)
	return e

func build() -> void:
	_mats()
	var body := _piv(self, Vector3.ZERO)
	var hips := _piv(body, Vector3(0, 1.05, -0.15))
	# pelvis: a tee across the hips
	var tee := _piv(hips, Vector3(-0.39, 0, 0))
	_pipe(tee, 0.2, 0.78, "iron", true, Vector3.RIGHT)
	_m(hips, U.sphere(0.26, 14, 8), "iron", Vector3.ZERO, Vector3.ZERO, Vector3(1.1, 0.9, 1.0))
	var spine := _piv(hips, Vector3(0, 0.08, 0))
	spine.rotation.x = 0.6
	_pipe(spine, 0.3, 0.86, "pvc", true, Vector3.UP)
	for y in [0.3, 0.55]:   # repair clamps
		_m(spine, U.cyl(0.33, 0.33, 0.06, 16), "iron", Vector3(0, y, 0))
	var chest := _piv(spine, Vector3(0, 0.86, 0))
	_m(chest, U.sphere(0.5, 18, 12), "iron", Vector3(0, 0.26, 0.02), Vector3.ZERO, Vector3(1.3, 0.92, 1.0))
	# gate-valve chest plate with a big pressure gauge
	_m(chest, U.box(0.62, 0.42, 0.14), "iron", Vector3(0, 0.28, 0.43), Vector3(-0.15, 0, 0))
	for x in [-0.25, 0.25]:
		for y in [0.12, 0.44]:
			_m(chest, U.cyl(0.026, 0.026, 0.05, 6), "brass", Vector3(x, y, 0.5), Vector3(PI / 2 - 0.15, 0, 0))
	var cg := _gauge(chest, Vector3(0, 0.3, 0.52), 0.14)
	cg.rotation.x = -0.15
	# broken stubs on the back, leaking
	for s in [[-0.3, 0.32, 0.55, -0.4], [0.24, 0.46, 0.75, 0.3], [0.02, 0.6, 0.45, 0.0]]:
		var stub := _piv(chest, Vector3(s[0], s[1], -0.38))
		stub.rotation = Vector3(-0.9, s[3], 0)
		_pipe(stub, 0.1, s[2], "iron" if s[3] != 0.0 else "pvc2", false, Vector3.UP)
		_m(stub, U.cyl(0.13, 0.13, 0.06, 12), "iron", Vector3(0, 0.08, 0))
		# jagged broken end
		for k in 5:
			var a := TAU * k / 5.0
			_m(stub, U.box(0.05, 0.09 + 0.05 * (k % 2), 0.02), "iron" if s[3] != 0.0 else "pvc2", Vector3(cos(a) * 0.09, s[2] + 0.03, sin(a) * 0.09), Vector3(0, -a, 0))
		_leak(stub, Vector3(0, s[2], 0), Vector3(0, 1, 0), 14)
	# hoses from the back stubs over the shoulders
	_hose(chest, [Vector3(-0.3, 0.55, -0.62), Vector3(-0.55, 0.75, -0.45), Vector3(-0.75, 0.6, -0.1), Vector3(-0.68, 0.35, 0.08)], 0.05)
	_hose(chest, [Vector3(0.25, 0.7, -0.7), Vector3(0.6, 0.8, -0.4), Vector3(0.8, 0.55, -0.05), Vector3(0.7, 0.3, 0.1)], 0.045, "rubber")
	# neck and the gate-valve head
	var neck := _piv(chest, Vector3(0, 0.66, 0.18))
	neck.rotation.x = -0.45
	_pipe(neck, 0.13, 0.26, "iron", false, Vector3.UP)
	_m(neck, U.cyl(0.18, 0.18, 0.08, 6), "brass", Vector3(0, 0.16, 0))       # hex union nut
	var head := _piv(neck, Vector3(0, 0.3, 0.06))
	_m(head, U.box(0.58, 0.42, 0.5), "iron", Vector3(0, 0.1, 0.05))
	_m(head, U.cyl(0.3, 0.3, 0.5, 16), "iron", Vector3(0, 0.1, 0.05), Vector3(0, 0, PI / 2))    # valve body barrel
	for x in [-0.31, 0.31]:
		_m(head, U.cyl(0.36, 0.36, 0.06, 18), "iron", Vector3(x, 0.1, 0.05), Vector3(0, 0, PI / 2))
		for k in 8:
			var a := TAU * k / 8.0
			_m(head, U.cyl(0.025, 0.025, 0.09, 6), "brass", Vector3(x, 0.1 + cos(a) * 0.3, 0.05 + sin(a) * 0.3), Vector3(0, 0, PI / 2))
	_m(head, U.cyl(0.16, 0.2, 0.26, 12), "iron", Vector3(0, 0.42, 0.02))      # bonnet
	_m(head, U.cyl(0.03, 0.03, 0.3, 8), "brass", Vector3(0, 0.62, 0.02))       # stem
	var wheel := _piv(head, Vector3(0, 0.74, 0.02))
	var tor := TorusMesh.new()
	tor.inner_radius = 0.2
	tor.outer_radius = 0.25
	tor.rings = 24
	tor.ring_segments = 8
	_m(wheel, tor, "red")
	for k in 4:
		_m(wheel, U.box(0.42, 0.03, 0.035), "red", Vector3.ZERO, Vector3(0, TAU * k / 8.0, 0))
	_m(wheel, U.cyl(0.05, 0.05, 0.06, 8), "red")
	var eyes := []
	for x in [-0.15, 0.15]:
		eyes.append(_gauge(head, Vector3(x, 0.18, 0.31), 0.1))
	# flanged-pipe mouth with a hinged lower flange (jaw)
	var mouth := _piv(head, Vector3(0, -0.08, 0.3))
	_m(mouth, U.cyl(0.13, 0.13, 0.22, 14), "pvc", Vector3(0, 0, 0.06), Vector3(PI / 2, 0, 0))
	_m(mouth, U.cyl(0.2, 0.2, 0.05, 16), "iron", Vector3(0, 0, 0.17), Vector3(PI / 2, 0, 0))
	_m(mouth, U.cyl(0.1, 0.1, 0.01, 12), "dark", Vector3(0, 0, 0.2), Vector3(PI / 2, 0, 0))
	var jaw := _piv(head, Vector3(0, -0.2, 0.2))
	_m(jaw, U.box(0.36, 0.06, 0.3), "iron", Vector3(0, -0.02, 0.1))
	for k in 5:
		_m(jaw, U.box(0.035, 0.07, 0.02), "brass", Vector3(-0.14 + k * 0.07, 0.04, 0.24))     # bolt "teeth"
	_leak(mouth, Vector3(0, -0.05, 0.2), Vector3(0, -0.4, 1), 16)
	# arms: shoulder elbow fittings, PVC upper arm, union, iron forearm with a coiled hose, flange fists
	var arm := func(s: float) -> Dictionary:
		var sh := _piv(chest, Vector3(s * 0.64, 0.4, 0.02))
		_m(sh, U.sphere(0.22, 14, 8), "iron")
		_m(sh, U.cyl(0.26, 0.26, 0.06, 16), "iron", Vector3(s * 0.12, 0, 0), Vector3(0, 0, PI / 2))
		_pipe(sh, 0.13, 0.85, "pvc2" if s < 0 else "pvc", true)
		var el := _piv(sh, Vector3(0, -0.85, 0))
		_m(el, U.sphere(0.17, 12, 8), "iron")
		_m(el, U.cyl(0.2, 0.2, 0.12, 6), "brass", Vector3(0, -0.12, 0))     # hex union
		_pipe(el, 0.16, 0.95, "iron", true)
		var coil := []
		for k in 22:
			var a := k * 0.85
			coil.append(Vector3(cos(a) * 0.2, -0.18 - k * 0.032, sin(a) * 0.2))
		_hose(el, coil, 0.028)
		var hand := _piv(el, Vector3(0, -0.95, 0))
		_m(hand, U.cyl(0.27, 0.27, 0.09, 18), "iron", Vector3(0, -0.04, 0))
		for k in 8:
			var a := TAU * k / 8.0
			_m(hand, U.cyl(0.024, 0.024, 0.12, 6), "brass", Vector3(cos(a) * 0.22, -0.04, sin(a) * 0.22))
		var fingers := []
		for k in 3:
			var f := _piv(hand, Vector3((k - 1) * 0.13, -0.08, 0.06))
			_m(f, U.cyl(0.055, 0.055, 0.2, 8), "iron", Vector3(0, -0.1, 0))
			_m(f, U.cyl(0.07, 0.07, 0.05, 6), "brass", Vector3(0, -0.21, 0))     # end caps
			f.rotation.x = 0.3
			fingers.append(f)
		return {"sh": sh, "el": el, "hand": hand, "fingers": fingers}
	var leg := func(s: float) -> Dictionary:
		var th := _piv(hips, Vector3(s * 0.34, -0.06, 0))
		_m(th, U.sphere(0.17, 12, 8), "iron")
		_pipe(th, 0.15, 0.55, "iron", true)
		var kn := _piv(th, Vector3(0, -0.55, 0))
		_m(kn, U.cyl(0.19, 0.19, 0.12, 6), "brass")
		_pipe(kn, 0.14, 0.42, "pvc", true)
		var ft := _piv(kn, Vector3(0, -0.44, 0))
		_m(ft, U.box(0.34, 0.12, 0.46), "iron", Vector3(0, -0.02, 0.08))      # valve-box foot
		_m(ft, U.box(0.3, 0.02, 0.4), "brass", Vector3(0, 0.05, 0.08))
		return {"th": th, "kn": kn, "ft": ft}
	P = {"body": body, "hips": hips, "spine": spine, "chest": chest, "neck": neck, "head": head, "wheel": wheel, "jaw": jaw,
		"mouth": mouth, "eyes": eyes, "cg": cg, "aL": arm.call(1.0), "aR": arm.call(-1.0), "lL": leg.call(1.0), "lR": leg.call(-1.0)}
	# pressure jet (blast attack) and steam (telegraph)
	jet = MeshInstance3D.new()
	jet.mesh = U.cyl(0.55, 0.12, 1.0, 14)
	var jm := StandardMaterial3D.new()
	jm.albedo_color = Color(0.85, 0.93, 1.0, 0.55)
	jm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	jm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	jm.cull_mode = BaseMaterial3D.CULL_DISABLED
	jm.albedo_texture = U.tex("glow")
	jet.material_override = jm
	jet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	jet.visible = false
	add_child(jet)
	steam = CPUParticles3D.new()
	steam.amount = 40
	steam.lifetime = 0.8
	steam.emitting = false
	steam.local_coords = false
	steam.direction = Vector3(0, 0, 1)
	steam.spread = 25
	steam.initial_velocity_min = 1.5
	steam.initial_velocity_max = 3.5
	steam.gravity = Vector3(0, 1.2, 0)
	steam.scale_amount_min = 1.0
	steam.scale_amount_max = 2.6
	var sq := QuadMesh.new()
	sq.size = Vector2(0.25, 0.25)
	steam.mesh = sq
	var sm := StandardMaterial3D.new()
	sm.albedo_texture = U.tex("glow")
	sm.albedo_color = Color(0.92, 0.95, 1.0, 0.45)
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	steam.material_override = sm
	P.mouth.add_child(steam)
	steam.position = Vector3(0, 0, 0.22)

static func create(parent: Node3D, s, pit_floor: Vector3) -> PipeBeast:
	var b := PipeBeast.new()
	b.name = "PipeBeast"
	parent.add_child(b)
	b.site = s
	b.home = pit_floor
	b.build()
	b.global_position = pit_floor + Vector3(0, -3.2, 0)
	b.visible = false
	return b

# ------------------------------------------------------------------ helpers
func _player() -> Player:
	return Game.player

func _pl_pos() -> Vector3:
	var p := _player()
	return Game.truck.global_position if p.in_vehicle else p.global_position

func _st(s: String) -> void:
	state = s
	st_t = 0.0

func _clear_tele() -> void:
	for t in _tele:
		if is_instance_valid(t):
			t.queue_free()
	_tele.clear()

func _blocked(p: Vector3, r: float) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	var sph := SphereShape3D.new()
	sph.radius = r
	q.shape = sph
	q.collision_mask = 1
	q.transform = Transform3D(Basis.IDENTITY, Vector3(p.x, maxf(p.y, 0.0) + 1.4, p.z))
	return not get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()

func _move_towards(t: Vector3, spd: float, dt: float) -> float:
	var p := global_position
	var d := Vector2(t.x - p.x, t.z - p.z)
	var L := d.length()
	if L < 0.05:
		return L
	var stp := minf(L, spd * dt)
	var n := Vector3(p.x + d.x / L * stp, p.y, p.z + d.y / L * stp)
	if not _blocked(n, 0.7):
		p = n
	elif not _blocked(Vector3(n.x, p.y, p.z), 0.7):
		p.x = n.x
	elif not _blocked(Vector3(p.x, p.y, n.z), 0.7):
		p.z = n.z
	global_position = p
	yaw += U.ang_diff(yaw, atan2(d.x, d.y)) * minf(1.0, dt * 5)
	return L

func _face(t: Vector3, dt: float, rate := 6.0) -> void:
	yaw += U.ang_diff(yaw, atan2(t.x - global_position.x, t.z - global_position.z)) * minf(1.0, dt * rate)

func _fwd() -> Vector3:
	return Vector3(sin(yaw), 0, cos(yaw))

func alive_visible() -> bool:
	return visible and not dead and state not in ["hidden", "emerge_wait"]

# ------------------------------------------------------------------ combat interface
## ray vs. hit volumes: {"t", "zone"} or {}
func ray_hit(o: Vector3, d: Vector3, max_t: float) -> Dictionary:
	if not visible or dead or state == "hidden":
		return {}
	var vols := [[P.head, Vector3(0, 0.15, 0.05), 0.42, "weak"], [P.chest, Vector3(0, 0.26, 0.02), 0.62, "body"], [P.hips, Vector3.ZERO, 0.42, "body"]]
	for a in ["aL", "aR"]:
		vols.append([P[a].sh, Vector3(0, -0.42, 0), 0.2, "body"])
		vols.append([P[a].el, Vector3(0, -0.48, 0), 0.24, "body"])
	for l in ["lL", "lR"]:
		vols.append([P[l].kn, Vector3(0, -0.1, 0), 0.24, "body"])
	var best := {}
	for v in vols:
		var c: Vector3 = (v[0] as Node3D).global_transform * v[1]
		var t := Creatures.ray_sphere(o, d, c, v[2])
		if t >= 0.0 and t < max_t and (best.is_empty() or t < best.t):
			best = {"t": t, "zone": v[3]}
	return best

func shot(h: Dictionary, dmg: float, dir: Vector3) -> Dictionary:
	return damage(dmg, dir, h.get("zone", "body") == "weak")

func damage(dmg: float, dir: Vector3, weak := false) -> Dictionary:
	if dead:
		return {"killed": false, "dmg": 0.0}
	hp -= dmg
	damage_taken += dmg
	_flinch = minf(1.0, _flinch + 0.35)
	_stag_acc += dmg
	var at: Vector3 = P.head.global_position if weak else P.chest.global_position
	Game.fx.burst("water", at, 6)
	if puppet:
		if hp <= 0.0:
			_die(dir)
			return {"killed": true, "dmg": dmg, "sound": "imp_metal", "fx": "spark"}
		return {"killed": false, "dmg": dmg, "sound": "imp_metal", "fx": "spark"}
	if state == "hidden" or state == "submerge":
		pass
	elif hp <= 0.0:
		_die(dir)
		return {"killed": true, "dmg": dmg, "sound": "imp_metal", "fx": "spark"}
	elif _stag_acc >= STAGGER_EVERY and state != "stagger":
		_stag_acc = 0.0
		_clear_tele()
		_atk = ""
		jet.visible = false
		steam.emitting = false
		_st("stagger")
		Sfx.play("stagger", at, 1.0)
		Sfx.play("pipe_groan", at, 0.9, 1.25)
		Game.fx.burst("water", at, 24)
	elif state in ["idle", "patrol"]:
		_st("chase")
	return {"killed": false, "dmg": dmg, "sound": "imp_metal", "fx": "spark"}

func _die(dir: Vector3) -> void:
	dead = true
	hp = 0.0
	_clear_tele()
	jet.visible = false
	steam.emitting = false
	_st("die")
	Sfx.play("pipe_death", global_position + Vector3(0, 1.5, 0), 1.0)
	for e in leaks:
		e.amount = 32
		e.initial_velocity_max = 3.5
	# each limb gets its own tumble for the collapse
	for k in ["aL", "aR"]:
		_death_v[k] = Vector3(randf_range(-0.6, 0.6), 0, randf_range(0.6, 1.4) * (1 if k == "aL" else -1))
	_death_v.dir = dir
	for p in puddles:      # the leaks stop with it
		p.t = minf(p.t, 1.0)
	_pending_puddles.clear()
	if puppet:
		return
	if Game.missions:
		Game.missions.event("kill", {"c": {"type": "pipe", "boss": false}})
	Game.S.money = int(Game.S.money) + REWARD_MONEY
	var up := Game.add_xp(REWARD_XP)
	if Game.hud:
		Game.hud.toast(I18n.t("{n} destroyed — bounty +{m}, +{x} XP", {"n": I18n.t(NAME_EN), "m": U.money(REWARD_MONEY), "x": REWARD_XP}), "ok", 5)
		if up:
			Game.hud.toast(I18n.t("Level up! You are now level {n}.", {"n": Game.S.level}), "ok", 4)
	Game.changed()

# ------------------------------------------------------------------ AI
func update(dt: float) -> void:
	if gone:
		return
	if puppet:
		_puppet_update(dt)
		return
	st_t += dt
	ph += dt
	_flinch = maxf(0.0, _flinch - dt * 3.0)
	for k in _cd:
		_cd[k] -= dt
	var me := _pl_pos()
	var pl := _player()
	var to := me - global_position
	to.y = 0
	var dist := to.length()
	var can_hit := not pl.in_vehicle and not pl.dead
	var ground: float = Game.world.ground_height(global_position.x, global_position.z)
	var moving := 0.0
	_update_puddles(dt)
	match state:
		"hidden":
			visible = false
			if Vector2(me.x - home.x, me.z - home.z).length() < awake_r and not pl.in_vehicle:
				_st("emerge")
				global_position = home + Vector3(0, -3.2, 0)
				yaw = atan2(me.x - home.x, me.z - home.z)
				visible = true
				Sfx.play("pipe_burst", home + Vector3(0, 1, 0), 1.0)
				Game.fx.burst("water", home + Vector3(0, 0.3, 0), 30)
				Game.fx.burst("dust", home + Vector3(0, 0.3, 0), 16)
				if Game.cam:
					Game.cam.shake(0.5)
				if Game.hud and retreats == 0:
					Game.hud.toast(I18n.t("The pipes are moving — {n} is climbing out of the excavation!", {"n": I18n.t(NAME_EN)}), "danger", 4)
		"emerge":
			# climb out of the pit: rise through the floor, then step up onto the street
			var k := clampf(st_t / 2.4, 0.0, 1.0)
			var gy: float = Game.world.ground_height(home.x, home.z)
			global_position.y = lerpf(gy - 3.2, gy, 1.0 - pow(1.0 - k, 2.2))
			if randf() < dt * 8:
				Game.fx.burst("water", home + Vector3(randf_range(-1, 1), 0.2, randf_range(-1, 1)), 4)
			if st_t > 1.0 and st_t - dt <= 1.0:
				Sfx.play("pipe_roar", global_position + Vector3(0, 2, 0), 1.0)
			if k >= 1.0:
				_st("chase" if can_hit and dist < 26 else "idle")
		"idle":
			if can_hit and dist < 22:
				_st("chase")
		"chase":
			if not can_hit or dist > 32 or Vector2(global_position.x - home.x, global_position.z - home.z).length() > 30:
				_far_t += dt
				if _far_t > (2.5 if pl.in_vehicle else 4.0):
					_st("submerge")
			else:
				_far_t = 0.0
				_face(me, dt)
				var choice := _pick_attack(dist)
				if choice != "":
					_start_attack(choice, me)
				elif dist > 2.4:
					moving = 1.0
					_move_towards(me, SPEED * (1.0 if dist > 5 else 0.75), dt)
		"attack":
			_run_attack(dt, me, dist, can_hit)
		"stagger":
			if st_t > 1.15:
				_st("chase")
		"submerge":
			# walk back to the pit and sink into it
			var d := _move_towards(home, SPEED * 1.2, dt) if st_t < 8.0 else 0.0
			moving = 1.0 if d > 0.6 else 0.0
			if d <= 0.6:
				global_position.y -= dt * 2.0
				if randf() < dt * 10:
					Game.fx.burst("water", global_position + Vector3(0, 0.4, 0), 4)
				if global_position.y < Game.world.ground_height(home.x, home.z) - 3.2:
					_st("hidden")
					visible = false
					retreats += 1
					hp = minf(MAX_HP, hp + 40.0)     # it mends a little underground
					if Game.hud:
						Game.hud.toast(I18n.t("{n} sank back into the pipes. It will be back when you return.", {"n": I18n.t(NAME_EN)}), "info", 4)
		"die":
			if st_t > 3.0:
				global_position.y -= dt * 0.6
				if randf() < dt * 6:
					Game.fx.burst("water", global_position + Vector3(0, 0.3, 0), 3)
			if st_t > 6.0:
				gone = true
				visible = false
				for p in puddles:
					p.node.queue_free()
				puddles.clear()
	if state in ["idle", "chase", "attack", "stagger"]:
		global_position.y = U.damp(global_position.y, ground, 10, dt)
	rotation.y = yaw
	_animate(dt, moving)
	# ambient sounds and footsteps
	if visible and not dead:
		_snd_t -= dt
		if _snd_t < 0:
			_snd_t = randf_range(3.5, 7.0)
			Sfx.play("pipe_groan", global_position + Vector3(0, 1.8, 0), 0.7, randf_range(0.85, 1.1))
		if moving > 0:
			_step_t -= dt
			if _step_t < 0:
				_step_t = 0.42
				Sfx.play("pipe_step", global_position, 0.55, randf_range(0.9, 1.1))

func _puppet_update(dt: float) -> void:
	st_t += dt
	ph += dt
	_flinch = maxf(0.0, _flinch - dt * 3.0)
	if state == "die":
		if st_t > 3.0:
			global_position.y -= dt * 0.6
			if randf() < dt * 6:
				Game.fx.burst("water", global_position + Vector3(0, 0.3, 0), 3)
		if st_t > 6.0:
			gone = true
			visible = false
	rotation.y = yaw
	_animate(dt, float(pose.get("moving", 0.0)))
	if visible and not dead and float(pose.get("moving", 0.0)) > 0.0:
		_step_t -= dt
		if _step_t < 0:
			_step_t = 0.42
			Sfx.play("pipe_step", global_position, 0.55, randf_range(0.9, 1.1))

func danger(me: Vector3) -> float:
	if not alive_visible():
		return 0.0
	return clampf(1.0 - Vector2(me.x - global_position.x, me.z - global_position.z).length() / 22.0, 0.0, 1.0)

func _pick_attack(dist: float) -> String:
	if dist < 3.3 and _cd.strike <= 0:
		return "strike"
	if dist > 3.5 and dist < 10.0 and _cd.blast <= 0:
		return "blast"
	if dist < 15.0 and _cd.puddle <= 0 and dist > 2.5:
		return "puddle"
	return ""

func _start_attack(kind: String, me: Vector3) -> void:
	_atk = kind
	_hit_done = false
	_st("attack")
	_atk_dir = (me - global_position)
	_atk_dir.y = 0
	_atk_dir = _atk_dir.normalized()
	yaw = atan2(_atk_dir.x, _atk_dir.z)
	var root: Node = Game.main
	match kind:
		"strike":
			_atk_at = global_position + _atk_dir * 2.0
			_tele.append(Telegraph.disc(root, _atk_at, 2.8, 0.75))
			Sfx.play("telegraph", global_position + Vector3(0, 1.5, 0), 0.6, 1.2)
			Sfx.play("pipe_groan", global_position + Vector3(0, 1.8, 0), 0.8, 0.8)
		"blast":
			_tele.append(Telegraph.cone(root, global_position + _atk_dir * 0.6, _atk_dir, 9.5, 0.34, 1.0))
			Sfx.play("pipe_hiss", P.mouth.global_position, 0.9)
			steam.emitting = true
		"puddle":
			_pending_puddles.clear()
			var spots := [me, me + Vector3(2.6, 0, 1.2).rotated(Vector3.UP, randf() * TAU), me + Vector3(-2.4, 0, 2.0).rotated(Vector3.UP, randf() * TAU)]
			for s in spots:
				_pending_puddles.append(s)
				_tele.append(Telegraph.disc(root, s, 1.7, 1.25, Color(1.0, 0.45, 0.08)))
			Sfx.play("telegraph", global_position + Vector3(0, 1.5, 0), 0.6, 0.9)

func _run_attack(dt: float, me: Vector3, dist: float, can_hit: bool) -> void:
	var pl := _player()
	match _atk:
		"strike":
			if st_t >= 0.75 and not _hit_done:
				_hit_done = true
				_tele.clear()
				Sfx.play("pipe_clang", _atk_at, 1.0)
				Game.fx.burst("concrete", _atk_at + Vector3(0, 0.2, 0), 14)
				Game.fx.burst("dust", _atk_at + Vector3(0, 0.2, 0), 10)
				if Game.cam:
					Game.cam.shake(0.35 * clampf(1.0 - dist / 15.0, 0.2, 1.0))
				if can_hit and Vector2(me.x - _atk_at.x, me.z - _atk_at.z).length() < 2.8 and absf(me.y - _atk_at.y) < 2.0:
					pl.hurt(22.0, _atk_at, "monster")
					pl.knock = (me - _atk_at).normalized() * 7.0
			if st_t > 1.55:
				_cd.strike = 2.0
				_st("chase")
		"blast":
			# turn slightly towards the player during the first half only (readable, dodgeable)
			if st_t >= 1.0 and not _hit_done:
				_hit_done = true
				_tele.clear()
				steam.emitting = false
				_jet_t = 0.55
				Sfx.play("pipe_blast", P.mouth.global_position, 1.0)
				if can_hit:
					var rel := me - global_position
					rel.y = 0
					var ang := absf(_atk_dir.signed_angle_to(rel.normalized(), Vector3.UP))
					if rel.length() < 9.8 and ang < 0.38 and not _wall_between(me):
						pl.hurt(20.0, global_position, "monster")
						pl.knock = _atk_dir * 11.0
			if _jet_t > 0.0:
				_jet_t -= dt
				var m: Vector3 = P.mouth.global_position + _atk_dir * 0.2
				var L := 9.0 * clampf((0.55 - _jet_t) / 0.12, 0.05, 1.0)
				jet.visible = true
				jet.global_transform = Transform3D(Basis.looking_at(-_atk_dir.normalized() + Vector3(0, -0.12, 0), Vector3.UP) * Basis(Vector3.RIGHT, PI / 2), m + (_atk_dir + Vector3(0, -0.12, 0)) * L * 0.5)
				jet.scale = Vector3(1.0, L, 1.0)
				for i in 3:
					Game.fx.burst("water", m + _atk_dir * randf_range(1.0, L), 2)
				if _jet_t <= 0.0:
					jet.visible = false
			if st_t > 1.9:
				_cd.blast = 6.0
				_st("chase")
		"puddle":
			if st_t >= 1.25 and not _hit_done:
				_hit_done = true
				_tele.clear()
				Sfx.play("pipe_burst", global_position, 1.0)
				for s in _pending_puddles:
					_spawn_puddle(s)
				if Game.cam:
					Game.cam.shake(0.3)
			if st_t > 2.0:
				_cd.puddle = 10.0
				_st("chase")

func _wall_between(p: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(global_position + Vector3(0, 1.6, 0), p + Vector3(0, 1.2, 0), 1)
	q.exclude = [Game.player.get_rid()]
	return not get_world_3d().direct_space_state.intersect_ray(q).is_empty()

func _spawn_puddle(at: Vector3) -> void:
	var gy: float = Game.world.ground_height(at.x, at.z)
	var n := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 1.7
	disc.bottom_radius = 1.7
	disc.height = 0.02
	disc.radial_segments = 24
	n.mesh = disc
	var wm := StandardMaterial3D.new()
	wm.albedo_color = Color(0.28, 0.33, 0.34, 0.8)
	wm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wm.roughness = 0.03
	wm.metallic = 0.3
	wm.emission_enabled = true
	wm.emission = Color(1.0, 0.45, 0.15)
	wm.emission_energy_multiplier = 0.25
	n.material_override = wm
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Game.main.add_child(n)
	n.global_position = Vector3(at.x, gy + 0.025, at.z)
	var sp := steam.duplicate() as CPUParticles3D
	sp.emitting = false
	sp.amount = 18
	sp.direction = Vector3.UP
	sp.spread = 40
	sp.initial_velocity_min = 0.3
	sp.initial_velocity_max = 0.9
	sp.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	sp.emission_sphere_radius = 1.4
	sp.position = Vector3(0, 0.05, 0)
	n.add_child(sp)
	sp.emitting = true
	Game.fx.burst("water", n.global_position + Vector3(0, 0.1, 0), 18)
	puddles.append({"node": n, "p": n.global_position, "t": 9.0, "tick": 0.0, "mat": wm})

func _update_puddles(dt: float) -> void:
	var pl := _player()
	var keep := []
	for p in puddles:
		p.t -= dt
		p.tick -= dt
		var a := clampf(p.t / 1.5, 0.0, 1.0)
		p.mat.albedo_color.a = 0.8 * a
		p.mat.emission_energy_multiplier = 0.25 + 0.15 * sin(Game.time * 6.0)
		if not pl.in_vehicle and not pl.dead and p.tick <= 0.0:
			var q: Vector3 = pl.global_position
			if Vector2(q.x - p.p.x, q.z - p.p.z).length() < 1.7 and absf(q.y - p.p.y) < 1.0:
				p.tick = 0.6
				pl.hurt(3.6, null, "monster")      # scalding: ~6 damage per second
				Game.fx.burst("water", q + Vector3(0, 0.1, 0), 4)
		if p.t > 0.0:
			keep.append(p)
		else:
			p.node.queue_free()
	puddles = keep

# ------------------------------------------------------------------ animation
func _L(o: Node3D, axis: String, v: float, k: float) -> void:
	o.rotation[axis] = o.rotation[axis] + (v - o.rotation[axis]) * k

func _animate(dt: float, moving: float) -> void:
	var k := minf(1.0, dt * 9.0)
	var walk := moving > 0.0
	var s := sin(ph * 5.2)
	var c := cos(ph * 5.2)
	# knuckle walk: arms plant alternately, legs opposite
	var arm_l := 0.05 + (s * 0.55 if walk else 0.0)
	var arm_r := 0.05 - (s * 0.55 if walk else 0.0)
	var fore_l := -0.15 + (maxf(0.0, -c) * 0.5 if walk else 0.0)
	var fore_r := -0.15 + (maxf(0.0, c) * 0.5 if walk else 0.0)
	var th_l := -0.25 - (s * 0.5 if walk else 0.0)
	var th_r := -0.25 + (s * 0.5 if walk else 0.0)
	var kn_l := 0.45 + (maxf(0.0, s) * 0.6 if walk else 0.0)
	var kn_r := 0.45 + (maxf(0.0, -s) * 0.6 if walk else 0.0)
	var spine := 0.6
	var neck := -0.45
	var jaw := 0.05 + sin(ph * 1.7) * 0.03
	var hip_y := 1.05 + (absf(c) * 0.06 if walk else sin(ph * 1.4) * 0.02)
	var wheel_spd := 1.0
	var needle := sin(ph * 0.9) * 0.4
	var spr_l := 0.0
	var spr_r := 0.0
	var body_roll := (s * 0.06 if walk else 0.0)
	match state:
		"emerge":
			var e := clampf(st_t / 2.4, 0.0, 1.0)
			arm_l = lerpf(-2.9, 0.05, e)
			arm_r = lerpf(-2.7, 0.05, clampf(e * 1.2, 0, 1))
			spine = lerpf(0.1, 0.6, e)
			jaw = 0.45
			wheel_spd = 6.0
		"attack":
			match _atk:
				"strike":
					var w := clampf(st_t / 0.75, 0.0, 1.0)
					if st_t < 0.75:
						arm_r = lerpf(0.05, -2.8, w)
						fore_r = lerpf(-0.15, -1.0, w)
						spine = lerpf(0.6, 0.2, w)
						jaw = 0.4 * w
					else:
						var r := clampf((st_t - 0.75) / 0.12, 0.0, 1.0)
						arm_r = lerpf(-2.8, 0.55, r)
						fore_r = lerpf(-1.0, 0.0, r)
						spine = lerpf(0.2, 0.95, r)
						jaw = 0.5
					wheel_spd = 4.0
				"blast":
					var w := clampf(st_t / 1.0, 0.0, 1.0)
					spine = lerpf(0.6, 0.85, w)
					neck = lerpf(-0.45, -0.85, w)
					jaw = 0.55 if st_t > 1.0 else 0.15 * w
					needle = lerpf(-0.4, 2.2, w) + sin(ph * 40) * 0.08 * w
					wheel_spd = 2.0 + 10.0 * w
					arm_l = -0.2
					arm_r = -0.2
					th_l = -0.6
					th_r = -0.6
					kn_l = 1.1
					kn_r = 1.1
					hip_y = 0.88
				"puddle":
					var w := clampf(st_t / 1.25, 0.0, 1.0)
					if st_t < 1.25:
						arm_l = lerpf(0.05, -2.9, w)
						arm_r = lerpf(0.05, -2.9, w)
						spr_l = 0.3 * w
						spr_r = -0.3 * w
						spine = lerpf(0.6, 0.15, w)
					else:
						var r := clampf((st_t - 1.25) / 0.14, 0.0, 1.0)
						arm_l = lerpf(-2.9, 0.4, r)
						arm_r = arm_l
						spine = lerpf(0.15, 0.95, r)
					jaw = 0.5
					wheel_spd = 5.0
		"stagger":
			var w := sin(clampf(st_t / 1.15, 0, 1) * PI)
			spine = 0.6 - 0.55 * w
			neck = -0.45 + 0.6 * w
			arm_l = -0.6 * w
			arm_r = -0.9 * w
			spr_l = 0.5 * w
			spr_r = -0.5 * w
			jaw = 0.6 * w
			needle = 2.5 * w + sin(ph * 30) * 0.3
			wheel_spd = 14.0
		"submerge":
			arm_l = -1.2
			arm_r = -1.2
			spine = 0.9
		"die":
			var w := clampf(st_t / 1.4, 0.0, 1.0)
			spine = lerpf(0.6, 1.45, w)
			neck = lerpf(-0.45, 0.6, w)
			hip_y = lerpf(1.05, 0.35, w * w)
			arm_l = lerpf(0.05, -1.2, w)
			arm_r = lerpf(0.05, -0.9, w)
			spr_l = 1.2 * w
			spr_r = -1.3 * w
			th_l = -1.3 * w
			th_r = -1.1 * w
			kn_l = 2.0 * w
			kn_r = 1.8 * w
			jaw = 0.8
			needle = -2.3
			wheel_spd = 0.3 * (1.0 - w)
	if state == "cine":
		arm_l = pose.get("arm_l", arm_l)
		arm_r = pose.get("arm_r", arm_r)
		fore_l = pose.get("fore_l", fore_l)
		fore_r = pose.get("fore_r", fore_r)
		spr_l = pose.get("spr_l", spr_l)
		spr_r = pose.get("spr_r", spr_r)
		spine = pose.get("spine", spine)
		neck = pose.get("neck", neck)
		jaw = pose.get("jaw", jaw)
		wheel_spd = pose.get("wheel_spd", wheel_spd)
		needle = pose.get("needle", needle)
		hip_y = pose.get("hip_y", hip_y)
		_L(P.head, "y", float(pose.get("head_y", 0.0)), k)
		k = minf(1.0, dt * float(pose.get("rate", 9.0)))
	_L(P.aL.sh, "x", arm_l, k)
	_L(P.aR.sh, "x", arm_r, k * (2.2 if state == "attack" else 1.0))
	_L(P.aL.sh, "z", spr_l, k)
	_L(P.aR.sh, "z", spr_r, k)
	_L(P.aL.el, "x", fore_l, k)
	_L(P.aR.el, "x", fore_r, k * (2.2 if state == "attack" else 1.0))
	_L(P.lL.th, "x", th_l, k)
	_L(P.lR.th, "x", th_r, k)
	_L(P.lL.kn, "x", kn_l, k)
	_L(P.lR.kn, "x", kn_r, k)
	# keep the feet flat
	P.lL.ft.rotation.x = -(P.lL.th.rotation.x + P.lL.kn.rotation.x)
	P.lR.ft.rotation.x = -(P.lR.th.rotation.x + P.lR.kn.rotation.x)
	_L(P.spine, "x", spine, k)
	_L(P.neck, "x", neck + _flinch * 0.35, k * 1.5)
	_L(P.jaw, "x", jaw, k)
	_L(P.body, "z", body_roll + (randf_range(-0.05, 0.05) * _flinch), k)
	P.hips.position.y = U.damp(P.hips.position.y, hip_y, 8.0, dt)
	P.wheel.rotation.y += dt * wheel_spd
	for g in P.eyes + [P.cg]:
		var nd: Node3D = g.get_meta("needle")
		nd.rotation.z = lerpf(nd.rotation.z, -clampf(needle, -2.3, 2.3) + randf_range(-0.02, 0.02), k)
	# the head looks at the player while alive
	if not dead and state in ["idle", "chase", "attack"]:
		var me := _pl_pos()
		var rel: Vector3 = me - P.neck.global_position
		var local_yaw := U.ang_diff(yaw, atan2(rel.x, rel.z))
		_L(P.head, "y", clampf(local_yaw, -0.7, 0.7), k)
	for f in P.aL.fingers + P.aR.fingers:
		f.rotation.x = 0.3 + (0.6 if state == "attack" else 0.0)
