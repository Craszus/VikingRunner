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
var troll: Node3D
var troll_actor: TrollActor ## its figure (null: the model is missing, a box stands in)
var gags := TrollGags.new() ## the small trolls that now and then come too, and all the trolls' dust
var warning_sound := AudioStreamPlayer.new()
var warnings := 0
var seed_value := 0
var gate_times: Array[float] = [] ## run time at every gate reached, taken or not
var next_gate_in := INF ## seconds, for the debug panel
## The 2D section: "" (the runner), "enter" (through the gate, still running
## along the road to where the level starts), "play" (in the level), "leave"
## (out of it, running again while the road comes back). See _step_room.
var _room_phase := ""
var _room_t := 0.0 ## s into the current room phase
var _room: PlatformSection ## in the world from the gate until the road is back
var _room_next: PlatformSection ## the next gate's section, built ahead a little per tick
var _room_next_level := -1
var _room_level := 0 ## which of Levels the gate leads to
## 0: the runner's camera and world; 1: the section's, seen from the side.
## Moves evenly in time; the camera, the two worlds and the light follow it.
var _room_side := 0.0
var _room_focus := Vector2.ZERO ## where the side camera looks, smoothed
var _room_result := ""
var _room_from := 0.0 ## enter: the run's distance at the gate
var _room_way := 0.0 ## enter: metres on from there to where the level starts
var _room_time := 0.6 ## enter: s that takes
var _room_speed := 0.0 ## enter: the speed at the gate; leave: the speed at the way out
var _room_cam := Transform3D.IDENTITY ## play: the runner's camera at the hand-over, from the player's feet
var _room_lead := Vector2.ZERO ## leave: the side camera's focus, from the player's feet
var _room_hit_due := false ## leave: knocked out with the troll already there, so caught once back on the road
var _blend_key := Vector4(-1.0, 0.0, 0.0, 0.0) ## what _apply_blend last set
var _snap := false ## things were moved outright this tick: nothing is drawn between where they were and are
var pad := TouchPad.new()
var _env: Environment
var _chapter := "" ## the chapter this run was built to start in (Chapters)
var _env_here := "" ## the environment the run is in, as last noted
var _sun: DirectionalLight3D
var scenery := Scenery.new()
var _look := {}
var _room_runes_found := 0 ## runes in this visit, for the summary at the way out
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
const TROLL_PACE := 1.15 ## how fast its gallop is played
const TROLL_SIZE := 0.9 ## of the model's 2.5 m
const TROLL_BESIDE := 1.05 ## m to one side of you it runs, so it never stands between you and the camera
var _troll_side := 1.0 ## which side: the one with more road
const TROLL_BONK := 0.6 ## how often a banner over your lane catches its head
const TROLL_TRIP := 0.45 ## how often it ends a chase by tripping (half of them flat on its face)
var _troll_chasing := false
var _troll_mood := "" ## "chase", "trip" (stumbling as it gives up), "down" (flat on the road), "caught"
var _troll_down := 0.0 ## s it still lies where it fell, while the road runs on without it
var _troll_swipe := 0.0 ## s to its next grab at you
var _troll_banner := 0 ## the last banner it met (its node's id), so each is met once
var _troll_rng := RandomNumberGenerator.new()
var _camera_lift := 0.0 ## smoothed height of the surface under the player
var _dust_clock := 0.0 ## footfalls of the viking, for his dust
var _dust_foot := 1.0
var _dust_grounded := true


func _exit_tree() -> void:
	Shapes.free_coin_pool()
	if _room_next != null:
		_room_next.free() # (built ahead, never in the tree)


