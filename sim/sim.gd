extends RefCounted
## 模拟核心。和界面完全分开，而且是确定性的：同一个种子加同样的操作，结果一定相同。
## 全部状态都在字典 s 里，可以直接存档。玩家和对手走同一套 _simulate_day 规则。
##
## 实时播放：begin_day() 在一天开始时算好这一天，并记下每件事发生的时刻（h.board 和 h.flow）。
## 界面把 s.clock 从 0 推到 1，照着时刻播放，走完后调用 end_day()。
## 批量跑局用 advance() / resolve()，走的是同一套规则。
## 时间不会为事件停下：事件有期限，过期就按最后一个选项（不处理）执行。

const START_CASH := 180000
const SEGMENTS := ["business", "family"]
const SEG_NAME := {"business": "商务客", "family": "家庭客"}
const WEEKDAY := ["周一", "周二", "周三", "周四", "周五", "周六", "周日"]

# 需求
const BASE_DEMAND := {"business": 40.0, "family": 30.0}
const DOW := {
	"business": [1.15, 1.25, 1.25, 1.15, 0.8, 0.55, 0.75],
	"family": [0.65, 0.65, 0.7, 0.8, 1.45, 1.7, 1.05],
}
const PRICE_SCALE := {"business": 95.0, "family": 62.0}
const RATING_WEIGHT := {"business": 0.8, "family": 1.0}
const NO_SHOW := {"business": 0.09, "family": 0.05}
const OUTSIDE := 1.35  # 城里其他酒店的吸引力

# 成本
const COMMISSION := 0.16
const CLEANER_WEEK := 1500
const DESK_WEEK := 1700
const FIXED_WEEK := 1100
const UTIL_ROOM_WEEK := 75
const SUPPLY_NIGHT := 42
const MAINT_COST := [0, 40, 70]  # 每间房每周
const MAINT_COND := [-0.20, -0.07, -0.02]  # 每天的装修状态变化。保养只能让房子旧得慢，变新要靠翻修
const MAINT_WEAR := [0.55, 0.30, 0.14]  # 每天的设备老化
const TECH_WEEK := 1000  # 好保养要专门雇 1 名兼职维修工
const HIRE_COST := 800
const ROOMS_PER_CLEANER := 12  # 最少配置：每 12 间房至少 1 名客房员工，外加 1 名前台
const FIRE_COST := 1200
const INSPECT_COST := 500
const SERVICE_COST := 4000
const RENO_ROOM_COST := 2800  # 翻修：每间房的费用
const RENO_DAYS := 14  # 工期两周，期间一半房间不能卖
const RENO_COND := 88.0
const CREDIT_SHARE := 0.4  # 商务客挂账比例，30 天后才到账
const CREDIT_DAYS := 30

# 清洁：每个客房员工按时（14 点前）能打扫的间数，和全天最多能打扫的间数
const CLEAN_ON_TIME := 6.0
const CLEAN_MAX := 11.0
const OWNER_ON_TIME := 2.0
const OWNER_MAX := 4.0

# 银行
const DSCR_MIN := 1.2  # 连续两个月低于它，银行收回贷款
const TERM_MONTHS := 36  # 经营贷款期限
const MORTGAGE_MONTHS := 180
const MORTGAGE_LTV := 0.70
const FLOAT_SPREAD := 0.015  # 浮动利率 = 基准 + 1.5%，每月跟着变
const FIXED_SPREAD := 0.030  # 固定利率 = 基准 + 3%，签约时锁定

# 买楼和扩建（只有自己的楼才能扩建）
const PRICE_MONTHS := 48  # 楼价 = 月租 × 48 × 经济周期
const OWNER_TAX_YEAR := 0.015  # 房产税和建筑保险，每年占楼价的比例
const FLOOR_ROOM_COST := 34000
const PERMIT_FEE := 8000
const FOUNDATION_COST := 220000
const LIFT_COST := 180000
const LIFT_DAYS := 21
const LIFT_WEEK := 420  # 维保、年检和电费
const LIFT_REQUIRED := 4  # 到这个层数必须有电梯，否则新楼层验收不过

# 各种动作要几天完成
const HIRE_DAYS := 2
const EVENT_DAYS := 2  # 事件最多等两天
const INSPECT_DAYS := 1
const SERVICE_DAYS := 2
const ROLE_NAME := {"desk": "前台", "cleaners": "客房员工", "tech": "维修工"}

const LOTS := [
	{"id": 0, "area": "老城区", "max_floors": 3, "foundation": 3, "cap": 340, "name": "梧桐里 7 号", "rooms": 10, "floors": 2, "rent": 17500, "business": -0.25, "family": 0.15, "level": 0.92, "cond": 62, "x": 0.22, "y": 0.30, "note": "便宜、有味道，但设备旧"},
	{"id": 1, "area": "市中心", "max_floors": 5, "foundation": 3, "cap": 520, "name": "中山路 118 号", "rooms": 10, "floors": 2, "rent": 31500, "business": 0.35, "family": 0.3, "level": 1.16, "cond": 78, "x": 0.50, "y": 0.42, "note": "谁都愿意来，单间租金最贵"},
	{"id": 2, "area": "商务区", "max_floors": 8, "foundation": 4, "cap": 500, "name": "金融街 26 号", "rooms": 12, "floors": 2, "rent": 34500, "business": 0.6, "family": -0.45, "level": 1.12, "cond": 80, "x": 0.70, "y": 0.26, "note": "工作日满房，周末冷清"},
	{"id": 3, "area": "景区", "max_floors": 3, "foundation": 3, "cap": 440, "name": "湖滨道 3 号", "rooms": 12, "floors": 2, "rent": 29000, "business": -0.6, "family": 0.6, "level": 1.05, "cond": 72, "x": 0.27, "y": 0.70, "note": "周末和旺季赚钱，淡季难熬"},
	{"id": 4, "area": "火车站", "max_floors": 6, "foundation": 4, "cap": 310, "name": "站前街 55 号", "rooms": 18, "floors": 3, "rent": 24000, "business": 0.05, "family": 0.0, "level": 0.86, "cond": 62, "x": 0.55, "y": 0.74, "note": "房间多，没电梯，3 楼客人会抱怨"},
	{"id": 5, "area": "机场", "max_floors": 4, "foundation": 3, "cap": 370, "name": "空港路 9 号", "rooms": 16, "floors": 2, "rent": 33000, "business": 0.2, "family": -0.2, "level": 0.93, "cond": 74, "x": 0.84, "y": 0.64, "note": "商务客多，需求比较平稳"},
]

const RIVAL_TYPES := {
	"low": "低价型", "high": "高端型", "follow": "跟随型", "chance": "机会型",
}
const RIVAL_NAMES := ["云栖酒店", "锦程旅馆", "望江楼", "橡树客栈", "晨光酒店", "半岛小筑"]

var s: Dictionary = {}


# ---------- 随机数：每一天、每个用途各有独立的随机流，玩家的操作不会改变城市的命运 ----------

func _rng(day: int, stream: int) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = int(s.seed) * 1000003 + day * 9176 + stream * 7919 + 17
	return r


static func _poisson(r: RandomNumberGenerator, mean: float) -> int:
	var limit := exp(-mean)
	var k := 0
	var p := r.randf()
	while p > limit:
		k += 1
		p *= r.randf()
	return k


# ---------- 开局 ----------

func new_game(game_seed: int) -> void:
	s = {
		"version": 1, "seed": game_seed, "day": 0, "clock": 1.0, "over": "", "over_text": "", "final_worth": 0,
		"hotels": [], "event": {}, "queue": [], "week_open": false,
		"calendar": [], "calendar_until": 0,
		"history": [], "timeline": [], "last_report": {},
		"rival_lag": [], "rival_gap": 0, "rival_count": 0,
		"econ": [], "credit": 50.0, "news": [],
	}
	_extend_calendar()
	_extend_econ()


## 旧版本的存档缺少新字段，用默认值补上
func migrate() -> void:
	var fresh := {"clock": 1.0, "queue": [], "econ": [], "credit": 50.0, "news": []}
	for k in fresh:
		if not s.has(k):
			s[k] = fresh[k]
	_extend_econ()
	for h in s.hotels:
		var blank := _make_hotel(LOTS[h.lot], h.name, h.player)
		for k in blank:
			if not h.has(k):
				h[k] = blank[k]
		for k in blank.wk:
			if not h.wk.has(k):
				h.wk[k] = blank.wk[k]
	for rec in s.history:
		if not rec.has("op"):
			rec.op = rec.profit
	if not s.last_report.is_empty():
		for k in _blank_week():
			if not s.last_report.week.has(k):
				s.last_report.week[k] = 0.0


func opening_cost(lot: Dictionary) -> int:
	return 2500 * int(lot.rooms) + 12000


func deposit(lot: Dictionary) -> int:
	return int(lot.rent) * 2


func choose_lot(lot_id: int) -> void:
	var lot: Dictionary = LOTS[lot_id]
	var h := _make_hotel(lot, "我的酒店", true)
	h.cash = START_CASH - deposit(lot) - opening_cost(lot) - int(lot.rent)
	s.hotels = [h]
	_spawn_rival()
	_note("在%s租下%s，剩余现金 ¥%s" % [lot.area, lot.name, money(h.cash)])


