
extends CharacterBody2D

signal health_changed(current, max)
signal died
signal inventory_toggled(is_open: bool)
signal seed_selected(seed_id: String)

const SPEED: float = 200.0
const RESTART_KEYCODE: int = KEY_R
const DEATH_SHRINK_TIME: float = 0.4
const PICKUP_SCENE := preload("res://scene/weapon_pickup.tscn")

@export var max_health: int = 200
@export var attack_damage: int = 20

## Pengaturan jarak panen
@export var harvest_front_offset: float = 12.0
@export var harvest_reach: float = 28.0

## Data senjata default
@export var default_weapon_data: Dictionary = {
	"damage": 6,
	"fire_rate": 4.0,
	"ammo": 30
}

## Data senjata jagung jika manager pertanian tidak mengirim data sendiri.
@export var default_weapon_data: Dictionary = {"damage": 6, "fire_rate": 4.0, "ammo": 30}

## Senjata yang jatuh saat Hot Potato dipanen (durability = jumlah lemparan).
@export var potato_weapon_data: Dictionary = {"damage": 40, "durability": 5}
## Strip 4 gambar kentang (untuk pickup kentang yang jatuh di tanah).
@export var potato_pickup_sheet: Texture2D

## Tampilkan pesan [HARVEST] di panel Output untuk debugging.
@export var debug_harvest: bool = true

## Pengaturan testing senjata
@export var start_with_test_weapon: bool = false
@export var test_weapon_ammo: int = 999

## Batas kamera manual
@export var use_manual_limits: bool = false
@export var manual_limit_left: int = -1200
@export var manual_limit_top: int = -700
@export var manual_limit_right: int = 1200
@export var manual_limit_bottom: int = 700

@onready var healthbar: TextureProgressBar = $"../HUD/healthbar"
@onready var animated_sprite_2d: AnimatedSprite2D = $AnimatedSprite2D
@onready var attack_hitbox: Area2D = $AttackHitbox
@onready var attack_shape: CollisionShape2D = $AttackHitbox/CollisionShape2D
@onready var camera: Camera2D = $Camera2D
@onready var weapon: PopcornWeapon = $PopcornWeapon

var health: int
var invincible: bool = false
var dead: bool = false
var attacking: bool = false
var inventory_open: bool = false
var last_direction: String = "Down"

# Benih yang sedang dipilih untuk ditanam (tombol 1 = jagung, 2 = kentang)
var selected_seed: String = FarmPlotManager.SEED_CORN

var farm_plot_manager: FarmPlotManager

var _last_harvest_pos: Vector2 = Vector2.ZERO
var _drop_done: bool = false


var _last_harvest_pos: Vector2 = Vector2.ZERO # tempat tanaman terakhir dipanen

@onready var animated_sprite_2d: AnimatedSprite2D = $AnimatedSprite2D
@onready var attack_hitbox: Area2D = $AttackHitbox
@onready var attack_shape: CollisionShape2D = $AttackHitbox/CollisionShape2D
@onready var camera: Camera2D = $Camera2D

# Dua senjata, keduanya anak dari Player. Masing-masing punya durability sendiri.
@onready var popcorn_weapon: PopcornWeapon = $PopcornWeapon     # popcorn_weapon.gd
@onready var potato_weapon: HotPotatoWeapon = $HotPotatoWeapon  # hot_potato_weapon.gd
# Senjata yang sedang dipakai (popcorn atau potato)
var active_weapon: Node2D

# Nama lama "weapon" tetap ada supaya script lama (misalnya weapon_pickup.gd yang memanggil
# body.weapon.equip(...)) tetap jalan. "weapon" SELALU senjata popcorn.
var weapon: PopcornWeapon:
	get:
		return popcorn_weapon


func _process(_delta: float) -> void:
	healthbar.value = health


