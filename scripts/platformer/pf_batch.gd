class_name PfBatch
extends RefCounted
## The painted picture of a 2D level, collected as flat quads and drawn as a
## handful of meshes: one per band, whatever the size of the level. The quads
## are cut from two textures made by tools/make_pf_textures.py (PfAtlas says
## where): surfaces that repeat (a texture array) and cut-out paintings (an
## atlas). Nothing here is lit by lamps: the warm light of fires is baked
## into a small light map of the level, and things further back sink into
## the haze. All of it lies in the section's own space (x right, y up, the
## play plane at z = 0).
##
## Bands, in the order they are drawn:
##   TILES     surfaces that repeat; solid, drawn first
##   BACKDROP  the far painting; solid
##   LEVEL     the level's own painting of its ground (tools/make_pf_levels.py);
##             cut out, but drawn like something solid
##   BACK      cut-outs behind the play plane
##   FIRE_BACK lights (added) behind the play plane
##   PLAY      cut-outs on and just around the play plane
##   FIRE      lights (added) on the play plane
##   FRONT     the dim foreground; never over a place someone can stand
enum {TILES, BACKDROP, LEVEL, BACK, FIRE_BACK, PLAY, FIRE, FRONT, BANDS}

const BEHIND := -0.95 ## cut-outs and lights further back than this go in the back bands

const HEAD := """
shader_type spatial;
render_mode unshaded, MODES;
uniform SAMPLER paint : source_color, FILTER;
uniform sampler2D light_map : filter_linear, repeat_disable;
uniform vec2 level_size = vec2(100.0, 16.0);
uniform vec3 ambient : source_color = vec3(1.0);
uniform vec3 haze : source_color = vec3(0.5);
uniform vec3 fire : source_color = vec3(1.0, 0.6, 0.25);
uniform float fire_gain = 2.0;
// How much of the picture is there, 0 to 1: it comes and goes through the
// track's pattern of pixels, on the ones the track leaves (main.gd).
global uniform float pf_shown;
varying vec2 lm;
varying vec4 extra; // haze, share of the fire light, sway, layer
varying float reach; // less of the fires' light the further from the play plane
varying float fade; // things that come and go (MOVE): 0 at the ends of their way
"""

## The life of the background (PfBatch.move), for the bands that have it:
## a quad goes along its velocity CUSTOM1.xy for CUSTOM1.z seconds from its
## phase CUSTOM1.w, back to the start again, fading in and out at the ends;
## it wobbles by CUSTOM2.xy at CUSTOM2.z radians a second, and steps through
## floor(CUSTOM2.w) frames of its picture, fract(CUSTOM2.w) of the uv apart.
const MOVE := """
	fade = 1.0;
	vec4 go = CUSTOM1;
	vec4 wob = CUSTOM2;
	float beat = TIME * wob.z + go.w * 6.2832;
	VERTEX.xy += wob.xy * vec2(sin(beat), cos(beat * 0.77));
	if (go.z > 0.0) {
		float k = fract(TIME / go.z + go.w);
		VERTEX.xy += go.xy * ((k - 0.5) * go.z);
		fade = sin(3.14159 * k);
	}
	float frames = floor(wob.w);
	if (frames > 1.0) {
		UV.x += floor(mod(TIME * 9.0 + go.w * 97.0, frames)) * fract(wob.w);
	}
"""

## Solid and cut-out paint: the painting, tinted, lit by the light map
## (which wavers like fire) and sunk into the haze.
const PAINT := HEAD + """
void vertex() {
	extra = CUSTOM0;
	lm = vec2(VERTEX.x, level_size.y - VERTEX.y) / level_size;
	reach = CUSTOM0.y / (1.0 + 0.035 * VERTEX.z * VERTEX.z);
	VERTEX.x += sin(TIME * 1.7 + VERTEX.x * 0.9 + VERTEX.y * 0.7) * CUSTOM0.z * 0.5;
	MOVING
}
void fragment() {
	vec4 t = SAMPLE;
	vec3 glow = texture(light_map, lm).rgb * (0.94 + 0.06 * sin(TIME * 9.0 + lm.x * 37.0));
	vec3 c = t.rgb * COLOR.rgb * 2.0 * (ambient + glow * fire * (fire_gain * reach));
	ALBEDO = mix(c, haze, extra.x);
	ALPHA_OUT
	SHOWN
}
"""

