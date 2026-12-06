class_name PlatformSection
extends Node3D
## The 2D platformer behind an entrance in the runner: one hand-made level,
## played from the side. Positions are 2D (x right, y up) on the play plane
## z = 0 of this node; the art is 3D, staged as 2D. step() is one fixed tick
## and returns "exit" at the way out, "dead" when the hearts run out.

const SIZE := Vector2(0.7, 1.7) ## the player's box
const CRATE := Vector2(0.98, 0.98)

var level: PlatformLevel
var tuning: GameTuning
var player: Player ## the runner's character, driven from here

var pos := Vector2.ZERO ## player feet
var vel := Vector2.ZERO
var facing := 1
var on_floor := false
var climbing := false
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

var crates: Array[Dictionary] = [] ## {pos, start, vel_y, node}
var enemies: Array[PlatformEnemy] = []
var items: Array[Dictionary] = [] ## {pos, kind: "rune"/"coin", node, taken}
var levers: Array[Dictionary] = [] ## {cell, gate: "G"/"K", node, pulled}
var flags: Array[Dictionary] = [] ## {cell, node, on}
var gates := {} ## "G"/"K": Array of nodes
var bolts: Array[Dictionary] = [] ## the volve's rune bolts: {pos, vel, node, life}
var exit_cell := Vector2i.ZERO
var _axe: Node3D
var _shadow: Node3D ## the soft shadow under the player's feet


func setup(data: Dictionary, game_tuning: GameTuning, runner: Player) -> void:
	level = PlatformLevel.parse(data)
	tuning = game_tuning
	player = runner
	max_hearts = tuning.pf_hearts + Settings.bonus_hearts()
	hearts = max_hearts
	var start := level.first("S")
	pos = Vector2(start.x + 0.5, start.y)
	checkpoint = pos
	exit_cell = level.first("X")
	PlatformArt.build_level(self, level)
	for cell in level.find("C"):
		var node := PlatformArt.crate()
		add_child(node)
		var at := Vector2(cell.x + 0.5, cell.y)
		crates.append({"pos": at, "start": at, "vel_y": 0.0, "node": node})
	for c: String in PlatformEnemy.KINDS:
		for cell in level.find(c):
			var kind: String = PlatformEnemy.KINDS[c]
			var node := EnemyArt.build(kind)
			node.add_child(PlatformArt.shadow(1.5 if kind == "wolf" else 1.0))
			add_child(node)
			# They start off walking away from you.
			var away := 1 if cell.x >= start.x else -1
			enemies.append(PlatformEnemy.new(kind, Vector2(cell.x + 0.5, cell.y), away, node))
	for pair: Array in [["r", "rune"], ["o", "coin"], ["+", "heart"]]:
		for cell in level.find(pair[0]):
			var node: Node3D = PlatformArt.rune() if pair[1] == "rune" else (
				PlatformArt.coin() if pair[1] == "coin" else PlatformArt.heart())
			node.position = Vector3(cell.x + 0.5, cell.y + 0.5, 0.0)
			add_child(node)
			items.append({"pos": Vector2(cell.x + 0.5, cell.y + 0.5), "kind": pair[1], "node": node, "taken": false})
	for pair: Array in [["p", "G"], ["q", "K"]]:
		for cell in level.find(pair[0]):
			var node := PlatformArt.lever()
			node.position = Vector3(cell.x + 0.5, cell.y, -0.3)
			add_child(node)
			levers.append({"cell": cell, "gate": pair[1], "node": node, "pulled": false})
		gates[pair[1]] = []
		for cell in level.find(pair[1]):
			var node := PlatformArt.gate()
			node.position = Vector3(cell.x + 0.5, cell.y, 0.0)
			add_child(node)
			gates[pair[1]].append(node)
	for cell in level.find("F"):
		var node := PlatformArt.flag()
		node.position = Vector3(cell.x + 0.5, cell.y, -0.4)
		add_child(node)
		flags.append({"cell": cell, "node": node, "on": false})
	_axe = PlatformArt.axe()
	_axe.visible = false
	add_child(_axe)
	_shadow = PlatformArt.shadow()
	add_child(_shadow)
	_place_player()


