class_name PlatformEnemy
extends RefCounted
## One enemy in a 2D section, and how it fights. Each kind has its own way of
## moving and a small moveset with clear tells and an opening afterwards:
##
##   wolf    trots on patrol; stalks you low at lunging distance, crouches
##           (ears flat) and lunges; snaps if you come close; springs back out
##           of reach after an attack, or from your swing. Open as it lands.
##   vette   a pest: hops in and out, pounces on you, and if it gets hold of
##           you it steals a few of the coins you found here and runs off
##           with them (beat it to get them back).
##   viking  shuffles up behind his shield (an axe from the front is blocked,
##           and he lifts it over his head if you jump at him): an overhead
##           chop, a quick jab if you hug him or hit his shield, and a shield
##           bash that breaks your guard if you hide behind yours. He steps
##           back after an attack. Open while he strikes and just after.
##   draug   shambles after you, slow and relentless and hard to knock back:
##           a slow heavy swing, and a grab that goes through your shield and
##           pulls you in. Beaten, it falls to a heap of bones and rises again
##           angrier and faster; beaten again it bursts apart for good.
##   volve   hovers out of reach and drifts away from you: a rune bolt, three
##           bolts in a fan (do not jump), and a rune trap under your feet
##           (move!); blinks away if you get close.
##
## Windups flash yellow before a blow the shield stops, red before one it
## does not (bash, grab, trap). Groups take turns: one melee attack at a time
## (PlatformSection.may_attack).

const KINDS := {"e": "wolf", "w": "wolf", "v": "vette", "V": "viking", "d": "draug", "m": "volve"}
const SIZES := {"wolf": Vector2(1.2, 0.8), "vette": Vector2(0.6, 1.0), "viking": Vector2(0.8, 1.7),
	"draug": Vector2(0.8, 1.6), "volve": Vector2(0.7, 1.6)}
const HEALTH := {"wolf": 1, "vette": 1, "viking": 2, "draug": 2, "volve": 2}
const WALK := {"wolf": 2.2, "vette": 2.6, "viking": 1.1, "draug": 0.7, "volve": 0.5} ## m/s on patrol
const CHASE := {"wolf": 1.3, "vette": 3.2, "viking": 1.6, "draug": 0.7, "volve": 1.0} ## m/s when it has seen you
const RAGE_SPEED := 1.2 ## the draug, risen again
const ACCEL := {"wolf": 16.0, "vette": 30.0, "viking": 9.0, "draug": 3.5, "volve": 4.0} ## m/s²: how fast it gets going and stops
const TURN_TIME := {"wolf": 0.2, "vette": 0.14, "viking": 0.28, "draug": 0.55, "volve": 0.32} ## s to turn round
const HITSTUN := {"wolf": 0.4, "vette": 0.4, "viking": 0.7, "draug": 0.3, "volve": 0.55} ## s open after being hit
## The ground speed each gait animation is made for (tools/blender/enemy_anim.py
## SPEEDS): the playback is scaled by the real speed, so the feet do not slide.
const GAIT := {"wolf:walk": 2.2, "wolf:stalk": 1.3, "vette:run": 3.2, "vette:flee": 3.2, "viking:walk": 1.1,
	"draug:walk": 0.7, "draug:run": 1.2, "volve:walk": 1.0}
## Melee moves: s of windup (your warning), of the blow, of recovery (your
## opening); how far it reaches; `dash` m/s it moves in with the blow;
## `kind`: "hit" costs a heart unless blocked, "bash" breaks a raised shield,
## "grab" goes through the shield and pulls you in.
const MOVES := {
	"chop": {"windup": 0.6, "swing": 0.2, "rest": 0.8, "reach": 1.5, "dash": 0.0, "kind": "hit"},
	"jab": {"windup": 0.37, "swing": 0.13, "rest": 0.47, "reach": 1.35, "dash": 1.5, "kind": "hit"},
	"bash": {"windup": 0.57, "swing": 0.27, "rest": 0.7, "reach": 1.0, "dash": 5.0, "kind": "bash"},
	"swing": {"windup": 0.87, "swing": 0.27, "rest": 1.0, "reach": 1.7, "dash": 0.0, "kind": "hit"},
	"grab": {"windup": 0.6, "swing": 0.3, "rest": 0.8, "reach": 1.1, "dash": 5.0, "kind": "grab"},
	"snap": {"windup": 0.3, "swing": 0.13, "rest": 0.4, "reach": 0.9, "dash": 4.0, "kind": "hit"},
}
const WINDUP := 0.6 ## s the viking holds his axe up before the chop: your warning
const CROUCH := 0.5 ## s the wolf crouches before it lunges
const LUNGE_SPEED := 7.5
const CHARGE := 0.8 ## s her staff glows before a bolt
const CHARGE3 := 1.1 ## ... before the fan of three
const TRAP_WINDUP := 0.6 ## s she lifts her staff before the trap appears (it then takes pf_trap_fuse to go off)
const BLINK := 4.0 ## m she blinks away when you come close
const BONES_TIME := 4.0
const RISE_TIME := 1.0
const STEAL := 3 ## coins a vette takes
const FLEE_TIME := 4.5 ## s it runs with them before it is gone
## Dying: s until the figure starts to dissolve, s the dissolve takes.
const DEATH := {"wolf": [0.7, 0.4], "vette": [0.8, 0.3], "viking": [1.0, 0.4], "draug": [0.1, 0.5], "volve": [0.3, 0.65]}
## Seconds of cross-fade into an animation (default 0.14).
const BLEND := {"chop": 0.02, "jab": 0.02, "bash": 0.02, "swing": 0.03, "grab": 0.03, "snap": 0.02, "lunge": 0.04,
	"hurt": 0.04, "death": 0.05, "stagger": 0.06, "hop": 0.05, "pounce": 0.05, "bones": 0.06, "block": 0.06,
	"block_up": 0.06, "block_hit": 0.03, "cast": 0.03, "cast3": 0.03, "trap": 0.03, "backhop": 0.05, "land": 0.04,
	"idle": 0.2, "wait": 0.12, "walk": 0.18, "run": 0.18, "stalk": 0.2}
