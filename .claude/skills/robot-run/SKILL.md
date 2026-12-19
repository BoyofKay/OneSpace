---
name: robot-run
description: Run the OneSpace screenshot robot end to end from the website repository (its free app-screens workflow) - dispatch, watch, review frames, import into the website. The app repository's own robot workflow was retired on 19 Dec 2026.
disable-model-invocation: true
argument-hint: "[sets, e.g. core,themes] [langs, e.g. [\"en\",\"ar\"]] [device: phone|iphone|ipad]"
---
Follow AGENTS.md and PROJECT_BOOK §2. Arguments: `$ARGUMENTS` (default: ask the owner which sets, languages and device).

The robot code stays in this repository (`integration_test/screenshots_test.dart`, `test_driver/`, `tools/screenshots/`), but it runs only from the **website** repository `BoyofKay/onespace-app`, workflow `app-screens.yml`. That repository is public, so its runs cost no GitHub minutes and no visibility change is needed. It checks out this private repository with the read-only secret `APP_REPO_TOKEN` and signs in as the fictional demo couple (`DEMO_PASSWORD`).

1. **Prepare.** Robot changes go on this repository's iteration branch and must be merged into `main` first: the website workflow checks out `main` of this repository. Run `flutter analyze integration_test/screenshots_test.dart` when Flutter is available.
2. **Dispatch** (sets run in this order: core, together, themes, video; device `phone` for the website, `iphone` or `ipad` for App Store screenshots):
   `gh api -X POST repos/BoyofKay/onespace-app/actions/workflows/app-screens.yml/dispatches -f ref=main -f 'inputs[sets]=<sets>' -f 'inputs[langs]=<langs JSON>' -f 'inputs[device]=<device>'`.
   Bundle everything into ONE run; the workflow has a concurrency group on the demo space, so a second dispatch only queues.
3. **Watch** until the run is `completed`. Report the conclusion; on failure read the failing step's log and retry only what failed.
4. **Review.** Clone the website repository's `app-screens` branch (shallow) into the scratchpad. Check `logs/*.log` for `SCENE_WARN` / `SCENE_MISS`, and look at the images (and one frame per clip chapter): each must show what its caption says.
5. **Import** on the website's iteration branch: `python3 tools/import_screens.py <app-screens checkout>`, then `python3 build.py` and the site checks. Nothing goes live without the owner's approval.
6. Record the run id, sets, findings and open retakes in PROJECT_BOOK §5/§6 at the end of the iteration.
