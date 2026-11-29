extends Control
## Start UI "Gardener’s Wrath" (Godot 4.x).
## Semua visual dibangun lewat kode dari aset di folder asset_root,
## jadi scene-nya cukup satu node Control kosong yang diberi script ini.

signal start_pressed
signal options_pressed
signal quit_pressed

## Scene yang dimuat saat tombol Start ditekan.
const FIRST_STAGE := "res://stage_1.tscn"

## Opsional: isi untuk mengganti scene tujuan tanpa mengubah script.
@export_file("*.tscn") var start_scene: String = ""
## Folder induk aset (isinya: Props, Tilesets, enemy).
@export var asset_root: String = "res://assets/"
## Opsional: seret font pixel (mis. Pixelify Sans .ttf) ke sini.
@export var ui_font: Font
## Scene stage yang dipakai sebagai latar (seret stage_1.tscn ke sini).
@export var stage_scene: PackedScene
## Cadangan kalau stage_scene kosong: path stage yang dicoba dimuat otomatis.
@export_file("*.tscn") var stage_path: String = "res://stage_1.tscn"

const INK := Color("1d0d14")
const BONE := Color("f3e6cc")
const LAVA_H := 64.0

const LAVA_SHADER := """
shader_type canvas_item;
uniform sampler2D lava : source_color, filter_nearest, repeat_enable;
uniform float tile_px = 96.0;
void fragment() {
	vec2 uv = FRAGCOORD.xy / vec2(tile_px * 4.0, tile_px);
	uv.x += floor(TIME * 3.3) * 0.25;
	COLOR = vec4(texture(lava, uv).rgb, COLOR.a);
}
"""

var _world: Node2D
var _lava_layer: Node2D
var _lava_material: ShaderMaterial
var _start_btn: Button
var _quit_btn: Button
var _bats: Array = []
var _has_stage := false
var _time := 0.0


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var shader := Shader.new()
	shader.code = LAVA_SHADER
	_lava_material = ShaderMaterial.new()
	_lava_material.shader = shader
	_lava_material.set_shader_parameter("lava", _tex("Props/Assets/Tiles/Nether_Realm/Lava.png"))

	_build_background()
	_world = Node2D.new()
	add_child(_world)
	_build_vignette()
	_lava_layer = Node2D.new()
	add_child(_lava_layer)
	_build_menu()

	resized.connect(_rebuild_world)
	_rebuild_world.call_deferred()
	_start_btn.grab_focus()
	_quit_btn.visible = not OS.has_feature("web") # tombol keluar tidak berguna di versi web


func _process(delta: float) -> void:
	_time += delta
	var w := size.x
	for b in _bats:
		var n: Node2D = b["node"]
		n.position.x += b["speed"] * delta
		if n.position.x > w + 140.0:
			n.position.x = -160.0
		n.position.y = b["y"] + sin(_time * 2.0 + b["phase"]) * 14.0


# ---------------------------------------------------------------- background

func _build_background() -> void:
	var packed := stage_scene
	if packed == null and ResourceLoader.exists(stage_path):
		packed = load(stage_path) as PackedScene
	if packed != null:
		# Stage dirender di SubViewport sendiri supaya Camera2D milik stage
		# (zoom 0.5) tidak ikut menggeser/memperkecil UI menu.
		var svc := SubViewportContainer.new()
		svc.stretch = true
		add_child(svc)
		_fill(svc)
		var vp := SubViewport.new()
		vp.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
		svc.add_child(vp)
		vp.add_child(packed.instantiate())
		_has_stage = true
		var dim := ColorRect.new()
		dim.color = Color(INK, 0.4) # redupkan stage supaya judul dan tombol tetap terbaca
		add_child(dim)
		_fill(dim)
		return

	# cadangan kalau stage tidak ditemukan: ubin tanah neraka
	var ground := TextureRect.new()
	ground.texture = _tex("Props/Assets/Tiles/Nether_Realm/Tile Neraka Red.png")
	ground.stretch_mode = TextureRect.STRETCH_TILE
	ground.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	add_child(ground)
	_fill(ground)


func _build_vignette() -> void:
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.3, 1.0])
	grad.colors = PackedColorArray([Color(INK, 0.0), Color(INK, 0.92)])
	var gt := GradientTexture2D.new()
	gt.gradient = grad
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.45)
	gt.fill_to = Vector2(1.0, 0.45)
	gt.width = 256
	gt.height = 256
	var v := TextureRect.new()
	v.texture = gt
	v.stretch_mode = TextureRect.STRETCH_SCALE
	v.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	v.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	add_child(v)
	_fill(v)


# ------------------------------------------------------------------ diorama

