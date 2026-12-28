extends RefCounted
## 所有写死的数和表：房价、工资、装修、地段、城市、员工性格、评价的文字……只有数据，没有规则。
## sim/sim.gd 继承这个文件，所以别处照样写 Sim.LOTS、Sim.TIERS。
## 每个数的来源和可靠程度记在 DATA.md；改了这里的数，那边也要改。
## 加一座城市：在 LOTS 里加地段（编号接着往下排），在 CITIES 里加它的数，再到 ui/map_view.gd 画地图。

const START_CASH := 300000
const SEGMENTS := ["business", "family"]
const SEG_NAME := {"business": "商务客", "family": "家庭客"}
const WEEKDAY := ["周一", "周二", "周三", "周四", "周五", "周六", "周日"]

# 需求
const BASE_DEMAND := {"business": 36.0, "family": 27.0}
## 淡旺季，从 3 月排到次年 2 月（游戏从 3 月 1 日开局）。
## 二季度约是一季度的 1.3 倍，对应杭州星级酒店 2018 年两个季度入住率的差距，见 DATA.md
const SEASON := {
	"family": [1.00, 1.25, 1.20, 0.95, 1.10, 1.10, 1.00, 1.30, 1.00, 0.72, 0.68, 0.75],
	"business": [1.10, 1.10, 1.06, 1.06, 0.98, 0.95, 1.10, 1.05, 1.14, 1.00, 0.82, 0.62],
}
const DOW := {
	"business": [1.15, 1.25, 1.25, 1.15, 0.8, 0.55, 0.75],
	"family": [0.65, 0.65, 0.7, 0.8, 1.45, 1.7, 1.05],
}
const PRICE_BASE := 285.0  # 杭州经济型酒店的参考房价
const PRICE_SCALE := {"business": 81.0, "family": 53.0}
const RATING_WEIGHT := {"business": 0.8, "family": 1.0}
const NO_SHOW := {"business": 0.09, "family": 0.05}
const OVER_CAP := 100.0  # 超过建议最高价后，每贵这么多元（经济型、参考价时），吸引力再多掉 1。越小掉得越快。自定，见 DATA.md
const OUTSIDE := 1.35  # 城里其他酒店的吸引力

# 成本
## 每人每月的用工成本 = 杭州招聘价 + 单位社保约 1370（按最低基数 5122 元交）。维修工是半天兼职，不交社保
const WAGE_MONTH := {"desk": 6200, "cleaners": 5900, "tech": 2800}
const STAFF_MAX := {"desk": 6, "cleaners": 12, "tech": 4}
# 房间多了，每个岗位该有几个人（need_staff）。少于它也能开业，但会出问题，缺得越多越严重
const ROOMS_PER_CLERK := 30  # 超过 30 间，每多 30 间，客人扎堆到店时要多 1 名前台
const ROOMS_PER_TECH := 26  # 每 26 间要 1 名兼职维修工
const ROOMS_SELF_FIX := 20  # 20 间以内，老板自己能修
const CLEAN_EASY := 12.0  # 每名客房员工一天打扫这么多间算满负荷
const LOAD_OK := 0.72  # 忙到这个程度，疲劳不涨也不降
const QUEUE_ODDS := 1.5  # 前台全缺时，客人排长队的可能；缺一部分按比例算
const QUEUE_SCORE := 1.2  # 排了长队，这条评价低多少分
const NO_TECH := 1.5  # 维修工全缺时，设备和房间老化快几成；缺一部分按比例算
const NO_TECH_BREAK := 0.03  # 维修工全缺时，热水设备每天坏掉的可能，新设备也会；缺一部分按比例算
const SHORT_MOOD := 20.0  # 前台全缺时，剩下的人忙不过来，心情低多少；缺一部分按比例算
const FIXED_WEEK := 1100
const UTIL_ROOM_WEEK := 75
const SUPPLY_NIGHT := 42  # 每间夜：布草洗涤约 10、一次性用品约 7、客人用的水电约 25
const MAINT_COST := [0, 40, 70]  # 每间房每周
const MAINT_COND := [-0.045, -0.022, -0.013]  # 每天的装修状态变化。普通保养约 5 年从新变旧。保养只能让房子旧得慢，变新要靠翻修
const MAINT_WEAR := [0.28, 0.14, 0.07]  # 每天的设备老化。普通保养大约一年要请人保养一次
const HIRE_COST := 800
const HIRE_USE := "招聘广告约 ¥100，两套工服约 ¥200，上岗前培训约 ¥500"
const OPEN_FIXED := 12000
const OPEN_ROOM := [1500, 1000, 1500, 2500, 2500, 2500, 2500]  # 每间房的开业费，按档次
const TAKE_FIXED := 5000  # 接手的店：登记设备用原来的，只重做消防检测
const TAKE_ROOM := 800  # 接手的店每间房：补一套床单毛巾、大扫除和小件
const ROOMS_PER_CLEANER := 12  # 最少配置：每 12 间房至少 1 名客房员工
const DESK_SHIFTS := 3  # 前台 24 小时有人：早、中、夜三班，标准 3 人
const DESK_LEAST := 2  # 没有自助机时，2 人也能开业，但两个人顶三班，要强制加班
const KIT_COST := 5  # 一次性用品（牙刷、拖鞋、梳子、小瓶洗发水）每间夜多少钱，算在上面的 42 里
const KIT_SCORE := 0.1  # 廉价和破旧的店，送和不送一次性用品，每条评价差多少
const OVERTIME_MOOD := 30.0  # 强制加班，员工心情的目标低这么多
const DESK_KIOSK := 1  # 装了自助入住机，最少只要 1 名前台
const ROOMS_PER_DESK := 60  # 超过 60 间，再多 1 名前台
const KIOSK_COST := 20000
const KIOSK_WEEK := 70  # 自助机每年维保约 3650 元
const KIOSK_DAYS := 3
const KIOSK_WEAR := 0.04  # 自助机每天老化多少（满分 100），每位入住的客人再加 KIOSK_WEAR_GUEST
const KIOSK_WEAR_GUEST := 0.002
const KIOSK_FIX := 800
const FIRE_COST := 1200
const INSPECT_COST := 500
const SERVICE_COST := 4000
const RENO_ROOM_COST := 6000  # 轻改造：每间房的费用
const RENO_DAYS := 14  # 工期两周，期间一半房间不能卖
const RENO_COND := 82.0
const CREDIT_SHARE := 0.4  # 商务客挂账比例，30 天后才到账
const CREDIT_DAYS := 30

# 清洁：每个客房员工按时（14 点前）能打扫的间数，和全天最多能打扫的间数。只有客房员工打扫，老板和店长不搭手
const CLEAN_ON_TIME := 8.0
const CLEAN_MAX := 13.0

# 银行
const DSCR_MIN := 1.2  # 连续两个月低于它，银行收回贷款
const TERMS := [12, 36, 60]  # 经营贷款可选的期限。法规：以三年为原则，最长五年
const TERM_MONTHS := 36
const BUY_TERMS := [120, 180]  # 买楼贷款可选的期限。法规：一般不超过 10 年，最长 15 年
const MORTGAGE_MONTHS := 180
const MORTGAGE_LTV := 0.70
# 利率 = 基准 + 加点，依据见 DATA.md。一年期的固定，每月只付利息，到期一次还本金；更长的浮动，每满一年按当时的基准调一次，每月还本付息
const LONG_BASE := 0.005  # 五年和更长的贷款，基准高 0.5%（真实的 5 年期 LPR 是 3.5%，1 年期 3.0%）
const SPREAD := 0.010  # 经营贷款
const BUY_SPREAD := 0.005  # 买楼贷款有整栋楼抵押，加点少一些

