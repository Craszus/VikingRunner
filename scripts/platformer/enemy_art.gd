class_name EnemyArt
## The 2D sections' enemies, built from simple 3D shapes with dark outlines
## and seen from the side (references in docs/references/enemy_*.jpg). Each
## faces +x with its feet at the origin; the game flips it with scale.x.
## Leg pivots are named LegA and LegB, a weapon arm Arm.


static func build(kind: String) -> Node3D:
	match kind:
		"vette":
			return _vette()
		"viking":
			return _warrior(false)
		"draug":
			return _warrior(true)
		"volve":
			return _volve()
	return _wolf()


static func _mesh(mesh: Mesh, color: Color, at: Vector3, rot := Vector3.ZERO, line := 1.12) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = Shapes.material(color)
	node.position = at
	node.rotation = rot
	if line > 0.0:
		var outline := MeshInstance3D.new()
		outline.mesh = mesh
		outline.material_override = PlatformArt._outline_material()
		outline.scale = Vector3.ONE * line
		node.add_child(outline)
	return node


static func _box(size: Vector3, color: Color, at: Vector3, rot := Vector3.ZERO, outline := true) -> MeshInstance3D:
	var node := PlatformArt.box(size, color, at, outline)
	node.rotation = rot
	return node


static func _sphere(radius: float, color: Color, at: Vector3, line := 1.12, hemisphere := false) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * (1.0 if hemisphere else 2.0)
	mesh.is_hemisphere = hemisphere
	mesh.radial_segments = 16
	mesh.rings = 8
	return _mesh(mesh, color, at, Vector3.ZERO, line)


static func _capsule(radius: float, height: float, color: Color, at: Vector3, rot := Vector3.ZERO, line := 1.1) -> MeshInstance3D:
	var mesh := CapsuleMesh.new()
	mesh.radius = radius
	mesh.height = maxf(height, radius * 2.0)
	mesh.radial_segments = 12
	mesh.rings = 4
	return _mesh(mesh, color, at, rot, line)


## A cone pointing along +y before rot.
static func _cone(radius: float, height: float, color: Color, at: Vector3, rot := Vector3.ZERO, line := 1.15) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.0
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 8
	return _mesh(mesh, color, at, rot, line)


static func _glow(radius: float, color: Color, at: Vector3) -> MeshInstance3D:
	var node := _sphere(radius, color, at, 0.0)
	node.material_override = Shapes.glow(color, 1.0)
	return node


static func _pivot(name: String, at: Vector3) -> Node3D:
	var node := Node3D.new()
	node.name = name
	node.position = at
	return node


## Grey wolf: long body, dark back, pale ruff, snarling snout, amber eyes,
## and a leather collar with glowing runes.
static func _wolf() -> Node3D:
	var root := Node3D.new()
	var fur := Color(0.4, 0.38, 0.36)
	var dark := Color(0.2, 0.19, 0.19)
	var pale := Color(0.62, 0.56, 0.48)
	var tan := Color(0.6, 0.42, 0.28)
	for leg: Array in [["LegA", 0.38], ["LegB", -0.4]]:
		var pivot := _pivot(leg[0], Vector3(leg[1], 0.5, 0.0))
		for z: float in [-0.13, 0.13]:
			pivot.add_child(_box(Vector3(0.11, 0.48, 0.11), dark, Vector3(0.0, -0.24, z)))
			pivot.add_child(_box(Vector3(0.17, 0.06, 0.13), dark, Vector3(0.04, -0.47, z)))
		root.add_child(pivot)
	root.add_child(_capsule(0.27, 1.15, fur, Vector3(0.0, 0.62, 0.0), Vector3(0.0, 0.0, PI / 2.0)))
	root.add_child(_capsule(0.19, 0.9, Color(0.29, 0.27, 0.26), Vector3(-0.05, 0.8, 0.0), Vector3(0.0, 0.0, PI / 2.0), 0.0))
	var tail := _capsule(0.1, 0.65, dark, Vector3(-0.75, 0.68, 0.0), Vector3(0.0, 0.0, -1.0))
	tail.add_child(_capsule(0.07, 0.25, pale, Vector3(0.0, -0.3, 0.0), Vector3.ZERO, 0.0))
	root.add_child(tail)
	root.add_child(_sphere(0.3, pale, Vector3(0.42, 0.66, 0.0)))
	var head := _sphere(0.2, fur, Vector3(0.68, 0.86, 0.0))
	head.scale = Vector3(1.1, 0.95, 0.9)
	root.add_child(head)
	root.add_child(_cone(0.11, 0.36, tan, Vector3(0.93, 0.8, 0.0), Vector3(0.0, 0.0, -PI / 2.0)))
	root.add_child(_sphere(0.05, Color(0.05, 0.05, 0.05), Vector3(1.1, 0.81, 0.0), 0.0))
	root.add_child(_box(Vector3(0.2, 0.03, 0.17), Color(0.95, 0.93, 0.85), Vector3(0.93, 0.74, 0.0), Vector3.ZERO, false))
	for z: float in [-0.08, 0.08]:
		root.add_child(_cone(0.07, 0.22, dark, Vector3(0.62, 1.07, z), Vector3(0.0, 0.0, 0.3)))
	for z: float in [-0.15, 0.15]:
		root.add_child(_glow(0.035, Color(1.0, 0.62, 0.12), Vector3(0.81, 0.9, z)))
		root.add_child(_box(Vector3(0.13, 0.03, 0.03), dark, Vector3(0.8, 0.95, z), Vector3(0.0, 0.0, -0.45), false))
	var collar := _mesh(_ring(), Color(0.32, 0.2, 0.12), Vector3(0.5, 0.82, 0.0), Vector3(0.0, 0.0, PI / 2.0 + 0.35), 0.0)
	root.add_child(collar)
	for i in 2:
		var rune := MeshInstance3D.new()
		rune.mesh = BoxMesh.new()
		(rune.mesh as BoxMesh).size = Vector3(0.03, 0.09, 0.01)
		rune.material_override = Shapes.glow(Color(1.0, 0.8, 0.3), 1.0)
		rune.position = Vector3(0.47 + i * 0.07, 0.83 - i * 0.03, 0.26)
		rune.rotation.z = 0.4 * (i * 2 - 1)
		root.add_child(rune)
	return root


