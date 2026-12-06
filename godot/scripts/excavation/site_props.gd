class_name SiteProps
## Props spawned inside / around excavations by the mission types.

static func _g(parent: Node3D, pos: Vector3, ry := 0.0) -> Node3D:
	var g := Node3D.new()
	g.position = pos
	g.rotation.y = ry
	parent.add_child(g)
	return g

static var _rocks := []   # a few shared irregular stone meshes (built once)
static var _mound: ArrayMesh

## an irregular, flat-shaded stone: a low sphere whose vertices are pushed in and out by noise
static func _rock_mesh(seed_i: int, smooth := false) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7919 * (seed_i + 1)
	var sph := SphereMesh.new()
	sph.radius = 1.0
	sph.height = 2.0
	sph.radial_segments = 9
	sph.rings = 5
	var a: Array = sph.get_mesh_arrays()
	var vs: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	# the same jitter for coincident vertices (the seam), so the stone stays closed
	var off := {}
	var squash := Vector3(rng.randf_range(0.9, 1.15), rng.randf_range(0.55, 0.8), rng.randf_range(0.8, 1.05))
	for i in vs.size():
		var key := Vector3i(roundi(vs[i].x * 1000), roundi(vs[i].y * 1000), roundi(vs[i].z * 1000))
		if not off.has(key):
			off[key] = rng.randf_range(0.72, 1.12)
		var v: Vector3 = vs[i] * off[key] * squash
		v.y = maxf(v.y, -0.35)       # a flat underside so it sits on the ground
		vs[i] = v
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for t in range(0, ix.size(), 3):
		var p0 := vs[ix[t]]
		var p1 := vs[ix[t + 1]]
		var p2 := vs[ix[t + 2]]
		var n := (p2 - p0).cross(p1 - p0)
		if n.length_squared() < 1e-10:
			continue
		n = n.normalized()
		if n.dot(p0 + p1 + p2) < 0.0:     # the stone is centred on the origin: face normals point outward
			n = -n
		for pv in [p0, p1, p2]:
			st.set_normal(pv.normalized() if smooth else n)
			st.set_uv(Vector2(pv.x + pv.y * 0.5, pv.z + pv.y * 0.5) * 0.5)
			st.add_vertex(pv)
	return st.commit()

static func debris(s, x: float, z: float, size: float) -> Node3D:
	if _rocks.is_empty():
		for i in 5:
			_rocks.append(_rock_mesh(i))
	var g := _g(s.group, Vector3(x, s.floor_y, z))
	var mats := [U.mat(Color("#5e4733"), 0.95), U.mat(Color("#3c3d41"), 0.9), U.mat(Color("#8a8478"), 0.9), U.mat(Color("#6f5a44"), 0.95)]
	if _mound == null:
		_mound = _rock_mesh(11, true)
	# a low, smooth mound of washed-in soil (the pit floor's own material, so it blends into the
	# floor) with stones and broken asphalt bedded into it
	# sunk so only the low cap shows: it meets the floor at a shallow slope instead of a lit lip
	var mound := U.mesh_node(_mound, s.floor_mat, Vector3(0, -0.22 * size, 0), g)
	mound.scale = Vector3(0.95, 0.6, 0.9) * size
	mound.rotation.y = randf() * TAU
	for i in 10:
		var r := randf_range(0.07, 0.2) * size if i > 2 else randf_range(0.2, 0.3) * size
		var ang := randf() * TAU
		var rad := randf_range(0.0, 0.55) * size
		var px := cos(ang) * rad
		var pz := sin(ang) * rad
		# rest on the mound's slope (higher near the middle)
		var py := maxf(0.0, 0.3 * size * (1.0 - rad / (0.7 * size))) + r * 0.25
		var mi := U.mesh_node(_rocks[i % _rocks.size()], mats[i % mats.size()], Vector3(px, py, pz), g)
		mi.scale = Vector3.ONE * r
		mi.rotation = Vector3(randf_range(-0.4, 0.4), randf() * TAU, randf_range(-0.4, 0.4))
	return g