func _make_hotel(lot: Dictionary, title: String, is_player: bool) -> Dictionary:
	var fair := fair_price_of(float(lot.level), float(lot.cond))
	return {
		"name": title, "player": is_player, "lot": int(lot.id), "rooms": int(lot.rooms), "floors": int(lot.floors),
		"rent": int(lot.rent), "cash": 0, "cond": float(lot.cond), "wear": 100.0 - float(lot.cond),
		"known_wear": -1, "known_wear_day": -1, "dirty": 0, "occupied": 0, "late": 0, "fatigue": 20.0,
		"open": not is_player, "reno": 0,
		"owned": false, "jobs": [], "board": [], "flow": [], "tech": 0,
		"loans": [], "dscr": 0.0, "dscr_bad": 0, "op_days": [],
		"lift": false, "lift_days": 0, "lift_wear": 0.0, "lift_broken": 0, "build": {}, "foundation": int(lot.foundation), "broken": 0, "broken_days": 0, "neg_days": 0, "opened": int(s.day),
		"receivables": [], "wages_due": 0.0, "util_due": 0.0, "reviews": [], "quotes": [],
		"policy": {
			"weekday": int(round(fair / 5.0) * 5), "weekend": int(round(fair * 1.05 / 5.0) * 5),
			"surge": 10, "discount": 10, "overbook": 0, "cleaners": 0, "desk": 0, "maint": 1,
		},
		"wk": _blank_week(), "type": "",
	}


func _blank_week() -> Dictionary:
	return {
		"nights": 0, "capacity": 0, "revenue": 0.0, "commission": 0.0, "wages": 0.0, "rent": 0.0,
		"supplies": 0.0, "utilities": 0.0, "maint": 0.0, "fixed": 0.0, "other": 0.0, "interest": 0.0, "capex": 0.0,
		"noshow": 0, "walked": 0, "late": 0, "turned_away": 0, "score": 0.0, "scored": 0,
		"business": 0, "family": 0, "days": [], "complaints": {},
	}


func _spawn_rival() -> void:
	var r := _rng(int(s.day), 90)
	var free: Array = []
	for lot in LOTS:
		if s.hotels.is_empty() or int(lot.id) != int(s.hotels[0].lot):
			free.append(lot)
	var lot: Dictionary = free[r.randi() % free.size()]
	var h := _make_hotel(lot, RIVAL_NAMES[r.randi() % RIVAL_NAMES.size()], false)
	h.type = ["low", "high", "follow", "chance"][r.randi() % 4]
	h.cash = START_CASH - deposit(lot) - opening_cost(lot) - int(lot.rent)
	h.policy.maint = {"low": 0, "high": 2, "follow": 1, "chance": 1}[h.type]
	h.policy.cleaners = min_cleaners(h)
	h.policy.desk = 1
	h.tech = 1 if h.type == "high" else 0
	s.hotels.append(h)
	s.rival_lag = []
	s.rival_count = int(s.rival_count) + 1


# ---------- 查询 ----------

func player() -> Dictionary:
	return s.hotels[0]


func rival() -> Dictionary:
	return s.hotels[1] if s.hotels.size() > 1 else {}


static func has_stairs_problem(h: Dictionary) -> bool:
	return int(h.floors) >= 3 and (not h.lift or int(h.lift_broken) > 0)


static func min_desk(h: Dictionary) -> int:
	return int(ceil(int(h.rooms) / 30.0))


static func min_cleaners(h: Dictionary) -> int:
	return int(ceil(int(h.rooms) / float(ROOMS_PER_CLEANER)))


static func has_min_staff(h: Dictionary) -> bool:
	return int(h.policy.desk) >= min_desk(h) and int(h.policy.cleaners) >= min_cleaners(h)


## 好保养要有维修工才算数，没有就按普通保养算
static func upkeep(h: Dictionary) -> int:
	return mini(int(h.policy.maint), 1 if int(h.tech) == 0 else 2)


static func wages_week(h: Dictionary) -> int:
	return int(h.policy.cleaners) * CLEANER_WEEK + int(h.policy.desk) * DESK_WEEK + int(h.tech) * TECH_WEEK


func week_no() -> int:
	return int(s.day) / 7 + 1


static func money(v: float) -> String:
	var n := int(round(absf(v)))
	var t := str(n)
	var out := ""
	while t.length() > 3:
		out = "," + t.right(3) + out
		t = t.left(t.length() - 3)
	return ("-" if v <= -0.5 else "") + t + out


static func fair_price_of(level: float, cond: float) -> float:
	return 335.0 * level * (0.62 + 0.45 * cond / 100.0)


func fair_price(h: Dictionary) -> float:
	return fair_price_of(float(LOTS[h.lot].level), float(h.cond))


## 近 90 天滑动平均。新店有 12 条"默认 3.9 分"垫底，所以前期评分变化快。
func rating(h: Dictionary) -> float:
	var total := 3.9 * 12.0
	var n := 12.0
	for b in h.reviews:
		if int(b[0]) > int(s.day) - 90:
			total += float(b[1])
			n += float(b[2])
	return total / n


func receivable_total(h: Dictionary) -> float:
	var t := 0.0
	for x in h.receivables:
		t += float(x[1])
	return t


func net_worth() -> float:
	var h := player()
	return float(h.cash) + receivable_total(h) + (building_value(h) if h.owned else float(deposit(LOTS[h.lot]))) - debt(h) - float(h.wages_due) - float(h.util_due)


## 转让费：过去 13 周平均周利润的 26 倍，再按评分打折或加价。不满 13 周按不满的周数打折。
func goodwill() -> float:
	var n: int = mini(13, s.history.size())
	if n == 0:
		return 0.0
	var total := 0.0
	for i in n:
		total += float(s.history[s.history.size() - 1 - i].profit)
	var r := rating(player())
	return maxf(0.0, total / 13.0 * 26.0 * clampf(0.4 + (r - 3.0) * 0.6, 0.2, 1.3))


func sale_value() -> float:
	return net_worth() + goodwill()


func debt(h: Dictionary) -> float:
	var t := 0.0
	for x in h.loans:
		t += float(x.left)
	return t


## 楼的市价，随经济周期波动。加盖和电梯只能收回一部分成本。
func building_value(h: Dictionary) -> float:
	var lot: Dictionary = LOTS[h.lot]
	var extra: float = maxi(0, int(h.floors) - int(lot.floors)) * per_floor(h) * FLOOR_ROOM_COST * 0.8
	if h.lift:
		extra += LIFT_COST * 0.6
	return (int(lot.rent) * PRICE_MONTHS + extra) * (1.0 + 0.22 * econ(int(s.day)))


static func per_floor(h: Dictionary) -> int:
	return int(LOTS[h.lot].rooms) / int(LOTS[h.lot].floors) - (1 if h.lift else 0)


## 每周的场地成本：租金，或者自有楼的房产税和保险
func rent_week(h: Dictionary) -> float:
	if h.owned:
		return int(LOTS[h.lot].rent) * PRICE_MONTHS * OWNER_TAX_YEAR / 52.0
	return float(h.rent) * 7.0 / 30.0


static func monthly_payment(amount: float, year_rate: float, months: int) -> float:
	var m := maxf(0.0001, year_rate / 12.0)
	return amount * m / (1.0 - pow(1.0 + m, -months))


func debt_service(h: Dictionary) -> float:
	var t := 0.0
	for x in h.loans:
		t += monthly_payment(x.left, x.rate, x.months)
	return t


## 过去 13 周平均每周的经营利润（不算利息和一次性支出）。不满 13 周按不满的打折。
func operating_week() -> float:
	var n: int = mini(13, s.history.size())
	var total := 0.0
	for i in n:
		total += float(s.history[-1 - i].op)
	return total / 13.0


## 还能借多少经营贷款：看经营利润、信用，以及自有楼的抵押空间
func credit_line() -> int:
	var h := player()
	if s.history.size() < 13:
		return 0
	var by_profit := maxf(0.0, operating_week() * 52.0) * (0.7 + float(s.credit) / 100.0)
	var room := by_profit - debt(h)
	if h.owned:
		room = maxf(room, building_value(h) * MORTGAGE_LTV - debt(h))
	# 银行也会算还款能力，不会借到一借就违约
	var op_month := maxf(0.0, operating_week() * 30.0 / 7.0)
	var spare := op_month / 1.35 - debt_service(h)
	var by_dscr := spare / monthly_payment(1.0, loan_rate(true), TERM_MONTHS)
	return maxi(0, int(minf(room, by_dscr) / 10000.0) * 10000)


func borrow(amount: int, fixed: bool) -> bool:
	if amount <= 0 or amount > credit_line():
		return false
	var h := player()
	_add_loan(h, "经营贷款", amount, fixed, TERM_MONTHS)
	h.cash = int(h.cash) + amount
	_note("借了 ¥%s，%s利率 %.1f%%" % [money(amount), "固定" if fixed else "浮动", h.loans[-1].rate * 100.0])
	return true


func _add_loan(h: Dictionary, title: String, amount: float, fixed: bool, months: int) -> void:
	h.loans.append({"name": title, "left": float(amount), "rate": loan_rate(fixed), "fixed": fixed, "months": months, "since": int(s.day)})


## 提前还清一笔贷款
func repay(index: int) -> bool:
	var h := player()
	var x: Dictionary = h.loans[index]
	if float(h.cash) < float(x.left):
		return false
	h.cash = int(round(float(h.cash) - float(x.left)))
	_note("提前还清%s ¥%s" % [x.name, money(x.left)])
	h.loans.remove_at(index)
	if h.loans.is_empty():
		h.dscr_bad = 0
	return true


# ---------- 买楼 ----------

func down_payment(h: Dictionary) -> int:
	return int(building_value(h) * (1.0 - MORTGAGE_LTV))


## 买楼时退回租房押金，所以要拿出的现金是首付减押金
func cash_to_buy(h: Dictionary) -> int:
	return down_payment(h) - deposit(LOTS[h.lot])


