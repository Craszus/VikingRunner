class_name Fauna
## Animals beside the road and in the air (docs/references/props_sheet.jpg,
## runner_shore_path.jpg): a deer bounding off between the trees, a boar
## rooting by the path, ravens perched on posts and stones, and ravens
## circling overhead. Looks only: nothing here is ever hit or counted.
##
## Each is a cut-out painting from the foliage atlas (textures/env/
## foliage_atlas.png) on a card that turns to face the camera. All of them
## move in the shader, from numbers stored with each copy, so they cost no
## script time: one MultiMesh (one draw call) for those of a chunk, and one
## for all the ravens in the air.

## Which painting: the cell of the atlas's bottom row.
enum {DEER, BOAR, RAVEN, RAVEN_PERCH}
## Height of each card in metres, at size 1.
const SIZE: Array[float] = [2.1, 1.5, 1.3, 0.62]

const SHADER := "
shader_type spatial;
render_mode cull_disabled, specular_disabled, skip_vertex_transform;
uniform sampler2D atlas : source_color, filter_linear_mipmap, repeat_disable;
//FADE_UNIFORMS
void vertex() {
	//FADE_VERTEX
	// The copy's colour: which painting, seconds for one trip (0: stays put),
	// height of a bound, bounds per trip (under 0: flies in a circle).
	// Its custom data: where the trip leads (xyz), and where in it it is (w).
	float cell = COLOR.r;
	float period = COLOR.g;
	float bound = COLOR.b;
	float bounds = COLOR.a;
	vec3 trip = (MODEL_MATRIX * vec4(INSTANCE_CUSTOM.xyz, 0.0)).xyz;
	vec3 at = MODEL_MATRIX[3].xyz;
	float size = length(MODEL_MATRIX[1].xyz);
	vec3 right = normalize(vec3(INV_VIEW_MATRIX[0].x, 0.0, INV_VIEW_MATRIX[0].z));
	vec3 up = vec3(0.0, 1.0, 0.0);
	float t = period > 0.0 ? fract(TIME / period + INSTANCE_CUSTOM.w) : 0.0;
	float facing = INSTANCE_CUSTOM.w > 0.5 ? 1.0 : -1.0;
	vec2 q = VERTEX.xy;
	if (bounds < 0.0) {
		// Round and round: the trip's x is the radius, its y a slow rise and fall.
		float a = t * TAU * sign(INSTANCE_CUSTOM.x);
		float radius = abs(INSTANCE_CUSTOM.x);
		at += vec3(cos(a), 0.0, sin(a)) * radius + up * sin(a * 2.0 + INSTANCE_CUSTOM.w * 9.0) * INSTANCE_CUSTOM.y;
		vec3 ahead = vec3(-sin(a), 0.0, cos(a)) * sign(INSTANCE_CUSTOM.x);
		facing = dot(ahead, right) >= 0.0 ? 1.0 : -1.0;
		// Wing beats: the card is squeezed and let out again.
		q.y = (q.y - 0.5) * (0.62 + 0.38 * sin(TIME * 9.0 + INSTANCE_CUSTOM.w * 40.0)) + 0.5;
	} else if (period > 0.0) {
		at += trip * t;
		float hop = t * bounds;
		at.y += abs(sin(hop * PI)) * bound;
		if (dot(trip, right) != 0.0) {
			facing = dot(trip, right) >= 0.0 ? 1.0 : -1.0;
		}
		// Rocks forwards and back with each bound, and is gone at the ends.
		float rock = cos(hop * TAU) * 0.16 * facing;
		q = vec2(q.x * cos(rock) - (q.y - 0.4) * sin(rock), q.x * sin(rock) + (q.y - 0.4) * cos(rock) + 0.4);
		q *= smoothstep(0.0, 0.03, t) * smoothstep(1.0, 0.97, t);
	} else {
		// At rest: breathes, and bobs its head now and then.
		q.y *= 1.0 + 0.03 * sin(TIME * 2.3 + INSTANCE_CUSTOM.w * 30.0);
		q.x += 0.03 * q.y * sin(TIME * 0.9 + INSTANCE_CUSTOM.w * 50.0);
	}
	vec3 world = at + (right * q.x + up * q.y) * size;
	VERTEX = (VIEW_MATRIX * vec4(world, 1.0)).xyz;
	NORMAL = (VIEW_MATRIX * vec4(up, 0.0)).xyz;
	UV = vec2((cell + (facing > 0.0 ? UV.x : 1.0 - UV.x)) * 0.25, 0.75 + UV.y * 0.25);
	COLOR = vec4(1.0);
}
void fragment() {
	//FADE_FRAGMENT
	vec4 t = texture(atlas, UV);
	ALBEDO = t.rgb;
	ALPHA = t.a;
	ALPHA_SCISSOR_THRESHOLD = 0.4;
	ROUGHNESS = 1.0;
}
void light() {
	DIFFUSE_LIGHT += ATTENUATION * LIGHT_COLOR * 0.55 / PI;
}
"