const TELL := Color(1.0, 0.85, 0.35) ## flashes before a blow the shield stops
const TELL_RED := Color(1.0, 0.25, 0.12) ## ... before one it does not

var kind := "wolf"
var pos := Vector2.ZERO ## feet
var vel := Vector2.ZERO
var dir := 1
var size := Vector2.ONE
var hp := 1
var alive := true
## walk (patrol), chase, retreat, block, windup, swing, rest, stagger; wolf:
## crouch, lunge, backhop; vette: wait, hop, pounce, flee; draug: bones,
## rise; volve: charge, cast.
var state := "walk"
var move := "" ## the attack it is in (MOVES, or lunge, pounce, bolt, triple, trap)
var timer := 0.0
var node: Node3D
var hit_swing := -1 ## the player's axe swing that last hit it (one hit per swing)
var on_floor := false
var dying := -1.0 ## s since the killing blow; -1 while it lives
var gone := false ## dissolved: nothing left to show or step
var rage := false ## a draug that has risen again
var loot := 0 ## coins a vette is running off with
var hit_done := false ## this blow has already landed on something
var crowd := 0.0 ## m/s the others push it aside (set by the section)
var block_up := false ## the viking's shield is over his head
var shoved_by := -1 ## the player's shield shove that last threw it (one throw per shove)
var _drag := 7.0 ## how fast a knock back eases out (less after a shove: it slides further)
var _want := 0.0 ## the speed it is after this tick
var _snap := false ## ... taken at once (a leap), not eased into
var _wait := 0.0 ## s until it may attack again
var _n := 0 ## attacks so far: picks the next one, so the pattern can be learned
var _counter := false ## the viking answers a hit on his shield with a jab
var _follow := "" ## the move that comes straight after this one
var _dodge := 0.0
var _grab_wait := 0.0
var _flee := 0.0
var _hurt := 0.0 ## s the flinch is shown
var _flash := 0.0
var _knock := 0.0
var _landed := 0.0
var _phase := 0.0
var _turn := 0.0 ## s left of turning round
var _face := 1.0 ## where the figure looks, eased from -1 to 1 through the camera
var _pop := 0.0
var _stage := 0 ## how far the death has come (its effects)
var _hit_from := 1 ## the side the killing blow came from
var _glint := false
var _blink_wait := 0.0
var _block_hit := 0.0
var _crystal: Node3D
var _anim: AnimationPlayer ## the model's animations; null for a figure of simple shapes
var _mesh: GeometryInstance3D
var _clip := "" ## the animation playing
var _tint := Color(0, 0, 0, 0)
var _dissolve := 0.0
var _turn_angle := 1.2
var _dt := 0.0
var _leap := 0.0 ## the wolf's speed in this lunge
var _escaped := false ## a vette that got away with the coins


func _init(enemy_kind: String, at: Vector2, facing: int, model: Node3D) -> void:
	kind = enemy_kind
	pos = at
	dir = facing
	_face = facing
	size = SIZES[kind]
	hp = HEALTH[kind]
	node = model
	_turn_angle = PI / 2.0 - EnemyArt.turn(kind)
	_crystal = model.find_child("Crystal", true, false)
	var players := model.find_children("*", "AnimationPlayer", true, false)
	if not players.is_empty():
		_anim = players.front()
		var meshes := model.find_children("*", "MeshInstance3D", true, false)
		for m: MeshInstance3D in meshes:
			if m.skin != null:
				_mesh = m
	if kind == "vette":
		state = "wait"
	_animate(0.0, 1.0)


func rect() -> Rect2:
	return Rect2(pos.x - size.x * 0.5, pos.y, size.x, size.y)


## Touching it hurts (not while it is a heap of bones, reeling, or dying).
func harmful() -> bool:
	return alive and state != "bones" and state != "rise" and state != "stagger"


## It can be hit (a heap of bones cannot).
func hittable() -> bool:
	return alive and state != "bones" and state != "rise"


## The viking is behind his shield.
func guarded() -> bool:
	return kind == "viking" and (state == "walk" or state == "chase" or state == "retreat" or state == "block")


## A blow is in the air this far in front of it (empty when it is not striking).
func attack_rect() -> Rect2:
	if state == "swing" and not hit_done and MOVES.has(move):
		var reach: float = MOVES[move].reach
		return Rect2(pos.x + (0.1 if dir > 0 else -0.1 - reach), pos.y + 0.15, reach, 1.45)
	return Rect2()


## What the blow in attack_rect() does: "hit", "bash" or "grab".
func attack_kind() -> String:
	return MOVES[move].kind if MOVES.has(move) else "hit"


