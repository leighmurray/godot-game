extends Node3D
## Marble Drift: tilt the world to roll Zip the robot, in a glass ball, along floating courses to the gate.
## Touch and drag anywhere (or use the arrow keys / WASD) to tilt.
## Everything is built in code from the level data in _make_levels().

const BALL_RADIUS := 0.5
const GRAVITY := 30.0
const TILT_STRENGTH := 0.5      # sideways pull at full tilt, as a fraction of gravity
const FALL_Y := -14.0
const STICK_RADIUS := 110.0
const CAMERA_OFFSET := Vector3(0, 4.0, 6.6)
const BUMPER_KICK := 9.0

class StickView extends Control:
	var origin := Vector2.ZERO
	var knob := Vector2.ZERO
	var active := false

	func _draw() -> void:
		if not active:
			return
		draw_arc(origin, 110.0, 0.0, TAU, 48, Color(1, 1, 1, 0.35), 5.0)
		draw_circle(origin + knob * 110.0, 40.0, Color(1, 1, 1, 0.45))


var levels: Array = []
var level_index: int = 0
var level_root: Node3D
var ball: RigidBody3D
var camera: Camera3D
var movers: Array = []
var spinners: Array = []
var robot: Node3D
var robot_parts: Dictionary = {}
var stride: float = 0.0
var sounds: Dictionary = {}
var mute_label: Label
var bumper_scene: PackedScene
var start_pos: Vector3 = Vector3.ZERO
var time_left: float = 0.0
var crystals_total: int = 0
var crystals_got: int = 0
var state: String = "play"      # play, fell, finished, timeout
var state_timer: float = 0.0
var clock: float = 0.0

var stick: Vector2 = Vector2.ZERO   # raw input, each axis -1..1
var tilt: Vector2 = Vector2.ZERO    # smoothed
var touch_id: int = -1
var touch_origin: Vector2 = Vector2.ZERO

var stick_view: StickView
var level_label: Label
var time_label: Label
var crystal_label: Label
var message_label: Label
var crystal_scene: PackedScene
var gate_scene: PackedScene
var floor_albedo: ImageTexture
var floor_glow: ImageTexture
var floor_normal: ImageTexture
var floor_rough: ImageTexture


func _ready() -> void:
	crystal_scene = load("res://assets/crystal.glb") as PackedScene
	gate_scene = load("res://assets/gate.glb") as PackedScene
	bumper_scene = load("res://assets/bumper.glb") as PackedScene
	floor_albedo = _texture("floor_albedo.png")
	floor_glow = _texture("floor_glow.png")
	floor_normal = _texture("floor_normal.png")
	floor_rough = _texture("floor_rough.png")
	levels = _make_levels()
	_build_world()
	_build_hud()
	_build_sounds()
	_start_level(0)


# ---------------------------------------------------------------- levels

