class_name PlayerHUD
extends Node

@export_group("Fade Settings")
@export var fade_time: float = 0.25
@export var stamina_hide_delay: float = 0.5

@export_group("Damage Settings")
@export_range(0.0, 1.0, 0.05) var damage_alpha: float = 0.6
@export var damage_show_time: float = 0.25
@export var damage_fade_time: float = 0.25

@export_group("Target Settings")
@export_flags_3d_physics var target_layer_mask: int = 1
@export_flags_3d_physics var obstruction_layer_mask: int = 1
@export var target_range: float = 1.75

@export_group("References")
@export var health_icon: TextureRect
@export var health_label: Label
@export var armor_icon: TextureRect
@export var armor_label: Label
@export var stamina_icon: TextureRect
@export var stamina_bar: TextureProgressBar
@export var crosshair: TextureRect
@export var crosshair_target: TextureRect
@export var damage_image: TextureRect
@export var player_stats: PlayerStats
@export var player_body: CharacterBody3D

var _health_items: Array[CanvasItem] = []
var _armor_items: Array[CanvasItem] = []
var _stamina_items: Array[CanvasItem] = []
var _tweens: Dictionary = {}
var _is_dead: bool = false
var _is_stamina_shown: bool = false

func _ready() -> void:
	_health_items = _get_items([health_icon, health_label])
	_armor_items = _get_items([armor_icon, armor_label])
	_stamina_items = _get_items([stamina_icon, stamina_bar])

	for item in _health_items + _armor_items + _stamina_items:
		item.modulate.a = 0.0

	if damage_image != null:
		damage_image.modulate.a = 0.0

	_show_crosshair(false)
	set_physics_process(false)
	_connect_stats.call_deferred()

func _input(event: InputEvent) -> void:
	if event.is_action("sprint"):
		_update_stamina_visibility()

func _physics_process(_delta: float) -> void:
	_show_crosshair(_is_target_in_front())

func _connect_stats() -> void:
	player_stats.health_changed.connect(_on_health_changed)
	player_stats.armor_changed.connect(_on_armor_changed)
	player_stats.stamina_changed.connect(_on_stamina_changed)
	player_stats.damaged.connect(_on_damaged)
	player_stats.died.connect(_on_died)

	_on_health_changed(player_stats.current_health, player_stats.max_health)
	_on_armor_changed(player_stats.current_armor, player_stats.max_armor)
	_on_stamina_changed(player_stats.current_stamina, player_stats.max_stamina)

	if player_stats.is_dead():
		_on_died()
	else:
		set_physics_process(true)

func _on_health_changed(current_value: float, _max_value: float) -> void:
	if health_label != null:
		health_label.text = str(ceili(current_value))

	if not _is_dead:
		_fade_items(_health_items, 1.0, 0.0)

func _on_armor_changed(current_value: float, _max_value: float) -> void:
	if armor_label != null:
		armor_label.text = str(ceili(current_value))

	if _is_dead:
		return

	var alpha: float = 1.0 if current_value > 0.0 else 0.0
	_fade_items(_armor_items, alpha, 0.0)

func _on_stamina_changed(current_value: float, max_value: float) -> void:
	if stamina_bar != null:
		stamina_bar.max_value = max_value
		stamina_bar.value = current_value

	_update_stamina_visibility()

func _update_stamina_visibility() -> void:
	if _is_dead or player_stats == null:
		return

	var is_sprint_held: bool = Input.is_action_pressed("sprint")
	var should_show: bool = is_sprint_held or player_stats.current_stamina < player_stats.max_stamina

	if should_show == _is_stamina_shown:
		return

	_is_stamina_shown = should_show

	if should_show:
		_fade_items(_stamina_items, 1.0, 0.0)
	else:
		_fade_items(_stamina_items, 0.0, stamina_hide_delay)

func _on_damaged(_amount: float) -> void:
	if damage_image == null or _is_dead:
		return

	_kill_tween(damage_image)
	damage_image.modulate.a = damage_alpha

	var tween: Tween = create_tween()
	tween.tween_interval(damage_show_time)
	tween.tween_property(damage_image, "modulate:a", 0.0, damage_fade_time)
	_tweens[damage_image] = tween

func _on_died() -> void:
	_is_dead = true
	_is_stamina_shown = false
	set_physics_process(false)

	_fade_items(_health_items, 0.0, 0.0)
	_fade_items(_armor_items, 0.0, 0.0)
	_fade_items(_stamina_items, 0.0, 0.0)
	_show_crosshair(false)

	if damage_image != null:
		_kill_tween(damage_image)
		damage_image.modulate.a = 0.0

func _is_target_in_front() -> bool:
	if get_tree().get_first_node_in_group("holding_object") != null:
		return false

	var camera: Camera3D = get_viewport().get_camera_3d()

	if camera == null:
		return false

	var start: Vector3 = camera.global_position
	var end: Vector3 = start + (-camera.global_transform.basis.z * target_range)
	var query = PhysicsRayQueryParameters3D.create(start, end, target_layer_mask | obstruction_layer_mask)

	if player_body != null:
		query.exclude = [player_body.get_rid()]

	var result: Dictionary = camera.get_world_3d().direct_space_state.intersect_ray(query)

	if result.is_empty() or not (result["collider"] is CollisionObject3D):
		return false

	return (result["collider"].collision_layer & target_layer_mask) != 0

func _show_crosshair(is_target: bool) -> void:
	if crosshair != null:
		crosshair.visible = not is_target

	if crosshair_target != null:
		crosshair_target.visible = is_target

func _get_items(items: Array) -> Array[CanvasItem]:
	var result: Array[CanvasItem] = []

	for item in items:
		if item != null:
			result.append(item)

	return result

func _fade_items(items: Array[CanvasItem], alpha: float, delay: float) -> void:
	for item in items:
		_kill_tween(item)

		var tween: Tween = create_tween()
		tween.tween_interval(delay)
		tween.tween_property(item, "modulate:a", alpha, fade_time)
		_tweens[item] = tween

func _kill_tween(item: CanvasItem) -> void:
	if _tweens.has(item) and _tweens[item].is_valid():
		_tweens[item].kill()
