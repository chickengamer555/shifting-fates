class_name SettingsMenu
extends Control
## Settings screen: volume sliders, the controls (look sensitivity for the mouse and the
## right stick) and display options
## (fullscreen, 4:3 or widescreen, CRT filter on/off and its intensity), and the photo
## folder: its button shows where free cam photos are saved and opens a folder picker; Open
## shows the folder in the system's file manager.
##
## Drawn in the Chrome Halo look ([ChromeKit]) like the pause menu and the Music panel: a dark
## glass panel with a faint warm rim over the dimmed screen, a chrome "SETTINGS" title with a
## soft gold rule under it, light Cinzel row labels, the same chrome plaque buttons, sliders as
## grooves filled with gold under a glass ball, toggles as chrome switches and every value as
## chrome figures in a dark sunken pill (the scene and theme supply the panel, sliders and
## switches; [method _apply_look] the rest).
##
## Edits a Settings node: the [code]Settings[/code] autoload unless [member settings] is set
## before the menu enters the tree. Changes apply live; Back (or ui_cancel) saves and emits
## [signal closed].
##
## Three tabs: General (everything above), Keyboard and Controller. The binding tabs list
## every rebindable control ([constant InputBindings.ACTIONS]) with its key / button; pick
## one and press the new key, mouse button, controller button, stick or trigger
## ([member bindings] swaps with whatever had it; Esc cancels). A line under the list
## ([member bind_notice]) says when the input was already used by another control and what
## that control has now (the user, 2026-11-28: "it should say if the keybind is being used
## for something else"); that control's button flashes gold. "Reset to defaults" restores
## that device's set. The screen works with the mouse, the keyboard (arrows or W A S D,
## Enter) and a controller (d-pad or left stick, Cross, Circle to go back, L1 / R1 change
## tab): the shown tab's button takes the focus when the screen opens.

## The player left the screen. The owner decides what to show next.
signal closed

const SETTINGS_SCRIPT := preload("res://autoload/settings.gd")
const PERCENT := 100.0
const VOLUME_STEP := 0.01
const SENSITIVITY_STEP := 0.05
const INTENSITY_STEP := 0.05
const ASPECT_STANDARD_TEXT := "4:3"
const ASPECT_WIDESCREEN_TEXT := "Widescreen (16:9)"
## Inter weight of the value read-outs (numbers stay in the clean UI font).
const VALUE_WEIGHT := 800
## Cinzel weights of the nameplate and the row labels, and the labels' size (px).
const TITLE_WEIGHT := 900
const LABEL_WEIGHT := 900
const LABEL_SIZE := 22
## Row labels on the dark panel: warm off-white, with a soft dark shadow under them.
const LABEL_COLOR := Color(1.0, 0.96, 0.88, 0.94)
const LABEL_SHADOW := Color(0.0, 0.0, 0.0, 0.55)
## Extrusion depth (px) of the nameplate's chrome.
const TITLE_DEPTH := 4
const BINDINGS_SCRIPT := preload("res://autoload/input_bindings.gd")
const WAITING_KEY_TEXT := "Press a key or mouse button..."
const WAITING_PAD_TEXT := "Press a button, stick or trigger..."
const RESET_TEXT := "Reset to defaults"
## The binding tabs' line under the list: a hint, or what a rebind took from another control.
const BIND_HINT_TEXT := "Pick a control, then press its new input. Esc cancels."
## [code]%s[/code]: the input, the control that had it, that control, what it has now.
const BIND_CLASH_TEXT := "%s was already used by %s. Swapped: %s now uses %s."
## The same when the rebound control had no input to give back.
const BIND_CLASH_UNBOUND_TEXT := "%s was already used by %s. %s has no input now."
const BIND_HINT_COLOR := Color(1.0, 0.96, 0.88, 0.6)
const BIND_CLASH_COLOR := Color(1.0, 0.8, 0.38, 1.0)
const BIND_NOTICE_SIZE := 17
## Seconds the control that lost its input flashes gold.
const CLASH_FLASH_SECONDS := 1.2
## Rebind buttons' width (px).
const BIND_BUTTON_WIDTH := 300
## The photo folder button's text size (px): a path, in the clean UI font so it reads as
## typed.
const PATH_SIZE := 15
## Home folder shown as this in the photo folder button.
const HOME_MARK := "~"
const PHOTO_DIALOG_TITLE := "Choose the photo folder"
## Joypad shoulders flip the tabs.
const TAB_PREVIOUS := JOY_BUTTON_LEFT_SHOULDER
const TAB_NEXT := JOY_BUTTON_RIGHT_SHOULDER

