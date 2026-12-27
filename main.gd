extends Node3D
## Marble Drift: tilt the world to roll Zip the robot, in a glass ball, over floating courses.
## Touch and drag anywhere (or use the arrow keys / WASD) to tilt.
## Course data is in level_data.gd, course pieces in builder.gd and all menus in hud.gd.

const Data := preload("res://level_data.gd")
const Builder := preload("res://builder.gd")
const Hud := preload("res://hud.gd")
const Ball := preload("res://ball.gd")
const Jukebox := preload("res://jukebox.gd")
const Ghost := preload("res://ghost.gd")

const BALL_RADIUS := 0.5
const GRAVITY := 30.0
const TILT_STRENGTH := 0.6      # sideways pull at full tilt, as a fraction of gravity
const FALL_DEPTH := 6.0          # how far below the nearest floor counts as fallen
const STICK_RADIUS := 110.0
const CAMERA_OFFSET := Vector3(0, 2.7, 5.6)
const CAMERA_DIP := 0.06         # looks this far below the ball, so it sits above the player's thumb
const CAMERA_TURN := 2.4         # how fast the camera swings round behind the ball, radians a second
const BUMPER_KICK := 9.0
const SAVE_PATH := "user://save.cfg"
const LOCK_COURSES := false     # true makes players open the courses one by one
const RUSH_TIME := 60.0
const RUSH_GEMS := 6
const PARTY_RUSH_TIME := 25.0
const PARTY_ROUNDS := 3
const FLIGHT_GRAVITY := 12.0
const FLIGHT_SINK := 6.0         # fastest fall while gliding
const FLIGHT_SPEED := 18.0       # forward speed with the stick let go
const FLIGHT_REACH := Vector2(12.0, 9.0)   # how much the stick changes sideways and forward speed
const TARGET_GRIP := 5.0
const TARGET_RINGS := [[13.0, Color("35e8ff"), 10], [9.0, Color("5dff7a"), 25], [5.0, Color("ffd23d"), 50], [1.8, Color("ff2d95"), 100]]

var mode: String = "title"      # title, course, rush, endless, comet
var state: String = "play"      # play, fell, finished, timeout
var state_timer: float = 0.0
var clock: float = 0.0           # moves with the physics, so times are the same on slow and fast phones
var took: float = 0.0            # the clock when the try ended
var level_index: int = 0
var time_left: float = 0.0
var gems_total: int = 0
var gems_got: int = 0
var falls: int = 0
var start_pos: Vector3 = Vector3.ZERO

var level_root: Node3D
var builder: Builder
var hud: Hud
var jukebox: Jukebox
var ghost: Ghost
var ball: Ball
var robot: Node3D
var robot_parts: Dictionary = {}
var stride: float = 0.0
var camera: Camera3D
var abyss: MeshInstance3D
var environment: Environment
var abyss_material: ShaderMaterial
var sky_material: ShaderMaterial
var sounds: Dictionary = {}
var rng := RandomNumberGenerator.new()

var stick: Vector2 = Vector2.ZERO   # raw input, each axis -1..1
var tilt: Vector2 = Vector2.ZERO    # smoothed
var touch_id: int = -1
var touch_origin: Vector2 = Vector2.ZERO
var touch_at: Vector2 = Vector2.ZERO
var keys_held: bool = false         # keys still down from before a respawn are ignored

# Where the ball is on the track
var near: Dictionary = {}           # the nearest track sample
var cam_heading: float = 0.0        # the way the camera faces; "up" on the stick means this way
var cam_speed: float = 0.0
var cam_lift: float = 0.0           # extra height to see over the hill behind the ball
var shake: float = 0.0
var last_velocity: Vector3 = Vector3.ZERO

# Endless mode
var pieces: Array = []              # {end, nodes}
var wall: MeshInstance3D
var wall_d: float = 0.0
var farthest: float = 0.0

# Party mode
var party: Dictionary = {}          # empty, or {event, players, round, turn, scores}
var party_players: int = 2
var wings: Node3D
var target: Node3D
var marker: MeshInstance3D          # where the ball will stop if the stick is let go now
var marker_material: StandardMaterial3D
var wind: float = 0.0
var landed: bool = false
var comet_score: int = 0

# Full run: all courses in a row on one clock
var run: Dictionary = {}            # empty, or {time, falls, splits}; splits: the time at the end of each course
var best_run: float = 0.0
var best_run_splits: Array = []

# Saved progress
var stars: Array = []
var best_times: Array = []
var unlocked: int = 0
var best_rush: int = 0
var best_endless: int = 0
var muted: bool = false

var newer: String = ""              # the version online, if it is not the one running


func _ready() -> void:
	# Physics runs 60 times a second. On faster screens the engine fills in the frames between, but only
	# for things physics moves (ball, sliding blocks, chasing wall); everything else moves every frame.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	rng.randomize()
	ghost = Ghost.new()
	add_child(ghost)
	_load_progress()
	builder = Builder.new()
	builder.gem_touched.connect(_on_gem_touched)
	builder.goal_touched.connect(_on_goal_touched)
	builder.pad_touched.connect(_on_pad_touched)
	_build_world()
	_build_sounds()
	hud = Hud.new()
	hud.chosen.connect(_on_menu)
	add_child(hud)
	AudioServer.set_bus_mute(0, muted)
	show_title()
	if OS.has_feature("web"):
		var timer := Timer.new()
		timer.wait_time = 2.0
		timer.autostart = true
		timer.timeout.connect(_look_for_update)
		add_child(timer)


## On the title screen, asks the site which version is online.
var _asks: int = 0

func _look_for_update() -> void:
	if not hud.on_title or newer != "":
		return
	var online := str(JavaScriptBridge.eval("window.onlineVersion || ''"))
	if online.is_valid_int() and online != hud.version:
		newer = online
		show_title()
	elif _asks % 15 == 0:                              # every half minute
		JavaScriptBridge.eval("fetch('version.txt', {cache: 'no-store'}).then(r => r.ok ? r.text() : '').then(t => { window.onlineVersion = t.trim(); }).catch(() => {}); 0")
	_asks += 1