func _ready() -> void:
	tuning = load(TUNING_PATH)
	Settings.load_all()
	DebugPanel.load_camera(tuning)
	run = RunState.new(tuning)
	_build_environment()
	Graphics.apply(get_viewport(), _sun, _env)
	add_child(track)
	track.set_dissolving(false)
	seed_value = DebugPanel.saved.get("seed", randi() % 1000000)
	DebugPanel.apply_saved(run, track)
	# The run starts in the chapter chosen on the map (Chapters).
	_chapter = Chapters.start()
	track.setup(tuning, seed_value, Chapters.envs(_chapter))
	add_child(player)
	player.setup(tuning)
	troll_actor = TrollActor.make()
	if troll_actor == null:
		troll = Shapes.box(Vector3(1.4, 2.4, 1.0), Shapes.TROLL)
	else:
		# Feet on the road (the node, like the box, is centred 1.2 m up).
		troll = Node3D.new()
		troll_actor.position.y = -1.2
		troll_actor.scale = Vector3.ONE * TROLL_SIZE
		troll.add_child(troll_actor)
		troll_actor.play("run", 0.0, TROLL_PACE)
	_troll_rng.seed = hash([seed_value, "troll"])
	add_child(gags)
	gags.setup(self, seed_value)
	troll.visible = false
	add_child(troll)
	add_child(camera)
	warning_sound.stream = Sfx.warning()
	Sound.ensure_buses()
	warning_sound.bus = "Sfx"
	add_child(warning_sound)
	camera.fov = 65.0
	camera.far = 700.0
	add_child(scenery)
	scenery.build(seed_value)
	input.buffer_time = tuning.input_buffer
	player.cross = _cross_fork
	if DisplayServer.get_name() != "headless":
		add_child(Sound.new())
		# The start menu (and its map, shop, settings) has a song of its own;
		# straight into a run ("again", a new chapter) it is the run song.
		Sound.music("run" if Settings.skip_menu else "menu")
		var updater := Updater.new()
		updater.game = self
		add_child(updater)
		menus.update_button = updater.offer_button()
	add_child(input)
	input.restart_requested.connect(restart)
	input.debug_requested.connect(func() -> void: debug_panel.visible = not debug_panel.visible)
	add_child(hud)
	hud.pause_pressed.connect(pause)
	add_child(pad)
	menus.tuning = tuning
	add_child(menus)
	menus.chapter_chosen.connect(_start_chapter)
	menus.graphics_changed.connect(func() -> void: Graphics.apply(get_viewport(), _sun, _env))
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
	elif Settings.skip_menu:
		_fade_in()
	Settings.skip_menu = false
	run.shield_left = Settings.start_shield()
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
	# (The wagon too: its model was first loaded mid-run, a hitch of its own.)
	var kinds: Array = ObstacleTypes.DATA.keys() + ["gate", "barrel_lying", "wagon"]
	for kind: String in kinds:
		warm.add_child(ObstacleTypes.build(kind))
	for node: Node3D in [PlatformArt.crate(), EnemyArt.build("wolf"), EnemyArt.build("vette"),
			EnemyArt.build("viking"), EnemyArt.build("draug"), EnemyArt.build("volve"), EnemyArt.bolt(), PlatformArt.rune(), PlatformArt.lever(),
			PlatformArt.flag(), PlatformArt.gate(), PlatformArt.axe(), PlatformArt.entrance("longhouse"),
			PlatformArt.entrance("mound"), PlatformArt.entrance("portal"), PlatformArt.warm_up()]:
		warm.add_child(node)
	for color: Color in [Shapes.GROUND, Shapes.LINE, Shapes.HOLE_EDGE, Shapes.HOUSE, Shapes.ROOF]:
		var two := Shapes.box(Vector3.ONE, color)
		two.material_override = Shapes.two_sided(color)
		warm.add_child(two)
		warm.add_child(Shapes.box(Vector3.ONE, color))
	for both: bool in [false, true]:
		var road := Shapes.box(Vector3.ONE, Shapes.GROUND)
		road.material_override = Props.road(both)
		warm.add_child(road)
	warm.add_child(Shapes.cylinder(0.3, 0.08, Shapes.COIN))
	# The runes (coins) and the animals beside the road have shaders of their own.
	warm.add_child(Shapes.treasure())
	# The trolls (the big one is out of sight until the first stumble, the small
	# ones come later still), the sign one of them runs into, and their dust.
	for small: bool in [false, true]:
		var figure := TrollActor.make(small)
		if figure != null:
			warm.add_child(figure)
	for color: Color in [Chunk.SIGN_POST, Chunk.SIGN_EDGE, Chunk.SIGN_BOARD]:
		warm.add_child(Shapes.box(Vector3.ONE, color))
	warm.add_child(gags.dust.warm_up())
	var animals := Fauna.Herd.new()
	animals.rest(Fauna.BOAR, Vector3.ZERO)
	warm.add_child(animals.node())
	# The track's own materials, each the way it is drawn: many copies at
	# once, fading and not, and the land, trees and light of the forest,
	# which the run may not reach for minutes.
	warm.add_child(TrackArt.warm_up())
	var label := Label3D.new()
	# Every letter the signs can show, at their size: drawing a letter for the
	# first time makes its picture, a hitch when the first sign comes into view.
	label.text = "ABCDEFGHIJKLMNOPQRSTUVWXYZÆØÅ ←→0123456789!" # ("!": the small trolls' SE OPP! sign)
	label.font_size = 64
	label.outline_size = 12
	warm.add_child(label)
	get_tree().create_timer(0.3).timeout.connect(warm.queue_free)


func restart() -> void:
	get_tree().reload_current_scene()


## The chapter picked on the map: the world that waits behind the menu is
## used if it is that chapter's, else the run is built again there.
func _start_chapter(id: String) -> void:
	if not Chapters.is_open(id):
		return
	Settings.chapter = id
	Settings.save()
	if id == _chapter:
		_start_run()
	else:
		Settings.skip_menu = true
		restart()


func _start_run() -> void:
	menus.hide_all()
	Sound.music("run")
	input.clear()
	state = "running"
	_fade_in()


## The run comes up out of black, already running.
func _fade_in() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var layer := CanvasLayer.new()
	layer.layer = 90
	var black := ColorRect.new()
	black.color = Color(0.02, 0.03, 0.04)
	black.set_anchors_preset(Control.PRESET_FULL_RECT)
	black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(black)
	add_child(layer)
	var tween := black.create_tween()
	tween.tween_interval(0.08)
	tween.tween_property(black, "color:a", 0.0, 0.7).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tween.tween_callback(layer.queue_free)


## Opens the chapter of the environment the run has come to (Chapters), the
## first time it gets there.
func _note_env() -> void:
	if track.forced_env != "":
		return
	var env := track.env_at(run.distance)
	if env == _env_here:
		return
	_env_here = env
	var opened := Chapters.reach(env)
	if opened != "":
		hud.show_hint("Nytt kapittel åpnet: %s" % opened, 4.0)


func pause() -> void:
	if state != "running":
		return
	state = "paused"
	menus.show_pause()


## Back from pause with a 3-2-1, so you are ready when it moves again.
func resume() -> void:
	menus.hide_all()
	input.clear()
	_countdown_left = tuning.continue_countdown
	state = "countdown"
	Sound.play("count")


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
		else:
			menus.go_back()