## In a windup or a blow: the others wait their turn.
func attacking() -> bool:
	return alive and (state == "windup" or state == "swing" or state == "crouch" or state == "lunge" or state == "pounce")


## A hit from the axe (from_x: where the player stands; power 2: the combo's
## last blow) or a stomp. Returns 0 if the shield took it, 1 if it hurt, 2 if
## it brought the enemy down, 3 if it broke the viking's guard.
func take_hit(from_x: float, stomp: bool, power := 1) -> int:
	if not hittable():
		return 0
	var side := 1 if from_x > pos.x else -1
	if guarded() and ((stomp and block_up and state == "block") or (not stomp and side == dir)):
		if power >= 2 and not stomp:
			stagger(0.95)
			vel = Vector2(-side * 3.0, 0.0)
			_knock = 0.2
			return 3
		# It rings off his shield; he answers.
		_block_hit = 0.3
		state = "block"
		timer = 0.3
		_counter = true
		_wait = minf(_wait, 0.25)
		return 0
	hp -= 1
	_flash = 0.14
	_hit_from = side
	if hp > 0:
		var heavy := 1.0 if kind != "draug" else 0.35 # the draug barely gives way
		vel = Vector2(-side * (3.0 + 1.5 * power) * heavy, 2.5 * heavy)
		_knock = 0.28
		_hurt = 0.33
		state = "rest"
		move = ""
		timer = HITSTUN[kind] + (0.25 if power >= 2 else 0.0)
		_follow = ""
		_wait = maxf(_wait, 0.3)
		return 1
	if kind == "draug" and not rage:
		Sound.play("draug", 1.3)
		state = "bones"
		move = ""
		timer = BONES_TIME
		vel = Vector2.ZERO
		_stage = -1 # the bones scatter (see step)
		return 2
	alive = false
	dying = 0.0
	_stage = 0
	state = "dead"
	move = ""
	if kind == "wolf":
		vel = Vector2(-side * (5.5 + power), 4.5)
	elif kind == "vette":
		vel = Vector2(-side * (3.0 + power), 7.0)
	elif kind == "volve":
		vel = Vector2(-side * 1.5, 0.0)
	elif kind == "draug":
		vel = Vector2(-side * 2.0, 0.0)
	else:
		vel = Vector2(-side * (2.5 + power), 0.0)
	if stomp:
		vel = Vector2(vel.x * 0.3, 0.0)
	return 2


## Bounced off the player's shield: knocked back, no damage, and its attack
## is spent.
func shove(from_x: float) -> void:
	var side := 1 if from_x > pos.x else -1
	vel = Vector2(-side * 4.0, 2.0)
	_knock = 0.28
	if state == "swing" or state == "lunge" or state == "pounce" or state == "windup" or state == "crouch":
		state = "rest"
		move = ""
		timer = 0.7
		_follow = ""
	hit_done = true


## Thrown back by the player's shield shove towards `side` at about `speed`
## m/s (how far by its weight), over edges too. Reels a moment after, but a
## draug only staggers back.
func push_off(side: int, speed: float) -> void:
	var weight: float = {"wolf": 1.0, "vette": 1.15, "viking": 0.7, "draug": 0.3, "volve": 0.8}[kind]
	vel = Vector2(side * speed * weight, 3.0 * weight)
	_knock = 0.55
	_drag = 2.0
	if kind != "draug":
		stagger(0.6 + 0.3 * weight)
	elif state == "swing" or state == "windup":
		state = "rest"
		move = ""
		timer = 0.6
		_follow = ""
	hit_done = true


## Parried, or its guard broken: it reels for `time` s, wide open.
func stagger(time: float) -> void:
	state = "stagger"
	move = ""
	timer = time
	_follow = ""
	hit_done = true
	block_up = false
	_wait = 0.4


## The vette has its claws on your coins: off it runs.
func steal(coins: int, from_x: float) -> void:
	loot = coins
	state = "flee"
	_flee = FLEE_TIME
	dir = -1 if from_x > pos.x else 1
	vel = Vector2(dir * 4.0, 5.0)
	_knock = 0.2
	hit_done = true
	Sound.play("vette", 1.35)


## The draug has hold of the player: the heavy swing follows at once.
func grabbed() -> void:
	hit_done = true
	_follow = "swing"
	state = "rest"
	timer = 0.25


