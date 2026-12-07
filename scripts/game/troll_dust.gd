class_name TrollDust
extends Node3D
## What the trolls kick up: painted puffs of dust and chunky bits of grit
## from their feet as they run, and a bigger burst where one of them crashes
## or tumbles. One draw call: every puff, stone and splinter is a quad of
## one pooled MultiMesh, turned to the camera and painted by the shader (no
## textures, no blending: a puff is a few flat tones with a hard edge, and
## goes by shrinking, like the dust in a drawn film). The colours are the
## ground's where the run is: pale wood dust and splinters on the decks,
## gravel on the shore, dark earth, needles and stones in the forest.
##
## The particles live in the world (they stay where they were kicked up
## while the run goes on) and are simulated here, a few dozen at most; with
## none alive nothing is drawn or computed.

const COUNT := 96
enum { PUFF, STONE, SPLINTER }

## By environment (Envs.DATA): the puffs' colour, the grit's, and the grit's shape.
const GROUNDS := {
	# (Unshaded, so a little darker than the lit ground they come from, and
	# the forest's darkest: its path lies in the shade of the trees.)
	"deck": [Color(0.68, 0.57, 0.44), Color(0.52, 0.35, 0.20), SPLINTER],
	"shore": [Color(0.68, 0.65, 0.58), Color(0.44, 0.42, 0.40), STONE],
	"forest": [Color(0.42, 0.34, 0.25), Color(0.23, 0.18, 0.13), STONE],
}

const SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
varying flat float shape;
varying flat float seed;
varying flat float age;

