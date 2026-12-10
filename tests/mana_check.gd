extends SceneTree

const CircuitCompiler = preload("res://scripts/circuit_compiler.gd")

func _initialize():
	call_deferred("run")

func check(game, label, cost, emitters, unknown = false) -> bool:
	game.compile_circuit()
	var passed: bool = game.known_mana_cost == cost and game.emitters.size() == emitters and game.has_unknown_mana_cost == unknown
	print("%s: %s (%d mana/s, %d emitters, unknown cost=%s)" % [label, "PASS" if passed else "FAIL", game.known_mana_cost, game.emitters.size(), game.has_unknown_mana_cost])
	return passed

func run():
	var game = load("res://main.tscn").instantiate()
	root.add_child(game)
	var passed := check(game, "Starter", 9, 1)
	game.board[Vector2i(5, 5)] = 8
	passed = check(game, "Disconnected Echo ignored", 9, 1) and passed
	game.board = {game.core: -1, Vector2i(1, 2): 3, Vector2i(2, 2): 4, Vector2i(3, 2): 4, Vector2i(4, 2): 7, Vector2i(4, 1): 6, Vector2i(5, 1): 4, Vector2i(5, 0): 9}
	passed = check(game, "Dominant circuit", 29, 1) and passed
	game.board = {game.core: -1, Vector2i(1, 2): 3, Vector2i(2, 2): 4, Vector2i(3, 2): 5, Vector2i(4, 2): 4, Vector2i(5, 2): 9, Vector2i(3, 1): 4, Vector2i(3, 0): 9, Vector2i(3, 3): 7}
	passed = check(game, "Shared Split path and unused branch", 23, 2) and passed
	game.board[Vector2i(4, 2)] = 8
	passed = check(game, "Active Echo", 22, 2) and passed
	game.board.erase(Vector2i(5, 2))
	passed = check(game, "Emitter removed", 17, 1) and passed
	game.reset()
	passed = check(game, "Reset", 9, 1) and passed
	var board_before: Dictionary = game.board.duplicate()
	var first := CircuitCompiler.compile(game.board, game.core)
	first.emitters[0].damage = 0.0
	var second := CircuitCompiler.compile(game.board, game.core)
	var isolated: bool = game.board == board_before and second.emitters[0].damage == 20.0
	print("Independent compilation: ", "PASS" if isolated else "FAIL")
	quit(0 if passed and isolated else 1)
