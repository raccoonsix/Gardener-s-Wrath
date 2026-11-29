
extends CharacterBody2D

const SPEED = 100.0

@onready var animated_sprite: AnimatedSprite2D = $AnimatedSprite2D

var last_direction: String = "Down"
var farm_plot_manager: FarmPlotManager


func _ready() -> void:
	farm_plot_manager = get_tree().current_scene.get_node("Stage 1") as FarmPlotManager

	if farm_plot_manager == null:
		push_error("FarmPlotManager tidak ditemukan pada Stage 1!")


func _physics_process(_delta: float) -> void:
	var arah := Input.get_vector(
		"ui_left",
		"ui_right",
		"ui_up",
		"ui_down"
	)

	velocity = arah * SPEED
	move_and_slide()

	play_animation(arah)

	if Input.is_action_just_pressed("interact"):
		interact_with_farm()


# Mengatur animasi dan arah hadap Player.
func play_animation(direction: Vector2) -> void:
	if direction != Vector2.ZERO:
		if abs(direction.x) > abs(direction.y):
			if direction.x > 0:
				last_direction = "Right"
			else:
				last_direction = "Left"
		else:
			if direction.y > 0:
				last_direction = "Down"
			else:
				last_direction = "Up"

		animated_sprite.play("Walk " + last_direction)
	else:
		animated_sprite.play("Idle " + last_direction)


# Interaksi dengan petak di depan Player.
func interact_with_farm() -> void:
	if farm_plot_manager == null:
		push_error("FarmPlotManager belum terhubung!")
		return

	var facing_direction := Vector2.ZERO

	match last_direction:
		"Up":
			facing_direction = Vector2.UP
		"Down":
			facing_direction = Vector2.DOWN
		"Left":
			facing_direction = Vector2.LEFT
		"Right":
			facing_direction = Vector2.RIGHT

	var tile_size = farm_plot_manager.farm_plot.tile_set.tile_size

	var target_position = global_position + Vector2(
		facing_direction.x * tile_size.x,
		facing_direction.y * tile_size.y
	)

	# Mengubah posisi target menjadi koordinat petak.
	var local_position = farm_plot_manager.farm_plot.to_local(target_position)
	var cell = farm_plot_manager.farm_plot.local_to_map(local_position)

	# Jika ada tanaman, coba panen.
	if farm_plot_manager.plants_by_cell.has(cell):
		farm_plot_manager.harvest_popping_corn(cell)

	# Jika tidak ada tanaman, coba tanam.
	else:
		farm_plot_manager.try_plant_popping_corn(target_position)
