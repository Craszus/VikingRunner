class_name TrackArt
## The look of the track: plank decks, beams, trestles, rope rails, crags and
## houses, from the pieces made in Blender (tools/blender/make_track.py,
## models/track/*.glb). Pieces are drawn as MultiMeshes, one draw call per
## kind of piece per chunk, all with one material: textures/track_wood.png
## times the vertex colour times the colour of the copy.
##
## Nothing here knows about gameplay: callers pass the same curves the game
## logic uses (Chunk.local_frame, lane centres, floor heights).

const PLANK_LENGTH := 2.4 ## the plank mesh, across the road
const PLANK_PITCH := 0.72 ## one plank and its gap, along the road
const DECK := 0.12 ## plank thickness: beams go this far under the surface
const SEAM := 0.07 ## gap between the planks of two lanes (the lane line)
const RAIL_HEIGHT := 0.95
const RAIL_SPAN := 5.0
const STRINGER := 4.0
const TRESTLE_WIDTH := 7.5
const HOUSE_SIZE := Vector3(6.0, 4.5, 4.4)
## Further off than this (to the middle of a chunk) the deck is a plain strip
## and rails are left out: single planks and posts are under a pixel there.
const LOD_AT := 135.0
const FAR_DECK := Color(0.55, 0.46, 0.37)

## Weathered planks: mostly grey-brown, some warmer, a few dark or pale.
const PLANK_TINTS: Array[Color] = [
	Color(0.80, 0.78, 0.76), Color(0.88, 0.84, 0.80), Color(0.74, 0.72, 0.72),
	Color(0.92, 0.86, 0.78), Color(0.84, 0.76, 0.68), Color(0.70, 0.66, 0.66),
	Color(0.97, 0.93, 0.86), Color(0.62, 0.58, 0.58), Color(0.86, 0.80, 0.70),
]

const SHADER := "
shader_type spatial;
render_mode diffuse_toon, specular_disabled;
uniform sampler2D wood : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
void vertex() {
	UV += INSTANCE_CUSTOM.xy;
}
void fragment() {
	// Colours are stored as sRGB numbers.
	ALBEDO = texture(wood, UV).rgb * pow(COLOR.rgb, vec3(2.2));
	ROUGHNESS = 1.0;
}
"

## The horizon: beyond the fog, so it is lit softly here and paled towards
## the colour of the air by how far off it is (the copy's custom z).
const FAR_SHADER := "
shader_type spatial;
render_mode unshaded, fog_disabled;
uniform vec3 sun_from;
uniform vec3 air : source_color;
varying float haze;
void vertex() {
	haze = INSTANCE_CUSTOM.z;
}
void fragment() {
	vec3 n = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float lit = smoothstep(-0.15, 0.5, dot(n, sun_from));
	vec3 shade = mix(vec3(0.60, 0.66, 0.86), vec3(1.12, 1.02, 0.9), lit);
	ALBEDO = mix(pow(COLOR.rgb, vec3(2.2)) * shade, air, haze);
}
"
const AIR := Color(0.84, 0.80, 0.82)
const SUN_FROM := Vector3(0.44, 0.47, -0.76) ## towards the sun (see main.gd)

static var _meshes := {}
static var _materials := {}


## The shared material; `far` pieces (the horizon) are not touched by fog.
static func material(far := false) -> ShaderMaterial:
	if not _materials.has(far):
		var shader := Shader.new()
		shader.code = FAR_SHADER if far else SHADER
		var m := ShaderMaterial.new()
		m.shader = shader
		if far:
			m.set_shader_parameter("sun_from", SUN_FROM)
			m.set_shader_parameter("air", AIR)
		else:
			m.set_shader_parameter("wood", load("res://textures/track_wood.png"))
		_materials[far] = m
	return _materials[far]


