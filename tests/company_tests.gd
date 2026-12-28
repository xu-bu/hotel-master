extends SceneTree
## 多家店、店长、房东、渠道、全面翻修、加装设备。
## godot --headless --path . -s tests/company_tests.gd -- [第几份 0-2，不填就全跑]
const Sim = preload("res://sim/sim.gd")
const Chain = preload("res://tools/chain.gd")
const QUIET := ["deal", "corp", "lease", "sale", "stay", "soft", "prepay", "feud"] + Sim.SABOTAGE + Sim.LUCK
const NOBODY := {"held": 0, "business": {"rooms": 0, "money": 0.0}, "family": {"rooms": 0, "money": 0.0}}  # 没有整批订走的房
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


## 把店里每个人的心情都设成 v
func set_mood(sim, h: Dictionary, v: float) -> void:
	h.mood = v
	for p in sim.people_of(h):
		p.mood = v


func start(game_seed: int, lot: int, cash := 0):
	var sim = Sim.new()
	sim.new_game(game_seed)
	sim.choose_lot(lot, {"desk": 1, "cleaners": Sim.min_cleaners(Sim.LOTS[lot]) + 1, "kiosk": true})
	var h: Dictionary = sim.player()
	sim.s.co.cash += Sim.takeover_fee(Sim.LOTS[lot])  # 这里测的是经营，转让费和空楼另外测
	if h.bare:
		h.bare = false
		h.free_days = 0
	traits(sim)
	sim.open_hotel()
	sim.s.co.cash += cash
	return sim


func run(sim, weeks: int) -> void:
	for i in weeks:
		var res: String = sim.advance()
		while res == "event":
			res = sim.resolve(Sim.default_choice(sim.s.event) if sim.s.event.kind in QUIET else 0)
		if res == "over":
			return


## 走到一天的中间，并清掉突发事件
func midday(sim) -> void:
	sim.begin_day()
	sim.s.clock = 0.5
	sim.s.event = {}
	sim.s.queue = []


func crew(sim, lot: int, mgr := true) -> Dictionary:
	var c := {"desk": 1, "cleaners": Sim.min_cleaners(Sim.LOTS[lot]) + 1, "kiosk": true}
	if mgr:
		c.mgr = sim.candidates()[0]
	return c


func _init() -> void:
	var parts := [[_companies, _two_kinds, _landlords, _channels, _many_here, _no_room, _shut_now, _kiosk_wear, _lease_more], [_manager_tiers, _managers, _gear, _facilities, _mood, _wage_delay, _people, _bonds, _romance, _mood_why, _short_staff, _mood_tiers, _mgr_traits], [_cities, _renovation, _reopen, _kit, _stars, _fame, _lure, _luck, _random_player]]
	var args := OS.get_cmdline_user_args()
	for i in parts.size():
		if args.is_empty() or int(args[0]) == i:
			for test in parts[i]:
				var from := Time.get_ticks_msec()
				test.call()
				print("（%.1f 秒）" % ((Time.get_ticks_msec() - from) / 1000.0))
	print("失败 %d 项" % failed)
	quit(1 if failed else 0)


## 两座城市：各用各的数，一局只在一座城市
func _cities() -> void:
	check(range(Sim.LOTS.size()).all(func(i): return int(Sim.LOTS[i].id) == i), "地段编号就是在表里的位置")
	for k in Sim.CITIES:
		var c: Dictionary = Sim.CITIES[k]
		check(Sim.CITIES.hz.keys().all(func(x): return c.has(x)) and ["family", "business"].all(func(x): return c.season[x].size() == 12 and absf(c.season[x].reduce(func(a, b): return a + b) / 12.0 - 1.0) < 0.03), "%s：每一项都有数，十二个月的淡旺季平均是 1" % c.name)
		var lots: Array = Sim.city_lots(k)
		check(lots.size() >= 15 and ["一流", "好", "普通", "差"].all(func(r): return lots.any(func(l): return Sim.lot_rank(l) == r)), "%s：%d 个地段，四种水平都有" % [c.name, lots.size()])
	# 同样的楼放在两座城市，差的只是城市的数
	var hz := {"lot": 0}
	var sz := {"lot": 15}
	check(is_equal_approx(Sim.fair_price_of(sz, 1.0, 80.0) / Sim.fair_price_of(hz, 1.0, 80.0), 325.0 / 285.0), "深圳的经济型房价是杭州的 1.14 倍")
	check(is_equal_approx(Sim.tier_price(hz, 5), float(Sim.TIERS[5].price)) and Sim.tier_price(sz, 5) > Sim.tier_price(hz, 5) and is_equal_approx(Sim.tier_price(sz, 2), Sim.tier_price(hz, 2)), "高档以上深圳贵得更多，简装的倍数一样")
	check(Sim.unit_cost(sz, "clean") == int(Sim.unit_cost(hz, "clean") * 1.25), "深圳的装修每平方米贵四分之一")
	check(Sim.wages_month(sz, 1, 1, 1) == 6100 + 6300 + 2950 and Sim.wages_month(hz, 1, 1, 1) == 6200 + 5900 + 2800, "两座城市的工资不同")
	check(Sim.takeover_fee(Sim.LOTS[18]) > Sim.takeover_fee(Sim.LOTS[21]), "转让费跟着各区走：科技园比坂田贵")
	# 开一局深圳
	var g = Sim.new()
	g.new_game(5)
	var plan := {"style": "clean", "sign": "测试"}
	check(g.cash_after_signing(Sim.site(15, true), Sim.least_crew(Sim.LOTS[15]), plan) > 60000, "深圳开局开得起一家 10 间房的简装店")
	g = start(5, 15, 900000)
	var h: Dictionary = g.player()
	check(g.s.city == "sz" and int(h.price_months) == 350 and Sim.wage_of(h, "desk") == 6100, "第一家店在深圳，整局按深圳算")
	var names: Array = g.s.calendar.map(func(e): return e.name)
	check(names.any(func(n): return n in ["电子展", "文博会"]) and not "行业展会" in names, "大事表换成深圳的")
	check(g.expand_blocker(1, {}, {"sign": "测试"}) == "这栋楼不在深圳" and not g.expand(1, {}, {"sign": "测试"}), "深圳的公司不能去杭州开分店")
	check(g.s.hotels.all(func(o): return Sim.city_id(o) == "sz"), "对手也在深圳")
	run(g, 60)
	check(g.s.over == "" and g.s.hotels.all(func(o): return Sim.city_id(o) == "sz"), "东门（普通地段，破旧）经营 60 周没有破产，城市没有串")
	var storms := {}
	for seed_no in 12:
		var x = Sim.new()
		x.new_game(seed_no + 1)
		x.choose_lot(15, {"desk": 2, "cleaners": 2})
		x.s.day = 300  # 一次排好一整年的大事
		x._extend_calendar()
		for e in x.s.calendar:
			if e.name in ["台风", "暴雨预警"]:
				storms[e.name] = storms.get(e.name, []) + [Sim.month_of(int(e.start))]
	check(storms.has("台风") and storms["台风"].all(func(m): return m >= 6 and m <= 10) and storms.get("暴雨预警", []).all(func(m): return m < 6 or m > 10), "深圳 6 到 10 月来的是台风，别的月份是暴雨：%s" % storms)
	var again = start(5, 0)
	check(again.s.city == "hz" and again.s.calendar.all(func(e): return e.name != "台风"), "换一局在杭州开店，还是杭州")
	for id in range(15, 32):  # 每个深圳地段都能开起来
		var each = Sim.new()
		each.new_game(3)
		each.choose_lot(id, Sim.least_crew(Sim.LOTS[id]))
		each.s.co.cash = 3000000
		each.player().bare = false
		each.player().free_days = 0
		each.open_hotel()
		run(each, 3)
		check(each.s.over == "" and each.player().hist[-1].occ > 0.0, "%s（%s地段）有客人住" % [Sim.LOTS[id].area, Sim.lot_rank(Sim.LOTS[id])])


func _companies() -> void:
	print("— 多家店")
	var a = start(5, 0)
	a.s.co.cash = 900000
	check("13 周" in a.expand_blocker(6) and not a.expand(6), "没有经营记录租不了大楼：%s" % a.expand_blocker(6))
	run(a, 13)
	a.s.co.cash = 20000
	check("现金" in a.expand_blocker(6) and not a.expand(6), "钱不够不能再租：%s" % a.expand_blocker(6))
	a.s.co.cash = 900000
	check(not a.expand(0) and not a.expand(int(a.rival().lot)), "接过的店、对手接走的店不能再接：%s" % a.expand_blocker(0))
	var lot: Dictionary = Sim.LOTS[6]
	var c := crew(a, 6, false)
	var cost: int = a.deposit(lot) + a.opening_cost(lot) + Sim.takeover_fee(lot) + 4 * Sim.HIRE_COST + Sim.KIOSK_COST
	check(a.expand(6, c) and int(a.s.co.cash) == 900000 - cost, "租第二家扣了押金、开业费、转让费和招聘费（免第一个月租金）")
	check(a.mine().size() == 2 and int(a.player().lot) == 6, "租完自动切到新店")
	check(a.total_staff() == 7 and a.open_hotel(), "7 名员工不用店长，第二家也能开门：%s" % a.open_blocker())
	run(a, 12)
	var one: Dictionary = a.mine()[0]
	var two: Dictionary = a.mine()[1]
	check(one.hist[-1].occ > 0.4 and two.hist[-1].occ > 0.4, "两家都有客人：%d%% 和 %d%%" % [one.hist[-1].occ * 100, two.hist[-1].occ * 100])
	var rec: Dictionary = a.s.history[-1]
	check(absf(rec.op - one.hist[-1].op - two.hist[-1].op) < 0.01 and absf(rec.revenue - one.hist[-1].revenue - two.hist[-1].revenue) < 0.01, "公司周报等于两家店相加")
	# 月报：每个月都留着，和每周的账对得上
	var books: Array = a.s.co.books
	check(books.map(func(b): return b.month) == [3, 4, 5, 6, 7] and books.all(func(b): return b.year == 1), "25 周，留下 %d 份月报：%s 月" % [books.size(), "、".join(books.map(func(b): return str(b.month)))])
	var weeks := 0.0
	for x in a.s.history:
		weeks += float(x.profit)
	var months: float = a.company_month()
	for b in books:
		months += float(b.rec.profit)
	check(absf(weeks - months) < 1.0, "每个月的利润加上这个月到今天 ¥%d，等于每周加起来 ¥%d" % [months, weeks])
	check(absf(a.company_month() - (months - books.reduce(func(sum, b): return sum + float(b.rec.profit), 0.0))) < 0.01, "多看几次，这个月的数不会变")
	check(one.books.size() == 5 and two.books.size() < 5 and books[-1].by.size() == 2, "新店从开张那个月才有月报；公司月报列出 %s" % ", ".join(books[-1].by.map(func(x): return x.name)))
	var both: float = one.books[-1].rec.profit + two.books[-1].rec.profit - books[-1].sum.interest - books[-1].sum.other + one.books[-1].sum.other + two.books[-1].sum.other
	check(absf(books[-1].rec.profit - both) < 1.0, "公司月报等于两家店相加，再减公司自己的开销")
	check(one.books[-1].sum.nights > 0 and one.books[-1].rec.occ < 1.0 and one.books[-1].sum.capacity in [300, 310], "一个月 30 或 31 天的房间数：%d" % one.books[-1].sum.capacity)
	var kept = Sim.new()
	kept.s = bytes_to_var(var_to_bytes(a.s))
	kept.migrate()
	check(kept.s.co.books.size() == 5 and is_equal_approx(kept.company_month(), a.company_month()), "存档后月报还在")
	var left: float = kept.week_profit(kept.month_now(kept.mine()[1]))
	var before: float = kept.company_month()
	kept._remove_hotel(kept.mine()[1])
	check(is_equal_approx(kept.company_month(), before) and is_equal_approx(kept.s.co.gone[0].profit, left), "转走一家店，它这个月的利润还算在公司里")
	var alone = start(5, 0, 900000)
	run(alone, 25)
	var gap := 0.0
	for i in 8:
		gap += (one.hist[-1 - i].occ - alone.mine()[0].hist[-1 - i].occ) / 8.0
	check(absf(gap) < 0.12, "开第二家店，第一家的入住率只差 %d 个百分点" % int(round(gap * 100)))
	check(a.open_blocker(one) == "", "第一家照常营业")

	var worth: float = a.sale_value()
	var got: float = a.transfer_value(two)
	var cash := int(a.s.co.cash)
	check(a.transfer(two) and a.mine().size() == 1 and absf(a.s.co.cash - cash - got) < 2.0, "转让一家店，到手 ¥%d" % got)
	check(absf(a.sale_value() - worth) < 5.0, "转让前后总身家不变")
	check(not a.transfer(), "最后一家不能这样转让")
	run(a, 3)
	check(a.s.over == "", "转让后继续经营")

	var full = start(8, 1, 9000000)
	run(full, 13)  # 大楼要有经营记录才租得到
	for id in 10:
		if full.lot_user(id).is_empty():
			full.expand(id, crew(full, id), {"style": "clean", "sign": "测试"})
	check(full.mine().size() == 9, "可以把空着的楼全租下来（%d 家）" % full.mine().size())
	run(full, 30)
	var month := func(h): return h.hist.slice(-4).reduce(func(sum, x): return sum + float(x.occ), 0.0) / 4.0  # 看四周的平均，一周忽高忽低
	var rows: Array = full.mine().map(func(h): return "%s %d%%" % [Sim.LOTS[h.lot].area, month.call(h) * 100])
	check(full.mine().all(func(h): return month.call(h) > 0.35), "九家店都有生意：%s" % "，".join(rows))
	var b = start(5, 0, 900000)
	run(b, 13)  # 大楼要有经营记录才租得到
	b.expand(6, crew(b, 6))
	run(b, 5)
	var copy = Sim.new()
	copy.s = bytes_to_var(var_to_bytes(b.s))
	copy.migrate()
	run(b, 10)
	run(copy, 10)
	check(var_to_str(b.s) == var_to_str(copy.s), "两家店的存档，读取后结果不变")


## 接手的店：转让费、旧评价、签约前检查。空楼：起名、装修、免租期
## 人数不够时当场关门：没到店的客人今天不来了，已经住下的住完这一晚
func _shut_now() -> void:
	print("— 当场停业")
	for act in ["辞退", "调走", "关门后重算"]:
		var a = start(5, 0, 900000)
		run(a, 14)
		a.s.co.cash = 900000
		check(a.expand(6, crew(a, 6)), "%s：再开一家店" % act) if act == "调走" else null
		a.s.sel = int(a.mine()[0].id)
		var h: Dictionary = a.player()
		while int(h.policy.cleaners) > Sim.min_cleaners(h):
			a.fire("cleaners", h)
		a.begin_day()
		a.s.clock = 0.7
		a.s.event = {}
		a.s.queue = []
		for o in a.mine():  # 另一家店今天的收入不算进来
			if o != h:
				o.flow = []
		var live: float = a.live_cash(h)
		var on: int = h.board.filter(func(b): return a.room_state(b) == "on").size()
		var later: int = h.board.filter(func(b): return float(b["in"]) > 0.7).size()
		var nights: float = h.wk.nights
		var cost := 0
		if act == "调走":
			a.move_staff(int(h.team.cleaners[0].id), a.mine()[1])
		else:
			a.fire("cleaners", h)
			cost = Sim.FIRE_COST
		check(not h.open and later > 0 and h.wk.nights == nights - later, "%s后马上停业，还没到的 %d 位客人不来了" % [act, later])
		check(absf(a.live_cash(h) - live + cost) < 2.0, "此刻的现金没有突然变（除了遣散费）")
		var before: float = a.live_cash(h)
		a.s.clock = 0.98
		check(h.board.filter(func(b): return a.room_state(b) == "on").size() == on and h.flow.all(func(f): return int(f.room) < 0 or float(f.t) <= 0.7) and a.live_cash(h) <= before + 1.0, "关门后到半夜，房费不再进账，已经住下的 %d 位照住" % on)
		check(int(h.occupied) == on and h.wk.revenue >= 0.0 and h.wk.business + h.wk.family == h.wk.nights, "账本里的间夜也跟着减")
		a.end_day()
		a.begin_day()
		check(int(h.wk.days[-1].sold) == 0, "第二天一位客人都没有")


