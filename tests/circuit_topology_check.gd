extends SceneTree

const Compiler = preload("res://scripts/circuit_compiler.gd")
const CORE := Vector2i(0, 2)
const ENTRY := Vector2i(1, 2)
const RIGHT := Vector2i(2, 2)
const ABOVE := Vector2i(1, 1)
const ABOVE_RIGHT := Vector2i(2, 1)
const BELOW := Vector2i(1, 3)


func _initialize() -> void:
	call_deferred("run")


func check(label: String, success: bool) -> bool:
	print(label, ": ", "PASS" if success else "FAIL")
	return success


func matches(board: Dictionary, mana: int, damages: Array) -> bool:
	var result := Compiler.compile(board, CORE)
	if result.has_connected_cycle or result.known_mana_cost != mana or result.emitters.size() != damages.size():
		return false
	for i in range(damages.size()):
		if not is_equal_approx(result.emitters[i].damage, damages[i]):
			return false
	return true


func rejects_cycle(board: Dictionary) -> bool:
	var result := Compiler.compile(board, CORE)
	return result.has_connected_cycle and result.emitters.is_empty() and result.known_mana_cost == 0


func press_space(game) -> void:
	var input := InputEventKey.new()
	input.keycode = KEY_SPACE
	input.pressed = true
	game._input(input)