## The mesh of models/track/<name>.glb, with the shared material.
static func mesh(name: String, far := false) -> Mesh:
	var key := name + ("|far" if far else "")
	if not _meshes.has(key):
		var scene: Node = (load("res://models/track/%s.glb" % name) as PackedScene).instantiate()
		var found: MeshInstance3D = scene.find_children("*", "MeshInstance3D", true, false)[0]
		var source := found.mesh
		var copy := ArrayMesh.new()
		copy.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, source.surface_get_arrays(0))
		copy.surface_set_material(0, material(far))
		scene.free()
		_meshes[key] = copy
	return _meshes[key]


## One copy of a piece, as a node.
static func piece(name: String, at: Transform3D) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh(name)
	node.transform = at
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


## Copies of one piece, collected and then drawn together.
class Batch:
	const CASTERS := ["rail_post", "rope", "frame"]
	var name: String
	var far := false
	var range_end := 0.0 ## not drawn from further off than this (0: always)
	var _data := PackedFloat32Array()
	var count := 0

	func _init(piece_name: String, is_far := false) -> void:
		name = piece_name
		far = is_far

	func add(t: Transform3D, colour := Color.WHITE, uv := Vector2.ZERO, haze := 0.0) -> void:
		var b := t.basis
		var o := t.origin
		_data.append_array([b.x.x, b.y.x, b.z.x, o.x, b.x.y, b.y.y, b.z.y, o.y, b.x.z, b.y.z, b.z.z, o.z,
			colour.r, colour.g, colour.b, 1.0, uv.x, uv.y, haze, 0.0])
		count += 1

	## Null when there are no copies.
	func node() -> MultiMeshInstance3D:
		if count == 0:
			return null
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.use_custom_data = true
		mm.mesh = TrackArt.mesh(name, far)
		mm.instance_count = count
		mm.buffer = _data
		var result := MultiMeshInstance3D.new()
		result.multimesh = mm
		# Only the rails throw shadows (on the planks): the rest would cost
		# a second drawing of the whole track for shadows nobody sees.
		if not CASTERS.has(name):
			result.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		result.visibility_range_end = range_end
		return result


## The deck from afar: a plain strip in the colour of the planks, drawn
## instead of them beyond LOD_AT. Collect strips with far_strip(), then
## far_deck() makes the node.
static func far_strip(st: SurfaceTool, rng: RandomNumberGenerator, frame: Callable, x: Callable, width: Callable,
		lift: Callable, from: float, to: float) -> void:
	var steps := maxi(1, roundi((to - from) / 4.0))
	for i in steps:
		var oa := lerpf(from, to, float(i) / steps)
		var ob := lerpf(from, to, float(i + 1) / steps)
		var wa: float = width.call(oa) * 0.5
		var wb: float = width.call(ob) * 0.5
		if wa < 0.15 and wb < 0.15:
			continue
		var a := surface(frame, x, lift, oa)
		var b := surface(frame, x, lift, ob)
		var corners: Array[Vector3] = [a * Vector3(-wa, 0.0, 0.0), b * Vector3(-wb, 0.0, 0.0),
			b * Vector3(wb, 0.0, 0.0), a * Vector3(wa, 0.0, 0.0)]
		st.set_color(FAR_DECK.darkened(rng.randf() * 0.12))
		for k: int in [0, 1, 2, 0, 2, 3]:
			st.add_vertex(corners[k])


static func far_deck(st: SurfaceTool) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = st.commit()
	node.material_override = material()
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visibility_range_begin = LOD_AT
	return node


static func far_begin() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	st.set_uv(Vector2(0.5, 0.05)) # the white of the texture
	return st


## A point on a strip of road: `frame` gives the centre line, x and lift
## (Callables of the offset, lift may be invalid) where the strip is.
static func point(frame: Callable, x: Callable, lift: Callable, o: float) -> Vector3:
	var f: Transform3D = frame.call(o)
	return f * Vector3(x.call(o), float(lift.call(o)) if lift.is_valid() else 0.0, 0.0)


## Position and tilt of the surface there: X across the road, -Z along it.
static func surface(frame: Callable, x: Callable, lift: Callable, o: float) -> Transform3D:
	var f: Transform3D = frame.call(o)
	var tangent := point(frame, x, lift, o + 0.3) - point(frame, x, lift, o - 0.3)
	var across := f.basis.x
	var back := -(tangent - across * tangent.dot(across)).normalized()
	return Transform3D(Basis(across, back.cross(across), back), point(frame, x, lift, o))