## Fire and glowing runes: added to the picture, flickering.
const LIGHT := HEAD + """
void vertex() {
	extra = CUSTOM0;
	VERTEX.x += sin(TIME * 7.0 + VERTEX.x * 3.1) * CUSTOM0.z * 0.5;
	VERTEX.y += sin(TIME * 9.0 + VERTEX.x * 4.7) * CUSTOM0.z * 0.35;
	MOVING
}
void fragment() {
	vec4 lit = texture(paint, UV);
	vec3 t = lit.rgb * lit.a;
	float beat = 1.0 + extra.y * 0.22 * sin(TIME * 10.0 + extra.w * 40.0) * sin(TIME * 23.0 + extra.w * 17.0);
	// (Light shows over anything: it comes last and goes first.)
	ALBEDO = t * COLOR.rgb * 2.0 * COLOR.a * fire_gain * beat * (1.0 - extra.x) * pf_shown * pf_shown * pf_shown * fade;
}
"""

## The foreground: dark and soft, and gone wherever it would lie over a
## place someone can stand (the light map's alpha, looked up where the line
## of sight meets the play plane), and while the camera is not side-on.
const FRONT_PAINT := HEAD + """
varying vec2 hit;
varying float side_on;
void vertex() {
	extra = CUSTOM0;
	fade = 1.0;
	mat4 inv = inverse(MODEL_MATRIX);
	vec3 eye = (inv * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
	vec3 dir = (inv * vec4(-INV_VIEW_MATRIX[2].xyz, 0.0)).xyz; // the way the camera looks
	float k = eye.z / max(eye.z - VERTEX.z, 0.05);
	vec2 at = eye.xy + (VERTEX.xy - eye.xy) * k;
	hit = vec2(at.x, level_size.y - at.y) / level_size;
	side_on = smoothstep(0.9, 0.995, -dir.z) * step(VERTEX.z + 1.0, eye.z);
	lm = vec2(VERTEX.x, level_size.y - VERTEX.y) / level_size;
	VERTEX.x += sin(TIME * 1.3 + VERTEX.x * 0.9 + VERTEX.y * 0.7) * CUSTOM0.z * 0.5;
}
void fragment() {
	vec4 t = textureLod(paint, UV, 1.6);
	vec3 c = t.rgb * COLOR.rgb * 2.0 * ambient;
	ALBEDO = mix(c, haze, extra.x);
	float open = 1.0 - smoothstep(0.08, 0.5, texture(light_map, hit).a);
	// Things marked to stay (posts from floor to roof) show over the play
	// plane too, but never in the middle of the screen, where you are.
	float aside = smoothstep(0.14, 0.3, abs(SCREEN_UV.x - 0.5));
	ALPHA = t.a * COLOR.a * mix(open, aside, extra.y) * side_on * pf_shown;
}
"""

static var _shaders := {}
static var _textures := {}

var level_size := Vector2(100.0, 16.0)
var _verts: Array[PackedVector3Array] = []
var _uvs: Array[PackedVector2Array] = []
var _cols: Array[PackedColorArray] = []
var _extras: Array[PackedByteArray] = []
var _lights: Array[Array] = [] ## [at: Vector2, radius, colour, strength]

## How the next quads are painted (set, add quads, set again).
var tint := Color(0.5, 0.5, 0.5, 1.0) ## colour times two; alpha is how solid
var haze := 0.0 ## 0: clear, 1: lost in the haze
var lit := 1.0 ## the share of the fire light it takes
var sway := 0.0 ## m the top (hanging: the bottom) moves in the wind
## The next quads' motion (see move()); zero: they stay put.
var motion := Vector4.ZERO
var wobble := Vector4.ZERO
## Whether there is life in the background at all (off on the Lav setting).
var life := true
var _moves: Array[PackedFloat32Array] = [] ## CUSTOM1 then CUSTOM2, per vertex
var _count := 0


func _init(size: Vector2) -> void:
	level_size = size
	for i in BANDS:
		_verts.append(PackedVector3Array())
		_uvs.append(PackedVector2Array())
		_cols.append(PackedColorArray())
		_extras.append(PackedByteArray())
		_moves.append(PackedFloat32Array())
	life = Graphics.life


