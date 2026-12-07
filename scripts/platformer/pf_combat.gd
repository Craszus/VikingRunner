class_name PfCombat
extends RefCounted
## The fighting in a 2D section (PlatformSection owns the player's movement
## and the level; this owns what happens when things hit each other):
##
##   the axe     a combo of three swings chained on timing: a chop, a rising
##               slash, and a leaping overhead smash that hits harder, reaches
##               further and breaks a viking's guard. Each hits once, on its
##               active frames, and leaves a sweep in the air.
##   the shield  stops blows from the front (sparks, a push back). Raised
##               just as the blow lands it is a parry: no push back, the
##               attacker reels wide open, and a rune bolt is sent back.
##               A shield bash breaks the guard; a grab ignores it.
##   feel        a few frames of hit-stop on every landed hit, a short
##               slow-motion on a killing blow, camera shake on the heavy
##               ones, and particles for what was hit (CombatFx).
##   the enemies take turns (may_attack), are kept from standing in each
##               other, and their bolts and rune traps live here.

const WOOD := Color(0.52, 0.35, 0.2)
const STEEL := Color(1.0, 0.86, 0.45)
const FLESH := {"wolf": Color(0.5, 0.5, 0.52), "vette": Color(0.66, 0.52, 0.34), "viking": Color(0.5, 0.34, 0.2),
	"draug": Color(0.84, 0.82, 0.7), "volve": Color(0.4, 1.0, 0.9)}
const TRAP := Vector2(1.1, 1.8) ## what a rune trap's blast covers

var s: PlatformSection
var fx: CombatFx
var freeze := 0.0 ## s of hit-stop left: nothing moves
var slow := 0.0 ## s of slow motion left (after a killing blow)
var index := 0 ## the swing of the combo that is (or was last) in the air: 0, 1, 2
var active := false ## a swing is in the air
var queued := false ## the next swing has been asked for
var chain := 0.0 ## s left in which a press still continues the combo
var length := 0.3 ## s the swing in the air lasts
var from := 0.08 ## ... its active frames start
var to := 0.2 ## ... and end
var reach := 1.1
var power := 1
var block_gap := 1.0 ## s the shield has been down
var parry_armed := false ## it came up from rest: its first moments parry
var guard_break := 0.0 ## s the shield cannot be raised (bashed aside, or grabbed)
var attack_gap := 0.0 ## s until the next enemy may attack
var stolen := 0 ## coins the vetter have run off with (net)
var parries := 0
var traps: Array[Dictionary] = [] ## {at, fuse, blast}: fuse > 0 armed, blast > 0 going off
var _press := false ## the action button was pressed during a freeze
var _spare: Array[Node3D] = [] ## bolt nodes waiting to be used again
var _tick := 0
var _smashed := false


func _init(section: PlatformSection) -> void:
	s = section
	fx = CombatFx.new()
	for i in 3:
		traps.append({"at": Vector2.ZERO, "fuse": 0.0, "blast": 0.0, "hit": false})


## The start of a tick. Returns the time that passes in the fight this tick:
## less in slow motion, and -1 during hit-stop (nothing happens, but presses
## are remembered).
func begin_tick(dt: float, input: Dictionary) -> float:
	fx.step(dt)
	if freeze > 0.0:
		freeze -= dt
		if input.get("action_pressed", false):
			_press = true
		if input.get("jump_pressed", false):
			s._buffer = s.tuning.pf_jump_buffer + freeze
		if freeze <= 0.0:
			s.player.anim_rate = 1.0
		return -1.0
	if slow > 0.0:
		slow -= dt
		s.time_scale = s.tuning.pf_kill_slow_scale
	else:
		s.time_scale = 1.0
	return dt * s.time_scale


## True once if the action button was pressed while the game stood still.
func take_press() -> bool:
	var was := _press
	_press = false
	return was


