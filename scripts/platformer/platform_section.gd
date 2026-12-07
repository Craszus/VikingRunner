class_name PlatformSection
extends Node3D
## The 2D platformer behind an entrance in the runner: one hand-made level,
## played from the side. Positions are 2D (x right, y up) on the play plane
## z = 0 of this node; the art is 3D, staged as 2D. step() is one fixed tick
## and returns "exit" at the way out, "dead" when the hearts run out.
##
## How the player moves (numbers in GameTuning, pf_*):
##   jump        held for higher, let go early for a hop; a moment's hang at
##               the top while held; a grace time after an edge (coyote) and
##               before landing (buffer); hold down in the air to fall faster
##   double jump jump again in the air (once), with a somersault
##   wall slide  press into a wall in the air: you slide down it slowly; jump
##               to kick off it the other way (and the double jump comes back)
##   crouch      hold down on the ground: half as tall, slow; under low gaps
##               and bolts. Down on the top of a ladder climbs down it
##   climb       up or down on a ladder, touch a rope in the air; jump off
##   push        walk into a crate: it gets going slowly (it is heavy)
##   stomp       land on an enemy: it is hurt and reels, you bounce (higher
##               holding jump)
##   shove       axe with the shield up: a shield shove that throws enemies
##               back, over edges where there are any
## Pressure plates hold gates (and drawbridges) open while something stands
## on them; levers open them for good.

const SIZE := Vector2(0.7, 1.7) ## the player's box (standing)
const CRATE := Vector2(0.98, 0.98)
const FLIP_TIME := 0.42 ## s the double jump's somersault takes

var level: PlatformLevel
var tuning: GameTuning
var player: Player ## the runner's character, driven from here

var pos := Vector2.ZERO ## player feet
var vel := Vector2.ZERO
var facing := 1
var on_floor := false
var climbing := false
var crouching := false
var wall_dir := 0 ## the wall you are sliding down: -1 on your left, 1 on your right, 0 none
var pushing := false ## leaning into a crate
var hearts := 3
var max_hearts := 3 ## more with runes found (Settings.bonus_hearts)
var _look := 1.5 ## how far ahead the camera looks, eased when you turn
var runes := 0 ## taken in this visit
var coins := 0 ## taken since the game last asked (it adds them to the run)
var checkpoint := Vector2.ZERO
var _coyote := 0.0
var _buffer := 0.0
var _hurt := 0.0
var _attack := 0.0
var _drop := 0.0
var _grab_wait := 0.0
var _cut := false
var _stun := 0.0 ## s without control after being hurt
var _cool := 0.0 ## s until the axe can swing again
var _swing := 0 ## counts axe swings, so each hits an enemy once
var blocking := false ## the shield is up: hits from the front bounce off
var _clang := 0.0 ## s until the shield can ring (and push you back) again
var _step := 0.0 ## s until the next footstep sound
var _steps := 0 ## footsteps so far (varies their pitch)
var _scrape := 0.0 ## s until a pushed crate scrapes again
var _air_jumps := 0 ## jumps left in the air
var _jump_v := 0.0 ## the speed the last jump took off with (letting go cuts it)
var _jump_held := false ## the jump button is down this tick
var _wall_coyote := 0.0 ## s a wall jump still counts after leaving a wall
var _wall_from := 0 ## the wall last slid down
var _wall_lock := 0.0 ## s after a wall jump without steering
var _push_v := 0.0 ## m/s the crate you lean into has got up to
var _flip := 0.0 ## s left of the double jump's somersault
var _tuck := 0.0 ## s left of the tucked pose after a stomp (no somersault)
var _climb_x := 0.0 ## the middle of the ladder or rope you hold
var shove_time := 0.0 ## s left of a shield shove
var _shove_cool := 0.0
var shoves := 0 ## counts shoves, so each throws an enemy once
var double_jumps := 0 ## so far (for the tests and the hints)
var wall_jumps := 0
var combat: PfCombat ## the fights: swings, shield, hits, bolts, traps (pf_combat.gd)
var fx: CombatFx ## their sparks, sweeps and camera shake
var time_scale := 1.0 ## below 1 in the slow motion after a killing blow
var block_time := 0.0 ## s the shield has been up

var crates: Array[Dictionary] = [] ## {pos, start, vel_y, node}
var enemies: Array[PlatformEnemy] = []
var items: Array[Dictionary] = [] ## {pos, kind: "rune"/"coin", node, taken}
var levers: Array[Dictionary] = [] ## {cell, gate: "G"/"K", node, pulled}
var plates: Array[Dictionary] = [] ## {cell, gate, node, down}
var bridges: Array[Dictionary] = [] ## {gate, node}
var flags: Array[Dictionary] = [] ## {cell, node, on}
var gates := {} ## "G"/"K": Array of nodes
var gate_cells := {} ## "G"/"K": Array[Vector2i]
var _levered := {} ## "G"/"K": true once a lever has opened them for good
var bolts: Array[Dictionary] = [] ## the volve's rune bolts: {pos, vel, node, life}
var exit_cell := Vector2i.ZERO
var hint := "" ## a hint for the game to show now (it takes it and clears it)
var _hints: Array[Dictionary] = [] ## {cell, text, seen}
var _axe: Node3D
var _shadow: Node3D ## the soft shadow under the player's feet
## Everything that moves or can be taken (crates, enemies, runes, levers,
## gates, banners): shown once the level is mostly there (set_shown).
var _things := Node3D.new()
var _jobs: Array[Callable] = [] ## what is left to build (work)
var driving := false ## the section moves the player (not while the runner still does, on the way in and out)


