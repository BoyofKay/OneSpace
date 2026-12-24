# OneSpace QA — Inviting and joining in Connect (24 Dec 2026, D233)
Require-Firebase-Config: true

One Android QA release from PR #206. App only, no database change. The owner approved this build. No Production or store release.

- Someone without a partner opens Connect: "Better with your partner" shows "Invite my partner" and "I have an invitation code".
- Send an invitation and go back: the button is now "Manage invitation". Cancel the invitation: it is "Invite my partner" again.
- Tap the arrow: only the header stays. Close and reopen OneSpace: it is still collapsed.
- Tap "I have an invitation code", enter a code and join: both people are in one shared space and the section is gone.
- Today no longer shows these buttons. The first screen and "Skip for now" are unchanged.

---

# OneSpace QA — Faster first screen and screens that open at once (24 Dec 2026, D230, D232)
Require-Firebase-Config: true

One Android QA release from PR #204, with PR #205 included. App only, no database change. The owner approved this build. No Production or store release.

- New account: "Your personal OneSpace is ready" shows without waiting for the invitation check. A small "Checking your invitations" line under it goes away by itself.
- New account with an invitation waiting: the invitation takes the place of the first screen when it is found. Nothing joins until Accept is tapped.
- Open Calendar, To-do, Notes, Trips and Selfie calendar, close OneSpace fully and open them again: the last contents show at once, then update.
- The partner adds a to-do: it appears on the other phone after the screen updates.
- Sign out, sign in with another account: nothing from the first account shows.
- Leave space: shared items disappear from every screen on both phones.

---

# OneSpace QA — Private space for everyone and the rating request (24 Dec 2026, D230, D227)
Require-Firebase-Config: true

One Android QA release from the D230 branch, with PR #198 (rating request) included. QA must have 0363 before this app is opened. The owner approved building this for QA. No Production or store release.

- New account: "Your personal OneSpace is ready" shows. Tap "Skip for now": the whole app opens and you can add notes, tasks, trips and special dates. Close and reopen: it stays open.
- Invite my partner from Today: no shared space appears until the partner accepts. Both then see the same space, and neither sees the other's earlier private items.
- Both invite each other, one accepts: one shared space, the other invitation is closed.
- Me > My Space: both partners have "Leave space" with a warning. After leaving, both see the notice and the first screen, and private items are still there.
- An account that was alone in a shared space opens as usual, with its special dates.
- Rating request: see D227 in the project book for when it appears.

---

# OneSpace QA — One OneSpace window (24 Dec 2026, D226)
Require-Firebase-Config: true

One Android QA release from PR #196. Shares, links, notifications and the icon all use the one running OneSpace. The owner approved the merge and this build. No Production or store release.

- Open OneSpace, then share a link to it from WhatsApp and from the browser: the save page appears, and the recent apps show one OneSpace.
- Share a photo and a PDF: they arrive in OneSpace.
- Repeat a share with OneSpace fully closed.
- Tap a notification: the pop-up appears. Press its button: the page opens. Still one OneSpace.
- Open the photo picker, go to the home screen and tap the icon: the photo picker is still open.

---

# OneSpace QA — Pop-up rules for messages (24 Dec 2026, D223)
Require-Firebase-Config: true

One Android QA release. A message shows as a pop-up when the app is opened or its notification is tapped. Its button goes straight to the page. QA has 0360. No Production or store release.

- Send a test. Do not touch the notification, open the app from its icon: the pop-up appears within about a second.
- Send a test and tap the notification itself: the app opens with the pop-up.
- Send a test and press the button in the notification: the page opens, with no pop-up, and the notification disappears.
- Send a test, open the app and leave at once: the pop-up is still there next time.
- Repeat the tap and the button with the app fully closed.

---

# OneSpace QA — Photos from the Command Center (24 Dec 2026, D221)
Require-Firebase-Config: true

One Android QA release. It adds uploaded photos to automatic messages, a link to the Subscription page, and removes the 10-minute pause between pop-ups in QA. QA has 0358 and 0359. No Production or store release.

- In Command, Communications, choose QA, enter the QA account and press Test on a message. It arrives within about a minute, with sound, picture and button.
- Open the app from its icon without tapping the message: it appears as a pop-up.
- Upload a photo to a message, press Save and send me a test: the phone and the pop-up show the photo.
- Send the same message in Arabic.
- In the Subscription group, test each message: the button opens Me, Subscription.

---

# OneSpace QA — Automatic messages (24 Dec 2026, D219)
Require-Firebase-Config: true

