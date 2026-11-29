class_name GlassEdges
extends RefCounted
## Makes near-clear solid glass in the level art visible. Chickbry glass with a high
## [code]transparency[/code] (Bryce glass) renders almost clear, but its collision is as solid as
## any wall, so it plays like an invisible wall (level 5's colonnade, user: "invisible walls
## i can hit"). Every solid art mesh whose glass is at least [constant MIN_TRANSPARENCY]
## see-through gets a second pass ([member Material.next_pass]): a fresnel edge glow and a
## faint tint in the glass's own colour, so its shape reads from any side. Collision is
## untouched, and the art files are never edited (applied when the level loads), so
## re-exports keep it.

## Glass at least this see-through (Chickbry transparency, 0..1) gets the edge pass.
const MIN_TRANSPARENCY := 0.6
## The edge pass: no fill over the faces, thin rims (fresnel power) that darken what is behind
## them toward the glass's own colour this much darker, so glass keeps the colour the world
## through it gives it.
const EDGE_FILL := 0.0
const EDGE_RIM_POWER := 3.5
const EDGE_SHADE := 0.55
## Name of the Chickbry glass parameter.
const TRANSPARENCY_PARAM := &"transparency"
const BASE_COLOR_PARAM := &"base_color"
## Meta set on a material that already has its edge pass.
const DONE_META := &"glass_edges"

## The edge pass multiplies what is drawn behind it (blend_mul): toward the glass's own colour,
## darker, where the surface turns away from the eye. Chickbry's glass goes darker there too
## (its rays bend hard and turn back inside at grazing angles), so the shapes read as dark
## glassy edges, never as a pale wash: a pale rim mixed over the dark green behind it turned
## level 5's half pipe and platform to milky ghosts (user 2026-11-29, Chickbry beside the game:
## "flat washed-out green").
const SHADER_CODE := """
shader_type spatial;
render_mode unshaded, blend_mul, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform vec3 tint = vec3(1.0);
uniform float rim_strength = 0.6;
uniform float rim_power = 2.5;
uniform float fill = 0.07;
uniform float whiten = 0.5;
uniform float shade = 1.0;
void fragment() {
	float facing = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float rim = pow(1.0 - facing, rim_power);
	vec3 edge = mix(tint * shade, vec3(1.0), whiten);
	ALBEDO = mix(vec3(1.0), edge, clamp(fill + rim * rim_strength, 0.0, 1.0));
}
"""

static var _shader: Shader = null


## Adds the edge pass to the near-clear glass under [param art]; returns the meshes given one.
static func apply(art: Node) -> Array[MeshInstance3D]:
	var dressed: Array[MeshInstance3D] = []
	if art == null:
		return dressed
	for node: Node in art.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		if not _is_solid(mesh):
			continue
		var glass := mesh.material_override as ShaderMaterial
		if glass == null or transparency_of(glass) < MIN_TRANSPARENCY:
			continue
		if not glass.has_meta(DONE_META):
			# Exported glass may already chain passes (pane filter, light, mirror view): the
			# edge goes on the end, keeping them all.
			last_pass(glass).next_pass = edge_material(glass)
			glass.set_meta(DONE_META, true)
		dressed.append(mesh)
	return dressed


## The last material in [param material]'s next_pass chain (itself when it has none).
static func last_pass(material: Material) -> Material:
	var tail := material
	while tail.next_pass != null:
		tail = tail.next_pass
	return tail


## The Chickbry glass transparency of [param material] (0 when it has none).
static func transparency_of(material: ShaderMaterial) -> float:
	var value: Variant = material.get_shader_parameter(TRANSPARENCY_PARAM)
	return float(value) if value is float or value is int else 0.0


## The edge pass for [param glass], tinted with its base colour.
static func edge_material(glass: ShaderMaterial) -> ShaderMaterial:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER_CODE
	var edge := ShaderMaterial.new()
	edge.shader = _shader
	edge.render_priority = glass.render_priority + 1
	var base: Variant = glass.get_shader_parameter(BASE_COLOR_PARAM)
	if base is Vector3:
		edge.set_shader_parameter(&"tint", base as Vector3)
	# No glass is washed white any more, near-white glass included (user 2026-11-29, a
	# screenshot of level 5's still-white columns after "still not green?? there still all
	# white"): the glass shows the world through it as Chickbry does, and only thin rims in a
	# darker shade of its own colour mark its shape.
	edge.set_shader_parameter(&"whiten", 0.0)
	edge.set_shader_parameter(&"fill", EDGE_FILL)
	edge.set_shader_parameter(&"rim_power", EDGE_RIM_POWER)
	edge.set_shader_parameter(&"shade", EDGE_SHADE)
	return edge


## True when [param mesh] belongs to a body the player collides with.
static func _is_solid(mesh: MeshInstance3D) -> bool:
	var parent := mesh.get_parent()
	return parent is CollisionObject3D and (parent as CollisionObject3D).collision_layer != 0
