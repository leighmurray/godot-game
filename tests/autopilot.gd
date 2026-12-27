extends SceneTree
## Plays every course with the same stick input a player has, and fails if one can't be cleared.
## Between courses it waits on the result screen and then presses the real "next" action, and it falls
## off once on purpose with a finger held down, to check that every start is a clean one.
## Then plays a round of Gem Rush and a stretch of Endless.
## Run: godot --headless --path . --fixed-fps 60 --script res://tests/autopilot.gd

const MAX_FRAMES := 60 * 700
# Waypoints are (x, z). {"ride"} waits at a point for a moving platform, boards it and crosses.
# {"cross"} does the same for one that slides sideways. {"dash"} holds full tilt. {"jump"} uses a jump pad.
# {"spin"} waits for a bar to pass, then circles its hub in the same direction the bar turns.
const ROUTES := [
	[Vector2(0, -35)],
	[Vector2(0, -12), Vector2(12, -12), Vector2(12, -29), Vector2(1, -29), Vector2(0, -32), Vector2(0, -38)],
	[Vector2(0, -23.3), {"ride": 0, "wait": Vector2(0, -23.3)}, Vector2(0, -47)],
	[Vector2(0, -9), Vector2(2.2, -13), Vector2(0, -17), Vector2(2.2, -21), Vector2(0, -25), Vector2(0, -38)],
	[Vector2(0, -6.1), {"spin": 0}, Vector2(0, -17.5), Vector2(0, -24.1), {"spin": 1}, Vector2(0, -35.5), Vector2(0, -42)],
	[Vector2(0, -4), Vector2(0, -19.5), Vector2(14.5, -19.5), Vector2(14.5, -20.3), {"ride": 0, "wait": Vector2(14.5, -20.3)},
		Vector2(14.5, -38.5), Vector2(14.5, -56)],
	[{"jump": Vector2(0, -9.5), "land": -17.0}, {"jump": Vector2(0, -25.5), "land": -32.0}, Vector2(0, -43)],
	[Vector2(0, -11.25), Vector2(5, -11.25), Vector2(5, -27)],
	[{"dash": -30.0}, {"jump": Vector2(0, -38), "land": -50.0}, Vector2(0, -71)],
	[Vector2(0, -4), {"cross": 0, "wait": Vector2(0, -4)}, Vector2(0, -12), {"cross": 1, "wait": Vector2(0, -12)}, Vector2(0, -26)],
	[Vector2(0, -17), Vector2(14.5, -17), Vector2(14.5, -35)],
	[{"jump": Vector2(0, -9.5), "land": -17.0}, Vector2(0, -21.1), {"spin": 0}, Vector2(0, -31.5), Vector2(0, -43), Vector2(2.3, -46.5), Vector2(0, -50), Vector2(0, -55)],
]

var game
var step: int = 0
var boarded: bool = false
var boarded_at: float = 0.0
var frames: int = 0
var falls: int = 0
var last_state: String = "play"
var cleared: Array = []
var waiting: int = 0           # frames spent on the result screen
var settling: int = 0          # frames left in which the ball must rest at the start
var fall_test: String = "todo"


func _initialize() -> void:
	game = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(game)


## Menu presses arrive outside the physics step in the real game, so they do here too.
func _process(_delta: float) -> bool:
	if game.mode == "course" and game.state == "over":
		waiting += 1
		if waiting == 180:
			game.hud.chosen.emit("rush" if game.level_index == ROUTES.size() - 1 else "next", 0)
			waiting = 0
			settling = 45
	return false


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


## False (and quits) if the ball is not resting at the start of the course.
func _settled() -> bool:
	settling -= 1
	var off: Vector3 = game.ball.global_position - game.start_pos
	if game.state == "play" and Vector2(off.x, off.z).length() < 0.2 and absf(off.y) < 1.0:
		return true
	print("AUTOPILOT FAIL: bad start on course %d, state %s, ball %s" % [game.level_index + 1, game.state, game.ball.global_position])
	quit(1)
	return false