## The shield and the swing, after the section has read the input.
func step_player(dt: float) -> void:
	guard_break = maxf(guard_break - dt, 0.0)
	attack_gap = maxf(attack_gap - dt, 0.0)
	chain = maxf(chain - dt, 0.0)
	if s.blocking:
		if s.block_time == 0.0:
			parry_armed = block_gap >= s.tuning.pf_parry_rest
		s.block_time += dt
		block_gap = 0.0
	else:
		s.block_time = 0.0
		block_gap += dt
	if active and s._attack <= 0.0:
		active = false
		if queued and index < 2 and not s.blocking and s._stun <= 0.0:
			_start(index + 1)
		else:
			chain = s.tuning.pf_combo_window if index < 2 else 0.0
		queued = false
	if active:
		var t := length - s._attack
		fx.sweep_at(s.pos + Vector2(s.facing * 0.15, 1.05), clampf((t - from * 0.4) / (from * 0.6 + 0.04), 0.0, 1.3))
		if index == 2 and not _smashed and t >= to - 0.04:
			# The smash comes down on the ground.
			_smashed = true
			var at := s.pos + Vector2(s.facing * 1.1, 0.05)
			if s.on_floor:
				fx.dust(at, 6)
				fx.chips(at, Vector2(0.0, 1.0), 4, Color(0.55, 0.5, 0.42), 4.0)
				fx.shake(0.22)
				Sound.play("hit", 0.6)


## The action button: starts a swing, or asks for the next one of the combo.
func swing() -> void:
	if s.blocking:
		return
	if not active and (s._cool <= 0.0 or chain > 0.0) and s._attack <= 0.0:
		_start(index + 1 if chain > 0.0 and index < 2 else 0)
	elif active and index < 2 and length - s._attack >= from * 0.5:
		queued = true


func _start(i: int) -> void:
	var tu := s.tuning
	index = i
	active = true
	queued = false
	chain = 0.0
	_smashed = false
	length = tu.pf_attack_time if i < 2 else tu.pf_finisher_time
	from = tu.pf_axe_windup if i < 2 else tu.pf_finisher_windup
	to = from + 0.12 if i < 2 else from + 0.14
	reach = tu.pf_axe_reach + (0.05 if i == 1 else (tu.pf_finisher_reach if i == 2 else 0.0))
	power = 2 if i == 2 else 1
	s._attack = length
	s._cool = length + (0.15 if i < 2 else 0.3)
	s._swing += 1
	Sound.play("axe_swing", [0.95, 1.08, 0.78][i])
	var centre := s.pos + Vector2(s.facing * 0.15, 1.05)
	match i:
		0:
			fx.sweep(centre, s.facing, 118.0, true, 1.1, Color(1.0, 0.97, 0.85))
		1:
			fx.sweep(centre, s.facing, -62.0, false, 1.15, Color(1.0, 0.97, 0.85))
		_:
			fx.sweep(centre, s.facing, 128.0, true, 1.4, Color(1.0, 0.85, 0.5))
			if s.on_floor:
				s.vel.x = s.facing * 3.0 # a short leap into it


## The animation of the swing in the air.
func swing_anim() -> String:
	var name: String = ["attack", "attack2", "attack3"][index]
	return name if s.player.has_anim(name) else "attack"


## The blade is where it cuts.
func striking() -> bool:
	if not active:
		return false
	var t := length - s._attack
	return t >= from and t <= to


## The player has just begun a swing (the enemies read it).
func swing_started() -> bool:
	return active and length - s._attack < from + 0.02


## Whether this enemy may begin an attack: one at a time near the player,
## with a breath between.
func may_attack(e: PlatformEnemy) -> bool:
	if attack_gap > 0.0:
		return false
	for o in s.enemies:
		if o != e and o.attacking() and absf(o.pos.x - s.pos.x) < 7.0:
			return false
	return true


func attack_done() -> void:
	attack_gap = s.tuning.pf_attack_gap


func hit_stop(time: float) -> void:
	if time <= 0.0:
		return
	freeze = maxf(freeze, minf(time, 0.15))
	s.player.anim_rate = 0.0
	s.player.anim_state = s.player.anim_state
	for e in s.enemies:
		if e._anim != null:
			e._anim.speed_scale = 0.0