## The loose road slab in a collapse: a jagged chunk of the old road (asphalt wearing course on a
## concrete base, chamfered edges, rusty rebar stubs at the fractures), built as fragments along
## its cracks so breaking it up can push the pieces apart (break_slab).
static func slab(s, x: float, z: float) -> Node3D:
	var g := _g(s.group, Vector3(x, s.floor_y, z))
	var cm: StandardMaterial3D = s.world.M.concrete.duplicate()
	cm.vertex_color_use_as_albedo = false
	cm.albedo_color = Color("#b9b2a5")      # weathered base concrete, not fresh white
	cm.uv1_scale = Vector3(2.5, 2.5, 1)     # mesh UVs are metres; the texture covers ~40 cm
	var am := StandardMaterial3D.new()
	am.albedo_texture = U.tex("asphalt")
	am.normal_enabled = true
	am.normal_texture = U.tex("asphalt_n")
	am.uv1_scale = Vector3(1.5, 1.5, 1)
	am.albedo_color = Color("#d4d2cc")      # matches the street it broke out of
	am.roughness = 0.92
	var rm := U.mat(Color("#6b3b22"), 0.7, 0.5)
	var body := Node3D.new()
	body.name = "SlabBody"
	body.position = Vector3(0, 0.14, 0)     # tilted, one corner bedded into the soil
	body.rotation = Vector3(0.15, 0.4, 0.1)
	g.add_child(body)
	# jagged outline round a 1.2 x 0.9 m rectangle
	var outline := []
	var n := 22
	for i in n:
		var t := float(i) / n * TAU
		var c := Vector2(cos(t), sin(t))
		# rectangle radius in this direction, then a bite of jitter
		var k := minf(0.6 / maxf(0.001, absf(c.x)), 0.45 / maxf(0.001, absf(c.y)))
		outline.append(c * k * randf_range(0.82, 1.0))
	var ctr := Vector2(randf_range(-0.08, 0.08), randf_range(-0.06, 0.06))
	# four fragments, split at crack lines from a point near the middle
	var cuts := [0, 5 + randi() % 2, 11, 16 + randi() % 2, n]
	var frags := []
	for f in 4:
		var poly := [ctr]
		for i in range(cuts[f], cuts[f + 1] + 1):
			poly.append(outline[i % n])
		var fn := Node3D.new()
		fn.name = "Frag%d" % f
		body.add_child(fn)
		var mi := MeshInstance3D.new()
		mi.mesh = _slab_frag_mesh(poly, cm, am)
		fn.add_child(mi)
		# rebar stubs sticking out of the outer fracture, plus one across the crack
		var mid_i: int = (int(cuts[f]) + int(cuts[f + 1])) / 2
		for j in [cuts[f] + 1, mid_i]:
			var e: Vector2 = outline[j % n]
			_rebar(fn, rm, Vector3(e.x, -0.03, e.y), Vector3(e.x, 0, e.y).normalized(), randf_range(0.12, 0.24))
		var cdir: Vector2 = (outline[cuts[f] % n] - ctr)
		var perp := Vector2(-cdir.y, cdir.x).normalized()
		var cm2: Vector2 = ctr + cdir * 0.5
		_rebar(fn, rm, Vector3(cm2.x, -0.05, cm2.y), Vector3(perp.x, 0, perp.y), 0.09)
		var mid: Vector2 = (ctr + outline[mid_i % n]) * 0.5
		frags.append({"node": fn, "dir": Vector3(mid.x - ctr.x, 0, mid.y - ctr.y).normalized(),
			"spin": Vector3(randf_range(-0.25, 0.25), randf_range(-0.3, 0.3), randf_range(-0.25, 0.25))})
	g.set_meta("frags", frags)
	return g

## Progress k (0..1) of breaking the slab: the fragments separate along the cracks, tip and settle,
## and are broken small near the end.
static func break_slab(slab_g: Node3D, k: float) -> void:
	if slab_g == null or not is_instance_valid(slab_g) or not slab_g.has_meta("frags"):
		return
	var e := k * k * (3.0 - 2.0 * k)
	var shrink := 1.0 - maxf(0.0, (k - 0.65) / 0.35) * 0.7
	for f in slab_g.get_meta("frags"):
		var fn: Node3D = f.node
		fn.position = f.dir * (0.03 + 0.22 * e) + Vector3(0, -0.1 * e, 0)
		fn.rotation = f.spin * e
		fn.scale = Vector3.ONE * shrink

const SLAB_T := 0.3       # total thickness
const SLAB_ASPH := 0.06   # asphalt wearing course on top
const SLAB_CH := 0.035    # top-edge chamfer

static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, out_n: Vector3, uvs: Array) -> void:
	# Godot front faces wind clockwise seen from outside: (b-a)x(c-a) points inward
	var fn := (b - a).cross(c - a)
	if fn.length_squared() < 1e-12:
		return
	if fn.dot(out_n) > 0.0:
		var tmp := b
		b = c
		c = tmp
		var tu = uvs[1]
		uvs[1] = uvs[2]
		uvs[2] = tu
	var n := -(b - a).cross(c - a).normalized()
	var pts := [a, b, c]
	for i in 3:
		st.set_normal(n)
		st.set_uv(uvs[i])
		st.add_vertex(pts[i])