static func _ring() -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.25
	mesh.bottom_radius = 0.25
	mesh.height = 0.1
	mesh.radial_segments = 12
	return mesh


## Vette: a small, skinny, sly creature with long pointed ears, little horns,
## a ragged loincloth and long clawed arms.
static func _vette() -> Node3D:
	var root := Node3D.new()
	var skin := Color(0.64, 0.5, 0.33)
	var rag := Color(0.42, 0.38, 0.27)
	var wrap := Color(0.72, 0.66, 0.52)
	for leg: Array in [["LegA", 0.07], ["LegB", -0.07]]:
		var pivot := _pivot(leg[0], Vector3(0.0, 0.42, leg[1]))
		pivot.add_child(_box(Vector3(0.07, 0.42, 0.07), skin, Vector3(0.0, -0.21, 0.0)))
		pivot.add_child(_box(Vector3(0.09, 0.08, 0.09), wrap, Vector3(0.0, -0.3, 0.0), Vector3.ZERO, false))
		pivot.add_child(_box(Vector3(0.16, 0.05, 0.08), skin, Vector3(0.05, -0.41, 0.0)))
		root.add_child(pivot)
	root.add_child(_box(Vector3(0.32, 0.17, 0.26), rag, Vector3(0.0, 0.43, 0.0)))
	root.add_child(_capsule(0.11, 0.42, skin, Vector3(0.06, 0.63, 0.0), Vector3(0.0, 0.0, -0.4)))
	var arm := _pivot("ArmA", Vector3(0.12, 0.76, 0.13))
	arm.add_child(_box(Vector3(0.05, 0.4, 0.05), skin, Vector3(0.0, -0.18, 0.0)))
	for i in 3:
		arm.add_child(_box(Vector3(0.02, 0.07, 0.02), Color(0.2, 0.15, 0.1), Vector3(0.02 * i - 0.02, -0.41, 0.0), Vector3.ZERO, false))
	arm.rotation.z = 0.6
	root.add_child(arm)
	root.add_child(_sphere(0.15, skin, Vector3(0.17, 0.9, 0.0)))
	root.add_child(_cone(0.04, 0.13, skin, Vector3(0.33, 0.88, 0.0), Vector3(0.0, 0.0, -PI / 2.0)))
	for z: float in [-0.1, 0.1]:
		root.add_child(_cone(0.075, 0.4, skin, Vector3(0.05, 1.0, z), Vector3(signf(z) * 0.5, 0.0, 1.25)))
		root.add_child(_cone(0.03, 0.11, Color(0.85, 0.8, 0.65), Vector3(0.18, 1.05, z * 0.5), Vector3(0.0, 0.0, -0.3)))
		root.add_child(_glow(0.025, Color(1.0, 0.95, 0.6), Vector3(0.28, 0.93, z * 0.7)))
	root.add_child(_box(Vector3(0.08, 0.015, 0.1), Color(0.2, 0.12, 0.08), Vector3(0.28, 0.83, 0.0), Vector3(0.0, 0.0, 0.25), false))
	return root