func _make_levels() -> Array:
	return [
		{
			"name": "1  First Roll", "time": 60.0, "start": Vector3(0, 1, 1),
			"line": Color("1fd8ff"), "rim": Color("ff2d95"),
			"boxes": [
				[Vector3(0, -0.5, -2), Vector3(8, 1, 10)],
				[Vector3(0, -0.5, -17), Vector3(5, 1, 20)],
				[Vector3(0, -0.5, -32), Vector3(9, 1, 10)],
			],
			"movers": [],
			"crystals": [Vector3(0, 0.9, -8), Vector3(0, 0.9, -12), Vector3(0, 0.9, -16), Vector3(0, 0.9, -20), Vector3(0, 0.9, -24)],
			"goal": Vector3(0, 0, -34),
		},
		{
			"name": "2  Switchback", "time": 75.0, "start": Vector3(0, 1, 0),
			"line": Color("ff7a1f"), "rim": Color("ffe14a"),
			"boxes": [
				[Vector3(0, -0.5, -6), Vector3(6, 1, 16)],
				[Vector3(7, -0.5, -12), Vector3(14, 1, 4)],
				[Vector3(12, -0.5, -22), Vector3(4, 1, 16)],
				[Vector3(6, -0.5, -29), Vector3(10, 1, 2)],
				[Vector3(0, -0.5, -34), Vector3(6, 1, 10)],
			],
			"movers": [],
			"crystals": [Vector3(7, 0.9, -12), Vector3(12, 0.9, -18), Vector3(12, 0.9, -24), Vector3(8, 0.9, -29), Vector3(4, 0.9, -29), Vector3(0, 0.9, -33)],
			"goal": Vector3(0, 0, -37),
		},
		{
			"name": "3  Updraft", "time": 90.0, "start": Vector3(0, 1, 0),
			"line": Color("a04dff"), "rim": Color("3dff9e"),
			"boxes": [
				[Vector3(0, -0.5, -3), Vector3(6, 1, 10)],
				[Vector3(0, 0.81, -12.96), Vector3(5, 1, 10), Vector3(15, 0, 0)],
				[Vector3(0, 2.09, -21.5), Vector3(6, 1, 8)],
				[Vector3(0, 2.09, -44), Vector3(8, 1, 9)],
			],
			"movers": [
				{"a": Vector3(0, 2.09, -27.6), "b": Vector3(0, 2.09, -37.4), "size": Vector3(4, 1, 4), "period": 7.0},
			],
			"crystals": [Vector3(0, 2.2, -12.8), Vector3(-2, 3.5, -21), Vector3(2, 3.5, -21), Vector3(0, 3.5, -42)],
			"goal": Vector3(0, 2.59, -46),
		},
		{
			"name": "4  Pinball", "time": 75.0, "start": Vector3(0, 1, 0),
			"line": Color("ff3d8b"), "rim": Color("2fd9ff"),
			"boxes": [
				[Vector3(0, -0.5, -1), Vector3(6, 1, 8)],
				[Vector3(0, -0.5, -17), Vector3(10, 1, 24)],
				[Vector3(0, -0.5, -34), Vector3(6, 1, 10)],
			],
			"movers": [],
			"bumpers": [Vector3(-2.5, 0, -9), Vector3(2.5, 0, -9), Vector3(0, 0, -13), Vector3(-3, 0, -17), Vector3(3, 0, -17), Vector3(0, 0, -21), Vector3(-2.5, 0, -25), Vector3(2.5, 0, -25)],
			"crystals": [Vector3(0, 0.9, -9), Vector3(-2.4, 0.9, -13), Vector3(2.4, 0.9, -13), Vector3(0, 0.9, -17), Vector3(-2.4, 0.9, -21), Vector3(2.4, 0.9, -21), Vector3(0, 0.9, -25)],
			"goal": Vector3(0, 0, -37),
		},
		{
			"name": "5  Turnstile", "time": 90.0, "start": Vector3(0, 1, 0),
			"line": Color("2f8dff"), "rim": Color("ffb020"),
			"boxes": [
				[Vector3(0, -0.5, -1), Vector3(6, 1, 8)],
				[Vector3(0, -0.5, -11), Vector3(10, 1, 12)],
				[Vector3(0, -0.5, -20), Vector3(3, 1, 6)],
				[Vector3(0, -0.5, -29), Vector3(10, 1, 12)],
				[Vector3(0, -0.5, -39), Vector3(6, 1, 8)],
			],
			"movers": [],
			"spinners": [
				{"at": Vector3(0, 0.5, -11), "length": 8.0, "speed": 0.8},
				{"at": Vector3(0, 0.5, -29), "length": 8.0, "speed": -1.0},
			],
			"crystals": [Vector3(-3.2, 0.9, -11), Vector3(3.2, 0.9, -11), Vector3(0, 0.9, -20), Vector3(-3.2, 0.9, -29), Vector3(3.2, 0.9, -29)],
			"goal": Vector3(0, 0, -41),
		},
		{
			"name": "6  Tightrope", "time": 120.0, "start": Vector3(0, 1, 0),
			"line": Color("19c98f"), "rim": Color("ff4fd8"),
			"boxes": [
				[Vector3(0, -0.5, -1), Vector3(6, 1, 8)],
				[Vector3(0, -0.5, -11), Vector3(1.5, 1, 12)],
				[Vector3(0, -0.5, -19.5), Vector3(5, 1, 5)],
				[Vector3(7.5, -0.5, -19.5), Vector3(10, 1, 1.5)],
				[Vector3(14.5, -0.5, -19.5), Vector3(4, 1, 5)],
				[Vector3(14.5, -0.5, -38.5), Vector3(5, 1, 5)],
				[Vector3(14.5, -0.5, -46), Vector3(1.5, 1, 10)],
				[Vector3(14.5, -0.5, -54), Vector3(6, 1, 6)],
			],
			"movers": [
				{"a": Vector3(14.5, -0.5, -24.1), "b": Vector3(14.5, -0.5, -33.9), "size": Vector3(4, 1, 4), "period": 7.0},
			],
			"crystals": [Vector3(0, 0.9, -9), Vector3(0, 0.9, -13), Vector3(5, 0.9, -19.5), Vector3(9, 0.9, -19.5), Vector3(14.5, 0.9, -38.5), Vector3(14.5, 0.9, -44), Vector3(14.5, 0.9, -48)],
			"goal": Vector3(14.5, 0, -55),
		},
	]


