class_name WeaponPickup
extends Area2D
## A corn weapon lying on the ground. Walk over it to equip it.
## Scene needs: root Area2D (this script), child "Sprite" (AnimatedSprite2D / Sprite2D),
## child CollisionShape2D. Set the Area2D's Collision Mask to the player's layer.

## Stats given to the weapon. "durability" = how many shots it lasts.
@export var weapon_data: Dictionary = {"damage": 6, "fire_rate": 4.0, "durability": 30}
@export var bob_height: float = 2.0
@export var bob_speed: float = 4.0
@export var despawn_time: float = 0.0 # seconds before it disappears, 0 = never

var _base_y: float = 0.0
var _time: float = 0.0
var _picked: bool = false

@onready var sprite: Node2D = $Sprite


func _ready() -> void:
	_base_y = sprite.position.y
	body_entered.connect(_on_body_entered)

	if despawn_time > 0.0:
		get_tree().create_timer(despawn_time).timeout.connect(_on_despawn)


func _process(delta: float) -> void:
	_time += delta
	sprite.position.y = _base_y + sin(_time * bob_speed) * bob_height # gentle floating bob


func _on_body_entered(body: Node) -> void:
	if _picked:
		return
	var weapon := body.get_node_or_null("PopcornWeapon") as PopcornWeapon
	if weapon == null:
		return # not the player
	_picked = true
	weapon.equip(weapon_data)
	queue_free()


func _on_despawn() -> void:
	if not _picked and is_inside_tree():
		queue_free()
