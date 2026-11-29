
extends CanvasLayer

@onready var inventory_label: Label = $PanelContainer/HBoxContainer/Label

var farm_plot_manager: FarmPlotManager


func _ready() -> void:
	print("HUD aktif!")

	farm_plot_manager = get_tree().current_scene.get_node_or_null("Stage 1") as FarmPlotManager

	if farm_plot_manager == null:
		push_error("HUD: FarmPlotManager tidak ditemukan!")
		return

	farm_plot_manager.inventory_changed.connect(_on_inventory_changed)

	print("HUD berhasil terhubung!")

	update_inventory_display(farm_plot_manager.get_popping_corn_count())


func _on_inventory_changed(new_amount: int) -> void:
	print("HUD menerima jumlah baru: ", new_amount)
	update_inventory_display(new_amount)


func update_inventory_display(amount: int) -> void:
	inventory_label.text = "x " + str(amount)
	print("Jumlah pada HUD diperbarui menjadi: ", amount)
