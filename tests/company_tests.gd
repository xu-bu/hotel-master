extends SceneTree
## 多家店、店长、房东、渠道、全面翻修、加装设备、代管。
## godot --headless --path . -s tests/company_tests.gd -- [第几份 0-2，不填就全跑]
const Sim = preload("res://sim/sim.gd")
const Chain = preload("res://tools/chain.gd")
const QUIET := ["deal", "corp", "manage", "lease", "sale", "stay"]
var failed := 0


func check(ok: bool, what: String) -> void:
	print(("通过  " if ok else "失败  ") + what)
	if not ok:
		failed += 1


func start(game_seed: int, lot: int, cash := 0):
	var sim = Sim.new()
	sim.new_game(game_seed)
	sim.choose_lot(lot, {"desk": 1, "cleaners": Sim.min_cleaners(Sim.LOTS[lot]) + 1})
	var h: Dictionary = sim.player()
	sim.s.co.cash += Sim.takeover_fee(Sim.LOTS[lot])  # 这里测的是经营，转让费和空楼另外测
	if h.bare:
		h.bare = false
		h.free_days = 0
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
	var c := {"desk": 1, "cleaners": Sim.min_cleaners(Sim.LOTS[lot]) + 1}
	if mgr:
		c.mgr = sim.candidates()[0]
	return c


