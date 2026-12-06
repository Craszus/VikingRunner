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


## The same looks as material(), glow() and a dark outline, for what stands on
## the track and is built of plain shapes (the way into a 2D section, signs):
## they dissolve with the track (TrackArt: fading), which the engine's own
## materials cannot.
const FADING_SHADER := "
shader_type spatial;
render_mode MODES;
uniform vec4 colour : source_color = vec4(1.0);
//FADE_UNIFORMS
void vertex() {
	//FADE_VERTEX
}
void fragment() {
	PAINT
}
"
static var _fading := {}


## `kind`: "lit" (as material()), "glow" (as glow(): the colour's alpha
## below 1 makes it see-through) or "outline" (drawn inside out, unshaded).
static func fading(color: Color, kind := "lit") -> ShaderMaterial:
	var key := [color, kind]
	if not _fading.has(key):
		var see_through := kind == "glow" and color.a < 1.0
		var shader_key := "see_through" if see_through else kind
		if not _fading.has(shader_key):
			var modes := "diffuse_toon, specular_disabled"
			var paint := "//FADE_FRAGMENT
	ALBEDO = colour.rgb;
	ROUGHNESS = 1.0;
	RIM = 0.35;
	RIM_TINT = 0.6;"
			if see_through:
				modes = "unshaded, cull_disabled"
				paint = "ALBEDO = colour.rgb;
	ALPHA = colour.a * fade.x;"
			elif kind != "lit":
				modes = "unshaded, cull_front" if kind == "outline" else "unshaded"
				paint = "//FADE_FRAGMENT
	ALBEDO = colour.rgb;"
			var shader := Shader.new()
			shader.code = TrackArt.with_fade(FADING_SHADER.replace("MODES", modes).replace("PAINT", paint))
			_fading[shader_key] = shader
		var m := ShaderMaterial.new()
		m.shader = _fading[shader_key]
		m.set_shader_parameter("colour", color)
		_fading[key] = m
	return _fading[key]


## Gives everything under `root` that is drawn with material(), glow() or
## a plain unshaded outline the version of it that can dissolve (fading()).
static func make_fading(root: Node) -> void:
	if root is MeshInstance3D:
		var node := root as MeshInstance3D
		var m := node.material_override as StandardMaterial3D
		if m == null and node.mesh != null and node.mesh.get_surface_count() > 0:
			m = node.mesh.surface_get_material(0) as StandardMaterial3D
		if m != null:
			var kind := "lit"
			if m.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED:
				kind = "outline" if m.cull_mode == BaseMaterial3D.CULL_FRONT else "glow"
			node.material_override = fading(m.albedo_color, kind)
	for child in root.get_children():
		make_fading(child)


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


## The runner's coins are glowing gold runes floating over the road
## (docs/references/runner_pier_runes.jpg): one card each that faces the
## camera, with a rune of textures/runes.png on it (tools/
## make_env_textures.py), bobbing and sparkling in the shader. They light
## up by themselves: no lamps. Still "coins" to the game.
const RUNE_SHADER := "
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
uniform sampler2D runes : source_color, filter_linear_mipmap, repeat_disable;
// Appears and goes softly, like the track (TrackArt: fading). fade_set.y
// is 1 for a rune of a 2D section, which comes and goes with its level.
global uniform float fade_clock;
global uniform float world_gone;
global uniform float pf_shown;
instance uniform vec4 fade_set : instance_index(0) = vec4(-100.0, 0.0, 0.0, 0.0);
instance uniform float glyph : instance_index(1) = 0.0;
varying float shown;
varying float twinkle;
varying vec2 spark_uv;
void vertex() {
	vec3 at = MODEL_MATRIX[3].xyz;
	shown = clamp((fade_clock - fade_set.x) / 0.45, 0.0, 1.0) * (fade_set.y > 0.5 ? pf_shown : 1.0 - world_gone);
	if (fade_set.w > 0.0) {
		shown *= 1.0 - smoothstep(fade_set.w - 14.0, fade_set.w, distance(at, CAMERA_POSITION_WORLD));
	}
	float size = length(MODEL_MATRIX[0].xyz);
	float phase = glyph * 1.7 + fract(dot(floor(at.xz * 0.8), vec2(0.37, 0.61))) * TAU;
	at.y += sin(TIME * 2.6 + phase) * 0.06 * size;
	size *= 1.0 + 0.05 * sin(TIME * 3.4 + phase);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * size, INV_VIEW_MATRIX[1] * size, INV_VIEW_MATRIX[2] * size, vec4(at, 1.0));
	twinkle = pow(max(sin(TIME * 4.3 + phase * 3.0), 0.0), 5.0);
	// The sparkles are the last picture, turned a quarter for every other rune.
	vec2 s = UV - 0.5;
	s = mod(glyph, 2.0) < 1.0 ? s : vec2(-s.y, s.x);
	spark_uv = (s + 0.5 + vec2(3.0, 1.0)) * vec2(0.25, 0.5);
	UV = (UV + vec2(mod(glyph, 4.0), floor(glyph / 4.0))) * vec2(0.25, 0.5);
}
void fragment() {
	vec4 rune = texture(runes, UV);
	vec4 spark = texture(runes, spark_uv);
	float s = spark.a * twinkle;
	ALBEDO = rune.rgb * 1.35 + spark.rgb * s * 1.5;
	ALPHA = max(rune.a, s) * shown;
}
"
const RUNE_COUNT := 6 ## runes for coins; the next picture is the rune stone
const RUNE_STONE := 6.0
const RUNE_RANGE := 100.0
static var _rune_mesh: QuadMesh
static var _runes_made := 0


static func _rune(size: float, glyph: float) -> MeshInstance3D:
	if _rune_mesh == null:
		var shader := Shader.new()
		shader.code = RUNE_SHADER
		var m := ShaderMaterial.new()
		m.shader = shader
		m.set_shader_parameter("runes", load("res://textures/runes.png"))
		_rune_mesh = QuadMesh.new()
		_rune_mesh.size = Vector2.ONE
		_rune_mesh.material = m
	var node := MeshInstance3D.new()
	node.mesh = _rune_mesh
	node.scale = Vector3.ONE * size
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.extra_cull_margin = 0.5
	# A rune is a few pixels from further off than this: not worth a draw call each.
	TrackArt.set_range(node, 0.0, RUNE_RANGE * size, 0.0)
	node.set_instance_shader_parameter("glyph", glyph)
	return node


## A rune of any size (see RUNE_COUNT and RUNE_STONE), for the 2D sections. Not pooled.
static func rune_card(size: float, glyph: float) -> MeshInstance3D:
	var node := _rune(size, glyph)
	node.set_instance_shader_parameter(&"fade_set", Vector4(TrackArt.NEVER, 1.0, 0.0, RUNE_RANGE * size))
	return node


## A coin (a gold rune), reused from a pool when one is free.
static func coin() -> MeshInstance3D:
	if not _coin_pool.is_empty():
		var node: MeshInstance3D = _coin_pool.pop_back()
		node.visible = true
		return node
	# Runs of the same rune, a few in a row, then another.
	_runes_made += 1
	return _rune(1.05, float((_runes_made / 3 * 5 + _runes_made / 17) % RUNE_COUNT))


## The big treasure: a rune stone with a glowing rune. Not pooled.
static func treasure() -> MeshInstance3D:
	return _rune(2.3, RUNE_STONE)


## The rune for the HUD's coin counter.
static func rune_icon() -> Texture2D:
	var icon := AtlasTexture.new()
	icon.atlas = load("res://textures/runes.png")
	icon.region = Rect2(40, 28, 176, 200)
	return icon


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
