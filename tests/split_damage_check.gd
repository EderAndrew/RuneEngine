extends "res://tests/combat_comparison.gd"

const Compiler = preload("res://scripts/circuit_compiler.gd")
const RELATIVE_DAMAGE := 0.9012504626108302


func check(label: String, success: bool) -> bool:
	print(label, ": ", "PASS" if success else "FAIL")
	return success


func run() -> void:
	var game = load("res://main.tscn").instantiate()
	root.add_child(game)
	var linear := {CORE: -1, Vector2i(1, 2): 4, Vector2i(2, 2): 0, Vector2i(3, 2): 9}
	var branch := linear.duplicate()
	branch[Vector2i(2, 2)] = 5
	branch[Vector2i(2, 1)] = 8
	var result := Compiler.compile(branch, CORE)
	var passed := check("One selected output preserves the amplified hit and discards dead Echo",
		result.emitters == Compiler.compile(linear, CORE).emitters and result.known_mana_cost == 8)
	branch[Vector2i(2, 0)] = 9
	branch[Vector2i(2, 3)] = 7
	branch[Vector2i(2, 4)] = 9
	result = Compiler.compile(branch, CORE)
	passed = check("Two selected outputs split damage; third path costs nothing",
		result.emitters.size() == 2 and result.known_mana_cost == 13
		and is_equal_approx(result.emitters[0].damage, 20.0 * RELATIVE_DAMAGE)
		and is_equal_approx(result.emitters[1].damage, 20.0 * 1.48 * RELATIVE_DAMAGE)) and passed

	var uneven := {CORE: -1, Vector2i(1, 2): 4, Vector2i(2, 2): 5,
		Vector2i(2, 1): 9, Vector2i(2, 3): 5, Vector2i(3, 3): 9, Vector2i(2, 4): 9}
	result = Compiler.compile(uneven, CORE)
	passed = check("Unequal depth preserves the first division on both nested outputs",
		result.emitters.size() == 3
		and is_equal_approx(result.emitters[0].damage, 20.0 * RELATIVE_DAMAGE)
		and is_equal_approx(result.emitters[1].damage, 20.0 * RELATIVE_DAMAGE * RELATIVE_DAMAGE)
		and is_equal_approx(result.emitters[2].damage, 20.0 * RELATIVE_DAMAGE * RELATIVE_DAMAGE)) and passed

	var balanced := {CORE: -1, Vector2i(1, 2): 4, Vector2i(2, 2): 5,
		Vector2i(2, 1): 5, Vector2i(2, 0): 9, Vector2i(3, 1): 9,
		Vector2i(2, 3): 5, Vector2i(3, 3): 9, Vector2i(2, 4): 9}
	var asymmetric := balanced.duplicate()
	var echo_emitter := Vector2i(4, 1)
	asymmetric[Vector2i(3, 1)] = 8
	asymmetric[echo_emitter] = 9
	game.board = asymmetric
	game.start_wave()
	game.remaining = 0
	game.enemies = [{"pos": Vector2(500, 200), "hp": 500.0, "maxhp": 500.0,
		"kind": 0, "speed": 0.0, "slow": 0.0, "burn": 0.0}]
	game._process(0.01)
	var echo_compiled := 20.0 * 1.48 * RELATIVE_DAMAGE * RELATIVE_DAMAGE
	passed = check("Nested Echo inherits amplification and applies its half efficiency once",
		game.emitters[0].pos == echo_emitter and game.emitters[0].efficiency == 0.5
		and is_equal_approx(game.emitters[0].damage, echo_compiled)
		and is_equal_approx(game.emitter_report[echo_emitter].nominal_damage, echo_compiled * 0.5)) and passed

	var inactive := balanced.duplicate()
	inactive[Vector2i(2, 3)] = 7
	inactive.erase(Vector2i(3, 3))
	inactive[Vector2i(2, 4)] = 5
	inactive[Vector2i(3, 4)] = 9
	inactive[Vector2i(2, 5)] = 9
	game.reset()
	game.board = inactive
	game.start_wave()
	game.remaining = 0
	game.enemies = [{"pos": Vector2(500, 200), "hp": 500.0, "maxhp": 500.0,
		"kind": 0, "speed": 0.0, "slow": 0.0, "burn": 0.0}]
	game._process(0.01)
	passed = check("Inactive subtree still counts in the first split and never shoots",
		game.emitters.size() == 4 and game.emitters[2].efficiency == 0.0
		and game.emitters[3].efficiency == 0.0
		and game.emitter_report[game.emitters[2].pos].shots == 0
		and game.emitter_report[game.emitters[3].pos].shots == 0
		and is_equal_approx(500.0 - game.enemies[0].hp, 40.0 * RELATIVE_DAMAGE * RELATIVE_DAMAGE)) and passed

	var boards := {"nested_balanced": balanced, "nested_asymmetric": asymmetric,
		"nested_inactive": inactive}
	var expected_waves := {"nested_balanced": [10, 10, 10],
		"nested_asymmetric": [10, 9, 9], "nested_inactive": [7, 7, 7]}
	for label in boards:
		for index in range(SEEDS.size()):
			var seed_value: int = SEEDS[index]
			simulate(game, boards[label], seed_value)
			var total := summarize(game)
			passed = (game.phase == game.Phase.LOST and game.wave == expected_waves[label][index]
				and total.consistent and is_equal_approx(total.nominal, total.effective + total.excess)) and passed
			print_match(game, label, seed_value, total)
	print("Split damage validation: ", "PASS" if passed else "FAIL")
	quit(0 if passed else 1)
