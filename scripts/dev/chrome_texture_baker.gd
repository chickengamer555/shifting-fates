extends SceneTree

## Bakes the Chrome Halo plaque, bar and strip pictures ([ChromeKit]) into PNGs in
## [constant ChromeKit.TEXTURE_DIR] for the themes and the HUD. Run headless from the project:
## [code]godot --headless --path . --script res://scripts/dev/chrome_texture_baker.gd[/code]

const Kit := preload("res://scripts/ui/chrome_kit.gd")


func _init() -> void:
	var dir := ProjectSettings.globalize_path(Kit.TEXTURE_DIR)
	DirAccess.make_dir_recursive_absolute(dir)
	var pictures: Dictionary[String, Image] = {
		"plaque_silver.png": Kit.plaque_image(false),
		"plaque_gold.png": Kit.plaque_image(true),
		"bar.png": Kit.bar_image(),
		"gold_strip.png": Kit.gold_strip_image(),
		"plaque_dark.png": Kit.dark_plaque_image(),
		"slab.png": Kit.slab_image(),
		"slab_dark.png": Kit.dark_slab_image(),
		"ball.png": Kit.ball_image(),
		"toggle_on.png": Kit.toggle_image(true),
		"toggle_off.png": Kit.toggle_image(false),
	}
	for file: String in pictures:
		var error := pictures[file].save_png(dir.path_join(file))
		print("%s %s" % [file, "ok" if error == OK else error_string(error)])
	quit()
