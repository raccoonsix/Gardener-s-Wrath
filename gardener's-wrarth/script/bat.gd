extends CharacterBody2D

# ---------- stat ----------
@export var max_health: int = 20
@export var damage: int = 10
@export var speed: float = 70.0

# ---------- jarak ----------
@export var chase_range: float = 300.0     # mulai ngejar
@export var lose_range: float = 600.0      # nyerah kalau player sejauh ini
@export var attack_range: float = 40.0     # mulai nyerang

# ---------- serangan ----------
@export var hit_delay: float = 0.3         # detik dari mulai animasi sampai damage kena
@export var attack_duration: float = 0.6   # total lama bat "nyerang" (lunge)
@export var attack_cooldown: float = 1.0
@export var lunge_speed: float = 120.0     # 0 = nggak maju pas nyerang

# ---------- wander ----------
@export var wander_speed: float = 40.0
@export var wander_radius: float = 140.0
@export var wander_time_min: float = 0.8
@export var wander_time_max: float = 2.0
@export var pause_time_min: float = 0.3
@export var pause_time_max: float = 1.0

# ---------- debug ----------
@export var debug_log: bool = true         # matiin kalau udah beres

var health: int
var player: Node2D
var facing := "Down"          # Down / Left / Right / Up
var aggro := false
var attacking := false
var can_attack := true
var dead := false

var home_pos: Vector2
var wander_dir := Vector2.ZERO
var wander_timer := 0.0
var wandering := false
var lunge_velocity := Vector2.ZERO

var _find_player_timer := 0.0
var _debug_timer := 0.0

@onready var anim: AnimatedSprite2D = $AnimatedSprite2D
@onready var body_shape: CollisionShape2D = get_node_or_null("CollisionShape2D")


func _ready() -> void:
	add_to_group("enemy")
	health = max_health
	home_pos = _center()
	player = _find_player()

	# Collision diatur dari script:
	# layer 3 (sama kayak slime, jadi kena serangan player),
	# mask 2 (cuma player), jadi bat terbang menembus tembok dan objek.
	collision_layer = 4
	collision_mask = 2
	_setup_hurtbox()

	# Attack dan Dead nggak boleh looping, biar nggak pernah stuck
	for n in anim.sprite_frames.get_animation_names():
		if n.begins_with("Attack") or n == "Dead":
			anim.sprite_frames.set_animation_loop(n, false)

	if debug_log:
		_debug_setup()


func _physics_process(delta: float) -> void:
	if dead:
		return

	# lagi nyerang: cuma lunge
	if attacking:
		velocity = lunge_velocity
		move_and_slide()
		return

	# player belum ketemu / hilang: coba cari lagi tiap 1 detik
	if not is_instance_valid(player):
		_find_player_timer -= delta
		if _find_player_timer <= 0.0:
			_find_player_timer = 1.0
			player = _find_player()

	if is_instance_valid(player):
		var target := _target_position()
		var dist := _center().distance_to(target)
		var dir := _center().direction_to(target)

		if dist <= chase_range:
			aggro = true
		elif dist > lose_range:
			aggro = false

		_debug_tick(delta, dist)

		if aggro:
			wandering = false
			wander_timer = 0.0
			facing = _facing_from(dir)

			# dianggap "dekat" kalau masuk attack_range ATAU bat lagi nempel/nabrak player
			# (bat nabrak body player, jadi jaraknya bisa nggak pernah <= attack_range)
			var in_range := dist <= attack_range or _touching_player()

			if in_range:
				velocity = Vector2.ZERO
				if can_attack:
					_attack(dir)
				else:
					_play("Walk " + facing)
			else:
				velocity = dir * speed
				_play("Walk " + facing)
		else:
			_wander(delta)
	else:
		_wander(delta)

	move_and_slide()

	if wandering and get_slide_collision_count() > 0:
		wander_timer = 0.0


# ---------- wander ----------

func _wander(delta: float) -> void:
	wander_timer -= delta

	if wander_timer <= 0.0:
		if wandering:
			wandering = false
			wander_dir = Vector2.ZERO
			wander_timer = randf_range(pause_time_min, pause_time_max)
		else:
			wandering = true
			wander_dir = Vector2.from_angle(randf() * TAU)
			wander_timer = randf_range(wander_time_min, wander_time_max)

	if _center().distance_to(home_pos) > wander_radius:
		wander_dir = _center().direction_to(home_pos)
		wandering = true
		wander_timer = 1.0

	velocity = wander_dir * wander_speed

	if wander_dir != Vector2.ZERO:
		facing = _facing_from(wander_dir)
	_play("Walk " + facing)


# ---------- serang ----------

func _attack(dir: Vector2) -> void:
	attacking = true
	can_attack = false
	lunge_velocity = dir * lunge_speed
	_play("Attack " + facing)

	if debug_log:
		print("[BAT] ATTACK ", facing)

	await get_tree().create_timer(hit_delay).timeout
	if dead:
		return

	# damage ke player dicek lewat jarak (atau lagi nempel player)
	if is_instance_valid(player) and player.has_method("take_damage"):
		var close_enough := _center().distance_to(_target_position()) <= attack_range + 10.0
		if close_enough or _touching_player():
			player.take_damage(damage)

	await get_tree().create_timer(maxf(attack_duration - hit_delay, 0.0)).timeout
	if dead:
		return

	lunge_velocity = Vector2.ZERO
	attacking = false

	await get_tree().create_timer(attack_cooldown).timeout
	if dead:
		return
	can_attack = true


