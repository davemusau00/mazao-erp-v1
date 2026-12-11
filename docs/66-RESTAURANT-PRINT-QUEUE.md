# Restaurant durable station print queue (P03)

**Scope:** Online station printing after PR #26. Served/void and settlement
use separate delivery slices.

## Operator workflow

Firing an order stores one durable `QUEUED` print job per immutable station
ticket in the same database transaction. The assigned station operator loads
the queue, claims a job, prepares the 76 mm content layout, selects the 80 mm
roll in the system print dialog, inspects the paper and records the result.
The browser page size follows the printer profile. A failed attempt needs a
reason. A confirmed or failed job can create a separately identified,
clearly labelled copy linked to its source job and original document hash.

Claims are bound to the authenticated actor and logical device and expire after
five minutes. An expired claim can be recovered by another authorized operator;
the original ticket and document snapshot remain unchanged. The queue exposes
the current status and only returns a claim identifier to the actor/device that
owns it. The same device can reclaim an expired lease after checking the printer.
Each claim requires a new preparation step, and a stale or offline queue disables
opening the dialog. Unknown command outcomes keep their original command ID for status
recovery before another print action is allowed.

The browser reports operator input, not printer telemetry. `OPERATOR_CONFIRMED`
means the operator said paper printed. It does not establish delivery to the
printer, cutter, paper path or cash drawer. Physical printer outage, duplicate
output, paper-out, cutter and reconnect acceptance remain hardware release
gates. Printing is online-only; a stale queue cannot authorize a print action.
The refreshed queue shows the reporting operator and time, and preserves the
failure reason alongside the failed status.

## Persistence and authority

Migration `034_restaurant_print_queue.sql` adds station-scoped jobs and
append-only job events. It does not enqueue historical fired tickets during
upgrade, so migration cannot silently cause old orders to print. Ticket
documents are immutable snapshots. Copy jobs preserve the source document hash
and use a distinct `COPY n` label. Claims, confirmations and failures are
versioned commands with expected job versions, current restaurant-ticket
authority, tenant/outlet scope, audit and original-command idempotency.

The station read is
`GET /api/v1/restaurant/stations/:stationId/print-jobs`. Queue actions reuse
`restaurant.ticket.work`; cooks and bartenders still need current assignment to
the station. A browser-supplied station ID does not grant access. The queue does
not create a sale, stock move, recipe consumption, journal entry or guest folio
charge. `READY` remains distinct from `SERVED`.

## Evidence and production acceptance

The combined predecessor at `c6c09f4996d087850c29d8eef0a3f230a1668eda` passed
[hosted run 45168669467](https://github.com/davemusau00/mazao-erp-v1/actions/runs/45168669467).
That run covered fresh install, populated upgrade to 034, checksum rerun, 310 API
tests, desktop and mobile browser acceptance, real API/PostgreSQL integration and
container validation. The 80 mm correction lets the operator choose valid media
in the system dialog and keeps the 76 mm content layout.

The owner reported a physical printer pass on 10 December 2026. Record the
printer model and results for both stations, including paper-out, cutter,
offline/reconnect, restart and duplicate output, before releasing to an outlet.
The browser records a manual outcome and lacks device telemetry.

Country and Yako use separate databases and release artifacts. Plan a
rehearsed, independent change for each deployment with Yako first. The print
queue does not make settlement, recipe consumption, or accounting entries.
