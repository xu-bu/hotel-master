extends RefCounted
## 模拟核心。和界面完全分开，而且是确定性的：同一个种子加同样的操作，结果一定相同。
## 全部状态都在字典 s 里，可以直接存档。玩家和对手走同一套 _simulate_day 规则。
##
## 实时播放：begin_day() 在一天开始时算好这一天，并记下每件事发生的时刻（h.board 和 h.flow）。
## 界面把 s.clock 从 0 推到 1，照着时刻播放，走完后调用 end_day()。
## 批量跑局用 advance() / resolve()，走的是同一套规则。
## 时间不会为事件停下：事件有期限，过期就按最后一个选项（不处理）执行。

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
const OUTSIDE := 1.35  # 城里其他酒店的吸引力

# 成本
## 每人每月的用工成本 = 杭州招聘价 + 单位社保约 1370（按最低基数 5122 元交）。维修工是半天兼职，不交社保
const WAGE_MONTH := {"desk": 6200, "cleaners": 5900, "tech": 2800}
const STAFF_MAX := {"desk": 6, "cleaners": 12, "tech": 4}
# 房间多了，每个岗位该有几个人（need_staff）。少于它也能开业，但会出问题，缺得越多越严重
const ROOMS_PER_CLERK := 30  # 超过 30 间，每多 30 间，客人扎堆到店时要多 1 名前台
const ROOMS_PER_TECH := 26  # 每 26 间要 1 名兼职维修工
const ROOMS_SELF_FIX := 20  # 20 间以内，老板自己能修
const CLEAN_EASY := 9.0  # 每名客房员工一天打扫这么多间不算累，老板再搭手 3 间
const OWNER_EASY := 3.0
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

# 清洁：每个客房员工按时（14 点前）能打扫的间数，和全天最多能打扫的间数
const CLEAN_ON_TIME := 6.0
const CLEAN_MAX := 11.0
const OWNER_ON_TIME := 2.0
const OWNER_MAX := 4.0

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

# 买楼和扩建（只有自己的楼才能扩建）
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
const VIRAL_CAP := 1.3  # 网红店的房价上限是地段的几倍
const VIRAL_PULL := 1.60  # 够大，卖到地段上限以上才真有人来
const VIRAL_SCORE := 0.15  # 客人期待高，每条评价低这么多
const VIRAL_WEAR := 1.5  # 来拍照的人多，房间旧得更快
const CORP_NAMES := ["一家软件公司", "一家医药公司", "一家设计院", "一家外贸公司", "一家培训机构", "一家电商公司"]

# 装修档次和风格。依据和算法都在 DATA.md，先按真实数据，不为平衡改
## h.grade 是第几档。0 是最差的破旧档：上一任老板留下的样子，自己不能选。破旧是用旧了的经济型，按经济型算价；廉价是招待所，房价按一星和二星的真实差距算，所以比破旧还便宜。
## price 是合理价和房价上限的倍数（杭州各档平均房价之比）；pull 是按合理价卖时多出来的吸引力（由各档入住率反推）；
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

# 替业主管理
const OWNERS := ["一位退休的老板", "一家房产公司", "两兄弟", "一位移民国外的业主", "一家投资公司"]
const MANAGED_MAX := 4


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

var s: Dictionary = {}


# ---------- 随机数：每一天、每个用途各有独立的随机流，玩家的操作不会改变城市的命运 ----------

func _rng(day: int, stream: int) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = int(s.seed) * 1000003 + day * 9176 + stream * 7919 + 17
	return r


static func _poisson(r: RandomNumberGenerator, mean: float) -> int:
	if mean > 300.0:  # 太大时 exp(-mean) 会变成 0，拆成两半
		return _poisson(r, mean / 2.0) + _poisson(r, mean / 2.0)
	var limit := exp(-mean)
	var k := 0
	var p := r.randf()
	while p > limit:
		k += 1
		p *= r.randf()
	return k


# ---------- 城市 ----------

## 一栋楼或者一家酒店在哪座城市
static func city_id(x: Dictionary) -> String:
	return LOTS[int(x.get("lot", x.get("id", 0)))].get("city", "hz")


static func town(x: Dictionary) -> Dictionary:
	return CITIES[city_id(x)]


static func city_lots(city: String) -> Array:
	return LOTS.filter(func(lot): return city_id(lot) == city)


# ---------- 开局 ----------

func new_game(game_seed: int) -> void:
	s = {
		"version": 1, "seed": game_seed, "day": 0, "clock": 1.0, "over": "", "over_text": "", "final_worth": 0,
		"hotels": [], "event": {}, "queue": [], "week_open": false,
		"calendar": [], "calendar_until": 0,
		"history": [], "timeline": [], "last_report": {},
		"rival_lag": [], "rival_gap": 0, "rival_count": 0, "rules": 3,
		"econ": [], "credit": 50.0, "news": [], "assets": [], "bonds": [], "deals": 0,
		"co": {}, "sel": 0, "next_id": 0, "city": "hz",
	}
	_extend_calendar()
	_extend_econ()


## 旧版本的存档缺少新字段，用默认值补上
func migrate() -> void:
	var fresh := {"clock": 1.0, "queue": [], "econ": [], "credit": 50.0, "news": [], "assets": [], "bonds": [], "deals": 0, "co": {}, "sel": 0, "next_id": 0, "city": "hz", "rules": 1}
	for k in fresh:
		if not s.has(k):
			s[k] = fresh[k]
	_extend_econ()
	for rec in s.history:
		if not rec.has("op"):
			rec.op = rec.profit
	if int(s.rules) < 2:  # v0.1.2 以前的存档：换成杭州的租金
		for h in s.hotels:
			h.rent = int(LOTS[h.lot].rent)
			if h.get("owned", false):  # 当年按月租 48 倍买的楼，市价仍按 48 倍算，不会一夜暴富
				h.price_months = 48
	if int(s.rules) < 3:  # 只有一家酒店的存档：把钱、贷款和周报搬到公司名下
		var h0: Dictionary = s.hotels[0]
		s.co = _make_company()
		for k in ["cash", "loans", "dscr", "dscr_bad", "op_days", "neg_days"]:
			s.co[k] = h0.get(k, s.co[k])
			h0.erase(k)
		for x in s.co.loans:
			if x.name == "买楼贷款":
				x.hotel = 0
		s.co.founded = int(h0.opened)
		s.co.jobs = h0.get("jobs", []).filter(func(j): return j.kind == "sell")
		h0.jobs = h0.get("jobs", []).filter(func(j): return j.kind != "sell")
		h0.hist = s.history.slice(-26).duplicate(true)
		h0.report = s.last_report.duplicate(true)
		for i in s.hotels.size():
			s.hotels[i].id = i
			s.hotels[i].lease_end = maxi(int(s.hotels[i].opened) + LEASE_DAYS, int(s.day) + 60)
		s.next_id = s.hotels.size()
		s.sel = 0
	s.rules = 3
	for h in s.hotels:
		if not h.has("bare"):  # 分成接手和空楼以前就开着的店
			h.bare = false
			h.free_days = 0
		if not h.has("kiosk"):  # 以前一名前台就能开业：开着的店白送一台自助机，不会突然停业
			h.kiosk = h.open or not h.player
			if h.open:
				h.policy.desk = maxi(int(h.policy.desk), min_desk(h))
		var no_team: bool = not h.has("team")
		var blank := _make_hotel(LOTS[h.lot], h.name, h.player)
		for k in blank:
			if not h.has(k):
				h[k] = blank[k]
		for k in blank.policy:
			if not h.policy.has(k):
				h.policy[k] = blank.policy[k]
		if no_team:  # 有性格以前的老员工，都当作普通人
			for role in ROLE_NAME:
				h.team[role] = range(staff(role, h)).map(func(_i): return _person(role, true)) if h.player else []
			for p in people_of(h):
				p.mood = float(h.mood)
	var company := _make_company()
	for k in company:
		if not s.co.has(k):
			s.co[k] = company[k]
	var weeks: Array = [s.co.wk]
	for h in s.hotels:
		weeks.append(h.wk)
		if not h.report.is_empty():
			weeks.append(h.report.week)
	if not s.last_report.is_empty():
		weeks.append(s.last_report.week)
	var week := _blank_week()
	for w in weeks:
		for k in week:
			if not w.has(k):
				w[k] = week[k]


## 开业前的一次性杂费：消防检测和旅客登记设备（固定），第一批床单毛巾和大扫除（按房间，档次越高越贵）。
## 接手的店能用原来的设备和大部分床单，便宜很多
func opening_cost(lot: Dictionary, build := {}) -> int:
	if not lot.get("bare", false):
		return TAKE_ROOM * int(lot.rooms) + TAKE_FIXED
	var style: String = build.get("style", lot.get("style", ""))
	return OPEN_ROOM[int(STYLES[style].tier) if style != "" else 0] * int(lot.rooms) + OPEN_FIXED


## 接手要付给原老板的转让费。破旧的和空楼不用付；装修越新越贵
static func takeover_fee(lot: Dictionary) -> int:
	if lot.get("style", "") == "":
		return 0
	return int(snappedf(int(lot.get("fee", FEE_ROOM)) * int(lot.rooms) * maxf(0.0, float(lot.cond) - 50.0) / 25.0, 1000.0))


## 空楼按选好的风格装修要多少钱
func fit_out_cost(lot: Dictionary, style: String) -> int:
	return renovation_cost({"rooms": lot.rooms, "lot": lot.id}, style) if style != "" else 0


## 接手的店，热水设备真正的老化程度。同一局里是固定的，签约前请人查过才知道
func old_wear(lot: Dictionary) -> float:
	return minf(95.0, 100.0 - float(lot.cond) + _rng(0, 700 + int(lot.id)).randf_range(0.0, OLD_WEAR))


## 接手时跟过来的旧评价：[day, total, n]。停业过的店近 90 天没有评价
func old_reviews(lot: Dictionary) -> Array:
	if lot.get("closed", false):
		return []
	var old: bool = not lot.has("style")
	var count: int = OLD_REVIEWS[0 if old else 1]
	var pool: Array = OLD_QUOTES[0 if old else 1]
	var r := _rng(int(lot.id), 91)
	var list: Array = []
	for i in count:
		var day: int = int(s.day) - 88 + int(round(88.0 * i / maxf(1.0, count - 1)))
		list.append([day, float(pool[r.randi() % pool.size()]), 1])
	return list


func old_review_avg(lot: Dictionary) -> float:
	var list := old_reviews(lot)
	if list.is_empty():
		return 0.0
	var total := 0.0
	var n := 0.0
	for b in list:
		total += float(b[1])
		n += float(b[2])
	return total / n


func scouted(lot: Dictionary) -> bool:
	return s.get("scouted", []).has(int(lot.id))


## 签约前请人检查热水设备，当场出结果
func scout(lot: Dictionary) -> bool:
	if lot.get("bare", false) or scouted(lot) or (not s.hotels.is_empty() and int(live_cash({})) < INSPECT_COST):
		return false
	if not s.has("scouted"):
		s.scouted = []
	s.scouted.append(int(lot.id))
	if not s.hotels.is_empty():
		_co_pay(INSPECT_COST)
	return true


func deposit(lot: Dictionary) -> int:
	return int(lot.rent) * 2


## 大楼的房东给一个月免租期，空楼给四个月，签约时不用交第一个月租金
func first_rent(lot: Dictionary) -> int:
	return 0 if big(lot) > 1.0 or lot.get("bare", false) else int(lot.rent)


## crew 是签约前就招好的人（desk / cleaners / tech 各几个，mgr 是店长），签约当天就在岗。
## build：sign 店名（所有店都要），style 装修风格（空楼必填），bare 明确标记租空楼。
func choose_lot(lot_id: int, crew := {}, build := {}) -> void:
	var lot := site(lot_id, _build_is_bare(lot_id, build))
	var left := cash_after_signing(lot, crew, build) + fit_out_cost(lot, build.get("style", ""))  # 装修费在开工时付
	if s.city != city_id(lot):  # 第一家店在哪，这一局就在哪座城市
		s.city = city_id(lot)
		s.calendar = []
		s.calendar_until = 0
		_extend_calendar()
	s.co = _make_company()
	s.co.cash = left
	s.hotels = []
	_add_hotel(lot, "我的酒店", crew, build)
	_spawn_rival()
	_note("在%s租下%s，剩余现金 ¥%s" % [lot.area, "一栋空楼" if lot.get("bare", false) else lot.name, money(s.co.cash)])


## 一个区域里要租的楼：原老板转让的那家，或者空楼。空楼一直有，同一个区域可以开很多家
static func site(lot_id: int, bare: bool) -> Dictionary:
	var lot: Dictionary = LOTS[lot_id]
	if not bare or lot.get("bare", false):
		return lot
	lot = lot.duplicate()
	lot.bare = true
	lot.erase("style")
	return lot


## 再租一栋。钱够就行；接手的店每个区域只有一家，接过就没了
func expand(lot_id: int, crew := {}, build := {}) -> bool:
	if expand_blocker(lot_id, crew, build) != "":
		return false
	var lot := site(lot_id, _build_is_bare(lot_id, build))
	s.co.cash -= signing_cost(lot, crew, build)  # 只减该付的，今天还没到账的收入要留着
	var h := _add_hotel(lot, "%s店" % lot.area, crew, build)
	s.sel = int(h.id)
	h.wk.other += opening_cost(lot, build) + _people(crew) * HIRE_COST
	h.wk.rent += first_rent(lot)
	h.wk.capex += takeover_fee(lot) + _kiosk(crew)
	_note("第 %d 家店：在%s租下%s，剩余现金 ¥%s" % [mine().size(), lot.area, "一栋空楼" if lot.get("bare", false) else lot.name, money(s.co.cash)])
	return true


## 大楼的房东要看经营记录，新手租不到。空字符串表示可以
func lot_blocker(lot: Dictionary) -> String:
	return "大楼房东只租给经营满 %d 周的人" % BIG_WEEKS if big(lot) > 1.0 and s.history.size() < BIG_WEEKS else ""


static func _build_is_bare(lot_id: int, build: Dictionary) -> bool:
	return LOTS[lot_id].get("bare", false) or build.get("bare", false) or build.get("style", "") != ""


## 为什么不能租这栋；空字符串表示可以
func expand_blocker(lot_id: int, crew := {}, build := {}) -> String:
	var lot := site(lot_id, _build_is_bare(lot_id, build))
	if city_id(lot) != s.city:
		return "这栋楼不在%s" % CITIES[s.city].name
	if not lot.get("bare", false) and takeover_blocker(lot_id) != "":
		return takeover_blocker(lot_id)
	if lot_blocker(lot) != "":
		return lot_blocker(lot)
	if not build.is_empty() and str(build.get("sign", "")).strip_edges() == "":
		return "先给酒店起个名字"
	if lot.get("bare", false) and build.get("style", "") == "":
		return "空楼要先选装修风格"
	if build.get("style", "") != "" and style_blocker({"lot": lot_id}, build.style) != "":
		return style_blocker({"lot": lot_id}, build.style)
	var short := -cash_after_signing(lot, crew, build)
	return "现金还差 ¥%s" % money(short) if short > 0 else ""


## 这个区域转让的那家店为什么接不了；空字符串表示可以
func takeover_blocker(lot_id: int) -> String:
	if LOTS[lot_id].get("bare", false):
		return "这里没有要转让的店"
	var who := lot_user(lot_id)
	if not who.is_empty():
		return "转让的店你已经接了" if who.player else "转让的店被%s接走了" % who.name
	return "转让的店你接过一次，没有第二家了" if s.get("taken", []).has(lot_id) else ""


## 谁在用原老板的那栋楼，没人用返回空。玩家租的空楼是另外的楼，不算
func lot_user(lot_id: int) -> Dictionary:
	for h in s.hotels:
		if int(h.lot) == lot_id and not h.built:
			return h
	return {}


func _add_hotel(lot: Dictionary, title: String, crew: Dictionary, build := {}) -> Dictionary:
	var h := _make_hotel(lot, title, true)
	var custom_sign := str(build.get("sign", "")).strip_edges()
	if custom_sign != "":
		h.sign = custom_sign
	if h.bare:
		h.wear = 0.0
	else:  # 原老板的设备和评价一起接过来，新老板可以换店名
		if not s.has("taken"):
			s.taken = []
		s.taken.append(int(lot.id))
		h.wear = old_wear(lot)
		var old: Array = old_reviews(lot)
		h.reviews = old
		var q := _rng(int(lot.id), 92)
		var gripes: Array = ["old", "dirty", "warm", "price"] if not lot.has("style") else ["price", "dirty", "old"]
		for b in old:
			var stars := int(round(float(b[1]) / float(b[2])))
			var g: Array = [] if (stars >= 4 or (stars == 3 and q.randf() < 0.5)) else [gripes[q.randi() % gripes.size()]]
			_quote(h, int(b[0]), "business" if q.randf() < 0.5 else "family", stars, g, q, true)
		if scouted(lot):
			h.known_wear = int(round(h.wear))
			h.known_wear_day = int(s.day)
	h.policy.desk = int(crew.get("desk", 0))
	h.policy.cleaners = int(crew.get("cleaners", 0))
	h.tech = int(crew.get("tech", 0))
	_sync_team(h)
	h.kiosk = bool(crew.get("kiosk", false))
	h.mgr = crew.get("mgr", {}).duplicate()
	_register(h)
	if h.bare and build.get("style", "") != "":
		_start_reno(h, build.style)
	return h


func _register(h: Dictionary) -> void:
	h.id = int(s.next_id)
	s.next_id = int(s.next_id) + 1
	s.hotels.append(h)


func _make_company() -> Dictionary:
	return {
		"cash": 0, "loans": [], "dscr": 0.0, "dscr_bad": 0, "op_days": [], "neg_days": 0,
		"jobs": [], "flow": [], "receivables": [], "founded": int(s.day), "wk": _blank_week(), "mo": _blank_week(), "seen": _blank_week(), "books": [], "gone": [],
	}


static func _people(crew: Dictionary) -> int:
	return int(crew.get("desk", 0)) + int(crew.get("cleaners", 0)) + int(crew.get("tech", 0)) + (0 if crew.get("mgr", {}).is_empty() else 1)


## 签约当天付完押金、首月租金、开业费、转让费或装修费、招聘费还剩多少
func cash_after_signing(lot: Dictionary, crew := {}, build := {}) -> int:
	var have: int = int(town(lot).cash) - INSPECT_COST * s.get("scouted", []).size() if s.hotels.is_empty() else mini(int(s.co.cash), int(live_cash({})))
	return have - signing_cost(lot, crew, build) - fit_out_cost(lot, build.get("style", ""))


## 签约当天要付的钱：押金、开办费、头一笔租金、转让费、招人费。空楼的装修费另算
func signing_cost(lot: Dictionary, crew := {}, build := {}) -> int:
	return deposit(lot) + opening_cost(lot, build) + first_rent(lot) + takeover_fee(lot) + _people(crew) * HIRE_COST + _kiosk(crew)


static func _kiosk(crew: Dictionary) -> int:
	return KIOSK_COST if crew.get("kiosk", false) else 0


func _make_hotel(lot: Dictionary, title: String, is_player: bool) -> Dictionary:
	var fair := fair_price_of(lot, float(lot.level), float(lot.cond))
	var style: String = lot.get("style", "" if is_player else "clean")
	var h := {
		"sign": lot.name, "bare": is_player and lot.get("bare", false), "built": is_player and lot.get("bare", false), "renewed": false, "free_days": FREE_DAYS if is_player and lot.get("bare", false) else 0,
		"name": title, "player": is_player, "id": -1, "managed": false, "mgr": {}, "mult": 1.0, "deposit": deposit(lot),
		"lease_end": int(s.day) + LEASE_DAYS, "leave": -1, "hist": [], "report": {}, "op_today": 0.0, "lot": int(lot.id), "rooms": int(lot.rooms), "floors": int(lot.floors),
		"rent": int(lot.rent), "cash": 0, "cond": float(lot.cond), "wear": 100.0 - float(lot.cond),
		"known_wear": -1, "known_wear_day": -1, "dirty": 0, "occupied": 0, "late": 0, "fatigue": 20.0,
		"open": not is_player, "reno": 0, "reno_kind": "", "reopen": "", "grade": int(STYLES[style].tier) if style != "" else 0, "style": style, "gear": {}, "fac": {},
		"tough": false, "prepaid": 0, "bond_day": -1, "direct": 0.0, "corp": [], "deal": {}, "fee_due": 0.0,
		"mood": MOOD_OK, "perks": [], "star": 0, "star_day": 0,
		"fame": 0.0, "fame_weeks": 0, "viral": false, "note_day": -99, "kiosk": not is_player, "kiosk_wear": 0.0, "kiosk_broken": false,  # 对手都装了自助机
		"owned": false, "price_months": int(town(lot).price_months), "jobs": [], "board": [], "flow": [], "tech": 0,
		"loans": [],
		"lift": bool(lot.get("lift", false)), "lift_days": 0, "lift_wear": 0.0, "lift_broken": 0, "build": {}, "foundation": int(lot.foundation), "broken": 0, "broken_days": 0, "neg_days": 0, "opened": int(s.day),
		"receivables": [], "wages_due": 0.0, "util_due": 0.0, "team": {"desk": [], "cleaners": [], "tech": []}, "shut": 0, "withhold_pay": false, "arrears": false, "wage_delays": 0, "arbitrations": 0, "reviews": [], "quotes": [],
		"policy": {
			"weekday": int(round(fair / 5.0) * 5), "weekend": int(round(fair * 1.05 / 5.0) * 5),
			"surge": 10, "discount": 10, "overbook": 0, "cleaners": 0, "desk": 0, "maint": 1, "auto": true, "ota": 1, "member": 0, "pay": 1,
		},
		"wk": _blank_week(), "mo": _blank_week(), "seen": _blank_week(), "books": [], "type": "",
	}
	if is_player:  # 钱和贷款都在公司名下（s.co）
		for k in ["cash", "loans", "dscr", "dscr_bad", "op_days", "neg_days"]:
			h.erase(k)
	return h


func _blank_week() -> Dictionary:
	return {
		"nights": 0, "capacity": 0, "revenue": 0.0, "commission": 0.0, "wages": 0.0, "rent": 0.0,
		"supplies": 0.0, "utilities": 0.0, "maint": 0.0, "fixed": 0.0, "other": 0.0, "interest": 0.0, "capex": 0.0, "deals": 0.0, "fees": 0.0, "promo": 0.0, "corp": 0, "direct": 0.0,
		"noshow": 0, "walked": 0, "oversold": 0, "late_why": "", "late": 0, "turned_away": 0, "score": 0.0, "scored": 0,
		"business": 0, "family": 0, "days": [], "complaints": {},
	}


func _spawn_rival() -> void:
	var r := _rng(int(s.day), 90)
	var free: Array = []
	for lot in city_lots(s.city):
		if big(lot) == 1.0 and not lot.has("need") and lot_user(int(lot.id)).is_empty():
			free.append(lot)
	if free.is_empty():
		return
	var lot: Dictionary = free[r.randi() % free.size()]
	var h := _make_hotel(lot, CITIES[s.city].rivals[r.randi() % CITIES[s.city].rivals.size()], false)
	h.type = ["low", "high", "follow", "chance"][r.randi() % 4]
	h.cash = int(town(lot).cash) - deposit(lot) - opening_cost(lot) - int(lot.rent)
	h.policy.maint = {"low": 0, "high": 2, "follow": 1, "chance": 1}[h.type]
	h.policy.cleaners = min_cleaners(h)
	h.policy.desk = min_desk(h)
	h.tech = 1 if h.type == "high" else 0
	_register(h)
	s.rival_lag = []
	s.rival_count = int(s.rival_count) + 1


# ---------- 查询 ----------

## 现在选中的那家店
func player() -> Dictionary:
	for h in s.hotels:
		if h.player and int(h.id) == int(s.sel):
			return h
	return mine()[0]


## 玩家在管的所有店，包括替别人管的
func mine() -> Array:
	return s.hotels.filter(func(h): return h.player)


## 玩家自己的店，不含替别人管的
func own() -> Array:
	return s.hotels.filter(func(h): return h.player and not h.managed)


func hotel(id: int) -> Dictionary:
	for h in s.hotels:
		if int(h.id) == id:
			return h
	return {}


