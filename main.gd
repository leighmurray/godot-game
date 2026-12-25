extends Node3D
## Starter scene: shows the Blender-made rocket and lets you spin it by dragging.
## Everything is built in code so the scene file stays trivial.

var model: Node3D
var spin_speed := 0.6


func _ready() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("12111c")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("8a8fb0")
	env.ambient_light_energy = 0.7
	var world := WorldEnvironment.new()
	world.environment = env
	add_child(world)

	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-45, 35, 0)
	add_child(light)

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
