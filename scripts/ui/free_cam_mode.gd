class_name FreeCamMode
extends CanvasLayer
## Free cam (photo mode), the [code]FreeCam[/code] autoload.
##
## The pause menu's Free Cam button, or the [code]free_cam[/code] quick key (P, or Triangle on
## a controller) freezes time (pauses the tree) and hands the view to a free-flying
## [SpectatorCamera] that starts where the player's camera is. While it is on:
## [br]- W A S D fly where it looks, E / Q up and down, Shift faster; hold the right mouse
##   button and move the mouse to look (the arrow keys also turn);
## [br]- the bar at the bottom has a toggle per piece of the game's UI ([constant PARTS]: the
##   top bar, score, goal, boost, hooks, the combo beside the rider, the combo bar, the
##   crosshair, dialogue
##   and the God light, effects, any other UI layer), so a photo can keep the score and drop
##   the goal. Dialogue, crosshair and effects start hidden. The picks last the session.
##   Hide UI / Show UI ([code]free_cam_toggle_ui[/code], H) hides all of it at once or
##   brings the picks back. The CRT filter of [code]ScreenEffects[/code] always stays;
## [br]- everything that draws from the view's camera keeps following it
##   ([method _keep_view_followers]): each [Portal]'s preview of the other world and the
##   level art's mirror floors and water (Chickbry's [code]chickbry_mirror_floor.gd[/code])
##   are drawn from the free camera, not frozen at the player's;
## [br]- a part toggled on shows even when the game had hidden its whole HUD (during dialogue):
##   its hidden ancestors up to the CanvasLayer show too while free cam is on. A part the
##   game itself had hidden (an ability not unlocked, no combo running) stays hidden;
## [br]- the score and the combo read-out sit beside the rider as the free camera sees it
##   (score on the left, [method Hud.pin_score]; combo on the right,
##   [method Hud.place_combo]), and are hidden while the rider is off screen;
## [br]- with a controller the left stick flies and the right stick looks (never the pose);
##   the d-pad moves an on-screen pointer ([member pad_pointer]) and Cross clicks with it, so
##   the bar's toggles, pose arrows and buttons are worked like with a mouse;
## [br]- Pose ([constant POSES], Z / X, or the bar's arrows)
##   holds the rider still in a photo pose (a grab, a flip part way round, a grind, a bail)
##   with [method SkaterRig.hold_photo_pose]; "As ridden" and exit put back what they were
##   doing;
## [br]- Download ([code]free_cam_download[/code], Enter) saves what is on screen, without the
##   free cam bar, as a PNG in the photo folder picked in the settings (by default the
##   Pictures folder's "Shifting Fates" folder, [method photos_directory]);
## [br]- Exit, P / Triangle again or Esc puts the player's camera back, shows the UI again
##   and unfreezes.
## [br]The camera is found in the level being played ([method find_view_camera]): the shown
## level's SubViewport, else the root viewport. [method enter] never starts while the tree is
## already paused (the paint screen; the pause menu resumes first, see [PauseMenu]), and
## stops by itself if its camera's world goes away or something else unpauses the tree.

## Free cam started: the tree is paused and the spectator has the view.
signal entered
## Free cam ended: the player's camera has the view again.
signal exited
## A photo was written to [param path].
signal photo_saved(path: String)

