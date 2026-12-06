class_name GroundArt
## The land the road runs over in "ground" environments (Envs.DATA): one
## mesh per chunk with the path on it (gravel, mud, flagstones... blended
## softly, docs/references/runner_shore_path.jpg), the banks, cliffs and
## forest floor beside it, and what grows and lies there.
##
## The surface is painted textures (textures/env/ground_*.png) in one
## texture array, picked per vertex: the colour's alpha says path (1), plain
## ground (0.5) or rock (0), UV2 how much of the path's second and third
## surface. Nothing here knows about gameplay: the path lies exactly where
## the lanes are (y = 0 on the centre line's frame).

## Distances beyond the edge of the path where the land is shaped.
const D: Array[float] = [0.9, 3.0, 6.5, 11.0, 18.0, 28.0, 40.0]
const ROW := 2.5 ## metres between rows of the mesh, along the road
## What lies beside the path: height at each D, how much it varies, how
## much is bare rock, and how light it is painted.
const SIDES := {
	"forest": {
		"y": [-0.05, 0.1, 0.55, 1.5, 3.4, 6.5, 10.0], "jit": [0.0, 0.12, 0.35, 0.7, 1.0, 1.3, 1.3],
		"rock": [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0], "shade": [1.0, 0.95, 0.9, 0.85, 0.8, 0.78, 0.75]},
	"cliff": {
		"y": [-0.05, 0.12, 1.1, 6.2, 9.5, 11.5, 13.0], "jit": [0.0, 0.1, 0.4, 0.9, 0.9, 1.0, 1.0],
		"rock": [0.0, 0.0, 1.0, 1.0, 0.0, 0.0, 0.0], "shade": [1.0, 1.0, 1.0, 1.0, 0.95, 0.9, 0.85]},
	"water": {
		"y": [-0.08, -0.4, -1.5, -3.6, -7.0, -11.0, -14.0], "jit": [0.0, 0.08, 0.2, 0.3, 0.3, 0.3, 0.3],
		"rock": [0.0, 0.0, 1.0, 1.0, 1.0, 1.0, 1.0], "shade": [1.0, 0.95, 0.8, 0.55, 0.4, 0.4, 0.4]},
}
const GULLY: Array[float] = [1.3, 3.6, 4.0, 4.0, 3.2, 1.2, 0.0] ## depth of a side gully at each D
## The land lies this far under the height the game walks on, so planks
## laid on it (a crossing, a side lane) are never in it.
const SINK := 0.03
const DIP := 4.6 ## depth of the stream bed a plank crossing spans
const SURFACE_RUN := 30.0 ## metres of one path surface before the next

