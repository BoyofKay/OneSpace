# OneSpace

**Organize your life. Plan together. Stay connected.**

Meet OneSpace, your private assistant for everyday life.

From the things you need to do and the choices you’re weighing to the moments you want to remember, OneSpace brings everything that matters to you into one place.

Keep your calendar, tasks and notes together. When a plan takes more than a date on the calendar, you can compare options, keep track of the details and save the story of how it turned out.

Start with your own space and invite your partner whenever you're ready. You each keep your personal space and get a separate space to share.

<div lang="ar" dir="rtl">
<p><strong>نظّم حياتك. خطّط مع شريكك. وابقَ على تواصل.</strong></p>
<p>تعرّف على OneSpace، مساعدك الخاص في حياتك اليومية.</p>
<p>من المهام التي تنتظرك والخيارات التي تفاضل بينها إلى اللحظات التي تودّ أن تتذكّرها، يجمع OneSpace كل ما يهمّك في مكان واحد.</p>
<p>اجمع مواعيدك ومهامك وملاحظاتك معًا. وعندما تتطلّب خطتك أكثر من مجرّد موعد على التقويم، يمكنك مقارنة الخيارات ومتابعة التفاصيل وتدوين الحكاية كما عشتها.</p>
<p>ابدأ بمساحتك الخاصة وادعُ شريكك متى شئت. وعندما ينضمّ إليك، يحتفظ كل منكما بمساحته الخاصة وتصبح لكما مساحة مشتركة مستقلة.</p>
</div>

**Store names** · OneSpace: Life Organizer · <bdi lang="ar">OneSpace: حياتك في مكان واحد</bdi>

**Brand sign-off** · All You Need. OneSpace. · <bdi lang="ar">كل ما تحتاجه. في مكان واحد.</bdi>

- [English and Arabic store copy and release checks](docs/PROJECT_BOOK.md#d213-store-listings) · [Google Play](https://play.google.com/store/apps/details?id=live.onespace.app) · [App Store](https://apps.apple.com/app/id6848156579)
- Website: **https://onespace.live** (English, Arabic, Spanish, French, and German). Website source: public repo [BoyofKay/onespace-app](https://github.com/BoyofKay/onespace-app).
- Canonical launch policy pages: **https://onespace.live/privacy/** · **https://onespace.live/terms/** · **https://onespace.live/delete-account/**. Support: **https://onespace.live/support/**; FAQs: **https://onespace.live/faq/**. Old `.html` addresses redirect to these clean paths.
- [QA releases](../../releases) and [current release targets](docs/PROJECT_BOOK.md#3-current-release-targets).

**Continuing this project (any assistant): read [docs/PROJECT_BOOK.md](docs/PROJECT_BOOK.md) first.** It is the single document for how we work, the system, every decision (with overrides) and the history; all earlier documents are archived inside it.

## App overview

| Area | What you can do |
|---|---|
| **Today** | Review the day’s appointments, reminders and updates. Personal and shared items have distinct visibility labels. |
| **Plan** | Manage a calendar, lists, reminders and occasions. Compare options, record decisions and organize trips. |
| **Connect** | Keep a personal journal or create scrapbooks. With a partner, share check-ins, letters, gestures and experiences. |
| **Library** | Revisit memories, notes, places, contact cards, counters and saved items. |
| **Me** | Open account settings from the profile icon to manage language, display, privacy and sharing. |

Each person chooses English or Arabic independently. Keep brand strings in `OneSpaceBrand` and use the active locale in visible copy, invitations and exports.

## Architecture

| Part | Detail |
|---|---|
| App | Flutter (stable 3.50), `material_ui`, `supabase_flutter`, `flutter_quill`, `flutter_map`, Firebase Messaging (push only). Code in `lib/features/<area>/`, shared building blocks in `lib/core/`, themes in `lib/theme/`, Arabic phrases in `lib/l10n/phrases_ar.dart` (UI text goes through `tt()`). |
| Backend | Supabase project `ugwrpeduzyzrujkizqfo` (Seoul). Every table has RLS; the app uses only the publishable key. Schema history: `supabase/schema/0001…0133` (each change is a numbered file **and** a recorded migration). |
| Edge functions (app) | `onespace-push-delivery` (push via FCM), `onespace-account-purge` (account deletion). Source in `supabase/functions/`. |
| Edge functions (website) | `founder-join`, `founder-confirm`, `founder-admin`, `founder-unsubscribe`, `site-contact` — the Founder waitlist and website forms. They use their own `private.founder_*` tables and do not touch app tables. Source: `backend/founders/` in the website repo. |
| Demo data | Fictional couple Omar (Toronto) & Lina (London) in their own space, for website and store screens only (`private.demo_*`, migrations 0132–0133, D70). |

## Workflows (GitHub Actions)

| Workflow | When |
|---|---|
| Verify OneSpace iteration | Every iteration branch: `flutter analyze` + tests. |
| Build and publish OneSpace APK | Only when `release/READY_TO_BUILD.md` changes on `main` (or manual). Signed preview, install as an in-place update — never uninstall. |
| iOS build | Unsigned compile check until the Apple account exists. |
| Database backup | Scheduled backup (needs the backup secrets). |
| Screenshot robot | Runs from the website repo (`app-screens` workflow) against this code: `integration_test/screenshots_test.dart`, `tools/screenshots/`. |

## Develop

```
flutter pub get
flutter analyze
flutter test
flutter run --flavor qa --dart-define=ONESPACE_ENV=qa
```

Two apps, two backends (see the project book, section 1):
- **OneSpace QA** — package `onespace.qa`, QA Supabase project, test signing key under `tools/dev-signing/`; APKs in GitHub Releases (`qa-0.1.N`).
- **OneSpace** — package `live.onespace.app`, production Supabase project, Play upload key from GitHub secrets; built by the manual *Build OneSpace for Google Play* workflow and shipped through Play Console.

The old preview package `com.onespace.onespace.preview` is retired.

## Documents

- `docs/PROJECT_BOOK.md` — the one project document (process, system, decisions, history, archive of all earlier documents).
- `website/` — **archived** first version of the website (16 Nov). The live site is built from the public repo `onespace-app`; do not edit here.
