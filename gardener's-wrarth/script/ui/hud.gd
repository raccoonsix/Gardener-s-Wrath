
extends CanvasLayer

@onready var inventory_label: Label = $PanelContainer/HBoxContainer/Label
@onready var restart_hint: Label = $RestartHint

var farm_plot_manager: FarmPlotManager

# HOTBAR
var hotbar_panel: PanelContainer
var hotbar_slots: Array[PanelContainer] = []
var hotbar_labels: Array[Label] = []

# INVENTORY
var inventory_panel: PanelContainer
var inventory_grid: GridContainer
var inventory_buttons: Array[Button] = []

var inventory_is_open: bool = false
var selected_inventory_slot: int = -1


func _ready() -> void:
	print("HUD aktif!")

	farm_plot_manager = get_tree().current_scene.get_node_or_null(
		"Stage 1"
	) as FarmPlotManager

	if farm_plot_manager != null:
		farm_plot_manager.inventory_changed.connect(
			_on_inventory_changed
		)
		update_inventory_display(
			farm_plot_manager.get_popping_corn_count()
		)
	else:
		push_warning("HUD: FarmPlotManager tidak ditemukan!")

	var player = get_tree().get_first_node_in_group("player")

	if player != null:
		if player.has_signal("died"):
			player.died.connect(_on_player_died)

		if player.has_signal("inventory_toggled"):
			player.inventory_toggled.connect(
				_on_inventory_toggled
			)
	else:
		push_warning("HUD: Player tidak ditemukan!")

	InventoryManager.inventory_updated.connect(
		_on_inventory_updated
	)

	InventoryManager.selected_slot_changed.connect(
		_on_selected_slot_changed
	)

	_create_hotbar()
	_create_inventory_panel()

	update_hotbar()
	update_inventory_panel()

	print("HUD berhasil terhubung!")


# =================================
# MEMBUAT HOTBAR
# =================================

func _create_hotbar() -> void:
	hotbar_panel = PanelContainer.new()
	hotbar_panel.name = "Hotbar"

	add_child(hotbar_panel)

	hotbar_panel.set_anchors_preset(
		Control.PRESET_CENTER_BOTTOM
	)

	hotbar_panel.offset_left = -215
	hotbar_panel.offset_top = -125
	hotbar_panel.offset_right = 215
	hotbar_panel.offset_bottom = -45

	hotbar_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 5)

	hotbar_panel.add_child(hbox)

	for i in range(5):
		var slot := PanelContainer.new()
		slot.custom_minimum_size = Vector2(78, 70)
		slot.mouse_filter = Control.MOUSE_FILTER_IGNORE

		hbox.add_child(slot)

		var label := Label.new()
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE

		slot.add_child(label)

		hotbar_slots.append(slot)
		hotbar_labels.append(label)


# =================================
# MEMBUAT INVENTORY
# =================================

func _create_inventory_panel() -> void:
	inventory_panel = PanelContainer.new()
	inventory_panel.name = "InventoryPanel"

	add_child(inventory_panel)

	inventory_panel.add_to_group("inventory_ui")
	inventory_panel.visible = false
	inventory_panel.focus_mode = Control.FOCUS_NONE

	inventory_panel.set_anchors_preset(
		Control.PRESET_CENTER
	)

	inventory_panel.offset_left = -230
	inventory_panel.offset_top = -145
	inventory_panel.offset_right = 230
	inventory_panel.offset_bottom = 145

	var main_vbox := VBoxContainer.new()
	main_vbox.add_theme_constant_override("separation", 12)

	inventory_panel.add_child(main_vbox)

	var title := Label.new()
	title.text = "INVENTORY"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 20)

	main_vbox.add_child(title)

	var description := Label.new()
	description.text = "10 Slots - TAB untuk menutup"
	description.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	main_vbox.add_child(description)

	inventory_grid = GridContainer.new()
	inventory_grid.columns = 5
	inventory_grid.add_theme_constant_override("h_separation", 8)
	inventory_grid.add_theme_constant_override("v_separation", 8)

	main_vbox.add_child(inventory_grid)

	for i in range(10):
		var button := Button.new()

		button.custom_minimum_size = Vector2(78, 75)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL

		# Mencegah navigasi fokus menggunakan keyboard.
		button.focus_mode = Control.FOCUS_NONE

		button.pressed.connect(
			_on_inventory_slot_pressed.bind(i)
		)

		inventory_grid.add_child(button)
		inventory_buttons.append(button)


# =================================
# MEMPERBARUI HOTBAR
# =================================

func update_hotbar() -> void:
	for i in range(5):
		var item: Dictionary = InventoryManager.get_item(i)

		if item.is_empty():
			hotbar_labels[i].text = str(i + 1) + "\n\nEmpty"
		else:
			hotbar_labels[i].text = _get_item_text(i)

		_update_hotbar_slot_style(i)


func _update_hotbar_slot_style(index: int) -> void:
	var style := StyleBoxFlat.new()

	if index == InventoryManager.selected_slot:
		style.bg_color = Color(0.25, 0.25, 0.30, 0.95)
		style.border_color = Color(1.0, 0.85, 0.35)
		style.set_border_width_all(3)
	else:
		style.bg_color = Color(0.12, 0.12, 0.15, 0.90)
		style.border_color = Color(0.55, 0.55, 0.60)
		style.set_border_width_all(1)

	style.set_corner_radius_all(5)

	hotbar_slots[index].add_theme_stylebox_override(
		"panel",
		style
	)


