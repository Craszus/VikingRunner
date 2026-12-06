class_name CombatFx
extends Node3D
## The juice of the fights in a 2D section, in two draw calls: every spark,
## wood chip, bone shard, puff of dust, rune, ring and glint is one quad in a
## pooled MultiMesh (simulated here, no nodes or allocations per particle),
## and the axe's sweep is one arc whose shader reveals it. It also holds the
## camera shake, applied as an offset on the camera so the game's own camera
## code is left alone.

const COUNT := 192
const Z := 0.55 ## in front of the figures
## Shapes drawn by the shader (INSTANCE_CUSTOM.x).
enum { STREAK, DISC, RING, STAR, SHARD, RUNE }

const SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;
global uniform float pf_shown; // the section fading in and out of the runner's world
varying flat float shape;

void vertex() {
	shape = INSTANCE_CUSTOM.x;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float a = 0.0;
	float r = length(p);
	if (shape < 0.5) { // streak: a pointed sliver along x
		a = 1.0 - smoothstep(0.75, 1.0, abs(p.x) + abs(p.y) * 3.0);
	} else if (shape < 1.5) { // soft disc
		a = 1.0 - smoothstep(0.35, 1.0, r);
	} else if (shape < 2.5) { // ring
		a = smoothstep(0.76, 0.84, r) * (1.0 - smoothstep(0.9, 1.0, r));
	} else if (shape < 3.5) { // four-pointed star
		float s = min(abs(p.x) * abs(p.x) + abs(p.y) * 6.0, abs(p.y) * abs(p.y) + abs(p.x) * 6.0);
		a = 1.0 - smoothstep(0.5, 1.0, s + r * 0.4);
	} else if (shape < 4.5) { // shard: an uneven chip
		a = 1.0 - step(1.0, abs(p.x) * 1.1 + abs(p.y + p.x * 0.4) * 1.6);
	} else { // rune: an upright stroke with two arms
		float stem = 1.0 - step(0.16, abs(p.x));
		float arm1 = 1.0 - step(0.13, abs(p.y - 0.25 - p.x * 0.9));
		float arm2 = 1.0 - step(0.13, abs(p.y + 0.3 - p.x * 0.9));
		a = clamp(stem + (arm1 + arm2) * step(0.0, p.x) * (1.0 - step(0.7, p.x)), 0.0, 1.0) * (1.0 - step(0.95, abs(p.y)));
	}
	ALBEDO = COLOR.rgb;
	ALPHA = a * COLOR.a * pf_shown;
}
"""

const TRAIL_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;
global uniform float pf_shown;
uniform float head = 0.0; // how far the blade has come along the arc, 0..1
uniform float fade = 1.0;
uniform vec3 tint : source_color = vec3(1.0, 0.95, 0.8);

void fragment() {
	// UV.x runs along the arc, UV.y from the inner edge (0) to the blade's tip (1).
	float behind = head - UV.x;
	float along = step(0.0, behind) * (1.0 - smoothstep(0.0, 0.8, behind));
	float across = smoothstep(behind * 0.9, 0.45 + behind * 0.5, UV.y) * (1.0 - smoothstep(0.86, 1.0, UV.y));
	float lead = 1.0 - smoothstep(0.0, 0.08, behind);
	ALBEDO = tint * (1.0 + 0.6 * lead * UV.y);
	ALPHA = along * across * fade * (0.25 + 0.6 * UV.y) * pf_shown;
}
"""

var _mm: MultiMesh
var _alive := 0 ## particles that may be live are in 0 .. _top - 1
var _top := 0
var _next := 0
var _px := PackedFloat32Array()
var _py := PackedFloat32Array()
var _vx := PackedFloat32Array()
var _vy := PackedFloat32Array()
var _life := PackedFloat32Array()
var _span := PackedFloat32Array()
var _size := PackedFloat32Array()
var _grow := PackedFloat32Array() ## size gained per second
var _rot := PackedFloat32Array()
var _spin := PackedFloat32Array()
var _grav := PackedFloat32Array()
var _drag := PackedFloat32Array()
var _floor := PackedFloat32Array() ## bounces on this height; -1000: falls through
var _aim := PackedByteArray() ## 1: turned along its velocity (streaks); 2: lying flat (a ring on the ground)
var _col := PackedColorArray()
var _trail: MeshInstance3D
var _trail_mat: ShaderMaterial
var _trail_fade := 0.0
var _trauma := 0.0
var _time := 0.0
var _camera: Camera3D
var shake_offset := Vector2.ZERO
var _rng := RandomNumberGenerator.new()
var _idle := 0.0 ## s since the last step (the section has stopped: no shake left behind)


