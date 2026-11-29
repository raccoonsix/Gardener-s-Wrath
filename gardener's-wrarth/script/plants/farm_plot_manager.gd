
extends Node2D
class_name FarmPlotManager

signal inventory_changed(new_amount: int)

@export var farm_plot: TileMapLayer
@export var plant_container: Node2D
@export var popping_corn_scene: PackedScene

var occupied_cells: Array[Vector2i] = []
var plants_by_cell: Dictionary = {}
var popping_corn_count: int = 0


func _ready() -> void:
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

	print("FarmPlotManager berhasil dijalankan!")
	print("Jumlah petak tersedia: ", get_available_cell_count())
	print("Inventaris awal Popping Corn: ", popping_corn_count)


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


func plant_popping_corn(cell: Vector2i) -> bool:
	if not is_cell_available(cell):
		print("Petak tidak tersedia!")
		return false

	if popping_corn_scene == null:
		push_error("Popping Corn Scene belum terhubung!")
		return false

	var plant = popping_corn_scene.instantiate()

	if not plant is Plant:
		push_error("Scene tanaman tidak menggunakan script Plant!")
		plant.queue_free()
		return false

	plant_container.add_child(plant)

	var world_position = get_cell_world_position(cell)
	plant.initialize(cell, world_position)

	occupied_cells.append(cell)
	plants_by_cell[cell] = plant

	print("Popping Corn berhasil ditanam pada: ", cell)
	return true


func try_plant_popping_corn(world_position: Vector2) -> bool:
	if farm_plot == null:
		return false

	var local_position = farm_plot.to_local(world_position)
	var cell = farm_plot.local_to_map(local_position)

	return plant_popping_corn(cell)


func harvest_popping_corn(cell: Vector2i) -> bool:
	if not plants_by_cell.has(cell):
		print("Tidak ada tanaman pada petak ini!")
		return false

	var plant: Plant = plants_by_cell[cell] as Plant

	if not is_instance_valid(plant):
		plants_by_cell.erase(cell)
		release_cell(cell)
		return false

	if plant.growth_stage != Plant.GrowthStage.READY:
		print("Tanaman belum siap dipanen!")
		return false

	# Masukkan hasil panen ke inventory.
	if not InventoryManager.add_item("popping_corn", 1):
		print("Inventory penuh! Tanaman tidak jadi dipanen.")
		return false

	plant.queue_free()
	plants_by_cell.erase(cell)
	release_cell(cell)

	# Pertahankan penghitung lama untuk HUD.
	popping_corn_count += 1
	inventory_changed.emit(popping_corn_count)

	print("Popping Corn berhasil dipanen!")
	print("Jumlah Popping Corn: ", popping_corn_count)

	return true


func get_popping_corn_count() -> int:
	return popping_corn_count
