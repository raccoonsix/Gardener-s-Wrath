
extends Node

signal inventory_updated
signal selected_slot_changed(slot_index: int)

const INVENTORY_SIZE: int = 10
const HOTBAR_SIZE: int = 5
const MAX_STACK: int = 99

const ITEM_DATA := {
	"popping_corn": {
		"name": "Popping Corn",
		"type": "crop",
		"max_stack": 99
	},
	"popping_corn_seed": {
		"name": "Popping Corn Seed",
		"type": "seed",
		"max_stack": 99
	},
	"rusty_sword": {
		"name": "Rusty Sword",
		"type": "weapon",
		"max_stack": 1,
		"max_durability": 100
	}
}

var slots: Array[Dictionary] = []
var selected_slot: int = 0


func _ready() -> void:
	for i in range(INVENTORY_SIZE):
		slots.append({})

	print("InventoryManager aktif!")
	print("Kapasitas inventory: ", INVENTORY_SIZE)


# =================================
# MENAMBAHKAN ITEM
# =================================

func add_item(item_id: String, amount: int = 1) -> bool:
	if amount <= 0:
		return false

	if not ITEM_DATA.has(item_id):
		push_warning("Item tidak dikenal: " + item_id)
		return false

	var max_stack: int = ITEM_DATA[item_id].get(
		"max_stack",
		MAX_STACK
	)

	var remaining: int = amount

	# Isi stack yang sudah tersedia.
	for i in range(INVENTORY_SIZE):
		if slots[i].is_empty():
			continue

		if slots[i].get("id", "") != item_id:
			continue

		var current_amount: int = slots[i].get("amount", 0)
		var space: int = max_stack - current_amount
		var added: int = min(space, remaining)

		if added > 0:
			slots[i]["amount"] = current_amount + added
			remaining -= added

		if remaining <= 0:
			inventory_updated.emit()
			return true

	# Masukkan sisa item ke slot kosong.
	for i in range(INVENTORY_SIZE):
		if not slots[i].is_empty():
			continue

		var added: int = min(max_stack, remaining)

		var new_item: Dictionary = {
			"id": item_id,
			"amount": added
		}

		if ITEM_DATA[item_id]["type"] == "weapon":
			new_item["durability"] = ITEM_DATA[item_id].get(
				"max_durability",
				100
			)

		slots[i] = new_item
		remaining -= added

		if remaining <= 0:
			inventory_updated.emit()
			return true

	inventory_updated.emit()

	if remaining > 0:
		push_warning(
			"Inventory penuh! Sebagian item tidak dapat dimasukkan."
		)
		return false

	return true


# =================================
# MENGAMBIL ITEM
# =================================

func get_item(slot_index: int) -> Dictionary:
	if slot_index < 0 or slot_index >= INVENTORY_SIZE:
		return {}

	return slots[slot_index]


# =================================
# MEMILIH HOTBAR
# =================================

func select_slot(slot_index: int) -> void:
	if slot_index < 0 or slot_index >= HOTBAR_SIZE:
		return

	selected_slot = slot_index
	selected_slot_changed.emit(selected_slot)


# =================================
# MEMINDAHKAN / MENUKAR ITEM
# =================================

func swap_slots(first_index: int, second_index: int) -> bool:
	if first_index < 0 or first_index >= INVENTORY_SIZE:
		return false

	if second_index < 0 or second_index >= INVENTORY_SIZE:
		return false

	if first_index == second_index:
		return false

	var temporary_item: Dictionary = slots[first_index]

	slots[first_index] = slots[second_index]
	slots[second_index] = temporary_item

	inventory_updated.emit()

	print(
		"Item dipindahkan: slot ",
		first_index + 1,
		" <-> slot ",
		second_index + 1
	)

	return true


# =================================
# MENGHAPUS ITEM
# =================================

func remove_item(slot_index: int, amount: int = 1) -> bool:
	if slot_index < 0 or slot_index >= INVENTORY_SIZE:
		return false

	if slots[slot_index].is_empty():
		return false

	if amount <= 0:
		return false

	var current_amount: int = slots[slot_index].get(
		"amount",
		0
	)

	if current_amount < amount:
		return false

	current_amount -= amount

	if current_amount <= 0:
		slots[slot_index] = {}
	else:
		slots[slot_index]["amount"] = current_amount

	inventory_updated.emit()
	return true


# =================================
# DURABILITY SENJATA
# =================================

func damage_weapon(slot_index: int, amount: int = 1) -> void:
	if slot_index < 0 or slot_index >= INVENTORY_SIZE:
		return

	if slots[slot_index].is_empty():
		return

	var item_id: String = slots[slot_index].get("id", "")

	if not ITEM_DATA.has(item_id):
		return

	if ITEM_DATA[item_id].get("type", "") != "weapon":
		return

	var durability: int = slots[slot_index].get(
		"durability",
		0
	)

	durability = max(durability - amount, 0)

	if durability <= 0:
		print("Senjata rusak!")
		slots[slot_index] = {}
	else:
		slots[slot_index]["durability"] = durability

	inventory_updated.emit()
