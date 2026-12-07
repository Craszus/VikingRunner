class_name GroundArt
## The land the road runs over in "ground" environments (Envs.DATA): one
## mesh per chunk with the path on it (gravel, mud, flagstones... blended
## softly, docs/references/runner_shore_path.jpg), the banks, cliffs and
## forest floor beside it, and what grows and lies there.
##
## The surface is painted textures in one GPU-compressed texture array
## (textures/env/ground_layers.png, tools/make_env_textures.py), picked per
## vertex: the colour's alpha says path (1), plain ground (0.5) or rock (0),
## UV2 how much of the path's second and third surface. The vertices only
## say roughly where each surface is; the shader breaks one into the next in
## ragged patches, by noise laid over the land in metres and by the height
## painted into each texture's alpha (see SHADER). The grass is lighter, drier
## or darker in patches, with bare soil showing here and there; rock is drawn
## in flat angular faces, with soil at its foot and grass on its ledges. Nothing here knows about
## gameplay: the path lies exactly where the lanes are (y = 0 on the centre
## line's frame).

## Distances beyond the edge of the path where the land is shaped.
const D: Array[float] = [0.9, 3.0, 5.0, 6.5, 8.0, 9.5, 11.0, 18.0, 28.0, 40.0]
const ROW := 2.5 ## metres between rows of the mesh, along the road
## What lies beside the path: height at each D, how much it varies, how
## much is bare rock, and how light it is painted.
const SIDES := {
	"forest": {
		"y": [-0.05, 0.1, 0.36, 0.55, 0.87, 1.18, 1.5, 3.4, 6.5, 10.0],
		"jit": [0.0, 0.12, 0.2, 0.35, 0.4, 0.5, 0.7, 1.0, 1.3, 1.3],
		"rock": [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0],
		"shade": [1.0, 0.95, 0.92, 0.9, 0.88, 0.86, 0.85, 0.8, 0.78, 0.75]},
	# A rock wall in two steps (docs/references/runner_shore_path.jpg): a
	# grassy foot, a face, a ledge, a second face, and turf with trees on top.
	# Every row has its own heights, so the faces are broken and angular.
	"cliff": {
		"y": [-0.05, 0.12, 0.6, 2.9, 3.6, 6.4, 7.2, 9.5, 11.5, 13.0],
		"jit": [0.0, 0.1, 0.22, 0.7, 0.6, 0.9, 0.7, 0.9, 1.0, 1.0],
		"rock": [0.0, 0.0, 0.3, 1.0, 1.0, 1.0, 0.75, 0.0, 0.0, 0.0],
		"shade": [1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 0.95, 0.9, 0.85]},
	"water": {
		"y": [-0.08, -0.4, -1.03, -1.5, -2.2, -2.9, -3.6, -7.0, -11.0, -14.0],
		"jit": [0.0, 0.08, 0.15, 0.2, 0.25, 0.28, 0.3, 0.3, 0.3, 0.3],
		"rock": [0.0, 0.0, 0.55, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0],
		"shade": [1.0, 0.95, 0.88, 0.8, 0.72, 0.63, 0.55, 0.4, 0.4, 0.4]},
}
const GULLY: Array[float] = [1.3, 3.6, 3.9, 4.0, 4.0, 4.0, 4.0, 3.2, 1.2, 0.0] ## depth of a side gully at each D
## The land lies this far under the height the game walks on, so planks
## laid on it (a crossing, a side lane) are never in it.
const SINK := 0.03
const DIP := 4.6 ## depth of the stream bed a plank crossing spans
## How much path the mesh says there is at the edge of the lanes (none at
## D[0] beyond it): the shader bends the edge in and out between and within.
const EDGE := 0.74
const SURFACE_RUN := 36.0 ## metres of one path surface before the next, about
## Height over the surface the game walks on of the dirt lying over plank
## ends (spill()): just clear of the boards.
const SPILL_LIFT := 0.024
const SPILL_RANGE := 110.0
const HARD := ["flag"] ## surfaces that are laid, not loose

