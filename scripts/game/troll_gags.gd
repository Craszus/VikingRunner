class_name TrollGags
extends Node3D
## A bit of fun in some of the chases: two or three small trolls come
## scurrying up from behind the big one, overtake you along the edges of
## the road, and come to grief: one runs backwards pulling faces and never
## sees the sign post, two knock their heads together, one trips over its own
## feet and goes head over heels with the next one flat on its face behind
## it. They are left lying as the run goes on, and are gone once they are
## out of sight behind the camera.
##
## Looks only. Nothing here touches the run: the small trolls are not
## obstacles and are never tested against the player, they read the track
## (where the road is, what stands on it) and change nothing in it but a
## crate or barrel's wobble, and they keep to the shoulders of the road,
## outside the three lanes, so they never stand in front of what the player
## has to see. A gag only starts on plain road with enough of it ahead; into
## a 2D section everything here is cleared at once. The random numbers are
## the gags' own (seeded with the run's), so the track's are left as they were.
##
## Also here, because it is the same kind of thing: the dust all the trolls
## kick up (TrollDust), and the wobble of whatever one of them ran into.

const SHOULDER := 3.05 ## m from the middle of the road: the outer edge of the side lane, by the rail
const SQUEEZE := 3.4 ## ... and right against the rail, while passing a player who runs in that lane
## m ahead of the player the gags play out: far enough up the road that the
## edge they run along is well inside the picture (in portrait, too).
const LEAD := 12.5
const BEHIND := -13.0 ## m ahead of the player (so: behind) where they come in and go out, out of the camera's sight
## The gags. "crate" is what the others turn into where crates or a cart stand
## in the way on both sides: then those are what the first one runs into.
const KINDS: Array[String] = ["sign", "bonk", "trip"]
const TINTS: Array[Color] = [Color(0.82, 1.08, 0.78), Color(1.14, 0.92, 0.82), Color(0.95, 1.0, 1.12)]
## Road with nothing in the way of a gag.
const PLAIN: Array[String] = ["straight", "left", "right", "ramp_up", "ramp_down"]

## One small troll. While it runs it is `rel` m ahead of the player (moving
## towards `lead` at `pace` m/s); once it has come to grief it is at `s`
## on the road and stays there.
class Minion:
	extends RefCounted
	var actor: TrollActor
	var role := ""
	var state := "run"
	var side := 1
	var x := 0.0
	var y := 0.0
	var vy := 0.0
	var s := 0.0
	var rel := 0.0
	var lead := 8.0
	var pace := 9.0
	var yaw := 0.0
	var yaw_to := 0.0
	var t := 0.0 ## s in this state
	var age := 0.0
	var slide := 0.0 ## m/s along the road after a fall
	var partner: Minion
	var passed: Array[int] = [] ## obstacles already dealt with (their nodes' ids)
	var squeaked := false
	var size := 0.54


var game: Node ## Main: the run, the track, the player, the camera
var chance := 0.4 ## of a gag in a chase (never two chases running)
var always := false ## tools and tests: every chase has one
var forced_kind := "" ## tools and tests: this one
var minions: Array[Minion] = []
var dust := TrollDust.new()
var played := 0 ## gags so far in this run
var kind := "" ## the gag now, "" for none
var _rng := RandomNumberGenerator.new()
var _since := 0 ## chases since the last gag (so never in the first chase, nor two running)
var _want := 0.0 ## s left to find room for the gag this chase asked for
var _cast: Array[Dictionary] = [] ## small trolls still to come in, one a tick
var _sign: Node3D
var _sign_s := 0.0
var _sign_x := 0.0
var _sign_age := 0.0
var _wobbles: Array[Dictionary] = []
var _finale := -1.0 ## s since the gag's crash; < 0 before it
var _plan := {} ## the gag found room for: its kind and side
var _crash_s := INF ## where the one running backwards will come to grief (the sign, a crate)
var _time := 0.0


func _init() -> void:
	add_child(dust)


func setup(main: Node, seed_value: int) -> void:
	game = main
	_rng.seed = hash([seed_value, "troll gags"])


## A chase has begun (the first stumble): now and then, the small ones come too.
func chase_started() -> void:
	_since += 1
	if kind != "" or _want > 0.0:
		return
	if always or (_since >= 2 and _rng.randf() < chance):
		_want = 2.5


func active() -> bool:
	return kind != "" or not minions.is_empty()


