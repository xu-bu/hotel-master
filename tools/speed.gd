extends SceneTree
## 每种店一周能赚多少，用来看各档赚钱快慢。只开这一家，按普通人的打法经营（tools/chain.gd 的 _care）。
## godot --headless --path . -s tools/speed.gd -- 局数 周数 [风格,风格，全部写 -] [地段编号,地段编号]
const Sim = preload("res://sim/sim.gd")
const Chain = preload("res://tools/chain.gd")


func _init() -> void:
	var a := OS.get_cmdline_user_args()
	for lot in Sim.LOTS:
		if a.size() > 3 and not str(lot.id) in Array(a[3].split(",")):
			continue
		var styles: Array = [""] if not lot.get("bare", false) else (["hostel"] if lot.has("need") else ["clean"])
		if not lot.get("bare", false):
			styles.append("loft")
		if a.size() > 2 and a[2] != "-":  # 只看指定的风格，都装在空楼里
			styles = Array(a[2].split(",")).filter(func(k): return Sim.style_blocker({"lot": lot.id}, k) == "")
		for style in styles:
			var op := 0.0
			var plain := 0.0
			var occ := 0.0
			var weeks := 0
			var worst := INF
			var dead := 0
			var spent := 0
			for g in int(a[0]):
				var sim = Sim.new()
				sim.new_game(g + 1)
				var build := {"style": style, "sign": "测试"} if style != "" else {}
				var crew := Sim.least_crew(lot, not "三班" in a)
				spent = int(Sim.town(lot).cash) - sim.cash_after_signing(Sim.site(lot.id, style != ""), crew, build)
				sim.choose_lot(lot.id, crew, build)
				sim.s.co.cash = 5000000
				var total := 0.0
				var n := 0
				for w in int(a[1]):
					Chain._care(sim, sim.player(), {})
					var res: String = sim.advance()
					while res == "event":
						res = sim.resolve(Sim.default_choice(sim.s.event) if sim.s.event.kind in ["deal", "sale", "corp", "lease", "soft", "prepay", "feud"] + Sim.SABOTAGE + Sim.LUCK else 0)
					if res == "over":
						dead += 1
						break
					if w >= 26:  # 前半年不算：装修、开张
						var x: Dictionary = sim.player().hist[-1]
						total += x.profit
						plain += x.op
						occ += x.occ
						n += 1
				op += total
				weeks += n
				worst = minf(worst, total / maxi(1, n))
			print("%s（%s地段） %-8s %2d 间 开店要 ¥%8s 每周赚 ¥%7s（最差一局 ¥%s，不扣翻修 ¥%s） 入住 %d%%%s" % [lot.area, Sim.lot_rank(lot), style if style != "" else "接手 " + lot.get("style", "破旧"), lot.rooms, Sim.money(spent), Sim.money(op / maxi(1, weeks)), Sim.money(worst), Sim.money(plain / maxi(1, weeks)), int(occ / maxi(1, weeks) * 100), "" if dead == 0 else "  中途结束 %d 局" % dead])
	quit()
