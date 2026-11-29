extends Node2D
class_name FarmPlotManager

signal inventory_changed(new_amount: int)           # jumlah Popping Corn yang sudah dipanen (HUD lama)
signal seeds_changed(seed_id: String, amount: int)  # jumlah benih berubah (-1 = tak terbatas)
signal plant_harvested(seed_id: String, world_position: Vector2)

const SEED_CORN := "popping_corn"
const SEED_POTATO := "hot_potato"
const SEED_VOLT := "volt_berry"

@export var farm_plot: TileMapLayer
@export var plant_container: Node2D
@export var popping_corn_scene: PackedScene
@export var hot_potato_scene: PackedScene
@export var volt_berry_scene: PackedScene
## Benih yang dimiliki player di awal stage. Isi -1 untuk tak terbatas (khusus testing).
@export var starting_corn_seeds: int = 3
@export var starting_potato_seeds: int = 3
@export var starting_volt_seeds: int = 0

var occupied_cells: Array[Vector2i] = []
var plants_by_cell: Dictionary = {}
var popping_corn_count: int = 0

# Jumlah benih per jenis. -1 = tak terbatas.
var seed_counts: Dictionary = {}


func _ready() -> void:
	seed_counts = {
		SEED_CORN: starting_corn_seeds,
		SEED_POTATO: starting_potato_seeds,
		SEED_VOLT: starting_volt_seeds,
	}

	# Cari node secara otomatis jika referensi belum terisi.
	if farm_plot == null:
		farm_plot = get_node_or_null("FarmPlot") as TileMapLayer

	if plant_container == null:
		plant_container = get_node_or_null("PlotContainer") as Node2D

	if farm_plot == null:
		push_error("FarmPlot tidak ditemukan atau bukan TileMapLayer!")
		return

	if plant_container == null:
		push_error("PlotContainer tidak ditemukan!")
		return

	if popping_corn_scene == null:
		push_error("Popping Corn Scene belum terhubung!")
		return

	if hot_potato_scene == null:
		push_warning("Hot Potato Scene belum terhubung (benih kentang belum bisa ditanam).")

	if volt_berry_scene == null:
		push_warning("Volt Berry Scene belum terhubung (benih volt berry belum bisa ditanam).")

	print("FarmPlotManager berhasil dijalankan!")
	print("Jumlah petak tersedia: ", get_available_cell_count())
	print("Inventaris awal Popping Corn: ", popping_corn_count)


# =================================
# PETAK
# =================================

func is_cell_available(cell: Vector2i) -> bool:
	if farm_plot == null:
		return false

	if not farm_plot.get_used_cells().has(cell):
		return false

	if occupied_cells.has(cell):
		return false

	return true


func occupy_cell(cell: Vector2i) -> bool:
	if not is_cell_available(cell):
		return false

	occupied_cells.append(cell)
	return true


func release_cell(cell: Vector2i) -> void:
	occupied_cells.erase(cell)


func get_cell_world_position(cell: Vector2i) -> Vector2:
	var local_position = farm_plot.map_to_local(cell)
	return farm_plot.to_global(local_position)


func get_available_cell_count() -> int:
	if farm_plot == null:
		return 0

	var count := 0

	for cell in farm_plot.get_used_cells():
		if is_cell_available(cell):
			count += 1

	return count


# =================================
# BENIH
# =================================

func get_seed_count(seed_id: String) -> int:
	return int(seed_counts.get(seed_id, 0))


# true jika player masih punya benih ini (tak terbatas juga dihitung)
func has_seed(seed_id: String) -> bool:
	return get_seed_count(seed_id) != 0


func add_seeds(seed_id: String, amount: int) -> void:
	var current := get_seed_count(seed_id)
	if current == -1:
		return # tak terbatas
	seed_counts[seed_id] = current + amount
	seeds_changed.emit(seed_id, int(seed_counts[seed_id]))


func _use_seed(seed_id: String) -> void:
	var current := get_seed_count(seed_id)
	if current == -1:
		return
	seed_counts[seed_id] = maxi(current - 1, 0)
	seeds_changed.emit(seed_id, int(seed_counts[seed_id]))


func _scene_for_seed(seed_id: String) -> PackedScene:
	match seed_id:
		SEED_CORN:
			return popping_corn_scene
		SEED_POTATO:
			return hot_potato_scene
		SEED_VOLT:
			return volt_berry_scene
	return null


# =================================
# MENANAM
# =================================

func plant_seed(seed_id: String, cell: Vector2i) -> bool:
	if not has_seed(seed_id):
		print("Tidak ada benih: ", seed_id)
		return false

	if not is_cell_available(cell):
		print("Petak tidak tersedia!")
		return false

	var scene := _scene_for_seed(seed_id)
	if scene == null:
		push_error("Scene tanaman untuk '%s' belum terhubung!" % seed_id)
		return false

	var plant = scene.instantiate()

	if not plant is Plant:
		push_error("Scene tanaman tidak menggunakan script Plant!")
		plant.queue_free()
		return false

	plant.seed_id = seed_id
	plant_container.add_child(plant)

	var world_position = get_cell_world_position(cell)
	plant.initialize(cell, world_position)

	occupied_cells.append(cell)
	plants_by_cell[cell] = plant
	_use_seed(seed_id)

	print(seed_id, " berhasil ditanam pada: ", cell)
	return true


func try_plant_seed(seed_id: String, world_position: Vector2) -> bool:
	if farm_plot == null:
		return false

	var local_position = farm_plot.to_local(world_position)
	var cell = farm_plot.local_to_map(local_position)

	return plant_seed(seed_id, cell)


# Fungsi lama tetap ada supaya script lain tidak rusak
func plant_popping_corn(cell: Vector2i) -> bool:
	return plant_seed(SEED_CORN, cell)


func try_plant_popping_corn(world_position: Vector2) -> bool:
	return try_plant_seed(SEED_CORN, world_position)


# =================================
# MEMANEN
# =================================

# Memanen tanaman di petak ini (jenis apa pun).
# Mengembalikan id benih tanaman yang dipanen ("" jika gagal / belum matang).
func harvest_plant(cell: Vector2i) -> String:
	if not plants_by_cell.has(cell):
		print("Tidak ada tanaman pada petak ini!")
		return ""

	var plant: Plant = plants_by_cell[cell] as Plant

	if not is_instance_valid(plant):
		plants_by_cell.erase(cell)
		release_cell(cell)
		return ""

	if plant.growth_stage != Plant.GrowthStage.READY:
		print("Tanaman belum siap dipanen!")
		return ""

	var seed_id: String = plant.seed_id
	var world_position: Vector2 = plant.global_position

	plant.queue_free()
	plants_by_cell.erase(cell)
	release_cell(cell)

	if seed_id == SEED_CORN:
		popping_corn_count += 1
		inventory_changed.emit(popping_corn_count)
		print("Jumlah Popping Corn: ", popping_corn_count)

	plant_harvested.emit(seed_id, world_position)
	print(seed_id, " berhasil dipanen!")
	return seed_id


# Fungsi lama tetap ada supaya script lain tidak rusak
func harvest_popping_corn(cell: Vector2i) -> bool:
	return harvest_plant(cell) != ""


func get_popping_corn_count() -> int:
	return popping_corn_count
