extends CharacterBody2D

signal health_changed(current, max)
signal died

const SPEED: float = 200.0
const RESTART_KEYCODE: int = KEY_R
const DEATH_SHRINK_TIME: float = 0.4
const PICKUP_SCENE := preload("res://scene/weapon_pickup.tscn")

@export var max_health: int = 200
@export var attack_damage: int = 20

## Panen: titik cek berada sejauh harvest_front_offset di depan player,
## tanaman terdekat dalam radius harvest_reach akan dipanen.
@export var harvest_front_offset: float = 12.0
@export var harvest_reach: float = 28.0

## Data senjata default jika manager pertanian tidak mengirim data sendiri.
@export var default_weapon_data: Dictionary = {"damage": 6, "fire_rate": 4.0, "ammo": 30}

## Tampilkan pesan [HARVEST] di panel Output untuk debugging.
@export var debug_harvest: bool = true

## TESTING: start with the popcorn weapon already equipped.
## Keep this OFF so the weapon only comes from planting, harvesting and picking up.
@export var start_with_test_weapon: bool = false
@export var test_weapon_ammo: int = 999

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
var _last_harvest_pos: Vector2 = Vector2.ZERO # tempat tanaman terakhir dipanen
var _drop_done: bool = false # mencegah pickup muncul dua kali dalam satu panen

@onready var animated_sprite_2d: AnimatedSprite2D = $AnimatedSprite2D
@onready var attack_hitbox: Area2D = $AttackHitbox
@onready var attack_shape: CollisionShape2D = $AttackHitbox/CollisionShape2D
@onready var camera: Camera2D = $Camera2D
@onready var weapon: PopcornWeapon = $PopcornWeapon # Node2D child with popcorn_weapon.gd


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
		# Jika manager mengirim signal panen, pickup juga bisa muncul lewat signal ini
		if farm_plot_manager.has_signal("popping_corn_harvested"):
			farm_plot_manager.popping_corn_harvested.connect(_on_corn_harvested)
			_debug("signal popping_corn_harvested terhubung")
		else:
			_debug("manager TIDAK punya signal popping_corn_harvested (pickup dijatuhkan lewat cek tanaman)")
	else:
		push_error("FarmPlotManager tidak ditemukan pada Stage 1!")

	if start_with_test_weapon:
		weapon.equip({"damage": 6, "fire_rate": 4.0, "ammo": test_weapon_ammo})

	# Atur batas kamera setelah scene siap
	_set_camera_limits.call_deferred()


func _debug(message: String) -> void:
	if debug_harvest:
		print("[HARVEST] ", message)


# Membuat action "harvest" (tombol F) otomatis jika belum ada di Input Map
func _ensure_harvest_action() -> void:
	if InputMap.has_action("harvest"):
		return
	InputMap.add_action("harvest")
	var key_event := InputEventKey.new()
	key_event.physical_keycode = KEY_F
	InputMap.action_add_event("harvest", key_event)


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

func _physics_process(delta: float) -> void:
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

	# Senjata jagung menembak otomatis lurus ke arah hadap player
	weapon.update_weapon(delta, _facing_vector(), Input.is_action_pressed("attack") and not attacking)

	# E = menanam, F = memanen
	if Input.is_action_just_pressed("interact") and not attacking:
		plant_at_facing()

	if Input.is_action_just_pressed("harvest") and not attacking:
		harvest_at_facing()


func _unhandled_input(event: InputEvent) -> void:
	if dead:
		if event is InputEventKey:
			var key_event := event as InputEventKey
			if key_event.pressed and not key_event.echo \
					and (key_event.keycode == RESTART_KEYCODE \
					or key_event.physical_keycode == RESTART_KEYCODE):
				_restart()
		return

	# With ammo, the attack button shoots popcorn (hold to keep firing).
	# Without ammo it falls back to the melee swing.
	if event.is_action_pressed("attack") and not event.is_echo() and not attacking \
			and not weapon.has_ammo():
		_attack()


func _restart() -> void:
	print("Restarting...")
	get_tree().reload_current_scene()


# Arah hadap player sebagai Vector2 (dipakai senjata & pertanian)
func _facing_vector() -> Vector2:
	match last_direction:
		"Up":
			return Vector2.UP
		"Down":
			return Vector2.DOWN
		"Left":
			return Vector2.LEFT
		_:
			return Vector2.RIGHT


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

# Memastikan manager pertanian dan FarmPlot siap dipakai
func _farm_ready() -> bool:
	if farm_plot_manager == null:
		push_error("FarmPlotManager belum terhubung!")
		return false

	if farm_plot_manager.farm_plot == null:
		push_error("FarmPlot belum tersedia pada Player!")
		return false

	if farm_plot_manager.farm_plot.tile_set == null:
		push_error("TileSet FarmPlot belum tersedia!")
		return false

	return true


