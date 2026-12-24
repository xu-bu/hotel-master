# 图片提示词记录

记录每张图用的模型、设置和提示词，以后可以用同样的设置重新生成，或者照着生成风格一致的新图。

- 模型：Krea 2 Turbo（2026 年 6 月发布，12B，用 mflux 跑，8 位量化）
- 尺寸：1024 × 768（平板横屏）
- 随游戏发布的图放在 `assets/photos/`，这个文件夹（`art/`）只放草稿和对比图，有 `.gdignore`，不会进安装包
- 完整流程见技能 `.claude/skills/hotel-photo/SKILL.md`

## 生图前的规范步骤（每次必做）

用户给的描述不直接拿去生图，先按下面的规则整理成提示词：

1. **图里永远不要有名字或任何文字。** 酒店名、门牌号、店名只用来命名文件夹，不写进提示词。
2. **会出现文字的地方，写成空白的。** 招牌写成 `a blank, plain wooden signboard with an empty surface`。不要只写 "no text"，提到文字反而容易画出文字。
3. **需要名字时，由游戏用真正的字体叠加到空白招牌上。**
4. **照片跟着装修风格走。** 同一种风格的店共用一套，每套有新、旧各两张。提示词全部在 `art/style_photos.py`。环境只写 `in a Chinese city`，不写具体城市。
5. **把整理后的提示词给用户看过，再生成。**
6. **生成后检查图片。** 如果还有文字或乱码，换种子重新生成。

---

## 梧桐里 7 号（最低配酒店）

- 设定：老城区，2 层，10 间房，没有电梯。

### 外观 `wutongli7/exterior.png`

- 种子：1
- 提示词：

```
A narrow, old two-story brick building converted into a tiny budget guesthouse, on a quiet old-town street in a Chinese city lined with large plane trees. Small worn sign above the entrance reading "梧桐里7号". Weathered facade with patched plaster, old window frames, air conditioner units on the wall, tangled overhead wires, a few bicycles and potted plants by the door. Only two floors, no elevator. Overcast daylight, dappled shade from plane tree leaves. Street photography, shot on 35mm, realistic, high detail, neutral color grading.
```

### 外观（空白招牌）`assets/photos/wutongli7/exterior_blank.png`

- 种子：1
- 提示词：同上，只把招牌那句换成 `A small, worn, blank plain wooden signboard with an empty surface above the entrance.`
- 招牌四角坐标（左上、右上、右下、左下）：(418,325) (507,355) (485,420) (397,397)
- 叠字效果演示：`wutongli7/exterior_overlay_demo.png`，由 `sign_overlay_demo.py` 生成

### 房间内饰 `assets/photos/wutongli7/room.png`

- 种子：1
- 提示词：

```
Interior of a tiny, cheap guesthouse room in an old Chinese building, about 12 square meters. A double bed with plain white sheets, an old wooden nightstand and a small wardrobe, a small wall-mounted air conditioner, a cheap TV on a narrow desk, tiled floor, slightly yellowed walls. Clean but dated and worn. A small window showing plane tree branches outside. Natural daylight, soft shadows. Real estate photography, shot on 35mm, realistic, high detail, neutral color grading.
```

---

## 设计师风格 `assets/photos/designer/`

- 提示词：`python3 art/style_photos.py show designer`，种子都是 1
- 新、旧外观都用 `art/clean_text.py` 抹掉了邻居店招上的假字
- `exterior_old.png` 的提示词是定稿前的版本，说了“八年没重新刷漆”，和脚本里现在的写法接近但不完全一样
- `room_old.png`：家具取强度 0.5、种子 1 的新生成图（提示词只写家具旧），墙面取更早一版（强度 0.4）叠五成的结果，都用 `art/fade.py` 处理过。用户认可的旧法，其他风格照这个做
- 招牌四角：新 (329,250) (684,250) (684,411) (328,411)；旧 (328,249) (683,249) (683,411) (328,411)

---

## 其他十二种风格 `assets/photos/<风格>/`

