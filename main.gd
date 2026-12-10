extends Node2D

enum Phase { BUILD, FIGHT, REWARD, WON, LOST }

const ORIGIN = Vector2(32, 130)
const CELL = 64
const N = 6
const MANA_CAPACITY = 20
const DEFENSE_LINE_X = 440.0
const CIRCUIT_LOOP_MESSAGE = "Remove the closed loop connected to the generator."
const CombatMetrics = preload("res://scripts/combat_metrics.gd")
const CircuitEnergy = preload("res://scripts/circuit_energy.gd")
const CircuitCompiler = preload("res://scripts/circuit_compiler.gd")
const TYPES = ["Wire", "Fire", "Ice", "Shock", "Boost", "Split", "Speed", "Charge", "Echo", "Emitter"]
const RUNE_ATLAS = preload("res://assets/rune_engine_pixel_art_atlas.png")
# Regions follow the supplied sheet, whose rune artwork is not on a uniform grid.
const GENERATOR_REGION = Rect2(46, 64, 105, 97)
const RUNE_REGIONS = [
	Rect2(193, 64, 102, 97), # Wire
	Rect2(337, 64, 97, 97), # Fire
	Rect2(476, 64, 97, 97), # Ice
	Rect2(614, 64, 101, 97), # Shock
	Rect2(757, 64, 103, 97), # Boost
	Rect2(895, 64, 99, 97), # Split
	Rect2(1032, 64, 99, 97), # Speed
	Rect2(1166, 64, 94, 97), # Charge
	Rect2(1293, 64, 94, 97), # Echo
	Rect2(1417, 64, 96, 97), # Emitter
]
const COLORS = [Color.SLATE_GRAY, Color.ORANGE_RED, Color.SKY_BLUE, Color.MEDIUM_PURPLE, Color.GOLD, Color.TURQUOISE, Color.LIME_GREEN, Color.ORANGE, Color.PINK, Color.WHITE]
var board = {}
var stock = []
var selected = 0
var wave = 1
var hp = 20
var phase: Phase = Phase.BUILD
var enemies = []
var shots = []
var emitters = []
var wave_metrics := CombatMetrics.new()
var wave_metrics_history: Array[CombatMetrics] = []
var emitter_report: Dictionary:
	get:
		return wave_metrics.by_emitter
var circuit_has_connected_cycle: bool = false
var circuit_energy: CircuitEnergy.Branch
var known_mana_cost = 0
var has_unknown_mana_cost = false
var rewards = []
var remaining = 0
var spawn_timer = 0.0
var message = "Build a circuit from the blue core to an emitter."
var rng = RandomNumberGenerator.new()
var kills = 0
var core = Vector2i(0, 2)

func _ready():
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	rng.randomize()
	reset()

func reset():
	board = {core: -1, Vector2i(1,2): 1, Vector2i(2,2): 4, Vector2i(3,2): 9}
	stock = [8,2,2,2,2,2,2,1,1,3]
	wave = 1
	hp = 20
	kills = 0
	phase = Phase.BUILD
	enemies.clear()
	shots.clear()
	rewards.clear()
	wave_metrics_history.clear()
	wave_metrics = CombatMetrics.new()
	compile_circuit()
	message = "Starter circuit ready! Edit it or start wave 1."
	queue_redraw()

func center(p: Vector2i) -> Vector2:
	return ORIGIN + Vector2(p) * CELL + Vector2.ONE * CELL / 2

func compile_circuit():
	var circuit := CircuitCompiler.compile(board, core)
	circuit_has_connected_cycle = circuit.has_connected_cycle
	circuit_energy = null
	if not circuit_has_connected_cycle:
		circuit_energy = CircuitEnergy.account(
			core, MANA_CAPACITY, circuit.operational_outputs, circuit.operational_costs, circuit.operational_splits
		)
	emitters = circuit.emitters
	known_mana_cost = circuit.known_mana_cost
	has_unknown_mana_cost = circuit.has_unknown_mana_cost
	associate_emitter_energy(CircuitEnergy.terminal_efficiencies(circuit_energy))


func associate_emitter_energy(efficiencies: Dictionary) -> void:
	for emitter in emitters:
		var cell: Vector2i = emitter.pos
		if not efficiencies.has(cell):
			push_error("Missing or indeterminate terminal energy for emitter at %s." % str(cell))
		emitter.efficiency = efficiencies.get(cell, 0.0)