## 自助入住机：越用越旧，会坏，太旧只能换
func _kiosk_wear() -> void:
	print("— 自助入住机折旧")
	var a = start(5, 0, 900000)
	var h: Dictionary = a.player()
	run(a, 26)
	var half := float(h.kiosk_wear)
	check(half > 5.0 and half < 20.0, "用半年老化 %.1f%%，大约能用 %.1f 年" % [half, 50.0 / half])
	h.kiosk_broken = true
	check(Sim.min_desk(h) == 1 and Sim.full_desk(h) == 3 and Sim.has_min_staff(h) and Sim.overtime(h), "机器坏了不停业，但一名前台要加班")
	a.s.co.cash = 500000
	check(a.fix_kiosk(h) and int(a.s.co.cash) == 500000 - Sim.KIOSK_FIX and Sim.full_desk(h) == 1 and not a.fix_kiosk(h), "花 ¥800 当场修好，没坏不能修")
	h.kiosk_wear = 100.0
	h.wear = 0.0
	h.fatigue = 0.0
	h.kiosk_broken = false
	a.s.event = {}
	a._maybe_event(h, int(a.s.day), 200, 0, a._rng(1, 1))
	check(h.kiosk_broken and a.s.event.kind == "kiosk" and "只能换新" in a.s.event.text and not a.fix_kiosk(h), "用到头了就坏，修不好：%s" % a.s.event.get("text", ""))
	a.answer(0)
	check(a.has_job("kiosk", h) and h.kiosk_broken, "换新的要等 3 天，这几天还是坏的")
	a.s.clock = 0.0
	run(a, 1)
	check(not h.kiosk_broken and float(h.kiosk_wear) < 2.0, "装好后是新的")


## 在租来的楼里多租房间：先同层，再往上，不用买楼
func _lease_more() -> void:
	print("— 多租房间")
	var a = start(5, 1)  # 武林广场（一流地段，简装），10 间 2 层，没有电梯
	var h: Dictionary = a.player()
	h.policy.auto = false
	a.s.co.cash = 0
	check(not h.owned and a.lease_blocker().begins_with("现金还差") and not a.lease_more(), "没钱不能多租")
	a.s.co.cash = 3000000
	var x: Dictionary = a.next_lease()
	check(not x.up and x.floor == 1 and x.rooms == 3 and x.rent == 6300 and x.deposit == 12600 and x.fit == 39600 and x.cost == 56700, "先租第 1 层剩下的 3 间：月租 +¥6,300，押金 ¥12,600，装修 ¥39,600，一共 ¥56,700")
	var worth: float = a.net_worth()
	var cash := int(a.s.co.cash)
	check(a.lease_more() and int(a.s.co.cash) == cash - 56700 and h.deposit == 42000 + 12600 and is_equal_approx(a.net_worth(), worth - 44100.0), "付了钱，押金算在净资产里")
	check(Sim.sellable(h) == 10 and h.rent == 21000 and not a.lease_more() and not a.start_lift() and not a.renovate() and a.buy_blocker(h) != "", "装修时原来的 10 间照常卖，免租，不能同时做别的工程")
	check("第 1 层剩下的部分" in a.progress_list()[-1].name, "进度里能看到")
	run(a, 5)
	check(h.rooms == 13 and h.rent == 27300 and h.build.is_empty() and h.open, "四周后变成 13 间，月租 ¥27,300，一直在营业")
	x = a.next_lease()
	check(not x.up and x.floor == 2 and x.rent == 6300, "再租第 2 层剩下的，每间的租金一样")
	h.policy.cleaners = 1
	a._sync_team(h)
	a.lease_more()
	h.build.days = 1
	h.build.free = 1
	a._build_day(h, int(a.s.day))
	check(h.rooms == 13 and h.build.short and h.open and h.rent == 33600 and "人手不够" in a.progress_list()[-1].name, "装好了但人手不够：不开放，酒店不停业，租金照付")
	h.policy.cleaners = 2
	a._build_day(h, int(a.s.day))
	check(h.rooms == 16 and h.floors == 2 and h.build.is_empty(), "招够人后开放，16 间")
	x = a.next_lease()
	check(x.up and x.floor == 3 and x.rooms == 8 and x.rent == 16800, "每层都租满了，才能租第 3 层整层 8 间")
	h.prepaid = 2
	h.policy.cleaners = 4
	h.policy.desk = 3
	a.lease_more()
	h.build.days = 1
	h.build.free = 1
	cash = int(a.s.co.cash)
	worth = a.net_worth()
	a._build_day(h, int(a.s.day))
	check(h.rooms == 24 and h.floors == 3 and h.rent == 50400 and int(a.s.co.cash) == cash - 33600 and is_equal_approx(a.net_worth(), worth), "第 3 层开放，24 间；预付过的两个月补上差价，净资产不变")
	check(a.lease_blocker().contains("先装电梯"), "第 4 层要先有电梯")
	check(a.start_lift(), "租来的楼也能装电梯")
	h.lift_days = 1
	a._build_day(h, int(a.s.day))
	x = a.next_lease()
	check(h.lift and h.rooms == 21 and x.floor == 4 and x.rooms == 7 and x.rent == 16800, "电梯每层占一间，占掉的地方也要付租金")
	for i in 2:
		h.policy.cleaners = 6
		a.lease_more()
		h.build.days = 1
		h.build.free = 1
		a._build_day(h, int(a.s.day))
	check(h.floors == 5 and h.rooms == 35 and a.next_lease().is_empty() and a.lease_blocker().contains("全部租下"), "租到第 5 层，35 间，没有能再租的了")
	check(is_equal_approx(a.base_price(h), h.rent * 300.0), "买楼按现在租的全部面积算价：¥%d" % a.base_price(h))
	h.owned = true
	check(a.next_lease().is_empty() and a.floor_blocker().contains("限高"), "买下来以后改成加盖")
	# 楼价和加盖
	var b = start(6, 0)
	var g: Dictionary = b.player()
	g.owned = true
	var before: float = b.building_value(g)
	b._finish_floor(g)
	check(g.rooms == 15 and g.added == 5 and b.building_value(g) > before, "自己加盖的房间算进楼价")
	# 免租期最多四个月，装修更久也要开始付
	var c = start(7, 11, 90000000)
	c.player().style = "grand"
	c.player().grade = 5
	x = c.next_lease()
	check(x.days == 240 and x.free == Sim.FREE_DAYS and x.rooms == 4, "顶奢装修 240 天，只免租 120 天")
	for lot in Sim.LOTS:  # 每栋楼都能一路租到头，不会卡住
		var m = start(8, int(lot.id), 90000000)
		var mh: Dictionary = m.player()
		mh.policy.cleaners = 30
		mh.policy.desk = 12
		mh.lift = true
		var steps := 0
		while not m.next_lease().is_empty() and steps < 30:
			if not m.lease_more():
				break
			mh.build.days = 1
			mh.build.free = 1
			m._build_day(mh, int(m.s.day))
			steps += 1
		check(m.next_lease().is_empty() and mh.floors == lot.max_floors and steps == int(lot.max_floors), "%s（%s地段，%s）能一路租到第 %d 层，%d 间" % [lot.area, Sim.lot_rank(lot), Sim.TIERS[mh.grade].name, mh.floors, mh.rooms])


## 客人到店没房：写明是超售还是没打扫出来；预测的误差范围要能盖住大多数日子
func _no_room() -> void:
	print("— 到店没房")
	var a = start(5, 0)
	var h: Dictionary = a.player()
	a.begin_day()
	h.policy.weekday = 90  # 便宜到天天订满
	h.policy.weekend = 90
	var most := {}
	for n in [0, 1]:
		h.policy.overbook = n
		var full := 0
		for i in 14:
			h.wk = a._blank_week()
			h.dirty = 0
			a._simulate_day()
			full = maxi(full, int(h.wk.nights + h.wk.walked + h.wk.noshow))
			a.s.event = {}
			a.s.queue = []
		most[n] = full
	check(most[0] == 10 and most[1] == 11, "10 间房，超售 0 间最多接 %d 个预订，超售 1 间最多接 %d 个" % [most[0], most[1]])
	# [订了几间协议客（都会来）, 昨晚住过几间, 保洁人数, 超售算几位, 一共几位没房, 说明里要有, 不能有]
	for x in [[11, 0, 2, 1, 1, "超售多接了 1 个预订", "没打扫出来"], [10, 10, 0, 0, 10, "已入住 0 间，10 间没打扫出来，没有空房。原因：10 间房没打扫出来：昨晚住过和没扫完的要打扫 10 间，0 名客房员工最多打扫 0 间，人手不够", "超售多接"], [11, 10, 0, 1, 11, "超售多接了 1 个预订，还有 10 间房没打扫出来", "都打扫好了"]]:
		h.wk = a._blank_week()
		h.dirty = x[1]
		h.occupied = x[1]
		h.fatigue = 0.0
		h.policy.cleaners = x[2]
		h.team.cleaners = h.team.cleaners.slice(0, x[2])
		a.s.event = {}
		a.s.queue = []
		a._hotel_day(h, int(a.s.day), 200, {"business": 0, "family": 0, "corp": x[0], "held": NOBODY}, a._rng(1, 1))
		var e: Dictionary = a.s.event
		check(int(h.wk.walked) == x[4] and int(h.wk.oversold) == x[3] and e.get("kind", "") == "walk" and x[5] in e.text and not x[6] in e.text, "%d 位没房，%s" % [h.wk.walked, e.get("text", "没有弹出来")])
	# 弹出“没有房了”时，说明里的入住数和主页一样，还没到的、没打扫的也写清楚
	var c = start(5, 0)
	var ch: Dictionary = c.player()
	var seen := 0
	var match_all := true
	var late_ones := 0
	for i in 120:
		ch.policy.overbook = 1
		ch.policy.weekday = 180
		ch.policy.weekend = 180
		c.s.co.cash = 900000
		c.begin_day()
		if c.s.event.get("kind", "") == "walk":
			seen += 1
			c.s.clock = float(c.s.event.t)
			var on: int = ch.board.filter(func(b): return c.room_state(b) == "on").size()
			var dirty: int = ch.board.filter(func(b): return c.room_state(b) == "dirty").size()
			var coming := 10 - on - dirty
			late_ones += 1 if coming > 0 else 0
			match_all = match_all and c.s.event.text.begins_with(Sim.full_text(on, coming, dirty, 0))
		c.s.event = {}
		c.s.queue = []
		c.end_day()
	check(seen > 10 and match_all, "弹出没房时（%d 次），%d 次有人还没到，说明里都写清楚了，入住数和主页一样" % [seen, late_ones])
	# [疲劳, 要打扫几间, 说明里要有, 不能有]，2 名客房员工最多打扫 26 间
	h.policy.cleaners = 2
	set_mood(a, h, 60.0)
	for x in [[100.0, 20, "人手够，但干得慢：客房员工太累（疲劳 100，慢 45%）", "人手不够"], [100.0, 30, "人手不够。干得也慢：客房员工太累", "人手够"], [0.0, 30, "人手不够", "干得"]]:
		h.wk = a._blank_week()
		h.fatigue = x[0]
		h.dirty = x[1]
		a.s.event = {}
		a.s.queue = []
		a._hotel_day(h, int(a.s.day), 200, {"business": 0, "family": 0, "corp": 10, "held": NOBODY}, a._rng(1, 1))
		var text: String = a.s.event.get("text", "没有弹出来")
		check(x[2] in text and not x[3] in text, text)
		check(int(h.wk.late) == 0 or "打扫" in h.wk.late_why or "干得慢" in h.wk.late_why, "没按时打扫好也写原因：%s" % h.wk.late_why)
	set_mood(a, h, 10.0)
	h.fatigue = 0.0
	h.dirty = 24
	a.s.event = {}
	a._hotel_day(h, int(a.s.day), 200, {"business": 0, "family": 0, "corp": 10, "held": NOBODY}, a._rng(1, 1))
	check("人手够，但干得慢：客房员工心情差（慢 25%）" in a.s.event.get("text", ""), "心情 10，打扫慢 25%%：%s" % a.s.event.get("text", ""))
	check([60.0, 45.0, 30.0, 0.0].map(func(m): return snappedf(Sim.sad_slow([{"mood": m}]), 0.001)) == [0.0, 0.075, 0.15, 0.3] and Sim.sad_slow([]) == 0.0, "心情越差打扫越慢：60 不慢，45 慢 7.5%，30 慢 15%，0 慢 30%")
	# 12 间房全住满，没有店长，2 名客房员工心情正常：14 点前都能扫完；老板不搭手，1 个人只能扫 8 间
	for x in [[2, 0], [1, 4]]:
		var small = start(5, 12)
		var hh: Dictionary = small.player()
		hh.policy.cleaners = x[0]
		small._sync_team(hh)
		set_mood(small, hh, 65.0)
		hh.wk = small._blank_week()
		hh.fatigue = 0.0
		hh.dirty = 12
		small._hotel_day(hh, int(small.s.day), 100, {"business": 0, "family": 0, "corp": 12, "held": NOBODY}, small._rng(1, 1))
		check(int(hh.wk.late) == x[1], "12 间房住满，%d 名客房员工，晚了 %d 间" % [x[0], hh.wk.late])
	# 店长不会裁到扫不完
	var boss = start(5, 12, 900000)
	var bh: Dictionary = boss.player()
	bh.mgr = {"name": "测试店长", "price": 0.2, "care": 0.2, "wage": 7000}
	bh.fatigue = 0.0
	check(int(bh.policy.cleaners) == 2, "12 间房带了 2 名客房员工")
	boss._manager_week(bh, {"occ": 0.75})
	check(int(bh.policy.cleaners) == 2, "员工不累，店长也不裁到扫不完")
	bh.policy.cleaners = 4
	boss._sync_team(bh)
	boss._manager_week(bh, {"occ": 0.75})
	check(int(bh.policy.cleaners) == 3, "多出来的人，店长还是会裁")
	var hit := 0
	var days := 0
	for lot in [0, 4]:
		a = start(5, lot, 900000)
		for i in 150:
			h = a.player()
			var day := int(a.s.day)
			var f: Dictionary = a.forecast(h, day, a.price_on(h, day))
			a.begin_day()
			a.end_day()
			while not a.s.event.is_empty():
				a.answer(Sim.default_choice(a.s.event) if a.s.event.kind in QUIET else 0)
			var last: Array = h.wk.days if not h.wk.days.is_empty() else h.report.week.days
			if int(last[-1].day) != day or not h.open:
				continue
			var occ := minf(1.0, float(last[-1].sold) / Sim.sellable(h))
			days += 1
			hit += 1 if occ >= f.low - 0.001 and occ <= f.high + 0.001 else 0
	check(days > 200 and hit > days * 0.8, "预测的误差范围盖住了 %d%% 的日子（%d 天）" % [100 * hit / maxi(1, days), days])


