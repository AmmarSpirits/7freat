class_name FX
extends Node3D
## Lightweight CPU particle bursts rendered with two MultiMeshes (normal + additive glow).
## burst("dust", pos, count) — dust, gravel, asphalt, concrete, water, spark, weld, flare, hit.

const MAXP := 700
const TYPES := {
	"dust": [Color(0.5, 0.38, 0.25), 1.6, 2.2, 0.9, -6.0, false, 0.16],
	"gravel": [Color(0.55, 0.54, 0.5), 1.4, 2.5, 0.8, -9.0, false, 0.08],
	"asphalt": [Color(0.12, 0.12, 0.13), 1.2, 1.6, 0.8, -8.0, false, 0.08],
	"concrete": [Color(0.78, 0.77, 0.74), 1.0, 1.2, 0.9, -7.0, false, 0.12],
	"water": [Color(0.55, 0.7, 0.8), 1.4, 3.5, 1.0, -9.0, false, 0.07],
	"spark": [Color(1.0, 0.7, 0.25), 3.5, 3.0, 0.45, -12.0, true, 0.05],
	"weld": [Color(0.7, 0.85, 1.0), 2.5, 2.0, 0.3, -10.0, true, 0.05],
	"flare": [Color(1.0, 0.25, 0.15), 0.6, 1.8, 0.7, 1.0, true, 0.12],
	"hit": [Color(0.25, 0.3, 0.12), 3.0, 2.5, 0.6, -10.0, false, 0.08],
}

class Pool:
	var mm: MultiMesh
	var pos := PackedVector3Array()
	var vel := PackedVector3Array()
	var life := PackedFloat32Array()
	var grav := PackedFloat32Array()
	var size := PackedFloat32Array()
	var n := 0
	var active := 0

var pools := []

func _ready() -> void:
	for additive in [false, true]:
		var p := Pool.new()
		p.mm = MultiMesh.new()
		p.mm.transform_format = MultiMesh.TRANSFORM_3D
		p.mm.use_colors = true
		var q := QuadMesh.new()
		q.size = Vector2(1, 1)
		p.mm.mesh = q
		p.mm.instance_count = MAXP
		p.pos.resize(MAXP)
		p.vel.resize(MAXP)
		p.life.resize(MAXP)
		p.grav.resize(MAXP)
		p.size.resize(MAXP)
		for i in MAXP:
			p.mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3(0, -999, 0)))
		var mat := StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		mat.billboard_keep_scale = true
		mat.albedo_texture = U.tex("glow")
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		if additive:
			mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = p.mm
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.custom_aabb = AABB(Vector3(-1000, -100, -1000), Vector3(2000, 400, 2000))
		add_child(mi)
		pools.append(p)

func burst(type: String, at: Vector3, count: int) -> void:
	if not TYPES.has(type):
		return
	var T: Array = TYPES[type]
	var p: Pool = pools[1 if T[5] else 0]
	for i in count:
		var k := p.n % MAXP
		p.n += 1
		p.pos[k] = at + Vector3(randf_range(-0.15, 0.15), 0, randf_range(-0.15, 0.15))
		p.vel[k] = Vector3(randf_range(-1, 1) * T[1], randf_range(0.3, 1.0) * T[2], randf_range(-1, 1) * T[1])
		p.life[k] = T[3] * randf_range(0.6, 1.2)
		p.grav[k] = T[4]
		p.size[k] = T[6] * randf_range(0.7, 1.5)
		var j := randf_range(0.85, 1.15)
		var c: Color = T[0]
		p.mm.set_instance_color(k, Color(c.r * j, c.g * j, c.b * j, 0.95))
	p.active = MAXP

func update(dt: float) -> void:
	for p: Pool in pools:
		if p.active <= 0:
			continue
		var alive := 0
		for k in MAXP:
			if p.life[k] <= 0:
				continue
			p.life[k] -= dt
			if p.life[k] <= 0:
				p.mm.set_instance_transform(k, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3(0, -999, 0)))
				continue
			alive += 1
			var v := p.vel[k]
			v.y += p.grav[k] * dt
			p.vel[k] = v
			p.pos[k] += v * dt
			var s := p.size[k] * (0.6 + minf(1.0, p.life[k] * 2.0) * 0.6)
			p.mm.set_instance_transform(k, Transform3D(Basis.from_scale(Vector3(s, s, s)), p.pos[k]))
		p.active = alive