# 在租来的楼里多租房间：先租同一层剩下的，租满了再租上面的楼层
const FLOOR_FULL := 1.5  # 一整层能做的房间数是酒店原来租的几倍（自定，见 DATA.md）

# 买楼、加盖（只有自己的楼才能加盖）和电梯
const PRICE_MONTHS := 300  # 楼价 = 月租 × 300（25 年租金）× 经济周期，依据见 DATA.md
const OWNER_TAX_YEAR := 0.01  # 房产税和建筑保险，每年占楼价的比例
const FLOOR_ROOM_COST := 34000
const PERMIT_FEE := 8000
const FOUNDATION_COST := 220000
const LIFT_COST := 180000
const LIFT_DAYS := 21
const LIFT_WEEK := 420  # 维保、年检和电费
const LIFT_REQUIRED := 4  # 到这个层数必须有电梯，否则新楼层验收不过

# 破产公司的资产。value 是评估价范围，days 是正常挂牌要多久卖掉，swing 是价格跟着经济涨跌的幅度
# 房东
const BIG_WEEKS := 13  # 经营满多少周，大楼的房东才肯租
const LEASE_DAYS := 364  # 租约一年一签，也可以签三年
const LEASE_NOTICE := 45  # 到期前多少天谈续租
const LEASE_ODDS := 0.5  # 每次续租有多大可能碰到房租事件；没碰到就按原价续一年
const RENT_MOVE := [0.05, 0.10]  # 房租事件一次涨或降多少
const PREPAY_CUT := 0.08  # 预付半年房租，月租便宜多少
const LEAVE_DAYS := 60  # 谈崩以后多少天内搬走

# 客源渠道
const OTA_NAME := ["少曝光", "普通", "多曝光"]
const OTA_FEE := [0.10, 0.15, 0.20]  # 平台佣金
const OTA_PULL := [-0.30, 0.0, 0.22]
const MEMBER_NAME := ["不做", "会员 95 折", "会员 94 折加推广"]
const MEMBER_SHARE := [0.0, 0.20, 0.42]  # 直接订房的客人最多占多少，要几个月慢慢涨上去
const MEMBER_OFF := [0.0, 0.05, 0.06]
const MEMBER_WEEK := [0, 12, 30]  # 每间房每周的开销
const MEMBER_PULL := [0.0, 0.06, 0.12]
# 推广和网红店。人气 0-100，每家店各算各的。价格依据和自定的数见 DATA.md
const ADS := {
	"notes": {"name": "请普通人发 5 篇笔记", "cost": 1500, "days": 3, "fame": 5.0},
	"blogger": {"name": "请中等博主来探店", "cost": 3000, "days": 7, "fame": 10.0},
	"boost": {"name": "给笔记买 3 万次展示", "cost": 1050, "days": 2, "fame": 4.0},
}
const BOOST_DAYS := 14  # 笔记发出后多少天内，买流量才有用
const AD_HIT := 0.08  # 一次推广碰上爆款的机会，爆款涨三倍
const FAME_FADE := 0.012  # 每天自己掉的比例，一周约 8%
const FAME_PULL := 0.20  # 人气 100 时多出来的吸引力
# 低于简装的店推广：照片修得好看，人气照样涨、客人变多，但冲着照片来的人多半觉得上当
const LURE_PHOTO := 0.6  # 照片修过以后，比简装略差一点
const LURE_PULL := 3.0  # 人气 100、评分普通时，冲着照片来的人是平常客人的几倍
const LURE_ODDS := 0.8  # 冲着照片来的人里，觉得上当、一定会留一星评价的比例
const VIRAL_AT := 70.0
const VIRAL_OUT := 50.0  # 跌破就过气
const VIRAL_WEEKS := 4
const VIRAL_RATING := 4.3
const VIRAL_COND := 80.0
const VIRAL_CAP := 1.3  # 网红店的建议最高价是地段的几倍
const VIRAL_PULL := 1.60  # 够大，卖到地段的建议最高价以上才真有人来
const VIRAL_SCORE := 0.15  # 客人期待高，每条评价低这么多
const VIRAL_WEAR := 1.5  # 来拍照的人多，房间旧得更快
const CORP_NAMES := ["一家软件公司", "一家医药公司", "一家设计院", "一家外贸公司", "一家培训机构", "一家电商公司"]

