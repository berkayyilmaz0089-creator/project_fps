class_name InteractiveKey
extends Node3D

signal collected(key_id)

@export_group("Settings")
@export var key_id: int = 0

@export_group("Audio")
@export var pickup_sound: AudioStream

@export_group("References")
@export var audio_player: AudioStreamPlayer3D

@export_group("Save Settings")
@export var custom_save_id: String = ""

var _save_id: String = ""
var _is_collected: bool = false
var _original_data: Dictionary = {}

func _ready() -> void:
	audio_player.process_mode = Node.PROCESS_MODE_ALWAYS

func interact(_interactor: Node = null) -> void:
	if _is_collected:
		return

	var inventory: PlayerKeyInventory = PlayerKeyInventory.find_in_tree(get_tree())

	if inventory == null:
		return

	inventory.add_key(key_id)
	_play_pickup_sound()
	_set_collected(true)
	collected.emit(key_id)

func _play_pickup_sound() -> void:
	if pickup_sound == null:
		return

	audio_player.stream = pickup_sound
	audio_player.play()

func is_collected() -> bool:
	return _is_collected

func _set_collected(value: bool) -> void:
	_is_collected = value
	visible = not value

	set_process(not value)
	set_physics_process(not value)

	if value:
		process_mode = Node.PROCESS_MODE_DISABLED
	else:
		process_mode = Node.PROCESS_MODE_INHERIT

	for body in _get_collision_objects():
		_set_body_enabled(body, not value)

func _get_collision_objects() -> Array[CollisionObject3D]:
	var result: Array[CollisionObject3D] = []
	var this_node: Node = self

	if this_node is CollisionObject3D:
		result.append(this_node)

	for child in find_children("*", "CollisionObject3D", true, false):
		result.append(child)

	return result

func _set_body_enabled(body: CollisionObject3D, is_enabled: bool) -> void:
	if not _original_data.has(body):
		_original_data[body] = {
			"layer": body.collision_layer,
			"mask": body.collision_mask,
			"freeze": body is RigidBody3D and body.freeze
		}

	var saved: Dictionary = _original_data[body]

	body.set_deferred("collision_layer", saved["layer"] if is_enabled else 0)
	body.set_deferred("collision_mask", saved["mask"] if is_enabled else 0)

	if body is RigidBody3D:
		body.set_deferred("freeze", saved["freeze"] if is_enabled else true)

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
		"is_collected": _is_collected
	}

func restore_state(state: Dictionary) -> void:
	_set_collected(state.get("is_collected", false))

func on_restore_complete() -> void:
	pass