func _init() -> void:
	_rng.seed = 12345
	for a: PackedFloat32Array in [_px, _py, _vx, _vy, _life, _span, _size, _grow, _rot, _spin, _grav, _drag, _floor]:
		a.resize(COUNT)
		a.fill(0.0)
	_aim.resize(COUNT)
	_col.resize(COUNT)
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = true
	_mm.use_custom_data = true
	var quad := QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	_mm.mesh = quad
	_mm.instance_count = COUNT
	_mm.visible_instance_count = 0
	var gone := Transform3D(Basis().scaled(Vector3.ZERO), Vector3.ZERO)
	for i in COUNT:
		_mm.set_instance_transform(i, gone)
	var shader := Shader.new()
	shader.code = SHADER
	var material := ShaderMaterial.new()
	material.shader = shader
	var node := MultiMeshInstance3D.new()
	node.multimesh = _mm
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.custom_aabb = AABB(Vector3(-500.0, -100.0, -5.0), Vector3(1000.0, 300.0, 10.0))
	add_child(node)
	_trail = MeshInstance3D.new()
	_trail.mesh = _arc()
	var trail_shader := Shader.new()
	trail_shader.code = TRAIL_SHADER
	_trail_mat = ShaderMaterial.new()
	_trail_mat.shader = trail_shader
	_trail.material_override = _trail_mat
	_trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_trail.visible = false
	add_child(_trail)


## The sweep's arc: 150 degrees counter-clockwise from +x, between two radii.
static func _arc() -> ArrayMesh:
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	var steps := 18
	for i in steps + 1:
		var k := float(i) / steps
		var a := k * deg_to_rad(150.0)
		var d := Vector3(cos(a), sin(a), 0.0)
		verts.append(d * 0.58)
		verts.append(d * 1.0)
		uvs.append(Vector2(k, 0.0))
		uvs.append(Vector2(k, 1.0))
		if i < steps:
			var b := i * 2
			idx.append_array([b, b + 1, b + 2, b + 1, b + 3, b + 2])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## One particle. Returns nothing; the oldest is reused when the pool is full.
func emit(shape: int, at: Vector2, vel: Vector2, color: Color, size: float, life: float, gravity := 0.0, drag := 0.0,
		spin := 0.0, grow := 0.0, aim := false, floor_y := -1000.0, flat := false) -> void:
	var i := _next
	_next = (_next + 1) % COUNT
	_px[i] = at.x
	_py[i] = at.y
	_vx[i] = vel.x
	_vy[i] = vel.y
	_life[i] = life
	_span[i] = life
	_size[i] = size
	_grow[i] = grow
	_rot[i] = _rng.randf() * TAU if spin != 0.0 else 0.0
	_spin[i] = spin
	_grav[i] = gravity
	_drag[i] = drag
	_floor[i] = floor_y
	_aim[i] = 2 if flat else (1 if aim else 0)
	_col[i] = color
	_mm.set_instance_custom_data(i, Color(float(shape), 0.0, 0.0, 0.0))
	_top = maxi(_top, i + 1)
	_mm.visible_instance_count = _top


func _spray(shape: int, at: Vector2, dir: Vector2, count: int, color: Color, speed: float, spread: float, size: float,
		life: float, gravity: float, drag: float, spin: float, aim: bool, floor_y := -1000.0) -> void:
	var base := dir.angle() if dir != Vector2.ZERO else 0.0
	for n in count:
		var a := base + (_rng.randf() * 2.0 - 1.0) * spread
		var v := Vector2(cos(a), sin(a)) * speed * (0.45 + 0.75 * _rng.randf())
		emit(shape, at + Vector2(_rng.randf() - 0.5, _rng.randf() - 0.5) * 0.12, v, color.lightened(_rng.randf() * 0.25),
			size * (0.7 + 0.6 * _rng.randf()), life * (0.6 + 0.6 * _rng.randf()), gravity, drag,
			spin * (_rng.randf() * 2.0 - 1.0), 0.0, aim, floor_y)


## Hot sparks (steel on steel, steel on a shield), flying mostly along `dir`.
func sparks(at: Vector2, dir: Vector2, count := 8, color := Color(1.0, 0.86, 0.45), speed := 8.0) -> void:
	_spray(STREAK, at, dir, count, color, speed, 0.9, 0.16, 0.28, 16.0, 2.0, 0.0, true)