const SHADER := "
shader_type spatial;
render_mode diffuse_toon, specular_disabled;
uniform sampler2DArray layers : source_color, filter_linear_mipmap, repeat_enable;
//FADE_UNIFORMS
instance uniform vec3 path_layers : instance_index(1) = vec3(0.0, 1.0, 2.0);
instance uniform float base_layer : instance_index(2) = 3.0;
// A forest trail (Envs.DATA.trail): how much the bare path is only a narrow
// worn track winding within the lanes, and the layer that grows over the
// rest of it (moss, needles, roots creeping across).
instance uniform float trail : instance_index(3) = 0.0;
instance uniform float verge_layer : instance_index(4) = 3.0;
uniform float rock_layer = 5.0;
void vertex() {
	//FADE_VERTEX
}
void fragment() {
	//FADE_FRAGMENT
	vec2 uv = UV * 0.25;
	vec2 dx = dFdx(uv);
	vec2 dy = dFdy(uv);
	float path = clamp(COLOR.a * 2.0 - 1.0, 0.0, 1.0);
	float rock = clamp(1.0 - COLOR.a * 2.0, 0.0, 1.0);
	vec3 c = vec3(0.0);
	float on_path = 0.0;
	if (path > 0.02) {
		vec4 a = textureGrad(layers, vec3(uv, path_layers.x), dx, dy);
		c = a.rgb;
		float other = max(UV2.x, UV2.y);
		if (other > 0.02) {
			// The second and third surface repeat at another size than the first.
			vec4 b = textureGrad(layers, vec3(uv * 0.62, UV2.x > UV2.y ? path_layers.y : path_layers.z), dx * 0.62, dy * 0.62);
			c = mix(c, b.rgb, smoothstep(0.4, 0.6, other + (b.a - 0.5) * 0.7));
		}
		// Worn a little darker where the wheels and feet go.
		float rut = exp(-pow((abs(UV.x) - 1.25) / 0.22, 2.0));
		c *= 1.0 - 0.12 * rut * (1.0 - trail);
		on_path = smoothstep(0.4, 0.6, path + (a.a - 0.5) * 0.7);
	}
	float verge = 0.0;
	if (trail > 0.0 && on_path > 0.0) {
		// The worn track wanders from side to side and is now wider, now
		// narrower (it comes round again every 64 m, like UV.y); its edge is
		// ragged by the height of what lies there.
		float k = UV.y * TAU / 64.0;
		float mid = 0.95 * sin(k * 2.0) + 0.55 * sin(k * 5.0 + 1.3);
		float wide = 1.3 + 0.35 * sin(k * 7.0 + 0.6) + 0.12 * sin(k * 19.0);
		float off = abs(UV.x - mid) - wide;
		vec4 v = textureGrad(layers, vec3(uv * 0.8, verge_layer), dx * 0.8, dy * 0.8);
		float worn = 1.0 - smoothstep(-0.25, 0.4, off + (v.a - 0.5) * 1.1);
		// Trodden pale in the middle, damp and dark along its edges.
		c *= 1.0 + 0.1 * (1.0 - smoothstep(0.0, 1.3, abs(UV.x - mid))) - 0.2 * smoothstep(-0.7, 0.0, off);
		verge = on_path * (1.0 - worn) * trail;
		c = mix(c, v.rgb * 0.82, verge / max(on_path, 0.001));
	}
	if (on_path < 0.99) {
		vec4 g = rock > 0.5 ? textureGrad(layers, vec3(uv * 0.45, rock_layer), dx * 0.45, dy * 0.45)
				: textureGrad(layers, vec3(uv, base_layer), dx, dy);
		if (trail > 0.0 && rock < 0.5) {
			// The forest floor near the trail is the same moss and roots.
			float near = 1.0 - smoothstep(4.5, 9.0, abs(UV.x));
			vec4 v2 = textureGrad(layers, vec3(uv * 0.8, verge_layer), dx * 0.8, dy * 0.8);
			g = mix(g, v2 * 0.82, near * trail);
		}
		c = mix(g.rgb, c, on_path);
	}
	ALBEDO = c * COLOR.rgb * 2.0;
	ROUGHNESS = 1.0;
}
"

## Shafts of morning light between the trees: soft, added to the picture.
const SHAFT_SHADER := "
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled;
//FADE_UNIFORMS
void vertex() {
	//FADE_VERTEX
}
void fragment() {
	float across = sin(UV.x * PI);
	float along = smoothstep(0.0, 0.25, UV.y) * smoothstep(1.0, 0.5, UV.y);
	// Light added to the picture: it fades by its strength, not by pixels.
	ALBEDO = COLOR.rgb * across * across * along * COLOR.a * fade.x;
}
"

static var _material: ShaderMaterial
static var _solid: ShaderMaterial
static var _shaft_mesh: ArrayMesh


## The land's material; `solid`: the version that cannot fade, for a chunk
## close by (TrackArt.set_solid).
static func material(solid := false) -> ShaderMaterial:
	if solid:
		if _solid == null:
			_solid = material().duplicate()
			_solid.shader = Shader.new()
			_solid.shader.code = TrackArt.with_fade(SHADER, false)
		return _solid
	if _material == null:
		var images: Array[Image] = []
		for name: String in Envs.LAYERS:
			var image: Image = (load("res://textures/env/ground_%s.png" % name) as Texture2D).get_image()
			if image.is_compressed():
				image.decompress()
			image.convert(Image.FORMAT_RGBA8)
			image.generate_mipmaps()
			images.append(image)
		var array := Texture2DArray.new()
		array.create_from_images(images)
		var shader := Shader.new()
		shader.code = TrackArt.with_fade(SHADER)
		_material = ShaderMaterial.new()
		_material.shader = shader
		_material.set_shader_parameter("layers", array)
		_material.set_shader_parameter("rock_layer", Envs.layer("rock"))
	return _material


