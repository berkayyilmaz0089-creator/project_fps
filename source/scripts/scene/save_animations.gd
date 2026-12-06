class_name SaveAnimations
extends Node

const LAYER_ORDER: int = 100
const FADE_TIME: float = 0.3

var _freeze_layer: TextureRect
var _cached_save_icon: CanvasItem
var _cached_loading_ui: CanvasItem
var _active_tween: Tween

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_initialize_ui()

func _initialize_ui() -> void:
	var canvas_layer: CanvasLayer = CanvasLayer.new()
	canvas_layer.layer = LAYER_ORDER
	add_child(canvas_layer)

	_freeze_layer = TextureRect.new()
	_freeze_layer.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_freeze_layer.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_freeze_layer.mouse_filter = Control.MOUSE_FILTER_STOP
	_freeze_layer.texture = ImageTexture.new()
	_freeze_layer.visible = false

	canvas_layer.add_child(_freeze_layer)
	_freeze_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _get_save_icon() -> CanvasItem:
	if not _is_usable(_cached_save_icon):
		_cached_save_icon = get_tree().get_first_node_in_group("save_icon") as CanvasItem

	return _cached_save_icon

func _get_loading_ui() -> CanvasItem:
	if not _is_usable(_cached_loading_ui):
		_cached_loading_ui = get_tree().get_first_node_in_group("loading_ui") as CanvasItem

	return _cached_loading_ui

func show_save_icon() -> void:
	var save_icon: CanvasItem = _get_save_icon()

	if save_icon == null:
		return

	save_icon.modulate.a = 0.0
	save_icon.visible = true
	_fade(save_icon, 1.0)

func hide_save_icon() -> void:
	var save_icon: CanvasItem = _get_save_icon()

	if save_icon == null:
		return

	_fade(save_icon, 0.0)
	_active_tween.tween_callback(save_icon.hide)

func show_loading_ui(is_shown: bool) -> void:
	var loading_ui: CanvasItem = _get_loading_ui()

	if loading_ui != null:
		loading_ui.visible = is_shown

func take_freeze_layer(show_loading: bool = false) -> void:
	if show_loading:
		show_loading_ui(true)
		await get_tree().process_frame

	await RenderingServer.frame_post_draw

	var image: Image = get_tree().root.get_texture().get_image()

	if image == null or image.is_empty():
		if show_loading:
			show_loading_ui(false)

		return

	var texture: ImageTexture = _freeze_layer.texture as ImageTexture

	if texture == null:
		texture = ImageTexture.new()
		_freeze_layer.texture = texture

	texture.set_image(image)
	_freeze_layer.visible = true

	if show_loading:
		show_loading_ui(false)

func delete_freeze_layer() -> void:
	_freeze_layer.visible = false

func _is_usable(node) -> bool:
	return is_instance_valid(node) and node.is_inside_tree()

func _fade(target: CanvasItem, alpha: float) -> void:
	if _active_tween != null and _active_tween.is_valid():
		_active_tween.kill()

	_active_tween = target.create_tween()
	_active_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_active_tween.tween_property(target, "modulate:a", alpha, FADE_TIME)
