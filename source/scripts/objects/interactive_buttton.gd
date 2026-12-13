class_name InteractiveButton
extends Node3D

signal on_open
signal on_close

enum ButtonType
{
	ONCE,
	TOGGLE
}

@export_group("Button Settings")
@export var button_type: ButtonType = ButtonType.TOGGLE
@export var is_open: bool = false
@export var press_offset: Vector3 = Vector3(0.0, 0.0, -0.03)
@export var move_time: float = 0.15

@export_group("Lock Settings")
@export var needs_key: bool = false
@export var key_id: int = 0

@export_group("Audio Settings")
@export var open_sound: AudioStream
@export var close_sound: AudioStream
@export var locked_sound: AudioStream

@export_group("References")
@export var moving_part: Node3D
@export var audio_player: AudioStreamPlayer3D

@export_group("Save Settings")
@export var custom_save_id: String = ""

var _start_open: bool = false
var _save_id: String = ""
var _is_used: bool = false
var _is_locked: bool = false
var _replay_signal: bool = false
var _closed_position: Vector3 = Vector3.ZERO
var _tween: Tween

func _ready() -> void:
	add_to_group("saveable")

	if audio_player == null:
		audio_player = AudioStreamPlayer3D.new()
		add_child(audio_player)

	_start_open = is_open
	_is_locked = needs_key

	if moving_part != null:
		_closed_position = moving_part.position
		_apply_position_instant()

func interact(_interactor: Node = null) -> void:
	if button_type == ButtonType.ONCE and _is_used:
		return

	if _is_locked and not _try_unlock():
		_play_sound(locked_sound)
		return

	_is_used = true
	_set_open(not is_open)

func unlock() -> void:
	_is_locked = false

func lock() -> void:
	_is_locked = true

func _set_open(value: bool) -> void:
	is_open = value
	_move_part()

	if is_open:
		_play_sound(open_sound)
		on_open.emit()
	else:
		_play_sound(close_sound)
		on_close.emit()

func _try_unlock() -> bool:
	var inventory: PlayerKeyInventory = PlayerKeyInventory.find_in_tree(get_tree())

	if inventory == null or not inventory.has_key(key_id):
		return false

	_is_locked = false
	return true

func _get_target_position() -> Vector3:
	if is_open:
		return _closed_position + press_offset

	return _closed_position

func _move_part() -> void:
	if moving_part == null:
		return

	_kill_tween()
	_tween = create_tween()
	_tween.tween_property(moving_part, "position", _get_target_position(), move_time)

func _apply_position_instant() -> void:
	if moving_part == null:
		return

	_kill_tween()
	moving_part.position = _get_target_position()

func _kill_tween() -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()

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
		"is_open": is_open,
		"is_used": _is_used,
		"is_locked": _is_locked
	}

func restore_state(state: Dictionary) -> void:
	is_open = state.get("is_open", is_open)
	_is_used = state.get("is_used", false)
	_is_locked = state.get("is_locked", needs_key)
	_replay_signal = is_open != _start_open
	_apply_position_instant()

func on_restore_complete() -> void:
	if not _replay_signal:
		return

	_replay_signal = false

	if is_open:
		on_open.emit()
	else:
		on_close.emit()