# ---------- damage & mati ----------

func take_damage(amount: int) -> void:
	if dead:
		return

	if debug_log:
		print("[BAT] kena hit! amount=", amount, " hp sebelum=", health)

	health -= amount
	aggro = true   # kena pukul langsung ngamuk

	# kalau player belum ketemu, coba cari sekarang
	if not is_instance_valid(player):
		player = _find_player()

	anim.modulate = Color(1, 0.4, 0.4)
	await get_tree().create_timer(0.1).timeout
	if not dead:
		anim.modulate = Color.WHITE

	if health <= 0 and not dead:
		_die()


func _die() -> void:
	dead = true
	attacking = false
	velocity = Vector2.ZERO
	anim.modulate = Color.WHITE

	# matiin semua collision biar nggak ngeblok
	for child in get_children():
		if child is CollisionShape2D:
			child.set_deferred("disabled", true)
		elif child is Area2D:
			child.set_deferred("monitoring", false)
			child.set_deferred("monitorable", false)

	if anim.sprite_frames.has_animation("Dead"):
		anim.play("Dead")
		await anim.animation_finished
	else:
		var tween := create_tween()
		tween.tween_property(anim, "modulate:a", 0.0, 0.4)
		await tween.finished
	queue_free()


# ---------- helper ----------

func _play(anim_name: String) -> void:
	if anim.sprite_frames.has_animation(anim_name):
		if anim.animation != anim_name or not anim.is_playing():
			anim.play(anim_name)


func _facing_from(dir: Vector2) -> String:
	if abs(dir.x) > abs(dir.y):
		return "Right" if dir.x > 0 else "Left"
	return "Down" if dir.y > 0 else "Up"


# titik tengah badan bat (tahan kalau sprite/collision ke-offset dari titik asal node)
func _center() -> Vector2:
	if body_shape:
		return body_shape.global_position
	return global_position


# titik tubuh player, bukan posisi node-nya
func _target_position() -> Vector2:
	if not is_instance_valid(player):
		return global_position
	if player.has_node("CollisionShape2D"):
		var shape := player.get_node("CollisionShape2D") as CollisionShape2D
		return shape.global_position
	return player.global_position


# cari player: pertama lewat group "player", fallback cari node bernama "Player"
func _find_player() -> Node2D:
	var p := get_tree().get_first_node_in_group("player") as Node2D
	if p == null:
		var scene := get_tree().current_scene
		if scene:
			p = scene.find_child("Player", true, false) as Node2D
	return p


# true kalau di frame terakhir bat nabrak body player
func _touching_player() -> bool:
	if not is_instance_valid(player):
		return false
	for i in get_slide_collision_count():
		if get_slide_collision(i).get_collider() == player:
			return true
	return false


# ---------- hurtbox ----------
# Area2D tambahan supaya bat juga kedeteksi hitbox player yang pakai area_entered.
# Kalau scene bat udah punya Area2D sendiri, bagian ini dilewat.

const HURTBOX_SRC := "extends Area2D\nfunc take_damage(amount: int) -> void:\n\tvar p := get_parent()\n\tif p and p.has_method(\"take_damage\"):\n\t\tp.take_damage(amount)\n"

func _setup_hurtbox() -> void:
	for c in get_children():
		if c is Area2D:
			if debug_log:
				print("[BAT] Area2D bawaan scene dipakai, hurtbox otomatis dilewat: ", c.name)
			return

	var hurtbox := Area2D.new()
	hurtbox.name = "Hurtbox"
	hurtbox.collision_layer = 4
	hurtbox.collision_mask = 0
	hurtbox.add_to_group("enemy")

	# teruskan take_damage dari Area2D ke bat, jaga-jaga player manggilnya lewat area
	var gs := GDScript.new()
	gs.source_code = HURTBOX_SRC
	if gs.reload() == OK:
		hurtbox.set_script(gs)

	if body_shape and body_shape.shape:
		var cs := CollisionShape2D.new()
		cs.shape = body_shape.shape
		cs.position = body_shape.position
		hurtbox.add_child(cs)

	add_child(hurtbox)


# ---------- debug ----------

func _debug_setup() -> void:
	print("[BAT] player ketemu: ", player)
	if player == null:
		push_warning("[BAT] player NULL -> bat nggak bakal ngejar/nyerang. Masukin node player ke group 'player'.")
	if body_shape == null:
		push_warning("[BAT] CollisionShape2D nggak ketemu (namanya harus persis 'CollisionShape2D').")
	elif body_shape.shape == null:
		push_warning("[BAT] CollisionShape2D nggak punya shape.")
	elif body_shape.disabled:
		push_warning("[BAT] CollisionShape2D lagi disabled.")
	print("[BAT] layer=", collision_layer, " mask=", collision_mask)


func _debug_tick(delta: float, dist: float) -> void:
	if not debug_log or not aggro:
		return
	_debug_timer -= delta
	if _debug_timer > 0.0:
		return
	_debug_timer = 0.5
	print("[BAT] dist=", snappedf(dist, 0.1), " can_attack=", can_attack, " touching=", _touching_player())
