extends RefCounted

const NEIGHBOR_DIRECTIONS := [Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT]


static func has_connected_cycle(board: Dictionary, generator: Vector2i) -> bool:
	return board.has(generator) and _has_cycle(board, generator, generator, {})


static func _has_cycle(
	board: Dictionary, cell: Vector2i, parent: Vector2i, visited: Dictionary
) -> bool:
	visited[cell] = true
	for direction: Vector2i in NEIGHBOR_DIRECTIONS:
		var neighbor := cell + direction
		if neighbor == parent or not board.has(neighbor):
			continue
		if visited.has(neighbor) or _has_cycle(board, neighbor, cell, visited):
			return true
	return false
