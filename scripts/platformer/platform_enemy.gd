class_name PlatformEnemy
extends RefCounted
## One enemy in a 2D section, and how it behaves:
##   wolf    patrols fast; sees you ahead, crouches a moment, then lunges
##   vette   small and quick, hops from spot to spot, towards you when close
##   viking  walks up to you behind his shield (an axe from the front is
##           blocked), raises his axe and swings; open while swinging and
##           just after; two hits
##   draug   shambles slowly; beaten, it falls to a heap of bones and gets
##           up again after a while; two hits
##   volve   the seeress keeps her distance: her staff glows, then she casts
##           a slow rune bolt at you (the axe can break it); come too close
##           and she blinks away; two hits

const KINDS := {"e": "wolf", "w": "wolf", "v": "vette", "V": "viking", "d": "draug", "m": "volve"}
const SIZES := {"wolf": Vector2(1.2, 0.8), "vette": Vector2(0.55, 0.95), "viking": Vector2(0.8, 1.7),
	"draug": Vector2(0.8, 1.6), "volve": Vector2(0.7, 1.6)}
const HEALTH := {"wolf": 1, "vette": 1, "viking": 2, "draug": 2, "volve": 2}
const WALK := {"wolf": 2.2, "vette": 2.6, "viking": 1.1, "draug": 0.7, "volve": 0.5}
const CHARGE := 0.7 ## s her staff glows before she casts: your warning
const BLINK := 4.0 ## m she blinks away when you come close
const LUNGE_SPEED := 7.5
const WINDUP := 0.55 ## s the viking holds his axe up before the swing: your warning
const BONES_TIME := 4.0

var kind := "wolf"
var pos := Vector2.ZERO ## feet
var vel := Vector2.ZERO
var dir := 1
var size := Vector2.ONE
var hp := 1
var alive := true
var state := "walk" ## walk, chase, crouch, lunge, rest, wait, hop, windup, swing, bones, rise
var timer := 0.0
var node: Node3D
var hit_swing := -1 ## the player's axe swing that last hit it (one hit per swing)
var squash := 0.0
var on_floor := false
var _phase := 0.0
var _flash := 0.0
var _knock := 0.0
var _legs: Array[Node3D] = []
var _arm: Node3D
var _crystal: Node3D
var _blink_wait := 0.0


func _init(enemy_kind: String, at: Vector2, facing: int, model: Node3D) -> void:
	kind = enemy_kind
	pos = at
	dir = facing
	size = SIZES[kind]
	hp = HEALTH[kind]
	node = model
	for n: String in ["LegA", "LegB"]:
		var leg := model.find_child(n, true, false)
		if leg != null:
			_legs.append(leg)
	_arm = model.find_child("Arm", true, false)
	_crystal = model.find_child("Crystal", true, false)
	_animate(0.0)


func rect() -> Rect2:
	return Rect2(pos.x - size.x * 0.5, pos.y, size.x, size.y)


## Touching it hurts (not while it is a heap of bones).
func harmful() -> bool:
	return alive and state != "bones" and state != "rise"


## The viking's swing reaches this far in front of him.
func attack_rect() -> Rect2:
	if kind == "viking" and state == "swing":
		return Rect2(pos.x + (0.1 if dir > 0 else -1.5), pos.y + 0.2, 1.4, 1.4)
	return Rect2()


## A hit from the axe (from_x: where the player stands) or a stomp. Returns
## false if the shield took it.
func take_hit(from_x: float, stomp: bool) -> bool:
	if not harmful():
		return false
	var side := 1 if from_x > pos.x else -1
	if kind == "viking" and not stomp and side == dir and (state == "walk" or state == "chase"):
		return false
	hp -= 1
	_flash = 0.35
	if hp > 0:
		vel = Vector2(-side * 4.0, 3.0)
		_knock = 0.25
		if kind == "viking":
			state = "rest"
			timer = 0.7
		return true
	if kind == "draug":
		state = "bones"
		timer = BONES_TIME
		vel = Vector2.ZERO
		return true
	alive = false
	squash = 0.0
	return true