func _two_kinds() -> void:
	print("— 接手和空楼")
	var fees: Array = Sim.LOTS.map(func(l): return Sim.takeover_fee(l))
	check(fees[0] == 0 and fees[4] == 0 and [3, 7, 8, 10, 11].all(func(i): return fees[i] == 0), "破旧的店和空楼不要转让费")
	check([1, 2, 5, 6, 9].all(func(i): return fees[i] > 0), "装修过的店要转让费：%s" % ["，".join([1, 2, 5, 6, 9].map(func(i): return "%s ¥%s" % [Sim.LOTS[i].area, Sim.money(fees[i])]))])
	var a = Sim.new()
	a.new_game(5)
	var lot: Dictionary = Sim.LOTS[4]
	var left: int = a.cash_after_signing(lot)
	check(a.scout(lot) and not a.scout(lot) and a.cash_after_signing(lot) == left - Sim.INSPECT_COST, "签约前检查只收一次钱")
	check(not a.scout(Sim.LOTS[3]), "空楼没有旧设备，不用查")
	var wear: float = a.old_wear(lot)
	a.choose_lot(4, crew(a, 4, false))
	var h: Dictionary = a.player()
	check(absf(h.wear - wear) < 0.01 and int(h.known_wear) == int(round(wear)), "查到的老化程度和接手后一样（%d%%）" % h.known_wear)
	check(h.reviews.is_empty() and h.quotes.is_empty(), "停业过的店近 90 天没有旧评价")
	check(a.expand_blocker(3, {"desk": 1, "cleaners": 2}, {"sign": "", "style": ""}) == "先给酒店起个名字", "签约前必须起店名")
	check("装修风格" in a.expand_blocker(3, {"desk": 1, "cleaners": 2}, {"sign": "云栖小筑", "bare": true}), "空楼没选装修风格不能签约")
	var named = Sim.new()
	named.new_game(5)
	named.choose_lot(4, crew(named, 4, false), {"sign": "站前新居"})
	check(named.player().sign == "站前新居", "接手店也能换自己的店名")
	var b = Sim.new()
	b.new_game(5)
	b.choose_lot(0, crew(b, 0, false))
	var old_h: Dictionary = b.player()
	var avg: float = 0.0
	for x in old_h.reviews:
		avg += float(x[1]) / float(x[2])
	avg /= maxf(1.0, old_h.reviews.size())
	check(old_h.reviews.size() == Sim.OLD_REVIEWS[0] and avg < 3.0 and old_h.quotes.size() == old_h.reviews.size(), "破旧店旧评价少且大多低分：%d 条，平均 %.1f 分" % [old_h.reviews.size(), avg])
	check(old_h.reviews.all(func(x): return int(x[0]) > int(b.s.day) - 90 and int(x[0]) <= int(b.s.day)), "旧评价都在近 90 天内")
	var c = Sim.new()
	c.new_game(5)
	c.choose_lot(1, crew(c, 1, false))
	var dec_h: Dictionary = c.player()
	check(dec_h.reviews.size() == Sim.OLD_REVIEWS[1] and c.old_review_avg(Sim.LOTS[1]) > avg + 0.5, "装修过的店旧评价更多、分数更高：%d 条，平均 %.1f 分" % [dec_h.reviews.size(), c.old_review_avg(Sim.LOTS[1])])
	check(a.outlook(Sim.LOTS[0]).high < a.outlook(Sim.site(12, true), "hostel").high and a.outlook(Sim.LOTS[0]).low > 0.0, "破旧店估算赚得比廉价店少")
	var kept: Array = h.reviews
	var pull: float = a._utility(h, "family", 150.0, false)
	h.reviews = [[int(a.s.day), 100.0, 100]]
	check(a.rating_gap(h) == 0.0 and a._utility(h, "family", 150.0, false) == pull, "破旧店没有期待分，全是 1 分也不影响客人来不来")
	h.reviews = kept
	h.cond = 50.0
	a.s.co.cash = 9000000
	check(a.renovate(h) and h.style == Sim.LOTS[4].get("style", ""), "接手的店可以翻新，风格不变")
	h.reno = 1
	a._reno_day(h)
	check(h.renewed and a.renovate(h, "wood"), "接手的店也能换档次和风格")
	h.reno = 1
	a._reno_day(h)
	check(h.style == "wood" and int(h.grade) == 3 and h.sign == Sim.LOTS[4].name, "换成日式原木，店名不变")

	var g = _signed_empty(5)
	h = g.player()
	check(h.sign == "云栖小筑" and h.bare and int(h.reno) > 0 and h.reviews.is_empty() and h.wear == 0.0, "空楼用新店名，没有旧评价，设备全新")
	check(not g.open_hotel(h) and "完工" in g.open_blocker(h), "装修没完工不能开业")
	var asks: Array = g.open_checks(h).map(func(c): return c.text)
	check(asks == ["装修完工", "前台至少 %d 人" % Sim.min_desk(h), "客房员工至少 %d 人" % Sim.min_cleaners(h)], "装修期间就列出全部开业要求：%s" % "、".join(asks))
	var early = _signed_empty(5)
	var eh: Dictionary = early.player()
	eh.policy.desk = 0
	eh.policy.cleaners = 0
	eh.mgr = {}
	early._sync_team(eh)
	check("前台" in early.open_blocker(eh) and "客房员工" in early.open_blocker(eh) and "装修" in early.open_blocker(eh), "缺几样就写几样：%s" % early.open_blocker(eh))
	for i in Sim.min_desk(eh):
		early.hire("desk", eh)
	for i in Sim.min_cleaners(eh):
		early.hire("cleaners", eh)
	var who: Dictionary = early.candidates()[0]
	check(early.hire_manager(who, eh), "装修期间也能先请店长")
	while eh.bare:
		early.end_day()
		early.begin_day()
	check(early.staff("desk", eh) == 0 and float(eh.wages_due) == 0.0 and eh.mgr.is_empty() and early.open_blocker(eh) == "", "装修完，招好的人都算数，马上能开业；之前没有算工资")
	check(early.open_hotel(eh) and early.staff("desk", eh) == Sim.min_desk(eh) and early.staff("cleaners", eh) == Sim.min_cleaners(eh) and eh.mgr.name == who.name and eh.jobs.is_empty(), "开业当天，员工和店长一起到岗")
	early.end_day()
	if float(eh.wages_due) == 0.0:  # 正好碰上发薪日，已经发掉了，再看一天
		early.begin_day()
		early.end_day()
	check(absf(float(eh.wages_due) - Sim.wages_week(eh) / 7.0) < 0.01, "工资从开业那天开始算：¥%d" % int(eh.wages_due))
	check(g.warnings().any(func(x): return "免租期还剩 120 天" in x), "装修期间提醒免租期还剩几天，不说租金照付")
	var rent := 0.0
	for i in 17:
		run(g, 1)
		rent += h.report.week.rent
	check(not h.bare and h.style == "clean" and int(h.reno) == 0, "完工后换上选好的风格")
	check(h.open, "店长在完工后开了门")
	check(int(h.known_wear) == 0, "新装的热水设备不用查，直接显示是新的")
	check(rent == 0.0, "免租的四个月没有交租金")
	for i in 5:
		run(g, 1)
		rent += h.report.week.rent
	var due := int(g.s.day) - int(h.opened) - Sim.FREE_DAYS  # 周报里的租金按天算
	check(due > 25 and absf(rent - Sim.LOTS[3].rent / 30.0 * due) < 1.0, "免租期过后照常算租金（%d 天 ¥%s）" % [due, Sim.money(rent)])


## 一个区域开多家店，特殊地段的廉价店，破旧的店怎么卖
func _many_here() -> void:
	print("— 同一个区域开多家店")
	var a = start(5, 0, 9000000)
	var one: Dictionary = a.player()
	check(a.sell_blocker(one) != "" and a.goodwill_of(one) == 0.0, "破旧的店没人接：%s" % a.sell_blocker(one))
	var alone: float = a.draw_of(one)
	for i in 3:
		check(a.expand(0, crew(a, 0), {"style": "clean", "sign": "分店%d" % i}), "河坊街第 %d 家店" % (i + 2))
	check(a.place(one) == one.sign and a.place(a.player()) == "分店2", "同一个区域有几家时用店名区分")
	run(a, 20)
	check(a.mine().size() == 4 and a.mine().all(func(h): return h.open and h.hist[-1].occ > 0.3), "四家都开着，都有客人：%s" % "，".join(a.mine().map(func(h): return "%d%%" % (h.hist[-1].occ * 100))))
	check(a.draw_of(one) < alone * 0.75, "开得越多，每家分到的客人越少（%.2f → %.2f）" % [alone, a.draw_of(one)])
	check(not a.transfer(one), "没翻修过，转让不了")
	one.reno = 0
	a.renovate(one)
	run(a, 3)
	check(a.sell_blocker(one) == "" and a.transfer(one), "翻修后可以转让")
	check("没有第二家" in a.expand_blocker(0, crew(a, 0)), "转让的店只能接一次：%s" % a.expand_blocker(0, crew(a, 0)))

	check("半山" in Sim.style_blocker({"lot": 0}, "hostel") and Sim.style_blocker({"lot": 12}, "hostel") == "" and ["clean", "business", "designer", "grand"].all(func(k): return range(15).all(func(i): return Sim.style_blocker({"lot": i}, k) == "")), "廉价档只能开在特殊地段；简装到顶奢，任何地段都能装")
	check(not a.expand(0, crew(a, 0, false), {"style": "hostel", "sign": "测试"}) and not a.expand(12, crew(a, 12, false)), "风格不对或没选风格，不能签约")
	var boss = start(6, 0, 900000)
	check(boss.expand(12, crew(boss, 12, false), {"style": "hostel", "sign": "平安"}), "没有店长也能开廉价小店")
	var small: Dictionary = boss.player()
	run(boss, 4)
	check(boss.open_hotel(small) and boss.mine().all(func(h): return h.open), "廉价小店和自己管的店同时开着")
	check(boss.sell_blocker(small) == "", "廉价小店可以直接转让")
	boss.s.co.cash = 9000000
	check(Sim.lot_pull(small, "family") > 0.5 and boss.renovate(small, "clean"), "廉价小店可以升级成简装")
	run(boss, 6)
	check(small.style == "clean" and not Sim.cheap(small) and Sim.needs_manager(small) and Sim.lot_pull(small, "family") < 0.0 and Sim.fixed_week(small) > Sim.FIXED_WEEK, "升级后不再是廉价店：要店长，必须要住的客人不来了")
	check(boss.rival().is_empty() or not Sim.LOTS[boss.rival().lot].has("need"), "对手不会开在特殊地段")
	for g in 3:  # 启动资金就开得起，而且不亏
		var s = Sim.new()
		s.new_game(20 + g)
		s.choose_lot(12 + g, crew(s, 12, false), {"style": "hostel", "sign": "平安"})
		var left := int(s.s.co.cash)
		var total := 0.0
		for w in 60:
			Chain._care(s, s.player(), {})
			run(s, 1)
			if s.s.over != "":
				break
			total += s.player().hist[-1].profit if w >= 8 else 0.0
		check(left > 60000 and s.s.over == "" and total > 0.0, "%s：签约后剩 ¥%s，开满一年赚 ¥%s" % [Sim.LOTS[12 + g].area, Sim.money(left), Sim.money(total)])


## 推广涨人气，够格变网红店，停了会过气
func _fame() -> void:
	print("— 推广和网红店")
	var a = _photogenic(3, "designer")
	var h: Dictionary = a.player()
	check("先发笔记" in a.ad_blocker(h, "boost") and not a.advertise("boost"), "没发过笔记，不能买流量")
	var cash := int(a.s.co.cash)
	check(a.advertise("notes") and int(a.s.co.cash) == cash - int(Sim.ADS.notes.cost) and float(h.wk.promo) >= Sim.ADS.notes.cost, "推广扣一次钱，记在推广费里")
	check(not a.advertise("notes") and int(a.s.co.cash) == cash - int(Sim.ADS.notes.cost), "同一种推广做完才能再做")
	run(a, 1)
	check(float(h.fame) > 1.0 and a.ad_blocker(h, "boost") == "", "笔记发完，人气涨到 %.1f，可以买流量" % h.fame)
	var shabby = start(3, 0, 100000)
	check(Sim.ad_gain(shabby.player(), "blogger") > 5.0, "破旧的店照片修一修，推广也能涨人气")
	var fresh: float = Sim.ad_gain(h, "blogger")
	var cond: float = h.cond
	h.cond = 60.0
	check(is_equal_approx(Sim.ad_gain(h, "blogger"), fresh / 2.0), "房间旧了，推广效果减半")
	h.cond = cond

	# 三个条件缺一个都不行，保持四周才算
	var cap: float = a.cap_of(h)
	for miss in ["fame", "cond", ""]:
		h.fame_weeks = 0
		for i in 4:
			h.fame = 60.0 if miss == "fame" else 95.0
			h.cond = 75.0 if miss == "cond" else 98.0
			h.reviews = [[int(a.s.day), 48.0, 10]]
			h.reviews.append([int(a.s.day), 960.0, 200])
			if i == 3 and miss == "":
				check(not h.viral, "没满四周还不是网红店")
			a._fame_week(h)
		check(h.viral == (miss == ""), "缺“%s”时%s" % [miss, "不会红"] if miss != "" else "三条都做到并保持四周，成了网红店")
	check(is_equal_approx(a.cap_of(h), cap * Sim.VIRAL_CAP), "网红店的建议最高价 ¥%d → ¥%d" % [cap, a.cap_of(h)])
	var weeks := 0
	while h.viral and weeks < 30:
		run(a, 1)
		weeks += 1
	check(not h.viral and weeks >= 4 and weeks <= 12 and is_equal_approx(a.cap_of(h), cap), "不再推广，%d 周后过气，建议最高价回到 ¥%d" % [weeks, a.cap_of(h)])

	# 差地段走红，按“好”地段算；一流地段不变；过气变回来
	for id in [12, 0, 1]:
		var p := {"lot": id, "viral": false, "grade": 4, "bare": false, "style": "luxe"}
		var before := [Sim.place_of(p, "level"), Sim.place_of(p, "cap"), Sim.lot_pull(p, "business")]
		p.viral = true
		var after := [Sim.place_of(p, "level"), Sim.place_of(p, "cap"), Sim.lot_pull(p, "business")]
		var better: bool = after[0] > before[0] and after[1] > before[1] and after[2] > before[2]
		check(better if id != 1 else after == before, "%s走红：能卖的价 %.2f → %.2f" % [Sim.LOTS[id].area, before[0], after[0]])
	check(absf(Sim.good_place({"lot": 0}, "level") - 1.0267) < 0.001 and absf(Sim.good_place({"lot": 0}, "cap") - 370.0) < 0.1, "“好”地段的平均水平")

	# 同一局，只差有没有红：客人更多，差评更多，房间旧得更快
	var out := []
	for viral in [false, true]:
		var occ := 0.0
		var stars := 0.0
		var worn := 0.0
		var most := 0.0
		for sd in 6:
			for up in [1.0, 1.15]:
				var g = _photogenic(sd, "designer")
				var k: Dictionary = g.player()
				k.viral = viral
				k.policy.weekday = int(g.cap_of(k) / (Sim.VIRAL_CAP if viral else 1.0) * up)
				k.policy.weekend = k.policy.weekday
				for w in 12:
					k.fame = 80.0 if viral else 0.0
					run(g, 1)
					if up == 1.0:
						occ += k.hist[-1].op / 72.0
					else:
						most += k.hist[-1].occ / 72.0
				if up == 1.0:
					stars += g.rating(k) / 6.0
					worn += (98.0 - k.cond) / 6.0
		out.append([occ, most, stars, worn])
	check(out[1][0] > out[0][0] * 1.2, "按地段的建议最高价卖，红了以后每周多赚：¥%d → ¥%d" % [out[0][0], out[1][0]])
	check(out[1][1] > out[0][1] + 0.3, "比建议最高价再高 15%%，没红只有 %d%%，红了有 %d%%" % [out[0][1] * 100, out[1][1] * 100])
	check(out[1][2] < out[0][2] and out[1][3] > out[0][3] * 1.3, "代价：评分 %.2f → %.2f，房间多旧 %.1f → %.1f" % [out[0][2], out[1][2], out[0][3], out[1][3]])


## 低于简装的店推广：客人变多，但多半觉得上当，评分很快往下掉；简装以上不受影响
func _lure() -> void:
	print("— 低于简装的店推广")
	for x in [[0, "", "破旧"], [12, "hostel", "廉价"], [0, "clean", "简装"]]:
		var got := []
		for push in [false, true]:
			var sum := [0.0, 0.0, 0.0, 0.0]
			for sd in 8:
				var a = _photogenic(sd, x[1]) if x[1] != "" else start(sd, 0, 300000)
				var h: Dictionary = a.player()
				if x[1] != "":
					h.lot = x[0]
					h.grade = int(Sim.STYLES[x[1]].tier)
				h.policy.weekday = int(a.fair_price(h) * (1.2 if x[1] == "hostel" else 1.0))  # 廉价店本来就快满了，卖贵一点才看得出客人变多
				h.policy.weekend = h.policy.weekday
				run(a, 4)
				var before: float = a.rating(h)
				for w in 6:
					a.s.co.cash += 10000
					if push:
						for k in Sim.ADS:
							a.advertise(k)
					run(a, 1)
					if w in [1, 2]:  # 评分还没掉下来的那两周
						sum[0] += h.hist[-1].occ / 16.0
				sum[1] += (a.rating(h) - before) / 8.0
				sum[2] += a.rating(h) / 8.0
				sum[3] += h.fame / 8.0
			got.append(sum)
		var drop: float = got[0][2] - got[1][2]
		var text := "%s店推广：第二三周入住 %d%% → %d%%，六周后评分 %.2f → %.2f" % [x[2], got[0][0] * 100, got[1][0] * 100, got[0][2], got[1][2]]
		# 廉价店平时评分高，一掉分熟客就少了，入住不一定涨；破旧店本来分就低，入住会涨
		check((x[2] == "廉价" or got[1][0] > got[0][0] + 0.01) and drop > 0.8 if x[2] != "简装" else absf(drop) < 0.1, text)
	# 只算评价：多带来的客人八成一星，本来就会来的客人照常打分
	var g = start(1, 0, 300000)
	var h: Dictionary = g.player()
	h.cond = 98.0
	h.grade = 1
	h.style = "hostel"
	h.wear = 0.0
	var ones := []
	var rest := []
	var pull := []
	for fame in [0.0, 60.0]:
		h.fame = fame
		h.reviews = []
		var share: float = g.lure(h) / (1.0 + g.lure(h))
		pull.append(g._utility(h, "family", 100.0, false))
		var r := RandomNumberGenerator.new()
		r.seed = 5
		h.wk.complaints = {}
		g._reviews(h, int(g.s.day), int(g.fair_price(h)), {"business": 2000, "family": 2000}, 0, r)
		var tricked := int(h.wk.complaints.get("lure", 0))
		ones.append([tricked / 4000.0, share * 0.8])
		rest.append([(float(h.reviews[0][1]) - tricked) / (int(h.reviews[0][2]) - tricked), (int(h.reviews[0][2]) - tricked) / (4000.0 - tricked)])
	check(pull[1] > pull[0] + 0.2, "评分一样时，推广过的廉价店来的人更多")
	check(ones[0][0] == 0.0 and ones[1][1] > 0.2 and absf(ones[1][0] - ones[1][1]) < 0.03, "多带来的客人八成留一星：占全部客人 %.1f%%（应为 %.1f%%）" % [ones[1][0] * 100, ones[1][1] * 100])
	check(absf(rest[0][0] - rest[1][0]) < 0.1 and absf(rest[0][1] - rest[1][1]) < 0.03, "其他客人照常打分：平均 %.2f → %.2f，写评价的比例 %d%% → %d%%" % [rest[0][0], rest[1][0], rest[0][1] * 100, rest[1][1] * 100])


