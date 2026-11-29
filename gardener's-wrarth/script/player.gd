
extends CharacterBody2D

signal health_changed(current, max)
signal died
signal inventory_toggled(is_open: bool)
signal seed_selected(seed_id: String)

const SPEED: float = 200.0
const RESTART_KEYCODE: int = KEY_R
const DEATH_SHRINK_TIME: float = 0.4

const PICKUP_SCENE: PackedScene = preload("res://scene/weapon_pickup.tscn")

@export var max_health: int = 400
@export var attack_damage: int = 20

@export_group("Harvest")
@export var harvest_front_offset: float = 12.0
@export var harvest_reach: float = 28.0
@export var debug_harvest: bool = true

@export_group("Weapons")
@export var default_weapon_data: Dictionary = {
	"damage": 6,
	"fire_rate": 4.0,
	"ammo": 30
}

@export var potato_weapon_data: Dictionary = {
	"damage": 40,
	"durability": 5
}

@export var potato_pickup_sheet: Texture2D

@export var start_with_test_weapon: bool = false
@export var test_weapon_ammo: int = 999

@export_group("Camera")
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

@onready var popcorn_weapon: PopcornWeapon = $PopcornWeapon
@onready var potato_weapon: HotPotatoWeapon = $HotPotatoWeapon

# Kompatibilitas dengan script lama.
var weapon: PopcornWeapon:
	get:
		return popcorn_weapon

var active_weapon: Node2D

var health: int = 0
var invincible: bool = false
var dead: bool = false
var attacking: bool = false
var inventory_open: bool = false

var last_direction: String = "Down"
var selected_seed: String = FarmPlotManager.SEED_CORN

var farm_plot_manager: FarmPlotManager


func _ready() -> void:
	health = max_health

	if attack_shape != null:
		attack_shape.disabled = true

	if healthbar != null:
		healthbar.max_value = max_health
		healthbar.value = health

	_ensure_action("harvest", KEY_F)
	_ensure_action("inventory", KEY_TAB)
	_ensure_action("switch_weapon", KEY_Q)
	_ensure_action("select_corn_seed", KEY_1)
	_ensure_action("select_potato_seed", KEY_2)

	_connect_farm_manager()

	active_weapon = popcorn_weapon
	popcorn_weapon.visible = false
	potato_weapon.visible = false

	if start_with_test_weapon:
		popcorn_weapon.equip({
			"damage": 6,
			"fire_rate": 4.0,
			"ammo": test_weapon_ammo
		})

	if potato_weapon.has_signal("broke"):
		if not potato_weapon.broke.is_connected(_on_potato_weapon_broke):
			potato_weapon.broke.connect(_on_potato_weapon_broke)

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

func _ensure_action(action_name: String, keycode: Key) -> void:
	if not InputMap.has_action(action_name):
		InputMap.add_action(action_name)

		var key_event := InputEventKey.new()
		key_event.physical_keycode = keycode
		InputMap.action_add_event(action_name, key_event)


# =================================
# FARM MANAGER
# =================================

func _connect_farm_manager() -> void:
	var stage: Node = get_tree().current_scene.get_node_or_null("Stage 1")

	if stage is FarmPlotManager:
		farm_plot_manager = stage as FarmPlotManager

		if not farm_plot_manager.plant_harvested.is_connected(_on_plant_harvested):
			farm_plot_manager.plant_harvested.connect(_on_plant_harvested)

		_debug("FarmPlotManager berhasil terhubung.")
	else:
		push_error("FarmPlotManager tidak ditemukan pada Stage 1!")


# =================================
# BENIH
# =================================

func _select_seed(seed_id: String) -> void:
	if selected_seed == seed_id:
		return

	selected_seed = seed_id
	seed_selected.emit(seed_id)
	_debug("Benih dipilih: " + seed_id)


func add_seeds(seed_id: String, amount: int) -> bool:
	if farm_plot_manager == null:
		return false

	farm_plot_manager.add_seeds(seed_id, amount)
	return true


# =================================
# SENJATA
# =================================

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

	push_warning("Senjata tidak dikenal: " + id)
	return false


func _other_weapon() -> Node2D:
	if active_weapon == popcorn_weapon:
		return potato_weapon

	return popcorn_weapon


func _weapon_has_ammo(target: Node2D) -> bool:
	if target == null:
		return false

	return bool(target.call("has_ammo"))


func _use_weapon(new_weapon: Node2D, hide_old: bool = true) -> void:
	if new_weapon == null or active_weapon == new_weapon:
		return

	if hide_old and active_weapon != null:
		if active_weapon.has_method("hide_weapon"):
			active_weapon.call("hide_weapon")
		else:
			active_weapon.visible = false

	active_weapon = new_weapon


func _cycle_weapon() -> void:
	var other: Node2D = _other_weapon()

	if _weapon_has_ammo(other):
		_use_weapon(other)


func _on_potato_weapon_broke() -> void:
	_debug("Hot Potato habis durability.")


