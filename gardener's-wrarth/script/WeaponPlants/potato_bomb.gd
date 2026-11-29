class_name PotatoBomb
extends Node2D
## A thrown hot potato: flies in an arc, lands, flashes while the fuse burns, then
## explodes and damages every enemy in the blast radius.
## Created in code by HotPotatoWeapon, so it needs NO scene file.

signal exploded(at: Vector2)

enum State { FLYING, FUSE, EXPLODING }

# --- set by the weapon before add_child() ---
var start_position: Vector2 = Vector2.ZERO
var direction: Vector2 = Vector2.RIGHT
var damage: int = 40
var shooter: Node = null
var sprite_sheet: Texture2D
var sheet_frames: int = 4
var sprite_scale: float = 0.6
var throw_distance: float = 110.0
var flight_time: float = 0.5
var arc_height: float = 28.0
var fuse_time: float = 0.5
var explosion_radius: float = 48.0
var explosion_mask: int = 2 # physics layers the blast hurts (your enemies are on layer 2)

const DRAW_TIME := 0.35  # how long the blast ring is drawn
const TOTAL_BOOM_TIME := 0.9

var _state: State = State.FLYING
var _t: float = 0.0
var _boom_time: float = 0.0
var _lift: float = 0.0
var _start: Vector2
var _target: Vector2
var _body: Node2D
var _sprite: AnimatedSprite2D


func _ready() -> void:
	global_position = start_position
	_start = start_position
	_target = start_position + direction * throw_distance
	z_index = 5
	_build_visual()


func _build_visual() -> void:
	_body = Node2D.new()
	_body.position.y = -6.0
	add_child(_body)
	if sprite_sheet == null:
		return
	var frame_w := sprite_sheet.get_width() / sheet_frames
	var frame_h := sprite_sheet.get_height()
	var frames := SpriteFrames.new() # already has an animation called "default"
	frames.set_animation_speed("default", 10.0)
	frames.set_animation_loop("default", true)
	for i in sheet_frames:
		var atlas := AtlasTexture.new()
		atlas.atlas = sprite_sheet
		atlas.region = Rect2(i * frame_w, 0, frame_w, frame_h)
		frames.add_frame("default", atlas)
	_sprite = AnimatedSprite2D.new()
	_sprite.sprite_frames = frames
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_sprite.scale = Vector2.ONE * sprite_scale
	_body.add_child(_sprite)
	_sprite.play("default")


func _physics_process(delta: float) -> void:
	match _state:
		State.FLYING:
			_t += delta / flight_time
			var k := minf(_t, 1.0)
			global_position = _start.lerp(_target, k)
			_lift = sin(k * PI) * arc_height
			_body.position.y = -_lift - 6.0
			_body.rotation += delta * 10.0 # tumbling through the air
			if k >= 1.0:
				_state = State.FUSE
				_t = 0.0
				_lift = 0.0
				_body.position.y = -6.0
				_body.rotation = 0.0
		State.FUSE:
			_t += delta
			# flash red and swell faster as the fuse burns down
			var pulse := 0.5 + 0.5 * sin(_t * (14.0 + 20.0 * _t / maxf(fuse_time, 0.01)))
			modulate = Color.WHITE.lerp(Color(1.7, 0.5, 0.4), pulse)
			scale = Vector2.ONE * (1.0 + 0.12 * pulse)
			if _t >= fuse_time:
				_explode()
		State.EXPLODING:
			_boom_time += delta
			if _boom_time >= TOTAL_BOOM_TIME:
				queue_free()
	queue_redraw()


func _explode() -> void:
	_state = State.EXPLODING
	_body.visible = false
	modulate = Color.WHITE
	scale = Vector2.ONE

	# Area damage: every body inside the blast circle on the enemy layer
	var shape := CircleShape2D.new()
	shape.radius = explosion_radius
	var params := PhysicsShapeQueryParameters2D.new()
	params.shape = shape
	params.transform = Transform2D(0.0, global_position)
	params.collision_mask = explosion_mask
	params.collide_with_bodies = true
	params.collide_with_areas = false
	var already_hit := {}
	for hit in get_world_2d().direct_space_state.intersect_shape(params, 32):
		var body: Object = hit["collider"]
		if body == shooter or already_hit.has(body.get_instance_id()):
			continue
		already_hit[body.get_instance_id()] = true
		if body.has_method("take_damage"):
			body.take_damage(damage)

	_spawn_fire_burst()
	exploded.emit(global_position)


func _spawn_fire_burst() -> void:
	var burst := CPUParticles2D.new()
	burst.one_shot = true
	burst.amount = 36
	burst.lifetime = 0.6
	burst.explosiveness = 1.0
	burst.direction = Vector2.UP
	burst.spread = 180.0
	burst.gravity = Vector2(0, 120)
	burst.initial_velocity_min = 50.0
	burst.initial_velocity_max = 130.0
	burst.scale_amount_min = 2.0
	burst.scale_amount_max = 4.5
	var g := Gradient.new()
	g.set_color(0, Color(1.0, 0.95, 0.5, 1.0))
	g.set_color(1, Color(0.25, 0.0, 0.0, 0.0))
	g.add_point(0.45, Color(1.0, 0.4, 0.05, 0.9))
	burst.color_ramp = g
	add_child(burst)
	burst.emitting = true


func _draw() -> void:
	match _state:
		State.FLYING, State.FUSE:
			# ground shadow (shrinks as the potato rises)
			var s := 1.0 - 0.4 * (_lift / maxf(arc_height, 0.01))
			draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.45))
			draw_circle(Vector2.ZERO, 7.0 * s, Color(0, 0, 0, 0.3))
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			if _sprite == null: # no sprite sheet set: simple fallback potato
				draw_circle(Vector2(0, -_lift - 6.0), 6.0, Color("a8693a"))
				draw_circle(Vector2(0, -_lift - 13.0), 1.5, Color("b967ff"))
		State.EXPLODING:
			var k := clampf(_boom_time / DRAW_TIME, 0.0, 1.0)
			if k < 1.0:
				var r := explosion_radius * (1.0 - pow(1.0 - k, 3.0))
				draw_circle(Vector2.ZERO, r, Color(1.0, 0.55, 0.1, 0.55 * (1.0 - k)))
				draw_circle(Vector2.ZERO, r * 0.6, Color(1.0, 0.9, 0.4, 0.7 * (1.0 - k)))
				draw_arc(Vector2.ZERO, r, 0.0, TAU, 40, Color(1.0, 0.8, 0.3, 1.0 - k), 2.0)
