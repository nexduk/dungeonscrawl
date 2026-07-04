extends Node2D
class_name WallManager

## ----- ENUMS -----
enum Tool { DRAW, ERASE }

## ----- CONFIG -----
@export var base_grid_size: float = 10.0
@export var grid_subdivisions: int = 1        # snap unit = base_grid_size / subdivisions
@export var vertex_snap_radius: float = 12.0  # world-space px for vertex snapping
@export var tool_mode: int = Tool.DRAW
@export var show_grid: bool = true
@export var grid_color: Color = Color(1, 1, 1, 0.05)
@export var cam: Camera2D 
## ----- LAYER STATE -----
## Each entry: { "node": WallLayer, "name": String, "visible": bool, "locked": bool }
var layers: Array[Dictionary] = []
var active_layer_index: int = 0


func _ready() -> void:
	# Start with one default layer so the editor is usable immediately
	add_layer("Layer 0")
	if not cam:
		push_warning("Camera not assigned to Wall Manager!")
		return


## ----- SNAPPING (owned here so Camera can call it without knowing layers) -----
func current_grid_size() -> float:
	return base_grid_size / float(max(grid_subdivisions, 1))


func snap_point(p: Vector2) -> Vector2:
	var v := _nearest_existing_vertex(p)
	if v.x != INF:
		return v
	return _snap_to_grid(p)


func _snap_to_grid(p: Vector2) -> Vector2:
	var g := current_grid_size()
	return Vector2(round(p.x / g) * g, round(p.y / g) * g)


## Exposed so Camera can compare snapped vs grid-only to decide dot colour
func _snap_to_grid_pub(p: Vector2) -> Vector2:
	return _snap_to_grid(p)


func _nearest_existing_vertex(p: Vector2) -> Vector2:
	var best := Vector2(INF, INF)
	var best_dist := vertex_snap_radius
	for ld in layers:
		if not ld["visible"]:
			continue
		for w in ld["node"].walls:
			for vtx: Vector2 in w["poly"]:
				var d := p.distance_to(vtx)
				if d < best_dist:
					best_dist = d
					best = vtx
	return best


## ----- CALLED BY CAMERA -----
func on_drag_finished(world_start: Vector2, world_end: Vector2) -> void:
	if layers.is_empty():
		return
	var ld := layers[active_layer_index]
	if ld["locked"]:
		return

	var layer := ld["node"] as WallLayer
	var box := _make_box(world_start, world_end)
	if box.is_empty():
		return

	match tool_mode:
		Tool.DRAW:
			layer.add_wall_polygon(box)
		Tool.ERASE:
			layer.subtract_polygon(box)

	queue_redraw()


func request_redraw() -> void:
	queue_redraw()


func _make_box(a: Vector2, b: Vector2) -> PackedVector2Array:
	var min_x = min(a.x, b.x)
	var max_x = max(a.x, b.x)
	var min_y = min(a.y, b.y)
	var max_y = max(a.y, b.y)
	var g := current_grid_size()
	if (max_x - min_x) < g * 0.5 or (max_y - min_y) < g * 0.5:
		return PackedVector2Array()
	return PackedVector2Array([
		Vector2(min_x, min_y),
		Vector2(max_x, min_y),
		Vector2(max_x, max_y),
		Vector2(min_x, max_y),
	])


## ----- LAYER MANAGEMENT -----
func add_layer(layer_name: String = "") -> int:
	var node := WallLayer.new()
	add_child(node)
	var idx := layers.size()
	var name := layer_name if layer_name != "" else "Layer %d" % idx
	layers.append({"node": node, "name": name, "visible": true, "locked": false})
	return idx


func remove_layer(idx: int) -> void:
	if layers.size() <= 1:
		push_warning("WallManager: cannot remove the last layer.")
		return
	var ld := layers[idx]
	ld["node"].queue_free()
	layers.remove_at(idx)
	active_layer_index = clamp(active_layer_index, 0, layers.size() - 1)


func set_active_layer(idx: int) -> void:
	if idx >= 0 and idx < layers.size():
		active_layer_index = idx


func set_layer_visible(idx: int, v: bool) -> void:
	layers[idx]["visible"] = v
	layers[idx]["node"].visible = v
	queue_redraw()


func set_layer_locked(idx: int, v: bool) -> void:
	layers[idx]["locked"] = v


func rename_layer(idx: int, new_name: String) -> void:
	layers[idx]["name"] = new_name


## Returns a deep copy of a layer as a new WallLayer node (not yet in the scene).
## Add it yourself: wall_manager.add_child(copy)
func duplicate_layer(idx: int) -> Dictionary:
	var src := layers[idx]["node"] as WallLayer
	var copy := src.duplicate_layer()
	add_child(copy)
	var new_name = layers[idx]["name"] + " (copy)"
	var new_idx := layers.size()
	layers.append({"node": copy, "name": new_name, "visible": true, "locked": false})
	return layers[new_idx]


## ----- BOUNDARY / GRAPHICS API -----
## Returns all walls across all visible layers, tagged with layer info.
## Use this in your renderer to draw per-room graphics keyed by id+label.
func get_all_boundaries() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i in layers.size():
		var ld := layers[i]
		if not ld["visible"]:
			continue
		for w in ld["node"].walls:
			out.append({
				"layer_index": i,
				"layer_name":  ld["name"],
				"id":          w["id"],
				"label":       w["label"],
				"poly":        w["poly"],
			})
	return out


## Get the wall+layer under a world-space point (for click-to-select in your editor)
func get_boundary_at(world_point: Vector2) -> Dictionary:
	for i in layers.size():
		var ld := layers[i]
		if not ld["visible"]:
			continue
		var hit = ld["node"].get_wall_at(world_point)
		if not hit.is_empty():
			return {
				"layer_index": i,
				"layer_name":  ld["name"],
				"id":          hit["id"],
				"label":       hit["label"],
				"poly":        hit["poly"],
			}
	return {}


## Rename a wall boundary by its id, on a specific layer
func set_boundary_label(layer_idx: int, wall_id: int, new_label: String) -> void:
	layers[layer_idx]["node"].set_label(wall_id, new_label)


## ----- DRAW (grid only — walls drawn by their own WallLayer nodes) -----
func _draw() -> void:
	if show_grid:
		_draw_grid()


func _draw_grid() -> void:
	var g := current_grid_size()
	var view := get_viewport_rect().size

	var cam_pos := cam.global_position

	var half_w := (view.x / cam.zoom.x) / 2.0
	var half_h := (view.y / cam.zoom.y) / 2.0


	var sx = floor((cam_pos.x - half_w) / g) * g
	var ex = ceil((cam_pos.x + half_w) / g) * g
	var sy = floor((cam_pos.y - half_h) / g) * g
	var ey = ceil((cam_pos.y + half_h) / g) * g

	var x = sx
	while x <= ex:
		draw_line(Vector2(x, sy), Vector2(x, ey), grid_color, 1.0)
		x += g

	var y = sy
	while y <= ey:
		draw_line(Vector2(sx, y), Vector2(ex, y), grid_color, 1.0)
		y += g