func _init() -> void:
	combat = PfCombat.new(self)
	fx = combat.fx
	_things.add_child(fx) # with what moves: shown and hidden with the section


## Builds the whole section at once. In the tree, it takes the player too.
func setup(data: Dictionary, game_tuning: GameTuning, runner: Player) -> void:
	begin(data, game_tuning, runner)
	finish()
	if is_inside_tree():
		driving = true
		_place_player()


## Starts a section that is built a little at a time by work(), outside
## the tree or in it: before its gate is reached, so that nothing has to be
## built the moment you run through. `threaded`: its paintings are read
## from disk on another thread meanwhile.
func begin(data: Dictionary, game_tuning: GameTuning, runner: Player, threaded := false) -> void:
	level = PlatformLevel.parse(data)
	tuning = game_tuning
	player = runner
	max_hearts = tuning.pf_hearts + Settings.bonus_hearts()
	hearts = max_hearts
	_air_jumps = tuning.pf_air_jumps
	var start := level.first("S")
	pos = Vector2(start.x + 0.5, start.y)
	checkpoint = pos
	on_floor = level.grounded(pos, SIZE)
	exit_cell = level.first("X")
	for n in range(1, 10):
		for cell in level.find(str(n)):
			if n <= level.hints.size():
				_hints.append({"cell": cell, "text": str(level.hints[n - 1]), "seen": false})
	add_child(_things)
	for job in PlatformArt.build_jobs(self, level, threaded):
		_jobs.append(job)
	var done := func(job: Callable) -> void:
		_jobs.append(func() -> bool:
			job.call()
			return true)
	done.call(func() -> void:
		for cell in level.find("C"):
			var node := PlatformArt.crate()
			_things.add_child(node)
			var at := Vector2(cell.x + 0.5, cell.y)
			crates.append({"pos": at, "start": at, "vel_y": 0.0, "node": node}))
	for c: String in PlatformEnemy.KINDS:
		for cell in level.find(c):
			done.call(func() -> void:
				var kind: String = PlatformEnemy.KINDS[c]
				var node := EnemyArt.build(kind)
				node.add_child(PlatformArt.shadow(1.5 if kind == "wolf" else 1.0))
				_things.add_child(node)
				# They start off walking away from you.
				var away := 1 if cell.x >= start.x else -1
				enemies.append(PlatformEnemy.new(kind, Vector2(cell.x + 0.5, cell.y), away, node)))
	done.call(func() -> void:
		for pair: Array in [["r", "rune"], ["o", "coin"], ["+", "heart"]]:
			for cell in level.find(pair[0]):
				var node: Node3D = PlatformArt.rune() if pair[1] == "rune" else (
					PlatformArt.coin() if pair[1] == "coin" else PlatformArt.heart())
				node.position = Vector3(cell.x + 0.5, cell.y + 0.5, 0.0)
				_things.add_child(node)
				items.append({"pos": Vector2(cell.x + 0.5, cell.y + 0.5), "kind": pair[1], "node": node, "taken": false}))
	done.call(func() -> void:
		for pair: Array in [["p", "G"], ["q", "K"]]:
			for cell in level.find(pair[0]):
				var node := PlatformArt.lever()
				node.position = Vector3(cell.x + 0.5, cell.y, -0.3)
				_things.add_child(node)
				levers.append({"cell": cell, "gate": pair[1], "node": node, "pulled": false})
			gates[pair[1]] = []
			gate_cells[pair[1]] = level.find(pair[1])
			for cell in gate_cells[pair[1]]:
				var node := PlatformArt.gate()
				node.position = Vector3(cell.x + 0.5, cell.y, 0.0)
				_things.add_child(node)
				gates[pair[1]].append(node)
		for pair: Array in [["_", "G"], ["~", "K"]]:
			for cell in level.find(pair[0]):
				var node := PlatformArt.plate()
				node.position = Vector3(cell.x + 0.5, cell.y, 0.0)
				_things.add_child(node)
				plates.append({"cell": cell, "gate": pair[1], "node": node, "down": false})
		for pair: Array in [["D", "G"], ["E", "K"]]:
			for run in PlatformArt.runs_of(level, pair[0]):
				var node := PlatformArt.bridge(level, run)
				_things.add_child(node)
				bridges.append({"gate": pair[1], "node": node}))
	done.call(func() -> void:
		for cell in level.find("F"):
			var node := PlatformArt.flag()
			node.position = Vector3(cell.x + 0.5, cell.y, -0.4)
			_things.add_child(node)
			flags.append({"cell": cell, "node": node, "on": false})
		_axe = PlatformArt.axe()
		_axe.visible = false
		_things.add_child(_axe)
		_shadow = PlatformArt.shadow()
		_shadow.visible = false
		_things.add_child(_shadow))