## What a chunk's land is made from. Chunk fills it in (Chunk.dress).
class Spec:
	var frame: Callable ## offset -> Transform3D of the centre line
	var from := 0.0
	var to := 40.0
	var s0 := 0.0 ## run distance at offset 0
	var data: Dictionary ## the Envs.DATA entry
	var sides_from: Array = ["forest", "forest"] ## [left, right] at the start
	var sides_to: Array = ["forest", "forest"] ## and from 28 m in
	var half := Callable() ## (offset, side) -> half width of the path there; 3.75 if not set
	var apart := Callable() ## offset -> how far each of two paths is from the centre line (fork)
	var gully := Callable() ## (offset, side) -> 0..1: a gully beside the path
	var dip := Callable() ## offset -> 0..1: a stream bed across the path
	var streets: Array[Vector2] = [] ## (offset, side): flat ground for a side street
	var cap_start := false ## a rock face down to the water at this end
	var cap_end := false
	var seed := 0
	var coarse := 1.0 ## rows this many times further apart
	var far := 0.0 ## nothing is drawn from further off than this (0: always): deep in fog

	func half_at(o: float, side: int) -> float:
		return float(half.call(o, side)) if half.is_valid() else 3.75

	func apart_at(o: float) -> float:
		return float(apart.call(o)) if apart.is_valid() else 0.0

	## Height, rock and shade at each D on one side.
	func profile(o: float, side: int) -> Array:
		var t := smoothstep(4.0, 28.0, o - from)
		var a: Dictionary = GroundArt.SIDES[sides_from[0 if side < 0 else 1]]
		var b: Dictionary = GroundArt.SIDES[sides_to[0 if side < 0 else 1]]
		var g: float = gully.call(o, side) if gully.is_valid() else 0.0
		var dipped: float = dip.call(o) if dip.is_valid() else 0.0
		var flat := 0.0
		var strip := 0.0
		for street: Vector2 in streets:
			if int(street.y) == side:
				flat = maxf(flat, 1.0 - smoothstep(6.0, 10.0, absf(o - street.x)))
				strip = maxf(strip, 1.0 - smoothstep(1.6, 3.2, absf(o - street.x)))
		var key := roundi((s0 + o) * 4.0)
		var ys := PackedFloat32Array()
		var rocks := PackedFloat32Array()
		var shades := PackedFloat32Array()
		var paths := PackedFloat32Array()
		for k in GroundArt.D.size():
			var y := lerpf(a.y[k], b.y[k], t) + (GroundArt.noise(key, k * 2 + side) - 0.5) * 2.0 * lerpf(a.jit[k], b.jit[k], t)
			var rock := lerpf(a.rock[k], b.rock[k], t)
			var shade := lerpf(a.shade[k], b.shade[k], t)
			if g > 0.0:
				y = lerpf(y, minf(y, -GroundArt.GULLY[k]), g)
				if k < 5:
					rock = lerpf(rock, 1.0 if k < 2 else 0.0, g)
					shade = lerpf(shade, 0.8, g)
			if k < 5 and flat > 0.0:
				y = lerpf(y, -0.05, flat)
				rock *= 1.0 - flat
				shade = lerpf(shade, 1.0, flat)
			y -= dipped * GroundArt.DIP
			ys.append(y)
			rocks.append(rock)
			shades.append(shade)
			paths.append(strip if k < 4 else 0.0)
		return [ys, rocks, shades, paths]

	## Height of the land `d` metres beyond the edge of the path.
	func height(o: float, side: int, d: float) -> float:
		var ys: PackedFloat32Array = profile(o, side)[0]
		var dipped: float = dip.call(o) if dip.is_valid() else 0.0
		if d <= GroundArt.D[0]:
			return lerpf(-dipped * GroundArt.DIP, ys[0], clampf(d / GroundArt.D[0], 0.0, 1.0))
		for k in range(1, GroundArt.D.size()):
			if d <= GroundArt.D[k]:
				return lerpf(ys[k - 1], ys[k], inverse_lerp(GroundArt.D[k - 1], GroundArt.D[k], d))
		return ys[-1]


## 0..1 from two whole numbers, the same every time.
static func noise(a: int, b: int) -> float:
	return float(hash(a * 7349 + b * 113 + 17) & 0xffff) / 65535.0