func step(dt: float, s: PlatformSection) -> void:
	_flash = maxf(_flash - dt, 0.0)
	_knock = maxf(_knock - dt, 0.0)
	_hurt = maxf(_hurt - dt, 0.0)
	_blink_wait = maxf(_blink_wait - dt, 0.0)
	_wait = maxf(_wait - dt, 0.0)
	_dodge = maxf(_dodge - dt, 0.0)
	_grab_wait = maxf(_grab_wait - dt, 0.0)
	_landed = maxf(_landed - dt, 0.0)
	_block_hit = maxf(_block_hit - dt, 0.0)
	_turn = maxf(_turn - dt, 0.0)
	_pop = maxf(_pop - dt, 0.0)
	timer = maxf(timer - dt, 0.0)
	_dt = dt
	if gone:
		return
	if not alive:
		_step_dying(dt, s)
		return
	if _stage == -1:
		# The draug comes apart into its heap.
		_stage = 0
		s.fx.chips(pos + Vector2(0.0, 1.0), Vector2(-_hit_from, 0.6), 8, Color(0.82, 0.8, 0.68), 5.0, pos.y + 0.03)
		s.fx.dust(pos + Vector2(0.0, 0.1), 6, Color(0.6, 0.72, 0.62, 0.5))
	var to_player := s.pos - pos
	var near := absf(to_player.y) < 1.2
	var d := absf(to_player.x)
	_want = 0.0
	_snap = false
	match kind:
		"wolf":
			_wolf(s, to_player, near, d)
		"vette":
			_vette(s, to_player, d)
		"viking":
			_viking(s, to_player, near, d)
		"draug":
			_draug(s, to_player, near, d)
		"volve":
			_volve(s, to_player, near, d)
	if _glint:
		_glint = false
		var red: bool = MOVES.has(move) and MOVES[move].kind != "hit"
		s.fx.star(pos + Vector2(dir * 0.35, size.y * 0.95), TELL_RED if red else Color(1.0, 0.97, 0.8), 0.5, 0.2)
	if _knock <= 0.0:
		_drag = 7.0
	if _knock > 0.0:
		vel.x *= exp(-dt * _drag) # thrown back: fast at first, easing out
	elif _snap or not on_floor:
		if _snap:
			vel.x = _want
	else:
		vel.x = move_toward(vel.x, _want + crowd, ACCEL[kind] * dt)
	vel.y = maxf(vel.y - s.tuning.pf_gravity * dt, -s.tuning.pf_max_fall)
	# Nobody walks off a ledge: patrols turn round, the rest stop at the edge.
	var heading := signf(vel.x)
	if on_floor and heading != 0.0 and _knock <= 0.0 and state != "lunge" and state != "pounce" and state != "hop" \
			and state != "backhop" and not (state == "flee" and vel.y > 0.0):
		var ahead := Vector2i(floori(pos.x + heading * (size.x * 0.5 + 0.08)), floori(pos.y - 0.1))
		if not (s.level.solid(ahead.x, ahead.y) or s.level.one_way(ahead.x, ahead.y)):
			if state == "walk":
				_turn_to(-dir)
			vel.x = 0.0
	var moved := s.level.move(pos, size, vel, dt, s.crate_rects())
	pos = moved.pos
	vel = moved.vel
	on_floor = moved.floor
	if moved.wall != 0 and (state == "walk" or state == "flee"):
		_turn_to(-moved.wall)
	if pos.y < -4.0:
		alive = false
		gone = true
		node.visible = false
		return
	_animate(dt, s.time_scale)


func _turn_to(facing: int) -> void:
	if facing != dir and facing != 0:
		dir = facing
		_turn = TURN_TIME[kind]


## Turns to face the player; true while it is still turning round (it stands
## still meanwhile, so the slow ones can be got behind).
func _look_at(to_player: Vector2) -> bool:
	if absf(to_player.x) > 0.15:
		_turn_to(1 if to_player.x > 0.0 else -1)
	return _turn > 0.0


func _begin(attack: String, s: PlatformSection, windup_scale := 1.0) -> void:
	state = "windup"
	move = attack
	timer = MOVES[attack].windup * windup_scale
	hit_done = false
	_glint = true
	_n += 1
	_follow = ""
	s.attack_started(self)


## The windup, blow and recovery of a melee move; true if it is in one.
func _attack_phase(s: PlatformSection) -> bool:
	match state:
		"windup":
			if not MOVES.has(move):
				return false
			if timer <= 0.0:
				state = "swing"
				timer = MOVES[move].swing
				Sound.play("axe_swing" if kind != "wolf" else "wolf", 0.8 if kind == "viking" else (0.6 if kind == "draug" else 1.3))
			return true
		"swing":
			var dash: float = MOVES[move].dash
			if dash > 0.0:
				_want = dir * dash
				_snap = true
			if timer <= 0.0:
				state = "rest"
				timer = MOVES[move].rest
				s.attack_done()
			return true
		"rest":
			if timer <= 0.0:
				_after_attack(s)
			return true
		"stagger":
			if timer <= 0.0:
				state = "chase" if kind != "vette" else "wait"
			return true
	return false


## What it does once it has recovered from a move.
func _after_attack(s: PlatformSection) -> void:
	var was := move
	move = ""
	if _follow != "":
		var next := _follow
		_begin(next, s, 0.82)
		return
	match kind:
		"viking":
			state = "retreat"
			timer = 0.6
			_wait = 0.7
			_counter = false
		"wolf":
			_wait = 0.8
			if was != "" and not _backhop(s):
				state = "chase"
			elif was == "":
				state = "chase"
		"draug":
			state = "chase"
			_wait = 0.3 if rage else 0.55
		"volve":
			state = "walk"
		_:
			state = "wait"
			timer = 0.2


func _ground_at(level: PlatformLevel, x: float, y: float) -> bool:
	var cx := floori(x)
	var cy := floori(y + 0.01)
	return not level.solid(cx, cy) and (level.solid(cx, cy - 1) or level.one_way(cx, cy - 1))


# --- Wolf ----------------------------------------------------------------------------------

