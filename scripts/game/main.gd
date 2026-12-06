extends Node3D

const TUNING_PATH := "res://config/game_tuning.tres"
const PLAYER_HALF_DEPTH := 0.35
const STEP_UP := 1.0 ## highest edge you can step onto sideways

var tuning: GameTuning
var run: RunState
var track := Track.new()
var player := Player.new()
var input := InputLayer.new()
var hud := Hud.new()
var menus := Menus.new()
## "menu" (start screen, world waits), "running", "paused" or "over".
## Tests and headless runs start straight in "running".
var state := "running"
var _hit_before := false ## for the buzz when a hit lands
var _countdown_left := 0.0 ## "countdown" state: 3-2-1 after continuing
var debug_panel := DebugPanel.new()
var camera := Camera3D.new()
var troll: MeshInstance3D
var warning_sound := AudioStreamPlayer.new()
var warnings := 0
var seed_value := 0
var gate_times: Array[float] = [] ## run time at every gate reached, taken or not
var next_gate_in := INF ## seconds, for the debug panel
var _room_time := -1.0 ## >= 0 while in the placeholder 2D room
var _camera_frame := Transform3D.IDENTITY
var _troll_distance := 12.0
var _troll_lateral := 0.0
var _camera_side := 0.0 ## sideways camera offset, eased
var _upright := -1.0 ## 0 landscape camera, 1 upright camera, between while turning
var camera_preview := false ## set by the debug panel: the run waits while the camera is tuned
var _troll_swing := 0.0 ## sideways speed of the troll, m/s
const LANDSCAPE_FOV := 65.0 ## degrees across the short side (the height)
const TURN_TIME := 0.8 ## s for the camera to move over when the screen is turned
const TROLL_STIFFNESS := 40.0 ## about 1 Hz, so it lags a lane change by ~0.3 s
const TROLL_DAMPING := 8.0 ## a little under critical: one small overshoot
var _camera_lift := 0.0 ## smoothed height of the surface under the player


func _exit_tree() -> void:
	Shapes.free_coin_pool()


func _ready() -> void:
	tuning = load(TUNING_PATH)
	Settings.load_all()
	DebugPanel.load_camera(tuning)
	run = RunState.new(tuning)
	_build_environment()
	add_child(track)
	seed_value = DebugPanel.saved.get("seed", randi() % 1000000)
	DebugPanel.apply_saved(run, track)
	track.setup(tuning, seed_value)
	add_child(player)
	player.setup(tuning)
	troll = Shapes.box(Vector3(1.4, 2.4, 1.0), Shapes.TROLL)
	troll.visible = false
	add_child(troll)
	add_child(camera)
	warning_sound.stream = Sfx.warning()
	add_child(warning_sound)
	camera.fov = 65.0
	camera.far = 300.0
	input.buffer_time = tuning.input_buffer
	player.cross = _cross_fork
	if DisplayServer.get_name() != "headless":
		var updater := Updater.new()
		updater.game = self
		add_child(updater)
		menus.update_button = updater.offer_button()
	add_child(input)
	input.restart_requested.connect(restart)
	input.debug_requested.connect(func() -> void: debug_panel.visible = not debug_panel.visible)
	add_child(hud)
	hud.pause_pressed.connect(pause)
	menus.tuning = tuning
	add_child(menus)
	menus.play_pressed.connect(_start_run)
	menus.resume_pressed.connect(resume)
	menus.continue_pressed.connect(_continue)
	menus.again_pressed.connect(func() -> void:
		Settings.skip_menu = true
		restart())
	menus.menu_pressed.connect(func() -> void:
		Settings.skip_menu = false
		restart())
	input.pause_requested.connect(func() -> void:
		if state == "running":
			pause()
		elif state == "paused" and menus.screen == "pause":
			resume())
	if DisplayServer.get_name() != "headless" and not Settings.skip_menu:
		state = "menu"
		menus.show_start()
	Settings.skip_menu = false
	debug_panel.setup(self)
	add_child(debug_panel)
	_warm_up_shaders()
	get_viewport().size_changed.connect(func() -> void:
		_apply_view(smoothstep(0.0, 1.0, maxf(_upright, 0.0))))
	_camera_frame = track.frame_at(0.0)
	_place(0.0)
	reset_physics_interpolation()


