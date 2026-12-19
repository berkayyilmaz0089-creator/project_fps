class_name PlayerStats
extends Node3D

signal health_changed(current_value, max_value)
signal armor_changed(current_value, max_value)
signal stamina_changed(current_value, max_value)
signal damaged(amount)
signal died

const LOOK_ACTIONS: Array[String] = ["look_up", "look_down", "look_left", "look_right"]

@export_group("Health Settings")
@export var max_health: float = 100.0
@export var current_health: float = 100.0

@export_group("Armor Settings")
@export var max_armor: float = 100.0
@export var current_armor: float = 0.0
@export_range(0.0, 1.0, 0.01) var armor_absorb_ratio: float = 0.8

@export_group("Stamina Settings")
@export var max_stamina: float = 5.0
@export var current_stamina: float = 5.0
@export var stamina_regen_rate: float = 1.0
@export var stamina_drain_rate: float = 1.0

@export_group("Fall Damage Settings")
@export var safe_fall_height: float = 5.0
@export var fall_damage_per_y: float = 5.0

@export_group("Audio")
@export var damage_audio: Array[AudioStream] = []
@export var death_audio: Array[AudioStream] = []

@export_group("Death Settings")
@export var reload_input_delay: float = 1.0

@export_group("References")
@export var audio_player: AudioStreamPlayer3D

var _is_dead: bool = false
var _death_time: int = 0

func _ready() -> void:
	add_to_group("player_stats")

	if audio_player == null:
		audio_player = AudioStreamPlayer3D.new()
		add_child(audio_player)

	set_process_input(false)

func _input(event: InputEvent) -> void:
	if not _is_reload_event(event):
		return

	if Time.get_ticks_msec() - _death_time < reload_input_delay * 1000.0:
		return

	var save_manager: Node = get_node_or_null("/root/SaveManager")

	if save_manager != null:
		save_manager.quick_load()

func take_damage(amount: float) -> void:
	if _is_dead or amount <= 0.0:
		return

	var armor_part: float = minf(amount * armor_absorb_ratio, current_armor)

	_set_armor(current_armor - armor_part)
	_set_health(current_health - (amount - armor_part))
	_finish_damage(amount)

func take_direct_damage(amount: float) -> void:
	if _is_dead or amount <= 0.0:
		return

	_set_health(current_health - amount)
	_finish_damage(amount)

func apply_fall_damage(fall_height: float) -> void:
	take_direct_damage((fall_height - safe_fall_height) * fall_damage_per_y)

func add_health(amount: float) -> void:
	if not _is_dead:
		_set_health(current_health + amount)

func add_armor(amount: float) -> void:
	_set_armor(current_armor + amount)

func drain_stamina(delta: float) -> void:
	_set_stamina(current_stamina - stamina_drain_rate * delta)

func regen_stamina(delta: float) -> void:
	_set_stamina(current_stamina + stamina_regen_rate * delta)

func is_dead() -> bool:
	return _is_dead

func _set_health(value: float) -> void:
	var new_value: float = clampf(value, 0.0, max_health)

	if new_value != current_health:
		current_health = new_value
		health_changed.emit(current_health, max_health)

func _set_armor(value: float) -> void:
	var new_value: float = clampf(value, 0.0, max_armor)

	if new_value != current_armor:
		current_armor = new_value
		armor_changed.emit(current_armor, max_armor)

func _set_stamina(value: float) -> void:
	var new_value: float = clampf(value, 0.0, max_stamina)

	if new_value != current_stamina:
		current_stamina = new_value
		stamina_changed.emit(current_stamina, max_stamina)

func _finish_damage(amount: float) -> void:
	damaged.emit(amount)

	if current_health > 0.0:
		_play_sound(damage_audio)
		return

	_is_dead = true
	_death_time = Time.get_ticks_msec()
	set_process_input(true)
	_play_sound(death_audio)
	get_tree().call_group("player_input", "set_input_enabled", false)
	died.emit()

func _play_sound(sounds: Array[AudioStream]) -> void:
	if sounds.is_empty():
		return

	audio_player.stream = sounds.pick_random()
	audio_player.play()

func _is_reload_event(event: InputEvent) -> bool:
	if not (event is InputEventKey or event is InputEventMouseButton or event is InputEventJoypadButton):
		return false

	if not event.is_pressed() or event.is_echo():
		return false

	for action in LOOK_ACTIONS:
		if event.is_action(action):
			return false

	return true

func get_save_id() -> String:
	return "PlayerStats_ID"

func capture_state() -> Dictionary:
	return {
		"current_health": current_health,
		"current_armor": current_armor,
		"current_stamina": current_stamina
	}

func restore_state(state: Dictionary) -> void:
	current_health = clampf(state.get("current_health", max_health), 1.0, max_health)
	current_armor = clampf(state.get("current_armor", 0.0), 0.0, max_armor)
	current_stamina = clampf(state.get("current_stamina", max_stamina), 0.0, max_stamina)

func on_restore_complete() -> void:
	health_changed.emit(current_health, max_health)
	armor_changed.emit(current_armor, max_armor)
	stamina_changed.emit(current_stamina, max_stamina)