## One tick. `delta` 0: placed again only (the world was moved). `fleeing`:
## the run is over, and whoever is still on its feet makes off.
func step(delta: float, fleeing := false) -> void:
	if game == null:
		return
	if delta > 0.0:
		_time += delta
		if _want > 0.0 and kind == "":
			_want -= delta
			if not fleeing and _room_for_it():
				_want = 0.0
				_begin()
		if not _cast.is_empty():
			_enter(_cast.pop_front())
	var speed: float = game.run.speed()
	var here: float = game.run.distance
	var i := minions.size() - 1
	while i >= 0:
		var m := minions[i]
		if delta > 0.0:
			_move(m, delta, here, speed, fleeing)
		var ahead := m.s - here
		if ahead > 90.0 or (ahead < BEHIND - 1.0 and (m.state != "run" or m.role == "quit")):
			m.actor.queue_free()
			minions.remove_at(i)
			i -= 1
			continue
		# The road ahead is no place for them (a bridge, a fork, a gate): they give up.
		if m.state == "run" and m.role != "quit" and m.role != "flee" and m.rel > 0.0 and not _on_plain(m.s + 8.0):
			_quit(m)
		_place(m)
		i -= 1
	if delta > 0.0:
		_step_sign(delta, here)
		_step_wobbles(delta)
		if _finale >= 0.0:
			_finale += delta
		if kind != "" and minions.is_empty() and _cast.is_empty():
			kind = ""
			_finale = -1.0
		dust.tick(delta, game.camera)


## Everything gone at once: into a 2D section, where nothing of the road shows.
func clear() -> void:
	for m in minions:
		m.actor.queue_free()
	minions.clear()
	_cast.clear()
	if _sign != null:
		_sign.queue_free()
		_sign = null
	_end_wobbles()
	dust.clear()
	kind = ""
	_want = 0.0
	_finale = -1.0
	_crash_s = INF


## The world was moved by -offset (the floating origin).
func shifted(offset: Vector3) -> void:
	dust.shifted(offset)
	step(0.0)
	if _sign != null:
		_place_sign()


# --- the gags ---------------------------------------------------------------------------------

## Plain road from behind the camera to well ahead, no way into a 2D section
## on it, and an edge of the road for the gag: clear of crates and carts for
## the whole of it, or with some far enough off to be what they run into.
func _room_for_it() -> bool:
	if game.in_room() or game.run.over:
		return false
	var here: float = game.run.distance
	var pace: float = maxf(game.run.speed(), 8.0)
	var need: float = here + 40.0 + pace * 5.0
	var built := false
	for chunk: Chunk in game.track.chunks:
		if chunk.start_s + chunk.length < here + BEHIND or chunk.start_s > need:
			continue
		if not PLAIN.has(chunk.kind) or not chunk.gate.is_empty():
			return false
		if chunk.start_s + chunk.length >= need:
			built = true
	if not built:
		return false
	# On the other side of you from the big one, if that will do.
	var first := -1 if game._troll_side > 0.0 else 1
	var want := forced_kind if forced_kind != "" else KINDS[_rng.randi() % KINDS.size()]
	if want != "crate":
		for side: int in [first, -first]:
			if _first_tall(side, here) > pace * 4.4 + 14.0:
				_plan = {"kind": want, "side": side}
				return true
	for side: int in [first, -first]:
		var gap := _first_tall(side, here)
		if gap > pace * 2.6 and gap < need - here:
			_plan = {"kind": "crate", "side": side, "at": here + gap}
			return true
	return false


## How far ahead of `here` the first thing stands that a small troll on
## that edge of the road cannot hop over; INF for none on the road built so far.
func _first_tall(side: int, here: float) -> float:
	var nearest := INF
	for chunk: Chunk in game.track.chunks:
		for o: Dictionary in chunk.obstacles:
			if o.kind == "rope" or o.s < here - 3.0 or ObstacleTypes.DATA[o.kind].y_max < 1.0:
				continue
			if absf(o.x - side * SHOULDER) > 1.35 + o.get("half", 0.0) and o.enter == 0:
				continue
			nearest = minf(nearest, o.s - o.get("depth", ObstacleTypes.DATA[o.kind].depth) * 0.5 - here)
	return nearest


func _on_plain(s: float) -> bool:
	var chunk: Chunk = game.track.chunk_at(s)
	return PLAIN.has(chunk.kind) and chunk.gate.is_empty()


