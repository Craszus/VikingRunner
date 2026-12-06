class_name PlatformArt
## Art for the 2D platformer: 3D boxes, cylinders and cones staged in flat
## layers like 2D art, in warm Nordic colours, with dark outlines on
## everything you touch so the silhouettes read clearly.

const OUTLINE := Color(0.12, 0.07, 0.04)

## Per theme: ground (side, top), beam, plank, back wall (or none), sky,
## ambient light and its strength, sun strength.
const THEMES := {
	"longhouse": {
		"side": Color(0.42, 0.27, 0.15), "top": Color(0.56, 0.38, 0.2), "beam": Color(0.33, 0.2, 0.1),
		"plank": Color(0.7, 0.5, 0.28), "wall": Color(0.5, 0.34, 0.21),
		"sky": Color(0.1, 0.06, 0.04), "ambient": Color(1.0, 0.8, 0.6), "ambient_energy": 0.7, "sun": 0.35,
	},
	"roofs": {
		"side": Color(0.45, 0.31, 0.19), "top": Color(0.42, 0.58, 0.26), "beam": Color(0.35, 0.22, 0.12),
		"plank": Color(0.62, 0.43, 0.24), "wall": null,
		"sky": Color(0.98, 0.7, 0.5), "ambient": Color(1.0, 0.8, 0.65), "ambient_energy": 0.65, "sun": 0.75,
	},
	"fjord": {
		"side": Color(0.46, 0.48, 0.52), "top": Color(0.36, 0.55, 0.3), "beam": Color(0.38, 0.25, 0.14),
		"plank": Color(0.6, 0.42, 0.24), "wall": null,
		"sky": Color(0.62, 0.78, 0.92), "ambient": Color(0.9, 0.95, 1.0), "ambient_energy": 0.6, "sun": 0.8,
	},
}


static func box(size: Vector3, color: Color, at: Vector3, outline := false) -> MeshInstance3D:
	var node := Shapes.sized_box(size, color, Transform3D(Basis(), at))
	if outline:
		add_outline(node, size)
	return node


## A slightly bigger copy drawn inside out in a dark colour: a cartoon outline.
static func add_outline(node: MeshInstance3D, size: Vector3, thickness := 0.05) -> void:
	var line := MeshInstance3D.new()
	line.mesh = node.mesh
	line.material_override = _outline_material()
	var grow := Vector3.ONE + Vector3(2.0 * thickness / maxf(size.x, 0.01),
		2.0 * thickness / maxf(size.y, 0.01), 2.0 * thickness / maxf(size.z, 0.01))
	line.scale = grow
	node.add_child(line)


static var _outline: StandardMaterial3D

static func _outline_material() -> StandardMaterial3D:
	if _outline == null:
		_outline = StandardMaterial3D.new()
		_outline.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_outline.albedo_color = OUTLINE
		_outline.cull_mode = BaseMaterial3D.CULL_FRONT
	return _outline


static func _mesh_node(mesh: Mesh, color: Color) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = Shapes.material(color)
	return node


static func _cone(radius: float, height: float, color: Color) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.0
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 8
	return _mesh_node(mesh, color)


## Everything that does not move: ground, beams, planks, ladders, ropes,
## spikes, the way out, decorations and the background.
static func build_level(root: Node3D, level: PlatformLevel) -> void:
	var t: Dictionary = THEMES[level.theme]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(level.name)
	# Solid cells, merged into runs along each row.
	for cy in level.height:
		var cx := 0
		while cx < level.width:
			var c := level.at(cx, cy)
			if c != "#" and c != "B" and c != "=":
				cx += 1
				continue
			var run := 1
			while cx + run < level.width and level.at(cx + run, cy) == c:
				run += 1
			_run(root, c, cx, cy, run, level, t, rng)
			cx += run
	for cell in level.find("H"):
		_ladder(root, cell)
	for cell in level.find("|"):
		var rope := Shapes.cylinder(0.06, 1.0, Color(0.72, 0.6, 0.38))
		rope.position = Vector3(cell.x + 0.5, cell.y + 0.5, 0.0)
		root.add_child(rope)
		if level.at(cell.x, cell.y + 1) != "|":
			root.add_child(box(Vector3(1.4, 0.2, 0.3), t.beam, Vector3(cell.x + 0.5, cell.y + 1.0, 0.0), true))
	for cell in level.find("^"):
		for i in 3:
			var spike := _cone(0.16, 0.6, Color(0.72, 0.72, 0.75))
			spike.position = Vector3(cell.x + 0.2 + i * 0.3, cell.y + 0.3, 0.0)
			root.add_child(spike)
	_exit(root, level.first("X"))
	for cell in level.find("h"):
		_hearth(root, cell)
	for cell in level.find("s"):
		_shield(root, cell, rng)
	for cell in level.find("t"):
		_torch(root, cell)
	match level.theme:
		"longhouse":
			_longhouse_back(root, level, t, rng)
		"roofs":
			_roofs_back(root, level, rng)
		"fjord":
			_fjord_back(root, level, rng)


