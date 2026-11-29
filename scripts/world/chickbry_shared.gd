extends Node
## Autoload ChickbryLook: every Chickbry 3D surface in the game draws with one shared shader
## per kind instead of a copy per level, with the same look.
##
## Export to Godot writes each level its own chickbry_look.gdshaderinc (Chickbry's Perlin
## noise, sky, haze, light and reflections, with the level's Sky&Fog baked in as constants)
## and its own copies of the surface, water, sky, mirror, fire and paint shaders that include
## it. The code is the same in every level: only the constants differ. So the GPU compiled and
## built pipelines for the same shaders again for each level (43 copies of 16 programs): the
## multi-second stalls the first time a level, a portal view or a built-ahead level was drawn
## (user 2026-11-28: "huge lag spike going into intro", "lots of little lag spikes").
##
## As a Chickbry material enters the game (any scene: levels, portal views, the menu's pans,
## credits, and anything exported later, untouched), its shader is rebuilt with the include's
## constants turned into uniforms, and the level's values set on a copy of the material. Equal
## code shares one Shader for the whole run, compiled once. Every value is kept, so it draws
## exactly as before. Materials are converted once each and shared, as the art shares them.

## Chickbry's per-level include, by file name.
const LOOK_FILE := "chickbry_look.gdshaderinc"
## Kept in every shared shader: other code ([WebQuality]) finds Chickbry shaders by it.
const MARKER := "// chickbry_look: shared by every level (scripts/world/chickbry_shared.gd)\n"

static var _include_re := RegEx.create_from_string(
		"#include\\s+\"([^\"]*" + LOOK_FILE.replace(".", "\\.") + ")\"")
static var _const_re := RegEx.create_from_string(
		"(?m)^const\\s+(bool|int|uint|float|vec2|vec3|vec4)\\s+(\\w+)\\s*=\\s*([^;]+);[^\\n]*$")
## Shared shaders by their code.
static var _shaders: Dictionary[String, Shader] = {}
## A level include's shared text and its values, by include path.
static var _looks: Dictionary[String, Array] = {}
## Converted materials by the material they stand in for.
static var _converted: Dictionary[Material, Material] = {}


## Launch option (after [code]--[/code]) that keeps each level's own shaders (to compare).
const PER_LEVEL_ARG := "--chickbry-per-level"


func _enter_tree() -> void:
	if PER_LEVEL_ARG in OS.get_cmdline_user_args():
		return
	get_tree().node_added.connect(_on_node_added)


func _exit_tree() -> void:
	if get_tree().node_added.is_connected(_on_node_added):
		get_tree().node_added.disconnect(_on_node_added)


func _on_node_added(node: Node) -> void:
	share_node(node)


## Puts [param node]'s Chickbry materials (material override and overlay, surface overrides,
## a WorldEnvironment's sky) on the shared shaders.
static func share_node(node: Node) -> void:
	var geometry := node as GeometryInstance3D
	if geometry != null:
		if geometry.material_override is ShaderMaterial:
			geometry.material_override = shared_material(geometry.material_override)
		if geometry.material_overlay is ShaderMaterial:
			geometry.material_overlay = shared_material(geometry.material_overlay)
		var mesh_node := node as MeshInstance3D
		if mesh_node != null and mesh_node.mesh != null:
			for i in mesh_node.get_surface_override_material_count():
				var own := mesh_node.get_surface_override_material(i)
				if own is ShaderMaterial:
					mesh_node.set_surface_override_material(i, shared_material(own))
		return
	var world := node as WorldEnvironment
	if world != null and world.environment != null and world.environment.sky != null:
		var sky := world.environment.sky
		if sky.sky_material is ShaderMaterial:
			sky.sky_material = shared_material(sky.sky_material)


