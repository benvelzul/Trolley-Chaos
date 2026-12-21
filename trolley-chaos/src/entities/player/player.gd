extends CharacterBody2D

@export var base_speed = 0.0
@export var boost_speed = 600.0
@export var normal_friction = 200.0
@export var max_speed = 1000.0

@export var base_turn_speed: float = 5.5
@export var min_turn_speed: float = 1.15
@export var hard_turn_drag: float = 0.55
@export var align_threshold: float = 0.05 # Radians (~3 degrees) before moving

@onready var animated_sprite = $AnimatedSprite2D
@export var tile_map_layer: TileMapLayer

# Optional reference to camera if you want to control it via code
@export var camera_2d: Camera2D

var is_drifting = false
var drift_velocity = Vector2.ZERO

func _physics_process(delta: float) -> void:
	var mouse_pos: Vector2 = get_global_mouse_position()
	var direction_to_mouse: Vector2 = - global_position.direction_to(mouse_pos)
	var speed_multiplier := get_tile_speed_multiplier()

	var boost_input = Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)

	if boost_input:
		var target_angle: float = direction_to_mouse.angle()
		var angle_diff: float = abs(wrapf(target_angle - rotation, -PI, PI))

		if angle_diff > align_threshold:
			# Phase 1: Turn in place (brake existing velocity instead of boosting)
			var turn_penalty: float = apply_effort_rotation(target_angle, delta)
			velocity = velocity.move_toward(Vector2.ZERO, normal_friction * delta)
			velocity *= lerp(1.0, turn_penalty, delta * 3.0)
			animated_sprite.play("idle")
		else:
			# Phase 2: Aligned — snap remaining angle and move forward
			rotation = target_angle
			var forward: Vector2 = Vector2.RIGHT.rotated(rotation)
			var target_velocity: Vector2 = forward * boost_speed * speed_multiplier
			velocity = velocity.move_toward(target_velocity, boost_speed * delta * 4)
			animated_sprite.play("walk")
	else:
		# Normal movement / constant rolling with normal friction
		var target_velocity = direction_to_mouse * base_speed * speed_multiplier
		velocity = velocity.move_toward(target_velocity, normal_friction * delta)

		if velocity.length() > 10:
			animated_sprite.play("walk")
		else:
			animated_sprite.play("idle")

	velocity = velocity.limit_length(max_speed)
	move_and_slide()

func get_tile_speed_multiplier() -> float:
	if not tile_map_layer:
		return 1.0

	var local_pos := tile_map_layer.to_local(global_position)
	var map_pos := tile_map_layer.local_to_map(local_pos)

	var tile_data := tile_map_layer.get_cell_tile_data(map_pos)
	if tile_data:
		var mult = tile_data.get_custom_data("speed_multiplier")
		if mult != null:
			return float(mult)

	return 1.0

func apply_effort_rotation(target_angle: float, delta: float) -> float:
	# 1. Slow rotation down as current speed climbs toward max_speed
	var speed_ratio: float = clamp(velocity.length() / max(max_speed, 1.0), 0.0, 1.0)
	var current_turn_speed: float = lerp(base_turn_speed, min_turn_speed, speed_ratio)

	# 2. Measure how sharp the turn is (0.0 = straight ahead, 1.0 = full 180 flip)
	var angle_diff: float = wrapf(target_angle - rotation, -PI, PI)
	var turn_effort: float = abs(angle_diff) / PI

	# 3. Rotate at a capped, frame-rate-independent rate
	var max_step: float = current_turn_speed * delta
	if abs(angle_diff) <= max_step:
		rotation = target_angle
	else:
		rotation += sign(angle_diff) * max_step

	# 4. Return a push/speed multiplier (1.0 when straight, down to 1.0 - hard_turn_drag on a sharp turn)
	return 1.0 - (turn_effort * hard_turn_drag)
