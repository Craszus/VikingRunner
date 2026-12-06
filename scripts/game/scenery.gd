class_name Scenery
extends Node3D
## The world far around the runner (docs/references/runner_*.jpg): a fjord
## far below the road, rings of cliffs with pines and snowy mountains on the
## horizon. It follows the player, so it is always at the same distance, like
## a sky; it keeps its own direction, so turning shows other mountains.
## Painted in aerial colours itself, so the fog does not wash it away.

const DEEP := Color(0.13, 0.34, 0.43)
const WATER := Color(0.25, 0.47, 0.56)
const FAR_WATER := Color(0.72, 0.78, 0.84)
const SHEEN := Color(1.0, 0.86, 0.68)
## Where the sun stands (main.gd points the light the other way).
const SUN_AZIMUTH := deg_to_rad(-60.0)


func build(seed_value: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value * 13 + 7
	add_child(_water())
	# Far mountains, pale and blue, with snow; nearer wooded hills, darker.
	# All beyond the road ahead (about 250 m of track is built), so the road
	# never runs into a mountain. One draw call per kind (TrackArt.Batch).
	var peaks := TrackArt.Batch.new("mountain", true)
	var hills := TrackArt.Batch.new("hill", true)
	var pines := TrackArt.Batch.new("pine_far", true)
	_ring(rng, peaks, null, 30, 460.0, 540.0, Vector2(90.0, 190.0), Vector2(0.7, 1.05), 0.42)
	_ring(rng, peaks, null, 24, 360.0, 420.0, Vector2(45.0, 95.0), Vector2(0.8, 1.2), 0.27)
	_ring(rng, hills, pines, 24, 270.0, 320.0, Vector2(18.0, 42.0), Vector2(1.1, 1.8), 0.1)
	for batch: TrackArt.Batch in [peaks, hills, pines]:
		var node := batch.node()
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
	# Low mist over the water.
	var mist := MeshInstance3D.new()
	var mist_plane := PlaneMesh.new()
	mist_plane.size = Vector2(1200.0, 1200.0)
	mist.mesh = mist_plane
	var mist_material := Shapes.glow(Color(0.97, 0.9, 0.84), 0.14).duplicate() as StandardMaterial3D
	mist_material.disable_fog = true
	mist.material_override = mist_material
	mist.position.y = -24.0
	add_child(mist)


## The fjord: deep and green-blue below the road, paling into the mist far
## off, with the low sun on it to one side.
func _water() -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings: Array = [[0.0, DEEP], [70.0, WATER], [190.0, WATER.lerp(FAR_WATER, 0.55)], [420.0, FAR_WATER], [900.0, FAR_WATER]]
	var sides := 28
	var sun := Vector2(cos(SUN_AZIMUTH), sin(SUN_AZIMUTH))
	for r in rings.size() - 1:
		for k in sides:
			var corners: Array = []
			for pair: Array in [[r, k], [r + 1, k], [r + 1, k + 1], [r, k + 1]]:
				var radius: float = rings[pair[0]][0]
				var angle: float = TAU * float(pair[1]) / sides
				var dir := Vector2(cos(angle), sin(angle))
				var colour: Color = rings[pair[0]][1]
				# A warm sheen towards the sun.
				var sheen := pow(maxf(dir.dot(sun), 0.0), 6.0) * clampf(radius / 200.0, 0.0, 1.0)
				corners.append([Vector3(dir.x * radius, 0.0, dir.y * radius), colour.lerp(SHEEN, sheen * 0.75)])
			for i: int in [0, 2, 1, 0, 3, 2]:
				st.set_color(corners[i][1])
				st.add_vertex(corners[i][0])
	var node := MeshInstance3D.new()
	node.mesh = st.commit()
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.disable_fog = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	node.material_override = m
	node.position.y = -32.0
	return node


## Keeps the scenery around the player, the water a fixed way below.
func follow(at: Vector3) -> void:
	global_position = Vector3(at.x, at.y, at.z)


func _ring(rng: RandomNumberGenerator, peaks: TrackArt.Batch, pines: TrackArt.Batch, count: int, near: float,
		far: float, tall: Vector2, wide: Vector2, haze: float) -> void:
	for i in count:
		var angle := TAU * (i + rng.randf() * 0.6) / count
		var dist := rng.randf_range(near, far)
		var height := rng.randf_range(tall.x, tall.y) + 34.0
		var radius := height * rng.randf_range(wide.x, wide.y)
		var base := Vector3(cos(angle) * dist, -34.0, sin(angle) * dist)
		var turn := Basis(Vector3.UP, rng.randf() * TAU)
		peaks.add(Transform3D(turn * Basis.from_scale(Vector3(radius, height, radius)), base),
				Color.WHITE.darkened(rng.randf() * 0.1), Vector2.ZERO, haze + rng.randf() * 0.08)
		if pines == null:
			continue
		for p in 14:
			# Up the slope, which is about a cone.
			var out := rng.randf_range(0.3, 0.95)
			var around := rng.randf() * TAU
			var at := base + Vector3(cos(around), 0.0, sin(around)) * radius * out * 0.8
			at.y += height * (1.0 - out) * 0.8
			var size := rng.randf_range(1.3, 2.4)
			pines.add(Transform3D(Basis.from_scale(Vector3(size, size, size)), at), Color.WHITE, Vector2.ZERO, haze)