func _update_active_weapon(delta: float) -> void:
	if active_weapon == null:
		return

	if not _weapon_has_ammo(active_weapon):
		var other: Node2D = _other_weapon()

		if _weapon_has_ammo(other):
			_use_weapon(other, false)

	if active_weapon != null:
		active_weapon.call(
			"update_weapon",
			delta,
			_facing_vector(),
			Input.is_action_pressed("attack") and not attacking
		)


# =================================
# INVENTORY
# =================================

func _toggle_inventory() -> void:
	inventory_open = not inventory_open

	for node in get_tree().get_nodes_in_group("inventory_ui"):
		if node is CanvasItem:
			node.visible = inventory_open

	inventory_toggled.emit(inventory_open)

	if inventory_open:
		velocity = Vector2.ZERO
		_debug("Inventory dibuka")
	else:
		_debug("Inventory ditutup")


func _close_inventory() -> void:
	if not inventory_open:
		return

	inventory_open = false

	for node in get_tree().get_nodes_in_group("inventory_ui"):
		if node is CanvasItem:
			node.visible = false

	inventory_toggled.emit(false)


# =================================
# CAMERA
# =================================

func _set_camera_limits() -> void:
	if use_manual_limits:
		camera.limit_left = manual_limit_left
		camera.limit_top = manual_limit_top
		camera.limit_right = manual_limit_right
		camera.limit_bottom = manual_limit_bottom
		return

	var tilemap: TileMapLayer = get_tree().get_first_node_in_group("tilemap") as TileMapLayer

	if tilemap == null:
		push_warning("Node group 'tilemap' tidak ditemukan.")
		return

	if tilemap.tile_set == null:
		push_warning("TileSet kamera belum tersedia.")
		return

	var rect: Rect2i = tilemap.get_used_rect()
	var tile_size: Vector2i = tilemap.tile_set.tile_size

	if rect.size == Vector2i.ZERO:
		push_warning("TileMap belum memiliki tile.")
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
# PERGERAKAN
# =================================

func _physics_process(delta: float) -> void:
	if dead:
		velocity = Vector2.ZERO
		move_and_slide()
		return

	if inventory_open:
		velocity = Vector2.ZERO
		move_and_slide()
		return

	var direction: Vector2 = Input.get_vector(
		"ui_left",
		"ui_right",
		"ui_up",
		"ui_down"
	)

	if attacking:
		velocity = Vector2.ZERO
	else:
		velocity = direction * SPEED
		play_animation(direction)

	move_and_slide()

	_update_active_weapon(delta)

	if Input.is_action_just_pressed("interact") and not attacking:
		plant_at_facing()

	if Input.is_action_just_pressed("harvest") and not attacking:
		harvest_at_facing()


# =================================
# INPUT PLAYER
# =================================

func _unhandled_input(event: InputEvent) -> void:
	if dead:
		if event is InputEventKey:
			var key_event: InputEventKey = event as InputEventKey

			if key_event.pressed and not key_event.echo:
				if key_event.keycode == RESTART_KEYCODE or key_event.physical_keycode == RESTART_KEYCODE:
					_restart()
		return

	if event.is_action_pressed("inventory") and not event.is_echo():
		_toggle_inventory()
		get_viewport().set_input_as_handled()
		return

	if inventory_open:
		return

	if event.is_action_pressed("select_corn_seed") and not event.is_echo():
		_select_seed(FarmPlotManager.SEED_CORN)
		return

	if event.is_action_pressed("select_potato_seed") and not event.is_echo():
		_select_seed(FarmPlotManager.SEED_POTATO)
		return

	if event.is_action_pressed("switch_weapon") and not event.is_echo():
		_cycle_weapon()
		return

	if event.is_action_pressed("attack") and not event.is_echo():
		if not attacking and not _weapon_has_ammo(active_weapon) and not _weapon_has_ammo(_other_weapon()):
			_attack()


func _restart() -> void:
	print("Restarting...")
	get_tree().reload_current_scene()


# =================================
# ARAH HADAP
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
# ANIMASI
# =================================

func play_animation(direction: Vector2) -> void:
	if direction == Vector2.ZERO:
		animated_sprite_2d.play("Idle " + last_direction)
		return

	if absf(direction.x) > absf(direction.y):
		last_direction = "Right" if direction.x > 0 else "Left"
	else:
		last_direction = "Down" if direction.y > 0 else "Up"

	animated_sprite_2d.play("Walk " + last_direction)


# =================================
# PERTANIAN
# =================================

func _farm_ready() -> bool:
	if farm_plot_manager == null:
		push_error("FarmPlotManager belum terhubung!")
		return false

	if farm_plot_manager.farm_plot == null:
		push_error("FarmPlot belum tersedia!")
		return false

	if farm_plot_manager.farm_plot.tile_set == null:
		push_error("TileSet FarmPlot belum tersedia!")
		return false

	return true


func _get_target_cell() -> Vector2i:
	var farm_plot: TileMapLayer = farm_plot_manager.farm_plot

	var player_local_position: Vector2 = farm_plot.to_local(global_position)
	var player_cell: Vector2i = farm_plot.local_to_map(player_local_position)

	var direction: Vector2 = _facing_vector()

	var direction_cell: Vector2i = Vector2i(
		int(direction.x),
		int(direction.y)
	)

	return player_cell + direction_cell


