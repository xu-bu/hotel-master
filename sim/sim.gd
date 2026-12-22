extends RefCounted
## 模拟核心。和界面完全分开，而且是确定性的：同一个种子加同样的操作，结果一定相同。
## 全部状态都在字典 s 里，可以直接存档。玩家和对手走同一套 _simulate_day 规则。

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

const LOTS := [
	{"id": 0, "area": "老城区", "cap": 340, "name": "梧桐里 7 号", "rooms": 10, "floors": 2, "rent": 17500, "business": -0.25, "family": 0.15, "level": 0.92, "cond": 62, "x": 0.22, "y": 0.30, "note": "便宜、有味道，但设备旧"},
	{"id": 1, "area": "市中心", "cap": 520, "name": "中山路 118 号", "rooms": 10, "floors": 2, "rent": 31500, "business": 0.35, "family": 0.3, "level": 1.16, "cond": 78, "x": 0.50, "y": 0.42, "note": "谁都愿意来，租金也最贵"},
	{"id": 2, "area": "商务区", "cap": 500, "name": "金融街 26 号", "rooms": 12, "floors": 2, "rent": 34500, "business": 0.6, "family": -0.45, "level": 1.12, "cond": 80, "x": 0.70, "y": 0.26, "note": "工作日满房，周末冷清"},
	{"id": 3, "area": "景区", "cap": 440, "name": "湖滨道 3 号", "rooms": 12, "floors": 2, "rent": 29000, "business": -0.6, "family": 0.6, "level": 1.05, "cond": 72, "x": 0.27, "y": 0.70, "note": "周末和旺季赚钱，淡季难熬"},
	{"id": 4, "area": "火车站", "cap": 310, "name": "站前街 55 号", "rooms": 18, "floors": 3, "rent": 24000, "business": 0.05, "family": 0.0, "level": 0.86, "cond": 62, "x": 0.55, "y": 0.74, "note": "房间多，没电梯，3 楼客人会抱怨"},
	{"id": 5, "area": "机场", "cap": 370, "name": "空港路 9 号", "rooms": 16, "floors": 2, "rent": 33000, "business": 0.2, "family": -0.2, "level": 0.93, "cond": 74, "x": 0.84, "y": 0.64, "note": "商务客多，需求比较平稳"},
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
		"version": 1, "seed": game_seed, "day": 0, "over": "", "over_text": "", "final_worth": 0,
		"hotels": [], "event": {}, "week_open": false,
		"calendar": [], "calendar_until": 0,
		"history": [], "timeline": [], "last_report": {},
		"rival_lag": [], "rival_gap": 0, "rival_count": 0,
	}
	_extend_calendar()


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
		"open": not is_player, "reno": 0, "broken": 0, "broken_days": 0, "neg_days": 0, "opened": int(s.day),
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
		"supplies": 0.0, "utilities": 0.0, "maint": 0.0, "fixed": 0.0, "other": 0.0,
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
	s.hotels.append(h)
	s.rival_lag = []
	s.rival_count = int(s.rival_count) + 1


# ---------- 查询 ----------

func player() -> Dictionary:
	return s.hotels[0]


func rival() -> Dictionary:
	return s.hotels[1] if s.hotels.size() > 1 else {}


static func min_cleaners(h: Dictionary) -> int:
	return int(ceil(int(h.rooms) / float(ROOMS_PER_CLEANER)))


static func has_min_staff(h: Dictionary) -> bool:
	return int(h.policy.desk) >= 1 and int(h.policy.cleaners) >= min_cleaners(h)


static func techs(p: Dictionary) -> int:
	return 1 if int(p.maint) == 2 else 0


static func wages_week(h: Dictionary) -> int:
	return int(h.policy.cleaners) * CLEANER_WEEK + int(h.policy.desk) * DESK_WEEK + techs(h.policy) * TECH_WEEK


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
	return float(h.cash) + receivable_total(h) + deposit(LOTS[h.lot]) - float(h.wages_due) - float(h.util_due)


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


func fixed_cost_week(h: Dictionary) -> float:
	return float(h.rent) * 7.0 / 30.0 + wages_week(h) + FIXED_WEEK \
		+ UTIL_ROOM_WEEK * int(h.rooms) + MAINT_COST[h.policy.maint] * int(h.rooms)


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