func _ready() -> void:
	health = max_health

	attack_shape.disabled = true

	if healthbar != null:
		healthbar.max_value = max_health
		healthbar.value = health

	_ensure_harvest_action()
	_ensure_inventory_action()

	_connect_farm_manager()

	if start_with_test_weapon:
		weapon.equip({
			"damage": 6,
			"fire_rate": 4.0,
			"ammo": test_weapon_ammo
		})
	# Mulai dengan popcorn aktif, kentang disembunyikan sampai diambil
	active_weapon = popcorn_weapon
	potato_weapon.visible = false

	_ensure_action("harvest", KEY_F)              # F = panen
	_ensure_action("switch_weapon", KEY_Q)        # Q = ganti senjata
	_ensure_action("select_corn_seed", KEY_1)     # 1 = benih jagung
	_ensure_action("select_potato_seed", KEY_2)   # 2 = benih kentang

	# Hubungkan manager pertanian
	var stage = get_tree().current_scene.get_node_or_null("Stage 1")

	if stage is FarmPlotManager:
		farm_plot_manager = stage as FarmPlotManager
	else:
		push_error("FarmPlotManager tidak ditemukan pada Stage 1!")

	if start_with_test_weapon:
		popcorn_weapon.equip({"damage": 6, "fire_rate": 4.0, "ammo": test_weapon_ammo})

	_set_camera_limits.call_deferred()


func _process(_delta: float) -> void:
	if healthbar != null:
		healthbar.value = health


func _debug(message: String) -> void:
	if debug_harvest:
		print("[HARVEST] ", message)


# =================================
# INPUT MAP
# =================================

func _ensure_harvest_action() -> void:
	if InputMap.has_action("harvest"):
		return

	InputMap.add_action("harvest")

	var key_event := InputEventKey.new()
	key_event.physical_keycode = KEY_F

	InputMap.action_add_event("harvest", key_event)
# Membuat action di Input Map secara otomatis jika belum ada
func _ensure_action(action_name: String, keycode: Key) -> void:
	if InputMap.has_action(action_name):
		return
	InputMap.add_action(action_name)
	var key_event := InputEventKey.new()
	key_event.physical_keycode = keycode
	InputMap.action_add_event(action_name, key_event)


# =================================
# BENIH
# =================================

func _select_seed(seed_id: String) -> void:
	if selected_seed == seed_id:
		return
	selected_seed = seed_id
	seed_selected.emit(seed_id)
	_debug("benih dipilih: " + seed_id)


# Dipanggil oleh pickup benih (SeedPickup). Mengembalikan true jika benih diterima.
func add_seeds(seed_id: String, amount: int) -> bool:
	if farm_plot_manager == null:
		return false
	farm_plot_manager.add_seeds(seed_id, amount)
	return true


# =================================
# SENJATA (POPCORN + HOT POTATO)
# =================================

# Dipanggil oleh pickup senjata. Mengembalikan true jika senjata diterima.
#   id   : "popping_corn" atau "hot_potato"
#   data : {"damage": int, "durability": int, ...}  ("ammo" juga diterima)
func give_weapon(id: String, data: Dictionary) -> bool:
	match id:
		"popping_corn":
			popcorn_weapon.equip(data)
			_use_weapon(popcorn_weapon)
			return true
		"hot_potato":
			potato_weapon.equip(data)
			_use_weapon(potato_weapon)
			return true
	push_warning("give_weapon: id senjata tidak dikenal: " + id)
	return false


func _other_weapon() -> Node2D:
	return potato_weapon if active_weapon == popcorn_weapon else popcorn_weapon


# Ganti senjata yang sedang dipakai.
# hide_old = false dipakai saat senjata pecah, supaya efek pecahnya tetap terlihat.
func _use_weapon(new_weapon: Node2D, hide_old: bool = true) -> void:
	if active_weapon == new_weapon:
		return
	if hide_old and active_weapon != null:
		if active_weapon.has_method("hide_weapon"):
			active_weapon.hide_weapon()
		else:
			active_weapon.visible = false
	active_weapon = new_weapon


# Q: tukar senjata (hanya jika senjata lain masih punya durability)
func _cycle_weapon() -> void:
	var other := _other_weapon()
	if other.has_ammo():
		_use_weapon(other)


func _ensure_inventory_action() -> void:
	if InputMap.has_action("inventory"):
		return

	InputMap.add_action("inventory")

	var key_event := InputEventKey.new()
	key_event.physical_keycode = KEY_TAB

	InputMap.action_add_event("inventory", key_event)