## Sets how the next quads are painted. `bright` 1 leaves the paint as it is.
func style(bright := 1.0, haze_now := 0.0, lit_now := 1.0, colour := Color.WHITE, alpha := 1.0) -> void:
	tint = Color(colour.r * bright * 0.5, colour.g * bright * 0.5, colour.b * bright * 0.5, alpha)
	haze = haze_now
	lit = lit_now
	sway = 0.0
	motion = Vector4.ZERO
	wobble = Vector4.ZERO


## Sets the motion of the next quads (only in the bands that move:
## BACK, PLAY, FIRE_BACK, FIRE): `velocity` m/s for `period` s (0: they do
## not travel) from `phase` (0..1), fading in and out at the ends of the way;
## a wobble of `wobble_by` m at `rate` rad/s; `frames` pictures side by side,
## each `frame_w` of the uv (PfAtlas.uv) wide, flapping.
func move(velocity: Vector2, period: float, phase: float, wobble_by := Vector2.ZERO, rate := 1.0, frames := 1,
		frame_w := 0.0) -> void:
	motion = Vector4(velocity.x, velocity.y, period, phase)
	wobble = Vector4(wobble_by.x, wobble_by.y, rate, float(frames) + clampf(frame_w, 0.0, 0.999) if frames > 1 else 0.0)


## Whether a band's quads can move.
static func moves(band: int) -> bool:
	return band == BACK or band == PLAY or band == FIRE_BACK or band == FIRE


## The band for a cut-out at depth z.
static func band_at(z: float) -> int:
	return BACK if z < BEHIND else PLAY


## A quad with corners a (bottom left), b (bottom right), c (top right),
## d (top left) and the uv rect `uv` (x, y, w, h; y down). `sway_top` and
## `sway_low`: how much of the sway the top and the bottom corners get.
## `shade_low`: the bottom corners' brightness times this.
func quad(band: int, a: Vector3, b: Vector3, c: Vector3, d: Vector3, uv: Rect2, layer := -1,
		sway_top := 0.0, sway_low := 0.0, shade_low := 1.0) -> void:
	if layer < 0:
		# Cut-outs: a number of their own, so fires do not flicker in step.
		_count = (_count * 37 + 11) % 256
		layer = _count
	var v := _verts[band]
	var t := _uvs[band]
	var k := _cols[band]
	var e := _extras[band]
	var u0 := uv.position.x
	var u1 := uv.end.x
	var v0 := uv.position.y
	var v1 := uv.end.y
	var low := Color(tint.r * shade_low, tint.g * shade_low, tint.b * shade_low, tint.a)
	for corner: Array in [[a, Vector2(u0, v1), low, sway_low], [b, Vector2(u1, v1), low, sway_low],
			[c, Vector2(u1, v0), tint, sway_top], [a, Vector2(u0, v1), low, sway_low],
			[c, Vector2(u1, v0), tint, sway_top], [d, Vector2(u0, v0), tint, sway_top]]:
		v.append(corner[0])
		t.append(corner[1])
		k.append(corner[2])
		e.append(clampi(roundi(haze * 255.0), 0, 255))
		e.append(clampi(roundi(lit * 255.0), 0, 255))
		e.append(clampi(roundi(sway * float(corner[3]) * 2.0 * 255.0), 0, 255))
		e.append(layer)
	if moves(band):
		var m := _moves[band]
		for corner in 6:
			m.append_array([motion.x, motion.y, motion.z, motion.w, wobble.x, wobble.y, wobble.z, wobble.w])


