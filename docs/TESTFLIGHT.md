# Publishing Miqdar on TestFlight

How to get Miqdar onto visitors' phones for the expo (issue #45, ticket #51). The Mac side is one
script. The steps in App Store Connect can only be done by the account owner, in a browser. Each step
says how long Apple usually takes.

## What is already done

- The release build holds no Gemini key. Food goes through Miqdar's server, which checks a daily
  allowance: 60 analyses per person and 2,000 in all each day (UTC).
- `ITSAppUsesNonExemptEncryption` is false (the app uses only standard HTTPS), so Apple does not ask
  about encryption on every upload.
- The app has a privacy manifest (`mobile/ios/Runner/PrivacyInfo.xcprivacy`) and a public privacy
  policy ([PRIVACY_POLICY.md](PRIVACY_POLICY.md)).
- Sign in with Apple works and is optional. Delete Account is in Profile, as Apple requires.
- The test-only button Load Test Data is hidden in release builds. Skip in Getting Started is shown in
  every build on purpose, so expo visitors can go straight into the app.
- `./release_testflight.sh --no-upload` was run with signing off: analyze, the tests, the archive and
  the key check all passed (build 135).

## 1. The paid team in Xcode (waiting for Apple)

When the "Welcome to the Apple Developer Program" email arrives: Xcode → Settings → Accounts → your
Apple ID → Sign Out, then Sign In. A team without "(Personal Team)" in its name should appear.

## 2. Create the app in App Store Connect (5 minutes, once)

[appstoreconnect.apple.com](https://appstoreconnect.apple.com) → Apps → **+** → New App:

| Field | Value |
|---|---|
| Platforms | iOS |
| Name | MiqdarApp (created 2026-12-05 on the publishing team) |
| Primary language | English (U.S.) |
| Bundle ID | `sa.edu.kfu.miqdarMobile` (if it is not in the list, run step 3 once with `--no-upload`; Xcode registers it) |
| SKU | `miqdar-1` |
| User access | Full access |

## 3. Build and upload (about 10 minutes, on the Mac)

```bash
./release_testflight.sh
```

It picks the paid team (and changes the Xcode project to it: commit that change), runs the checks,
builds, refuses to upload if any Gemini key is inside, and uploads. Apple then processes the build for
5 to 30 minutes. Each new commit can be uploaded once, because the build number is the commit count.

## 4. Test information (once)

App Store Connect → Miqdar → TestFlight → **Test Information**. Paste:

**Beta App Description**

> Miqdar is a smart kitchen scale with a camera, made as a senior project. Put food on the scale and
> the app names it, weighs it and estimates its calories and nutrients, with Saudi and Gulf dishes in
> mind. Without the scale, you can photograph your meal or describe it. Your diary stays on your phone.
> English and Arabic, light and dark.

**Feedback Email**: your own address.

**Marketing URL**: leave empty. **Privacy Policy URL**:
`https://github.com/Abdullah11Kn/Miqdar/blob/feature/scale-live-flow/docs/PRIVACY_POLICY.md`

**Beta App Review Information**: your name, phone and email. **Sign-in required**: No.

**Review Notes**

> Miqdar works with our kitchen scale (a Raspberry Pi with a load cell and camera), which the reviewer
> will not have. Everything else works without it:
> - Welcome → Get Started answers a few questions, one a page, and shows the daily goal (or Skip),
>   then Add Meal → Take a Photo (or "No Time to
>   Weigh?" to describe a meal in words). The app names the food and estimates its nutrition.
> - Welcome → "Try with Sample Data" shows a filled diary without entering anything.
> - Profile → Showcase Scenarios opens ready-made sample diaries (everyday use, diabetes, Ramadan).
> An account is optional. Sign in with Apple works, and Profile → Delete Account deletes the account.
> The Google button only says that Google sign-in is not available yet.
> "Link a Scale" pairs the phone with our scale by scanning a QR code on its screen. It needs the
> physical scale, so it cannot be tried in review.
> Apple Health is optional (Profile → Apple Health) and only writes meals, water and weight, and reads
> weight and blood sugar.

## 5. Testers

- **Your team (internal, no review):** TestFlight → Internal Testing → + → add yourself and teammates
  (they must be users in App Store Connect). They can install as soon as processing finishes.
- **Expo visitors (external, needs Beta App Review):** TestFlight → External Testing → + → group
  "Expo" → add the build → **What to Test**: "Link to the Miqdar scale at our booth: Tap to connect →
  Link a Scale → scan the code on its screen, then weigh food." → Submit for Review. The first review
  usually takes about a day; later builds are often approved within hours. Then turn on **Public
  Link**, set a tester limit (for example 200), and make a QR code of the link for the booth.

Visitors install TestFlight from the App Store, open the public link, and install Miqdar. A TestFlight
build expires after 90 days.

## Before the expo

- **Gemini billing.** The free plan allows about 20 requests a day per model, which a busy booth uses
  up in minutes. Turn on billing in Google AI Studio with a monthly spending cap.
  The server's own limits are secrets on the `gemini` function: `MIQDAR_GEMINI_PER_USER_DAY` and
  `MIQDAR_GEMINI_TOTAL_DAY`.
- **The scale online.** On the expo's network (or a hotspot), run `./put_scale_online.sh` from the Mac
  once, or simply start the scale: it links over any internet by itself.
- **One phone at a time.** A newer link takes the scale from the previous phone; the touchscreen's
  Link a Phone screen has Release Phone for handing over.