## The preferences this menu edits. Null at ready means the [code]Settings[/code] autoload.
var settings: SETTINGS_SCRIPT = null
## The bindings the Keyboard / Controller tabs edit. Null at ready means the
## [code]InputBindings[/code] autoload.
var bindings: BINDINGS_SCRIPT = null
## The tab shown: 0 General, 1 Keyboard, 2 Controller.
var page: int = 0
## The action waiting for its new input, or empty.
var capturing: StringName = &""
var _capturing_device: int = BINDINGS_SCRIPT.Device.KEYBOARD
## Per device: action -> its rebind button.
var _bind_buttons: Array[Dictionary] = [{}, {}]
## The line under the binding lists: [constant BIND_HINT_TEXT], or after a rebind that took
## another control's input, which control that was ([constant BIND_CLASH_TEXT]).
var bind_notice: Label = null
## The control the last rebind took its input from, or empty.
var last_clash: StringName = &""

## Slider -> bus it controls.
var _volume_sliders: Dictionary[Range, StringName] = {}
## Slider -> label showing its value as a percentage.
var _value_labels: Dictionary[Range, Label] = {}
## The folder picker, made on first use.
var _photo_dialog: FileDialog = null

@onready var _master_slider: Range = %MasterSlider
@onready var _music_slider: Range = %MusicSlider
@onready var _sfx_slider: Range = %SfxSlider
@onready var _sensitivity_slider: Range = %SensitivitySlider
@onready var _master_value: Label = %MasterValue
@onready var _music_value: Label = %MusicValue
@onready var _sfx_value: Label = %SfxValue
@onready var _sensitivity_value: Label = %SensitivityValue
@onready var _fullscreen_check: BaseButton = %FullscreenCheck
@onready var _aspect_button: Button = %AspectButton
@onready var _crt_check: BaseButton = %CrtCheck
@onready var _crt_intensity_slider: Range = %CrtIntensitySlider
@onready var _crt_intensity_value: Label = %CrtIntensityValue
@onready var _photo_folder_button: Button = %PhotoFolderButton
@onready var _photo_folder_open: BaseButton = %PhotoFolderOpen
@onready var _back_button: BaseButton = %BackButton
@onready var _title: Label = %Title
@onready var _grid: Container = _master_slider.get_parent()
@onready var _tab_buttons: Array[BaseButton] = [%GeneralTab, %KeyboardTab, %ControllerTab]
@onready var _pages: Array[Control] = [_grid, %KeyboardPage, %ControllerPage]
@onready var _lists: Array[Container] = [%KeyboardList, %ControllerList]