## A cut-out from the atlas standing upright, facing the camera: `rect` in
## metres (x, y of its bottom left corner; y up) at depth z. `part`: the
## share of the picture shown (x, y, w, h in 0..1, y down), for pieces of
## strips. `turn`: radians about its middle. `flip`: mirrored.
func sprite(name: String, rect: Rect2, z: float, band := -1, flip := false, turn := 0.0,
		part := Rect2(0.0, 0.0, 1.0, 1.0), sway_top := 0.0, sway_low := 0.0, shade_low := 1.0) -> void:
	var r: Rect2 = PfAtlas.uv(name)
	var uv := Rect2(r.position + part.position * r.size, part.size * r.size)
	if name == "white":
		uv = Rect2(r.get_center(), Vector2.ZERO) # plain colour: one point of it
	if flip:
		uv = Rect2(uv.end.x, uv.position.y, -uv.size.x, uv.size.y)
	var a := Vector3(rect.position.x, rect.position.y, z)
	var b := Vector3(rect.end.x, rect.position.y, z)
	var c := Vector3(rect.end.x, rect.end.y, z)
	var d := Vector3(rect.position.x, rect.end.y, z)
	if turn != 0.0:
		var mid := Vector3(rect.get_center().x, rect.get_center().y, z)
		var basis := Basis(Vector3.BACK, turn)
		a = mid + basis * (a - mid)
		b = mid + basis * (b - mid)
		c = mid + basis * (c - mid)
		d = mid + basis * (d - mid)
	quad(band if band >= 0 else band_at(z), a, b, c, d, uv, -1, sway_top, sway_low, shade_low)


## A cut-out standing on `foot` (the middle of its bottom edge), `height` m
## tall, as wide as its picture makes it. Returns its width.
func stand(name: String, foot: Vector2, height: float, z: float, band := -1, flip := false,
		sway_top := 0.0) -> float:
	var width := height * PfAtlas.aspect(name)
	sprite(name, Rect2(foot.x - width * 0.5, foot.y, width, height), z, band, flip, 0.0,
		Rect2(0.0, 0.0, 1.0, 1.0), sway_top)
	return width


## A strip that repeats sideways (a beam, a grass edge) from x0 to x1 with
## its top at `top`, `height` m tall. The picture's ends are kept for the
## ends of the run when `ends` is true; the middle repeats.
func strip(name: String, x0: float, x1: float, top: float, height: float, z: float, band := -1,
		ends := true, sway_top := 0.0, shade_low := 1.0) -> void:
	var period := height * PfAtlas.aspect(name)
	var cap := 0.14 if ends else 0.0 ## share of the picture that is an end
	var cap_m := period * cap
	var length := x1 - x0
	if ends and length < cap_m * 2.0 + 0.2:
		# Too short for both ends and a middle: the whole picture, squeezed.
		sprite(name, Rect2(x0, top - height, length, height), z, band, false, 0.0, Rect2(0, 0, 1, 1),
			sway_top, 0.0, shade_low)
		return
	if ends:
		sprite(name, Rect2(x0, top - height, cap_m, height), z, band, false, 0.0, Rect2(0.0, 0.0, cap, 1.0),
			sway_top, 0.0, shade_low)
		sprite(name, Rect2(x1 - cap_m, top - height, cap_m, height), z, band, false, 0.0,
			Rect2(1.0 - cap, 0.0, cap, 1.0), sway_top, 0.0, shade_low)
	var x := x0 + cap_m
	var end := x1 - cap_m
	var body := period * (1.0 - 2.0 * 0.14)
	var flip := false
	while x < end - 0.001:
		var w := minf(body, end - x)
		var share := w / body
		# Every other piece is mirrored, so the joins meet themselves.
		var part := Rect2(0.14, 0.0, 0.72 * share, 1.0)
		if flip:
			part = Rect2(0.14 + 0.72 * share, 0.0, -0.72 * share, 1.0)
		sprite(name, Rect2(x, top - height, w, height), z, band, false, 0.0, part, sway_top, 0.0, shade_low)
		x += w
		flip = not flip


## A strip that repeats up and down (a ladder, a chain, a post) from y0 to
## y1, `width` m wide, centred on x. The picture's top is at the top.
## `from`, `span`: the share of the picture (from its top) that repeats.
func column(name: String, x: float, y0: float, y1: float, width: float, z: float, band := -1,
		sway_low := 0.0, from := 0.1, span := 0.8) -> void:
	var period := width / PfAtlas.aspect(name)
	var y := y1
	var flip := false
	var total := maxf(y1 - y0, 0.01)
	while y > y0 + 0.001:
		var h := minf(period * span, y - y0)
		var share := h / period
		var part := Rect2(0.0, from, 1.0, share)
		if flip:
			part = Rect2(0.0, from + share, 1.0, -share)
		# Hanging things swing more the further down they are.
		var top_k := (y1 - y) / total
		var low_k := (y1 - (y - h)) / total
		sway = sway_low
		sprite(name, Rect2(x - width * 0.5, y - h, width, h), z, band, false, 0.0, part, top_k, low_k)
		y -= h
		flip = not flip
	sway = 0.0