# Petak tepat di depan Player (koordinat grid FarmPlot), dipakai untuk menanam
func _get_target_cell() -> Vector2i:
	var farm_plot = farm_plot_manager.farm_plot
	var facing_direction := _facing_vector()

	# Ubah posisi Player ke koordinat lokal FarmPlot
	var player_local_position: Vector2 = farm_plot.to_local(global_position)

	# Cari petak tempat Player berdiri
	var player_cell: Vector2i = farm_plot.local_to_map(player_local_position)

	# Tentukan petak tepat di depan Player
	var direction_cell := Vector2i(
		int(facing_direction.x),
		int(facing_direction.y)
	)

	return player_cell + direction_cell


# Mencari tanaman terdekat dari titik di depan player.
# Mengembalikan petak tanaman (Vector2i) atau null jika tidak ada yang dalam jangkauan.
func _find_harvest_cell() -> Variant:
	var farm_plot = farm_plot_manager.farm_plot
	var probe: Vector2 = global_position + _facing_vector() * harvest_front_offset
	var center_cell: Vector2i = farm_plot.local_to_map(farm_plot.to_local(probe))

	var best: Variant = null
	var best_distance: float = harvest_reach

	# Periksa petak di sekitar titik cek, bukan hanya satu petak
	for dx in range(-2, 3):
		for dy in range(-2, 3):
			var cell := center_cell + Vector2i(dx, dy)
			if not farm_plot_manager.plants_by_cell.has(cell):
				continue
			var plant_pos: Vector2 = farm_plot.to_global(farm_plot.map_to_local(cell))
			var distance := plant_pos.distance_to(probe)
			if distance <= best_distance:
				best_distance = distance
				best = cell

	return best


# E: tanam di petak depan player (hanya jika petak masih kosong)
func plant_at_facing() -> void:
	if not _farm_ready():
		return

	var farm_plot = farm_plot_manager.farm_plot
	var target_cell: Vector2i = _get_target_cell()

	# Sudah ada tanaman di sana: tidak menanam lagi (panen pakai F)
	if farm_plot_manager.plants_by_cell.has(target_cell):
		return

	var target_world_position: Vector2 = farm_plot.to_global(
		farm_plot.map_to_local(target_cell)
	)
	farm_plot_manager.try_plant_popping_corn(target_world_position)


# F: panen tanaman terdekat di depan player (senjata jatuh sebagai pickup)
func harvest_at_facing() -> void:
	if not _farm_ready():
		return

	var farm_plot = farm_plot_manager.farm_plot
	var found: Variant = _find_harvest_cell()

	# Tidak ada tanaman dalam jangkauan: tidak ada yang dipanen
	if found == null:
		_debug("tidak ada tanaman dalam jangkauan (coba naikkan Harvest Reach)")
		return

	var target_cell: Vector2i = found

	# Simpan posisi tanaman supaya pickup senjata muncul di tempat itu
	_last_harvest_pos = farm_plot.to_global(farm_plot.map_to_local(target_cell))
	_drop_done = false

	_debug("memanen petak %s" % [target_cell])
	farm_plot_manager.harvest_popping_corn(target_cell)

	# Tanaman hilang dari manager = panen berhasil (tanaman belum matang tetap ada).
	var removed: bool = not farm_plot_manager.plants_by_cell.has(target_cell)
	_debug("tanaman terhapus=%s, signal sudah menjatuhkan senjata=%s" % [removed, _drop_done])

	if removed and not _drop_done:
		_spawn_weapon_pickup(default_weapon_data)
	elif not removed and not _drop_done:
		_debug("tanaman belum bisa dipanen (kemungkinan belum matang)")


# Dipanggil jika manager pertanian mengirim signal panen
func _on_corn_harvested(data = null) -> void:
	_debug("signal popping_corn_harvested diterima: %s" % [data])
	if _drop_done:
		return
	var weapon_data: Dictionary = default_weapon_data
	if data is Dictionary and not (data as Dictionary).is_empty():
		weapon_data = data
	_spawn_weapon_pickup(weapon_data)


# Menjatuhkan pickup senjata jagung di tempat tanaman dipanen
func _spawn_weapon_pickup(data: Dictionary) -> void:
	_drop_done = true
	var pickup := PICKUP_SCENE.instantiate() as WeaponPickup
	var weapon_data := data.duplicate()
	if not weapon_data.has("ammo"):
		weapon_data["ammo"] = 30
	pickup.weapon_data = weapon_data
	pickup.global_position = _last_harvest_pos
	get_tree().current_scene.call_deferred("add_child", pickup)
	_debug("pickup senjata dijatuhkan di %s" % [_last_harvest_pos])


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

	if dead:
		return # sudah mati saat efek berjalan, jangan timpa animasi mati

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
