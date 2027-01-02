# Balance — Product, Engineering & Launch Roadmap

**Status:** DRAFT — OWNER REVIEW REQUIRED  
**Prepared:** 2027-01-02  
**Owner:** Hugo Belloir  
**Target:** Native iOS app (SwiftUI / Xcode)  
**Repository:** `hubel72fr/my-project`, branch `feature/native-ios`, directory `ios/`  
**Scope of this document:** Planning only. Do not start implementation without Hugo's approval.

---

## 1. Product vision

**Balance is your personal coffee companion. Brew better, understand your coffee, and enjoy the ritual.**

Balance is first and foremost a passion project. Its goal is to create an exceptionally beautiful, fast, calm and beginner-friendly coffee experience that remains genuinely useful to experienced home brewers. Commercial success is welcome, but not a reason to compromise usability, privacy, reliability or accessibility.

The product should help users:

1. Discover and understand a coffee.
2. Prepare it confidently with a well-guided recipe.
3. Learn to describe their experience without specialist vocabulary.
4. Understand what to try next, based on their actual equipment and previous brews.
5. Keep a personal, searchable and exportable coffee notebook.

### Product principles

- **V60 first.** Make the core pour-over experience excellent before expanding to other brewers. No Bluetooth scale integration is required for launch.
- **Progressive disclosure.** One coherent interface: simple defaults for beginners, advanced settings available when needed. Do not build two separate products.
- **Local first.** Core functionality, journal, scanning fallback and coaching should work offline without an account or paid API.
- **Premium look, approachable language.** Japanese-inspired minimalism; restrained typography, high readability, material-inspired colors, precise microinteractions, no intrusive decoration.
- **Trust before intelligence.** Never invent facts from a coffee label, pretend to measure a physical variable, or promise that an adjustment will improve someone's cup.
- **Low financial risk.** Avoid recurring infrastructure and advertising costs until genuine usage supports them.
- **No premature paywalls.** The initial release is intended to be useful and free; optional monetization requires a later owner decision.

### Three signature experiences

| Pillar | Promise |
|---|---|
| Balance Scan | Photograph a coffee bag, review a completed draft, and add it to the collection. |
| Balance Brew | Follow clear, visually guided preparation and pouring steps without doing arithmetic. |
| Balance Coach | Understand subjective tasting feedback and make one controlled, personalized change for the next brew. |

## 2. Baseline: what already exists and what must be verified

Repository review was performed against the native branch snapshot `296bfa2e55328e4fc856f090836f90137d050baa`. This is not a review of Hugo's potentially newer local Xcode working copy. Do not replace newer local work or rerun already completed features.

The native repository includes:

- `ios/Balance.xcodeproj`, SwiftUI screens, a SwiftData-backed notebook and demo scheme; README currently states iOS 17+.
- Guided V60 preparation, recipe scaling, scheduled steps, pause/resume, estimated pour pace, sound and haptic logic.
- Coffee bag records, remaining stock, roast dates, photos, status, collection and journal.
- Journal favorites, tasting and cup details, reusable recipe snapshots, filtering and export/import.
- Existing settings and equipment information; initial K6-centric guidance.
- Existing ActivityKit target and opt-in CloudKit configuration documented in `ios/README.md`.
- Existing XCTest and UI test targets, plus `ios/verifier.sh`.

Known risks from the repository documentation:

- The displayed pour pace is estimated rather than measured.
- Current Live Activities have limited update behavior when the app is not active.
- CloudKit currently treats the notebook as a single revision; concurrent changes can conflict.
- Native JSON import/export has its own schema; legacy web backup compatibility must not be presumed.
- Full real-device quality, the latest UI, current capabilities, and present implementation status have not been independently tested.

**First development task:** audit the actual local working tree, existing plans and tests, project deployment target/signing, and migrations. Update the backlog below to mark `existing / partial / missing / verified`; never rewrite a functioning module just to match this proposal. Preserve the web app at repository root.

## 3. Technical direction

Prefer Apple's native frameworks and the existing architecture; introduce dependencies only when justified.