static func _run(root: Node3D, c: String, cx: int, cy: int, run: int, level: PlatformLevel,
		t: Dictionary, rng: RandomNumberGenerator) -> void:
	var mid := Vector3(cx + run * 0.5, cy + 0.5, 0.0)
	match c:
		"=":
			root.add_child(box(Vector3(run, 0.22, 1.2), t.plank, Vector3(mid.x, cy + 0.89, 0.0), true))
			for i in run + 1:
				root.add_child(box(Vector3(0.14, 0.7, 0.14), t.beam, Vector3(cx + i, cy + 0.45, -0.45)))
		"B":
			root.add_child(box(Vector3(run, 0.8, 1.2), t.beam, mid, true))
		_:
			# Ground: the side colour, a lighter top where it is open above,
			# and a little variation so long runs do not look flat.
			var side: Color = t.side.lerp(t.side.darkened(0.15), rng.randf())
			root.add_child(box(Vector3(run, 1.0, 2.0), side, mid))
			if level.theme == "roofs":
				# House walls: dark seams between the logs.
				for i in run + 1:
					root.add_child(box(Vector3(0.06, 1.0, 0.02), t.beam, Vector3(cx + i, cy + 0.5, 1.01)))
			for i in run:
				if level.at(cx + i, cy + 1) != "#":
					var top: Color = t.top.lerp(t.top.lightened(0.1), rng.randf())
					root.add_child(box(Vector3(1.02, 0.18, 2.06), top, Vector3(cx + i + 0.5, cy + 0.93, 0.0)))


static func _ladder(root: Node3D, cell: Vector2i) -> void:
	var wood := Color(0.55, 0.37, 0.2)
	for x: float in [-0.35, 0.35]:
		root.add_child(box(Vector3(0.1, 1.0, 0.1), wood, Vector3(cell.x + 0.5 + x, cell.y + 0.5, -0.3)))
	for y: float in [0.25, 0.75]:
		root.add_child(box(Vector3(0.7, 0.08, 0.08), wood, Vector3(cell.x + 0.5, cell.y + y, -0.3)))


static func _exit(root: Node3D, cell: Vector2i) -> void:
	var wood := Color(0.36, 0.22, 0.11)
	for x: float in [-0.75, 0.75]:
		root.add_child(box(Vector3(0.25, 2.6, 0.4), wood, Vector3(cell.x + 0.5 + x, cell.y + 1.3, -0.6), true))
	root.add_child(box(Vector3(1.9, 0.3, 0.4), wood, Vector3(cell.x + 0.5, cell.y + 2.7, -0.6), true))
	var light := MeshInstance3D.new()
	light.mesh = BoxMesh.new()
	(light.mesh as BoxMesh).size = Vector3(1.3, 2.5, 0.05)
	light.material_override = Shapes.glow(Color(1.0, 0.85, 0.5), 0.9)
	light.position = Vector3(cell.x + 0.5, cell.y + 1.25, -0.75)
	root.add_child(light)
	var lamp := OmniLight3D.new()
	lamp.light_color = Color(1.0, 0.8, 0.5)
	lamp.omni_range = 5.0
	lamp.light_energy = 1.2
	lamp.position = Vector3(cell.x + 0.5, cell.y + 1.5, 1.0)
	root.add_child(lamp)