## 这家店花的是谁的钱（空的表示公司）：自己的店花公司的，对手和托管的店花它自己的
func wallet(h: Dictionary) -> Dictionary:
	return s.co if h.is_empty() or (h.player and not h.managed) else h


## 店多了以后，消息前面加上地段名
func _tag(h: Dictionary) -> String:
	return "%s：" % place(h) if mine().size() > 1 else ""


## 怎么称呼一家店：平时叫区域名，同一个区域有几家时叫店名
func place(h: Dictionary) -> String:
	return h.sign if mine().any(func(o): return int(o.id) != int(h.id) and int(o.lot) == int(h.lot)) else LOTS[h.lot].area


## 一家店有多大机会被看到：楼越大越多；同一个区域开得越多，每家分到的越少
func draw_of(h: Dictionary) -> float:
	var n := 0
	for o in s.hotels:
		n += 1 if int(o.lot) == int(h.lot) and o.open and int(o.id) != int(h.id) else 0
	return big(LOTS[h.lot]) / (1.0 + CROWD * n)


static func big(lot: Dictionary) -> float:
	return float(lot.get("big", 1.0))


## 生意覆盖了几个街区：店越多、楼越大，能接触到的客人越多，周边别家酒店也越多
func reach() -> float:
	var t := 0.1
	for h in mine():
		if h.open:
			t += 0.9 * big(LOTS[h.lot])
	return maxf(1.0, t)


func rival() -> Dictionary:
	for h in s.hotels:
		if not h.player:
			return h
	return {}


static func has_stairs_problem(h: Dictionary) -> bool:
	return int(h.floors) >= 3 and (not h.lift or int(h.lift_broken) > 0)


## 前台的标准人数：三班各 1 人，或者 1 人加自助入住机
static func full_desk(h: Dictionary) -> int:
	return (DESK_KIOSK if kiosk_works(h) else DESK_SHIFTS) + int((int(h.rooms) - 1) / ROOMS_PER_DESK)


## 有自助机，而且没坏
static func kiosk_works(h: Dictionary) -> bool:
	return h.get("kiosk", false) and not h.get("kiosk_broken", false)


## 最少几名前台能开业。没有自助机时可以比标准少 1 人，剩下的人强制加班。自助机坏了不用停业，但前台要加班
static func min_desk(h: Dictionary) -> int:
	return (DESK_KIOSK if h.get("kiosk", false) else DESK_LEAST) + int((int(h.rooms) - 1) / ROOMS_PER_DESK)


## 前台在强制加班
static func overtime(h: Dictionary) -> bool:
	return int(h.policy.desk) > 0 and int(h.policy.desk) < full_desk(h)


static func min_cleaners(h: Dictionary) -> int:
	return int(ceil(int(h.rooms) / float(ROOMS_PER_CLEANER)))


## 签约时默认带的人：前台按标准人数，客房按最少人数
static func least_crew(lot: Dictionary, kiosk := true) -> Dictionary:
	return {"desk": full_desk({"rooms": lot.rooms, "kiosk": kiosk}), "cleaners": min_cleaners(lot), "tech": 0, "kiosk": kiosk}


## 按房间数，这个岗位该有几个人。客房按入住七成半、员工不累来算
static func need_staff(role: String, h: Dictionary) -> int:
	var rooms := int(h.rooms)
	match role:
		"desk": return maxi(full_desk(h), (DESK_KIOSK if kiosk_works(h) else DESK_SHIFTS) + int((rooms - 1) / ROOMS_PER_CLERK))
		"cleaners": return maxi(min_cleaners(h), int(round((rooms * 0.75 / LOAD_OK - OWNER_EASY) / CLEAN_EASY)))
	return 0 if rooms <= ROOMS_SELF_FIX else int(ceil(rooms / float(ROOMS_PER_TECH)))


## 签约时建议带的人，每个岗位都够
static func fit_crew(lot: Dictionary, kiosk := true) -> Dictionary:
	var h := {"rooms": lot.rooms, "kiosk": kiosk}
	return {"desk": need_staff("desk", h), "cleaners": need_staff("cleaners", h), "tech": need_staff("tech", h), "kiosk": kiosk}


## 这个岗位缺几成人，0 是不缺。对手的店不算
static func short_share(role: String, h: Dictionary) -> float:
	var need := need_staff(role, h)
	if not h.player or need == 0 or (role == "desk" and int(h.rooms) <= ROOMS_PER_CLERK):  # 小店客人少，不会排队
		return 0.0
	return maxf(0.0, need - staff_of(role, h)) / need


static func staff_of(role: String, h: Dictionary) -> int:
	return int(h.tech) if role == "tech" else int(h.policy[role])


## 房间多、人太少，会出什么问题
static func short_text(h: Dictionary) -> Array:
	var out: Array = []
	for role in ROLE_NAME:
		if short_share(role, h) > 0.0:
			out.append("%d 间房该有 %d 名%s，少 %d 人：%s" % [h.rooms, need_staff(role, h), ROLE_NAME[role], need_staff(role, h) - staff_of(role, h), SHORT_WHY[role]])
	return out


static func has_min_staff(h: Dictionary) -> bool:
	return int(h.policy.desk) >= min_desk(h) and int(h.policy.cleaners) >= min_cleaners(h)


## 好保养要维修工够才算数，不够就按普通保养算
static func upkeep(h: Dictionary) -> int:
	return mini(int(h.policy.maint), 1 if int(h.tech) < maxi(1, need_staff("tech", h)) else 2)


static func wages_month(where: Dictionary, desk: int, cleaners: int, tech: int) -> int:
	var wage: Dictionary = town(where).wage
	return desk * int(wage.desk) + cleaners * int(wage.cleaners) + tech * int(wage.tech)


static func wages_week(h: Dictionary) -> float:
	var people := int(h.policy.desk) + int(h.policy.cleaners) + int(h.tech)
	var base := wages_month(h, int(h.policy.desk), int(h.policy.cleaners), int(h.tech)) * (1.0 + float(PAY[h.policy.get("pay", 1)]))
	return (base + people * perk_cost(h) + int(h.get("mgr", {}).get("wage", 0))) * 12.0 / 52.0


## 一个岗位每人每月的工资，按这家店定的水平
static func wage_of(h: Dictionary, role: String) -> int:
	return int(round(float(town(h).wage[role]) * (1.0 + float(PAY[h.policy.pay])) / 10.0) * 10)


## 每人每月的福利开销
static func perk_cost(h: Dictionary) -> int:
	var t := 0
	for k in h.get("perks", []):
		t += int(PERKS[k].cost)
	return t


## 每周的开销折成每月，给界面显示用
static func per_month(week: float) -> int:
	return int(round(week * 52.0 / 12.0 / 10.0) * 10)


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


static func fair_price_of(where: Dictionary, level: float, cond: float) -> float:
	return float(town(where).price) * level * (0.62 + 0.45 * cond / 100.0)


func fair_price(h: Dictionary) -> float:
	return fair_price_of(h, place_of(h, "level"), float(h.cond)) * class_price(h) * (1.0 + gear_sum(h, "price") + fac_sum(h, "price"))


## 这座城市里，一档的房价是经济型的几倍
static func tier_price(where: Dictionary, grade: int) -> float:
	return float(town(where).class.get(grade, TIERS[grade].price))


## 档次和星级把房价抬高到几倍
static func class_price(h: Dictionary) -> float:
	return tier_price(h, int(h.grade)) * (1.0 + float(STARS.get(int(h.star), {}).get("price", 0.0)))


## 已装设备在某一项上的总效果，按装了的房间比例算。快用坏的只剩一半效果
func gear_sum(h: Dictionary, key: String) -> float:
	var t := 0.0
	for k in h.gear:
		t += float(GEAR[k][key]) * gear_share(h, k) * (0.5 if gear_age(h, k) > 0.85 else 1.0)
	return t


func gear_share(h: Dictionary, k: String) -> float:
	return minf(1.0, h.gear[k].rooms.size() / float(h.rooms)) if h.gear.has(k) else 0.0


## 用了寿命的几成，到 1 就报废
func gear_age(h: Dictionary, k: String) -> float:
	return (int(s.day) - int(h.gear[k].day)) / float(GEAR[k].life)


## 评分比客人对这一档的期待高多少，低于期待是负的。破旧店没有期待，评分高低都不影响客人来不来
func rating_gap(h: Dictionary) -> float:
	return 0.0 if int(h.grade) == 0 else rating(h) - (3.8 if int(h.grade) == 1 else 4.0)


## 近 90 天滑动平均。8 条 3.9 分的中性垫底，让评价少的店前期变化快、又不会一两个差评就归零
func rating(h: Dictionary) -> float:
	var total := 3.9 * 8.0
	var n := 8.0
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
	var t := float(s.co.cash) + assets_value() - debt() + receivable_total(s.co)
	for h in own():
		t += receivable_total(h) + (building_value(h) if h.owned else float(held(h))) - float(h.wages_due) - float(h.util_due)
	for h in mine():
		t += float(h.fee_due)
	return t


## 转让费：每家店过去 13 周平均周利润的 26 倍，再按评分打折或加价。不满 13 周按不满的周数打折。
func goodwill() -> float:
	var t := 0.0
	for h in own():
		t += goodwill_of(h)
	return t


func goodwill_of(h: Dictionary) -> float:
	if sell_blocker(h) != "":
		return 0.0
	var n: int = mini(13, h.hist.size())
	var total := 0.0
	for i in n:
		total += float(h.hist[-1 - i].profit)
	return maxf(0.0, total / 13.0 * 26.0 * clampf(0.4 + (rating(h) - 3.0) * 0.6, 0.2, 1.3))


## 为什么没人肯接这家店；空字符串表示可以转让
static func sell_blocker(h: Dictionary) -> String:
	return "破旧的店没人接，先翻修或装修才能转让" if int(h.grade) == 0 and not h.renewed else ""


## 把一家店转让出去能拿到多少：转让费，加退回的押金或卖楼的钱（先还清这栋楼的贷款）
func transfer_value(h: Dictionary) -> float:
	var t := goodwill_of(h) - float(h.wages_due) - float(h.util_due)
	if not h.owned:
		return t + float(held(h))
	return t + building_value(h) * (1.0 - SELL_COST) - loan_on(h)


func loan_on(h: Dictionary) -> float:
	var t := 0.0
	for x in s.co.loans:
		if int(x.get("hotel", -1)) == int(h.id):
			t += float(x.left)
	return t


## 转让一家店，别的店继续开
func transfer(h := player()) -> bool:
	var got := transfer_value(h)
	if h.managed or sell_blocker(h) != "" or own().size() < 2 or float(s.co.cash) + got < 0.0:
		return false
	var id := int(h.id)
	s.co.loans = s.co.loans.filter(func(x): return int(x.get("hotel", -1)) != id)
	s.co.cash = int(round(float(s.co.cash) + got))
	s.co.wk.deals = float(s.co.wk.deals) + got
	_note("转让%s店，到手 ¥%s" % [place(h), money(got)])
	_remove_hotel(h)
	return true


## 店没了：没到账的企业账款留给公司，这家店的突发事件作废
func _remove_hotel(h: Dictionary) -> void:
	var id := int(h.id)
	if not h.managed:
		s.co.receivables.append_array(h.receivables)
		_add_week(s.co.mo, month_now(h))  # 这个月已经赚的或亏的，还算公司的
		s.co.gone.append({"name": place(h) + "（已转走）", "profit": week_profit(h.mo)})
	s.hotels = s.hotels.filter(func(x): return int(x.id) != id)
	s.queue = s.queue.filter(func(e): return int(e.get("hotel", -1)) != id)
	if int(s.event.get("hotel", -1)) == id:
		s.event = {} if s.queue.is_empty() else s.queue.pop_front()
	if int(s.sel) == id:
		s.sel = int(mine()[0].id)


func sale_value() -> float:
	return net_worth() + goodwill()


func debt() -> float:
	var t := 0.0
	for x in s.co.loans:
		t += float(x.left)
	return t


## 不算加盖、电梯和经济周期的楼价
func base_price(h: Dictionary) -> float:
	return float(int(LOTS[h.lot].rent) * int(h.price_months))


## 楼的市价，随经济周期波动。加盖和电梯只能收回一部分成本。
func building_value(h: Dictionary) -> float:
	var lot: Dictionary = LOTS[h.lot]
	var extra: float = maxi(0, int(h.floors) - int(lot.floors)) * per_floor(h) * FLOOR_ROOM_COST * float(town(h).fit) * 0.8
	if h.lift and not LOTS[h.lot].get("lift", false):
		extra += LIFT_COST * 0.6
	return (base_price(h) + extra) * (1.0 + 0.22 * econ(int(s.day)))


static func per_floor(h: Dictionary) -> int:
	return int(LOTS[h.lot].rooms) / int(LOTS[h.lot].floors) - (1 if h.lift and not LOTS[h.lot].get("lift", false) else 0)


## 每周的场地成本：租金，或者自有楼的房产税和保险
## 押在房东那里的钱：押金，加上预付了还没用完的房租
static func held(h: Dictionary) -> int:
	return int(h.deposit) + int(h.get("prepaid", 0)) * int(h.rent)


func rent_week(h: Dictionary) -> float:
	if h.owned:
		return base_price(h) * OWNER_TAX_YEAR / 52.0
	if int(s.day) - int(h.opened) < int(h.free_days):
		return 0.0
	return float(h.rent) * 7.0 / 30.0


static func monthly_payment(amount: float, year_rate: float, months: int) -> float:
	var m := maxf(0.0001, year_rate / 12.0)
	return amount * m / (1.0 - pow(1.0 + m, -months))


## 银行考核用的每月还款。一年期的本金到期才还，考核时摊到 12 个月里，免得平时太松、到期那个月突然不合格
func debt_service() -> float:
	var t := 0.0
	for x in s.co.loans:
		t += monthly_payment(x.left, x.rate, TERMS[0] if x.fixed else x.months)
	return t


## 一笔贷款下次真正要付的钱。passed 是已经又过了几个月
static func loan_due(x: Dictionary, passed := 0) -> float:
	if not x.fixed:
		return monthly_payment(x.left, x.rate, x.months) if int(x.months) > passed else 0.0
	var interest: float = float(x.left) * float(x.rate) / 12.0
	return interest + float(x.left) if int(x.months) == passed + 1 else (interest if int(x.months) > passed else 0.0)


## 所有贷款下次一共要付的钱
func loans_due(passed := 0) -> float:
	var t := 0.0
	for x in s.co.loans:
		t += loan_due(x, passed)
	return t


## 过去 13 周平均每周的经营利润（不算利息和一次性支出）。不满 13 周按不满的打折。
func operating_week() -> float:
	var n: int = mini(13, s.history.size())
	var total := 0.0
	for i in n:
		total += float(s.history[-1 - i].op)
	return total / 13.0


## 还能借多少经营贷款：看经营利润、信用，以及自有楼的抵押空间
func credit_line(months := TERM_MONTHS) -> int:
	if s.history.size() < 13:
		return 0
	var by_profit := maxf(0.0, operating_week() * 52.0) * (0.7 + float(s.credit) / 100.0)
	var room := by_profit - debt()
	var homes := 0.0
	for h in own():
		homes += building_value(h) if h.owned else 0.0
	room = maxf(room, homes * MORTGAGE_LTV - debt()) if homes > 0.0 else room
	# 银行也会算还款能力，不会借到一借就违约
	var op_month := maxf(0.0, operating_week() * 30.0 / 7.0)
	var spare := op_month / 1.35 - debt_service()
	var by_dscr := spare / monthly_payment(1.0, loan_rate(months), months)
	return maxi(0, int(minf(room, by_dscr) / 10000.0) * 10000)


func borrow(amount: int, months := TERM_MONTHS) -> bool:
	if amount <= 0 or months not in TERMS or amount > credit_line(months):
		return false
	_add_loan("经营贷款", amount, months)
	s.co.cash = int(s.co.cash) + amount
	_note("借了 ¥%s，%d 年期，%s利率 %.1f%%" % [money(amount), months / 12, "固定" if s.co.loans[-1].fixed else "浮动", s.co.loans[-1].rate * 100.0])
	return true


## 一年期的 fixed 是 true：利率固定，本金到期一次还
func _add_loan(title: String, amount: float, months: int, of_hotel := -1) -> void:
	s.co.loans.append({"name": title, "left": float(amount), "rate": loan_rate(months, of_hotel >= 0), "fixed": months <= TERMS[0], "term": months, "months": months, "since": int(s.day), "hotel": of_hotel})


## 提前还清一笔贷款
func repay(index: int) -> bool:
	var x: Dictionary = s.co.loans[index]
	if float(s.co.cash) < float(x.left):
		return false
	s.co.cash = int(round(float(s.co.cash) - float(x.left)))
	_note("提前还清%s ¥%s" % [x.name, money(x.left)])
	s.co.loans.remove_at(index)
	if s.co.loans.is_empty():
		s.co.dscr_bad = 0
	return true


# ---------- 买楼 ----------

func down_payment(h: Dictionary) -> int:
	return int(building_value(h) * (1.0 - MORTGAGE_LTV))


## 买楼时退回租房押金，所以要拿出的现金是首付减押金
func cash_to_buy(h: Dictionary) -> int:
	return down_payment(h) - held(h)


## 买下后预计的偿债能力。低于 1.2 银行不批。
func dscr_after_buying(h: Dictionary, months := MORTGAGE_MONTHS) -> float:
	var op := (operating_week() + rent_week(h) - base_price(h) * OWNER_TAX_YEAR / 52.0) * 30.0 / 7.0
	return op / (debt_service() + monthly_payment(building_value(h) * MORTGAGE_LTV, loan_rate(months, true), months))


func can_buy(h := player(), part := 1.0, months := MORTGAGE_MONTHS) -> bool:
	return buy_blocker(h, part, months) == ""


## 为什么现在不能买；空字符串表示可以。part 是按市价的几成成交
func buy_blocker(h := player(), part := 1.0, months := MORTGAGE_MONTHS) -> String:
	if h.managed:
		return "这是业主的楼"
	if h.owned:
		return "已经是你的楼"
	if s.history.size() < 13:
		return "要先经营满 13 周，银行才肯给买楼贷款。"
	var short := int(down_payment(h) * part) - held(h) - int(s.co.cash)
	if short > 0:
		return "首付还差 ¥%s。" % money(short)
	if dscr_after_buying(h, months) < 1.35:
		return "贷 %d 年，买楼后的偿债能力只有 %.2f，银行要求 1.35。" % [months / 12, dscr_after_buying(h, months)]
	return ""


func buy_building(months := MORTGAGE_MONTHS, h := player(), part := 1.0) -> bool:
	if months not in BUY_TERMS or not can_buy(h, part, months):
		return false
	var price := building_value(h) * part
	s.co.cash = int(s.co.cash) + held(h) - int(price * (1.0 - MORTGAGE_LTV))
	_add_loan("买楼贷款", price * MORTGAGE_LTV, months, int(h.id))
	h.owned = true
	h.leave = -1
	_note(_tag(h) + "买下整栋楼，楼价 ¥%s，首付 ¥%s" % [money(price), money(price * (1.0 - MORTGAGE_LTV))])
	return true


# ---------- 加盖和电梯 ----------

func floor_cost(h: Dictionary) -> int:
	return int(per_floor(h) * FLOOR_ROOM_COST * float(town(h).fit)) + PERMIT_FEE + (FOUNDATION_COST if int(h.floors) >= int(h.foundation) else 0)


## 为什么现在不能加盖；空字符串表示可以
func floor_blocker() -> String:
	var h := player()
	if h.managed:
		return "这是业主的楼"
	if not h.owned:
		return "租来的楼不能加盖，要先买下来"
	if not h.build.is_empty() or int(h.lift_days) > 0 or int(h.reno) > 0:
		return "正在施工，完工后才能再动工"
	if int(h.floors) >= int(LOTS[h.lot].max_floors):
		return "已经到城市规划的限高（%d 层）" % int(LOTS[h.lot].max_floors)
	if int(wallet(h).cash) < floor_cost(h):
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
	if int(wallet(h).cash) < LIFT_COST:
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
	wallet(h).cash = int(round(float(wallet(h).cash) - amount))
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
			_note(_tag(h) + "电梯装好了，每层少一间房，现在 %d 间" % h.rooms)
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
			_note(_tag(h) + "加盖申请被驳回，可以重新申请")
			s.news.append(_tag(h) + "加盖申请被驳回，审批费不退。可以重新申请。")
			return
		_capex(h, h.build.cost)
		_stage(h, "work", r.randi_range(4, 6) * 7, true)
		_note(_tag(h) + "审批通过，开始施工，付工程款 ¥%s" % money(h.build.cost))
		s.news.append(_tag(h) + "加盖审批通过，已经开工，付了工程款 ¥%s。" % money(h.build.cost))
	elif not h.build.delayed and r.randf() < 0.35:
		var more := float(h.build.cost) * r.randf_range(0.10, 0.25)
		var weeks := r.randi_range(1, 3)
		_capex(h, more)
		h.build.delayed = true
		_stage(h, "work", weeks * 7, true)
		_note(_tag(h) + "施工延期 %d 周，超支 ¥%s" % [weeks, money(more)])
		s.news.append(_tag(h) + "施工出了问题：延期 %d 周，多花 ¥%s。" % [weeks, money(more)])
	elif int(h.floors) + 1 >= LIFT_REQUIRED and not h.lift:
		h.build.stage = "wait_lift"
		_note(_tag(h) + "新楼层盖好了，但没有电梯，验收不通过")
		s.news.append(_tag(h) + "新楼层盖好了，但 %d 层楼必须有电梯，验收不通过，暂时不能用。" % (int(h.floors) + 1))
	else:
		_finish_floor(h)


func _finish_floor(h: Dictionary) -> void:
	h.floors = int(h.floors) + 1
	h.foundation = maxi(int(h.foundation), int(h.floors))
	h.rooms = int(h.rooms) + per_floor(h)
	h.build = {}
	_note(_tag(h) + "第 %d 层开放，现在 %d 间房" % [h.floors, h.rooms])
	s.news.append(_tag(h) + "第 %d 层通过验收，现在有 %d 间房。" % [h.floors, h.rooms])
	if h.open and not has_min_staff(h):
		_shut(h)
		s.news.append(_tag(h) + "房间变多，人手低于最少配置，酒店停业。请马上招人。")
		_note(_tag(h) + "加盖后人手不足，酒店停业")


# ---------- 每月还款 ----------

func _bank_month() -> void:
	if s.co.loans.is_empty():
		return
	var service := debt_service()
	var keep: Array = []
	for x in s.co.loans:
		var pay := loan_due(x)
		var interest: float = x.left * x.rate / 12.0
		_co_flow(10.5, -pay, "还%s" % x.name)
		x.left = float(x.left) - (pay - interest)
		x.months = int(x.months) - 1
		if not x.fixed and int(x.months) % 12 == 0:  # 期限都是整年，剩下的月数是 12 的倍数，就是又满了一年
			x.rate = loan_rate(int(x.term), int(x.hotel) >= 0)
		if x.fixed and int(x.months) in [1, 2]:
			s.news.append("一年期贷款还有 %d 个月到期，到时要一次还本金 ¥%s。" % [x.months, money(x.left)])
		if int(x.months) > 0 and float(x.left) > 1.0:
			keep.append(x)
	s.co.loans = keep
	s.credit = minf(100.0, float(s.credit) + 1.5)
	# 偿债能力 = 近 90 天平均每月的经营利润 ÷ 每月还款
	if s.co.op_days.size() >= 60:
		var total := 0.0
		for x in s.co.op_days:
			total += float(x)
		s.co.dscr = total / s.co.op_days.size() * 30.0 / maxf(1.0, service)
		if float(s.co.dscr) < DSCR_MIN:
			s.co.dscr_bad = int(s.co.dscr_bad) + 1
			s.credit = maxf(0.0, float(s.credit) - 8.0)
			_note("偿债能力 %.2f，低于 1.2" % s.co.dscr)
			if int(s.co.dscr_bad) >= 2:
				s.over = "foreclosed"
				s.over_text = "偿债能力连续两个月低于 1.2，银行收回了贷款。"
				s.final_worth = int(round(minf(net_worth(), 0.0)))
				_note("银行收回贷款")
			else:
				s.news.append("偿债能力只有 %.2f，低于 1.2。下个月再不达标，银行会收回贷款，游戏结束。" % s.co.dscr)
		else:
			s.co.dscr_bad = 0