func _begin() -> void:
	kind = _plan.kind
	played += 1
	_since = 0
	_finale = -1.0
	_crash_s = _plan.get("at", INF)
	var side: int = _plan.side
	var three := _rng.randf() < 0.6
	var tints := TINTS.duplicate()
	for n in tints.size():
		var k := _rng.randi_range(n, tints.size() - 1)
		var held: Color = tints[n]
		tints[n] = tints[k]
		tints[k] = held
	match kind:
		"sign", "crate":
			# The one in front runs backwards pulling faces, straight into a sign
			# post; the one behind it runs into its back; the third trips laughing.
			_cast.append({"role": "taunter", "side": side, "rel": BEHIND, "lead": LEAD, "tint": tints[0]})
			_cast.append({"role": "follower", "side": side, "rel": BEHIND - 2.6, "lead": LEAD - 2.4, "tint": tints[1]})
			if three:
				_cast.append({"role": "laugher", "side": -side, "rel": BEHIND - 4.0, "lead": LEAD - 1.6, "tint": tints[2]})
			if kind == "sign":
				_put_sign(side)
		"bonk":
			# One running backwards, one catching up without looking: head to head.
			_cast.append({"role": "taunter", "side": side, "rel": BEHIND, "lead": LEAD, "tint": tints[0]})
			_cast.append({"role": "charger", "side": side, "rel": BEHIND - 16.0, "lead": LEAD, "tint": tints[1]})
			if three:
				_cast.append({"role": "laugher", "side": -side, "rel": BEHIND - 2.5, "lead": LEAD - 2.0, "tint": tints[2]})
		_:
			# Over its own feet and head over heels; the next one flat on its face.
			_cast.append({"role": "tripper", "side": side, "rel": BEHIND, "lead": LEAD - 0.5, "tint": tints[0]})
			_cast.append({"role": "follower", "side": side, "rel": BEHIND - 2.4, "lead": LEAD - 3.0, "tint": tints[1]})
			if three:
				_cast.append({"role": "laugher", "side": -side, "rel": BEHIND - 3.4, "lead": 7.6, "tint": tints[2]})


func _enter(part: Dictionary) -> void:
	var m := Minion.new()
	m.role = part.role
	m.side = part.side
	m.rel = part.rel
	m.lead = part.lead
	m.size = _rng.randf_range(0.58, 0.66)
	m.x = m.side * SHOULDER
	m.s = game.run.distance + m.rel
	m.actor = TrollActor.make(true, part.tint)
	if m.actor == null:
		# (No model: nothing to show, but the gag still runs its course.)
		m.actor = TrollActor.new()
	m.actor.scale = Vector3.ONE * m.size
	add_child(m.actor)
	m.actor.play("scurry", 0.0, _rng.randf_range(1.25, 1.45))
	m.actor.advance(_rng.randf() * 0.3)
	if not minions.is_empty() and minions[-1].side == m.side:
		m.partner = minions[-1]
		minions[-1].partner = m
	minions.append(m)
	_place(m)
	m.actor.reset_physics_interpolation()


func _move(m: Minion, delta: float, here: float, speed: float, fleeing: bool) -> void:
	m.t += delta
	m.age += delta
	m.yaw = lerp_angle(m.yaw, m.yaw_to, 1.0 - exp(-delta / 0.07))
	var steps := m.actor.advance(delta)
	match m.state:
		"run", "hop":
			if fleeing and m.role != "quit":
				# The big one has you: off they go, up the road.
				m.role = "flee"
				m.lead = 200.0
				m.pace = 7.0
				_face(m, false)
			m.rel = move_toward(m.rel, m.lead, m.pace * delta)
			m.s = here + m.rel
			# Out of the way of a player in that lane while they pass each other.
			# (Whenever the player runs in that lane: then the camera looks straight
			# down it, and against the rail they stand clear of all that is in it.)
			var edge := SQUEEZE if game.player.lateral * m.side > 1.2 else SHOULDER
			m.x = move_toward(m.x, m.side * edge, 2.5 * delta)
			if m.state == "hop":
				m.vy -= 22.0 * delta
				m.y = maxf(m.y + m.vy * delta, 0.0)
				if m.y <= 0.0 and m.vy < 0.0:
					m.state = "run"
					_puff(m, 0.5, false)
			else:
				_act(m, speed)
				if m.state == "run":
					_mind_the_road(m, speed)
			if steps > 0 and m.y <= 0.0 and m.state == "run":
				_puff(m, 0.0, true)
		"down":
			# Lying where it fell, or still sliding and rolling a little way.
			if m.slide > 0.0:
				m.s += m.slide * delta
				m.slide = maxf(m.slide - (9.0 + m.slide * 1.6) * delta, 0.0)
				if steps == 0 and m.slide > 1.0 and fmod(m.t, 0.16) < delta:
					_puff(m, 0.0, true)
		"stuck":
			# Flat against what it ran into; the dust comes when it lands on its back.
			if m.t >= 0.95 and m.t - delta < 0.95:
				_puff(m, 0.7, false)