## Builds until the time (Time.get_ticks_usec) is `deadline`. Returns true
## once the section is whole.
func work(deadline: int) -> bool:
	while not _jobs.is_empty():
		if not _jobs[0].call():
			return false # waiting for a painting
		_jobs.pop_front()
		if Time.get_ticks_usec() >= deadline:
			break
	return _jobs.is_empty()


func is_built() -> bool:
	return _jobs.is_empty()


## Builds all that is left, now.
func finish() -> void:
	PfBatch.blocking = true
	while not work(-1):
		pass
	PfBatch.blocking = false


## How much of the section is in the picture, 0 to 1, as the runner's world
## turns into it and back: the paint dissolves (the shaders' pf_shown, set
## by the game), the fires' light on the characters follows, and what
## moves is there from half way.
func set_shown(amount: float) -> void:
	_things.visible = amount > 0.5
	Flicker.gain = amount


## Background colour and light for the theme, for the game's environment.
func look() -> Dictionary:
	return PlatformArt.THEMES[level.theme]


## A rune bolt from the volve's staff, flying straight and slow.
func cast_bolt(from: Vector2, velocity: Vector2) -> void:
	combat.cast_bolt(from, velocity)


## A rune trap on the ground under `where` (the volve's; see PfCombat).
func lay_trap(where: Vector2) -> void:
	combat.lay_trap(where)


## For the enemies: the player has just begun a swing.
func swing_started() -> bool:
	return combat.swing_started()


## For the enemies: whether this one may attack now (they take turns).
func may_attack(enemy: PlatformEnemy) -> bool:
	return combat.may_attack(enemy)


func attack_started(_enemy: PlatformEnemy) -> void:
	pass


func attack_done() -> void:
	combat.attack_done()


func rune_total() -> int:
	return items.filter(func(i: Dictionary) -> bool: return i.kind == "rune").size()


func crate_rects(except := -1) -> Array[Rect2]:
	var rects: Array[Rect2] = []
	for i in crates.size():
		if i != except:
			var c: Vector2 = crates[i].pos
			rects.append(Rect2(c.x - CRATE.x * 0.5, c.y, CRATE.x, CRATE.y))
	return rects


## The player's box now: lower when crouching.
func body_size() -> Vector2:
	return Vector2(SIZE.x, tuning.pf_crouch_height) if crouching else SIZE


## input: {left, right, up, down, jump (held), jump_pressed, action_pressed, block}
func step(dt: float, input: Dictionary) -> String:
	dt = combat.begin_tick(dt, input)
	if dt < 0.0:
		return "" # hit-stop: the fight holds its breath for a few frames
	_hurt = maxf(_hurt - dt, 0.0)
	_attack = maxf(_attack - dt, 0.0)
	_drop = maxf(_drop - dt, 0.0)
	_grab_wait = maxf(_grab_wait - dt, 0.0)
	_stun = maxf(_stun - dt, 0.0)
	_cool = maxf(_cool - dt, 0.0)
	_wall_lock = maxf(_wall_lock - dt, 0.0)
	_flip = maxf(_flip - dt, 0.0)
	_tuck = maxf(_tuck - dt, 0.0)
	shove_time = maxf(shove_time - dt, 0.0)
	_shove_cool = maxf(_shove_cool - dt, 0.0)
	if _stun > 0.0:
		input = {} # knocked back: no control for a moment
	_clang = maxf(_clang - dt, 0.0)
	_scrape = maxf(_scrape - dt, 0.0)
	_jump_held = input.get("jump", false)
	_buffer = tuning.pf_jump_buffer if input.get("jump_pressed", false) else maxf(_buffer - dt, 0.0)
	var dir := int(input.get("right", false)) - int(input.get("left", false))
	# Shield up (not on a ladder, not mid-swing): you keep facing the way you
	# were and back off slowly, so it stays between you and the danger.
	blocking = input.get("block", false) and not climbing and _attack <= 0.0 and combat.guard_break <= 0.0
	if _wall_lock > 0.0:
		facing = 1 if vel.x > 0.0 else -1 # kicked off a wall: facing the way you fly
	elif dir != 0 and not blocking:
		facing = dir
	combat.step_player(dt)
	_step_crates(dt)
	if climbing:
		_step_climb(dt, input, dir)
	else:
		_step_move(dt, input, dir)
	if input.get("action_pressed", false) or combat.take_press():
		_act()
	var result := _step_world(dt)
	_look = move_toward(_look, facing * 1.5, dt * 3.0 / 0.4)
	_place_player()
	return result


