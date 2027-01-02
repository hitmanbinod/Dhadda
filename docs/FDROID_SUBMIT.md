# Submitting Dhadda to F-Droid (step-by-step)

Not before about **2027-03-08**: F-Droid asks for 6 months of public development, and the GitHub repository dates from
2026-09-08. How the build works and what is not verified: `docs/FDROID.md` §6.

**First attempt:** [merge request 52264](https://gitlab.com/fdroid/fdroiddata/-/merge_requests/52264), October 2026, for
1.4.0. F-Droid closed it twice: "Merge Request template is not followed". Its builds never ran, because GitLab had not
verified the account. The fork `hitmanbinod/fdroiddata` and its branch `com.dhadda.expense` still hold the old recipe.

Steps marked (owner) need the owner's own accounts or yes.

## 1. A release with the F-Droid file

1. Release a version after 1.19.0 as usual (`docs/RELEASE.md`). The draft must have `dhadda-vX.Y.Z-fdroid.apk`.
   Publishing it needs the owner's yes.
2. Install that file over the GitHub version on a phone: entries, receipts and a backup must all work. This is the only
   build with SQLite compiled by us.

## 2. Fill in the recipe

In `fdroid/com.dhadda.expense.yml` set `versionName`, `versionCode`, `commit` (all 40 characters),
`CurrentVersion` and `CurrentVersionCode`:

```text
git rev-parse vX.Y.Z
node fdroid/scan_sim.js      # must say OK
```

Check `fastlane/metadata/android/en-US/`: the description and screenshots match the app, and
`changelogs/<versionCode>.txt` exists (at most 500 characters).

## 3. Update the fork (owner)

1. On GitLab, bring the fork's `master` up to date, delete the old branch `com.dhadda.expense` and make it again from
   `master`. The fork must be public and the branch not protected.
2. Add the recipe as `metadata/com.dhadda.expense.yml`, without the comment lines at its top and with LF line endings.
   No other file may change.
3. The build and the comparison with our signed file run in the pipeline. If it fails with "user not being verified",
   F-Droid's form says not to give GitLab a phone number or card: leave a note in the merge request and they start it.
   If the files differ, its log and [F-Droid's guide](https://f-droid.org/docs/Reproducible_Builds/) show where.

If they cannot be made identical, remove `binary` and `AllowedAPKSigningKeys`. F-Droid then signs with its own key, and
people must reinstall (after a backup) to move between the two copies. That is the owner's decision.

## 4. Submit (owner)

Open a new merge request from that branch to `fdroid/fdroiddata` with the title "New app: Dhadda". GitLab puts F-Droid's
form in the description: **keep it, answer both questions, attach screenshots and go through every checkbox.** Do not
replace it with text of our own. Mention merge request 52264. One question to expect: the form asks for a file per phone
type when the app is large. Ours is one file of about 89 MB, so that people can switch to and from GitHub.

Answer the reviewers' questions, and answer honestly if they ask whether AI wrote code. Of 40 new apps accepted around
New Year 2027, half had waited more than 22 days, one 154.

## Afterwards

F-Droid looks for new tags by itself and builds each new release. From 2027 Google asks developers to register apps
shared outside Google Play as well: see "Installing outside an app store" in `docs/PLAY_STORE.md`.