## How one surface turns into another (docs/references/runner_shore_path.jpg:
## gravel spilt over the flagstones, mud creeping into the gravel, grass and
## moss growing in from the sides, plank ends sunk in the dirt):
##  - The mesh gives each pixel soft weights: of the path against the ground
##    beside it (COLOR.a) and of the path's three surfaces (UV2), changing
##    over many metres and askew across the lanes (surface()).
##  - `blend` noise (the array's last layer, 64 m a tile, so it is the same
##    wherever chunks meet) pushes those weights up and down in lobes of
##    5-12 m with patches of 1-3 m on them, most where two surfaces are even.
##  - Each texture's alpha is its height. The surface that stands highest
##    after that wins the pixel: gravel fills the joints between flagstones
##    before it covers them, pebbles show through the edge of the mud, grass
##    comes up between the stones first.
##  - Puddles lie in the mud where the noise's other lobes (hollows) are low.
##  - Beside the path the same noise makes the grass dry and pale in some
##    patches, lush and dark in others, and bare (the `soil` layer) where it
##    is worn through; where rock (the cliff, the shore) meets grass there is
##    a ragged band of soil, and grass grows on the rock's ledges.
## Texture samples per pixel: 1 on plain path; 2 on plain ground or rock
## (it and the noise), 3 in a bare patch; 3 where two surfaces mix (two
## surfaces and the noise); 3-4 at the edge of the path (surface, noise,
## ground beside it, + one where surfaces mix too); 4 where rock meets grass
## (both, the noise, the soil); one more for the verge on a forest trail.
## At most 5.
## `detail` 0 (GRAFIKK Lav): no noise texture, no puddles and no soil
## texture; the borders are bent by sine waves and broken up by the heights
## alone, bare patches are the grass painted brown. One sample on plain ground.
## `spill` 1: the mesh is dirt lying over plank ends (spill()); COLOR.a is how
## much there is of it, and nothing is drawn where there is none. That is
## the same shader with SPILL_CUT put in (material_spill): the land's own
## never throws a pixel away, so the GPU can skip what is hidden.
const SPILL_CUT := "if (pile < 0.5) {
				discard;
			}"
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
uniform float spill = 0.0;
uniform float rock_layer = 5.0;
uniform float blend_layer = 9.0;
uniform float mud_layer = 1.0;
uniform float soil_layer = 9.0;
uniform float detail = 1.0;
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
	if (spill > 0.5) {
		path = 1.0;
		rock = 0.0;
	}
	vec2 w = clamp(UV2, 0.0, 1.0);
	float w0 = clamp(1.0 - w.x - w.y, 0.0, 1.0);
	// Noise in metres (-1..1): `bend`, lobes of 5-12 m with patches of 1-3 m
	// on them, and `hollows`, other wide lobes. Only looked up where it is
	// used: at the edge of the path, where surfaces mix, in mud, on a trail.
	float bend = 0.0;
	float hollows = 0.0;
	vec3 is_mud = vec3(equal(path_layers, vec3(mud_layer)));
	// The plane of the triangle, for rock: flat angular faces.
	vec3 facet = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	facet = dot(facet, VIEW) < 0.0 ? -facet : facet;
	if (detail < 0.5) {
		bend = 0.38 * (sin(UV.x * 0.89 + UV.y * 0.393) + sin(UV.y * 0.687 - UV.x * 0.55))
				+ 0.4 * sin(UV.x * 2.9 + UV.y * 0.49) * sin(UV.y * 2.16 - UV.x * 0.7);
		hollows = 0.9 * sin(UV.x * 0.61 - UV.y * 0.275) * sin(UV.y * 0.491 + UV.x * 0.3 + 1.7);
	} else if (path < 0.999 || max(w0, max(w.x, w.y)) < 0.996 || dot(vec3(w0, w), is_mud) > 0.004
			|| trail > 0.0 || spill > 0.5) {
		vec4 n = textureGrad(layers, vec3(uv * 0.0625, blend_layer), dx * 0.0625, dy * 0.0625);
		bend = (n.a - 0.5) * 1.8;
		hollows = n.g * 2.0 - 1.0;
	}
	vec3 c = vec3(0.0);
	float on_path = 0.0;
	float cover = COLOR.a;
	vec4 v = vec4(0.0);
	bool has_v = false;
	if (path > 0.02) {
		// The path's three surfaces: weight, bent by the noise where two are
		// mixed, plus height. The highest wins, with a narrow soft edge.
		vec3 score = vec3(-1.0);
		vec4 a = vec4(0.0);
		vec4 b1 = vec4(0.0);
		vec4 b2 = vec4(0.0);
		if (w0 > 0.004) {
			a = textureGrad(layers, vec3(uv, path_layers.x), dx, dy);
			score.x = w0 + a.a * 0.36;
		}
		// The second and third surface repeat at another size than the first.
		if (w.x > 0.004) {
			b1 = textureGrad(layers, vec3(uv * 0.62, path_layers.y), dx * 0.62, dy * 0.62);
			score.y = w.x + bend * 4.0 * w.x * (1.0 - w.x) + b1.a * 0.36;
		}
		if (w.y > 0.004) {
			b2 = textureGrad(layers, vec3(uv * 0.62, path_layers.z), dx * 0.62, dy * 0.62);
			score.z = w.y - bend * 4.0 * w.y * (1.0 - w.y) + b2.a * 0.36;
		}
		float top = max(score.x, max(score.y, score.z));
		vec3 share = clamp((score - top) / 0.05 + 1.0, 0.0, 1.0);
		share /= share.x + share.y + share.z;
		vec4 p = a * share.x + b1 * share.y + b2 * share.z;
		c = p.rgb;
		// Where two surfaces meet, what lies under shows damp and dark.
		c *= 1.0 - 0.22 * (1.0 - max(share.x, max(share.y, share.z))) * 2.0;
		// Mud (runner_shore_path.jpg): wet and dark umber where it lies deep,
		// dried to a paler, greyer crust where it thins out towards another
		// surface or the grass, most on what stands highest.
		float mud = dot(share, is_mud);
		if (mud > 0.004) {
			float deep = min(dot(vec3(w0, w), is_mud), path) + bend * 0.2;
			float dry = mud * (1.0 - smoothstep(0.45, 0.9, deep)) * (0.35 + 0.9 * p.a);
			vec3 crust = mix(vec3(dot(c, vec3(0.3, 0.55, 0.15))), c, 0.7) * 1.5;
			c = mix(c, crust, clamp(dry, 0.0, 1.0) * 0.75);
		}
		if (detail > 0.5) {
			// Puddles in the hollows of the mud, pale with the sky from afar;
			// the mud round them wet and dark, and damp in the wider hollows.
			c *= 1.0 - 0.2 * mud * (1.0 - smoothstep(-0.55, 0.15, hollows + (p.a - 0.5) * 0.3));
			float low = hollows + bend * 0.12 + (p.a - 0.5) * 0.1;
			float wet = mud * (1.0 - smoothstep(-0.89, -0.84, low));
			c *= 1.0 - 0.28 * mud * (1.0 - smoothstep(-0.87, -0.6, low));
			float glance = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
			c = mix(c, mix(vec3(0.055, 0.095, 0.125), vec3(0.3, 0.4, 0.5), glance), wet);
		}
		// Worn a little darker where the wheels and feet go.
		float rut = exp(-pow((abs(UV.x) - 1.25) / 0.22, 2.0));
		c *= 1.0 - 0.12 * rut * (1.0 - trail);
		// The edge of the path: the noise bends it in and out, and the ground
		// beside it comes up first in what lies low.
		float edge = path + bend * 0.62 * clamp((1.0 - path) * 4.0, 0.0, 1.0) + (p.a - 0.5) * 0.45;
		on_path = smoothstep(0.44, 0.56, edge);
		if (spill > 0.5) {
			// Dirt over plank ends: thinner the further onto the boards, in
			// tongues and scattered stones; damp at its rim.
			float pile = cover + bend * 0.6 * 4.0 * cover * (1.0 - cover) + (p.a - 0.5) * 0.62 * smoothstep(0.0, 0.25, cover);
			//SPILL_CUT
			c *= 0.8 + 0.2 * smoothstep(0.5, 0.64, pile);
			on_path = 1.0;
		}
	}
	float verge = 0.0;
	if (trail > 0.0 && on_path > 0.0) {
		// The worn track wanders from side to side and is now wider, now
		// narrower (it comes round again every 64 m, like UV.y); its edge is
		// ragged by the height of what lies there.
		float k = UV.y * TAU / 64.0;
		float mid = 0.95 * sin(k * 2.0) + 0.55 * sin(k * 5.0 + 1.3);
		float wide = 1.3 + 0.35 * sin(k * 7.0 + 0.6) + 0.12 * sin(k * 19.0);
		float off = abs(UV.x - mid) - wide + bend * 0.25;
		v = textureGrad(layers, vec3(uv * 0.8, verge_layer), dx * 0.8, dy * 0.8);
		has_v = true;
		float worn = 1.0 - smoothstep(-0.25, 0.4, off + (v.a - 0.5) * 1.1);
		// Trodden pale in the middle, damp and dark along its edges.
		c *= 1.0 + 0.1 * (1.0 - smoothstep(0.0, 1.3, abs(UV.x - mid))) - 0.2 * smoothstep(-0.7, 0.0, off);
		verge = on_path * (1.0 - worn) * trail;
		c = mix(c, v.rgb * 0.82, verge / max(on_path, 0.001));
	}
	if (on_path < 0.99) {
		// The ground beside the path. Grass: lush and dark in some patches,
		// dry and pale in others, bare soil where it is worn through. Rock:
		// flat angular faces lit from above, grass and moss on its ledges, a
		// band of soil and scree where it meets the grass, ragged by the
		// noise and by what stands highest in each painting.
		float up = (INV_VIEW_MATRIX * vec4(facet, 0.0)).y;
		float ledge = rock > 0.02 ? smoothstep(0.8, 0.96, up) : 0.0;
		vec4 g = vec4(0.0);
		float bare = 0.0;
		float stone = 0.0;
		if (rock < 0.98 || ledge > 0.01) {
			g = textureGrad(layers, vec3(uv, base_layer), dx, dy);
			if (trail > 0.0) {
				// The forest floor near the trail is the same moss and roots.
				float near = 1.0 - smoothstep(4.5, 9.0, abs(UV.x));
				if (!has_v) {
					v = textureGrad(layers, vec3(uv * 0.8, verge_layer), dx * 0.8, dy * 0.8);
				}
				g = mix(g, v * 0.82, near * trail);
			}
			vec3 tone = mix(vec3(0.86, 0.94, 0.88), vec3(1.2, 1.09, 0.8), smoothstep(-0.15, 0.75, bend));
			tone *= 0.8 + 0.2 * smoothstep(-0.7, 0.1, hollows);
			g.rgb *= mix(vec3(1.0), tone, 1.0 - 0.6 * trail);
			bare = smoothstep(0.5, 0.6, hollows * 0.75 - bend * 0.45 - (g.a - 0.5) * 0.5) * (1.0 - trail);
		}
		vec3 r = vec3(0.0);
		if (rock > 0.02) {
			vec4 k = textureGrad(layers, vec3(uv.yx * 0.45, rock_layer), dx.yx * 0.45, dy.yx * 0.45);
			float edge = rock + bend * 0.45 * 4.0 * rock * (1.0 - rock) + (k.a - g.a) * 0.3 - ledge * 0.5;
			stone = smoothstep(0.46, 0.54, edge);
			bare = max(bare, smoothstep(0.2, 0.4, edge) * (1.0 - ledge) * (1.0 - 0.5 * trail));
			// Light on the faces that look up, dark under them; damp at the foot.
			r = k.rgb * mix(0.9, 1.2, smoothstep(0.1, 0.9, up)) * (0.8 + 0.2 * smoothstep(0.5, 0.8, edge));
		}
		if (bare > 0.01 && stone < 0.99) {
			if (detail > 0.5) {
				g.rgb = mix(g.rgb, textureGrad(layers, vec3(uv * 0.7, soil_layer), dx * 0.7, dy * 0.7).rgb, bare);
			} else {
				g.rgb = mix(g.rgb, vec3(dot(g.rgb, vec3(0.4, 0.5, 0.1))) * vec3(1.55, 1.1, 0.78), bare);
			}
		}
		g.rgb = mix(g.rgb, r, stone);
		NORMAL = normalize(mix(NORMAL, facet, stone * 0.85));
		// Trodden and damp where the grass meets the path.
		c = mix(g.rgb * (1.0 - 0.25 * smoothstep(0.0, 0.5, on_path)), c, on_path);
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
static var _spill: ShaderMaterial
static var _detail := 1.0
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
		var shader := Shader.new()
		shader.code = TrackArt.with_fade(SHADER)
		_material = ShaderMaterial.new()
		_material.shader = shader
		_material.set_shader_parameter("layers", load("res://textures/env/ground_layers.png"))
		_material.set_shader_parameter("rock_layer", Envs.layer("rock"))
		_material.set_shader_parameter("mud_layer", Envs.layer("mud"))
		_material.set_shader_parameter("soil_layer", Envs.layer("soil"))
		_material.set_shader_parameter("blend_layer", float(Envs.LAYERS.size()))
		_material.set_shader_parameter("detail", _detail)
	return _material


## The material of dirt lying over plank ends (spill()).
static func material_spill() -> ShaderMaterial:
	if _spill == null:
		_spill = material().duplicate()
		_spill.shader = Shader.new()
		_spill.shader.code = TrackArt.with_fade(SHADER.replace("//SPILL_CUT", SPILL_CUT))
		_spill.set_shader_parameter("spill", 1.0)
	return _spill


## GRAFIKK (Graphics.apply): whether the surfaces are blended by the noise
## texture, with puddles (true), or the cheaper way (see SHADER).
static func set_detail(on: bool) -> void:
	_detail = 1.0 if on else 0.0
	for m: ShaderMaterial in [_material, _solid, _spill]:
		if m != null:
			m.set_shader_parameter("detail", _detail)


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

	## Height, rock, shade and side street at each D on one side, and the
	## height there without what varies from row to row.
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
		var plain := PackedFloat32Array() # the heights without what varies from row to row
		for k in GroundArt.D.size():
			var near := GroundArt.D[k] < 20.0
			plain.append(lerpf(a.y[k], b.y[k], t))
			var y := plain[k] + (GroundArt.noise(key, k * 2 + side) - 0.5) * 2.0 * lerpf(a.jit[k], b.jit[k], t)
			var rock := lerpf(a.rock[k], b.rock[k], t)
			var shade := lerpf(a.shade[k], b.shade[k], t)
			if g > 0.0:
				y = lerpf(y, minf(y, -GroundArt.GULLY[k]), g)
				if near:
					rock = lerpf(rock, 1.0 if GroundArt.D[k] < 4.0 else 0.0, g)
					shade = lerpf(shade, 0.8, g)
			if near and flat > 0.0:
				y = lerpf(y, -0.05, flat)
				rock *= 1.0 - flat
				shade = lerpf(shade, 1.0, flat)
			y -= dipped * GroundArt.DIP
			ys.append(y)
			rocks.append(rock)
			shades.append(shade)
			paths.append(strip if GroundArt.D[k] < 12.0 else 0.0)
		return [ys, rocks, shades, paths, plain]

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


## The grass and forest floor are not one colour (docs/references/
## runner_shore_path.jpg): how the ground beside the path is tinted at run
## distance s, x metres to the side. Wide soft patches, some 8 m across, of
## lush darker green, of plain, and of dry yellowed grass. In the vertices, so
## it costs nothing to draw; the shader adds smaller patches (SHADER).
static func patch(s: float, x: float, seed: int) -> Color:
	var u := s / 7.0
	var v := x / 6.0 + 40.0
	var iu := floori(u)
	var iv := floori(v)
	var fu := u - iu
	var fv := v - iv
	fu = fu * fu * (3.0 - 2.0 * fu)
	fv = fv * fv * (3.0 - 2.0 * fv)
	var key := seed + 900
	var t := lerpf(lerpf(noise(iu * 131 + iv, key), noise((iu + 1) * 131 + iv, key), fu),
			lerpf(noise(iu * 131 + iv + 1, key), noise((iu + 1) * 131 + iv + 1, key), fu), fv)
	# Under 0.5 lush and dark, over it dry and pale.
	var dry := clampf((t - 0.5) * 2.4, -1.0, 1.0)
	if dry > 0.0:
		return Color(1.0 + 0.2 * dry, 1.0 + 0.1 * dry, 1.0 - 0.1 * dry)
	return Color(1.0 + 0.16 * dry, 1.0 + 0.08 * dry, 1.0 + 0.1 * dry)


## Which of the path's three surfaces (0, 1, 2 of Envs.DATA.path) run
## number `run` has: SURFACE_RUN metres of one, then the next.
static func surface_kind(run: int, data: Dictionary, seed: int) -> int:
	var pick := noise(run, seed)
	var chance: Array = data.path_chance
	if pick < chance[0]:
		return 0
	return 1 if pick < chance[0] + chance[1] else 2


## Where and how one run of surface gives way to the next, around run
## distance s: [surface before, surface after, the middle of the change (s),
## how long it takes (m), how far it lies askew at the edge of the lanes (m),
## how far it bows (m), where its wobble is]. Every change has its own: some
## are short, some drawn out, some cut across the path at a slant.
static func surface_change(s: float, data: Dictionary, seed: int) -> Array:
	var k := roundi(s / SURFACE_RUN)
	return [surface_kind(k - 1, data, seed), surface_kind(k, data, seed),
		k * SURFACE_RUN + (noise(k, seed + 71) - 0.5) * 8.0,
		lerpf(6.0, 13.0, noise(k, seed + 72)),
		(noise(k, seed + 73) - 0.5) * 8.0,
		(noise(k, seed + 74) - 0.5) * 3.5,
		noise(k, seed + 75) * TAU]


## How much of the path's second and third surface there is at run distance
## s, x metres to the side of the middle of the path (`change`: of that s,
## from surface_change): only where roughly. The shader makes patches of it.
static func surface(s: float, x: float, change: Array) -> Vector2:
	var across := clampf(x / 3.75, -1.2, 1.2)
	var middle: float = change[2] + change[4] * across + change[5] * (across * across - 0.5) 			+ 0.8 * sin(x * 0.9 + change[6])
	var t := clampf((s - middle) / change[3] + 0.5, 0.0, 1.0)
	var w := Vector3.ZERO
	w[change[0]] += 1.0 - t
	w[change[1]] += t
	return Vector2(w.y, w.z)


## The land of one chunk as a mesh.
static func terrain(spec: Spec) -> MeshInstance3D:
	var job := TerrainJob.new(spec)
	job.run(1 << 62)
	return job.node


## Builds the land of one chunk a few rows at a time: run() works until the
## clock (Time.get_ticks_usec) passes `deadline` and returns true once `node`
## is there, so the work can be spread over ticks (Chunk.work).
class TerrainJob:
	const COLUMNS := 31 # 2 * (3 on the path + D.size() + 2 falling away) + 1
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
	var change := surface_change(spec.s0 + o, data, spec.seed)
	var path_code := 1.0 if dipped < 0.15 and not capped else 0.5
	var row: Array = [] # [x, y, code, shade, lateral]
	for side: int in [-1, 1]:
		var half := spec.half_at(o, side)
		var p: Array = spec.profile(o, side)
		var part: Array = []
		var shift := 0.0
		if apart > 0.0:
			# Two paths. While they still overlap the textures are laid by how
			# far out from the middle of the fork (so they are not squeezed into
			# the sliver between the two); once apart, by how far from the middle
			# of each path, so its worn track follows it.
			var inner := maxf(apart - 3.75, 0.0)
			var parted := smoothstep(0.0, 3.0, inner)
			shift = apart * parted
			part.append([inner, 0.0, lerpf(path_code, lerpf(0.5, path_code, EDGE), parted), 1.0, inner - shift])
			part.append([apart, 0.0, path_code, 1.0, apart - shift])
			part.append([apart + 3.75, 0.0, lerpf(0.5, path_code, EDGE), 1.0, apart + 3.75 - shift])
			half = apart + 3.75
		else:
			part.append([half * 0.3, 0.0, path_code, 1.0, half * 0.3])
			part.append([half * 0.65, 0.0, path_code, 1.0, half * 0.65])
			part.append([half, 0.0, lerpf(0.5, path_code, EDGE), 1.0, half])
		# The textures are laid over the land by the way along its slope, not
		# by how far out it is, so they are not drawn out on a rock wall.
		var lateral := half - shift
		var before := Vector2.ZERO
		for k in D.size():
			var code: float = 0.5 - 0.5 * p[1][k]
			if p[3][k] > 0.0:
				code = lerpf(code, 1.0, p[3][k])
			lateral += before.distance_to(Vector2(D[k], p[4][k]))
			before = Vector2(D[k], p[4][k])
			part.append([half + D[k], p[0][k] + dipped * DIP, code, p[2][k], lateral])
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
			# The land between two paths grows in from the middle as they part.
			var mid_code := lerpf(path_code, 0.5, smoothstep(3.75, 7.0, apart))
			row.append([0.0, 0.0, mid_code, 1.0, 0.0])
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
		uv2s.append(surface(spec.s0 + o, c[4], change) if code > 0.5 else Vector2.ZERO)
		var tint := path_tint if code > 0.75 else (Color(0.5, 0.5, 0.5) if code < 0.25 else ground_tint)
		if code <= 0.75 and code >= 0.25:
			tint = tint * patch(spec.s0 + o, c[4], spec.seed)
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


## Dirt of the path lying over the ends of planks, where a deck or a plank
## walk meets the land (Chunk._plank_join): the ground's own surface in a
## thin sheet just over the boards, drawn only in ragged tongues and
## scattered stones (SHADER, spill), thickest round the board ends and
## thinning out onto the deck, so the ground seems to rise round the ends.
##
## `frame` and `lift` are the road's; `at` is the offset where the planks
## end and `way` the direction they lie in from there (1 on, -1 back).
## `bands`: [x from, x to, tail, open] across the road, `tail` how far loose
## boards reach from `at` onto the land, `open` the sides (-1, 1, 2 both,
## 0 neither) on which no other band follows: it thins out towards those.
## `reach`: metres onto the deck, at most.
## `s0`, `data`, `seed` as in Spec, of the land it belongs to.
static func spill(frame: Callable, lift: Callable, s0: float, data: Dictionary, seed: int, at: float, way: int,
		bands: Array, reach: float) -> MeshInstance3D:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var uv2s := PackedVector2Array()
	var colours := PackedColorArray()
	var indices := PackedInt32Array()
	var tint: Color = data.path_tint
	var along0 := fposmod(s0, 64.0)
	var key := roundi(s0 + at) * 2 + way
	var hard := Vector2(1.0 if HARD.has(data.path[1]) else 0.0, 1.0 if HARD.has(data.path[2]) else 0.0)
	for band: Array in bands:
		var x0: float = band[0]
		var x1: float = band[1]
		var tail: float = band[2]
		var open: int = band[3]
		var side := minf(1.1, (x1 - x0) * 0.4)
		var columns := maxi(2, roundi((x1 - x0) / 0.5)) + 1
		var rows := ceili((tail + 1.8 + reach) / 0.45) + 1
		var base := verts.size()
		for c in columns:
			var x := lerpf(x0, x1, float(c) / (columns - 1))
			# Each strip of it reaches its own way onto the deck.
			var far := reach * lerpf(0.3, 1.0, noise(key, roundi(x * 2.0) + 40))
			var peak := tail + 0.15 + 0.3 * noise(key, roundi(x * 2.0) + 90)
			for r in rows:
				# d: metres from the plank ends, onto the deck (under 0: onto the land).
				var d := lerpf(-tail - 1.8, reach, float(r) / (rows - 1))
				var o := at + way * d
				var cover := 1.0 - (d + peak) / (far + peak) if d > -peak else 1.0 - (-peak - d) / lerpf(0.6, 1.5, noise(key, roundi(x * 2.0) + 140))
				if open == -1 or open == 2:
					cover *= smoothstep(0.0, side, x - x0)
				if open == 1 or open == 2:
					cover *= smoothstep(0.0, side, x1 - x)
				var f: Transform3D = frame.call(o)
				var y: float = (lift.call(o) if lift.is_valid() else 0.0) + SPILL_LIFT
				verts.append(f * Vector3(x, y, 0.0))
				normals.append(f.basis.y)
				uvs.append(Vector2(x, along0 + o))
				# Flagstones do not lie loose on boards: the gravel under them does.
				var w := surface(s0 + o, x, surface_change(s0 + o, data, seed))
				uv2s.append(Vector2(0.0 if hard.x > 0.5 else w.x, 0.0 if hard.y > 0.5 else w.y))
				colours.append(Color(tint.r, tint.g, tint.b, clampf(cover, 0.0, 1.0)))
		for c in columns - 1:
			for r in rows - 1:
				var i := base + c * rows + r
				if way > 0:
					indices.append_array([i, i + 1, i + rows, i + 1, i + rows + 1, i + rows])
				else:
					indices.append_array([i, i + rows, i + 1, i + 1, i + rows, i + rows + 1])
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
	node.material_override = material_spill()
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var layers: Array = data.path
	node.set_instance_shader_parameter("path_layers",
			Vector3(Envs.layer(layers[0]), Envs.layer(layers[1]), Envs.layer(layers[2])))
	node.set_instance_shader_parameter("trail", data.get("trail", 0.0))
	node.set_instance_shader_parameter("verge_layer", Envs.layer(data.get("verge", data.base)))
	# Too small to see from afar; it goes pixel by pixel (TrackArt: fading).
	TrackArt.set_range(node, 0.0, SPILL_RANGE, 8.0)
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
		["rock", 2.6, 0.6, 5.0, 0.35, 1.25, 0.12], ["rock_b", 2.0, 0.7, 5.5, 0.4, 1.3, 0.1],
		["log", 1.0, 1.6, 6.0, 0.8, 1.2, 0.05],
		["cairn", 1.2, 0.7, 2.2, 0.8, 1.2, 0.05], ["bush", 1.0, 1.4, 8.0, 0.5, 1.0, 0.06],
		["bush_b", 0.8, 1.4, 8.0, 0.5, 1.0, 0.04],
		["fern", 8.0, 0.35, 6.5, 0.8, 1.5, 0.05],
		["stump", 0.5, 1.5, 6.0, 0.8, 1.2, 0.0]],
	"cliff": [
		["rock", 2.2, 0.7, 4.6, 0.4, 1.3, 0.12], ["rock_b", 1.6, 0.8, 4.6, 0.4, 1.2, 0.1],
		# Blocks fallen from the wall lie at its foot, half in the ground, so
		# the wall does not meet the grass in a line.
		["rock", 3.4, 4.6, 6.4, 1.4, 2.6, 0.3], ["rock_b", 2.4, 4.2, 6.2, 1.2, 2.2, 0.25],
		["bush", 1.7, 1.2, 5.0, 0.6, 1.2, 0.06], ["bush_b", 1.4, 1.1, 5.2, 0.6, 1.1, 0.04],
		["fern", 3.0, 0.5, 5.0, 0.8, 1.3, 0.05],
		["pine", 5.0, 12.5, 24.0, 0.8, 1.5, 0.3], ["pine_small", 1.2, 1.6, 4.6, 0.6, 1.1, 0.1],
		["big_pine", 1.0, 13.0, 22.0, 0.7, 1.0, 0.3], ["pine_far", 9.0, 17.0, 38.0, 1.2, 2.2, 0.5],
		["cairn", 0.4, 1.0, 2.6, 0.8, 1.2, 0.05], ["log", 0.35, 1.5, 4.0, 0.8, 1.1, 0.1],
		["brazier", 0.1, 1.0, 2.0, 1.0, 1.0, 0.0],
		["wheelbarrow", 0.14, 1.3, 2.6, 1.0, 1.0, 0.0], ["pots", 0.2, 1.0, 2.4, 0.9, 1.1, 0.0]],
	"water": [
		["rock", 2.4, 0.7, 6.5, 0.4, 1.4, 0.16], ["rock_b", 2.2, 0.8, 6.5, 0.4, 1.5, 0.14],
		["bush", 1.2, 1.0, 3.2, 0.6, 1.1, 0.06], ["bush_b", 1.0, 1.0, 3.4, 0.6, 1.1, 0.04],
		["log", 0.4, 1.5, 4.0, 0.8, 1.1, 0.1],
		["wheelbarrow", 0.12, 1.2, 2.2, 1.0, 1.0, 0.0], ["pots", 0.15, 1.0, 2.0, 0.9, 1.1, 0.0]],
}
## Small things are left out from further off than this.
## (They fade out one by one over the last metres: TrackArt, fading. Wood is
## drawn to TrackArt.SOLID_RANGE at least, so it never needs to fade close by.)
const NEAR_ONLY := {"grass": TUFT_RANGE, "fern": 75.0, "bush": 130.0, "bush_b": 110.0, "cairn": 130.0, "stump": 130.0,
	"log": 130.0, "rock": 170.0, "rock_b": 170.0, "pine_small": 150.0, "wheelbarrow": 130.0, "pots": 130.0}