static var _mesh: ArrayMesh


## The card: 1 wide and 1 tall, standing on its lower edge.
static func mesh() -> ArrayMesh:
	if _mesh == null:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var corners: Array = [[Vector3(-0.5, 0.0, 0.0), Vector2(0, 1)], [Vector3(0.5, 0.0, 0.0), Vector2(1, 1)],
			[Vector3(0.5, 1.0, 0.0), Vector2(1, 0)], [Vector3(-0.5, 1.0, 0.0), Vector2(0, 0)]]
		for i: int in [0, 1, 2, 0, 2, 3]:
			st.set_uv(corners[i][1])
			st.add_vertex(corners[i][0])
		_mesh = st.commit()
		var shader := Shader.new()
		shader.code = TrackArt.with_fade(SHADER)
		var m := ShaderMaterial.new()
		m.shader = shader
		m.set_shader_parameter("atlas", load("res://textures/env/foliage_atlas.png"))
		_mesh.surface_set_material(0, m)
		# The cards move far from where they are stored.
		_mesh.custom_aabb = AABB(Vector3(-45.0, -12.0, -45.0), Vector3(90.0, 36.0, 90.0))
	return _mesh


## Animals collected for one chunk (or the sky), then drawn together.
class Herd:
	var _data := PackedFloat32Array()
	var count := 0

	func _add(at: Vector3, size: float, colour: Color, custom: Color) -> void:
		_data.append_array([size, 0.0, 0.0, at.x, 0.0, size, 0.0, at.y, 0.0, 0.0, size, at.z,
			colour.r, colour.g, colour.b, colour.a, custom.r, custom.g, custom.b, custom.a])
		count += 1

	## One that stays where it is, looking left or right.
	func rest(kind: int, at: Vector3, size := 1.0, look := 0.3) -> void:
		_add(at, Fauna.SIZE[kind] * size, Color(kind, 0.0, 0.0, 0.0), Color(0.0, 0.0, 0.0, look))

	## One that bounds from `from` to `to` again and again, `period` seconds a trip.
	func run(kind: int, from: Vector3, to: Vector3, period: float, bound: float, bounds: float, phase: float, size := 1.0) -> void:
		var s := Fauna.SIZE[kind] * size
		var trip := (to - from) / s
		_add(from, s, Color(kind, period, bound, bounds), Color(trip.x, trip.y, trip.z, phase))

	## One that flies round `centre`: `radius` under 0 turns the other way.
	func circle(centre: Vector3, radius: float, period: float, rise: float, phase: float, size := 1.0) -> void:
		var s := Fauna.SIZE[Fauna.RAVEN] * size
		_add(centre, s, Color(Fauna.RAVEN, period, 0.0, -1.0), Color(radius, rise, 0.0, phase))

	## Null when there are none.
	func node(range_end := 0.0) -> MultiMeshInstance3D:
		if count == 0:
			return null
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.use_custom_data = true
		mm.mesh = Fauna.mesh()
		mm.instance_count = count
		mm.buffer = _data
		var result := MultiMeshInstance3D.new()
		result.multimesh = mm
		result.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if range_end > 0.0:
			# (They wander: the node is drawn well beyond where they fade out.)
			TrackArt.set_range(result, 0.0, range_end, 70.0)
		return result


## Ravens wheeling round a point above the road: one draw call for all.
static func flock(seed_value: int) -> MultiMeshInstance3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value * 13 + 3
	var herd := Herd.new()
	for i in 7:
		var centre := Vector3(rng.randf_range(-34.0, 34.0), rng.randf_range(9.0, 24.0), rng.randf_range(-70.0, 10.0))
		var radius := rng.randf_range(9.0, 26.0) * (-1.0 if rng.randf() < 0.5 else 1.0)
		herd.circle(centre, radius, absf(radius) * rng.randf_range(0.9, 1.3), rng.randf_range(0.5, 2.0), rng.randf(),
				rng.randf_range(0.8, 1.2))
	var node := herd.node()
	node.extra_cull_margin = 200.0
	return node
