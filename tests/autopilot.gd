extends SceneTree
## Plays the whole game with the same stick input a player has, and fails if something can't be done:
## a fall with a finger held down, every course, the ghost and Retry, a full run, every shortcut pad, Gem Rush, a two-player Comet Drop, Endless.
## Run: godot --headless --path . --fixed-fps 60 --script res://tests/autopilot.gd

const MAX_FRAMES := 60 * 1800
const SPEEDS := [11.0, 9.0, 12.0, 13.0, 9.0, 6.0, 8.0, 8.0, 3.6, 8.0, 7.0, 9.0]
const TRIES := [1.0, 0.8, 1.2, 0.65, 1.1, 0.9, 1.35, 0.55]     # speed changes after each fall

var game
var phase := "fall"            # fall, courses, shots, rush, comet, endless
var frames := 0
var falls := 0
var last_state := "play"
var problems: Array = []
var waiting := 0               # frames spent on the result screen
var settling := 0              # frames left in which the ball must rest at the start
var fall_step := 0
var ghost_step := 0
var run_course := -1
var shot_index := -1
var shot_frames := 0
var runs: Array = []
var comet_games := 0
var rushes := 0
var turns: Array = [[], []]    # Comet Drop scores of the careful and the clumsy player
var looks: Array = []
var thumb := Vector2.ZERO
var promised := Vector3.ZERO
var marker_error := 0.0


func _initialize() -> void:
	for i in SPEEDS.size():
		var tune := AudioStreamOggVorbis.load_from_file("res://music/%02d.ogg" % (i + 1))
		if tune == null or tune.get_length() < 40.0:
			_problem("course %d has no music" % (i + 1))
	game = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(game)


## Menu presses arrive outside the physics step in the real game, so they do here too.
func _process(_delta: float) -> bool:
	if phase == "courses" and game.state == "over":
		waiting += 1
		if waiting == 150:
			_next_course("next")
	return false


func _next_course(how: String) -> void:
	waiting = 0
	falls = 0
	if game.level_index == SPEEDS.size() - 1:
		phase = "ghost"
		game.play_course(0)
		return
	if how == "next":
		game.hud.chosen.emit("next", 0)
	else:
		game.play_course(game.level_index + 1)
	settling = 45


func _problem(text: String) -> void:
	problems.append(text)
	print("PROBLEM: " + text)


func _physics_process(_delta: float) -> bool:
	frames += 1
	if frames == 3:
		game.play_course(0)
	if frames < 5:
		return false
	if frames > MAX_FRAMES:
		_problem("ran out of time in phase %s, course %d, at %s" % [phase, game.level_index + 1, game.near["d"]])
		return _finish()
	if settling > 0:
		settling -= 1
		last_state = "play"
		var off: Vector3 = game.ball.global_position - game.start_pos
		if game.state != "play" or Vector2(off.x, off.z).length() > 0.3 or absf(off.y) > 1.0:
			_problem("bad start on course %d: %s, off by %s" % [game.level_index + 1, game.state, off])
			settling = 0
		return false
	match phase:
		"fall": _fall()
		"courses": _course()
		"ghost": _ghost()
		"run": _run()
		"shots": _shots()
		"rush": _rush()
		"comet": _comet()
		"endless": return _endless()
	return false


func _finish() -> bool:
	print("AUTOPILOT PASS" if problems.is_empty() else "AUTOPILOT FAIL: %d problems" % problems.size())
	quit(0 if problems.is_empty() else 1)
	return true


# ---------------------------------------------------------------- steering

func _finger(kind: String, at: Vector2) -> void:
	var event: InputEvent
	if kind == "drag":
		event = InputEventScreenDrag.new()
	else:
		event = InputEventScreenTouch.new()
		event.pressed = kind == "down"
	event.index = 0
	event.position = at
	game._input(event)


## Tilts so that the ball takes on the wanted ground speed.
func _push(want: Vector3, strength := 18.0) -> void:
	var miss: Vector3 = want - game.ball.linear_velocity
	miss.y = 0.0
	var stick := (miss * 4.0 / strength).rotated(Vector3.UP, game.cam_heading)
	game.touch_id = 0
	game.stick = Vector2(stick.x, stick.z).limit_length(1.0)


func _follow(speed: float) -> void:
	var track = game.builder.track
	var d: float = game.near["d"]
	var p: Vector3 = game.ball.global_position
	var flat := Vector2(game.ball.linear_velocity.x, game.ball.linear_velocity.z).length()
	var lane := 0.0
	# Don't brake for a jump.
	if game.mode == "endless" or (game.mode == "course" and game.Data.COURSES[game.level_index].has("boosts")):
		for ahead in [0.0, 5.0, 10.0]:
			if track.samples[track.index_at(d + ahead)]["gap"]:
				speed = maxf(speed, 21.0)
	if game.mode == "course":
		for dish in game.Data.COURSES[game.level_index].get("dishes", []):
			if absf(d + 2.0 - dish["at"]) < dish["hole"] + 6.0:
				lane = dish["hole"] + 3.4
		for slide in game.builder.movers:
			var ahead: float = slide["d"] - d
			if ahead > -1.0 and ahead < 9.0:
				var then: float = game.clock + maxf(ahead, 0.0) / maxf(flat, 2.0)
				lane = 2.6 * signf(cos((then / slide["period"] + slide["phase"]) * TAU))
	var aim: Vector3 = track.place(Vector2(minf(d + 2.2 + flat * 0.22, track.length()), lane)).origin
	var way := aim - p
	way.y = 0.0
	_push(way.normalized() * speed)


