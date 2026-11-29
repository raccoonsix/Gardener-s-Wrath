class_name SeedPickup
extends Area2D
## A seed lying on the ground. Walk over it and it is added to your seeds
## (calls Player.add_seeds(seed_id, amount), which forwards to FarmPlotManager.add_seeds).
## Created by SeedSpawner from code. Set seed_id / amount / texture BEFORE add_child.
## If it is not collected within `lifetime` seconds it blinks and disappears (0 = never).

signal collected(seed_id: String, amount: int)

@export var seed_id: String = "popping_corn"
@export var amount: int = 1
@export var texture: Texture2D          # optional art; a coloured seed is drawn if empty
@export var hframes: int = 1            # if the texture is a strip, how many frames (frame 0 is shown)
@export var sprite_scale: float = 1.0
@export var lifetime: float = 25.0
@export var blink_time: float = 4.0     # how long it blinks before disappearing
@export_flags_2d_physics var player_mask: int = 1 # layer the Player is on
@export var pickup_radius: float = 11.0
@export var bob_height: float = 2.0

# Colours used by the drawn fallback seed (one per seed type)
const SEED_COLORS := {
	"popping_corn": Color("ffd23f"),
	"hot_potato": Color("c98a55"),
	"volt_berry": Color("9b4dff"),
}

var _age: float = 0.0
var _taken: bool = false
var _sprite: Sprite2D


func _ready() -> void:
	collision_layer = 0
	collision_mask = player_mask

	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = pickup_radius
	shape.shape = circle
	add_child(shape)

	if texture != null:
		_sprite = Sprite2D.new()
		_sprite.texture = texture
		_sprite.hframes = maxi(1, hframes)
		_sprite.frame = 0
		_sprite.scale = Vector2.ONE * sprite_scale
		_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		add_child(_sprite)

	# Pop in
	scale = Vector2.ZERO
	var pop := create_tween()
	pop.tween_property(self, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	body_entered.connect(_on_body_entered)


func _process(delta: float) -> void:
	_age += delta
	# gentle bobbing so the seed is easy to notice
	var bob := sin(_age * 4.0) * bob_height
	if _sprite != null:
		_sprite.position.y = bob
	else:
		queue_redraw()

	if _taken or lifetime <= 0.0:
		return
	var left := lifetime - _age
	if left <= blink_time:
		modulate.a = 0.35 + 0.65 * absf(sin(_age * 10.0))
	if left <= 0.0:
		_taken = true
		set_deferred("monitoring", false)
		var fade := create_tween()
		fade.tween_property(self, "scale", Vector2.ZERO, 0.2)
		fade.tween_callback(queue_free)


func _on_body_entered(body: Node) -> void:
	if _taken or not body.has_method("add_seeds"):
		return
	if body.add_seeds(seed_id, amount):
		_taken = true
		set_deferred("monitoring", false)
		collected.emit(seed_id, amount)
		modulate.a = 1.0
		var tween := create_tween().set_parallel(true)
		tween.tween_property(self, "scale", Vector2.ONE * 1.6, 0.15)
		tween.tween_property(self, "modulate:a", 0.0, 0.15)
		tween.chain().tween_callback(queue_free)


func _draw() -> void:
	if _sprite != null:
		return
	var c: Color = SEED_COLORS.get(seed_id, Color.WHITE)
	var y := sin(_age * 4.0) * bob_height
	draw_circle(Vector2(0, 6), 4.0, Color(0, 0, 0, 0.25)) # shadow
	draw_circle(Vector2(0, y), 5.0, c)
	draw_circle(Vector2(-1.5, y - 1.5), 1.6, c.lightened(0.5))