static func _hearth(root: Node3D, cell: Vector2i) -> void:
	var stone := Color(0.42, 0.4, 0.38)
	root.add_child(box(Vector3(2.2, 0.35, 1.0), stone, Vector3(cell.x + 0.5, cell.y + 0.18, -0.8), true))
	var fire := Node3D.new()
	fire.position = Vector3(cell.x + 0.5, cell.y + 0.35, -0.8)
	for i in 3:
		var flame := _cone(0.35 - i * 0.08, 0.9 - i * 0.2, Color.WHITE)
		flame.material_override = Shapes.glow([Color(1.0, 0.45, 0.1), Color(1.0, 0.7, 0.2), Color(1.0, 0.92, 0.6)][i], 1.0)
		flame.position = Vector3((i - 1) * 0.15, 0.45 - i * 0.1, i * 0.05)
		fire.add_child(flame)
	root.add_child(fire)
	var lamp := OmniLight3D.new()
	lamp.light_color = Color(1.0, 0.6, 0.3)
	lamp.omni_range = 9.0
	lamp.light_energy = 2.0
	lamp.position = Vector3(cell.x + 0.5, cell.y + 1.2, 1.0)
	lamp.set_script(load("res://scripts/platformer/flicker.gd"))
	root.add_child(lamp)


static func _shield(root: Node3D, cell: Vector2i, rng: RandomNumberGenerator) -> void:
	var colours := [Color(0.75, 0.15, 0.12), Color(0.15, 0.35, 0.7), Color(0.9, 0.75, 0.25), Color(0.2, 0.5, 0.3)]
	var shield := Shapes.cylinder(0.55, 0.08, colours[rng.randi_range(0, colours.size() - 1)])
	shield.rotation.x = PI / 2.0
	shield.position = Vector3(cell.x + 0.5, cell.y + 0.5, -1.3)
	root.add_child(shield)
	var boss := Shapes.cylinder(0.16, 0.12, Color(0.75, 0.72, 0.65))
	boss.rotation.x = PI / 2.0
	boss.position = Vector3(cell.x + 0.5, cell.y + 0.5, -1.24)
	root.add_child(boss)


static func _torch(root: Node3D, cell: Vector2i) -> void:
	root.add_child(box(Vector3(0.12, 0.6, 0.12), Color(0.35, 0.22, 0.1), Vector3(cell.x + 0.5, cell.y + 0.4, -1.2)))
	var flame := _cone(0.15, 0.4, Color.WHITE)
	flame.material_override = Shapes.glow(Color(1.0, 0.7, 0.25), 1.0)
	flame.position = Vector3(cell.x + 0.5, cell.y + 0.9, -1.2)
	root.add_child(flame)
	var lamp := OmniLight3D.new()
	lamp.light_color = Color(1.0, 0.65, 0.35)
	lamp.omni_range = 5.0
	lamp.light_energy = 1.0
	lamp.position = Vector3(cell.x + 0.5, cell.y + 1.0, 0.5)
	lamp.set_script(load("res://scripts/platformer/flicker.gd"))
	root.add_child(lamp)


## Inside the longhouse: a plank wall behind, posts, and roof trusses.
static func _longhouse_back(root: Node3D, level: PlatformLevel, t: Dictionary, rng: RandomNumberGenerator) -> void:
	var w := level.width
	var h := level.height
	root.add_child(box(Vector3(w + 20.0, h + 10.0, 0.2), t.wall, Vector3(w * 0.5, h * 0.5, -1.6)))
	for x in range(0, w + 1, 2):
		var shade: Color = t.wall.darkened(0.1 + rng.randf() * 0.1)
		root.add_child(box(Vector3(0.06, h + 10.0, 0.05), shade, Vector3(x, h * 0.5, -1.48)))
	for x in range(-4, w + 8, 8):
		root.add_child(box(Vector3(0.6, h + 10.0, 0.6), t.beam, Vector3(x, h * 0.5, -1.2), true))
		for s: float in [-1.0, 1.0]:
			var brace := box(Vector3(0.3, 4.0, 0.3), t.beam, Vector3(x + s * 1.3, h - 1.5, -1.25))
			brace.rotation.z = s * 0.7
			root.add_child(brace)
	root.add_child(box(Vector3(w + 20.0, 0.6, 0.6), t.beam, Vector3(w * 0.5, h + 0.2, -1.2), true))


## Over the roofs at dusk: houses and hills behind, the sea, mountains.
static func _roofs_back(root: Node3D, level: PlatformLevel, rng: RandomNumberGenerator) -> void:
	var w := level.width
	var x := -10.0
	while x < w + 20.0:
		var wide := rng.randf_range(6.0, 10.0)
		var tall := rng.randf_range(3.0, 6.0)
		var far := Color(0.55, 0.36, 0.38).lerp(Color(0.62, 0.42, 0.42), rng.randf())
		root.add_child(box(Vector3(wide, tall, 1.0), far, Vector3(x, tall * 0.5 - 1.0, -12.0)))
		var roof := box(Vector3(wide * 0.75, wide * 0.75, 1.0), far.darkened(0.2), Vector3(x, tall - 1.0, -12.2))
		roof.rotation.z = PI / 4.0
		roof.scale.y *= 0.55
		root.add_child(roof)
		x += wide + rng.randf_range(1.0, 4.0)
	_mountains(root, w, -45.0, Color(0.62, 0.48, 0.58), rng)
	_sea(root, w, Color(0.55, 0.55, 0.75))
	_pines(root, w, -20.0, Color(0.32, 0.3, 0.32), rng)


