# HACCP Plan & CCP Monitoring Logbook

A HACCP plan builder and an append-only, hash-chained CCP monitoring logbook for small food
businesses, with an auditor-ready report for any date range. Offline, on-device, no account.

Part of [Open MSME](https://sreenivas-sadhu-prabhakara.github.io/openmsme/) — free, open-source
software for micro and small businesses in India and the Philippines.

Explainer: <https://sreenivas-sadhu-prabhakara.github.io/haccp-plan-ccp-monitoring-logbook/>

> **THIS APP DOES NOT PRODUCE A VALIDATED HACCP PLAN.** It structures and records what your
> food-safety supervisor determined. It does not perform hazard analysis, it does not decide
> critical control points, it does not validate any critical limit, and it does not make anyone
> compliant with FSSAI, FDA Philippines or any other authority. Hazard analysis, CCP determination
> and limit validation are the work of a competent person, and the person who typed them in is the
> person responsible for them. That sentence is one string in the source
> (`lib/domain/disclosures.dart`) and it appears on the home screen, on the plan screen, in
> Settings and on the first page of every printed report.

## What it does

- **Structures a HACCP plan you write.** Process steps, the hazards you identify at each step with
  the control measure and your reasoning, the CCPs you determine with your reasoning and your name
  against them, the monitoring, the corrective action and the verification.
- **Takes every critical limit from you**, with the source it rests on, the competent person who
  established it and the date — and refuses to call it confirmed until all four are present.
- **Generates the daily log cards** from the plan: one card per CCP per day, with one row per
  monitoring slot you named.
- **Judges each reading** against the limit it was taken under, on exact integers, with the
  boundary case stored per limit and printed in words.
- **Counts a missing reading as a monitoring failure**, at the same severity as a breach.
- **Keeps the log append-only and hash-chained**, with a verify operation that names the entry
  where the chain breaks.
- **Prints a report for any date range** — plan, log cards, alerts, chain block, full entry list
  with hashes — as one self-contained HTML page you print to PDF yourself.

## Who it's for

Packaged-food, dairy, meat, catering and cloud-kitchen units that an FSSAI or FDA Philippines
auditor expects to run a documented food-safety plan, and that currently keep no records or keep
them in a register that proves nothing during a complaint or a recall.

## It ships no critical limits. Not one.

A cooking core temperature, a cold-holding ceiling, a receiving temperature, a pH, a water activity
or a sanitiser concentration depends on your product, recipe, pack, process and equipment, and
establishing one is validation work. A figure this app had invented would look exactly as
authoritative as one somebody validated — and that is how a pathogen survives a step everyone
believed was controlled.

So there is no seeded limit, no seeded hazard, no seeded CCP and no example plan anywhere in this
app, and `test/disclosures_test.dart` fails the build if a temperature with a figure beside it ever
appears in `lib/`, or if any clause, section, schedule-part or form number is ever stated.

An unconfirmed limit is **structurally blocking**: the plan and everything printed from it are
stamped `DRAFT`, every alert about that CCP says the limit is unconfirmed, and changing a figure
clears its confirmation. The best state this app will ever report is
`RECORDED as determined by <your supervisor> - not validated by this app`.

## The five states of a monitoring slot

| State | Means | Severity |
|---|---|---|
| `In limit` | a reading was taken, in the limit's unit, inside the limit | clean |
| `OUT OF LIMIT` | a deviation; **OPEN** until a corrective action is recorded | serious |
| `NOT RECORDED` | the plan expected a reading and there is none, or an entry says none was taken | **serious — same as a deviation** |
| `NO LIMIT SET` | the CCP has no complete limit, so nothing here can judge the reading | serious |
| `CANNOT BE JUDGED` | the reading is in a different unit from the limit; no conversion, no guess | serious |

A monitoring slot with no reading is a **monitoring failure**, not a blank. It is counted, stamped
and coloured exactly like a reading that went out of limit, because a CCP nobody checked is a CCP
nobody controlled. Nothing in this app ever shows an unrecorded slot as in limit, and there is no
count, stamp or report section that leaves one out. `test/monitoring_test.dart` proves it, including
that `levelFor(notRecorded) == levelFor(outOfLimit)`.

## The named rules it implements

| Rule, by its real name | What this app knows about it | What this app does |
|---|---|---|
| Schedule 4 of the Food Safety and Standards (Licensing and Registration of Food Businesses) Regulations, 2011 (India) | Its name, and that it asks for a documented food-safety management system with records, for the categories it applies to | Gives you a place to keep the plan and the records. Quotes no clause, states no temperature and no retention period. **The Schedule has parts for different kinds of business — read the part that applies to your licence category, in its current form.** |
| Codex Alimentarius General Principles of Food Hygiene (CXC 1-1969) and its HACCP annex | The seven HACCP principles, as a structural list containing no figure | Follows that structure, and says principle by principle which screen records it. **Codex has been revised more than once — check the current revision.** |
| FDA Philippines good manufacturing practice and HACCP requirements | That the requirement exists and is administered by the FDA | Lets you record, in Settings, the issuance you are inspected against. **It states no issuance number, date or scope of its own, because stating one wrongly would be worse than leaving it to you.** |

Nothing else in this app cites a regulation. There is no clause number, form number, temperature,
time, limit or penalty taken from any of them, and a test enforces that.

## Install and run

```sh
flutter pub get
flutter test          # 143 tests
flutter analyze       # clean
flutter run           # Chrome, or any device you have set up
```

Only the `web/` platform folder is checked in. For Android or iOS, run `flutter create .` in the
repository to generate the platform scaffolding you need, then `flutter run`.

### Printing a report

Open **Report for a date range**, pick the range, tap **Report for the auditor (print to PDF)**. The
app hands one self-contained HTML file to your device's own share sheet (or puts it on the
clipboard, and says so, when the platform has no share sheet for files). Open it in a browser and
print to PDF. The app never sends anything itself and has no way to.

