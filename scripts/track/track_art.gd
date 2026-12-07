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
## Nearer than this a trestle is the whole tower, further off one plain frame.
const TRESTLE_LOD := 85.0
const FAR_DECK := Color(0.55, 0.46, 0.37)
## Wood drawn at least this far is drawn without the fading in a chunk close
## by (Chunk.NEAR_AT plus the longest chunk and the camera's distance).
const SOLID_RANGE := 130.0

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
uniform sampler2DArray layers : source_color, filter_linear_mipmap, repeat_enable;
uniform float grass_layer = 3.0;
uniform float rock_layer = 5.0;
//FADE_UNIFORMS
// Deck planks only (the copy's custom w is 1): where on the plank, and its
// half size, in metres. Zero for everything else.
varying vec4 plank;
// Fire and embers (UV.y under 0.02 in the models): they light up by
// themselves, and UV.x says how much the flame flickers sideways there.
varying float fire;
varying float roof_y; // height in the piece itself (house turf)
void vertex() {
	//FADE_VERTEX
	roof_y = VERTEX.y;
	fire = step(UV.y, 0.02);
	if (fire > 0.5) {
		float t = TIME * 9.0 + MODEL_MATRIX[3].x * 3.0 + MODEL_MATRIX[3].z * 2.0;
		VERTEX.x += (sin(t + VERTEX.y * 7.0) + 0.5 * sin(t * 1.7)) * 0.07 * UV.x;
		VERTEX.z += cos(t * 1.3 + VERTEX.y * 5.0) * 0.06 * UV.x;
		VERTEX.y += sin(t * 2.1) * 0.06 * UV.x;
		fire *= 0.85 + 0.15 * sin(t * 1.9);
	}
	UV += INSTANCE_CUSTOM.xy;
	vec2 size = vec2(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[2].xyz)) * INSTANCE_CUSTOM.w;
	plank = vec4(VERTEX.xz * size, vec2(1.2, 0.33) * size);
}
void fragment() {
	//FADE_FRAGMENT
	if (UV.y > 1.5 && UV.y < 2.5) {
		// The stone footing of a house (TrackArt._mark_turf): dark weathered
		// stone, mossy, the grass of the ground growing up round its foot so
		// the house stands in the land rather than on it.
		vec2 q = vec2(UV.x, roof_y * 0.5);
		vec4 k = texture(layers, vec3(q * 0.9, rock_layer));
		vec3 tint = pow(COLOR.rgb, vec3(2.2));
		vec3 stone = k.rgb * tint * 1.25;
		vec4 g = texture(layers, vec3(vec2(UV.x * 0.5, roof_y * 0.35), grass_layer));
		float moss = smoothstep(0.42, 0.62, k.a * 0.5 + (0.45 - roof_y) * 0.9);
		stone = mix(stone, vec3(0.09, 0.12, 0.05) * (0.7 + k.a), moss * 0.6);
		float grass = smoothstep(0.22, -0.05, roof_y + (g.a - 0.5) * 0.35 + (k.a - 0.5) * 0.2);
		ALBEDO = mix(stone, g.rgb * 0.85, grass);
		ROUGHNESS = 1.0;
	} else if (UV.y > 2.5) {
		// The turf of a roof (TrackArt._mark_turf): the grass of the ground,
		// lumpy and tufted, darker and damper down at the eaves, the light
		// catching it towards the ridge, in patches sun-dried or lush.
		vec2 q = UV - vec2(0.0, 3.0);
		vec4 g = texture(layers, vec3(q, grass_layer));
		vec4 h = texture(layers, vec3(q * 0.37 + vec2(0.31, 0.17), grass_layer));
		vec3 tint = pow(COLOR.rgb, vec3(2.2));
		vec3 t = g.rgb * (0.42 + 3.0 * tint);
		float lump = g.a * 0.6 + h.a * 0.4;
		t *= 0.72 + 0.5 * lump;
		t = mix(t, t * vec3(1.25, 1.12, 0.7), smoothstep(0.55, 0.8, h.g) * 0.5);
		t *= mix(0.55, 1.12, smoothstep(2.1, 4.6, roof_y));
		ALBEDO = t;
		ROUGHNESS = 1.0;
	} else {
	// Colours are stored as sRGB numbers.
	vec3 c = texture(wood, UV).rgb * pow(COLOR.rgb, vec3(2.2));
	// Weathered: a little of the colour gone, as in the reference pictures.
	c = mix(c, vec3(dot(c, vec3(0.3, 0.55, 0.15))) * vec3(1.02, 1.0, 0.98), 0.22);
	// Two nail heads at each end of a plank.
	vec2 q = plank.zw - abs(plank.xy);
	float nail = 1.0 - smoothstep(0.017, 0.027, length(q - vec2(0.14, min(0.12, plank.w * 0.5))));
	ALBEDO = mix(c, vec3(0.012, 0.01, 0.012), nail * 0.9);
	ROUGHNESS = 1.0;
	EMISSION = c * fire * 1.3;
	}
}
"