## Along the fjord: pines, the water far below, layered mountains.
static func _fjord_back(root: Node3D, level: PlatformLevel, rng: RandomNumberGenerator) -> void:
	var w := level.width
	_pines(root, w, -8.0, Color(0.16, 0.36, 0.24), rng)
	_pines(root, w, -18.0, Color(0.28, 0.45, 0.42), rng)
	_sea(root, w, Color(0.3, 0.5, 0.7))
	_mountains(root, w, -40.0, Color(0.52, 0.62, 0.75), rng)
	_mountains(root, w, -70.0, Color(0.68, 0.76, 0.86), rng)


static func _mountains(root: Node3D, w: int, z: float, color: Color, rng: RandomNumberGenerator) -> void:
	var x := -40.0
	while x < w + 60.0:
		var size := rng.randf_range(16.0, 30.0)
		var peak := box(Vector3(size, size, 2.0), color.lerp(color.lightened(0.1), rng.randf()), Vector3(x, -size * 0.05, z))
		peak.rotation.z = PI / 4.0
		root.add_child(peak)
		var snow := box(Vector3(size * 0.28, size * 0.28, 2.2), Color(0.95, 0.96, 1.0),
			Vector3(x, size * 0.46, z + 0.05))
		snow.rotation.z = PI / 4.0
		root.add_child(snow)
		x += size * rng.randf_range(0.6, 0.9)


static func _sea(root: Node3D, w: int, color: Color) -> void:
	root.add_child(box(Vector3(w + 200.0, 1.0, 40.0), color, Vector3(w * 0.5, -6.0, -40.0)))


static func _pines(root: Node3D, w: int, z: float, color: Color, rng: RandomNumberGenerator) -> void:
	var x := -15.0
	while x < w + 20.0:
		var tall := rng.randf_range(4.0, 8.0)
		var tree := _cone(tall * 0.28, tall, color.lerp(color.darkened(0.15), rng.randf()))
		tree.position = Vector3(x, tall * 0.5 - 1.5, z + rng.randf_range(-1.0, 1.0))
		root.add_child(tree)
		x += rng.randf_range(1.5, 4.0)


