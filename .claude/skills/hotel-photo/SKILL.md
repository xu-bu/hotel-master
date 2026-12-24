---
name: hotel-photo
description: Generate realistic photos (exterior and room, new and aged) for a renovation style in Hotel Master and add them to the game, with each hotel's name drawn by the game onto a blank signboard. Use when the user asks for pictures, photos or images of a hotel, a renovation style or its aged look, or to add or replace a photo in the game.
---

# hotel-photo

Turns a renovation style into photos that work in the game. Rules live in `art/PROMPTS.md`: read it first and record every shipped image there.

## Fixed facts

- Photos belong to a **renovation style, not to one hotel**. Every hotel in that style shares them, and the game writes each hotel's own name on the blank board.
- Each style has four pictures: `exterior`, `room`, `exterior_old`, `room_old`. The game shows the old pair when room condition drops below `AGED` in `ui/photos.gd`, and the new pair again after a refurbishment.
- Facilities (`FACS` in `sim/sim.gd`): each style also has `<facility>_basic` and `<facility>_luxe` pictures, one age only, no sign board. `hostel` has none; `grand`, `heritage`, `lakeside` and `garden` have `_luxe` only (100 pictures in all). Print the prompts with `showfac`. Generate with `python3 art/style_photos.py fac <style> [seed]`, ship to `assets/photos/<style>/`; the gallery picks them up by file name. They are made from the style's own room photo (image-to-image, see `like()` in `art/style_photos.py`), so make the room and exterior first. Check each one for a leftover bed, a second pool or fake writing; `art/clean_text.py --ink` removes writing without touching the background.
- Lobby: each style has one `lobby.png`: `python3 art/style_photos.py lobby <style>` (`wutongli7` for the shabby front desk). From 简装 up there is also `lobby_old.png`: `oldlobby <style>`, then `art/fade.py --old` with `wall:` and `ceil:` boxes (see `art/PROMPTS.md`). Front desks (shabby, `hostel`) have no aged picture, by the user's choice. Ask the model for faint, small stains only; it overdoes them. The game calls it 前台 for shabby and `hostel`, 大堂 for the rest.
- Shabby (`""`) is the worst tier and has one pair only: `assets/photos/wutongli7/`.
- Model: Krea 2 Turbo through `mflux-generate-krea2` (installed with `uv tool install --python 3.12 mflux`). 1024 x 768, 8-bit, seed 1 first, about 3 minutes each.
- **All prompts are in `art/style_photos.py`.** Print them with `python3 art/style_photos.py show [style]`. Styles are `STYLES` in `sim/sim.gd`, grouped into price tiers by `TIERS`.
- Drafts: `art/styles/<style>/`, never shipped because of `art/.gdignore`. Shipped: `assets/photos/<style>/`. Game data: `LOOKS` in `ui/photos.gd`, keys `<style>` and `<style>_old`.
- Buildings differ in height, so exteriors show only the entrance and the lowest two floors.

## Renovation styles

A dearer tier must look dearer.

| Tier | Key | Name | Room | Entrance and sign board |
|---|---|---|---|---|
| 廉价 | `hostel` | 招待所 | very small, half-green white walls, two single beds on simple wooden frames, thermos flask, patterned floor tiles | plain cream plaster, aluminium and glass door, white painted board |
| 简装 | `clean` | 清新简约 | white walls, light simple furniture, pale curtains, one green plant, inexpensive but fresh | freshly painted white entrance, white painted board |
| 简装 | `loft` | 工业风 | bare concrete-look walls, black metal pipes and shelves, simple bulbs, inexpensive | black metal door, dark metal board |
| 中档 | `nordic` | 北欧简约 | light wood and white furniture, soft grey textiles, simple pendant lamp, inexpensive | light wood door frame, pale wood board |
| 中档 | `business` | 现代商务 | proper desk and chair, padded headboard, carpet, dark wood veneer, layered lighting | glass door, grey stone surround, brushed metal board |
| 中档 | `wood` | 日式原木 | natural oak panels, low bed, linen textiles, paper-style lamps, calm warm light | oak slats, warm lantern light without writing, oak board |
| 高档 | `chinese` | 新中式 | dark wood lattice screens, ink-wash landscape painting without writing, fine fabrics, brass details, indirect light | dark wood lattice doors, stone step, dark lacquered board |
| 高档 | `designer` | 设计师 | curved plaster walls, sculptural bed platform, one bold terracotta wall, iconic armchair, abstract artwork, terrazzo | sculptural white plaster arches, oversized round window, matte white board |
| 高档 | `luxe` | 轻奢 | marble, brass trim, velvet headboard, large mirror, designer lamps, indirect light | marble surround, brass trim, warm uplights, dark board with brass edge |
| 顶奢 | `grand` | 现代顶奢 | very large room, book-matched marble, fine art, custom furniture, floor-to-ceiling windows | tall stone lobby entrance, sculpture, polished stone board |
| 顶奢 | `heritage` | 东方典藏 | precious dark wood, silk wall panels, antique-style furniture and ceramics, indirect light | carved timber gate, stone lions, lacquered wood board |
| 度假村 | `lakeside` | 临水度假 | open room with large terrace facing water, pale wood and linen, daybed | open timber pavilion beside water, natural wood board |
| 度假村 | `garden` | 江南园林 | room opening onto a small courtyard with bamboo, rocks and pond, dark wood and white walls | white wall with moon gate, garden path, dark wood board |