## Trees and plants: cut-out paintings on cards (textures/env/
## foliage_atlas.png, tools/make_env_textures.py). The light is painted in
## the pictures, so the cards take the colour of the light and the shadows
## but not its direction; the outer parts sway a little in the wind.
const FOLIAGE_SHADER := "
shader_type spatial;
render_mode cull_disabled, specular_disabled;
uniform sampler2D atlas : source_color, filter_linear_mipmap, repeat_disable;
//FADE_UNIFORMS
void vertex() {
	//FADE_VERTEX
	float r = length(VERTEX.xz);
	vec3 w = MODEL_MATRIX[3].xyz;
	VERTEX.y += sin(TIME * 1.1 + w.x * 0.31 + w.z * 0.27 + r * 0.8) * 0.03 * clamp(r - 0.7, 0.0, 4.0);
}
void fragment() {
	//FADE_FRAGMENT
	vec4 t = texture(atlas, UV);
	ALBEDO = t.rgb * pow(COLOR.rgb, vec3(2.2));
	ALPHA = t.a;
	ALPHA_SCISSOR_THRESHOLD = 0.4;
	ROUGHNESS = 1.0;
}
void light() {
	DIFFUSE_LIGHT += ATTENUATION * LIGHT_COLOR * 0.5 / PI;
}
"
## The pieces drawn with the foliage material.
const FOLIAGE := ["pine", "pine_small", "pine_far", "big_pine", "fern", "tuft", "bush", "bush_b"]

## Boulders, cairns and crags (docs/references/runner_shore_path.jpg): the
## painted rock of the cliffs beside the path (GroundArt's texture array, so
## no texture of their own), laid on from the side each face looks to, in
## metres whatever the size of the copy, times the vertex colour, which says
## where the light falls and where the stone is damp (tools/blender/
## make_env.py, boulder). Moss grows on what faces up, more on some stones
## than on others, in ragged patches (by the height painted in the rock).
## Lit in two soft tones (light()).
## Faces whose UV.x is under 0.25 are turf, not rock (the top of a crag):
## the grass of the path's verge, in the vertex colour.
const STONE_SHADER := "
shader_type spatial;
render_mode specular_disabled;
uniform sampler2DArray layers : source_color, filter_linear_mipmap, repeat_enable;
uniform float rock_layer = 5.0;
uniform float grass_layer = 3.0;
//FADE_UNIFORMS
varying vec3 place;
varying vec3 facing;
varying float mossy;
void vertex() {
	//FADE_VERTEX
	place = mat3(MODEL_MATRIX) * VERTEX;
	facing = normalize(mat3(MODEL_MATRIX) * NORMAL);
	mossy = fract(float(INSTANCE_ID) * 0.618 + 0.2);
}
void fragment() {
	//FADE_FRAGMENT
	vec3 n = abs(facing);
	vec2 uv = n.y > max(n.x, n.z) ? place.xz : (n.x > n.z ? place.zy : place.xy);
	vec3 tint = pow(COLOR.rgb, vec3(2.2));
	if (UV.x < 0.25) {
		vec4 t = texture(layers, vec3(place.xz * 0.25, grass_layer));
		ALBEDO = t.rgb * (0.45 + 3.2 * tint);
	} else {
		vec4 t = texture(layers, vec3(uv * 0.3, rock_layer));
		vec3 c = t.rgb * tint * 1.9;
		float moss = smoothstep(0.42, 0.6, facing.y * 0.75 + (t.a - 0.5) * 0.55 + mossy * 0.34 - 0.36);
		vec3 green = mix(vec3(0.09, 0.13, 0.045), vec3(0.2, 0.25, 0.08), t.a) * (0.5 + tint.g);
		ALBEDO = mix(c, green, moss * 0.9);
	}
	ROUGHNESS = 1.0;
}
void light() {
	// Painted light: two tones with a soft step between, and the faces
	// turned from the sun still take a share of it (the runner mostly sees
	// those), so a stone is never a black lump.
	float lit = smoothstep(-0.2, 0.3, dot(NORMAL, LIGHT));
	DIFFUSE_LIGHT += ATTENUATION * LIGHT_COLOR * (0.34 + 0.66 * lit) / PI;
}
"
## The pieces drawn with the stone material.
const STONE := ["rock", "rock_b", "cairn", "cliff"]