func _on_run_over() -> void:
	state = "over"
	Sound.play("crash")
	Settings.buzz(250)
	var best := Settings.record(run.total_distance(), run.coins - run.coins_recorded)
	run.coins_recorded = run.coins
	menus.show_over(run.crashed, run.total_distance(), run.coins, best, run.continue_price(), Settings.total_coins)


## Pays to run on from where you were caught: 3-2-1, then a short shield.
func _continue() -> void:
	if state != "over" or not Settings.spend(run.continue_price()):
		return
	run.revive()
	if _room_phase == "play":
		_room.revive()
		_room_result = ""
	_hit_before = false
	menus.hide_all()
	input.clear()
	_countdown_left = tuning.continue_countdown
	state = "countdown"
	Sound.play("count")


func _physics_process(delta: float) -> void:
	step(delta)


## One fixed tick of the game.
func step(delta: float) -> void:
	if run.over and state == "running":
		_on_run_over()
	# Stopped, but the camera still follows its settings (and the screen turning).
	if state == "countdown":
		var shown := ceili(_countdown_left)
		_countdown_left -= delta
		if ceili(_countdown_left) != shown:
			Sound.play("count" if _countdown_left > 0.0 else "go")
		hud.show_countdown(_countdown_left)
		if _countdown_left <= 0.0:
			state = "running"
	if run.over or camera_preview or state != "running":
		if state == "over":
			gags.step(delta, true)
		_show(delta)
		hud.refresh(run, state == "running" or state == "countdown")
		return
	if in_room():
		_step_room(delta)
		return
	player.set_layout(track.layout_at(run.distance, run.speed()))
	var here := track.chunk_at(run.distance)
	var into := run.distance - here.start_s
	# No falling while the road is still wide at the bridge ends.
	player.can_fall = here.kind == "bridge" and into > Chunk.TAPER * 0.7 and into < here.length - Chunk.TAPER * 0.7
	player.drift_lane = here.gap_side()
	player.drift = here.drift(into)
	player.speed = run.speed()
	player.gap_open = here.separated(into)
	input.process_buffer(delta, _act)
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
	_runner_dust(delta)
	# The hole in the lane that split off: no ground under your feet.
	var now := track.chunk_at(run.distance)
	if now.in_hole(run.distance - now.start_s, player.lane) and player.jump_time < 0.0 \
			and player.height <= floor_y + 0.05 and not player.is_changing_lane():
		run.fall()
	_check_collisions(old_s)
	_check_gates(old_s)
	_note_env()
	_after_hits()
	next_gate_in = track.update_gates(run.distance, run.speed())
	_prepare_room()
	if not in_room():
		_shift_origin()
	# Blinks while the shield after a continue lasts.
	player.visible = run.shield_left <= 0.0 or fmod(run.shield_left, 0.25) > 0.1
	_show(delta)
	gags.step(delta)
	hud.refresh(run)


## The viking kicks up dust like the trolls do (TrollGags.runner_dust): a
## small puff and a bit of grit at each footfall, more where he lands from a
## jump, and a trail while he slides.
func _runner_dust(delta: float) -> void:
	var grounded := player.jump_time < 0.0 and player.height <= player.floor_y + 0.05
	var frame := track.frame_at(run.distance)
	var vel := frame.basis * Vector3(0.0, 0.0, -run.speed())
	var up := frame.basis.y
	var feet := frame * Vector3(player.lateral, player.height, 0.15)
	if grounded and not _dust_grounded:
		gags.runner_dust(feet, vel * 0.6, up, run.distance, 0.45, 0.9)
	_dust_grounded = grounded
	if not grounded or not player.visible:
		return
	if player.slide_left > 0.0:
		_dust_clock += delta * 14.0
	else:
		# About one footfall per 2.3 m of road.
		_dust_clock += delta * run.speed() / 2.3
	if _dust_clock >= 1.0:
		_dust_clock -= floorf(_dust_clock)
		_dust_foot = -_dust_foot
		var side := 0.0 if player.slide_left > 0.0 else 0.17 * _dust_foot
		gags.runner_dust(frame * Vector3(player.lateral + side, player.height, 0.15), vel, up, run.distance,
				0.95 if player.slide_left > 0.0 else 0.72)


## Input actions, with a sound when a jump or slide is taken.
func _act(action: String) -> bool:
	var done := player.try_action(action)
	if done and (action == "jump" or action == "slide"):
		Sound.play(action)
	return done


## A buzz, a thud and the troll's roar when a hit lands.
func _after_hits() -> void:
	var hit_now := run.troll_left > 0.0
	if hit_now and not _hit_before and not run.over:
		Settings.buzz(80)
		Sound.play("hit")
		Sound.play("troll")
		gags.chase_started()
	_hit_before = hit_now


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
				Sound.play("treasure" if c.get("value", 1) > 1 else "coin")


const GATE_OPENS := 0.25 ## s before the gate

## Running through a gate's lane enters its 2D section.
func _check_gates(old_s: float) -> void:
	for chunk in track.nearby_chunks(run.distance):
		var gate := chunk.gate
		if gate.is_empty() or gate.used:
			continue
		# The way in starts to dissolve just before you reach it, so you are
		# not hidden inside it as the camera begins to turn.
		if not gate.has("going") and absf(player.lateral - gate.x) < 1.3 				and gate.s - run.distance < run.speed() * GATE_OPENS:
			gate["going"] = true
			TrackArt.fade_tree(gate.node, TrackArt.clock, true)
		if old_s >= gate.s or run.distance < gate.s:
			continue
		gate.used = true
		gate_times.append(run.time)
		if absf(player.lateral - gate.x) < 1.3:
			enter_room(gate.get("level", 0), gate)