## Browsers keep old files for a while, so fetch the new ones first and then reload.
func _load_update() -> void:
	JavaScriptBridge.eval("Promise.all([location.href, 'index.js', 'index.pck'].map(f => fetch(f, {cache: 'reload'}).then(r => r.blob()))).finally(() => location.reload()); 0")


# ---------------------------------------------------------------- menus and modes

func _on_menu(action: String, value: int) -> void:
	get_tree().paused = false
	sounds["click"].play()
	match action:
		"title":
			show_title()
		"speed":
			get_tree().paused = true
			hud.show_testing()
			hud.show_speed(await hud.quality.speed_test(environment, abyss, level_root))
		"back_to_pause":
			_show_pause()
			get_tree().paused = true
		"update":
			_load_update()
		"select":
			hud.show_select(stars, unlocked if LOCK_COURSES else Data.COURSES.size())
		"course":
			run = {}
			play_course(value)
		"run":
			play_run()
		"again":
			_retry()
		"next":
			play_course(level_index + 1)
		"rush":
			play_rush()
		"endless":
			play_endless()
		"party":
			party = {}
			hud.show_party(party_players)
		"players":
			party_players = value
			hud.show_party(party_players)
		"party_comet", "party_gems":
			var scores: Array = []
			scores.resize(party_players)
			scores.fill(0)
			party = {"event": action, "players": party_players, "seed": rng.randi(), "round": 0, "turn": 0, "scores": scores}
			hud.show_turn("Round 1 of %d" % PARTY_ROUNDS, scores, 0, _party_hint())
		"turn":
			if party["event"] == "party_comet":
				play_comet()
			else:
				play_rush()
				time_left = PARTY_RUSH_TIME
		"retry":
			match mode:
				"rush": play_rush()
				"endless": play_endless()
				_:
					if run.is_empty():
						play_course(level_index)
					else:
						play_run()
		"pause":
			if state == "play" or state == "fell":
				_show_pause()
				get_tree().paused = true
		"resume":
			_show_play()
		"ghost":
			ghost.shown = not ghost.shown
			_save_progress()
			_show_pause()
			get_tree().paused = true
		"mute":
			muted = not muted
			AudioServer.set_bus_mute(0, muted)
			_save_progress()
			if mode == "title":
				hud.show_title(muted, best_rush, best_endless, best_run, newer)
			else:
				_show_pause()
				get_tree().paused = true


## The title screen sits over the first course, with the camera circling Zip.
func show_title() -> void:
	_load_level(Data.COURSES[0], 0)
	mode = "title"
	party = {}
	run = {}
	ghost.close()
	jukebox.play("music")
	hud.show_title(muted, best_rush, best_endless, best_run, newer)


func _show_play() -> void:
	hud.show_play(mode != "comet" and party.is_empty())


func _show_pause() -> void:
	hud.show_pause(muted, party.is_empty(), ghost.shown, not run.is_empty())


## The Retry button: back to the start at once, without any menu.
func _retry() -> void:
	if state not in ["play", "fell"] or mode in ["title", "comet"] or not party.is_empty():
		return
	match mode:
		"rush": play_rush()
		"endless": play_endless()
		_: _restart_course()


## All courses back to back. The clock runs through falls and retries, but not between courses.
func play_run() -> void:
	run = {"time": 0.0, "falls": 0, "splits": []}
	play_course(0)


func play_course(index: int) -> void:
	level_index = index % Data.COURSES.size()
	var level: Dictionary = Data.COURSES[level_index]
	var world := level_index / Data.PER_WORLD
	_load_level(level, world)
	mode = "course"
	ghost.open(level_index, level)
	time_left = level["time"]
	hud.title_label.text = "%d  %s" % [level_index + 1, level["name"]]
	jukebox.play("%02d" % (level_index + 1))
	_show_play()


func play_rush() -> void:
	run = {}
	ghost.close()
	_load_level(Data.RUSH, 1)
	mode = "rush"
	time_left = RUSH_TIME
	for i in RUSH_GEMS:
		_drop_rush_gem()
	hud.title_label.text = "Gem Rush"
	jukebox.play("music_fast")
	_show_play()


func play_endless() -> void:
	run = {}
	ghost.close()
	_load_level({"line": Color("ff5b2e"), "rim": Color("35e8ff"), "gems": [], "track": [{"len": 22.0, "width": 7.0}]}, 2)
	mode = "endless"
	pieces.clear()
	farthest = 0.0
	wall_d = -24.0
	while builder.track.length() < 110.0:
		_build_next_piece()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(60, 40, 0.5)
	var material := Builder.glow_material(Color(1.0, 0.05, 0.35, 0.55))
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mesh.material = material
	wall = MeshInstance3D.new()
	wall.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON
	wall.position = Vector3(0, 0, 24)
	wall.mesh = mesh
	wall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	level_root.add_child(wall)
	hud.title_label.text = "Endless"
	jukebox.play("music_fast")
	_show_play()


## Party event: down the ramp, off the lip, and glide to a floating target.
func play_comet() -> void:
	run = {}
	ghost.close()
	_load_level(Data.COMET, 0)
	mode = "comet"
	landed = false
	# Everyone gets the same target and wind in a round.
	var luck := RandomNumberGenerator.new()
	luck.seed = hash([party.get("round", 0), party.get("seed", 7)])
	wind = snappedf(luck.randf_range(-3.0, 3.0), 1.0)
	var lip := builder.track.place(Vector2(builder.track.length(), 0)).origin
	var spot := lip + Vector3(luck.randf_range(-14.0, 14.0), -9.0, -luck.randf_range(62.0, 84.0))
	target = builder.add_target(spot, TARGET_RINGS)
	var hoop := TorusMesh.new()
	hoop.outer_radius = 1.5
	hoop.inner_radius = 1.05
	marker_material = Builder.glow_material(Color.WHITE)
	marker_material.no_depth_test = true
	hoop.material = marker_material
	marker = MeshInstance3D.new()
	marker.mesh = hoop
	marker.visible = false
	level_root.add_child(marker)
	for i in 3:                                        # gems to pick up on the way, worth 10 each
		var t := 0.25 + i * 0.22
		builder.add_gem(lip.lerp(spot, t) + Vector3(luck.randf_range(-4.0, 4.0), 11.0 * (1.0 - pow(2.0 * t - 0.9, 2)), 0))
	hud.title_label.text = "Player %d" % (int(party.get("turn", 0)) + 1)
	jukebox.play("music_fast")
	_show_play()


