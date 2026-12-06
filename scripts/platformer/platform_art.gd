class_name PlatformArt
## Art for the 2D platformer, after the 2.5D references in docs/references
## (docs/art_style.md, part 4). The level itself is a painted picture in
## layers (PfBatch): a dim foreground, the play plane with clear edges, and
## hazy layers behind it that move with parallax, all cut from textures
## painted for it (tools/comfy/pf_paint.py, tools/make_pf_textures.py); the
## ground of each level is one painting of its own (tools/make_pf_levels.py).
## Things that move (crates, gates, banners, levers) are small models of
## their own, lit like the characters.

const OUTLINE := Color(0.12, 0.07, 0.04)
const INK := Color(0.1, 0.065, 0.05)

const FRONT_Z := 1.0 ## the ground's face towards the camera
const BACK_Z := -1.0 ## and where the ground ends behind the play plane
const BEAM_Z := 0.6 ## beams and planks are thinner
const EDGE := 10 ## cells of wall drawn beyond the level's ends
const BELOW := 7 ## rows of ground drawn below the level, sinking into the dark
const STAGE_Z := 7.0 ## how far towards the camera a hall's floor runs
const FAR_Z := -7.0 ## a hall's far wall

## Per theme. For the game's environment (the characters' light): sky,
## ambient, ambient_energy, sun. For the painted picture: paint_ambient (the
## paint's own brightness away from fires), haze (what far things fade
## into), fire (the colour of firelight) and how strong it is on surfaces
## (fire_gain) and in flames (glow_gain); the far painting (backdrop); the
## surfaces of ground (wall), of what you walk on (top), beams (beam), and
## the strips along edges (cap: [picture, height, how far it stands above
## the floor]), beams (beam_edge) and planks (plank_edge).
const THEMES := {
	"longhouse": {
		"sky": Color(0.07, 0.04, 0.03), "ambient": Color(1.0, 0.78, 0.6), "ambient_energy": 0.8, "sun": 0.3,
		"stage": true,
		"paint_ambient": Color(0.6, 0.53, 0.48), "haze": Color(0.12, 0.07, 0.05), "fire": Color(1.0, 0.74, 0.48),
		"fire_gain": 1.1, "glow_gain": 1.25, "backdrop": "res://textures/pf/bg_longhouse.png",
		"wall": "planks", "top": "boards", "beam": "timber", "cap": ["edge_timber", 0.3, 0.03],
		"beam_edge": "edge_beam", "plank_edge": "edge_bridge", "door": "door",
	},
	"roofs": {
		"sky": Color(0.7, 0.77, 0.82), "ambient": Color(0.96, 0.9, 0.84), "ambient_energy": 0.75, "sun": 0.8,
		"paint_ambient": Color(1.0, 0.95, 0.86), "haze": Color(0.7, 0.77, 0.82), "fire": Color(1.0, 0.7, 0.4),
		"fire_gain": 0.5, "glow_gain": 1.1, "backdrop": "res://textures/pf/bg_fjord.png",
		"wall": "rock", "top": "turf", "beam": "timber", "cap": ["edge_turfroof", 0.62, 0.13],
		"beam_edge": "edge_timber", "plank_edge": "edge_bridge", "door": "door",
		"level": "res://textures/pf/lv_roofs.png", "terrace": 7.5,
	},
	"fjord": {
		"sky": Color(0.7, 0.77, 0.82), "ambient": Color(0.93, 0.93, 0.9), "ambient_energy": 0.75, "sun": 0.8,
		"paint_ambient": Color(1.0, 0.95, 0.86), "haze": Color(0.7, 0.77, 0.82), "fire": Color(1.0, 0.7, 0.4),
		"fire_gain": 0.5, "glow_gain": 1.1, "backdrop": "res://textures/pf/bg_fjord.png",
		"wall": "rock", "top": "turf", "beam": "timber", "cap": ["edge_grass", 0.62, 0.14],
		"beam_edge": "edge_timber", "plank_edge": "edge_bridge", "door": "arch",
		"level": "res://textures/pf/lv_fjord.png", "terrace": 7.5,
	},
	"ship": {
		"sky": Color(0.72, 0.76, 0.77), "ambient": Color(0.92, 0.94, 0.95), "ambient_energy": 0.8, "sun": 0.6,
		"paint_ambient": Color(0.96, 0.95, 0.92), "haze": Color(0.72, 0.76, 0.77), "fire": Color(1.0, 0.7, 0.4),
		"fire_gain": 0.5, "glow_gain": 1.1, "backdrop": "res://textures/pf/bg_sea.png",
		"wall": "hull", "top": "boards", "beam": "timber", "cap": ["edge_timber", 0.26, 0.02],
		"beam_edge": "edge_timber", "plank_edge": "edge_bridge", "door": "door", "open_ends": true,
		"level": "res://textures/pf/lv_ship.png",
	},
	"barrow": {
		"sky": Color(0.1, 0.13, 0.16), "ambient": Color(0.7, 0.78, 0.95), "ambient_energy": 0.6, "sun": 0.22,
		"paint_ambient": Color(0.36, 0.38, 0.4), "haze": Color(0.1, 0.13, 0.16), "fire": Color(1.0, 0.66, 0.36),
		"fire_gain": 2.1, "glow_gain": 1.3, "backdrop": "res://textures/pf/bg_barrow.png",
		"wall": "stone", "top": "stone", "beam": "stone", "cap": ["edge_moss", 0.5, 0.06],
		"beam_edge": "", "plank_edge": "edge_moss", "door": "arch",
		"level": "res://textures/pf/lv_barrow.png", "beams_ground": true, "terrace": 3.4,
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
## spikes, the way out, decorations, the background and the foreground.
static func build_level(root: Node3D, level: PlatformLevel) -> void:
	for job in build_jobs(root, level):
		while not job.call():
			pass


## The same as a list of small jobs to call in order, each well under a
## frame, so a level can be built a little per tick before its gate is
## reached (PlatformSection.work). A job returns false if it must be called
## again (its paintings are still being loaded).
static func build_jobs(root: Node3D, level: PlatformLevel, threaded := false) -> Array[Callable]:
	var t: Dictionary = THEMES[level.theme]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(level.name)
	var b := PfBatch.new(Vector2(level.width, level.height))
	var jobs: Array[Callable] = []
	var done := func(job: Callable) -> Callable:
		return func() -> bool:
			job.call()
			return true
	if threaded:
		# The big paintings are read from disk on another thread meanwhile.
		jobs.append(done.call(func() -> void: PfBatch.request(t)))
	var stage := _solids_stage(level, t)
	if stage:
		jobs.append(done.call(func() -> void: _stage(b, level, t)))
	for cy in range(1 if stage else -BELOW, level.height + 6):
		if t.has("level"):
			# The level's own painting, cell by cell, wherever it has paint: a
			# third of the row at a time (they are many).
			var across := level.width + 2 * EDGE
			for part in 3:
				jobs.append(done.call(_paint_row.bind(b, level, cy, -EDGE + across * part / 3, -EDGE + across * (part + 1) / 3)))
		jobs.append(done.call(_solid_row.bind(b, level, t, cy, stage)))
	jobs.append(done.call(func() -> void:
		_beams(b, level, t)
		_planks(b, level, t)))
	jobs.append(done.call(func() -> void:
		_stilts(b, level)
		_climbs(b, level, t)))
	jobs.append(done.call(func() -> void:
		for cell in level.find("^"):
			b.style()
			b.sprite("spikes", Rect2(cell.x - 0.02, cell.y - 0.04, 1.04, 0.62), 0.2)
		_exit(root, b, level.first("X"), t)
		for cell in level.find("h"):
			_hearth(root, b, cell, level.theme == "barrow")
		for cell in level.find("s"):
			_shield(b, cell, rng)
		for cell in level.find("t"):
			_torch(root, b, level, cell)))
	jobs.append(done.call(_dress.bind(b, level, rng)))
	jobs.append_array(b.commit_jobs(root, level, t))
	return jobs


## What the theme puts around the level: its background and foreground.
static func _dress(b: PfBatch, level: PlatformLevel, rng: RandomNumberGenerator) -> void:
	match level.theme:
		"longhouse":
			_longhouse(b, level, rng)
		"roofs":
			_outdoors(b, level, rng, true)
		"fjord":
			_outdoors(b, level, rng, false)
		"barrow":
			_barrow(b, level, rng)
		"ship":
			_ship(b, level, rng)


## A scrap of level with something in every band, for the game to draw
## once at the start: the GPU prepares the shaders then, not at the first gate.
static func warm_up() -> Node3D:
	var root := Node3D.new()
	build_level(root, PlatformLevel.parse({"name": "warm", "theme": "longhouse", "map": """
		....s.t...
		.S..h...X.
		##########
	"""}))
	# And a scrap of a level's own painting (any picture will do for the shader).
	var b := PfBatch.new(Vector2(10.0, 3.0))
	b.style(1.0)
	b.quad(PfBatch.LEVEL, Vector3.ZERO, Vector3.RIGHT, Vector3(1, 1, 0), Vector3.UP, Rect2(0, 0, 0.01, 0.01), 0)
	var look: Dictionary = THEMES.longhouse.duplicate()
	look["level"] = "res://textures/pf/pf_atlas.png"
	b.commit(root, PlatformLevel.parse({"name": "warm", "theme": "longhouse", "map": "S.X\n###"}), look)
	return root


## Solid ground in the picture: the level's own, the walls beyond its ends,
## and the ground going on below its bottom row (and above its top row).
static func _ground(level: PlatformLevel, cx: int, cy: int) -> bool:
	if cx < 0 or cx >= level.width:
		# (At sea there is nothing beyond the ends but the walls you cannot see.)
		return not THEMES[level.theme].get("open_ends", false)
	var c := level.at(cx, clampi(cy, 0, level.height - 1))
	# (In the burial mound the beams are slabs of the same stone.)
	return c == "#" or (c == "B" and THEMES[level.theme].get("beams_ground", false))


## The height of the ground under column cx if it stands on the bottom of
## the level (a cliff, not a ledge in the air), or -99. Such ground runs
## back from the play plane as a terrace (the theme's "terrace" m deep), so
## what stands behind the play plane stands on something.
static func _terrace(level: PlatformLevel, cx: int) -> int:
	if not _ground(level, cx, 0):
		return -99
	var cy := 0
	while cy < level.height and _ground(level, cx, cy):
		cy += 1
	return cy if cy < level.height else -99


## How deep inside the ground a cell lies: 0 at a face that is open above
## or to a side, up to 4.
static func _depth(level: PlatformLevel, cx: int, cy: int) -> int:
	var d := 4
	for i in range(1, 5):
		if not _ground(level, cx, cy + i) or not _ground(level, cx - i, cy) or not _ground(level, cx + i, cy):
			d = i - 1
			break
	return d


## The surface of a ground cell. Over the roofs the top of everything is a
## house of logs; under it, and everywhere else, the theme's own.
static func _surface(level: PlatformLevel, t: Dictionary, cx: int, cy: int) -> String:
	if level.theme == "roofs" and cx >= 0 and cx < level.width and cy >= 0:
		if not _ground(level, cx, cy + 1) or not _ground(level, cx, cy + 2):
			return "logs"
	if level.theme == "longhouse" and cy <= 0:
		return "timber"
	return t.wall


## True for a hall with a whole floor: the floor runs on towards the camera,
## like a stage, and there is no face under it.
static func _solids_stage(level: PlatformLevel, t: Dictionary) -> bool:
	var stage: bool = t.get("stage", false)
	for cx in level.width:
		stage = stage and level.at(cx, 0) == "#"
	return stage


## The level's own painting for row cy, columns `from` up to `to`.
static func _paint_row(b: PfBatch, level: PlatformLevel, cy: int, from: int, to: int) -> void:
	b.style(1.0)
	for at in range(from, to):
		b.level_cell(level.theme, at, cy, FRONT_Z)


## One row of the solid ground (rows from -BELOW, or 1 over a stage, to
## the level's height + 5).
static func _solid_row(b: PfBatch, level: PlatformLevel, t: Dictionary, cy: int, stage: bool) -> void:
	var w := level.width
	var h := level.height
	var cap: Array = t.cap
	var painted: bool = t.has("level")
	var terrace: float = t.get("terrace", 0.0)
	# Below the level the ground sinks into the dark (or the mist).
	var sink := clampf(-cy / float(BELOW), 0.0, 1.0)
	# One look at each cell of the row, then runs of the same kind.
	var kinds: Array[String] = []
	var depths := PackedInt32Array()
	for cx in range(-EDGE, w + EDGE):
		var solid := _ground(level, cx, cy)
		kinds.append(_surface(level, t, cx, cy) if solid else "")
		depths.append(_depth(level, cx, cy) if solid else -1)
	var i := 0
	while i < kinds.size():
		if painted and kinds[i] != "" and PfBatch.level_slot(level.theme, i - EDGE, cy) >= 0:
			i += 1
			continue
		if kinds[i] == "":
			i += 1
			continue
		var run := 1
		while i + run < kinds.size() and kinds[i + run] == kinds[i] and depths[i + run] == depths[i]:
			run += 1
		var bright := lerpf(1.0, 0.56, depths[i] / 4.0) * (1.0 - 0.55 * sink)
		b.style(bright, sink * 0.8, 1.0 - sink)
		b.wall(kinds[i], i - EDGE, cy, i - EDGE + run, cy + 1, FRONT_Z, 1.0)
		i += run
	if cy < 0 or cy >= h or (stage and cy == 0):
		return
	# Tops, undersides and ends, seen as the camera moves; and along the
	# front: the theme's edge on top, an ink line round the rest.
	var cx := -EDGE
	# (The level's painting has its own ink line, turf and shadows.)
	var inked := painted and cy < PfLevels.ROWS - PfLevels.BELOW
	while cx < w + EDGE:
		if not _ground(level, cx, cy):
			cx += 1
			continue
		var surface := _surface(level, t, cx, cy)
		# (A cliff's ends run back as far as its terrace.)
		var back := -terrace if terrace > 0.0 and _terrace(level, cx) > cy else BACK_Z
		if not _ground(level, cx - 1, cy):
			_cliff_end(b, surface, t.wall, cx, cy, back)
			if not inked:
				_ink(b, cx - 0.03, cy, cx + 0.03, cy + 1.0)
		if not _ground(level, cx + 1, cy):
			_cliff_end(b, surface, t.wall, cx + 1, cy, back)
			if not inked:
				_ink(b, cx + 0.97, cy, cx + 1.03, cy + 1.0)
		cx += 1
	for above: bool in [true, false]:
		cx = -EDGE
		while cx < w + EDGE:
			var open := _ground(level, cx, cy) and not _ground(level, cx, cy + (1 if above else -1))
			if above and cy == h - 1:
				open = false # the top row goes on upwards
			if not open:
				cx += 1
				continue
			var run := 1
			while cx + run < w + EDGE and _ground(level, cx + run, cy) \
					and not _ground(level, cx + run, cy + (1 if above else -1)):
				run += 1
			if above:
				var roof := _surface(level, t, cx, cy) == "logs"
				b.style(0.85)
				b.ground("turf" if roof else t.top, cx, cx + run, cy + 1, FRONT_Z, BACK_Z, 0.6)
				# The terrace behind it, sinking into the haze.
				var from := cx
				while terrace > 0.0 and from < cx + run:
					if _terrace(level, from) != cy + 1:
						from += 1
						continue
					var to := from
					while to < cx + run and _terrace(level, to) == cy + 1:
						to += 1
					var mid := lerpf(BACK_Z, -terrace, 0.45)
					b.style(0.5, 0.1)
					b.ground("turf" if roof else t.top, from, to, cy + 1, BACK_Z, mid, 0.9)
					b.style(0.45, 0.26)
					b.ground("turf" if roof else t.top, from, to, cy + 1, mid, -terrace, 0.9)
					from = to
				if not inked:
					# The edge hangs out over open ends.
					var out_l := 0.22 if not _ground(level, cx - 1, cy) else 0.0
					var out_r := 0.22 if not _ground(level, cx + run, cy) else 0.0
					var strip: Array = THEMES.roofs.cap if roof else cap
					if level.theme == "roofs" and not roof:
						strip = THEMES.fjord.cap
					b.style(1.0)
					b.sway = 0.03 if strip[0] == "edge_grass" else 0.0
					b.strip(strip[0], cx - out_l, cx + run + out_r, cy + 1 + strip[2], strip[1], FRONT_Z + 0.02,
						PfBatch.PLAY, true, 1.0)
					b.sway = 0.0
					if roof:
						_house_front(b, level, cx, cy, run)
					# Its shadow on the face below it.
					b.style(1.0, 0.0, 0.0, Color.BLACK, 0.5)
					b.sprite("fade", Rect2(cx, cy + 0.25, run, 0.75 - strip[1] * 0.3), FRONT_Z + 0.01, PfBatch.PLAY,
						false, 0.0, Rect2(0.0, 1.0, 1.0, -1.0))
			else:
				b.style(0.32)
				b.ground(_surface(level, t, cx, cy), cx, cx + run, cy, FRONT_Z, BACK_Z, 0.8)
				if not inked:
					_ink(b, cx, cy - 0.03, cx + run, cy + 0.035)
			cx += run


## The end of a piece of ground at x, row cy, seen from the side: as deep
## as the ground itself, and behind that the bare rock of its terrace,
## paler the further back.
static func _cliff_end(b: PfBatch, surface: String, rock: String, x: float, cy: int, back: float) -> void:
	b.style(0.55)
	b.side(surface, x, cy, cy + 1, FRONT_Z, BACK_Z)
	if back < BACK_Z:
		var mid := lerpf(BACK_Z, back, 0.45)
		b.style(0.52, 0.0)
		b.side(rock, x, cy, cy + 1, BACK_Z, mid)
		b.style(0.46, 0.1)
		b.side(rock, x, cy, cy + 1, mid, back)


## A hall's floor: boards from the far wall to well in front of the play
## plane, brightest where you walk, and the dark drop at its front edge.
static func _stage(b: PfBatch, level: PlatformLevel, t: Dictionary) -> void:
	var x0 := -EDGE - 6.0
	var x1 := level.width + EDGE + 6.0
	b.style(0.4)
	b.ground(t.top, x0, x1, 1.0, STAGE_Z, 0.0, 2.4, true)
	b.style(0.96)
	b.ground(t.top, x0, x1, 1.0, 0.0, FAR_Z, 0.45, true)
	b.style(0.2, 0.0, 0.3)
	b.wall(t.beam, x0, -8.0, x1, 1.0, STAGE_Z, 0.3)


## What makes a run of log wall under a turf roof a house: corner posts
## and a timber frame along it.
static func _house_front(b: PfBatch, level: PlatformLevel, cx: int, cy: int, run: int) -> void:
	var low := cy
	if _ground(level, cx, cy - 1) and _ground(level, cx + run - 1, cy - 1):
		low = cy - 1
	b.style(0.8)
	for x: float in [cx + 0.2, cx + run - 0.2]:
		b.column("post", x, low, cy + 0.75, 0.36, FRONT_Z + 0.012, PfBatch.PLAY)
	# More posts along a long wall, like a timber frame.
	var x := cx + 3.2
	while x < cx + run - 2.5:
		b.column("post", x, low, cy + 0.75, 0.3, FRONT_Z + 0.012, PfBatch.PLAY)
		x += 3.0


## A dark line along an edge of the play plane's face.
static func _ink(b: PfBatch, x0: float, y0: float, x1: float, y1: float, z := FRONT_Z + 0.015) -> void:
	b.style(1.0, 0.0, 0.0, INK)
	b.sprite("white", Rect2(x0, y0, x1 - x0, y1 - y0), z, PfBatch.PLAY)


## Runs of a character along each row: [x, y, length].
static func _runs(level: PlatformLevel, c: String) -> Array[Vector3i]:
	var runs: Array[Vector3i] = []
	for cy in level.height:
		var cx := 0
		while cx < level.width:
			if level.at(cx, cy) != c:
				cx += 1
				continue
			var run := 1
			while cx + run < level.width and level.at(cx + run, cy) == c:
				run += 1
			runs.append(Vector3i(cx, cy, run))
			cx += run
	return runs


## Beams: solid timber, carved along the front.
static func _beams(b: PfBatch, level: PlatformLevel, t: Dictionary) -> void:
	if t.get("beams_ground", false):
		return
	for r in _runs(level, "B"):
		var x0 := float(r.x)
		var x1 := float(r.x + r.z)
		var y := float(r.y)
		b.style(0.8)
		b.wall(t.beam, x0, y, x1, y + 1.0, BEAM_Z, 0.8)
		b.style(0.95)
		b.ground(t.top, x0, x1, y + 1.0, BEAM_Z, -BEAM_Z, 0.6)
		b.style(0.3)
		b.ground(t.beam, x0, x1, y, BEAM_Z, -BEAM_Z, 0.8)
		b.style(0.5)
		if level.at(r.x - 1, r.y) != "B" and level.at(r.x - 1, r.y) != "#":
			b.side(t.beam, x0, y, y + 1.0, BEAM_Z, -BEAM_Z)
		if level.at(r.x + r.z, r.y) != "B" and level.at(r.x + r.z, r.y) != "#":
			b.side(t.beam, x1, y, y + 1.0, BEAM_Z, -BEAM_Z)
		b.style(1.0)
		if t.beam_edge != "":
			b.strip(t.beam_edge, x0 - 0.06, x1 + 0.06, y + 1.02, 1.04, BEAM_Z + 0.01, PfBatch.PLAY, true)
		else:
			# A slab of the theme's stone, with its edge on top.
			var cap: Array = t.cap
			b.strip(cap[0], x0 - 0.15, x1 + 0.15, y + 1.0 + cap[2], cap[1], BEAM_Z + 0.02, PfBatch.PLAY, true)
			_ink(b, x0, y - 0.03, x1, y + 0.035, BEAM_Z + 0.015)
			_ink(b, x0 - 0.03, y, x0 + 0.03, y + 1.0, BEAM_Z + 0.015)
			_ink(b, x1 - 0.03, y, x1 + 0.03, y + 1.0, BEAM_Z + 0.015)


## Planks: a thin deck you can jump up through, its boards seen end-on. A
## long one with nothing under it is a rope bridge: its boards hang a
## little, each its own way, between posts with a rope rail.
static func _planks(b: PfBatch, level: PlatformLevel, t: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(level.name) + 5
	for r in _runs(level, "="):
		var x0 := float(r.x)
		var x1 := float(r.x + r.z)
		var y := r.y + 1.0
		b.style(0.95)
		b.ground(t.top, x0, x1, y, BEAM_Z, -BEAM_Z, 0.6)
		var edge: String = t.plank_edge
		var height := 0.4 if edge == "edge_bridge" else 0.42
		# How far down the ground is under each end, and whether it hangs free.
		var free := r.z >= 3
		for cx in range(r.x, r.x + r.z):
			for i in range(1, 4):
				var c := level.at(cx, r.y - i)
				free = free and c != "#" and c != "B"
		# (A bridge hangs between two things: with a loose end it is a deck on posts.)
		var held := "#BH".contains(level.at(r.x - 1, r.y)) and "#BH".contains(level.at(r.x + r.z, r.y))
		if free and held and level.theme != "longhouse":
			_rope_bridge(b, rng, x0, x1, y)
			continue
		b.style(1.0)
		b.strip(edge, x0 - 0.12, x1 + 0.12, y + 0.05, height, BEAM_Z + 0.01, PfBatch.PLAY, true)
		# What holds it: posts down to the ground if it is near, chains or
		# ropes from above if not.
		for x: float in [x0 + 0.25, x1 - 0.25]:
			var cx := floori(x)
			var down := 0
			for i in range(1, 13):
				var c := level.at(cx, r.y - i)
				if c == "#" or c == "B" or c == "=":
					down = i
					break
			b.style(0.85)
			if down > 1:
				b.column("post", x, r.y - down + 1.0, y - 0.2, 0.34, -BEAM_Z + 0.05)
			elif down == 0:
				var up := 0
				for i in range(1, 12):
					var c := level.at(cx, r.y + i)
					if c == "#" or c == "B":
						up = i
						break
				var hang := "chain" if level.theme == "barrow" or level.theme == "longhouse" else "rope"
				b.style(0.85)
				if up > 0:
					b.column(hang, x, y - 0.1, r.y + up + 0.2, 0.2 if hang == "chain" else 0.22, -BEAM_Z + 0.05,
						-1, 0.0, 0.05, 0.5)
				else:
					# Nothing under it and nothing over it: tall stilts, down out of sight.
					b.column("post", x, -6.0, y - 0.2, 0.34, -BEAM_Z + 0.05)


## A rope bridge from x0 to x1 with its deck at y: boards one by one, sagging
## a little (you still walk on the level line), a post at each end and a
## rope rail hanging between them, behind where you walk.
static func _rope_bridge(b: PfBatch, rng: RandomNumberGenerator, x0: float, x1: float, y: float) -> void:
	var length := x1 - x0
	var sag := minf(0.05 + length * 0.018, 0.16)
	var x := x0 - 0.1
	while x < x1 + 0.05:
		var wide := rng.randf_range(0.42, 0.56)
		var k := clampf((x + wide * 0.5 - x0) / length, 0.0, 1.0)
		var drop := sag * 4.0 * k * (1.0 - k)
		# A slice of the painted deck: each board from somewhere else along it.
		var from := rng.randf_range(0.16, 0.74)
		b.style(rng.randf_range(0.86, 1.04))
		b.sprite("edge_bridge", Rect2(x, y + 0.06 - 0.4 - drop + rng.randf_range(-0.02, 0.02), wide + 0.03, 0.4),
			BEAM_Z + 0.01, PfBatch.PLAY, false, rng.randf_range(-0.07, 0.07), Rect2(from, 0.0, 0.07, 1.0))
		x += wide
	# The posts and the rail, behind the deck.
	var z := -BEAM_Z + 0.04
	b.style(0.9)
	for px: float in [x0 + 0.12, x1 - 0.12]:
		b.column("post", px, y - 0.5, y + 1.05, 0.3, z)
	for rail: Array in [[1.0, 0.42], [0.55, 0.3]]:
		var steps := maxi(4, int(length * 1.5))
		var last := Vector2(x0 + 0.12, y + rail[0])
		for i in range(1, steps + 1):
			var k := float(i) / steps
			var at := Vector2(lerpf(x0 + 0.12, x1 - 0.12, k), y + rail[0] - rail[1] * 4.0 * k * (1.0 - k))
			_rope(b, last, at, z + 0.01)
			last = at
	# Ropes down from the rail to the deck.
	var hx := x0 + 0.9
	while hx < x1 - 0.6:
		var k := (hx - x0) / length
		var top := y + 1.0 - 0.42 * 4.0 * k * (1.0 - k)
		_rope(b, Vector2(hx, y - 0.1 - sag * 4.0 * k * (1.0 - k)), Vector2(hx, top), z, 0.05)
		hx += 0.9


## A straight piece of rope from a to b at depth z.
static func _rope(b: PfBatch, from: Vector2, to: Vector2, z: float, width := 0.075) -> void:
	var mid := (from + to) * 0.5
	var length := from.distance_to(to) + 0.03
	b.sprite("rope", Rect2(mid.x - width * 0.5, mid.y - length * 0.5, width, length), z, -1, false,
		(to - from).angle() - PI / 2.0, Rect2(0.2, 0.05, 0.6, 0.3))


## Nothing solid hangs in the air: a ledge or a beam that neither stands on
## the ground nor hangs from the roof gets timber posts under it, down to
## whatever lies below (behind where you walk).
static func _stilts(b: PfBatch, level: PlatformLevel) -> void:
	var solid := "#B"
	for cy in range(1, level.height):
		var cx := 0
		while cx < level.width:
			if not solid.contains(level.at(cx, cy)) or solid.contains(level.at(cx, cy - 1)):
				cx += 1
				continue
			var x0 := cx
			var roofed := true ## every cell of it goes on up to the roof
			while cx < level.width and solid.contains(level.at(cx, cy)) and not solid.contains(level.at(cx, cy - 1)):
				var up := cy
				while up < level.height and solid.contains(level.at(cx, up)):
					up += 1
				roofed = roofed and up >= level.height
				cx += 1
			if roofed:
				continue
			# A post near each end, and more along a long one.
			var spots: Array[float] = [(x0 + cx) * 0.5]
			if cx - x0 >= 2:
				spots = [x0 + 0.35, cx - 0.35]
				var between := x0 + 5.0
				while between < cx - 3.0:
					spots.append(between + 0.5)
					between += 5.0
			for spot in spots:
				var px := spot
				# (Never through a gate, a ladder or a rope: beside it instead.)
				if "GKH|".contains(level.at(floori(px), cy - 1)):
					px = x0 - 0.3 if spot < (x0 + cx) * 0.5 else cx + 0.3
				var col := floori(px)
				for down in range(1, 13):
					var c := level.at(col, cy - down)
					if cy - down < 0:
						break
					if c == "#" or c == "B" or c == "=":
						if down > 1:
							b.style(0.8)
							b.column("post", px, cy - down + 1.0, cy + 0.15, 0.36, -0.55)
						break


## Ladders, and ropes hanging from a beam.
static func _climbs(b: PfBatch, level: PlatformLevel, t: Dictionary) -> void:
	for cell in level.find("H"):
		if level.at(cell.x, cell.y + 1) == "H":
			continue
		var low := cell.y
		while level.at(cell.x, low - 1) == "H":
			low -= 1
		b.style(1.0)
		b.column("ladder", cell.x + 0.5, low, cell.y + 1.12, 0.92, -0.3, -1, 0.0, 0.03, 0.92)
	for cell in level.find("|"):
		if level.at(cell.x, cell.y + 1) == "|":
			continue
		var low := cell.y
		while level.at(cell.x, low - 1) == "|":
			low -= 1
		var x := cell.x + 0.5
		var top := cell.y + 1.0
		# The knot at its end, the rope above it, and the beam it hangs from.
		var width := 0.5
		var knot := width / PfAtlas.aspect("rope") * 0.36
		b.style(1.0)
		b.column("rope", x, low + knot - 0.02, top, width, -0.25, -1, 0.0, 0.04, 0.5)
		b.sprite("rope", Rect2(x - width * 0.5, low, width, knot), -0.25, -1, false, 0.0, Rect2(0.0, 0.64, 1.0, 0.36))
		if level.at(cell.x, cell.y + 1) != "#" and level.at(cell.x, cell.y + 1) != "B":
			b.strip("edge_timber", x - 1.1, x + 1.1, top + 0.3, 0.34, -0.3)


## The way out: a doorway full of light.
static func _exit(root: Node3D, b: PfBatch, cell: Vector2i, t: Dictionary) -> void:
	var door: String = t.door
	var foot := Vector2(cell.x + 0.5, cell.y - 0.05)
	b.style(1.0)
	b.stand(door, foot, 3.0, -0.8)
	b.style(1.0, 0.0, 1.0, Color(1.0, 0.85, 0.55), 0.55)
	b.stand(door + "_glow", foot, 3.0, -0.79, PfBatch.FIRE)
	b.style(1.0, 0.0, 0.3, Color(1.0, 0.75, 0.4), 0.4)
	b.sprite("glow", Rect2(foot.x - 2.6, foot.y - 1.0, 5.2, 5.2), -0.78, PfBatch.FIRE)
	b.light(Vector2(foot.x, foot.y + 1.4), 5.0, 0.9)
	_lamp(root, Vector3(foot.x, foot.y + 1.5, 1.0), Color(1.0, 0.8, 0.5), 5.0, 1.2, false)


## A lamp for the characters (the painted picture has its light baked in).
static func _lamp(root: Node3D, at: Vector3, colour: Color, reach: float, energy: float, flicker := true) -> void:
	var lamp := OmniLight3D.new()
	lamp.light_color = colour
	lamp.omni_range = reach
	lamp.light_energy = energy
	lamp.position = at
	if flicker:
		lamp.set_script(load("res://scripts/platformer/flicker.gd"))
	root.add_child(lamp)


## A flame with its halo, at `at` (the foot of the flame).
static func _flame(b: PfBatch, picture: String, at: Vector2, height: float, z: float, halo := 1.0) -> void:
	var band := PfBatch.FIRE_BACK if z < PfBatch.BEHIND else PfBatch.FIRE
	b.style(1.0, 0.0, 1.0)
	b.sway = 0.07 * height
	var width := height * PfAtlas.aspect(picture)
	b.sprite(picture, Rect2(at.x - width * 0.5, at.y, width, height), z, band, false, 0.0,
		Rect2(0.0, 0.0, 1.0, 1.0), 1.0)
	b.sway = 0.0
	b.style(1.0, 0.0, 0.6, Color(1.0, 0.5, 0.18), 0.25 * halo)
	var r := height * 2.6
	b.sprite("glow", Rect2(at.x - r, at.y + height * 0.4 - r, r * 2.0, r * 2.0), z + 0.01, band)


## The fire in the middle of the hall, with its smoke.
static func _hearth(root: Node3D, b: PfBatch, cell: Vector2i, brazier := false) -> void:
	var foot := Vector2(cell.x + 0.5, cell.y - 0.06)
	b.style(1.0)
	if brazier:
		# An iron bowl of fire on three legs.
		b.stand("brazier", foot, 1.05, -0.7)
		_flame(b, "fire", foot + Vector2(0.0, 0.8), 1.2, -0.68, 1.4)
		b.light(Vector2(foot.x, foot.y + 1.3), 8.0, 1.3)
		_lamp(root, Vector3(foot.x, foot.y + 1.6, 1.0), Color(1.0, 0.6, 0.3), 8.0, 1.8)
		return
	var width := b.stand("hearth", foot, 0.95, -0.7)
	b.style(1.0, 0.0, 1.0, Color(1.0, 0.8, 0.5), 0.7)
	b.sprite("hearth_glow", Rect2(foot.x - width * 0.5, foot.y, width, 0.95), -0.69, PfBatch.FIRE)
	_flame(b, "fire", foot + Vector2(0.0, 0.3), 1.5, -0.68, 1.5)
	# Smoke rising, thinner as it goes.
	for i in 5:
		# (Added to the picture, like the fire: smoke with the light in it.)
		b.style(1.0, 0.0, 0.0, Color(0.5, 0.4, 0.3), 0.1 - i * 0.015)
		b.sway = 0.25 + i * 0.12
		var size := 1.6 + i * 0.9
		b.sprite("mist", Rect2(foot.x - size * 0.5 + (i % 2) * 0.3, foot.y + 1.6 + i * 1.5, size, size * 0.9), -1.0,
			PfBatch.FIRE_BACK, i % 2 == 1, 0.0, Rect2(0.0, 0.0, 1.0, 1.0), 1.0, 0.6)
	b.sway = 0.0
	b.light(Vector2(foot.x, foot.y + 0.9), 9.5, 1.5)
	_lamp(root, Vector3(foot.x, foot.y + 1.2, 1.0), Color(1.0, 0.6, 0.3), 9.0, 2.0)


static func _shield(b: PfBatch, cell: Vector2i, rng: RandomNumberGenerator) -> void:
	b.style(0.95)
	var picture: String = ["shield_a", "shield_b", "shield_c"][rng.randi_range(0, 2)]
	b.stand(picture, Vector2(cell.x + 0.5, cell.y - 0.1), 1.2, -1.32)


## A torch on the wall, or on a post of its own where there is no wall.
static func _torch(root: Node3D, b: PfBatch, level: PlatformLevel, cell: Vector2i) -> void:
	var x := cell.x + 0.5
	var y := cell.y + 0.15
	if level.theme != "longhouse":
		# A post from the ground below (or out of the depths) to hold it.
		var low := cell.y - 9
		for i in range(1, 10):
			var c := level.at(cell.x, cell.y - i)
			if c == "#" or c == "B" or c == "=":
				low = cell.y - i + 1
				break
		b.style(0.6)
		b.column("post", x + 0.16, low, y + 0.95, 0.42, -1.12)
	b.style(1.0)
	b.sprite("torch", Rect2(x - 0.3, y, 0.55, 0.85), -1.05)
	_flame(b, "flame", Vector2(x - 0.12, y + 0.72), 0.62, -1.04)
	b.light(Vector2(x, y + 0.9), 6.5, 1.0)
	_lamp(root, Vector3(x, y + 1.0, 0.5), Color(1.0, 0.65, 0.35), 5.0, 1.0)


## The far painting, in mirrored copies side by side at depth z, `height` m
## tall from y0, wide enough for every place the camera can stand.
static func _backdrop(b: PfBatch, level: PlatformLevel, z: float, y0: float, height: float, haze: float,
		bright := 1.0) -> void:
	var width := height * 2048.0 / 768.0
	var reach := 10.0 * (14.0 - z) / 14.0 + 2.0
	var x := -reach
	var flip := false
	b.style(bright, haze, 0.0)
	while x < level.width + reach:
		var u0 := 1.0 if flip else 0.0
		b.quad(PfBatch.BACKDROP, Vector3(x, y0, z), Vector3(x + width, y0, z), Vector3(x + width, y0 + height, z),
			Vector3(x, y0 + height, z), Rect2(u0, 0.002, 1.0 - 2.0 * u0, 0.996), 0)
		x += width
		flip = not flip


## A bank of fog (or smoke) drifting at depth z.
static func _mist(b: PfBatch, at: Vector2, size: Vector2, z: float, colour: Color, alpha: float, flip := false) -> void:
	b.style(1.0, 0.0, 0.25, colour, alpha)
	b.sway = 0.5
	b.sprite("mist", Rect2(at.x - size.x * 0.5, at.y - size.y * 0.5, size.x, size.y), z, -1, flip, 0.0,
		Rect2(0.0, 0.0, 1.0, 1.0), 1.0, 0.7)
	b.sway = 0.0


## The highest ground under x (the top of the lowest solid run), or -99.
static func _floor_at(level: PlatformLevel, cx: int) -> int:
	for cy in level.height:
		var c := level.at(cx, cy)
		if (c == "#" or c == "B") and not _ground(level, cx, cy + 1) and level.at(cx, cy + 1) != "B":
			return cy + 1
	return -99


## Something dark in the foreground, standing on `foot`. Only below the
## floor line or above the ceiling does it show: the shader keeps it off
## everywhere someone can stand.
static func _front(b: PfBatch, picture: String, foot: Vector2, height: float, t: Dictionary, flip := false,
		z := 2.6) -> void:
	var dark: Color = t.haze
	var dim := 0.17 + 0.06 * dark.get_luminance()
	b.style(1.0, 0.0, 0.0, Color(dim + dark.r * 0.1, dim + dark.g * 0.1, dim + dark.b * 0.1), 0.97)
	b.stand(picture, foot, height, z, PfBatch.FRONT, flip)


## Inside the longhouse: walls with shields between carved pillars, benches
## and barrels further in, and the far wall in the smoke.
static func _longhouse(b: PfBatch, level: PlatformLevel, rng: RandomNumberGenerator) -> void:
	var t: Dictionary = THEMES.longhouse
	var w := level.width
	var h := level.height
	# The far wall: its floor line meets the floor that runs back to it.
	var tall := h + 4.0
	_backdrop(b, level, FAR_Z, 1.0 - 0.2 * tall, tall, 0.25, 0.9)
	# Further in: benches, barrels and chests along the floor.
	var x := 2.0
	while x < w:
		var picture: String = ["bench", "barrel", "bench", "chest", "barrel"][rng.randi_range(0, 4)]
		var z := rng.randf_range(-5.2, -3.4)
		b.style(0.7, 0.22, 0.75)
		b.stand(picture, Vector2(x, 1.0), {"bench": 1.25, "barrel": 1.15, "chest": 0.85}[picture], z, -1,
			rng.randf() < 0.5)
		x += rng.randf_range(3.5, 7.0)
	# Wall panels behind the shields, with furs and weapons hung on them.
	var panels: Array[Vector2] = []
	for cell in level.find("s"):
		panels.append(Vector2(cell.x + 0.5 - 1.7, cell.x + 0.5 + 1.7))
	for p in panels:
		b.style(0.86, 0.0, 1.0)
		b.wall("planks", p.x, 1.0, p.y, h, -1.4, 0.8)
		b.style(0.8)
		for px: float in [p.x, p.y]:
			b.column("post", px, 1.0, h, 0.5, -1.36)
		if rng.randf() < 0.6:
			b.style(0.9)
			b.stand("fur" if rng.randf() < 0.5 else "weapons", Vector2((p.x + p.y) * 0.5, 1.7), 1.5, -1.34)
	# Carved pillars with glowing runes, and a carved beam under the roof.
	x = 4.5
	while x < w:
		if level.at(int(x), 1) != "#":
			b.style(1.0)
			b.column("post", x, 5.6, h, 0.62, -1.28)
			b.stand("pillar", Vector2(x, 0.98), 5.2, -1.26)
			b.style(1.0, 0.0, 1.0, Color(1.0, 0.82, 0.45), 0.4)
			b.stand("pillar_glow", Vector2(x, 0.98), 5.2, -1.25, PfBatch.FIRE_BACK)
			b.light(Vector2(x, 3.6), 2.6, 0.45)
		x += 9.0
	b.style(0.9)
	b.strip("edge_beam", -EDGE, w + EDGE, h - 1.0, 0.8, -1.22, -1, false)
	# The foreground: dark posts from the floor to the roof, which fade away
	# in the middle of the screen, where you are.
	x = rng.randf_range(5.0, 9.0)
	while x < w:
		b.style(1.0, 0.0, 1.0, Color(0.11, 0.07, 0.05), 0.96)
		b.column("post", x, -1.0, h + 3.0, 0.8, 3.4, PfBatch.FRONT)
		x += rng.randf_range(11.0, 15.0)
	# And under the floor line: barrels, benches, a chest.
	x = rng.randf_range(1.0, 5.0)
	while x < w:
		# (They stand lower, in front of the floor's edge, so their tops stay
		# under the floor line however the camera stands.)
		var picture: String = ["barrel", "barrel", "bench", "chest", "barrel"][rng.randi_range(0, 4)]
		var height: float = {"barrel": 1.2, "bench": 1.05, "chest": 0.85}[picture]
		_front(b, picture, Vector2(x, 1.6 - height), height, t, rng.randf() < 0.5, STAGE_Z + 0.5 + rng.randf() * 0.8)
		x += rng.randf_range(2.5, 6.0)


## Over the roofs and along the fjord, like docs/references/
## 25d_klipper_gresstak.jpg: the fjord and its layered cliffs far away,
## cliffs with waterfalls in the mist, pines and turf-roof houses behind the
## play plane, and on it rune stones, rope railings, boulders and barrels.
static func _outdoors(b: PfBatch, level: PlatformLevel, rng: RandomNumberGenerator, houses: bool) -> void:
	var t: Dictionary = THEMES[level.theme]
	var w := level.width
	var mist: Color = Color(0.88, 0.91, 0.93)
	_backdrop(b, level, -42.0, -15.0, 44.0, 0.0, 1.0)
	# Cliffs far off, rising out of the mist, a waterfall down some of them.
	var x := -30.0
	while x < w + 40.0:
		# (Their feet far below anything the camera can see.)
		var tall := rng.randf_range(24.0, 33.0)
		b.style(0.9, 0.66, 0.0)
		b.stand("cliff_fall" if rng.randf() < 0.6 else "cliff", Vector2(x, -22.0), tall, -26.0, -1, rng.randf() < 0.5)
		x += rng.randf_range(14.0, 26.0)
	# Nearer: cliffs with houses and pines on them, and one bank of mist at their feet.
	x = -14.0
	while x < w + 22.0:
		var tall := rng.randf_range(15.5, 20.5)
		b.style(0.85, 0.5, 0.0)
		b.stand("cliff_fall" if rng.randf() < 0.5 else "cliff", Vector2(x, -16.0), tall, -14.0, -1, rng.randf() < 0.5)
		x += rng.randf_range(12.0, 22.0)
	x = -10.0
	while x < w + 30.0:
		_mist(b, Vector2(x, rng.randf_range(-6.5, -3.5)), Vector2(44.0, 9.0), -11.0, mist, 0.55, rng.randf() < 0.5)
		x += 30.0
	# Just behind the play plane: pines, and houses where there is ground to
	# stand on.
	x = -8.0
	while x < w + 10.0:
		# Only on a terrace (ground that runs back from the play plane), and
		# for a house only where the terrace is level all the way under it:
		# nothing stands on mist.
		var cx := floori(x)
		var floor_y := _terrace(level, cx)
		var room := 0
		while room < 3 and _terrace(level, cx - room - 1) == floor_y and _terrace(level, cx + room + 1) == floor_y:
			room += 1
		var z := rng.randf_range(-6.3, -2.0)
		var haze := 0.06 + (-z - 2.0) * 0.05
		var foot := Vector2(x, floor_y - 0.04)
		var pick := rng.randf()
		if floor_y < 0 or room < 1:
			x += rng.randf_range(1.5, 3.0)
			continue
		if pick < (0.4 if houses else 0.22) and room >= 3:
			z = minf(z, -2.6)
			b.style(0.95, haze, 0.0)
			b.stand("house", foot, rng.randf_range(3.4, 4.4), z, -1, rng.randf() < 0.5)
		else:
			b.style(0.92, haze, 0.0)
			b.sway = 0.05
			b.stand(["spruce_a", "spruce_b", "spruce_c"][rng.randi_range(0, 2)], foot, rng.randf_range(5.0, 9.0), z, -1,
				rng.randf() < 0.5, 1.0)
			b.sway = 0.0
		x += rng.randf_range(2.6, 6.0)
	# On the ground just behind where you walk: every stretch of floor gets
	# its own things, more of them the longer it is.
	for cy in level.height:
		var cx := 0
		while cx < w:
			if not (_ground(level, cx, cy) and not _ground(level, cx, cy + 1) and level.at(cx, cy + 1) != "B"):
				cx += 1
				continue
			var run := 1
			while cx + run < w and _ground(level, cx + run, cy) and not _ground(level, cx + run, cy + 1):
				run += 1
			_dress_floor(b, level, rng, cx, cy + 1, run, houses)
			cx += run
	# The depths: mist rising behind the play plane.
	x = -6.0
	while x < w + 10.0:
		_mist(b, Vector2(x, rng.randf_range(-3.5, -2.0)), Vector2(26.0, 6.0), -1.6, mist, 0.42, rng.randf() < 0.5)
		x += 16.0
	# The foreground, dark: pine boughs hanging in from above.
	x = rng.randf_range(4.0, 12.0)
	while x < w:
		_front(b, "bough", Vector2(x, level.height - rng.randf_range(1.0, 3.0)), 3.2, t, rng.randf() < 0.5)
		x += rng.randf_range(14.0, 24.0)


## What stands on a stretch of floor out of doors, from cell cx, `run`
## cells long, its top at y: behind where you walk, so nothing is in the way.
static func _dress_floor(b: PfBatch, level: PlatformLevel, rng: RandomNumberGenerator, cx: int, y: int, run: int,
		houses: bool) -> void:
	var x0 := float(cx)
	var x1 := float(cx + run)
	var open_l := not _ground(level, cx - 1, y - 1) and level.at(cx - 1, y - 1) != "=" and level.at(cx - 1, y - 1) != "H"
	var open_r := not _ground(level, cx + run, y - 1) and level.at(cx + run, y - 1) != "=" \
			and level.at(cx + run, y - 1) != "H"
	var foot := y - 0.06
	# A rope railing at an open end (not where the way goes on over a bridge).
	if run >= 4:
		if open_l and rng.randf() < 0.75:
			b.style(0.95)
			b.stand("ropefence", Vector2(x0 + 1.25, foot), 0.95, -0.7)
		if open_r and rng.randf() < 0.75:
			b.style(0.95)
			b.stand("ropefence", Vector2(x1 - 1.25, foot), 0.95, -0.7, -1, true)
	# Things along it.
	var x := x0 + rng.randf_range(0.4, 1.6) + (2.4 if run >= 4 else 0.0)
	var end := x1 - (2.6 if run >= 4 else 0.3)
	while x < end:
		if level.at(int(x), y) == ".":
			var pick := rng.randf()
			b.style(0.95)
			if pick < 0.14:
				var picture: String = ["runestone_a", "runestone_b", "runestone_c"][rng.randi_range(0, 2)]
				b.stand(picture, Vector2(x, foot), 1.55, -0.9)
				b.style(1.0, 0.0, 0.4, Color(1.0, 0.8, 0.4), 0.75)
				b.stand(picture + "_glow", Vector2(x, foot), 1.55, -0.89, PfBatch.FIRE)
			elif pick < 0.3:
				b.stand("boulders", Vector2(x, foot), rng.randf_range(0.7, 1.1), -0.85, -1, rng.randf() < 0.5)
			elif pick < 0.42:
				b.stand("barrel", Vector2(x, foot), 1.0, -0.8)
				if rng.randf() < 0.5:
					b.stand("shield_%s" % ["a", "b", "c"][rng.randi_range(0, 2)], Vector2(x + 0.75, foot - 0.05), 0.85, -0.78)
			elif pick < 0.5:
				b.stand("crate", Vector2(x, foot), 0.8, -0.85)
				if rng.randf() < 0.5:
					b.stand("crate", Vector2(x + 0.3, foot + 0.78), 0.6, -0.86)
			else:
				b.sway = 0.04
				b.stand("grass" if rng.randf() < 0.6 else "fern", Vector2(x, y - 0.08), rng.randf_range(0.45, 0.8), -0.8,
					-1, rng.randf() < 0.5, 1.0)
				b.sway = 0.0
		x += rng.randf_range(1.1, 2.6)


## Longships on the fjord, like docs/references/25d_vikingskip.jpg: every
## hull has a dragon prow at its bow and a curled stern, shields along the
## rail and a mast with its furled sail where its ladder is; painted waves
## round them, cliffs in the mist behind, and rigging in the foreground.
static func _ship(b: PfBatch, level: PlatformLevel, rng: RandomNumberGenerator) -> void:
	var t: Dictionary = THEMES.ship
	var w := level.width
	var sea := Color(0.16, 0.25, 0.25)
	var foam := Color(0.9, 0.94, 0.94)
	var water := 1.35 ## the waterline
	_backdrop(b, level, -34.0, -11.5, 42.0, 0.0, 1.0)
	var x := -10.0
	while x < w + 24.0:
		_mist(b, Vector2(x, water + rng.randf_range(1.0, 4.0)), Vector2(44.0, 8.0), -18.0, foam, 0.5, rng.randf() < 0.5)
		x += 32.0
	# Other ships under sail, further out.
	x = rng.randf_range(4.0, 20.0)
	while x < w + 10.0:
		var z := rng.randf_range(-13.0, -7.0)
		b.style(0.92, 0.12 - z * 0.025, 0.0)
		b.stand("longship", Vector2(x, water - 0.5 + z * 0.14), 4.6, z, -1, rng.randf() < 0.3)
		x += rng.randf_range(22.0, 40.0)
	# The sea: rows of painted waves rolling behind the ships and in front,
	# nearer rows darker and bigger, over plain water.
	b.style(1.0, 0.2, 0.0, sea)
	b.sprite("white", Rect2(-40.0, -12.0, w + 80.0, water + 11.6), -1.3)
	_sea(b, w, water + 0.35, 2.2, -1.28, 0.95, 0.12, 0.0)
	_waves(b, w, water + 0.12, 0.7, -1.25, 0.85, 0.1, 2.3, 0.55)
	# In front: the painted water in rows, each nearer one lower and darker.
	b.style(1.0, 0.0, 0.0, Color(0.1, 0.16, 0.16), 1.0)
	b.sprite("white", Rect2(-40.0, -12.0, w + 80.0, water + 9.0), FRONT_Z + 0.3, PfBatch.PLAY)
	_sea(b, w, water + 0.12, 2.4, FRONT_Z + 0.31, 0.92, 0.0, 3.0)
	_waves(b, w, water + 0.03, 0.8, FRONT_Z + 0.32, 0.9, 0.0, 1.2, 0.7)
	_sea(b, w, water - 1.5, 3.2, FRONT_Z + 0.9, 0.74, 0.0, 11.0)
	_sea(b, w, water - 3.6, 4.4, FRONT_Z + 1.6, 0.55, 0.0, 5.0)
	# Each hull.
	for r in _runs(level, "#"):
		if r.y != 0:
			continue
		var x0 := float(r.x)
		var x1 := float(r.x + r.z)
		var deck := 0.0
		while level.at(r.x, int(deck)) == "#":
			deck += 1.0
		b.style(1.0)
		b.sprite("prow", Rect2(x0 - 2.5, deck - 2.4, 2.7, 6.6), FRONT_Z - 0.02, PfBatch.PLAY)
		# (The stern's painting has a piece of hull under it: its top alone.)
		b.sprite("stern", Rect2(x1 - 0.5, deck - 1.3, 2.7, 4.7), FRONT_Z - 0.02, PfBatch.PLAY, true, 0.0,
			Rect2(0.0, 0.0, 0.86, 0.66))
		# Shields along the side, under the rail.
		var sx := x0 + 1.2
		while sx < x1 - 0.8:
			if level.at(int(sx), int(deck) - 1) == "#" and level.at(int(sx), int(deck)) != "#":
				b.style(0.8, 0.0, 1.0, Color(1.0, 0.86, 0.72))
				b.stand(["shield_a", "shield_b", "shield_c"][rng.randi_range(0, 2)], Vector2(sx, deck - 1.2), 0.98,
					FRONT_Z + 0.025, PfBatch.PLAY)
			sx += 1.45
		# Cargo on the deck behind where you walk.
		var at := x0 + rng.randf_range(1.5, 3.0)
		while at < x1 - 1.5:
			var cy := int(deck)
			if level.at(int(at), cy) == "." and level.at(int(at), cy - 1) == "#":
				var picture: String = ["barrel", "chest", "barrel", "crate"][rng.randi_range(0, 3)]
				b.style(0.92)
				b.stand(picture, Vector2(at, deck - 0.03), 1.05 if picture == "barrel" else 0.8, -0.75, -1, rng.randf() < 0.5)
				if rng.randf() < 0.4:
					b.stand("barrel", Vector2(at + 0.8, deck - 0.03), 0.95, -0.8)
			at += rng.randf_range(2.2, 5.0)
	# A mast with its furled sail behind every ladder.
	for cell in level.find("H"):
		if level.at(cell.x, cell.y - 1) == "H":
			continue
		var foot := Vector2(cell.x + 0.5, cell.y - 0.1)
		b.style(1.0)
		b.stand("mast", foot, 13.0, -0.6)
	# The foreground: rigging hanging down from above.
	x = rng.randf_range(2.0, 8.0)
	while x < w:
		_front(b, "rigging", Vector2(x, 7.0 + rng.randf_range(0.0, 3.0)), rng.randf_range(5.0, 7.0), t, rng.randf() < 0.5)
		x += rng.randf_range(9.0, 16.0)


## A row of painted waves across the level at depth z, their crests about
## `top`, `scale` times their painted size, rolling a little.
static func _waves(b: PfBatch, w: int, top: float, scale: float, z: float, bright: float, haze: float,
		shift: float, alpha := 1.0) -> void:
	var tall := 0.62 * scale
	var wide := tall * PfAtlas.aspect("wave") * 0.86
	var band := -1 if z < FRONT_Z else PfBatch.PLAY
	var x := -40.0 - shift
	b.style(bright, haze, 0.0, Color(0.8, 0.9, 0.88), alpha)
	b.sway = 0.22
	while x < w + 40.0:
		b.sprite("wave", Rect2(x, top - tall * 0.72, wide + 0.02, tall), z, band, false, 0.0, Rect2(0.07, 0.0, 0.86, 1.0),
			1.0, 1.0)
		x += wide
	b.sway = 0.0


## A row of the painted sea across the level at depth z: its top edge (which
## fades out) at `top`, `tall` m high, every other piece mirrored.
static func _sea(b: PfBatch, w: int, top: float, tall: float, z: float, bright: float, haze: float,
		shift: float) -> void:
	var wide := tall * PfAtlas.aspect("sea")
	var band := -1 if z < FRONT_Z else PfBatch.PLAY
	var x := -40.0 - shift
	var flip := false
	b.style(bright, haze, 0.0)
	while x < w + 40.0:
		b.sprite("sea", Rect2(x, top - tall, wide, tall), z, band, flip, 0.0, Rect2(0.002, 0.0, 0.996, 0.98))
		x += wide
		flip = not flip


## Inside the burial mound: timber frames and chains close behind, rune
## stones, niches with the dead and old columns in the cold mist beyond.
static func _barrow(b: PfBatch, level: PlatformLevel, rng: RandomNumberGenerator) -> void:
	var t: Dictionary = THEMES.barrow
	var w := level.width
	var h := level.height
	var fog := Color(0.5, 0.58, 0.66)
	_backdrop(b, level, -20.0, -9.0, 33.0, 0.3, 0.9)
	# Far: tall columns and statues, almost lost in the mist.
	var x := -16.0
	while x < w + 24.0:
		# (Columns only, from far below the view to the roof: a statue that far
		# back would stand on mist.)
		b.style(0.9, 0.72, 0.0)
		b.stand("column", Vector2(x, -16.0), rng.randf_range(30.0, 34.0), -12.0, -1, rng.randf() < 0.5)
		x += rng.randf_range(7.0, 13.0)
	x = -12.0
	while x < w + 20.0:
		_mist(b, Vector2(x, rng.randf_range(-1.0, 5.0)), Vector2(26.0, 9.0), -10.0, fog, 0.3, rng.randf() < 0.5)
		x += 14.0
	# Nearer: ledges of stone with niches, rune stones and columns on them.
	x = -10.0
	while x < w + 14.0:
		var wide := rng.randf_range(5.0, 10.0)
		var top := rng.randf_range(0.5, 4.5)
		var z := -5.5
		b.style(0.8, 0.5, 0.25)
		b.wall("stone", x, -9.0, x + wide, top, z, 0.35)
		b.strip("edge_moss", x - 0.2, x + wide + 0.2, top + 0.08, 0.5, z + 0.02)
		var at := x + 1.2
		while at < x + wide - 1.0:
			var picture: String = ["niche", "runestone_a", "niche", "runestone_b", "column", "statue", "runestone_c"][
				rng.randi_range(0, 6)]
			var height: float = {"niche": 3.0, "column": 6.5, "statue": 3.6}.get(picture, 1.9)
			b.style(0.85, 0.46, 0.3)
			b.stand(picture, Vector2(at, top - 0.05), height, z + 0.05, -1, rng.randf() < 0.5)
			at += rng.randf_range(2.2, 4.0)
		x += wide + rng.randf_range(1.0, 5.0)
	x = -8.0
	while x < w + 12.0:
		_mist(b, Vector2(x, rng.randf_range(-2.0, 2.5)), Vector2(20.0, 6.0), -4.0, fog, 0.26, rng.randf() < 0.5)
		x += 11.0
	# Close behind the play plane: timber frames standing on the ground,
	# chains hanging from the roof.
	x = rng.randf_range(2.0, 6.0)
	while x < w - 2.0:
		var cx := int(x)
		var floor_y := _terrace(level, cx)
		if floor_y > 0 and _terrace(level, cx - 1) == floor_y and _terrace(level, cx + 1) == floor_y 				and level.at(cx, floor_y) != "#" and level.at(cx, floor_y + 2) != "#":
			b.style(0.6, 0.16)
			b.stand("frame", Vector2(x, floor_y - 0.1), rng.randf_range(3.6, 5.2), -1.5 - rng.randf() * 1.2, -1,
				rng.randf() < 0.5)
		else:
			var length := rng.randf_range(3.0, 8.0)
			b.style(0.6, 0.15)
			b.sway = 0.12
			b.column("chain", x, h + 2.0 - length, h + 2.0, 0.2, -1.8, -1, 1.0, 0.05, 0.9)
			b.sway = 0.0
		x += rng.randf_range(8.0, 14.0)
	# The depths under the bridges: cold mist.
	x = -6.0
	while x < w + 10.0:
		_mist(b, Vector2(x, rng.randf_range(-3.0, -1.0)), Vector2(18.0, 6.0), -1.6, fog, 0.32, rng.randf() < 0.5)
		x += 9.0
	# Roots through the roof, hanging where there is room under it; fallen
	# stones, skulls and rune stones along the floors.
	for cy in range(3, h):
		for cx in range(1, w - 1):
			if _ground(level, cx, cy) and level.at(cx, cy - 1) == "." and level.at(cx, cy - 2) == "." 					and level.at(cx, cy - 3) == "." and rng.randf() < 0.16:
				var tall := rng.randf_range(1.6, 2.8)
				var wide := tall * PfAtlas.aspect("roots_hang")
				b.style(0.75, 0.05)
				b.sway = 0.06
				b.sprite("roots_hang", Rect2(cx + 0.5 - wide * 0.5, cy + 0.1 - tall, wide, tall), -0.7, -1, rng.randf() < 0.5,
					0.0, Rect2(0.0, 0.0, 1.0, 1.0), 0.0, 1.0)
				b.sway = 0.0
	for cy in h:
		for cx in range(1, w - 1):
			if _ground(level, cx, cy) and level.at(cx, cy + 1) == "." and level.at(cx, cy + 2) == "." 					and rng.randf() < 0.13:
				var foot := Vector2(cx + 0.5, cy + 0.94)
				if rng.randf() < 0.55:
					b.style(0.9)
					b.stand("rubble", foot, rng.randf_range(0.6, 0.9), -0.85, -1, rng.randf() < 0.5)
				else:
					var picture: String = ["runestone_a", "runestone_b", "runestone_c"][rng.randi_range(0, 2)]
					b.style(0.9)
					b.stand(picture, foot, 1.5, -0.9)
					b.style(1.0, 0.0, 0.4, Color(1.0, 0.8, 0.4), 0.8)
					b.stand(picture + "_glow", foot, 1.5, -0.89, PfBatch.FIRE)
					b.light(Vector2(foot.x, foot.y + 0.8), 2.4, 0.3)
	# The foreground: roots and chains hanging in from above.
	x = rng.randf_range(2.0, 9.0)
	while x < w:
		_front(b, "roots_hang", Vector2(x, h - rng.randf_range(4.0, 6.0)), 6.0, t, rng.randf() < 0.5)
		x += rng.randf_range(12.0, 20.0)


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
	# It stands on the track, and dissolves with it as you run through.
	Shapes.make_fading(root)
	return root


static var _card_materials := {}
static var _card_meshes := {}

## The material of the cut-outs that are models of their own: the atlas,
## lit like the characters. `kind`: "cut" (see-through round the edges),
## "solid", or "shadow" (soft and dark, not lit).
static func _card_material(kind: String) -> StandardMaterial3D:
	if not _card_materials.has(kind):
		var m := StandardMaterial3D.new()
		m.albedo_texture = load("res://textures/pf/pf_atlas.png")
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		m.roughness = 1.0
		m.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
		m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		if kind == "cut":
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			m.alpha_scissor_threshold = 0.5
		elif kind == "shadow":
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.albedo_color = Color(0.0, 0.0, 0.0, 0.6)
		_card_materials[kind] = m
	return _card_materials[kind]


## A cut-out from the atlas as a flat model facing the camera, `height` m
## tall, standing on its origin (or centred on it).
static func card(picture: String, height: float, standing := true, kind := "cut") -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = _card_mesh(picture, height, standing, kind)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


static func _card_mesh(picture: String, height: float, standing := true, kind := "cut") -> Mesh:
	var key := [picture, height, standing, kind]
	if not _card_meshes.has(key):
		var uv: Rect2 = PfAtlas.uv(picture)
		var half := height * PfAtlas.aspect(picture) * 0.5
		var y0 := 0.0 if standing else -height * 0.5
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-half, y0, 0.0), Vector3(half, y0, 0.0),
			Vector3(half, y0 + height, 0.0), Vector3(-half, y0 + height, 0.0)])
		arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.BACK, Vector3.BACK, Vector3.BACK, Vector3.BACK])
		arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(uv.position.x, uv.end.y), uv.end,
			Vector2(uv.end.x, uv.position.y), uv.position])
		arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 2, 1, 0, 3, 2])
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(0, _card_material(kind))
		_card_meshes[key] = mesh
	return _card_meshes[key]


