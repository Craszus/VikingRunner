class_name Scenery
extends Node3D
## The world far around the runner (docs/references/runner_*.jpg, and
## docs/art_style.md): painted, not modelled. A cool sky, a painted horizon
## of blue-grey mountains, forest and mist on a wide cylinder
## (textures/env/backdrop_*.png, tools/make_env_textures.py), calm dark water
## that mirrors it, and soft bands of fog lying over the water.
##
## It follows the player, so it is always at the same distance, like a sky;
## it keeps its own direction, so turning shows other mountains. Its origin
## is the water level: follow() is told how far under the road that lies.
## Each environment sets the colours through set_look() (Envs.DATA.look).

const RADIUS := 620.0
## The painting: 120 degrees per source picture, the water line this far down.
const BACKDROP_HEIGHT := 372.0
const WATERLINE := 0.775
## Where in the painting the glow of the sun is, and where the sun stands
## (to the right of straight ahead; main.gd points the light the other way).
const SUN_U := 0.167
const SUN_ANGLE := deg_to_rad(30.0)

const SKY_SHADER := "
shader_type sky;
uniform vec3 top : source_color;
uniform vec3 horizon : source_color;
uniform float melt = 0.0;
uniform vec3 melt_color : source_color;
void sky() {
	COLOR = mix(mix(horizon, top, pow(clamp(EYEDIR.y, 0.0, 1.0), 0.5)), melt_color, melt);
}
"

const BACKDROP_SHADER := "
shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled;
uniform sampler2D tex_a : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_b : source_color, filter_linear_mipmap, repeat_enable;
uniform float mix_ab = 0.0;
uniform float veil = 0.0;
uniform vec3 veil_color : source_color;
uniform vec3 top : source_color;
uniform vec3 horizon : source_color;
uniform float melt = 0.0;
uniform vec3 melt_color : source_color;
uniform vec3 sky_seen : source_color;
void fragment() {
	vec3 c = texture(tex_a, UV).rgb;
	if (mix_ab > 0.001) {
		c = mix(c, texture(tex_b, UV).rgb, mix_ab);
	}
	// The veil of fog over the painting, then its top melts into the sky
	// behind it: the sky as it is seen, which the fog covers too (sky_seen),
	// over a tall soft band so no edge shows where the two meet.
	c = mix(c, veil_color, veil);
	float fade = smoothstep(0.0, 0.42, UV.y);
	c = mix(sky_seen, c, fade * fade * (3.0 - 2.0 * fade));
	ALBEDO = mix(c, melt_color, melt);
}
"

const WATER_SHADER := "
shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled;
uniform sampler2D backdrop : source_color, filter_linear, repeat_enable;
uniform sampler2D ripple : filter_linear_mipmap, repeat_enable;
uniform vec3 deep : source_color;
uniform vec3 far_colour : source_color;
uniform vec3 veil_color : source_color;
uniform float veil = 0.0;
uniform float melt = 0.0;
uniform vec3 melt_color : source_color;
uniform vec2 travel;
uniform float sun_u;
uniform float sun_angle;
uniform float waterline;
uniform float height_over_radius;
varying vec3 world;
void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec3 v = world - CAMERA_POSITION_WORLD;
	float dist = length(v.xz);
	vec3 d = v / max(length(v), 0.001);
	vec2 p = world.xz + travel;
	float r1 = texture(ripple, p * 0.011 + TIME * vec2(0.005, 0.003)).r;
	float r2 = texture(ripple, p * 0.029 - TIME * vec2(0.004, 0.006)).g;
	float rip = r1 + r2 - 1.0;
	// The painted horizon mirrored in the water, a little broken by ripples.
	float u = (atan(d.x, -d.z) - sun_angle) / TAU + sun_u + rip * 0.004;
	float up = -d.y / max(length(d.xz), 0.001);
	float vv = waterline - (up + rip * 0.03) / height_over_radius;
	vec3 mirror = textureLod(backdrop, vec2(u, clamp(vv, 0.3, waterline - 0.004)), 3.0).rgb;
	float graze = pow(1.0 - clamp(-d.y, 0.0, 1.0), 9.0);
	vec3 c = mix(deep, mirror * 0.8 + deep * 0.15, graze * 0.9);
	// Lighter where the sky looks back, away from straight down.
	c = mix(c, far_colour, pow(1.0 - clamp(-d.y, 0.0, 1.0), 3.0) * 0.22);
	// Long soft streaks of light on the swell.
	c = mix(c, far_colour, smoothstep(0.18, 0.55, rip) * 0.16 * (0.3 + graze));
	c = mix(c, far_colour, smoothstep(200.0, 600.0, dist) * 0.85);
	ALBEDO = mix(mix(c, veil_color, veil * 0.7), melt_color, melt);
}
"

