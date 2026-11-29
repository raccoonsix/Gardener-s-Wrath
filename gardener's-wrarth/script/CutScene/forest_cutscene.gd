extends Node2D
## HYPED-UP in-world intro cutscene: gardener tends his plants, the forest goes silent,
## a fireball barrage burns everything, the gardener swears revenge.
##
## Scene layout (root Node2D with this script):
##   Gardener  (AnimatedSprite2D, same SpriteFrames as your player, NOT the player scene)
##   Camera2D
##   Plants    (optional Node2D, children = your corn plants / any Node2D)
##   Trees     (optional Node2D, children = tree sprites / any Node2D)
## Missing / empty Plants and Trees get placeholder shapes.
##
## Animation names used (missing ones are skipped): "Idle Down", "Idle Right", "Idle Left",
## "Walk Right", "Walk Left", "Attack Right".
## Optional audio: assign streams in the Inspector (music_calm, music_danger, sfx_impact, sfx_roar).
## Press Esc to skip.

signal finished

@export_file("*.tscn") var next_scene: String = ""
@export var title_text: String = "GARDENER'S WRATH"
@export var burn_delay: float = 0.4          # first gap between fireballs (speeds up)
@export var decorate_ground: bool = true     # darker grass patch, tufts, tilled soil
@export var sway_trees: bool = true

@export_group("Audio (optional)")
@export var music_calm: AudioStream
@export var music_danger: AudioStream
@export var sfx_impact: AudioStream
@export var sfx_roar: AudioStream

@onready var gardener: AnimatedSprite2D = $Gardener
@onready var cam: Camera2D = $Camera2D
@onready var plants_root: Node2D = get_node_or_null("Plants")
@onready var trees_root: Node2D = get_node_or_null("Trees")

var _base_zoom: Vector2
var _old_clear_color: Color
var _follow: bool = true
var _done: bool = false
var _skipped: bool = false
var _trauma: float = 0.0
var _hitstop_left: float = 0.0

var _dark: CanvasModulate
var _music: AudioStreamPlayer
var _leaves: CPUParticles2D
var _sparkles: CPUParticles2D
var _embers: CPUParticles2D
var _rays: Node2D

var _vignette: TextureRect
var _flash: ColorRect
var _top_bar: ColorRect
var _bottom_bar: ColorRect
var _caption: Label
var _fade: ColorRect
var _title: Label


func _ready() -> void:
	_old_clear_color = ProjectSettings.get_setting("rendering/environment/defaults/default_clear_color")
	RenderingServer.set_default_clear_color(Color("4a8f3f"))
	cam.make_current()
	cam.global_position = gardener.global_position
	_base_zoom = cam.zoom
	_dark = CanvasModulate.new()
	add_child(_dark)
	_music = AudioStreamPlayer.new()
	add_child(_music)
	_ensure_placeholders()
	_build_ambient()
	_build_ui()
	_play()


func _exit_tree() -> void:
	Engine.time_scale = 1.0
	RenderingServer.set_default_clear_color(_old_clear_color)


func _process(delta: float) -> void:
	if _follow:
		cam.global_position = cam.global_position.lerp(gardener.global_position, clampf(3.0 * delta, 0.0, 1.0))
	# hit-stop / slow-mo: counts REAL seconds even while Engine.time_scale is low
	if _hitstop_left > 0.0:
		_hitstop_left -= delta / maxf(Engine.time_scale, 0.001)
		if _hitstop_left <= 0.0:
			Engine.time_scale = 1.0
	# camera shake driven by "trauma"
	_trauma = move_toward(_trauma, 0.0, delta * 1.6)
	var amount := _trauma * _trauma * 14.0
	cam.offset = Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * amount


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_skipped = true
		_fade.modulate.a = 1.0
		_finish()


