class_name PopcornWeapon
extends Node2D
## Child of the Player (a Node2D named "PopcornWeapon").
## Fires straight in the player's facing direction while the attack button is held.
## Every shot uses 1 durability. When durability hits 0 the weapon BREAKS
## (effect, then it disappears) and the player goes back to the melee swing.
## The corn cob appears at the player's hand for a moment when a shot is fired
## (with recoil and a little punch), then hides again.
##
## Needs these Marker2D nodes as children of the Player (siblings of this node):
## HandRight, HandLeft, HandUp, HandDown.
##
## Optional children:
##   Visual     - AnimatedSprite2D / Sprite2D drawn pointing RIGHT (the held cob)
##   ShootSound - AudioStreamPlayer2D with a short pop sound
##   BreakSound - AudioStreamPlayer2D with a breaking sound

signal durability_changed(current: int, maximum: int)
signal broke

@export var bullet_scene: PackedScene # drag popcorn_bullet.tscn here
@export var muzzle_distance: float = 10.0 # from the hand to where bullets spawn
@export var recoil_kick: float = 3.0
@export var show_time: float = 0.2        # how long the cob stays visible after a shot
@export var spread_degrees: float = 3.0   # random bullet spread, 0 = perfectly straight
@export var punch_scale: float = 1.3      # how much the cob "pops" when firing
@export var max_durability: int = 60      # picking up more corn can never go above this
@export var low_durability_ratio: float = 0.25 # cob turns reddish below this fraction
@export var break_time: float = 0.35      # how long the break effect lasts
@export var always_visible: bool = false  # turn ON while tuning hand positions

var equipped: bool = false
var damage: int = 6
var fire_rate: float = 4.0
var durability: int = 0

var _cooldown: float = 0.0
var _recoil: float = 0.0
var _show_left: float = 0.0
var _breaking: bool = false
var _visual: Node2D
var _visual_base_scale: Vector2 = Vector2.ONE
var _punch_tween: Tween
var _break_tween: Tween
var _shoot_sound: AudioStreamPlayer2D
var _break_sound: AudioStreamPlayer2D
var _hand_nodes: Dictionary = {}

const BULLET_PATH := "res://scene/popcorn_bullet.tscn"
const LOW_COLOR := Color(1.0, 0.55, 0.55)


func _ready() -> void:
	_find_hands()
	# If the Bullet Scene slot was left empty in the Inspector, load it automatically.
	if bullet_scene == null and ResourceLoader.exists(BULLET_PATH):
		bullet_scene = load(BULLET_PATH)
	_visual = get_node_or_null("Visual") as Node2D
	if _visual != null:
		_visual_base_scale = _visual.scale
	_shoot_sound = get_node_or_null("ShootSound") as AudioStreamPlayer2D
	_break_sound = get_node_or_null("BreakSound") as AudioStreamPlayer2D
	visible = false # only shown briefly when firing


## data: {"damage": int, "fire_rate": float, "durability": int}
## ("ammo" is still accepted as the durability amount, so old pickups keep working.)
func equip(data: Dictionary) -> void:
	# A fresh weapon replaces a broken one; picking up more corn adds durability.
	if _break_tween != null and _break_tween.is_valid():
		_break_tween.kill()
	_breaking = false
	modulate = Color.WHITE

	equipped = true
	damage = data.get("damage", damage)
	fire_rate = data.get("fire_rate", fire_rate)
	var added: int = data.get("durability", data.get("ammo", 0))
	durability = mini(durability + added, max_durability)
	durability_changed.emit(durability, max_durability)


# Kept under this name so player.gd does not need changes: "can it shoot right now?"
func has_ammo() -> bool:
	return equipped and durability > 0


func is_low() -> bool:
	return durability <= maxi(1, int(max_durability * low_durability_ratio))


# Finds the four hand markers on the Player.
func _find_hands() -> void:
	var p := get_parent()
	_hand_nodes = {
		"Right": p.get_node_or_null("HandRight"),
		"Left": p.get_node_or_null("HandLeft"),
		"Up": p.get_node_or_null("HandUp"),
		"Down": p.get_node_or_null("HandDown"),
	}


# Position of the hand (relative to the Player) for the given facing direction.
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


## Call every frame. facing: normalized direction the player is facing.
## firing: true while the player holds the attack button.
func update_weapon(delta: float, facing: Vector2, firing: bool = true) -> void:
	_cooldown = maxf(_cooldown - delta, 0.0)
	_show_left = maxf(_show_left - delta, 0.0)
	_recoil = move_toward(_recoil, 0.0, delta * 40.0)

	# Put the weapon at the hand, pointing the way the player faces, with recoil
	position = _hand_position(facing) - facing * _recoil
	rotation = facing.angle()
	scale.y = -1.0 if facing.x < 0.0 else 1.0 # keep it upright when facing left
	z_index = -1 if facing == Vector2.UP else 1 # behind the player when facing up

	# Shoot
	if firing and has_ammo() and _cooldown <= 0.0:
		_fire(facing)
		_cooldown = 1.0 / fire_rate

	# Reddish tint warns that the weapon is about to break
	if not _breaking:
		modulate = LOW_COLOR if (equipped and is_low()) else Color.WHITE

	# Only visible for a short moment after a shot (or always, while tuning)
	visible = _breaking or (equipped and (always_visible or _show_left > 0.0))
	if visible and _visual == null:
		queue_redraw()


func _fire(facing: Vector2) -> void:
	if bullet_scene == null:
		push_error("PopcornWeapon: Bullet Scene is empty. Drag popcorn_bullet.tscn into it in the Inspector.")
		durability = 0
		durability_changed.emit(durability, max_durability)
		return

	var parent := get_parent() as Node2D
	var shot_direction := facing.rotated(deg_to_rad(randf_range(-spread_degrees, spread_degrees)))

	var bullet := bullet_scene.instantiate() as PopcornBullet
	bullet.global_position = parent.global_position + _hand_position(facing) + facing * muzzle_distance
	bullet.direction = shot_direction
	bullet.damage = damage
	bullet.shooter = parent # so the bullet never hurts the player who fired it
	get_tree().current_scene.add_child(bullet)

	durability -= 1
	durability_changed.emit(durability, max_durability)
	_recoil = recoil_kick
	_show_left = show_time
	_play_fire_feedback()

	if durability <= 0:
		_break()


# Pop sound (random pitch) and a quick scale punch on the cob
func _play_fire_feedback() -> void:
	if _shoot_sound != null:
		_shoot_sound.pitch_scale = randf_range(0.9, 1.1)
		_shoot_sound.play()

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

	# Pieces flying out: yellow kernels and green husk bits
	_burst(Color("ffd23f"), 10)
	_burst(Color("4fae3d"), 6)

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


# One-shot burst of little pieces at the weapon's position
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


# Simple drawn corn cob (pointing right), used when there is no "Visual" child.
func _draw() -> void:
	if _visual != null or not (equipped or _breaking):
		return
	# green husk at the back, yellow cob, little orange tip
	draw_colored_polygon(PackedVector2Array([
		Vector2(-7, 0), Vector2(-2, -4), Vector2(0, 0), Vector2(-2, 4)]), Color("4fae3d"))
	draw_rect(Rect2(-1, -3.5, 12, 7), Color("ffd23f"))
	draw_rect(Rect2(10, -2.5, 2, 5), Color("f29a1f"))
	for i in 4:
		draw_rect(Rect2(1 + i * 3, -2.5, 1, 1), Color("e0a800"))
		draw_rect(Rect2(1 + i * 3, 1.5, 1, 1), Color("e0a800"))