# ---------------------------------------------------------------- world

func _build_world() -> void:
	var sky_material := ShaderMaterial.new()
	sky_material.shader = load("res://sky.gdshader") as Shader
	var sky := Sky.new()
	sky.sky_material = sky_material
	sky.process_mode = Sky.PROCESS_MODE_QUALITY      # reflections are baked once, not per frame
	var env := Environment.new()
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
	light.shadow_enabled = true
	light.directional_shadow_max_distance = 60.0
	add_child(light)

	var abyss_material := ShaderMaterial.new()
	abyss_material.shader = load("res://abyss.gdshader") as Shader
	var abyss_mesh := PlaneMesh.new()
	abyss_mesh.size = Vector2(500, 500)
	abyss_mesh.material = abyss_material
	var abyss := MeshInstance3D.new()
	abyss.mesh = abyss_mesh
	abyss.position = Vector3(0, -22, -20)
	add_child(abyss)

	camera = Camera3D.new()
	camera.fov = 75.0
	add_child(camera)

	# The ball: clear glass with glowing seams, so you can see it roll.
	ball = RigidBody3D.new()
	ball.mass = 1.0
	ball.gravity_scale = 0.0          # gravity is applied by hand so it can be tilted
	ball.continuous_cd = true
	ball.can_sleep = false
	ball.contact_monitor = true
	ball.max_contacts_reported = 6
	ball.body_entered.connect(_on_ball_hit)
	ball.linear_damp = 0.05
	ball.angular_damp = 0.4
	var ball_physics := PhysicsMaterial.new()
	ball_physics.friction = 1.0
	ball_physics.bounce = 0.25
	ball.physics_material_override = ball_physics
	var ball_shape := SphereShape3D.new()
	ball_shape.radius = BALL_RADIUS
	var ball_collider := CollisionShape3D.new()
	ball_collider.shape = ball_shape
	ball.add_child(ball_collider)
	var ball_material := StandardMaterial3D.new()
	ball_material.albedo_texture = _texture("ball.png")
	ball_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ball_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	ball_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	ball_material.emission_enabled = true
	ball_material.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
	ball_material.emission = Color.WHITE
	ball_material.emission_texture = _texture("ball_glow.png")
	ball_material.roughness = 0.15
	ball_material.clearcoat_enabled = true
	var ball_mesh := SphereMesh.new()
	ball_mesh.radius = BALL_RADIUS
	ball_mesh.height = BALL_RADIUS * 2.0
	ball_mesh.material = ball_material
	var ball_visual := MeshInstance3D.new()
	ball_visual.mesh = ball_mesh
	ball.add_child(ball_visual)
	var ball_light := OmniLight3D.new()     # the marble lights the floor around it
	ball_light.light_color = Color("ff7ac0")
	ball_light.light_energy = 1.2
	ball_light.omni_range = 4.5
	ball_light.light_cull_mask = 1          # layer 2 is the robot, which sits right at the light
	ball.add_child(ball_light)
	add_child(ball)

	robot = (load("res://assets/robot.glb") as PackedScene).instantiate()
	add_child(robot)
	for part in ["LegL", "LegR", "ArmL", "ArmR"]:
		robot_parts[part] = robot.find_child(part, true, false)
	for mesh in robot.find_children("*", "MeshInstance3D", true, false):
		mesh.layers = 2


## Loads a texture with mipmaps, so tiles stay smooth in the distance.
func _texture(file: String) -> ImageTexture:
	var image: Image = (load("res://assets/" + file) as Texture2D).get_image()
	if image.is_compressed():
		image.decompress()
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