## How much of the path's second and third surface there is at run
## distance s: runs of one surface, with a little of the first between two.
static func surface(s: float, data: Dictionary, seed: int) -> Vector2:
	var run := floori(s / SURFACE_RUN)
	var u := s - run * SURFACE_RUN
	var pick := noise(run, seed)
	var chance: Array = data.path_chance
	var amount := smoothstep(2.0, 7.5, u) * (1.0 - smoothstep(SURFACE_RUN - 7.5, SURFACE_RUN - 2.0, u))
	if pick < chance[0]:
		return Vector2.ZERO
	if pick < chance[0] + chance[1]:
		return Vector2(amount, 0.0)
	return Vector2(0.0, amount)


## The land of one chunk as a mesh.
static func terrain(spec: Spec) -> MeshInstance3D:
	var job := TerrainJob.new(spec)
	job.run(1 << 62)
	return job.node


## Builds the land of one chunk a few rows at a time: run() works until the
## clock (Time.get_ticks_usec) passes `deadline` and returns true once `node`
## is there, so the work can be spread over ticks (Chunk.work).
class TerrainJob:
	const COLUMNS := 25
	var node: MeshInstance3D
	var _spec: Spec
	var _plan: Array = [] # [offset, drop, all rock]: a cap is the end row again as rock, then down
	var _row := 0
	var _normal_row := 0
	var _verts := PackedVector3Array()
	var _uvs := PackedVector2Array()
	var _uv2s := PackedVector2Array()
	var _colours := PackedColorArray()
	var _normals := PackedVector3Array()

	func _init(spec: Spec) -> void:
		_spec = spec
		var rows := maxi(2, roundi((spec.to - spec.from) / (GroundArt.ROW * spec.coarse)))
		if spec.cap_start:
			_plan.append([spec.from, 46.0, 17.0])
			_plan.append([spec.from, 7.0, 4.5])
			_plan.append([spec.from, 0.0, 0.0])
		for i in rows + 1:
			_plan.append([lerpf(spec.from, spec.to, float(i) / rows), 0.0, -1.0])
		if spec.cap_end:
			_plan.append([spec.to, 0.0, 0.0])
			_plan.append([spec.to, 7.0, 4.5])
			_plan.append([spec.to, 46.0, 17.0])

	func run(deadline: int) -> bool:
		while _row < _plan.size():
			GroundArt._terrain_row(_spec, _plan[_row], _verts, _uvs, _uv2s, _colours)
			_row += 1
			if Time.get_ticks_usec() >= deadline:
				return false
		var count := _plan.size()
		if _normals.is_empty():
			_normals.resize(_verts.size())
		while _normal_row < count:
			var r := _normal_row
			for c in COLUMNS:
				var a := _verts[mini(r + 1, count - 1) * COLUMNS + c] - _verts[maxi(r - 1, 0) * COLUMNS + c]
				var b := _verts[r * COLUMNS + mini(c + 1, COLUMNS - 1)] - _verts[r * COLUMNS + maxi(c - 1, 0)]
				var n := b.cross(a)
				_normals[r * COLUMNS + c] = n.normalized() if n.length_squared() > 1e-8 else Vector3.UP
			_normal_row += 1
			if _normal_row % 4 == 0 and Time.get_ticks_usec() >= deadline:
				return false
		node = GroundArt._terrain_node(_spec, count, _verts, _normals, _uvs, _uv2s, _colours)
		return true


