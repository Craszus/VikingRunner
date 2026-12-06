class_name Village
extends Node3D
## The 2D room behind the gate: a village seen from the side. Everything is
## 3D, staged in flat layers like 2D art: the road the player runs on (x = 0),
## houses behind it, trees and mountains further back. The player runs along
## -z (to the right on screen, with the camera out on +x). One lane: jump
## barrels, hurdles and ditches, slide under ropes. Coins in lines and arcs.

const INTRO := 22.0 ## m of empty road at the start, while the camera swings round
const OUTRO := 16.0 ## m of empty road before the way out
const ROAD_DEPTH := 3.0 ## m across the road (into the screen)
const GRASS := Color(0.36, 0.5, 0.3)
const EARTH := Color(0.33, 0.25, 0.18)
const WATER := Color(0.2, 0.38, 0.6)
const MOUNTAIN := Color(0.5, 0.56, 0.66)
const TREE := Color(0.16, 0.34, 0.2)

var length := 0.0
## {d, y_min, y_max, depth, hit}: d is metres along the road.
var obstacles: Array[Dictionary] = []
## {d, y, node, taken}
var coins: Array[Dictionary] = []
var gaps: Array[Vector2] = [] ## ditches: from, to


## speed: m/s the player runs here; duration: s from start to the way out.
func build(rng: RandomNumberGenerator, speed: float, duration: float, tuning: GameTuning) -> void:
	length = speed * duration
	var jump := speed * tuning.jump_airtime ## m covered in one jump
	var at := INTRO
	var last := ""
	while at < length - OUTRO:
		var kind := _pick(rng, last)
		match kind:
			"gap":
				var wide := clampf(jump * 0.5, 2.2, 3.6)
				gaps.append(Vector2(at - wide * 0.5, at + wide * 0.5))
				_coin_arc(at, jump)
			"rope":
				_obstacle(kind, at)
				_coin_line(at - 2.0, 5, 1.0, 0.0)
			_:
				_obstacle(kind, at)
				_coin_arc(at, jump)
		var gap_time := rng.randf_range(1.3, 2.0)
		var next := at + speed * gap_time
		# Coins on the road between obstacles, now and then.
		if rng.randf() < 0.5 and next - at > 12.0:
			_coin_line(at + jump * 0.75, 4, 1.4, 0.0)
		at = next
		last = kind
	_build_ground()
	_build_houses(rng)
	_build_backdrop(rng)
	_build_ends()


func in_gap(d: float) -> bool:
	for g in gaps:
		if d > g.x + 0.3 and d < g.y - 0.3:
			return true
	return false


## Never two ditches or two ropes in a row, so the rhythm keeps changing.
func _pick(rng: RandomNumberGenerator, last: String) -> String:
	var kinds := ["barrel", "hurdle", "rope", "gap"]
	var weights := [0.3, 0.2, 0.25, 0.25]
	while true:
		var r := rng.randf()
		for i in kinds.size():
			r -= weights[i]
			if r <= 0.0:
				if kinds[i] != last or kinds[i] == "barrel":
					return kinds[i]
				break
	return "barrel"


func _obstacle(kind: String, d: float) -> void:
	var data: Dictionary = ObstacleTypes.DATA[kind]
	var node := ObstacleTypes.build(kind)
	node.position = Vector3(0.0, 0.0, -d)
	add_child(node)
	if kind == "rope":
		# Hung from a post and beam behind the road, so it does not float.
		add_child(Shapes.sized_box(Vector3(0.25, 3.0, 0.25), Shapes.ROOF,
			Transform3D(Basis(), Vector3(-ROAD_DEPTH * 0.5 - 0.3, 1.5, -d))))
		add_child(Shapes.sized_box(Vector3(ROAD_DEPTH + 0.6, 0.25, 0.25), Shapes.ROOF,
			Transform3D(Basis(), Vector3(-0.15, 2.9, -d))))
	obstacles.append({"d": d, "y_min": data.y_min, "y_max": data.y_max, "depth": data.depth, "hit": false})


func _coin(d: float, y: float) -> void:
	var node := Shapes.coin()
	node.position = Vector3(0.0, y + 0.8, -d)
	# Facing the camera, out on +x.
	node.rotation = Vector3(0.0, 0.0, PI / 2.0)
	add_child(node)
	coins.append({"d": d, "y": y, "node": node, "taken": false})


func _coin_line(from: float, count: int, step: float, y: float) -> void:
	for i in count:
		_coin(from + i * step, y)


## Along the top of a jump taken just before `d`.
func _coin_arc(d: float, jump: float) -> void:
	for i in 5:
		var u := 0.15 + i * 0.175
		_coin(d - jump * 0.5 + jump * u, 4.0 * 1.4 * u * (1.0 - u))


func _exit_tree() -> void:
	for c in coins:
		if is_instance_valid(c.node) and c.node.get_parent() == self:
			remove_child(c.node)
			Shapes.return_coin(c.node)