## What each of them is up to while it runs.
func _act(m: Minion, speed: float) -> void:
	match m.role:
		"taunter":
			if m.yaw_to == 0.0 and m.rel > 1.5 and m.t > 0.4 and m.actor.playing == "scurry" and not m.squeaked:
				_face(m, true)
				m.pace = 3.5
				Sound.play("vette", 1.5)
			if _crash_s < INF:
				var gap := _crash_s - m.s
				if gap < maxf(speed, 6.0) * 0.3 and m.yaw_to != 0.0:
					# It looks round at last. Too late.
					_face(m, false)
					m.squeaked = true
				if gap <= 0.3 and kind == "sign" and _sign != null:
					m.s = _sign_s - 0.3
					m.x = _sign_x
					_splat(m)
					_hit_sign()
		"charger":
			m.pace = 9.0
			if m.partner != null and m.partner.state == "run":
				# The one in front drops back a little as it capers: they meet.
				if m.rel > 0.0:
					m.partner.lead = minf(m.partner.lead, LEAD - 2.0)
				if m.partner.s - m.s < 0.7 and m.rel > 3.0:
					_bonk(m)
					m.partner.yaw = PI
					m.partner.yaw_to = PI
					_bonk(m.partner)
					_finale = 0.0
					Sound.play("hit", 1.6)
					Sound.play("vette", 1.3)
		"follower":
			var first := m.partner
			if first != null and first.state != "run" and first.state != "hop":
				if first.state == "stuck":
					if first.s - m.s <= 0.5:
						m.s = first.s - 0.5
						m.x = first.x
						_splat(m)
						Sound.play("hit", 1.9)
				elif first.s - m.s <= 0.9:
					_fall(m, "faceplant", speed * 0.45)
					Sound.play("hurt", 1.7)
		"tripper":
			if m.rel >= m.lead - 0.2 and m.age > 4.0:
				_fall(m, "tumble", speed * 0.75)
				_finale = 0.0
				Sound.play("vette", 1.4)
		"laugher":
			# Points and capers at the others' mishap, and so misses its own feet.
			if _finale >= 0.0 and m.yaw_to == 0.0 and not m.squeaked:
				_face(m, true)
				m.squeaked = true
			if _finale > 0.9:
				_fall(m, "tumble", speed * 0.7)
				Sound.play("vette", 1.7)
	# Out of puff: whoever is still running when the fun is over drops back out of sight.
	if m.state == "run" and m.role != "quit" and m.role != "flee" and (_finale > 2.2 or m.age > 9.0):
		_quit(m)


func _quit(m: Minion) -> void:
	m.role = "quit"
	m.lead = BEHIND - 8.0
	m.pace = 7.5
	_face(m, false)
	m.actor.play("scurry", 0.2, 0.8)


## Runs backwards, looking at you (`on`), or the right way round again.
func _face(m: Minion, on: bool) -> void:
	m.yaw_to = PI if on else 0.0
	m.actor.play("taunt" if on else "scurry", 0.12, 1.35)


