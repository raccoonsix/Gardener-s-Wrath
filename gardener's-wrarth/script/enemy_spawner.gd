extends Node2D
class_name EnemySpawner

# =====================================================================
# ENEMY SPAWNER
# Spawn monster otomatis di sekeliling farm. Satu stage = satu gelombang:
# sejumlah 'total_enemies' monster di-spawn bertahap, dan saat semuanya mati
# sinyal stage_cleared dikirim. Kompatibel dengan slime.tscn / slime.gd tanpa mengubah
# keduanya:
#   - Stat (max_health, damage, speed, chase_range) diset SEBELUM add_child,
#     karena slime.gd / bat.gd mengisi health = max_health di _ready().
#   - Skala tiap monster bisa berbeda (slime x3, bat x1) lewat enemy_scales.
#   - Body bat di-offset jauh dari titik asal node, jadi posisi spawn dihitung
#     dari CollisionShape2D agar titik spawn = posisi badan monster.
#   - Posisi diset sebelum add_child, jadi home_pos slime sudah benar.
#   - Slime hanya mengejar player jika jarak <= chase_range. Supaya monster
#     yang muncul jauh tetap menyerbu farm, chase_range di-override besar.
#   - Hidup/mati dibaca dari variabel 'dead' milik slime.gd.
#
# Cara pasang: instance scene/enemy_spawner.tscn ke scene Main (atau tambah
# Node2D lalu pasang script ini). Tidak perlu mengubah player/HUD/stage.
# =====================================================================

signal stage_started(total_enemies: int)
signal stage_cleared
signal enemy_spawned(enemy: Node2D)

enum State { STOPPED, SPAWNING, WAITING_CLEAR }

@export_group("Monster")
## Scene monster yang boleh di-spawn. Kosong = otomatis slime.tscn + bat.tscn.
@export var enemy_scenes: Array[PackedScene] = []
## Bobot peluang tiap scene (urutan sama dengan enemy_scenes). Kosong = semua sama.
@export var enemy_weights: Array[float] = []
## Skala tiap scene (urutan sama dengan enemy_scenes). Slime = 3, Bat = 1.
@export var enemy_scales: Array[Vector2] = []
## Skala cadangan kalau enemy_scales tidak terisi untuk scene tersebut.
@export var default_enemy_scale: Vector2 = Vector2.ONE
## Maksimal berapa kali berturut-turut jenis monster yang sama boleh muncul.
## Supaya campuran slime & bat terasa acak. 0 = tanpa batas.
@export var max_same_in_row: int = 2
## Node tempat monster dimasukkan. Kosong = parent dari spawner ini.
@export var enemy_container: Node2D
## Dipakai untuk override chase_range monster (<= 0 untuk mematikan).
## Dengan nilai besar monster langsung mengejar player dari jauh.
@export var override_chase_range: float = 5000.0

@export_group("Stage")
@export var auto_start: bool = true
## Jeda sebelum monster pertama muncul (detik).
@export var initial_delay: float = 10.0
## Jumlah total monster dalam stage ini. 0 = endless (spawn terus-menerus).
@export var total_enemies: int = 10
## Jeda antar spawn (detik).
@export var spawn_interval: float = 5.0
## Batas monster hidup bersamaan.
@export var max_alive: int = 10

@export_group("Kekuatan Monster")
## Pengali stat monster untuk stage ini (1.0 = stat asli slime).
## Naikkan di stage yang lebih sulit.
@export var health_multiplier: float = 1.0
@export var damage_multiplier: float = 1.0
@export var speed_multiplier: float = 1.0

@export_group("Area Spawn")
## Titik pusat spawn. Kosong = node "Stage 1" (farm), cadangan: player.
@export var center_node: Node2D
@export var spawn_radius_min: float = 450.0
@export var spawn_radius_max: float = 800.0
## Monster tidak muncul lebih dekat dari ini ke player (agar muncul di luar layar).
@export var min_distance_from_player: float = 400.0
## Titik spawn harus berada di atas tile Ground (grup "tilemap").
@export var require_ground_tile: bool = true
## Titik spawn tidak boleh bersinggungan dengan benda di layer ini
## (MapBorder memakai layer 3 = nilai 4).
@export_flags_2d_physics var blocking_mask: int = 4
@export var max_spawn_attempts: int = 40
## Tiap monster muncul di tempat berbeda: titik baru harus sejauh ini dari
## titik spawn sebelumnya (piksel).
@export var min_spawn_separation: float = 300.0
## Berapa titik spawn terakhir yang diingat untuk aturan di atas.
@export var spawn_memory: int = 5
@export var fade_in_time: float = 0.4

var state: State = State.STOPPED