func _party_hint() -> String:
	if party["event"] == "party_comet":
		return "The ring shows where you will stop.\nSteer it onto the bullseye, then let go.\nBullseye 100, gems 10."
	return "Grab gems! A fall costs 3 seconds."


func _finish_turn(points: int) -> void:
	_set_state("over", "")
	if party.is_empty():
		return
	var player: int = party["turn"]
	party["scores"][player] += points
	party["turn"] = (player + 1) % int(party["players"])
	if party["turn"] == 0:
		party["round"] += 1
	if party["round"] < PARTY_ROUNDS:
		hud.show_turn("Player %d: %d points\nRound %d of %d" % [player + 1, points, int(party["round"]) + 1, PARTY_ROUNDS], party["scores"], party["turn"], _party_hint())
		return
	var best: int = party["scores"].max()
	var winner := "Player %d wins!" % (party["scores"].find(best) + 1) if party["scores"].count(best) == 1 else "It's a draw!"
	hud.show_turn(winner, party["scores"], -1, "")


func _load_level(level: Dictionary, world: int) -> void:
	if level_root != null:
		level_root.queue_free()
		for gem in get_tree().get_nodes_in_group("gems"):
			gem.remove_from_group("gems")
	level_root = Node3D.new()
	add_child(level_root)
	builder.begin(level_root, level["line"], level["rim"])
	builder.build(level)
	var look: Dictionary = Data.WORLDS[world]
	sky_material.set_shader_parameter("horizon", look["horizon"])
	sky_material.set_shader_parameter("haze", look["haze"])
	abyss_material.set_shader_parameter("tint", look["grid"])
	gems_total = level["gems"].size()
	gems_got = 0
	falls = 0
	clock = 0.0
	start_pos = Vector3(0, 0.6, 0)
	if not builder.track.samples.is_empty():
		start_pos = builder.track.place(Vector2(3, 0)).origin + Vector3(0, 0.6, 0)
	touch_id = -1
	stick = Vector2.ZERO
	_respawn()
	_set_state("play", "")


func _respawn() -> void:
	ball.place_at(start_pos)
	robot.rotation.y = 0.0
	builder.restore_crumbles()
	camera.global_position = start_pos + CAMERA_OFFSET
	cam_heading = 0.0
	cam_speed = 0.0
	cam_lift = 0.0
	last_velocity = Vector3.ZERO
	wings.hide()
	_find_place()
	landed = false
	# Start level: a thumb that is still down steers from where it is now.
	tilt = Vector2.ZERO
	stick = Vector2.ZERO
	touch_origin = touch_at
	keys_held = true
	if touch_id != -1:
		hud.set_stick(true, touch_origin, stick)


## A fall on a course starts it again from scratch, at once.
func _restart_course() -> void:
	clock = 0.0
	ghost.restart()
	gems_got = 0
	time_left = Data.COURSES[level_index]["time"]
	for gem in get_tree().get_nodes_in_group("gems"):
		gem.show()
	_respawn()
	_set_state("play", "")


func _find_place() -> void:
	if not builder.track.samples.is_empty():
		near = builder.track.nearest(ball.global_position)
	else:
		near = {"d": 0.0, "pos": Vector3.ZERO}


func _set_state(new_state: String, message: String) -> void:
	if state == "play" and new_state != "play":
		took = clock                                   # not again when the result screen comes up
	state = new_state
	ball.angular_damp = 0.4
	ball.linear_damp = 3.0 if new_state in ["finished", "over"] else 0.05
	state_timer = 0.0
	hud.message_label.text = message


# ---------------------------------------------------------------- progress

func _load_progress() -> void:
	var file := ConfigFile.new()
	file.load(SAVE_PATH)                               # a missing file just means a new player
	for i in Data.COURSES.size():
		stars.append(int(file.get_value("stars_v2", str(i), 0)))
		best_times.append(float(file.get_value("times_v2", str(i), 0.0)))
	unlocked = int(file.get_value("game", "unlocked", 0))
	best_rush = int(file.get_value("game", "rush_v2", 0))
	best_endless = int(file.get_value("game", "endless_v2", 0))
	muted = bool(file.get_value("game", "muted", false))
	ghost.shown = bool(file.get_value("game", "ghost", true))
	best_run = float(file.get_value("run", "time", 0.0))
	best_run_splits = file.get_value("run", "splits", [])


func _save_progress() -> void:
	var file := ConfigFile.new()
	for i in Data.COURSES.size():
		file.set_value("stars_v2", str(i), stars[i])
		file.set_value("times_v2", str(i), best_times[i])
	file.set_value("game", "unlocked", unlocked)
	file.set_value("game", "rush_v2", best_rush)
	file.set_value("game", "endless_v2", best_endless)
	file.set_value("game", "muted", muted)
	file.set_value("game", "ghost", ghost.shown)
	file.set_value("run", "time", best_run)
	file.set_value("run", "splits", best_run_splits)
	file.save(SAVE_PATH)