- 提示词都在 `art/style_photos.py`，种子都是 1，模型和尺寸同上。
- 老化图从新图改出来，强度：外观 0.4，房间 0.5；房间再用 `art/fade.py` 叠淡墙面。
- 廉价和简装沿用“新图提示词后面加上怎么旧”的写法。中档以上这样写看不出旧，因为“高级、抛光”这些词压过了它，所以改成把旧写在最前面、去掉奢华的词（`WORN_OUT`、`OLD_VIEW`、`OLD_ROOM`）。外观试过强度 0.3 和“十五年没装修”，太破，没有用。

- 北欧简约后来从简装改到中档（2026-12-23），照片没有重做，提示词还是按简装写的，所以比另外两种中档朴素一点。

| 风格 | 新招牌四角 | 旧招牌四角 | 手工改过的地方 |
|---|---|---|---|
| 招待所 `hostel` | (291,146) (731,146) (731,285) (291,285) | (291,146) (731,147) (731,284) (291,284) | 抹掉门上和墙上的纸条、旧招牌上像字的污渍。旧房间左上角用新图的 |
| 清新简约 `clean` | (292,194) (735,194) (735,333) (292,333) | (292,194) (734,194) (734,333) (292,333) | 抹掉旧招牌上像字的污渍 |
| 北欧简约 `nordic` | (299,243) (723,243) (723,389) (299,389) | (299,244) (723,244) (723,388) (299,388) | 没有改动 |
| 工业风 `loft` | (336,305) (683,305) (683,399) (336,399) | (336,306) (683,306) (683,399) (336,399) | 旧房间的床头用旧图的 |
| 现代商务 `business` | (301,221) (723,221) (723,369) (301,369) | (301,221) (723,221) (723,368) (301,368) | 抹掉门上贴纸、玻璃倒影里的假字、旧招牌上像字的污渍 |
| 日式原木 `wood` | (349,189) (671,189) (671,298) (349,298) | (350,190) (672,190) (670,297) (350,297) | 抹掉窗里像字的发光符号、邻居墙上的纸；旧外观去掉楼上多出来的两个灯笼 |
| 轻奢 `luxe` | (324,313) (698,313) (698,399) (324,399) | (325,313) (697,313) (697,398) (325,398) | 旧房间的挂画用新图的 |
| 新中式 `chinese` | (310,175) (716,175) (715,301) (311,301) | (310,176) (716,176) (714,303) (312,303) | 抹掉靠垫上的假字；旧房间的床头用新图的 |
| 现代顶奢 `grand` | (360,124) (664,124) (664,247) (359,247) | (360,124) (665,124) (665,247) (360,247) | 抹掉玻璃门和挂画上的假字；旧外观的雕塑、旧房间的挂画用新图的，压暗一点 |
| 东方典藏 `heritage` | (356,139) (670,139) (665,246) (361,246) | (356,140) (671,140) (667,245) (360,245) | 旧招牌画得开裂了，板面换成新图的再褪色；抹掉墙上铜牌的假字；旧房间的一只花瓶用新图的 |
| 临水度假 `lakeside` | (347,243) (676,243) (676,388) (347,388) | (347,246) (676,246) (676,387) (347,387) | 旧房间的挂画用新图的 |
| 江南园林 `garden` | (350,247) (673,247) (673,367) (349,367) | (350,247) (673,247) (673,368) (349,368) | 旧房间的挂画用新图的 |

---

## 酒店设施 `assets/photos/<风格>/<设施>_basic.png`、`<设施>_luxe.png`