const SETTINGS_SCRIPT := preload("res://autoload/settings.gd")
const SPECTATOR_SCENE := preload("res://scenes/dev/spectator_camera.tscn")
const TOGGLE_ACTION := &"free_cam"
const UI_ACTION := &"free_cam_toggle_ui"
const DOWNLOAD_ACTION := &"free_cam_download"
const EXIT_ACTION := &"pause"
const POSE_PREV_ACTION := &"free_cam_pose_prev"
const POSE_NEXT_ACTION := &"free_cam_pose_next"
const POSE_TEXT := "Pose: %s"
## Seconds the rider's rig runs through the freeze after a pose is picked, so the pose
## settles (hands reach, the body tucks); then it stands still again.
const POSE_SETTLE_SECONDS := 0.6
const RELEASE_SETTLE_SECONDS := 0.02
## Photo poses: name, then the [method SkaterRig.hold_photo_pose] setup. The first,
## empty, is the pose the rider was in.
const POSES: Array[Dictionary] = [
	{"name": "As ridden", "setup": {}},
	{"name": "Cruise", "setup": {"lean": 0.0}},
	{"name": "Push", "setup": {"push": 0.45}},
	{"name": "Carve", "setup": {"lean": 1.0}},
	{"name": "Crouch", "setup": {"crouch": 1.0}},
	{"name": "Ollie", "setup": {"air": true}},
	{"name": "Indy", "setup": {"air": true, "grab": &"indy_grab"}},
	{"name": "Melon", "setup": {"air": true, "grab": &"melon_grab"}},
	{"name": "Method", "setup": {"air": true, "grab": &"method_grab"}},
	{"name": "Mute", "setup": {"air": true, "grab": &"mute_grab"}},
	{"name": "Stalefish", "setup": {"air": true, "grab": &"stalefish_grab"}},
	{"name": "Nosegrab", "setup": {"air": true, "grab": &"nosegrab"}},
	{"name": "Tailgrab", "setup": {"air": true, "grab": &"tailgrab"}},
	{"name": "Crail", "setup": {"air": true, "grab": &"crail_grab"}},
	{"name": "Judo", "setup": {"air": true, "grab": &"judo_grab"}},
	{"name": "Christ Air", "setup": {"air": true, "grab": &"christ_air"}},
	{"name": "Rocket Air", "setup": {"air": true, "grab": &"rocket_air"}},
	{"name": "Superman", "setup": {"air": true, "grab": &"superman"}},
	{"name": "Kickflip", "setup": {"air": true, "trick": &"kickflip", "progress": 0.4}},
	{"name": "Heelflip", "setup": {"air": true, "trick": &"heelflip", "progress": 0.4}},
	{"name": "Tre Flip", "setup": {"air": true, "trick": &"tre_flip", "progress": 0.42}},
	{"name": "Impossible", "setup": {"air": true, "trick": &"impossible", "progress": 0.45}},
	{"name": "Front Flip", "setup": {"air": true, "trick": &"front_flip", "progress": 0.45}},
	{"name": "Back Flip", "setup": {"air": true, "trick": &"back_flip", "progress": 0.45}},
	{"name": "Rodeo Flip", "setup": {"air": true, "trick": &"rodeo_flip", "progress": 0.5}},
	{"name": "Grind", "setup": {"grind": true}},
	{"name": "Bail", "setup": {"bail": 0.4}},
]
## Folder made inside the system Pictures folder.
const PHOTO_FOLDER := SETTINGS_SCRIPT.PHOTO_FOLDER_NAME
## Used when the system has no Pictures folder.
const FALLBACK_DIR := SETTINGS_SCRIPT.PHOTO_FALLBACK_DIR
const PHOTO_PREFIX := "shifting_fates_"
const TOAST_SECONDS := 4.0
const HIDE_UI_TEXT := "Hide UI"
const SHOW_UI_TEXT := "Show UI"
const SAVED_TEXT := "Photo saved: %s"
const FAILED_TEXT := "Couldn't save the photo"
const SCREEN_EFFECTS_PATH := ^"/root/ScreenEffects"
const PART_FONT_SIZE := 14
## Toggleable pieces of the game's UI: id, button text, the node names that make it up,
## shown at first. [constant PART_OTHER] is every other UI CanvasLayer, as a whole.
const PARTS: Array[Dictionary] = [
	{"id": &"bar", "text": "Bar", "nodes": ["ChromeBar"], "on": true},
	{"id": &"score", "text": "Score", "nodes": ["ScoreGroup"], "on": true},
	{"id": &"goal", "text": "Goal", "nodes": ["GoalGroup"], "on": true},
	{"id": &"boost", "text": "Boost", "nodes": ["Fuel"], "on": true},
	{"id": &"hooks", "text": "Hooks", "nodes": ["GrappleHooks"], "on": true},
	{"id": &"combo", "text": "Combo", "nodes": ["ComboPopup"], "on": true},
	# The combo meter on the left and the style zone's screen pieces (user 2026-11-29: "cant
	# turn of the combo bar ui in free cam").
	{"id": &"combo_bar", "text": "Combo Bar", "nodes": ["ZoneHud"], "on": true},
	{"id": &"crosshair", "text": "Crosshair", "nodes": ["Crosshair", "DashPip"], "on": false},
	{"id": &"dialogue", "text": "Dialogue", "nodes": ["DialogueBox"], "on": false},
	{"id": &"effects", "text": "Effects",
		"nodes": ["SpeedLines", "GrindMeter"], "on": false},
	{"id": &"other", "text": "Other", "nodes": [], "on": true},
]
const PART_COMBO := &"combo"
const PART_SCORE := &"score"
## Level art scripts that redraw from the view's camera each frame (see
## [method _keep_view_followers]), by file name.
const VIEW_FOLLOWER_SCRIPTS: Array[String] = ["chickbry_mirror_floor.gd"]
const PART_OTHER := &"other"