# ================================================================== THE STORY
func _play() -> void:
	# ------------------------------------------------ ACT 1: peaceful morning
	_fade.modulate.a = 1.0
	_play_music(music_calm)
	_anim("Idle Down")
	_set_bars(true)
	await _fade_to(0.0, 1.5)
	await _say("A quiet morning in the forest.")
	_zoom_to(1.35, 8.0)

	for plant in _children_of(plants_root):
		await _walk_to(Vector2(plant.global_position.x - 22.0, gardener.global_position.y))
		await _water(plant)
		_hop(6.0)
		await _wait(0.2)

	_anim("Idle Down")
	await _say("Grow strong, little ones.", "Gardener")
	await _wait(0.8)

	# ------------------------------------------------ ACT 2: something is wrong
	_follow = false
	_anim("Idle Right")
	_music.stop() # sudden silence
	await _wait(0.9)
	_emote("?")
	_spawn_crows()
	_add_trauma(0.3)
	create_tween().tween_property(_rays, "modulate:a", 0.0, 2.0)
	create_tween().tween_property(_dark, "color", Color(0.55, 0.38, 0.38), 3.0)
	_vignette_to(Color(0.5, 0.0, 0.0, 0.55), 2.5)
	_sparkles.emitting = false
	_leaves.speed_scale = 2.5
	await _say("...The birds went quiet.", "Gardener", 0.6)

	_play_music(music_danger)
	_embers.emitting = true
	_flash_screen(Color(1.0, 0.2, 0.1), 0.35, 0.5)
	_emote("!", Color(1.0, 0.4, 0.3))
	_hop(10.0)
	_add_trauma(0.6)
	await _wait(0.7)

	var targets: Array[Node2D] = []
	targets.append_array(_children_of(trees_root))
	targets.append_array(_children_of(plants_root))
	targets.sort_custom(func(a: Node2D, b: Node2D) -> bool: return a.global_position.x > b.global_position.x)
	_cam_move_to(_center_of(targets), 1.2)
	_zoom_to(0.95, 1.2)
	await _wait(1.3)

	# fireball barrage, getting faster and faster
	var gap := burn_delay
	for t in targets:
		_strike(t.global_position, t)
		await _wait(gap)
		gap = maxf(0.12, gap - 0.02)
	await _wait(1.0)

	# the big one lands right next to the gardener
	_cam_move_to(gardener.global_position + Vector2(40, 0), 0.6)
	_zoom_to(1.4, 0.6)
	_strike(gardener.global_position + Vector2(55, 6), null, true)
	await _wait(0.67)
	_knockback()
	await _wait(1.6)

	# ------------------------------------------------ ACT 3: loss and the vow
	_music.stop()
	_cam_move_to(gardener.global_position, 1.4)
	_zoom_to(1.9, 2.0)
	_shake(gardener, "offset", 1.5, 1.5) # trembling
	await _wait(1.6)
	await _say("No... no, no...", "Gardener")
	await _say("Everything I grew... gone.", "Gardener")

	# anger rises
	create_tween().tween_property(gardener, "modulate", Color(1.0, 0.4, 0.4), 0.8)
	_vignette_to(Color(0.9, 0.0, 0.0, 0.75), 1.0)
	_zoom_to(2.3, 1.2)
	_add_trauma(0.7)
	_anim("Attack Right")
	_play_sfx(sfx_roar)
	_ring(gardener.global_position, Color(1.0, 0.3, 0.1, 0.9), 8.0, 140.0, 0.8, 4.0, 0.0)
	_flash_screen(Color(1.0, 0.3, 0.2), 0.45, 0.5)
	await _wait(0.6)
	_anim("Idle Right")
	await _say("They'll pay for this.", "Gardener")

	_hitstop(1.4, 0.3) # slow-motion on the oath
	_flash_screen(Color(1.0, 0.3, 0.2), 0.5, 0.6)
	_add_trauma(0.8)
	await _say("I swear it... on every seed they burned.", "Gardener", 1.8)

	await _fade_to(1.0, 1.2)
	await _show_title()
	_finish()


# ================================================================== ACTIONS
func _walk_to(target: Vector2) -> void:
	var dist := gardener.global_position.distance_to(target)
	if dist < 2.0:
		return
	_anim("Walk Right" if target.x > gardener.global_position.x else "Walk Left")
	var duration := dist / 55.0
	create_tween().tween_property(gardener, "global_position", target, duration)
	await _wait(duration)
	_anim("Idle Right")