## One row of the land's mesh across the road, added to the arrays.
static func _terrain_row(spec: Spec, entry: Array, verts: PackedVector3Array, uvs: PackedVector2Array,
		uv2s: PackedVector2Array, colours: PackedColorArray) -> void:
	var data := spec.data
	var ground_tint: Color = data.ground_tint
	var path_tint: Color = data.path_tint
	var along0 := fposmod(spec.s0, 64.0)
	var o: float = entry[0]
	var drop: float = entry[1]
	var capped: bool = entry[2] >= 0.0
	var f: Transform3D = spec.frame.call(o)
	# A cap leans out from the end of the chunk.
	var lean: float = maxf(entry[2], 0.0) * (1.0 if o <= spec.from else -1.0)
	var apart := spec.apart_at(o)
	var dipped: float = spec.dip.call(o) if spec.dip.is_valid() else 0.0
	var w := surface(spec.s0 + o, data, spec.seed)
	var path_code := 1.0 if dipped < 0.15 and not capped else 0.5
	var row: Array = [] # [x, y, code, shade, lateral]
	for side: int in [-1, 1]:
		var half := spec.half_at(o, side)
		var p: Array = spec.profile(o, side)
		var part: Array = []
		if apart > 0.0:
			var inner := maxf(apart - 3.75, 0.0)
			part.append([inner, 0.0, path_code if inner < 0.4 else lerpf(0.5, path_code, 0.8), 1.0, -3.75])
			part.append([apart, 0.0, path_code, 1.0, 0.0])
			part.append([apart + 3.75, 0.0, lerpf(0.5, path_code, 0.8), 1.0, 3.75])
			half = apart + 3.75
		else:
			part.append([half * 0.3, 0.0, path_code, 1.0, half * 0.3])
			part.append([half * 0.65, 0.0, path_code, 1.0, half * 0.65])
			part.append([half, 0.0, lerpf(0.5, path_code, 0.8), 1.0, half])
		for k in D.size():
			var code: float = 0.5 - 0.5 * p[1][k]
			if p[3][k] > 0.0:
				code = lerpf(code, 1.0, p[3][k])
			part.append([half + D[k], p[0][k] + dipped * DIP, code, p[2][k], half + D[k]])
		# The land falls away on the outside: a rocky slope down to the
		# water, so it is not hollow seen from afar.
		var last: Array = part[-1]
		var watery: bool = spec.sides_to[0 if side < 0 else 1] == "water"
		var wobble := GroundArt.noise(roundi((spec.s0 + o) * 4.0), 31 + side)
		part.append([last[0] + (1.0 if watery else 7.0 + 4.0 * wobble), last[1] - (2.0 if watery else 15.0), 0.0, 1.0, last[4] + 9.0])
		part.append([last[0] + (2.0 if watery else 17.0 + 5.0 * wobble), last[1] - (4.0 if watery else 47.0), 0.0, 0.9, last[4] + 30.0])
		if side < 0:
			part.reverse()
			for c: Array in part:
				row.append([-c[0], c[1], c[2], c[3], -c[4]])
			var mid_code := path_code if apart < 4.0 else 0.5
			row.append([0.0, 0.0, mid_code, 1.0, -apart])
		else:
			row.append_array(part)
	for c: Array in row:
		var code: float = c[2]
		if capped and entry[1] > 0.0:
			code = 0.0
		elif capped:
			code = minf(code, 0.5)
		# The face of a cap is uneven, like the land beside it.
		var rough := 0.75 + 0.5 * GroundArt.noise(roundi(c[0] * 3.0), roundi(drop)) if drop > 0.0 else 1.0
		verts.append(f * Vector3(c[0], c[1] - dipped * DIP - drop - SINK, lean * rough))
		uvs.append(Vector2(c[4], along0 + o + drop * 0.6))
		uv2s.append(w if code > 0.5 else Vector2.ZERO)
		var tint := path_tint if code > 0.75 else (Color(0.5, 0.5, 0.5) if code < 0.25 else ground_tint)
		tint = tint * float(c[3])
		colours.append(Color(tint.r, tint.g, tint.b, code))


## The mesh from the rows.
static func _terrain_node(spec: Spec, count: int, verts: PackedVector3Array, normals: PackedVector3Array,
		uvs: PackedVector2Array, uv2s: PackedVector2Array, colours: PackedColorArray) -> MeshInstance3D:
	var data := spec.data
	var columns := TerrainJob.COLUMNS
	var indices := PackedInt32Array()
	for r in count - 1:
		for c in columns - 1:
			var i := r * columns + c
			indices.append_array([i, i + columns, i + 1, i + 1, i + columns, i + columns + 1])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TEX_UV2] = uv2s
	arrays[Mesh.ARRAY_COLOR] = colours
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material()
	TrackArt.set_solid(node, material(true), material())
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visibility_range_end = spec.far
	var layers: Array = data.path
	node.set_instance_shader_parameter("path_layers",
			Vector3(Envs.layer(layers[0]), Envs.layer(layers[1]), Envs.layer(layers[2])))
	node.set_instance_shader_parameter("base_layer", Envs.layer(data.base))
	node.set_instance_shader_parameter("trail", data.get("trail", 0.0))
	node.set_instance_shader_parameter("verge_layer", Envs.layer(data.get("verge", data.base)))
	return node