`lakeside` and `garden` only fit lots marked `resort` in `sim/sim.gd` (3 and 10).

## How old is "old"

The hotel is still open and cared for, only dated. Swept and tidy, no holes, no broken parts, no rubbish: it must never look worse than shabby. **The furniture carries the age**: worn edges, scratches, water rings, flattened cushions, listed per style in `WORN`. Walls are only slightly yellowed, never cracked all over. But a player must see the change at once with the two pictures side by side. If they look the same, it is too light.

From midscale up, luxury words in the prompt (upscale, polished, fine) cancel the ageing and the picture comes back new. Those styles therefore put the wear first and drop such words: `WORN_OUT`, `OLD_VIEW`, `OLD_ROOM` in `art/style_photos.py`. Artwork, sculptures and lamps must stay the same object as in the new picture.

## Steps

1. **Write or change the prompts** in `art/style_photos.py`. English, one paragraph.
   - Say `in a Chinese city` (exterior) or `in a Chinese building` (room). Never name the city.
   - Never put a name, number or quoted text in a prompt. Never write "no text" either: mentioning text makes the model draw some.
   - The board stays `blank`, `plain`, `with an empty surface`, `facing the camera`.
   - Do not ask for shops, posters or road signs, and keep "the hotel facade fills the entire frame": neighbours come with garbled signs.
2. **Show the user the prompts of a new style and wait for their OK.**
3. **Generate** in the background: `caffeinate -i python3 art/style_photos.py new <style> [seed]`, check the new pair, then the same with `old`. Existing files are skipped, so delete the one you want again. The aged room comes out as `room_old_raw.png`, usually with cracks all over the walls. Soften it with `art/fade.py new raw out [boxes]`, which writes `room_old.png`; never ship the raw one. Where an object has a different shape in the two pictures it shows up double: pass a box around it. Image strength is in `AGE_STRENGTH` (room 0.5, exterior 0.4); lower values replace pictures and lamps.
4. **Look at every picture.** Try the next seed if the hotel itself carries any text, or the board is not blank, is cut off or covered. Small garbled signs on a neighbour can be painted over with `art/clean_text.py`, and so can stains on an aged board that look like leftover letters. For the old pair, also check it is the same building or room, and the degree of ageing above. Show the user.
5. **Find the board corners** in image pixels, clockwise from the top left. Crop and enlarge the board to read them, then draw the four points on a copy and look. The new and old pictures can differ by a few pixels, so check both.
6. **Add it to the game.**
   - `sh tools/ship_photos.sh <style>` copies the approved files to `assets/photos/<style>/`, compresses them (lossy 0.88 with mipmaps) and prints the size of each.
   - Add `<style>` and `<style>_old` to `LOOKS` in `ui/photos.gd`: `exterior`, `room`, `corners`, and for a dark board `light` (the colour of the letters). Also add `<style>` to `LIGHTS`: the rectangles of the door and of every window, in image pixels (one entry for both new and aged). The home screen lights them at night; draw them on a copy and look.
7. **Check.**
   ```bash
   godot --headless --fixed-fps 60 --path . -s tests/ui_tests.gd -- 0
   ```
   It must print `失败 0 项`; exit code 0 alone is not enough. It cannot see the picture, so also take real screenshots, with a short and a long hotel name:
   ```bash
   godot --headless --path . -s tools/background.gd -- tools/photo_shots.gd <output folder> [look]
   ```
   Open them and check: characters correct, inside the board, aligned with it, readable, nothing cut off.
8. **Record** seed and board corners in `art/PROMPTS.md`.
9. **Report:** the screenshots, and how many KB were added (size of the new `.ctex` files in `.godot/imported`). Propose a commit message and stop. Never commit, push or build an APK: a push to `main` publishes a release.
