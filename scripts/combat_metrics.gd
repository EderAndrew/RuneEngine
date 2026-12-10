extends RefCounted

enum DamageSource { DIRECT, BURN, CHAIN }

var duration_seconds: float = 0.0
var predicted_by_type: Dictionary = {}
var eliminated_by_type: Dictionary = {}
var reached_core_by_type: Dictionary = {}
var min_defense_distance: float = INF
var by_emitter: Dictionary = {}


func _init(predicted: Dictionary = {}, emitters: Array = []) -> void:
	predicted_by_type = predicted.duplicate()
	for emitter in emitters:
		# Physical cells are the reporting unit, including convergent paths.
		by_emitter[emitter.pos] = {
			"shots": 0,
			"nominal_damage": 0.0,
			"effective_damage": 0.0,
			"excess_damage": 0.0,
			"effective_by_source": {
				DamageSource.DIRECT: 0.0,
				DamageSource.BURN: 0.0,
				DamageSource.CHAIN: 0.0,
			},
			"useful_chain_hits": 0,
			"kills": 0,
		}


func record_shot(cell: Vector2i) -> void:
	by_emitter[cell].shots += 1


func record_damage(cell: Vector2i, source: DamageSource, amount: float, health_before: float, health_after: float) -> void:
	var stats: Dictionary = by_emitter[cell]
	var effective := minf(maxf(health_before, 0.0), amount)
	stats.nominal_damage += amount
	stats.effective_damage += effective
	stats.excess_damage += amount - effective
	stats.effective_by_source[source] += effective
	if source == DamageSource.CHAIN and effective > 0.0:
		stats.useful_chain_hits += 1
	if health_before > 0.0 and health_after <= 0.0:
		stats.kills += 1


func record_elimination(kind: int) -> void:
	eliminated_by_type[kind] = eliminated_by_type.get(kind, 0) + 1


func record_core_arrival(kind: int) -> void:
	reached_core_by_type[kind] = reached_core_by_type.get(kind, 0) + 1


func observe_enemy_position(enemy_x: float, defense_x: float) -> void:
	min_defense_distance = minf(min_defense_distance, maxf(enemy_x - defense_x, 0.0))
