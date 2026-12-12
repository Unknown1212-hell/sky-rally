extends Node3D

const COURT_WIDTH := 12.0
const COURT_LENGTH := 18.0
const WINNING_SCORE := 5

var player: CharacterBody3D
var opponent: CharacterBody3D
var ball: RigidBody3D
var score_label: Label
var status_label: Label

var player_score := 0
var cpu_score := 0
var move_left := false
var move_right := false
var move_forward := false
var move_back := false
var rally_active := false
var next_serve_by_user := true
var match_over := false
var serve_delay := 0.0
var cpu_swing_cooldown := 0.0
var last_hitter_was_user := true


func _ready() -> void:
	_build_world()
	_create_players()
	_create_ball()
	_create_camera()
	_create_hud()
	_set_ball_for_serve(true)
	_update_score()


func _physics_process(delta: float) -> void:
	if not is_instance_valid(player) or not is_instance_valid(ball):
		return

	_move_player(delta)
	_move_opponent(delta)

	if cpu_swing_cooldown > 0.0:
		cpu_swing_cooldown -= delta

	if serve_delay > 0.0:
		serve_delay -= delta
		if serve_delay <= 0.0 and not match_over:
			_cpu_serve()

	if rally_active:
		_check_rally_end()


func _build_world() -> void:
	var environment := WorldEnvironment.new()
	var world := Environment.new()
	world.background_mode = Environment.BG_COLOR
	world.background_color = Color(0.42, 0.72, 0.94)
	world.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world.ambient_light_color = Color(0.78, 0.84, 0.92)
	world.ambient_light_energy = 0.75
	environment.environment = world
	add_child(environment)

	var sunlight := DirectionalLight3D.new()
	sunlight.rotation_degrees = Vector3(-48.0, -25.0, 0.0)
	sunlight.light_energy = 1.2
	add_child(sunlight)

	_add_static_box("Court", Vector3(0, -0.15, 0), Vector3(COURT_WIDTH, 0.3, COURT_LENGTH), Color(0.12, 0.58, 0.38))
	_add_visual_box("Center line", Vector3(0, 0.012, 0), Vector3(COURT_WIDTH, 0.025, 0.09), Color(0.96, 0.96, 0.88))
	_add_visual_box("Player attack line", Vector3(0, 0.012, 3.0), Vector3(COURT_WIDTH, 0.025, 0.06), Color(0.96, 0.96, 0.88))
	_add_visual_box("CPU attack line", Vector3(0, 0.012, -3.0), Vector3(COURT_WIDTH, 0.025, 0.06), Color(0.96, 0.96, 0.88))

	for x in [-COURT_WIDTH / 2.0, COURT_WIDTH / 2.0]:
		_add_static_box("Net post", Vector3(x, 1.35, 0), Vector3(0.16, 2.7, 0.2), Color(0.9, 0.9, 0.86))
	_add_static_box("Net", Vector3(0, 1.25, 0), Vector3(COURT_WIDTH, 2.5, 0.12), Color(0.12, 0.18, 0.25, 0.75))

	_add_visual_box("Back boundary", Vector3(0, 0.015, COURT_LENGTH / 2.0), Vector3(COURT_WIDTH, 0.03, 0.08), Color.WHITE)
	_add_visual_box("Far boundary", Vector3(0, 0.015, -COURT_LENGTH / 2.0), Vector3(COURT_WIDTH, 0.03, 0.08), Color.WHITE)
	_add_visual_box("Left boundary", Vector3(-COURT_WIDTH / 2.0, 0.015, 0), Vector3(0.08, 0.03, COURT_LENGTH), Color.WHITE)
	_add_visual_box("Right boundary", Vector3(COURT_WIDTH / 2.0, 0.015, 0), Vector3(0.08, 0.03, COURT_LENGTH), Color.WHITE)


func _create_players() -> void:
	player = _make_player("You", Color(0.15, 0.52, 1.0), Vector3(0, 0.95, 6.3))
	opponent = _make_player("CPU", Color(1.0, 0.34, 0.23), Vector3(0, 0.95, -6.3))


