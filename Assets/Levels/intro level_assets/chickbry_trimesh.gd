@tool
extends CollisionShape3D
## Chickbry 3D: this collision is the visible mesh's own triangles, built when the level loads
## (in the game and in the editor) instead of being stored a second time in the scene file.
## It is never saved: a scene that holds the level stays small.

@export var mesh: Mesh


func _enter_tree() -> void:
	if mesh != null and shape == null:
		var s := mesh.create_trimesh_shape()
		s.backface_collision = true
		shape = s


func _notification(what: int) -> void:
	if not Engine.is_editor_hint():
		return
	if what == NOTIFICATION_EDITOR_PRE_SAVE:
		shape = null
	elif what == NOTIFICATION_EDITOR_POST_SAVE:
		_enter_tree()
