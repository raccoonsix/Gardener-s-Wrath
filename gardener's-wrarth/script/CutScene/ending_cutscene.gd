extends Node2D
## "DAWN OF THE HARVEST" - HD-2D Ending Cutscene (Full Shader, Lighting & Procedural SFX).
##
## Scene layout (root Node2D with this script):
##   Gardener  (AnimatedSprite2D, same SpriteFrames as your player)
##   Camera2D
##
## Drag your plant sprites into the "Plant Textures" section in the Inspector!
## Audio slots are OPTIONAL — built-in procedural SFX play automatically if left empty.
## Animation names used (missing ones are safely skipped):
##   "Idle Down", "Idle Right", "Idle Left", "Walk Right", "Walk Left", "Attack Right"
## Press Esc to skip.

signal finished

@export_file("*.tscn") var next_scene: String = ""
@export var title_text: String = "A PEACEFUL HARVEST"
@export var subtitle_text: String = "The storm has passed. Welcome home."

@export_group("Plant Textures (Drag Your PNGs Here)")
@export var tex_sprout: Texture2D          # Tunas.png
@export var tex_corn_small: Texture2D      # Jagung kecil.png
@export var tex_corn_big: Texture2D        # Jagung besar.png
@export var tex_corn_mutated: Texture2D    # Jagung Mutate.png
@export var tex_potato_big: Texture2D      # Kentang besar.png
@export var tex_potato_mutated: Texture2D  # kentang mutate.png
@export var plant_sprite_scale: float = 0.25

@export_group("Audio (Optional - Auto-Synthesized If Empty)")
@export var music_climax: AudioStream
@export var music_dawn: AudioStream
@export var sfx_purify: AudioStream
@export var sfx_water: AudioStream
@export var sfx_birds: AudioStream
@export var sfx_volume_db: float = -4.0

@onready var gardener: AnimatedSprite2D = $Gardener
@onready var cam: Camera2D = $Camera2D

var _base_zoom: Vector2
var _follow: bool = true
var _done: bool = false
var _skipped: bool = false
var _trauma: float = 0.0
var _hitstop_left: float = 0.0

var _env: WorldEnvironment
var _canvas_mod: CanvasModulate
var _sun_light: PointLight2D
var _music: AudioStreamPlayer
var _synth_sfx: Dictionary = {}

var _ground_mat: ShaderMaterial
var _rays_layer: ColorRect
var _shadow_blight: Node2D
var _mutated_allies: Array[Node2D] = []
var _farm_crops: Array[Dictionary] = []

var _petals: CPUParticles2D
var _fireflies: CPUParticles2D
var _vignette: TextureRect
var _flash: ColorRect
var _top_bar: ColorRect
var _bottom_bar: ColorRect
var _caption: Label
var _fade: ColorRect
var _title: Label
var _subtitle: Label


func _ready() -> void:
	randomize()
	cam.make_current()
	cam.global_position = gardener.global_position
	_base_zoom = cam.zoom

	_music = AudioStreamPlayer.new()
	add_child(_music)

	_build_procedural_sfx()
	_setup_hd_environment()
	_build_meadow_world()
	_build_shadow_blight()
	_build_ambient_particles()
	_build_ui()
	_play_cutscene()


func _exit_tree() -> void:
	Engine.time_scale = 1.0


func _process(delta: float) -> void:
	if _follow:
		cam.global_position = cam.global_position.lerp(gardener.global_position, clampf(3.2 * delta, 0.0, 1.0))

	if _hitstop_left > 0.0:
		_hitstop_left -= delta / maxf(Engine.time_scale, 0.001)
		if _hitstop_left <= 0.0:
			Engine.time_scale = 1.0

	_trauma = move_toward(_trauma, 0.0, delta * 1.6)
	var shake := _trauma * _trauma * 14.0
	cam.offset = Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * shake


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_skipped = true
		Engine.time_scale = 1.0
		_fade.color = Color.BLACK
		_fade.modulate.a = 1.0
		_finish()