func _ready() -> void:
	set_meta("verify_unit", "SettingsMenu")
	if settings == null:
		settings = Settings
	if bindings == null:
		bindings = InputBindings
	_volume_sliders = {
		_master_slider: SETTINGS_SCRIPT.BUS_MASTER,
		_music_slider: SETTINGS_SCRIPT.BUS_MUSIC,
		_sfx_slider: SETTINGS_SCRIPT.BUS_SFX,
	}
	_value_labels = {
		_master_slider: _master_value,
		_music_slider: _music_value,
		_sfx_slider: _sfx_value,
		_crt_intensity_slider: _crt_intensity_value,
	}
	_apply_look()
	for slider: Range in _volume_sliders:
		slider.min_value = 0.0
		slider.max_value = 1.0
		slider.step = VOLUME_STEP
		slider.value_changed.connect(_on_volume_slider_value_changed.bind(slider))
	_sensitivity_slider.min_value = SETTINGS_SCRIPT.MIN_MOUSE_SENSITIVITY
	_sensitivity_slider.max_value = SETTINGS_SCRIPT.MAX_MOUSE_SENSITIVITY
	_sensitivity_slider.step = SENSITIVITY_STEP
	_sensitivity_slider.value_changed.connect(_on_sensitivity_slider_value_changed)
	_fullscreen_check.toggled.connect(_on_fullscreen_check_toggled)
	_aspect_button.toggled.connect(_on_aspect_button_toggled)
	_crt_check.toggled.connect(_on_crt_check_toggled)
	_crt_intensity_slider.min_value = 0.0
	_crt_intensity_slider.max_value = 1.0
	_crt_intensity_slider.step = INTENSITY_STEP
	_crt_intensity_slider.value_changed.connect(_on_crt_intensity_slider_value_changed)
	_photo_folder_button.pressed.connect(_on_photo_folder_button_pressed)
	_photo_folder_open.pressed.connect(_on_photo_folder_open_pressed)
	_back_button.pressed.connect(_on_back_button_pressed)
	for slider: Range in [_master_slider, _music_slider, _sfx_slider, _sensitivity_slider,
			_crt_intensity_slider]:
		SliderFocus.wire(slider)
	_build_binding_rows()
	_build_bind_notice()
	var group := ButtonGroup.new()
	for index: int in _tab_buttons.size():
		_tab_buttons[index].button_group = group
		_tab_buttons[index].pressed.connect(show_page.bind(index))
	bindings.bindings_changed.connect(_refresh_bindings)
	bindings.device_changed.connect(_on_bindings_device_changed)
	visibility_changed.connect(_on_visibility_changed)
	UiSounds.wire_back(_back_button)
	UiSounds.wire(self)
	refresh()
	show_page(0, false)
	if is_visible_in_tree():
		_tab_buttons[page].grab_focus.call_deferred()


## The chrome dressing: chrome title, light row labels, value pills.
func _apply_look() -> void:
	var title_font := FontLibrary.title_font(TITLE_WEIGHT)
	if title_font is FontVariation:
		(title_font as FontVariation).spacing_glyph = 3
	_title.add_theme_font_override("font", title_font)
	ChromeKit.chrome_label(_title, false, TITLE_DEPTH)
	var values: Array[Label] = [_sensitivity_value]
	values.append_array(_value_labels.values())
	var label_font := FontLibrary.title_font(LABEL_WEIGHT)
	for child: Node in _grid.get_children():
		var label := child as Label
		if label == null or values.has(label):
			continue
		label.add_theme_font_override("font", label_font)
		label.add_theme_font_size_override("font_size", LABEL_SIZE)
		_light_label(label)
	var value_font := FontLibrary.ui_font(VALUE_WEIGHT)
	_photo_folder_button.add_theme_font_override("font", value_font)
	_photo_folder_button.add_theme_font_size_override("font_size", PATH_SIZE)
	for label: Label in values:
		label.add_theme_font_override("font", value_font)
		label.add_theme_stylebox_override("normal", ChromeKit.pill_style())
		ChromeKit.chrome_label(label, false, 1, 1)


## A row label set on the dark panel: light, with a soft shadow under it.
static func _light_label(label: Label) -> void:
	label.add_theme_color_override("font_color", LABEL_COLOR)
	label.add_theme_color_override("font_shadow_color", LABEL_SHADOW)
	label.add_theme_constant_override("shadow_offset_x", 0)
	label.add_theme_constant_override("shadow_offset_y", 1)
	label.add_theme_constant_override("outline_size", 0)


