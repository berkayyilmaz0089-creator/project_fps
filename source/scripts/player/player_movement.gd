class_name PlayerMovement
extends CharacterBody3D

signal on_jump
signal on_land

@export_group("Movement Settings")
@export var walk_speed: float = 4.0
@export var sprint_speed: float = 7.0
@export var crouch_speed: float = 2.0
@export var jump_force: float = 5.0

@export_group("Physics Settings")
@export var gravity: float = 19.62
@export var acceleration: float = 10.0
@export var deceleration: float = 12.0
@export var air_control: float = 2.0
@export var coyote_time: float = 0.15
@export var jump_buffer_time: float = 0.15
@export var min_land_air_time: float = 0.1

@export_group("Crouch Settings")
@export var normal_height: float = 1.8
@export var crouch_height: float = 0.9
@export var crouch_transition_speed: float = 10.0

@export_group("Death Settings")
@export var death_head_height: float = 0.4

@export_group("References")
@export var player_stats: PlayerStats
@export var body_collider: CollisionShape3D
@export var head_node: Node3D
@export var ceiling_check: ShapeCast3D

var _is_exhausted: bool = false
var _is_crouching: bool = false
var _is_sprinting: bool = false
var _skip_next_crouch_update: bool = false

var _coyote_timer: float = 0.0
var _jump_buffer_timer: float = 0.0
var _air_time: float = 0.0
var _was_grounded: bool = true
var _skip_next_land_check: bool = true
var _highest_y: float = 0.0

func _ready() -> void:
	add_to_group("saveable")

	if player_stats == null:
		player_stats = get_node_or_null("PlayerStats") as PlayerStats

	_highest_y = global_position.y

	floor_snap_length = 0.2
	floor_max_angle = deg_to_rad(45.0)

	if body_collider != null and body_collider.shape is CapsuleShape3D:
		body_collider.shape = body_collider.shape.duplicate()

	_apply_crouch_instant()

func _physics_process(delta: float) -> void:
	var is_dead: bool = _is_dead()
	var input_dir: Vector2 = Vector2.ZERO
	var sprint_held: bool = false
	var crouch_held: bool = is_dead
	var jump_pressed: bool = false

	if not is_dead:
		input_dir = Input.get_vector("move_left", "move_right", "move_backward", "move_forward")
		sprint_held = Input.is_action_pressed("sprint")
		crouch_held = Input.is_action_pressed("crouch")
		jump_pressed = Input.is_action_just_pressed("jump")

	_update_jump_timers(jump_pressed, delta)
	_apply_gravity(delta)
	_handle_crouch(crouch_held, delta)
	_update_sprint(sprint_held, input_dir)
	_handle_movement(input_dir, delta)
	_handle_jump()

	move_and_slide()

	_handle_landing(delta)
	_handle_stamina(sprint_held, delta)

func is_crouching() -> bool:
	return _is_crouching

func is_sprinting() -> bool:
	return _is_sprinting

func _is_dead() -> bool:
	return player_stats != null and player_stats.is_dead()

func _update_jump_timers(jump_pressed: bool, delta: float) -> void:
	if is_on_floor():
		_coyote_timer = coyote_time
	else:
		_coyote_timer = maxf(_coyote_timer - delta, 0.0)

	if jump_pressed:
		_jump_buffer_timer = jump_buffer_time
	else:
		_jump_buffer_timer = maxf(_jump_buffer_timer - delta, 0.0)