func start_wave():
	if phase != Phase.BUILD:
		return
	compile_circuit()
	if circuit_has_connected_cycle:
		return
	if emitters.is_empty():
		message = "Connect at least one emitter to the core!"
		return
	remaining = 5 + wave * 2
	wave_metrics = CombatMetrics.new(predict_enemy_counts(remaining), emitters)
	wave_metrics_history.append(wave_metrics)
	phase = Phase.FIGHT
	spawn_timer = 0.0
	message = "Wave running..."

func _input(event):
	if event is InputEventKey and event.pressed and not event.echo:
		match phase:
			Phase.BUILD:
				if event.keycode == KEY_SPACE:
					start_wave()
			Phase.LOST, Phase.WON:
				if event.keycode == KEY_R:
					reset()
	if not (event is InputEventMouseButton and event.pressed):
		return
	var m = get_global_mouse_position()
	if phase == Phase.REWARD and event.button_index == MOUSE_BUTTON_LEFT:
		for i in range(rewards.size()):
			if Rect2(460+i*205, 570, 190, 65).has_point(m):
				stock[rewards[i]] += 2
				stock[0] += 1
				wave += 1
				phase = Phase.BUILD
				message = "Reward received. Improve your circuit."
		return
	if phase != Phase.BUILD:
		return
	if event.button_index == MOUSE_BUTTON_LEFT:
		for i in range(TYPES.size()):
			if Rect2(32+(i%5)*82, 548+int(i/5)*64, 78, 60).has_point(m):
				selected = i
		if Rect2(880, 645, 185, 48).has_point(m):
			start_wave()
	var p = Vector2i(floor((m.x-ORIGIN.x)/CELL), floor((m.y-ORIGIN.y)/CELL))
	if p.x < 0 or p.x >= N or p.y < 0 or p.y >= N or p == core:
		return
	if event.button_index == MOUSE_BUTTON_RIGHT and board.has(p):
		stock[board[p]] += 1
		board.erase(p)
		compile_circuit()
	elif event.button_index == MOUSE_BUTTON_LEFT and stock[selected] > 0:
		if board.has(p):
			stock[board[p]] += 1
		board[p] = selected
		stock[selected] -= 1
		compile_circuit()

func roll_enemy_kind(random: RandomNumberGenerator) -> int:
	return random.randi_range(0, 2) if wave >= 3 else 0


func roll_enemy_y(random: RandomNumberGenerator) -> float:
	return random.randf_range(170, 475)


func predict_enemy_counts(count: int) -> Dictionary:
	# Replay both spawn draws on a copy, preserving the live RNG and reward rolls.
	var preview_rng := RandomNumberGenerator.new()
	preview_rng.state = rng.state
	var counts := {}
	for i in range(count):
		var kind := roll_enemy_kind(preview_rng)
		roll_enemy_y(preview_rng)
		counts[kind] = counts.get(kind, 0) + 1
	return counts


func apply_emitter_damage(
	enemy: Dictionary, amount: float, emitter_cell: Vector2i, source: CombatMetrics.DamageSource
) -> void:
	var health_before: float = enemy.hp
	enemy.hp -= amount
	wave_metrics.record_damage(emitter_cell, source, amount, health_before, enemy.hp)