## A warrior with helmet, shield and axe: the rival viking (red beard, dark
## armour) or the draug (grey-green skin, rusty helmet with a broken horn,
## glowing eyes, a torn cape, slouching).
static func _warrior(draug: bool) -> Node3D:
	var root := Node3D.new()
	var skin := Color(0.5, 0.6, 0.5) if draug else Color(0.86, 0.64, 0.5)
	var armour := Color(0.36, 0.38, 0.36) if draug else Color(0.3, 0.28, 0.27)
	var leather := Color(0.36, 0.26, 0.16) if draug else Color(0.44, 0.28, 0.15)
	var pants := Color(0.3, 0.36, 0.32) if draug else Color(0.36, 0.34, 0.25)
	var helmet := Color(0.5, 0.32, 0.2) if draug else Color(0.46, 0.46, 0.5)
	var fur := Color(0.5, 0.44, 0.36)
	var horn := Color(0.88, 0.82, 0.65)
	for leg: Array in [["LegA", 0.12], ["LegB", -0.12]]:
		var pivot := _pivot(leg[0], Vector3(0.0, 0.8, leg[1]))
		pivot.add_child(_box(Vector3(0.18, 0.45, 0.18), pants, Vector3(0.0, -0.22, 0.0)))
		pivot.add_child(_box(Vector3(0.24, 0.08, 0.24), fur, Vector3(0.0, -0.44, 0.0)))
		pivot.add_child(_box(Vector3(0.2, 0.34, 0.2), leather, Vector3(0.0, -0.6, 0.0)))
		pivot.add_child(_box(Vector3(0.3, 0.1, 0.2), leather.darkened(0.2), Vector3(0.05, -0.75, 0.0)))
		root.add_child(pivot)
	# Everything above the hips leans with the upper body.
	var upper := _pivot("Upper", Vector3(0.0, 0.8, 0.0))
	upper.rotation.z = -0.3 if draug else -0.08
	root.add_child(upper)
	upper.add_child(_box(Vector3(0.48, 0.28, 0.42), leather, Vector3(0.0, 0.05, 0.0)))
	upper.add_child(_box(Vector3(0.44, 0.12, 0.4), Color(0.6, 0.62, 0.64), Vector3(0.0, -0.12, 0.0)))
	upper.add_child(_box(Vector3(0.52, 0.5, 0.46), armour, Vector3(0.0, 0.4, 0.0)))
	upper.add_child(_box(Vector3(0.54, 0.07, 0.48), leather, Vector3(0.0, 0.2, 0.0)))
	for z: float in [-0.27, 0.27]:
		upper.add_child(_box(Vector3(0.22, 0.12, 0.2), armour.lightened(0.1), Vector3(0.0, 0.65, z)))
	upper.add_child(_sphere(0.16, skin, Vector3(0.05, 0.8, 0.0)))
	if draug:
		# Torn cape behind, sunken mouth, one yellow and one pale blue eye.
		upper.add_child(_box(Vector3(0.06, 0.95, 0.5), Color(0.18, 0.22, 0.19), Vector3(-0.29, 0.2, 0.0), Vector3(0.0, 0.0, -0.12)))
		for i in 3:
			upper.add_child(_box(Vector3(0.05, 0.25, 0.14), Color(0.18, 0.22, 0.19), Vector3(-0.36, -0.35, 0.18 - i * 0.18),
				Vector3(0.0, 0.0, -0.2 + i * 0.15), false))
		upper.add_child(_box(Vector3(0.05, 0.06, 0.12), Color(0.15, 0.1, 0.08), Vector3(0.2, 0.72, 0.0), Vector3.ZERO, false))
		upper.add_child(_glow(0.035, Color(1.0, 0.9, 0.3), Vector3(0.17, 0.83, 0.07)))
		upper.add_child(_glow(0.035, Color(0.6, 0.85, 1.0), Vector3(0.17, 0.83, -0.07)))
	else:
		# Red beard and braids, angry brows.
		var beard := Color(0.78, 0.36, 0.12)
		upper.add_child(_box(Vector3(0.16, 0.28, 0.26), beard, Vector3(0.13, 0.66, 0.0)))
		upper.add_child(_box(Vector3(0.14, 0.32, 0.3), beard, Vector3(-0.1, 0.72, 0.0)))
		for z: float in [-0.12, 0.12]:
			upper.add_child(_capsule(0.04, 0.3, beard, Vector3(0.1, 0.45, z)))
		upper.add_child(_box(Vector3(0.1, 0.03, 0.26), Color(0.25, 0.12, 0.05), Vector3(0.17, 0.86, 0.0), Vector3(0.0, 0.0, -0.3), false))
	upper.add_child(_sphere(0.18, helmet, Vector3(0.05, 0.86, 0.0), 1.12, true))
	upper.add_child(_box(Vector3(0.38, 0.05, 0.38), helmet.darkened(0.2), Vector3(0.05, 0.87, 0.0), Vector3.ZERO, false))
	upper.add_child(_box(Vector3(0.04, 0.14, 0.05), helmet, Vector3(0.21, 0.8, 0.0)))
	for z: float in [-0.17, 0.17]:
		var length := 0.12 if draug and z > 0.0 else 0.28 # the draug's near horn is broken off
		upper.add_child(_cone(0.05, length, horn, Vector3(0.03, 0.95 + length * 0.4, z), Vector3(signf(z) * 0.6, 0.0, -0.15)))
	# Round shield on the near arm, with a raven on it.
	var shield := _pivot("Shield", Vector3(0.26, 0.15, 0.32))
	var wood := Color(0.42, 0.28, 0.16) if draug else Color(0.52, 0.34, 0.18)
	shield.add_child(_mesh(_disc(0.31, 0.05), Color(0.4, 0.4, 0.42), Vector3(0.0, 0.0, -0.01), Vector3(PI / 2.0, 0.0, 0.0)))
	shield.add_child(_mesh(_disc(0.28, 0.07), wood, Vector3.ZERO, Vector3(PI / 2.0, 0.0, 0.0), 0.0))
	shield.add_child(_box(Vector3(0.11, 0.15, 0.01), Color(0.1, 0.08, 0.07), Vector3(0.0, 0.0, 0.04), Vector3.ZERO, false))
	for s: float in [-1.0, 1.0]:
		shield.add_child(_box(Vector3(0.16, 0.05, 0.01), Color(0.1, 0.08, 0.07), Vector3(s * 0.07, 0.05, 0.04),
			Vector3(0.0, 0.0, s * 0.5), false))
	upper.add_child(shield)
	# The axe arm, behind; it swings about the shoulder.
	var arm := _pivot("Arm", Vector3(0.0, 0.6, -0.28))
	arm.add_child(_box(Vector3(0.15, 0.45, 0.15), skin, Vector3(0.0, -0.2, 0.0)))
	arm.add_child(_box(Vector3(0.18, 0.16, 0.18), leather, Vector3(0.0, -0.32, 0.0)))
	arm.add_child(_box(Vector3(0.06, 0.72, 0.06), Color(0.45, 0.3, 0.16), Vector3(0.0, -0.7, 0.0)))
	arm.add_child(_box(Vector3(0.26, 0.24, 0.04), Color(0.72, 0.74, 0.78), Vector3(0.12, -0.98, 0.0)))
	arm.rotation.z = 0.4
	upper.add_child(arm)
	return root