## "fixed" floors line their tiles up across the world; ramps and moving platforms carry their own.
func _floor_material(line_color: Color, fixed: bool) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_texture = floor_albedo
	material.emission_enabled = true
	material.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
	material.emission = line_color
	material.emission_texture = floor_glow
	material.emission_energy_multiplier = 1.0
	material.normal_enabled = true
	material.normal_texture = floor_normal
	material.roughness_texture = floor_rough
	material.roughness = 1.0
	material.metallic = 0.3
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	material.uv1_triplanar = true
	material.uv1_world_triplanar = fixed
	material.uv1_triplanar_sharpness = 8.0
	material.uv1_scale = Vector3(0.5, 0.5, 0.5)
	return material


func _add_box(body: PhysicsBody3D, size: Vector3, material: Material) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	var collider := CollisionShape3D.new()
	collider.shape = shape
	body.add_child(collider)
	_add_mesh(body, size, Vector3.ZERO, material)


## Light tubes along the top and bottom edges. They are only visual, so the marble rolls over them.
## Parts of an edge that open onto a neighbouring floor are left out, so joined floors look like one.
func _add_rims(body: Node3D, size: Vector3, rim: Material, neighbours: Array) -> void:
	for along_x in [true, false]:
		var length: float = size.x if along_x else size.z
		var depth: float = size.z if along_x else size.x
		for side in [-0.5, 0.5]:
			var run_start := 0.0
			var steps := roundi(length * 2.0)          # checked every half unit
			var piece := length / steps
			for i in steps + 1:
				var closed := i == steps
				if not closed:
					var along: float = -length * 0.5 + (i + 0.5) * piece
					var out: float = depth * side + signf(side) * 0.05
					var probe := body.position + (Vector3(along, 0, out) if along_x else Vector3(out, 0, along))
					for other in neighbours:
						var gap: Vector3 = (probe - other[0]).abs()
						var half: Vector3 = other[1] * 0.5
						if gap.x < half.x and gap.z < half.z and gap.y < 0.01:
							closed = true
							break
				if closed:
					var span := i * piece - run_start
					if span > 0.01:
						var mid := -length * 0.5 + run_start + span * 0.5
						for y in [size.y * 0.5, -size.y * 0.5]:
							if along_x:
								_add_mesh(body, Vector3(span + 0.1, 0.1, 0.1), Vector3(mid, y, depth * side), rim)
							else:
								_add_mesh(body, Vector3(0.1, 0.1, span + 0.1), Vector3(depth * side, y, mid), rim)
					run_start = (i + 1) * piece


func _add_mesh(body: Node3D, size: Vector3, offset: Vector3, material: Material) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	visual.position = offset
	body.add_child(visual)