## The way in, standing over the road in the runner (the road runs along -z):
## a longhouse with an open door, a burial mound with a stone doorway, or
## two rune stones with a glowing portal between them.
static func entrance(kind: String) -> Node3D:
	var root := Node3D.new()
	var glow_panel := MeshInstance3D.new()
	glow_panel.mesh = BoxMesh.new()
	match kind:
		"longhouse":
			var wall := Color(0.45, 0.29, 0.16)
			var dark := Color(0.3, 0.18, 0.09)
			# Front wall with a doorway, side walls and a steep roof going back.
			for x: float in [-2.6, 2.6]:
				root.add_child(box(Vector3(2.8, 3.4, 0.4), wall, Vector3(x, 1.7, 0.0), true))
				root.add_child(box(Vector3(0.4, 3.4, 9.0), wall, Vector3(x * 1.53, 1.7, -4.5)))
			root.add_child(box(Vector3(2.4, 1.0, 0.4), wall, Vector3(0.0, 2.9, 0.0), true))
			for x: float in [-1.2, 1.2]:
				root.add_child(box(Vector3(0.3, 3.0, 0.5), dark, Vector3(x, 1.5, 0.05), true))
			for s: float in [-1.0, 1.0]:
				var roof := box(Vector3(5.4, 0.35, 9.6), Color(0.62, 0.48, 0.25), Vector3(s * 2.0, 4.6, -4.4), true)
				roof.rotation.z = -s * 0.7
				root.add_child(roof)
			var gable := box(Vector3(3.4, 3.4, 0.3), wall.darkened(0.1), Vector3(0.0, 3.4, -0.1))
			gable.rotation.z = PI / 4.0
			root.add_child(gable)
			# Crossed gable boards, like carved dragon heads.
			for s: float in [-1.0, 1.0]:
				var board := box(Vector3(0.25, 2.6, 0.3), dark, Vector3(s * 0.55, 6.3, 0.2), true)
				board.rotation.z = s * 0.55
				root.add_child(board)
			(glow_panel.mesh as BoxMesh).size = Vector3(2.1, 2.4, 0.05)
			glow_panel.material_override = Shapes.glow(Color(1.0, 0.7, 0.35), 0.85)
			glow_panel.position = Vector3(0.0, 1.2, -0.3)
		"mound":
			var hill := MeshInstance3D.new()
			var sphere := SphereMesh.new()
			sphere.radius = 1.0
			sphere.height = 2.0
			hill.mesh = sphere
			hill.material_override = Shapes.material(Color(0.36, 0.55, 0.28))
			hill.scale = Vector3(6.0, 4.2, 6.5)
			hill.position = Vector3(0.0, -0.6, -7.2)
			root.add_child(hill)
			var stone := Color(0.55, 0.54, 0.52)
			for x: float in [-1.35, 1.35]:
				root.add_child(box(Vector3(0.6, 3.0, 0.8), stone, Vector3(x, 1.5, 0.0), true))
			root.add_child(box(Vector3(3.4, 0.6, 0.9), stone, Vector3(0.0, 3.2, 0.0), true))
			(glow_panel.mesh as BoxMesh).size = Vector3(2.1, 2.9, 0.05)
			glow_panel.material_override = Shapes.glow(Color(0.25, 0.9, 0.6), 0.75)
			glow_panel.position = Vector3(0.0, 1.45, -0.2)
		_:
			var stone := Color(0.5, 0.5, 0.55)
			for x: float in [-1.5, 1.5]:
				var pillar := box(Vector3(0.8, 4.4, 0.6), stone, Vector3(x, 2.2, 0.0), true)
				pillar.rotation.z = -x * 0.03
				root.add_child(pillar)
				for i in 3:
					var mark := MeshInstance3D.new()
					mark.mesh = BoxMesh.new()
					(mark.mesh as BoxMesh).size = Vector3(0.12, 0.5, 0.02)
					mark.material_override = Shapes.glow(Color(0.35, 0.95, 1.0), 1.0)
					mark.position = Vector3(x, 1.0 + i * 1.1, 0.31)
					mark.rotation.z = 0.5 * (i - 1)
					root.add_child(mark)
			root.add_child(box(Vector3(4.2, 0.6, 0.7), stone, Vector3(0.0, 4.5, 0.0), true))
			(glow_panel.mesh as BoxMesh).size = Vector3(2.2, 4.0, 0.05)
			glow_panel.material_override = Shapes.glow(Color(0.35, 0.95, 1.0), 0.55)
			glow_panel.position = Vector3(0.0, 2.0, 0.0)
	root.add_child(glow_panel)
	return root


static func crate() -> Node3D:
	var root := Node3D.new()
	var wood := box(Vector3(0.98, 0.98, 0.98), Color(0.66, 0.46, 0.25), Vector3.ZERO, true)
	root.add_child(wood)
	for s: float in [-1.0, 1.0]:
		var slat := box(Vector3(1.25, 0.14, 1.0), Color(0.45, 0.3, 0.15), Vector3.ZERO)
		slat.rotation.z = s * PI / 4.0
		root.add_child(slat)
	return root


## A small, round, grumpy troll-ling with big eyes and little horns.
static func enemy() -> Node3D:
	var root := Node3D.new()
	var mesh := CapsuleMesh.new()
	mesh.radius = 0.4
	mesh.height = 0.85
	var body := _mesh_node(mesh, Color(0.36, 0.55, 0.42))
	body.position.y = 0.42
	var line := MeshInstance3D.new()
	line.mesh = mesh
	line.material_override = _outline_material()
	line.scale = Vector3.ONE * 1.12
	body.add_child(line)
	root.add_child(body)
	for x: float in [-0.15, 0.15]:
		var eye := Shapes.cylinder(0.1, 0.05, Color.WHITE)
		eye.rotation.x = PI / 2.0
		eye.position = Vector3(x, 0.55, 0.39)
		root.add_child(eye)
		var pupil := Shapes.cylinder(0.05, 0.06, OUTLINE)
		pupil.rotation.x = PI / 2.0
		pupil.position = Vector3(x, 0.53, 0.42)
		root.add_child(pupil)
		var horn := _cone(0.07, 0.25, Color(0.9, 0.85, 0.7))
		horn.position = Vector3(x * 1.6, 0.9, 0.0)
		horn.rotation.z = -x * 2.0
		root.add_child(horn)
	return root


