extends SceneTree

const Energy = preload("res://scripts/circuit_energy.gd")
const Metrics = preload("res://scripts/combat_metrics.gd")
const CORE := Vector2i(0, 2)


func _initialize() -> void:
	call_deferred("run")


func check(label: String, success: bool) -> bool:
	print(label, ": ", "PASS" if success else "FAIL")
	return success


func enemy() -> Dictionary:
	return {"pos": Vector2(500, 200), "hp": 300.0, "maxhp": 300.0,
		"kind": 0, "speed": 0.0, "slow": 0.0, "burn": 0.0}


func run() -> void:
	var game = load("res://main.tscn").instantiate()
	root.add_child(game)
	var passed := check("Surplus clamps to 100%", game.emitters[0].efficiency == 1.0)
	var right := Vector2i(5, 2)
	var upper := Vector2i(1, 0)
	game.board = {CORE: -1, Vector2i(1, 2): 5, Vector2i(2, 2): 1,
		Vector2i(3, 2): 7, Vector2i(4, 2): 4, right: 9,
		Vector2i(1, 1): 1, upper: 9}
	game.start_wave()
	passed = check("Asymmetric branches are associated by position",
		game.emitters[0].pos == right and is_equal_approx(game.emitters[0].efficiency, 0.6)
		and game.emitters[1].pos == upper and game.emitters[1].efficiency == 1.0) and passed
	game.remaining = 0
	game.enemies = [enemy()]
	game.emitters[0].timer = 1.0
	game._process(0.01)
	game._process(0.2)
	game.emitters[0].timer = 0.0
	game._process(0.01)
	passed = check("Weaker Fire renews source, duration and efficiency",
		game.enemies[0].burn_source == right and game.enemies[0].burn == 2.0
		and is_equal_approx(game.enemies[0].burn_efficiency, 0.6)) and passed
	game._process(0.2)
	passed = check("Fire ticks keep their originating emitter",
		is_equal_approx(game.emitter_report[upper].effective_by_source[Metrics.DamageSource.BURN], 6.0 * (0.2 + 0.01))
		and is_equal_approx(game.emitter_report[right].effective_by_source[Metrics.DamageSource.BURN], 6.0 * 0.2 * 0.6)
		and game.emitter_report[upper].shots == 1 and game.emitter_report[right].shots == 1) and passed

	game.reset()
	game.board = {CORE: -1, Vector2i(1, 2): 5, Vector2i(1, 1): 9,
		Vector2i(2, 2): 8, Vector2i(3, 2): 5, Vector2i(3, 3): 9,
		Vector2i(4, 2): 8, right: 9, Vector2i(1, 3): 8, Vector2i(1, 4): 9}
	game.compile_circuit()
	passed = check("Nested quota and local deficit below capacity; discarded Echo absent",
		game.known_mana_cost == 16 and game.emitters.size() == 3
		and game.emitters[0].pos == right and is_equal_approx(game.emitters[0].efficiency, 0.4)
		and game.emitters[1].efficiency == 1.0 and game.emitters[2].efficiency == 1.0) and passed
	game.board[Vector2i(4, 2)] = 0
	game.compile_circuit()
	passed = check("Recompile updates local efficiency at exact quota",
		game.emitters[0].efficiency == 1.0) and passed
	var missing := Energy.Branch.new(right, 20.0)
	missing.nominal_cost = 2
	missing.status = Energy.Status.UNKNOWN_COST
	var unknown := Energy.terminal_efficiencies(missing)
	passed = check("Indeterminate associations are omitted", unknown.is_empty()) and passed
	# Deliberately exercise the integration error with only one emitter missing.
	var efficiencies := Energy.terminal_efficiencies(game.circuit_energy)
	efficiencies.erase(right)
	game.associate_emitter_energy(efficiencies)
	passed = check("Missing association inactivates only the affected emitter",
		game.emitters[0].efficiency == 0.0 and game.emitters[1].efficiency == 1.0) and passed

	for element in [1, 2, 3]:
		game.reset()
		game.board = {CORE: -1, Vector2i(1, 2): 7, Vector2i(2, 2): 7,
			Vector2i(3, 2): 4, Vector2i(4, 2): 4, right: 5, Vector2i(5, 1): element,
			Vector2i(5, 0): 9, Vector2i(5, 3): 9}
		game.start_wave()
		passed = check("All-inactive circuit starts and registers both emitters",
			game.phase == game.Phase.FIGHT and game.emitter_report.size() == 2
			and game.emitters[0].efficiency == 0.0 and game.emitters[1].efficiency == 0.0) and passed
		game.remaining = 0
		game.enemies = [enemy()]
		game._process(0.01)
		passed = check("Inactive element %d neither shoots nor affects target" % element,
			game.enemies[0].hp == 300.0 and game.enemies[0].burn == 0.0
			and game.enemies[0].slow == 0.0 and game.shots.is_empty()
			and game.emitter_report[Vector2i(5, 0)].shots == 0
			and game.emitter_report[Vector2i(5, 3)].shots == 0) and passed
	quit(0 if passed else 1)