## No network calls, and how that was verified

Flutter on the web will fetch fonts from Google's CDN in two different ways: it downloads its own
copy of Roboto when no asset font named `Roboto` is registered, and it downloads a Noto fallback
**per character** for characters it decides the bundled font does not cover — an em dash, a middle
dot or a curly apostrophe is enough, even when the bundled font declares the glyph. Either would
break this app's promise. So:

- **Roboto is bundled** from the Flutter SDK under `fonts/`, with its Apache-2.0 licence
  (`fonts/Roboto_LICENSE.txt`), registered under exactly the family name `Roboto` and named as the
  app's `fontFamily`. Bundling it under any other name does not work.
- **The app's own text is plain ASCII**, enforced by `test/ascii_strings_test.dart` with a pinned
  (and currently empty) allow-list of non-ASCII characters. The allow-list is empirical:
  **re-verify it after any Flutter SDK upgrade.**
- **No web build is published.** `flutter build web` fetches CanvasKit from Google's CDN by default,
  so this repository ships no build output at all. The page under `docs/` is a hand-written static
  page that loads its own stylesheet and script and nothing else.
- **Verified in a headless browser.** The docs page and a locally built web app
  (`flutter build web --no-web-resources-cdn`, which self-hosts CanvasKit) were both driven in
  headless Chromium with every request recorded: **zero requests outside the local origin, zero
  console errors, zero failed requests**, with the app's plan and record screens exercised. If you
  build for the web yourself, pass `--no-web-resources-cdn` and check your own network tab before
  trusting the promise.
- `test/domain_purity_test.dart` fails the build if anything under `lib/` so much as mentions an
  HTTP client, a web socket or `fetch`.

## The log, and how to re-check it yourself

The log is **append-only**: no edit path, no delete path, no back-dating anywhere in the app. A
correction is a new entry naming the entry it supersedes and saying what was wrong; both stay in the
log and both keep their hashes.

Each entry's SHA-256 is taken over a length-prefixed canonical form tagged
`haccp-log-entry-v1`, whose first fields are the version tag and the previous entry's hash (the
first entry chains from the tagged string `haccp-log-genesis-v1`), followed by:

```
kind, ccpSnapshotDigest, slotId, monitoredAt, recordedAt, reading ("none" when absent),
readingUnit, noReadingReason, observedBy, note, targetEntryId, actionTaken,
productDisposition, backInControl, supersedesId, supersedeReason
```

`ccpSnapshotDigest` covers the plan version, the CCP, the slot, the planned corrective action and a
digest of **the critical limit itself** — figure, unit, boundary flag, source, validator and
confirmation state. Because the limit is inside the hash, nobody can lower a limit afterwards to
make a past deviation read as in-limit; `test/chain_test.dart` proves that by editing a stored
limit and reading the log back.

The canonical version is stored **on every entry** and each entry is always re-hashed under its own
version, so a future `-v2` form will not make logs written under `-v1` verify as broken. An entry
written under a form this build does not know is reported as **cannot be verified by this build** —
never as broken, and never as intact.