## Everything about the enemies in one tick: they act, the axe finds them,
## they find the player.
func step_enemies(dt: float, me: Rect2) -> void:
	var enemies := s.enemies
	var count := enemies.size()
	# Kept from standing in each other: neighbours on the same floor ease apart.
	for e in enemies:
		e.crowd = 0.0
	for i in count:
		var a := enemies[i]
		if not a.alive or not a.on_floor:
			continue
		for j in range(i + 1, count):
			var b := enemies[j]
			if not b.alive or not b.on_floor or absf(a.pos.y - b.pos.y) > 1.0:
				continue
			var gap := b.pos.x - a.pos.x
			var room := (a.size.x + b.size.x) * 0.5 + 0.25
			if absf(gap) < room:
				var push := (1.0 - absf(gap) / room) * 2.5 * (1.0 if gap >= 0.0 else -1.0)
				a.crowd -= push
				b.crowd += push
	var hits := striking()
	var blade := Rect2(s.pos.x + (0.0 if s.facing > 0 else -reach), s.pos.y + 0.3, reach, 1.3 if index < 2 else 1.6)
	var shove := Rect2(s.pos.x + (-0.1 if s.facing > 0 else -1.35), s.pos.y + 0.1, 1.45, 1.6)
	for e in enemies:
		if e.gone:
			continue
		e.step(dt, s)
		if not e.alive:
			continue
		var r := e.rect()
		if hits and e.hit_swing != s._swing and e.hittable() and blade.intersects(r):
			e.hit_swing = s._swing
			_axe_hits(e)
			continue
		# A shield shove throws back whatever is in front (once per shove).
		if s.shove_time > 0.0 and e.shoved_by != s.shoves and e.hittable() and shove.intersects(r):
			e.shoved_by = s.shoves
			_shoved(e)
			continue
		# Landing on it from above: a stomp, also while it reels.
		if me.intersects(r) and s.vel.y < 0.0 and s.pos.y > e.pos.y + e.size.y * 0.5 and e.hittable():
			_stomp(e)
			continue
		if not e.harmful():
			continue
		if me.intersects(r):
			if s._shielded(e.pos.x):
				if e.attacking() and _parry_now():
					_parry(e)
				else:
					e.shove(s.pos.x)
					_ring_shield(e.pos)
			else:
				_touched(e)
		else:
			var ar := e.attack_rect()
			if ar.size.x > 0.0 and me.intersects(ar):
				_struck(e)


## Where a blow from the player lands on an enemy.
func _hit_point(e: PlatformEnemy) -> Vector2:
	return Vector2(e.pos.x + clampf(s.pos.x - e.pos.x, -e.size.x * 0.4, e.size.x * 0.4), e.pos.y + minf(e.size.y * 0.65, 1.15))


func _axe_hits(e: PlatformEnemy) -> void:
	var at := _hit_point(e)
	var away := Vector2(s.facing, 0.4)
	var tu := s.tuning
	var result := e.take_hit(s.pos.x, false, power)
	match result:
		0:
			# Off his shield: sparks and splinters; you are pushed back a little.
			Sound.play("shield_block", 1.1)
			fx.sparks(at, -away, 7)
			fx.chips(at, -away, 3, WOOD)
			fx.star(at, Color(1.0, 0.95, 0.8), 0.35)
			s.vel.x = -s.facing * 2.5
			hit_stop(tu.pf_hit_stop * 0.6)
			Settings.buzz(20)
		3:
			# The smash knocks his shield aside: he reels, open.
			Sound.play("shield_block", 0.7)
			Sound.play("axe_hit", 0.8)
			fx.sparks(at, away, 12)
			fx.chips(at, away, 9, WOOD, 7.0)
			fx.ring(at, STEEL, 0.3, 4.5, 0.22)
			fx.shake(0.5)
			hit_stop(tu.pf_hit_stop_heavy)
			Settings.buzz(50)
		_:
			var heavy := power >= 2 or result == 2
			Sound.play("axe_hit", 0.85 if heavy else 1.0)
			fx.star(at, Color(1.0, 0.98, 0.9), 0.6 if heavy else 0.45)
			if e.kind == "volve":
				fx.runes(at, 5, FLESH.volve, 0.2, 2.5)
			elif e.kind == "viking":
				fx.sparks(at, away, 5)
				fx.chips(at, away, 4, FLESH.viking)
			else:
				fx.chips(at, away, 7 if heavy else 5, FLESH[e.kind], 6.0 if heavy else 4.5, e.pos.y + 0.03)
			fx.shake(0.45 if heavy else 0.2)
			hit_stop(tu.pf_hit_stop_heavy if heavy else tu.pf_hit_stop)
			Settings.buzz(45 if heavy else 25)
			if result == 2 and not e.alive:
				_killed(e, at)