## While a control waits for its new input, every press comes here first (nothing else may
## use it: not the menu's focus, not the pause key).
func _input(event: InputEvent) -> void:
	if capturing == &"" or not is_visible_in_tree():
		return
	if event.is_echo() or not _is_press(event):
		if event is InputEventKey or event is InputEventMouseButton \
				or event is InputEventJoypadButton:
			get_viewport().set_input_as_handled()
		return
	get_viewport().set_input_as_handled()
	var key := event as InputEventKey
	if key != null and key.physical_keycode == KEY_ESCAPE:
		cancel_capture()
		return
	if BINDINGS_SCRIPT.accepts(event, _capturing_device as BINDINGS_SCRIPT.Device):
		var action := capturing
		var device := _capturing_device as BINDINGS_SCRIPT.Device
		var taken: StringName = bindings.action_using(event, action)
		var had: String = bindings.binding(action, device)
		capturing = &""
		bindings.rebind(action, event)
		_refresh_bindings()
		_focus_bind_button(action)
		if taken != &"":
			_tell_clash(taken, BINDINGS_SCRIPT.encode(event), had, device)


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		close()
		return
	var button := event as InputEventJoypadButton
	if button != null and button.pressed and button.button_index in [TAB_PREVIOUS, TAB_NEXT]:
		get_viewport().set_input_as_handled()
		var step := -1 if button.button_index == TAB_PREVIOUS else 1
		show_page(wrapi(page + step, 0, _pages.size()))


## Shows tab [param index] (0 General, 1 Keyboard, 2 Controller); [param focus] moves the
## focus onto its tab button.
func show_page(index: int, focus: bool = true) -> void:
	cancel_capture()
	page = clampi(index, 0, _pages.size() - 1)
	_clear_notice()
	for i: int in _pages.size():
		_pages[i].visible = i == page
		_tab_buttons[i].set_pressed_no_signal(i == page)
	if focus and is_visible_in_tree():
		_tab_buttons[page].grab_focus()


## Starts waiting for [param action]'s new input on [param device]
## ([enum InputBindings.Device]).
func begin_capture(action: StringName, device: int) -> void:
	cancel_capture()
	_clear_notice()
	capturing = action
	_capturing_device = device
	var button: Button = _bind_buttons[device].get(action)
	if button != null:
		button.text = WAITING_PAD_TEXT if device == BINDINGS_SCRIPT.Device.PAD \
				else WAITING_KEY_TEXT


## Stops waiting for a new input; the binding stays as it was.
func cancel_capture() -> void:
	if capturing == &"":
		return
	var action := capturing
	capturing = &""
	_refresh_bindings()
	_focus_bind_button(action)


## Shows the stored values without counting as a change.
func refresh() -> void:
	for slider: Range in _volume_sliders:
		slider.set_value_no_signal(settings.get_volume(_volume_sliders[slider]))
	_sensitivity_slider.set_value_no_signal(settings.mouse_sensitivity)
	_fullscreen_check.set_pressed_no_signal(settings.fullscreen)
	_aspect_button.set_pressed_no_signal(settings.widescreen)
	_crt_check.set_pressed_no_signal(settings.crt_enabled)
	_crt_intensity_slider.set_value_no_signal(settings.crt_intensity)
	_update_value_labels()
	_show_photo_folder()


## Opens the folder picker at the current photo folder.
func open_photo_folder_dialog() -> void:
	if _photo_dialog == null:
		_photo_dialog = FileDialog.new()
		_photo_dialog.name = "PhotoFolderDialog"
		_photo_dialog.title = PHOTO_DIALOG_TITLE
		_photo_dialog.file_mode = FileDialog.FILE_MODE_OPEN_DIR
		_photo_dialog.access = FileDialog.ACCESS_FILESYSTEM
		_photo_dialog.use_native_dialog = true
		_photo_dialog.dir_selected.connect(choose_photo_folder)
		add_child(_photo_dialog)
	var folder := settings.photos_directory()
	_photo_dialog.current_dir = folder if DirAccess.dir_exists_absolute(folder) \
			else folder.get_base_dir()
	_photo_dialog.popup_centered_ratio()


