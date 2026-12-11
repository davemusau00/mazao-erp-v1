# Mazao ERP — Hospitality-First Master Development Instruction (P0–P4)

> **Historical specification, 29 October 2026.** The [8 November SaaS and offline master plan](docs/MAZAO_ERP_FULL_FUNCTIONALITY_SAAS_OFFLINE_MASTER_PLAN_2026-11-08.md) governs ongoing delivery. The instructions and repository observations below describe the October baseline.

**Prepared:** 29 October 2026 (Africa/Nairobi)  
**Repository:** https://github.com/davemusau00/mazao-erp-v1  
**Purpose:** A hospitality-first, implementation-ready instruction for completing Mazao ERP v1. Prioritize restaurant orders, KOT, KDS, room operations and guest folios immediately after confirming a healthy CI baseline. Complete deeper inventory, procurement, finance and offline functionality in dependent slices.

> **Status:** Development specification, not an authorization to deploy, merge, close PRs, alter branch settings, or touch production data. Revalidate live GitHub state before execution.

---

## 0. Executive directive

You are the lead engineer responsible for completing the **existing** Mazao ERP v1 repository, not rebuilding it. Work as a careful maintainer of an operationally sensitive inventory, sales, hospitality and accounting system. Preserve the current design language, working vertical slices, immutable business evidence, database history, deployment isolation and operator workflows.

**Active priority order (supersedes older P0–P4 numbering in the reference tracks below):**

1. **P0 — Confirm green baseline and safe integration:** verify the newest exact-head CI, review/reconcile existing PRs and migration/recovery evidence, then establish the branch/release baseline. Do not spend a sprint re-fixing tests that already pass. Treat any newly failing required gate as a blocker.
2. **P1 — Restaurant/bar, KOT and KDS first:** make table-side ordering, kitchen/bar order tickets, dedicated station queues, kitchen display screens, item preparation, cancellations, reprints and sale/folio handoff work end-to-end.
3. **P2 — Hotel/front-desk operations:** complete room availability, reservations, check-in, deposits, guest folios, POS-to-room charges, checkout and housekeeping, integrated with restaurant KOT/KDS and payments.
4. **P3 — Deep inventory and business back-office:** canonical units/packages, locations, transfers, counts, sealed/open stock, recipes, purchasing, supplier/AP, advanced payment corrections and full finance/reporting.
5. **P4 — Offline reliability and final acceptance:** bounded offline cash, sync, security, additional hardware coverage, performance, accessibility, backup/restore and full-v1 acceptance.

**Practical priority:** First deliver a usable hospitality service loop: **waiter takes order → KOT reaches kitchen/bar → KDS shows and tracks preparation → item is served → cashier settles or charges an authenticated guest folio → guest checks out → source reports reconcile**. This visible operator workflow now takes precedence over completing every stock-location and wholesale back-office feature.

Technical reference sections later in this document retain the detailed former workstreams and some historical ticket IDs for traceability. The active roadmap and ordered delivery table control **what is worked on next**. Do not interpret an old section number as priority.

**Never call a feature complete just because its screen renders, its unit tests pass, or a local build succeeds.** Require source persistence, authorization, accounting/stock correctness, user journeys, negative cases, exact-head CI and the relevant production/physical evidence.

### Scope boundaries

- This is **Mazao ERP v1**, the repository named above. Do not import ServOs/SERVEOS source, schemas, database, containers, runtime secrets or migration history. The user has unrelated existing services; preserve them.
- The separate **Mazao Lite / shared-cPanel five-client** initiative is not implicitly authorized as part of this work. Do not replace Fastify/PostgreSQL or downgrade the deployment architecture to fit shared hosting.
- The Stockflow wholesale proposal may inform later enhancements, but do not silently add requirements beyond the current v1 PRD and accepted domain contracts.
- Do not rewrite finance, inventory or audit history. Corrections are new linked immutable evidence.
- Do not start, stop, reboot, restart, prune, or redeploy an unrelated VPS stack. Production changes, branch protection changes, merges, PR closures, destructive migrations and external service actions require separate explicit authorization after review.
- Automated payment-provider confirmation, eTIMS certification, payroll, reseller billing, public hotel booking, loyalty and advanced AI analytics are outside current v1 scope unless separately commissioned.

### Source-of-truth reading order

At the beginning of each work package, inspect the current commit, diff and relevant tests, then read:

1. **agents/AGENTS.md** and **README.md**.
2. **CODEBASE-TRUTH.md** and **docs/48-CODEBASE-TRUTH-EXECUTION.md** on the active feature branch.
3. **docs/27-V1-COMPLETION-REGISTER.md** and **docs/24-BACKEND-INTEGRATION.md**.
4. Relevant PRD and domain specs: **docs/01-PRODUCT-PRD.md**, **docs/03-PLATFORM-ARCHITECTURE.md**, **docs/04-DOMAIN-MODULES.md**, **docs/05-DATABASE-MODEL.md**, **docs/06-API-CONTRACTS.md**.
5. **docs/07-OFFLINE-SYNC.md**, **docs/08-AUTH-SECURITY.md**, **docs/09-FINANCE-ACCOUNTING.md**, **docs/10-POS-INVENTORY.md**, **docs/11-HOSPITALITY.md** when relevant.
6. **docs/15-TESTING-ACCEPTANCE.md**, **docs/21-RELEASE-AND-GOVERNANCE.md**, **docs/22-NONFUNCTIONAL-SLO.md** and the applicable ADRs.
7. **infra/CI-PIPELINE.md**, **infra/BACKUP-RUNBOOK.md**, and the current release/activation scripts before preparing any release.

Existing source code, migrations and passing contract tests take precedence over older prose when documenting *what currently exists*. The approved PRD and acceptance policy define *what must be completed*. Record discrepancies explicitly; do not silently select whichever description seems more convenient.

### Observed baseline and the updated CI rule

This is a time-stamped snapshot, **not** a permanently fixed head:

| Item | Observed evidence |
| --- | --- |
| Main | Commit **6119ee2d**; latest exact-main CI passed |
| Active PR | **#24**, feat/codebase-truth-s01 targeting main |
| Earlier candidate | **20553965f44e5eb1be385c980d001cf5d0e6ceb5**, account-label concurrency fix |
| Earlier candidate result | Run **40913466780** passed **244/244 API tests** but failed five browser checks; historical, not necessarily current |
| Latest inspected PR head at revision time | **e595d9789270192bcf6f37a28e8346b055e3c59d** |
| Latest inspected candidate workflow | Run **40917747989** was **in progress** at last direct check; do not infer success or failure before completion |
| Previous candidate workflow | Run **40916238417** on 042643c3 completed with **failure**; it is superseded by the newer head |
| Current release rule | **When exact-head CI is green, close the CI-remediation sprint and move to hospitality implementation.** Reopen it only for reproducible regressions |
| Pending migrations relative to main | **022–028**, with 026 count recovery, 027 scoped/blind counts and 028 tenant onboarding |
| Open PRs | **#13, #14, #15, #16, #24** |
| Governance | Main reported unprotected and no rulesets returned |
| Production | Running source SHA/schema not independently verified |

