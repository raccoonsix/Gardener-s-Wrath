extends CharacterBody2D

@export var speed: float = 60.0
@export var chase_range: float = 150.0    # jarak mulai ngejar
@export var attack_range: float = 80.0    # jarak mulai nyerang
@export var damage: int = 20
@export var hit_delay: float = 0.3        # detik dari mulai animasi sampai damage kena
@export var attack_cooldown: float = 0.8  # jeda antar serangan
@export var max_health: int = 30

# wander (jalan-jalan santai)
@export var wander_speed: float = 30.0
@export var wander_radius: float = 120.0   # batas jauh dari titik awal
@export var wander_time_min: float = 1.0   # lama jalan (detik)
@export var wander_time_max: float = 2.5
@export var idle_time_min: float = 1.0     # lama diem (detik)
@export var idle_time_max: float = 3.0

var health: int
var player: Node2D
var facing := "down"
var attacking := false
var can_attack := true
var dead := false

var home_pos: Vector2
var wander_dir := Vector2.ZERO
var wander_timer := 0.0
var wandering := false

@onready var anim: AnimatedSprite2D = $AnimatedSprite2D
@onready var hitbox: Area2D = $Hitbox

func _ready():
	add_to_group("enemy")
	health = max_health
	home_pos = global_position
	player = get_tree().get_first_node_in_group("player")

func _physics_process(delta):
	if dead:
		return

	# lagi nyerang: diem di tempat
	if attacking:
		velocity = Vector2.ZERO
		move_and_slide()
		return

	# player belum ada / udah mati -> jalan-jalan aja
	if not is_instance_valid(player):
		_wander(delta)
		move_and_slide()
		_check_wall_bump()
		return

	var distance = global_position.distance_to(_target_position())
	var dir = global_position.direction_to(_target_position())

	if distance <= attack_range:
		velocity = Vector2.ZERO
		facing = _get_facing(dir)
		if can_attack:
			_attack()
		else:
			anim.play("idle")
	elif distance <= chase_range:
		# lagi ngejar, reset state wander
		wandering = false
		wander_timer = 0.0
		velocity = dir * speed
		facing = _get_facing(dir)
		anim.play("walk " + facing)
	else:
		_wander(delta)

	move_and_slide()
	_check_wall_bump()

func _wander(delta: float) -> void:
	wander_timer -= delta

	if wander_timer <= 0.0:
		if wandering:
			# selesai jalan -> diem
			wandering = false
			wander_dir = Vector2.ZERO
			wander_timer = randf_range(idle_time_min, idle_time_max)
		else:
			# selesai diem -> jalan ke arah acak
			wandering = true
			wander_dir = Vector2.from_angle(randf() * TAU)
			wander_timer = randf_range(wander_time_min, wander_time_max)

	# kalau kejauhan dari titik awal, balik ke home
	if global_position.distance_to(home_pos) > wander_radius:
		wander_dir = global_position.direction_to(home_pos)
		wandering = true
		wander_timer = 1.0

	velocity = wander_dir * wander_speed

	if wander_dir != Vector2.ZERO:
		facing = _get_facing(wander_dir)
		anim.play("walk " + facing)
	else:
		anim.play("idle")

func _check_wall_bump() -> void:
	# kalau nabrak sesuatu pas wander, paksa ganti arah
	if wandering and get_slide_collision_count() > 0:
		wander_timer = 0.0

func _attack():
	attacking = true
	can_attack = false
	anim.play("attack " + facing)

	await get_tree().create_timer(hit_delay).timeout
	if dead:
		return

	# Player dicek langsung lewat jarak supaya hit-nya selalu kena,
	# hitbox Area2D bisa gagal karena posisi asli player tidak sama
	# dengan pusat badannya.
	if is_instance_valid(player) and player.has_method("take_damage"):
		if global_position.distance_to(_target_position()) <= attack_range:
			player.take_damage(damage)

	for body in hitbox.get_overlapping_bodies():
		if body == player:
			continue
		if body.has_method("take_damage"):
			body.take_damage(damage)

	if anim.is_playing() and anim.animation.begins_with("attack"):
		await anim.animation_finished
		if dead:
			return

	attacking = false

	await get_tree().create_timer(attack_cooldown).timeout
	if dead:
		return
	can_attack = true

func take_damage(amount: int):
	if dead:
		return
	health -= amount

	# kedip merah sebentar
	anim.modulate = Color(1, 0.4, 0.4)
	await get_tree().create_timer(0.1).timeout
	if not dead:
		anim.modulate = Color.WHITE

	if health <= 0 and not dead:
		_die()

func _die():
	dead = true
	attacking = false
	velocity = Vector2.ZERO
	anim.modulate = Color.WHITE

	# matiin collision biar nggak ngeblok / ngasih damage lagi
	$CollisionShape2D.set_deferred("disabled", true)
	$Hitbox/CollisionShape2D.set_deferred("disabled", true)

	anim.play("Dead")   # samain persis sama nama animasi di SpriteFrames
	await anim.animation_finished
	queue_free()

func _get_facing(dir: Vector2) -> String:
	if abs(dir.x) > abs(dir.y):
		return "right" if dir.x > 0 else "left"
	return "down" if dir.y > 0 else "up"


# Titik tubuh player, bukan posisi node-nya (node player di-offset ke kaki).
func _target_position() -> Vector2:
	if is_instance_valid(player) and player.has_node("CollisionShape2D"):
		var shape := player.get_node("CollisionShape2D") as CollisionShape2D
		return shape.global_position
	return player.global_position