func _water(plant: Node2D) -> void:
	_anim("Idle Right")
	var drops := _make_water()
	add_child(drops)
	drops.global_position = plant.global_position + Vector2(-8, -24)
	drops.emitting = true
	create_tween().tween_callback(drops.queue_free).set_delay(1.2)

	var gs := gardener.scale
	var tw := create_tween()
	tw.tween_property(gardener, "scale", gs * Vector2(1.06, 0.9), 0.2)
	tw.tween_property(gardener, "scale", gs, 0.2)

	var ps := plant.scale
	plant.scale = ps * 0.75
	create_tween().tween_property(plant, "scale", ps, 0.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	await _wait(0.9)


## A warning ring, then a fireball crashes down onto `land`.
func _strike(land: Vector2, target: Node2D = null, big: bool = false) -> void:
	if _skipped:
		return
	_ring(land, Color(1.0, 0.25, 0.1, 0.9), 34.0 if not big else 60.0, 10.0, 0.35, 2.0, 0.9)
	await _wait(0.35)

	var ball := _make_fire(26, 0.35)
	ball.gravity = Vector2.ZERO
	ball.scale_amount_min = 3.0
	ball.scale_amount_max = 6.0 if not big else 9.0
	ball.emission_sphere_radius = 8.0
	add_child(ball)
	ball.global_position = land + Vector2(260, -380)
	create_tween().tween_property(ball, "global_position", land, 0.3).set_ease(Tween.EASE_IN)
	await _wait(0.3)
	ball.queue_free()

	_impact(land, big)
	if is_instance_valid(target):
		_ignite(target)
	else:
		var fire := _make_fire(34, 1.0)
		add_child(fire)
		fire.global_position = land


func _impact(pos: Vector2, big: bool) -> void:
	if _skipped:
		return
	var burst := CPUParticles2D.new()
	burst.one_shot = true
	burst.amount = 70 if big else 28
	burst.lifetime = 0.7
	burst.explosiveness = 1.0
	burst.direction = Vector2.UP
	burst.spread = 180.0
	burst.gravity = Vector2(0, 140)
	burst.initial_velocity_min = 50.0
	burst.initial_velocity_max = 170.0 if big else 110.0
	burst.scale_amount_min = 2.0
	burst.scale_amount_max = 5.0
	burst.color_ramp = _ramp(Color(1.0, 0.95, 0.5, 1.0), Color(1.0, 0.4, 0.05, 0.9), Color(0.2, 0.0, 0.0, 0.0))
	burst.z_index = 25
	add_child(burst)
	burst.global_position = pos
	burst.emitting = true
	create_tween().tween_callback(burst.queue_free).set_delay(1.5)

	var smoke := CPUParticles2D.new()
	smoke.one_shot = true
	smoke.amount = 12
	smoke.lifetime = 1.4
	smoke.explosiveness = 0.8
	smoke.direction = Vector2.UP
	smoke.spread = 40.0
	smoke.gravity = Vector2(0, -15)
	smoke.initial_velocity_min = 10.0
	smoke.initial_velocity_max = 28.0
	smoke.scale_amount_min = 4.0
	smoke.scale_amount_max = 8.0
	smoke.color_ramp = _ramp(Color(0.35, 0.3, 0.3, 0.7), Color(0.2, 0.2, 0.2, 0.5), Color(0.1, 0.1, 0.1, 0.0))
	smoke.z_index = 22
	add_child(smoke)
	smoke.global_position = pos
	smoke.emitting = true
	create_tween().tween_callback(smoke.queue_free).set_delay(2.2)

	_ring(pos, Color(1.0, 0.75, 0.3, 0.9), 10.0, 95.0 if big else 48.0, 0.45, 3.0, 0.0)
	_flash_screen(Color(1.0, 0.85, 0.6), 0.8 if big else 0.22, 0.3)
	_add_trauma(0.95 if big else 0.35)
	_hitstop(0.12 if big else 0.04, 0.05)
	_play_sfx(sfx_impact, 0.0, 0.75 if big else randf_range(0.9, 1.2))


func _ignite(target: Node2D) -> void:
	var fire := _make_fire(26, 0.9)
	add_child(fire)
	fire.global_position = target.global_position + Vector2(0, -6)
	if target.get_parent() == plants_root:
		var s := target.scale
		var tp := create_tween()
		tp.tween_property(target, "scale", s * 1.3, 0.12)
		tp.tween_property(target, "scale", Vector2(s.x, 0.1), 1.8)
		tp.tween_callback(target.queue_free)
		create_tween().tween_property(target, "modulate", Color(0.12, 0.08, 0.08), 1.4)
	else:
		create_tween().tween_property(target, "modulate", Color(0.2, 0.14, 0.14), 1.8)


func _knockback() -> void:
	gardener.modulate = Color(2.5, 2.2, 2.0)
	create_tween().tween_property(gardener, "modulate", Color(0.9, 0.75, 0.75), 0.5)
	create_tween().tween_property(gardener, "global_position", gardener.global_position + Vector2(-24, 3), 0.3) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_anim("Idle Right")


func _hop(height: float = 10.0) -> void:
	var base_y := gardener.position.y
	var tw := create_tween()
	tw.tween_property(gardener, "position:y", base_y - height, 0.12).set_ease(Tween.EASE_OUT)
	tw.tween_property(gardener, "position:y", base_y, 0.12).set_ease(Tween.EASE_IN)


func _emote(symbol: String, color: Color = Color.WHITE) -> void:
	var l := Label.new()
	l.text = symbol
	l.add_theme_font_size_override("font_size", 20)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 6)
	l.modulate = color
	l.z_index = 30
	l.pivot_offset = Vector2(6, 10)
	add_child(l)
	l.global_position = gardener.global_position + Vector2(-5, -44)
	l.scale = Vector2.ZERO
	var tw := create_tween()
	tw.tween_property(l, "scale", Vector2(1.5, 1.5), 0.15).set_trans(Tween.TRANS_BACK)
	tw.tween_interval(0.9)
	tw.tween_property(l, "modulate:a", 0.0, 0.2)
	tw.tween_callback(l.queue_free)