## Draws one of everything for a few frames, too small to see, so the GPU
## prepares every shader at the start and not the first time one shows up.
func _warm_up_shaders() -> void:
	var warm := Node3D.new()
	warm.position = Vector3(0.0, 0.0, -2.0)
	warm.scale = Vector3.ONE * 0.002
	camera.add_child(warm)
	var kinds: Array = ObstacleTypes.DATA.keys() + ["gate", "barrel_lying"]
	for kind: String in kinds:
		warm.add_child(ObstacleTypes.build(kind))
	for color: Color in [Shapes.GROUND, Shapes.LINE, Shapes.HOLE_EDGE, Shapes.HOUSE, Shapes.ROOF]:
		var two := Shapes.box(Vector3.ONE, color)
		two.material_override = Shapes.two_sided(color)
		warm.add_child(two)
		warm.add_child(Shapes.box(Vector3.ONE, color))
	warm.add_child(Shapes.cylinder(0.3, 0.08, Shapes.COIN))
	var label := Label3D.new()
	label.text = "LANDSBY"
	label.outline_size = 12
	warm.add_child(label)
	get_tree().create_timer(0.3).timeout.connect(warm.queue_free)


func restart() -> void:
	get_tree().reload_current_scene()


func _start_run() -> void:
	menus.hide_all()
	input.clear()
	state = "running"


func pause() -> void:
	if state != "running":
		return
	state = "paused"
	menus.show_pause()


func resume() -> void:
	menus.hide_all()
	input.clear()
	state = "running"


## Leaving the app (home button, a call) pauses the run.
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		pause()
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST:
		# Android's back gesture: pause, or back out of pause and settings.
		if state == "running":
			pause()
		elif menus.screen == "start":
			get_tree().quit()
		elif menus.screen == "pause":
			resume()
		elif menus.screen == "settings":
			Settings.save()
			if state == "menu":
				menus.show_start()
			else:
				menus.show_pause()


func _on_run_over() -> void:
	state = "over"
	Settings.buzz(250)
	var best := Settings.record(int(run.distance), run.coins - run.coins_recorded)
	run.coins_recorded = run.coins
	menus.show_over(run.crashed, int(run.distance), run.coins, best, run.continue_price(), Settings.total_coins)


## Pays to run on from where you were caught: 3-2-1, then a short shield.
func _continue() -> void:
	if state != "over" or not Settings.spend(run.continue_price()):
		return
	run.revive()
	_hit_before = false
	menus.hide_all()
	input.clear()
	_countdown_left = tuning.continue_countdown
	state = "countdown"


func _physics_process(delta: float) -> void:
	step(delta)


## One fixed tick of the game.
func step(delta: float) -> void:
	if run.over and state == "running":
		_on_run_over()
	# Stopped, but the camera still follows its settings (and the screen turning).
	if state == "countdown":
		_countdown_left -= delta
		hud.show_countdown(_countdown_left)
		if _countdown_left <= 0.0:
			state = "running"
	if run.over or camera_preview or state != "running":
		_place(delta)
		hud.refresh(run, state == "running" or state == "countdown")
		return
	if _room_time >= 0.0:
		_step_room(delta)
		return
	player.set_layout(track.layout_at(run.distance, run.speed()))
	var here := track.chunk_at(run.distance)
	var into := run.distance - here.start_s
	# No falling while the road is still wide at the bridge ends.
	player.can_fall = here.kind == "bridge" and into > Chunk.TAPER * 0.7 and into < here.length - Chunk.TAPER * 0.7
	player.drift_lane = here.gap_side()
	player.drift = here.drift(into)
	player.gap_open = here.separated(into)
	input.process_buffer(delta, player.try_action)
	if player.fell_off:
		player.fell_off = false
		run.fall()
	var old_s := run.distance
	run.step(delta)
	track.run_time = run.time
	track.steer_fork(run.distance, player.lane, player.last_steer)
	track.update(run.distance, run.base_speed())
	if track.update_moving(run.distance, run.speed(), delta):
		warnings += 1
		warning_sound.play()
	var floor_y := track.floor_at(run.distance, player.lane)
	# Steering into a raised surface: a low edge is stepped up onto, a high one
	# stops you. Only the side of a cart counts as a hit (it is an obstacle).
	if player.is_changing_lane() and floor_y - player.height > STEP_UP:
		var cart := track.floor_at(run.distance, player.lane, false) < floor_y - 0.01
		player.bounce_back() # staggers too
		if cart:
			run.hit(false)
		floor_y = track.floor_at(run.distance, player.lane)
	player.step(delta, floor_y)
	# The hole in the lane that split off: no ground under your feet.
	var now := track.chunk_at(run.distance)
	if now.in_hole(run.distance - now.start_s, player.lane) and player.jump_time < 0.0 \
			and player.height <= floor_y + 0.05 and not player.is_changing_lane():
		run.fall()
	_check_collisions(old_s)
	_check_gates(old_s)
	var hit_now := run.troll_left > 0.0
	if hit_now and not _hit_before and not run.over:
		Settings.buzz(80)
	_hit_before = hit_now
	next_gate_in = track.update_gates(run.distance, run.speed())
	_shift_origin()
	# Blinks while the shield after a continue lasts.
	player.visible = run.shield_left <= 0.0 or fmod(run.shield_left, 0.25) > 0.1
	_place(delta)
	hud.refresh(run)