## Saves the time, stars and ghost of the course just cleared, and returns what the result screen says.
func _keep_course_result() -> Dictionary:
	var level: Dictionary = Data.COURSES[level_index]
	var all_gems := gems_got == gems_total
	var fast: bool = took <= level["par"]
	var earned := 1 + int(all_gems) + int(fast)
	var before: float = best_times[level_index]
	var record: bool = before == 0.0 or took < before
	ghost.finish(took, ball.global_position)
	if record:
		best_times[level_index] = took
	stars[level_index] = maxi(stars[level_index], earned)
	var has_next := level_index + 1 < Data.COURSES.size()
	if has_next:
		unlocked = maxi(unlocked, level_index + 1)
	_save_progress()
	var note := "   first time!"
	if before > 0.0:
		note = "   new best! %s" % Hud.gap_text(took - before) if record else "   best %s" % Hud.clock_text(before)
	return {"stars": earned, "has_next": has_next, "lines": [
		"Time %s%s" % [Hud.clock_text(took), note],
		"Gems %d of %d%s" % [gems_got, gems_total, "   star!" if all_gems else ""],
		"Beat %.0f s%s" % [level["par"], "   star!" if fast else " for a star"],
	]}


func _show_course_result() -> void:
	var result := _keep_course_result()
	hud.show_result("Course clear!" if result["has_next"] else "You beat them all!", result["lines"], result["stars"], result["has_next"])


## On to the next course of a full run, or its result after the last one.
func _advance_run() -> void:
	_keep_course_result()
	if level_index + 1 < Data.COURSES.size():
		play_course(level_index + 1)
		return
	_set_state("over", "")
	var total: float = run["time"]
	var record := best_run == 0.0 or total < best_run
	var note := "First full run!"
	if best_run > 0.0:
		note = "New best! %s" % Hud.gap_text(total - best_run) if record else "Best %s" % Hud.clock_text(best_run)
	if record:
		best_run = total
		best_run_splits = run["splits"].duplicate()
		_save_progress()
	hud.show_result("Full run done!", ["Time %s" % Hud.clock_text(total), note, "%d falls" % run["falls"]], -1, false)


func _show_rush_result() -> void:
	if not party.is_empty():
		_finish_turn(gems_got)
		return
	var record := gems_got > best_rush
	best_rush = maxi(best_rush, gems_got)
	_save_progress()
	hud.show_result("Time's up!", ["%d gems" % gems_got, "New best!" if record else "Best %d" % best_rush], -1, false)


func _show_endless_result() -> void:
	var score := endless_score()
	var record := score > best_endless
	best_endless = maxi(best_endless, score)
	_save_progress()
	hud.show_result("Run over", ["%d m" % score, "%d gems, worth 5 m each" % gems_got, "New best!" if record else "Best %d m" % best_endless], -1, false)


# ---------------------------------------------------------------- things the ball touches

func _on_gem_touched(gem: Area3D, body: Node3D) -> void:
	if body != ball or ball.placing or state != "play" or mode == "title" or gem.is_queued_for_deletion() or not gem.visible:
		return
	gems_got += 1
	sounds["pickup"].pitch_scale = 1.0 + 0.06 * (gems_got % 12)
	sounds["pickup"].play()
	if mode == "course":
		gem.hide()                                     # comes back if the course restarts
	else:
		gem.queue_free()
	if mode == "rush":
		_drop_rush_gem.call_deferred()


func _on_goal_touched(body: Node3D) -> void:
	if body == ball and not ball.placing and state == "play" and mode == "course":
		sounds["goal"].play()
		_set_state("finished", "Goal!")
		if ghost.time > 0.0:
			hud.show_gap(took - ghost.time)
		if not run.is_empty():
			run["splits"].append(run["time"])
			if best_run_splits.size() > level_index:       # compare the whole run, not just this course
				hud.show_gap(float(run["time"]) - float(best_run_splits[level_index]))


func _on_pad_touched(body: Node3D, velocity: Vector3, is_shot: bool) -> void:
	if body != ball or ball.placing or state != "play":
		return
	ball.linear_velocity = velocity
	sounds["jump" if is_shot else "boost"].play()


func _on_ball_hit(body: Node) -> void:
	if state != "play" or ball.placing:
		return
	if body.is_in_group("bumpers"):
		var away: Vector3 = ball.global_position - (body as Node3D).global_position
		away.y = 0.0
		away = away.normalized()
		var velocity := ball.linear_velocity
		velocity -= away * velocity.dot(away)
		ball.linear_velocity = velocity + away * BUMPER_KICK
		sounds["bumper"].play()
		_thump(0.5)
		var tween := body.create_tween()
		tween.tween_property(body.get_child(1), "scale", Vector3(1.25, 1.1, 1.25), 0.05)
		tween.tween_property(body.get_child(1), "scale", Vector3.ONE, 0.25)
	elif body.is_in_group("crumbles"):
		if builder.crumble(body as StaticBody3D):
			sounds["crumble"].play()


func _drop_rush_gem() -> void:
	var dish: Dictionary = Data.RUSH["dishes"][0]
	for attempt in 30:
		var flat := Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf()) * 11.0
		var point := Vector3(flat.x, 0.9 + float(dish["depth"]) * flat.length_squared() / pow(dish["radius"], 2), flat.y)
		var clear := point.distance_to(ball.global_position) > 4.0
		for post in Data.RUSH["posts"]:
			clear = clear and flat.distance_to(post) > 1.8
		for gem in get_tree().get_nodes_in_group("gems"):
			clear = clear and point.distance_to(gem.position) > 2.0
		if clear or attempt == 29:
			builder.add_gem(point)
			return


## A knock you can see and, on phones that allow it, feel.
func _thump(strength: float) -> void:
	shake = maxf(shake, strength)
	Input.vibrate_handheld(roundi(20 + 40 * strength))


# ---------------------------------------------------------------- endless mode

func endless_score() -> int:
	return roundi(farthest) + gems_got * 5