func _start_level(index: int) -> void:
	level_index = index % levels.size()
	if level_root != null:
		level_root.queue_free()
	level_root = Node3D.new()
	add_child(level_root)
	movers.clear()
	spinners.clear()
	var level: Dictionary = levels[level_index]
	var material := _floor_material(level["line"], true)
	var loose_material := _floor_material(level["line"], false)
	var rim := StandardMaterial3D.new()
	rim.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rim.albedo_color = level["rim"]

	var flat_boxes: Array = level["boxes"].filter(func(entry: Array) -> bool: return entry.size() == 2)
	for entry in level["boxes"]:
		var body := StaticBody3D.new()
		body.position = entry[0]
		if entry.size() > 2:
			body.rotation_degrees = entry[2]
		_add_box(body, entry[1], loose_material if entry.size() > 2 else material)
		_add_rims(body, entry[1], rim, flat_boxes if entry.size() == 2 else [])
		level_root.add_child(body)

	for entry in level["movers"]:
		var mover := AnimatableBody3D.new()
		mover.position = entry["a"]
		_add_box(mover, entry["size"], loose_material)
		_add_rims(mover, entry["size"], rim, [])
		level_root.add_child(mover)
		movers.append({"body": mover, "a": entry["a"], "b": entry["b"], "period": entry["period"]})

	for point in level.get("bumpers", []):
		var bumper := StaticBody3D.new()
		bumper.position = point
		var bumper_shape := CylinderShape3D.new()
		bumper_shape.radius = 0.8
		bumper_shape.height = 2.0
		var bumper_collider := CollisionShape3D.new()
		bumper_collider.shape = bumper_shape
		bumper_collider.position.y = 1.0
		bumper.add_child(bumper_collider)
		bumper.add_child(bumper_scene.instantiate())
		bumper.add_to_group("bumpers")
		level_root.add_child(bumper)

	for entry in level.get("spinners", []):
		var spinner := AnimatableBody3D.new()
		spinner.position = entry["at"]
		var bar := Vector3(entry["length"], 0.6, 0.4)
		_add_box(spinner, bar, loose_material)
		_add_rims(spinner, bar, rim, [])
		level_root.add_child(spinner)
		spinners.append({"body": spinner, "speed": entry["speed"]})

	crystals_total = 0
	crystals_got = 0
	for point in level["crystals"]:
		var crystal := Area3D.new()
		crystal.position = point
		var shape := SphereShape3D.new()
		shape.radius = 0.75
		var collider := CollisionShape3D.new()
		collider.shape = shape
		crystal.add_child(collider)
		crystal.add_child(crystal_scene.instantiate())
		crystal.add_to_group("crystals")
		crystal.body_entered.connect(_on_crystal_entered.bind(crystal))
		level_root.add_child(crystal)
		crystals_total += 1

	var goal := Area3D.new()
	goal.position = level["goal"]
	var goal_shape := BoxShape3D.new()
	goal_shape.size = Vector3(2.6, 3.0, 0.6)
	var goal_collider := CollisionShape3D.new()
	goal_collider.shape = goal_shape
	goal_collider.position = Vector3(0, 1.5, 0)
	goal.add_child(goal_collider)
	goal.add_child(gate_scene.instantiate())
	goal.body_entered.connect(_on_goal_entered)
	level_root.add_child(goal)

	start_pos = level["start"]
	time_left = level["time"]
	clock = 0.0
	level_label.text = level["name"]
	_respawn()
	camera.global_position = start_pos + CAMERA_OFFSET
	_set_state("play", "")


func _respawn() -> void:
	ball.linear_velocity = Vector3.ZERO
	ball.angular_velocity = Vector3.ZERO
	ball.global_position = start_pos
	tilt = Vector2.ZERO


func _set_state(new_state: String, message: String) -> void:
	state = new_state
	ball.linear_damp = 3.0 if new_state == "finished" else 0.05
	state_timer = 0.0
	message_label.text = message


func _on_crystal_entered(body: Node3D, crystal: Area3D) -> void:
	if body == ball and not crystal.is_queued_for_deletion():
		crystals_got += 1
		sounds["pickup"].pitch_scale = 1.0 + 0.06 * crystals_got
		sounds["pickup"].play()
		crystal.queue_free()


func _on_goal_entered(body: Node3D) -> void:
	if body == ball and state == "play":
		sounds["goal"].play()
		var last := level_index == levels.size() - 1
		_set_state("finished", "All courses clear!" if last else "Course clear!")


func _on_ball_hit(body: Node) -> void:
	if body.is_in_group("bumpers") and state == "play":
		var away: Vector3 = ball.global_position - (body as Node3D).global_position
		away.y = 0.0
		away = away.normalized()
		var velocity := ball.linear_velocity
		velocity -= away * velocity.dot(away)
		ball.linear_velocity = velocity + away * BUMPER_KICK
		sounds["bumper"].play()
		var tween := body.create_tween()
		tween.tween_property(body.get_child(1), "scale", Vector3(1.25, 1.1, 1.25), 0.05)
		tween.tween_property(body.get_child(1), "scale", Vector3.ONE, 0.25)


# ---------------------------------------------------------------- sound

func _build_sounds() -> void:
	for sound_name in ["pickup", "fall", "bumper", "goal", "timeout", "roll", "music"]:
		var stream := load("res://assets/%s.wav" % sound_name) as AudioStreamWAV
		if sound_name in ["roll", "music"]:
			stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
			stream.loop_begin = 0
			stream.loop_end = roundi(stream.get_length() * stream.mix_rate)
		var player := AudioStreamPlayer.new()
		player.stream = stream
		add_child(player)
		sounds[sound_name] = player
	sounds["music"].volume_db = -9.0
	sounds["roll"].volume_db = -80.0