## Tumbling chips: wood from a shield, bone from a draug, fur and dirt.
func chips(at: Vector2, dir: Vector2, count := 6, color := Color(0.5, 0.34, 0.2), speed := 5.0, floor_y := -1000.0) -> void:
	_spray(SHARD, at, dir, count, color, speed, 1.1, 0.07, 0.6, 22.0, 0.6, 14.0, false, floor_y)


## A puff of dust or smoke rolling outwards and up.
func dust(at: Vector2, count := 5, color := Color(0.7, 0.64, 0.54, 0.4), speed := 1.6, size := 0.16) -> void:
	for n in count:
		var a := _rng.randf() * PI
		emit(DISC, at + Vector2((_rng.randf() - 0.5) * 0.3, _rng.randf() * 0.1), Vector2(cos(a), 0.3 + 0.5 * sin(a)) * speed * (0.5 + _rng.randf()),
			color, size * (0.7 + 0.6 * _rng.randf()), 0.45 + 0.3 * _rng.randf(), -0.6, 3.0, 0.0, 0.5)


## A ring that opens out and fades (an impact, a parry, a cast).
func ring(at: Vector2, color: Color, size := 0.25, grow := 5.0, life := 0.22, flat := false) -> void:
	emit(RING, at, Vector2.ZERO, color, size, life, 0.0, 0.0, 0.0, grow, false, -1000.0, flat)


## A four-pointed glint (the tell before an attack, the flash of a hit).
func star(at: Vector2, color := Color(1.0, 0.97, 0.85), size := 0.45, life := 0.16) -> void:
	emit(STAR, at, Vector2.ZERO, color, size, life, 0.0, 0.0, 3.0, -size * 2.5)
	emit(DISC, at, Vector2.ZERO, Color(color.r, color.g, color.b, 0.5), size * 0.7, life * 0.8, 0.0, 0.0, 0.0, size * 3.0)


## Small glowing runes drifting up and apart (magic coming undone).
func runes(at: Vector2, count := 8, color := Color(0.4, 1.0, 0.9), spread := 0.5, speed := 1.6) -> void:
	for n in count:
		var a := _rng.randf() * TAU
		emit(RUNE, at + Vector2(cos(a), sin(a)) * spread * _rng.randf(), Vector2(cos(a) * speed * 0.6, 0.6 + speed * _rng.randf()),
			color, 0.09 + 0.05 * _rng.randf(), 0.6 + 0.5 * _rng.randf(), -1.0, 1.2, 0.0, 0.0)


## Motes drawn in to a point from all round it (a spell charging).
func gather(at: Vector2, color: Color, count := 2, radius := 1.0) -> void:
	for n in count:
		var a := _rng.randf() * TAU
		var from := at + Vector2(cos(a), sin(a)) * radius * (0.7 + 0.5 * _rng.randf())
		var life := 0.28 + 0.1 * _rng.randf()
		emit(STREAK, from, (at - from) / life, color, 0.1, life, 0.0, 0.0, 0.0, 0.0, true)


## One bigger piece thrown clear that bounces on the ground (a helmet, a coin).
func chunk(at: Vector2, vel: Vector2, color: Color, size: float, floor_y: float, shape := SHARD, life := 1.3) -> void:
	emit(shape, at, vel, color, size, life, 26.0, 0.2, 9.0 * signf(vel.x + 0.01), 0.0, false, floor_y)


## A column of light shooting up from the ground (a rune trap going off).
func pillar(at: Vector2, color: Color, height := 1.8) -> void:
	for n in 10:
		emit(STREAK, at + Vector2((_rng.randf() - 0.5) * 0.7, 0.0), Vector2(0.0, height * (3.0 + 3.0 * _rng.randf())), color.lightened(_rng.randf() * 0.4),
			0.3 + 0.2 * _rng.randf(), 0.3, 0.0, 3.0, 0.0, 0.0, true)
	ring(at + Vector2(0.0, 0.05), color, 0.3, 4.0, 0.3, true)


