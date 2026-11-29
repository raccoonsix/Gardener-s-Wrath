class_name WeaponPickup
extends Area2D
## A corn weapon lying on the ground. Walk over it to equip it.

@export var weapon_data: Dictionary = {"damage": 6, "fire_rate": 4.0, "ammo": 30}
@export var bob_height: float = 2.0
@export var bob_speed: float = 4.0

var _base_y: float = 0.0
var _time: float = 0.0
var _picked: bool = false

@onready var sprite: Node2D = $Sprite


func _ready() -> void:
	_base_y = sprite.position.y
	body_entered.connect(_on_body_entered)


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