## one closed fragment: polygon (star-shaped about poly[0]) extruded SLAB_T thick, the top inset by
## the chamfer, the top course asphalt and the rest concrete
static func _slab_frag_mesh(poly: Array, cm: Material, am: Material) -> ArrayMesh:
	var c0: Vector2 = poly[0]
	var cnt := poly.size()
	var yb := -SLAB_T * 0.5
	var ya := SLAB_T * 0.5 - SLAB_ASPH     # asphalt/concrete boundary
	var yt := SLAB_T * 0.5
	var inset := []
	for p in poly:
		var d: Vector2 = p - c0
		inset.append(p - d.normalized() * SLAB_CH if d.length() > SLAB_CH * 2 else p)
	var top := SurfaceTool.new()
	top.begin(Mesh.PRIMITIVE_TRIANGLES)
	var side := SurfaceTool.new()
	side.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cen := Vector3(c0.x, 0, c0.y)
	for i in range(1, cnt - 1):
		var a: Vector2 = inset[0]
		var b: Vector2 = inset[i]
		var c: Vector2 = inset[i + 1]
		_tri(top, Vector3(a.x, yt, a.y), Vector3(b.x, yt, b.y), Vector3(c.x, yt, c.y), Vector3.UP, [a, b, c])
		var a2: Vector2 = poly[0]
		var b2: Vector2 = poly[i]
		var c2: Vector2 = poly[i + 1]
		_tri(side, Vector3(a2.x, yb, a2.y), Vector3(b2.x, yb, b2.y), Vector3(c2.x, yb, c2.y), Vector3.DOWN, [a2, b2, c2])
	# walls all round (including the two crack faces back to the centre point)
	for i in cnt:
		var j := (i + 1) % cnt
		var p: Vector2 = poly[i]
		var q: Vector2 = poly[j]
		var pi_: Vector2 = inset[i]
		var qi: Vector2 = inset[j]
		var mid := Vector3((p.x + q.x) * 0.5, 0, (p.y + q.y) * 0.5)
		var ed := Vector3(q.x - p.x, 0, q.y - p.y)
		var on := Vector3(ed.z, 0, -ed.x).normalized()
		if on.dot(mid - cen) < 0.0 and (i != 0 and j != 0):
			on = -on
		elif i == 0 or j == 0:
			# crack faces: outward is away from the polygon's other vertices
			var other: Vector2 = poly[2] if i == 0 and j == 1 else poly[cnt - 2]
			if on.dot(Vector3(other.x, 0, other.y) - mid) > 0.0:
				on = -on
		var L := ed.length()
		var uva := [Vector2(0, yb), Vector2(L, yb), Vector2(L, ya)]
		_tri(side, Vector3(p.x, yb, p.y), Vector3(q.x, yb, q.y), Vector3(q.x, ya, q.y), on, uva)
		_tri(side, Vector3(p.x, yb, p.y), Vector3(q.x, ya, q.y), Vector3(p.x, ya, p.y), on, [Vector2(0, yb), Vector2(L, ya), Vector2(0, ya)])
		# asphalt course with the chamfer up to the inset top edge
		var ych := yt - SLAB_CH
		_tri(top, Vector3(p.x, ya, p.y), Vector3(q.x, ya, q.y), Vector3(q.x, ych, q.y), on, [Vector2(0, ya), Vector2(L, ya), Vector2(L, ych)])
		_tri(top, Vector3(p.x, ya, p.y), Vector3(q.x, ych, q.y), Vector3(p.x, ych, p.y), on, [Vector2(0, ya), Vector2(L, ych), Vector2(0, ych)])
		var chn := (on + Vector3.UP).normalized()
		_tri(top, Vector3(p.x, ych, p.y), Vector3(q.x, ych, q.y), Vector3(qi.x, yt, qi.y), chn, [Vector2(0, ych), Vector2(L, ych), Vector2(L, yt)])
		_tri(top, Vector3(p.x, ych, p.y), Vector3(qi.x, yt, qi.y), Vector3(pi_.x, yt, pi_.y), chn, [Vector2(0, ych), Vector2(L, yt), Vector2(0, yt)])
	var m := top.commit()
	m.surface_set_material(0, am)
	side.commit(m)
	m.surface_set_material(1, cm)
	return m

## a bent reinforcing bar stub leaving a fracture face: a straight run then a kink
static func _rebar(parent: Node3D, mat: Material, at: Vector3, dir: Vector3, ln: float) -> void:
	var r := 0.011
	var b1 := U.mesh_node(U.cyl(r, r, ln * 0.6, 5), mat, Vector3.ZERO, parent)
	b1.position = at + dir * (ln * 0.3 - 0.04)
	b1.basis = Basis(Quaternion(Vector3.UP, dir))
	var kink := (dir + Vector3(0, randf_range(-0.6, -0.2), 0) + dir.cross(Vector3.UP) * randf_range(-0.4, 0.4)).normalized()
	var b2 := U.mesh_node(U.cyl(r, r, ln * 0.45, 5), mat, Vector3.ZERO, parent)
	b2.position = at + dir * (ln * 0.6 - 0.04) + kink * ln * 0.22
	b2.basis = Basis(Quaternion(Vector3.UP, kink))