func _physics_process(_delta: float) -> bool:
	frames += 1
	if frames == 3:
		game.play_course(int(OS.get_environment("COURSE")) if OS.has_environment("COURSE") else 0)
	if frames < 5:
		return false
	if frames > MAX_FRAMES or falls > 8:
		print("AUTOPILOT FAIL: stuck on course %d, step %d, ball %s" % [game.level_index + 1, step, game.ball.global_position])
		quit(1)
		return true
	if game.mode == "rush":
		_rush()
		return false
	if game.mode == "endless":
		return _endless()
	if settling > 0:
		last_state = "play"
		return not _settled()
	if fall_test != "done":
		if fall_test == "todo":
			_finger("down", Vector2(360, 900))
			_finger("drag", Vector2(470, 900))
			fall_test = "falling"
		elif fall_test == "falling" and game.state == "fell":
			fall_test = "fell"
		elif fall_test == "fell" and game.state == "play" and not game.ball.placing:
			settling = 45                                  # the finger is still down
			fall_test = "back"
		elif fall_test == "back":
			_finger("up", Vector2(470, 900))
			print("respawn with a finger held down: ok")
			fall_test = "done"
		return false
	if game.state != last_state:
		last_state = game.state
		if last_state == "over":
			cleared.append(game.level_index)
			print("cleared course %d with %.1fs left, %d gems, %d falls so far" % [game.level_index + 1, game.time_left, game.gems_got, falls])
		elif last_state == "fell":
			falls += 1
			print("fell on course %d at step %d, %s, clock %.1f" % [game.level_index + 1, step, game.ball.global_position, game.clock])
		step = 0
		boarded = false
	if game.state == "play":
		_steer()
	return false


func _push(want: Vector2) -> void:
	var v := Vector2(game.ball.linear_velocity.x, game.ball.linear_velocity.z)
	game.touch_id = 0
	game.stick = ((want - v) * 4.0 / (game.GRAVITY * game.TILT_STRENGTH)).limit_length(1.0)


func _rush() -> void:
	if game.state == "over":
		print("gem rush: %d gems" % game.gems_got)
		if game.gems_got < 3:
			quit(1)
		game.play_endless()
		return
	var p := Vector2(game.ball.global_position.x, game.ball.global_position.z)
	var nearest := Vector2.ZERO
	for gem in get_nodes_in_group("gems"):
		var at := Vector2(gem.position.x, gem.position.z)
		if nearest == Vector2.ZERO or p.distance_to(at) < p.distance_to(nearest):
			nearest = at
	_push(((nearest - p) * 2.0).limit_length(5.0))


## Endless can't be cleared; it has to be playable for a good distance over a few random tracks.
var runs: Array = []

func _endless() -> bool:
	var p := Vector2(game.ball.global_position.x, game.ball.global_position.z)
	if game.state != "play" or game.farthest_z < -700.0:
		if game.state != "play" and game.state != "over":
			return false
		runs.append(roundi(-game.farthest_z))
		if runs.size() < 5:
			game.play_endless()
			return false
		print("endless runs: %s m" % [runs])
		runs.sort()
		print("AUTOPILOT PASS" if runs[2] >= 150 else "AUTOPILOT FAIL: endless runs are too short")
		quit(0 if runs[2] >= 150 else 1)
		return true
	if game.ball.get_contact_count() == 0 and absf(game.ball.linear_velocity.y) > 1.0:
		_push(Vector2(game.ball.linear_velocity.x, game.ball.linear_velocity.z) * Vector2(0, 1))
		return false
	var here: Dictionary = game.pieces[0]
	var after: Dictionary = game.planned
	for i in game.pieces.size():
		if p.y <= game.pieces[i]["near"] and p.y > game.pieces[i]["far"]:
			here = game.pieces[i]
			after = game.pieces[i + 1] if i + 1 < game.pieces.size() else game.planned
	# Line up with the next section before crossing to it.
	var aim: float = here["x"]
	if p.y - here["far"] < 4.5:
		var room: float = here["width"] * 0.5 - 0.8
		aim = clampf(after["x"], here["x"] - room, here["x"] + room)
	var off := absf(aim - p.x)
	_push(Vector2(clampf((aim - p.x) * 3.0, -5.0, 5.0), -7.0 if off < 0.5 else -2.5))
	return false