func _rebuild_world() -> void:
	if _world == null:
		return
	for c in _world.get_children():
		c.queue_free()
	for c in _lava_layer.get_children():
		c.queue_free()
	_bats.clear()

	var w := size.x
	var h := size.y
	if w < 10.0 or h < 10.0:
		return
	var base := h - (40.0 if _has_stage else 70.0)
	var s := 2.0 if w < 1700.0 else 3.0
	var k := w / 1152.0

	if not _has_stage:
		_build_scenery(w, base)

	# tanaman: [path, lebar frame, tinggi frame, jumlah frame, offset x dari tengah]
	var plants := [
		["Props/Assets/Tanaman/Volt berry/volt berry mutate.png", 64, 64, 6, -490.0],
		["Props/Assets/Tanaman/Daun bawang/daun bawang besar.png", 96, 96, 4, -360.0],
		["Props/Assets/Tanaman/Jagung/Jagung Mutate.png", 96, 96, 4, -230.0],
		["Props/Assets/Tanaman/Rose/Blood Thorn Roses besar.png", 64, 96, 4, 230.0],
		["Props/Assets/Tanaman/Kentang/Kentang besar.png", 64, 64, 4, 360.0],
		["Props/Assets/Tanaman/Dandelion/dandelion besar.png", 96, 96, 4, 490.0],
	]
	for p in plants:
		if absf(p[4]) * k > w * 0.46:
			continue # layar sempit: lewati tanaman terluar
		var spr := _anim(p[0], p[1], p[2], p[3], 6.0, 0)
		if spr == null:
			continue
		spr.scale = Vector2(s, s)
		spr.position = Vector2(w * 0.5 + p[4] * k - p[1] * s * 0.5, base - p[2] * s)
		spr.frame = randi() % p[3]
		_world.add_child(spr)

	# petani (baris 0 = menghadap bawah)
	var farmer := _anim("Props/Farm RPG FREE 16x16 - Tiny Asset Pack/Character/Idle_expanded.png", 32, 32, 4, 5.0, 0)
	if farmer:
		var fs := s + 1.0
		farmer.scale = Vector2(fs, fs)
		farmer.position = Vector2(w * 0.5 - 16.0 * fs, base - 32.0 * fs)
		_world.add_child(farmer)

	# kelelawar
	for i in 2:
		var bat := _anim("enemy/bat_free/png/atlas/bat_idle_down.png", 64, 64, 6, 10.0, 0)
		if bat == null:
			continue
		bat.scale = Vector2(2.0, 2.0)
		bat.position = Vector2(w * (0.2 + 0.5 * i), 0.0)
		_world.add_child(bat)
		_bats.append({"node": bat, "speed": 70.0 + 40.0 * i, "y": h * (0.08 + 0.17 * i), "phase": float(i) * 2.0})

	if not _has_stage:
		_build_lava(w, h)

## Dekorasi tambahan, hanya dipakai kalau stage tidak tersedia.
func _build_scenery(w: float, base: float) -> void:
	# props di sisi atas (indeks di Props.png: 1 kristal, 3 pohon mati, 4 tengkorak, 5 tulang rusuk)
	_prop(3, Vector2(w * 0.04, base - 330.0))
	_prop(4, Vector2(w * 0.17, base - 250.0))
	_prop(1, Vector2(w * 0.85, base - 330.0))
	_prop(5, Vector2(w * 0.73, base - 250.0))

	# petak tanah
	var bed := TextureRect.new()
	bed.texture = _tex("Props/Assets/Tiles/Nether_Realm/Tanah Tanaman.png")
	bed.stretch_mode = TextureRect.STRETCH_TILE
	bed.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_world.add_child(bed)
	bed.position = Vector2(w * 0.06, base - 22.0)
	bed.size = Vector2(w * 0.88, 44.0)


func _build_lava(w: float, h: float) -> void:
	# lava
	var edge := ColorRect.new()
	edge.color = INK
	_lava_layer.add_child(edge)
	edge.position = Vector2(0.0, h - LAVA_H - 4.0)
	edge.size = Vector2(w, 4.0)
	for i in int(ceil(w / LAVA_H)) + 1:
		var tile := _anim("Props/Assets/Tiles/Nether_Realm/Lava.png", 64, 64, 4, 3.3, 0)
		if tile == null:
			break
		tile.position = Vector2(i * LAVA_H, h - LAVA_H)
		tile.frame = i % 4
		_lava_layer.add_child(tile)


func _prop(index: int, pos: Vector2) -> void:
	var tex := _tex("Props/Assets/Props.png")
	if tex == null:
		return
	var sp := Sprite2D.new()
	sp.texture = tex
	sp.region_enabled = true
	sp.region_rect = Rect2(index * 64, 0, 64, 64)
	sp.centered = false
	sp.scale = Vector2(2.0, 2.0)
	sp.position = pos
	_world.add_child(sp)


# --------------------------------------------------------------------- menu

