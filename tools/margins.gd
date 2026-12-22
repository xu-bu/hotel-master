extends SceneTree
## 各档装修稳定经营时的入住率、房价和净利率，用来和 DATA.md 里的真实数据对照。
## 净利率 =（经营利润 − 装修费按 8 年摊销）÷ 收入。
## 房价一直等于合理价，代表普通经营水平，不代表高手。
## godot --headless --path . -s tools/margins.gd -- 局数 周数 第几档
const Sim = preload("res://sim/sim.gd")
const Chain = preload("res://tools/chain.gd")
const WANT := [0.03, 0.03, 0.03, -0.01, 0.085, 0.20, 0.20]  # 报道区间的中间值
const WHERE := {0: [0, 4], 1: [12, 13, 14], 6: [3, 10]}  # 有的档次只在这些地段有
const PICK := ["", "hostel", "nordic", "business", "luxe", "grand", "garden"]


func _init() -> void:
	var a := OS.get_cmdline_user_args()
	for tier in [int(a[2])]:
		var rev := 0.0
		var op := 0.0
		var nights := 0.0
		var room_days := 0.0
		var wear := 0.0
		var rate := 0.0
		for lot in WHERE.get(tier, [1, 2, 3, 6, 11]):
			for g in int(a[0]):
				var sim = Sim.new()
				sim.new_game(g + 1)
				sim.choose_lot(lot, {"desk": Sim.min_desk(Sim.LOTS[lot]), "cleaners": Sim.min_cleaners(Sim.LOTS[lot])})
				sim.s.co.cash += 90000000
				var h: Dictionary = sim.player()
				h.bare = false  # 空楼当成已经装好
				h.free_days = 0
				if tier > 0:
					h.grade = tier
					h.style = PICK[tier]
					h.cond = float(Sim.TIERS[tier].cond)
				sim.open_hotel()
				var fit: int = sim.renovation_cost(h, PICK[tier])
				for w in int(a[1]):
					h.mult = 1.0
					Chain._care(sim, h, {})
					h.policy.weekday = int(sim.fair_price(h))
					h.policy.weekend = int(sim.fair_price(h))
					var res: String = sim.advance()
					while res == "event":
						res = sim.resolve(Sim.default_choice(sim.s.event) if sim.s.event.kind in ["deal", "sale", "corp", "manage", "lease"] else 0)
					if w < 12:
						continue
					var x: Dictionary = h.hist[-1]
					rev += x.revenue
					op += x.op
					nights += x.revenue / maxf(1.0, x.adr)
					room_days += int(h.rooms) * 7.0
					wear += fit / 416.0
				rate += sim.rating(h) / int(a[0])
		var net := (op - wear) / rev
		var now: int = int(Sim.TIERS[tier].get("supply", 0))
		print("%s 入住 %.1f%% 房价 ¥%d 净利率 %.1f%%（目标 %.1f%%） 每间夜成本现在 %d，对上目标要 %d" % [Sim.TIERS[tier].name, nights / room_days * 100, rev / nights, net * 100, WANT[tier] * 100, now, now + (net - WANT[tier]) * rev / nights])
	quit()