## 买下后预计的偿债能力。低于 1.2 银行不批。
func dscr_after_buying(h: Dictionary) -> float:
	var op := (operating_week() + rent_week(h) - int(LOTS[h.lot].rent) * PRICE_MONTHS * OWNER_TAX_YEAR / 52.0) * 30.0 / 7.0
	return op / (debt_service(h) + monthly_payment(building_value(h) * MORTGAGE_LTV, loan_rate(true), MORTGAGE_MONTHS))


func can_buy() -> bool:
	var h := player()
	return not h.owned and int(h.cash) >= cash_to_buy(h) and s.history.size() >= 13 and dscr_after_buying(h) >= 1.35


func buy_building(fixed: bool) -> bool:
	if not can_buy():
		return false
	var h := player()
	var price := building_value(h)
	h.cash = int(h.cash) - cash_to_buy(h)
	_add_loan(h, "买楼贷款", price * MORTGAGE_LTV, fixed, MORTGAGE_MONTHS)
	h.owned = true
	_note("买下整栋楼，楼价 ¥%s，首付 ¥%s" % [money(price), money(down_payment(h))])
	return true


# ---------- 加盖和电梯 ----------

func floor_cost(h: Dictionary) -> int:
	return per_floor(h) * FLOOR_ROOM_COST + PERMIT_FEE + (FOUNDATION_COST if int(h.floors) >= int(h.foundation) else 0)


## 为什么现在不能加盖；空字符串表示可以
func floor_blocker() -> String:
	var h := player()
	if not h.owned:
		return "租来的楼不能加盖，要先买下来"
	if not h.build.is_empty() or int(h.lift_days) > 0 or int(h.reno) > 0:
		return "正在施工，完工后才能再动工"
	if int(h.floors) >= int(LOTS[h.lot].max_floors):
		return "已经到城市规划的限高（%d 层）" % int(LOTS[h.lot].max_floors)
	if int(h.cash) < floor_cost(h):
		return "现金不够"
	return ""


## 申请加盖一层：先付审批费，等审批，再施工
func start_floor() -> bool:
	if floor_blocker() != "":
		return false
	var h := player()
	var r := _rng(int(s.day), 71)
	_capex(h, PERMIT_FEE)
	h.build = {"stage": "permit", "days": 0, "span": 1.0, "cost": floor_cost(h) - PERMIT_FEE, "delayed": false}
	_stage(h, "permit", r.randi_range(1, 3) * 7, false)
	_note("申请加盖第 %d 层" % (int(h.floors) + 1))
	return true


func _stage(h: Dictionary, stage: String, days: int, at_dawn: bool) -> void:
	h.build.stage = stage
	h.build.days = days if at_dawn else days + 1
	h.build.span = float(days) if at_dawn else _span(days)


func lift_blocker() -> String:
	var h := player()
	if h.lift:
		return "已经有电梯"
	if not h.owned:
		return "租来的楼不能装电梯，要先买下来"
	if int(h.lift_days) > 0 or int(h.reno) > 0 or (not h.build.is_empty() and h.build.stage != "wait_lift"):
		return "正在施工，完工后才能再动工"
	if int(h.cash) < LIFT_COST:
		return "现金不够"
	return ""


## 装电梯：每层占掉一间房做电梯井
func start_lift() -> bool:
	if lift_blocker() != "":
		return false
	var h := player()
	_capex(h, LIFT_COST)
	h.lift_days = LIFT_DAYS + 1
	_note("开始装电梯，花费 ¥%s" % money(LIFT_COST))
	return true


func _capex(h: Dictionary, amount: float) -> void:
	h.cash = int(round(float(h.cash) - amount))
	h.wk.capex = float(h.wk.capex) + amount


## 每天推进工程
func _build_day(h: Dictionary, day: int) -> void:
	if int(h.lift_days) > 0:
		h.lift_days = int(h.lift_days) - 1
		if int(h.lift_days) == 0:
			h.rooms = int(h.rooms) - int(h.floors)
			h.lift = true
			h.lift_wear = 5.0
			h.dirty = mini(int(h.dirty), int(h.rooms))
			h.occupied = mini(int(h.occupied), int(h.rooms))
			_note("电梯装好了，每层少一间房，现在 %d 间" % h.rooms)
			if not h.build.is_empty() and h.build.stage == "wait_lift":
				_finish_floor(h)
	if h.build.is_empty() or h.build.stage == "wait_lift":
		return
	h.build.days = int(h.build.days) - 1
	if int(h.build.days) > 0:
		return
	var r := _rng(day, 72)
	if h.build.stage == "permit":
		if r.randf() < 0.15:
			h.build = {}
			_note("加盖申请被驳回，可以重新申请")
			s.news.append("加盖申请被驳回，审批费不退。可以重新申请。")
			return
		_capex(h, h.build.cost)
		_stage(h, "work", r.randi_range(4, 6) * 7, true)
		_note("审批通过，开始施工，付工程款 ¥%s" % money(h.build.cost))
		s.news.append("加盖审批通过，已经开工，付了工程款 ¥%s。" % money(h.build.cost))
	elif not h.build.delayed and r.randf() < 0.35:
		var more := float(h.build.cost) * r.randf_range(0.10, 0.25)
		var weeks := r.randi_range(1, 3)
		_capex(h, more)
		h.build.delayed = true
		_stage(h, "work", weeks * 7, true)
		_note("施工延期 %d 周，超支 ¥%s" % [weeks, money(more)])
		s.news.append("施工出了问题：延期 %d 周，多花 ¥%s。" % [weeks, money(more)])
	elif int(h.floors) + 1 >= LIFT_REQUIRED and not h.lift:
		h.build.stage = "wait_lift"
		_note("新楼层盖好了，但没有电梯，验收不通过")
		s.news.append("新楼层盖好了，但 %d 层楼必须有电梯，验收不通过，暂时不能用。" % (int(h.floors) + 1))
	else:
		_finish_floor(h)


func _finish_floor(h: Dictionary) -> void:
	h.floors = int(h.floors) + 1
	h.foundation = maxi(int(h.foundation), int(h.floors))
	h.rooms = int(h.rooms) + per_floor(h)
	h.build = {}
	_note("第 %d 层开放，现在 %d 间房" % [h.floors, h.rooms])
	s.news.append("第 %d 层通过验收，现在有 %d 间房。" % [h.floors, h.rooms])
	if h.open and not has_min_staff(h):
		h.open = false
		s.news.append("房间变多，人手低于最少配置，酒店停业。请马上招人。")
		_note("加盖后人手不足，酒店停业")


# ---------- 每月还款 ----------

func _bank_month(h: Dictionary, day: int) -> void:
	if h.loans.is_empty():
		return
	var service := debt_service(h)
	var keep: Array = []
	for x in h.loans:
		var pay := monthly_payment(x.left, x.rate, x.months)
		var interest: float = x.left * x.rate / 12.0
		_flow(h, 10.5, -pay, "还%s" % x.name)
		h.cash = int(round(float(h.cash) - pay))
		x.left = float(x.left) - (pay - interest)
		x.months = int(x.months) - 1
		if not x.fixed:
			x.rate = loan_rate(false)
		if int(x.months) > 0 and float(x.left) > 1.0:
			keep.append(x)
	h.loans = keep
	s.credit = minf(100.0, float(s.credit) + 1.5)
	# 偿债能力 = 近 90 天平均每月的经营利润 ÷ 每月还款
	if h.op_days.size() >= 60:
		var total := 0.0
		for x in h.op_days:
			total += float(x)
		h.dscr = total / h.op_days.size() * 30.0 / maxf(1.0, service)
		if float(h.dscr) < DSCR_MIN:
			h.dscr_bad = int(h.dscr_bad) + 1
			s.credit = maxf(0.0, float(s.credit) - 8.0)
			_note("偿债能力 %.2f，低于 1.2" % h.dscr)
			if int(h.dscr_bad) >= 2:
				s.over = "foreclosed"
				s.over_text = "偿债能力连续两个月低于 1.2，银行收回了贷款。"
				s.final_worth = int(round(minf(net_worth(), 0.0)))
				_note("银行收回贷款")
			else:
				s.news.append("偿债能力只有 %.2f，低于 1.2。下个月再不达标，银行会收回贷款，游戏结束。" % h.dscr)
		else:
			h.dscr_bad = 0


func fixed_cost_week(h: Dictionary) -> float:
	return rent_week(h) + wages_week(h) + FIXED_WEEK \
		+ UTIL_ROOM_WEEK * int(h.rooms) + MAINT_COST[upkeep(h)] * int(h.rooms)


func _extend_calendar() -> void:
	while int(s.calendar_until) < int(s.day) + 70:
		var start := int(s.calendar_until)
		var r := _rng(start, 50)
		# 每四周左右一次活动，日期和影响由种子决定
		var d := start + r.randi_range(3, 22)
		var kinds := [
			{"name": "行业展会", "seg": "business", "mult": 1.8, "len": 3},
			{"name": "音乐节", "seg": "family", "mult": 1.7, "len": 2},
			{"name": "城市马拉松", "seg": "family", "mult": 1.6, "len": 2},
			{"name": "医学年会", "seg": "business", "mult": 1.7, "len": 3},
			{"name": "暴雨预警", "seg": "all", "mult": 0.55, "len": 3},
			{"name": "地铁检修停运", "seg": "all", "mult": 0.7, "len": 4},
		]
		var k: Dictionary = kinds[r.randi() % kinds.size()]
		s.calendar.append({"name": k.name, "seg": k.seg, "mult": k.mult, "start": d, "end": d + int(k.len) - 1})
		s.calendar_until = start + 28