## What stands on the road where it runs: over the low things with a hop
## (or not quite), flat against the tall ones.
func _mind_the_road(m: Minion, speed: float) -> void:
	for chunk: Chunk in game.track.nearby_chunks(m.s + 2.0):
		for o: Dictionary in chunk.obstacles:
			if o.kind == "rope" or not is_instance_valid(o.node) or m.passed.has((o.node as Node).get_instance_id()):
				continue
			var half: float = 1.1 + o.get("half", 0.0)
			if absf(o.x - m.x) > half + 0.25:
				continue
			var depth: float = o.get("depth", ObstacleTypes.DATA[o.kind].depth) * 0.5
			var gap: float = o.s - depth - m.s
			if gap < -2.0 * depth - 0.4:
				continue
			var low: bool = ObstacleTypes.DATA[o.kind].y_max < 1.0
			if low and o.enter == 0 and gap < maxf(speed, 5.0) * 0.2 and gap > -0.2:
				m.passed.append((o.node as Node).get_instance_id())
				if _rng.randf() < 0.75:
					m.state = "hop"
					m.t = 0.0
					m.vy = 7.2
					m.y = 0.01
					m.actor.play("hop", 0.05, 1.1, "taunt" if m.yaw_to != 0.0 else "scurry")
					_puff(m, 0.4, false)
				else:
					m.s = o.s - depth - 0.35
					_bonk(m)
					wobble(o, 0.05)
					Sound.play("hit", 1.7)
				return
			if not low and gap <= 0.3:
				m.passed.append((o.node as Node).get_instance_id())
				m.s = o.s - depth - 0.3
				if o.kind == "cart" and o.enter == 0:
					# (The ramp end of a cart: nothing to be flat against.)
					_bonk(m)
				else:
					_splat(m)
					wobble(o, 0.035)
				Sound.play("hit", 1.5)
				Sound.play("crate_push", 1.3)
				if _finale < 0.0 and m.role != "quit":
					_finale = 0.0
				return


func _splat(m: Minion) -> void:
	m.state = "stuck"
	m.t = 0.0
	m.yaw = 0.0
	m.yaw_to = 0.0
	m.y = 0.0
	m.actor.play("splat", 0.0, 1.0)
	_puff(m, 1.0, false)


func _bonk(m: Minion) -> void:
	m.state = "down"
	m.t = 0.0
	m.slide = game.run.speed() * 0.5 if m.rel > 0.0 and m.state != "stuck" else 0.0
	m.y = 0.0
	m.actor.play("bonk", 0.04, 1.2)
	_puff(m, 0.8, false)


func _fall(m: Minion, how: String, slide: float) -> void:
	m.state = "down"
	m.t = 0.0
	m.slide = slide
	m.yaw = 0.0
	m.yaw_to = 0.0
	m.y = 0.0
	m.actor.play(how, 0.06, 1.1, "dizzy" if how == "tumble" else "")
	_puff(m, 0.8, false)


func _place(m: Minion) -> void:
	var track: Track = game.track
	var frame := track.frame_at(m.s)
	var floor_y := track.floor_at(m.s, int(signf(m.x)), false)
	m.actor.transform = frame * Transform3D(Basis(Vector3.UP, m.yaw).scaled(Vector3.ONE * m.size), Vector3(m.x, floor_y + m.y, 0.0))
	# Behind the camera nothing of it is in the picture.
	m.actor.visible = m.s - game.run.distance > BEHIND


## Dust at a small troll's feet: a footfall (`amount` 0), or a burst.
func _puff(m: Minion, amount: float, footfall: bool) -> void:
	if not m.actor.visible:
		return
	var frame: Transform3D = m.actor.global_transform
	var up := frame.basis.y.normalized()
	var vel: Vector3 = game.track.frame_at(m.s).basis * Vector3(0.0, 0.0, -(game.run.speed() if m.state != "down" and m.state != "stuck" else m.slide))
	_ground(m.s)
	if footfall:
		dust.step_dust(frame.origin, vel, up, 0.55)
	else:
		dust.burst(frame.origin, vel * 0.5, up, amount)


## The dust's colours are those of the ground at `s`.
func _ground(s: float) -> void:
	var chunk: Chunk = game.track.chunk_at(s)
	dust.set_ground(chunk.env, not chunk.ground)


## The big troll's dust (called by the game): a footfall, or a burst of `amount`.
func troll_dust(at: Vector3, vel: Vector3, up: Vector3, s: float, amount := 0.0) -> void:
	_ground(s)
	if amount <= 0.0:
		dust.step_dust(at, vel, up, 1.0)
	else:
		dust.burst(at, vel, up, amount)


## The viking's dust (called by the game): a footfall of `size` (the big
## troll is 1), or a burst of `amount`. The same puffs and grit, in the
## colours of the ground at `s`.
func runner_dust(at: Vector3, vel: Vector3, up: Vector3, s: float, size: float, amount := 0.0) -> void:
	_ground(s)
	if amount <= 0.0:
		dust.step_dust(at, vel, up, size)
	else:
		dust.burst(at, vel, up, amount)


# --- the sign post ------------------------------------------------------------------------------

