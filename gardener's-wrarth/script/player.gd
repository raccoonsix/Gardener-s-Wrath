extends CharacterBody2D

signal health_changed(current, max)
signal died

const SPEED: float = 200.0
const RESTART_KEYCODE: int = KEY_R
const DEATH_SHRINK_TIME: float = 0.4

@export var max_health: int = 200
@export var attack_damage: int = 20

# Batas kamera manual sebagai cadangan
@export var use_manual_limits: bool = false
@export var manual_limit_left: int = -1200
@export var manual_limit_top: int = -700
@export var manual_limit_right: int = 1200
@export var manual_limit_bottom: int = 700
@onready var healthbar: TextureProgressBar = $"../HUD/healthbar"

var health: int
var invincible: bool = false
var dead: bool = false
var attacking: bool = false
var last_direction: String = "Down"

var farm_plot_manager: FarmPlotManager

@onready var animated_sprite_2d: AnimatedSprite2D = $AnimatedSprite2D
@onready var attack_hitbox: Area2D = $AttackHitbox
@onready var attack_shape: CollisionShape2D = $AttackHitbox/CollisionShape2D
@onready var camera: Camera2D = $Camera2D


func _process(_delta: float) -> void:
	healthbar.value = health


func _ready() -> void:
	health = max_health
	attack_shape.disabled = true
	healthbar.max_value = max_health

	# Hitbox serangan: nggak punya layer sendiri, nggak ngenain player (layer 2),
	# tapi ngenain musuh di layer 3 (slime, bat) dan layer 4.
	attack_hitbox.collision_layer = 0
	attack_hitbox.collision_mask = (attack_hitbox.collision_mask & ~2) | 4 | 8

	# Hubungkan manager pertanian
	var stage = get_tree().current_scene.get_node_or_null("Stage 1")

	if stage is FarmPlotManager:
		farm_plot_manager = stage as FarmPlotManager
	else:
		push_error("FarmPlotManager tidak ditemukan pada Stage 1!")

	# Atur batas kamera setelah scene siap
	_set_camera_limits.call_deferred()


# =================================
# BATAS KAMERA
# =================================

func _set_camera_limits() -> void:
	if use_manual_limits:
		camera.limit_left = manual_limit_left
		camera.limit_top = manual_limit_top
		camera.limit_right = manual_limit_right
		camera.limit_bottom = manual_limit_bottom
		return

	var tilemap = get_tree().get_first_node_in_group("tilemap")

	if tilemap == null:
		push_warning("Camera limit: node group 'tilemap' tidak ditemukan.")
		return

	if tilemap.tile_set == null:
		push_warning("Camera limit: TileSet belum tersedia.")
		return

	var rect: Rect2i = tilemap.get_used_rect()
	var tile_size: Vector2i = tilemap.tile_set.tile_size

	if rect.size == Vector2i.ZERO:
		push_warning("Camera limit: TileMap belum memiliki tile.")
		return

	var top_left: Vector2 = tilemap.to_global(
		Vector2(rect.position * tile_size)
	)

	var bottom_right: Vector2 = tilemap.to_global(
		Vector2(rect.end * tile_size)
	)

	camera.limit_left = int(top_left.x)
	camera.limit_top = int(top_left.y)
	camera.limit_right = int(bottom_right.x)
	camera.limit_bottom = int(bottom_right.y)


# =================================
# PERGERAKAN PLAYER
# =================================

func _physics_process(_delta: float) -> void:
	if dead:
		velocity = Vector2.ZERO
		move_and_slide()
		return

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
	if dead:
		if event is InputEventKey:
			var key_event := event as InputEventKey
			if key_event.pressed and not key_event.echo \
					and (key_event.keycode == RESTART_KEYCODE \
					or key_event.physical_keycode == RESTART_KEYCODE):
				_restart()
		return

	if event.is_action_pressed("attack") and not event.is_echo() and not attacking:
		_attack()


