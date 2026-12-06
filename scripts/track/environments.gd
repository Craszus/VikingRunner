class_name Envs
## The stretches of country a run passes through, and the plan of them.
##
## Each environment is one entry of DATA: how the road is carried ("deck":
## planks on supports; "ground": a path on the land), how far under the road
## the water lies, what lines the sides, the surfaces of the path, and its
## `look`: sky, fog, light, the painted backdrop and the water. Adding an
## environment (a snow pass, an autumn heath) is a new entry here, plus its
## textures and pieces; nothing in the game logic knows which one is drawn.
##
## Only looks: the track's own generator never asks what the environment is.

## How far each texture layer is in GroundArt's array.
const LAYERS := ["gravel", "mud", "flag", "grass", "floor", "rock", "earth", "trail", "trailfloor", "soil"]

const FJORD_LOOK := {
	"sky_top": Color(0.60, 0.72, 0.84), "sky_horizon": Color(0.86, 0.90, 0.93),
	"fog": Color(0.74, 0.81, 0.87), "fog_begin": 55.0, "fog_end": 300.0,
	"ambient": Color(0.62, 0.70, 0.86), "ambient_energy": 0.62,
	"sun": Color(1.0, 0.86, 0.66), "sun_energy": 1.15,
	"backdrop": "fjord", "veil": 0.0,
	"water_deep": Color(0.06, 0.18, 0.22), "water_far": Color(0.64, 0.74, 0.79),
	"mist": Color(0.86, 0.91, 0.95), "mist_amount": 0.6,
}

const DATA := {
	## A high timber bridge over a gorge (runner_trestle_bridges.jpg).
	"trestle": {
		"ground": false, "supports": "trestle", "drop": 32.0, "length": Vector2(220.0, 340.0),
		"next": ["forest"],
		"look": FJORD_LOOK,
	},
	## A low pier on piles in the fjord (runner_fjord_pier.jpg, runner_pier_runes.jpg).
	"pier": {
		"ground": false, "supports": "pier", "drop": 2.4, "length": Vector2(200.0, 320.0),
		"next": ["shore", "forest"],
		"look": FJORD_LOOK,
	},
	## A path along the shore (runner_shore_path.jpg): the fjord on one side,
	## cliffs with forest on the other.
	"shore": {
		"ground": true, "supports": "pier", "drop": 1.4, "length": Vector2(220.0, 340.0),
		"next": ["pier", "forest"],
		"sides": ["water", "cliff"],
		"path": ["gravel", "mud", "flag"], "path_chance": [0.4, 0.3, 0.3],
		"base": "grass", "ground_tint": Color(0.43, 0.45, 0.43), "path_tint": Color(0.5, 0.5, 0.5),
		"tree_tint": Color(1.0, 1.0, 1.0),
		"look": FJORD_LOOK,
	},
	## A path through old pine forest (env_forest_uphill.jpg): dark, green
	## and teal, the mist close between the trunks.
	"forest": {
		"ground": true, "supports": "pier", "drop": -1.0, "length": Vector2(260.0, 360.0),
		"next": ["trestle", "trestle", "shore", "pier"],
		"sides": ["forest", "forest"],
		"path": ["trail", "mud", "earth"], "path_chance": [0.62, 0.14, 0.24],
		"base": "floor", "ground_tint": Color(0.36, 0.44, 0.42), "path_tint": Color(0.355, 0.37, 0.375),
		"tree_tint": Color(0.74, 0.88, 0.92), "plant_tint": Color(0.70, 0.84, 0.80),
		# The path is a narrow worn trail that winds within the lanes, the
		# rest of it grown over with moss, needles and roots (looks only:
		# the lanes are where they always are). 0: a plain road.
		"trail": 1.0, "verge": "trailfloor",
		"look": {
			"sky_top": Color(0.42, 0.56, 0.62), "sky_horizon": Color(0.66, 0.78, 0.80),
			"fog": Color(0.33, 0.48, 0.52), "fog_begin": 10.0, "fog_end": 130.0,
			"ambient": Color(0.42, 0.60, 0.66), "ambient_energy": 0.6,
			"sun": Color(1.0, 0.88, 0.66), "sun_energy": 0.85,
			"backdrop": "fjord", "veil": 0.75,
			"water_deep": Color(0.05, 0.19, 0.24), "water_far": Color(0.50, 0.64, 0.68),
			"mist": Color(0.62, 0.76, 0.78), "mist_amount": 0.7,
		},
	},
}

## Metres over which the look of one stretch turns into the next.
const LOOK_BLEND := 70.0
## Water level settles over this far into a ground stretch.
const DROP_HOLD := 100.0
const DROP_BLEND := 70.0


static func is_ground(env: String) -> bool:
	return DATA[env].ground


static func layer(name: String) -> float:
	return float(LAYERS.find(name))