func _wolf(s: PlatformSection, to_player: Vector2, near: bool, d: float) -> void:
	if _attack_phase(s):
		return
	match state:
		"crouch":
			if timer <= 0.0:
				state = "lunge"
				move = "lunge"
				timer = 0.9
				hit_done = false
				vel.y = 6.0
				# It leaps at where you stand (the leap lasts 0.375 s).
				_leap = dir * clampf((d - 0.2) / 0.375, LUNGE_SPEED, LUNGE_SPEED + 2.5)
				_want = _leap
				_snap = true
				Sound.play("wolf")
			return
		"lunge":
			if (on_floor and timer < 0.75) or timer <= 0.0:
				state = "rest"
				timer = 0.45
				vel.x *= 0.3 # it lands and skids to a stop
				s.attack_done()
				s.fx.dust(pos + Vector2(dir * 0.4, 0.05), 4)
				return
			_want = _leap
			_snap = true
			return
		"backhop":
			if on_floor and timer < 0.35:
				state = "chase"
				s.fx.dust(pos + Vector2(-dir * 0.3, 0.05), 3)
			return
		"walk":
			var sees := near and d < 6.5 and (signf(to_player.x) == dir or d < 3.0)
			if sees:
				state = "chase"
			else:
				_want = dir * WALK.wolf
			return
	# Stalking: it keeps at lunging distance, facing you.
	if not near or d > 8.5:
		state = "walk"
		return
	state = "chase"
	if _look_at(to_player) or not on_floor:
		return
	if s.swing_started() and d > 1.4 and d < 2.6 and _dodge <= 0.0 and _backhop(s):
		_dodge = 2.5
		return
	if _wait <= 0.0 and s.may_attack(self):
		if d < 1.5:
			_begin("snap", s)
			return
		if d >= 2.4 and d <= 4.3:
			state = "crouch"
			move = "lunge"
			timer = CROUCH
			_glint = true
			_n += 1
			s.attack_started(self)
			return
	if d > 4.1:
		_want = dir * (WALK.wolf if d > 5.6 else CHASE.wolf)
	elif d < 2.9 and _ground_at(s.level, pos.x - dir * 1.0, pos.y):
		_want = -dir * 1.0


## Springs back out of reach, if there is ground to land on.
func _backhop(s: PlatformSection) -> bool:
	if not on_floor or not _ground_at(s.level, pos.x - dir * 1.7, pos.y) or s.level.solid(floori(pos.x - dir * 1.0), floori(pos.y + 0.3)):
		return false
	state = "backhop"
	move = ""
	timer = 0.6
	vel = Vector2(-dir * 5.2, 4.6)
	on_floor = false
	return true


# --- Vette ---------------------------------------------------------------------------------

func _vette(s: PlatformSection, to_player: Vector2, d: float) -> void:
	if state == "stagger":
		_attack_phase(s)
		return
	if state == "flee":
		_flee -= _dt
		if _flee <= 0.0 or d > 14.0:
			# Away with the loot: gone in a puff.
			alive = false
			dying = DEATH.vette[0] - 0.01
			_stage = 9
			_escaped = true
			loot = 0
			state = "dead"
			return
		if on_floor:
			if _ground_at(s.level, pos.x + dir * 0.9, pos.y):
				_want = dir * CHASE.vette
			else:
				vel.y = 7.5
				_want = dir * CHASE.vette
				_snap = true
		return
	if not on_floor:
		return
	if state == "hop" or state == "pounce":
		_landed = 0.26
		if state == "pounce":
			state = "rest"
			timer = 0.5
			s.attack_done()
		else:
			state = "wait"
			timer = 0.3 + 0.14 * (_n % 2)
		s.fx.dust(pos + Vector2(0.0, 0.05), 2, Color(0.78, 0.72, 0.62, 0.4), 1.0, 0.13)
		return
	if state == "windup":
		if timer <= 0.0:
			state = "pounce"
			hit_done = false
			vel.y = 8.0
			_want = clampf(to_player.x / 0.5, -6.5, 6.5)
			_snap = true
			on_floor = false
			Sound.play("vette", 1.15)
		return
	if state == "rest":
		if timer <= 0.0:
			state = "wait"
			timer = 0.15
		return
	if state != "wait":
		state = "wait"
		timer = 0.4
	if timer > 0.0:
		return
	var hop_dir := dir
	var sees := d < 5.0 and absf(to_player.y) < 2.0 and d > 0.1
	if sees:
		if dir != (1 if to_player.x > 0.0 else -1):
			Sound.play("vette") # turns to you with a giggle
		_turn_to(1 if to_player.x > 0.0 else -1)
		hop_dir = dir
		if d > 1.7 and d < 3.8 and _n % 2 == 1 and _wait <= 0.0 and s.may_attack(self):
			state = "windup"
			move = "pounce"
			timer = 0.4
			_glint = true
			_n += 1
			s.attack_started(self)
			return
		if d < 1.3:
			hop_dir = -dir # in and out: never where you want it
	if not _ground_at(s.level, pos.x + hop_dir * 1.3, pos.y):
		hop_dir = -hop_dir
		if not sees:
			_turn_to(hop_dir)
		if not _ground_at(s.level, pos.x + hop_dir * 1.3, pos.y):
			timer = 0.45
			return
	state = "hop"
	vel.y = 7.5 if _n % 2 == 0 else 6.2
	_want = hop_dir * 2.6
	_snap = true
	on_floor = false
	_n += 1


# --- Viking --------------------------------------------------------------------------------