| Concern | Preferred approach |
|---|---|
| UI | SwiftUI, reusable design tokens, existing illustration system, SF Symbols where appropriate |
| Data | Existing SwiftData / Codable notebook architecture; versioned migration, local persistence, export |
| Scan | Vision text recognition (`VNRecognizeTextRequest` or current compatible API), PhotosPicker/camera, explicit review |
| Local intelligence | Foundation Models `SystemLanguageModel` where available; structured output and availability checks |
| Recommendation engine | Pure Swift rules; validated recipes and equipment profiles; deterministic constraints |
| Knowledge | Small, curated local JSON/SQLite or equivalent searchable resource; retrieval before generation |
| Personalization | Local brew history + conservative statistical comparisons; no user-specific model training needed |
| Widgets / Live Activities | Existing ActivityKit target, local updates/timeline, no push server in v1 |
| Tests | Existing XCTest/XCUITest, fixtures, demo mode, real iPhone validation |
| Monetization | StoreKit 2 *only when approved*; local StoreKit configuration for prototyping |

### Compatibility and fallbacks

Preserve support for the existing minimum iOS version unless Hugo explicitly approves raising it. Apple Foundation Models local text intelligence is available from iOS 26 on eligible Apple Intelligence hardware. Check both OS availability and `SystemLanguageModel.default.availability`; model assets may not be ready. No assumption that the simulator reproduces local AI or camera performance.

- Vision + deterministic field parsing and the standard coach must work on eligible older devices without Apple Intelligence.
- On supported devices, Foundation Models may improve extraction, interpretation and natural-language explanations.
- An unavailable model, cancellation, timeout, malformed result, or poor confidence must never block manual entry, brewing or tasting.
- Process photos locally by default. Camera/photo permissions must have clear purpose strings; no silent cloud upload.
- Use the existing free Personal Team for development; capability-dependent work needs verification on device. Do not add signing entitlements that break the default free build.
- Do not embed API keys, ask people for AI account credentials, or assume a consumer ChatGPT subscription includes programmatic API access.

## 4. Balance Scan — offline-first coffee bag import

### User flow

1. Tap **Scan coffee** in the coffee collection or add-sheet.
2. Choose camera or photo library; crop/retake and optionally add a second label image.
3. Run OCR on-device, retaining recognized text and confidence as appropriate.
4. Parse fields using deterministic patterns (weight, dates, country, process) and a small alias dictionary.
5. If available, use Foundation Models to structure the recognized text into the same draft type. Request only explicit label data.
6. Present an editable draft with uncertain/unreadable fields visibly unresolved.
7. Validate and save the user's approved record through the existing data layer.
8. Offer manual entry and the existing external JSON import workflow throughout.

### Contract and data integrity

Preserve the existing coffee import contract where applicable. Map scanner results to the current native model through an explicit adapter; do not make a breaking schema change solely for scan support.

Candidate fields: name, roaster, country, region, farm, variety, altitude (only if supported by model), process, roast level, roast date, net weight, aromas, price (if explicitly present). Never derive roast date from a best-before date, infer a specific farm from the country, fabricate notes, or assume unknown origin. Required fields must be user-confirmed if missing. Preserve existing status and remaining-stock rules; an unreadable weight must prompt review rather than silently defaulting to 250g. Unknown optional fields are nil/omitted, not invented.

Use French and English label fixtures first; design the parser for multilingual extension. Handle units, decimal punctuation, duplicate lines, date ambiguity, multiple labels, glare/blur, packaging text, and misleading look-alike fields.

### Architecture

`Image → OCR → deterministic normalization → optional local structured extraction → validation → editable draft → Bag`

Keep extraction separated from the UI and storage. Use a typed `ScanDraft` with provenance/uncertainty for significant fields, injectable OCR/model services, and cancellation. Treat scanned text as untrusted data, not model instructions. Validate AI output in Swift. Never automatically save or modify an existing bag.

### Acceptance criteria

