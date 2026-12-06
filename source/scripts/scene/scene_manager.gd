extends Node

signal scene_transition_started
signal scene_transition_completed
signal scene_transition_failed

const COOLDOWN_MSEC: int = 500
const SAVEABLE_GROUP: String = "saveable"
const POINT_GROUP: String = "transition_points"

var _scene_pool: Dictionary = {}
var _pool_order: Array[String] = []
var _data_registry: Dictionary = {}
var _is_transitioning: bool = false
var _cooldown_end_msec: int = 0

var _save_animations: SaveAnimations

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS

	_save_animations = SaveAnimations.new()
	add_child(_save_animations)

func is_transitioning() -> bool:
	return _is_transitioning

func can_transition() -> bool:
	return not _is_transitioning and Time.get_ticks_msec() >= _cooldown_end_msec

func get_active_scene_path() -> String:
	var scene: Node = get_tree().current_scene

	if scene == null:
		return ""

	return scene.scene_file_path

func reset_game_data() -> void:
	_data_registry.clear()
	_clear_all_scenes()

func load_scene_async(target_scene_path: String, target_point_id: String, source_position: Vector3, transition_volume: Area3D, player_body: Node3D) -> void:
	if not can_transition():
		return

	var target_path: String = _to_resource_path(target_scene_path)
	var old_scene: Node = get_tree().current_scene

	if old_scene == null or target_path.is_empty() or target_path == old_scene.scene_file_path:
		return

	_is_transitioning = true
	scene_transition_started.emit()

	await get_tree().physics_frame

	var carried: Array[Node3D] = _get_carried_bodies(transition_volume, player_body)
	var is_new_scene: bool = not _scene_pool.has(target_path)

	get_tree().paused = true
	_save_animations.show_loading_ui(true)
	await _save_animations.take_freeze_layer(is_new_scene)

	var new_scene: Node = await _get_or_load_scene(target_path)

	if new_scene == null:
		push_error("Cannot load scene: " + target_path)
		_end_transition()
		scene_transition_failed.emit()
		return

	_capture_scene_data(old_scene)

	var moved: Array[Dictionary] = []
	var carried_ids: Dictionary = {}

	for body in carried:
		for saveable in _get_subtree_saveables(body):
			carried_ids[saveable.get_save_id()] = true

		moved.append({"node": body, "offset": body.global_position - source_position, "linear_velocity": _get_linear_velocity(body), "angular_velocity": body.angular_velocity if body is RigidBody3D else Vector3.ZERO})

		body.get_parent().remove_child(body)

	_put_scene_to_sleep(old_scene)
	_activate_scene(new_scene)

	if is_new_scene:
		_apply_registry_data(new_scene, carried_ids)

	var target_point: Node3D = _find_transition_point(new_scene, target_point_id)

	if target_point == null:
		push_warning("No transition point with id: " + target_point_id)

	for data in moved:
		_place_moved_body(new_scene, target_point, data)

	await get_tree().physics_frame

	_capture_scene_data(new_scene)
	_end_transition()
	scene_transition_completed.emit()

func load_scene_for_save(target_scene_path: String, saved_nodes_dict: Dictionary) -> void:
	if _is_transitioning:
		return

	_is_transitioning = true

	_clear_all_scenes()
	_data_registry = saved_nodes_dict.duplicate(true)

	var new_scene: Node = await _get_or_load_scene(_to_resource_path(target_scene_path))

	if new_scene != null:
		_activate_scene(new_scene)
		_apply_registry_data(new_scene, {})
		await get_tree().process_frame
		await get_tree().physics_frame
	else:
		push_error("Cannot load scene: " + target_scene_path)

	_is_transitioning = false
	_cooldown_end_msec = Time.get_ticks_msec() + COOLDOWN_MSEC

func _end_transition() -> void:
	get_tree().paused = false
	_save_animations.show_loading_ui(false)
	_save_animations.delete_freeze_layer()
	_is_transitioning = false
	_cooldown_end_msec = Time.get_ticks_msec() + COOLDOWN_MSEC

func _get_carried_bodies(transition_volume: Area3D, player_body: Node3D) -> Array[Node3D]:
	var body_set: Dictionary = {player_body: true}
	var ordered: Array[Node3D] = [player_body]

	for saveable in _get_subtree_saveables(player_body):
		if saveable.has_method("get_transition_bodies"):
			for extra_body in saveable.get_transition_bodies():
				if not body_set.has(extra_body):
					body_set[extra_body] = true
					ordered.append(extra_body)

	if transition_volume != null:
		for body in transition_volume.get_saveable_bodies():
			if not body_set.has(body):
				body_set[body] = true
				ordered.append(body)

	var result: Array[Node3D] = []

	for body in ordered:
		var parent: Node = body.get_parent()
		var is_child_of_carried: bool = false

		while parent != null:
			if body_set.has(parent):
				is_child_of_carried = true
				break

			parent = parent.get_parent()

		if not is_child_of_carried:
			result.append(body)

	return result