func _spawn_crows() -> void:
	var trees := _children_of(trees_root)
	for i in 9:
		var crow := Polygon2D.new()
		crow.polygon = PackedVector2Array([Vector2(-5, 0), Vector2(0, -3), Vector2(5, 0), Vector2(0, 2)])
		crow.color = Color(0.05, 0.05, 0.08)
		crow.z_index = 18
		var from := gardener.global_position
		if not trees.is_empty():
			from = trees.pick_random().global_position
		from += Vector2(randf_range(-20, 20), -40)
		add_child(crow)
		crow.global_position = from
		var move := crow.create_tween()
		move.tween_property(crow, "global_position", from + Vector2(randf_range(-420, -260), randf_range(-320, -200)), 1.8) \
				.set_delay(randf_range(0.0, 0.5)).set_ease(Tween.EASE_IN)
		move.tween_callback(crow.queue_free)
		var flap := crow.create_tween().set_loops(14)
		flap.tween_property(crow, "scale:y", 0.3, 0.07)
		flap.tween_property(crow, "scale:y", 1.0, 0.07)


# ================================================================== CAMERA & TIME
func _zoom_to(factor: float, duration: float) -> void:
	create_tween().tween_property(cam, "zoom", _base_zoom * factor, duration).set_trans(Tween.TRANS_SINE)


func _cam_move_to(pos: Vector2, duration: float) -> void:
	create_tween().tween_property(cam, "global_position", pos, duration) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func _add_trauma(amount: float) -> void:
	_trauma = minf(1.0, _trauma + amount)


## Freeze / slow-mo for `real_seconds` of REAL time.
func _hitstop(real_seconds: float, time_scale: float = 0.05) -> void:
	if _skipped:
		return
	Engine.time_scale = time_scale
	_hitstop_left = real_seconds


