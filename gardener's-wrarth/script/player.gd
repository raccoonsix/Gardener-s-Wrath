
extends CharacterBody2D

signal health_changed(current, max)
signal died

const SPEED = 100.0

@export var max_health: int = 100
@export var attack_damage: int = 20

@onready var animated_sprite_2d: AnimatedSprite2D = $AnimatedSprite2D
@onready var attack_hitbox: Area2D = $AttackHitbox
@onready var attack_shape: CollisionShape2D = $AttackHitbox/CollisionShape2D

var last_direction: String = "Down"
var farm_plot_manager: FarmPlotManager

var health: int
var invincible: bool = false
var attacking: bool = false


func _ready() -> void:
	health = max_health
	attack_shape.disabled = true

	farm_plot_manager = get_tree().current_scene.get_node_or_null("Stage 1") as FarmPlotManager

	if farm_plot_manager == null:
		push_error("FarmPlotManager tidak ditemukan pada Stage 1!")


func _physics_process(_delta: float) -> void:
	var arah := Input.get_vector(
		"ui_left",
		"ui_right",
		"ui_up",
		"ui_down"
	)

	if attacking:
		velocity = Vector2.ZERO
	else:
		velocity = arah * SPEED
		play_animation(arah)

	move_and_slide()

	if Input.is_action_just_pressed("interact") and not attacking:
		interact_with_farm()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("attack") and not event.is_echo() and not attacking:
		_attack()


# =================================
# ANIMASI PLAYER
# =================================

func play_animation(direction: Vector2) -> void:
	if direction == Vector2.ZERO:
		animated_sprite_2d.play("Idle " + last_direction)
		return

	if abs(direction.x) > abs(direction.y):
		last_direction = "Right" if direction.x > 0 else "Left"
	else:
		last_direction = "Down" if direction.y > 0 else "Up"

	animated_sprite_2d.play("Walk " + last_direction)


# =================================
# INTERAKSI PERTANIAN
# =================================

func interact_with_farm() -> void:
	if farm_plot_manager == null:
		push_error("FarmPlotManager belum terhubung!")
		return

	var facing_direction := Vector2.ZERO

	match last_direction:
		"Up":
			facing_direction = Vector2.UP
		"Down":
			facing_direction = Vector2.DOWN
		"Left":
			facing_direction = Vector2.LEFT
		"Right":
			facing_direction = Vector2.RIGHT

	var tile_size = farm_plot_manager.farm_plot.tile_set.tile_size

	var target_position = global_position + Vector2(
		facing_direction.x * tile_size.x,
		facing_direction.y * tile_size.y
	)

	var local_position = farm_plot_manager.farm_plot.to_local(target_position)
	var cell = farm_plot_manager.farm_plot.local_to_map(local_position)

	if farm_plot_manager.plants_by_cell.has(cell):
		farm_plot_manager.harvest_popping_corn(cell)
	else:
		farm_plot_manager.try_plant_popping_corn(target_position)


# =================================
# SERANGAN PLAYER
# =================================

func _attack() -> void:
	attacking = true
	velocity = Vector2.ZERO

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


# =================================
# HEALTH PLAYER
# =================================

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