## The soft shadow under someone's feet, seen from the side: where they
## touch the ground, and how far above it they are.
static func shadow(width := 1.0) -> MeshInstance3D:
	var node := card("shadow", 0.32, false, "shadow")
	node.scale.x = width / 0.32
	node.position.z = -0.3
	return node


## A crate: a box with the painted crate on every side.
static func crate() -> Node3D:
	var root := Node3D.new()
	if not _card_meshes.has("crate"):
		var uv: Rect2 = PfAtlas.uv("crate").grow_individual(-0.001, -0.002, -0.001, -0.002)
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var half := 0.49
		for face: Basis in [Basis(), Basis(Vector3.UP, PI / 2.0), Basis(Vector3.UP, PI), Basis(Vector3.UP, -PI / 2.0),
				Basis(Vector3.RIGHT, PI / 2.0), Basis(Vector3.RIGHT, -PI / 2.0)]:
			var corners := [Vector3(-half, -half, half), Vector3(half, -half, half), Vector3(half, half, half),
				Vector3(-half, half, half)]
			var uvs := [Vector2(uv.position.x, uv.end.y), uv.end, Vector2(uv.end.x, uv.position.y), uv.position]
			for i: int in [0, 2, 1, 0, 3, 2]:
				st.set_normal(face * Vector3.BACK)
				st.set_uv(uvs[i])
				st.add_vertex(face * corners[i])
		var mesh := st.commit()
		mesh.surface_set_material(0, _card_material("solid"))
		_card_meshes["crate"] = mesh
	var wood := MeshInstance3D.new()
	wood.mesh = _card_meshes["crate"]
	root.add_child(wood)
	return root