func events_on(day: int) -> Array:
	var out: Array = []
	for e in s.calendar:
		if day >= int(e.start) and day <= int(e.end):
			out.append(e)
	return out


func upcoming_events(days: int) -> Array:
	var out: Array = []
	for e in s.calendar:
		if int(e.end) >= int(s.day) and int(e.start) < int(s.day) + days:
			out.append(e)
	return out


## 经济周期：繁荣、放缓、衰退、复苏循环。每个阶段多长由种子决定，玩家看不到确切时间。
func _extend_econ() -> void:
	while s.econ.is_empty() or int(s.econ[-1].day) < int(s.day) + 400:
		var i: int = s.econ.size()
		var r := _rng(i, 81)
		if i == 0:
			s.econ.append({"day": 0, "level": 0.0, "turn": 1 if r.randf() < 0.6 else 3})
			continue
		var prev: Dictionary = s.econ[-1]
		var turn := (int(prev.turn) + 1) % 4 if i > 1 else int(prev.turn)
		# turn 1 = 繁荣顶点，2 = 放缓，3 = 衰退谷底，0 = 复苏
		var level: float = [0.0, r.randf_range(0.6, 1.0), 0.0, -r.randf_range(0.6, 1.0)][turn]
		s.econ.append({"day": int(prev.day) + r.randi_range(110, 210), "level": level, "turn": turn})


## 经济水平，-1（最差）到 1（最好）
func econ(day: int) -> float:
	var d := maxi(0, day)
	for i in range(1, s.econ.size()):
		if d < int(s.econ[i].day):
			var a: Dictionary = s.econ[i - 1]
			var b: Dictionary = s.econ[i]
			return lerpf(a.level, b.level, float(d - int(a.day)) / (int(b.day) - int(a.day)))
	return float(s.econ[-1].level)


func base_rate(day: int) -> float:
	return 0.075 + 0.025 * econ(day - 56)


func loan_rate(fixed: bool) -> float:
	var credit_bonus := (float(s.credit) - 50.0) / 50.0 * 0.01
	return base_rate(int(s.day)) + (FIXED_SPREAD if fixed else FLOAT_SPREAD) - credit_bonus


## 公开的经济信号，带噪音。企业差旅预算会提前约 8 周反映变化，利率则会晚约 8 周。
func signals() -> Array:
	var week := int(s.day) / 7
	var out: Array = []
	for x in [["企业差旅预算", 56, 0.18, 61], ["来访游客", 14, 0.22, 62]]:
		var now := econ(week * 7 + int(x[1])) + _rng(week, x[3]).randfn(0.0, x[2])
		var was := econ(week * 7 + int(x[1]) - 56) + _rng(week - 8, x[3]).randfn(0.0, x[2])
		out.append({"name": x[0], "level": now, "change": now - was})
	return out


## 城市景气：每 8 周一个随机水平，中间平滑过渡。由种子决定，玩家只能从需求变化里感觉到。
func climate(day: int) -> float:
	var block := day / 56
	var a := _rng(block, 80).randf_range(0.9, 1.11) if block > 0 else 1.0
	var b := _rng(block + 1, 80).randf_range(0.9, 1.11)
	return lerpf(a, b, (day % 56) / 56.0)


func demand_mean(day: int, seg: String) -> float:
	var year := float(day % 364) / 364.0 * TAU
	var season := 1.0
	if seg == "family":
		season = 1.0 + 0.28 * sin(year - 0.4)
	else:
		season = 1.0 + 0.10 * sin(year + 1.2)
	var m: float = BASE_DEMAND[seg] * DOW[seg][day % 7] * season * climate(day)
	m *= 1.0 + (0.24 if seg == "business" else 0.15) * econ(day)
	for e in events_on(day):
		if e.seg == seg or e.seg == "all":
			m *= float(e.mult)
	return m


func _utility(h: Dictionary, seg: String, price: float, hot: bool) -> float:
	var u: float = LOTS[h.lot][seg]
	u += RATING_WEIGHT[seg] * (rating(h) - 4.0) * 1.6
	u -= (price - 300.0) / PRICE_SCALE[seg]
	u += (float(h.cond) - 70.0) / 100.0
	# 地段的房价上限：再高就几乎没人来，和房间好坏无关。有活动时上限会高一些
	var cap: float = LOTS[h.lot].cap * (1.3 if hot else 1.0)
	u -= maxf(0.0, price - cap) / 18.0
	if has_stairs_problem(h):
		u -= (0.35 if seg == "family" else 0.12) * (int(h.floors) - 2)
	# 房间多的酒店更容易被看到，但增长比房间数慢
	u += 0.8 * log(float(h.rooms) / float(LOTS[h.lot].rooms))
	return u


func is_hot(day: int) -> bool:
	for e in events_on(day):
		if float(e.mult) > 1.0:
			return true
	return false


func is_weekend(day: int) -> bool:
	return day % 7 == 4 or day % 7 == 5


## 预测某天的入住率。带误差，越远越不准；同一天看到的预测不会乱跳。
func forecast(h: Dictionary, day: int) -> Dictionary:
	var base: float = h.policy.weekend if is_weekend(day) else h.policy.weekday
	var r := _rng(day, 60)
	var ahead: int = maxi(0, day - int(s.day))
	var spread := 0.06 + 0.015 * ahead
	var expected := 0.0
	if not h.open:
		return {"occ": 0.0, "low": 0.0, "high": 0.0}
	for seg in SEGMENTS:
		var mine := exp(_utility(h, seg, base, is_hot(day)))
		var total := mine + exp(OUTSIDE)
		for o in s.hotels:
			if not is_same(o, h) and o.open:
				var op: float = o.policy.weekend if is_weekend(day) else o.policy.weekday
				total += exp(_utility(o, seg, op, is_hot(day)))
		expected += demand_mean(day, seg) * mine / total * (1.0 - NO_SHOW[seg])
	var occ := expected / float(sellable(h)) * (1.0 + r.randfn(0.0, spread))
	return {"occ": clampf(occ, 0.0, 1.3), "low": clampf(occ - spread * 1.6, 0.0, 1.0), "high": clampf(occ + spread * 1.6, 0.0, 1.0)}


## 经营规则：按当天早上的预测自动涨价或降价
func price_on(h: Dictionary, day: int) -> int:
	var base: float = h.policy.weekend if is_weekend(day) else h.policy.weekday
	var occ: float = forecast(h, day).occ
	if occ > 0.85:
		base *= 1.0 + int(h.policy.surge) / 100.0
	elif occ < 0.5:
		base *= 1.0 - int(h.policy.discount) / 100.0
	return int(round(base))


# ---------- 玩家操作 ----------

## 改经营规则（房价、涨降价、超售、保养档位）。明天起生效，不花钱。人数要用 hire / fire。
func set_policy(p: Dictionary) -> void:
	var h := player()
	var keep := {"desk": h.policy.desk, "cleaners": h.policy.cleaners}
	h.policy = p.duplicate()
	h.policy.merge(keep, true)


func staff(role: String) -> int:
	var h := player()
	return int(h.tech) if role == "tech" else int(h.policy[role])


func hiring(role: String) -> int:
	var n := 0
	for j in player().jobs:
		if j.kind == "hire" and j.role == role:
			n += 1
	return n


## 招一个人，几天后到岗
func hire(role: String) -> void:
	_pay(player(), HIRE_COST)
	_job("hire", "招%s" % ROLE_NAME[role], HIRE_DAYS, role)


## 辞退一个人，立刻生效
func fire(role: String) -> bool:
	var h := player()
	if staff(role) <= 0:
		return false
	_pay(h, FIRE_COST)
	_add_staff(h, role, -1)
	_note("辞退 1 名%s" % ROLE_NAME[role])
	if h.open and not has_min_staff(h):
		h.open = false
		_note("人手低于最少配置，酒店停业")
	return true


func _add_staff(h: Dictionary, role: String, n: int) -> void:
	if role == "tech":
		h.tech = int(h.tech) + n
	else:
		h.policy[role] = int(h.policy[role]) + n


## 现在是开局后的第几天（小数）
func now() -> float:
	return int(s.day) - 1 + float(s.clock)


## 计时任务，从点下去那一刻算起，正好 days 天后完成。
func _job(kind: String, title: String, days: int, role := "") -> void:
	player().jobs.append({"kind": kind, "name": title, "role": role, "end": now() + days, "span": float(days)})


func _span(days: int) -> float:
	return days + 1.0 - float(s.clock)


func has_job(kind: String) -> bool:
	for j in player().jobs:
		if j.kind == kind:
			return true
	return false


## 完成到点的任务。界面每帧调用，批量跑局每天一早调用。
func finish_jobs(h: Dictionary) -> void:
	var keep: Array = []
	for j in h.jobs:
		if float(j.end) > now() + 0.0001:
			keep.append(j)
			continue
		match j.kind:
			"hire":
				_add_staff(h, j.role, 1)
				_note("新来 1 名%s" % ROLE_NAME[j.role])
				s.news.append("新招的%s到岗了。" % ROLE_NAME[j.role])
			"inspect":
				h.known_wear = int(round(h.wear))
				h.known_wear_day = int(s.day)
				s.news.append("检查完成：热水设备老化 %d / 100。" % h.known_wear)
			"service":
				h.wear = minf(float(h.wear), 12.0)
				h.known_wear = int(round(h.wear))
				h.known_wear_day = int(s.day)
				_calm_boiler(h)
				_note("保养了热水设备")
				s.news.append("热水设备保养好了。")
	h.jobs = keep