## Background colour and light for the theme, for the game's environment.
func look() -> Dictionary:
	return PlatformArt.THEMES[level.theme]


## A rune bolt from the volve's staff, flying straight and slow.
func cast_bolt(from: Vector2, dir: int) -> void:
	var node := EnemyArt.bolt()
	add_child(node)
	bolts.append({"pos": from, "vel": Vector2(dir * 4.5, 0.0), "node": node, "life": 4.0})
	Sound.play("gate", 2.0)


func rune_total() -> int:
	return items.filter(func(i: Dictionary) -> bool: return i.kind == "rune").size()


func crate_rects(except := -1) -> Array[Rect2]:
	var rects: Array[Rect2] = []
	for i in crates.size():
		if i != except:
			var c: Vector2 = crates[i].pos
			rects.append(Rect2(c.x - CRATE.x * 0.5, c.y, CRATE.x, CRATE.y))
	return rects


## input: {left, right, up, down, jump (held), jump_pressed, action_pressed}
func step(dt: float, input: Dictionary) -> String:
	_hurt = maxf(_hurt - dt, 0.0)
	_attack = maxf(_attack - dt, 0.0)
	_drop = maxf(_drop - dt, 0.0)
	_grab_wait = maxf(_grab_wait - dt, 0.0)
	_stun = maxf(_stun - dt, 0.0)
	_cool = maxf(_cool - dt, 0.0)
	if _stun > 0.0:
		input = {} # knocked back: no control for a moment
	_clang = maxf(_clang - dt, 0.0)
	_buffer = tuning.pf_jump_buffer if input.get("jump_pressed", false) else maxf(_buffer - dt, 0.0)
	var dir := int(input.get("right", false)) - int(input.get("left", false))
	# Shield up (not on a ladder, not mid-swing): you keep facing the way you
	# were and back off slowly, so it stays between you and the danger.
	blocking = input.get("block", false) and not climbing and _attack <= 0.0
	if dir != 0 and not blocking:
		facing = dir
	_step_crates(dt)
	if climbing:
		_step_climb(dt, input, dir)
	else:
		_step_move(dt, input, dir)
	if input.get("action_pressed", false):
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
	# Grab a ladder by pressing up or down on it, a rope by touching it in the air.
	var body := _climbable(_cell_of(0.4)) or _climbable(_cell_of(1.2))
	var below := _climbable(_cell_of(-0.3))
	var on_rope := level.rope(floori(pos.x), floori(pos.y + 1.2))
	if _grab_wait <= 0.0 and ((body and input.get("up", false)) or (below and on_floor and input.get("down", false))
			or (on_rope and not on_floor)):
		climbing = true
		vel = Vector2.ZERO
		_coyote = 0.0
		_buffer = 0.0
		pos.x = floori(pos.x) + 0.5
		if below and not body:
			pos.y -= 0.15
		return
	var accel := tuning.pf_accel if on_floor else tuning.pf_air_accel
	var target := dir * tuning.pf_run_speed * (tuning.pf_block_speed if blocking else 1.0)
	var extra := crate_rects()
	# Pushing a crate: it slides if nothing is in its way, and slows you down.
	if on_floor and dir != 0:
		var reach := Rect2(pos.x - SIZE.x * 0.5 + dir * 0.06, pos.y + 0.05, SIZE.x, SIZE.y - 0.1)
		for i in crates.size():
			var c: Dictionary = crates[i]
			var r := Rect2(c.pos.x - CRATE.x * 0.5, c.pos.y, CRATE.x, CRATE.y)
			if reach.intersects(r) and absf(c.pos.y - pos.y) < 0.3:
				target = dir * tuning.pf_push_speed
				var others := crate_rects(i)
				var moved := level.move(c.pos, CRATE, Vector2(dir * tuning.pf_push_speed, 0.0), dt, others)
				c.pos = moved.pos
				extra = crate_rects()
	vel.x = move_toward(vel.x, target, accel * dt)
	# Jumping, with a moment's grace after an edge and before landing.
	var jump_speed := sqrt(2.0 * tuning.pf_gravity * tuning.pf_jump_height)
	if _buffer > 0.0 and (on_floor or _coyote > 0.0):
		_buffer = 0.0
		_coyote = 0.0
		if input.get("down", false) and _on_one_way():
			_drop = 0.25
		else:
			vel.y = jump_speed
			_cut = false
			Sound.play("jump")
	# Letting go of jump early cuts a jump short (not bounces: they set _cut).
	if not input.get("jump", false) and vel.y > jump_speed * tuning.pf_jump_cut and not _cut:
		vel.y = jump_speed * tuning.pf_jump_cut
		_cut = true
	var gravity := tuning.pf_gravity * (tuning.pf_fall_gravity if vel.y < 0.0 else 1.0)
	vel.y = maxf(vel.y - gravity * dt, -tuning.pf_max_fall)
	var moved := level.move(pos, SIZE, vel, dt, extra, _drop > 0.0)
	pos = moved.pos
	vel = moved.vel
	on_floor = moved.floor
	_coyote = tuning.pf_coyote if on_floor else maxf(_coyote - dt, 0.0)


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
		vel = Vector2(dir * tuning.pf_run_speed, sqrt(2.0 * tuning.pf_gravity * tuning.pf_jump_height) * 0.75)
		Sound.play("jump")
		return
	vel = Vector2(0.0, up * tuning.pf_climb_speed)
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
			c.vel_y = 0.0
		if c.pos.y < -5.0:
			c.pos = c.start
			c.vel_y = 0.0
		c.node.position = Vector3(c.pos.x, c.pos.y + CRATE.y * 0.5, 0.0)


