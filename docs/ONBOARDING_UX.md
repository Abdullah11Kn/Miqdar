# Getting Started: the design and the reasons behind it

Getting Started is what a new Miqdar user sees after Welcome: a few questions, one per page, that end in a daily
calorie and nutrient goal, then linking the scale and turning on reminders. It replaced a single long form on
2026-12-04. This document explains each design choice, the principle behind it, and where it shows on screen, so the
work can be explained in a report, on the poster or to an examiner.

Code: `mobile/lib/ui/getting_started/` (the pages and the pickers), `mobile/lib/ui/widgets/rolling_number.dart`, and
the goal calculation in `mobile/lib/models/body_profile.dart`. Tests: `mobile/test/getting_started_test.dart` and
`body_profile_test.dart`.

## The flow

| # | Page | How it is answered | Shown when |
|---|---|---|---|
| 1 | Let's work out your daily goal | Start, or Fill In from Apple Health | Always |
| 2 | Sex | Two cards | Always |
| 3 | Pregnant or breastfeeding | Two cards | Female |
| 4 | Age | A number wheel | Always |
| 5 | Height | A vertical ruler | Always |
| 6 | Weight | A horizontal ruler | Always |
| 7 | How active | Five cards, each with an example | Always |
| 8 | Goal | Lose, keep or gain | Always |
| 9 | Target weight | A ruler that ends at the current weight | Lose or gain |
| 10 | How fast | A slider with a recommended stretch | Lose or gain |
| 11 | Diabetes | Two cards | Always |
| 12 | About your diabetes | Type and insulin | Yes to diabetes |
| 13 | Your daily goal | The result, with how it was worked out | Always |
| 14 | Carbs per meal | The existing carb plan card | Yes to diabetes |
| 15 | Connect your Miqdar scale | Link a Scale, or Later | Always |
| 16 | Remind me to log meals | Turn On Reminders, or Not Now | Always |

Skip, at the top of every page before the result, goes straight into the app. Home then shows "Set your daily goal"
until the profile is done, and the answers given so far are kept for the session.

## Principles and where they are used