## A warning sign at the edge of the road, far enough ahead to come out of
## the haze like everything else.
func _put_sign(side: int) -> void:
	if _sign != null:
		_sign.queue_free()
	_sign_s = game.run.distance + clampf(game.run.speed() * 4.4 + 14.0, 50.0, 90.0)
	# By the rail, its board hanging out over the water rather than over the
	# lane, so a player who runs in that lane is never under it.
	_sign_x = side * (SHOULDER + 0.25)
	_crash_s = _sign_s
	_sign_age = 0.0
	_sign = Node3D.new()
	var pivot := Node3D.new()
	pivot.name = "Pivot"
	_sign.add_child(pivot)
	var post := Shapes.sized_box(Vector3(0.15, 2.1, 0.15), Chunk.SIGN_POST, Transform3D(Basis(), Vector3(0.0, 1.05, 0.0)))
	pivot.add_child(post)
	var board_at := Transform3D(Basis(Vector3.BACK, -0.05 * side), Vector3(0.18 * side, 1.78, 0.09))
	pivot.add_child(Shapes.sized_box(Vector3(1.42, 0.68, 0.06), Chunk.SIGN_EDGE, board_at.translated_local(Vector3(0.0, 0.0, -0.02))))
	pivot.add_child(Shapes.sized_box(Vector3(1.32, 0.58, 0.08), Chunk.SIGN_BOARD, board_at))
	var label := Label3D.new()
	label.text = "SE OPP!"
	label.font_size = 64
	label.pixel_size = 0.0062
	label.outline_size = 14
	label.modulate = Chunk.SIGN_TEXT
	label.outline_modulate = Chunk.SIGN_EDGE
	label.double_sided = false
	label.transform = board_at.translated_local(Vector3(0.0, 0.0, 0.05))
	pivot.add_child(label)
	pivot.scale = Vector3.ONE * 0.01
	add_child(_sign)
	_place_sign()
	_sign.reset_physics_interpolation()


func _place_sign() -> void:
	_sign.transform = game.track.frame_at(_sign_s) * Transform3D(Basis(), Vector3(_sign_x, game.track.floor_at(_sign_s, int(signf(_sign_x)), false), 0.0))


func _step_sign(delta: float, here: float) -> void:
	if _sign == null:
		return
	_sign_age += delta
	var pivot: Node3D = _sign.get_node("Pivot")
	if _sign_age < 0.6:
		pivot.scale = Vector3.ONE * smoothstep(0.0, 0.5, _sign_age)
	_place_sign()
	if _sign_s - here < BEHIND - 2.0:
		_sign.queue_free()
		_sign = null


func _hit_sign() -> void:
	_finale = 0.0
	Sound.play("hit", 1.4)
	Sound.play("crate_push", 1.6)
	if _sign != null:
		_wobbles.append({"node": _sign.get_node("Pivot"), "t": 0.0, "amp": 0.3, "rest": Vector3.ZERO, "rate": 19.0})


# --- wobbles --------------------------------------------------------------------------------------

## The thing a troll ran into rocks on its base and settles (the model under
## the obstacle's node: where the obstacle is, is not touched).
func wobble(o: Dictionary, amp: float) -> void:
	var node: Node3D = o.node
	if not is_instance_valid(node) or node.get_child_count() == 0 or o.enter != 0 or o.kind == "rolling":
		return
	var model := node.get_child(0) as Node3D
	if model == null:
		return
	for w in _wobbles:
		if w.node == model:
			return
	_wobbles.append({"node": model, "t": 0.0, "amp": amp, "rest": model.rotation, "rate": 24.0})


func _step_wobbles(delta: float) -> void:
	var i := _wobbles.size() - 1
	while i >= 0:
		var w := _wobbles[i]
		var node: Node3D = w.node if is_instance_valid(w.node) else null
		w.t += delta
		if node == null or w.t > 1.3:
			if node != null:
				node.rotation = w.rest
			_wobbles.remove_at(i)
		else:
			var swing: float = w.amp * exp(-3.2 * w.t)
			node.rotation = (w.rest as Vector3) + Vector3(-swing * cos(w.rate * w.t), 0.0, swing * 0.4 * sin(w.rate * 0.8 * w.t))
		i -= 1


func _end_wobbles() -> void:
	for w in _wobbles:
		if is_instance_valid(w.node):
			(w.node as Node3D).rotation = w.rest
	_wobbles.clear()
