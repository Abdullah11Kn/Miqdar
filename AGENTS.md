# Miqdar: shared notes for every agent

Every agent and every new chat works from this file, so nothing is lost between chats.
**Any change you make gets written here.** The next agent knows only what this file and the code say.

## Every chat: three steps

1. **Before working:** read this whole file, then run `git status`, `git pull` and `git log --oneline -5`.
   If the code and these notes disagree, trust the code and correct the notes.
2. **While working:** follow the rules below. Do not redo or reverse a listed decision unless Abdullah asks.
3. **Before ending your reply:** if you changed anything, add a log entry and update "Current state" and
   "Open decisions". Commit this file together with the change. If you stop halfway, say what is unfinished.

**Writing a log entry:** newest on top, under [Change log](#change-log), in this form:

```
### YYYY-MM-DD: short title (commit abc1234)
- Changed: what is different now, and why.
- Tested: what you actually ran and the result.
- Not tested / risks: what nobody has checked, what could break.
- Next: what the next agent should do, if anything.
```

Be honest: write failures and guesses as failures and guesses. Never put keys or passwords here; this
repository is **public**. Log user requests and decisions too, not only code. If two agents edit at once,
keep both entries.

## The project

Miqdar (مقدار) is Abdullah's senior project: a smart kitchen scale with a Flutter app, for Saudi and Gulf food.
Raspberry Pi 4B, HX711 load cell, Camera Module 3, 3.5" touchscreen.

**Default flow:** food on the plate → the Pi (`app.py`) weighs and photographs it, and only that → the app polls
`/scale/live` every 500 ms and downloads the photo → the app sends it to Gemini using a key held on the app side →
calories = per-100 g edible value × edible fraction × measured grams → the user reviews and saves to a diary on the
phone. The Pi needs no Gemini key. `--analyze-on-scale` or `--server` is the old database path.

**About Abdullah:** explain in plain language, with the result first. He tests on the iOS simulator on his Mac.

## Current state

*Update this section whenever it stops being true. Last updated 2026-12-04.*

- **Branch:** `feature/scale-live-flow` holds all current work, and the Pi is on it. `main` is well behind and
  `origin/usb` is an older copy. Do not merge to `main` until Abdullah says so.
- **App:** follows the black and white version of the Miqdar design system (`docs/DESIGN.md`), set in Thmanyah, in English and Arabic, light and dark. Accounts are optional: Sign in with Apple through Supabase (2026-12-03), and the diary stays on the phone either way. A fresh clone needs `mobile/assets/fonts/install_thmanyah.sh` before it builds.
- **Real scale, new app, verified 2026-11-02:** connects at `foodscale.local`, shows the true reading (0 g, sensor ok),
  Zero works, and an empty-plate capture is refused.
- **Real food on the real scale, 2026-11-05:** Abdullah captured real food with the current flow (a 34 g biscuit, 146 kcal, by his photos). The Pi's log shows 8 results, 3 to 17 s from photo to result. No accuracy was measured.
- **Still not verified on the real scale:**
  1. Formal accuracy and timing tests, and mixed plates on real food. These are the most important next tests.
  2. Starting at boot: on the 2026-11-05 00:04 boot the scale was not running 8 minutes later, cause unknown. The same autostart mechanism ran a test entry correctly. `start_all.sh` now logs to `/tmp/miqdar_start.log`. Power-cycle it and read that log; rebooting over SSH needs a password.
- **Pi:** tunnel off by default. On 2026-12-04 it was on the hotspot at `foodscale.local`, updated to 32635d3 by `./put_scale_online.sh`, and online through Supabase as `miqdar-1` (real mode, sensor ok); the touchscreen shows Link a Phone. Its `sudo` needs a password, so that script installs `websockets` (17.4) and `qrcode` into its `.venv` with pip, not apt.
- **Pi code:** at e527701 (2026-11-15; the scale's own code is unchanged since 2b97f38, which is what the running scale loaded), with Thmanyah installed. Its calibration is the 2026-11-10 one, the same in git. His iPhone and his simulator have the e527701 build; the simulator app is kept closed so only one phone watches the scale. `git pull` works there again since the history rewrite. The earlier calibration is backed up in `~/miqdar-backup/` on the Pi.
- **USB-C networking:** Abdullah remembers it working. On 2026-11-04 the Mac got no reply at 192.168.7.1 and no address from the Pi, even though the Pi's `miqdar-usb` connection reads as active. Use the `iphone A` hotspot, which works.
- **Gemini:** free plan. Flash models allow about 20 requests a day per model. On 2026-11-02 the main model was
  overloaded and the last fallback was out of quota.
- **Next work (after the code review, all fixed):** every ticket from GitHub issue #1 (#2 to #13) is built. Still open because they need hardware: #4 and #5 (real scale), #10 and #13 (real iPhone).
- **Scale over the internet, for TestFlight and the expo (2026-12-03):** planned in issue #45, tickets #46 to #52. #46 done: tables, access rules, photo bucket and anonymous sign-in are live on the Supabase project "Miqdar"; a simulated scale `mac-sim` is registered, its login in the Mac's `.env`. #47 done: the bridge works on the simulated scale through Supabase (commands about 0.45 s round trip from this Mac to Singapore). #48 and #49 done: a phone links by scanning the QR on the touchscreen's Link a Phone screen (or typing its code) from the scale bar's Tap to connect > Link a Scale, then uses the scale from any network. #50 built, waiting on Abdullah to run `./supabase/deploy_gemini.sh` (stores the key on the server and deploys; the CLI needs his confirmation), then one real request. #50 deployed; one real analysis through it still waits for Abdullah's OK on the free quota. #52: the real scale `miqdar-1` is registered (its login in `supabase/scale_miqdar-1.env` on the Mac, `scale_cloud.env` on the Pi) and online; no phone has linked to it yet. #51: `./release_testflight.sh` and `docs/TESTFLIGHT.md` are ready; The app is published through a friend's paid Individual team (2H8KUU693S), as "MiqdarApp" in App Store Connect: build 1.1.0 (157) uploaded 2026-12-05 00:26; TestFlight groups, test information and Beta App Review are done in the browser (docs/TESTFLIGHT.md steps 4 and 5). His own paid membership is not yet active in Xcode. The expo is on 2026-12-05 (he said "tomorrow" on 2026-12-04). Real Google and Apple login: about one more day; advised after the expo, since anonymous phones can be upgraded later.
- **Architecture review (2026-11-17, repeated 2026-12-04):** eleven candidates in the 2026-12-04 change log entry. Both faults are real on this branch (a plate's "estimate" label is lost after a restart; a suggested carb number the screen hides still drives the red warning): tests on branch `refactor/meal-label-and-limits` (worktree `../miqdar-refactor`, pushed, not merged) fail on this code and pass there. That branch also starts #1; its AGENTS.md change log says what is built and tested. It moves the database to v13: never install it on his iPhone, his simulator or an expo phone before he decides.
- **Expo display (2026-12-04):** two looping product films for an upright monitor, in `expo_display/`. Film 1 (100 s, black): the real scale in 3D, an X-ray of its parts, a pomegranate whose seeds form the real reading (211 g, 88 kcal). Film 2 (92 s, white): the banana (185 g, 107 kcal) against the orange biscuit (34 g, 146 kcal) as columns of calories in 100 g, a kabsa plate built food by food, a phone linked from far away, and a day of reminders told by the arm's shadow on an hour dial. Since the realism pass, the scale follows the real one's proportions, the food is photo-scanned where possible and the videos are rendered at film quality, 60 fps: `./expo_display/run_display.sh video` plays both MP4s (the expo default); the live pages (`both`, `2`, none) are the backup. See `docs/EXPO_DISPLAY.md`. Not yet seen on the real monitor or a Windows PC; film 2 not yet seen by him.
- **Getting Started (2026-12-04):** new users answer one question a page (rulers for height and weight, a wheel for age, cards, a pace slider in kg with a recommended stretch, Apple Health can fill in), then see their goal with "How we worked this out", then the scale and reminders pages. Skip works in every build; Home then shows "Set your daily goal". Profile still edits with the old one-page form. Filmed end to end on a throwaway simulator in English light and Arabic dark; not yet on a real iPhone. Design reasons in `docs/ONBOARDING_UX.md`. The expo is on 2026-12-05.
- **Agent skills setup:** done. See Agent skills below.
- **Automatic food detection on Add Meal (2026-11-15):** each food of 20 g or more is weighed and photographed after 5 s at rest; Done names the whole meal. Tested only on a simulated scale with a fake Gemini.
- **App icon (2026-11-15):** the logo on black, on iOS and Android, named Miqdar; installed on his iPhone the same day.
- **Logo, splash and Welcome (2026-11-07):** the app has Abdullah's logo, drawn from vectors, an animated splash on black, and a new Welcome with a food photo wall and Sign Up and Log In placeholders. Seen on simulators; not yet on a real iPhone or Android.
- **Motion (2026-11-08):** screens, tabs, Add Meal and meal photos move as `docs/DESIGN.md`, Motion, describes. Seen on a throwaway simulator, filmed, in English light and Arabic dark; not yet on a real iPhone.
- **Showcase Scenarios (2026-11-14):** Profile → Showcase Scenarios restarts the app from the splash in First Launch, Every Day (Khalid), Diabetes (Noura) or Ramadan (Faisal), each on its own sample database, with an in-app list of what to show. Built for Abdullah's meeting with his instructor. Seen on a throwaway simulator; not on his own simulator's real data or a real iPhone.
- **Features from spec #32 (2026-11-14):** all twelve tickets #33 to #44 built (Abdullah said "implement all"): favourites, copy a day, piece counts, water, blood sugar, barcode (phone, scale photo, label mode), weekly summary, adaptive goal, Apple Health. Database v12. Not tried on a real iPhone or the real scale.
- **Red health warnings (2026-11-14):** built, tickets #27 to #31, database v8. Seen in an end-to-end test on a throwaway simulator; not yet on a real iPhone or the physical touchscreen (the Pi needs `git pull` and a restart).
- **Spec #14 built (2026-11-07):** Weigh What's Left, diabetes mode, the doctor's PDF report and Ramadan mode, tickets #15 to #25. Database v7. Not yet tried on the real scale or a real iPhone.

## Where things live

```
AGENTS.md                 This file
Local tool files         Not on GitHub, ignored by git: the skills in .agents/skills/ and their lock file, and the file that makes the coding tool load these notes. Reinstall them with npx skills if they are ever missing
README.md                 Project overview
app.py                    Runs on the Pi: scale screen, REST API on :8080, capture
hardware.py, scale.py     HX711 and camera drivers; calibration tool
cloud_bridge.py           Lets a phone on any network use the scale through Supabase; started by start_scale_app.sh when .env has the scale's Supabase login
scale_calibration.json    Calibration values, tracked in git
start_all.sh              What boot and the Pi icons run: fullscreen scale; --tunnel adds the public address
put_scale_online.sh       Mac: one step that updates the Pi, gives it its Supabase login and restarts the scale online
release_testflight.sh     Mac: checks, release build without any Gemini key, upload to TestFlight (docs/TESTFLIGHT.md)
start_scale_app.sh        Start the scale app (--headless --mock simulates it on a Mac)
start_cloudflare_tunnel.sh, start_server.sh
install_pi_desktop.sh     Pi setup, desktop icons, start at boot. Run again after every git pull on the Pi
enable_usb_ssh_pi.sh      Pi: USB-C network (see Current state)
connect_pi.sh             Mac: terminal on the Pi
run_simulator.sh          Mac: run the app with the key from .env, on the real scale by default
run_iphone.sh             Mac: install a test build on his own iPhone; with a free Personal Team it leaves out Sign in with Apple for that build
run_checks.sh             Rebuilds the database, then runs all tests
mobile/lib/
  app_controller.dart     App state; capture flow; saving
  services/               gemini_service (prompt, model order), api_service (scale), alert_service, reminder_service
  data/                   local_database (SQLite v12: free_sugar_g, is_favourite, piece_count on meals; water_entries; glucose_readings; meal photos, meal_items, body_weights, leftover columns on meals), food_catalog
  models/nutrition.dart   Data models
  models/body_profile.dart  Body profile and the goal calculation
  models/diabetes.dart    Diabetes settings, carb portions, when a carb number is offered
  models/ramadan.dart     Ramadan dates (Umm al-Qura, hijri package) and when to suggest the mode
  models/doctor_report.dart  The doctor's report, worked out from the user's meals; services/report_html.dart draws it
  models/                 also water, glucose (blood sugar log), weekly_summary, adaptive_goal
  services/               also open_food_facts (barcode lookup), barcode_reader (barcodes in scale photos), health_sync (Apple Health / Health Connect), account_service (Sign in with Apple through Supabase; a fake in tests), gemini_relay and supabase_session (Gemini through Miqdar's server; the phone's session, anonymous when needed), cloud_scale (the scale over the internet: claim, channel, CloudScaleLink)
  theme.dart              All colors (context.mq) and text styles (MiqdarType)
  miqdar_icons.dart       Icons from mobile/assets/fonts, generated; see the README there
mobile/assets/branding/logo/  The logo's source files and build_logo.py, which traces them into lib/ui/widgets/miqdar_logo_paths.dart
mobile/assets/fonts/thmanyah/  The text fonts. Not in git, by licence; install_thmanyah.sh beside it puts them there; install_thmanyah_pi.sh copies them to the Pi for its touchscreen
  showcase/               Showcase Scenarios: the sample data (showcase.dart) and the app host that restarts into one (showcase_host.dart)
  l10n/strings.dart       English and Arabic text, s.tr(en, ar), s.date(...)
  ui/                     Screens; ui/widgets/charts_and_gauges.dart for shared widgets
mobile/test/              Unit tests
mobile/integration_test/  scale_flow_test, mixed_plate_flow_test, scale_bar_capture_test, health_warning_flow_test (needs no scale) cloud_scale_flow_test and link_scale_flow_test (the scale only through Supabase, linked in the app by typed code; see their headers): end-to-end flows on a simulator
supabase/                 Supabase project "Miqdar" (issue #45): config.jsonc, migrations, register_scale.py (a scale's login, written to an env file), check_access.py (checks the access rules against the real project), check_bridge.py (a pretend phone uses the simulated scale through Supabase), pair_code.py (a pairing code for tests, standing in for the QR), deploy_gemini.sh (Abdullah runs it: the Gemini key as a server secret, and the function deployed), functions/gemini (the Gemini relay), supa.py (shared helpers, standard library only)
expo_display/             The expo's two looping product films for an upright monitor (docs/EXPO_DISPLAY.md); film 2 in src/film2/. dist/ is built and git-ignored: it embeds the fonts, never upload it
backend/                  Python service and tests (old path, /recommendations, goals)
database/                 Food database, seeds and build scripts
evaluation/               Benchmark tools and test_recognition.py. The 400-sample data is placeholder
docs/                     Current documents, listed in docs/README.md
docs/archive/             Old documents, kept for history. Do not follow them as instructions
```

**Do not move or rename** `app.py`, `hardware.py`, `scale.py`, `scale_calibration.json`, `requirements.txt` or the
root `.sh` scripts. The Pi's desktop icon and installed setup use those exact paths, and the scripts and tests refer
to each other.

## Commands

```bash
./run_simulator.sh                                        # the app, connected to the real scale
./run_simulator.sh http://127.0.0.1:8080                  # the app, connected to a simulated scale on this Mac
./start_scale_app.sh --headless --mock                    # simulated scale; add --auto-capture for scale_flow_test
cd mobile && flutter analyze && flutter test              # app checks
PYTHONPATH=backend .venv/bin/python -m unittest discover -s backend/tests    # Python tests
ssh miqdar-pi                                             # the Pi (user foodscale, repo ~/Miqdar), over Wi-Fi
npx --yes supabase@3.5.0 db push --remote --yes           # apply new migrations (needs SUPABASE_DB_PASSWORD exported from .env)
.venv/bin/python supabase/check_access.py                 # check the scale-link access rules on the real project
.venv/bin/python supabase/check_bridge.py                 # with ./start_scale_app.sh --headless --mock running: the bridge end to end
```

Supabase: the CLI runs through `npx` (Homebrew refuses on this Mac). Before `config push`, run `config diff`:
`config.jsonc` is matched to the hosted settings, and a careless push would turn off email confirmations and 2FA.

On the Pi after new code: `./put_scale_online.sh` from the Mac (push first; it pulls, installs, restarts and checks), or on the Pi `git pull origin feature/scale-live-flow && ./install_pi_desktop.sh`.

## Rules

**Safety**
- Keep the Gemini key only in `.env`, which git ignores, and as the `gemini` function's secret on Supabase. Apps with the Supabase settings carry no key; never build one in for anyone else. GitHub rejects pushes containing keys.
- The public tunnel exposes the camera and API, so it stays off unless needed (`./start_all.sh --tunnel`). `MIQDAR_API_TOKEN` can protect them.
- Commit and push finished work to the feature branch. Never to `main` without asking.
- Never credit any AI tool or agent on GitHub: no `Co-Authored-By` trailers, no "generated with" lines, and no such wording in commits, issues, PRs or labels. Abdullah's rule, and it overrides any tool default.
- Do not use a password you found in the documents. If something needs one, leave it and ask.
- Never commit, upload or cut down the Thmanyah font files. Their licence allows embedding them in the built app, but forbids hosting and changing them, and this repository is public.

**Protecting his data**
- Run integration tests on a throwaway simulator (`xcrun simctl create`), never on his iPhone 16 Pro simulator.
  `flutter test` reinstalls the app and wipes that simulator's saved meals. This has already happened twice.
- Running the simulated scale changes the tracked `database/miqdar_nutrition.db`. Restore it with
  `git checkout -- database/miqdar_nutrition.db` before committing, unless the change is intended.
- Restart the simulated scale between test runs, or the last capture reopens as a new review.

**App honesty**
- Do not add a screen that looks like sign-in, pairing or sync unless it really does that. Welcome's Sign Up and Log In
  now open Sign in with Apple, which works. The one exception is the Google button beside it, which Abdullah wanted for
  the look: it must keep saying Google sign-in is not ready until it works. Never give a false reason for something
  missing (for example "for your data safety" when it is simply not built). No fake numbers
  (there is no battery sensor, so never show a battery level).
- The default diary holds only real meals. Sample meals exist only in the demo (`account.isDemo`), which must never
  write to the database, and in Showcase Scenarios, which each write to their own database file
  (`miqdar_showcase_<name>.db`), never the diary's `miqdar_mobile.db`, and say "sample data" on Home.
- Gemini values are estimates and must be labelled as such, never "verified".
- Privacy & Data states that food photos go to Google and that the free plan may use them. Keep this true.
- Do not present the 400-sample evaluation, or `evaluation/addition_trials/SIMULATED_EXAMPLE.csv`, as real results.

**Code**
- All user-facing text goes through `s.tr(en, ar)`, and dates through `s.date(...)`. Check Arabic and dark mode.
- Follow `docs/DESIGN.md`. Colors come from `context.mq` and text from `MiqdarType`, never values written in a screen.
- A database column change needs a version bump and a migration in `local_database.dart`.
- No screen-code jargon in the interface (S36, PRD-07, ms timings).
- New documents go in `docs/`, or `docs/archive/` once outdated, and in the `docs/README.md` list. Do not add loose `.md` files to the root. Keep one document per topic.
- Saying "works" means you ran it. A passing test on the simulated scale does not prove the real scale works.
- Gemini can misname food (it read one Jareesh photo as both Jareesh and Saleeg). Tests must not require an exact dish name.

**Showing work to Abdullah**
- Opening the app's icon on the simulator runs the last build, not the latest code. After app changes, run `./run_simulator.sh` on his simulator yourself (it keeps his data) and confirm with a screenshot, instead of telling him it is done.

**Pi hardware**
- `pkill -f "app.py"` over SSH kills your own shell. Use `pkill -f "[a]pp.py"`.
- A Mac IDE blocked by macOS Local Network privacy shows `No route to host`. That is not a hotspot problem.
- The Pi's terminal runs all its windows in one process. Killing `x-terminal-emulator` stops the scale too.
- A plain virtualenv cannot import `lgpio` and `picamera2`; it must use `--system-site-packages`.

## Agent skills

### Issue tracker

GitHub Issues in `Abdullah11Kn/Miqdar`, through the `gh` CLI. See `docs/agents/issue-tracker.md`.

### Triage labels

The default labels, except that `ready-for-agent` is `ready-to-build` here. See `docs/agents/triage-labels.md`.

### Domain docs

Single-context: one `GLOSSARY.md` and `docs/adr/` at the root, created only when needed. See `docs/agents/domain.md`.

## Decisions Abdullah made

- Gemini analyzes every food. No database lookup or repeated stored foods for the scale flow, because ingredients change.
- The Gemini key lives on the app side, not on the Pi.
- Add Meal shows the live weight and a Capture button. The photo appears immediately with loading, then the food name and calories.
- Agents have full freedom on UX and AI choices, as long as nothing gets blocked. He wants the best result, not literal obedience.
- The 400-sample benchmark is fake placeholder data: ignore it.
- 2026-11-02: he tried the orange brand redesign (commit e6c80e7) on his simulator, did not like it, and asked for the previous green design back. Do not bring back the orange look unless he asks. The earlier request to improve the design is still open: ask him what he wants before another redesign.
- 2026-11-02: earlier requirements no longer bind the project, including `docs/archive/FRONTEND_REQUIREMENTS_V3.md`. No accounts or sign-in; the diary stays on the phone. "You are one of us, do the best for the project": act on your own judgment and report plainly.
- 2026-11-04: he made a design system and asked for it to be applied ("do it"). It replaces the green design as the app's look. It keeps a green, in a deeper shade, with orange as the attention color.
- 2026-11-04: new feature plan, in issue #1. Priority is daily use, with the most effort on what will be demonstrated. Build one at a time: body profile and goal; mixed plates; logging away from the scale (phone camera, describe by text or voice, as a secondary option); quick re-logging from Search; body weight log; meal reminders.
- 2026-11-04: the profile is required for every user, but skippable in test builds while he tests. Rice with chicken added as one plate is one meal. Adding the next food uses a button on both screens, not automatic detection (changed 2026-11-15: Add Meal now detects each food of 20 g or more by itself, see below). Short wobbles of the weight are accepted.
- 2026-11-04: features that do not use the scale need no hardware testing. He will come back to agents when he is ready for a real-meal accuracy test.
- 2026-11-05: he asked for the black and white version of his design system to be implemented as the app's UI and UX, in the Thmanyah fonts. It replaces the deep green look of 2026-11-04.

- 2026-11-07: through `/grill-me` he chose four features, in issue #14: Weigh What's Left (container method only), diabetes mode (question in the Body Profile and Food Preferences; a suggested carb number he researched, which the user accepts or not), a doctor's PDF report (worked out by the app, no AI), and Ramadan mode (a Settings switch the app suggests near Ramadan; Iftar, Suhoor, Snack; no times). The confidence display stays until he removes it himself.
- 2026-11-07: he gave the logo and liked the animated splash. He then asked for no Arabic name on the splash, the logo dead center, and after it a Welcome like a reference he sent (photo wall, logo, headline, Get Started, Sign Up, Log In), "as a reference, not a copy". He wants Sign Up and Log In as buttons only for now: he will build the accounts and backend himself later.
- 2026-11-08: he asked for the movement between screens to be made beautiful, then added that it must help use the app and not show off or look salesy. Motion stays short, answers a tap, and shows where something came from.
- 2026-11-14: his instructor asked for red warnings for people with diabetes. Through `/grill-me` he chose: free sugar (WHO definition) instead of total sugar; a limit of 10% of daily calories, 5% with diabetes; no sodium; red only for limits harmful to pass (free sugar, calories unless gaining, and carbs in diabetes mode); warn people without diabetes only past 40%; a red card before Save plus one vibration, and the bell after saving, never a pop-up; the scale's touchscreen shows it too; users choose Miqdar's number with a no-medical-responsibility notice, or their own. Spec in issue #26.
- 2026-11-14: after the competitor research, through `/grill-me` he chose: favourites and copying a meal or day; a piece/cup count Gemini fills and the user corrects (dates and coffee are logged on the scale, no one-tap buttons); water tracking; blood sugar typed in mg/dL beside meals in diabetes mode, a plain log; barcode from the phone and automatically from the scale photo, with Gemini label reading as fallback (a second number source besides Gemini, by his choice); a weekly summary; an adaptive calorie goal offered as a suggestion; Apple Health sync. He declined a medical notice and photo consent screen, "how was it cooked" choices, shared-platter weighing, SFDA tables in the app, and the LED. He decides before each feature whether there is time. Spec in issue #32.
- 2026-11-15: Add Meal detects each added food automatically: 5 s at rest, 20 g or more per food, all photos to Gemini in one request at Done. Switchable on Add Meal.
- 2026-11-14: for his instructor meeting he asked for ready-made flows in Profile or Settings, instead of new accounts or logging data live: one from the splash and login, one for people with diabetes, one for everything built. Agents chose the four scenarios and their data.
- 2026-12-04: through `/grill-me` he chose a new Getting Started for first-time users only (Profile keeps its form): one question a page, rulers and pickers, typical starting values close to most answers, Apple Health filling in but every value waiting for approval, a weekly pace shown in kilograms only with the 0.5 to 1% guide as "Recommended", no BMI on screen, diabetes questions then the carb plan, an optional scale page with Later, and simple reminders (lunch 2 pm, dinner 10 pm, only if that meal is not logged). Skip in every build, for the expo. He asked for it to show knowledge, not only polish (hence `docs/ONBOARDING_UX.md`), and liked a rolling-number web component as inspiration, not to copy. He wants allergies asked and warned about, but said to skip allergens if they would delay the expo; they did, so they are not built.
- 2026-12-03: he decided to build real Sign in with Apple now, through Supabase, rather than wait until after the expo; Google later. He asked for the Google button to stay, with a TestFlight beta notice. Accounts identify the person; the diary stays on the phone.
- 2026-11-05: on the scale, a single food goes from Capture straight to one Analyzing screen with Cancel, then to a result with Save. No "Photo sent" screen and no Capture on the result. Add Next Food is a separate flow and keeps its own screens.

## Open decisions

Waiting for Abdullah. Do not settle these alone.

5. **Allergies (decided in principle, not built; issue #54).** He wants Getting Started to ask about allergies and the app to warn. Agreed design, for after the expo: chips for milk, eggs, wheat (gluten), peanuts, tree nuts, sesame, fish, shellfish, soy and Other; Gemini, the barcode (Open Food Facts allergen tags) and label reading report likely allergens in the same request; a red card before Save ("May contain sesame...") that always adds that photos cannot show hidden ingredients and never says allergen-free; the touchscreen shows it too; no diet question. Do not ask about allergies before the warning exists.

1. **Public repository contains the Pi hotspot password** in `docs/HARDWARE.md`, and possibly the PDFs in
   `docs/archive/handover/`. Deleting it from current files does not remove it from git history. Change the password on
   the devices (Wi-Fi and Pi login), or make the repository private. Going private also needs login on the Pi for `git pull`.
2. **Enable Gemini billing.** On 2026-11-04 he chose to stay on the free plan for now and pay later if other people will test the app. Now due: the TestFlight expo plan (#45) needs it, with a spending cap.
3. **Merge to `main`.** Only when he says.
4. **The Profile tab's Arabic name.** The design system says حسابي ("my account"). The app says ملفي, changed by another session on 2026-11-05 because there were no accounts. The new design left it as ملفي. Since 2026-12-03 there are optional accounts, so حسابي fits again; still his call.

Settled 2026-11-02: boot start and tunnel off (done); Change Food and Add Side stay, because they are the way to log food
when Gemini is down; USB-C is dropped in favor of Wi-Fi.

## Change log

Newest first. Older history: `git log` and `docs/CHANGELOG_1.1.md`.

### 2026-12-05: New Gemini key on the server, during the expo (no code changed)
- Decided: at the expo, Abdullah asked whether the API can change without breaking the TestFlight build, then put a new Gemini key in `.env` and asked for the rest to be done.
- Changed: the new key (a newer `AQ.` style key) is the `GEMINI_API_KEY` secret of the Supabase project, set with `supabase secrets set --yes` on his request. Installed apps use it at once; no new build. The function itself was not redeployed.
- Tested: Google listed models for the key (gemini-3.1-flash-lite, gemini-3.5-flash-lite and gemini-flash-latest all present); the server's stored secret hash matches the key in `.env`; one text request through the relay with a new anonymous session answered (HTTP 200, gemini-3.1-flash-lite, 6 s).
- Not tested / risks: whether the new key has billing and what its limits are was not checked; no food photo has been sent with it.

### 2026-12-05: Welcome and Getting Started fit an iPad (build 160 on TestFlight, commit fcec23c)
- Decided: Abdullah may put an iPad on the expo table for visitors, and asked for the app to work well on it.
- Changed: the app already ran on iPads (device family 1,2) and its main screens already had the wide sidebar layout. Welcome's logo, headline and buttons, and every Getting Started page, stretched across the whole screen; they now keep a phone's width, centred (480 and 560 points), and the weight ruler bleeds only to that column. Phones are narrower than both widths, so nothing changes on an iPhone.
- Tested: a temporary render test (deleted) drew Welcome, six Getting Started pages, the result, Link a Scale, Home, Add Meal, Diary, Insights and Profile at iPad mini (744 x 1133), iPad 11-inch portrait and landscape, and 13-inch portrait with the real fonts; looked at, no overflow. The result's 2,100 kcal rolled in once frames were pumped (a first render showing 0,000 was the test, not the app). `flutter analyze`; 345 unit tests.
- Not tested / risks: not on a real iPad or an iPad simulator; touch on the rulers there unchecked. Arabic and dark on iPad not looked at. Build 157, in Beta App Review for the Expo group, does not have this change; 160 (uploaded 2026-12-05 04:12, after a first attempt failed because the Mac was offline) goes to internal testers without review.
- Next: install 160 on the iPad and phones from TestFlight (internal group "Miqdar").

### 2026-12-05: First TestFlight upload, build 1.1.0 (157)
- Decided: the friend accepted Apple's agreements; Abdullah created the app in App Store Connect as "MiqdarApp" (bundle id `sa.edu.kfu.miqdarMobile`, which the friend's team could register: the free team's earlier use did not block it).
- Changed: nothing in code. Uploaded the archive `release_testflight.sh --no-upload` had made, with `xcodebuild -exportArchive` (destination upload).
- Tested: the signed .ipa checked before upload: App Store distribution profile, `beta-reports-active`, Sign in with Apple and HealthKit entitlements, `get-task-allow` false, version 1.1.0 build 157, privacy manifest inside, no Gemini key. Upload succeeded; Apple's processing not yet seen. Xcode logs "No provider associated with App Store Connect user" on every export; it did not stop the upload.
- Later the same night: build 157 submitted to Beta App Review for the external group "Expo" (Waiting for Review); test information filled in by Abdullah, sign-in not required. The Gemini relay answered a real request for the first time: a new anonymous session, a one-line text prompt to gemini-3.1-flash-lite, 5.3 s including the function's cold start (no food photo yet). The real scale did not answer at foodscale.local from the Mac at that time (off or on another network).
- Not tested / risks: not installed from TestFlight on any phone yet. External testers (expo visitors) need Beta App Review first, about a day for a first build. Gemini's free quota is still the limit for a busy booth (open decision 2).
- Next: TestFlight tab: internal testing group with Abdullah, Test Information, and an external group submitted for review (docs/TESTFLIGHT.md steps 4 and 5). Later uploads: `MIQDAR_TEAM=2H8KUU693S ./release_testflight.sh` after a new commit.

### 2026-12-04: TestFlight with a friend's paid team: blocked on Apple's agreement (commit cc16ce9)
- Decided: Abdullah signed Xcode in to a friend's paid Apple account and asked for the app to be published to TestFlight, with everything checked.
- Changed: `DEVELOPMENT_TEAM` is now 2H8KUU693S (the friend's Individual team). `release_testflight.sh` finds flutter when it is not on PATH (the background shell had none), and archives with `xcodebuild ... -allowProvisioningUpdates` after `flutter build ios --config-only`, because `flutter build ipa` hid Xcode's signing error behind "could not code sign"; it now prints Xcode's error lines and names the agreement problem. `docs/TESTFLIGHT.md` no longer says Skip is hidden in release builds, and its review notes describe Getting Started.
- Tested: analyze and all unit tests passed (build 156). The archive fails at signing with Apple's "PLA Update available: agree to the latest Program License Agreement" for that team; the new script shows that message.
- Not tested / risks: nothing signed or uploaded. After the agreement, the bundle id `sa.edu.kfu.miqdarMobile` may already belong to Abdullah's free Personal Team (it signed his iPhone build); if Xcode says it is not available, change the bundle id and add the new one to Supabase's Apple provider `client_id` (comma-separated), or Sign in with Apple will fail. The App Store Connect app record does not exist yet.
- Next: the friend (account holder) accepts the agreement at developer.apple.com and creates the app in App Store Connect (docs/TESTFLIGHT.md step 2); then `MIQDAR_TEAM=2H8KUU693S ./release_testflight.sh`.

### 2026-12-04: Both expo videos rendered at 60 fps; the PC zip made (no code changed)
- Changed: `dist/Miqdar-Expo-1440x2560-60fps.mp4` (film 1, 100 s, about 8 Mb/s) and `dist/Miqdar-Expo-2-1440x2560-60fps.mp4` (film 2, 92 s, about 5 Mb/s), 28 samples a frame. The outdated 30 fps videos and the live-only zip were deleted. `dist/Miqdar-Expo-PC.zip` (185 MB) holds the video player page and its `.bat`, both videos, the live page of both films with its `.bat`, and a READ ME. All of `dist/` stays out of git (fonts).
- Tested: 8 frames of film 1 and 10 of film 2 read from the MP4s and looked at, including both black ends; the video page in Chrome played film 1 and moved on to film 2 at its end.
- Not tested / risks: not played on the expo monitor or a Windows PC; the `.bat` files have never run on Windows.
- Next: Abdullah plays `./expo_display/run_display.sh video`, and tests the zip on the expo PC.

### 2026-12-04: Expo films: no white burst on the plate; neutral grey studio; cable to the side (commit 2898c73)
- Decided: Abdullah saw a white circle in the middle of the plate in film 2, and found the background too creamy.
- Changed: the plate's top is now a flat disc of its own beside the turned rim (a lathe's centre point shaded as a white burst), and has no print-line bump (it shimmered seen from above). Film 2's studio is a neutral light grey (`paper` #adb0b2; it renders at about #bfc4c8 to #cbcfd3) and the fade under the plate's numbers matches it. The cable leaves the back socket and runs out to the side, so it no longer rises behind the scale across the headline in shots from the front.
- Tested: film 2 frames at 4, 15, 35.4, 44.5, 70 and 86 s looked at; background pixels read.
- Not tested / risks: the 60 fps renders were running at the time of this entry.

### 2026-12-04: Expo film 2 on a warm grey studio; the arm's head as in the photo (commit 2045a19)
- Decided: Abdullah said the white background still made the scale hard to see, and the camera head's angle was not like the real one (he sent a close side photo of the arm).
- Changed: film 2's cyclorama is now a warm light grey (`paper` #b3afa4, self-lit `glow` 0.16; it renders at about #cdcabe to #e5e2d5), as white products are shot, so the ivory scale keeps its edges; the fade under the plate's numbers is that grey, not white. The arm's head follows the photo: above the post its back rises at a slant to a peak, its top slopes down to a short tip, its underside rises gently; a dark camera module sits flat under it with the lens aimed at the plate (`ARM` in `models.js`; `SCALE.camera` moved with it). `?side` gives a side view of the arm in film 2 for checks.
- Tested: film-quality frames of film 2 at 4, 15, 44.5 and 86 s, pixel values of the background read, a side view of the head compared with the photo; film 1 at 25, 46, 57 and 93 s.
- Not tested / risks: the 60 fps renders were running at the time of this entry.
- Next: Abdullah plays `./expo_display/run_display.sh video` once the render finishes.

### 2026-12-04: Expo films: the real scale's shape, real fruit, smoother text and 60 fps (commit d5430ca)
- Decided: Abdullah watched the film-quality videos and asked for: smoother playback (it lagged a little); text animation that does not look generated; in film 1 "ضعه على الميزان" for زِنه and "اعرف سعراته" for اعرفه, غرام without tashkeel; the rendering fault in the X-ray picture fixed; film 2's white background and white balance done properly; the rice and chicken, which looked disgusting, replaced or the idea changed; "يذكرك عندما تنسى" for the reminder line; the scale made exactly like the real one, from nine photos he sent; and any other needed change.
- Changed: `buildScale` rebuilt to the proportions measured from his photos (body about twice as wide as tall, top 1.8 and foot 2.4 times as deep as tall, shallower sloped front, feet with a gap under the middle, lid seam, thin plate with a chamfered edge on a short post, the arm against the outside of the back wall rising to about 2.4 times the body's height with a chamfered corner and the camera under its tip, rocker switch and cable socket on the back, six vents low on each side near the back, the flat cable showing under the screen, whiter ivory). `SCALE` gained `plateBase`, `plateT`, `back`, `frontTop`, `frontFoot`, `armTop`, `cellY`; both films' camera shots and the X-ray parts moved to the new shape. Film 2's plate is now a scanned apple (180 g), kiwi (+75 g) and four lychees (+60 g) instead of rice, chicken and salad (the procedural ones remain in `models2.js`, unused). Film 2's cyclorama is partly self-lit so it reads white. Text: every headline's words come into focus one after another (no masks, nothing clipped); the requested wording; most tashkeel removed (the dictionary entry keeps it); the comparison line no longer uses غرامًا. Videos at 60 fps, H.264 High capped at 28 Mb/s; the player page points at the 60 fps files.
- Tested: film-quality frames of both films looked at in four rounds, including the X-ray at full size (no striping at 31.2, 35 and 38.5 s), the scale camera's view, the fruit plate at each addition, the link shot and the outro.
- Not tested / risks: the 60 fps renders were still running at the time of this entry. The scale is matched to photos by eye, not to the CAD files. Not seen on the expo monitor or a Windows PC.
- Next: Abdullah plays `./expo_display/run_display.sh video`.

### 2026-12-04: Second architecture review (no code changed)
- Decided: Abdullah ran `/improve-codebase-architecture` again. Read-only; the report is an HTML page in the Mac's temp folder, not in the repository. He has not chosen a candidate yet.
- Found, in order: (1) one scale module with typed values and the LAN and Supabase transports as two adapters (worse since 2026-11-17: `CloudScaleLink` is reached through `if (cloud != null)` branches in `ApiService` and builds pretend `http.Response`s; 8 hand-written scale fakes in tests); (2) capture, plate and automatic detection as one module off `MiqdarController` (2,652 lines, about 220 public members); (3) one pure daily-limits module; (4) one meal draft module that stores the plate's label; (5) one owner for the phone's Supabase identity (account, scale claim and Gemini relay share a session through three static singletons, and nothing handles sign-in or sign-out while linked); (6) a seam above Gemini identification (10 test files hand-build Google's reply; model list in both Dart and `index.ts`); (7) the bridge's message format and 12-route allow-list in one place (written in Dart, Python, SQL and tests); (8) typed settings (21 raw keys); (9) body-profile limits and save order shared by Getting Started and the Profile form; (10, 11) Ramadan off the controller, a session object in app.py (speculative). Recommended first: 1, then 2; or 3 and 4 if visible fixes come first.
- Found on the way, read from code and NOT run: both 2026-11-17 faults still present: `_mealFromRow` (`local_database.dart:566-574`) guesses the label from the first food's id, so mixed estimates and hand-entered foods reload as typical values; `alertContextFor` (`app_controller.dart:759`) skips the `carbBlock` check that `carbTargetFor` (`:2229`) makes, and Home's day carb bar keeps the hidden number too. New: `/scale/cloud/state` is guarded only by the optional `MIQDAR_API_TOKEN`, so anyone on the scale's Wi-Fi can change the link the QR shows; signing in with Apple while linked reads as a takeover and signing out leaves the claim; two phones on one Apple account share a claim; one analysis can use several of the relay's daily units; a model renamed on one side is skipped silently (`MIQDAR_MODEL` 400 is retryable).
- Tested: nothing run. A sub-agent read the code; the two old faults and the cloud-state route were checked again by hand.
- Next: Abdullah picks a candidate. Before the expo, consider whether the QR route matters on the expo network.

### 2026-12-04: Both expo films made realistic: scanned food, studio light, film-quality render (commit f0e42d7)
- Decided: Abdullah liked both films overall but found them not realistic: food that looks made in code, imperfect shadows, film 2's white background and white balance unreal, and a phone that does not look like a real iPhone. He wanted it to look like a marketing agency's work, and allowed any other way of making the videos. No 3D software is installed on this Mac; installing Blender and rebuilding both films there was judged too slow before the expo, so the agent kept the films' choreography and changed how they are lit and rendered, and replaced the food with photo scans where they exist.
- Changed: `expo_display/assets/` with CC0 Poly Haven assets (credits in `assets/CREDITS.md`): a photo-scanned banana (film 2) and pomegranate (film 1's rind, now whole and crown up), and two photo-studio HDRIs that light and reflect in both films. `src/cinema.js`: film-quality frames as the average of many renders with motion blur (180° shutter), depth of field (focus on the subject: the phone in the link shot, the seeds while they form 88), soft area lights, sub-pixel smoothing, all in linear light and tone-mapped once. Film 2: a real cyclorama floor and wall instead of a painted background, a softbox key and a sky light sampled round the room for soft shading under things, an iPhone 15 Pro to its real proportions (titanium frame, front glass, Dynamic Island, buttons, three-lens camera plateau, status bar without a battery), chicken skin with pores, roast colour and shine. Film 1: the scan, studio-captured reflections, soft lights, and the glass rind fading while the seeds form the numbers. `render_video.mjs` renders film quality (`SAMPLES`, default 32), saving frames in chunks to `dist/frames-*`, each chunk in a fresh browser, and carries on after a browser crash (the first long render died at 44.8 s and 0.4 s of the two films); `screenshots.mjs` takes `SAMPLES`. New `Miqdar-Expo-Video.html` player (both MP4s one after the other, full screen) and its `.bat`; `run_display.sh video`. Live pages kept as a backup; they now carry the scans and studio light too (16 MB each).
- Tested: about 40 film-quality frames looked at across both films in six rounds. Found and fixed that way: the accumulation cleared between samples (ghostly picture), additive layers counting twice in the average (the glass rind too bright), the 88 out of focus, the phone out of focus, "+0 g" while the chicken fell, the summary card over the chips, the pomegranate reading as an apple from above. Render time on this M1: about 0.35 s a frame at 1080 × 1920 with 32 samples.
- Not tested / risks: the final MP4s at 1440 × 2560 and 48 samples were still rendering at the time of this entry (see the next note). Biscuits, rice, chicken and salad are still modelled in code: Poly Haven has no scans of them. Not seen on the real monitor or a Windows PC. Abdullah has not seen the new look.
- Next: Abdullah plays `./expo_display/run_display.sh video` full screen.

### 2026-12-04: A second expo film, white, with different content (commit 271d7b8)
- Decided: Abdullah watched film 1 and asked for another one "on the same level with different content", smooth and eye-catching. The agent chose a white film (the design system's light theme), so the two films alternate black and white, and built it around two more real readings from the real scale rather than invented food numbers.
- Changed: new `expo_display/src/film2/`. Acts: a cold open asking which of a banana and an orange biscuit has more calories; both weighed on the scale (185 g, 107 kcal; 34 g, 146 kcal); coins dropping into columns of calories in 100 g (58 and 429, worked out from the readings; "more than 7 times"); kabsa rice poured grain by grain (1,700 grains, raisins, almonds), a chicken piece and salad slices, each addition with a green ring for the 5 s at rest and only the added grams, then one request for the whole meal; the touchscreen's Link a Phone QR, a phone scanning it and rising far away on a green line with the live weight; an hour dial round the scale, the sun going round 06:00 to 23:00 with the arm's shadow as the hand, breakfast logged, a lunch reminder at 14:00 because lunch is not logged, no dinner reminder at 22:00 because dinner is; the logo in black and green and the call to try it. The plate's weights are examples and it shows no calories; the QR holds no link. `screen.js` gained app.py's link screen and a result without nutrient tiles (the banana's other values are not on record). `main.js` plays film 1, 2 or both; `build.mjs` writes `Miqdar-Expo.html`, `-2.html` and `-Both.html` with a `.bat` each; `run_display.sh` takes `2` or `both`; `render_video.mjs` takes the page. Film 1's overlay helpers are exported for reuse; film 1 itself is unchanged.
- Tested: about 60 moments of film 2 drawn in Chrome and looked at over five rounds, including every act change, the loop seam (black at 91.7 and 0) and the both-films page at the switch each way (99.9, 100.3, 191.95). Found and fixed that way: the scale's touchscreen covering the numbers in the weighing and plate shots (camera moved; a white fade under the plate's numbers), the headline over the 429 column, the arm's top peeking into the opening, the headline over the food in the link shot, the phone over the brand, the power cable reading as a clock hand on the dial, the touchscreen showing the plate's weight a frame late, a chicken that looked like a finger. Film 1 checked again at 46, 68.5 and 93. Drawing cost on this M1: 4 to 10 ms a frame at 1440 × 2560, 8 to 17 ms at 4K (the rice pour is the heaviest; its grains were lightened after).
- Not tested / risks: not on the real monitor, the expo computer or Windows; nobody has watched it in real time, so pacing is judged from stills. Abdullah has not seen film 2 or read its Arabic. The 5 s at rest is shown faster than real time (about 2.2 s of film), as editing.
- Next: Abdullah watches `./expo_display/run_display.sh both` full screen and says what to change.

### 2026-12-04: Getting Started, one question a page (commit d47e3ab; issue #53, allergies in #54)
- Decided: see Decisions, 2026-12-04. Built straight away without /to-spec or tickets because the expo is tomorrow; he asked mid-task and was told so.
- Changed: new `mobile/lib/ui/getting_started/` (`getting_started_flow.dart`, `pickers.dart`: `MeasureRuler`, `NumberWheel`, `PaceSlider`, `OptionCard`) and `ui/widgets/rolling_number.dart` (digits roll column by column, no bounce). Splash and Welcome open it whenever `needsBodyProfile`; `BodyProfileScreen` stays for Profile. Model: `PaceGuide` (lose 0.25 to 1% of weight a week, 0.5 to 1% recommended, starts at 0.75%; gain 0.1 to 0.5%, 0.25 to 0.5% recommended; steps of 0.05 kg), `BodyProfile.maxPaceKg` (1% of weight, never below the old 0.5 kg), `goalBreakdown` (the steps behind `suggestGoals`, which now uses it), `reachDate`, `TypicalBody` (Saudi starting values). Controller: Skip in every build, `offersGettingStarted` (Home's "Set your daily goal" card), `fillFromHealth`. `HealthSync.readBodyBasics` reads sex, birth year, height and the latest weight; Health permission now also asks for height, sex and birth date. Reminders are now single notifications for 14 days ahead, rescheduled when today's meals change, and a meal already logged today is skipped (all reminders, not only the new ones); `ReminderSettings.gettingStarted` is lunch 14:00 and dinner 22:00. Icon font: chair, walk, run, fitness, construction, trending down/flat/up, male, female, cake, height, monitor weight, pregnant woman (from the Material Symbols source; existing code points unchanged). Docs: `docs/ONBOARDING_UX.md` (principles, sources, limits), `APP_SCREENS.md`, `DESIGN.md` Motion.
- Found and fixed while testing: Welcome's route re-asked `needsBodyProfile` on every rebuild, so saving the goal swapped the flow for Home before the scale and reminder pages (a regression test in `getting_started_test.dart` fails on the old code); tapping a diabetes answer threw (a Future returned inside setState); the big number and the Apple Health label could overflow on narrow phones; a pace stored as 0.6000000000000001; the reach date one day late; a ruler fling crossed most of the tape.
- Tested: his iPhone 16 Pro simulator rebuilt with his data (it opens on Welcome because the First Launch showcase is active there), screenshot looked at, app closed afterwards. `flutter analyze`; 345 unit tests, new: `getting_started_test.dart` (walk with the starting values saves the profile and the calculated goal; Skip; the target ruler's limits; Apple Health filling in and still waiting; Health refused; from Welcome the scale page still follows), pace guide, goal breakdown and reach date in `body_profile_test.dart`, the reminder skip in `daily_use_test.dart`. Pages rendered with Thmanyah in English light and Arabic dark and looked at. A temporary tour on the throwaway simulator "Miqdar Welcome Demo", filmed, splash to Home, in English light and Arabic dark; frames looked at. Temporary files deleted.
- Not tested / risks: no real iPhone (haptics, the ruler under a real finger, Apple Health with real data, a reminder actually delivered and skipped). The decision of 2026-11-04 that the profile is required in release builds is replaced: Skip now works in every build. Fill In from Apple Health has run only against a fake. Reminders now stop if the app is not opened for 14 days. The expo build on his iPhone is his to make (`./run_iphone.sh`). Home's card and the diabetes-details and carb pages were not looked at on the simulator.
- Next: after the expo, allergies (open decision 5). Watch whether people at the expo understand the ruler without help.

### 2026-12-04: The expo film rebuilt as a 3D product film around the real scale (commit 90b9d8e; no app change)
- Decided: Abdullah judged the first version "AI slop": the stock food photos were cropped oddly, the placing looked off, and it was not the piece of art he imagined. He sent three photos of the real scale with a pomegranate on it, showing a real result, and asked for something like a motion piece by a startup that raised $50 million: 3D, eye-catching, playing with the ideas, thinking beyond what he says. He offered his PC for rendering if needed.
- Changed: `expo_display/` rebuilt (the stock photos, their credits and the crop script are gone). The scale is modelled in 3D from his photos (`src/models.js`): white body from its side profile, sloped front with the touchscreen, round plate, camera arm, vents, cable; its touchscreen is drawn like `app.py`'s (`src/screen.js`) and goes through Weigh, Analyzing and the result. Nine acts, 100 s: logo; the name as a dictionary entry; the scale revealed by light; an X-ray with its parts named; 01 Weigh it (a pomegranate drops, 211 g settles); 02 See it (the scale camera's own view, with a viewfinder and the label); 03 Know it (the rind turns to glass for "only the part you eat is counted", the seeds form 88 kcal and then carbs, sugar, protein and fat bars by grams); Gulf dishes in moving type, diabetes, Ramadan, the doctor's report; the scale turning under the logo with "Try it now". The only food numbers are the real reading from his photos. Drawn straight to the screen, without a post-processing chain, which cost about 20 ms a frame on the M1; the vignette and grain are in the page.
- Tested: about 120 moments drawn in Chrome and looked at across eight rounds, including every act change and the loop's seam (the last 0.4 s and the first frame are black, max brightness 1 of 255). Bugs found and fixed that way: seeds placed twice (they floated above the scale), only 71 seeds made, stray seeds in other acts, overexposed lights, the logo's camera light burning out the scale, text on the white body (a dark scrim now), text over the arm, the CTA size overridden. Drawing cost on this M1: 6 to 10 ms a frame at 1440 × 2560, 8 to 18 ms at 4K. The MP4 rendered (100 s, 1080 × 1920, 30 fps, 75 MB, about 12 minutes); seven frames from it looked at.
- Not tested / risks: not on the real monitor, the expo computer or a Windows PC; nobody has watched it in real time, so pacing is judged from stills. The 3D scale is built by eye from three photos, not from his CAD files, so proportions are close but not exact. The Arabic text was written by the agent. Gulf dish names in the moving type were chosen by the agent.
- Next: Abdullah watches it full screen and says what to change. If he has the scale's CAD files, the model could be replaced with the real shape.

### 2026-12-04: A looping film for the expo's upright monitor (commit c5f4b89; no app change)
- Decided: Abdullah will stand a 27-inch monitor upright at the expo and asked for something "like a video" that catches people walking past: the logo, the branding and design, animations and 3D explaining the app, not the app's own screens, "the best group in the hall". He pointed to sceneai.art (its prompts are behind a paywall and loaded by script, so none could be read or used) and to two tweets listing motion repositories and skills. The agent built it with three.js and its own timeline, and renders the same film to an MP4 itself, instead of installing skills from the tweets' cut-off links, which cannot be checked.
- Changed: new `expo_display/`. `src/world.js` (three.js): the logo extruded in 3D from the app's own vector paths (`tools/extract_logo.py`), lit from the dark, the star falling into the bowl; a 3D scale and plate; the saleeg photo tilting onto the plate; 17,000 particles taken from the photo that come apart and back; a mixed plate with the resting rings; a turning ring of eight Gulf dishes. `src/overlay.js`: every line in Arabic and English (Arabic wipes from the right, English from the left), the weight in locked digits settling like a real reading, the result, diabetes, Ramadan and doctor's report scenes, the call to try the scale, photo credits. Everything is a function of the time `t`, with shared moments in `K` (`anim.js`), so any moment can be shown again exactly. `tools/build.mjs` makes one self-contained `dist/Miqdar-Expo.html` (photos and Thmanyah embedded; git ignores `dist/`), plus a Windows launcher; `run_display.sh` opens it on this Mac and keeps it awake; `tools/screenshots.mjs` and `tools/render_video.mjs` draw chosen moments and the MP4. Eight CC0, public domain and CC BY-SA photos from Wikimedia Commons, cropped by `tools/prepare_photos.py`, credited in `photos/CREDITS.md` and on screen. Numbers shown are real or plainly illustrative: saleeg 240 g, 336 kcal (real Gemini's answer for a saleeg photo in the 2026-11-04 and 2026-11-05 test runs on the simulated scale, not this photo), about 3 s (measured on the iPhone), the 45 g carb number; the mixed plate shows weights only. `docs/EXPO_DISPLAY.md` explains running and changing it.
- Tested: about 70 moments drawn in Chrome and looked at, including every scene change and the loop's seam; that found and fixed the logo not fading to black (scene light), the first scale staying invisible in the mixed-plate scene, the dishes cutting into the plate's rim, the particle cloud and wrapped headlines covering text, the ring cut off, and captions overlapping. No page errors. Drawing cost on this M1, forced to finish each frame: about 4 ms at 1440 × 2560 and 8 ms at 4K (60 fps needs under 16.7 ms). The MP4 rendered (80 s, 1080 × 1920, 30 fps, 29 MB, about 9 minutes to make); seven frames from it looked at.
- Not tested / risks: not on the real upright monitor, a Windows PC, or the expo computer; `Start-Miqdar-Expo.bat` has never run. The live frame rate in a real full-screen window was not measured (Chrome windows opened by the test tool were held at 30 fps whatever the size). Nobody has watched it in real time yet, so pacing is judged from stills. The Arabic text was written by the agent and not yet read by Abdullah.
- Next: Abdullah watches it full screen (`./expo_display/run_display.sh`) and says what to change; run it once on the expo computer and monitor a day before.

### 2026-12-04: The real scale online through Supabase; TestFlight build ready to upload (commits 32635d3 and the next one)
- Decided: Abdullah has the scale again and asked for everything to be prepared so that connecting it is one step, then for the app to be made ready for TestFlight and published, with time to spare. He then put the scale and the Mac on the same hotspot.
- Changed: registered the real scale `miqdar-1` in Supabase; its login is in `supabase/scale_miqdar-1.env` on the Mac (ignored by git; kept out of the root so the Mac's simulated scale keeps `mac-sim`) and in `~/Miqdar/scale_cloud.env` on the Pi, which `start_scale_app.sh` now reads. New `put_scale_online.sh` (Mac): refuses unpushed scale code, finds the Pi, copies the login, stashes the Pi's own database change, pulls, runs `install_pi_desktop.sh`, restarts the scale on the touchscreen and reports its mode, sensor, link state and code. `install_pi_desktop.sh` skips apt when `sudo` needs a password and there is no terminal, and installs `websockets` and `qrcode` with pip instead. `run_iphone.sh` leaves out the Sign in with Apple entitlement for the run (and puts it back) when the project's team is a free Personal Team. TestFlight: `ITSAppUsesNonExemptEncryption` false; a privacy manifest (`PrivacyInfo.xcprivacy`, no tracking; photos, user id, name and email for app function; UserDefaults CA92.1) added to the Runner target; `release_testflight.sh` (paid team from Xcode's settings, sets it in the project, analyze and tests, release build with only the Supabase settings, refuses to upload if a Google-style key or the .env Gemini key is in the app, uploads with `xcodebuild -exportArchive`, build number = commit count); `docs/TESTFLIGHT.md` with the App Store Connect steps and text to paste; `docs/PRIVACY_POLICY.md` for Apple's privacy policy URL. Privacy & Data's scale row now says a scale linked over the internet sends its weight and photos through Miqdar's server, which deletes photos after about a day while the scale is on (this was missing since #47).
- Tested: `put_scale_online.sh` against the real Pi, first run: Pi at 32635d3, pip installed websockets 17.4 and qrcode, the scale restarted in real mode, sensor ok, 0 g, the bridge signed in as miqdar-1 and connected, a pairing code shown; a screenshot of the touchscreen (grim) shows Link a Phone. Its check step was first run against the simulated scale, which found the Mac picking up the real scale's login (fixed by moving the file). `./release_testflight.sh` stops at the team check as intended. A copy with signing off and a fixed team: analyze and all tests passed, release archive built (1.1.0 build 135), no key inside, the Supabase address inside, `PrivacyInfo.xcprivacy` and the encryption flag in the app. The free-team check reads Xcode's settings correctly.
- Not tested / risks: no phone has linked to the real scale yet; his iPhone read as unavailable to Xcode, so the new build is not on it. Nothing uploaded: Xcode has no paid team. The signed export and the upload step have never run. The Google button may draw a remark in Beta App Review as an unfinished feature. Gemini's free plan (about 20 requests a day per model) cannot serve an expo; billing is open decision 2. The touchscreen's QR was not scanned by a real camera.
- Next: install the app on his iPhone (`./run_iphone.sh` with the phone unlocked and on the hotspot or cable), link by QR, weigh real food (with his OK for the Gemini request; this also closes #50), time it, and record it for #52. When the paid team appears: `docs/TESTFLIGHT.md` steps 2 to 5.

### 2026-12-03: Gemini through Miqdar's server; zero-calorie foods fixed (ticket #50, open)
- Decided: Abdullah asked that the Gemini prompting and analysis stay at a good standard with the backend, with freedom to improve. The prompts, schemas, model order, low thinking, photo shrinking and warm-up were reviewed and kept as they are; the relay passes the same request through.
- Changed: Edge Function `supabase/functions/gemini`: checks the session itself (project signing keys via JWKS, else asks Auth; deployed with no gateway JWT check), allows only the app's three models, takes one from a daily allowance (`public.gemini_take`: 60 a person, 2,000 in all, UTC days, both settable as secrets; table `gemini_usage`, service role only), forwards to Google with the key and returns Google's status and body unchanged; GET only wakes it. Its own refusals use Google's error shape with MIQDAR_* statuses. App: `GeminiRelay` (`gemini_relay.dart`) is used whenever the build has Supabase: the request goes as `{"model", "request"}` with the phone's session (`supabase_session.dart`, anonymous when needed; the scale link uses it too); a daily-limit refusal stops at once with the server's message instead of trying other models; no key on the server says so; offline says the server could not be reached; warm-up GETs the function. `run_simulator.sh` and `run_iphone.sh` no longer build the key in when .env has the Supabase settings. Privacy & Data says photos pass through Miqdar's server, which keeps none and counts requests. Fixed a real fault found in the review: the plausibility check rejected 0 kcal, so water, black coffee, plain tea and diet drinks failed, and showed as unidentified on a plate; 0 kcal is now accepted when protein, carbs and fat are near 0.
- Tested: 331 app tests, 10 new in `gemini_relay_test.dart` (request shape and headers, no key sent, model fallback, retry without thinking, daily limit stops after one call, no-key, offline, warm-up, water accepted, 0 kcal with carbs refused, black coffee on a plate). `gemini_take` against the real database: 2 allowed then `user_limit`, a total cap refused, a phone calling it directly refused (403), counts removed with the user. The IPv4 connection trick works against the Supabase host (TLS fine). A release build made without the key (`flutter build ios --release --no-codesign`) contains neither the key nor any Google-style key; the relay address is in it.
- Not tested / risks: the function is NOT deployed: `supabase secrets set` and `functions deploy` need the owner's confirmation, which this agent was not allowed to give. No real request through it yet, so its timing is unknown: each model attempt now also crosses to Singapore and back, and the 8 s per-model limit was not changed. Temperature stays 0.1 although Google advises 1.0 for Gemini 3 models; not changed without measuring. Until it is deployed, builds from the updated scripts cannot analyse food.
- Next: Abdullah runs `./supabase/deploy_gemini.sh`; then one real analysis through the relay, with his OK for the free quota, timed; close #50.

### 2026-12-03: Link a phone by QR code (ticket #49)
- Changed: the bridge keeps a usable pairing code (`PairCodes`: a new one near expiry and after every claim, since a claim uses it up) and reports it every 2 s to app.py at the new local-only `POST /scale/cloud/state`, whose answer carries the touchscreen's Release Phone back to the bridge, which then releases the claim. The touchscreen: "Link a Phone" (or "Phone linked") replaces the address line on the weigh screen while the bridge reports; a new `link` screen draws the QR (`miqdar://link?scale=<id>&code=<code>`, qrcode package, apt `python3-qrcode` on the Pi; without it only the typed code shows) with steps and the code in two groups, and keeps the QR while a phone is linked, with Release Phone, so the next visitor can take over. App: `ScaleLinkCode` parses the QR or the typed values; `ui/link_scale_screen.dart` scans with `mobile_scanner` (QR only), falls back to Type the Code, and explains expired, network and unavailable failures; Devices has Link a Scale under Try Again; the scale bar's Tap to connect leads there. The `miqdar://` scheme is registered (`CFBundleURLTypes`, `FlutterDeepLinkingEnabled` false) and `app_links` opens Link a Scale with the code, so the iPhone Camera app can link too (opened after the splash). `miqdarNavigatorKey`/`miqdarMessengerKey` in app.dart. Camera permission text now covers barcodes and the scale's code. `GET /scale/cloud/state` (local) for tests; `docs/API.md` updated. The bridge now logs when Supabase closes a quiet connection (every ~5 min without a phone; it reconnects at once).
- Tested: 82 Python tests (4 new for codes, 6 in `test_scale_link_screen.py`); 321 app tests (8 new in `link_scale_test.dart`; it caught the code sheet reading a stale value, fixed by reading the fields on tap). The touchscreen's link screens rendered on the Mac and looked at; Apple's QR detector read the drawn QR as the exact link. `link_scale_flow_test` on the throwaway simulator against the real project: Tap to connect > Link a Scale > Type the Code linked and the scale was online 3.3 s after tapping Link (5.3 s on the first run); the bridge made a new code after the claim; Unlink released it. Screenshots of Devices before and after and Link a Scale looked at.
- Not tested / risks: the camera scan and the Camera-app link on a real iPhone; the QR on the physical touchscreen; Release Phone tapped for real (unit tested only). Arabic and dark not looked at. The camera-unavailable message was moved above the scan frame after the screenshots; not looked at again. Android has no `miqdar://` intent filter.
- Next: #50.

### 2026-12-03: The app reaches the scale through Supabase (ticket #48)
- Changed: `services/cloud_scale.dart`. `ScaleCloud` claims, releases and finds this phone's claim (signs in anonymously only when linking, never at launch); `CloudScaleLink` answers exactly as the scale's address does: same paths and JSON, live status from the last pushed "live" (offline after 3 s), requests resent with the same id at 3 s and 8 s, and every `image_path` downloaded back into `image_base64` (cached, 8 photos). `ApiService` sends every scale call through `_scaleGet`/`_scalePost`, which use the link when set (`cloudScale`) and HTTP otherwise; the controller and screens are unchanged. New messages: "The scale is not online..." and "...its app is not running". Controller: `linkScale(scaleId, code)`, `unlinkScale()`, the link reopened at launch from `scale_my_claim`, and after 3 s of silence it asks whether it still holds the scale: if not, it lets go and says "This phone is no longer linked to the scale" (`scaleTakenByAnotherPhone`). Devices shows "Linked over the internet" with Unlink, and connection steps that do not mention the same Wi-Fi. `main.dart` starts `ScaleCloud.shared`. Dart's Realtime client wraps a broadcast differently from the Python one; requests are sent as `{'payload': {...}}` so the bridge reads them.
- Tested: `flutter analyze`; 313 unit tests, 15 new in `cloud_scale_test.dart` (fake channel that answers like the bridge: live fresh and stale, photos restored and downloaded once, resend with the same id, timeout, Capture, plate errors, plate photo, Zero, offline message, link, wrong code, unjoinable channel, unlink, takeover, scale merely off). `cloud_scale_flow_test` on the throwaway simulator against the real project, the simulated scale and its bridge, with the app's address pointed at nothing: linked, live weight, Zero, automatic detection recorded 200 g and 32 g with both photos, plate cancelled, Capture returned a 277 KB photo, unlinked; passed, screenshot of Add Meal looked at. The live 200 g appeared 1.6 s after placing it. No Gemini request.
- Not tested / risks: no real iPhone, no real scale. The Devices card was not looked at (no QR yet to link from the UI); not in Arabic or dark. Signing in with Apple while an anonymous phone holds a scale replaces the session, so the link is lost and must be made again; linking the identity instead is possible later. A scale switched off looks the same as a slow network for 3 s.
- Next: #49.

### 2026-12-03: The cloud bridge on the scale (ticket #47)
- Decided: Abdullah asked to start the bridge while Apple approves his membership, and asked whether the scale must share the phone's hotspot: no, it only needs internet. He also asked that the Gemini prompting and analysis stay at a good standard now that a backend is coming; the bridge does not touch Gemini (the phone still analyses), and #50 will move Gemini behind a server function with the prompts, model order, photo shrinking, low thinking and warm-up kept and tested.
- Changed: `cloud_bridge.py` at the root. It signs in as the scale's Supabase user, checks the claim every 2 s, joins `scale:<id>:<session>` only while a phone holds the scale, sends `/scale/live` as "live" every 500 ms, answers "request" messages for the app's scale routes only (simulation routes only with `--mock`), moves every `image_base64` into the bucket (no-store, named by content hash) and answers with `image_path`, runs a repeated request id once, rejoins after a dropped connection, and deletes photos older than a day every hour. Standard library plus `websockets` (asyncio API, works with the Pi's apt `python3-websockets`, now in `install_pi_desktop.sh`). `start_scale_app.sh` starts it when `.env` has `MIQDAR_SCALE_ID`; it watches app.py's PID and stops with it; `MIQDAR_CLOUD=0` turns it off; log `/tmp/miqdar_bridge.log`. Message format at the top of `cloud_bridge.py`.
- Tested: 19 new unit tests (`backend/tests/test_cloud_bridge.py`), 71 Python tests in all pass. `supabase/check_bridge.py` against the real project with the simulated scale and bridge on this Mac, all checks passed: live status every 478 ms; pretend food 466 ms and Zero 424 ms round trip; Capture 3.1 s with a photo path; photo download 277 KB in 1.05 s; phone B blocked from the photo; a non-app route refused; first live status 3.1 s after linking and 3.3 s after a takeover; the old phone gets nothing and is not answered; quiet after release. Started through `start_scale_app.sh --headless --mock`, and stopped when app.py stopped.
- Not tested / risks: not on the Pi (Python 3.11 and Debian's older websockets are expected to work, unchecked). The ~0.45 s per command comes partly from the Singapore region; the real-scale test (#52) decides whether to move it. No pairing code is shown on the scale yet (#49); tests make it with the scale's login.
- Next: #48, the app reaches the scale through Supabase.

### 2026-12-03: Sign in with Apple, through Supabase
- Decided: Abdullah first asked for Google and Apple buttons that only show a message saying the app is on TestFlight and "for your data safety" requires signing in without them. That wording was declined as a false reason (the honesty rule). He then chose to build real Sign in with Apple now; the Google button stays, with an honest "coming with the App Store release" notice.
- Changed: Welcome's Sign Up and Log In open a sheet (`ui/widgets/account_sheet.dart`): Continue with Apple (real), Continue with Google (notice with a TestFlight beta tag), Continue without an account. `services/account_service.dart`: native Apple sign-in with a hashed nonce, then Supabase `signInWithIdToken`; Apple's name is kept on first sign-in; builds without the Supabase settings show Apple as unavailable. Profile has an Account group: Sign in with Apple, or Signed in with Apple, Sign Out and Delete Account (Apple requires in-app deletion); deleting keeps the diary on the phone. Privacy & Data says what the account keeps. Supabase: Apple provider on, client id = the bundle id; migration `delete_my_account()`. Runner entitlement `com.apple.developer.applesignin`. `run_simulator.sh` and `run_iphone.sh` pass `SUPABASE_URL` and `SUPABASE_PUBLISHABLE_KEY` from `.env`. Packages: supabase_flutter, sign_in_with_apple (also draws the Apple logo), flutter_svg (Google's G), crypto.
- Tested: `flutter analyze`; 298 unit tests, 10 new in `account_test.dart` (fake account service: sign in, cancel, failure messages, unavailable build, sign out, delete and failed delete; the sheet in English and Arabic). `delete_my_account` against the real project with an anonymous user (deleted; refused when not signed in). A temporary tour on the throwaway simulator, screenshots looked at: the sheet in English and Arabic, the Google notice, Profile's Account group in English light. His simulator rebuilt with his data (6 meals, onboarded); it opens on Welcome because the First Launch showcase is active, not because data was lost. App closed afterwards.
- Not tested / risks: NO real Apple sign-in has run: the simulator has no Apple ID, and Xcode still sees only his free Personal Team (4356Y5FG26), which cannot sign the Apple sign-in capability, so `./run_iphone.sh` will fail until Xcode has the paid team. Profile's account rows not looked at in Arabic or dark. Before the App Store (not TestFlight), Apple also requires revoking the Apple token when an account is deleted; that needs a Sign in with Apple key (.p8) and is not built. The first `flutter test` build after adding packages failed with "Runner.app not found"; the retry passed.
- Next: Abdullah refreshes Xcode's account (Settings → Accounts) once Apple's approval email arrives; then switch `DEVELOPMENT_TEAM` to the paid team, run `./run_iphone.sh` and try Sign in with Apple on the iPhone.

### 2026-12-03: Supabase tables, access rules and anonymous sign-in (ticket #46)
- Decided: Abdullah asked mid-task whether real Google and Apple login would delay the plan. Answer: about one day (Apple requires Sign in with Apple when Google login is offered, and in-app account deletion); advised after the expo, because the diary stays on the phone and anonymous phones can be upgraded to real accounts later. He has not decided.
- Changed: `supabase/` with config and two migrations, applied to the project. Tables `scales` and `scale_claims`, reached only through functions: the scale makes a single-use 10-minute QR code; a phone claims with it; a newer claim takes over. Each claim gets a new random session, and the Realtime channel is `scale:<id>:<session>`, because Realtime checks access only at join: a phone that lost the scale is left on a dead channel. Private bucket `scale-photos/<id>/<session>/`, written by the scale, read by the holder. Anonymous sign-in on, 300 an hour per address. `register_scale.py` registered `mac-sim`; its login is in the Mac's `.env`.
- Careful: new Supabase projects grant no table rights, not even to the admin role (second migration). Storage caches a phone's download for an hour by default, so a phone that lost the scale could re-download a photo it already had: the bridge must upload with `cache-control: no-store`. `config.jsonc` was matched to the hosted settings before pushing; see Commands.
- Tested: `check_access.py` against the real project, three runs, all checks passed: codes, single use, takeover, channel joins and refusals, a message from phone to scale, photo access before and after takeover, release. On the very first run, the holder's first channel join was refused once, not reproduced in 3 later runs or 3 retries: probably Realtime's cold start; joins must retry.
- Not tested / risks: no bridge or app code yet. No limit on how fast a phone may try codes (10 hex characters, valid 10 minutes, so guessing is impractical). Old photos are not cleaned yet; the bridge (#47) does it.
- Next: #47, the bridge.

### 2026-12-03: Plan for the scale over the internet, Supabase and TestFlight (no code changed)
- Decided: Abdullah wants visitors at an expo to install the app from TestFlight, link their own phone to the scale and use it from any network, with no shared hotspot. He asked first whether a Supabase backend fits in 1 to 1.5 days; the answer was about 3 days of building plus Apple's waiting time, with the diary staying on the phone and no real accounts (anonymous sign-in). He enrolled in the paid Apple Developer Program (Individual) and created the Supabase project "Miqdar" (region ap-southeast-1, Singapore). The scale is not with him now, so everything is built and tested on the simulated scale first.
- Changed: spec published as issue #45, tickets #46 to #52. Design: a bridge (`cloud_bridge.py`) on the Pi passes the app's existing requests through Supabase Realtime to the local API, so the scale code is unchanged; photos through a private Storage bucket; QR linking, one phone at a time; Gemini through a Supabase Edge Function so release builds hold no key. The Supabase command-line tool runs through `npx supabase@3.5.0`, because Homebrew refuses to install with this Mac's outdated Command Line Tools; it is logged in to his account.
- Tested: nothing to run. The project, its organization and its public keys were listed through the CLI; the secret keys were not read.
- Next: ticket #46. `supabase link` and `db push` need the database password: Abdullah adds it to `.env` as `SUPABASE_DB_PASSWORD`. Turn on Gemini billing with a cap before the expo.

### 2026-11-26: Context for the Third Design Notebook (no code changed)
- Decided: Abdullah asked for one file with every change since his first and second design notebooks, to give an AI model that will write the third; not the notebook itself. Mid-task he asked for no dates in the file, so he can place the work in his own meeting schedule, and for nothing describing the first two notebooks.
- Changed: added `docs/NOTEBOOK_3_CONTEXT.md` and listed it in `docs/README.md`. It covers the whole period, including the design system that Report 3 left out: the work in five undated phases, decisions with reasons, the system, 42 engineering problems, measured results with their limits, requirement status, testing, numbers and suggested figures. A section for the team to fill in holds meetings, coach feedback, mechanical and electrical work and who did what, which the code cannot know. Names and the student ID are left out because the repository is public.
- Tested: nothing to run. Counts from `git log`, `gh issue list`, `wc` and grep (124 commits since 12 October, 288 app tests, 52 Python, 6 end-to-end, database v12).
- Next: if formal trials are run before the notebook is written, add their results to section 11.

### 2026-11-19: Poster context for an AI poster tool (no code changed)
- Decided: Abdullah asked for a small Markdown file of context about his ICS (software) work only, for an AI tool that will write and design the poster; he will add photos of the scale and of the phone's result screen. The file gives facts, not poster text.
- Changed: added `docs/POSTER_CONTEXT.md` and listed it in `docs/README.md`. It states only measured results (real-scale connection, the 34 g biscuit, about 3 s photo to result on the iPhone) and tells the tool not to invent an accuracy figure or use the placeholder benchmarks.
- Tested: nothing to run; facts taken from these notes and the code (model list in `gemini_service.dart`, about 280 unit tests).
- Next: if accuracy trials are run before the poster is printed, add the real result to that file.
- Later the same day: Abdullah found it dry and full of "do not" rules, deleted parts, and asked for it to show off the 16 weeks of work, the specifications met and the main features, without listing every one. Rewritten as a showcase: problem, approach, architecture, engineering highlights, a specifications table, the work in numbers (about 24,000 lines of Dart, 2,400 of Python on the scale, 44 issues, 125+ commits, counted with `wc` and `gh`). The rules section is gone. The accuracy specifications are described by how the design addresses them, with no percentage, because none has been measured.

### 2026-11-17: Architecture review (no code changed)
- Decided: Abdullah ran `/improve-codebase-architecture`. The review was read-only; the report was an HTML page in a temporary folder, not kept in the repository. He has not yet chosen a candidate.
- Found, eight candidates in order: (1) one scale module that returns typed values in place of the raw maps from `ApiService`, with one shared fake scale for tests (six hand-written fakes exist today); (2) capture, plate and automatic detection in `MiqdarController` as one state machine (four of the logged capture bugs lived there; about 200 public members on the controller); (3) one meal draft module in place of `RecognitionResult`, where a plate is stored three ways; (4) one pure daily-limits module (the answer is spread over seven files); (5) food identification behind one interface with a fake; (6) one typed settings module (about 20 raw keys in 3 files); (7) Ramadan periods, the diary day and meal types moved off the controller; (8) a session object inside `app.py`. Recommended first: 1, then 2. Already deep, leave alone: `GeminiNutritionService`, `FastHttp`, the barcode reader, health sync and reminder seams, the report and summary functions, database migrations.
- Found on the way, read from code and NOT run: (a) the `meals` table stores no values label, and `_mealFromRow` in `local_database.dart` rebuilds it from the first food's id prefix. After a restart, a plate whose first food is from the food list and whose later food is a Gemini estimate would read as typical values, not an estimate, and a hand-entered food would lose "entered by you". `mixed_plate_test.dart` checks only the meal in memory. This would break the rule that Gemini values are labelled as estimates. (b) In Ramadan mode with a suggested carb plan, `controller.carbTargetFor` hides the per-meal carb number on screen while `alertContextFor` still feeds `diabetes.carbTargetFor` to the red warning.
- Tested: nothing run. Counts came from grep; a sample was checked by hand.
- Next: Abdullah picks a candidate; then confirm (a) with a test that saves a plate and reads it back from a real database file, and fix it with a column and a migration.

### 2026-11-15: The real cause of the 30 s: connecting to Google from the iPhone; and one capture asked Gemini twice
- Decided: after the first speed fix Abdullah still saw about 30 s on his iPhone and asked for an immediate fix.
- Found, from timing lines read live from his iPhone (`flutter run --profile`, resident): barcode check 0.1 s; each Gemini model "timed out" at 8 s three times, then the first model answered in 2.2 s (26 s in all). Gemini itself was fast; opening the connection from the iPhone, which is itself the hotspot, took about 24 s, and the HTTP client dropped idle connections after 15 s, so every meal paid it again. The Mac simulator, behind the same hotspot, did not.
- Changed: new `mobile/lib/services/fast_http.dart`: Gemini's HTTP client looks up the IPv4 address and connects to it (TLS still checks Google's certificate; falls back to a normal connection if the lookup fails), keeps idle connections 3 minutes, and `GeminiNutritionService.warmUp()` opens a connection ahead of time with a key-less GET to the host root, at most once a minute (no key, no quota): at app start, when food is on the scale on Add Meal, and when a capture starts. The barcode check now gets 0.4 s head start and then runs beside Gemini, so it can never delay the answer; cleanup no longer blocks. Timing lines `[Miqdar timing]` go to the log.
- Found and fixed: one Capture on the phone made two Gemini requests: the live poll saw the new photo and downloaded it while the Capture reply started the analysis, and the poll did not check again after its download. It now does; pausing automatic detection after a capture moved into `_ingestCaptureEvent`, so every path does it.
- Tested: the IPv4 client against the real Google host with no key (403 as expected, TLS fine, 0.1 s to connect). `flutter analyze`; 288 unit tests, new: `one_capture_one_request_test.dart` (failed with 2 requests before the fix, 1 after), slow-barcode tests in `scale_barcode_test.dart`; tests now count only real `:generateContent` requests, not warm-ups. On his iPhone, two real captures: 2.8 s and 3.1 s from photo to answer (was 26 to 32 s); warm-up 0.4 s.
- Not tested / risks: the double-request fix was installed after those two captures; check the next capture shows one "Gemini ... ms" line. On a network where IPv4 is the slow path this choice would be wrong; none seen.

### 2026-11-15: Faster results: smaller photos to Gemini, low thinking, shorter barcode wait
- Decided: Abdullah said results took more than 12 s and asked for a fast fix that breaks nothing, on his phone, the Mac and the scale.
- Found: the Pi's log showed about 2 s from photo to the phone having it, then 28 s and 32 s until the phone posted its result: the phone side (barcode check, then Gemini). The phone sent the scale's full 1280 x 960 photos (350 to 420 KB) to Google over the hotspot, asked Gemini with its default thinking, and waited up to 4 s for the barcode check first.
- Changed (`gemini_service.dart`, `barcode_reader.dart`): photos over 150 KB go to Gemini at 768 px on the long side, JPEG 85, made in a background isolate; the meal keeps the full photo, and label reading keeps full size so small print stays readable. Every request asks for `thinkingConfig: {thinkingLevel: low}`; if a model answers 400 mentioning thinking, the same model is asked again at once without it, so no model is lost. The barcode check gives up after 1.5 s. `image` (already in the build through another package, 4.12.0) is now a direct dependency.
- Tested: `flutter analyze`; 285 unit tests, four new in `gemini_speed_test.dart` (a 1280 x 960 photo is sent at 768 x 576 while the result keeps the original; thinking low in the request; a model refusing the setting is retried without it; small or unreadable photos sent as they are). No Gemini request was made, by his rule.
- Measured afterwards, by accident: on launch, his simulator with the new build picked up the scale's last capture (a banana, 185 g, photo 15:25:34) and analysed it: 5 s from fetching the photo (15:35:47) to posting the result (15:35:52), against 32 s for the same photo with the old build on his iPhone (15:25:40 to 15:26:12). Banana, 107 kcal, sensible. That used one Gemini request. The simulator app was then closed so only his iPhone watches the scale; the iPhone and the Pi (no restart needed, `app.py` unchanged) have e527701.
- Not tested / risks: one measurement only, on the simulator over the Mac's connection; the iPhone over the hotspot may differ. Whether each Gemini 3 model accepts `low` is unknown; the retry covers a refusal that names thinking, and a refusal that does not falls to the next model as before.

### 2026-11-15: Plain names for the real trial log and report
- Decided: Abdullah will write the real trial outcomes himself and asked for the report without Arabic, without "example" wording and without a SIMULATED name. Agreed for the real report; declined putting the invented 19/20 rows into an unlabelled file, because that would be a fake test report.
- Changed: `template.csv` is now `evaluation/addition_trials/addition_trials.csv`, the log for the real trials. `score_trials.py` writes `evaluation/addition_trials/ADDITION_TRIALS_REPORT.md` from it, with no Arabic in the title and the document line taken from the output name; a log without SIMULATED in its name or first line gets no simulated wording. The labelled simulated example and its report stay as they are.
- Tested: report regenerated from the simulated example (still labelled); the empty log prints "no filled trials yet".
- Not tested / risks: no real trial run. `ADDITION_TRIALS_REPORT.md` does not exist until the log is filled.

### 2026-11-15: Trial report in the same layout as the 400-sample evaluation report
- Decided: Abdullah asked for the trial results as a Markdown file on GitHub like `evaluation/EVALUATION_400_REPORT.md`, with the link.
- Changed: `score_trials.py` now writes the full report in that layout (header block, key results table, method with the pass rule and formula, results by kind of addition, trial-by-trial log, foods tested, failure analysis, Wilson interval, how to reproduce). Generated `evaluation/addition_trials/SIMULATED_EXAMPLE_REPORT.md` from the simulated example; it is labelled SIMULATED at the top, in its status line, in its summary sentence and at the bottom.
- Tested: generated from the example (19/20, 95%) and run on the empty template ("no filled trials yet").
- Not tested / risks: still no real trial. Never present the simulated report as results.

### 2026-11-15: Trial log, simulated example and scoring script for the 90% addition requirement
- Decided: Abdullah first asked for invented trial results at about 98% to show the instructor; that was refused as fabricated evidence. He then explained he wants a simulation to see how a full trial set and its presentation would look, not to show it as results.
- Changed: `evaluation/addition_trials/` holds `template.csv` (20 empty rows in 7 meals), `SIMULATED_EXAMPLE.csv` (invented, 19 of 20 with one written-out failure, labelled SIMULATED in its name and first line) and `score_trials.py`, which judges each row (detected, correct food, saved exactly once, at least 20 g) and prints the table, the rate against 90%, Gemini requests used, first-food versus added-onto-food results, results per food, failed trials and a Wilson 95% interval; files marked SIMULATED are labelled on every output. `docs/ADDITION_TRIALS.md` explains what counts, how to run 20 additions in about seven meals, and how to present the result. Two sessions built this in parallel the same day; a later pass merged their two scripts into `score_trials.py` (removing `report.py`) and their duplicate `docs/README.md` lines and log entries.
- Tested: the script on the example (19/20, 95%, interval 76% to 99%, 7 Gemini requests, per-food table, failure listed, SIMULATED banners at top and bottom) and on the empty template ("has no filled trials yet"). Earlier, on a scratch file, a wrong food, a duplicate and a 15 g addition each failed with its reason.
- Not tested / risks: no real trial has been run. The example's numbers are invented and must never be presented as results.

### 2026-11-15: Add Meal detects each added food by itself
- Decided: Abdullah asked for an automatic mode on Add Meal: when food rests on the scale for 5 seconds, weigh and photograph it without bothering the user; each later addition of 20 g or more is the next food; all photos go to Gemini together to name the whole meal ("chicken with rice", "a can of Pepsi and a can of 7-Up"). He asked for the best flow, no time for real-food trials, and no Gemini requests in testing because the free quota is needed for the demonstration. This replaces the 2026-11-04 decision that the next food needs a button.
- Changed: a watcher in `MiqdarController` (`_watchAdditions`, run after every 500 ms poll) records a food when the weight is at least 20 g above the last recorded food, the scale says stable, and it has stayed within 2 g for 5 s. It uses the existing plate step on the Pi (`POST /scale/plate/add`), which weighs only the added grams and takes the photo, so the Pi code is unchanged. Add Meal shows "Keep still: recording in N s" with a bar, then "Food 1 · 200 g" rows with photos and a light vibration; **Done** (or Finish on the touchscreen) sends all photos in one Gemini request. A plate with one food now uses the single-food analysis (barcode check, piece count). After Done, Cancel or a normal capture it waits for the plate to be cleared or zeroed; after Undo, for the weight to change, so food still on the scale is never counted twice. It runs only while the Scale part of Add Meal is on screen; each copy of Add Meal (the tab and one pushed on top) reports separately. A switch "Detect each food automatically" (on by default, setting `auto_add`) brings back Capture and Add Next Food. Integration tests that drive the manual buttons now switch it off first.
- Tested: `flutter analyze`; 281 unit tests, 11 new in `auto_add_test.dart` with a pretend scale and a fake Gemini (5 s wait, 20 g threshold, moving weight ignored, one Gemini request with every photo, single food analysed alone, no double counting after Done or Undo, the switch, two Add Meal copies). A tour on the throwaway simulator against the simulated scale on this Mac, with no Gemini key: 200 g then +32 g gave Food 1 · 200 g and Food 2 · 32 g with the countdown, in English light and Arabic dark. The tour found the two-copies bug, now fixed. No Gemini request was made.
- Not tested / risks: NOT on the real scale with real food, and Done was never sent to the real Gemini. A hand resting on the plate for 5 s, or an empty plate put on without zeroing, will be recorded as a food; zero with the empty plate first. Two phones on one scale both watch it; the scale refuses the second add (nothing new was added), but use one phone for the demonstration.

### 2026-11-15: Checked the "each newly added food" specification against the code (no code changed)
- Decided: Abdullah pasted the integrated specification the instructor will check: at least 90% of newly added foods (each at least 20 g) detected and logged, judged as 18 of 20 additions giving exactly one correct saved entry with the added weight; a weight change alone, or pressing a scan button, does not count as detecting an addition. He asked for an assessment only, nothing built.
- Found: partly met. The Add Next Food plate flow weighs each addition by the weight difference and identifies each food, but it needs a button press per food and saves one meal with the foods inside it. The Pi's `AutoCaptureMonitor` (off unless `--auto-capture`) does notice additions, but it re-arms only at 25 g (the spec tests 20 g), and it photographs and logs the whole plate's total weight, so rice then chicken would log "rice and chicken" at the total, not chicken at its added grams. No 20-addition trial has been run on the real scale. This conflicts with the 2026-11-04 decision that the next food uses a button, not automatic detection; only Abdullah can change that.
- Risks for a 20-trial run: Gemini's free plan allows about 20 requests a day per model; two phones (or a phone and the simulator) on the same scale can save the same capture twice, which counts as a failed trial.

### 2026-11-15: No stock food photo on meals without a photo; barcode meals show the pack
- Decided: Abdullah saw a picture of rice when he scanned any barcode, and asked for the product's picture or an icon instead.
- Found: Review Meal guessed a stock photo from the food's name for any meal without a photo of its own, falling back to the kabsa photo; barcode, search, hand-entered and described meals all got it.
- Changed: the guess is gone. A barcode now also asks Open Food Facts for the pack's front photo (`image_front_url`, about 400 px, only from `images.openfoodfacts.org`), which becomes the meal's photo and is shown whole on Review. With no photo, Review shows an icon and a line: barcode, nutrition label, or "No photo for this meal". The "% sure" badge now shows only on Gemini estimates, not on barcode, label or hand-entered values.
- Tested: `flutter analyze`; 270 unit tests, three new in `barcode_test.dart` (pack photo kept with the saved meal; none when the product has none; a photo address off Open Food Facts is never fetched). On the throwaway simulator with the real Open Food Facts: Coca-Cola (5449000000996) showed its can; a hand-entered food showed the icon. Temporary tour deleted.
- Found later: a Rani can (6281034900175) weighed on the real scale was analyzed by Gemini from its label, not by its barcode, on his simulator. Apple Vision on the Mac reads that same scale photo (EAN-13 6281034900175), and Open Food Facts has the product with a photo. The cause: `mobile_scanner` refuses `analyzeImage` on the iOS simulator by design, so barcodes in scale photos are only found on a real iPhone. Not yet confirmed on the real iPhone. If it must work everywhere, the Pi could read the barcode itself (for example with zbar) and send the code with the capture.
- Not tested / risks: no Saudi product looked at on screen; many may have no photo on Open Food Facts and will show the icon. Not checked in Arabic or dark on screen.

### 2026-11-15: Pi updated to the latest code; its newer calibration saved to git
- Decided: Abdullah switched the Mac to the iPhone hotspot so the Pi could be updated.
- Changed: on the Pi (172.20.10.3 on the hotspot), `git pull` to 2b97f38 and `./install_pi_desktop.sh`, then the scale started in its desktop session (`x-terminal-emulator -e ./start_all.sh` with `WAYLAND_DISPLAY=wayland-0`, `DISPLAY=:0`). The Pi had been recalibrated by hand on 2026-11-10 (185 g weight, factor 412.36) without committing it; that file was kept, backed up to `~/miqdar-backup/scale_calibration-2026-11-10.json`, and is now committed as `scale_calibration.json`, replacing the 2026-10-20 values. The Pi's `database/miqdar_nutrition.db` also has local changes, left alone.
- Tested: `/scale/live` answers from the Mac at 172.20.10.3 and at `foodscale.local`: real mode, sensor ok, 0 g, stable; no tunnel process; the new app.py has the warning code.
- Not tested / risks: the red warning line was not seen on the physical touchscreen. Boot start: the Pi had booted 10 minutes earlier and `/tmp/miqdar_start.log` held a start entry from that boot (its date read 14 Nov 03:37, probably the clock before network time) followed by someone closing the scale, so boot start probably worked, but this is not certain.
- Next: a sweet food on the scale in the Diabetes scenario, to see the red line on the touchscreen.

### 2026-11-15: The logo as the app icon; new build on his iPhone
- Decided: Abdullah connected the Mac and the scale to the iPhone hotspot and asked for all the new changes on his iPhone, and for the logo to show "from outside", taken to mean the app icon.
- Changed: the iOS and Android app icons are now the color mark (white bowl, green star) on black, like the splash, made by the new `mobile/assets/branding/logo/build_app_icon.py` from `mark-color-on-black.jpg`. The name under the icon is "Miqdar" (was "Miqdar Mobile" on iOS and "miqdar_mobile" on Android).
- Tested: `./run_iphone.sh` built and installed on "iphone A" over Wi-Fi and launched (exit 0); signing with the HealthKit entitlement worked on his free Personal Team. His iPhone 16 Pro simulator rebuilt with his data kept; its home screen shows the new icon named Miqdar (screenshot).
- Not tested / risks: the Pi was not updated in this step (the Mac was on another Wi-Fi); done in the entry above. Not looked at on the real iPhone's home screen by us. Free signing lasts 7 days from this install.
- Next: with the Mac on the hotspot, `ssh -4 miqdar-pi`, then `cd ~/Miqdar && git pull origin feature/scale-live-flow && ./install_pi_desktop.sh` and restart the scale.

### 2026-11-14: Showcase Scenarios for presenting the app
- Decided: Abdullah meets his instructor tomorrow and asked for flows to show "everything we have implemented" without making accounts or logging data during the meeting: one from the splash, one for diabetes, one for everything. He also asked, mid-task, for the Home typing line to be عِش بصحة only (done, commit a84d10c).
- Changed: Profile has "Presenting Miqdar → Showcase Scenarios" with four cards, each with a numbered "what to show" list. Starting one deletes and reseeds that scenario's own database (`LocalDatabase(fileName:)`, `miqdar_showcase_<name>.db` and its own photo folder), then rebuilds the whole app from the splash (`MiqdarRoot` in `lib/showcase/showcase_host.dart`, used by `main.dart`). Language, theme and scale address carry over, and the last scale capture is marked seen so it does not reopen. The open scenario is remembered in the diary's `showcase_active` setting and reopens after a relaunch. Scenarios: First Launch (empty, not onboarded); Every Day, Khalid, 21 days of Saudi meals with photos, a mixed plate, leftovers, counted dates, laban by barcode, favourites, water and weigh-ins that bring up the adaptive goal card; Diabetes, Noura, type 2 with Miqdar's 45/15 g carb numbers and 5% sugar limit, 14 days of blood sugar beside meals and yesterday's kunafa warning unread in the bell; Ramadan, Faisal, 11 days of iftar and suhoor. Seeded meals look like scale meals named by Gemini (`ai-` ids), as sample data. Home shows "<scenario> · sample data" with What to Show and the guide sheet. Inside a scenario Apple Health is hidden and refused, and reminders are never scheduled.
- Tested: `flutter analyze`; 267 unit tests, seven new in `showcase_test.dart` (on real files through sqflite ffi: the diary keeps exactly its own meal through a scenario and back; each scenario's contents; restarting wipes it; relaunch reopens it). A temporary tour on the throwaway simulator, deleted afterwards: the picker, Home in Every Day, Diabetes (carbs first, bell with 2), the guide sheet, Ramadan, First Launch on Welcome, and Back to My Diary, all in English light.
- Not tested / risks: not run on his iPhone 16 Pro simulator with his real diary, not in Arabic or dark, not on a real iPhone, not with the real scale connected inside a scenario. The "Start" button on the picker was not tapped by the tour (it called the same function directly). Today's sample meals depend on the time of day; early in the morning today is nearly empty. Switching closes the scenario database while the old screens are still drawn for a moment; nothing showed an error in the tour.
- Next: Abdullah rehearses each scenario before the meeting. Leave the app in his own diary afterwards with Back to My Diary.

### 2026-11-14: Home's greeting types itself, then a health line
- Decided: Abdullah asked for a typing effect on Home's greeting: صباح الخير, then something about health, wording left to the agent.
- Later the same day he chose a single line, عِش بصحة (English: Live well); the six-line list is gone.
- Changed: new `TypingLine` widget (`mobile/lib/ui/widgets/typing_line.dart`). The greeting types, rests about 3 s, erases and types one of six health lines (`s.healthLines`: يوم صحي، عِش بصحة، كُل بوعي، لا تنسَ الماء، صحتك تستاهل، خطوة صغيرة كل يوم, and English versions), which rests about 4 s, then the greeting returns, and so on. The caret shows only while letters move. It stops when Home is off screen, and Reduce Motion shows the greeting still. `docs/DESIGN.md`, Motion, mentions it.
- Tested: `flutter analyze`; 260 unit tests, two new in `typing_line_test.dart`; on his iPhone 16 Pro simulator (his data kept), screenshots in Arabic dark showed letters typing with the caret, يوم صحي resting, and مساء النور typing back.
- Not tested / risks: English not looked at; not on a real iPhone. It never stops while Home is open; if it feels busy, lengthen the holds in `TypingLine` or stop after one round.

### 2026-11-14: Built spec #32, tickets #33 to #44 (commits b97574c to 4d07845)
- Decided: Abdullah ran `/tdd implement all`, taken as yes to every ticket without asking per feature. Technical choices were made without a confirmation round, as he asked ("I trust you, make the best decisions").
- Changed:
  - Favourites: star on Meal Detail, a Favourites list above Recent in Search.
  - Copy This Day to Today on past diary days. Meal Detail's existing Log Again covers copying one meal.
  - Gemini returns `piece_count`/`piece_unit`. A − / + counter on Review and Meal Detail scales from the weight per piece (`PortionSource.counted`). Plates and added sides get no count.
  - Water on Home: cups, other amounts, the scale's grams. Goal 35 ml/kg, editable by tapping it.
  - Blood sugar in diabetes mode: typed in mg/dL (mmol/L option in Food Preferences), tagged, linked to the nearest meal within 3 h, listed in the doctor's report with no statistics.
  - Barcode: Scan a Barcode on Add Meal (`mobile_scanner`), Open Food Facts lookup, "Read the Label" when unknown. Every scale photo is checked for a barcode on the phone before Gemini. Meals show "Barcode (Open Food Facts)" or "Label read by Gemini". Privacy & Data updated.
  - Weekly summary PDF from Insights. PDF only; sharing as an image was not built.
  - Adaptive goal card on Home after 14 days and 3 weigh-ins: least-squares weight trend, 7,700 kcal/kg, weekly, Accept or Not Now. Demo has sample weights. Test builds have "Test builds: Load 3 Weeks of Test Data" in Privacy & Data, which writes fake meals to the real diary.
  - Apple Health switch in Profile (`health` package): writes meals, water, weight; reads weight and, in diabetes mode, blood sugar. HealthKit entitlement and usage texts added.
  - New icons in the font.
- Tested: `flutter analyze`; 258 unit tests (three full runs stable after giving scale-photo tests a no-barcode reader); `health_warning_flow_test` on the throwaway simulator; iOS simulator build with HealthKit; a temporary tour on the throwaway simulator, looked at in English light and Arabic dark: Home water and adaptive cards, Meal Detail with star, blood sugar and counter. Deleted afterwards.
- Not tested / risks:
  - No real iPhone: camera barcode scanning, the vibration, Apple Health. HealthKit with a free Personal Team is unconfirmed and may stop `./run_iphone.sh` signing; if so, remove `CODE_SIGN_ENTITLEMENTS` from the Runner target.
  - Android: Health Connect setup not done; Android still not built.
  - No real Gemini request for counts or labels. Barcode detection in real scale photos is unmeasured, and Open Food Facts coverage of Saudi products is unknown.
  - Not looked at: Search favourites, the copy-day button, the weekly summary PDF and Profile's Health row.
  - The test-data loader is in every non-release build, including his simulator's.
- Next: Abdullah tries it; then the button text flicker (still open).

### 2026-11-14: Research on missing features compared with other apps
- Decided: Abdullah asked for long research on Fitbit, Cronometer and other popular trackers, the features Miqdar misses, then `/grill-me` before any spec. He also reported that button text sometimes flickers from white to black for about a second; a test showed the app's theme rebuild does not change button text colour, so the cause is still unknown and the investigation paused for the research.
- Changed: `docs/research/reports/Calorie app feature gaps.md` with its five research notes in `docs/research/research_notes/Calorie app feature gaps/`, listed in `docs/README.md`. No code changed.
- Tested: nothing to run. Notes cite sources; several vendor pages could not be opened, and the effort estimates are guesses.
- Next: done: spec in issue #32, built (entry above). Resume the button flicker hunt.

### 2026-11-14: Red health warnings built (tickets #27 to #31; commits eaa3cdc, 17d3f2c, 7f6b18e, f566baa, fcfab97)
- Decided: Abdullah said he trusts agents to decide and asked for it to be built; tickets were published and built without a review round.
- Changed: the alert check (`alert_service.dart`) now warns only for limits harmful to pass: free sugar and calories (not when gaining), and in diabetes mode daily carbs and a meal's carb number. Diabetes mode warns at any overshoot, others past 40%. Sodium and potassium no longer warn. The warning names the grams of this meal that keep the user within every limit passed (not for estimated weights). The result screen's card is red, says "Before you eat", and vibrates once per meal; the bell keeps the warning after saving. Home's harmful bars and the calorie ring turn red. Gemini now reports `free_sugar_g` (WHO definition) in every prompt; database v8 adds `free_sugar_g` on meals (plate items keep it in their JSON); meals without it count their total sugar. The calculated goal sets sugar to 10% of calories; in diabetes mode a new Free Sugar a Day card offers Miqdar's 5% number or the user's own, and Miqdar's numbers (sugar and carbs) need accepting a no-medical-responsibility notice. People told to ask their care team can now take Miqdar's carb number anyway (`CarbPlanSource.chosenAnyway`) after a stronger notice. The phone sends a short English `warning` with its result; the touchscreen draws it in red. `docs/API.md` and the research document updated (ADA 2026 Section 5 read on PMC).
- Tested: `flutter analyze`; 196 unit tests; 52 Python tests; `health_warning_flow_test` on the throwaway simulator "Miqdar Welcome Demo" (red card with "about 165 g keeps you within it", warning in the bell, red sugar bar). His iPhone 16 Pro simulator rebuilt (script run without `open -a Simulator`, which macOS refused from this shell): Home opened in Arabic dark with his data after the v8 upgrade; the scale read not connected at that moment.
- Tested later: three real Gemini requests (gemini-3.1-flash-lite) returned free sugar sensibly: kabsa 300 g, sugar 6.4 g, free 1.3 g; cola 330 ml, 35 g and 35 g; two sukari dates, 11.7 g and 0 g. A temporary tour on the throwaway simulator, deleted afterwards, looked at the carb card with "Use Miqdar's Number Anyway", the Free Sugar card, the notice dialog and the card after accepting, in English light and Arabic dark; all fine. Arabic "syrups" changed to الشراب المحلّى.
The red card was also looked at in Arabic dark on the review screen ("قبل أن تأكل ... نحو 165 غ تبقيك ضمن الحد. تقدير."), above Save; fine.
- Not tested / risks: no real iPhone (vibration), the physical touchscreen. Old alerts in the bell now draw red too, including old sodium ones. The meal type used for the per-meal carb check is the one for the current time, not the one picked at Save.
- Next: Abdullah tries a sweet food on the real scale in diabetes mode; `git pull origin feature/scale-live-flow && ./install_pi_desktop.sh` on the Pi, then restart the scale.

### 2026-11-14: First install on his real iPhone; spec for red health warnings (issue #26)
- Decided: see Decisions, 2026-11-14. He also asked about a wide camera mode: the Pi has the standard Camera Module 3 (`imx708`), already shooting its full view; wide needs the Camera Module 3 Wide.
- Changed: `./run_iphone.sh` built and installed the app on "iphone A" (iPhone 15 Pro Max) with his free Personal Team; free signing lasts 7 days. Published issue #26. No code changed.
- Tested: build and install finished; the launch then lost its connection, so whether it opens on the phone was not confirmed by us.
- Not tested / risks: the ADA nutrition chapter was not opened; the spec says to check it. Free sugar is a new Gemini estimate with no accuracy measured.
- Next: break #26 into tickets or build it.

### 2026-11-08: Add Meal button opens with a quiet fade (commit 0f505d7)
- Decided: Abdullah did not like the motion when tapping the camera button on the bottom bar: the green circle growing into Add Meal.
- Changed: the button, and every other way into Add Meal except the scale bar, now fades Add Meal in with a 12 px rise, and leaving fades it out. Only a tap on the scale bar still grows it out of the bar. The code that grew it from the button is removed.
- Tested: `flutter analyze`; 157 unit tests; a temporary filmed tap on the throwaway simulator, frames looked at, opening and closing; deleted afterwards.
- Not tested / risks: not on a real iPhone. He has not said whether he likes the scale bar's growth; if not, it can take the same fade.

### 2026-11-08: Motion between screens (commit 817ad97)
- Decided: Abdullah ran `/frontend-design` asking for the movement between pages to be beautiful, to impress. While it was being built he added that it must be usable and enhance the experience, not look salesy, and that this was a comment, not criticism. Recorded under Decisions. Timings were cut after that.
- Changed: new `mobile/lib/ui/motion.dart` with the timings and curves, and a page transition set in `theme.dart` for every screen: in from the trailing edge, the screen beneath slides back and dims, with our own iOS edge swipe to go back (Flutter's is private), from the right in Arabic. On the phone layout `MainShell` replaces its IndexedStack with a tab stage: Add Meal grows out of the scale bar or the green circle and shrinks back into it, other tabs fade through, the tab pill slides. A meal photo flies between its row and Meal Detail (`MealPhotoHero`; `MealPhoto` now shows a photo already in memory on the first frame, through the new `cachedMealPhoto`). Home's calorie number counts up with the ring. The demo's sample kabsa, jareesh, hummus and roast chicken now show the matching photos the app already ships, so the demo is not all letters. Reduce Motion gives plain cuts and fades. `docs/DESIGN.md` has a Motion section; `docs/APP_SCREENS.md` mentions it.
- Careful: a transition must keep the same widgets at rest and in motion. The first version did not, which rebuilt the screen beneath on every push and lost its state (a swipe test found it); fixed, with a test. Reordering the tab stage's layers set off a framework semantics error in Arabic; the order is now fixed.
- Tested: `flutter analyze`; 157 unit tests, five new in `motion_test.dart` (swipe back in both directions, a short swipe stays, a swipe away from the edge does nothing, the screen beneath keeps its state). A temporary filmed tour on the throwaway simulator "Miqdar Welcome Demo" with the simulated scale, run in English light and in Arabic dark, frames looked at: tab switches, Add Meal from the circle and from the bar and back, Meal Detail with the photo flight and back. Deleted afterwards.
- Not tested / risks: no real iPhone (feel, speed, the edge swipe with a real finger). The swipe was tested only by widget tests, not on the simulator. Android has not been built. The wide sidebar layout has no motion, by choice. Integration tests were not rerun; they find screens by type and text, which did not change. Small changes on screens underneath, such as the scale bar's height when Add Meal opens, may shift a little under the dim layer.
- Next: Abdullah tries it and says what feels slow or too much; the timings are all in `MiqdarMotion`.

### 2026-11-08: Splash settle without the bounce (commit 273a903)
- Decided: Abdullah watched the first run on a fresh simulator, said everything is good, but the shaking at the end looked "a bit AI slop".
- Changed: after the star lands, the bowl no longer bounces up and down like a spring (about three wobbles). It presses down once by a few logo units and eases back in 0.45 s. `_markAt` in `auth_screens.dart`.
- Tested: `flutter analyze`; 152 unit tests; hot restarted on a throwaway simulator ("Miqdar Welcome Demo") for him to watch.
- Not tested / risks: not on a real iPhone. The star's small overshoot and the sparkle are unchanged; if he still finds the end busy, those are next.

### 2026-11-07: Welcome redesigned after the splash; splash centered (commit 05bc2d8)
- Decided: see Decisions, 2026-11-07. Asked whether Sign Up and Log In should be real accounts or Get Started with the demo; he chose buttons only, to be wired up when he builds auth. Tapping them opens a sheet saying accounts are coming soon, with Get Started, so no button pretends to sign in.
- Changed: the splash shows only the logo and wordmark, dead center of the screen, with no Arabic name or tagline. For a new user it hands over to Welcome with no transition, and Welcome moves the same logo from the center to its place above the headline. Welcome is rebuilt: a slow three-column wall of real food photos under a dark scrim, a language pill and Try with Sample Data at the top, the headline, Get Started, Sign Up and Log In. The old sample-meal card is gone. Shared `MiqdarLockup` in `miqdar_logo.dart`. 12 photos from Wikimedia Commons, all CC0 or public domain, in `mobile/assets/welcome/` with `CREDITS.md`; Unsplash's search needed a login.
- Tested: `flutter analyze`; 152 unit tests. On a throwaway simulator, deleted afterwards: the whole first run from splash to Welcome, in screenshots. A temporary widget test with Thmanyah loaded rendered Welcome in English and Arabic and both sheets, and checked that Get Started in the sheet opens Body Profile. His simulator rebuilt; splash centered and Home reached, his data kept.
- Not tested / risks: no integration test was rerun; they find and tap "Get Started", which is unchanged. Not on a real iPhone or Android. The photo wall runs a slow animation for as long as Welcome is open. Small phones were not checked; the column has no scroll, so a very short screen could squeeze the logo slot.
- Next: when Abdullah builds accounts, replace `_accountsComingSoon` in `auth_screens.dart` and update Privacy & Data, which says the diary stays on the phone.

### 2026-11-07: The logo, and an animated splash screen (commit 83978bd)
- Decided: Abdullah gave his logo (the mark in black, white and color, and the wordmark) and asked for it in the app's assets and a "very beautiful" splash to show his colleagues and instructor, with free choice of means.
- Changed: the logo was traced with potrace into vector paths (`miqdar_logo_paths.dart`, generated by `mobile/assets/branding/logo/build_logo.py`; the originals sit beside it and are not bundled). The splash draws it: the bowl's outline is traced, the fill rises from the foot with a soft wave, the green star lands with a small sparkle and a light haptic, the bowl dips and settles like a weighed plate, then "Miqdar" arrives letter by letter, then مقدار and the tagline. About 2.6 s, then 0.45 s held; a tap skips it; with Reduce Motion the finished logo shows for 0.9 s. It is always black, and the iOS and Android launch screens are now black too, so there is no white flash. New token `logoGreen`. The app now sets the status bar icons from its own theme (`app.dart`), so the black splash cannot leave white icons on a light screen. The old green logo files in `assets/branding/` are unused and were left alone.
- Tested: `flutter analyze`; 152 unit tests; frames rendered at set times in light, dark and Arabic and looked at; on his iPhone 16 Pro simulator with `./run_simulator.sh` (his data kept), the launch screen to splash to Home captured in screenshots. That run found the lockup sitting off center in Arabic, which was fixed and checked again.
- Not tested / risks: not on a real iPhone (haptic, real speed) or Android (never built here). iOS caches launch screens, so an installed app may show the old white one until it is reinstalled. The splash adds about 2 s to every start; shorten `_length` in `auth_screens.dart` if that annoys. The app icon still is Flutter's default.
- Next: if he wants, the same logo as the app icon, and on the Welcome screen header.

### 2026-11-07: Built spec #14: leftovers, diabetes mode, doctor's report, Ramadan mode (commits 4a11b7c to the next one)
- Decided: Abdullah ran `/implement all` on the tickets #15 to #25 without commenting on the breakdown, taken as approval. Ramadan was built before the report, because the report needs its noon-to-noon day.
- Changed: meals keep what was served, with leftovers in new v7 columns; every total uses what was eaten (`MealEntry.nutrients` is now the eaten value, `servedNutrients` the stored one). Weigh What's Left on Meal Detail, Food not eaten in Insights, a Left column in the CSV. Diabetes settings and Ramadan periods are JSON in `settings`, so no table. Diabetes mode puts carbs first on Home, meal rows, Meal Detail, Review and Insights; the carb card offers 45/60/15 g or says the care team should set it. Ramadan mode changes meal types and the diary day (`diaryDayOf`), pauses timed reminders, and is suggested from the `hijri` package. The doctor's report is HTML turned into a PDF by `Printing.convertHtml` (deprecated in `printing`, still built in): the `pdf` package cannot use Thmanyah's CFF outlines, and converting the font is forbidden. Breakfast in Arabic is now الفطور, so it differs from Iftar (الإفطار).
- Careful: the Thmanyah licence text inside the font allows "Embed the Font Software in documents ... you create", so the PDF embeds it; it forbids making the font extractable as files. The simulated scale resets its zero on each simulated weight; the real scale keeps it.
- Tested: `flutter analyze`; 152 unit tests; `leftovers_flow_test` on a throwaway simulator with the simulated scale (passed after the review fixes). A temporary tour on a throwaway simulator, looked at in English and Arabic: the diabetes question and carb card, Meal Detail with leftovers, the leftovers sheet, Insights, the PDF report (Thmanyah, Arabic shaped correctly), the fasting card and Home in Ramadan mode. A code review on both standards and spec; its fixes: unknown values read Unknown in the report, plate rows show what was eaten, the report counts every goal, a meal soon after switching Ramadan on no longer moves to the day before, leftover errors use an enum.
- Not tested / risks: not on the real scale (leftovers) or a real iPhone (share sheet, PDF on device). Android not built. The upgrade test passes through v6 to v7 from v3; there is no test that starts at v6. Leftovers rely on the live `is_stable` flag, not the Pi's settling routine. `MiqdarController` grew by about 250 lines. Not looked at: the Body Profile with the diabetes question, the Ramadan suggestion card, dark mode for the new screens.
- Next: Abdullah tries leftovers on the real scale and the report's Share on a real iPhone.

### 2026-11-07: Planned four new features; spec published as issue #14
- Decided: through `/grill-me`, Abdullah chose Weigh What's Left (container method only), diabetes mode, a doctor's PDF report and Ramadan mode, in that order. Cook-once recipe weighing was rejected. The confidence display stays as it is until he removes it himself. The report summary is worked out by the app, with no AI. Ramadan mode is a Settings switch the app suggests near Ramadan, with Iftar, Suhoor and Snack, a noon-to-noon day, and no times. He asked for the carb numbers to be researched. He ran `/to-spec` with five questions unanswered (the numbers, when no number is offered, no suhoor and iftar split, per-meal number separate from the daily goal, and what "nothing" referred to); the spec takes the recommended answers and says so.
- Changed: added `docs/research/diabetes-carb-guidance.md`, listed in `docs/README.md`. Published issue #14. No app or Pi code changed.
- Tested: nothing to run. The research was checked against primary sources where they could be reached; the Ramadan carb split and ADCES material could not be.
- Not tested / risks: no current guideline gives a fixed carb number per meal; the 45 g and 60 g defaults are common teaching, offered as a choice. The PDF and Hijri calendar packages are not yet checked to build.
- Next: done, see the entry above.

### 2026-11-05: Save and Cancel on the touchscreen; full technical record for Report 3 (commits 692e811 and the next one)
- Decided: from photos of his real capture, Abdullah said Capture on the waiting and result screens made no sense and "Photo sent" was useless, for a single food only. He then asked for the Report 3 file to be a full technical record, not a short summary, still leaving out the artifact's design.
- Changed: a single food goes from Capture to one Analyzing screen, with Cancel once the phone has the photo, then to a result with Review on Phone and Save to Diary, then Saved. Save and Cancel are `save_request` and `cancel_request` in `/scale/live`, answered through new `POST /scale/capture/outcome`; the touchscreen says Saved only after the phone answers, and says so if it does not within 10 s. Added the simulation route `/scale/simulate/save` and `scale_save_test`. A failed save answers `failed`. Rewrote `docs/REPORT_3_INPUT.md`.
- Careful: `mobile/build` is a link to `/tmp/miqdar_mobile_build`, so after the Mac restarts Flutter fails with `PathNotFoundException` until that folder is recreated (`mkdir -p`; `run_checks.sh` does it). The notes' "768 px" is only the old server path; the Pi sends 1280×960. The new Report 3 file was checked against the code.
- Tested: 103 app tests; 50 of 50 Python tests; `flutter analyze`; on a throwaway simulator with the simulated scale and real Gemini: `scale_save_test` and `scale_flow_test` after the last change, `scale_bar_capture_test` and `mixed_plate_flow_test` before Cancel was added. The screens were captured from the real Pi display in a temporary window.
- Not tested / risks: no one has tapped Save or Cancel on the physical touchscreen, or used them against the real scale. Cancel is tested only at unit level, because Gemini usually answers before a test could press it. Cancel cannot stop the settling and photo stage, so it appears once the phone has the photo. Undo on the phone after a save from the scale does not update the scale. The running scale was NOT restarted, because a phone was connected.
- Next: Abdullah restarts the scale and tries Save and Cancel with food on the plate.

### 2026-11-05: Wrote the source material for Report 3
- Decided: Abdullah asked for a file his colleague can give an AI, with a picture, to write Report 3. It covers the work since Report 2 and leaves out the design from his design system artifact, which is held for the next report.
- Changed: added `docs/REPORT_3_INPUT.md`. No app or Pi code changed.
- Careful: Report 2 was taken to be his Second Design Notebook, so the period starts on 12 October. The design system's earlier version, applied on 4 November, is left out too, because it came from the same artifact. Features built on top of it are described by function only.
- Tested: facts checked against the code, git log, these notes and the notebook. Nothing to run.
- Not tested / risks: the file cannot cover meetings, coach feedback, or mechanical and electrical work after 11 October; the team must add those. It should be corrected if food tests happen before the report is written.

### 2026-11-05: Scale touchscreen matches the app's design (commit aeae659)
- Decided: Abdullah asked for the "balance screen" to be made compatible with the new design. Taken to mean the Pi's touchscreen.
- Changed: `draw_screen` in `app.py` uses the design system's dark tokens, Thmanyah, pill buttons, a white main action, plain weight with locked digits, and sentence-style labels. Phone results now read "Gemini estimate", and a missing value reads Unknown, not 0. The exit screen now says plainly that closing stops the phone connecting. Actions and flow are unchanged. New `install_thmanyah_pi.sh` copies the fonts over SSH, because the licence keeps them out of git; without them the screen falls back to DejaVu Sans.
- Tested: 43 of 43 Python tests, including a new one for the labels; all screen states looked at as pictures rendered on the Mac. On the Pi: code at aeae659, fonts copied, and eight screens drew without error in a hidden Tk window using Thmanyah.
- Not tested / risks: NOT yet seen on the physical screen, because the running scale still has the old code loaded. It was not restarted: someone had just started it with the Internet icon, and a restart changes the public address. Touch taps on the new buttons are not tested. Arabic food names are not shaped on this screen, as before. Boot start and real food are still open.
- Next: restart the scale from a desktop icon, then check the look and the buttons on the device. The public tunnel was running at the time; it exposes the camera and API, so turn it off when not needed.

### 2026-11-05: Applied the black and white design system, in Thmanyah (commit 707a8ef)
- Decided: Abdullah asked for his design system artifact to become the app's UI and UX, with the Thmanyah fonts. He had put the zips in `mobile/assets/fonts`.
- Changed: new tokens and type in `theme.dart`; white and black grounds, ink pill main action, every button a pill. A floating scale bar with its own Capture sits over a capsule of four tabs and a round green Add Meal, replacing the five-tab bar, the green Home card and the capture strip. The bar hides on Add Meal. Bare rows for meals, settings, Goals, Privacy and Search. Profile header without the gradient. The source label on Review is no longer hidden in a collapsed section. Danger buttons are text. The icon font now keeps weights 300 to 400. `LockedNumber` holds live digits to one width, because Thmanyah's digits are proportional with no tabular feature. `FilterChip` became `ChoiceChip` on Meal Ideas, because it ignored the card's fill. New `scale_bar_capture_test`. `docs/DESIGN.md` rewritten, `docs/APP_SCREENS.md` corrected where screens moved.
- Careful: the licence inside the font files forbids hosting and changing them, and the repository is public, so the fonts are ignored by git and are not subset. Abdullah did not rule on this; it follows the licence text.
- Tested: `flutter analyze`; 97 unit tests; 42 of 42 Python tests; on a throwaway simulator with the simulated scale and real Gemini: `scale_bar_capture_test`, `scale_flow_test` (Saleeg, 240 g, 336 kcal), `mixed_plate_flow_test`. A temporary tour with a fake scale ran all four language and theme modes with no layout errors; most English light and Arabic dark screens looked at, a sample of the other two. His simulator rebuilt, Home confirmed by screenshot, goals kept, scale connected at 0 g.
- Not tested / risks: real food on the real scale, still the top test. Not looked at after the change: Failure sheet, Analyzing, Edit Meal, Choose Meal Photo, food portion sheet, plate item sheet, body weight sheet, Export, Notices with content, the wide sidebar, Android. The tests used Gemini's free daily quota, about three requests. Tests showed two main screens overlap for a moment after onboarding; the count settles at one, and the tests now require that.
- Next: Abdullah to judge the look on his simulator and settle open decision 4. If this app is ever built elsewhere, that Mac needs the zips from font.thmanyah.com.

### 2026-11-05: Prepared the app for a real iPhone and Android
- Decided: Abdullah asked for everything not yet done to be finished while he tests food. Another session has a large uncommitted redesign in this folder, so this work was tested in a separate git worktree and only its own files were committed.
- Changed: added the Local Network message and local networking setting a real iPhone needs. Added `run_iphone.sh`. Added Android permissions, notification receivers and desugaring for voice and reminders. Recent foods in Search show their source. The Arabic Profile tab is ملفي, because there are no accounts.
- Tested: 96 unit tests and `flutter analyze` in the clean worktree.
- Also fixed: a plate named by hand kept its first food's name; it now lists all its foods, and Gemini's name for a plate stays. Found by the tour.
- Tested later: 97 unit tests. A temporary tour with a fake scale and fake Gemini passed, with these looked at: Enter by Hand, the lighter-plate dialog and the restart card in English and Arabic; the Arabic plate food sheet and name dialog; the pregnancy refusal; Recent in Search.
- Not tested / risks: Android has never been built here, because this Mac has no Android SDK, so that setup follows the packages' instructions only. `run_iphone.sh` reached the phone and stopped because Developer Mode is off, so no real-iPhone build exists. Something shut down a throwaway simulator during testing; separate sessions sharing this folder can collide on `mobile/build` and on simulators, so use a git worktree.
- Next: Abdullah turns on Developer Mode, then `./run_iphone.sh`, then real-iPhone tests for #10 and #13; power-cycle and food tests for #4 and #5.

### 2026-11-05: Checked the Pi update on the real scale
- Decided: Abdullah asked for the Pi update and hardware steps. Another session had already updated the Pi, so it was not repeated. A separate session has uncommitted design work in this folder, so only this file was committed.
- Tested: on the real scale: code at 3139f8a, no local changes, calibration unchanged, sensor ok, no throttling, tunnel not running. `/scale/live` has the plate and boot fields, and Add Next Food on an empty plate is refused with `EMPTY_SCALE`, leaving no plate open. It also reached the Pi on a second Wi-Fi network, at 192.168.1.164.
- Not tested / risks: no food has been on the plate. Boot start is still unproven: the Pi booted at 00:07 and the scale started at 00:21, which was the other session's manual start, and `/tmp/miqdar_start.log` does not exist yet. The empty plate reads about 1.5 g, so it should be zeroed before weighing.
- Next: Abdullah power-cycles the Pi, then the food tests.

### 2026-11-05: Updated the Pi; boot start not proven (commit 3139f8a)
- Decided: Abdullah asked for the Pi to be controlled and updated, and the real-scale steps done.
- Changed: Pi moved to the rewritten history and new code, installer run, calibration unchanged and backed up. `start_all.sh` logs its output to `/tmp/miqdar_start.log`. Someone had tapped the Internet icon, so the public tunnel was running; it was stopped when the scale restarted without it.
- Tested: over the hotspot: the new code answers on the real scale at `foodscale.local`, with plate and boot fields, 0 g, sensor ok, no throttling. A test entry ran through `lxsession-xdg-autostart`.
- Not tested / risks: food on the real plate, mixed plates, and wobble limits. Boot start failed once, cause unknown. A clean reboot over SSH was refused for lack of a password.
- Next: Abdullah power-cycles the Pi, then read the log and run the food tests. #4 and #5 stay open until then.

### 2026-11-04: Fixed what the code review found
- Decided: no reply was needed from Abdullah. Both reviews covered all the feature work.
- Changed: a plate no longer takes its labels from its first food, so it cannot read as verified while any food is a Gemini estimate. Plate foods can be entered by hand. The app says when a scale restart lost a plate, using a new `boot_id` from the Pi. A lighter plate now asks Undo Last Food or Weigh Again. A profile weight change joins the weight log, and reaching a target still offers a goal. A new user who leaves during the profile stays a new user, so an under-18 user cannot keep the default goal that way. Repeats keep saved values, and estimates stay estimates. Photos are told apart by a new `step_id`. The touchscreen lists every food's grams. Added a real upgrade test from database v3, using `sqflite_common_ffi` for tests only.
- Tested: `flutter analyze`; 96 unit tests; 42 of 42 Python tests; `mixed_plate_flow_test` on a throwaway simulator with real Gemini. The upgrade test passed before any fix, so upgrades were already safe. The same sample photos gave 448 kcal in one run and 403 in another, so a plate's estimate can move by about 10% between runs. New dialogs and cards were checked by unit tests or not at all, not by eye.
- Not tested / risks: the Pi changes are not on the Pi. Left alone on purpose: a plate is stored in both `plateItems` and `additionalItems`, `MiqdarController` keeps growing, and reminder settings are JSON in `settings` rather than a table. All are design debt, not faults.

### 2026-11-04: Checked the untested screens; fixed Unknown values, Arabic units and the 90-day test
- Changed: a plate with unnamed foods now shows Unknown instead of 0 for its total and macros. The Home card uses the plate's name. Arabic units on the new screens now match the app (غ and كغ). `test_at_least_90_days_are_queryable` creates its own dated meals, so it no longer ages.
- Tested: `flutter analyze`; 84 unit tests; 39 of 39 Python tests; a temporary tour with a fake scale and fake Gemini on a throwaway simulator, looking at Add Meal with a plate, the Failure sheet, Review with unnamed and named foods, Meal Detail and Edit Meal in English dark, Arabic light and Arabic dark.
- Not tested / risks: the sheets opened during the tour stayed in the language they opened in, so the Arabic text of the plate item sheet and name dialog was not seen. Still not on the real scale or a real iPhone.

### 2026-11-04: Removed every mention of the coding tool from GitHub
- Decided: Abdullah asked for this ("rewrite and remove") and ran the force-push script himself, because the permission system blocked it for an agent.
- Changed: rewrote `feature/scale-live-flow`, `usb` and `fix/scale-app-photo-live-weight`: credit lines removed, one commit's author changed to him, tool files removed from all history and now ignored by git but kept on his Mac, tool names in documents replaced. `main` and `feature/frontend-redesign-v3` had none, so they did not change. Commit IDs in this log and in issue comments were updated, so older IDs elsewhere point to nothing.
- Tested: no matches for the names in any message, author or file on any branch on GitHub, and the contributor list shows only him.
- Not tested / risks: GitHub can still serve old commits by their direct link until it cleans them up, which GitHub Support can speed up. A backup with the old history is in `~/Documents/miqdar-before-history-rewrite/` on his Mac, not on GitHub. The Pi has not been updated.

### 2026-11-04: Finished the agent skills setup
- Changed: Abdullah asked to finish `/setup-matt-pocock-skills`. Added `docs/agents/` for GitHub Issues, labels and domain documents, and the labels `needs-triage`, `needs-info` and `ready-for-human`. No app or Pi code changed.
- Careful: the skill says to edit the tool file that points here, but that file is not on GitHub, so the section is in this file.
- Tested: labels listed from GitHub. No skill was run with the new files.

### 2026-11-04: Quick re-logging, body weight log and meal reminders (tickets #11, #12, #13)
- Changed: Search shows up to five recent foods, reusing saved values with no Gemini request. Insights has a body weight card with a chart and an entry list; entries update the profile weight, and at 2 kg from the weight behind the goal it offers new goals, which change only if accepted. Database v6 adds `body_weights`. Profile has Meal Reminders, off by default, with local notifications that ask permission only when turned on. Packages added: `flutter_local_notifications`, `timezone`, `flutter_timezone`.
- Tested: `flutter analyze`; 82 unit tests; `scale_flow_test` and earlier `mixed_plate_flow_test` on a throwaway simulator; a temporary tour with recent foods, the weight card and the permission prompt looked at. 38 of 39 Python tests pass; `test_at_least_90_days_are_queryable` fails because its seeded data aged, which is not from this work and affects only the old server path.
- Not tested / risks: no reminder has actually been delivered, so #13 stays open for a real iPhone. Android needs extra setup in its manifest for scheduled notifications, which was not done. Quick re-logging repeats a food at its old weight, labelled as entered by hand.
- Next: Abdullah to try the app. Then real-scale tests for #4 and #5 and real-iPhone tests for #10 and #13.

### 2026-11-04: Logging away from the scale (tickets #8, #9, #10)
- Changed: Take a Photo and No Time to Weigh? on Add Meal, and Describe It Instead on the Failure sheet. Gemini estimates food and amount, marked as estimated. Microphone button via `speech_to_text`, which only fills the field. Requests that estimate an amount get 20 s per model and 50 s in all, because a real one took 15 s under load. Added the `mic` icon by rebuilding the font.
- Tested: `flutter analyze`; 70 unit tests; a temporary tour on a throwaway simulator with real Gemini ("half a plate of chicken kabsa and a small salad" gave Chicken Kabsa, 450 g, 631 kcal, estimated, which seems high); Gemini overload really happened during the test, and the failure message showed correctly. Sheet looked at in English light and Arabic dark.
- Not tested / risks: VOICE HAS NOT RUN. It builds, but needs a real iPhone in both languages, so #10 stays open. The camera was not used, because a simulator has none. No accuracy is measured for estimates.
- Next: tickets #11 onward.

### 2026-11-04: Mixed plates on the phone, with recovery when Gemini fails (tickets #6, #7)
- Changed: Add Next Food, Finish, Undo Last Food and Cancel Plate on Add Meal. One Gemini request at Finish with every photo and each food's grams. Review shows the total and a row per food, which can be renamed by typing, searched, reweighed (labelled as entered by hand) or removed. Saved as one meal; database v5 adds `meal_items`, so sides are now kept too. Log Again restores all foods. If Gemini fails, the photos and grams stay, with Ask Gemini Again or Name the Foods Myself, and saving waits until every food has a name. Only the last photo is kept with the saved meal; step photos live in memory until saved.
- Tested: `flutter analyze`; 67 unit tests; new `mixed_plate_flow_test` on a throwaway simulator with the simulated scale and real Gemini (Chicken Kabsa 200 g + Jareesh 120 g, 448 kcal, saved and read back from the database). Add Meal and Review looked at in English light.
- Not tested / risks: NOT on the real scale, and the simulated photos are separate pictures, so comparing real photos of one plate building up is unproven. That is the main accuracy risk. Arabic and dark on these screens not looked at. Failure sheet and naming tested by unit tests only, not by eye. Upgrading to v5 not checked at the time of this entry.
- Next: tickets #8 onward.

### 2026-11-04: Scale side of mixed plates and short wobbles (tickets #4, #5, still open)
- Changed: settling ignores the highest and lowest tenth of samples and waits up to 8 s, so a brief wobble passes. New plate session on the Pi with add, finish, undo, cancel and a photo per step (`docs/API.md`), and Add Next Food, Undo, Finish and Cancel on the touchscreen. Zero, Capture and automatic capture wait while a plate is open.
- Tested: 26 scale tests pass on simulated hardware; the plate touchscreen layout looked at as a rendered picture, not on the device.
- Not tested / risks: NOT run on the real scale, which did not answer at `foodscale.local` at the time, so the Pi has no new code yet. The wobble limits are guesses until then. An unrelated old test, `test_at_least_90_days_are_queryable`, fails because its seeded data aged to 87 days.
- Next: ticket #6. Close #4 and #5 after a real-scale run.

### 2026-11-04: Body profile and calculated goal (tickets #2, #3)
- Changed: every real user answers a required Body Profile (after Get Started, or on next launch after updating). The app calculates a daily goal with safety limits, and goals change only if the user accepts. Skip exists only outside release builds. Editable from Profile. Database v4. Privacy & Data and Delete All My Data cover it. Also made the rule that GitHub never credits the tool or any agent; the `ready-for-agent` label became `ready-to-build`.
- Tested: `flutter analyze`; 51 unit tests; a temporary tour on a throwaway simulator through the form, errors, result, Home, restart on the real database, under-18 refusal and Delete All, with screenshots in English light and Arabic dark looked at; his simulator updated from database v3 to v4 with goals kept, and the profile appeared (screenshot).
- Not tested / risks: the pregnancy refusal only in unit tests; English dark and Arabic light result screens captured but not looked at; the Android build; `scale_flow_test` was changed to tap Skip but not rerun. A person's age comes from a birth year, so it can be off by one. 27 older commits still carry a co-author line; rewriting them needs a force push and his approval.
- Next: ticket #4.

### 2026-11-04: Agreed the next features and published the spec (issue #1)
- Decided: through `/grill-me`, Abdullah chose the plan listed under Decisions. He re-ran `/to-spec` without finishing `/setup-matt-pocock-skills`, which was taken as approval of GitHub Issues, the three test points and one spec.
- Changed: published the spec as GitHub issue #1, public, labelled `ready-for-agent`, a label created for it. No app or Pi code changed.
- Tested: nothing to run. The facts in the spec came from reading the code, and the plan itself is untested.
- Not tested / risks: one Gemini request per plate is a reasoned choice, not measured. The macro split, the 2 kg goal-update offer and the target weight checks are agent defaults he did not ask for. Real food capture on the real scale is still unverified.
- Next: build the body profile. Finish `/setup-matt-pocock-skills` if he wants `docs/agents/`.

### 2026-11-04: Applied the design system to the whole app
- Changed: new colors with a new dark mode, type, shapes and shared components across every screen, as a theme in `theme.dart` plus the components in `charts_and_gauges.dart`. Icons are now Material Symbols Rounded, cut to a 17 KB font in `mobile/assets/fonts`. New bottom bar. One main button per screen; Capture becomes secondary once a photo is chosen. Scale fault and simulated states now show on the Home card. Review tiles show Unknown for missing macros. Removed unused GlassCard and aiming overlay. No logic, API or database change. `docs/DESIGN.md` rewritten, `docs/APP_SCREENS.md` updated.
- Also fixed: Insights had two Arabic names; some small English text on Arabic screens; the Choose Meal Photo sheet overflowed on a phone, found while testing.
- Tested: `flutter analyze`; 35 unit tests; `scale_flow_test` on a throwaway simulator with a simulated scale and real Gemini (Saleeg, 240 g, 336 kcal, saved); a temporary screenshot tour of the main screens in all four language and theme modes, sheets in two, with no layout errors, and most of the screenshots looked at; not-connected states in English light; his simulator rebuilt and Home confirmed by screenshot, his data kept.
- Not tested / risks: the REAL scale with this design, which read "not connected" from his simulator at that moment; real food capture is still the top test. Not looked at after the change: the Failure sheet, Analyzing screen, Edit Meal, Name and Export sheets, dialogs, low-confidence and Gemini source badge colors, the wide sidebar, Android.
- Next: Abdullah to judge the look. Weak points the design system did not address are listed in `docs/APP_SCREENS.md` section 13, such as the phone camera being hard to reach.

### 2026-11-04: Wrote the current screens down for a redesign
- Decided: Abdullah wants to redesign the app with a design tool, and asked for a description of the current design, screens and buttons to give it. He has not said yet what direction he wants.
- Changed: added `docs/APP_SCREENS.md` and listed it in `docs/README.md`. No app or Pi code changed.
- Tested: written from reading every file in `mobile/lib/ui`, `theme.dart` and `strings.dart`. Only Home (empty day) was compared with a screenshot; other screens were not looked at.
- Next: when the app's screens change, update that document too. Any design he brings back still has to follow the App honesty rules.

### 2026-11-02: Added the frontend-design skill
- Changed: Abdullah pasted the `skills-lock.json` entry for `frontend-design` from `a public skills repo`, so it was installed in `.agents/skills/`. No app or Pi code changed.
- Careful: the installed hash starts `89496d5d`, and his pasted entry had `4eabc661`. Probably the skill was updated since his copy, but that was not checked. The skill pushes bold, new visual choices; the decision above still stands, so ask him what he wants before another redesign.
- Tested: the skill file was read and has instructions only. It has not been run.

### 2026-11-02: Added all the mattpocock skills
- Changed: Abdullah asked for the whole set (`npx skills add mattpocock/skills`), so all 38 skills are now in `.agents/skills/`, linked from `a local folder`. No app or Pi code changed.
- Careful: these are written for general software work, not for this project. Their advice does not override this file. `code-review` has the same name as a built-in the coding tool command. `git-guardrails-the tool-code` and `setup-pre-commit` change git or agent settings if run, so do not run them unless he asks.
- Tested: 38 folders, 38 working links, 38 lock entries. No skill has been run. The repo's `software-factory` skill was skipped by the installer because of a YAML error in its own file.

### 2026-11-02: Added the grill-me skill
- Changed: Abdullah ran `npx skills add mattpocock/skills --skill=grill-me`. Installed `grill-me` and `grilling` in `.agents/skills/`, linked from `a local folder`, pinned in `skills-lock.json`. `grill-me` only calls `grilling`, so it needs both. No app or Pi code changed.
- Careful: the installer ignores `--skill=name` and installs all 38 skills. Write `--skill name` with a space. The extra 36 were removed.
- Tested: only the files and links were checked. The skill has not been run; a new the coding tool session may be needed before `/grill-me` appears.

### 2026-11-02: Orange redesign reverted
- Decided: Abdullah saw the redesign on his simulator and asked to go back to the old design.
- Changed: reverted commits e6c80e7, 0177046 and d0229d6 (colors, fonts, logo, app icons, screens, `docs/DESIGN.md`). Kept the Arabic food categories and the alert wording. The redesign stays in git history.
- Tested: `flutter analyze`, 35 unit tests, and a screenshot of his simulator after rebuilding it.
- Next: ask him what he disliked: the orange only, or the whole look. Layout and color can change separately.

### 2026-11-02: Redesign installed on his simulator; status bar fixed
- Found: he saw "nothing changed" because the installed app was the old build from the night before. Rebuilt it on his iPhone 16 Pro simulator; his data was backed up first and held no meals.
- Fixed: the clock was white on cream when the app opened to Home, because the dark splash left a light status bar. The tour missed this.
- Tested: `flutter analyze`, unit tests, screenshot on his simulator, connected to the real scale.

### 2026-11-02: New brand and full front-end redesign (commit e6c80e7)
- Decided: Abdullah rejected the old look as only a starter demo, and said icons, images, fonts and colors may all change.
- Changed: new identity in `docs/DESIGN.md`: the letter م on a dial as logo and app icon, date-brown, laban and saffron
  palette, Instrument Serif and Amiri for numbers and titles, IBM Plex Sans Arabic for text, Phosphor icons. Every screen
  rebuilt around `brand.dart`: dark welcome and analyzing screens, Home on the calorie dial, Add Meal with the weight on a
  live dial (one turn = 1 kg), Review with an edge-to-edge photo that collapses into a bar, bar chart in Insights, ledger
  lists, custom tab bar with Add Meal in the middle. Removed unused `miqdar-food.png`.
- Also fixed: food categories in Arabic; alert wording.
- Tested: `flutter analyze`, 35 unit tests; every main screen checked by screenshot in English light and Arabic dark (not
  English dark or Arabic light); `scale_flow_test` on a simulated scale with real Gemini; connection and Zero on the REAL
  scale from the new screens.
- Not tested / risks: real food capture on the real scale; Android build; iPad and desktop layout; the small edit, photo
  and failure sheets were not looked at after the restyle. One real-scale test run hung for over 8 minutes; the rerun passed
  in 11 s and the cause is unknown.
- Careful: `phosphor_flutter` passes `flutter analyze` but does not build on Flutter 3.47. Icon fonts are bundled instead.
- Next: Abdullah to run `./run_simulator.sh` and judge the look; real food capture.

### 2026-11-02: Boot start, tunnel off, documents sorted, first test on the real scale (commit 43dcd74 and the next one)
- Decided: Abdullah said earlier requirements no longer bind the project, and to do what is best. Recorded under Decisions.
- Changed: the scale starts at boot on Wi-Fi only. The tunnel, which was running publicly with the camera open and no
  password, now needs the new "Miqdar Scale + Internet" icon. Removed the made-up `battery_pct`. `run_simulator.sh`
  defaults to the real scale. Pi updated and restarted; calibration unchanged.
- Documents: new `docs/API.md` checked against the code, because the old pages listed routes that do not exist
  (`/api/analyze`, `/sync/meals`). Old material moved to `docs/archive/`. README and mobile README rewritten. 400-sample
  report labelled as placeholder. `HARDWARE_INTEGRATION.md` is now `docs/HARDWARE.md`.
- Tested: 30 Python and 35 app tests. New app on a throwaway simulator against the real scale: connects, reads 0 g, Zero works.
  Startup entry launched by hand in the Pi's desktop session: scale runs, no tunnel.
- Mistake: killing the old terminal on the Pi also stopped the scale, for about a minute. Restarted. Rule added.
- Not tested / risks: real food capture; an actual reboot. `TECHNICAL_REFERENCE.md` was corrected where checked, not line by line.
- Next: put food on the real scale and capture; power-cycle the Pi once.

### 2026-11-02: Organized the repository and created this file (commit f1a015a)
- Changed: Abdullah asked for a shared file so agents stop losing context. Added `AGENTS.md`, `the local tool file` (loads it
  automatically in the coding tool) and `docs/README.md`. Moved the loose root documents into `docs/`; `AGENT_HANDOVER.md`
  is now `docs/TECHNICAL_REFERENCE.md` and the requirements file is `docs/archive/FRONTEND_REQUIREMENTS_V3.md`.
  Moved `test_recognition.py` into `evaluation/`. Scripts and Pi files were deliberately left in place.
- Found: the requirements document lists sign-in and more as P0. The previous agent removed those fake screens after
  checking only the hardware PDF. Abdullah later settled this: no accounts.
- Tested: Python tests and `flutter analyze` pass, all root scripts pass a syntax check, `evaluation/test_recognition.py --help` runs from its new place, no broken document links.
- Not tested / risks: no app or Pi code changed. Other tools (Cursor, Codex and similar) may need to be told to read this file.

### 2026-11-02: Finished the whole app (commit 3b2b262)
- Changed: removed fake sign-in, password reset, pairing, sync, account deletion and device stats. Added a real scale
  connection test, Delete All My Data and honest privacy text. Database v3 now keeps fat/fiber goals, track-only mode,
  meal notes and notice state; meal photos are kept and shown. Demo no longer writes to the real diary. The diary
  filter no longer removes meals elsewhere. A saved capture no longer reopens after restart. A slow Gemini model gets
  a second try when the others fail.
- Tested: 35 unit tests; end-to-end flow on a simulated scale with real Gemini; migration from v2; restart survival;
  buttons tapped on a simulator; screenshots in both languages.
- Not tested / risks: the real scale. Two end-to-end runs timed out while Gemini was overloaded; the retry was added
  after that. Export only copies to the clipboard. Log Again does not carry the photo.

### 2026-11-01: Rebuilt the core app around the real scale (commits 12bead2, d3aabd3)
- Changed: Add Meal has a big live weight and one Capture button. Review keeps Save always visible with Undo. No fake
  meals in totals. Arabic works. Welcome, language, theme and name are remembered.
- Tested: unit tests and flow test on a simulated scale.
- Risk: while testing, the app was uninstalled from his iPhone 16 Pro simulator, wiping its saved meals. Abdullah was told.

### 2026-11-01: Better Gemini analysis and speed (commits 28bf700, a015833, 19775fa)
- Changed: photo sent at 768 px, deadlines of 8 s per model and 35 s total, model fallback list, edible fraction for
  peel and bones, label reading, corrections, calorie plausibility check. The Pi refuses a weight that never settles.
- Tested: real scale with pomegranate (243 g, about 21 s, later faster). A benchmark used up the free daily quota on
  some models. Commit 19775fa says "25 test photos" for its accuracy figure; it was really about 10.
