"""装修风格的照片：每种风格有外观、房间，各有新装修和老化后两张。
看提示词：python3 art/style_photos.py show [风格]
只生成新图：python3 art/style_photos.py new 风格 [种子]
生成老化图：python3 art/style_photos.py old 风格 [种子]    先检查新图，老化图是从新图改出来的
看设施的提示词：python3 art/style_photos.py showfac [风格]
生成设施的图：python3 art/style_photos.py fac 风格 [种子]    五种设施，简装和奢华各一张；顶奢和度假村只有奢华的，招待所不出图
看大堂的提示词：python3 art/style_photos.py showlobby [风格]
生成大堂的图：python3 art/style_photos.py lobby 风格 [种子]    破旧店的前台，风格写 wutongli7
看、生成老化的大堂：python3 art/style_photos.py showoldlobby / oldlobby 风格 [种子]    前台不做老化图
设施和大堂都拿这种风格的房间或外观照片当参考图，要先有那两张
已有的图会跳过。旧房间先存成 room_old_raw.png，再用 art/fade.py 和新图叠成 room_old.png。
"""
import pathlib
import re
import struct
import subprocess
import sys
import tempfile

HERE = pathlib.Path(__file__).parent
END = "shot on 35mm, realistic, high detail, neutral color grading."
STREET = "on a street in a Chinese city"
# 只拍门口和下面两层，2 层的小楼和 8 层的高楼都能用
VIEW = "Straight-on street-level view of the entrance and the lowest two floors of a hotel {place}. The hotel facade fills the entire frame from edge to edge and continues above it. {front} Centered above the entrance, a large blank plain {board} sign board with an empty surface, facing the camera. Soft overcast daylight. Architectural photography, " + END
ROOM = "Interior of a hotel guest room in a Chinese building. {room} Real estate photography, " + END

