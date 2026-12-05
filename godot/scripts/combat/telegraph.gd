class_name Telegraph
extends MeshInstance3D
## Ground warning for an incoming attack (disc, cone sector or strip). It fills from the centre outwards over
## its wind-up time, so the player can read both WHERE and WHEN the hit lands, then flashes and fades.
## Created with Telegraph.disc / cone / strip; frees itself.

static var _shader: Shader

var dur := 1.0
var t := 0.0
var hold := 0.18
var mat: ShaderMaterial

static func _mk(parent: Node, mesh: Mesh, mode: int, wind: float, col: Color) -> Telegraph:
	if _shader == null:
		_shader = load("res://assets/shaders/telegraph.gdshader")
	var n := Telegraph.new()
	n.mesh = mesh
	n.mat = ShaderMaterial.new()
	n.mat.shader = _shader
	n.mat.set_shader_parameter("mode", mode)
	n.mat.set_shader_parameter("col", col)
	n.material_override = n.mat
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.dur = maxf(0.05, wind)
	n.sorting_offset = 2.0
	parent.add_child(n)
	return n

static func _flat(p: Vector3) -> Vector3:
	var y: float = Game.world.ground_height(p.x, p.z) if Game.world else p.y
	return Vector3(p.x, maxf(p.y, y) + 0.06, p.z)

static func disc(parent: Node, at: Vector3, r: float, wind: float, col := Color(1.0, 0.18, 0.08)) -> Telegraph:
	var q := PlaneMesh.new()
	q.size = Vector2(r * 2, r * 2)
	var n := _mk(parent, q, 0, wind, col)
	n.global_position = _flat(at)
	return n

## sector of `half` radians around `dir` (horizontal), radius r, apex at `at`
static func cone(parent: Node, at: Vector3, dir: Vector3, r: float, half: float, wind: float, col := Color(1.0, 0.18, 0.08)) -> Telegraph:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var seg := 16
	for i in seg:
		var a0 := -half + 2 * half * i / seg
		var a1 := -half + 2 * half * (i + 1) / seg
		for v in [[0.5, 0.0, 0.0], [float(i) / seg, 1.0, a0], [float(i + 1) / seg, 1.0, a1]]:
			st.set_uv(Vector2(v[0], v[1]))
			st.add_vertex(Vector3(sin(v[2]) * r * v[1], 0, cos(v[2]) * r * v[1]))
	var n := _mk(parent, st.commit(), 1, wind, col)
	n.global_position = _flat(at)
	n.rotation.y = atan2(dir.x, dir.z)
	return n

## strip of width w from `a` to `b` (fills from a to b)
static func strip(parent: Node, a: Vector3, b: Vector3, w: float, wind: float, col := Color(1.0, 0.18, 0.08)) -> Telegraph:
	var L := Vector2(b.x - a.x, b.z - a.z).length()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var P := [Vector3(-w / 2, 0, 0), Vector3(w / 2, 0, 0), Vector3(w / 2, 0, L), Vector3(-w / 2, 0, L)]
	var UV := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
	for k in [0, 2, 1, 0, 3, 2]:
		st.set_uv(UV[k])
		st.add_vertex(P[k])
	var n := _mk(parent, st.commit(), 1, wind, col)
	n.global_position = _flat(a)
	n.rotation.y = atan2(b.x - a.x, b.z - a.z)
	return n

func _process(dt: float) -> void:
	t += dt
	var k := clampf(t / dur, 0.0, 1.0)
	mat.set_shader_parameter("fill", k)
	if t > dur:
		mat.set_shader_parameter("alpha", clampf(1.0 - (t - dur) / hold, 0.0, 1.0))
	if t > dur + hold:
		queue_free()
