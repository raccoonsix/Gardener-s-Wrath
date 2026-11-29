extends CharacterBody2D

@export var speed: float = 60.0
@export var chase_range: float = 150.0    # jarak mulai ngejar
@export var attack_range: float = 25.0    # jarak mulai nyerang
@export var damage: int = 10
@export var hit_delay: float = 0.3        # detik dari mulai animasi sampai damage kena
@export var attack_cooldown: float = 0.8  # jeda antar serangan
@export var max_health: int = 30

var health: int
var player: Node2D
var facing := "down"
var attacking := false
var can_attack := true
var dead := false

@onready var anim: AnimatedSprite2D = $AnimatedSprite2D
@onready var hitbox: Area2D = $Hitbox

func _ready():
	health = max_health
	player = get_tree().get_first_node_in_group("player")

func _physics_process(_delta):
	if dead:
		return

	# player belum ada / udah mati
	if not is_instance_valid(player):
		velocity = Vector2.ZERO
		anim.play("idle")
		move_and_slide()
		return

	# lagi nyerang: diem di tempat
	if attacking:
		velocity = Vector2.ZERO
		move_and_slide()
		return

	var distance = global_position.distance_to(player.global_position)
	var dir = global_position.direction_to(player.global_position)

	if distance <= attack_range:
		velocity = Vector2.ZERO
		facing = _get_facing(dir)
		if can_attack:
			_attack()
		else:
			anim.play("idle")
	elif distance <= chase_range:
		velocity = dir * speed
		facing = _get_facing(dir)
		anim.play("walk " + facing)
	else:
		velocity = Vector2.ZERO
		anim.play("idle")

	move_and_slide()

func _attack():
	attacking = true
	can_attack = false
	anim.play("attack " + facing)

	await get_tree().create_timer(hit_delay).timeout
	if dead:
		return

	for body in hitbox.get_overlapping_bodies():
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
