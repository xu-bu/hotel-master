extends SceneTree
## 批量自动跑局，找"一招鲜"。用法：godot --headless -s tools/batch.gd -- [局数] [周数] [地段编号，可省略]
const Sim = preload("res://sim/sim.gd")

# cleaners 是在最少配置之外多招几个人；staff 为 false 表示完全不雇人
const STRATS := {
	"不雇人": {"staff": false},
	"低价冲量": {"price": 0.8},
	"高价": {"price": 1.25},
	"不保养": {"maint": 0},
	"基准": {"service": true},
	"只多招人": {"cleaners": 1, "service": true},
	"只好保养": {"maint": 2, "service": true},
	"多招人+好保养": {"cleaners": 1, "maint": 2, "service": true},
	"认真调价": {"service": true, "adapt": true, "overbook": 5},
	"认真+好保养": {"service": true, "adapt": true, "overbook": 5, "maint": 2},
	"认真+翻修": {"service": true, "adapt": true, "overbook": 5, "reno": 58},
	"认真+好保养+翻修": {"service": true, "adapt": true, "overbook": 5, "maint": 2, "reno": 62},
	"常翻修不保养": {"service": true, "adapt": true, "overbook": 5, "maint": 0, "reno": 65},
}


# 长期发展路线：godot ... -- 局数 周数 地段 grow
const GROW := {
	"一直租": {},
	"先查再买破产资产": {"deal": "check"},
	"不查就买破产资产": {"deal": "blind"},
	"攒钱买楼": {"buy": true},
	"借钱买楼": {"buy": true, "borrow": true},
	"买楼再加盖": {"buy": true, "floors": true},
	"借满一路加盖": {"buy": true, "borrow": true, "floors": true, "greedy": true},
	"一年期借钱加盖": {"buy": true, "borrow": true, "floors": true, "greedy": true, "short": true},
}


# 对照实验用同一套经营方法，每次只改一个条件
const PROBE := {
	"现状": {},
	"启动资金多 5 万": {"cash": 50000},
	"相当于有电梯": {"set": {"floors": 2}},
	"租金降 20%": {"set": {"rent": 23600}},
	"房间状态 58→75": {"set": {"cond": 75.0, "wear": 25.0}},
	"只有 12 间房": {"set": {"rooms": 12}},
	"租金 24000": {"set": {"rent": 24000}},
	"租金 22000": {"set": {"rent": 22000}},
	"租金 24000 房况 64": {"set": {"rent": 24000, "cond": 64.0, "wear": 36.0}},
	"租金 22000 房况 62": {"set": {"rent": 22000, "cond": 62.0, "wear": 38.0}},
}


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var games := int(args[0]) if args.size() > 0 else 30
	var weeks := int(args[1]) if args.size() > 1 else 52
	var only := int(args[2]) if args.size() > 2 else -1
	var strats: Dictionary = STRATS
	if args.size() > 3:
		strats = {}
		var source: Dictionary = GROW if args[3] == "grow" else PROBE
		for k in source:
			var st: Dictionary = source[k].duplicate(true)
			st.merge({"service": true, "adapt": true, "overbook": 5, "reno": 58})
			strats[k] = st
	var probe = Sim.new()
	probe.new_game(1)
	for lot in Sim.LOTS:
		if only >= 0 and int(lot.id) != only:
			continue
		if probe.cash_after_signing(lot) < 0:  # 开局的钱签不下来
			continue
		print("\n== %s %d 间 租金 %d" % [lot.area, lot.rooms, lot.rent])
		for k in strats:
			var dead := 0
			var worth: Array = []
			var occ := 0.0
			var rat := 0.0
			var adr := 0.0
			var n := 0
			var lived := 0
			var fore := 0
			var bought := 0
			var floors := 0
			var rooms := 0
			for g in games:
				var sim = play(g + 1, int(lot.id), strats[k], weeks)
				if sim.s.over == "bankrupt":
					dead += 1
				elif sim.s.over == "foreclosed":
					fore += 1
				bought += 1 if sim.player().owned else 0
				floors += int(sim.player().floors)
				rooms += int(sim.player().rooms)
				worth.append(sim.sale_value() if sim.s.over == "" else 0.0)
				lived += sim.s.history.size()
				for rec in sim.s.history:
					occ += rec.occ
					rat += rec.rating
					adr += rec.adr
					n += 1
			worth.sort()
			print("  %-8s 破产 %3d%%  净值中位 %8s  入住 %2d%%  均价 %3d  评分 %.2f  平均撑 %d 周%s" % [k, dead * 100 / games, Sim.money(worth[games / 2]), int(occ / n * 100), int(adr / n), rat / n, lived / games, "" if args.size() < 4 else "  被收回 %d%%  买楼 %d%%  平均 %.1f 层 %.0f 间" % [fore * 100 / games, bought * 100 / games, floors / float(games), rooms / float(games)]])
	quit()