## A surface that repeats, on any flat quad: corners as in quad(); the
## texture lies along `u_axis` and `v_axis` (metres to uv), `size` m a tile.
func surface(layer: String, a: Vector3, b: Vector3, c: Vector3, d: Vector3, shade_low := 1.0,
		depth_uv := false, turned := false) -> void:
	var info: Array = PfAtlas.TILES[layer]
	var size: float = info[1]
	var uv_a := _tile_uv(a, depth_uv) / size
	var uv_b := _tile_uv(b, depth_uv) / size
	var uv_c := _tile_uv(c, depth_uv) / size
	var uv_d := _tile_uv(d, depth_uv) / size
	if turned:
		uv_a = Vector2(uv_a.y, uv_a.x)
		uv_b = Vector2(uv_b.y, uv_b.x)
		uv_c = Vector2(uv_c.y, uv_c.x)
		uv_d = Vector2(uv_d.y, uv_d.x)
	var v := _verts[TILES]
	var t := _uvs[TILES]
	var k := _cols[TILES]
	var e := _extras[TILES]
	var low := Color(tint.r * shade_low, tint.g * shade_low, tint.b * shade_low, 1.0)
	for corner: Array in [[a, uv_a, low], [b, uv_b, low], [c, uv_c, tint], [a, uv_a, low], [c, uv_c, tint], [d, uv_d, tint]]:
		v.append(corner[0])
		t.append(corner[1])
		k.append(corner[2])
		e.append(clampi(roundi(haze * 255.0), 0, 255))
		e.append(clampi(roundi(lit * 255.0), 0, 255))
		e.append(0)
		e.append(info[0])


## Where a point lies on a repeating surface: upright faces by x and y,
## faces lying down or seen end-on by x (or y) and depth.
func _tile_uv(p: Vector3, depth_uv: bool) -> Vector2:
	if depth_uv:
		return Vector2(p.x + p.y, -p.z)
	return Vector2(p.x, -p.y)


## Where cell (cx, cy) of the level lies in its theme's own painting
## (PfLevels, written by tools/make_pf_levels.py), or -1 if it has no paint.
static func level_slot(theme: String, cx: int, cy: int) -> int:
	var col := cx + PfLevels.MARGIN
	var row := PfLevels.ROWS - PfLevels.BELOW - 1 - cy
	if col < 0 or col >= PfLevels.COLS or row < 0 or row >= PfLevels.ROWS or not PfLevels.SLOTS.has(theme):
		return -1
	return PfLevels.SLOTS[theme][row * PfLevels.COLS + col]


## The piece of the level's painting that belongs to cell (cx, cy), at depth
## z. False if there is no paint there.
func level_cell(theme: String, cx: int, cy: int, z: float) -> bool:
	var slot := level_slot(theme, cx, cy)
	if slot < 0:
		return false
	var tall: float = PfLevels.TALL[theme]
	var x := float((slot % PfLevels.ACROSS) * PfLevels.CELL + 1)
	var y := float((slot / PfLevels.ACROSS) * PfLevels.CELL + 1)
	quad(LEVEL, Vector3(cx, cy, z), Vector3(cx + 1, cy, z), Vector3(cx + 1, cy + 1, z), Vector3(cx, cy + 1, z),
		Rect2(x / 2048.0, y / tall, PfLevels.PX / 2048.0, PfLevels.PX / tall), 0)
	return true


## A wall facing the camera, from (x0, y0) to (x1, y1) at depth z.
func wall(layer: String, x0: float, y0: float, x1: float, y1: float, z: float, shade_low := 1.0) -> void:
	surface(layer, Vector3(x0, y0, z), Vector3(x1, y0, z), Vector3(x1, y1, z), Vector3(x0, y1, z), shade_low)


