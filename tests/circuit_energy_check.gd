extends SceneTree

const Compiler = preload("res://scripts/circuit_compiler.gd")
const Energy = preload("res://scripts/circuit_energy.gd")
const CORE := Vector2i(0, 2)
const ENTRY := Vector2i(1, 2)
const RIGHT := Vector2i(2, 2)
const ABOVE := Vector2i(1, 1)
const ABOVE_RIGHT := Vector2i(2, 1)
const FAR_RIGHT := Vector2i(3, 2)


func _initialize() -> void:
	call_deferred("run")


func account(board: Dictionary, supply: float = 20.0) -> Energy.Branch:
	var circuit := Compiler.compile(board, CORE)
	return Energy.account(CORE, supply, circuit.operational_outputs,
		circuit.operational_costs, circuit.operational_splits)


func matches(branch: Energy.Branch, available: float, cost: int, surplus: float, deficit: float) -> bool:
	return branch.status == Energy.Status.CALCULATED and branch.available == available \
		and branch.nominal_cost == cost and branch.surplus == surplus and branch.deficit == deficit


func check(label: String, passed: bool) -> bool:
	print(label, ": ", "PASS" if passed else "FAIL")
	return passed


func sum_energy(branch: Energy.Branch) -> Vector3:
	# Actual consumption, terminal surplus and nominal cost respectively.
	var totals := Vector3(
		branch.nominal_cost - branch.deficit,
		branch.surplus if branch.outputs.is_empty() else 0.0,
		branch.nominal_cost
	)
	for child in branch.outputs:
		totals += sum_energy(child)
	return totals


