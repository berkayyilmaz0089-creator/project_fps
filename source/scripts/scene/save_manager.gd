extends Node

signal save_started
signal save_completed
signal save_failed
signal load_started
signal load_completed
signal load_failed

const SECRET_KEY: String = "project_fps_1234"
const SAVE_VERSION: int = 1
const MIN_LOADING_TIME: float = 0.5

var _directory_handler: SaveDirectoryHandler
var _save_animations: SaveAnimations
var _is_busy: bool = false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS

	_save_animations = SaveAnimations.new()
	add_child(_save_animations)
	
	_directory_handler = SaveDirectoryHandler.new()
	add_child(_directory_handler)
	
	_directory_handler.ensure_directory_exists()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("quick_save"):
		quick_save()
	elif event.is_action_pressed("quick_load"):
		quick_load()

func quick_save() -> void:
	var timestamp: String = Time.get_datetime_string_from_system().replace(":", "-")
	await save_game("QuickSave_" + timestamp)

func quick_load() -> void:
	var latest: String = _directory_handler.get_latest_save_file()

	if not latest.is_empty():
		await load_game(latest)

func save_game(save_name: String) -> void:
	if _is_busy:
		return

	_is_busy = true
	save_started.emit()

	var success: bool = _write_save(save_name)

	_save_animations.show_save_icon()
	await get_tree().create_timer(1.0).timeout
	_save_animations.hide_save_icon()

	_is_busy = false
	if success:
		save_completed.emit()
	else:
		save_failed.emit()

func load_game(file_name: String) -> void:
	if _is_busy:
		return

	var master_data: Dictionary = _read_save(file_name)

	if master_data.is_empty():
		load_failed.emit()
		return

	_is_busy = true
	load_started.emit()

	var was_paused: bool = get_tree().paused
	get_tree().paused = true

	await _save_animations.take_freeze_layer(true)

	await SceneManager.load_scene_for_save(master_data["scene_path"], master_data["saved_nodes"])
	await get_tree().create_timer(MIN_LOADING_TIME).timeout

	get_tree().paused = false
	await get_tree().create_timer(0.1).timeout

	_save_animations.show_loading_ui(false)
	_save_animations.delete_freeze_layer()

	var success: bool = SceneManager.get_active_scene_path() == master_data["scene_path"]

	if not success:
		get_tree().paused = was_paused

	_is_busy = false
	if success:
		load_completed.emit()
	else:
		load_failed.emit()

func _read_save(file_name: String) -> Dictionary:
	var file_path: String = _directory_handler.get_save_path(file_name)

	if not FileAccess.file_exists(file_path):
		push_error("Load failed: no file " + file_path)
		return {}

	var file: FileAccess = FileAccess.open_encrypted_with_pass(file_path, FileAccess.READ, SECRET_KEY)

	if file == null:
		push_error("Load failed: cannot open " + file_path)
		return {}

	var json: JSON = JSON.new()

	if json.parse(file.get_as_text()) != OK or not json.data is Dictionary:
		push_error("Load failed: broken file " + file_path)
		return {}

	var data: Dictionary = json.data

	if int(data.get("version", 0)) != SAVE_VERSION:
		push_error("Load failed: wrong save version")
		return {}

	if str(data.get("scene_path", "")).is_empty() or not data.get("saved_nodes") is Dictionary:
		push_error("Load failed: missing data")
		return {}

	return data
	
func _write_save(save_name: String) -> bool:
	var scene_path: String = SceneManager.get_active_scene_path()

	if scene_path.is_empty():
		push_error("Save failed: no active scene")
		return false

	var master_data: Dictionary = {
		"version": SAVE_VERSION,
		"timestamp": Time.get_datetime_string_from_system(),
		"scene_path": scene_path,
		"saved_nodes": SceneManager.get_registry_data()
	}

	_directory_handler.ensure_directory_exists()

	var file_path: String = _directory_handler.get_save_path(save_name)
	var temp_path: String = _directory_handler.get_temp_path(save_name)
	var file: FileAccess = FileAccess.open_encrypted_with_pass(temp_path, FileAccess.WRITE, SECRET_KEY)

	if file == null:
		push_error("Save failed: cannot open " + temp_path)
		return false

	file.store_string(JSON.stringify(master_data))
	var write_error: Error = file.get_error()
	file.close()

	if write_error != OK or DirAccess.rename_absolute(temp_path, file_path) != OK:
		push_error("Save failed: cannot write " + file_path)
		return false

	_directory_handler.manage_saves()
	return true
