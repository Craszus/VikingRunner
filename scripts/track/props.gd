class_name Props
## Obstacle models made in Blender (tools/blender/make_props.py). Each model is
## one mesh with one surface, shared by every copy, and all of them are drawn
## with one material: the painted atlas textures/props_atlas.png, lit like the
## hero, with a dark inverted-hull outline.

const OUTLINE := Color(0.18, 0.1, 0.06)
const OUTLINE_WIDTH := 0.025
const PROP_OUTLINE_WIDTH := 0.016

## The atlas times twice the vertex colour (0.5 leaves the paint as it is; the
## models carry painted light there). One soft toon step, some light of its
## own so the side towards the player holds its colours (the sun is ahead of
## the runner), and a warm rim on the edges the sun catches.
const PROP_SHADER := """
shader_type spatial;
uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float fill = 0.16;
uniform float rim = 0.45;
uniform float lift = 1.0;
//FADE_UNIFORMS
void vertex() {
	//FADE_VERTEX
}

void fragment() {
	//FADE_FRAGMENT
	vec3 c = texture(atlas, UV).rgb * COLOR.rgb * 2.0 * lift;
	ALBEDO = c;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	EMISSION = c * fill;
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	float lit = smoothstep(-0.1, 0.25, ndl);
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0) * smoothstep(-0.5, 0.2, ndl);
	DIFFUSE_LIGHT += (lit + edge * rim) * ATTENUATION * LIGHT_COLOR / PI;
}
"""

## The props' dark outline: the hull, grown and seen from inside. A shader
## of its own, so it fades with the prop (TrackArt: fading).
const PROP_OUTLINE_SHADER := """
shader_type spatial;
render_mode unshaded, cull_front;
uniform vec3 colour : source_color;
uniform float grow = 0.016;
//FADE_UNIFORMS
void vertex() {
	//FADE_VERTEX
	VERTEX += NORMAL * grow;
}
void fragment() {
	//FADE_FRAGMENT
	ALBEDO = colour;
}
"""

static var _meshes := {}
static var _prop_material: ShaderMaterial
static var _outline: StandardMaterial3D


## A copy of models/props/<name>.glb; null if it is missing.
static func model(name: String) -> MeshInstance3D:
	if not _meshes.has(name):
		_meshes[name] = _load(name)
	var mesh: Mesh = _meshes[name]
	if mesh == null:
		return null
	var node := MeshInstance3D.new()
	node.mesh = mesh
	return node


