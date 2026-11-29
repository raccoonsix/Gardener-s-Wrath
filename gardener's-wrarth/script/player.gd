extends CharacterBody2D

signal health_changed(current, max)
signal died

const SPEED := 100.0   # sesuaiin sama speed lo yang lama

@export var max_health: int = 100
@export var attack_damage: int = 20

var health: int
var invincible := false
var attacking := false
var last_direction := "Down"

@onready var animated_sprite_2d: AnimatedSprite2D = $AnimatedSprite2D
@onready var attack_hitbox: Area2D = $AttackHitbox
@onready var attack_shape: CollisionShape2D = $AttackHitbox/CollisionShape2D

func _ready() -> void:
	health = max_health
	attack_shape.disabled = true

func _physics_process(_delta: float) -> void:
	var arah := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")

	if attacking:
		velocity = Vector2.ZERO
	else:
		velocity = arah * SPEED
		play_animation(arah)

	move_and_slide()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("attack") and not attacking:
		_attack()

func _attack() -> void:
	attacking = true
	animated_sprite_2d.play("Attack " + last_direction)

	attack_shape.disabled = false
	await get_tree().physics_frame
	await get_tree().physics_frame

	for body in attack_hitbox.get_overlapping_bodies():
		if body.has_method("take_damage"):
			body.take_damage(attack_damage)

	attack_shape.disabled = true
	await animated_sprite_2d.animation_finished
	attacking = false

func play_animation(dir: Vector2) -> void:
	if dir == Vector2.ZERO:
		animated_sprite_2d.play("Idle " + last_direction)
		return

	if abs(dir.x) > abs(dir.y):
		last_direction = "Right" if dir.x > 0 else "Left"
	else:
		last_direction = "Down" if dir.y > 0 else "Up"

	animated_sprite_2d.play("Walk " + last_direction)

func take_damage(amount: int) -> void:
	if invincible:
		return
	invincible = true
	health = max(health - amount, 0)
	health_changed.emit(health, max_health)
	if health <= 0:
		died.emit()
		queue_free()
		return
	await get_tree().create_timer(1.0).timeout
	invincible = false