## The action button: pull a lever within reach, otherwise swing the axe.
func _act() -> void:
	for l in levers:
		if not l.pulled and absf(l.cell.x + 0.5 - pos.x) < 1.2 and absf(l.cell.y - pos.y) < 1.2:
			l.pulled = true
			level.open_gates[l.gate] = true
			PlatformArt.pull(l.node)
			for g: Node3D in gates[l.gate]:
				PlatformArt.open(g)
			Sound.play("gate")
			return
	if _attack <= 0.0 and _cool <= 0.0 and not blocking:
		_attack = tuning.pf_attack_time
		_cool = tuning.pf_attack_time + 0.15
		_swing += 1
		Sound.play("slide")


func _box() -> Rect2:
	return Rect2(pos.x - SIZE.x * 0.5, pos.y, SIZE.x, SIZE.y)


func _step_world(dt: float) -> String:
	var me := _box()
	# Enemies: each behaves its own way (see PlatformEnemy). The axe hits
	# what is in front of you, once per swing; landing on one stomps it.
	var reach := tuning.pf_axe_reach
	var swing := Rect2(pos.x + (0.0 if facing > 0 else -reach), pos.y + 0.3, reach, 1.3)
	var striking := _attack > 0.0 and _attack < tuning.pf_attack_time - tuning.pf_axe_windup
	for e in enemies:
		e.step(dt, self)
		if not e.harmful():
			continue
		var r := e.rect()
		if striking and e.hit_swing != _swing and swing.intersects(r):
			e.hit_swing = _swing
			if e.take_hit(pos.x, false):
				Sound.play("hit", 1.6)
			else:
				Sound.play("hit", 2.4) # clang off the shield
				vel.x = -facing * 5.0
				_stun = 0.15
			continue
		if me.intersects(r):
			if vel.y < 0.0 and pos.y > e.pos.y + e.size.y * 0.5:
				e.take_hit(pos.x, true)
				Sound.play("hit", 1.6)
				vel.y = sqrt(2.0 * tuning.pf_gravity * 1.2)
				_cut = true
			elif _shielded(e.pos.x):
				e.shove(pos.x)
				_bounce()
			else:
				_hurt_by(signf(pos.x - e.pos.x))
		elif me.intersects(e.attack_rect()):
			if _shielded(e.pos.x):
				e.shove(pos.x)
				_bounce()
			else:
				_hurt_by(e.dir)
	# Rune bolts: they hurt, break on walls, and the axe breaks them too.
	for b in bolts.duplicate():
		b.pos += b.vel * dt
		b.life -= dt
		b.node.position = Vector3(b.pos.x, b.pos.y, 0.0)
		b.node.rotation.z += dt * 6.0
		var gone: bool = b.life <= 0.0 or level.solid(floori(b.pos.x), floori(b.pos.y))
		if not gone and striking and swing.grow(0.2).has_point(b.pos):
			gone = true
			Sound.play("hit", 2.0)
		elif not gone and blocking and signf(b.vel.x) == -facing and me.grow(0.35).has_point(b.pos):
			gone = true # caught on the shield
			_bounce()
		elif not gone and me.grow(0.1).has_point(b.pos):
			gone = true
			_hurt_by(signf(b.vel.x))
		if gone:
			b.node.queue_free()
			bolts.erase(b)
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
				Sound.play("treasure", 1.3)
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
	# Falling out of the level.
	if pos.y < -4.0:
		hearts -= 1
		Sound.play("hit")
		pos = checkpoint
		vel = Vector2.ZERO
		climbing = false
		_hurt = tuning.pf_hurt_time
	if hearts <= 0:
		return "dead"
	if absf(exit_cell.x + 0.5 - pos.x) < 0.6 and absf(exit_cell.y - pos.y) < 1.0:
		return "exit"
	return ""