# 装修档次和风格。依据和算法都在 DATA.md，先按真实数据，不为平衡改
## h.grade 是第几档。0 是最差的破旧档：上一任老板留下的样子，自己不能选。破旧是用旧了的经济型，按经济型算价；廉价是招待所，房价按一星和二星的真实差距算，所以比破旧还便宜。
## price 是合理价和建议最高价的倍数（杭州各档平均房价之比）；pull 是按合理价卖时多出来的吸引力（由各档入住率反推）；
## area 是每间房要装修的面积（平方米），public 是大堂和公共区域相对经济型的倍数；
## unit 是每平方米造价；business / family 是对两类客人的额外吸引力，photo 是好不好拍照；
## supply 是每间夜多花的服务和用品钱；cond 是完工后的房间状态；points 是评星的设施分
const TIERS := [
	{"name": "破旧", "business": 0.0, "family": 0.0, "photo": 0.1, "price": 1.0, "pull": 0.0, "points": 150},
	{"name": "廉价", "unit": 150, "business": 0.0, "family": 0.0, "photo": 0.2, "days": 21, "cond": 82.0, "price": 0.66, "pull": -0.12, "area": 22, "public": 1.0, "supply": -20, "points": 175, "has": "刷墙、换床和灯，卫生间和空调留用"},
	{"name": "简装", "unit": 600, "business": 0.1, "family": 0.06, "photo": 0.7, "days": 28, "cond": 88.0, "price": 1.0, "pull": 0.0, "area": 22, "public": 1.0, "supply": 0, "points": 200, "has": "大堂翻新，空调和水管留用"},
	{"name": "中档", "unit": 2200, "business": 0.14, "family": 0.13, "photo": 0.8, "days": 56, "cond": 95.0, "price": 1.95, "pull": 0.01, "area": 22, "public": 1.0, "supply": 320, "points": 280, "fac": {"breakfast": "basic"}, "has": "新大堂、早餐厅、新空调"},
	{"name": "高档", "unit": 5500, "business": 0.15, "family": 0.16, "photo": 1.2, "days": 120, "cond": 98.0, "price": 2.54, "pull": 0.12, "area": 28, "public": 2.0, "supply": 375, "points": 380, "fac": {"breakfast": "basic", "gym": "basic"}, "has": "大堂吧、餐厅、会议室、健身房"},
	{"name": "顶奢", "unit": 14200, "business": 0.17, "family": 0.14, "photo": 1.2, "days": 240, "cond": 100.0, "price": 3.38, "pull": 0.21, "area": 28, "public": 3.0, "supply": 330, "points": 480, "fac": {"breakfast": "luxe", "gym": "luxe"}, "has": "豪华大堂、中西餐厅、宴会厅、水疗"},
	{"name": "度假村", "unit": 14200, "business": 0.07, "family": 0.22, "photo": 1.3, "days": 300, "cond": 100.0, "price": 3.38, "pull": 0.21, "area": 35, "public": 4.0, "supply": 250, "points": 480, "fac": {"breakfast": "luxe", "pool": "luxe"}, "has": "庭院、泳池、中西餐厅、水疗"},
]
## 每档有几种风格。风格只影响外观；造价和收益都看档次（用户要求）
const STYLES := {
	"hostel": {"name": "招待所", "tier": 1, "note": "白墙、木板床、热水瓶。床单等客人走了才换"},
	"clean": {"name": "清新简约", "tier": 2, "note": "白墙，浅色家具，干净清爽"},
	"loft": {"name": "工业风", "tier": 2, "note": "水泥墙、红砖和黑铁管"},
	"nordic": {"name": "北欧简约", "tier": 3, "note": "浅色木头、灰布沙发，明亮舒服"},
	"business": {"name": "现代商务", "tier": 3, "note": "深色木饰面、灰色石材，利落稳重"},
	"wood": {"name": "日式原木", "tier": 3, "note": "原木格栅、纸灯，安静温暖"},
	"luxe": {"name": "轻奢", "tier": 4, "note": "大理石、黄铜边和丝绒"},
	"designer": {"name": "设计师", "tier": 4, "note": "弧形白墙配一面红墙，独一无二的造型"},
	"chinese": {"name": "新中式", "tier": 4, "note": "深色木格栅和水墨山水"},
	"grand": {"name": "现代顶奢", "tier": 5, "note": "大幅石材和艺术品"},
	"heritage": {"name": "东方典藏", "tier": 5, "note": "名贵木料、丝绸墙面和古董"},
	"lakeside": {"name": "临水度假", "tier": 6, "note": "大露台和水景"},
	"garden": {"name": "江南园林", "tier": 6, "note": "亭台、水池和小院"},
}
const FEE_ROOM := 8600  # 转让费：每间房，简装、房间状态 75 时。依据见 DATA.md
const FREE_DAYS := 120  # 空楼的装修免租期
const OLD_REVIEWS := [5, 16]  # 接手时跟过来的旧评价条数：破旧的少，装修过的多
const OLD_QUOTES := [[1, 2, 2, 2, 3, 3, 3], [2, 3, 3, 3, 4, 4, 5]]  # 旧评价的星级分布：破旧的以 2、3 分为主，装修过的以 3、4 分为主
const OLD_WEAR := 30.0  # 热水设备可能比看上去老多少
const PUBLIC_BASE := 30.0  # 大堂和公共区域 = 30 + 2.4 × 房间数（平方米），50 间房正好 150 平方米
const PUBLIC_ROOM := 2.4

# 评星。房间数、电梯层数、分数线、满一年、三年有效都出自 GB/T 14308-2010；费用、审核天数和房价加成是自定的
const STARS := {
	3: {"rooms": 30, "lift": 4, "tier": 3, "facility": 220, "service": 70, "fee": 30000, "price": 0.03, "pull": 0.10},
	4: {"rooms": 40, "lift": 3, "tier": 4, "facility": 320, "service": 80, "fee": 80000, "price": 0.05, "pull": 0.20},
	5: {"rooms": 50, "lift": 3, "tier": 5, "facility": 420, "service": 85, "fee": 200000, "price": 0.08, "pull": 0.30},
}
const STAR_WAIT := 364  # 开业满一年才能申请
const STAR_DAYS := 30
const STAR_VALID := 1092  # 三年

