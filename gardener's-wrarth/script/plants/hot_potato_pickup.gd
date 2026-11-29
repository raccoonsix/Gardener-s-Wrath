class_name HotPotatoPickup
extends Area2D
## A hot potato lying on the ground. Walk into it to get the Hot Potato weapon.
## Scene: just an Area2D root with this script (the collision circle and sprite are
## created automatically). Drag your potato sprite sheet into "Sprite Sheet".
##
## The player needs a function:  give_weapon(id: String, data: Dictionary) -> bool
## (see player_weapon_patch.txt).

signal collected

@export var weapon_id: String = "hot_potato"
@export var durability: int = 5 # how many throws this potato gives
@export var damage: int = 40
@export_flags_2d_physics var player_mask: int = 1 # the physics layer your Player is on

@export_group("Look")
@export var sprite_sheet: Texture2D
@export var sheet_frames: int = 4
@export var sprite_scale: float = 0.8
@export var pickup_radius: float = 14.0
@export var bob_height: float = 3.0

var _taken: bool = false
var _holder: Node2D
var _bob_tween: Tween
var _time: float = 0.0


func _ready() -> void:
	collision_layer = 0 # the pickup is not an obstacle
	collision_mask = player_mask
	monitoring = true

	if get_node_or_null("CollisionShape2D") == null:
		var shape := CollisionShape2D.new()
		var circle := CircleShape2D.new()
		circle.radius = pickup_radius
		shape.shape = circle
		add_child(shape)

	_holder = Node2D.new()
	_holder.position.y = -6.0
	add_child(_holder)
	_build_visual()

	_bob_tween = create_tween().set_loops()
	_bob_tween.tween_property(_holder, "position:y", -6.0 - bob_height, 0.6) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_bob_tween.tween_property(_holder, "position:y", -6.0, 0.6) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

	body_entered.connect(_on_body_entered)


func _process(delta: float) -> void:
	_time += delta
	queue_redraw()


func _build_visual() -> void:
	if sprite_sheet == null:
		# fallback: a simple potato shape so the pickup is still visible
		_holder.add_child(_circle_poly(6.0, Color("a8693a")))
		var fuse := _circle_poly(1.5, Color("b967ff"))
		fuse.position = Vector2(0, -8)
		_holder.add_child(fuse)
		return
	var frame_w := sprite_sheet.get_width() / sheet_frames
	var frame_h := sprite_sheet.get_height()
	var frames := SpriteFrames.new()
	frames.set_animation_speed("default", 8.0)
	frames.set_animation_loop("default", true)
	for i in sheet_frames:
		var atlas := AtlasTexture.new()
		atlas.atlas = sprite_sheet
		atlas.region = Rect2(i * frame_w, 0, frame_w, frame_h)
		frames.add_frame("default", atlas)
	var sprite := AnimatedSprite2D.new()
	sprite.sprite_frames = frames
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sprite.scale = Vector2.ONE * sprite_scale
	_holder.add_child(sprite)
	sprite.play("default")


func _circle_poly(radius: float, color: Color) -> Polygon2D:
	var poly := Polygon2D.new()
	var pts := PackedVector2Array()
	for i in 16:
		var a := TAU * i / 16.0
		pts.append(Vector2(cos(a), sin(a)) * radius)
	poly.polygon = pts
	poly.color = color
	return poly


# ground shadow and a pulsing ring so the player notices it
func _draw() -> void:
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.45))
	draw_circle(Vector2(0, 2), 7.0, Color(0, 0, 0, 0.3))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var pulse := 0.5 + 0.5 * sin(_time * 4.0)
	draw_arc(Vector2.ZERO, pickup_radius + 2.0, 0.0, TAU, 28,
			Color(1.0, 0.7, 0.2, 0.25 + 0.35 * pulse), 1.5)


func _on_body_entered(body: Node) -> void:
	if _taken or not body.has_method("give_weapon"):
		return
	if body.give_weapon(weapon_id, {"damage": damage, "durability": durability}):
		_taken = true
		collected.emit()
		_collect_effect()


func _collect_effect() -> void:
	set_deferred("monitoring", false)
	if _bob_tween != null:
		_bob_tween.kill()
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_holder, "position:y", _holder.position.y - 18.0, 0.25)
	tw.tween_property(_holder, "scale", Vector2(1.5, 1.5), 0.25)
	tw.tween_property(self, "modulate:a", 0.0, 0.25)
	tw.chain().tween_callback(queue_free)
