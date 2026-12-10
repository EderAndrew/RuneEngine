extends SceneTree

const EMITTER := Vector2i(3, 2)

func _initialize() -> void:
	call_deferred("run")

func enemy(x: float, health: float) -> Dictionary:
	return {"pos": Vector2(x, 200), "hp": health, "maxhp": health,
		"speed": 0.0, "slow": 0.0, "burn": 0.0, "kind": 0}

func start_test_wave(game) -> void:
	game.start_wave()
	game.remaining = 0

func check(game, description: String, damage: float, kills: int) -> bool:
	var report: Dictionary = game.emitter_report[EMITTER]
	var passed: bool = is_equal_approx(report.effective_damage, damage) and report.kills == kills
	print(description, ": ", "PASS" if passed else "FAIL", " ", report)
	return passed

func run() -> void:
	var game = load("res://main.tscn").instantiate()
	root.add_child(game)
	start_test_wave(game)
	game.enemies = [enemy(500, 3.0), enemy(700, 22.0)]
	game._process(0.01)
	var passed := check(game, "Direct overkill excluded", 3.0, 1)
	game.emitters[0].timer = 0.0
	game._process(0.01)
	game._process(0.4)
	passed = check(game, "Burn credited to its emitter", 25.0, 2) and passed
	game.reset()
	game.board[Vector2i(1, 2)] = 3
	start_test_wave(game)
	game.enemies = [enemy(500, 20.0), enemy(510, 3.0)]
	game._process(0.01)
	passed = check(game, "Chain damage and kills credited", 23.0, 2) and passed
	game.reset()
	game.board[Vector2i(3, 2)] = 5
	game.board[Vector2i(4, 2)] = 9
	game.board[Vector2i(3, 1)] = 9
	start_test_wave(game)
	game.enemies = [enemy(500, 25.0)]
	game._process(0.01)
	var first: Dictionary = game.emitter_report[Vector2i(4, 2)]
	var second: Dictionary = game.emitter_report[Vector2i(3, 1)]
	var branches: bool = first.kills == 0 and second.kills == 1 and is_equal_approx(first.effective_damage + second.effective_damage, 25.0)
	print("Two emitters tracked separately: ", "PASS" if branches else "FAIL")
	quit(0 if passed and branches else 1)
