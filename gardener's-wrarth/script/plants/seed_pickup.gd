class_name SeedPickup
extends Area2D
## Seeds lying on the ground. Walk into them to add seeds to the player's inventory.
## Scene: just an Area2D root with this script (collision and visual are created for you).
## The player needs:  add_seeds(seed_id: String, amount: int) -> bool

signal collected

@export var seed_id: String = "hot_potato"
@export var amount: int = 2
@export_flags_2d_physics var player_mask: int = 1 # the physics layer your Player is on
@export var icon: Texture2D                       # optional picture; a drawn seed is used if empty
@export var pickup_radius: float = 12.0
@export var bob_height: float = 2.0

var _taken: bool = false
var _holder: Node2D
var _bob_tween: Tween
var _time: float = 0.0


func _ready() -> void:
	collision_layer = 0
	collision_mask = player_mask
	monitoring = true

	if get_node_or_null("CollisionShape2D") == null:
		var shape := CollisionShape2D.new()
		var circle := CircleShape2D.new()
		circle.radius = pickup_radius
		shape.shape = circle
		add_child(shape)

	_holder = Node2D.new()
	_holder.position.y = -4.0
	add_child(_holder)
	if icon != null:
		var sprite := Sprite2D.new()
		sprite.texture = icon
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_holder.add_child(sprite)
	else:
		_holder.add_child(_seed_shape(Vector2.ZERO, 3.5, Color("c9a15a")))
		_holder.add_child(_seed_shape(Vector2(5, 2), 3.0, Color("b58a45")))
		_holder.add_child(_seed_shape(Vector2(-5, 2), 3.0, Color("d8b36b")))

	_bob_tween = create_tween().set_loops()
	_bob_tween.tween_property(_holder, "position:y", -4.0 - bob_height, 0.7) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_bob_tween.tween_property(_holder, "position:y", -4.0, 0.7) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

	body_entered.connect(_on_body_entered)


func _process(delta: float) -> void:
	_time += delta
	queue_redraw()


func _seed_shape(pos: Vector2, radius: float, color: Color) -> Polygon2D:
	var poly := Polygon2D.new()
	var pts := PackedVector2Array()
	for i in 12:
		var a := TAU * i / 12.0
		pts.append(Vector2(cos(a) * radius, sin(a) * radius * 1.3))
	poly.polygon = pts
	poly.color = color
	poly.position = pos
	return poly


func _draw() -> void:
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.45))
	draw_circle(Vector2(0, 2), 7.0, Color(0, 0, 0, 0.3))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var pulse := 0.5 + 0.5 * sin(_time * 4.0)
	draw_arc(Vector2.ZERO, pickup_radius, 0.0, TAU, 24, Color(0.6, 1.0, 0.5, 0.2 + 0.3 * pulse), 1.5)


func _on_body_entered(body: Node) -> void:
	if _taken or not body.has_method("add_seeds"):
		return
	if body.add_seeds(seed_id, amount):
		_taken = true
		collected.emit()
		set_deferred("monitoring", false)
		if _bob_tween != null:
			_bob_tween.kill()
		var tw := create_tween().set_parallel(true)
		tw.tween_property(_holder, "position:y", _holder.position.y - 16.0, 0.25)
		tw.tween_property(self, "modulate:a", 0.0, 0.25)
		tw.chain().tween_callback(queue_free)