func _steer() -> void:
	var route: Array = ROUTES[game.level_index]
	var p := Vector2(game.ball.global_position.x, game.ball.global_position.z)
	var target := Vector2.ZERO
	var carry := Vector2.ZERO
	var top_speed := 5.0
	if route[step] is Dictionary and route[step].has("dash"):
		game.touch_id = 0
		game.stick = Vector2(0, -1)
		if p.y < route[step]["dash"]:
			step += 1
		return
	if route[step] is Dictionary and route[step].has("jump"):
		if game.ball.linear_velocity.y > 6.0:
			boarded = true
		if boarded:
			game.stick = Vector2.ZERO
			if game.ball.get_contact_count() > 0 and p.y < route[step]["land"]:
				step += 1
				boarded = false
			return
		target = route[step]["jump"]
	elif route[step] is Dictionary and route[step].has("cross"):
		var slider: Dictionary = game.builder.movers[route[step]["cross"]]
		var at := Vector2(slider["body"].position.x, slider["body"].position.z)
		var angle: float = game.clock * TAU / slider["period"]
		carry = Vector2((slider["b"].x - slider["a"].x) * 0.5 * TAU / slider["period"] * sin(angle), 0)
		target = route[step]["wait"]
		if not boarded:
			if absf(at.x) < 2.0 and at.x * carry.x < 0.0 and p.distance_to(target) < 0.5:
				boarded = true
				boarded_at = game.clock
			else:
				carry = Vector2.ZERO
		if boarded:
			target = at
			if game.clock - boarded_at > 1.0 and absf(at.x) < 1.2 and p.distance_to(at) < 1.0:
				step += 1
				boarded = false
	elif route[step] is Dictionary and route[step].has("ride"):
		var mover: Dictionary = game.builder.movers[route[step]["ride"]]
		var at := Vector2(mover["body"].position.x, mover["body"].position.z)
		var travel := Vector2(mover["b"].x - mover["a"].x, mover["b"].z - mover["a"].z)
		var angle: float = game.clock * TAU / mover["period"]
		var velocity: Vector2 = travel * 0.5 * TAU / mover["period"] * sin(angle)
		var phase := 0.5 - 0.5 * cos(angle)
		if not boarded and phase < 0.06 and sin(angle) < 0.1 and p.distance_to(route[step]["wait"]) < 0.5:
			boarded = true
		if boarded:
			target = at
			carry = velocity
			if phase > 0.95 and p.distance_to(at) < 1.5:
				step += 1
				boarded = false
		else:
			target = route[step]["wait"]
	elif route[step] is Dictionary:
		var spinner: Dictionary = game.builder.spinners[route[step]["spin"]]
		var hub := Vector2(spinner["body"].position.x, spinner["body"].position.z)
		var turn := -signf(spinner["speed"])
		var angle := (p - hub).angle()
		if not boarded:
			target = hub + Vector2(0, 4.9)
			var ahead := fposmod(turn * (-spinner["body"].rotation.y - angle), PI)
			if ahead > 2.2 and ahead < 2.7 and p.distance_to(target) < 0.5:
				boarded = true
		if boarded:
			top_speed = 6.0
			target = hub + Vector2.from_angle(angle + turn * 0.6) * 3.4
			carry = Vector2.from_angle(angle + turn * PI * 0.5) * 2.5
			if p.y < hub.y - 2.9:
				step += 1
				boarded = false
	else:
		target = route[step]
		if p.distance_to(target) < 0.4 and step < route.size() - 1:
			step += 1
	var want := ((target - p) * 2.0).limit_length(top_speed) + carry
	_push(want)
