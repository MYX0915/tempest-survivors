extends Node

signal closing
signal ready_to_quit

var _closing := false
var _cancelled := false


func _ready() -> void:
	get_tree().auto_accept_quit = false


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		request_close()


func request_close(exit_code := 0) -> void:
	if _closing:
		return
	_closing = true
	_cancelled = false
	_close.call_deferred(exit_code)


func cancel_close() -> void:
	_cancelled = true


func _close(exit_code: int) -> void:
	var tree := get_tree()
	closing.emit()
	if _cancelled:
		_closing = false
		return
	tree.unload_current_scene()
	await tree.process_frame
	if DisplayServer.get_name() != "headless":
		# The mixer needs real time to retire playback refs even when rendering at fixed FPS.
		var seconds := clampf(AudioServer.get_output_latency() + 0.08, 0.12, 0.30)
		var until := Time.get_ticks_usec() + roundi(seconds * 1000000.0)
		while Time.get_ticks_usec() < until:
			await tree.process_frame
	ready_to_quit.emit()
	tree.quit(exit_code)