## 西湖边一家刚装修好、已经开业的店
func _photogenic(game_seed: int, style: String):
	var g = start(game_seed, 3, 3000000)
	var h: Dictionary = g.player()
	h.style = style
	h.grade = int(Sim.STYLES[style].tier)
	h.cond = 98.0
	h.wear = 0.0
	midday(g)
	return g


## 开着一家店，再签下西湖边的空楼并开始装修
func _signed_empty(game_seed: int):
	var g = start(game_seed, 0)
	g.s.hotels = g.mine()  # 让对手搬走，免得正好占着这栋
	run(g, 2)
	g.s.co.cash = 9000000
	midday(g)
	var total := float(g.s.co.cash)
	var people := crew(g, 3)
	var cost: int = g.signing_cost(Sim.LOTS[3], people) + g.fit_out_cost(Sim.LOTS[3], "clean")
	check(g.expand(3, people, {"style": "clean", "sign": "云栖小筑"}) and absf(total - g.s.co.cash - cost) < 0.01, "白天签空楼，只扣签约费和装修费，当天没到账的收入还在")
	return g


func _manager_tiers() -> void:
	print("— 店长分档")
	for pair in [[0, 0], [8, 0], [9, 1], [18, 1], [19, 2], [32, 2], [33, 3], [50, 3], [51, 4], [72, 4], [73, 5], [94, 5], [95, 6], [116, 6]]:
		check(Sim.managers_needed(int(pair[0])) == int(pair[1]), "%d 人需要 %d 位店长" % [int(pair[0]), int(pair[1])])
	var a = start(5, 0, 900000)
	run(a, 13)  # 大楼要有经营记录才租得到
	a.s.co.cash = 900000
	check(a.expand(6, {"desk": 1, "cleaners": 3, "kiosk": true}) and a.open_hotel(), "3+4=7 人，两家店都不用店长")
	check(a.expand(1, {"desk": 1, "cleaners": 1, "kiosk": true}) and a.open_hotel() and a.chaos_text() == "", "9 人只超出一点，没有店长也能开门，暂时没影响")
	_chaos(a)
	check(a.hire_manager(a.candidates()[0]) and not a.hire_manager(a.candidates()[1]), "可以请一位店长，不能请两位")
	run(a, 12)
	var three: Dictionary = a.mine()[2]
	check(three.open and not three.mgr.is_empty() and a.chaos(three).is_empty(), "店长到岗，这家店不乱")
	check(a.candidates().size() == 3 and not a.candidates().any(func(x): return x.name == three.mgr.name), "已经请来的店长不会再来应聘")
	a.fire_manager(three)
	check(three.open, "辞退店长后，第三家照常营业")


## 三档混乱和超过 100% 的惩罚。a 有三家店、9 名员工、没有店长
func _chaos(a) -> void:
	var h: Dictionary = a.mine()[2]
	var keep: Dictionary = a.s.duplicate(true)
	traits(a)
	var calm: float = a.mood_target(h)
	for x in [[9, "", 0], [10, "管理不足", 6], [12, "管理混乱", 12], [16, "严重失控", 24]]:
		a.mine()[0].policy.cleaners += int(x[0]) - a.total_staff()
		traits(a)
		var t: String = a.chaos_text()
		check(t.begins_with(x[1]) and (x[1] == "" or ("经营" in t and "店长" in t and not "%" in t)) and absf(calm - a.mood_target(h) - x[2]) < 0.01, "%d 人没有店长：%s" % [x[0], t if t != "" else "没影响"])
	check(Sim.chaos_risk(a.chaos_level()) == 0.0 and not "罚款" in a.chaos_text(), "刚好 100% 还不会出事")
	a.mine()[0].policy.cleaners += 8
	check(a.chaos_level() == 2.0 and is_equal_approx(Sim.chaos_risk(2.0), 0.7) and "罚款" in a.chaos_text(), "超过 100% 后，每周都可能出事")
	var cash: int = int(a.s.co.cash)
	var day := 6
	while a.mine().all(func(o): return o.open) and day < 200:
		a._chaos_week(day)
		day += 7
	var hit: Dictionary = a.mine().filter(func(o): return not o.open)[0]
	a.s.day = day - 7
	check(cash - int(a.s.co.cash) == Sim.CHAOS_FINE * int(hit.rooms) and "整顿" in a.open_blocker(hit) and not a.open_hotel(hit), "出事后罚款 ¥%d、停业整顿：%s" % [cash - int(a.s.co.cash), a.open_blocker(hit)])
	a.s.day = int(hit.shut)
	check(a.open_hotel(hit), "整顿完可以重新开业")
	check(Sim.managers_cover(4) == 72 and Sim.managers_cover(5) == 94 and Sim.managers_cover(1) == 18, "几位店长管得过来多少人，和分档一致")
	a.s = keep


func _managers() -> void:
	print("— 店长")
	var a = start(6, 0, 900000)
	check(var_to_str(a.candidates()) == var_to_str(a.candidates()) and a.candidates().size() == 3, "同一周来应聘的店长不会变")
	var pay := {"good": [], "bad": []}
	for level in pay:
		for sd in 12:
			var g = start(sd, 2, 900000)
			run(g, 13)  # 大楼要有经营记录才租得到
			g.expand(6, {"desk": 1, "cleaners": 3, "kiosk": true, "mgr": {"name": "测试", "price": 1.0 if level == "good" else 0.2, "care": 1.0 if level == "good" else 0.2, "wage": 8000}})
			g.s.hotels[-1].policy.weekday = 420
			g.s.hotels[-1].policy.weekend = 420
			run(g, 40)
			var t := 0.0
			for rec in g.mine()[1].hist:
				t += rec.profit
			pay[level].append(t / 26.0)
	var good: float = pay.good.reduce(func(x, y): return x + y) / 12.0
	var bad: float = pay.bad.reduce(func(x, y): return x + y) / 12.0
	check(good > bad + 300.0, "好店长每周多赚：¥%d 比 ¥%d" % [good, bad])
	var h: Dictionary = a.player()
	a.hire_manager(a.candidates()[0])
	run(a, 1)
	h.wear = 100.0
	h.policy.auto = false
	h.policy.weekday = 199
	var seen := false
	for i in 40:
		a.begin_day()
		seen = seen or not a.s.event.is_empty() and a.s.event.kind == "boiler"
		a.s.event = {}
		a.end_day()
	check(not seen and h.wear < 60.0, "有店长的店，热水坏了店长自己处理")
	check(int(h.policy.weekday) == 199, "关掉“店长定价”以后，房价听玩家的")


func _landlords() -> void:
	print("— 房东")
	var kinds := {}
	var moves := {"up": 0, "down": 0}
	for sd in 100:
		var g = start(sd, 0, 500000)
		var h: Dictionary = g.player()
		var e: Dictionary = g._lease_offer(h, 319)
		kinds[e.kind] = int(kinds.get(e.kind, 0)) + 1
		moves["up" if e.kind in ["lease", "stay"] else "down"] += 1
		if e.kind == "lease" and (e.rent < h.rent * 1.04 or e.rent > h.rent * 1.11):
			kinds.wrong = e.rent
	check(kinds.size() == 4 and not kinds.has("wrong") and absi(moves.up - moves.down) < 35, "续租事件四种都有，涨和降差不多：%s" % kinds)
	# 续租时一半机会碰到事件，另一半按原价
	var seen := 0
	var same := 0
	for sd in 100:
		var g = start(sd, 0, 500000)
		var h: Dictionary = g.player()
		g.s.event = {}
		g._landlord_day(h, int(h.lease_end) - Sim.LEASE_NOTICE)
		if g.s.event.is_empty():
			same += 1 if h.rent == Sim.LOTS[0].rent and int(h.lease_end) == Sim.LEASE_DAYS * 2 else 1000
		else:
			seen += 1
	check(seen > 35 and same > 35 and seen + same == 100, "续租 100 次：%d 次碰到房租事件，%d 次按原价续" % [seen, same])
	# 降租和预付
	var f = start(4, 0, 500000)
	run(f, 5)
	midday(f)
	var fh: Dictionary = f.player()
	var cut := {0: 0, 1: 0}
	for ask in [0, 1]:
		for d in 60:
			fh.rent = 15000
			fh.tough = false
			f.s.event = {"kind": "soft", "hotel": 0, "day": d, "t": 0.4, "title": "", "text": "", "options": ["", "", ""]}
			f.answer(ask)
			if fh.rent < 15000:
				cut[ask] += 1
			elif fh.tough != (ask == 1):
				cut[ask] = -1000
	check(cut[0] > cut[1] and cut[1] > 10, "提降 5%% 成 %d/60，拿搬走逼降 10%% 成 %d/60，谈崩房东会记仇" % [cut[0], cut[1]])
	fh.rent = 15000
	f.s.event = {"kind": "prepay", "hotel": 0, "day": int(f.s.day), "t": 0.4, "rent": 13800, "title": "", "text": "", "options": ["", ""], "need": [82800, 0]}
	var purse := int(f.s.co.cash)
	var worth: float = f.net_worth()
	f.answer(0)
	check(int(f.s.co.cash) == purse - 82800 and fh.rent == 13800 and int(fh.prepaid) == 6 and absf(f.net_worth() - worth) < 1.0, "预付半年 ¥82,800，月租降到 ¥13,800，净资产不变")
	for i in 31:
		f.begin_day()
		f.s.event = {}
		f.end_day()
	check(int(fh.prepaid) == 5, "预付的月份到日子不再扣房租")

	var b = start(4, 0, 500000)
	run(b, 5)
	midday(b)
	var h: Dictionary = b.player()
	var end := int(h.lease_end)
	var offer: Dictionary = {"kind": "lease", "hotel": 0, "day": int(b.s.day), "t": 0.4, "up": 0.05, "rent": 15800, "lock": 16100, "title": "", "text": "", "options": ["", "", ""], "need": [0, 16100, 0]}
	b.s.event = offer.duplicate()
	var cash := int(b.s.co.cash)
	b.answer(1)
	check(h.rent == 16100 and h.deposit == 30000 + 16100 and int(b.s.co.cash) == cash - 16100 and int(h.lease_end) == end + 3 * Sim.LEASE_DAYS, "签三年：租金锁定，多交一个月押金")
	var luck := {"up": 0, "down": 0}
	for d in 40:
		h.rent = 15000
		offer.day = d
		b.s.event = offer.duplicate()
		b.answer(0)
		luck["down" if h.rent < 15800 else "up"] += 1
	offer.options.append("")
	b.s.event = offer.duplicate()
	b.answer(3)
	check(int(h.leave) == int(offer.day) + Sim.LEAVE_DAYS, "涨房租时也可以选搬走")
	h.leave = -1
	check(luck.up > 5 and luck.down > 5, "讲价有成有败：成 %d 次，败 %d 次" % [luck.down, luck.up])
	b.s.event = {"kind": "sale", "hotel": 0, "day": int(b.s.day), "t": 0.4, "title": "", "text": "", "options": ["", ""]}
	b.answer(0)
	check(not h.owned and h.tough, "钱不够买楼，就换了房东")
	h.tough = false
	b.s.co.cash = 5000000
	for i in 13:
		b.s.history.append({"op": 60000.0, "profit": 60000.0})
	var market: float = b.building_value(h)
	b.s.event = {"kind": "sale", "hotel": 0, "day": int(b.s.day), "t": 0.4, "title": "", "text": "", "options": ["", ""]}
	b.answer(0)
	check(h.owned and absf(b.debt() - market * 0.95 * 0.7) < 2.0, "优先购买便宜 5%，贷款七成")

	var c = start(9, 0, 900000)
	run(c, 6)
	c.expand(1, crew(c, 1))
	run(c, 2)
	midday(c)
	var first: Dictionary = c.mine()[0]
	c.s.event = {"kind": "stay", "hotel": int(first.id), "day": int(c.s.day), "t": 0.4, "rent": 17000, "title": "", "text": "", "options": ["", ""], "skip": 0}
	c.answer(1)
	check(int(first.leave) > int(c.s.day) and c.warnings().any(func(x): return "要交楼" in x), "不续租：有 %d 天搬走，会提醒" % (int(first.leave) - int(c.s.day)))
	run(c, 10)
	check(c.mine().size() == 1 and int(c.player().lot) == 1 and c.s.over == "", "到期搬走，另一家继续开")
	var last = start(9, 0, 100000)
	run(last, 2)
	last.player().leave = int(last.s.day) + 5
	run(last, 3)
	check(last.s.over == "closed" and last.s.final_worth > 0, "唯一的店交还后，这一局结束：%s" % last.s.over_text)


func _channels() -> void:
	print("— 渠道")
	var r := {}
	for mode in ["normal", "less", "more", "member"]:
		var occ := 0.0
		var fee := 0.0
		var direct := 0.0
		for sd in 8:
			var g = start(sd, 1, 500000)
			g.player().policy.ota = {"less": 0, "more": 2}.get(mode, 1)
			g.player().policy.member = 2 if mode == "member" else 0
			run(g, 40)
			for rec in g.player().hist:
				occ += rec.occ / 26.0 / 8.0
			direct += g.player().direct / 8.0
			fee += g.player().report.week.commission / maxf(1.0, g.player().report.week.revenue) / 8.0
		r[mode] = [occ, fee, direct]
	check(r.less[0] < r.normal[0] and r.normal[0] < r.more[0], "平台曝光越多客人越多：%d%% / %d%% / %d%%" % [r.less[0] * 100, r.normal[0] * 100, r.more[0] * 100])
	check(r.less[1] < 0.11 and r.more[1] > 0.17, "佣金跟着变：%d%% 到 %d%%" % [r.less[1] * 100, r.more[1] * 100])
	check(r.member[2] > 0.25 and r.member[1] < 0.12, "做会员 40 周后，%d%% 的散客直接订房，佣金只占 %.1f%%" % [r.member[2] * 100, r.member[1] * 100])

	var a = start(12, 2, 500000)
	run(a, 6)
	while int(a.s.day) % 7 != 0:
		midday(a)
	midday(a)
	var h: Dictionary = a.player()
	h.corp = []
	a.s.event = {"kind": "corp", "hotel": 0, "day": int(a.s.day), "t": 0.4, "rooms": 3, "price": 220, "weeks": 13, "who": "一家设计院", "title": "", "text": "", "options": ["", "", ""]}
	a.answer(0)
	check(h.corp.size() == 1 and a.corp_rooms(h, 7) == 3 and a.corp_rooms(h, 4) == 0, "协议客户只住周一到周四")
	h.receivables = []
	var week0: float = h.wk.corp
	midday(a)
	check(int(h.wk.corp - week0) == 3, "当晚协议客户住了 3 间")
	check(h.receivables.size() == 1 and float(h.receivables[0][1]) >= 660.0, "协议房费 30 天后到账，不抽佣金（挂账 ¥%d）" % h.receivables[0][1])
	run(a, 14)
	check(h.corp.is_empty() or int(h.corp[0].until) > int(a.s.day), "协议到期后自动结束")
	var offers := 0
	for sd in 20:
		var g = start(sd, 2, 500000)
		for i in 52:
			var res: String = g.advance()
			while res == "event":
				if g.s.event.kind == "corp":
					offers += 1
				res = g.resolve(Sim.default_choice(g.s.event) if g.s.event.kind in QUIET else 0)
	check(offers >= 40 and offers <= 200, "一家店一年大约有 %.1f 家公司来谈" % (offers / 20.0))