## What stands and lies beside the path on each kind of side, per 40 m:
## [piece, how many, nearest, furthest (beyond the path edge), smallest,
## largest, sunk this far into the ground].
const DRESSING := {
	"forest": [
		# Giants right at the edge of the trail, so the way between them is
		# narrow (env_forest_uphill.jpg); their roots reach to the lanes.
		["big_pine", 3.2, 2.7, 4.6, 1.15, 1.6, 0.3], ["big_pine", 3.0, 5.5, 17.0, 0.9, 1.4, 0.3],
		["pine", 3.5, 4.0, 16.0, 0.8, 1.6, 0.3], ["pine_small", 2.5, 1.4, 9.0, 0.7, 1.4, 0.1],
		["pine_far", 14.0, 12.0, 38.0, 1.3, 2.4, 0.5],
		["rock", 4.4, 0.6, 5.0, 0.35, 1.25, 0.15], ["log", 1.0, 1.6, 6.0, 0.8, 1.2, 0.05],
		["cairn", 1.2, 0.7, 2.2, 0.8, 1.2, 0.05], ["bush", 1.6, 1.2, 8.0, 0.5, 1.0, 0.1],
		["fern", 8.0, 0.35, 6.5, 0.8, 1.5, 0.05], ["tuft", 4.0, 0.3, 4.5, 0.8, 1.5, 0.03],
		["stump", 0.5, 1.5, 6.0, 0.8, 1.2, 0.0]],
	"cliff": [
		["rock", 3.6, 0.7, 5.0, 0.4, 1.3, 0.15], ["bush", 2.6, 1.0, 5.0, 0.6, 1.2, 0.1],
		["tuft", 9.0, 0.3, 4.5, 0.9, 1.9, 0.03], ["fern", 3.0, 0.5, 5.0, 0.8, 1.3, 0.05],
		["pine", 5.0, 12.5, 24.0, 0.8, 1.5, 0.3], ["pine_small", 1.2, 1.6, 5.0, 0.6, 1.1, 0.1],
		["big_pine", 1.0, 13.0, 22.0, 0.7, 1.0, 0.3], ["pine_far", 9.0, 17.0, 38.0, 1.2, 2.2, 0.5],
		["cairn", 0.4, 1.0, 2.6, 0.8, 1.2, 0.05], ["log", 0.35, 1.5, 4.0, 0.8, 1.1, 0.1],
		["brazier", 0.1, 1.0, 2.0, 1.0, 1.0, 0.0],
		["wheelbarrow", 0.14, 1.3, 2.6, 1.0, 1.0, 0.0], ["pots", 0.2, 1.0, 2.4, 0.9, 1.1, 0.0]],
	"water": [
		["rock", 4.2, 0.7, 6.5, 0.4, 1.4, 0.2], ["bush", 2.0, 0.9, 3.2, 0.6, 1.1, 0.1],
		["tuft", 10.0, 0.3, 3.4, 0.9, 1.9, 0.03], ["log", 0.4, 1.5, 4.0, 0.8, 1.1, 0.1],
		["wheelbarrow", 0.12, 1.2, 2.2, 1.0, 1.0, 0.0], ["pots", 0.15, 1.0, 2.0, 0.9, 1.1, 0.0]],
}
## Small things are left out from further off than this.
## (They fade out one by one over the last metres: TrackArt, fading. Wood is
## drawn to TrackArt.SOLID_RANGE at least, so it never needs to fade close by.)
const NEAR_ONLY := {"tuft": 60.0, "fern": 75.0, "bush": 130.0, "cairn": 130.0, "stump": 130.0, "log": 130.0,
	"rock": 170.0, "pine_small": 150.0, "wheelbarrow": 130.0, "pots": 130.0}
## What takes the colour of the trees of the environment.
const TREES := ["pine", "pine_small", "pine_far", "big_pine"]
const PLANTS := ["fern", "tuft"]
## What the GRAFIKK setting leaves some of out (Graphics.clutter).
const THINNED := ["fern", "tuft", "bush", "rock", "cairn", "stump", "log"]


