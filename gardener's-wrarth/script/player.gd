
extends CharacterBody2D

signal health_changed(current, max)
signal died

const SPEED = 100.0
const SPEED := 300.0   # samain sama speed lo yang lama

@export var max_health: int = 100
@export var attack_damage: int = 20

# cadangan kalau TileMap nggak ketemu: isi manual lewat Inspector
@export var use_manual_limits: bool = false
@export var manual_limit_left: int = -1200
@export var manual_limit_top: int = -700
@export var manual_limit_right: int = 1200
@export var manual_limit_bottom: int = 700

var health: int
var invincible := false
var attacking := false
var last_direction := "Down"

@onready var animated_sprite_2d: AnimatedSprite2D = $AnimatedSprite2D
@onready var attack_hitbox: Area2D = $AttackHitbox
@onready var attack_shape: CollisionShape2D = $AttackHitbox/CollisionShape2D
@onready var camera: Camera2D = $Camera2D

var last_direction: String = "Down"
var farm_plot_manager: FarmPlotManager

var health: int
var invincible: bool = false
var attacking: bool = false


func _ready() -> void:
	health = max_health
	attack_shape.disabled = true
	# deferred biar tilemap di scene stage udah siap dulu
	_set_camera_limits.call_deferred()

func _set_camera_limits() -> void:
	if use_manual_limits:
		camera.limit_left = manual_limit_left
		camera.limit_top = manual_limit_top
		camera.limit_right = manual_limit_right
		camera.limit_bottom = manual_limit_bottom
		return

	var tilemap = get_tree().get_first_node_in_group("tilemap")
	if tilemap == null:
		push_warning("Camera limit: node group 'tilemap' nggak ketemu")
		return

	var rect: Rect2i = tilemap.get_used_rect()
	var tile_size: Vector2i = tilemap.tile_set.tile_size

	# konversi ke koordinat dunia (jaga-jaga kalau tilemap digeser/di-scale)
	var top_left: Vector2 = tilemap.to_global(Vector2(rect.position * tile_size))
	var bottom_right: Vector2 = tilemap.to_global(Vector2(rect.end * tile_size))

	camera.limit_left = int(top_left.x)
	camera.limit_top = int(top_left.y)
	camera.limit_right = int(bottom_right.x)
	camera.limit_bottom = int(bottom_right.y)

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
	var anim_name := "Attack " + last_direction
	animated_sprite_2d.play(anim_name)

	attack_shape.disabled = false

	await get_tree().physics_frame
	await get_tree().physics_frame

	for body in attack_hitbox.get_overlapping_bodies():
		if body.has_method("take_damage"):
			body.take_damage(attack_damage)

	attack_shape.disabled = true

	await animated_sprite_2d.animation_finished
	# durasi dihitung dari animasi, jadi nggak macet walau Loop lupa dimatiin
	var frames := animated_sprite_2d.sprite_frames
	var duration := frames.get_frame_count(anim_name) / frames.get_animation_speed(anim_name)
	await get_tree().create_timer(duration).timeout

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

	# kedip merah pas kena hit
	animated_sprite_2d.modulate = Color(1, 0.4, 0.4)
	await get_tree().create_timer(0.15).timeout
	animated_sprite_2d.modulate = Color.WHITE

	# sisa waktu kebal
	await get_tree().create_timer(0.85).timeout
	invincible = false