## What takes the colour of the trees of the environment.
const TREES := ["pine", "pine_small", "pine_far", "big_pine"]
const PLANTS := ["fern"]
## What the GRAFIKK setting leaves some of out (Graphics.clutter).
const THINNED := ["fern", "bush", "bush_b", "rock", "rock_b", "cairn", "stump", "log"]

## ---- Tufts ---------------------------------------------------------------
##
## Grass along the path (docs/references/runner_shore_path.jpg): clumps of
## tall grass on the verge, single tufts between them, short ones creeping
## onto the edge of the path, more round the foot of rocks, logs and trunks,
## and stretches with next to none. All copies of one mesh (TrackArt, tufts),
## one draw call a chunk, placed by DressJob with the rest of the dressing;
## nothing is done per frame. Looks only.
##
## Nothing tall stands where the runner runs: on the path itself (to
## TUFT_ONTO metres in from its edge) a tuft is at most TUFT_LOW high, and
## it may grow taller only as it stands further out (DressJob._tuft).
##
## Per 40 m of one side: clumps (of 5-10 tufts), single tufts, short tufts on
## the edge of the path; `reach`: metres beyond the edge they grow to (the
## bare rock of a cliff or the shore begins there).
const TUFTS := {
	"cliff": {"clumps": 28.0, "lone": 38.0, "edge": 26.0, "reach": 5.2},
	"water": {"clumps": 26.0, "lone": 34.0, "edge": 26.0, "reach": 3.6},
	"forest": {"clumps": 9.0, "lone": 16.0, "edge": 16.0, "reach": 4.5},
}
const TUFT_RANGE := 70.0 ## drawn this far off (they fade out one by one)
const TUFT_RANGE_LOW := 45.0 ## on GRAFIKK Lav
const TUFT_ONTO := 0.5
const TUFT_LOW := 0.26
const TUFT_STRETCH := 8.0 ## metres of one side placed at a time
## Cells of the sheet (tools/make_env_textures.py, TUFTS).
const TUFT_SEEDS := 0
const TUFT_FAN := 1
const TUFT_DRY := 2
const TUFT_LUSH := 3
const TUFT_SHORT := 4
const TUFT_WISP := 5
const TUFT_WEED := 6
const TUFT_FERN := 7
const TUFT_TALL: Array[int] = [TUFT_SEEDS, TUFT_FAN, TUFT_LUSH, TUFT_LUSH, TUFT_FAN, TUFT_DRY]
const TUFT_SMALL: Array[int] = [TUFT_SHORT, TUFT_SHORT, TUFT_FAN, TUFT_WISP, TUFT_LUSH]
## Lush, olive, straw and deep green: a clump is of one, more or less.
const TUFT_TINTS: Array[Color] = [Color(0.62, 0.92, 0.55), Color(0.78, 0.92, 0.60), Color(0.98, 0.95, 0.72),
	Color(0.50, 0.72, 0.50)]
