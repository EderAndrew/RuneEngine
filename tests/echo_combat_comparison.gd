extends "res://tests/combat_comparison.gd"


func run() -> void:
	var game = load("res://main.tscn").instantiate()
	root.add_child(game)
	var boards := {
		"linear_echo": {CORE: -1, Vector2i(1, 2): 3, Vector2i(2, 2): 4,
			Vector2i(3, 2): 4, Vector2i(4, 2): 7, Vector2i(5, 2): 6,
			Vector2i(5, 3): 4, Vector2i(5, 4): 8, Vector2i(5, 5): 9},
		"shared_echo": {CORE: -1, Vector2i(1, 2): 3, Vector2i(2, 2): 8,
			Vector2i(3, 2): 5, Vector2i(4, 2): 4, Vector2i(5, 2): 9,
			Vector2i(3, 1): 4, Vector2i(3, 0): 9},
	}
	var passed := true
	for label in boards:
		for seed_value in simulation_seeds():
			simulate(game, boards[label], seed_value)
			var total := summarize(game)
			var linear: bool = label == "linear_echo"
			var expected_mana := 32 if linear else 22
			var expected_factor := 20.0 / 32.0 if linear else 5.0 / 6.0
			passed = game.known_mana_cost == expected_mana and passed
			passed = game.emitters.size() == (1 if linear else 2) and passed
			var expected_damage := 132.9060483072 if linear else 28.8 / pow(2.0, 0.15)
			for emitter in game.emitters:
				passed = is_equal_approx(emitter.efficiency, expected_factor) and passed
				passed = is_equal_approx(emitter.damage, expected_damage) and passed
			passed = (game.phase == game.Phase.WON or game.phase == game.Phase.LOST) and passed
			passed = total.consistent and passed
			passed = is_equal_approx(total.nominal, total.effective + total.excess) and passed
			passed = is_equal_approx(total.effective, total.direct + total.burn + total.chain) and passed
			print_match(game, label, seed_value, total)
	print("Echo combat comparison: ", "PASS" if passed else "FAIL")
	quit(0 if passed else 1)