void vertex() {
	shape = INSTANCE_CUSTOM.x;
	seed = INSTANCE_CUSTOM.z;
	age = INSTANCE_CUSTOM.w;
	// Turned to the camera, spun by INSTANCE_CUSTOM.y, as big as the instance's scale.
	float size = length(MODEL_MATRIX[0].xyz);
	float c = cos(INSTANCE_CUSTOM.y);
	float s = sin(INSTANCE_CUSTOM.y);
	vec2 v = vec2(VERTEX.x * c - VERTEX.y * s, VERTEX.x * s + VERTEX.y * c) * size;
	vec4 at = VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0);
	at.xy += v;
	POSITION = PROJECTION_MATRIX * at;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	vec3 c = COLOR.rgb;
	float inside;
	if (shape < 0.5) {
		// A puff: a few round lobes, lit from the top left, a darker belly;
		// it thins from the edges as it ages.
		float r = 1.0;
		for (int i = 0; i < 4; i++) {
			float a = seed * 6.283 + float(i) * 1.7;
			vec2 o = vec2(cos(a), sin(a)) * (i == 0 ? 0.0 : 0.36);
			float rad = (i == 0 ? 0.56 : 0.4) * (1.0 - age * age * 0.9);
			r = min(r, length(p - o) - rad);
		}
		inside = step(r, 0.0);
		float light = dot(p, vec2(-0.5, -0.7));
		c *= 1.0 + 0.13 * step(0.18, light) - 0.13 * step(light, -0.3);
		c = mix(c, c * 0.74, step(-0.07, r)); // a line round it
	} else if (shape < 1.5) {
		// A stone: an uneven chip with a lit face.
		float d = abs(p.x) * 1.15 + abs(p.y + p.x * 0.35) * 1.5;
		inside = step(d, 1.0);
		c *= 1.0 + 0.22 * step(p.y, -0.05) - 0.2 * step(0.72, d);
	} else {
		// A splinter of plank: long and thin, a pale grain down the middle.
		inside = step(abs(p.y) * 3.6 + abs(p.x) * 0.25, 1.0) * step(abs(p.x), 0.96);
		c *= 1.0 + 0.25 * step(abs(p.y), 0.07);
	}
	if (inside < 0.5) {
		discard;
	}
	ALBEDO = c;
}
"""

var _mm: MultiMesh
var _node: MultiMeshInstance3D
var _top := 0 ## particles that may be live are in 0 .. _top - 1
var _next := 0
var _pos := PackedVector3Array()
var _vel := PackedVector3Array()
var _life := PackedFloat32Array()
var _span := PackedFloat32Array()
var _size := PackedFloat32Array()
var _grow := PackedFloat32Array()
var _rot := PackedFloat32Array()
var _spin := PackedFloat32Array()
var _grav := PackedFloat32Array()
var _drag := PackedFloat32Array()
var _floor := PackedFloat32Array()
var _kind := PackedByteArray()
var _seed := PackedFloat32Array()
var _rng := RandomNumberGenerator.new()
var puff_color: Color = GROUNDS.deck[0]
var grit_color: Color = GROUNDS.deck[1]
var grit_shape: int = SPLINTER
var alive := 0 ## particles in the air (for the tests and the tools)


func _init() -> void:
	_rng.seed = 4711
	_pos.resize(COUNT)
	_vel.resize(COUNT)
	for a: PackedFloat32Array in [_life, _span, _size, _grow, _rot, _spin, _grav, _drag, _floor, _seed]:
		a.resize(COUNT)
		a.fill(0.0)
	_kind.resize(COUNT)
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = true
	_mm.use_custom_data = true
	var quad := QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	_mm.mesh = quad
	_mm.instance_count = COUNT
	_mm.visible_instance_count = 0
	var shader := Shader.new()
	shader.code = SHADER
	var material := ShaderMaterial.new()
	material.shader = shader
	_node = MultiMeshInstance3D.new()
	_node.multimesh = _mm
	_node.material_override = material
	_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_node.custom_aabb = AABB(Vector3(-600.0, -200.0, -600.0), Vector3(1200.0, 400.0, 1200.0))
	# In the world, wherever this node is, and placed tick by tick as it is.
	_node.top_level = true
	_node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_node.visible = false
	add_child(_node)


## One of each kind of particle, drawn as the real ones are (for the game's
## shader warm-up, which shows it too small to see).
func warm_up() -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = _mm.mesh
	mm.instance_count = 3
	for i in 3:
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * 0.3), Vector3(i * 0.8 - 0.8, 0.0, 0.0)))
		mm.set_instance_color(i, puff_color.srgb_to_linear())
		mm.set_instance_custom_data(i, Color(float(i), 0.0, 0.3, 0.2))
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	node.material_override = _node.material_override
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


## The colours of the ground of environment `env`; `deck`: on planks.
func set_ground(env: String, deck: bool) -> void:
	var ground: Array = GROUNDS["deck" if deck or not GROUNDS.has(env) else env]
	puff_color = ground[0]
	grit_color = ground[1]
	grit_shape = ground[2]


func _emit(kind: int, at: Vector3, vel: Vector3, size: float, life: float, gravity: float, drag: float,
		grow: float, spin: float, floor_y: float) -> void:
	var i := _next
	_next = (_next + 1) % COUNT
	_pos[i] = at
	_vel[i] = vel
	_life[i] = life
	_span[i] = life
	_size[i] = size
	_grow[i] = grow
	_rot[i] = _rng.randf() * TAU
	_spin[i] = spin
	_grav[i] = gravity
	_drag[i] = drag
	_floor[i] = floor_y
	_kind[i] = kind
	_seed[i] = _rng.randf()
	var colour := puff_color if kind == PUFF else grit_color
	# (The shader's colours are linear.)
	_mm.set_instance_color(i, colour.lightened(_rng.randf() * 0.12).darkened(_rng.randf() * 0.1).srgb_to_linear())
	_top = maxi(_top, i + 1)


## A footfall at `at` (on the ground) of a figure moving at `vel`: a puff
## or two rolling up behind the foot and a few bits of grit thrown back.
## `size`: 1 for the big troll.
func step_dust(at: Vector3, vel: Vector3, up: Vector3, size: float) -> void:
	var back := -vel.normalized() if vel.length() > 0.1 else Vector3.ZERO
	var across := up.cross(back)
	for n in (2 if size > 0.7 else 1):
		var out := across * _rng.randf_range(-0.6, 0.6) + back * _rng.randf_range(0.2, 1.0)
		_emit(PUFF, at + up * 0.12 * size + out * 0.2 * size, vel * 0.55 + out * 1.3 * size + up * _rng.randf_range(0.5, 1.3) * size,
			_rng.randf_range(0.2, 0.3) * size, _rng.randf_range(0.34, 0.5), -0.6, 3.0, 0.5 * size, _rng.randf_range(-1.5, 1.5), -1000.0)
	for n in (3 if size > 0.7 else 1):
		var out := across * _rng.randf_range(-1.0, 1.0) + back * _rng.randf_range(0.4, 1.6)
		_emit(grit_shape, at + up * 0.08, vel * 0.5 + out * 2.2 * sqrt(size) + up * _rng.randf_range(2.0, 4.2) * sqrt(size),
			_rng.randf_range(0.05, 0.085) * (0.6 + 0.4 * size), _rng.randf_range(0.4, 0.6), 14.0, 0.4, 0.0, _rng.randf_range(-14.0, 14.0), at.dot(up))


## Something hit the ground or a post at `at`: puffs rolling out all round
## and grit flying. `amount`: 1 for a small troll, 2 for the big one.
func burst(at: Vector3, vel: Vector3, up: Vector3, amount: float) -> void:
	var side := up.cross(Vector3.FORWARD if absf(up.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT).normalized()
	var ahead := side.cross(up)
	var puffs := roundi(5.0 + 2.0 * amount)
	for n in puffs:
		var a := TAU * (n + _rng.randf() * 0.6) / puffs
		var out := side * cos(a) + ahead * sin(a)
		_emit(PUFF, at + up * 0.15 * amount + out * 0.25 * amount, vel * 0.4 + out * _rng.randf_range(1.6, 3.2) * sqrt(amount) + up * _rng.randf_range(0.4, 1.8),
			_rng.randf_range(0.24, 0.4) * sqrt(amount), _rng.randf_range(0.5, 0.8), -0.4, 3.4, 0.7 * sqrt(amount), _rng.randf_range(-1.2, 1.2), -1000.0)
	for n in roundi(5.0 + 3.0 * amount):
		var a := _rng.randf() * TAU
		var out := side * cos(a) + ahead * sin(a)
		_emit(grit_shape, at + up * 0.2, vel * 0.5 + out * _rng.randf_range(1.5, 4.5) + up * _rng.randf_range(3.0, 6.5),
			_rng.randf_range(0.055, 0.1) * sqrt(amount), _rng.randf_range(0.6, 0.95), 15.0, 0.3, 0.0, _rng.randf_range(-16.0, 16.0), at.dot(up))


## Moves the particles on. `camera`: those about to pass through it are let go.
func tick(delta: float, camera: Camera3D) -> void:
	if _top == 0:
		if _node.visible:
			_node.visible = false
		alive = 0
		return
	var eye := camera.global_position if camera != null else Vector3.INF
	var look := -camera.global_basis.z if camera != null else Vector3.FORWARD
	var live := 0
	var last := 0
	var gone := Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO)
	for i in _top:
		if _life[i] <= 0.0:
			continue
		_life[i] -= delta
		var p := _pos[i]
		if _life[i] <= 0.0 or (camera != null and (p - eye).dot(look) < 1.6):
			_life[i] = 0.0
			_mm.set_instance_transform(i, gone)
			continue
		var v := _vel[i]
		v.y -= _grav[i] * delta
		v *= maxf(0.0, 1.0 - _drag[i] * delta)
		p += v * delta
		# Grit lands, hops once and lies still.
		if _floor[i] > -999.0 and p.y < _floor[i] + 0.03 and v.y < 0.0:
			p.y = _floor[i] + 0.03
			v = Vector3(v.x * 0.4, -v.y * 0.3 if v.y < -2.0 else 0.0, v.z * 0.4)
			_spin[i] *= 0.3
		_pos[i] = p
		_vel[i] = v
		_rot[i] += _spin[i] * delta
		_size[i] += _grow[i] * delta
		var age := 1.0 - _life[i] / _span[i]
		var size := _size[i] * (1.0 if _kind[i] == PUFF else clampf(_life[i] / 0.15, 0.0, 1.0))
		_mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * size), p))
		_mm.set_instance_custom_data(i, Color(float(_kind[i]), _rot[i], _seed[i], age))
		live += 1
		last = i + 1
	_top = last
	alive = live
	_mm.visible_instance_count = _top
	_node.visible = live > 0


## The world was moved by -offset (the floating origin).
func shifted(offset: Vector3) -> void:
	for i in _top:
		_pos[i] -= offset


## Everything gone at once (into a 2D section).
func clear() -> void:
	var gone := Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO)
	for i in _top:
		_life[i] = 0.0
		_mm.set_instance_transform(i, gone)
	_top = 0
	alive = 0
	_mm.visible_instance_count = 0
	_node.visible = false
