extends SceneTree
## godot --headless --path . -s tests/run_tests.gd
const Sim = preload("res://sim/sim.gd")
var failed := 0


func check(ok: bool, what: String) -> void:
	print(("通过  " if ok else "失败  ") + what)
	if not ok:
		failed += 1


## 把所有员工的某几项性格都设成 to，默认全是普通人，免得随机性格影响别的测试
func traits(sim, to := {"serve": 0, "sue": 0, "grit": 0}) -> void:
	for h in sim.mine():
		sim._sync_team(h)
		for role in h.team:
			for p in h.team[role]:
				p.merge(to, true)


func start(game_seed: int, lot: int, cleaners: int, desk: int):
	var sim = Sim.new()
	sim.new_game(game_seed)
	sim.choose_lot(lot)
	var h: Dictionary = sim.player()
	sim.s.co.cash += Sim.takeover_fee(Sim.LOTS[lot])  # 这里测的是经营，转让费和空楼另外测
	if h.bare:
		h.bare = false
		h.free_days = 0
	h.kiosk = true  # 一名前台就能开业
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
			res = sim.resolve(Sim.default_choice(sim.s.event) if sim.s.event.kind in ["deal", "corp", "manage", "lease", "sale", "stay", "soft", "prepay", "feud"] else 0)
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
		run(idle, 80)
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
	for i in 3:
		closed.begin_day()
		closed.end_day()
	check(closed.hiring("cleaners") == 2 and closed.staff("cleaners") == 0 and float(closed.player().wages_due) == 0.0, "开业前招的人等到开业才到岗，不算工资")
	check(closed.open_hotel() and closed.staff("cleaners") == 2 and closed.staff("desk") == 1 and closed.hiring("cleaners") == 0, "招够了就能开业，当天全部到岗")
	closed.begin_day()
	closed.end_day()
	check(absf(float(closed.player().wages_due) - Sim.wages_week(closed.player()) / 7.0) < 0.01, "从开业那天开始算工资")
	closed.hire("desk")
	check(closed.hiring("desk") == 1 and closed.progress_list().size() == 1, "开过业以后再招人，还是要等 2 天")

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

	# 工资：全职岗位扣掉单位社保约 1370 后，要高过杭州主城区的月最低工资 2660 元（2026-10）
	var full: int = mini(Sim.WAGE_MONTH.desk, Sim.WAGE_MONTH.cleaners) - 1370
	check(full > 2660, "全职员工的工资最低 ¥%d，高于杭州最低工资" % full)
	var pay := int(Sim.WAGE_MONTH.desk) + int(Sim.WAGE_MONTH.cleaners) + int(Sim.WAGE_MONTH.tech)
	check(absf(Sim.wages_week({"policy": {"desk": 1, "cleaners": 1}, "tech": 1}) * 52.0 - pay * 12.0) < 1.0, "一年发的工资正好是 12 个月")

	# 淡旺季：3 月开局，春秋旺、冬天淡，二季度约是一季度的 1.3 倍
	check(Sim.month_of(0) == 3 and Sim.month_of(363) == 2, "3 月 1 日开局")
	var quarter := {1: 0.0, 2: 0.0}
	for d in 364:
		var q := (Sim.month_of(d) + 2) / 3
		if quarter.has(q):
			quarter[q] += (Sim.season_of(d, "family") + Sim.season_of(d, "business")) / 182.0
	check(absf(quarter[2] / quarter[1] - 1.3) < 0.1, "二季度客流是一季度的 %.2f 倍" % (quarter[2] / quarter[1]))

	# 签约前选好员工，第一天就能开业；取消招聘全额退钱
	var crew = Sim.new()
	crew.new_game(3)
	crew.choose_lot(4, {"desk": 1, "cleaners": 2, "tech": 0, "kiosk": true})
	check(crew.open_hotel(), "带够人签约，第一天就能开业")
	var had := int(crew.s.co.cash)
	crew.hire("desk")
	check(crew.cancel_hire("desk") and int(crew.s.co.cash) == had and not crew.cancel_hire("desk"), "取消招聘退回全部招聘费，也不能重复退")

	# 前台：标准三班 3 人；2 人加班也能开，心情大跌；1 人要有自助入住机
	var shift = Sim.new()
	shift.new_game(3)
	shift.choose_lot(0, {"desk": 3, "cleaners": 1})
	var sh: Dictionary = shift.player()
	check(shift.open_hotel() and not Sim.overtime(sh) and shift.run_rate(sh).is_empty(), "三名前台正常开业")
	traits(shift)
	var calm: float = shift.mood_target(sh)
	check(shift.fire("desk") and sh.open and Sim.overtime(sh) and calm - shift.mood_target(sh) == Sim.OVERTIME_MOOD, "裁到两名前台还能营业，心情目标从 %d 掉到 %d" % [calm, shift.mood_target(sh)])
	run(shift, 6)
	var rate: Dictionary = shift.run_rate(sh)
	check(sh.mood < Sim.MOOD_BAD, "加班六周后，心情 %d" % int(sh.mood))
	sh.policy.desk = 3
	var full_rate: Dictionary = shift.run_rate(sh)
	check(full_rate.profit < rate.profit and full_rate.profit < 0, "预计按实际人数算：两名前台每月 ¥%d，三名 ¥%d" % [rate.profit, full_rate.profit])
	sh.policy.desk = 1
	check(not Sim.has_min_staff(sh) and shift.buy_kiosk(sh) and not shift.buy_kiosk(sh), "一名前台不够，去买自助入住机")
	sh.open = false
	run(shift, 1)
	check(sh.kiosk and shift.open_hotel(sh) and not Sim.overtime(sh), "装好自助机，一名前台就能开业")
	var old = Sim.new()
	old.new_game(3)
	old.choose_lot(0, {"desk": 1, "cleaners": 1, "kiosk": true})
	old.open_hotel()
	old.player().erase("kiosk")
	old.migrate()
	check(old.player().kiosk and Sim.has_min_staff(old.player()), "旧存档里一名前台的店送一台自助机，不会停业")

	# 实时播放：一天里显示的现金从昨晚的数接上，走到真实现金；房间状态和住客数对得上
	var live = start(11, 5, 2, 1)
	var ok_cash := true
	var ok_rooms := true
	var checkins := 0
	for d in 60:
		var before := float(live.s.co.cash)
		live.begin_day()
		live.s.clock = 0.0
		ok_cash = ok_cash and absf(live.live_cash() - before) < 1.5
		live.s.clock = 1.0
		ok_cash = ok_cash and absf(live.live_cash() - float(live.s.co.cash)) < 1.5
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
	g.s.co.cash = 3000000
	for i in 13:
		g.s.history[-1 - i].op = 30000.0
	for lot in Sim.LOTS:
		var years: float = g.base_price({"lot": lot.id, "price_months": Sim.town(lot).price_months}) / (lot.rent * 12.0)
		check(years >= 20.0 and years <= 30.0, "%s：楼价等于 %.0f 年租金" % [lot.area, years])
	var worth: float = g.net_worth()
	for i in 13:
		g.s.history[-1 - i].op = 5000.0
	var lines: Array = Sim.TERMS.map(func(m): return g.credit_line(m))
	check(0 < lines[0] and lines[0] < lines[1] and lines[1] <= lines[2], "期限越长，每月还得越少，能借得越多：1、3、5 年分别是 ¥%d、¥%d、¥%d" % lines)
	for i in 13:
		g.s.history[-1 - i].op = 30000.0
	check(g.buy_building() and g.player().owned, "有钱有利润，可以买楼")
	check(absf(g.net_worth() - worth) < 10.0, "买楼那一刻净资产不变")
	check(g.debt_service() > g.player().rent, "贷款买楼后，每月还款 ¥%d，比原来的月租 ¥%d 高" % [g.debt_service(), g.player().rent])
	# 贷款：期限决定利率和还法，数字按真实水平
	var bank = start(22, 4, 2, 1)
	var rates: Array = [bank.loan_rate(12), bank.loan_rate(36), bank.loan_rate(60), bank.loan_rate(120, true), bank.loan_rate(180, true)]
	for i in 5:
		check(is_equal_approx(rates[i], [0.04, 0.04, 0.045, 0.04, 0.04][i]), "开局利率，%s：%.1f%%" % [["借 1 年", "借 3 年", "借 5 年", "买楼 10 年", "买楼 15 年"][i], rates[i] * 100.0])
	var low := 1.0
	var high := 0.0
	for day in range(0, 380, 5):
		for credit in [0.0, 100.0]:
			bank.s.day = day
			bank.s.credit = credit
			low = minf(low, bank.loan_rate(12))
			high = maxf(high, bank.loan_rate(60))
	check(low >= 0.0299 and high <= 0.0551, "利率在 3.0%% 到 5.5%% 之间：实际 %.1f%% 到 %.1f%%" % [low * 100.0, high * 100.0])
	bank.s.day = 0
	bank.s.credit = 50.0
	bank.s.co.cash = 9000000
	bank._add_loan("短", 120000.0, 12)
	bank._add_loan("长", 120000.0, 36)
	check(is_equal_approx(Sim.loan_due(bank.s.co.loans[0]), 400.0), "借 1 年，每月只付利息")
	check(bank.debt_service() > 2.0 * 3500.0, "银行考核时，1 年期的本金摊到每个月")
	bank.s.credit = 90.0
	bank.s.news = []
	for i in 11:
		var due: float = bank.loans_due()
		var purse: float = bank.s.co.cash
		bank._bank_month()
		check(absf(purse - float(bank.s.co.cash) - due) < 3.0, "第 %d 个月，实际扣的钱等于预告的 ¥%d" % [i + 1, due])
	check(is_equal_approx(bank.s.co.loans[0].left, 120000.0) and is_equal_approx(bank.s.co.loans[0].rate, 0.04), "满一年前，1 年期的本金没还，利率没变")
	check(is_equal_approx(bank.s.co.loans[1].rate, 0.04), "浮动利率不满一年不变")
	check(bank.s.news.filter(func(x): return "一次还本金 ¥120,000" in x).size() == 2, "到期前两个月和前一个月各提醒一次")
	check(is_equal_approx(bank.loans_due(), 120400.0 + Sim.loan_due(bank.s.co.loans[1])), "最后一个月要付本金和利息")
	bank._bank_month()
	check(bank.s.co.loans.size() == 1 and bank.s.co.loans[0].name == "长", "满一年，1 年期贷款还清")
	check(bank.s.co.loans[0].rate < 0.0399, "满一年，浮动利率按当时的基准和信用调整：%.2f%%" % (bank.s.co.loans[0].rate * 100.0))
	for i in 24:
		bank._bank_month()
	check(bank.s.co.loans.is_empty(), "借 3 年，36 个月正好还清")
	check(not bank.borrow(10000, 24) and not g.buy_building(36), "没有的期限借不了")
	# 老存档里已经买下的楼，市价仍按当年的算法
	var bought = Sim.new()
	bought.s = bytes_to_var(var_to_bytes(g.s))
	bought.s.erase("rules")
	bought.player().erase("price_months")
	bought.migrate()
	check(is_equal_approx(bought.base_price(bought.player()), bought.player().rent * 48.0), "老存档里买下的楼，不会突然涨价")
	g.s.co.loans = []  # 测工程，不测还款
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

	# 破产公司的资产：先查、再买、再卖
	var seen := {}
	for sd in 40:
		var z = start(sd, 0, 1, 1)
		z.s.co.cash = 9000000
		for day in range(1, 365):
			z.s.day = day
			z.s.event = {}
			z._maybe_deal(day)
			if not z.s.event.is_empty():
				var e: Dictionary = z.s.event
				seen[e.asset] = int(seen.get(e.asset, 0)) + 1
				if day < Sim.DEAL_FROM_DAY or e.price > e.worth * 2.5 or e.price < 10000:
					seen.wrong = e
	check(seen.size() == Sim.DEALS.size() and not seen.has("wrong"), "40 局每局一年，各种资产都出现过：%s" % seen)
	var poor = start(1, 0, 1, 1)
	var offered := 0
	for day in range(56, 2000):
		poor.s.co.cash = 40000
		poor.s.event = {}
		poor.s.day = day
		poor._extend_econ()
		poor._maybe_deal(day)
		if not poor.s.event.is_empty():
			offered += 1
			if int(poor.s.event.price) > 40000:
				offered = -9999
	check(offered > 0, "只出现买得起的资产（现金 4 万时出现 %d 次）" % offered)
	var d = start(9, 0, 1, 1)
	run(d, 2)
	d.begin_day()
	d.s.clock = 0.5
	d.s.event = {}
	d.s.queue = []
	d.s.co.cash = 500000
	var offer := {"kind": "deal", "day": int(d.s.day) - 1, "t": 0.4, "asset": 1, "price": 150000, "fee": 2000, "worth": 200000.0, "bad": false, "title": "测试", "text": "", "options": ["查", "买", "不买"], "need": [2000, 150000, 0]}
	d._push_event(offer.duplicate())
	check(d.answer(0) and d.s.event.options.size() == 2 and d.s.co.cash == 498000, "花钱查清楚以后，再问买不买")
	check(d.event_visible() and d.event_left() > 1.9, "查完以后重新有两天考虑，而且马上看得到")
	var op0: float = d.week_profit(d.player().wk)
	d.answer(0)
	check(d.s.assets.size() == 1 and d.s.co.cash == 348000, "买下以后扣钱，资产到手")
	check(d.week_profit(d.player().wk) == op0, "买卖资产不算进酒店利润，转让费不会虚高")
	var id: int = d.s.assets[0].id
	check(d.sell_asset(id) and not d.sell_asset(id), "可以挂牌卖，不能重复挂")
	var span := 0
	while not d.s.assets.is_empty() and span < 60:
		d.end_day()
		d.begin_day()
		d.s.event = {}
		span += 1
	check(absi(span - int(Sim.DEALS[1].days)) <= 1, "挂牌 %d 天后卖掉" % span)
	d.s.event = {}
	offer.day = int(d.s.day) - 1
	offer.bad = true
	offer.worth = 90000.0
	d.s.co.cash = 500000
	d._push_event(offer.duplicate())
	d.answer(1)
	var value: float = d.asset_value(d.s.assets[0])
	check(d.s.assets[0].bad and value < 150000.0, "没查就买，可能买到有问题的，只值 ¥%d" % value)
	d.sell_asset(d.s.assets[0].id)
	d.rush_asset(d.s.assets[0].id)
	check(d.s.co.cash == 350000 + int(round(value * Sim.RUSH_SALE)) and d.s.assets.is_empty() and not d.has_job("sell"), "急售马上到账，挂牌也一起取消")
	d._push_event(offer.duplicate())
	d.s.co.cash = 1000
	d.answer(1)
	check(d.s.assets.is_empty() and d.s.co.cash == 1000, "钱不够就买不成，也不扣钱")
	d.s.event = {}
	d.s.queue = []
	d._push_event(offer.duplicate())
	d.s.day += 5
	check(d.expire_event() != "" and d.s.assets.is_empty(), "过期不处理，等于不买")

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
	check(n.player().cond > Sim.RENO_COND - 1.0 and Sim.sellable(n.player()) == 10, "第三周已经完工，房间状态变成 %.0f" % n.player().cond)

	# 房价上限：超过上限后几乎没人来，房间再新也一样
	var pricey = start(5, 0, 1, 1)
	pricey.player().cond = 95.0
	var pp: Dictionary = pricey.player().policy.duplicate()
	pp.weekday = 450
	pp.weekend = 450
	pp.discount = 0
	pricey.set_policy(pp)
	run(pricey, 4)
	check(nights(pricey) / pricey.s.history.size() < 0.1, "河坊街定价 ¥450、房间 95 分，入住率 %d%%" % int(nights(pricey) / pricey.s.history.size() * 100))

	# 存档往返
	var copy = Sim.new()
	copy.s = bytes_to_var(var_to_bytes(a.s))
	run(a, 5)
	run(copy, 5)
	check(var_to_str(a.s) == var_to_str(copy.s), "存档再读取后，后续结果不变")
	print("失败 %d 项" % failed)
	quit(1 if failed else 0)