func _cell_of(y_offset: float) -> Vector2i:
	return Vector2i(floori(pos.x), floori(pos.y + y_offset))


func _climbable(cell: Vector2i) -> bool:
	return level.ladder(cell.x, cell.y) or level.rope(cell.x, cell.y)


func _step_move(dt: float, input: Dictionary, dir: int) -> void:
	var down: bool = input.get("down", false)
	# Grab a ladder by pressing up or down on it, a rope by touching it in the air.
	var body := _climbable(_cell_of(0.4)) or _climbable(_cell_of(1.2))
	var below := _climbable(_cell_of(-0.3))
	var on_rope := level.rope(floori(pos.x), floori(pos.y + 1.2))
	if _grab_wait <= 0.0 and ((body and input.get("up", false)) or (below and on_floor and down)
			or (on_rope and not on_floor)):
		climbing = true
		crouching = false
		wall_dir = 0
		pushing = false
		vel = Vector2.ZERO
		_coyote = 0.0
		_buffer = 0.0
		_flip = 0.0
		_air_jumps = tuning.pf_air_jumps
		# (Slid onto the middle of it over a moment, not snapped.)
		_climb_x = floori(pos.x) + 0.5
		if below and not body:
			pos.y -= 0.15
		return
	# Crouching: down on the ground; up again once there is room overhead.
	if on_floor and down and shove_time <= 0.0:
		crouching = true
	elif crouching and (not down or not on_floor) and _room_to_stand():
		crouching = false
	var size := body_size()
	var accel := tuning.pf_accel if on_floor else tuning.pf_air_accel
	var speed := tuning.pf_crouch_speed if crouching else tuning.pf_run_speed
	var target := dir * speed * (tuning.pf_block_speed if blocking else 1.0)
	if _wall_lock > 0.0:
		target = vel.x # just kicked off a wall: no steering back into it yet
	var extra := crate_rects()
	# Pushing a crate: it is heavy, so it gets going slowly, and slows you down.
	var leaning := false
	if on_floor and dir != 0 and not crouching:
		var reach := Rect2(pos.x - SIZE.x * 0.5 + dir * 0.06, pos.y + 0.05, SIZE.x, SIZE.y - 0.1)
		for i in crates.size():
			var c: Dictionary = crates[i]
			var r := Rect2(c.pos.x - CRATE.x * 0.5, c.pos.y, CRATE.x, CRATE.y)
			if reach.intersects(r) and absf(c.pos.y - pos.y) < 0.3 and signf(c.pos.x - pos.x) == dir:
				leaning = true
				_push_v = move_toward(_push_v, tuning.pf_push_speed, tuning.pf_push_accel * dt)
				var others := crate_rects(i)
				var moved := level.move(c.pos, CRATE, Vector2(dir * _push_v, 0.0), dt, others)
				if moved.wall != 0:
					_push_v = 0.0 # against something: you strain, it does not move
				if _scrape <= 0.0 and absf(moved.pos.x - c.pos.x) > 0.0001:
					_scrape = 0.45
					Sound.play("crate_push", 0.92 + 0.06 * (_steps % 3))
				c.pos = moved.pos
				target = dir * _push_v
				extra = crate_rects()
	if not leaning:
		_push_v = 0.0
	pushing = leaning
	vel.x = move_toward(vel.x, target, accel * dt)
	# Jumping, with a moment's grace after an edge and before landing; off a
	# wall you slide down; and once more in the air.
	if _buffer > 0.0 and (on_floor or _coyote > 0.0):
		if down and _on_one_way():
			_buffer = 0.0
			_coyote = 0.0
			_drop = 0.25
			crouching = false
		elif not crouching or _room_to_stand():
			_buffer = 0.0
			_coyote = 0.0
			crouching = false
			_jump(sqrt(2.0 * tuning.pf_gravity * tuning.pf_jump_height))
			Sound.play("jump")
	elif _buffer > 0.0 and not on_floor and (wall_dir != 0 or _wall_coyote > 0.0):
		_wall_jump()
	elif input.get("jump_pressed", false) and not on_floor and _air_jumps > 0:
		_double_jump(dir)
	size = body_size()
	# Letting go of jump early cuts a jump short (not bounces: they set _cut).
	if not _jump_held and vel.y > _jump_v * tuning.pf_jump_cut and not _cut:
		vel.y = _jump_v * tuning.pf_jump_cut
		_cut = true
	var gravity := tuning.pf_gravity * (tuning.pf_fall_gravity if vel.y < 0.0 else 1.0)
	var max_fall := tuning.pf_max_fall
	# A moment of hang time at the top of a jump, while the button is held.
	if _jump_held and not _cut and absf(vel.y) < tuning.pf_apex_band:
		gravity *= tuning.pf_apex_gravity
	# Down in the air: a faster fall.
	if down and vel.y < 0.0:
		gravity *= tuning.pf_fast_fall
		max_fall = tuning.pf_fast_fall_max
	vel.y = maxf(vel.y - gravity * dt, -max_fall)
	# Pressing into a wall in the air, coming down: you slide down it slowly.
	wall_dir = 0
	if not on_floor and vel.y <= 0.0 and dir != 0 and _wall_lock <= 0.0 and not crouching and _wall_at(dir):
		wall_dir = dir
		_wall_from = dir
		_wall_coyote = tuning.pf_wall_coyote
		_air_jumps = tuning.pf_air_jumps
		vel.y = maxf(vel.y, -tuning.pf_wall_slide_speed)
		_flip = 0.0
		_scrape -= dt
		if _scrape <= 0.0 and vel.y < -0.5:
			_scrape = 0.32
			fx.dust(pos + Vector2(dir * 0.38, 1.3), 1, Color(0.7, 0.64, 0.54, 0.35), 0.6, 0.12)
	else:
		_wall_coyote = maxf(_wall_coyote - dt, 0.0)
	var fall := vel.y
	var moved := level.move(pos, size, vel, dt, extra, _drop > 0.0)
	pos = moved.pos
	vel = moved.vel
	# Footsteps while running (spaced out, not every tick) and one on landing.
	if moved.floor and not on_floor and fall < -3.0:
		_footstep()
		if fall < -9.0:
			fx.dust(pos + Vector2(0.0, 0.05), 4)
	elif moved.floor and absf(vel.x) > 1.0:
		_step -= dt * (0.6 if crouching else 1.0)
		if _step <= 0.0:
			_footstep()
	else:
		_step = 0.0
	on_floor = moved.floor
	if on_floor:
		_air_jumps = tuning.pf_air_jumps
		_flip = 0.0
		wall_dir = 0
		_wall_coyote = 0.0
	_coyote = tuning.pf_coyote if on_floor else maxf(_coyote - dt, 0.0)