func _make_player(player_name: String, color: Color, start_position: Vector3) -> CharacterBody3D:
	var body := CharacterBody3D.new()
	body.name = player_name
	body.position = start_position
	body.floor_snap_length = 0.2

	var collision := CollisionShape3D.new()
	var capsule_shape := CapsuleShape3D.new()
	capsule_shape.radius = 0.42
	capsule_shape.height = 1.8
	collision.shape = capsule_shape
	body.add_child(collision)

	var mesh_instance := MeshInstance3D.new()
	var capsule_mesh := CapsuleMesh.new()
	capsule_mesh.radius = 0.42
	capsule_mesh.height = 1.8
	mesh_instance.mesh = capsule_mesh
	mesh_instance.material_override = _material(color)
	body.add_child(mesh_instance)

	add_child(body)
	return body


func _create_ball() -> void:
	ball = RigidBody3D.new()
	ball.name = "Volleyball"
	ball.mass = 0.28
	ball.gravity_scale = 1.0
	ball.linear_damp = 0.08
	ball.angular_damp = 0.12
	ball.continuous_cd = true
	ball.freeze = true

	var collision := CollisionShape3D.new()
	var sphere_shape := SphereShape3D.new()
	sphere_shape.radius = 0.3
	collision.shape = sphere_shape
	ball.add_child(collision)

	var mesh_instance := MeshInstance3D.new()
	var sphere_mesh := SphereMesh.new()
	sphere_mesh.radius = 0.3
	sphere_mesh.height = 0.6
	mesh_instance.mesh = sphere_mesh
	mesh_instance.material_override = _material(Color(1.0, 0.91, 0.58))
	ball.add_child(mesh_instance)

	add_child(ball)


func _create_camera() -> void:
	var camera := Camera3D.new()
	camera.position = Vector3(0, 12.5, 19.5)
	camera.fov = 52.0
	add_child(camera)
	camera.look_at(Vector3(0, 0.4, 0), Vector3.UP)
	camera.current = true


func _create_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)

	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(root)

	score_label = Label.new()
	score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	score_label.add_theme_font_size_override("font_size", 34)
	score_label.add_theme_color_override("font_color", Color.WHITE)
	score_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	score_label.add_theme_constant_override("shadow_offset_x", 2)
	score_label.add_theme_constant_override("shadow_offset_y", 2)
	score_label.anchor_left = 0.5
	score_label.anchor_right = 0.5
	score_label.offset_left = -210
	score_label.offset_right = 210
	score_label.offset_top = 18
	score_label.offset_bottom = 62
	root.add_child(score_label)

	status_label = Label.new()
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_label.add_theme_font_size_override("font_size", 20)
	status_label.add_theme_color_override("font_color", Color.WHITE)
	status_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	status_label.add_theme_constant_override("shadow_offset_x", 1)
	status_label.add_theme_constant_override("shadow_offset_y", 1)
	status_label.anchor_left = 0.5
	status_label.anchor_right = 0.5
	status_label.offset_left = -300
	status_label.offset_right = 300
	status_label.offset_top = 66
	status_label.offset_bottom = 96
	root.add_child(status_label)

	_add_control_button(root, "◀", 24, 22, false, func(pressed: bool): move_left = pressed)
	_add_control_button(root, "▶", 122, 22, false, func(pressed: bool): move_right = pressed)
	_add_control_button(root, "▲", 73, 118, false, func(pressed: bool): move_forward = pressed)
	_add_control_button(root, "▼", 73, 22, false, func(pressed: bool): move_back = pressed)
	_add_control_button(root, "SERVE / HIT", 24, 22, true, func(_pressed: bool): _hit_ball(false), 126, 78)
	_add_control_button(root, "SPIKE", 122, 22, true, func(_pressed: bool): _hit_ball(true), 108, 78)
	_add_control_button(root, "JUMP", 248, 22, true, func(_pressed: bool): _jump(), 96, 78)