Links: [PR #24](https://github.com/davemusau00/mazao-erp-v1/pull/24), [newest inspected candidate run](https://github.com/davemusau00/mazao-erp-v1/actions/runs/40917747989), [earlier browser-failure run](https://github.com/davemusau00/mazao-erp-v1/actions/runs/40913466780).

**Mandatory first action:** fetch and compare the current remote HEAD and latest Actions run. If the head changed, regenerate the baseline table, mark fixed and new failures, and work from the actual new commit. Never claim the above SHA is still the current tip without checking.

### Hospitality-first fast track: immediate execution directive

**P0 — Green baseline, not an endless CI sprint**

- Confirm the current PR head, latest exact-head workflow, all required jobs, applied migration list, and actual branch state.
- If the candidate is fully green, record the acceptance evidence and move directly to restaurant/KOT/KDS design and implementation. Do not rerun old red commits as if they were active defects.
- If a required check is red, isolate and repair the current failure only; do not treat historical account-label or wording failures as current without reproducing them.
- Reconcile old PRs and migration/backup evidence as parallel release governance, without making KOT/KDS wait for unrelated branch housekeeping. Merge, protection and deployment remain separately authorized operations.
- Produce a stable branch base for hospitality work; do not stack new kitchen modules onto an unaccepted or changing PR without explicitly documenting that dependency.

**P1 — Restaurant service, KOT and KDS: first operational milestone**

Build a dedicated restaurant/bar workflow using existing React/Fastify/PostgreSQL architecture, existing authenticated sessions, existing POS settlement and immutable command records. KOT means **Kitchen Order Ticket**; KDS means **Kitchen Display System**. The first milestone must have both a **paper-ticket workflow** and a **live kitchen screen**, not a cosmetic dashboard.

**P1.1 Configuration and authority**

1. Create server-backed table/section/station directories: dining tables, bar counter, takeaway, kitchen stations, expo/pass and applicable service areas.
2. Configure a menu item to route to one or more preparation stations, with preparation labels, modifier/options, availability and tax/price snapshots.
3. Define waiter, cashier, kitchen, bartender, expeditor and manager permissions. A waiter can fire an order only for an authorized outlet; a kitchen user can acknowledge/prepare but cannot alter the selling price or mark a payment settled.
4. Allow authorized station devices and printer profiles to be assigned without trusting a browser-provided outlet ID. A station displays only its authorized ticket feed.
5. Preserve table layout and operator task-first navigation: **Tables → Order → Send to kitchen/bar → Live KDS → Serve → Pay/Charge room**.

**P1.2 Durable order and fire contract**

1. Provide stable order/tab ID, item/line IDs, order version, fire revision, station routing, actor/device, timestamps and command IDs.
2. Support create, edit, add item, modifier, hold and fire. An unfired draft must be distinguishable from a fired ticket and a settled sale.
3. On fire, persist one immutable ticket batch with per-station ticket IDs and snapshots. Do not print or push a volatile client-only object and call it a completed KOT.
4. Fire exactly once under retry, two taps, HTTP timeout, waiter browser reload and station reconnect. New item additions create a **supplemental KOT** linked to the original; item cancellations create a clearly labeled **VOID/CANCEL KOT**, never silently rewrite an already fired kitchen ticket.
5. An item cannot be removed from active production without an authorized state transition, reason and explicit kitchen notification. A manager override is audited.
6. Cashier and room folio settlement must reference the same source order/line IDs and cannot create a second charge.

**P1.3 Physical 80mm KOT/BOT ticket**

Implement a station-specific, readable 80 mm template, with configurable characters per line, item wrapping, large modifiers, quantity, table/order identification, waiter, fire time, station, special instructions and legible urgency marker. Kitchen tickets must not show irrelevant cashier/payment fields.

Required ticket types:

- **NEW KOT** — first fired kitchen order.
- **ADD-ON KOT** — additional items after original fire.
- **VOID/CANCEL KOT** — approved cancellation after firing, visibly identifying affected lines.
- **BAR ORDER TICKET (BOT)** — station routing when applicable; do not confuse a bar station ticket with the customer receipt.
- **REPRINT/COPY** — explicit copy status, original ID, reason, operator and print-attempt reference.

Use durable document hashes and station queue identities. Track generated/queued/handed-off/acknowledged-if-capable/unknown outcomes. Browser print confirmation is not proof that paper emerged. Queue loss, missing paper and retry must not create duplicate business orders. A printer outage must leave tickets visible and recoverable through KDS.

**P1.4 Live KDS and preparation state**

Build an operator-grade tablet/desktop KDS with authorized station queues:

- **NEW → ACKNOWLEDGED → PREPARING → READY → SERVED** with explicit timestamps and actors; exceptions **ON HOLD**, **OUT OF STOCK**, **CANCEL REQUESTED**, **VOIDED** and **REOPENED WITH APPROVAL** as supported.
- Clear ticket/table number, elapsed time, item quantities, modifiers, special instructions, priority, service area, waiter, add-ons and void warnings.
- Large touch targets and high-contrast layout at 1024×600, landscape Android/tablet and desktop; sound/alert preferences optional but never the only notification.
- Real-time event delivery via an accepted mechanism with reconnect and authoritative refresh; polling fallback if live transport drops. No phantom duplicate ticket or silent disappearance after refresh.
- Ability to acknowledge, start, mark ready and complete each line/ticket as policy allows. An expeditor can coordinate handoff; waiter sees ready state without gaining kitchen editing authority.
- Offline KDS initially read-only/stale with a conspicuous connection warning unless a separate secure offline ticket policy is accepted. Do not silently queue food-preparation state transitions when disconnected.
- Full server continuation/history, role/tenant/outlet/station filtering, and immutable audit for cancellations/reopens.

**P1.5 KOT/KDS acceptance matrix**

Run a real API/PostgreSQL and browser suite for:

1. One dine-in table, two kitchen items and one bar drink, correct station routing.
2. Multiple simultaneous waiters; two cooks on one KDS; no duplicate processing.
3. Fire → print KOT → KDS acknowledgement → prep → ready → served → payment.
4. Kitchen printer offline while KDS remains available, followed by controlled reprint.
5. Add-on KOT, revised modifiers and partially cancelled order with VOID notice.
6. Waiter loses HTTP response after successful fire; original ticket recovered, never re-fired.
7. KDS reload, network reconnect, event replay, out-of-order delivery and duplicate events.
8. Table transfer, tab split/merge and double-settlement protection.
9. Invalid role, cross-outlet station subscription, guessed ticket ID and stale order version.
10. Restaurant cash/M-Pesa/manual credit payment and immutable receipt/cash-up integration.
11. Room-charge handoff to a real checked-in guest folio (enabled when P2 contract is accepted).
12. Physical 80 mm print comparison and Android/Windows KDS usability with explicit hardware status.

**First restaurant release boundary:** complete operational KOT/KDS with authoritative source orders and settlement; recipe/ingredient consumption may remain a clearly gated later dependency where absent. Never invent automatic COGS or silently mark ingredient consumption as accepted.

**P2 — Hotel/front-desk operations: second milestone**

Immediately after the restaurant source-order/KDS foundation, complete:

1. Room types, rates, room availability and reservation conflict protection with local hotel date semantics.
2. Walk-in/reservation check-in, staff authority and source guest/stay identity.
3. Deposit liability, partial payment and confirmed/manual-M-Pesa evidence.
4. Running folio for room nights, restaurant/bar orders, services, taxes, discounts and payments.
5. **Charge to room** from a KOT/KDS-served restaurant order: verify checked-in stay and approved folio, post exactly one charge, retain original order ID and expose it on guest statement. Kitchen completion and payment status must remain distinct.
6. Stay extensions, room moves, early/late checkout and approved outstanding balance policy.
7. Checkout, immutable bill/receipt, reconciled revenue/deposits/receivables, and room transition to housekeeping dirty → cleaned → inspected → ready.
8. Front-desk dashboard for arrivals, in-house guests, departures, unsettled folios, housekeeping blockers and room status.

**P2 acceptance journey:** reservation → deposit → check-in → guest orders meal → KOT prints and KDS marks ready → cashier posts exactly one room charge → folio shows it → partial payment → checkout → room dirty/inspected/ready. Validate two clerks racing to book the same room, lost folio-charge acknowledgement, duplicate fire and double checkout.

**P3 — Complete supporting inventory and back-office correctness**

After the first two hospitality milestones, fill the advanced dependencies: stocked goods/packages, authoritative locations and transfers, kitchen recipes/portions/yields, sealed/open bottle volume, waste, movement-aware counts, purchasing/supplier accounting, split tender/refunds, customer aging and complete finance/reporting. Prioritize the subset immediately required for safe menu ingredient cost and room accounting before unrelated wholesale extensions. Keep existing count recovery and approved manual M-Pesa behavior intact.

**P4 — Reliability and final acceptance**

Offline bounded cash and synchronization, broader hardware profiles, complete security/permissions, seven viewports, PWA upgrade behavior, full performance measurement, backup/restore and A–H release acceptance. **KOT physical-print and KDS device acceptance starts in P1**; do not defer those essential hospitality hardware checks to P4.

**Hospitality fast-track definition of success:** A real waiter, kitchen operator, cashier and receptionist can complete the integrated restaurant-to-room lifecycle on persistent server data with no duplicate ticket, food item, payment, guest charge, inventory claim or journal entry. Anything missing is explicitly unavailable or marked as a next dependency.

---

## 1. Global engineering contract

These rules apply to every P0–P4 ticket.

### 1.1 Vertical-slice architecture

One pull request should deliver one coherent operator outcome from UI to durable database evidence. Every supported command needs:

- Canonical, strictly validated request and response contract, including version.
- Authenticated tenant, outlet, actor, session and device context derived from the server.
- Role/capability authorization, with explicit single-use approval where required.
- Idempotent command ID and original-command status recovery.
- Atomic PostgreSQL transaction with correct isolation, lock ordering and bounded serialization/deadlock retry.
- Business-version conflict response with actionable, non-sensitive explanation.
- Source record, audit event and transactional outbox entry.
- Correct stock movement, valuation and/or balanced journal entries where applicable.
- Browser UI with loading, validation, forbidden, conflict, uncertain, success and recovery states.
- Unit, database, race, adversarial and browser tests, including replay after lost acknowledgement.
- Versioned additive migration, fresh/upgrade/rerun evidence and an operational rollback/recovery note.

Do not create UI-only promises or empty APIs. Do not bypass the domain command layer with ad-hoc financial SQL in routes or React components.

### 1.2 Financial and inventory invariants

1. Money is represented in integer minor units; quantity is decimal-safe and unit-aware. Avoid floating-point business arithmetic.
2. Each journal entry balances: debits equal credits, per currency and source transaction.
3. Posted receipts, payment evidence, cost layers, inventory movements and audit records are immutable.
4. Every physical quantity change has an attributable movement and permitted source command.
5. Replaying a command cannot create a second sale, stock movement, print commitment, supplier liability or payment.
6. Failed validation and conflicts produce **zero** business side effects; an uncertain response is reconciled by command status rather than treated as a failure or a success.
7. All queries and foreign keys enforce tenant/outlet scope. Never trust client-supplied tenant or outlet IDs as authority.
8. Client clocks and arrival order are not transaction authority for sales, accounting dates, posting period or inventory balance.
9. Provider-unverified manual M-Pesa evidence must remain clearly identified as **cashier-confirmed**, not bank/provider verified.
10. End-of-day, inventory, customer, supplier and finance reports must be reconcilable to immutable source transactions, never loosely generated from displayed UI totals.

### 1.3 Source-control and risk rules

- Start from a clean, fully identified checkout; preserve existing user edits, local branches and files. Do not reset, force-push, delete branches or rewrite a public history without specific approval.
- Check branch ownership and open PRs before editing shared files. Avoid two agents/PRs editing the same migration or transaction boundary concurrently.
- Keep schema changes additive. Never alter an already-applied migration, reset the production database or fabricate past audit history.
- Release by immutable full commit SHA and image digest, with a matching database migration ledger.
- Reuse the current React/Vite PWA, Fastify API, PostgreSQL modular monolith, command journal and design system.
- Keep risky new commands **online-only** until offline grants, persistence, replay and adversarial acceptance are complete.
- No hardcoded credentials, customer data, terminal tokens, payment references or provider secrets in code, fixtures, logs or documents.
- Do not label an unsupported feature operational. Hide/disable it with truthful operator copy and preserve navigation to supported functions.

### 1.4 Required artifacts per ticket

Each ticket closes with:

1. Updated requirement and decision reference.
2. Changed-file list and migration IDs.
3. API request/error examples and authoritative side-effect map.
4. Before/after screenshots for changed UI, with responsive and accessibility evidence.
5. Exact test commands, environment, commit SHA and observed pass/fail counts.
6. Security/tenancy/concurrency/replay test summary.
7. Release and rollback risks, compatibility notes and remaining gaps.
8. Updates to completion register and execution evidence register.

No percentages such as “95% done” unless calculated against a defensible explicit acceptance inventory.

---

## 2. Technical reference A — CI regression playbook (conditional)

**Activation condition:** Use this historical P0 playbook **only** when the latest exact-head CI is red or a new regression is reproduced. Once all required checks are green, CI remediation is a completed gate, not the top development priority. The active next job is restaurant/KOT/KDS. GitHub textual mergeability never replaces passing tests.

### P0-01 — Reconcile current HEAD and reproduce the exact failures

**Action**

1. Fetch main, the feature head, PR #24 metadata and current workflow job statuses. Record commit SHA, merge base, file diff, workflow run IDs and date.
2. Inspect the latest failed job log and retained Playwright trace/screenshot artifacts. Save an evidence index with the precise test name, symptom, first observed commit and suspected owner module.
3. Run the same locked toolchain used in CI: Bun 1.4.3, frozen lockfile, PostgreSQL 16, clean generated databases. Use an explicit disposable database; never substitute production or a named business fixture.
4. Reproduce each failure independently, then on the entire suite; distinguish a product behavior regression, a stale test expectation and environmental flakiness using traces and server evidence.
5. If a test is outdated, update its expectation only after confirming the new behavior meets the business requirement and the accessible UI contract. A test deletion or blind timeout increase is not a fix.

**Acceptance:** A current failure inventory exists; every reproduced failure has an explanation backed by observable state, not speculation.

### P0-02 — Close the finance account-label concurrency race

**Observed defect:** At the earlier head, two finance.account.label commands with the same expected catalogue version raced; one confirmed, the other reached HTTP 500 after PostgreSQL serialization error **40001**, whereas the contract required a controlled version conflict. The shared transaction wrapper already retries 40001/40P01 up to three times.

**Current attempted fix:** Commit 20553965 adds a transaction-scoped advisory lock keyed by tenant for this command before the system.commands insertion. API acceptance on that candidate passed 244/244. **Verify this fix; do not implement a redundant second lock solely because the older failure exists in history.**

**Review locations:** **apps/api/src/app.ts**, **apps/api/src/db.ts**, **apps/api/src/accountCatalog.ts**, **apps/api/test/account-catalog.integration.test.ts**, the command catalogue/authorization policy and the account-label migration.

**Required engineering review**

- Verify that lock acquisition precedes all conflicting writes and uses an exact tenant-specific key. Confirm two tenants do not block one another.
- Check lock ordering with command ledger, account-catalogue version row, audit and outbox. Look for inversions with other finance commands and deadlock potential.
- Prove a stale expected version returns a stable **CONFLICT/VERSION_CONFLICT** response, not a generic 500.
- Prove retries occur only around database work, without repeating an external payment, print, email or network effect.
- Confirm a single successful version increment and account-label revision, no duplicate journal mutation and no duplicate outbox business event.
- Verify same command ID plus identical payload yields the stored result, while same ID with changed payload is rejected.
- Test concurrent editors across sessions/devices and cross-tenant independence; run repeated 2-, 10- and 50-request contention trials.
- Add a regression test for exhausted serialization retry behavior, including controlled operator recovery if the system cannot safely decide the final outcome.

**Exit gate:** API test suite remains green on the current head; concurrent account edits never expose raw PostgreSQL 40001 as an unclassified HTTP 500; accounting evidence and original-command recovery stay correct.

### P0-03 — Fix the five browser acceptance regressions

The newest observed run passed 244 API tests and then failed these browser tests:

| Test | Observed symptom | Required investigation |
| --- | --- | --- |
| **e2e/count-local-draft.spec.ts**, cancellation case | Expected “No open outlet count” heading was not visible after cancellation confirmation | Inspect server cancellation response, count query refresh, local draft clearing, updated “No open stock count” copy, and the actual post-confirmation state |
| **e2e/count-valuation.spec.ts**, positive zero-baseline gain | Expected review dialog named “Review full stock count” not found | Inspect readiness gates, selected/full scope, dialog accessible name, authorization and valuation acknowledgement workflow |
| **e2e/count-valuation.spec.ts**, zero reference cost | Same review dialog missing | Verify zero-value gain requires an explicit policy explanation, approver acknowledgement and reason; confirm actual dialog opening path |
| **e2e/customer-language.spec.ts**, 1280px | Forbidden developer vocabulary visible in business UI | Replace technical copy with truthful customer language; retain precise recovery meaning |
| **e2e/customer-language.spec.ts**, 390px | Same language failure on mobile | Repeat text and accessible-label checks at mobile size and ensure no hidden/debug copy leaks |

The customer-language suite flags words including **server, backend, frontend, payload, command, tenant, basis points, revision, snapshot and coarse** in operator-facing text. The count screen currently displays wording such as “saved stock baseline”, “snapshot every active stocked good”, and “save the draft to the server”; replace jargon with language suitable for a cashier or stock counter without misrepresenting which data has actually been saved.

**Do not solve count failures by removing the unsent-draft or manager-approval guards.** Verify that local edits survive reloads, cannot be discarded silently, and are cleared only after server-confirmed save/cancel. Keep exact zero semantics, valuation review, variance reasons and command status lookup.

**Acceptance**

- All five tests pass without retries under the locked CI environment.
- Focused tests pass repeatedly in Chromium and Firefox where applicable.
- Full intercepted browser suite, cross-browser viewport matrix and real API/PostgreSQL browser integration pass.
- Traces show correct state progression, not accidental selector matches.
- UI accessible names and business copy are stable and documented.

### P0-04 — Re-run the full release validation ladder

Execute in this order, with a fresh generated database and no destructive access to live systems:

1. Frozen dependency install under the exact CI toolchain.
2. Apply all migrations to a fresh PostgreSQL 16 database.
3. Run the migrator again and assert checksum-safe no-op.
4. Typecheck both UI and API.
5. Run all API unit, integration, concurrency, negative and command-recovery tests.
6. Build the production PWA and run complete browser acceptance.
7. Run Chromium/Firefox desktop/mobile viewport matrix.
8. Run actual browser → Fastify → PostgreSQL integration.
9. Build the API container, perform its readiness and migration smoke test, and verify revision/image identity.
10. Preserve test reports, traces, artifact hashes and release metadata.

The current CI workflow's commands include **bun install --frozen-lockfile**, **bun run db:migrate**, **bun run typecheck**, **bun run test:api**, **bun run test:e2e**, **bunx playwright test --config playwright.browser-matrix.config.ts**, and **bun run test:integration**. Keep the canonical workflow as the authoritative implementation; do not substitute weaker local command variants as proof.

**Stop conditions:** a failing test, skipped mandatory job, migration mismatch, untracked fixture mutation, flake requiring retries, unresolved 500, missing upgrade evidence, or CI pass on a different head.

### P0-05 — Stabilize PR #24 review

Review every file touched by the candidate (the observed PR modified more than 160 files). Produce a change ledger grouped into S00 foundation, catalog/kinds, counts, onboarding/outlets/context switching, tests and documentation. Confirm each migration and backend feature has a reachable, authorized UI or is explicitly a backend-only prerequisite.

Do not mark the whole stack ready because all checks are green if the PR still combines unreviewed unrelated work. If splitting the large PR would materially improve review, propose a non-destructive staged-PR sequence preserving history; obtain approval before rebasing or closing the existing PR.

**CI regression playbook exit:** Full exact-head CI green, no critical unknowns in count/financial recovery, additive migrations checked, diff reviewed and candidate identity recorded. **No deployment yet.**

---

## 3. Technical reference B — Branch reconciliation, upgrade safety and governance

**Scheduling:** This is a continuing P0 integration/release governance track and may run alongside hospitality analysis. Do not delay KOT/KDS implementation merely to close already superseded PRs. No merge, protection or production change occurs without owner approval. Goal: one truthful code/schema baseline, accurate PR state and a recoverable release that cannot damage other VPS services.

### P1-01 — Reconcile open and historical branches without losing changes

The observed repository contained 19 remote branches. At preparation, four older PRs remained open and conflicted:

| PR | Branch | Historical purpose |
| --- | --- | --- |
| **#13** | fix/login-runtime-guard | Login throttling, production credential configuration and container acceptance |
| **#14** | fix/mixed-stock-count | Mixed gain/shrinkage stock count posting |
| **#15** | fix/account-self-service | Own account access and credential-target isolation |
| **#16** | fix/hotel-calendar-dates | Stable calendar dates and arrival/departure guards |

The repository's execution evidence records the unique historical patches as equivalent to already integrated work on main. Treat that as a **claim to verify**, not as permission to close or delete anything.

**Procedure for each PR**

1. Fetch branch head and current main; record both full SHAs, merge base, PR title/state, checks, review threads and diff.
2. Compare commits and patch identities. Where squash/rebase history obscures ancestry, compare the actual implementation, assertions and observable behavior, including tests.
3. Check whether main or PR #24 supersedes the work and whether newer changes preserve or strengthen its original security/operational guarantee.
4. Produce a table: **original requirement → branch implementation → equivalent current source → current passing tests → disposition**.
5. Classify as **fully superseded**, **partially superseded**, **still required**, or **unsafe/outdated**. Do not merge conflicting old code simply to close a branch.
6. Recommend closing a verified superseded PR with an explanatory note and links to integrated commits/tests. Leave unverified PRs open with an explicit missing-coverage ticket.
7. Preserve all remote branch refs until the owner approves cleanup. No forced branch deletion as part of this task.

Also inspect divergent but historically merged branches such as stock-exception sales, staff workspace and release-gate reliability; compare their current patches before declaring them redundant.

**Acceptance:** no unresolved unique requirement hides in a dismissed PR; the PR list correctly communicates what is being actively developed; no historical feature is accidentally reapplied.

### P1-02 — Migration 022–028 audit and realistic upgrade rehearsal

Main contains migrations through **021**. The feature candidate adds:

| Migration | Domain | Essential verification |
| --- | --- | --- |
| **022 — credential operation fencing** | Password operation recovery | Lost acknowledgement and late original cannot repeat or undo a newer credential change |
| **023 — catalog maintenance** | Versioned product/category identity | Pre-existing duplicate SKU or category-label ambiguity is detected and resolved through reviewed preflight, not silently normalized |
| **024 — catalog item kinds** | Goods, services, prepared items | Existing products retain correct stocked semantics; financial and inventory routes enforce new kind |
| **025 — command capability evidence** | Command authorization | Legacy commands do not gain broader recovery or replay authority |
| **026 — count recovery** | Movement-aware recount | Prior counts remain immutable; reviewed baseline updates do not post hidden stock or journals |
| **027 — scoped/blind counts** | Selected-item count and baseline redaction | Unauthorized counters cannot see hidden baseline quantities or derive them through other count routes |
| **028 — tenant onboarding** | SETUP/LIVE/LEGACY_ACTIVE | Existing live businesses remain usable as LEGACY_ACTIVE; new businesses cannot trade before reviewed go-live |

**Preflight**

- Enumerate migrations, dependencies, transaction boundaries, indexes, uniqueness constraints, locks, triggers and rollback limits.
- Examine real-shaped **sanitized** historical fixtures: duplicate SKU/barcode, mixed category labels, missing references, multiple outlets, old devices, open count, saved offline journal, ongoing shifts, reservations, finance periods and old code-version data.
- Build read-only detection reports before attempting any data correction.
- Avoid migrations that rewrite historical posted receipts, product snapshots, inventory movements, accounting entries, or original command payload hashes.
- Measure lock duration and table-scan impact against realistic fixture sizes. Make long index builds or backfills operationally safe.

**Upgrade matrix**

1. **Fresh**: empty database through 028, bootstrap new tenant, setup/go-live and first sale.
2. **Upgrade**: restored pre-022 fixture through 028; compare identities, balances, ledger and history before/after.
3. **Rerun**: all checksums match, zero schema drift, no duplicate revisions.
4. **Compatibility**: previous client/API against compatible schema during the planned rollout window; unsupported versions fail safely with upgrade guidance.
5. **Partial failure**: controlled interruption during an upgrade; prove resumability and detection of an incomplete migration.
6. **Adversarial**: cross-tenant foreign keys, concurrent migration or operator requests, old command replay, malformed CSV, legacy auth context.

**Acceptance evidence must include** migration ledger SHA/checksum, applied sequence, elapsed time, before/after tenant/order/journal/inventory counts, unbalanced-journal count, stock valuation totals, irreversibility/forward-fix analysis and exact source SHA.

Do not run these rehearsals on a live named business database. Use isolated clones with credentials and personal data appropriately protected.

### P1-03 — Data recovery and rollback design

An application rollback is not automatically a database rollback. Separate:

- **API/static rollback:** reactivate the previous known-good immutable API image and PWA asset bundle after confirming they can read the upgraded schema.
- **Database recovery:** an encrypted, independently verified pre-activation checkpoint plus forward-compatible migration strategy; any restoration would discard writes after the checkpoint and therefore requires an explicit recovery decision and reconciliation plan.
- **Failed migration:** halt, retain logs and snapshot, and apply an additive repair or approved point-in-time recovery. Never blindly down-migrate a financially active database.
- **Command uncertainty:** look up original command ID before retrying; do not generate a fresh ID for an operation that might already have committed.

Existing runbooks include an off-host Windows DPAPI backup check and an encrypted offsite backup approach. DPAPI-only copies are account-bound and are **not** a sufficient portable unattended recovery design. Prove that the recovery key, runner availability, restoration environment and retention are viable. Do not claim RPO or RTO budgets until demonstrated.

**Minimum rehearsal**

1. Capture encrypted off-host backup without exposing plaintext in logs or Git.
2. Restore into an isolated PostgreSQL 16 container without production network access.
3. Verify schema version, tenant/outlet identities, order counts, unbalanced journal count, stock valuation and source control totals.
4. Rehearse new migrations on the restore.
5. Verify current and rollback API compatibility, then simulate failure and restoration/forward correction.
6. Document a precise operator runbook: who approves, how to stop only Mazao, what files/artifacts are needed, how to confirm data and when to abort.

### P1-04 — Protect main and enforce release rules

**Change proposal, requiring owner approval:** protect main using GitHub rulesets/branch protection after checking available repository plan and permissions.

Proposed rules:

- Pull request required; no direct push to main.
- Mandatory passing exact-head **TypeScript and production build** and **API container validation** checks, plus additional distinct required checks if CI is split.
- Stale approvals dismissed when code changes; at least one independent domain-sensitive review, with explicit finance/security/offline ownership.
- No bypass by routine pushes, no force pushes and no branch deletion.
- Signed commits/artifact provenance or attestations if feasible; at minimum auditable immutable SHAs/digests.
- Prefer linear history or a documented merge method; ensure branch comparisons remain interpretable.

Before enforcement, verify the check names emitted by the current workflow and confirm that new PRs can meet them. Protecting a branch with the wrong check identifier can block legitimate work indefinitely.

**Acceptance:** the owner approves the exact policy and a test PR demonstrates enforcement. Never change settings just because the plan recommends them.

### P1-05 — Exact-SHA staging, publication and production activation

**Only after the current green-CI baseline and the applicable governance/migration/backup acceptance (historical tickets P1-01 through P1-04):**

1. Merge only reviewed, accepted work, under approved branch policy.
2. Verify **new exact-main** GitHub Actions again after merge; PR-head green is not a substitute for main-head green.
3. Record full source SHA, migration upper bound, dependency lockfile hash, PWA artifact and API image digest.
4. Deploy the release to isolated staging; test new tenant bootstrap, old tenant upgrade, multi-outlet switching, catalog maintenance, counts, POS and cash close.
5. Verify client/PWA service-worker upgrade handling with drafts and unknown command outcomes.
6. Capture and restore a fresh checkpoint; verify output controls.
7. Prepare rollout plan, canary/smoke checklist, rollback compatibility and maintenance/communications plan.
8. **Ask the owner for explicit production authorization.** Only then run the existing scoped Mazao release scripts; never touch ServOs or any other Docker Compose project, container, domain, nginx block or database.
9. After activation, verify actual deployed SHA, HTTP readiness, migration ledger, key operator flows, data counts, audit/outbox health, background-job state and monitoring alerts.
10. Observe a defined pilot window; record any exception, owner acceptance and remediation ticket.

**No-go if:** critical negative test fails, production data backup is unverified, migration makes the previous API unusable without an approved recovery plan, cross-service isolation cannot be proven, operator cannot recover unknown commands, or technical performance exceeds an unapproved risk threshold.

**Integration-governance exit:** accepted main SHA, accurate PR inventory, safe migrations, independently restorable checkpoint, governance as authorized, immutable artifacts and reviewed deployment decision. Production activation remains a distinct authorized act.

---

## 4. Technical reference C — Inventory and product operations (active P3)

**Scheduling:** This detailed inventory program is now a P3 workstream. Deliver only the minimum safely required stock/recipe integration to support P1 restaurant KOT/KDS and P2 hotel billing before undertaking the larger location/transfer/package backlog. Goal: complete stock quantity/value authority without ambiguity.

### Inventory dependency order (active P3)

Implement **units/packages → stock locations → balances/movements → transfers/adjustments → location counts → sealed/open and recipes → imports/reporting**. Do not implement location-scoped counts against an outlet-wide balance. The existing S01 count **areaLabel** is descriptive text only; it is not a stock-location foreign key.

### P2-01 — Canonical item identity, units, variants and packages

**Design contracts**

- Keep a stable canonical product identity independent of display name, SKU or barcode. Distinguish stocked good, non-stock service and prepared/recipe-driven item.
- Define one canonical stock/base unit per stocked product, with explicit conversion rules for sellable packages. Example: a carton of 24 each consumes exactly 24 base units; an open 750 mL bottle consumes a base-unit volume defined by the item policy.
- Use exact decimal/rational arithmetic and a declared scale/rounding policy. Prevent fractional quantities for indivisible units without an approved rule.
- Support versioned package/variant identity, unique scoped barcodes, package conversion, sell price, tax identity, reference cost, activation state and effective audit evidence.
- Separate SKU/barcode aliases from product identity; duplicates or ambiguous aliases must block reviewed imports rather than map silently.
- Historical sale lines must retain original item name, package quantity, base-unit multiplier, unit price, tax, cost and variant snapshots so later catalog edits cannot rewrite receipts.
- Price-list and inventory-unit evolution requires versioning and a reviewed transition plan for active carts, counts, imports and recipes.

**Suggested operator flows**

1. Create stocked item and base unit.
2. Add a package or variant with a unique barcode and exact conversion.
3. Receive stock in carton/piece units with conversion preview.
4. Sell one package; display customer-facing unit, exact price and resulting base-unit movement.
5. Archive package while preserving old transactions.
6. Merge or correct an identity only through a reviewed, traceable operation.

**Tests:** every conversion direction; zero/negative/overflow factors; barcode duplication; boundary decimal precision; mixed units; package sale/refund; concurrent catalog edit; archived package replay; old receipt immutability; tenant/outlet isolation.

**Exit:** receiving, sale, return, count and inventory reports agree on canonical base quantities and valuation while showing understandable transaction units.

### P2-02 — Stock-location authority and balances

Define actual physical locations (e.g., Main Store, Front Counter, Bar Store, Cold Room, Housekeeping Store) as server-owned, tenant/outlet-scoped entities. A label typed on a count is insufficient.

**Proposed additive entities** (names are illustrative until reconciled against the actual schema):

- Stock location: immutable ID, tenant, outlet, name/code, type, operational status, version, allowed roles and audit.
- Location balance/projection: tenant, outlet, location, product, base quantity and valuation attribution.
- Location movement/evidence: movement ID, source command, product, quantity/unit, source/destination or adjustment cause, cost evidence, actor and effective timestamp.
- Reservation/provisional projection: separate physical on-hand from committed/reserved, in-transit, provisional-negative and sellable availability where supported.

**Migration safety**

- Introduce a default location for existing outlet balances with explicit source/backfill evidence; do not duplicate inventory value.
- Prove sum of location quantities equals existing outlet quantity for each stocked product at the cutover.
- Prove sum of location valuation/projections reconciles to outlet inventory control and movement history under the chosen valuation policy.
- Preserve existing movement foreign keys and command recovery during a compatibility transition.
- Add tenant/outlet/location composite constraints so stock cannot cross organizational boundaries.
- Use a deactivation guard for nonempty or referenced locations. Archive instead of deleting records.

**Questions requiring a policy decision:** whether source/destination locations can be in separate outlets, whether stock is valued at outlet or location level, and whether all physical locations are sellable. Default initial slice: **same-outlet locations and transfers**, outlet-wide moving weighted-average cost, explicit non-sellable location types. Expand inter-outlet only after accounting and tax implications are approved.

**Exit:** a manager can create a physical location, assign stock, view location-level balances, and reconcile exactly to existing outlet totals with no duplicate quantity/value.

### P2-03 — Auditable transfers, including partial receipt and in-transit policy

Design one atomic, versioned transfer protocol using the canonical product/base unit and real source/destination IDs:

1. Select source, destination, product/package quantity, operator and reason/reference.
2. Validate both locations, product kind, available quantity, business period, device and user authority.
3. Lock relevant rows in a stable order; reserve or deduct source according to approved transfer policy.
4. Record immutable transfer and source/destination movement evidence with one command identity.
5. For a single-step intra-outlet transfer, commit source debit and destination credit atomically; net outlet on-hand and inventory value remain unchanged.
6. For a two-step or inter-outlet transfer, explicitly model dispatched, in-transit, received, partial, rejected and corrected states; never present dispatched goods as present at destination.
7. Support duplicate scan, lost acknowledgement, crash between steps and correction/return without double receipt.

**Critical tests:** 20 concurrent transfer/sale/count commands; insufficient stock; unrecognized barcode; duplicate request ID; transfer into inactive location; partial receipt; physical discrepancy; outlet/tenant swap; transaction rollback; period closure; restored database replay.

**Exit:** transfer history answers **what moved, where from, where to, when, by whom, why, at what valuation and what remains in transit**.

### P2-04 — Waste, damage, shrinkage and authorized stock corrections

Introduce distinct reason families with clear finance treatment:

- Spoilage/expiry; breakage/damage; spillage; theft/unknown loss; sampling/complimentary use; administrative correction; supplier rejection/return; misclassified package conversion.
- Require actor, approver when necessary, product/location, physical quantity, reference/evidence, reason, cost basis and accounting date.
- An adjustment reducing stock must post the correct cost to an expense/loss or designated clearing account; a positive correction must use approved valuation with explicit estimate policy.
- Prohibit negative stock unless an already-approved confirmed-exception flow explicitly authorizes it; do not hide unconfirmed losses in a zero balance.
- Corrections to erroneous adjustments are linked reversing entries and replacement evidence, never edits to the original movement.

**Tests:** reason authorization, amount limit, variance approval, cost rounding, journal balance, replay, concurrent sale, closed period, zero-cost stock, mixed gain/loss, wrong outlet and export reconciliation.

**Exit:** physical adjustments are auditable, economically classified and reflected consistently in location, outlet and finance reporting.

### P2-05 — Complete count scopes, movement-aware recovery and local drafts

Preserve S01-03 through S01-07 rather than rebuilding them. The current proposed branch includes:

- Full-outlet and selected-item scopes.
- Blind baseline redaction for counters.
- Movement-aware review/recount of affected lines.
- Unsent draft recovery in IndexedDB scoped to actor, tenant, outlet and count.
- Zero-baseline gain value review and manager acknowledgement.

**Required extension after location authority exists**

1. Add a server-authoritative location scope with location ID and scope snapshot. Do not reinterpret the descriptive area label.
2. Define a stable count baseline by product/location, effective quantity and valuation; include source movement cursor/version.
3. Permit normal trading while a count is open. Reconcile intervening movements at review, with explicit recount of affected physical lines; never synthesize a physical observation by arithmetic.
4. Preserve original count ID, opening baseline, reasons, recount revisions and approval evidence.
5. Keep manager review mandatory for variances and zero-reference positive gains. Enforce same policy in API and UI.
6. Save drafts locally only as recoverable evidence until server acknowledgement; do not clear on navigation, uncertain response or cancelled request.
7. Handle two tabs, lost save response, storage quota failure, stale count version, role/context switch, uncounted hidden rows and barcode focus.
8. Count-post remains atomic: complete and valid reviewed lines or zero posted movements. A post cannot create partially applied gains and losses.

**Acceptance scenario:** start a blind count at Bar Store; save two lines; sell one item during the count; refresh browser; recover local draft; review changed baseline; recount only affected lines; manager approves zero-cost gain; post; verify count movement, cost, report and audit without blocking unrelated sales.

**Exit:** a physical count works by location and at full-outlet level, with no drift from subsequent movements or stale local drafts.

### P2-06 — Sealed bottles, opened volume and other multi-unit consumption

Choose and document a unit policy before coding. A practical hospitality policy is a canonical measurable volume with sellable sealed-bottle packages and open-volume consumption:

- A new sealed bottle receipt increases physical stock by exactly its measured base volume or by a separately linked sealed-unit count with equal aggregate volume.
- Breaking a seal is an explicit conversion event; it cannot simultaneously leave one sealed bottle available and create extra open volume.
- Shots, glasses and serving portions consume measured volume using a versioned sale/recipe definition.
- Handle wastage, spillage, complimentary servings, empty bottle reconciliation and partial-open-bottle count.
- Support multiple bottle sizes and ensure barcode/SKU package mappings resolve unambiguously.
- Count sealed packages and measured open volume separately in the UI while reconciling to one canonical valuation and aggregate stock quantity.
- Never post the same bottle as both sealed and open stock value; never infer a physically opened bottle solely from a POS sale if the policy needs a deliberate opening event.

**Tests:** 750 mL bottle and 30 mL shot; full-bottle sale; repeated pours until exactly zero; attempted over-pour; mixed units; shot refund; spoilage; count discrepancy; multiple open containers; concurrent POS/scanner use.

**Exit:** no artificial stock creation or unexplained residual value when sealed stock becomes open servings.

### P2-07 — Recipes, modifiers, yields and prepared-item cost

Build versioned recipe definitions for prepared food/drinks only after canonical units and physical stock policy are accepted.

- Recipe: stable ID/version, output item and quantity, ingredient product/location policy, exact base-unit quantity, allowed substitution, yield/loss factor and effective status.
- Selling a prepared item references the exact recipe version and deducts validated ingredient quantities once at the authorized production stage (sale, fire or completion — choose and document one policy).
- Modifier changes must have explicit added/removed ingredient and price/cost effects.
- Cancellation before preparation must reverse reservations; cancellation after preparation must record waste/consumption evidence, not magically replenish cooked or poured stock.
- Standard estimated cost and actual weighted-average ingredient cost must be distinguished and reconciled.
- Recipe changes do not alter historical item costs, kitchen tickets or settled guest folios.

**Tests:** multi-ingredient recipe; partial stock; substitutions; duplicate fire; kitchen cancellation; sold item return; waste; cost drift; closed periods; two stations concurrently consuming shared stock.

**Exit:** one paid/fulfilled prepared item maps to one traceable consumption set and one source of cost of goods.

### P2-08 — Import and bulk catalog operations

Extend existing strict reviewed CSV import after the above entities are authoritative:

- UTF-8 CSV and bounded XLSX support, with explicit file/row/cell limits and no macro execution.
- Templates for base units, package factors, multiple barcode aliases, category, cost, tax, reorder policy and optional initial location.
- Dry-run validation with exact row numbers, duplicates, normalized identities, permissions, previewed stock/value impact and downloadable error evidence.
- Whole-batch atomicity or an explicitly reviewed chunked import policy, never silent partial success.
- Existing-product metadata update versus opening-stock adjustment must be separate reviewed operations.
- Recover original import identity after timeout/reload; revalidation invalidates stale assumptions when source catalog changes.
- Reject formula injection in exports and sanitize human-supplied text without changing retained command hashes.

**Tests:** blank/duplicate SKUs, overlapping barcodes, sheet formulas, malformed dates, negative costs, huge quantities, unsupported package units, price/tax overflow, mixed tenant records, stale preview, replay and clean rollback.

### P2-09 — Stock availability, valuation and reconciliation reporting

Publish explicitly labeled figures:

- Physical on-hand by item/location/outlet.
- Reserved/committed quantities.
- In-transit and quarantined quantities.
- Provisional stock-exception balances versus settled book balances.
- Sellable available quantity under the approved allocation rule.
- Weighted-average stock valuation, shrinkage/gain, transfer and consumption movement history.
- Items below reorder level, aging/expiry where real evidence exists and unmatched receiving/count events.

Every number must have an as-of source, date/time-zone, filters, continuation/export and drill-through to actual source movements. Demand the invariant **sum of location balances = outlet stock** and corresponding valuation/control reconciliations for every migrated product, with explicit exception records.

**P2 integrated acceptance journey**

Receive two cartons of a SKU at Main Store → transfer one carton to Front Counter → open one bottle/package → sell individual units and a prepared item → record damaged stock → run a blind location count during trading → recover a lost count acknowledgement → manager reviews/approves differences → export stock movement/valuation → reconcile journal and location/outlet totals.

**Inventory workstream exit:** all item semantics, transfers, adjustments, counts and costing agree across stock, receipts, cost of goods, journals and reports under concurrency and replay. Ship as multiple small PRs, not one giant rewrite.

---

## 5. Technical reference D — Business workflow completeness (active P1–P3)

**Scheduling:** Implement restaurant/KOT/KDS (P1) and hotel/folios (P2) first using the detailed restaurant and hotel contracts below. Advanced tender, procurement/AP and full finance/reporting remain P3 unless they are an immediate dependency for accurate restaurant or guest settlement. Goal: complete a real hospitality business day with one source of truth.

**Important:** Mazao already has source foundations for cash sales, cashier-confirmed manual M-Pesa, account charges, whole-line amount discounts, receiving, supplier bills/payments, operating expenses, period controls, customer statements, rooms and basic checkout. Inspect and extend them; do not create a competing POS, accounting subsystem or second room register.

### Business-domain dependencies (hospitality first)

1. Finish counter payment/return primitives before routing restaurant and guest folio settlement through them.
2. Deliver KOT/KDS preparation and source-order settlement first. Before enabling automatic ingredient deduction or claiming restaurant cost of goods, finish the minimum canonical inventory/recipe cost policy and acceptance. Full package/location/transfer operations can follow in P3.
3. Finish procurement source events before AP reconciliation and full finance reporting.
4. Finish deposit, folio and partial-settlement primitives before full hotel checkout.
5. Build financial statements and exports from accepted source workflows, not mocked report tables.

### P3-A — Sales, tender, refunds and customer accounts

#### P3-A01 — Held baskets and recoverable tabs

- Persist draft/held sale identity, actor, outlet, device, customer optionality, line prices/tax versions, hold reason, last edit/version and expiry/closure policy.
- Distinguish unsent local basket, server-persisted held basket, open restaurant tab and confirmed sale. Do not conflate these states.
- Support resume, edit, release, transfer to another authorized operator, cancellation and recovery after lost acknowledgement.
- Validate stock availability and current price/tax policy at settlement or under a documented price-hold rule.
- Prohibit duplicate settlement when two operators open the same held basket; show a version conflict and authoritative current status.
- Include basket cleanup and account/context-switch guards; never clear an unknown unsent command silently.

#### P3-A02 — Split and mixed tender

Implement one atomic sale settlement with multiple tender lines:

- Cash + cashier-confirmed M-Pesa; cash + approved account charge; or other explicitly supported combinations.
- Every tender component has amount in minor units, currency, method, reference, status, actor and unique evidence ID.
- The sum of settled tender must equal the sale amount after approved discounts/tax, with an explicit handling rule for cash change and overpayment; no unexplained residual.
- A manually entered M-Pesa reference records cashier attestation, not automatic provider confirmation. Reject duplicate references under the business's accepted uniqueness policy.
- If an external tender is uncertain, keep the sale pending and recover the same ID; do not issue a paid receipt until authoritative settlement exists.
- Tie confirmed tender to till expected cash, shift close, reconciliation, immutable receipt and journal postings.

**Negative acceptance:** payment split totals one cent short/over, duplicate reference, one tender late/failed, session switch, lost HTTP reply, concurrent settlement, closed till and replay.

#### P3-A03 — Approved price exceptions, line discounts and voids

- Preserve current fixed currency amount discount semantics. Add percent/line/order discount only after a documented tax and rounding policy.
- Require scoped single-use manager approval for high-risk discount, void, manual price override and post-fire cancellation; bind grant to exact command, actor, outlet, amount/limit, record version and expiry.
- Revalidate grant in the same transaction that posts the sale. Record approver, reason, policy version and original price/tax in immutable evidence.
- Never trust a client-side role badge as approval. Do not let a cashier reuse the same grant for multiple baskets.
- Support mixed tax categories and ensure receipt, cash-up, VAT reports and cost of goods reconcile after discounts and returns.

#### P3-A04 — Linked, tender-correct refunds and reversals

- Each return references original sale/order line, quantities, cost identity, tender allocation, customer/guest link and immutable receipt.
- Enforce maximum refundable quantity/value after earlier partial returns; reject duplicate/refunded-over-limit requests.
- Cash refunds use till authorization and available cash policy. M-Pesa/manual noncash refunds must not pretend the provider has transferred money; track authorization, payable/settlement and separately verified external evidence.
- Customer-account refunds reverse receivables and allocation according to an approved policy; never create cash movement merely because a credit was reversed.
- Stock-exception sale returns must reconcile provisional COGS and confirmed stock evidence without artificially increasing available stock.
- Post exact linked reversal/correction entries, balanced journals and tender reports. Handle closed-period returns through a valid current open accounting period with explicit relationship to the historical sale.

#### P3-A05 — Customer repayment and credit maturity

- Add terms, due dates, per-invoice/charge due balance, true overdue aging, credit-note/reversal linkage and policy-driven credit holds.
- Support cash and approved noncash/split collections with exact source allocation and separate provider status.
- Preserve FIFO and existing current statements where it is the accepted allocation rule; do not silently change historical allocation.
- Provide continuation, date filters, aging buckets, reconciled AR control account and customer statement exports.

**P3-A integrated exit:** Create a held basket → apply authorized discount → settle via cash and manual M-Pesa → print receipt → refund one line to the correct tender/liability → record a mixed customer repayment → close till → reconcile every tender, stock and journal source once.

### P3-B — Supplier master, purchasing and accounts payable

#### P3-B01 — Supplier identity and approved purchase orders

- Extend the existing supplier master with canonical identity, contact/tax evidence, payment terms, bank/M-Pesa payee details if authorized, status, duplicates/merge controls and secure access.
- Create a versioned purchase order with lines, exact unit/package, cost/currency/tax, outlet/location, expected date, requested/approved state and evidence attachments/links.
- Define approval thresholds and separated duties. A requester must not auto-approve a high-value PO merely by changing a UI field.
- Preserve supplier and PO snapshots on historical goods receipt, invoice and payment evidence.

#### P3-B02 — Partial goods receipt and receiving exceptions

- Receipt references PO line, supplier, delivery document, actual package/unit, accepted/rejected/short/damaged quantity, location, lot/expiry where relevant and source actor.
- Accept multiple deliveries against one PO without double counting; never receive more than ordered without a reviewed over-receipt policy.
- Book stock and goods-received-not-invoiced (GRNI) evidence once. Rejected goods may be quarantined, returned or never accepted under an explicit rule.
- Support supplier over/under-delivery, duplicate delivery note, order cancellation and lost acknowledgement.

#### P3-B03 — Partial invoice and three-way matching

- Match supplier invoice lines to PO quantities, accepted receipts, price/tax/currency and existing billed amounts.
- Support multiple partial receipts per invoice and multiple invoices per PO only where approved.
- Show variance: price, quantity, tax, freight and currency; block/approve according to policy.
- Maintain invoice version, due date, status, remaining liability, allocations and document/reference uniqueness.
- Prevent double expensing received stock. Distinguish inventory capitalization, expense line and recoverable/nonrecoverable tax.

#### P3-B04 — Landed cost, tax and weighted-average valuation

- Allocate freight, handling, import charges, approved discount and nonrecoverable taxes across eligible received lines using a documented weighting rule.
- Reject negative or zero denominator allocations; use integer money remainders consistently so distributed totals exactly equal source charge.
- Define whether allocation can occur after an item has been sold; if so, post a linked inventory/COGS variance correction instead of rewriting past cost.
- Provide audit trail from supplier invoice to receiving, stock value, expense and journal posting.

#### P3-B05 — Supplier credits, returns and payment corrections

- Return goods to supplier with linked inventory movement and payable/credit treatment.
- Apply credit notes, duplicate/overpayment corrections and unallocated payments with authorization and immutable history.
- Track cash/bank/M-Pesa supplier payment evidence separately from actual provider/bank verification.
- Complete cancellation policy for paid versus unpaid invoices, including reversal and settlement release.

#### P3-B06 — Supplier statements, AP aging and GRNI

- Produce supplier ledger with opening, bills, credits, payments, allocation and closing, including as-of date and statement source.
- Reconcile AP subledger to control account, GRNI to unbilled accepted deliveries and outstanding PO commitment to unreceived goods.
- Expose due/overdue and upcoming cash needs without treating purchase orders as posted liabilities.
- Require drill-down/export and no unbounded full-table load.

**P3-B integrated exit:** Create supplier → approve PO for 100 units → accept two partial deliveries → reject damaged goods → receive and match split invoices → allocate freight → make partial payment → issue supplier credit → reconcile AP/GRNI/stock and journal totals.

### P3-C — Complete restaurant and bar operations

#### P3-C01 — Restaurant service configuration

Introduce server-owned sections, tables, seats, service roles, prep stations, kitchen/bar routing rules, menu availability and business-hours policy. Table labels are not order authority; every tab/order has a stable ID and version.

#### P3-C02 — Persistent orders, modifiers and fire events

- Support create/edit/hold/fired/in-preparation/ready/served/cancelled/settled state transitions with explicit permissions.
- Snapshot menu price, tax, recipe version and modifier details.
- One fire command produces at most one durable ticket/event per station and order revision, even with retries, browser refresh or lost print response.
- Separate order acceptance, kitchen ticket creation, physical printing and preparation status. Printing failure must not silently delete an order.
- Preserve offline eligibility as **not supported** for kitchen firing until the specific offline authority is completed.

#### P3-C03 — Production, fulfillment and recipe consumption

- Route each item to correct kitchen/bar station, allow preparation progress and handoff with attributable actor/time.
- Couple stock consumption to the selected production/sale policy with idempotent evidence.
- Handle modifier substitutions, unavailable ingredients, waste and partial item cancellation after preparation.
- Lock only relevant entities; one slow kitchen screen must not block unrelated POS activity.

#### P3-C04 — Tabs, splits, transfers and exactly-once settlement

- Transfer orders/table tabs between authorized sections/operators with version conflicts resolved from server state.
- Split items/quantities, merge tabs, apply correct discount/tax and preserve historical component identity.
- Integrate payment with P3-A tender engine and room folio with P3-D; do not duplicate a payment handler.
- No partial settlement may leave both “paid” and “open” status for the same amount.

#### P3-C05 — End-of-shift controls

- Match fired items, prepared items, cancellations, complimentary/waste evidence, outstanding tabs, receipts, cash/M-Pesa tender, stock consumption and journals.
- Manager close must identify unresolved tickets, open tabs, pending provider evidence or missing kitchen acknowledgements before declaring the shift complete.

**P3-C integrated exit:** Waiter opens table → adds two meals/one drink with modifiers → fires exact tickets → bar consumes volume and kitchen ingredients → one item cancelled after prep to waste → table splits bill → cash/M-Pesa settlement → kitchen and financial reports reconcile.

### P3-D — Complete hotel guest lifecycle

#### P3-D01 — Room types, rates, calendar and availability

- Define room types, occupancy limits, rate plans, local date intervals, seasonal rules and authorized overrides.
- Use the hotel's configured time zone and date-only semantics for nightly occupancy. Preserve the prior calendar-date fix, including timezone boundaries and DST-style transition tests even if Nairobi currently has no DST.
- Prevent overlapping confirmed bookings, check-ins and out-of-service/maintenance holds through transactional constraint/locking, not UI-only availability checks.
- Quote and reservation rate/tax snapshots must survive later rate changes.

#### P3-D02 — Deposits, payments and liabilities

- Record reservation deposits as liabilities until earned/applied under the accepted accounting policy.
- Separate booking confirmation from actual payment receipt. Manual M-Pesa remains cashier-attested.
- Support partial, mixed and additional payments; refunds and no-show/forfeit policy must have reviewed approval and linked journals.
- Never count a deposit as room revenue twice when it is applied to the folio.

#### P3-D03 — Running folio and cross-module charges

- One authoritative guest folio contains room nights, taxes, food/bar items, services, deposits, paid amounts, approved credits, adjustments and remaining balance.
- Restaurant/POS room charges must use stable folio item and source order IDs, permissions, posting date and status; no copy/paste duplicate guest revenue.
- Provide folio itemization, running balance, guest statement, current/closed status and correction history.
- Support multi-guest/room assignment only after policy definition; do not infer liability ownership from a room number alone.

#### P3-D04 — Stay changes and date policies

- Permit extension, early departure, late check-out, room move, rate override and no-show with versioned review and explicit actual-night charging rules.
- Reprice only authorized future/unearned portions and append adjustment lines for posted items.
- Avoid overselling a room while two clerks edit stays. Respect maintenance/inspection holds.

#### P3-D05 — Balanced checkout and guest receivables

- Compute total earned charges, taxes, deposits applied, payments, refunds and outstanding balance in one authoritative transaction.
- Require a zero balance unless a permitted, approved guest credit/receivable transfer is explicitly configured.
- Generate immutable folio statement/receipt and ledger entries; create housekeeping dirty state after actual checkout, without automatically marking it clean.
- Recover an uncertain checkout by original command ID; never debit a guest twice.

#### P3-D06 — Housekeeping and room maintenance

- Model dirty, cleaning, inspected, ready, occupied, out-of-service and maintenance-hold states with authorized transitions, evidence and timestamps.
- A room cannot be sold into a blocking cleaning/maintenance status unless an explicit manager exception exists.
- Support task assignment, completion and inspection review without erasing prior checks.

#### P3-D07 — Hotel reporting and revenue controls

- Occupancy/availability, ADR, RevPAR, earned room revenue, deposit liability, guest balances, no-show/cancellation and housekeeping backlog, each derived from reservation/stay/folio evidence.
- Define night boundary/time zone and avoid treating future booking face value as earned revenue.
- Reconcile cashier tender and guest folio settlement to financial controls.

**P3-D integrated exit:** Quote → reserve overlapping-room-safe → receive deposit → check in → room service charge from POS → extend stay/change room → partial payment → settle or approve balance at checkout → room dirty → clean/inspect/ready → reconcile guest statement and hotel daily revenue.

### P3-E — Complete finance, assets and reports

Implement after source workflows are authoritative; do not create reports that imply completeness while restaurant/hotel/AP sources are missing.

1. **Posting policy:** controlled chart/account mapping versions, tax/account identities, multi-outlet reporting and permissions. Prevent mapping changes from reclassifying posted evidence.
2. **Opening balances:** reviewed import/correction with balance assertion and explicit effective period. Do not generate synthetic historical sales.
3. **Expenses and accruals:** connect ordinary cash/bank/noncash expense, prepayments, accruals, payment and reversal evidence to ledger and cash controls.
4. **Assets:** minimal asset register, custody, acquisition/expense or capitalization, useful life/depreciation rule, maintenance and disposal with linked journals and approvals.
5. **Bank/outgoing M-Pesa reconciliation:** exact statement import/line matching, duplicates, unmatched/missing cases, correction controls and manual-provider evidence warnings.
6. **Period close:** source-completeness checks, open exceptions, review/approve/close, late-post rejection and corrective posting into an allowed period.
7. **Statements:** supported P&L, balance sheet, cashflow if source data truly supports it, trial balance, source-control reconciliation and income/cost centers; mark partial statements explicitly rather than inventing missing assets or cash balances.
8. **Operational reports:** product/outlet sales, tender mixes, discounts/voids/refunds, gross margin, inventory movement/valuation, supplier liabilities, customer aging, guest revenue and restaurant service, with accurate filters, continuation, CSV/XLSX export and as-of source.
9. **Drill-down:** every figure should navigate to retained source records; access must respect role and tenant/outlet scope.

**Accounting gate:** Each business-domain PR includes tests asserting journal balance, period guards, source totals, and exact same result after duplicate command replay. Add a cross-module reconciliation suite that reads actual posted records, not test-supplied expected totals.

**Business-workflow workstream exit:** a business can operate one real online retail, restaurant and hotel day end-to-end; every charge/stock movement/return/expense/payment has exact authority and evidence; customer, supplier, room and financial controls reconcile. Unfinished screens remain explicitly limited until accepted.

---

## 6. Technical reference E — Offline reliability and final acceptance (active P4)

**Scheduling:** The advanced offline/synchronization and final cross-system matrix remain P4. **Restaurant KOT/BOT printing and operational KDS hardware acceptance are P1 deliverables**, not something to defer until this late workstream. Goal: complete resilient installed PWA operation and defensible full-v1 release evidence.

### P4-A — Offline authority and synchronization

#### P4-A01 — Signed, bounded offline cash grants

Offline is **not** “allow every API call to queue.” Begin with approved **cash-only, bounded sale operations** for explicitly enrolled devices and operators.

Issue a time-limited server-signed grant containing:

- Grant ID, protocol version, tenant/outlet/device/operator scope and issuer.
- Exact permitted command families and exclusions.
- Stock/item allocation or risk cap, money/value cap, sale-count cap and expiry/clock tolerance.
- Issued-at server sequence, credential/session/device revocation version and signature/key identifier.
- One-time redemption or deterministic usage ledger rules.

The server must validate grants on reconnect and prevent duplicate redemption across simultaneous devices. A revoked device that remained disconnected presents an unavoidable exposure window; explicitly bound and report that risk. Do not claim immediate offline revocation. Use a threat model for browser storage, private key material, XSS, device theft and user authentication.

**Explicit initial exclusions:** offline M-Pesa provider confirmation, offline credit issuance, refunds, supplier payments, hotel checkout, period close, approval issuance and restaurant firing until each has a separately designed risk policy and full acceptance.

#### P4-A02 — Durable local journal and projections

- Use versioned IndexedDB stores for permitted stock/catalog snapshot, price/tax policy, active grant, exact command envelope, dependencies, local sale/receipt evidence, replay status and durable change cursor.
- Save a complete local sale atomically **before** showing that it was retained. Use IndexedDB transaction completion, quota checks and schema migration guards.
- Distinguish local-only accepted-for-sync from server-posted. Label receipt as **provisional/offline**, with original local ID; never mark final server confirmation before it exists.
- On storage failure, unsupported browser version, grant expiry or insufficient allocation, block new offline sales with actionable guidance. Do not silently revert to in-memory-only records.
- Support multiple tabs safely using revision compare-and-swap or ownership/lease protocol. Background service-worker updates must wait while unresolved local transactions or printing exist.
- Provide recovery/export of local pending evidence subject to device and customer-data controls, with no unencrypted secret dump.

#### P4-A03 — Offline cash transaction contract

For each permitted sale:

1. Confirm actor/device grant is valid, stock allocation and price/tax snapshot are usable, and local limits permit the sale.
2. Construct one canonical command ID and immutable payload using accepted quantity/money rules.
3. Commit local journal entry, provisional receipt identity and consumed grant allocation atomically.
4. Show a truthful offline receipt state and customer-facing recovery instructions.
5. On reconnect, submit the **same** command with same hash. The server validates grant, authority, sequence and source version and posts at most once.
6. Reconcile local provisional receipt to server receipt/stock/journal or mark a visible conflict/dead-letter requiring supervised resolution.

No duplicate sale, no negative grant balance, no phantom stock refund and no claim that a local sale is already in a centrally reconciled cash-up until the server has accepted it.

#### P4-A04 — Dependency-aware replay and exact-once effects

- Maintain a durable, ordered dependency graph for commands relying on local grants, receipts, stock allocations or earlier accepted actions.
- Replay serially per conflict domain where needed; permit bounded safe concurrency only after a proven ordering policy.
- Handle HTTP lost response, server restart, 409 version conflict, duplicate command ID, 401/revoked session, 429, 503, timeouts and schema mismatch distinctly.
- Always query original command status before regenerating operations. If a response is uncertain, preserve the exact envelope and halt dependent commands until status is resolved.
- Make external printer/payment side effects separate from transaction replay. A replayed sale cannot automatically print a new “original” receipt without a copy/reprint policy.
- Provide explicit dead-letter states and supervised recovery; never discard a stuck business command because it exceeded a retry count.

#### P4-A05 — Durable change feed and monotonic synchronization

The server publishes an authenticated, tenant/outlet/role-scoped feed of committed relevant entity changes, each with stable event ID and monotonic cursor. A client:

- Persists cursor only after all events up to that point are applied locally.
- Detects a gap, expired cursor, revoked authority or schema incompatibility and performs a fresh, bounded rebase.
- Distinguishes stock truth from provisional local allocation and other devices' accepted events.
- Handles duplicate events without duplicate local projections.
- Does not download another tenant's stock, customer or payment records.
- Respects privacy and minimum data needed for offline operation.

#### P4-A06 — Retry, diagnostics, device loss and multi-device conflict

Build an operator-facing Sync Centre with statuses: **Saved on this device**, **Waiting to send**, **Checking result**, **Accepted by business**, **Needs manager review**, **Blocked by login/device**, and **Recovery required**. Provide counts, original IDs, last attempt, next safe action and protected export support.

Test revoked/lost device, local store corruption, interrupted migration, quota exhaustion, clock skew, expired grant, old PWA, worker update, two tabs, two devices selling the last allocated quantity, duplicated network submissions and supervisor reconciliation. Ensure a stolen device cannot mint its own grant or edit historical committed commands.

#### P4-A07 — The mandatory blackout suite

Run at least **100 permitted cash sales** while offline. Include:

- Browser reload and app process termination between sales.
- Rapid barcode scans, mixed tax, discounts permitted by grant and exact integer money arithmetic.
- Quota near exhaustion and expired/revoked/changed grants.
- Replay interrupted after 0, 1, 50 and 99 acknowledgements.
- Duplicate replay several times after a successful complete sync.
- Two devices with overlapping catalog but distinct allocations.
- HTTP timeout after server commit, server restart, old service-worker migration and local IndexedDB upgrade.
- Network jitter, reordered delivery, dropped responses and outbox publication delay.

**Acceptance:** every permitted sale is accounted for exactly once or remains explicitly unresolved with durable evidence; no silent loss, duplicate stock/COGS/journal, cross-tenant leak or fabricated final receipt.

### P4-B — Physical printing and device integration

#### P4-B01 — Printer profiles and immutable document identity

Support configured receipt and kitchen printer profiles, 80 mm paper width, character set, column width, margins, alignment, cut/drawer capabilities and readable item/tax/tender layout.

- Server owns immutable receipt/ticket content and a stable document hash/version; the browser/agent renders a versioned copy.
- Distinguish **document generated**, **queued**, **handed to print service**, **physically acknowledged if hardware supplies a signal**, and **status unknown**. A browser print dialog does not prove paper emerged.
- Reprints carry clear **COPY/REPRINT** identity and reference to original. Original command replay cannot fabricate a second sale or secretly reprint.
- Separate kitchen fire ticket delivery from final customer receipt.
- Handle printer offline, out of paper, USB loss, queue duplication, page scaling, landscape mismatch and failed cut. Recover queued jobs without losing the business source.
- Prefer supported browser/PWA printing where reliable; an optional local print agent requires explicit install, pairing, version and permission design.

#### P4-B02 — Barcode scanner and POS/touch profiles

Test the actual hardware classes used by the business:

- Windows 15-inch all-in-one POS using an Intel Celeron J3455-class processor, 8 GB RAM and 128 GB storage.
- Android tablet class such as the AirTab A09.
- Keyboard-wedge USB/Bluetooth barcode scanner with variable suffix, focus changes and rapid 50-product scan.
- Selected 80 mm thermal printers and any station printer explicitly supported.

Do not mark an untested model accepted because a simulation or browser screenshot looks good. Document OS/browser versions, firmware where relevant, print driver, observed timings, failures, operator workaround and acceptance sign-off.

### P4-C — Accessibility, responsive UX and performance

#### P4-C01 — Viewport and assistive matrix

Accept **all seven required viewports**: 1024×600, 1280×720, 1280×800, 800×1280, 1366×768, 1920×1080 and 390×844.

For every critical workflow validate:

- Keyboard-only and screen-reader navigation, semantic dialog/heading names, focus return and visible focus indicators.
- Touch target sizing, on-screen keyboard behavior, scanner focus recovery, reduced motion and high-contrast readability.
- No hidden/offscreen **Confirm**, **Cancel**, **Review** or **Recover** action at 600 px height.
- Loading/empty/permission/conflict/error/recovery states, not just the happy path.
- Customer-facing copy without developer jargon and with accurate pending/confirmed distinctions.
- Printable document sizes, PWA install/update prompts and responsive overflow.

WCAG 2.2 AA is a **target to measure**, not a compliance claim derived from automated scans alone. Include manual assistive testing with evidence.

#### P4-C02 — Measured service objectives

Measure against actual workload and device classes, recording p50/p95/p99 where appropriate:

| Metric | Existing proposed budget, not a proven result |
| --- | --- |
| Cashier product-to-basket feedback | p95 at most **100 ms** on accepted 8 GB/Celeron-class terminal |
| Local catalog search | at most **75 ms** |
| Warm POS load after cached worker | at most **2 seconds** |
| Standard API command processing | p95 at most **300 ms** excluding network/provider/worker; report transactional variation separately |
| New business first-use to first sale | research target **30 minutes** with clean setup data |

The historical production report recorded slow cold loading and a technical performance failure accepted as an exception. Reproduce and improve cold start, first screen paint, dynamic chunk loading, query plans, pagination, long tables, service worker caching and distinct-operator concurrency. Avoid declaring success based on bundle-size warnings alone.

Record tests at one tenant/1–5 devices/1,000 products, and then larger multi-tenant stages only when relevant. Never extrapolate unmeasured throughput.

### P4-D — Security, privacy, observability and operations

Implement and verify:

- Session, CSRF, origin, rate-limiting and brute-force protections for login, password and context switching.
- Role/capability/tenant/outlet/device authorization at every read, command and recovery route.
- Single-use approval grants and offline grant signing/key rotation.
- Secret rotation, minimal log exposure, structured audit correlation by command ID, sensitive-field redaction and separate app/DB credentials.
- Malicious CSV/XLSX, export formula injection, XSS, injection and oversized request tests.
- Metrics for transaction retries, deadlocks, business conflict rates, print queue age, sync dead letters, backup age, migration drift and release identity.
- Alerting with operator action and escalation boundaries, not only a dashboard.
- Retention, access/export and incident-response policy, with appropriate Kenyan privacy/legal review before production claims.
- Dependency vulnerability and supply-chain verification, reproducible locked builds, image digest and (when feasible) SBOM/provenance attestation.

**Do not enable telemetry that captures passwords, raw payment data, full customer statements or sensitive request payloads.**

### P4-E — Backup, disaster recovery and non-destructive production operations

1. Establish an unattended encrypted offsite backup schedule independent of one intermittently powered PC.
2. Verify retention, key custody, restore permissions and periodic restore into a separate host/container with no production network access.
3. Prove database consistency, migration state, tenants, journals, stock totals and command replay after restore.
4. Rehearse API image rollback and PWA static rollback without rolling schema backward.
5. Test loss of one server, an unresponsive database, a partially uploaded artifact, broken DNS/TLS, printer loss and network partition.
6. Keep ServOs and all unrelated applications/volumes/networks untouched; use explicit Mazao-only service identifiers.
7. Validate the application's canonical hostname, TLS and recovery instructions; do not assume VPS console availability.

The existing nonfunctional plan lists **RPO ≤15 minutes** and **RTO ≤4 hours** as goals conditional on proven backup design and drills. Until measured, report actual backup age and elapsed restoration time without claiming those targets are met.

### P4-F — Full v1 A–H acceptance and production pilot

Execute the repository's complete acceptance categories with source-backed evidence:

| Suite | Required journey |
| --- | --- |
| **A — First use** | Empty database → tenant setup → outlet/staff/device → item import → opening stock → first sale → print → cash close |
| **B — POS** | 50-item scan → split tender → mixed tax/discount/approval → refund/void → lost response → repeated replay |
| **C — Inventory** | Package conversion → sealed/open → transfer/waste → local draft/count during sale → exact valuation |
| **D — Hotel** | Competing reservation → deposit → check-in → room charge → partial checkout → housekeeping |
| **E — Finance** | Every journal balances → supplier/customer controls → expense/period closing → late-post rejection → exact reports |
| **F — Security** | Tenant swap, role escalation, grant forgery/revocation, approval replay, malicious import and lost device |
| **G — Offline** | 100 bounded cash sales during blackout → interrupted sync → restarts → duplicate replay → multi-device conflict |
| **H — Infrastructure** | Fresh deploy, additive upgrade, image rollback, encrypted offsite restore, live verification |

Add the seven viewports, actual terminal/scanner/printer tests and operator sign-off. Keep **HARDWARE_PENDING** or **PERFORMANCE_EXCEPTION** explicit; neither is the same as a full green acceptance.

**P4 definition of done:** documented full-v1 workflows have passed exact-SHA integration, security, offline, performance, accessibility, hardware and restore gates with a verified immutable release record and observed pilot operation. Unaccepted or out-of-scope functionality is visibly unavailable and documented.

---

## 7. Revised hospitality-first delivery sequence and PR boundaries

The following order is dependency-aware. This is a **review plan**, not approval to create/merge PRs or an estimate of elapsed calendar time.

| Order | Work package / suggested PR | Prerequisite | Hard exit gate |
| ---: | --- | --- | --- |
| 01 | **P0** verify newest exact-head green CI and migration state | Current feature head | No required failing/skipped gate; source SHA recorded |
| 02 | **P0** reconcile old PRs, migration/backup safety and release strategy | Existing source evidence | No lost patch; staging/rollback plan; owner authorizes merge/settings separately |
| 03 | **P1** server-backed restaurant tables, menu, stations and roles | Accepted code baseline | Orders and station scopes authenticated and persistent |
| 04 | **P1** durable order/fire/KOT source events | Restaurant configuration | One ticket batch per fire revision; replay and concurrency safe |
| 05 | **P1** 80mm kitchen/bar tickets and print queue | KOT source events | NEW/ADD-ON/VOID/COPY tickets and uncertain print recovery |
| 06 | **P1** live KDS by station and prep-state transitions | Fire/ticket events | Real-time/reconnect, correct station isolation and persisted status |
| 07 | **P1** add-ons, cancellations, table/tab changes and POS settlement | KOT/KDS and existing POS | No duplicate ticket or double sale; audit/history |
| 08 | **P1** integrated restaurant pilot and physical KOT/KDS checks | All P1 slices | Waiter → kitchen/bar → serve → cashier; real 80mm/tablet evidence |
| 09 | **P2** room types, rates, availability and reservation conflicts | Existing room foundation | Competing booking protection and date-only tests |
| 10 | **P2** check-in, deposit liability, partial payment and running folio | Reservation and payment source | No unearned double revenue or lost deposit |
| 11 | **P2** POS/restaurant charge-to-room integration | P1 source order + folio | One order → one authorized guest charge, retry-safe |
| 12 | **P2** stay changes, checkout, guest statement and housekeeping | Folio/room states | Correct balances, occupancy and dirty/ready lifecycle |
| 13 | **P2** integrated restaurant-to-hotel pilot | All P1/P2 slices | KOT/KDS → guest folio → checkout/housekeeping and source reports |
| 14 | **P3** minimal recipe/ingredient semantics for hospitality cost | Canonical stock base units | Correct kitchen cost without fabricated ingredient consumption |
| 15 | **P3** full units/packages, stock locations and transfers | Catalog/valuation decision | Location/outlet quantity and value reconcile |
| 16 | **P3** adjustments, waste and location-scoped counts | Locations + existing S01 recovery | Immutable movements, manager review and recount |
| 17 | **P3** sealed/open volume, recipes/yields and stock reports | Unit/consumption authority | No double inventory or cost of goods |
| 18 | **P3** supplier/PO, partial receiving, invoice match and AP | Inventory/cost foundation | GRNI, AP and valuation reconciliation |
| 19 | **P3** advanced split tender, refunds, approvals and customer credit | Existing POS and hotel/restaurant payment source | Correct tender reversal and receivables |
| 20 | **P3** complete supported finance, periods, assets and reports | Accepted source postings | Trial balance, subledgers and operational totals reconcile |
| 21 | **P4** physical device/offline cash grants and permissions | Online correctness/security | Bounded signed grants and revocation tests |
| 22 | **P4** durable offline sale journal, sync/replay/feed and blackout suite | Device grant and allocation | 100 sales; zero silent loss/duplicates |
| 23 | **P4** broader hardware, accessibility, performance and PWA upgrade | Accepted online/offline workflows | Seven viewports, measured device budgets and physical evidence |
| 24 | **P4** offsite recovery, security and full A–H final acceptance | All previous slices | Exact-SHA full-v1 release and pilot sign-off |

Large packages should be split again if they touch multiple unrelated domains or cannot be reviewed coherently. The point is one business behavior and its full test evidence per PR, not a rigid minimum/maximum PR count.

### Release milestones

**H1 — Restaurant service ready:** P0 baseline and P1 accepted. Tables/orders, KOT/BOT printing, KDS, preparation, waiter visibility, settlement and real device pilot work. Not yet full stock/restaurant accounting unless recipe/cost gates have passed.

**H2 — Hotel and restaurant connected:** P2 accepted. Reservations, deposits, folio, room charges from served orders, checkout and housekeeping work together. Real front-desk and kitchen workflows tested.

**H3 — Complete online business v1:** P3 accepted. Inventory/packages, consumption, purchasing, payment corrections and supported finance reporting reconcile with hospitality source transactions.

**H4 — Full documented v1:** P4 offline/device/security/performance/accessibility/disaster-recovery and A–H acceptance complete, with immutable release identity and pilot sign-off.

Do not hold H1/H2 improvements hostage until H4. Conversely, do not claim complete inventory costing, offline transactions or full v1 before their independent gates pass.

---

## 8. Business policy decisions requiring explicit owner review

Resolve these before their relevant implementation starts. Suggested defaults are **proposals**, not facts about existing operations.

| Decision | Proposed safe default | Why it matters |
| --- | --- | --- |
| Stock location costing | Outlet-wide moving weighted average with location quantity allocations | Avoid introducing multiple divergent cost authorities during first location rollout |
| Transfer scope | Same outlet first; cross-outlet requires separately approved valuation/tax/in-transit rules | Reduces financial and tenancy ambiguity |
| Sellable locations | Explicitly mark sellable vs quarantine/receiving/maintenance | Prevent selling unverified stock |
| Package conversion | Exact base-unit multiplier and versioned package ID | Prevent fractional over/under consumption |
| Sealed/open | Explicit seal-break conversion and measured volume | Prevent simultaneous sealed and open availability |
| KOT fire boundary | One confirmed server fire command generates one immutable station ticket batch | Prevent untracked kitchen orders and duplicate tickets |
| KOT/BOT printer routing | Configure by outlet/station; one durable document identity and visible retry/copy policy | A failed print must not silently lose an order |
| KDS lifecycle | NEW → ACKNOWLEDGED → PREPARING → READY → SERVED, with authorized cancellation states | Keeps waiter and kitchen aligned on real preparation |
| Kitchen cancellation | Issue a linked void ticket; pre-preparation release vs post-preparation waste | Prevent invisible deleted tickets and fictitious stock restoration |
| Restaurant room-charge boundary | Charge only an active, authorized checked-in folio, referencing exact order/line IDs | Prevent double guest charges and misallocated revenue |
| Recipe consumption point | Choose fire/prepare/sale with persisted reservations and waste/cancel policy | Prevent double deduction and invisible food waste |
| Count conflict | Movement-aware review then actual recount of affected lines | Never infer a physical count from movements |
| Positive zero-cost gain | Manager acknowledgement, zero-value estimate and documented reason until real cost evidence exists | Avoid fictitious inventory valuation |
| Split payment | Sum of confirmed tenders equals exact sale total; partial pending remains open | Prevent paid/unpaid inconsistencies |
| Manual M-Pesa | Cashier-confirmed evidence, clearly not provider-verified | Protects customer and accounting trust |
| Refunds | Linked original tender and current-period correction | Prevents wrong cash/account settlement |
| Restaurant cancellations | Pre-preparation release vs post-preparation waste | Avoids phantom ingredient restoration |
| Room deposits | Liability until applied/earned | Prevents double-counted hotel revenue |
| Guest checkout debt | Zero-balance by default; explicit approved AR transfer for outstanding balance | Protects receivables |
| Manager approvals | Single-use, short expiry, exact command/amount/actor/outlet binding | Prevents broad reused authorization |
| Offline operations | Bounded cash sales only, all other financial/high-risk commands online | Contains disconnected fraud and stock exposure |
| Offline quantity cap | Grant-specific server-allotted quantities and monetary exposure | Prevents two terminals overselling unallocated stock |
| Failed external payments | Preserve pending/uncertain evidence; never infer success | Avoids double charging and false receipts |
| Backup durability | Portable encrypted off-host copies with tested restore and key custody | A PC-bound DPAPI backup alone cannot prove unattended recovery |

Where the current accepted source or owner policy already defines a choice, preserve it and mark the table reconciled. Otherwise raise a concise decision request with alternatives, effect on accounting and migration, and a recommended default. Do not invent a rule that would materially change customer money or physical stock.

---

## 9. Cross-cutting test harness and acceptance design

### 9.1 Test layers

**Unit/contract tests:** pure tax and money rounding, decimal quantities, package conversion, date-only operations, role/capability mapping, schema and malformed input, local state machines, display wording.

**Database integration:** PostgreSQL 16, real migrations and constraints, serializable transaction conflicts, deadlocks, multi-tenant scope, outbox/audit, exact journal balances, source valuation, reopen/replay, migration upgrade and rollback compatibility.

**HTTP/API:** authenticated session/cookie/CSRF, actor/device/outlet context, command idempotency, 400/401/403/404/409/429/500 handling, request size and version, read pagination, lost response and recovery.

**Browser:** Chromium and Firefox with fake APIs for deterministic UI behavior, plus real Fastify/PostgreSQL browser journeys. Retain screenshots and traces on failure.

**Physical:** selected terminals, barcode scanners, printers, PWA installation and real network/power disruption. Mark unavailable devices as pending, not passed.

**Operational:** image build, static assets, service-worker update, migration rehearsal, encrypted backup/restore, canary and live smoke checks with explicit approval.

### 9.2 Required adversarial cases for every relevant PR

- Wrong tenant ID embedded in path, query or payload.
- Wrong outlet, inactive device, revoked operator or removed assignment.
- Invalid/malformed date, SKU, UUID, decimal, currency, money, tax, barcode or CSV content.
- Stale version; concurrent same-record update; 40001 and 40P01 retries.
- Same command ID with same payload; same ID with different payload.
- HTTP timeout before and after transaction commit.
- Duplicate callback/acknowledgement, two tabs, browser reload and service-worker update.
- Period close and late posting; no out-of-period shadow journal.
- Missing/denied approver; reused/expired grant; unauthorized approval amount.
- Full, partial and rejected workflow transition with no partial side effect.
- Large datasets with bounded pagination and repeatable results.
- Actor change, outlet context change and permission revocation between read and commit.

### 9.3 CI evidence and release manifest

Every accepted PR records:

| Evidence field | Required |
| --- | --- |
| Repository/branch/base/head | Exact refs and full SHAs |
| Toolchain | Bun/Node/PostgreSQL/browser versions and frozen dependency state |
| Schema | Migration IDs, checksums, fresh/upgrade/rerun outcomes |
| Test results | Commands, counts, skips, failures, flaky retries and artifacts |
| Browser | Viewport, engine, screenshot/trace for changed journeys |
| Security | Tenant/role/device/approval/replay negative coverage |
| Money/stock | Balanced journal totals, valuation and movement reconciliation |
| Build | PWA artifact and API image SHA/digest, service-worker version |
| Performance | Actual device/fixture, p50/p95/p99, cold/warm state and exceptions |
| Backup | Off-host checkpoint ID, encryption and isolated restore result |
| Runtime | Deployed source SHA, schema version and health verification, only after authorized activation |
| Decision | Reviewed policy, go/no-go, owner approval, accepted exceptions |
| Risk | Known limitations, rollback compatibility, unresolved follow-up tickets |

Prefer machine-readable JSON artifacts plus a short human-readable summary. Keep secrets and sensitive operational data out of artifacts.

### 9.4 Standard stop/go rule

**GO:** All required checks pass on the exact commit, migration and backup risks are accepted, customer-facing behavior matches documented policy, and a reviewed deployment authorization exists where applicable.

**STOP:** Failing or bypassed gate, unverified destructive migration, unresolved accounting/stock difference, unhandled uncertain command outcome, cross-tenant breach, unauthorized changes to shared infrastructure, lost user changes, unverified rollback or production permission blocker.

Do not conceal a STOP condition behind an estimate, a green unrelated branch or a manual database patch.

---

## 10. Definition of ready and definition of done

### Ready to implement

- [ ] The operator's real-world job and failure cases are written in plain language.
- [ ] Affected existing code, API, SQL schema, tests and documentation have been inspected.
- [ ] Source-of-truth business rules, actor/permissions, accounting, inventory, lifecycle and offline eligibility are decided.
- [ ] Tenant/outlet and data-migration blast radius are understood.
- [ ] Contract, states, version/error outcomes and recovery behavior are specified.
- [ ] Acceptance scenarios include negative, concurrent, replay and upgrade cases.
- [ ] The ticket is a reviewable vertical slice and does not require rewriting unrelated deployments.

### Done in source

- [ ] Typed contract and domain validation.
- [ ] Server authority and permissions.
- [ ] Atomic business transaction, lock order, idempotency and immutable audit/outbox.
- [ ] Correct money/stock/period effects and source report.
- [ ] Operator UI and accessible recovery/error states.
- [ ] Additive migration and compatibility tests.
- [ ] Unit, API, concurrency, security and browser tests.
- [ ] Updated docs and exact changed-file/test evidence.
- [ ] Full exact-head CI passes with no unexplained skip or flaky retry.

### Released and accepted

- [ ] Reviewed/authorized merge and exact-main checks.
- [ ] Off-host backup restored and migration rehearsal passed.
- [ ] Immutable API/PWA artifacts and deploy plan identified.
- [ ] Owner approved activation.
- [ ] Scoped production deployment verified without touching unrelated services.
- [ ] Runtime SHA/schema/health, source control totals and operator journey validated.
- [ ] Pilot/physical/performance exceptions explicitly recorded; no false full-v1 claim.

---

## 11. Required development-agent reporting format

After each meaningful implementation checkpoint, return a compact report with these exact headings:

1. **Outcome:** What working operator behavior is now delivered?
2. **Baseline:** Repo, base SHA, current head SHA, working tree changes and relevant open PRs.
3. **Changes:** Files, migrations, API/command contracts, UI journeys and design decisions.
4. **Invariants:** How tenant isolation, stock quantity/value, journal balance, idempotency, approval and replay were preserved.
5. **Verification:** Actual commands, pass/fail/skip counts, CI run URLs, traces and hardware status.
6. **Risk:** Remaining defects, missing business decisions, migration/recovery limitations and compatibility concerns.
7. **Next ticket:** Smallest dependency-clearing slice and its acceptance conditions.
8. **Authorization needed:** Any merge, branch policy, production deployment, data repair, external messaging or destructive operation requiring approval.

Never say “tests pass” without specifying which suite, which commit and which environment. Never claim real printer acceptance from browser print tests, or real M-Pesa verification from a manually typed reference.

---

## 12. Immediate first-session instruction — start KOT/KDS after green baseline

Give the implementation agent the following bounded first assignment:

> **You are implementing a hospitality-first Mazao ERP v1 sprint.** First fetch the latest main, PR #24 head and exact-head GitHub Actions. Confirm the full required CI suite is green on the actual current head. A previous check failed browser tests, but this is historical; if the newest run is green, do not repeat the old CI-fix sprint. If red, fix only the active failure and report the blocker. Preserve all user changes, branch refs and other VPS services. Do not merge, close PRs, protect main or deploy without owner authorization.
>
> **Next, immediately implement P1: restaurant ordering, Kitchen Order Tickets (KOT), Bar Order Tickets (BOT) and Kitchen Display System (KDS).** Inspect existing Tables & Kitchen placeholders, POS/order/receipt services, staff/device permissions, command journal, print profiles, data migrations, e2e tests and design system. Write a concise source-gap map. Build one vertical slice at a time:
>
> 1. Authenticated restaurant areas/tables, sections, preparation stations, menu routing and service roles.
> 2. Durable order/tab and fire command with order version, ticket identity, idempotency, audit, station routing and recovery after lost acknowledgement.
> 3. 80 mm NEW/ADD-ON/VOID/REPRINT KOT/BOT templates and recoverable station print queue.
> 4. Real-time/reconnect-safe KDS queues with NEW, ACKNOWLEDGED, PREPARING, READY and SERVED states, special instructions, modifiers and authorized cancellation.
> 5. Waiter visibility, table management and exact-once cashier settlement using existing POS authority.
> 6. Real Fastify/PostgreSQL + Chromium/Firefox + 80 mm printer/tablet acceptance. If hardware is unavailable, mark physical acceptance pending and leave the feature gated for that hardware profile.
>
> **Immediately follow with P2 hotel integration:** room availability, deposits, front desk, running guest folio, POS-to-room charge from the exact served restaurant order, checkout and housekeeping. The first integrated milestone must prove waiter → KOT → kitchen KDS → serve → charge checked-in room → guest folio → checkout and source reconciliation.
>
> Defer unrelated wholesale inventory, advanced PO/AP, full offline sales and deep finance features to P3/P4 unless a narrowly scoped dependency is needed to keep this flow truthful. Preserve the source stock/count, cost, journal and payment invariants; do not claim ingredient COGS if recipes are not implemented. Produce a reviewed PR and exact-SHA test evidence for each slice, update completion/evidence documentation, and report the next smallest dependency-clearing ticket. **No production deployment or destructive operation is authorized.**

**First-session expected output:** current CI verification; a source gap map for Tables & Kitchen, orders, KOT, KDS, print queue and room-charge boundaries; proposed migrations/contracts/permissions; first restaurant vertical-slice implementation with tests; and a short list of unresolved business-policy decisions. Do not spend the first sprint redesigning stock packages or administrative reports while KOT/KDS are unavailable.

---

## 13. Source links and provenance

This instruction is derived from the source tree, branch/PR history and CI evidence checked on **29 October 2026**. Subsequent commits can change observed failures and implementation state.

- [Mazao ERP repository](https://github.com/davemusau00/mazao-erp-v1)
- [PR #24 — Count recovery and outlet safety](https://github.com/davemusau00/mazao-erp-v1/pull/24)
- [Latest inspected feature CI run 40917747989](https://github.com/davemusau00/mazao-erp-v1/actions/runs/40917747989)
- [Latest inspected feature CI run 40916238417](https://github.com/davemusau00/mazao-erp-v1/actions/runs/40916238417)
- [CI run 40913466780 — 244 API pass; five browser failures](https://github.com/davemusau00/mazao-erp-v1/actions/runs/40913466780)
- [Earlier CI run 40912841598 — account-label race](https://github.com/davemusau00/mazao-erp-v1/actions/runs/40912841598)
- [CODEBASE-TRUTH.md on development branch](https://github.com/davemusau00/mazao-erp-v1/blob/feat/codebase-truth-s01/CODEBASE-TRUTH.md)
- [Implementation evidence register](https://github.com/davemusau00/mazao-erp-v1/blob/feat/codebase-truth-s01/docs/48-CODEBASE-TRUTH-EXECUTION.md)
- [V1 completion register](https://github.com/davemusau00/mazao-erp-v1/blob/feat/codebase-truth-s01/docs/27-V1-COMPLETION-REGISTER.md)
- [Count recovery evidence](https://github.com/davemusau00/mazao-erp-v1/blob/feat/codebase-truth-s01/docs/57-COUNT-RECOVERY.md)
- [Release governance](https://github.com/davemusau00/mazao-erp-v1/blob/main/docs/21-RELEASE-AND-GOVERNANCE.md)
- [Testing acceptance matrix](https://github.com/davemusau00/mazao-erp-v1/blob/main/docs/15-TESTING-ACCEPTANCE.md)
- [Nonfunctional objectives](https://github.com/davemusau00/mazao-erp-v1/blob/main/docs/22-NONFUNCTIONAL-SLO.md)
- [Backup and restore runbook](https://github.com/davemusau00/mazao-erp-v1/blob/main/infra/BACKUP-RUNBOOK.md)

**Final instruction:** Put operational restaurant KOT/KDS and hotel guest journeys first, extend the proven system, protect money and stock truth, prove every claim, and release only immutable, explicitly authorized, recoverable versions.