## Small plants along the path (GroundArt, tufts): grass tufts tall and
## short, a weed, a fern sprig, all in one sheet of equal cells in the
## foliage atlas (tools/make_env_textures.py, TUFTS) and all one mesh, so a
## chunk's worth is one draw call. Each copy picks its cell (custom x, y: how
## far its picture lies from the first cell's). Cut out pixel by pixel, not
## blended, like the rest of the foliage. They sway in the wind: the tops
## lean over, the roots stay put (custom z: how much); it costs a few sines
## per vertex and nothing on the CPU.
const TUFT_SHEET := Rect2(0.5, 0.5, 0.5, 0.25) ## of the atlas (0..1)
const TUFT_CELL := 0.125 ## one cell of it, both ways
const TUFT_SHADER := "
shader_type spatial;
render_mode cull_disabled, specular_disabled;
uniform sampler2D atlas : source_color, filter_linear_mipmap, repeat_disable;
//FADE_UNIFORMS
void vertex() {
	UV += INSTANCE_CUSTOM.xy;
	vec3 w = MODEL_MATRIX[3].xyz;
	// Gusts roll over the land; every tuft also trembles by itself.
	float gust = sin(TIME * 0.9 + w.x * 0.11 + w.z * 0.07);
	float push = 0.55 + 0.45 * gust + 0.5 * sin(TIME * 2.3 + w.x * 0.9 + w.z * 0.7)
			+ 0.22 * sin(TIME * 4.1 + w.x * 2.3 - w.z * 1.7);
	// The wind's way in the tuft's own space, in metres whatever its size.
	vec3 way = vec3(0.8, 0.0, 0.6) * mat3(MODEL_MATRIX) / dot(MODEL_MATRIX[0].xyz, MODEL_MATRIX[0].xyz);
	VERTEX += way * push * 0.07 * length(MODEL_MATRIX[1].xyz) * VERTEX.y * VERTEX.y * INSTANCE_CUSTOM.z;
	//FADE_VERTEX
}
void fragment() {
	//FADE_FRAGMENT
	vec4 t = texture(atlas, UV);
	ALBEDO = t.rgb * pow(COLOR.rgb, vec3(2.2));
	ALPHA = t.a;
	ALPHA_SCISSOR_THRESHOLD = 0.35;
	ROUGHNESS = 1.0;
}
void light() {
	DIFFUSE_LIGHT += ATTENUATION * LIGHT_COLOR * 0.5 / PI;
}
"

## The horizon: beyond the fog, so it is lit softly here and paled towards
## the colour of the air by how far off it is (the copy's custom z).
const FAR_SHADER := "
shader_type spatial;
render_mode unshaded, fog_disabled;
uniform vec3 sun_from;
uniform vec3 air : source_color;
global uniform float world_gone;
varying float haze;
void vertex() {
	haze = INSTANCE_CUSTOM.z;
}
void fragment() {
	if (world_gone > 0.001) {
		float gone_n = fract(52.9829189 * fract(dot(floor(FRAGCOORD.xy), vec2(0.06711056, 0.00583715))));
		if (gone_n >= 1.0 - world_gone) {
			discard;
		}
	}
	vec3 n = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float lit = smoothstep(-0.15, 0.5, dot(n, sun_from));
	vec3 shade = mix(vec3(0.60, 0.66, 0.86), vec3(1.12, 1.02, 0.9), lit);
	ALBEDO = mix(pow(COLOR.rgb, vec3(2.2)) * shade, air, haze);
}
"
const AIR := Color(0.84, 0.80, 0.82)
const SUN_FROM := Vector3(0.44, 0.47, -0.76) ## towards the sun (see main.gd)