## A killing blow: a ring, a beat of slow motion, and a vette drops what it stole.
func _killed(e: PlatformEnemy, at: Vector2) -> void:
	fx.ring(at, Color(1.0, 0.95, 0.8), 0.3, 5.0, 0.22)
	slow = s.tuning.pf_kill_slow
	if e.loot > 0:
		s.coins += e.loot
		stolen -= e.loot
		for n in e.loot:
			fx.chunk(at, Vector2((n - 1) * 2.0 + s.facing, 6.0 + n), Color(1.0, 0.82, 0.25), 0.13, e.pos.y + 0.1, CombatFx.DISC, 0.9)
		e.loot = 0
		Sound.play("coin", 1.2)


## Landed on an enemy: it is hurt and reels (stunned), and you bounce off.
func _stomp(e: PlatformEnemy) -> void:
	var at := Vector2(s.pos.x, e.pos.y + e.size.y)
	var result := e.take_hit(s.pos.x, true)
	s.stomp_bounce()
	s.pos.y = maxf(s.pos.y, e.pos.y + e.size.y * 0.6)
	if result == 0:
		# Onto his raised shield.
		Sound.play("shield_block", 0.95)
		fx.sparks(at, Vector2.UP, 6)
		return
	Sound.play("hit", 1.3)
	fx.star(at, Color(1.0, 0.98, 0.9), 0.5)
	fx.ring(at, Color(1.0, 0.95, 0.8, 0.8), 0.2, 4.0, 0.2, true)
	fx.dust(at, 3)
	fx.shake(0.25)
	hit_stop(s.tuning.pf_hit_stop)
	Settings.buzz(30)
	if result == 2 and not e.alive:
		_killed(e, at)
	elif e.alive and e.state != "bones":
		e.stagger(s.tuning.pf_stomp_stun)
		e.vel = Vector2(0.0, 0.0)


## Thrown back by a shield shove: light ones fly, a draug barely gives way;
## over an edge they fall. Their attack is spent and they reel a moment.
func _shoved(e: PlatformEnemy) -> void:
	var at := s.pos + Vector2(s.facing * 0.6, 1.0)
	e.push_off(s.facing, s.tuning.pf_shove_speed)
	Sound.play("shield_block", 0.65)
	Sound.play("hit", 0.9)
	fx.sparks(at, Vector2(s.facing, 0.4), 6)
	fx.star(at, Color(1.0, 0.95, 0.8), 0.5)
	fx.shake(0.3)
	hit_stop(s.tuning.pf_hit_stop)
	Settings.buzz(35)


## The shield is up and came up only just now.
func _parry_now() -> bool:
	return s.blocking and parry_armed and s.block_time <= s.tuning.pf_parry_window


## A blow turned at the last moment: the attacker reels, wide open.
func _parry(e: PlatformEnemy) -> void:
	parries += 1
	var at := s.pos + Vector2(s.facing * 0.55, 1.1)
	e.stagger(s.tuning.pf_parry_stagger)
	e.vel = Vector2(s.facing * 3.0, 2.0)
	e._knock = 0.25
	s._clang = 0.3
	Sound.play("shield_block", 1.4)
	Sound.play("axe_hit", 1.5)
	fx.sparks(at, Vector2(s.facing, 0.5), 14, Color(1.0, 0.95, 0.7), 10.0)
	fx.ring(at, Color(1.0, 0.9, 0.5), 0.3, 5.5, 0.25)
	fx.star(at, Color(1.0, 1.0, 0.9), 0.8, 0.2)
	fx.shake(0.35)
	hit_stop(s.tuning.pf_hit_stop_heavy)
	Settings.buzz(45)


## Something rang off the shield: sparks, a clang and a slide back.
func _ring_shield(from: Vector2) -> void:
	if s._clang <= 0.0:
		var at := s.pos + Vector2(s.facing * 0.55, 1.1)
		fx.sparks(at, Vector2(s.facing, 0.6), 8)
		fx.chips(at, Vector2(s.facing, 0.8), 2, WOOD)
		fx.star(at, Color(1.0, 0.95, 0.8), 0.4)
		fx.shake(0.15)
		hit_stop(s.tuning.pf_hit_stop * 0.6)
	s._bounce()