## Bounced off the player's shield: knocked back, no damage. A viking's
## swing is spent.
func shove(from_x: float) -> void:
	var side := 1 if from_x > pos.x else -1
	vel = Vector2(-side * 4.0, 2.0)
	_knock = 0.25
	if (kind == "viking" and state == "swing") or (kind == "wolf" and state == "lunge"):
		state = "rest"
		timer = 0.7


func step(dt: float, s: PlatformSection) -> void:
	_flash = maxf(_flash - dt, 0.0)
	_knock = maxf(_knock - dt, 0.0)
	_blink_wait = maxf(_blink_wait - dt, 0.0)
	timer = maxf(timer - dt, 0.0)
	if not alive:
		squash += dt
		node.scale = Vector3(dir * (1.0 + squash * 3.0), maxf(0.05, 1.0 - squash * 6.0), 1.0)
		node.visible = squash < 0.4
		return
	var to_player := s.pos - pos
	var near := absf(to_player.y) < 1.2
	var want := 0.0
	match kind:
		"wolf":
			want = _wolf(to_player, near)
		"vette":
			want = _vette(s.level, to_player)
		"viking":
			want = _viking(to_player, near)
		"draug":
			want = _draug()
		"volve":
			want = _volve(s, to_player, near)
	if _knock <= 0.0:
		vel.x = want
	vel.y = maxf(vel.y - s.tuning.pf_gravity * dt, -s.tuning.pf_max_fall)
	# Walkers turn at edges; a viking after you stops at the edge instead.
	var ahead := Vector2i(floori(pos.x + dir * (size.x * 0.5 + 0.05)), floori(pos.y - 0.1))
	var floor_ahead := s.level.solid(ahead.x, ahead.y) or s.level.one_way(ahead.x, ahead.y)
	var walking := state == "walk" or state == "chase"
	if walking and on_floor and not floor_ahead and _knock <= 0.0:
		if state == "chase":
			vel.x = 0.0
		else:
			dir = -dir
			vel.x = -vel.x
	var moved := s.level.move(pos, size, vel, dt, s.crate_rects())
	pos = moved.pos
	vel = moved.vel
	on_floor = moved.floor
	if moved.wall != 0 and walking:
		dir = -moved.wall
	if pos.y < -4.0:
		alive = false
		squash = 1.0
	_animate(dt)


func _wolf(to_player: Vector2, near: bool) -> float:
	match state:
		"walk":
			if near and on_floor and signf(to_player.x) == dir and absf(to_player.x) < 5.0:
				state = "crouch"
				timer = 0.45
				return 0.0
			return dir * WALK.wolf
		"crouch":
			if timer <= 0.0:
				state = "lunge"
				timer = 0.9
				vel.y = 6.0
				Sound.play("troll", 1.8)
				return dir * LUNGE_SPEED
			return 0.0
		"lunge":
			if (on_floor and timer < 0.75) or timer <= 0.0:
				state = "rest"
				timer = 0.7
				return 0.0
			return dir * LUNGE_SPEED
	if timer <= 0.0:
		state = "walk"
	return 0.0


func _vette(level: PlatformLevel, to_player: Vector2) -> float:
	if not on_floor:
		return vel.x
	if state != "wait":
		state = "wait"
		timer = 0.45
	if timer > 0.0:
		return 0.0
	if absf(to_player.x) < 4.0 and absf(to_player.y) < 2.0 and absf(to_player.x) > 0.1:
		dir = 1 if to_player.x > 0.0 else -1
	if not _ground_at(level, pos.x + dir * 1.3, pos.y):
		dir = -dir
		if not _ground_at(level, pos.x + dir * 1.3, pos.y):
			timer = 0.45
			return 0.0
	state = "hop"
	vel.y = 7.5
	return dir * 2.6


func _ground_at(level: PlatformLevel, x: float, y: float) -> bool:
	var cx := floori(x)
	var cy := floori(y + 0.01)
	return not level.solid(cx, cy) and (level.solid(cx, cy - 1) or level.one_way(cx, cy - 1))


