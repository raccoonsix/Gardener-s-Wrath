extends Control
## Seed bar for the HUD: one slot per seed type, showing its icon, key (1 / 2) and how many
## are left. The selected seed is bright, the others are dimmed.
## Add a Control node as a child of your HUD, attach this script, and set the icons.
## It finds the farm manager ("Stage 1") and the Player by itself; override the paths below
## if your scene is organised differently.

@export var corn_icon: Texture2D        # the same corn picture your counter uses
@export var potato_sheet: Texture2D     # the 4-potato strip (the first frame is used as the icon)
@export var potato_sheet_frames: int = 4
@export var icon_size: Vector2 = Vector2(32, 32)
@export var bar_position: Vector2 = Vector2(36, 220) # under the corn counter
@export var manager_path: NodePath
@export var player_path: NodePath

var _manager: FarmPlotManager
var _player: Node
var _slots: Dictionary = {} # seed_id -> {"panel": PanelContainer, "count": Label}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()
	_connect_sources.call_deferred()


func _build() -> void:
	var row := HBoxContainer.new()
	row.position = bar_position
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(row)

	_add_slot(row, FarmPlotManager.SEED_CORN, "1", corn_icon)
	_add_slot(row, FarmPlotManager.SEED_POTATO, "2", _potato_icon())


func _potato_icon() -> Texture2D:
	if potato_sheet == null:
		return null
	var atlas := AtlasTexture.new()
	atlas.atlas = potato_sheet
	atlas.region = Rect2(0, 0, potato_sheet.get_width() / potato_sheet_frames, potato_sheet.get_height())
	return atlas


func _add_slot(row: HBoxContainer, seed_id: String, key_text: String, icon: Texture2D) -> void:
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(panel)

	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(box)

	var key := Label.new()
	key.text = key_text
	key.modulate = Color(1, 1, 1, 0.6)
	box.add_child(key)

	var tex := TextureRect.new()
	tex.texture = icon
	tex.custom_minimum_size = icon_size
	tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tex.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(tex)

	var count := Label.new()
	count.text = "x0"
	box.add_child(count)

	_slots[seed_id] = {"panel": panel, "count": count}


func _connect_sources() -> void:
	var scene := get_tree().current_scene
	_manager = (get_node_or_null(manager_path) if not manager_path.is_empty()
			else scene.get_node_or_null("Stage 1")) as FarmPlotManager
	_player = (get_node_or_null(player_path) if not player_path.is_empty()
			else scene.get_node_or_null("Player"))

	if _manager != null:
		_manager.seeds_changed.connect(func(_id: String, _amount: int) -> void: _refresh())
	else:
		push_warning("SeedHUD: FarmPlotManager not found (set Manager Path).")
	if _player != null and _player.has_signal("seed_selected"):
		_player.seed_selected.connect(func(_id: String) -> void: _refresh())
	else:
		push_warning("SeedHUD: Player not found or has no seed_selected signal (set Player Path).")
	_refresh()


func _refresh() -> void:
	var selected := ""
	if _player != null:
		selected = str(_player.get("selected_seed"))
	for seed_id in _slots:
		var amount := _manager.get_seed_count(seed_id) if _manager != null else 0
		(_slots[seed_id]["count"] as Label).text = "∞" if amount == -1 else "x%d" % amount
		(_slots[seed_id]["panel"] as PanelContainer).modulate = \
				Color.WHITE if seed_id == selected else Color(0.6, 0.6, 0.6, 0.85)