## Browsers only allow sound after the first touch or key press.
func _start_audio() -> void:
	if not sounds["music"].playing:
		sounds["music"].play()
		sounds["roll"].play()


func _toggle_mute() -> void:
	var muted := not AudioServer.is_bus_mute(0)
	AudioServer.set_bus_mute(0, muted)
	mute_label.text = "Sound off" if muted else "Sound on"


# ---------------------------------------------------------------- HUD and input

func _build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	stick_view = StickView.new()
	stick_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stick_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(stick_view)
	level_label = _hud_label(layer, HORIZONTAL_ALIGNMENT_LEFT, 34)
	time_label = _hud_label(layer, HORIZONTAL_ALIGNMENT_CENTER, 54)
	crystal_label = _hud_label(layer, HORIZONTAL_ALIGNMENT_RIGHT, 34)
	mute_label = _hud_label(layer, HORIZONTAL_ALIGNMENT_RIGHT, 28)
	mute_label.offset_top = 76.0
	mute_label.text = "Sound on"
	var skip_label := _hud_label(layer, HORIZONTAL_ALIGNMENT_LEFT, 28)
	skip_label.offset_top = 76.0
	skip_label.text = "Next course"
	message_label = _hud_label(layer, HORIZONTAL_ALIGNMENT_CENTER, 72)
	message_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	message_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER


func _hud_label(layer: CanvasLayer, alignment: HorizontalAlignment, font_size: int) -> Label:
	var label := Label.new()
	label.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	label.offset_left = 24.0
	label.offset_right = -24.0
	label.offset_top = 20.0
	label.horizontal_alignment = alignment
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_outline_color", Color("d0208a"))
	label.add_theme_constant_override("outline_size", 8)
	layer.add_child(label)
	return label


func _input(event: InputEvent) -> void:
	# Number keys jump straight to a course (for testing on a keyboard).
	if event is InputEventKey and event.pressed and not event.echo:
		var pick: int = event.keycode - KEY_1
		if pick >= 0 and pick < levels.size():
			_start_level(pick)
		elif event.keycode == KEY_M:
			_toggle_mute()
	if (event is InputEventScreenTouch or event is InputEventKey) and event.pressed:
		_start_audio()
	# The two small labels under the top corners work as buttons.
	if event is InputEventScreenTouch and event.pressed and event.position.y > 60.0 and event.position.y < 135.0:
		var width := get_viewport().get_visible_rect().size.x
		if event.position.x > width - 190.0:
			_toggle_mute()
			return
		if event.position.x < 200.0:
			_start_level(level_index + 1)
			return
	if event is InputEventScreenTouch:
		if event.pressed and touch_id == -1:
			touch_id = event.index
			touch_origin = event.position
			stick = Vector2.ZERO
			stick_view.origin = touch_origin
			stick_view.knob = Vector2.ZERO
			stick_view.active = true
		elif not event.pressed and event.index == touch_id:
			touch_id = -1
			stick = Vector2.ZERO
			stick_view.active = false
		stick_view.queue_redraw()
	elif event is InputEventScreenDrag and event.index == touch_id:
		stick = ((event.position - touch_origin) / STICK_RADIUS).limit_length(1.0)
		stick_view.knob = stick
		stick_view.queue_redraw()


func _read_keys() -> Vector2:
	var keys := Vector2.ZERO
	if Input.is_key_pressed(KEY_LEFT) or Input.is_key_pressed(KEY_A):
		keys.x -= 1.0
	if Input.is_key_pressed(KEY_RIGHT) or Input.is_key_pressed(KEY_D):
		keys.x += 1.0
	if Input.is_key_pressed(KEY_UP) or Input.is_key_pressed(KEY_W):
		keys.y -= 1.0
	if Input.is_key_pressed(KEY_DOWN) or Input.is_key_pressed(KEY_S):
		keys.y += 1.0
	return keys


# ---------------------------------------------------------------- simulation