**One question per page (Hick's law, progressive disclosure).** The time to decide grows with the number of choices in
view. The old form showed about twelve fields at once. Each page now asks one thing, and questions that do not apply
are never shown: a man is not asked about pregnancy, and someone keeping their weight is not asked for a target.

**Recognition rather than recall (Nielsen's heuristics).** Typing "80" asks the user to recall and type. A ruler, a
wheel and cards let them recognise the answer and adjust it. Activity levels carry a concrete example ("Exercise 3 to
5 days a week") instead of a bare label like "Moderate", so people judge themselves the same way.

**Good defaults, close to the likely answer.** Every ruler and wheel starts at a typical value for an adult in Saudi
Arabia of the chosen sex (about 170 cm and 80 kg for men, 157 cm and 68 kg for women, age 25), so most people only
nudge it. Abdullah asked for this so the flow is quick at the expo. The values are only starting points; nothing is
saved until the user moves on.

**Fill from data the user already has.** Apple Health often knows sex, birth date, height and weight. "Fill In from
Apple Health" brings them in, and each page still waits for the user to confirm, with a "From Apple Health. Check it is
right." label, because people sometimes enter those values carelessly in Health.

**Fewer taps (Fitts's law, the thumb zone).** The main action is a full-width button at the bottom, where a thumb
reaches on a large phone. A choice card moves on by itself about a quarter of a second after it is tapped, long enough
to see the tick, so single-choice pages need one tap instead of two.

**Feedback for every action.** The ruler clicks under the finger (a light haptic at each kilogram or centimetre) and
snaps to 0.1 kg or 1 cm after a fling. The big number above it rolls digit by digit like a mechanical counter, so the
eye sees the change without reading. Selected cards take an ink outline and a green tick.

**Visible progress (the goal-gradient effect).** A bar at the top fills as the user goes. People speed up and drop out
less when they can see the end. The bar counts only the pages this user will see.

**Safety built into the controls, not only into error messages.** The target ruler ends at the current weight, so a
"lose" target cannot be above it, and it stops at the lowest healthy weight for the user's height. The pace slider
offers nothing faster than 1% of body weight a week, and the goal never goes below a safe minimum (1,200 kcal a day
for women, 1,500 for men). Mistakes are prevented rather than reported afterwards.

**Advice that is honest and shown where the choice is made.** The pace slider shows, in kilograms, a green stretch
labelled Recommended: losing about 0.5 to 1% of body weight a week, the common sports-nutrition guide for keeping
muscle; gaining about 0.25 to 0.5% a week, so less of the gain is fat. The screen speaks in kilograms only, as Abdullah
asked, and shows the date the target would be reached at that pace. "Why this range?" gives the reason, marked as
general guidance and not medical advice.

**The peak-end rule.** People judge an experience mostly by its best moment and its end. The result is the peak: the
calorie goal rolls into place inside a ring that draws itself, the three macronutrient bars fill one after another,
and one firm haptic marks the end.

**Explain the result (transparency builds trust).** "How we worked this out" shows the calculation with the user's own
numbers: the Mifflin-St Jeor equation, the activity factor, the daily deficit or surplus (7,700 kcal per kg), the
rounding or the safe minimum, and how protein, fat and carbs are split. The result is marked as an estimate.

**No fake waiting.** Many apps show a "calculating your plan" screen to seem thorough (the labour illusion). The
calculation here is instant, so the result appears at once. A made-up delay would be a dark pattern.

**Ask for permission at the moment it makes sense.** Notification permission is asked only when the user taps Turn On
Reminders, after seeing exactly what the two reminders look like. Apple Health permission is asked only from Fill In
from Apple Health.

**Reminders that respect attention.** Two reminders, lunch at 2 pm and dinner at 10 pm, and each is skipped on a day
that meal is already logged. Reminders that fire after the user has already logged train them to ignore or turn off
notifications. Times can be changed in Profile, and they pause in Ramadan mode as before.

**Ask only what changes something.** An allergy question was considered and left out: the app does not yet warn about
allergens, so asking would imply a protection that does not exist. A name question was left out because Sign in with
Apple already gives the name.

## Motion

- Pages move on a shared axis, as in Material's motion system: the old page fades out in the first third while the new
  one slides in from the side the user is moving towards and fades in after it, so two pages never overlap. Going back
  reverses the direction. In Arabic every direction is mirrored.
- Rulers run with the reading direction: in Arabic, numbers grow to the left. Height grows upwards.
- The rolling digits take their idea from mechanical counters (and from a web component Abdullah liked): each column
  turns separately, a short moment after the column to its right, and a digit that does not change stays still. No
  bounce, matching the rest of the app.
- With Reduce Motion on, pages cross-fade, numbers change in place and the result appears complete.

## Accessibility

- Rulers, the wheel and the pace slider are adjustable controls for VoiceOver: swipe up or down to change the value,
  and the value is read with its unit.
- The big numbers are announced when they change. Page titles are headings.
- Every page works in English and Arabic, light and dark. Text that can run long, such as the Apple Health label and
  the big number with its unit, shrinks or wraps rather than running off the screen.

## Sources

- Hick's law and Fitts's law: Laws of UX, lawsofux.com.
- Jakob Nielsen, "10 Usability Heuristics for User Interface Design", Nielsen Norman Group.
- Goal-gradient effect: Kivetz, Urminsky and Zheng (2006), Journal of Marketing Research.
- Peak-end rule: Kahneman, Fredrickson, Schreiber and Redelmeier (1993), Psychological Science.
- Labour illusion: Buell and Norton (2011), Management Science.
- Material Design 3, Motion: the shared axis pattern.
- Apple Human Interface Guidelines: onboarding, requesting permission, right-to-left layouts.
- Weight-loss rate and muscle: "The Impact of the Rate of Weight Loss on Body Composition and Metabolism" (2022), Current
  Obesity Reports (PubMed 35133628); Garthe et al.
  (2011), Int J Sport Nutr Exerc Metab (0.7% versus 1.4% a week in elite athletes); International Society of Sports
  Nutrition position stand (PMC5470183).
- Mifflin-St Jeor equation: Mifflin et al. (1990), American Journal of Clinical Nutrition.

## Not yet checked

- Seen on a throwaway iPhone 16 Pro simulator in English light and Arabic dark, filmed end to end. Not yet on a real
  iPhone: the haptics, the feel of the ruler under a real finger, and Apple Health with real data.
- Fill In from Apple Health has only run against a fake in tests; the simulator has no Health data.
- No user testing: the claims above are design principles applied, not measured improvements.