## The axe's sweep: an arc about `centre`, from `from_deg` over 150 degrees
## (clockwise if `clockwise`), mirrored for facing left. Call sweep_at() each
## tick of the swing with how far the blade has come.
func sweep(centre: Vector2, facing: int, from_deg: float, clockwise: bool, radius: float, tint: Color) -> void:
	_trail.position = Vector3(centre.x, centre.y, Z - 0.1)
	_trail.rotation = Vector3(0.0, 0.0, deg_to_rad(from_deg) * facing)
	_trail.scale = Vector3(radius * facing, radius * (-1.0 if clockwise else 1.0), 1.0)
	_trail.visible = true
	_trail_fade = 1.0
	_trail_mat.set_shader_parameter("tint", tint)
	_trail_mat.set_shader_parameter("head", 0.0)
	_trail_mat.set_shader_parameter("fade", 1.0)


func sweep_at(centre: Vector2, head: float) -> void:
	_trail_fade = 1.0 # it fades once the swing is over
	_trail.position = Vector3(centre.x, centre.y, Z - 0.1)
	_trail_mat.set_shader_parameter("head", head)


## Shakes the camera: `amount` 0..1 (0.3 a hit, 0.6 a heavy one).
func shake(amount: float) -> void:
	_trauma = minf(1.0, maxf(_trauma, amount))


func is_trail_shown() -> bool:
	return _trail.visible


func live_count() -> int:
	return _alive


## One tick of the particles, the sweep's fade and the shake.
func step(dt: float) -> void:
	_time += dt
	_idle = 0.0
	if _trail.visible:
		_trail_fade -= dt / 0.16
		_trail_mat.set_shader_parameter("fade", clampf(_trail_fade, 0.0, 1.0))
		if _trail_fade <= 0.0:
			_trail.visible = false
	_trauma = maxf(_trauma - dt * 2.2, 0.0)
	var power := _trauma * _trauma * 0.22
	shake_offset = Vector2(sin(_time * 71.0) + 0.5 * sin(_time * 113.0 + 1.3), sin(_time * 83.0 + 2.1) + 0.5 * sin(_time * 127.0)) * power
	if _top == 0:
		_alive = 0
		return
	var alive := 0
	var top := 0
	var gone := Transform3D(Basis().scaled(Vector3.ZERO), Vector3.ZERO)
	for i in _top:
		var life := _life[i]
		if life <= 0.0:
			continue
		life -= dt
		_life[i] = life
		if life <= 0.0:
			_mm.set_instance_transform(i, gone)
			continue
		alive += 1
		top = i + 1
		var vx := _vx[i]
		var vy := _vy[i] - _grav[i] * dt
		var damp := maxf(1.0 - _drag[i] * dt, 0.0)
		vx *= damp
		vy *= damp
		var x := _px[i] + vx * dt
		var y := _py[i] + vy * dt
		if y < _floor[i]:
			y = _floor[i]
			vy = -vy * 0.45
			vx *= 0.6
			_spin[i] *= 0.6
		_vx[i] = vx
		_vy[i] = vy
		_px[i] = x
		_py[i] = y
		_size[i] = maxf(_size[i] + _grow[i] * dt, 0.0)
		var size := _size[i]
		var k := life / _span[i]
		var sx := size
		var sy := size
		var rot := _rot[i] + _spin[i] * dt
		_rot[i] = rot
		if _aim[i] == 1:
			rot = atan2(vy, vx)
			sx = size * (1.0 + minf(sqrt(vx * vx + vy * vy) * 0.12, 2.5))
			sy = size * 0.5
		elif _aim[i] == 2:
			sy = size * 0.3
		var c := cos(rot)
		var s := sin(rot)
		_mm.set_instance_transform(i, Transform3D(Vector3(c * sx, s * sx, 0.0), Vector3(-s * sy, c * sy, 0.0), Vector3(0.0, 0.0, 1.0),
			Vector3(x, y, Z + i * 0.0002)))
		var col := _col[i]
		col.a *= minf(k * 3.0, 1.0)
		_mm.set_instance_color(i, col)
	_alive = alive
	_top = top
	_mm.visible_instance_count = top


## The shake moves the camera's picture, not the camera: main.gd keeps
## placing the camera itself every tick.
func _process(delta: float) -> void:
	_idle += delta
	if _idle > 0.15:
		# Not being stepped (the way out, a pause): the picture comes to rest.
		_trauma = 0.0
		shake_offset = Vector2.ZERO
	if _camera == null or not is_instance_valid(_camera):
		_camera = get_viewport().get_camera_3d() if is_inside_tree() else null
		if _camera == null:
			return
	_camera.h_offset = shake_offset.x
	_camera.v_offset = shake_offset.y


func _exit_tree() -> void:
	if _camera != null and is_instance_valid(_camera):
		_camera.h_offset = 0.0
		_camera.v_offset = 0.0