func _init() -> void:
	var parts := [[_companies, _two_kinds, _landlords, _channels, _many_here], [_manager_tiers, _managers, _gear, _managed, _mood, _wage_delay], [_renovation, _stars, _fame, _random_player]]
	var args := OS.get_cmdline_user_args()
	for i in parts.size():
		if args.is_empty() or int(args[0]) == i:
			for test in parts[i]:
				var from := Time.get_ticks_msec()
				test.call()
				print("（%.1f 秒）" % ((Time.get_ticks_msec() - from) / 1000.0))
	print("失败 %d 项" % failed)
	quit(1 if failed else 0)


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
	var cost: int = a.deposit(lot) + a.opening_cost(lot) + Sim.takeover_fee(lot) + 4 * Sim.HIRE_COST
	check(a.expand(6, c) and int(a.s.co.cash) == 900000 - cost, "租第二家扣了押金、开业费、转让费和招聘费（免第一个月租金）")
	check(a.mine().size() == 2 and int(a.player().lot) == 6, "租完自动切到新店")
	check(a.total_staff() == 7 and a.open_hotel(), "7 名员工不用店长，第二家也能开门：%s" % a.open_blocker())
	run(a, 12)
	var one: Dictionary = a.own()[0]
	var two: Dictionary = a.own()[1]
	check(one.hist[-1].occ > 0.4 and two.hist[-1].occ > 0.4, "两家都有客人：%d%% 和 %d%%" % [one.hist[-1].occ * 100, two.hist[-1].occ * 100])
	var rec: Dictionary = a.s.history[-1]
	check(absf(rec.op - one.hist[-1].op - two.hist[-1].op) < 0.01 and absf(rec.revenue - one.hist[-1].revenue - two.hist[-1].revenue) < 0.01, "公司周报等于两家店相加")
	var alone = start(5, 0, 900000)
	run(alone, 25)
	var gap := 0.0
	for i in 8:
		gap += (one.hist[-1 - i].occ - alone.own()[0].hist[-1 - i].occ) / 8.0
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
	var rows: Array = full.mine().map(func(h): return "%s %d%%" % [Sim.LOTS[h.lot].area, h.hist[-1].occ * 100])
	check(full.mine().all(func(h): return h.hist[-1].occ > 0.35), "九家店都有生意：%s" % "，".join(rows))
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

	check("半山" in Sim.style_blocker({"lot": 0}, "hostel") and Sim.style_blocker({"lot": 12}, "clean") != "" and Sim.style_blocker({"lot": 12}, "hostel") == "", "廉价档只能开在特殊地段，特殊地段只能开廉价档")
	check(not a.expand(12, crew(a, 12, false), {"style": "clean", "sign": "测试"}) and not a.expand(12, crew(a, 12, false)), "风格不对或没选风格，不能签约")
	var boss = start(6, 0, 900000)
	check(boss.expand(12, crew(boss, 12, false), {"style": "hostel", "sign": "平安"}), "没有店长也能开廉价小店")
	var small: Dictionary = boss.player()
	run(boss, 4)
	check(boss.open_hotel(small) and boss.own().all(func(h): return h.open), "廉价小店和自己管的店同时开着")
	check(boss.sell_blocker(small) == "", "廉价小店可以直接转让")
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
	check(Sim.ad_gain(shabby.player(), "blogger") < Sim.ad_gain(h, "blogger") / 5.0, "破旧的店做推广几乎没用")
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
	check(is_equal_approx(a.cap_of(h), cap * Sim.VIRAL_CAP), "网红店的房价上限 ¥%d → ¥%d" % [cap, a.cap_of(h)])
	var weeks := 0
	while h.viral and weeks < 30:
		run(a, 1)
		weeks += 1
	check(not h.viral and weeks >= 4 and weeks <= 12 and is_equal_approx(a.cap_of(h), cap), "不再推广，%d 周后过气，上限回到 ¥%d" % [weeks, a.cap_of(h)])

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
	check(out[1][0] > out[0][0] * 1.2, "按地段上限卖，红了以后每周多赚：¥%d → ¥%d" % [out[0][0], out[1][0]])
	check(out[1][1] > out[0][1] + 0.3, "比地段上限再高 15%%，没红只有 %d%%，红了有 %d%%" % [out[0][1] * 100, out[1][1] * 100])
	check(out[1][2] < out[0][2] and out[1][3] > out[0][3] * 1.3, "代价：评分 %.2f → %.2f，房间多旧 %.1f → %.1f" % [out[0][2], out[1][2], out[0][3], out[1][3]])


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
	check(a.expand(6, {"desk": 1, "cleaners": 3}) and a.open_hotel(), "3+4=7 人，两家店都不用店长")
	check(a.expand(1, {"desk": 1, "cleaners": 1}) and not a.open_hotel() and "店长" in a.open_blocker(), "9 人需要 1 位店长，第三家开不了门：%s" % a.open_blocker())
	check(a.hire_manager(a.candidates()[0]) and not a.hire_manager(a.candidates()[1]), "可以请一位店长，不能请两位")
	run(a, 12)
	var three: Dictionary = a.own()[2]
	check(three.open and not three.mgr.is_empty(), "店长到岗后自己开了门")
	check(a.candidates().size() == 3 and not a.candidates().any(func(x): return x.name == three.mgr.name), "已经请来的店长不会再来应聘")
	a.own()[1].policy.cleaners = 3  # 保证总员工数仍超过 8 人
	a.fire_manager(three)
	check(not three.open, "辞退店长后，第三家停业")