func _build_menu() -> void:
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_bottom", 150)
	add_child(margin)
	_fill(margin)
	margin.mouse_filter = Control.MOUSE_FILTER_PASS

	var center := CenterContainer.new()
	margin.add_child(center)

	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 12)
	center.add_child(box)

	var titles := VBoxContainer.new()
	titles.add_theme_constant_override("separation", -14)
	titles.add_child(_title("Gardener’s"))
	titles.add_child(_title("Wrath"))
	box.add_child(titles)

	var tag := Label.new()
	tag.text = "One watering can, a handful of seeds, and a whole lot of demons."
	tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tag.add_theme_font_size_override("font_size", 20)
	tag.add_theme_color_override("font_color", BONE)
	tag.add_theme_color_override("font_outline_color", INK)
	tag.add_theme_constant_override("outline_size", 6)
	if ui_font:
		tag.add_theme_font_override("font", ui_font)
	box.add_child(tag)

	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 8)
	box.add_child(gap)

	_start_btn = _button("Start", 44, Vector2(340, 70))
	_start_btn.pressed.connect(_on_start)
	box.add_child(_start_btn)

	var options := _button("Options", 34, Vector2(340, 58))
	options.pressed.connect(func(): options_pressed.emit())
	box.add_child(options)

	_quit_btn = _button("Quit", 34, Vector2(340, 58))
	_quit_btn.pressed.connect(_on_quit)
	box.add_child(_quit_btn)


func _title(text: String) -> Label:
	var back := Label.new()
	_style_title(back, text)
	back.add_theme_color_override("font_color", INK)
	back.add_theme_color_override("font_outline_color", INK)
	back.add_theme_constant_override("outline_size", 14)
	back.add_theme_color_override("font_shadow_color", Color("5a1208"))
	back.add_theme_constant_override("shadow_offset_y", 8)
	back.add_theme_constant_override("shadow_outline_size", 14)

	var front := Label.new()
	_style_title(front, text)
	front.material = _lava_material # isi huruf = animasi lava
	back.add_child(front)
	front.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return back


func _style_title(l: Label, text: String) -> void:
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 76)
	if ui_font:
		l.add_theme_font_override("font", ui_font)


func _button(text: String, font_size: int, min_size: Vector2) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = min_size
	b.focus_mode = Control.FOCUS_ALL
	b.add_theme_font_size_override("font_size", font_size)
	if ui_font:
		b.add_theme_font_override("font", ui_font)
	b.add_theme_color_override("font_color", BONE)
	for c in ["font_hover_color", "font_focus_color", "font_pressed_color"]:
		b.add_theme_color_override(c, Color.WHITE)
	b.add_theme_color_override("font_outline_color", INK)
	b.add_theme_constant_override("outline_size", 6)

	var soil := _soil_box("Props/Assets/Tiles/Nether_Realm/Tanah Tanaman.png")
	var wet := _soil_box("Props/Assets/Tiles/Nether_Realm/Tanah Tanaman Basah.png")
	b.add_theme_stylebox_override("normal", soil)
	b.add_theme_stylebox_override("hover", wet)
	b.add_theme_stylebox_override("pressed", wet)
	b.add_theme_stylebox_override("focus", _focus_box())
	# tombol yang sedang dipilih (keyboard/gamepad/mouse) tampil sebagai tanah basah
	b.focus_entered.connect(func(): b.add_theme_stylebox_override("normal", wet))
	b.focus_exited.connect(func(): b.add_theme_stylebox_override("normal", soil))
	b.mouse_entered.connect(b.grab_focus)
	return b


func _soil_box(rel: String) -> StyleBoxTexture:
	var sb := StyleBoxTexture.new()
	sb.texture = _tex(rel)
	sb.texture_margin_left = 1
	sb.texture_margin_right = 1
	sb.texture_margin_top = 1
	sb.texture_margin_bottom = 1
	sb.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
	sb.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
	return sb


func _focus_box() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.draw_center = false
	sb.border_color = BONE
	sb.set_border_width_all(4)
	sb.set_expand_margin_all(6)
	return sb


# -------------------------------------------------------------------- aksi

func _on_start() -> void:
	start_pressed.emit()
	var target := start_scene if start_scene != "" else FIRST_STAGE
	if not ResourceLoader.exists(target):
		push_error("StartMenu: scene tujuan tidak ditemukan: " + target)
		return
	_start_btn.disabled = true
	var tween := create_tween()
	tween.tween_property(self, "modulate:a", 0.0, 0.4)
	await tween.finished
	get_tree().change_scene_to_file(target)


func _on_quit() -> void:
	quit_pressed.emit()
	get_tree().quit()


# ------------------------------------------------------------------ helper

func _fill(c: Control) -> void:
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _tex(rel: String) -> Texture2D:
	var path := asset_root.path_join(rel)
	if not ResourceLoader.exists(path):
		push_warning("StartMenu: aset tidak ditemukan: " + path)
		return null
	return load(path) as Texture2D


## Membuat AnimatedSprite2D dari sprite sheet satu baris/kolom (frame ke samping).
func _anim(rel: String, fw: int, fh: int, frames: int, fps: float, row: int) -> AnimatedSprite2D:
	var tex := _tex(rel)
	if tex == null:
		return null
	var sf := SpriteFrames.new()
	sf.set_animation_speed("default", fps)
	sf.set_animation_loop("default", true)
	for i in frames:
		var at := AtlasTexture.new()
		at.atlas = tex
		at.region = Rect2(i * fw, row * fh, fw, fh)
		sf.add_frame("default", at)
	var s := AnimatedSprite2D.new()
	s.sprite_frames = sf
	s.centered = false
	s.play("default")
	return s
