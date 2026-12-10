extends "res://tests/circuit_topology_check.gd"

const PATH := [
	Vector2i(1, 2), Vector2i(1, 1), Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0),
	Vector2i(4, 0), Vector2i(5, 0), Vector2i(5, 1), Vector2i(5, 2),
]


func line(runes: Array) -> Dictionary:
	var board := {CORE: -1}
	for index in range(runes.size()):
		board[PATH[index]] = runes[index]
	board[PATH[runes.size()]] = 9
	return board


func run() -> void:
	var passed := check("First Charge keeps full bonus", matches(line([7]), 8, [25.0]))
	for fixture in [[4, 2.0, 4], [8, 1.7, 3]]:
		var stack := []
		var damage := 10.0
		for index in range(8):
			stack.append(fixture[0])
			damage *= 1.0 + (fixture[1] - 1.0) * pow(0.8, index)
			passed = check("Rune %d stacked %d times" % [fixture[0], index + 1],
				matches(line(stack), 2 + fixture[2] * stack.size(), [damage])) and passed

	passed = check("Charge, Boost, Echo share one count",
		matches(line([7, 4, 8]), 15, [65.16])) and passed
	passed = check("Echo, Boost, Charge have a different order result",
		matches(line([8, 4, 7]), 15, [59.976])) and passed
	var speed_board := line([7, 6, 1, 4, 8])
	var speed_result := Compiler.compile(speed_board, CORE)
	passed = check("Speed and Fire preserve amplification count and cadence",
		matches(speed_board, 22, [65.16])
		and is_equal_approx(speed_result.emitters[0].interval, 0.85 * 1.7 * 0.65)
		and speed_result.emitters[0].element == 1) and passed
	var reversed_board := {}
	var cells := speed_board.keys()
	cells.reverse()
	for cell in cells:
		reversed_board[cell] = speed_board[cell]
	passed = check("Placement order and recompilation do not affect the path",
		matches(reversed_board, 22, [65.16]) and matches(speed_board, 22, [65.16])) and passed

	var diverging := {CORE: -1, ENTRY: 4, RIGHT: 5, Vector2i(3, 2): 8,
		Vector2i(4, 2): 9, ABOVE_RIGHT: 7, Vector2i(2, 0): 9}
	passed = check("Both Split outputs inherit the same Boost count",
		matches(diverging, 19, [20.0 * 1.56 / pow(2.0, 0.15), 20.0 * 2.2 / pow(2.0, 0.15)])) and passed
	diverging[Vector2i(2, 3)] = 7
	diverging[Vector2i(2, 4)] = 9
	passed = check("Third Split output contributes no damage or cost",
		matches(diverging, 19, [20.0 * 1.56 / pow(2.0, 0.15), 20.0 * 2.2 / pow(2.0, 0.15)])) and passed
	diverging.erase(Vector2i(4, 2))
	diverging.erase(Vector2i(2, 4))
	passed = check("Incomplete amplified outputs leave a full single path",
		matches(diverging, 14, [44.0])) and passed

	var nested_damage := 20.0 / pow(4.0, 0.15)
	var nested := {CORE: -1, ENTRY: 4, RIGHT: 5, ABOVE_RIGHT: 9,
		Vector2i(3, 2): 8, Vector2i(4, 2): 5, Vector2i(5, 2): 7,
		Vector2i(5, 3): 9, Vector2i(4, 1): 4, Vector2i(4, 0): 9}
	passed = check("Nested siblings independently inherit Boost and Echo",
		matches(nested, 27, [nested_damage * 1.56 * 1.96, nested_damage * 1.56 * 1.64,
				20.0 / pow(2.0, 0.15)])) and passed

	var game = load("res://main.tscn").instantiate()
	root.add_child(game)
	game.board = line([6, 6, 6, 6, 6, 4])
	game.start_wave()
	game.remaining = 0
	game.enemies = [{"pos": Vector2(500, 200), "hp": 300.0, "maxhp": 300.0, "kind": 0,
		"speed": 0.0, "slow": 0.0, "burn": 0.0}]
	game._process(0.01)
	passed = check("Cadence floor and one terminal efficiency factor at impact",
		is_equal_approx(game.emitters[0].timer, 0.12)
		and is_equal_approx(game.emitters[0].damage, 20.0)
		and is_equal_approx(300.0 - game.enemies[0].hp, 20.0 * 20.0 / 26.0)) and passed
	quit(0 if passed else 1)
