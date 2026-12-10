extends SceneTree

const CombatMetrics = preload("res://scripts/combat_metrics.gd")
const FIRST := Vector2i(3, 2)
const SECOND := Vector2i(4, 2)


func _initialize() -> void:
	call_deferred("run")


func check(description: String, passed: bool) -> bool:
	print(description, ": ", "PASS" if passed else "FAIL")
	return passed


func run() -> void:
	var metrics := CombatMetrics.new({0: 3}, [{"pos": FIRST}, {"pos": SECOND}])
	metrics.record_shot(FIRST)
	metrics.record_damage(FIRST, CombatMetrics.DamageSource.DIRECT, 10.0, 20.0, 10.0)
	metrics.record_damage(SECOND, CombatMetrics.DamageSource.BURN, 3.0, 10.0, 7.0)
	metrics.record_damage(FIRST, CombatMetrics.DamageSource.CHAIN, 12.0, 7.0, -5.0)
	metrics.record_damage(SECOND, CombatMetrics.DamageSource.CHAIN, 6.0, -5.0, -11.0)
	var first: Dictionary = metrics.by_emitter[FIRST]
	var second: Dictionary = metrics.by_emitter[SECOND]
	var passed := check("Shots and damage conserved", first.shots == 1 and second.shots == 0
		and first.nominal_damage == 22.0 and first.effective_damage == 17.0
		and first.excess_damage == 5.0 and second.nominal_damage == 9.0
		and second.effective_damage == 3.0 and second.excess_damage == 6.0)
	passed = check("Damage attributed by source, last hit counted once",
		first.effective_by_source[CombatMetrics.DamageSource.DIRECT] == 10.0
		and first.effective_by_source[CombatMetrics.DamageSource.CHAIN] == 7.0
		and second.effective_by_source[CombatMetrics.DamageSource.BURN] == 3.0
		and first.useful_chain_hits == 1 and second.useful_chain_hits == 0
		and first.kills == 1 and second.kills == 0) and passed

	var game = load("res://main.tscn").instantiate()
	root.add_child(game)
	game.rng.seed = 42
	var rng_state: int = game.rng.state
	game.start_wave()
	var first_wave: CombatMetrics = game.wave_metrics
	passed = check("Wave prediction preserves live RNG",
		game.rng.state == rng_state and first_wave.predicted_by_type == {0: 7}) and passed
	game.remaining = 0
	game.enemies = [
		{"pos": Vector2(480, 200), "hp": 5.0, "maxhp": 5.0, "speed": 0.0, "slow": 0.0, "burn": 0.0, "kind": 0},
	]
	game._process(0.25)
	passed = check("Distance samples only living enemies and time is simulated",
		first_wave.min_defense_distance == 40.0 and first_wave.duration_seconds == 0.25
		and first_wave.eliminated_by_type == {0: 1} and first_wave.reached_core_by_type.is_empty()) and passed

	game.wave = 2
	game.phase = game.Phase.BUILD
	game.start_wave()
	var second_wave: CombatMetrics = game.wave_metrics
	passed = check("New wave resets counters and retains previous snapshot",
		second_wave != first_wave and game.wave_metrics_history == [first_wave, second_wave]
		and second_wave.duration_seconds == 0.0 and second_wave.min_defense_distance == INF
		and second_wave.by_emitter[FIRST].shots == 0 and first_wave.by_emitter[FIRST].shots == 1) and passed
	game.remaining = 0
	game.emitters[0].timer = 10.0
	game.enemies = [
		{"pos": Vector2(439, 200), "hp": 5.0, "maxhp": 5.0, "speed": 0.0, "slow": 0.0, "burn": 0.0, "kind": 1},
	]
	game._process(0.25)
	passed = check("Core arrival is independent of eliminations",
		second_wave.reached_core_by_type == {1: 1} and second_wave.eliminated_by_type.is_empty()
		and second_wave.min_defense_distance == 0.0 and game.hp == 19) and passed
	game.reset()
	passed = check("Restart clears history", game.wave_metrics_history.is_empty()
		and game.emitter_report.is_empty()) and passed
	quit(0 if passed else 1)