# 风格: (位置, 门面, 招牌, 房间)
STYLES = {
    "hostel": (STREET, "Plain cream-painted plaster walls, aluminium-framed windows, a simple aluminium and glass door, a concrete step, one potted plant. A very cheap old-fashioned guesthouse, freshly redone and tidy.", "white painted", "Very small and very cheap old-fashioned guesthouse room, freshly redone and clean: plain white walls with a pale green painted lower half, two single beds on simple wooden frames with plain white sheets, a small wooden nightstand, a thermos flask, a simple wooden chair, old-style patterned floor tiles, a plain ceiling light. Daylight."),
    "clean": (STREET, "Smooth freshly painted white walls, simple white-framed windows, a plain glass door, two green potted plants. Inexpensive but fresh.", "white painted", "Small and inexpensive but fresh: white walls, light simple furniture, a double bed with white sheets, pale curtains, one green plant, laminate floor. Bright daylight."),
    "nordic": (STREET, "Light grey plaster walls, a pale wood door frame, black slim window frames, a small wooden bench and a planter by the door. Inexpensive and neat.", "pale wood", "Small and inexpensive: light wood and white furniture, a double bed with soft grey textiles, a simple pendant lamp, pale wood floor. Bright soft daylight."),
    "loft": (STREET, "Exposed red brick and raw concrete, black steel grid windows, a black metal door, simple black wall lamps. Inexpensive industrial look.", "dark metal", "Small and inexpensive industrial style: bare concrete-look walls, black metal pipe shelves, a double bed on a black metal frame, simple hanging bulbs, dark wood floor. Daylight from a grid window."),
    "business": (STREET, "Grey stone surround, large clean windows, automatic glass doors, a tidy canopy with recessed lights.", "brushed metal", "Modern midscale business room: a proper desk with an office chair, a large bed with a padded headboard, grey patterned carpet, dark wood veneer panels, layered lighting, a wall-mounted television."),
    "wood": (STREET, "Vertical natural oak slats across the front, a sliding wood and glass door, plain warm paper lanterns, a small bed of gravel and moss.", "oak", "Calm Japanese-inspired midscale room: natural oak panels, a low platform bed with linen textiles, paper-style lamps, a small low table, warm soft light."),
    "luxe": (STREET, "Pale marble surround with thin brass trim, tall windows, warm uplights, a polished glass and brass door.", "dark, brass-edged", "Upscale room: marble wall behind a large bed with a velvet headboard, brass trim, a large mirror, designer lamps, thick carpet, indirect warm light."),
    "chinese": (STREET, "Dark wood lattice screens over pale stone, a pair of dark lattice doors, a stone step, two bamboo planters.", "dark lacquered wood", "Upscale contemporary Chinese style: dark wood lattice screens, an ink-wash mountain landscape painting, a large bed with fine fabrics, brass details, a tea table, indirect light."),
    "designer": (STREET, "A bold one-of-a-kind facade by an architect: sculptural curved white plaster arches, one deep terracotta-coloured wall, an oversized round window, a tall narrow arched door.", "matte white", "Upscale designer boutique room, one of a kind: curved plaster walls, a sculptural bed platform, one bold terracotta-coloured wall, an iconic sculptural armchair, a large abstract artwork, unusual handmade lamps, terrazzo floor."),
    "grand": ("on a wide avenue in a Chinese city", "A tall grand entrance of dark polished stone with a deep canopy, double-height glass, an abstract bronze sculpture beside the door, elegant lighting.", "polished stone", "Very large ultra-luxury room: book-matched marble, fine art, custom furniture, a very large bed, a separate sitting area, floor-to-ceiling windows with a city view, flawless finishes."),
    "heritage": (STREET, "A magnificent carved dark timber gate with bronze fittings, grey brick walls, a pair of stone lions, wide stone steps, warm silk lanterns without any marks.", "red lacquered wood", "Very large ultra-luxury classical Chinese room: precious dark carved wood, silk wall panels, antique-style furniture and blue-and-white ceramics, a canopy bed, soft indirect light."),
    "lakeside": ("beside a calm lake in a Chinese city", "An open pale timber entrance pavilion with a wide roof, a reflecting pool, stone path and willows.", "natural wood", "Very spacious resort room: pale wood and linen, a large bed facing a wide terrace over a calm lake, a daybed, full-height sliding doors open to the water, soft morning light."),
    "garden": ("beside a pond in a Chinese city", "A long white garden wall with dark roof tiles and a round moon gate as the entrance, bamboo, scholar rocks, a stone path.", "dark wood", "Very spacious resort room in a classical Jiangnan garden: white walls and dark timber, a large bed, full-height doors open to a small courtyard with bamboo, rocks and a pond, soft daylight."),
}
# 分寸：干净、还在好好经营，但一眼看得出旧。不能比“破旧”档（梧桐里 7 号）还破，也不能轻到和新图分不出来。
# 不写裂缝、破损，也不写“没有裂缝”：提到就会画出来
OLD_OUT = "The same place after about eight years without repainting, still open, swept and looked after, but clearly dated: wall surfaces have turned uneven and greyish, distinct grey rain streaks run down below every window sill and ledge, colours are sun-faded and paler, wood and metal have gone dull, scuffs along the base of the wall. The {board} sign board is faded and stained, still blank."
OLD_IN = "The furniture is old and heavily used after ten years of daily guests, while the room is clean and tidy: {worn}. The bed linen is thin, creased and off-white. Walls a little yellowed."
# 每种风格里旧得最明显的家具
WORN = {
    "hostel": "the wooden bed frames and nightstand have worn varnish, pale scratches and chipped corners, the chair seat is rubbed bare, the green paint on the lower walls is dull and scuffed, the floor tiles are worn dull along the path between the beds",
    "clean": "the white desk and cabinet have yellowed, with chipped corners and dark worn edges, the chair seat is rubbed and stained, the curtains are faded and limp, the laminate floor is scratched and dull beside the bed",
    "nordic": "the wooden table top has pale scratches and water rings, the white chair seats are yellowed and scuffed, the nightstand corners are chipped, the grey blanket is pilled, matted and faded, the wooden floor is scratched and dull",
    "loft": "the black paint on the pipes and bed frame is rubbed off to bare metal in places, the wooden shelves are scratched and stained with water rings, the mattress edge sags, the wooden floor is scuffed and dull beside the bed",
    "business": "the office chair fabric is pilled and flattened, the desk edge veneer is chipped with pale scratches and water rings, the padded headboard is rubbed shiny and greyish in the middle, the carpet is flattened and faded along the walking path, the lampshades are yellowed",
    "wood": "the oak has darkened unevenly with grey hand marks, the low table has water rings and pale scratches, the paper lampshades are yellowed, the linen cushions are flattened and faded, the bed platform edge is scuffed",
    "luxe": "the velvet headboard is crushed and faded with shiny rubbed patches, the brass trim is tarnished and spotted, the carpet is flattened along the walking path, the armchair seat sags, the lampshades are yellowed, the mirror edge has dark spots",
    "chinese": "the dark lacquer is rubbed pale on the chair arms and table edges, the tea table has water rings and scratches, the brass details are tarnished, the seat cushions are flattened and faded, the lampshades are yellowed",
    "designer": "the armchair fabric is pilled, matted and grey-brown on the seat and armrests with a sagging caved-in seat cushion, the black side table has chipped corners and pale scratches and water rings on its top, the lamp base is chipped, the lampshades are yellowed and slightly crooked, the round cushion is flattened and faded, the edge of the bed platform is scuffed and worn grey",
    "grand": "the sofa upholstery is pilled and sagging with greyish seats, the marble has lost its shine and looks dull, the metal trim is tarnished, the carpet is flattened along the walking path, the table edges are chipped, the curtains are faded",
    "heritage": "the dark lacquer is rubbed pale on the chair arms and table edges, the silk wall panels are faded and yellowed, the canopy fabric is limp and faded, the seat cushions are flattened, the bronze fittings are tarnished, the carpet is worn along the walking path",
    "lakeside": "the pale wood has turned grey and blotchy near the terrace doors, the daybed cushions are flattened, faded and stained, the linen curtains are limp and yellowed, the table has water rings, the floor boards are scratched and dull",
    "garden": "the dark wood is sun-bleached near the doors with rubbed pale edges, the seat cushions are flattened and faded, the tea table has water rings and scratches, the lampshades are yellowed, the floor is scuffed and dull",
}
# 中档以上：新图的提示词里全是“高级、抛光、精致”，老化写在后面压不过它们，画出来和新的一样。
# 所以这几种把旧写在最前面，去掉奢华的词，外墙也逐个写怎么旧。
WORN_OUT = {
    "business": "the grey stone is marked with long dark rain streaks and whitish mineral stains, the brushed metal sign board and canopy have gone dull and blotchy with water marks, the window frames are chalky and faded",
    "wood": "the oak slats have weathered to an uneven silver grey with dark water stains near the bottom, the paper lanterns are yellowed and stained, the concrete base has dark damp marks, the wooden sign board is greyed and blotchy",
    "luxe": "the pale marble is yellowed with long brown and grey rain streaks, the brass trim has turned dark brown with dull green spots, the dark sign board is faded to a chalky uneven grey",
    "chinese": "the dark lacquer on the wood is faded, chalky and rubbed pale along the lower edges of the doors, the pale stone has long dark rain streaks, the bamboo is thin and yellowing, the sign board is faded to a chalky uneven grey",
    "grand": "the dark polished stone has gone dull with whitish mineral streaks, the pale upper walls have long dark rain streaks below every window sill, the bronze sculpture has green stains, the sign board is faded to a chalky uneven grey",
    "heritage": "the red sign board is faded to a dull brownish pink, the timber gate is dry and bleached with its lacquer rubbed pale, the bronze fittings are dull green, the grey bricks have white salt stains, moss grows on the roof tiles, the lanterns are yellowed",
    "lakeside": "the timber pavilion has weathered to an uneven silver grey with dark water stains, the upper walls have long dark rain streaks below every window sill, the stone edge of the pool has a green algae line, the wooden sign board is greyed and blotchy",
    "garden": "the white walls have grey-black damp stains along the bottom and long dark rain streaks below every window and roof edge, moss grows on the roof tiles, the dark wood is faded and dry, the sign board is faded to a chalky uneven grey",
}
FANCY = ["Upscale ", "Modern midscale ", "midscale ", "ultra-luxury ", "precious ", "fine ", "elegant ", "polished ", "magnificent ", ", flawless finishes", "thick ", "grand ", "designer ", "warm uplights, "]
OLD_VIEW = "Documentary photo of an old hotel in a Chinese city that has not been renovated for eight years, still open, lit and well kept, but visibly weathered: {worn}. " + VIEW.replace("Architectural photography", "Documentary photography")
OLD_ROOM = "Documentary photo of a tired, heavily used old hotel guest room in a Chinese building, ten years without refurbishment, clean and tidy but visibly worn: {worn}. The bed linen is thin, creased and off-white. Walls a little yellowed. {room} Documentary photography, " + END