func _build_next_piece() -> void:
	var track := builder.track
	var from := track.length()
	var hard := clampf(from / 700.0, 0.0, 1.0)         # 0 at the start, 1 from 700 m
	var side := 1.0 if rng.randf() < 0.5 else -1.0
	if absf(track.heading()) > deg_to_rad(50.0):       # keep heading roughly away from the start
		side = -signf(track.heading())
	var kinds := ["turn", "turn", "dip", "waves", "pipe"]
	if from > 100.0:
		kinds.append_array(["needle", "ridge", "kick", "kick"])
	var segments: Array
	match kinds[rng.randi_range(0, kinds.size() - 1)]:
		"turn":
			segments = [{"len": 20.0, "turn": side * rng.randf_range(35.0, 55.0 + 20.0 * hard), "bank": 12.0, "curl": 35.0 - 25.0 * hard, "width": 6.0 - hard, "rise": -1.5}, {"len": 6.0, "curl": 0.0}]
		"dip":
			segments = [{"len": 14.0, "rise": -5.0, "width": 6.0 - hard, "curl": 0.0}, {"len": 12.0, "rise": 2.5}, {"len": 6.0}]
		"waves":
			segments = [{"len": 24.0, "wave": Vector2(0.8 + 0.8 * hard, 3), "width": 6.0 - hard, "curl": 0.0, "rise": -1.0}]
		"pipe":
			segments = [{"len": 18.0, "turn": side * 45.0, "curl": 70.0, "width": 8.0, "rise": -2.0}, {"len": 18.0, "turn": -side * 45.0}, {"len": 6.0, "curl": 0.0, "width": 6.0}]
		"needle":
			segments = [{"len": 6.0, "width": 2.6 - hard, "curl": 0.0}, {"len": 10.0}, {"len": 6.0, "width": 6.0}]
		"ridge":
			segments = [{"len": 6.0, "curl": -20.0 - 12.0 * hard, "width": 5.5}, {"len": 12.0, "turn": side * 15.0}, {"len": 6.0, "curl": 0.0, "width": 6.0}]
		"kick":
			segments = [{"len": 16.0, "rise": -6.0, "curl": 0.0, "width": 6.0}, {"len": 7.0, "rise": 1.7, "ease": "in"},
				{"len": 4.0 + 2.0 * hard, "rise": -2.5, "gap": true}, {"len": 18.0, "width": 8.0, "curl": 30.0}, {"len": 5.0, "curl": 0.0, "width": 6.0}]
	var nodes := builder.add_track(segments)
	var first: float = from + segments[0]["len"] * 0.6
	nodes.append(builder.add_gem(builder.gem_spot(Vector2(first, rng.randf_range(-1.0, 1.0)))))
	nodes.append(builder.add_gem(builder.gem_spot(Vector2(track.length() - 3.0, rng.randf_range(-1.8, 1.8)))))
	pieces.append({"end": track.length(), "nodes": nodes})


func _update_endless(delta: float) -> void:
	var here: float = near["d"]
	farthest = maxf(farthest, here)
	var speed := clampf(5.0 + farthest * 0.011, 5.0, 20.0)
	wall_d = maxf(wall_d + speed * delta, here - 32.0)
	var track := builder.track
	var sample: Dictionary = track.samples[track.index_at(wall_d)]
	wall.position = sample["pos"] - sample["ahead"] * maxf(0.0, float(sample["d"]) - wall_d)
	wall.rotation.y = -float(sample["heading"])
	if track.length() < here + 90.0:                   # at most one a frame, to keep it smooth
		_build_next_piece()
	while pieces.size() > 1 and pieces[0]["end"] < wall_d - 4.0:
		var old: Dictionary = pieces.pop_front()
		for node in old["nodes"]:
			if is_instance_valid(node):                # collected gems are already gone
				node.queue_free()
		track.forget_before(old["end"])
	if wall_d > here - 0.5:
		sounds["fall"].play()
		_set_state("finished", "Caught!")


# ---------------------------------------------------------------- comet drop

func _in_flight() -> bool:
	return mode == "comet" and state == "play" and not landed and near["d"] > builder.track.length() - 1.0


## Gliding: the stick sets the speed, and letting go brings the ball back to a straight, steady glide.
func _flight_pull(velocity: Vector3, push: Vector3) -> Vector3:
	var wanted := Vector3(push.x * FLIGHT_REACH.x + wind, 0, push.z * FLIGHT_REACH.y - FLIGHT_SPEED)
	var pull := (wanted - velocity) * 2.0
	pull.y = -FLIGHT_GRAVITY if velocity.y > -FLIGHT_SINK else (-FLIGHT_SINK - velocity.y) * 5.0
	return pull


## Where the ball will come to rest on the target's level if the stick is let go now.
func landing_spot() -> Vector3:
	const STEP := 0.05
	var at := ball.global_position
	var velocity := ball.linear_velocity
	for i in 200:
		velocity += (_flight_pull(velocity, Vector3.ZERO) - velocity * 0.15) * STEP
		at += velocity * STEP
		if at.y < target.position.y + BALL_RADIUS:
			break
	# On touching down, two sevenths of the speed goes into making the ball spin.
	at += Vector3(velocity.x, 0, velocity.z) * (5.0 / 7.0) / TARGET_GRIP
	at.y = target.position.y + 0.3
	return at


func _update_comet() -> void:
	wings.visible = _in_flight()
	marker.visible = _in_flight()
	if marker.visible:
		marker.position = landing_spot()
		marker.scale = Vector3.ONE * maxf(1.0, marker.position.distance_to(camera.global_position) / 28.0)   # easy to see from afar
		var off := marker.position.distance_to(target.position)
		marker_material.albedo_color = Color.WHITE if off < TARGET_RINGS[0][0] else Color("ff5b2e")
	if not landed:
		if _in_flight() and ball.get_contact_count() > 0 and ball.global_position.y < target.position.y + 2.0:
			landed = true
			state_timer = 0.0
			ball.linear_damp = TARGET_GRIP             # the target is grippy
			ball.angular_damp = 4.0
			sounds["bumper"].play()
			_thump(1.0)
	elif state_timer > 4.0 or (state_timer > 0.5 and ball.linear_velocity.length() < 0.5):
		comet_score = comet_points() + gems_got * 10
		sounds["goal" if comet_points() > 0 else "timeout"].play()
		_set_state("finished", "%d!" % comet_score)