## A floor (or the underside of something) at height y, from depth z0
## (near) to z1 (far). `turned`: the texture a quarter round (boards
## running away from the camera).
func ground(layer: String, x0: float, x1: float, y: float, z0: float, z1: float, shade_far := 1.0,
		turned := false) -> void:
	var keep := tint
	var far := Color(tint.r * shade_far, tint.g * shade_far, tint.b * shade_far, 1.0)
	tint = far
	surface(layer, Vector3(x0, y, z0), Vector3(x1, y, z0), Vector3(x1, y, z1), Vector3(x0, y, z1),
		1.0 / maxf(shade_far, 0.01), true, turned)
	tint = keep


## The end of a wall, seen from the side: at x, from y0 to y1, depth z0 to z1.
func side(layer: String, x: float, y0: float, y1: float, z0: float, z1: float) -> void:
	surface(layer, Vector3(x, y0, z0), Vector3(x, y0, z1), Vector3(x, y1, z1), Vector3(x, y1, z0), 1.0, true)


## A fire's light on the level, for the light map: everything painted
## within `radius` m of `at` is warmed by it.
func light(at: Vector2, radius: float, strength := 1.0, colour := Color.WHITE) -> void:
	_lights.append([at, radius, colour, strength])


const MAP_SCALE := 2 ## light map pixels a metre

## The light map: rgb is the light of the fires, alpha is 1 where someone
## can stand, walk, jump or climb (the foreground keeps clear of it).
func bake(level: PlatformLevel) -> ImageTexture:
	var w := level.width * MAP_SCALE
	var h := level.height * MAP_SCALE
	var data := PackedByteArray()
	data.resize(w * h * 4)
	_bake_lights(data, w, h)
	_bake_open(data, level, w, h)
	return ImageTexture.create_from_image(Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, data))


## The fires' light, into the rgb of the light map's `data` (w x h pixels).
func _bake_lights(data: PackedByteArray, w: int, h: int) -> void:
	var acc := PackedFloat32Array()
	acc.resize(w * h * 3)
	for l in _lights:
		var at: Vector2 = l[0]
		var radius: float = l[1]
		var colour: Color = l[2]
		var strength: float = l[3]
		var x0 := maxi(floori((at.x - radius) * MAP_SCALE), 0)
		var x1 := mini(ceili((at.x + radius) * MAP_SCALE), w - 1)
		var y0 := maxi(floori((at.y - radius) * MAP_SCALE), 0)
		var y1 := mini(ceili((at.y + radius) * MAP_SCALE), h - 1)
		for py in range(y0, y1 + 1):
			for px in range(x0, x1 + 1):
				var d := Vector2((px + 0.5) / MAP_SCALE - at.x, (py + 0.5) / MAP_SCALE - at.y).length() / radius
				if d >= 1.0:
					continue
				var f := (1.0 - d * d)
				f = f * f * strength
				var i := ((h - 1 - py) * w + px) * 3
				acc[i] += colour.r * f
				acc[i + 1] += colour.g * f
				acc[i + 2] += colour.b * f
	for i in w * h:
		data[i * 4] = mini(int(acc[i * 3] * 255.0), 255)
		data[i * 4 + 1] = mini(int(acc[i * 3 + 1] * 255.0), 255)
		data[i * 4 + 2] = mini(int(acc[i * 3 + 2] * 255.0), 255)


## Where someone can be, into the alpha of the light map's `data`.
func _bake_open(data: PackedByteArray, level: PlatformLevel, w: int, h: int) -> void:
	# Where someone can be: free cells with something to stand on at most
	# four cells below, here or up to three columns to either side (a jump
	# across a gap); ladders and ropes.
	var lw := level.width
	var lh := level.height
	var near := PackedByteArray() # something to stand on at most four cells below
	near.resize(lw * lh)
	for cx in lw:
		var last := -99
		for cy in lh:
			if cy - last <= 4:
				near[cx * lh + cy] = 1
			var c := level.at(cx, cy)
			if c == "#" or c == "B" or c == "=" or c == "H" or c == "C" or c == "D" or c == "E":
				last = cy
	for cy in lh:
		for cx in lw:
			var c := level.at(cx, cy)
			var open := c == "H" or c == "|"
			if not open and c != "#" and c != "B":
				for dx in range(maxi(cx - 3, 0), mini(cx + 4, lw)):
					if near[dx * lh + cy] == 1:
						open = true
						break
			if open:
				for py in MAP_SCALE:
					for px in MAP_SCALE:
						data[((h - 1 - (cy * MAP_SCALE + py)) * w + cx * MAP_SCALE + px) * 4 + 3] = 255