def plain(text):
    for w in FANCY:
        text = text.replace(w, "")
    return text


OLD_LOBBY_CLOSER = ["grand", "lakeside", "nordic", "designer"]  # 0.3 会换掉顶奢的背景墙和度假村的石头前台，北欧和设计师会墙皮脱落；这几种用 0.4，旧的程度靠 fade.py 补
AGE_STRENGTH = {"exterior_old": "0.4", "room_old": "0.5", "lobby_old": "0.3"}  # 越大越像新图；房间 0.4 会换掉挂画和灯


def prompts(key):
    place, front, board, room = STYLES[key]
    if key in WORN_OUT:
        return {
            "exterior": VIEW.format(place=place, front=front, board=board),
            "room": ROOM.format(room=room),
            "exterior_old": OLD_VIEW.format(worn=WORN_OUT[key], place=place, front=plain(front), board=plain(board + " ").strip()),
            "room_old": OLD_ROOM.format(worn=WORN[key], room=plain(room)),
        }
    new_out = VIEW.format(place=place, front=front, board=board)
    new_in = ROOM.format(room=room)
    return {
        "exterior": new_out,
        "room": new_in,
        "exterior_old": new_out.replace(" Centered above", " " + OLD_OUT.format(board=board) + " Centered above").replace("freshly painted ", "").replace("Inexpensive but fresh.", "Inexpensive.").replace(", freshly redone and tidy", ""),
        "room_old": new_in.replace(" Real estate", " " + OLD_IN.format(worn=WORN[key]) + " Real estate").replace("inexpensive but fresh", "inexpensive").replace(", freshly redone and clean", ""),
    }