- 五种设施：健身房 `gym`、洗衣房 `laundry`、泳池 `pool`、自助早餐 `breakfast`、行政酒廊 `lounge`。`basic` 是简装，`luxe` 是奢华。
- 提示词：`python3 art/style_photos.py showfac [风格]`；生成：`python3 art/style_photos.py fac <风格>`。种子都是 1，模型和尺寸同上。
- **照着这种风格自己的照片生成**（用户要求，2026-12-23）：把房间照片当参考图，和酒店看得出是同一家。强度 0.25 会留下窗户和灯的位置，用在小房间；0.15 只留颜色和材质，用在大空间。北欧简约的健身房、洗衣房和清新简约的大堂用 0.25 会把客房的床和旧家具也画进来，改成 0.15。
- 室外泳池不能照着外观改（泳池会画到屋顶上），所以把外观糊成色块当参考，墙面写进提示词。日式原木的提示词去掉了玻璃门（会被画成泳池的一面墙），种子用 2。
- 例外：清新简约的 `gym_basic`、`gym_luxe`、`laundry_basic`、`laundry_luxe` 是改方法之前纯文字生成的，用户说继续用。
- 共 100 张：简装、中档、高档的 8 种风格各 10 张；顶奢和度假村的 4 种只做奢华，各 5 张。招待所不能装设施，不做。
- 手工改过：新中式 `gym_luxe` 抹掉画上的假字，清新简约 `gym_basic` 抹掉跑步机上的假字（`art/clean_text.py --ink`）。其他器材上还有很小的假商标，没有动。

## 大堂和前台 `assets/photos/<风格>/lobby.png`

- 每种风格一张，共 13 张，破旧店另有一张 `assets/photos/wutongli7/lobby.png`。破旧和廉价（招待所）的叫“前台”，简装以上叫“大堂”。
- 提示词：`python3 art/style_photos.py showlobby [风格]`；生成：`python3 art/style_photos.py lobby <风格>`，方法和种子同上。
- **老化的大堂** `lobby_old.png`：12 种风格各一张（2026-12-24）。前台（破旧、廉价）不做，用户定的，旧了还用原来那张。
  - 提示词：`python3 art/style_photos.py showoldlobby [风格]`；生成：`python3 art/style_photos.py oldlobby <风格>`，从新大堂改出来，强度 0.3，得到 `lobby_old_raw.png`。
  - 再用 `art/fade.py --old 新图 raw图 lobby_old.png [框]` 加发黄和污渍。`--old` 是不叠新图，不然灯、吊顶和石材太新；`wall:` 框给石材和白墙加水痕，`ceil:` 框给吊顶加淡水印。
  - 重画过 6 种：清新简约、现代商务的提示词去掉“水印”和“破损”，改成“均匀发黄、完整”，不然墙皮会大片脱落。北欧简约、设计师、现代顶奢、临水度假再把强度调到 0.4（`OLD_LOBBY_CLOSER`），不然会换掉背景墙和前台。种子都是 1。
  - 现代商务的右边墙上冒出一块带假字的圆牌，用旁边的木纹盖掉了；重画时要再检查。
  - 每种用的框（坐标按 1024×768）：
    - 轻奢 `wall:188,180,292,455 wall:498,178,980,400 wall:415,398,935,505 ceil:0,0,935,215`
    - 新中式 `wall:255,150,395,395 ceil:0,0,818,130`；日式原木 `wall:395,50,550,340 ceil:100,0,740,75`；江南园林 `wall:862,60,1024,480 wall:0,0,145,480`
    - 现代商务 `ceil:0,0,790,235 wall:140,150,290,440 wall:375,300,670,450`；现代顶奢 `ceil:0,0,820,185 wall:590,10,875,430`
    - 清新简约、工业风、北欧简约、东方典藏、临水度假不加框。大面积白墙加 `wall:` 会像泼了咖啡。
    - 设计师不用 `--old`，和新图叠一半，墙皮才不会太破：`155,205,345,450 370,235,560,470 new:640,0,1024,400`
  - 分寸（用户看过轻奢那张定的）：吊顶有几处淡水渍和一点掉皮，灯具发黑发黄，石材发黄有水痕，沙发褪色磨秃。提示词里写“几大片水渍”会画成漏水的废楼，要写 very faint、small。
- 手工改过：新中式抹掉画上的假字，江南园林抹掉挂轴上的假字。