func _renovation() -> void:
	print("— 装修档次和风格")
	var seen := {}
	for style in Sim.STYLES:
		var x: Dictionary = Sim.STYLES[style]
		var tier: Dictionary = Sim.TIERS[x.tier]
		seen[x.tier] = int(seen.get(x.tier, 0)) + 1
		var a = start(2, 12 if style == "hostel" else 8, 900000 + 20000000)
		run(a, 4)
		var h: Dictionary = a.player()
		if int(x.tier) == 6:
			check(Sim.style_blocker(h, style) != "" and not a.renovate(h, style), "%s：拱宸桥不能改度假村" % x.name)
			a = start(2, 3, 900000 + 20000000)
			run(a, 4)
			h = a.player()
		var fair: float = a.fair_price(h)
		var cap: float = a.cap_of(h)
		var cash := int(a.s.co.cash)
		var cost: int = a.renovation_cost(h, style)
		check(cost == int(tier.unit) * int(tier.area) * int(h.rooms) + Sim.lobby_cost(h, style) and Sim.lobby_cost(h, style) > 0, "%s（%s）：客房 ¥%s 加大堂 ¥%s" % [x.name, tier.name, Sim.money(Sim.rooms_cost(h, style)), Sim.money(Sim.lobby_cost(h, style))])
		check(a.renovate(h, style) and int(a.s.co.cash) == cash - cost and not a.renovate(h), "按总价扣钱，施工中不能再开工")
		run(a, int(tier.days) / 7 - 1)
		check(Sim.sellable(h) == int(h.rooms) / 2 and int(h.grade) == 0, "快完工时还在施工，一半房间停售")
		run(a, 2)
		check(int(h.grade) == int(x.tier) and h.cond > tier.cond - 2.0 and h.style == style, "完工：房间状态 %d" % h.cond)
		check(a.fair_price(h) > fair * tier.price and is_equal_approx(a.cap_of(h), cap * tier.price), "合理价 ¥%d → ¥%d，上限 ¥%d → ¥%d" % [fair, a.fair_price(h), cap, a.cap_of(h)])
	for i in range(1, Sim.TIERS.size()):
		var kin: Array = Sim.STYLES.keys().filter(func(k): return int(Sim.STYLES[k].tier) == i)
		var same := {}
		for k in kin:
			var b = start(2, 3, 20900000)
			var bh: Dictionary = b.player()
			bh.merge({"style": k, "grade": i, "cond": 90.0}, true)
			same[[b.renovation_cost(bh, k), Sim.reno_days(k), b.fair_price(bh), b.cap_of(bh), b._utility(bh, "business", 300.0, false), b._utility(bh, "family", 300.0, false), Sim.photo_power(bh)]] = 1
		check(same.size() == 1, "%s的 %d 种风格，造价、工期、房价、吸引力和推广效果都一样" % [Sim.TIERS[i].name, kin.size()])
	check(seen.size() == 6 and seen[1] == 1 and range(2, 7).all(func(i): return seen[i] >= 2), "六档，廉价只有招待所一种，其他都有两种以上的风格")
	for i in [3, 4, 5]:
		for k in ["price", "pull", "days", "points"]:
			check(Sim.TIERS[i][k] > Sim.TIERS[i - 1][k], "%s的 %s 比低一档高" % [Sim.TIERS[i].name, k])
	check(Sim.TIERS[0].points < Sim.TIERS[1].points and Sim.TIERS[1].points < Sim.TIERS[2].points and Sim.TIERS[1].cond < Sim.TIERS[2].cond, "廉价在破旧和简装之间")
	var lot8: Dictionary = {"rooms": 20, "lot": 8}
	check(Sim.new().renovation_cost(lot8, "hostel") * 4 == Sim.new().renovation_cost(lot8, "clean"), "廉价的装修费是最便宜简装的四分之一")
	# 不能降档：每一档都只能装同档或更高档
	var c = start(2, 12, 30000000)
	var h2: Dictionary = c.player()
	for now in 6:
		h2.grade = now
		check(Sim.STYLES.keys().all(func(k): return int(Sim.STYLES[k].tier) == 6 or (Sim.style_blocker(h2, k) == "") == (int(Sim.STYLES[k].tier) >= now)), "现在是%s：低一档的都不能装，同档和更高档可以" % Sim.TIERS[now].name)
	check(int(Sim.STYLES.nordic.tier) == 3 and Sim.LOTS.all(func(x): return not x.has("style") or int(Sim.STYLES[x.style].tier) == 2), "北欧简约是中档；要转让的店还是破旧或简装")
	h2.grade = 3
	var had := int(c.s.co.cash)
	check(not c.renovate(h2, "hostel") and not c.renovate(h2, "clean") and int(c.s.co.cash) == had and "中档" in Sim.style_blocker(h2, "clean") and c.renovate(h2, "wood"), "中档不能装回廉价或简装，不扣钱；同档换风格可以")
	var b = start(2, 1, 900000)
	var h1: Dictionary = b.player()
	var at := func(tier: int) -> float:
		h1.grade = tier
		h1.style = {0: "", 1: "hostel", 2: "clean", 3: "business", 4: "luxe", 5: "grand"}[tier]
		return b._utility(h1, "business", 330.0, false) + b._utility(h1, "family", 330.0, false)
	for i in range(2, 6):
		check(at.call(i) > at.call(i - 1), "同样卖 ¥330，%s比低一档更吸引客人" % Sim.TIERS[i].name)


## 评星：条件、花钱、检查、复核、到期
func _stars() -> void:
	print("— 评星")
	var a = start(3, 11, 90000000)
	var h: Dictionary = a.player()
	h.policy.desk = Sim.min_desk(h)
	h.policy.cleaners = Sim.min_cleaners(h) + 2
	h.grade = 5
	h.style = "grand"
	h.cond = 100.0
	a.set_pay(3)
	for k in ["meal", "dorm", "leave", "party"]:
		a.toggle_perk(k)
	h.mgr = {"name": "测试店长", "price": 1.0, "care": 1.0, "wage": 8000}  # 11 名员工按分档需要 1 位店长
	h.policy.auto = false
	a.open_hotel()
	check(a.star_blocker(h, 3).contains("满一年") and not a.apply_star(3), "没满一年不能申请")
	for w in 53:  # 客房人数交给店长。每周硬加人，店长又会裁掉，来回换人心情会差
		h.policy.weekday = int(a.fair_price(h) * 0.95)
		h.policy.weekend = h.policy.weekday
		h.wear = minf(h.wear, 20.0)
		run(a, 1)
	var need: Array = [30, 40, 50].map(func(n): return a.star_checks(h, [30, 40, 50].find(n) + 3)[1].text)
	check(need == ["至少 30 间房", "至少 40 间房", "至少 50 间房"], "三、四、五星分别要 30、40、50 间房")
	check(a.star_blocker(h, 5) == "", "经营好的顶奢大店能申请五星（设施 %d 分，服务 %d%%）%s" % [a.facility_score(h), a.service_score(h), a.star_blocker(h, 5)])
	var fair: float = a.fair_price(h)
	var cash := int(a.s.co.cash)
	check(a.apply_star(5) and int(a.s.co.cash) == cash - 200000 and not a.apply_star(4), "花 ¥200,000 申请，评审中不能再申请")
	run(a, 5)
	check(int(h.star) == 5 and a.fair_price(h) > fair * 1.05, "评上五星，合理价 ¥%d → ¥%d" % [fair, a.fair_price(h)])
	check(a.star_blocker(h, 4) != "", "已经五星，不用再申请四星")
	var occ: Array = []
	var was: Dictionary = h.policy.duplicate()
	h.policy.weekday = int(a.fair_price(h) * 1.4)  # 定高一点，免得每天都满房，看不出差别
	h.policy.weekend = h.policy.weekday
	for n in [0, 3, 4, 5]:
		h.star = n
		var sum := 0.0
		for d in 28:
			sum += a.forecast(h, int(a.s.day) + d).occ / 28.0
		occ.append(sum)
	check(occ[0] * 1.03 < occ[1] and occ[1] * 1.03 < occ[2] and occ[2] * 1.03 < occ[3], "房价不变，星级越高客人越多：想来的占房间数 %d%% → %d%% → %d%% → %d%%" % occ.map(func(x): return int(x * 100)))
	h.policy = was
	h.star_day = int(a.s.day) - 364 + 2
	set_mood(a, h, 95.0)
	h.reviews = [[int(a.s.day) - 1, 480.0, 100]]
	run(a, 1)
	check(int(h.star) == 5, "年度复核达标，保住五星（设施 %d，服务 %d%%，%s）" % [a.facility_score(h), a.service_score(h), a.star_missing(h, 5)])
	h.star_day = int(a.s.day) - 364 + 2
	h.cond = 55.0
	run(a, 1)
	check(int(h.star) == 0, "房间旧了，设施分不够，复核时摘星")
	h.cond = 100.0
	h.star = 4
	h.star_day = int(a.s.day) - Sim.STAR_VALID + 2
	check(a.star_blocker(h, 4) == "", "快到期可以重新申请")
	run(a, 1)
	check(int(h.star) == 0, "三年到期没申请，星级没了")
	a.apply_star(5)
	h.cond = 50.0
	run(a, 5)
	check(int(h.star) == 0 and not a.has_job("star", h), "检查当天没达标，评不上")
	var small = start(2, 1, 900000)
	small.s.day = 400
	check(small.star_missing(small.player(), 3).contains("30 间"), "10 间房的小店评不了三星")


## 员工心情：工资和福利影响心情，心情影响评分、辞职和投诉
func _mood() -> void:
	print("— 员工心情")
	var end := {}
	for kind in ["bad", "mid", "good"]:
		var mood := 0.0
		var stars := 0.0
		var quits := 0
		var gripes := 0
		for sd in 12:
			var a = start(sd, 1, 900000)
			var h: Dictionary = a.player()
			a.set_pay({"bad": 0, "mid": 1, "good": 3}[kind])
			if kind == "good":
				a.toggle_perk("meal")
				a.toggle_perk("dorm")
			for w in 52:
				h.wear = minf(h.wear, 20.0)
				h.fatigue = 75.0 if kind == "bad" else minf(h.fatigue, 40.0)
				h.policy.cleaners = 2
				h.policy.desk = 1
				h.bond_day = 99999  # 这里只看工资和福利，不要员工关系
				a.open_hotel()
				var res: String = a.advance()
				while res == "event":
					quits += 1 if a.s.event.kind == "leave" else 0
					gripes += 1 if a.s.event.kind in ["dirty", "rude"] else 0
					res = a.resolve(1 if a.s.event.kind in ["leave", "dirty", "rude"] else (Sim.default_choice(a.s.event) if a.s.event.kind in QUIET else 0))
			mood += h.mood / 12.0
			stars += a.rating(h) / 12.0
		end[kind] = [mood, stars, quits, gripes]
		print("  %s：心情 %d，评分 %.2f，12 局一年里提出辞职 %d 次，投诉 %d 次" % [kind, mood, stars, quits, gripes])
	check(end.bad[0] < end.mid[0] - 10.0 and end.good[0] > end.mid[0] + 10.0, "工资福利好，心情就好；又累又少给钱，心情很差")
	check(end.good[1] > end.bad[1] + 0.2, "心情反映到评分上")
	check(end.bad[2] > end.mid[2] * 2 and end.bad[3] > 5 and end.good[3] == 0, "心情差才有投诉，辞职也更多")
	check(end.mid[2] >= 2 and end.mid[2] <= 16, "心情一般时一年约两成人辞职（3 个人 × 12 局，应在 7 次左右）")
	var b = start(2, 1, 900000)
	var h: Dictionary = b.player()
	var week: float = Sim.wages_week(h)
	b.set_pay(2)
	check(is_equal_approx(Sim.wages_week(h), week * 1.1), "工资高 10%，人工就多 10%")
	b.toggle_perk("meal")
	var people := int(h.policy.desk) + int(h.policy.cleaners) + int(h.tech)
	check(is_equal_approx(Sim.wages_week(h), week * 1.1 + people * 440 * 12.0 / 52.0), "员工餐按人头算钱")
	b.toggle_perk("meal")
	check(h.perks.is_empty(), "福利可以取消")
	var mood := float(h.mood)
	b.fire("cleaners")
	check(h.mood < mood, "辞退人，其他人心情变差")
	h.policy.desk = 1
	h.open = true
	b.s.event = {}
	b._answer_mood(h, {"kind": "leave", "role": "desk", "day": 1}, 1)
	check(int(h.policy.desk) == 0 and b.s.event.kind == "short" and "前台" in b.s.event.text, "唯一的前台走了，要马上补人或停业")
	b.resolve(0)
	check(int(h.policy.desk) == 1 and h.open, "加急补的是前台")


## 拖欠工资：只拖一期，心情大降，有几率劳动仲裁，补发后恢复
func _wage_delay() -> void:
	print("— 拖欠工资")
	# 种子 7：拖欠后员工申请了劳动仲裁
	var a = start(7, 1, 900000)
	var h: Dictionary = a.player()
	run(a, 1)
	check(h.wages_due > 0.0 and a.set_wage_delay(true) and h.withhold_pay, "发薪前可以决定拖欠本期工资")
	check(a.set_wage_delay(false) and not h.withhold_pay, "发薪前可以撤销拖欠")
	a.set_wage_delay(true)
	traits(a, {"sue": 1})
	var due := float(h.wages_due)
	var mood0: float = h.mood
	for i in 8:
		if int(h.wage_delays) > 0 and str(a.s.event.get("kind", "")) == "arbitration":
			break
		var res: String = a.advance()
		while res == "event" and str(a.s.event.get("kind", "")) != "arbitration":
			res = a.resolve(Sim.default_choice(a.s.event) if a.s.event.kind in QUIET else 0)
		if str(a.s.event.get("kind", "")) == "arbitration":
			break
	check(int(h.wage_delays) == 1 and h.arrears and not h.withhold_pay, "到发薪日不扣款，记一次拖欠")
	check(h.wages_due >= due - 0.01, "欠薪留在账上：¥%s" % Sim.money(h.wages_due))
	check(h.mood <= mood0 - 24.0, "拖欠一次心情大降：%.0f → %.0f" % [mood0, h.mood])
	check(a.s.event.get("kind", "") == "arbitration" and a.s.event.get("due", 0) > 0, "员工可以申请劳动仲裁")
	var target_owed: float = a.mood_target(h)
	h.arrears = false
	check(absf(a.mood_target(h) - target_owed - 12.0) < 0.01, "欠薪没结清前，心情恢复目标低 12")
	h.arrears = true
	if not a.s.event.is_empty():
		var before: int = int(a.s.co.cash)
		var owed := float(a.s.event.due)
		var mood_before_pay: float = h.mood
		a.answer(0)
		check(h.wages_due == 0.0 and not h.arrears, "和解后欠薪结清")
		check(before - int(a.s.co.cash) == int(round(owed * (1.0 + Sim.ARBITRATION_COMP))), "和解补发欠薪并多付 25% 补偿")
		check(is_equal_approx(h.mood, mood_before_pay), "补发欠薪不会让心情瞬间回满")
		a._mood_day(h, int(a.s.day))
		check(h.mood > mood_before_pay and h.mood < mood0, "补发后心情一天天慢慢回到原本水平")
	# 种子 5：没被申请仲裁，下个发薪日恢复正常并补发
	var c = start(5, 1, 900000)
	var hc: Dictionary = c.player()
	run(c, 1)
	traits(c, {"sue": -1})
	c.set_wage_delay(true)
	for i in 8:
		if int(hc.wage_delays) > 0:
			break
		c.advance()
		if not c.s.event.is_empty():
			while not c.s.event.is_empty():
				c.answer(Sim.default_choice(c.s.event) if c.s.event.kind in QUIET else 0)
	check(int(hc.wage_delays) == 1 and hc.arrears, "这局拖欠没有被仲裁")
	run(c, 2)
	check(not hc.arrears and hc.wages_due < due, "下个发薪日恢复正常，欠薪补掉、不再算欠薪状态")
	# 前三次看性格，第四次一定被仲裁，应诉必败
	hc.wage_delays = 2
	check(c.arbitration_chance(hc) < 0.1, "员工都怕麻烦，第三次拖欠也只有 %d%% 概率被仲裁" % int(c.arbitration_chance(hc) * 100))
	hc.wage_delays = 3
	check(c.arbitration_chance(hc) == 1.0, "第四次拖欠一定被仲裁")
	hc.wages_due = 10000.0
	c.set_wage_delay(true, hc)
	c.s.event = {}
	c._payroll(hc, int(c.s.day))
	check(c.s.event.get("kind", "") == "arbitration" and c.s.event.again and "必败" in c.s.event.options[1], "第四次拖欠，发薪日当天就被申请仲裁")
	var before3: int = int(c.s.co.cash)
	c.answer(1)
	check(before3 - int(c.s.co.cash) == 20000 and not hc.arrears, "第四次应诉必败：补发 ¥10,000，再赔 ¥5,000 和律师费 ¥5,000")
	# 应诉：结果不确定，但至少补发欠薪和律师费
	var b = start(6, 1, 900000)
	var hb: Dictionary = b.player()
	hb.arrears = true
	hb.wages_due = 12000.0
	hb.mood = 70.0
	b.s.event = {}
	b._start_arbitration(hb, int(b.s.day))
	check(b.s.event.kind == "arbitration" and "劳动仲裁" in b.s.event.title and int(b.s.event.need[0]) == 15000, "员工申请劳动仲裁：和解要付 ¥15000")
	var before2: int = int(b.s.co.cash)
	b.answer(1)
	var lost: int = before2 - int(b.s.co.cash)
	check(hb.wages_due == 0.0 and not hb.arrears and lost >= 15000 and lost <= 23000, "应诉也要补发欠薪，另付律师费或赔偿：¥%d" % lost)