# ---------------------------------------------------------------- phases

func _fall() -> void:
	if fall_step == 0:
		_finger("down", Vector2(360, 900))
		_finger("drag", Vector2(470, 900))
		fall_step = 1
	elif fall_step == 1 and game.state == "fell":
		fall_step = 2
	elif fall_step == 2 and game.state == "play" and not game.ball.placing:
		settling = 45                                  # the finger is still down
		fall_step = 3
	elif fall_step == 3:
		_finger("up", Vector2(470, 900))
		print("respawn with a finger held down: ok")
		phase = "courses"


func _course() -> void:
	if game.state != last_state:
		last_state = game.state
		if last_state == "over":
			print("cleared course %d in %.1fs after %d falls, %d of %d gems" % [game.level_index + 1, game.took, falls, game.gems_got, game.gems_total])
		elif last_state == "fell" or last_state == "timeout":
			falls += 1
			print("%s on course %d at %.0f, speed %.1f, clock %.1f" % ["fell on" if last_state == "fell" else "timeout, fell on", game.level_index + 1, game.near["d"], game.cam_speed, game.clock])
			if falls >= TRIES.size() or last_state == "timeout":
				_problem("course %d not cleared" % (game.level_index + 1))
				_next_course("skip")
				return
	if game.state == "play":
		_follow(SPEEDS[game.level_index] * TRIES[falls])


## The best run of course 1 must play back, and Retry must start the try over with another finger held down.
func _ghost() -> void:
	ghost_step += 1
	var ghost = game.ghost
	_follow(SPEEDS[0])
	if ghost_step == 1:
		for i in SPEEDS.size():
			ghost.open(i, game.Data.COURSES[i])
			if ghost.time <= 0.0 or ghost.splits.size() != 3 or absf(ghost.path.size() / 20.0 - ghost.time) > 0.15:
				_problem("course %d has no good ghost: %s s, %s, %d places" % [i + 1, ghost.time, ghost.splits, ghost.path.size()])
			elif absf(ghost.time - game.best_times[i]) > 0.001:
				_problem("the ghost of course %d is not the best run" % (i + 1))
		game.play_course(0)
	elif ghost_step == 100:
		if not ghost.visible or ghost.global_position.distance_to(ghost.path[0]) < 1.0:
			_problem("the ghost does not move")
		if absf(game.clock - 100.0 / 60.0) > 0.1:
			_problem("the clock is off: %.2f after 100 steps" % game.clock)
		var event := InputEventScreenTouch.new()
		event.index = 1
		event.pressed = true
		event.position = game.hud.retry_button.get_global_rect().get_center()
		game._input(event)
	elif ghost_step == 104:
		if game.clock > 0.1 or game.state != "play" or game.ball.global_position.distance_to(game.start_pos) > 0.5:
			_problem("Retry did not start over: %.2f s, %s" % [game.clock, game.state])
		print("ghosts and retry: checked")
		phase = "run"
		last_state = "play"
		game.hud.chosen.emit("run", 0)


func _run() -> void:
	if game.level_index != run_course:
		run_course = game.level_index
		falls = 0
		last_state = "play"
	if game.state != last_state:
		last_state = game.state
		if last_state in ["fell", "timeout"]:
			falls += 1
			if falls > 20:
				_problem("the full run got stuck on course %d" % (run_course + 1))
				phase = "shots"
				game.play_course(0)
				return
	if game.state == "over":
		var splits: Array = game.run["splits"]
		print("full run: %.2f s, %d falls" % [game.run["time"], game.run["falls"]])
		if splits.size() != SPEEDS.size() or absf(splits[-1] - game.best_run) > 0.001 or splits[0] < 3.0:
			_problem("the full run was not timed right: %s, best %s" % [splits, game.best_run])
		phase = "shots"
		game.hud.chosen.emit("course", 0)
	elif game.state == "play":
		_follow(SPEEDS[game.level_index] * TRIES[falls % TRIES.size()])