## A rune to find: a standing stone with a gold rune that shines (the
## runner's treasure picture, smaller).
static func rune() -> Node3D:
	return Shapes.rune_card(1.25, Shapes.RUNE_STONE)


## A red heart: one more heart when you are short of them.
static func heart() -> Node3D:
	var root := Node3D.new()
	var red := Color(0.9, 0.15, 0.15)
	for x: float in [-0.12, 0.12]:
		var lobe := Shapes.cylinder(0.15, 0.12, red)
		lobe.rotation.x = PI / 2.0
		lobe.position = Vector3(x, 0.08, 0.0)
		root.add_child(lobe)
	var tip := box(Vector3(0.3, 0.3, 0.12), red, Vector3(0.0, -0.04, 0.0))
	tip.rotation.z = PI / 4.0
	root.add_child(tip)
	return root


static var _coins := 0

## A coin: a gold rune in the air, like the runner's (the same pictures),
## a few alike in a row and then another.
static func coin() -> Node3D:
	_coins += 1
	return Shapes.rune_card(0.78, float((_coins / 3) % Shapes.RUNE_COUNT))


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


## A gate: three logs bound with iron, which rise when its lever is pulled.
static func gate() -> Node3D:
	var root := Node3D.new()
	var bars := Node3D.new()
	bars.name = "Bars"
	for x: float in [-0.32, 0.0, 0.32]:
		var log := card("gate", 1.08)
		log.position = Vector3(x, -0.04, 0.05 if x == 0.0 else 0.0)
		log.scale.x = 1.35
		bars.add_child(log)
	root.add_child(bars)
	return root