# 员工心情，0 到 100，60 是一般。流失率出自中国饭店协会 2025 年的调查，其余自定
const PAY := [-0.10, 0.0, 0.10, 0.20]
const PAY_NAME := ["低 10%", "市场价", "高 10%", "高 20%"]
const PAY_MOOD := [-14.0, 0.0, 9.0, 15.0]
const PERKS := {  # cost 是每人每月
	"meal": {"name": "员工餐", "cost": 440, "mood": 6.0},
	"dorm": {"name": "宿舍", "cost": 800, "mood": 8.0},
	"leave": {"name": "多给年假", "cost": 250, "mood": 5.0},
	"party": {"name": "过节费和团建", "cost": 150, "mood": 4.0},
}
const MOOD_OK := 70.0  # 新员工的心情；市场价工资、没有福利、不太累时也稳定在这里
const WITHHOLD_MOOD := 30.0  # 拖欠一次工资，心情立刻下降这么多
## 员工性格：三项各自随机，1 和 -1 有特点，0 是普通人。效果全是自定
const TRAIT_ODDS := 0.3  # 每一项有三成可能偏好、三成可能偏坏
const TRAIT_DAYS := 28  # 相处这么多天，才看得出较不较真、扛不扛压
const SERVE_ODDS := 0.15  # 嘴甜或爱甩脸色的人，每接待一位客人有多大可能让人特别满意或被惹恼
const SERVE_SCORE := {-1: -1.5, 1: 0.6}  # 这位客人打分差多少
const SUE := {-1: 0.02, 0: 0.10, 1: 0.35}  # 欠薪一次，这个人去申请仲裁的概率
const SUE_SURE := 4  # 第几次欠薪一定被仲裁、应诉一定败诉
const GRIT := 0.5  # 扛得住压力的人，心情掉得慢几成、涨得快几成；玻璃心反过来
const BOND_DAYS := [25, 35]  # 每家店隔多少天，必定有两个人闹矛盾或者处得特别好（各一半）
const FEUD_DAY := 1.0  # 有矛盾的两个人还在同一家店，各自的心情每天掉多少，一直掉到 0；同时和几个人有矛盾就加起来
const HARMONY_MOOD := 12.0  # 其乐融融的两个人在同一家店，各自的心情目标高多少
const LOVE := 2  # 员工关系的第三种：办公室恋爱
const LOVE_ODDS := 0.3  # 两个人处得好的时候，有多大可能是谈恋爱（要一男一女，都还单身）
const LOVE_MOOD := 15.0  # 恋爱的两个人在同一家店，各自的心情目标高多少
const LOVE_END := 1.0 / 180.0  # 每天有多大可能分手，平均谈半年。分手后变成闹矛盾
const LOVE_LOSS := 10.0  # 恋人被调走、辞退或辞职，留下的人心情立刻掉多少
const FEEL_DAYS := 28  # 让心情突然变化的事，员工名单里显示多少天
# 客人留下评价的可能：满意的、不满意的。破旧档的客人很少写，其他档一样
const REVIEW_ODDS := [0.25, 0.55]
const REVIEW_SHABBY := 0.2
const TRAITS := {
	"serve": {1: "嘴甜：接待的客人里，有 15% 会特别满意，打分高 0.6，也更爱写好评", -1: "爱甩脸色：接待的客人里，有 15% 会被惹恼，打分低 1.5，更容易写差评"},
	"sue": {1: "较真：每次欠薪有 35% 可能去申请仲裁，普通人是 10%", -1: "怕麻烦：每次欠薪只有 2% 可能去申请仲裁，普通人是 10%"},
	"grit": {1: "扛得住压力：遇到事情，自己的心情掉得慢一半，涨回来快一半", -1: "玻璃心：遇到事情，自己的心情掉得快一半，涨回来慢一半"},
}
## 店长性格：四项各自随机，1 和 -1 有特点，0 没有，和工资、水平无关。效果全是自定，只影响他管的那家店
## mood 全店心情目标加多少，feud 每月的员工关系里闹矛盾的可能加多少，waste 用品和水电多花几成，slow 打扫慢几成
const MGR_TRAITS := {
	"lead": {1: {"mood": 6.0, "text": "会带人：全店员工心情高 6"}, -1: {"mood": -12.0, "text": "爱骂人：全店员工心情低 12"}},
	"peace": {1: {"feud": -0.25, "text": "会调解：员工闹矛盾的可能从五成降到两成五"}, -1: {"feud": 0.25, "text": "偏心：员工闹矛盾的可能从五成升到七成五"}},
	"thrift": {1: {"waste": -0.08, "mood": -5.0, "text": "抠门：用品和水电省 8%，但全店员工心情低 5"}, -1: {"waste": 0.08, "mood": 3.0, "text": "大手大脚：用品和水电多花 8%，全店员工心情高 3"}},
	"watch": {1: {"slow": -0.08, "text": "盯得紧：打扫快 8%"}, -1: {"slow": 0.08, "text": "甩手掌柜：打扫慢 8%"}},
}
const SURNAMES := ["王", "李", "张", "陈", "林", "徐", "吴", "周", "沈", "朱", "胡", "郑", "叶", "方", "俞", "钱"]
const GIVEN := ["小丽", "建国", "阿芳", "志强", "晓燕", "海波", "秀英", "文杰", "春梅", "国平", "佳怡", "永康", "红霞", "思远", "美娟", "立新"]  # 女、男交替
const ARBITRATION_COMP := 0.25  # 和解时按欠薪支付的经济补偿
const ARBITRATION_LEGAL := 5000.0
const MOOD_BAD := 45.0
const MOOD_BAD_SCORE := 1.2  # 心情是 0 的员工接待的客人，打分再低多少；45 是 0，中间按比例算
const MOOD_GREAT := 80.0  # 到这个心情，这个人干活有额外的好处
const SAD_SLOW := 0.30  # 客房员工心情是 0 时打扫慢几成；60 是 0，中间按比例算
const HAPPY_FAST := 0.10  # 客房员工打扫快几成
const HAPPY_SCORE := 0.2  # 接待的客人打分高多少
const HAPPY_CARE := 0.10  # 维修工让设备和房间老化慢几成
const PRAISE_ODDS := 0.005  # 干劲十足的员工接待一位住客，被点名表扬的可能
const COMPLAIN_ODDS := 0.025  # 心情是 0 的员工接待一位住客，被投诉的可能；45 是 0，中间按比例算
const PRAISE_REVIEWS := 3  # 点名表扬带来几条五星好评
## 心情分五档。text 是全店平均落在这一档时的说明，desk / cleaners / tech 是一个人落在这一档时的说明
const MOOD_TIERS := [
	{"from": 0.0, "name": "快干不下去了", "text": "随时有人辞职，打扫很慢，客人常常投诉，评分大跌。", "desk": "随时可能辞职，容易和客人吵架，客人打分很低", "cleaners": "随时可能辞职，打扫慢 15%–30%，还马虎，容易被投诉，客人打分很低", "tech": "随时可能辞职"},
	{"from": 30.0, "name": "不开心", "text": "有人想辞职，打扫变慢，会怠慢客人，评分下降，客人越多投诉越多。", "desk": "想辞职，对客人爱理不理，客人打分低，可能被投诉", "cleaners": "想辞职，打扫慢 8%–15%，还打扫马虎，客人打分低，可能被投诉", "tech": "想辞职"},
	{"from": MOOD_BAD, "name": "没精神", "text": "辞职的人变多，打扫稍慢，客人打分稍低。", "desk": "比平时更想走，客人打分稍低", "cleaners": "比平时更想走，打扫慢，最多慢 7%，客人打分稍低", "tech": "比平时更想走"},
	{"from": 60.0, "name": "心情不错", "text": "正常干活，偶尔有人辞职。到 80 会有额外的好处。", "desk": "正常干活，到 80 有额外的好处", "cleaners": "正常干活，到 80 有额外的好处", "tech": "正常干活，到 80 有额外的好处"},
	{"from": MOOD_GREAT, "name": "干劲十足", "text": "很少有人辞职，打扫更快，打分更高，设备老化更慢，还会有客人点名表扬。", "desk": "很少想走，客人打分高 0.2，还可能点名表扬，带来好评", "cleaners": "很少想走，打扫快 10%，客人打分高 0.2，还可能点名表扬", "tech": "很少想走，设备和房间老化慢 10%"},
]
const TURNOVER := 0.2018  # 心情一般时，一年里走掉的员工比例
const KEEP_BONUS := 2000
const KEEP_MOOD := 12.0  # 拿了留人奖金，这个人心情好多少

# 房间加装的设备。price 是合理价的提升，score 是每条评价多几分，business / family 是对两类客人的吸引力，都按装了的房间比例算；
# week 是每间房每周省下（负）或多花（正）的钱，life 是能用多少天
const GEAR := {
	"ac": {"name": "新空调", "cost": 2800, "price": 0.03, "score": 0.06, "business": 0.06, "family": 0.10, "week": -10, "life": 2500, "note": "冬夏更舒服，也更省电"},
	"bed": {"name": "好床垫", "cost": 1500, "price": 0.02, "score": 0.08, "business": 0.07, "family": 0.05, "week": 0, "life": 1800, "note": "睡得好，评价高"},
	"quiet": {"name": "隔音窗", "cost": 2600, "price": 0.02, "score": 0.06, "business": 0.10, "family": 0.04, "week": 0, "life": 3600, "note": "临街的楼最需要，很耐用"},
	"smart": {"name": "智能客房", "cost": 4200, "price": 0.05, "score": 0.02, "business": 0.17, "family": 0.04, "week": 8, "life": 1400, "note": "语音开灯、手机开门。商务客喜欢，过时快"},
	"kids": {"name": "亲子布置", "cost": 2200, "price": 0.03, "score": 0.02, "business": -0.03, "family": 0.19, "week": 4, "life": 1200, "note": "小床、帐篷和玩具。家庭客喜欢"},
}
const GEAR_ROOMS_A_DAY := 3