## 每天一早推进翻修
func _reno_day(h: Dictionary) -> void:
	if int(h.reno) > 0:
		h.reno = int(h.reno) - 1
		if int(h.reno) == 0:
			h.cond = RENO_COND
			if h.player:
				_note("翻修完工")
				s.news.append("翻修完工，房间焕然一新。")


## 界面用：所有进行中的事，剩余天数和进度
func progress_list() -> Array:
	var h := player()
	var c := float(s.clock)
	var out: Array = []
	for j in h.jobs:
		out.append({"name": j.name, "left": float(j.end) - now(), "span": j.span})
	if int(h.reno) > 0:
		out.append(_site("翻修", "一半房间停售", h.reno - c, RENO_DAYS))
	if int(h.lift_days) > 0:
		out.append(_site("装电梯", "四分之一房间停售", h.lift_days - c, LIFT_DAYS))
	if not h.build.is_empty():
		var n := int(h.floors) + 1
		match h.build.stage:
			"permit": out.append({"name": "第 %d 层：等审批" % n, "left": h.build.days - c, "span": h.build.span})
			"work": out.append({"name": "第 %d 层：施工%s，四分之一房间停售" % [n, "（已延期）" if h.build.delayed else ""], "left": h.build.days - c, "span": h.build.span})
			"wait_lift": out.append({"name": "第 %d 层：等电梯装好才能验收" % n, "left": -1.0, "span": 1.0})
	return out


## 下单当天还没动工，第二天一早才开始算工期
func _site(title: String, effect: String, left: float, days: int) -> Dictionary:
	return {"name": "%s，%s" % [title, "明早开工" if left > days else effect], "left": minf(left, days), "span": float(days)}


## 开业。人手没达到最少配置就开不了，返回 false，界面上按钮是灰的。
func open_hotel() -> bool:
	var h := player()
	if h.open or not has_min_staff(h):
		return h.open
	h.open = true
	_note("酒店开业，明天起接待客人")
	return true


func inspect() -> void:
	_pay(player(), INSPECT_COST)
	_job("inspect", "检查热水设备", INSPECT_DAYS)


func service() -> void:
	_pay(player(), SERVICE_COST)
	_job("service", "保养热水设备", SERVICE_DAYS)


func renovation_cost(h: Dictionary) -> int:
	return RENO_ROOM_COST * int(h.rooms)


## 翻修分两批做，工期内一半房间停售。施工中不能再次开始。
func renovate() -> bool:
	var h := player()
	if int(h.reno) > 0 or int(h.lift_days) > 0 or not h.build.is_empty():
		return false
	_start_reno(h)
	_note("开始翻修，花费 ¥%s，工期两周" % money(renovation_cost(h)))
	return true


func _start_reno(h: Dictionary) -> void:
	_pay(h, renovation_cost(h))
	h.reno = RENO_DAYS + 1


## 今天能卖的房间数
static func sellable(h: Dictionary) -> int:
	var shut := 0
	if int(h.reno) > 0:
		shut = int(h.rooms) / 2
	elif int(h.lift_days) > 0 or (not h.build.is_empty() and h.build.stage == "work"):
		shut = int(ceil(int(h.rooms) / 4.0))
	return int(h.rooms) - shut


func retire() -> void:
	s.final_worth = int(round(sale_value()))
	s.over = "retired"
	s.over_text = "你把酒店转让了出去，带着 ¥%s 离开。" % money(s.final_worth)
	_note("转让酒店，最终净资产 ¥%s" % money(s.final_worth))


## 热水设备修好后，之前的抱怨不再当成预警（周报里照样统计）
func _calm_boiler(h: Dictionary) -> void:
	h.wk.warm_fixed = int(h.wk.complaints.get("warm", 0))


func _pay(h: Dictionary, amount: float) -> void:
	h.cash = int(round(float(h.cash) - amount))
	h.wk.other = float(h.wk.other) + amount


func _note(text: String) -> void:
	s.timeline.append({"week": week_no(), "text": text})


# ---------- 推进时间 ----------

## 算好新的一天。之后 s.day 已经是下一天，正在播放的是 s.day - 1。
func begin_day() -> void:
	if not s.week_open:
		s.week_open = true
		for h in s.hotels:
			h.wk = _merge_other(h.wk)
	for h in s.hotels:
		finish_jobs(h)
		_reno_day(h)
		_build_day(h, int(s.day))
	_simulate_day()
	s.clock = 0.0


## 一天播放完。返回 "week"（周结算完成）/ "over" / ""。
func end_day() -> String:
	s.clock = 1.0
	if s.over != "":
		return "over"
	if int(s.day) % 7 == 0:
		_close_week()
		return "over" if s.over != "" else "week"
	return ""


## 过期没处理的事件，按最后一个选项执行。界面每帧调用。返回被自动处理的事件标题。
func expire_event() -> String:
	if s.event.is_empty() or event_left() > 0.0:
		return ""
	var title: String = s.event.title
	answer(s.event.options.size() - 1)
	return title


## 处理事件。返回 true 表示又冒出了新的事件。
func answer(choice: int) -> bool:
	var e: Dictionary = s.event
	s.event = {}
	_apply_choice(player(), e, choice)
	if s.event.is_empty() and not s.queue.is_empty():
		s.event = s.queue.pop_front()
	return not s.event.is_empty()


## 批量跑局用：直接推进到本周结束，或者停在事件上。返回 "event" / "week" / "over"。
func advance() -> String:
	if s.over != "":
		return "over"
	if not s.event.is_empty():
		return "event"
	while true:
		begin_day()
		if not s.event.is_empty() and s.over == "":
			return "event"
		var res := end_day()
		if res != "":
			return res
	return "week"


func resolve(choice: int) -> String:
	if answer(choice):
		return "event"
	var res := end_day()
	return res if res != "" else advance()


## 开新的一周时，保留玩家在回合之间花的钱，让它算进这一周的账
func _merge_other(old: Dictionary) -> Dictionary:
	var w := _blank_week()
	w.other = old.other
	w.capex = old.capex
	return w


func _simulate_day() -> void:
	var day := int(s.day)
	_extend_calendar()
	_extend_econ()
	var prices: Array = []
	var caps: Array = []
	var booked: Array = []
	for h in s.hotels:
		prices.append(price_on(h, day))
		caps.append(int(floor(sellable(h) * (1.0 + int(h.policy.overbook) / 100.0) + 0.001)))
		booked.append({"business": 0, "family": 0})

	# 1. 客人选酒店：按吸引力的概率选，不是最高分拿走全部
	var r := _rng(day, 1)
	var queue: Array = []
	for seg in SEGMENTS:
		for i in _poisson(r, demand_mean(day, seg)):
			queue.append([r.randf(), seg, r.randf()])
	queue.sort_custom(func(a, b): return a[0] < b[0])
	var weights := {}
	for seg in SEGMENTS:
		var w: Array = []
		for i in s.hotels.size():
			w.append(exp(_utility(s.hotels[i], seg, prices[i], is_hot(day))) if s.hotels[i].open else 0.0)
		weights[seg] = w
	for g in queue:
		var seg: String = g[1]
		var total := exp(OUTSIDE)
		for i in s.hotels.size():
			total += float(weights[seg][i])
		var roll: float = g[2] * total
		for i in s.hotels.size():
			roll -= float(weights[seg][i])
			if roll < 0.0:
				if booked[i].business + booked[i].family < caps[i]:
					booked[i][seg] += 1
				else:
					s.hotels[i].wk.turned_away += 1
				break

	# 2. 每家酒店过完这一天
	for i in s.hotels.size():
		_hotel_day(s.hotels[i], day, prices[i], booked[i], _rng(day, 10 + i))

	s.day = day + 1

	if s.over != "":
		_close_week()
		return

	# 3. 破产判断
	for h in s.hotels.duplicate():
		if int(h.cash) < 0:
			h.neg_days += 1
		else:
			h.neg_days = 0
		if h.neg_days >= 3:
			if h.player:
				s.over = "bankrupt"
				s.over_text = "现金连续 3 天为负，酒店破产。"
				s.final_worth = int(round(minf(0.0, net_worth())))
				_note("现金连续 3 天为负，破产")
				_close_week()
				return
			_note("%s 破产关门" % h.name)
			s.hotels.erase(h)
			s.rival_gap = 5
			s.rival_lag = []


