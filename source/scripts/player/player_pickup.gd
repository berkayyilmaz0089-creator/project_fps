class_name PlayerPickup
extends Node3D

@export_group("Pickup Settings")
@export_flags_3d_physics var pickup_layer_mask: int = 1
@export_flags_3d_physics var obstruction_layer_mask: int = 1
@export var pickup_range: float = 1.5
@export var hold_distance: float = 1.5
@export var max_hold_distance: float = 3.0
@export var pull_force: float = 300.0
@export var base_throw_speed: float = 5.0
@export var mass_speed_penalty: float = 2.0
@export var max_hold_speed: float = 1.0          # Tutulan objenin maksimum hızı
@export var max_hold_angular_speed: float = 1.0

@export_group("References")
@export var player_camera: Camera3D
@export var body_collider: CollisionShape3D

var _pickup_ray: RayCast3D
var _hold_point: Node3D
var _obstruction_cast: ShapeCast3D
var _held_object: RigidBody3D
var _is_holding: bool = false

var _pending_hold_id: String = ""

func _ready() -> void:
	if player_camera == null:
		set_process_unhandled_input(false)
		set_physics_process(false)
		return

	_hold_point = Node3D.new()
	_hold_point.position = Vector3(0, 0, -hold_distance)
	player_camera.add_child(_hold_point)

	_pickup_ray = RayCast3D.new()
	_pickup_ray.target_position = Vector3(0, 0, -pickup_range)
	_pickup_ray.collision_mask = pickup_layer_mask
	_pickup_ray.collide_with_areas = false
	_pickup_ray.collide_with_bodies = true
	player_camera.add_child(_pickup_ray)

	_obstruction_cast = ShapeCast3D.new()
	var sphere = SphereShape3D.new()
	sphere.radius = 0.2
	_obstruction_cast.shape = sphere
	_obstruction_cast.target_position = Vector3(0, 0, -hold_distance)
	_obstruction_cast.collision_mask = obstruction_layer_mask
	_obstruction_cast.enabled = false
	player_camera.add_child(_obstruction_cast)

	set_physics_process(false)

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("interact"):
		if _is_holding:
			_drop_object()
		else:
			_try_pickup()
	elif event.is_action_pressed("primary_use") and _is_holding:
		_throw_object()

func _physics_process(delta: float) -> void:
	if not _is_holding or not is_instance_valid(_held_object):
		_drop_object()
		return

	_obstruction_cast.force_shapecast_update()

	if _obstruction_cast.is_colliding():
		_hold_point.position = _hold_point.position.lerp(Vector3(0, 0, -0.5), delta * 5.0)
	else:
		_hold_point.position = _hold_point.position.lerp(Vector3(0, 0, -hold_distance), delta * 5.0)

	if _is_too_far_away():
		_drop_object()
		return

	_calculate_dynamic_distance()

	var direction: Vector3 = _hold_point.global_position - _held_object.global_position
	var distance: float = direction.length()

	if distance > 0.1:
		var force_multiplier: float = clamp(distance * pull_force, 0.0, 500.0)
		_held_object.apply_central_force(direction.normalized() * force_multiplier)
		_held_object.linear_velocity = _held_object.linear_velocity.lerp(Vector3.ZERO, delta * 15.0)
		_held_object.angular_velocity = Vector3.ZERO

	# Hız sınırlaması: kamera dönerken obje fırlamasın
	_clamp_held_velocity()

func _clamp_held_velocity() -> void:
	if not is_instance_valid(_held_object):
		return

	var max_speed_sq: float = max_hold_speed * max_hold_speed
	if _held_object.linear_velocity.length_squared() > max_speed_sq:
		_held_object.linear_velocity = _held_object.linear_velocity.normalized() * max_hold_speed

	var max_ang_sq: float = max_hold_angular_speed * max_hold_angular_speed
	if _held_object.angular_velocity.length_squared() > max_ang_sq:
		_held_object.angular_velocity = _held_object.angular_velocity.normalized() * max_hold_angular_speed

func _is_too_far_away() -> bool:
	if not is_instance_valid(_held_object):
		return true

	return _held_object.global_position.distance_to(player_camera.global_position) > max_hold_distance