var _timer: float = 0.0
var _spawned: int = 0
var _alive: Array[Node2D] = []
var _poll: float = 0.0
var _ground: TileMapLayer
var _recent_spawns: Array[Vector2] = []
var _last_index: int = -1
var _same_count: int = 0


func _ready() -> void:
	if enemy_scenes.is_empty():
		_load_default_enemies()

	if enemy_container == null:
		enemy_container = get_parent() as Node2D

	if enemy_container == null:
		enemy_container = self

	_ground = get_tree().get_first_node_in_group("tilemap") as TileMapLayer

	# Berhenti spawn kalau player mati.
	var player := get_tree().get_first_node_in_group("player")

	if player != null and player.has_signal("died"):
		player.connect("died", stop)

	if auto_start:
		start()


# Slime (skala 3, seperti di main.tscn) dan Bat (skala 1).
func _load_default_enemies() -> void:
	var defaults := [
		["res://scene/slime.tscn", Vector2(3, 3)],
		["res://scene/bat.tscn", Vector2(1, 1)],
	]

	for entry in defaults:
		var scene := load(entry[0]) as PackedScene

		if scene == null:
			push_error("EnemySpawner: " + str(entry[0]) + " tidak ditemukan!")
			continue

		enemy_scenes.append(scene)
		enemy_scales.append(entry[1])


# =====================================================================
# KONTROL
# =====================================================================

func start() -> void:
	_alive.clear()
	_recent_spawns.clear()
	_spawned = 0
	_last_index = -1
	_same_count = 0
	state = State.SPAWNING
	_timer = initial_delay

	print("Stage dimulai! Total monster: ", total_enemies if total_enemies > 0 else "endless")
	stage_started.emit(total_enemies)


func stop() -> void:
	state = State.STOPPED


func get_alive_count() -> int:
	_prune_alive()
	return _alive.size()


# =====================================================================
# LOOP
# =====================================================================

func _process(delta: float) -> void:
	match state:
		State.SPAWNING:
			_timer -= delta

			if _timer <= 0.0:
				_try_spawn_tick()

		State.WAITING_CLEAR:
			_poll -= delta

			if _poll <= 0.0:
				_poll = 0.25

				if get_alive_count() == 0:
					state = State.STOPPED
					print("Stage selesai! Semua monster dikalahkan.")
					stage_cleared.emit()


func _try_spawn_tick() -> void:
	# Tahan spawn kalau monster hidup sudah mencapai batas.
	if get_alive_count() >= max_alive:
		_timer = 0.5
		return

	if spawn_one() != null:
		_timer = spawn_interval
		_spawned += 1

		# Semua monster sudah keluar: tunggu sampai habis dikalahkan.
		if total_enemies > 0 and _spawned >= total_enemies:
			state = State.WAITING_CLEAR
			_poll = 0.25
	else:
		# Tidak ada titik valid kali ini, coba lagi sebentar lagi.
		_timer = 0.5


# =====================================================================
# SPAWN
# =====================================================================

# Spawn satu monster. Mengembalikan monsternya, atau null jika gagal.
# Bisa dipanggil manual dari script lain: spawner.spawn_one()
func spawn_one() -> Node2D:
	var index := _pick_index()

	if index < 0:
		return null

	var pos := _pick_spawn_position()

	if not pos.is_finite():
		return null

	var enemy := enemy_scenes[index].instantiate() as Node2D

	if enemy == null:
		push_error("EnemySpawner: scene monster bukan Node2D!")
		return null

	var enemy_scale: Vector2 = default_enemy_scale

	if index < enemy_scales.size():
		enemy_scale = enemy_scales[index]

	# Semua pengaturan stat HARUS sebelum add_child (_ready() monster).
	_apply_stats(enemy)
	enemy.scale = enemy_scale

	# Geser node supaya BADAN monster (CollisionShape2D) tepat di titik spawn.
	# Penting untuk bat yang body-nya jauh dari titik asal node.
	var body_offset := Vector2.ZERO
	var shape := enemy.get_node_or_null("CollisionShape2D") as Node2D

	if shape != null:
		body_offset = shape.position * enemy_scale

	enemy.position = enemy_container.to_local(pos) - body_offset

	enemy_container.add_child(enemy)
	_alive.append(enemy)
	_remember_spawn(pos)

	if fade_in_time > 0.0:
		enemy.modulate.a = 0.0
		var tween := enemy.create_tween()
		tween.tween_property(enemy, "modulate:a", 1.0, fade_in_time)

	enemy_spawned.emit(enemy)
	return enemy