func _check_collisions(old_s: float) -> void:
	var bottom := player.height
	var top := bottom + player.body_height()
	for chunk in track.nearby_chunks(run.distance):
		for o in chunk.obstacles:
			var data: Dictionary = ObstacleTypes.DATA[o.kind]
			var reach: float = o.get("depth", data.depth) * 0.5 + PLAYER_HALF_DEPTH
			if o.hit or run.distance < o.s - reach or old_s > o.s + reach:
				continue
			if absf(player.lateral - o.x) > 1.3 + o.get("half", 0.0):
				continue
			# Heights are from the surface the obstacle stands on.
			if top - o.base <= data.y_min or bottom - o.base >= data.y_max:
				continue
			if o.kind == "cart" and o.enter == 0:
				# The ramp leads onto the roof, and side contact is handled
				# with the floor height in step().
				if player.is_changing_lane() or bottom - o.base >= data.y_max - 0.6:
					continue
			o.hit = true
			# Already alongside the obstacle before this tick = hit from the side.
			var from_side: bool = player.is_changing_lane() and old_s > o.s - reach
			if from_side:
				player.bounce_back()
			# Head-on into anything you cannot jump or slide (crates, wall cart): crash.
			run.hit(not from_side and data.y_max > 1.7 and data.y_min == 0.0)
		for c in chunk.coins:
			if c.taken or absf(c.s - run.distance) > 0.7:
				continue
			if absf(player.lateral - c.x) < 1.0 and bottom < c.y + 1.2 and bottom > c.y - 1.0:
				c.taken = true
				c.node.visible = false
				run.coins += c.get("value", 1)


## Running through a gate's lane enters the placeholder 2D room.
func _check_gates(old_s: float) -> void:
	for chunk in track.nearby_chunks(run.distance):
		var gate := chunk.gate
		if gate.is_empty() or gate.used or old_s >= gate.s or run.distance < gate.s:
			continue
		gate.used = true
		gate_times.append(run.time)
		if absf(player.lateral - gate.x) < 1.3:
			_room_time = 0.0


## Fade to black, show the room name, fade back and resume slower.
func _step_room(delta: float) -> void:
	_room_time += delta
	var fade := tuning.gate_fade_time
	var hold := tuning.gate_room_time
	var darkness := 1.0
	if _room_time < fade:
		darkness = _room_time / fade
	elif _room_time > fade + hold:
		darkness = 1.0 - (_room_time - fade - hold) / fade
	hud.show_room(clampf(darkness, 0.0, 1.0))
	# While the screen is black, back from the village road onto the main road.
	if _room_time >= fade and _room_time - delta < fade:
		player.drift_lane = 0
		player.place_in_lane(0)
		_place(0.0)
		reset_physics_interpolation()
	if _room_time >= fade * 2.0 + hold:
		_room_time = -1.0
		hud.show_room(0.0)
		run.leave_gate_room()


func in_room() -> bool:
	return _room_time >= 0.0


func _shift_origin() -> void:
	var pos := track.frame_at(run.distance).origin
	if pos.length() < tuning.origin_shift_distance:
		return
	track.shift(pos)
	_camera_frame.origin -= pos
	_place(0.0)
	reset_physics_interpolation()


func _place(delta: float) -> void:
	var frame := track.frame_at(run.distance)
	player.transform = frame
	var weight := 1.0 - exp(-delta / tuning.camera_lag)
	_camera_frame.basis = _camera_frame.basis.slerp(frame.basis, weight).orthonormalized()
	# Position stays locked to the player; only rotation and lane offset lag.
	_camera_frame.origin = frame.origin
	var t := _fit_camera(delta)
	# Lane changes are followed only partly; on a lane that runs further out
	# (side lane, village road) the camera centres on it, or it leaves the picture.
	var follow := lerpf(0.6, tuning.portrait_side, t)
	if player.drift_lane != 0 and player.lane == player.drift_lane:
		follow = lerpf(follow, 1.0, clampf(player.drift / 3.0, 0.0, 1.0))
	var target_side := player.lateral * follow
	_camera_side = target_side if delta == 0.0 else lerpf(_camera_side, target_side, weight)
	var side := _camera_side
	# Rise with the high route (not with jumps), and aim at the road ahead so
	# ramps do not hide it or push the player out of the picture.
	_camera_lift = lerpf(_camera_lift, player.floor_y, weight)
	var rise_back := track.frame_at(run.distance - tuning.camera_back).origin.y - frame.origin.y
	var rise_ahead := track.frame_at(run.distance + tuning.camera_look_ahead).origin.y - frame.origin.y
	var up := lerpf(tuning.camera_up, tuning.portrait_up, t)
	var back := lerpf(tuning.camera_back, tuning.portrait_back, t)
	var aim := lerpf(tuning.camera_look_ahead, tuning.portrait_look_ahead, t)
	camera.position = _camera_frame * Vector3(
		side, up + _camera_lift + maxf(rise_back, 0.0), back)
	camera.look_at(_camera_frame * Vector3(
		side, 0.8 + _camera_lift + rise_ahead * 0.5, -aim))

	var target := 2.8 if run.troll_left > 0.0 or run.over else 12.0
	_troll_distance = move_toward(_troll_distance, target, delta * 14.0)
	troll.visible = _troll_distance < 11.0
	_swing_troll(delta)
	# Turned toward the player and leaning into the swing, like a tail.
	var turn := atan2(_troll_lateral - player.lateral, _troll_distance)
	var lean := clampf(-_troll_swing * 0.04, -0.35, 0.35)
	var pose := Basis(Vector3.UP, turn) * Basis(Vector3.BACK, lean)
	troll.transform = frame * Transform3D(pose, Vector3(_troll_lateral, 1.2, _troll_distance))