## Where photos are saved; empty means [method photos_directory]'s default.
@export var photo_dir: String = ""

## True while free cam has the view.
var active: bool = false
## True while Hide UI has every part of the game's UI hidden.
var ui_hidden: bool = false
## Part id ([constant PARTS]) -> shown while free cam is on (the player's picks).
var part_shown: Dictionary[StringName, bool] = {}
## The flying camera while [member active], else null.
var spectator: SpectatorCamera = null
## The camera the player had when free cam started.
var previous_camera: Camera3D = null
## Path of the last photo saved, empty before the first.
var last_photo_path: String = ""
## True while the right mouse button is held to look.
var looking: bool = false
## Index in [constant POSES] of the pose the rider holds (0: as ridden).
var pose_index: int = 0
## The d-pad pointer that works the bar with a controller (on only while free cam is).
var pad_pointer: PadPointer = null

## Preferences read (the photo folder): the [code]Settings[/code] autoload unless set
## before ready.
var settings: SETTINGS_SCRIPT = null

## Every UI node free cam has changed -> its visibility before free cam started.
var _original: Dictionary[CanvasItem, bool] = {}
## Portals kept processing during free cam -> their process mode before, and their children
## pinned to stay paused -> theirs.
var _portal_modes: Dictionary[Node, ProcessMode] = {}
## The same for whole CanvasLayers ([constant PART_OTHER]).
var _layer_original: Dictionary[Object, bool] = {}
## Hidden ancestors (CanvasItems and CanvasLayers) shown so a picked part can show -> their
## visibility before.
var _forced: Dictionary[Object, bool] = {}
## Part id -> its toggle button.
var _part_buttons: Dictionary[StringName, Button] = {}
var _mouse_was_held: bool = false
var _capturing: bool = false
var _toast_left: float = 0.0
## The rider's rig being posed, its process mode before, and seconds left of settling.
var _posed_rig: SkaterRig = null
var _rig_mode: ProcessMode = Node.PROCESS_MODE_INHERIT
var _pose_settle_left: float = 0.0

@onready var _bar: Control = %Bar
@onready var _ui_button: Button = %UiButton
@onready var _download_button: BaseButton = %DownloadButton
@onready var _exit_button: BaseButton = %ExitButton
@onready var _toast: Label = %Toast
@onready var _parts_row: Container = %Parts
@onready var _pose_row: Control = %PoseRow
@onready var _pose_label: Label = %PoseLabel
@onready var _pose_prev: BaseButton = %PosePrev
@onready var _pose_next: BaseButton = %PoseNext


func _ready() -> void:
	set_meta("verify_unit", "FreeCam")
	process_mode = Node.PROCESS_MODE_ALWAYS
	if settings == null:
		settings = Settings
	visible = false
	_toast.visible = false
	_ui_button.pressed.connect(_on_ui_button_pressed)
	_download_button.pressed.connect(_on_download_button_pressed)
	_exit_button.pressed.connect(_on_exit_button_pressed)
	_pose_prev.pressed.connect(step_pose.bind(-1))
	_pose_next.pressed.connect(step_pose.bind(1))
	for part: Dictionary in PARTS:
		part_shown[part["id"]] = part["on"]
	_make_part_buttons()
	pad_pointer = PadPointer.new()
	pad_pointer.name = "PadPointer"
	pad_pointer.steer = PadPointer.Steer.DPAD
	pad_pointer.mark_layer = layer + 1
	add_child(pad_pointer)
	_apply_look()
	UiSounds.wire(self)


func _exit_tree() -> void:
	# Never leave the game frozen behind a free cam that is gone.
	exit()


func _process(delta: float) -> void:
	if active and not _still_valid():
		exit()
	if active:
		_follow_rider(delta)
		_settle_pose(delta)
	if _toast_left > 0.0:
		_toast_left -= delta
		_toast.modulate.a = clampf(_toast_left, 0.0, 1.0)
		if _toast_left <= 0.0:
			_toast.visible = false


