class_name MeshBatch
extends RefCounted
## Merges many small static pieces (boxes, cylinders, cones...) into one ArrayMesh per material,
## with per-piece vertex colours and world-scaled UV tiling. Keeps the city at a few dozen draw calls.

var lists := {}            # material -> {v, n, uv, c, i}
static var profile := false   # dev (--meshprof): attribute triangles to the calling script line
static var flip_audit := {}   # dev (--visaudit): caller line -> [flipped, triangles] of pieces added with inverted faces
static var flip_on := "--autotest" in OS.get_cmdline_user_args()
static var _fsign := 0.0
var prof := {}

func _note(tris: int) -> void:
	var st := get_stack()
	var k := 2
	while k < st.size() - 1 and (str(st[k].source).ends_with("mesh_batch.gd") or st[k].function == "put"):
		k += 1
	if k < st.size():
		var key := "%s:%d %s" % [str(st[k].source).get_file(), st[k].line, st[k].function]
		prof[key] = int(prof.get(key, 0)) + tris
var _cache := {}           # primitive mesh -> arrays

func _bucket(mat: Material) -> Dictionary:
	if not lists.has(mat):
		lists[mat] = {"v": PackedVector3Array(), "n": PackedVector3Array(), "uv": PackedVector2Array(), "c": PackedColorArray(), "i": PackedInt32Array()}
	return lists[mat]

func _arrays(mesh: Mesh) -> Array:
	if not _cache.has(mesh):
		_cache[mesh] = mesh.surface_get_arrays(0)
	return _cache[mesh]

## Generic: any mesh (surface 0) placed with a transform.
## keep_colors: use the mesh's own vertex colours (when it has them) instead of `color`
func add_mesh(mesh: Mesh, mat: Material, xf: Transform3D, color := Color.WHITE, uv_scale := Vector2.ONE, keep_colors := false) -> void:
	var a := _arrays(mesh)
	var cols = a[Mesh.ARRAY_COLOR] if keep_colors else null
	if cols != null and cols.size() == 0:
		cols = null
	var b := _bucket(mat)
	var base: int = b.v.size()
	var verts: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var uvs = a[Mesh.ARRAY_TEX_UV]
	var basis := xf.basis
	var nb := basis.inverse().transposed()
	for k in verts.size():
		b.v.append(xf * verts[k])
		b.n.append((nb * norms[k]).normalized())
		b.uv.append((uvs[k] * uv_scale) if uvs != null and uvs.size() > k else Vector2.ZERO)
		b.c.append(cols[k] if cols != null else color)
	var idx = a[Mesh.ARRAY_INDEX]
	if profile:
		_note((idx.size() if idx != null and idx.size() > 0 else verts.size()) / 3)
	# a mirroring transform (negative determinant, e.g. scale -1 for a left/right pair) flips the
	# winding: without swapping two corners of every triangle the part renders inside out (its outer
	# faces culled, so it looks hollow / see-through)
	var mirror := basis.determinant() < 0.0
	var i_start: int = b.i.size()
	if idx != null and idx.size() > 0:
		for k in range(0, idx.size() - 2, 3):
			b.i.append(base + idx[k])
			b.i.append(base + idx[k + 2 if mirror else k + 1])
			b.i.append(base + idx[k + 1 if mirror else k + 2])
	else:
		for k in range(0, verts.size() - 2, 3):
			b.i.append(base + k)
			b.i.append(base + (k + 2 if mirror else k + 1))
			b.i.append(base + (k + 1 if mirror else k + 2))
	if flip_on and not (mat is BaseMaterial3D and (mat as BaseMaterial3D).cull_mode != BaseMaterial3D.CULL_BACK):
		_flip_check(b, i_start)

