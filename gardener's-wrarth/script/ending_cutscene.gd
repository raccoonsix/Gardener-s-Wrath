extends Node2D
## HYPED-UP in-world ENDING cutscene ("The Last Harvest").
## Last demon falls, the plants awaken, the Merchant reveals the portal is YOUR harvest,
## the demons say goodbye, the player drags the gardener home (interactive), and the
## story ends in a sunny garden with one tiny ember-glowing sprout.
##
## Scene layout (root Node2D with this script):
##   Gardener  (AnimatedSprite2D, same SpriteFrames as your player, NOT the player scene)
##   Camera2D
##   Plants    (optional Node2D, children = your plants; LAST child = Chrono Dandelion)
##   Trees     (optional Node2D, children = tree sprites / any Node2D)
##   Merchant  (optional Node2D / AnimatedSprite2D)
##   Portal    (optional Node2D, shown when the portal opens)
## Missing / empty nodes get placeholder shapes. Demons use placeholders unless you
## assign demon_scenes (any Node2D scenes) in the Inspector.
##
## Animation names used (missing ones are skipped): "Idle Down", "Idle Right", "Idle Left",
## "Walk Right", "Walk Left", "Attack Right". The Merchant uses "Walk Left" / "Idle Right".
## Optional audio: assign streams in the Inspector.
## Press Esc to skip.

signal finished

@export_file("*.tscn") var next_scene: String = ""
@export var end_text: String = "THE END"
@export var end_subtext: String = "Thank you for playing."
@export var portal_offset: Vector2 = Vector2(300, 0)     # portal position relative to the gardener's start
@export var home_offset: Vector2 = Vector2(0, 1400)      # where the "home garden" is built (off-screen)
@export var auto_walk_after: float = 5.0                 # gardener walks by himself if the player doesn't drag
@export var decorate_ground: bool = true
@export var sway_trees: bool = true
@export var demon_scenes: Array[PackedScene] = []

@export_group("Audio (optional)")
@export var music_ashlands: AudioStream
@export var music_calm: AudioStream
@export var music_home: AudioStream
@export var sfx_impact: AudioStream
@export var sfx_chime: AudioStream
@export var sfx_portal: AudioStream
@export var sfx_pop: AudioStream
@export var sfx_meow: AudioStream

const DRAG_SPEED: float = 70.0

@onready var gardener: AnimatedSprite2D = $Gardener
@onready var cam: Camera2D = $Camera2D
@onready var plants_root: Node2D = get_node_or_null("Plants")
@onready var trees_root: Node2D = get_node_or_null("Trees")
@onready var merchant: Node2D = get_node_or_null("Merchant")
@onready var portal: Node2D = get_node_or_null("Portal")

var _base_zoom: Vector2
var _old_clear_color: Color
var _origin: Vector2
var _home_origin: Vector2
var _gardener_scale: Vector2
var _portal_scale: Vector2 = Vector2.ONE
var _follow: bool = true
var _done: bool = false
var _skipped: bool = false
var _trauma: float = 0.0
var _hitstop_left: float = 0.0
var _time: float = 0.0

var _drag_enabled: bool = false
var _drag_target: Vector2
var _idle_time: float = 0.0

var _seed: Node2D
var _cat: Node2D
var _window: ColorRect
var _seed_follow: bool = false
var _demons: Array[Node2D] = []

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
var _hint: Label
var _fade: ColorRect
var _title: Label
var _subtitle: Label


func _ready() -> void:
	_old_clear_color = ProjectSettings.get_setting("rendering/environment/defaults/default_clear_color")
	RenderingServer.set_default_clear_color(Color("3a0f0f")) # the Ashlands
	cam.make_current()
	cam.global_position = gardener.global_position
	_base_zoom = cam.zoom
	_origin = gardener.global_position
	_home_origin = _origin + home_offset
	_gardener_scale = gardener.scale
	_dark = CanvasModulate.new()
	_dark.color = Color(0.85, 0.5, 0.5)
	add_child(_dark)
	_music = AudioStreamPlayer.new()
	add_child(_music)
	_ensure_placeholders()
	_build_home()
	_build_ambient()
	_build_ui()
	_play()


func _exit_tree() -> void:
	Engine.time_scale = 1.0
	RenderingServer.set_default_clear_color(_old_clear_color)


func _process(delta: float) -> void:
	_time += delta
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
	# interactive walking
	if _drag_enabled and not _skipped:
		_update_drag(delta)
	# the little seed floats above the gardener's head
	if _seed_follow and is_instance_valid(_seed):
		_seed.global_position = gardener.global_position + Vector2(0.0, -30.0 + sin(_time * 4.0) * 2.0)
	# hint pulse
	if _hint.visible:
		_hint.modulate.a = 0.65 + 0.35 * sin(_time * 4.0)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_skipped = true
		_fade.modulate.a = 1.0
		_finish()