func _viking(to_player: Vector2, near: bool) -> float:
	match state:
		"walk", "chase":
			if near and absf(to_player.x) < 6.0:
				dir = 1 if to_player.x > 0.0 else -1
				state = "chase"
				if absf(to_player.x) < 1.4:
					state = "windup"
					timer = WINDUP
					return 0.0
				return dir * 1.6
			state = "walk"
			return dir * WALK.viking
		"windup":
			if timer <= 0.0:
				state = "swing"
				timer = 0.25
				Sound.play("slide", 0.7)
			return 0.0
		"swing":
			if timer <= 0.0:
				state = "rest"
				timer = 0.8
			return 0.0
	if timer <= 0.0:
		state = "walk"
	return 0.0


func _draug() -> float:
	match state:
		"bones":
			if timer <= 0.0:
				state = "rise"
				timer = 0.8
				Sound.play("troll", 0.6)
			return 0.0
		"rise":
			if timer <= 0.0:
				state = "walk"
				hp = HEALTH.draug
			return 0.0
	return dir * WALK.draug * (0.5 + 0.5 * absf(sin(_phase)))


func _volve(s: PlatformSection, to_player: Vector2, near: bool) -> float:
	var close := absf(to_player.y) < 3.0 and absf(to_player.x) < 9.0
	if close and absf(to_player.x) > 0.1:
		dir = 1 if to_player.x > 0.0 else -1
	# Too close: away in a flash, if there is ground to land on.
	if near and absf(to_player.x) < 2.0 and _blink_wait <= 0.0 and on_floor:
		for away: float in [-dir * BLINK, dir * BLINK]:
			var x := pos.x + away
			if _ground_at(s.level, x, pos.y) and not s.level.solid(floori(x), floori(pos.y + 1.0)):
				pos.x = x
				_blink_wait = 3.0
				state = "rest"
				timer = 0.8
				_flash = 0.3
				Sound.play("gate", 1.6)
				return 0.0
	match state:
		"charge":
			if timer <= 0.0:
				s.cast_bolt(pos + Vector2(dir * 0.6, 1.3), dir)
				state = "rest"
				timer = 1.6
			return 0.0
		"rest":
			if timer <= 0.0:
				state = "walk"
			return 0.0
	if close:
		state = "charge"
		timer = CHARGE
		return 0.0
	return dir * WALK.volve


func _animate(dt: float) -> void:
	var moving := absf(vel.x) > 0.1 and on_floor
	_phase += dt * (absf(vel.x) * 4.0 + 1.5)
	var swing := sin(_phase) * (0.6 if moving else 0.0)
	for i in _legs.size():
		_legs[i].rotation.z = swing if i == 0 else -swing
	var sy := 1.0
	var tilt := 0.0
	match state:
		"crouch":
			sy = 0.78
		"lunge":
			tilt = 0.25
		"bones":
			sy = 0.25
			tilt = -0.6
		"rise":
			sy = lerpf(1.0, 0.25, timer / 0.8)
			tilt = lerpf(0.0, -0.6, timer / 0.8)
	if kind == "draug" and harmful():
		tilt = 0.08 * sin(_phase * 0.5) # sways as it shambles
	node.scale = Vector3(dir, sy, 1.0)
	node.rotation.z = tilt * dir
	node.position = Vector3(pos.x, pos.y, 0.0)
	node.visible = _flash <= 0.0 or fmod(_flash, 0.1) > 0.05
	if _crystal != null:
		var glow := 1.0 + (0.6 * (1.0 - timer / CHARGE) if state == "charge" else 0.1 * sin(_phase * 2.0))
		_crystal.scale = Vector3.ONE * glow
	if _arm != null:
		var target := 0.4 + 0.15 * sin(_phase)
		if state == "windup":
			target = 3.5
		elif state == "swing":
			target = 1.3
		_arm.rotation.z = target if dt == 0.0 else lerpf(_arm.rotation.z, target, 1.0 - exp(-dt * (30.0 if state == "swing" else 10.0)))