func _add_control_button(
	root: Control,
	button_text: String,
	x_from_edge: float,
	bottom_gap: float,
	from_right: bool,
	callback: Callable,
	button_width: float = 88,
	button_height: float = 78
) -> void:
	var button := Button.new()
	button.text = button_text
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override("font_size", 17)
	button.add_theme_color_override("font_color", Color.WHITE)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.1, 0.16, 0.72)
	style.corner_radius_top_left = 16
	style.corner_radius_top_right = 16
	style.corner_radius_bottom_left = 16
	style.corner_radius_bottom_right = 16
	button.add_theme_stylebox_override("normal", style)
	var pressed_style := style.duplicate()
	pressed_style.bg_color = Color(0.16, 0.42, 0.68, 0.92)
	button.add_theme_stylebox_override("pressed", pressed_style)

	button.anchor_top = 1.0
	button.anchor_bottom = 1.0
	if from_right:
		button.anchor_left = 1.0
		button.anchor_right = 1.0
		button.offset_left = -(x_from_edge + button_width)
		button.offset_right = -x_from_edge
	else:
		button.anchor_left = 0.0
		button.anchor_right = 0.0
		button.offset_left = x_from_edge
		button.offset_right = x_from_edge + button_width
	button.offset_top = -(bottom_gap + button_height)
	button.offset_bottom = -bottom_gap
	root.add_child(button)

	if button_text == "◀" or button_text == "▶" or button_text == "▲" or button_text == "▼":
		button.button_down.connect(func(): callback.call(true))
		button.button_up.connect(func(): callback.call(false))
	else:
		button.pressed.connect(func(): callback.call(false))


func _move_player(delta: float) -> void:
	var input_vector := Vector2.ZERO
	input_vector.x = float(move_right) - float(move_left)
	input_vector.y = float(move_back) - float(move_forward)
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		input_vector.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		input_vector.x += 1.0
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		input_vector.y -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		input_vector.y += 1.0
	input_vector = input_vector.limit_length(1.0)

	player.velocity.x = input_vector.x * 7.0
	player.velocity.z = input_vector.y * 7.0
	if not player.is_on_floor():
		player.velocity.y -= 22.0 * delta
	else:
		player.velocity.y = minf(player.velocity.y, 0.0)
	player.move_and_slide()
	player.position.x = clampf(player.position.x, -5.3, 5.3)
	player.position.z = clampf(player.position.z, 1.0, 8.1)


func _move_opponent(delta: float) -> void:
	var target_x := 0.0
	var target_z := -5.8
	if rally_active and ball.position.z < 1.0:
		target_x = clampf(ball.position.x, -5.0, 5.0)
		target_z = clampf(ball.position.z - 1.1, -8.0, -1.0)
	opponent.position.x = move_toward(opponent.position.x, target_x, 5.0 * delta)
	opponent.position.z = move_toward(opponent.position.z, target_z, 4.0 * delta)
	opponent.position.y = 0.95

	if rally_active and cpu_swing_cooldown <= 0.0:
		var distance_to_ball := opponent.global_position.distance_to(ball.global_position)
		if distance_to_ball < 2.4 and ball.position.z < 0.5:
			var aim_x := clampf(-ball.position.x * 0.35, -2.0, 2.0)
			ball.linear_velocity = Vector3(aim_x, 7.4, 8.0)
			ball.angular_velocity = Vector3(2.0, 0.0, 1.0)
			cpu_swing_cooldown = 0.8
			last_hitter_was_user = false
			_set_status("CPU returned it! Get ready!")


func _hit_ball(is_spike: bool) -> void:
	if match_over:
		return
	if ball.freeze:
		if not next_serve_by_user:
			return
		ball.global_position = player.global_position + Vector3(0, 1.7, -0.4)
		ball.freeze = false
		_apply_hit_velocity(is_spike, true)
		return

	if player.global_position.distance_to(ball.global_position) > 2.7:
		_set_status("Move close to the ball to hit!")
		return
	_apply_hit_velocity(is_spike, false)