func _people() -> void:
	print("— 员工性格")
	var a = start(9, 0, 900000)
	var h: Dictionary = a.player()
	var seen := {}
	for i in 300:
		var p: Dictionary = a._person("desk")
		for k in Sim.TRAITS:
			seen[[k, int(p[k])]] = int(seen.get([k, int(p[k])], 0)) + 1
	check(seen.size() == 9 and seen.values().all(func(n): return n > 60), "三项性格各自随机，好、普通、坏都常见")
	check(h.team.desk.size() == a.staff("desk") and h.team.cleaners.size() == a.staff("cleaners"), "名单和人数一致")
	var new: Dictionary = a._person("desk")
	new.merge({"serve": 1, "sue": 1, "grit": -1}, true)
	var lines: Array = a.trait_lines(new)
	check("嘴甜" in lines[0] and "4 周" in lines[1] and lines.size() == 2, "刚来的只看得出服务：%s" % "；".join(lines))
	new.day = int(a.s.day) - 28
	lines = a.trait_lines(new)
	check(lines.size() == 3 and lines.all(func(x): return "：" in x), "相处 4 周后都看得出，每条写明影响：%s" % "；".join(lines))
	# 心情按个人算：同一件事，玻璃心掉得多、涨得慢
	traits(a)
	var trio: Array = a.people_of(h).slice(0, 3)
	for i in 3:
		trio[i].grit = [1, 0, -1][i]
	set_mood(a, h, 60.0)
	a._cheer(h, -10.0, "测试")
	check(trio.map(func(p): return p.mood) == [55.0, 50.0, 45.0], "同一件事，扛得住的掉 5，普通人掉 10，玻璃心掉 15")
	var target: float = a.mood_target(h)
	set_mood(a, h, target - 30.0)
	a._mood_day(h, 3)
	check(trio[0].mood > trio[1].mood and trio[1].mood > trio[2].mood and trio[2].mood > target - 30.0, "恢复时，扛得住的最快，玻璃心最慢")
	check(absf(h.mood - a.people_of(h).reduce(func(t, p): return t + p.mood, 0.0) / a.people_of(h).size()) < 0.001, "店里显示的心情是每个人的平均")
	a.s.event = {}
	traits(a)
	check(absf(a.arbitration_chance(h) - (1.0 - pow(0.9, a.total_staff()))) < 0.001, "普通员工 %d 人，欠薪一次 %d%% 被仲裁" % [a.total_staff(), int(a.arbitration_chance(h) * 100)])
	var wages: float = Sim.wages_week(h)
	var list: Array = a.applicants("cleaners")
	check(list.size() == 3 and var_to_str(list) == var_to_str(a.applicants("cleaners")), "每周有三个人应聘，同一周不会变")
	a.hire("cleaners", h, list[0])
	check(a.applicants("cleaners").size() == 2, "招走一个，还剩两个可选")
	check(a.applicants("cleaners", {"team": {"cleaners": []}, "jobs": [], "id": 0, "rooms": 64, "floors": 8, "kiosk": true}).size() > 5, "大店来应聘的人更多，一周就能招齐")
	a.s.event = {}
	for i in 3:
		a.begin_day()
		a.end_day()
	check(h.team.cleaners.any(func(p): return p.name == list[0].name), "挑好的人到岗，进了名单")
	var first: String = h.team.cleaners[0].name
	traits(a, {"serve": 1})
	a.fire("cleaners", h, h.team.cleaners.size() - 1)
	check(absf(Sim.wages_week(h) - wages) < 0.01, "性格不影响工资")
	h.team.cleaners[0].name = first + "甲"
	a.fire("cleaners", h, 0)
	check(not h.team.cleaners.any(func(p): return p.name == first + "甲") and h.team.cleaners.size() == a.staff("cleaners"), "可以挑名单上的人辞退")
	# 服务影响评分
	var score := {}
	var said := {-1: 0, 1: 0}
	for x in [-1, 1]:
		var b = start(9, 1, 900000)
		traits(b, {"serve": x})
		for w in 16:
			run(b, 1)
			traits(b, {"serve": x})
			for q in b.player().quotes:
				said[x] += 1 if ("前台" in q.text or "客房员工" in q.text) and not q.old and not "爱理不理" in q.text else 0
		score[x] = b.rating(b.player())
	check(score[1] > score[-1] + 0.1, "全店嘴甜 %.2f 分，全店爱甩脸色 %.2f 分" % [score[1], score[-1]])
	check(said[1] > 0 and said[-1] > 0, "评价里会点名是谁：夸 %d 次，骂 %d 次" % [said[1], said[-1]])
	# 评价是随机留下的：破旧的店少得多，其他档一样
	var wrote := {}
	for g in [0, 1, 2, 3]:
		var b = start(9, 1, 900000)
		traits(b)
		var bh: Dictionary = b.player()
		bh.grade = g
		bh.cond = 80.0
		bh.reviews = []
		var rng := RandomNumberGenerator.new()
		rng.seed = 5
		for i in 200:
			b._reviews(bh, int(b.s.day), int(b.fair_price(bh)), {"business": 5, "family": 5}, 0, rng)
		wrote[g] = bh.reviews.reduce(func(t, x): return t + x[2], 0) / 2000.0
	check(wrote[0] > 0.02 and wrote[0] < 0.12 and wrote[1] > 0.2 and absf(wrote[1] - wrote[2]) < 0.03 and absf(wrote[2] - wrote[3]) < 0.03, "留下评价的客人：破旧 %.0f%%，廉价 %.0f%%，简装 %.0f%%，中档 %.0f%%" % [wrote[0] * 100, wrote[1] * 100, wrote[2] * 100, wrote[3] * 100])


## 店长性格：影响心情、矛盾、用品花费和打扫
func _mgr_traits() -> void:
	print("— 店长性格")
	var a = start(6, 1, 900000)
	run(a, 1)
	var h: Dictionary = a.player()
	var plain := {"name": "测试店长", "price": 0.6, "care": 0.6, "wage": 8000}
	h.mgr = plain.duplicate()
	h.fatigue = 0.0
	var base: float = a.mood_target(h)
	var got := []
	for x in [["lead", 1], ["lead", -1], ["thrift", 1], ["thrift", -1]]:
		h.mgr = plain.merged({x[0]: x[1]})
		got.append([int(a.mood_target(h) - base), snappedf(a.waste_of(h), 0.01)])
	check(got == [[6, 1.0], [-12, 1.0], [-5, 0.92], [3, 1.08]], "会带人、爱骂人、抠门、大手大脚：心情和用品 %s" % [got])
	var feuds := {}
	for v in [1, 0, -1]:
		h.mgr = plain.merged({"peace": v})
		var bad := 0
		for i in 400:  # 每次都当作到了日子
			h.bond_day = i
			a.s.bonds = []
			a.s.news = []
			a._bond_day(i)
			bad += 1 if a.s.news.any(func(t): return "闹矛盾，" in t) else 0
		feuds[v] = bad
	check(feuds[1] in range(75, 126) and feuds[0] in range(170, 231) and feuds[-1] in range(275, 326), "400 次里闹矛盾：会调解 %d，普通 %d，偏心 %d" % [feuds[1], feuds[0], feuds[-1]])
	var clean := {}
	for v in [1, 0, -1]:
		h.mgr = plain.merged({"watch": v})
		h.policy.cleaners = 3
		h.fatigue = 0.0
		h.dirty = 60
		a._hotel_day(h, int(a.s.day), 200, {"business": 0, "family": 0, "corp": 0, "held": NOBODY}, RandomNumberGenerator.new())
		clean[v] = 60 - int(h.dirty)
	check(clean[1] > clean[0] and clean[0] > clean[-1], "一天最多打扫几间：盯得紧 %d，普通 %d，甩手掌柜 %d" % [clean[1], clean[0], clean[-1]])
	var seen := {}
	var told := true
	for w in 60:
		a.s.day = w * 7
		for who in a.candidates():
			for k in Sim.MGR_TRAITS:
				seen[[k, int(who[k])]] = true
			told = told and not Sim.mgr_lines(who).is_empty()
	check(seen.size() == 12 and told, "每种性格都会出现，每位店长都有说明")


## 心情分五档，干劲十足有好处；投诉和表扬按住客人数算
func _mood_tiers() -> void:
	print("— 心情分档")
	check([0, 29, 30, 44, 45, 59, 60, 79, 80, 100].map(func(v): return Sim.mood_tier(v).name) == ["快干不下去了", "快干不下去了", "不开心", "不开心", "没精神", "没精神", "心情不错", "心情不错", "干劲十足", "干劲十足"], "五档的分界")
	check(Sim.MOOD_TIERS.all(func(t): return Sim.ROLE_NAME.keys().all(func(k): return t.has(k))), "每一档、每个岗位都有说明")
	var end := {}
	for v in [79.0, 80.0]:
		var a = start(3, 1, 900000)
		var h: Dictionary = a.player()
		a.hire("tech", h)
		run(a, 4)
		traits(a)
		set_mood(a, h, v)
		h.reviews = []
		h.wear = 20.0
		h.fatigue = 0.0
		h.occupied = 9
		h.dirty = 9
		h.wk.score = 0.0
		h.wk.scored = 0
		for i in 30:
			var rng := RandomNumberGenerator.new()
			rng.seed = i
			h.dirty = 9
			a._hotel_day(h, int(a.s.day), int(a.fair_price(h)), {"business": 5, "family": 4, "corp": 0, "held": NOBODY}, rng)
		end[v] = {"wear": h.wear - 20.0, "score": h.wk.score / h.wk.scored, "tired": h.fatigue}
	check(end[80.0].score > end[79.0].score + 0.1, "干劲十足，客人平均打分 %.2f，差 1 点心情时 %.2f" % [end[80.0].score, end[79.0].score])
	check(absf(end[80.0].wear / end[79.0].wear - 0.9) < 0.01, "维修工干劲十足，设备老化慢 10%")
	var said := {}
	for mood in [0.0, 70.0, 100.0]:
		for guests in [0, 8, 40]:
			var a = start(3, 1, 900000)
			var h: Dictionary = a.player()
			run(a, 1)
			var bad := 0
			var good := 0
			for day in range(100, 1100):
				set_mood(a, h, mood)
				h.occupied = guests
				a.s.event = {}
				a.s.queue = []
				a.s.news = []
				a._mood_day(h, day)
				bad += 1 if a.s.event.get("kind", "") in ["dirty", "rude"] else 0
				good += 1 if a.s.news.any(func(x): return "点名表扬" in x) else 0
			said[[mood, guests]] = [bad, good]
	check(said[[0.0, 0]][0] == 0 and said[[0.0, 40]][0] > said[[0.0, 8]][0] * 2 and said[[0.0, 8]][0] > 20, "心情 0，1000 天里投诉：住 8 位 %d 次，住 40 位 %d 次" % [said[[0.0, 8]][0], said[[0.0, 40]][0]])
	check(said[[100.0, 0]][1] == 0 and said[[100.0, 40]][1] > said[[100.0, 8]][1] * 2 and said[[100.0, 8]][1] > 10, "心情 100，1000 天里表扬：住 8 位 %d 次，住 40 位 %d 次" % [said[[100.0, 8]][1], said[[100.0, 40]][1]])
	check(said[[70.0, 40]] == [0, 0] and said[[100.0, 40]][0] == 0 and said[[0.0, 40]][1] == 0, "心情正常时，没有投诉也没有表扬")


## 房间多、人太少会出问题
func _short_staff() -> void:
	print("— 人手和房间数")
	var table: Array = []
	for rooms in [10, 18, 24, 32, 56, 64]:
		var c := Sim.fit_crew({"rooms": rooms}, false)
		table.append([rooms, c.desk, c.cleaners, c.tech])
	check(table == [[10, 3, 1, 0], [18, 3, 2, 0], [24, 3, 3, 1], [32, 4, 3, 2], [56, 4, 6, 3], [64, 5, 6, 3]], "每种大小该有几个人（房间、前台、客房、维修）：%s" % [table])
	var small = start(9, 0, 900000)
	check(Sim.short_text(small.player()).is_empty(), "10 间的小店，最少的人手就够，不提醒")
	var end := {}
	for few in [false, true]:
		var a = start(9, 9, 3000000)
		traits(a)
		var h: Dictionary = a.player()
		h.kiosk = false
		var c := Sim.fit_crew(h, false)
		h.policy.desk = 3 if few else c.desk
		h.policy.cleaners = Sim.min_cleaners(h) + 1
		h.tech = 0 if few else c.tech
		h.reviews = []
		h.wear = 20.0
		h.cond = 90.0
		run(a, 12)
		end[few] = {"cond": h.cond, "queue": 0, "broke": a.s.timeline.filter(func(x): return "热水设备坏了" in x.text).size()}
		var text: Array = Sim.short_text(h)
		if few:
			check(text.size() == 2 and "前台" in text[0] and "排队" in text[0] and "维修工" in text[1] and a.warnings().any(func(x): return "该有" in x), "32 间房人不够，写明少几个人、会怎样：%s" % "；".join(text))
		else:
			check(text.is_empty(), "人够了就不提醒")
		var rng := RandomNumberGenerator.new()
		rng.seed = 5
		h.wk.complaints = {}
		for i in 60:
			a._reviews(h, int(a.s.day), int(a.fair_price(h)), {"business": 10, "family": 10}, 0, rng)
		end[few].queue = int(h.wk.complaints.get("queue", 0))
		end[few].rating = a.rating(h)
	check(end[true].broke > 0 and end[false].broke == 0 and end[true].cond < end[false].cond, "没有维修工，12 天里热水坏了 %d 次，人够时 %d 次；房间状态 %.1f 对 %.1f" % [end[true].broke, end[false].broke, end[true].cond, end[false].cond])
	check(end[false].queue == 0 and end[true].queue > 0 and end[true].rating < end[false].rating, "前台不够：%d 位客人抱怨排队，评分 %.2f 对 %.2f" % [end[true].queue, end[true].rating, end[false].rating])


## 升级装修时重新开店：改名，清空评价
func _reopen() -> void:
	print("— 重新开店")
	for again in [true, false]:
		var a = start(9, 0, 5000000)
		run(a, 6)
		midday(a)
		var h: Dictionary = a.player()
		var old: String = h.sign
		var n: int = h.reviews.size()
		h.fame = 40.0
		h.star = 3
		check(n > 0 and a.renovate(h, "clean", "新月楼" if again else ""), "有 %d 天的评价，开始装修" % n)
		check(h.sign == old and h.reviews.size() == n, "施工中还是旧店名和旧评价")
		h.reno = 1
		var quotes: int = h.quotes.size()
		a._reno_day(h)
		if again:
			check(h.sign == "新月楼" and h.reviews.is_empty() and h.quotes.is_empty() and h.reopen == "" and int(h.grade) == 2, "重新开店：完工后换了名，评价清空")
			check(is_equal_approx(a.rating(h), 3.9) and h.fame == 40.0 and h.star == 3, "评分从中性的 3.9 开始，人气和星级还在")
		else:
			check(h.sign == old and h.reviews.size() == n and h.quotes.size() == quotes, "沿用旧店：店名和评价都留着")


