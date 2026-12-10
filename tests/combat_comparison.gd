extends SceneTree

const CombatMetrics = preload("res://scripts/combat_metrics.gd")
const CORE := Vector2i(0, 2)
const SEEDS := [42, 1337, 2026]
const STEP := 1.0 / 60.0


func _initialize() -> void:
	call_deferred("run")


func merge_counts(total: Dictionary, counts: Dictionary) -> void:
	for kind in counts:
		total[kind] = total.get(kind, 0) + counts[kind]


func simulate(game, board: Dictionary, seed_value: int) -> void:
	game.reset()
	game.rng.seed = seed_value
	game.board = board
	for wave in range(1, 11):
		game.wave = wave
		game.phase = game.Phase.BUILD
		game.start_wave()
		for frame in range(3600):
			if game.phase != game.Phase.FIGHT:
				break
			game._process(STEP)
		if game.phase != game.Phase.REWARD:
			break


func summarize(game) -> Dictionary:
	var total := {
		"shots": 0, "nominal": 0.0, "effective": 0.0, "excess": 0.0,
		"direct": 0.0, "burn": 0.0, "chain": 0.0, "chain_hits": 0,
		"seconds": 0.0, "distance": INF, "predicted": {}, "eliminated": {}, "arrived": {},
		"emitter_damage": {}, "consistent": true,
	}
	for metrics: CombatMetrics in game.wave_metrics_history:
		total.seconds += metrics.duration_seconds
		total.distance = minf(total.distance, metrics.min_defense_distance)
		merge_counts(total.predicted, metrics.predicted_by_type)
		merge_counts(total.eliminated, metrics.eliminated_by_type)
		merge_counts(total.arrived, metrics.reached_core_by_type)
		var credited_kills := 0
		for cell in metrics.by_emitter:
			var stats: Dictionary = metrics.by_emitter[cell]
			total.shots += stats.shots
			total.nominal += stats.nominal_damage
			total.effective += stats.effective_damage
			total.excess += stats.excess_damage
			total.direct += stats.effective_by_source[CombatMetrics.DamageSource.DIRECT]
			total.burn += stats.effective_by_source[CombatMetrics.DamageSource.BURN]
			total.chain += stats.effective_by_source[CombatMetrics.DamageSource.CHAIN]
			total.chain_hits += stats.useful_chain_hits
			total.emitter_damage[cell] = total.emitter_damage.get(cell, 0.0) + stats.effective_damage
			credited_kills += stats.kills
		var eliminated := 0
		for count: int in metrics.eliminated_by_type.values():
			eliminated += count
		total.consistent = total.consistent and credited_kills == eliminated
	return total


func simulation_seeds() -> Array:
	var seeds := SEEDS.duplicate()
	if "--expanded" in OS.get_cmdline_user_args():
		seeds.append_array(range(1, 18))
	return seeds


func allocated_mana(branch) -> float:
	var amount: float = branch.nominal_cost - branch.deficit
	for child in branch.outputs:
		amount += allocated_mana(child)
	return amount


func print_match(game, label: String, seed_value: int, total: Dictionary) -> void:
	var emitters := {}
	var by_emitter := {}
	for emitter in game.emitters:
		var key := str(emitter.pos)
		emitters[key] = [emitter.damage, emitter.damage * emitter.efficiency,
			emitter.efficiency, maxf(0.12, emitter.interval)]
		by_emitter[key] = {"shots": 0, "kills": 0, "nominal_damage": 0.0,
			"effective_damage": 0.0, "excess_damage": 0.0}
	for wave_stats in game.wave_metrics_history:
		for cell in wave_stats.by_emitter:
			var key := str(cell)
			for field in by_emitter[key]:
				by_emitter[key][field] += wave_stats.by_emitter[cell][field]
	var mana_used := allocated_mana(game.circuit_energy)
	print(JSON.stringify({"build": label, "seed": seed_value, "wave": game.wave,
		"won": game.phase == game.Phase.WON, "hp": game.hp, "kills": game.kills,
		"mana": game.known_mana_cost, "mana_used": mana_used, "emitters": emitters,
		"by_emitter": by_emitter, "metrics": total}))


func run() -> void:
	var game = load("res://main.tscn").instantiate()
	root.add_child(game)
	var boards := {
		"starter": game.board.duplicate(),
		"dominant": {CORE: -1, Vector2i(1, 2): 3, Vector2i(2, 2): 4,
			Vector2i(3, 2): 4, Vector2i(4, 2): 7, Vector2i(4, 1): 6,
			Vector2i(5, 1): 4, Vector2i(5, 0): 9},
		"branched": {CORE: -1, Vector2i(1, 2): 3, Vector2i(2, 2): 4,
			Vector2i(3, 2): 5, Vector2i(4, 2): 4, Vector2i(5, 2): 9,
			Vector2i(3, 1): 4, Vector2i(3, 0): 9},
		"ice": {CORE: -1, Vector2i(1, 2): 2, Vector2i(2, 2): 6,
			Vector2i(3, 2): 6, Vector2i(4, 2): 4, Vector2i(5, 2): 9},
	}
	# [Final wave, core HP, kills, combat seconds rounded to 0.1], in seed order.
	var baseline := {
		"starter": [[6, 0, 44, 106.1], [6, 0, 43, 108.6], [6, 0, 47, 106.6]],
		"dominant": [[10, 11, 151, 148.5], [10, 16, 156, 144.7], [10, 13, 153, 147.5]],
		"branched": [[10, 3, 143, 149.6], [10, 4, 144, 151.9], [10, 2, 142, 154.5]],
		"ice": [[8, 0, 92, 126.6], [8, 0, 86, 126.3], [8, 0, 92, 131.3]],
	}
	var passed := true
	var seeds := simulation_seeds()
	for index in range(seeds.size()):
		for label in boards:
			simulate(game, boards[label], seeds[index])
			var total := summarize(game)
			var outcome := [game.wave, game.hp, game.kills, snappedf(total.seconds, 0.1)]
			passed = passed and total.consistent
			passed = passed and is_equal_approx(total.nominal, total.effective + total.excess)
			passed = passed and is_equal_approx(total.effective, total.direct + total.burn + total.chain)
			if index < SEEDS.size():
				var expected: Array = baseline[label][index]
				var expected_phase: int = game.Phase.WON if expected[1] > 0 else game.Phase.LOST
				passed = passed and game.phase == expected_phase and outcome.slice(0, 3) == expected.slice(0, 3)
				passed = passed and is_equal_approx(outcome[3], expected[3])
			if label == "branched":
				passed = game.emitters.size() == 2 and passed
				for emitter in game.emitters:
					passed = is_equal_approx(emitter.efficiency, 0.75) and passed
					passed = is_equal_approx(emitter.damage, 36.0 / pow(2.0, 0.15)) and passed
			if game.phase == game.Phase.WON:
				var resolved: Dictionary = total.eliminated.duplicate()
				merge_counts(resolved, total.arrived)
				passed = passed and resolved == total.predicted
			passed = (game.phase == game.Phase.WON or game.phase == game.Phase.LOST) and passed
			print_match(game, label, seeds[index], total)
	print("Combat comparison: ", "PASS" if passed else "FAIL")
	quit(0 if passed else 1)
