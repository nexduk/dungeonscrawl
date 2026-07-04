extends Node2D
class_name WallLayer

## Pure geometry node. No input handling. No camera knowledge.
## Owned and driven entirely by WallManager.

@export var wall_color: Color = Color(0.35, 0.32, 0.28)

## Each entry: { "poly": PackedVector2Array, "id": int, "label": String }
var walls: Array[Dictionary] = []
var _next_id: int = 0


## ----- ADD (UNION) -----
func add_wall_polygon(new_poly: PackedVector2Array) -> void:
	if new_poly.size() < 3:
		return

	var new_aabb := _polygon_aabb(new_poly)
	var candidate_indices: Array[int] = []
	for i in walls.size():
		if _aabb_overlap(new_aabb, _polygon_aabb(walls[i]["poly"])):
			candidate_indices.append(i)

	if candidate_indices.is_empty():
		walls.append(_make_wall_entry(new_poly))
		queue_redraw()
		return

	var working: Array[Dictionary] = [{"poly": new_poly, "ids": []}]
	for idx in candidate_indices:
		working.append({"poly": walls[idx]["poly"], "ids": [walls[idx]["id"]]})

	var merged := _union_all_tagged(working)

	var kept: Array[Dictionary] = []
	for i in walls.size():
		if not candidate_indices.has(i):
			kept.append(walls[i])
	for m in merged:
		kept.append(_resolve_label_for_merge(m))

	walls = kept
	queue_redraw()


func _union_all_tagged(items: Array[Dictionary]) -> Array[Dictionary]:
	var result := items.duplicate(true)
	var changed := true

	while changed:
		changed = false
		for i in range(result.size()):
			if result[i]["poly"].is_empty():
				continue
			for j in range(i + 1, result.size()):
				if result[j]["poly"].is_empty():
					continue
				if not _aabb_overlap(_polygon_aabb(result[i]["poly"]), _polygon_aabb(result[j]["poly"])):
					continue
				var merged_pair := Geometry2D.merge_polygons(result[i]["poly"], result[j]["poly"])
				if merged_pair.size() == 1:
					result[i]["poly"] = merged_pair[0]
					result[i]["ids"]  = result[i]["ids"] + result[j]["ids"]
					result[j]["poly"] = PackedVector2Array()
					result[j]["ids"]  = []
					changed = true

		var compacted: Array[Dictionary] = []
		for r in result:
			if not r["poly"].is_empty():
				compacted.append(r)
		result = compacted

	return result


func _resolve_label_for_merge(merge_entry: Dictionary) -> Dictionary:
	var ids: Array = merge_entry["ids"]
	if ids.is_empty():
		return _make_wall_entry(merge_entry["poly"])

	ids.sort()
	var keep_id: int = ids[0]
	var label := "Wall_%d" % keep_id
	for w in walls:
		if w["id"] == keep_id and w.has("label"):
			label = w["label"]
			break
	return {"poly": merge_entry["poly"], "id": keep_id, "label": label}


func _make_wall_entry(poly: PackedVector2Array) -> Dictionary:
	var id := _next_id
	_next_id += 1
	return {"poly": poly, "id": id, "label": "Wall_%d" % id}


## ----- SUBTRACT (ERASE) -----
func subtract_polygon(cut_poly: PackedVector2Array) -> void:
	if cut_poly.size() < 3:
		return

	var cut_aabb := _polygon_aabb(cut_poly)
	var new_walls: Array[Dictionary] = []
	var any_changed := false

	for w in walls:
		if not _aabb_overlap(cut_aabb, _polygon_aabb(w["poly"])):
			new_walls.append(w)
			continue

		var pieces := Geometry2D.clip_polygons(w["poly"], cut_poly)

		if pieces.is_empty():
			any_changed = true
			continue

		any_changed = true
		if pieces.size() == 1:
			new_walls.append({"poly": pieces[0], "id": w["id"], "label": w["label"]})
		else:
			for k in pieces.size():
				new_walls.append({
					"poly":  pieces[k],
					"id":    _next_id,
					"label": "%s_%d" % [w["label"], k]
				})
				_next_id += 1

	if any_changed:
		walls = new_walls
		queue_redraw()


## ----- LABEL API -----
func set_label(id: int, new_label: String) -> void:
	for w in walls:
		if w["id"] == id:
			w["label"] = new_label
			return


func get_wall_at(point: Vector2) -> Dictionary:
	for w in walls:
		if Geometry2D.is_point_in_polygon(point, w["poly"]):
			return w
	return {}


func get_boundaries() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for w in walls:
		out.append({"id": w["id"], "label": w["label"], "poly": w["poly"]})
	return out


## ----- LAYER COPY -----
func duplicate_layer() -> WallLayer:
	var copy := WallLayer.new()
	copy.wall_color = wall_color
	var copied: Array[Dictionary] = []
	for w in walls:
		copied.append({"poly": w["poly"].duplicate(), "id": w["id"], "label": w["label"]})
	copy.walls = copied
	copy._next_id = _next_id
	return copy


## ----- HELPERS -----
func _polygon_aabb(poly: PackedVector2Array) -> Rect2:
	if poly.is_empty():
		return Rect2()
	var r := Rect2(poly[0], Vector2.ZERO)
	for p in poly:
		r = r.expand(p)
	return r


func _aabb_overlap(a: Rect2, b: Rect2) -> bool:
	return a.grow(0.5).intersects(b.grow(0.5))


## ----- DRAW -----
func _draw() -> void:
	for w in walls:
		var poly: PackedVector2Array = w["poly"]
		if poly.size() < 3:
			continue

		draw_colored_polygon(poly, wall_color)

		var outline := poly.duplicate()
		outline.append(poly[0])
		draw_polyline(outline, wall_color.darkened(0.4), 1.5)

		var centroid := _centroid(poly)
		draw_string(
			ThemeDB.fallback_font, centroid, w["label"],
			HORIZONTAL_ALIGNMENT_CENTER, -1, 11,
			Color(1, 1, 1, 0.75)
		)


func _centroid(poly: PackedVector2Array) -> Vector2:
	var sum := Vector2.ZERO
	for p in poly:
		sum += p
	return sum / poly.size()