func run() -> void:
	var split_damage := 10.0 / pow(2.0, 0.15)
	var nested_damage := 10.0 / pow(4.0, 0.15)
	var passed := check("Simple circuit", matches({CORE: -1, ENTRY: 9}, 2, [10.0]))
	passed = check("Upward bend", matches({CORE: -1, ENTRY: 0, ABOVE: 9}, 2, [10.0])) and passed
	passed = check("Downward bend", matches({CORE: -1, ENTRY: 0, BELOW: 9}, 2, [10.0])) and passed
	passed = check("Two operational Split branches",
		matches({CORE: -1, ENTRY: 5, RIGHT: 9, ABOVE: 9}, 6, [split_damage, split_damage])) and passed
	passed = check("Only operational branch gets full damage",
		matches({CORE: -1, ENTRY: 5, RIGHT: 0, ABOVE: 9}, 4, [10.0])) and passed
	passed = check("Split without any operational branch",
		matches({CORE: -1, ENTRY: 5, RIGHT: 4, ABOVE: 7}, 0, [])) and passed
	passed = check("Incomplete branch consumes no mana",
		matches({CORE: -1, ENTRY: 5, RIGHT: 7, ABOVE: 9, Vector2i(3, 2): 8}, 4, [10.0])) and passed
	passed = check("Ordinary rune still takes its first neighbor",
		matches({CORE: -1, ENTRY: 0, RIGHT: 0, ABOVE: 9}, 0, [])) and passed

	var echo_before := {CORE: -1, ENTRY: 8, RIGHT: 5,
		Vector2i(3, 2): 9, ABOVE_RIGHT: 9}
	passed = check("Shared Echo amplifies both Split outputs",
		matches(echo_before, 9, [split_damage * 1.6, split_damage * 1.6])) and passed
	passed = check("Echo after Split amplifies only its own output",
		matches({CORE: -1, ENTRY: 5, RIGHT: 8, Vector2i(3, 2): 9, ABOVE: 9},
			9, [split_damage * 1.6, split_damage])) and passed
	passed = check("Nested Echo stack stays within its subtree",
		matches({CORE: -1, ENTRY: 5, ABOVE: 9, RIGHT: 8, Vector2i(3, 2): 5,
			Vector2i(4, 2): 8, Vector2i(5, 2): 9, Vector2i(3, 3): 9},
			16, [nested_damage * 1.6 * 1.48, nested_damage * 1.6, split_damage])) and passed

	var convergence := {CORE: -1, ENTRY: 5, RIGHT: 0, ABOVE: 0, ABOVE_RIGHT: 9}
	passed = check("Direct convergence on an emitter is invalid", rejects_cycle(convergence)) and passed
	convergence[ABOVE_RIGHT] = 0
	convergence[Vector2i(3, 1)] = 9
	passed = check("Convergence on an intermediate rune is invalid", rejects_cycle(convergence)) and passed

	var loop := {CORE: -1, ENTRY: 0, RIGHT: 0, ABOVE: 0, ABOVE_RIGHT: 0, Vector2i(3, 2): 9}
	passed = check("Physical loop detected even outside the chosen flow", rejects_cycle(loop)) and passed
	passed = check("Generator ignores inactive output",
		matches({CORE: -1, ENTRY: 9, Vector2i(0, 1): 7}, 2, [10.0])) and passed
	var core_up := Vector2i(0, 1)
	var core_down := Vector2i(0, 3)
	var generator_paths := {CORE: -1, ENTRY: 9, core_up: 8, Vector2i(0, 0): 9,
		core_down: 9}
	var selected := Compiler.compile(generator_paths, CORE)
	passed = check("Generator keeps right and excludes discarded attacks and Echo",
		matches(generator_paths, 2, [10.0]) and not selected.has_unknown_mana_cost
		and selected.operational_outputs.get(CORE) == [ENTRY]
		and not selected.operational_outputs.has(core_up)
		and not selected.operational_costs.has(core_down)) and passed
	generator_paths[ENTRY] = 7
	passed = check("Generator skips incomplete right and prefers up over down",
		matches(generator_paths, 5, [16.0])
		and Compiler.compile(generator_paths, CORE).operational_outputs.get(CORE) == [core_up]) and passed
	generator_paths.erase(Vector2i(0, 0))
	passed = check("Generator falls back to down when right and up are incomplete",
		matches(generator_paths, 2, [10.0])
		and Compiler.compile(generator_paths, CORE).operational_outputs.get(CORE) == [core_down]) and passed

	var three_paths := {CORE: -1, ENTRY: 5, RIGHT: 9, ABOVE: 9, BELOW: 7,
		Vector2i(1, 4): 9}
	selected = Compiler.compile(three_paths, CORE)
	passed = check("Split ignores third operational subtree",
		matches(three_paths, 6, [split_damage, split_damage])
		and selected.operational_outputs.get(ENTRY) == [RIGHT, ABOVE]
		and not selected.operational_costs.has(BELOW)) and passed
	three_paths[RIGHT] = 7
	passed = check("Split does not count an incomplete path against its limit",
		matches(three_paths, 12, [split_damage, split_damage * 2.5])
		and Compiler.compile(three_paths, CORE).operational_outputs.get(ENTRY) == [ABOVE, BELOW]) and passed

	var discarded_loop := {CORE: -1, ENTRY: 9, core_down: 0, Vector2i(0, 4): 0,
		Vector2i(1, 4): 0, Vector2i(1, 5): 0, Vector2i(0, 5): 9}
	passed = check("Physical ring in a discarded generator branch is invalid",
		rejects_cycle(discarded_loop)) and passed
	passed = check("Disconnected loop and diagonal adjacency are ignored",
		matches({CORE: -1, ENTRY: 9, Vector2i(2, 1): 0, Vector2i(3, 1): 0,
			Vector2i(2, 0): 0, Vector2i(3, 0): 0}, 2, [10.0])) and passed
	passed = check("Several valid Splits",
		matches({CORE: -1, ENTRY: 5, ABOVE: 9, RIGHT: 0, Vector2i(3, 2): 5,
			Vector2i(4, 2): 9, Vector2i(3, 3): 9}, 10, [nested_damage, nested_damage, split_damage])) and passed

	var game = load("res://main.tscn").instantiate()
	root.add_child(game)
	game.board = loop
	press_space(game)
	passed = check("Start blocked without leaving preparation or recording a wave",
		game.phase == game.Phase.BUILD and game.circuit_has_connected_cycle
		and game.wave_metrics_history.is_empty()) and passed
	game.board.erase(ABOVE_RIGHT)
	press_space(game)
	passed = check("Repair restores valid combat transition",
		game.phase == game.Phase.FIGHT and not game.circuit_has_connected_cycle
		and game.wave_metrics_history.size() == 1) and passed
	quit(0 if passed else 1)