# 设施：每种风格用自己的墙面、地面和颜色，简装小而便宜，奢华大而讲究
FAC_LOOK = {
    "clean": "white walls, light simple furniture, pale floor, a few green plants",
    "nordic": "light wood, white surfaces, soft grey textiles, simple pendant lamps",
    "loft": "exposed red brick, raw concrete, black steel frames, simple hanging bulbs",
    "business": "grey stone, dark wood veneer, grey carpet or tiles, layered lighting",
    "wood": "natural oak slats, linen, paper-style lamps, calm warm light",
    "luxe": "pale marble, thin brass trim, velvet, designer lamps, indirect warm light",
    "chinese": "dark wood lattice screens, pale stone, brass details, an ink-wash mountain landscape, indirect light",
    "designer": "curved white plaster arches, one bold terracotta-coloured wall, terrazzo floor, sculptural lamps",
    "grand": "book-matched dark marble, bronze, very high ceilings, fine art, flawless finishes",
    "heritage": "carved dark timber, silk wall panels, grey brick, blue-and-white ceramics, warm silk lanterns",
    "lakeside": "pale timber, linen, natural stone, full-height glass with a view of a calm lake",
    "garden": "white walls, dark timber, round moon gate, a view of bamboo, scholar rocks and a pond",
}
FAC = {
    "gym_basic": "A small, simple and inexpensive hotel gym: two treadmills, one exercise bike, a short rack of dumbbells, a mirror wall, black rubber floor mats.",
    "gym_luxe": "A large and expensive hotel gym: a row of high-end treadmills, cable machines, a full free-weight area, a stretching zone with mats, tall mirrors, plenty of space.",
    "laundry_basic": "A tiny, simple self-service guest laundry room in a hotel: one white front-loading washing machine, a small counter, one laundry basket.",
    "laundry_luxe": "A spacious and expensive guest laundry lounge in a hotel: three large steel front-loading washers and dryers in a row, a folding counter, an ironing table, comfortable seats.",
    "pool_basic": "A small, simple outdoor swimming pool of an inexpensive hotel in summer: a plain rectangular pool with blue tiles, a narrow paved deck, a few plain loungers and umbrellas, one tall lifeguard chair.",
    "pool_luxe": "A large and expensive indoor heated swimming pool of a hotel: long still pool, underwater lights, a row of cushioned loungers with folded towels, high ceiling, tall windows.",
    "breakfast_basic": "A small, simple hotel breakfast room: one short buffet counter with steamed buns, porridge, boiled eggs, fruit and a coffee machine, a few small tables and chairs.",
    "breakfast_luxe": "A large and expensive hotel breakfast restaurant: a long buffet island with an open cooking station, fresh fruit, pastries, cold and hot dishes, elegant tables set with white tableware.",
    "lounge_basic": "A small, simple hotel executive lounge: several armchairs with side tables, a counter with a coffee machine, cups and small cakes, quiet and tidy.",
    "lounge_luxe": "A large and expensive hotel executive lounge: deep sofas and armchairs, a bar with bottles without labels and glasses, tiered trays of canapes, a private check-in desk, soft evening light.",
}
# 大堂：每种风格一张，越贵越大。破旧和廉价的店没有大堂，只有一个前台；破旧的键是 wutongli7
LOBBY = {
    "wutongli7": "The very shabby front desk of a rundown cheap guesthouse: a small old chipped wooden counter just inside the door, an old computer monitor and a telephone on it, a row of keys on hooks behind it, one worn plastic chair, yellowed walls with peeling paint, cracked old floor tiles, a bare fluorescent tube, thermos flasks in the corner. Cramped and dim, worn out but still in use.",
    "hostel": "The tiny front desk area of a very cheap old-fashioned guesthouse: a small simple wooden counter with a telephone, keys on hooks behind it, two plain wooden chairs, a thermos flask, white walls with a pale green painted lower half, old-style patterned floor tiles, a plain ceiling light.",
    "clean": "The small lobby of a newly renovated simple hotel, freshly painted and spotless: facing a long chest-high smooth white reception counter in the middle of the picture, with a computer monitor and a small brass bell on it and a plain white wall behind it, two light wood armchairs and a small table in front, clean bare white walls, a few green plants, pale new floor, bright daylight from a window on the left covered by a white sheer curtain.",
    "loft": "The small lobby of an inexpensive industrial-style hotel: a reception counter of raw concrete and black steel, an old brown leather sofa, exposed red brick, black pipe shelves, simple hanging bulbs.",
    "nordic": "The lobby of a midscale hotel: a pale wood reception counter, a soft grey sofa and two light wood armchairs on a plain rug, white walls, simple pendant lamps, soft daylight.",
    "business": "The lobby of a midscale business hotel: a long reception counter in dark wood veneer and grey stone, a seating group with grey armchairs, a stone tile floor, layered lighting, large clean windows.",
    "wood": "The lobby of a calm Japanese-inspired midscale hotel: a low reception counter of natural oak slats, two linen armchairs with a small oak table, paper-style lamps, a small planter with moss, warm soft light.",
    "luxe": "The spacious lobby of an upscale hotel: a marble reception desk with thin brass trim, velvet sofas and armchairs, a large designer chandelier, a big mirror, pale marble floor, indirect warm light.",
    "chinese": "The spacious lobby of an upscale contemporary Chinese hotel: a dark wood reception desk in front of a large ink-wash mountain landscape, dark wood lattice screens, a tea table with armchairs, pale stone floor, brass details, indirect light.",
    "designer": "The spacious lobby of an upscale designer boutique hotel: a sculptural curved white plaster reception desk, one bold terracotta-coloured wall, iconic sculptural armchairs, a large abstract artwork, terrazzo floor, unusual handmade lamps.",
    "grand": "The vast double-height lobby of an ultra-luxury hotel: book-matched dark marble walls, a long polished stone reception desk, a huge chandelier, an abstract bronze sculpture, large flower arrangement, deep sofas, flawless finishes.",
    "heritage": "The vast lobby of an ultra-luxury classical Chinese hotel: carved dark timber columns and ceiling, a carved wooden reception desk, silk wall panels, antique-style armchairs, large blue-and-white ceramic vases, warm silk lanterns without any marks.",
    "lakeside": "The wide open lobby pavilion of a lakeside resort: a pale timber roof, a natural stone reception desk, linen sofas, full-height glass open to a calm lake, soft morning light.",
    "garden": "The wide lobby of a resort in a classical Jiangnan garden: white walls and dark timber, a dark wood reception desk, armchairs around a tea table, a round moon gate opening to a courtyard with bamboo, scholar rocks and a pond.",
}
LOBBY_ROOM = "{what} In a Chinese building. No signs, no writing, nobody there. Interior and real estate photography, " + END
# 大堂用旧以后，每种风格里旧得最明显的东西。前台（破旧和廉价的店）不做老化图，用户定的
LOBBY_WORN = {
    "clean": "the painted white walls have turned evenly dingy cream, smooth and whole, with a few grey hand marks, the white counter has yellowed, with grey scuff marks along its base, the wooden armchairs and table have worn varnish, pale scratches and water rings, the curtain is faded and limp, the pale floor is dull and scuffed along the walking path",
    "loft": "the raw concrete is dusty with faint, pale water marks, the bricks are powdery and faded, the hanging bulbs are dusty with rusty sockets, the brown leather sofa is faded and rubbed pale on the seat with a sagging cushion, the wooden shelves and table are scratched with water rings, the black paint on the pipes is rubbed off to bare metal in places, the floor is scuffed and dull",
    "nordic": "the painted white walls and ceiling have turned evenly dingy cream, smooth and whole, the same plain cone-shaped fabric hanging lamps are dusty and yellowed, the grey sofa is pilled and faded with flattened sagging cushions, the white chair seats are yellowed and stained, the wooden counter edge is rubbed dark with pale scratches, the lampshades are yellowed, the rug is flattened and faded along the walking path",
    "business": "the painted ceiling has turned evenly dingy cream, smooth and whole, the light cove is dusty and yellowed, the grey stone has turned dull with greyish seams, the grey armchairs are pilled and flattened with sagging seats, the dark wood of the counter is dull with pale scratches along the bottom, the stone counter top is dull with water rings, the floor is worn dull along the walking path, the ceiling light has turned yellowish",
    "wood": "the plaster walls have turned dingy with one or two small, very faint, pale water marks, the oak wall slats have darkened unevenly, the paper of the window screens is yellowed, the oak of the counter has darkened unevenly with grey hand marks along the edge, the small table has water rings and pale scratches, the paper lampshades are yellowed, the linen cushions are flattened, faded and stained",
    "luxe": "the painted ceiling is no longer white but dingy cream, with two small, very faint, pale water marks near the light cove, the light cove is dusty and yellowed, the chandelier has dark tarnished brass and dusty yellowed glass, the marble walls and the marble reception desk have turned dull and yellowish with greyish seams, the velvet sofas and armchairs are faded to a patchy pale grey-beige, threadbare and crushed flat on the seats and armrests, with sagging seat cushions, the marble floor is matte, grey and covered in fine scratches and scuff marks, without any shine or reflections, the rug is worn thin and faded, the brass trim has turned dark brown, the lampshades are yellowed and slightly crooked, the glass of the coffee table is scratched",
    "chinese": "the painted ceiling is no longer white but dingy cream, with two small, very faint, pale water marks near the light cove, the light cove is dusty and yellowed, the landscape painting is yellowed, the dark lacquer is rubbed pale on the chair arms, table edges and the bottom of the desk, the tea table has water rings and scratches, the brass details are tarnished, the seat cushions are flattened and faded, the rug is worn thin, the stone floor is dull along the walking path",
    "designer": "the white plaster walls and ceiling have turned evenly dingy cream, smooth and whole, the white plaster desk is greyish with scuff marks along its base, the white armchairs are pilled, matted and grey-brown on the seats, the terracotta wall is evenly faded and dusty, the lampshades are yellowed and slightly crooked, the terrazzo floor is dull along the walking path",
    "grand": "the painted ceiling has turned evenly dingy cream, smooth and whole, the light cove is dusty and yellowed, the chandelier has dark tarnished metal and dusty yellowed glass, the sofas are pilled and sagging with greyish seats, the dark marble has lost its shine and looks dull, the metal trim is tarnished, the big rug is flattened and faded along the walking path, the table edges are chipped, the lampshades are yellowed",
    "heritage": "the carved ceiling and columns are dusty with dry, dull lacquer, the grey brick and stone have pale salt marks, the blue-and-white vases are dusty, the dark lacquer is rubbed pale on the chair arms and the edges of the desk, the silk wall panels are faded and yellowed, the lantern silk is yellowed and the tassels are faded, the seat cushions are flattened, the stone floor is worn dull along the walking path",
    "lakeside": "the timber roof has faint grey water marks along the beams, the glass is a little cloudy, the stone desk is dull with darker stains at the base, the timber posts have turned grey and blotchy near the open side, the linen sofas are flattened, faded and stained with sagging seats, the low table has water rings, the rug is faded, the floor is scratched and dull along the walking path",
    "garden": "the painted white walls have turned dingy with faint grey damp marks near the ceiling and floor, the dark ceiling timber is dusty and dull, the dark wood of the doors and the desk is sun-bleached with rubbed pale edges, the seat cushions are flattened and faded, the tea table has water rings and scratches, the white walls are a little grey along the bottom, the stone floor is worn dull along the walking path",
}
OLD_LOBBY = "Documentary photo of the tired, heavily used old lobby of a hotel in a Chinese building, ten years without refurbishment, still open, clean and tidy but visibly worn: {worn}. Walls a little yellowed. {what} No signs, no writing, nobody there. Documentary photography, " + END
POOL_OUT = "Eye-level photo, standing on the paved deck. The whole pool is in view, a single rectangle of clear blue water with dry paving on all four sides, and no other water anywhere. {what} The back wall of the hotel beside the pool: {front} In a Chinese city. No signs, no writing, nobody there. Real estate photography, " + END
FAC_ROOM = "{what} In a Chinese building, decorated in the style of the hotel: {look}. Clean, freshly finished, nobody there. Interior and real estate photography, " + END