func _shake(node: Node, prop: String, strength: float, duration: float) -> void:
	var base: Vector2 = node.get(prop)
	var tw := create_tween()
	for i in int(duration / 0.04):
		var off := Vector2(randf_range(-strength, strength), randf_range(-strength, strength))
		tw.tween_property(node, prop, base + off, 0.04)
	tw.tween_property(node, prop, base, 0.04)


# ================================================================== SMALL HELPERS
func _anim(anim_name: String) -> void:
	if gardener.sprite_frames and gardener.sprite_frames.has_animation(anim_name):
		gardener.play(anim_name)


func _center_of(nodes: Array[Node2D]) -> Vector2:
	if nodes.is_empty():
		return gardener.global_position
	var sum := Vector2.ZERO
	for n in nodes:
		sum += n.global_position
	return sum / nodes.size()


func _children_of(root: Node) -> Array[Node2D]:
	var out: Array[Node2D] = []
	if root:
		for c in root.get_children():
			if c is Node2D:
				out.append(c)
	return out


func _wait(seconds: float) -> void:
	if _skipped:
		return
	var tw := create_tween()
	tw.tween_interval(seconds)
	await tw.finished


func _fade_to(alpha: float, duration: float) -> void:
	create_tween().tween_property(_fade, "modulate:a", alpha, duration)
	await _wait(duration)


func _say(text: String, speaker: String = "", hold: float = 1.3) -> void:
	_caption.text = (speaker + ": " + text) if speaker != "" else text
	_caption.visible_ratio = 0.0
	var type_time := maxf(0.3, float(_caption.text.length()) / 30.0)
	create_tween().tween_property(_caption, "visible_ratio", 1.0, type_time)
	await _wait(type_time + hold)


func _flash_screen(color: Color, alpha: float, duration: float) -> void:
	_flash.color = color
	_flash.modulate.a = alpha
	create_tween().tween_property(_flash, "modulate:a", 0.0, duration)


func _vignette_to(color: Color, duration: float) -> void:
	create_tween().tween_property(_vignette, "modulate", color, duration)


func _show_title() -> void:
	_caption.text = ""
	_title.text = title_text
	_title.visible = true
	_title.pivot_offset = _title.size / 2.0
	_title.scale = Vector2(1.5, 1.5)
	_title.modulate.a = 0.0
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_title, "modulate:a", 1.0, 0.5)
	tw.tween_property(_title, "scale", Vector2.ONE, 0.8).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_add_trauma(0.6)
	await _wait(3.0)
	create_tween().tween_property(_title, "modulate:a", 0.0, 0.8)
	await _wait(0.9)


func _finish() -> void:
	if _done:
		return
	_done = true
	Engine.time_scale = 1.0
	RenderingServer.set_default_clear_color(_old_clear_color)
	finished.emit()
	if next_scene != "":
		get_tree().change_scene_to_file(next_scene)


# ================================================================== AUDIO
func _play_music(stream: AudioStream) -> void:
	if stream == null:
		return
	_music.stream = stream
	_music.play()


func _play_sfx(stream: AudioStream, volume_db: float = 0.0, pitch: float = 1.0) -> void:
	if stream == null:
		return
	var p := AudioStreamPlayer.new()
	p.stream = stream
	p.volume_db = volume_db
	p.pitch_scale = pitch
	add_child(p)
	p.finished.connect(p.queue_free)
	p.play()


# ================================================================== PARTICLES & SHAPES
func _ramp(c0: Color, c1: Color, c2: Color) -> Gradient:
	var g := Gradient.new()
	g.set_color(0, c0)
	g.set_color(1, c2)
	g.add_point(0.45, c1)
	return g