## Grass grows thicker round the foot of these: how far out their foot is.
const TUFT_ROUND := {"rock": 0.8, "rock_b": 0.8, "bush_b": 0.5, "cairn": 0.45, "log": 0.5, "stump": 0.45, "brazier": 0.35, "wheelbarrow": 0.7,
	"pots": 0.45, "pine_small": 0.25, "big_pine": 0.8, "bush": 0.55}


## How well grass grows at run distance s on one side, 0..1: lobes of some
## 9 m, so there are thick stretches and bare ones.
static func lush(s: float, seed: int) -> float:
	var k := s / 9.0
	var t := k - floorf(k)
	return lerpf(noise(floori(k), seed), noise(floori(k) + 1, seed), t * t * (3.0 - 2.0 * t))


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
	var _tasks: Array = [] # [side, from, to, item of DRESSING, or the kind of side: tufts there]
	var _next := 0
	var _batches := {}
	var _made := 0
	var _grass := RandomNumberGenerator.new()
	var _round: Array = [] # [offset, side, d, radius]: what grass grows round
	var _rows := {} # the land's height where the mesh has its rows (_land)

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
		# Then the grass, a stretch at a time, and last what grows round the
		# things placed before.
		_grass.seed = spec.seed * 613 + roundi(spec.s0) * 3 + 2
		for side: int in [-1, 1]:
			var index := 0 if side < 0 else 1
			var turn := spec.from + minf(16.0, span)
			var o := spec.from
			while o < spec.to - 0.5:
				var to := minf(o + GroundArt.TUFT_STRETCH, spec.to if o >= turn else turn)
				_tasks.append([side, o, to, spec.sides_from[index] if o < turn else spec.sides_to[index]])
				o = to
		_tasks.append([0, spec.from, spec.to, ""])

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
		if task[3] is String:
			if task[3] == "":
				_tufts_round()
			else:
				_tufts(task[0], task[1], task[2], GroundArt.TUFTS[task[3]])
			return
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
			if GroundArt.TUFT_ROUND.has(name):
				_round.append([o, side, d, GroundArt.TUFT_ROUND[name] * size])
			var colour := Color.WHITE.darkened(shade * 0.18)
			if GroundArt.TREES.has(name):
				colour = colour * tree_tint
			elif GroundArt.PLANTS.has(name):
				colour = colour * plant_tint
			_batch(name).add(Transform3D(Basis(Vector3.UP, turn) * Basis.from_scale(Vector3.ONE * size), at), colour)

	func _batch(name: String) -> TrackArt.Batch:
		if not _batches.has(name):
			_batches[name] = TrackArt.Batch.new(name)
			_batches[name].range_end = GroundArt.NEAR_ONLY.get(name, 0.0)
			if name == "grass" and Graphics.tufts < 1.0:
				_batches[name].range_end = GroundArt.TUFT_RANGE_LOW
		return _batches[name]

	## Height of the land at offset o, d metres beyond the edge of the path
	## (under 0: on the path), as the mesh has it: straight between its rows,
	## so what is small stands on it and not in or over it.
	func _land(o: float, side: int, d: float) -> float:
		var rows := maxi(2, roundi((_spec.to - _spec.from) / (GroundArt.ROW * _spec.coarse)))
		var step := (_spec.to - _spec.from) / rows
		var k := clampf((o - _spec.from) / step, 0.0, rows)
		var i := mini(int(k), rows - 1)
		return lerpf(_row_land(i, step, side, d), _row_land(i + 1, step, side, d), k - i) - GroundArt.SINK

	func _row_land(i: int, step: float, side: int, d: float) -> float:
		var key := i * 2 + (1 if side > 0 else 0)
		if not _rows.has(key):
			var o := _spec.from + i * step
			var dipped: float = _spec.dip.call(o) if _spec.dip.is_valid() else 0.0
			_rows[key] = [_spec.profile(o, side)[0], -dipped * GroundArt.DIP]
		var ys: PackedFloat32Array = _rows[key][0]
		if d <= GroundArt.D[0]:
			return lerpf(_rows[key][1], ys[0], clampf(d / GroundArt.D[0], 0.0, 1.0))
		for k in range(1, GroundArt.D.size()):
			if d <= GroundArt.D[k]:
				return lerpf(ys[k - 1], ys[k], inverse_lerp(GroundArt.D[k - 1], GroundArt.D[k], d))
		return ys[-1]

	## One tuft at offset o, d metres beyond the edge of the path (under 0: on
	## it), `tall` and `wide` metres, showing `cell` of the sheet. `pick` 0..1
	## is its lot on GRAFIKK Lav. Left out where nothing may stand; kept low
	## on and close to the path, where the runner and the obstacles are.
	func _tuft(o: float, side: int, d: float, tall: float, wide: float, cell: int, tint: Color, pick: float,
			reach: float) -> void:
		if pick >= Graphics.tufts or o < _spec.from or o > _spec.to or d < -GroundArt.TUFT_ONTO or d > reach:
			return
		if not _clear.call(o, side, maxf(d, 0.0)):
			return
		var edge := _spec.half_at(o, side) + _spec.apart_at(o)
		var most := GroundArt.TUFT_LOW + 0.8 * clampf(d, 0.0, 1.0)
		# Where the path is pinched to one lane, the lanes beside it count as path.
		if _spec.apart_at(o) == 0.0 and edge + d < 3.75:
			most = GroundArt.TUFT_LOW
		if tall > most:
			wide *= most / tall
			tall = most
		var f: Transform3D = _spec.frame.call(o)
		var at := f * Vector3(side * (edge + d), _land(o, side, d) - 0.035 * tall, 0.0)
		var basis := f.basis * Basis(Vector3.UP, pick * 40.0) * Basis.from_scale(Vector3(wide, tall, wide))
		# The tall ones sway most; a weed or a fern hardly.
		var sway := clampf(tall / 0.55, 0.35, 1.3) * (0.4 if cell >= GroundArt.TUFT_WEED else 1.0)
		var plant: Color = _spec.data.get("plant_tint", Color.WHITE)
		_batch("grass").add(Transform3D(basis, at), tint * plant, Vector2(cell % 4, cell / 4) * TrackArt.TUFT_CELL, sway)

	## The colour of a tuft: `dry` 0..1 from lush green over olive to straw,
	## now and then deep green; a little lighter or darker each.
	func _tuft_tint(dry: float, pick: float) -> Color:
		var tints := GroundArt.TUFT_TINTS
		var colour: Color = tints[0].lerp(tints[1], clampf(dry * 2.0, 0.0, 1.0)).lerp(tints[2], clampf(dry * 2.0 - 1.0, 0.0, 1.0))
		if pick < 0.14:
			colour = tints[3]
		return colour.darkened(fposmod(pick * 13.7, 1.0) * 0.2)

	## The grass of one stretch of one side (GroundArt.TUFTS).
	func _tufts(side: int, from: float, to: float, growth: Dictionary) -> void:
		var spec := _spec
		var rng := _grass
		var share := (to - from) / 40.0
		var reach: float = growth.reach
		var key := spec.seed * 3 + side + 500
		# Clumps: tall in the middle, lower round it; more of them near the path.
		for i in _count(growth.clumps * share):
			var o := rng.randf_range(from, to)
			var d := lerpf(0.45, reach, pow(rng.randf(), 2.2))
			var radius := rng.randf_range(0.3, 0.9)
			var big := rng.randf_range(0.55, 1.1)
			var grows := GroundArt.lush(spec.s0 + o, key)
			var kept := rng.randf() < smoothstep(0.22, 0.55, grows)
			var dry := clampf(1.15 - grows * 1.5 + rng.randf_range(-0.35, 0.35), 0.0, 1.0)
			for j in rng.randi_range(5, 10):
				var angle := rng.randf() * TAU
				var out := radius * sqrt(rng.randf())
				var tall := big * lerpf(1.0, 0.45, out / radius) * rng.randf_range(0.8, 1.15)
				var wide := tall * rng.randf_range(1.0, 1.6)
				var pick := rng.randf()
				var cells := GroundArt.TUFT_TALL if tall > 0.5 else GroundArt.TUFT_SMALL
				var cell := GroundArt.TUFT_DRY if dry > 0.75 and pick < 0.4 else cells[rng.randi() % cells.size()]
				if kept:
					_tuft(o + cos(angle) * out, side, d + sin(angle) * out, tall, wide, cell, _tuft_tint(dry, pick), pick, reach)
		# Single tufts between them, now and then a weed or a fern sprig.
		for i in _count(growth.lone * share):
			var o := rng.randf_range(from, to)
			var d := rng.randf_range(0.3, reach)
			var tall := rng.randf_range(0.2, 0.55)
			var wide := tall * rng.randf_range(1.0, 1.7)
			var pick := rng.randf()
			var kind := rng.randf()
			var grows := GroundArt.lush(spec.s0 + o, key)
			var cell: int = GroundArt.TUFT_SMALL[rng.randi() % GroundArt.TUFT_SMALL.size()]
			if kind < 0.07:
				cell = GroundArt.TUFT_WEED
				wide = tall
			elif kind < 0.14:
				cell = GroundArt.TUFT_FERN
				tall = rng.randf_range(0.5, 0.8)
				wide = tall
			if rng.randf() < 0.3 + 0.7 * smoothstep(0.2, 0.5, grows):
				_tuft(o, side, d, tall, wide, cell, _tuft_tint(1.0 - grows, pick), pick, reach)
		# Short tufts creeping onto the edge of the path, low and wide; more of
		# them, with weeds and fern sprigs, in the joints of laid stones.
		var change := GroundArt.surface_change(spec.s0 + (from + to) * 0.5, spec.data, spec.seed)
		var mix := GroundArt.surface(spec.s0 + (from + to) * 0.5, side * 3.4, change)
		var top := 1 if mix.x > 0.5 else (2 if mix.y > 0.5 else 0)
		var laid: bool = GroundArt.HARD.has(spec.data.path[top])
		for i in _count(growth.edge * share * (1.6 if laid else 1.0)):
			var o := rng.randf_range(from, to)
			var d := rng.randf_range(-GroundArt.TUFT_ONTO, 0.35)
			var tall := rng.randf_range(0.11, 0.24) + (0.08 if d > 0.1 else 0.0)
			var wide := tall * rng.randf_range(1.3, 2.3)
			var pick := rng.randf()
			var kind := rng.randf()
			var grows := GroundArt.lush(spec.s0 + o, key)
			var cell: int = GroundArt.TUFT_SMALL[rng.randi() % GroundArt.TUFT_SMALL.size()]
			if kind < (0.3 if laid else 0.08):
				cell = GroundArt.TUFT_WEED if kind < (0.12 if laid else 0.04) else GroundArt.TUFT_FERN
				tall = rng.randf_range(0.2, 0.26) * (1.0 if cell == GroundArt.TUFT_WEED else 1.5)
				wide = tall
			if rng.randf() < 0.3 + 0.7 * smoothstep(0.2, 0.5, grows):
				_tuft(o, side, d, tall, wide, cell, _tuft_tint(0.9 - grows, pick), pick, reach)

	## Grass round the foot of the rocks, logs and trunks placed before.
	func _tufts_round() -> void:
		var rng := _grass
		for thing: Array in _round:
			var side: int = thing[1]
			var kind: String = _spec.sides_to[0 if side < 0 else 1]
			var reach: float = GroundArt.TUFTS[kind].reach
			var dry := rng.randf() * 0.7
			for j in rng.randi_range(2, 5):
				var angle := rng.randf() * TAU
				var out: float = thing[3] + rng.randf_range(0.05, 0.4)
				var tall := rng.randf_range(0.3, 0.85)
				var wide := tall * rng.randf_range(0.9, 1.4)
				var pick := rng.randf()
				var cells := GroundArt.TUFT_TALL if tall > 0.5 else GroundArt.TUFT_SMALL
				_tuft(thing[0] + cos(angle) * out, side, thing[2] + sin(angle) * out, tall, wide,
						cells[rng.randi() % cells.size()], _tuft_tint(dry, pick), pick, reach)

	## `want` as a whole number: the part over is one more that often.
	func _count(want: float) -> int:
		return int(want) + (1 if _grass.randf() < want - int(want) else 0)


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