## A jump off the ground (or a ladder) at `speed` m/s.
func _jump(speed: float) -> void:
	vel.y = speed
	_jump_v = speed
	_cut = false


## Kicked off the wall you were sliding down (or just left), the other way.
func _wall_jump() -> void:
	var from := wall_dir if wall_dir != 0 else _wall_from
	_buffer = 0.0
	_wall_coyote = 0.0
	wall_dir = 0
	vel.x = -from * tuning.pf_wall_jump_x
	_jump(sqrt(2.0 * tuning.pf_gravity * tuning.pf_wall_jump_height))
	facing = -from
	_wall_lock = tuning.pf_wall_lock
	_air_jumps = tuning.pf_air_jumps
	wall_jumps += 1
	fx.dust(pos + Vector2(from * 0.4, 0.9), 4, Color(0.7, 0.64, 0.54, 0.45), 2.0)
	Sound.play("jump", 1.12)
	Sound.play("step_wood", 1.3)


## The jump in the air: a smaller one, a puff under the feet, a somersault.
func _double_jump(dir: int) -> void:
	_buffer = 0.0
	_air_jumps -= 1
	_jump(sqrt(2.0 * tuning.pf_gravity * tuning.pf_double_jump_height))
	if dir != 0:
		# (You can turn in the air with it.)
		vel.x = dir * maxf(absf(vel.x), tuning.pf_run_speed * 0.75)
	_flip = FLIP_TIME
	double_jumps += 1
	fx.ring(pos + Vector2(0.0, 0.05), Color(1.0, 0.96, 0.85, 0.7), 0.25, 4.5, 0.25, true)
	fx.dust(pos + Vector2(0.0, 0.1), 5, Color(0.92, 0.9, 0.85, 0.5), 2.4, 0.18)
	Sound.play("jump", 1.32)
	Sound.play("axe_swing", 1.75)


## A solid wall right beside you on side `side`, from your knees to your head.
func _wall_at(side: int) -> bool:
	var cx := floori(pos.x + side * (SIZE.x * 0.5 + 0.08))
	return level.solid(cx, floori(pos.y + 0.4)) and level.solid(cx, floori(pos.y + 1.3))


## Room over your head to stand up from a crouch.
func _room_to_stand() -> bool:
	var r := Rect2(pos.x - SIZE.x * 0.5 + 0.01, pos.y + 0.01, SIZE.x - 0.02, SIZE.y - 0.02)
	for cy in range(floori(pos.y + tuning.pf_crouch_height - 0.05), floori(r.end.y) + 1):
		for cx in range(floori(r.position.x), floori(r.end.x) + 1):
			if level.solid(cx, cy):
				return false
	for c in crate_rects():
		if r.intersects(c):
			return false
	return true


func _on_one_way() -> bool:
	var cy := floori(pos.y - 0.05)
	for cx in [floori(pos.x - SIZE.x * 0.45), floori(pos.x + SIZE.x * 0.45)]:
		if level.one_way(cx, cy) and not level.solid(cx, cy):
			return true
	return false