## The section behind the next gate on the road is built before you get
## there, a little per tick (PlatformSection.work), so nothing has to be
## built as you run through: there is no dark screen to hide it behind.
const ROOM_WORK_USEC := 1200

func _prepare_room() -> void:
	var level := -1
	for chunk in track.chunks:
		if not chunk.gate.is_empty() and not chunk.gate.used and chunk.gate.s > run.distance:
			level = chunk.gate.get("level", 0)
			break
	if level != _room_next_level:
		# Another level now, or the gate was passed by: what was built goes.
		if _room_next != null:
			Chunk.trash.append(_room_next)
			_room_next = null
		_room_next_level = level
		if level >= 0 and not in_room():
			_room_next = PlatformSection.new()
			_room_next.begin(Levels.at(level), tuning, player, true)
	elif _room_next != null and not _room_next.is_built():
		_room_next.work(Time.get_ticks_usec() + ROOM_WORK_USEC)


func in_room() -> bool:
	return _room_phase != ""


## Into the 2D section `level`, with no cut: the level stands in the world,
## along the road, its start a little way on from here, and the player runs
## on to it (slowing to the level's pace) while the camera swings round to
## the side, the road dissolves and the level appears (_step_room, _show).
## `gate`: the gate just run through (none: from here, for tests and tools).
func enter_room(level: int, gate := {}) -> void:
	if in_room():
		return
	_room_level = level
	gags.clear() # (nothing of the road's fun shows in there)
	if _room_next != null and _room_next_level == level:
		_room = _room_next
		_room_next = null
		_room.finish() # (whole already, unless the gate came up very fast)
	else:
		_room = PlatformSection.new()
		_room.begin(Levels.at(level), tuning, player)
		_room.finish()
	_room_next_level = -1
	# Where the level starts: on from here at the lane's own pace, slowing
	# evenly to the 2D running speed.
	var speed := maxf(run.speed(), 1.0)
	var pace := minf(tuning.pf_run_speed, speed)
	_room_time = tuning.gate_run_in
	_room_way = (speed + pace) * 0.5 * _room_time
	_room_from = run.distance
	_room_speed = speed
	var x: float = gate.get("x", player.lateral)
	var frame := track.frame_at(_room_from + _room_way)
	var start := _room.pos # the level's start, on its floor
	var basis := _side_basis(frame)
	add_child(_room)
	_room.global_transform = Transform3D(basis, frame * Vector3(x, player.floor_y, 0.0) - basis * Vector3(start.x, start.y, 0.0))
	_snap = true
	_room_side = 0.0
	_room_result = ""
	_room_hit_due = false
	_room_phase = "enter"
	_room_t = 0.0
	_room_focus = _free_focus()
	track.set_dissolving(true)
	input.clear()
	Sound.play("gate")
	hud.show_title(_room.level.name.to_upper())
	if not Settings.seen_platform:
		Settings.seen_platform = true
		Settings.save()
		hud.show_hint("Spak: gå, klatre, ned = dukk   •   Hopp: hold for høyere, trykk igjen i lufta\nØks: hugg og trekk i spaker   •   Skjold: stopp angrep, + øks = skjoldstøt", 8.0)
	Sound.music("barrow" if _room.level.theme == "barrow" else "village")


## The section's directions where the road's frame is `frame`: x along the
## road, y up, z to the right of it (towards the side camera).
func _side_basis(frame: Transform3D) -> Basis:
	return Basis(-frame.basis.z, frame.basis.y, frame.basis.x).orthonormalized()


## The 2D section, tick by tick. Nothing covers the picture at any time:
##  - "enter": through the gate, still on the road, running on to where the
##    level starts; then the section takes the player over where he is.
##  - "play": the level. The swing of the camera and the change of worlds
##    (which began at the gate) finish here; then the road is hidden.
##  - "leave": at the way out the section is moved so that the player
##    stands in the middle lane of the main road, and he runs on as the
##    runner, picking up speed to gate_resume_speed, while it all turns back.
func _step_room(delta: float) -> void:
	_room_t += delta
	match _room_phase:
		"enter":
			var t := minf(_room_t, _room_time)
			var pace := minf(tuning.pf_run_speed, _room_speed)
			run.distance = _room_from + _room_speed * t - (_room_speed - pace) * t * t / (2.0 * _room_time)
			run.tick(delta, false)
			track.update(run.distance, run.base_speed())
			player.step(delta, track.floor_at(run.distance, player.lane))
			_turn_room(delta, 1.0)
			if _room_t >= _room_time:
				_take_over()
			_show(delta)
			hud.refresh(run)
		"play":
			_turn_room(delta, 1.0)
			_play_room(delta, TouchPad.read())
		"leave":
			var u := clampf(_room_t / tuning.pf_turn, 0.0, 1.0)
			var slow := tuning.hit_slow_factor if run.slow_left > 0.0 else 1.0
			var speed := lerpf(_room_speed, run.base_speed() * tuning.gate_resume_speed * slow, u * u)
			run.distance += speed * delta
			run.tick(delta, false)
			track.update(run.distance, run.base_speed())
			player.step(delta, track.floor_at(run.distance, player.lane))
			_turn_room(delta, 0.0)
			if _room_side <= 0.0:
				_end_room()
			_show(delta)
			gags.step(delta)
			hud.refresh(run)


