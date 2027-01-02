# Submitting Dhadda to F-Droid (step-by-step)

Not before about **2027-03-08**: F-Droid asks for 6 months of public development, and the GitHub repository dates from
2026-09-08. How the build works and what is not verified: `docs/FDROID.md` §6.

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

## 3. Test on F-Droid's system (owner: GitLab account)

1. Sign up at <https://gitlab.com> and fork <https://gitlab.com/fdroid/fdroiddata>.
2. In the fork, make a branch `com.dhadda.expense` and add the recipe as `metadata/com.dhadda.expense.yml`, without the
   comment lines at its top.
3. The fork's pipeline builds the app and compares it with our signed file. Nothing is submitted yet. If the files
   differ, its log and [F-Droid's guide](https://f-droid.org/docs/Reproducible_Builds/) show where.

If they cannot be made identical, remove `binary` and `AllowedAPKSigningKeys`. F-Droid then signs with its own key, and
people must reinstall (after a backup) to move between the two copies. That is the owner's decision.

## 4. Submit (owner)

Open a merge request from that branch to `fdroid/fdroiddata`, named "New App: com.dhadda.expense", and fill in its form.
Answer the reviewers' questions, and answer honestly if they ask whether AI wrote code. Of 40 new apps accepted around
New Year 2027, half had waited more than 22 days, one 154.

## Afterwards

F-Droid looks for new tags by itself and builds each new release. From 2027 Google asks developers to register apps
shared outside Google Play as well: see "Installing outside an app store" in `docs/PLAY_STORE.md`.