# =================================
# MEMPERBARUI INVENTORY
# =================================

func update_inventory_panel() -> void:
	if inventory_buttons.is_empty():
		return

	for i in range(10):
		inventory_buttons[i].text = _get_item_text(i)

		if i < 5:
			inventory_buttons[i].tooltip_text = (
				"Hotbar Slot " + str(i + 1)
			)
		else:
			inventory_buttons[i].tooltip_text = (
				"Inventory Slot " + str(i + 1)
			)

		_update_inventory_slot_style(i)


func _update_inventory_slot_style(index: int) -> void:
	var style := StyleBoxFlat.new()

	if index == selected_inventory_slot:
		style.bg_color = Color(0.30, 0.35, 0.25, 1.0)
		style.border_color = Color(1.0, 0.85, 0.35)
		style.set_border_width_all(3)
	else:
		style.bg_color = Color(0.15, 0.15, 0.18, 1.0)
		style.border_color = Color(0.55, 0.55, 0.60)
		style.set_border_width_all(1)

	style.set_corner_radius_all(5)

	inventory_buttons[index].add_theme_stylebox_override(
		"normal",
		style
	)


# =================================
# FORMAT NAMA ITEM
# =================================

func _get_item_text(slot_index: int) -> String:
	var item: Dictionary = InventoryManager.get_item(
		slot_index
	)

	if item.is_empty():
		return str(slot_index + 1) + "\n\nEmpty"

	var item_id: String = item.get("id", "")

	var item_data: Dictionary = InventoryManager.ITEM_DATA.get(
		item_id,
		{}
	)

	var item_name: String = item_data.get(
		"name",
		item_id
	)

	var amount: int = item.get("amount", 1)

	var display_text := str(slot_index + 1)
	display_text += "\n" + item_name

	if amount > 1:
		display_text += "\nx" + str(amount)

	if item.has("durability"):
		display_text += "\nDurability: " + str(
			item["durability"]
		)

	return display_text


# =================================
# MEMINDAHKAN ITEM
# =================================

func _on_inventory_slot_pressed(slot_index: int) -> void:
	if selected_inventory_slot == -1:
		var item: Dictionary = InventoryManager.get_item(
			slot_index
		)

		if item.is_empty():
			print("Slot kosong!")
			return

		selected_inventory_slot = slot_index

		print(
			"Item dipilih dari slot ",
			slot_index + 1
		)

		update_inventory_panel()
		return

	if selected_inventory_slot == slot_index:
		selected_inventory_slot = -1

		print("Pemindahan item dibatalkan.")

		update_inventory_panel()
		return

	var source_slot := selected_inventory_slot

	var success := InventoryManager.swap_slots(
		source_slot,
		slot_index
	)

	selected_inventory_slot = -1

	if success:
		print(
			"Item berhasil dipindahkan ke slot ",
			slot_index + 1
		)

	update_inventory_panel()


# =================================
# INVENTORY DIBUKA / DITUTUP
# =================================

func _on_inventory_toggled(is_open: bool) -> void:
	inventory_is_open = is_open
	inventory_panel.visible = is_open

	# Lepaskan fokus tombol ketika inventory berubah.
	get_viewport().gui_release_focus()

	selected_inventory_slot = -1

	if is_open:
		update_inventory_panel()


# =================================
# INPUT HOTBAR
# =================================

func _unhandled_input(event: InputEvent) -> void:
	# Saat inventory terbuka, jangan proses hotbar.
	# TAB tetap diteruskan ke script Player.
	if inventory_is_open:
		return

	if event is InputEventKey:
		if event.pressed and not event.echo:
			match event.keycode:
				KEY_1:
					InventoryManager.select_slot(0)
				KEY_2:
					InventoryManager.select_slot(1)
				KEY_3:
					InventoryManager.select_slot(2)
				KEY_4:
					InventoryManager.select_slot(3)
				KEY_5:
					InventoryManager.select_slot(4)

	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			var next_slot := (
				InventoryManager.selected_slot - 1 + 5
			) % 5

			InventoryManager.select_slot(next_slot)

		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			var next_slot := (
				InventoryManager.selected_slot + 1
			) % 5

			InventoryManager.select_slot(next_slot)


# =================================
# SIGNAL INVENTORY MANAGER
# =================================

func _on_inventory_updated() -> void:
	update_hotbar()
	update_inventory_panel()


func _on_selected_slot_changed(_slot_index: int) -> void:
	update_hotbar()


# =================================
# HUD LAMA
# =================================

func _on_player_died() -> void:
	restart_hint.visible = true


func _on_inventory_changed(new_amount: int) -> void:
	print("HUD menerima jumlah baru: ", new_amount)
	update_inventory_display(new_amount)


func update_inventory_display(amount: int) -> void:
	inventory_label.text = "x " + str(amount)

	print(
		"Jumlah pada HUD diperbarui menjadi: ",
		amount
	)
