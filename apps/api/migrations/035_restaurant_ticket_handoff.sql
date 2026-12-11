-- Append-only waiter handoff and manager-approved ticket void evidence.
-- Ticket documents and fired order lines remain immutable; these state events
-- do not settle payments or alter stock/accounting.
ALTER TABLE restaurant.ticket_state_events
  DROP CONSTRAINT ticket_state_events_status_check,
  DROP CONSTRAINT ticket_state_events_previous_status_check;

ALTER TABLE restaurant.ticket_state_events
  ADD CONSTRAINT ticket_state_events_status_check
    CHECK (status IN ('NEW','ACKNOWLEDGED','PREPARING','READY','SERVED','VOID_REQUESTED','VOIDED')),
  ADD CONSTRAINT ticket_state_events_previous_status_check
    CHECK (previous_status IS NULL OR previous_status IN ('NEW','ACKNOWLEDGED','PREPARING','READY','SERVED','VOID_REQUESTED','VOIDED')),
  ADD COLUMN event_reason text NOT NULL DEFAULT ''
    CHECK (length(trim(event_reason)) <= 500),
  ADD CONSTRAINT restaurant_ticket_void_reason_required
    CHECK (status NOT IN ('VOID_REQUESTED','VOIDED') OR length(trim(event_reason)) BETWEEN 1 AND 500);

CREATE OR REPLACE FUNCTION restaurant.guard_ticket_state_append() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE
  current_version integer;
  current_status text;
BEGIN
  SELECT event_version,status INTO current_version,current_status
  FROM restaurant.ticket_state_events
  WHERE tenant_id=NEW.tenant_id AND outlet_id=NEW.outlet_id AND ticket_id=NEW.ticket_id
  ORDER BY event_version DESC LIMIT 1 FOR UPDATE;

  IF NOT FOUND THEN
    IF NEW.event_version<>1 OR NEW.status<>'NEW' OR NEW.previous_status IS NOT NULL THEN
      RAISE EXCEPTION 'A fired restaurant ticket must begin in NEW.' USING ERRCODE='23514';
    END IF;
  ELSIF NEW.event_version<>current_version+1
    OR NEW.previous_status IS DISTINCT FROM current_status
    OR NOT (
      (current_status='NEW' AND NEW.status='ACKNOWLEDGED') OR
      (current_status='ACKNOWLEDGED' AND NEW.status='PREPARING') OR
      (current_status='PREPARING' AND NEW.status='READY') OR
      (current_status='READY' AND NEW.status='SERVED') OR
      (current_status IN ('NEW','ACKNOWLEDGED','PREPARING','READY') AND NEW.status='VOID_REQUESTED') OR
      (current_status='VOID_REQUESTED' AND NEW.status='VOIDED')
    ) THEN
    RAISE EXCEPTION 'Restaurant ticket states must follow the preparation, handoff or void path.' USING ERRCODE='23514';
  END IF;
  RETURN NEW;
END $$;