## 酒店设施，每种分简装（basic）和奢华（luxe）。造价 = kit（设备） + 面积 × FIT_RATE；面积取 area 和 room × 房间数里大的。
## week 是每周的人工、水电和维护，不含场地租金；night 是每间夜多花的钱；staff_rooms 是每多少间房要一份 week；points 是评星的设施分。
## price 是合理房价高几成，同时按这个多吸引客人（房价涨这么多，客人不会变少）。依据见 DATA.md
const FAC_LEVELS := {"basic": "简装", "luxe": "奢华"}
const FIT_RATE := {"basic": 2000, "luxe": 4000}
const FACS := {
	"gym": {"name": "健身房", "life": 1820, "note": "商务客略喜欢，多数客人住一次也用不上",
		"basic": {"kit": 40000, "area": 20, "days": 14, "week": 150, "price": 0.01, "score": 0.03, "business": 0.03, "family": 0.0, "points": 1, "has": "几台跑步机和哑铃，没人看管"},
		"luxe": {"kit": 120000, "area": 100, "days": 42, "week": 1730, "price": 0.03, "score": 0.06, "business": 0.06, "family": 0.02, "points": 10, "has": "全套器械、更衣室和淋浴，有人值班"}},
	"laundry": {"name": "洗衣房", "life": 1820, "note": "客人自己洗衣服，住得久的和带孩子的喜欢",
		"basic": {"kit": 17500, "area": 10, "days": 7, "week": 60, "price": 0.01, "score": 0.03, "business": 0.02, "family": 0.04, "points": 0, "has": "一台洗烘一体机"},
		"luxe": {"kit": 60000, "area": 20, "days": 14, "week": 180, "price": 0.02, "score": 0.05, "business": 0.03, "family": 0.06, "points": 0, "has": "三台大洗烘机、熨烫台和休息座"}},
	"pool": {"name": "游泳池", "life": 3640, "note": "家庭客喜欢。按规定至少要 3 名救生员",
		"basic": {"kit": 370000, "area": 120, "rate": 0, "days": 60, "week": 4750, "price": 0.03, "score": 0.06, "business": 0.0, "family": 0.10, "points": 0, "summer": true, "has": "80 平方米的露天泳池，只在 6 到 9 月开"},
		"luxe": {"kit": 1900000, "area": 300, "rate": 0, "days": 120, "week": 16300, "price": 0.06, "score": 0.12, "business": 0.02, "family": 0.18, "points": 2, "has": "150 平方米的室内恒温泳池，全年开"}},
	"breakfast": {"name": "自助餐厅", "life": 1820, "note": "房价含早餐，客人愿意多付一成以上",
		"basic": {"kit": 0, "area": 20, "room": 0.9, "days": 21, "week": 808, "staff_rooms": 40, "night": 6, "price": 0.10, "score": 0.08, "business": 0.0, "family": 0.0, "points": 10, "has": "粥、包子、鸡蛋、咖啡，一个人忙早上半天"},
		"luxe": {"kit": 0, "area": 30, "room": 1.35, "days": 42, "week": 0, "night": 100, "price": 0.16, "score": 0.15, "business": 0.0, "family": 0.0, "points": 10, "has": "现做档口、中西冷热菜，有厨师和服务员"}},
	"lounge": {"name": "行政酒廊", "life": 1820, "note": "两成房间当行政房卖得更贵。小店养不起",
		"basic": {"kit": 0, "area": 20, "room": 0.66, "days": 21, "week": 3577, "night": 13, "price": 0.04, "score": 0.03, "business": 0.04, "family": 0.0, "points": 3, "has": "咖啡、点心和安静的座位"},
		"luxe": {"kit": 0, "area": 30, "room": 0.86, "days": 42, "week": 3577, "night": 29, "price": 0.07, "score": 0.06, "business": 0.08, "family": 0.0, "points": 10, "has": "全天茶点、傍晚酒水和小食，专人办入住"}},
}
const SQM_PER_ROOM := 30.0  # 每间房连走廊大概占多少平方米，用来把整栋的房租折成每平方米



const DEAL_FROM_DAY := 56
const DEAL_COMPANIES := ["一家连锁餐饮公司", "一家装修公司", "一家旅行社", "一家服装公司", "一家培训机构"]
const DEALS := [
	{"name": "整批家具和设备", "value": [30000, 90000], "days": 10, "swing": 0.0, "bad": "一半设备是坏的"},
	{"name": "产权车位", "value": [150000, 350000], "days": 28, "swing": 0.15, "bad": "前任欠了好几年物业费和税，要你补交"},
	{"name": "临街小铺面", "value": [500000, 1500000], "days": 42, "swing": 0.22, "bad": "老租客的合同还有好几年，赶不走"},
	{"name": "半层办公室", "value": [2000000, 5000000], "days": 60, "swing": 0.22, "bad": "欠着一大笔物业费，还有人占着不搬"},
]
const DEAL_BAD := 0.5  # 有隐藏问题的概率
const SELL_COST := 0.06  # 卖出时的税和中介费
const RUSH_SALE := 0.65  # 急售只能拿到这个比例

# 各种动作要几天完成
const HIRE_DAYS := 2
const EVENT_DAYS := 2  # 事件最多等两天
const INSPECT_DAYS := 1
const SERVICE_DAYS := 2
const ROLE_NAME := {"desk": "前台", "cleaners": "客房员工", "tech": "维修工"}
const SHORT_WHY := {"desk": "客人排队办入住，差评变多，员工心情变差", "cleaners": "打扫不完，脏房卖不出去，员工越来越累", "tech": "设备更容易坏，房间旧得更快"}

