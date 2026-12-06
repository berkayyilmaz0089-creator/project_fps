class_name PhysicsObject
extends RigidBody3D

@export_group("Audio Settings")
@export var impact_audio_player: AudioStreamPlayer3D
@export var default_impact_sound: AudioStream
@export var group_impact_sounds: Dictionary = {}
@export var min_pitch: float = 0.8
@export var max_pitch: float = 1.2
@export var min_impact_velocity: float = 0.1

@export_group("Save Settings")
@export var custom_save_id: String = ""

const IMPACT_COOLDOWN: float = 0.1

var _last_impact_time: float = 0.0

func _ready() -> void:
	continuous_cd = true
	contact_monitor = true
	max_contacts_reported = 4

	if impact_audio_player == null:
		impact_audio_player = AudioStreamPlayer3D.new()
		add_child(impact_audio_player)

	body_entered.connect(_on_body_entered)

func _on_body_entered(body: Node) -> void:
	if impact_audio_player == null:
		return

	var current_time: float = Time.get_ticks_msec() / 1000.0

	if current_time - _last_impact_time < IMPACT_COOLDOWN:
		return

	if linear_velocity.length() < min_impact_velocity:
		return

	_last_impact_time = current_time

	var sound_to_play: AudioStream = default_impact_sound

	if body != null and is_instance_valid(body):
		for group in body.get_groups():
			if group_impact_sounds.has(group):
				sound_to_play = group_impact_sounds[group]
				break

	if sound_to_play == null:
		return

	impact_audio_player.stream = sound_to_play
	impact_audio_player.pitch_scale = randf_range(min_pitch, max_pitch)
	impact_audio_player.play()

func get_save_id() -> String:
	if not custom_save_id.is_empty():
		return custom_save_id

	return name

func get_object_scene_path() -> String:
	return scene_file_path

func capture_state() -> Dictionary:
	return {
		"pos_x": global_position.x,
		"pos_y": global_position.y,
		"pos_z": global_position.z,
		"rot_x": global_rotation.x,
		"rot_y": global_rotation.y,
		"rot_z": global_rotation.z,
		"vel_x": linear_velocity.x,
		"vel_y": linear_velocity.y,
		"vel_z": linear_velocity.z,
		"ang_x": angular_velocity.x,
		"ang_y": angular_velocity.y,
		"ang_z": angular_velocity.z,
		"sleeping": sleeping
	}

func restore_state(state: Dictionary) -> void:
	if state.has("pos_x") and state.has("pos_y") and state.has("pos_z"):
		global_position = Vector3(
			state["pos_x"],
			state["pos_y"],
			state["pos_z"]
		)

	if state.has("rot_x") and state.has("rot_y") and state.has("rot_z"):
		global_rotation = Vector3(
			state["rot_x"],
			state["rot_y"],
			state["rot_z"]
		)

	if state.has("vel_x") and state.has("vel_y") and state.has("vel_z"):
		linear_velocity = Vector3(
			state["vel_x"],
			state["vel_y"],
			state["vel_z"]
		)

	if state.has("ang_x") and state.has("ang_y") and state.has("ang_z"):
		angular_velocity = Vector3(
			state["ang_x"],
			state["ang_y"],
			state["ang_z"]
		)

	freeze = false
	gravity_scale = 1.0
	lock_rotation = false
	linear_damp = 0.0
	angular_damp = 0.0

	if state.has("sleeping"):
		sleeping = state["sleeping"]

func on_restore_complete() -> void:
	sleeping = false