func run() -> void:
	var simple := {CORE: -1, ENTRY: 1, RIGHT: 4, FAR_RIGHT: 9}
	var report := account(simple)
	var passed := check("Circuit without Split", matches(report, 20.0, 9, 11.0, 0.0)
		and report.outputs.is_empty())

	var equal := {CORE: -1, ENTRY: 5, RIGHT: 9, ABOVE: 9}
	report = account(equal)
	passed = check("Equal branches", matches(report, 20.0, 2, 18.0, 0.0)
		and report.outputs.size() == 2
		and matches(report.outputs[0], 9.0, 2, 7.0, 0.0)
		and matches(report.outputs[1], 9.0, 2, 7.0, 0.0)) and passed

	var uneven := {CORE: -1, ENTRY: 5, RIGHT: 7, FAR_RIGHT: 4, Vector2i(4, 2): 9, ABOVE: 9}
	report = account(uneven)
	passed = check("Unequal costs, one deficit and no redistribution",
		report.outputs.size() == 2
		and matches(report.outputs[0], 9.0, 12, 0.0, 3.0)
		and matches(report.outputs[1], 9.0, 2, 7.0, 0.0)
		and sum_energy(report) == Vector3(13, 7, 16)) and passed

	report = account({CORE: -1, ENTRY: 5, RIGHT: 7, ABOVE: 9})
	passed = check("One operational output gets all remaining supply and ignores dead Charge",
		matches(report, 20.0, 2, 18.0, 0.0) and report.outputs.size() == 1
		and matches(report.outputs[0], 18.0, 2, 16.0, 0.0)) and passed
	report = account({CORE: -1, ENTRY: 5, RIGHT: 7, ABOVE: 4})
	passed = check("Split without output has no operational cost",
		matches(report, 20.0, 0, 20.0, 0.0) and report.outputs.is_empty()) and passed
	report = account({CORE: -1, ENTRY: 1, RIGHT: 7, Vector2i(5, 5): 9})
	passed = check("Path without emitter costs nothing", matches(report, 20.0, 0, 20.0, 0.0)) and passed

	var shared := {CORE: -1, ENTRY: 1, RIGHT: 5, FAR_RIGHT: 9, ABOVE_RIGHT: 9}
	report = account(shared)
	passed = check("Shared Fire and Split charged once", matches(report, 20.0, 5, 15.0, 0.0)
		and report.outputs.size() == 2 and report.outputs[0].available == 7.5
		and report.outputs[1].available == 7.5 and sum_energy(report) == Vector3(9, 11, 9)) and passed
	report = account(shared, 2.0)
	passed = check("Insufficient supply before Split clamps both outputs to zero",
		matches(report, 2.0, 5, 0.0, 3.0) and report.outputs.size() == 2
		and matches(report.outputs[0], 0.0, 2, 0.0, 2.0)
		and matches(report.outputs[1], 0.0, 2, 0.0, 2.0)) and passed

	var nested := {CORE: -1, ENTRY: 5, ABOVE: 9, RIGHT: 4, FAR_RIGHT: 5,
		Vector2i(4, 2): 9, Vector2i(3, 3): 9}
	report = account(nested)
	passed = check("Nested Split pays its own cost using only the parent share",
		matches(report, 20.0, 2, 18.0, 0.0) and report.outputs.size() == 2
		and matches(report.outputs[0], 9.0, 6, 3.0, 0.0)
		and report.outputs[0].outputs.size() == 2
		and matches(report.outputs[0].outputs[0], 1.5, 2, 0.0, 0.5)
		and matches(report.outputs[0].outputs[1], 1.5, 2, 0.0, 0.5)
		and matches(report.outputs[1], 9.0, 2, 7.0, 0.0)
		and sum_energy(report) == Vector3(13, 7, 14)) and passed
	report = account(nested, 10.0)
	passed = check("Nested Split with local deficit passes zero to its children",
		report.outputs.size() == 2 and matches(report.outputs[0], 4.0, 6, 0.0, 2.0)
		and report.outputs[0].outputs.size() == 2
		and matches(report.outputs[0].outputs[0], 0.0, 2, 0.0, 2.0)
		and matches(report.outputs[0].outputs[1], 0.0, 2, 0.0, 2.0)
		and sum_energy(report) == Vector3(8, 2, 14)) and passed

	# Both topologies previously reported an undefined distribution.
	report = account({CORE: -1, ENTRY: 9, Vector2i(0, 1): 8, Vector2i(0, 0): 9})
	passed = check("Generator gives all mana to the first operational path",
		matches(report, 20.0, 2, 18.0, 0.0) and report.outputs.is_empty()
		and report.end_cell == ENTRY) and passed
	report = account({CORE: -1, ENTRY: 5, RIGHT: 9, ABOVE: 9, Vector2i(1, 3): 8,
		Vector2i(1, 4): 9})
	passed = check("Three valid Split paths share mana only between the first two",
		matches(report, 20.0, 2, 18.0, 0.0) and report.outputs.size() == 2
		and report.outputs[0].end_cell == RIGHT and report.outputs[1].end_cell == ABOVE
		and matches(report.outputs[0], 9.0, 2, 7.0, 0.0)
		and matches(report.outputs[1], 9.0, 2, 7.0, 0.0)
		and sum_energy(report) == Vector3(6, 14, 6)) and passed
	report = account({CORE: -1, ENTRY: 8, RIGHT: 5, FAR_RIGHT: 9, ABOVE_RIGHT: 9})
	passed = check("Shared Echo is charged once before Split",
		matches(report, 20.0, 5, 15.0, 0.0) and report.outputs.size() == 2
		and matches(report.outputs[0], 7.5, 2, 5.5, 0.0)
		and matches(report.outputs[1], 7.5, 2, 5.5, 0.0)
		and sum_energy(report) == Vector3(9, 11, 9)) and passed

	report = account({CORE: -1, ENTRY: 5, RIGHT: 8, FAR_RIGHT: 9, ABOVE: 9})
	passed = check("Echo after Split costs mana only in its own branch",
		report.outputs.size() == 2 and matches(report.outputs[0], 9.0, 5, 4.0, 0.0)
		and matches(report.outputs[1], 9.0, 2, 7.0, 0.0)
		and sum_energy(report) == Vector3(9, 11, 9)) and passed

	var nested_echo := {CORE: -1, ENTRY: 5, ABOVE: 9, RIGHT: 8, FAR_RIGHT: 5,
		Vector2i(4, 2): 8, Vector2i(5, 2): 9, Vector2i(3, 3): 9}
	report = account(nested_echo)
	passed = check("Nested Echo costs conserve energy without covering sibling deficits",
		report.outputs.size() == 2 and matches(report.outputs[0], 9.0, 5, 4.0, 0.0)
		and report.outputs[0].outputs.size() == 2
		and matches(report.outputs[0].outputs[0], 2.0, 5, 0.0, 3.0)
		and matches(report.outputs[0].outputs[1], 2.0, 2, 0.0, 0.0)
		and matches(report.outputs[1], 9.0, 2, 7.0, 0.0)
		and sum_energy(report) == Vector3(13, 7, 16)) and passed

	var game = load("res://main.tscn").instantiate()
	root.add_child(game)
	passed = check("Scene exposes accounting using the current circuit",
		matches(game.circuit_energy, 20.0, 9, 11.0, 0.0)) and passed
	game.board = {CORE: -1, ENTRY: 0, RIGHT: 9, ABOVE: 0, ABOVE_RIGHT: 0}
	game.compile_circuit()
	passed = check("Invalid circuit has no accounting", game.circuit_energy == null) and passed
	quit(0 if passed else 1)