func comet_points() -> int:
	var off := Vector2(ball.global_position.x - target.position.x, ball.global_position.z - target.position.z).length()
	var points := 0
	for ring in TARGET_RINGS:
		if off <= ring[0]:
			points = ring[2]
	return points


# ---------------------------------------------------------------- world and sound

func _build_world() -> void:
	sky_material = ShaderMaterial.new()
	sky_material.shader = load("res://sky.gdshader") as Shader
	var sky := Sky.new()
	sky.sky_material = sky_material
	sky.process_mode = Sky.PROCESS_MODE_QUALITY        # reflections are baked once, not per frame
	var env := Environment.new()
	environment = env
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("5a5fb0")
	env.ambient_light_energy = 0.5
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.glow_enabled = true
	env.glow_intensity = 0.8
	env.glow_strength = 1.0
	env.glow_bloom = 0.05
	env.glow_hdr_threshold = 0.55
	env.glow_hdr_scale = 0.45
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	var world := WorldEnvironment.new()
	world.environment = env
	add_child(world)

	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-65, 25, 0)
	light.light_color = Color("a9b4ff")
	light.light_energy = 0.6
	add_child(light)

	abyss_material = ShaderMaterial.new()
	abyss_material.shader = load("res://abyss.gdshader") as Shader
	var abyss_mesh := PlaneMesh.new()
	abyss_mesh.size = Vector2(500, 500)
	abyss_mesh.material = abyss_material
	abyss = MeshInstance3D.new()
	abyss.mesh = abyss_mesh
	add_child(abyss)

	camera = Camera3D.new()
	camera.fov = 75.0
	add_child(camera)

	# The ball: clear glass with glowing seams, so you can see it roll.
	ball = Ball.new()
	ball.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON
	ball.gravity_scale = 0.0          # gravity is applied by hand so it can be tilted
	ball.continuous_cd = true
	ball.can_sleep = false
	ball.contact_monitor = true
	ball.max_contacts_reported = 6
	ball.angular_damp = 0.4
	ball.body_entered.connect(_on_ball_hit)
	var ball_physics := PhysicsMaterial.new()
	ball_physics.friction = 1.0
	ball_physics.bounce = 0.25
	ball.physics_material_override = ball_physics
	var ball_shape := SphereShape3D.new()
	ball_shape.radius = BALL_RADIUS
	var ball_collider := CollisionShape3D.new()
	ball_collider.shape = ball_shape
	ball.add_child(ball_collider)
	var glass := StandardMaterial3D.new()
	glass.albedo_texture = Builder.texture("ball.png")
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	glass.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	glass.emission_enabled = true
	glass.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
	glass.emission = Color.WHITE
	glass.emission_texture = Builder.texture("ball_glow.png")
	glass.roughness = 0.15
	glass.clearcoat_enabled = true
	var ball_mesh := SphereMesh.new()
	ball_mesh.radius = BALL_RADIUS
	ball_mesh.height = BALL_RADIUS * 2.0
	ball_mesh.material = glass
	var ball_visual := MeshInstance3D.new()
	ball_visual.mesh = ball_mesh
	ball.add_child(ball_visual)
	add_child(ball)

	wings = Node3D.new()                    # Zip's glider, for Comet Drop
	for side in [-1.0, 1.0]:
		var wing_mesh := PrismMesh.new()
		wing_mesh.left_to_right = 0.5 - side * 0.5
		wing_mesh.size = Vector3(1.7, 1.0, 0.06)
		wing_mesh.material = Builder.glow_material(Color("5dff7a"))
		var wing := MeshInstance3D.new()
		wing.mesh = wing_mesh
		wing.position = Vector3(side * 1.4, 0.1, 0.1)
		wing.rotation.x = -PI * 0.5
		wings.add_child(wing)
	add_child(wings)
	wings.hide()

	robot = (load("res://assets/robot.glb") as PackedScene).instantiate()
	add_child(robot)
	for part in ["LegL", "LegR", "ArmL", "ArmR"]:
		robot_parts[part] = robot.find_child(part, true, false)
	for mesh in robot.find_children("*", "MeshInstance3D", true, false):
		mesh.layers = 2


func _build_sounds() -> void:
	for sound_name in ["pickup", "fall", "bumper", "goal", "timeout", "boost", "jump", "crumble", "click", "roll"]:
		var stream := load("res://assets/%s.wav" % sound_name) as AudioStreamWAV
		if sound_name == "roll":
			stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
			stream.loop_begin = 0
			stream.loop_end = roundi(stream.get_length() * stream.mix_rate)
		var player := AudioStreamPlayer.new()
		player.stream = stream
		add_child(player)
		sounds[sound_name] = player
	jukebox = Jukebox.new()
	add_child(jukebox)
	sounds["click"].process_mode = Node.PROCESS_MODE_ALWAYS
	sounds["roll"].volume_db = -80.0


# ---------------------------------------------------------------- input

func _input(event: InputEvent) -> void:
	if not jukebox.unlocked and (event is InputEventScreenTouch or event is InputEventKey) and event.pressed:
		jukebox.unlock()
		sounds["roll"].play()
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE and hud.screen == null:
		_on_menu("pause", 0)
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_R and hud.screen == null:
		_retry()
	if event is InputEventScreenTouch and event.pressed:
		# Buttons only notice the first finger, so these two are checked here: a thumb may be on the stick.
		if hud.over_button(hud.retry_button, event.position):
			_on_menu("again", 0)
		elif touch_id != -1 and hud.over_button(hud.pause_button, event.position):
			_on_menu("pause", 0)
	if event is InputEventScreenTouch:
		if event.pressed and touch_id == -1 and not hud.blocks(event.position):
			touch_id = event.index
			touch_origin = event.position
			touch_at = event.position
			stick = Vector2.ZERO
			hud.set_stick(true, touch_origin, stick)
		elif not event.pressed and event.index == touch_id:
			touch_id = -1
			stick = Vector2.ZERO
			hud.set_stick(false, touch_origin, stick)
	elif event is InputEventScreenDrag and event.index == touch_id:
		touch_at = event.position
		stick = ((event.position - touch_origin) / STICK_RADIUS).limit_length(1.0)
		hud.set_stick(true, touch_origin, stick)