## A stone with a glowing rune on it.
static func rune() -> Node3D:
	var root := Node3D.new()
	root.add_child(box(Vector3(0.5, 0.7, 0.15), Color(0.55, 0.55, 0.58), Vector3.ZERO, true))
	var glow := Shapes.glow(Color(0.35, 0.95, 1.0), 1.0)
	var strokes := [[Vector3(0.0, 0.0, 0.09), Vector3(0.06, 0.5, 0.02), 0.0],
		[Vector3(0.09, 0.1, 0.09), Vector3(0.05, 0.25, 0.02), -0.7],
		[Vector3(0.09, -0.05, 0.09), Vector3(0.05, 0.25, 0.02), -0.7]]
	for s: Array in strokes:
		var line := MeshInstance3D.new()
		line.mesh = BoxMesh.new()
		(line.mesh as BoxMesh).size = s[1]
		line.material_override = glow
		line.position = s[0]
		line.rotation.z = s[2]
		root.add_child(line)
	return root


static func coin() -> Node3D:
	var node := Shapes.cylinder(0.3, 0.08, Shapes.COIN)
	node.rotation.x = PI / 2.0
	var root := Node3D.new()
	root.add_child(node)
	return root


static func lever() -> Node3D:
	var root := Node3D.new()
	root.add_child(box(Vector3(0.5, 0.3, 0.3), Color(0.4, 0.4, 0.42), Vector3(0.0, 0.15, 0.0), true))
	var arm := Node3D.new()
	arm.name = "Arm"
	arm.position.y = 0.3
	arm.rotation.z = 0.7
	arm.add_child(box(Vector3(0.1, 0.9, 0.1), Color(0.5, 0.33, 0.17), Vector3(0.0, 0.45, 0.0), true))
	arm.add_child(box(Vector3(0.22, 0.22, 0.22), Color(0.8, 0.2, 0.15), Vector3(0.0, 0.9, 0.0), true))
	root.add_child(arm)
	return root


static func pull(lever_node: Node3D) -> void:
	var arm: Node3D = lever_node.get_node("Arm")
	lever_node.create_tween().tween_property(arm, "rotation:z", -0.7, 0.25)


static func gate() -> Node3D:
	var root := Node3D.new()
	var bars := Node3D.new()
	bars.name = "Bars"
	for x: float in [-0.3, 0.0, 0.3]:
		bars.add_child(box(Vector3(0.12, 1.0, 0.12), Color(0.3, 0.2, 0.1), Vector3(x, 0.5, 0.0), true))
	bars.add_child(box(Vector3(0.9, 0.12, 0.14), Color(0.3, 0.2, 0.1), Vector3(0.0, 0.8, 0.0)))
	root.add_child(bars)
	return root


static func open(gate_node: Node3D) -> void:
	var bars: Node3D = gate_node.get_node("Bars")
	var tween := gate_node.create_tween()
	tween.tween_property(bars, "position:y", 2.0, 0.6)
	tween.tween_callback(func() -> void: bars.visible = false)


static func flag() -> Node3D:
	var root := Node3D.new()
	root.add_child(box(Vector3(0.1, 2.4, 0.1), Color(0.4, 0.27, 0.14), Vector3(0.0, 1.2, 0.0), true))
	var cloth := box(Vector3(0.8, 0.5, 0.05), Color(0.5, 0.48, 0.45), Vector3(0.45, 1.0, 0.0), true)
	cloth.name = "Cloth"
	root.add_child(cloth)
	return root


## A checkpoint taken: the banner goes up the pole and turns red.
static func raise(flag_node: Node3D) -> void:
	var cloth: MeshInstance3D = flag_node.get_node("Cloth")
	cloth.material_override = Shapes.material(Color(0.8, 0.18, 0.14))
	flag_node.create_tween().tween_property(cloth, "position:y", 2.05, 0.4)


static func axe() -> Node3D:
	var root := Node3D.new()
	root.add_child(box(Vector3(0.08, 0.8, 0.08), Color(0.5, 0.33, 0.17), Vector3(0.0, 0.3, 0.0), true))
	root.add_child(box(Vector3(0.35, 0.3, 0.06), Color(0.78, 0.8, 0.85), Vector3(0.15, 0.62, 0.0), true))
	return root