func fixed_cost_week(h: Dictionary) -> float:
	return rent_week(h) + wages_week(h) + fixed_week(h) + fac_week(h) \
		+ UTIL_ROOM_WEEK * int(h.rooms) + MAINT_COST[upkeep(h)] * int(h.rooms)


func _extend_calendar() -> void:
	while int(s.calendar_until) < int(s.day) + 70:
		var start := int(s.calendar_until)
		var r := _rng(start, 50)
		# 每四周左右一次活动，日期和影响由种子决定
		var d := start + r.randi_range(3, 22)
		var shows: Array = CITIES[s.city].shows
		var kinds := [
			{"name": shows[0], "seg": "business", "mult": 1.8, "len": 3},
			{"name": shows[1], "seg": "family", "mult": 1.7, "len": 2},
			{"name": shows[2], "seg": "family", "mult": 1.6, "len": 2},
			{"name": shows[3], "seg": "business", "mult": 1.7, "len": 3},
			{"name": "台风" if month_of(d) in CITIES[s.city].storm else "暴雨预警", "seg": "all", "mult": 0.55, "len": 3},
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
	return 0.030 + 0.005 * econ(day - 56)  # 平时等于真实的 1 年期 LPR


func loan_rate(months: int, building := false) -> float:
	var credit_bonus := (float(s.credit) - 50.0) / 50.0 * 0.005
	return base_rate(int(s.day)) + (LONG_BASE if months >= 60 else 0.0) + (BUY_SPREAD if building else SPREAD) - credit_bonus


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


## 一年按 364 天算，开局那天是 3 月 1 日
static func month_of(day: int) -> int:
	return (int(day % 364 * 12 / 364) + 2) % 12 + 1


## 每个月中旬是表里的数，月与月之间平滑过渡
static func season_of(day: int, seg: String, city := "hz") -> float:
	var table: Array = CITIES[city].season[seg]
	var at := day % 364 * 12 / 364.0 - 0.5
	var i := int(floor(at))
	return lerpf(table[posmod(i, 12)], table[posmod(i + 1, 12)], at - i)


func demand_mean(day: int, seg: String) -> float:
	var season := season_of(day, seg, s.city)
	var m: float = BASE_DEMAND[seg] * float(CITIES[s.city].demand) * DOW[seg][day % 7] * season * climate(day)
	m *= 1.0 + (0.24 if seg == "business" else 0.15) * econ(day)
	for e in events_on(day):
		if e.seg == seg or e.seg == "all":
			m *= float(e.mult)
	return m


## 签约前给玩家看的估算：这个地段装成 style（空的是接手后的样子）、按够用的人手（1 名前台加自助机，房间多的再加人）、房价定得合适，一个月大概收多少、赚多少。
## 不含装修、翻修和突发事件。里面的 70、6、2.6、0.9、-0.5、3 是照 tools/speed.gd 量到的利润拟合的，误差见 DATA.md。
## low 和 high 是利润的大致范围，22 种量过的店都落在里面；occ 是全年平均入住率
func outlook(lot: Dictionary, style := "") -> Dictionary:
	var h := _make_hotel(lot, "", true)
	h.merge({"bare": false, "open": true, "kiosk": true, "free_days": 0}, true)
	if style != "":
		h.merge({"style": style, "grade": int(STYLES[style].tier)}, true)
		h.cond = float(TIERS[h.grade].cond)
	h.cond = minf(70.0, float(lot.cond)) if style == "" else float(h.cond) - 6.0  # 接手后会翻修，新装的会变旧，取几年的平均；破旧店按现在的样子算
	h.policy.merge(least_crew(lot), true)
	h.policy.desk = need_staff("desk", h)
	h.tech = need_staff("tech", h)
	var wide := maxf(1.0, 0.1 + 0.9 * big(lot))
	var fixed := rent_week(h) + wages_week(h) + fixed_week(h) + (UTIL_ROOM_WEEK + MAINT_COST[1]) * int(h.rooms) + (LIFT_WEEK if h.lift else 0)
	var fee: float = OTA_FEE[1] * (1.0 - WALK_IN if cheap(h) else 1.0)
	var supply := supply_of(h)
	var others := 2.6 if cheap(h) else (0.9 if int(h.grade) == 0 else -0.5)
	var best := {"profit": -INF}
	for k in [0.75, 0.85, 0.95, 1.05, 1.15]:
		var price: float = fair_price(h) * k
		var occ := 0.0
		var days := range(0, 364, 9)
		for day in days:
			var guests := 0.0
			for seg in SEGMENTS:
				var pull := big(lot) * exp(_utility(h, seg, price, false))
				guests += BASE_DEMAND[seg] * float(town(lot).demand) * DOW[seg][day % 7] * season_of(day, seg, city_id(lot)) * wide * pull / (pull + exp(OUTSIDE) * wide + others) * (1.0 - NO_SHOW[seg])
			var full := guests / float(h.rooms)
			occ += full / pow(1.0 + pow(full, 3.0), 1.0 / 3.0) / days.size()  # 天天有波动，快满时拒掉一些客人
		var nights := occ * int(h.rooms) * 7.0
		var profit := nights * (price * (1.0 - fee) - supply) - fixed
		if profit > best.profit:
			best = {"profit": profit, "price": price, "occ": occ, "revenue": nights * price}
	for k in ["profit", "revenue"]:
		best[k] = per_month(best[k])
	best.low = minf(best.profit * 0.3, best.profit * 1.55)
	best.high = maxf(best.profit * 0.3, best.profit * 1.55)
	return best


## 照现在的人手、房租和最近 4 周的生意，平均每月赚多少，不含贷款利息和翻修。还没做满一周时返回空的
func run_rate(h := player()) -> Dictionary:
	var weeks: Array = h.hist.slice(-4).filter(func(x): return float(x.occ) > 0.0)
	if not h.open or weeks.is_empty():
		return {}
	var revenue := 0.0
	var nights := 0.0
	for x in weeks:
		revenue += float(x.revenue) / weeks.size()
		nights += float(x.revenue) / maxf(1.0, float(x.adr)) / weeks.size()
	var last: Dictionary = h.report.week
	var fee := float(last.commission) / maxf(1.0, float(last.revenue))
	var rent := rent_week(h) if h.owned else float(h.rent) * 7.0 / 30.0  # 免租期早晚会结束
	var out := {"revenue": revenue, "variable": revenue * fee + nights * (supply_of(h) * waste_of(h) + fac_sum(h, "night")), "rent": rent, "wages": wages_week(h),
		"other": fixed_week(h) + fac_week(h) + ((UTIL_ROOM_WEEK + gear_sum(h, "week")) * waste_of(h) + MAINT_COST[upkeep(h)] + MEMBER_WEEK[h.policy.member]) * int(h.rooms) + (LIFT_WEEK if h.lift else 0)}
	for k in out:
		out[k] = per_month(out[k])
	out.profit = out.revenue - out.variable - out.rent - out.wages - out.other
	return out


## 地段水平，看同样的房间在这里能卖多贵
static func lot_rank(lot: Dictionary) -> String:
	return "一流" if lot.level >= 1.1 else ("好" if lot.level >= 1.0 else ("普通" if lot.level > 0.8 else "差"))


## 地段对这群客人的吸引力。特殊地段里必须要住的人只要便宜，升级后就不来了，只剩普通客人
static func lot_pull(h: Dictionary, seg: String) -> float:
	var lot: Dictionary = LOTS[h.lot]
	if lot.has("plain") and not cheap(h):
		return maxf(float(lot.plain[seg]), good_place(h, seg)) if famous_place(h) else float(lot.plain[seg])
	return place_of(h, seg)


## 这家店的地段条件：level 能卖多贵，cap 房价上限，business 和 family 客源。
## 网红店的客人专门冲着酒店来，“差”和“普通”地段至少按“好”地段的平均水平算；过气就变回原样
static func place_of(h: Dictionary, key: String) -> float:
	return maxf(float(LOTS[h.lot][key]), good_place(h, key)) if famous_place(h) else float(LOTS[h.lot][key])


static func famous_place(h: Dictionary) -> bool:
	return h.viral and lot_rank(LOTS[h.lot]) in ["差", "普通"]


static func good_place(h: Dictionary, key: String) -> float:
	var good := city_lots(city_id(h)).filter(func(lot): return lot_rank(lot) == "好")
	return good.reduce(func(sum, lot): return sum + float(lot[key]), 0.0) / good.size()


func _utility(h: Dictionary, seg: String, price: float, hot: bool) -> float:
	var u: float = lot_pull(h, seg)
	u += RATING_WEIGHT[seg] * rating_gap(h) * 1.6
	# 客人拿房价和同档次的店比，不会拿高档店和经济型比
	var level := class_price(h) * float(town(h).price) / PRICE_BASE
	u -= (price / level - 255.0) / PRICE_SCALE[seg]
	u += (float(h.cond) - 70.0) / 100.0
	# 地段的房价上限：再高就几乎没人来，和房间好坏无关。有活动时上限会高一些
	var cap := cap_of(h) * (1.3 if hot else 1.0)
	u -= maxf(0.0, price - cap) / (15.0 * level)
	if has_stairs_problem(h):
		u -= (0.35 if seg == "family" else 0.12) * (int(h.floors) - 2)
	u += OTA_PULL[h.policy.ota] + MEMBER_PULL[h.policy.member] * float(h.direct) / maxf(0.01, MEMBER_SHARE[h.policy.member])
	u += gear_sum(h, seg) + fac_sum(h, seg) + fac_sum(h, "price") * 255.0 / float(PRICE_SCALE[seg])
	u += float(TIERS[h.grade].pull)
	u += float(TIERS[h.grade][seg])
	u += float(STARS.get(int(h.star), {}).get("pull", 0.0))
	u += (log(1.0 + lure(h)) if below_simple(h) else FAME_PULL * float(h.fame) / 100.0) + (VIRAL_PULL if h.viral else 0.0)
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
## 不给 price 就按定好的房价算，自动涨降价看的是这个；给了就按这个房价算
func forecast(h: Dictionary, day: int, price := 0) -> Dictionary:
	var base: float = price if price > 0 else (h.policy.weekend if is_weekend(day) else h.policy.weekday)
	var r := _rng(day, 60)
	var ahead: int = maxi(0, day - int(s.day))
	var spread := 0.06 + 0.015 * ahead
	var expected := 0.0
	var wide := reach()
	if not h.open:
		return {"occ": 0.0, "low": 0.0, "high": 0.0}
	for seg in SEGMENTS:
		var pull := draw_of(h) * exp(_utility(h, seg, base, is_hot(day)))
		var total := pull + exp(OUTSIDE) * wide
		for o in s.hotels:
			if not is_same(o, h) and o.open:
				var op: float = o.policy.weekend if is_weekend(day) else o.policy.weekday
				total += draw_of(o) * exp(_utility(o, seg, op, is_hot(day)))
		expected += demand_mean(day, seg) * wide * pull / total * (1.0 - NO_SHOW[seg])
	var luck := sqrt(expected) / float(sellable(h))  # 散客人数每天忽多忽少，店越小差得越多
	expected += corp_rooms(h, day)
	var occ := expected / float(sellable(h)) * (1.0 + r.randfn(0.0, spread))
	var off := 1.6 * sqrt(spread * spread + luck * luck)
	return {"occ": clampf(occ, 0.0, 1.3), "low": clampf(occ - off, 0.0, 1.0), "high": clampf(occ + off, 0.0, 1.0)}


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
func set_policy(p: Dictionary, h := player()) -> void:
	var keep := {"desk": h.policy.desk, "cleaners": h.policy.cleaners}
	h.policy = p.duplicate()
	h.policy.merge(keep, true)


func staff(role: String, h := player()) -> int:
	return staff_of(role, h)


func hiring(role: String, h := player()) -> int:
	var n := 0
	for j in h.jobs:
		if j.kind == "hire" and j.role == role:
			n += 1
	return n


## 开过业没有。到岗日是开业那天：第一次开业以前招的人都等到那天才来，工资也从那天开始算
static func began(h: Dictionary) -> bool:
	return h.open or int(h.bond_day) >= 0


## 招一个人，几天后到岗；还没开过业的店，开业当天到岗。who 是挑好的人，不写就随便招一个
func hire(role: String, h := player(), who := {}) -> void:
	_pay(h, HIRE_COST)
	_job(h, "hire", "招%s" % ROLE_NAME[role], HIRE_DAYS, role)
	if not began(h):
		h.jobs[-1].end = INF
	if not who.is_empty():
		h.jobs[-1].who = who


# 员工的名单和性格

func _person(_role: String, plain := false, r: RandomNumberGenerator = null) -> Dictionary:
	if r == null:
		s.staff_no = int(s.get("staff_no", 0)) + 1
		r = _rng(int(s.staff_no), 900)
	var first: String = SURNAMES[r.randi() % SURNAMES.size()]
	var given := r.randi() % GIVEN.size()
	var p := {"name": first + GIVEN[given], "sex": "男" if given % 2 else "女", "log": [], "day": int(s.day) - (TRAIT_DAYS if plain else 0), "mood": MOOD_OK}
	for k in TRAITS:
		var x := r.randf()
		p[k] = 0 if plain else _trait(x)
	return p


static func _trait(x: float) -> int:
	return 1 if x < TRAIT_ODDS else (-1 if x > 1.0 - TRAIT_ODDS else 0)


## 这位店长的特点，每条写明好处或坏处
static func mgr_lines(who: Dictionary) -> Array:
	var out: Array = []
	for k in MGR_TRAITS:
		if int(who.get(k, 0)) != 0:
			out.append(MGR_TRAITS[k][int(who[k])].text)
	return out if not out.is_empty() else ["普通人：没有特别的好处或坏处"]


## 店长的性格对这家店的 key（mood / feud / waste / slow）加多少；没有店长是 0
static func mgr_sum(h: Dictionary, key: String) -> float:
	var t := 0.0
	for k in MGR_TRAITS:
		t += float(MGR_TRAITS[k].get(int(h.mgr.get(k, 0)), {}).get(key, 0.0))
	return t


## 送不送一次性用品。只有破旧和廉价能选：破旧原来就送，廉价原来就不送；别的档次一定送
static func gives_kit(h: Dictionary) -> bool:
	return h.policy.get("kit", int(h.grade) != 1) or not can_skip_kit(h)


static func can_skip_kit(h: Dictionary) -> bool:
	return int(h.grade) <= 1 and not h.bare


func set_kit(on: bool, h := player()) -> void:
	if can_skip_kit(h):
		h.policy.kit = on


## 每间夜的用品、洗涤和客人用的水电。廉价档省下的 20 里已经包括不送一次性用品
static func supply_of(h: Dictionary) -> int:
	return SUPPLY_NIGHT + int(TIERS[h.grade].get("supply", 0)) + KIT_COST * (int(gives_kit(h)) - int(int(h.grade) != 1))


## 送不送一次性用品，每条评价差几分。每档的老样子是 0
static func kit_score(h: Dictionary) -> float:
	return KIT_SCORE * (int(gives_kit(h)) - int(int(h.grade) != 1))


## 用品和水电是正常的几倍
func waste_of(h: Dictionary) -> float:
	return 1.0 + float(chaos(h).get("waste", 0.0)) + mgr_sum(h, "waste")


## 名单和人数对齐：多了人就补一个随机的，少了人就去掉最晚来的
func _sync_team(h: Dictionary) -> void:
	if not h.player:
		return
	for role in ROLE_NAME:
		var list: Array = h.team[role]
		while list.size() < staff(role, h):
			list.append(_person(role))
		while list.size() > staff(role, h):
			list.pop_back()
		for p in list:
			if not p.has("mood"):
				p.mood = float(h.mood)
			if not p.has("id"):
				s.staff_no = int(s.get("staff_no", 0)) + 1
				p.id = int(s.staff_no)
	_mean_mood(h)


## 这家店的所有员工。对手的店没有名单，是空的
func people_of(h: Dictionary) -> Array:
	var out: Array = []
	for role in h.team:
		out.append_array(h.team[role])
	return out


## 店里的心情就是每个人心情的平均
func _mean_mood(h: Dictionary) -> void:
	var list := people_of(h)
	if not list.is_empty():
		h.mood = list.reduce(func(t, p): return t + float(p.mood), 0.0) / list.size()


## 这个心情在 MOOD_TIERS 的哪一档
static func mood_tier(mood: float) -> Dictionary:
	var now: Dictionary = MOOD_TIERS[0]
	for t in MOOD_TIERS:
		if mood >= float(t.from):
			now = t
	return now


## 这些人里，几成干劲十足
static func happy_share(list: Array) -> float:
	return list.filter(func(p): return float(p.mood) >= MOOD_GREAT).size() / maxf(1.0, list.size())


## 客房员工心情差，让打扫慢几成。每个人分开算，再取平均
static func sad_slow(list: Array) -> float:
	return SAD_SLOW * list.reduce(func(t, p): return t + maxf(0.0, 60.0 - float(p.mood)) / 60.0, 0.0) / maxf(1.0, list.size())


## 心情比 MOOD_BAD 低几成，不低就是 0
static func mood_lack(mood: float) -> float:
	return maxf(0.0, MOOD_BAD - mood) / MOOD_BAD


## 每位住客有 odds 的可能时，今天的住客里至少有一位的可能
static func any_guest(h: Dictionary, odds: float) -> float:
	return 1.0 - pow(1.0 - odds, int(h.occupied))


## 心情往上（by 为正）或往下变的时候，这个人变得多快：普通人 1 倍
static func swing(p: Dictionary, by: float) -> float:
	return 1.0 + GRIT * int(p.grit) * (1.0 if by > 0.0 else -1.0)


## 店里出了好事或坏事，每个人的心情按自己的性格变。why 是原因，写进员工名单
func _cheer(h: Dictionary, by: float, why: String) -> void:
	h.mood = clampf(float(h.mood) + by, 0.0, 100.0)
	for p in people_of(h):
		_feel(p, by * swing(p, by), why)
	_mean_mood(h)


## 一个人的心情突然变了，记下原因
func _feel(p: Dictionary, by: float, why: String) -> void:
	p.mood = clampf(float(p.mood) + by, 0.0, 100.0)
	p.log = p.log.filter(func(x): return int(s.day) - int(x.day) < FEEL_DAYS).slice(-3) + [{"day": int(s.day), "by": by, "why": why}]


## 按编号找一个员工：在哪家店、什么岗位、名单上第几个。已经走了就是空的
func find_person(id: int) -> Dictionary:
	for h in mine():
		for role in h.team:
			for i in h.team[role].size():
				if int(h.team[role][i].get("id", -1)) == id:
					return {"hotel": h, "role": role, "i": i, "who": h.team[role][i]}
	return {}


## 这一周来应聘的人，至少三个；店大、要的人多，来的也多
func applicants(role: String, h := player()) -> Array:
	var gone: Array = h.team[role].map(func(p): return p.name)
	for j in h.jobs:
		gone.append(j.get("who", {}).get("name", ""))
	var r := _rng(int(s.day) / 7, 950 + 3 * int(h.id) + ROLE_NAME.keys().find(role))
	return range(maxi(3, need_staff(role, h))).map(func(_i): return _person(role, false, r)).filter(func(p): return not p.name in gone)


## 这个人看得出来的特点，每条都写明好处或坏处。待人接物一眼看得出，别的要相处久了才知道
func trait_lines(p: Dictionary, here := true) -> Array:
	var known: bool = here and int(s.day) - int(p.day) >= TRAIT_DAYS
	var out: Array = []
	for k in TRAITS:
		if int(p[k]) != 0 and (k == "serve" or known):
			out.append(TRAITS[k][int(p[k])])
	if not known:
		out.append("较不较真、扛不扛压，要相处 4 周才看得出来")
	elif out.is_empty():
		out.append("普通人：没有特别的好处或坏处")
	return out


## 走一个人：id 是谁，不写就是心情最差的。人已经不在了返回 false
func _drop(h: Dictionary, role: String, id := -1) -> bool:
	var list: Array = h.team[role]
	var worst := {}
	for p in list:
		if (id < 0 or int(p.id) == id) and (worst.is_empty() or float(p.mood) < float(worst.mood)):
			worst = p
	list.erase(worst)
	return not worst.is_empty()


## 每个岗位最少几个人，低于这个数就要停业
static func least(role: String, h: Dictionary) -> int:
	return {"desk": min_desk(h), "cleaners": min_cleaners(h), "tech": 0}[role]


# 员工之间的关系：矛盾（-1）、其乐融融（1）或恋爱（LOVE）。只有两个人在同一家店时才有影响

## 这个人现在和同店的哪些人有关系，可以同时和几个人有
func bonds_of(h: Dictionary, p: Dictionary) -> Array:
	var out: Array = []
	for q in people_of(h):
		var kind := bond_kind(p, q)
		if kind != 0:
			out.append({"kind": kind, "mate": q})
	return out


## 两个人的关系：矛盾 -1，其乐融融 1，恋爱 2，没有 0。同一对人只会有一种
func bond_kind(p: Dictionary, q: Dictionary) -> int:
	for b in s.bonds:
		if int(p.id) != int(q.id) and int(p.id) in [int(b.a), int(b.b)] and int(q.id) in [int(b.a), int(b.b)]:
			return int(b.kind)
	return 0


## 能不能谈恋爱：一男一女，两个人都还单身
func can_love(p: Dictionary, q: Dictionary) -> bool:
	return p.sex != q.sex and not s.bonds.any(func(b): return int(b.kind) == LOVE and (int(p.id) in [int(b.a), int(b.b)] or int(q.id) in [int(b.a), int(b.b)]))


## 谈恋爱的人每天都有一点可能分手，分手后变成闹矛盾
func _break_up(h: Dictionary, r: RandomNumberGenerator) -> void:
	for b in s.bonds.filter(func(x): return int(x.kind) == LOVE):
		var x := find_person(int(b.a))
		var y := find_person(int(b.b))
		if x.is_empty() or y.is_empty() or not is_same(x.hotel, h) or r.randf() >= LOVE_END:
			continue
		s.bonds.erase(b)
		_bond(h, x.who, y.who, -1, int(s.day), "分手了，见面就吵")


## 每家店大约每月必定有一次：随机一对还没有关系的人闹矛盾，或者处得特别好，处得好的有时会谈恋爱。
## 一个人可以和 A 有矛盾，同时和 B 要好；同一对人只有一种关系。每一对都有关系了就先等着
func _bond_day(day: int) -> void:
	for h in mine():
		if not h.open:
			continue
		var r := _rng(day, 730 + int(h.id))
		var wait := r.randi_range(BOND_DAYS[0], BOND_DAYS[1])
		var kind := -1 if r.randf() < 0.5 + mgr_sum(h, "feud") else 1
		_break_up(h, _rng(day, 800 + int(h.id)))
		if int(h.bond_day) < 0:  # 开业那天开始算
			h.bond_day = day + wait
		if day < int(h.bond_day):
			continue
		var list := people_of(h)
		var pairs: Array = []
		for i in list.size():
			for k in i:
				if bond_kind(list[i], list[k]) == 0:
					pairs.append([list[k], list[i]])
		if pairs.is_empty():
			continue
		h.bond_day = day + wait
		var pair: Array = pairs[r.randi() % pairs.size()]
		var couples := pairs.filter(func(x): return can_love(x[0], x[1]))
		if kind > 0 and r.randf() < LOVE_ODDS and not couples.is_empty():
			kind = LOVE
			pair = couples[r.randi() % couples.size()]
		_bond(h, pair[0], pair[1], kind, day)


func _bond(h: Dictionary, a: Dictionary, b: Dictionary, kind: int, day: int, what := "闹矛盾") -> void:
	s.bonds.append({"a": int(a.id), "b": int(b.id), "kind": kind})
	if kind == LOVE:
		s.news.append(_tag(h) + "%s和%s谈恋爱了，两个人心情都变好。不过万一分手，会变成闹矛盾。" % [a.name, b.name])
		_note(_tag(h) + "%s和%s谈恋爱了" % [a.name, b.name])
		return
	if kind > 0:
		s.news.append(_tag(h) + "%s和%s处得特别好，其乐融融，两个人心情都变好。别把两人分开。" % [a.name, b.name])
		_note(_tag(h) + "%s和%s其乐融融" % [a.name, b.name])
		return
	_note(_tag(h) + "%s和%s%s" % [a.name, b.name, what])
	var out := b if int(b.day) >= int(a.day) else a  # 默认动后来的那个
	var stay := a if is_same(out, b) else b
	var x := find_person(int(out.id))
	if not h.mgr.is_empty():  # 有店长的店，店长把后来的那个换掉
		_pay(h, FIRE_COST + HIRE_COST)
		h.team[x.role].remove_at(x.i)
		_sync_team(h)
		s.news.append(_tag(h) + "%s和%s%s，%s辞退了%s，另招了一个人（¥%s）。" % [a.name, b.name, what, h.mgr.name, out.name, money(FIRE_COST + HIRE_COST)])
		_check_bonds()
		return
	var short := ""
	if staff(x.role, h) - 1 < least(x.role, h):
		short = "，人手不够会停业"
	elif x.role == "desk" and staff("desk", h) - 1 < full_desk(h):
		short = "，剩下的前台要加班"
	var options: Array = []
	var acts: Array = []
	var to := transfer_targets(x.role, h)
	if not to.is_empty():
		options.append("把%s调去%s店%s" % [out.name, place(to[0]), short])
		acts.append("move")
	options.append_array(["辞退%s（¥%s）%s" % [out.name, money(FIRE_COST), short], "先不管"])
	acts.append_array(["fire", "none"])
	_push_event({
		"kind": "feud", "hotel": int(h.id), "day": day, "t": 15.0 / 24.0, "who": int(out.id), "to": int(to[0].id) if not to.is_empty() else -1, "acts": acts, "options": options,
		"title": _tag(h) + "%s和%s%s" % [a.name, b.name, what],
		"text": "只要两个人还在同一家店，心情就会一天天往下掉，不会停，直到分开。想留下%s、让%s走，就先不管，再去“经营”页的员工名单里处理。" % [out.name, stay.name],
	})


func _answer_feud(e: Dictionary, choice: int) -> void:
	var x := find_person(int(e.who))
	if x.is_empty():
		return
	match e.acts[choice]:
		"move":
			move_staff(int(e.who), hotel(int(e.to)))
		"fire":
			fire(x.role, x.hotel, x.i)


## 人员变动后看看谁和谁分开了：好关系一分开就没了；有矛盾的分开后不受影响，再放到一起又会吵
func _check_bonds() -> void:
	var keep: Array = []
	for b in s.bonds:
		var x := find_person(int(b.a))
		var y := find_person(int(b.b))
		var gone := x.is_empty() or y.is_empty()
		if not gone and is_same(x.hotel, y.hotel) or (not gone and int(b.kind) < 0):
			keep.append(b)
		elif int(b.kind) == LOVE:
			for one in [x, y]:
				if not one.is_empty():
					_feel(one.who, -LOVE_LOSS * swing(one.who, -1.0), "和恋人分开了")
					_mean_mood(one.hotel)
					s.news.append("%s和恋人分开了，很难过，心情掉了 %d。" % [one.who.name, int(LOVE_LOSS * swing(one.who, -1.0))])
		elif int(b.kind) > 0 and not (x.is_empty() and y.is_empty()):
			s.news.append("%s和要好的同事分开了，其乐融融的好处没有了。" % (y if x.is_empty() else x).who.name)
	s.bonds = keep


## 可以把这个岗位的人调去哪几家店：自己的、还没满员的
func transfer_targets(role: String, h := player()) -> Array:
	if h.managed:
		return []
	return own().filter(func(o): return not is_same(o, h) and staff(role, o) + hiring(role, o) < int(STAFF_MAX[role]))


## 把一个员工调去自己的另一家店，当天生效，不花钱
func move_staff(id: int, to: Dictionary) -> bool:
	var x := find_person(id)
	if x.is_empty() or not transfer_targets(x.role, x.hotel).any(func(o): return is_same(o, to)):
		return false
	x.hotel.team[x.role].remove_at(x.i)
	to.team[x.role].append(x.who)
	_add_staff(x.hotel, x.role, -1)
	_add_staff(to, x.role, 1)
	_note("%s从%s店调到%s店" % [x.who.name, place(x.hotel), place(to)])
	_close_if_short(x.hotel)
	return true


func _close_if_short(h: Dictionary) -> void:
	if h.open and not has_min_staff(h):
		_shut(h)
		_note(_tag(h) + "人手低于最少配置，酒店停业")


## 马上关门：还没到店的客人今天不来了，他们的房费、佣金和用品都不算。已经住下的客人住完这一晚
func _shut(h: Dictionary) -> void:
	h.open = false
	var t: Dictionary = h.get("today", {})
	var clock := float(s.clock)
	var n := {"business": 0, "family": 0}
	for b in h.board:
		if float(b["in"]) > clock:
			n[b.seg] += 1
			b.merge({"in": -1.0, "arrive": -1.0, "seg": ""}, true)
	var gone: int = n.business + n.family
	if gone > 0 and not t.is_empty():
		var back := 0.0
		var corp := 0
		for f in h.flow:
			if int(f.room) >= 0 and float(f.t) > clock:
				back += float(f.cash)
				corp += 1 if float(f.cash) < 0.0 else 0  # 协议客户当天只花用品
		h.flow = h.flow.filter(func(f): return int(f.room) < 0 or float(f.t) <= clock)
		wallet(h).cash = int(round(float(wallet(h).cash) - back))
		var part := gone / float(t.housed)
		var w: Dictionary = h.wk
		var net := (float(t.revenue) - float(t.fee) - float(t.supplies)) * part
		w.revenue -= float(t.revenue) * part
		w.commission -= float(t.fee) * part
		w.supplies -= float(t.supplies) * part
		w.direct -= float(t.direct) * part
		w.corp -= mini(corp, int(w.corp))
		w.nights -= gone
		w.business -= n.business
		w.family -= n.family
		h.op_today = float(h.op_today) - net
		if float(t.credit) > 0.0 and not h.receivables.is_empty():
			h.receivables[-1][1] = maxf(0.0, float(h.receivables[-1][1]) - maxf(0.0, net - back))
		h.dirty = maxi(0, int(h.dirty) - gone)
		h.occupied = int(h.occupied) - gone
		w.days[-1].sold = int(w.days[-1].sold) - gone
		w.days[-1].cash = int(wallet(h).cash)
		if not h.reviews.is_empty() and int(h.reviews[-1][0]) == int(w.days[-1].day):
			var last: Array = h.reviews[-1]
			var left := int(round(int(last[2]) * (1.0 - part)))
			if left <= 0:
				h.reviews.pop_back()
			else:
				h.reviews[-1] = [last[0], float(last[1]) * left / int(last[2]), left]
	# 晚上才到店、发现没房的客人也不来了
	var late := func(e): return e.get("kind", "") == "walk" and int(e.hotel) == int(h.id) and int(e.day) + float(e.t) > now()
	s.queue = s.queue.filter(func(e): return not late.call(e))
	if late.call(s.event):
		s.event = s.queue.pop_front() if not s.queue.is_empty() else {}


## 人还没到岗时取消招聘，招聘费全退。取消最晚招的那个。
## 取消招聘并退钱。at 是 h.jobs 里的第几个，不写就是最晚招的
func cancel_hire(role: String, h := player(), at := -1) -> bool:
	for i in range(h.jobs.size() - 1, -1, -1):
		if h.jobs[i].kind == "hire" and h.jobs[i].role == role and (at < 0 or i == at):
			h.jobs.remove_at(i)
			_pay(h, -HIRE_COST)
			return true
	return false


## 辞退一个人，立刻生效。i 是名单上的第几个，不写就是最晚来的
func fire(role: String, h := player(), i := -1) -> bool:
	if staff(role, h) <= 0:
		return false
	if i >= 0:
		h.team[role].remove_at(i)
	_pay(h, FIRE_COST)
	_add_staff(h, role, -1)
	_cheer(h, -6.0, "有同事被辞退")
	_note(_tag(h) + "辞退 1 名%s" % ROLE_NAME[role])
	_close_if_short(h)
	return true


func _add_staff(h: Dictionary, role: String, n: int, who := {}) -> void:
	if role == "tech":
		h.tech = int(h.tech) + n
	else:
		h.policy[role] = int(h.policy[role]) + n
	if not who.is_empty():
		who.day = int(s.day)
		h.team[role].append(who)
	_sync_team(h)
	_check_bonds()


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


static func managers_needed(people: int) -> int:
	for tier in MGR_TIERS:
		if people <= int(tier[0]):
			return int(tier[1])
	return 4 + int(ceil(float(people - 72) / 22.0))


## 自己所有店的总员工数（在岗）；extra_crew 用于签约前预估新员工
func total_staff(extra_crew := {}) -> int:
	var n := int(extra_crew.get("desk", 0)) + int(extra_crew.get("cleaners", 0)) + int(extra_crew.get("tech", 0))
	for h in mine():
		n += staff("desk", h) + staff("cleaners", h) + staff("tech", h)
	return n


## 已经到岗的店长人数；extra_mgr 用于签约前预估
func managers_hired(extra_mgr := false) -> int:
	var n := 1 if extra_mgr else 0
	for h in mine():
		if not h.mgr.is_empty():
			n += 1
	return n


## 老板加上 n 位店长，最多管得过来多少员工
static func managers_cover(n: int) -> int:
	return int(MGR_TIERS[n][0]) if n < MGR_TIERS.size() else 72 + 22 * (n - 4)


## 超出的员工占管得过来的几成。0 是够用，可以超过 1
func chaos_level(extra_crew := {}, extra_mgr := false) -> float:
	var cover := managers_cover(managers_hired(extra_mgr))
	return maxf(0.0, float(total_staff(extra_crew) - cover) / cover)


## 在 CHAOS 的哪一档；空的表示不乱
static func chaos_tier(level: float) -> Dictionary:
	var now := {}
	for t in CHAOS:
		if level >= float(t.from):
			now = t
	return now


## 这家店没有店长，又轮不到前台自己看店
static func unmanaged(h: Dictionary) -> bool:
	return h.player and not h.managed and h.mgr.is_empty() and needs_manager(h)


## 这家店现在受的影响；有店长的店和廉价店不受影响
func chaos(h: Dictionary) -> Dictionary:
	return chaos_tier(chaos_level()) if unmanaged(h) else {}


## 说明现在有多乱、为什么、去哪里解决。不乱时返回空字符串
func chaos_text(extra_crew := {}, extra_mgr := false) -> String:
	var level := chaos_level(extra_crew, extra_mgr)
	var t := chaos_tier(level)
	if t.is_empty():
		return ""
	var people := total_staff(extra_crew)
	var have := managers_hired(extra_mgr)
	return "%s：全公司 %d 名员工，现在只管得过来 %d 人。没有店长的店，%s%s。请到“经营”页给它请店长，还差 %d 位。" % [
		t.name, people, managers_cover(have), t.why, "，每周都可能被罚款、停业整顿 %d 天" % CHAOS_SHUT if level > 1.0 else "", managers_needed(people) - have]


## 超过 100% 后，这一周出事的概率
static func chaos_risk(level: float) -> float:
	return clampf(0.2 + (level - 1.0) * 0.5, 0.2, 0.8) if level > 1.0 else 0.0


## 每周一次：太乱的话，挑一家没人管的店出事
func _chaos_week(day: int) -> void:
	var r := _rng(day, 83)
	if day % 7 != 6 or r.randf() >= chaos_risk(chaos_level()):
		return
	var list: Array = mine().filter(func(h): return h.open and unmanaged(h))
	if list.is_empty():
		return
	var h: Dictionary = list[r.randi() % list.size()]
	var fine := CHAOS_FINE * int(h.rooms)
	_pay(h, fine)
	h.open = false
	h.shut = day + 1 + CHAOS_SHUT
	_cheer(h, -10.0, "店里管理失控出了事")
	_note(_tag(h) + "没人管，住客登记出错被查，罚款 ¥%s，停业整顿" % money(fine))
	s.news.append("严重失控：%s没有店长盯着，住客登记出错被查，罚款 ¥%s，停业整顿 %d 天。请到“经营”页请店长。" % ["%s店" % place(h), money(fine), CHAOS_SHUT])


## 这一周来应聘的三位店长。price 是定价水平，care 是管人和维护的水平，都在 0 到 1 之间；wage 是每月成本
func candidates() -> Array:
	var busy: Array = []  # 已经在你店里的人不会再来应聘
	for h in mine():
		busy.append(h.mgr.get("name", ""))
		for j in h.jobs:
			busy.append(j.get("who", {}).get("name", ""))
	var week := int(s.day) / 7
	var start := _rng(week, 76).randi() % MGR_NAMES.size()
	var out: Array = []
	for i in MGR_NAMES.size():
		var k := (start + i) % MGR_NAMES.size()
		if out.size() == 3 or MGR_NAMES[k] in busy:
			continue
		var r := _rng(week, 760 + k)
		var a := snappedf(r.randf_range(0.2, 1.0), 0.2)
		var b := snappedf(r.randf_range(0.2, 1.0), 0.2)
		var who := {"name": MGR_NAMES[k], "price": a, "care": b, "wage": int(snappedf(int(CITIES[s.city].mgr) + (a + b) * 1800 + r.randf_range(-300, 300), 100))}
		for x in MGR_TRAITS:
			who[x] = _trait(r.randf())
		out.append(who)
	return out


func hire_manager(who: Dictionary, h := player()) -> bool:
	if has_job("mgr", h) or not h.mgr.is_empty() or live_cash(h) < HIRE_COST:
		return false
	_pay(h, HIRE_COST)
	_job(h, "mgr", "请%s" % who.name, HIRE_DAYS)
	h.jobs[-1].who = who.duplicate()
	if not began(h):
		h.jobs[-1].end = INF
	return true


## 辞退店长。人多的话，这家店会开始乱
func fire_manager(h := player()) -> void:
	_pay(h, FIRE_COST)
	_note(_tag(h) + "辞退%s" % h.mgr.name)
	h.mgr = {}


## 店长每天早上：缺人就招，人齐了就开门
func _manager_day(h: Dictionary) -> void:
	if h.mgr.is_empty() or h.open:
		return
	for role in ["desk", "cleaners"]:
		var need := full_desk(h) if role == "desk" else min_cleaners(h)
		for i in need - staff(role, h) - hiring(role, h):
			hire(role, h)
			s.news.append(_tag(h) + "人手不够，%s正在招%s。" % [h.mgr.name, ROLE_NAME[role]])
	if open_hotel(h):
		s.news.append(_tag(h) + "%s安排好了，今天开门营业。" % h.mgr.name)


## 店长每周一次：调房价、调人手、保养设备。水平越低，越会判断错
func _manager_week(h: Dictionary, rec: Dictionary) -> void:
	if h.mgr.is_empty():
		return
	var r := _rng(int(s.day), 300 + int(h.id))
	var skill := float(h.mgr.price)
	var alert := r.randf() < 0.3 + 0.7 * skill
	var miss := r.randfn(0.0, 0.07 * (1.0 - skill))
	if h.policy.auto and h.open:
		if alert:
			h.mult = clampf(float(h.mult) + (0.04 if rec.occ > 0.85 else (-0.04 if rec.occ < 0.68 else 0.0)), 0.75, 1.4)
		var target: float = minf(fair_price(h) * float(h.mult) * (1.0 + miss), cap_of(h))
		h.policy.weekday = int(round(target / 5.0) * 5)
		h.policy.weekend = int(round(minf(target * 1.05, cap_of(h)) / 5.0) * 5)
	for role in ["desk", "tech"]:
		if staff(role, h) + hiring(role, h) < need_staff(role, h):
			hire(role, h)
	var most := min_cleaners(h) + int(ceil(int(h.rooms) / 14.0))
	if float(h.fatigue) > 60.0 and staff("cleaners", h) + hiring("cleaners", h) < most:
		hire("cleaners", h)
	elif float(h.fatigue) < 3.0 and staff("cleaners", h) > min_cleaners(h):
		fire("cleaners", h)
	if float(h.mgr.care) >= 0.5 and float(h.wear) > 52.0 and not has_job("service", h) and int(wallet(h).cash) > 12000:
		service(h)


func cap_of(h: Dictionary) -> float:
	return place_of(h, "cap") * class_price(h) * (VIRAL_CAP if h.viral else 1.0)


# ---------- 推广和网红店 ----------

## 这家店做推广的效果。档次越高越好拍照，房间旧了减半
static func photo_power(h: Dictionary) -> float:
	if below_simple(h):
		return LURE_PHOTO
	return float(TIERS[h.grade].photo) * (0.5 if float(h.cond) < 70.0 else 1.0)


## 破旧和廉价的店
static func below_simple(h: Dictionary) -> bool:
	return int(h.grade) < 2 and not h.bare


## 低于简装的店，冲着网上的照片来的人是平常客人的几倍。他们不看评分，所以评分越低，占的比例越大
func lure(h: Dictionary) -> float:
	if not below_simple(h) or float(h.fame) <= 0.0:
		return 0.0
	return LURE_PULL * float(h.fame) / 100.0 * exp(-rating_gap(h) * 1.6 * (RATING_WEIGHT.business + RATING_WEIGHT.family) / 2.0)


## 做一次推广大约能涨多少人气。人气越高越难涨
static func ad_gain(h: Dictionary, k: String) -> float:
	return float(ADS[k].fame) * photo_power(h) * (1.0 - float(h.fame) / 125.0)


## 为什么现在不能做这种推广；空字符串表示可以
func ad_blocker(h: Dictionary, k: String) -> String:
	if h.managed:
		return "业主的店，推广由业主决定"
	if h.bare:
		return "装修完才有照片可拍"
	if has_job("ad_" + k, h):
		return "正在做"
	if k == "boost" and int(s.day) - int(h.note_day) > BOOST_DAYS:
		return "先发笔记，才有东西可推"
	return "现金不够" if live_cash(h) < int(ADS[k].cost) else ""


func advertise(k: String, h := player()) -> bool:
	if ad_blocker(h, k) != "":
		return false
	var cost := int(ADS[k].cost)
	wallet(h).cash = int(wallet(h).cash) - cost
	h.wk.promo += float(cost)
	_job(h, "ad_" + k, ADS[k].name, int(ADS[k].days))
	return true


func _ad_done(h: Dictionary, k: String) -> void:
	var r := _rng(int(s.day), 700 + int(h.id) * 10 + ADS.keys().find(k))
	var hit := r.randf() < AD_HIT and photo_power(h) >= 0.5
	var gain := ad_gain(h, k) * r.randf_range(0.6, 1.4) * (3.0 if hit else 1.0)
	h.fame = clampf(float(h.fame) + gain, 0.0, 100.0)
	if k != "boost":
		h.note_day = int(s.day)
	s.news.append(_tag(h) + ("有一篇笔记爆了！人气涨到 %d。" if hit else "推广做完了，人气到 %d。") % int(h.fame))


## 变网红店的三个条件：[说明, 达标没有]
func viral_checks(h: Dictionary) -> Array:
	return [
		["人气 %d 以上" % int(VIRAL_AT), "%d" % int(h.fame), float(h.fame) >= VIRAL_AT],
		["评分 %.1f 以上" % VIRAL_RATING, "暂无" if h.reviews.is_empty() else "%.2f" % rating(h), not h.reviews.is_empty() and rating(h) >= VIRAL_RATING],
		["房间状态 %d 以上" % int(VIRAL_COND), "%d" % int(h.cond), float(h.cond) >= VIRAL_COND],
	]


## 人气每天自己掉；跌破线就过气
func _fame_day(h: Dictionary) -> void:
	h.fame = float(h.fame) * (1.0 - FAME_FADE)
	if h.viral and float(h.fame) < VIRAL_OUT:
		h.viral = false
		h.fame_weeks = 0
		_note(_tag(h) + "过气了，不再是网红店")
		s.news.append(_tag(h) + "过气了。合理房价回到 ¥%d，上限 ¥%d，记得改房价。" % [int(fair_price(h)), int(cap_of(h))])


## 每周看一次够不够当网红店
func _fame_week(h: Dictionary) -> void:
	if h.viral:
		return
	h.fame_weeks = int(h.fame_weeks) + 1 if h.open and viral_checks(h).all(func(c): return c[2]) else 0
	if int(h.fame_weeks) >= VIRAL_WEEKS:
		h.viral = true
		_note(_tag(h) + "成了网红店")
		s.news.append(_tag(h) + "成了网红店！客人变多，合理房价涨到 ¥%d，上限 ¥%d，记得改房价。" % [int(fair_price(h)), int(cap_of(h))])


# ---------- 计时任务 ----------

## 现在是开局后的第几天（小数）
func now() -> float:
	return int(s.day) - 1 + float(s.clock)


## 计时任务，从点下去那一刻算起，正好 days 天后完成。
func _job(at: Dictionary, kind: String, title: String, days: int, role := "") -> void:
	at.jobs.append({"kind": kind, "name": title, "role": role, "end": now() + days, "span": float(days)})


func _span(days: int) -> float:
	return days + 1.0 - float(s.clock)


func has_job(kind: String, h := player()) -> bool:
	for j in h.jobs:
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
				_add_staff(h, j.role, 1, j.get("who", {}))
				_note(_tag(h) + "新来 1 名%s" % ROLE_NAME[j.role])
				s.news.append(_tag(h) + "新招的%s到岗了。" % ROLE_NAME[j.role])
			"inspect":
				h.known_wear = int(round(h.wear))
				h.known_wear_day = int(s.day)
				s.news.append(_tag(h) + "检查完成：热水设备老化 %d / 100。" % h.known_wear)
			"service":
				h.wear = minf(float(h.wear), 12.0)
				h.known_wear = int(round(h.wear))
				h.known_wear_day = int(s.day)
				_calm_boiler(h)
				_note("保养了热水设备")
				s.news.append(_tag(h) + "热水设备保养好了。")
			"sell":
				_sold(asset(int(j.role)), 1.0)
			"gear":
				_installed(h, j.role, j.rooms)
			"fac":
				var x: PackedStringArray = j.role.split(":")
				h.fac[x[0]] = {"level": x[1], "day": int(s.day)}
				s.news.append(_tag(h) + "%s%s修好了。合理房价约 ¥%d，记得改房价。" % [FAC_LEVELS[x[1]], FACS[x[0]].name, int(fair_price(h))])
			"kiosk":
				h.kiosk = true
				h.kiosk_wear = 0.0
				h.kiosk_broken = false
				s.news.append(_tag(h) + "自助入住机装好了，现在最少只要 %d 名前台。" % min_desk(h))
			"star":
				_star_result(h, int(j.role))
			"ad_notes", "ad_blogger", "ad_boost":
				_ad_done(h, j.kind.trim_prefix("ad_"))
			"mgr":
				h.mgr = j.who
				s.news.append(_tag(h) + "%s到岗了。" % h.mgr.name)
	h.jobs = keep


## 所有店和公司到点的任务
func finish_all_jobs() -> void:
	finish_jobs(s.co)
	for h in mine():
		finish_jobs(h)


## 每天一早推进翻修
func _reno_day(h: Dictionary) -> void:
	if int(h.reno) > 0:
		h.reno = int(h.reno) - 1
		if int(h.reno) == 0:
			h.cond = maxf(float(h.cond), RENO_COND)
			h.renewed = true
			if h.reno_kind != "":
				h.style = h.reno_kind
				h.grade = int(STYLES[h.style].tier)
				h.policy.erase("kit")  # 换了档次，按新档次的老样子
				h.cond = float(TIERS[h.grade].cond)
			if h.reopen != "":
				h.sign = h.reopen
				h.reopen = ""
				h.reviews = []
				h.quotes = []
				_note(_tag(h) + "以“%s”重新开店，评价清空" % h.sign)
				s.news.append(_tag(h) + "“%s”重新开店，旧评价都清空了。" % h.sign)
			if h.bare:
				h.bare = false
				h.wear = 0.0  # 设备是新装的，不用查也知道
				h.known_wear = 0
				h.known_wear_day = int(s.day)
				h.policy.weekday = int(round(fair_price(h) / 5.0) * 5)
				h.policy.weekend = int(round(fair_price(h) * 1.05 / 5.0) * 5)
				_note(_tag(h) + "“%s”装修完工" % h.sign)
				s.news.append(_tag(h) + "“%s”装修好了，招够人就能开业。" % h.sign)
			elif h.player:
				_note(_tag(h) + "翻修完工")
				s.news.append(_tag(h) + ("%s翻修完工，现在合理房价约 ¥%d，记得改房价。" % [STYLES[h.style].name, int(fair_price(h))] if h.reno_kind != "" else "翻修完工，房间焕然一新。"))


## 界面用：所有进行中的事，剩余天数和进度
func progress_list(h := player()) -> Array:
	var c := float(s.clock)
	var out: Array = []
	for j in (h.jobs + s.co.jobs).filter(func(j): return j.end < INF):  # 等开业才到岗的人不算进行中
		out.append({"name": j.name, "left": float(j.end) - now(), "span": j.span})
	if int(h.reno) > 0:
		out.append(_site("翻修" if h.reno_kind == "" else "%s装修" % STYLES[h.reno_kind].name, "完工才能开业" if h.bare else "一半房间停售", h.reno - c, reno_days(h.reno_kind)))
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


## 开业的每条要求，现在做到没有。装修没完也把要招的人列出来，不用等完工才发现人不够
func open_checks(h := player()) -> Array:
	var out: Array = []
	if str(h.get("sign", "")).strip_edges() == "":
		out.append({"text": "给酒店起个名字", "now": "还没起", "ok": false})
	if h.bare:
		out.append({"text": "装修完工", "now": "还剩 %d 天" % mini(int(h.reno), reno_days(h.reno_kind)) if int(h.reno) > 0 else "还没装修", "ok": false})
	for role in ["desk", "cleaners"]:
		var least := min_desk(h) if role == "desk" else min_cleaners(h)
		var coming := hiring(role, h)
		if began(h):
			out.append({"text": "%s至少 %d 人" % [ROLE_NAME[role], least], "now": "现在 %d 人" % staff(role, h) + ("，%d 人快到岗" % coming if coming > 0 else ""), "ok": staff(role, h) >= least})
		else:  # 招好的人开业当天就来，算数
			out.append({"text": "%s至少 %d 人" % [ROLE_NAME[role], least], "now": "已招 %d 人" % (staff(role, h) + coming), "ok": staff(role, h) + coming >= least})
	if int(h.shut) > int(s.day):
		out.append({"text": "停业整顿结束", "now": "还剩 %d 天" % (int(h.shut) - int(s.day)), "ok": false})
	return out


## 为什么现在不能开业，没做到的要求都写上；空字符串表示可以
func open_blocker(h := player()) -> String:
	return "；".join(open_checks(h).filter(func(c): return not c.ok).map(func(c): return "%s，%s" % [c.text, c.now]))


## 每周的系统、保险等固定开销
static func fixed_week(h: Dictionary) -> int:
	return (NEED_FIXED if cheap(h) else FIXED_WEEK) + (KIOSK_WEEK if h.get("kiosk", false) else 0)


## 是不是廉价店。还在装修的空楼看打算装成什么
static func cheap(h: Dictionary) -> bool:
	return (h.reno_kind == "hostel") if h.bare else int(h.grade) == 1


## 廉价的小店事情少，前台自己就能看店，不用店长
static func needs_manager(h: Dictionary) -> bool:
	return not cheap(h)


## 开业。人手没达到最少配置就开不了，返回 false，界面上按钮是灰的。
func open_hotel(h := player()) -> bool:
	if h.open or open_blocker(h) != "":
		return h.open
	for j in h.jobs.filter(func(j): return j.end == INF):  # 开业前招的人今天到岗
		if j.kind == "mgr":
			h.mgr = j.who
		else:
			_add_staff(h, j.role, 1, j.get("who", {}))
	h.jobs = h.jobs.filter(func(j): return j.end < INF)
	h.open = true
	_note(_tag(h) + "酒店开业，明天起接待客人")
	return true


func inspect(h := player()) -> void:
	_pay(h, INSPECT_COST)
	_job(h, "inspect", "检查热水设备", INSPECT_DAYS)


func service(h := player()) -> void:
	_pay(h, SERVICE_COST)
	_job(h, "service", "保养热水设备", SERVICE_DAYS)


## 翻修工期。style 空着是普通翻修
static func reno_days(style := "") -> int:
	return RENO_DAYS if style == "" else int(TIERS[STYLES[style].tier].days)


## 每平方米的装修造价，跟着城市走
static func unit_cost(where: Dictionary, style: String) -> int:
	return int(round(float(TIERS[STYLES[style].tier].unit) * float(town(where).fit)))


## 普通翻修只算客房；换风格还要重做大堂和公共区域
func renovation_cost(h: Dictionary, style := "") -> int:
	return int(RENO_ROOM_COST * float(town(h).fit)) * int(h.rooms) if style == "" else rooms_cost(h, style) + lobby_cost(h, style)


static func rooms_cost(h: Dictionary, style: String) -> int:
	return unit_cost(h, style) * int(TIERS[STYLES[style].tier].area) * int(h.rooms)


## 大堂和公共区域的面积（平方米）
static func lobby_area(h: Dictionary, style: String) -> float:
	return (PUBLIC_BASE + PUBLIC_ROOM * int(h.rooms)) * float(TIERS[STYLES[style].tier].public)


static func lobby_cost(h: Dictionary, style: String) -> int:
	return int(snappedf(lobby_area(h, style) * unit_cost(h, style), 100.0))


## 为什么这栋楼不能装成这种风格；空字符串表示可以
static func style_blocker(h: Dictionary, style: String) -> String:
	var now := int(h.get("grade", 0))
	if int(STYLES[style].tier) < now:
		return "现在是%s，只能装同档或更高档" % TIERS[now].name
	if style == "hostel" and not LOTS[h.lot].has("need"):
		return "廉价档只能开在旁边有人必须要住的低租金地段：半山、勾庄、瓜沥"
	return "只有景区里的楼能改成度假村" if int(STYLES[style].tier) == 6 and not LOTS[h.lot].get("resort", false) else ""


## 翻修分两批做，工期内一半房间停售。施工中不能再次开始。
## reopen 是重新开店的新店名：完工那天换招牌、清空评价。空着就沿用旧店
func renovate(h := player(), style := "", reopen := "") -> bool:
	if h.managed or int(h.reno) > 0 or int(h.lift_days) > 0 or not h.build.is_empty() or (style != "" and style_blocker(h, style) != ""):
		return false
	_start_reno(h, style)
	h.reopen = reopen.strip_edges() if style != "" else ""
	_note(_tag(h) + "开始%s，花费 ¥%s，工期 %d 天" % ["翻修" if style == "" else "装修成" + STYLES[style].name, money(renovation_cost(h, style)), int(h.reno) - 1])
	return true


func _start_reno(h: Dictionary, style := "") -> void:
	_pay(h, renovation_cost(h, style))
	h.reno_kind = style
	h.reno = reno_days(style) + 1


# ---------- 房间加装设备 ----------

## 给选中的房间装设备。已经装好的房间不会重复装。装的时候不影响营业
func install(k: String, rooms: Array, h := player()) -> bool:
	var todo: Array = rooms.filter(func(i): return not gear_rooms(h, k).has(i) and int(i) < int(h.rooms))
	if h.managed or todo.is_empty() or has_job("gear", h) or live_cash(h) < gear_cost(k, todo.size()):
		return false
	_pay(h, gear_cost(k, todo.size()))
	_job(h, "gear", "%d 间房装%s" % [todo.size(), GEAR[k].name], int(ceil(todo.size() / float(GEAR_ROOMS_A_DAY))), k)
	h.jobs[-1].rooms = todo
	_note(_tag(h) + "给 %d 间房装%s，花费 ¥%s" % [todo.size(), GEAR[k].name, money(gear_cost(k, todo.size()))])
	return true


# ---------- 酒店设施 ----------

## 档次本身带的这种设施是哪一种；没有是空的
static func fac_own(h: Dictionary, k: String) -> String:
	return str(TIERS[h.grade].get("fac", {}).get(k, ""))


## 这家店能修哪几种：顶奢和度假村只做奢华的
static func fac_levels(h: Dictionary) -> Array:
	return ["luxe"] if int(h.grade) >= 5 else FAC_LEVELS.keys()


## 客人现在能用到的是哪一种：加装的和档次自带的里，更好的那个
static func fac_level(h: Dictionary, k: String) -> String:
	var own := fac_own(h, k)
	return own if own == "luxe" or not h.fac.has(k) else str(h.fac[k].level)


## 用到第几成寿命，1 就报废
func fac_age(h: Dictionary, k: String) -> float:
	return (int(s.day) - int(h.fac[k].day)) / float(FACS[k].life)


static func fac_area(h: Dictionary, k: String, level: String) -> int:
	var x: Dictionary = FACS[k][level]
	return int(maxf(float(x.area), ceilf(float(x.get("room", 0.0)) * int(h.rooms))))


static func fac_cost(h: Dictionary, k: String, level: String) -> int:
	var x: Dictionary = FACS[k][level]
	return int(x.kit) + int(fac_area(h, k, level) * int(x.get("rate", FIT_RATE[level])) * float(town(h).fit))


## 一种设施每周的固定开销：人工、水电、维护，加上场地租金。露天泳池不开的月份只付场地租金
func fac_keep(h: Dictionary, k: String, level: String) -> float:
	var x: Dictionary = FACS[k][level]
	var lot: Dictionary = LOTS[h.lot]
	var site := fac_area(h, k, level) * float(lot.rent) / (int(lot.rooms) * SQM_PER_ROOM) * 12.0 / 52.0
	var crews := ceilf(int(h.rooms) / float(x.staff_rooms)) if x.has("staff_rooms") else 1.0
	return site + (float(x.week) * crews if _fac_on(x) else 0.0)


## 加装的设施一周一共要多少固定开销。档次自带的已经算在“服务和用品”里
func fac_week(h: Dictionary) -> float:
	var t := 0.0
	for k in h.fac:
		if fac_level(h, k) != fac_own(h, k):
			t += fac_keep(h, k, h.fac[k].level)
	return t


func _fac_on(x: Dictionary) -> bool:
	return not x.get("summer", false) or month_of(int(s.day)) in [6, 7, 8, 9]


## 加装的设施在某一项上的总效果，只算比档次自带的多出来的部分。快到寿命时只剩一半好处，开销不变
func fac_sum(h: Dictionary, key: String) -> float:
	var t := 0.0
	for k in h.fac:
		var own := fac_own(h, k)
		var x: Dictionary = FACS[k][h.fac[k].level]
		if fac_level(h, k) == own or not _fac_on(x):
			continue
		var more := float(x.get(key, 0.0)) - (float(FACS[k][own].get(key, 0.0)) if own != "" else 0.0)
		t += more * (0.5 if key != "night" and fac_age(h, k) > 0.85 else 1.0)
	return t


## 为什么现在不能修；空字符串表示可以
func fac_blocker(h: Dictionary, k: String, level: String) -> String:
	if h.managed:
		return "楼是业主的，由业主决定"
	if h.bare or below_simple(h):
		return "简装以上的店才能加设施"
	if not level in fac_levels(h):
		return "%s只能修奢华的" % TIERS[h.grade].name
	if has_job("fac", h):
		return "正在修别的设施"
	if fac_own(h, k) in [level, "luxe"]:
		return "装修里已经有了"
	if h.fac.has(k) and fac_age(h, k) < 0.5 and (h.fac[k].level == level or h.fac[k].level == "luxe"):
		return "已经有了" if h.fac[k].level == level else "已经是奢华的"
	return "现金不够" if live_cash(h) < fac_cost(h, k, level) else ""


func build_fac(k: String, level: String, h := player()) -> bool:
	if fac_blocker(h, k, level) != "":
		return false
	var cost := fac_cost(h, k, level)
	_pay(h, cost)
	_job(h, "fac", "修%s%s" % [FAC_LEVELS[level], FACS[k].name], int(FACS[k][level].days), "%s:%s" % [k, level])
	_note(_tag(h) + "开始修%s%s，花费 ¥%s" % [FAC_LEVELS[level], FACS[k].name, money(cost)])
	return true


## 不想再养了，关掉：以后不花钱，也没有好处。造价不退
func close_fac(k: String, h := player()) -> void:
	_note(_tag(h) + "关掉了%s" % FACS[k].name)
	h.fac.erase(k)


func _fac_day(h: Dictionary) -> void:
	for k in h.fac.keys():
		if fac_age(h, k) >= 1.0:
			_note(_tag(h) + "%s太旧，关掉了" % FACS[k].name)
			s.news.append(_tag(h) + "%s太旧，不能再用了。想继续用要重修。" % FACS[k].name)
			h.fac.erase(k)


## 装自助入住机，顶掉两班前台
## 修自助机，当场修好。用得太久就修不好了，只能换新的
func fix_kiosk(h := player()) -> bool:
	if not h.kiosk_broken or float(h.kiosk_wear) >= 100.0 or live_cash(h) < KIOSK_FIX:
		return false
	_pay(h, KIOSK_FIX)
	h.kiosk_broken = false
	_note(_tag(h) + "修好自助入住机，花费 ¥%s" % money(KIOSK_FIX))
	return true


## 买一台自助机，或者换一台新的
func buy_kiosk(h := player()) -> bool:
	if (h.kiosk and float(h.kiosk_wear) < 1.0 and not h.kiosk_broken) or h.managed or has_job("kiosk", h) or live_cash(h) < KIOSK_COST:
		return false
	_pay(h, KIOSK_COST)
	_job(h, "kiosk", "装自助入住机", KIOSK_DAYS)
	_note(_tag(h) + "买自助入住机，花费 ¥%s" % money(KIOSK_COST))
	return true


static func gear_cost(k: String, rooms: int) -> int:
	return int(GEAR[k].cost) * rooms


func gear_rooms(h: Dictionary, k: String) -> Array:
	return h.gear[k].rooms if h.gear.has(k) else []


## 装好了。新旧混着装时，按房间数算平均的使用时间
func _installed(h: Dictionary, k: String, rooms: Array) -> void:
	var had := gear_rooms(h, k)
	var day := int(s.day)
	if not had.is_empty():
		day = int(round((int(h.gear[k].day) * had.size() + day * rooms.size()) / float(had.size() + rooms.size())))
	h.gear[k] = {"rooms": had + rooms, "day": day}
	s.news.append(_tag(h) + "%s装好了，合理房价现在约 ¥%d。" % [GEAR[k].name, int(fair_price(h))])


func _gear_day(h: Dictionary) -> void:
	for k in h.gear.keys():
		if gear_age(h, k) >= 1.0:
			h.gear.erase(k)
			_note(_tag(h) + "%s用坏了" % GEAR[k].name)
			s.news.append(_tag(h) + "%s到了寿命，全部报废。想继续用要重新装。" % GEAR[k].name)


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
	wallet(h).cash = int(round(float(wallet(h).cash) - amount))
	h.wk.other = float(h.wk.other) + amount


func _co_pay(amount: float) -> void:
	s.co.cash = int(round(float(s.co.cash) - amount))
	s.co.wk.other = float(s.co.wk.other) + amount


func _note(text: String) -> void:
	s.timeline.append({"week": week_no(), "text": text})


# ---------- 推进时间 ----------

## 算好新的一天。之后 s.day 已经是下一天，正在播放的是 s.day - 1。
func begin_day() -> void:
	if not s.week_open:
		s.week_open = true
		for h in s.hotels + [s.co]:
			h.wk = _merge_other(h.wk)
	finish_jobs(s.co)
	for h in s.hotels:
		finish_jobs(h)
		_manager_day(h)
		_gear_day(h)
		_fac_day(h)
		_reno_day(h)
		_build_day(h, int(s.day))
	_simulate_day()
	s.clock = 0.0


## 一天播放完。返回 "week"（周结算完成）/ "over" / ""。
func end_day() -> String:
	s.clock = 1.0
	if s.over != "":
		return "over"
	var week := int(s.day) % 7 == 0
	if week:
		_close_week()
	if s.over == "" and month_of(int(s.day)) != month_of(int(s.day) - 1):
		_close_month()
	return "over" if s.over != "" else ("week" if week else "")


## 过期没处理的事件，按最后一个选项执行。界面每帧调用。返回被自动处理的事件标题。
func expire_event() -> String:
	if s.event.is_empty() or event_left() > 0.0:
		return ""
	var title: String = s.event.title
	answer(default_choice(s.event))
	return title


## 过期没处理时按哪一项执行，一般是最后一项
static func default_choice(e: Dictionary) -> int:
	return int(e.get("skip", e.options.size() - 1))


## 处理事件。返回 true 表示又冒出了新的事件。
func answer(choice: int) -> bool:
	var e: Dictionary = s.event
	s.event = {}
	var h := hotel(int(e.get("hotel", -1)))
	_apply_choice(player() if h.is_empty() else h, e, choice)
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
	w.deals = old.deals
	w.rent = old.rent if float(old.nights) == 0.0 else 0.0  # 签约当天交的租金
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
		var corp := mini(corp_rooms(h, day), sellable(h)) if h.open else 0
		caps.append(sellable(h) + int(h.policy.overbook) - corp)
		booked.append({"business": 0, "family": 0, "corp": corp})

	# 1. 客人选酒店：按吸引力的概率选，不是最高分拿走全部
	var wide := reach()
	var r := _rng(day, 1)
	var queue: Array = []
	for seg in SEGMENTS:
		for i in _poisson(r, demand_mean(day, seg) * wide):
			queue.append([r.randf(), seg, r.randf()])
	queue.sort_custom(func(a, b): return a[0] < b[0])
	var weights := {}
	for seg in SEGMENTS:
		var w: Array = []
		for i in s.hotels.size():
			w.append(draw_of(s.hotels[i]) * exp(_utility(s.hotels[i], seg, prices[i], is_hot(day))) if s.hotels[i].open else 0.0)
		weights[seg] = w
	for g in queue:
		var seg: String = g[1]
		var total := exp(OUTSIDE) * wide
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
		_hotel_day(s.hotels[i], day, prices[i], booked[i], _rng(day, _stream(s.hotels[i])))
	_company_day(day)
	for h in mine():
		if s.over == "":
			_mood_day(h, day)
			_star_day(h, day)
			_landlord_day(h, day)
			_managed_day(h, day)
	_maybe_deal(day)
	_maybe_corp(day)
	_maybe_managed(day)
	_chaos_week(day)
	_check_bonds()
	_bond_day(day)

	s.day = day + 1

	if s.over != "":
		_close_week()
		return

	# 3. 破产判断
	s.co.neg_days = int(s.co.neg_days) + 1 if int(s.co.cash) < 0 else 0
	if int(s.co.neg_days) >= 3:
		s.over = "bankrupt"
		s.over_text = "现金连续 3 天为负，破产了。"
		s.final_worth = int(round(minf(0.0, net_worth())))
		_note("现金连续 3 天为负，破产")
		_close_week()
		return
	for h in s.hotels.duplicate():
		if h.player:
			continue
		h.neg_days = int(h.neg_days) + 1 if int(h.cash) < 0 else 0
		if int(h.neg_days) >= 3:
			_note("%s 破产关门" % h.name)
			s.hotels.erase(h)
			s.rival_gap = 5
			s.rival_lag = []


## 每家店自己的随机流，和别的店互不影响
static func _stream(h: Dictionary) -> int:
	if not h.player:
		return 11
	return 10 if int(h.id) == 0 else 200 + int(h.id)


func _hotel_day(h: Dictionary, day: int, price: int, booked: Dictionary, r: RandomNumberGenerator) -> void:
	var w: Dictionary = h.wk
	var rooms := int(h.rooms)
	var cash_before := int(wallet(h).cash)
	h.flow = []

	# 未到店
	var arrive := {"business": 0, "family": 0}
	for seg in SEGMENTS:
		for i in int(booked[seg]):
			if r.randf() < NO_SHOW[seg]:
				w.noshow += 1
			else:
				arrive[seg] += 1
	arrive.business += int(booked.corp)  # 协议客户都会来
	var arrivals: int = arrive.business + arrive.family

	# 清洁：昨晚住过的房要在 14 点前打扫完
	_sync_team(h)
	var mess := chaos(h)
	var eff := (1.0 - tired(h)) * (1.0 - sad_slow(h.team.cleaners)) * (1.0 - float(mess.get("slow", 0.0)) - mgr_sum(h, "slow"))
	var staff := int(h.policy.cleaners) * (1.0 + HAPPY_FAST * happy_share(h.team.cleaners))
	var boss := float(h.mgr.get("care", 1.0))  # 没有店长时，老板自己搭把手
	var on_time := int(floor((staff * CLEAN_ON_TIME + OWNER_ON_TIME * boss) * eff))
	var most := int(floor((staff * CLEAN_MAX + OWNER_MAX * boss) * eff))
	var dirty := int(h.dirty)
	var cleaned := mini(dirty, most)
	var ready := maxi(0, sellable(h) - maxi(0, dirty - on_time))
	var for_sale := sellable(h)
	var usable := maxi(0, for_sale - (dirty - cleaned))
	var housed := mini(arrivals, usable)
	var over := arrivals - housed
	var late := clampi(housed - ready, 0, housed)
	var full := staff * CLEAN_MAX + OWNER_MAX * boss
	var messy := _clean_why(h, "昨晚住过和没扫完的", dirty, int(floor(full))) if dirty > cleaned else ""
	if late > 0:
		w.late_why = _clean_why(h, "14 点前", dirty, int(floor(staff * CLEAN_ON_TIME + OWNER_ON_TIME * boss)))
	var load_ratio := float(cleaned) / maxf(1.0, staff * CLEAN_EASY + OWNER_EASY)
	h.fatigue = clampf(float(h.fatigue) + (load_ratio - LOAD_OK) * 13.0, 0.0, 100.0)

	# 被拒的客人按比例分摊到两个客群
	var stay := {"business": arrive.business, "family": arrive.family}
	for i in over:
		if stay.business > 0 and (stay.family == 0 or r.randf() < float(stay.business) / (stay.business + stay.family)):
			stay.business -= 1
		else:
			stay.family -= 1

	# 收入和变动成本
	var corp := mini(int(booked.corp), int(stay.business))
	var walkin := housed - corp
	var direct := float(h.direct)
	var corp_money := corp * corp_price(h)
	var rate: float = OTA_FEE[h.policy.ota] * (1.0 - WALK_IN if cheap(h) else 1.0)
	var off: float = direct * MEMBER_OFF[h.policy.member]
	var kept := 1.0 - off - (1.0 - direct) * rate  # 散客付的钱，扣掉佣金和会员折扣后剩几成
	var fee := float(walkin * price) * (1.0 - direct) * rate
	var revenue := float(walkin * price) * (1.0 - off) + corp_money
	var credit: float = (stay.business - corp) * price * CREDIT_SHARE * kept + corp_money
	var waste := waste_of(h)
	var supply := int(round(supply_of(h) * waste + fac_sum(h, "night")))
	wallet(h).cash = int(round(float(wallet(h).cash) + revenue - fee - credit - housed * supply))
	w.corp += corp
	w.direct += walkin * direct
	h.today = {"housed": housed, "revenue": revenue, "fee": fee, "supplies": housed * supply, "credit": credit, "direct": walkin * direct}  # 当天关门时要退掉一部分
	if credit > 0.0:
		h.receivables.append([day + CREDIT_DAYS, credit])
	w.revenue += revenue
	w.commission += fee
	w.supplies += housed * supply
	w.nights += housed
	w.capacity += for_sale
	w.late += late
	var oversold := clampi(arrivals - for_sale, 0, over)  # 房间全打扫好也住不下的，才算超售的
	w.walked += over
	w.oversold += oversold
	w.business += stay.business
	w.family += stay.family

	# 固定成本：每天计提，按各自的日子付现金
	var wages := wages_week(h) / 7.0 if began(h) else 0.0  # 开业那天才开始算工资，以后停业也照付
	var util := (UTIL_ROOM_WEEK + gear_sum(h, "week")) * rooms / 7.0 * waste
	var promo: float = MEMBER_WEEK[h.policy.member] * rooms / 7.0 if h.open else 0.0
	var maint: float = MAINT_COST[upkeep(h)] * rooms / 7.0
	h.wages_due += wages
	var fixed := (fixed_week(h) + fac_week(h)) / 7.0
	h.util_due += util + maint + fixed + promo
	w.promo += promo
	w.wages += wages
	w.utilities += util
	w.maint += maint
	w.fixed += fixed
	var site := rent_week(h) / 7.0
	w.rent += site
	if h.lift:
		h.util_due += LIFT_WEEK / 7.0
		w.fixed += LIFT_WEEK / 7.0
	if h.owned:
		h.util_due += site
	h.op_today = revenue - fee - housed * supply - wages - util - maint - fixed - site - (LIFT_WEEK / 7.0 if h.lift else 0.0) - promo
	if h.managed:
		var ours := revenue * float(h.deal.base) + maxf(0.0, float(h.op_today)) * float(h.deal.bonus)
		h.fee_due += ours
		w.fixed += ours
		h.op_today -= ours
	var want: float = MEMBER_SHARE[h.policy.member] * clampf(0.7 + (rating(h) - 3.8) * 0.75, 0.4, 1.2)
	h.direct = clampf(direct + clampf(want - direct, -0.004, 0.003), 0.0, 0.5)
	var age := day - int(h.opened) + 1
	if age % 14 == 0:
		_payroll(h, day)
	if age % 7 == 0:
		_flow(h, 9.5, -float(h.util_due), "水电和杂费")
		wallet(h).cash = int(round(float(wallet(h).cash) - float(h.util_due)))
		h.util_due = 0.0
	if age % 30 == 0 and age >= int(h.free_days):
		if not h.owned and int(h.prepaid) > 0:
			h.prepaid = int(h.prepaid) - 1
		elif not h.owned:
			_flow(h, 10.0, -float(h.rent), "交租金")
			wallet(h).cash -= int(h.rent)
	var keep: Array = []
	for x in h.receivables:
		if int(x[0]) <= day:
			_flow(h, 11.0, float(x[1]), "企业账款到账")
			wallet(h).cash = int(round(float(wallet(h).cash) + float(x[1])))
		else:
			keep.append(x)
	h.receivables = keep

	# 设施老化
	if h.kiosk and h.open and not h.managed:  # 代管的店，机器归业主修
		h.kiosk_wear = minf(100.0, float(h.kiosk_wear) + KIOSK_WEAR + KIOSK_WEAR_GUEST * housed)
	if h.lift:
		h.lift_wear = minf(100.0, float(h.lift_wear) + 0.16)
		h.lift_broken = maxi(0, int(h.lift_broken) - 1)
	var worn := 1.0 + NO_TECH * short_share("tech", h) - HAPPY_CARE * happy_share(h.team.tech)
	h.cond = clampf(float(h.cond) + MAINT_COND[upkeep(h)] * worn * (VIRAL_WEAR if h.viral else 1.0), 20.0, 100.0)
	_fame_day(h)
	h.wear = clampf(float(h.wear) + MAINT_WEAR[upkeep(h)] * worn, 0.0, 100.0)
	if int(h.broken) > 0:
		h.broken = int(h.broken) - 1
		h.broken_days += 1

	# 评价
	_reviews(h, day, price, stay, late, r)

	if h.player:
		_plan_rooms(h, day, dirty, cleaned, on_time, stay, price * kept, corp, supply)
		_balance_flow(h, int(wallet(h).cash) - cash_before)
	h.dirty = (dirty - cleaned) + housed
	h.occupied = housed
	h.late = late
	w.days.append({"day": day, "price": price, "sold": housed, "late": late, "walked": over, "cash": int(wallet(h).cash)})

	_maybe_event(h, day, price, over, r, walk_why(oversold, dirty - cleaned, messy))


## 公司这一天：利息、还贷款、偿债能力
func _company_day(day: int) -> void:
	var c: Dictionary = s.co
	c.flow = []
	var op := 0.0
	for h in own():
		op += float(h.op_today)
	for h in mine():
		if h.managed:
			var due := float(h.fee_due) - float(h.deal.get("booked", 0.0))
			h.deal.booked = float(h.fee_due)
			op += due
			c.wk.fees += due
	for x in c.loans:
		c.wk.interest += float(x.left) * float(x.rate) / 365.0
	c.op_days.append(op)
	if c.op_days.size() > 90:
		c.op_days.pop_front()
	if (day - int(c.founded) + 1) % 30 == 0:
		_bank_month()
	var keep: Array = []
	for x in c.receivables:
		if int(x[0]) <= day:
			_co_flow(11.0, float(x[1]), "企业账款到账")
		else:
			keep.append(x)
	c.receivables = keep


## 公司账上今天 hour 点的一笔收支
func _co_flow(hour: float, cash: float, text: String) -> void:
	var was := int(s.co.cash)
	s.co.cash = int(round(float(was) + cash))
	s.co.flow.append({"t": hour / 24.0, "cash": float(int(s.co.cash) - was), "text": text, "room": -1})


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
func _plan_rooms(h: Dictionary, day: int, dirty: int, cleaned: int, on_time: int, stay: Dictionary, price: float, corp: int, supply: int) -> void:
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
		var net := price * (1.0 - (CREDIT_SHARE if b.seg == "business" else 0.0)) - supply
		if b.seg == "business" and corp > 0:  # 协议客户 30 天后才付钱
			corp -= 1
			net = -supply
		h.flow.append({"t": b["in"], "cash": net, "text": "", "room": ready[k]})
	h.board = board


## 此刻显示的现金：真实现金减去今天还没发生的收支
func live_cash(h := player()) -> float:
	var c := float(wallet(h).cash)
	for list in flows(h):
		for f in list:
			if float(f.t) > float(s.clock):
				c -= float(f.cash)
	return c


## 今天会影响这个钱包的所有收支
func flows(h := player()) -> Array:
	if h.get("managed", false):
		return [h.flow]
	var out: Array = [s.co.flow]
	for o in own():
		out.append(o.flow)
	return out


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
	var bonus := gear_sum(h, "score") + fac_sum(h, "score") + kit_score(h) - float(chaos(h).get("score", 0.0))
	var faces: Array = h.team.desk + h.team.cleaners  # 每位客人随机碰上其中一个人
	var queue := QUEUE_ODDS * short_share("desk", h)
	var trick := lure(h) / (1.0 + lure(h)) * LURE_ODDS
	var late_left := late
	var left: int = stay.business + stay.family
	for seg in SEGMENTS:
		for i in int(stay[seg]):
			var is_late := r.randf() < float(late_left) / maxf(1.0, left)
			left -= 1
			if is_late:
				late_left -= 1
			# 破旧档住客不满，评价以 2、3 分为主；翻新后的店保持原来的评分基准
			var base := 4.35 + (float(h.cond) - 70.0) / 45.0 - (1.3 if int(h.grade) == 0 else 0.0)
			var k := r.randi() % maxi(1, faces.size())
			var luck := r.randf()
			var who: Dictionary = faces[k] if not faces.is_empty() else {}
			var mood := float(who.get("mood", h.mood))
			var face := int(who.get("serve", 0)) if luck < SERVE_ODDS else 0
			var score := base + bonus + (mood - MOOD_OK) / 160.0 + (HAPPY_SCORE if mood >= MOOD_GREAT else 0.0) - MOOD_BAD_SCORE * mood_lack(mood) + float(SERVE_SCORE.get(face, 0.0)) + r.randfn(0.0, 0.45)
			var gripes: Array = []
			var over_price := (price - fair) / fair
			score -= clampf(over_price, -0.25, 0.8) * (1.6 if seg == "business" else 2.4)
			if over_price > 0.12:
				gripes.append("price")
			if h.viral:
				score -= VIRAL_SCORE
				if i % 3 == 0:
					gripes.push_front("hype")
			var tricked := trick > 0.0 and r.randf() < trick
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
			if face < 0:
				gripes.push_front("rude")
			if r.randf() < queue:
				score -= QUEUE_SCORE
				gripes.push_front("queue")
			if mood < MOOD_BAD:
				gripes.append("rude" if (i % 2 == 0 if who.is_empty() else k < h.team.desk.size()) else "dirty")
			if has_stairs_problem(h) and r.randf() < 1.0 - 2.0 / int(h.floors):
				score -= 0.7 if seg == "family" else 0.3
				gripes.append("stairs")
			if tricked:  # 推广多带来的客人觉得上当，不管住得怎样都打一星；本来就会来的客人照常打分
				score = 1.0
				gripes.push_front("lure")
			score = clampf(score, 1.0, 5.0)
			h.wk.score += score
			h.wk.scored += 1
			if score < 4.0 and not gripes.is_empty():
				h.wk.complaints[gripes[0]] = int(h.wk.complaints.get(gripes[0], 0)) + 1
			# 不是每位客人都写评价：特别满意和不满意的更爱写，破旧档的客人很少写。觉得上当的一定写
			var odds: float = REVIEW_ODDS[1 if score < 3.0 or face != 0 else 0] * (REVIEW_SHABBY if int(h.grade) == 0 else 1.0)
			if tricked or r.randf() < odds:
				n += 1
				total += round(score)
				if h.player:
					_quote(h, day, seg, int(round(score)), gripes, r, false, ("前台" if k < h.team.desk.size() else "客房员工") + str(who.name) if face != 0 else "")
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
	"rude": ["前台爱理不理的，问什么都不耐烦。", "打电话要条毛巾，等了半小时没人理。"],
	"hype": ["照片拍得很美，真到了也就那样。", "全是来拍照的人，大堂吵得很。"],
	"lure": ["照片修得太过了，到了才发现又小又旧，感觉被骗了。", "网上看着挺好，推开门就想退房。", "刷到推荐才来的，和照片完全是两家店。"],
	"stairs": ["没电梯，拖着箱子爬到三楼。", "带老人住三楼，爬楼太辛苦了。"],
	"noise": ["隔壁在装修，白天很吵。", "楼道里都是装修的灰。"],
	"queue": ["前台就一个人，排队等了半小时才办好入住。", "退房排长队，差点误了车。"],
	"rude_by": ["%s一直甩脸色，问什么都不耐烦。", "%s说话很冲，住得一肚子气。"],
	"nice_by": ["%s特别热情，还帮忙提行李。", "%s说话很好听，住得很开心。"],
	"good": ["干净舒服，位置方便。", "老板很热情，会再来。", "睡得很好，早上还帮忙叫车。", "这个价位很满意。"],
	"meh": ["还行，没什么特别的。", "中规中矩。"],
}