## 地段是真实的区域，门牌是虚构的。city 是哪座城市，不写就是杭州；编号就是在表里的位置。look 是这栋楼自带的建筑风格。租金按 DATA.md 里的每间房月租估算
## 两种楼。
## 接手：原老板不干了，付转让费接过来。style 是现有风格，不写就是破旧。每个区域只有一家，签约前要起新名字，可以翻新，也可以换档次和风格。
## 空楼（bare）：自己起名、选风格、付装修费，有装修免租期。每个区域都有，想开几家开几家。写了 bare 的区域没有店转让。
const LOTS := [
	{"id": 0, "look": "青砖老宅", "area": "河坊街", "max_floors": 3, "foundation": 3, "cap": 295, "name": "梧桐里 7 号", "rooms": 10, "floors": 2, "rent": 15000, "business": -0.25, "family": 0.15, "level": 0.92, "cond": 62, "x": 0.40, "y": 0.60, "note": "老城区。便宜、有味道，但设备旧"},
	{"id": 1, "style": "clean", "look": "九十年代瓷砖小楼", "area": "武林广场", "max_floors": 5, "foundation": 3, "cap": 445, "name": "武林里 18 号", "rooms": 10, "floors": 2, "rent": 21000, "business": 0.35, "family": 0.3, "level": 1.16, "cond": 78, "x": 0.36, "y": 0.27, "note": "市中心。谁都愿意来，单间租金最贵"},
	{"id": 2, "style": "loft", "look": "现代玻璃幕墙", "area": "钱江新城", "max_floors": 8, "foundation": 4, "cap": 425, "name": "江锦里 26 号", "rooms": 12, "floors": 2, "rent": 24000, "business": 0.6, "family": -0.45, "level": 1.12, "cond": 80, "x": 0.62, "y": 0.52, "note": "商务区。工作日满房，周末冷清"},
	{"id": 3, "bare": true, "look": "白墙黑瓦的江南民居", "area": "西湖边", "resort": true, "max_floors": 3, "foundation": 3, "cap": 400, "name": "柳荫弄 3 号", "rooms": 12, "floors": 2, "rent": 26400, "business": -0.4, "family": 0.8, "level": 1.11, "cond": 72, "x": 0.12, "y": 0.68, "note": "景区。周末和旺季赚钱，淡季难熬"},
	{"id": 4, "closed": true, "look": "老式招待所", "area": "火车东站", "max_floors": 6, "foundation": 4, "cap": 290, "name": "站前弄 55 号", "rooms": 18, "floors": 3, "rent": 21200, "business": 0.4, "family": 0.3, "level": 0.84, "cond": 62, "x": 0.66, "y": 0.22, "note": "最难：房间多、利润薄，没电梯，3 楼客人会抱怨"},
	{"id": 5, "style": "clean", "look": "简洁的路边小楼", "area": "萧山机场", "max_floors": 4, "foundation": 3, "cap": 270, "name": "空港里 9 号", "rooms": 16, "floors": 2, "rent": 16500, "business": 0.2, "family": -0.2, "level": 0.80, "cond": 74, "x": 0.85, "y": 0.80, "note": "商务客多，需求比较平稳"},
	{"id": 6, "style": "loft", "look": "红砖园区楼", "area": "滨江", "big": 2.0, "lift": true, "max_floors": 6, "foundation": 4, "cap": 360, "name": "江澜里 12 号", "rooms": 24, "floors": 4, "rent": 31200, "business": 0.5, "family": -0.4, "level": 1.00, "cond": 78, "x": 0.58, "y": 0.90, "note": "江南的科技园区。工作日出差的人多，周末冷清"},
	{"id": 7, "bare": true, "look": "白色极简新楼", "area": "未来科技城", "big": 2.3, "lift": true, "max_floors": 6, "foundation": 5, "cap": 370, "name": "云创里 6 号", "rooms": 28, "floors": 4, "rent": 36400, "business": 0.55, "family": -0.25, "level": 1.02, "cond": 84, "x": 0.12, "y": 0.155, "note": "城西的新区。楼新，公司多，离景点远"},
	{"id": 8, "bare": true, "look": "运河边的老仓库", "area": "拱宸桥", "big": 1.7, "max_floors": 4, "foundation": 4, "cap": 380, "name": "桥西里 21 号", "rooms": 20, "floors": 3, "rent": 35200, "business": -0.15, "family": 0.5, "level": 1.06, "cond": 74, "x": 0.50, "y": 0.055, "note": "运河边的老街。游客喜欢，没有电梯"},
	{"id": 9, "closed": true, "style": "clean", "look": "彩色公寓楼", "area": "下沙", "big": 2.6, "lift": true, "max_floors": 6, "foundation": 5, "cap": 245, "name": "学源里 40 号", "rooms": 32, "floors": 4, "rent": 35000, "business": 0.1, "family": 0.2, "level": 0.76, "cond": 72, "x": 0.89, "y": 0.20, "note": "大学城。房间多、单价低，靠数量赚钱"},
	{"id": 10, "bare": true, "look": "水边的中式院落", "area": "西溪湿地", "resort": true, "big": 4.6, "lift": true, "max_floors": 4, "foundation": 4, "cap": 400, "name": "芦花里 2 号", "rooms": 56, "floors": 4, "rent": 136300, "business": -0.2, "family": 0.7, "level": 1.10, "cond": 80, "x": 0.09, "y": 0.31, "note": "湿地旁边，能改成度假村。房间够评五星"},
	{"id": 11, "bare": true, "look": "玻璃幕墙高楼", "area": "奥体中心", "big": 5.2, "lift": true, "max_floors": 9, "foundation": 8, "cap": 420, "name": "潮声里 8 号", "rooms": 64, "floors": 8, "rent": 155800, "business": 0.6, "family": -0.1, "level": 1.10, "cond": 84, "x": 0.80, "y": 0.64, "note": "钱塘江南岸的高楼。房间最多，租金也最高"},
	{"id": 12, "bare": true, "plain": {"business": -0.7, "family": -0.6}, "need": "来看病的人和家属", "look": "医院旁的老居民楼", "area": "半山", "max_floors": 4, "foundation": 3, "cap": 330, "name": "半山桥弄 6 号", "rooms": 12, "floors": 2, "rent": 8800, "business": 0.0, "family": 0.75, "level": 0.80, "cond": 60, "x": 0.71, "y": 0.055, "note": "肿瘤医院旁边。病人和家属常年要住，只要便宜干净"},
	{"id": 13, "bare": true, "plain": {"business": -0.6, "family": -0.8}, "need": "批发商和货车司机", "look": "路边的自建楼", "area": "勾庄", "max_floors": 4, "foundation": 3, "cap": 330, "name": "勾庄里 3 号", "rooms": 12, "floors": 2, "rent": 8800, "business": 0.70, "family": 0.0, "level": 0.80, "cond": 60, "x": 0.29, "y": 0.055, "note": "农副产品批发市场旁边。半夜进货的人要找地方睡"},
	{"id": 14, "bare": true, "plain": {"business": -0.6, "family": -0.8}, "need": "来干活和找工作的人", "look": "工厂区的自建楼", "area": "瓜沥", "max_floors": 4, "foundation": 3, "cap": 330, "name": "瓜沥里 11 号", "rooms": 12, "floors": 2, "rent": 8800, "business": 0.60, "family": 0.15, "level": 0.80, "cond": 60, "x": 0.88, "y": 0.935, "note": "工厂多。来干活、找工作的人先住几晚"},
	# 深圳。每间房的租金和转让费（fee）按各区的挂牌，见 DATA.md
	{"id": 15, "city": "sz", "look": "八十年代的老旅馆", "area": "东门", "max_floors": 4, "foundation": 3, "cap": 345, "name": "晒布里 7 号", "rooms": 10, "floors": 2, "rent": 18300, "business": 0.05, "family": 0.35, "level": 0.95, "cond": 62, "x": 0.71, "y": 0.6, "note": "罗湖老商圈，离口岸近。逛街的人多，但楼老、设备旧"},
	{"id": 16, "city": "sz", "style": "clean", "fee": 33300, "look": "九十年代瓷砖小楼", "area": "华强北", "max_floors": 5, "foundation": 3, "cap": 480, "name": "振华里 18 号", "rooms": 12, "floors": 2, "rent": 29700, "business": 0.6, "family": -0.1, "level": 1.12, "cond": 78, "x": 0.54, "y": 0.56, "note": "电子市场旁边。来进货和采购的人多，周末也有客人"},
	{"id": 17, "city": "sz", "style": "clean", "fee": 33300, "look": "临街小楼", "area": "福田口岸", "max_floors": 5, "foundation": 3, "cap": 470, "name": "渔农里 6 号", "rooms": 12, "floors": 2, "rent": 29500, "business": 0.2, "family": 0.5, "level": 1.10, "cond": 76, "x": 0.5, "y": 0.8, "note": "过关就到。周末和假期，香港过来的客人多"},
	{"id": 18, "city": "sz", "style": "loft", "fee": 51900, "look": "现代玻璃幕墙", "area": "科技园", "max_floors": 8, "foundation": 4, "cap": 500, "name": "粤海里 26 号", "rooms": 12, "floors": 2, "rent": 40000, "business": 0.7, "family": -0.5, "level": 1.18, "cond": 80, "x": 0.26, "y": 0.58, "note": "大公司扎堆。工作日满房，周末冷清，租金很贵"},
	{"id": 19, "city": "sz", "closed": true, "look": "老式招待所", "area": "深圳北站", "max_floors": 6, "foundation": 4, "cap": 335, "name": "民治里 55 号", "rooms": 18, "floors": 3, "rent": 16400, "business": 0.4, "family": 0.3, "level": 0.86, "cond": 62, "x": 0.36, "y": 0.335, "note": "高铁站附近的城中村。房间多、单价低，没电梯，3 楼客人会抱怨"},
	{"id": 20, "city": "sz", "style": "clean", "fee": 23800, "look": "简洁的路边小楼", "area": "宝安机场", "max_floors": 4, "foundation": 3, "cap": 315, "name": "福永里 9 号", "rooms": 16, "floors": 2, "rent": 17000, "business": 0.3, "family": -0.2, "level": 0.82, "cond": 74, "x": 0.13, "y": 0.27, "note": "机场和国际会展中心都不远。赶飞机和参展的人住"},
	{"id": 21, "city": "sz", "style": "loft", "fee": 15000, "look": "红砖园区楼", "area": "坂田", "big": 2.0, "lift": true, "max_floors": 6, "foundation": 4, "cap": 410, "name": "雪象里 12 号", "rooms": 24, "floors": 4, "rent": 45900, "business": 0.5, "family": -0.4, "level": 1.00, "cond": 78, "x": 0.54, "y": 0.27, "note": "科技公司总部旁边。工作日出差的人多，周末冷清"},
	{"id": 22, "city": "sz", "closed": true, "style": "clean", "fee": 15000, "look": "彩色公寓楼", "area": "龙岗大运", "big": 2.6, "lift": true, "max_floors": 6, "foundation": 5, "cap": 290, "name": "龙翔里 40 号", "rooms": 32, "floors": 4, "rent": 53000, "business": 0.1, "family": 0.2, "level": 0.79, "cond": 72, "x": 0.73, "y": 0.25, "note": "大学城和体育场馆。房间多、单价低，靠数量赚钱"},
	{"id": 23, "city": "sz", "bare": true, "look": "白色极简新楼", "area": "前海", "big": 2.3, "lift": true, "max_floors": 6, "foundation": 5, "cap": 440, "name": "桂湾里 6 号", "rooms": 28, "floors": 4, "rent": 80000, "business": 0.6, "family": -0.1, "level": 1.06, "cond": 84, "x": 0.12, "y": 0.46, "note": "新的金融和商务区。楼新、公司多，租金不便宜"},
	{"id": 24, "city": "sz", "bare": true, "look": "海边的旧厂房", "area": "蛇口", "big": 1.7, "max_floors": 4, "foundation": 4, "cap": 455, "name": "渔村路 21 号", "rooms": 20, "floors": 3, "rent": 67100, "business": 0.2, "family": 0.4, "level": 1.08, "cond": 74, "x": 0.16, "y": 0.785, "note": "海边的老工业区，餐厅酒吧多，外国人也多。没有电梯"},
	{"id": 25, "city": "sz", "bare": true, "look": "花园里的小楼", "area": "华侨城", "max_floors": 3, "foundation": 3, "cap": 465, "name": "香山里 3 号", "rooms": 12, "floors": 2, "rent": 39000, "business": -0.1, "family": 0.8, "level": 1.12, "cond": 72, "x": 0.36, "y": 0.68, "note": "世界之窗和欢乐谷旁边。周末和暑假家庭客多"},
	{"id": 26, "city": "sz", "bare": true, "look": "玻璃幕墙高楼", "area": "会展中心", "big": 5.2, "lift": true, "max_floors": 9, "foundation": 8, "cap": 495, "name": "福华里 8 号", "rooms": 64, "floors": 8, "rent": 410600, "business": 0.7, "family": 0.0, "level": 1.16, "cond": 84, "x": 0.44, "y": 0.445, "note": "福田的中心。房间最多，租金比杭州最贵的楼还高一倍多"},
	{"id": 27, "city": "sz", "bare": true, "resort": true, "look": "山海之间的旧疗养院", "area": "大梅沙", "big": 4.6, "lift": true, "max_floors": 4, "foundation": 4, "cap": 465, "name": "盐梅里 2 号", "rooms": 56, "floors": 4, "rent": 144500, "business": -0.2, "family": 0.7, "level": 1.10, "cond": 80, "x": 0.85, "y": 0.42, "note": "海滨浴场旁边，能改成度假村。房间够评五星"},
	{"id": 28, "city": "sz", "bare": true, "resort": true, "look": "海边渔村的民房", "area": "较场尾", "max_floors": 3, "foundation": 3, "cap": 435, "name": "鹏城里 3 号", "rooms": 12, "floors": 2, "rent": 16000, "business": -1.0, "family": 0.6, "level": 1.03, "cond": 72, "x": 0.87, "y": 0.64, "note": "大鹏的民宿村。周末和夏天热闹，平时几乎没人"},
	{"id": 29, "city": "sz", "bare": true, "plain": {"business": -0.6, "family": -0.8}, "need": "来进厂和找工作的人", "look": "工业区的自建楼", "area": "观澜", "max_floors": 4, "foundation": 3, "cap": 376, "name": "观澜里 11 号", "rooms": 12, "floors": 2, "rent": 7900, "business": 0.60, "family": 0.15, "level": 0.77, "cond": 60, "x": 0.38, "y": 0.075, "note": "大电子厂的北门外。来面试、等着进厂的人先住几晚"},
	{"id": 30, "city": "sz", "bare": true, "plain": {"business": -0.6, "family": -0.8}, "need": "批发商和货车司机", "look": "路边的自建楼", "area": "平湖", "max_floors": 4, "foundation": 3, "cap": 376, "name": "平湖里 3 号", "rooms": 12, "floors": 2, "rent": 9300, "business": 0.70, "family": 0.0, "level": 0.77, "cond": 60, "x": 0.63, "y": 0.105, "note": "农产品批发市场和物流园旁边。半夜进货的人要找地方睡"},
	{"id": 31, "city": "sz", "bare": true, "plain": {"business": -0.7, "family": -0.6}, "need": "来看病的人和家属", "look": "医院旁的城中村楼", "area": "宝荷", "max_floors": 4, "foundation": 3, "cap": 376, "name": "宝荷里 6 号", "rooms": 12, "floors": 2, "rent": 9300, "business": 0.0, "family": 0.75, "level": 0.77, "cond": 60, "x": 0.87, "y": 0.12, "note": "肿瘤医院旁边。病人和家属常年要住，只要便宜干净"},
]