func _try_pickup() -> void:
	_pickup_ray.force_raycast_update()

	if not _pickup_ray.is_colliding():
		return

	var collider = _pickup_ray.get_collider()

	if not (collider is RigidBody3D) or not is_instance_valid(collider):
		return

	if (collider.collision_layer & pickup_layer_mask) == 0:
		return

	if _is_standing_on_object(collider):
		return

	_grab_object(collider)

func _grab_object(body: RigidBody3D) -> void:
	_held_object = body

	if _held_object.has_method("set_held"):
		_held_object.set_held(true)
	else:
		_held_object.gravity_scale = 0.0
		_held_object.linear_damp = 20.0
		_held_object.angular_damp = 20.0
		_held_object.lock_rotation = true

	_is_holding = true
	_obstruction_cast.enabled = true
	set_physics_process(true)

func _drop_object() -> void:
	if is_instance_valid(_held_object):
		if _held_object.has_method("set_held"):
			_held_object.set_held(false)
		else:
			_held_object.gravity_scale = 1.0
			_held_object.linear_damp = 0.0
			_held_object.angular_damp = 0.0
			_held_object.lock_rotation = false

		_held_object.angular_velocity = Vector3.ZERO

	_held_object = null
	_is_holding = false
	_obstruction_cast.enabled = false
	set_physics_process(false)

func _throw_object() -> void:
	if not is_instance_valid(_held_object):
		return

	var throw_target: RigidBody3D = _held_object
	var mass: float = throw_target.mass

	_drop_object()

	var forward: Vector3 = -player_camera.global_transform.basis.z
	var mass_factor: float = max(1.0 - (mass * mass_speed_penalty / 10.0), 0.1)
	var final_speed: float = base_throw_speed * mass_factor

	throw_target.linear_velocity = forward * final_speed

func _calculate_dynamic_distance() -> void:
	var ray_start: Vector3 = player_camera.global_position
	var ray_end: Vector3 = ray_start + (-player_camera.global_transform.basis.z * max_hold_distance)

	var space_state = get_world_3d().direct_space_state
	var query = PhysicsRayQueryParameters3D.create(ray_start, ray_end)
	query.collision_mask = obstruction_layer_mask

	var result = space_state.intersect_ray(query)

	if result.is_empty():
		return

	var wall_distance: float = ray_start.distance_to(result["position"])
	var target_distance: float = clamp(wall_distance - 0.3, 0.5, hold_distance)
	_hold_point.position = Vector3(0, 0, -target_distance)

func _is_standing_on_object(body: RigidBody3D) -> bool:
	if body_collider == null:
		return false

	var start: Vector3 = global_position
	var end: Vector3 = start + Vector3.DOWN * 0.2

	var space_state = get_world_3d().direct_space_state
	var query = PhysicsRayQueryParameters3D.create(start, end)
	query.collision_mask = pickup_layer_mask

	var result = space_state.intersect_ray(query)

	if result.is_empty():
		return false

	return result["collider"] == body

func get_held_object() -> RigidBody3D:
	if is_instance_valid(_held_object):
		return _held_object

	return null

func force_hold_object(body: RigidBody3D) -> void:
	if _is_holding or body == null or not is_instance_valid(body):
		return

	_grab_object(body)

func get_save_id() -> String:
	return "PlayerPickup_ID"

func get_object_scene_path() -> String:
	return scene_file_path

func capture_state() -> Dictionary:
	var state: Dictionary = {
		"is_holding": _is_holding
	}

	if _is_holding and is_instance_valid(_held_object) and _held_object.has_method("get_save_id"):
		state["held_object_id"] = _held_object.get_save_id()

	return state

func restore_state(state: Dictionary) -> void:
	_pending_hold_id = ""

	if state.get("is_holding", false) and state.has("held_object_id"):
		_pending_hold_id = state["held_object_id"]

func on_restore_complete() -> void:
	if _pending_hold_id.is_empty():
		return

	var held_id: String = _pending_hold_id
	_pending_hold_id = ""

	for node in get_tree().get_nodes_in_group("saveable"):
		if not (node is RigidBody3D) or not node.has_method("get_save_id"):
			continue

		if node.get_save_id() == held_id:
			force_hold_object(node)
			break
