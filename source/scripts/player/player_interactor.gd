class_name PlayerInteractor
extends Node3D

signal interacted(target)

const MAX_PARENT_STEPS: int = 4

@export_group("Interaction Settings")
@export_flags_3d_physics var interact_layer_mask: int = 1
@export_flags_3d_physics var obstruction_layer_mask: int = 1
@export var interact_range: float = 1.75

@export_group("References")
@export var player_camera: Camera3D
@export var player_body: CharacterBody3D

func _ready() -> void:
	add_to_group("player_input")

func set_input_enabled(value: bool) -> void:
	set_process_unhandled_input(value)

func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("interact"):
		return

	if get_tree().get_first_node_in_group("holding_object") != null:
		return

	if _try_interact():
		get_viewport().set_input_as_handled()

func _try_interact() -> bool:
	var target: Node = _find_target()

	if target == null:
		return false

	target.interact(self)
	interacted.emit(target)
	return true

func _find_target() -> Node:
	var start: Vector3 = player_camera.global_position
	var end: Vector3 = start + (-player_camera.global_transform.basis.z * interact_range)

	var query = PhysicsRayQueryParameters3D.create(start, end, interact_layer_mask | obstruction_layer_mask)

	if player_body != null:
		query.exclude = [player_body.get_rid()]

	var result: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)

	if result.is_empty():
		return null

	var collider = result["collider"]

	if not (collider is CollisionObject3D):
		return null

	if (collider.collision_layer & interact_layer_mask) == 0:
		return null

	return _find_interactable(collider)

func _find_interactable(start_node: Node) -> Node:
	var current: Node = start_node

	for step in MAX_PARENT_STEPS:
		if current == null:
			return null

		if current.has_method("interact"):
			return current

		current = current.get_parent()

	return null
