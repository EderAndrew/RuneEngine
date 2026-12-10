extends RefCounted

const CircuitTopology = preload("res://scripts/circuit_topology.gd")
const GENERATOR_RUNE = -1
const SPLIT_RUNE = 5
const EMITTER_RUNE = 9
const AMPLIFIER_FALLOFF = 0.80
const SPLIT_DAMAGE_EXPONENT = 0.15
const AMPLIFIER_FACTORS = {4: 2.0, 7: 2.5, 8: 1.6}
const FLOW_DIRECTIONS := [Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]
const UNKNOWN_MANA_COST = -1
const RUNE_MANA_COSTS = [0, 3, 3, 5, 4, 2, 4, 6, 3, 2]


class Result:
	var has_connected_cycle: bool = false
	var operational_outputs: Dictionary = {}
	var operational_costs: Dictionary = {}
	var operational_splits: Dictionary = {}
	var emitters: Array[Dictionary] = []
	var known_mana_cost: int = 0
	var has_unknown_mana_cost: bool = false


static func compile(board: Dictionary, core: Vector2i) -> Result:
	var result := Result.new()
	result.has_connected_cycle = CircuitTopology.has_connected_cycle(board, core)
	if result.has_connected_cycle or not board.has(core):
		return result

	var operational_outputs := {}
	if not _find_operational_paths(board, core, core, operational_outputs):
		return result

	_trace(board, core, {"interval": 0.85, "element": 0},
		operational_outputs, result.emitters)
	result.operational_outputs = operational_outputs
	result.operational_costs[core] = 0
	for cell in operational_outputs:
		if cell == core:
			continue
		var rune: int = board[cell]
		var cost: int = RUNE_MANA_COSTS[rune]
		result.operational_costs[cell] = cost
		if rune == SPLIT_RUNE:
			result.operational_splits[cell] = true
		if cost == UNKNOWN_MANA_COST:
			result.has_unknown_mana_cost = true
		else:
			result.known_mana_cost += cost
	return result


# The connected component has already been validated as a tree. Ignoring the
# immediate parent is enough to traverse it without revisiting any cell.
static func _find_operational_paths(
	board: Dictionary, cell: Vector2i, parent: Vector2i, operational_outputs: Dictionary
) -> bool:
	var rune: int = board[cell]
	var outputs: Array[Vector2i] = []
	if rune != EMITTER_RUNE:
		var output_limit := 2 if rune == SPLIT_RUNE else 1
		for direction: Vector2i in FLOW_DIRECTIONS:
			var neighbor := cell + direction
			if neighbor == parent or not board.has(neighbor):
				continue
			if _find_operational_paths(board, neighbor, cell, operational_outputs):
				outputs.append(neighbor)
				if outputs.size() == output_limit:
					break
			# Ordinary runes retain their first-neighbor priority, even at a dead end.
			if rune != SPLIT_RUNE and rune != GENERATOR_RUNE:
				break
		if outputs.is_empty():
			return false
	operational_outputs[cell] = outputs
	return true


static func _trace(
	board: Dictionary,
	p: Vector2i,
	stats: Dictionary,
	operational_outputs: Dictionary,
	emitters: Array[Dictionary],
	amplifier_count: int = 0,
	amplification: float = 1.0,
	damage_divisor: float = 1.0,
) -> void:
	stats = stats.duplicate()
	var kind: int = board[p]
	if AMPLIFIER_FACTORS.has(kind):
		var factor: float = AMPLIFIER_FACTORS[kind]
		amplification *= 1.0 + (factor - 1.0) * pow(AMPLIFIER_FALLOFF, amplifier_count)
		amplifier_count += 1
	match kind:
		1: stats.element = 1
		2: stats.element = 2
		3: stats.element = 3
		6: stats.interval *= 0.65
		7:
			stats.interval *= 1.7
		EMITTER_RUNE:
			stats.damage = 10.0 * amplification / damage_divisor
			stats.pos = p
			stats.timer = 0.0
			emitters.append(stats)
			return
	var outputs: Array[Vector2i] = operational_outputs[p]
	if kind == SPLIT_RUNE:
		damage_divisor *= pow(float(outputs.size()), SPLIT_DAMAGE_EXPONENT)
	for output in outputs:
		_trace(board, output, stats, operational_outputs, emitters,
			amplifier_count, amplification, damage_divisor)