# =================================
# INVENTORY
# =================================

func _toggle_inventory() -> void:
	inventory_open = not inventory_open

	# Cari seluruh node UI inventory.
	# Node panel inventory nantinya akan dimasukkan
	# ke dalam group "inventory_ui".
	for node in get_tree().get_nodes_in_group("inventory_ui"):
		if node is CanvasItem:
			node.visible = inventory_open

	# Beritahu HUD bahwa inventory dibuka atau ditutup.
	inventory_toggled.emit(inventory_open)

	if inventory_open:
		velocity = Vector2.ZERO
		_debug("inventory dibuka")
	else:
		_debug("inventory ditutup")


func _close_inventory() -> void:
	if not inventory_open:
		return

	inventory_open = false

	for node in get_tree().get_nodes_in_group("inventory_ui"):
		if node is CanvasItem:
			node.visible = false

	inventory_toggled.emit(false)


# =================================
# HUBUNGAN FARM MANAGER
# =================================

func _connect_farm_manager() -> void:
	var stage = get_tree().current_scene.get_node_or_null("Stage 1")

	if stage is FarmPlotManager:
		farm_plot_manager = stage as FarmPlotManager

		if farm_plot_manager.has_signal("popping_corn_harvested"):
			farm_plot_manager.popping_corn_harvested.connect(
				_on_corn_harvested
			)
			_debug("signal popping_corn_harvested terhubung")
		else:
			_debug(
				"manager tidak memiliki signal popping_corn_harvested"
			)
	else:
		push_error("FarmPlotManager tidak ditemukan pada Stage 1!")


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
		push_warning(
			"Camera limit: node group 'tilemap' tidak ditemukan."
		)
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

	# Player tidak melakukan aktivitas saat inventory terbuka.
	if inventory_open:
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

	# Senjata jagung menembak otomatis.
	weapon.update_weapon(
		delta,
		_facing_vector(),
		Input.is_action_pressed("attack") and not attacking
	)

	# E = menanam.
	# Senjata yang dipakai pecah/habis -> pindah ke senjata lain yang masih punya durability.
	# (Kalau keduanya habis, tombol attack kembali jadi pukulan melee.)
	if not active_weapon.has_ammo():
		var other := _other_weapon()
		if other.has_ammo():
			_use_weapon(other, false)

	# Senjata aktif menembak/melempar selama tombol attack ditahan
	active_weapon.update_weapon(delta, _facing_vector(), Input.is_action_pressed("attack") and not attacking)

	# E = menanam benih yang dipilih, F = memanen
	if Input.is_action_just_pressed("interact") and not attacking:
		plant_at_facing()

	# F = memanen.
	if Input.is_action_just_pressed("harvest") and not attacking:
		harvest_at_facing()


# =================================
# INPUT PLAYER
# =================================

func _unhandled_input(event: InputEvent) -> void:
	if dead:
		if event is InputEventKey:
			var key_event := event as InputEventKey

			if key_event.pressed and not key_event.echo:
				if key_event.keycode == RESTART_KEYCODE \
				or key_event.physical_keycode == RESTART_KEYCODE:
					_restart()
		return

	# TAB membuka atau menutup inventory.
	if event.is_action_pressed("inventory") and not event.is_echo():
		_toggle_inventory()
		get_viewport().set_input_as_handled()
		return

	# Jangan proses serangan saat inventory terbuka.
	if inventory_open:
		return

	# Dengan amunisi, tombol serang menembakkan jagung.
	# Tanpa amunisi, tombol serang menggunakan serangan jarak dekat.
	if event.is_action_pressed("attack") \
	and not event.is_echo() \
	and not attacking \
	and not weapon.has_ammo():
	# 1 / 2 = pilih benih, Q = ganti senjata
	if event.is_action_pressed("select_corn_seed") and not event.is_echo():
		_select_seed(FarmPlotManager.SEED_CORN)
		return
	if event.is_action_pressed("select_potato_seed") and not event.is_echo():
		_select_seed(FarmPlotManager.SEED_POTATO)
		return
	if event.is_action_pressed("switch_weapon") and not event.is_echo():
		_cycle_weapon()
		return

	# With durability left, the attack button uses the weapon (hold to keep firing).
	# With no weapon left it falls back to the melee swing.
	if event.is_action_pressed("attack") and not event.is_echo() and not attacking \
			and not active_weapon.has_ammo() and not _other_weapon().has_ammo():
		_attack()