## 城市景气：每 8 周一个随机水平，中间平滑过渡。由种子决定，玩家只能从需求变化里感觉到。
func climate(day: int) -> float:
	var block := day / 56
	var a := _rng(block, 80).randf_range(0.8, 1.22) if block > 0 else 1.0
	var b := _rng(block + 1, 80).randf_range(0.8, 1.22)
	return lerpf(a, b, (day % 56) / 56.0)


func demand_mean(day: int, seg: String) -> float:
	var year := float(day % 364) / 364.0 * TAU
	var season := 1.0
	if seg == "family":
		season = 1.0 + 0.28 * sin(year - 0.4)
	else:
		season = 1.0 + 0.10 * sin(year + 1.2)
	var m: float = BASE_DEMAND[seg] * DOW[seg][day % 7] * season * climate(day)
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
	if int(h.floors) >= 3:
		u -= 0.35 if seg == "family" else 0.12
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

## 提交经营规则。招人和裁人有一次性成本，返回花掉的钱。
func set_policy(p: Dictionary) -> int:
	var h := player()
	var diff := int(p.cleaners) - int(h.policy.cleaners)
	var cost := 0
	if diff > 0:
		cost = diff * HIRE_COST
	elif diff < 0:
		cost = -diff * FIRE_COST
	var desk_diff := int(p.desk) - int(h.policy.desk)
	cost += desk_diff * HIRE_COST if desk_diff > 0 else -desk_diff * FIRE_COST
	var tech_diff := techs(p) - techs(h.policy)
	cost += tech_diff * HIRE_COST if tech_diff > 0 else -tech_diff * FIRE_COST
	if cost > 0:
		_pay(h, cost)
		_note("员工调整：前台 %d 人，客房 %d 人" % [p.desk, p.cleaners])
	h.policy = p.duplicate()
	if h.open and not has_min_staff(h):
		h.open = false
		_note("人手低于最少配置，酒店停业")
	return cost


## 开业。人手没达到最少配置就开不了，返回 false，界面上按钮是灰的。
func open_hotel() -> bool:
	var h := player()
	if h.open or not has_min_staff(h):
		return h.open
	h.open = true
	_note("酒店开业")
	return true


func inspect() -> void:
	var h := player()
	_pay(h, INSPECT_COST)
	h.known_wear = int(round(h.wear))
	h.known_wear_day = int(s.day)


func service() -> void:
	var h := player()
	_pay(h, SERVICE_COST)
	h.wear = minf(float(h.wear), 12.0)
	h.known_wear = 12
	h.known_wear_day = int(s.day)
	_note("保养了热水设备")


func renovation_cost(h: Dictionary) -> int:
	return RENO_ROOM_COST * int(h.rooms)


## 翻修分两批做，工期内一半房间停售。翻修中不能再次开始。
func renovate() -> bool:
	var h := player()
	if int(h.reno) > 0:
		return false
	_start_reno(h)
	_note("开始翻修，花费 ¥%s，工期两周" % money(renovation_cost(h)))
	return true


func _start_reno(h: Dictionary) -> void:
	_pay(h, renovation_cost(h))
	h.reno = RENO_DAYS


## 今天能卖的房间数
static func sellable(h: Dictionary) -> int:
	return int(h.rooms) - (int(h.rooms) / 2 if int(h.reno) > 0 else 0)


func retire() -> void:
	s.final_worth = int(round(sale_value()))
	s.over = "retired"
	s.over_text = "你把酒店转让了出去，带着 ¥%s 离开。" % money(s.final_worth)
	_note("转让酒店，最终净资产 ¥%s" % money(s.final_worth))


func _pay(h: Dictionary, amount: float) -> void:
	h.cash = int(round(float(h.cash) - amount))
	h.wk.other = float(h.wk.other) + amount


func _note(text: String) -> void:
	s.timeline.append({"week": week_no(), "text": text})


# ---------- 推进时间 ----------

## 推进到本周结束，或者停在需要玩家决定的事件上。
## 返回 "event" / "week" / "over"。
func advance() -> String:
	if s.over != "":
		return "over"
	if not s.event.is_empty():
		return "event"
	if not s.week_open:
		s.week_open = true
		for h in s.hotels:
			h.wk = _merge_other(h.wk)
	while true:
		_simulate_day()
		if s.over != "":
			return "over"
		var week_done: bool = int(s.day) % 7 == 0
		if not s.event.is_empty():
			return "event"
		if week_done:
			_close_week()
			return "week"
	return "week"


