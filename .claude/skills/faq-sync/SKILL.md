---
name: faq-sync
description: Apply a change to the shared OneSpace FAQ (website content/faq/*.json) and regenerate the app FAQ so both stay identical.
disable-model-invocation: true
argument-hint: "[what to change in the FAQ]"
---
The single source is `content/faq/*.json` in the website repository `onespace-app` (EN, AR, ES, FR, DE; `where`: both|web|app; `tutorial`: true opens `tutorials.html#<id>`).

1. Edit the JSON there (all five languages for every text you add or change). Keep answers as short `p` / `steps` / `bullets` blocks.
2. Website: `python3 build.py` then `python3 tests/check_site.py`, `tests/check_content_completion.py`, `tests/check_locale_editorial.py`.
3. App (this repo): `python3 tools/faq/sync_faq.py ../onespace-app`, then `flutter test test/faq_shared_source_test.dart test/arabic_coverage_test.dart`.
4. Run the `l10n-reviewer` agent on the changed texts.
5. Commit in both repos on their iteration branches; the app change reaches users with the next QA APK, the website change when the owner approves the merge.