func _read_keys() -> Vector2:
	var keys := Vector2.ZERO
	keys.x = float(Input.is_key_pressed(KEY_RIGHT) or Input.is_key_pressed(KEY_D)) - float(Input.is_key_pressed(KEY_LEFT) or Input.is_key_pressed(KEY_A))
	keys.y = float(Input.is_key_pressed(KEY_DOWN) or Input.is_key_pressed(KEY_S)) - float(Input.is_key_pressed(KEY_UP) or Input.is_key_pressed(KEY_W))
	if keys == Vector2.ZERO:
		keys_held = false
	return Vector2.ZERO if keys_held else keys.limit_length(1.0)


# ---------------------------------------------------------------- simulation

func _physics_process(delta: float) -> void:
	clock += delta
	builder.animate(clock)
	var wanted := stick if touch_id != -1 else _read_keys()
	if state != "play" or mode == "title":
		wanted = Vector2.ZERO
	tilt = tilt.lerp(wanted, clampf(delta * 8.0, 0.0, 1.0))
	_find_place()
	if mode == "course" and not run.is_empty() and state in ["play", "fell", "timeout"]:
		run["time"] += delta
	if mode == "course" and state == "play" and not ball.placing:
		var gap := ghost.record(ball.global_position, clock, near["d"] / builder.track.length())
		if not is_nan(gap):
			hud.show_gap(gap)
	var speed := ball.linear_velocity
	if mode != "title" and not ball.placing:
		var knock := (speed - last_velocity).length()
		if knock > 9.0 and ball.get_contact_count() > 0 and state == "play":
			_thump(clampf(knock / 30.0, 0.2, 0.8))
	last_velocity = speed
	_turn_camera(delta)
	# The stick is read from where the camera looks: up is always away from you.
	var push := Vector3(tilt.x, 0, tilt.y).rotated(Vector3.UP, -cam_heading)
	var force := (push * TILT_STRENGTH + Vector3.DOWN) * GRAVITY
	if _in_flight():
		force = _flight_pull(ball.linear_velocity, push)
	if state != "finished" and state != "over":   # the ball floats to a stop behind the result screen
		ball.apply_central_force(force * ball.mass)
	if mode == "endless" and state == "play" and not ball.placing:
		_update_endless(delta)


## The camera swings round behind the way the ball is going; the faster, the quicker.
func _turn_camera(delta: float) -> void:
	var flat := Vector2(ball.linear_velocity.x, ball.linear_velocity.z)
	if flat.length() < 1.5 or mode in ["comet", "rush"] or state != "play":
		return                                         # in open arenas a steady camera is easier
	var off := angle_difference(cam_heading, atan2(flat.x, -flat.y))
	var eagerness := clampf(flat.length() / 9.0, 0.0, 1.0)
	if absf(off) > 2.2:
		eagerness *= 0.25                              # rolling back towards you: don't spin round at once
	cam_heading += clampf(off * 4.0, -CAMERA_TURN, CAMERA_TURN) * eagerness * delta


func _process(delta: float) -> void:
	state_timer += delta
	if mode != "title":
		_update_rules(delta)
	_animate_robot(delta)
	var rolling := ball.linear_velocity.length() if state == "play" and ball.get_contact_count() > 0 else 0.0
	var loudness := clampf(rolling / 14.0, 0.0, 1.0)
	sounds["roll"].volume_db = lerpf(sounds["roll"].volume_db, linear_to_db(maxf(loudness * 0.8, 0.0001)), clampf(delta * 12.0, 0.0, 1.0))
	sounds["roll"].pitch_scale = 0.7 + loudness * 0.8
	for gem in get_tree().get_nodes_in_group("gems"):
		gem.rotate_y(delta * 2.5)
	_move_camera(delta)
	# The ball is drawn a little behind the physics clock, so its ghost has to be too.
	ghost.show_at(clock - (1.0 - Engine.get_physics_interpolation_fraction()) / Engine.physics_ticks_per_second if state == "play" else took, _ball_seen())


func _update_rules(delta: float) -> void:
	if ball.placing:
		return
	if state == "play":
		if mode == "comet":
			_update_comet()
		elif mode == "course":
			time_left = maxf(float(Data.COURSES[level_index]["time"]) - clock, 0.0)
		elif mode != "endless":
			time_left = maxf(time_left - delta, 0.0)
		if ball.global_position.y < _floor_below() - FALL_DEPTH:
			falls += 1
			if not run.is_empty():
				run["falls"] += 1
			sounds["fall"].play()
			_set_state("fell", "Fell off!")
		elif mode in ["course", "rush"] and time_left == 0.0:
			sounds["timeout"].play()
			_set_state("timeout", "Time's up!")
	elif state == "fell" and state_timer > (0.45 if mode == "course" else 0.8):
		if mode == "course":
			_restart_course()
		elif mode == "comet":
			_finish_turn(gems_got * 10)
		elif mode == "endless":
			_set_state("over", "")
			_show_endless_result()
		else:
			time_left = maxf(time_left - 3.0, 0.1)
			_respawn()
			_set_state("play", "")
	elif state == "timeout" and state_timer > 1.5:
		if not run.is_empty():
			_restart_course()                          # the full run's clock keeps going
			return
		_set_state("over", "")
		if mode == "rush":
			_show_rush_result()
		else:
			hud.show_result("Out of time", ["Gems %d of %d" % [gems_got, gems_total]], 0, false)
	elif state == "finished" and state_timer > 1.0 and not run.is_empty():
		_advance_run()
		return
	elif state == "finished" and state_timer > 1.5 and mode == "comet":
		_finish_turn(comet_score)
	elif state == "finished" and state_timer > 1.5:
		_set_state("over", "")
		if mode == "endless":
			_show_endless_result()
		else:
			_show_course_result()

	hud.speed_label.text = "%d km/h" % roundi(ball.linear_velocity.length() * 3.6)
	if mode == "comet":
		hud.time_label.text = "Wind %s" % ("none" if wind == 0.0 else ("%d >>" if wind > 0.0 else "<< %d") % absi(int(wind)))
		hud.gem_label.text = "%d gems" % gems_got
	elif mode == "endless":
		hud.time_label.text = "%d m" % endless_score()
		hud.gem_label.text = "%d gems" % gems_got
	elif mode == "rush":
		hud.time_label.text = "%04.1f" % time_left
		hud.gem_label.text = "%d gems" % gems_got
	else:
		var shown: float = clock if state == "play" else took
		hud.time_label.text = Hud.clock_text(shown if run.is_empty() else float(run["time"]))
		if state == "play" and time_left < 10.0:
			hud.show_hurry(ceili(time_left))
		hud.gem_label.text = "%d / %d" % [gems_got, gems_total]