const MIST_SHADER := "
shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, depth_draw_never;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform vec3 colour : source_color;
uniform float amount = 0.5;
uniform float melt = 0.0;
void fragment() {
	float n = texture(noise, UV + vec2(TIME * 0.0015, 0.0)).r;
	float m = texture(noise, UV * vec2(2.3, 1.0) - vec2(TIME * 0.0022, 0.3)).g;
	float band = sin(clamp(UV.y, 0.0, 1.0) * PI);
	ALBEDO = colour;
	ALPHA = amount * (1.0 - melt) * COLOR.r * band * band * smoothstep(0.25, 0.85, n * 0.6 + m * 0.6);
}
"

var _sky := ShaderMaterial.new()
var _backdrop := ShaderMaterial.new()
var _water := ShaderMaterial.new()
var _mist := ShaderMaterial.new()
var _textures := {}
var _travel := Vector2.ZERO
var _look := {}
var _ravens: Node3D ## circling over the road (Fauna.flock)
var _melt := 0.0 ## see set_melt
var _melt_colour := Color.BLACK


func build(_seed_value: int) -> void:
	_backdrop.shader = _shader(BACKDROP_SHADER)
	_water.shader = _shader(WATER_SHADER)
	_mist.shader = _shader(MIST_SHADER)
	var ripple: Texture2D = load("res://textures/env/mist.png")
	_water.set_shader_parameter("ripple", ripple)
	_water.set_shader_parameter("sun_u", SUN_U)
	_water.set_shader_parameter("sun_angle", SUN_ANGLE)
	_water.set_shader_parameter("waterline", WATERLINE)
	_water.set_shader_parameter("height_over_radius", BACKDROP_HEIGHT / RADIUS)
	_mist.set_shader_parameter("noise", ripple)
	add_child(_instance(_disc(900.0), _water))
	# The painting stands on the water all round.
	var top := BACKDROP_HEIGHT * WATERLINE
	add_child(_instance(_wall(RADIUS, top, top - BACKDROP_HEIGHT, 48, 1.0, 1.0), _backdrop))
	# Fog over the water, in rings at several distances: [radius, height,
	# times the noise repeats round, strength].
	for ring: Array in [[150.0, 20.0, 5.0, 0.5], [270.0, 38.0, 4.0, 0.8], [430.0, 70.0, 3.0, 1.0]]:
		var node := _instance(_wall(ring[0], ring[1], -1.0, 40, ring[2], ring[3]), _mist)
		add_child(node)
	# Ravens wheel in the air round the runner: one draw call for all.
	_ravens = Fauna.flock(_seed_value)
	add_child(_ravens)
	set_look(Envs.FJORD_LOOK)


## The sky that goes with the scenery, for the WorldEnvironment.
func sky() -> Sky:
	_sky.shader = _shader(SKY_SHADER)
	var result := Sky.new()
	result.sky_material = _sky
	result.radiance_size = Sky.RADIANCE_SIZE_32
	result.process_mode = Sky.PROCESS_MODE_QUALITY
	return result


