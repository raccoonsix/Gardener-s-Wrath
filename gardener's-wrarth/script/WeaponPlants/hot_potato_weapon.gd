class_name HotPotatoWeapon
extends Node2D
## Child of the Player (a Node2D named "HotPotatoWeapon"), same interface as PopcornWeapon.
## Throws an exploding hot potato straight in the player's facing direction while the
## attack button is held. Every throw uses 1 durability. When durability hits 0 the weapon
## BREAKS (effect, then it disappears) and the player goes back to the previous weapon / melee.
## The potato appears in the player's hand for a moment when thrown (with recoil and a punch).
##
## This weapon is PICKUP-ONLY: it does nothing until a HotPotatoPickup gives it to the player.
##
## Needs these Marker2D nodes as children of the Player (siblings of this node):
## HandRight, HandLeft, HandUp, HandDown.
##
## Optional children:
##   Visual     - AnimatedSprite2D / Sprite2D of the held potato
##   ThrowSound - AudioStreamPlayer2D with a short throw sound
##   BreakSound - AudioStreamPlayer2D with a breaking sound

signal durability_changed(current: int, maximum: int)
signal broke

@export_group("Weapon")
@export var damage: int = 40
@export var fire_rate: float = 0.9              # throws per second
@export var throw_distance: float = 110.0       # how far the potato lands
@export var explosion_radius: float = 48.0
@export var fuse_time: float = 0.5              # seconds between landing and boom
@export_flags_2d_physics var explosion_mask: int = 2 # enemy layer (your Slime is on layer 2)
@export var max_durability: int = 8             # picking up more can never go above this
@export var low_durability_ratio: float = 0.25  # potato turns reddish below this fraction
@export var break_time: float = 0.35            # how long the break effect lasts

@export_group("Sprite")
@export var sprite_sheet: Texture2D             # the strip of 4 potatoes with the fuse
@export var sheet_frames: int = 4
@export var sprite_scale: float = 0.6

@export_group("Handling")
@export var muzzle_distance: float = 6.0        # from the hand to where the potato leaves
@export var recoil_kick: float = 3.0
@export var show_time: float = 0.25             # how long the potato stays visible after a throw
@export var punch_scale: float = 1.3
@export var always_visible: bool = false        # turn ON while tuning hand positions

var equipped: bool = false
var durability: int = 0

var _cooldown: float = 0.0
var _recoil: float = 0.0
var _show_left: float = 0.0
var _breaking: bool = false
var _visual: Node2D
var _visual_base_scale: Vector2 = Vector2.ONE
var _punch_tween: Tween
var _break_tween: Tween
var _throw_sound: AudioStreamPlayer2D
var _break_sound: AudioStreamPlayer2D
var _hand_nodes: Dictionary = {}

const LOW_COLOR := Color(1.0, 0.55, 0.55)


func _ready() -> void:
	_find_hands()
	_visual = get_node_or_null("Visual") as Node2D
	if _visual == null:
		_visual = _build_visual_from_sheet()
	if _visual != null:
		_visual_base_scale = _visual.scale
	_throw_sound = get_node_or_null("ThrowSound") as AudioStreamPlayer2D
	_break_sound = get_node_or_null("BreakSound") as AudioStreamPlayer2D
	visible = false


func _build_visual_from_sheet() -> Node2D:
	if sprite_sheet == null:
		return null # falls back to a simple drawn potato
	var frame_w := sprite_sheet.get_width() / sheet_frames
	var frame_h := sprite_sheet.get_height()
	var frames := SpriteFrames.new()
	frames.set_animation_speed("default", 10.0)
	frames.set_animation_loop("default", true)
	for i in sheet_frames:
		var atlas := AtlasTexture.new()
		atlas.atlas = sprite_sheet
		atlas.region = Rect2(i * frame_w, 0, frame_w, frame_h)
		frames.add_frame("default", atlas)
	var sprite := AnimatedSprite2D.new()
	sprite.sprite_frames = frames
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sprite.scale = Vector2.ONE * sprite_scale
	add_child(sprite)
	sprite.play("default")
	return sprite


## data: {"damage": int, "durability": int}  ("ammo" is also accepted as the durability amount)
func equip(data: Dictionary) -> void:
	# A fresh weapon replaces a broken one; picking up more adds durability.
	_cancel_break()

	equipped = true
	damage = data.get("damage", damage)
	var added: int = data.get("durability", data.get("ammo", 0))
	durability = mini(durability + added, max_durability)
	durability_changed.emit(durability, max_durability)


# Same name as the popcorn weapon so player.gd works with both: "can it be used right now?"
func has_ammo() -> bool:
	return equipped and durability > 0


func is_low() -> bool:
	return durability <= maxi(1, int(max_durability * low_durability_ratio))


func _find_hands() -> void:
	var p := get_parent()
	_hand_nodes = {
		"Right": p.get_node_or_null("HandRight"),
		"Left": p.get_node_or_null("HandLeft"),
		"Up": p.get_node_or_null("HandUp"),
		"Down": p.get_node_or_null("HandDown"),
	}