## ---- Fading in and out ---------------------------------------------------
##
## Nothing may pop into the picture: a chunk built at the far end, the track
## past a fork once a branch is taken, and whatever is only drawn up to some
## distance. So every shader of the track can dissolve what it draws through
## a fixed pattern of pixels (no blending, so it costs next to nothing and
## sorts like solid things):
##  - over FADE_TIME from the moment a node is shown (or is to go), by the
##    clock below, which the track moves on every tick (Track._physics_process);
##  - over the last FADE_BAND metres before the distance a node is drawn to,
##    measured for each vertex, so single trees and planks come and go and not
##    a chunk's worth at once. Two versions of one thing (planks and the plain
##    far deck) use opposite pixels, so one turns into the other.
## The node carries it all in one shader value, `fade_set` (see set_fade and
## set_range). Shaders take the code below in place of their //FADE_ lines
## (with_fade); for wood and ground there is also a version without it, for
## chunks close by, where the picture is filled (Chunk.set_near).
const FADE_TIME := 0.45
const FADE_BAND := 14.0
const NEVER := -100.0 ## a start long ago: fully there
const FADE_UNIFORMS := "
global uniform float fade_clock;
// How far the whole runner world has dissolved, 0 to 1, as it turns into a
// 2D section and back (main.gd).
global uniform float world_gone;
// x: fade_clock when it began to appear (y = 0) or to go (y = 1);
// z, w: drawn from and to these distances from the camera (0: no limit).
instance uniform vec4 fade_set : instance_index(0) = vec4(-100.0, 0.0, 0.0, 0.0);
varying vec2 fade;
"
const FADE_VERTEX := "{
		float fade_t = clamp((fade_clock - fade_set.x) / 0.45, 0.0, 1.0);
		float fade_v = fade_set.y > 0.5 ? 1.0 - fade_t : fade_t;
		float fade_d = distance((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz, CAMERA_POSITION_WORLD);
		if (fade_set.w > 0.0) {
			fade_v *= 1.0 - smoothstep(fade_set.w - 14.0, fade_set.w, fade_d);
		}
		if (fade_set.z > 0.0) {
			fade_v *= smoothstep(fade_set.z - 14.0, fade_set.z, fade_d);
		}
		fade_v *= 1.0 - world_gone;
		// Going, or the far version of something: the other half of the pixels.
		fade = vec2(fade_v, (fade_set.y > 0.5) != (fade_set.z > 0.0) ? 1.0 : 0.0);
	}"
const FADE_FRAGMENT := "if (fade.x < 0.999) {
		float fade_n = fract(52.9829189 * fract(dot(floor(FRAGCOORD.xy), vec2(0.06711056, 0.00583715))));
		if ((fade.y > 0.5 ? 1.0 - fade_n : fade_n) >= fade.x) {
			discard;
		}
	}"

## Seconds, moved on by the track every tick: the shaders' `fade_clock`
## (a global shader value, declared in project.godot under [shader_globals]).
static var clock := 0.0


## Shader code with the fading put in (or left out: `on` false).
static func with_fade(code: String, on := true) -> String:
	return code.replace("//FADE_UNIFORMS", FADE_UNIFORMS if on else "") \
			.replace("//FADE_VERTEX", FADE_VERTEX if on else "").replace("//FADE_FRAGMENT", FADE_FRAGMENT if on else "")


static func tick_clock(delta: float) -> void:
	clock += delta
	RenderingServer.global_shader_parameter_set(&"fade_clock", clock)


## `node` appears from `started` on (by the clock), or goes.
static func set_fade(node: GeometryInstance3D, started: float, going := false) -> void:
	var now: Variant = node.get_instance_shader_parameter(&"fade_set")
	var v: Vector4 = now if now != null else Vector4(NEVER, 0.0, 0.0, 0.0)
	node.set_instance_shader_parameter(&"fade_set", Vector4(started, 1.0 if going else 0.0, v.z, v.w))