## Road, grass behind and in front, and earth below, split at every ditch,
## with water at the bottom of the ditches.
func _build_ground() -> void:
	var cuts: Array[float] = [-10.0]
	for g in gaps:
		cuts.append(g.x)
		cuts.append(g.y)
	cuts.append(length + 30.0)
	for i in range(0, cuts.size(), 2):
		var from := cuts[i]
		var to := cuts[i + 1]
		var mid := -(from + to) * 0.5
		var long := to - from
		add_child(Shapes.sized_box(Vector3(ROAD_DEPTH, 0.2, long), Shapes.GROUND,
			Transform3D(Basis(), Vector3(0.0, -0.1, mid))))
		add_child(Shapes.sized_box(Vector3(30.0, 0.2, long), GRASS,
			Transform3D(Basis(), Vector3(-ROAD_DEPTH * 0.5 - 15.0, -0.12, mid))))
		add_child(Shapes.sized_box(Vector3(8.0, 0.2, long), GRASS,
			Transform3D(Basis(), Vector3(ROAD_DEPTH * 0.5 + 4.0, -0.12, mid))))
		add_child(Shapes.sized_box(Vector3(ROAD_DEPTH + 38.0, 8.0, long), EARTH,
			Transform3D(Basis(), Vector3(-11.0, -4.2, mid))))
	for g in gaps:
		add_child(Shapes.sized_box(Vector3(ROAD_DEPTH + 38.0, 0.2, g.y - g.x), WATER,
			Transform3D(Basis(), Vector3(-11.0, -2.6, -(g.x + g.y) * 0.5))))


## A row of houses behind the road, with sloping roofs, doors and windows.
func _build_houses(rng: RandomNumberGenerator) -> void:
	var at := -6.0
	while at < length + 20.0:
		var wide := rng.randf_range(5.0, 8.0)
		var tall := rng.randf_range(2.8, 4.2)
		var deep := 5.0
		var x := -ROAD_DEPTH * 0.5 - 3.5 - deep * 0.5
		var z := -(at + wide * 0.5)
		var wall := Shapes.HOUSE.lerp(Color(0.55, 0.4, 0.26), rng.randf())
		add_child(Shapes.sized_box(Vector3(deep, tall, wide), wall,
			Transform3D(Basis(), Vector3(x, tall * 0.5, z))))
		# Two roof boards tilted towards each other: /\ from the side.
		var pitch := deg_to_rad(32.0)
		var board := wide * 0.5 / cos(pitch) + 0.5
		for s: float in [-1.0, 1.0]:
			var basis := Basis(Vector3.RIGHT, s * pitch)
			var centre := Vector3(x, tall + tan(pitch) * wide * 0.25, z + s * wide * 0.25)
			add_child(Shapes.sized_box(Vector3(deep + 0.6, 0.3, board), Shapes.ROOF,
				Transform3D(basis, centre)))
		var front := x + deep * 0.5 + 0.03
		add_child(Shapes.sized_box(Vector3(0.06, 1.8, 1.0), Shapes.ROOF,
			Transform3D(Basis(), Vector3(front, 0.9, z + rng.randf_range(-1.0, 1.0)))))
		if wide > 6.0:
			var glass := Color(0.95, 0.8, 0.45)
			add_child(Shapes.sized_box(Vector3(0.06, 0.6, 0.7), glass,
				Transform3D(Basis(), Vector3(front, tall - 1.1, z - wide * 0.3))))
		at += wide + rng.randf_range(1.5, 4.0)


## Trees between the houses and the hills, and mountains far back.
func _build_backdrop(rng: RandomNumberGenerator) -> void:
	var at := -10.0
	while at < length + 40.0:
		var tall := rng.randf_range(4.0, 7.0)
		var x := rng.randf_range(-16.0, -20.0)
		var trunk := Shapes.cylinder(0.2, 1.0, Shapes.ROOF)
		trunk.position = Vector3(x, 0.5, -at)
		add_child(trunk)
		var top := Shapes.box(Vector3.ONE, TREE)
		top.mesh = _cone()
		top.transform = Transform3D(Basis.from_scale(Vector3(2.4, tall, 2.4)), Vector3(x, 1.0 + tall * 0.5, -at))
		add_child(top)
		at += rng.randf_range(3.0, 7.0)
	at = -40.0
	while at < length + 80.0:
		var size := rng.randf_range(18.0, 34.0)
		var peak := Shapes.sized_box(Vector3(4.0, size, size), MOUNTAIN.lerp(Color(0.6, 0.65, 0.74), rng.randf()),
			Transform3D(Basis(Vector3.RIGHT, PI / 4.0), Vector3(-60.0, -size * 0.15, -at)))
		add_child(peak)
		at += size * rng.randf_range(0.6, 1.0)


static var _cone_mesh: CylinderMesh

static func _cone() -> CylinderMesh:
	if _cone_mesh == null:
		_cone_mesh = CylinderMesh.new()
		_cone_mesh.top_radius = 0.0
		_cone_mesh.bottom_radius = 0.5
		_cone_mesh.height = 1.0
		_cone_mesh.radial_segments = 8
		_cone_mesh.material = Shapes.material(TREE)
	return _cone_mesh


## A sign at the start and the way out: a gate at the end of the road.
func _build_ends() -> void:
	var sign := Label3D.new()
	sign.text = "LANDSBYEN"
	sign.font_size = 96
	sign.outline_size = 16
	sign.modulate = Color(1.0, 0.85, 0.4)
	sign.rotation.y = PI / 2.0 # facing the camera on +x
	sign.position = Vector3(-ROAD_DEPTH * 0.5 - 1.0, 4.5, -INTRO * 0.6)
	add_child(sign)
	var out := ObstacleTypes.build("gate")
	out.position = Vector3(0.0, 0.0, -(length - 4.0))
	add_child(out)