func _input(event: InputEvent) -> void:
	if not active:
		return
	if event.is_echo():
		return
	if event.is_action_pressed(TOGGLE_ACTION) or event.is_action_pressed(EXIT_ACTION):
		get_viewport().set_input_as_handled()
		exit()
	elif event.is_action_pressed(UI_ACTION):
		get_viewport().set_input_as_handled()
		set_ui_hidden(not ui_hidden)
	elif event.is_action_pressed(POSE_PREV_ACTION):
		get_viewport().set_input_as_handled()
		step_pose(-1)
	elif event.is_action_pressed(POSE_NEXT_ACTION):
		get_viewport().set_input_as_handled()
		step_pose(1)
	elif event.is_action_pressed(DOWNLOAD_ACTION):
		get_viewport().set_input_as_handled()
		download()
	elif event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		if button.button_index == MOUSE_BUTTON_RIGHT:
			get_viewport().set_input_as_handled()
			_set_looking(button.pressed)
	elif event is InputEventMouseMotion and looking:
		get_viewport().set_input_as_handled()
		var motion := event as InputEventMouseMotion
		spectator.look(motion.relative * spectator.sensitivity_scale)


func _unhandled_input(event: InputEvent) -> void:
	if active or event.is_echo() or not event.is_action_pressed(TOGGLE_ACTION):
		return
	# Triangle is a note button in the style zone: no free cam there.
	if StyleZone.world_frozen:
		return
	if enter():
		get_viewport().set_input_as_handled()


## True when free cam is off and there is a 3D camera on screen to start from.
func can_enter() -> bool:
	return not active and find_view_camera() != null


## Starts free cam. Returns false (and changes nothing) when the tree is already paused,
## free cam is on, or there is no 3D camera on screen.
func enter() -> bool:
	if not can_enter() or get_tree().paused:
		return false
	var camera := find_view_camera()
	if camera == null:
		return false
	previous_camera = camera
	spectator = SPECTATOR_SCENE.instantiate() as SpectatorCamera
	spectator.process_mode = Node.PROCESS_MODE_ALWAYS
	camera.get_viewport().add_child(spectator)
	_copy_lens(camera, spectator)
	spectator.global_transform = camera.global_transform
	spectator.set_active(true)
	_mouse_was_held = MouseCursor.is_captured()
	MouseCursor.release()
	get_tree().paused = true
	active = true
	visible = true
	_bar.visible = true
	ui_hidden = false
	_set_ui_button_text()
	_keep_view_followers()
	_apply_parts()
	_posed_rig = _find_rider_rig()
	_pose_row.visible = _posed_rig != null
	set_pose(0)
	_follow_rider(0.0)
	# Nothing in free cam takes menu focus, so the left stick only ever flies.
	get_viewport().gui_release_focus()
	pad_pointer.active = true
	pad_pointer.place_at(get_viewport().get_visible_rect().size * 0.5)
	entered.emit()
	return true


## Ends free cam: the player's camera, the UI and the clock come back.
func exit() -> void:
	if not active:
		return
	active = false
	if pad_pointer.holding:
		pad_pointer.press(false)
	pad_pointer.active = false
	_set_looking(false)
	_release_pose()
	for hud: Hud in _huds():
		hud.unpin_score()
	_restore_ui()
	_restore_view_followers()
	if is_instance_valid(spectator):
		spectator.set_active(false)
		spectator.queue_free()
	spectator = null
	if is_instance_valid(previous_camera) and previous_camera.is_inside_tree():
		previous_camera.current = true
	previous_camera = null
	get_tree().paused = false
	if _mouse_was_held:
		MouseCursor.capture()
	else:
		MouseCursor.release()
	visible = false
	exited.emit()


## Hide UI: hides every part of the game's UI when [param hidden], else shows the parts the
## player picked again.
func set_ui_hidden(hidden: bool) -> void:
	ui_hidden = hidden
	if active:
		_apply_parts()
		_follow_rider(0.0)
	_set_ui_button_text()