const PIPE_R := 0.17     # DN150 PVC, outside radius
const PIPE_GAP := 0.47   # half-length of the damaged section between the couplings

## The water main across the excavation: two runs meeting at a damaged section held by bolted
## repair couplings. Unbolting removes the section and leaves a real gap for the new one.
static func pipe(s, broken: bool) -> Node3D:
	var g := _g(s.group, Vector3.ZERO)
	var ln: float = (s.hz if s.axis == "x" else s.hx) * 2 + 0.2
	var y: float = s.floor_y + 0.45
	var rot := Vector3(PI / 2, 0, 0) if s.axis == "x" else Vector3(0, 0, PI / 2)
	var a3 := Vector3(0, 0, 1) if s.axis == "x" else Vector3(1, 0, 0)
	var c := Vector3(s.x, y, s.z)
	var pvc := U.mat(Color("#3a6d9a"), 0.4)
	var dark := U.mat(Color("#16191c"), 0.9)
	var run := ln * 0.5 - PIPE_GAP
	var mains := []
	for sg in [-1.0, 1.0]:
		var pm := U.mesh_node(U.cyl(PIPE_R, PIPE_R, run, 20), pvc, c + a3 * sg * (PIPE_GAP + run * 0.5), g)
		pm.rotation = rot
		mains.append(pm)
		# the open bore at the cut end, just proud of the coupling's flange face (seen once the
		# damaged section is out; inside the torn section before that)
		var bore := U.mesh_node(U.cyl(PIPE_R - 0.016, PIPE_R - 0.016, 0.004, 20), dark, c + a3 * sg * 0.452, g, false)
		bore.rotation = rot
		# socket joints along the run, like the real line
		var sk := U.mesh_node(U.cyl(PIPE_R + 0.022, PIPE_R + 0.022, 0.16, 20), pvc, c + a3 * sg * (PIPE_GAP + run * 0.62), g)
		sk.rotation = rot
	g.set_meta("main", mains[0])
	if broken:
		var cr := MeshInstance3D.new()
		cr.mesh = _broken_pipe_mesh(Basis.from_euler(rot), pvc, dark)
		cr.position = c
		cr.rotation = rot
		g.add_child(cr)
		g.set_meta("cracked", cr)
	var cpl := []
	var steel := U.mat(Color("#6f757b"), 0.35, 0.8)
	var bolt := U.mat(Color("#3b3f44"), 0.4, 0.9)
	for sg in [-1.0, 1.0]:
		var cg := Node3D.new()
		cg.position = c + a3 * sg * 0.55
		cg.rotation = rot
		g.add_child(cg)
		U.mesh_node(U.cyl(PIPE_R + 0.035, PIPE_R + 0.035, 0.17, 20), steel, Vector3.ZERO, cg)
		for fy in [-0.075, 0.075]:
			U.mesh_node(U.cyl(PIPE_R + 0.07, PIPE_R + 0.07, 0.028, 20), steel, Vector3(0, fy, 0), cg)
		# tie bolts through both flanges
		for k in 6:
			var t := k * TAU / 6.0 + 0.26
			U.mesh_node(U.cyl(0.011, 0.011, 0.22, 6), bolt, Vector3(cos(t) * (PIPE_R + 0.052), 0, sin(t) * (PIPE_R + 0.052)), cg, false)
		cpl.append(cg)
	g.set_meta("cpl", cpl)
	return g