## Moves the swing on towards the section (1) or the runner (0).
func _turn_room(delta: float, to: float) -> void:
	var before := _room_side
	_room_side = move_toward(_room_side, to, delta / tuning.pf_turn)
	if _room_side >= 1.0 and before < 1.0:
		# The road is out of the picture: the level becomes the middle of the
		# world, as the road is kept (floating origin).
		_move_world(_room.global_position)
		_snap = true


## The runner hands the player over to the section, where he stands (or
## is in the air), at the pace he has slowed to.
func _take_over() -> void:
	var feet := player.global_transform * Vector3(player.lateral, player.height, 0.0)
	var at := _room.global_transform.affine_inverse() * feet
	_room.pos = Vector2(at.x, at.y)
	_room.vel = Vector2(minf(tuning.pf_run_speed, _room_speed), 0.0)
	_room.on_floor = player.height <= player.floor_y + 0.05
	_room.facing = 1
	# The runner's camera goes on as it was, from the player's feet, for
	# the rest of the swing.
	_room_cam = _run_camera
	_room_cam.origin -= feet
	troll.visible = false
	player.drift_lane = 0
	player.gap_open = false
	player.can_fall = false
	player.set_layout("single")
	player.reset_pose()
	input.clear()
	_room.driving = true
	_room._place_player()
	_snap = true
	_room_phase = "play"
	_room_t = 0.0
	pad.visible = true
	input.debug_touch = false


## The way out (or out of hearts): the section is moved, with the player
## and the camera, so that he stands in the middle lane of the main road
## where the run is. Nothing changes in the picture: the road is not in it
## yet. From there he is the runner again.
func _leave_room(result: String) -> void:
	_room_result = result
	hud.show_title(_room_summary(result), 44)
	Sound.play("gate" if result == "exit" else "crash")
	Settings.total_runes += _room.runes
	Settings.save()
	pad.visible = false
	input.debug_touch = true
	hud.show_platform(-1, 0, 0, 0)
	var frame := track.frame_at(run.distance)
	var floor_y := track.floor_at(run.distance, 0)
	var under := _room._ground_under()
	var above := clampf(_room.pos.y - under, 0.0, 4.0) if under > -50.0 else 0.0
	var basis := _side_basis(frame)
	# (With the side camera where it is: its focus is kept from the feet.)
	_room_lead = _room_focus - _room.pos
	_room.global_transform = Transform3D(basis,
		frame * Vector3(0.0, floor_y + above, 0.0) - basis * Vector3(_room.pos.x, _room.pos.y, 0.0))
	_room.driving = false
	_room_speed = clampf(_room.vel.x, 0.0, tuning.pf_run_speed)
	player.visible = true
	player.anim_state = ""
	player.anim_speed = 1.0
	player.set_layout("full")
	player.reset_pose()
	player.height = floor_y + above
	player.floor_y = floor_y
	player.transform = frame
	# Turned the other way (or on a ladder): he swings round to run.
	if _room.climbing:
		player.turn_from(PI * 0.5)
	elif _room.facing < 0:
		player.turn_from(PI)
	player.step(0.0, floor_y)
	input.clear()
	_camera_frame = frame
	_camera_side = 0.0
	_camera_lift = floor_y
	_troll_distance = 12.0
	_room_phase = "leave"
	_room_t = 0.0
	Sound.music("run")
	_snap = true
	# Out of hearts: thrown back out to the road, and that counts as a
	# stumble: the troll is right behind you (or catches you, once you are
	# back on the road, if it already was).
	if result == "dead":
		if run.troll_left > 0.0:
			_room_hit_due = true
		else:
			run.grace_left = 0.0
			run.hit(false)


## The road is back: the section goes, and the run picks up speed again.
func _end_room() -> void:
	remove_child(_room)
	Chunk.trash.append(_room)
	_room = null
	_room_phase = ""
	_room_side = 0.0
	track.set_dissolving(false)
	run.leave_gate_room()
	if _room_hit_due:
		_room_hit_due = false
		run.grace_left = 0.0
		run.hit(false)


## One tick in the 2D section. The run's timers go on (not its distance),
## coins count for the run, and running out of hearts ends it.
func _play_room(delta: float, pressed: Dictionary) -> void:
	run.tick(delta, false)
	var result := _room.step(delta, pressed)
	run.coins += _room.coins
	_room.coins = 0
	if _room.hint != "":
		hud.show_hint(_room.hint, 5.0) # the level's own hints, the first time you come by
		_room.hint = ""
	if result != "":
		_leave_room(result)
	_show(delta)
	hud.refresh(run)


## At the way out: runes found pay coins (more for all three), the section
## adds to the distance, and the next gate leads on to the next level.
## Knocked out: nothing but the runes already found.
func _room_summary(result: String) -> String:
	var total := _room.rune_total()
	if result != "exit":
		return "SLÅTT UT!\nTrollet er rett bak deg"
	var coins := _room.runes * tuning.pf_rune_coins
	if _room.runes == total:
		coins += tuning.pf_all_runes_bonus
	run.coins += coins
	run.extra_distance += tuning.pf_exit_distance
	Settings.next_level += 1
	var text := "%s KLART!\nRuner %d/%d   +%d mynter   +%d m" % [_room.level.name.to_upper(),
		_room.runes, total, coins, roundi(tuning.pf_exit_distance)]
	if _room.runes < total:
		text += "\n%d rune%s ble liggende igjen" % [total - _room.runes, "" if total - _room.runes == 1 else "r"]
	return text