# ================================================================== STORY SEQUENCE
func _play_cutscene() -> void:
	var origin := gardener.global_position

	# ------------------------------------------------ ACT 1: THE LAST SHADOW FALLS
	_fade.modulate.a = 1.0
	_play_music(music_climax)
	_anim("Idle Right")
	_set_bars(true)

	# Start in cool twilight before dawn breaks
	_canvas_mod.color = Color(0.58, 0.62, 0.78)
	_ground_mat.set_shader_parameter("dawn_mix", 0.0)
	_rays_layer.modulate.a = 0.0
	_sun_light.energy = 0.25

	await _fade_to(0.0, 1.4)
	await _say("The long battle is almost over...")

	_follow = false
	_cam_move_to(_shadow_blight.global_position - Vector2(30, 0), 1.1)
	_zoom_to(1.22, 1.1)
	_pulse_blight()
	_play_sfx_key("blight_hum", -6.0, 0.9)
	await _wait(1.1)
	await _say("Only the last remnant of darkness lingers over the valley.")

	# Mutated plants (Jagung Mutate & Kentang Mutate) rise and glow with HDR bloom
	_cam_move_to(origin.lerp(_shadow_blight.global_position, 0.42), 0.9)
	_zoom_to(1.08, 0.9)
	await _say("One last harvest. Together.", "Gardener", 0.8)

	var ally_idx := 0
	for ally in _mutated_allies:
		ally.visible = true
		ally.scale = Vector2.ZERO
		var tw := ally.create_tween()
		tw.tween_property(ally, "scale", Vector2.ONE, 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		create_tween().tween_property(ally, "modulate", Color(1.75, 1.65, 1.25), 0.45)
		_ring(ally.global_position, Color(0.7, 1.0, 0.85, 0.95), 8.0, 72.0, 0.55, 3.0)
		_burst(ally.global_position, Color(0.8, 1.0, 0.6), 22, 85.0)
		_play_sfx_key("summon", -3.0, 1.0 + ally_idx * 0.12)
		ally_idx += 1
		await _wait(0.22)

	# Combined radiant purification beam
	_anim("Attack Right")
	_add_trauma(0.45)
	for ally in _mutated_allies:
		_fire_light_orb(ally.global_position + Vector2(0, -16), _shadow_blight.global_position)
		_play_sfx_key("orb", -4.0, randf_range(0.95, 1.18))
		await _wait(0.14)
	await _wait(0.42)

	# Purify the evil with HDR flash + hitstop
	_shatter_blight()
	_play_sfx(sfx_purify if sfx_purify else _synth_sfx["purify"], 0.0, 1.0)
	_flash_screen(Color(1.0, 0.98, 0.88), 0.95, 1.1)
	_add_trauma(0.95)
	_hitstop(0.22, 0.06)
	await _wait(1.0)

	# ------------------------------------------------ ACT 2: GOLDEN DAWN OVER THE FARM
	_play_music(music_dawn)
	_play_sfx(sfx_birds if sfx_birds else _synth_sfx["birds"], -3.0, 1.0)

	# Smoothly morph twilight into golden-hour sunlight!
	var dawn_tw := create_tween().set_parallel(true)
	dawn_tw.tween_property(_canvas_mod, "color", Color(1.04, 1.0, 0.94), 2.4).set_trans(Tween.TRANS_SINE)
	dawn_tw.tween_method(func(v: float): _ground_mat.set_shader_parameter("dawn_mix", v), 0.0, 1.0, 2.4)
	dawn_tw.tween_property(_rays_layer, "modulate:a", 0.85, 2.6)
	dawn_tw.tween_property(_sun_light, "energy", 1.15, 2.4)
	dawn_tw.tween_property(_vignette, "modulate", Color(0.12, 0.22, 0.08, 0.25), 2.2)

	for ally in _mutated_allies:
		create_tween().tween_property(ally, "modulate", Color(1, 1, 1, 0), 1.4).finished.connect(ally.queue_free)

	_petals.emitting = true
	_fireflies.emitting = true
	await _wait(2.2)

	await _say("The shadows dissolve into morning light.")
	await _say("It's finally quiet... I'm home.", "Gardener")

	# ------------------------------------------------ ACT 3: PEACEFUL FARM LIFE
	_follow = true
	_zoom_to(1.32, 3.0)

	# Walk down the rich garden beds and water each sprout so it grows into your real crops!
	for entry in _farm_crops:
		var crop_node: Node2D = entry["node"]
		await _walk_to(Vector2(crop_node.global_position.x - 26.0, crop_node.global_position.y + 8.0))
		await _water_and_grow(entry)
		_hop(6.0)
		await _wait(0.2)

	_anim("Idle Down")
	await _say("Fresh soil. Warm sun. Plenty of seeds left to plant.", "Gardener", 1.5)

	# Cinematic crane pull-back over the glowing golden farm
	_follow = false
	_cam_move_to(origin + Vector2(65, -18), 2.6)
	_zoom_to(0.86, 2.8)
	await _wait(1.5)
	await _show_ending_title()
	_finish()


# ================================================================== PROCEDURAL SFX SYNTHESIZER
func _build_procedural_sfx() -> void:
	_synth_sfx["blight_hum"] = _gen_wav(0.9, func(t: float, d: float) -> float:
		var env := sin(PI * t / d)
		return (sin(TAU * 72.0 * t) * 0.55 + sin(TAU * 108.0 * t + sin(t * 8.0)) * 0.3) * env * 0.6
	)

	_synth_sfx["summon"] = _gen_wav(0.45, func(t: float, d: float) -> float:
		var env := exp(-t * 6.0)
		var freq := lerpf(420.0, 880.0, t / d)
		return (sin(TAU * freq * t) * 0.5 + sin(TAU * freq * 1.5 * t) * 0.35) * env * 0.65
	)

	_synth_sfx["orb"] = _gen_wav(0.28, func(t: float, d: float) -> float:
		var env := exp(-t * 9.0)
		var freq := lerpf(980.0, 360.0, t / d)
		return (sin(TAU * freq * t) * 0.6 + sin(TAU * freq * 2.0 * t) * 0.2) * env * 0.55
	)

	_synth_sfx["purify"] = _gen_wav(1.35, func(t: float, d: float) -> float:
		var boom := sin(TAU * lerpf(150.0, 38.0, minf(t * 2.5, 1.0)) * t) * exp(-t * 4.5) * 0.65
		var shimmer := (sin(TAU * 523.25 * t) + sin(TAU * 659.25 * t) + sin(TAU * 783.99 * t) + sin(TAU * 1046.5 * t)) * 0.14 * exp(-t * 2.0)
		var sparkle := randf_range(-1.0, 1.0) * exp(-t * 8.0) * 0.25
		return clampf(boom + shimmer + sparkle, -1.0, 1.0)
	)

	_synth_sfx["birds"] = _gen_wav(1.4, func(t: float, _d: float) -> float:
		var s: float = 0.0
		var chirps: Array[float] = [0.05, 0.42, 0.88]
		# Three cheerful morning bird chirps
		for chirp_start in chirps:
			var lt: float = t - chirp_start
			if lt >= 0.0 and lt < 0.22:
				var env: float = sin(PI * lt / 0.22)
				var f: float = 2200.0 + sin(lt * 48.0) * 450.0 + lt * 1200.0
				s += sin(TAU * f * lt) * env * 0.35
		return s
	)

	_synth_sfx["water"] = _gen_wav(0.45, func(t: float, d: float) -> float:
		var env := sin(PI * t / d)
		var droplet := sin(TAU * lerpf(550.0, 1100.0, fmod(t * 9.0, 1.0)) * t) * 0.25
		var splash := randf_range(-1.0, 1.0) * 0.3
		return (droplet + splash) * env * 0.65
	)

	_synth_sfx["grow"] = _gen_wav(0.32, func(t: float, d: float) -> float:
		var env := exp(-t * 7.5)
		var freq := lerpf(330.0, 740.0, pow(t / d, 0.6))
		return (sin(TAU * freq * t) * 0.6 + sin(TAU * freq * 2.0 * t) * 0.25) * env * 0.6
	)

	_synth_sfx["step"] = _gen_wav(0.08, func(t: float, d: float) -> float:
		var env := exp(-t * 35.0)
		return (sin(TAU * 110.0 * t) * 0.5 + randf_range(-1.0, 1.0) * 0.35) * env * 0.45
	)

	_synth_sfx["blip"] = _gen_wav(0.045, func(t: float, _d: float) -> float:
		var env := exp(-t * 45.0)
		return sin(TAU * 620.0 * t) * env * 0.25
	)

	_synth_sfx["title"] = _gen_wav(2.2, func(t: float, d: float) -> float:
		var attack := minf(t / 0.18, 1.0)
		var release := exp(-maxf(t - 0.18, 0.0) * 1.4)
		var env := attack * release
		# Warm C major 7th chord (C4, E4, G4, B4, C5)
		var chord := sin(TAU * 261.63 * t) + sin(TAU * 329.63 * t) + sin(TAU * 392.00 * t) + sin(TAU * 493.88 * t) * 0.7 + sin(TAU * 523.25 * t) * 0.5
		return chord * 0.18 * env
	)


func _gen_wav(duration: float, sample_fn: Callable, mix_rate: int = 22050) -> AudioStreamWAV:
	var count := int(duration * mix_rate)
	var data := PackedByteArray()
	data.resize(count * 2)
	for i in count:
		var t := float(i) / float(mix_rate)
		var s := clampf(sample_fn.call(t, duration), -1.0, 1.0)
		data.encode_s16(i * 2, int(s * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = mix_rate
	wav.stereo = false
	wav.data = data
	return wav


func _play_sfx_key(key: String, volume_offset_db: float = 0.0, pitch: float = 1.0) -> void:
	if _synth_sfx.has(key):
		_play_sfx(_synth_sfx[key], volume_offset_db, pitch)


# ================================================================== HD-2D ENVIRONMENT & LIGHTING
func _setup_hd_environment() -> void:
	_env = WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_CANVAS
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.glow_enabled = true
	env.glow_normalized = true
	env.glow_intensity = 0.75
	env.glow_strength = 1.05
	env.glow_bloom = 0.22
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	env.adjustment_enabled = true
	env.adjustment_brightness = 1.03
	env.adjustment_contrast = 1.08
	env.adjustment_saturation = 1.16
	_env.environment = env
	add_child(_env)

	_canvas_mod = CanvasModulate.new()
	add_child(_canvas_mod)

	# Warm golden sun PointLight2D
	_sun_light = PointLight2D.new()
	_sun_light.texture = _make_radial_light(512)
	_sun_light.texture_scale = 3.2
	_sun_light.color = Color(1.0, 0.92, 0.68)
	_sun_light.energy = 0.3
	_sun_light.global_position = gardener.global_position + Vector2(180, -170)
	add_child(_sun_light)


# ================================================================== PROCEDURAL TEXTURED FARM WORLD
func _build_meadow_world() -> void:
	var origin := gardener.global_position

	# 1. Native-resolution lush grass + moving cloud shadows shader
	var meadow := ColorRect.new()
	meadow.position = origin + Vector2(-700, -450)
	meadow.size = Vector2(1500, 950)
	meadow.z_index = -20
	_ground_mat = ShaderMaterial.new()
	var grass_shader := Shader.new()
	grass_shader.code = """
shader_type canvas_item;
uniform float dawn_mix : hint_range(0.0, 1.0) = 0.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
}
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i + vec2(0.0, 0.0)), hash(i + vec2(1.0, 0.0)), u.x),
	           mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}
float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * noise(p);
		p *= 2.03;
		a *= 0.5;
	}
	return v;
}

void fragment() {
	vec2 uv = UV * 16.0;
	float base_n = fbm(uv);
	float fine_blades = noise(UV * 130.0 + vec2(sin(TIME * 1.4 + UV.y * 20.0) * 0.25, 0.0));
	float clouds = smoothstep(0.38, 0.72, fbm(UV * 3.2 + vec2(TIME * 0.035, TIME * 0.015)));

	vec3 twilight_dark = vec3(0.11, 0.24, 0.22);
	vec3 twilight_light = vec3(0.18, 0.36, 0.28);

	vec3 sunny_dark = vec3(0.22, 0.48, 0.20);
	vec3 sunny_light = vec3(0.45, 0.72, 0.28);
	vec3 golden_tint = vec3(0.98, 0.88, 0.55);

	vec3 col_twilight = mix(twilight_dark, twilight_light, base_n * 0.75 + fine_blades * 0.25);
	vec3 col_sunny = mix(sunny_dark, sunny_light, base_n * 0.7 + fine_blades * 0.3);
	col_sunny = mix(col_sunny, col_sunny * 0.82, clouds * 0.45);
	col_sunny += golden_tint * (1.0 - clouds) * 0.08;

	COLOR = vec4(mix(col_twilight, col_sunny, dawn_mix), 1.0);
}
"""
	_ground_mat.shader = grass_shader
	meadow.material = _ground_mat
	add_child(meadow)

	# 2. Soft dirt pathway leading to the farmhouse
	var path := Polygon2D.new()
	path.antialiased = true
	path.z_index = -15
	path.global_position = origin
	path.polygon = PackedVector2Array([
		Vector2(-240, 26), Vector2(-60, 12), Vector2(290, 22), Vector2(360, 56),
		Vector2(290, 74), Vector2(-60, 62), Vector2(-240, 82)
	])
	path.color = Color("b89668")
	add_child(path)

	# 3. Shaded, detailed cozy farmhouse
	_build_farmhouse(origin + Vector2(-155, -52))

	# 4. Rich furrowed garden soil bed using procedural soil shader
	var soil := ColorRect.new()
	soil.position = origin + Vector2(28, -26)
	soil.size = Vector2(224, 62)
	soil.z_index = -12
	var soil_mat := ShaderMaterial.new()
	var soil_shader := Shader.new()
	soil_shader.code = """
shader_type canvas_item;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); vec2 u = f*f*(3.0-2.0*f);
	return mix(mix(hash(i), hash(i+vec2(1,0)), u.x), mix(hash(i+vec2(0,1)), hash(i+vec2(1,1)), u.x), u.y);
}
void fragment() {
	vec2 edge = smoothstep(vec2(0.0), vec2(0.05, 0.14), UV) * smoothstep(vec2(1.0), vec2(0.95, 0.86), UV);
	float mask = edge.x * edge.y;
	float furrow = 0.5 + 0.5 * sin(UV.y * 28.0);
	float grain = noise(UV * vec2(85.0, 28.0));
	vec3 dark_earth = vec3(0.24, 0.14, 0.08);
	vec3 rich_earth = vec3(0.42, 0.26, 0.15);
	vec3 col = mix(dark_earth, rich_earth, furrow * 0.55 + grain * 0.45);
	COLOR = vec4(col, mask);
}
"""
	soil_mat.shader = soil_shader
	soil.material = soil_mat
	add_child(soil)

	# 5. Wooden fence framing the farm
	for x in range(-220, 340, 36):
		var post := Polygon2D.new()
		post.antialiased = true
		post.z_index = -8
		post.global_position = origin + Vector2(x, 108)
		post.polygon = PackedVector2Array([Vector2(-3, -18), Vector2(3, -18), Vector2(3, 6), Vector2(-3, 6)])
		post.color = Color("d4b587")
		add_child(post)

	# 6. Lush layered trees
	var tree_spots := [
		Vector2(-250, -90), Vector2(-70, -105), Vector2(45, -110),
		Vector2(175, -108), Vector2(300, -92), Vector2(355, -20),
		Vector2(-220, 95), Vector2(345, 92)
	]
	for spot in tree_spots:
		_build_lush_tree(origin + spot)

	# 7. Wildflowers dotted around the meadow
	for i in 26:
		var fl := Polygon2D.new()
		fl.antialiased = true
		fl.polygon = _circle_points(randf_range(2.2, 3.6), 8)
		fl.color = [Color("fff3a8"), Color("ffb3c6"), Color("ffffff"), Color("c4e7ff")][i % 4]
		fl.global_position = origin + Vector2(randf_range(-280, 360), randf_range(-95, 130))
		fl.z_index = -10
		add_child(fl)

	# 8. Mutated Plant Allies (Jagung Mutate & Kentang Mutate) for Act 1
	var ally_specs := [
		{"pos": origin + Vector2(-18, -32), "tex": tex_corn_mutated, "fallback": Color("72f295")},
		{"pos": origin + Vector2(22, -38),  "tex": tex_potato_mutated, "fallback": Color("ff9e5e")},
		{"pos": origin + Vector2(-12, 30),  "tex": tex_potato_mutated, "fallback": Color("82e8ff")},
		{"pos": origin + Vector2(26, 26),   "tex": tex_corn_mutated, "fallback": Color("ffe76b")},
	]
	for spec in ally_specs:
		var ally := _create_plant_node(spec["pos"], spec["tex"], spec["fallback"])
		ally.visible = false
		add_child(ally)
		_mutated_allies.append(ally)

	# 9. Four Home Farm Crop Slots
	var crop_targets := [
		{"final_tex": tex_corn_big,   "mid_tex": tex_corn_small, "fallback": Color("f5cc42")},
		{"final_tex": tex_potato_big, "mid_tex": null,           "fallback": Color("d49a59")},
		{"final_tex": tex_corn_big,   "mid_tex": tex_corn_small, "fallback": Color("f5cc42")},
		{"final_tex": tex_potato_big, "mid_tex": null,           "fallback": Color("d49a59")},
	]
	for i in crop_targets.size():
		var pos := origin + Vector2(62 + i * 52, 4)
		var node := _create_plant_node(pos, tex_sprout, Color("5cd462"))
		add_child(node)
		_farm_crops.append({
			"node": node,
			"mid_tex": crop_targets[i]["mid_tex"],
			"final_tex": crop_targets[i]["final_tex"],
			"fallback": crop_targets[i]["fallback"]
		})


func _create_plant_node(pos: Vector2, tex: Texture2D, fallback_color: Color) -> Node2D:
	var root := Node2D.new()
	root.global_position = pos
	root.z_index = 2

	var shadow := Polygon2D.new()
	shadow.antialiased = true
	shadow.polygon = _ellipse_points(14.0, 5.5, 18)
	shadow.color = Color(0.05, 0.12, 0.04, 0.35)
	shadow.position = Vector2(0, 4)
	root.add_child(shadow)

	if tex != null:
		var sp := Sprite2D.new()
		sp.name = "Visual"
		sp.texture = tex
		sp.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		sp.scale = Vector2.ONE * plant_sprite_scale
		sp.position = Vector2(0, -14)
		sp.material = _make_sway_material()
		root.add_child(sp)
	else:
		var bud := Polygon2D.new()
		bud.name = "Visual"
		bud.antialiased = true
		bud.polygon = _circle_points(10.0, 16)
		bud.color = fallback_color
		bud.position = Vector2(0, -12)
		root.add_child(bud)

	return root


func _make_sway_material() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = """
shader_type canvas_item;
void vertex() {
	float sway = sin(TIME * 2.4 + VERTEX.x * 0.05) * 3.5;
	VERTEX.x += sway * (1.0 - UV.y);
}
"""
	mat.shader = sh
	return mat


func _build_farmhouse(pos: Vector2) -> void:
	var house := Node2D.new()
	house.global_position = pos
	house.z_index = -5
	add_child(house)

	var shadow := Polygon2D.new()
	shadow.antialiased = true
	shadow.polygon = _ellipse_points(62.0, 22.0, 24)
	shadow.color = Color(0.05, 0.12, 0.05, 0.32)
	shadow.position = Vector2(6, 36)
	house.add_child(shadow)

	var wall := Polygon2D.new()
	wall.antialiased = true
	wall.polygon = PackedVector2Array([Vector2(-48, -22), Vector2(48, -22), Vector2(48, 34), Vector2(-48, 34)])
	wall.color = Color("f2e3c2")
	house.add_child(wall)

	var roof := Polygon2D.new()
	roof.antialiased = true
	roof.polygon = PackedVector2Array([Vector2(-58, -20), Vector2(0, -64), Vector2(58, -20)])
	roof.color = Color("b84c3e")
	house.add_child(roof)

	var door := Polygon2D.new()
	door.antialiased = true
	door.polygon = PackedVector2Array([Vector2(-9, 6), Vector2(9, 6), Vector2(9, 34), Vector2(-9, 34)])
	door.color = Color("6e4429")
	house.add_child(door)

	for wx in [-28.0, 28.0]:
		var win := Polygon2D.new()
		win.antialiased = true
		win.polygon = PackedVector2Array([Vector2(-8, -8), Vector2(8, -8), Vector2(8, 8), Vector2(-8, 8)])
		win.position = Vector2(wx, 0)
		win.color = Color(1.45, 1.25, 0.72)
		house.add_child(win)


func _build_lush_tree(pos: Vector2) -> void:
	var tree := Node2D.new()
	tree.global_position = pos
	tree.z_index = -4
	var s := randf_range(0.9, 1.2)
	tree.scale = Vector2(s, s)
	add_child(tree)

	var shadow := Polygon2D.new()
	shadow.antialiased = true
	shadow.polygon = _ellipse_points(26.0, 10.0, 20)
	shadow.color = Color(0.04, 0.1, 0.04, 0.3)
	shadow.position = Vector2(4, 14)
	tree.add_child(shadow)

	var trunk := Polygon2D.new()
	trunk.antialiased = true
	trunk.polygon = PackedVector2Array([Vector2(-5, -14), Vector2(5, -14), Vector2(7, 14), Vector2(-7, 14)])
	trunk.color = Color("664228")
	tree.add_child(trunk)

	var canopy_specs := [
		[Vector2(-12, -26), 22.0, Color("1f5e2c")],
		[Vector2(12, -24),  20.0, Color("246b32")],
		[Vector2(0, -38),   24.0, Color("31823e")],
		[Vector2(-4, -44),  15.0, Color("48a34d")],
	]
	for c in canopy_specs:
		var leaf := Polygon2D.new()
		leaf.antialiased = true
		leaf.polygon = _circle_points(c[1], 18)
		leaf.position = c[0]
		leaf.color = c[2]
		tree.add_child(leaf)

	var amp := randf_range(0.015, 0.03)
	var tw := tree.create_tween().set_loops()
	tw.tween_property(tree, "rotation", amp, randf_range(1.4, 2.2)).set_trans(Tween.TRANS_SINE)
	tw.tween_property(tree, "rotation", -amp, randf_range(1.4, 2.2)).set_trans(Tween.TRANS_SINE)


# ================================================================== SHADOW BLIGHT
func _build_shadow_blight() -> void:
	_shadow_blight = Node2D.new()
	_shadow_blight.global_position = gardener.global_position + Vector2(215, -14)
	_shadow_blight.z_index = 10
	add_child(_shadow_blight)

	var outer := Polygon2D.new()
	outer.antialiased = true
	outer.polygon = _circle_points(44.0, 32)
	outer.color = Color(0.14, 0.08, 0.24, 0.65)
	_shadow_blight.add_child(outer)

	var core := Polygon2D.new()
	core.name = "Core"
	core.antialiased = true
	core.polygon = _circle_points(28.0, 24)
	core.color = Color(0.28, 0.14, 0.48, 0.92)
	_shadow_blight.add_child(core)

	var eye := Polygon2D.new()
	eye.antialiased = true
	eye.polygon = _ellipse_points(12.0, 6.0, 18)
	eye.color = Color(1.5, 0.85, 1.8)
	_shadow_blight.add_child(eye)


func _pulse_blight() -> void:
	if not is_instance_valid(_shadow_blight):
		return
	var bob := _shadow_blight.create_tween().set_loops()
	bob.tween_property(_shadow_blight, "position:y", _shadow_blight.position.y - 7.0, 0.65).set_trans(Tween.TRANS_SINE)
	bob.tween_property(_shadow_blight, "position:y", _shadow_blight.position.y + 7.0, 0.65).set_trans(Tween.TRANS_SINE)


func _fire_light_orb(from: Vector2, to: Vector2) -> void:
	var orb := Polygon2D.new()
	orb.antialiased = true
	orb.polygon = _circle_points(6.5, 14)
	orb.color = Color(1.6, 1.9, 1.1)
	orb.z_index = 25
	add_child(orb)
	orb.global_position = from
	var tw := orb.create_tween()
	tw.tween_property(orb, "global_position", to, 0.34).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tw.tween_callback(func():
		_burst(to, Color(1.0, 0.96, 0.65), 18, 95.0)
		_add_trauma(0.2)
		orb.queue_free()
	)


func _shatter_blight() -> void:
	if not is_instance_valid(_shadow_blight):
		return
	var pos := _shadow_blight.global_position
	_burst(pos, Color(1.0, 0.95, 0.6), 80, 210.0)
	_burst(pos, Color(0.7, 0.95, 1.0), 45, 150.0)
	_ring(pos, Color(1.0, 0.95, 0.7, 1.0), 12.0, 220.0, 0.8, 5.0)
	var tw := _shadow_blight.create_tween()
	tw.tween_property(_shadow_blight, "scale", Vector2(1.4, 1.4), 0.1)
	tw.tween_property(_shadow_blight, "scale", Vector2.ZERO, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tw.tween_callback(_shadow_blight.queue_free)


# ================================================================== ACTIONS (WALK & GROW)
func _walk_to(target: Vector2) -> void:
	var dist := gardener.global_position.distance_to(target)
	if dist < 2.0:
		return
	_anim("Walk Right" if target.x >= gardener.global_position.x else "Walk Left")
	var duration := dist / 68.0
	create_tween().tween_property(gardener, "global_position", target, duration)

	# Play soft footsteps while walking
	var steps := maxi(1, int(duration / 0.28))
	var step_interval := duration / float(steps)
	for i in steps:
		if _skipped:
			break
		_play_sfx_key("step", -6.0, randf_range(0.9, 1.15))
		await _wait(step_interval)

	_anim("Idle Right")


func _water_and_grow(entry: Dictionary) -> void:
	var crop: Node2D = entry["node"]
	_anim("Idle Right")
	_play_sfx(sfx_water if sfx_water else _synth_sfx["water"], -3.0, randf_range(0.95, 1.12))

	var drops := CPUParticles2D.new()
	drops.amount = 18
	drops.lifetime = 0.55
	drops.one_shot = true
	drops.explosiveness = 0.75
	drops.direction = Vector2.DOWN
	drops.spread = 22.0
	drops.gravity = Vector2(0, 165)
	drops.initial_velocity_min = 12.0
	drops.initial_velocity_max = 32.0
	drops.scale_amount_min = 1.8
	drops.scale_amount_max = 3.0
	drops.color = Color(0.55, 0.88, 1.0)
	drops.z_index = 22
	add_child(drops)
	drops.global_position = crop.global_position + Vector2(-6, -28)
	drops.emitting = true
	create_tween().tween_callback(drops.queue_free).set_delay(1.1)

	await _wait(0.35)

	var visual := crop.get_node_or_null("Visual")
	if visual is Sprite2D:
		if entry["mid_tex"] != null:
			visual.texture = entry["mid_tex"]
			_pop_node(crop)
			_play_sfx_key("grow", -4.0, 0.95)
			await _wait(0.28)
		if entry["final_tex"] != null:
			visual.texture = entry["final_tex"]
	elif visual is Polygon2D:
		visual.color = entry["fallback"]

	_pop_node(crop)
	_play_sfx_key("grow", -2.0, 1.18)
	_burst(crop.global_position + Vector2(0, -14), Color(0.95, 1.0, 0.65), 14, 48.0)
	await _wait(0.45)


func _pop_node(node: Node2D) -> void:
	var tw := node.create_tween()
	tw.tween_property(node, "scale", Vector2(1.26, 0.82), 0.1)
	tw.tween_property(node, "scale", Vector2(0.92, 1.18), 0.14)
	tw.tween_property(node, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _hop(height: float = 8.0) -> void:
	var base_y := gardener.position.y
	var tw := create_tween()
	tw.tween_property(gardener, "position:y", base_y - height, 0.12).set_ease(Tween.EASE_OUT)
	tw.tween_property(gardener, "position:y", base_y, 0.12).set_ease(Tween.EASE_IN)


# ================================================================== AMBIENT PARTICLES & UI
func _build_ambient_particles() -> void:
	_petals = CPUParticles2D.new()
	_petals.amount = 45
	_petals.lifetime = 6.5
	_petals.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	_petals.emission_rect_extents = Vector2(520, 10)
	_petals.position = Vector2(0, -260)
	_petals.direction = Vector2(0.35, 1.0)
	_petals.spread = 24.0
	_petals.gravity = Vector2(10, 18)
	_petals.initial_velocity_min = 8.0
	_petals.initial_velocity_max = 20.0
	_petals.scale_amount_min = 2.0
	_petals.scale_amount_max = 3.5
	_petals.color_ramp = _ramp(Color("ffe0ec"), Color("fff7c2"), Color(1, 1, 1, 0))
	_petals.z_index = 18
	_petals.emitting = false
	cam.add_child(_petals)

	_fireflies = CPUParticles2D.new()
	_fireflies.amount = 34
	_fireflies.lifetime = 3.5
	_fireflies.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	_fireflies.emission_rect_extents = Vector2(320, 180)
	_fireflies.direction = Vector2.UP
	_fireflies.spread = 180.0
	_fireflies.gravity = Vector2.ZERO
	_fireflies.initial_velocity_min = 4.0
	_fireflies.initial_velocity_max = 12.0
	_fireflies.scale_amount_min = 1.5
	_fireflies.scale_amount_max = 3.0
	_fireflies.color_ramp = _ramp(Color(1.0, 0.95, 0.55, 0.0), Color(1.4, 1.3, 0.7, 0.95), Color(1.0, 0.95, 0.55, 0.0))
	_fireflies.z_index = 19
	_fireflies.emitting = false
	cam.add_child(_fireflies)


func _build_ui() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 10
	add_child(layer)

	_rays_layer = ColorRect.new()
	_rays_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rays_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rays_mat := ShaderMaterial.new()
	var rays_shader := Shader.new()
	rays_shader.code = """
shader_type canvas_item;
void fragment() {
	vec2 uv = UV;
	float angle = uv.x * 1.6 + uv.y * 0.65;
	float r1 = smoothstep(0.35, 0.95, sin(angle * 9.0 - TIME * 0.45) * 0.5 + 0.5);
	float r2 = smoothstep(0.45, 0.95, sin(angle * 15.0 + TIME * 0.25) * 0.5 + 0.5);
	float rays = (r1 * 0.6 + r2 * 0.4) * smoothstep(1.0, 0.1, uv.y) * smoothstep(0.0, 0.5, uv.x);
	COLOR = vec4(1.0, 0.94, 0.72, rays * 0.20);
}
"""
	rays_mat.shader = rays_shader
	_rays_layer.material = rays_mat
	layer.add_child(_rays_layer)

	_vignette = TextureRect.new()
	_vignette.texture = _make_radial_vignette()
	_vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	_vignette.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_vignette.stretch_mode = TextureRect.STRETCH_SCALE
	_vignette.modulate = Color(0.06, 0.04, 0.14, 0.52)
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
	skip_hint.offset_right = -12.0
	skip_hint.offset_top = 8.0
	skip_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	skip_hint.modulate = Color(1, 1, 1, 0.55)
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
	_caption.add_theme_color_override("font_color", Color("fff8e6"))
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
	_title.add_theme_font_size_override("font_size", 58)
	_title.add_theme_color_override("font_color", Color("fff4bd"))
	_title.add_theme_color_override("font_outline_color", Color("244a27"))
	_title.add_theme_constant_override("outline_size", 12)
	_title.visible = false
	layer.add_child(_title)

	_subtitle = Label.new()
	_subtitle.anchor_right = 1.0
	_subtitle.anchor_top = 0.60
	_subtitle.anchor_bottom = 0.72
	_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_subtitle.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_subtitle.add_theme_font_size_override("font_size", 20)
	_subtitle.add_theme_color_override("font_color", Color.WHITE)
	_subtitle.add_theme_color_override("font_outline_color", Color("1c381e"))
	_subtitle.add_theme_constant_override("outline_size", 6)
	_subtitle.visible = false
	layer.add_child(_subtitle)


# ================================================================== HELPERS
func _make_radial_light(size_px: int) -> GradientTexture2D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	gt.width = size_px
	gt.height = size_px
	return gt


func _make_radial_vignette() -> GradientTexture2D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0))
	g.set_color(1, Color(1, 1, 1, 1))
	g.add_point(0.58, Color(1, 1, 1, 0))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	gt.width = 256
	gt.height = 256
	return gt


func _set_bars(show_bars: bool) -> void:
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_top_bar, "offset_bottom", 54.0 if show_bars else 0.0, 0.9)
	tw.tween_property(_bottom_bar, "offset_top", -74.0 if show_bars else 0.0, 0.9)


func _show_ending_title() -> void:
	_caption.text = ""
	_title.text = title_text
	_subtitle.text = subtitle_text
	_title.visible = true
	_subtitle.visible = true
	_title.pivot_offset = _title.size / 2.0
	_title.scale = Vector2(1.35, 1.35)
	_title.modulate.a = 0.0
	_subtitle.modulate.a = 0.0

	_play_sfx_key("title", -2.0, 1.0)

	var tw := create_tween().set_parallel(true)
	tw.tween_property(_title, "modulate:a", 1.0, 0.9)
	tw.tween_property(_title, "scale", Vector2.ONE, 1.0).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(_subtitle, "modulate:a", 1.0, 1.3).set_delay(0.45)
	await _wait(4.0)


func _zoom_to(factor: float, duration: float) -> void:
	create_tween().tween_property(cam, "zoom", _base_zoom * factor, duration).set_trans(Tween.TRANS_SINE)


func _cam_move_to(pos: Vector2, duration: float) -> void:
	create_tween().tween_property(cam, "global_position", pos, duration) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func _add_trauma(amount: float) -> void:
	_trauma = minf(1.0, _trauma + amount)


func _hitstop(real_seconds: float, time_scale: float = 0.05) -> void:
	if _skipped:
		return
	Engine.time_scale = time_scale
	_hitstop_left = real_seconds


func _anim(anim_name: String) -> void:
	if gardener.sprite_frames and gardener.sprite_frames.has_animation(anim_name):
		gardener.play(anim_name)


func _wait(seconds: float) -> void:
	if _skipped:
		return
	var tw := create_tween()
	tw.tween_interval(seconds)
	await tw.finished


func _fade_to(alpha: float, duration: float) -> void:
	create_tween().tween_property(_fade, "modulate:a", alpha, duration)
	await _wait(duration)


func _say(text: String, speaker: String = "", hold: float = 1.25) -> void:
	if _skipped:
		return
	_caption.text = (speaker + ": " + text) if speaker != "" else text
	_caption.visible_ratio = 0.0
	var type_time := maxf(0.3, float(_caption.text.length()) / 32.0)
	create_tween().tween_property(_caption, "visible_ratio", 1.0, type_time)

	# Gentle dialogue blip while text types out
	var blips := clampi(int(type_time / 0.09), 2, 14)
	var blip_dt := type_time / float(blips)
	for i in blips:
		if _skipped:
			return
		_play_sfx_key("blip", -10.0, randf_range(0.92, 1.12))
		await _wait(blip_dt)

	await _wait(hold)


func _flash_screen(color: Color, alpha: float, duration: float) -> void:
	_flash.color = color
	_flash.modulate.a = alpha
	create_tween().tween_property(_flash, "modulate:a", 0.0, duration)


func _burst(pos: Vector2, color: Color, amount: int, speed: float) -> void:
	var p := CPUParticles2D.new()
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = amount
	p.lifetime = 0.9
	p.direction = Vector2.UP
	p.spread = 180.0
	p.gravity = Vector2(0, 95)
	p.initial_velocity_min = speed * 0.35
	p.initial_velocity_max = speed
	p.scale_amount_min = 2.0
	p.scale_amount_max = 4.5
	p.color = color
	p.z_index = 28
	add_child(p)
	p.global_position = pos
	p.emitting = true
	create_tween().tween_callback(p.queue_free).set_delay(1.4)


func _ring(pos: Vector2, color: Color, from_r: float, to_r: float, duration: float, width: float) -> void:
	var ring := Line2D.new()
	ring.antialiased = true
	ring.points = _circle_points(10.0, 36)
	ring.closed = true
	ring.width = width
	ring.default_color = color
	ring.z_index = 26
	add_child(ring)
	ring.global_position = pos
	ring.scale = Vector2.ONE * (from_r / 10.0)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(ring, "scale", Vector2.ONE * (to_r / 10.0), duration) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(ring, "modulate:a", 0.0, duration)
	tw.finished.connect(ring.queue_free)


func _circle_points(radius: float, segments: int) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in segments:
		var a := TAU * float(i) / float(segments)
		pts.append(Vector2(cos(a), sin(a)) * radius)
	return pts


func _ellipse_points(rx: float, ry: float, segments: int) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in segments:
		var a := TAU * float(i) / float(segments)
		pts.append(Vector2(cos(a) * rx, sin(a) * ry))
	return pts


func _ramp(c0: Color, c1: Color, c2: Color) -> Gradient:
	var g := Gradient.new()
	g.set_color(0, c0)
	g.set_color(1, c2)
	g.add_point(0.5, c1)
	return g


func _play_music(stream: AudioStream) -> void:
	if stream == null:
		return
	_music.stream = stream
	_music.play()


func _play_sfx(stream: AudioStream, volume_offset_db: float = 0.0, pitch: float = 1.0) -> void:
	if stream == null:
		return
	var p := AudioStreamPlayer.new()
	p.stream = stream
	p.volume_db = sfx_volume_db + volume_offset_db
	p.pitch_scale = pitch
	add_child(p)
	p.finished.connect(p.queue_free)
	p.play()


func _finish() -> void:
	if _done:
		return
	_done = true
	finished.emit()
	if next_scene != "":
		get_tree().change_scene_to_file(next_scene)