func _step_climb(dt: float, input: Dictionary, dir: int) -> void:
	var up := int(input.get("up", false)) - int(input.get("down", false))
	if input.get("jump_pressed", false):
		climbing = false
		_grab_wait = 0.3
		_buffer = 0.0
		_coyote = 0.0
		_cut = true
		if up < 0 and dir == 0:
			vel = Vector2.ZERO # down + jump: just let go
			Sound.play("step_wood", 0.8)
			return
		vel = Vector2(dir * tuning.pf_run_speed, sqrt(2.0 * tuning.pf_gravity * tuning.pf_jump_height) * 0.75)
		_jump_v = vel.y
		Sound.play("jump")
		return
	vel = Vector2(0.0, up * tuning.pf_climb_speed)
	# Onto the middle of the ladder, quickly but not in one jump.
	if floori(_climb_x) != floori(pos.x):
		_climb_x = floori(pos.x) + 0.5
	pos.x = move_toward(pos.x, _climb_x, tuning.pf_climb_snap * dt)
	var before := pos
	var on_rope := _on_rope()
	var moved := level.move(pos, SIZE, vel, dt, crate_rects(), true, false)
	pos = moved.pos
	# Hands at the top of a rope: no higher.
	if on_rope and up > 0 and not _on_rope():
		pos = before
	# Off the top or bottom, or stepped sideways off it: walking again.
	var still := _climbable(_cell_of(0.4)) or _climbable(_cell_of(1.0)) or _on_rope()
	if not still:
		climbing = false
		if up > 0 and level.ladder(floori(pos.x), floori(pos.y - 0.5)):
			pos.y = ceilf(pos.y - 0.01) # up onto the ladder top
		vel = Vector2.ZERO
	elif moved.floor and up < 0:
		climbing = false
	elif dir != 0 and up == 0 and not _on_rope() and level.grounded(pos, SIZE, crate_rects()):
		# Steps off sideways only at the foot of a ladder.
		climbing = false
		_grab_wait = 0.2
	on_floor = not climbing and level.grounded(pos, SIZE, crate_rects())


## Hanging from a rope: the hands (where a rope is grabbed) are on it.
func _on_rope() -> bool:
	return level.rope(floori(pos.x), floori(pos.y + 1.2))


func _step_crates(dt: float) -> void:
	for i in crates.size():
		var c: Dictionary = crates[i]
		c.vel_y = maxf(c.vel_y - tuning.pf_gravity * dt, -tuning.pf_max_fall)
		var moved := level.move(c.pos, CRATE, Vector2(0.0, c.vel_y), dt, crate_rects(i))
		c.pos = moved.pos
		if moved.floor:
			if c.vel_y < -6.0:
				fx.dust(c.pos, 4)
				Sound.play("crate_push", 0.7)
			c.vel_y = 0.0
		if c.pos.y < -5.0:
			c.pos = c.start
			c.vel_y = 0.0
		c.node.position = Vector3(c.pos.x, c.pos.y + CRATE.y * 0.5, 0.0)


## The action button: pull a lever within reach, a shield shove with the
## shield up, otherwise swing the axe.
func _act() -> void:
	for l in levers:
		if not l.pulled and absf(l.cell.x + 0.5 - pos.x) < 1.2 and absf(l.cell.y - pos.y) < 1.2:
			l.pulled = true
			_levered[l.gate] = true
			PlatformArt.pull(l.node)
			Sound.play("lever")
			_step_gates()
			return
	if blocking:
		_shove()
		return
	combat.swing()


## A shove with the shield: a step forward that throws back whatever is in
## front (PfCombat.step_enemies does the throwing while it lasts).
func _shove() -> void:
	if _shove_cool > 0.0 or not on_floor:
		return
	shove_time = tuning.pf_shove_time
	_shove_cool = tuning.pf_shove_cool
	shoves += 1
	crouching = false
	vel.x = facing * 3.5
	Sound.play("shield_block", 0.75)
	fx.dust(pos + Vector2(-facing * 0.3, 0.05), 3)