func _apply_stats(enemy: Node2D) -> void:
	# Pakai get()/set() karena properti ini milik script monster (slime.gd),
	# bukan bagian dari Node2D. Monster tanpa properti tersebut dilewati.
	if "max_health" in enemy:
		var hp: int = int(enemy.get("max_health"))
		enemy.set("max_health", maxi(1, int(round(hp * health_multiplier))))

	if "damage" in enemy:
		var dmg: int = int(enemy.get("damage"))
		enemy.set("damage", maxi(1, int(round(dmg * damage_multiplier))))

	if "speed" in enemy:
		var spd: float = float(enemy.get("speed"))
		enemy.set("speed", spd * speed_multiplier)

	if override_chase_range > 0.0 and "chase_range" in enemy:
		enemy.set("chase_range", override_chase_range)


# Pilih jenis monster secara acak (berbobot). Mengembalikan indeks di
# enemy_scenes, atau -1 jika tidak ada. Jenis yang sama tidak boleh muncul
# lebih dari max_same_in_row kali berturut-turut.
func _pick_index() -> int:
	var block_index: int = -1

	if max_same_in_row > 0 and _same_count >= max_same_in_row and _count_valid_scenes() > 1:
		block_index = _last_index

	var total: float = 0.0

	for i in range(enemy_scenes.size()):
		if enemy_scenes[i] != null and i != block_index:
			total += _weight_at(i)

	if total <= 0.0:
		return -1

	var roll: float = randf() * total
	var chosen: int = -1

	for i in range(enemy_scenes.size()):
		if enemy_scenes[i] == null or i == block_index:
			continue

		chosen = i
		roll -= _weight_at(i)

		if roll <= 0.0:
			break

	if chosen == _last_index:
		_same_count += 1
	else:
		_last_index = chosen
		_same_count = 1

	return chosen


func _count_valid_scenes() -> int:
	var n: int = 0

	for scene in enemy_scenes:
		if scene != null:
			n += 1

	return n


func _weight_at(index: int) -> float:
	if index < enemy_weights.size():
		return maxf(enemy_weights[index], 0.0)

	return 1.0


# =====================================================================
# POSISI SPAWN
# =====================================================================

# Mengembalikan Vector2.INF jika tidak ada titik valid.
func _pick_spawn_position() -> Vector2:
	var center := _get_center()

	for i in range(max_spawn_attempts):
		var angle: float = randf() * TAU
		var dist: float = randf_range(spawn_radius_min, spawn_radius_max)
		var pos: Vector2 = center + Vector2.from_angle(angle) * dist

		if _is_valid_spawn(pos):
			return pos

	return Vector2.INF


func _is_valid_spawn(pos: Vector2) -> bool:
	# Jauh dari player.
	var player := get_tree().get_first_node_in_group("player") as Node2D

	if player != null and pos.distance_to(player.global_position) < min_distance_from_player:
		return false

	# Tempat berbeda dari spawn-spawn sebelumnya.
	for old_pos in _recent_spawns:
		if pos.distance_to(old_pos) < min_spawn_separation:
			return false

	# Harus di atas tile Ground.
	if require_ground_tile and _ground != null:
		var cell: Vector2i = _ground.local_to_map(_ground.to_local(pos))

		if _ground.get_cell_source_id(cell) == -1:
			return false

	# Tidak menabrak dinding / MapBorder.
	if blocking_mask != 0:
		var params := PhysicsPointQueryParameters2D.new()
		params.position = pos
		params.collision_mask = blocking_mask
		params.collide_with_bodies = true
		params.collide_with_areas = false

		var hits := get_world_2d().direct_space_state.intersect_point(params, 8)

		for hit in hits:
			# Monster lain (bat memakai layer yang sama dengan MapBorder)
			# tidak dianggap dinding.
			if hit.get("collider") is CharacterBody2D:
				continue

			return false

	return true


func _remember_spawn(pos: Vector2) -> void:
	_recent_spawns.append(pos)

	while _recent_spawns.size() > maxi(spawn_memory, 1):
		_recent_spawns.pop_front()


func _get_center() -> Vector2:
	if center_node != null and is_instance_valid(center_node):
		return center_node.global_position

	# Sama seperti player.gd & hud.gd, farm ada di node "Stage 1".
	var stage := get_tree().current_scene.get_node_or_null("Stage 1") as Node2D

	if stage != null:
		return stage.global_position

	var player := get_tree().get_first_node_in_group("player") as Node2D

	if player != null:
		return player.global_position

	return global_position


# =====================================================================
# MONSTER HIDUP
# =====================================================================

func _prune_alive() -> void:
	var still: Array[Node2D] = []

	for e in _alive:
		if not is_instance_valid(e) or e.is_queued_for_deletion():
			continue

		# slime.gd memakai variabel 'dead'; monster mati tidak dihitung hidup.
		if e.get("dead") == true:
			continue

		still.append(e)

	_alive = still
