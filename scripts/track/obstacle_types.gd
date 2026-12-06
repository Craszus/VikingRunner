class_name ObstacleTypes
## Shape and hit volume of each obstacle. y_min..y_max is the solid height range.

const DATA := {
	"barrel": {"y_min": 0.0, "y_max": 0.9, "depth": 0.9},
	"hurdle": {"y_min": 0.0, "y_max": 0.8, "depth": 0.3},
	"rope": {"y_min": 1.1, "y_max": 2.5, "depth": 0.3},
	"crates": {"y_min": 0.0, "y_max": 2.5, "depth": 1.5},
	"cart": {"y_min": 0.0, "y_max": 1.8, "depth": 3.0},
	"rolling": {"y_min": 0.0, "y_max": 0.9, "depth": 0.9},
	"wall_cart": {"y_min": 0.0, "y_max": 1.8, "depth": 3.0},
}

## Cart: a ramp on the side facing the player leads up onto the roof.
const CART_HEIGHT := 1.8
const CART_HALF := 1.5
const CART_RAMP := 3.0
## Rolling barrel: rolls towards the player, warns this long before it arrives.
const ROLL_SPEED := 4.0
const ROLL_START := 3.0
const ROLL_WARNING := 1.5
const ROLL_RADIUS := 0.45
## Barrels and carts that come out of a side street: they are in their lane
## this long before the player gets there.
const ENTER_DONE := 1.2
const WAGON_LENGTH := 2.2 ## sideways, so it fills one lane
const ENTER_SPEED := {"barrel": 7.0, "cart": 6.0, "wall_cart": 6.0}
const ENTER_BRAKE := 2.5 ## m over which it slows to a stop in its lane
const CAN_ENTER := ["barrel", "cart", "wall_cart"]


## Height of the cart surface at distance d from the cart's centre (d < 0 is
## nearer the player). -1 means not on the cart.
static func cart_surface(d: float) -> float:
	if d < -CART_HALF - CART_RAMP or d > CART_HALF:
		return -1.0
	if d < -CART_HALF:
		return CART_HEIGHT * (d + CART_HALF + CART_RAMP) / CART_RAMP
	return CART_HEIGHT


## Blender models (Props) for the obstacles; the boxes below stay as fallback.
const MODELS := {"barrel": "barrel", "hurdle": "fence", "rope": "banner", "crates": "crates",
	"cart": "cart", "wall_cart": "wall_cart", "wagon": "wagon"}