## Pressure plates: pressed while someone or something stands on them.
## Gates (and drawbridges) are open while a plate of theirs is pressed, or for
## good once their lever is pulled; a gate does not come down on anyone.
func _step_gates() -> void:
	var me := _box()
	for p in plates:
		var down := false
		var x0: float = p.cell.x + 0.08
		var x1: float = p.cell.x + 0.92
		var y: float = p.cell.y
		if on_floor and absf(pos.y - y) < 0.12 and me.position.x < x1 and me.end.x > x0:
			down = true
		for c in crates:
			if absf(c.pos.y - y) < 0.12 and c.pos.x - CRATE.x * 0.5 < x1 and c.pos.x + CRATE.x * 0.5 > x0:
				down = true
		for e in enemies:
			if e.alive and e.on_floor and absf(e.pos.y - y) < 0.12 and e.pos.x - e.size.x * 0.5 < x1 \
					and e.pos.x + e.size.x * 0.5 > x0:
				down = true
		if down != p.down:
			p.down = down
			PlatformArt.press(p.node, down)
			Sound.play("lever", 1.35 if down else 1.1)
	for g: String in ["G", "K"]:
		var want: bool = _levered.get(g, false)
		for p in plates:
			want = want or (p.gate == g and p.down)
		if want == level.open_gates.get(g, false):
			continue
		if not want and _gate_blocked(g):
			continue # someone stands in it: it waits
		level.open_gates[g] = want
		for node: Node3D in gates.get(g, []):
			PlatformArt.set_gate(node, want)
		for b in bridges:
			if b.gate == g:
				PlatformArt.set_bridge(b.node, want)
		if not gates.get(g, []).is_empty() or bridges.any(func(b: Dictionary) -> bool: return b.gate == g):
			Sound.play("gate", 1.4 if want else 1.2)


## Someone or something is in one of these gates' cells.
func _gate_blocked(g: String) -> bool:
	var me := _box()
	for cell: Vector2i in gate_cells.get(g, []):
		var r := Rect2(cell.x, cell.y, 1.0, 1.0)
		if r.intersects(me):
			return true
		for c in crate_rects():
			if r.intersects(c):
				return true
		for e in enemies:
			if e.alive and r.intersects(e.rect()):
				return true
	return false


func _box() -> Rect2:
	var size := body_size()
	return Rect2(pos.x - size.x * 0.5, pos.y, size.x, size.y)


func _step_world(dt: float) -> String:
	_step_gates()
	var me := _box()
	# Enemies, their bolts and traps, and the axe and shield against them
	# (see PlatformEnemy and PfCombat).
	combat.step_enemies(dt, me)
	combat.step_bolts(dt, me)
	combat.step_traps(dt, me)
	# Spikes.
	for cx in [floori(me.position.x + 0.2), floori(me.end.x - 0.2)]:
		if level.at(cx, floori(pos.y + 0.2)) == "^":
			_hurt_by(0.0)
			vel.y = sqrt(2.0 * tuning.pf_gravity * 1.5)
			_cut = true
			break
	# Runes and coins.
	for item in items:
		if item.taken:
			continue
		# Coins spin; rune stones bob, so their rune always faces you.
		if item.kind == "coin":
			item.node.rotation.y += dt * 2.0
		else:
			item.node.position.y = item.pos.y + 0.12 * sin(Time.get_ticks_msec() * 0.003 + item.pos.x)
		if me.grow(0.2).has_point(item.pos):
			item.taken = true
			item.node.visible = false
			if item.kind == "rune":
				runes += 1
				Sound.play("treasure")
			elif item.kind == "heart":
				hearts = mini(hearts + 1, max_hearts)
				Sound.play("heart")
			else:
				coins += 1
				Sound.play("coin")
	# Checkpoints.
	for f in flags:
		if not f.on and absf(f.cell.x + 0.5 - pos.x) < 0.8 and absf(f.cell.y - pos.y) < 1.5:
			f.on = true
			checkpoint = Vector2(f.cell.x + 0.5, f.cell.y)
			PlatformArt.raise(f.node)
			Sound.play("count")
	# Hints, the first time you come by.
	for h in _hints:
		if not h.seen and absf(h.cell.x + 0.5 - pos.x) < 1.5 and absf(h.cell.y - pos.y) < 3.0:
			h.seen = true
			hint = h.text
	# Falling out of the level.
	if pos.y < -4.0:
		hearts -= 1
		Sound.play("hurt")
		_reset_at(checkpoint)
		_hurt = tuning.pf_hurt_time
	if hearts <= 0:
		return "dead"
	if absf(exit_cell.x + 0.5 - pos.x) < 0.6 and absf(exit_cell.y - pos.y) < 1.0:
		return "exit"
	return ""


## Stands the player at `at`, still, upright and holding nothing.
func _reset_at(at: Vector2) -> void:
	pos = at
	vel = Vector2.ZERO
	climbing = false
	crouching = false
	wall_dir = 0
	pushing = false
	_flip = 0.0
	_wall_lock = 0.0
	_air_jumps = tuning.pf_air_jumps


## True if the shield is up and faces something at x.
func _shielded(x: float) -> bool:
	return blocking and (signf(x - pos.x) == facing or is_zero_approx(x - pos.x))


## Something rang off the shield: no harm, a clang, and a short slide back.
func _bounce() -> void:
	if _clang > 0.0:
		return
	_clang = 0.3
	vel.x = -facing * tuning.pf_block_push
	Sound.play("shield_block")
	Settings.buzz(30)