func _quote(h: Dictionary, day: int, seg: String, stars: int, gripes: Array, r: RandomNumberGenerator, old := false, who := "") -> void:
	var key := "good" if stars >= 4 else ("meh" if stars == 3 and gripes.is_empty() else (str(gripes[0]) if not gripes.is_empty() else "old"))
	if who != "" and QUOTES.has({"good": "nice", "rude": "rude"}.get(key, "") + "_by"):
		key = {"good": "nice_by", "rude": "rude_by"}[key]
	var pool: Array = QUOTES[key]
	h.quotes.push_front({"day": day, "seg": seg, "stars": stars, "text": str(pool[r.randi() % pool.size()]).replace("%s", who), "old": old})
	if h.quotes.size() > 12:
		h.quotes.pop_back()


# ---------- 必须由人决定的事件 ----------

## 房间为什么打扫不完：要打扫的比 full 多就是人手不够，不然就是人够但干得慢。full 是大家都不拖慢时能打扫几间
func _clean_why(h: Dictionary, when: String, dirty: int, full: int) -> String:
	var slow: Array = []
	var sad := int(round(sad_slow(h.team.cleaners) * 100))
	if sad > 0:
		slow.append("客房员工心情差（慢 %d%%）" % sad)
	if float(h.fatigue) > 40.0:
		slow.append("客房员工太累（疲劳 %d，慢 %d%%）" % [int(h.fatigue), int(round(tired(h) * 100))])
	var mess := chaos(h)
	if not mess.is_empty():
		slow.append("%s（慢 %d%%）" % [mess.name, int(round(float(mess.slow) * 100))])
	if mgr_sum(h, "slow") > 0.0:
		slow.append("店长甩手不管（慢 %d%%）" % int(round(mgr_sum(h, "slow") * 100)))
	var why := "，".join(slow)
	if dirty > full:
		return "%s要打扫 %d 间，%d 名客房员工最多打扫 %d 间，人手不够%s" % [when, dirty, h.policy.cleaners, full, "。干得也慢：" + why if why != "" else ""]
	return "人手够，但干得慢：" + why