static func build(kind: String) -> Node3D:
	var root := Node3D.new()
	var model: MeshInstance3D = null
	if MODELS.has(kind):
		model = Props.model(MODELS[kind])
		if model != null:
			# The barrel is centred on its middle (it is also the lying one).
			if kind == "barrel":
				model.position.y = 0.45
			root.add_child(model)
			return root
	elif kind == "barrel_lying" or kind == "rolling":
		model = Props.model("barrel" if kind == "barrel_lying" else "log")
		if model != null:
			var turner := Node3D.new()
			turner.position.y = ROLL_RADIUS
			root.add_child(turner)
			# The barrel model stands upright; the log already lies along X.
			if kind == "barrel_lying":
				model.rotation.x = PI / 2.0
			turner.add_child(model)
			return root
	match kind:
		"gate":
			# Glowing cyan frame with a see-through panel, 2.4 m wide.
			for x: float in [-1.2, 1.2]:
				var post := Shapes.box(Vector3(0.25, 3.2, 0.25), Shapes.GATE)
				post.position = Vector3(x, 1.6, 0.0)
				post.material_override = Shapes.glow(Shapes.GATE, 1.0)
				root.add_child(post)
			var top := Shapes.box(Vector3(2.65, 0.25, 0.25), Shapes.GATE)
			top.position.y = 3.2
			top.material_override = Shapes.glow(Shapes.GATE, 1.0)
			root.add_child(top)
			var panel := Shapes.box(Vector3(2.2, 3.0, 0.1), Shapes.GATE)
			panel.position.y = 1.55
			panel.material_override = Shapes.glow(Shapes.GATE, 0.4)
			root.add_child(panel)
		"wagon":
			# Rolls out of a side street and stops sideways in one lane. No ramp.
			var body := Shapes.box(Vector3(WAGON_LENGTH, CART_HEIGHT, 2.2), Shapes.BLOCK)
			body.position.y = CART_HEIGHT * 0.5
			root.add_child(body)
			var stripe := Shapes.box(Vector3(WAGON_LENGTH + 0.02, 0.25, 2.22), Shapes.BLOCK.darkened(0.45))
			stripe.position.y = CART_HEIGHT - 0.3
			root.add_child(stripe)
			for x: float in [-0.7, 0.7]:
				for z: float in [-1.15, 1.15]:
					var wheel := Shapes.cylinder(0.35, 0.15, Shapes.BLOCK.darkened(0.6))
					wheel.position = Vector3(x, 0.35, z)
					wheel.rotation.x = PI / 2.0
					root.add_child(wheel)
		"barrel_lying":
			# Lies along the track and rolls sideways out of a side street.
			var spinner := Node3D.new()
			spinner.position.y = ROLL_RADIUS
			root.add_child(spinner)
			var m := Shapes.cylinder(ROLL_RADIUS, 0.9, Shapes.JUMP)
			m.rotation.x = PI / 2.0
			spinner.add_child(m)
			var band := Shapes.box(Vector3(0.92, 0.92, 0.12), Shapes.JUMP.darkened(0.4))
			spinner.add_child(band)
		"barrel":
			var m := Shapes.cylinder(0.45, 0.9, Shapes.JUMP)
			m.position.y = 0.45
			root.add_child(m)
		"hurdle":
			var m := Shapes.box(Vector3(2.2, 0.8, 0.3), Shapes.JUMP)
			m.position.y = 0.4
			root.add_child(m)
		"rope":
			var m := Shapes.box(Vector3(2.2, 1.4, 0.3), Shapes.SLIDE)
			m.position.y = 1.8
			root.add_child(m)
		"crates":
			var m := Shapes.box(Vector3(2.2, 2.5, 1.5), Shapes.BLOCK)
			m.position.y = 1.25
			root.add_child(m)
		"wall_cart":
			# A cart with a high plank wall on the side facing the player: no way up.
			var body := Shapes.box(Vector3(2.2, CART_HEIGHT, CART_HALF * 2.0), Shapes.BLOCK)
			body.position.y = CART_HEIGHT * 0.5
			root.add_child(body)
			var wall := Shapes.box(Vector3(2.3, CART_HEIGHT + 0.2, 0.15), Shapes.BLOCK.darkened(0.35))
			wall.position = Vector3(0.0, (CART_HEIGHT + 0.2) * 0.5, CART_HALF + 0.05)
			root.add_child(wall)
			for x: float in [-0.6, 0.6]:
				var plank := Shapes.box(Vector3(0.12, CART_HEIGHT + 0.2, 0.05), Shapes.BLOCK.darkened(0.55))
				plank.position = Vector3(x, (CART_HEIGHT + 0.2) * 0.5, CART_HALF + 0.14)
				root.add_child(plank)
			_add_wheels(root)
		"cart":
			var body := Shapes.box(Vector3(2.2, CART_HEIGHT, CART_HALF * 2.0), Shapes.BLOCK)
			body.position.y = CART_HEIGHT * 0.5
			root.add_child(body)
			var slope := Vector2(CART_RAMP, CART_HEIGHT)
			var ramp := Shapes.box(Vector3(2.0, 0.12, slope.length()), Shapes.BLOCK.darkened(0.35))
			ramp.position = Vector3(0.0, CART_HEIGHT * 0.5, CART_HALF + CART_RAMP * 0.5)
			ramp.rotation.x = slope.angle()
			root.add_child(ramp)
			_add_wheels(root)
		"rolling":
			# Spinner turns about X while the barrel rolls along the track.
			var spinner := Node3D.new()
			spinner.position.y = ROLL_RADIUS
			root.add_child(spinner)
			var m := Shapes.cylinder(ROLL_RADIUS, 1.6, Shapes.HAZARD)
			m.rotation.z = PI / 2.0
			spinner.add_child(m)
			var band := Shapes.box(Vector3(1.62, 0.12, 0.92), Shapes.HAZARD.darkened(0.4))
			spinner.add_child(band)
	return root


static func _add_wheels(root: Node3D) -> void:
	for side: float in [-1.0, 1.0]:
		for end: float in [-1.0, 1.0]:
			var wheel := Shapes.cylinder(0.35, 0.15, Shapes.BLOCK.darkened(0.6))
			wheel.position = Vector3(side * 1.15, 0.35, end * 1.0)
			wheel.rotation.z = PI / 2.0
			root.add_child(wheel)