### What the chain does not catch, said plainly

Deleting entries from the **end** of the log leaves a chain that verifies perfectly, because nothing
inside the log records how long it ought to be. The defence lives outside the log: every printed
report carries the entry count and the head hash at the moment it was printed, and Settings shows
them for handing to your auditor or your customer. Once somebody else holds them, a log that is
later shorter, or that hashes differently, is visibly not the same log.

The chain proves **nothing about authorship** — there is no key, so anyone with the app and the
device could build a fresh log with a consistent chain — and nothing about **truth**. An intact
chain over a reading somebody made up is an intact chain over a reading somebody made up.

## Two clocks, kept apart

The **recording time** on every entry comes from the device clock, read inside the save path.
`LogEntryDraft` has no field for it, so no screen, no import and no test can supply one, and an
entry cannot be back-dated; `test/domain_purity_test.dart` pins that. The **monitoring time** beside
it is what the person asserts, and this app cannot check it. An entry written more than the plan's
threshold after the monitoring time it asserts is stamped `LOGGED LATE` and the exact gap is printed.

That threshold (60 minutes by default) is **this tool's own working figure**, editable in Settings
and labelled as such. It is not a rule from FSSAI, Codex or the FDA. Whatever it is set to, the gap
is printed regardless, so the stamp is a convenience and the gap is the evidence.

## The printed layout

**The plan page and the log cards use this tool's own working layout.** They are not a prescribed
FSSAI or FDA Philippines form, no field order, heading or code in them is taken from a published
form, and this app states no form number. Check them against the record formats your authority
currently requires before relying on them for an inspection or a filing. The layout lives in exactly
one file — `lib/domain/report_document.dart` — so the screen and the paper cannot drift apart, and
the same disclosure is printed on the report itself.

## Measurements

Readings are integers in **thousandths of their unit**, never binary floating point, and the unit is
part of the data model and of every label (`measureLabel` is the only way a figure reaches a screen,
and a missing unit prints as `(NO UNIT RECORDED)`). **Rounding mode: there is none.** A reading with
more than three decimal places is refused, not rounded — 74.9996 against a limit of 75 must not
become 75.000 inside the record that is supposed to prove what was measured. There is no unit table
and no conversion: a reading in a different unit from its limit is reported as **cannot be judged**.

## Where the data is, and who can read it

The plan and the log live in one JSON document in the app's own storage:

- **Android** — the app's private `shared_prefs` XML, under the app's own user id in
  `/data/data/dev.openmsme.haccp_logbook/`.
- **iOS** — `NSUserDefaults` inside the app's own container.
- **Web** — `localStorage` for the origin the app is served from, inside the browser profile of
  whoever is signed in to that computer.

Anyone who can unlock the device, or who is signed in to that browser profile, can read the log.
There is no copy anywhere else and nothing leaves the device, so a lost device is a lost log: print
a report for each period and keep it. Report file names and share subjects carry **no** business
name, licence number or person's name, because a file name travels through mail subjects, chat
previews and cloud listings.

A stored document that will not parse is never treated as empty: the app says so and **blocks every
write**, rather than overwriting the records a complaint would be investigated from.

## Scope and accuracy — what it does NOT do

- **It does not write your HACCP plan.** No template, no suggestion, no default, no example plan.
- **It does not determine CCPs.** There is no decision tree in it. You record your determination,
  in your words, with your name and the date.
- **It does not validate a critical limit**, check one against anything, or know whether yours is
  right for your product.
- **It does not make anyone compliant, certified, audit-ready or eligible for anything**, and never
  uses those words about itself. A test fails the build if a generated report ever does.
- **It does not verify who anybody is.** Every name is typed in and printed as typed.
- **It does not convert units**, check instrument calibration, read a probe, or test product.
- **It does not cover prerequisite programmes** — cleaning schedules, pest control, water testing,
  training, traceability and recall procedures — beyond letting you name a CCP for any of them.
  Principle 6 (verification) is only partly covered and the app says so on the plan screen.
- **It does not sync between devices.** There is no server and no account. Two phones are two logs.
- **It does not notify anyone.** No SMS, no WhatsApp, no email, no push. It makes no network calls
  at all, so it cannot.
- **Removing a monitoring slot** stops a reading being expected in it on every day, including days
  already past, which can make a monitoring failure stop being counted. It is the one place this app
  lets that happen, the confirmation dialog says so in those words, and entries already written stay
  in the log either way.

## Licence

MIT. See [LICENSE](LICENSE).