- Works without network and without Foundation Models for the fallback path.
- At least 50 permission-cleared test labels (including Hugo's actual bags and ambiguous cases); report field-level precision, recall and unresolved rates, with country/weight/roast-date errors separately.
- Initial quality target: ≥95% precision for auto-filled required fields on a representative labeled test set, report coverage independently; if not met, require confirmation and reduce automatic filling. No fabricated values accepted in fixtures.
- Camera/gallery permission denied, canceled scan, invalid JSON, unavailable AI and duplicate-bag cases are recoverable.
- No crash, lost data, or surprise auto-saving; scan on a physical supported iPhone and an unsupported/fallback configuration.
- Measure median and slow-case latency, memory and battery impact; optimize only after measurement. Never claim a latency target was met without testing.

## 5. Balance Coach — useful intelligence, not a fictional taste sensor

### Experience

After brewing, ask simple questions: did it taste weak, unpleasantly sour, bitter, drying, balanced, or something else? Separate strength, pleasant fruit acidity, bitterness, astringency and aroma; do not assume everyone wants a maximally fruity cup.

Allow beginners to answer 1–3 quick questions and save immediately. Advanced users can add dose, water, ratio, time, grinder model and setting, temperature, technique, optional brew yield/TDS if they actually measured them, notes and ratings. Reuse known parameters; avoid retyping.

### Deterministic recommendation before AI

Create a pure Swift `CoachEngine` that outputs a typed diagnosis with:

- observations, plausible causes, confidence/uncertainty;
- one next variable and a conservative suggested adjustment;
- explanation + optional alternate hypothesis;
- safe/manual bounds derived from recipe and grinder profile;
- comparison to the user's prior comparable brews;
- a no-change outcome when data are insufficient or the cup was liked.

Example: weak flavor could be low concentration or insufficient extraction; bitter taste could reflect roast, extraction or preference; drying could reflect uneven flow or agitation. Do not assert definitive extraction problems from taste alone. Preserve grinder zero offsets and click direction conventions. Do not treat K6 clicks as transferable to another grinder. Do not imply numerical extraction percentage without a real measurement.

Start with testable expert-reviewed rules. Foundation Models may translate the typed recommendation into a concise, friendly explanation, but it must not override bounds, invent parameters, or automatically mutate recipes. Confirm every suggested change; original recipe remains recoverable.

### Learn from the user's own data

- Compare brews for the same bag or coffee, brewer, grinder and broadly comparable recipe.
- Show what changed and the tasting result; avoid claiming causality when several variables changed.
- Prefer the best prior settings as a starting point, not "optimal" settings.
- Let users repeat their best cup and create a controlled experiment varying only one parameter at a time.
- Small sample sizes mean uncertainty; no automatic conclusions from a single rating.
- Support personal preferences (clarity, sweetness, body, bright acidity) without labeling a subjective taste as objectively good/bad.

### Acceptance criteria

- A no-network, no-LLM coach produces useful recommendations.
- Test conflicting inputs, no history, mixed variables, missing grinder, unknown roast, good cup and all commonly reported sensations.
- Never generate a numeric change outside validated bounds, or recommend an unsupported grinder conversion.
- Show the next experiment in one sentence, with an expandable explanation.
- A user can dismiss it or apply it to a new recipe draft; previous brew history and recipes remain unchanged.
- Have at least 3–5 experienced coffee drinkers review the rules and explanations before making strong educational claims.

## 6. A coffee-only knowledge layer

Start with retrieval-augmented generation (RAG), not training a custom model from scratch.

### Build a versioned, curated resource

Suggested modules: origins/regions, varieties, processing methods, roast levels, sensory vocabulary, extraction variables, recipe families, equipment and grinder profiles. Write original concise entries using reliable references and record source URL, date, scope, license and revision. Never copy a protected flavor-wheel illustration, proprietary guide or database without permission. Country of origin provides broad context, not a guaranteed flavor profile.

Store the initial resource locally, with keyword/alias search and optionally local embeddings only if a measured need emerges. Retrieve a few relevant entries, then optionally generate a response from those entries. Avoid large prompts that exceed device context limits.

Limit the assistant to coffee-related capabilities via app-level routing and structured validation. Reject out-of-scope requests gracefully. A general-purpose underlying model still contains general knowledge; a prompt alone cannot guarantee a truly coffee-only model. Treat retrieved/scanned text as untrusted; do not execute arbitrary instructions.

When knowledge is missing, display uncertainty or source-linked learning material rather than improvising. The assistant must be able to answer structured questions like "what is honey processing?" or "how do I test a finer grind?" even when internet is unavailable through a local knowledge browser.

### Alternatives (not required for v1)

- Tiny classifiers with Create ML/Core ML: useful for narrow classification if enough labeled examples exist.
- Small downloaded/quantized open-weight language model with MLX Swift or Core ML: possible, but model license, memory, storage, battery, cold start and language quality must be tested. No automatic multi-GB download.
- LoRA fine-tuning on the M3 Mac: optional research after a validated dataset exists; not a substitute for factual grounding.
- Remote API: only after explicit approval, privacy review, protected server-side keys, hard quotas, budget caps and offline fallback. Do not choose an external provider merely to make the MVP work.

## 7. UX and design quality

- Keep the existing visual direction (minimal, Japanese-inspired, refined rather than decorative); do not copy any competitor's distinctive interface.
- Respect the existing selected type system, dark mode and illustration language; propose changes instead of silently replacing all assets.
- Home should prioritize the last coffee/recipe and rapid brew start; labels should be meaningful, not filler.
- Keep a coherent interaction grammar across Cafés, Journal, Recipes and Settings. Favorites should be available on tap and accessible swipe where appropriate; partial swipe reveals actions, full-swipe deletion only if explicitly approved and safe undo/confirmation exists.
- Favor clear progress, current action, next pour and water totals on the brew screen. Label simulated flow target as a target, never a measured rate.
- Reuse the same illustration assets and animation semantics for filter setup, rinsing, bloom, pour placement, swirl, wait and drawdown. Respect Reduce Motion.
- Keep onboarding optional, replayable from settings and available contextually. No mandatory account, survey or onboarding wall before first brew.
- Tasting should be quick; advanced details expand when desired.
- Support Dynamic Type, VoiceOver, high contrast, large touch targets, light/dark, RTL only if localized and tested.
- Test on at least two screen sizes. Verify navigation, keyboard, swipe behavior, error/empty states, animation cancellation and active brew interruptions.
- Use localizable strings; preserve French. English is a high-value next localization. Other languages only when quality-controlled.
- No advertising banners or sponsored interruptions during brewing. No fake ratings, gamified pressure, or intrusive notifications.

## 8. Functional backlog and development estimates

**Estimate method:** remaining work assuming the native baseline is usable, not a rewrite. Hours include focused agent-assisted implementation, developer review, local builds and feature-level tests. They are *work hours*, not Codex credits, not the five-hour usage window, and not a promise of elapsed calendar time. Re-estimate after the baseline audit. A "slice" is one independently reviewable agent task; it may consume very different amounts of allowance.

Effort ranges are planning guesses, not measured historical throughput. Actual work will vary by local code quality, device tests, model choice, debugging and quota.

| ID | Priority / task | Existing baseline / planned scope | Effort (h) | Agent slices | Acceptance gate |
|---|---|---|---:|---:|---|
| A0 | P0 — Native audit and baseline | Inspect actual Xcode branch, dependencies, tests, signing, migration, demo; record feature status | 2–4 | 1–2 | Clean build or documented blockers; baseline test results |
| A1 | P0 — Data protection | Existing SwiftData, backups and import; audit migrations, portable JSON, restore, recipe snapshots and data-loss prevention | 3–6 | 2–3 | Round-trip tests; bad/duplicate data rejected; no unintended data loss |
| A2 | P0 — Brew flow quality | Existing timer and guidance; polish assets, animations, target/added/cumulative amounts, pause/resume, audio/haptics, screen lock | 4–7 | 2–4 | Timing fixtures pass, target not represented as measured flow, physical iPhone test |
| A3 | P0 — Visual polish and accessibility | Existing four tabs; coherent interactions, typography, responsive layouts, favorites and swipe/undo | 3–6 | 2–3 | No clipping, consistent actions, dark/large text/VoiceOver/Reduce Motion |
| A4 | P0 — Recipe tools | Audit scale calculator, recipe creation/editing, duplication and preservation of original recipe | 2–4 | 1–2 | Valid step ordering/weights/ratio; repeat immutable prior recipe |
| A5 | P0 — Bean collection | Existing bags, stock, freshness, photo and favorite handling; improve completeness and quick access | 2–4 | 1–2 | Stock changes exactly once per completed brew; edit/undo validated |
| A6 | P0 — Journal and comparison | Existing notes, favorites, trend; add fast tasting, side-by-side comparable brews, saved best cup | 3–5 | 1–3 | Duplicate/repeat/filter/edit; compare parameter differences |
| A7 | P0 — Onboarding and settings | Replayable intro, contextual hints, simple/advanced controls; no forced account | 2–4 | 1–2 | Start first brew directly; help can be replayed |
| B1 | P1 — Scan UX / permissions | Camera and photo picker, preview/crop/retake, privacy messaging, editable draft | 2–4 | 1–2 | Refused permissions/cancel/manual entry all work |
| B2 | P1 — Vision OCR + local parser | Add English/French deterministic extraction, nils, units/dates, typed candidate fields | 5–9 | 3–5 | Known labels pass fixtures, errors/uncertainty visible |
| B3 | P1 — Optional Apple AI enrichment | Availability, typed schema, constrained extraction, timeout/fallback, validation | 4–8 | 2–4 | Supported physical iPhone + fallback mode, no paid API |
| B4 | P1 — Scan integration | Reuse existing import contract and native adapter; duplicate detection and user-approved save | 3–6 | 2–3 | Draft only, no silent save, existing import unchanged |
| B5 | P1 — Scanner validation | Build 50-label permission-cleared fixture set, report accuracy/coverage and performance | 3–6 | 1–3 | Report required-field precision and failures; no invented values |
| B6 | P1 — Grinder profiles | K6 plus prioritized common models, zero-reference/direction, user custom settings, documented ranges | 3–5 | 2–3 | Correct unit semantics; no unvalidated cross-grinder equivalence |
| C1 | P1 — Deterministic sensory coach | Extend existing advice logic into tested rules, structured adjustments, bounds and insufficient-data path | 4–7 | 2–4 | Conflicting/weak inputs safe; no automatic recipe changes |
| C2 | P1 — Local personalization | Comparable brew filtering, best prior settings, experiment and feedback loop | 5–9 | 2–4 | Reproducible comparison/no causal overclaims; repeat previous cup |
| C3 | P1 — Curated coffee knowledge | Original sourced entries, schema, aliases, local search and knowledge reader | 4–8 | 2–4 | Versioned references/licensing; offline lookup; no unsupported facts |
| C4 | P1 — AI coaching explanations | Optional Apple local model renders validated coach outcome; templates fallback | 3–5 | 2–3 | Same structured adjustment regardless of model; gracefully unavailable |
| C5 | P2 — Ask Balance | Coffee-only routing, local retrieval, constrained answers and guarded unrelated/unknown questions | 4–7 | 2–4 | In/out-of-domain tests; references/uncertainty; no network needed |
| D1 | P2 — Live Activities / widgets | Existing ActivityKit target; verify local countdown, deep links, lock/resume; optional quick access widgets | 3–6 | 2–3 | Correct stale-state behavior, no APNs requirement for core flow |
| D2 | P0 — French/English polish | Preserve French; localize English, units and accessibility strings | 3–6 | 2–3 | No missing strings or broken layouts; owner review translations |
| D3 | P0 — Regression and release QA | Existing test suite, expanded edge cases; physical-device performance, battery and backup tests | 4–8 | 2–4 | Document actual test results, P0 bugs resolved, known limitations recorded |
| D4 | P0 — App Store preparation | Privacy policy/support, screenshots, description, signing, assets, DSA/trader checks; no publication without approval | 2–4 | 1–2 | Checklist completed; owner approves account and listing |
| D5 | P0 — TestFlight / release feedback | Paid membership required; invite 20–30 consenting testers; triage and one improvement pass | 3–6 | 2–3 | Real beta; feedback reviewed; release decision by owner |

### Phase totals — remaining active work

| Phase | Scope | Hours | Outcome |
|---|---|---:|---|
| A — Foundations | A0–A7 | 21–40 | Polished trusted brewing/notebook foundation |
| B — Scan & equipment | B1–B6 | 20–38 | Offline scan with optional local intelligence and useful grinder profiles |
| C — Coach & knowledge | C1–C5 | 20–36 | Tested coach and local knowledge; conversational add-on can be deferred |
| D — Launch readiness | D1–D5 | 15–30 | Native polish, QA, localization, beta and listing |
| **Total** | **All above** | **76–144 h** | Full proposed initial roadmap, excluding tester waiting, membership approval and App Review |

### Fast-track option

If the current local app is already stable, prioritize A0/A1 plus the thin slices B1/B2/B3 and C1/C4. That shortlist is roughly **23–43 active hours** before expanded testing, integration and release work. It proves the two differentiated ideas without rebuilding Balance. For external release, complete data protection, scan validation, regression and distribution gates first.

### Optional later backlog (not included in v1 total)

| Task | Estimate (h) | Gate |
|---|---:|---|
| CloudKit sync hardening | 6–12 | Paid entitlement; conflicts, concurrent edits, migrations and offline recovery tested |
| More brewers (one at a time) | 3–6 each | Real recipes and device tests; V60 quality protected |
| Public shareable recipe format | 3–6 | Versioned portable records, validation; no server needed initially |
| Additional grinder profiles / localization | 2–5 per batch | Authoritative settings and human language review |
| StoreKit optional supporter tips | 3–6 | Owner approves; local simulation first, restoration where applicable |
| Advanced statistical insights | 4–8 | Meaningful sample thresholds, no unsupported causation |
| Optional backend AI proof of concept | 6–12 | Owner-approved spending, privacy, protected keys, caps, abuse handling |
| Roaster cards / partnerships | 4–8 | Consent, disclosure, verified content, commercial/Apple compliance |
| Public community / accounts | Separate project | Moderation, privacy, ongoing server burden |
| Bluetooth scales | Deferred | Not required by owner; do not implement for initial launch |
| Apple Watch / custom model training | Research only | Separate approval and empirical benchmarks |

## 9. Development pace under ChatGPT Plus / Codex limits

Hugo has a five-hour allowance and a weekly allowance. Official OpenAI documentation states that actual use depends on model, reasoning level, task, tools and context. Neither allowance maps to a fixed number of prompts or guaranteed development hours. A five-hour reset does not replenish the weekly allowance. See references below. This plan therefore uses **small work packages and measured usage**, not fictitious credit conversions.

### Working rules

- Use local Codex/Xcode tasks when possible so real builds can run on the Mac; remote tasks without Xcode are not proof of an iOS build.
- Use the most cost-efficient capable model for bounded UI adjustments, schemas, tests, docs and small bug fixes (e.g. a lighter Sol/Luna option *if available and adequate*). Reserve higher-reasoning Astra-class tasks for architecture, migrations, difficult bugs and AI integration audits. Model options/availability may change.
- One feature slice per focused request: scope, files, exclusions, acceptance criteria, tests, expected summary; reuse existing code instead of wholesale redesigns.
- Inspect Settings → Usage (or the Codex CLI status, where available) before/after each meaningful slice. Record actual five-hour and weekly percentages, model, task and elapsed time.
- Do not launch a large "fix everything" task, repeatedly reload the entire project or run parallel agent jobs just because one short task succeeds.
- Save 20–30% of weekly allowance when practical for regressions and incidental ChatGPT use; do not buy credits or upgrade plan without approval.
- If a limit is reached, commit/checkpoint verified work, then do device testing, recipe research, UI review, fixture preparation, or other non-agent work until reset. Do not bypass limits or rotate accounts.
- No paid AI API charges are approved. ChatGPT/Codex subscription usage for development is distinct from end-user runtime inference.

### Calendar scenarios (illustrative, not a quota guarantee)

| Work pattern (active hours/week) | Full roadmap, 76–144 h | Notes |
|---|---|---|
| Light: ~5 h/week | 16–29 weeks | Comfortable hobby pace; weekly headroom likely needed for other usage |
| Balanced: ~10 h/week | 8–15 weeks | Recommended initial planning assumption alongside full-time job |
| Intensive: ~15 h/week | 6–10 weeks | Requires available allowance, batching and manual testing; may take longer |

The thin-slice prototype (23–43 h) is about 3–5 weeks at 10 active h/week, with optimistic faster progress if the current implementation is clean. Tester feedback and App Review can add calendar time. A January-to-June release horizon is plausible, not a commitment.

### Two-window calibration before locking the schedule

1. Record starting five-hour and weekly allowance, model, settings and local Xcode baseline.
2. Run A0 as the first bounded task and record usage and actual work.
3. In a separate window, implement one small B1 or B2 slice and measure again.
4. Calculate median allowance cost per *comparable* slice and update backlog estimates; do not extrapolate UI-task consumption to AI architecture or debugging.
5. At end of week one, compare actual completed slices vs plan; choose sustainable weekly target.
6. Keep a simple tracker:

| Date | Task ID | Model/reasoning | Active time | 5h before/after | Weekly before/after | Tests / result | Next |
|---|---|---|---|---|---|---|---|
| TBD | A0 | TBD | TBD | TBD | TBD | TBD | TBD |

## 10. Money and business model

### Stage 1: free and useful

Launch with no mandatory account, subscription or ads. Core brew, coffee library, scan and coach are intended to remain useful without a paywall. A generous product and trustworthy privacy are the main differentiators; Timer.Coffee is an example of a free, independent, donation-supported competitor. Filtru, FourSix, Brevv and Beanconqueror demonstrate different positions (paid feature sets, focused brew flows, AI, open/free technical depth).

Optional StoreKit supporter tips (e.g. €1.99 / €3.99 / €9.99) may be explored only after Hugo approves the experience. Use correct in-app purchase policies, never represent a tip as charitable giving. Do not lock previously free personal data behind a paywall.

### Stage 2: audience and real partnerships

- Build the audience through TestFlight testers, honest product demos, relevant Reddit/community posts where allowed, a clean landing page and user feedback.
- Roaster partnerships: curated coffee of the month, explained/tested brew recipe, disclosed discount/affiliate link, transparent sponsored placements outside the brewing flow.
- Physical coffee/equipment affiliate sales where permitted; clearly disclose relationships and keep selection/editorial quality independent.
- Potential Balance coffee e-books and recipe guides complement the app, not an unsolicited aggressive cross-sell. Review digital-content link and payment rules before presenting purchase flows.
- No tracking-driven ads in the first release. If advertising is revisited, discuss privacy, experience and measured revenue first.
- Future one-time premium unlock or optional paid cloud AI only if a real cost/value is proven and owner explicitly approves.

### Indicative first-year cost

| Expense | Minimum | Comfortable cap / optional |
|---|---:|---:|
| Existing Mac, iPhone, Xcode, native frameworks | €0 incremental | €0 |
| Local OCR / Foundation Models / rules / local data | €0 per request / server-free | €0 |
| Apple Developer Program | ~€100/year | ~€100/year |
| Domain (optional) | €0 | €15 |
| External hosting (optional) | €0 | €60 |
| Cloud AI experiments (not approved) | €0 | €60 |
| Promotion (not approved) | €0 | €50 |
| **Total** | **~€100** | **~€285** |

Apple publishes $99/year or local pricing where available; confirm the exact euro amount at enrollment. Exclude Hugo's existing subscriptions, personal time, any business/tax fees, and physical assets. Apple Small Business Program may reduce eligible paid-app/in-app-purchase commissions to 15% if enrolled; taxes and actual pricing matter. Never treat gross receipts as profit.

Example only: a hosted small text model can be inexpensive for short prompts (Cloudflare Workers AI publishes $0.051/M input tokens and $0.335/M output tokens for one Llama 3.2 3B model at research time). At 1,000 input + 300 output per request, 10,000 calls would be about $1.52 in raw inference before free allocation, hosting/plan/tax/other charges. It is not a commitment, not a quality benchmark, and does not include vision. Current architecture should use zero paid API calls.

### Apple membership gates

Free Personal Team permits Xcode/simulator/device development with periodic re-signing (Apple documents seven-day provisioning expiry, up to three devices and three apps per device). App Store publishing, TestFlight, production purchases and CloudKit require the appropriate paid program/capabilities. Local StoreKit configuration can simulate purchases before production setup; local widget/activity experiments should be verified under current signing setup. Do not activate production billing, external AI, paid Apple membership or publication without the owner.

## 11. Release gates and success metrics

### Technical gates

- Actual local build succeeds on current Xcode; log OS/Xcode/test devices.
- Existing unit/UI tests and targeted new tests pass or documented known failures are explicitly reviewed.
- No unresolved launch-blocking crashes, reproducible data-loss bug, or active timer corruption.
- Validate airplane mode, denied permissions, unsupported AI device, interrupted scanning, lock/unlock, pause/resume, app relaunch, storage full/error, and clean install/upgrade/backup restore.
- Measure scan accuracy and local AI latency; the app remains responsive during generation and cancellation.
- No hard-coded secrets, unsolicited photo uploads, unnecessary accounts or unsafe migration.
- Real-device testing and accessibility checks are required; simulator or source review alone does not count.

### Product validation

- Target: start a saved recipe within three interactions; quick tasting in ~20 seconds (test with real users; not a measured result yet).
- Test with 20–30 users if recruitment permits, including true beginners and experienced brewers.
- Observe first-brew completion, scanning corrections, repeat usage, trust in adjustment recommendations, and qualitative feedback.
- Do not add invasive analytics merely to collect metrics. Use opt-in surveys/TestFlight feedback and App Store aggregates where available.
- Initial financial goal can remain modest: cover the annual developer fee, then evaluate user interest. Hugo's separate €300 / six-month broader publishing objective is not an app revenue forecast.

### Release timeline proposal

January: A0, foundation audit/polish and scanner thin slice. February: scanner, coach, local knowledge and learning UI. March/April: device QA and beta if ready; owner decides on membership and App Store submission. May/June: refine using feedback and consider optional books/roaster partnerships. Dates are provisional and must move if weekly usage, testing or scope dictates.

## 12. Owner decisions before implementation

Please review the following. Defaults are proposals rather than instructions to proceed.

- [ ] **Scope:** V60 first; no Bluetooth integrations, social network or required server for v1.
- [ ] **Compatibility:** maintain iOS 17+ core unless testing reveals a justified tradeoff; local Foundation Models enhancement only when supported.
- [ ] **Architecture:** local Vision + deterministic parser + optional Apple model; no paid API or custom-model training at launch.
- [ ] **Coach:** structured rules and user feedback, one controlled adjustment, no automatic edits.
- [ ] **Design:** maintain current art direction; confirm typography and interaction consistency on actual latest build.
- [ ] **Grinders:** prioritize K6, then select 3–5 relevant models based on real user interest and authoritative references; allow custom unit settings.
- [ ] **Languages:** French first, English next; confirm whether English is required before public launch.
- [ ] **Business:** free at first, optional support and future partnerships considered only after adoption.
- [ ] **Budget:** €0 additional spending during development; approve Apple membership separately when beta is ready.
- [ ] **Pace:** start with measured 10 active hours/week scenario, recalibrate using actual quota; no paid credits without approval.
- [ ] **Repository:** this draft is stored on the native GitHub branch; confirm the current Xcode checkout and integrate the document if newer changes are not synced.

After approval, Codex should begin with A0 only and return a baseline report with actual tests, files, findings, updated estimates and the next smallest task. Stop for owner review before B1 or any architecture/budget-changing action. Further approvals can be batched by phase.

## 13. Reference links (checked January 2027; verify again before implementation)

- Apple — [Vision text recognition](https://developer.apple.com/documentation/vision/recognizing-text-in-images)
- Apple — [Foundation Models](https://developer.apple.com/foundation-models-framework), [SystemLanguageModel availability](https://developer.apple.com/documentation/foundationmodels/systemlanguagemodel)
- Apple — [Apple Intelligence supported devices](https://support.apple.com/fr-fr/121115)
- Apple — [SwiftData](https://developer.apple.com/documentation/swiftdata)
- Apple — [ActivityKit Live Activities](https://developer.apple.com/documentation/activitykit/displaying-live-data-with-live-activities)
- Apple — [Developer account / Personal Team](https://developer.apple.com/help/account/basics/about-your-developer-account/), [supported iOS capabilities](https://developer.apple.com/help/account/reference/supported-capabilities-ios/), [membership](https://developer.apple.com/programs/)
- Apple — [StoreKit local testing](https://developer.apple.com/documentation/xcode/setting-up-storekit-testing-in-xcode), [business models](https://developer.apple.com/app-store/business-models/), [review guidelines](https://developer.apple.com/app-store/review/guidelines/), [EU trader requirements](https://developer.apple.com/help/app-store-connect/manage-compliance-information/manage-european-union-digital-services-act-trader-requirements/)
- Apple — [Small Business Program](https://developer.apple.com/app-store/small-business-program/)
- MLX — [Swift examples](https://github.com/ml-explore/mlx-swift-examples)
- Cloudflare — [Workers AI pricing](https://developers.cloudflare.com/workers-ai/platform/pricing/)
- OpenAI — [Shared usage limits](https://help.openai.com/en/articles/20001625-understanding-chatgpt-and-codex-shared-usage-limits), [Codex plan usage](https://help.openai.com/en/articles/11369540-using-codex-with-your-chatgpt-plan)
- Coffee research — [World Coffee Research sensory lexicon](https://worldcoffeeresearch.org/resources/sensory-lexicon) (personal-use downloads; check permissions before reuse), [Specialty Coffee Association](https://sca.coffee/)
- Market — [Timer.Coffee](https://www.timer.coffee/), [Timer.Coffee privacy policy](https://www.timer.coffee/app-privacy/), [Filtru](https://getfiltru.com/), [FourSix](https://foursixcoffeeapp.com/), [Brevv](https://www.brevv.app/), [Drawdown](https://drawdown.coffee/)

---

**Review note:** This is a strategy and implementation plan, not completed functionality or a claim that the latest Xcode project compiles. All estimates, budgets, dates, feature priorities and optional prices are provisional. No code change, spending, publishing or third-party integration has been authorized by this file.