## Puts the ball on each gold pad and checks that it comes down where it should.
func _shots() -> void:
	var shots: Array = game.builder.shots
	if shot_index >= 0 and shot_index < shots.size():
		shot_frames += 1
		var shot: Dictionary = shots[shot_index]
		game.touch_id = 0
		game.stick = Vector2.ZERO
		if shot_frames == 1:
			game.ball.place_at(shot["from"] + Vector3(0, 0.6, 0))
			return
		if shot_frames < 30 or (game.ball.get_contact_count() == 0 and shot_frames < 240):
			return
		var miss: float = game.ball.global_position.distance_to(shot["to"])
		if game.ball.get_contact_count() == 0:
			print("  no floor there: now at %s, mark %s" % [game.ball.global_position, shot["to"]])
		print("shot on course %d lands %.1f from its mark" % [game.level_index + 1, miss])
		if miss > 3.0:
			_problem("shot on course %d misses by %.1f" % [game.level_index + 1, miss])
	shot_index += 1
	shot_frames = 0
	if shot_index >= shots.size():
		shot_index = -1
		if game.level_index == SPEEDS.size() - 1:
			phase = "rush"
			game.play_rush()
		else:
			game.play_course(game.level_index + 1)


func _rush() -> void:
	if game.state == "over":
		print("gem rush: %d gems" % game.gems_got)
		rushes += 1
		if game.gems_got < 10:
			_problem("too few gems in Gem Rush")
		if rushes < 5:                                 # gems land at random, so try a few rounds
			game.play_rush()
			return
		phase = "comet"
		last_state = "play"
		game.hud.chosen.emit("players", 2)
		game.hud.chosen.emit("party_comet", 0)
		game.hud.chosen.emit("turn", 0)
		return
	var p: Vector3 = game.ball.global_position
	var nearest := Vector3(INF, 0, 0)
	for gem in get_nodes_in_group("gems"):
		if p.distance_to(gem.position) < p.distance_to(nearest) or nearest.x == INF:
			nearest = gem.position
	# Steer round a bumper that stands in the way.
	var way := nearest - p
	way.y = 0.0
	for post in game.Data.RUSH["posts"]:
		var to := Vector3(post.x - p.x, 0, post.y - p.z)
		var along := to.dot(way.normalized())
		var beside := to - way.normalized() * along
		if along > 0.0 and along < minf(way.length(), 5.0) and beside.length() < 1.7:
			var out := -beside.normalized() if beside.length() > 0.05 else way.normalized().cross(Vector3.UP)
			way = to + out * 2.4
			break
	_push(way.normalized() * clampf(way.length() * 2.0, 5.0, 7.0))   # easing off would leave it hanging on the slope


## Player 1 steers carefully. Player 2 is clumsy: looks at the landing marker only twice a second, reacts
## a fifth of a second late, and pushes the stick either half way or all the way.
func _comet() -> void:
	var careful: bool = game.party["turn"] == 0
	if game.state == "over":
		var player: int = 1 if game.party["turn"] == 0 else 0
		turns[player].append(game.comet_score if last_state == "finished" else 0)
		last_state = "play"
		looks.clear()
		thumb = Vector2.ZERO
		if game.party["round"] < 3:
			game.hud.chosen.emit("turn", 0)
			return
		comet_games += 1
		if comet_games < 6:
			game.hud.chosen.emit("party_comet", 0)
			game.hud.chosen.emit("turn", 0)
			return
		print("comet turn scores: careful %s\ncomet turn scores: clumsy %s" % turns)
		print("comet turn: marker was off by at most %.1f" % marker_error)
		if turns[0].min() < 25 or turns[1].count(0) > 1:
			_problem("the Comet Drop target is too hard to reach")
		if marker_error > 1.0:
			_problem("the Comet Drop marker is wrong")
		phase = "endless"
		game.hud.chosen.emit("title", 0)
		game.play_endless()
		return
	if game.state == "finished" and last_state == "play":
		last_state = "finished"
		marker_error = maxf(marker_error, game.ball.global_position.distance_to(promised))
	if game.state != "play":
		return
	if game.landed:
		game.stick = Vector2.ZERO
	elif game._in_flight():
		game.touch_id = 0
		var spot: Vector3 = game.landing_spot()
		var off: Vector3 = game.target.position - spot
		if game.ball.linear_velocity.y < 0.0:          # not the frame in which it has already bounced
			promised = spot
		if careful:
			game.stick = Vector2(off.x, off.z).limit_length(4.0) / 4.0
		else:
			looks.append(off)
			if looks.size() % 30 == 13:
				var seen: Vector3 = looks[looks.size() - 13]
				thumb = Vector2(_nudge(seen.x), _nudge(seen.z))
			game.stick = thumb.limit_length(1.0)
	else:
		_follow(40.0)


func _nudge(off: float) -> float:
	return 0.0 if absf(off) < 2.0 else signf(off) * (0.5 if absf(off) < 8.0 else 1.0)


## Endless can't be cleared; it has to be playable for a good distance over a few random tracks.
func _endless() -> bool:
	if game.state == "play" and game.farthest < 1200.0:
		_follow(9.0 + game.farthest * 0.004)
		return false
	if game.state == "fell" or game.state == "finished":
		return false
	runs.append(roundi(game.farthest))
	if runs.size() < 7:
		game.play_endless()
		return false
	print("endless runs: %s m" % [runs])
	runs.sort()
	if runs[3] < 150:
		_problem("endless runs are too short")
	return _finish()
