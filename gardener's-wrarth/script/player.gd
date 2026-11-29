extends CharacterBody2D

const SPEED = 100.0
@onready var animated_sprite_2d: AnimatedSprite2D = $AnimatedSprite2D

# nyimpen arah terakhir, biar pas berhenti karakter hadap arah yang bener
var last_direction := "Down"

func _physics_process(delta: float) -> void:
	var arah := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")

	velocity = arah * SPEED
	move_and_slide()

	play_animation(arah)

func play_animation(dir: Vector2) -> void:
	# kalau nggak ada tombol ditekan -> animasi Idle
	if dir == Vector2.ZERO:
		animated_sprite_2d.play("Idle " + last_direction)
		return

	# cek lebih dominan gerak horizontal atau vertikal
	if abs(dir.x) > abs(dir.y):
		last_direction = "Right" if dir.x > 0 else "Left"
	else:
		last_direction = "Down" if dir.y > 0 else "Up"

	animated_sprite_2d.play("Walk " + last_direction)
	

const SOURCE_ID = 1

# Pojok kiri atas blok tanah bajakan di atlas
const TILLED_ORIGIN = Vector2i(16, 8)

# Ukuran 1 petak dalam jumlah tile (lebar, tinggi). SESUAIKAN!
const PLOT_SIZE = Vector2i(2, 2)

const GRASS_TILES = [
	Vector2i(21, 1), Vector2i(22, 1),
	Vector2i(22, 0), Vector2i(21, 2),
	Vector2i(24, 2), Vector2i(23, 3),
]

const TILL_RANGE = 48.0


func till_soil() -> void:
	if tilemap == null:
		return

	var cell: Vector2i = tilemap.local_to_map(tilemap.get_local_mouse_position())

	# snap ke pojok kiri atas petak
	var origin := Vector2i(
		floori(cell.x / float(PLOT_SIZE.x)) * PLOT_SIZE.x,
		floori(cell.y / float(PLOT_SIZE.y)) * PLOT_SIZE.y
	)

	# batas jarak (ke tengah petak)
	var center: Vector2 = tilemap.to_global(tilemap.map_to_local(origin))
	if global_position.distance_to(center) > TILL_RANGE:
		return

	# semua tile di petak harus rumput
	for x in PLOT_SIZE.x:
		for y in PLOT_SIZE.y:
			var c := origin + Vector2i(x, y)
			if tilemap.get_cell_source_id(c) != SOURCE_ID:
				return
			if not tilemap.get_cell_atlas_coords(c) in GRASS_TILES:
				return

	# ganti semua tile di petak
	for x in PLOT_SIZE.x:
		for y in PLOT_SIZE.y:
			tilemap.set_cell(origin + Vector2i(x, y), SOURCE_ID, TILLED_ORIGIN + Vector2i(x, y))