## An enemy's body touched the player (no shield in the way).
func _touched(e: PlatformEnemy) -> void:
	if s._hurt > 0.0:
		return
	if e.kind == "vette" and e.loot == 0:
		var purse := -stolen
		for item in s.items:
			if item.taken and item.kind == "coin":
				purse += 1
		if purse > 0:
			# It grabs a few of your coins instead of a heart, and runs.
			var take := mini(PlatformEnemy.STEAL, purse)
			stolen += take
			s.coins -= take
			e.steal(take, s.pos.x)
			s._hurt = 0.6
			s._stun = 0.2
			s.vel = Vector2(signf(s.pos.x - e.pos.x) * 4.0, 4.0)
			for n in take:
				fx.chunk(s.pos + Vector2(0.0, 1.0), Vector2(-signf(s.pos.x - e.pos.x) * (2.0 + n), 5.0 + n), Color(1.0, 0.82, 0.25), 0.12,
					s.pos.y + 0.1, CombatFx.DISC, 0.7)
			Sound.play("coin", 0.6)
			Settings.buzz(40)
			return
	s._hurt_by(signf(s.pos.x - e.pos.x))


## An enemy's blow reached the player.
func _struck(e: PlatformEnemy) -> void:
	var kind := e.attack_kind()
	var shielded := s._shielded(e.pos.x)
	if kind == "grab":
		if s._hurt > 0.0:
			return
		# Through the shield: pulled in and held a moment; the heavy swing follows.
		e.grabbed()
		var target := e.pos.x + e.dir * 0.95
		s.vel = Vector2((target - s.pos.x) / 0.15, 0.0)
		s._stun = 0.3
		guard_break = 0.3
		s.blocking = false
		Sound.play("draug", 1.25)
		fx.shake(0.3)
		fx.ring(s.pos + Vector2(0.0, 1.0), PlatformEnemy.TELL_RED, 0.8, -3.0, 0.2)
		Settings.buzz(50)
		return
	if shielded and _parry_now():
		_parry(e)
		return
	if kind == "bash":
		e.hit_done = true
		var at := s.pos + Vector2(s.facing * 0.5, 1.1)
		if shielded:
			# The guard is broken: the shield is knocked aside for a moment. No heart lost.
			guard_break = s.tuning.pf_guard_break
			s.blocking = false
			s.vel = Vector2(e.dir * 7.0, 3.0)
			s._stun = 0.35
			Sound.play("shield_block", 0.6)
			fx.sparks(at, Vector2(e.dir, 0.5), 10)
			fx.chips(at, Vector2(e.dir, 0.8), 6, WOOD, 6.0)
			fx.shake(0.5)
			hit_stop(s.tuning.pf_hit_stop_heavy)
			Settings.buzz(60)
		else:
			s.vel = Vector2(e.dir * 6.5, 3.5)
			s._stun = 0.3
			Sound.play("hit", 0.8)
			fx.star(at, Color(1.0, 0.95, 0.8), 0.5)
			fx.shake(0.3)
			hit_stop(s.tuning.pf_hit_stop)
			Settings.buzz(40)
		return
	if shielded:
		e.shove(s.pos.x)
		_ring_shield(e.pos)
	elif s._hurt <= 0.0:
		e.hit_done = true
		s._hurt_by(e.dir)


## The player lost a heart: the world stops a moment and shakes.
func on_hurt() -> void:
	fx.star(s.pos + Vector2(0.0, 1.1), Color(1.0, 0.35, 0.25), 0.7, 0.2)
	fx.shake(0.5)
	hit_stop(s.tuning.pf_hit_stop)
	queued = false
	chain = 0.0


# --- Rune bolts and traps ------------------------------------------------------------------

## A rune bolt, flying straight and slow.
func cast_bolt(at: Vector2, velocity: Vector2) -> void:
	var node: Node3D = _spare.pop_back() if not _spare.is_empty() else EnemyArt.bolt()
	if node.get_parent() == null:
		s._things.add_child(node)
	node.visible = true
	node.position = Vector3(at.x, at.y, 0.0)
	s.bolts.append({"pos": at, "vel": velocity, "node": node, "life": 4.0, "mine": false})
	Sound.play("spell_bolt")


