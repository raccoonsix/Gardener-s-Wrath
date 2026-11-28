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
