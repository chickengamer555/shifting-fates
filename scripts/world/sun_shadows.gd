class_name SunShadows
extends RefCounted
## Keeps the sun's shadows sharp and steady. The Chickbry level export gives every level's
## Sun ([DirectionalLight3D]) a shadow reaching 1500 m; spread over four splits that makes
## the shadow texels near the rider about ten times too big, so the rider's shadow was a
## dotted blob whose dots crawled from frame to frame as the camera moved or the speed lines
## widened the view (the user: "Shadows flickering issue"). [method apply] shortens each
## sun's reach to [constant REACH] and blends its splits, so no split seam jumps as the view
## moves. The art scenes are never edited (a re-export would undo it); levels call this on
## their art when they start.
##
## Two splits, not the export's four: every view of the world (the game camera, each mirror
## floor's colour view) draws the sun's shadow map once per split, so four splits drew the
## shadowed art four times a view (level 2: 519k shadow primitives a frame, 265k with two).
## The near split still ends 30 m out (directional_shadow_split_1, 0.1 of the reach) and gets
## half the shadow atlas instead of a quarter, so the rider's shadow stays as sharp. The
## level's lamps are tuned too ([method RenderBudget.apply_lamps]).

## Furthest a sun's shadow reaches (m). Beyond it the shadow fades out (fade_start).
const REACH := 300.0


## Tunes every [DirectionalLight3D] under [param art] that casts shadows, and the shadowed
## lamps ([method RenderBudget.apply_lamps]). A shorter reach set elsewhere (the web
## edition's) is kept. Returns how many suns were tuned.
static func apply(art: Node) -> int:
	if art == null:
		return 0
	var tuned := 0
	for node: Node in art.find_children("*", "DirectionalLight3D", true, false):
		var sun := node as DirectionalLight3D
		if not sun.shadow_enabled:
			continue
		sun.directional_shadow_max_distance = minf(sun.directional_shadow_max_distance, REACH)
		sun.directional_shadow_blend_splits = true
		# The web edition's single orthogonal map (WebQuality) is kept.
		if sun.directional_shadow_mode == DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS:
			sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		tuned += 1
	RenderBudget.apply_lamps(art)
	return tuned
