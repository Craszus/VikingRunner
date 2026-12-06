class_name Shapes
## Primitive meshes with flat colours. Meshes and materials are cached and shared.

const GROUND := Color(0.6, 0.42, 0.25)
const LINE := Color(0.36, 0.24, 0.14)
const JUMP := Color(1.0, 0.55, 0.05)
const SLIDE := Color(0.55, 0.2, 0.8)
const BLOCK := Color(0.85, 0.12, 0.1)
const HAZARD := Color(1.0, 0.92, 0.0)
const COIN := Color(1.0, 0.82, 0.15)
const PLAYER := Color(0.15, 0.4, 0.95)
const TROLL := Color(0.08, 0.3, 0.1)
const HOUSE := Color(0.42, 0.3, 0.2)
const ROOF := Color(0.25, 0.17, 0.12)
const GATE := Color(0.2, 0.95, 1.0)
const HOLE_EDGE := Color(0.15, 0.15, 0.17)

static var _materials := {}
static var _meshes := {}
static var _glows := {}
static var _two_sided := {}
static var _coin_pool: Array[MeshInstance3D] = []


static func material(color: Color) -> StandardMaterial3D:
	if not _materials.has(color):
		# Cartoon shading: a hard edge between light and shadow, no shine,
		# and a soft rim on the edges (the shadow colour comes from the
		# cool ambient light, the lit side from the warm sun).
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.roughness = 1.0
		m.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
		m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
		m.rim_enabled = true
		m.rim = 0.35
		m.rim_tint = 0.6
		_materials[color] = m
	return _materials[color]


## Unshaded, glowing colour; alpha below 1 makes it see-through.
static func glow(color: Color, alpha: float) -> StandardMaterial3D:
	var key := Color(color, alpha)
	if not _glows.has(key):
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = key
		if alpha < 1.0:
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
		_glows[key] = m
	return _glows[key]


## Like material(), but drawn from both sides (road seen from below).
static func two_sided(color: Color) -> StandardMaterial3D:
	if not _two_sided.has(color):
		var m: StandardMaterial3D = material(color).duplicate()
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		_two_sided[color] = m
	return _two_sided[color]


static func box(size: Vector3, color: Color) -> MeshInstance3D:
	var key := ["box", size, color]
	if not _meshes.has(key):
		var mesh := BoxMesh.new()
		mesh.size = size
		mesh.material = material(color)
		_meshes[key] = mesh
	return _instance(_meshes[key])


## A box of any size from one shared unit mesh, scaled. For sizes that vary
## (lengths, heights): a mesh per size would mean a new GPU upload each time.
static func sized_box(size: Vector3, color: Color, at: Transform3D) -> MeshInstance3D:
	var node := box(Vector3.ONE, color)
	node.transform = at * Transform3D(Basis.from_scale(size), Vector3.ZERO)
	return node


## A coin, reused from a pool when one is free.
static func coin() -> MeshInstance3D:
	if not _coin_pool.is_empty():
		var node: MeshInstance3D = _coin_pool.pop_back()
		node.visible = true
		return node
	var made := cylinder(0.3, 0.08, COIN)
	made.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return made


## Back to the pool; the caller has taken it out of the tree.
static func return_coin(node: MeshInstance3D) -> void:
	_coin_pool.append(node)


## Coins outside the tree are not freed with it.
static func free_coin_pool() -> void:
	for node in _coin_pool:
		node.free()
	_coin_pool.clear()


static func cylinder(radius: float, height: float, color: Color) -> MeshInstance3D:
	var key := ["cyl", radius, height, color]
	if not _meshes.has(key):
		var mesh := CylinderMesh.new()
		mesh.top_radius = radius
		mesh.bottom_radius = radius
		mesh.height = height
		mesh.radial_segments = 16
		mesh.material = material(color)
		_meshes[key] = mesh
	return _instance(_meshes[key])


static func _instance(mesh: Mesh) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	return node