## Solid paint appearing (SHOWN in the shaders): through the pattern of pixels
## the track fades by (TrackArt.FADE_FRAGMENT), on the other half of them.
const SHOWN_SOLID := """if (pf_shown < 0.999) {
		float shown_n = fract(52.9829189 * fract(dot(floor(FRAGCOORD.xy), vec2(0.06711056, 0.00583715))));
		if (1.0 - shown_n >= pf_shown) {
			discard;
		}
	}"""

static var _requested := {} ## paintings being read on another thread (request)
## True while a section is finished in one go: paintings still being read are waited for.
static var blocking := false


## Starts reading the theme's paintings on another thread, so commit_jobs()
## need not wait for the disk.
static func request(look: Dictionary) -> void:
	for path: String in [look.backdrop, look.get("level", ""), "res://textures/pf/pf_tiles.png",
			"res://textures/pf/pf_atlas.png"]:
		if path != "" and not _textures.has(path) and not _requested.has(path) 				and not ResourceLoader.has_cached(path):
			if ResourceLoader.load_threaded_request(path) == OK:
				_requested[path] = true


## The painting at `path`, or null while it is still being read.
static func _painting(path: String) -> Texture:
	if _textures.has(path):
		return _textures[path]
	if _requested.has(path):
		if not blocking and ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return null
		_requested.erase(path)
		return ResourceLoader.load_threaded_get(path)
	return load(path)


## Builds the meshes under `root`. `look`: ambient, haze, fire (colours),
## fire_gain, backdrop (a texture path, or "").
func commit(root: Node3D, level: PlatformLevel, look: Dictionary) -> void:
	for job in commit_jobs(root, level, look):
		while not job.call():
			pass


## The same in small jobs (see PlatformArt.build_jobs): the light map, then
## a band each. A band's job returns false while its painting is being read.
func commit_jobs(root: Node3D, level: PlatformLevel, look: Dictionary) -> Array[Callable]:
	var jobs: Array[Callable] = []
	var shared := {}
	var w := level.width * MAP_SCALE
	var h := level.height * MAP_SCALE
	var data := PackedByteArray()
	data.resize(w * h * 4)
	jobs.append(func() -> bool:
		_bake_lights(data, w, h)
		return true)
	jobs.append(func() -> bool:
		_bake_open(data, level, w, h)
		shared["map"] = ImageTexture.create_from_image(Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, data))
		return true)
	for band in BANDS:
		jobs.append(func() -> bool: return _commit_band(root, band, shared.map, look))
	return jobs


func _commit_band(root: Node3D, band: int, map: ImageTexture, look: Dictionary) -> bool:
	if _verts[band].is_empty():
		return true
	var paint: Texture
	if band == BACKDROP:
		paint = _painting(look.backdrop)
	elif band == LEVEL:
		paint = _painting(look.level)
	else:
		# (Kept between sections: loading them again would be a hitch.)
		var path := "res://textures/pf/pf_tiles.png" if band == TILES else "res://textures/pf/pf_atlas.png"
		paint = _painting(path)
		if paint != null:
			_textures[path] = paint
	if paint == null:
		return false
	if band >= BACK:
		_sort(band)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _verts[band]
	arrays[Mesh.ARRAY_TEX_UV] = _uvs[band]
	arrays[Mesh.ARRAY_COLOR] = _cols[band]
	arrays[Mesh.ARRAY_CUSTOM0] = _extras[band]
	var format := Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
	if moves(band):
		var m := _moves[band]
		var one := PackedFloat32Array()
		var two := PackedFloat32Array()
		one.resize(m.size() / 2)
		two.resize(m.size() / 2)
		for i in m.size() / 8:
			for c in 4:
				one[i * 4 + c] = m[i * 8 + c]
				two[i * 4 + c] = m[i * 8 + 4 + c]
		arrays[Mesh.ARRAY_CUSTOM1] = one
		arrays[Mesh.ARRAY_CUSTOM2] = two
		format |= (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT) \
			| (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM2_SHIFT)
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, format)
	var m := ShaderMaterial.new()
	m.shader = _shader(band)
	m.render_priority = [0, 0, 0, -4, -3, -2, -1, 2][band]
	m.set_shader_parameter("paint", paint)
	m.set_shader_parameter("light_map", map)
	m.set_shader_parameter("level_size", level_size)
	m.set_shader_parameter("ambient", look.paint_ambient)
	m.set_shader_parameter("haze", look.haze)
	m.set_shader_parameter("fire", look.fire)
	m.set_shader_parameter("fire_gain", look.glow_gain if band == FIRE or band == FIRE_BACK else look.fire_gain)
	var node := MeshInstance3D.new()
	node.name = "Paint%d" % band
	node.mesh = mesh
	node.material_override = m
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.extra_cull_margin = 2.0
	root.add_child(node)
	return true


