class_name SaveDirectoryHandler
extends Node

const SAVE_DIR: String = "user://GameSaveData"
const MAX_SAVE_FILES: int = 200

func ensure_directory_exists() -> void:
	if not DirAccess.dir_exists_absolute(SAVE_DIR):
		DirAccess.make_dir_recursive_absolute(SAVE_DIR)

func manage_saves() -> void:
	var files: Array[Dictionary] = get_save_files()

	while files.size() > MAX_SAVE_FILES:
		var oldest: Dictionary = files.pop_back()
		DirAccess.remove_absolute(oldest["path"])

func get_save_files() -> Array[Dictionary]:
	ensure_directory_exists()
	var file_list: Array[Dictionary] = []

	for file_name in DirAccess.get_files_at(SAVE_DIR):
		if file_name.ends_with(".sav"):
			var full_path: String = SAVE_DIR + "/" + file_name

			file_list.append({
				"name": file_name,
				"path": full_path,
				"time": FileAccess.get_modified_time(full_path)
			})

	file_list.sort_custom(_is_newer)
	return file_list

func get_latest_save_file() -> String:
	var files: Array[Dictionary] = get_save_files()

	if files.is_empty():
		return ""

	return files[0]["name"]

func get_save_path(file_name: String) -> String:
	if not file_name.ends_with(".sav"):
		file_name += ".sav"

	return SAVE_DIR + "/" + file_name

func get_temp_path(file_name: String) -> String:
	return get_save_path(file_name) + ".tmp"

func _is_newer(a: Dictionary, b: Dictionary) -> bool:
	if a["time"] == b["time"]:
		return a["name"] > b["name"]

	return a["time"] > b["time"]
