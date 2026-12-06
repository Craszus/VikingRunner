class_name DifficultyDirector
extends RefCounted
## Decides how hard the layout at a given run time may be.
## Warm-up (difficulty 1), then repeating segments:
## read (<= 2) -> pressure (up to the current max) -> breather (coins only).
## The max follows the speed: +1 each time the speed has come
## difficulty_speed_step of the way to max_speed, capped at 5.

var tuning: GameTuning
var forced := 0 ## debug: 1-5 always uses that difficulty
var _rng := RandomNumberGenerator.new()
var _segments: Array[Dictionary] = [] ## {"end": s, "phase": name}, built as needed


func _init(game_tuning: GameTuning, seed_value: int) -> void:
	tuning = game_tuning
	_rng.seed = seed_value
	_segments.append({"end": tuning.warmup_time, "phase": "warmup"})


func phase_at(time: float) -> String:
	if forced > 0:
		return "forced"
	while _segments[-1].end <= time:
		var start: float = _segments[-1].end
		_segments.append({"end": start + tuning.read_time, "phase": "read"})
		_segments.append({"end": start + tuning.read_time
			+ _rng.randf_range(tuning.pressure_min, tuning.pressure_max), "phase": "pressure"})
		_segments.append({"end": _segments[-1].end + tuning.breather_time, "phase": "breather"})
	for segment in _segments:
		if time < segment.end:
			return segment.phase
	return "pressure"


func max_at(time: float) -> int:
	return clampi(1 + int(tuning.speed_share(time) / tuning.difficulty_speed_step + 0.001), 1, 5)


## Lowest and highest difficulty allowed. x = 0 means no obstacles (breather).
func range_at(time: float) -> Vector2i:
	match phase_at(time):
		"forced":
			return Vector2i(forced, forced)
		"warmup":
			return Vector2i(1, 1)
		"read":
			return Vector2i(1, mini(2, max_at(time)))
		"breather":
			return Vector2i(0, 0)
	var top := max_at(time)
	return Vector2i(maxi(1, top - 2), top)


## Picks a layout within the allowed range, preferring the hardest one there is.
## Returns null in a breather.
func pick(layouts: Array, time: float) -> ChunkLayout:
	var allowed := range_at(time)
	if allowed.x == 0 or layouts.is_empty():
		return null
	var wanted := _rng.randi_range(allowed.x, allowed.y)
	# Fall back to the nearest easier difficulty that has a layout.
	for d in range(wanted, 0, -1):
		var matching := layouts.filter(func(l: ChunkLayout) -> bool: return l.difficulty == d)
		if not matching.is_empty():
			return matching[_rng.randi_range(0, matching.size() - 1)]
	return layouts[0]