## The order of stretches for one run, from its seed. Stretches are added as
## the run goes on; the same seed always gives the same ones.
class Plan:
	var forced := "" ## debug: only this environment
	var first: Array = [] ## the run starts in one of these (a chapter's); empty: in any
	var _rng := RandomNumberGenerator.new()
	var _stretches: Array[Dictionary] = [] ## {env, from, to, water_side}

	func _init(seed_value: int) -> void:
		_rng.seed = seed_value * 31 + 5

	## The stretch at run distance s: {env, from, to, water_side, index}.
	func at(s: float) -> Dictionary:
		if forced != "":
			return {"env": forced, "from": -INF, "to": INF, "water_side": -1, "index": 0}
		while _stretches.is_empty() or _stretches[-1].to <= s:
			_add()
		for i in range(_stretches.size() - 1, -1, -1):
			if s >= _stretches[i].from:
				return _stretches[i]
		return _stretches[0]

	func env_at(s: float) -> String:
		return at(s).env

	func _add() -> void:
		var env: String
		var from := 0.0
		if _stretches.is_empty():
			# (The same draw whether or not the start is chosen, so the rest of the plan does not depend on it.)
			var roll := _rng.randi_range(0, Envs.DATA.size() - 1)
			env = Envs.DATA.keys()[roll] if first.is_empty() else first[roll % first.size()]
		else:
			var last: Dictionary = _stretches[-1]
			from = last.to
			var options: Array = Envs.DATA[last.env].next.duplicate()
			# Not straight back where we came from, when there is another way on.
			if _stretches.size() > 1 and options.size() > 1:
				options.erase(_stretches[-2].env)
			env = options[_rng.randi_range(0, options.size() - 1)]
		var span: Vector2 = Envs.DATA[env].length
		_stretches.append({"env": env, "from": from, "to": from + roundf(_rng.randf_range(span.x, span.y)),
			"water_side": -1 if _rng.randf() < 0.5 else 1, "index": _stretches.size()})

	func _neighbour(stretch: Dictionary, step: int) -> Dictionary:
		var i: int = stretch.index + step
		if forced != "" or i < 0:
			return stretch
		at(stretch.to + 1.0) # the one after exists
		return _stretches[i]

	## How far the water lies under the road at s (before ramps): each
	## environment has its own; a forest, where no water is seen, takes the
	## run from one level to the other.
	func drop_at(s: float) -> float:
		var stretch := at(s)
		var own: float = Envs.DATA[stretch.env].drop
		if forced != "":
			return own if own > 0.0 else 8.0
		var before := _edge_drop(_neighbour(stretch, -1), stretch)
		var after := _edge_drop(stretch, _neighbour(stretch, 1))
		var from: float = stretch.from
		var to: float = stretch.to
		if not Envs.DATA[stretch.env].ground:
			return own
		if own < 0.0:
			return lerpf(before, after, smoothstep(from + DROP_HOLD, to - 30.0, s))
		var result := lerpf(before, own, smoothstep(from + DROP_HOLD, from + DROP_HOLD + DROP_BLEND, s))
		return lerpf(result, after, smoothstep(to - DROP_BLEND, to, s))

	## The drop where two stretches meet: a deck sets it, else the land.
	func _edge_drop(a: Dictionary, b: Dictionary) -> float:
		var best := -1.0
		for stretch: Dictionary in [a, b]:
			var data: Dictionary = Envs.DATA[stretch.env]
			if not data.ground:
				return data.drop
			if data.drop > 0.0:
				best = data.drop
		return best if best > 0.0 else 8.0

	## The look at s: that of the stretch, turning into the next one's
	## around where they meet.
	func look_at(s: float) -> Dictionary:
		var stretch := at(s)
		var look: Dictionary = Envs.DATA[stretch.env].look
		if forced != "":
			return look
		var other := stretch
		var t := 0.0
		if s - stretch.from < LOOK_BLEND * 0.5 and stretch.index > 0:
			other = _neighbour(stretch, -1)
			t = 0.5 - (s - stretch.from) / LOOK_BLEND
		elif stretch.to - s < LOOK_BLEND * 0.5:
			other = _neighbour(stretch, 1)
			t = 0.5 - (stretch.to - s) / LOOK_BLEND
		var theirs: Dictionary = Envs.DATA[other.env].look
		if t <= 0.0 or theirs == look:
			return look
		return Envs.blend(look, theirs, smoothstep(0.0, 1.0, t))


## A look between two: colours and numbers are mixed; of what cannot be
## mixed (the backdrop painting) both are kept, with how much of the second.
static func blend(a: Dictionary, b: Dictionary, t: float) -> Dictionary:
	var result := {}
	for key: String in a:
		var va: Variant = a[key]
		var vb: Variant = b.get(key, va)
		if va is Color:
			result[key] = (va as Color).lerp(vb, t)
		elif va is float:
			result[key] = lerpf(va, vb, t)
		else:
			result[key] = va
	result["backdrop_b"] = b.backdrop
	result["backdrop_mix"] = t
	return result