## The same for everything drawn under `root`.
static func fade_tree(root: Node, started: float, going := false) -> void:
	if root is GeometryInstance3D:
		set_fade(root, started, going)
	for child in root.get_children():
		fade_tree(child, started, going)


## `node` is drawn between these distances (0: no limit): its pieces fade
## out one by one towards them. The node itself is drawn `reach` further
## (its own size, since the engine measures to its middle).
static func set_range(node: GeometryInstance3D, begin: float, end: float, reach := 60.0) -> void:
	var now: Variant = node.get_instance_shader_parameter(&"fade_set")
	var v: Vector4 = now if now != null else Vector4(NEVER, 0.0, 0.0, 0.0)
	node.set_instance_shader_parameter(&"fade_set", Vector4(v.x, v.y, begin, end))
	node.visibility_range_begin = maxf(begin - FADE_BAND - reach, 0.0)
	node.visibility_range_end = end + reach if end > 0.0 else 0.0


## Marks a node as one that is drawn without the fading while its chunk is
## close by: `near` is its material then, `far` otherwise (null: its mesh's).
static func set_solid(node: GeometryInstance3D, near: Material, far: Material = null) -> void:
	node.set_meta(&"solid", [far, near])


## One of everything the track is drawn with, for the game to show for a
## moment at the start (main.gd, _warm_up_shaders): wood as many copies and
## as one mesh, fading and solid, foliage, tufts, the land in both versions and the
## dirt over plank ends, the shafts of light and the animals.
static func warm_up() -> Node3D:
	var root := Node3D.new()
	for name: String in ["plank", "pine", "rail_post", "grass", "rock"]:
		var batch := Batch.new(name)
		batch.add(Transform3D.IDENTITY)
		var node := batch.node()
		root.add_child(node)
		if name == "plank" or name == "rock":
			var solid := batch.node()
			solid.material_override = material(false, true) if name == "plank" else stone_material(true)
			root.add_child(solid)
	root.add_child(far_deck(far_begin()))
	var spec := GroundArt.Spec.new()
	spec.frame = func(o: float) -> Transform3D: return Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, -o))
	spec.to = 5.0
	spec.data = Envs.DATA.forest
	var land := GroundArt.terrain(spec)
	root.add_child(land)
	var solid_land: MeshInstance3D = land.duplicate()
	solid_land.material_override = GroundArt.material(true)
	root.add_child(solid_land)
	root.add_child(GroundArt.shafts(spec, Color.WHITE))
	root.add_child(GroundArt.spill(spec.frame, Callable(), 0.0, spec.data, 0, 2.0, 1, [[-1.0, 1.0, 0.5, 2]], 2.0))
	return root


static var _meshes := {}
static var _materials := {}
static var _foliage: ShaderMaterial
static var _stone: ShaderMaterial
static var _stone_solid: ShaderMaterial


## The mesh all tufts are drawn with: two crossed cards a metre wide and
## tall, standing on the origin, showing the first cell of the sheet; darker
## towards the ground they stand in. A row of vertices half way up, so they
## bend in the wind.
static func tuft_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	var inset := 1.0 / 2048.0
	for k in 2:
		var side := Vector3(cos(0.4 + k * PI * 0.5), 0.0, sin(0.4 + k * PI * 0.5)) * 0.5
		for row in 2:
			var corners: Array = [] # [place, uv, shade]
			for v: float in [row * 0.5, row * 0.5 + 0.5]:
				for u: float in [0.0, 1.0]:
					corners.append([side * (u * 2.0 - 1.0) + Vector3(0.0, v, 0.0),
						Vector2(TUFT_SHEET.position.x + lerpf(inset, TUFT_CELL - inset, u),
								TUFT_SHEET.position.y + lerpf(TUFT_CELL - inset, inset, v)),
						lerpf(0.7, 1.0, smoothstep(0.0, 0.7, v))])
			for i: int in [0, 1, 3, 0, 3, 2]:
				var shade: float = corners[i][2]
				st.set_color(Color(shade, shade, shade))
				st.set_uv(corners[i][1])
				st.add_vertex(corners[i][0])
	var result := st.commit()
	var shader := Shader.new()
	shader.code = with_fade(TUFT_SHADER)
	var m := ShaderMaterial.new()
	m.shader = shader
	m.set_shader_parameter("atlas", load("res://textures/env/foliage_atlas.png"))
	result.surface_set_material(0, m)
	return result


