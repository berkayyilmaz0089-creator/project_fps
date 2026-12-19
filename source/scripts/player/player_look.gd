class_name PlayerLook
extends Node3D

enum LookMode
{
	MOUSE,
	ACTION
}

@export_group("Look Settings")
@export var current_look_mode: LookMode = LookMode.MOUSE
@export_range(0.01, 10.0) var sensitivity: float = 2.0
@export var mouse_scale: float = 0.1
@export var action_look_speed: float = 40.0
@export var min_pitch: float = -85.0
@export var max_pitch: float = 85.0

@export_group("Death Settings")
@export var dead_min_pitch: float = 0.0
@export var dead_pitch_speed: float = 120.0

@export_group("References")
@export var player_stats: PlayerStats
@export var player_body: Node3D
@export var head_node: Node3D

var _pitch: float = 0.0

func _ready() -> void:
	if player_stats == null and player_body != null:
		player_stats = player_body.get_node_or_null("PlayerStats") as PlayerStats

	if current_look_mode == LookMode.MOUSE:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _unhandled_input(event: InputEvent) -> void:
	if current_look_mode != LookMode.MOUSE:
		return

	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return

	if event is InputEventMouseMotion:
		_apply_look(event.screen_relative * mouse_scale)

func _process(delta: float) -> void:
	if current_look_mode == LookMode.ACTION:
		var input_dir: Vector2 = Input.get_vector("look_left", "look_right", "look_up", "look_down")
		_apply_look(input_dir * action_look_speed * delta)

	_raise_pitch_when_dead(delta)

func _apply_look(look_delta: Vector2) -> void:
	if look_delta == Vector2.ZERO:
		return

	if player_body != null:
		player_body.rotation.y = wrapf(player_body.rotation.y - deg_to_rad(look_delta.x * sensitivity), -PI, PI)

	_pitch = clampf(_pitch - look_delta.y * sensitivity, _get_min_pitch(), max_pitch)
	_apply_pitch()

func _get_min_pitch() -> float:
	if player_stats != null and player_stats.is_dead():
		return maxf(min_pitch, dead_min_pitch)

	return min_pitch

func _raise_pitch_when_dead(delta: float) -> void:
	if player_stats == null or not player_stats.is_dead():
		return

	if _pitch >= dead_min_pitch:
		return

	_pitch = move_toward(_pitch, dead_min_pitch, dead_pitch_speed * delta)
	_apply_pitch()

func _apply_pitch() -> void:
	if head_node != null:
		head_node.rotation.x = deg_to_rad(_pitch)

func get_save_id() -> String:
	return "PlayerLook_ID"

func capture_state() -> Dictionary:
	var body_rotation_y: float = 0.0

	if player_body != null:
		body_rotation_y = player_body.rotation.y

	return {
		"pitch": _pitch,
		"body_rotation_y": body_rotation_y
	}

func restore_state(state: Dictionary) -> void:
	if state.has("pitch"):
		_pitch = clampf(state["pitch"], min_pitch, max_pitch)
		_apply_pitch()

	if state.has("body_rotation_y") and player_body != null:
		player_body.rotation.y = state["body_rotation_y"]

func on_restore_complete() -> void:
	pass