def strip(path):
    """mflux 会把本机路径和用户名写进 PNG，仓库是公开的，只留画面本身"""
    data = path.read_bytes()
    out, at = data[:8], 8
    while at < len(data):
        end = at + 12 + struct.unpack(">I", data[at:at + 4])[0]
        if data[at + 4:at + 8] in (b"IHDR", b"PLTE", b"tRNS", b"IDAT", b"IEND"):
            out += data[at:end]
        at = end
    path.write_bytes(out)


def make(kind, key, seed="1"):
    out = HERE / "styles" / key
    out.mkdir(parents=True, exist_ok=True)
    for name, text in prompts(key).items():
        to = out / f"{name}{'_raw' if name == 'room_old' else ''}.png"
        if to.exists() or name.endswith("_old") != (kind == "old"):
            continue
        cmd = ["mflux-generate-krea2", "-m", "krea-2", "-q", "8", "--seed", seed, "--width", "1024", "--height", "768", "--output", str(to), "--prompt", text]
        if name.endswith("_old"):
            cmd += ["--image-path", str(out / f"{name[:-4]}.png"), "--image-strength", AGE_STRENGTH[name]]
        subprocess.run(cmd, check=True)
        strip(to)


def fac_prompts(key):
    only_luxe = key in ["grand", "heritage", "lakeside", "garden"]
    out = {k: FAC_ROOM.format(what=v, look=FAC_LOOK[key]) for k, v in FAC.items() if not only_luxe or k.endswith("_luxe")}
    if "pool_basic" in out:
        out["pool_basic"] = POOL_OUT.format(what=FAC["pool_basic"], front=STYLES[key][1].replace("a sliding wood and glass door, ", ""))  # 日式原木的玻璃门会被画成泳池的一面墙
    return out


