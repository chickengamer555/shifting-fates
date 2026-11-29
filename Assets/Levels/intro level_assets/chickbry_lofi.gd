extends Node3D
## Chickbry 3D Lo-fi export: the 3D is rendered at render_scale of the window and scaled up
## (Viewport.scaling_3d_scale): the lo-fi look for far less GPU work. 1.0 turns it off.
## The viewport's own scale comes back when the level leaves the tree.
## 2026-11-29: several lo-fi levels can share a viewport (level 5 and its glitched version, a
## level built ahead for a portal) and leave in any order. Each used to restore the scale it
## saw on entering, so the last to leave could put back another level's 0.5 for good (the
## menu and later levels then drew at half resolution). The viewport keeps the list of lo-fi
## levels in it and the scale from before the first: the newest one in it sets the scale, and
## the scale from before comes back only when the last one leaves.

const USERS_META := &"chickbry_lofi_users"
const BASE_META := &"chickbry_lofi_base"

@export_range(0.1, 1.0, 0.05) var render_scale := 0.5
var _viewport: Viewport = null


func _enter_tree() -> void:
	_viewport = get_viewport()
	var users: Array = _viewport.get_meta(USERS_META, [])
	if users.is_empty():
		_viewport.set_meta(BASE_META, _viewport.scaling_3d_scale)
	users.append(self)
	_viewport.set_meta(USERS_META, users)
	_viewport.scaling_3d_scale = render_scale


func _exit_tree() -> void:
	if _viewport == null:
		return
	var users: Array = _viewport.get_meta(USERS_META, [])
	users.erase(self)
	users = users.filter(func(user: Variant) -> bool: return is_instance_valid(user))
	if users.is_empty():
		_viewport.scaling_3d_scale = float(_viewport.get_meta(BASE_META, 1.0))
		_viewport.remove_meta(USERS_META)
		_viewport.remove_meta(BASE_META)
	else:
		_viewport.set_meta(USERS_META, users)
		_viewport.scaling_3d_scale = float(users.back().get(&"render_scale"))
	_viewport = null
