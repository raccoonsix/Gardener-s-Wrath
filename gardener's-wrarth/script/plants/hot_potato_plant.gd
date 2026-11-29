class_name HotPotatoPlant
extends Plant
## The Hot Potato plant. Uses all of Plant's growth logic (SPROUT -> GROWING -> READY).
## It builds its own AnimatedSprite2D from three sprite strips, so the scene is just:
##     Node2D root (this script)      <- no child nodes needed
## Drag a strip into each slot in the Inspector (all frames in one row).
##
## Default mapping from your art:
##   SPROUT  = flat dirt with a tiny green sprout (4 frames)
##   GROWING = dirt mound with the sprout (6 frames)
##   READY   = the angry hot potato (4 frames)
## (The calm potato on dirt also fits GROWING: swap it in if you like that better.)

@export_group("Growth sprites (strips, all frames in one row)")
@export var sprout_sheet: Texture2D
@export var sprout_frames: int = 4
@export var growing_sheet: Texture2D
@export var growing_frames: int = 6
@export var ready_sheet: Texture2D
@export var ready_frames: int = 4
@export var sprite_fps: float = 6.0
@export var sprite_scale: float = 1.0


# Runs before Plant's @onready, so the AnimatedSprite2D already exists when Plant looks for it.
func _enter_tree() -> void:
	seed_id = "hot_potato"
	if get_node_or_null("AnimatedSprite2D") != null:
		return

	var frames := SpriteFrames.new()
	frames.remove_animation("default")
	_add_strip(frames, "SPROUT", sprout_sheet, sprout_frames)
	_add_strip(frames, "GROWING", growing_sheet, growing_frames)
	_add_strip(frames, "READY", ready_sheet, ready_frames)

	var sprite := AnimatedSprite2D.new()
	sprite.name = "AnimatedSprite2D"
	sprite.sprite_frames = frames
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sprite.scale = Vector2.ONE * sprite_scale
	add_child(sprite)


func _add_strip(frames: SpriteFrames, anim: String, sheet: Texture2D, count: int) -> void:
	frames.add_animation(anim)
	frames.set_animation_speed(anim, sprite_fps)
	frames.set_animation_loop(anim, true)
	if sheet == null:
		push_warning("HotPotatoPlant: no sprite strip set for " + anim)
		return
	var frame_w := sheet.get_width() / count
	var frame_h := sheet.get_height()
	for i in count:
		var atlas := AtlasTexture.new()
		atlas.atlas = sheet
		atlas.region = Rect2(i * frame_w, 0, frame_w, frame_h)
		frames.add_frame(anim, atlas)
