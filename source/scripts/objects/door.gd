class_name Door
extends Node3D

@export_group("Door Settings")
@export_range(-180.0, 180.0, 1.0) var open_angle: float = 90.0
@export var open_speed: float = 120.0

@export_group("Push Settings")
@export_flags_3d_physics var push_layer_mask: int = 1
@export var push_force: float = 30.0

@export_group("Lock Settings")
@export var needs_key: bool = false
@export var key_id: int = 0

@export_group("Audio")
@export var open_sound: AudioStream
@export var close_sound: AudioStream
@export var locked_sound: AudioStream

@export_group("References")
@export var hinge: Node3D
@export var door_collision: Node3D
@export var push_area: Area3D
@export var audio_player: AudioStreamPlayer3D

@export_group("Save Settings")
@export var custom_save_id: String = ""

var _save_id: String = ""
var _is_open: bool = false
var _is_locked: bool = false
var _current_angle: float = 0.0
var _closed_rotation_y: float = 0.0
var _play_open_sound_next: bool = false
var _move_collision: bool = false
var _has_pending_restore: bool = false
var _collision_offset: Transform3D = Transform3D.IDENTITY

func _ready() -> void:
	if not _has_pending_restore:
		_is_locked = needs_key

	if audio_player == null:
		audio_player = AudioStreamPlayer3D.new()
		add_child(audio_player)

	if hinge != null:
		_closed_rotation_y = hinge.rotation.y

		if door_collision != null and not hinge.is_ancestor_of(door_collision):
			_move_collision = true
			_collision_offset = hinge.global_transform.affine_inverse() * door_collision.global_transform

	set_physics_process(false)

	if _has_pending_restore:
		_has_pending_restore = false
		_apply_restored_state()

func _physics_process(delta: float) -> void:
	var target_angle: float = _get_target_angle()

	if not is_equal_approx(_current_angle, target_angle):
		if _play_open_sound_next:
			_play_open_sound_next = false
			_play_sound(open_sound)

		var old_angle: float = _current_angle
		_current_angle = move_toward(_current_angle, target_angle, open_speed * delta)
		_apply_angle()
		_push_nearby_bodies(_current_angle - old_angle, delta)

	if is_equal_approx(_current_angle, target_angle):
		set_physics_process(false)

		if not _is_open:
			_play_sound(close_sound)

func interact(_interactor: Node = null) -> void:
	if hinge == null:
		return

	if _is_locked and not _try_unlock():
		_play_sound(locked_sound)
		return

	if _is_open:
		close_door()
	else:
		open_door()

func open_door() -> void:
	if _is_open or hinge == null:
		return

	_is_open = true
	_play_open_sound_next = true
	set_physics_process(true)

func close_door() -> void:
	if not _is_open or hinge == null:
		return

	_is_open = false
	_play_open_sound_next = false
	set_physics_process(true)

func unlock() -> void:
	_is_locked = false

func lock() -> void:
	_is_locked = true

func is_open() -> bool:
	return _is_open

func is_locked() -> bool:
	return _is_locked

func _try_unlock() -> bool:
	var inventory: PlayerKeyInventory = PlayerKeyInventory.find_in_tree(get_tree())

	if inventory == null or not inventory.has_key(key_id):
		return false

	_is_locked = false
	return true

func _push_nearby_bodies(angle_change: float, delta: float) -> void:
	if push_area == null or hinge == null or delta <= 0.0:
		return

	var axis: Vector3 = hinge.global_transform.basis.y.normalized()
	var turn_speed: float = deg_to_rad(angle_change / delta)

	for body in push_area.get_overlapping_bodies():
		if not (body is RigidBody3D):
			continue

		if (body.collision_layer & push_layer_mask) == 0:
			continue

		var offset: Vector3 = body.global_position - hinge.global_position
		offset -= axis * offset.dot(axis)

		if offset.is_zero_approx():
			continue

		var push_direction: Vector3 = axis.cross(offset).normalized() * signf(turn_speed)
		var wanted_speed: float = absf(turn_speed) * offset.length()
		var missing_speed: float = wanted_speed - body.linear_velocity.dot(push_direction)

		if missing_speed <= 0.0:
			continue

		body.sleeping = false
		body.apply_central_impulse(push_direction * minf(missing_speed, push_force * delta) * body.mass)

func _get_target_angle() -> float:
	if _is_open:
		return open_angle

	return 0.0

func _apply_angle() -> void:
	hinge.rotation.y = _closed_rotation_y + deg_to_rad(_current_angle)

	if _move_collision:
		door_collision.global_transform = hinge.global_transform * _collision_offset

func _play_sound(sound: AudioStream) -> void:
	if sound == null:
		return

	audio_player.stream = sound
	audio_player.play()

func get_save_id() -> String:
	if not _save_id.is_empty():
		return _save_id

	if not custom_save_id.is_empty():
		_save_id = custom_save_id
	elif owner != null and not owner.scene_file_path.is_empty():
		_save_id = owner.scene_file_path + "/" + str(owner.get_path_to(self))
	else:
		return name

	return _save_id

func capture_state() -> Dictionary:
	return {
		"is_open": _is_open,
		"angle": _current_angle,
		"is_locked": _is_locked
	}

func restore_state(state: Dictionary) -> void:
	_is_open = state.get("is_open", false)
	_current_angle = state.get("angle", 0.0)
	_is_locked = state.get("is_locked", needs_key)
	_play_open_sound_next = false

	if is_node_ready():
		_apply_restored_state()
	else:
		_has_pending_restore = true

func _apply_restored_state() -> void:
	if hinge == null:
		return

	_apply_angle()
	set_physics_process(not is_equal_approx(_current_angle, _get_target_angle()))

func on_restore_complete() -> void:
	pass