One Android QA release from PR #190. The owner approved the merge, this build and switching the messages on in QA. QA has 0356 and the matching push worker. No Production or store release.

- Install over the current OneSpace QA app and open it. The question "Ideas and holiday wishes" appears once. Close it and open the app again: it does not return.
- Wait for a test message with the app closed. It slides down with sound, a picture and a button. The button opens the matching screen.
- For a second message, do not tap it. Open the app from its icon: the message appears once as a pop-up, and stays in Notifications with its picture.
- Me, Your data and account, News and ideas: turn it off. No further ideas or holidays arrive; reminders still do. Turn it on again.
- Repeat the question, one message and the switch in Arabic.

---

# OneSpace QA — Sign in once (24 Dec 2026, D217 and D218)
Require-Firebase-Config: true

One Android QA release from PR #187 at 17be43a1e529bda7ff9e8a551bdbdb09d80e8601, together with the D216 notification work below and its Firebase Messaging fix (#188). QA has 0354 and 0355. The owner saved the 90-day inactivity limit in QA. No Production or store release.

- Install over the current OneSpace QA app and sign in once. Close it fully and open it again: it opens directly.
- Leave it for more than an hour, then open it. You are still signed in.
- Share a link, a photo and a PDF from another app. Each opens in OneSpace without asking for anything.
- Settings, Privacy, App lock: it is off. Turn it on, close the app and open it: the phone asks for face, fingerprint or PIN. Turn it off again.
- With a second phone on the same account, use Me, Sign out of all devices. The other phone asks for the password within an hour and stops getting notifications.
- Start to delete a test account with a wrong password. Nothing is scheduled.
- Repeat sign-in and the App lock switch in Arabic.

---

# OneSpace QA — Notification sound, buttons and signed-out phones (24 Dec 2026, D216)
Require-Firebase-Config: true

One Android QA release from PR #186 at 23026c83aceb7ff004e0168a7fc067f49a824d31. Run 507 failed to compile because the app did not declare Firebase Messaging; this release adds that dependency. QA has 0354 and the matching push worker. No Production or store release.

- Install over the current OneSpace QA app, open it and sign in, so this phone registers for the new notifications.
- Set a reminder a few minutes ahead and keep the app open. Expect a pop-up with sound. Repeat with the app closed and the phone locked.
- On a reminder, press Snooze 1 hour without opening the app, then check the new time in Reminders. On another, press Done.
- From a second account, send a message in an activity. Press Reply and check that the right conversation opens.
- Sign out and wait for a due reminder. It still arrives in full, and Done and Snooze work without signing in.
- Sign in with another account on the same phone. The first account's notifications stop there.
- Repeat one reminder with the app in Arabic.

---

# OneSpace QA — Subscription access and Founder year (22 Dec 2026, D192)
Require-Firebase-Config: true

One Android QA release from PR #162 at dda3befbb4da243eaaa4ee06a160265470a7808b. QA has 0348 through 0351. Simulated purchases only. No production release or charge.

- In Me → Subscription, verify the start from signup or rollout, the free trial or Founder year and coverage for a linked partner. Check both languages.
- Choose Expire access. View, edit, complete and delete existing items. Try a new item or attachment. Support and account controls stay open.
- Simulate Monthly or Annual, stop renewal, expire, restore, and reset. On the receiving partner account, reset any override and refresh.
- In Command Center → Subscriptions → QA, check the audited offer controls. Original grants keep their dates.

---

# OneSpace QA — Phone feedback on QA 504 (21 Dec 2026, D187)
Require-Firebase-Config: true

One Android QA build for device testing from PR #157 at 8c8ba891c7c078c4484fe92c92e550227e369451. Migration 0347 is applied to QA. Keep the QA signing identity, package and backend. No Production or store release.

- Install over QA 0.1.504 and check the blue OneSpace mark with the amber QA badge. Check the matching account icon and open Me.
- Compare two or more activity options in English and Arabic. Swipe to the last option and back, check the fixed criteria, open a source and choose an option. Test the four starter icons with a private and a shared activity.
- Check Allocated, Remaining, Over budget, Wishlist and gift totals. Check Order and delivery with a reserved and a purchased item.
- Open a scrapbook template. Swipe back to the same gallery, then back to Connect. Check the unsaved changes prompt and direct opening of saved books.

---

# OneSpace QA — Phone feedback and one Today feed (21 Dec 2026, D185 and D186)
Require-Firebase-Config: true

The owner requested one Android QA release for phone testing. Use the merged changes from PRs #155 and #156 at ca52364c05cf8be812a7426291e5d410ca8d99b8. Keep the existing QA package, backend and signing identity. Migration 0346 is already applied on QA. Production stays unchanged.

