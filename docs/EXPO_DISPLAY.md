# The expo display

An 80-second film that loops forever on a monitor standing upright beside the scale. It shows the logo,
what Miqdar does and how, for people walking past. It is not the app and does not copy the app's screens.
The code is in `expo_display/`.

## Running it at the expo

**From this Mac:** connect the monitor and turn it to portrait in System Settings → Displays (Rotation 90°).
Then run:

```bash
./expo_display/run_display.sh
```

It opens the display in its own Chrome window and keeps the Mac and screens awake for 12 hours. Drag the
window to the upright monitor, then click it (or press F) for full screen.

**From another computer (a Windows PC, for example):** copy `expo_display/dist/Miqdar-Expo.html` and
`Start-Miqdar-Expo.bat` (beside it) to a USB stick. On the PC, put the monitor in portrait (Display settings → Orientation),
then double-click `Start-Miqdar-Expo.bat`. It opens full screen in Chrome, or Edge if there is no Chrome. Or
open the `.html` file in Chrome and press F. It needs no internet and no installing. Set the PC never to turn
off the screen.

**If the page cannot run:** the same film as a video, `expo_display/dist/Miqdar-Expo-1080x1920-30fps.mp4`,
plays in any player set to repeat, or from a USB stick on a TV.

Keys while it runs: Space pauses, ← and → move 2 s, 1 to 8 jump to a scene, D shows the time and frame rate,
F goes full screen. The mouse pointer is hidden over the display.

## What it shows

| Seconds | Scene |
|---|---|
| 0 to 10 | The logo in 3D, rising from the dark; the star falls into the bowl and it dips like a weighed plate. "Miqdar", مقدار, "Know what's on your plate, to the gram." |
| 10 to 19 | "Calorie apps guess the portion": guessed weights flicker round a dish. "Miqdar weighs it." |
| 19 to 29 | The dish tilts down onto a 3D scale; the weight counts to 240 g and settles; the camera flash. |
| 29 to 40 | The photo comes apart into particles while it is read, and comes back as saleeg, 240 g → 336 kcal, labelled a Gemini estimate. "About 3 seconds from photo to result." |
| 40 to 49 | A mixed plate: kabsa (200 g), then hummus (+85 g), each recorded after resting. |
| 49 to 58 | A turning ring of Gulf dishes, with the front dish's name. |
| 58 to 70 | Diabetes mode's warning before eating, Ramadan mode (Iftar and Suhoor), the doctor's report. |
| 70 to 80 | "Try it now. Put any food on the scale in front of you." Photo credits. Fade to black, and again. |

Every line is in Arabic and English. The design follows `docs/DESIGN.md` (black, Thmanyah, the green star, food as
the color). The numbers are honest: 240 g and 336 kcal for saleeg is what real Gemini answered for a saleeg photo
in this project's tests on the simulated scale (not this exact photo), and "about 3 seconds" is what was measured on the iPhone (2.8 and 3.1 s). The mixed plate's weights and the
diabetes bar are illustrations of the feature, with no calories claimed. The 45 g limit is Miqdar's suggested
per-meal carb number.

## Changing it

The display is a pure function of time: `world.js` (3D, Three.js) and `overlay.js` (text) both draw whatever
moment `t` they are given, and every shared moment is named in `K` in `anim.js`. To change a timing, change it there.

```bash
cd expo_display
npm install                              # once: three.js, esbuild, playwright-core
node tools/build.mjs                     # builds dist/Miqdar-Expo.html (needs the Thmanyah fonts installed)
node tools/screenshots.mjs <folder> 12 24.5 37   # pictures of chosen seconds, to check without watching
node tools/render_video.mjs 30 1080      # the MP4 (about 3 minutes; 60 1440 for a sharper, longer one)
```

`tools/extract_logo.py` copies the logo's shapes from the app, and `tools/prepare_photos.py` crops the food photos
from their Wikimedia Commons originals (sources and licences in `expo_display/photos/CREDITS.md`).

## Rules

- **Never upload `dist/`.** The built page embeds the Thmanyah fonts, which their licence allows in a document but
  not hosted online. Git ignores `dist/`. Do not publish it as a web page or share it beyond the expo computer.
- The saleeg photo is CC BY-SA 4.0: keep its credit on screen at the end of the loop.
- Only real or clearly illustrative numbers, as in the app. Do not add an accuracy figure until one is measured.
