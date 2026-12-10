extends SceneTree

func _initialize() -> void:
	call_deferred("run")

func expect(label: String, actual: float, expected: float) -> bool:
	var passed := is_equal_approx(actual, expected)
	print("%s: %s (%.3f)" % [label, "PASS" if passed else "FAIL", actual])
	return passed

func run() -> void:
	var game = load("res://main.tscn").instantiate()
	root.add_child(game)
	var passed := expect("Starter efficiency", game.emitters[0].efficiency, 1.0)

	game.board = {game.core: -1, Vector2i(1, 2): 3, Vector2i(2, 2): 4,
		Vector2i(3, 2): 4, Vector2i(4, 2): 7, Vector2i(4, 1): 6,
		Vector2i(5, 1): 4, Vector2i(5, 0): 9}
	var dominant_nominal := 10.0 * 2.0 * 1.8 * 1.96 * 1.512
	game.start_wave()
	game.remaining = 0
	game.enemies = [
		{"pos": Vector2(500, 200), "hp": 300.0, "maxhp": 300.0, "kind": 0, "speed": 0.0, "slow": 0.0, "burn": 0.0},
		{"pos": Vector2(510, 200), "hp": 300.0, "maxhp": 300.0, "kind": 0, "speed": 0.0, "slow": 0.0, "burn": 0.0},
	]
	game._process(0.01)
	passed = expect("Overloaded direct damage", 300.0 - game.enemies[0].hp, dominant_nominal * 20.0 / 29.0) and passed
	passed = expect("Overloaded chain damage", 300.0 - game.enemies[1].hp, dominant_nominal * 0.6 * 20.0 / 29.0) and passed
	passed = expect("Attack cadence", game.emitters[0].timer, 0.85 * 0.65 * 1.7) and passed

	game.board[Vector2i(1, 2)] = 1
	game.compile_circuit()
	game.enemies = [{"pos": Vector2(500, 200), "hp": 300.0, "maxhp": 300.0, "kind": 0, "speed": 0.0, "slow": 0.0, "burn": 0.0}]
	game._process(0.01)
	game._process(0.2)
	passed = expect("Overloaded burn damage", 300.0 - game.enemies[0].hp, (dominant_nominal + 6.0 * 0.2) * 20.0 / 27.0) and passed

	game.board[Vector2i(1, 2)] = 8
	game.board[Vector2i(4, 1)] = 5
	game.compile_circuit()
	passed = expect("Single-output Split uses terminal quota", game.emitters[0].efficiency, 1.0 / 6.0) and passed
	# Avoid the original fixture's physical ring and use two distinct tree leaves.
	game.board.erase(Vector2i(5, 0))
	game.board[Vector2i(5, 1)] = 9
	game.board[Vector2i(4, 0)] = 9
	game.compile_circuit()
	passed = expect("Two registered emitters", game.emitters.size(), 2) and passed
	passed = expect("First Split emitter efficiency", game.emitters[0].efficiency, 0.25) and passed
	passed = expect("Second Split emitter efficiency", game.emitters[1].efficiency, 0.25) and passed
	passed = check_echo_boundaries_and_damage(game) and passed
	quit(0 if passed else 1)


func check_echo_boundaries_and_damage(game) -> bool:
	var passed := true
	# Echo, Boost, Charge, a modifier, and an emitter.
	for fixture in [[4, 19, 1.0], [3, 20, 1.0], [7, 21, 20.0 / 21.0]]:
		game.reset()
		game.board = {game.core: -1, Vector2i(1, 2): 8, Vector2i(2, 2): 4,
			Vector2i(3, 2): 7, Vector2i(4, 2): fixture[0], Vector2i(5, 2): 9}
		game.compile_circuit()
		passed = expect("Echo line cost", game.known_mana_cost, fixture[1]) and passed
		passed = expect("Echo line factor at %d mana/s" % fixture[1],
			game.emitters[0].efficiency, fixture[2]) and passed
		passed = expect("Echo cost known", int(game.has_unknown_mana_cost), 0) and passed
	# Compare all three elements with the same two-Echo, Boost and Charge stack.
	for fixture in [[3, 23], [1, 21], [2, 21]]:
		game.reset()
		var element: int = fixture[0]
		var factor := 20.0 / float(fixture[1])
		var nominal := 10.0 * 1.7 * 1.56 * 1.64 * 1.768
		game.board = {game.core: -1, Vector2i(1, 2): element, Vector2i(2, 2): 8,
			Vector2i(3, 2): 8, Vector2i(4, 2): 4, Vector2i(5, 2): 7, Vector2i(5, 3): 9}
		game.start_wave()
		passed = expect("Two-Echo operational cost", game.known_mana_cost, fixture[1]) and passed
		passed = expect("Two Echo stack with Boost and Charge", game.emitters[0].damage, nominal) and passed
		game.remaining = 0
		game.enemies = [stationary_enemy(500), stationary_enemy(510)]
		game._process(0.01)
		passed = expect("Echo direct damage under overload", 300.0 - game.enemies[0].hp,
			nominal * factor) and passed
		passed = expect("Echo preserves Charge cadence", game.emitters[0].timer, 0.85 * 1.7) and passed
		match element:
			3:
				passed = expect("Echo Shock uses adjusted impact once", 300.0 - game.enemies[1].hp,
					nominal * factor * 0.6) and passed
			1:
				passed = expect("Echo preserves Fire duration", game.enemies[0].burn, 2.0) and passed
				game._process(0.2)
				passed = expect("Echo Fire tick uses overload only", 300.0 - game.enemies[0].hp,
					(nominal + 6.0 * 0.2) * factor) and passed
			2:
				passed = expect("Echo preserves Ice duration", game.enemies[0].slow, 1.6) and passed
	return passed


func stationary_enemy(x: float) -> Dictionary:
	return {"pos": Vector2(x, 200), "hp": 300.0, "maxhp": 300.0, "kind": 0,
		"speed": 0.0, "slow": 0.0, "burn": 0.0}