## 开新的一周时，保留玩家在回合之间花的钱，让它算进这一周的账
func _merge_other(old: Dictionary) -> Dictionary:
	var w := _blank_week()
	w.other = old.other
	return w


func resolve(choice: int) -> String:
	var e: Dictionary = s.event
	s.event = {}
	_apply_choice(player(), e, choice)
	if not s.event.is_empty():
		return "event"
	if int(s.day) % 7 == 0:
		_close_week()
		return "week"
	return advance()


func _simulate_day() -> void:
	var day := int(s.day)
	_extend_calendar()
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
	var maint: float = MAINT_COST[h.policy.maint] * rooms / 7.0
	h.wages_due += wages
	h.util_due += util + maint + FIXED_WEEK / 7.0
	w.wages += wages
	w.utilities += util
	w.maint += maint
	w.fixed += FIXED_WEEK / 7.0
	w.rent += int(h.rent) / 30.0
	var age := day - int(h.opened) + 1
	if age % 14 == 0:
		h.cash = int(round(float(h.cash) - float(h.wages_due)))
		h.wages_due = 0.0
	if age % 7 == 0:
		h.cash = int(round(float(h.cash) - float(h.util_due)))
		h.util_due = 0.0
	if age % 30 == 0:
		h.cash -= int(h.rent)
	var keep: Array = []
	for x in h.receivables:
		if int(x[0]) <= day:
			h.cash = int(round(float(h.cash) + float(x[1])))
		else:
			keep.append(x)
	h.receivables = keep

	# 设施老化
	h.cond = clampf(float(h.cond) + MAINT_COND[h.policy.maint], 20.0, 95.0)
	h.wear = clampf(float(h.wear) + MAINT_WEAR[h.policy.maint], 0.0, 100.0)
	if int(h.reno) > 0:
		h.reno = int(h.reno) - 1
		if int(h.reno) == 0:
			h.cond = RENO_COND
	if int(h.broken) > 0:
		h.broken = int(h.broken) - 1
		h.broken_days += 1

	# 评价
	_reviews(h, day, price, stay, late, r)

	h.dirty = (dirty - cleaned) + housed
	h.occupied = housed
	h.late = late
	w.days.append({"day": day, "price": price, "sold": housed, "late": late, "walked": over, "cash": int(h.cash)})

	_maybe_event(h, day, price, over, r)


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
			if int(h.reno) > 0:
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
			if int(h.floors) >= 3 and r.randf() < 0.33:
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
		s.event = e
	else:
		_apply_choice(h, e, 0 if int(h.cash) > 15000 else 1)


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
		"kind": "short", "day": int(s.day), "title": "人手不够，明天不能营业",
		"text": "这家酒店至少要 %d 名客房员工。停业期间租金照付，招够人才能重新开业。" % min_cleaners(h),
		"options": ["马上加急招一个人（¥1,600）", "先停业"],
	}
	if h.player:
		s.event = e
	else:
		_apply_choice(h, e, 0)


# ---------- 每周结算 ----------

func week_profit(w: Dictionary) -> float:
	return float(w.revenue) - w.commission - w.wages - w.rent - w.supplies - w.utilities - w.maint - w.fixed - w.other


func _close_week() -> void:
	s.week_open = false
	var h := player()
	var w: Dictionary = h.wk
	var o := rival()
	var rec := {
		"week": int(ceil(int(s.day) / 7.0)), "profit": week_profit(w), "revenue": w.revenue,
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
		out.append("酒店没有营业，租金照付。开业至少要前台 1 人、客房 %d 人" % min_cleaners(h))
	if int(h.cash) < 0:
		out.append("现金为负，连续 3 天就破产")
	elif float(runway.cash) < 0.0:
		out.append("按上周的情况，大约 %d 天后现金会变负" % runway.days)
	if float(h.fatigue) > 65.0:
		out.append("客房员工很疲劳（%d），再累下去会有人辞职" % int(h.fatigue))
	var warm := int(h.wk.complaints.get("warm", 0))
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
		util += (UTIL_ROOM_WEEK * int(h.rooms) + MAINT_COST[h.policy.maint] * int(h.rooms) + FIXED_WEEK) / 7.0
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
			cash -= int(h.rent)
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