func _viking(s: PlatformSection, to_player: Vector2, near: bool, d: float) -> void:
	if _attack_phase(s):
		return
	# He reads you: shield up at your swing, over his head if you jump at him.
	var above := not s.on_floor and s.pos.y > pos.y + 0.5 and s.pos.y < pos.y + 4.0 and d < 1.8
	if not (near and d < 7.0) and not above:
		state = "walk"
		block_up = false
		_want = dir * WALK.viking
		return
	if state == "walk":
		state = "chase"
	if _look_at(to_player) and not above:
		return
	if above:
		state = "block"
		block_up = true
		timer = 0.3
		return
	if state == "block":
		if timer <= 0.0:
			state = "chase"
			block_up = false
		return
	block_up = false
	if s.swing_started() and d < 2.6:
		state = "block"
		timer = 0.4
		return
	if state == "retreat":
		if timer <= 0.0:
			state = "chase"
		elif d < 2.4 and _ground_at(s.level, pos.x - dir * 0.9, pos.y):
			_want = -dir * 1.2
		return
	if _wait <= 0.0 and s.may_attack(self):
		if s.block_time > 0.5 and d < 2.2:
			_begin("bash", s)
			return
		if d < 1.0 or (_counter and d < 1.5):
			_begin("jab", s)
			return
		if d < 1.45:
			_begin("jab" if _n % 3 == 2 else "chop", s)
			return
	# Spacing: up to striking distance when it is his turn, otherwise he holds off.
	var keep := 1.3 if (_wait <= 0.6 and s.may_attack(self)) else 2.4
	if d > keep + 0.1:
		_want = dir * CHASE.viking
	elif d < keep - 0.5 and _ground_at(s.level, pos.x - dir * 0.9, pos.y):
		_want = -dir * 0.9


# --- Draug ---------------------------------------------------------------------------------

func _draug(s: PlatformSection, to_player: Vector2, near: bool, d: float) -> void:
	match state:
		"bones":
			if timer <= 0.0:
				state = "rise"
				timer = RISE_TIME
				Sound.play("draug")
				s.fx.dust(pos + Vector2(0.0, 0.1), 5, Color(0.55, 0.75, 0.62, 0.5))
			return
		"rise":
			if timer <= 0.0:
				state = "chase"
				hp = HEALTH.draug
				rage = true # angrier this time, and it will not get up again
				_wait = 0.3
				s.fx.ring(pos + Vector2(0.0, 0.9), TELL_RED, 0.3, 6.0, 0.3)
			return
	if _attack_phase(s):
		return
	var speed := RAGE_SPEED if rage else WALK.draug
	if not (near and d < 8.0):
		state = "walk"
		_want = dir * speed
		return
	state = "chase"
	if _look_at(to_player):
		return
	if _wait <= 0.0 and s.may_attack(self):
		if d < 1.55:
			_begin("swing", s, 0.8 if rage else 1.0)
			return
		var leaving := signf(s.vel.x) == dir and absf(s.vel.x) > 1.0
		if d > 1.5 and d < 2.9 and _grab_wait <= 0.0 and (s.blocking or leaving):
			_begin("grab", s)
			_grab_wait = 4.0
			return
	if d > 1.2:
		_want = dir * speed


# --- Volve ---------------------------------------------------------------------------------

func _volve(s: PlatformSection, to_player: Vector2, near: bool, d: float) -> void:
	if state == "stagger":
		_attack_phase(s)
		return
	var close := absf(to_player.y) < 3.0 and d < 9.0
	if close and d > 0.1 and state != "cast":
		_turn_to(1 if to_player.x > 0.0 else -1)
	# Too close: away in a flash, if there is ground to land on.
	if near and d < 2.0 and _blink_wait <= 0.0 and on_floor:
		for away: float in [-dir * BLINK, dir * BLINK]:
			var x := pos.x + away
			if _ground_at(s.level, x, pos.y) and not s.level.solid(floori(x), floori(pos.y + 1.0)):
				s.fx.runes(pos + Vector2(0.0, 0.9), 8, EnemyArt.TEAL)
				s.fx.ring(pos + Vector2(0.0, 0.9), EnemyArt.TEAL, 0.3, 5.0, 0.25)
				pos.x = x
				vel.x = 0.0
				_blink_wait = 3.0
				if state == "charge":
					s.attack_done()
				state = "rest"
				move = ""
				timer = 0.8
				_pop = 0.25
				_turn_to(1 if s.pos.x > pos.x else -1)
				_face = dir
				s.fx.ring(pos + Vector2(0.0, 0.9), EnemyArt.TEAL, 1.2, -4.0, 0.25)
				Sound.play("gate", 1.6)
				return
	var tip := pos + Vector2(dir * 0.55, 1.75)
	match state:
		"charge":
			var red := move == "trap"
			s.fx.gather(tip, TELL_RED if red else EnemyArt.TEAL, 1, 0.9)
			if timer <= 0.0:
				var from := pos + Vector2(dir * 0.7, 1.25)
				if move == "trap":
					s.lay_trap(s.pos)
					Sound.play("spell_cast", 0.7)
				elif move == "triple":
					for angle: float in [0.0, 13.0, 26.0]:
						s.cast_bolt(from, Vector2(dir * 4.5, 0.0).rotated(deg_to_rad(angle) * dir))
				else:
					s.cast_bolt(from, Vector2(dir * 4.5, 0.0))
				s.fx.ring(from, TELL_RED if red else EnemyArt.TEAL, 0.2, 5.0, 0.2)
				state = "cast"
				timer = 0.35
			return
		"cast":
			if timer <= 0.0:
				state = "rest"
				timer = 1.3
			return
		"rest":
			if timer <= 0.0:
				state = "walk"
				move = ""
			elif close and d < 4.5 and _ground_at(s.level, pos.x - dir * 0.8, pos.y):
				_want = -dir * CHASE.volve # drifts away from you
			return
	if close:
		# Bolt, fan, trap, in turn; the trap sooner if you hide behind your shield or crowd her.
		var pick: String = ["bolt", "triple", "trap"][_n % 3]
		if s.block_time > 0.6 and _n > 0:
			pick = "trap"
		if pick == "triple" and d < 3.5:
			pick = "bolt"
		state = "charge"
		move = pick
		timer = CHARGE3 if pick == "triple" else (TRAP_WINDUP if pick == "trap" else CHARGE)
		_n += 1
		Sound.play("spell_cast", 1.0 if pick == "bolt" else 0.85)
		return
	_want = dir * WALK.volve