## The picture for this tick: the player, the troll and the runner's
## camera on the road (_place), or the section's player; and, while a
## section is in the world, the camera swung by _room_side from the runner's
## to the flat side view, with the two worlds and the light turned as far
## (_apply_blend). One motion from the exact camera the runner has, whichever
## way the phone is held, and back.
var _run_camera := Transform3D.IDENTITY ## the runner's own camera this tick

func _show(delta: float) -> void:
	if _room_phase == "play":
		_fit_camera(delta)
		var feet := _room.global_transform * Vector3(_room.pos.x, _room.pos.y, 0.0)
		_run_camera = Transform3D(_room_cam.basis, feet + _room_cam.origin)
		hud.show_platform(_room.hearts, _room.max_hearts, _room.runes, _room.rune_total())
	else:
		_place(delta)
		_run_camera = camera.global_transform
	if _room != null:
		var t := smoothstep(0.0, 1.0, maxf(_upright, 0.0))
		var s := smoothstep(0.0, 1.0, _room_side)
		var fov := lerpf(tuning.pf_fov, tuning.pf_fov_upright, t)
		camera.global_transform = _run_camera.interpolate_with(_side_camera(delta, t), s)
		camera.size = lerpf(camera.size, 2.0 * camera.near * tan(deg_to_rad(fov * 0.5)), s)
		camera.frustum_offset = camera.frustum_offset.lerp(Vector2.ZERO, s)
	_apply_blend()
	if _snap:
		_snap = false
		reset_physics_interpolation()


## The flat side view of the section: it follows the player and stays
## inside the level. On the way out it follows him along the road instead.
func _side_camera(delta: float, t: float) -> Transform3D:
	if _room_phase == "leave":
		var feet := player.global_transform * Vector3(player.lateral, player.height, 0.0)
		var at := _room.global_transform.affine_inverse() * feet
		_room_focus = Vector2(at.x, at.y) + _room_lead
	else:
		# While it swings round it follows the player, also past the level's
		# end (he comes in through it); side-on it stays inside the level.
		var want := _free_focus()
		want = want.lerp(_focus_in_level(want, t), smoothstep(0.4, 1.0, _room_side))
		_room_focus = want if delta == 0.0 else _room_focus.lerp(want, 1.0 - exp(-delta / 0.12))
	return _room.global_transform * Transform3D(Basis(), Vector3(_room_focus.x, _room_focus.y, tuning.pf_camera_distance))


## Where the side camera would look to follow the player: a little ahead of
## him and above his feet (PlatformSection.focus), also while the runner
## still moves him.
func _free_focus() -> Vector2:
	if _room.driving:
		return _room.focus()
	var feet := player.global_transform * Vector3(player.lateral, player.height, 0.0)
	var at := _room.global_transform.affine_inverse() * feet
	return Vector2(at.x, at.y) + (_room.focus() - _room.pos)


## `want` (where the side camera would look) kept so far inside the level
## that the camera sees none of what lies beyond its ends.
func _focus_in_level(want: Vector2, t: float) -> Vector2:
	var level := _room.level
	var fov := lerpf(tuning.pf_fov, tuning.pf_fov_upright, t)
	var half := tuning.pf_camera_distance * tan(deg_to_rad(fov * 0.5))
	var size := get_viewport().get_visible_rect().size
	var aspect := size.x / size.y
	# The fov is across the short side: the height lying down, the width upright.
	var half_h := half if aspect >= 1.0 else half / aspect
	var half_w := half * aspect if aspect >= 1.0 else half
	want.x = clampf(want.x, half_w, level.width - half_w) if level.width > half_w * 2.0 else level.width * 0.5
	var top := level.height + 1.0
	var bottom := -2.5
	want.y = clampf(want.y, bottom + half_h, top - half_h) if top - bottom > half_h * 2.0 else (top + bottom) * 0.5
	return want


## The two worlds and the light, turned as far as the camera (_room_side):
## the road, what stands on it and the scenery dissolve (the track's shaders'
## world_gone, Scenery.set_melt) while the level appears on the pixels they
## leave (the level's shaders' pf_shown), and sky, fog and light go from the
## runner's to the section's (_apply_env). The far scenery melts into the
## section's flat sky first, and the level's own backdrop comes after it, so
## the two paintings are never in the picture together. On the way out the
## level goes first (the player runs out through its end wall) and the road
## comes after.
func _apply_blend() -> void:
	var p := _room_side if _room != null else 0.0
	var gone: float
	var shown: float
	var light: float
	var melt: float
	# The level takes exactly the pixels the road gives up (and gives them
	# back), so the picture is always whole.
	if _room_phase == "leave":
		gone = smoothstep(0.3, 0.92, p)
		light = smoothstep(0.2, 0.9, p)
		melt = smoothstep(0.35, 0.8, p)
	else:
		melt = smoothstep(0.0, 0.5, p)
		gone = smoothstep(0.12, 0.8, p)
		light = smoothstep(0.05, 0.8, p)
	shown = gone
	if _room == null:
		shown = 1.0 # (a level drawn by itself, as the tools do, is all there)
	var key := Vector4(gone, shown, light, melt)
	if key == _blend_key:
		return
	_blend_key = key
	RenderingServer.global_shader_parameter_set(&"world_gone", gone)
	RenderingServer.global_shader_parameter_set(&"pf_shown", shown)
	track.visible = gone < 1.0
	if gone >= 1.0:
		troll.visible = false
	# The names on the signs cannot dissolve: they fade.
	for label: Label3D in get_tree().get_nodes_in_group(&"track_text"):
		label.modulate.a = 1.0 - gone
		label.outline_modulate.a = 1.0 - gone
	if _room != null:
		_room.set_shown(shown)
	else:
		Flicker.gain = 1.0
	_apply_env(light, melt)


