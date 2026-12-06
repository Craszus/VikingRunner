class_name Scenery
extends Node3D
## The world far around the runner (docs/references/runner_*.jpg): a fjord
## far below the road, rings of cliffs with pines and snowy mountains on the
## horizon. It follows the player, so it is always at the same distance, like
## a sky; it keeps its own direction, so turning shows other mountains.
## Painted in aerial colours itself, so the fog does not wash it away.

const WATER := Color(0.16, 0.34, 0.48)


func build(seed_value: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value * 13 + 7
	var water := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(1800.0, 1800.0)
	water.mesh = plane
	water.material_override = _flat(WATER)
	water.position.y = -32.0
	add_child(water)
	# Far mountains, pale and blue, with snow; nearer cliffs, darker, with pines.
	# All beyond the road ahead (about 250 m of track is built), so the road
	# never runs into a mountain.
	_ring(rng, 34, 440.0, 520.0, Vector2(90.0, 170.0), Color(0.62, 0.66, 0.8), true)
	_ring(rng, 30, 340.0, 400.0, Vector2(45.0, 90.0), Color(0.44, 0.5, 0.58), true)
	_ring(rng, 26, 270.0, 310.0, Vector2(15.0, 35.0), Color(0.3, 0.38, 0.36), false)
	# Low mist over the water.
	var mist := MeshInstance3D.new()
	var mist_plane := PlaneMesh.new()
	mist_plane.size = Vector2(1200.0, 1200.0)
	mist.mesh = mist_plane
	var mist_material := Shapes.glow(Color(0.95, 0.88, 0.8), 0.12).duplicate() as StandardMaterial3D
	mist_material.disable_fog = true
	mist.material_override = mist_material
	mist.position.y = -24.0
	add_child(mist)


## Keeps the scenery around the player, the water a fixed way below.
func follow(at: Vector3) -> void:
	global_position = Vector3(at.x, at.y, at.z)


func _ring(rng: RandomNumberGenerator, count: int, near: float, far: float, tall: Vector2, color: Color, snow: bool) -> void:
	for i in count:
		var angle := TAU * (i + rng.randf() * 0.6) / count
		var dist := rng.randf_range(near, far)
		var height := rng.randf_range(tall.x, tall.y)
		var width := height * rng.randf_range(1.2, 2.0)
		var base := Vector3(cos(angle) * dist, -34.0, sin(angle) * dist)
		var peak := _peak(width, height + 34.0, color.lerp(color.darkened(0.12), rng.randf()))
		peak.position = base
		peak.rotation.y = rng.randf() * TAU
		add_child(peak)
		if snow:
			var cap := _peak(width * 0.32, (height + 34.0) * 0.32, Color(0.96, 0.95, 0.98))
			cap.position = base + Vector3(0.0, (height + 34.0) * 0.68, 0.0)
			cap.rotation.y = peak.rotation.y
			add_child(cap)
		else:
			for p in 5:
				var tree := _peak(4.0, rng.randf_range(9.0, 14.0), Color(0.16, 0.3, 0.24))
				var side := Vector3(rng.randf_range(-0.35, 0.35) * width, 0.0, rng.randf_range(-0.2, 0.2) * width)
				tree.position = base + side + Vector3(0.0, height * rng.randf_range(0.3, 0.75) + 30.0, 0.0)
				add_child(tree)


## A four-sided peak: reads as a low-poly mountain.
func _peak(width: float, height: float, color: Color) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.0
	mesh.bottom_radius = width * 0.5
	mesh.height = height
	mesh.radial_segments = 5
	mesh.rings = 1
	# The cylinder is centred: lift its vertices so the foot is at the origin.
	var arrays := mesh.get_mesh_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for v in verts.size():
		verts[v].y += height * 0.5
	arrays[Mesh.ARRAY_VERTEX] = verts
	var lifted := ArrayMesh.new()
	lifted.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var node := MeshInstance3D.new()
	node.mesh = lifted
	node.material_override = _flat(color)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


static var _flats := {}

## Toon-lit, but untouched by fog: these are far beyond it.
static func _flat(color: Color) -> StandardMaterial3D:
	if not _flats.has(color):
		var m: StandardMaterial3D = Shapes.material(color).duplicate()
		m.disable_fog = true
		m.rim_enabled = false
		_flats[color] = m
	return _flats[color]
