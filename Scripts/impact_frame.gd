extends ColorRect
signal finished

enum Mode { FLASH, POSITIVE, NEGATIVE, BURST }

const SEQUENCE = [
	{"mode": Mode.FLASH,    "time": 0.04, "zoom": 0.00, "lines": 0.0, "accent": 0.0, "shake": 0.000},
	{"mode": Mode.NEGATIVE, "time": 0.08, "zoom": 0.05, "lines": 1.0, "accent": 0.0, "shake": 0.004},
	{"mode": Mode.POSITIVE, "time": 0.04, "zoom": 0.10, "lines": 1.0, "accent": 0.0, "shake": 0.004},
	{"mode": Mode.BURST,    "time": 0.12, "zoom": 0.18, "lines": 1.0, "accent": 1.0, "shake": 0.008},
	{"mode": Mode.NEGATIVE, "time": 0.04, "zoom": 0.22, "lines": 1.0, "accent": 0.0, "shake": 0.004},
	{"mode": Mode.POSITIVE, "time": 0.04, "zoom": 0.24, "lines": 0.0, "accent": 0.0, "shake": 0.000},
	{"mode": Mode.FLASH,    "time": 0.05, "zoom": 0.00, "lines": 0.0, "accent": 0.0, "shake": 0.000},
]

@export var hit_sound: AudioStreamPlayer
@export var kick_fov := 18.0
@export var kick_shake := 0.35
@export var recover_time := 0.4
@export var fade_time := 0.18

var _playing := false
var _base_fov := -1.0


func _ready():
	process_mode = Node.PROCESS_MODE_ALWAYS
	if hit_sound:
		hit_sound.process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false


func play_at_world(camera: Camera3D, world_position: Vector3) -> void:
	var viewport_size := get_viewport().get_visible_rect().size
	var screen_position := camera.unproject_position(world_position)
	play(camera, screen_position / viewport_size)


func play(camera: Camera3D = null, focus_uv := Vector2(0.5, 0.5)) -> void:
	if _playing:
		return
	_playing = true
	
	var mat := material as ShaderMaterial
	mat.set_shader_parameter("focus", focus_uv)
	mat.set_shader_parameter("opacity", 1.0)
	
	get_tree().paused = true
	visible = true
	
	if hit_sound:
		hit_sound.play()
	
	for frame_data in SEQUENCE:
		mat.set_shader_parameter("mode", frame_data.mode)
		mat.set_shader_parameter("zoom", frame_data.zoom)
		mat.set_shader_parameter("speed_lines", frame_data.lines)
		mat.set_shader_parameter("accent_amount", frame_data.accent)
		mat.set_shader_parameter("shake", frame_data.shake)
		mat.set_shader_parameter("seed", randf() * 100.0)
		await get_tree().create_timer(frame_data.time).timeout
	
	get_tree().paused = false
	_kick_camera(camera)
	
	var fade := create_tween()
	fade.tween_property(mat, "shader_parameter/opacity", 0.0, fade_time)
	await fade.finished
	
	visible = false
	_playing = false
	finished.emit()


func _kick_camera(camera: Camera3D) -> void:
	if camera == null:
		return
	
	if _base_fov < 0.0:
		_base_fov = camera.fov
	
	camera.fov = _base_fov + kick_fov
	
	var tween := create_tween().set_parallel(true)
	tween.tween_property(camera, "fov", _base_fov, recover_time) \
		.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_EXPO)
	tween.tween_method(_shake_camera.bind(camera), 0.0, 1.0, recover_time)
	tween.chain().tween_callback(_shake_camera.bind(1.0, camera))


func _shake_camera(t: float, camera: Camera3D) -> void:
	var amplitude := kick_shake * (1.0 - t)
	camera.h_offset = randf_range(-amplitude, amplitude)
	camera.v_offset = randf_range(-amplitude, amplitude)