## The material on the shared shader standing in for [param material], or [param material]
## itself when it isn't Chickbry's.
static func shared_material(material: Material) -> Material:
	var source := material as ShaderMaterial
	if source == null or source.shader == null:
		return material
	if _converted.has(source):
		return _converted[source]
	var code := source.shader.code
	if code.begins_with(MARKER) or not _is_chickbry(source.shader):
		return material
	var values: Dictionary = {}
	var found := _include_re.search(code)
	if found != null:
		var look := _look(_resolve(found.get_string(1), source.shader.resource_path))
		if look.is_empty():
			return material
		code = code.replace(found.get_string(0), String(look[0]))
		values = look[1]
	var shared := _shared(MARKER + code)
	var copy := ShaderMaterial.new()
	copy.shader = shared
	copy.render_priority = source.render_priority
	copy.resource_name = source.resource_name
	for uniform: Dictionary in source.shader.get_shader_uniform_list(true):
		var name := String(uniform.get("name", ""))
		if name.is_empty() or uniform.get("usage", 0) & PROPERTY_USAGE_GROUP:
			continue
		copy.set_shader_parameter(name, source.get_shader_parameter(name))
	for name: String in values:
		copy.set_shader_parameter(name, values[name])
	if source.next_pass != null:
		copy.next_pass = shared_material(source.next_pass)
	_converted[source] = copy
	return copy


## How many distinct shared shaders exist so far (for tests and the warmup).
static func shared_count() -> int:
	return _shaders.size()


static func _is_chickbry(shader: Shader) -> bool:
	return shader.code.contains(LOOK_FILE) \
		or shader.resource_path.get_file().begins_with("chickbry_") \
		or shader.code.begins_with("// Chickbry 3D")


static func _shared(code: String) -> Shader:
	var key := code.md5_text()
	if _shaders.has(key):
		return _shaders[key]
	var shader := Shader.new()
	shader.code = code
	_shaders[key] = shader
	return shader


## The include at [param path] with its constants as uniforms, and their values:
## [shared text, {name: value}]; empty when it can't be read.
static func _look(path: String) -> Array:
	if _looks.has(path):
		return _looks[path]
	var include := load(path) as ShaderInclude
	if include == null:
		return []
	var text := include.code
	var values: Dictionary = {}
	for match: RegExMatch in _const_re.search_all(text):
		var value: Variant = _value(match.get_string(1), match.get_string(3).strip_edges())
		if value == null:
			continue
		values[match.get_string(2)] = value
		text = text.replace(match.get_string(0),
				"uniform %s %s;" % [match.get_string(1), match.get_string(2)])
	var look := [text, values]
	_looks[path] = look
	return look


## [param include] (as written in a shader) as a resource path, relative to [param shader_path].
static func _resolve(include: String, shader_path: String) -> String:
	if include.begins_with("res://"):
		return include
	var base := shader_path.get_slice("::", 0).get_base_dir()
	return base.path_join(include).simplify_path()


## A GLSL constant's [param text] as a value of [param type]; null when it isn't a literal.
static func _value(type: String, text: String) -> Variant:
	match type:
		"bool":
			return text == "true"
		"int":
			return int(text) if text.is_valid_int() else null
		"uint":
			var digits := text.trim_suffix("u").trim_suffix("U")
			return int(digits) if digits.is_valid_int() else null
		"float":
			return float(text) if text.is_valid_float() else null
		"vec2", "vec3", "vec4":
			if not text.begins_with(type + "(") or not text.ends_with(")"):
				return null
			var parts := text.substr(type.length() + 1, text.length() - type.length() - 2) \
				.split(",")
			var numbers: Array[float] = []
			for part in parts:
				if not part.strip_edges().is_valid_float():
					return null
				numbers.append(float(part.strip_edges()))
			var size := int(type.substr(3))
			if numbers.size() == 1:
				numbers.resize(size)
				numbers.fill(float(parts[0].strip_edges()))
			if numbers.size() != size:
				return null
			match size:
				2:
					return Vector2(numbers[0], numbers[1])
				3:
					return Vector3(numbers[0], numbers[1], numbers[2])
				_:
					return Vector4(numbers[0], numbers[1], numbers[2], numbers[3])
	return null
