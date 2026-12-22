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
		for k in PROBE:
			var st: Dictionary = PROBE[k].duplicate(true)
			st.merge({"service": true, "adapt": true, "overbook": 5})
			strats[k] = st
	for lot in Sim.LOTS:
		if only >= 0 and int(lot.id) != only:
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
			for g in games:
				var sim = play(g + 1, int(lot.id), strats[k], weeks)
				if sim.s.over == "bankrupt":
					dead += 1
				worth.append(sim.sale_value() if sim.s.over == "" else 0.0)
				lived += sim.s.history.size()
				for rec in sim.s.history:
					occ += rec.occ
					rat += rec.rating
					adr += rec.adr
					n += 1
			worth.sort()
			print("  %-8s 破产 %3d%%  净值中位 %8s  入住 %2d%%  均价 %3d  评分 %.2f  平均撑 %d 周" % [k, dead * 100 / games, Sim.money(worth[games / 2]), int(occ / n * 100), int(adr / n), rat / n, lived / games])
	quit()


static func play(game_seed: int, lot_id: int, st: Dictionary, weeks: int):
	var sim = Sim.new()
	sim.new_game(game_seed)
	sim.choose_lot(lot_id)
	var h: Dictionary = sim.player()
	# 对照实验：只改一个条件
	for k in st.get("set", {}):
		h[k] = st.set[k]
	h.cash += int(st.get("cash", 0))
	var mult: float = st.get("price", 1.0)
	for w in weeks:
		var p: Dictionary = h.policy.duplicate()
		var fair: float = sim.fair_price(h)
		if st.get("adapt", false) and sim.s.history.size() > 0:
			var rec: Dictionary = sim.s.history[-1]
			if rec.occ > 0.85: mult += 0.04
			elif rec.occ < 0.68: mult -= 0.04
			mult = clampf(mult, 0.75, 1.4)
			if h.fatigue > 60: p.cleaners = mini(3, p.cleaners + 1)
			elif h.fatigue < 3: p.cleaners -= 1
		p.weekday = int(fair * mult)
		p.weekend = int(fair * mult * 1.05)
		p.overbook = st.get("overbook", 0)
		p.maint = st.get("maint", 1)
		if st.get("staff", true):
			p.desk = 1
			p.cleaners = maxi(p.cleaners, sim.min_cleaners(h) + int(st.get("cleaners", 0)))
		sim.set_policy(p)
		if st.get("staff", true):
			sim.open_hotel()
		if st.has("reno") and h.cond < st.reno and h.reno == 0 and h.cash > sim.renovation_cost(h) + 25000:
			sim.renovate()
		if st.get("service", false) and h.wear > 55 and h.cash > 12000:
			sim.service()
		var res: String = sim.advance()
		while res == "event":
			res = sim.resolve(0)
		if res == "over":
			break
	return sim
