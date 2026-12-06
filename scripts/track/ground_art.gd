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
instance uniform vec3 path_layers = vec3(0.0, 1.0, 2.0);
instance uniform float base_layer = 3.0;
uniform float rock_layer = 5.0;
void fragment() {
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
		c *= 1.0 - 0.12 * rut;
		on_path = smoothstep(0.4, 0.6, path + (a.a - 0.5) * 0.7);
	}
	if (on_path < 0.99) {
		vec4 g = rock > 0.5 ? textureGrad(layers, vec3(uv * 0.45, rock_layer), dx * 0.45, dy * 0.45)
				: textureGrad(layers, vec3(uv, base_layer), dx, dy);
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
void fragment() {
	float across = sin(UV.x * PI);
	float along = smoothstep(0.0, 0.25, UV.y) * smoothstep(1.0, 0.5, UV.y);
	ALBEDO = COLOR.rgb * across * across * along * COLOR.a;
}
"

static var _material: ShaderMaterial
static var _shaft_mesh: ArrayMesh


static func material() -> ShaderMaterial:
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
		shader.code = SHADER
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
	var data := spec.data
	var ground_tint: Color = data.ground_tint
	var path_tint: Color = data.path_tint
	var rows := maxi(2, roundi((spec.to - spec.from) / (ROW * spec.coarse)))
	var offsets: Array[float] = []
	# [offset, drop, all rock]: a cap is the end row again as rock, then down.
	var plan: Array = []
	if spec.cap_start:
		plan.append([spec.from, 46.0, 17.0])
		plan.append([spec.from, 7.0, 4.5])
		plan.append([spec.from, 0.0, 0.0])
	for i in rows + 1:
		plan.append([lerpf(spec.from, spec.to, float(i) / rows), 0.0, -1.0])
	if spec.cap_end:
		plan.append([spec.to, 0.0, 0.0])
		plan.append([spec.to, 7.0, 4.5])
		plan.append([spec.to, 46.0, 17.0])
	var columns := 25
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var uv2s := PackedVector2Array()
	var colours := PackedColorArray()
	var along0 := fposmod(spec.s0, 64.0)
	for entry: Array in plan:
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
	var count := plan.size()
	var normals := PackedVector3Array()
	normals.resize(verts.size())
	for r in count:
		for c in columns:
			var a := verts[mini(r + 1, count - 1) * columns + c] - verts[maxi(r - 1, 0) * columns + c]
			var b := verts[r * columns + mini(c + 1, columns - 1)] - verts[r * columns + maxi(c - 1, 0)]
			var n := b.cross(a)
			normals[r * columns + c] = n.normalized() if n.length_squared() > 1e-8 else Vector3.UP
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
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visibility_range_end = spec.far
	var layers: Array = data.path
	node.set_instance_shader_parameter("path_layers",
			Vector3(Envs.layer(layers[0]), Envs.layer(layers[1]), Envs.layer(layers[2])))
	node.set_instance_shader_parameter("base_layer", Envs.layer(data.base))
	return node


## What stands and lies beside the path on each kind of side, per 40 m:
## [piece, how many, nearest, furthest (beyond the path edge), smallest,
## largest, sunk this far into the ground].
const DRESSING := {
	"forest": [
		["big_pine", 4.5, 2.2, 8.0, 1.0, 1.5, 0.3], ["big_pine", 2.0, 8.0, 18.0, 0.9, 1.4, 0.3],
		["pine", 4.0, 4.0, 16.0, 0.8, 1.6, 0.3], ["pine_far", 14.0, 12.0, 38.0, 1.3, 2.4, 0.5],
		["rock", 2.2, 1.0, 6.0, 0.35, 1.1, 0.15], ["log", 0.7, 1.6, 6.0, 0.8, 1.2, 0.05],
		["cairn", 0.5, 1.0, 2.6, 0.8, 1.2, 0.05], ["bush", 3.0, 1.2, 8.0, 0.5, 1.0, 0.1],
		["tuft", 7.0, 0.5, 4.5, 0.8, 1.6, 0.03], ["stump", 0.5, 1.5, 6.0, 0.8, 1.2, 0.0]],
	"cliff": [
		["rock", 3.0, 0.9, 5.0, 0.4, 1.3, 0.15], ["bush", 3.0, 1.0, 5.0, 0.6, 1.2, 0.1],
		["tuft", 7.0, 0.4, 4.5, 0.8, 1.7, 0.03], ["pine", 5.0, 12.5, 24.0, 0.8, 1.5, 0.3],
		["big_pine", 1.0, 13.0, 22.0, 0.7, 1.0, 0.3], ["pine_far", 9.0, 17.0, 38.0, 1.2, 2.2, 0.5],
		["cairn", 0.3, 1.0, 2.6, 0.8, 1.2, 0.05]],
	"water": [
		["rock", 3.5, 0.9, 6.5, 0.4, 1.4, 0.2], ["bush", 2.2, 0.9, 3.2, 0.6, 1.1, 0.1],
		["tuft", 8.0, 0.4, 3.4, 0.8, 1.7, 0.03], ["log", 0.3, 1.5, 4.0, 0.8, 1.1, 0.1]],
}
## Small things are left out from further off than this.
const NEAR_ONLY := {"tuft": 70.0, "bush": 110.0, "cairn": 110.0, "stump": 110.0, "log": 130.0, "rock": 170.0}


## Trees, rocks, bushes and so on for one chunk, as batches (one draw call
## per kind of piece). `clear`: Callable(offset, side, d) -> bool, false
## where nothing may stand.
static func dressing(spec: Spec, clear: Callable) -> Array[Node3D]:
	var rng := RandomNumberGenerator.new()
	rng.seed = spec.seed * 977 + roundi(spec.s0)
	var batches := {}
	var span := spec.to - spec.from
	var tree_tint: Color = spec.data.tree_tint
	for side: int in [-1, 1]:
		var index := 0 if side < 0 else 1
		for which: int in 2:
			# The first stretch of a chunk may still be the land of the one before.
			var kind: String = spec.sides_from[index] if which == 0 else spec.sides_to[index]
			var from := spec.from if which == 0 else spec.from + minf(16.0, span)
			var to := spec.from + minf(16.0, span) if which == 0 else spec.to
			if to - from < 1.0:
				continue
			for item: Array in DRESSING[kind]:
				var want: float = item[1] * (to - from) / 40.0
				var count := int(want) + (1 if rng.randf() < want - int(want) else 0)
				for i in count:
					var o := rng.randf_range(from, to)
					var d := lerpf(item[2], item[3], rng.randf())
					var size := rng.randf_range(item[4], item[5])
					var turn := rng.randf() * TAU
					var shade := rng.randf()
					if not clear.call(o, side, d):
						continue
					var edge := spec.half_at(o, side) + spec.apart_at(o)
					var f: Transform3D = spec.frame.call(o)
					var at := f * Vector3(side * (edge + d), spec.height(o, side, d) - item[6] * size, 0.0)
					var name: String = item[0]
					if not batches.has(name):
						batches[name] = TrackArt.Batch.new(name)
						batches[name].range_end = NEAR_ONLY.get(name, 0.0)
					var colour := Color.WHITE.darkened(shade * 0.18)
					if name.contains("pine"):
						colour = colour * tree_tint
					batches[name].add(Transform3D(Basis(Vector3.UP, turn) * Basis.from_scale(Vector3.ONE * size), at), colour)
	var result: Array[Node3D] = []
	for batch: TrackArt.Batch in batches.values():
		if spec.far > 0.0:
			batch.range_end = minf(spec.far, batch.range_end) if batch.range_end > 0.0 else spec.far
		result.append(batch.node())
	return result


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
		shader.code = SHAFT_SHADER
		var m := ShaderMaterial.new()
		m.shader = shader
		_shaft_mesh.surface_set_material(0, m)
	var rng := RandomNumberGenerator.new()
	rng.seed = spec.seed * 31 + roundi(spec.s0) + 5
	var count := maxi(1, roundi((spec.to - spec.from) / 22.0))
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
	node.visibility_range_end = 120.0
	return node
