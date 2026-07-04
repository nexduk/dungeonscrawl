extends Camera2D
class_name DmCamera

## ----- CONFIG -----
@export var pan_button: int = MOUSE_BUTTON_MIDDLE
@export var pan_speed: float = 1.0          # multiplier on mouse delta during pan
@export var zoom_step: float = 0.1
@export var zoom_min: float = 0.2
@export var zoom_max: float = 5.0

## Set this in the editor or via code after both nodes exist
@export var manager: WallManager

## ----- STATE -----

var _dragging: bool = false       # left-click drag (draw/erase box)
var _panning: bool = false        # middle-click pan

var _drag_start_world: Vector2    # world-space coords of drag anchor
var _drag_current_world: Vector2  # world-space coords of current cursor
var _snapped_to_vertex: bool = false

var _pan_last: Vector2            # previous screen position for pan delta

func _ready() -> void:
	if manager == null:
		push_warning("No Wall Manager assigned to DM Camera!")
		return

	manager.request_redraw()
	print("wall manager found.")
	set_process_input(true)

# func _process(delta: float) -> void:

## ----- INPUT -----
func _input(event: InputEvent) -> void:
	# ---- ZOOM ----
	if event is InputEventMouseButton:
		if event.pressed:
			if event.button_index == MOUSE_BUTTON_WHEEL_UP:
				_apply_zoom(-zoom_step, event.position)
				return
			elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				_apply_zoom(zoom_step, event.position)
				return

	# ---- PAN ----
	if event is InputEventMouseButton and event.button_index == pan_button:
		_panning = event.pressed
		if _panning:
			_pan_last = event.position
		return

	if event is InputEventMouseMotion and _panning:
		var delta = event.position - _pan_last
		_pan_last = event.position
		position -= delta / zoom.x * pan_speed
		# redraw manager so the grid follows the camera
		if manager:
			manager.request_redraw()
			print("redraw...")
		return

	# ---- DRAW / ERASE DRAG ----
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_drag_start_world = manager.snap_point(screen_to_world(event.position))
			_drag_current_world = _drag_start_world
			_dragging = true
		else:
			if _dragging and manager:
				manager.on_drag_finished(_drag_start_world, _drag_current_world)
			_dragging = false
		queue_redraw()
		return

	if event is InputEventMouseMotion and _dragging:
		var raw_world := screen_to_world(event.position)
		var snapped := manager.snap_point(raw_world)
		_snapped_to_vertex = (snapped != manager._snap_to_grid(raw_world))
		_drag_current_world = snapped
			
		queue_redraw()
		return


## ----- COORDINATE HELPERS -----
func screen_to_world(screen_pos: Vector2) -> Vector2:
	return get_canvas_transform().affine_inverse() * screen_pos


## ----- ZOOM (zooms toward cursor) -----
func _apply_zoom(delta: float, screen_anchor: Vector2) -> void:
	var world_before := screen_to_world(screen_anchor)
	var new_zoom = clamp(zoom.x - delta, zoom_min, zoom_max)
	zoom = Vector2(new_zoom, new_zoom)
	# shift position so the point under cursor stays fixed
	var world_after := screen_to_world(screen_anchor)
	position += world_before - world_after
	if manager:
		manager.request_redraw()


## ----- PREVIEW DRAWING -----
## The camera draws the drag preview (box ghost + snap indicator) on top of
## everything in screen space so it is always crisp regardless of camera zoom.
func _draw() -> void:
	if not _dragging:
		return

	var s := world_to_screen(_drag_start_world)
	# var e := world_to_screen(_drag_current_world)
	# var e 
	print("positions")
	print(e)
	print(get_global_mouse_position())

	var min_x = min(s.x, e.x)
	var max_x = max(s.x, e.x)
	var min_y = min(s.y, e.y)
	var max_y = max(s.y, e.y)

	var rect := Rect2(Vector2(min_x, min_y), Vector2(max_x - min_x, max_y - min_y))

	var is_erase := manager.tool_mode == WallManager.Tool.ERASE
	var fill_col := Color(1, 0.3, 0.3, 0.25) if is_erase else Color(0.35, 0.32, 0.28, 0.35)
	var line_col := Color(1, 0.4, 0.4) if is_erase else Color.WHITE

	draw_rect(rect, fill_col)
	draw_rect(rect, line_col, false, 1.5)


func world_to_screen(world_pos: Vector2) -> Vector2:
	return get_canvas_transform() * world_pos
