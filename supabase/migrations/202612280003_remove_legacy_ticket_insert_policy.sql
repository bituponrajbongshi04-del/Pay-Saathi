-- Remove a legacy permissive customer ticket INSERT policy.
-- The newer ps_support_ticket_customer_insert policy enforces user ownership,
-- open status, and central (NULL tenant) ticket creation. Keeping both policies
-- would OR their checks and allow customers to insert tickets with arbitrary status.
drop policy if exists ps_ticket_customer_insert on public.ps_tickets;