func _floor_below() -> float:
	if _in_flight() or landed:
		return target.position.y
	var floor_y: float = near["pos"].y
	return floor_y


## Where the ball is drawn this frame, which can be between two physics steps.
func _ball_seen() -> Vector3:
	var seen := ball.get_global_transform_interpolated().origin
	# Just after a respawn the in-between position still belongs to the old place.
	return ball.global_position if ball.placing or seen.distance_to(ball.global_position) > 3.0 else seen


## How much higher the camera must be so that no floor behind the ball gets in the way.
func _lift_over_hills(at: Vector3, offset: Vector3) -> float:
	var track := builder.track
	if track.samples.is_empty() or at.distance_to(near["pos"]) > 5.0:
		return 0.0
	var lift := 0.0
	var d: float = near["d"]
	var i := track.index_at(d)
	while i >= 0 and d - float(track.samples[i]["d"]) < offset.z + 3.0:   # the camera lags behind when it is fast
		var back := Vector2(at.x - track.points[i].x, at.z - track.points[i].z).length()
		if back > 1.2 and not track.samples[i]["gap"]:
			var slope := (track.points[i].y + 0.9 - at.y) / back
			lift = maxf(lift, slope * offset.z - offset.y)
		i -= 1
	return minf(lift, 8.0)


## The camera trails the ball, drops back and widens with speed, and rolls with the tilt.
func _move_camera(delta: float) -> void:
	var at := _ball_seen()
	abyss.position = Vector3(at.x, lerpf(abyss.position.y, near["pos"].y - 22.0, clampf(delta * 2.0, 0.0, 1.0)), at.z)
	if mode == "title":
		var angle := clock * 0.35
		camera.fov = 75.0
		camera.global_position = at + Vector3(sin(angle) * 2.6, 1.0, -cos(angle) * 2.6)
		camera.look_at(at + Vector3(0, -0.35, 0))
		return
	at.y = maxf(at.y, _floor_below() - FALL_DEPTH)
	cam_speed = lerpf(cam_speed, ball.linear_velocity.length(), clampf(delta * 4.0, 0.0, 1.0))
	camera.fov = 70.0 + minf(cam_speed, 32.0) * 0.45
	var turn := Basis(Vector3.UP, -cam_heading)
	var offset := CAMERA_OFFSET
	if _in_flight():
		offset = Vector3(0, 4.6, 7.4)                  # high enough to see the target
	cam_lift = lerpf(cam_lift, _lift_over_hills(at, offset), 1.0 - exp(-delta * 12.0))
	offset.y += cam_lift
	camera.global_position = camera.global_position.lerp(at + turn * offset, 1.0 - exp(-delta * 14.0))
	camera.look_at(at)
	camera.rotate_object_local(Vector3(1, 0, 0), -CAMERA_DIP)
	camera.rotate_object_local(Vector3(0, 0, 1), tilt.x * 0.26)
	camera.rotate_object_local(Vector3(1, 0, 0), -tilt.y * 0.04)
	shake = maxf(0.0, shake - delta * 2.5)
	camera.h_offset = sin(clock * 71.0) * shake * 0.25
	camera.v_offset = sin(clock * 93.0) * shake * 0.25
	wings.global_position = _ball_seen()
	wings.rotation = Vector3(tilt.y * 0.4, 0, -tilt.x * 0.6)


## Zip stays upright inside the ball, turns to face the way it rolls and runs to keep up.
func _animate_robot(delta: float) -> void:
	RenderingServer.global_shader_parameter_set("ball_position", _ball_seen())     # its light and shadow on the floor
	robot.global_position = _ball_seen()
	var flat := Vector3(ball.linear_velocity.x, 0, ball.linear_velocity.z)
	var speed := flat.length()
	var swing := 0.0
	var arm_lift := 0.0
	if mode == "title":
		arm_lift = 2.7 + sin(clock * 7.0) * 0.35           # wave
	elif state == "fell" or (mode != "comet" and ball.global_position.y < _floor_below() - 2.5):
		stride += delta * 26.0                            # panic
		swing = 0.9
		arm_lift = 2.6
	elif mode == "course" and state in ["finished", "over"]:
		stride += delta * 11.0                            # dance
		swing = 0.35
		arm_lift = 2.8
		robot.rotate_y(delta * 6.0)
		robot.global_position.y += absf(sin(stride)) * 0.04
	else:
		stride += delta * minf(speed * 2.6, 24.0)
		swing = clampf(speed * 0.22, 0.0, 0.95)
		if ball.get_contact_count() == 0:
			arm_lift = 1.5                                 # airborne
		if speed > 0.4:
			robot.rotation.y = lerp_angle(robot.rotation.y, atan2(-flat.x, -flat.z), clampf(delta * 10.0, 0.0, 1.0))
		robot.global_position.y += absf(cos(stride)) * 0.02 * swing
	robot_parts["LegL"].rotation.x = sin(stride) * swing
	robot_parts["LegR"].rotation.x = -sin(stride) * swing
	robot_parts["ArmL"].rotation.x = arm_lift - sin(stride) * swing if mode != "title" else 0.0
	robot_parts["ArmR"].rotation.x = arm_lift + sin(stride) * swing
