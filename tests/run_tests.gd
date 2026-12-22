extends SceneTree
## godot --headless --path . -s tests/run_tests.gd
const Sim = preload("res://sim/sim.gd")
var failed := 0


func check(ok: bool, what: String) -> void:
	print(("通过  " if ok else "失败  ") + what)
	if not ok:
		failed += 1


func start(game_seed: int, lot: int, cleaners: int, desk: int):
	var sim = Sim.new()
	sim.new_game(game_seed)
	sim.choose_lot(lot)
	var p: Dictionary = sim.player().policy.duplicate()
	p.cleaners = cleaners
	p.desk = desk
	sim.set_policy(p)
	sim.open_hotel()
	return sim


func run(sim, weeks: int) -> void:
	for i in weeks:
		var res: String = sim.advance()
		while res == "event":
			res = sim.resolve(0)
		if res == "over":
			return


func nights(sim) -> float:
	var t := 0.0
	for rec in sim.s.history:
		t += rec.occ
	return t


func _init() -> void:
	var a = start(7, 2, 1, 1)
	var b = start(7, 2, 1, 1)
	run(a, 30)
	run(b, 30)
	check(var_to_str(a.s) == var_to_str(b.s), "同一个种子、同样操作，结果完全相同")

	for lot in Sim.LOTS:
		var idle = start(3, int(lot.id), 0, 0)
		run(idle, 60)
		check(idle.s.over == "bankrupt" and nights(idle) == 0.0, "%s：不雇人没有客人，第 %d 周破产" % [lot.area, idle.week_no()])

	var short = start(3, 4, 1, 1)
	run(short, 2)
	check(nights(short) == 0.0, "18 间房只有 1 名客房员工，不能营业")
	var no_desk = start(3, 0, 1, 0)
	run(no_desk, 2)
	check(nights(no_desk) == 0.0, "没有前台，不能营业")
	var enough = start(3, 4, 2, 1)
	run(enough, 2)
	check(nights(enough) > 0.0, "18 间房有 2 名客房员工和前台，可以营业")

	var closed = start(3, 4, 1, 1)
	check(not closed.open_hotel() and not closed.player().open, "人手不够时开业按钮无效")
	var hired: Dictionary = closed.player().policy.duplicate()
	hired.cleaners = 2
	closed.set_policy(hired)
	check(closed.open_hotel(), "招够人以后可以开业")

	# 员工辞职后低于最少配置，要停下来问玩家
	var q = start(3, 0, 1, 1)
	run(q, 1)
	q.player().policy.cleaners = 0
	q._short_staffed(q.player())
	check(q.advance() == "event", "辞职后人手不够，会停下来问玩家")
	q.resolve(1)
	check(not q.player().open, "选择停业后，酒店关门")

	# 保养只能减慢变旧，不能变新
	for m in 3:
		var c = start(5, 0, 1, 1)
		var p: Dictionary = c.player().policy.duplicate()
		p.maint = m
		c.set_policy(p)
		var before: float = c.player().cond
		run(c, 12)
		check(c.player().cond < before, "保养档位 %d：房间状态 %.0f → %.1f，没有变新" % [m, before, c.player().cond])

	# 翻修才能变新，工期内一半房间停售
	var n = start(5, 0, 1, 1)
	n.renovate()
	check(Sim.sellable(n.player()) == 5 and not n.renovate(), "翻修期间 10 间房只能卖 5 间，也不能重复开工")
	run(n, 2)
	check(n.player().cond > 85.0 and Sim.sellable(n.player()) == 10, "两周后完工，房间状态变成 %.0f" % n.player().cond)

	# 房价上限：超过上限后几乎没人来，房间再新也一样
	var pricey = start(5, 0, 1, 1)
	pricey.player().cond = 95.0
	var pp: Dictionary = pricey.player().policy.duplicate()
	pp.weekday = 450
	pp.weekend = 450
	pp.discount = 0
	pricey.set_policy(pp)
	run(pricey, 4)
	check(nights(pricey) / pricey.s.history.size() < 0.1, "老城区定价 ¥450、房间 95 分，入住率 %d%%" % int(nights(pricey) / pricey.s.history.size() * 100))

	# 存档往返
	var copy = Sim.new()
	copy.s = bytes_to_var(var_to_bytes(a.s))
	run(a, 5)
	run(copy, 5)
	check(var_to_str(a.s) == var_to_str(copy.s), "存档再读取后，后续结果不变")
	print("失败 %d 项" % failed)
	quit(1 if failed else 0)