## Trees, rocks, bushes and so on for one chunk, as batches (one draw call
## per kind of piece). `clear`: Callable(offset, side, d) -> bool, false
## where nothing may stand.
static func dressing(spec: Spec, clear: Callable) -> Array[Node3D]:
	var job := DressJob.new(spec, clear)
	job.run(1 << 62)
	return job.nodes


## Places the dressing of one chunk a kind of piece at a time: run() works
## until the clock (Time.get_ticks_usec) passes `deadline` and returns true
## once all of `nodes` are there, so the work can be spread over ticks.
class DressJob:
	var nodes: Array[Node3D] = []
	var _spec: Spec
	var _clear: Callable
	var _rng := RandomNumberGenerator.new()
	var _tasks: Array = [] # [side, from, to, item of DRESSING]
	var _next := 0
	var _batches := {}
	var _made := 0

	func _init(spec: Spec, clear: Callable) -> void:
		_spec = spec
		_clear = clear
		_rng.seed = spec.seed * 977 + roundi(spec.s0)
		var span := spec.to - spec.from
		for side: int in [-1, 1]:
			var index := 0 if side < 0 else 1
			for which: int in 2:
				# The first stretch of a chunk may still be the land of the one before.
				var kind: String = spec.sides_from[index] if which == 0 else spec.sides_to[index]
				var from := spec.from if which == 0 else spec.from + minf(16.0, span)
				var to := spec.from + minf(16.0, span) if which == 0 else spec.to
				if to - from < 1.0:
					continue
				for item: Array in GroundArt.DRESSING[kind]:
					_tasks.append([side, from, to, item])

	func run(deadline: int) -> bool:
		while _next < _tasks.size():
			_place(_tasks[_next])
			_next += 1
			if Time.get_ticks_usec() >= deadline:
				return false
		var batches: Array = _batches.values()
		while _made < batches.size():
			var batch: TrackArt.Batch = batches[_made]
			if _spec.far > 0.0:
				batch.range_end = minf(_spec.far, batch.range_end) if batch.range_end > 0.0 else _spec.far
			nodes.append(batch.node())
			_made += 1
			if Time.get_ticks_usec() >= deadline:
				return _made == batches.size()
		return true

	func _place(task: Array) -> void:
		var spec := _spec
		var rng := _rng
		var side: int = task[0]
		var from: float = task[1]
		var to: float = task[2]
		var item: Array = task[3]
		var tree_tint: Color = spec.data.tree_tint
		var plant_tint: Color = spec.data.get("plant_tint", Color.WHITE)
		var want: float = item[1] * (to - from) / 40.0
		var count := int(want) + (1 if rng.randf() < want - int(want) else 0)
		for i in count:
			var o := rng.randf_range(from, to)
			var d := lerpf(item[2], item[3], rng.randf())
			var size := rng.randf_range(item[4], item[5])
			var turn := rng.randf() * TAU
			var shade := rng.randf()
			if not _clear.call(o, side, d):
				continue
			# GRAFIKK: on Lav only a share of the small things is placed (trees and
			# what the place is made of stay). The draws above are made all the same.
			if Graphics.clutter < 1.0 and THINNED.has(item[0]) and fposmod(shade * 7.919, 1.0) >= Graphics.clutter:
				continue
			var edge := spec.half_at(o, side) + spec.apart_at(o)
			var f: Transform3D = spec.frame.call(o)
			var at := f * Vector3(side * (edge + d), spec.height(o, side, d) - item[6] * size, 0.0)
			var name: String = item[0]
			if not _batches.has(name):
				_batches[name] = TrackArt.Batch.new(name)
				_batches[name].range_end = GroundArt.NEAR_ONLY.get(name, 0.0)
			var colour := Color.WHITE.darkened(shade * 0.18)
			if GroundArt.TREES.has(name):
				colour = colour * tree_tint
			elif GroundArt.PLANTS.has(name):
				colour = colour * plant_tint
			_batches[name].add(Transform3D(Basis(Vector3.UP, turn) * Basis.from_scale(Vector3.ONE * size), at), colour)