static func _load(name: String) -> Mesh:
	var path := "res://models/props/%s.glb" % name
	if not ResourceLoader.exists(path):
		return null
	var scene: Node = (load(path) as PackedScene).instantiate()
	# Each part keeps where it sat in Blender: its node transform is baked in,
	# so the model stands centred on the lane with its base on the planks.
	# UVs and vertex colours are kept; the material is the shared one.
	var mesh := ArrayMesh.new()
	for found: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		var source := found.mesh
		var xf := Transform3D.IDENTITY
		var node: Node = found
		while node != null and node != scene:
			if node is Node3D:
				xf = (node as Node3D).transform * xf
			node = node.get_parent()
		for i in source.get_surface_count():
			var arrays := source.surface_get_arrays(i)
			arrays[Mesh.ARRAY_VERTEX] = xf * (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array)
			var normals: Variant = arrays[Mesh.ARRAY_NORMAL]
			if normals is PackedVector3Array:
				var turn := xf.basis.inverse().transposed()
				var turned := PackedVector3Array()
				turned.resize(normals.size())
				for n in normals.size():
					turned[n] = (turn * normals[n]).normalized()
				arrays[Mesh.ARRAY_NORMAL] = turned
			arrays[Mesh.ARRAY_TANGENT] = null
			if arrays[Mesh.ARRAY_COLOR] == null:
				# No painted light in the model: leave the paint as it is.
				var plain := PackedColorArray()
				plain.resize((arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size())
				plain.fill(Color(0.5, 0.5, 0.5))
				arrays[Mesh.ARRAY_COLOR] = plain
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			mesh.surface_set_material(mesh.get_surface_count() - 1, prop_material())
	scene.free()
	return mesh


## The one material of every prop: the atlas, with the outline drawn behind.
static func prop_material() -> ShaderMaterial:
	if _prop_material == null:
		var shader := Shader.new()
		shader.code = TrackArt.with_fade(PROP_SHADER)
		_prop_material = ShaderMaterial.new()
		_prop_material.shader = shader
		_prop_material.set_shader_parameter("atlas", load("res://textures/props_atlas.png"))
		var outline := ShaderMaterial.new()
		outline.shader = Shader.new()
		outline.shader.code = TrackArt.with_fade(PROP_OUTLINE_SHADER)
		outline.set_shader_parameter("colour", OUTLINE)
		outline.set_shader_parameter("grow", PROP_OUTLINE_WIDTH)
		_prop_material.next_pass = outline
	return _prop_material


static func _outline_material() -> StandardMaterial3D:
	if _outline == null:
		_outline = StandardMaterial3D.new()
		_outline.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_outline.albedo_color = OUTLINE
		_outline.cull_mode = BaseMaterial3D.CULL_FRONT
		_outline.grow = true
		_outline.grow_amount = OUTLINE_WIDTH
	return _outline


static var _road: Array[StandardMaterial3D] = []

## Planks across the road (textures/road_planks.png covers 3 m by 2 m).
static func road(two_sided: bool) -> StandardMaterial3D:
	if _road.is_empty():
		for both: bool in [false, true]:
			var m: StandardMaterial3D = Shapes.material(Color.WHITE).duplicate()
			m.albedo_texture = load("res://textures/road_planks.png")
			m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			m.rim_enabled = false
			if both:
				m.cull_mode = BaseMaterial3D.CULL_DISABLED
			_road.append(m)
	return _road[1 if two_sided else 0]


## Gives a model from ComfyUI/Blender the toon look and outline, keeping its
## own textures.
static func dress(root: Node) -> void:
	for node: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		for i in node.mesh.get_surface_count():
			var source := node.mesh.surface_get_material(i) as StandardMaterial3D
			if source == null:
				continue
			var m: StandardMaterial3D = source.duplicate()
			m.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
			m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
			m.metallic = 0.0
			m.roughness = 1.0
			m.normal_enabled = false
			m.rim_enabled = true
			m.rim = 0.3
			m.rim_tint = 0.6
			m.next_pass = _outline_material()
			node.set_surface_override_material(i, m)


## The hero's own look: one soft toon step, a little light of his own so the
## painted colours hold in the shade (the runner shows his back, away from the
## sun), and a warm rim where the low sun catches his edges.
const HERO_OUTLINE_WIDTH := 0.013
const HERO_SHADER := """
shader_type spatial;
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic;
uniform float fill = 0.2;
uniform float rim = 0.55;
uniform float lift = 1.08;

void fragment() {
	vec3 c = texture(albedo_tex, UV).rgb * lift;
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

static var _hero_shader: Shader
static var _hero_outline: StandardMaterial3D


## Gives the hero (the viking) his shading, keeping the model's own texture.
static func dress_hero(root: Node) -> void:
	if _hero_shader == null:
		_hero_shader = Shader.new()
		_hero_shader.code = HERO_SHADER
		_hero_outline = _outline_material().duplicate()
		_hero_outline.grow_amount = HERO_OUTLINE_WIDTH
	for node: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		for i in node.mesh.get_surface_count():
			var source := node.mesh.surface_get_material(i) as StandardMaterial3D
			if source == null:
				continue
			var m := ShaderMaterial.new()
			m.shader = _hero_shader
			m.set_shader_parameter("albedo_tex", source.albedo_texture)
			m.next_pass = _hero_outline
			node.set_surface_override_material(i, m)


## A character model (models/characters/<name>.glb) with its animations
## looping, or null if there is none.
static func character(name: String) -> Node3D:
	var path := "res://models/characters/%s.glb" % name
	if not ResourceLoader.exists(path):
		return null
	var model: Node3D = (load(path) as PackedScene).instantiate()
	if name == "viking":
		dress_hero(model)
	else:
		dress(model)
	for anim: AnimationPlayer in model.find_children("*", "AnimationPlayer", true, false):
		for loop: String in ["run", "idle", "slide", "walk", "climb", "crouch", "crouch_walk", "fall", "wall_slide", "push"]:
			if anim.has_animation(loop):
				anim.get_animation(loop).loop_mode = Animation.LOOP_LINEAR
	return model