# ================================================================== THE STORY
func _play() -> void:
	var plants: Array[Node2D] = _children_of(plants_root)
	var portal_pos: Vector2 = _origin + portal_offset

	# ------------------------------------------------ ACT 1: the last wave falls
	_fade.modulate.a = 1.0
	_play_music(music_ashlands)
	_set_bars(true)
	_embers.emitting = true
	gardener.modulate = Color(0.9, 0.75, 0.75)
	_anim("Idle Right")
	_zoom_to(1.25, 12.0)
	await _fade_to(0.0, 1.5)
	await _wait(0.6)

	# the very last demon turns to dust
	_impact(_origin + Vector2(130, 6), false)
	_hitstop(0.25, 0.1)
	await _wait(0.9)
	_music.stop() # sudden silence
	await _wait(1.4)
	_shake(gardener, "offset", 0.6, 1.0) # exhausted
	await _say("...", "", 0.5)
	_hop(3.0)
	await _say("...Is it over?", "Gardener")
	await _wait(0.5)

	# ------------------------------------------------ ACT 2: the plants awaken
	_follow = false
	_play_music(music_calm)
	create_tween().tween_property(_dark, "color", Color(1.0, 0.75, 0.7), 3.0)
	_vignette_to(Color(0.3, 0.0, 0.0, 0.35), 3.0)
	_cam_move_to(_center_of(plants) + Vector2(0, -6), 1.5)
	_zoom_to(1.5, 2.0)
	await _say("They've been with me since the very first seed.")

	var glow_colors: Array[Color] = [
		Color(1.0, 0.3, 0.3), Color(0.5, 0.8, 1.0), Color(1.0, 0.85, 0.3),
		Color(0.5, 1.0, 0.5), Color(1.0, 0.95, 0.7)]
	for i in plants.size():
		var c: Color = glow_colors[i % glow_colors.size()]
		if i == plants.size() - 1:
			c = Color(1.0, 0.95, 0.7)
		_awaken(plants[i], c, i)
		await _wait(0.5)
	await _wait(0.4)

	# Chrono Dandelion: time slows, petals rise, embers freeze mid-air
	if not plants.is_empty():
		_chrono_petals(plants[plants.size() - 1])
	_hitstop(1.4, 0.25)
	var ember_tw := create_tween()
	ember_tw.tween_property(_embers, "speed_scale", 0.1, 0.4)
	ember_tw.tween_interval(1.0)
	ember_tw.tween_property(_embers, "speed_scale", 1.0, 0.8)
	_add_trauma(0.3)
	await _say("Every buff, every mutation... they never gave up on me.")
	await _wait(0.4)

	# ------------------------------------------------ ACT 3: the Merchant's secret
	var stand_pos: Vector2 = portal_pos + Vector2(-70, 14)
	merchant.global_position = stand_pos + Vector2(220, 0)
	merchant.visible = true
	_cam_move_to(_origin + Vector2(190, 0), 1.2)
	_zoom_to(1.2, 1.2)
	await _node_walk(merchant, stand_pos, 45.0, "Walk Left", "Idle Right")
	_emote("!", Color(1.0, 0.9, 0.4))
	_hop(5.0)
	await _say("Well, well. Impressive harvest.", "Merchant")
	await _say("You kept asking where the portal home was. I never sold you a map, did I?", "Merchant")
	await _say("That's because you've been growing it this whole time.", "Merchant", 1.6)
	await _say("The Ashlands don't open doors for visitors. But for an anomaly with a green thumb? They make an exception.", "Merchant", 2.0)

	# ------------------------------------------------ ACT 4: the demons' farewell
	_cam_move_to(_origin + Vector2(300, 0), 1.2)
	_zoom_to(0.95, 1.2)
	_spawn_demons()
	await _wait(1.6)
	_add_trauma(0.25)
	await _say("They were never really your enemies. They just wanted to know what was growing in their soil.", "Merchant", 2.2)
	await _demons_farewell()
	await _say("...Maybe the Ashlands were just lonely.", "", 1.5)

	# ------------------------------------------------ ACT 5: the portal (interactive)
	_follow = true
	_open_portal(portal_pos)
	await _wait(2.0)
	_zoom_to(1.4, 1.5)
	_show_hint("Hold LEFT MOUSE and drag to walk home")
	if not plants.is_empty():
		var chrono: Node2D = plants[plants.size() - 1]
		await _drag_to(chrono.global_position + Vector2(-22, 0), 14.0)
		await _pick_seed(chrono)
		await _say("Take one with you. A souvenir. Plant it somewhere sunny.", "Merchant", 1.6)
		await _say("And Gardener... thanks for being my best customer.", "Merchant", 1.8)
	await _drag_to(portal_pos, 12.0)
	_hide_hint()

	# ------------------------------------------------ ACT 6: through the portal
	_drag_enabled = false
	_anim("Walk Right")
	var enter := create_tween().set_parallel(true)
	enter.tween_property(gardener, "global_position", portal_pos + Vector2(6, 0), 0.9)
	enter.tween_property(gardener, "scale", _gardener_scale * 0.3, 0.9)
	enter.tween_property(gardener, "modulate:a", 0.0, 0.9)
	_ring(portal_pos, Color(1.0, 0.95, 0.7, 0.9), 10.0, 140.0, 0.9, 4.0, 0.0)
	_add_trauma(0.5)
	await _wait(0.8)
	_flash_screen(Color.WHITE, 1.0, 1.6)
	await _wait(0.5)
	_music.stop()
	_teleport_home()
	await _wait(0.9)

	# ------------------------------------------------ ACT 7: home
	_play_music(music_home)
	_set_bars(true)
	_anim("Idle Down")
	_spawn_birds()
	_spawn_butterflies()
	await _wait(0.6)

	# soft landing: the portal swirls shut behind him
	_arrival_portal(gardener.global_position + Vector2(-16, 0))
	var land := create_tween().set_parallel(true)
	land.tween_property(gardener, "scale", _gardener_scale, 0.7).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	land.tween_property(gardener, "modulate:a", 1.0, 0.5)
	await _wait(0.9)
	_puff(gardener.global_position + Vector2(0, -8), Color(0.5, 0.45, 0.45)) # soot shaken off
	_shake(gardener, "offset", 1.0, 0.5)
	_emote("...", Color(0.9, 0.9, 0.9))
	await _wait(0.8)
	_hop(4.0)
	await _say("Cut grass. Sunlight. Birdsong.", "", 1.3)

	# one slow look around
	_anim("Idle Left")
	await _wait(0.6)
	_anim("Idle Right")
	await _wait(0.6)
	_anim("Idle Down")
	_emote("?", Color(1.0, 0.95, 0.7))
	await _say("No ash. No smoke. Just... quiet.", "", 1.5)

	# sunlight washes the soot away
	create_tween().tween_property(gardener, "modulate", Color.WHITE, 3.0)
	_puff(gardener.global_position + Vector2(0, -10), Color(1.0, 0.95, 0.6))
	await _say("Even my clothes still smell like embers.", "", 1.5)

	# the cat trots over
	await _node_walk(_cat, gardener.global_position + Vector2(28, 5), 60.0, "", "")
	_emote("!", Color(1.0, 0.9, 0.5))
	await _wait(0.6)
	_play_sfx(sfx_meow)
	_hop_node(_cat, 5.0)
	_emote("♥", Color(1.0, 0.5, 0.6))
	await _say("Hey, you. Did you wait for me?", "Gardener", 1.4)

	# the cottage: the window glows, chimney smoke curls up
	_follow = false
	_cam_move_to(_home_origin + Vector2(130, -70), 1.6)
	_zoom_to(1.1, 1.6)
	await _wait(1.4)
	_light_window()
	await _say("Home. Everything is exactly where I left it.", "", 1.8)
	_follow = true
	_zoom_to(1.3, 1.2)

	await _say("On a beautiful day, with the sun shining brightly...", "", 1.4)
	_hop(7.0)
	_emote("♪", Color(1.0, 0.9, 0.4))
	await _say("...it's a perfect day for gardening.", "", 1.6)

	# plant the souvenir (flowers bloom wherever he steps)
	var plot_pos: Vector2 = _home_origin + Vector2(36, 8)
	_node_walk(_cat, plot_pos + Vector2(18, 6), 50.0, "", "")
	await _walk_blooming(Vector2(plot_pos.x - 20.0, plot_pos.y))
	_anim("Idle Right")
	await _wait(0.3)
	if is_instance_valid(_seed):
		_seed_follow = false
		var seed_tw := create_tween()
		seed_tw.tween_property(_seed, "global_position", plot_pos + Vector2(0, -4), 0.5)
		await _wait(0.5)
		_seed.queue_free()
	var sprout := _placeholder_sprout(plot_pos)
	add_child(sprout)
	sprout.scale = Vector2.ZERO
	create_tween().tween_property(sprout, "scale", Vector2.ONE, 0.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	await _wait(0.4)
	await _water(sprout)

	# he sets the watering can down next to the sprout
	var can := ColorRect.new()
	can.color = Color("7f95a8")
	can.size = Vector2(6, 4)
	can.z_index = 2
	add_child(can)
	can.global_position = plot_pos + Vector2(-16, 5)

	# the sprout glows like an ember and goes "pop"
	var ember := _make_glow(Color(1.0, 0.5, 0.15))
	sprout.add_child(ember)
	ember.position = Vector2(0, -8)
	create_tween().tween_property(sprout, "scale", Vector2(1.6, 1.6), 0.6).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	_puff(plot_pos + Vector2(0, -8), Color(1.0, 0.8, 0.3))
	_play_sfx(sfx_pop)
	_hop(5.0)
	_hop_node(_cat, 4.0) # the cat is curious about the glow
	_emote("♥", Color(1.0, 0.5, 0.6))
	await _wait(1.2)

	# pull back to the whole garden, the Merchant waves from the clouds
	_follow = false
	_cam_move_to(_home_origin + Vector2(20, -30), 6.0)
	_zoom_to(0.85, 6.0)
	_cloud_merchant()
	await _say("The Ashlands taught me how to fight.", "", 1.6)
	await _say("But my garden taught me how to come home.", "", 2.2)

	await _fade_to(1.0, 1.5)
	await _show_end()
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


## Generic walker for the Merchant (or anything else).
func _node_walk(node: Node2D, target: Vector2, speed: float, walk_anim: String, idle_anim: String) -> void:
	var dist := node.global_position.distance_to(target)
	if dist < 2.0:
		return
	var sprite := node as AnimatedSprite2D
	if sprite and sprite.sprite_frames and sprite.sprite_frames.has_animation(walk_anim):
		sprite.play(walk_anim)
	var duration := dist / speed
	create_tween().tween_property(node, "global_position", target, duration)
	await _wait(duration)
	if sprite and sprite.sprite_frames and sprite.sprite_frames.has_animation(idle_anim):
		sprite.play(idle_anim)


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


## A plant lights up in its own color, with a chime that climbs in pitch.
func _awaken(plant: Node2D, color: Color, index: int) -> void:
	var glow := _make_glow(color)
	plant.add_child(glow)
	glow.position = Vector2(0, -8)
	plant.modulate = Color(1.0 + color.r, 1.0 + color.g, 1.0 + color.b)
	create_tween().tween_property(plant, "modulate", Color(1.15, 1.15, 1.15), 1.2)
	var s := plant.scale
	var tw := create_tween()
	tw.tween_property(plant, "scale", s * 1.25, 0.15)
	tw.tween_property(plant, "scale", s, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_ring(plant.global_position, Color(color.r, color.g, color.b, 0.9), 6.0, 42.0, 0.8, 2.0, 0.0)
	_play_sfx(sfx_chime, -4.0, 1.0 + index * 0.12)
	_add_trauma(0.12)


func _chrono_petals(plant: Node2D) -> void:
	var petals := CPUParticles2D.new()
	petals.one_shot = true
	petals.amount = 28
	petals.lifetime = 3.0
	petals.explosiveness = 0.9
	petals.direction = Vector2.UP
	petals.spread = 60.0
	petals.gravity = Vector2(0, -6)
	petals.initial_velocity_min = 12.0
	petals.initial_velocity_max = 40.0
	petals.angular_velocity_min = -120.0
	petals.angular_velocity_max = 120.0
	petals.scale_amount_min = 1.5
	petals.scale_amount_max = 3.0
	petals.color_ramp = _ramp(Color(1.0, 0.98, 0.85, 1.0), Color(1.0, 0.9, 0.5, 0.9), Color(1.0, 0.9, 0.5, 0.0))
	petals.z_index = 27
	add_child(petals)
	petals.global_position = plant.global_position + Vector2(0, -12)
	petals.emitting = true
	create_tween().tween_callback(petals.queue_free).set_delay(4.0)
	_ring(plant.global_position, Color(1.0, 0.9, 0.5, 0.9), 8.0, 90.0, 1.2, 3.0, 0.0)
	_flash_screen(Color(1.0, 0.95, 0.7), 0.35, 0.8)


func _spawn_demons() -> void:
	var spots: Array[Vector2] = [
		Vector2(260, -45), Vector2(290, 35), Vector2(320, -55),
		Vector2(350, 40), Vector2(380, -15), Vector2(270, 70)]
	for i in spots.size():
		var d: Node2D
		if demon_scenes.size() > 0:
			var packed: PackedScene = demon_scenes[i % demon_scenes.size()]
			d = packed.instantiate() as Node2D
		if d == null:
			d = _placeholder_demon(i)
		add_child(d)
		d.z_index = 2
		d.global_position = _origin + spots[i] + Vector2(60, 0)
		d.modulate.a = 0.0
		var tw := create_tween().set_parallel(true)
		tw.tween_property(d, "modulate:a", 1.0, 0.8).set_delay(i * 0.2)
		tw.tween_property(d, "global_position", _origin + spots[i], 0.8).set_delay(i * 0.2)
		_demons.append(d)


## Skitter Imp hops, Brute nods, Cinder-Spitter fires a firework, Wraith waves and blinks. Then they fade to embers.
func _demons_farewell() -> void:
	for i in _demons.size():
		var d: Node2D = _demons[i]
		if not is_instance_valid(d):
			continue
		var base_y := d.position.y
		match i % 6:
			0, 1: # imps: restless hopping
				var hop := d.create_tween().set_loops(3)
				hop.tween_property(d, "position:y", base_y - 8.0, 0.1)
				hop.tween_property(d, "position:y", base_y, 0.1)
			2: # brute: slow nod
				var nod := d.create_tween()
				nod.tween_property(d, "rotation", 0.15, 0.4)
				nod.tween_property(d, "rotation", 0.0, 0.4)
			3: # spitter: harmless firework
				_firework(d.global_position + Vector2(0, -10))
			4: # wraith: wave + blink
				var blink := d.create_tween().set_loops(3)
				blink.tween_property(d, "modulate:a", 0.15, 0.12)
				blink.tween_property(d, "modulate:a", 1.0, 0.12)
			_:
				_hop_node(d, 6.0)
		await _wait(0.45)
	await _wait(1.2)

	for d in _demons:
		if not is_instance_valid(d):
			continue
		_puff(d.global_position + Vector2(0, -8), Color(1.0, 0.45, 0.1))
		create_tween().tween_property(d, "modulate:a", 0.0, 0.8)
	_play_sfx(sfx_chime, -2.0, 0.7)
	await _wait(1.2)
	for d in _demons:
		if is_instance_valid(d):
			d.queue_free()
	_demons.clear()


func _hop_node(node: Node2D, height: float) -> void:
	var base_y := node.position.y
	var tw := node.create_tween()
	tw.tween_property(node, "position:y", base_y - height, 0.12).set_ease(Tween.EASE_OUT)
	tw.tween_property(node, "position:y", base_y, 0.12).set_ease(Tween.EASE_IN)


func _firework(pos: Vector2) -> void:
	var ball := _make_fire(14, 0.4)
	ball.gravity = Vector2.ZERO
	add_child(ball)
	ball.global_position = pos
	create_tween().tween_property(ball, "global_position", pos + Vector2(0, -150), 0.7).set_ease(Tween.EASE_OUT)
	create_tween().tween_callback(ball.queue_free).set_delay(0.75)
	await _wait(0.7)
	_puff(pos + Vector2(0, -150), Color(1.0, 0.7, 0.2))
	_ring(pos + Vector2(0, -150), Color(1.0, 0.75, 0.3, 0.9), 6.0, 60.0, 0.6, 2.0, 0.0)
	_play_sfx(sfx_impact, -8.0, 1.4)


func _open_portal(pos: Vector2) -> void:
	portal.global_position = pos
	portal.visible = true
	portal.scale = Vector2.ZERO
	create_tween().tween_property(portal, "scale", _portal_scale, 1.4) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_ring(pos, Color(1.0, 0.95, 0.7, 0.9), 8.0, 120.0, 1.2, 4.0, 0.0)
	_ring(pos, Color(1.0, 0.8, 0.4, 0.8), 8.0, 80.0, 0.9, 3.0, 0.0)
	_flash_screen(Color(1.0, 0.95, 0.75), 0.7, 1.0)
	_add_trauma(0.5)
	_play_sfx(sfx_portal)
	# the Ashlands warm up into sunlight
	_embers.emitting = false
	_sparkles.emitting = true
	_rays.global_position = pos + Vector2(-40, 0)
	create_tween().tween_property(_rays, "modulate:a", 1.0, 2.5)
	create_tween().tween_property(_dark, "color", Color(1.0, 0.92, 0.8), 3.0)
	_vignette_to(Color(1.0, 0.85, 0.4, 0.25), 3.0)


func _pick_seed(plant: Node2D) -> void:
	_anim("Idle Right")
	var gs := gardener.scale
	var tw := create_tween()
	tw.tween_property(gardener, "scale", gs * Vector2(1.06, 0.9), 0.2)
	tw.tween_property(gardener, "scale", gs, 0.2)
	_seed = Node2D.new()
	_seed.z_index = 30
	var body := ColorRect.new()
	body.color = Color(1.0, 0.92, 0.55)
	body.position = Vector2(-2, -3)
	body.size = Vector2(4, 6)
	_seed.add_child(body)
	var halo := _make_glow(Color(1.0, 0.9, 0.5))
	_seed.add_child(halo)
	add_child(_seed)
	_seed.global_position = plant.global_position + Vector2(0, -12)
	_ring(plant.global_position, Color(1.0, 0.9, 0.5, 0.9), 6.0, 40.0, 0.6, 2.0, 0.0)
	_play_sfx(sfx_chime, -2.0, 1.5)
	var fly := create_tween()
	fly.tween_property(_seed, "global_position", gardener.global_position + Vector2(0, -30), 0.7) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await _wait(0.8)
	_seed_follow = true
	_emote("!", Color(1.0, 0.9, 0.4))
	await _wait(0.6)


func _teleport_home() -> void:
	var home_spawn: Vector2 = _home_origin + Vector2(-60, 0)
	RenderingServer.set_default_clear_color(Color("78c85f"))
	_dark.color = Color.WHITE
	_vignette.modulate = Color(1.0, 0.95, 0.6, 0.18)
	_embers.emitting = false
	_sparkles.emitting = true
	_rays.global_position = home_spawn + Vector2(60, 0)
	_rays.modulate.a = 1.0
	_leaves.color_ramp = _ramp(Color("8fd14f"), Color(0.7, 0.85, 0.3, 1.0), Color(0.9, 0.8, 0.3, 0.0))
	gardener.global_position = home_spawn
	gardener.scale = _gardener_scale * 0.3
	gardener.modulate = Color(0.75, 0.7, 0.7, 0.0) # sooty, fades in
	_follow = true
	cam.global_position = home_spawn
	cam.zoom = _base_zoom * 1.3
	_hide_hint()


## Walk, leaving a trail of tiny flowers in his footsteps (ash to bloom).
func _walk_blooming(target: Vector2) -> void:
	var dist := gardener.global_position.distance_to(target)
	if dist < 2.0:
		return
	_anim("Walk Right" if target.x > gardener.global_position.x else "Walk Left")
	var duration := dist / 55.0
	create_tween().tween_property(gardener, "global_position", target, duration)
	var t := 0.0
	while t < duration and not _skipped:
		await _wait(0.2)
		t += 0.2
		_bloom(gardener.global_position + Vector2(0, 8))
	_anim("Idle Right")


func _bloom(pos: Vector2) -> void:
	var petal_colors: Array[Color] = [Color("ff7aa8"), Color("ffe066"), Color("ffffff"), Color("a58bff")]
	var f := Node2D.new()
	f.z_index = 1
	var stem := ColorRect.new()
	stem.color = Color("3fa34d")
	stem.position = Vector2(0, -3)
	stem.size = Vector2(1, 4)
	f.add_child(stem)
	var head := ColorRect.new()
	head.color = petal_colors[randi() % petal_colors.size()]
	head.position = Vector2(-1, -6)
	head.size = Vector2(3, 3)
	f.add_child(head)
	add_child(f)
	f.global_position = pos + Vector2(randf_range(-3, 3), randf_range(-2, 2))
	f.scale = Vector2.ZERO
	create_tween().tween_property(f, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## A small portal swirl at the arrival point that shrinks away behind him.
func _arrival_portal(pos: Vector2) -> void:
	var swirl := _circle_poly(14.0, Color(1.0, 0.95, 0.75, 0.95), Vector2.ZERO)
	swirl.z_index = 1
	add_child(swirl)
	swirl.global_position = pos
	var tw := create_tween().set_parallel(true)
	tw.tween_property(swirl, "scale", Vector2(0.05, 0.05), 1.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tw.tween_property(swirl, "modulate:a", 0.0, 1.6)
	tw.chain().tween_callback(swirl.queue_free)
	_ring(pos, Color(1.0, 0.95, 0.7, 0.8), 14.0, 44.0, 0.9, 2.0, 0.0)
	_puff(pos, Color(1.0, 0.9, 0.5))
	_play_sfx(sfx_portal, -6.0, 0.6)


func _light_window() -> void:
	if _window == null:
		return
	create_tween().tween_property(_window, "color", Color("ffd870"), 1.2)
	_ring(_window.global_position + Vector2(5, 4), Color(1.0, 0.85, 0.4, 0.8), 4.0, 36.0, 1.0, 2.0, 0.0)
	_play_sfx(sfx_chime, -6.0, 1.2)


func _spawn_butterflies() -> void:
	var cols: Array[Color] = [Color("ffe066"), Color("ff9ac4"), Color("9fd8ff"), Color("ffffff"), Color("ffb066")]
	for i in 5:
		var b := Node2D.new()
		b.z_index = 19
		for side in [-1.0, 1.0]:
			var wing := Polygon2D.new()
			wing.polygon = PackedVector2Array([Vector2(0, 0), Vector2(side * 4.0, -3), Vector2(side * 4.0, 2)])
			wing.color = cols[i % cols.size()]
			b.add_child(wing)
		add_child(b)
		b.global_position = _home_origin + Vector2(randf_range(-100, 160), randf_range(-60, 80))
		var flap := b.create_tween().set_loops()
		flap.tween_property(b, "scale:x", 0.3, 0.08)
		flap.tween_property(b, "scale:x", 1.0, 0.08)
		var wander := b.create_tween().set_loops()
		for k in 5:
			wander.tween_property(b, "global_position",
					_home_origin + Vector2(randf_range(-120, 180), randf_range(-70, 90)),
					randf_range(1.6, 2.6)).set_trans(Tween.TRANS_SINE)


# ================================================================== INTERACTIVE WALK
func _drag_to(target: Vector2, radius: float = 10.0) -> void:
	_drag_target = target
	_idle_time = 0.0
	_drag_enabled = true
	while not _skipped and gardener.global_position.distance_to(target) > radius:
		await get_tree().process_frame
	_drag_enabled = false
	_anim("Idle Right")


func _update_drag(delta: float) -> void:
	var dest: Vector2 = gardener.global_position
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		dest = get_global_mouse_position()
		_idle_time = 0.0
	else:
		_idle_time += delta
		if _idle_time > auto_walk_after:
			dest = _drag_target # gentle auto-walk so the scene never stalls
	if dest.distance_to(gardener.global_position) > 3.0:
		var dir: Vector2 = (dest - gardener.global_position).normalized()
		gardener.global_position += dir * DRAG_SPEED * delta
		gardener.global_position.x = clampf(gardener.global_position.x, _origin.x - 40.0, _origin.x + portal_offset.x + 40.0)
		gardener.global_position.y = clampf(gardener.global_position.y, _origin.y - 70.0, _origin.y + 70.0)
		_anim("Walk Right" if dir.x >= 0.0 else "Walk Left")
	else:
		_anim("Idle Right")


func _show_hint(text: String) -> void:
	_hint.text = text
	_hint.visible = true


func _hide_hint() -> void:
	_hint.visible = false


# ================================================================== FX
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

	_ring(pos, Color(1.0, 0.75, 0.3, 0.9), 10.0, 95.0 if big else 48.0, 0.45, 3.0, 0.0)
	_flash_screen(Color(1.0, 0.85, 0.6), 0.8 if big else 0.22, 0.3)
	_add_trauma(0.95 if big else 0.35)
	_hitstop(0.12 if big else 0.04, 0.05)
	_play_sfx(sfx_impact, 0.0, 0.75 if big else randf_range(0.9, 1.2))


## Soft puff of colored sparks (farewells, pop, souvenirs).
func _puff(pos: Vector2, color: Color) -> void:
	var p := CPUParticles2D.new()
	p.one_shot = true
	p.amount = 22
	p.lifetime = 0.9
	p.explosiveness = 1.0
	p.direction = Vector2.UP
	p.spread = 180.0
	p.gravity = Vector2(0, -20)
	p.initial_velocity_min = 15.0
	p.initial_velocity_max = 60.0
	p.scale_amount_min = 1.5
	p.scale_amount_max = 3.5
	p.color_ramp = _ramp(color.lightened(0.5), color, Color(color.r, color.g, color.b, 0.0))
	p.z_index = 26
	add_child(p)
	p.global_position = pos
	p.emitting = true
	create_tween().tween_callback(p.queue_free).set_delay(1.4)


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


func _spawn_birds() -> void:
	for i in 8:
		var bird := Polygon2D.new()
		bird.polygon = PackedVector2Array([Vector2(-5, 0), Vector2(0, -3), Vector2(5, 0), Vector2(0, 2)])
		bird.color = Color(1.0, 1.0, 1.0).lerp(Color(0.6, 0.8, 1.0), randf())
		bird.z_index = 18
		var from: Vector2 = _home_origin + Vector2(randf_range(-220, -120), randf_range(-60, 40))
		add_child(bird)
		bird.global_position = from
		var move := bird.create_tween()
		move.tween_property(bird, "global_position", from + Vector2(randf_range(380, 520), randf_range(-240, -140)), 3.2) \
				.set_delay(randf_range(0.0, 1.0)).set_ease(Tween.EASE_IN_OUT)
		move.tween_callback(bird.queue_free)
		var flap := bird.create_tween().set_loops(30)
		flap.tween_property(bird, "scale:y", 0.3, 0.09)
		flap.tween_property(bird, "scale:y", 1.0, 0.09)


## The Merchant drifts across the sky on a fluffy cloud and waves goodbye.
## Drawn in SCREEN space (CanvasLayer) so the camera pan/zoom can't mess up its path.
func _cloud_merchant() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 5 # above the world, below the cinematic bars
	add_child(layer)
	var holder := Node2D.new()
	holder.scale = Vector2(3.0, 3.0) # chunky pixel look
	layer.add_child(holder)
	var vs: Vector2 = get_viewport_rect().size
	holder.position = Vector2(-100.0, vs.y * 0.22)

	var bob := Node2D.new()
	holder.add_child(bob)

	# cloud: soft blue underside, then white puffs on top
	var puffs: Array = [
		[Vector2(-18, 2), 10.0], [Vector2(-6, -5), 13.0], [Vector2(8, -3), 12.0],
		[Vector2(20, 3), 9.0], [Vector2(0, 5), 11.0]]
	for puff in puffs:
		bob.add_child(_circle_poly(puff[1] as float, Color(0.78, 0.87, 1.0, 0.95), (puff[0] as Vector2) + Vector2(0, 3)))
	for puff in puffs:
		bob.add_child(_circle_poly(puff[1] as float, Color(1.0, 1.0, 1.0, 0.97), puff[0] as Vector2))

	# the Merchant: cloak, face, hat, little cart
	var cloak := Polygon2D.new()
	cloak.polygon = PackedVector2Array([Vector2(-6, -8), Vector2(6, -8), Vector2(8, 0), Vector2(-8, 0)])
	cloak.color = Color("4b2e83")
	cloak.position = Vector2(-4, -14)
	bob.add_child(cloak)
	var face := ColorRect.new()
	face.color = Color("e8c9a0")
	face.position = Vector2(-7, -21)
	face.size = Vector2(6, 5)
	bob.add_child(face)
	var hat := ColorRect.new()
	hat.color = Color("2e1b55")
	hat.position = Vector2(-9, -25)
	hat.size = Vector2(10, 4)
	bob.add_child(hat)
	var cart := ColorRect.new()
	cart.color = Color("6b4528")
	cart.position = Vector2(6, -16)
	cart.size = Vector2(14, 9)
	bob.add_child(cart)
	var wheel := ColorRect.new()
	wheel.color = Color("2a1a10")
	wheel.position = Vector2(10, -8)
	wheel.size = Vector2(6, 3)
	bob.add_child(wheel)

	# waving arm (pivot at the shoulder)
	var arm := Node2D.new()
	arm.position = Vector2(-9, -19)
	var arm_rect := ColorRect.new()
	arm_rect.color = Color("4b2e83")
	arm_rect.position = Vector2(-1, -9)
	arm_rect.size = Vector2(2, 9)
	arm.add_child(arm_rect)
	bob.add_child(arm)
	var wave := arm.create_tween().set_loops()
	wave.tween_property(arm, "rotation", -0.7, 0.25)
	wave.tween_property(arm, "rotation", 0.2, 0.25)

	# gentle floating
	var float_tw := bob.create_tween().set_loops()
	float_tw.tween_property(bob, "position:y", -2.0, 0.9).set_trans(Tween.TRANS_SINE)
	float_tw.tween_property(bob, "position:y", 2.0, 0.9).set_trans(Tween.TRANS_SINE)

	# little sparkles trailing behind the cloud
	var trail := _make_glow(Color(1.0, 0.95, 0.6))
	trail.amount = 14
	trail.gravity = Vector2(-10, 4)
	trail.position = Vector2(-26, 4)
	bob.add_child(trail)

	# glide across the sky, then clean up
	var move := create_tween()
	move.tween_property(holder, "position", Vector2(vs.x + 100.0, vs.y * 0.14), 10.0) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	move.tween_callback(layer.queue_free)


func _circle_poly(radius: float, color: Color, pos: Vector2) -> Polygon2D:
	var poly := Polygon2D.new()
	var pts := PackedVector2Array()
	for i in 16:
		var a := TAU * float(i) / 16.0
		pts.append(Vector2(cos(a), sin(a)) * radius)
	poly.polygon = pts
	poly.color = color
	poly.position = pos
	return poly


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


func _show_end() -> void:
	_caption.text = ""
	_title.text = end_text
	_subtitle.text = end_subtext
	_title.visible = true
	_subtitle.visible = true
	_title.pivot_offset = _title.size / 2.0
	_title.scale = Vector2(1.4, 1.4)
	_title.modulate.a = 0.0
	_subtitle.modulate.a = 0.0
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_title, "modulate:a", 1.0, 0.8)
	tw.tween_property(_title, "scale", Vector2.ONE, 1.0).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(_subtitle, "modulate:a", 1.0, 1.2).set_delay(0.8)
	await _wait(4.0)
	create_tween().tween_property(_title, "modulate:a", 0.0, 1.0)
	create_tween().tween_property(_subtitle, "modulate:a", 0.0, 1.0)
	await _wait(1.1)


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


## Gentle looping glow motes in any color (awakened plants, seed, sprout).
func _make_glow(color: Color) -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.amount = 10
	p.lifetime = 1.6
	p.direction = Vector2.UP
	p.spread = 40.0
	p.gravity = Vector2(0, -6)
	p.initial_velocity_min = 4.0
	p.initial_velocity_max = 12.0
	p.scale_amount_min = 1.0
	p.scale_amount_max = 2.2
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 5.0
	p.color_ramp = _ramp(color.lightened(0.5), color, Color(color.r, color.g, color.b, 0.0))
	p.z_index = 27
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


## Expanding / shrinking ring (shockwaves and glow markers).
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
	# falling ash (turns into leaves once we're home)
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
	_leaves.color_ramp = _ramp(Color(0.6, 0.45, 0.4, 1.0), Color(0.35, 0.25, 0.25, 0.9), Color(0.2, 0.15, 0.15, 0.0))
	_leaves.z_index = 15
	cam.add_child(_leaves)

	# glowing sun motes (off in the Ashlands)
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
	_sparkles.emitting = false
	cam.add_child(_sparkles)

	# embers drifting through the Ashlands (off until the scene starts)
	_embers = CPUParticles2D.new()
	_embers.amount = 50
	_embers.lifetime = 3.0
	_embers.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	_embers.emission_rect_extents = Vector2(10, 220)
	_embers.position = Vector2(380, 0)
	_embers.direction = Vector2(-1.0, -0.3)
	_embers.spread = 30.0
	_embers.gravity = Vector2(-20, -25)
	_embers.initial_velocity_min = 30.0
	_embers.initial_velocity_max = 70.0
	_embers.scale_amount_min = 1.5
	_embers.scale_amount_max = 3.0
	_embers.color_ramp = _ramp(Color(1.0, 0.9, 0.3, 1.0), Color(1.0, 0.4, 0.05, 0.9), Color(0.3, 0.0, 0.0, 0.0))
	_embers.z_index = 26
	_embers.emitting = false
	cam.add_child(_embers)

	# light shafts (fade in when the portal opens)
	_rays = Node2D.new()
	_rays.z_index = 12
	for i in 3:
		var beam := Polygon2D.new()
		var x := -140.0 + i * 130.0
		beam.polygon = PackedVector2Array([
			Vector2(x, -220), Vector2(x + 34, -220), Vector2(x + 120, 120), Vector2(x + 70, 120)])
		beam.color = Color(1.0, 0.95, 0.6, 0.12)
		_rays.add_child(beam)
	_rays.modulate.a = 0.0
	add_child(_rays)
	_rays.global_position = gardener.global_position + Vector2(60, 0)

	if sway_trees:
		for tree in _children_of(trees_root):
			var amp := randf_range(0.01, 0.025)
			var tw := tree.create_tween().set_loops()
			tw.tween_property(tree, "rotation", amp, randf_range(1.2, 2.0)).set_trans(Tween.TRANS_SINE)
			tw.tween_property(tree, "rotation", -amp, randf_range(1.2, 2.0)).set_trans(Tween.TRANS_SINE)


# ================================================================== UI
func _build_ui() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 10
	add_child(layer)

	# dark edges (vignette), warm and gold by the end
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
	_vignette.modulate = Color(0.45, 0.0, 0.0, 0.55)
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

	# "hold left mouse and drag" prompt, sits just under the top bar
	_hint = Label.new()
	_hint.anchor_right = 1.0
	_hint.offset_top = 80.0
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.add_theme_font_size_override("font_size", 20)
	_hint.add_theme_color_override("font_color", Color(1.0, 0.95, 0.7))
	_hint.add_theme_color_override("font_outline_color", Color.BLACK)
	_hint.add_theme_constant_override("outline_size", 6)
	_hint.visible = false
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_hint)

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
	_title.add_theme_color_override("font_color", Color(0.7, 1.0, 0.35))
	_title.add_theme_color_override("font_outline_color", Color(0.05, 0.3, 0.1))
	_title.add_theme_constant_override("outline_size", 12)
	_title.visible = false
	layer.add_child(_title)

	_subtitle = Label.new()
	_subtitle.set_anchors_preset(Control.PRESET_FULL_RECT)
	_subtitle.offset_top = 100.0
	_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_subtitle.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_subtitle.add_theme_font_size_override("font_size", 24)
	_subtitle.add_theme_color_override("font_color", Color(1.0, 0.95, 0.8))
	_subtitle.add_theme_color_override("font_outline_color", Color(0.05, 0.3, 0.1))
	_subtitle.add_theme_constant_override("outline_size", 6)
	_subtitle.visible = false
	layer.add_child(_subtitle)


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
		patch.color = Color("4a2020")
		patch.position = Vector2(-230, -90)
		patch.size = Vector2(760, 210)
		ground.add_child(patch)
		var soil := ColorRect.new()
		soil.color = Color("2f1a14")
		soil.position = Vector2(30, -6)
		soil.size = Vector2(190, 26)
		ground.add_child(soil)
		for i in 80:
			var tuft := ColorRect.new()
			tuft.color = Color("5a2a22").lerp(Color("8a3a22"), randf())
			tuft.size = Vector2(randi_range(2, 3), randi_range(3, 5))
			tuft.position = Vector2(randf_range(-220, 520), randf_range(-80, 110))
			ground.add_child(tuft)

	if trees_root == null:
		trees_root = Node2D.new()
		trees_root.name = "Trees"
		trees_root.z_index = -1
		add_child(trees_root)
	if trees_root.get_child_count() == 0:
		var spots: Array[Vector2] = []
		for i in 11:
			spots.append(Vector2(-110 + i * 55, -58 - (i % 3) * 10))
		spots.append(Vector2(-40, 80))
		spots.append(Vector2(110, 88))
		spots.append(Vector2(260, 82))
		for spot in spots:
			var charred := _placeholder_tree(origin + spot)
			charred.modulate = Color(0.4, 0.28, 0.28) # burned forest
			trees_root.add_child(charred)

	if plants_root == null:
		plants_root = Node2D.new()
		plants_root.name = "Plants"
		add_child(plants_root)
	if plants_root.get_child_count() == 0:
		var cobs: Array[Color] = [Color("f2c230"), Color("e04040"), Color("7fd0e0"), Color("e08a2a"), Color("fff6d8")]
		for i in 5:
			plants_root.add_child(_placeholder_plant(origin + Vector2(50 + i * 38, 6), cobs[i]))

	if merchant == null:
		merchant = _placeholder_merchant()
		merchant.name = "Merchant"
		add_child(merchant)
	merchant.visible = false

	if portal == null:
		portal = _placeholder_portal()
		portal.name = "Portal"
		add_child(portal)
	_portal_scale = portal.scale
	portal.visible = false


func _build_home() -> void:
	var home := Node2D.new()
	home.name = "HomeGarden"
	home.z_index = -5
	add_child(home)
	home.global_position = _home_origin
	var lawn := ColorRect.new()
	lawn.color = Color("6fbf55")
	lawn.position = Vector2(-300, -170)
	lawn.size = Vector2(760, 360)
	home.add_child(lawn)
	var bed := ColorRect.new()
	bed.color = Color("6b4528")
	bed.position = Vector2(14, -2)
	bed.size = Vector2(46, 22)
	home.add_child(bed)
	for i in 120:
		var tuft := ColorRect.new()
		tuft.color = Color("5aa845").lerp(Color("9be07a"), randf())
		tuft.size = Vector2(randi_range(2, 3), randi_range(3, 5))
		tuft.position = Vector2(randf_range(-290, 450), randf_range(-160, 180))
		home.add_child(tuft)
	var petal_colors: Array[Color] = [Color("ff7aa8"), Color("ffe066"), Color("ffffff"), Color("a58bff")]
	for i in 26:
		var flower := ColorRect.new()
		flower.color = petal_colors[i % petal_colors.size()]
		flower.size = Vector2(3, 3)
		flower.position = Vector2(randf_range(-280, 440), randf_range(-150, 170))
		home.add_child(flower)
	for i in 6:
		var tree := _placeholder_tree(_home_origin + Vector2(-220 + i * 150, -120 - (i % 2) * 14))
		tree.z_index = -1
		add_child(tree)

	# ---- props: cottage, path, mailbox, fence, scarecrow, wheelbarrow, corn beds
	var props := Node2D.new()
	props.name = "HomeProps"
	props.z_index = -2
	add_child(props)
	props.global_position = _home_origin

	var wall := ColorRect.new()
	wall.color = Color("d9b98a")
	wall.position = Vector2(118, -104)
	wall.size = Vector2(64, 34)
	props.add_child(wall)
	var roof := Polygon2D.new()
	roof.polygon = PackedVector2Array([Vector2(110, -104), Vector2(150, -134), Vector2(190, -104)])
	roof.color = Color("a8442f")
	props.add_child(roof)
	var chimney := ColorRect.new()
	chimney.color = Color("8a5a4a")
	chimney.position = Vector2(168, -132)
	chimney.size = Vector2(7, 14)
	props.add_child(chimney)
	var door := ColorRect.new()
	door.color = Color("6b4528")
	door.position = Vector2(144, -86)
	door.size = Vector2(12, 16)
	props.add_child(door)
	_window = ColorRect.new()
	_window.color = Color("7a6a4a") # dark until he comes home
	_window.position = Vector2(126, -96)
	_window.size = Vector2(10, 9)
	props.add_child(_window)

	var smoke := CPUParticles2D.new()
	smoke.amount = 10
	smoke.lifetime = 3.0
	smoke.direction = Vector2.UP
	smoke.spread = 15.0
	smoke.gravity = Vector2(6, -6)
	smoke.initial_velocity_min = 6.0
	smoke.initial_velocity_max = 12.0
	smoke.scale_amount_min = 2.0
	smoke.scale_amount_max = 4.0
	smoke.color_ramp = _ramp(Color(0.95, 0.95, 0.95, 0.7), Color(0.85, 0.85, 0.9, 0.5), Color(0.8, 0.8, 0.85, 0.0))
	smoke.position = Vector2(171, -134)
	smoke.z_index = 3
	props.add_child(smoke)

	# stepping stones from the door to the garden bed
	for i in 6:
		var stone := ColorRect.new()
		stone.color = Color("b8b2a6")
		stone.position = Vector2(150.0 - i * 18.0, -66.0 + i * 13.0)
		stone.size = Vector2(7, 5)
		props.add_child(stone)

	# mailbox
	var post := ColorRect.new()
	post.color = Color("6b4528")
	post.position = Vector2(88, -70)
	post.size = Vector2(2, 10)
	props.add_child(post)
	var mbox := ColorRect.new()
	mbox.color = Color("c0392b")
	mbox.position = Vector2(84, -77)
	mbox.size = Vector2(10, 6)
	props.add_child(mbox)

	# picket fence
	for i in 8:
		var fp := ColorRect.new()
		fp.color = Color("efe2bd")
		fp.position = Vector2(-250.0 + i * 16.0, 70)
		fp.size = Vector2(3, 10)
		props.add_child(fp)
	var rail := ColorRect.new()
	rail.color = Color("efe2bd")
	rail.position = Vector2(-250, 73)
	rail.size = Vector2(114, 2)
	props.add_child(rail)

	# scarecrow
	var pole := ColorRect.new()
	pole.color = Color("6b4528")
	pole.position = Vector2(-121, 22)
	pole.size = Vector2(2, 22)
	props.add_child(pole)
	var arms := ColorRect.new()
	arms.color = Color("e3c36a")
	arms.position = Vector2(-130, 28)
	arms.size = Vector2(20, 2)
	props.add_child(arms)
	var shead := ColorRect.new()
	shead.color = Color("e3c36a")
	shead.position = Vector2(-125, 17)
	shead.size = Vector2(8, 8)
	props.add_child(shead)
	var shat := ColorRect.new()
	shat.color = Color("4b2e83")
	shat.position = Vector2(-127, 14)
	shat.size = Vector2(12, 4)
	props.add_child(shat)

	# wheelbarrow
	var tray := ColorRect.new()
	tray.color = Color("8a5a3a")
	tray.position = Vector2(-72, 56)
	tray.size = Vector2(16, 7)
	props.add_child(tray)
	var wb_wheel := ColorRect.new()
	wb_wheel.color = Color("2a1a10")
	wb_wheel.position = Vector2(-58, 62)
	wb_wheel.size = Vector2(5, 5)
	props.add_child(wb_wheel)

	# corn beds (the garden he left behind)
	var corn_bed := ColorRect.new()
	corn_bed.color = Color("6b4528")
	corn_bed.position = Vector2(100, 28)
	corn_bed.size = Vector2(84, 14)
	props.add_child(corn_bed)
	for i in 4:
		props.add_child(_placeholder_plant(Vector2(112.0 + i * 20.0, 38.0), Color("f2c230")))

	# the cat waiting at home
	_cat = _placeholder_cat()
	add_child(_cat)
	_cat.global_position = _home_origin + Vector2(90, 24)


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


func _placeholder_plant(pos: Vector2, cob_color: Color) -> Node2D:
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
	cob.color = cob_color
	cob.position = Vector2(-4, -20)
	cob.size = Vector2(8, 11)
	plant.add_child(cob)
	return plant


func _placeholder_sprout(pos: Vector2) -> Node2D:
	var sprout := Node2D.new()
	sprout.position = pos
	sprout.z_index = 3
	var stem := ColorRect.new()
	stem.color = Color("3fa34d")
	stem.position = Vector2(-1, -8)
	stem.size = Vector2(2, 8)
	sprout.add_child(stem)
	for lx in [-5.0, 1.0]:
		var leaf := ColorRect.new()
		leaf.color = Color("7fe06a")
		leaf.position = Vector2(lx, -10)
		leaf.size = Vector2(4, 3)
		sprout.add_child(leaf)
	return sprout


func _placeholder_demon(kind: int) -> Node2D:
	var d := Node2D.new()
	var body_color: Color = Color("c0392b")
	var size := Vector2(14, 16)
	match kind % 6:
		0: # Skitter Imp
			body_color = Color("e67e22")
			size = Vector2(10, 11)
		1: # Normal Demon
			body_color = Color("c0392b")
		2: # Magma Shell Brute
			body_color = Color("7b241c")
			size = Vector2(22, 22)
		3: # Cinder-Spitter
			body_color = Color("8e44ad")
		4: # Phase-Wraith
			body_color = Color("d6c8f0")
			size = Vector2(12, 18)
		5: # Hell Hound Stalker
			body_color = Color("5b2c2c")
			size = Vector2(18, 12)
	var shadow := ColorRect.new()
	shadow.color = Color(0, 0, 0, 0.3)
	shadow.position = Vector2(-size.x * 0.5, size.y * 0.5 - 2)
	shadow.size = Vector2(size.x, 4)
	d.add_child(shadow)
	var body := ColorRect.new()
	body.color = body_color
	body.position = Vector2(-size.x * 0.5, -size.y * 0.5)
	body.size = size
	d.add_child(body)
	for ex in [-0.25, 0.1]:
		var eye := ColorRect.new()
		eye.color = Color(1.0, 0.95, 0.4)
		eye.position = Vector2(size.x * ex - 1.0, -size.y * 0.25)
		eye.size = Vector2(3, 3)
		d.add_child(eye)
	for hx in [-0.45, 0.2]:
		var horn := ColorRect.new()
		horn.color = Color("2c1010")
		horn.position = Vector2(size.x * hx, -size.y * 0.5 - 4)
		horn.size = Vector2(3, 5)
		d.add_child(horn)
	return d


func _placeholder_cat() -> Node2D:
	var c := Node2D.new()
	var shadow := ColorRect.new()
	shadow.color = Color(0, 0, 0, 0.25)
	shadow.position = Vector2(-7, 1)
	shadow.size = Vector2(14, 3)
	c.add_child(shadow)
	var tail := ColorRect.new()
	tail.color = Color("d98c3f")
	tail.position = Vector2(-9, -8)
	tail.size = Vector2(3, 7)
	c.add_child(tail)
	var body := ColorRect.new()
	body.color = Color("e8a050")
	body.position = Vector2(-6, -5)
	body.size = Vector2(12, 6)
	c.add_child(body)
	var head := ColorRect.new()
	head.color = Color("e8a050")
	head.position = Vector2(4, -9)
	head.size = Vector2(6, 6)
	c.add_child(head)
	for ex in [4.0, 8.0]:
		var ear := ColorRect.new()
		ear.color = Color("d98c3f")
		ear.position = Vector2(ex, -11)
		ear.size = Vector2(2, 2)
		c.add_child(ear)
	var eye := ColorRect.new()
	eye.color = Color("2a1a10")
	eye.position = Vector2(8, -7)
	eye.size = Vector2(1, 1)
	c.add_child(eye)
	c.z_index = 2
	return c


func _placeholder_merchant() -> Node2D:
	var m := Node2D.new()
	var cart := ColorRect.new()
	cart.color = Color("6b4528")
	cart.position = Vector2(8, -6)
	cart.size = Vector2(22, 14)
	m.add_child(cart)
	var wheel := ColorRect.new()
	wheel.color = Color("2a1a10")
	wheel.position = Vector2(14, 6)
	wheel.size = Vector2(8, 5)
	m.add_child(wheel)
	var cloak := ColorRect.new()
	cloak.color = Color("4b2e83")
	cloak.position = Vector2(-7, -14)
	cloak.size = Vector2(14, 22)
	m.add_child(cloak)
	var face := ColorRect.new()
	face.color = Color("e8c9a0")
	face.position = Vector2(-4, -12)
	face.size = Vector2(8, 6)
	m.add_child(face)
	var hat := ColorRect.new()
	hat.color = Color("2e1b55")
	hat.position = Vector2(-9, -17)
	hat.size = Vector2(18, 5)
	m.add_child(hat)
	m.z_index = 2
	return m


func _placeholder_portal() -> Node2D:
	var p := Node2D.new()
	p.z_index = 1
	var layers := [
		[Color(1.0, 0.85, 0.4, 0.9), 26.0, 40.0],
		[Color(1.0, 0.95, 0.75, 0.95), 18.0, 30.0],
		[Color(1.0, 1.0, 1.0, 1.0), 10.0, 20.0],
	]
	for l in layers:
		var poly := Polygon2D.new()
		var pts := PackedVector2Array()
		for i in 24:
			var a := TAU * float(i) / 24.0
			pts.append(Vector2(cos(a) * (l[1] as float), sin(a) * (l[2] as float)))
		poly.polygon = pts
		poly.color = l[0]
		p.add_child(poly)
	var spark := _make_glow(Color(1.0, 0.9, 0.5))
	spark.amount = 24
	spark.emission_sphere_radius = 22.0
	p.add_child(spark)
	return p