## The damaged section: a PVC tube with wall thickness and a torn, jagged hole in its crown.
## Built in the cylinder's own frame (axis = local Y); `basis` is its placement, used to find the crown.
static func _broken_pipe_mesh(basis: Basis, outer_m: Material, inner_m: Material) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var na := 28
	var nl := 20
	var ro := PIPE_R + 0.002
	var ri := PIPE_R - 0.014
	var hl := PIPE_GAP + 0.01
	var lu: Vector3 = basis.inverse() * Vector3.UP
	var th0 := atan2(lu.z, lu.x)
	# grid of (angle, y) with a little jitter so the torn edge isn't a staircase
	var ang := []
	var ys := []
	for j in nl + 1:
		var ra := []
		var ry := []
		for i in na:
			var interior := j > 0 and j < nl
			ra.append(i * TAU / na + (rng.randf_range(-0.35, 0.35) * TAU / na if interior else 0.0))
			ry.append(-hl + j * 2 * hl / nl + (rng.randf_range(-0.3, 0.3) * 2 * hl / nl if interior else 0.0))
		ang.append(ra)
		ys.append(ry)
	# which cells are torn away: a lens round the crown, ragged per row
	var hole := {}
	for j in nl:
		var yc: float = -hl + (j + 0.5) * 2 * hl / nl
		var w := 0.95 * (1.0 - pow(yc / 0.3, 2)) + rng.randf_range(-0.18, 0.18)
		for i in na:
			var ac := (i + 0.5) * TAU / na
			if w > 0.0 and absf(angle_difference(ac, th0)) < w:
				hole[Vector2i(i, j)] = true
	var so := SurfaceTool.new()
	so.begin(Mesh.PRIMITIVE_TRIANGLES)
	var si := SurfaceTool.new()
	si.begin(Mesh.PRIMITIVE_TRIANGLES)
	var P := func(i: int, j: int, r: float) -> Vector3:
		var a: float = ang[j][i % na]
		return Vector3(cos(a) * r, ys[j][i % na], sin(a) * r)
	for j in nl:
		for i in na:
			if hole.has(Vector2i(i, j)):
				continue
			var i1 := (i + 1) % na
			var ac := (i + 0.5) * TAU / na
			var rad := Vector3(cos(ac), 0, sin(ac))
			var uvs := [Vector2(float(i) / na, float(j) / nl), Vector2(float(i + 1) / na, float(j) / nl), Vector2(float(i + 1) / na, float(j + 1) / nl), Vector2(float(i) / na, float(j + 1) / nl)]
			_quad(so, [P.call(i, j, ro), P.call(i1, j, ro), P.call(i1, j + 1, ro), P.call(i, j + 1, ro)], rad, uvs, true)
			_quad(si, [P.call(i, j, ri), P.call(i1, j, ri), P.call(i1, j + 1, ri), P.call(i, j + 1, ri)], -rad, uvs, true)
			# torn edge: the wall's thickness where a neighbour is missing (and the two pipe ends)
			var nbrs := [[Vector2i((i + na - 1) % na, j), i, i, j, j + 1], [Vector2i(i1, j), i1, i1, j, j + 1],
				[Vector2i(i, j - 1), i, i1, j, j], [Vector2i(i, j + 1), i, i1, j + 1, j + 1]]
			for nb in nbrs:
				var key: Vector2i = nb[0]
				var open_end: bool = key.y < 0 or key.y >= nl
				if hole.has(key) or open_end:
					var a0: Vector3 = P.call(nb[1], nb[3], ro)
					var a1: Vector3 = P.call(nb[2], nb[4], ro)
					var b0: Vector3 = P.call(nb[1], nb[3], ri)
					var b1: Vector3 = P.call(nb[2], nb[4], ri)
					var mid := (a0 + a1 + b0 + b1) * 0.25
					var cell: Vector3 = (P.call(i, j, ro) + P.call(i1, j + 1, ro) + P.call(i, j + 1, ri) + P.call(i1, j, ri)) * 0.25
					var on: Vector3 = mid - cell
					if open_end:
						on = Vector3(0, signf(float(key.y) - j), 0)
					_quad(so, [a0, a1, b1, b0], on.normalized(), [Vector2.ZERO, Vector2(0.02, 0), Vector2(0.02, 0.02), Vector2(0, 0.02)], false)
	var m := so.commit()
	m.surface_set_material(0, outer_m)
	si.commit(m)
	m.surface_set_material(1, inner_m)
	return m

## a quad (two triangles) wound to face `out_n`; smooth = per-vertex radial normals (tube surfaces)
static func _quad(st: SurfaceTool, v: Array, out_n: Vector3, uvs: Array, smooth: bool) -> void:
	for tri in [[0, 1, 2], [0, 2, 3]]:
		var a: Vector3 = v[tri[0]]
		var b: Vector3 = v[tri[1]]
		var c: Vector3 = v[tri[2]]
		var ids: Array = tri.duplicate()
		var fn := (b - a).cross(c - a)
		if fn.length_squared() < 1e-14:
			continue
		if fn.dot(out_n) > 0.0:      # Godot fronts are clockwise: (b-a)x(c-a) must point inward
			ids = [tri[0], tri[2], tri[1]]
		for k in ids:
			var p: Vector3 = v[k]
			var n := out_n
			if smooth:
				var r := Vector3(p.x, 0, p.z).normalized()
				n = r if out_n.dot(r) > 0.0 else -r
			st.set_normal(n)
			st.set_uv(uvs[k])
			st.add_vertex(p)

static func new_pipe_section(s, main: MeshInstance3D) -> void:
	var n := U.mesh_node(U.cyl(PIPE_R + 0.004, PIPE_R + 0.004, PIPE_GAP * 2 + 0.06, 20), U.mat(Color("#2a6fb5"), 0.35), Vector3(s.x, s.floor_y + 0.45, s.z), s.group)
	n.rotation = main.rotation