func _restart() -> void:
	print("Restarting...")
	get_tree().reload_current_scene()


# =================================
# ARAH HADAP PLAYER
# =================================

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


func _get_target_cell() -> Vector2i:
	var farm_plot = farm_plot_manager.farm_plot
	var facing_direction := _facing_vector()

	var player_local_position: Vector2 = farm_plot.to_local(
		global_position
	)

	var player_cell: Vector2i = farm_plot.local_to_map(
		player_local_position
	)

	var direction_cell := Vector2i(
		int(facing_direction.x),
		int(facing_direction.y)
	)

	return player_cell + direction_cell


func _find_harvest_cell() -> Variant:
	var farm_plot = farm_plot_manager.farm_plot

	var probe: Vector2 = (
		global_position + _facing_vector() * harvest_front_offset
	)

	var center_cell: Vector2i = farm_plot.local_to_map(
		farm_plot.to_local(probe)
	)

	var best: Variant = null
	var best_distance: float = harvest_reach

	for dx in range(-2, 3):
		for dy in range(-2, 3):
			var cell := center_cell + Vector2i(dx, dy)

			if not farm_plot_manager.plants_by_cell.has(cell):
				continue

			var plant_pos: Vector2 = farm_plot.to_global(
				farm_plot.map_to_local(cell)
			)

			var distance := plant_pos.distance_to(probe)

			if distance <= best_distance:
				best_distance = distance
				best = cell

	return best


# E: tanam benih yang dipilih di petak depan player (hanya jika petak kosong dan benih ada)
func plant_at_facing() -> void:
	if not _farm_ready():
		return

	var farm_plot = farm_plot_manager.farm_plot
	var target_cell: Vector2i = _get_target_cell()

	if farm_plot_manager.plants_by_cell.has(target_cell):
		return

	if not farm_plot_manager.has_seed(selected_seed):
		_debug("tidak ada benih '%s' (ambil benih atau tekan 1 untuk jagung)" % selected_seed)
		return

	var target_world_position: Vector2 = farm_plot.to_global(
		farm_plot.map_to_local(target_cell)
	)

	farm_plot_manager.try_plant_popping_corn(
		target_world_position
	)
	farm_plot_manager.try_plant_seed(selected_seed, target_world_position)


func harvest_at_facing() -> void:
	if not _farm_ready():
		return

	var farm_plot = farm_plot_manager.farm_plot
	var found: Variant = _find_harvest_cell()

	if found == null:
		_debug("tidak ada tanaman dalam jangkauan")
		return

	var target_cell: Vector2i = found

	_last_harvest_pos = farm_plot.to_global(
		farm_plot.map_to_local(target_cell)
	)

	_drop_done = false

	_debug("memanen petak %s" % [target_cell])

	farm_plot_manager.harvest_popping_corn(target_cell)

	var removed: bool = not farm_plot_manager.plants_by_cell.has(
		target_cell
	)

	_debug(
		"tanaman terhapus=%s, signal sudah menjatuhkan senjata=%s"
		% [removed, _drop_done]
	)

	if removed and not _drop_done:
		_spawn_weapon_pickup(default_weapon_data)
	elif not removed and not _drop_done:
		_debug("tanaman belum bisa dipanen atau inventory penuh")


func _on_corn_harvested(data = null) -> void:
	_debug("signal popping_corn_harvested diterima: %s" % [data])

	if _drop_done:
		return

	var weapon_data: Dictionary = default_weapon_data

	if data is Dictionary and not data.is_empty():
		weapon_data = data

	_spawn_weapon_pickup(weapon_data)


