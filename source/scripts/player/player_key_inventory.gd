class_name PlayerKeyInventory
extends Node

signal keys_changed

var _key_ids: Array[int] = []

func _ready() -> void:
	add_to_group("player_key_inventory")

static func find_in_tree(tree: SceneTree) -> PlayerKeyInventory:
	return tree.get_first_node_in_group("player_key_inventory") as PlayerKeyInventory

func add_key(key_id: int) -> void:
	if _key_ids.has(key_id):
		return

	_key_ids.append(key_id)
	keys_changed.emit()

func remove_key(key_id: int) -> void:
	if not _key_ids.has(key_id):
		return

	_key_ids.erase(key_id)
	keys_changed.emit()

func has_key(key_id: int) -> bool:
	return _key_ids.has(key_id)

func get_keys() -> Array[int]:
	return _key_ids.duplicate()

func get_save_id() -> String:
	return "PlayerKeyInventory_ID"

func capture_state() -> Dictionary:
	return {
		"key_ids": _key_ids.duplicate()
	}

func restore_state(state: Dictionary) -> void:
	_key_ids.clear()

	for saved_id in state.get("key_ids", []):
		_key_ids.append(int(saved_id))

	keys_changed.emit()

func on_restore_complete() -> void:
	pass