## Makes [param path] the photo folder (saved with the rest on Back).
func choose_photo_folder(path: String) -> void:
	settings.set_photo_folder(path)
	_show_photo_folder()
	if _photo_folder_button.is_visible_in_tree():
		_photo_folder_button.grab_focus()


## [param path] with the home folder written as [constant HOME_MARK].
static func short_path(path: String) -> String:
	var home := OS.get_environment("HOME")
	if home == "":
		home = OS.get_environment("USERPROFILE")
	home = home.replace("\\", "/").trim_suffix("/")
	var shown := path.replace("\\", "/")
	if home != "" and (shown == home or shown.begins_with(home + "/")):
		return HOME_MARK + shown.substr(home.length())
	return shown


func _show_photo_folder() -> void:
	var folder := settings.photos_directory()
	_photo_folder_button.text = short_path(folder)
	_photo_folder_button.tooltip_text = folder


## Saves any changes and emits [signal closed].
func close() -> void:
	cancel_capture()
	if settings.is_dirty:
		settings.save_settings()
	closed.emit()


func _update_value_labels() -> void:
	_sensitivity_value.text = "%.2fx" % _sensitivity_slider.value
	for slider: Range in _value_labels:
		_value_labels[slider].text = "%d%%" % roundi(slider.value * PERCENT)
	_aspect_button.text = (
		ASPECT_WIDESCREEN_TEXT if _aspect_button.button_pressed else ASPECT_STANDARD_TEXT)
	_crt_intensity_slider.editable = _crt_check.button_pressed


func _on_volume_slider_value_changed(value: float, slider: Range) -> void:
	settings.set_volume(_volume_sliders[slider], value)
	_update_value_labels()


func _on_sensitivity_slider_value_changed(value: float) -> void:
	settings.set_mouse_sensitivity(value)
	_update_value_labels()


func _on_fullscreen_check_toggled(enabled: bool) -> void:
	settings.set_fullscreen(enabled)


func _on_aspect_button_toggled(enabled: bool) -> void:
	settings.set_widescreen(enabled)
	_update_value_labels()


func _on_crt_check_toggled(enabled: bool) -> void:
	settings.set_crt_enabled(enabled)
	_update_value_labels()


func _on_crt_intensity_slider_value_changed(value: float) -> void:
	settings.set_crt_intensity(value)
	_update_value_labels()


func _on_photo_folder_button_pressed() -> void:
	open_photo_folder_dialog()


func _on_photo_folder_open_pressed() -> void:
	var folder := settings.photos_directory()
	DirAccess.make_dir_recursive_absolute(folder)
	OS.shell_open(folder)


func _on_back_button_pressed() -> void:
	close()


func _on_visibility_changed() -> void:
	if visible:
		refresh()
		_tab_buttons[page].grab_focus.call_deferred()
	else:
		cancel_capture()


## One row per rebindable action in each device's list: its name in light Cinzel and a
## plaque button showing the input; "Reset to defaults" closes each list.
func _build_binding_rows() -> void:
	var label_font := FontLibrary.title_font(LABEL_WEIGHT)
	for device: int in _lists.size():
		var list := _lists[device]
		for action: StringName in BINDINGS_SCRIPT.ACTIONS:
			var label := Label.new()
			label.text = BINDINGS_SCRIPT.ACTIONS[action]
			label.add_theme_font_override("font", label_font)
			label.add_theme_font_size_override("font_size", LABEL_SIZE)
			_light_label(label)
			list.add_child(label)
			var button := Button.new()
			button.name = "%sBind%d" % [String(action).to_pascal_case(), device]
			button.custom_minimum_size = Vector2(BIND_BUTTON_WIDTH, 0)
			button.focus_mode = Control.FOCUS_ALL
			button.clip_text = true
			button.pressed.connect(begin_capture.bind(action, device))
			list.add_child(button)
			_bind_buttons[device][action] = button
		list.add_child(Control.new())
		var reset := Button.new()
		reset.name = "Reset%d" % device
		reset.text = RESET_TEXT
		reset.pressed.connect(_on_reset_pressed.bind(device))
		list.add_child(reset)
	# The binding pages scroll in the space the General page takes.
	var room := _grid.get_combined_minimum_size()
	for index: int in range(1, _pages.size()):
		_pages[index].custom_minimum_size = room
	_refresh_bindings()