func _shift_origin() -> void:
	var pos := track.frame_at(run.distance).origin
	if pos.length() < tuning.origin_shift_distance:
		return
	_move_world(pos)
	_place(0.0)
	reset_physics_interpolation()


## Moves everything by -offset (to keep the numbers small): nothing changes
## in the picture.
func _move_world(offset: Vector3) -> void:
	track.shift(offset)
	scenery.shifted(offset)
	_camera_frame.origin -= offset
	if _room != null:
		_room.position -= offset
	for node: Node3D in [player, camera, troll, scenery]:
		node.position -= offset
	gags.shifted(offset)


func _place(delta: float) -> void:
	var frame := track.frame_at(run.distance)
	player.transform = frame
	var weight := 1.0 - exp(-delta / tuning.camera_lag)
	_camera_frame.basis = _camera_frame.basis.slerp(frame.basis, weight).orthonormalized()
	# Position stays locked to the player; only rotation and lane offset lag.
	_camera_frame.origin = frame.origin
	scenery.follow(frame.origin, track.water_drop(run.distance))
	_apply_look(track.look_at_s(run.distance))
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

	_drive_troll(delta, frame)


## The troll: where it is behind you and what its figure does. It comes
## up with a roar at the first stumble and gallops after you, now and then
## making a grab; a second stumble and it lunges and has you. The rest is
## fun, and changes nothing in the run: a banner you slid under may catch
## its head and lay it flat on its back (the road runs on without it until
## it is up again), and it may end a chase by tripping over its own feet.
func _drive_troll(delta: float, frame: Transform3D) -> void:
	# (Through a gate it falls behind: it does not follow you in.)
	var chasing := (run.troll_left > 0.0 or run.over) and _room_phase != "enter"
	var live := delta > 0.0 and (state == "running" or state == "over")
	if live and chasing != _troll_chasing:
		_troll_chasing = chasing
		if chasing:
			_troll_mood = "chase"
			_troll_down = 0.0
			_troll_swipe = _troll_rng.randf_range(2.2, 3.0)
			_troll_play("roar", 0.1, "run")
		elif _troll_mood == "chase" and troll.visible and not in_room() and _troll_rng.randf() < TROLL_TRIP:
			if _troll_rng.randf() < 0.5:
				_troll_mood = "trip"
				_troll_play("stumble", 0.1, "run")
			else:
				_troll_fall("faceplant", 3.0)
		elif _troll_mood != "down":
			_troll_mood = ""
	if live and run.over and _troll_down > 0.0:
		# You fell while it lay there: up and after you.
		_troll_down = 0.0
		_troll_mood = "chase"
		_troll_play("run", 0.25)
	if _troll_down > 0.0:
		if live:
			_troll_down -= delta
			_troll_distance = minf(_troll_distance + run.speed() * delta, 14.0)
			if _troll_down <= 0.0:
				_troll_mood = "chase" if chasing else ""
				_troll_play("roar" if chasing else "run", 0.25, "run")
	else:
		var target := 12.0
		if chasing:
			target = 2.3 if run.over else 2.8
		var rate := 4.5 if _troll_mood == "trip" and troll_actor != null and troll_actor.playing == "stumble" else 14.0
		_troll_distance = move_toward(_troll_distance, target, delta * rate)
	troll.visible = _troll_distance < 11.0
	_swing_troll(delta)
	if live and troll.visible and troll_actor != null:
		if run.over and _troll_mood != "caught" and _troll_distance <= 2.6:
			_troll_mood = "caught"
			_troll_play("grab", 0.08, "gloat")
		elif not run.over and _troll_mood == "caught":
			_troll_mood = "chase" if chasing else ""
			_troll_play("run", 0.2)
		elif _troll_mood == "chase" and not run.over and _troll_down <= 0.0:
			_troll_swipe -= delta
			if _troll_swipe <= 0.0 and troll_actor.playing == "run" and _troll_distance < 3.2:
				_troll_swipe = _troll_rng.randf_range(2.4, 3.6)
				_troll_play("swipe", 0.12, "run")
			if not in_room():
				_troll_meets_banner()
		var steps := troll_actor.advance(delta)
		if steps > 0 and _troll_down <= 0.0 and _troll_mood != "caught" and _room_phase != "play":
			var foot := troll.global_transform * Vector3(0.32 if troll_actor.progress() < 0.5 else -0.32, -1.2, 0.1)
			gags.troll_dust(foot, frame.basis * Vector3(0.0, 0.0, -run.speed()), frame.basis.y, run.distance - _troll_distance)
	# Turned toward the player and leaning into the swing, like a tail.
	var turn := atan2(_troll_lateral - player.lateral, _troll_distance)
	var lean := clampf(-_troll_swing * 0.04, -0.35, 0.35)
	if _troll_down > 0.0:
		turn = 0.0
		lean = 0.0
	var pose := Basis(Vector3.UP, turn) * Basis(Vector3.BACK, lean)
	troll.transform = frame * Transform3D(pose, Vector3(_troll_lateral, 1.2, _troll_distance))


func _troll_play(animation: String, blend: float, then := "") -> void:
	if troll_actor != null:
		troll_actor.play(animation, blend, TROLL_PACE if animation != "grab" and animation != "gloat" else 1.0, then)