## 太累让打扫慢几成
static func tired(h: Dictionary) -> float:
	return 0.45 * maxf(0.0, float(h.fatigue) - 40.0) / 60.0


## 客人到店没房的原因：超售多接了几个预订，还有几间房没打扫出来
static func walk_why(oversold: int, unclean: int, messy: String) -> String:
	var oversell := "超售多接了 %d 个预订" % oversold
	var mess := "%d 间房没打扫出来：%s" % [unclean, messy]
	if oversold > 0:
		return "原因：%s，%s。" % [oversell, "还有 " + mess if unclean > 0 else "订的人都来了。房间都打扫好了"]
	return "原因：有 %s。和超售无关。" % mess


func _maybe_event(h: Dictionary, day: int, price: int, over: int, r: RandomNumberGenerator, why := "") -> void:
	var e := {}
	# 每天的随机数个数固定，避免互相影响
	var roll_boiler := r.randf()
	var roll_quit := r.randf()
	var roll_lift := r.randf()
	var roll_kiosk := r.randf()
	if over > 0:
		var cost := int(over * (price * 1.5 + 80))
		e = {
			"kind": "walk", "count": over, "cost": cost, "title": "%d 位客人到店，没有房了" % over,
			"text": why,
			"options": ["转去别的酒店，付房费和车费（¥%s）" % money(cost), "道歉退款，不赔偿（会有差评）"],
		}
	elif int(h.broken) == 0 and roll_boiler < maxf(0.0, float(h.wear) - 60.0) / 40.0 * 0.07 + NO_TECH_BREAK * short_share("tech", h):
		e = {
			"kind": "boiler", "title": "热水设备坏了",
			"text": "设备老化太久，今天彻底罢工，全楼没有热水。" if float(h.wear) > 60.0 else "维修工不够，小毛病没人处理，拖成了大故障，全楼没有热水。",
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
	elif kiosk_works(h) and h.open and not h.managed and (float(h.kiosk_wear) >= 100.0 or roll_kiosk < 0.0008 + maxf(0.0, float(h.kiosk_wear) - 40.0) / 60.0 * 0.008):
		var dead := float(h.kiosk_wear) >= 100.0
		h.kiosk_broken = true
		e = {
			"kind": "kiosk", "title": "自助入住机坏了",
			"text": ("用得太久，修不好了，只能换新的。" if dead else "") + "没好之前，夜里的客人都要前台办入住。前台不到 %d 人就要加班%s。" % [full_desk(h), "，客人也会排长队" if int(h.rooms) > ROOMS_PER_CLERK else ""],
			"options": ["换一台新的（¥%s，%d 天装好）" % [money(KIOSK_COST), KIOSK_DAYS] if dead else "今天修好（¥%s）" % money(KIOSK_FIX), "先不管"],
			"need": [KIOSK_COST if dead else KIOSK_FIX, 0],
		}
	elif int(h.policy.cleaners) > 0 and float(h.fatigue) > 82.0 and roll_quit < 0.35:
		e = {
			"kind": "quit", "title": "客房员工想辞职",
			"text": "“每天都打扫不完，我撑不住了。”疲劳度 %d。" % int(h.fatigue),
			"options": ["放带薪假，请临时工顶班（¥1,800）", "口头安慰一下（多半会走）"],
		}
	if e.is_empty():
		return
	if not h.mgr.is_empty():  # 有店长的店，店长当场处理
		_apply_choice(h, e, 0 if int(wallet(h).cash) > 15000 else 1)
		s.news.append("%s%s，%s已经处理。%s" % [_tag(h), e.title, h.mgr.name, why if e.kind == "walk" else ""])
	elif h.player:
		e.hotel = int(h.id)
		e.title = _tag(h) + e.title
		e.day = day
		e.t = {"walk": 21.0, "boiler": 19.0, "lift": 17.0, "kiosk": 18.0, "quit": 22.0}[e.kind] / 24.0
		_push_event(e)
	else:
		_apply_choice(h, e, 0 if int(wallet(h).cash) > 15000 else 1)


func _push_event(e: Dictionary) -> void:
	if s.event.is_empty():
		s.event = e
	else:
		for q in [s.event] + s.queue:
			if q.kind == e.kind and int(q.get("hotel", -1)) == int(e.get("hotel", -1)) and e.kind != "walk":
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
					_note(_tag(h) + "%d 位客人到店没房，没有赔偿" % e.count)
		"boiler":
			if choice == 0:
				_pay(h, 9000)
				h.wear = 10.0
				h.broken = 0
				_calm_boiler(h)
				if h.player:
					h.known_wear = 10
					h.known_wear_day = day
					_note(_tag(h) + "热水设备坏了，花 ¥9,000 急修")
			elif choice == 1:
				_pay(h, 2500)
				h.wear = 72.0
				h.broken = 2
				if h.player:
					_note(_tag(h) + "热水设备坏了，只凑合修了一下")
			else:
				h.wear = 100.0
				h.broken = 5
				if h.player:
					_note(_tag(h) + "热水设备坏了，决定不修")
		"lift":
			_pay(h, 7000 if choice == 0 else 2500)
			h.lift_wear = 15.0 if choice == 0 else 30.0
			h.lift_broken = 0 if choice == 0 else 6
		"kiosk":
			if choice == 0 and not (buy_kiosk(h) if float(h.kiosk_wear) >= 100.0 else fix_kiosk(h)) and h.player:
				s.news.append(_tag(h) + "现金不够，自助入住机还坏着。")
		"arbitration":
			_answer_arbitration(h, e, choice)
		"quit":
			if choice == 0:
				_pay(h, 1800)
				h.fatigue = maxf(0.0, float(h.fatigue) - 45.0)
			elif _rng(day, 70).randf() < 0.75:
				_drop(h, "cleaners")
				_add_staff(h, "cleaners", -1)
				if h.player:
					_note(_tag(h) + "一名客房员工累到辞职，剩 %d 人" % h.policy.cleaners)
				if h.open and not has_min_staff(h):
					_short_staffed(h)
		"deal":
			_answer_deal(e, choice)
		"lease", "stay", "sale", "soft", "prepay":
			_answer_landlord(h, e, choice)
		"corp":
			_answer_corp(h, e, choice)
		"manage":
			_answer_managed(e, choice)
		"leave", "dirty", "rude":
			_answer_mood(h, e, choice)
		"feud":
			_answer_feud(e, choice)
		"short":
			if choice == 0:
				_pay(h, HIRE_COST * 2)
				_add_staff(h, e.get("role", "cleaners"), 1)
			else:
				_shut(h)
				_note(_tag(h) + "人手不足，酒店停业")


func _answer_arbitration(h: Dictionary, e: Dictionary, choice: int) -> void:
	var extra := float(e.due) * ARBITRATION_COMP
	var result := "补发欠薪并支付 25% 经济补偿"
	if choice != 0:
		var lost: bool = e.get("again", false) or _rng(int(e.day), 670 + int(h.id)).randf() < 0.65
		extra = float(e.due) * (0.5 if lost else 0.0) + (ARBITRATION_LEGAL if lost else ARBITRATION_LEGAL * 0.6)
		result = "仲裁败诉，补发欠薪、50% 赔偿和律师费" if lost else "仲裁未支持额外赔偿，但仍要补发欠薪和律师费"
		if lost:
			h.mood = maxf(0.0, float(h.mood) - 5.0)
	var owed := float(h.wages_due)
	wallet(h).cash = int(round(float(wallet(h).cash) - owed - extra))
	h.wk.other = float(h.wk.other) + extra  # 工资已按天计入成本，这里只把赔偿和律师费记成一次支出
	h.wages_due = 0.0
	h.withhold_pay = false
	h.arrears = false
	_note(_tag(h) + "劳动仲裁：%s，共付 ¥%s" % [result, money(owed + extra)])


## 有人辞职后低于最少配置：要么马上补人，要么停业
func _short_staffed(h: Dictionary, role := "cleaners") -> void:
	var e := {
		"kind": "short", "day": int(s.day) - 1, "t": 0.0, "title": "人手不够，明天不能营业",
		"role": role, "text": "这家酒店至少要 %d 名%s。停业期间租金照付，招够人才能重新开业。" % [min_desk(h) if role == "desk" else min_cleaners(h), ROLE_NAME[role]],
		"options": ["马上加急招一个人（¥1,600）", "先停业"], "hotel": int(h.id),
	}
	if h.player and h.mgr.is_empty():
		_push_event(e)
	else:
		_apply_choice(h, e, 0)


# ---------- 破产公司的资产 ----------

## 每周三看一次。经济越差，破产的公司越多。只出现买得起的，最早第 9 周出现。
func _maybe_deal(day: int) -> void:
	var r := _rng(day, 75)
	if s.over != "" or day < DEAL_FROM_DAY or day % 7 != 3 or r.randf() > clampf(0.10 - 0.12 * econ(day), 0.03, 0.2):
		return
	var d := r.randi() % DEALS.size()
	var spot := r.randf()
	var part := clampf(r.randf_range(0.56, 0.90) + 0.06 * econ(day), 0.56, 0.95)
	var real := r.randf_range(0.85, 1.10)
	var bad := r.randf() < DEAL_BAD
	if bad:
		real *= r.randf_range(0.45, 0.65)
	var who: String = DEAL_COMPANIES[r.randi() % DEAL_COMPANIES.size()]
	while d >= 0:
		var kind: Dictionary = DEALS[d]
		var value: float = snappedf(lerpf(kind.value[0], kind.value[1], spot), 1000.0)
		var price := int(snappedf(value * part, 1000.0))
		if price <= int(s.co.cash):
			var fee := maxi(1500, int(snappedf(value * 0.01, 100.0)))
			_push_event({
				"kind": "deal", "day": day, "t": 10.0 / 24.0, "asset": d, "price": price, "fee": fee, "worth": value * real, "bad": bad,
				"title": "%s破产，低价卖资产" % who,
				"text": "%s，评估价 ¥%s，现在只要 ¥%s。东西便宜，但可能藏着问题。" % [kind.name, money(value), money(price)],
				"options": ["先花 ¥%s 请人查清楚" % money(fee), "不查，直接买（¥%s）" % money(price), "不买"],
				"need": [fee, price, 0],
			})
			return
		d -= 1  # 买不起，换小一档的


func _answer_deal(e: Dictionary, choice: int) -> void:
	var kind: Dictionary = DEALS[e.asset]
	if choice == e.options.size() - 1:
		return
	if e.has("fee") and choice == 0:
		_co_pay(e.fee)
		var get_back := asset_value(e)
		var next := e.duplicate()
		next.erase("fee")
		next.day = int(floor(now()))
		next.t = now() - next.day - 0.001
		next.title = "查清楚了：%s" % ("有问题" if e.bad else "没有隐藏问题")
		next.text = "%s%s，要价 ¥%s。按现在的行情，卖掉大约能拿回 ¥%s。" % [kind.name, "，但是" + kind.bad if e.bad else "", money(e.price), money(get_back)]
		next.options = ["买下（¥%s）" % money(e.price), "不买"]
		next.need = [e.price, 0]
		_push_event(next)
		return
	if int(s.co.cash) < int(e.price):
		s.news.append("现金不够，没买成。")
		return
	s.co.cash = int(s.co.cash) - int(e.price)
	s.co.wk.deals = float(s.co.wk.deals) - float(e.price)
	s.deals = int(s.deals) + 1
	s.assets.append({"id": int(s.deals), "asset": int(e.asset), "cost": int(e.price), "worth": float(e.worth), "bad": e.bad})
	s.news.append("买下了%s。%s" % [kind.name, "买完才发现：%s。" % kind.bad if e.bad and e.has("fee") else "在“银行”里可以卖掉。"])
	_note("花 ¥%s 买下破产公司的%s" % [money(e.price), kind.name])


func asset(id: int) -> Dictionary:
	for a in s.assets:
		if int(a.id) == id:
			return a
	return {}


## 现在正常卖掉，扣掉税和中介费以后能拿到多少
func asset_value(a: Dictionary) -> float:
	return float(a.worth) * (1.0 + float(DEALS[a.asset].swing) * econ(int(s.day))) * (1.0 - SELL_COST)


func assets_value() -> float:
	var t := 0.0
	for a in s.assets:
		t += asset_value(a)
	return t


## 正在卖的话，还剩几天；没在卖返回 -1
func selling_left(id: int) -> float:
	for j in s.co.jobs:
		if j.kind == "sell" and int(j.role) == id:
			return float(j.end) - now()
	return -1.0


## 正常挂牌：要等，成交价按卖掉那天的行情算
func sell_asset(id: int) -> bool:
	var a := asset(id)
	if a.is_empty() or selling_left(id) >= 0.0:
		return false
	_job(s.co, "sell", "卖%s" % DEALS[a.asset].name, int(DEALS[a.asset].days), str(id))
	return true


## 急售：马上拿钱，但便宜很多
func rush_asset(id: int) -> bool:
	var a := asset(id)
	if a.is_empty():
		return false
	s.co.jobs = s.co.jobs.filter(func(j): return j.kind != "sell" or int(j.role) != id)
	_sold(a, RUSH_SALE)
	return true


func _sold(a: Dictionary, part: float) -> void:
	if a.is_empty():
		return
	var got := int(round(asset_value(a) * part))
	s.co.cash = int(s.co.cash) + got
	s.co.wk.deals = float(s.co.wk.deals) + got
	s.assets.erase(a)
	var gain := got - int(a.cost)
	var line := "卖掉%s，到手 ¥%s，%s ¥%s" % [DEALS[a.asset].name, money(got), "赚了" if gain >= 0 else "亏了", money(absi(gain))]
	s.news.append(line)
	_note(line)


# ---------- 房东 ----------

func _landlord_day(h: Dictionary, day: int) -> void:
	if h.managed or h.owned:
		return
	if int(h.leave) >= 0:
		if day >= int(h.leave):
			_move_out(h)
		return
	var left := int(h.lease_end) - day
	if left == LEASE_NOTICE:
		if _rng(day, 420 + int(h.id)).randf() < LEASE_ODDS:
			_push_event(_lease_offer(h, day))
		else:
			_renew(h, int(h.rent), 1)
			s.news.append(_tag(h) + "租约按原价续了一年，月租还是 ¥%s。" % money(h.rent))
	elif left <= 0:  # 没谈的话原样续一年
		h.lease_end = day + LEASE_DAYS
	elif day % 7 == 4 and left > LEASE_NOTICE + 7 and day - int(h.opened) > 90 and not h.tough and _rng(day, 500 + int(h.id)).randf() < 0.004:
		_push_event(_sale_offer(h, day))


## 续租时碰到的房租事件。涨和降的机会差不多，经济好时涨的多一点
func _lease_offer(h: Dictionary, day: int) -> Dictionary:
	var r := _rng(day, 400 + int(h.id))
	var worse := r.randf() < clampf(0.5 + 0.2 * econ(day), 0.35, 0.65)
	var which := r.randf()
	var up := r.randf_range(RENT_MOVE[0], RENT_MOVE[1])
	var base := {"day": day, "t": 11.0 / 24.0, "hotel": int(h.id), "up": up}
	var now_rent := "租约还有 %d 天到期，现在月租 ¥%s。" % [LEASE_NOTICE, money(h.rent)]
	var last := "\n这是你唯一的店。搬走前没有别的店，游戏就结束。" if mine().size() == 1 else ""
	var leave := "搬走，%d 天后交楼，退押金" % LEAVE_DAYS
	if worse and which < (0.4 if h.tough else 0.2):
		var more := _round_rent(h, up + 0.07)
		base.merge({
			"kind": "stay", "rent": more, "title": _tag(h) + "房东想收回楼",
			"text": "有人看中了这栋楼，出更高的价钱。" + now_rent + last,
			"options": ["加钱留下，月租 ¥%s，签一年" % money(more), leave], "skip": 0,
		})
	elif worse:
		var next := _round_rent(h, up)
		var why: String = "楼换了新房东，新房东想多收租。" if h.tough else ["附近新开了地铁口，来的人多了。", "旁边的商圈热闹起来，铺子都在涨租。"][r.randi() % 2]
		base.merge({
			"kind": "lease", "rent": next, "lock": next, "title": _tag(h) + "房东想涨房租",
			"text": why + now_rent + "房东要 ¥%s（+%d%%）。" % [money(next), int(round((next / float(h.rent) - 1.0) * 100.0))] + last,
			"options": ["讲价（谈成少涨，谈崩会更贵）", "签三年，月租 ¥%s，三年内不再变，多交一个月押金" % money(next), "答应，月租 ¥%s，签一年" % money(next), leave],
			"need": [0, next, 0, 0], "skip": 2,
		})
	elif which < 0.6:
		base.merge({
			"kind": "soft", "title": _tag(h) + "可以找房东降租",
			"text": "周边空铺变多，房东怕租不出去。" + now_rent,
			"options": ["客气地提，降 5%（多半能成）", "说不降就搬走，降 10%（不到一半能成，谈崩了以后更难谈）", "不提，按原价续一年"],
		})
	else:
		var less := _round_rent(h, -PREPAY_CUT)
		base.merge({
			"kind": "prepay", "rent": less, "title": _tag(h) + "房东急用钱",
			"text": "房东想让你一次付清半年房租，月租可以便宜 %d%%。" % int(PREPAY_CUT * 100) + now_rent,
			"options": ["预付半年 ¥%s，月租降到 ¥%s" % [money(less * 6), money(less)], "不付，按原价续一年"], "need": [less * 6, 0],
		})
	return base


static func _round_rent(h: Dictionary, up: float) -> int:
	return int(snappedf(float(h.rent) * (1.0 + up), 100.0))


## 房东卖楼：租客可以优先买，便宜 5%
func _sale_offer(h: Dictionary, day: int) -> Dictionary:
	var why := buy_blocker(h, 0.95)
	var price := building_value(h) * 0.95
	return {
		"kind": "sale", "day": day, "t": 11.0 / 24.0, "hotel": int(h.id), "title": _tag(h) + "房东要卖楼",
		"text": "要价 ¥%s，比市价便宜 5%%，你可以优先买。不买的话租约照旧，但新房东续租时会更难谈。" % money(price) + ("\n现在买不了：%s" % why if why != "" else ""),
		"options": ["买下来（首付 ¥%s，押金可抵）" % money(price * (1.0 - MORTGAGE_LTV)), "不买"],
		"need": [int(price * (1.0 - MORTGAGE_LTV)) - held(h) if why == "" else 1 << 40, 0],
	}


func _answer_landlord(h: Dictionary, e: Dictionary, choice: int) -> void:
	match e.kind:
		"stay":
			if choice == 0:
				_renew(h, int(e.rent), 1)
			else:
				h.leave = int(e.day) + LEAVE_DAYS
				_note(_tag(h) + "没有续租，%d 天后搬走" % LEAVE_DAYS)
		"sale":
			if choice == 0 and buy_building(MORTGAGE_MONTHS, h, 0.95):
				s.news.append(_tag(h) + "楼买下来了，以后不用交房租。")
			else:
				h.tough = true
				_note(_tag(h) + "楼卖给了别人，换了房东")
		"soft":
			if choice == 2:
				_renew(h, int(h.rent), 1)
				return
			var ask := 0.05 if choice == 0 else 0.10
			var odds := (0.75 if choice == 0 else 0.4) - (0.15 if h.tough else 0.0)
			if _rng(int(e.day), 430 + int(h.id)).randf() < odds:
				_renew(h, _round_rent(h, -ask), 1)
				s.news.append(_tag(h) + "房东同意降租，月租 ¥%s。" % money(h.rent))
			else:
				_renew(h, int(h.rent), 1)
				h.tough = h.tough or choice == 1
				s.news.append(_tag(h) + "房东不肯降，按原价续了一年。" + ("房东记住了这次威胁，以后更难谈。" if choice == 1 else ""))
		"prepay":
			_renew(h, int(h.rent) if choice == 1 else int(e.rent), 1)
			if choice == 0:
				wallet(h).cash = int(wallet(h).cash) - 6 * int(h.rent)
				h.prepaid = int(h.prepaid) + 6
		"lease":
			if choice == 3:
				h.leave = int(e.day) + LEAVE_DAYS
				_note(_tag(h) + "没有续租，%d 天后搬走" % LEAVE_DAYS)
			elif choice == 1:
				var more := int(e.lock)
				if int(s.co.cash) < more:
					s.news.append("现金不够交押金，只续了一年。")
					_renew(h, int(e.rent), 1)
					return
				s.co.cash = int(s.co.cash) - more
				h.deposit = int(h.deposit) + more
				_renew(h, int(e.lock), 3)
			elif choice == 2:
				_renew(h, int(e.rent), 1)
			else:
				var r := _rng(int(e.day), 410 + int(h.id))
				var chance := 0.40 + rating_gap(h) * 0.3 + (float(s.credit) - 50.0) / 250.0 - (0.15 if h.tough else 0.0)
				var good := r.randf() < chance  # 谈成少涨 5 个百分点，谈崩多涨 3 个
				_renew(h, _round_rent(h, float(e.up) + (-0.05 if good else 0.03)), 1)
				s.news.append(_tag(h) + ("讲价成功，月租 ¥%s。" if good else "没谈拢，房东反而加了价，月租 ¥%s。") % money(h.rent))


func _renew(h: Dictionary, rent: int, years: int) -> void:
	h.rent = rent
	h.lease_end = int(h.lease_end) + LEASE_DAYS * years
	_note(_tag(h) + "续租 %d 年，月租 ¥%s" % [years, money(rent)])


## 交楼：退押金，员工遣散，结清工资和水电
func _move_out(h: Dictionary) -> void:
	s.co.cash = int(round(float(s.co.cash) + float(held(h)) - float(h.wages_due) - float(h.util_due)))
	h.wages_due = 0.0
	h.withhold_pay = false
	h.arrears = false
	h.util_due = 0.0
	h.deposit = 0
	h.prepaid = 0
	var where: String = LOTS[h.lot].area
	_note("从%s搬走，拿回押金" % where)
	s.news.append("%s店已经交还给房东，押金退回。" % where)
	if mine().size() > 1:
		_remove_hotel(h)
		return
	s.over = "closed"
	s.over_text = "最后一家店交还给了房东，你带着 ¥%s 离开。" % money(net_worth())
	s.final_worth = int(round(net_worth()))


# ---------- 员工心情 ----------

## 下一次拖欠被申请劳动仲裁的概率：前几次看员工性格，只要有一个人去告就算；第 SUE_SURE 次一定会。
## seen 是只按玩家看得出来的性格算，刚来的当普通人
func arbitration_chance(h := player(), seen := false) -> float:
	if int(h.wage_delays) + 1 >= SUE_SURE:
		return 1.0
	var calm := 1.0
	for role in ROLE_NAME:
		for p in h.team[role]:
			calm *= 1.0 - float(SUE[0 if seen and int(s.day) - int(p.day) < TRAIT_DAYS else int(p.sue)])
	return 1.0 - calm


## 主动决定这一期是否拖欠。每次只管一期，下个发薪日恢复正常；发薪前可以撤销。
func set_wage_delay(on: bool, h := player()) -> bool:
	if h.managed or (on and float(h.wages_due) <= 0.0):
		return false
	h.withhold_pay = on
	return true


## 每两周一发。决定拖欠时钱留在公司，但欠款不会消失，员工可能申请劳动仲裁。
func _payroll(h: Dictionary, day: int) -> void:
	if not h.get("withhold_pay", false) or float(h.wages_due) <= 0.0:
		_flow(h, 9.5, -float(h.wages_due), "发工资")
		wallet(h).cash = int(round(float(wallet(h).cash) - float(h.wages_due)))
		h.wages_due = 0.0
		h.arrears = false
		return
	var chance := arbitration_chance(h)
	h.withhold_pay = false
	h.arrears = true
	h.wage_delays = int(h.get("wage_delays", 0)) + 1
	_cheer(h, -WITHHOLD_MOOD, "被拖欠工资")
	_note(_tag(h) + "拖欠本期工资 ¥%s，员工心情降到 %d" % [money(h.wages_due), int(h.mood)])
	if h.player and _rng(day, 650 + int(h.id)).randf() < chance:
		_start_arbitration(h, day)


func _start_arbitration(h: Dictionary, day: int) -> void:
	h.arbitrations = int(h.get("arbitrations", 0)) + 1
	var due := float(h.wages_due)
	var again := int(h.wage_delays) >= SUE_SURE
	_push_event({
		"kind": "arbitration", "hotel": int(h.id), "day": day, "t": 10.0 / 24.0, "due": due, "again": again, "skip": 0 if again else 1,
		"title": _tag(h) + "员工申请了劳动仲裁",
		"text": "员工要求补发拖欠的工资 ¥%s，并支付经济补偿。主动和解要另付欠薪的 25%%；%s" % [money(due), "你已经拖欠了好几次，应诉一定败诉，赔得更多。" if again else "应诉可能只花律师费，也可能赔偿更多。"],
		"options": ["补发并赔偿（约 ¥%s）" % money(due * (1.0 + ARBITRATION_COMP)), ("应诉（必败，约 ¥%s）" % money(due * 1.5 + ARBITRATION_LEGAL)) if again else "应诉（结果不确定）"],
		"need": [int(ceil(due * (1.0 + ARBITRATION_COMP))), 0],
	})


## 现在的工资、福利、忙闲和店长，会让心情慢慢走到多少
func mood_target(h: Dictionary) -> float:
	return clampf(mood_parts(h).reduce(func(t, x): return t + float(x[1]), MOOD_OK), 0.0, 100.0)


## 店里的哪些情况让心情比 MOOD_OK 高或低：[原因, 多少]
func mood_parts(h: Dictionary) -> Array:
	var out: Array = [["工资%s" % PAY_NAME[h.policy.pay], PAY_MOOD[h.policy.pay]], ["太累，疲劳 %d" % int(h.fatigue), -maxf(0.0, float(h.fatigue) - 35.0) * 0.6]]
	for k in h.perks:
		out.append([PERKS[k].name, float(PERKS[k].mood)])
	if not h.mgr.is_empty():
		var care := (float(h.mgr.care) - 0.5) * 12.0
		out.append(["店长会管人" if care > 0.0 else "店长不会管人", care])
		for k in MGR_TRAITS:
			var x: Dictionary = MGR_TRAITS[k].get(int(h.mgr.get(k, 0)), {})
			if x.has("mood"):
				out.append(["店长" + x.text.get_slice("：", 0), x.mood])
	if h.get("arrears", false):
		out.append(["拖欠的工资还没结清", -12.0])  # 欠薪没结清前，员工不会马上当没事发生
	if overtime(h):
		out.append(["被强制加班", -OVERTIME_MOOD])
	out.append(["前台人手不够", -SHORT_MOOD * short_share("desk", h)])
	var mess := chaos(h)
	out.append([mess.get("name", ""), -float(mess.get("mood", 0.0))])
	return out.filter(func(x): return x[1] != 0.0)


## 这个人心情好、不好的原因：good 和 bad 是写好的句子，trend 是接下来会怎样
func mood_why(h: Dictionary, p: Dictionary) -> Dictionary:
	var list := mood_parts(h)
	var foes := PackedStringArray()
	var out := {"good": [], "bad": []}
	for b in bonds_of(h, p):
		if b.kind < 0:
			foes.append(b.mate.name)
			out.bad.append("和%s闹矛盾，每天 −%s" % [b.mate.name, ("%.1f" % (FEUD_DAY * swing(p, -1.0))).trim_suffix(".0")])
		else:
			list.append(["和%s谈恋爱" % b.mate.name if b.kind == LOVE else "和%s其乐融融" % b.mate.name, LOVE_MOOD if b.kind == LOVE else HARMONY_MOOD])
	for x in p.log:
		var ago := int(s.day) - int(x.day)
		if ago < FEEL_DAYS:
			list.append(["%s%s" % ["今天" if ago == 0 else "%d 天前" % ago, x.why], x.by])
	for x in list:
		var by := int(round(float(x[1])))
		if by != 0:
			out["good" if by > 0 else "bad"].append("%s %s%d" % [x[0], "+" if by > 0 else "−", absi(by)])
	var goal := int(round(mood_goal(h, p)))
	if not foes.is_empty():
		out.trend = "心情每天往下掉，直到和%s分开" % "、".join(foes)
	elif absi(goal - int(p.mood)) <= 1:
		out.trend = "心情稳定"
	else:
		out.trend = "心情会慢慢%s %d" % ["涨到" if goal > int(p.mood) else "掉到", goal]
	return out


## 这个人的心情会慢慢走到多少：店里的情况，加上和同事的关系
func mood_goal(h: Dictionary, p: Dictionary) -> float:
	return 0.0 if feuds_of(h, p) > 0 else _calm_goal(h, p)


## 不算矛盾，心情会走到多少
func _calm_goal(h: Dictionary, p: Dictionary) -> float:
	return clampf(mood_target(h) + bonds_of(h, p).reduce(func(t, b): return t + (LOVE_MOOD if b.kind == LOVE else (HARMONY_MOOD if b.kind > 0 else 0.0)), 0.0), 0.0, 100.0)


## 这个人和同店的几个人有矛盾
func feuds_of(h: Dictionary, p: Dictionary) -> int:
	return bonds_of(h, p).filter(func(b): return b.kind < 0).size()


## 全店平均的心情会慢慢走到多少
func mood_average_goal(h: Dictionary) -> float:
	var list := people_of(h)
	return mood_target(h) if list.is_empty() else list.reduce(func(t, p): return t + mood_goal(h, p), 0.0) / list.size()


func set_pay(level: int, h := player()) -> void:
	h.policy.pay = clampi(level, 0, PAY.size() - 1)


func toggle_perk(k: String, h := player()) -> void:
	if k in h.perks:
		h.perks.erase(k)
	else:
		h.perks.append(k)


## 心情每天变一点，变差比变好快。心情差会有人辞职、怠慢客人
func _mood_day(h: Dictionary, day: int) -> void:
	var list := people_of(h)
	for p in list:
		var move := clampf(_calm_goal(h, p) - float(p.mood), -1.5 * swing(p, -1.0), 0.8 * swing(p, 1.0))
		var feuds := feuds_of(h, p)
		if feuds > 0:  # 有矛盾的同事还在，心情只会一天天往下掉，不会回升
			move = minf(0.0, move) - FEUD_DAY * feuds * swing(p, -1.0)
		p.mood = clampf(float(p.mood) + move, 0.0, 100.0)
	_mean_mood(h)
	if not h.open or list.is_empty():
		return
	var r := _rng(day, 600 + int(h.id))
	var roll := r.randf()
	var bad := r.randf()
	var praise := r.randf()
	for p in list:  # 每个人想不想走，看自己的心情
		roll -= TURNOVER / 365.0 * exp((MOOD_OK - float(p.mood)) / 18.0)
		if roll >= 0.0:
			continue
		var role: String = find_person(int(p.id)).role
		_mood_event(h, {
			"kind": "leave", "role": role, "who": int(p.id), "day": day, "t": 18.0 / 24.0, "title": "%s%s要辞职" % [ROLE_NAME[role], p.name],
			"text": ("“别家给得更多，这里干得不开心。”" if float(p.mood) < 55.0 else "“家里有事，我想换个地方。”") + "%s的心情 %d。" % [p.name, int(p.mood)],
			"options": ["给 ¥%s 奖金留人（多半会留下）" % money(KEEP_BONUS), "让%s走" % p.name],
		})
		return
	# 每位住客随机碰上一名前台或客房员工，看那个人的心情。住的客人越多，越容易有人投诉或表扬。一天最多各一次
	var faces: Array = h.team.desk + h.team.cleaners
	if praise < any_guest(h, PRAISE_ODDS * happy_share(faces)):
		var stars: Array = faces.filter(func(p): return float(p.mood) >= MOOD_GREAT)
		var star: Dictionary = stars[r.randi() % stars.size()]
		var who := ("前台" if star in h.team.desk else "客房员工") + str(star.name)
		_add_reviews(h, day, 5.0 * PRAISE_REVIEWS, PRAISE_REVIEWS)
		_quote(h, day, SEGMENTS[r.randi() % SEGMENTS.size()], 5, [], r, false, who)
		s.news.append(_tag(h) + "客人点名表扬%s，多了 %d 条五星好评。" % [who, PRAISE_REVIEWS])
	var lacks := faces.map(func(p): return mood_lack(p.mood))
	if bad < any_guest(h, COMPLAIN_ODDS * lacks.reduce(func(sum, x): return sum + x, 0.0) / maxf(1.0, faces.size())):
		var worst: Dictionary = faces[r.rand_weighted(PackedFloat32Array(lacks))]
		var kind := "rude" if worst in h.team.desk else "dirty"
		var cost := int(price_on(h, day) * 2 + 600)
		_mood_event(h, {
			"kind": kind, "cost": cost, "day": day, "t": 20.0 / 24.0,
			"title": "客人投诉房间很脏" if kind == "dirty" else "客人投诉服务态度差",
			"text": ("床单上有头发，浴室也没擦，是%s打扫的。" if kind == "dirty" else "前台%s和客人吵了起来，旁边的人都在拍。") % worst.name + "%s的心情只有 %d。" % [worst.name, int(worst.mood)],
			"options": ["退房费，道歉，再给员工培训（¥%s）" % money(cost), "口头道歉（会有差评）"],
		})


func _mood_event(h: Dictionary, e: Dictionary) -> void:
	if not h.mgr.is_empty():
		_apply_choice(h, e, 0 if int(wallet(h).cash) > 15000 else 1)
		s.news.append("%s%s，%s已经处理。" % [_tag(h), e.title, h.mgr.name])
		return
	e.hotel = int(h.id)
	e.title = _tag(h) + e.title
	_push_event(e)


func _answer_mood(h: Dictionary, e: Dictionary, choice: int) -> void:
	if e.kind != "leave":
		if choice == 0:
			_pay(h, float(e.cost))
			_add_reviews(h, int(s.day), 3.0, 1)
			_cheer(h, 4.0, "参加了培训")
		else:
			_add_reviews(h, int(s.day), 4.0, 4)
			h.wk.complaints[e.kind] = int(h.wk.complaints.get(e.kind, 0)) + 4
			_note(_tag(h) + e.title.trim_prefix(_tag(h)) + "，没有赔偿")
		return
	var x := find_person(int(e.get("who", -1)))
	if staff(e.role, h) <= 0 or (e.has("who") and x.is_empty()):  # 人已经走了
		return
	if choice == 0:
		_pay(h, KEEP_BONUS)
		if _rng(int(e.day), 610 + int(h.id)).randf() < 0.75:
			if not x.is_empty():
				_feel(x.who, KEEP_MOOD, "拿到了留人奖金")
				_mean_mood(h)
			return
		s.news.append(_tag(h) + "奖金给了，人还是走了。")
	_drop(h, e.role, int(e.get("who", -1)))
	_add_staff(h, e.role, -1)
	_note(_tag(h) + "%s%s辞职" % [ROLE_NAME[e.role], x.who.name if not x.is_empty() else ""])
	if h.open and not has_min_staff(h):
		_short_staffed(h, e.role)


# ---------- 评星 ----------

## 设施分，满分 600：档次、房间新旧、加装的设备和电梯
func facility_score(h: Dictionary) -> int:
	var t := float(TIERS[h.grade].points) * (0.6 + 0.4 * float(h.cond) / 100.0)
	for k in h.gear:
		t += 12.0 * gear_share(h, k)
	t += fac_sum(h, "points")
	return int(t + (10.0 if h.lift else 0.0))


## 服务达标率（%）：客人评分占六成，员工心情占四成
func service_score(h: Dictionary) -> int:
	return int(60.0 * clampf((rating(h) - 2.0) / 2.8, 0.0, 1.0) + 0.4 * float(h.mood))


## 评 n 星的每条要求，现在做到没有
func star_checks(h: Dictionary, n: int) -> Array:
	var x: Dictionary = STARS[n]
	var tier := "顶奢或度假村" if n == 5 else "%s或更高" % TIERS[x.tier].name
	return [
		{"text": "开业满一年", "now": "%d 周" % ((int(s.day) - int(h.opened)) / 7), "ok": int(s.day) - int(h.opened) >= STAR_WAIT},
		{"text": "至少 %d 间房" % x.rooms, "now": "%d 间" % h.rooms, "ok": int(h.rooms) >= int(x.rooms)},
		{"text": "%d 层及以上要有电梯" % x.lift, "now": "有" if h.lift else "%d 层，没有" % h.floors, "ok": h.lift or int(h.floors) < int(x.lift)},
		{"text": "装修：%s" % tier, "now": TIERS[h.grade].name, "ok": int(h.grade) >= int(x.tier)},
		{"text": "设施分 %d" % x.facility, "now": "%d" % facility_score(h), "ok": facility_score(h) >= int(x.facility)},
		{"text": "服务达标率 %d%%" % x.service, "now": "%d%%" % service_score(h), "ok": service_score(h) >= int(x.service)},
	]


## 第一条没做到的要求，都做到了是空字符串
func star_missing(h: Dictionary, n: int) -> String:
	for c in star_checks(h, n):
		if not c.ok:
			return c.text
	return ""


## 为什么现在不能申请；空字符串表示可以
func star_blocker(h: Dictionary, n: int) -> String:
	if h.managed:
		return "楼是业主的，由业主决定"
	if has_job("star", h):
		return "正在评审"
	if n <= int(h.star) and int(h.star_day) + STAR_VALID - int(s.day) > 90:
		return "已经是 %d 星" % h.star
	var why := star_missing(h, n)
	if why != "":
		return "还没做到：" + why
	return "现金不够" if live_cash(h) < int(STARS[n].fee) else ""


## 申请评星，一个月后来检查。检查当天没达标就不通过，钱不退
func apply_star(n: int, h := player()) -> bool:
	if star_blocker(h, n) != "":
		return false
	_pay(h, int(STARS[n].fee))
	_job(h, "star", "评 %d 星，等检查" % n, STAR_DAYS, str(n))
	_note(_tag(h) + "申请评 %d 星，花费 ¥%s" % [n, money(STARS[n].fee)])
	return true


func _star_result(h: Dictionary, n: int) -> void:
	var why := star_missing(h, n)
	if why != "":
		s.news.append(_tag(h) + "%d 星没评上：%s没做到。" % [n, why])
		_note(_tag(h) + "%d 星没评上" % n)
		if int(h.star) > 0 and int(s.day) - int(h.star_day) >= STAR_VALID:  # 旧的也已经到期
			h.star = 0
		return
	h.star = n
	h.star_day = int(s.day)
	_cheer(h, 5.0, "店里评上了星级")
	s.news.append(_tag(h) + "评上 %d 星了！合理房价约 ¥%d，记得改房价。" % [n, int(fair_price(h))])
	_note(_tag(h) + "评上 %d 星" % n)


## 每年复核一次，三年到期
func _star_day(h: Dictionary, day: int) -> void:
	var age := day - int(h.star_day)
	if int(h.star) == 0 or age <= 0 or age % 364 != 0:
		return
	var why := "三年到期，没有重新申请" if age >= STAR_VALID else star_missing(h, int(h.star))
	if why == "":
		s.news.append(_tag(h) + "%d 星年度复核通过。" % h.star)
		return
	if age >= STAR_VALID and has_job("star", h):
		return  # 正在重新评审，等结果
	s.news.append(_tag(h) + "被摘掉了 %d 星：%s。" % [h.star, why])
	_note(_tag(h) + "被摘掉 %d 星" % h.star)
	h.star = 0


# ---------- 企业协议 ----------

## 协议客户这一晚住几间：只住周一到周四
func corp_rooms(h: Dictionary, day: int) -> int:
	var n := 0
	if day % 7 < 4:
		for c in h.corp:
			if day < int(c.until):
				n += int(c.rooms)
	return n


func corp_price(h: Dictionary) -> float:
	var n := 0
	var t := 0.0
	for c in h.corp:
		n += int(c.rooms)
		t += int(c.rooms) * float(c.price)
	return t / n if n > 0 else 0.0


## 每周二可能有公司来谈协议价。评分太低没人来
func _maybe_corp(day: int) -> void:
	if s.over != "" or day % 7 != 1:
		return
	for h in mine():
		h.corp = h.corp.filter(func(c): return day < int(c.until))
	var r := _rng(day, 77)
	var roll := r.randf()
	var list: Array = mine().filter(func(h): return h.open and h.hist.size() >= 4 and rating_gap(h) >= -0.4 and int(h.leave) < 0)
	if list.is_empty() or roll > 0.10 + 0.04 * list.size() + 0.08 * econ(day) + 0.02 * list.map(func(h): return int(h.star)).max():
		return
	var h: Dictionary = list[r.randi() % list.size()]
	var used := 0
	for c in h.corp:
		used += int(c.rooms)
	var rooms := mini(maxi(1, int(round(int(h.rooms) * r.randf_range(0.10, 0.25)))), int(int(h.rooms) * 0.4) - used)
	if rooms <= 0:
		return
	var price := int(snappedf(fair_price(h) * r.randf_range(0.74, 0.90), 5.0))
	var weeks: int = [13, 26][r.randi() % 2]
	_push_event({
		"kind": "corp", "day": day, "t": 14.0 / 24.0, "hotel": int(h.id), "rooms": rooms, "price": price, "weeks": weeks,
		"who": CITIES[s.city].corps[r.randi() % CITIES[s.city].corps.size()], "title": _tag(h) + "有公司想签协议价",
		"text": "周一到周四每晚包 %d 间，每间 ¥%d（你的平日价 ¥%d），签 %d 周。不抽佣金，30 天后付款。" % [rooms, price, h.policy.weekday, weeks],
		"options": ["签下", "要求每间加 ¥20（可能谈崩）", "不签"],
	})


func _answer_corp(h: Dictionary, e: Dictionary, choice: int) -> void:
	if choice == 2:
		return
	var price := int(e.price)
	if choice == 1:
		if _rng(int(e.day), 79).randf() > 0.55:
			s.news.append("对方嫌贵，没有签。")
			return
		price += 20
	h.corp.append({"name": e.who, "rooms": int(e.rooms), "price": price, "until": int(s.day) + int(e.weeks) * 7})
	_note(_tag(h) + "和%s签协议：每晚 %d 间，每间 ¥%d，%d 周" % [e.who, e.rooms, price, e.weeks])
	s.news.append(_tag(h) + "协议签好了，每间 ¥%d。" % price)


# ---------- 替业主管理 ----------

## 每周三可能有业主找上门。要有名气：开了半年以上，评分过得去
func _maybe_managed(day: int) -> void:
	if s.over != "" or day % 7 != 2 or s.history.size() < 26:
		return
	var r := _rng(day, 78)
	var stars := 0.0
	var count := 0
	for h in mine():
		stars += rating_gap(h) + 3.8
		count += 1 if h.managed else 0
	if count >= MANAGED_MAX or stars < 3.4 or r.randf() > 0.04 + 0.03 * mine().size() + maxf(0.0, stars - 4.0) * 0.2:
		return
	var free: Array = city_lots(s.city).filter(func(l): return lot_user(int(l.id)).is_empty() and not l.get("bare", false))
	if free.is_empty():
		return
	var lot: Dictionary = free[r.randi() % free.size()]
	var base := snappedf(r.randf_range(0.03, 0.05), 0.005)
	var bonus := snappedf(r.randf_range(0.08, 0.15), 0.01)
	_push_event({
		"kind": "manage", "day": day, "t": 15.0 / 24.0, "lot": int(lot.id), "base": base, "bonus": bonus, "who": OWNERS[r.randi() % OWNERS.size()],
		"title": "有业主想请你管酒店", 
		"text": "%s，%d 间房。钱都由业主出，店长也由他付工资。你拿收入的 %.1f%%，加经营利润的 %d%%，签一年。" % [lot.area, lot.rooms, base * 100.0, int(round(bonus * 100.0))],
		"options": ["接下来", "要求收入再多拿 1%（可能谈崩）", "不接"],
	})


func _answer_managed(e: Dictionary, choice: int) -> void:
	if choice == 2:
		return
	var base := float(e.base)
	if choice == 1:
		if _rng(int(e.day), 79).randf() > 0.5:
			s.news.append("业主觉得太贵，找别人了。")
			return
		base += 0.01
	if not lot_user(int(e.lot)).is_empty():
		s.news.append("那栋楼已经有人用了。")
		return
	var lot: Dictionary = LOTS[e.lot]
	var h := _make_hotel(lot, "%s（代管）" % lot.area, true)
	h.managed = true
	h.cash = 100000 + 3000 * int(lot.rooms)
	h.neg_days = 0
	h.deal = {"base": base, "bonus": float(e.bonus), "until": int(s.day) + LEASE_DAYS, "who": e.who, "booked": 0.0}
	h.mgr = candidates()[0]
	h.kiosk = true  # 业主已经装好了
	h.policy.desk = need_staff("desk", h)
	h.policy.cleaners = min_cleaners(h) + int(int(h.rooms) / 16)
	h.tech = need_staff("tech", h)
	_sync_team(h)
	h.open = true
	_register(h)
	_note("开始替%s管理%s的酒店" % [e.who, lot.area])
	s.news.append("%s的店交给你管了，在“公司”里可以看。" % lot.area)


## 代管的店：每 30 天付一次管理费；业主没钱、一直亏、或者到期时，合同会结束
func _managed_day(h: Dictionary, day: int) -> void:
	if not h.managed:
		return
	if (day - int(h.opened) + 1) % 30 == 0:
		var pay := minf(float(h.fee_due), maxf(0.0, float(h.cash)))
		h.cash = int(round(float(h.cash) - pay))
		_flow(h, 10.2, -pay, "付管理费")
		_co_flow(10.2, pay, "%s管理费" % LOTS[h.lot].area)
		h.fee_due = float(h.fee_due) - pay
		h.deal.booked = float(h.deal.booked) - pay
	h.neg_days = int(h.neg_days) + 1 if int(h.cash) < 0 else 0
	var n: int = h.hist.size()
	var op := 0.0
	for i in mini(13, n):
		op += float(h.hist[-1 - i].op)
	if int(h.neg_days) >= 3 or (day % 91 == 90 and n >= 26 and op < 0.0):
		_end_managed(h, "业主亏了钱，收回了%s的店。" % LOTS[h.lot].area, -8.0)
	elif day >= int(h.deal.until):
		if op > 0.0 and rating_gap(h) >= -0.3:
			h.deal.until = day + LEASE_DAYS
			s.news.append("%s的业主很满意，又续了一年。" % LOTS[h.lot].area)
			s.credit = minf(100.0, float(s.credit) + 3.0)
		else:
			_end_managed(h, "%s的代管合同到期，业主没有续。" % LOTS[h.lot].area, 0.0)


## 主动不管了
func quit_managed(h := player()) -> bool:
	if not h.managed or mine().size() < 2:
		return false
	_end_managed(h, "你结束了%s的代管。" % LOTS[h.lot].area, -3.0)
	return true


func _end_managed(h: Dictionary, why: String, credit: float) -> void:
	var pay := minf(float(h.fee_due), maxf(0.0, float(h.cash)))
	s.co.cash = int(round(float(s.co.cash) + pay))
	s.credit = clampf(float(s.credit) + credit, 0.0, 100.0)
	_note(why)
	s.news.append(why)
	if mine().size() > 1:
		_remove_hotel(h)
		return
	s.over = "closed"
	s.over_text = "手上没有店了，你带着 ¥%s 离开。" % money(net_worth())
	s.final_worth = int(round(net_worth()))


# ---------- 每周结算 ----------

## 经营利润：不算利息和一次性支出，银行看的是这个
func week_operating(w: Dictionary) -> float:
	return float(w.revenue) - w.commission - w.wages - w.rent - w.supplies - w.utilities - w.maint - w.fixed - w.promo + w.fees


func week_profit(w: Dictionary) -> float:
	return week_operating(w) - w.other - w.interest


func _close_week() -> void:
	s.week_open = false
	var o := rival()
	var demand := 0.0
	for d in range(int(s.day) - 7, int(s.day)):
		for seg in SEGMENTS:
			demand += demand_mean(d, seg)
	var all := _blank_week()
	var lead := {}
	for h in mine():
		var w: Dictionary = h.wk
		var rec := _week_record(w, rating(h))
		rec.merge({
			"late": w.late, "walked": w.walked, "oversold": w.oversold, "noshow": w.noshow, "turned_away": w.turned_away,
			"fatigue": h.fatigue, "broken_days": h.broken_days, "demand": demand,
			"rival_price": _avg_price(o), "rival_rating": rating(o) if not o.is_empty() else 0.0,
			"rival_occ": float(o.wk.nights) / maxf(1.0, o.wk.capacity) if not o.is_empty() else 0.0,
		})
		h.broken_days = 0
		_fame_week(h)
		h.report = {"rec": rec, "week": w.duplicate(true)}
		h.hist.append(rec)
		if h.hist.size() > 26:
			h.hist.pop_front()
		if lead.is_empty():
			lead = rec
		if not h.managed:
			_add_week(all, w)
	_add_week(all, s.co.wk)
	var total := _week_record(all, rating(player()))
	total.merge({"cash": int(s.co.cash), "worth": net_worth(), "hotels": mine().size()})
	var prev: Dictionary = s.history[-1] if not s.history.is_empty() else {}
	s.history.append(total)
	s.last_report = {"rec": total, "prev": prev, "week": all}
	if s.over == "":
		_rival_turn(lead)
		for h in mine():
			_manager_week(h, h.hist[-1])
		if int(total.cash) < 15000 and (prev.is_empty() or int(prev.cash) >= 15000):
			_note("现金跌到 ¥%s，进入危险区" % money(total.cash))
	# 玩家在回合之间花的钱记到下一周
	for h in s.hotels + [s.co]:
		month_now(h)
		h.wk = _blank_week()
		h.seen = _blank_week()


# ---------- 每月结算 ----------

## 这家店（或公司）这个月到现在的账。周和月对不齐，所以把每周的账里还没记过的部分补进来；seen 是已经记过的
func month_now(x: Dictionary) -> Dictionary:
	for k in x.mo:
		if x.mo[k] is int or x.mo[k] is float:
			x.mo[k] += x.wk[k] - x.seen[k]
	for k in x.wk.complaints:
		x.mo.complaints[k] = int(x.mo.complaints.get(k, 0)) + int(x.wk.complaints[k]) - int(x.seen.complaints.get(k, 0))
	x.seen = x.wk.duplicate(true)
	return x.mo


## 自己所有的店加上公司，这个月到现在的利润
func company_month() -> float:
	var t := week_profit(month_now(s.co))
	for h in own():
		t += week_profit(month_now(h))
	return t


## 月报：每个月都留着，玩家可以翻看
func _close_month() -> void:
	var last := int(s.day) - 1
	var when := {"month": month_of(last), "year": last / 364 + 1}
	var demand := 0.0
	var days := 0
	for d in range(last, maxi(-1, last - 31), -1):
		if month_of(d) != when.month:
			break
		days += 1
		for seg in SEGMENTS:
			demand += demand_mean(d, seg)
	var o := rival()
	var theirs: Dictionary = month_now(o) if not o.is_empty() else _blank_week()
	var all := _blank_week()
	var by: Array = s.co.gone
	for h in mine():
		var m := month_now(h)
		var rec := _week_record(m, rating(h))
		rec.merge({"demand": demand / days, "rival_price": float(theirs.revenue) / maxf(1.0, theirs.nights), "rival_rating": rating(o) if not o.is_empty() else 0.0})
		h.books.append(when.merged({"rec": rec, "sum": m, "reasons": _explain(rec, h.books[-1].rec if not h.books.is_empty() else {}, m)}))
		if not h.managed:
			_add_week(all, m)
			by.append({"name": place(h), "profit": rec.profit})
	_add_week(all, month_now(s.co))
	s.co.books.append(when.merged({"rec": _week_record(all, rating(player())), "sum": all, "by": by}))
	s.co.gone = []
	for h in s.hotels + [s.co]:
		h.mo = _blank_week()


func _week_record(w: Dictionary, stars: float) -> Dictionary:
	return {
		"week": int(ceil(int(s.day) / 7.0)), "profit": week_profit(w), "op": week_operating(w), "revenue": w.revenue,
		"occ": float(w.nights) / maxf(1.0, w.capacity), "adr": float(w.revenue) / maxf(1.0, w.nights),
		"rating": stars, "score": float(w.score) / maxf(1.0, w.scored),
	}


## 把一家店的一周加进合计
static func _add_week(all: Dictionary, w: Dictionary) -> void:
	for k in all:
		if all[k] is int or all[k] is float:
			all[k] += w[k]


func _avg_price(h: Dictionary) -> float:
	if h.is_empty() or h.wk.days.is_empty():
		return 0.0
	var t := 0.0
	for d in h.wk.days:
		t += int(d.price)
	return t / h.wk.days.size()


## 这个月和上个月比，变化是怎么来的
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
	var names := {"late": "房间没按时打扫好", "water": "没有热水", "warm": "热水忽冷忽热", "price": "觉得价格偏贵", "old": "装修旧", "dirty": "打扫马虎", "rude": "服务态度差", "stairs": "没电梯", "hype": "和网上的照片差太多", "lure": "觉得被网上的照片骗了", "noise": "装修噪音", "queue": "前台排长队", "walk": "到店没房"}
	var best := ""
	for k in w.complaints:
		if best == "" or int(w.complaints[k]) > int(w.complaints[best]):
			best = k
	if best != "" and int(w.complaints[best]) >= 4:
		out.append("最多的抱怨：%s（%d 位客人）" % [names[best], w.complaints[best]])
	if int(w.walked) > 0:
		var parts: Array = []
		if int(w.oversold) > 0:
			parts.append("超售造成 %d 位" % w.oversold)
		if int(w.walked) > int(w.oversold):
			parts.append("房间没打扫出来造成 %d 位" % (int(w.walked) - int(w.oversold)))
		out.append("%d 位客人到店没房：%s" % [w.walked, "，".join(parts)])
	if int(w.turned_away) >= 20:
		out.append("满房后还有 %d 位客人想订，价格可能偏低" % w.turned_away)
	if int(w.noshow) >= 8:
		out.append("%d 位客人订了没来，这些房空了一晚" % w.noshow)
	if float(w.other) >= 4000.0:
		out.append("一次性支出 ¥%s（维修、赔偿、招聘等）" % money(w.other))
	return out


## 提前给玩家的信号，都来自看得见的迹象
func warnings() -> Array:
	var out: Array = []
	var runway := cash_low_point()
	if int(s.co.cash) < 0:
		out.append("现金为负，连续 3 天就破产")
	elif float(runway.cash) < 0.0:
		out.append("按上周的情况，大约 %d 天后现金会变负" % runway.days)
	if int(s.co.dscr_bad) > 0:
		out.append("偿债能力 %.2f，下个月再低于 1.2，银行就收回贷款" % s.co.dscr)
	var list := mine()
	if list.any(func(h): return unmanaged(h)) and chaos_text() != "":
		out.append(chaos_text())
	list.sort_custom(func(a, b): return int(a.id) == int(s.sel) and int(b.id) != int(s.sel))
	for h in list:
		if not h.open and open_blocker(h) == "":
			out.append(_tag(h) + "人手齐了，点右下角“开业”开始接待客人。没营业也要付租金" + ("和工资" if began(h) else ""))
		elif not h.open:
			var free := int(h.free_days) - int(s.day) + int(h.opened)
			out.append(_tag(h) + ("还没开业，免租期还剩 %d 天。" % free if free > 0 else "酒店没有营业，租金照付。") + ("" if int(h.id) == int(s.sel) else "还差：" + open_blocker(h)))  # 正在看的店，界面上有完整的开业要求
		if int(h.leave) >= 0:
			out.append(_tag(h) + "还有 %d 天要交楼" % (int(h.leave) - int(s.day) + 1) + ("，快去“公司”里再租一家" if mine().size() == 1 else ""))
		if h.managed and int(h.cash) < 20000:
			out.append(_tag(h) + "业主的钱快用完了，亏光了合同就没了")
		if float(h.fatigue) > 65.0:
			out.append(_tag(h) + "客房员工很疲劳（%d），再累下去会有人辞职" % int(h.fatigue))
		if float(h.mood) < MOOD_BAD:
			out.append(_tag(h) + "员工心情很差（%d），容易辞职和怠慢客人" % int(h.mood))
		if h.kiosk_broken and not has_job("kiosk", h):
			out.append(_tag(h) + "自助入住机坏了，去“经营”页修好或换新的")
		if h.open:
			for x in short_text(h):
				out.append(_tag(h) + x)
		for b in s.bonds:
			var pair: Array = people_of(h).filter(func(p): return int(b.kind) < 0 and (int(p.id) == int(b.a) or int(p.id) == int(b.b)))
			if pair.size() == 2:
				out.append(_tag(h) + "%s和%s有矛盾，心情每天都在往下掉。去“经营”页的员工名单里调走或辞退一个" % [pair[0].name, pair[1].name])
		if int(h.star) > 0:
			var days := int(h.star_day) + STAR_VALID - int(s.day)
			if star_missing(h, int(h.star)) != "":
				out.append(_tag(h) + "达不到 %d 星标准了（%s），年度复核时会被摘星" % [h.star, star_missing(h, int(h.star))])
			elif days <= 60 and not has_job("star", h):
				out.append(_tag(h) + "%d 星还有 %d 天到期，去“口碑”里重新申请" % [h.star, days])
		var warm := int(h.wk.complaints.get("warm", 0)) - int(h.wk.get("warm_fixed", 0))
		if warm > 0 and int(h.broken) == 0:
			out.append(_tag(h) + "有 %d 位客人说热水忽冷忽热，设备可能快坏了" % warm)
		if int(h.wk.late) >= 3:
			out.append(_tag(h) + "%d 间房没能在 14 点前打扫好：%s" % [h.wk.late, h.wk.late_why])
	return out


## 不管就会出大事的情况。跳到装修完成时，出现新的就停下来
func dangers() -> Array:
	var out: Array = []
	if int(s.co.cash) < 0:
		out.append("现金变负了，连续 3 天就破产")
	if int(s.co.dscr_bad) > 0:
		out.append("还贷能力不够，下个月再不达标，银行就收回贷款")
	for h in mine():
		if not h.open and not h.bare:
			out.append("%s店没在营业" % place(h))
		if int(h.leave) >= 0:
			out.append("%s店要搬走" % place(h))
		if h.managed and int(h.cash) < 20000:
			out.append("%s店业主的钱快用完了" % place(h))
	return out


## 按上周的经营水平往后推 35 天，找现金最低点
func cash_low_point() -> Dictionary:
	var cash := float(s.co.cash)
	var low := {"cash": cash, "days": 0}
	var books: Array = []
	for h in own():
		var inflow := 0.5 * int(h.rooms) * int(h.policy.weekday) * 0.67
		if not h.hist.is_empty():
			var rec: Dictionary = h.hist[-1]
			inflow = (float(rec.revenue) * (1.0 - OTA_FEE[h.policy.ota] - CREDIT_SHARE * 0.45) - float(rec.occ) * int(h.rooms) * 7 * SUPPLY_NIGHT) / 7.0
		books.append({"h": h, "in": inflow, "wages": float(h.wages_due), "util": float(h.util_due)})
	var paid := 0
	for i in 35:
		var day := int(s.day) + i
		for b in books:
			var h: Dictionary = b.h
			var age := day - int(h.opened) + 1
			cash += float(b["in"])
			b.wages += wages_week(h) / 7.0
			b.util += (UTIL_ROOM_WEEK * int(h.rooms) + MAINT_COST[upkeep(h)] * int(h.rooms) + fixed_week(h) + fac_week(h) + (LIFT_WEEK if h.lift else 0) + (rent_week(h) if h.owned else 0.0) + MEMBER_WEEK[h.policy.member] * int(h.rooms)) / 7.0
			for x in h.receivables:
				if int(x[0]) == day:
					cash += float(x[1])
			if age % 14 == 0:
				cash -= b.wages
				b.wages = 0.0
			if age % 7 == 0:
				cash -= b.util
				b.util = 0.0
			if age % 30 == 0 and age >= int(h.free_days) and not h.owned:
				b.prepaid = int(b.get("prepaid", h.prepaid)) - 1
				if b.prepaid < 0:
					cash -= float(h.rent)
		if (day - int(s.co.founded) + 1) % 30 == 0:
			cash -= loans_due(paid)
			paid += 1
		for x in s.co.receivables:
			if int(x[0]) == day:
				cash += float(x[1])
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
			if not rival().is_empty():
				_note("新对手开业：%s（%s）" % [rival().name, LOTS[rival().lot].area])
		return
	var target: Dictionary = mine()[0]
	s.rival_lag.append({"wd": int(target.policy.weekday), "we": int(target.policy.weekend), "rating": rec.rating})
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