## Every rebind button shows its action's input now.
func _refresh_bindings() -> void:
	if bindings == null:
		return
	for device: int in _bind_buttons.size():
		for action: StringName in _bind_buttons[device]:
			if action == capturing and device == _capturing_device:
				continue
			var button: Button = _bind_buttons[device][action]
			button.text = bindings.describe(bindings.binding(action,
					device as BINDINGS_SCRIPT.Device))


func _focus_bind_button(action: StringName) -> void:
	var button: Button = _bind_buttons[_capturing_device].get(action)
	if button != null and button.is_visible_in_tree():
		button.grab_focus()


static func _is_press(event: InputEvent) -> bool:
	if event is InputEventJoypadMotion:
		return absf((event as InputEventJoypadMotion).axis_value) >= BINDINGS_SCRIPT.AXIS_TOUCH
	return event.is_pressed()


func _on_reset_pressed(device: int) -> void:
	cancel_capture()
	_clear_notice()
	bindings.reset_to_defaults(true, device)
	_refresh_bindings()


## A controller picked up (its Xbox or PlayStation names) or the keyboard: rename the inputs.
func _on_bindings_device_changed(_device: int) -> void:
	_refresh_bindings()


## The notice line between the pages and Back; shown on the binding tabs only.
func _build_bind_notice() -> void:
	bind_notice = Label.new()
	bind_notice.name = "BindNotice"
	bind_notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bind_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bind_notice.add_theme_font_override("font", FontLibrary.ui_font(VALUE_WEIGHT))
	bind_notice.add_theme_font_size_override("font_size", BIND_NOTICE_SIZE)
	_light_label(bind_notice)
	# Room for two lines always, so the panel never jumps when a notice comes or goes.
	bind_notice.custom_minimum_size = Vector2(0, BIND_NOTICE_SIZE * 2.8)
	var layout := _back_button.get_parent() as BoxContainer
	layout.add_child(bind_notice)
	layout.move_child(bind_notice, _back_button.get_index())
	# The binding pages give the line their room, so every tab keeps the panel's height.
	var room := bind_notice.custom_minimum_size.y + layout.get_theme_constant("separation")
	for index: int in range(1, _pages.size()):
		var size := _pages[index].custom_minimum_size
		_pages[index].custom_minimum_size = Vector2(size.x, maxf(size.y - room, 0.0))
	_clear_notice()


## Back to the hint (no clash said).
func _clear_notice() -> void:
	last_clash = &""
	if bind_notice == null:
		return
	bind_notice.visible = page != 0
	bind_notice.text = BIND_HINT_TEXT
	bind_notice.add_theme_color_override("font_color", BIND_HINT_COLOR)


## Says that [param code] belonged to [param taken], which now has [param given] (the rebound
## control's old input), and flashes [param taken]'s button.
func _tell_clash(taken: StringName, code: String, given: String,
		device: BINDINGS_SCRIPT.Device) -> void:
	last_clash = taken
	var other_name: String = BINDINGS_SCRIPT.ACTIONS[taken]
	if given.is_empty():
		bind_notice.text = BIND_CLASH_UNBOUND_TEXT % [bindings.describe(code), other_name,
				other_name]
	else:
		bind_notice.text = BIND_CLASH_TEXT % [bindings.describe(code), other_name, other_name,
				bindings.describe(given)]
	bind_notice.add_theme_color_override("font_color", BIND_CLASH_COLOR)
	bind_notice.visible = true
	var button: Button = _bind_buttons[device].get(taken)
	if button == null:
		return
	button.modulate = BIND_CLASH_COLOR
	var flash := button.create_tween()
	flash.tween_property(button, "modulate", Color.WHITE, CLASH_FLASH_SECONDS)