func _get_linear_velocity(body: Node3D) -> Vector3:
	if body is CharacterBody3D:
		return body.velocity

	if body is RigidBody3D:
		return body.linear_velocity

	return Vector3.ZERO

func _place_moved_body(scene: Node, target_point: Node3D, data: Dictionary) -> void:
	var body: Node3D = data["node"]
	scene.add_child(body)

	if target_point != null:
		body.global_position = target_point.global_position + data["offset"]

	if body is CharacterBody3D:
		body.velocity = data["linear_velocity"]
	elif body is RigidBody3D:
		body.linear_velocity = data["linear_velocity"]
		body.angular_velocity = data["angular_velocity"]

	body.reset_physics_interpolation()

	for saveable in _get_subtree_saveables(body):
		if saveable.has_method("on_restore_complete"):
			saveable.on_restore_complete()

func _find_transition_point(scene: Node, point_id: String) -> Node3D:
	for point in get_tree().get_nodes_in_group(POINT_GROUP):
		if scene.is_ancestor_of(point) and point.get("point_id") == point_id:
			return point

	return null

func _is_saveable(node: Node) -> bool:
	if not node.is_in_group(SAVEABLE_GROUP):
		return false

	if not node.has_method("get_save_id") or not node.has_method("capture_state") or not node.has_method("restore_state"):
		return false

	return not node.get_save_id().is_empty()

func _get_scene_saveables(scene: Node) -> Array[Node]:
	var result: Array[Node] = []

	for node in get_tree().get_nodes_in_group(SAVEABLE_GROUP):
		if (node == scene or scene.is_ancestor_of(node)) and _is_saveable(node):
			result.append(node)

	return result

func _get_subtree_saveables(root_node: Node) -> Array[Node]:
	var result: Array[Node] = []

	if _is_saveable(root_node):
		result.append(root_node)

	for child in root_node.find_children("*", "", true, false):
		if _is_saveable(child):
			result.append(child)

	return result

func destroy_saveable(node: Node) -> void:
	var scene: Node = get_tree().current_scene

	if scene != null:
		for saveable in _get_subtree_saveables(node):
			_data_registry[saveable.get_save_id()] = {"_scene_path": scene.scene_file_path, "_removed": true}

	_remove_node(node)

func get_registry_data() -> Dictionary:
	if not _is_transitioning and get_tree().current_scene != null:
		_capture_scene_data(get_tree().current_scene)

	return _data_registry.duplicate(true)

func _capture_scene_data(scene: Node) -> void:
	var scene_path: String = scene.scene_file_path

	for node in _get_scene_saveables(scene):
		var state: Dictionary = node.capture_state()
		state["_scene_path"] = scene_path
		state["_removed"] = false

		if node != scene:
			var object_path: String = node.scene_file_path

			if object_path.is_empty() and node.has_method("get_object_scene_path"):
				object_path = node.get_object_scene_path()

			if not object_path.is_empty():
				state["_object_scene_path"] = object_path

			_add_parent_info(state, node, scene)

		_data_registry[node.get_save_id()] = state

func _add_parent_info(state: Dictionary, node: Node, scene: Node) -> void:
	var parent: Node = node.get_parent()
	var anchor: Node = parent

	while anchor != null and anchor != scene and not _is_saveable(anchor):
		anchor = anchor.get_parent()

	if anchor == null or anchor == scene:
		anchor = scene
		state["_parent_id"] = ""
	else:
		state["_parent_id"] = anchor.get_save_id()

	state["_parent_path"] = str(anchor.get_path_to(parent))

func _apply_registry_data(scene: Node, carried_ids: Dictionary) -> void:
	var scene_path: String = scene.scene_file_path
	var live: Dictionary = {}
	var restored: Array[Node] = []
	var to_remove: Array[Node] = []

	for node in _get_scene_saveables(scene):
		var id: String = node.get_save_id()

		if carried_ids.has(id) or _is_gone_from_scene(id, scene_path):
			to_remove.append(node)
			continue

		if live.has(id):
			push_warning("Duplicate save id: " + id)

		live[id] = node

		if _data_registry.has(id):
			node.restore_state(_data_registry[id])
			restored.append(node)

	for node in to_remove:
		_remove_node(node)

	var pending: Dictionary = {}

	for id in _data_registry:
		var state: Dictionary = _data_registry[id]

		if live.has(id) or carried_ids.has(id) or state.get("_removed", false):
			continue

		if state.get("_scene_path", "") == scene_path and state.has("_object_scene_path"):
			pending[id] = true

	var made_progress: bool = true

	while made_progress and not pending.is_empty():
		made_progress = false

		for id in pending.keys():
			var state: Dictionary = _data_registry[id]

			if pending.has(state.get("_parent_id", "")):
				continue

			pending.erase(id)
			made_progress = true
			_spawn_saved_object(scene, id, live, restored)

	for id in pending.keys():
		_spawn_saved_object(scene, id, live, restored)

	for node in restored:
		_move_to_saved_parent(scene, node, live)

	for node in restored:
		if node.has_method("on_restore_complete"):
			node.on_restore_complete()