func _process(delta):
	if phase == Phase.FIGHT:
		wave_metrics.duration_seconds += delta
		spawn_timer -= delta
		if remaining > 0 and spawn_timer <= 0:
			var kind := roll_enemy_kind(rng)
			var health = (18.0 + wave*7.0) * (1.7 if kind == 2 else 1.0)
			enemies.append({"pos": Vector2(1050, roll_enemy_y(rng)), "hp": health, "maxhp": health, "speed": (72.0 if kind == 1 else 38.0 if kind == 2 else 52.0)+wave*2, "slow": 0.0, "burn": 0.0, "kind": kind})
			remaining -= 1
			spawn_timer = maxf(0.35, 1.0-wave*0.045)
		for e in enemies:
			e.slow = maxf(0,e.slow-delta)
			if e.burn > 0:
				apply_emitter_damage(e, 5.0 * delta * e.burn_efficiency, e.burn_source, CombatMetrics.DamageSource.BURN)
				e.burn -= delta
			e.pos.x -= e.speed*delta*(0.45 if e.slow > 0 else 1.0)
			if e.hp > 0.0:
				wave_metrics.observe_enemy_position(e.pos.x, DEFENSE_LINE_X)
		for a in emitters:
			if a.efficiency <= 0.0:
				continue
			a.timer -= delta
			if a.timer <= 0 and not enemies.is_empty():
				var target = enemies[0]
				for e in enemies:
					if e.pos.x < target.pos.x:
						target = e
				if target.hp <= 0:
					continue
				a.timer = maxf(0.12,a.interval)
				var shot_damage: float = a.damage * a.efficiency
				wave_metrics.record_shot(a.pos)
				apply_emitter_damage(target, shot_damage, a.pos, CombatMetrics.DamageSource.DIRECT)
				var col = COLORS[a.element] if a.element > 0 else Color.WHITE
				shots.append({"a":center(a.pos),"b":target.pos,"color":col,"life":0.15})
				if a.element == 1:
					target.burn = 2.0
					target.burn_source = a.pos
					target.burn_efficiency = a.efficiency
				if a.element == 2: target.slow = 1.6
				if a.element == 3:
					var count = 0
					for e in enemies:
						if e != target and e.pos.distance_to(target.pos) < 140 and count < 2:
							if e.hp <= 0.0:
								continue
							apply_emitter_damage(e, shot_damage * 0.6, a.pos, CombatMetrics.DamageSource.CHAIN)
							shots.append({"a":target.pos,"b":e.pos,"color":col,"life":0.15})
							count += 1
		for i in range(enemies.size()-1,-1,-1):
			if enemies[i].hp <= 0:
				kills += 1
				wave_metrics.record_elimination(enemies[i].kind)
				enemies.remove_at(i)
			elif enemies[i].pos.x < DEFENSE_LINE_X:
				hp -= 1
				wave_metrics.record_core_arrival(enemies[i].kind)
				enemies.remove_at(i)
		if hp <= 0:
			phase = Phase.LOST
			message = "Core destroyed. Press R to retry."
		elif remaining == 0 and enemies.is_empty():
			if wave == 10:
				phase = Phase.WON
				message = "Victory! Press R to play again."
			else:
				phase = Phase.REWARD
				rewards.clear()
				while rewards.size() < 3:
					var r = rng.randi_range(1,9)
					if not rewards.has(r): rewards.append(r)
				message = "Choose a reward: two runes + one wire."
	for i in range(shots.size()-1,-1,-1):
		shots[i].life -= delta
		if shots[i].life <= 0: shots.remove_at(i)
	queue_redraw()

func label_at(p: Vector2, s: String, size: int = 18, color: Color = Color.WHITE):
	draw_string(ThemeDB.fallback_font,p,s,HORIZONTAL_ALIGNMENT_LEFT,-1,size,color)

func draw_rune(top_left: Vector2, size: float, region: Rect2):
	var draw_size := region.size * (size / maxf(region.size.x, region.size.y))
	var offset := (Vector2.ONE * size - draw_size) * 0.5
	draw_texture_rect_region(RUNE_ATLAS, Rect2(top_left + offset, draw_size), region, Color.WHITE, false, true)

func draw_emitter_report() -> void:
	draw_rect(Rect2(441, 131, 626, 382), Color("222c40"))
	label_at(Vector2(458, 158), "Emitter report", 21)
	label_at(Vector2(458, 183), "Column, row / Effective damage / Kills", 15, Color.SKY_BLUE)
	var index := 0
	for cell: Vector2i in emitter_report:
		var stats: Dictionary = emitter_report[cell]
		@warning_ignore("integer_division")
		var column := index / 12
		var row := index % 12
		var position := Vector2(458 + column * 200, 210 + row * 24)
		label_at(position, "(%d, %d)   %.1f   %d" % [
			cell.x + 1, cell.y + 1, stats.effective_damage, stats.kills,
		], 16)
		index += 1