## The LV feeder across the trench: a black sheath torn open at the damage, three coloured cores
## (brown / black / grey) exposed, one of them severed with bare copper showing. `core` is the resin
## splice joint, hidden until the cable is spliced; `exposed` is the damage it replaces.
static func cable(s) -> Node3D:
	var g := _g(s.group, Vector3.ZERO)
	var ln: float = (s.hx if s.axis == "x" else s.hz) * 2 + 0.2
	var y: float = s.floor_y + 0.35
	var pos := Vector3(s.x, y, s.z - 0.8) if s.axis == "x" else Vector3(s.x - 0.8, y, s.z)
	var rot := Vector3(0, 0, PI / 2) if s.axis == "x" else Vector3(PI / 2, 0, 0)
	var a3 := Vector3(1, 0, 0) if s.axis == "x" else Vector3(0, 0, 1)
	var sheath := U.mat(Color("#141414"), 0.55)
	var gap := 0.22
	var run := ln * 0.5 - gap
	for sg in [-1.0, 1.0]:
		var c := U.mesh_node(U.cyl(0.07, 0.07, run, 14), sheath, pos + a3 * sg * (gap + run * 0.5), g)
		c.rotation = rot
		# torn sheath end, flared where it split
		var fl := U.mesh_node(U.cyl(0.085, 0.07, 0.05, 14) if sg > 0 else U.cyl(0.07, 0.085, 0.05, 14), sheath, pos + a3 * sg * (gap + 0.02), g)
		fl.rotation = rot
	var ex := Node3D.new()
	ex.position = pos
	ex.rotation = rot
	g.add_child(ex)
	var cols := [Color("#6b3a1e"), Color("#1e1e1e"), Color("#7d7f82")]
	var copper := U.emissive(Color("#d0873a"), 0.6)
	for k in 3:
		var t := k * TAU / 3.0 + 0.5
		var o := Vector3(cos(t) * 0.032, 0, sin(t) * 0.032)
		var im := U.mat(cols[k], 0.5)
		if k == 0:
			# the severed core: two stubs bent apart with bare copper at the break
			for sg in [-1.0, 1.0]:
				var stub := U.mesh_node(U.cyl(0.021, 0.021, gap * 0.8, 8), im, o * 1.5 + Vector3(0, sg * gap * 0.55, 0), ex)
				stub.rotation.z = sg * 0.25
				var cu := U.mesh_node(U.cyl(0.013, 0.013, 0.05, 8), copper, o * 1.5 + Vector3(-sg * 0.04, sg * gap * 0.12, 0), ex, false)
				cu.rotation.z = sg * 0.25
		else:
			U.mesh_node(U.cyl(0.021, 0.021, gap * 2 + 0.04, 8), im, o, ex)
	g.set_meta("exposed", ex)
	# resin splice joint (shown when spliced): body plus tapered ends
	var jm := U.mat(Color("#2a2c2e"), 0.6)
	var core := U.mesh_node(U.cyl(0.1, 0.1, gap * 2 - 0.04, 16), jm, pos, g)
	core.rotation = rot
	for sg in [-1.0, 1.0]:
		U.mesh_node(U.cyl(0.072, 0.1, 0.09, 16) if sg > 0 else U.cyl(0.1, 0.072, 0.09, 16), jm, Vector3(0, sg * (gap - 0.02 + 0.045), 0), core)
	core.visible = false
	g.set_meta("core", core)
	g.set_meta("pos", pos)
	return g

static func tunnel(s, side: String, off := 0.0, clean := false) -> Node3D:
	var g := _g(s.group, Vector3.ZERO)
	var y: float = s.floor_y + 0.85
	var x: float = s.x + off
	var z: float = s.z
	var ry := 0.0
	match side:
		"n": z = s.z - s.hz + 0.02; ry = 0.0
		"s": z = s.z + s.hz - 0.02; ry = PI
		"w": x = s.x - s.hx + 0.02; z = s.z + off; ry = PI / 2
		_: x = s.x + s.hx - 0.02; z = s.z + off; ry = -PI / 2
	var inward := Vector3(sin(ry), 0, cos(ry))
	var holder := _g(g, Vector3(x, y, z), ry)
	var hole := U.mesh_node(_disc(0.85, 24), U.unlit(Color("#050302")), Vector3(0, 0, 0.004), holder, false)
	hole.scale = Vector3(1, 1.15, 1)
	var rim := U.mesh_node(_ring(0.82, 1.05, 24), U.mat(Color("#3b2a1c"), 1.0), Vector3(0, 0, 0.008), holder, false)
	rim.scale = Vector3(1, 1.15, 1)
	if not clean:
		var cm := U.unlit(Color("#1a120b"))
		for i in 4:
			var q := QuadMesh.new()
			q.size = Vector2(0.05, 0.7)
			var mi := U.mesh_node(q, cm, Vector3(1.2 + i * 0.12, 0.1, 0.012), holder, false)
			mi.rotation.z = 0.3
	g.set_meta("x", x)
	g.set_meta("y", y)
	g.set_meta("z", z)
	g.set_meta("ry", ry)
	g.set_meta("inward", inward)
	g.set_meta("mouth", Vector2(x + inward.x * 0.8, z + inward.z * 0.8))
	g.set_meta("holder", holder)
	return g

