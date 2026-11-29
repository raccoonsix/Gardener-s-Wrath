extends Node2D
class_name Plant

signal growth_stage_changed(new_stage: GrowthStage)
signal harvest_ready

enum GrowthStage {
	SPROUT,
	GROWING,
	READY
}

## Jenis tanaman ("popping_corn", "hot_potato"). Diisi oleh FarmPlotManager saat menanam.
@export var seed_id: String = "popping_corn"
@export var sprout_duration: float = 6.0
@export var growing_duration: float = 8.0

@onready var animated_sprite: AnimatedSprite2D = $AnimatedSprite2D

var growth_stage: GrowthStage = GrowthStage.SPROUT
var elapsed_time: float = 0.0
var planted_cell: Vector2i


func _ready() -> void:
	update_plant_visual()


func _process(delta: float) -> void:
	elapsed_time += delta

	var new_stage: GrowthStage

	if elapsed_time < sprout_duration:
		new_stage = GrowthStage.SPROUT
	elif elapsed_time < sprout_duration + growing_duration:
		new_stage = GrowthStage.GROWING
	else:
		new_stage = GrowthStage.READY

	if new_stage != growth_stage:
		growth_stage = new_stage
		update_plant_visual()
		growth_stage_changed.emit(growth_stage)

		print(seed_id, " Growth Stage: ", GrowthStage.keys()[growth_stage])

		if growth_stage == GrowthStage.READY:
			harvest_ready.emit()
			set_process(false)


func initialize(cell: Vector2i, world_position: Vector2) -> void:
	planted_cell = cell
	global_position = world_position


func update_plant_visual() -> void:
	match growth_stage:
		GrowthStage.SPROUT:
			animated_sprite.play("SPROUT")

		GrowthStage.GROWING:
			animated_sprite.play("GROWING")

		GrowthStage.READY:
			animated_sprite.play("READY")
