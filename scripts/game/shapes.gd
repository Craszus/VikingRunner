class_name Shapes
## Primitive meshes with flat colours. Meshes and materials are cached and shared.

const GROUND := Color(0.45, 0.45, 0.47)
const LINE := Color(0.7, 0.7, 0.72)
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


static func material(color: Color) -> StandardMaterial3D:
	if not _materials.has(color):
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.roughness = 1.0
		m.metallic_specular = 0.1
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
