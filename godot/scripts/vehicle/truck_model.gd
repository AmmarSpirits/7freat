class_name TruckModel
## The municipality's road-maintenance pickup (double-cab-style work truck, white with the Al Rimal
## municipality green livery). Built in code from extruded side profiles with chamfered edges, so
## the silhouette has a sloped hood, raked windscreen, rounded wheel arches and a proper bed.
## All static parts of the body are merged by MeshBatch into a handful of meshes (one per material);
## the wheels are batched per wheel. Lights that change at run time keep their own materials.
##
## Local frame: +z forward, +x to the truck's left, y up from the ground. Wheel centres at
## x = ±0.98, z = 1.95 (front) / -1.75 (rear), radius 0.42 — unchanged from the old model, so
## handling, collision and cargo placement stay the same.

const W := 1.02          # half-width of the body
const SILL := 0.55       # bottom of the body panels
const BELT := 1.38       # beltline (top of doors / bed rails)
const WR := 0.42         # wheel radius
const ARCH := 0.53       # wheel-arch radius
const FZ := 1.95         # front axle z
const RZ := -1.75        # rear axle z
const DZ0 := 0.58        # driver's door: rear seam (B-pillar), behind the front seat cushion
const CZ := -0.12        # back of the cab
const DZ1 := 1.55        # driver's door: front seam, where the hinge is
const DGAP := 0.006      # shut line either side of the door
const DOOR_T := 0.07     # door skin thickness

var mats := {}

