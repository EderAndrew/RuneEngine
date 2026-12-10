extends RefCounted

enum Status { CALCULATED, UNKNOWN_COST, UNDEFINED_DIVISION }


class Branch:
	var start_cell: Vector2i
	var end_cell: Vector2i
	var available: float
	var nominal_cost: int = 0
	var surplus: float = 0.0
	var deficit: float = 0.0
	var status: Status = Status.CALCULATED
	var outputs: Array[Branch] = []

	func _init(cell: Vector2i, supply: float) -> void:
		start_cell = cell
		end_cell = cell
		available = supply


static func terminal_efficiencies(report: Branch) -> Dictionary:
	var efficiencies := {}
	if report != null:
		_collect_terminal_efficiencies(report, efficiencies)
	return efficiencies


static func _collect_terminal_efficiencies(branch: Branch, efficiencies: Dictionary) -> void:
	if branch.status != Status.CALCULATED:
		return
	if branch.outputs.is_empty() and branch.nominal_cost > 0:
		efficiencies[branch.end_cell] = clampf(branch.available / branch.nominal_cost, 0.0, 1.0)
	for output in branch.outputs:
		_collect_terminal_efficiencies(output, efficiencies)


static func account(
	generator: Vector2i, supply: float, operational_outputs: Dictionary,
	operational_costs: Dictionary, operational_splits: Dictionary,
) -> Branch:
	return _account_branch(generator, generator, maxf(0.0, supply),
		operational_outputs, operational_costs, operational_splits)


static func _account_branch(
	start: Vector2i,
	generator: Vector2i,
	supply: float,
	operational_outputs: Dictionary,
	operational_costs: Dictionary,
	operational_splits: Dictionary,
) -> Branch:
	var branch := Branch.new(start, supply)
	var cell := start
	var next: Array = []
	while operational_outputs.has(cell):
		branch.end_cell = cell
		var cost: int = operational_costs[cell]
		if cost < 0:
			branch.status = Status.UNKNOWN_COST
		else:
			branch.nominal_cost += cost
		next = operational_outputs[cell]
		if next.size() != 1 or operational_splits.has(cell):
			break
		cell = next[0]

	if branch.status == Status.UNKNOWN_COST:
		return branch

	branch.surplus = maxf(0.0, supply - branch.nominal_cost)
	branch.deficit = maxf(0.0, branch.nominal_cost - supply)
	if next.size() > 2 or (branch.end_cell == generator and next.size() > 1):
		branch.status = Status.UNDEFINED_DIVISION
	elif not next.is_empty():
		var share := branch.surplus / next.size()
		for output: Vector2i in next:
			branch.outputs.append(_account_branch(
				output, generator, share, operational_outputs, operational_costs, operational_splits
			))
	return branch
