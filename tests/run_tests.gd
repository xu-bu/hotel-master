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
	for i in cleaners:
		sim.hire("cleaners")
	for i in desk:
		sim.hire("desk")
	for i in 3:
		sim.begin_day()
		sim.end_day()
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
	closed.hire("cleaners")
	closed.begin_day()
	check(closed.hiring("cleaners") == 1 and closed.staff("cleaners") == 1, "招人第一天还没到岗")
	closed.end_day()
	for i in 2:
		closed.begin_day()
		closed.end_day()
	check(closed.staff("cleaners") == 2 and closed.open_hotel(), "两天后到岗，可以开业")

	# 白天下单，正好两天后的同一时刻到岗，不用等到第二天早上
	var mid = start(3, 0, 1, 1)
	mid.begin_day()
	mid.s.clock = 0.4
	mid.hire("cleaners")
	check(absf(mid.progress_list()[0].left - 2.0) < 0.001, "招人的进度条从 2 天开始")
	for i in 2:
		mid.end_day()
		mid.begin_day()
	mid.s.clock = 0.35
	mid.finish_jobs(mid.player())
	var early: int = mid.staff("cleaners")
	mid.s.clock = 0.4
	mid.finish_jobs(mid.player())
	check(early == 1 and mid.staff("cleaners") == 2, "到点才到岗，不提前也不拖后")
	mid.player().wk.complaints["warm"] = 5
	var warned: bool = "热水忽冷忽热" in str(mid.warnings())
	mid.s.event = {"kind": "boiler", "title": "测试", "options": ["a", "b", "c"], "day": int(mid.s.day) - 1, "t": 0.0}
	mid.answer(0)
	check(warned and not "热水忽冷忽热" in str(mid.warnings()), "热水修好后，提醒马上消失")

	# 实时播放：一天里显示的现金从昨晚的数接上，走到真实现金；房间状态和住客数对得上
	var live = start(11, 5, 2, 1)
	var ok_cash := true
	var ok_rooms := true
	var checkins := 0
	for d in 60:
		var before := float(live.player().cash)
		live.begin_day()
		live.s.clock = 0.0
		ok_cash = ok_cash and absf(live.live_cash() - before) < 1.5
		live.s.clock = 1.0
		ok_cash = ok_cash and absf(live.live_cash() - float(live.player().cash)) < 1.5
		var on := 0
		for room in live.player().board:
			if live.room_state(room) == "on":
				on += 1
			if float(room["in"]) >= 0.0:
				checkins += 1
		ok_rooms = ok_rooms and on == int(live.player().occupied)
		while not live.s.event.is_empty():
			live.answer(0)
		live.end_day()
	check(ok_cash, "60 天里，实时现金每天首尾都对得上")
	check(ok_rooms and checkins > 100, "60 天里，亮灯的房间数等于真实住客数（共入住 %d 次）" % checkins)

	# 事件过期自动处理
	var late = start(3, 0, 1, 1)
	late.begin_day()
	late.s.event = {"kind": "boiler", "title": "测试", "options": ["a", "b", "c"], "day": int(late.s.day) - 1, "t": 0.8}
	late.end_day()
	late.begin_day()
	check(late.expire_event() == "", "事件第二天还没过期")
	late.end_day()
	late.begin_day()
	late.s.clock = 0.85
	check(late.expire_event() == "测试" and late.player().broken > 0, "两天没处理，按不处理执行")

	# 贷款、买楼、加盖、电梯
	var g = start(21, 4, 2, 1)
	check(g.credit_line() == 0 and not g.start_floor() and not g.start_lift(), "刚开业借不到钱，租来的楼不能加盖或装电梯")
	run(g, 14)
	g.player().cash = 3000000
	for i in 13:
		g.s.history[-1 - i].op = 30000.0
	var worth: float = g.net_worth()
	check(g.buy_building(true) and g.player().owned, "有钱有利润，可以买楼")
	check(absf(g.net_worth() - worth) < 10.0, "买楼那一刻净资产不变")
	g.player().loans = []  # 测工程，不测还款
	check(g.start_floor(), "自己的楼可以申请加盖")
	for i in 60:
		if g.player().build.is_empty():
			g.start_floor()  # 审批可能被驳回，重新申请
		elif g.player().build.stage == "wait_lift":
			break
		run(g, 1)
	check(not g.player().build.is_empty() and g.player().build.stage == "wait_lift" and g.player().floors == 3, "第 4 层盖好了，但没有电梯，验收不通过")
	check(g.start_lift(), "可以装电梯")
	run(g, 4)
	check(g.player().lift and g.player().floors == 4 and g.player().rooms == 20, "电梯完工：%d 层 %d 间" % [g.player().floors, g.player().rooms])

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
		if m == 2:
			c.hire("tech")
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
	run(n, 3)
	check(n.player().cond > 85.0 and Sim.sellable(n.player()) == 10, "第三周已经完工，房间状态变成 %.0f" % n.player().cond)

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
