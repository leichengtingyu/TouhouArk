class_name CellFootprint
extends RefCounted
## Optional masks use top-left pixel-grid coordinates. Legacy rectangles
## retain their historical row step, including sparse cross-deck rows.

static func parse(raw: Variant, size: Vector2i) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if not raw is Array or raw.is_empty():
		return result
	for entry: Variant in raw:
		var offset: Vector2i
		if entry is Vector2i:
			offset = entry
		elif entry is Array and entry.size() == 2:
			for number: Variant in entry:
				if not (number is int or number is float) or not is_finite(float(number)) or number != floor(number) or number < 0 or number >= maxi(size.x, size.y):
					return []
			offset = Vector2i(int(entry[0]), int(entry[1]))
		else:
			return []
		if not Rect2i(Vector2i.ZERO, size).has_point(offset):
			return []
		if not result.has(offset):
			result.append(offset)
	result.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.y < b.y or (a.y == b.y and a.x < b.x))
	return result


static func offsets(size: Vector2i, mask: Array[Vector2i]) -> Array[Vector2i]:
	if not mask.is_empty():
		return mask.duplicate()
	var result: Array[Vector2i] = []
	for y: int in size.y:
		for x: int in size.x:
			result.append(Vector2i(x, y))
	return result


static func cells(origin: Vector2i, size: Vector2i, step: int, mask: Array[Vector2i]) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for offset: Vector2i in offsets(size, mask):
		result.append(origin + Vector2i(offset.x, offset.y * step))
	return result


## Legacy space checks include the intervening visual rows for sparse decks.
static func space_cells(origin: Vector2i, size: Vector2i, step: int, mask: Array[Vector2i]) -> Array[Vector2i]:
	if not mask.is_empty():
		return cells(origin, size, step, mask)
	var dy := (size.y - 1) * step
	return cells(origin + Vector2i(0, mini(0, dy)), Vector2i(size.x, 1 + absi(dy)), 1, [])