func _managers() -> void:
	print("— 店长")
	var a = start(6, 0, 900000)
	check(var_to_str(a.candidates()) == var_to_str(a.candidates()) and a.candidates().size() == 3, "同一周来应聘的店长不会变")
	var pay := {"good": [], "bad": []}
	for level in pay:
		for sd in 12:
			var g = start(sd, 2, 900000)
			run(g, 13)  # 大楼要有经营记录才租得到
			g.expand(6, {"desk": 1, "cleaners": 3, "mgr": {"name": "测试", "price": 1.0 if level == "good" else 0.2, "care": 1.0 if level == "good" else 0.2, "wage": 8000}})
			g.s.hotels[-1].policy.weekday = 420
			g.s.hotels[-1].policy.weekend = 420
			run(g, 40)
			var t := 0.0
			for rec in g.own()[1].hist:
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
	for sd in 60:
		var g = start(sd, 0, 500000)
		var h: Dictionary = g.player()
		var e: Dictionary = g._lease_offer(h, 319)
		kinds[e.kind] = int(kinds.get(e.kind, 0)) + 1
		if e.kind == "lease" and (e.rent < h.rent * 0.94 or e.rent > h.rent * 1.17):
			kinds.wrong = e.rent
	check(kinds.has("stay") and kinds.lease > 40 and not kinds.has("wrong"), "续租大多能谈，少数要收回：%s" % kinds)
	var a = start(3, 0, 500000)
	var seen := 0
	for i in 60:
		var res: String = a.advance()
		while res == "event":
			if a.s.event.kind in ["lease", "stay"]:
				seen += 1
			res = a.resolve(Sim.default_choice(a.s.event) if a.s.event.kind in QUIET else 0)
	check(seen == 1 and int(a.player().lease_end) == Sim.LEASE_DAYS * 2, "第一年到期前谈一次续租")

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
	var first: Dictionary = c.own()[0]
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
		check(cost == int(x.unit) * int(tier.area) * int(h.rooms) + Sim.lobby_cost(h, style) and Sim.lobby_cost(h, style) > 0, "%s（%s）：客房 ¥%s 加大堂 ¥%s" % [x.name, tier.name, Sim.money(Sim.rooms_cost(h, style)), Sim.money(Sim.lobby_cost(h, style))])
		check(a.renovate(h, style) and int(a.s.co.cash) == cash - cost and not a.renovate(h), "按总价扣钱，施工中不能再开工")
		run(a, int(tier.days) / 7 - 1)
		check(Sim.sellable(h) == int(h.rooms) / 2 and int(h.grade) == 0, "快完工时还在施工，一半房间停售")
		run(a, 2)
		check(int(h.grade) == int(x.tier) and h.cond > tier.cond - 2.0 and h.style == style, "完工：房间状态 %d" % h.cond)
		check(a.fair_price(h) > fair * tier.price and is_equal_approx(a.cap_of(h), cap * tier.price), "合理价 ¥%d → ¥%d，上限 ¥%d → ¥%d" % [fair, a.fair_price(h), cap, a.cap_of(h)])
	check(seen.size() == 6 and seen[1] == 1 and range(2, 7).all(func(i): return seen[i] >= 2), "六档，廉价只有招待所一种，其他都有两种以上的风格")
	for i in [3, 4, 5]:
		for k in ["price", "pull", "days", "points"]:
			check(Sim.TIERS[i][k] > Sim.TIERS[i - 1][k], "%s的 %s 比低一档高" % [Sim.TIERS[i].name, k])
	check(Sim.TIERS[0].points < Sim.TIERS[1].points and Sim.TIERS[1].points < Sim.TIERS[2].points and Sim.TIERS[1].cond < Sim.TIERS[2].cond, "廉价在破旧和简装之间")
	var lot8: Dictionary = {"rooms": 20, "lot": 8}
	check(Sim.new().renovation_cost(lot8, "hostel") * 4 == Sim.new().renovation_cost(lot8, "clean"), "廉价的装修费是最便宜简装的四分之一")
	var b = start(2, 1, 900000)
	var h1: Dictionary = b.player()
	var at := func(tier: int) -> float:
		h1.grade = tier
		h1.style = {0: "", 1: "hostel", 2: "nordic", 3: "business", 4: "luxe", 5: "grand"}[tier]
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
	for w in 53:
		h.policy.cleaners = Sim.min_cleaners(h) + 2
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
	h.mood = 95.0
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
	check(end.bad[0] < Sim.MOOD_BAD and end.good[0] > end.mid[0] + 10.0, "工资福利好，心情就好；又累又少给钱，心情很差")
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