func _m(col: Color, rough: float, metal := 0.0, clear := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	if clear > 0.0:
		m.clearcoat_enabled = true
		m.clearcoat = clear
		m.clearcoat_roughness = 0.08
	return m

func _materials() -> void:
	mats.paint = _m(Color("#f4f5f2"), 0.32, 0.05, 0.85)
	mats.green = _m(Color("#0c7447"), 0.35, 0.05, 0.7)
	mats.trim = _m(Color("#1d2023"), 0.55)          # plastic trim, bumpers, cladding
	mats.rubber = _m(Color("#151618"), 0.92)
	mats.chrome = _m(Color("#d9dde0"), 0.12, 1.0)
	mats.alloy = _m(Color("#b9bec4"), 0.28, 0.85)
	mats.steel = _m(Color("#5b6066"), 0.45, 0.7)
	mats.bedliner = _m(Color("#232527"), 0.95)
	var g := _m(Color("#0f1a22"), 0.04, 0.0)
	g.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	g.albedo_color = Color(0.05, 0.08, 0.11, 0.78)
	g.metallic_specular = 0.9
	mats.glass = g
	mats.reflect_yellow = _m(Color("#f5c518"), 0.3)
	mats.reflect_yellow.emission_enabled = true
	mats.reflect_yellow.emission = Color("#f5c518")
	mats.reflect_yellow.emission_energy_multiplier = 0.06
	mats.reflect_red = _m(Color("#d01c1c"), 0.3)
	mats.lens = _m(Color("#dfe6ea"), 0.05, 0.3)
	mats.interior = _m(Color("#2c2e31"), 0.85)
	mats.seat = _m(Color("#3a3d42"), 0.9)
	mats.plate = _m(Color("#f2f2ee"), 0.5)

# ------------------------------------------------------------------ mesh helpers
## Extrude a side profile (points are (z, y), any winding) across x0..x1 with a chamfer of `bev`
## on both faces. Flat-shaded quads, triangulated caps.
## [vertex count, cap triangles] of every extrusion built (autotest checks no side face is missing)
static var extrude_stats := []

static func _inset(profile: PackedVector2Array, bev: float) -> PackedVector2Array:
	var n := profile.size()
	var dirs := PackedVector2Array()
	var dist := PackedFloat32Array()
	for i in n:
		var p := profile[i]
		var a := profile[(i - 1 + n) % n]
		var c := profile[(i + 1) % n]
		var e1 := (p - a).normalized()
		var e2 := (c - p).normalized()
		# inward normals of a counter-clockwise polygon
		var n1 := Vector2(-e1.y, e1.x)
		var n2 := Vector2(-e2.y, e2.x)
		var bis := (n1 + n2)
		if bis.length() < 0.001:
			bis = n1
		bis = bis.normalized()
		dirs.append(bis)
		dist.append(minf(bev / maxf(0.35, bis.dot(n1)), 0.45 * minf(p.distance_to(a), p.distance_to(c))))
	var inset := PackedVector2Array()
	inset.resize(n)
	# pull in only the vertices whose inset edges cross another inset edge (the rest keep the full chamfer)
	for it in 10:
		for i in n:
			inset[i] = profile[i] + dirs[i] * dist[i]
		var bad := {}
		for i in n:
			var i2 := (i + 1) % n
			for k in range(i + 2, n):
				var k2 := (k + 1) % n
				if k2 == i:
					continue
				if Geometry2D.segment_intersects_segment(inset[i], inset[i2], inset[k], inset[k2]) != null:
					bad[i] = true; bad[i2] = true; bad[k] = true; bad[k2] = true
		if bad.is_empty():
			break
		for i in bad:
			dist[i] *= 0.5
	return inset

static func extrude(profile: PackedVector2Array, x0: float, x1: float, bev: float) -> ArrayMesh:
	var n := profile.size()
	if Geometry2D.is_polygon_clockwise(profile):
		profile.reverse()
	# the chamfer's inner outline. Each vertex moves along its corner bisector, but never further than
	# a fraction of its shorter neighbouring edge: at sharp concave corners (wheel arches meeting the
	# sill) an unclamped miter crossed the next edge, the outline self-intersected, the side faces
	# failed to triangulate and the whole body side was missing (see-through cars). If the outline
	# still folds, the bevel is reduced until it triangulates.
	var inset := PackedVector2Array()
	var tri := PackedInt32Array()
	var b := bev
	for attempt in 8:
		inset = _inset(profile, b)
		tri = Geometry2D.triangulate_polygon(inset)
		if tri.size() == (n - 2) * 3:
			break
		b *= 0.6
	if tri.size() != (n - 2) * 3:
		inset = profile.duplicate()
		tri = Geometry2D.triangulate_polygon(profile)
		b = 0.0
	bev = b
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var layers := [[inset, x0], [profile, x0 + bev], [profile, x1 - bev], [inset, x1]]
	for li in 3:
		var A: PackedVector2Array = layers[li][0]
		var B: PackedVector2Array = layers[li + 1][0]
		var xa: float = layers[li][1]
		var xb: float = layers[li + 1][1]
		for i in n:
			var j := (i + 1) % n
			var q := [Vector3(xa, A[i].y, A[i].x), Vector3(xa, A[j].y, A[j].x), Vector3(xb, B[j].y, B[j].x), Vector3(xb, B[i].y, B[i].x)]
			var nrm: Vector3 = (q[1] - q[0]).cross(q[3] - q[0])
			if nrm.length() < 1e-6:
				nrm = (q[2] - q[1]).cross(q[3] - q[1])
			nrm = -nrm.normalized()
			for t in [[0, 1, 2], [0, 2, 3]]:
				for k in t:
					st.set_normal(nrm)
					st.set_uv(Vector2(q[k].z, q[k].y))
					st.add_vertex(q[k])
	extrude_stats.append([n, tri.size() / 3])
	for side in [[x0, -1.0], [x1, 1.0]]:
		for t in range(0, tri.size(), 3):
			var idx := [tri[t], tri[t + 1], tri[t + 2]]
			if side[1] < 0:
				idx.reverse()
			for k in idx:
				st.set_normal(Vector3(side[1], 0, 0))
				st.set_uv(Vector2(inset[k].x, inset[k].y))
				st.add_vertex(Vector3(side[0], inset[k].y, inset[k].x))
	return st.commit()

## points of an arch (z, y) around a wheel centre, from the rear side over the top to the front
static func arch(cz: float, cy: float, r: float, y_cut: float, steps := 10) -> PackedVector2Array:
	var a0 := asin(clampf((y_cut - cy) / r, -1.0, 1.0))
	var out := PackedVector2Array()
	for i in steps + 1:
		var a := lerpf(PI - a0, a0, float(i) / steps)
		out.append(Vector2(cz + cos(a) * r, cy + sin(a) * r))
	return out

## A rectangular chevron panel on a rear face (facing -z) at depth z: background sheet `bg` from
## x = xa (inner edge, towards the centre) to xb (outer edge), y0..y1, with 45° stripes in `fg` that
## rise towards the inner edge. Stripes are clipped to the panel, so nothing pokes out.
static func chevron_panel(B: MeshBatch, bg: Material, fg: Material, xa: float, xb: float, y0: float, y1: float, z: float) -> void:
	var lo := minf(xa, xb)
	var hi := maxf(xa, xb)
	var rect := PackedVector2Array([Vector2(lo, y0), Vector2(hi, y0), Vector2(hi, y1), Vector2(lo, y1)])
	_flat_poly(B, bg, rect, z)
	var h := y1 - y0
	var dir := signf(xa - xb)       # stripes lean towards the inner edge as they rise
	var w := 0.075                  # stripe width (horizontal)
	var period := 0.15
	var c := lo - h - period
	while c < hi + h:
		var stripe := PackedVector2Array([Vector2(c, y0), Vector2(c + w, y0), Vector2(c + w + dir * h, y1), Vector2(c + dir * h, y1)])
		for piece in Geometry2D.intersect_polygons(stripe, rect):
			_flat_poly(B, fg, piece, z - 0.002)
		c += period

static func _circle(cz: float, cy: float, r: float, n := 28) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in n:
		var a := TAU * i / n
		out.append(Vector2(cz + cos(a) * r, cy + sin(a) * r))
	return out

## flat polygon given as (z, y) on the side plane x = `x`, visible from both sides
static func _side_poly(B: MeshBatch, mat: Material, poly: PackedVector2Array, x: float) -> void:
	var tri := Geometry2D.triangulate_polygon(poly)
	if tri.is_empty():
		# concave outlines from polygon clipping can defeat the triangulator: split into convex parts
		var parts := Geometry2D.decompose_polygon_in_convex(poly)
		for part in parts:
			if part.size() >= 3:
				_side_poly(B, mat, part, x)
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for facing in [-1.0, 1.0]:
		for t in range(0, tri.size(), 3):
			var idx := [tri[t], tri[t + 1], tri[t + 2]]
			if facing < 0:
				idx.reverse()
			for k in idx:
				st.set_normal(Vector3(facing, 0, 0))
				st.set_uv(poly[k])
				st.add_vertex(Vector3(x, poly[k].y, poly[k].x))
	B.add_mesh(st.commit(), mat, Transform3D.IDENTITY, Color.WHITE)

## flat polygon in the x/y plane at depth z, visible from both sides (tiny: a few triangles)
static func _flat_poly(B: MeshBatch, mat: Material, poly: PackedVector2Array, z: float) -> void:
	var tri := Geometry2D.triangulate_polygon(poly)
	if tri.is_empty():
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for facing in [-1.0, 1.0]:
		for t in range(0, tri.size(), 3):
			var idx := [tri[t], tri[t + 1], tri[t + 2]]
			# wind each copy so its front side is the one its normal points to (clockwise seen from
			# +facing): the polygon's own orientation doesn't matter then
			var e := (poly[idx[1]] - poly[idx[0]]).cross(poly[idx[2]] - poly[idx[0]])
			if (e > 0.0) == (facing > 0.0):
				idx.reverse()
			for k in idx:
				st.set_normal(Vector3(0, 0, facing))
				st.set_uv(poly[k])
				st.add_vertex(Vector3(poly[k].x, poly[k].y, z))
	B.add_mesh(st.commit(), mat, Transform3D.IDENTITY, Color.WHITE)

## (z, y) rectangle covering the whole height of the truck between z0 and z1
static func _zband(z0: float, z1: float) -> PackedVector2Array:
	return PackedVector2Array([Vector2(z0, -1.0), Vector2(z1, -1.0), Vector2(z1, 3.0), Vector2(z0, 3.0)])

## box at x, y running along z from z0 to z1
static func _zbox(B: MeshBatch, mat: Material, x: float, y: float, w: float, h: float, z0: float, z1: float) -> void:
	B.box(mat, Vector3(x, y, (z0 + z1) / 2), Vector3(w, h, z1 - z0), Color.WHITE)

## square bar of thickness t from a to b (both in body space)
static func _bar(B: MeshBatch, mat: Material, a: Vector3, b: Vector3, t: float) -> void:
	var d := b - a
	if d.length() < 0.01:
		return
	B.add_mesh(U.box(t, t, d.length() + t), mat, Transform3D(Basis.looking_at(d, Vector3.RIGHT if absf(d.normalized().y) > 0.99 else Vector3.UP), (a + b) / 2), Color.WHITE)

## double-sided quad across x0..x1 along the (z, y) segment a-b
static func _xquad(B: MeshBatch, mat: Material, a: Vector2, b: Vector2, x0: float, x1: float) -> void:
	var q := [Vector3(x0, a.y, a.x), Vector3(x1, a.y, a.x), Vector3(x1, b.y, b.x), Vector3(x0, b.y, b.x)]
	var n: Vector3 = (q[1] - q[0]).cross(q[3] - q[0]).normalized()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for facing in [1.0, -1.0]:
		for t in [[0, 1, 2], [0, 2, 3]]:
			var idx: Array = t.duplicate()
			if facing > 0:      # Godot's front faces wind clockwise as seen along -normal
				idx.reverse()
			for k in idx:
				st.set_normal(n * facing)
				st.set_uv(Vector2(q[k].x, q[k].y))
				st.add_vertex(q[k])
	B.add_mesh(st.commit(), mat, Transform3D.IDENTITY, Color.WHITE)

static func rbox(w: float, h: float, d: float, r: float) -> Mesh:
	return Furniture.rbox(w, h, d, r)

# ------------------------------------------------------------------ build
## Builds the model under `T` (the Truck). Returns the parts the truck logic drives.
func build(T: Node3D) -> Dictionary:
	_materials()
	var body := Node3D.new()
	body.name = "Body"
	T.add_child(body)
	var B := MeshBatch.new()
	var P: Dictionary = mats
	var white := Color.WHITE

	# --- cab + hood: one extruded profile with the front wheel arch cut out
	var prof := PackedVector2Array([Vector2(3.0, 0.6), Vector2(3.06, 0.96), Vector2(3.0, 1.2), Vector2(2.7, 1.29), Vector2(1.98, 1.36)])
	prof.append(Vector2(-0.12, BELT))
	prof.append(Vector2(-0.12, SILL))
	for p in arch(FZ, WR, ARCH, SILL):
		prof.append(p)
	# The cab is hollow: the hood and front fenders are one full-width piece ahead of the front door
	# seam; behind it the cab is two side shells (doors' thickness) and a back wall, with the cabin
	# (floor, seats, trim) built inside and open to the glass above. The driver's door (front, +x =
	# the truck's left) is its own panel on a hinge at its front edge, so the opening is real.
	var cab := _zband(CZ - 0.01, DZ1)
	for piece in Geometry2D.clip_polygons(prof, cab):
		B.add_mesh(extrude(piece, -W, W, 0.06), P.paint, Transform3D.IDENTITY, white)
	for piece in Geometry2D.intersect_polygons(prof, cab):
		B.add_mesh(extrude(piece, -W, -W + DOOR_T, 0.02), P.paint, Transform3D.IDENTITY, white)
	for piece in Geometry2D.intersect_polygons(prof, _zband(CZ - 0.01, DZ0)):
		B.add_mesh(extrude(piece, W - DOOR_T, W, 0.02), P.paint, Transform3D.IDENTITY, white)
	B.box(P.paint, Vector3(0, (SILL + BELT) / 2, CZ + 0.035), Vector3(2 * W - 2 * DOOR_T, BELT - SILL, 0.07), white)   # cab back wall
	var D := MeshBatch.new()      # the door, built in body space and hung from its hinge below
	var dband := _zband(DZ0 + DGAP, DZ1 - DGAP)
	for piece in Geometry2D.intersect_polygons(prof, dband):
		D.add_mesh(extrude(piece, W - DOOR_T, W, 0.02), P.paint, Transform3D.IDENTITY, white)
	var dmid := (DZ0 + DZ1) / 2
	D.box(P.interior, Vector3(W - DOOR_T - 0.015, 0.98, dmid), Vector3(0.03, 0.7, DZ1 - DZ0 - 0.06), white)   # door card
	D.box(P.trim, Vector3(W - DOOR_T - 0.05, 1.12, dmid - 0.04), Vector3(0.06, 0.05, 0.4), white)              # armrest
	# --- greenhouse: tinted glass all round, painted roof and pillars. Side windows are flat panels so
	# the driver's door can carry its own window; windscreen and rear glass span the cab.
	var gh := PackedVector2Array([Vector2(1.96, 1.36), Vector2(1.2, 1.9), Vector2(0.02, 1.92), Vector2(-0.1, 1.36)])
	var gx := W - 0.08
	_xquad(B, P.glass, gh[0], gh[1], -gx, gx)
	_xquad(B, P.glass, gh[2], gh[3], -gx, gx)
	_side_poly(B, P.glass, gh, -gx)
	for piece in Geometry2D.clip_polygons(gh, dband):
		_side_poly(B, P.glass, piece, gx)
	for piece in Geometry2D.intersect_polygons(gh, dband):
		_side_poly(D, P.glass, piece, gx)
		# window frame round the door glass (inside the pillars and roof while shut, seen when open)
		for i in piece.size():
			var a: Vector2 = piece[i]
			var b: Vector2 = piece[(i + 1) % piece.size()]
			if a.y > 1.37 or b.y > 1.37:
				if not (a.y < 1.37 and b.y < 1.37):
					_bar(D, P.trim, Vector3(gx, a.y, a.x), Vector3(gx, b.y, b.x), 0.03)
	var roof := PackedVector2Array([Vector2(1.24, 1.88), Vector2(1.16, 1.97), Vector2(0.04, 1.99), Vector2(0.0, 1.9)])
	B.add_mesh(extrude(roof, -W + 0.06, W - 0.06, 0.04), P.paint, Transform3D.IDENTITY, white)
	for s in [-1.0, 1.0]:
		var x: float = s * (W - 0.085)
		# A-pillar along the windscreen edge, B-pillar between the doors, C-pillar at the rear
		var a := Vector3(x, 1.37, 1.96)
		var b := Vector3(x, 1.9, 1.2)
		var pd := b - a
		# rotate the box's +y onto the pillar direction (rotation about x maps y to (0, cos, sin))
		B.add_mesh(U.box(0.07, pd.length(), 0.09), P.paint, Transform3D(Basis(Vector3.RIGHT, atan2(pd.z, pd.y)), (a + b) / 2), white)
		B.box(P.paint, Vector3(x, 1.64, DZ0 - 0.01), Vector3(0.07, 0.56, 0.1), white)
		B.box(P.paint, Vector3(x, 1.64, -0.06), Vector3(0.07, 0.56, 0.12), white)
		# window seals (on the driver's side, the door carries its own length)
		if s < 0:
			B.box(P.trim, Vector3(s * (W - 0.02), 1.385, 0.92), Vector3(0.04, 0.03, 2.1), white)
		else:
			_zbox(B, P.trim, W - 0.02, 1.385, 0.04, 0.03, -0.13, DZ0)
			_zbox(B, P.trim, W - 0.02, 1.385, 0.04, 0.03, DZ1, 1.97)
			_zbox(D, P.trim, W - 0.02, 1.385, 0.04, 0.03, DZ0 + DGAP, DZ1 - DGAP)
	# rear window (cab back) slider frame
	B.box(P.trim, Vector3(0, 1.64, -0.115), Vector3(1.5, 0.04, 0.02), white)
	B.box(P.trim, Vector3(0, 1.64, -0.112), Vector3(0.03, 0.48, 0.02), white)

	# --- door seams, handles, mirrors, cladding, side steps
	for s in [-1.0, 1.0]:
		var xo: float = s * (W + 0.002)
		for z in [DZ1, DZ0, -0.08]:
			B.box(P.trim, Vector3(xo, (SILL + BELT) / 2 + 0.03, z), Vector3(0.004, BELT - SILL - 0.1, 0.012), white)
		# swage line and handles; the front door's handle sits at its trailing edge, away from the hinge
		var DB: MeshBatch = D if s > 0 else B
		if s > 0:
			_zbox(B, P.trim, xo, 0.62, 0.004, 0.012, -0.13, DZ0)
			_zbox(D, P.trim, xo, 0.62, 0.004, 0.012, DZ0 + DGAP, DZ1 - DGAP)
		else:
			B.box(P.trim, Vector3(xo, 0.62, 0.72), Vector3(0.004, 0.012, 1.7), white)
		DB.add_mesh(rbox(0.035, 0.05, 0.2, 0.012), P.trim, Transform3D(Basis.IDENTITY, Vector3(s * (W + 0.02), 1.2, DZ0 + 0.16)), white)
		B.add_mesh(rbox(0.035, 0.05, 0.2, 0.012), P.trim, Transform3D(Basis.IDENTITY, Vector3(s * (W + 0.02), 1.2, 0.06)), white)
		# mirror: arm + housing (body colour) + glass
		B.box(P.trim, Vector3(s * (W + 0.1), 1.42, 1.78), Vector3(0.2, 0.05, 0.08), white)
		B.add_mesh(rbox(0.1, 0.26, 0.2, 0.03), P.paint, Transform3D(Basis.IDENTITY, Vector3(s * (W + 0.24), 1.47, 1.74)), white)
		B.box(P.glass, Vector3(s * (W + 0.24), 1.47, 1.635), Vector3(0.08, 0.22, 0.01), white)
		# lower cladding and side step
		if s > 0:
			_zbox(B, P.trim, W + 0.006, SILL + 0.06, 0.02, 0.12, -0.125, DZ0)
			_zbox(D, P.trim, W + 0.006, SILL + 0.06, 0.02, 0.12, DZ0 + DGAP, 1.425)
		else:
			B.box(P.trim, Vector3(s * (W + 0.006), SILL + 0.06, 0.65), Vector3(0.02, 0.12, 1.55), white)
		B.add_mesh(rbox(0.22, 0.05, 1.5, 0.02), P.steel, Transform3D(Basis.IDENTITY, Vector3(s * (W + 0.12), 0.46, 0.65)), white)
		# wheel-arch flares (black plastic) front and rear
		for wz in [FZ, RZ]:
			var pts := arch(wz, WR, ARCH + 0.07, SILL - 0.02, 12)
			for i in pts.size() - 1:
				var p0 := Vector3(s * (W + 0.03), pts[i].y, pts[i].x)
				var p1 := Vector3(s * (W + 0.03), pts[i + 1].y, pts[i + 1].x)
				var mid := (p0 + p1) / 2
				var dir := (p1 - p0)
				var bas := Basis(Vector3.RIGHT, atan2(-dir.y, dir.z))
				B.add_mesh(U.box(0.07, 0.07, dir.length() + 0.01), P.trim, Transform3D(bas, mid), white)
		# mud flaps behind each wheel
		for wz in [FZ - 0.62, RZ - 0.62]:
			B.box(P.rubber, Vector3(s * 0.92, 0.33, wz), Vector3(0.28, 0.36, 0.02), white)

	# --- livery: one continuous green band with a yellow retro-reflective stripe under it, from the
	# front fender to the tailgate, cut around both wheel-arch flares and the cab/bed gap
	var cuts: Array = [_circle(FZ, WR, ARCH + 0.1), _circle(RZ, WR, ARCH + 0.1),
		PackedVector2Array([Vector2(-0.125, 0.0), Vector2(-0.195, 0.0), Vector2(-0.195, 2.0), Vector2(-0.125, 2.0)])]
	for s in [-1.0, 1.0]:
		var xo: float = s * (W + 0.004)
		for strip in [[P.green, 0.84, 1.16], [P.reflect_yellow, 0.77, 0.83]]:
			var pieces: Array = [PackedVector2Array([Vector2(-2.92, strip[1]), Vector2(2.62, strip[1]), Vector2(2.62, strip[2]), Vector2(-2.92, strip[2])])]
			for c in cuts:
				var next: Array = []
				for piece in pieces:
					next.append_array(Geometry2D.clip_polygons(piece, c))
				pieces = next
			for piece in pieces:
				if s < 0:
					_side_poly(B, strip[0], piece, xo)
					continue
				for bp in Geometry2D.clip_polygons(piece, dband):
					_side_poly(B, strip[0], bp, xo)
				for dp in Geometry2D.intersect_polygons(piece, dband):
					_side_poly(D, strip[0], dp, xo)

	# --- front end: grille, bumper, headlights, fog lights, skid plate
	B.add_mesh(rbox(1.36, 0.38, 0.08, 0.04), P.trim, Transform3D(Basis.IDENTITY, Vector3(0, 0.98, 3.05)), white)
	for i in 4:
		B.box(P.chrome, Vector3(0, 0.86 + i * 0.085, 3.095), Vector3(1.26, 0.025, 0.02), white)
	B.add_mesh(U.cyl(0.075, 0.075, 0.02, 20), P.green, Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(0, 1.0, 3.11)), white)
	B.add_mesh(rbox(2.08, 0.3, 0.3, 0.1), P.trim, Transform3D(Basis.IDENTITY, Vector3(0, 0.62, 3.04)), white)
	B.box(P.steel, Vector3(0, 0.42, 2.98), Vector3(1.1, 0.06, 0.4), white)
	for s in [-1.0, 1.0]:
		# headlight housing + chrome reflector; the lens is the run-time emissive material
		B.add_mesh(rbox(0.46, 0.2, 0.08, 0.05), P.trim, Transform3D(Basis(Vector3.UP, s * -0.12), Vector3(s * 0.73, 1.08, 3.03)), white)
		B.add_mesh(U.cyl(0.07, 0.07, 0.03, 16), P.chrome, Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(s * 0.8, 1.08, 3.075)), white)
		B.add_mesh(U.cyl(0.05, 0.05, 0.03, 12), P.chrome, Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(s * 0.64, 1.08, 3.075)), white)
		B.add_mesh(U.cyl(0.055, 0.055, 0.04, 12), P.lens, Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(s * 0.78, 0.6, 3.19)), white)   # fog light
	# wipers
	for s in [-1.0, 1.0]:
		B.add_mesh(U.box(0.02, 0.02, 0.62), P.trim, Transform3D(Basis(Vector3.UP, s * 0.25 + PI / 2) * Basis(Vector3.RIGHT, -0.15), Vector3(s * 0.35, 1.4, 1.93)), white)

	# --- bed: floor, liner, side walls with the rear arch, rails, tailgate, cross toolbox
	B.box(P.bedliner, Vector3(0, 0.8, -1.55), Vector3(2.0, 0.1, 2.75), white)
	for s in [-1.0, 1.0]:
		var ap := arch(RZ, WR, ARCH, SILL)
		var tail := PackedVector2Array([Vector2(-2.93, BELT), Vector2(-2.93, SILL)])
		var outline := PackedVector2Array([Vector2(-0.2, BELT)])
		outline.append_array(tail)
		# arch from rear (lower z) to front: arch() runs from cz - .. to cz + ..
		for p in ap:
			outline.append(p)
		outline.append(Vector2(-0.2, SILL))
		var xa: float = -W if s < 0 else W - 0.09
		B.add_mesh(extrude(outline, xa, xa + 0.09, 0.025), P.paint, Transform3D.IDENTITY, white)
		B.box(P.bedliner, Vector3(s * (W - 0.12), 1.08, -1.55), Vector3(0.04, 0.55, 2.7), white)
		B.add_mesh(rbox(0.13, 0.05, 2.76, 0.02), P.trim, Transform3D(Basis.IDENTITY, Vector3(s * (W - 0.04), BELT + 0.02, -1.56)), white)
		# stake pockets
		for z in [-0.5, -2.6]:
			B.box(P.trim, Vector3(s * (W - 0.04), BELT + 0.045, z), Vector3(0.06, 0.01, 0.08), white)
	# bed front wall + tailgate with handle and chevrons
	B.box(P.paint, Vector3(0, 0.97, -0.17), Vector3(2.0, 0.82, 0.06), white)
	B.add_mesh(rbox(2.02, 0.8, 0.07, 0.02), P.paint, Transform3D(Basis.IDENTITY, Vector3(0, 0.98, -2.93)), white)
	B.add_mesh(rbox(0.3, 0.07, 0.04, 0.015), P.trim, Transform3D(Basis.IDENTITY, Vector3(0, 1.22, -2.975)), white)
	# rear chevron panels either side of the plate: yellow retro-reflective sheet with red stripes
	# clipped to the panel, slanting up towards the centre (an upward-pointing chevron)
	for side in [-1.0, 1.0]:
		chevron_panel(B, P.reflect_yellow, P.reflect_red, side * 0.3, side * 0.84, 0.6, 0.92, -2.968)
	# rear bumper with step and tow hitch
	B.add_mesh(rbox(2.06, 0.18, 0.24, 0.06), P.trim, Transform3D(Basis.IDENTITY, Vector3(0, 0.55, -3.0)), white)   # black step bumper
	B.box(P.trim, Vector3(0, 0.45, -3.1), Vector3(0.12, 0.08, 0.25), white)
	B.add_mesh(U.sphere(0.045, 10, 6), P.chrome, Transform3D(Basis.IDENTITY, Vector3(0, 0.52, -3.2)), white)
	# cross-bed tool box (aluminium tread plate) right behind the cab
	B.add_mesh(rbox(1.96, 0.42, 0.55, 0.03), P.alloy, Transform3D(Basis.IDENTITY, Vector3(0, BELT + 0.16, -0.48)), white)
	for s in [-1.0, 1.0]:
		B.box(P.trim, Vector3(s * 0.55, BELT + 0.28, -0.205), Vector3(0.18, 0.03, 0.01), white)
	# headache rack behind the cab, carries the roof light bar mount
	for s in [-1.0, 1.0]:
		B.add_mesh(U.cyl(0.03, 0.03, 0.62, 8), P.trim, Transform3D(Basis.IDENTITY, Vector3(s * 0.93, BELT + 0.31, -0.2)), white)
	B.add_mesh(U.cyl(0.03, 0.03, 1.86, 8), P.trim, Transform3D(Basis(Vector3.FORWARD, PI / 2), Vector3(0, BELT + 0.62, -0.2)), white)
	# roof light bar: black base + feet; the amber modules are run-time materials
	B.add_mesh(rbox(1.5, 0.06, 0.32, 0.03), P.trim, Transform3D(Basis.IDENTITY, Vector3(0, 2.02, 0.6)), white)
	for s in [-1.0, 1.0]:
		B.box(P.trim, Vector3(s * 0.62, 2.0, 0.6), Vector3(0.06, 0.04, 0.36), white)
	# antenna
	B.add_mesh(U.cyl(0.006, 0.01, 0.7, 4), P.trim, Transform3D(Basis(Vector3.RIGHT, -0.15), Vector3(-0.75, 2.3, 1.05)), white)

	# --- interior (seen through the glass): dash, wheel, seats, screen
	B.add_mesh(rbox(1.9, 0.28, 0.5, 0.08), P.interior, Transform3D(Basis.IDENTITY, Vector3(0, 1.28, 1.62)), white)
	B.add_mesh(rbox(0.5, 0.16, 0.06, 0.02), P.trim, Transform3D(Basis(Vector3.RIGHT, -0.3), Vector3(0.45, 1.44, 1.42)), white)
	var tor := TorusMesh.new()
	tor.inner_radius = 0.16
	tor.outer_radius = 0.19
	tor.rings = 18
	tor.ring_segments = 6
	B.add_mesh(tor, P.trim, Transform3D(Basis(Vector3.RIGHT, PI / 2 - 0.45), Vector3(0.45, 1.33, 1.28)), white)
	B.add_mesh(U.cyl(0.03, 0.03, 0.3, 8), P.trim, Transform3D(Basis(Vector3.RIGHT, PI / 2 - 0.45), Vector3(0.45, 1.3, 1.4)), white)
	B.box(P.trim, Vector3(0, 1.0, 1.1), Vector3(0.2, 0.68, 0.6), white)        # centre console, down to the floor
	# cabin shell, seen through the glass and the open driver's door: floor mat, door sill, footwell,
	# trim on the back wall and on every side panel, rear bench
	var cw := 2 * W - 2 * DOOR_T - 0.02
	var cmid := (CZ + 0.07 + DZ1) / 2
	B.box(P.rubber, Vector3(0, SILL + 0.05, cmid), Vector3(cw, 0.1, DZ1 - CZ - 0.07), white)
	_zbox(B, P.paint, W - DOOR_T - 0.05, SILL + 0.07, 0.09, 0.14, DZ0, 1.42)
	B.box(P.interior, Vector3(0, 0.9, DZ1 - 0.02), Vector3(cw, 0.52, 0.03), white)
	B.box(P.interior, Vector3(0, 1.0, CZ + 0.085), Vector3(cw, 0.72, 0.03), white)
	B.box(P.interior, Vector3(-W + DOOR_T + 0.015, 0.98, cmid), Vector3(0.03, 0.7, DZ1 - CZ - 0.13), white)
	_zbox(B, P.interior, W - DOOR_T - 0.015, 0.98, 0.03, 0.7, CZ + 0.1, DZ0 - 0.03)
	B.add_mesh(rbox(1.8, 0.12, 0.32, 0.05), P.seat, Transform3D(Basis.IDENTITY, Vector3(0, 0.98, 0.2)), white)   # rear bench
	B.box(P.trim, Vector3(0, 0.8, 0.18), Vector3(1.7, 0.3, 0.26), white)
	for s in [-1.0, 1.0]:
		B.add_mesh(rbox(0.5, 0.12, 0.52, 0.05), P.seat, Transform3D(Basis.IDENTITY, Vector3(s * 0.45, 0.98, 0.75)), white)
		B.box(P.trim, Vector3(s * 0.45, 0.8, 0.78), Vector3(0.36, 0.3, 0.4), white)   # seat base
		B.add_mesh(rbox(0.5, 0.62, 0.12, 0.05), P.seat, Transform3D(Basis(Vector3.RIGHT, -0.18), Vector3(s * 0.45, 1.33, 0.47)), white)
		B.add_mesh(rbox(0.26, 0.17, 0.1, 0.04), P.seat, Transform3D(Basis.IDENTITY, Vector3(s * 0.45, 1.75, 0.41)), white)
	B.add_mesh(rbox(1.8, 0.45, 0.1, 0.05), P.seat, Transform3D(Basis(Vector3.RIGHT, -0.12), Vector3(0, 1.3, 0.02)), white)   # rear bench back
	# Saudi plates: front and rear
	for pz in [[3.2, 0.0], [-3.13, PI]]:
		B.add_mesh(U.box(0.52, 0.13, 0.012), P.plate, Transform3D(Basis(Vector3.UP, pz[1]), Vector3(0, 0.64 if pz[0] > 0 else 0.75, pz[0])), white)
	B.build(body, true, "TruckBody")
	# the door hangs from a hinge on its front edge; its meshes keep their body-space coordinates
	var hinge := Node3D.new()
	hinge.name = "DriverDoor"
	hinge.position = Vector3(W, 0, DZ1)
	body.add_child(hinge)
	var door_inner := Node3D.new()
	door_inner.position = -hinge.position
	hinge.add_child(door_inner)
	D.build(door_inner, true, "TruckDoor")

	# --- run-time materials (headlights, tail/brake, reverse, indicators, beacons)
	var parts := {"body": body, "door": hinge, "door_inner": door_inner}
	var head := U.emissive(Color("#fffbe8"), 0.0)
	head.albedo_color = Color("#dfe6ea")
	var tail := U.emissive(Color("#ff2020"), 0.3)
	tail.albedo_color = Color("#6a1010")
	var rev := U.emissive(Color("#ffffff"), 0.0)
	rev.albedo_color = Color("#c9ccd0")
	var ind := U.emissive(Color("#ff9a10"), 0.0)
	ind.albedo_color = Color("#7a4a10")
	parts.head_mat = head
	parts.tail_mat = tail
	parts.rev_mat = rev
	parts.ind_mats = [ind, ind.duplicate()]   # [right, left]
	var L := MeshBatch.new()
	for s in [-1.0, 1.0]:
		L.add_mesh(rbox(0.3, 0.12, 0.03, 0.04), head, Transform3D(Basis(Vector3.UP, s * -0.12), Vector3(s * 0.72, 1.08, 3.07)), white)
		L.add_mesh(U.box(0.38, 0.025, 0.01), head, Transform3D(Basis(Vector3.UP, s * -0.12), Vector3(s * 0.73, 0.99, 3.075)), white)   # DRL strip
		# tail cluster: red (tail/brake) over amber (indicator) over white (reverse)
		L.add_mesh(rbox(0.12, 0.26, 0.05, 0.02), tail, Transform3D(Basis.IDENTITY, Vector3(s * 0.94, 1.18, -2.95)), white)
		L.add_mesh(rbox(0.12, 0.1, 0.05, 0.02), parts.ind_mats[0 if s < 0 else 1], Transform3D(Basis.IDENTITY, Vector3(s * 0.94, 0.99, -2.95)), white)
		L.add_mesh(rbox(0.12, 0.1, 0.05, 0.02), rev, Transform3D(Basis.IDENTITY, Vector3(s * 0.94, 0.88, -2.95)), white)
		# front indicator at the headlight's outer corner and a side repeater on the fender
		L.add_mesh(rbox(0.1, 0.06, 0.03, 0.02), parts.ind_mats[0 if s < 0 else 1], Transform3D(Basis.IDENTITY, Vector3(s * 0.95, 1.08, 3.03)), white)
		L.add_mesh(rbox(0.02, 0.04, 0.08, 0.01), parts.ind_mats[0 if s < 0 else 1], Transform3D(Basis.IDENTITY, Vector3(s * (W + 0.006), 1.15, 2.4)), white)
	# third brake light on the cab roof
	L.add_mesh(U.box(0.4, 0.04, 0.02), tail, Transform3D(Basis.IDENTITY, Vector3(0, 1.95, -0.04)), white)
	L.build(body, false, "TruckLights")
	# amber LED light-bar modules
	var beacons := []
	var Bm := MeshBatch.new()
	for i in 4:
		var m := U.emissive(Color("#ffa21a"), 0.0)
		m.albedo_color = Color("#553300")
		beacons.append(m)
		Bm.add_mesh(rbox(0.33, 0.09, 0.26, 0.03), m, Transform3D(Basis.IDENTITY, Vector3(-0.54 + i * 0.36, 2.09, 0.6)), white)
	Bm.build(body, false, "LightBar")
	parts.beacon_mats = beacons

	# --- wheels: rounded tyre (tread cylinder + shoulder tori), 6-spoke alloy, hub, lug nuts
	var wheels := []
	var tread := U.cyl(WR - 0.02, WR - 0.02, 0.24, 28)
	var shoulder := TorusMesh.new()
	shoulder.inner_radius = WR - 0.16
	shoulder.outer_radius = WR
	shoulder.rings = 28
	shoulder.ring_segments = 8
	var dish := U.cyl(0.27, 0.27, 0.05, 24)
	var hub := U.cyl(0.075, 0.09, 0.08, 12)
	var lug := U.cyl(0.014, 0.014, 0.03, 6)
	for w in [[0.98, FZ, true], [-0.98, FZ, true], [0.98, RZ, false], [-0.98, RZ, false]]:
		var sg := Node3D.new()
		sg.position = Vector3(w[0], WR, w[1])
		T.add_child(sg)
		var spin := Node3D.new()
		sg.add_child(spin)
		var out_x: float = signf(w[0])   # outer face direction
		var WB := MeshBatch.new()
		var ax := Basis(Vector3.FORWARD, PI / 2)   # cylinder axis -> x
		WB.add_mesh(tread, P.rubber, Transform3D(ax, Vector3.ZERO), white)
		for sx in [-1.0, 1.0]:
			WB.add_mesh(shoulder, P.rubber, Transform3D(ax, Vector3(sx * 0.085, 0, 0)), white)
		WB.add_mesh(dish, P.steel, Transform3D(ax, Vector3(out_x * 0.1, 0, 0)), Color(0.45, 0.45, 0.47))   # dark barrel so the spokes read
		for k in 6:
			var a := k * TAU / 6.0
			var sb := Basis(Vector3.RIGHT, a)
			WB.add_mesh(U.box(0.03, 0.2, 0.07), P.alloy, Transform3D(sb, Vector3(out_x * 0.13, 0, 0) + sb * Vector3(0, 0.14, 0)), white)
			WB.add_mesh(lug, P.chrome, Transform3D(ax, Vector3(out_x * 0.16, 0, 0) + sb * Vector3(0, 0.055, 0)), white)
		WB.add_mesh(hub, P.chrome, Transform3D(Basis(Vector3.FORWARD, -out_x * PI / 2), Vector3(out_x * 0.15, 0, 0)), white)
		WB.add_mesh(U.cyl(0.2, 0.2, 0.2, 16), P.trim, Transform3D(ax, Vector3(-out_x * 0.02, 0, 0)), white)   # brake drum / inner shadow
		WB.build(spin, true, "Wheel")
		wheels.append({"steer": sg, "spin": spin, "front": w[2]})
	parts.wheels = wheels
	return parts
