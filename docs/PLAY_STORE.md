# Getting ready for Google Play

Decided 2026-12-26: Dhadda will also go on Google Play later. GitHub and F-Droid stay. Order, decided
2027-01-02: F-Droid first (`docs/FDROID_SUBMIT.md`), then Google Play. This
replaces "No Google Play" in older documents. Rules were read on 2026-12-26; read them again
before submitting.

## SMS (`READ_SMS`)

An app that is not the phone's SMS app may read SMS for budgeting only under an exception named
"SMS-based money management". Google reviews each request and may refuse
([policy](https://support.google.com/googleplay/android-developer/answer/10208820)).

| Google asks for | Dhadda |
|---|---|
| The declaration form in Play Console | At submission |
| SMS reading is a core feature, stated clearly in the store description | Yes, in `full_description.txt` |
| An explanation in the app before Android's question, with a clear yes or no | Yes (`askForSms`) |
| A video of the explanation, yes, no, and the feature working | At submission |
| A privacy policy, in the app and on a public link, even if nothing leaves the phone | In the app (Settings > Private by design) and in `PRIVACY.md`. Public link still to do |
| Only payment messages used; nothing sent, sold or used for ads | Yes. Whole messages are never saved or sent; entries keep the payment's amount, date, shop and remark, and codes recognise a message again |
| The app still works after a refusal | Yes |

**If Google refuses:** ship the Play version without `READ_SMS`, and keep it in the GitHub and
F-Droid versions. This needs a separate build variant. Not started.

## SMS as it arrives (`RECEIVE_SMS`)

Only for "Ask right away" (Settings > Automatic tracking, off by default): a notification after
each payment. It falls under the same declaration and exception as `READ_SMS`; name both in the
form and show the switch, its explanation and the notification in the video. The receiver
(`SmsReceiver`) is disabled in the manifest and enabled only while the switch is on. It passes on
no text: it waits for the message to reach the inbox, then reads it there as a scan does.
A build without `READ_SMS` must drop `RECEIVE_SMS` and the receiver too.

## Updates in the app

Google Play does not let an app update itself from anywhere else. The updater and its
`REQUEST_INSTALL_PACKAGES` are left out of an app bundle automatically (`updaterBuild` in
`android/app/build.gradle.kts`). Before submitting, check that the bundle's manifest does not list it.

## Notifications (4.2, payment apps, from 1.18.0)

Read on 2026-12-26: Google Play's
[permissions policy](https://support.google.com/googleplay/android-developer/answer/16558241) has
no rule, allowed-use list or form for notification access. That is not a promise that a review
will pass. The general
[user data rules](https://support.google.com/googleplay/android-developer/answer/10144311) apply:
explain in the app first, ask for a clear yes, collect nothing before it, and list it in the
privacy policy and the Data safety form. Importing a statement file (4.3)
needs no permission.

Do not add `QUERY_ALL_PACKAGES` to find payment apps: Google Play treats the list of installed
apps as personal data and
[restricts that permission](https://support.google.com/googleplay/android-developer/answer/10158779).
4.2 names the known payment apps in the manifest and, for "Add another app", sees the apps that can be opened through a
`MAIN`/`LAUNCHER` intent in `<queries>`. That needs no permission or form, but the list is still personal data under the
user data rules: it is read only while the owner picks an app, not kept and never sent, and the privacy text says so.

## Installing outside an app store

- Play Protect blocks apps downloaded from a browser, a chat or a file manager in some countries
  if they ask for SMS or notification access. Google's page does not list the countries
  ([guidance](https://developers.google.com/android/play-protect/warning-dev-guidance)).
- Android can also refuse sensitive settings to such apps until the user opens the app's info
  page and picks "Allow restricted settings"
  ([help](https://support.google.com/android/answer/12623953)).
- From 2027 Google plans to ask every developer, worldwide, to verify who they are. Apps from
  unverified developers will need extra steps to install
  ([guide](https://developer.android.com/developer-verification)).

## Account and testing

A personal developer account made after 13 November 2023 must first run a closed test with at
least 12 testers for 14 days in a row
([requirement](https://support.google.com/googleplay/android-developer/answer/14151465)).

## Still to check

- Google's declaration for the foreground service (`FOREGROUND_SERVICE_DATA_SYNC`, Link to PC).
- Rules for exact alarms (`SCHEDULE_EXACT_ALARM`, reminders).
- The Data safety form, including Link to PC and unencrypted traffic on the home network.
- Signing and the app bundle format.
