Work in this repo (Godot 4.8, GDScript, Android tablet landscape first).

## Goal

Show real photos of a hotel in the game, with the hotel's name drawn by the game onto a blank signboard in the exterior photo. Start with one hotel: lot id 0, "梧桐里 7 号". I have already seen and approved the look in `art/wutongli7/exterior_overlay_demo.png`; match it.

AI image models get Chinese characters wrong, so photos never contain text. The game draws the name with a real font.

## Before you start

- Run `git status` first. The working tree has a lot of uncommitted work, possibly from another session that is still running. Do not revert, stash or reformat any of it. Keep your edits small.
- Do not commit or push. Show me a proposed commit message and stop. A push to `main` builds and publishes an APK.
- Read `art/PROMPTS.md` (image rules and sign corners) and `art/sign_overlay_demo.py` (the working Python version of the effect).

## Files

All images are 1024 x 768, in `art/wutongli7/`:

| File | Use |
|---|---|
| `exterior_blank.png` | Ship this. Exterior with a blank sign |
| `room.png` | Ship this as the room photo. It may be replaced later under the same name |
| `exterior_overlay_demo.png` | Reference for the target look. Do not ship |
| `exterior.png`, `sign_compare.png` | Old version and comparison. Do not ship |

Sign corners in `exterior_blank.png`, in image pixels, clockwise from top left: (418,325) (507,355) (485,420) (397,397).

## What to build

1. **Photo data per lot**, keyed by lot id: exterior path, room path, sign corners, and the sign text split into lines (`["梧桐里", "7 号"]`; the demo has no space, "7号"). Keep it in the UI layer, not in `sim/sim.gd`, because the simulation stays separate from presentation. The other 9 lots have no photos yet and must look and work exactly as they do now.
2. **A reusable photo Control** that draws the exterior and puts the name on the sign. It must stay aligned at any size or crop. To match the demo:
   - true perspective mapping onto the four corners (a plain textured quad gives affine distortion, so use a homography, for example in a canvas_item shader)
   - dark brown ink, about RGB (48,34,30), multiplied over the photo so stains and chips on the board show through
   - slightly uneven, faded ink, at about 88% strength
   - a very slight blur so the text is not sharper than the photo
   - The wear must be the same every time, with no flicker. Render it once, not every frame. It has to work in the `gl_compatibility` renderer.
3. **Where it appears:** the lot picker, `show_city()` in `ui/main.gd`. The right panel is already nearly full at 1280 x 800, so I suggest a cropped exterior thumbnail that keeps the sign visible, and a tap that opens a larger view with the exterior and room photos, using the existing `_modal()` helper. If it does not fit well, choose something better and tell me why.
4. **Leave `ui/building_view.gd` alone.** It is the live view and changes with floors, lift, time of day and guests. The photo always shows two floors, so it would be wrong after the player builds upward.

## Font

The demo used macOS Kaiti, which must not be bundled. Use an open-licensed (SIL OFL) Chinese brush or Kai style font, such as LXGW WenKai or Ma Shan Zheng. Check the license at the official source, and keep the license file next to the font. Hotel names are fixed today, so a subset with only the needed characters is fine if the license allows it; say how to regenerate it. Do not rely on a system font for the sign, because it would look different on each device.

## Export

`export_presets.cfg` uses `all_resources`, so every PNG under `art/` would be imported and end up in the APK. Make sure only the files the game uses ship: for example move them to a separate assets folder, and put a `.gdignore` in `art/`. If you move files, update `art/PROMPTS.md`. Tell me how much size this adds to the APK. Do not build an APK locally; CI does that.

## Check your work

- Run the existing tests. A script that fails to load can still exit with 0, so look for `失败 0 项` in the output:
  - `godot --headless --path . --import`
  - `godot --headless --path . -s tests/run_tests.gd`
  - `godot --headless --path . -s tests/ui_tests.gd`
- Add a UI test: lot 0 shows the photo and the large view opens and closes by touch; a lot without photos still works.
- Take real screenshots of the lot picker and the large view (see `tools/shots.gd`) at 1280x800, 2048x1536 and 2400x1080. Look at them and compare the sign with the demo: characters correct, text inside the board, aligned, nothing cut off. Show me the screenshots.

Match the existing style: UI built in code, Chinese UI text, short Chinese comments, colors from `ui/palette.gd`. Reuse existing helpers before writing new ones.