func _make_fire(amount: int, life: float) -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.amount = amount
	p.lifetime = life
	p.direction = Vector2.UP
	p.spread = 25.0
	p.gravity = Vector2(0, -30)
	p.initial_velocity_min = 15.0
	p.initial_velocity_max = 35.0
	p.scale_amount_min = 2.0
	p.scale_amount_max = 4.0
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 6.0
	p.color_ramp = _ramp(Color(1.0, 0.95, 0.4, 1.0), Color(1.0, 0.35, 0.05, 0.9), Color(0.25, 0.0, 0.0, 0.0))
	p.z_index = 20
	p.emitting = true
	return p


func _make_water() -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.amount = 12
	p.lifetime = 0.5
	p.one_shot = true
	p.explosiveness = 0.7
	p.direction = Vector2.DOWN
	p.spread = 20.0
	p.gravity = Vector2(0, 160)
	p.initial_velocity_min = 10.0
	p.initial_velocity_max = 30.0
	p.scale_amount_min = 1.5
	p.scale_amount_max = 2.5
	p.color = Color(0.4, 0.7, 1.0)
	p.z_index = 20
	return p


## Expanding / shrinking ring (shockwaves and warning markers).
func _ring(pos: Vector2, color: Color, from_radius: float, to_radius: float,
		duration: float, width: float = 3.0, end_alpha: float = 0.0) -> void:
	var ring := Line2D.new()
	var pts := PackedVector2Array()
	for i in 28:
		var a := TAU * float(i) / 28.0
		pts.append(Vector2(cos(a), sin(a)) * 10.0)
	ring.points = pts
	ring.closed = true
	ring.width = width
	ring.default_color = color
	ring.z_index = 24
	add_child(ring)
	ring.global_position = pos
	ring.scale = Vector2.ONE * (from_radius / 10.0)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(ring, "scale", Vector2.ONE * (to_radius / 10.0), duration) \
			.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(ring, "modulate:a", end_alpha, duration)
	tw.chain().tween_callback(ring.queue_free)


# ================================================================== AMBIENT LIFE
func _build_ambient() -> void:
	# falling leaves (they become wind-whipped later)
	_leaves = CPUParticles2D.new()
	_leaves.amount = 70
	_leaves.lifetime = 6.0
	_leaves.preprocess = 5.0
	_leaves.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	_leaves.emission_rect_extents = Vector2(520, 6)
	_leaves.position = Vector2(0, -260)
	_leaves.direction = Vector2(0.3, 1.0)
	_leaves.spread = 20.0
	_leaves.gravity = Vector2(10, 25)
	_leaves.initial_velocity_min = 8.0
	_leaves.initial_velocity_max = 20.0
	_leaves.angular_velocity_min = -90.0
	_leaves.angular_velocity_max = 90.0
	_leaves.scale_amount_min = 1.5
	_leaves.scale_amount_max = 3.0
	_leaves.color_ramp = _ramp(Color("8fd14f"), Color(0.7, 0.8, 0.3, 1.0), Color(0.85, 0.64, 0.25, 0.0))
	_leaves.z_index = 15
	cam.add_child(_leaves)

	# glowing sun motes
	_sparkles = CPUParticles2D.new()
	_sparkles.amount = 24
	_sparkles.lifetime = 3.0
	_sparkles.preprocess = 3.0
	_sparkles.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	_sparkles.emission_rect_extents = Vector2(260, 140)
	_sparkles.direction = Vector2.UP
	_sparkles.spread = 180.0
	_sparkles.gravity = Vector2.ZERO
	_sparkles.initial_velocity_min = 2.0
	_sparkles.initial_velocity_max = 6.0
	_sparkles.scale_amount_min = 1.0
	_sparkles.scale_amount_max = 2.0
	var sg := Gradient.new()
	sg.set_color(0, Color(1.0, 0.95, 0.5, 0.0))
	sg.set_color(1, Color(1.0, 0.95, 0.5, 0.0))
	sg.add_point(0.5, Color(1.0, 0.95, 0.5, 0.9))
	_sparkles.color_ramp = sg
	_sparkles.z_index = 15
	cam.add_child(_sparkles)

	# embers blown in from the right (start off)
	_embers = CPUParticles2D.new()
	_embers.amount = 60
	_embers.lifetime = 3.0
	_embers.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	_embers.emission_rect_extents = Vector2(10, 220)
	_embers.position = Vector2(380, 0)
	_embers.direction = Vector2(-1.0, -0.3)
	_embers.spread = 30.0
	_embers.gravity = Vector2(-20, -25)
	_embers.initial_velocity_min = 40.0
	_embers.initial_velocity_max = 90.0
	_embers.scale_amount_min = 1.5
	_embers.scale_amount_max = 3.0
	_embers.color_ramp = _ramp(Color(1.0, 0.9, 0.3, 1.0), Color(1.0, 0.4, 0.05, 0.9), Color(0.3, 0.0, 0.0, 0.0))
	_embers.z_index = 26
	_embers.emitting = false
	cam.add_child(_embers)

	# light shafts through the trees
	_rays = Node2D.new()
	_rays.z_index = 12
	for i in 3:
		var beam := Polygon2D.new()
		var x := -140.0 + i * 130.0
		beam.polygon = PackedVector2Array([
			Vector2(x, -220), Vector2(x + 34, -220), Vector2(x + 120, 120), Vector2(x + 70, 120)])
		beam.color = Color(1.0, 0.95, 0.6, 0.10)
		_rays.add_child(beam)
	add_child(_rays)
	_rays.global_position = gardener.global_position + Vector2(60, 0)

	if sway_trees:
		for tree in _children_of(trees_root):
			var amp := randf_range(0.015, 0.035)
			var tw := tree.create_tween().set_loops()
			tw.tween_property(tree, "rotation", amp, randf_range(1.2, 2.0)).set_trans(Tween.TRANS_SINE)
			tw.tween_property(tree, "rotation", -amp, randf_range(1.2, 2.0)).set_trans(Tween.TRANS_SINE)