## Shows or hides one part ([constant PARTS] id) of the game's UI while free cam is on. Picking
## a part to show also lifts Hide UI.
func set_part_shown(id: StringName, shown: bool) -> void:
	if not part_shown.has(id):
		return
	part_shown[id] = shown
	if shown:
		ui_hidden = false
	var button: Button = _part_buttons.get(id)
	if button != null:
		button.set_pressed_no_signal(shown)
	if active:
		_apply_parts()
		_follow_rider(0.0)
	_set_ui_button_text()


## True when part [param id] shows now (picked and Hide UI off).
func is_part_visible(id: StringName) -> bool:
	return part_shown.get(id, false) and not ui_hidden


## Moves [param step] poses along [constant POSES] (wrapping round).
func step_pose(step: int) -> void:
	set_pose(posmod(pose_index + step, POSES.size()))


## Holds the rider in pose [param index] of [constant POSES]; 0 puts back how they were
## riding. Does nothing to the rider while free cam is off or there is no rider on screen.
func set_pose(index: int) -> void:
	pose_index = clampi(index, 0, POSES.size() - 1)
	_pose_label.text = POSE_TEXT % POSES[pose_index]["name"]
	if not active or not is_instance_valid(_posed_rig):
		return
	if pose_index == 0:
		if _posed_rig.holding_photo_pose():
			_posed_rig.release_photo_pose()
			# One frame redraws the ride pose without moving the ride on.
			_run_rig(RELEASE_SETTLE_SECONDS)
		return
	_posed_rig.hold_photo_pose(POSES[pose_index]["setup"])
	_run_rig(POSE_SETTLE_SECONDS)


## Saves the screen, without the free cam bar, as a photo (see [method save_photo]).
func download() -> void:
	if not active or _capturing:
		return
	_capturing = true
	_bar.visible = false
	_toast.visible = false
	# One frame may already be queued with the bar on it; the second is drawn without it.
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	_capturing = false
	if active:
		_bar.visible = true
	save_photo(image)


## Writes [param image] as a PNG in [method photos_directory] and shows where. Returns the
## path, or an empty string when there was nothing to save or the write failed.
func save_photo(image: Image) -> String:
	if image == null or image.is_empty():
		_show_toast(FAILED_TEXT)
		return ""
	var folder := photos_directory()
	DirAccess.make_dir_recursive_absolute(folder)
	var path := _free_photo_path(folder)
	var result := image.save_png(path)
	if result != OK:
		push_warning("Couldn't save a photo to %s: %s" % [path, error_string(result)])
		_show_toast(FAILED_TEXT)
		return ""
	last_photo_path = path
	_show_toast(SAVED_TEXT % path)
	photo_saved.emit(path)
	return path


## Where photos go: [member photo_dir] if set, else the folder picked in the settings
## ([method Settings.photos_directory]: "Shifting Fates" in the system Pictures folder by
## default). Always an absolute path.
func photos_directory() -> String:
	if photo_dir != "":
		return ProjectSettings.globalize_path(photo_dir)
	if settings != null:
		return settings.photos_directory()
	return SETTINGS_SCRIPT.default_photos_directory()


## The 3D camera the player sees now: the camera of the first shown level view (a visible
## SubViewportContainer whose SubViewport is drawn), else the root viewport's camera.
func find_view_camera() -> Camera3D:
	var root := get_tree().root
	var found := _camera_in_views(root)
	return found if found != null else root.get_camera_3d()


static func _camera_in_views(node: Node) -> Camera3D:
	for child: Node in node.get_children():
		var viewport := child as SubViewport
		if viewport != null:
			var container := node as SubViewportContainer
			if container == null or not container.is_visible_in_tree():
				continue
			if viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED:
				continue
			var nested := _camera_in_views(viewport)
			if nested != null:
				return nested
			if viewport.get_camera_3d() != null:
				return viewport.get_camera_3d()
			continue
		var deeper := _camera_in_views(child)
		if deeper != null:
			return deeper
	return null


static func _canvas_layers(node: Node) -> Array[CanvasLayer]:
	var found: Array[CanvasLayer] = []
	for child: Node in node.get_children():
		if child is CanvasLayer:
			found.append(child as CanvasLayer)
		found.append_array(_canvas_layers(child))
	return found


static func _copy_lens(from: Camera3D, to: Camera3D) -> void:
	to.projection = from.projection
	to.fov = from.fov
	to.size = from.size
	to.near = from.near
	to.far = from.far
	to.keep_aspect = from.keep_aspect
	to.cull_mask = from.cull_mask
	to.environment = from.environment
	to.attributes = from.attributes
	to.h_offset = from.h_offset
	to.v_offset = from.v_offset