# --- Dying ---------------------------------------------------------------------------------

## The body is thrown by the blow and comes to rest while its death plays;
## then it dissolves. Each kind goes its own way.
func _step_dying(dt: float, s: PlatformSection) -> void:
	var before := dying
	dying += dt
	var mid := pos + Vector2(0.0, size.y * 0.55)
	if kind == "volve":
		vel = Vector2(vel.x * exp(-dt * 4.0), 0.0) # she hangs in the air, spinning
	else:
		vel.x = move_toward(vel.x, 0.0, (14.0 if on_floor else 1.5) * dt)
		vel.y = maxf(vel.y - s.tuning.pf_gravity * dt, -s.tuning.pf_max_fall)
	var moved := s.level.move(pos, size, vel, dt, s.crate_rects())
	pos = moved.pos
	vel = moved.vel
	var landed: bool = moved.floor and not on_floor
	on_floor = moved.floor
	if pos.y < -4.0:
		gone = true
		node.visible = false
		return
	var start: float = DEATH[kind][0]
	var length: float = DEATH[kind][1]
	if _stage == 0:
		_stage = 1
		match kind:
			"viking":
				s.fx.chips(mid, Vector2(-_hit_from, 0.5), 6, Color(0.5, 0.34, 0.2))
				Sound.play("hurt", 0.7)
			"wolf":
				s.fx.chips(mid, Vector2(-_hit_from, 0.5), 7, Color(0.5, 0.5, 0.52), 4.0)
				Sound.play("wolf", 1.6) # a yelp
			"vette":
				s.fx.star(mid, Color(1.0, 0.95, 0.7), 0.5)
				Sound.play("vette", 1.7) # a squeak
			"draug":
				# It flies apart: bones every way, the helmet bouncing off, a breath of grave mist.
				s.fx.chips(mid, Vector2(-_hit_from, 0.7), 16, Color(0.84, 0.82, 0.7), 7.0, pos.y + 0.03)
				s.fx.chunk(pos + Vector2(0.0, size.y), Vector2(-_hit_from * 3.5, 7.5), Color(0.5, 0.33, 0.22), 0.2, pos.y + 0.12, CombatFx.DISC, 1.5)
				s.fx.dust(mid, 9, Color(0.5, 0.8, 0.62, 0.55), 2.2, 0.32)
				s.fx.ring(mid, Color(0.6, 1.0, 0.75), 0.3, 7.0, 0.3)
				Sound.play("draug", 0.7)
			"volve":
				# Her crystal cracks in a flash.
				s.fx.star(pos + Vector2(dir * 0.5, 1.85), Color(0.8, 1.0, 0.97), 0.9, 0.25)
				s.fx.sparks(pos + Vector2(dir * 0.5, 1.85), Vector2.UP, 10, EnemyArt.TEAL, 6.0)
				s.fx.ring(mid, EnemyArt.TEAL, 0.3, 6.0, 0.3)
				Sound.play("spell_bolt", 0.6)
	match kind:
		"viking":
			if before < 0.62 and dying >= 0.62: # the axe hits the ground
				s.fx.sparks(pos + Vector2(dir * 0.5, 0.08), Vector2.UP, 4, Color(1.0, 0.86, 0.45), 4.0)
				Sound.play("axe_hit", 0.6)
			if before < 1.05 and dying >= 1.05: # and so does he
				s.fx.dust(pos + Vector2(dir * 0.8, 0.05), 6)
				Sound.play("hit", 0.7)
				s.fx.shake(0.3)
		"wolf":
			if landed:
				s.fx.dust(pos + Vector2(0.0, 0.05), 4)
		"vette":
			if landed or (before < 0.5 and dying >= 0.5 and on_floor):
				if _stage < 2:
					_stage = 2
					s.fx.star(pos + Vector2(0.0, 0.25), Color(1.0, 0.95, 0.7), 0.4)
					s.fx.dust(pos + Vector2(0.0, 0.05), 3)
					Sound.play("hit", 1.6) # bonk
		"volve":
			if fmod(dying, 0.06) < dt:
				s.fx.runes(pos + Vector2(0.0, 0.4 + 0.5 * dying + 0.6), 2, EnemyArt.TEAL, 0.5, 2.2)
	if before < start and dying >= start:
		# It begins to go: dust for the beasts, mist for the dead, runes for the seeress.
		match kind:
			"wolf":
				s.fx.dust(pos + Vector2(0.0, 0.2), 8, Color(0.7, 0.7, 0.74, 0.5), 1.4, 0.26)
			"vette":
				s.fx.dust(pos + Vector2(0.0, 0.3), 8, Color(0.9, 0.86, 0.7, 0.6), 2.0, 0.24)
				s.fx.ring(pos + Vector2(0.0, 0.3), Color(1.0, 0.95, 0.75), 0.2, 5.0, 0.2)
				Sound.play("jump", 1.8) # pop
			"viking":
				s.fx.dust(pos + Vector2(dir * 0.8, 0.15), 6, Color(0.8, 0.7, 0.55, 0.5), 1.2, 0.26)
			"volve":
				s.fx.runes(mid + Vector2(0.0, 0.3), 12, EnemyArt.TEAL, 0.6, 2.4)
	_dissolve = clampf((dying - start) / length, 0.0, 1.0)
	if dying >= start + length:
		if kind == "volve":
			s.fx.ring(mid + Vector2(0.0, 0.4), EnemyArt.TEAL, 0.2, 7.0, 0.3)
		gone = true
		node.visible = false
		return
	_animate(dt, s.time_scale)


