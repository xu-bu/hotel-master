extends SceneTree
## 长局跑数：开连锁、渠道、翻修、加装、代管哪条路划算。
## godot --headless --path . -s tools/chain.gd -- 局数 周数 起始地段 [只跑名字里含这个词的]
## 名字带“装修”的只有从空楼（如地段 3）开始才有用，接手的店不能换风格
const Sim = preload("res://sim/sim.gd")

const STRATS := {
	"只守一家": {},
	"有钱就开店": {"expand": true},
	"借钱开店": {"expand": true, "borrow": true},
	"借钱开店+代管": {"expand": true, "borrow": true, "manage": true},
	"一家+代管": {"manage": true},
	"少曝光": {"ota": 0},
	"多曝光": {"ota": 2},
	"会员95折": {"member": 1},
	"会员加推广": {"member": 2},
	"签协议": {"corp": 0},
	"协议先讲价": {"corp": 1},
	"加装全套": {"gear": ["bed", "ac", "quiet", "smart", "kids"]},
	"加装床垫空调": {"gear": ["bed", "ac"]},
	"装修北欧": {"full": "nordic", "cash": 40000000},
	"装修商务": {"full": "business", "cash": 40000000},
	"装修轻奢": {"full": "luxe", "cash": 40000000},
	"装修新中式": {"full": "chinese", "cash": 40000000},
	"装修顶奢": {"full": "grand", "cash": 40000000},
	"装修度假": {"full": "garden", "cash": 40000000},
	"不装修（同样多钱）": {"cash": 40000000},
	"少给工资": {"pay": 0},
	"多给工资": {"pay": 2},
	"包吃住": {"perks": ["meal", "dorm"]},
	"讲租金": {"lease": 0},
	"签三年": {"lease": 1},
}


func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var games := int(a[0])
	var weeks := int(a[1])
	var lot := int(a[2])
	for k in STRATS:
		if a.size() > 3 and not a[3] in k:
			continue
		var worth: Array = []
		var ends := {}
		var shops := 0
		var own := 0
		var occ := 0.0
		var second := []
		for g in games:
			var sim = play(g + 1, lot, STRATS[k], weeks)
			ends[sim.s.over] = int(ends.get(sim.s.over, 0)) + 1
			worth.append(sim.sale_value() - float(STRATS[k].get("cash", 0)) if sim.s.over in ["", "closed"] else 0.0)
			shops += sim.mine().size()
			own += sim.own().size()
			occ += sim.s.history[-1].occ
			for i in sim.s.history.size():
				if sim.s.history[i].hotels > 1:
					second.append(i + 1)
					break
		worth.sort()
		second.sort()
		print("%d %s 身家中位 %s（%s 到 %s） 店 %.1f（自己的 %.1f） 第二家店：第 %s 周 结局 %s" % [lot, k.rpad(9, "　"), Sim.money(worth[games / 2]), Sim.money(worth[0]), Sim.money(worth[-1]), shops / float(games), own / float(games), second[second.size() / 2] if not second.is_empty() else "-", ends])
	quit()


static func play(game_seed: int, lot_id: int, st: Dictionary, weeks: int):
	var sim = Sim.new()
	sim.new_game(game_seed)
	sim.choose_lot(lot_id, Sim.least_crew(Sim.LOTS[lot_id]), _build(lot_id, st))
	sim.open_hotel()
	sim.s.co.cash += int(st.get("cash", 0))
	for w in weeks:
		for h in sim.mine():
			_care(sim, h, st)
		if st.get("expand", false):
			_expand(sim, st)
		var res: String = sim.advance()
		while res == "event":
			res = sim.resolve(_pick(sim, st))
		if res == "over":
			break
	return sim


static func _care(sim, h: Dictionary, st: Dictionary) -> void:
	h.policy.ota = st.get("ota", 1)
	h.policy.member = st.get("member", 0)
	h.policy.pay = st.get("pay", 1)
	h.perks = st.get("perks", []).duplicate()
	if not h.mgr.is_empty() or h.managed:
		return
	if not h.hist.is_empty():
		var rec: Dictionary = h.hist[-1]
		h.mult = clampf(float(h.mult) + (0.04 if rec.occ > 0.85 else (-0.04 if rec.occ < 0.68 else 0.0)), 0.75, 1.4)
	h.policy.weekday = int(minf(sim.fair_price(h) * h.mult, sim.cap_of(h)))
	h.policy.weekend = int(minf(sim.fair_price(h) * h.mult * 1.05, sim.cap_of(h)))
	h.policy.overbook = int(h.rooms) / 20
	if h.fatigue > 60 and sim.staff("cleaners", h) + sim.hiring("cleaners", h) < Sim.min_cleaners(h) + 2:
		sim.hire("cleaners", h)
	elif h.fatigue < 3 and sim.staff("cleaners", h) > Sim.min_cleaners(h):
		sim.fire("cleaners", h)
	for i in Sim.min_cleaners(h) - sim.staff("cleaners", h) - sim.hiring("cleaners", h):
		sim.hire("cleaners", h)
	for role in ["desk", "tech"]:  # 房间多的店，前台和维修工招够
		if sim.staff(role, h) + sim.hiring(role, h) < Sim.need_staff(role, h):
			sim.hire(role, h)
	if not h.open:
		sim.open_hotel(h)
	var cash := int(sim.s.co.cash)
	if h.wear > 55 and not sim.has_job("service", h) and cash > 12000:
		sim.service(h)
	if h.cond < 58 and h.reno == 0 and cash > sim.renovation_cost(h) + 25000:
		sim.renovate(h)
	for k in st.get("gear", []):
		if not h.gear.has(k) and cash > Sim.gear_cost(k, int(h.rooms)) + 40000:
			sim.install(k, range(int(h.rooms)), h)


static func _expand(sim, st: Dictionary) -> void:
	if sim.own().size() >= 6 or sim.s.history.size() < 13:
		return
	var best := -1
	for lot in Sim.city_lots(sim.s.city):
		if sim.lot_user(int(lot.id)).is_empty() and int(lot.id) != 4 and int(lot.rooms) < 50 and (best < 0 or lot.rooms > Sim.LOTS[best].rooms):
			best = int(lot.id)
	if best < 0:
		return
	var who: Array = sim.candidates()
	who.sort_custom(func(a, b): return a.price + a.care > b.price + b.care)
	var c := Sim.least_crew(Sim.LOTS[best])
	c.merge({"cleaners": c.cleaners + 1, "mgr": who[0]}, true)
	var gap: int = 60000 - sim.cash_after_signing(Sim.LOTS[best], c, _build(best, st))
	if gap > 0 and st.get("borrow", false) and sim.credit_line() >= gap:
		sim.borrow(gap)
		gap = 0
	if gap <= 0:
		sim.expand(best, c, _build(best, st))


## 空楼要选风格，默认最便宜的一种
static func _build(lot: int, st: Dictionary) -> Dictionary:
	return {"style": st.get("full", "clean"), "sign": Sim.LOTS[lot].name} if Sim.LOTS[lot].get("bare", false) else {}


static func _pick(sim, st: Dictionary) -> int:
	var e: Dictionary = sim.s.event
	match e.kind:
		"deal", "sale", "soft", "prepay", "feud": return Sim.default_choice(e)
		"corp": return st.get("corp", 2)
		"manage": return 0 if st.get("manage", false) else 2
		"lease": return st.get("lease", 2)
		"stay": return 0
	return 0