static func foliage_material() -> ShaderMaterial:
	if _foliage == null:
		var shader := Shader.new()
		shader.code = with_fade(FOLIAGE_SHADER)
		_foliage = ShaderMaterial.new()
		_foliage.shader = shader
		_foliage.set_shader_parameter("atlas", load("res://textures/env/foliage_atlas.png"))
	return _foliage


## The material of boulders and crags (STONE_SHADER); `solid`: the version
## that cannot fade (see set_solid).
static func stone_material(solid := false) -> ShaderMaterial:
	if _stone == null:
		for fading: bool in [true, false]:
			var shader := Shader.new()
			shader.code = with_fade(STONE_SHADER, fading)
			var m := ShaderMaterial.new()
			m.shader = shader
			m.set_shader_parameter("layers", load("res://textures/env/ground_layers.png"))
			m.set_shader_parameter("rock_layer", Envs.layer("rock"))
			m.set_shader_parameter("grass_layer", Envs.layer("grass"))
			if fading:
				_stone = m
			else:
				_stone_solid = m
	return _stone_solid if solid else _stone


## The shared material; `far` pieces (the horizon) are not touched by fog.
## `solid`: the version that cannot fade (see set_solid).
static func material(far := false, solid := false) -> ShaderMaterial:
	if solid:
		if not _materials.has("solid"):
			var m: ShaderMaterial = material().duplicate()
			m.shader = Shader.new()
			m.shader.code = with_fade(SHADER, false)
			_materials["solid"] = m
		return _materials["solid"]
	if not _materials.has(far):
		var shader := Shader.new()
		shader.code = FAR_SHADER if far else with_fade(SHADER)
		var m := ShaderMaterial.new()
		m.shader = shader
		if far:
			m.set_shader_parameter("sun_from", SUN_FROM)
			m.set_shader_parameter("air", AIR)
		else:
			m.set_shader_parameter("wood", load("res://textures/track_wood.png"))
			m.set_shader_parameter("layers", load("res://textures/env/ground_layers.png"))
			m.set_shader_parameter("grass_layer", Envs.layer("grass"))
			m.set_shader_parameter("rock_layer", Envs.layer("rock"))
		_materials[far] = m
	return _materials[far]


## The mesh of models/track/<name>.glb, with the shared material.
static func mesh(name: String, far := false) -> Mesh:
	var key := name + ("|far" if far else "")
	if not _meshes.has(key) and name == "grass":
		_meshes[key] = tuft_mesh()
	if not _meshes.has(key):
		var scene: Node = (load("res://models/track/%s.glb" % name) as PackedScene).instantiate()
		var found: MeshInstance3D = scene.find_children("*", "MeshInstance3D", true, false)[0]
		var source := found.mesh
		var copy := ArrayMesh.new()
		var arrays := source.surface_get_arrays(0)
		if name == "house":
			_mark_turf(arrays)
		copy.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		if FOLIAGE.has(name):
			copy.surface_set_material(0, foliage_material())
		elif STONE.has(name) and not far:
			copy.surface_set_material(0, stone_material())
		else:
			copy.surface_set_material(0, material(far))
		scene.free()
		_meshes[key] = copy
	return _meshes[key]


