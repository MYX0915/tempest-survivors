extends Node3D

const PixelFx = preload("res://game/fx.gd")
const LIMIT := 256
const VISUAL_CAP := 48
const BACKGROUND_CAP := 16
var painted := false
var _active_visuals := 0
var created := 0
var reused := 0
var _available: Array[PixelFx] = []


func take(sheet: Texture2D, data: Dictionary, scale_pixel: float, at: Vector3, manual := false, background := false) -> PixelFx:
	if not manual and _active_visuals >= (BACKGROUND_CAP if background else VISUAL_CAP):
		return null
	var effect: PixelFx
	while not _available.is_empty():
		effect = _available.pop_back()
		if is_instance_valid(effect) and not effect.is_queued_for_deletion():
			reused += 1
			break
		effect = null
	if effect == null:
		effect = PixelFx.new()
		add_child(effect)
		effect.expired.connect(recycle)
		created += 1
	effect.configure(sheet, data, scale_pixel, painted)
	effect.managed = true
	effect.manual_lifetime = manual
	if not manual:
		_active_visuals += 1
	effect.transform = Transform3D(Basis.IDENTITY, at)
	effect.modulate = Color.WHITE
	effect.process_mode = Node.PROCESS_MODE_PAUSABLE
	effect.show()
	effect.set_process(true)
	return effect


func recycle(effect: PixelFx) -> void:
	if not effect.visible or effect.is_queued_for_deletion():
		return
	if not effect.manual_lifetime:
		_active_visuals -= 1
	effect.hide()
	effect.set_process(false)
	if _available.size() >= LIMIT:
		effect.queue_free()
	else:
		_available.append(effect)


func clear_active() -> void:
	for effect: PixelFx in get_children():
		recycle(effect)