## Follows the player's lane on a soft spring: it starts late, swings a
## little past, and settles, instead of jumping along at once.
## Crossing to the other branch of a fork: the track frame jumps over, so
## the player, camera and troll are moved by the same amount the other way.
func _cross_fork(direction: int) -> void:
	var before := track.frame_at(run.distance)
	var spot := before * Vector3(player.lateral, 0.0, 0.0)
	var lane := track.cross_fork(run.distance, player.lane_x(player.lane), direction)
	if lane == 2:
		return
	var after := track.frame_at(run.distance)
	var shift := (after.affine_inverse() * before.origin).x
	player.step_across(lane, after.affine_inverse() * spot)
	_camera_side += (before.origin - after.origin).dot(_camera_frame.basis.x)
	_troll_lateral += shift
	player.transform = after
	player.reset_physics_interpolation()


func _swing_troll(delta: float) -> void:
	if not troll.visible:
		_troll_lateral = player.lateral
		_troll_swing = 0.0
		return
	var steps := maxi(1, ceili(delta / (1.0 / 120.0)))
	var dt := delta / steps
	for i in steps:
		var pull := (player.lateral - _troll_lateral) * TROLL_STIFFNESS - _troll_swing * TROLL_DAMPING
		_troll_swing += pull * dt
		_troll_lateral += _troll_swing * dt


## One camera for both ways of holding the phone. Landscape keeps a set
## height of view; upright keeps the width of the road in view, with the
## picture shifted down. Turning the screen moves it smoothly from one to the
## other. Returns how upright it is now, 0 to 1 (eased).
func _fit_camera(delta: float) -> float:
	var size := get_viewport().get_visible_rect().size
	var target := 1.0 if size.y > size.x else 0.0
	if delta == 0.0 or _upright < 0.0:
		_upright = target
	else:
		_upright = move_toward(_upright, target, delta / TURN_TIME)
	var t := smoothstep(0.0, 1.0, _upright)
	_apply_view(t)
	return t


## The view is set across the screen's short side, so when the screen turns
## everything keeps its size on it, as if one camera turned with the phone;
## _fit_camera then eases it over to the other way's settings. Also called the
## moment the screen changes shape, so no frame is drawn with the old shape.
func _apply_view(t: float) -> void:
	var size := get_viewport().get_visible_rect().size
	var portrait := size.y > size.x
	var short_fov := lerpf(LANDSCAPE_FOV, tuning.portrait_fov, t)
	var half_short := camera.near * tan(deg_to_rad(short_fov * 0.5))
	camera.projection = Camera3D.PROJECTION_FRUSTUM
	camera.keep_aspect = Camera3D.KEEP_WIDTH if portrait else Camera3D.KEEP_HEIGHT
	camera.size = half_short * 2.0
	# The same tilt of the picture whichever way the screen is turned, so
	# it does not jump when turning back while it is still easing.
	var ratio := maxf(size.x, size.y) / minf(size.x, size.y)
	camera.frustum_offset = Vector2(0.0, -tuning.portrait_shift * t * half_short * ratio)
	# The HUD is laid out for a 1280 x 720 screen turned the same way.
	var base := Vector2i(720, 1280) if portrait else Vector2i(1280, 720)
	if get_window().content_scale_size != base:
		get_window().content_scale_size = base


func _build_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.62, 0.75, 0.85)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color.WHITE
	env.ambient_light_energy = 0.55
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_light_color = env.background_color
	env.fog_depth_begin = 90.0
	env.fog_depth_end = 220.0
	var world := WorldEnvironment.new()
	world.environment = env
	add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55.0, 35.0, 0.0)
	sun.light_energy = 0.7
	add_child(sun)