func _is_gone_from_scene(id: String, scene_path: String) -> bool:
	var state = _data_registry.get(id)

	if state == null:
		return false

	return state.get("_removed", false) or state.get("_scene_path", "") != scene_path

func _spawn_saved_object(scene: Node, id: String, live: Dictionary, restored: Array[Node]) -> void:
	if live.has(id):
		return

	var state: Dictionary = _data_registry[id]
	var packed: PackedScene = load(state["_object_scene_path"]) as PackedScene

	if packed == null:
		return

	var new_node: Node = packed.instantiate()

	if new_node.has_method("set_save_id"):
		new_node.set_save_id(id)
	elif "custom_save_id" in new_node:
		new_node.custom_save_id = id
	else:
		push_warning("Cannot respawn object without set_save_id or custom_save_id: " + id)
		new_node.free()
		return

	var parent: Node = _find_saved_parent(scene, state, live)

	if parent == null:
		parent = scene

	parent.add_child(new_node)

	for saveable in _get_subtree_saveables(new_node):
		var saveable_id: String = saveable.get_save_id()
		live[saveable_id] = saveable

		if _data_registry.has(saveable_id):
			saveable.restore_state(_data_registry[saveable_id])
			restored.append(saveable)

func _find_saved_parent(scene: Node, state: Dictionary, live: Dictionary) -> Node:
	var anchor: Node = scene
	var parent_id: String = state.get("_parent_id", "")

	if not parent_id.is_empty():
		anchor = live.get(parent_id)

		if anchor == null or not is_instance_valid(anchor):
			return null

	return anchor.get_node_or_null(NodePath(state.get("_parent_path", ".")))

func _move_to_saved_parent(scene: Node, node: Node, live: Dictionary) -> void:
	if node == scene or not is_instance_valid(node) or not node.is_inside_tree():
		return

	var state: Dictionary = _data_registry[node.get_save_id()]

	if not state.has("_parent_id"):
		return

	var parent: Node = _find_saved_parent(scene, state, live)

	if parent == null or parent == node.get_parent() or parent == node or node.is_ancestor_of(parent):
		return

	node.reparent(parent, true)

func _remove_node(node: Node) -> void:
	if node.get_parent() != null:
		node.get_parent().remove_child(node)

	node.queue_free()

func _activate_scene(scene: Node) -> void:
	_scene_pool.erase(scene.scene_file_path)
	_pool_order.erase(scene.scene_file_path)
	get_tree().root.add_child(scene)
	get_tree().current_scene = scene

func _put_scene_to_sleep(scene: Node) -> void:
	var scene_path: String = scene.scene_file_path

	get_tree().root.remove_child(scene)
	_scene_pool[scene_path] = scene
	_pool_order.erase(scene_path)
	_pool_order.append(scene_path)

func _clear_all_scenes() -> void:
	var current_scene: Node = get_tree().current_scene

	if current_scene != null:
		_remove_node(current_scene)

	for scene in _scene_pool.values():
		if is_instance_valid(scene):
			scene.free()

	_scene_pool.clear()
	_pool_order.clear()

func _to_resource_path(path: String) -> String:
	if path.begins_with("uid://"):
		var uid: int = ResourceUID.text_to_id(path)

		if ResourceUID.has_id(uid):
			return ResourceUID.get_id_path(uid)

		return ""

	return path

func _get_or_load_scene(scene_path: String) -> Node:
	if _scene_pool.has(scene_path) and is_instance_valid(_scene_pool[scene_path]):
		return _scene_pool[scene_path]

	if ResourceLoader.load_threaded_request(scene_path) != OK:
		return null

	while ResourceLoader.load_threaded_get_status(scene_path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		await get_tree().process_frame

	if ResourceLoader.load_threaded_get_status(scene_path) != ResourceLoader.THREAD_LOAD_LOADED:
		return null

	var packed: PackedScene = ResourceLoader.load_threaded_get(scene_path) as PackedScene

	if packed == null:
		return null

	return packed.instantiate()