def like(key, name):
    """设施和大堂要看得出是同一家店，所以从这家店自己的照片改出来，不凭空画。返回（参考图，强度），强度越大越像参考图。
    0.25 会留下窗户和灯的位置，适合小房间；0.15 只留颜色和材质，适合大空间。
    室外泳池不能照着照片改（泳池会画到屋顶上），所以把外观糊成色块，只留颜色，墙面写在提示词里"""
    home = HERE.parent / "assets/photos/wutongli7" if key == "wutongli7" else HERE / "styles" / key
    if name == "pool_basic":
        soft = pathlib.Path(tempfile.gettempdir()) / f"{key}_soft.png"
        subprocess.run(["sips", "-z", "6", "8", str(home / "exterior.png"), "--out", str(soft)], check=True, stdout=subprocess.DEVNULL)
        subprocess.run(["sips", "-z", "768", "1024", str(soft)], check=True, stdout=subprocess.DEVNULL)
        return soft, "0.15"
    if [key, name] in [["nordic", "gym_basic"], ["nordic", "laundry_basic"], ["clean", "lobby"]]:  # 0.25 会把客房的床和旧家具也留下来
        return home / "room.png", "0.15"
    return home / "room.png", "0.25" if name.endswith("_basic") or key in ["wutongli7", "hostel", "clean", "loft", "nordic"] and name == "lobby" else "0.15"