func _hotel_day(h: Dictionary, day: int, price: int, booked: Dictionary, r: RandomNumberGenerator) -> void:
	var w: Dictionary = h.wk
	var rooms := int(h.rooms)
	var cash_before := int(h.cash)
	h.flow = []

	# 未到店
	var arrive := {"business": 0, "family": 0}
	for seg in SEGMENTS:
		for i in int(booked[seg]):
			if r.randf() < NO_SHOW[seg]:
				w.noshow += 1
			else:
				arrive[seg] += 1
	var arrivals: int = arrive.business + arrive.family

	# 清洁：昨晚住过的房要在 14 点前打扫完
	var eff := 1.0 - 0.45 * maxf(0.0, float(h.fatigue) - 40.0) / 60.0
	var staff := int(h.policy.cleaners)
	var on_time := int(floor((staff * CLEAN_ON_TIME + OWNER_ON_TIME) * eff))
	var most := int(floor((staff * CLEAN_MAX + OWNER_MAX) * eff))
	var dirty := int(h.dirty)
	var cleaned := mini(dirty, most)
	var ready := maxi(0, sellable(h) - maxi(0, dirty - on_time))
	var for_sale := sellable(h)
	var usable := maxi(0, for_sale - (dirty - cleaned))
	var housed := mini(arrivals, usable)
	var over := arrivals - housed
	var late := clampi(housed - ready, 0, housed)
	var load_ratio := float(cleaned) / maxf(1.0, staff * 9.0 + 3.0)
	h.fatigue = clampf(float(h.fatigue) + (load_ratio - 0.72) * 13.0, 0.0, 100.0)

	# 被拒的客人按比例分摊到两个客群
	var stay := {"business": arrive.business, "family": arrive.family}
	for i in over:
		if stay.business > 0 and (stay.family == 0 or r.randf() < float(stay.business) / (stay.business + stay.family)):
			stay.business -= 1
		else:
			stay.family -= 1

	# 收入和变动成本
	var revenue := float(housed * price)
	var fee := revenue * COMMISSION
	var credit: float = stay.business * price * CREDIT_SHARE * (1.0 - COMMISSION)
	h.cash = int(round(float(h.cash) + revenue - fee - credit - housed * SUPPLY_NIGHT))
	if credit > 0.0:
		h.receivables.append([day + CREDIT_DAYS, credit])
	w.revenue += revenue
	w.commission += fee
	w.supplies += housed * SUPPLY_NIGHT
	w.nights += housed
	w.capacity += for_sale
	w.late += late
	w.walked += over
	w.business += stay.business
	w.family += stay.family

	# 固定成本：每天计提，按各自的日子付现金
	var wages := wages_week(h) / 7.0
	var util := UTIL_ROOM_WEEK * rooms / 7.0
	var maint: float = MAINT_COST[upkeep(h)] * rooms / 7.0
	h.wages_due += wages
	h.util_due += util + maint + FIXED_WEEK / 7.0
	w.wages += wages
	w.utilities += util
	w.maint += maint
	w.fixed += FIXED_WEEK / 7.0
	var site := rent_week(h) / 7.0
	w.rent += site
	if h.lift:
		h.util_due += LIFT_WEEK / 7.0
		w.fixed += LIFT_WEEK / 7.0
	if h.owned:
		h.util_due += site
	for x in h.loans:
		w.interest += float(x.left) * float(x.rate) / 365.0
	h.op_days.append(revenue - fee - housed * SUPPLY_NIGHT - wages - util - maint - FIXED_WEEK / 7.0 - site - (LIFT_WEEK / 7.0 if h.lift else 0.0))
	if h.op_days.size() > 90:
		h.op_days.pop_front()
	var age := day - int(h.opened) + 1
	if age % 14 == 0:
		_flow(h, 9.5, -float(h.wages_due), "发工资")
		h.cash = int(round(float(h.cash) - float(h.wages_due)))
		h.wages_due = 0.0
	if age % 7 == 0:
		_flow(h, 9.5, -float(h.util_due), "水电和杂费")
		h.cash = int(round(float(h.cash) - float(h.util_due)))
		h.util_due = 0.0
	if age % 30 == 0:
		if not h.owned:
			_flow(h, 10.0, -float(h.rent), "交租金")
			h.cash -= int(h.rent)
		_bank_month(h, day)
	var keep: Array = []
	for x in h.receivables:
		if int(x[0]) <= day:
			_flow(h, 11.0, float(x[1]), "企业账款到账")
			h.cash = int(round(float(h.cash) + float(x[1])))
		else:
			keep.append(x)
	h.receivables = keep

	# 设施老化
	if h.lift:
		h.lift_wear = minf(100.0, float(h.lift_wear) + 0.16)
		h.lift_broken = maxi(0, int(h.lift_broken) - 1)
	h.cond = clampf(float(h.cond) + MAINT_COND[upkeep(h)], 20.0, 95.0)
	h.wear = clampf(float(h.wear) + MAINT_WEAR[upkeep(h)], 0.0, 100.0)
	if int(h.broken) > 0:
		h.broken = int(h.broken) - 1
		h.broken_days += 1

	# 评价
	_reviews(h, day, price, stay, late, r)

	if h.player:
		_plan_rooms(h, day, dirty, cleaned, on_time, stay, price)
		_balance_flow(h, int(h.cash) - cash_before)
	h.dirty = (dirty - cleaned) + housed
	h.occupied = housed
	h.late = late
	w.days.append({"day": day, "price": price, "sold": housed, "late": late, "walked": over, "cash": int(h.cash)})

	_maybe_event(h, day, price, over, r)


# ---------- 一天的时刻表，给界面播放 ----------

func _flow(h: Dictionary, hour: float, cash: float, text: String) -> void:
	if h.player:
		h.flow.append({"t": hour / 24.0, "cash": cash, "text": text, "room": -1})


## 四舍五入的零头补在最后，保证一天播完时显示的现金和真实现金一致
func _balance_flow(h: Dictionary, delta: int) -> void:
	var total := 0.0
	for f in h.flow:
		total += float(f.cash)
	h.flow.append({"t": 0.99, "cash": delta - total, "text": "", "room": -1})


## 给每间房安排今天的退房、打扫和入住时刻。只用于展示，不影响经营结果。
func _plan_rooms(h: Dictionary, day: int, dirty: int, cleaned: int, on_time: int, stay: Dictionary, price: int) -> void:
	var r := _rng(day, 30)
	var rooms := int(h.rooms)
	var open_rooms := sellable(h)
	# 早上的状态接着昨晚
	var start: Array = []
	for b in h.board:
		start.append("on" if float(b["in"]) >= 0.0 else ("dirty" if b.s != "off" and float(b.clean) < 0.0 else "off"))
	start.resize(rooms)
	for i in rooms:
		if start[i] == null:
			start[i] = "off"
	if start.count("on") != int(h.occupied) or start.count("on") + start.count("dirty") != dirty:
		for i in rooms:
			start[i] = "on" if i < int(h.occupied) else ("dirty" if i < dirty else "off")
	var board: Array = []
	var todo: Array = []
	for i in rooms:
		var out := r.randf_range(8.0, 12.0) / 24.0 if start[i] == "on" else -1.0
		board.append({"s": start[i], "out": out, "clean": -1.0, "in": -1.0, "arrive": -1.0, "seg": "", "shut": i >= open_rooms})
		if start[i] != "off":
			todo.append(i)
	# 能卖的房先打扫，早退房的先打扫
	todo.sort_custom(func(a, b):
		if board[a].shut != board[b].shut:
			return board[b].shut
		return board[a].out < board[b].out)
	for k in mini(cleaned, todo.size()):
		var b: Dictionary = board[todo[k]]
		var hour := 0.0
		if k < on_time:
			hour = lerpf(9.5, 14.0, float(k + 1) / maxf(1.0, mini(on_time, cleaned)))
		else:
			hour = lerpf(14.6, 19.5, float(k - on_time + 1) / maxf(1.0, cleaned - on_time))
		b.clean = maxf(hour / 24.0, float(b.out) + 0.015)
	# 客人按到店时间分到最早准备好的房间
	var ready: Array = []
	for i in open_rooms:
		if board[i].s == "off" or float(board[i].clean) >= 0.0:
			ready.append(i)
	for i in range(ready.size() - 1, 0, -1):
		var j := r.randi() % (i + 1)
		var tmp: int = ready[i]
		ready[i] = ready[j]
		ready[j] = tmp
	ready.sort_custom(func(a, b): return int(float(board[a].clean) * 24.0 > 14.0) < int(float(board[b].clean) * 24.0 > 14.0))
	var guests: Array = []
	for seg in SEGMENTS:
		for i in int(stay[seg]):
			guests.append([r.randf_range(14.0, 22.0) / 24.0, seg])
	guests.sort_custom(func(a, b): return a[0] < b[0])
	for k in mini(guests.size(), ready.size()):
		var b: Dictionary = board[ready[k]]
		b.arrive = guests[k][0]
		b["in"] = maxf(float(guests[k][0]), float(b.clean) + 0.01)
		b.seg = guests[k][1]
		var net := price * (1.0 - COMMISSION) * (1.0 - (CREDIT_SHARE if b.seg == "business" else 0.0)) - SUPPLY_NIGHT
		h.flow.append({"t": b["in"], "cash": net, "text": "", "room": ready[k]})
	h.board = board


## 此刻显示的现金：真实现金减去今天还没发生的收支
func live_cash() -> float:
	var h := player()
	var c := float(h.cash)
	for f in h.flow:
		if float(f.t) > float(s.clock):
			c -= float(f.cash)
	return c


## 此刻某间房的状态：on 有客人 / dirty 没打扫 / off 空房 / shut 施工停用
func room_state(b: Dictionary) -> String:
	var c := float(s.clock)
	if float(b["in"]) >= 0.0 and c >= float(b["in"]):
		return "on"
	if float(b.clean) >= 0.0 and c >= float(b.clean):
		return "shut" if b.shut else "off"
	if b.s == "on" and c < float(b.out):
		return "on"
	if b.s == "off":
		return "shut" if b.shut else "off"
	return "dirty"


