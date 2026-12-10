extends SceneTree

func _initialize():
	call_deferred("run")

func press(game, keycode: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = keycode
	event.pressed = true
	game._input(event)

func run() -> void:
	var game = load("res://main.tscn").instantiate()
	root.add_child(game)
	var passed: bool = game.phase == game.Phase.BUILD
	press(game, KEY_SPACE)
	passed = passed and game.phase == game.Phase.FIGHT
	game._process(0.016)
	var remaining: int = game.remaining
	press(game, KEY_SPACE)
	press(game, KEY_R)
	passed = passed and game.phase == game.Phase.FIGHT and game.remaining == remaining
	game.remaining = 0
	game.enemies.clear()
	game._process(0.016)
	passed = passed and game.phase == game.Phase.REWARD
	press(game, KEY_SPACE)
	press(game, KEY_R)
	passed = passed and game.phase == game.Phase.REWARD
	game.reset()
	game.wave = 10
	press(game, KEY_SPACE)
	game.remaining = 0
	game._process(0.016)
	passed = passed and game.phase == game.Phase.WON
	press(game, KEY_R)
	passed = passed and game.phase == game.Phase.BUILD and game.wave == 1
	press(game, KEY_SPACE)
	game.hp = 0
	game._process(0.016)
	passed = passed and game.phase == game.Phase.LOST
	press(game, KEY_R)
	passed = passed and game.phase == game.Phase.BUILD and game.hp == 20
	print("Match phase transitions: ", "PASS" if passed else "FAIL")
	quit(0 if passed else 1)