## True if the shield is up and faces something at x.
func _shielded(x: float) -> bool:
	return blocking and (signf(x - pos.x) == facing or is_zero_approx(x - pos.x))


## Something rang off the shield: no harm, a clang, and a short slide back.
func _bounce() -> void:
	if _clang > 0.0:
		return
	_clang = 0.3
	vel.x = -facing * tuning.pf_block_push
	Sound.play("hit", 2.4)
	Settings.buzz(30)


func _hurt_by(from: float) -> void:
	if _hurt > 0.0:
		return
	hearts -= 1
	_hurt = tuning.pf_hurt_time
	_stun = 0.25
	_cut = true
	climbing = false
	vel = Vector2(from * 6.0, 7.0)
	Sound.play("hit")
	Settings.buzz(80)


## Back on your feet at the last checkpoint with full hearts (after paying to continue).
func revive() -> void:
	hearts = max_hearts
	pos = checkpoint
	vel = Vector2.ZERO
	climbing = false
	_hurt = tuning.pf_hurt_time


func _place_player() -> void:
	var turn := 0.0 if climbing else -PI / 2.0 * facing
	player.transform = global_transform * Transform3D(Basis(Vector3.UP, turn), Vector3(pos.x, pos.y, 0.0))
	player.visible = _hurt <= 0.0 or fmod(_hurt, 0.2) > 0.08
	# The shadow lies on what is under your feet, smaller the higher you are.
	var under := _ground_under()
	_shadow.visible = under > -50.0 and not climbing
	_shadow.position = Vector3(pos.x, under + 0.02, -0.3)
	_shadow.scale = Vector3(3.2, 1.0, 1.0) * clampf(1.0 - (pos.y - under) * 0.22, 0.35, 1.0)
	var pace := "run" if absf(vel.x) > 0.5 * tuning.pf_run_speed else "walk"
	var state := "jump" if not on_floor and not climbing else (pace if absf(vel.x) > 0.5 else "idle")
	if _stun > 0.0 and _hurt > 0.0:
		state = "hurt"
	elif _attack > 0.0:
		state = "attack"
	elif climbing:
		state = "climb"
	player.anim_speed = 0.0 if state == "climb" and absf(vel.y) < 0.1 else 1.0
	player.anim_state = state
	player.guard = blocking and state != "hurt"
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