func _physics_process(delta: float) -> void:
	clock += delta
	for mover in movers:
		var phase: float = 0.5 - 0.5 * cos(clock * TAU / float(mover["period"]))
		var a: Vector3 = mover["a"]
		var b: Vector3 = mover["b"]
		var body: AnimatableBody3D = mover["body"]
		body.position = a.lerp(b, phase)
	for spinner in spinners:
		spinner["body"].rotation.y = clock * float(spinner["speed"])

	var wanted := stick if touch_id != -1 else _read_keys().limit_length(1.0)
	if state != "play":
		wanted = Vector2.ZERO
	tilt = tilt.lerp(wanted, clampf(delta * 8.0, 0.0, 1.0))
	# Screen right is world +X; screen up is world -Z (away from the camera).
	var pull := Vector3(tilt.x * TILT_STRENGTH, -1.0, tilt.y * TILT_STRENGTH)
	if state != "finished":           # after the gate the marble floats to a stop
		ball.apply_central_force(pull * GRAVITY * ball.mass)


func _process(delta: float) -> void:
	state_timer += delta
	if state == "play":
		time_left -= delta
		if ball.global_position.y < FALL_Y:
			_set_state("fell", "Fell off!")
			sounds["fall"].play()
		elif time_left <= 0.0:
			time_left = 0.0
			_set_state("timeout", "Time's up!")
			sounds["timeout"].play()
	elif state == "fell" and state_timer > 1.2:
		_respawn()
		_set_state("play", "")
	elif state == "timeout" and state_timer > 2.0:
		_start_level(level_index)
	elif state == "finished" and state_timer > 2.5:
		_start_level(level_index + 1)

	_animate_robot(delta)
	var rolling := ball.linear_velocity.length() if state == "play" and ball.get_contact_count() > 0 else 0.0
	var loudness := clampf(rolling / 14.0, 0.0, 1.0)
	sounds["roll"].volume_db = lerpf(sounds["roll"].volume_db, linear_to_db(maxf(loudness * 0.8, 0.0001)), clampf(delta * 12.0, 0.0, 1.0))
	sounds["roll"].pitch_scale = 0.7 + loudness * 0.8

	time_label.text = "%04.1f" % time_left
	crystal_label.text = "%d / %d" % [crystals_got, crystals_total]
	for crystal in get_tree().get_nodes_in_group("crystals"):
		crystal.rotate_y(delta * 2.5)

	# Camera trails behind the marble and rolls with the tilt, so the world looks tilted.
	var target := ball.global_position
	if state == "fell":
		target.y = maxf(target.y, FALL_Y)
	var wanted_pos := target + CAMERA_OFFSET
	camera.global_position = camera.global_position.lerp(wanted_pos, clampf(delta * 6.0, 0.0, 1.0))
	camera.look_at(target + Vector3(0, 0.6, -2.0))
	camera.rotate_object_local(Vector3(0, 0, 1), tilt.x * 0.22)
	camera.rotate_object_local(Vector3(1, 0, 0), -tilt.y * 0.08)


## Zip stays upright inside the ball, turns to face the way it rolls and runs to keep up.
func _animate_robot(delta: float) -> void:
	robot.global_position = ball.global_position
	var flat := Vector3(ball.linear_velocity.x, 0, ball.linear_velocity.z)
	var speed := flat.length()
	var swing := 0.0
	var arm_lift := 0.0
	if state == "fell" or ball.global_position.y < start_pos.y - 5.0:
		stride += delta * 26.0                            # panic
		swing = 0.9
		arm_lift = 2.6
	elif state == "finished":
		stride += delta * 11.0                            # dance
		swing = 0.35
		arm_lift = 2.8
		robot.rotate_y(delta * 6.0)
		robot.global_position.y += absf(sin(stride)) * 0.04
	else:
		stride += delta * minf(speed * 2.6, 24.0)
		swing = clampf(speed * 0.22, 0.0, 0.95)
		if speed > 0.4:
			robot.rotation.y = lerp_angle(robot.rotation.y, atan2(-flat.x, -flat.z), clampf(delta * 10.0, 0.0, 1.0))
		robot.global_position.y += absf(cos(stride)) * 0.02 * swing
	robot_parts["LegL"].rotation.x = sin(stride) * swing
	robot_parts["LegR"].rotation.x = -sin(stride) * swing
	robot_parts["ArmL"].rotation.x = arm_lift - sin(stride) * swing
	robot_parts["ArmR"].rotation.x = arm_lift + sin(stride) * swing