func _restart() -> void:
	print("Restarting...")
	get_tree().reload_current_scene()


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

	if farm_plot_manager.farm_plot == null:
		push_error("FarmPlot belum tersedia pada Player!")
		return

	var farm_plot = farm_plot_manager.farm_plot

	if farm_plot.tile_set == null:
		push_error("TileSet FarmPlot belum tersedia!")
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

	# Ubah posisi Player ke koordinat lokal FarmPlot
	var player_local_position: Vector2 = farm_plot.to_local(global_position)

	# Cari petak tempat Player berdiri
	var player_cell: Vector2i = farm_plot.local_to_map(player_local_position)

	# Tentukan petak tepat di depan Player
	var direction_cell := Vector2i(
		int(facing_direction.x),
		int(facing_direction.y)
	)

	var target_cell: Vector2i = player_cell + direction_cell

	# Panen jika sudah ada tanaman
	if farm_plot_manager.plants_by_cell.has(target_cell):
		farm_plot_manager.harvest_popping_corn(target_cell)
	else:
		# Tanam pada petak tujuan
		var target_world_position: Vector2 = farm_plot.to_global(
			farm_plot.map_to_local(target_cell)
		)
		farm_plot_manager.try_plant_popping_corn(target_world_position)


# =================================
# SERANGAN PLAYER
# =================================

func _attack() -> void:
	attacking = true
	velocity = Vector2.ZERO

	var anim_name := "Attack " + last_direction

	if animated_sprite_2d.sprite_frames.has_animation(anim_name):
		animated_sprite_2d.play(anim_name)
	else:
		push_warning("Animasi tidak ditemukan: " + anim_name)

	# Aktifkan hitbox
	attack_shape.set_deferred("disabled", false)

	await get_tree().physics_frame
	await get_tree().physics_frame

	# Periksa musuh yang terkena serangan
	for body in attack_hitbox.get_overlapping_bodies():
		# Jangan pernah nge-damage diri sendiri
		if body == self:
			continue
		if body.has_method("take_damage"):
			body.take_damage(attack_damage)

	# Nonaktifkan hitbox
	attack_shape.set_deferred("disabled", true)

	# Tunggu sesuai durasi animasi
	if animated_sprite_2d.sprite_frames.has_animation(anim_name):
		var frames = animated_sprite_2d.sprite_frames
		var fps = frames.get_animation_speed(anim_name)
		var frame_count = frames.get_frame_count(anim_name)

		var duration := 0.2

		if fps > 0.0:
			duration = frame_count / (fps * animated_sprite_2d.speed_scale)

		await get_tree().create_timer(duration).timeout
	else:
		await get_tree().create_timer(0.2).timeout

	attacking = false


# =================================
# HEALTH PLAYER
# =================================

func take_damage(amount: int) -> void:
	if dead or invincible:
		return

	invincible = true

	health = max(health - amount, 0)
	health_changed.emit(health, max_health)

	print("Player terkena damage! HP tersisa: ", health)

	if health <= 0:
		_die()
		return

	# Efek visual ketika terkena serangan
	animated_sprite_2d.modulate = Color(1, 0.4, 0.4)
	await get_tree().create_timer(0.15).timeout

	animated_sprite_2d.modulate = Color.WHITE

	# Masa kebal total sekitar 1 detik
	await get_tree().create_timer(0.85).timeout

	invincible = false


func _die() -> void:
	dead = true
	attacking = false
	invincible = true
	velocity = Vector2.ZERO

	# Matikan collision supaya player yang sudah mati tidak nabrak / nyerang
	$CollisionShape2D.set_deferred("disabled", true)
	attack_shape.set_deferred("disabled", true)

	died.emit()

	# Belum ada animasi mati, jadi player menyusut sampai hilang
	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(
		animated_sprite_2d, "scale", Vector2.ZERO, DEATH_SHRINK_TIME
	).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tween.tween_property(
		animated_sprite_2d, "modulate", Color(1, 0.4, 0.4, 0.0), DEATH_SHRINK_TIME
	)