# ================================================================== UI
func _build_ui() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 10
	add_child(layer)

	# dark edges (vignette), tinted red as the story gets angrier
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0))
	g.set_color(1, Color(1, 1, 1, 1))
	g.add_point(0.55, Color(1, 1, 1, 0))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	gt.width = 256
	gt.height = 256
	_vignette = TextureRect.new()
	_vignette.texture = gt
	_vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	_vignette.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_vignette.stretch_mode = TextureRect.STRETCH_SCALE
	_vignette.modulate = Color(0, 0, 0, 0.45)
	_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_vignette)

	_flash = ColorRect.new()
	_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash.color = Color.WHITE
	_flash.modulate.a = 0.0
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_flash)

	_top_bar = ColorRect.new()
	_top_bar.color = Color.BLACK
	_top_bar.anchor_right = 1.0
	_top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_top_bar)

	var skip_hint := Label.new()
	skip_hint.text = "Esc to skip"
	skip_hint.anchor_right = 1.0
	skip_hint.offset_right = -10.0
	skip_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	skip_hint.modulate = Color(1, 1, 1, 0.5)
	_top_bar.add_child(skip_hint)

	_bottom_bar = ColorRect.new()
	_bottom_bar.color = Color.BLACK
	_bottom_bar.anchor_top = 1.0
	_bottom_bar.anchor_bottom = 1.0
	_bottom_bar.anchor_right = 1.0
	_bottom_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_bottom_bar)

	_caption = Label.new()
	_caption.set_anchors_preset(Control.PRESET_FULL_RECT)
	_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_caption.add_theme_font_size_override("font_size", 22)
	_caption.text = ""
	_bottom_bar.add_child(_caption)

	_fade = ColorRect.new()
	_fade.color = Color.BLACK
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_fade)

	_title = Label.new()
	_title.set_anchors_preset(Control.PRESET_FULL_RECT)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_title.add_theme_font_size_override("font_size", 64)
	_title.add_theme_color_override("font_color", Color(1.0, 0.55, 0.15))
	_title.add_theme_color_override("font_outline_color", Color(0.45, 0.0, 0.0))
	_title.add_theme_constant_override("outline_size", 12)
	_title.visible = false
	layer.add_child(_title)