func _spawn_weapon_pickup(data: Dictionary) -> void:
	_drop_done = true

	var pickup := PICKUP_SCENE.instantiate() as WeaponPickup

	var weapon_data := data.duplicate()

	if not weapon_data.has("ammo"):
	# Simpan posisi tanaman supaya pickup senjata muncul di tempat itu
	_last_harvest_pos = farm_plot.to_global(farm_plot.map_to_local(target_cell))

	_debug("memanen petak %s" % [target_cell])
	var harvested: String = farm_plot_manager.harvest_plant(target_cell)

	if harvested == "":
		_debug("tanaman belum bisa dipanen (kemungkinan belum matang)")
		return

	_spawn_weapon_pickup(harvested)


# Menjatuhkan pickup senjata sesuai jenis tanaman yang dipanen
func _spawn_weapon_pickup(seed_id: String) -> void:
	if seed_id == FarmPlotManager.SEED_POTATO:
		var potato_pickup := HotPotatoPickup.new()
		potato_pickup.damage = int(potato_weapon_data.get("damage", 40))
		potato_pickup.durability = int(potato_weapon_data.get("durability", 5))
		# Use the sheet set on the HotPotatoWeapon node unless one is set here
		potato_pickup.sprite_sheet = potato_pickup_sheet if potato_pickup_sheet != null \
				else potato_weapon.sprite_sheet
		potato_pickup.sheet_frames = potato_weapon.sheet_frames
		potato_pickup.global_position = _last_harvest_pos
		get_tree().current_scene.call_deferred("add_child", potato_pickup)
		_debug("pickup kentang dijatuhkan di %s" % [_last_harvest_pos])
		return

	var pickup := PICKUP_SCENE.instantiate() as WeaponPickup
	var weapon_data := default_weapon_data.duplicate()
	if not weapon_data.has("ammo") and not weapon_data.has("durability"):
		weapon_data["ammo"] = 30

	pickup.weapon_data = weapon_data
	pickup.global_position = _last_harvest_pos

	get_tree().current_scene.call_deferred(
		"add_child",
		pickup
	)

	_debug("pickup senjata dijatuhkan di %s" % [_last_harvest_pos])


# =================================
# SERANGAN PLAYER
# =================================

func _attack() -> void:
	if dead or inventory_open or attacking:
		return

	attacking = true
	velocity = Vector2.ZERO

	var anim_name := "Attack " + last_direction

	if animated_sprite_2d.sprite_frames.has_animation(anim_name):
		animated_sprite_2d.play(anim_name)
	else:
		push_warning("Animasi tidak ditemukan: " + anim_name)

	attack_shape.set_deferred("disabled", false)

	await get_tree().physics_frame
	await get_tree().physics_frame

	if dead:
		attack_shape.set_deferred("disabled", true)
		return

	for body in attack_hitbox.get_overlapping_bodies():
		# Jangan pernah nge-damage diri sendiri
		if body == self:
			continue
		if body.has_method("take_damage"):
			body.take_damage(attack_damage)

	attack_shape.set_deferred("disabled", true)

	if animated_sprite_2d.sprite_frames.has_animation(anim_name):
		var frames = animated_sprite_2d.sprite_frames
		var fps = frames.get_animation_speed(anim_name)
		var frame_count = frames.get_frame_count(anim_name)

		var duration := 0.2

		if fps > 0.0:
			duration = frame_count / (
				fps * animated_sprite_2d.speed_scale
			)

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

	animated_sprite_2d.modulate = Color(1, 0.4, 0.4)

	await get_tree().create_timer(0.15).timeout

	if dead:
		return

	animated_sprite_2d.modulate = Color.WHITE

	await get_tree().create_timer(0.85).timeout

	invincible = false


func _die() -> void:
	dead = true
	attacking = false
	invincible = true

	_close_inventory()

	velocity = Vector2.ZERO

	$CollisionShape2D.set_deferred("disabled", true)
	attack_shape.set_deferred("disabled", true)

	died.emit()

	var tween := create_tween()
	tween.set_parallel(true)

	tween.tween_property(
		animated_sprite_2d,
		"scale",
		Vector2.ZERO,
		DEATH_SHRINK_TIME
	).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)

	tween.tween_property(
		animated_sprite_2d,
		"modulate",
		Color(1, 0.4, 0.4, 0.0),
		DEATH_SHRINK_TIME
	)