func _apply_gravity(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= gravity * delta

func _update_sprint(sprint_held: bool, input_dir: Vector2) -> void:
	var is_moving_forward: bool = input_dir.y > 0.1
	_is_sprinting = sprint_held and is_moving_forward and not _is_crouching and not _is_exhausted

func _handle_movement(input_dir: Vector2, delta: float) -> void:
	var move_dir: Vector3 = global_transform.basis * Vector3(input_dir.x, 0.0, -input_dir.y)
	move_dir.y = 0.0
	move_dir = move_dir.normalized() * minf(input_dir.length(), 1.0)

	var target_speed: float = walk_speed

	if _is_crouching:
		target_speed = crouch_speed
	elif _is_sprinting:
		target_speed = sprint_speed

	var accel_rate: float = air_control

	if is_on_floor():
		accel_rate = acceleration if move_dir != Vector3.ZERO else deceleration
	elif move_dir == Vector3.ZERO:
		return

	var target_velocity: Vector3 = move_dir * target_speed
	var weight: float = minf(accel_rate * delta, 1.0)

	velocity.x = lerpf(velocity.x, target_velocity.x, weight)
	velocity.z = lerpf(velocity.z, target_velocity.z, weight)

func _handle_jump() -> void:
	if _jump_buffer_timer > 0.0 and _coyote_timer > 0.0 and not _is_crouching:
		velocity.y = jump_force
		_jump_buffer_timer = 0.0
		_coyote_timer = 0.0
		on_jump.emit()

func _handle_landing(delta: float) -> void:
	var is_grounded: bool = is_on_floor()

	if _skip_next_land_check:
		_skip_next_land_check = false
	elif is_grounded and not _was_grounded and _air_time >= min_land_air_time:
		on_land.emit()
		_apply_fall_damage()

	if is_grounded:
		_air_time = 0.0
		_highest_y = global_position.y
	else:
		_air_time += delta
		_highest_y = maxf(_highest_y, global_position.y)

	_was_grounded = is_grounded

func _apply_fall_damage() -> void:
	if player_stats == null:
		return

	player_stats.apply_fall_damage(_highest_y - global_position.y)

func _handle_crouch(crouch_held: bool, delta: float) -> void:
	if _skip_next_crouch_update:
		_skip_next_crouch_update = false
		return

	if crouch_held:
		_is_crouching = true
	elif _is_crouching:
		_is_crouching = _is_ceiling_blocked()

	_apply_crouch_smooth(delta)

func _is_ceiling_blocked() -> bool:
	if ceiling_check == null:
		return false

	ceiling_check.force_shapecast_update()
	return ceiling_check.is_colliding()

func _get_target_height() -> float:
	var target_height: float = crouch_height if _is_crouching else normal_height

	if body_collider != null and body_collider.shape is CapsuleShape3D:
		target_height = maxf(target_height, body_collider.shape.radius * 2.0)

	return target_height

func _get_target_head_y() -> float:
	if _is_dead():
		return death_head_height

	return (crouch_height if _is_crouching else normal_height) * 0.85

func _apply_crouch_smooth(delta: float) -> void:
	var weight: float = minf(crouch_transition_speed * delta, 1.0)

	if body_collider != null and body_collider.shape is CapsuleShape3D:
		var capsule = body_collider.shape as CapsuleShape3D
		_set_capsule_height(lerpf(capsule.height, _get_target_height(), weight))

	if head_node != null:
		head_node.position.y = lerpf(head_node.position.y, _get_target_head_y(), weight)

func _apply_crouch_instant() -> void:
	if body_collider != null and body_collider.shape is CapsuleShape3D:
		_set_capsule_height(_get_target_height())

	if head_node != null:
		head_node.position = Vector3(0.0, _get_target_head_y(), 0.0)

func _set_capsule_height(new_height: float) -> void:
	var capsule = body_collider.shape as CapsuleShape3D
	capsule.height = new_height
	body_collider.position = Vector3(0.0, new_height * 0.5, 0.0)

func _handle_stamina(sprint_held: bool, delta: float) -> void:
	if player_stats == null:
		return

	if sprint_held:
		var horizontal_speed: float = Vector2(get_real_velocity().x, get_real_velocity().z).length()

		if _is_sprinting and horizontal_speed > 0.5:
			player_stats.drain_stamina(delta)

			if player_stats.current_stamina <= 0.0:
				_is_exhausted = true

		return

	player_stats.regen_stamina(delta)

	if player_stats.current_stamina >= player_stats.max_stamina:
		_is_exhausted = false

func get_save_id() -> String:
	return "PlayerMovement_ID"

func capture_state() -> Dictionary:
	return {
		"pos_x": global_position.x,
		"pos_y": global_position.y,
		"pos_z": global_position.z,
		"vel_x": velocity.x,
		"vel_y": velocity.y,
		"vel_z": velocity.z,
		"is_crouching": _is_crouching,
		"is_exhausted": _is_exhausted
	}

func restore_state(state: Dictionary) -> void:
	if state.has("pos_x") and state.has("pos_y") and state.has("pos_z"):
		global_position = Vector3(state["pos_x"], state["pos_y"], state["pos_z"])

	if state.has("vel_x") and state.has("vel_y") and state.has("vel_z"):
		velocity = Vector3(state["vel_x"], state["vel_y"], state["vel_z"])

	if state.has("is_crouching"):
		_is_crouching = state["is_crouching"]
		_apply_crouch_instant()
		_skip_next_crouch_update = true

	if state.has("is_exhausted"):
		_is_exhausted = state["is_exhausted"]

	_jump_buffer_timer = 0.0
	_coyote_timer = 0.0
	_air_time = 0.0
	_skip_next_land_check = true
	_highest_y = global_position.y
	reset_physics_interpolation()

func on_restore_complete() -> void:
	pass
