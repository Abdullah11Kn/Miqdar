# Miqdar documentation

Start with [AGENTS.md](../AGENTS.md): current state, rules, decisions and the change log.
When a document disagrees with the code, the code is right.

## Current

| Document | What it covers |
|---|---|
| [TECHNICAL_REFERENCE.md](TECHNICAL_REFERENCE.md) | How the scale, backend and app work, and how to run them |
| [API.md](API.md) | Scale REST API, checked against the code |
| [HARDWARE.md](HARDWARE.md) | Wiring, Raspberry Pi and calibration |
| [TESTFLIGHT.md](TESTFLIGHT.md) | Publishing the app on TestFlight for the expo: the release script, the App Store Connect steps and the text to paste |
| [PRIVACY_POLICY.md](PRIVACY_POLICY.md) | The public privacy policy, the URL given to Apple; keep it the same as Privacy & Data in the app |
| [EXPO_DISPLAY.md](EXPO_DISPLAY.md) | The looping film for an upright monitor at the expo: how to run it on this Mac or another computer, what it shows, how to change it |
| [DESIGN.md](DESIGN.md) | The design system: colors, type, components and rules |
| [APP_SCREENS.md](APP_SCREENS.md) | Every screen and control as they are now |
| [ONBOARDING_UX.md](ONBOARDING_UX.md) | Getting Started, the first-run questions: each design choice, the UX principle behind it and its source, for reports and the poster |
| [ADDITION_TRIALS.md](ADDITION_TRIALS.md) | How to measure the 90% food-addition requirement on the real scale, record it and show it; the log, a simulated example and the scoring script are in `evaluation/addition_trials/` |
| [REPORT_3_INPUT.md](REPORT_3_INPUT.md) | Full technical record for Report 3: all work from 12 October to 5 November 2026, excluding the new design |
| [NOTEBOOK_3_CONTEXT.md](NOTEBOOK_3_CONTEXT.md) | Everything since the Second Design Notebook, for an AI model that writes the Third: undated on purpose, with a section the team fills in (meetings, feedback, other disciplines) |
| [POSTER_CONTEXT.md](POSTER_CONTEXT.md) | Short context about the software (ICS) work for an AI tool that makes the poster, with what may and may not be claimed |
| [research/diabetes-carb-guidance.md](research/diabetes-carb-guidance.md) | What diabetes bodies say about carbs per meal and snack, carb portions, net carbs, Ramadan meals and disclaimers, with sources |
| [research/reports/Calorie app feature gaps.md](<research/reports/Calorie app feature gaps.md>) | What leading calorie, AI photo, smart-scale, diabetes and Saudi apps offer, what users value, and a ranked list of features Miqdar lacks; notes behind it in research/research_notes/ |
| [agents/](agents/) | Where issues live, the label names and the domain document rules, for the skills that use them |

Next to their own code: [database/README.md](../database/README.md), [mobile/README.md](../mobile/README.md),
[database/reference_images/CAPTURE_GUIDE.md](../database/reference_images/CAPTURE_GUIDE.md).

## Archive

[archive/](archive/) is kept for history only. **Do not follow these as instructions**: they describe older designs,
servers or plans.

| Document | Why it is archived |
|---|---|
| FRONTEND_REQUIREMENTS_V3.md | Early proposal. Abdullah decided on 2026-11-02 it no longer binds the project |
| API_OLD_SERVER.md, API_CONTRACT.md | Older APIs, replaced by API.md |
| INTEGRATION_GUIDE.md | How an earlier code bundle was merged |
| GEMINI_SERVER_SETUP.md | Gemini on the server, no longer the default path |
| VERIFICATION.md | Test results from August 2026 |
| CHANGELOG_1.1.md | Version 1.1 changes. New changes go in AGENTS.md |
| FIGMA_TO_FLUTTER.md, MOBILE_DESIGN_QA.md, MOBILE_REST_CONNECTION.md | The first app design |
| handover/ | Original hardware handover PDFs |

The 400-sample report in `evaluation/` is placeholder data, and `evaluation/addition_trials/SIMULATED_EXAMPLE.csv` is invented to show a format. Do not quote either as results.