- Install over QA 0.1.503. Check that Today has no My space, All or Together filter on phones and tablets, in English and Arabic. Check Solo, Living together and Living apart. All accessible items should be available, with the existing privacy marks. Confirm partners cannot see each other's private records.
- Open Me from the Today account icon. Check the illustrated and patterned backgrounds, city clocks, sign-in, notifications, and dark and light appearance.
- Check activity comparisons, inline conversations and decisions, gift lists on two accounts, gestures, feelings and scrapbook layouts. Real-device acceptance is pending.

---

# OneSpace QA — Native mobile redesign (21 Dec 2026, D184)
Require-Firebase-Config: true

The owner authorized an Android QA release for phone testing. Build from the merged D184 source at 83ac2c0bc9c0579f359cbae33d77c73fa67a67d0 (PRs #152 and #153). Build 502 was cancelled during testing before signing or publication. The new source includes saved-item details and file review. All 621 local Flutter tests passed. Flutter 3.50.0 resolved the committed dependencies. Static analysis returned no errors or warnings.

- Test Library → Items to sort → + with both a photo and PDF. Check cancel, only me, shared visibility where paired, and review before saving.
- Use the existing QA package, QA backend and QA signing identity. No Production release or database migration.
- Install over QA 0.1.501. In Me → Appearance, Automatic follows phone brightness. Check Light, Dark, English, Arabic, keyboard dismissal, the central add button, in-page actions and reduced motion.
- Review Today without a hero, activity decisions with the lightbulb, Connect letters and gestures, Library, trips and editor flows with live QA data. Check private and shared cases across Solo, Living together and Living apart. Real-device acceptance is pending.

---

# OneSpace QA — Phone feedback, artwork and motion (20 Dec 2026, D183)
Require-Firebase-Config: true

Owner authorized one Android QA APK for physical phone testing. Release the reviewed D181 and D182 changes from PRs #150 and #151 at 843acc30587afee41b6d51220d0f6d31c25a65d6. The reviewed tree matches 21c0e4ba398dac5608f096c10a077ffe15e1ea94. All 604 local Flutter tests passed. Keep the QA package, backend and signing identity. No database migration or production release.

- Install over OneSpace QA 0.1.500. Existing preferences carry forward. For the blue examples open Me → Appearance, choose Daybreak Blue and Midnight Blue, select Automatic and apply. Check temporary previews, Cancel, Apply, time changes and seasonal overrides.
- Check the four tabs, floating creation, calendar artwork, motion and reduced motion, authentication and form keyboards. Test Trips, Connect, Library and profile settings in both languages with QA data only. Verify solo and paired behavior on real devices.

---

# OneSpace QA — Header, navigation and planning review (20 Dec 2026, D180)
Require-Firebase-Config: true

Owner authorized one Android QA APK for phone testing. PR #149 merged at 51c1a78. Verified that its source tree equals the approved c416842 preview. The local suite passed all 527 tests. No database or production changes.

- Install over OneSpace QA. Saved preferences remain. For the English preview open Today → OneSpace → Me → Appearance & themes, choose Porcelain and Light, then confirm. The Arabic preview uses Porcelain and Dark.
- Check refresh edges, changing looks, month artwork, Plan, the central +, Trips and the grouped same-day itinerary. Check the shared and private views, saved drafts and keyboard behavior in English and Arabic using QA data.
- Appearance has its main entry in Me. Find Items to sort in Library. Physical phone acceptance remains open.

---

# OneSpace QA — Approved OneSpace redesign (19 Dec 2026, D178)
Require-Firebase-Config: true

Owner approved one Android QA APK for phone testing. PR #148 merged at 0fbc991 with the same source tree as f4af386. Local suite passed 507 tests. No production change or database migration.

- Install over the existing OneSpace QA app. Old preferences are retained. To match the default example, open the Today menu, choose Appearance, then select Porcelain and Light and confirm.
- Test the Today, Plan, Connect and Library journeys, creation forms, settings, search and updated appearance choices. Check Cancel, applying a look, automatic dates and reopening the app.
- Check letter drafts, sending with a partner and gift entry from +. A gift belongs to an occasion and follows its visibility.
- Check English and Arabic, keyboards, small and wide screens, solo and paired accounts, motion and privacy with QA test data. Device acceptance is pending.

---

# OneSpace QA — Editorial redesign and new identity (19 Dec 2026, D173–175)
Require-Firebase-Config: true

Owner authorized a single Android QA APK for device testing. PR #147 merged at 188e2f6. Verified source tree matches 86df3c5. Local Flutter suite passed all 484 tests. No database changes or production release.

- Install over the existing OneSpace QA app. The launcher now uses a plum heart loop with an amber QA badge.
- Existing appearance preferences stay in place. To try the new default, open Today, tap the logo, then Appearance & themes. Tap Restore default look and Apply.
- Test Today, Plan, Connect, Library, trip itineraries, letters, creation forms, profile and settings search. Check new backgrounds and transitions in light and dark modes.
- Review English and Arabic layouts, the keyboard, privacy controls and both solo and paired behavior. Device acceptance is pending owner feedback.

---

# OneSpace QA — Experience 2.0 (D171, 19 Dec 2026, one APK)
Require-Firebase-Config: true

Source: main after PR #146 (merge a1ded7a). Includes the previously unpublished D168 icon trial, store-launch changes and the new Experience 2.0 shell and hubs. QA database: no change. Production untouched.
Local dependency resolution with the enforced lockfile passed; analyzer: zero errors/warnings; 466 tests passed. iOS source preflight run 50495725885 passed (not an iOS binary release).

What to test:
- Today: actionable information first, compact weather/partner time, unanswered check-ins, unread letters, calendar and shortcuts.
- Four tabs Today, Plan, Connect, Library; Me remains in the top bar. Check visible search, notifications, direct creation, and returning from existing feature screens.
- Plan: Calendar, tasks/checklists, reminders, activities, trips and occasions; Library: notes, memories, contacts, places and counters/timelines. Check Connect requests, letters, feelings, gestures and experiences.
- Phone, tablet and foldable widths; Arabic/RTL, dark/light and large text; check fold hinge and navigation rail. Portrait orientation policy remains.
- Solo and paired users; verify Only me/shared access, private creation never reaches partner, and shared editing follows existing permissions. No global scope toggle.
- New OneSpace Indigo default for fresh installs, plain canvas without automatic seasonal decor; saved appearance choices retain their settings. Verify all prior icon/store-launch regressions below.
- Known QA gap: the generated FAQ still refers to the previous destination names. Reconcile shared FAQ and website after owner review; deep feature editors stay on existing routes.
- No Production release is authorized by this QA marker.

---

# OneSpace QA — New icon and logo trial (D168) + store launch changes (17 Dec 2026, one APK)
Require-Firebase-Config: true

Source: main (qa-0.1.495 + D153 privacy/terms text, D154 formatting, D156–D158 iPhone work, D164 invitation link path per app, D161–D163 FAQ, D166 terms wording, D168 new icon in QA). QA database: no change.
Production untouched by this build.

What to test — everything of qa-0.1.495, plus:
- Home screen: the QA app shows the NEW icon (heart, two people and a house on a blue–violet tile) with the yellow QA strip. Check a round launcher, a square one if your phone allows, and themed icons (Android 13+: long-press wallpaper → Wallpaper & style → Themed icons).
- Inside the app: the new logo on the loading screen, in the top bar next to OneSpace, in Me → About and privacy, and in a memory exported as PDF.
- Me → Help: the FAQ says OneSpace is on Google Play and the App Store, "Is OneSpace free?" and "Found a problem or have an idea?".
- About and privacy → Terms: "Changes to the service" instead of "Test version"; you are NOT asked to accept the terms again.
- A QA invitation link (/qa-invite/) still opens the QA app.

---

# OneSpace QA — Finances retired (D152) (30 Nov 2026, one APK)
Require-Firebase-Config: true

Source: main (qa-0.1.494 without Finances; D148/D149 speed work kept). QA database: Finances tables are removed by 0344 after this APK is installed.
Production untouched by this build.

What to test — everything of qa-0.1.494 except Finances, plus:
- The bottom bar has four tabs: Today, Remember, Coordinate, Connect. Me opens from the person button in the top bar.
- Today has no Finances line; no Finances anywhere (search, notifications, help, What's new).
- What's new shows "Faster everywhere" once.
- Reminders, notes and the change log work as before.

---

# OneSpace QA — Finances calm pages (D150 phase 2) (29 Nov 2026, one APK)
Require-Firebase-Config: true

Source: main (qa-0.1.493 + D150 phase 2: one calm row style on every Finances page). QA database has 0325–0343 (no change).
Production untouched by this build.

What to test — everything of qa-0.1.493, plus:
- Every Finances list (home, Bills, Installments, Cards, Savings, Budgets, Income) shows one-line rows: name, date or detail, amount, coloured status dot.
- Installments: each provider shows what is left; fully paid plans sit in a closed "Finished plans" group.
- Savings: open a goal; "Me: … · Partner: …" shows who put aside how much.
- Budgets: the bar colour follows how much is used; Exceeded shows in red.
- Arabic: new texts read naturally.

---

# OneSpace QA — Finances home redesign (D150) (29 Nov 2026, one APK)
Require-Firebase-Config: true

Source: main (qa-0.1.492 + D150 Finances home). QA database has 0325–0343 (no change).
Production untouched by this build.

What to test — everything of qa-0.1.492, plus:
- Finances opens on one home: the month card shows Coming in (received, expected, next pay); the switch shows Going out (paid, left, debt-free).
- Needs you shows at most 3 items, then "Show all".
- Coming up lists the next 7 days; tapping one opens Paid / Partly / Not done.
- Each tile (Income, Bills, Installments, Cards, Savings, Budgets) and More (Together, Freedom timeline) opens its full page; Add and settings work as before.
- Arabic: the new texts read naturally.

---

# OneSpace QA — Fewer round trips (D148, D149) (29 Nov 2026, one APK)
Require-Firebase-Config: true

Source: main (qa-0.1.491 + D148 Finances kept a minute, partner with the snapshot, shared member look-up; D149 screens ask in one round, scopes remembered, Love gestures copy on the phone). QA database has 0325–0343.
Production: 0340–0342 applied (owner, 29 Nov). 0325–0339 and 0343 pending for go-live.

What to test — everything of qa-0.1.491, plus:
- Finances: switch tabs and come back, open a bill, go back: no waiting each time.
- Love gestures: opens at once the second time; works with the phone offline (shows the last copy).
- Any screen (Notes, Plans, Calendar, Letters, Experiences): noticeably faster to open.
- Saving still shows the change at once (Finances, gestures, notes).

---

# OneSpace QA — Speed, load test and scale fixes (D145–D147) (29 Nov 2026, one APK)
Require-Firebase-Config: true

Source: main (system audit D142, review fixes D143, retention D144, speed D145, load test D146, scale fixes D147). QA database has 0325–0342.
Production untouched (0325–0342 pending; 0340–0342 prepared separately, awaiting the owner).

What to test on two phones — everything of qa-0.1.490, plus:
- Speed: Finances, Today, Reminders, Plans, Notes and Search open noticeably faster.
- Live updates: a change by your partner (new reminder, to-do, note, memory, check-in, activity) appears on your open screen within a few seconds; your personal items still appear.
- Reminders: when your partner completes or snoozes a shared reminder, your list updates.
- Removed items: a partner can restore a removed shared reminder; the change log only says "Restored" when it was.
- Sign-in: the last email and the greeting are remembered after closing the app.

---

# OneSpace QA — System audit (D142) (29 Nov 2026, one APK)
Require-Firebase-Config: true

Source: main (Finances iterations 1–4, hardening, audit D141, system audit D142). QA database has 0325–0337.
Production untouched (0325–0337 pending for go-live).

What to test — everything of qa-0.1.489 (UAT page), plus:
- Search: results in every section (title and text), section filter, Arabic words, no results for 1 letter.
- Memory photos: open a memory twice; the second time photos appear at once, also offline for photos seen before.
- Sign out and in with the other account: the other account's photos are not shown from the phone.
- Push notifications still arrive within about a minute.

---

# OneSpace QA — Finances audit (D141) (29 Nov 2026, one APK)
Require-Firebase-Config: true

Source: main (iterations 1–4, hardening, form feedback, audit). QA database has 0325–0336.
Production untouched (0325–0336 pending for go-live).

What to test on two phones — everything of qa-0.1.488, plus the audit (UAT page lists the cases):
- Currency fields show only the code; Finances settings is a gear.
- Cancelling a transfer, card payment, statement or goal entry asks first; a second cancel is refused.
- A card with a statement, or an item your partner recorded on, cannot be deleted (archive instead).
- Locked Finances: settings and Add are closed; switching the lock off asks for fingerprint/PIN.
- Debt-free date: "Cards not included" and what is still on the cards.
- Partner sees the owner's corrected payment status.
- Arabic on every new text.

---

# OneSpace QA — Finances iteration 4 + gap fixes + form feedback (28 Nov 2026, one APK)
Require-Firebase-Config: true

Source: main (iterations 1–4, hardening, form feedback). QA database has 0325–0335.
Rebuild: run 46191801753 failed at Analyze (unused import); fixed on main.
Production untouched (0325–0335 pending for go-live).

What to test on two phones (both accounts) — everything of qa-0.1.486, plus:
- Income: its own form (kind of income, paid by, paid into, take-home amount, same or
  varying, payday, until, expected raise). Bills and installment plans: different
  category and schedule lists.
- Cards tab: add a card, a statement (minimum suggested), payments (minimum / full),
  "to charges" shown; cancel a payment; reminder before the due date.
- Savings tab: a goal "saved toward together"; each partner adds their own portion;
  cancel one of yours.
- Together: partner corrects their own share payment (⋮ → My payments); the owner sees
  the partner's part per payment; support bill to my partner → partner "Add as my income".
- Today: a private Finances line when something is overdue or due within 3 days.
- Finances settings: Accounts and wallets (balance, rename, archive); Categories and
  providers (rename, remove). Item ⋮ menu: change log (history icon).
- Budgets with spending in two currencies (≈ in the budget's currency).
- Arabic on every new screen.

---

# OneSpace QA — Finances iteration 3 + review fixes (28 Nov 2026, one APK)
Require-Firebase-Config: true

Source: main (iterations 1–3 and the hardening review). QA database has 0325–0332.
Production untouched (0325–0332 pending for go-live).

What to test on two phones (both accounts) — everything of qa-0.1.485, plus:
- Review fixes: pause a subscription, resume it a month later (paused months show
  "Skipped (paused)", not overdue); type 12,50 as an amount; double-tap Save on a
  payment (recorded once); edit a plan with confirmed payments (schedule locked).
- Currencies: set a bill in another currency; Overview totals show your currency
  with "≈" and the originals smaller.
- Transfers: between two accounts in different currencies with a fee (only the fee
  is spending; bank rate shown); support to someone (counts as spending); cancel one.
- Support bill "to my partner", and on the partner's phone income "support from my
  partner": Together counts it once.
- Sharing: share a bill as Split 50% → partner gets a notification (name only),
  accepts in Finances → Together, marks their part; your Overview shows only your
  part; Stop sharing → the partner keeps their record, both forecasts drop the share.
- Finances settings (tune icon): Show amounts in notifications on/off; Lock Finances
  (fingerprint/PIN; locks again after 5 minutes in the background).
- Arabic on every new screen.

---

# OneSpace QA — Finances iteration 2 (28 Nov 2026, one APK)
Require-Firebase-Config: true

Source: main (iteration/2026-11-28-finances-income-budgets, on top of iteration 1).
QA database has 0325–0328. Production untouched (0325–0328 pending for go-live).

What to test on two phones (both accounts) — everything of qa-0.1.484, plus:
- Finances → Add income (salary monthly; a second source every two weeks or twice a
  month). The day after a pay: "Did … arrive?"; mark Received / Partly received /
  Not received; the actual amount replaces the expected one for that pay only.
- Pay tab: bills grouped under the pay they come from, with Reserved and Left.
- Reserved funds: target, "needed by", suggested amount per pay; shown on each pay
  until the target is reached; nothing is moved.
- Budgets tab: a category budget, a one-bill budget and an overall budget; enter
  "spent so far" in a category; alerts at 70, 80, 90, 100% and exceeded (once each
  per month, name and percentage only); a bill set as "A budget limit" counts as
  its own budget; previous months; month-end reminder switch.
- A bill with a payment link: Open payment link.
- Your partner sees none of your income, budgets or reserves.
- Arabic on every new screen.

---

# OneSpace QA — Finances iteration 1 (28 Nov 2026, one APK)
Require-Firebase-Config: true

Source: main (iteration/2026-11-28-finances-foundation). QA database has 0325–0327.
Production untouched (0325–0327 pending for go-live).

What to test on two phones (both accounts):
- Tabs: Today, Remember, Coordinate, Connect, Finances. Me opens from the person
  button in the top bar (and from Today's profile shortcut); back returns.
- Finances → Add a bill: fixed / estimate / budget; every month, every 2 or 3 months,
  twice a month, weekly; ends never / on a date / after N payments; paid automatically.
- Add an installment plan that started before today: payments already made show as
  "Paid before tracking"; rising 10% every 12 months; a balloon final payment.
- Quick add installments; Record a combined payment (parts must add up to the total).
- Tap a payment: Done / Partly paid / Not done; then Correct it (the original stays).
- Installments view (paid / unpaid / overdue, by provider) and Freedom timeline.
- Reminders: before the due day; the day after for auto-paid bills; name only, no amount.
- Your partner sees none of your finance items.
- Arabic: every Finances screen; the FAQ "How do I use Finances?".
- Retest A7 (Activity priority words, carried from 27 Nov).

---

# OneSpace QA — UAT fixes for qa-0.1.482 (26 Nov 2026, one APK)
Require-Firebase-Config: true

Source: main 66ea9ff (iteration/2026-11-26-uat-fixes). QA database has 0319–0324.
Production: 0322 and 0323 only (D103, D105); app code not released there.

Retest the three UAT failures and the two untested cases:
- Arabic everywhere (D104): your list from UAT L1, the terms screen, notifications.
- New account starts on USD, also after signing out of another account.
- Me → Your messages: status, outcome and support's reply (Command Center v1.6.1).
- General hints and Activity outcome words (D106).
- Old connected counters as timelines (T8); Founder badge (B1).

---

# OneSpace QA — 26 Nov 2026 iteration (one APK)
Require-Firebase-Config: true

Source: main after the 26 Nov iterations (project book, section 6). QA database
already has 0319–0322. Production untouched (0322 there since 26 Nov, D103).

What to test on two phones (both accounts):
- Arabic everywhere (switch Me → Language): no English left on screens or popups.
- Popups and bottom sheets scroll on a small phone / large text; Quick add scrolls.
- App stays in portrait; Today shortcuts keep their size.
- Settings → Preferred currency: search any world currency.
- Themes: no Eid, Ramadan or National Day; Arabesque and Desert Sand still there.
- Counters → Timelines: create a named timeline (Shared and Only me), add/remove
  counters, rename, delete; one counter on two timelines; Today only between
  the first and last counter. Your old connection now appears as a timeline.
- Closed-tester feedback (Arabic labels, support diagnostics), iOS-readiness
  code (no iPhone build here), Founder badge rules (0318/0319).

---

# OneSpace QA — rebuild from current main (20 Nov 2026)
Require-Firebase-Config: true

- Rebuild so the phone matches the QA database: R472 was built before the
  Notes / To-do / Reminders / Calendar personal-shared changes were applied
  to QA. Source: main after PR #123 and docs (095819f).
- Remove / leave / delete space and delete account stay disabled in this
  build (lifecycle not finished yet).

---

# OneSpace QA — invitation and canonical branding closure
Require-Firebase-Config: true

## One signed QA APK only
- Source includes merged PR #74 (invitation signup/signin), PR #75 (approved
  exact tagline `Two of Us. One Space`), and PR #76 (stable QA signing
  certificate and aligned source for email templates), and PR #77 (safe
  certificate-check pipeline; original signing fingerprint remains required).
- Android package: `onespace.qa`.
- Dart target: `ONESPACE_ENV=qa`; QA Supabase project
  `ugwrpeduzyzrujkizqfo`. Production Supabase untouched.
- Assert original QA signing SHA-256
  `90375bb8d7dbd6527cca17f626da149534eaffe10076c38a5c69ac86a3aac043`.
  Any mismatch must fail the build; never silently rotate QA keys.
- Flutter analysis + tests, Firebase QA package, APK package name and signed
  APK publication must all pass before considering this release available.

## Real device acceptance before closing
1. Install QA APK **over** existing QA app (do not uninstall and lose a
   saved incoming invitation).
2. New invited user: latest invitation, signup, dedicated confirm-email page,
   click confirmation email, sign in, automatically join existing space.
3. Existing invited user: latest invitation, sign in, automatically join.
4. Wrong account cannot redeem; current invitation must not be treated as a
   replaced/expired link.
5. QA Supabase hosted Confirm signup + Reset password templates still need
   matching HTML applied in dashboard; source-only commit does not update
   hosted Auth settings. Send real emails and verify logo + link.
6. No QA record deletion, space/account separation or Production database
   changes during this release.

## Future roadmap (NOT an excuse to block safe invitation testing)
- Founder expressly authorizes a QA-only historical record reset if needed
  for structural redesign of ownership tables.
- Structured private and shared content must remain eligible for archive and
  restore. Uploaded media, photos and documents are **excluded** with a
  clear user-facing disclosure. Do not remove all archive/restore features.
- Do not enable destructive lifecycle actions until ownership and structured
  restore are proven safe.

## Milestone 1 invitation and branded QA release verification (20 November 2026)
- Release source includes merged PR #102 (canonical **Two of Us. One Space** tagline in themes, strings and historical documentation; broader brand regression) and merged PR #103 (newest QA invitation source, original-space after-login handoff, already-joined idempotence and single contextual join card).
- Signed QA Android APK only: `onespace.qa`, `ONESPACE_ENV=qa`, QA Supabase `ugwrpeduzyzrujkizqfo`, original trusted preview signature; no Production writes. Existing workflow must test and sign before publishing one APK.
- Before calling Milestone 1 closed: install **over** previous QA on both devices, exercise invitation as a **new email-confirmed account** and as an **already-existing account**, correct/wrong email and reused/replaced/expired codes, standalone confirmation screen, and sender branding; confirm app opens one join panel then original existing space, no three setup cards.
- Real hosted Supabase signup/forgot-password templates and delivered emails still require external/manual verification. No space or account deletion, leave, partner removal, or automatic cleanup while full structured archive+restore milestone is incomplete. Media/documents excluded from structured archive by design.

## Final QA Milestone 1 handoff candidate — 0215
- This signed **QA-only** release supersedes the failed test-gated attempt 0.1.469 and contains merged PR #102 canonical tagline, PR #103 invitation state, PR #104 corrected confirmation-page scroll test and author-private future Love Letter metadata, PR #105 email-confirmed recipient invitation discovery fallback and secure pending-code persistence.
- Required: full Flutter analysis and tests PASS, QA Firebase registration, package `onespace.qa`, backend `ugwrpeduzyzrujkizqfo`, original test signing certificate SHA-256 `90375bb8d7dbd6527cca17f626da149534eaffe10076c38a5c69ac86a3aac043`.
- Device sign-off still requires both Android devices and real hosted QA confirmation emails. Structured encrypted archive+restore and destructive space/account lifecycle remain separate blocked milestones; uploaded media/documents explicitly excluded from future structured archives.

## Rebuild after verified invitation test timeout repair — 20 Nov 2026
- Exact source includes merged **PR #111**: `test/qa_invitation_handoff_contract_test.dart` explicitly mocks `FlutterSecureStorage` for the widget test. Focused [GitHub CI run #44646241623](https://github.com/BoyofKay/OneSpace/actions/runs/44646241623) passed, replacing failed 10-minute secure-store timeout from the prior QA release workflow #44644326927. No real-device secure storage implementation was changed.
- Includes #102 canonical tagline **Two of Us. One Space**, #103/#105 latest-recipient invitation recovery, single contextual join, confirmation/after-sign-in handling, #104 private future Love Letter metadata, and #110 read-only .osa private task/trip rehearsal.
- **Trigger one new signed QA APK** with full Flutter analysis/tests + QA Firebase config + Android package `onespace.qa`, QA Supabase URL `https://ugwrpeduzyzrujkizqfo.supabase.co` and original certificate `90375bb8d7dbd6527cca17f626da149534eaffe10076c38a5c69ac86a3aac043`. Fail closed on any mismatch.
- Do not mark Milestone 1 accepted until both physical Android phones prove latest invitation (new/existing accounts), hosted branded email confirmation/password recovery, actual join behavior and push notifications. No uninstall; preserve pending invitations. No Production content changes or relationship/account deletion.

## P0 black-screen recovery candidate — R468 regression
- **Reported impact:** installed QA app remains entirely black on launch beginning with R468, potentially affecting both R468 and subsequent releases. This is a **P0** blocker. Do not claim launch-ready from static Flutter tests.
- **Source:** merged PR #113, commit `4625aa84f435facd8f6bd828d40b6bec1dece8eb`; R464→R468 introduced a native `onespace/environment` package identity call before Supabase initialization without a timeout. Root cause on the affected phones remains unproven until device logs/runtime acceptance.
- **Mitigation:** Android app/package identity verification now times out safely after six seconds instead of hanging forever; verifies QA `onespace.qa` against QA backend only and fails closed. Supabase secure-session initialization is bounded with an explanatory error. The first Flutter frame has a reliable light theme and the sole approved tagline **Two of Us. One Space**, independent of theme/translation loading; Android native launch surface is not silently black in night mode.
- **Tests:** targeted startup/identity/widget regression and broad QA Flutter CI passed on PR #113. Installed QA APK emulators are separate additional checks; their running/unknown state must not be represented as successful evidence. Actual device behavior cannot be inferred from emulator/build success.
- **Release:** one signed QA APK for `onespace.qa` and QA Supabase only, original trusted QA certificate + Firebase package check mandatory. Do NOT clear app storage, uninstall an already installed QA app or delete any database content to fix startup. Install newer QA APK **over** existing one to preserve saved invitation, then verify first app frame, sign in, device unlock, invitation handoff and push on both Android devices.
- **Failing cases:** if still black, capture Android logcat around launch and whether a logo/startup error ever appears; only then consider graphics/engine-specific workarounds. Do not rotate signing keys, switch backends, relax RLS or enable destructive lifecycle actions.
