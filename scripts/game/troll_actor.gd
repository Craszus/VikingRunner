class_name TrollActor
extends Node3D
## The troll's figure: the big one that chases you, or one of the small ones
## that now and then tag along (TrollGags). Both are meshes of
## models/characters/troll.glb (tools/blender/troll_build.py) on the same
## skeleton, with the same texture and one material between them all: a
## small troll's own colour is a per-instance tint. The figure stands with
## its feet at the node's origin and looks along -z, the way you run.
##
## Its animations are moved on by hand (advance), so they stand still with
## the run (pause, the count-down) and play in the tests' own ticks.

const PATH := "res://models/characters/troll.glb"
## Animations that repeat (tools/blender/troll_anim.py).
const LOOPS: Array[String] = ["run", "gloat", "scurry", "taunt", "dizzy"]
const OUTLINE_WIDTH := 0.022

## After Props.HERO_SHADER: one soft toon step, some light of its own so the
## paint holds in the shade (the runner sees its back, away from the sun) and
## a warm rim where the low sun catches its edges.
const SHADER := """
shader_type spatial;
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic;
uniform float fill = 0.24;
uniform float rim = 0.6;
uniform float lift = 1.12;
instance uniform vec3 tint = vec3(1.0);

void fragment() {
	vec3 c = texture(albedo_tex, UV).rgb * lift * tint;
	ALBEDO = c;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	EMISSION = c * fill;
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	float lit = smoothstep(-0.12, 0.3, ndl);
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0) * smoothstep(-0.5, 0.2, ndl);
	DIFFUSE_LIGHT += (lit + edge * rim) * ATTENUATION * LIGHT_COLOR / PI;
}
"""

static var _material: ShaderMaterial

var anim: AnimationPlayer
var mesh: MeshInstance3D
var playing := "" ## the animation now
var small := false
var _was := 0.0 ## where in the animation the last tick left it, 0..1
var _then := "" ## what follows the animation now, once it has run out


## The figure, or null if the model is missing.
static func make(small_one := false, tint := Color.WHITE) -> TrollActor:
	if not ResourceLoader.exists(PATH):
		return null
	var scene := load(PATH) as PackedScene
	if scene == null:
		return null
	var actor := TrollActor.new()
	actor.small = small_one
	var model: Node3D = scene.instantiate()
	model.rotation.y = PI # (the model looks along +z)
	actor.add_child(model)
	var want := "troll_small" if small_one else "troll"
	for node: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if node.name != want:
			node.get_parent().remove_child(node)
			node.free()
			continue
		actor.mesh = node
		var source := node.mesh.surface_get_material(0) as BaseMaterial3D
		node.set_surface_override_material(0, _shared(source.albedo_texture if source != null else null))
		# The poses reach far outside the rest pose's bounds (a dive, a tumble).
		node.extra_cull_margin = 3.0
		node.set_instance_shader_parameter(&"tint", Vector3(tint.r, tint.g, tint.b))
	actor.anim = model.find_children("*", "AnimationPlayer", true, false).front()
	if actor.anim != null:
		actor.anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		for loop in LOOPS:
			if actor.anim.has_animation(loop):
				actor.anim.get_animation(loop).loop_mode = Animation.LOOP_LINEAR
	return actor


static func _shared(texture: Texture2D) -> ShaderMaterial:
	if _material == null:
		var shader := Shader.new()
		shader.code = SHADER
		_material = ShaderMaterial.new()
		_material.shader = shader
		_material.set_shader_parameter("albedo_tex", texture)
		var outline := StandardMaterial3D.new()
		outline.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		outline.albedo_color = Props.OUTLINE
		outline.cull_mode = BaseMaterial3D.CULL_FRONT
		outline.grow = true
		outline.grow_amount = OUTLINE_WIDTH
		_material.next_pass = outline
	return _material


## Plays `name` (from its start, unless it is playing already), blended in
## over `blend` s; `then` follows it when it has run out (a loop, mostly).
func play(name: String, blend := 0.15, speed := 1.0, then := "") -> void:
	_then = then
	if anim == null or not anim.has_animation(name):
		playing = name
		return
	anim.speed_scale = speed
	if playing == name and anim.is_playing():
		return
	playing = name
	_was = 0.0
	anim.play(name, blend)


## Moves the animation on by `delta` s. Returns how many footfalls this
## tick had (a looping gait puts a foot down at its start and half-way).
func advance(delta: float) -> int:
	if anim == null or delta <= 0.0 or playing == "" or not anim.has_animation(playing):
		return 0
	anim.advance(delta)
	if not anim.is_playing() and _then != "":
		var next := _then
		play(next, 0.2)
		return 0
	var length := anim.current_animation_length
	var at := anim.current_animation_position / length if length > 0.0 else 0.0
	var steps := 0
	if playing == "run" or playing == "scurry" or playing == "taunt" or playing == "roar" or playing == "swipe":
		# (roar and swipe are three and two strides long)
		var strides := 3.0 if playing == "roar" else (2.0 if playing == "swipe" else 1.0)
		var a := fposmod(_was * strides, 1.0)
		var b := fposmod(at * strides, 1.0)
		if b < a or (a < 0.5 and b >= 0.5):
			steps = 1
	_was = at
	return steps


## True once a one-shot animation has run out.
func done() -> bool:
	return anim == null or not anim.is_playing()


## How far through the animation now, 0..1.
func progress() -> float:
	if anim == null or not anim.is_playing() or anim.current_animation_length <= 0.0:
		return 1.0
	return anim.current_animation_position / anim.current_animation_length
