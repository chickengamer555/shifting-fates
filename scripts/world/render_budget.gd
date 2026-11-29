class_name RenderBudget
extends RefCounted
## Cuts what the GPU draws each frame for the Chickbry level art without changing its look.
## The art scenes are never edited (a re-export would undo it); game code calls these on the
## art as it starts ([SunShadows], [MirrorGate]).
## [br]- Lamps: Chickbry exports a fire's light as a shadowed [OmniLight3D] reaching 90-200 m
##   (level 7: five). A shadowed omni light draws everything in its reach six times (a cube
##   of shadow maps) whenever something in reach moves, which the rider always does.
##   [method tune_lamp] keeps each lamp's light as it was but draws its shadow only while
##   the camera is within [constant LAMP_SHADOW_REACH] of it (Light3D distance fade).
## [br]- Mirror floors: a Chickbry mirror floor draws the level twice more each frame, a colour
##   view and a depth view, both the main view's size. The depth view only says how far each
##   reflected thing is behind the plane, so the ripples shift it by the right amount; it is
##   smooth and read through ripples. [method fit_mirror] draws it at
##   [constant MIRROR_DEPTH_SHARE] of the main view's width and height (a quarter of the
##   pixels) and leaves the colour view, what the player sees, at the main view's own size.

## Omni and spot lights draw their shadows only within this distance of the camera (m).
## Beyond it the shadow fades out; the light itself still reaches as far as before.
const LAMP_SHADOW_REACH := 50.0
## A tuned lamp's light starts to fade only this far from the camera (m): never, in practice.
const LAMP_FADE_BEGIN := 100000.0
## A mirror floor's depth view, as a share of the main view's width and of its height.
const MIRROR_DEPTH_SHARE := 0.5
## Meta on a mirror floor: the main view size its views were last fitted to.
const META_FITTED_FOR := &"render_budget_fitted_for"
## Meta on a mirror floor: the size its depth view was given (the renderer can't be asked).
const META_DEPTH_SIZE := &"render_budget_depth_size"


## Tunes every shadowed [OmniLight3D] and [SpotLight3D] under [param art]. Returns how many.
static func apply_lamps(art: Node) -> int:
	if art == null:
		return 0
	var tuned := 0
	for node: Node in art.find_children("*", "Light3D", true, false):
		if tune_lamp(node as Light3D):
			tuned += 1
	return tuned


## Draws [param light]'s shadow only near the camera. Suns and unshadowed lights are left as
## they are; a fade set elsewhere keeps its start, and a shorter shadow reach is kept.
static func tune_lamp(light: Light3D) -> bool:
	if light == null or light is DirectionalLight3D or not light.shadow_enabled:
		return false
	if not light.distance_fade_enabled:
		light.distance_fade_enabled = true
		light.distance_fade_begin = LAMP_FADE_BEGIN
		light.distance_fade_shadow = LAMP_SHADOW_REACH
	else:
		light.distance_fade_shadow = minf(light.distance_fade_shadow, LAMP_SHADOW_REACH)
	return true


## The size a mirror floor's depth view gets when the main view is [param main] pixels.
static func depth_size(main: Vector2i) -> Vector2i:
	return Vector2i(maxi(1, roundi(main.x * MIRROR_DEPTH_SHARE)),
			maxi(1, roundi(main.y * MIRROR_DEPTH_SHARE)))


## Sizes [param floor_node]'s depth view (chickbry_mirror_floor.gd's [code]_dvp[/code]) to
## [method depth_size] of the main view it follows. The floor sets both its views to the main
## view's size only when that changes, so this runs each frame and acts only then. Returns
## true when it resized the view.
static func fit_mirror(floor_node: Node) -> bool:
	var main: Variant = floor_node.get(&"_size")
	var depth_view: Variant = floor_node.get(&"_dvp")
	if not main is Vector2i or not depth_view is RID or not (depth_view as RID).is_valid():
		return false
	var main_size := main as Vector2i
	if main_size.x < 1 or main_size.y < 1:
		return false
	if floor_node.get_meta(META_FITTED_FOR, Vector2i.ZERO) == main_size:
		return false
	var size := depth_size(main_size)
	RenderingServer.viewport_set_size(depth_view as RID, size.x, size.y)
	floor_node.set_meta(META_FITTED_FOR, main_size)
	floor_node.set_meta(META_DEPTH_SIZE, size)
	return true