## Landed on an enemy: up you go, higher if jump is held, and the jump in
## the air is yours again.
func stomp_bounce() -> void:
	var height := tuning.pf_stomp_bounce_high if _jump_held else tuning.pf_stomp_bounce
	vel.y = sqrt(2.0 * tuning.pf_gravity * height)
	_jump_v = vel.y
	_cut = not _jump_held # held: it is a jump (let go to cut it short)
	_air_jumps = tuning.pf_air_jumps
	_tuck = 0.3
	_flip = 0.0


func _hurt_by(from: float) -> void:
	if _hurt > 0.0:
		return
	hearts -= 1
	_hurt = tuning.pf_hurt_time
	_stun = 0.25
	_cut = true
	climbing = false
	wall_dir = 0
	_flip = 0.0
	vel = Vector2(from * 6.0, 7.0)
	Sound.play("hurt")
	Settings.buzz(80)
	combat.on_hurt()


## One footstep, on wood or on grass and earth by the level's theme.
func _footstep() -> void:
	_steps += 1
	_step = 0.3 if absf(vel.x) > 0.7 * tuning.pf_run_speed else 0.4
	Sound.play("step_grass" if level.theme in ["fjord", "barrow"] else "step_wood",
		(0.9 + 0.07 * (_steps % 3)) * (0.85 if crouching else 1.0))


## Back on your feet at the last checkpoint with full hearts (after paying to continue).
func revive() -> void:
	hearts = max_hearts
	_reset_at(checkpoint)
	_hurt = tuning.pf_hurt_time


## The animation for the player now (falling back to one the model has).
func _anim_state() -> String:
	var state := ""
	if (_stun > 0.0 and _hurt > 0.0) or combat.guard_break > 0.3:
		state = "hurt"
	elif _attack > 0.0:
		state = combat.swing_anim()
	elif climbing:
		state = "climb"
	elif wall_dir != 0:
		state = "wall_slide"
	elif not on_floor:
		if _flip > 0.0 or _tuck > 0.0:
			state = "double_jump"
		elif vel.y < -2.5:
			state = "fall"
		else:
			state = "jump"
	elif crouching:
		state = "crouch_walk" if absf(vel.x) > 0.3 else "crouch"
	elif pushing or shove_time > 0.0:
		state = "push"
	else:
		var pace := "run" if absf(vel.x) > 0.5 * tuning.pf_run_speed else "walk"
		state = pace if absf(vel.x) > 0.5 else "idle"
	if not player.has_anim(state):
		state = {"crouch": "idle", "crouch_walk": "walk", "wall_slide": "jump", "fall": "jump",
			"double_jump": "jump", "push": "walk"}.get(state, state)
	return state


func _place_player() -> void:
	if not driving:
		return
	var turn := 0.0 if climbing else -PI / 2.0 * facing
	var place := Transform3D(Basis(Vector3.UP, turn), Vector3(pos.x, pos.y, 0.0))
	if _flip > 0.0:
		# The double jump's somersault, forwards, about the middle of the body.
		var k := 1.0 - _flip / FLIP_TIME
		var angle := -facing * TAU * (k * k * (3.0 - 2.0 * k))
		var middle := Vector3(pos.x, pos.y + 0.8, 0.0)
		place = Transform3D(Basis(Vector3.BACK, angle), middle) * Transform3D(Basis(Vector3.UP, turn), Vector3(0.0, -0.8, 0.0))
	player.transform = global_transform * place
	player.visible = _hurt <= 0.0 or fmod(_hurt, 0.2) > 0.08
	# The shadow lies on what is under your feet, smaller the higher you are.
	var under := _ground_under()
	_shadow.visible = under > -50.0 and not climbing
	_shadow.position = Vector3(pos.x, under + 0.02, -0.3)
	_shadow.scale = Vector3(3.2, 1.0, 1.0) * clampf(1.0 - (pos.y - under) * 0.22, 0.35, 1.0)
	var state := _anim_state()
	var moving := absf(vel.y) > 0.1 or absf(pos.x - _climb_x) > 0.02
	player.anim_speed = 0.0 if state == "climb" and not moving else 1.0
	player.anim_rate = time_scale
	player.anim_state = state
	player.guard = (blocking or shove_time > 0.0) and state != "hurt"
	# The model swings its own axe, if it can.
	_axe.visible = _attack > 0.0 and not player.has_anim("attack")
	if _attack > 0.0:
		var u := 1.0 - _attack / tuning.pf_attack_time
		_axe.position = Vector3(pos.x + facing * 0.55, pos.y + 1.1, 0.3)
		_axe.rotation = Vector3(0.0, 0.0, -facing * lerpf(-1.2, 1.6, u))


## The height of what the player would land on, straight down (for the
## shadow only); -99 over a drop.
func _ground_under() -> float:
	var cx := floori(pos.x)
	for cy in range(floori(pos.y + 0.05) - 1, -1, -1):
		if level.solid(cx, cy) or level.one_way(cx, cy):
			return cy + 1.0
	return -99.0


## Where the camera should look (on the play plane).
func focus() -> Vector2:
	return pos + Vector2(_look, 1.2)