func _draw():
	draw_rect(Rect2(0,0,1100,720),Color("151b29"))
	label_at(Vector2(32,38),"RUNE ENGINE / prototype",30)
	label_at(Vector2(32,70),"Wave %d / 10     Core HP: %d     Kills: %d" % [wave,hp,kills],21)
	label_at(Vector2(32,108),"CIRCUIT",18,Color.SKY_BLUE)
	label_at(Vector2(450,108),"ARENA",18,Color.SKY_BLUE)
	if phase == Phase.BUILD:
		var consumption := str(known_mana_cost) + ("+" if has_unknown_mana_cost else "")
		var mana_label := "Mana: %s / %d per sec" % [consumption, MANA_CAPACITY]
		if has_unknown_mana_cost:
			mana_label += " (unknown rune cost)"
		var reduced := 0
		var inactive := 0
		for emitter in emitters:
			if emitter.efficiency < 1.0:
				reduced += 1
			if emitter.efficiency <= 0.0:
				inactive += 1
		if not emitters.is_empty():
			if inactive == emitters.size():
				mana_label += "  |  All emitters inactive"
			else:
				mana_label += "  |  Reduced: %d/%d  Inactive: %d" % [reduced, emitters.size(), inactive]
		var mana_color := Color.ORANGE if reduced > 0 or known_mana_cost > MANA_CAPACITY else Color.SKY_BLUE
		label_at(Vector2(450, 70), mana_label, 18, mana_color)
	draw_rect(Rect2(440,130,628,384),Color("26362e"))
	draw_line(Vector2(DEFENSE_LINE_X,130),Vector2(DEFENSE_LINE_X,514),Color.ORANGE,3)
	for y in range(N):
		for x in range(N):
			var p = Vector2i(x,y)
			var rect = Rect2(ORIGIN+Vector2(p)*CELL,Vector2.ONE*CELL)
			draw_rect(rect,Color("222c40"))
			draw_rect(rect,Color("46536b"),false,1)
	for p in board:
		for d in [Vector2i.RIGHT,Vector2i.DOWN]:
			if board.has(p+d): draw_line(center(p),center(p+d),Color("7594ad"),5)
	var inactive_cells := {}
	if phase == Phase.BUILD:
		for emitter in emitters:
			if emitter.efficiency <= 0.0:
				inactive_cells[emitter.pos] = true
	for p in board:
		var k = board[p]
		var region: Rect2 = GENERATOR_REGION if k == -1 else RUNE_REGIONS[k]
		if inactive_cells.has(p):
			draw_rune(center(p) - Vector2(19, 26), 38.0, region)
		else:
			draw_rune(center(p) - Vector2(25, 25), 50.0, region)
	if phase == Phase.BUILD:
		for emitter in emitters:
			if emitter.efficiency >= 1.0:
				continue
			var label := "Inactive" if emitter.efficiency <= 0.0 else "%d%%" % maxi(1, floori(emitter.efficiency * 100.0))
			var baseline_offset := 26 if inactive_cells.has(emitter.pos) else 20
			label_at(center(emitter.pos) + Vector2(-25, baseline_offset), label, 13, Color.ORANGE)
	for e in enemies:
		var sz = 30 if e.kind == 2 else 18 if e.kind == 1 else 24
		draw_rect(Rect2(e.pos-Vector2.ONE*sz/2,Vector2.ONE*sz),Color.INDIAN_RED if e.slow <= 0 else Color.SKY_BLUE)
		draw_rect(Rect2(e.pos+Vector2(-15,-23),Vector2(30,4)),Color.BLACK)
		draw_rect(Rect2(e.pos+Vector2(-15,-23),Vector2(30*clampf(e.hp/e.maxhp,0,1),4)),Color.LIME_GREEN)
	for s in shots:
		draw_line(s.a,s.b,s.color,3)
	if phase in [Phase.REWARD, Phase.WON, Phase.LOST]:
		draw_emitter_report()
	for i in range(TYPES.size()):
		var p = Vector2(32+(i%5)*82,548+int(i/5)*64)
		var rect = Rect2(p,Vector2(78,60))
		draw_rect(rect,Color("35435a") if selected == i else Color("222c40"))
		draw_rect(rect,COLORS[i],false,2 if selected == i else 1)
		draw_rune(p + Vector2(6, 5), 27.0, RUNE_REGIONS[i])
		label_at(p + Vector2(40, 25), str(stock[i]), 18, COLORS[i])
		label_at(p+Vector2(6,46),TYPES[i],13)
	var preparation_message: String = message
	if phase == Phase.BUILD and circuit_has_connected_cycle:
		preparation_message = CIRCUIT_LOOP_MESSAGE
	label_at(Vector2(450, 540), preparation_message, 18)
	if phase == Phase.REWARD:
		for i in range(rewards.size()):
			var p = Vector2(460+i*205,570)
			draw_rect(Rect2(p,Vector2(190,65)),Color("35435a"))
			label_at(p+Vector2(12,38),"+2 "+TYPES[rewards[i]],21,COLORS[rewards[i]])
	elif phase == Phase.BUILD:
		label_at(Vector2(450,580),"Left click: place / replace. Right click: remove.",16)
		label_at(Vector2(450,605),"Flow: right first, then up/down. Split branches.",16)
		draw_rect(Rect2(880,645,185,48),Color("32654c"))
		label_at(Vector2(895,675),"START / Space",20)
	elif phase == Phase.FIGHT:
		label_at(Vector2(450,580),"Incoming: %d   Active: %d" % [remaining,enemies.size()],20)