func _reviews(h: Dictionary, day: int, price: int, stay: Dictionary, late: int, r: RandomNumberGenerator) -> void:
	var n := 0
	var total := 0.0
	var fair := fair_price(h)
	var late_left := late
	var left: int = stay.business + stay.family
	for seg in SEGMENTS:
		for i in int(stay[seg]):
			var is_late := r.randf() < float(late_left) / maxf(1.0, left)
			left -= 1
			if is_late:
				late_left -= 1
			var score := 4.35 + (float(h.cond) - 70.0) / 45.0 + r.randfn(0.0, 0.45)
			var gripes: Array = []
			var over_price := (price - fair) / fair
			score -= clampf(over_price, -0.25, 0.8) * (1.6 if seg == "business" else 2.4)
			if over_price > 0.12:
				gripes.append("price")
			if is_late:
				score -= 1.3
				gripes.push_front("late")
			if sellable(h) < int(h.rooms):
				score -= 0.3
				if r.randf() < 0.25:
					gripes.append("noise")
			if int(h.broken) > 0:
				score -= 1.6
				gripes.push_front("water")
			elif float(h.wear) > 55.0 and r.randf() < 0.3:
				score -= 0.5
				gripes.push_front("warm")
			if float(h.cond) < 58.0:
				gripes.append("old")
			if float(h.fatigue) > 70.0:
				score -= 0.35
				gripes.append("dirty")
			if has_stairs_problem(h) and r.randf() < 1.0 - 2.0 / int(h.floors):
				score -= 0.7 if seg == "family" else 0.3
				gripes.append("stairs")
			score = clampf(score, 1.0, 5.0)
			h.wk.score += score
			h.wk.scored += 1
			if score < 4.0 and not gripes.is_empty():
				h.wk.complaints[gripes[0]] = int(h.wk.complaints.get(gripes[0], 0)) + 1
			# 不满意的客人更爱写评价
			if r.randf() < (0.55 if score < 3.0 else 0.25):
				n += 1
				total += round(score)
				if h.player:
					_quote(h, day, seg, int(round(score)), gripes, r)
	if n > 0:
		_add_reviews(h, day, total, n)


func _add_reviews(h: Dictionary, day: int, total: float, n: int) -> void:
	h.reviews.append([day, total, n])
	while not h.reviews.is_empty() and int(h.reviews[0][0]) <= day - 90:
		h.reviews.pop_front()


const QUOTES := {
	"late": ["下午两点到店，房间居然还没打扫好。", "拖着行李在前台等了一个多小时。", "说好 14 点入住，等到快四点。"],
	"water": ["没有热水，大冬天洗冷水澡。", "热水坏了也没人提前说一声。"],
	"warm": ["淋浴水忽冷忽热，洗到一半变凉。", "热水来得很慢，水压也小。"],
	"price": ["这个价钱可以住更好的。", "性价比不高，下次不来了。"],
	"old": ["房间旧了，墙角都起皮。", "床垫有点塌，家具也旧。"],
	"dirty": ["地上还有上一位客人的头发。", "员工看起来很累，打扫得很马虎。"],
	"stairs": ["没电梯，拖着箱子爬到三楼。", "带老人住三楼，爬楼太辛苦了。"],
	"noise": ["隔壁在装修，白天很吵。", "楼道里都是装修的灰。"],
	"good": ["干净舒服，位置方便。", "老板很热情，会再来。", "睡得很好，早上还帮忙叫车。", "这个价位很满意。"],
	"meh": ["还行，没什么特别的。", "中规中矩。"],
}


func _quote(h: Dictionary, day: int, seg: String, stars: int, gripes: Array, r: RandomNumberGenerator) -> void:
	var key := "good" if stars >= 4 else ("meh" if gripes.is_empty() else str(gripes[0]))
	var pool: Array = QUOTES[key]
	h.quotes.push_front({"day": day, "seg": seg, "stars": stars, "text": pool[r.randi() % pool.size()]})
	if h.quotes.size() > 12:
		h.quotes.pop_back()


# ---------- 必须由人决定的事件 ----------

func _maybe_event(h: Dictionary, day: int, price: int, over: int, r: RandomNumberGenerator) -> void:
	var e := {}
	# 每天的随机数个数固定，避免互相影响
	var roll_boiler := r.randf()
	var roll_quit := r.randf()
	var roll_lift := r.randf()
	if over > 0:
		var cost := int(over * (price * 1.5 + 80))
		e = {
			"kind": "walk", "count": over, "cost": cost, "title": "%d 位客人到店，没有房了" % over,
			"text": "他们有预订，但房间已经住满或者还没打扫出来。",
			"options": ["转去别的酒店，付房费和车费（¥%s）" % money(cost), "道歉退款，不赔偿（会有差评）"],
		}
	elif int(h.broken) == 0 and float(h.wear) > 60.0 and roll_boiler < (float(h.wear) - 60.0) / 40.0 * 0.07:
		e = {
			"kind": "boiler", "title": "热水设备坏了",
			"text": "设备老化太久，今天彻底罢工，全楼没有热水。",
			"options": ["今天急修，换新零件（¥9,000）", "先凑合修一下（¥2,500，停 2 天热水，还会再坏）", "暂时不修（一直没有热水）"],
		}
	elif int(h.broken) == 1:
		e = {
			"kind": "boiler", "title": "热水还没恢复",
			"text": "客人每天都在抱怨，评分正在下滑。",
			"options": ["今天急修，换新零件（¥9,000）", "先凑合修一下（¥2,500，停 2 天热水，还会再坏）", "继续拖着"],
		} if float(h.wear) > 75.0 else {}
	elif h.lift and int(h.lift_broken) == 0 and roll_lift < 0.0006 + maxf(0.0, float(h.lift_wear) - 35.0) / 65.0 * 0.02:
		e = {
			"kind": "lift", "title": "电梯坏了",
			"text": "%d 层楼只有一部电梯。高层客人得提着行李爬楼。" % h.floors,
			"options": ["今天加急修（¥7,000）", "等维保公司排期（¥2,500，停 6 天）"],
		}
	elif int(h.policy.cleaners) > 0 and float(h.fatigue) > 82.0 and roll_quit < 0.35:
		e = {
			"kind": "quit", "title": "客房员工想辞职",
			"text": "“每天都打扫不完，我撑不住了。”疲劳度 %d。" % int(h.fatigue),
			"options": ["放带薪假，请临时工顶班（¥1,800）", "口头安慰一下（多半会走）"],
		}
	if e.is_empty():
		return
	if h.player:
		e.day = day
		e.t = {"walk": 21.0, "boiler": 19.0, "lift": 17.0, "quit": 22.0}[e.kind] / 24.0
		_push_event(e)
	else:
		_apply_choice(h, e, 0 if int(h.cash) > 15000 else 1)


func _push_event(e: Dictionary) -> void:
	if s.event.is_empty():
		s.event = e
	else:
		for q in [s.event] + s.queue:
			if q.kind == e.kind and e.kind != "walk":
				return
		s.queue.append(e)


## 事件过期前还剩多少天（小数）
func event_left() -> float:
	if s.event.is_empty():
		return 0.0
	return int(s.event.day) + float(s.event.t) + EVENT_DAYS - now()


## 事件到了发生的时刻，界面才显示出来
func event_visible() -> bool:
	return not s.event.is_empty() and event_left() <= EVENT_DAYS


func _apply_choice(h: Dictionary, e: Dictionary, choice: int) -> void:
	var day := int(s.day)
	match e.kind:
		"walk":
			if choice == 0:
				_pay(h, e.cost)
				_add_reviews(h, day, 3.0, 1)
			else:
				_add_reviews(h, day, float(e.count), int(e.count))
				h.wk.complaints["walk"] = int(h.wk.complaints.get("walk", 0)) + int(e.count)
				if h.player:
					_note("%d 位客人到店没房，没有赔偿" % e.count)
		"boiler":
			if choice == 0:
				_pay(h, 9000)
				h.wear = 10.0
				h.broken = 0
				_calm_boiler(h)
				if h.player:
					h.known_wear = 10
					h.known_wear_day = day
					_note("热水设备坏了，花 ¥9,000 急修")
			elif choice == 1:
				_pay(h, 2500)
				h.wear = 72.0
				h.broken = 2
				if h.player:
					_note("热水设备坏了，只凑合修了一下")
			else:
				h.wear = 100.0
				h.broken = 5
				if h.player:
					_note("热水设备坏了，决定不修")
		"lift":
			_pay(h, 7000 if choice == 0 else 2500)
			h.lift_wear = 15.0 if choice == 0 else 30.0
			h.lift_broken = 0 if choice == 0 else 6
		"quit":
			if choice == 0:
				_pay(h, 1800)
				h.fatigue = maxf(0.0, float(h.fatigue) - 45.0)
			elif _rng(day, 70).randf() < 0.75:
				h.policy.cleaners = maxi(0, int(h.policy.cleaners) - 1)
				if h.player:
					_note("一名客房员工累到辞职，剩 %d 人" % h.policy.cleaners)
				if h.open and not has_min_staff(h):
					_short_staffed(h)
		"short":
			if choice == 0:
				_pay(h, HIRE_COST * 2)
				h.policy.cleaners = int(h.policy.cleaners) + 1
			else:
				h.open = false
				_note("人手不足，酒店停业")


## 有人辞职后低于最少配置：要么马上补人，要么停业
func _short_staffed(h: Dictionary) -> void:
	var e := {
		"kind": "short", "day": int(s.day) - 1, "t": 0.0, "title": "人手不够，明天不能营业",
		"text": "这家酒店至少要 %d 名客房员工。停业期间租金照付，招够人才能重新开业。" % min_cleaners(h),
		"options": ["马上加急招一个人（¥1,600）", "先停业"],
	}
	if h.player:
		_push_event(e)
	else:
		_apply_choice(h, e, 0)


# ---------- 每周结算 ----------

## 经营利润：不算利息和一次性支出，银行看的是这个
func week_operating(w: Dictionary) -> float:
	return float(w.revenue) - w.commission - w.wages - w.rent - w.supplies - w.utilities - w.maint - w.fixed


func week_profit(w: Dictionary) -> float:
	return week_operating(w) - w.other - w.interest