static func _disc(r: float, seg: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in seg:
		var a0 := float(i) / seg * TAU
		var a1 := float(i + 1) / seg * TAU
		for p in [Vector3.ZERO, Vector3(cos(a1) * r, sin(a1) * r, 0), Vector3(cos(a0) * r, sin(a0) * r, 0)]:
			st.set_normal(Vector3.BACK)
			st.add_vertex(p)
	return st.commit()

static func _ring(r0: float, r1: float, seg: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in seg:
		var a0 := float(i) / seg * TAU
		var a1 := float(i + 1) / seg * TAU
		var p := [Vector3(cos(a0) * r0, sin(a0) * r0, 0), Vector3(cos(a0) * r1, sin(a0) * r1, 0), Vector3(cos(a1) * r1, sin(a1) * r1, 0), Vector3(cos(a1) * r0, sin(a1) * r0, 0)]
		for k in [0, 2, 1, 0, 3, 2]:
			st.set_normal(Vector3.BACK)
			st.add_vertex(p[k])
	return st.commit()

## concrete plug that grows as it is poured (k = 0..1)
static func seal(tun: Node3D, k: float) -> void:
	var holder: Node3D = tun.get_meta("holder")
	var plug: MeshInstance3D
	if not tun.has_meta("plug"):
		var cm := U.mat(Color("#b9b6ae"), 0.9)
		cm.albedo_texture = U.tex("concrete")
		plug = U.mesh_node(_disc(1.0, 24), cm, Vector3(0, 0, 0.02), holder, false)
		tun.set_meta("plug", plug)
	plug = tun.get_meta("plug")
	plug.scale = Vector3(maxf(0.01, k), maxf(0.01, k) * 1.15, 1)

static func wall_crack(s, x: float, y: float, z: float, ry: float) -> MeshInstance3D:
	var q := QuadMesh.new()
	q.size = Vector2(1.4, 1.4)
	var m := StandardMaterial3D.new()
	m.albedo_texture = U.tex("wallcrack")
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var mi := U.mesh_node(q, m, Vector3(x, y, z) + Vector3(sin(ry), 0, cos(ry)) * 0.02, s.group, false)
	mi.rotation.y = ry
	return mi

static func road_crack(s, x: float, z: float, size: float) -> MeshInstance3D:
	var pm := PlaneMesh.new()
	pm.size = Vector2(size, size)
	var m := StandardMaterial3D.new()
	m.albedo_texture = U.tex("crack")
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 1.0
	m.render_priority = 2
	return U.mesh_node(pm, m, Vector3(x, 0.035, z), s.surf, false)

static func puddle(s, r: float) -> MeshInstance3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.33, 0.4, 0.38, 0.75)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 0.03
	m.metallic = 0.3
	m.render_priority = 3
	var mi := U.mesh_node(U.cyl(1, 1, 0.005, 28), m, Vector3(s.x, 0.04, s.z), s.surf, false)
	mi.scale = Vector3(r, 1, r * 0.8)
	return mi

static func valve(s) -> Node3D:
	var gy: float = s.world.ground_height(s.valve.x, s.valve.y)
	var g := _g(s.surf, Vector3(s.valve.x, gy, s.valve.y))
	U.mesh_node(U.box(0.7, 0.12, 0.7), U.mat(Color("#3a3c40"), 0.6, 0.4), Vector3(0, 0.06, 0), g)
	U.mesh_node(U.cyl(0.05, 0.05, 0.5, 8), U.mat(Color("#777777"), 0.3, 0.8), Vector3(0, 0.3, 0), g)
	var tm := TorusMesh.new()
	tm.inner_radius = 0.19
	tm.outer_radius = 0.25
	var w := U.mesh_node(tm, U.mat(Color("#2a6fb5"), 0.4, 0.5), Vector3(0, 0.55, 0), g)
	g.set_meta("wheel", w)
	s.add_circle_col(s.valve.x, s.valve.y, 0.3, 0.7)
	return g

static func cabinet(s) -> Node3D:
	var gy: float = s.world.ground_height(s.cabinet.x, s.cabinet.y)
	var g := _g(s.surf, Vector3(s.cabinet.x, gy, s.cabinet.y))
	U.mesh_node(U.box(1.0, 1.5, 0.5), U.mat(Color("#7d8a7a"), 0.6, 0.3), Vector3(0, 0.75, 0), g)
	var font: Font = load("res://assets/fonts/IBMPlexSansArabic-Bold.ttf")
	for zz in [0.26, -0.26]:
		var tri := U.mesh_node(U.cyl(0.001, 0.2, 0.02, 3), U.mat(Color("#f2c200"), 0.5), Vector3(0, 1.05, zz), g, false)
		tri.rotation = Vector3(PI / 2, 0, 0)
		var l := Label3D.new()
		l.font = font
		l.text = "⚡ خطر"
		l.font_size = 40
		l.pixel_size = 0.004
		l.modulate = Color("#111111")
		l.position = Vector3(0, 0.78, zz * 1.04)
		l.rotation.y = 0.0 if zz > 0 else PI
		g.add_child(l)
	var led := U.mesh_node(U.sphere(0.04, 8, 6), U.emissive(Color("#22ff44"), 4.0), Vector3(0.35, 1.35, 0.26), g, false)
	g.set_meta("led", led)
	s.add_circle_col(s.cabinet.x, s.cabinet.y, 0.6, 1.6)
	return g

static func timber(s, x: float, z: float, ry: float) -> Node3D:
	var g := _g(s.group, Vector3(x, s.floor_y, z), ry)
	var wm := U.mat(Color("#a87a4a"), 0.85)
	U.mesh_node(U.box(0.12, 2.6, 0.2), wm, Vector3(0, 1.3, 0), g)
	U.mesh_node(U.box(1.4, 0.15, 0.2), wm, Vector3(0, 2.3, 0), g)
	var st := U.mesh_node(U.box(0.1, 0.1, 1.8), wm, Vector3(0, 1.2, 0.75), g)
	st.rotation.x = 0.7
	return g

static func steel(s, x: float, z: float, ry: float, ln: float) -> Node3D:
	var g := _g(s.group, Vector3(x, s.floor_y + 1.5, z), ry)
	U.mesh_node(U.box(ln, 0.22, 0.12), U.mat(Color("#5a6066"), 0.35, 0.8), Vector3.ZERO, g)
	return g

static func footing(s, k: float) -> void:
	if not s.props.has("footing"):
		var cm := U.mat(Color("#b9b6ae"), 0.9)
		cm.albedo_texture = U.tex("concrete")
		s.props.footing = U.mesh_node(U.box(s.hx * 2 - 0.4, 1, s.hz * 2 - 0.4), cm, Vector3(s.x, s.floor_y, s.z), s.group)
	var f: MeshInstance3D = s.props.footing
	f.scale.y = maxf(0.01, k * 0.5)
	f.position.y = s.floor_y + f.scale.y * 0.5

static func helmet(s, x: float, z: float) -> Node3D:
	var g := _g(s.group, Vector3(x, s.floor_y + 0.12, z))
	g.rotation = Vector3(0.4, 1, 1.4)
	var m := U.mat(Color("#f2b01e"), 0.35)
	U.mesh_node(U.sphere(0.16, 14, 8, true), m, Vector3.ZERO, g)
	U.mesh_node(U.cyl(0.2, 0.2, 0.02, 14), m, Vector3(0, 0, 0.03), g)
	return g

static func note(s, x: float, y: float, z: float, ry: float) -> Node3D:
	var g := _g(s.group, Vector3(x, y, z), ry)
	U.mesh_node(U.box(0.5, 0.38, 0.01), U.mat(Color("#efe7cf"), 0.9), Vector3.ZERO, g, false)
	var l := Label3D.new()
	l.font = load("res://assets/fonts/IBMPlexSansArabic-Bold.ttf")
	l.text = "لا تحفروا\nبعد المغرب.\nإنه يطرق ردّاً" if I18n.lang == "ar" else "DO NOT DIG\nAFTER MAGHRIB.\nit knocks back"
	l.font_size = 26
	l.pixel_size = 0.0036
	l.modulate = Color("#1a1a1a")
	l.position = Vector3(0, 0, 0.008)
	l.alpha_cut = Label3D.ALPHA_CUT_DISCARD
	g.add_child(l)
	s.readables.append({"x": x + sin(ry) * 0.6, "z": z + cos(ry) * 0.6, "y": s.floor_y,
		"text": "A municipal memo from 1987, nailed to the wall: \"DO NOT DIG AFTER MAGHRIB.\" Someone added in pen: \"it knocks back\". The rest of the page is clawed away."})
	return g

## the resident who made the report (thobe + shemagh), gesturing at the problem
static func citizen(s, x: float, z: float, face_x: float, face_z: float) -> HumanRig:
	var r := HumanRig.new("citizen")
	s.surf.add_child(r)
	r.position = Vector3(x, s.world.ground_height(x, z), z)
	r.rotation.y = atan2(face_x - x, face_z - z)
	r.set_meta("anim_t", 0.0)
	return r