## 每座城市自己的数。没写的都按杭州。依据见 DATA.md 的“深圳”
## price 经济型参考房价；class 各档房价是经济型的几倍，没写的用 TIERS 里的；demand 客流是杭州的几倍；
## fit 装修造价是杭州的几倍；price_months 楼价是月租的几倍；mgr 店长的底薪；storm 哪几个月的暴雨换成台风
const CITIES := {
	"hz": {"name": "杭州", "cash": START_CASH, "price": PRICE_BASE, "class": {}, "demand": 1.0, "season": SEASON, "wage": WAGE_MONTH, "mgr": 5900, "fit": 1.0, "price_months": PRICE_MONTHS, "corps": CORP_NAMES, "rivals": RIVAL_NAMES,
		"shows": ["行业展会", "音乐节", "城市马拉松", "医学年会"], "storm": []},
	"sz": {"name": "深圳", "cash": 400000, "price": 325.0, "class": {3: 1.72, 4: 2.31, 5: 3.60, 6: 3.60}, "demand": 1.09, "wage": {"desk": 6100, "cleaners": 6300, "tech": 2950}, "mgr": 6000, "fit": 1.25, "price_months": 350,
		"season": {
			"family": [0.95, 1.08, 1.05, 0.95, 1.12, 1.12, 0.90, 1.15, 0.98, 0.95, 0.86, 0.98],
			"business": [1.12, 1.06, 1.07, 1.00, 0.95, 0.92, 0.99, 0.96, 1.12, 0.93, 1.00, 0.82],
		},
		"corps": ["一家无人机公司", "一家电子厂", "一家游戏公司", "一家物流公司", "一家跨境电商公司", "一家芯片公司"],
		"rivals": ["鹏程酒店", "南海旅馆", "望海楼", "木棉客栈", "荔园酒店", "湾畔小筑"],
		"shows": ["电子展", "音乐节", "城市马拉松", "文博会"], "storm": [6, 7, 8, 9, 10]},
}