## Colours of sky, horizon, water and mist (see Envs.DATA.look).
func set_look(look: Dictionary) -> void:
	if look == _look:
		return
	_look = look
	for m: ShaderMaterial in [_sky, _backdrop]:
		m.set_shader_parameter("top", look.sky_top)
		m.set_shader_parameter("horizon", look.sky_horizon)
	_backdrop.set_shader_parameter("tex_a", _texture(look.backdrop))
	_backdrop.set_shader_parameter("tex_b", _texture(look.get("backdrop_b", look.backdrop)))
	_backdrop.set_shader_parameter("mix_ab", look.get("backdrop_mix", 0.0) if look.get("backdrop_b", look.backdrop) != look.backdrop else 0.0)
	_backdrop.set_shader_parameter("veil", look.veil)
	_backdrop.set_shader_parameter("veil_color", look.fog)
	# The sky is drawn under the fog, so it shows the fog's colour.
	_backdrop.set_shader_parameter("sky_seen", look.fog)
	_water.set_shader_parameter("backdrop", _texture(look.backdrop))
	_water.set_shader_parameter("deep", look.water_deep)
	_water.set_shader_parameter("far_colour", look.water_far)
	_water.set_shader_parameter("veil", look.veil)
	_water.set_shader_parameter("veil_color", look.fog)
	_mist.set_shader_parameter("colour", look.mist)
	_mist.set_shader_parameter("amount", look.mist_amount)


## Into a 2D section and back: the sky, the painted horizon and the water
## melt into one flat colour (the section's sky) by `amount`, 0 to 1, and
## the mist thins away. At 1 none of it is drawn. The sky's own colours are
## kept in step by the game (main.gd).
func set_melt(amount: float, colour: Color) -> void:
	visible = amount < 1.0
	if amount == _melt and colour == _melt_colour:
		return
	_melt = amount
	_melt_colour = colour
	for m: ShaderMaterial in [_sky, _backdrop, _water, _mist]:
		m.set_shader_parameter("melt", amount)
	for m: ShaderMaterial in [_sky, _backdrop, _water]:
		m.set_shader_parameter("melt_color", colour)


## Keeps the scenery around the player, the water `drop` metres below.
func follow(at: Vector3, drop := 32.0) -> void:
	var to := Vector3(at.x, at.y - drop, at.z)
	global_position = to
	# The ravens fly over the road, not over the water far below it.
	_ravens.position.y = drop
	_water.set_shader_parameter("travel", _travel)


## The world was moved by -offset to keep numbers small: the ripples stay put.
func shifted(offset: Vector3) -> void:
	_travel += Vector2(offset.x, offset.z)


func _texture(name: String) -> Texture2D:
	if not _textures.has(name):
		_textures[name] = load("res://textures/env/backdrop_%s.png" % name)
	return _textures[name]


func _shader(code: String) -> Shader:
	var shader := Shader.new()
	shader.code = code
	return shader


func _instance(mesh: Mesh, material: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.extra_cull_margin = 2000.0
	return node


func _disc(radius: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sides := 24
	for k in sides:
		var a := TAU * k / sides
		var b := TAU * (k + 1) / sides
		st.add_vertex(Vector3.ZERO)
		st.add_vertex(Vector3(cos(b), 0.0, sin(b)) * radius)
		st.add_vertex(Vector3(cos(a), 0.0, sin(a)) * radius)
	return st.commit()


## A wall all round at `radius`, from `bottom` up to `top`. u runs once
## round, to the right as seen from the middle, with SUN_U towards the sun,
## times `repeats`; v is 0 at the top. The colour's red is `strength`.
func _wall(radius: float, top: float, bottom: float, sides: int, repeats: float, strength: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_color(Color(strength, strength, strength))
	for k in sides:
		var corners: Array = []
		for pair: Array in [[k, top, 0.0], [k + 1, top, 0.0], [k + 1, bottom, 1.0], [k, bottom, 1.0]]:
			var u := float(pair[0]) / sides
			var angle := SUN_ANGLE + (u - SUN_U) * TAU
			corners.append([Vector3(sin(angle) * radius, pair[1], -cos(angle) * radius), Vector2(u * repeats, pair[2])])
		for i: int in [0, 1, 2, 0, 2, 3]:
			st.set_uv(corners[i][1])
			st.add_vertex(corners[i][0])
	return st.commit()
