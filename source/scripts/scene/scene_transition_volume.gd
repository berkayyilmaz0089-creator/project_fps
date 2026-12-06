class_name SceneTransitionVolume
extends Area3D

func _ready() -> void:
	add_to_group("scene_transition_volume")

func get_saveable_bodies() -> Array[Node3D]:
	var result: Array[Node3D] = []

	for body in get_overlapping_bodies():
		if body.is_in_group("saveable"):
			result.append(body)

	return result