## 特殊地段（need）：租金低，旁边有必须要住的人（need）。只有这里能开廉价档：客人直接上门的多，少付佣金；用品和开业的东西都简单。
## 也能升级成别的档次，但必须要住的人就不来了，只剩普通客人（plain）
const NEED_FIXED := 500  # 廉价店每周的系统和保险，别的店是 FIXED_WEEK
const WALK_IN := 0.6  # 廉价店直接上门、不经过平台的客人
const CROWD := 0.15  # 同一个区域每多开一家，每家分到的客人少一些

const RIVAL_TYPES := {
	"low": "低价型", "high": "高端型", "follow": "跟随型", "chance": "机会型",
}
const RIVAL_NAMES := ["云栖酒店", "锦程旅馆", "望江楼", "橡树客栈", "晨光酒店", "半岛小筑"]

# ---------- 店长 ----------

const MGR_NAMES := ["周店长", "林店长", "陈店长", "沈店长", "徐店长", "何店长", "金店长", "蒋店长", "吴店长", "郑店长", "冯店长", "许店长", "潘店长", "董店长"]

## 全公司员工总数 → 需要几位店长。老板先自己管，人多了才需要店长分担。
## 档位越往后越宽：有分工体系以后，一位店长能覆盖更多员工。
const MGR_TIERS := [[8, 0], [18, 1], [32, 2], [50, 3], [72, 4]]
## 店长不够时照样能开业，但没有店长的店会乱。超出人数 ÷ 管得过来的人数，到 from 就进这一档。
## mood 心情目标低多少，slow 打扫慢几成，score 每条评价低几分，waste 用品和水电多花几成。全是自定
const CHAOS := [
	{"from": 0.25, "name": "管理不足", "mood": 6.0, "slow": 0.05, "score": 0.1, "waste": 0.04, "why": "员工开始烦躁，打扫变慢"},
	{"from": 0.5, "name": "管理混乱", "mood": 12.0, "slow": 0.10, "score": 0.2, "waste": 0.08, "why": "员工心情变差，打扫变慢，差评变多，用品浪费"},
	{"from": 1.0, "name": "严重失控", "mood": 24.0, "slow": 0.20, "score": 0.4, "waste": 0.16, "why": "员工想走，房间打扫不完，差评很多，浪费严重"},
]
## 超过 100% 以后，每周都可能出事：按房间数罚款，停业整顿几天
const CHAOS_FINE := 1000
const CHAOS_SHUT := 3

# ---------- 随机事件 ----------
# 每家营业中的店每天随机，没有别的发生条件。依据见 DATA.md，没写来源的都是自定

const SABOTAGE := ["smear", "hoax", "poach", "war", "report"]  # 对手恶意竞争
const LUCK := ["film", "road", "storm", "lost", "tour", "blogger", "found"]  # 其他
const SABOTAGE_ODDS := 1.0 / 75.0  # 每店每天
const LUCK_ODDS := 1.0 / 50.0
const CAUGHT_ODDS := 0.1  # 对手使坏被查出来的可能
const CAUGHT_APPEAL := 0.4  # 花钱取证时
const CAUGHT_PAY := 10000  # 查出来以后赔给你多少
const CAUGHT_REVIEWS := 10  # 传开以后，对手多几条一星
const SMEAR_COST := 5000  # 对手雇人刷差评花的钱
const APPEAL_COST := 1000
const APPEAL_ODDS := 0.7
const HOAX_NIGHTS := 2
const HOAX_REAL := 0.15  # 可疑的预订里，每一个是真客人的可能
const POACH_RAISE := [0.15, 0.30]  # 对手多给几成工资
const POACH_KEEP := {"raise": 0.2, "bonus": 0.5}  # 加工资、给奖金以后，被挖走的可能剩几成
const WAR_DAYS := 28
const WAR_PRICE := 0.6  # 对手卖合理价的几成
const WAR_PULL := -0.25  # 没有登记在册的对手时，直接让客人少一些
const WAR_GIFT := 8  # 送早餐和水果，每间夜
const REPORT_FINE := [2000, 10000]  # 第一次，一年里再犯
const FILM_NIGHTS := 3
const ROAD_DAYS := 42
const ROAD_PULL := -0.30
const ROAD_SCORE := -0.15
const ROAD_RELIEF := 0.2  # 谈成了，房东减几成租
const STORM_RAISE := 0.5  # 趁台风涨价几成
const STORM_FINE := 3.0  # 被查到，除了没收多赚的，再罚多赚的几倍。法规是 5 倍以下
const LOST_SHARE := 0.4  # 店里有责任时赔几成
const TOUR_ROOMS := 8
const TOUR_OFF := 0.8
const BLOGGER_FAME := 0.6  # 白住的博主，效果是花钱请的几成
const FOUND_BONUS := 500

# ---------- 客人评价的文字 ----------

const QUOTES := {
	"late": ["下午两点到店，房间居然还没打扫好。", "拖着行李在前台等了一个多小时。", "说好 14 点入住，等到快四点。"],
	"water": ["没有热水，大冬天洗冷水澡。", "热水坏了也没人提前说一声。"],
	"warm": ["淋浴水忽冷忽热，洗到一半变凉。", "热水来得很慢，水压也小。"],
	"price": ["这个价钱可以住更好的。", "性价比不高，下次不来了。"],
	"old": ["房间旧了，墙角都起皮。", "床垫有点塌，家具也旧。"],
	"dirty": ["地上还有上一位客人的头发。", "员工看起来很累，打扫得很马虎。"],
	"rude": ["前台爱理不理的，问什么都不耐烦。", "打电话要条毛巾，等了半小时没人理。"],
	"hype": ["照片拍得很美，真到了也就那样。", "全是来拍照的人，大堂吵得很。"],
	"lure": ["照片修得太过了，到了才发现又小又旧，感觉被骗了。", "网上看着挺好，推开门就想退房。", "刷到推荐才来的，和照片完全是两家店。"],
	"stairs": ["没电梯，拖着箱子爬到三楼。", "带老人住三楼，爬楼太辛苦了。"],
	"noise": ["隔壁在装修，白天很吵。", "楼道里都是装修的灰。"],
	"queue": ["前台就一个人，排队等了半小时才办好入住。", "退房排长队，差点误了车。"],
	"rude_by": ["%s一直甩脸色，问什么都不耐烦。", "%s说话很冲，住得一肚子气。"],
	"nice_by": ["%s特别热情，还帮忙提行李。", "%s说话很好听，住得很开心。"],
	"road": ["门口在修路，早上七点就开始钻地。", "路都挖开了，拖着箱子绕了一大圈。"],
	"fake": ["太差了，千万别来。", "谁住谁后悔。", "垃圾酒店，一星都嫌多。"],
	"good": ["干净舒服，位置方便。", "老板很热情，会再来。", "睡得很好，早上还帮忙叫车。", "这个价位很满意。"],
	"meh": ["还行，没什么特别的。", "中规中矩。"],
}
