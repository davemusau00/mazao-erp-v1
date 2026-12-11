# Restaurant ticket handoff and void approval

The order owner or a restaurant manager can record a ready station ticket as
served once the guest receives it. The same roles can request a void while
the ticket is new, acknowledged, preparing or ready. An authorized manager,
administrator or owner records an approval note to move a pending request
to voided. A pending request stops further preparation transitions on that
ticket. The station feed displays the request reason and the final approval
note alongside the current state.

## Authority and recovery

Each action submits the original order ID, ticket ID and expected ticket state
version through the online command API. Void requests and approvals require
a reason. The ticket must belong to the named order in the authenticated
tenant and outlet. An individual waiter can change only a ticket from their
own order. Cooks and bartenders keep their existing station-scoped preparation
authority. The order view refreshes ticket state after a command while retaining
unsaved order edits.

If a reply is lost, check the original command ID before starting another
ticket action. The browser retains the original command until it receives a
terminal result that matches the original ticket, order and expected state
transition. A replay returns the existing result. If two distinct commands
try to change the same ticket version, only one may advance it.

## Persistence and scope

Migration 035 expands the existing append-only state-event table. A state event
records its prior state, event version, command, actor, logical device, station,
timestamp and any reason. Existing state events gain an empty reason. Ticket
documents, fired source lines and print job history remain intact. The original
waiter reason remains visible after approval. Whether a pending or voided ticket
should restrict printing requires a separate operational policy.

These actions record service and station decisions. Restaurant settlement,
refunds, split tender, recipe consumption, stock movements, guest-folio charges
and accounting entries remain separate workflows.

An upgrade should verify the migration checksum rerun against a populated
restore and verify that station terminals loaded the matched PWA and API.
Older PWAs accept the legacy configuration flag but reject ticket responses
containing SERVED, VOID_REQUESTED or VOIDED. An affected terminal should refresh
the PWA and reload the order before further actions. After service or void
events exist, an application rollback must use a build that can read them or
a forward fix that preserves the events.