## The turf of a house's roof (green in the vertex colour, up on the roof)
## gets UVs of its own, over TURF_V, in metres along and across the roof:
## SHADER paints it with the grass of the ground, not flat.
const TURF_V := 3.0 ## UV.y of roof turf starts here (wood stays under 1)
const FOOT_V := 2.0 ## UV.y of a house's stone footing
static func _mark_turf(arrays: Array) -> void:
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var colours: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	if colours.is_empty() or uvs.is_empty():
		return
	for i in verts.size():
		var c := colours[i]
		var v := verts[i]
		var grey := maxf(c.r, maxf(c.g, c.b)) - minf(c.r, minf(c.g, c.b)) < 0.125 and c.r > 0.3
		if v.y < 0.6 and grey:
			# The stone footing: reaches well down into the ground (the land
			# is not flat under a house), and is painted as mossy stone that
			# the grass grows up round (FOOT_V).
			if v.y < -0.1:
				v.y = -0.9
				verts[i] = v
			uvs[i] = Vector2((v.x + v.z) * 0.5, FOOT_V)
		elif v.y > 1.9 and c.g >= c.r * 0.92 and c.g > c.b * 1.3:
			# Across the roof: the way up the slope, measured on the slope.
			var up := absf(v.z) * 1.25
			uvs[i] = Vector2(v.x * 0.42, TURF_V + up * 0.42)
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_VERTEX] = verts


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
	var range_begin := 0.0 ## nor from nearer than this
	var _data := PackedFloat32Array()
	var count := 0
	var _low := Vector3.INF
	var _high := -Vector3.INF

	func _init(piece_name: String, is_far := false) -> void:
		name = piece_name
		far = is_far

	func add(t: Transform3D, colour := Color.WHITE, uv := Vector2.ZERO, haze := 0.0, flag := 0.0) -> void:
		var b := t.basis
		var o := t.origin
		_data.append_array([b.x.x, b.y.x, b.z.x, o.x, b.x.y, b.y.y, b.z.y, o.y, b.x.z, b.y.z, b.z.z, o.z,
			colour.r, colour.g, colour.b, 1.0, uv.x, uv.y, haze, flag])
		count += 1
		_low = _low.min(o)
		_high = _high.max(o)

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
		if range_end > 0.0 or range_begin > 0.0:
			TrackArt.set_range(result, range_begin, range_end, (_high - _low).length() * 0.5 + 6.0)
		# Wood that is always there, or goes only far off, need not fade close by.
		if not far and not TrackArt.FOLIAGE.has(name) and name != "grass" and range_begin == 0.0 \
				and (range_end == 0.0 or range_end >= TrackArt.SOLID_RANGE):
			TrackArt.set_solid(result, TrackArt.stone_material(true) if TrackArt.STONE.has(name)
					else TrackArt.material(false, true))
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
	# It takes over from the planks pixel by pixel (see the fading above).
	set_range(node, LOD_AT, 0.0, node.mesh.get_aabb().size.length() * 0.5)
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
##
## Laid by hand from what timber there was: every board has its own width,
## length, colour and lie, so no two strips share their joints. Some are old
## and dark, some new and pale, a few lie askew or are pieced from two short
## boards. The tops stay within 2 cm of the surface the game walks on.
## `long`: the band is several lanes wide and laid as a carpenter would, with
## long boards right across, their joints staggered from row to row (none
## lines up with the lanes), not one short board per lane with a seam between.
static func planks(batch: Batch, rng: RandomNumberGenerator, frame: Callable, x: Callable, width: Callable,
		lift: Callable, from: float, to: float, ragged := 0, long := false) -> void:
	var span := to - from
	var rows := maxi(1, roundi(span / PLANK_PITCH))
	var shares := PackedFloat32Array()
	var total := 0.0
	for i in rows:
		var pick := rng.randf()
		var share := rng.randf_range(0.72, 1.28)
		if pick < 0.09:
			share = rng.randf_range(1.35, 1.6)
		elif pick < 0.24:
			share = rng.randf_range(0.45, 0.64)
		shares.append(share)
		total += share
	var o := from
	for i in rows:
		var pitch := span * shares[i] / total
		var mid := o + pitch * 0.5
		o += pitch
		var w: float = width.call(mid)
		if w < 0.3:
			continue
		var left := -w * 0.5 + SEAM * 0.5
		var right := w * 0.5 - SEAM * 0.5
		# Outer ends stick out raggedly; ends at a seam stop a little short
		# of it or reach right up to it.
		if ragged == -1 or ragged == 2:
			left -= rng.randf() * rng.randf() * 0.5
		else:
			left += rng.randf_range(-0.035, 0.045)
		if ragged == 1 or ragged == 2:
			right += rng.randf() * rng.randf() * 0.5
		else:
			right -= rng.randf_range(-0.035, 0.045)
		var at := surface(frame, x, lift, mid)
		var gap := rng.randf_range(0.015, 0.075)
		var deep := (pitch - gap) / PLANK_WIDTH
		if long:
			_long_row(batch, rng, at, left, right, deep)
		# Now and then two short boards instead of one long one.
		elif w > 1.6 and rng.randf() < 0.08:
			var cut := lerpf(left, right, rng.randf_range(0.3, 0.7))
			var open := rng.randf_range(0.01, 0.03)
			_plank(batch, rng, at, left, cut - open, deep)
			_plank(batch, rng, at, cut + open, right, deep * rng.randf_range(0.9, 1.0))
		else:
			_plank(batch, rng, at, left, right, deep)