## The seeress: long dark robe, a fur mantle, a pale old face with silver
## braids, a gold headdress with little wings, bead necklaces, and a twisted
## staff with a glowing rune crystal (named Crystal, it swells as she casts).
static func _volve() -> Node3D:
	var root := Node3D.new()
	var robe := Color(0.3, 0.24, 0.18)
	var fur := Color(0.42, 0.44, 0.36)
	var skin := Color(0.82, 0.72, 0.64)
	var silver := Color(0.82, 0.82, 0.84)
	var gold := Color(0.78, 0.6, 0.28)
	var teal := Color(0.3, 0.95, 0.85)
	var gown := CylinderMesh.new()
	gown.top_radius = 0.2
	gown.bottom_radius = 0.42
	gown.height = 1.05
	gown.radial_segments = 12
	root.add_child(_mesh(gown, robe, Vector3(0.0, 0.53, 0.0)))
	root.add_child(_box(Vector3(0.22, 0.08, 0.5), Color(0.25, 0.2, 0.15), Vector3(0.02, 0.04, 0.0)))
	root.add_child(_box(Vector3(0.46, 0.06, 0.46), Color(0.45, 0.32, 0.2), Vector3(0.0, 0.95, 0.0), Vector3.ZERO, false))
	# Mantle over the shoulders, hanging down the back.
	root.add_child(_capsule(0.2, 0.72, fur, Vector3(-0.04, 1.12, 0.0), Vector3(PI / 2.0, 0.0, 0.0)))
	root.add_child(_box(Vector3(0.12, 0.9, 0.6), fur.darkened(0.15), Vector3(-0.22, 0.75, 0.0), Vector3(0.0, 0.0, -0.08)))
	# Beads and an amulet.
	for i in 5:
		var bead := _sphere(0.035, [Color(0.2, 0.6, 0.55), Color(0.7, 0.3, 0.2), gold][i % 3], Vector3(0.2, 1.1 - i * 0.04, -0.12 + i * 0.06), 0.0)
		root.add_child(bead)
	root.add_child(_glow(0.04, teal, Vector3(0.22, 0.98, 0.0)))
	# Head: pale face, long nose, silver braids, gold winged headdress.
	root.add_child(_sphere(0.15, skin, Vector3(0.07, 1.47, 0.0)))
	root.add_child(_cone(0.035, 0.12, skin, Vector3(0.23, 1.45, 0.0), Vector3(0.0, 0.0, -PI / 2.0)))
	root.add_child(_box(Vector3(0.12, 0.3, 0.32), silver, Vector3(-0.07, 1.42, 0.0)))
	for z: float in [-0.13, 0.13]:
		root.add_child(_capsule(0.04, 0.42, silver, Vector3(0.08, 1.2, z)))
	root.add_child(_glow(0.022, Color(0.75, 1.0, 0.95), Vector3(0.17, 1.5, 0.07)))
	root.add_child(_sphere(0.17, gold, Vector3(0.05, 1.56, 0.0), 1.12, true))
	for z: float in [-0.1, 0.1]:
		root.add_child(_cone(0.06, 0.26, gold, Vector3(-0.02, 1.75, z), Vector3(signf(z) * 0.5, 0.0, 0.5)))
	root.add_child(_cone(0.05, 0.16, gold, Vector3(0.1, 1.74, 0.0), Vector3(0.0, 0.0, -0.2)))
	# Free hand raised, casting.
	var hand := _pivot("Hand", Vector3(0.12, 1.25, -0.22))
	hand.add_child(_box(Vector3(0.08, 0.38, 0.08), robe, Vector3(0.0, 0.15, 0.0)))
	hand.add_child(_box(Vector3(0.07, 0.12, 0.05), skin, Vector3(0.0, 0.38, 0.0)))
	hand.rotation.z = -0.9
	root.add_child(hand)
	# The staff in the near hand, crystal on top.
	var staff := _pivot("Staff", Vector3(0.32, 0.0, 0.28))
	var wood := Color(0.42, 0.3, 0.18)
	for i in 4:
		staff.add_child(_box(Vector3(0.06, 0.48, 0.06), wood, Vector3(sin(i * 1.7) * 0.025, 0.24 + i * 0.44, 0.0),
			Vector3(0.0, 0.0, sin(i * 2.3) * 0.08)))
	staff.add_child(_box(Vector3(0.09, 0.1, 0.1), skin, Vector3(0.0, 1.1, 0.0), Vector3.ZERO, false))
	var crystal := _pivot("Crystal", Vector3(0.0, 1.95, 0.0))
	var gem := _sphere(0.12, teal, Vector3.ZERO, 1.1)
	gem.scale = Vector3(0.8, 1.2, 0.8)
	gem.material_override = Shapes.glow(teal, 1.0)
	crystal.add_child(gem)
	var light := OmniLight3D.new()
	light.light_color = teal
	light.light_energy = 0.8
	light.omni_range = 2.5
	crystal.add_child(light)
	staff.add_child(crystal)
	root.add_child(staff)
	return root


## The volve's rune bolt: a glowing teal orb with a rune.
static func bolt() -> Node3D:
	var root := Node3D.new()
	root.add_child(_glow(0.2, Color(0.3, 0.95, 0.85), Vector3.ZERO))
	var halo := _glow(0.3, Color(0.3, 0.95, 0.85), Vector3.ZERO)
	halo.material_override = Shapes.glow(Color(0.3, 0.95, 0.85), 0.35)
	root.add_child(halo)
	for a: float in [0.0, 0.7, -0.7]:
		var stroke := MeshInstance3D.new()
		stroke.mesh = BoxMesh.new()
		(stroke.mesh as BoxMesh).size = Vector3(0.04, 0.22 if a == 0.0 else 0.12, 0.02)
		stroke.material_override = Shapes.glow(Color.WHITE, 1.0)
		stroke.position = Vector3(0.0 if a == 0.0 else 0.04, 0.0 if a == 0.0 else 0.04 * signf(a), 0.22)
		stroke.rotation.z = a
		root.add_child(stroke)
	return root


static func _disc(radius: float, depth: float) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = depth
	mesh.radial_segments = 20
	return mesh