## 员工之间的矛盾和其乐融融
func _bonds() -> void:
	print("— 员工关系")
	var a = start(9, 0, 900000)
	run(a, 4)
	a.expand(1, crew(a, 1))
	run(a, 2)
	midday(a)
	traits(a)
	a.s.bonds = []
	a.s.event = {}
	a.s.queue = []
	var h: Dictionary = a.mine()[0]
	var o: Dictionary = a.mine()[1]
	for i in 2:
		a._add_staff(h, "cleaners", 1)
	var x: Dictionary = h.team.cleaners[0]
	var y: Dictionary = h.team.cleaners[1]
	var base: float = a.mood_target(h)
	a._bond(h, x, y, -1, int(a.s.day))
	var e: Dictionary = a.s.event
	check(e.kind == "feud" and e.acts == ["move", "fire", "none"] and Sim.default_choice(e) == 2 and x.name in e.title and y.name in e.title, "闹矛盾会弹出来：%s｜%s" % [e.title, "｜".join(e.options)])
	var third: Dictionary = h.team.cleaners[2]
	check(a.mood_goal(h, x) == 0.0 and a.mood_goal(h, y) == 0.0 and a.mood_goal(h, third) == base, "有矛盾的两个人心情会一直掉到底，别人不受影响")
	set_mood(a, h, base)
	y.grit = -1
	var falls: Array = []
	for i in 40:
		a._mood_day(h, 5000 + i)
		if i % 10 == 9:
			falls.append([int(round(x.mood)), int(round(y.mood)), int(round(third.mood))])
	check(absf(x.mood - (base - 40.0)) < 0.01 and absf(y.mood - maxf(0.0, base - 60.0)) < 0.01 and absf(third.mood - base) < 0.01, "只要还在一起就每天掉，不会停；玻璃心掉得更快。每 10 天（普通、玻璃心、旁人）：%s" % [falls])
	y.grit = 0
	a.s.event = e.duplicate(true)
	a.s.queue = []
	a.answer(2)
	check(a.warnings().any(func(t): return "有矛盾" in t) and a.s.bonds.size() == 1, "先不管，矛盾还在，会一直提醒")
	a.s.event = e.duplicate(true)
	var n := [a.staff("cleaners", h), a.staff("cleaners", o)]
	a.answer(0)
	check(a.staff("cleaners", h) == n[0] - 1 and a.staff("cleaners", o) == n[1] + 1 and o.team.cleaners.any(func(p): return int(p.id) == int(e.who)), "调去别的店：这边少一个，那边多一个，还是同一个人")
	check(a.mood_goal(h, x) == base and not a.warnings().any(func(t): return "有矛盾" in t), "分开以后，矛盾不再影响心情")
	var low: float = x.mood
	a._mood_day(h, 6000)
	check(absf(x.mood - low - 0.8) < 0.01, "分开以后心情每天慢慢回升")
	a.s.event = {}
	a.s.queue = []
	check(a.move_staff(int(e.who), h) and a.mood_goal(h, x) == 0.0, "调回来又会吵")
	var at: Dictionary = a.find_person(int(e.who))
	a.fire("cleaners", h, at.i)
	check(a.s.bonds.is_empty() and a.mood_goal(h, x) == base, "辞退一个，矛盾就没了")
	# 其乐融融
	a._add_staff(h, "cleaners", 1)
	y = h.team.cleaners[-1]
	a._bond(h, x, y, 1, int(a.s.day))
	check(a.mood_goal(h, x) == minf(100.0, base + 12.0) and a.s.event.is_empty(), "其乐融融：两个人心情目标高 12，不用做决定")
	a.move_staff(int(y.id), o)
	check(a.s.bonds.is_empty() and a.mood_goal(h, x) == base, "分开以后好处就没了")
	a.move_staff(int(y.id), h)
	check(a.mood_goal(h, x) == base, "再调回来也没有")
	# 大约每月必定一次，两种都有
	var kinds := {}
	var gaps: Array = []
	var last := -1
	h.bond_day = -1
	for i in 1500:
		a.s.bonds = []
		a.s.event = {}
		o.bond_day = 99999
		a._bond_day(i)
		for b in a.s.bonds:
			kinds[b.kind] = int(kinds.get(b.kind, 0)) + 1
			if last >= 0:
				gaps.append(i - last)
			last = i
	check(gaps.size() > 40 and gaps.min() >= 25 and gaps.max() <= 35, "每隔 %d 到 %d 天必定触发一次，共 %d 次" % [gaps.min(), gaps.max(), gaps.size() + 1])
	check(kinds.get(1, 0) > 10 and kinds.get(-1, 0) > 10, "矛盾 %d 次，其乐融融 %d 次" % [kinds.get(-1, 0), kinds.get(1, 0)])
	# 一个人可以和 A 有矛盾，同时和 B 要好，影响叠加；同一对人只有一种关系
	a.s.bonds = []
	var z: Dictionary = h.team.cleaners[-1]
	var w: Dictionary = h.team.desk[0]
	x = h.team.cleaners[0]
	a._bond(h, x, z, -1, 0)
	a._bond(h, x, w, 1, 0)
	base = a.mood_target(h)
	check(a.bonds_of(h, x).size() == 2 and a.mood_goal(h, x) == 0.0 and a.mood_goal(h, z) == 0.0 and a.mood_goal(h, w) == base + 12.0, "可以和 A 有矛盾，同时和 B 要好；有矛盾就一直掉")
	a.s.bonds = []
	h.bond_day = -1
	for i in 1500:
		a.s.event = {}
		a._bond_day(i)
	var pairs := {}
	for b in a.s.bonds:
		pairs[[mini(int(b.a), int(b.b)), maxi(int(b.a), int(b.b))]] = true
	var m: int = a.people_of(h).size()
	check(pairs.size() == a.s.bonds.size() and pairs.size() == m * (m - 1) / 2, "同一对人不会既好又坏：%d 个人最多 %d 段关系" % [m, pairs.size()])
	a.s.event = {}
	# 有店长的店自己处理
	h.mgr = a.candidates()[0].duplicate()
	var count: int = a.staff("cleaners", h)
	a.s.bonds = []
	a._bond(h, h.team.cleaners[0], h.team.cleaners[1], -1, int(a.s.day))
	check(a.s.event.is_empty() and a.s.bonds.is_empty() and a.staff("cleaners", h) == count, "有店长的店，店长换掉一个人，不用玩家管")


## 办公室恋爱和员工性别
func _romance() -> void:
	print("— 办公室恋爱")
	var a = start(9, 0, 900000)
	run(a, 4)
	a.expand(1, crew(a, 1))
	run(a, 2)
	midday(a)
	traits(a)
	a.s.bonds = []
	a.s.event = {}
	a.s.queue = []
	var h: Dictionary = a.mine()[0]
	var o: Dictionary = a.mine()[1]
	for i in 3:
		a._add_staff(h, "cleaners", 1)
	traits(a)
	var sexes := {}
	for i in 200:
		var one: Dictionary = a._person("desk")
		sexes[one.sex] = int(sexes.get(one.sex, 0)) + 1
		if Sim.GIVEN.find(one.name.right(2)) % 2 != (1 if one.sex == "男" else 0):
			check(false, "%s的性别和名字对不上" % one.name)
	check(sexes["男"] > 70 and sexes["女"] > 70, "男女都有：%s" % sexes)
	var x: Dictionary = h.team.cleaners[0]
	var y: Dictionary = h.team.cleaners[1]
	var z: Dictionary = h.team.cleaners[2]
	x.sex = "女"
	y.sex = "男"
	z.sex = "男"
	check(a.can_love(x, y) and not a.can_love(y, z), "一男一女才会谈恋爱")
	var base: float = a.mood_target(h)
	a._bond(h, x, y, Sim.LOVE, int(a.s.day))
	check(a.s.event.is_empty() and a.mood_goal(h, x) == minf(100.0, base + Sim.LOVE_MOOD) and a.mood_goal(h, y) == a.mood_goal(h, x) and a.s.news.any(func(n): return "谈恋爱" in n), "恋爱：两个人心情目标都高 %d，不用做决定" % int(Sim.LOVE_MOOD))
	check(not a.can_love(x, z), "已经有对象的人不会再谈一个")
	# 分手：变成闹矛盾
	var days := 0
	while a.bond_kind(x, y) == Sim.LOVE and days < 5000:
		days += 1
		h.bond_day = 99999
		a._bond_day(7000 + days)
	check(a.bond_kind(x, y) == -1 and a.s.event.kind == "feud" and "分手了" in a.s.event.title and a.mood_goal(h, x) == 0.0, "谈了 %d 天后分手，变成闹矛盾：%s" % [days, a.s.event.title])
	a.s.event = {}
	var spans: Array = []
	for i in 300:
		a.s.bonds = [{"a": int(x.id), "b": int(y.id), "kind": Sim.LOVE}]
		days = 0
		while a.bond_kind(x, y) == Sim.LOVE and days < 5000:
			days += 1
			a._bond_day(i * 5000 + days)
		spans.append(days)
		a.s.event = {}
		a.s.queue = []
	var mean: float = spans.reduce(func(t, d): return t + d, 0.0) / spans.size()
	check(mean > 140.0 and mean < 220.0, "平均 %d 天分手" % int(mean))
	# 调走恋人：留下的和调走的都难过
	a.s.bonds = [{"a": int(x.id), "b": int(y.id), "kind": Sim.LOVE}]
	set_mood(a, h, 70.0)
	a.move_staff(int(y.id), o)
	check(a.s.bonds.is_empty() and x.mood == 60.0 and y.mood == 60.0, "把恋人调走，两个人心情都掉 10")
	check(a.mood_why(h, x).bad.any(func(t): return "和恋人分开了" in t), "名单里写明难过的原因")
	# 随机出现的比例
	var kinds := {-1: 0, 1: 0, Sim.LOVE: 0}
	h.bond_day = -1
	o.bond_day = 99999
	for i in 9000:
		a.s.bonds = []
		a.s.event = {}
		a._bond_day(i)
		for b in a.s.bonds:
			kinds[int(b.kind)] += 1
	var all: int = kinds.values().reduce(func(t, n): return t + n)
	check(absf(float(kinds[Sim.LOVE]) / all - 0.15) < 0.06, "员工关系里：矛盾 %d，其乐融融 %d，恋爱 %d" % [kinds[-1], kinds[1], kinds[Sim.LOVE]])


## 名单里写的心情原因，加起来要等于真正的心情目标
func _mood_why() -> void:
	print("— 心情为什么好、为什么不好")
	var a = start(12, 0, 900000)
	run(a, 3)
	midday(a)
	var h: Dictionary = a.player()
	traits(a)
	a.s.bonds = []
	h.mgr = {}
	h.perks = ["meal"]
	h.policy.pay = 0
	h.fatigue = 60.0
	var x: Dictionary = h.team.cleaners[0]
	x.log = []
	x.mood = 70.0
	var why: Dictionary = a.mood_why(h, x)
	check("员工餐 +6" in why.good and "工资低 10% −14" in why.bad and "太累，疲劳 60 −15" in why.bad, "写明每个原因：%s｜%s" % ["，".join(why.good), "，".join(why.bad)])
	var sum := Sim.MOOD_OK
	for part in a.mood_parts(h):
		sum += float(part[1])
	check(absf(sum - a.mood_target(h)) < 0.01 and "掉到 %d" % int(round(sum)) in why.trend, "原因加起来就是心情目标：%s" % why.trend)
	var y: Dictionary = h.team.desk[0]
	a._bond(h, x, y, -1, int(a.s.day))
	why = a.mood_why(h, x)
	check(why.bad.any(func(t): return "和%s闹矛盾，每天 −1" % y.name == t) and "直到和%s分开" % y.name in why.trend, "闹矛盾写明和谁、每天掉多少")
	a.s.bonds = []
	a._cheer(h, -30.0, "被拖欠工资")
	check(a.mood_why(h, x).bad.has("今天被拖欠工资 −30"), "突然掉的心情也写明原因")
	a.s.day = int(a.s.day) + Sim.FEEL_DAYS
	check(not a.mood_why(h, x).bad.any(func(t): return "拖欠" in t), "过了 %d 天不再显示" % Sim.FEEL_DAYS)


## 一次性用品：只有破旧和廉价能选
func _kit() -> void:
	print("— 一次性用品")
	var a = start(5, 0, 900000)
	run(a, 2)
	midday(a)
	var h: Dictionary = a.player()
	check(int(h.grade) == 0 and Sim.can_skip_kit(h) and Sim.gives_kit(h) and Sim.supply_of(h) == 42 and Sim.kit_score(h) == 0.0, "破旧店原来就送，每间夜 42 元")
	a.set_kit(false)
	check(Sim.supply_of(h) == 42 - Sim.KIT_COST and is_equal_approx(Sim.kit_score(h), -Sim.KIT_SCORE), "破旧店改成客人自带：每间夜省 %d，每条评价低 %.1f" % [Sim.KIT_COST, Sim.KIT_SCORE])
	h.reno = 1
	h.reno_kind = "hostel"
	a._reno_day(h)
	check(int(h.grade) == 1 and not Sim.gives_kit(h) and Sim.supply_of(h) == 22 and Sim.kit_score(h) == 0.0, "廉价店原来就不送，每间夜 22 元")
	a.set_kit(true)
	check(Sim.supply_of(h) == 22 + Sim.KIT_COST and is_equal_approx(Sim.kit_score(h), Sim.KIT_SCORE), "廉价店改成送：每间夜多花 %d，每条评价高 %.1f" % [Sim.KIT_COST, Sim.KIT_SCORE])
	a.set_kit(false)
	h.reno = 1
	h.reno_kind = "clean"
	a._reno_day(h)
	a.set_kit(false)
	check(not Sim.can_skip_kit(h) and Sim.gives_kit(h) and Sim.supply_of(h) == 42 and Sim.kit_score(h) == 0.0, "升到简装以后一定送，不能选")
	# 同一局里只差这一个选择
	var out := {}
	for on in [true, false]:
		var b = start(5, 0, 900000)
		b.set_kit(on)
		run(b, 12)
		var w := {"nights": 0.0, "supplies": 0.0}
		for rec in b.player().hist:
			w.nights += float(rec.revenue) / maxf(1.0, float(rec.adr))
		out[on] = [b.rating(b.player()), int(w.nights)]
	check(out[true][0] > out[false][0], "12 周后评分：送 %.2f，客人自带 %.2f" % [out[true][0], out[false][0]])


func _gear() -> void:
	print("— 加装设备")
	var a = start(2, 1, 900000)
	run(a, 2)
	midday(a)
	var h: Dictionary = a.player()
	var fair: float = a.fair_price(h)
	var cash := int(a.s.co.cash)
	check(a.install("smart", [0, 1, 2, 3, 4]) and int(a.s.co.cash) == cash - 5 * 4200, "只给 5 间房装智能客房")
	check(not a.install("ac", [0]), "一次只能装一种")
	run(a, 1)
	check(a.gear_rooms(h, "smart").size() == 5 and absf(a.fair_price(h) / fair - 1.025) < 0.004, "一半房间装好，合理价涨 2.5%")
	check(a.install("smart", range(10)) and int(a.player().jobs[-1].rooms.size()) == 5, "再选全部房间，只补装没装的 5 间")
	run(a, 1)
	check(absf(a.gear_share(h, "smart") - 1.0) < 0.01 and not a.install("smart", range(10)), "全店装好，不能重复装")
	h.gear.smart.day = int(a.s.day) - 1300
	check(a.gear_sum(h, "price") < 0.03, "快用坏时效果减半")
	run(a, 16)
	check(not h.gear.has("smart"), "到了寿命就报废")
	var score := {}
	for on in [false, true]:
		var t := 0.0
		for sd in 10:
			var g = start(sd, 1, 500000)
			if on:
				for k in ["bed", "ac", "quiet"]:
					g.install(k, range(10))
					g.player().jobs[-1].end = 0
					g.finish_all_jobs()
			run(g, 20)
			t += g.rating(g.player()) / 10.0
		score[on] = t
	check(score[true] > score[false] + 0.05, "装了床垫、空调和隔音窗，评分 %.2f → %.2f" % [score[false], score[true]])