const PLANK_WIDTH := 0.66 ## the plank mesh, along the road
const LONG_BOARD := Vector2(1.9, 3.7) ## m: how long the boards of a wide deck are

## One row of a wide deck: boards between LONG_BOARD long, butted end to end
## at joints that fall anywhere, a short one where the row runs out.
static func _long_row(batch: Batch, rng: RandomNumberGenerator, at: Transform3D, left: float, right: float,
		deep: float) -> void:
	var a := left
	while right - a > LONG_BOARD.y:
		var cut := a + rng.randf_range(LONG_BOARD.x, LONG_BOARD.y)
		# Never leave a stub at the end of the row.
		if right - cut < 1.2:
			cut = right - rng.randf_range(1.2, 1.8)
		var open := rng.randf_range(0.008, 0.03)
		_plank(batch, rng, at, a, cut - open * 0.5, deep * rng.randf_range(0.93, 1.0))
		a = cut + open * 0.5
	_plank(batch, rng, at, a, right, deep * rng.randf_range(0.93, 1.0))


static func _plank(batch: Batch, rng: RandomNumberGenerator, at: Transform3D, left: float, right: float,
		deep: float) -> void:
	var length := right - left
	var yaw := rng.randf_range(-0.02, 0.02)
	var drop := -rng.randf() * 0.012
	if rng.randf() < 0.1:
		# Askew, lying a little proud of its neighbours.
		yaw = rng.randf_range(-0.045, 0.045)
		drop = rng.randf_range(0.002, 0.008)
	var roll := rng.randf_range(-1.0, 1.0) * 0.016 / maxf(length, 0.6)
	var turn := Basis(Vector3.UP, yaw + (PI if rng.randf() < 0.5 else 0.0)) * Basis(Vector3.BACK, roll)
	var local := Transform3D(turn * Basis.from_scale(Vector3(length / PLANK_LENGTH, 1.0, deep)),
			Vector3((left + right) * 0.5, drop, 0.0))
	var tint: Color = PLANK_TINTS[rng.randi() % PLANK_TINTS.size()]
	var kind := rng.randf()
	if kind < 0.08:
		tint = Color(0.52, 0.45, 0.43) # old and dark
	elif kind < 0.14:
		tint = Color(1.0, 0.95, 0.83) # newly laid
	elif kind < 0.22:
		tint = Color(0.72, 0.74, 0.77) # weathered grey
	elif kind < 0.29:
		tint = Color(0.96, 0.78, 0.62) # warm
	batch.add(at * local, tint.darkened(rng.randf() * 0.16), Vector2(rng.randf(), rng.randf() * 0.48), 0.0, 1.0)


## A board left lying where a deck ends on the land (Chunk._plank_join):
## old and dirty, askew by `yaw`, its far edge tipped `tip` (radians) down
## into the dirt, its top `drop` under the surface at the middle.
static func loose_plank(batch: Batch, rng: RandomNumberGenerator, at: Transform3D, left: float, right: float,
		deep: float, yaw: float, tip: float, drop: float) -> void:
	var turn := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, tip)
	var local := Transform3D(turn * Basis.from_scale(Vector3((right - left) / PLANK_LENGTH, 1.0, deep)),
			Vector3((left + right) * 0.5, -drop, 0.0))
	var tint: Color = PLANK_TINTS[rng.randi() % PLANK_TINTS.size()] * Color(0.8, 0.74, 0.7)
	batch.add(at * local, tint.darkened(rng.randf() * 0.2), Vector2(rng.randf(), rng.randf() * 0.48), 0.0, 1.0)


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