## 招到需要的人数，开头几天等人到齐就开业
static func staff_up(sim, cleaners: int) -> void:
	var h: Dictionary = sim.player()
	for i in sim.min_desk(h) - sim.staff("desk") - sim.hiring("desk"):
		sim.hire("desk")
	for i in cleaners - sim.staff("cleaners") - sim.hiring("cleaners"):
		sim.hire("cleaners")
	if sim.staff("cleaners") > cleaners:
		sim.fire("cleaners")
	if int(h.policy.maint) == 2 and sim.staff("tech") + sim.hiring("tech") == 0:
		sim.hire("tech")
	var guard := 0
	while not h.open and guard < 6 and sim.s.over == "":
		if sim.open_hotel():
			break
		sim.begin_day()
		sim.end_day()
		guard += 1


static func _grow(sim, h: Dictionary, st: Dictionary) -> void:
	var months: int = sim.TERMS[0] if st.get("short", false) else sim.TERM_MONTHS
	var spare := 25000 if st.get("greedy", false) else 60000
	if st.get("buy", false) and not h.owned:
		var gap: int = sim.cash_to_buy(h) + spare - int(sim.s.co.cash)
		if gap > 0 and st.get("borrow", false) and sim.credit_line(months) >= gap:
			sim.borrow(gap, months)
		if int(sim.s.co.cash) >= sim.cash_to_buy(h) + spare:
			sim.buy_building()
	if st.get("floors", false) and h.owned:
		var lift_next: bool = not h.lift and (int(h.floors) >= 3 or (not h.build.is_empty() and h.build.stage == "wait_lift"))
		var need: int = (sim.LIFT_COST if lift_next else sim.floor_cost(h)) + spare
		if int(sim.s.co.cash) < need and st.get("borrow", false) and sim.credit_line(months) >= need - int(sim.s.co.cash):
			sim.borrow(need - int(sim.s.co.cash), months)
		if int(sim.s.co.cash) >= need:
			if lift_next:
				sim.start_lift()
			else:
				sim.start_floor()


## 破产资产默认不买。"deal" 为 "check"：先查，有赚头才买；"blind"：不查直接买
static func _pick(sim, st: Dictionary) -> int:
	var e: Dictionary = sim.s.event
	if e.kind != "deal":
		return Sim.default_choice(e) if e.kind in ["corp", "lease", "sale", "soft", "prepay", "feud"] + Sim.SABOTAGE + Sim.LUCK else 0
	var no: int = e.options.size() - 1
	var rich: bool = int(sim.s.co.cash) - int(e.price) >= 40000
	match st.get("deal", ""):
		"check":
			if e.has("fee"):
				return 0 if rich else no
			return 0 if rich and sim.asset_value(e) > e.price * 1.05 else no
		"blind":
			return 1 if rich else no
	return no


static func play(game_seed: int, lot_id: int, st: Dictionary, weeks: int):
	var sim = Sim.new()
	sim.new_game(game_seed)
	sim.choose_lot(lot_id)
	var h: Dictionary = sim.player()
	# 对照实验：只改一个条件
	for k in st.get("set", {}):
		h[k] = st.set[k]
	sim.s.co.cash += int(st.get("cash", 0))
	var mult: float = st.get("price", 1.0)
	var extra := 0
	for w in weeks:
		var p: Dictionary = h.policy.duplicate()
		var fair: float = sim.fair_price(h)
		if st.get("adapt", false) and sim.s.history.size() > 0:
			var rec: Dictionary = sim.s.history[-1]
			if rec.occ > 0.85: mult += 0.04
			elif rec.occ < 0.68: mult -= 0.04
			mult = clampf(mult, 0.75, 1.4)
			if h.fatigue > 60: extra = mini(4, extra + 1)
			elif h.fatigue < 3: extra = maxi(0, extra - 1)
		p.weekday = int(fair * mult)
		p.weekend = int(fair * mult * 1.05)
		p.overbook = int(sim.player().rooms) * int(st.get("overbook", 0)) / 100  # 策略里写的是百分比
		p.maint = st.get("maint", 1)
		sim.set_policy(p)
		if st.get("staff", true):
			var want: int = sim.min_cleaners(h) + int(st.get("cleaners", 0)) + extra
			staff_up(sim, want)
		_grow(sim, h, st)
		for a in sim.s.assets:
			sim.sell_asset(a.id)
		if st.has("reno") and h.cond < st.reno and h.reno == 0 and sim.s.co.cash > sim.renovation_cost(h) + 25000:
			sim.renovate()
		if st.get("service", false) and h.wear > 55 and not sim.has_job("service") and sim.s.co.cash > 12000:
			sim.service()
		var res: String = sim.advance()
		while res == "event":
			res = sim.resolve(_pick(sim, st))
		if res == "over":
			break
	return sim
