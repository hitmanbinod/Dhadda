# Contributing to Dhadda

Thank you for helping. Dhadda is a small, private, offline app, and changes should keep it that way.

## Report a problem or suggest an idea

[Open an issue](https://github.com/hitmanbinod/Dhadda/issues/new/choose). Issues are public, so remove real amounts,
names and account numbers from screenshots and messages. Report security problems privately instead: see
[SECURITY.md](SECURITY.md).

## Change the code

Open an issue before you start on a new feature or a new dependency, so that the work is not wasted.

1. Fork the repository and make a branch from `master`, such as `fix/calendar-range` or `feat/bill-reminder`.
2. Set up the project as the [README](README.md#build-from-source) describes.
3. Make one change per pull request, with tests for changed behaviour.
4. Run the checks that GitHub also runs:

   ```sh
   flutter analyze --no-fatal-infos
   flutter test
   python scripts/sync_tokens.py --check
   ```

5. Open a pull request against `master`. Add screenshots if the change can be seen.

## Ground rules

- No analytics, ads, accounts or cloud services.
- Use the shared widgets and design tokens, as [docs/DESIGN_SYSTEM.md](docs/DESIGN_SYSTEM.md) describes. Do not put
  colours or sizes directly in a screen.
- **Account** means whose books an entry belongs to. **Payment** means how it was paid. Do not mix the two.
- Never commit keystores, `key.properties`, `.env` files or other secrets.

## Commit messages

Start with the kind of change, then say what it does for the user:

```text
fix(calendar): keep the chosen day when the month changes
feat(groups): remove a person from the group page
docs: describe encrypted backups
```

Contributions are licensed under the [Apache License 2.0](LICENSE).