# --- Showing it ----------------------------------------------------------------------------

## The animation for what it is doing.
func _clip_name() -> String:
	if not alive:
		return "flee" if _escaped else "death"
	if state == "bones" or state == "rise" or state == "stagger":
		return state
	if _hurt > 0.0:
		return "hurt"
	match state:
		"windup":
			return move + "_windup"
		"swing":
			return move
		"rest":
			return move + "_rest" if _anim.has_animation(move + "_rest") else "rest"
		"crouch", "lunge", "backhop", "pounce":
			return state
		"charge":
			return "charge3" if move == "triple" else ("trap_windup" if move == "trap" else "charge")
		"cast":
			return "cast3" if move == "triple" else ("trap" if move == "trap" else "cast")
		"block":
			return "block_hit" if _block_hit > 0.0 else ("block_up" if block_up else "block")
		"flee":
			return "flee" if on_floor else "hop"
		"hop":
			return "hop"
	if kind == "vette":
		return "land" if _landed > 0.0 else "wait"
	if absf(vel.x) < 0.12 or not on_floor:
		return "idle"
	if kind == "wolf":
		return "stalk" if state == "chase" and absf(vel.x) < 1.8 else "walk"
	if kind == "draug" and rage:
		return "run"
	return "walk"


func _play(name: String, speed: float) -> void:
	if not _anim.has_animation(name):
		name = "rest" if _anim.has_animation("rest") and name.ends_with("_rest") else ("idle" if _anim.has_animation("idle") else "wait")
	if _clip != name:
		_clip = name
		_anim.play(name, BLEND.get(name, 0.14))
	_anim.speed_scale = speed


func _animate(dt: float, time_scale: float) -> void:
	_phase += dt * 6.0
	# Turning round: through facing the camera, not a flip.
	_face = move_toward(_face, float(dir), dt * 2.0 / TURN_TIME[kind])
	var side := 1.0 if _face >= 0.0 else -1.0
	var away := smoothstep(0.0, 1.0, 1.0 - absf(_face))
	var grow := 1.0 if _pop <= 0.0 else lerpf(1.0, 0.15, _pop / 0.25)
	node.basis = Basis(Vector3.UP, -side * away * _turn_angle) * Basis.from_scale(Vector3(side * grow, grow, grow))
	node.position = Vector3(pos.x, pos.y, 0.0)
	if _anim == null:
		node.visible = alive or dying < 0.3
		return
	var name := _clip_name()
	var speed := 1.0
	var key := kind + ":" + name
	if GAIT.has(key):
		# The feet keep pace with the ground; walking backwards plays it backwards.
		speed = clampf(absf(vel.x) / GAIT[key], 0.45, 1.7) * (1.0 if signf(vel.x) == dir or vel.x == 0.0 else -1.0)
	_play(name, speed * time_scale)
	if _crystal != null:
		var glow := 1.0 + 0.12 * sin(_phase)
		if state == "charge":
			var full := CHARGE3 if move == "triple" else (TRAP_WINDUP if move == "trap" else CHARGE)
			glow = 1.0 + (1.3 if move == "triple" else 0.8) * (1.0 - timer / full)
		_crystal.scale = Vector3.ONE * (glow if alive else maxf(0.0, 1.0 - dying * 6.0))
	if _mesh == null:
		return
	# A white flash when hit; a pulse before a blow (red if the shield will not stop it); the risen draug smoulders.
	var tint := Color(0, 0, 0, 0)
	if _flash > 0.0:
		tint = Color(1.0, 1.0, 1.0, minf(_flash / 0.1, 1.0) * 0.9)
	elif alive and (state == "windup" or state == "crouch" or state == "charge") and timer < 0.24:
		var red: bool = (MOVES.has(move) and MOVES[move].kind != "hit") or move == "trap"
		tint = TELL_RED if red else TELL
		tint.a = 0.15 + 0.4 * (0.5 + 0.5 * sin(timer * 50.0))
	elif alive and rage:
		tint = Color(1.0, 0.2, 0.1, 0.14 + 0.08 * sin(_phase))
	if tint != _tint:
		_tint = tint
		_mesh.set_instance_shader_parameter("flash_color", Vector3(tint.r, tint.g, tint.b))
		_mesh.set_instance_shader_parameter("flash", tint.a)
	if _dissolve > 0.0 or not alive:
		_mesh.set_instance_shader_parameter("dissolve", _dissolve)