func _hand_position(facing: Vector2) -> Vector2:
	var key := "Right"
	if facing == Vector2.UP:
		key = "Up"
	elif facing == Vector2.DOWN:
		key = "Down"
	elif facing == Vector2.LEFT:
		key = "Left"
	var marker := _hand_nodes.get(key) as Node2D
	return marker.position if marker != null else Vector2.ZERO


## Call every frame. facing: normalized direction the player faces.
## firing: true while the player holds the attack button.
func update_weapon(delta: float, facing: Vector2, firing: bool = true) -> void:
	_cooldown = maxf(_cooldown - delta, 0.0)
	_show_left = maxf(_show_left - delta, 0.0)
	_recoil = move_toward(_recoil, 0.0, delta * 40.0)

	position = _hand_position(facing) - facing * _recoil
	z_index = -1 if facing == Vector2.UP else 1 # behind the player when facing up

	if firing and has_ammo() and _cooldown <= 0.0:
		_throw(facing)
		_cooldown = 1.0 / fire_rate

	# Reddish tint warns that the weapon is about to break
	if not _breaking:
		modulate = LOW_COLOR if (equipped and is_low()) else Color.WHITE

	visible = _breaking or (equipped and (always_visible or _show_left > 0.0))
	if visible and _visual == null:
		queue_redraw()


## Hide the weapon (the player calls this when switching to another weapon).
func hide_weapon() -> void:
	_show_left = 0.0
	_cancel_break()
	visible = false


func _cancel_break() -> void:
	if _break_tween != null and _break_tween.is_valid():
		_break_tween.kill()
	_breaking = false
	modulate = Color.WHITE


func _throw(facing: Vector2) -> void:
	var parent := get_parent() as Node2D

	var bomb := PotatoBomb.new()
	bomb.start_position = parent.global_position + _hand_position(facing) + facing * muzzle_distance
	bomb.direction = facing
	bomb.damage = damage
	bomb.shooter = parent # the blast never hurts the player who threw it
	bomb.sprite_sheet = sprite_sheet
	bomb.sheet_frames = sheet_frames
	bomb.sprite_scale = sprite_scale
	bomb.throw_distance = throw_distance
	bomb.explosion_radius = explosion_radius
	bomb.fuse_time = fuse_time
	bomb.explosion_mask = explosion_mask
	get_tree().current_scene.add_child(bomb)

	durability -= 1
	durability_changed.emit(durability, max_durability)
	_recoil = recoil_kick
	_show_left = show_time
	_play_throw_feedback()

	if durability <= 0:
		_break()


func _play_throw_feedback() -> void:
	if _throw_sound != null:
		_throw_sound.pitch_scale = randf_range(0.9, 1.1)
		_throw_sound.play()
	if _visual != null:
		if _punch_tween != null and _punch_tween.is_valid():
			_punch_tween.kill()
		_visual.scale = _visual_base_scale * punch_scale
		_punch_tween = create_tween()
		_punch_tween.tween_property(_visual, "scale", _visual_base_scale, 0.1)


# The weapon ran out of durability: break effect, then it disappears.
func _break() -> void:
	equipped = false
	_breaking = true
	broke.emit()

	if _break_sound != null:
		_break_sound.pitch_scale = randf_range(0.9, 1.05)
		_break_sound.play()

	# Pieces flying out: potato skin and a few purple fuse sparks
	_burst(Color("c98a55"), 10)
	_burst(Color("b967ff"), 5)

	# Flash red and fade out
	modulate = Color(1.6, 0.4, 0.4)
	if _break_tween != null and _break_tween.is_valid():
		_break_tween.kill()
	_break_tween = create_tween()
	_break_tween.tween_property(self, "modulate", Color(1.0, 0.3, 0.3, 0.0), break_time)
	_break_tween.finished.connect(_on_break_finished)


func _on_break_finished() -> void:
	_breaking = false
	visible = false
	modulate = Color.WHITE


func _burst(color: Color, amount: int) -> void:
	var bits := CPUParticles2D.new()
	get_tree().current_scene.add_child(bits)
	bits.global_position = global_position
	bits.one_shot = true
	bits.explosiveness = 1.0
	bits.amount = amount
	bits.lifetime = 0.5
	bits.spread = 180.0
	bits.gravity = Vector2.ZERO
	bits.initial_velocity_min = 35.0
	bits.initial_velocity_max = 80.0
	bits.damping_min = 60.0
	bits.damping_max = 90.0
	bits.scale_amount_min = 1.5
	bits.scale_amount_max = 3.0
	bits.color = color
	bits.emitting = true
	get_tree().create_timer(bits.lifetime + 0.2).timeout.connect(bits.queue_free)


# Simple drawn potato, used when there is no sprite sheet / "Visual" child.
func _draw() -> void:
	if _visual != null or not (equipped or _breaking):
		return
	draw_circle(Vector2.ZERO, 6.0, Color("a8693a"))
	draw_circle(Vector2(-2, -2), 2.0, Color("c98a55"))
	draw_circle(Vector2(0, -8), 1.5, Color("b967ff"))