## 五种设施：造价、每周开销、合理价和客人；档次自带的不重复算；到寿命就关
func _facilities() -> void:
	print("— 酒店设施")
	var shabby = start(2, 0, 900000)
	check(shabby.fac_blocker(shabby.player(), "gym", "basic") != "" and not shabby.build_fac("gym", "basic"), "破旧的店要先装修，才能加设施")
	shabby.player().merge({"style": "hostel", "grade": 1}, true)
	check(shabby.fac_blocker(shabby.player(), "gym", "basic") == "简装以上的店才能加设施", "廉价的店也不能加设施")
	var a = start(2, 1, 9000000)
	run(a, 2)
	midday(a)
	var h: Dictionary = a.player()
	var cash := int(a.s.co.cash)
	var fair: float = a.fair_price(h)
	check(Sim.fac_cost(h, "gym", "basic") == 80000 and a.build_fac("gym", "basic") and int(a.s.co.cash) == cash - 80000, "修简装健身房花 ¥80,000")
	check(not a.build_fac("laundry", "basic"), "一次只能修一种")
	run(a, 3)
	check(Sim.fac_level(h, "gym") == "basic" and absf(a.fair_price(h) / fair - 1.01) < 0.01 and a.fac_week(h) > 150.0, "修好后合理价高 1%%，每周多花 ¥%d" % a.fac_week(h))
	check(a.fac_blocker(h, "gym", "basic") == "已经有了" and a.fac_blocker(h, "gym", "luxe") == "", "简装的可以再升级成奢华")
	for k in Sim.FACS:
		for level in Sim.FAC_LEVELS:
			h.fac = {}
			h.jobs = []
			var before: float = a.fixed_cost_week(h)
			check(a.build_fac(k, level), "能修%s%s，造价 ¥%s" % [Sim.FAC_LEVELS[level], Sim.FACS[k].name, Sim.money(Sim.fac_cost(h, k, level))])
			h.jobs[-1].end = 0
			a.finish_all_jobs()
			check(Sim.fac_level(h, k) == level and a.fixed_cost_week(h) > before, "     每周多花 ¥%s" % Sim.money(a.fixed_cost_week(h) - before))
	# 露天泳池只在夏天开
	h.fac = {"pool": {"level": "basic", "day": int(a.s.day)}}
	var day := int(a.s.day)
	var seen := {}
	for m in [30, 130]:
		a.s.day = m
		h.fac.pool.day = m
		seen[m] = [a.fac_sum(h, "family"), a.fac_week(h)]
	check(seen[30][0] == 0.0 and seen[130][0] > 0.0 and seen[30][1] > 0.0 and seen[130][1] > seen[30][1] + 4000.0, "露天泳池冬天没好处，只付场地租金；夏天要付救生员工资")
	a.s.day = day
	# 档次自带的不重复算
	h.grade = 3
	h.fac = {"breakfast": {"level": "basic", "day": day}}
	check(a.fac_sum(h, "price") == 0.0 and a.fac_week(h) == 0.0 and a.fac_blocker(h, "breakfast", "basic") == "装修里已经有了", "中档自带简装自助餐厅，不重复算")
	h.fac.breakfast.level = "luxe"
	check(absf(a.fac_sum(h, "price") - 0.06) < 0.001 and a.fac_sum(h, "night") == 94.0, "升级成奢华，只算多出来的部分")
	for t in [4, 5, 6]:
		h.grade = t
		h.fac = {}
		check((a.fac_blocker(h, "laundry", "basic") == "") == (t == 4) and a.fac_blocker(h, "laundry", "luxe") == "", "%s%s" % [Sim.TIERS[t].name, "两种都能修" if t == 4 else "只能修奢华的"])
		check(t == 4 or Sim.TIERS[t].fac.values().all(func(x): return x == "luxe"), "%s自带的设施都是奢华的" % Sim.TIERS[t].name)
	h.grade = 2
	h.fac = {"gym": {"level": "luxe", "day": int(a.s.day) - 1600}}
	check(absf(a.fac_sum(h, "price") - 0.015) < 0.001 and a.fac_blocker(h, "gym", "luxe") == "", "快到寿命时好处减半，可以重修")
	h.fac.gym.day = int(a.s.day) - 1818
	a.s.co.cash = 900000
	run(a, 1)
	check(not h.fac.has("gym"), "到了寿命就关掉")
	h.fac = {"lounge": {"level": "luxe", "day": int(a.s.day)}}
	a.close_fac("lounge", h)
	check(a.fac_week(h) == 0.0, "不想养了可以关掉")
	# 同一局，只差有没有自助餐厅
	var out := []
	for on in [false, true]:
		var sum := [0.0, 0.0]
		for sd in 6:
			var g = start(sd, 6, 900000)
			var x: Dictionary = g.player()
			if on:
				x.fac = {"breakfast": {"level": "basic", "day": 1}}
			x.policy.weekday = int(g.fair_price(x))
			x.policy.weekend = x.policy.weekday
			run(g, 16)
			for w in x.hist.slice(4):
				sum[0] += w.adr / 72.0
				sum[1] += w.occ / 72.0
		out.append(sum)
	check(out[1][0] > out[0][0] * 1.07 and absf(out[1][1] - out[0][1]) < 0.06, "滨江（好地段，简装）加自助餐厅：均价 ¥%d → ¥%d，入住 %d%% → %d%%" % [out[0][0], out[1][0], out[0][1] * 100, out[1][1] * 100])


## 十二个随机事件：每个选项都试一遍
func _luck() -> void:
	print("— 随机事件")
	var counts := {}
	var years := 30
	for seed in years:
		var g = start(seed + 3, 1, 3000000)
		var h: Dictionary = g.player()
		for d in 364:
			g.s.event = {}
			g.s.queue = []
			g._luck_day(h, d)
			for e in [g.s.event] + g.s.queue:
				if not e.is_empty():
					counts[e.kind] = int(counts.get(e.kind, 0)) + 1
	var bad: int = Sim.SABOTAGE.reduce(func(t, k): return t + int(counts.get(k, 0)), 0)
	var all: int = counts.values().reduce(func(t, x): return t + x, 0)
	check(counts.size() == 12, "十二种都会碰到：%s" % counts)
	check(absf(float(bad) / years - 364.0 * Sim.SABOTAGE_ODDS) < 1.2 and absf(float(all) / years - 364.0 * (Sim.SABOTAGE_ODDS + Sim.LUCK_ODDS)) < 2.0, "每家店一年恶意竞争 %.1f 次，全部 %.1f 次" % [float(bad) / years, float(all) / years])

	# 每个事件、每个选项都处理一遍，账都对得上
	for kind in Sim.SABOTAGE + Sim.LUCK:
		var n := 3
		var i := 0
		while i < n:
			var g = start(5, 1, 500000)
			run(g, 2)
			midday(g)
			var h: Dictionary = g.player()
			g._random_event(h, kind, int(g.s.day) - 1, rng(i))
			var e: Dictionary = g.s.event
			n = e.options.size()
			if i == 0:
				print("     %s｜%s｜%s" % [e.title, e.text, "｜".join(e.options)])
			g.s.clock = 0.8
			check(g.event_visible() and e.has("t") and int(Sim.default_choice(e)) < n and int(e.get("auto", 0)) < n and "%" not in e.title, "%s 选“%s”" % [kind, e.options[i].get_slice("（", 0)])
			g.answer(i)
			run(g, 2)
			check(g.s.over == "" and not is_nan(float(g.s.co.cash)) and int(h.occupied) <= Sim.sellable(h), "     之后两周正常经营")
			i += 1

	# 刷差评：申诉成功后全部删掉
	var a = start(5, 1, 500000)
	run(a, 4)
	midday(a)
	var h: Dictionary = a.player()
	var was: float = a.rating(h)
	var size: int = h.reviews.size()
	a._random_event(h, "smear", int(a.s.day) - 1, rng(1))
	var hit: float = a.rating(h)
	var n := int(a.s.event.count)
	check(hit < was - 0.2 and h.reviews.size() == size + n and h.quotes.any(func(q): return q.get("fake", false)), "%d 条假差评让评分从 %.2f 掉到 %.2f" % [n, was, hit])
	a._drop_fakes(h, int(a.s.event.day), int(ceil(n / 2.0)))
	check(a.rating(h) > hit and a.rating(h) < was, "公开回复，影响减半：%.2f" % a.rating(h))
	a._drop_fakes(h, int(a.s.event.day), 99)
	check(is_equal_approx(a.rating(h), was) and not h.quotes.any(func(q): return q.get("fake", false)), "申诉成功，评分恢复")

	# 挖员工：心情越好越挖不走
	check(Sim.poach_odds(30.0) > Sim.poach_odds(50.0) and Sim.poach_odds(50.0) > Sim.poach_odds(70.0) and Sim.poach_odds(70.0) > Sim.poach_odds(90.0), "心情 30、50、70、90 被挖走的可能：%d%%、%d%%、%d%%、%d%%" % [Sim.poach_odds(30.0) * 100, Sim.poach_odds(50.0) * 100, Sim.poach_odds(70.0) * 100, Sim.poach_odds(90.0) * 100])
	for mood in [25.0, 92.0]:
		var gone := 0
		for d in 60:
			var g = start(5, 1, 500000)
			for p in g.people_of(g.player()):
				p.mood = mood
			var before: int = g.people_of(g.player()).size()
			g._random_event(g.player(), "poach", d, rng(d))
			g.answer(2)
			gone += before - g.people_of(g.player()).size()
		check(gone > 45 if mood < 50.0 else gone < 12, "心情 %d，不管的话 60 次被挖走 %d 次" % [int(mood), gone])
	a = start(5, 1, 500000)
	h = a.player()
	var pay: float = Sim.wages_week(h)
	a._random_event(h, "poach", 0, rng(2))
	var more := int(a.s.event.more)
	a.s.event.odds = 0.0
	a.answer(0)
	check(absf(Sim.wages_week(h) - pay - more * 12.0 / 52.0) < 0.01, "单独加薪，每月多付 ¥%d" % more)

	# 剧组包场：三天全部住满，钱当天到账，不接散客
	a = start(5, 1, 500000)
	run(a, 2)
	midday(a)
	h = a.player()
	h.policy.overbook = 3
	a._random_event(h, "film", int(a.s.day) - 1, rng(3))
	var e: Dictionary = a.s.event
	a.answer(0)
	var from := int(h.blocks[0].from)
	check(from == int(a.s.day) and a.happening(h).any(func(x): return "剧组" in x[0]), "明天开始包场，经营页写着")
	check(is_equal_approx(a.forecast(h, from).occ, 1.0), "预测也算上包场")
	a.end_day()
	a.s.event = {}
	a.begin_day()
	var today: Dictionary = h.wk.days[-1]
	check(int(today.sold) + int(today.walked) == int(h.rooms) and int(h.today.group) == int(today.sold) and is_equal_approx(float(h.today.revenue), float(e.each) * int(today.sold)) and float(h.today.fee) == 0.0, "%d 间都是剧组，收 ¥%d，没有佣金" % [today.sold, h.today.revenue])

	# 可疑的预订：留房就空着，照样卖就有人住
	var sold := []
	for choice in [2, 1]:
		var g = start(5, 1, 500000)
		run(g, 2)
		midday(g)
		var x: Dictionary = g.player()
		x.policy.merge({"weekday": 150, "weekend": 150}, true)
		g._random_event(x, "hoax", int(g.s.day) - 1, rng(4))
		g.s.event.come = 0
		g.answer(choice)
		g.end_day()
		g.begin_day()
		sold.append(int(x.wk.days[-1].sold))
	check(sold[1] > sold[0], "留房只卖出 %d 间，照样卖能卖 %d 间" % sold)

	# 价格战：对手真的降价，过后恢复；跟着降价到期也恢复
	a = start(5, 1, 800000)
	run(a, 3)
	midday(a)
	h = a.player()
	var o: Dictionary = a.rival()
	o.war = -1
	o.policy.weekday = int(a.fair_price(o))
	var before := int(o.policy.weekday)
	var mine_price: float = a.set_price(h, int(a.s.day))
	a._random_event(h, "war", int(a.s.day) - 1, rng(5))
	check(int(o.policy.weekday) < before and int(o.policy.weekday) <= int(a.fair_price(o) * 0.61), "%s从 ¥%d 降到 ¥%d" % [o.name, before, o.policy.weekday])
	a.answer(0)
	check(is_equal_approx(a.set_price(h, int(a.s.day)), mine_price * 0.85) and is_equal_approx(a.set_price(h, int(a.s.day) + 40), mine_price), "跟着降价 15%，四周后自动恢复")
	run(a, 9)
	if is_same(a.rival(), o):
		check(int(o.policy.weekday) > int(a.fair_price(o) * 0.65), "打完以后对手恢复到 ¥%d" % o.policy.weekday)

	# 举报：房间越旧、员工越累越容易查出问题；一年里再犯罚得更重
	check(Sim.inspect_odds({"cond": 90.0, "fatigue": 20.0}) < 0.06 and Sim.inspect_odds({"cond": 50.0, "fatigue": 80.0}) > 0.6, "店保养得好，基本查不出问题")
	h.fined = -1
	var first: int = a._report_fine(h)
	h.fined = int(a.s.day) - 10
	check(first == 2000 and a._report_fine(h) == 10000, "第一次罚 ¥2,000，一年里再犯罚 ¥10,000")

	# 修路：客人变少；装了隔音窗影响减半
	a = start(5, 1, 500000)
	h = a.player()
	var pull: float = a._utility(h, "business", 300.0, false)
	a._random_event(h, "road", 0, rng(6))
	var drop: float = pull - a._utility(h, "business", 300.0, false)
	h.effects = []
	a.s.event = {}
	h.gear = {"quiet": {"rooms": range(int(h.rooms)), "day": 0}}
	a._random_event(h, "road", 0, rng(6))
	check(absf(drop - 0.3) < 0.001 and is_equal_approx(a.effect_sum(h, "pull"), -0.15), "修路让客人少约 %d%%，装了隔音窗影响减半" % int((1.0 - exp(-drop)) * 100))


func rng(seed: int) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = seed
	return r


## 随便乱点的玩家：什么操作都试，检查账目每天都对得上，而且不会出错
func _random_player() -> void:
	print("— 随便乱点")
	var bad := 0
	var stats := {"weeks": 0, "most": 0, "ends": {}}
	for sd in 24:
		var g = start(sd, sd % 6, [0, 400000, 3000000][sd % 3])
		var r := RandomNumberGenerator.new()
		r.seed = sd
		for day in 500:
			var was := int(g.s.co.cash)
			g.begin_day()
			if g.s.over != "":
				break
			var calm: bool = g.s.news.is_empty()  # 卖资产、搬走这类一次性进账不在时刻表里
			g.s.news = []
			var v: float = g.live_cash(g.mine()[0]) if not g.mine().is_empty() else 0.0
			if calm and not g.mine().is_empty() and absf(v - was) > 3.0:
				bad += 1
				if bad < 4:
					print("    第 %d 局第 %d 天，早上的现金 %d，昨晚 %d" % [sd, day, v, was])
			g.s.clock = r.randf()
			for h in g.mine():
				if int(h.occupied) > int(h.rooms) or int(h.occupied) < 0 or int(h.dirty) < 0 or is_nan(float(h.op_today)) or h.board.size() != int(h.rooms):
					bad += 1
			_poke(g, r)
			g.finish_all_jobs()
			g.warnings()
			g.progress_list()
			g.expire_event()
			if g.s.over != "":
				break
			stats.most = maxi(stats.most, g.mine().size())
			if g.end_day() == "over":
				break
		stats.weeks += g.s.history.size()
		stats.ends[g.s.over] = int(stats.ends.get(g.s.over, 0)) + 1
	check(bad == 0, "24 局共 %d 周，最多同时 %d 家店，账目全部对得上。结局：%s" % [stats.weeks, stats.most, stats.ends])


func _poke(g, r: RandomNumberGenerator) -> void:
	var list: Array = g.mine()
	g.s.sel = int(list[r.randi() % list.size()].id)
	var h: Dictionary = g.player()
	if not g.s.event.is_empty() and r.randf() < 0.6:
		var i: int = r.randi() % g.s.event.options.size()
		if not g.s.event.has("need") or int(g.s.event.need[i]) <= maxf(0.0, g.live_cash()):
			g.answer(i)
		return
	match r.randi() % 23:
		0: g.expand(r.randi() % Sim.LOTS.size(), crew(g, 6, r.randf() < 0.8), {"style": Sim.STYLES.keys()[r.randi() % 4], "sign": "测试"} if r.randf() < 0.6 else {})
		1: g.transfer()
		2: g.hire(["desk", "cleaners", "tech"][r.randi() % 3])
		3: g.fire(["desk", "cleaners", "tech"][r.randi() % 3])
		4: g.hire_manager(g.candidates()[r.randi() % 3])
		5:
			if not h.mgr.is_empty():
				g.fire_manager()
		6: g.renovate(h, ([""] + Sim.STYLES.keys())[r.randi() % (Sim.STYLES.size() + 1)]) if g.live_cash() > 500000 else null
		7: g.install(Sim.GEAR.keys()[r.randi() % 5], range(r.randi_range(1, int(h.rooms))))
		8, 9, 10:
			var p: Dictionary = h.policy.duplicate()
			p.weekday = r.randi_range(150, 420)
			p.ota = r.randi() % 3
			p.member = r.randi() % 3
			p.maint = r.randi() % 3
			p.overbook = r.randi() % 12
			p.auto = r.randf() < 0.5
			p.pay = r.randi() % 4
			g.toggle_perk(Sim.PERKS.keys()[r.randi() % 4])
			g.apply_star(r.randi_range(3, 5))
			g.set_policy(p)
		11:
			var months: int = Sim.TERMS[r.randi() % 3]
			g.borrow(mini(50000, g.credit_line(months)), months)
		12: g.repay(0) if not g.s.co.loans.is_empty() else null
		13: g.buy_building(Sim.BUY_TERMS[r.randi() % 2])
		14: g.start_floor()
		15: g.start_lift()
		16:
			g.service()
			g.advertise(Sim.ADS.keys()[r.randi() % 3])
		17: g.sell_asset(int(g.s.assets[0].id)) if not g.s.assets.is_empty() else null
		_: g.open_hotel()
