class_name Bloom
extends CanvasLayer
## Настоящее неоновое свечение (bloom), которое работает и на телефонах.
## 1) Мир рендерится второй раз в маленький буфер (SubViewport, 1/4 разрешения) —
##    он «смотрит» в тот же World2D, что и основная камера.
## 2) Второй буфер размывает яркие места шейдером bloom_blur.
## 3) Результат растягивается на весь экран и складывается с картинкой (аддитивно).
## Размытие в маленьком буфере стоит в 16 раз дешевле, чем на полном экране.

var DOWNSCALE := 4.0
var _mobile := false
var _frame := 0

var intensity := 1.7
var _world_vp: SubViewport
var _blur_vp: SubViewport
var _blur_rect: TextureRect
var _out: TextureRect


func _ready() -> void:
	layer = 1
	# Оптимизация для телефонов: буфер меньше (1/6) и обновляется через кадр
	_mobile = OS.has_feature("mobile") or OS.has_feature("web")
	if _mobile:
		DOWNSCALE = 6.0
	_world_vp = SubViewport.new()
	_world_vp.world_2d = get_viewport().world_2d
	_world_vp.disable_3d = true
	_world_vp.transparent_bg = false
	_world_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_world_vp)

	_blur_vp = SubViewport.new()
	_blur_vp.disable_3d = true
	_blur_vp.transparent_bg = false
	_blur_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_blur_vp)
	_blur_rect = TextureRect.new()
	_blur_rect.texture = _world_vp.get_texture()
	_blur_rect.stretch_mode = TextureRect.STRETCH_SCALE
	_blur_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	var blur_mat := ShaderMaterial.new()
	blur_mat.shader = load("res://shaders/bloom_blur.gdshader")
	_blur_rect.material = blur_mat
	_blur_vp.add_child(_blur_rect)

	_out = TextureRect.new()
	_out.texture = _blur_vp.get_texture()
	_out.set_anchors_preset(Control.PRESET_FULL_RECT)
	_out.stretch_mode = TextureRect.STRETCH_SCALE
	_out.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_out.material = FX.add_mat
	add_child(_out)
	_resize()
	get_viewport().size_changed.connect(_resize)


func _resize() -> void:
	var s := get_viewport().get_visible_rect().size
	var small := Vector2i(maxi(16, int(s.x / DOWNSCALE)), maxi(16, int(s.y / DOWNSCALE)))
	_world_vp.size = small
	_blur_vp.size = small
	_blur_rect.size = Vector2(small)


func _process(_delta: float) -> void:
	# Маленький буфер повторяет положение основной камеры, но в уменьшенном масштабе
	_world_vp.canvas_transform = Transform2D().scaled(Vector2.ONE / DOWNSCALE) * get_viewport().canvas_transform
	if _mobile:
		_frame += 1
		var mode := SubViewport.UPDATE_ALWAYS if _frame % 2 == 0 else SubViewport.UPDATE_DISABLED
		_world_vp.render_target_update_mode = mode
		_blur_vp.render_target_update_mode = mode
	_out.modulate = Color(intensity, intensity, intensity, 1.0)
