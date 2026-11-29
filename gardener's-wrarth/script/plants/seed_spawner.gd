class_name SeedSpawner
extends Node2D
## Randomly drops seeds on the ground over time. The player has to walk up to them to collect them.
##
## Setup: add a Node2D named "SeedSpawner" as a child of Main (a sibling of Player and Stage 1),
## attach this script. That is all. Optional: fill "Seed Textures" in the Inspector.
##
## The spawn area is taken from the TileMap in group "tilemap" (same one the camera limits use).
## If there is no such TileMap, or Use Manual Area is on, Manual Area is used instead.

@export_group("What spawns")
## seed_id -> weight. A higher weight means that seed appears more often.
@export var seed_weights: Dictionary = {"popping_corn": 5, "hot_potato": 3, "volt_berry": 1}
## seed_id -> Texture2D (optional art for each seed on the ground)
@export var seed_textures: Dictionary = {}
@export var amount_per_pickup: int = 1

@export_group("Timing")
@export var spawn_interval: float = 6.0     # seconds between spawns
@export var interval_jitter: float = 2.0    # +/- random seconds so it is not a fixed beat
@export var max_alive: int = 5              # never more than this many seeds lying around
@export var initial_count: int = 3          # seeds placed right at the start
@export var lifetime: float = 25.0          # seconds before an uncollected seed vanishes (0 = never)

@export_group("Where")
@export var min_player_distance: float = 80.0  # never spawns right on top of the player
@export var max_player_distance: float = 0.0   # 0 = anywhere in the area
@export var min_seed_spacing: float = 28.0     # seeds do not stack on each other
@export var edge_margin: float = 24.0          # keep away from the map border
@export var use_manual_area: bool = false
@export var manual_area: Rect2 = Rect2(-400, -300, 800, 600)
## Optional: physics layer(s) of walls/water/etc. Seeds will not spawn inside these. 0 = no check.
@export_flags_2d_physics var blocked_mask: int = 0
@export var player_path: NodePath

var _player: Node2D
var _timer: Timer
var _active: bool = true
var _alive: Array[SeedPickup] = []


func _ready() -> void:
	if not player_path.is_empty():
		_player = get_node_or_null(player_path) as Node2D
	if _player == null:
		_player = get_node_or_null("../Player") as Node2D
	if _player == null:
		push_warning("SeedSpawner: Player not found. Set Player Path in the Inspector.")
	elif _player.has_signal("died"):
		_player.connect("died", _on_player_died)

	_timer = Timer.new()
	_timer.one_shot = true
	_timer.timeout.connect(_on_timer)
	add_child(_timer)

	# Wait one frame so the TileMap and Player are ready
	_start.call_deferred()


func _start() -> void:
	for i in initial_count:
		spawn_now()
	_schedule_next()


func _schedule_next() -> void:
	if not _active:
		return
	_timer.start(maxf(0.5, spawn_interval + randf_range(-interval_jitter, interval_jitter)))


func _on_timer() -> void:
	spawn_now()
	_schedule_next()


func _on_player_died() -> void:
	_active = false
	_timer.stop()


## Stop / resume spawning (for example between waves or in the merchant screen).
func set_spawning(enabled: bool) -> void:
	_active = enabled
	if enabled:
		_schedule_next()
	else:
		_timer.stop()


## Remove every seed that is lying on the ground.
func clear_seeds() -> void:
	for s in _alive:
		if is_instance_valid(s):
			s.queue_free()
	_alive.clear()


## Spawn one seed now (also usable from other scripts). Returns the pickup, or null if it could not.
func spawn_now() -> SeedPickup:
	_alive = _alive.filter(func(s): return is_instance_valid(s))
	if _alive.size() >= max_alive:
		return null

	var seed_id := _pick_seed_id()
	if seed_id == "":
		return null

	var pos: Variant = _find_spawn_position()
	if pos == null:
		return null # no free spot found this time, the next tick tries again

	var pickup := SeedPickup.new()
	pickup.seed_id = seed_id
	pickup.amount = amount_per_pickup
	pickup.lifetime = lifetime
	pickup.texture = seed_textures.get(seed_id) as Texture2D
	get_tree().current_scene.add_child(pickup)
	pickup.global_position = pos
	_alive.append(pickup)
	return pickup


# Weighted random seed type
func _pick_seed_id() -> String:
	var total := 0.0
	for id in seed_weights:
		total += maxf(0.0, float(seed_weights[id]))
	if total <= 0.0:
		return ""
	var roll := randf() * total
	for id in seed_weights:
		roll -= maxf(0.0, float(seed_weights[id]))
		if roll <= 0.0:
			return str(id)
	return str(seed_weights.keys().back())


# The rectangle (global coordinates) seeds may spawn in
func _get_area() -> Rect2:
	var area := manual_area
	if not use_manual_area:
		var tilemap := get_tree().get_first_node_in_group("tilemap")
		if tilemap != null and tilemap.tile_set != null:
			var rect: Rect2i = tilemap.get_used_rect()
			if rect.size != Vector2i.ZERO:
				var tile_size: Vector2i = tilemap.tile_set.tile_size
				var top_left: Vector2 = tilemap.to_global(Vector2(rect.position * tile_size))
				var bottom_right: Vector2 = tilemap.to_global(Vector2(rect.end * tile_size))
				area = Rect2(top_left, bottom_right - top_left)
	return area.grow(-edge_margin)


# Try a number of random points and return the first good one (or null)
func _find_spawn_position() -> Variant:
	var area := _get_area()
	if area.size.x <= 0.0 or area.size.y <= 0.0:
		return null

	for attempt in 25:
		var p := Vector2(
			randf_range(area.position.x, area.end.x),
			randf_range(area.position.y, area.end.y)
		)
		if _player != null:
			var d := p.distance_to(_player.global_position)
			if d < min_player_distance:
				continue
			if max_player_distance > 0.0 and d > max_player_distance:
				continue
		if _too_close_to_other_seed(p):
			continue
		if _is_blocked(p):
			continue
		return p
	return null


func _too_close_to_other_seed(p: Vector2) -> bool:
	for s in _alive:
		if is_instance_valid(s) and s.global_position.distance_to(p) < min_seed_spacing:
			return true
	return false


func _is_blocked(p: Vector2) -> bool:
	if blocked_mask == 0:
		return false
	var circle := CircleShape2D.new()
	circle.radius = 8.0
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = circle
	query.transform = Transform2D(0.0, p)
	query.collision_mask = blocked_mask
	query.collide_with_bodies = true
	return not get_world_2d().direct_space_state.intersect_shape(query, 1).is_empty()