## Sets every part's nodes to its pick (never showing a node that was hidden before).
func _apply_parts() -> void:
	_release_forced()
	var taken: Array[CanvasItem] = []
	for part: Dictionary in PARTS:
		var id: StringName = part["id"]
		if id == PART_OTHER:
			continue
		var names: Array = part["nodes"]
		for item: CanvasItem in _named_items(names):
			taken.append(item)
			_set_shown(item, is_part_visible(id))
			if item.visible:
				_force_ancestors(item)
	var keep := get_node_or_null(SCREEN_EFFECTS_PATH)
	for layer: CanvasLayer in _canvas_layers(get_tree().root):
		if layer == self or layer == keep:
			continue
		var holds_part := false
		for item: CanvasItem in taken:
			if layer.is_ancestor_of(item):
				holds_part = true
				break
		if not holds_part:
			_set_layer_shown(layer, is_part_visible(PART_OTHER))


## Shows every hidden ancestor of [param item] up to and including its CanvasLayer.
func _force_ancestors(item: CanvasItem) -> void:
	var node := item.get_parent()
	while node != null:
		var layer := node as CanvasLayer
		var canvas := node as CanvasItem
		if layer != null:
			if not layer.visible:
				_forced[layer] = false
				layer.visible = true
			return
		if canvas != null and not canvas.visible and not _forced.has(canvas):
			_forced[canvas] = false
			canvas.visible = true
		node = node.get_parent()


func _release_forced() -> void:
	for key: Object in _forced:
		if is_instance_valid(key):
			key.set(&"visible", _forced[key])
	_forced.clear()


func _set_shown(item: CanvasItem, shown: bool) -> void:
	if not _original.has(item):
		_original[item] = item.visible
	item.visible = shown and _original[item]


func _set_layer_shown(layer: CanvasLayer, shown: bool) -> void:
	var key := layer as Object
	if not _layer_original.has(key):
		_layer_original[key] = layer.visible
	layer.visible = shown and _layer_original[key]


## Puts every UI node back as it was before free cam. A dialogue box whose dialogue ended
## meanwhile stays hidden.
func _restore_ui() -> void:
	_release_forced()
	for item: CanvasItem in _original:
		if not is_instance_valid(item):
			continue
		var box := item as DialogueBox
		item.visible = _original[item] and (box == null or box.is_playing())
	for key: Object in _layer_original:
		if is_instance_valid(key):
			(key as CanvasLayer).visible = _layer_original[key]
	_original.clear()
	_layer_original.clear()


## Portals and mirror floors draw from wherever the view's camera is, in their _process: they
## keep processing through the freeze (only they: their children are pinned paused) so what
## they show follows the free camera.
func _keep_view_followers() -> void:
	for node: Node in _view_followers():
		for child: Node in node.get_children():
			if child.process_mode == Node.PROCESS_MODE_INHERIT:
				_portal_modes[child] = child.process_mode
				child.process_mode = Node.PROCESS_MODE_PAUSABLE
		_portal_modes[node] = node.process_mode
		node.process_mode = Node.PROCESS_MODE_ALWAYS


func _view_followers() -> Array[Node]:
	var found: Array[Node] = get_tree().root.find_children("*", "Portal", true, false)
	for node: Node in get_tree().root.find_children("*", "Node3D", true, false):
		var script := node.get_script() as Script
		if script != null and script.resource_path.get_file() in VIEW_FOLLOWER_SCRIPTS:
			found.append(node)
	return found


func _restore_view_followers() -> void:
	for node: Node in _portal_modes:
		if is_instance_valid(node):
			node.process_mode = _portal_modes[node]
	_portal_modes.clear()


## Keeps each HUD's score and combo read-out beside the rider as the free camera sees it.
func _follow_rider(delta: float) -> void:
	if spectator == null:
		return
	for hud: Hud in _huds():
		var score := hud.find_child("ScoreGroup", true, false) as CanvasItem
		if score != null and _original.has(score):
			var pinned := _original[score] and is_part_visible(PART_SCORE) \
				and hud.pin_score(spectator)
			score.visible = pinned
		var popup := hud.get_node_or_null(^"%ComboPopup") as CanvasItem
		if popup == null or not _original.has(popup):
			continue
		var on_screen := hud.place_combo(spectator, delta)
		popup.visible = is_part_visible(PART_COMBO) and _original[popup] and on_screen