## Planks across one strip of road from `from` to `to`. `ragged`: the plank
## ends stick out unevenly on that side (-1 left, 1 right, 2 both, 0 neither).
## Planks are skipped where the strip is under 0.3 m wide.
static func planks(batch: Batch, rng: RandomNumberGenerator, frame: Callable, x: Callable, width: Callable,
		lift: Callable, from: float, to: float, ragged := 0) -> void:
	var rows := maxi(1, roundi((to - from) / PLANK_PITCH))
	var pitch := (to - from) / rows
	for i in rows:
		var o := from + (i + 0.5) * pitch
		var w: float = width.call(o)
		if w < 0.3:
			continue
		var left := -w * 0.5 + SEAM * 0.5
		var right := w * 0.5 - SEAM * 0.5
		if ragged == -1 or ragged == 2:
			left -= rng.randf() * rng.randf() * 0.4
		if ragged == 1 or ragged == 2:
			right += rng.randf() * rng.randf() * 0.4
		var at := surface(frame, x, lift, o)
		var turn := Basis(Vector3.UP, rng.randf_range(-0.012, 0.012) + (PI if rng.randf() < 0.5 else 0.0))
		var scale := Vector3((right - left) / PLANK_LENGTH, 1.0, pitch / PLANK_PITCH * rng.randf_range(0.95, 1.0))
		var local := Transform3D(turn * Basis.from_scale(scale),
				Vector3((left + right) * 0.5, -rng.randf() * 0.012, 0.0))
		var tint: Color = PLANK_TINTS[rng.randi() % PLANK_TINTS.size()]
		batch.add(at * local, tint.darkened(rng.randf() * 0.1), Vector2(rng.randf(), rng.randf() * 0.48))


## A line of beams under the deck, through x (and lift) from `from` to `to`.
static func stringers(batch: Batch, frame: Callable, x: Callable, lift: Callable, from: float, to: float,
		drop := DECK) -> void:
	var steps := maxi(1, roundi((to - from) / STRINGER))
	for i in steps:
		var a := point(frame, x, lift, lerpf(from, to, float(i) / steps))
		var b := point(frame, x, lift, lerpf(from, to, float(i + 1) / steps))
		batch.add(span(a, b, STRINGER).translated(Vector3(0.0, -drop, 0.0)))


## Puts a piece that runs `length` along -Z from its origin between two points.
static func span(a: Vector3, b: Vector3, length: float) -> Transform3D:
	var basis := Basis.looking_at(b - a)
	return Transform3D(basis * Basis.from_scale(Vector3(1.0, 1.0, a.distance_to(b) / length)), a)


## Rope rail along an edge: posts every 4 m and rope between them.
## `out` is the side the posts stand on (-1 left, 1 right). `skip` holds
## Vector2(from, to) stretches without a rail.
static func rail(posts: Batch, ropes: Batch, frame: Callable, x: Callable, lift: Callable, out: float,
		from: float, to: float, skip: Array = []) -> void:
	var count := maxi(1, roundi((to - from) / RAIL_SPAN))
	var before := Vector3.INF
	for i in count + 1:
		var o := lerpf(from, to, float(i) / count)
		var open := false
		for s: Vector2 in skip:
			if o > s.x and o < s.y:
				open = true
		if open:
			before = Vector3.INF
			continue
		var at := surface(frame, x, lift, o)
		var upright := Transform3D((frame.call(o) as Transform3D).basis, at.origin)
		upright = upright.translated_local(Vector3(out * 0.16, 0.0, 0.0))
		if out < 0.0:
			upright = upright * Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)
		posts.add(upright)
		var top := upright.origin + Vector3(0.0, RAIL_HEIGHT, 0.0)
		if before != Vector3.INF:
			ropes.add(span(before, top, RAIL_SPAN))
		before = top
