# Miqdar privacy policy

Miqdar is a student senior project: a kitchen scale with a camera, and an iPhone app that names the food,
weighs it and estimates its calories. This page explains what data the app handles and where it goes.
It says the same as **Profile → Privacy & Data** inside the app.

*Last updated: 4 December 2026.*

## What stays on your phone

Your meals, meal photos, goals, preferences, body profile, diabetes answers, water, weight and blood sugar
entries are stored only on your phone. Miqdar keeps no copy of them anywhere else, even when you sign in.
Deleting the app, or **Delete All My Data** in Privacy & Data, removes them.

## Food photos and Google Gemini

When you analyze food, its photo goes to Google Gemini with its weight and any note or description you
typed or said, so Gemini can name the food and estimate its nutrition. The request passes through Miqdar's
server, which runs on Supabase. That server keeps no photo. It counts only how many analyses each phone
asks for each day, so the service stays within its limits. Gemini's free plan allows Google to use what it
receives to improve its products, so avoid photographing people or private items. If you speak a
description, Apple's speech service may handle the audio.

## The Miqdar scale over the internet

When your phone is linked to a Miqdar scale over the internet, the scale's weight and photos reach your
phone through Miqdar's server. Only the linked phone can read them. The server deletes the photos after
about a day while the scale is on. The scale also keeps the photos it takes in its own storage.

## Your account (optional)

You do not need an account. Without one, the app uses an anonymous session with no name or email, to
count analyses and to link to a scale. If you choose **Sign in with Apple**, Miqdar's server keeps an
identifier from Apple, the email Apple shares (which can be a private relay address) and your name.
**Profile → Delete Account** deletes the account and everything the server holds about it.

## Barcodes

When you scan a barcode, only its number is sent to Open Food Facts, a free public food database, to look
up the product.

## Apple Health

Only if you turn it on in Profile, Miqdar writes your meals, water and weight to Apple Health and reads
your weight and blood sugar from it. That data stays on your phone and in Apple Health. It is never sent
to Miqdar's server, to Google, or used for advertising.

## What Miqdar does not do

No advertising and no tracking across apps or websites. Nothing is sold or shared for marketing. Health
data is never sent to Google.

## Children

Miqdar is not meant for children. The body profile refuses users under 18.

## Questions

Open an issue on the project's GitHub page,
[github.com/Abdullah11Kn/Miqdar](https://github.com/Abdullah11Kn/Miqdar/issues), or use **Send Beta
Feedback** in the TestFlight app.
