---
name: close-iteration
description: Close a OneSpace iteration per PROJECT_BOOK §2 - FAQ review, book update (decisions, state, history), checks, merge into main, report.
disable-model-invocation: true
---
Use for the current `iteration/YYYY-MM-DD-topic` branch of the OneSpace app repository (and the matching branches in onespace-app / OneSpace-Command when the iteration touched them).

1. **Scope.** List what the iteration changed (`git log --oneline origin/main..HEAD`, per repo) and anything still open.
2. **Checks.** App: `flutter analyze --no-fatal-infos` and `flutter test`. Website: `python3 build.py` and all `tests/check_*.py` except the live ones. Command Center: `npm test` and `npm run build`. Report real results; do not weaken tests.
3. **FAQ review (D109).** If the iteration changed user-visible behaviour, update `content/faq/*.json` in the website repo (five languages), run `python3 tools/faq/sync_faq.py ../onespace-app` here, and run `flutter test test/faq_shared_source_test.dart`.
4. **Project book** (`docs/PROJECT_BOOK.md`): add dated decisions to §4 (next Dnn number), update §5 current state (including open decisions and reminders for the owner) and §6 history. A decision that replaces an older one: mark the older one "OVERRIDDEN by Dnn (date)" and keep it. Never delete a decision.
5. **Merge** each iteration branch into its repo's `main` with a merge commit; use `[skip ci]` only for documentation-only commits. Remember: the website's main is published by GitHub Pages and the Command Center's main is deployed by Workers Builds, so those merges need the owner's go-ahead for going live. Do not touch release markers.
6. **Report**: commits/refs per repo, tests run and results, what is live vs. waiting for the next QA APK, and any owner action needed.