func _managed() -> void:
	print("— 替业主管理")
	var a = start(7, 0, 300000)
	run(a, 5)
	midday(a)
	var lot := 6 if a.lot_user(6).is_empty() else 7
	var cash := int(a.s.co.cash)
	a.s.event = {"kind": "manage", "day": int(a.s.day), "t": 0.4, "lot": lot, "base": 0.04, "bonus": 0.1, "who": "两兄弟", "title": "", "text": "", "options": ["", "", ""]}
	a.answer(0)
	var h: Dictionary = a.mine()[1]
	check(h.managed and int(a.s.co.cash) == cash and a.own().size() == 1, "接下代管，自己不用出钱")
	check(not a.renovate(h) and not a.install("bed", [0], h) and not a.can_buy(h), "业主的楼不能翻修、加装或买卖")
	var owner := int(h.cash)
	run(a, 1)
	var fee0: float = a.s.last_report.week.fees
	check(fee0 > 0.0 and int(h.cash) != owner, "店里的收支走业主的钱，我们每周记管理费 ¥%d" % fee0)
	var total := 0.0
	for i in 20:
		run(a, 1)
		if a.mine().size() < 2:
			break
		total += a.s.last_report.week.fees
	check(total > 3000.0 and a.mine().size() == 2, "20 周一共赚管理费 ¥%d" % total)
	check(float(h.fee_due) < total * 0.45, "管理费每 30 天到账一次")
	h.cash = -500000
	var credit: float = a.s.credit
	run(a, 1)
	check(a.mine().size() == 1 and a.s.credit < credit and a.s.over == "", "业主的钱亏光，合同结束，信用下降")
	var offers := 0
	for sd in 12:
		var g = start(sd, 0, 200000)
		for i in 104:
			var res: String = g.advance()
			while res == "event":
				if g.s.event.kind == "manage":
					offers += 1
				res = g.resolve(Sim.default_choice(g.s.event) if g.s.event.kind in QUIET else 0)
			if res == "over":
				break
	check(offers >= 10, "两年里平均有 %.1f 位业主找上门" % (offers / 12.0))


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
			var v: float = g.live_cash(g.own()[0]) if not g.own().is_empty() else 0.0
			if calm and not g.own().is_empty() and absf(v - was) > 3.0:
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
	match r.randi() % 24:
		0: g.expand(r.randi() % Sim.LOTS.size(), crew(g, 6, r.randf() < 0.8), {"style": Sim.STYLES.keys()[r.randi() % 4], "sign": "测试"} if r.randf() < 0.6 else {})
		1: g.transfer()
		2: g.hire(["desk", "cleaners", "tech"][r.randi() % 3])
		3: g.fire(["desk", "cleaners", "tech"][r.randi() % 3])
		4: g.hire_manager(g.candidates()[r.randi() % 3])
		5:
			if not h.mgr.is_empty() and not h.managed:
				g.fire_manager()
		6: g.renovate(h, ([""] + Sim.STYLES.keys())[r.randi() % (Sim.STYLES.size() + 1)]) if g.live_cash() > 500000 else null
		7: g.install(Sim.GEAR.keys()[r.randi() % 5], range(r.randi_range(1, int(h.rooms))))
		8, 9, 10:
			var p: Dictionary = h.policy.duplicate()
			p.weekday = r.randi_range(150, 420)
			p.ota = r.randi() % 3
			p.member = r.randi() % 3
			p.maint = r.randi() % 3
			p.overbook = r.randi() % 4 * 5
			p.auto = r.randf() < 0.5
			p.pay = r.randi() % 4
			g.toggle_perk(Sim.PERKS.keys()[r.randi() % 4])
			g.apply_star(r.randi_range(3, 5))
			g.set_policy(p)
		11: g.borrow(mini(50000, g.credit_line()), r.randf() < 0.5)
		12: g.repay(0) if not g.s.co.loans.is_empty() else null
		13: g.buy_building(true)
		14: g.start_floor()
		15: g.start_lift()
		16:
			g.service()
			g.advertise(Sim.ADS.keys()[r.randi() % 3])
		17: g.quit_managed() if r.randf() < 0.1 else null
		18: g.sell_asset(int(g.s.assets[0].id)) if not g.s.assets.is_empty() else null
		_: g.open_hotel()
