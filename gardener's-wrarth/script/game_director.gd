extends Node
## Menunggu semua musuh di stage dikalahkan, lalu memicu cutscene ending.
## Pasang node ini di scene gameplay (mis. main.tscn).

const ENDING_SCENE := "res://scene/ending_cutscene.tscn"
## Jeda setelah stage bersih, biar player sempatbuyer lihat surroundings.
const DELAY_AFTER_CLEAR: float = 2.0

var _registered: int = 0
var _triggered: bool = false
var _clear_timer: float = -1.0


func _ready() -> void:
	await get_tree().process_frame
	_registered = get_tree().get_nodes_in_group("enemy").size()
	print("[Director] musuh terdaftar: ", _registered)


func _process(delta: float) -> void:
	if _triggered:
		return

	if _clear_timer >= 0.0:
		_clear_timer -= delta
		if _clear_timer <= 0.0:
			_triggered = true
			print("[Director] stage selesai, memicu ending cutscene")
			get_tree().change_scene_to_file(ENDING_SCENE)
		return

	if _registered <= 0:
		return

	if get_tree().get_nodes_in_group("enemy").is_empty():
		_clear_timer = DELAY_AFTER_CLEAR