def old_lobby(key):
    what = LOBBY[key]
    for w in ["newly renovated ", ", freshly painted and spotless", "smooth ", "clean ", "new ", "upscale "]:
        what = what.replace(w, "")
    return OLD_LOBBY.format(worn=LOBBY_WORN[key], what=re.sub(r"\ban (?![aeiou])", "a ", plain(what)))


def make_old_lobby(key, seed="1"):
    """从新大堂改出来；0.5 和 0.4 几乎看不出旧，0.25 会换掉沙发，用 0.3。先存成 lobby_old_raw.png，再用 art/fade.py 和新图叠成 lobby_old.png"""
    out = HERE / "styles" / key
    to = out / "lobby_old_raw.png"
    if not to.exists():
        subprocess.run(["mflux-generate-krea2", "-m", "krea-2", "-q", "8", "--seed", seed, "--width", "1024", "--height", "768", "--image-path", str(out / "lobby.png"), "--image-strength", "0.4" if key in OLD_LOBBY_CLOSER else AGE_STRENGTH["lobby_old"], "--output", str(to), "--prompt", old_lobby(key)], check=True)
        strip(to)


def make_like(key, texts, seed="1", *only):
    out = HERE / "styles" / key
    out.mkdir(parents=True, exist_ok=True)
    for name, text in texts.items():
        to = out / f"{name}.png"
        if to.exists() or (only and name not in only):
            continue
        ref, strength = like(key, name)
        subprocess.run(["mflux-generate-krea2", "-m", "krea-2", "-q", "8", "--seed", seed, "--width", "1024", "--height", "768", "--image-path", str(ref), "--image-strength", strength, "--output", str(to), "--prompt", text], check=True)
        strip(to)