## Animals beside the path of one chunk (see Fauna): now and then a deer
## bounding off between the trees or along the top of the cliff, a boar
## rooting near the path, a raven on the ground. Never on the path. Null
## when there are none.
static func fauna(spec: Spec, clear: Callable) -> Node3D:
	var span := spec.to - spec.from
	if span < 29.0 or spec.coarse > 1.0:
		return null
	var rng := RandomNumberGenerator.new()
	rng.seed = spec.seed * 53 + roundi(spec.s0) * 7 + 1
	# GRAFIKK: on Lav only some stretches have animals.
	if Graphics.fauna < 1.0 and rng.randf() >= Graphics.fauna:
		return null
	var herd := Fauna.Herd.new()
	# (The first 16 m of a chunk may still be the land of the one before.)
	var first := spec.from + 16.0
	for side: int in [-1, 1]:
		var kind: String = spec.sides_to[0 if side < 0 else 1]
		var place := func(o: float, d: float) -> Vector3:
			var f: Transform3D = spec.frame.call(o)
			return f * Vector3(side * (spec.half_at(o, side) + spec.apart_at(o) + d), spec.height(o, side, d) - 0.04, 0.0)
		var o := rng.randf_range(first, spec.to - 2.0)
		var d := rng.randf_range(0.7, 2.4)
		if rng.randf() < 0.3 and clear.call(o, side, d):
			herd.rest(Fauna.RAVEN_PERCH, place.call(o, d), rng.randf_range(0.85, 1.1), rng.randf())
		if kind == "water":
			continue
		var near := 6.5 if kind == "forest" else 13.5
		o = rng.randf_range(first, maxf(spec.to - 14.0, first))
		if rng.randf() < 0.3 and clear.call(o, side, near):
			herd.run(Fauna.DEER, place.call(o, near + rng.randf() * 3.0),
					place.call(minf(o + rng.randf_range(9.0, 15.0), spec.to), near + rng.randf_range(12.0, 17.0)),
					rng.randf_range(5.5, 7.5), 0.75, 8.0, rng.randf(), rng.randf_range(0.9, 1.1))
		o = rng.randf_range(first, spec.to - 2.0)
		d = rng.randf_range(2.6, 5.0)
		if rng.randf() < 0.25 and clear.call(o, side, d):
			herd.rest(Fauna.BOAR, place.call(o, d), rng.randf_range(0.9, 1.1), rng.randf())
	return herd.node(130.0)


## Shafts of light slanting down between the trees beside the path.
static func shafts(spec: Spec, colour: Color) -> Node3D:
	if _shaft_mesh == null:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var corners: Array = [[Vector3(-0.5, 0.0, 0.0), Vector2(0, 0)], [Vector3(0.5, 0.0, 0.0), Vector2(1, 0)],
			[Vector3(0.5, 1.0, 0.0), Vector2(1, 1)], [Vector3(-0.5, 1.0, 0.0), Vector2(0, 1)]]
		for i: int in [0, 1, 2, 0, 2, 3]:
			st.set_uv(corners[i][1])
			st.add_vertex(corners[i][0])
		_shaft_mesh = st.commit()
		var shader := Shader.new()
		shader.code = TrackArt.with_fade(SHAFT_SHADER)
		var m := ShaderMaterial.new()
		m.shader = shader
		_shaft_mesh.surface_set_material(0, m)
	var rng := RandomNumberGenerator.new()
	rng.seed = spec.seed * 31 + roundi(spec.s0) + 5
	var count := maxi(1, roundi((spec.to - spec.from) / 16.0))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = _shaft_mesh
	mm.instance_count = count
	for i in count:
		var o := rng.randf_range(spec.from, spec.to)
		var side := -1 if rng.randf() < 0.5 else 1
		var f: Transform3D = spec.frame.call(o)
		var x := side * (spec.half_at(o, side) + rng.randf_range(-1.5, 7.0))
		# They lean the way the sun shines, and face the runner.
		var basis := Basis(Vector3.FORWARD, rng.randf_range(0.25, 0.5)) * Basis.from_scale(
				Vector3(rng.randf_range(2.0, 4.5), rng.randf_range(16.0, 24.0), 1.0))
		mm.set_instance_transform(i, Transform3D(f.basis * basis, f * Vector3(x, -1.0, 0.0)))
		mm.set_instance_color(i, Color(colour.r, colour.g, colour.b, rng.randf_range(0.35, 0.8)))
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	TrackArt.set_range(node, 0.0, 120.0, 55.0)
	return node
