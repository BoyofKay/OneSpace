---
name: robot-run
description: Run the OneSpace screenshot and tutorial-video robot (screenshots.yml) end to end - exposure check, owner visibility change, dispatch, watch, review frames, import into the website, tell the owner when the repo can go private again.
disable-model-invocation: true
argument-hint: "[sets, e.g. tutorial-en or tutorial.experiences+letters-en,core-en,core-ar]"
---
Follow AGENTS.md (cost and visibility rules) and PROJECT_BOOK §2. Sets: `$ARGUMENTS` (default: ask the owner which sets).

1. **Prepare.** The robot code is `integration_test/screenshots_test.dart`; sets are `core|themes|together|video|tutorial` × `en|ar`, and `tutorial.<scene>+<scene>-en` films only those scenes. Run `flutter analyze integration_test/screenshots_test.dart`. Commit and push the iteration branch (a branch push triggers nothing).
2. **Exposure check.** Run the `exposure-auditor` agent. Stop if it reports a FAIL.
3. **Ask the owner** to make `BoyofKay/OneSpace` public, naming: repository, branch, workflow `screenshots.yml`, sets, expected duration (tutorial ≈ 25 min; all screenshot sets ≈ 70 min). Do not change visibility yourself.
4. **Verify** `gh api repos/BoyofKay/OneSpace -q .visibility` is `public`, then dispatch:
   `gh api -X POST repos/BoyofKay/OneSpace/actions/workflows/screenshots.yml/dispatches -f ref=<branch> -f 'inputs[sets]=<sets>'`.
   Bundle every set needed into ONE run; the workflow has a concurrency group, so a second dispatch only queues.
5. **Watch** with a background loop until the run is `completed`. Report the conclusion; on failure read the failing step's log and retry only what failed. Never cancel a run the owner asked to keep.
6. **Review.** Clone the `app-screens` branch (shallow) into the scratchpad. Check `logs/*.log` for `SCENE_WARN` / `SCENE_MISS`. For every clip, extract one frame from the middle of each chapter (`videos/<lang>_<clip>.chapters.json`) and look at them: the frame must show what the caption says.
7. **Tell the owner it is safe to make the repo private** as soon as every job is terminal and the outputs are on `app-screens`.
8. **Import** into the website repo (`onespace-app`, its iteration branch): `python3 tools/import_screens.py <app-screens checkout>`, then `python3 build.py` and the site checks; publish a private preview for the owner. Nothing goes live without the owner's approval.
9. Record the run id, sets, findings and open retakes in PROJECT_BOOK §5/§6 at the end of the iteration.