func _close_week() -> void:
	s.week_open = false
	var h := player()
	var w: Dictionary = h.wk
	var o := rival()
	var rec := {
		"week": int(ceil(int(s.day) / 7.0)), "profit": week_profit(w), "op": week_operating(w), "revenue": w.revenue,
		"occ": float(w.nights) / maxf(1.0, w.capacity), "adr": float(w.revenue) / maxf(1.0, w.nights),
		"cash": int(h.cash), "worth": net_worth(), "rating": rating(h), "score": float(w.score) / maxf(1.0, w.scored),
		"late": w.late, "walked": w.walked, "noshow": w.noshow, "turned_away": w.turned_away,
		"fatigue": h.fatigue, "broken_days": h.broken_days,
		"rival_price": _avg_price(o), "rival_rating": rating(o) if not o.is_empty() else 0.0,
		"rival_occ": float(o.wk.nights) / maxf(1.0, o.wk.capacity) if not o.is_empty() else 0.0,
		"demand": 0.0,
	}
	for d in range(int(s.day) - 7, int(s.day)):
		for seg in SEGMENTS:
			rec.demand += demand_mean(d, seg)
	h.broken_days = 0
	var prev: Dictionary = s.history[-1] if not s.history.is_empty() else {}
	s.history.append(rec)
	var reasons := _explain(rec, prev, w)
	s.last_report = {"rec": rec, "prev": prev, "week": w.duplicate(true), "reasons": reasons, "warnings": warnings()}
	if s.over == "":
		_rival_turn(rec)
		if int(rec.cash) < 15000 and (prev.is_empty() or int(prev.cash) >= 15000):
			_note("现金跌到 ¥%s，进入危险区" % money(rec.cash))
	# 玩家在回合之间花的钱记到下一周
	h.wk = _blank_week()
	if not o.is_empty():
		o.wk = _blank_week()


func _avg_price(h: Dictionary) -> float:
	if h.is_empty() or h.wk.days.is_empty():
		return 0.0
	var t := 0.0
	for d in h.wk.days:
		t += int(d.price)
	return t / h.wk.days.size()


func _explain(rec: Dictionary, prev: Dictionary, w: Dictionary) -> Array:
	var out: Array = []
	if not prev.is_empty():
		var d_occ: float = rec.occ - prev.occ
		if absf(d_occ) >= 0.05:
			var why: Array = []
			var up := d_occ > 0
			var dem: float = rec.demand / maxf(1.0, prev.demand) - 1.0
			if absf(dem) > 0.04 and (dem > 0) == up:
				why.append("全城需求%s %d%%" % ["上升" if dem > 0 else "下降", int(absf(dem) * 100)])
			var mine: float = rec.adr / maxf(1.0, prev.adr) - 1.0
			if absf(mine) > 0.03 and (mine < 0) == up:
				why.append("你的房价%s %d%%" % ["下降" if mine < 0 else "上升", int(absf(mine) * 100)])
			if rec.rival_price > 0 and prev.rival_price > 0:
				var rp: float = rec.rival_price / prev.rival_price - 1.0
				if absf(rp) > 0.03 and (rp > 0) == up:
					why.append("%s %s %d%%" % [rival().name, "涨价" if rp > 0 else "降价", int(absf(rp) * 100)])
			var dr: float = rec.rating - prev.rating
			if absf(dr) > 0.05 and (dr > 0) == up:
				why.append("评分%s %.1f" % ["上升" if dr > 0 else "下降", absf(dr)])
			if why.is_empty():
				why.append("主要是正常波动")
			out.append("入住率%s %d 个百分点：%s" % ["上升" if up else "下降", int(round(absf(d_occ) * 100)), "，".join(why)])
	var names := {"late": "房间没按时打扫好", "water": "没有热水", "warm": "热水忽冷忽热", "price": "觉得价格偏贵", "old": "装修旧", "dirty": "打扫马虎", "stairs": "没电梯", "noise": "装修噪音", "walk": "到店没房"}
	var best := ""
	for k in w.complaints:
		if best == "" or int(w.complaints[k]) > int(w.complaints[best]):
			best = k
	if best != "" and int(w.complaints[best]) >= 2:
		out.append("最多的抱怨：%s（%d 位客人）" % [names[best], w.complaints[best]])
	if int(w.turned_away) >= 5:
		out.append("满房后还有 %d 位客人想订，价格可能偏低" % w.turned_away)
	if int(w.noshow) >= 2:
		out.append("%d 位客人订了没来，这些房空了一晚" % w.noshow)
	if float(w.other) >= 1000.0:
		out.append("一次性支出 ¥%s（维修、赔偿、招聘等）" % money(w.other))
	return out


## 提前给玩家的信号，都来自看得见的迹象
func warnings() -> Array:
	var h := player()
	var out: Array = []
	var runway := cash_low_point()
	if not h.open:
		out.append("酒店没有营业，租金照付。开业至少要前台 %d 人、客房 %d 人" % [min_desk(h), min_cleaners(h)])
	if int(h.cash) < 0:
		out.append("现金为负，连续 3 天就破产")
	elif float(runway.cash) < 0.0:
		out.append("按上周的情况，大约 %d 天后现金会变负" % runway.days)
	if int(h.dscr_bad) > 0:
		out.append("偿债能力 %.2f，下个月再低于 1.2，银行就收回贷款" % h.dscr)
	if float(h.fatigue) > 65.0:
		out.append("客房员工很疲劳（%d），再累下去会有人辞职" % int(h.fatigue))
	var warm := int(h.wk.complaints.get("warm", 0)) - int(h.wk.get("warm_fixed", 0))
	if warm > 0 and int(h.broken) == 0:
		out.append("有 %d 位客人说热水忽冷忽热，设备可能快坏了" % warm)
	if int(h.wk.late) >= 3:
		out.append("%d 间房没能在 14 点前打扫好" % h.wk.late)
	return out


## 按上周的经营水平往后推 35 天，找现金最低点
func cash_low_point() -> Dictionary:
	var h := player()
	var cash := float(h.cash)
	var inflow := 0.0
	if not s.history.is_empty():
		var rec: Dictionary = s.history[-1]
		inflow = (float(rec.revenue) * (1.0 - COMMISSION - CREDIT_SHARE * 0.45) - float(rec.occ) * int(h.rooms) * 7 * SUPPLY_NIGHT) / 7.0
	else:
		inflow = 0.5 * int(h.rooms) * int(h.policy.weekday) * 0.67
	var low := {"cash": cash, "days": 0}
	var wages := float(h.wages_due)
	var util := float(h.util_due)
	for i in 35:
		var day := int(s.day) + i
		var age := day - int(h.opened) + 1
		cash += inflow
		wages += wages_week(h) / 7.0
		util += (UTIL_ROOM_WEEK * int(h.rooms) + MAINT_COST[upkeep(h)] * int(h.rooms) + FIXED_WEEK + (LIFT_WEEK if h.lift else 0) + (rent_week(h) if h.owned else 0.0)) / 7.0
		for x in h.receivables:
			if int(x[0]) == day:
				cash += float(x[1])
		if age % 14 == 0:
			cash -= wages
			wages = 0.0
		if age % 7 == 0:
			cash -= util
			util = 0.0
		if age % 30 == 0:
			cash -= (0.0 if h.owned else float(h.rent)) + debt_service(h)
		if cash < float(low.cash):
			low = {"cash": cash, "days": i + 1}
	return low


# ---------- 对手 ----------

## 对手每周调整一次。只看得到玩家公开的信息（房价、评分），而且反应晚一周。
func _rival_turn(rec: Dictionary) -> void:
	var o := rival()
	if o.is_empty():
		s.rival_gap = int(s.rival_gap) - 1
		if int(s.rival_gap) <= 0:
			_spawn_rival()
			_note("新对手开业：%s（%s）" % [rival().name, LOTS[rival().lot].area])
		return
	s.rival_lag.append({"wd": int(player().policy.weekday), "we": int(player().policy.weekend), "rating": rec.rating})
	if s.rival_lag.size() < 2:
		return
	var seen: Dictionary = s.rival_lag[-2]
	var fair := fair_price(o)
	var p: Dictionary = o.policy
	var target_wd := fair
	var target_we := fair * 1.08
	match o.type:
		"low":
			target_wd = minf(fair * 0.88, seen.wd * 0.94)
			target_we = minf(fair * 0.94, seen.we * 0.94)
		"high":
			target_wd = fair * 1.12
			target_we = fair * 1.2
		"follow":
			target_wd = seen.wd * 0.98
			target_we = seen.we * 0.98
		"chance":
			if s.rival_lag.size() >= 5 and float(seen.rating) < float(s.rival_lag[-5].rating) - 0.12:
				target_wd = fair * 0.84
				target_we = fair * 0.88
	if rec.rival_occ < 0.5:
		target_wd *= 0.94
	elif rec.rival_occ > 0.88:
		target_wd *= 1.06
		target_we *= 1.06
	var floor_price := fair * 0.68
	p.weekday = int(round(lerpf(p.weekday, clampf(target_wd, floor_price, fair * 1.4), 0.5)))
	p.weekend = int(round(lerpf(p.weekend, clampf(target_we, floor_price, fair * 1.5), 0.5)))
	if s.rival_lag.size() > 8:
		s.rival_lag.pop_front()
	# 用工和保养按自己的情况调整
	if float(o.fatigue) > 70.0:
		p.cleaners = int(p.cleaners) + 1
	elif float(o.fatigue) < 5.0 and int(p.cleaners) > 1:
		p.cleaners = int(p.cleaners) - 1
	if float(o.wear) > 58.0 and int(o.cash) > 30000 and o.type != "low":
		_pay(o, SERVICE_COST)
		o.wear = 12.0
	if float(o.cond) < 52.0 and int(o.reno) == 0 and int(o.cash) > renovation_cost(o) + 25000:
		_start_reno(o)
	if o.type != "high" and int(o.cash) < 25000:
		p.maint = 0