func _find_harvest_cell() -> Variant:
	var farm_plot: TileMapLayer = farm_plot_manager.farm_plot

	var probe: Vector2 = global_position + _facing_vector() * harvest_front_offset

	var center_cell: Vector2i = farm_plot.local_to_map(
		farm_plot.to_local(probe)
	)

	var best: Variant = null
	var best_distance: float = harvest_reach

	for dx in range(-2, 3):
		for dy in range(-2, 3):
			var cell: Vector2i = center_cell + Vector2i(dx, dy)

			if not farm_plot_manager.plants_by_cell.has(cell):
				continue

			var plant: Node2D = farm_plot_manager.plants_by_cell[cell] as Node2D

			if not is_instance_valid(plant):
				continue

			var distance: float = plant.global_position.distance_to(probe)

			if distance <= best_distance:
				best_distance = distance
				best = cell

	return best


func plant_at_facing() -> void:
	if not _farm_ready():
		return

	if not farm_plot_manager.has_seed(selected_seed):
		_debug("Tidak memiliki benih: " + selected_seed)
		return

	var farm_plot: TileMapLayer = farm_plot_manager.farm_plot
	var target_cell: Vector2i = _get_target_cell()

	if not farm_plot_manager.is_cell_available(target_cell):
		_debug("Petak tidak tersedia.")
		return

	var target_world_position: Vector2 = farm_plot.to_global(
		farm_plot.map_to_local(target_cell)
	)

	var planted: bool = farm_plot_manager.try_plant_seed(
		selected_seed,
		target_world_position
	)

	if planted:
		_debug("Berhasil menanam: " + selected_seed)


func harvest_at_facing() -> void:
	if not _farm_ready():
		return

	var found: Variant = _find_harvest_cell()

	if found == null:
		_debug("Tidak ada tanaman dalam jangkauan.")
		return

	var target_cell: Vector2i = found

	_debug("Memanen petak: %s" % [target_cell])

	var harvested: String = farm_plot_manager.harvest_plant(target_cell)

	if harvested == "":
		_debug("Panen gagal atau tanaman belum matang.")


func _on_plant_harvested(seed_id: String, world_position: Vector2) -> void:
	_debug("Panen diterima: " + seed_id)

	if seed_id == FarmPlotManager.SEED_POTATO:
		_spawn_potato_pickup(world_position)
	else:
		_spawn_corn_pickup(world_position)


func _spawn_corn_pickup(world_position: Vector2) -> void:
	var pickup: WeaponPickup = PICKUP_SCENE.instantiate() as WeaponPickup

	pickup.weapon_data = default_weapon_data.duplicate(true)
	pickup.global_position = world_position

	get_tree().current_scene.add_child.call_deferred(pickup)

	_debug("Pickup Popping Corn dijatuhkan.")


func _spawn_potato_pickup(world_position: Vector2) -> void:
	var pickup := HotPotatoPickup.new()

	pickup.damage = int(potato_weapon_data.get("damage", 40))
	pickup.durability = int(potato_weapon_data.get("durability", 5))

	if potato_pickup_sheet != null:
		pickup.sprite_sheet = potato_pickup_sheet
	else:
		pickup.sprite_sheet = potato_weapon.sprite_sheet

	pickup.sheet_frames = potato_weapon.sheet_frames
	pickup.global_position = world_position

	get_tree().current_scene.add_child.call_deferred(pickup)

	_debug("Pickup Hot Potato dijatuhkan.")


# =================================
# SERANGAN MELEE
# =================================

func _attack() -> void:
	if dead or inventory_open or attacking:
		return

	attacking = true
	velocity = Vector2.ZERO

	var anim_name: String = "Attack " + last_direction

	if animated_sprite_2d.sprite_frames.has_animation(anim_name):
		animated_sprite_2d.play(anim_name)
	else:
		push_warning("Animasi tidak ditemukan: " + anim_name)

	attack_shape.set_deferred("disabled", false)

	await get_tree().physics_frame
	await get_tree().physics_frame

	if dead:
		attack_shape.set_deferred("disabled", true)
		attacking = false
		return

	for body in attack_hitbox.get_overlapping_bodies():
		if body == self:
			continue

		if body.has_method("take_damage"):
			body.take_damage(attack_damage)

	attack_shape.set_deferred("disabled", true)

	var duration: float = 0.2

	if animated_sprite_2d.sprite_frames.has_animation(anim_name):
		var frames: SpriteFrames = animated_sprite_2d.sprite_frames
		var fps: float = frames.get_animation_speed(anim_name)
		var frame_count: int = frames.get_frame_count(anim_name)

		if fps > 0.0:
			duration = float(frame_count) / (
				fps * animated_sprite_2d.speed_scale
			)

	await get_tree().create_timer(duration).timeout

	attacking = false


# =================================
# HEALTH
# =================================

func take_damage(amount: int) -> void:
	if dead or invincible:
		return

	invincible = true

	health = maxi(health - amount, 0)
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

	var tween: Tween = create_tween()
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
