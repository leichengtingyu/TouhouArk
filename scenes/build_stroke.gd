extends RefCounted
## 每次按下独立去重。补齐两帧之间跨过的格子，沿用单次建造的校验和撤销。
var visited := {}
var last: Vector2i


func clear() -> void:
	visited.clear()


func begin(cell: Vector2i) -> void:
	visited[cell] = true
	last = cell


func extend_to(cell: Vector2i, place: Callable) -> void:
	if visited.is_empty() or cell == last:
		return
	var start := last
	var span := (cell - start).abs()
	var steps := maxi(span.x, span.y)
	last = cell
	for i in range(1, steps + 1):
		var target := Vector2i(Vector2(start).lerp(Vector2(cell), float(i) / steps).round())
		if not visited.has(target):
			visited[target] = true
			place.call(target)
