class_name PopcornBullet
extends Area2D
## Scene: an Area2D root with this script.
## Optional children:
##   CollisionShape2D - if missing, a circle is added automatically.
##   Sprite           - AnimatedSprite2D (or Sprite2D) with your own art.
##                      If it has a "fly" animation it plays while flying, and if it has
##                      a "pop" animation (no loop) it plays when the bullet hits something.
## With no Sprite child, the bullet draws a little spinning popcorn kernel itself.
## Set the Area2D's Collision Mask to the layer(s) of enemies (and walls, if you want
## bullets to stop on walls).

@export var speed: float = 320.0
@export var lifetime: float = 1.2
@export var radius: float = 4.0
@export var fade_time: float = 0.15          # fades out during the last moments of its range
@export var spin_speed: float = 12.0         # only for the drawn kernel
@export var rotate_to_direction: bool = false # turn on if your art is a shape that points right

var direction: Vector2 = Vector2.RIGHT
var damage: int = 6
var shooter: Node = null # set by the weapon; never damaged by its own bullets

var _age: float = 0.0
var _hit: bool = false
var _sprite: Node2D
var _anim: AnimatedSprite2D


func _ready() -> void:
	_sprite = get_node_or_null("Sprite") as Node2D
	_anim = _sprite as AnimatedSprite2D

	if get_node_or_null("CollisionShape2D") == null:
		var shape := CollisionShape2D.new()
		var circle := CircleShape2D.new()
		circle.radius = radius
		shape.shape = circle
		add_child(shape)

	if _anim != null and _anim.sprite_frames != null and _anim.sprite_frames.has_animation("fly"):
		_anim.play("fly")

	if _sprite != null and rotate_to_direction:
		rotation = direction.angle()

	body_entered.connect(_on_body_entered)


func _physics_process(delta: float) -> void:
	if _hit:
		return

	position += direction * speed * delta

	_age += delta
	if _age >= lifetime:
		queue_free()
		return
	modulate.a = clampf((lifetime - _age) / fade_time, 0.0, 1.0)

	if _sprite == null:
		rotation += spin_speed * delta # spinning pop effect for the drawn kernel
		queue_redraw()


func _draw() -> void:
	if _sprite != null:
		return
	# fluffy white popcorn with a yellow center
	draw_circle(Vector2.ZERO, radius, Color("fff4d6"))
	draw_circle(Vector2(-radius * 0.4, -radius * 0.3), radius * 0.55, Color.WHITE)
	draw_circle(Vector2(radius * 0.4, radius * 0.3), radius * 0.45, Color("ffd34e"))


func _on_body_entered(body: Node) -> void:
	if _hit or body == shooter:
		return
	_hit = true
	set_deferred("monitoring", false) # no double hits while it disappears
	modulate.a = 1.0

	if body.has_method("take_damage"):
		body.take_damage(damage)

	# Play the "pop" animation if there is one, otherwise a small particle burst
	if _anim != null and _anim.sprite_frames != null and _anim.sprite_frames.has_animation("pop"):
		_anim.play("pop")
		await _anim.animation_finished
		queue_free()
	else:
		_spawn_pop()
		queue_free()


# Small burst of popcorn bits where the bullet hit
func _spawn_pop() -> void:
	var pop := CPUParticles2D.new()
	get_tree().current_scene.add_child(pop)
	pop.global_position = global_position
	pop.one_shot = true
	pop.explosiveness = 1.0
	pop.amount = 6
	pop.lifetime = 0.35
	pop.direction = -direction
	pop.spread = 70.0
	pop.gravity = Vector2.ZERO
	pop.initial_velocity_min = 30.0
	pop.initial_velocity_max = 70.0
	pop.scale_amount_min = 1.5
	pop.scale_amount_max = 2.5
	pop.color = Color("fff4d6")
	pop.emitting = true
	get_tree().create_timer(pop.lifetime + 0.2).timeout.connect(pop.queue_free)