## Bolts hurt, break on walls and on the axe, are caught on the shield, and
## fly back at their caster from a parry.
func step_bolts(dt: float, me: Rect2) -> void:
	_tick += 1
	var hits := striking()
	var blade := Rect2(s.pos.x + (0.0 if s.facing > 0 else -reach), s.pos.y + 0.3, reach, 1.3)
	for i in range(s.bolts.size() - 1, -1, -1):
		var b: Dictionary = s.bolts[i]
		var at: Vector2 = b.pos + b.vel * dt
		b.pos = at
		b.life -= dt
		b.node.position = Vector3(at.x, at.y, 0.0)
		b.node.rotation.z += dt * 6.0
		if _tick % 3 == 0:
			fx.emit(CombatFx.DISC, at, b.vel * -0.1, Color(0.4, 1.0, 0.9, 0.5), 0.12, 0.3, 0.0, 0.0, 0.0, -0.3)
		var gone: bool = b.life <= 0.0 or s.level.solid(floori(at.x), floori(at.y))
		if gone:
			pass
		elif b.mine:
			for e in s.enemies:
				if e.hittable() and e.rect().grow(0.15).has_point(at):
					gone = true
					var result := e.take_hit(at.x - signf(b.vel.x), false, 1)
					Sound.play("axe_hit", 1.3)
					fx.shake(0.25)
					hit_stop(s.tuning.pf_hit_stop)
					if result == 2 and not e.alive:
						_killed(e, at)
					break
		elif hits and blade.grow(0.2).has_point(at):
			gone = true
			Sound.play("axe_hit", 1.4)
			hit_stop(s.tuning.pf_hit_stop * 0.6)
		elif s.blocking and signf(b.vel.x) == -s.facing and me.grow(0.35).has_point(at):
			if _parry_now():
				# Sent back the way it came, faster.
				parries += 1
				b.vel = -b.vel * 1.7
				b.mine = true
				b.life = 3.0
				s._clang = 0.3
				Sound.play("shield_block", 1.4)
				fx.ring(at, Color(1.0, 0.9, 0.5), 0.3, 8.0, 0.25)
				fx.star(at, Color(1.0, 1.0, 0.9), 0.7, 0.2)
				hit_stop(s.tuning.pf_hit_stop)
			else:
				gone = true # caught on the shield
				_ring_shield(at)
		elif me.grow(0.1).has_point(at):
			gone = true
			s._hurt_by(signf(b.vel.x))
		if gone:
			fx.sparks(at, -b.vel, 6, Color(0.4, 1.0, 0.9), 5.0)
			fx.ring(at, Color(0.4, 1.0, 0.9), 0.15, 4.0, 0.2)
			b.node.visible = false
			_spare.append(b.node)
			s.bolts.remove_at(i)


## A rune trap on the ground under `where`: it glows for pf_trap_fuse, then
## goes off. Not stopped by the shield: step out of it.
func lay_trap(where: Vector2) -> void:
	var cx := floori(where.x)
	var ground := -99.0
	for cy in range(floori(where.y + 0.05) - 1, -1, -1):
		if s.level.solid(cx, cy) or s.level.one_way(cx, cy):
			ground = cy + 1.0
			break
	if ground < -50.0:
		return
	for t in traps:
		if t.fuse <= 0.0 and t.blast <= 0.0:
			t.at = Vector2(where.x, ground)
			t.fuse = s.tuning.pf_trap_fuse
			t.hit = false
			fx.ring(t.at + Vector2(0.0, 0.08), PlatformEnemy.TELL_RED, 1.4, -4.0, 0.25, true)
			return


func step_traps(dt: float, me: Rect2) -> void:
	for t in traps:
		var at: Vector2 = t.at
		if t.fuse > 0.0:
			var before: float = t.fuse
			t.fuse -= dt
			# The rune on the ground: a ring that tightens and beats faster as it comes.
			var beat := 0.16 if t.fuse > 0.4 else 0.08
			if fmod(before, beat) < fmod(t.fuse, beat) or before == s.tuning.pf_trap_fuse:
				fx.ring(at + Vector2(0.0, 0.08), PlatformEnemy.TELL_RED, 0.62, 0.3, 0.2, true)
				fx.emit(CombatFx.RUNE, at + Vector2(0.0, 0.2), Vector2(0.0, 0.6), Color(1.0, 0.5, 0.3), 0.16, 0.25)
			if t.fuse <= 0.0:
				t.blast = s.tuning.pf_trap_time
				fx.pillar(at, Color(1.0, 0.45, 0.25), TRAP.y)
				fx.shake(0.25)
				Sound.play("spell_bolt", 0.7)
		elif t.blast > 0.0:
			t.blast -= dt
			if _tick % 4 == 0:
				fx.pillar(at, Color(1.0, 0.5, 0.3), TRAP.y)
			if not t.hit and me.intersects(Rect2(at.x - TRAP.x * 0.5, at.y, TRAP.x, TRAP.y)):
				t.hit = true
				if s._hurt <= 0.0:
					s._hurt_by(0.0)
