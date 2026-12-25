extends Node3D
## Starter scene: shows the Blender-made rocket and lets you spin it by dragging.
## Everything is built in code so the scene file stays trivial.

var model: Node3D
var spin_speed := 0.6


func _ready() -> void:
	# Physically based lighting: a sky that lights the scene and shows up in reflections,
	# filmic tone mapping, and a sun that casts shadows.
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color("1f2f52")
	sky_material.sky_horizon_color = Color("9aa3b5")
	sky_material.sun_angle_max = 0.0
	sky_material.ground_horizon_color = Color("8a8f9c")
	sky_material.ground_bottom_color = Color("2a2c33")
	var sky := Sky.new()
	sky.sky_material = sky_material
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_white = 6.0
	env.ambient_light_energy = 0.6
	var world := WorldEnvironment.new()
	world.environment = env
	add_child(world)

	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-50, 35, 0)
	light.light_energy = 0.9
	light.shadow_enabled = true
	add_child(light)

	var ground_material := StandardMaterial3D.new()
	ground_material.albedo_color = Color("3b3d42")
	ground_material.roughness = 0.85
	var ground_mesh := PlaneMesh.new()
	ground_mesh.size = Vector2(60, 60)
	ground_mesh.material = ground_material
	var ground := MeshInstance3D.new()
	ground.mesh = ground_mesh
	add_child(ground)

	var camera := Camera3D.new()
	camera.fov = 50
	add_child(camera)
	camera.look_at_from_position(Vector3(0, 1.6, 6.5), Vector3(0, 1.4, 0))

	model = (load("res://assets/rocket.glb") as PackedScene).instantiate()
	add_child(model)

	var layer := CanvasLayer.new()
	add_child(layer)
	var label := Label.new()
	label.text = "It works. Drag to spin."
	label.add_theme_font_size_override("font_size", 28)
	label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	label.position.y -= 60
	layer.add_child(label)


func _process(delta: float) -> void:
	model.rotate_y(spin_speed * delta)


func _input(event: InputEvent) -> void:
	if event is InputEventScreenDrag:
		model.rotate_y(event.relative.x * 0.01)
	elif event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		model.rotate_y(event.relative.x * 0.01)