## Box with UVs in metres / tile (so facade windows and paving keep their real size).
func box(mat: Material, pos: Vector3, size: Vector3, color := Color.WHITE, ry := 0.0, tile := Vector2.ZERO, basis_extra := Basis.IDENTITY) -> void:
	var b := _bucket(mat)
	# negative sizes would turn the box inside out (normals out, winding in): use the magnitude
	var hx := absf(size.x) * 0.5
	var hy := absf(size.y) * 0.5
	var hz := absf(size.z) * 0.5
	var basis := Basis(Vector3.UP, ry) * basis_extra
	var mirror := basis.determinant() < 0.0
	var xf := Transform3D(basis, pos)
	# faces: normal, u axis, v axis (v points down so textures are upright)
	var faces := [
		[Vector3(1, 0, 0), Vector3(0, 0, -1), Vector3(0, -1, 0), hz, hy, hx],
		[Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, -1, 0), hz, hy, hx],
		[Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, -1, 0), hx, hy, hz],
		[Vector3(0, 0, -1), Vector3(-1, 0, 0), Vector3(0, -1, 0), hx, hy, hz],
		[Vector3(0, 1, 0), Vector3(1, 0, 0), Vector3(0, 0, 1), hx, hz, hy],
		[Vector3(0, -1, 0), Vector3(1, 0, 0), Vector3(0, 0, -1), hx, hz, hy],
	]
	for f in faces:
		var n: Vector3 = f[0]
		var u: Vector3 = f[1]
		var v: Vector3 = f[2]
		var hu: float = f[3]
		var hv: float = f[4]
		var hn: float = f[5]
		var base: int = b.v.size()
		var c := n * hn
		var corners := [c - u * hu - v * hv, c + u * hu - v * hv, c + u * hu + v * hv, c - u * hu + v * hv]
		var uvc := [Vector2(0, 0), Vector2(hu * 2, 0), Vector2(hu * 2, hv * 2), Vector2(0, hv * 2)]
		var wn := (basis * n).normalized()
		for k in 4:
			b.v.append(xf * corners[k])
			b.n.append(wn)
			var t: Vector2 = uvc[k]
			b.uv.append(Vector2(t.x / tile.x, t.y / tile.y) if tile.x > 0 else t / Vector2(hu * 2, hv * 2))
			b.c.append(color)
		# Godot front faces are clockwise as seen from outside
		if mirror:
			b.i.append_array(PackedInt32Array([base, base + 2, base + 1, base, base + 3, base + 2]))
		else:
			b.i.append_array(PackedInt32Array([base, base + 1, base + 2, base, base + 2, base + 3]))

## Horizontal quad (top face only), UV in world metres / tile.
func quad_y(mat: Material, x0: float, z0: float, x1: float, z1: float, y: float, color := Color.WHITE, tile := 4.0) -> void:
	var b := _bucket(mat)
	var base: int = b.v.size()
	for p in [Vector3(x0, y, z0), Vector3(x1, y, z0), Vector3(x1, y, z1), Vector3(x0, y, z1)]:
		b.v.append(p)
		b.n.append(Vector3.UP)
		b.uv.append(Vector2(p.x, p.z) / tile)
		b.c.append(color)
	b.i.append_array(PackedInt32Array([base, base + 1, base + 2, base, base + 2, base + 3]))

func _flip_check(b: Dictionary, i0: int) -> void:
	if _fsign == 0.0:
		var bm := BoxMesh.new()
		var a := bm.get_mesh_arrays()
		var ii: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		var vv: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var nv: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		_fsign = signf((vv[ii[1]] - vv[ii[0]]).cross(vv[ii[2]] - vv[ii[0]]).dot(nv[ii[0]]))
	var bad := 0
	var n := 0
	for t in range(i0, b.i.size() - 2, 3):
		var p0: Vector3 = b.v[b.i[t]]
		var g: Vector3 = (b.v[b.i[t + 1]] - p0).cross(b.v[b.i[t + 2]] - p0)
		if g.length_squared() < 1e-12:
			continue
		n += 1
		var vn: Vector3 = b.n[b.i[t]] + b.n[b.i[t + 1]] + b.n[b.i[t + 2]]
		if g.normalized().dot(vn.normalized()) * _fsign < -0.2:
			bad += 1
	if bad > 0:
		var st := get_stack()
		var k := 2
		while k < st.size() - 1 and (str(st[k].source).ends_with("mesh_batch.gd") or st[k].function in ["put", "bx", "rbox"]):
			k += 1
		var key := "%s:%d %s" % [str(st[k].source).get_file(), st[k].line, st[k].function] if k < st.size() else "?"
		var e: Array = flip_audit.get(key, [0, 0])
		flip_audit[key] = [e[0] + bad, e[1] + n]

func is_empty() -> bool:
	return lists.is_empty()

func build(parent: Node, shadow := true, name := "Batch") -> Array:
	var out := []
	if profile and not prof.is_empty():
		var keys := prof.keys()
		keys.sort_custom(func(x, y): return prof[x] > prof[y])
		var total := 0
		for k in keys:
			total += prof[k]
		print("[MESHPROF] %s: %d triangles from add_mesh" % [name, total])
		for k in keys.slice(0, 25):
			print("[MESHPROF]   %7d  %s" % [prof[k], k])
		prof.clear()
	for mat in lists:
		var b: Dictionary = lists[mat]
		if b.v.is_empty():
			continue
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = b.v
		arr[Mesh.ARRAY_NORMAL] = b.n
		arr[Mesh.ARRAY_TEX_UV] = b.uv
		arr[Mesh.ARRAY_COLOR] = b.c
		arr[Mesh.ARRAY_INDEX] = b.i
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		m.surface_set_material(0, mat)
		var mi := MeshInstance3D.new()
		mi.name = name
		mi.mesh = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mi)
		out.append(mi)
	lists.clear()
	return out