if __name__ == "__main__":
    if sys.argv[1] == "fac":
        make_like(sys.argv[2], fac_prompts(sys.argv[2]), *sys.argv[3:])
    elif sys.argv[1] == "lobby":
        make_like(sys.argv[2], {"lobby": LOBBY_ROOM.format(what=LOBBY[sys.argv[2]])}, *sys.argv[3:])
    elif sys.argv[1] == "oldlobby":
        make_old_lobby(*sys.argv[2:])
    elif sys.argv[1] == "showoldlobby":
        for k in sys.argv[2:] or LOBBY_WORN:
            print(f"[{k} / lobby_old]\n{old_lobby(k)}\n")
    elif sys.argv[1] == "showlobby":
        for k in sys.argv[2:] or LOBBY:
            print(f"[{k} / lobby]\n{LOBBY_ROOM.format(what=LOBBY[k])}\n")
    elif sys.argv[1] == "showfac":
        for k in sys.argv[2:] or FAC_LOOK:
            for name, text in fac_prompts(k).items():
                print(f"[{k} / {name}]\n{text}\n")
    elif sys.argv[1] in ["new", "old"]:
        make(*sys.argv[1:])
    else:
        for k in sys.argv[2:] or STYLES:
            for name, text in prompts(k).items():
                print(f"[{k} / {name}]\n{text}\n")