## Down it goes, and lies there for `time` s: the run leaves it behind.
func _troll_fall(animation: String, time: float) -> void:
	_troll_mood = "down"
	_troll_down = time
	_troll_swing = 0.0
	if troll_actor != null:
		troll_actor.play(animation, 0.05, 1.0)
	var frame := track.frame_at(run.distance)
	gags.troll_dust(troll.global_transform * Vector3(0.0, -1.2, 0.0), frame.basis * Vector3(0.0, 0.0, -run.speed() * 0.5),
			frame.basis.y, run.distance - _troll_distance, 1.3)
	Sound.play("hit", 0.7)


## A banner over the lane it runs in, which you slid under and it, twice
## your height, did not: more often than not that is its head. (The banner
## rocks; the run is not touched.)
func _troll_meets_banner() -> void:
	var at := run.distance - _troll_distance
	for chunk in track.nearby_chunks(at):
		for o in chunk.obstacles:
			if o.kind != "rope" or not is_instance_valid(o.node) or absf(o.x - _troll_lateral) > 1.3:
				continue
			var gap: float = o.s - at
			if gap < 0.3 or gap > 1.3 or (o.node as Node).get_instance_id() == _troll_banner:
				continue
			_troll_banner = (o.node as Node).get_instance_id()
			if _troll_rng.randf() < TROLL_BONK:
				_troll_fall("bonk", 2.2)
				gags.wobble(o, 0.07)
				Sound.play("crate_push", 0.8)
			return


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
	# Beside you, on the side with more road (and close in where the road is one lane, or it has you).
	if player.lateral > 0.6:
		_troll_side = -1.0
	elif player.lateral < -0.6:
		_troll_side = 1.0
	var beside := TROLL_BESIDE
	if run.over or player.gap_open or player.layout == "single":
		beside = 0.4
	var goal := player.lateral + _troll_side * beside
	if not troll.visible:
		_troll_lateral = goal
		_troll_swing = 0.0
		return
	var steps := maxi(1, ceili(delta / (1.0 / 120.0)))
	var dt := delta / steps
	for i in steps:
		var pull := (goal - _troll_lateral) * TROLL_STIFFNESS - _troll_swing * TROLL_DAMPING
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


## Sky, fog and light of the environment the run is in (they turn into
## each other where two meet).
func _apply_look(look: Dictionary) -> void:
	if look == _look:
		return
	_look = look
	scenery.set_look(look)
	_sun.light_color = look.sun
	_apply_env(_blend_key.z, _blend_key.w)


## The light, fog and sky: the runner's (_look) turned by `amount`, 0 to 1,
## into the 2D section's (PlatformArt.THEMES), and the scenery melted by
## `melt` into the section's flat sky. At 1 the fog is off and the sky is
## one colour, as the section is drawn.
func _apply_env(amount: float, melt: float) -> void:
	if _look.is_empty():
		return
	var room: Dictionary = _room.look() if _room != null else {}
	if room.is_empty():
		amount = 0.0
		melt = 0.0
	var sky: Color = room.get("sky", Color.BLACK)
	_env.fog_light_color = (_look.fog as Color).lerp(sky, amount)
	# The fog draws back out of sight as the section comes (its paint has its own haze).
	var away := amount * amount * 3000.0
	_env.fog_depth_begin = _look.fog_begin + away
	_env.fog_depth_end = _look.fog_end + away
	_env.fog_enabled = amount < 1.0
	_env.ambient_light_color = (_look.ambient as Color).lerp(room.get("ambient", Color.WHITE), amount)
	_env.ambient_light_energy = lerpf(_look.ambient_energy, room.get("ambient_energy", 1.0), amount)
	_sun.light_energy = lerpf(_look.sun_energy, room.get("sun", 1.0), amount)
	_env.background_color = sky
	_env.background_mode = Environment.BG_COLOR if melt >= 1.0 else Environment.BG_SKY
	scenery.set_melt(melt, sky)


func _build_environment() -> void:
	# A cold misty morning by a fjord (docs/art_style.md): cool sky, mist and
	# shadows all round, and a low warm sun on the track itself. The colours
	# here are the start; every tick _apply_look() sets those of the
	# environment the run is passing through (Envs.DATA.look).
	var env := Environment.new()
	_env = env
	env.sky = scenery.sky()
	env.background_mode = Environment.BG_SKY
	env.background_color = Color(0.62, 0.75, 0.85)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.58, 0.58, 0.82)
	env.ambient_light_energy = 0.6
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_light_color = Color(0.88, 0.76, 0.66)
	env.fog_depth_begin = 70.0
	env.fog_depth_end = 260.0
	env.fog_depth_curve = 1.6
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 0.95
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.12
	env.adjustment_contrast = 1.05
	env.glow_enabled = true
	env.glow_intensity = 0.6
	env.glow_bloom = 0.05
	env.glow_hdr_threshold = 0.9
	var world := WorldEnvironment.new()
	world.environment = env
	add_child(world)
	var sun := DirectionalLight3D.new()
	_sun = sun
	sun.rotation_degrees = Vector3(-28.0, 150.0, 0.0)
	sun.light_color = Color(1.0, 0.84, 0.62)
	sun.light_energy = 1.05
	# Shadows near the runner only: rails and posts fall across the planks.
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 35.0
	sun.directional_shadow_fade_start = 0.7
	sun.shadow_bias = 0.06
	sun.shadow_normal_bias = 1.5
	add_child(sun)
