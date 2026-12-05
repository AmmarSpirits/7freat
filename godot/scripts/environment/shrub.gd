class_name Shrub
## Low ornamental shrubs (conocarpus / boxwood-like clipped mounds and loose desert shrubs) for planting
## beds, planters and verges. Leaf-card foliage (ShadeTree's alpha leaf material and crown cards at
## shrub scale) over a dark leafy core, so the mound reads as dense foliage, not a smooth blob.

static var _core: Mesh

## Adds one shrub centred on the ground point `p`, radius `r`, height factor `flat` (0.6 = low mound).
static func add(B: MeshBatch, M: Dictionary, p: Vector3, r: float, tint: Color, flat := 0.72, spin := 0.0) -> void:
	if _core == null:
		_core = U.sphere(1.0, 8, 5)
	var h := r * flat
	# dark inner mass (self-shadowed foliage seen through the gaps)
	B.add_mesh(_core, M.plain, Transform3D(Basis.IDENTITY.scaled(Vector3(r * 0.82, h * 0.8, r * 0.82)), p + Vector3(0, h * 0.75, 0)), tint.darkened(0.55))
	# leaf cards
	var cb := Basis(Vector3.UP, spin).scaled(Vector3(r * 1.05, h * 1.05, r * 1.05))
	B.add_mesh(ShadeTree.crown_mesh(int(absf(spin) * 10.0) % 3), M.tree_leaf, Transform3D(cb, p + Vector3(0, h * 0.85, 0)), tint)
