class_name Graphics
## The GRAFIKK setting: what each level costs the device. Settings.graphics
## holds the level; apply() sets it on the game that is running.
##
##   Lav      no MSAA, no sun shadows, no glow, the 3D picture drawn at 0.75
##            of the screen's size, under half of the small plants and stones
##            beside the path, a third of the grass tufts (drawn less far
##            off) and half of the animals; the path's surfaces
##            are mixed the cheaper way, without puddles (GroundArt.SHADER);
##            in the 2D sections no life in the background (birds, leaves,
##            embers, smoke: PfBatch.life).
##   Middels  what the game has always used on a phone: MSAA 2x, sun shadows
##            to 35 m, glow, full size, everything beside the path.
##   Høy      MSAA 4x, softer sun shadows to 60 m on a larger shadow map.
##
## What stands beside the path changes from the next stretch of road built.

const LOW := 0
const MEDIUM := 1
const HIGH := 2
const NAMES: PackedStringArray = ["LAV", "MIDDELS", "HØY"]
const LEVELS: Array[Dictionary] = [
	{"msaa": Viewport.MSAA_DISABLED, "scale": 0.75, "shadows": false, "shadow_far": 35.0, "glow": false,
		"clutter": 0.45, "tufts": 0.3, "fauna": 0.5, "ground_detail": false,
		"life": false},
	{"msaa": Viewport.MSAA_2X, "scale": 1.0, "shadows": true, "shadow_far": 35.0, "glow": true,
		"clutter": 1.0, "tufts": 1.0, "fauna": 1.0, "ground_detail": true, "life": true},
	{"msaa": Viewport.MSAA_4X, "scale": 1.0, "shadows": true, "shadow_far": 60.0, "glow": true,
		"clutter": 1.0, "tufts": 1.0, "fauna": 1.0, "ground_detail": true, "life": true},
]

## Share of the small things beside the path (GroundArt) and of the animals
## (GroundArt.fauna) that are placed. Read when a stretch of road is built.
static var clutter := 1.0
## Share of the grass tufts along the path that are placed (GroundArt, tufts).
static var tufts := 1.0
static var fauna := 1.0
## Whether the 2D sections' backgrounds have life in them (PfBatch.life).
## Read when a section is built.
static var life := true


static func level() -> Dictionary:
	return LEVELS[clampi(Settings.graphics, LOW, HIGH)]


## Sets the level on what is drawn now. `sun` and `env` are the run's own
## (null: only the viewport and the densities are set).
static func apply(viewport: Viewport, sun: DirectionalLight3D = null, env: Environment = null) -> void:
	var data := level()
	clutter = data.clutter
	tufts = data.tufts
	fauna = data.fauna
	life = data.life
	GroundArt.set_detail(data.ground_detail)
	if viewport != null:
		viewport.msaa_3d = data.msaa
		viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
		viewport.scaling_3d_scale = data.scale
	if sun != null:
		sun.shadow_enabled = data.shadows
		sun.directional_shadow_max_distance = data.shadow_far
	if env != null:
		env.glow_enabled = data.glow
	# The shadow map: the project's own on Middels, larger and softer on Høy.
	var size: int = ProjectSettings.get_setting_with_override("rendering/lights_and_shadows/directional_shadow/size")
	var soft: int = ProjectSettings.get_setting_with_override(
		"rendering/lights_and_shadows/directional_shadow/soft_shadow_filter_quality")
	if Settings.graphics == HIGH:
		size = maxi(size, 4096)
		soft = maxi(soft, RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM)
	RenderingServer.directional_shadow_atlas_set_size(size, true)
	RenderingServer.directional_soft_shadow_filter_set_quality(soft)