func _apply_hit_velocity(is_spike: bool, is_serve: bool) -> void:
	var aim_x := clampf((ball.position.x - player.position.x) * 0.35, -2.5, 2.5)
	var forward_speed := 8.0 if not is_spike else 10.0
	var upward_speed := 7.2 if not is_spike else 7.8
	if is_serve:
		forward_speed = 8.5
	ball.linear_velocity = Vector3(aim_x, upward_speed, -forward_speed)
	ball.angular_velocity = Vector3(0.0, 0.0, 2.5 if is_spike else 1.2)
	rally_active = true
	next_serve_by_user = false
	last_hitter_was_user = true
	_set_status("Nice hit! Cover your side!")


func _jump() -> void:
	if player.is_on_floor():
		player.velocity.y = 8.5


func _set_ball_for_serve(user_serves: bool) -> void:
	rally_active = false
	next_serve_by_user = user_serves
	ball.freeze = true
	ball.linear_velocity = Vector3.ZERO
	ball.angular_velocity = Vector3.ZERO
	if user_serves:
		ball.global_position = player.global_position + Vector3(0, 2.0, -0.45)
		_set_status("Tap SERVE / HIT to serve!")
	else:
		ball.global_position = opponent.global_position + Vector3(0, 2.0, 0.45)
		_set_status("CPU is getting ready to serve...")


func _cpu_serve() -> void:
	if not is_instance_valid(ball) or match_over:
		return
	_set_ball_for_serve(false)
	ball.freeze = false
	ball.linear_velocity = Vector3(0.8, 7.0, 8.0)
	ball.angular_velocity = Vector3(1.0, 0.0, 1.0)
	rally_active = true
	last_hitter_was_user = false
	_set_status("CPU served! Return the ball!")


func _check_rally_end() -> void:
	if ball.global_position.y < 0.42:
		_score_point(ball.global_position.z < 0.0)
	elif absf(ball.global_position.x) > COURT_WIDTH / 2.0 + 1.0 or absf(ball.global_position.z) > COURT_LENGTH / 2.0 + 1.0:
		_score_point(not last_hitter_was_user)


func _score_point(user_won: bool) -> void:
	rally_active = false
	if user_won:
		player_score += 1
		_set_status("Point for you!")
	else:
		cpu_score += 1
		_set_status("Point for CPU!")
	_update_score()

	if player_score >= WINNING_SCORE or cpu_score >= WINNING_SCORE:
		match_over = true
		_set_ball_for_serve(false)
		_set_status("You win! Restart the project to play again." if player_score >= WINNING_SCORE else "CPU wins! Restart the project to play again.")
		return

	next_serve_by_user = user_won
	_set_ball_for_serve(user_won)
	if not user_won:
		serve_delay = 1.2


func _update_score() -> void:
	if is_instance_valid(score_label):
		score_label.text = "YOU  %d   -   %d  CPU" % [player_score, cpu_score]


func _set_status(message: String) -> void:
	if is_instance_valid(status_label):
		status_label.text = message


func _add_static_box(object_name: String, position_3d: Vector3, box_size: Vector3, color: Color) -> void:
	var body := StaticBody3D.new()
	body.name = object_name
	body.position = position_3d
	var mesh_instance := MeshInstance3D.new()
	var box_mesh := BoxMesh.new()
	box_mesh.size = box_size
	mesh_instance.mesh = box_mesh
	mesh_instance.material_override = _material(color)
	body.add_child(mesh_instance)
	var collision := CollisionShape3D.new()
	var box_shape := BoxShape3D.new()
	box_shape.size = box_size
	collision.shape = box_shape
	body.add_child(collision)
	add_child(body)


func _add_visual_box(object_name: String, position_3d: Vector3, box_size: Vector3, color: Color) -> void:
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.name = object_name
	mesh_instance.position = position_3d
	var box_mesh := BoxMesh.new()
	box_mesh.size = box_size
	mesh_instance.mesh = box_mesh
	mesh_instance.material_override = _material(color)
	add_child(mesh_instance)


func _material(color: Color) -> StandardMaterial3D:
	var surface := StandardMaterial3D.new()
	surface.albedo_color = color
	surface.roughness = 0.82
	return surface