func _set_bars(show_bars: bool) -> void:
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_top_bar, "offset_bottom", 64.0 if show_bars else 0.0, 1.0)
	tw.tween_property(_bottom_bar, "offset_top", -80.0 if show_bars else 0.0, 1.0)


# ================================================================== PLACEHOLDER WORLD
func _ensure_placeholders() -> void:
	var origin := gardener.global_position

	if decorate_ground:
		var ground := Node2D.new()
		ground.z_index = -5
		add_child(ground)
		ground.global_position = origin
		var patch := ColorRect.new()
		patch.color = Color("3f7f36")
		patch.position = Vector2(-230, -80)
		patch.size = Vector2(660, 190)
		ground.add_child(patch)
		var soil := ColorRect.new()
		soil.color = Color("5a3b22")
		soil.position = Vector2(30, -6)
		soil.size = Vector2(170, 26)
		ground.add_child(soil)
		for i in 70:
			var tuft := ColorRect.new()
			tuft.color = Color("3a7a32").lerp(Color("5da64a"), randf())
			tuft.size = Vector2(randi_range(2, 3), randi_range(3, 5))
			tuft.position = Vector2(randf_range(-220, 410), randf_range(-70, 100))
			ground.add_child(tuft)

	if trees_root == null:
		trees_root = Node2D.new()
		trees_root.name = "Trees"
		trees_root.z_index = -1
		add_child(trees_root)
	if trees_root.get_child_count() == 0:
		var spots: Array[Vector2] = []
		for i in 11:
			spots.append(Vector2(-110 + i * 55, -48 - (i % 3) * 10))
		spots.append(Vector2(-40, 70))
		spots.append(Vector2(110, 78))
		spots.append(Vector2(260, 72))
		for spot in spots:
			trees_root.add_child(_placeholder_tree(origin + spot))

	if plants_root == null:
		plants_root = Node2D.new()
		plants_root.name = "Plants"
		add_child(plants_root)
	if plants_root.get_child_count() == 0:
		for i in 4:
			plants_root.add_child(_placeholder_plant(origin + Vector2(50 + i * 38, 6)))


func _placeholder_tree(pos: Vector2) -> Node2D:
	var tree := Node2D.new()
	tree.position = pos
	var s := randf_range(0.85, 1.2)
	tree.scale = Vector2(s, s)
	var shade := randf() * 0.15
	var shadow := ColorRect.new()
	shadow.color = Color(0, 0, 0, 0.25)
	shadow.position = Vector2(-12, 11)
	shadow.size = Vector2(24, 6)
	tree.add_child(shadow)
	var trunk := ColorRect.new()
	trunk.color = Color("5a3a1e")
	trunk.position = Vector2(-3, -4)
	trunk.size = Vector2(6, 18)
	tree.add_child(trunk)
	var layers := [
		[Color("1c5428"), Vector2(-16, -28), Vector2(32, 26)],
		[Color("256a32"), Vector2(-12, -38), Vector2(24, 16)],
		[Color("2f8040"), Vector2(-7, -44), Vector2(14, 10)],
	]
	for l in layers:
		var crown := ColorRect.new()
		crown.color = (l[0] as Color).darkened(shade)
		crown.position = l[1]
		crown.size = l[2]
		tree.add_child(crown)
	return tree


func _placeholder_plant(pos: Vector2) -> Node2D:
	var plant := Node2D.new()
	plant.position = pos
	var stalk := ColorRect.new()
	stalk.color = Color("3fa34d")
	stalk.position = Vector2(-2, -10)
	stalk.size = Vector2(4, 10)
	plant.add_child(stalk)
	for lx in [-7.0, 2.0]:
		var leaf := ColorRect.new()
		leaf.color = Color("56c25f")
		leaf.position = Vector2(lx, -8)
		leaf.size = Vector2(5, 3)
		plant.add_child(leaf)
	var cob := ColorRect.new()
	cob.color = Color("f2c230")
	cob.position = Vector2(-4, -20)
	cob.size = Vector2(8, 11)
	plant.add_child(cob)
	return plant