## The rig of the rider in the view free cam started from, or null.
func _find_rider_rig() -> SkaterRig:
	if previous_camera == null:
		return null
	var view := previous_camera.get_viewport()
	for node: Node in view.find_children("*", "Skater", true, false):
		var skater := node as Skater
		if skater.is_inside_tree() and skater.rig != null:
			return skater.rig
	return null


## Lets the posed rig run through the freeze for [param seconds] (remembering its own
## process mode); 0 stands it still again.
func _run_rig(seconds: float) -> void:
	if not is_instance_valid(_posed_rig):
		return
	if seconds > 0.0:
		if _pose_settle_left <= 0.0:
			_rig_mode = _posed_rig.process_mode
		_pose_settle_left = seconds
		_posed_rig.process_mode = Node.PROCESS_MODE_ALWAYS
	else:
		_pose_settle_left = 0.0
		_posed_rig.process_mode = _rig_mode


func _settle_pose(delta: float) -> void:
	if _pose_settle_left <= 0.0:
		return
	_pose_settle_left -= delta
	if _pose_settle_left <= 0.0:
		_run_rig(0.0)


func _release_pose() -> void:
	if is_instance_valid(_posed_rig):
		if _pose_settle_left > 0.0:
			_run_rig(0.0)
		_posed_rig.release_photo_pose()
	_posed_rig = null
	_pose_settle_left = 0.0


func _huds() -> Array[Hud]:
	var found: Array[Hud] = []
	for node: Node in get_tree().root.find_children("*", "Hud", true, false):
		found.append(node as Hud)
	return found


## Every CanvasItem in the tree named one of [param names], inside a CanvasLayer.
static func _named_items(names: Array) -> Array[CanvasItem]:
	var found: Array[CanvasItem] = []
	for name_text: Variant in names:
		var nodes: Array[Node] = Engine.get_main_loop().root.find_children(
				String(name_text), "CanvasItem", true, false)
		for node: Node in nodes:
			found.append(node as CanvasItem)
	return found


func _make_part_buttons() -> void:
	for part: Dictionary in PARTS:
		var id: StringName = part["id"]
		var button := Button.new()
		button.name = "%sToggle" % String(id).capitalize().replace(" ", "")
		button.text = part["text"]
		button.toggle_mode = true
		button.focus_mode = Control.FOCUS_NONE
		button.button_pressed = part_shown[id]
		button.add_theme_font_size_override("font_size", PART_FONT_SIZE)
		button.custom_minimum_size = Vector2(0.0, 30.0)
		button.toggled.connect(func(shown: bool) -> void: set_part_shown(id, shown))
		_parts_row.add_child(button)
		_part_buttons[id] = button


func _still_valid() -> bool:
	return is_instance_valid(spectator) and spectator.is_inside_tree() and get_tree().paused


func _set_looking(value: bool) -> void:
	if looking == value:
		return
	looking = value
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if value else Input.MOUSE_MODE_VISIBLE


func _set_ui_button_text() -> void:
	_ui_button.text = SHOW_UI_TEXT if ui_hidden else HIDE_UI_TEXT


func _show_toast(text: String) -> void:
	_toast.text = text
	_toast.visible = true
	_toast.modulate.a = 1.0
	_toast_left = TOAST_SECONDS


static func _free_photo_path(folder: String) -> String:
	var stamp := Time.get_datetime_string_from_system().replace(":", "-").replace("T", "_")
	var path := folder.path_join("%s%s.png" % [PHOTO_PREFIX, stamp])
	var count := 2
	while FileAccess.file_exists(path):
		path = folder.path_join("%s%s_%d.png" % [PHOTO_PREFIX, stamp, count])
		count += 1
	return path


func _apply_look() -> void:
	_toast.add_theme_font_override("font", FontLibrary.ui_font(800))
	_toast.add_theme_stylebox_override("normal", ChromeKit.pill_style())
	ChromeKit.chrome_label(_toast, false, 1, 1)


func _on_ui_button_pressed() -> void:
	set_ui_hidden(not ui_hidden)


func _on_download_button_pressed() -> void:
	download()


func _on_exit_button_pressed() -> void:
	exit()