## Puts a band's quads in order, furthest first (as added, at the same
## depth), so they can be drawn over each other without a depth buffer.
func _sort(band: int) -> void:
	var v := _verts[band]
	var count := v.size() / 6
	var order: Array[Vector2] = []
	for i in count:
		order.append(Vector2((v[i * 6].z + v[i * 6 + 2].z) * 0.5, i))
	order.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x if a.x != b.x else a.y < b.y)
	var nv := PackedVector3Array()
	var nt := PackedVector2Array()
	var nk := PackedColorArray()
	var ne := PackedByteArray()
	var m := _moves[band]
	var nm := PackedFloat32Array()
	nm.resize(m.size())
	var moving := not m.is_empty()
	nv.resize(v.size())
	nt.resize(v.size())
	nk.resize(v.size())
	ne.resize(v.size() * 4)
	var t := _uvs[band]
	var k := _cols[band]
	var e := _extras[band]
	for n in count:
		var i := int(order[n].y)
		for j in 6:
			nv[n * 6 + j] = v[i * 6 + j]
			nt[n * 6 + j] = t[i * 6 + j]
			nk[n * 6 + j] = k[i * 6 + j]
			for c in 4:
				ne[(n * 6 + j) * 4 + c] = e[(i * 6 + j) * 4 + c]
			if moving:
				for c in 8:
					nm[(n * 6 + j) * 8 + c] = m[(i * 6 + j) * 8 + c]
	_verts[band] = nv
	_uvs[band] = nt
	_cols[band] = nk
	_extras[band] = ne
	if moving:
		_moves[band] = nm


static func _shader(band: int) -> Shader:
	if not _shaders.has(band):
		var code := PAINT
		var modes := "cull_disabled"
		var sampler := "sampler2D"
		var filter := "filter_linear_mipmap, repeat_disable"
		var sample := "texture(paint, UV)"
		var alpha := "ALPHA = t.a * COLOR.a * pf_shown;"
		var shown := ""
		var moving := ""
		match band:
			TILES:
				sampler = "sampler2DArray"
				filter = "filter_linear_mipmap_anisotropic, repeat_enable"
				sample = "texture(paint, vec3(UV, floor(extra.w * 255.0 + 0.5)))"
				alpha = ""
				shown = SHOWN_SOLID
			BACKDROP:
				filter = "filter_linear, repeat_enable"
				alpha = ""
				shown = SHOWN_SOLID
			LEVEL:
				filter = "filter_linear, repeat_disable"
				alpha = "if (t.a < 0.5) { discard; }"
				shown = SHOWN_SOLID
			BACK, PLAY:
				modes += ", blend_mix, depth_draw_never"
				moving = MOVE
				alpha = "ALPHA = t.a * COLOR.a * pf_shown * fade;"
			FIRE_BACK, FIRE:
				code = LIGHT
				modes += ", blend_add, depth_draw_never"
				moving = MOVE
			FRONT:
				code = FRONT_PAINT
				modes += ", blend_mix, depth_draw_never"
		var shader := Shader.new()
		shader.code = code.replace("MODES", modes).replace("SAMPLER", sampler).replace("FILTER", filter) \
				.replace("SAMPLE", sample).replace("ALPHA_OUT", alpha).replace("SHOWN", shown).replace("MOVING", moving)
		_shaders[band] = shader
	return _shaders[band]