static func open(gate_node: Node3D) -> void:
	var bars: Node3D = gate_node.get_node("Bars")
	var tween := gate_node.create_tween()
	tween.tween_property(bars, "position:y", 2.0, 0.6)
	tween.tween_callback(func() -> void: bars.visible = false)


## A checkpoint: a banner on a pole, grey until it is taken.
static func flag() -> Node3D:
	var root := Node3D.new()
	var cloth := card("banner_grey", 2.5)
	cloth.name = "Cloth"
	cloth.position.x = 0.1
	root.add_child(cloth)
	return root


## A checkpoint taken: the banner turns red, with a little leap.
static func raise(flag_node: Node3D) -> void:
	var cloth: MeshInstance3D = flag_node.get_node("Cloth")
	cloth.mesh = _card_mesh("banner", 2.5)
	var tween := flag_node.create_tween()
	tween.tween_property(cloth, "scale", Vector3(1.12, 1.18, 1.0), 0.12)
	tween.tween_property(cloth, "scale", Vector3.ONE, 0.25)


static func axe() -> Node3D:
	var root := Node3D.new()
	root.add_child(box(Vector3(0.08, 0.8, 0.08), Color(0.5, 0.33, 0.17), Vector3(0.0, 0.3, 0.0), true))
	root.add_child(box(Vector3(0.35, 0.3, 0.06), Color(0.78, 0.8, 0.85), Vector3(0.15, 0.62, 0.0), true))
	return root
